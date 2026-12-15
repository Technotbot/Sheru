class_name Minimap
extends Control
## Round radar drawn from the road graph (cheap: no second camera).
## Rotates with the camera (or north-up, per settings), player arrow,
## coloured blips for markers, police and contacts.

var world: Node
var radius_m := 220.0
var full_map := false
var rotate_with_camera := true
var _t := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_t += delta
	if _t > 0.05:
		_t = 0.0
		queue_redraw()

func _draw() -> void:
	if world == null or world.player == null:
		return
	var g: RoadGraph = world.graph
	var p: Player = world.player
	var focus: Vector3 = p.vehicle.global_position if p.vehicle else p.global_position
	var sz := size
	var c := sz * 0.5
	var r := minf(sz.x, sz.y) * 0.5
	var rad := radius_m if not full_map else 4600.0
	if full_map:
		focus = Vector3(1200, 0, -4200)
	var scale := r / rad
	# rotate so the camera's view direction points up (GTA-style radar)
	var rot := 0.0
	if rotate_with_camera and not full_map and world.camera_rig and world.camera_rig.cam:
		var f: Vector3 = -world.camera_rig.cam.global_basis.z
		if Vector2(f.x, f.z).length() > 0.01:
			rot = -PI * 0.5 - atan2(f.z, f.x)
	if full_map:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.1, 0.12, 0.14, 0.95))
	else:
		draw_circle(c, r, Color(0.13, 0.15, 0.17, 0.85))
	# sea (west of coast) as a tint strip
	var to_px := func(v: Vector3) -> Vector2:
		return c + (Vector2(v.x - focus.x, v.z - focus.z) * scale).rotated(rot)
	var pts := PackedVector2Array()
	var z := focus.z + rad
	while z > focus.z - rad:
		pts.append(to_px.call(Vector3(g.coast_x(z), 0, z)))
		z -= 60.0
	if pts.size() > 1:
		draw_polyline(pts, Color(0.3, 0.55, 0.7, 0.9), 3.0)
	# gang turf: each area tinted in its owner's colour (v0.6)
	for tid: String in Registry.turfs.keys():
		var tr: Array = Registry.turfs[tid].get("rect", [0, 0, 0, 0])
		var tc := Vector3((float(tr[0]) + float(tr[2])) * 0.5, 0, (float(tr[1]) + float(tr[3])) * 0.5)
		if not full_map and tc.distance_to(focus) > rad + 1200.0:
			continue
		var owner := str(GameState.turf_owner.get(tid, ""))
		var fcol := Color(str(Registry.factions.get(owner, {}).get("color", "#666666")))
		fcol.a = 0.22
		var poly := PackedVector2Array([to_px.call(Vector3(tr[0], 0, tr[1])), to_px.call(Vector3(tr[2], 0, tr[1])), to_px.call(Vector3(tr[2], 0, tr[3])), to_px.call(Vector3(tr[0], 0, tr[3]))])
		if full_map:
			draw_colored_polygon(poly, fcol)
		else:
			# clip the turf to the round minimap (clamping corners can make a
			# degenerate polygon that fails to triangulate)
			var disc := PackedVector2Array()
			for k in 32:
				disc.append(c + Vector2.from_angle(TAU * k / 32.0) * r)
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, disc):
				if piece.size() >= 3:
					draw_colored_polygon(piece, fcol)
	for e in g.edges:
		var a: Vector3 = g.nodes[e[0]]
		var b: Vector3 = g.nodes[e[1]]
		if not full_map and (a.distance_to(focus) > rad * 1.5 and b.distance_to(focus) > rad * 1.5):
			continue
		var pa: Vector2 = to_px.call(a)
		var pb: Vector2 = to_px.call(b)
		if not full_map and (pa.distance_to(c) > r and pb.distance_to(c) > r):
			continue
		var w := 3.0 if e[2] > 12.0 else 1.6
		draw_line(_clip(pa, c, r), _clip(pb, c, r), Color(0.75, 0.75, 0.72, 0.85) if e[2] > 12.0 else Color(0.55, 0.55, 0.55, 0.7), w)
	# markers
	for id in world.markers.keys():
		var m: Dictionary = world.markers[id]
		var col: Color = Color(ObjectiveMarker.COLORS.get(m["kind"], "#ffcc33"))
		var mp: Vector2 = to_px.call(m["pos"])
		if mp.distance_to(c) > r - 6 and not full_map:
			mp = c + (mp - c).normalized() * (r - 6)
		draw_circle(mp, 7.0 if m["kind"] in ["mission", "job"] else 5.5, col)
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v.ai is PoliceDriver:
			var vp: Vector2 = to_px.call(v.global_position)
			if vp.distance_to(c) < r:
				draw_circle(vp, 4.0, Color(0.3, 0.5, 1.0) if int(_t * 100) % 2 == 0 else Color(1, 0.2, 0.2))
	# place names on the full map (the city itself carries no floating labels)
	if full_map:
		for lm in Registry.layout.get("landmarks", []):
			var lr: Array = lm["rect"]
			var lp: Vector2 = to_px.call(Vector3((float(lr[0]) + float(lr[2])) * 0.5, 0, (float(lr[1]) + float(lr[3])) * 0.5))
			draw_circle(lp, 4.0, Color(1, 0.9, 0.6))
			draw_string(get_theme_default_font(), lp + Vector2(7, 5), str(lm.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.95, 0.8))
	# player arrow
	var pp: Vector2 = to_px.call(focus)
	var yaw: float = (p.vehicle.global_rotation.y if p.vehicle else p.rotation.y)
	var fwd := Vector2(-sin(yaw), -cos(yaw)).rotated(rot)
	var side := Vector2(fwd.y, -fwd.x)
	draw_colored_polygon(PackedVector2Array([pp + fwd * 10, pp - fwd * 6 + side * 6, pp - fwd * 6 - side * 6]), Color(1, 0.95, 0.6))
	if not full_map:
		draw_arc(c, r, 0, TAU, 48, Color(1, 0.8, 0.3, 0.8), 2.0)
		var npos := c + Vector2(0, -(r - 12)).rotated(rot)
		draw_string(get_theme_default_font(), npos + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.9, 0.6))

func _clip(p: Vector2, c: Vector2, r: float) -> Vector2:
	if full_map or p.distance_to(c) <= r:
		return p
	return c + (p - c).normalized() * r
