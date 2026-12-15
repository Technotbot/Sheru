class_name CityBuilder
extends RefCounted
## Builds the launch map from data: ground, sea, coast wall, roads, sidewalks,
## procedural buildings (MultiMesh per chunk), trees, landmarks and anchor props.
## Deterministic: the same seed always builds the same city, so anchors and
## saves stay valid.

const BUILDING_SHADER := preload("res://shaders/building.gdshader")
const ROAD_SHADER := preload("res://shaders/road.gdshader")
const WATER_SHADER := preload("res://shaders/water.gdshader")
const PAVING_SHADER := preload("res://shaders/paving.gdshader")

## Paving material for open ground, footpaths and promenades (world-space tiles).
static func paving(base: String, joint: String, tile: Vector2, grime: float = 0.35) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PAVING_SHADER
	m.set_shader_parameter("base_color", Color(base))
	m.set_shader_parameter("joint_color", Color(joint))
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("grime", grime)
	return m

var graph: RoadGraph
var layout: Dictionary
var root: Node3D
var rng := RandomNumberGenerator.new()
var chunk_size := 600.0
var vis_range := 700.0
var chunks: Dictionary = {}        # Vector2i -> {buildings:[], tanks:[], trees:[], boxes:[]}
var road_surfaces: Dictionary = {} # Vector2i -> SurfaceTool
var walk_surfaces: Dictionary = {}
var blocked_rects: Array = []      # Rect2 in (x, z) that must stay free of buildings
var building_count := 0
var tree_density := 1.0

func build(parent: Node3D, g: RoadGraph, lay: Dictionary, quality: String) -> Node3D:
	graph = g
	layout = lay
	rng.seed = 47
	chunk_size = float(layout.get("chunk_size", 600))
	vis_range = {"low": 450.0, "medium": 650.0, "high": 950.0}.get(quality, 650.0)
	vis_range *= {"near": 0.75, "medium": 1.0, "far": 1.35}.get(str(Settings.get_value("draw_distance", "medium")), 1.0)
	tree_density = {"low": 0.4, "medium": 0.8, "high": 1.0}.get(quality, 0.8)
	root = Node3D.new()
	root.name = "City"
	parent.add_child(root)
	_collect_blocked()
	_build_ground()
	_build_sea()
	_build_coast_wall()
	_build_roads()
	_build_blocks()
	_flush_chunks()
	_build_landmarks()
	_build_necklace()
	_build_anchor_props()
	_build_sea_link()
	_build_boundaries()
	return root

# ------------------------------------------------------------ blocked areas

func _collect_blocked() -> void:
	blocked_rects.clear()
	for lm in layout.get("landmarks", []):
		var r: Array = lm["rect"]
		blocked_rects.append(Rect2(Vector2(r[0], r[1]), Vector2(r[2] - r[0], r[3] - r[1])).grow(2.0))
	for id in Registry.anchors.keys():
		var a: Dictionary = Registry.anchors[id]
		var rad: float = maxf(float(a.get("clear_radius", 0.0)), 9.0 if a.get("prop", "") != "" else 0.0)
		if rad > 0.0:
			var p: Vector3 = a["pos"]
			blocked_rects.append(Rect2(Vector2(p.x - rad, p.z - rad), Vector2(rad * 2, rad * 2)))

func _is_blocked(rect: Rect2) -> bool:
	for b in blocked_rects:
		if b.intersects(rect):
			return true
	return false

# ------------------------------------------------------------ ground and sea

func _build_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "Ground"
	root.add_child(body)
	var z := 30.0
	var step := 10.0
	var north := graph.north_z - 60.0
	var faces := PackedVector3Array()
	while z > north:
		var z1 := maxf(z - step, north)
		var a := Vector3(graph.coast_x(z) - 1.0, 0, z)
		var b := Vector3(graph.east_x(z) + 6.0, 0, z)
		var c := Vector3(graph.east_x(z1) + 6.0, 0, z1)
		var d := Vector3(graph.coast_x(z1) - 1.0, 0, z1)
		st.set_normal(Vector3.UP)
		for v in [a, c, b, a, d, c]:  # clockwise from above = front face in Godot
			st.set_uv(Vector2(v.x, v.z) * 0.1)
			st.add_vertex(v)
			faces.append(v)
		z = z1
	# One seamless collision mesh for the whole road surface. (Separate slabs
	# per 50 m left seams that wheels and car bodies caught on: the P0 van
	# stopped dead at z = -620 and -570.)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = paving("#6f6a60", "#5e5a52", Vector2(3.0, 3.0), 0.55)
	mi.name = "GroundMesh"
	root.add_child(mi)

func _build_sea() -> void:
	# far sea: flat (no swell) out to the horizon
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000, 14000)
	pm.subdivide_width = 60
	pm.subdivide_depth = 90
	sea.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = WATER_SHADER
	sm.set_shader_parameter("amp", 0.0)
	sea.material_override = sm
	sea.position = Vector3(900, Ocean.SEA_Y - 0.6, -4200)
	sea.name = "Sea"
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sea)
	# near sea: a fine grid that follows the camera and carries the swell
	var near := MeshInstance3D.new()
	var nm := PlaneMesh.new()
	nm.size = Vector2(600, 600)
	var sub := 119 if tree_density >= 0.8 else 79
	nm.subdivide_width = sub
	nm.subdivide_depth = sub
	near.mesh = nm
	var nmat := ShaderMaterial.new()
	nmat.shader = WATER_SHADER
	near.material_override = nmat
	near.position = Vector3(0, Ocean.SEA_Y, 0)
	near.name = "SeaNear"
	near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near.set_meta("cell", 600.0 / float(sub + 1))
	near.extra_cull_margin = 4.0
	root.add_child(near)
	_build_surf()
	# Sea bed far below: anything that falls in the sea is caught by the world's water check.
	var bed := MeshKit.static_box(root, Vector3(9000, 2, 14000), Vector3(900, -12, -4200))
	bed.name = "SeaBed"

