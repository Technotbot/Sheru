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
const STREET_SHADER := preload("res://shaders/street.gdshader")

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
var street_surfaces: Dictionary = {} # Vector2i -> SurfaceTool (medians, poles, stalls; v0.7)
var street_solids: Dictionary = {}  # tile -> PackedVector3Array collision faces
var furn_blocked: Array = []       # Rect2 kept clear of street furniture (story spots, shop doors)
var blocked_rects: Array = []      # Rect2 in (x, z) that must stay free of buildings
var _road_grid: Dictionary = {}    # Vector2i -> Array of [edge_idx, ax, az, bx, bz, half_clear]
var _osm_mode := false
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
	_osm_mode = bool(layout.get("osm", false)) and not graph.edges.is_empty()
	_collect_blocked()
	if _osm_mode:
		_build_road_grid()
	_build_ground()
	_build_sea()
	_build_coast_wall()
	_build_roads()
	_build_blocks()
	_flush_chunks()
	_build_landmarks()
	_flush_street()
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
		if _osm_mode and rad <= 0.0:
			rad = 8.0   # keep every existing anchor reachable / out of OSM building walls
		if rad > 0.0:
			var p: Vector3 = a["pos"]
			blocked_rects.append(Rect2(Vector2(p.x - rad, p.z - rad), Vector2(rad * 2, rad * 2)))

	# street furniture also keeps off every story spot and shop door (v0.7)
	furn_blocked = blocked_rects.duplicate()
	for id in Registry.anchors.keys():
		var p2: Vector3 = Registry.anchors[id]["pos"]
		furn_blocked.append(Rect2(Vector2(p2.x - 6.0, p2.z - 6.0), Vector2(12.0, 12.0)))
	for sid: String in Registry.shops_data.get("stores", {}).keys():
		var d: Array = Registry.shops_data["stores"][sid].get("door", [0, 0])
		furn_blocked.append(Rect2(Vector2(float(d[0]) - 12.0, float(d[1]) - 12.0), Vector2(24.0, 24.0)))

func _furn_free(p: Vector3, r: float) -> bool:
	var rect := Rect2(Vector2(p.x - r, p.z - r), Vector2(r * 2.0, r * 2.0))
	for b in furn_blocked:
		if b.intersects(rect):
			return false
	return true

func _is_blocked(rect: Rect2) -> bool:
	for b in blocked_rects:
		if b.intersects(rect):
			return true
	if _osm_mode and _rect_hits_osm_road(rect):
		return true
	return false

func _build_road_grid() -> void:
	_road_grid.clear()
	for ei in graph.edges.size():
		var e: Array = graph.edges[ei]
		var pa: Vector3 = graph.nodes[int(e[0])]
		var pb: Vector3 = graph.nodes[int(e[1])]
		var clear_r: float = float(e[2]) * 0.5 + graph.sidewalk_w + 2.5
		var x0: int = floori((minf(pa.x, pb.x) - clear_r) / 150.0)
		var x1: int = floori((maxf(pa.x, pb.x) + clear_r) / 150.0)
		var z0: int = floori((minf(pa.z, pb.z) - clear_r) / 150.0)
		var z1: int = floori((maxf(pa.z, pb.z) + clear_r) / 150.0)
		var rec := [ei, pa.x, pa.z, pb.x, pb.z, clear_r]
		for gx in range(x0, x1 + 1):
			for gz in range(z0, z1 + 1):
				var gk := Vector2i(gx, gz)
				if not _road_grid.has(gk):
					_road_grid[gk] = []
				(_road_grid[gk] as Array).append(rec)

static func _seg_intersects_aabb(ax: float, az: float, bx: float, bz: float, rx0: float, rz0: float, rx1: float, rz1: float) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var dx := bx - ax
	var dz := bz - az
	for pair: Array in [[ax, dx, rx0, rx1], [az, dz, rz0, rz1]]:
		var p0 := float(pair[0])
		var d := float(pair[1])
		var mn := float(pair[2])
		var mx := float(pair[3])
		if absf(d) < 1e-6:
			if p0 < mn or p0 > mx:
				return false
		else:
			var q0 := (mn - p0) / d
			var q1 := (mx - p0) / d
			if q0 > q1:
				var tmp := q0; q0 = q1; q1 = tmp
			t0 = maxf(t0, q0)
			t1 = minf(t1, q1)
			if t0 > t1:
				return false
	return true

func _rect_hits_osm_road(rect: Rect2) -> bool:
	var pad := 18.0
	var gx0 := floori((rect.position.x - pad) / 150.0)
	var gx1 := floori((rect.end.x + pad) / 150.0)
	var gz0 := floori((rect.position.y - pad) / 150.0)
	var gz1 := floori((rect.end.y + pad) / 150.0)
	for gx in range(gx0, gx1 + 1):
		for gz in range(gz0, gz1 + 1):
			var gk := Vector2i(gx, gz)
			if not _road_grid.has(gk):
				continue
			for rec: Array in _road_grid[gk]:
				var cr := float(rec[5])
				if _seg_intersects_aabb(float(rec[1]), float(rec[2]), float(rec[3]), float(rec[4]),
						rect.position.x - cr, rect.position.y - cr, rect.end.x + cr, rect.end.y + cr):
					return true
	return false

