"""Builds static 3D props (auction hall, shops, street) as GLB files.

Run:  blender -b -P art_src/props.py -- <project dir> [prop names...]
Writes art/props/<name>.glb. Units are metres, Blender +Y = the prop's front
(Godot -Z after export), origin on the floor.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["."]
ROOT = ARGS[0]
ONLY = ARGS[1:]


def lin(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


_M = {}


def mat(name, hexcol, metal=0.0, rough=0.6, emit=0.0):
    key = name
    if key in _M:
        return _M[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*lin(hexcol), 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*lin(hexcol), 1)
        b.inputs["Emission Strength"].default_value = emit
    _M[key] = m
    return m


def reset():
    _M.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setm(ob, m):
    ob.data.materials.clear()
    ob.data.materials.append(m)
    return ob


def smooth(ob, ang=0.6):
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def apply(ob):
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    for md in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)
    ob.select_set(False)
    return ob


def rbox(size, loc, m, bevel=0.02, seg=2, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        bv = ob.modifiers.new("b", "BEVEL")
        bv.width = bevel
        bv.segments = seg
        apply(ob)
    smooth(ob)
    return setm(ob, m)


def cyl(r, depth, loc, m, verts=16, rot=(0, 0, 0), r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
    ob = bpy.context.active_object
    return setm(smooth(ob), m)


def sphere(r, loc, m, seg=12, rings=8, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=r, location=loc)
    ob = bpy.context.active_object
    ob.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return setm(smooth(ob), m)


def torus(R, r, loc, m, rot=(0, 0, 0), seg=24, mseg=6):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=seg, minor_segments=mseg, location=loc, rotation=rot)
    return setm(smooth(bpy.context.active_object), m)


def tube(pts, r, m, nside=8):
    me = bpy.data.meshes.new("tube")
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = d.orthogonal().normalized()
        b = d.cross(a).normalized()
        rr = r[i] if isinstance(r, (list, tuple)) else r
        rings.append([bm.verts.new(p + (a * math.cos(2 * math.pi * k / nside) + b * math.sin(2 * math.pi * k / nside)) * rr) for k in range(nside)])
    for i in range(len(rings) - 1):
        for k in range(nside):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % nside], rings[i + 1][(k + 1) % nside], rings[i + 1][k])).smooth = True
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("tube", me)
    bpy.context.collection.objects.link(ob)
    return setm(ob, m)


def lathe(profile, loc, m, seg=24):
    """Revolve (radius, z) points around Z."""
    me = bpy.data.meshes.new("lathe")
    bm = bmesh.new()
    rings = [[bm.verts.new((r * math.cos(2 * math.pi * k / seg) + loc[0], r * math.sin(2 * math.pi * k / seg) + loc[1], z + loc[2])) for k in range(seg)] for r, z in profile]
    for i in range(len(rings) - 1):
        for k in range(seg):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % seg], rings[i + 1][(k + 1) % seg], rings[i + 1][k])).smooth = True
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("lathe", me)
    bpy.context.collection.objects.link(ob)
    return setm(ob, m)


def export(name):
    out = os.path.join(ROOT, "art", "props", name + ".glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    objs = [o for o in bpy.context.selected_objects if o.type == "MESH"]
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_animations=False)
    print("PROP", name, tris)


# ------------------------------------------------------------------ props

def p_auction_chair():
    vel = mat("Velvet", "#7a1420", 0, 0.92)
    gold = mat("GoldLeaf", "#d8a940", 0.6, 0.32)
    rbox((0.56, 0.52, 0.12), (0, 0.02, 0.46), vel, 0.05, 3)                 # cushion
    rbox((0.6, 0.56, 0.05), (0, 0.02, 0.39), gold, 0.015, 2)                 # seat frame
    # curved backrest: frame + padded panel
    back = rbox((0.5, 0.08, 0.6), (0, -0.25, 0.86), vel, 0.04, 3)
    sd = back.modifiers.new("bend", "SIMPLE_DEFORM")
    sd.deform_method = "BEND"
    sd.angle = 0.35
    sd.deform_axis = "Z"
    apply(back)
    frame = [Vector((-0.28, -0.27, 0.4)), Vector((-0.3, -0.3, 0.8)), Vector((-0.25, -0.29, 1.18)), Vector((0, -0.27, 1.24)),
             Vector((0.25, -0.29, 1.18)), Vector((0.3, -0.3, 0.8)), Vector((0.28, -0.27, 0.4))]
    tube(frame, 0.025, gold)
    sphere(0.035, (0, -0.27, 1.27), gold)
    for sx in (-1, 1):
        # cabriole legs
        for sy in (-1, 1):
            p0 = Vector((0.25 * sx, 0.22 * sy, 0.38))
            tube([p0, p0 + Vector((0.03 * sx, 0.03 * sy, -0.15)), p0 + Vector((0.0, 0.0, -0.3)), p0 + Vector((0.02 * sx, 0.02 * sy, -0.38))], [0.03, 0.025, 0.02, 0.025], gold)
        # armrests
        tube([Vector((0.3 * sx, -0.22, 0.72)), Vector((0.32 * sx, 0.0, 0.66)), Vector((0.31 * sx, 0.2, 0.62)), Vector((0.29 * sx, 0.24, 0.42))], 0.022, gold)
        rbox((0.07, 0.32, 0.04), (0.31 * sx, 0.0, 0.68), vel, 0.015, 2)
    export("auction_chair")


def p_chandelier():
    gold = mat("Brass", "#e0b450", 0.7, 0.25)
    crys = mat("Crystal", "#fff6e0", 0.0, 0.05, 1.5)
    bulb = mat("Bulb", "#ffe7b0", 0.0, 0.2, 6.0)
    cyl(0.02, 1.2, (0, 0, 0.6), gold, 8)                                     # chain/stem
    lathe([(0.0, -0.1), (0.12, -0.05), (0.16, 0.05), (0.1, 0.15), (0.05, 0.3), (0.0, 0.32)], (0, 0, -0.3), gold, 16)
    for tier, (R, z, n) in enumerate(((0.75, -0.25, 12), (0.5, 0.0, 9), (0.28, 0.22, 6))):
        torus(R, 0.022, (0, 0, z), gold, (0, 0, 0), 32, 6)
        for k in range(n):
            a = 2 * math.pi * k / n
            p = Vector((math.cos(a) * R, math.sin(a) * R, z))
            tube([Vector((0, 0, z + 0.25)), p * 0.5 + Vector((0, 0, z + 0.1)), p], 0.012, gold, 6)
            cyl(0.03, 0.06, p + Vector((0, 0, 0.03)), gold, 8)               # cup
            sphere(0.035, p + Vector((0, 0, 0.1)), bulb, 8, 6, (1, 1, 1.4))   # candle bulb
            for j in range(3):                                                # crystal drops
                q = p + Vector((math.cos(a + 0.6 * (j - 1)) * 0.07, math.sin(a + 0.6 * (j - 1)) * 0.07, -0.08 - 0.04 * j))
                bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.025, location=q)
                ic = bpy.context.active_object
                ic.scale = (0.6, 0.6, 1.4)
                setm(ic, crys)
    for k in range(18):                                                       # hanging crystal strands
        a = 2 * math.pi * k / 18
        for j in range(4):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.02, location=(math.cos(a) * 0.4, math.sin(a) * 0.4, -0.35 - j * 0.07))
            setm(bpy.context.active_object, crys)
    export("chandelier")


def p_curtain():
    vel = mat("CurtainVelvet", "#6e0f1a", 0, 0.9)
    gold = mat("Tassel", "#d8a940", 0.5, 0.35)
    me = bpy.data.meshes.new("curtain")
    bm = bmesh.new()
    W, H, nx, nz = 4.0, 7.0, 64, 20
    grid = []
    for iz in range(nz + 1):
        z = H * iz / nz
        row = []
        for ix in range(nx + 1):
            u = ix / nx
            x = (u - 0.5) * W
            # deep vertical folds, gathered toward the tie-back at 1/3 height
            fold = math.sin(u * math.pi * 14) * 0.12
            gather = 1.0 - 0.35 * math.exp(-((z - 2.2) ** 2) / 1.5)
            row.append(bm.verts.new((x * gather + (W * 0.17 * (1 - gather)), fold, z)))
        grid.append(row)
    for iz in range(nz):
        for ix in range(nx):
            bm.faces.new((grid[iz][ix], grid[iz][ix + 1], grid[iz + 1][ix + 1], grid[iz + 1][ix])).smooth = True
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("curtain", me)
    bpy.context.collection.objects.link(ob)
    ob.modifiers.new("so", "SOLIDIFY").thickness = 0.03
    apply(ob)
    setm(ob, vel)
    # valance (pelmet) on top with gold fringe
    rbox((W + 0.2, 0.25, 0.7), (0, 0.1, H + 0.2), vel, 0.08, 3)
    for k in range(40):
        cyl(0.012, 0.16, (-W / 2 + k * W / 39, 0.24, H - 0.2), gold, 6)
    torus(0.12, 0.03, (W * 0.17, 0.2, 2.2), gold, (math.pi / 2, 0, 0), 16, 6)
    sphere(0.06, (W * 0.17 + 0.05, 0.25, 1.9), gold, 10, 8, (1, 1, 1.8))
    export("curtain")


def p_podium():
    wood = mat("Walnut", "#4a2814", 0, 0.45)
    gold = mat("GoldTrim", "#d8a940", 0.6, 0.3)
    black = mat("MicBlack", "#151515", 0.3, 0.4)
    body = rbox((0.8, 0.55, 1.05), (0, 0, 0.53), wood, 0.03, 3)
    rbox((0.95, 0.65, 0.06), (0, 0, 0.03), wood, 0.02, 2)
    top = rbox((0.95, 0.7, 0.06), (0, -0.05, 1.12), wood, 0.02, 2)
    top.rotation_euler = (0.2, 0, 0)
    rbox((0.55, 0.02, 0.6), (0, 0.285, 0.6), gold, 0.01, 1)                  # front panel inlay
    rbox((0.45, 0.03, 0.5), (0, 0.29, 0.6), wood, 0.02, 2)
    sphere(0.06, (0, 0.31, 0.62), gold, 12, 8, (1, 0.3, 1))                   # crest
    tube([Vector((0.25, -0.15, 1.15)), Vector((0.2, -0.05, 1.3)), Vector((0.12, 0.05, 1.38))], 0.006, black, 6)
    sphere(0.025, (0.11, 0.07, 1.39), black, 10, 6, (1, 1.4, 1))
    # gavel and block
    cyl(0.07, 0.03, (-0.25, -0.1, 1.16), wood, 16)
    cyl(0.035, 0.14, (-0.25, -0.1, 1.22), wood, 12, (0, math.pi / 2, 0))
    cyl(0.012, 0.22, (-0.25, 0.0, 1.22), wood, 8, (math.pi / 2, 0, 0))
    export("podium")


def p_column():
    marble = mat("Marble", "#efe8dc", 0, 0.25)
    gold = mat("ColGold", "#d8a940", 0.6, 0.3)
    lathe([(0.0, 0.0), (0.42, 0.0), (0.42, 0.12), (0.36, 0.18), (0.38, 0.24), (0.32, 0.3)], (0, 0, 0), marble, 24)
    shaft = cyl(0.3, 7.2, (0, 0, 3.9), marble, 32)
    # flutes
    for k in range(16):
        a = 2 * math.pi * k / 16
        rbox((0.04, 0.04, 6.9), (math.cos(a) * 0.29, math.sin(a) * 0.29, 3.9), mat("Flute", "#ddd4c4", 0, 0.3), 0.015, 2)
    lathe([(0.3, 7.5), (0.36, 7.6), (0.42, 7.75), (0.5, 7.85), (0.5, 8.0), (0.0, 8.0)], (0, 0, 0), marble, 24)
    torus(0.33, 0.035, (0, 0, 7.52), gold, (0, 0, 0), 24, 6)
    export("column")


def p_rope_post():
    gold = mat("PostGold", "#d8a940", 0.65, 0.28)
    vel = mat("Rope", "#7a1420", 0, 0.85)
    lathe([(0.0, 0.0), (0.16, 0.0), (0.16, 0.04), (0.05, 0.08), (0.03, 0.12), (0.03, 0.9), (0.05, 0.95), (0.05, 0.98), (0.0, 1.0)], (0, 0, 0), gold, 16)
    sphere(0.05, (0, 0, 1.02), gold)
    pts = [Vector((0, 0, 0.92)) + Vector((0, 1.0 * t, -0.25 * math.sin(math.pi * t))) for t in [k / 10 for k in range(11)]]
    tube(pts, 0.025, vel, 8)
    export("rope_post")


def p_stage():
    wood = mat("StageWood", "#3a1a10", 0, 0.35)
    gold = mat("StageGold", "#d8a940", 0.6, 0.3)
    vel = mat("StageVelvet", "#6e0f1a", 0, 0.9)
    rbox((21.0, 9.0, 1.0), (0, 0, 0.5), wood, 0.03, 2)
    rbox((21.2, 0.12, 0.12), (0, 4.5, 0.98), gold, 0.02, 2)
    rbox((21.0, 0.1, 0.8), (0, 4.52, 0.45), vel, 0.02, 2)
    for i in range(3):                                                          # steps at the front centre
        rbox((4.0, 0.45, 0.32 * (i + 1)), (0, 4.75 + (2 - i) * 0.45, 0.16 * (i + 1)), wood, 0.02, 2)
    export("stage")


def p_wall_panel():
    cream = mat("Plaster", "#e6dccb", 0, 0.7)
    gold = mat("Moulding", "#cfa64a", 0.5, 0.35)
    wood = mat("Wainscot", "#4a2814", 0, 0.45)
    rbox((4.0, 0.1, 12.0), (0, 0, 6.0), cream, 0.0, 1)
    rbox((4.0, 0.16, 1.2), (0, 0.04, 0.6), wood, 0.02, 2)
    rbox((4.0, 0.2, 0.08), (0, 0.06, 1.22), gold, 0.02, 2)
    for z0, z1 in ((1.8, 5.8), (6.4, 10.8)):
        w, h = 3.0, z1 - z0
        for (x, z, sx, sz) in ((0, z0, w, 0.06), (0, z1, w, 0.06), (-w / 2, (z0 + z1) / 2, 0.06, h), (w / 2, (z0 + z1) / 2, 0.06, h)):
            rbox((sx, 0.1, sz), (x, 0.06, z), gold, 0.015, 2)
    rbox((4.0, 0.3, 0.3), (0, 0.1, 11.85), gold, 0.05, 3)                     # cornice
    # wall sconce
    cyl(0.06, 0.25, (0, 0.15, 5.0), gold, 10)
    sphere(0.09, (0, 0.25, 5.25), mat("SconceGlow", "#ffe7b0", 0, 0.2, 5.0), 10, 8, (1, 1, 1.3))
    export("wall_panel")


def p_plastic_chair():
    """Mumbai's red monobloc chair (chai stalls, chawls, weddings)."""
    red = mat("RedPlastic", "#b3141c", 0.0, 0.4)
    seat = rbox((0.46, 0.44, 0.04), (0, 0.02, 0.44), red, 0.02, 3)
    back = rbox((0.44, 0.04, 0.42), (0, -0.21, 0.7), red, 0.02, 3)
    back.rotation_euler = (-0.18, 0, 0)
    for k in range(4):                                     # slots in the backrest
        rbox((0.05, 0.05, 0.2), (-0.12 + k * 0.08, -0.2, 0.72), mat("Slot", "#7a0c12", 0, 0.5), 0.01, 1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p0 = Vector((0.21 * sx, 0.19 * sy, 0.43))
            tube([p0, p0 + Vector((0.03 * sx, 0.03 * sy, -0.43))], [0.025, 0.02], red)
        tube([Vector((0.23 * sx, -0.2, 0.44)), Vector((0.24 * sx, -0.05, 0.62)), Vector((0.24 * sx, 0.15, 0.62)), Vector((0.23 * sx, 0.2, 0.45))], 0.018, red)
    export("plastic_chair")


def p_stone_bench():
    """Promenade bench: basalt slab on two legs."""
    stone = mat("Basalt", "#5c5a56", 0.0, 0.8)
    rbox((1.6, 0.45, 0.08), (0, 0, 0.42), stone, 0.02, 2)
    for sx in (-1, 1):
        rbox((0.12, 0.4, 0.38), (0.62 * sx, 0, 0.19), stone, 0.02, 2)
    export("stone_bench")


def boolean_cut(target, cutter):
    md = target.modifiers.new("cut", "BOOLEAN")
    md.operation = "DIFFERENCE"
    md.solver = "EXACT"
    md.object = cutter
    apply(target)
    bpy.data.objects.remove(cutter, do_unlink=True)
    return target


def arch_cutter(x, y, w, h, depth):
    """Box + half-cylinder: a round-headed arch opening, bottom at z=0 of the wall."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, (h - w / 2) / 2))
    b = bpy.context.active_object
    b.scale = (w, depth, h - w / 2)
    bpy.ops.object.transform_apply(scale=True)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=w / 2, depth=depth, location=(x, y, h - w / 2), rotation=(math.pi / 2, 0, 0))
    c = bpy.context.active_object
    md = b.modifiers.new("u", "BOOLEAN")
    md.operation = "UNION"
    md.solver = "EXACT"
    md.object = c
    apply(b)
    bpy.data.objects.remove(c, do_unlink=True)
    return b


def hip_roof(x0, x1, y0, y1, z, rise, m, thick=0.12):
    """Hipped roof: rectangle at z, ridge along the longer side."""
    bm = bmesh.new()
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hw, hd = (x1 - x0) / 2, (y1 - y0) / 2
    r = min(hw, hd)
    a = [bm.verts.new(v) for v in ((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z))]
    if hw >= hd:
        r0 = bm.verts.new((cx - (hw - r), cy, z + rise))
        r1 = bm.verts.new((cx + (hw - r), cy, z + rise))
        bm.faces.new((a[0], a[1], r1, r0))
        bm.faces.new((a[1], a[2], r1))
        bm.faces.new((a[2], a[3], r0, r1))
        bm.faces.new((a[3], a[0], r0))
    else:
        r0 = bm.verts.new((cx, cy - (hd - r), z + rise))
        r1 = bm.verts.new((cx, cy + (hd - r), z + rise))
        bm.faces.new((a[0], a[1], r0))
        bm.faces.new((a[1], a[2], r1, r0))
        bm.faces.new((a[2], a[3], r1))
        bm.faces.new((a[3], a[0], r0, r1))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    me = bpy.data.meshes.new("roof")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("roof", me)
    bpy.context.collection.objects.link(ob)
    so = ob.modifiers.new("so", "SOLIDIFY")
    so.thickness = thick
    apply(ob)
    return setm(ob, m)


def p_police_chowki():
    """South-Mumbai style police chowki (fictional): basalt ground floor with an
    arched verandah, cream plaster upper floor with green louvred windows,
    Mangalore-tile hipped roof, blue signboard, blue lamp, compound wall with
    railings and a gate, sentry box, barricades. Front = +Y. ~14 x 10 m."""
    stone = mat("TriStone", "#6a645c", 0, 0.85)
    stone_d = mat("TriStoneDark", "#4e4943", 0, 0.9)
    plaster = mat("TriPlaster", "#e6dcc2", 0, 0.8)
    trim = mat("Trim", "#f4efe2", 0, 0.6)
    tile = mat("TriTile", "#a24f2e", 0, 0.75)
    wood = mat("WindowGreen", "#2e5a3c", 0, 0.55)
    door = mat("DoorWood", "#5a3a22", 0, 0.5)
    glass = mat("Glass", "#2a3540", 0.2, 0.15)
    blue = mat("SignBlue", "#1c3c8c", 0, 0.45)
    white = mat("SignWhite", "#f2f2f2", 0, 0.5)
    iron = mat("Iron", "#1c1c1e", 0.6, 0.45)
    gold = mat("Brass", "#c9a227", 0.85, 0.3)
    lamp = mat("BlueLamp", "#3a7aff", 0, 0.3, 4.0)
    warm = mat("WarmLamp", "#ffd9a0", 0, 0.3, 3.0)
    red = mat("BarrierRed", "#c8261e", 0, 0.5)
    W, D = 14.0, 10.0
    y_front = D / 2
    # plinth + front steps
    rbox((W + 0.6, D + 0.6, 0.6), (0, 0, 0.3), stone_d, 0.03, 1)
    for i in range(3):
        rbox((4.4 - i * 0.2, 0.35, 0.2 * (i + 1)), (0, y_front + 0.3 + 0.35 * (2 - i) + 0.18, 0.1 * (i + 1)), stone_d, 0.02, 1)
    # ground floor: back block + verandah arcade
    back = rbox((W, D - 2.6, 3.8), (0, -1.3, 0.6 + 1.9), stone, 0.02, 1)
    # doors and windows cut into the inner wall (the verandah's back wall)
    inner_y = y_front - 2.6
    for x in (-4.8, -2.4, 0.0, 2.4, 4.8):
        if x == 0.0:
            ct = arch_cutter(x, inner_y, 1.8, 3.0, 0.6)
        else:
            ct = arch_cutter(x, inner_y, 1.2, 2.4, 0.6)
            ct.location.z += 0.6
        ct.location.z += 0.6
        boolean_cut(back, ct)
    # door leaves and window shutters set into those openings
    rbox((1.7, 0.08, 2.9), (0, inner_y - 0.18, 0.6 + 1.45), door, 0.01, 1)
    rbox((0.05, 0.1, 2.8), (0, inner_y - 0.12, 0.6 + 1.45), iron, 0, 1)
    for x in (-4.8, -2.4, 2.4, 4.8):
        rbox((1.1, 0.06, 2.2), (x, inner_y - 0.2, 1.2 + 0.6 + 1.0), wood, 0.01, 1)
        for k in range(7):
            rbox((1.0, 0.02, 0.05), (x, inner_y - 0.16, 1.2 + 0.6 + 0.2 + k * 0.28), trim, 0, 1)
    # verandah floor and arcade front wall with 5 arches
    rbox((W, 2.6, 0.05), (0, y_front - 1.3, 0.62), mat("Floor", "#8a8178", 0, 0.7), 0, 1)
    arcade = rbox((W, 0.6, 3.8), (0, y_front - 0.3, 0.6 + 1.9), stone, 0.02, 1)
    for x in (-5.2, -2.6, 0.0, 2.6, 5.2):
        ct = arch_cutter(x, y_front - 0.3, 2.0, 3.2, 1.0)
        ct.location.z += 0.6
        boolean_cut(arcade, ct)
    # keystones and arch trims
    for x in (-5.2, -2.6, 0.0, 2.6, 5.2):
        rbox((0.3, 0.12, 0.45), (x, y_front + 0.02, 0.6 + 3.2 + 0.05), trim, 0.01, 1)
    # verandah ceiling
    rbox((W, 2.6, 0.2), (0, y_front - 1.3, 4.3), plaster, 0, 1)
    # string course between floors
    rbox((W + 0.3, D + 0.3, 0.25), (0, 0, 4.5), trim, 0.03, 2)
    # first floor in plaster with 7 windows on the front, 4 per side
    upper = rbox((W, D, 3.4), (0, 0, 4.6 + 1.7), plaster, 0.02, 1)
    wins = []
    for x in (-5.6, -3.7, -1.85, 0.0, 1.85, 3.7, 5.6):
        wins.append(("f", x))
    for yy in (-3.0, -1.0, 1.0, 3.0):
        wins.append(("l", yy))
        wins.append(("r", yy))
    for side, v in wins:
        if side == "f":
            bpy.ops.mesh.primitive_cube_add(size=1, location=(v, y_front, 6.1))
            c = bpy.context.active_object
            c.scale = (1.0, 0.36, 1.7)
        else:
            sx = -1 if side == "l" else 1
            bpy.ops.mesh.primitive_cube_add(size=1, location=(sx * W / 2, v, 6.1))
            c = bpy.context.active_object
            c.scale = (0.36, 1.0, 1.7)
        bpy.ops.object.transform_apply(scale=True)
        boolean_cut(upper, c)
    for side, v in wins:
        if side == "f":
            loc, sz = (v, y_front - 0.16, 6.1), (0.96, 0.05, 1.66)
            rbox((1.25, 0.22, 0.12), (v, y_front + 0.05, 5.2), trim, 0.01, 1)       # sill
            rbox((1.25, 0.2, 0.18), (v, y_front + 0.04, 7.03), trim, 0.01, 1)       # lintel
            for k in range(8):
                rbox((0.9, 0.03, 0.04), (v, y_front - 0.12, 5.4 + k * 0.2), wood, 0, 1)
            rbox((0.04, 0.06, 1.66), (v, y_front - 0.12, 6.1), wood, 0, 1)
            # little wrought-iron balconette
            rbox((1.2, 0.04, 0.04), (v, y_front + 0.22, 5.75), iron, 0, 1)
            for k in range(7):
                rbox((0.02, 0.02, 0.5), (v - 0.54 + k * 0.18, y_front + 0.22, 5.5), iron, 0, 1)
        else:
            sx = -1 if side == "l" else 1
            loc, sz = (sx * (W / 2 - 0.16), v, 6.1), (0.05, 0.96, 1.66)
            rbox((0.22, 1.25, 0.12), (sx * (W / 2 + 0.05), v, 5.2), trim, 0.01, 1)
            rbox((0.2, 1.25, 0.18), (sx * (W / 2 + 0.04), v, 7.03), trim, 0.01, 1)
            for k in range(8):
                rbox((0.03, 0.9, 0.04), (sx * (W / 2 - 0.12), v, 5.4 + k * 0.2), wood, 0, 1)
        rbox(sz, loc, glass, 0, 1)
    # cornice + roof
    rbox((W + 0.5, D + 0.5, 0.3), (0, 0, 8.15), trim, 0.04, 2)
    hip_roof(-W / 2 - 0.7, W / 2 + 0.7, -D / 2 - 0.7, D / 2 + 0.7, 8.3, 3.4, tile, 0.14)
    # ridge tiles
    rbox((W + 1.4 - (D + 1.4), 0.22, 0.14), (0, 0, 8.3 + 3.48), mat("Ridge", "#7a3a22", 0, 0.7), 0.04, 2)
    # central pediment over the entrance with the emblem
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in ((-2.4, y_front + 0.95, 8.2), (2.4, y_front + 0.95, 8.2), (0, y_front + 0.95, 9.9))]
    bm.faces.new(vs)
    me = bpy.data.meshes.new("ped")
    bm.to_mesh(me)
    bm.free()
    ped = bpy.data.objects.new("ped", me)
    bpy.context.collection.objects.link(ped)
    pso = ped.modifiers.new("so", "SOLIDIFY")
    pso.thickness = 0.35
    pso.offset = 0.0
    apply(ped)
    setm(ped, trim)
    cyl(0.42, 0.08, (0, y_front + 1.16, 8.85), blue, 24, (math.pi / 2, 0, 0))
    torus(0.42, 0.04, (0, y_front + 1.2, 8.85), gold, (math.pi / 2, 0, 0), 24, 6)
    # five-point star emblem (fictional)
    bm = bmesh.new()
    pts = []
    for k in range(10):
        a = math.pi / 2 + k * math.pi / 5
        rr = 0.3 if k % 2 == 0 else 0.13
        pts.append(bm.verts.new((math.cos(a) * rr, y_front + 1.21, 8.85 + math.sin(a) * rr)))
    bm.faces.new(pts)
    me = bpy.data.meshes.new("star")
    bm.to_mesh(me)
    bm.free()
    st = bpy.data.objects.new("star", me)
    bpy.context.collection.objects.link(st)
    st.modifiers.new("so", "SOLIDIFY").thickness = 0.03
    apply(st)
    setm(st, gold)
    # blue signboard across the arcade (text is added in game)
    rbox((7.6, 0.12, 0.85), (0, y_front + 0.08, 4.05), blue, 0.02, 2)
    rbox((7.8, 0.1, 0.05), (0, y_front + 0.09, 4.5), white, 0, 1)
    rbox((7.8, 0.1, 0.05), (0, y_front + 0.09, 3.6), white, 0, 1)
    # blue lamp over the entrance on a bracket
    rbox((0.06, 0.6, 0.06), (0, y_front + 0.3, 3.45), iron, 0, 1)
    sphere(0.2, (0, y_front + 0.6, 3.25), lamp, 14, 10)
    cyl(0.1, 0.1, (0, y_front + 0.6, 3.48), iron, 12)
    # verandah ceiling lamps
    for x in (-5.2, 0.0, 5.2):
        sphere(0.13, (x, y_front - 1.3, 4.05), warm, 10, 8)
    # drain pipes and AC units (Mumbai detail)
    for sx in (-1, 1):
        cyl(0.06, 8.2, (sx * (W / 2 - 0.15), y_front + 0.08, 4.4), mat("Pipe", "#3a3a3a", 0.2, 0.6), 8)
        rbox((0.3, 0.85, 0.55), (sx * (W / 2 + 0.17), -2.0, 5.2), mat("AC", "#d8d8d4", 0.1, 0.45), 0.03, 2)
        for k in range(5):
            rbox((0.02, 0.75, 0.02), (sx * (W / 2 + 0.33), -2.0, 5.0 + k * 0.09), iron, 0, 1)
    # compound: low basalt wall + railings, gate posts with lamps
    yc = y_front + 3.6
    for sx in (-1, 1):
        xa, xb = 2.4, W / 2 + 1.0
        rbox((xb - xa, 0.35, 0.7), (sx * (xa + xb) / 2, yc, 0.35), stone_d, 0.02, 1)
        rbox((xb - xa, 0.08, 0.06), (sx * (xa + xb) / 2, yc, 1.75), iron, 0, 1)
        n = int((xb - xa) / 0.16)
        for k in range(n):
            x = sx * (xa + 0.08 + k * 0.16)
            rbox((0.025, 0.025, 1.05), (x, yc, 1.22), iron, 0, 1)
            cyl(0.02, 0.1, (x, yc, 1.8), gold, 6, (0, 0, 0), 0.0)
        # side walls back to the building
        rbox((0.35, yc - (y_front - 0.5), 0.7), (sx * xb, (yc + y_front - 0.5) / 2, 0.35), stone_d, 0.02, 1)
        # gate pillar with lamp
        rbox((0.6, 0.6, 2.3), (sx * 2.1, yc, 1.15), stone, 0.03, 2)
        rbox((0.75, 0.75, 0.15), (sx * 2.1, yc, 2.35), trim, 0.02, 1)
        cyl(0.18, 0.4, (sx * 2.1, yc, 2.65), glass, 10)
        sphere(0.12, (sx * 2.1, yc, 2.65), warm, 10, 8)
        cyl(0.22, 0.06, (sx * 2.1, yc, 2.88), iron, 10)
        # open iron gate leaves swung inwards
        # open iron gate leaf swung inwards: frame + vertical bars
        hinge = Vector((sx * 1.8, yc, 0))
        dirv = Vector((0, -1, 0))   # swung open, pointing into the compound
        for zz in (0.25, 1.75):
            p0 = hinge + Vector((0, 0, zz))
            tube([p0, p0 + dirv * 1.8], 0.025, iron, 6)
        for k in range(10):
            p0 = hinge + dirv * (0.09 + k * 0.18)
            tube([p0 + Vector((0, 0, 0.2)), p0 + Vector((0, 0, 1.85))], 0.012, iron, 5)
    # sentry box beside the gate
    sx0, sy0 = 3.4, yc - 1.4
    rbox((1.2, 1.2, 2.3), (sx0, sy0, 1.15), mat("SentryWhite", "#ece8dc", 0, 0.6), 0.03, 2)
    rbox((0.8, 0.1, 0.9), (sx0, sy0 + 0.58, 1.5), glass, 0, 1)
    hip_roof(sx0 - 0.85, sx0 + 0.85, sy0 - 0.85, sy0 + 0.85, 2.3, 0.5, blue, 0.06)
    rbox((1.25, 0.02, 0.25), (sx0, sy0 + 0.61, 2.05), red, 0, 1)
    # two blue-and-white police barricades in front of the gate
    for sx in (-1, 1):
        bx = sx * 3.2
        by = yc + 1.6
        for k in range(6):
            rbox((0.35, 0.08, 0.32), (bx - 0.875 + k * 0.35, by, 0.75), blue if k % 2 == 0 else white, 0, 1)
        for lx in (-0.9, 0.9):
            rbox((0.06, 0.5, 0.06), (bx + lx, by, 0.03), iron, 0, 1)
            rbox((0.06, 0.06, 0.95), (bx + lx, by, 0.5), iron, 0, 1)
    # notice board on the verandah
    rbox((1.4, 0.06, 0.9), (-3.9, inner_y + 0.05, 2.1), mat("Cork", "#a07850", 0, 0.8), 0.01, 1)
    for k in range(5):
        rbox((0.28, 0.01, 0.36), (-4.4 + k * 0.25, inner_y + 0.09, 2.1 + (k % 2) * 0.12), white, 0, 1)
    # benches on the verandah
    stone_b = mat("Basalt", "#5c5a56", 0.0, 0.8)
    for x in (-5.5, 5.5):
        rbox((1.6, 0.45, 0.08), (x, inner_y + 0.5, 1.02), stone_b, 0.02, 2)
        for lx in (-0.62, 0.62):
            rbox((0.12, 0.4, 0.38), (x + lx, inner_y + 0.5, 0.79), stone_b, 0.02, 2)
    # potted plants by the steps
    for sx in (-1, 1):
        cyl(0.28, 0.5, (sx * 2.6, y_front + 0.6, 0.85), mat("Pot", "#9a4a2a", 0, 0.8), 12, (0, 0, 0), 0.34)
        sphere(0.45, (sx * 2.6, y_front + 0.6, 1.4), mat("Leaf", "#2f6a2a", 0, 0.8), 10, 8, (1, 1, 0.9))
    export("police_chowki")


# ------------------------------------------------------------------ v0.6 shops and mall

GOODS = ["#d8382c", "#2c6ad8", "#f2c230", "#2c9a4a", "#f07a1a", "#8a2ca8", "#f4f0e6", "#1a1a1a"]


def _goods_mats():
    return [mat("Good%d" % i, h, 0.0, 0.45) for i, h in enumerate(GOODS)]


def _shelf_goods(rnd, x0, x1, y, z, depth, gm, maxh=0.28):
    """Packets, bottles and jars packed along one shelf board."""
    x = x0
    while x < x1 - 0.06:
        kind = rnd.random()
        m = gm[rnd.randrange(len(gm))]
        if kind < 0.5:      # packet / box
            w = rnd.uniform(0.07, 0.16)
            h = rnd.uniform(0.12, maxh)
            rbox((w, depth * rnd.uniform(0.5, 0.85), h), (x + w / 2, y, z + h / 2), m, 0.006, 1)
            x += w + 0.012
        elif kind < 0.8:    # bottle
            h = rnd.uniform(0.16, maxh)
            cyl(0.035, h * 0.75, (x + 0.04, y, z + h * 0.375), m, 8)
            cyl(0.035, h * 0.25, (x + 0.04, y, z + h * 0.875), m, 8, (0, 0, 0), 0.012)
            x += 0.085
        else:               # jar
            h = rnd.uniform(0.1, 0.18)
            cyl(0.055, h, (x + 0.06, y, z + h / 2), mat("JarGlass", "#c8d8d0", 0.0, 0.08), 10)
            cyl(0.057, 0.025, (x + 0.06, y, z + h + 0.012), m, 10)
            x += 0.125


def p_shop_shelf():
    """Kirana wall rack: painted steel uprights, 5 boards crammed with goods."""
    import random
    rnd = random.Random(11)
    steel = mat("ShelfSteel", "#3a5a7a", 0.3, 0.5)
    board = mat("ShelfBoard", "#c9b48a", 0.0, 0.7)
    W, D, H = 2.0, 0.45, 2.1
    for sx in (-1, 1):
        for sy in (0.03, D - 0.03):
            rbox((0.04, 0.04, H), (sx * (W / 2 - 0.02), sy, H / 2), steel, 0.004, 1)
    rbox((W, 0.02, H), (0, 0.0, H / 2), mat("ShelfBack", "#e6ddc8", 0.0, 0.9), 0, 1)
    gm = _goods_mats()
    for k in range(5):
        z = 0.12 + k * 0.42
        rbox((W - 0.04, D, 0.025), (0, D / 2, z), board, 0.004, 1)
        if k < 5:
            _shelf_goods(rnd, -W / 2 + 0.04, W / 2 - 0.04, D * 0.55, z + 0.0125, D, gm, 0.3 if k else 0.36)
    export("shop_shelf")


def p_shop_counter():
    """Shop counter: teak body, glass top display of sweets/goods, steel
    weighing scale, cash box, a bell and a jar of toffees."""
    import random
    rnd = random.Random(5)
    teak = mat("Teak", "#7a4a26", 0.0, 0.45)
    glass = mat("CounterGlass", "#d8e8e8", 0.0, 0.05)
    L, D, H = 2.4, 0.6, 0.95
    rbox((L, D, H - 0.3), (0, D / 2, (H - 0.3) / 2), teak, 0.01, 2)
    for i in range(4):
        rbox((0.02, 0.01, 0.5), (-L / 2 + 0.3 + i * 0.6, D + 0.002, 0.33), mat("TeakDark", "#4a2a14", 0, 0.5), 0, 1)
    rbox((L, D, 0.02), (0, D / 2, H - 0.3), teak, 0.004, 1)
    rbox((L, D, 0.28), (0, D / 2, H - 0.15), glass, 0.004, 1)
    gm = _goods_mats()
    _shelf_goods(rnd, -L / 2 + 0.08, L / 2 - 0.5, D * 0.5, H - 0.29, D * 0.8, gm, 0.22)
    # scale
    stl = mat("Steel", "#c8c8c8", 0.9, 0.25)
    rbox((0.3, 0.22, 0.05), (L / 2 - 0.3, D / 2, H + 0.025), stl, 0.01, 2)
    cyl(0.13, 0.015, (L / 2 - 0.3, D / 2, H + 0.06), stl, 20)
    rbox((0.12, 0.02, 0.09), (L / 2 - 0.3, D - 0.08, H + 0.08), mat("ScaleFace", "#e8f0e0", 0.0, 0.3, 0.6), 0.004, 1)
    # cash box and bell
    rbox((0.3, 0.22, 0.1), (-L / 2 + 0.3, 0.15, H + 0.05), mat("CashBox", "#2a4a8a", 0.5, 0.35), 0.008, 2)
    cyl(0.04, 0.035, (-L / 2 + 0.6, D * 0.6, H + 0.02), mat("Brass", "#c9a227", 0.9, 0.3), 12, (0, 0, 0), 0.015)
    cyl(0.07, 0.18, (0.1, D * 0.6, H + 0.09), mat("JarGlass", "#c8d8d0", 0.0, 0.08), 14)
    for i in range(9):
        sphere(0.02, (0.1 + rnd.uniform(-0.04, 0.04), D * 0.6 + rnd.uniform(-0.04, 0.04), H + 0.03 + rnd.uniform(0, 0.1)), gm[i % len(gm)], 6, 4)
    export("shop_counter")


def p_shop_fridge():
    """Cold-drink fridge: white body, glass door, rows of bottles, a lit
    header sign (fictional brand)."""
    import random
    rnd = random.Random(3)
    W, D, H = 0.8, 0.7, 1.95
    body = mat("FridgeBody", "#e8e8ea", 0.2, 0.35)
    rbox((W, D, H), (0, D / 2, H / 2), body, 0.02, 2)
    for x in (-(W - 0.1) / 2, (W - 0.1) / 2):
        rbox((0.04, 0.03, H - 0.45), (x, D + 0.005, 0.95), body, 0.004, 1)
    rbox((W - 0.1, 0.03, 0.04), (0, D + 0.005, 0.25), body, 0.004, 1)
    rbox((W - 0.04, 0.03, 0.22), (0, D + 0.01, H - 0.14), mat("FridgeSign", "#d8382c", 0.0, 0.4, 1.4), 0.01, 1)
    rbox((0.03, 0.04, 0.5), (W / 2 - 0.08, D + 0.03, 1.0), mat("Steel", "#c8c8c8", 0.9, 0.25), 0.008, 1)
    gm = _goods_mats()
    for row in range(4):
        z = 0.3 + row * 0.33
        rbox((W - 0.12, D - 0.1, 0.012), (0, D / 2, z), mat("Wire", "#b0b0b0", 0.8, 0.3), 0, 1)
        for i in range(6):
            m = gm[(row * 3 + i) % 6]
            x = -W / 2 + 0.12 + i * 0.11
            cyl(0.03, 0.2, (x, D - 0.12, z + 0.1), m, 8)
            cyl(0.03, 0.06, (x, D - 0.12, z + 0.23), m, 8, (0, 0, 0), 0.01)
    export("shop_fridge")


def p_medicine_shelf():
    """Chemist wall: white cabinets with glass doors, rows of small boxes and
    bottles, a green cross sign."""
    import random
    rnd = random.Random(21)
    W, D, H = 2.0, 0.35, 2.2
    white = mat("CabWhite", "#f2f2ee", 0.0, 0.4)
    rbox((W, D, H), (0, D / 2 - 0.02, H / 2), white, 0.01, 1)
    pastel = [mat("Med%d" % i, h, 0.0, 0.5) for i, h in enumerate(["#f4f0e6", "#e8b8b8", "#b8d8e8", "#c8e8c0", "#f0e0a0", "#ffffff"])]
    for k in range(6):
        z = 0.2 + k * 0.32
        rbox((W - 0.06, D - 0.04, 0.015), (0, D / 2 + 0.01, z), white, 0, 1)
        x = -W / 2 + 0.06
        while x < W / 2 - 0.1:
            w = rnd.uniform(0.05, 0.11)
            h = rnd.uniform(0.07, 0.2)
            rbox((w, 0.12, h), (x + w / 2, D * 0.6, z + h / 2 + 0.008), pastel[rnd.randrange(len(pastel))], 0.003, 1)
            x += w + 0.01
    # glass doors: just the frames and handles, so the stock reads clearly
    for x in (-W / 2, -W / 4, 0, W / 4, W / 2):
        rbox((0.025, 0.03, H - 0.2), (x, D + 0.01, H / 2 + 0.05), white, 0, 1)
    export("medicine_shelf")


def p_cafe_table():
    """Irani cafe: round white-marble top on a black cast-iron base, two
    bentwood chairs."""
    marble = mat("Marble", "#f0ece4", 0.0, 0.15)
    iron = mat("CastIron", "#1e1e1e", 0.6, 0.45)
    cyl(0.38, 0.03, (0, 0, 0.75), marble, 24)
    cyl(0.03, 0.72, (0, 0, 0.37), iron, 10)
    cyl(0.22, 0.03, (0, 0, 0.015), iron, 16)
    wood = mat("Bentwood", "#4a2a16", 0.0, 0.45)
    for sy in (-1, 1):
        y = sy * 0.62
        cyl(0.2, 0.035, (0, y, 0.46), wood, 18)
        for lx, ly in ((-0.14, -0.14), (0.14, -0.14), (-0.14, 0.14), (0.14, 0.14)):
            tube([Vector((lx, y + ly, 0.0)), Vector((lx * 1.05, y + ly * 1.05, 0.45))], 0.014, wood, 6)
        # bent back: hoop behind the seat (away from the table)
        by = y + sy * 0.17
        tube([Vector((-0.17, by, 0.46)), Vector((-0.18, by + sy * 0.02, 0.75)), Vector((-0.1, by + sy * 0.03, 0.9)),
              Vector((0.1, by + sy * 0.03, 0.9)), Vector((0.18, by + sy * 0.02, 0.75)), Vector((0.17, by, 0.46))], 0.014, wood, 6)
    # chai glasses and a plate of bun maska
    for x in (-0.12, 0.12):
        cyl(0.03, 0.09, (x, 0.08, 0.81), mat("ChaiGlass", "#c89a5a", 0.0, 0.1), 10, (0, 0, 0), 0.036)
    cyl(0.1, 0.012, (0.0, -0.12, 0.772), mat("Plate", "#f8f8f4", 0.0, 0.2), 18)
    sphere(0.06, (0.0, -0.12, 0.8), mat("Bun", "#d8a050", 0.0, 0.6), 10, 6, (1, 1, 0.6))
    export("cafe_table")


def p_clothes_rack():
    """Chrome rail with hanging shirts and jackets in many colours."""
    import random
    rnd = random.Random(9)
    chrome = mat("Chrome", "#d8d8d8", 1.0, 0.15)
    L = 1.6
    for sx in (-1, 1):
        cyl(0.018, 1.6, (sx * L / 2, 0, 0.8), chrome, 10)
        rbox((0.06, 0.5, 0.03), (sx * L / 2, 0, 0.015), chrome, 0.005, 1)
    cyl(0.015, L, (0, 0, 1.58), chrome, 10, (0, math.pi / 2, 0))
    cols = ["#f4f1e8", "#1a1a1a", "#7a1420", "#20304a", "#c9a227", "#2a6a4a", "#d87aa0", "#6a6a6a"]
    for i in range(13):
        x = -L / 2 + 0.1 + i * 0.11
        m = mat("Cloth%d" % (i % len(cols)), cols[(i * 3) % len(cols)], 0.0, 0.8)
        torus(0.03, 0.004, (x, 0, 1.55), chrome, (math.pi / 2, 0, 0), 10, 4)
        rbox((0.04, 0.42, 0.04), (x, 0, 1.49), chrome, 0.004, 1)
        rbox((0.05, 0.46, 0.66), (x, 0, 1.12), m, 0.02, 2)
        for sy in (-1, 1):
            rbox((0.045, 0.12, 0.42), (x, sy * 0.27, 1.22), m, 0.015, 2)
    export("clothes_rack")


def p_mirror_stand():
    """Full-length shop mirror in a gold frame."""
    gold = mat("GoldFrame", "#c9a227", 0.9, 0.3)
    rbox((0.7, 0.06, 1.9), (0, 0, 1.0), gold, 0.02, 2)
    rbox((0.62, 0.02, 1.82), (0, 0.035, 1.0), mat("Mirror", "#e8eef0", 1.0, 0.02), 0, 1)
    rbox((0.5, 0.4, 0.04), (0, -0.1, 0.02), gold, 0.01, 1)
    export("mirror_stand")


def p_ceiling_fan():
    """Three-blade ceiling fan (static model; the game spins it)."""
    m = mat("FanBody", "#6a5c4c", 0.4, 0.4)
    cyl(0.015, 0.4, (0, 0, -0.2), m, 8)
    cyl(0.09, 0.08, (0, 0, -0.44), m, 16)
    for k in range(3):
        a = k * 2 * math.pi / 3
        rbox((0.62, 0.11, 0.012), (math.cos(a) * 0.38, math.sin(a) * 0.38, -0.46), m, 0.004, 1, (0, 0.05, a))
    export("ceiling_fan")


def p_mall_store():
    """Mall shopfront module (8 m wide): glass front with chrome mullions, a
    lit fascia panel (text added in game), interior back wall glow, display
    plinths with mannequins."""
    chrome = mat("Chrome", "#d8d8d8", 1.0, 0.15)
    W, H = 8.0, 4.2
    for x in (-W / 2, -W / 4, 0, W / 4, W / 2):
        rbox((0.08, 0.1, H - 0.9), (x, 0, (H - 0.9) / 2), chrome, 0.01, 1)
    rbox((W, 0.04, H - 0.9), (0, 0, (H - 0.9) / 2), mat("ShopGlass", "#b8d0d8", 0.0, 0.03), 0, 1)
    rbox((W + 0.2, 0.3, 0.9), (0, 0.05, H - 0.45), mat("Fascia", "#1a1a1e", 0.3, 0.3), 0.02, 2)
    rbox((W - 0.6, 0.02, 0.5), (0, 0.21, H - 0.45), mat("FasciaGlow", "#fff4e0", 0.0, 0.4, 1.2), 0, 1)
    rbox((W, 4.0, 0.05), (0, -2.0, 0.025), mat("StoreFloor", "#e8e0d0", 0.0, 0.15), 0, 1)
    rbox((W, 0.1, H), (0, -4.0, H / 2), mat("StoreBack", "#f4efe4", 0.0, 0.5, 0.35), 0, 1)
    for sx in (-1, 1):
        rbox((0.1, 4.0, H), (sx * W / 2, -2.0, H / 2), mat("StoreSide", "#e8e2d4", 0.0, 0.5), 0, 1)
    mann = mat("Mannequin", "#f0ece6", 0.0, 0.3)
    for i, x in enumerate((-2.2, 0.0, 2.2)):
        cyl(0.4, 0.3, (x, -1.2, 0.15), mat("Plinth", "#2a2a2e", 0.2, 0.3), 20)
        sphere(0.12, (x, -1.2, 1.95), mann, 12, 8, (1, 1, 1.2))
        rbox((0.4, 0.22, 0.65), (x, -1.2, 1.45), mat("Cloth%d" % i, ["#7a1420", "#20304a", "#c9a227"][i], 0.0, 0.8), 0.06, 2)
        for sx in (-1, 1):
            cyl(0.05, 0.85, (x + sx * 0.1, -1.2, 0.72), mann, 8)
    export("mall_store")


def p_escalator():
    """Mall escalator: 4.6 m rise over 8 m, steel side panels, glass
    balustrades with black rubber handrails, ridged steps."""
    steel = mat("Steel", "#b8b8bc", 0.9, 0.3)
    rise, run, w = 4.6, 8.0, 1.2
    ang = math.atan2(rise, run)
    Lr = math.hypot(rise, run)
    for sx in (-1, 1):
        rbox((0.12, Lr + 2.0, 0.9), (sx * (w / 2 + 0.06), run / 2, rise / 2 + 0.2), steel, 0.02, 1, (ang, 0, 0))
        rbox((0.03, Lr + 1.6, 0.9), (sx * (w / 2 + 0.06), run / 2, rise / 2 + 1.05), mat("Balustrade", "#c8dce0", 0.0, 0.04), 0, 1, (ang, 0, 0))
        rbox((0.08, Lr + 1.7, 0.06), (sx * (w / 2 + 0.06), run / 2, rise / 2 + 1.52), mat("Handrail", "#141414", 0.0, 0.4), 0.02, 2, (ang, 0, 0))
    n = 24
    for i in range(n):
        t = (i + 0.5) / n
        rbox((w, run / n + 0.02, rise / n + 0.02), (0, t * run, t * rise - rise / n / 2), mat("Step", "#5a5a5e", 0.7, 0.35), 0, 1)
    rbox((w + 0.4, 1.2, 0.06), (0, -0.5, 0.0), steel, 0.01, 1)
    rbox((w + 0.4, 1.2, 0.06), (0, run + 0.5, rise), steel, 0.01, 1)
    export("escalator")


def p_fountain():
    """Mall atrium fountain: round marble basin, tiered centre, water."""
    marble = mat("Marble", "#f0ece4", 0.0, 0.15)
    lathe([(2.2, 0.0), (2.3, 0.05), (2.3, 0.5), (2.1, 0.55), (2.05, 0.2), (0.0, 0.2)], (0, 0, 0), marble, 40)
    cyl(2.05, 0.02, (0, 0, 0.42), mat("Water", "#4a8ab0", 0.0, 0.02), 40)
    lathe([(0.3, 0.2), (0.25, 1.2), (0.9, 1.3), (0.85, 1.4), (0.2, 1.4), (0.15, 2.2), (0.45, 2.3), (0.0, 2.35)], (0, 0, 0), marble, 24)
    cyl(0.85, 0.02, (0, 0, 1.36), mat("Water", "#4a8ab0", 0.0, 0.02), 24)
    export("fountain")


def p_planter():
    """Mall planter: square stone box with a palm."""
    rbox((1.2, 1.2, 0.6), (0, 0, 0.3), mat("PlanterStone", "#8a8278", 0.0, 0.6), 0.03, 2)
    rbox((1.1, 1.1, 0.02), (0, 0, 0.58), mat("Soil", "#3a2a1a", 0.0, 0.9), 0, 1)
    trunk = mat("PalmTrunk", "#7a5a3a", 0.0, 0.8)
    tube([Vector((0, 0, 0.55)), Vector((0.05, 0.02, 1.4)), Vector((0.08, 0.03, 2.3))], [0.08, 0.07, 0.05], trunk, 8)
    leaf = mat("PalmLeaf", "#2f7a32", 0.0, 0.6)
    for k in range(8):
        a = k * math.pi / 4
        d = Vector((math.cos(a), math.sin(a), 0))
        root = Vector((0.08, 0.03, 2.3))
        tube([root, root + d * 0.5 + Vector((0, 0, 0.25)), root + d * 1.0 + Vector((0, 0, 0.05)), root + d * 1.3 - Vector((0, 0, 0.3))], [0.06, 0.09, 0.07, 0.01], leaf, 4)
    export("planter")


PROPS = {"plastic_chair": p_plastic_chair, "stone_bench": p_stone_bench, "auction_chair": p_auction_chair, "chandelier": p_chandelier, "curtain": p_curtain, "podium": p_podium,
         "police_chowki": p_police_chowki, "column": p_column, "rope_post": p_rope_post, "stage": p_stage, "wall_panel": p_wall_panel,
         "shop_shelf": p_shop_shelf, "shop_counter": p_shop_counter, "shop_fridge": p_shop_fridge, "medicine_shelf": p_medicine_shelf,
         "cafe_table": p_cafe_table, "clothes_rack": p_clothes_rack, "mirror_stand": p_mirror_stand, "ceiling_fan": p_ceiling_fan,
         "mall_store": p_mall_store, "escalator": p_escalator, "fountain": p_fountain, "planter": p_planter}
for name, fn in PROPS.items():
    if ONLY and name not in ONLY:
        continue
    reset()
    try:
        fn()
    except Exception:
        import traceback
        traceback.print_exc()
        print("PROP_FAILED", name)