## Breaking-wave foam strip along the sea wall (UV.x along, UV.y outward).
func _build_surf() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := 20.0
	var north := graph.north_z - 40.0
	var along := 0.0
	const W := 7.0
	while z > north:
		var z1 := maxf(z - 10.0, north)
		var x0 := graph.coast_x(z) - 1.35
		var x1 := graph.coast_x(z1) - 1.35
		var seg := Vector2(x1 - x0, z1 - z).length()
		var y := Ocean.SEA_Y + 0.12
		var a := Vector3(x0, y, z)
		var b := Vector3(x0 - W, y, z)
		var c := Vector3(x1 - W, y, z1)
		var d := Vector3(x1, y, z1)
		var ua := Vector2(along, 0.0)
		var ub := Vector2(along, 1.0)
		var uc := Vector2(along + seg, 1.0)
		var ud := Vector2(along + seg, 0.0)
		for pair: Array in [[a, ua], [c, uc], [b, ub], [a, ua], [d, ud], [c, uc]]:
			st.set_normal(Vector3.UP)
			st.set_uv(pair[1])
			st.add_vertex(pair[0])
		along += seg
		z = z1
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/surf.gdshader")
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Surf"
	root.add_child(mi)

func _build_coast_wall() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "CoastWall"
	root.add_child(body)
	var z := 20.0
	var north := graph.north_z - 40.0
	while z > north:
		var z1 := maxf(z - 40.0, north)
		var p0 := Vector3(graph.coast_x(z) - 1.0, 0, z)
		var p1 := Vector3(graph.coast_x(z1) - 1.0, 0, z1)
		var mid := (p0 + p1) * 0.5
		var length := p0.distance_to(p1) + 0.6
		var ang := atan2(p1.x - p0.x, p1.z - p0.z)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.7, 1.4, length)
		cs.shape = bs
		cs.position = mid + Vector3(0, 0.7, 0)
		cs.rotation.y = ang
		body.add_child(cs)
		_add_box_to(st, mid + Vector3(0, -0.8, 0), Vector3(0.7, 3.4, length), ang)   # down into the sea
		# promenade paving between wall and coastal road
		z = z1
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = MeshKit.mat("#8e877a")
	mi.name = "CoastWallMesh"
	root.add_child(mi)
	# Promenade strip (Marine Drive / Worli style) as a paved quad band
	var pst := SurfaceTool.new()
	pst.begin(Mesh.PRIMITIVE_TRIANGLES)
	z = 20.0
	while z > north:
		var z2 := maxf(z - 40.0, north)
		var a := Vector3(graph.coast_x(z), 0.04, z)
		var b := Vector3(graph.coast_x(z) + 28.0, 0.04, z)
		var c := Vector3(graph.coast_x(z2) + 28.0, 0.04, z2)
		var d := Vector3(graph.coast_x(z2), 0.04, z2)
		pst.set_normal(Vector3.UP)
		for v in [a, c, b, a, d, c]:  # clockwise from above = front face in Godot
			pst.add_vertex(v)
		z = z2
	var pmi := MeshInstance3D.new()
	pmi.mesh = pst.commit()
	pmi.material_override = paving("#8a8174", "#57524a", Vector2(0.5, 0.5), 0.4)
	pmi.name = "Promenade"
	root.add_child(pmi)

# ------------------------------------------------------------ roads

func _chunk_key(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / chunk_size)), int(floor(p.z / chunk_size)))

func _road_st(key: Vector2i) -> SurfaceTool:
	if not road_surfaces.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		road_surfaces[key] = st
	return road_surfaces[key]

func _walk_st(key: Vector2i) -> SurfaceTool:
	if not walk_surfaces.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		walk_surfaces[key] = st
	return walk_surfaces[key]

func _build_roads() -> void:
	for e in graph.edges:
		var a: int = e[0]
		var b: int = e[1]
		var w: float = e[2]
		var pa := graph.nodes[a]
		var pb := graph.nodes[b]
		var dir := (pb - pa).normalized()
		var length := pa.distance_to(pb)
		var trim_a := graph.node_width(a) * 0.5
		var trim_b := graph.node_width(b) * 0.5
		var s := pa + dir * trim_a
		var t := pb - dir * trim_b
		var key := _chunk_key((pa + pb) * 0.5)
		var left := Vector3(dir.z, 0, -dir.x)
		var art := 1.0 if w > 12.0 else 0.0
		var y := 0.045
		var st := _road_st(key)
		var l0 := s + left * w * 0.5 + Vector3.UP * y
		var r0 := s - left * w * 0.5 + Vector3.UP * y
		var l1 := t + left * w * 0.5 + Vector3.UP * y
		var r1 := t - left * w * 0.5 + Vector3.UP * y
		var u0 := trim_a
		var u1 := length - trim_b
		_quad_uv(st, l0, r0, r1, l1, Vector2(u0, -0.5), Vector2(u0, 0.5), Vector2(u1, 0.5), Vector2(u1, -0.5), Color(art, 0, 0))
		# sidewalks on both sides
		var ws := _walk_st(key)
		var sw := graph.sidewalk_w
		for side: float in [1.0, -1.0]:
			var inner := w * 0.5
			var outer := w * 0.5 + sw
			var a0 := pa + dir * (trim_a - sw) + left * side * inner + Vector3.UP * 0.09
			var a1 := pa + dir * (trim_a - sw) + left * side * outer + Vector3.UP * 0.09
			var b1 := pb - dir * (trim_b - sw) + left * side * outer + Vector3.UP * 0.09
			var b0 := pb - dir * (trim_b - sw) + left * side * inner + Vector3.UP * 0.09
			_quad_uv(ws, a0, a1, b1, b0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color.WHITE)
		# trees along arterials
		if art > 0.5 and length > 60.0:
			var n := int(length / 28.0)
			for i in range(1, n):
				if rng.randf() > tree_density:
					continue
				var p := pa + dir * (length * float(i) / n) + left * (w * 0.5 + sw * 0.6) * (1.0 if i % 2 == 0 else -1.0)
				_add_tree(p)
	# junction patches
	for i in graph.nodes.size():
		var p := graph.nodes[i]
		var nw := graph.node_width(i)
		var st2 := _road_st(_chunk_key(p))
		var h := nw * 0.5
		var y2 := 0.055
		_quad_uv(st2, p + Vector3(-h, y2, -h), p + Vector3(h, y2, -h), p + Vector3(h, y2, h), p + Vector3(-h, y2, h),
			Vector2(0, 0.35), Vector2(0, 0.35), Vector2(0, 0.35), Vector2(0, 0.35), Color(0, 0, 0))
	var road_mat := ShaderMaterial.new()
	road_mat.shader = ROAD_SHADER
	for key in road_surfaces.keys():
		var mi := MeshInstance3D.new()
		var st3: SurfaceTool = road_surfaces[key]
		st3.generate_normals()
		mi.mesh = st3.commit()
		mi.material_override = road_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = vis_range + 400.0
		mi.name = "Roads_%d_%d" % [key.x, key.y]
		root.add_child(mi)
	var walk_mat := paving("#7d776c", "#4f4b45", Vector2(0.4, 0.4), 0.45)
	for key in walk_surfaces.keys():
		var mi2 := MeshInstance3D.new()
		var st4: SurfaceTool = walk_surfaces[key]
		st4.generate_normals()
		mi2.mesh = st4.commit()
		mi2.material_override = walk_mat
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi2.visibility_range_end = vis_range + 200.0
		mi2.name = "Walks_%d_%d" % [key.x, key.y]
		root.add_child(mi2)

