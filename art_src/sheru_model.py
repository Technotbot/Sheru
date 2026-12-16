"""Builds the hero model of Sheru (white lion in a white suit) in Blender and
exports art/sheru/sheru.glb with a skeleton that matches CharacterModel's rig.

Run:  blender -b -P art_src/sheru_model.py -- art/sheru/sheru.glb
      blender -b -P art_src/sheru_model.py -- art/sheru/sheru_street.glb street
The optional last argument picks the outfit: "suit" (default, the rich Sheru
of the prologue: white suit, gold chains, pin, watch) or "street" (Chapter 1,
Rs 47 in his pocket: faded olive half-sleeve shirt open over a white vest,
brown trousers, a black thread with a small taveez, a steel kada, worn shoes).
Coordinates: Blender, character faces +Y (glTF export turns that into Godot -Z),
right hand on +X, feet at z=0. Joint positions mirror actors/character_model.gd
(build 1.15): hips 0.95, shoulders 1.61, elbows 1.27, knees 0.53, neck 1.75.
"""
import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

_args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = _args[0] if _args else "/tmp/sheru.glb"
OUTFIT = _args[1] if len(_args) > 1 else "suit"
STREET = OUTFIT == "street"
random.seed(47)
bpy.ops.wm.read_factory_settings(use_empty=True)
col = bpy.context.collection

def lin(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)

def mat(name, hexcol, metal=0.0, rough=0.6):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*lin(hexcol), 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    return m

M = {
    "suit": mat("Suit", "#efede7", 0.0, 0.55),
    "lapel": mat("Lapel", "#e2ded4", 0.0, 0.45),
    "shirt": mat("Shirt", "#fbfaf7", 0.0, 0.5),
    "fur": mat("Fur", "#ebe2d2", 0.0, 0.85),
    "mane": mat("Mane", "#f6f2ea", 0.0, 0.8),
    "mane2": mat("ManeShade", "#ddd0ba", 0.0, 0.85),
    "gold": mat("Gold", "#f0c552", 0.55, 0.3),
    "lens": mat("Lens", "#1a1412", 0.2, 0.08),
    "nose": mat("Nose", "#5a3a36", 0.0, 0.45),
    "eye": mat("Eye", "#c98f2c", 0.0, 0.2),
    "pupil": mat("Pupil", "#0c0a08", 0.0, 0.1),
    "mouth": mat("Mouth", "#3a1414", 0.0, 0.5),
    "teeth": mat("Teeth", "#f6f1e4", 0.0, 0.3),
    "shoe": mat("Shoe", "#f3f0ea", 0.0, 0.3),
}
if STREET:
    # same names so the game's material look-ups keep working
    M["suit"] = mat("Suit", "#6f7550", 0.0, 0.9)        # faded olive cotton shirt
    M["lapel"] = mat("Lapel", "#636947", 0.0, 0.9)
    M["shirt"] = mat("Shirt", "#e4e0d4", 0.0, 0.85)      # white vest under the open collar
    M["shoe"] = mat("Shoe", "#4a3526", 0.0, 0.75)        # worn brown leather
    M["pants"] = mat("Pants", "#4b3a2c", 0.0, 0.9)       # brown trousers
    M["steel"] = mat("Steel", "#b9bcc0", 0.9, 0.35)
    M["thread"] = mat("Thread", "#151313", 0.0, 0.8)

def new_obj(name, me):
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    return ob

def set_mat(ob, m):
    ob.data.materials.clear()
    ob.data.materials.append(m)

def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    for md in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)
    ob.select_set(False)

def ellipsoid(name, center, size, m, seg=16, rings=10):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(center)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(me)
    bm.free()
    ob = new_obj(name, me)
    set_mat(ob, m)
    return ob

def torus(name, center, major, minor, m, rot=(0, 0, 0), seg=10, mseg=5):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=seg,
                                     minor_segments=mseg, location=center, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    for p in ob.data.polygons:
        p.use_smooth = True
    set_mat(ob, m)
    return ob

def tube(bm, pts, radii, nside=5, mat_index=0):
    """Tapered tube through pts (for mane locks)."""
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = d.orthogonal().normalized()
        b = d.cross(a).normalized()
        ring = []
        for k in range(nside):
            t = 2 * math.pi * k / nside
            ring.append(bm.verts.new(p + (a * math.cos(t) + b * math.sin(t)) * radii[i]))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(nside):
            f = bm.faces.new((rings[i][k], rings[i][(k + 1) % nside], rings[i + 1][(k + 1) % nside], rings[i + 1][k]))
            f.smooth = True
            f.material_index = mat_index
    tip = bm.verts.new(pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1])
    for k in range(nside):
        f = bm.faces.new((rings[-1][k], rings[-1][(k + 1) % nside], tip))
        f.smooth = True
        f.material_index = mat_index

def metaball(name, elems, m, res=0.012):
    mb = bpy.data.metaballs.new(name)
    mb.resolution = res
    mb.render_resolution = res
    ob = new_obj(name + "_mb", mb)
    for e in elems:
        kind, co, r = e[0], e[1], e[2]
        el = mb.elements.new(type=kind)
        el.co = co
        el.radius = r
        el.stiffness = e[4] if len(e) > 4 else 2.0
        if kind == "ELLIPSOID":
            el.size_x, el.size_y, el.size_z = e[3]
        if len(e) > 5 and e[5]:
            el.use_negative = True
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.convert(target="MESH")
    mo = bpy.context.active_object
    mo.name = name
    for p in mo.data.polygons:
        p.use_smooth = True
    set_mat(mo, m)
    mo.select_set(False)
    return mo