func _point_hits_other_road(p: Vector3, skip_edge: int, margin: float = 1.5) -> bool:
	if not _osm_mode:
		return false
	var gk := Vector2i(floori(p.x / 150.0), floori(p.z / 150.0))
	if not _road_grid.has(gk):
		return false
	for rec: Array in _road_grid[gk]:
		if int(rec[0]) == skip_edge:
			continue
		var ax := float(rec[1]); var az := float(rec[2])
		var bx := float(rec[3]); var bz := float(rec[4])
		var vx := bx - ax; var vz := bz - az
		var l2 := vx * vx + vz * vz
		var t := clampf(((p.x - ax) * vx + (p.z - az) * vz) / l2, 0.0, 1.0) if l2 > 1e-4 else 0.0
		var qx := ax + vx * t; var qz := az + vz * t
		var cr := float(rec[5]) - 2.5 + margin
		if Vector2(p.x - qx, p.z - qz).length() < cr:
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
	for ei in graph.edges.size():
		var e: Array = graph.edges[ei]
		var a: int = e[0]
		var b: int = e[1]
		var w: float = e[2]
		var pa := graph.nodes[a]
		var pb := graph.nodes[b]
		var length := pa.distance_to(pb)
		if length < 0.5:
			continue
		var dir := (pb - pa) / length
		var trim_a := minf(graph.node_width(a) * 0.5, length * 0.42)
		var trim_b := minf(graph.node_width(b) * 0.5, length * 0.42)
		if trim_a + trim_b > length - 0.5:
			var sc := (length - 0.5) / maxf(trim_a + trim_b, 0.01)
			trim_a *= sc
			trim_b *= sc
		var s := pa + dir * trim_a
		var t := pb - dir * trim_b
		var key := _chunk_key((pa + pb) * 0.5)
		var left := Vector3(dir.z, 0, -dir.x)
		var art := 1.0 if w > 12.0 else 0.0
		var y := 0.065 if _osm_mode else 0.045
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
		var sw_ta := clampf(trim_a - sw, 0.0, length * 0.45)
		var sw_tb := clampf(trim_b - sw, 0.0, length * 0.45)
		var sw_y := 0.038 if _osm_mode else 0.09
		for side: float in [1.0, -1.0]:
			var inner := w * 0.5
			var outer := w * 0.5 + sw
			var a0 := pa + dir * sw_ta + left * side * inner + Vector3.UP * sw_y
			var a1 := pa + dir * sw_ta + left * side * outer + Vector3.UP * sw_y
			var b1 := pb - dir * sw_tb + left * side * outer + Vector3.UP * sw_y
			var b0 := pb - dir * sw_tb + left * side * inner + Vector3.UP * sw_y
			_quad_uv(ws, a0, a1, b1, b0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color.WHITE)
		# trees along arterials
		if art > 0.5 and length > 60.0:
			var n := int(length / 28.0)
			for i in range(1, n):
				if rng.randf() > tree_density:
					continue
				var p := pa + dir * (length * float(i) / n) + left * (w * 0.5 + sw * 0.6) * (1.0 if i % 2 == 0 else -1.0)
				if not _point_hits_other_road(p, ei, 2.5):
					_add_tree(p)
		_street_furniture(pa, dir, left, w, trim_a, length - trim_b, key, ei)
	# junction patches
	for i in graph.nodes.size():
		var p := graph.nodes[i]
		var nw := graph.node_width(i)
		var st2 := _road_st(_chunk_key(p))
		var h := nw * 0.5
		var y2 := 0.072 if _osm_mode else 0.055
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

## Commit the street-furniture tiles (after roads, open lots and parks).
func _flush_street() -> void:
	var street_mat := ShaderMaterial.new()
	street_mat.shader = STREET_SHADER
	for key in street_surfaces.keys():
		var mi3 := MeshInstance3D.new()
		mi3.mesh = (street_surfaces[key] as SurfaceTool).commit()
		mi3.material_override = street_mat
		mi3.visibility_range_end = 260.0 if vis_range < 600.0 else 340.0
		mi3.visibility_range_end_margin = 30.0
		mi3.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi3.name = "Street_%d_%d" % [key.x, key.y]
		root.add_child(mi3)
	for key in street_solids.keys():
		var sb := StaticBody3D.new()
		sb.name = "StreetSolid_%d_%d" % [key.x, key.y]
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(street_solids[key])
		shape.backface_collision = true
		var csn := CollisionShape3D.new()
		csn.shape = shape
		sb.add_child(csn)
		root.add_child(sb)

# ------------------------------------------------------------ street furniture (v0.7)
# Hiri: "roads and surroundings look very empty, India me divider hota". Every
# arterial gets a painted black-and-yellow median with bushes and double-arm
# lamp posts; footpaths get electric poles, bins, hawker carts, paan kiosks and
# bus shelters. All of it is one vertex-coloured mesh per chunk (1 draw call).

const C_SOIL := Color(0.29, 0.23, 0.17, 0.0)    # alpha 0 = striped kerb sides
const C_POLE := Color(0.55, 0.56, 0.55)
const C_LAMP := Color(1, 1, 1, 0.5)             # alpha 0.5 = lamp head
const STALL_COLS := ["#c0392b", "#e67e22", "#2a7fba", "#2e9e5b", "#8e44ad", "#d4a017", "#1f6f8b"]
const KIOSK_COLS := ["#2e7d4f", "#b03a2e", "#1f5f99", "#c9822b", "#6b3fa0"]

func _street_st(key: Vector2i) -> SurfaceTool:
	if not street_surfaces.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		street_surfaces[key] = st
	return street_surfaces[key]

## A coloured box into the chunk's street mesh; solid ones also collide.
## Street furniture lives in small 150 m tiles that fade out at ~260 m, so a
## phone only ever draws the few tiles around the player. Solid pieces go into
## one merged collision shape per tile (not a node per pole).
func _fbox(_key: Vector2i, centre: Vector3, size: Vector3, rot_y: float, col: Color, solid: bool = false) -> void:
	var tk := Vector2i(floori(centre.x / 150.0), floori(centre.z / 150.0))
	var st := _street_st(tk)
	st.set_color(col)
	_add_box_to(st, centre, size, rot_y, true)
	if solid:
		if not street_solids.has(tk):
			street_solids[tk] = PackedVector3Array()
		var b := Basis(Vector3.UP, rot_y)
		var h := size * 0.5
		var cs: Array[Vector3] = []
		for sx in [-1, 1]:
			for sy in [-1, 1]:
				for sz in [-1, 1]:
					cs.append(centre + b * Vector3(h.x * sx, h.y * sy, h.z * sz))
		var faces: PackedVector3Array = street_solids[tk]
		for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
			faces.append_array([cs[f[0]], cs[f[1]], cs[f[2]], cs[f[0]], cs[f[2]], cs[f[3]]])
		street_solids[tk] = faces