func _quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col: Color) -> void:
	# Two triangles a-b-c and a-c-d, wound to face up.
	var n := (b - a).cross(c - a)
	var verts := [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]
	if n.y < 0.0:
		verts = [[a, ua], [c, uc], [b, ub], [a, ua], [d, ud], [c, uc]]
	for v in verts:
		st.set_color(col)
		st.set_uv(v[1])
		st.add_vertex(v[0])

# ------------------------------------------------------------ buildings

func _chunk(key: Vector2i) -> Dictionary:
	if not chunks.has(key):
		chunks[key] = {"buildings": [], "tanks": [], "trees": [], "boxes": [], "hoardings": []}
	return chunks[key]

func _road_half(col_index: int, is_row: bool) -> float:
	var every := int(layout.get("arterial_every", 4))
	var art := (col_index % every) == 0
	return (graph.arterial_w if art else graph.local_w) * 0.5

func _build_blocks() -> void:
	var s := graph.spacing
	var rows := int(round(-graph.north_z / s))
	for r in rows:
		var z0 := -r * s
		var z1 := -(r + 1) * s
		var coastal_edge := maxf(graph.coast_x(z0), graph.coast_x(z1)) + 40.0 + graph.arterial_w * 0.5 + graph.sidewalk_w + 2.0
		var east_lim := minf(graph.east_x(z0), graph.east_x(z1)) - 30.0
		var k := int(floor(coastal_edge / s))
		while k * s < east_lim:
			var x0 := k * s
			var x1 := (k + 1) * s
			if x1 > east_lim + 1.0:
				break
			var in_x0 := x0 + _road_half(k, false) + graph.sidewalk_w + 2.0
			var in_x1 := x1 - _road_half(k + 1, false) - graph.sidewalk_w - 2.0
			var in_z0 := z0 - _road_half(r, true) - graph.sidewalk_w - 2.0
			var in_z1 := z1 + _road_half(r + 1, true) + graph.sidewalk_w + 2.0
			in_x0 = maxf(in_x0, coastal_edge)
			if in_x1 - in_x0 > 18.0:
				_fill_block(Rect2(Vector2(in_x0, in_z1), Vector2(in_x1 - in_x0, in_z0 - in_z1)))
			k += 1

func _fill_block(rect: Rect2) -> void:
	var centre := Vector3(rect.get_center().x, 0, rect.get_center().y)
	var zid := Registry.zone_at(centre)
	var zone: Dictionary = Registry.zones.get(zid, {})
	var hr: Array = zone.get("height", [8, 24])
	var density := float(zone.get("density", 0.8))
	var tower_chance := float(zone.get("tower_chance", 0.05))
	var palette: Array = zone.get("palette", ["#c8b8a0"])
	var dense := density > 0.9
	var nx := 3 if dense else 2
	var nz := 3 if dense else 2
	if rect.size.x < 60.0:
		nx = 1
	var lw := rect.size.x / nx
	var lz := rect.size.y / nz
	# open plots become small parks or parking: keep some greenery
	for ix in nx:
		for iz in nz:
			var lot := Rect2(rect.position + Vector2(ix * lw, iz * lz), Vector2(lw, lz))
			if rng.randf() > density:
				if rng.randf() < 0.5:
					_add_tree(Vector3(lot.get_center().x, 0, lot.get_center().y))
				continue
			var gap := rng.randf_range(1.5, 4.0)
			var fp := lot.grow(-gap)
			if fp.size.x < 6.0 or fp.size.y < 6.0:
				continue
			if _is_blocked(fp):
				continue
			var c := fp.get_center()
			if not graph.is_land(fp.position.x, fp.position.y) or not graph.is_land(fp.end.x, fp.end.y):
				continue
			var h := rng.randf_range(float(hr[0]), float(hr[1]))
			if dense:
				h *= rng.randf_range(0.6, 1.0)
			if rng.randf() < tower_chance:
				h = rng.randf_range(45.0, 95.0)
				fp = fp.grow(-fp.size.x * 0.12)
			var col := Color(str(palette[rng.randi() % palette.size()]))
			col = col.lerp(Color(0.5, 0.5, 0.5), rng.randf_range(0.0, 0.15))
			var style := 0 if h > 40.0 else _pick_style(zone.get("styles", {}), h)
			_add_building(Vector3(c.x, 0, c.y), Vector3(fp.size.x, h, fp.size.y), col, style)

const STYLE_IDS := {"modern": 0, "deco": 1, "chawl": 2, "basti": 3}

## Facade style from the zone's weights (data/zones.json "styles"). Basti
## homes are only ever low-rise.
func _pick_style(weights: Dictionary, h: float) -> int:
	if weights.is_empty():
		return 1
	var total := 0.0
	for k: String in weights.keys():
		if k == "basti" and h > 12.0:
			continue
		total += float(weights[k])
	var r := rng.randf() * total
	for k: String in weights.keys():
		if k == "basti" and h > 12.0:
			continue
		r -= float(weights[k])
		if r <= 0.0:
			return int(STYLE_IDS.get(k, 1))
	return 1

