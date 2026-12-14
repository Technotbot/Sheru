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
from mathutils import Vector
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

    # ---------------- head
    k = 1.18 if sp in ("rhino", "elephant", "buffalo") else 1.0
    R = 0.19 * k
    base = [("ELLIPSOID", tuple(HC + Vector((0, -0.01, 0.01))), R, (1.0, 1.0, 1.02)),
            ("ELLIPSOID", (0, -0.01, 1.8), 0.105 * w, (1.0, 1.0, 1.35))]
    lite = []
    nose_c, nose_p, mouth_z = "#2a1a1a", None, 1.9
    eye_x, eye_z = 0.068, 2.07
    if sp in FELINE:
        base += [("ELLIPSOID", (0, 0.15, 2.05), 0.075, (0.85, 1.4, 0.7)), ("ELLIPSOID", (0, 0.12, 2.105), 0.095, (1.55, 0.6, 0.5)),
                 ("BALL", (-0.12, 0.08, 2.0), 0.085), ("BALL", (0.12, 0.08, 2.0), 0.085)]
        lite += [("ELLIPSOID", (0, 0.14, 1.965), 0.115, (1.0, 1.1, 0.82)), ("BALL", (-0.052, 0.2, 1.94), 0.068),
                 ("BALL", (0.052, 0.2, 1.94), 0.068), ("BALL", (0, 0.155, 1.88), 0.06)]
        nose_c = {"lion": "#5a3a36", "lioness": "#8a5a50", "tiger": "#a8645a", "panther": "#151515"}[sp]
        nose_p = (0, 1.985)
        if sp == "panther":
            light = shade(fur, 0.12)
    elif sp in ("dog", "fox"):
        base += [("ELLIPSOID", (0, 0.11, 2.1), 0.09, (1.4, 0.6, 0.5))]
        if sp == "dog":
            lite += [("ELLIPSOID", (0, 0.19, 1.97), 0.09, (0.95, 1.7, 0.8)), ("BALL", (-0.045, 0.2, 1.93), 0.055), ("BALL", (0.045, 0.2, 1.93), 0.055)]
            nose_p = (0, 1.995)
        else:
            lite += [("ELLIPSOID", (0, 0.2, 1.975), 0.075, (0.75, 2.0, 0.7)), ("BALL", (-0.085, 0.07, 1.94), 0.06), ("BALL", (0.085, 0.07, 1.94), 0.06)]
            light = "#f3ece0"
            nose_p = (0, 1.99)
        nose_c = "#141414"
        eye_x = 0.07
    elif sp in ("deer", "goat"):
        lite += [("ELLIPSOID", (0, 0.17, 1.96), 0.085, (0.8, 1.8 if sp == "deer" else 1.5, 0.85))]
        nose_c = "#2a1e1a"
        nose_p = (0, 1.975)
        eye_x, eye_z = 0.085, 2.06
    elif sp == "bear":
        base[0] = ("ELLIPSOID", tuple(HC), R * 1.08, (1.05, 1.0, 1.0))
        lite += [("ELLIPSOID", (0, 0.16, 1.96), 0.095, (1.0, 1.05, 0.85))]
        nose_c = "#141414"
        nose_p = (0, 1.985)
    elif sp == "rhino":
        base += [("ELLIPSOID", (0, 0.17, 1.95), 0.13, (1.0, 1.7, 0.9))]
        eye_x, eye_z = 0.1, 2.04
    elif sp == "elephant":
        base[0] = ("ELLIPSOID", tuple(HC + Vector((0, 0, 0.03))), R * 1.1, (1.0, 1.0, 1.05))
        eye_x, eye_z = 0.11, 2.06
    elif sp == "buffalo":
        base += [("ELLIPSOID", (0, 0.15, 1.95), 0.12, (1.2, 1.3, 0.9))]
        eye_x, eye_z = 0.11, 2.06
    elif sp == "monkey":
        lite += [("ELLIPSOID", (0, 0.11, 2.03), 0.15, (1.05, 0.55, 1.1)), ("ELLIPSOID", (0, 0.17, 1.95), 0.07, (1.15, 0.9, 0.8))]
        light = "#e0bf96"
        eye_x = 0.055
        nose_c = "#5a3a2a"
        nose_p = (0, 1.985)
    if sp != "masked":
        base += [("BALL", (-eye_x, 0.17, eye_z), 0.028, None, None, True), ("BALL", (eye_x, 0.17, eye_z), 0.028, None, None, True)]
    else:
        base = [("ELLIPSOID", tuple(HC + Vector((0, -0.02, 0.03))), 0.24, (1.0, 1.0, 1.15)), base[1]]
    M_light = b.mat(light, 0, 0.85)
    head = b.meta("Head", base, M_fur if sp != "masked" else b.mat("#141416", 0, 0.8), 0.014, 0.6)
    head_parts.append(head)
    if lite:
        head_parts.append(b.meta("Muzzle", lite, M_light, 0.012, 0.6))
    dg = bpy.context.evaluated_depsgraph_get()
    hb = BVHTree.FromObject(head, dg)
    mz_ob = head_parts[-1] if lite else None
    mb_ = BVHTree.FromObject(mz_ob, dg) if mz_ob else None

    def hs(x, z, off=0.0):
        best = None
        for t in (hb, mb_):
            if t is None:
                continue
            hit = t.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
            if hit[0] and (best is None or hit[0].y > best):
                best = hit[0].y
        return Vector((x, (best if best is not None else 0.2) + off, z))

    if nose_p:
        head_parts.append(b.ell("Nose", hs(nose_p[0], nose_p[1], -0.01), (0.04, 0.028, 0.028), b.mat(nose_c, 0, 0.22), 10, 6))
        head_parts.append(b.ell("Mouth", hs(0, mouth_z, -0.006), (0.045, 0.012, 0.008), b.mat("#3a1616", 0, 0.5), 10, 6))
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
            p = hs(eye_x * sx, eye_z, -0.012)
            if sp in ("deer", "goat", "rhino", "elephant", "buffalo"):
                p = p + Vector((0.012 * sx, -0.005, 0))
            head_parts.append(b.ell("Sclera", p, (0.026, 0.016, 0.024), b.mat("#f4f1ea", 0, 0.2), 12, 8))
            head_parts.append(b.ell("Iris", p + Vector((0, 0.011, 0)), (0.017, 0.008, 0.019), b.mat(iris, 0, 0.15), 10, 6))
            head_parts.append(b.ell("Pupil", p + Vector((0, 0.016, 0)), (0.008, 0.004, 0.011 if sp in FELINE else 0.008), M_black, 8, 5))
            head_parts.append(b.ell("Brow", p + Vector((0.004 * sx, 0.006, 0.034)), (0.028, 0.008, 0.007), M_dark, 8, 5))
            # upper lid over the top of the eye (a calm, alive look instead of
            # a round stare) and a wet catchlight
            head_parts.append(b.ell("Lid", p + Vector((0, 0.003, 0.013)), (0.029, 0.018, 0.012), M_fur, 10, 6))
            head_parts.append(b.ell("Glint", p + Vector((-0.005 * sx, 0.02, 0.007)), (0.0045, 0.002, 0.0045), glint_m, 6, 4))
    # species extras
    if sp in FELINE or sp == "bear" or sp == "monkey":
        ex, ez, er = (0.15, 2.19, 0.05) if sp != "monkey" else (0.2, 2.05, 0.055)
        if sp == "bear":
            ex, ez, er = 0.14, 2.21, 0.055
        for sx in (-1, 1):
            head_parts.append(b.ell("Ear", (ex * sx, -0.02, ez), (er, er * 0.5, er), M_fur, 10, 6))
            head_parts.append(b.ell("EarIn", (ex * sx, 0.0, ez), (er * 0.6, er * 0.3, er * 0.6), b.mat("#d9a38c" if sp != "panther" else dark, 0, 0.8), 8, 5))
    if sp == "lion":
        mane = c.get("mane", shade(fur, -0.15))
        mshade = shade(mane, -0.15) if sum(lin(mane)) < 1.6 else shade(mane, -0.08)
        els = []
        gold_a = math.pi * (3 - math.sqrt(5))
        n = 90
        for i in range(n):
            yy = 1 - (i / (n - 1)) * 2
            r = math.sqrt(1 - yy * yy)
            d = Vector((math.cos(gold_a * i) * r, math.sin(gold_a * i) * r, yy))
            if d.y > 0.32 and d.z < 0.5:
                continue
            if d.z < -0.85:
                continue
            root = HC + Vector((d.x * 0.19, d.y * 0.18 - 0.03, d.z * 0.2))
            L = 0.11 + 0.08 * (1 - d.z) * 0.5
            flow = (Vector((d.x * 1.1, d.y * 0.5 - 0.3, d.z * 0.35)) + Vector((0, -0.1, -0.45))).normalized()
            els.append(("ELLIPSOID", tuple(root + flow * L * 0.5), 0.07, (0.6, 0.6, 1.0 + L * 3), flow.to_track_quat("Z", "Y")))
        els.append(("ELLIPSOID", (0, -0.1, 2.0), 0.21, (1.1, 1.0, 1.05)))
        head_parts.append(b.meta("Mane", els, b.mat(mane, 0, 0.85), 0.018, 0.35))
        head_parts.append(b.meta("ManeIn", [("ELLIPSOID", (0, -0.06, 1.82), 0.17, (1.2, 1.0, 0.85))], b.mat(mshade, 0, 0.85), 0.02, 0.5))
    if sp in FELINE or sp in ("dog", "fox"):
        wm = b.mat("#f4f0e8" if sp != "panther" else "#9a9a9a", 0, 0.5)
        for sx in (-1, 1):
            for j in range(3):
                r0 = hs(0.04 * sx, 1.955 - j * 0.014, -0.004)
                d = Vector((sx * 0.9, 0.25 - j * 0.12, 0.08 - j * 0.07)).normalized()
                head_parts.append(b.tube("Whisker", [r0, r0 + d * 0.06, r0 + d * 0.12 + Vector((0, -0.01, -0.012))], [0.0016, 0.0012, 0.0005], wm, 3))
    if sp == "tiger":
        for i in range(5):
            x = -0.08 + i * 0.04
            head_parts.append(b.ell("Stripe", hs(x, 2.16 - abs(x) * 0.3, -0.002), (0.008, 0.006, 0.045), M_black, 6, 4))
        for sx in (-1, 1):
            for j in range(2):
                head_parts.append(b.ell("Stripe", hs(0.15 * sx, 2.02 - j * 0.05, -0.003), (0.035, 0.006, 0.008), M_black, 6, 4))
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