func _street_furniture(pa: Vector3, dir: Vector3, left: Vector3, w: float, s0: float, s1: float, key: Vector2i, edge_idx: int = -1) -> void:
	var rot := atan2(dir.x, dir.z)
	var sw := graph.sidewalk_w
	var arterial := w > 12.0
	# median: painted kerb, bushes on top, lamp posts
	if arterial and s1 - s0 > 30.0:
		# stop well short of junctions so turning cars never clip the nose
		var m0 := s0 + 11.0
		var m1 := s1 - 11.0
		var a := m0
		while a < m1:
			# split the median round story spots so nothing sits on them
			var b := minf(a + 24.0, m1)
			var mid := pa + dir * ((a + b) * 0.5)
			if _furn_free(mid, (b - a) * 0.5) and not _point_hits_other_road(mid, edge_idx, 1.5):
				_fbox(key, mid + Vector3(0, 0.135, 0), Vector3(1.3, 0.18, b - a), rot, C_SOIL, true)
				var u := a + 1.2
				while u < b - 1.0:
					_chunk(key)["bushes"].append(pa + dir * u + Vector3(0, 0.23, 0))
					u += 2.4
			a = b
		var lp := m0 + 10.0
		while lp < m1 - 6.0:
			var p := pa + dir * lp
			if _furn_free(p, 2.0) and not _point_hits_other_road(p, edge_idx, 1.5):
				_fbox(key, p + Vector3(0, 4.2, 0), Vector3(0.2, 8.0, 0.2), rot, C_POLE, true)
				_fbox(key, p + Vector3(0, 8.1, 0), Vector3(3.6, 0.12, 0.14), rot, C_POLE)
				for sd: float in [1.0, -1.0]:
					_fbox(key, p + left * sd * 1.85 + Vector3(0, 7.98, 0), Vector3(0.38, 0.16, 0.75), rot, C_LAMP)
			lp += 36.0
	# footpaths, both sides
	for side: float in [1.0, -1.0]:
		var u := s0 + sw + 5.0
		var since_pole := rng.randf_range(0.0, 30.0)
		while u < s1 - sw - 5.0:
			var base := pa + dir * u
			var kerb := base + left * side * (w * 0.5 + 0.4)
			var behind := base + left * side * (w * 0.5 + sw + 1.0)
			if _point_hits_other_road(behind, edge_idx, 2.0):
				u += 9.0
				continue
			since_pole += 9.0
			if not arterial and since_pole > 34.0 and _furn_free(kerb, 1.0) and not _point_hits_other_road(kerb, edge_idx, 1.5):
				since_pole = 0.0
				# concrete electric pole with a crossbar and insulators
				_fbox(key, kerb + Vector3(0, 4.5, 0), Vector3(0.24, 9.0, 0.24), rot, Color(0.62, 0.6, 0.56), true)
				_fbox(key, kerb + Vector3(0, 8.4, 0), Vector3(1.8, 0.12, 0.12), rot, Color(0.25, 0.25, 0.25))
				if rng.randf() < 0.25:
					_fbox(key, kerb + Vector3(0, 5.2, 0) + left * side * 0.3, Vector3(0.6, 0.9, 0.5), rot, Color(0.35, 0.38, 0.36))
			var r := rng.randf()
			if r < 0.07 and _furn_free(kerb, 1.0):
				# municipal dustbin at the kerb
				_fbox(key, kerb + Vector3(0, 0.5, 0), Vector3(0.6, 0.9, 0.6), rot, Color("#2f6f3e") if rng.randf() < 0.5 else Color("#2b5d9c"), true)
			elif r < 0.07 + (0.05 if arterial else 0.0) and _furn_free(behind, 3.0):
				# bus shelter: roof, posts, bench and an ad panel at the back
				var back := behind + left * side * 0.7
				_fbox(key, behind + Vector3(0, 2.6, 0), Vector3(1.9, 0.12, 4.2), rot, Color("#c63b2b"))
				for e: float in [-1.9, 1.9]:
					_fbox(key, back + dir * e + Vector3(0, 1.3, 0), Vector3(0.1, 2.6, 0.1), rot, C_POLE)
				_fbox(key, back + Vector3(0, 1.4, 0), Vector3(0.06, 1.6, 3.6), rot, Color(str(KIOSK_COLS[rng.randi() % KIOSK_COLS.size()])).lightened(0.2))
				_fbox(key, behind + Vector3(0, 0.45, 0), Vector3(0.5, 0.1, 3.0), rot, Color(0.4, 0.42, 0.45), true)
			elif r < 0.30 and _furn_free(behind, 2.0):
				# hawker cart under a coloured canopy, goods on top
				var canopy := Color(str(STALL_COLS[rng.randi() % STALL_COLS.size()]))
				_fbox(key, behind + Vector3(0, 0.55, 0), Vector3(1.1, 0.8, 1.9), rot, Color("#7a5a3a"), true)
				_fbox(key, behind + Vector3(0, 1.6, 0), Vector3(0.06, 2.1, 0.06), rot, C_POLE)
				_fbox(key, behind + Vector3(0, 2.6, 0), Vector3(2.0, 0.08, 2.4), rot, canopy)
				for k in 3:
					_fbox(key, behind + dir * (k - 1) * 0.55 + Vector3(0, 1.08, 0), Vector3(0.45, 0.25, 0.45), rot,
						Color.from_hsv(rng.randf(), 0.6, 0.85))
			elif r < 0.38 and _furn_free(behind, 2.0):
				# paan / tea kiosk with a striped awning
				var kc := Color(str(KIOSK_COLS[rng.randi() % KIOSK_COLS.size()]))
				_fbox(key, behind + left * side * 0.2 + Vector3(0, 1.2, 0), Vector3(1.4, 2.4, 1.8), rot, kc, true)
				_fbox(key, behind - left * side * 0.45 + Vector3(0, 2.3, 0), Vector3(0.9, 0.06, 2.0), rot, kc.lightened(0.35))
				_fbox(key, behind - left * side * 0.52 + Vector3(0, 1.15, 0), Vector3(0.05, 0.9, 1.6), rot, Color(0.15, 0.12, 0.1))
				_fbox(key, behind + left * side * 0.2 + Vector3(0, 2.75, 0), Vector3(1.5, 0.5, 2.0), rot, Color.from_hsv(rng.randf(), 0.75, 0.95))
			u += 9.0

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
		chunks[key] = {"buildings": [], "tanks": [], "trees": [], "boxes": [], "hoardings": [], "bushes": []}
	return chunks[key]