# ---------------------------------------------------------------- body (suit)
W = 1.15
AX = 0.38   # shoulder joint x
verts = [
    (0, 0, 0.95), (0, 0.0, 1.15), (0, 0.012, 1.38), (0, 0, 1.56), (0, 0, 1.70),        # 0-4 spine
    (-0.27, 0, 1.62), (-AX, 0, 1.58), (-0.39, 0.01, 1.27), (-0.39, 0.02, 0.98),         # 5-8 left arm
    (0.27, 0, 1.62), (AX, 0, 1.58), (0.39, 0.01, 1.27), (0.39, 0.02, 0.98),             # 9-12 right arm
    (-0.135, 0, 0.9), (-0.14, 0.01, 0.53), (-0.14, 0, 0.12),                             # 13-15 left leg
    (0.135, 0, 0.9), (0.14, 0.01, 0.53), (0.14, 0, 0.12),                                # 16-18 right leg
]
edges = [(0, 1), (1, 2), (2, 3), (3, 4), (3, 5), (5, 6), (6, 7), (7, 8), (3, 9), (9, 10), (10, 11), (11, 12),
         (0, 13), (13, 14), (14, 15), (0, 16), (16, 17), (17, 18)]
# a big, muscular frame under a tailored suit: broad padded shoulders, deep
# chest, full sleeves and trousers with a straight fall to the shoe
radii = [(0.215, 0.15), (0.215, 0.15), (0.31, 0.19), (0.325, 0.18), (0.1, 0.095),
         (0.14, 0.13), (0.118, 0.112), (0.094, 0.092), (0.08, 0.08),
         (0.14, 0.13), (0.118, 0.112), (0.094, 0.092), (0.08, 0.08),
         (0.13, 0.13), (0.095, 0.098), (0.082, 0.084),
         (0.13, 0.13), (0.095, 0.098), (0.082, 0.084)]
me = bpy.data.meshes.new("Body")
me.from_pydata(verts, edges, [])
me.update()
body = new_obj("Body", me)
body.modifiers.new("skin", "SKIN")
for i, v in enumerate(me.skin_vertices[0].data):
    v.radius = radii[i]
me.skin_vertices[0].data[0].use_root = True
sub = body.modifiers.new("sub", "SUBSURF")
sub.levels = 2
apply_mods(body)
for p in body.data.polygons:
    p.use_smooth = True
set_mat(body, M["suit"])
if STREET:
    # one mesh, three materials: shirt above the waist, trousers below, bare
    # furry forearms below the half sleeves
    body.data.materials.append(M["pants"])
    body.data.materials.append(M["fur"])
    for p in body.data.polygons:
        c = p.center
        if c.z < 0.97:
            p.material_index = 1
        elif abs(c.x) > 0.292 and 0.9 < c.z < 1.29:
            p.material_index = 2
# jacket skirt flaring over the hips (street: the untucked shirt hem)
skirt = bpy.data.meshes.new("Skirt")
bm = bmesh.new()
rings_z = [1.06, 0.96, 0.85, 0.74] if not STREET else [1.04, 0.98, 0.92]
rads = [(0.225, 0.162), (0.232, 0.168), (0.24, 0.172), (0.248, 0.176)] if not STREET else [(0.222, 0.16), (0.228, 0.165), (0.232, 0.168)]
rings = []
for z, (rx, ry) in zip(rings_z, rads):
    ring = [bm.verts.new((math.cos(2 * math.pi * k / 24) * rx, math.sin(2 * math.pi * k / 24) * ry, z)) for k in range(24)]
    rings.append(ring)
for i in range(len(rings) - 1):
    for k in range(24):
        if i >= 1 and k == 6:
            continue          # front opening below the button (k=6 faces +Y)
        f = bm.faces.new((rings[i][k], rings[i][(k + 1) % 24], rings[i + 1][(k + 1) % 24], rings[i + 1][k]))
        f.smooth = True
bm.to_mesh(skirt)
bm.free()
skirt_ob = new_obj("Skirt", skirt)
skirt_ob.modifiers.new("solid", "SOLIDIFY").thickness = 0.008
apply_mods(skirt_ob)
set_mat(skirt_ob, M["suit"])

# ray helper against the body surface (to place things on the chest)
dg = bpy.context.evaluated_depsgraph_get()
bvh = BVHTree.FromObject(body, dg)

def surf(x, z, off=0.0):
    hit = bvh.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
    y = hit[0].y if hit[0] else 0.14
    return Vector((x, y + off, z))

