"""Builds the Mumbai street fleet (56 fictional vehicle models) as GLB files.

Run:  blender -b -P art_src/vehicles.py -- <project dir> [model ids...]
Writes art/vehicles/<id>.glb and data/vehicle_models.json.

Every design is original and generic (no real brand shapes, badges or names).
Blender +Y = front (Godot -Z), origin on the ground at the body centre.
Objects in each file:
  Body      - all body parts; the material "Paint" is tinted at runtime
  Wheel_0.. - one object per wheel, origin at the axle, axle along X
              (front wheels first, left before right)
Lights use materials named Headlight / Taillight so the game can light them.
"""
import bpy, bmesh, math, sys, os, json
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["."]
ROOT = ARGS[0]
ONLY = set(ARGS[1:])


def lin(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


_M = {}


def mat(name, hexcol, metal=0.0, rough=0.6, emit=0.0, alpha=1.0):
    if name in _M:
        return _M[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*lin(hexcol), 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*lin(hexcol), 1)
        b.inputs["Emission Strength"].default_value = emit
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        m.blend_method = "BLEND"
    _M[name] = m
    return m


def reset():
    _M.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setm(ob, m):
    ob.data.materials.clear()
    ob.data.materials.append(m)
    return ob


def smooth(ob):
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    for md in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)
    ob.select_set(False)


def box(size, loc, m, bevel=0.015, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    if bevel > 0:
        bv = ob.modifiers.new("b", "BEVEL")
        bv.width = min(bevel, min(size) * 0.45)
        bv.segments = 2
        apply_mods(ob)
    return setm(ob, m)


def cyl(r, depth, loc, m, verts=16, rot=(0, 0, 0), r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
    ob = bpy.context.active_object
    bpy.ops.object.transform_apply(rotation=True)
    return setm(smooth(ob), m)


def tube(pts, r, m, nside=6):
    me = bpy.data.meshes.new("tube")
    bm = bmesh.new()
    pts = [Vector(p) for p in pts]
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = d.orthogonal().normalized()
        b = d.cross(a).normalized()
        rings.append([bm.verts.new(p + (a * math.cos(2 * math.pi * k / nside) + b * math.sin(2 * math.pi * k / nside)) * r) for k in range(nside)])
    for i in range(len(rings) - 1):
        for k in range(nside):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % nside], rings[i + 1][(k + 1) % nside], rings[i + 1][k])).smooth = True
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("tube", me)
    bpy.context.collection.objects.link(ob)
    return setm(ob, m)