func _road_half(col_index: int, is_row: bool) -> float:
	var every := int(layout.get("arterial_every", 4))
	var art := (col_index % every) == 0
	return (graph.arterial_w if art else graph.local_w) * 0.5

func _build_blocks() -> void:
	if _osm_mode:
		_build_osm_blocks()
		return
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

func _build_osm_blocks() -> void:
	const PLOT_STEP := 68.0
	var z0 := 10.0
	while z0 > graph.north_z + 10.0:
		var z1 := maxf(z0 - PLOT_STEP, graph.north_z + 10.0)
		var coastal_edge := maxf(graph.coast_x(z0), graph.coast_x(z1)) + 34.0
		var east_lim := minf(graph.east_x(z0), graph.east_x(z1)) - 26.0
		var x0 := coastal_edge
		while x0 < east_lim - 18.0:
			var x1 := minf(x0 + PLOT_STEP, east_lim)
			if x1 - x0 > 18.0 and z0 - z1 > 18.0:
				_fill_block(Rect2(Vector2(x0, z1), Vector2(x1 - x0, z0 - z1)))
			x0 += PLOT_STEP
		z0 = z1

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
				_fill_open_lot(lot, zone, palette)
				continue
			var gap := rng.randf_range(1.5, 4.0)
			var fp := lot.grow(-gap)
			if fp.size.x < 6.0 or fp.size.y < 6.0:
				continue
			if _is_blocked(fp):
				# a story spot or prop sits on part of this lot: build on the
				# free quarters instead of leaving the whole plot bare (v0.7)
				var hx := fp.size.x * 0.5
				var hz := fp.size.y * 0.5
				for q in [Rect2(fp.position, Vector2(hx, hz)), Rect2(fp.position + Vector2(hx, 0), Vector2(hx, hz)),
						Rect2(fp.position + Vector2(0, hz), Vector2(hx, hz)), Rect2(fp.position + Vector2(hx, hz), Vector2(hx, hz))]:
					var qf: Rect2 = (q as Rect2).grow(-1.0)
					if qf.size.x < 7.0 or qf.size.y < 7.0 or _is_blocked(qf.grow(3.0)):
						continue
					if not graph.is_land(qf.position.x, qf.position.y) or not graph.is_land(qf.end.x, qf.end.y):
						continue
					var qc := qf.get_center()
					_add_building(Vector3(qc.x, 0, qc.y), Vector3(qf.size.x, rng.randf_range(4.0, 9.0), qf.size.y),
						Color(str(palette[rng.randi() % palette.size()])), _pick_style(zone.get("styles", {}), 8.0))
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