# shirt V, lapels, buttons, pin
def panel(name, outline, m, off):
    bmp = bmesh.new()
    vs = [bmp.verts.new(surf(x, z, off)) for x, z in outline]
    f = bmp.faces.new(vs)
    bmesh.ops.triangulate(bmp, faces=[f])
    bmesh.ops.subdivide_edges(bmp, edges=bmp.edges[:], cuts=5, use_grid_fill=True)
    meP = bpy.data.meshes.new(name)
    bmp.to_mesh(meP)
    bmp.free()
    ob = new_obj(name, meP)
    sub2 = ob.modifiers.new("sub", "SUBSURF")
    sub2.levels = 1
    sw = ob.modifiers.new("sw", "SHRINKWRAP")
    sw.target = body
    sw.wrap_mode = "OUTSIDE_SURFACE"
    sw.offset = off + 0.002
    so = ob.modifiers.new("so", "SOLIDIFY")
    so.thickness = 0.005
    so.offset = 0.0
    apply_mods(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    set_mat(ob, m)
    return ob

if not STREET:
    shirt = panel("Shirt", [(-0.085, 1.68), (0.085, 1.68), (0.0, 1.22)], M["shirt"], 0.004)
    lapL = panel("LapelL", [(-0.085, 1.69), (-0.15, 1.6), (-0.11, 1.42), (-0.015, 1.2), (-0.03, 1.32), (-0.07, 1.52)], M["lapel"], 0.009)
    lapR = panel("LapelR", [(0.085, 1.69), (0.07, 1.52), (0.03, 1.32), (0.015, 1.2), (0.11, 1.42), (0.15, 1.6)], M["lapel"], 0.009)
    parts_torso = [shirt, lapL, lapR, skirt_ob]
    for z in (1.13, 1.02):
        parts_torso.append(ellipsoid("Button", surf(0.0, z, 0.006), (0.012, 0.006, 0.012), M["lapel"], 10, 6))
    pin = ellipsoid("Pin", surf(-0.14, 1.5, 0.014), (0.016, 0.008, 0.016), M["gold"], 10, 6)
    parts_torso.append(pin)
    # breast pocket with a gold silk pocket square, hip pocket flaps
    parts_torso.append(panel("PocketWelt", [(-0.215, 1.425), (-0.13, 1.43), (-0.13, 1.41), (-0.215, 1.405)], M["lapel"], 0.007))
    parts_torso.append(panel("PocketSquare", [(-0.205, 1.43), (-0.185, 1.465), (-0.17, 1.44), (-0.155, 1.468), (-0.14, 1.43)],
                             mat("PocketSilk", "#e3b54a", 0.25, 0.35), 0.009))
    for sx in (-1, 1):
        parts_torso.append(panel("Flap", [(0.1 * sx, 1.08), (0.22 * sx, 1.08), (0.22 * sx, 1.04), (0.1 * sx, 1.04)][::sx], M["lapel"], 0.008))
else:
    # open collar: white vest in the V, small shirt collar points, a placket
    # with three plain buttons (top two open), one patch pocket
    shirt = panel("Shirt", [(-0.075, 1.68), (0.075, 1.68), (0.0, 1.4)], M["shirt"], 0.004)
    colL = panel("LapelL", [(-0.075, 1.69), (-0.13, 1.64), (-0.115, 1.56), (-0.045, 1.5), (-0.06, 1.58)], M["lapel"], 0.008)
    colR = panel("LapelR", [(0.075, 1.69), (0.06, 1.58), (0.045, 1.5), (0.115, 1.56), (0.13, 1.64)], M["lapel"], 0.008)
    parts_torso = [shirt, colL, colR, skirt_ob]
    parts_torso.append(panel("Placket", [(-0.012, 1.4), (0.012, 1.4), (0.012, 1.0), (-0.012, 1.0)], M["lapel"], 0.006))
    for z in (1.3, 1.17, 1.04):
        parts_torso.append(ellipsoid("Button", surf(0.0, z, 0.009), (0.009, 0.005, 0.009), mat("BtnBrown", "#3e2e22", 0.0, 0.5), 8, 5))
    parts_torso.append(panel("PocketWelt", [(-0.215, 1.45), (-0.12, 1.45), (-0.12, 1.33), (-0.215, 1.33)], M["lapel"], 0.007))
    # half sleeves end just above the elbow
    for sx in (-1, 1):
        parts_torso.append(torus("SleeveHem", (0.39 * sx, 0.01, 1.31), 0.1, 0.012, M["lapel"], (0, 0, 0), 18, 5))
    # black thread with a small taveez instead of gold
    tpts = []
    for k in range(25):
        t = k / 24
        x = (t - 0.5) * 2 * 0.085
        zc = 1.71 - (1.71 - 1.55) * (1 - (2 * t - 1) ** 2) ** 0.8
        tpts.append(surf(x, zc, 0.009))
    for k in range(len(tpts) - 1):
        a, b2 = tpts[k], tpts[k + 1]
        seg = torus("Thread", (a + b2) / 2, 0.006, 0.0018, M["thread"], (0, 0, 0), 6, 3)
        seg.rotation_euler = (b2 - a).normalized().to_track_quat("X", "Y").to_euler()
        parts_torso.append(seg)
    parts_torso.append(ellipsoid("Taveez", surf(0.0, 1.535, 0.016), (0.012, 0.007, 0.02), M["steel"], 10, 6))
# layered gold chains: three strands of links hanging from the neck
for s_i, dip in enumerate((1.53, 1.46, 1.38) if not STREET else ()):
    pts = []
    n = 40
    for k in range(n + 1):
        t = k / n
        x = (t - 0.5) * 2 * (0.09 + s_i * 0.012)
        zc = 1.71 - (1.71 - dip) * (1 - (2 * t - 1) ** 2) ** 0.8
        pts.append(surf(x, zc, 0.012))
    for k in range(len(pts) - 1):
        a, b2 = pts[k], pts[k + 1]
        mid = (a + b2) / 2
        d = (b2 - a).normalized()
        rot = d.to_track_quat("X", "Y").to_euler()
        ln = torus("Link", mid, 0.0105 - s_i * 0.0012, 0.0032, M["gold"], (0, 0, 0), 8, 4)
        ln.rotation_euler = rot
        if k % 2:
            ln.rotation_euler.rotate_axis("X", math.pi / 2)
        parts_torso.append(ln)

# hands (furry paws) and shirt cuffs, watch on the left wrist
parts_l, parts_r = [], []
for sx, lst in ((-1, parts_l), (1, parts_r)):
    x = 0.395 * sx
    # a real lion paw-hand: broad furry palm, a forearm stub that tucks into
    # the sleeve (no gap at the wrist), four jointed fingers with knuckle
    # bulges, a thumb, and short dark claws at the tips
    els = [
        ("ELLIPSOID", (x, 0.025, 0.865), 0.11, (0.6, 0.42, 0.75), 1.6),      # palm
        ("ELLIPSOID", (x, 0.022, 0.93), 0.095, (0.66, 0.6, 0.7), 1.6),       # wrist
        ("ELLIPSOID", (x, 0.02, 0.99), 0.085, (0.7, 0.66, 0.9), 1.6),        # forearm stub (inside the cuff)
    ]
    tips = []
    for k, (dx, ln) in enumerate(((-0.037, 0.92), (-0.0125, 1.0), (0.0125, 0.97), (0.036, 0.84))):
        fx = x + dx * sx
        fy = 0.03 + (0.006 if k in (1, 2) else 0.0)
        els.append(("ELLIPSOID", (fx, fy, 0.8), 0.034, (0.6, 0.7, 1.05), 2.6))              # knuckle
        els.append(("ELLIPSOID", (fx, fy + 0.004, 0.8 - 0.05 * ln), 0.027, (0.6, 0.66, 1.25), 3.0))  # middle
        els.append(("ELLIPSOID", (fx, fy + 0.008, 0.8 - 0.093 * ln), 0.023, (0.64, 0.7, 1.0), 3.0))  # tip pad
        tips.append(Vector((fx, fy + 0.012, 0.8 - 0.116 * ln)))
    els.append(("ELLIPSOID", (x - 0.045 * sx, 0.06, 0.85), 0.04, (0.75, 0.8, 1.0), 2.0))    # thumb base
    els.append(("ELLIPSOID", (x - 0.052 * sx, 0.078, 0.81), 0.032, (0.7, 0.75, 1.0), 2.0))  # thumb tip
    tips.append(Vector((x - 0.054 * sx, 0.088, 0.787)))
    hand = metaball("Hand", els, M["fur"], 0.006)
    claw_m = mat("Claw", "#3a3430", 0.0, 0.3)
    for tp in tips:
        bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.0085, radius2=0.0, depth=0.03, location=tp)
        cl = bpy.context.active_object
        cl.name = "Claw"
        cl.rotation_euler = (math.pi + 0.35, 0, 0)    # point down, curling toward the palm side
        bpy.context.view_layer.objects.active = cl
        cl.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        cl.select_set(False)
        for p in cl.data.polygons:
            p.use_smooth = True
        set_mat(cl, claw_m)
        lst.append(cl)
    lst.append(hand)
    if STREET:
        if sx > 0:
            lst.append(torus("Kada", (x, 0.02, 0.925), 0.068, 0.009, M["steel"], (0, 0, 0), 18, 5))
        continue
    # tapered cuff with a rolled edge (a flat-cut cylinder read as a tin can)
    bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=0.058, radius2=0.064, depth=0.05, location=(x, 0.02, 0.985))
    cuff = bpy.context.active_object
    cuff.name = "Cuff"
    cuff.scale = (0.95, 0.88, 1.0)
    lst.append(torus("CuffEdge", (x, 0.02, 0.961), 0.0555, 0.0045, M["shirt"], (0, 0, 0), 24, 6))
    lst[-1].scale = (0.95, 0.88, 1.0)
    for p in cuff.data.polygons:
        p.use_smooth = len(p.vertices) == 4
    set_mat(cuff, M["shirt"])
    lst.append(cuff)
    for kb in range(3):
        lst.append(ellipsoid("SleeveBtn", (x + 0.045 * sx, 0.06, 0.985 + kb * 0.022), (0.007, 0.004, 0.007), M["lapel"], 8, 5))
    if sx < 0:
        lst.append(torus("Watch", (x, 0.02, 0.935), 0.062, 0.01, M["gold"], (0, 0, 0), 18, 5))
        lst.append(ellipsoid("WatchFace", (x - 0.0, 0.078, 0.935), (0.024, 0.009, 0.024), M["gold"], 12, 6))
