"""Builds sculpted, rigged 3D models for the supporting cast from data/cast.json.

Run:  blender -b -P art_src/cast_models.py -- <project dir> [cast ids...]
Writes art/<id>/<id>.glb for each id (all non-hero characters when no ids given).
Same skeleton and joint layout as art_src/sheru_model.py, so CharacterModel can
drive any of them. NPC budget: roughly 6-12k triangles each.
Fields read from cast.json: species, body, mane, eyes, clothes, pants, coat,
height (scaled in game), build, style (shirt/suit/tux/kurta/coat/saree/uniform),
female, antlers.
"""
import bpy, bmesh, math, random, sys, json, os
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["."]
ROOT = ARGS[0]
ONLY = ARGS[1:]
CAST = json.load(open(os.path.join(ROOT, "data/cast.json")))["sets"]["reel"]["characters"]
SKIP = {"sheru"}   # hero model has its own script


def lin(h):
    h = h.lstrip("#")
    if len(h) == 3:
        h = "".join(ch * 2 for ch in h)
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def shade(h, f):
    h = h.lstrip("#")
    if len(h) == 3:
        h = "".join(ch * 2 for ch in h)
    c = [int(h[i:i + 2], 16) for i in (0, 2, 4)]
    if f >= 0:
        c = [int(x + (255 - x) * f) for x in c]
    else:
        c = [int(x * (1 + f)) for x in c]
    return "#%02x%02x%02x" % tuple(max(0, min(255, x)) for x in c)


class B:
    """Per-character build context."""

    def __init__(self, cid, c):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.col = bpy.context.collection
        self.cid = cid
        self.c = c
        self.mats = {}
        random.seed(hash(cid) & 0xffff)

    def mat(self, hexcol, metal=0.0, rough=0.7):
        key = (hexcol, metal, rough)
        if key in self.mats:
            return self.mats[key]
        m = bpy.data.materials.new("M_" + hexcol.lstrip("#"))
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*lin(hexcol), 1)
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        self.mats[key] = m
        return m

    def apply_xform(self, ob):
        ob.data.transform(ob.matrix_basis)
        ob.matrix_basis.identity()

    def obj(self, name, me):
        ob = bpy.data.objects.new(name, me)
        self.col.objects.link(ob)
        return ob

    def set_mat(self, ob, m):
        ob.data.materials.clear()
        ob.data.materials.append(m)

    def apply(self, ob):
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        for md in list(ob.modifiers):
            bpy.ops.object.modifier_apply(modifier=md.name)
        ob.select_set(False)

    def smooth(self, ob):
        for p in ob.data.polygons:
            p.use_smooth = True

    def ell(self, name, center, size, m, seg=12, rings=8, rot=None):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
        for v in bm.verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
            if rot:
                v.co = rot @ v.co
            v.co += Vector(center)
        for f in bm.faces:
            f.smooth = True
        bm.to_mesh(me)
        bm.free()
        ob = self.obj(name, me)
        self.set_mat(ob, m)
        return ob

    def tube(self, name, pts, radii, m, nside=6):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            a = d.orthogonal().normalized()
            b = d.cross(a).normalized()
            rings.append([bm.verts.new(p + (a * math.cos(2 * math.pi * k / nside) + b * math.sin(2 * math.pi * k / nside)) * radii[i]) for k in range(nside)])
        for i in range(len(rings) - 1):
            for k in range(nside):
                f = bm.faces.new((rings[i][k], rings[i][(k + 1) % nside], rings[i + 1][(k + 1) % nside], rings[i + 1][k]))
                f.smooth = True
        tip = bm.verts.new(pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1])
        for k in range(nside):
            bm.faces.new((rings[-1][k], rings[-1][(k + 1) % nside], tip)).smooth = True
        bm.to_mesh(me)
        bm.free()
        ob = self.obj(name, me)
        self.set_mat(ob, m)
        return ob

    def meta(self, name, elems, m, res=0.016, decimate=None):
        mb = bpy.data.metaballs.new(name)
        mb.resolution = res
        mb.render_resolution = res
        # a lone element's surface sits well inside its radius; this pair of
        # settings puts the surface at ~0.92 r so sizes read as written
        mb.threshold = 0.3
        ob = self.obj(name + "_mb", mb)
        for e in elems:
            kind, co, r = e[0], e[1], e[2]
            el = mb.elements.new(type=kind)
            el.co = co
            el.radius = r * 1.35
            el.stiffness = 2.0
            if kind == "ELLIPSOID":
                el.size_x, el.size_y, el.size_z = e[3]
            if len(e) > 4 and e[4] is not None:
                el.rotation = e[4]
            if len(e) > 5 and e[5]:
                el.use_negative = True
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.convert(target="MESH")
        mo = bpy.context.active_object
        mo.name = name
        mo.select_set(False)
        if decimate:
            d = mo.modifiers.new("dec", "DECIMATE")
            d.ratio = decimate
            self.apply(mo)
        self.smooth(mo)
        self.set_mat(mo, m)
        return mo


def brushes(ob, items):
    """Sculpt brushes on a mesh. items: (kind, pts, radius, amount); kind 'n'
    pushes along the vertex normal. pts: one point or a polyline."""
    me = ob.data
    me.update()
    co = [v.co.copy() for v in me.vertices]
    nr = [v.normal.copy() for v in me.vertices]
    for kind, pts, rad, amt in items:
        pts = [Vector(p) for p in (pts if isinstance(pts, list) else [pts])]
        segs = list(zip(pts[:-1], pts[1:])) if len(pts) > 1 else [(pts[0], pts[0])]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))) - Vector((rad, rad, rad)) * 2.2
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts))) + Vector((rad, rad, rad)) * 2.2
        for i, v in enumerate(co):
            if v.x < lo.x or v.y < lo.y or v.z < lo.z or v.x > hi.x or v.y > hi.y or v.z > hi.z:
                continue
            best = 1e9
            for a, b_ in segs:
                ab = b_ - a
                t = 0.0 if ab.length < 1e-9 else max(0.0, min(1.0, (v - a).dot(ab) / ab.length_squared))
                best = min(best, (v - (a + ab * t)).length)
            if best < rad * 2.2:
                co[i] = v + (nr[i] if kind == "n" else Vector(kind)) * amt * math.exp(-(best / rad) ** 2)
    for i, v in enumerate(me.vertices):
        v.co = co[i]
    me.update()


_CARD_IMG = {}


