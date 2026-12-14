"""Builds the hero model of Sheru (white lion in a white suit) in Blender and
exports art/sheru/sheru.glb with a skeleton that matches CharacterModel's rig.

Run:  blender -b -P art_src/sheru_model.py -- art/sheru/sheru.glb
Coordinates: Blender, character faces +Y (glTF export turns that into Godot -Z),
right hand on +X, feet at z=0. Joint positions mirror actors/character_model.gd
(build 1.15): hips 0.95, shoulders 1.61, elbows 1.27, knees 0.53, neck 1.75.
"""
import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp/sheru.glb"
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
radii = [(0.2, 0.14), (0.195, 0.135), (0.285, 0.165), (0.29, 0.155), (0.09, 0.085),
         (0.135, 0.12), (0.112, 0.11), (0.078, 0.078), (0.062, 0.062),
         (0.135, 0.12), (0.112, 0.11), (0.078, 0.078), (0.062, 0.062),
         (0.115, 0.115), (0.075, 0.078), (0.058, 0.06),
         (0.115, 0.115), (0.075, 0.078), (0.058, 0.06)]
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
# jacket skirt flaring over the hips
skirt = bpy.data.meshes.new("Skirt")
bm = bmesh.new()
rings_z = [1.04, 0.95, 0.86, 0.78]
rads = [(0.2, 0.145), (0.205, 0.15), (0.215, 0.158), (0.222, 0.162)]
rings = []
for z, (rx, ry) in zip(rings_z, rads):
    ring = [bm.verts.new((math.cos(2 * math.pi * k / 24) * rx, math.sin(2 * math.pi * k / 24) * ry, z)) for k in range(24)]
    rings.append(ring)