# shoes
# white leather dress shoes: toe box, vamp, heel and a tan sole
def shoe(sx):
    x = 0.14 * sx
    up = metaball("Shoe", [
        ("ELLIPSOID", (x, 0.12, 0.045), 0.085, (0.7, 1.5, 0.48), 2.0),
        ("ELLIPSOID", (x, 0.03, 0.06), 0.1, (0.78, 1.1, 0.62), 2.0),
        ("ELLIPSOID", (x, -0.05, 0.065), 0.085, (0.78, 0.8, 0.75), 2.0),
    ], M["shoe"], 0.008)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, 0.05, 0.012))
    sole = bpy.context.active_object
    sole.scale = (0.088, 0.27, 0.02)
    bev = sole.modifiers.new("bev", "BEVEL")
    bev.width = 0.01
    bev.segments = 3
    apply_mods(sole)
    set_mat(sole, mat("Sole", "#5e4630", 0.0, 0.7))
    return [up, sole]

shoes_l = shoe(-1)
shoes_r = shoe(1)

# ---------------------------------------------------------------- head
# A sculpted lion head: smooth anatomical base (skull, brow, cheekbones, long
# Roman-nose muzzle, whisker pads, jaw), voxel-remeshed, then "brush" passes
# carve creases (lip line, philtrum, nostrils, brow, eye sockets) and the mouth
# is cut half-open. Regions get their own materials (muzzle, nose, lips).
import os
TEX = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(OUT))), "..", "art", "tex")
TEX = os.path.normpath(TEX) if os.path.isdir(os.path.normpath(TEX)) else os.path.join(os.getcwd(), "art", "tex")
M["fur"] = mat("Fur", "#ddd0bb", 0.0, 0.9)
M["furlight"] = mat("FurLight", "#ebe4d8", 0.0, 0.9)
M["furshade"] = mat("FurShade", "#c7b79e", 0.0, 0.92)
M["nose"] = mat("Nose", "#7a5250", 0.0, 0.34)
M["noserim"] = mat("NoseRim", "#4a3434", 0.0, 0.4)
M["lip"] = mat("Lip", "#2a2220", 0.0, 0.45)
M["mouth"] = mat("Mouth", "#2a1012", 0.0, 0.4)
M["tongue"] = mat("Tongue", "#7a3a3c", 0.0, 0.35)
M["eye"] = mat("Eye", "#d9a94a", 0.0, 0.08)
M["whisker"] = mat("Whisker", "#fbf8f2", 0.0, 0.5)

def card_mat(name, img_name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.join(TEX, img_name))
    nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], b.inputs["Alpha"])
    b.inputs["Roughness"].default_value = 0.75
    m.blend_method = "CLIP"
    m.alpha_threshold = 0.4
    m.use_backface_culling = False
    return m

M["card"] = card_mat("ManeCard", "strand_card.png")
M["card2"] = card_mat("ManeCardShade", "strand_card_shade.png")