func _add_building(base: Vector3, size: Vector3, col: Color, style: int = 1) -> void:
	var ch := _chunk(_chunk_key(base))
	ch["buildings"].append([base, size, col, style])
	ch["boxes"].append([base + Vector3(0, size.y * 0.5, 0), size])
	building_count += 1
	if size.y > 11.0 and size.y < 36.0 and minf(size.x, size.z) > 14.0 and rng.randf() < (0.08 if tree_density < 0.5 else 0.16):
		# rooftop hoarding facing the longer side's street
		var face_x := size.x < size.z
		var off := (Vector3(size.x * 0.5 - 1.0, 0, 0) if face_x else Vector3(0, 0, size.z * 0.5 - 1.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
		var yaw := (PI * 0.5 if off.x > 0.0 else -PI * 0.5) if face_x else (0.0 if off.z > 0.0 else PI)
		ch["hoardings"].append([base + off + Vector3(0, size.y, 0), yaw, rng.randf() * 100.0])
	if size.y < 32.0 and rng.randf() < 0.35:
		var tp := base + Vector3(rng.randf_range(-size.x, size.x) * 0.3, size.y, rng.randf_range(-size.z, size.z) * 0.3)
		ch["tanks"].append(tp)

func _add_tree(p: Vector3) -> void:
	_chunk(_chunk_key(p))["trees"].append(p)

func _flush_chunks() -> void:
	var bmat := ShaderMaterial.new()
	bmat.shader = BUILDING_SHADER
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	var tank_mesh := CylinderMesh.new()
	tank_mesh.top_radius = 0.9
	tank_mesh.bottom_radius = 0.9
	tank_mesh.height = 1.6
	tank_mesh.radial_segments = 8
	tank_mesh.material = MeshKit.mat("#1e1e1e")
	var crown := SphereMesh.new()
	crown.radius = 2.8
	crown.height = 4.4
	crown.radial_segments = 8
	crown.rings = 4
	crown.material = MeshKit.mat("#3f7a3a")
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.25
	trunk.bottom_radius = 0.35
	trunk.height = 3.0
	trunk.radial_segments = 6
	trunk.material = MeshKit.mat("#5a4030")
	for key in chunks.keys():
		var ch: Dictionary = chunks[key]
		var holder := Node3D.new()
		holder.name = "Chunk_%d_%d" % [key.x, key.y]
		root.add_child(holder)
		var bl: Array = ch["buildings"]
		if bl.size() > 0:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = cube
			mm.instance_count = bl.size()
			for i in bl.size():
				var base: Vector3 = bl[i][0]
				var size: Vector3 = bl[i][1]
				var t := Transform3D(Basis.from_scale(size), base + Vector3(0, size.y * 0.5, 0))
				mm.set_instance_transform(i, t)
				mm.set_instance_color(i, bl[i][2])
				mm.set_instance_custom_data(i, Color(size.x, size.y, size.z, float(bl[i][3]) if bl[i].size() > 3 else 1.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = bmat
			mmi.visibility_range_end = vis_range
			mmi.visibility_range_end_margin = 60.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			holder.add_child(mmi)
		var hd: Array = ch["hoardings"]
		if hd.size() > 0:
			_flush_hoardings(holder, hd)
		var tk: Array = ch["tanks"]
		if tk.size() > 0:
			var mm2 := MultiMesh.new()
			mm2.transform_format = MultiMesh.TRANSFORM_3D
			mm2.mesh = tank_mesh
			mm2.instance_count = tk.size()
			for i in tk.size():
				mm2.set_instance_transform(i, Transform3D(Basis(), tk[i] + Vector3(0, 0.8, 0)))
			var mmi2 := MultiMeshInstance3D.new()
			mmi2.multimesh = mm2
			mmi2.visibility_range_end = vis_range * 0.5
			mmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mmi2)
		var tr: Array = ch["trees"]
		if tr.size() > 0:
			var mc := MultiMesh.new()
			mc.transform_format = MultiMesh.TRANSFORM_3D
			mc.mesh = crown
			mc.instance_count = tr.size()
			var mt := MultiMesh.new()
			mt.transform_format = MultiMesh.TRANSFORM_3D
			mt.mesh = trunk
			mt.instance_count = tr.size()
			for i in tr.size():
				var sc := rng.randf_range(0.8, 1.3)
				mc.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sc), tr[i] + Vector3(0, 4.6 * sc, 0)))
				mt.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sc), tr[i] + Vector3(0, 1.5 * sc, 0)))
			for m in [mc, mt]:
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = m
				mi.visibility_range_end = vis_range * 0.7
				holder.add_child(mi)
		var bx: Array = ch["boxes"]
		if bx.size() > 0:
			var body := StaticBody3D.new()
			body.name = "Collision"
			holder.add_child(body)
			for b in bx:
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = b[1]
				cs.shape = bs
				cs.position = b[0]
				body.add_child(cs)

# ------------------------------------------------------------ landmarks