for i in range(len(rings) - 1):
    for k in range(24):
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
    meP = bpy.data.meshes.new(name)
    bmp.to_mesh(meP)
    bmp.free()
    ob = new_obj(name, meP)
    sw = ob.modifiers.new("sw", "SHRINKWRAP")
    sw.target = body
    sw.offset = off
    sub2 = ob.modifiers.new("sub", "SUBSURF")
    sub2.levels = 2
    so = ob.modifiers.new("so", "SOLIDIFY")
    so.thickness = 0.006
    apply_mods(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    set_mat(ob, m)
    return ob

shirt = panel("Shirt", [(-0.085, 1.68), (0.085, 1.68), (0.0, 1.22)], M["shirt"], 0.004)
lapL = panel("LapelL", [(-0.085, 1.69), (-0.15, 1.6), (-0.11, 1.42), (-0.015, 1.2), (-0.03, 1.32), (-0.07, 1.52)], M["lapel"], 0.009)
lapR = panel("LapelR", [(0.085, 1.69), (0.07, 1.52), (0.03, 1.32), (0.015, 1.2), (0.11, 1.42), (0.15, 1.6)], M["lapel"], 0.009)
parts_torso = [shirt, lapL, lapR, skirt_ob]
for z in (1.13, 1.02):
    parts_torso.append(ellipsoid("Button", surf(0.0, z, 0.006), (0.012, 0.006, 0.012), M["lapel"], 10, 6))
pin = ellipsoid("Pin", surf(-0.14, 1.5, 0.014), (0.016, 0.008, 0.016), M["gold"], 10, 6)
parts_torso.append(pin)
# layered gold chains: three strands of links hanging from the neck
for s_i, dip in enumerate((1.53, 1.46, 1.38)):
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
    x = 0.39 * sx
    hand = metaball("Hand", [
        ("ELLIPSOID", (x, 0.02, 0.9), 0.07, (0.75, 0.6, 1.0)),
        ("BALL", (x - 0.012 * sx, 0.03, 0.83), 0.035),
        ("BALL", (x + 0.0, 0.035, 0.825), 0.035),
        ("BALL", (x + 0.014 * sx, 0.03, 0.83), 0.033),
        ("BALL", (x + 0.026 * sx, 0.02, 0.84), 0.03),
        ("BALL", (x - 0.03 * sx, 0.055, 0.88), 0.028),
    ], M["fur"], 0.008)
    lst.append(hand)
    lst.append(torus("Cuff", (x, 0.02, 0.965), 0.054, 0.01, M["shirt"], (0, 0, 0), 16, 5))
    if sx < 0:
        lst.append(torus("Watch", (x, 0.02, 0.945), 0.056, 0.012, M["gold"], (0, 0, 0), 16, 5))
        lst.append(ellipsoid("WatchFace", (x - 0.0, 0.07, 0.945), (0.024, 0.01, 0.024), M["gold"], 12, 6))
# shoes
shoes_l = [ellipsoid("ShoeL", (-0.14, 0.05, 0.05), (0.07, 0.14, 0.055), M["shoe"])]
shoes_r = [ellipsoid("ShoeR", (0.14, 0.05, 0.05), (0.07, 0.14, 0.055), M["shoe"])]

# ---------------------------------------------------------------- head
HC = Vector((0, -0.01, 2.03))
head = metaball("Head", [
    ("ELLIPSOID", (0, -0.02, 2.04), 0.2, (1.0, 1.0, 1.02)),
    ("ELLIPSOID", (0, 0.14, 1.965), 0.12, (1.0, 1.1, 0.82)),
    ("BALL", (-0.055, 0.205, 1.94), 0.072),
    ("BALL", (0.055, 0.205, 1.94), 0.072),
    ("BALL", (0, 0.16, 1.875), 0.065),
    ("ELLIPSOID", (0, 0.16, 2.05), 0.08, (0.85, 1.4, 0.7)),
    ("ELLIPSOID", (0, 0.12, 2.105), 0.1, (1.55, 0.6, 0.5)),
    ("BALL", (-0.12, 0.08, 2.0), 0.09),
    ("BALL", (0.12, 0.08, 2.0), 0.09),
    ("ELLIPSOID", (0, -0.01, 1.8), 0.1, (1.0, 1.0, 1.4)),
    ("BALL", (-0.068, 0.17, 2.07), 0.03, None, 2.0, True),
    ("BALL", (0.068, 0.17, 2.07), 0.03, None, 2.0, True),
], M["fur"], 0.011)
dg = bpy.context.evaluated_depsgraph_get()
hbvh = BVHTree.FromObject(head, dg)

def hsurf(x, z, off=0.0):
    hit = hbvh.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
    y = hit[0].y if hit[0] else 0.2
    return Vector((x, y + off, z))

parts_head = []
nose_p = hsurf(0, 1.985, -0.012)
parts_head.append(ellipsoid("Nose", nose_p, (0.045, 0.03, 0.03), M["nose"]))
parts_head.append(ellipsoid("NoseBridge", hsurf(0, 2.02, -0.01), (0.022, 0.02, 0.035), M["nose"], 10, 6))
mouth_z = 1.905
parts_head.append(ellipsoid("MouthIn", hsurf(0, mouth_z, -0.02), (0.06, 0.03, 0.018), M["mouth"]))
for fx in (-0.035, 0.035):
    parts_head.append(ellipsoid("Fang", hsurf(fx, mouth_z + 0.006, -0.005), (0.007, 0.007, 0.016), M["teeth"], 8, 6))
eyes = []
for ex in (-0.068, 0.068):
    p = hsurf(ex, 2.07, -0.012)
    eyes.append(ellipsoid("Eye", p, (0.026, 0.018, 0.024), M["eye"], 12, 8))
    eyes.append(ellipsoid("Pupil", p + Vector((0, 0.014, 0)), (0.009, 0.006, 0.014), M["pupil"], 8, 6))
parts_head += eyes
for ex in (-0.16, 0.16):
    parts_head.append(ellipsoid("Ear", (ex, -0.02, 2.2), (0.045, 0.025, 0.05), M["fur"], 10, 6))

# mane: soft inner mass + hundreds of flowing locks
mane_mass = metaball("ManeMass", [
    ("ELLIPSOID", (0, -0.1, 2.02), 0.22, (1.1, 1.0, 1.05)),
    ("ELLIPSOID", (0, -0.06, 1.8), 0.18, (1.2, 1.0, 0.9)),
], M["mane2"], 0.02)
# soft clumps that flow from the scalp outwards and down (the mane silhouette)
mb = bpy.data.metaballs.new("ManeClumps")
mb.resolution = 0.014
mb.render_resolution = 0.014
mbo = new_obj("ManeClumps_mb", mb)
gold_a = math.pi * (3 - math.sqrt(5))
NC = 170
for i in range(NC):
    yy = 1 - (i / (NC - 1)) * 2
    r = math.sqrt(1 - yy * yy)
    d = Vector((math.cos(gold_a * i) * r, math.sin(gold_a * i) * r, yy))
    if d.y > 0.34 and d.z < 0.5:
        continue
    if d.z < -0.85 and d.y < 0.1:
        continue
    root = HC + Vector((d.x * 0.2, d.y * 0.18 - 0.03, d.z * 0.21))
    length = 0.16 + 0.18 * (1 - d.z) * 0.5 + random.uniform(-0.02, 0.04)
    if d.y > 0.15:
        length *= 0.7
    flow = (Vector((d.x * 1.1, d.y * 0.5 - 0.3, d.z * 0.35)) + Vector((0, -0.1, -0.5))).normalized()
    for seg in range(2):
        el = mb.elements.new(type="ELLIPSOID")
        t = 0.3 + seg * 0.4
        el.co = root + flow * length * t + Vector((0, 0, -1)) * t * t * length * 0.4
        el.radius = 0.075 * (1.0 - seg * 0.35)
        el.size_x, el.size_y, el.size_z = 0.55, 0.55, 1.0 + length * 3
        el.rotation = flow.to_track_quat("Z", "Y")
        el.stiffness = 1.6
bpy.context.view_layer.objects.active = mbo
mbo.select_set(True)
bpy.ops.object.convert(target="MESH")
clumps = bpy.context.active_object
clumps.name = "ManeClumps"
dec = clumps.modifiers.new("dec", "DECIMATE")
dec.ratio = 0.35
apply_mods(clumps)
for p in clumps.data.polygons:
    p.use_smooth = True
set_mat(clumps, M["mane"])
clumps.select_set(False)
bm = bmesh.new()
mane_me = bpy.data.meshes.new("ManeLocks")
golden = math.pi * (3 - math.sqrt(5))
N = 110

def lock(root, flow, length, r0, mat_i, curl):
    side = flow.cross(Vector((0, 0, 1)))
    if side.length < 0.01:
        side = Vector((1, 0, 0))
    side.normalize()
    pts = []
    for k in range(7):
        t = k / 6
        p = root + flow * length * t + Vector((0, 0, -1)) * (t * t) * length * 0.5
        p += side * math.sin(t * math.pi * 1.2) * curl * length
        pts.append(p)
    tube(bm, pts, [r0 * (1 - (k / 6) ** 1.4 * 0.92) for k in range(7)], 5, mat_i)

for i in range(N):
    yy = 1 - (i / (N - 1)) * 2
    r = math.sqrt(1 - yy * yy)
    th = golden * i
    d = Vector((math.cos(th) * r, math.sin(th) * r, yy))   # direction from head centre (y = forward)
    if d.y > 0.36 and d.z < 0.5:
        continue          # keep the face clear
    if d.z < -0.8 and d.y < 0.1:
        continue
    root = HC + Vector((d.x * 0.19, d.y * 0.18 - 0.03, d.z * 0.2))
    length = 0.14 + 0.2 * (1 - d.z) * 0.5 + random.uniform(-0.02, 0.05)
    if d.y > 0.15:
        length *= 0.7
    flow = (Vector((d.x * 1.1, d.y * 0.5 - 0.3, d.z * 0.35)) + Vector((0, -0.1, -0.5))).normalized()
    curl = random.uniform(-0.12, 0.12)
    mi = 0 if random.random() < 0.7 else 1
    # each lock is a clump of three strands
    for c in range(2):
        off = Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1))) * 0.018
        lock(root + off, (flow + off * 2).normalized(), length * random.uniform(0.85, 1.1), random.uniform(0.032, 0.045), mi, curl)
# chest ruff: locks that fall from under the chin onto the shirt
for i in range(26):
    a = random.uniform(-0.9, 0.9)
    root = Vector((math.sin(a) * 0.12, 0.1 + math.cos(a) * 0.045, 1.84 + random.uniform(-0.02, 0.03)))
    flow = Vector((math.sin(a) * 0.25, 0.25, -1)).normalized()
    lock(root, flow, random.uniform(0.1, 0.17), 0.035, 0, random.uniform(-0.1, 0.1))
bm.to_mesh(mane_me)
bm.free()
locks = new_obj("ManeLocks", mane_me)
locks.data.materials.append(M["mane"])
locks.data.materials.append(M["mane2"])

# sunglasses (own object so the game can take them off)
gl_parts = []
def lens_centre(ex):
    ys = [hsurf(ex + 0.04 * math.cos(a), 2.07 + 0.04 * math.sin(a)).y for a in [k * math.pi / 4 for k in range(8)]]
    ys.append(hsurf(ex, 2.07).y)
    return Vector((ex, max(ys) + 0.014, 2.07))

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
for o in parts_head + [locks, mane_mass, clumps]:
    bind_whole(o, "head")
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
    if z < mouth_z - 0.008 and y > 0.06 and z > 1.83:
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