def loft(stations, m, n=16, cap=True):
    """stations: list of (y, z_bottom, z_top, half_width, squareness p, top_scale).
    Rounded-rectangle (superellipse) rings joined along Y."""
    me = bpy.data.meshes.new("loft")
    bm = bmesh.new()
    rings = []
    for (y, zb, zt, hw, p, ts) in stations:
        ring = []
        mid = (zb + zt) * 0.5
        hh = max((zt - zb) * 0.5, 0.002)
        for k in range(n):
            a = 2 * math.pi * k / n
            c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** (2.0 / p), c) * hw
            z = math.copysign(abs(s) ** (2.0 / p), s) * hh
            if z > 0:
                x *= 1.0 - (1.0 - ts) * (z / hh)
            ring.append(bm.verts.new((x, y, mid + z)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(n):
            f = bm.faces.new((rings[i][k], rings[i][(k + 1) % n], rings[i + 1][(k + 1) % n], rings[i + 1][k]))
            f.smooth = True
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("loft", me)
    bpy.context.collection.objects.link(ob)
    return setm(ob, m)


# ------------------------------------------------------------ shared materials

def mats(paint, roof=None, taxi_plate=False):
    M = {
        "paint": mat("Paint", paint, 0.35, 0.32),
        "roof": mat("Roof", roof, 0.35, 0.32) if roof else mat("Paint", paint, 0.35, 0.32),
        "glass": mat("Glass", "#1a2530", 0.2, 0.08, 0, 0.82),
        "trim": mat("Trim", "#1c1d1f", 0.0, 0.7),
        "chrome": mat("Chrome", "#c9ccd0", 1.0, 0.18),
        "tyre": mat("Tyre", "#141414", 0.0, 0.9),
        "rim": mat("Rim", "#9a9ea4", 0.9, 0.3),
        "head": mat("Headlight", "#fff4d6", 0.0, 0.1, 0.6),
        "tail": mat("Taillight", "#b0140e", 0.0, 0.2, 0.4),
        "amber": mat("Indicator", "#e08a12", 0.0, 0.3, 0.2),
        "plate": mat("Plate", "#f2e04a" if taxi_plate else "#f2f2ee", 0.0, 0.5),
        "inner": mat("Interior", "#2a2622", 0.0, 0.9),
    }
    return M


def wheel(i, x, y, r, w, M, spokes=5, hub="#9a9ea4"):
    t = cyl(r, w, (x, y, r), M["tyre"], verts=20, rot=(0, math.pi / 2, 0))
    rim = cyl(r * 0.62, w + 0.012, (x, y, r), M["rim"], verts=16, rot=(0, math.pi / 2, 0))
    parts = [t, rim]
    side = 1 if x > 0 else -1
    for k in range(spokes):
        a = 2 * math.pi * k / spokes
        sp = box((0.012, r * 0.5, r * 0.09), (x + side * (w * 0.5 + 0.004), y + math.cos(a) * r * 0.27, r + math.sin(a) * r * 0.27), M["trim"], 0, rot=(a, 0, 0))
        parts.append(sp)
    return join(parts, "Wheel_%d" % i, origin=(x, y, r))


KEEP = {"Paint", "Glass", "Headlight", "Taillight"}


def detail_mat():
    """One vertex-coloured material for every small opaque part (trim, chrome,
    tyres, rims, plates, interior, signs...): a car draws in ~5 calls, not ~25."""
    if "Detail" in _M:
        return _M["Detail"]
    m = bpy.data.materials.new("Detail")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    nt.links.new(ca.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.55
    b.inputs["Metallic"].default_value = 0.15
    _M["Detail"] = m
    return m


def to_detail(o):
    if o.type != "MESH" or not o.data.materials:
        return
    m = o.data.materials[0]
    if m is None or m.name == "Detail":
        return
    me = o.data
    if m.name in KEEP:
        # white vertex colour so a kept material is not darkened by the
        # joined mesh's colour attribute
        if "Col" not in me.color_attributes:
            me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        for d in me.color_attributes["Col"].data:
            d.color = (1.0, 1.0, 1.0, 1.0)
        return
    bc = m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value
    if "Col" not in me.color_attributes:
        me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    ca = me.color_attributes["Col"]
    for d in ca.data:
        d.color = (bc[0], bc[1], bc[2], 1.0)
    me.materials.clear()
    me.materials.append(detail_mat())


def join(obs, name, origin=None):
    for o in obs:
        to_detail(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ca = ob.data.color_attributes
    if "Col" in ca:
        ca.active_color = ca["Col"]
        ca.render_color_index = list(ca).index(ca["Col"])
    if origin is not None:
        bpy.context.scene.cursor.location = origin
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.context.scene.cursor.location = (0, 0, 0)
    return ob


# ------------------------------------------------------------ cars

def car(spec, size):
    W, H, L = size
    s = spec
    M = mats(s["paint"], s.get("roof"), s.get("taxi_plate", False))
    parts = []
    ride = s.get("ride", 0.16)
    belt = H * s.get("belt", 0.56)
    hw = W * 0.5
    p = s.get("p", 3.2)
    hood = s.get("hood", 0.3)        # fraction of L from the nose to the windscreen base
    deck = s.get("deck", 0.0)        # fraction of L of flat boot behind the rear glass
    nose_drop = s.get("nose_drop", 0.1)
    y0, y1 = -L * 0.5, L * 0.5
    # lower body: tail, rear axle, middle, front axle, nose
    st = []
    prof = [(-0.5, 0.35, 0.86, 0.9), (-0.47, 0.12, 0.97, 0.98), (-0.38, 0.0, 1.0, 1.0), (0.0, 0.0, 1.0, 1.0),
            (0.36, 0.0, 1.0 - nose_drop * 0.5, 1.0), (0.46, 0.08, 1.0 - nose_drop, 0.97), (0.5, 0.3, 1.0 - nose_drop * 1.6, 0.88)]
    for f, lift, top, wk in prof:
        zt = ride + (belt - ride) * top
        zb = ride + (zt - ride) * lift * 0.6
        st.append((L * f, zb, zt, hw * wk, p, 0.96))
    body = loft(st, M["paint"], n=20)
    parts.append(body)
    # glasshouse
    ya0 = y1 - L * hood                   # windscreen base
    ya1 = ya0 - (H - belt) * s.get("rake", 1.2)   # roof front
    yc0 = y0 + L * deck + s.get("tail_in", 0.08)   # rear glass base
    yc1 = yc0 + (H - belt) * s.get("rear_rake", 0.9 if deck > 0 else 0.25)
    roof_hw = hw * s.get("tumble", 0.82)
    gst = [(yc0, belt - 0.02, belt + 0.02, hw * 0.94, 2.6, 0.9),
           (yc1, belt - 0.02, H - 0.03, hw * 0.92, 2.6, s.get("tumble", 0.82)),
           (ya1, belt - 0.02, H - 0.03, hw * 0.92, 2.6, s.get("tumble", 0.82)),
           (ya0, belt - 0.02, belt + 0.02, hw * 0.94, 2.6, 0.9)]
    parts.append(loft(gst, M["glass"], n=16))
    # roof skin, pillars, sill
    parts.append(box((roof_hw * 2 * 0.98, (ya1 - yc1) * 0.98, 0.05), (0, (ya1 + yc1) * 0.5, H - 0.02), M["roof"], 0.02))
    for sx in (-1, 1):
        for (ya, yb) in ((ya0, ya1), (yc0, yc1)):
            v0 = Vector((sx * hw * 0.9, ya, belt))
            v1 = Vector((sx * roof_hw * 0.97, yb, H - 0.03))
            parts.append(tube([v0, v1], 0.045, M["roof"], 5))
        if s.get("doors", 4) == 4:
            bx = (ya1 + yc1) * 0.5
            parts.append(tube([Vector((sx * hw * 0.92, bx, belt)), Vector((sx * roof_hw * 0.98, bx, H - 0.04))], 0.04, M["trim"], 4))
        # door seams + handles
        door_cuts = [ya0 - 0.05, (ya1 + yc1) * 0.5] + ([yc1 + 0.1] if s.get("doors", 4) == 4 else [])
        for yc in door_cuts:
            parts.append(box((0.01, 0.012, belt - ride - 0.12), (sx * (hw * 0.995), yc, (belt + ride) * 0.5 + 0.04), M["trim"], 0))
            parts.append(box((0.03, 0.12, 0.025), (sx * (hw * 0.995 + 0.01), yc - 0.25, belt - 0.12), M["chrome"], 0.008))
        # mirror
        parts.append(box((0.16, 0.08, 0.1), (sx * (hw + 0.07), ya0 - 0.08, belt + 0.1), M["paint"], 0.02))
        # wheel arches (dark wells around the tyres)
        for wy in (s["wb"] * 0.5, -s["wb"] * 0.5):
            parts.append(cyl(s["wr"] + 0.07, 0.04, (sx * (hw - 0.012), wy, s["wr"]), M["trim"], verts=20, rot=(0, math.pi / 2, 0)))
        # side skirt / sill
        parts.append(box((0.04, L * 0.55, 0.07), (sx * (hw - 0.01), 0, ride + 0.05), M["trim"], 0.01))
        # lights
        parts.append(box((W * 0.22, 0.06, 0.1), (sx * W * 0.3, y1 - 0.03, belt - 0.1 - nose_drop * 0.3), M["head"], 0.02))
        parts.append(box((W * 0.2, 0.05, 0.12), (sx * W * 0.32, y0 + 0.03, belt - 0.12), M["tail"], 0.02))
        parts.append(box((0.08, 0.04, 0.05), (sx * W * 0.43, y1 - 0.05, belt - 0.2 - nose_drop * 0.3), M["amber"], 0.01))
    # grille, bumpers, plates
    parts.append(box((W * 0.38, 0.05, 0.14), (0, y1 - 0.02, belt - 0.2 - nose_drop * 0.3), M["trim"], 0.02))
    for k in range(3):
        parts.append(box((W * 0.36, 0.055, 0.012), (0, y1 - 0.02, belt - 0.25 - nose_drop * 0.3 + k * 0.045), M["chrome"], 0))
    parts.append(box((W * 0.96, 0.14, 0.16), (0, y1 - 0.02, ride + 0.14), M["trim"], 0.04))
    parts.append(box((W * 0.96, 0.14, 0.16), (0, y0 + 0.02, ride + 0.14), M["trim"], 0.04))
    parts.append(box((0.42, 0.02, 0.1), (0, y1 + 0.06, ride + 0.2), M["plate"], 0.005))
    parts.append(box((0.42, 0.02, 0.1), (0, y0 - 0.06, ride + 0.24), M["plate"], 0.005))
    # dark underbody pan between the axles (the shadowed floor you see under a real car)
    parts.append(box((W * 0.9, s["wb"] - s["wr"] * 2.2, ride + 0.03), (0, 0, (ride + 0.03) * 0.5 + 0.03), M["trim"], 0.02))
    # interior hint: seats visible through the glass
    parts.append(box((W * 0.8, (ya1 - yc1) * 0.9, 0.5), (0, (ya1 + yc1) * 0.5 - 0.1, belt - 0.05), M["inner"], 0.05))
    # extras
    for ex in s.get("extras", []):
        parts += extra(ex, W, H, L, M, ya1, yc1, belt, ride)
    body = join(parts, "Body")
    wheels = []
    wx = hw - s.get("ww", 0.19) * 0.5 + 0.01
    i = 0
    for wy in (s["wb"] * 0.5, -s["wb"] * 0.5):
        for sx in (-1, 1):
            wheels.append(wheel(i, sx * wx, wy, s["wr"], s.get("ww", 0.19), M, s.get("spokes", 5)))
            i += 1
    return body, wheels


def extra(kind, W, H, L, M, ya1, yc1, belt, ride):
    out = []
    mid = (ya1 + yc1) * 0.5
    if kind == "taxi_sign":
        out.append(box((0.5, 0.22, 0.18), (0, mid, H + 0.09), mat("TaxiSign", "#f2c81a", 0, 0.4, 0.3), 0.03))
    elif kind == "roof_rails":
        for sx in (-1, 1):
            out.append(box((0.04, (ya1 - yc1) * 0.9, 0.04), (sx * W * 0.36, mid, H + 0.04), M["chrome"], 0.01))
    elif kind == "carrier":
        out.append(box((W * 0.7, (ya1 - yc1) * 0.8, 0.05), (0, mid, H + 0.1), M["trim"], 0.01))
        for k in range(4):
            out.append(box((W * 0.7, 0.03, 0.03), (0, mid - (ya1 - yc1) * 0.35 + k * (ya1 - yc1) * 0.23, H + 0.16), M["trim"], 0))
    elif kind == "lightbar":
        out.append(box((0.9, 0.25, 0.12), (0, mid + 0.2, H + 0.06), M["trim"], 0.02))
        out.append(box((0.4, 0.24, 0.1), (-0.22, mid + 0.2, H + 0.13), mat("BarRed", "#d01515", 0, 0.2, 1.0), 0.02))
        out.append(box((0.4, 0.24, 0.1), (0.22, mid + 0.2, H + 0.13), mat("BarBlue", "#1535d0", 0, 0.2, 1.0), 0.02))
    elif kind == "police_stripe":
        for sx in (-1, 1):
            out.append(box((0.01, L * 0.8, 0.12), (sx * (W * 0.5 + 0.004), 0, (belt + ride) * 0.5 + 0.05), mat("PoliceBlue", "#1f3f8f", 0.2, 0.4), 0))
    elif kind == "spare":
        out.append(cyl(0.33, 0.2, (0, -L * 0.5 - 0.1, belt - 0.1), M["tyre"], verts=16, rot=(math.pi / 2, 0, 0)))
    elif kind == "bullbar":
        out.append(tube([Vector((-W * 0.35, L * 0.5 + 0.08, ride + 0.1)), Vector((-W * 0.35, L * 0.5 + 0.12, belt - 0.05)), Vector((W * 0.35, L * 0.5 + 0.12, belt - 0.05)), Vector((W * 0.35, L * 0.5 + 0.08, ride + 0.1))], 0.03, M["chrome"]))
    elif kind == "spoiler":
        out.append(box((W * 0.8, 0.18, 0.04), (0, -L * 0.5 + 0.12, belt + 0.12), M["paint"], 0.01))
    elif kind == "ambulance":
        red = mat("AmbRed", "#d01515", 0, 0.4)
        for sx in (-1, 1):
            out.append(box((0.01, L * 0.7, 0.18), (sx * (W * 0.5 + 0.004), -0.2, belt - 0.05), red, 0))
            out.append(box((0.012, 0.4, 0.12), (sx * (W * 0.5 + 0.006), -0.6, H * 0.8), red, 0))
            out.append(box((0.012, 0.12, 0.4), (sx * (W * 0.5 + 0.006), -0.6, H * 0.8), red, 0))
        out.append(box((0.9, 0.25, 0.12), (0, ya1 - 0.2, H + 0.06), mat("BarBlue", "#1535d0", 0, 0.2, 1.0), 0.02))
    return out


# ------------------------------------------------------------ vans, pickups, trucks, buses

def boxy(spec, size):
    """One-box vans, buses, and cab+load trucks/pickups."""
    W, H, L = size
    s = spec
    M = mats(s["paint"], s.get("roof"), s.get("taxi_plate", False))
    parts = []
    ride = s.get("ride", 0.3)
    hw = W * 0.5
    kind = s["kind"]
    y0, y1 = -L * 0.5, L * 0.5
    if kind in ("van", "bus", "coach", "decker"):
        nose = s.get("nose", 0.0)
        st = [(y0, ride, H, hw, 6.0, 0.97), (y0 + 0.15, ride, H, hw, 6.0, 0.97),
              (y1 - nose - 0.25, ride, H, hw, 6.0, 0.97), (y1 - nose, ride, H - 0.08, hw * 0.98, 5.0, 0.95)]
        if nose > 0:
            st.append((y1 - 0.05, ride, H * 0.55, hw * 0.96, 4.0, 0.9))
            st.append((y1, ride + 0.05, H * 0.5, hw * 0.9, 4.0, 0.9))
        parts.append(loft(st, M["paint"], n=20))
        if s.get("roof"):
            parts.append(box((W * 0.98, L * 0.96, 0.1), (0, 0, H - 0.03), M["roof"], 0.04))
        # windows
        decks = 2 if kind == "decker" else 1
        for d in range(decks):
            wz0 = (H * 0.5 if decks == 1 else (H * 0.28 if d == 0 else H * 0.68))
            wh = (H * 0.32 if decks == 1 else H * 0.2)
            if kind == "van":
                wz0, wh = H * 0.55, H * 0.28
            for sx in (-1, 1):
                parts.append(box((0.03, L * 0.82 - nose, wh), (sx * (hw + 0.003), -nose * 0.5 - 0.15, wz0 + wh * 0.5), M["glass"], 0.01))
                n_win = max(2, int((L - nose) / 1.4))
                for k in range(n_win + 1):
                    yy = y0 + 0.3 + k * (L * 0.82 - nose) / n_win
                    parts.append(box((0.04, 0.08, wh + 0.02), (sx * (hw + 0.006), yy, wz0 + wh * 0.5), M["paint"], 0))
        # windscreen, destination board, doors
        parts.append(box((W * 0.9, 0.04, H * 0.38 if decks == 1 else H * 0.3), (0, y1 - nose + 0.01, H * (0.62 if decks == 1 else 0.38)), M["glass"], 0.01))
        if kind in ("bus", "decker", "coach"):
            parts.append(box((W * 0.7, 0.05, 0.25), (0, y1 + 0.01, H - 0.25), mat("DestBoard", "#ffb020", 0, 0.3, 1.2), 0.01))
            parts.append(box((W * 0.9, 0.05, H * 0.3), (0, y0 - 0.01, H * 0.62), M["glass"], 0.01))
            for dy in (y1 - 1.3, -0.3):
                parts.append(box((0.04, 1.0, H * 0.75), (hw + 0.004, dy, ride + H * 0.375), mat("Door", "#2a2c30", 0.3, 0.4), 0.01))
            # bands
            parts.append(box((W + 0.01, L * 0.99, 0.12), (0, 0, H * 0.42), mat("Band", s.get("band", "#f2f2f2"), 0.1, 0.4), 0))
        else:
            parts.append(box((0.03, 0.04, H * 0.5), (hw + 0.004, y1 - nose - 0.8, ride + H * 0.32), M["trim"], 0))
            parts.append(box((0.03, 0.04, H * 0.5), (hw + 0.004, 0.0, ride + H * 0.32), M["trim"], 0))
        load_y = y0
    else:
        # cab + load: pickup, tempo, truck, tanker, tipper, container
        cab_l = s.get("cab_l", 1.7)
        cab_h = s.get("cab_h", H * 0.82)
        cy0 = y1 - cab_l
        st = [(cy0, ride, cab_h, hw * 0.98, 5.0, 0.94), (y1 - 0.35, ride, cab_h, hw * 0.98, 5.0, 0.9), (y1, ride + 0.05, cab_h * 0.62, hw * 0.95, 4.0, 0.92)]
        parts.append(loft(st, M["paint"], n=20))
        parts.append(box((W * 0.86, 0.04, cab_h * 0.34), (0, y1 - 0.33, cab_h * 0.78), M["glass"], 0.01))
        for sx in (-1, 1):
            parts.append(box((0.03, cab_l * 0.4, cab_h * 0.28), (sx * (hw * 0.98 + 0.003), y1 - cab_l * 0.55, cab_h * 0.72), M["glass"], 0.01))
            parts.append(box((0.18, 0.06, 0.26), (sx * (hw + 0.12), y1 - 0.4, cab_h * 0.7), M["trim"], 0.02))
        parts.append(box((W * 0.6, 0.06, 0.28), (0, y1 + 0.01, ride + 0.45), M["trim"], 0.02))
        # load
        ly0, ly1 = y0 + 0.05, cy0 - 0.08
        load = s.get("load", "bed")
        chassis = mat("Chassis", "#222222", 0.2, 0.8)
        parts.append(box((W * 0.7, L - 0.2, 0.22), (0, (y0 + y1) * 0.5, ride + 0.05), chassis, 0.01))
        if load == "bed":
            parts.append(box((W, ly1 - ly0, 0.12), (0, (ly0 + ly1) * 0.5, ride + 0.32), M["paint"], 0.01))
            for sx in (-1, 1):
                parts.append(box((0.06, ly1 - ly0, s.get("side_h", 0.45)), (sx * (hw - 0.03), (ly0 + ly1) * 0.5, ride + 0.38 + s.get("side_h", 0.45) * 0.5), M["paint"], 0.01))
            parts.append(box((W, 0.06, s.get("side_h", 0.45)), (0, ly0, ride + 0.38 + s.get("side_h", 0.45) * 0.5), M["paint"], 0.01))
            if s.get("tarp"):
                parts.append(loft([(ly0, ride + 0.4, H, hw, 3.0, 0.85), (ly1, ride + 0.4, H, hw, 3.0, 0.85)], mat("Tarp", s["tarp"], 0, 0.85), n=14))
        elif load == "body":
            parts.append(box((W, ly1 - ly0, H - ride - 0.4), (0, (ly0 + ly1) * 0.5, ride + 0.3 + (H - ride - 0.4) * 0.5), mat("Load", s.get("load_col", "#c9a46a"), 0.1, 0.7), 0.03))
            # painted truck-art bands
            for k, c in enumerate(s.get("art", [])):
                for sx in (-1, 1):
                    parts.append(box((0.012, ly1 - ly0 - 0.1, 0.12), (sx * (hw + 0.006), (ly0 + ly1) * 0.5, ride + 0.6 + k * 0.32), mat("Art%d" % k, c, 0, 0.5, 0.05), 0))
        elif load == "tank":
            parts.append(cyl(W * 0.47, ly1 - ly0, (0, (ly0 + ly1) * 0.5, ride + 0.35 + W * 0.47), mat("Tank", s.get("load_col", "#d8d8d8"), 0.7, 0.25), verts=20, rot=(math.pi / 2, 0, 0)))
        elif load == "tipper":
            parts.append(loft([(ly0, ride + 0.35, H * 0.8, hw, 6.0, 1.05), (ly1, ride + 0.35, H * 0.85, hw, 6.0, 1.05)], mat("Tipper", s.get("load_col", "#7a6a5a"), 0.4, 0.6), n=16))
        elif load == "container":
            ct = mat("Container", s.get("load_col", "#2f6a9a"), 0.3, 0.6)
            parts.append(box((W, ly1 - ly0, H - ride - 0.4), (0, (ly0 + ly1) * 0.5, ride + 0.3 + (H - ride - 0.4) * 0.5), ct, 0.02))
            for k in range(int((ly1 - ly0) / 0.25)):
                for sx in (-1, 1):
                    parts.append(box((0.02, 0.05, H - ride - 0.5), (sx * (hw + 0.01), ly0 + 0.15 + k * 0.25, ride + 0.3 + (H - ride - 0.4) * 0.5), ct, 0))
        load_y = ly0
    # lights and plates (shared)
    for sx in (-1, 1):
        parts.append(box((0.22, 0.05, 0.14), (sx * W * 0.38, y1 + 0.02, ride + 0.55), M["head"], 0.02))
        parts.append(box((0.18, 0.05, 0.14), (sx * W * 0.4, y0 - 0.02, ride + 0.5), M["tail"], 0.02))
        parts.append(box((0.32, 0.03, 0.03), (sx * (hw - 0.2), y0 - 0.03, ride + 0.1), M["amber"], 0))
    parts.append(box((W * 0.96, 0.16, 0.2), (0, y1 + 0.03, ride + 0.18), M["trim"], 0.03))
    parts.append(box((0.42, 0.02, 0.12), (0, y1 + 0.12, ride + 0.25), M["plate"], 0.005))
    parts.append(box((0.42, 0.02, 0.12), (0, y0 - 0.04, ride + 0.3), M["plate"], 0.005))
    for ex in s.get("extras", []):
        parts += extra(ex, W, H, L, M, y1 - 1.0, y0 + 1.0, H * 0.5, ride)
    body = join(parts, "Body")
    wheels = []
    wr = s["wr"]
    ww = s.get("ww", 0.25)
    i = 0
    axles = s.get("axles", [L * 0.5 - 0.9 - wr * 0.5, -(L * 0.5 - 0.9 - wr * 0.5)])
    for wy in axles:
        for sx in (-1, 1):
            wheels.append(wheel(i, sx * (hw - ww * 0.5 - 0.02), wy, wr, ww, M, 6))
            i += 1
    return body, wheels


# ------------------------------------------------------------ autos and two-wheelers

def auto(spec, size):
    W, H, L = size
    s = spec
    M = mats(s["paint"], s.get("roof", "#1d1d1d"))
    parts = []
    hw = W * 0.5
    lower = mat("Lower", s.get("lower", s["paint"]), 0.3, 0.35)
    # tub: narrow nose, wide passenger box
    # open sides like a real auto: a closed back panel, low sills where the
    # passengers and the driver sit, and the raised front fairing
    st = [(-L * 0.5, 0.3, 0.95, hw * 0.98, 4.5, 0.98), (-L * 0.4, 0.3, 0.95, hw, 4.5, 0.98),
          (-L * 0.36, 0.3, 0.6, hw, 4.5, 0.98), (L * 0.02, 0.3, 0.6, hw * 0.92, 4.5, 0.98),
          (L * 0.22, 0.3, 0.62, hw * 0.66, 4.0, 0.95), (L * 0.34, 0.28, 0.86, hw * 0.45, 3.0, 0.9), (L * 0.5, 0.35, 0.7, hw * 0.22, 2.5, 0.9)]
    parts.append(loft(st, lower, n=18))
    # canopy (rounded soft top) on 4 posts
    # thin rounded hood over open sides; the back drops down behind the passengers
    ct = H - 0.24
    can = [(-L * 0.5, 0.92, H - 0.06, hw * 0.98, 2.6, 0.9), (-L * 0.44, 0.92, H, hw * 0.98, 2.6, 0.9),
           (-L * 0.4, ct, H, hw, 2.6, 0.9), (L * 0.22, ct, H - 0.02, hw * 0.9, 2.6, 0.9), (L * 0.3, ct + 0.04, H - 0.08, hw * 0.78, 2.4, 0.9)]
    parts.append(loft(can, M["roof"], n=16))
    for sx in (-1, 1):
        for y in (-L * 0.45, L * 0.2):
            parts.append(tube([Vector((sx * hw * 0.92, y, 0.58)), Vector((sx * hw * 0.92, y, ct + 0.02))], 0.025, M["chrome"]))
    # windscreen, handlebar, headlight, seat
    parts.append(box((W * 0.66, 0.03, 0.42), (0, L * 0.28, 1.25), M["glass"], 0.01, rot=(0.25, 0, 0)))
    parts.append(tube([Vector((-0.3, L * 0.25, 1.02)), Vector((0, L * 0.3, 1.0)), Vector((0.3, L * 0.25, 1.02))], 0.02, M["chrome"]))
    parts.append(cyl(0.09, 0.08, (0, L * 0.5 + 0.02, 0.62), M["head"], verts=12, rot=(math.pi / 2, 0, 0)))
    parts.append(box((W * 0.85, 0.5, 0.18), (0, -L * 0.3, 0.75), mat("Seat", "#3a2a1e", 0, 0.8), 0.05))
    parts.append(box((W * 0.85, 0.12, 0.45), (0, -L * 0.48, 1.0), mat("Seat", "#3a2a1e", 0, 0.8), 0.05))
    for sx in (-1, 1):
        parts.append(box((0.12, 0.04, 0.1), (sx * hw * 0.8, -L * 0.5 - 0.01, 0.55), M["tail"], 0.01))
    parts.append(box((0.4, 0.02, 0.1), (0, -L * 0.5 - 0.02, 0.4), M["plate"], 0.005))
    if s.get("meter", True):
        parts.append(box((0.14, 0.1, 0.18), (0.28, L * 0.24, 1.1), mat("Meter", "#c0201a", 0, 0.5), 0.01))
    body = join(parts, "Body")
    wheels = [wheel(0, 0, L * 0.38, 0.24, 0.12, M, 4),
              wheel(1, -hw + 0.08, -L * 0.3, 0.24, 0.13, M, 4),
              wheel(2, hw - 0.08, -L * 0.3, 0.24, 0.13, M, 4)]
    return body, wheels


def two_wheeler(spec, size):
    W, H, L = size
    s = spec
    M = mats(s["paint"])
    parts = []
    kind = s["kind"]
    wr = s.get("wr", 0.3)
    fy, ry = L * 0.5 - wr - 0.02, -(L * 0.5 - wr - 0.02)
    frame = mat("Frame", s.get("frame", "#2a2a2a"), 0.6, 0.4)
    seat = mat("Seat", "#151515", 0, 0.8)
    if kind == "bicycle":
        hub_f, hub_r = Vector((0, fy, wr)), Vector((0, ry, wr))
        bb = Vector((0, -0.05, 0.32))
        st_top = Vector((0, -0.25, 0.88))
        hd = Vector((0, fy - 0.22, 0.95))
        for a, b in ((hub_r, bb), (bb, st_top), (st_top, hd), (bb, hd), (hub_r, st_top)):
            parts.append(tube([a, b], 0.022, M["paint"]))
        parts.append(tube([hd, hub_f], 0.02, M["chrome"]))
        parts.append(box((0.14, 0.26, 0.06), st_top + Vector((0, 0, 0.08)), seat, 0.03))
        parts.append(tube([hd + Vector((-0.3, -0.08, 0.12)), hd + Vector((0, 0, 0.12)), hd + Vector((0.3, -0.08, 0.12))], 0.014, M["chrome"]))
        if s.get("carrier"):
            parts.append(box((0.32, 0.42, 0.03), (0, ry + 0.05, wr + 0.42), M["trim"], 0.01))
            parts.append(box((0.36, 0.3, 0.25), (0, fy - 0.02, 0.85), mat("Basket", "#6a5032", 0, 0.9), 0.02))
    elif kind == "scooter":
        body = [(ry - 0.05, 0.3, 0.72, 0.17, 3.0, 0.8), (ry + 0.3, 0.28, 0.82, 0.19, 3.0, 0.8), (-0.05, 0.26, 0.52, 0.16, 3.0, 0.9),
                (fy - 0.4, 0.26, 0.5, 0.15, 3.0, 0.9), (fy - 0.25, 0.3, 1.05, 0.2, 3.0, 0.85), (fy - 0.12, 0.45, 1.0, 0.18, 3.0, 0.8)]
        parts.append(loft(body, M["paint"], n=14))
        parts.append(box((0.26, 0.62, 0.1), (0, ry + 0.38, 0.88), seat, 0.04))
        parts.append(tube([Vector((-0.32, fy - 0.15, 1.08)), Vector((0, fy - 0.1, 1.1)), Vector((0.32, fy - 0.15, 1.08))], 0.02, M["chrome"]))
        parts.append(cyl(0.08, 0.06, (0, fy - 0.02, 1.02), M["head"], verts=12, rot=(math.pi / 2, 0, 0)))
        parts.append(tube([Vector((0, fy - 0.12, 1.0)), Vector((0, fy, wr))], 0.025, M["chrome"]))
        parts.append(box((0.1, 0.04, 0.06), (0, ry - 0.08, 0.66), M["tail"], 0.01))
        parts.append(cyl(wr + 0.04, 0.14, (0, fy, wr + 0.02), M["paint"], verts=14, rot=(0, math.pi / 2, 0)))
    else:
        # motorcycle: tank, seat, engine block, exhaust, forks
        variant = s.get("style", "commuter")
        parts.append(loft([(-0.15, 0.78, 0.98, 0.15, 2.6, 0.8), (0.15, 0.78, 1.02, 0.17, 2.6, 0.8), (0.42, 0.8, 0.98 if variant != "sport" else 1.05, 0.13, 2.6, 0.8)], M["paint"], n=14))
        parts.append(box((0.24, 0.62, 0.09), (0, -0.48, 0.86), seat, 0.04))
        parts.append(box((0.22, 0.42, 0.32), (0, 0.02, 0.48), mat("Engine", "#4a4c50", 0.7, 0.4), 0.04))
        parts.append(tube([Vector((0.16, 0.1, 0.36)), Vector((0.18, -0.4, 0.42)), Vector((0.2, ry - 0.1, 0.5))], 0.04, M["chrome"]))
        parts.append(tube([Vector((0, 0.45, 0.98)), Vector((0, ry, wr)), ], 0.03, frame))
        parts.append(tube([Vector((0, 0.5, 1.05)), Vector((0, fy, wr))], 0.028, M["chrome"]))
        bar_y = 0.48 if variant != "cruiser" else 0.42
        bar = [Vector((-0.36, bar_y - 0.05, 1.12)), Vector((0, bar_y, 1.1)), Vector((0.36, bar_y - 0.05, 1.12))]
        if variant == "sport":
            bar = [Vector((-0.3, bar_y + 0.05, 0.98)), Vector((0, bar_y + 0.08, 1.0)), Vector((0.3, bar_y + 0.05, 0.98))]
            parts.append(loft([(0.45, 0.7, 1.12, 0.16, 2.5, 0.7), (0.75, 0.72, 0.98, 0.12, 2.5, 0.7)], M["paint"], n=12))
            parts.append(box((0.3, 0.05, 0.22), (0, 0.72, 1.12), M["glass"], 0.01, rot=(0.6, 0, 0)))
        parts.append(tube(bar, 0.016, M["chrome"]))
        parts.append(cyl(0.085, 0.08, (0, 0.6, 1.0), M["head"], verts=12, rot=(math.pi / 2, 0, 0)))
        parts.append(box((0.12, 0.04, 0.06), (0, ry - 0.12, 0.85), M["tail"], 0.01))
        parts.append(box((0.22, 0.02, 0.1), (0, ry - 0.16, 0.7), M["plate"], 0.005))
        for yy in (fy, ry):
            parts.append(box((0.18, wr * 1.2, 0.04), (0, yy, wr * 2 + 0.06), M["paint"], 0.01))
        if s.get("box"):
            parts.append(box((0.46, 0.42, 0.42), (0, ry + 0.05, 1.1), mat("DeliveryBox", s["box"], 0.1, 0.5), 0.03))
    body = join(parts, "Body")
    spokes = 12 if kind == "bicycle" else 5
    wheels = [wheel(0, 0, fy, wr, 0.05 if kind == "bicycle" else 0.1, M, spokes), wheel(1, 0, ry, wr, 0.05 if kind == "bicycle" else 0.12, M, spokes)]
    return body, wheels


# ------------------------------------------------------------ fleet

FLEET = [
    # id, class, name, builder, size override (or None), spec
    ("hatch_tallboy", "hatchback", "Tallboy", car, None, dict(paint="#e8e8e8", wb=2.4, wr=0.3, belt=0.52, hood=0.2, rake=0.9, p=4.5, tumble=0.9)),
    ("hatch_city", "hatchback", "City Hatch", car, None, dict(paint="#8a1c1c", wb=2.45, wr=0.3, hood=0.27, rake=1.3, p=3.2)),
    ("hatch_sport", "hatchback", "Sport Hatch", car, None, dict(paint="#d68a1a", wb=2.45, wr=0.32, belt=0.58, hood=0.3, rake=1.6, p=3.0, extras=["spoiler"], ride=0.13)),
    ("hatch_micro", "hatchback", "Micro", car, [1.5, 1.45, 3.3], dict(paint="#c0c0c0", wb=2.2, wr=0.27, hood=0.2, rake=1.0, p=3.5, doors=4)),
    ("hatch_premium", "hatchback", "Premium Hatch", car, [1.73, 1.5, 3.95], dict(paint="#1e3c78", wb=2.55, wr=0.32, hood=0.3, rake=1.5, p=3.0, spokes=10)),
    ("hatch_classic", "hatchback", "Old Eight", car, [1.45, 1.47, 3.35], dict(paint="#e3e0d2", wb=2.15, wr=0.26, hood=0.24, rake=0.8, p=6.0, tumble=0.92, spokes=4)),
    ("hatch_cross", "hatchback", "Cross Hatch", car, [1.7, 1.6, 3.8], dict(paint="#2b2b2b", wb=2.45, wr=0.33, hood=0.27, rake=1.2, p=3.4, ride=0.22, extras=["roof_rails"])),
    ("hatch_ev", "hatchback", "e-Hatch", car, None, dict(paint="#2a8a8a", wb=2.5, wr=0.31, hood=0.25, rake=1.4, p=2.8, spokes=8)),
    ("sedan_compact", "sedan", "Compact Saloon", car, [1.7, 1.5, 4.0], dict(paint="#f0f0f0", wb=2.45, wr=0.3, hood=0.27, deck=0.16, rake=1.4, p=3.2)),
    ("sedan_mid", "sedan", "Midsize", car, None, dict(paint="#3a3a3a", wb=2.65, wr=0.32, hood=0.28, deck=0.18, rake=1.5, p=3.0)),
    ("sedan_lux", "sedan", "Executive", car, [1.85, 1.48, 4.9], dict(paint="#14365c", wb=2.95, wr=0.34, hood=0.3, deck=0.19, rake=1.7, p=2.8, spokes=10)),
    ("sedan_classic", "sedan", "Classic Ambassadress", car, [1.7, 1.6, 4.35], dict(paint="#f2efe6", wb=2.5, wr=0.33, hood=0.3, deck=0.2, rake=0.9, p=2.4, belt=0.55, nose_drop=0.2, tumble=0.86, spokes=4)),
    ("sedan_fast", "sedan", "Fastback", car, None, dict(paint="#6b0f1a", wb=2.7, wr=0.33, hood=0.3, deck=0.05, rake=1.7, rear_rake=2.0, p=2.8, ride=0.13)),
    ("sedan_long", "sedan", "Long Saloon", car, [1.8, 1.5, 4.7], dict(paint="#7a7a7a", wb=2.85, wr=0.33, hood=0.28, deck=0.2, rake=1.5, p=3.0)),
    ("sedan_gov", "sedan", "Sarkari White", car, [1.75, 1.55, 4.45], dict(paint="#fafafa", wb=2.6, wr=0.32, hood=0.28, deck=0.18, rake=1.2, p=3.4, extras=["lightbar"])),
    ("taxi_kaalipeeli", "taxi", "Kaali-Peeli Classic", car, None, dict(paint="#1b1b1b", roof="#f2c81a", wb=2.35, wr=0.3, hood=0.27, deck=0.17, rake=0.9, p=2.5, nose_drop=0.18, tumble=0.86, taxi_plate=True, extras=["taxi_sign", "carrier"], spokes=4)),
    ("taxi_hatch", "taxi", "Kaali-Peeli Hatch", car, None, dict(paint="#1b1b1b", roof="#f2c81a", wb=2.4, wr=0.3, hood=0.2, rake=0.9, p=4.5, tumble=0.9, taxi_plate=True, extras=["taxi_sign"])),
    ("taxi_app", "taxi", "App Cab", car, [1.7, 1.5, 4.0], dict(paint="#f4f4f4", wb=2.45, wr=0.3, hood=0.27, deck=0.16, rake=1.4, p=3.2, taxi_plate=True)),
    ("taxi_cool", "taxi", "Cool Cab", car, [1.75, 1.75, 4.3], dict(paint="#2f6fb0", wb=2.7, wr=0.33, hood=0.24, rake=1.2, p=4.0, taxi_plate=True, extras=["taxi_sign"])),
    ("suv_compact", "suv", "Compact SUV", car, [1.8, 1.65, 4.0], dict(paint="#e6e6e6", wb=2.5, wr=0.35, hood=0.26, rake=1.2, p=4.0, ride=0.24, extras=["roof_rails"])),
    ("suv_mid", "suv", "Midsize SUV", car, None, dict(paint="#5a1010", wb=2.7, wr=0.37, hood=0.27, rake=1.2, p=4.2, ride=0.26, extras=["roof_rails"])),
    ("suv_large", "suv", "Big Boss SUV", car, [1.95, 1.9, 4.85], dict(paint="#1a1a1a", wb=2.85, wr=0.39, hood=0.27, rake=1.0, p=5.0, ride=0.28, tumble=0.9, spokes=6)),
    ("suv_offroad", "suv", "Thar-ish Offroader", car, [1.82, 1.92, 3.95], dict(paint="#2d3a2a", wb=2.45, wr=0.4, hood=0.3, rake=0.4, p=6.0, ride=0.3, tumble=0.96, doors=2, extras=["spare", "bullbar"], spokes=6)),
    ("suv_muv", "suv", "Family MUV", car, [1.8, 1.8, 4.55], dict(paint="#c8c8c8", wb=2.75, wr=0.34, hood=0.2, rake=1.1, p=4.5, ride=0.22, tumble=0.9)),
    ("suv_lux", "suv", "Luxury SUV", car, [1.95, 1.75, 4.9], dict(paint="#2a2a30", wb=2.95, wr=0.4, hood=0.28, rake=1.4, p=3.4, ride=0.24, spokes=10, extras=["roof_rails"])),
    ("suv_coupe", "suv", "Coupe SUV", car, None, dict(paint="#4a4f58", wb=2.75, wr=0.38, hood=0.28, rake=1.5, rear_rake=1.6, p=3.2, ride=0.24)),
    ("police_suv", "police", "Police SUV", car, None, dict(paint="#f2f2f2", wb=2.65, wr=0.37, hood=0.26, rake=1.1, p=4.5, ride=0.25, extras=["lightbar", "police_stripe"])),
    ("police_sedan", "police", "Police Saloon", car, [1.75, 1.55, 4.4], dict(paint="#f2f2f2", wb=2.6, wr=0.32, hood=0.28, deck=0.18, rake=1.4, p=3.0, extras=["lightbar", "police_stripe"])),
    ("police_jeep", "police", "Police Jeep", car, [1.8, 1.9, 4.0], dict(paint="#e8e8e8", wb=2.45, wr=0.38, hood=0.3, rake=0.4, p=6.0, ride=0.3, tumble=0.96, extras=["lightbar", "police_stripe", "bullbar"], spokes=6)),
    ("van_omni", "van", "Omni Box", boxy, [1.5, 1.85, 3.6], dict(kind="van", paint="#e8e8e8", wr=0.28, ride=0.22, axles=[1.15, -1.0])),
    ("van_delivery", "van", "Delivery Van", boxy, None, dict(kind="van", paint="#c8b46a", wr=0.32, ride=0.26, nose=0.55, axles=[1.2, -1.2])),
    ("van_school", "van", "School Van", boxy, None, dict(kind="van", paint="#f2c81a", wr=0.32, ride=0.26, nose=0.5, axles=[1.2, -1.2])),
    ("van_ambulance", "van", "Ambulance", boxy, [1.75, 2.2, 4.6], dict(kind="van", paint="#f4f4f4", wr=0.34, ride=0.28, nose=0.7, axles=[1.45, -1.45], extras=["ambulance"])),
    ("pickup_mini", "pickup", "Chhota Loader", boxy, [1.5, 1.85, 3.8], dict(kind="pickup", paint="#d0d0d0", wr=0.3, ride=0.25, cab_l=1.4, cab_h=1.8, axles=[1.3, -1.1], load="bed")),
    ("pickup_mid", "pickup", "Workhorse Pickup", boxy, None, dict(kind="pickup", paint="#2a6ab0", wr=0.36, ride=0.3, cab_l=1.7, cab_h=1.85, axles=[1.4, -1.35], load="bed", side_h=0.5)),
    ("pickup_tempo", "pickup", "Tempo Six", boxy, [1.8, 2.3, 4.6], dict(kind="pickup", paint="#2f7d4a", wr=0.36, ride=0.3, cab_l=1.6, cab_h=1.95, axles=[1.6, -1.4], load="bed", tarp="#3a5aa0")),
    ("truck_art", "truck", "Horn OK Truck", boxy, None, dict(kind="truck", paint="#e07b1a", wr=0.5, ride=0.45, cab_l=2.0, cab_h=2.6, axles=[2.6, -1.9, -2.9], load="body", load_col="#c9a46a", art=["#d81b60", "#1e88e5", "#43a047", "#fdd835"])),
    ("truck_tanker", "truck", "Tanker", boxy, None, dict(kind="truck", paint="#b52a2a", wr=0.5, ride=0.45, cab_l=2.0, cab_h=2.6, axles=[2.6, -1.9, -2.9], load="tank", load_col="#d8d8d8")),
    ("truck_tipper", "truck", "Tipper", boxy, None, dict(kind="truck", paint="#f2c81a", wr=0.52, ride=0.48, cab_l=2.0, cab_h=2.6, axles=[2.6, -1.9, -2.9], load="tipper", load_col="#6a6a6a")),
    ("truck_container", "truck", "Container Hauler", boxy, [2.5, 3.6, 9.0], dict(kind="truck", paint="#2f7d4a", wr=0.5, ride=0.45, cab_l=2.2, cab_h=2.7, axles=[3.4, -2.4, -3.6], load="container", load_col="#b03a2e")),
    ("bus_city", "bus", "City Red Bus", boxy, None, dict(kind="bus", paint="#c0262d", roof="#e8e8e8", band="#f2f2f2", wr=0.5, ride=0.3, axles=[3.6, -2.6])),
    ("bus_decker", "bus", "Double Decker", boxy, [2.5, 4.4, 10.5], dict(kind="decker", paint="#c0262d", roof="#e8e8e8", band="#f2f2f2", wr=0.5, ride=0.3, axles=[3.4, -2.5])),
    ("bus_school", "bus", "School Bus", boxy, [2.4, 3.0, 9.5], dict(kind="bus", paint="#f2b81a", band="#1a1a1a", wr=0.48, ride=0.3, nose=0.9, axles=[2.9, -2.4])),
    ("bus_coach", "bus", "Sleeper Coach", boxy, [2.55, 3.5, 12.0], dict(kind="coach", paint="#f4f4f4", band="#6a2a8a", wr=0.5, ride=0.35, axles=[4.2, -2.6, -3.8])),
    ("auto_classic", "auto", "Auto Rickshaw", auto, None, dict(paint="#1d1d1d", roof="#e8c21b", lower="#1d1d1d")),
    ("auto_cng", "auto", "CNG Auto", auto, None, dict(paint="#2e8b3a", roof="#e8c21b", lower="#2e8b3a")),
    ("auto_erick", "auto", "e-Rickshaw", auto, [1.3, 1.85, 2.8], dict(paint="#2f6fb0", roof="#2f6fb0", lower="#f2f2f2", meter=False)),
    ("scooter_classic", "scooter", "Classic Scooter", two_wheeler, None, dict(kind="scooter", paint="#c23b3b", wr=0.24)),
    ("scooter_modern", "scooter", "City Scooter", two_wheeler, None, dict(kind="scooter", paint="#e0e0e0", wr=0.25)),
    ("scooter_e", "scooter", "e-Scoot", two_wheeler, None, dict(kind="scooter", paint="#2a8a8a", wr=0.24)),
    ("bike_commuter", "bike", "Commuter 100", two_wheeler, None, dict(kind="bike", paint="#1f1f1f", style="commuter", wr=0.3)),
    ("bike_cruiser", "bike", "Thunder Cruiser", two_wheeler, [0.8, 1.2, 2.2], dict(kind="bike", paint="#3a2a1a", style="cruiser", wr=0.33)),
    ("bike_sport", "bike", "Sport 200", two_wheeler, None, dict(kind="bike", paint="#a01818", style="sport", wr=0.3)),
    ("bike_delivery", "bike", "Delivery Bike", two_wheeler, None, dict(kind="bike", paint="#1b3f8a", style="commuter", wr=0.3, box="#e8631a")),
    ("cycle_roadster", "bicycle", "Roadster Cycle", two_wheeler, None, dict(kind="bicycle", paint="#1f1f1f", wr=0.34)),
    ("cycle_dabba", "bicycle", "Dabba Cycle", two_wheeler, None, dict(kind="bicycle", paint="#2d4a7a", wr=0.34, carrier=True)),
]


def class_sizes():
    d = json.load(open(os.path.join(ROOT, "data", "vehicles.json")))
    return {k: v["size"] for k, v in d["classes"].items()}


def seat_info(builder, spec, size):
    """Driver seat (Godot vehicle space: x right, -z forward, y = rider origin)
    and the inside roof height, matched to the model so drivers sit behind
    the windscreen with their head under the roof."""
    W, H, L = size
    # seated riders reach about 0.58 m to each side (elbows, knees): keep them inside the doors
    sx = lambda k: round(max(0.1, min(W * k, W * 0.5 - 0.6)), 3)
    if builder is car:
        ya0 = L * 0.5 - L * spec.get("hood", 0.3)
        return [sx(0.22), 0.17, round(-ya0 + 0.95, 3)], round(H - 0.08, 3), round(spec.get("ride", 0.16) - 0.12, 3)
    if builder is boxy:
        ride = spec.get("ride", 0.3)
        kind = spec["kind"]
        if kind in ("van", "bus", "coach", "decker"):
            front = L * 0.5 - spec.get("nose", 0.0)
            back = 0.75 if kind == "van" else 1.0
            deck_h = H if kind != "decker" else H * 0.48
            return [sx(0.25), round(ride + 0.12, 3), round(-front + back, 3)], round(deck_h - 0.1, 3), ride
        cab_h = spec.get("cab_h", H * 0.82)
        return [sx(0.24), round(ride + 0.3, 3), round(-(L * 0.5 - 0.33) + 0.8, 3)], round(cab_h - 0.1, 3), round(ride - 0.08, 3)
    if builder is auto:
        return [0.0, 0.34, round(-L * 0.08, 3)], round(H - 0.26, 3), 0.3
    return None, None, None


def main():
    sizes = class_sizes()
    out_dir = os.path.join(ROOT, "art", "vehicles")
    os.makedirs(out_dir, exist_ok=True)
    index = []
    for vid, cls, name, builder, size, spec in FLEET:
        sz = size or sizes[cls]
        entry = {"id": vid, "class": cls, "name": name, "glb": "res://art/vehicles/%s.glb" % vid, "size": sz,
                 "tint": cls not in ("taxi", "police", "bus", "auto") and vid not in ("van_school", "van_ambulance", "truck_art", "bus_school"),
                 "paint": spec.get("paint")}
        seat, roof_in, floor = seat_info(builder, spec, sz)
        if seat:
            entry["seat"] = seat
            entry["roof_in"] = roof_in
            entry["floor"] = floor
        index.append(entry)
        if ONLY and vid not in ONLY:
            continue
        reset()
        body, wheels = builder(spec, sz)
        tris = sum(len(p.vertices) - 2 for o in [body] + wheels for p in o.data.polygons)
        path = os.path.join(out_dir, vid + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_animations=False, export_apply=True)
        print("VEH %s %s tris=%d wheels=%d" % (vid, cls, tris, len(wheels)))
    with open(os.path.join(ROOT, "data", "vehicle_models.json"), "w") as f:
        json.dump({"_note": "Generated by art_src/vehicles.py: fictional Mumbai fleet. tint=true means the Paint material takes the spawn colour.", "models": index}, f, indent=1)
    print("VEH total=%d" % len(index))


main()