HC = Vector((0, -0.01, 2.03))
MOUTH_Z = 1.915
head = metaball("Head", [
    ("ELLIPSOID", (0, -0.04, 2.06), 0.175, (1.0, 1.1, 0.85), 1.6),     # cranium, flat-topped
    ("ELLIPSOID", (0, 0.07, 2.085), 0.12, (1.25, 0.7, 0.45), 1.4),     # brow shelf
    ("ELLIPSOID", (0, 0.04, 1.99), 0.15, (1.0, 0.75, 0.72), 1.5),      # broad cheekbones
    ("ELLIPSOID", (0, 0.15, 1.965), 0.105, (1.05, 1.35, 0.85), 1.6),    # long, broad muzzle
    ("ELLIPSOID", (0, 0.14, 2.035), 0.06, (0.9, 2.1, 0.6), 1.5),       # nose bridge (Roman profile)
    ("ELLIPSOID", (0, 0.224, 1.984), 0.045, (1.45, 0.6, 0.62), 1.6),    # nose base (broad, flat lion nose)
    ("ELLIPSOID", (0, 0.2, 1.935), 0.068, (1.55, 0.9, 0.72), 1.6),     # whisker pads (broad, square lion muzzle)
    ("ELLIPSOID", (0, 0.14, 1.88), 0.056, (1.25, 1.3, 0.7), 1.3),      # chin (heavier)
    ("ELLIPSOID", (0, 0.06, 1.9), 0.11, (1.0, 1.0, 0.6), 1.4),         # jaw
    ("ELLIPSOID", (0, -0.03, 1.8), 0.11, (1.05, 1.0, 1.5), 1.5),       # neck
    ("BALL", (-0.068, 0.155, 2.062), 0.026, None, 2.0, True),          # eye sockets
    ("BALL", (0.068, 0.155, 2.062), 0.026, None, 2.0, True),
], M["fur"], 0.008)
rm = head.modifiers.new("remesh", "REMESH")
rm.mode = "VOXEL"
rm.voxel_size = 0.0045
apply_mods(head)

def brushes(ob, items):
    """items: (kind, pts, radius, amount). kind 'n' pushes along the normal, a
    Vector pushes along that direction. pts: one point or a polyline."""
    me = ob.data
    me.update()
    co = [v.co.copy() for v in me.vertices]
    nr = [v.normal.copy() for v in me.vertices]
    for kind, pts, rad, amt in items:
        if not isinstance(pts, list):
            pts = [pts]
        pts = [Vector(p) for p in pts]
        segs = list(zip(pts[:-1], pts[1:])) if len(pts) > 1 else [(pts[0], pts[0])]
        for i, v in enumerate(co):
            best = 1e9
            for a, b in segs:
                ab = b - a
                t = 0.0 if ab.length < 1e-9 else max(0.0, min(1.0, (v - a).dot(ab) / ab.length_squared))
                best = min(best, (v - (a + ab * t)).length)
            if best < rad * 2.2:
                w = math.exp(-(best / rad) ** 2)
                d = nr[i] if kind == "n" else Vector(kind)
                co[i] = v + d * amt * w
    for i, v in enumerate(me.vertices):
        v.co = co[i]
    me.update()

def surf_pt(x, z, ydef=0.2):
    dg2 = bpy.context.evaluated_depsgraph_get()
    bv = BVHTree.FromObject(head, dg2)
    hit = bv.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
    return Vector((x, hit[0].y if hit[0] else ydef, z))

S = surf_pt
brushes(head, [
    ("n", [S(-0.11, 2.1), S(-0.06, 2.115), S(0, 2.105), S(0.06, 2.115), S(0.11, 2.1)], 0.02, 0.008),   # brow ridge
    ("n", [S(-0.1, 2.085), S(-0.068, 2.092), S(-0.04, 2.082)], 0.01, -0.006),                       # crease over eyes
    ("n", [S(0.1, 2.085), S(0.068, 2.092), S(0.04, 2.082)], 0.01, -0.006),
    ("n", [S(0, 2.03), S(0, 2.06), S(0, 2.09)], 0.018, 0.004),                                      # nose bridge ridge
    ("n", [S(-0.02, 2.13), S(-0.012, 2.1)], 0.008, -0.003),                                          # frown lines
    ("n", [S(0.02, 2.13), S(0.012, 2.1)], 0.008, -0.003),
    ("n", [S(0, 1.968), S(0, 1.945), S(0, 1.928)], 0.007, -0.009),                                   # philtrum splits the pads
    ("n", [S(-0.1, 1.905), S(-0.075, 1.915), S(-0.04, 1.927), S(0, 1.93), S(0.04, 1.927), S(0.075, 1.915), S(0.1, 1.905)], 0.006, -0.009),  # lip line
    ("n", [S(-0.022, 1.978)], 0.008, -0.009),                                                       # nostrils
    ("n", [S(0.022, 1.978)], 0.008, -0.009),
    ("n", [S(-0.04, 1.942)], 0.022, 0.006),                                                         # whisker pads puff
    ("n", [S(0.04, 1.942)], 0.022, 0.006),
    ("n", [S(-0.05, 2.0), S(-0.035, 2.03)], 0.012, -0.004),                                        # muzzle/cheek fold
    ("n", [S(0.05, 2.0), S(0.035, 2.03)], 0.012, -0.004),
    ("n", [S(-0.12, 2.0), S(-0.13, 1.96)], 0.03, 0.006),                                           # cheek fullness
    ("n", [S(0.12, 2.0), S(0.13, 1.96)], 0.03, 0.006),
])
# cut the mouth half-open (a slit under the lip line, front of the muzzle)
bm = bmesh.new()
bm.from_mesh(head.data)
kill = []
for f in bm.faces:
    c = f.calc_center_median()
    if c.y > 0.13 and ((c.x / 0.062) ** 2 + ((c.z - (MOUTH_Z - 0.005)) / 0.009) ** 2) < 1.0:
        kill.append(f)
bmesh.ops.delete(bm, geom=kill, context="FACES")
bnd = [v for v in bm.verts if v.is_boundary]
for _ in range(3):
    bmesh.ops.smooth_vert(bm, verts=bnd, factor=0.6, use_axis_x=True, use_axis_y=True, use_axis_z=True)