def card_material(cid, tint):
    """Strand-card hair material, the shared strand texture tinted to this
    character's fur. Named ManeCard_* so the game's MaterialFX treats it as hair."""
    src = bpy.data.images.load(os.path.join(ROOT, "art/tex/strand_card.png"))
    w_, h_ = src.size
    px = list(src.pixels)
    t = [int(tint.lstrip("#")[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    base = 196.0 / 255.0
    for i in range(0, len(px), 4):
        for ch in range(3):
            px[i + ch] = min(1.0, px[i + ch] / base * t[ch] * 1.02)
    img = bpy.data.images.new("strand_" + cid, w_, h_, alpha=True)
    img.pixels = px
    path = os.path.join("/tmp", "strand_%s.png" % cid)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    img = bpy.data.images.load(path)
    m = bpy.data.materials.new("ManeCard_" + cid)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bs.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bs.inputs["Alpha"])
    bs.inputs["Roughness"].default_value = 0.75
    m.blend_method = "CLIP"
    m.alpha_threshold = 0.4
    m.use_backface_culling = False
    return m


HC = Vector((0, -0.01, 2.03))
FELINE = ("lion", "lioness", "tiger", "panther")
TAILS = {"lion": 0.62, "lioness": 0.62, "tiger": 0.75, "panther": 0.8, "dog": 0.5, "fox": 0.6, "monkey": 0.85, "deer": 0.12, "goat": 0.12, "buffalo": 0.45}


def build(cid, c):
    b = B(cid, c)
    sp = c.get("species", "dog")
    fur = c.get("body", "#999999")
    light = shade(fur, 0.35)
    dark = shade(fur, -0.45)
    clothes = c.get("clothes", "#555555")
    pants = c.get("pants", "#333333")
    style = c.get("style", "shirt")
    female = c.get("female", False)
    w = float(c.get("build", 1.0))
    M_fur = b.mat(fur, 0, 0.85)
    M_light = b.mat(light, 0, 0.85)
    M_dark = b.mat(dark, 0, 0.8)
    M_cl = b.mat(clothes, 0, 0.6)
    M_pa = b.mat(pants, 0, 0.6)
    M_shoe = b.mat("#2a2420" if style not in ("kurta",) else "#5a3a22", 0, 0.35)
    M_white = b.mat("#f4f1ea", 0, 0.5)
    M_black = b.mat("#141416", 0, 0.45)
    torso_parts, head_parts, parts_l, parts_r, shoe_l, shoe_r, tail_parts = [], [], [], [], [], [], []

    # ---------------- body
    AX = 0.33 * w
    sh = 0.82 if female else 1.0
    verts = [(0, 0, 0.95), (0, 0, 1.15), (0, 0.012, 1.38), (0, 0, 1.56), (0, 0, 1.70),
             (-0.27 * w * sh, 0, 1.62), (-AX, 0, 1.58), (-AX - 0.01, 0.01, 1.27), (-AX - 0.01, 0.02, 0.98),
             (0.27 * w * sh, 0, 1.62), (AX, 0, 1.58), (AX + 0.01, 0.01, 1.27), (AX + 0.01, 0.02, 0.98),
             (-0.12 * w, 0, 0.9), (-0.122 * w, 0.01, 0.53), (-0.122 * w, 0, 0.12),
             (0.12 * w, 0, 0.9), (0.122 * w, 0.01, 0.53), (0.122 * w, 0, 0.12)]
    edges = [(0, 1), (1, 2), (2, 3), (3, 4), (3, 5), (5, 6), (6, 7), (7, 8), (3, 9), (9, 10), (10, 11), (11, 12),
             (0, 13), (13, 14), (14, 15), (0, 16), (16, 17), (17, 18)]
    belly = 1.25 if w >= 1.3 else 1.0
    radii = [(0.19 * w * (1.08 if female else 1), 0.13), (0.17 * w * belly * (0.85 if female else 1), 0.13 * belly),
             (0.23 * w * sh, 0.15 * (1.08 if female else 1)), (0.24 * w * sh, 0.14), (0.08 * w, 0.078),
             (0.1 * w * sh, 0.09), (0.085 * w, 0.085), (0.064 * w, 0.064), (0.052 * w, 0.052)] * 1
    radii = radii + radii[5:9] + [(0.105 * w, 0.105), (0.07 * w, 0.072), (0.055, 0.056)] * 2
    me = bpy.data.meshes.new("Body")
    me.from_pydata(verts, edges, [])
    me.update()
    body = b.obj("Body", me)
    body.modifiers.new("skin", "SKIN")
    for i, v in enumerate(me.skin_vertices[0].data):
        v.radius = radii[i]
    me.skin_vertices[0].data[0].use_root = True
    body.modifiers.new("sub", "SUBSURF").levels = 1
    b.apply(body)
    b.smooth(body)
    body.data.materials.append(M_cl)
    body.data.materials.append(M_pa)
    body.data.materials.append(M_fur)
    for p in body.data.polygons:
        cz = p.center.z
        if cz > 1.7 and abs(p.center.x) < 0.13:
            p.material_index = 2
        elif cz < 0.93:
            p.material_index = 1
    dg = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(body, dg)

    def surf(x, z, off=0.0):
        hit = bvh.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
        return Vector((x, (hit[0].y if hit[0] else 0.14) + off, z))

    def panel(name, outline, m, off):
        bmp = bmesh.new()
        f = bmp.faces.new([bmp.verts.new(surf(x, z, off)) for x, z in outline])
        bmesh.ops.triangulate(bmp, faces=[f])
        # dense grid first, so the shrinkwrap can follow the curved chest
        # (a coarse panel cuts inside the body and the clothes poke through)
        bmesh.ops.subdivide_edges(bmp, edges=bmp.edges[:], cuts=5, use_grid_fill=True)
        mp = bpy.data.meshes.new(name)
        bmp.to_mesh(mp)
        bmp.free()
        ob = b.obj(name, mp)
        ob.modifiers.new("sub", "SUBSURF").levels = 1
        sw = ob.modifiers.new("sw", "SHRINKWRAP")
        sw.target = body
        sw.wrap_method = "NEAREST_SURFACEPOINT"
        sw.wrap_mode = "OUTSIDE_SURFACE"
        sw.offset = off + 0.003
        so = ob.modifiers.new("so", "SOLIDIFY")
        so.thickness = 0.004
        so.offset = 0.0
        b.apply(ob)
        b.smooth(ob)
        b.set_mat(ob, m)
        return ob

    def skirt(name, z_top, z_bot, r_top, r_bot, m, front_open=False):
        ms = bpy.data.meshes.new(name)
        bm = bmesh.new()
        n = 20
        zs = [z_top + (z_bot - z_top) * t for t in (0, 0.33, 0.66, 1)]
        rings = []
        for i, z in enumerate(zs):
            t = i / 3
            rx = r_top[0] + (r_bot[0] - r_top[0]) * t
            ry = r_top[1] + (r_bot[1] - r_top[1]) * t
            rings.append([bm.verts.new((math.sin(2 * math.pi * k / n) * rx, math.cos(2 * math.pi * k / n) * ry, z)) for k in range(n)])
        for i in range(3):
            for k in range(n):
                if front_open and k in (0,) :
                    continue
                bm.faces.new((rings[i][k], rings[i][(k + 1) % n], rings[i + 1][(k + 1) % n], rings[i + 1][k])).smooth = True
        bm.to_mesh(ms)
        bm.free()
        ob = b.obj(name, ms)
        ob.modifiers.new("so", "SOLIDIFY").thickness = 0.008
        b.apply(ob)
        b.set_mat(ob, m)
        return ob

    if style in ("suit", "tux"):
        shirt_c = "#f2efe8" if style == "tux" or clothes not in ("#f2efe6",) else "#202020"
        torso_parts.append(panel("ShirtV", [(-0.075, 1.68), (0.075, 1.68), (0.0, 1.25)], b.mat(shirt_c, 0, 0.5), 0.004))
        lap = b.mat(shade(clothes, -0.15 if style == "suit" else 0.08), 0, 0.35 if style == "tux" else 0.55)
        torso_parts.append(panel("LapL", [(-0.075, 1.69), (-0.14, 1.6), (-0.1, 1.42), (-0.012, 1.23), (-0.03, 1.34), (-0.062, 1.52)], lap, 0.01))
        torso_parts.append(panel("LapR", [(0.075, 1.69), (0.062, 1.52), (0.03, 1.34), (0.012, 1.23), (0.1, 1.42), (0.14, 1.6)], lap, 0.01))
        torso_parts.append(skirt("Jacket", 1.04, 0.8, (0.19 * w, 0.14), (0.21 * w, 0.155), M_cl))
        if style == "tux":
            for sx in (-1, 1):
                torso_parts.append(b.ell("Bow", surf(0.025 * sx, 1.655, 0.012), (0.026, 0.01, 0.016), M_black, 8, 6))
        else:
            tie = b.mat(c.get("tie", "#6a1a1a" if clothes != "#6a1a1a" else "#111111"), 0, 0.4)
            torso_parts.append(panel("Tie", [(-0.012, 1.66), (0.012, 1.66), (0.02, 1.4), (0.0, 1.34), (-0.02, 1.4)], tie, 0.012))
        for z in (1.15, 1.05):
            torso_parts.append(b.ell("Btn", surf(0, z, 0.006), (0.01, 0.005, 0.01), lap, 8, 5))
    elif style == "coat":
        coat = b.mat(c.get("coat", clothes), 0, 0.65)
        torso_parts.append(skirt("Coat", 1.05, 0.3, (0.2 * w, 0.15), (0.3 * w, 0.22), coat))
        torso_parts.append(panel("CoatCollarL", [(-0.08, 1.72), (-0.17, 1.62), (-0.1, 1.48), (-0.03, 1.62)], coat, 0.012))
        torso_parts.append(panel("CoatCollarR", [(0.08, 1.72), (0.03, 1.62), (0.1, 1.48), (0.17, 1.62)], coat, 0.012))
    elif style == "kurta":
        torso_parts.append(skirt("Kurta", 1.02, 0.55, (0.19 * w, 0.14), (0.24 * w, 0.18), M_cl))
        for z in (1.62, 1.55, 1.48):
            torso_parts.append(b.ell("Btn", surf(0, z, 0.006), (0.009, 0.005, 0.009), b.mat("#c9a227", 0.6, 0.3), 8, 5))
    elif style == "saree":
        torso_parts.append(skirt("Saree", 1.0, 0.1, (0.19 * w, 0.14), (0.25 * w, 0.2), M_pa))
        torso_parts.append(panel("Pallu", [(0.16, 1.66), (0.22, 1.6), (-0.06, 1.05), (-0.14, 1.12)], M_pa, 0.012))
        torso_parts.append(b.ell("Bindi", (0, 0, 0), (0.001, 0.001, 0.001), M_pa, 4, 3))
    else:
        # shirt / uniform: collar points, button line, belt
        for sx in (-1, 1):
            torso_parts.append(panel("Collar", [(0.0 * sx, 1.69), (0.08 * sx, 1.7), (0.06 * sx, 1.6)], b.mat(shade(clothes, -0.1), 0, 0.6), 0.008))
        for z in (1.55, 1.42, 1.29, 1.16):
            torso_parts.append(b.ell("Btn", surf(0, z, 0.005), (0.009, 0.005, 0.009), b.mat(shade(clothes, 0.5), 0, 0.4), 8, 5))
        # belt: a band that follows the real waist outline
        pts = []
        for i in range(24):
            a = 2 * math.pi * i / 24
            d = Vector((math.sin(a), math.cos(a), 0))
            hit = bvh.ray_cast(Vector((0, 0, 0.965)) + d * 0.6, -d)
            pts.append(hit[0] + d * 0.004 if hit[0] else Vector((0, 0, 0.965)) + d * 0.18)
        bmb = bmesh.new()
        lo = [bmb.verts.new(p_ - Vector((0, 0, 0.018))) for p_ in pts]
        hi = [bmb.verts.new(p_ + Vector((0, 0, 0.018))) for p_ in pts]
        for i in range(24):
            j = (i + 1) % 24
            bmb.faces.new((lo[i], lo[j], hi[j], hi[i]))
        mbelt = bpy.data.meshes.new("Belt")
        bmb.to_mesh(mbelt)
        bmb.free()
        belt = b.obj("Belt", mbelt)
        belt.modifiers.new("so", "SOLIDIFY").thickness = 0.006
        b.apply(belt)
        b.set_mat(belt, b.mat("#3a2416" if style == "uniform" else "#2b2118", 0, 0.35))
        torso_parts.append(belt)
        if style == "uniform":
            police_uniform(b, c, w, surf, panel, torso_parts, head_parts, parts_l, parts_r, clothes, M_black)

    # hands and shoes
    for sx, lst in ((-1, parts_l), (1, parts_r)):
        x = (AX + 0.01) * sx
        # paw-hand: palm, a wrist that tucks into the sleeve, four jointed
        # fingers and a thumb; claws for the predators, dark nails otherwise
        els = [("ELLIPSOID", (x, 0.02, 0.9), 0.065 * w, (0.72, 0.56, 0.95)),
               ("ELLIPSOID", (x, 0.018, 0.965), 0.055 * w, (0.8, 0.75, 1.0))]
        tips = []
        for k, dx in enumerate((-0.026, -0.009, 0.009, 0.025)):
            fx = x + dx * sx * w
            ln = (0.95, 1.0, 0.97, 0.86)[k]
            els.append(("ELLIPSOID", (fx, 0.026, 0.848), 0.022 * w, (0.7, 0.75, 1.1)))
            els.append(("ELLIPSOID", (fx, 0.03, 0.848 - 0.04 * ln * w), 0.019 * w, (0.68, 0.72, 1.15)))
            tips.append(Vector((fx, 0.036, 0.848 - 0.072 * ln * w)))
        els.append(("ELLIPSOID", (x - 0.034 * sx * w, 0.05, 0.875), 0.022 * w, (0.8, 0.85, 1.1)))
        tips.append(Vector((x - 0.04 * sx * w, 0.066, 0.85)))
        lst.append(b.meta("Hand", els, M_fur, 0.008))
        if sp in FELINE or sp in ("dog", "fox", "bear"):
            cm = b.mat("#2e2a26", 0, 0.3)
            for tp in tips:
                lst.append(b.ell("Claw", tp, (0.006, 0.007, 0.016), cm, 6, 4))
        elif sp == "monkey":
            for tp in tips:
                lst.append(b.ell("Nail", tp + Vector((0, 0.004, 0.006)), (0.008, 0.004, 0.008), M_dark, 6, 4))
    if style not in ("saree",):
        for sx, lst in ((-1, shoe_l), (1, shoe_r)):
            lst.append(b.ell("Shoe", (0.122 * w * sx, 0.05, 0.05), (0.068 * w, 0.135, 0.052), M_shoe, 12, 7))

    # ---------------- head: sculpted per species (v0.5.1)
    # One metaball sculpt per species (skull, brow, cheekbones, muzzle, jaw),
    # voxel-remeshed, then brush passes (brow ridge, eye creases, lip line,
    # nostrils, wrinkles), decimated to a budget and painted by region (lighter
    # muzzle, nose leather, lip line, eye shading, tiger stripes). Named cast
    # also get strand-card fur: full manes on lions, cheek and neck ruffs on
    # the furry species. Generic town/police NPCs get the sculpt at a lower
    # budget and no cards.
    named = c.get("poly", "") != "low"
    k = 1.18 if sp in ("rhino", "elephant", "buffalo") else 1.0
    E = "ELLIPSOID"
    nose_c, nose_p, mouth_z, mouth_w = "#2a1a1a", None, 1.915, 0.06
    eye_x, eye_z = 0.068, 2.07
    nose_t = False
    stripes = sp == "tiger"
    neck = (E, (0, -0.03, 1.8), 0.105 * w, (1.05, 1.0, 1.45))
    lite = lambda q: False
    extra_brush = []
    wrinkles = []
    if sp in FELINE:
        els = [(E, (0, -0.03, 2.06), 0.17, (1.0, 1.08, 0.86)), (E, (0, 0.07, 2.085), 0.11, (1.25, 0.7, 0.45)),
               (E, (0, 0.04, 1.99), 0.14, (1.05, 0.78, 0.72)), (E, (0, 0.15, 1.965), 0.09, (0.95, 1.3, 0.85)),
               (E, (0, 0.13, 2.035), 0.055, (0.9, 2.0, 0.6)), (E, (0, 0.215, 1.982), 0.04, (1.3, 0.7, 0.7)),
               (E, (0, 0.195, 1.94), 0.058, (1.35, 0.85, 0.7)), (E, (0, 0.13, 1.89), 0.048, (1.1, 1.25, 0.65)),
               (E, (0, 0.05, 1.905), 0.105, (1.0, 1.0, 0.6))]
        if sp == "tiger":
            els += [(E, (-0.13, 0.0, 1.96), 0.08, (0.9, 0.8, 1.15)), (E, (0.13, 0.0, 1.96), 0.08, (0.9, 0.8, 1.15))]
        if sp in ("lioness", "panther"):
            els = [(e[0], (e[1][0], e[1][1], e[1][2]), e[2] * 0.96, e[3]) for e in els]
        eye_x, eye_z, mouth_z, mouth_w = 0.066, 2.062, 1.915, 0.1
        nose_c = {"lion": "#5a3a36", "lioness": "#8a5a50", "tiger": "#a8645a", "panther": "#151515"}[sp]
        nose_t = True
        if sp == "panther":
            light = shade(fur, 0.12)
            lite = lambda q: q.y > 0.15 and q.z < 1.95
        elif sp == "tiger":
            light = "#f4eee2"
            lite = lambda q: (q.y > 0.14 and q.z < 1.965) or (abs(q.x) > 0.085 and q.z < 1.99 and q.y > -0.02) or \
                (q.y > 0.11 and 0.035 < abs(q.x) < 0.085 and 2.088 < q.z < 2.105)
        else:
            lite = lambda q: q.y > 0.15 and q.z < 1.968
    elif sp == "dog":
        els = [(E, (0, -0.03, 2.07), 0.16, (1.0, 1.05, 0.9)), (E, (0, 0.07, 2.08), 0.09, (1.2, 0.8, 0.6)),
               (E, (0, 0.03, 2.0), 0.13, (1.05, 0.8, 0.75)), (E, (0, 0.17, 1.975), 0.075, (0.9, 1.9, 0.75)),
               (E, (0, 0.255, 1.985), 0.04, (1.1, 0.8, 0.8)), (E, (0, 0.14, 1.93), 0.06, (0.95, 1.6, 0.6)),
               (E, (-0.045, 0.17, 1.945), 0.045, (1.0, 1.3, 0.9)), (E, (0.045, 0.17, 1.945), 0.045, (1.0, 1.3, 0.9))]
        eye_x, eye_z, mouth_z, mouth_w = 0.07, 2.07, 1.935, 0.075
        lite = lambda q: q.y > 0.15 and q.z < 1.955
        nose_c, nose_p = "#141414", (0, 1.99)
        extra_brush = [("n", [(0, 2.06), (0, 2.1)], 0.01, -0.004)]          # stop between the eyes
    elif sp == "fox":
        els = [(E, (0, -0.03, 2.07), 0.15, (1.05, 1.05, 0.88)), (E, (0, 0.02, 1.99), 0.13, (1.25, 0.8, 0.7)),
               (E, (0, 0.06, 2.08), 0.08, (1.2, 0.8, 0.55)), (E, (0, 0.19, 1.98), 0.062, (0.75, 2.3, 0.65)),
               (E, (0, 0.28, 1.99), 0.03, (1.0, 0.9, 0.8)), (E, (0, 0.15, 1.945), 0.045, (0.8, 1.9, 0.55))]
        eye_x, eye_z, mouth_z, mouth_w = 0.072, 2.065, 1.95, 0.06
        light = "#f3ece0"
        lite = lambda q: q.z < 1.985 and (q.y > 0.06 or abs(q.x) > 0.1)
        nose_c, nose_p = "#141414", (0, 1.995)
    elif sp in ("deer", "goat"):
        els = [(E, (0, -0.03, 2.08), 0.15, (1.0, 1.05, 0.95)), (E, (0, 0.1, 2.02), 0.1, (0.85, 1.3, 0.9)),
               (E, (0, 0.2, 1.96), 0.065, (1.0, 1.1, 0.9)), (E, (0, 0.245, 1.94), 0.045, (1.1, 0.9, 0.8)),
               (E, (0, 0.1, 1.93), 0.08, (0.9, 1.3, 0.7))]
        eye_x, eye_z, mouth_z, mouth_w = 0.09, 2.06, 1.925, 0.045
        light = "#f1ebe0" if sp == "deer" else shade(fur, 0.25)
        lite = (lambda q: q.y > 0.19 and q.z < 1.945) if sp == "deer" else (lambda q: q.y > 0.21)
        nose_c, nose_p = "#2a1e1a", (0, 1.97)
    elif sp == "bear":
        els = [(E, (0, -0.02, 2.06), 0.2, (1.1, 1.0, 0.95)), (E, (0, 0.04, 1.98), 0.15, (1.1, 0.85, 0.8)),
               (E, (0, 0.17, 1.96), 0.085, (0.95, 1.2, 0.85)), (E, (0, 0.24, 1.972), 0.035, (1.2, 0.8, 0.8)),
               (E, (0, 0.09, 2.08), 0.1, (1.2, 0.6, 0.5))]
        eye_x, eye_z, mouth_z, mouth_w = 0.07, 2.06, 1.915, 0.06
        light = shade(fur, 0.3)
        lite = lambda q: q.y > 0.17
        nose_c, nose_p = "#141414", (0, 1.98)
    elif sp == "rhino":
        els = [(E, (0, -0.05, 2.07), 0.19, (1.0, 1.05, 0.9)), (E, (0, 0.12, 1.98), 0.14, (0.95, 1.6, 0.85)),
               (E, (0, 0.27, 1.92), 0.08, (1.1, 0.8, 0.75)), (E, (0, 0.08, 1.9), 0.12, (1.0, 1.1, 0.7))]
        eye_x, eye_z, mouth_z, mouth_w = 0.1, 2.04, 1.9, 0.08
        wrinkles = [(z, 0.12) for z in (1.96, 2.0, 2.11, 2.15)] + [(1.86, 0.16)]
    elif sp == "elephant":
        els = [(E, (0, -0.02, 2.1), 0.21, (1.0, 1.0, 1.05)), (E, (0, 0.08, 2.12), 0.15, (1.1, 0.8, 0.8)),
               (E, (0, 0.05, 1.98), 0.15, (1.1, 0.9, 0.85)), (E, (0, 0.15, 1.98), 0.09, (0.9, 0.9, 1.2))]
        eye_x, eye_z, mouth_z, mouth_w = 0.11, 2.06, 1.89, 0.05
        wrinkles = [(z, 0.07) for z in (1.96, 1.99, 2.02)] + [(z, 0.12) for z in (2.16, 2.2)]
    elif sp == "buffalo":
        els = [(E, (0, -0.03, 2.08), 0.18, (1.1, 1.0, 0.85)), (E, (0, 0.12, 1.98), 0.12, (1.0, 1.4, 0.9)),
               (E, (0, 0.22, 1.93), 0.09, (1.3, 0.9, 0.75)), (E, (0, 0.04, 2.14), 0.1, (1.4, 0.7, 0.5))]
        eye_x, eye_z, mouth_z, mouth_w = 0.11, 2.06, 1.895, 0.08
        light = shade(fur, 0.15)
        lite = lambda q: q.y > 0.27 and q.z > 1.9
        wrinkles = [(2.1, 0.08)]
    elif sp == "monkey":
        els = [(E, (0, -0.02, 2.06), 0.17, (1.0, 1.0, 0.95)), (E, (0, 0.11, 2.03), 0.12, (1.05, 0.45, 1.0)),
               (E, (0, 0.16, 1.96), 0.07, (1.15, 0.9, 0.8)), (E, (0, 0.14, 2.09), 0.06, (1.6, 0.6, 0.5))]
        eye_x, eye_z, mouth_z, mouth_w = 0.055, 2.07, 1.93, 0.05
        light = "#e0bf96"
        lite = lambda q: q.y > 0.1 and q.z < 2.13 and abs(q.x) < 0.115
        nose_c, nose_p = "#5a3a2a", (0, 1.985)
    else:   # masked
        els = [(E, tuple(HC + Vector((0, -0.02, 0.03))), 0.24, (1.0, 1.0, 1.15))]
    els.append(neck)
    M_light = b.mat(light, 0, 0.85)
    M_head = M_fur if sp != "masked" else b.mat("#141416", 0, 0.8)

    def sculpt(elems):
        h = b.meta("Head", elems, M_head, 0.008 if named else 0.012)
        rm = h.modifiers.new("remesh", "REMESH")
        rm.mode = "VOXEL"
        rm.voxel_size = 0.0048 if named else 0.0075
        b.apply(h)
        return h

    head = sculpt(els)

    def ray(ob, x, z):
        t = BVHTree.FromObject(ob, bpy.context.evaluated_depsgraph_get())
        hit = t.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
        return hit[0].y if hit[0] else 0.2

    eye_front = {}
    if sp != "masked":
        # eye sockets carved just behind the face surface at the eye spot
        for sx in (-1, 1):
            eye_front[sx] = ray(head, eye_x * sx, eye_z)
        sock = [("BALL", (eye_x * sx, eye_front[sx] + 0.002, eye_z), 0.024, None, None, True) for sx in (-1, 1)]
        bpy.data.objects.remove(head, do_unlink=True)
        head = sculpt(els + sock)

        def S(x, z):
            return Vector((x, ray(head, x, z), z))
        items = []
        bz = eye_z + 0.04
        items.append(("n", [S(-eye_x - 0.045, bz - 0.01), S(-eye_x, bz + 0.005), S(0, bz), S(eye_x, bz + 0.005), S(eye_x + 0.045, bz - 0.01)], 0.018, 0.006))   # brow ridge
        for sx in (-1, 1):
            items.append(("n", [S(sx * (eye_x + 0.032), eye_z + 0.02), S(sx * eye_x, eye_z + 0.028), S(sx * max(0.02, eye_x - 0.028), eye_z + 0.02)], 0.008, -0.005))   # crease over the eye
            items.append(("n", [S(sx * (eye_x + 0.03), eye_z - 0.022), S(sx * eye_x, eye_z - 0.03)], 0.01, 0.003))  # lower lid bag
        lip = [S(x * mouth_w, mouth_z - abs(x * mouth_w) * 0.3) for x in (-1, -0.6, -0.3, 0, 0.3, 0.6, 1)]
        items.append(("n", lip, 0.006, -0.008))   # lip line
        if sp in FELINE:
            items += [("n", [S(0, 2.03), S(0, 2.06), S(0, 2.09)], 0.016, 0.004),                    # nose bridge ridge
                      ("n", [S(0, 1.962), S(0, 1.942), S(0, 1.928)], 0.007, -0.008),                 # philtrum
                      ("n", [S(-0.022, 1.978)], 0.008, -0.008), ("n", [S(0.022, 1.978)], 0.008, -0.008),   # nostrils
                      ("n", [S(-0.04, 1.942)], 0.02, 0.006), ("n", [S(0.04, 1.942)], 0.02, 0.006),         # whisker pads
                      ("n", [S(-0.05, 2.0), S(-0.035, 2.03)], 0.012, -0.004), ("n", [S(0.05, 2.0), S(0.035, 2.03)], 0.012, -0.004),
                      ("n", [S(-0.02, 2.13), S(-0.012, 2.1)], 0.008, -0.003), ("n", [S(0.02, 2.13), S(0.012, 2.1)], 0.008, -0.003)]
        if sp in ("dog", "fox", "bear", "deer", "goat"):
            for sx in (-1, 1):
                items.append(("n", [S(sx * 0.03, mouth_z + 0.03), S(sx * mouth_w * 0.9, mouth_z + 0.005)], 0.01, 0.004))  # upper lip fold
        for kind_, pts_, rad_, amt_ in extra_brush:
            items.append((kind_, [S(x_, z_) for x_, z_ in pts_], rad_, amt_))
        for z, half in wrinkles:
            items.append(("n", [S(-half, z + 0.004), S(-half * 0.5, z), S(0, z - 0.003), S(half * 0.5, z), S(half, z + 0.004)], 0.004, -0.0045))
        brushes(head, items)
    # decimate to a budget
    ntri = sum(len(p.vertices) - 2 for p in head.data.polygons)
    target = 7000 if named else 2400
    if ntri > target:
        d = head.modifiers.new("dec", "DECIMATE")
        d.ratio = target / ntri
        b.apply(head)
    head_parts.append(head)
    dg = bpy.context.evaluated_depsgraph_get()
    hb = BVHTree.FromObject(head, dg)

    def hs(x, z, off=0.0):
        hit = hb.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
        return Vector((x, (hit[0].y if hit[0] else 0.2) + off, z))

    # paint regions onto the sculpt
    if sp != "masked":
        M_nose = b.mat(nose_c, 0, 0.22)
        M_lip = b.mat(shade(nose_c, -0.2) if sp in FELINE else "#2a1c1a", 0, 0.45)
        M_eyesh = b.mat(shade(fur, -0.22), 0, 0.85)
        M_str = b.mat("#17110d", 0, 0.85)
        head.data.materials.clear()
        for m_ in (M_fur, M_light, M_nose, M_lip, M_eyesh, M_str):
            head.data.materials.append(m_)
        nose_front = hs(0, 1.982).y
        bmh = bmesh.new()
        bmh.from_mesh(head.data)
        bmh.normal_update()

        def stripe(q):
            if q.z > 2.09 and q.y > -0.03 and abs(q.x) < 0.14:
                return abs(q.x) > 0.01 and abs(math.sin(math.atan2(q.x, q.z - 1.9) * 22)) > (0.87 if named else 0.93)
            if abs(q.x) > 0.095 and 1.99 < q.z < 2.07:
                return abs(math.sin((q.z + abs(q.x) * 0.5) * 95)) > (0.84 if named else 0.92)
            if q.y < -0.02 and q.z > 2.0:
                return abs(math.sin(math.atan2(q.x, q.y) * 11)) > 0.9
            return False
        for f in bmh.faces:
            f.smooth = True
            q = f.calc_center_median()
            nrm = f.normal
            idx = 0
            if nose_t and q.y > nose_front - 0.016 and 1.958 < q.z < 2.003 and abs(q.x) < 0.04 - max(0.0, q.z - 1.985) * 1.1:
                idx = 2
            elif sp in ("buffalo", "rhino") and q.y > ray(head, 0, mouth_z + 0.03) - 0.02 and mouth_z + 0.005 < q.z < mouth_z + 0.06 and abs(q.x) < 0.06:
                idx = 2 if (sp == "buffalo" and abs(q.x) < 0.045 and q.z < mouth_z + 0.045) else 0
            elif nrm.y > 0.15 and q.y > 0.06 and abs(q.x) < mouth_w and abs(q.z - (mouth_z - abs(q.x) * 0.3)) < 0.0045:
                idx = 3
            elif q.z > 1.875 and lite(q):
                idx = 1
            elif stripes and stripe(q):
                idx = 5
            elif q.y > 0.06 and abs(q.z - eye_z) < 0.03 and abs(abs(q.x) - eye_x) < 0.038:
                idx = 4
            f.material_index = idx
        bmh.to_mesh(head.data)
        bmh.free()

    if nose_p and not nose_t:
        ns = (0.034, 0.024, 0.024) if sp in ("dog", "bear") else (0.026, 0.02, 0.02)
        nose = hs(nose_p[0], nose_p[1], -0.012)
        head_parts.append(b.ell("Nose", nose, ns, b.mat(nose_c, 0, 0.22), 12, 8))
        for sx in (-1, 1):
            head_parts.append(b.ell("Nostril", nose + Vector((0.013 * sx, ns[1] * 0.85, -0.006)), (0.007, 0.004, 0.005), M_black, 6, 4))
    # eyes
    iris = c.get("eyes", "#c98f2c" if sp in FELINE else "#5a3a1e")
    glint_m = bpy.data.materials.new("Glint")
    glint_m.use_nodes = True
    _gb = glint_m.node_tree.nodes["Principled BSDF"]
    _gb.inputs["Base Color"].default_value = (1, 1, 1, 1)
    _gb.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    _gb.inputs["Emission Strength"].default_value = 1.5
    if sp == "masked":
        # Porcelain face mask sitting proud of the hooded head: gold rim, a
        # sculpted brow and nose ridge, dark eye slits, a gold forehead mark.
        front = hs(0, 2.03)
        cy = front.y - 0.055
        M_gold = b.mat("#d4a640", 0.8, 0.3)
        head_parts.append(b.ell("MaskRim", (0, cy - 0.006, 2.03), (0.158, 0.085, 0.2), M_gold, 20, 12))
        mask = b.ell("Mask", (0, cy, 2.03), (0.15, 0.09, 0.19), b.mat("#efe9dc", 0.1, 0.22), 20, 12)
        head_parts.append(mask)
        mt = BVHTree.FromObject(mask, bpy.context.evaluated_depsgraph_get())

        def ms(x, z, off=0.0):
            hit = mt.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
            return Vector((x, (hit[0].y if hit[0] else cy + 0.09) + off, z))
        for sx in (-1, 1):
            head_parts.append(b.ell("Slit", ms(0.06 * sx, 2.06, -0.014), (0.048, 0.016, 0.02), M_black, 10, 6))
            head_parts.append(b.ell("BrowRidge", ms(0.058 * sx, 2.1, -0.006), (0.05, 0.012, 0.012), b.mat("#e4ddcc", 0.1, 0.25), 10, 6))
        head_parts.append(b.ell("NoseRidge", ms(0, 2.0, -0.012), (0.018, 0.022, 0.06), b.mat("#e4ddcc", 0.1, 0.25), 10, 6))
        head_parts.append(b.ell("Mark", ms(0, 2.16, -0.004), (0.014, 0.008, 0.026), M_gold, 8, 5))
        head_parts.append(b.ell("MouthLine", ms(0, 1.93, -0.004), (0.04, 0.006, 0.005), M_black, 8, 5))
    else:
        for sx in (-1, 1):
            p = Vector((eye_x * sx, eye_front[sx] - 0.014, eye_z))
            if sp in ("deer", "goat", "rhino", "elephant", "buffalo"):
                p = p + Vector((0.012 * sx, -0.005, 0))
            head_parts.append(b.ell("Sclera", p, (0.026, 0.016, 0.024), b.mat("#f4f1ea", 0, 0.2), 12, 8))
            head_parts.append(b.ell("Iris", p + Vector((0, 0.011, 0)), (0.017, 0.008, 0.019), b.mat(iris, 0, 0.15), 10, 6))
            head_parts.append(b.ell("Pupil", p + Vector((0, 0.016, 0)), (0.008, 0.004, 0.011 if sp in FELINE else 0.008), M_black, 8, 5))
                        # upper lid over the top of the eye (a calm, alive look instead of
            # a round stare) and a wet catchlight
            head_parts.append(b.ell("Lid", p + Vector((0, 0.003, 0.013)), (0.029, 0.018, 0.012), M_fur, 10, 6))
            head_parts.append(b.ell("Glint", p + Vector((-0.005 * sx, 0.02, 0.007)), (0.0045, 0.002, 0.0045), glint_m, 6, 4))
    # species extras
    if sp in FELINE:
        # rounded cups set low on the skull, tilted out, half in the fur
        er = 0.046 if sp != "lion" else 0.042
        for sx in (-1, 1):
            ear = b.ell("Ear", (0, 0, 0), (er, 0.02, er * 1.05), M_fur, 12, 8)
            inner = b.ell("EarIn", (0, 0.016, -0.002), (er * 0.65, 0.008, er * 0.7), b.mat("#d9a38c" if sp not in ("panther", "tiger") else shade(fur, -0.3), 0, 0.8), 10, 6)
            for o_ in (ear, inner):
                o_.rotation_euler = (0.25, 0.0, -0.45 * sx)
                o_.location = (0.13 * sx, -0.045, 2.165)
                b.apply_xform(o_)
            head_parts += [ear, inner]
    elif sp == "bear" or sp == "monkey":
        ex, ez, er = (0.2, 2.05, 0.055) if sp == "monkey" else (0.14, 2.21, 0.055)
        for sx in (-1, 1):
            head_parts.append(b.ell("Ear", (ex * sx, -0.02, ez), (er, er * 0.5, er), M_fur, 10, 6))
            head_parts.append(b.ell("EarIn", (ex * sx, 0.0, ez), (er * 0.6, er * 0.3, er * 0.6), b.mat("#d9a38c", 0, 0.8), 8, 5))
    if sp in FELINE or sp in ("dog", "fox"):
        wm = b.mat("#f4f0e8" if sp != "panther" else "#9a9a9a", 0, 0.5)
        for sx in (-1, 1):
            nwk = 6 if sp in FELINE else 4
            wz = 1.942 if sp in FELINE else mouth_z + 0.03
            for j in range(nwk):
                x = sx * ((0.024 + 0.008 * (j % 3)) if sp in FELINE else (0.03 + 0.01 * (j % 2)))
                z = wz + 0.009 * (j // 3) + random.uniform(-0.003, 0.003)
                r0 = hs(x, z, -0.002)
                d = Vector((sx * 1.0, random.uniform(0.1, 0.45), random.uniform(-0.25, 0.1))).normalized()
                L = random.uniform(0.08, 0.13)
                head_parts.append(b.tube("Whisker", [r0 + d * L * t + Vector((0, 0, -1)) * t * t * L * 0.15 for t in (0, 0.33, 0.66, 1.0)],
                                         [0.0011, 0.0009, 0.0006, 0.0003], wm, 3))
                if sp in FELINE:
                    head_parts.append(b.ell("WhiskerSpot", hs(x, z, -0.003), (0.0025, 0.002, 0.0025), M_black, 6, 4))
    if sp == "dog":
        for sx in (-1, 1):
            head_parts.append(b.ell("Ear", (0.16 * sx, 0.0, 2.08), (0.035, 0.07, 0.11), M_dark, 10, 6))
    if sp == "fox":
        for sx in (-1, 1):
            head_parts.append(b.tube("Ear", [Vector((0.1 * sx, -0.01, 2.17)), Vector((0.13 * sx, -0.01, 2.26)), Vector((0.15 * sx, -0.01, 2.33))], [0.05, 0.035, 0.01], M_fur, 6))
    if sp in ("deer", "goat"):
        for sx in (-1, 1):
            rot = Vector((sx, 0, 0.35)).to_track_quat("X", "Z").to_matrix()
            head_parts.append(b.ell("Ear", (0.2 * sx, -0.02, 2.13), (0.08, 0.025, 0.04), M_fur, 10, 6, rot))
        if sp == "goat":
            for sx in (-1, 1):
                head_parts.append(b.tube("Horn", [Vector((0.07 * sx, 0.02, 2.2)), Vector((0.09 * sx, -0.06, 2.3)), Vector((0.11 * sx, -0.16, 2.3)), Vector((0.12 * sx, -0.22, 2.22))], [0.03, 0.025, 0.018, 0.006], b.mat("#ddd3bf", 0, 0.5), 6))
            head_parts.append(b.tube("Beard", [hs(0, 1.88, -0.01), hs(0, 1.8, -0.02), hs(0, 1.74, -0.03)], [0.025, 0.02, 0.005], b.mat("#efe7d6", 0, 0.9), 6))
        if c.get("antlers", False):
            for sx in (-1, 1):
                A = b.mat("#8a6a48", 0, 0.7)
                p0 = Vector((0.07 * sx, 0.0, 2.2))
                head_parts.append(b.tube("Antler", [p0, p0 + Vector((0.05 * sx, -0.02, 0.1)), p0 + Vector((0.1 * sx, -0.03, 0.2)), p0 + Vector((0.12 * sx, 0.0, 0.3))], [0.018, 0.015, 0.012, 0.004], A, 5))
                q = p0 + Vector((0.07 * sx, -0.02, 0.13))
                head_parts.append(b.tube("Tine", [q, q + Vector((0.0, 0.05, 0.06)), q + Vector((0.0, 0.07, 0.11))], [0.012, 0.01, 0.003], A, 5))
    if sp == "rhino":
        H = b.mat("#e2d8c4", 0, 0.5)
        tip = hs(0, 1.99, 0)
        head_parts.append(b.tube("Horn", [tip + Vector((0, -0.03, -0.01)), tip + Vector((0, 0.0, 0.08)), tip + Vector((0, -0.03, 0.16))], [0.05, 0.03, 0.004], H, 8))
        t2 = hs(0, 2.08, 0)
        head_parts.append(b.tube("Horn2", [t2 + Vector((0, -0.02, -0.01)), t2 + Vector((0, -0.01, 0.06))], [0.03, 0.004], H, 8))
        for sx in (-1, 1):
            head_parts.append(b.ell("Ear", (0.13 * sx, -0.06, 2.24), (0.03, 0.025, 0.06), M_fur, 8, 6))
    if sp == "elephant":
        for sx in (-1, 1):
            head_parts.append(b.ell("Ear", (0.24 * sx, -0.04, 2.04), (0.03, 0.17, 0.2), M_fur, 14, 8))
        top = hs(0, 2.0, -0.03)
        trunk = [top, top + Vector((0, 0.06, -0.12)), top + Vector((0, 0.08, -0.27)), top + Vector((0, 0.07, -0.4)), top + Vector((0, 0.11, -0.47))]
        head_parts.append(b.tube("Trunk", trunk, [0.07, 0.06, 0.05, 0.04, 0.035], M_fur, 10))
        T = b.mat("#f2ecdc", 0, 0.4)
        for sx in (-1, 1):
            r0 = hs(0.06 * sx, 1.92, -0.02)
            head_parts.append(b.tube("Tusk", [r0, r0 + Vector((0.02 * sx, 0.06, -0.05)), r0 + Vector((0.03 * sx, 0.12, -0.04))], [0.02, 0.016, 0.004], T, 6))
    if sp == "buffalo":
        H = b.mat("#ddd3bf", 0, 0.5)
        for sx in (-1, 1):
            r0 = Vector((0.13 * sx, -0.02, 2.17))
            head_parts.append(b.tube("Horn", [r0, r0 + Vector((0.14 * sx, 0.0, 0.0)), r0 + Vector((0.24 * sx, 0.0, 0.06)), r0 + Vector((0.27 * sx, 0.04, 0.16))], [0.045, 0.035, 0.022, 0.005], H, 8))
            head_parts.append(b.ell("Nostril", hs(0.035 * sx, 1.93, -0.004), (0.014, 0.006, 0.01), M_black, 6, 4))
    if sp == "masked":
        head_parts.append(b.ell("Hood", (0, -0.06, 2.06), (0.26, 0.26, 0.3), b.mat("#141416", 0, 0.8), 16, 10))
    # ---------------- strand-card fur (named cast only)
    furry = sp in FELINE or sp in ("dog", "fox", "bear", "monkey")
    if named and furry:
        tint = c.get("mane", shade(fur, -0.1)) if sp == "lion" else fur
        cmat = card_material(cid, tint)
        cbm = bmesh.new()
        uvl = cbm.loops.layers.uv.new("UVMap")

        def card(root, flow, length, width, out_dir, twist=0.0, droop=0.5, nseg=4, wave=0.0):
            side = flow.cross(out_dir)
            if side.length < 1e-4:
                side = flow.orthogonal()
            side.normalize()
            side = Matrix.Rotation(twist, 3, flow) @ side
            left, right = [], []
            for kk in range(nseg + 1):
                t = kk / nseg
                p = root + flow * length * t + Vector((0, 0, -1)) * (t * t) * length * droop + out_dir * 0.02 * t \
                    + side * math.sin(t * math.pi * 1.5) * wave * length
                wd = width * (1.0 - 0.45 * t)
                left.append(cbm.verts.new(p - side * wd * 0.5))
                right.append(cbm.verts.new(p + side * wd * 0.5))
            for kk in range(nseg):
                f = cbm.faces.new((left[kk], right[kk], right[kk + 1], left[kk + 1]))
                f.smooth = True
                v0, v1 = 1.0 - kk / nseg, 1.0 - (kk + 1) / nseg
                for loop, uv in zip(f.loops, ((0, v0), (1, v0), (1, v1), (0, v1))):
                    loop[uvl].uv = uv

        def side_root(a, lift=0.15):
            out = Vector((math.sin(a), lift, math.cos(a))).normalized()
            hit = hb.ray_cast(HC + out * 0.6, -out)
            if hit[0] is None:
                return None, out
            return hit[0] - hit[1] * 0.006, out
        rnd = random.Random(hash(cid) & 0xffff)
        if sp == "lion":
            cub = cid == "chota_sheru"
            mane = c.get("mane", shade(fur, -0.15))
            mshade = shade(mane, -0.2)
            if not cub:
                head_parts.append(b.meta("ManeMass", [(E, (0, -0.1, 2.02), 0.2, (1.12, 1.0, 1.05)),
                                                      (E, (0, -0.06, 1.83), 0.18, (1.25, 1.0, 0.9))], b.mat(mshade, 0, 0.85), 0.02, 0.4))
            golden = math.pi * (3 - math.sqrt(5))
            layers = ((260, 0.95, 0.9), (300, 1.02, 1.0), (240, 1.1, 1.08)) if not cub else ((220, 1.0, 0.45),)
            for layer, (n, rs, lm) in enumerate(layers):
                for i in range(n):
                    yy = 1 - (i + 0.5) / n * 2
                    r = math.sqrt(max(0.0, 1 - yy * yy))
                    th = golden * i + layer * 0.7
                    d = Vector((math.cos(th) * r, math.sin(th) * r, yy))
                    if d.y > 0.42 and d.z < 0.55:
                        continue
                    if d.z < -0.75 and d.y < 0.2:
                        continue
                    root = HC + Vector((d.x * 0.175 * rs, d.y * 0.165 * rs - 0.035, d.z * 0.185 * rs))
                    down = (1 - d.z) * 0.5
                    L = (0.1 + 0.2 * down) * lm * rnd.uniform(0.85, 1.2)
                    if d.y > 0.2:
                        L *= 0.75
                    outward = Vector((d.x, d.y * 0.7, d.z)).normalized()
                    flow = (outward * 0.85 + Vector((0, -0.45, -0.5))).normalized()
                    flow = (flow + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * 0.15).normalized()
                    card(root, flow, L, rnd.uniform(0.06, 0.09), outward, rnd.uniform(-0.6, 0.6), rnd.uniform(0.35, 0.7), wave=rnd.uniform(-0.25, 0.25))
            if not cub:
                for i in range(120):
                    a = rnd.uniform(-1.2, 1.2)
                    root = Vector((math.sin(a) * 0.12, 0.03 + math.cos(a) * 0.085, 1.86 + rnd.uniform(-0.04, 0.03)))
                    card(root, Vector((math.sin(a) * 0.2, 0.22, -1)).normalized(), rnd.uniform(0.12, 0.24), rnd.uniform(0.06, 0.085),
                         Vector((math.sin(a), math.cos(a), 0)).normalized(), rnd.uniform(-0.4, 0.4), 0.15, wave=rnd.uniform(-0.3, 0.3))
        # face frame / cheek and neck ruff: short fur round the face so the
        # silhouette reads as fur, not a smooth shell
        ruff = {"lion": (110, 0.05, 0.09), "lioness": (130, 0.035, 0.06), "tiger": (170, 0.05, 0.1), "panther": (110, 0.025, 0.045),
                "dog": (120, 0.03, 0.055), "fox": (170, 0.045, 0.085), "bear": (180, 0.035, 0.06), "monkey": (130, 0.035, 0.06)}[sp]
        for i in range(ruff[0]):
            a = rnd.uniform(1.25, 5.03) if sp != "bear" else rnd.uniform(0.0, 2 * math.pi)
            root, out = side_root(a, rnd.uniform(-0.25, 0.3))
            if root is None or (root.y > 0.12 and root.z > 1.9):
                continue
            flow = (out + Vector((0, -0.6, -0.35))).normalized()
            card(root, flow, rnd.uniform(ruff[1], ruff[2]), rnd.uniform(0.03, 0.045), out, rnd.uniform(-0.4, 0.4), 0.3, nseg=3)
        cme = bpy.data.meshes.new("FurCards")
        cbm.to_mesh(cme)
        cbm.free()
        cob = b.obj("FurCards", cme)
        cob.data.materials.append(cmat)
        head_parts.append(cob)
    if c.get("ring", False):
        parts_r.append(b.ell("Ring", ((AX + 0.01), 0.05, 0.86), (0.014, 0.014, 0.008), b.mat("#e3b544", 0.6, 0.3), 8, 5))

    # tail
    if sp in TAILS:
        L = TAILS[sp]
        p0 = Vector((0, -0.18, 0.93))
        d = Vector((0, -0.39, -0.92)).normalized()
        pts = [p0 + d * L * t + Vector((0, -0.05, 0.03)) * math.sin(t * math.pi) for t in (0, 0.33, 0.66, 1.0)]
        tail_parts.append(b.tube("Tail", pts, [0.03, 0.026, 0.022, 0.018] if L > 0.3 else [0.05, 0.04, 0.03, 0.01], M_fur, 6))
        if sp == "lion":
            tail_parts.append(b.ell("Tuft", pts[-1], (0.05, 0.05, 0.07), b.mat(c.get("mane", dark), 0, 0.85), 10, 6))
        if sp == "fox":
            tail_parts[-1].scale = (1, 1, 1)
            tail_parts.append(b.ell("Brush", p0 + d * L * 0.6, (0.07, 0.07, L * 0.45), M_fur, 10, 6, d.to_track_quat("Z", "Y").to_matrix()))
            tail_parts.append(b.ell("Tip", p0 + d * L, (0.05, 0.05, 0.06), b.mat("#f3ece0", 0, 0.85), 8, 6))

    # ---------------- skeleton (same as the hero) + tail
    rd = bpy.data.armatures.new("Rig")
    rig = b.obj("Rig", rd)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rd.edit_bones

    def bone(name, h, t, parent=None):
        x = eb.new(name)
        x.head = h
        x.tail = t
        if parent:
            x.parent = eb[parent]

    bone("hips", (0, 0, 0.95), (0, 0, 1.08))
    bone("torso", (0, 0, 0.97), (0, 0, 1.68), "hips")
    bone("head", (0, 0, 1.75), (0, 0, 2.15), "torso")
    for s, sx in (("l", -1), ("r", 1)):
        bone("arm_" + s, (AX * sx, 0, 1.61), ((AX + 0.01) * sx, 0.01, 1.27), "torso")
        bone("elbow_" + s, ((AX + 0.01) * sx, 0.01, 1.27), ((AX + 0.01) * sx, 0.02, 0.92), "arm_" + s)
        bone("leg_" + s, (0.12 * w * sx, 0, 0.95), (0.122 * w * sx, 0.01, 0.53), "hips")
        bone("knee_" + s, (0.122 * w * sx, 0.01, 0.53), (0.122 * w * sx, 0, 0.1), "leg_" + s)
    if tail_parts:
        bone("tail", (0, -0.18, 0.93), tuple(Vector((0, -0.18, 0.93)) + Vector((0, -0.39, -0.92)).normalized() * TAILS[sp]), "hips")
    bpy.ops.object.mode_set(mode="OBJECT")
    rig.select_set(False)

    def bind(ob, bn):
        ob.vertex_groups.new(name=bn).add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")

    rd.bones["head"].use_deform = False
    if tail_parts:
        rd.bones["tail"].use_deform = False
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    body.parent = None
    for md in list(body.modifiers):
        body.modifiers.remove(md)
    rd.bones["head"].use_deform = True
    if tail_parts:
        rd.bones["tail"].use_deform = True
    for o in torso_parts:
        bind(o, "torso")
    for o in parts_l:
        bind(o, "elbow_l")
    for o in parts_r:
        bind(o, "elbow_r")
    for o in shoe_l:
        bind(o, "knee_l")
    for o in shoe_r:
        bind(o, "knee_r")
    for o in tail_parts:
        bind(o, "tail")
    for o in head_parts:
        if o.name.startswith("Head"):
            vh = o.vertex_groups.new(name="head")
            vt = o.vertex_groups.new(name="torso")
            for v in o.data.vertices:
                wgt = min(1.0, max(0.0, (v.co.z - 1.72) / 0.12))
                vh.add([v.index], wgt, "REPLACE")
                if wgt < 1.0:
                    vt.add([v.index], 1.0 - wgt, "REPLACE")
        else:
            bind(o, "head")
    objs = [body] + torso_parts + parts_l + parts_r + shoe_l + shoe_r + head_parts + tail_parts
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    ch = bpy.context.active_object
    ch.name = cid
    if c.get("poly", "") == "low":
        dm = ch.modifiers.new("lod", "DECIMATE")
        dm.ratio = 0.5
        b.apply(ch)
    ch.parent = rig
    ch.modifiers.new("Armature", "ARMATURE").object = rig
    tris = sum(len(p.vertices) - 2 for p in ch.data.polygons)
    out = os.path.join(ROOT, "art", cid, cid + ".glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_skins=True, export_animations=False)
    print("BUILT", cid, sp, style, tris)



def police_uniform(b, c, w, surf, panel, torso_parts, head_parts, parts_l, parts_r, khaki, M_black):
    """Indian city police (fictional insignia): khaki shirt with epaulettes,
    flap pockets, name plate, whistle lanyard, brass buckle, peaked navy cap
    with a brass badge, and a bamboo lathi in the right hand."""
    M_k2 = b.mat(shade(khaki, -0.12), 0, 0.6)
    M_brass = b.mat("#c9a227", 0.85, 0.3)
    M_navy = b.mat(c.get("cap", "#1d2a4a"), 0, 0.55)
    M_red = b.mat("#9a1c1c", 0, 0.5)
    M_cord = b.mat(c.get("lanyard", "#2a3a8a"), 0, 0.6)
    M_name = b.mat("#141416", 0.1, 0.35)
    M_lathi = b.mat("#a27a46", 0, 0.55)
    AX = 0.33 * w
    hk = 1.18 if c.get("species") in ("rhino", "elephant", "buffalo") else 1.0
    # epaulettes (shoulder straps) with brass numerals and a red/navy flash
    for sx in (-1, 1):
        torso_parts.append(panel("Epaulette", [(0.07 * sx, 1.705), (0.29 * w * sx, 1.64), (0.29 * w * sx, 1.6), (0.07 * sx, 1.67)], M_k2, 0.01))
        torso_parts.append(b.ell("EpBtn", surf(0.09 * sx, 1.69, 0.016), (0.011, 0.006, 0.011), M_brass, 8, 5))
        torso_parts.append(b.ell("EpNum", surf(0.22 * w * sx, 1.635, 0.016), (0.03, 0.005, 0.009), M_brass, 8, 4))
        # chest pockets with button-down flaps
        x0, x1 = 0.05 * sx, 0.17 * w * sx
        torso_parts.append(panel("Pocket", [(x0, 1.48), (x1, 1.48), (x1, 1.35), (x0, 1.35)], M_k2, 0.007))
        torso_parts.append(panel("Flap", [(x0 - 0.005 * sx, 1.5), (x1 + 0.005 * sx, 1.5), (x1 + 0.005 * sx, 1.46), ((x0 + x1) / 2, 1.445), (x0 - 0.005 * sx, 1.46)], M_k2, 0.012))
        torso_parts.append(b.ell("PkBtn", surf((x0 + x1) / 2, 1.457, 0.017), (0.008, 0.005, 0.008), M_brass, 8, 5))
    # black name plate over the right pocket, small badge over the left
    torso_parts.append(panel("NamePlate", [(0.06, 1.53), (0.16 * w, 1.53), (0.16 * w, 1.51), (0.06, 1.51)], M_name, 0.013))
    torso_parts.append(b.ell("Badge", surf(-0.11 * w, 1.53, 0.014), (0.02, 0.006, 0.022), M_brass, 10, 6))
    # whistle lanyard: cord from the left shoulder looping to the left pocket
    pts = [surf(-0.24 * w, 1.63, 0.012), surf(-0.2 * w, 1.55, 0.016), surf(-0.15 * w, 1.47, 0.018), surf(-0.1 * w, 1.46, 0.018)]
    torso_parts.append(b.tube("Lanyard", pts, [0.006] * 4, M_cord, 5))
    # big brass buckle on the belt
    torso_parts.append(b.ell("Buckle", surf(0, 0.965, 0.012), (0.045, 0.008, 0.03), M_brass, 10, 6))
    # peaked cap: navy crown, red band, black peak, brass badge
    cz = 2.2 + (0.04 if c.get("species") in ("elephant", "buffalo") else 0.0)
    head_parts.append(b.ell("CapCrown", (0, -0.02, cz + 0.045), (0.215 * hk, 0.225 * hk, 0.06), M_navy, 16, 8))
    head_parts.append(b.ell("CapBand", (0, -0.01, cz), (0.2 * hk, 0.21 * hk, 0.035), M_red if c.get("cap_band", True) else M_navy, 16, 6))
    head_parts.append(b.ell("Peak", (0, 0.15 * hk, cz - 0.02), (0.13 * hk, 0.085, 0.012), M_black, 14, 6))
    head_parts.append(b.ell("CapBadge", (0, 0.19 * hk, cz + 0.025), (0.028, 0.008, 0.03), M_brass, 10, 6))
    # lathi (bamboo stick) held in the right hand, pointing down and forward
    if c.get("lathi", True):
        x = AX + 0.01
        parts_r.append(b.tube("Lathi", [Vector((x, 0.06, 1.05)), Vector((x, 0.1, 0.88)), Vector((x, 0.16, 0.45))], [0.016, 0.016, 0.014], M_lathi, 6))
        for z in (0.98, 0.7):
            parts_r.append(b.ell("LathiRing", (x, 0.08 + (1.05 - z) * 0.12, z), (0.02, 0.02, 0.008), M_brass, 8, 4))

for cid, c in CAST.items():
    if cid in SKIP or (ONLY and cid not in ONLY):
        continue
    try:
        build(cid, c)
    except Exception as e:
        import traceback
        traceback.print_exc()
        print("FAILED", cid, e)