## An empty plot no longer stays bare paving (Hiri, v0.7): it becomes a walled
## compound with trees and a low house, a row of one-storey shops, a cluster
## of basti homes, or a dusty parking ground ringed by trees.
func _fill_open_lot(lot: Rect2, zone: Dictionary, palette: Array) -> void:
	var fp := lot.grow(-2.0)
	if fp.size.x < 10.0 or fp.size.y < 10.0 or _is_blocked(fp):
		return
	if not graph.is_land(fp.position.x, fp.position.y) or not graph.is_land(fp.end.x, fp.end.y):
		return
	var c := Vector3(fp.get_center().x, 0, fp.get_center().y)
	var key := _chunk_key(c)
	var col := Color(str(palette[rng.randi() % palette.size()]))
	var styles: Dictionary = zone.get("styles", {})
	var r := rng.randf()
	if r < 0.35:
		# walled compound: 2 m wall with a gate gap, trees and a low bungalow
		var wall := Color(0.82, 0.78, 0.7).lerp(col, 0.4)
		var h := 2.0
		var gate := rng.randf_range(-fp.size.x * 0.25, fp.size.x * 0.25)
		for zs: float in [fp.position.y, fp.end.y]:
			if zs == fp.end.y:
				var l1 := (gate - 2.5) - (-fp.size.x * 0.5)
				var l2 := fp.size.x * 0.5 - (gate + 2.5)
				_fbox(key, Vector3(fp.position.x + l1 * 0.5, h * 0.5, zs), Vector3(l1, h, 0.3), 0.0, wall, true)
				_fbox(key, Vector3(fp.end.x - l2 * 0.5, h * 0.5, zs), Vector3(l2, h, 0.3), 0.0, wall, true)
				for gx: float in [gate - 2.5, gate + 2.5]:
					_fbox(key, Vector3(c.x + gx, 1.3, zs), Vector3(0.5, 2.6, 0.5), 0.0, wall.darkened(0.15), true)
			else:
				_fbox(key, Vector3(c.x, h * 0.5, zs), Vector3(fp.size.x, h, 0.3), 0.0, wall, true)
		for xs: float in [fp.position.x, fp.end.x]:
			_fbox(key, Vector3(xs, h * 0.5, c.z), Vector3(0.3, h, fp.size.y), 0.0, wall, true)
		var bw := minf(fp.size.x * 0.5, 16.0)
		var bd := minf(fp.size.y * 0.45, 12.0)
		_add_building(c + Vector3(0, 0, -fp.size.y * 0.15), Vector3(bw, rng.randf_range(4.0, 7.5), bd), col, 1)
		for i in int(clampf(fp.size.x * fp.size.y / 300.0, 2.0, 7.0)):
			var tp := Vector3(rng.randf_range(fp.position.x + 2.5, fp.end.x - 2.5), 0, fp.end.y - rng.randf_range(2.5, fp.size.y * 0.3))
			_add_tree(tp)
	elif r < 0.6:
		# a row of one-storey shops with shutters, facing the longer street side
		var n := maxi(2, int(fp.size.x / 7.0))
		var sw2 := fp.size.x / n
		var depth := minf(9.0, fp.size.y * 0.5)
		for i in n:
			var p := Vector3(fp.position.x + sw2 * (i + 0.5), 0, fp.end.y - depth * 0.5)
			_add_building(p, Vector3(sw2 - 0.3, rng.randf_range(3.6, 4.6), depth), col.lerp(Color(str(palette[rng.randi() % palette.size()])), 0.5), 1)
		if fp.size.y > depth + 8.0:
			_add_tree(Vector3(c.x, 0, fp.position.y + 4.0))
	elif r < 0.8 and styles.has("basti") or r < 0.72:
		# basti cluster: small homes at odd angles-free grid, tin and tarp roofs
		var cells := 0
		var y0 := fp.position.y
		while y0 < fp.end.y - 4.0:
			var x0 := fp.position.x
			while x0 < fp.end.x - 4.0:
				var wq := minf(rng.randf_range(4.5, 7.0), fp.end.x - x0)
				var dq := minf(rng.randf_range(4.5, 7.0), fp.end.y - y0)
				if wq > 3.5 and dq > 3.5 and rng.randf() < 0.85:
					_add_building(Vector3(x0 + wq * 0.5, 0, y0 + dq * 0.5), Vector3(wq - 0.8, rng.randf_range(2.8, 5.5), dq - 0.8),
						Color(str(palette[rng.randi() % palette.size()])).darkened(rng.randf_range(0.0, 0.2)), 3)
					cells += 1
				x0 += wq
			y0 += rng.randf_range(4.5, 7.0)
	else:
		# dusty parking ground ringed by trees, a watchman's cabin at the gate
		_fbox(key, c + Vector3(0, 0.06, 0), Vector3(fp.size.x, 0.04, fp.size.y), 0.0, Color(0.56, 0.47, 0.36))
		var t := 0.0
		while t < fp.size.x:
			_add_tree(Vector3(fp.position.x + t, 0, fp.position.y + 1.5))
			t += 9.0
		_fbox(key, Vector3(fp.end.x - 2.0, 1.2, fp.end.y - 2.0), Vector3(2.2, 2.4, 2.2), 0.0, Color(0.85, 0.8, 0.6), true)
		_fbox(key, Vector3(fp.end.x - 2.0, 2.5, fp.end.y - 2.0), Vector3(2.8, 0.15, 2.8), 0.0, Color(0.3, 0.35, 0.4))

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
	var bush := SphereMesh.new()
	bush.radius = 0.45
	bush.height = 0.7
	bush.radial_segments = 6
	bush.rings = 3
	bush.material = MeshKit.mat("#3d6e33")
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
		var bu: Array = ch["bushes"]
		if bu.size() > 0:
			var mb := MultiMesh.new()
			mb.transform_format = MultiMesh.TRANSFORM_3D
			mb.mesh = bush
			mb.instance_count = bu.size()
			for i in bu.size():
				var bs2 := rng.randf_range(0.8, 1.2)
				mb.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(bs2, bs2 * 0.8, bs2)), bu[i] + Vector3(0, 0.35, 0)))
			var mib := MultiMeshInstance3D.new()
			mib.multimesh = mb
			mib.visibility_range_end = vis_range * 0.5
			mib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mib)
		var bx: Array = ch["boxes"]
		if bx.size() > 0:
			# one merged trimesh per chunk instead of a node per building
			# (v0.7: thousands fewer nodes on phones)
			var body := StaticBody3D.new()
			body.name = "Collision"
			holder.add_child(body)
			var faces := PackedVector3Array()
			for b in bx:
				var bb := Basis(Vector3.UP, float(b[2]) if b.size() > 2 else 0.0)
				var h: Vector3 = (b[1] as Vector3) * 0.5
				var cc: Vector3 = b[0]
				var cs: Array[Vector3] = []
				for sx in [-1, 1]:
					for sy in [-1, 1]:
						for sz in [-1, 1]:
							cs.append(cc + bb * Vector3(h.x * sx, h.y * sy, h.z * sz))
				for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
					faces.append_array([cs[f[0]], cs[f[1]], cs[f[2]], cs[f[0]], cs[f[2]], cs[f[3]]])
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			shape.backface_collision = true
			var csn := CollisionShape3D.new()
			csn.shape = shape
			body.add_child(csn)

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
				# a real Mumbai maidan (v0.7): darker grass, iron railing with
				# gates, a ring of big trees, crossing footpaths, cricket pitches
				# with stumps, benches and lamp posts (was a bare green sheet)
				var g := MeshKit.box(n, Vector3(rect.size.x, 0.1, rect.size.y), Vector3(0, 0.06, 0), "#4f7a3a")
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				g.material_override = paving("#3c6a2c", "#365f27", Vector2(5.0, 5.0), 0.7)
				var key := _chunk_key(c)
				var hx := rect.size.x * 0.5
				var hz := rect.size.y * 0.5
				var rail := Color(0.12, 0.13, 0.12)
				for sd: float in [1.0, -1.0]:
					for along: float in [0.0, 1.0]:
						var gate_gap := 4.0
						var half := (hx if along == 0.0 else hz)
						for seg: float in [-1.0, 1.0]:
							var ln := half - gate_gap
							var mid := seg * (gate_gap + ln * 0.5)
							var pc := c + (Vector3(mid, 0.55, sd * hz) if along == 0.0 else Vector3(sd * hx, 0.55, mid))
							var sz := Vector3(ln, 1.1, 0.12) if along == 0.0 else Vector3(0.12, 1.1, ln)
							_fbox(key, pc, sz, 0.0, rail, true)
				# crossing paths
				var path := Color(0.86, 0.78, 0.62)
				_fbox(key, c + Vector3(0, 0.13, 0), Vector3(3.0, 0.04, rect.size.y - 1.0), 0.0, path)
				_fbox(key, c + Vector3(0, 0.13, 0), Vector3(rect.size.x - 1.0, 0.04, 3.0), 0.0, path)
				# cricket pitches with stumps in the four quarters
				for qx: float in [-0.32, -0.16, 0.16, 0.32]:
					for qz: float in [-0.3, -0.12, 0.12, 0.3]:
						if rng.randf() < 0.35:
							continue
						var pc2 := c + Vector3(rect.size.x * qx, 0, rect.size.y * qz)
						_fbox(key, pc2 + Vector3(0, 0.12, 0), Vector3(3.0, 0.03, 20.0), 0.0, Color(0.82, 0.72, 0.52))
						for end: float in [-9.5, 9.5]:
							for st: float in [-0.12, 0.0, 0.12]:
								_fbox(key, pc2 + Vector3(st, 0.5, end), Vector3(0.04, 0.72, 0.04), 0.0, Color(0.92, 0.88, 0.75))
				# big shade trees all round the edge, benches and lamps inside
				var t := -hx + 6.0
				while t < hx - 4.0:
					for sd2: float in [1.0, -1.0]:
						_add_tree_now(n, Vector3(t, 0, sd2 * (hz - 5.0)))
					t += 14.0
				t = -hz + 20.0
				while t < hz - 18.0:
					for sd3: float in [1.0, -1.0]:
						_add_tree_now(n, Vector3(sd3 * (hx - 5.0), 0, t))
					t += 14.0
				for k in 10:
					var tcl := Vector3(rng.randf_range(-hx + 15.0, hx - 15.0), 0, rng.randf_range(-hz + 15.0, hz - 15.0))
					if absf(tcl.x) > 8.0 and absf(tcl.z) > 8.0:
						for m in 3:
							_add_tree_now(n, tcl + Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6)))
				for k in 8:
					var bp := c + Vector3(rng.randf_range(-hx + 10.0, hx - 10.0), 0, (hz - 10.0) * (1.0 if k % 2 == 0 else -1.0))
					_fbox(key, bp + Vector3(0, 0.45, 0), Vector3(2.0, 0.1, 0.55), 0.0, Color(0.45, 0.3, 0.2), true)
					_fbox(key, bp + Vector3(0, 0.75, 0.25 * (1.0 if bp.z < c.z else -1.0)), Vector3(2.0, 0.5, 0.08), 0.0, Color(0.45, 0.3, 0.2))
				for lx: float in [-0.35, 0.35]:
					for lz: float in [-0.35, 0.35]:
						var lp2 := c + Vector3(rect.size.x * lx, 0, 0) + Vector3(0, 0, rect.size.y * lz * 0.02)
						_fbox(key, lp2 + Vector3(2.0, 2.5, 0), Vector3(0.14, 5.0, 0.14), 0.0, C_POLE, true)
						_fbox(key, lp2 + Vector3(2.0, 5.0, 0), Vector3(0.4, 0.2, 0.4), 0.0, C_LAMP)
			"towers":
				for i in 3:
					var h := 70.0 + i * 18.0
					var p := Vector3((i - 1) * rect.size.x * 0.3, h * 0.5, (i % 2) * 20.0 - 10.0)
					_facade_box(n, Vector3(36, h, 36), p - Vector3(0, h * 0.5, 0), Color(col), 0)
					_static(n, Vector3(36, h, 36), p)
			"glass_towers":
				# Chapter 3 BKC Corporate Park: 3 sleek curtain-wall towers + plaza + batched glass/light bands (phone-light)
				var plaza := MeshKit.box(n, Vector3(rect.size.x * 0.86, 0.25, rect.size.y * 0.86), Vector3(0, 0.125, 0), "#c6c0b2")
				plaza.material_override = MeshKit.mat("#c6c0b2", false, 0.45)
				var pool := MeshKit.box(n, Vector3(26, 0.32, 10), Vector3(0, 0.18, 42), "#2f7898")
				pool.material_override = MeshKit.mat("#2f7898", false, 0.1)
				var band_xf: Array[Transform3D] = []
				var bollard_xf: Array[Transform3D] = []
				var tower_specs := [
					{"pos": Vector3(-56, 0, -28), "sz": Vector3(34, 86, 34), "tint": "#2c5672", "brand": "SETIYA FINCORP"},
					{"pos": Vector3(0, 0, -48),   "sz": Vector3(40, 114, 40), "tint": "#336888", "brand": "FOX HOLDINGS · GOLD CIRCLE"},
					{"pos": Vector3(58, 0, -24),  "sz": Vector3(34, 78, 34), "tint": "#264c64", "brand": "BKC TRADE CENTRE"},
				]
				for spec: Dictionary in tower_specs:
					var tp: Vector3 = spec["pos"]
					var tsz: Vector3 = spec["sz"]
					# marble lobby podium + dark glass tower body
					MeshKit.box(n, Vector3(tsz.x + 8.0, 7.0, tsz.z + 8.0), tp + Vector3(0, 3.5, 0), "#dcd5c4")
					var glass := MeshKit.box(n, tsz, tp + Vector3(0, tsz.y * 0.5, 0), str(spec["tint"]))
					glass.material_override = MeshKit.mat(str(spec["tint"]), false, 0.15)
					_static(n, Vector3(tsz.x + 6.0, tsz.y, tsz.z + 6.0), tp + Vector3(0, tsz.y * 0.5, 0))
					# batched horizontal glowing office glass floors (1 MultiMesh for all 3 towers)
					var floors := int(tsz.y / 6.0)
					for fl in range(2, floors):
						band_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(tsz.x + 0.4, 1.4, tsz.z + 0.4)), tp + Vector3(0, fl * 6.0, 0)))
					var sign_b := MeshKit.label(n, str(spec["brand"]), tp + Vector3(0, 8.8, tsz.z * 0.5 + 4.3), 110, Color(0.95, 0.85, 0.45))
					sign_b.billboard = BaseMaterial3D.BILLBOARD_DISABLED
					sign_b.double_sided = false
				MeshKit.multi_box(n, Vector3.ONE, "#8fd6f4", band_xf, true, 0.2)
				# plaza promenade bollards batched in one MultiMesh
				for bi in range(-4, 5):
					bollard_xf.append(Transform3D(Basis.IDENTITY, Vector3(bi * 14.0, 0.55, 58.0)))
				MeshKit.multi_cyl(n, 0.22, 1.1, "#444c54", bollard_xf, 0.35, 8)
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
				for lx: float in [-0.95, 0.95]:   # legs: a bench never floats
					MeshKit.box(n, Vector3(0.1, 0.45, 0.5), Vector3(lx, 0.22, 0.05), "#3a3a3a")
			"taxi_stand":
				MeshKit.box(n, Vector3(0.15, 3.2, 0.15), Vector3(0, 1.6, 0), "#333333")
				MeshKit.box(n, Vector3(1.6, 0.7, 0.1), Vector3(0, 3.1, 0), "#f2c81a")
				for face: float in [1.0, -1.0]:
					var tl := MeshKit.label(n, "TAXI", Vector3(0, 3.1, face * 0.06), 60, Color.BLACK)
					tl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
					tl.double_sided = false
					tl.outline_size = 0
					tl.rotation.y = 0.0 if face > 0.0 else PI
			"fight_ring":
				# Lower Parel: underground ring in an empty godown yard (M14)
				MeshKit.box(n, Vector3(24, 0.02, 24), Vector3(0, 0.01, 0), "#5a5048")
				MeshKit.box(n, Vector3(7.4, 0.03, 7.4), Vector3(0, 0.025, 0), "#7a2a24")
				for cx: float in [-3.6, 3.6]:
					for cz: float in [-3.6, 3.6]:
						MeshKit.cyl(n, 0.09, 1.5, Vector3(cx, 0.75, cz), "#c9c9c9")
				for hgt: float in [0.55, 0.9, 1.25]:
					var rc := "#c0392b" if hgt != 0.9 else "#ecf0f1"
					for sgn: float in [-1.0, 1.0]:
						MeshKit.box(n, Vector3(7.2, 0.04, 0.04), Vector3(0, hgt, sgn * 3.6), rc)
						MeshKit.box(n, Vector3(0.04, 0.04, 7.2), Vector3(sgn * 3.6, hgt, 0), rc)
				# godown wall on one side, crates, floodlights on poles
				MeshKit.box(n, Vector3(22, 6, 0.4), Vector3(0, 3, -11.5), "#6b6258")
				MeshKit.static_box(n, Vector3(22, 6, 0.4), Vector3(0, 3, -11.5))
				for i in 5:
					MeshKit.box(n, Vector3(1.1, 1.1, 1.1), Vector3(-9.0 + i * 1.2, 0.55, -10.4), "#8a6a40")
				MeshKit.static_box(n, Vector3(6.0, 1.1, 1.1), Vector3(-6.6, 0.55, -10.4))
				for lx: float in [-6.5, 6.5]:
					MeshKit.cyl(n, 0.08, 6.0, Vector3(lx, 3.0, -6.5), "#333333")
					var lamp := MeshKit.box(n, Vector3(0.8, 0.4, 0.4), Vector3(lx, 6.0, -6.3), "#fff4d0")
					lamp.material_override = MeshKit.mat("#fff4d0", true)
				var fl := SpotLight3D.new()
				fl.position = Vector3(0, 7.5, -5.0)
				fl.rotation_degrees = Vector3(-65, 0, 0)
				fl.spot_range = 16.0
				fl.spot_angle = 45.0
				fl.light_energy = 3.0
				fl.light_color = Color(1.0, 0.92, 0.75)
				n.add_child(fl)
			"gully_ground":
				# Matunga: dusty gully-cricket ground in a gap between buildings (M10)
				MeshKit.box(n, Vector3(30, 0.02, 30), Vector3(0, 0.01, 0), "#8a7458")
				MeshKit.box(n, Vector3(2.4, 0.025, 18), Vector3(0, 0.02, 0), "#a48a64")
				for ez: float in [-8.5, 8.5]:
					for sx: float in [-0.14, 0.0, 0.14]:
						MeshKit.cyl(n, 0.025, 0.72, Vector3(sx, 0.36, ez), "#e8dcc0")
				MeshKit.box(n, Vector3(0.2, 0.9, 0.2), Vector3(9, 0.45, -12), "#7a3a2a")
				MeshKit.box(n, Vector3(6, 2.2, 0.3), Vector3(-10, 1.1, -14.5), "#b0a090")
				MeshKit.static_box(n, Vector3(6, 2.2, 0.3), Vector3(-10, 1.1, -14.5))
				PropKit.inst(n, "plastic_chair", Vector3(-8, 0, -12), 0.4)
				PropKit.inst(n, "plastic_chair", Vector3(-6.8, 0, -12.4), -0.3)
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
			"dairy_yard":
				# Chapter 3 Mazgaon: Bhainsa Don's Iron Horns dairy compound (batched MultiMesh props)
				MeshKit.box(n, Vector3(34, 0.08, 30), Vector3(0, 0.04, 0), "#6b6860")
				# galvanized corrugated tin shed at the back
				MeshKit.box(n, Vector3(18, 0.25, 9), Vector3(0, 4.4, -10), "#7b848c")
				MeshKit.box(n, Vector3(18, 4.4, 0.35), Vector3(0, 2.2, -14.4), "#5b625a")
				MeshKit.static_box(n, Vector3(18, 4.4, 0.4), Vector3(0, 2.2, -14.4))
				var post_xf: Array[Transform3D] = []
				for px: float in [-8.6, 0.0, 8.6]:
					for pz: float in [-14.0, -5.8]:
						post_xf.append(Transform3D(Basis.IDENTITY, Vector3(px, 2.2, pz)))
				# perimeter fence posts
				for fx: float in [-16.0, -10.0, -4.0, 4.0, 10.0, 16.0]:
					post_xf.append(Transform3D(Basis.IDENTITY, Vector3(fx, 1.0, 14.5)))
				MeshKit.multi_box(n, Vector3(0.24, 2.0, 0.24), "#464d52", post_xf, false, 0.55)
				# stainless steel milk vats + cans batched into 1 MultiMesh draw call
				var vat_xf: Array[Transform3D] = []
				for vi in 4:
					vat_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 2.2, 1.6)), Vector3(-6.0 + vi * 4.0, 1.1, -10.0)))
				for ci in 6:
					vat_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.45, 0.75, 0.45)), Vector3(-11.0 + (ci % 3) * 1.1, 0.38, -2.0 + int(ci / 3) * 1.2)))
				MeshKit.multi_cyl(n, 0.5, 1.0, "#cad2d8", vat_xf, 0.22, 10)
				# stacked dairy crates batched
				var crate_xf: Array[Transform3D] = []
				for bx: float in [-13.0, 11.5]:
					for k in 4:
						crate_xf.append(Transform3D(Basis.IDENTITY, Vector3(bx + (k % 2) * 1.0, 0.45 + int(k / 2) * 0.85, 4.0)))
				MeshKit.multi_box(n, Vector3(0.9, 0.8, 0.9), "#2f6b3e", crate_xf, false, 0.65)
				var sign_d := MeshKit.label(n, "BHAINSA DAIRY · IRON HORNS", Vector3(0, 5.2, -5.4), 105, Color(0.55, 0.95, 0.55))
				sign_d.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				sign_d.double_sided = false
				label = ""
			"black_claw_yard":
				# Chapter 4 Worli: Kala Don & Bagha's Black Claw warehouse compound (batched MultiMesh)
				MeshKit.box(n, Vector3(34, 0.08, 30), Vector3(0, 0.04, 0), "#3f434a")
				MeshKit.box(n, Vector3(18, 5.2, 0.4), Vector3(0, 2.6, -14.5), "#1b1d22")
				MeshKit.static_box(n, Vector3(18, 5.2, 0.4), Vector3(0, 2.6, -14.5))
				MeshKit.box(n, Vector3(18, 0.28, 8.5), Vector3(0, 5.3, -10.5), "#262a31")
				var post_c: Array[Transform3D] = []
				for px: float in [-8.6, 0.0, 8.6]:
					post_c.append(Transform3D(Basis.IDENTITY, Vector3(px, 2.6, -6.4)))
				for fx: float in [-16.0, -9.0, 9.0, 16.0]:
					post_c.append(Transform3D(Basis.IDENTITY, Vector3(fx, 1.1, 14.5)))
				MeshKit.multi_box(n, Vector3(0.28, 2.2, 0.28), "#14161a", post_c, false, 0.45)
				var cont_xf: Array[Transform3D] = [
					Transform3D(Basis.IDENTITY, Vector3(-11.5, 1.4, -7.0)),
					Transform3D(Basis.IDENTITY, Vector3(11.5, 1.4, -7.0)),
					Transform3D(Basis.IDENTITY, Vector3(-11.5, 1.4, 3.5)),
					Transform3D(Basis.IDENTITY, Vector3(11.5, 4.2, -7.0)),
				]
				MeshKit.multi_box(n, Vector3(2.8, 2.8, 6.2), "#1e242c", cont_xf, false, 0.6)
				for cx: float in [-11.5, 11.5]:
					MeshKit.static_box(n, Vector3(2.8, 2.8, 6.2), Vector3(cx, 1.4, -7.0))
				MeshKit.static_box(n, Vector3(2.8, 2.8, 6.2), Vector3(-11.5, 1.4, 3.5))
				var sign_c := MeshKit.label(n, "BLACK CLAW · WORLI YARD", Vector3(0, 5.9, -6.2), 105, Color(0.92, 0.34, 0.28))
				sign_c.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				sign_c.double_sided = false
				label = ""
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

## flip = wind faces clockwise as seen from outside (Godot's front face), so
## a cull_back material shows the outside (street furniture, v0.7).
func _add_box_to(st: SurfaceTool, centre: Vector3, size: Vector3, rot_y: float, flip: bool = false) -> void:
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
		for v in ([a, c, bb, a, d, c] if flip else [a, bb, c, a, c, d]):
			st.set_normal(nrm)
			st.add_vertex(v)

static func _safe_up(dir: Vector3) -> Vector3:
	return Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