# lips roll inwards a little
for v in bnd:
    v.co.y -= 0.004
bm.to_mesh(head.data)
bm.free()
dec = head.modifiers.new("dec", "DECIMATE")
dec.ratio = 0.3
apply_mods(head)
head.data.materials.clear()
for k in ("fur", "furlight", "furshade", "nose", "lip", "noserim"):
    head.data.materials.append(M[k])
FI = {"fur": 0, "furlight": 1, "furshade": 2, "nose": 3, "lip": 4, "noserim": 5}
bm = bmesh.new()
bm.from_mesh(head.data)
edge_pts = [v.co.copy() for v in bm.verts if v.is_boundary]
for f in bm.faces:
    f.smooth = True
    c = f.calc_center_median()
    # T-shaped nose leather: wide pad at the tip narrowing up the bridge
    nose = c.y > 0.21 and c.z > 1.955 and c.z < 2.008 and abs(c.x) < 0.05 - max(0.0, c.z - 1.986) * 1.5
    noserim = c.y > 0.2 and 1.95 < c.z < 2.012 and abs(c.x) < 0.056 - max(0.0, c.z - 1.986) * 1.5 and not nose
    lipd = min([(c - p).length for p in edge_pts] or [1]) < 0.009
    lipline = abs(c.z - (1.93 - abs(c.x) * 0.3)) < 0.004 and c.y > 0.17
    if nose:
        f.material_index = FI["nose"]
    elif noserim:
        f.material_index = FI["noserim"]
    elif lipd or lipline:
        f.material_index = FI["lip"]
    elif c.y > 0.15 and c.z < 1.97:
        f.material_index = FI["furlight"]          # whiter muzzle and chin
    elif c.y > 0.12 and 2.035 < c.z < 2.1 and 0.035 < abs(c.x) < 0.11:
        f.material_index = FI["furshade"]          # soft shading round the eyes
    elif c.y > 0.16 and 1.985 < c.z < 2.04 and 0.03 < abs(c.x) < 0.06:
        f.material_index = FI["furshade"]          # lion "tear lines" down the sides of the nose
    else:
        f.material_index = FI["fur"]
bm.to_mesh(head.data)
bm.free()
dg = bpy.context.evaluated_depsgraph_get()
hbvh = BVHTree.FromObject(head, dg)

def hsurf(x, z, off=0.0):
    hit = hbvh.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
    y = hit[0].y if hit[0] else 0.2
    return Vector((x, y + off, z))

mouth_z = MOUTH_Z
parts_head = []
# mouth interior, tongue, fangs and small incisors
mo_front = hsurf(0, MOUTH_Z - 0.005).y
parts_head.append(ellipsoid("MouthIn", (0, mo_front - 0.05, MOUTH_Z - 0.006), (0.055, 0.045, 0.02), M["mouth"]))
parts_head.append(ellipsoid("MouthInTongue", (0, mo_front - 0.045, MOUTH_Z - 0.016), (0.032, 0.035, 0.007), M["tongue"]))
for fx in (-0.036, 0.036):
    top = hsurf(fx, MOUTH_Z + 0.004, -0.012)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.0065, radius2=0.0008, depth=0.024, location=top - Vector((0, 0, 0.01)), rotation=(math.pi, 0, 0))
    fang = bpy.context.active_object
    fang.name = "Fang"
    set_mat(fang, M["teeth"])
    parts_head.append(fang)
    bot = hsurf(fx * 0.85, MOUTH_Z - 0.014, -0.014)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.0055, radius2=0.0008, depth=0.018, location=bot + Vector((0, 0, 0.006)))
    lf = bpy.context.active_object
    lf.name = "MouthInFangLow"
    set_mat(lf, M["teeth"])
    parts_head.append(lf)
for ix in (-0.018, -0.006, 0.006, 0.018):
    parts_head.append(ellipsoid("Fang", hsurf(ix, MOUTH_Z + 0.001, -0.01), (0.005, 0.004, 0.006), M["teeth"], 8, 5))
# eyes: wet amber eyeballs, dark lid rims
eyes = []
for ex in (-0.068, 0.068):
    p = hsurf(ex, 2.062, -0.016)
    eyes.append(ellipsoid("Eye", p, (0.022, 0.016, 0.018), M["eye"], 14, 10))
    eyes.append(ellipsoid("Pupil", p + Vector((0, 0.0135, 0)), (0.008, 0.004, 0.011), M["pupil"], 10, 6))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.021, minor_radius=0.0035, major_segments=18, minor_segments=5,
                                     location=p + Vector((0, 0.004, 0)), rotation=(math.pi / 2, 0, 0))
    rim = bpy.context.active_object
    rim.name = "EyeRim"
    rim.scale = (1.15, 1.0, 0.82)
    set_mat(rim, M["lip"])
    eyes.append(rim)
parts_head += eyes
# ears: rounded cups, mostly buried in the mane
for ex in (-1, 1):
    ear = ellipsoid("Ear", (0, 0, 0), (0.046, 0.02, 0.048), M["fur"], 12, 8)
    inner = ellipsoid("EarIn", (0, 0.016, -0.002), (0.03, 0.008, 0.032), M["furshade"], 10, 6)
    for o_ in (ear, inner):
        o_.rotation_euler = (0.25, 0.0, -0.45 * ex)
        o_.location = (0.13 * ex, -0.045, 2.17)
    parts_head += [ear, inner]