func _build_landmarks() -> void:
	for lm in layout.get("landmarks", []):
		var r: Array = lm["rect"]
		var rect := Rect2(Vector2(r[0], r[1]), Vector2(r[2] - r[0], r[3] - r[1]))
		var c := Vector3(rect.get_center().x, 0, rect.get_center().y)
		var n := Node3D.new()
		n.name = "Landmark_" + str(lm["id"])
		n.position = c
		root.add_child(n)
		var col := str(lm.get("color", "#cccccc"))
		match str(lm["type"]):
			"station":
				var sz := Vector3(rect.size.x * 0.9, 14, rect.size.y * 0.6)
				# heritage terminus (inspired by Mumbai's Gothic stations, not a copy):
				# stone block, arcade of pointed arches, gables, clock tower and dome
				_facade_box(n, sz, Vector3(0, 0, 0), Color(col), 1)
				for i in int(sz.x / 7.0):
					var ax := -sz.x * 0.5 + 3.5 + i * 7.0
					for face2: float in [1.0, -1.0]:
						MeshKit.box(n, Vector3(4.2, 5.2, 0.4), Vector3(ax, 2.6, face2 * (sz.z * 0.5 + 0.05)), "#2a2018")
						MeshKit.box(n, Vector3(2.6, 1.2, 0.42), Vector3(ax, 5.6, face2 * (sz.z * 0.5 + 0.05)), "#2a2018")
						MeshKit.box(n, Vector3(0.9, 9.0, 0.9), Vector3(ax + 3.5, 4.5, face2 * (sz.z * 0.5 + 0.3)), "#8a7a62")
				MeshKit.box(n, Vector3(sz.x + 1.0, 0.8, sz.z + 1.0), Vector3(0, 14.2, 0), "#6e5a44")
				for gx: float in [-0.33, 0.0, 0.33]:
					var gable := MeshKit.box(n, Vector3(9, 9, 0.8), Vector3(sz.x * gx, 15.5, sz.z * 0.5), col)
					gable.rotation.z = PI * 0.25
				_facade_box(n, Vector3(sz.x * 0.22, 12, sz.z * 0.3), Vector3(0, 14, 0), Color(col).darkened(0.08), 1)
				MeshKit.sphere(n, sz.z * 0.13, Vector3(0, 27.5, 0), "#5f7a62", Vector3(1, 1.25, 1))
				MeshKit.cyl(n, 0.25, 4.0, Vector3(0, 33.5, 0), "#c9a040", 0.05, 6)
				for face3: float in [1.0, -1.0]:
					var clock := MeshKit.cyl(n, 2.2, 0.3, Vector3(0, 21.5, face3 * (sz.z * 0.15 + 0.12)), "#f4ecd8", 2.2, 24)
					clock.rotation.x = PI * 0.5
					clock.material_override = MeshKit.mat("#f4ecd8", true, 0.4)
					var hand := MeshKit.box(n, Vector3(0.18, 1.6, 0.1), Vector3(0, 22.1, face3 * (sz.z * 0.15 + 0.3)), "#1a1a1a")
					hand.rotation.z = 0.6
				MeshKit.box(n, Vector3(sz.x * 0.8, 0.6, 4), Vector3(0, 4.2, sz.z * 0.5 + 2), "#6a5a48")
				for face: float in [1.0, -1.0]:
					var st := MeshKit.label(n, str(lm["label"]).to_upper(), Vector3(0, 11.0, face * (sz.z * 0.5 + 0.06)), 150, Color(1, 0.95, 0.8))
					st.billboard = BaseMaterial3D.BILLBOARD_DISABLED
					st.double_sided = false
					st.rotation.y = 0.0 if face > 0.0 else PI
				_static(n, sz, Vector3(0, 7, 0))
			"arch":
				for sx: float in [-1.0, 1.0]:
					MeshKit.box(n, Vector3(6, 16, 6), Vector3(sx * 9, 8, 0), col)
					_static(n, Vector3(6, 16, 6), Vector3(sx * 9, 8, 0))
					MeshKit.cyl(n, 1.6, 3.5, Vector3(sx * 9, 17.8, 0), col, 0.4)
				MeshKit.box(n, Vector3(24, 5, 7), Vector3(0, 18.5, 0), col)
				MeshKit.sphere(n, 3.0, Vector3(0, 22, 0), col)
			"park":
				var g := MeshKit.box(n, Vector3(rect.size.x, 0.1, rect.size.y), Vector3(0, 0.06, 0), col)
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for i in 18:
					var a := TAU * i / 18.0
					_add_tree_now(n, Vector3(cos(a) * rect.size.x * 0.46, 0, sin(a) * rect.size.y * 0.46))
			"towers":
				for i in 3:
					var h := 70.0 + i * 18.0
					var p := Vector3((i - 1) * rect.size.x * 0.3, h * 0.5, (i % 2) * 20.0 - 10.0)
					_facade_box(n, Vector3(36, h, 36), p - Vector3(0, h * 0.5, 0), Color(col), 0)
					_static(n, Vector3(36, h, 36), p)
			"market":
				var cols := ["#c0392b", "#e67e22", "#2980b9", "#27ae60", "#8e44ad"]
				for i in 6:
					var p2 := Vector3(0, 0, -rect.size.y * 0.42 + i * rect.size.y * 0.17)
					_stall(n, p2, str(cols[i % cols.size()]))
			_:
				pass