# whiskers and their dark spots
wbm = bmesh.new()
for sx in (-1, 1):
    for k in range(7):
        x = sx * (0.022 + 0.007 * (k % 4))
        z = 1.935 + 0.009 * (k // 4) + random.uniform(-0.003, 0.003)
        root = hsurf(x, z, -0.002)
        d = Vector((sx * 1.0, random.uniform(0.1, 0.5), random.uniform(-0.25, 0.1))).normalized()
        L = random.uniform(0.09, 0.15)
        pts = [root + d * L * t + Vector((0, 0, -1)) * (t * t) * L * 0.15 for t in (0, 0.33, 0.66, 1.0)]
        tube(wbm, pts, [0.0011, 0.0009, 0.0006, 0.0003], 3, 0)
        parts_head.append(ellipsoid("WhiskerSpot", hsurf(x, z, -0.003), (0.0025, 0.002, 0.0025), M["lip"], 6, 4))
wme = bpy.data.meshes.new("Whiskers")
wbm.to_mesh(wme)
wbm.free()
whiskers = new_obj("Whiskers", wme)
set_mat(whiskers, M["whisker"])
parts_head.append(whiskers)

# mane: a soft inner volume (so nothing shows through) + ~1500 strand cards in
# three layers: shaded inner, mid and bright outer. Long and flowing, down to
# the chest like the reference.
mane_mass = metaball("ManeMass", [
    ("ELLIPSOID", (0, -0.1, 2.02), 0.21, (1.12, 1.0, 1.05)),
    ("ELLIPSOID", (0, -0.06, 1.82), 0.19, (1.25, 1.0, 0.9)),
    ("ELLIPSOID", (0, 0.06, 1.74), 0.13, (1.2, 0.8, 0.9)),
], M["furshade"], 0.02)
cbm = bmesh.new()
uvl = cbm.loops.layers.uv.new("UVMap")
card_count = [0]

def card(root, flow, length, width, mat_i, out_dir, twist=0.0, droop=0.5, nseg=5, wave=0.0):
    side = flow.cross(out_dir)
    if side.length < 1e-4:
        side = flow.orthogonal()
    side.normalize()
    side = Matrix.Rotation(twist, 3, flow) @ side
    pts = []
    for k in range(nseg + 1):
        t = k / nseg
        pts.append(root + flow * length * t + Vector((0, 0, -1)) * (t * t) * length * droop + out_dir * 0.03 * t
                   + side * math.sin(t * math.pi * 1.5) * wave * length)
    left, right = [], []
    for k, p in enumerate(pts):
        t = k / nseg
        w = width * (1.0 - 0.45 * t)
        left.append(cbm.verts.new(p - side * w * 0.5))
        right.append(cbm.verts.new(p + side * w * 0.5))
    for k in range(nseg):
        f = cbm.faces.new((left[k], right[k], right[k + 1], left[k + 1]))
        f.material_index = mat_i
        f.smooth = True
        v0, v1 = 1.0 - k / nseg, 1.0 - (k + 1) / nseg
        for loop, uv in zip(f.loops, ((0, v0), (1, v0), (1, v1), (0, v1))):
            loop[uvl].uv = uv
    card_count[0] += 1

golden = math.pi * (3 - math.sqrt(5))
for layer, (n, rscale, mat_i, lmul) in enumerate(((520, 0.92, 1, 0.9), (560, 1.0, 0, 1.0), (420, 1.08, 0, 1.08))):
    for i in range(n):
        yy = 1 - (i + 0.5) / n * 2
        r = math.sqrt(max(0.0, 1 - yy * yy))
        th = golden * i + layer * 0.7
        d = Vector((math.cos(th) * r, math.sin(th) * r, yy))
        if d.y > 0.42 and d.z < 0.55:
            continue            # keep the face clear
        if d.z < -0.75 and d.y < 0.2:
            continue
        root = HC + Vector((d.x * 0.18 * rscale, d.y * 0.17 * rscale - 0.035, d.z * 0.19 * rscale))
        down = (1 - d.z) * 0.5                # 0 at the crown, 1 underneath
        length = (0.11 + 0.24 * down) * lmul * random.uniform(0.85, 1.2)
        if d.y > 0.2:
            length *= 0.75                   # cheek ruff shorter
        outward = Vector((d.x, d.y * 0.7, d.z)).normalized()
        flow = (outward * 0.85 + Vector((0, -0.45, -0.5))).normalized()
        flow = (flow + Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1))) * 0.15).normalized()
        card(root, flow, length, random.uniform(0.06, 0.095), mat_i, outward, random.uniform(-0.6, 0.6), random.uniform(0.35, 0.7), wave=random.uniform(-0.25, 0.25))
# chest mane: long locks from under the chin and neck falling onto the shirt
for i in range(260):
    a = random.uniform(-1.25, 1.25)
    root = Vector((math.sin(a) * 0.13, 0.03 + math.cos(a) * 0.09, 1.86 + random.uniform(-0.04, 0.04)))
    flow = Vector((math.sin(a) * 0.2, 0.22, -1)).normalized()
    card(root, flow, random.uniform(0.15, 0.3), random.uniform(0.06, 0.09), 0 if random.random() < 0.7 else 1,
         Vector((math.sin(a), math.cos(a), 0)).normalized(), random.uniform(-0.4, 0.4), 0.15, wave=random.uniform(-0.3, 0.3))
# face frame: short fur fringe around the cheeks blending face into mane
for i in range(140):
    a = random.uniform(-2.3, 2.3)
    p = Vector((math.sin(a) * 0.135, 0.07, 2.0 + math.cos(a) * 0.105))
    root = hsurf(p.x, p.z, -0.022) if abs(p.x) < 0.12 else p + Vector((0, -0.03, 0))
    out = Vector((math.sin(a), -0.5, math.cos(a))).normalized()
    flow = (out + Vector((0, -0.8, -0.2))).normalized()
    card(root, flow, random.uniform(0.045, 0.075), random.uniform(0.028, 0.04), 0, Vector((math.sin(a), 0.6, math.cos(a))).normalized(), random.uniform(-0.2, 0.2), 0.25)
cme = bpy.data.meshes.new("ManeCards")
cbm.to_mesh(cme)
cbm.free()
locks = new_obj("ManeCards", cme)
locks.data.materials.append(M["card"])
locks.data.materials.append(M["card2"])
print("MANE_CARDS", card_count[0])
clumps = ellipsoid("ManeSpacer", HC, (0.01, 0.01, 0.01), M["furshade"], 4, 3)   # placeholder (kept for binding code)


# sunglasses (own object so the game can take them off)
gl_parts = []
def lens_centre(ex):
    ys = [hsurf(ex + 0.04 * math.cos(a), 2.065 + 0.04 * math.sin(a)).y for a in [k * math.pi / 4 for k in range(8)]]
    ys.append(hsurf(ex, 2.065).y)
    return Vector((ex, max(ys) + 0.012, 2.065))

for ex in (-0.07, 0.07):
    c = lens_centre(ex)
    gl_parts.append(torus("Rim", c, 0.044, 0.0055, M["gold"], (math.pi / 2, 0, 0), 20, 6))
    gl_parts.append(ellipsoid("LensG", c + Vector((0, -0.002, 0)), (0.042, 0.006, 0.042), M["lens"], 16, 6))
    arm_from = c + Vector((math.copysign(0.044, ex), 0, 0.005))
    arm_to = Vector((math.copysign(0.17, ex), -0.03, 2.085))
    mid = (arm_from + arm_to) / 2
    L = (arm_to - arm_from).length
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.004, depth=L, location=mid)
    cy = bpy.context.active_object
    cy.rotation_euler = (arm_to - arm_from).to_track_quat("Z", "Y").to_euler()
    set_mat(cy, M["gold"])
    gl_parts.append(cy)
br_a = lens_centre(-0.07) + Vector((0.044, 0, 0.012))
br_b = lens_centre(0.07) + Vector((-0.044, 0, 0.012))
bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.004, depth=(br_b - br_a).length + 0.01, location=(br_a + br_b) / 2,
                                    rotation=(0, math.pi / 2, 0))
bridge = bpy.context.active_object
set_mat(bridge, M["gold"])
gl_parts.append(bridge)

# ---------------------------------------------------------------- skeleton
rig_data = bpy.data.armatures.new("Rig")
rig = new_obj("Rig", rig_data)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
eb = rig_data.edit_bones

def bone(name, h, t, parent=None):
    b = eb.new(name)
    b.head = h
    b.tail = t
    if parent:
        b.parent = eb[parent]
    return b

bone("hips", (0, 0, 0.95), (0, 0, 1.08))
bone("torso", (0, 0, 0.97), (0, 0, 1.68), "hips")
bone("head", (0, 0, 1.75), (0, 0, 2.15), "torso")
bone("jaw", (0, 0.05, 1.93), (0, 0.2, 1.88), "head")
for s, sx in (("l", -1), ("r", 1)):
    bone("arm_" + s, (AX * sx, 0, 1.61), (0.39 * sx, 0.01, 1.27), "torso")
    bone("elbow_" + s, (0.39 * sx, 0.01, 1.27), (0.39 * sx, 0.02, 0.92), "arm_" + s)
    bone("leg_" + s, (0.138 * sx, 0, 0.95), (0.14 * sx, 0.01, 0.53), "hips")
    bone("knee_" + s, (0.14 * sx, 0.01, 0.53), (0.14 * sx, 0, 0.1), "leg_" + s)
bpy.ops.object.mode_set(mode="OBJECT")
rig.select_set(False)

def bind_whole(ob, bone_name):
    vg = ob.vertex_groups.new(name=bone_name)
    vg.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")

def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    j = bpy.context.active_object
    j.name = name
    return j

# body: automatic weights (heat), jaw excluded
rig_data.bones["jaw"].use_deform = False
rig_data.bones["head"].use_deform = False
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
body.parent = None
for md in list(body.modifiers):
    body.modifiers.remove(md)
rig_data.bones["jaw"].use_deform = True
rig_data.bones["head"].use_deform = True

for o in parts_torso:
    bind_whole(o, "torso")
for o in parts_l:
    bind_whole(o, "elbow_l")
for o in parts_r:
    bind_whole(o, "elbow_r")
for o in shoes_l:
    bind_whole(o, "knee_l")
for o in shoes_r:
    bind_whole(o, "knee_r")
for o in parts_head + [mane_mass, clumps]:
    bind_whole(o, "head")
vg_lh = locks.vertex_groups.new(name="head")
vg_lt = locks.vertex_groups.new(name="torso")
for v in locks.data.vertices:
    w = min(1.0, max(0.0, (v.co.z - 1.7) / 0.18))
    if w > 0.0:
        vg_lh.add([v.index], w, "REPLACE")
    if w < 1.0:
        vg_lt.add([v.index], 1.0 - w, "REPLACE")
for o in parts_head:
    if o.name.startswith(("MouthIn", "Fang")):
        o.vertex_groups.clear()
        bind_whole(o, "jaw" if o.name.startswith("MouthIn") else "head")
# head mesh: lower jaw to the jaw bone, neck blends into the torso
vg_h = head.vertex_groups.new(name="head")
vg_j = head.vertex_groups.new(name="jaw")
vg_t = head.vertex_groups.new(name="torso")
for v in head.data.vertices:
    z, y = v.co.z, v.co.y
    if z < mouth_z - 0.006 and y > 0.04 and z > 1.83:
        vg_j.add([v.index], 1.0, "REPLACE")
    else:
        w = min(1.0, max(0.0, (z - 1.72) / 0.12))
        vg_h.add([v.index], w, "REPLACE")
        if w < 1.0:
            vg_t.add([v.index], 1.0 - w, "REPLACE")
for o in gl_parts:
    bind_whole(o, "head")

sheru = join([body] + parts_torso + parts_l + parts_r + shoes_l + shoes_r + [head] + parts_head + [locks, mane_mass, clumps], "Sheru")
glasses = join(gl_parts, "Glasses")
for o in (sheru, glasses):
    o.parent = rig
    md = o.modifiers.new("Armature", "ARMATURE")
    md.object = rig
tris = sum(len(p.vertices) - 2 for p in sheru.data.polygons) + sum(len(p.vertices) - 2 for p in glasses.data.polygons)
print("SHERU_TRIS", tris)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_skins=True,
                          export_animations=False, export_apply=False, use_selection=False)
print("EXPORTED", OUT)