## Marine Drive's "Queen's Necklace": curved lamp posts along the promenade
## every 28 m, sodium heads that glow at night and warm pools on the paving.
func _build_necklace() -> void:
	var xs_post: Array = []
	var xs_head: Array = []
	var xs_pool: Array = []
	var z := 10.0
	var north := graph.north_z - 30.0
	while z > north:
		var cx := graph.coast_x(z)
		var p := Vector3(cx + 26.5, 0.0, z)
		var yaw := atan2(-1.0, 0.0)   # arm reaches over the road side
		xs_post.append(Transform3D(Basis(), p + Vector3(0, 4.5, 0)))
		xs_head.append(Transform3D(Basis(), p + Vector3(-1.4, 8.7, 0)))
		xs_pool.append(Transform3D(Basis().scaled(Vector3(15, 1, 15)), p + Vector3(-1.2, 0.12, 0)))
		z -= 28.0
	var post := CylinderMesh.new()
	post.top_radius = 0.08
	post.bottom_radius = 0.14
	post.height = 9.0
	post.radial_segments = 6
	post.material = MeshKit.mat("#3c4046")
	var arm := BoxMesh.new()
	arm.size = Vector3(1.6, 0.08, 0.08)
	var head := BoxMesh.new()
	head.size = Vector3(0.9, 0.22, 0.4)
	var hm := ShaderMaterial.new()
	hm.shader = preload("res://shaders/lamp_head.gdshader")
	head.material = hm
	var pool := PlaneMesh.new()
	pool.size = Vector2(1, 1)
	var pm := ShaderMaterial.new()
	pm.shader = preload("res://shaders/light_pool.gdshader")
	pool.material = pm
	var holder := Node3D.new()
	holder.name = "Necklace"
	root.add_child(holder)
	for spec: Array in [[post, xs_post, true], [head, xs_head, false], [pool, xs_pool, false]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = spec[0]
		var xs: Array = spec[1]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if spec[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mmi)
	# arms (post top to head)
	var mma := MultiMesh.new()
	mma.transform_format = MultiMesh.TRANSFORM_3D
	arm.material = post.material
	mma.mesh = arm
	mma.instance_count = xs_post.size()
	for i in xs_post.size():
		var t: Transform3D = xs_post[i]
		mma.set_instance_transform(i, Transform3D(Basis(), t.origin + Vector3(-0.75, 4.4, 0)))
	var mmia := MultiMeshInstance3D.new()
	mmia.multimesh = mma
	holder.add_child(mmia)

var _hoard_mat: ShaderMaterial

func _flush_hoardings(holder: Node3D, hd: Array) -> void:
	if _hoard_mat == null:
		_hoard_mat = ShaderMaterial.new()
		_hoard_mat.shader = preload("res://shaders/hoarding.gdshader")
	var panel := QuadMesh.new()
	panel.size = Vector2(12.0, 5.0)
	var frame := BoxMesh.new()
	frame.size = Vector3(12.4, 5.4, 0.3)
	frame.material = MeshKit.mat("#2b2d30")
	var leg := BoxMesh.new()
	leg.size = Vector3(0.25, 2.6, 0.25)
	leg.material = frame.material
	var mp := MultiMesh.new()
	mp.transform_format = MultiMesh.TRANSFORM_3D
	mp.use_custom_data = true
	mp.mesh = panel
	mp.instance_count = hd.size()
	var mf := MultiMesh.new()
	mf.transform_format = MultiMesh.TRANSFORM_3D
	mf.mesh = frame
	mf.instance_count = hd.size()
	var ml := MultiMesh.new()
	ml.transform_format = MultiMesh.TRANSFORM_3D
	ml.mesh = leg
	ml.instance_count = hd.size() * 3
	for i in hd.size():
		var b := Basis(Vector3.UP, float(hd[i][1]))
		var o: Vector3 = hd[i][0]
		var centre := o + Vector3(0, 2.6 + 2.7, 0)
		mf.set_instance_transform(i, Transform3D(b, centre))
		mp.set_instance_transform(i, Transform3D(b, centre + b.z * 0.16))
		mp.set_instance_custom_data(i, Color(float(hd[i][2]), 0, 0, 0))
		for k in 3:
			ml.set_instance_transform(i * 3 + k, Transform3D(b, o + b.x * (k - 1) * 5.0 + Vector3(0, 1.3, 0)))
	for spec: Array in [[mp, _hoard_mat], [mf, null], [ml, null]]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = spec[0]
		if spec[1]:
			mmi.material_override = spec[1]
		mmi.visibility_range_end = vis_range
		holder.add_child(mmi)

## One block drawn with the procedural facade shader (base at pos, size in m).
func _facade_box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, style: int) -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = cube
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(size), pos + Vector3(0, size.y * 0.5, 0)))
	mm.set_instance_color(0, col)
	mm.set_instance_custom_data(0, Color(size.x, size.y, size.z, float(style)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = BUILDING_SHADER
	mmi.material_override = m
	parent.add_child(mmi)

func _static(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	MeshKit.static_box(parent, size, pos)

func _add_tree_now(parent: Node3D, p: Vector3) -> void:
	MeshKit.cyl(parent, 0.3, 3.0, p + Vector3(0, 1.5, 0), "#5a4030", 0.25, 6)
	MeshKit.sphere(parent, 2.8, p + Vector3(0, 4.6, 0), "#3f7a3a", Vector3(1, 0.8, 1))

func _stall(parent: Node3D, p: Vector3, canopy: String) -> void:
	MeshKit.box(parent, Vector3(3.0, 1.0, 1.6), p + Vector3(0, 0.5, 0), "#7a5a3a")
	MeshKit.box(parent, Vector3(3.6, 0.15, 2.4), p + Vector3(0, 2.6, 0), canopy)
	for sx in [-1.6, 1.6]:
		MeshKit.box(parent, Vector3(0.1, 2.6, 0.1), p + Vector3(sx, 1.3, -1.0), "#444444")
	MeshKit.static_box(parent, Vector3(3.0, 1.0, 1.6), p + Vector3(0, 0.5, 0))

# ------------------------------------------------------------ anchor props

func _build_anchor_props() -> void:
	for id in Registry.anchors.keys():
		var a: Dictionary = Registry.anchors[id]
		var prop := str(a.get("prop", ""))
		if prop == "":
			continue
		var p: Vector3 = a["pos"]
		var n := Node3D.new()
		n.name = "Prop_" + id
		n.position = p
		root.add_child(n)
		# face the nearest road junction
		var ni := graph.nearest_node(p)
		var to_road := graph.nodes[ni] - p
		var side := Vector3(signf(to_road.x), 0, 0) if absf(to_road.x) < absf(to_road.z) else Vector3(0, 0, signf(to_road.z))
		var back := -side.normalized() if side.length() > 0.1 else Vector3.BACK
		var label := Registry.format_text(str(a.get("label", "")))
		match prop:
			"bench":
				MeshKit.box(n, Vector3(2.2, 0.15, 0.6), Vector3(0, 0.5, 0), "#6b4a30")
				MeshKit.box(n, Vector3(2.2, 0.6, 0.12), Vector3(0, 0.85, 0.3), "#6b4a30")
			"taxi_stand":
				MeshKit.box(n, Vector3(0.15, 3.2, 0.15), Vector3(0, 1.6, 0), "#333333")
				MeshKit.box(n, Vector3(1.6, 0.7, 0.1), Vector3(0, 3.1, 0), "#f2c81a")
				for face: float in [1.0, -1.0]:
					var tl := MeshKit.label(n, "TAXI", Vector3(0, 3.1, face * 0.06), 60, Color.BLACK)
					tl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
					tl.double_sided = false
					tl.outline_size = 0
					tl.rotation.y = 0.0 if face > 0.0 else PI
			"tea_stall", "food_stall", "stall", "stall_phone":
				var canopy := {"tea_stall": "#2f8a7a", "food_stall": "#d35400", "stall": "#8e44ad", "stall_phone": "#16a085"}.get(prop, "#888888")
				_stall(n, back * 2.0, canopy)
				if prop == "tea_stall":
					MeshKit.cyl(n, 0.25, 0.4, back * 2.0 + Vector3(0.6, 1.2, 0), "#b0b0b0")
				# stalls play their own music: a tinny transistor at the chai stall, a shop tune elsewhere
				var spk := Node3D.new()
				spk.position = back * 2.0 + Vector3(0, 1.6, 0)
				n.add_child(spk)
				Music.add_place(spk, "chai" if prop == "tea_stall" else "shop")
			"door":
				var d := back * 3.5
				MeshKit.box(n, Vector3(2.0, 3.0, 0.3), d + Vector3(0, 1.5, 0), "#6a4a2a")
				MeshKit.box(n, Vector3(2.6, 0.3, 0.5), d + Vector3(0, 3.1, 0), "#444444")
				var lamp := MeshKit.sphere(n, 0.15, d + Vector3(0.9, 2.8, 0.2), "#ffd27f")
				lamp.material_override = MeshKit.mat("#ffd27f", true)
			"crates":
				for i in 4:
					MeshKit.box(n, Vector3(0.9, 0.9, 0.9), back * 3.0 + Vector3(i * 1.0 - 1.5, 0.45, 0), "#9a7040")
			"shelter":
				MeshKit.box(n, Vector3(5.0, 0.15, 2.2), back * 2.0 + Vector3(0, 2.6, 0), "#2e6da4")
				MeshKit.box(n, Vector3(5.0, 2.6, 0.1), back * 3.0 + Vector3(0, 1.3, 0), "#9ab")
				MeshKit.box(n, Vector3(3.5, 0.12, 0.5), back * 2.6 + Vector3(0, 0.5, 0), "#555555")
				MeshKit.box(n, Vector3(0.8, 0.3, 1.6), back * 2.0 + Vector3(1.8, 0.15, 0), "#7a6a5a")
			"dhaba":
				var c := back * 9.0
				MeshKit.box(n, Vector3(14, 0.3, 10), c + Vector3(0, 4.2, 0), "#8a8a8a")
				for corner in [Vector3(-6.5, 0, -4.5), Vector3(6.5, 0, -4.5), Vector3(-6.5, 0, 4.5), Vector3(6.5, 0, 4.5)]:
					MeshKit.box(n, Vector3(0.3, 4.2, 0.3), c + corner + Vector3(0, 2.1, 0), "#4a3a2a")
				MeshKit.box(n, Vector3(14, 4.2, 0.3), c + Vector3(0, 2.1, -5.0) * Vector3(1, 1, 1) + back * 5.0, "#a07850")
				for i in 3:
					MeshKit.box(n, Vector3(1.8, 0.8, 0.9), c + Vector3(-4 + i * 4, 0.4, 1.5), "#6b4a30")
					MeshKit.box(n, Vector3(1.8, 0.4, 0.4), c + Vector3(-4 + i * 4, 0.2, 2.5), "#6b4a30")
				MeshKit.box(n, Vector3(3.2, 1.6, 1.6), c + Vector3(5, 0.8, -2), "#3a3a3a")
				# painted name board on two poles at the road edge of the plot
				var fy := atan2(-back.x, -back.z)
				var bpos := c - back * 6.2 + Vector3(0, 3.5, 0)
				var bx_axis := Vector3(cos(fy), 0, -sin(fy))
				MeshKit.box(n, Vector3(7.0, 1.2, 0.12), bpos, "#7a1f12", fy)
				for sx: float in [-1.0, 1.0]:
					MeshKit.box(n, Vector3(0.14, 4.1, 0.14), bpos + bx_axis * 3.2 * sx - Vector3(0, 1.45, 0) + back * 0.1, "#3a2a1a", fy)
				var dl := MeshKit.label(n, Registry.format_text("{sandu} Ka Dhaba & Garage"), bpos - back * 0.07, 100, Color(1, 0.85, 0.4))
				dl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				dl.double_sided = false
				dl.outline_size = 0
				dl.rotation.y = fy
				MeshKit.static_box(n, Vector3(14, 4.2, 0.4), c + back * 5.0 + Vector3(0, 2.1, 0))
				var dspk := Node3D.new()
				dspk.position = c + Vector3(5, 1.8, -2)
				n.add_child(dspk)
				Music.add_place(dspk, "chai")
			"debris":
				for i in 3:
					var m := MeshKit.box(n, Vector3(1.4, 0.4, 0.5), Vector3(i * 0.3, 0.2 + i * 0.25, 0), "#5a4a30", i * 0.7)
					m.name = "Debris%d" % i
			"hospital":
				var hb := back * 10.0
				MeshKit.box(n, Vector3(18, 12, 12), hb + Vector3(0, 6, 0), "#eeeeee")
				MeshKit.box(n, Vector3(4, 1.2, 0.3), hb - back * 6.2 + Vector3(0, 9, 0), "#d32f2f")
				MeshKit.box(n, Vector3(1.2, 4, 0.3), hb - back * 6.2 + Vector3(0, 9, 0), "#d32f2f")
				MeshKit.static_box(n, Vector3(18, 12, 12), hb + Vector3(0, 6, 0))
				var hl := MeshKit.label(n, (label if label != "" else "Hospital").to_upper(), hb - back * 6.06 + Vector3(0, 6.2, 0), 120, Color(0.8, 0.1, 0.1))
				hl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				hl.double_sided = false
				hl.outline_size = 0
				hl.rotation.y = atan2(-back.x, -back.z)
				label = ""
			"police":
				var pb := back * 11.0
				var ry := atan2(back.x, back.z)   # model front (-Z) faces the road
				if PropKit.exists("police_chowki"):
					var pc := PropKit.inst(n, "police_chowki", pb, ry)
					MaterialFX.enhance(pc)
					var bx := Basis(Vector3.UP, ry)
					# collision: building, plinth, compound walls (gate left open)
					MeshKit.static_box(n, Vector3(14.6, 8.3, 10.6), pb + Vector3(0, 4.15, 0), ry)
					for sx: float in [-1.0, 1.0]:
						MeshKit.static_box(n, Vector3(5.6, 1.9, 0.4), pb + bx * Vector3(sx * 5.2, 0.95, -8.6), ry)
						MeshKit.static_box(n, Vector3(0.4, 1.9, 4.2), pb + bx * Vector3(sx * 8.0, 0.95, -6.6), ry)
						MeshKit.static_box(n, Vector3(2.0, 1.1, 0.3), pb + bx * Vector3(sx * 3.2, 0.55, -10.2), ry)
					MeshKit.static_box(n, Vector3(1.3, 2.4, 1.3), pb + bx * Vector3(3.4, 1.2, -7.2), ry)
					# signboard text sits on the blue board over the arches
					var sign := MeshKit.label(n, "POLICE CHOWKI", pb + bx * Vector3(0, 4.07, -5.16), 62, Color(1, 1, 1))
					sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
					sign.rotation.y = ry + PI
					sign.outline_size = 0
					sign.pixel_size = 0.0105
					var sub := MeshKit.label(n, "Mumbai Pulis  ·  Sadaiv Tatpar", pb + bx * Vector3(0, 3.78, -5.16), 26, Color(1, 0.9, 0.5))
					sub.billboard = BaseMaterial3D.BILLBOARD_DISABLED
					sub.rotation.y = ry + PI
					sub.outline_size = 0
				else:
					MeshKit.box(n, Vector3(12, 6, 9), back * 9.0 + Vector3(0, 3, 0), "#e8e8e8")
					MeshKit.static_box(n, Vector3(12, 6, 9), back * 9.0 + Vector3(0, 3, 0))
				label = ""
		# no floating place names: the HUD zone line and the map name places

# ------------------------------------------------------------ sea link and limits

func _build_sea_link() -> void:
	var sl: Dictionary = layout.get("sea_link", {})
	if sl.is_empty():
		return
	var a := Vector3(float(sl["from"][0]), 0, float(sl["from"][1]))
	var b := Vector3(float(sl["to"][0]), 0, float(sl["to"][1]))
	var n := Node3D.new()
	n.name = "SeaLink"
	root.add_child(n)
	var dir := (b - a).normalized()
	var length := a.distance_to(b)
	var ang := atan2(dir.x, dir.z)
	var mid := (a + b) * 0.5
	var deck := MeshKit.box(n, Vector3(18, 1.0, length), mid + Vector3(0, -0.45, 0), "#7d7d80", ang)
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MeshKit.static_box(n, Vector3(18, 1.0, length), mid + Vector3(0, -0.45, 0), ang)
	for side: float in [-1.0, 1.0]:
		var off := Vector3(dir.z, 0, -dir.x) * 9.2 * side
		MeshKit.box(n, Vector3(0.4, 1.0, length), mid + off + Vector3(0, 0.5, 0), "#b0b0b0", ang)
		MeshKit.static_box(n, Vector3(0.4, 1.2, length), mid + off + Vector3(0, 0.6, 0), ang)
	var pylon := a.lerp(b, 0.55)
	MeshKit.box(n, Vector3(3, 90, 3), pylon + Vector3(0, 45, 0), "#c9c4b8", ang)
	for i in 8:
		var t := 0.3 + i * 0.05
		var anchor := a.lerp(b, t)
		var top := pylon + Vector3(0, 85 - i * 6, 0)
		var cab := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.12, 0.12, top.distance_to(anchor))
		cab.mesh = cm
		cab.material_override = MeshKit.mat("#e0e0e0")
		n.add_child(cab)
		cab.look_at_from_position((top + anchor) * 0.5, top, _safe_up(top - anchor))
		var anchor2 := a.lerp(b, 1.1 - t)
		var cab2 := cab.duplicate()
		n.add_child(cab2)
		(cab2 as MeshInstance3D).mesh = cm.duplicate()
		((cab2 as MeshInstance3D).mesh as BoxMesh).size = Vector3(0.12, 0.12, top.distance_to(anchor2))
		cab2.look_at_from_position((top + anchor2) * 0.5, top, _safe_up(top - anchor2))
	# closed end
	var end := b - dir * 20.0
	MeshKit.box(n, Vector3(18, 2.0, 1.0), end + Vector3(0, 1.0, 0), "#d35400", ang)
	MeshKit.static_box(n, Vector3(18, 3.0, 1.0), end + Vector3(0, 1.5, 0), ang)
	MeshKit.label(n, str(sl.get("label", "")), end + Vector3(0, 5, 0), 140, Color(1, 0.8, 0.3))

func _build_boundaries() -> void:
	var z := graph.north_z - 40.0
	var x0 := graph.coast_x(z) - 10.0
	var x1 := graph.east_x(z) + 10.0
	var n := Node3D.new()
	n.name = "NorthBoundary"
	root.add_child(n)
	var mid := Vector3((x0 + x1) * 0.5, 0, z)
	MeshKit.box(n, Vector3(x1 - x0, 2.0, 1.0), mid + Vector3(0, 1.0, 0), "#d35400")
	MeshKit.static_box(n, Vector3(x1 - x0, 6.0, 2.0), mid + Vector3(0, 3.0, 0))
	for i in 6:
		var p := Vector3(lerpf(x0, x1, (i + 0.5) / 6.0), 0, z + 2.0)
		MeshKit.label(n, "Bandra aur aage: jald aa raha hai\n(Coming in a future update)", p + Vector3(0, 4.0, 0), 110, Color(1, 0.8, 0.3))
	# harbour (east) wall
	var body := StaticBody3D.new()
	body.name = "EastWall"
	root.add_child(body)
	var zz := 20.0
	while zz > graph.north_z - 40.0:
		var z1 := maxf(zz - 50.0, graph.north_z - 40.0)
		var p0 := Vector3(graph.east_x(zz) + 3.0, 0, zz)
		var p1 := Vector3(graph.east_x(z1) + 3.0, 0, z1)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.0, 3.0, p0.distance_to(p1) + 1.0)
		cs.shape = bs
		cs.position = (p0 + p1) * 0.5 + Vector3(0, 1.5, 0)
		cs.rotation.y = atan2(p1.x - p0.x, p1.z - p0.z)
		body.add_child(cs)
		zz = z1
	# south tip wall
	var sx0 := graph.coast_x(25.0)
	var sx1 := graph.east_x(25.0)
	MeshKit.static_box(root, Vector3(sx1 - sx0 + 20.0, 3.0, 1.0), Vector3((sx0 + sx1) * 0.5, 1.5, 28.0))

func _add_box_to(st: SurfaceTool, centre: Vector3, size: Vector3, rot_y: float) -> void:
	var b := Basis(Vector3.UP, rot_y)
	var h := size * 0.5
	var corners := []
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				corners.append(centre + b * Vector3(h.x * sx, h.y * sy, h.z * sz))
	var faces := [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
	for f in faces:
		var a: Vector3 = corners[f[0]]
		var bb: Vector3 = corners[f[1]]
		var c: Vector3 = corners[f[2]]
		var d: Vector3 = corners[f[3]]
		var nrm := (bb - a).cross(c - a).normalized()
		for v in [a, bb, c, a, c, d]:
			st.set_normal(nrm)
			st.add_vertex(v)

static func _safe_up(dir: Vector3) -> Vector3:
	return Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
