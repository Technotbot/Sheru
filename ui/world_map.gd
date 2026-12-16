class_name WorldMap
extends Control
## Full-screen city map (v0.7, Hiri: "MAP me dhang se kuch dikh nai raha").
## Land, sea, parks and landmarks, area names, roads drawn by size, gang turf,
## icons with a legend. Drag to pan, pinch / mouse wheel / + - buttons to zoom,
## tap to set a destination (snapped to the nearest road): a purple GPS route
## then leads there on this map and on the radar. The game pauses while open.

const ZMIN := 0.05      # px per metre, whole city on screen
const ZMAX := 2.2       # street level
const SEA := Color(0.16, 0.33, 0.45)
const SEA_DEEP := Color(0.11, 0.24, 0.35)
const LAND := Color(0.86, 0.83, 0.76)
const LAND_EDGE := Color(0.62, 0.58, 0.5)
const BEYOND := Color(0.42, 0.44, 0.4)
const ROAD_BIG := Color(1.0, 0.97, 0.9)
const ROAD_SMALL := Color(0.97, 0.95, 0.92)
const ROAD_EDGE := Color(0.55, 0.52, 0.47)
const ROUTE := Color(0.78, 0.35, 1.0, 0.95)

## Blip kinds: glyph, colour, legend text.
const KINDS := {
	"mission": ["!", "#ffcc33", "Mission"],
	"contact": ["C", "#4fa8ff", "Contact"],
	"job": ["J", "#55dd77", "Kaam (job)"],
	"enemy": ["X", "#ff4444", "Dushman"],
	"save": ["S", "#c77dff", "Save point"],
	"safehouse": ["H", "#ffffff", "Ghar (safehouse)"],
	"store": ["D", "#ff9f43", "Dukaan (shop)"],
	"mall": ["M", "#ff6fae", "Mall"],
	"food": ["F", "#f3c26b", "Chai / khana"],
	"hospital": ["+", "#ff5050", "Hospital"],
	"police": ["P", "#4f7dff", "Police chowki"],
	"tape": ["T", "#e0b050", "Abba ki tape"],
	"waypoint": ["", "#c65bff", "Aapki manzil"],
}

var world: Node
var minimap: Minimap
var center := Vector2(1100, -4300)   # world (x, z) at the screen centre
var zoom := 0.1
var _touches := {}
var _press_pos := Vector2.ZERO
var _dragging := false
var _moved := 0.0
var _pinch_d := 0.0
var _land := PackedVector2Array()
var _north_z := -8400.0
var _was_paused := false
var _legend: PanelContainer
var _hint: Label
var _t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_buttons()

func _build_buttons() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	for spec in [["+", func(): _zoom_at(size * 0.5, 1.6)], ["−", func(): _zoom_at(size * 0.5, 1.0 / 1.6)],
			[UIKit.t("map.near_me"), centre_on_me], [UIKit.t("map.clear_route"), func(): if minimap: minimap.clear_waypoint()],
			[UIKit.t("map.legend"), func(): _legend.visible = not _legend.visible], [UIKit.t("map.close"), close]]:
		var b := UIKit.button(str(spec[0]), spec[1])
		b.custom_minimum_size = Vector2(190, 58)
		b.focus_mode = Control.FOCUS_NONE
		col.add_child(b)
	add_child(col)
	UIKit.place(col, Control.PRESET_TOP_RIGHT, Vector2(-210, 20))
	# legend (bottom-left), built from KINDS so icons and text always match
	_legend = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UIKit.INK
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	_legend.add_theme_stylebox_override("panel", sb)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	for k: String in KINDS.keys():
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(26, 26)
		icon.draw.connect(func(): _draw_blip_on(icon, Vector2(13, 13), k, 1.0))
		grid.add_child(icon)
		grid.add_child(UIKit.label(UIKit.t("map.kind." + k, str(KINDS[k][2])), 17, UIKit.CREAM, 3))
	_legend.add_child(grid)
	add_child(_legend)
	UIKit.place(_legend, Control.PRESET_BOTTOM_LEFT, Vector2(20, -20 - 34 * KINDS.size() - 24))
	_hint = UIKit.label(UIKit.t("map.hint"), 18)
	add_child(_hint)
	UIKit.place(_hint, Control.PRESET_TOP_LEFT, Vector2(24, 18))

func open() -> void:
	if world == null:
		return
	_build_land()
	visible = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	var r := size if size.x > 10 else get_viewport_rect().size
	# start on the player at a zoom that shows the neighbourhood
	zoom = clampf(minf(r.x, r.y) / 2600.0, ZMIN, ZMAX)
	centre_on_me()
	if minimap:
		minimap._update_route()
	queue_redraw()

func close() -> void:
	if not visible:
		return
	visible = false
	_touches.clear()
	get_tree().paused = _was_paused

func centre_on_me() -> void:
	var p := _me()
	center = Vector2(p.x, p.z)
	queue_redraw()

func _me() -> Vector3:
	var pl: Node3D = world.player
	if world.player.vehicle:
		pl = world.player.vehicle
	return pl.global_position

## Land outline: the coastline on the west, the harbour edge on the east, the
## north edge of the playable city.
func _build_land() -> void:
	if not _land.is_empty():
		return
	var g: RoadGraph = world.graph
	_north_z = g.north_z
	var z := 30.0
	while z >= _north_z:
		_land.append(Vector2(g.coast_x(z), z))
		z -= 40.0
	_land.append(Vector2(g.coast_x(_north_z), _north_z))
	_land.append(Vector2(g.east_x(_north_z), _north_z))
	z = _north_z
	while z <= 30.0:
		_land.append(Vector2(g.east_x(z), z))
		z += 40.0

func to_px(w: Vector2) -> Vector2:
	return size * 0.5 + (w - center) * zoom

func to_world(px: Vector2) -> Vector2:
	return center + (px - size * 0.5) / zoom

func _zoom_at(px: Vector2, f: float) -> void:
	var before := to_world(px)
	zoom = clampf(zoom * f, ZMIN, ZMAX)
	center += before - to_world(px)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	# touch (phones): one finger pans, two fingers pinch-zoom, a tap sets the route
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_press_pos = event.position
				_moved = 0.0
			elif _touches.size() == 2:
				var ps: Array = _touches.values()
				_pinch_d = (ps[0] as Vector2).distance_to(ps[1])
				_moved = 999.0   # a pinch is never a tap
		else:
			_touches.erase(event.index)
			if _touches.is_empty() and _moved < 14.0:
				_tap(event.position)
		accept_event()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var ps: Array = _touches.values()
			var d := (ps[0] as Vector2).distance_to(ps[1])
			if _pinch_d > 1.0:
				_zoom_at(((ps[0] as Vector2) + ps[1]) * 0.5, d / _pinch_d)
			_pinch_d = d
		else:
			center -= event.relative / zoom
			_moved += event.relative.length()
			queue_redraw()
		accept_event()
	# mouse (desktop / tests); touch-emulated mouse events are skipped
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(event.position, 1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(event.position, 1.0 / 1.15)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_press_pos = event.position
				_moved = 0.0
			else:
				_dragging = false
				if _moved < 8.0:
					_tap(event.position)
		accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _dragging:
		center -= event.relative / zoom
		_moved += event.relative.length()
		queue_redraw()
		accept_event()

## Tap: set a destination on the nearest road; tap the pin again to clear it.
func _tap(px: Vector2) -> void:
	if minimap == null:
		return
	if world.markers.has("waypoint"):
		var wp: Vector3 = world.markers["waypoint"]["pos"]
		if to_px(Vector2(wp.x, wp.z)).distance_to(px) < 30.0:
			minimap.clear_waypoint()
			queue_redraw()
			return
	var w := to_world(px)
	var g: RoadGraph = world.graph
	if not g.is_land(w.x, w.y):
		Events.toast.emit("Wahan samundar hai 🌊")
		return
	var n := g.nearest_node(Vector3(w.x, 0, w.y))
	if n < 0:
		n = _nearest_node_slow(Vector3(w.x, 0, w.y))
	if n < 0:
		return
	minimap.set_waypoint(g.nodes[n])
	queue_redraw()

func _nearest_node_slow(p: Vector3) -> int:
	var g: RoadGraph = world.graph
	var best := -1
	var bd := INF
	for i in g.nodes.size():
		var d: float = (g.nodes[i] as Vector3).distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	return best

func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _t > 0.1:
		_t = 0.0
		queue_redraw()

func _draw() -> void:
	if world == null or world.player == null:
		return
	var g: RoadGraph = world.graph
	var font := get_theme_default_font()
	var view := Rect2(to_world(Vector2.ZERO), size / zoom)
	draw_rect(Rect2(Vector2.ZERO, size), SEA_DEEP)
	# shallow water band along the coast
	var shallow := PackedVector2Array()
	for q in _land:
		shallow.append(to_px(q + Vector2(-60.0 if q.x < g.east_x(q.y) - 1.0 else 60.0, 0.0)))
	if shallow.size() >= 3:
		draw_colored_polygon(shallow, SEA)
	# the rest of Mumbai north of the playable city (opens in later chapters)
	var nb := PackedVector2Array([to_px(Vector2(g.coast_x(_north_z) - 200.0, _north_z - 3000.0)),
		to_px(Vector2(g.east_x(_north_z) + 600.0, _north_z - 3000.0)),
		to_px(Vector2(g.east_x(_north_z), _north_z)), to_px(Vector2(g.coast_x(_north_z), _north_z))])
	draw_colored_polygon(nb, BEYOND)
	var nl := to_px(Vector2((g.coast_x(_north_z) + g.east_x(_north_z)) * 0.5, _north_z - 260.0))
	_text(font, nl, "BANDRA AUR AAGE · AGLE CHAPTER MEIN", 16, Color(0.9, 0.9, 0.85, 0.8), true)
	# land
	var lp := PackedVector2Array()
	for q in _land:
		lp.append(to_px(q))
	if lp.size() >= 3:
		draw_colored_polygon(lp, LAND)
		var edge := lp.duplicate()
		edge.append(lp[0])
		draw_polyline(edge, LAND_EDGE, 2.0)
	# gang turf tint
	for tid: String in Registry.turfs.keys():
		var tr: Array = Registry.turfs[tid].get("rect", [0, 0, 0, 0])
		var owner := str(GameState.turf_owner.get(tid, ""))
		var fcol := Color(str(Registry.factions.get(owner, {}).get("color", "#666666")))
		var a := to_px(Vector2(float(tr[0]), float(tr[1])))
		var b := to_px(Vector2(float(tr[2]), float(tr[3])))
		var rr := Rect2(a, b - a).abs()
		# clip to land so the tint never sits on the sea
		var poly := PackedVector2Array([rr.position, Vector2(rr.end.x, rr.position.y), rr.end, Vector2(rr.position.x, rr.end.y)])
		fcol.a = 0.2
		var lab_box := Rect2()
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, lp):
			if piece.size() >= 3:
				draw_colored_polygon(piece, fcol)
				var bb := Rect2(piece[0], Vector2.ZERO)
				for q in piece:
					bb = bb.expand(q)
				lab_box = bb if lab_box.size == Vector2.ZERO else lab_box.merge(bb)
		# gang name at the top of the turf, on land
		if zoom > 0.14 and lab_box.size.x > 60.0:
			fcol.a = 0.95
			_text(font, Vector2(lab_box.get_center().x, lab_box.position.y + 18), str(Registry.turfs[tid].get("name", tid)) + " · " + str(Registry.factions.get(owner, {}).get("name", owner)), 13, fcol.darkened(0.35), true)
	# landmarks: parks green, stations, markets, the offices
	for lm in Registry.layout.get("landmarks", []):
		var r: Array = lm["rect"]
		var a := to_px(Vector2(float(r[0]), float(r[1])))
		var b := to_px(Vector2(float(r[2]), float(r[3])))
		var rr := Rect2(a, b - a).abs()
		var lc := Color(str(lm.get("color", "#999999")))
		if str(lm.get("type", "")) == "park":
			lc = Color(0.47, 0.68, 0.38)
		draw_rect(rr, lc)
		draw_rect(rr, lc.darkened(0.3), false, 1.5)
	# roads, outline first then fill, by width
	var edges_big: Array = []
	for e in g.edges:
		var a3: Vector3 = g.nodes[e[0]]
		var b3: Vector3 = g.nodes[e[1]]
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		if not view.grow(60.0).has_point(a) and not view.grow(60.0).has_point(b):
			continue
		var w := maxf(float(e[2]) * zoom, 2.6 if e[2] > 12.0 else 1.2)
		if e[2] > 12.0:
			edges_big.append([a, b, w])
			continue
		draw_line(to_px(a), to_px(b), ROAD_EDGE, w + 1.5)
		draw_line(to_px(a), to_px(b), ROAD_SMALL, w)
	for eb in edges_big:
		draw_line(to_px(eb[0]), to_px(eb[1]), ROAD_EDGE, eb[2] + 2.5)
	for eb in edges_big:
		draw_line(to_px(eb[0]), to_px(eb[1]), ROAD_BIG, eb[2])
	# area names (big, faint) and landmark names
	for zid: String in Registry.zones.keys():
		var zr: Array = Registry.zones[zid].get("rect", [0, 0, 0, 0])
		var zc := (float(zr[1]) + float(zr[3])) * 0.5
		var zx := (g.coast_x(zc) + g.east_x(zc)) * 0.5
		var name := str(Registry.zones[zid].get("name", zid)).to_upper()
		if zoom < 0.09:
			# whole city on screen: the strip is narrow, so names go on the sea
			var fs := 16
			var tw := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var ap := to_px(Vector2(g.coast_x(zc), zc)) + Vector2(-24.0 - tw, 6)
			draw_line(ap + Vector2(tw + 4, -5), ap + Vector2(tw + 22, -5), Color(1, 1, 1, 0.5), 1.5)
			_text(font, ap, name, fs, Color(0.95, 0.93, 0.85, 0.9))
		else:
			_text(font, to_px(Vector2(zx, zc)), name, clampi(int(zoom * 150.0), 16, 30), Color(0.25, 0.22, 0.18, 0.55), true)
	for lm in Registry.layout.get("landmarks", []):
		var r: Array = lm["rect"]
		var mid := to_px(Vector2((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5))
		if zoom > 0.09:
			_text(font, mid + Vector2(0, -12), str(lm.get("label", "")), 14, Color(0.15, 0.13, 0.1), true)
	for aid: String in Registry.anchors.keys():
		var an: Dictionary = Registry.anchors[aid]
		if str(an.get("kind", "")) == "landmark" and zoom > 0.09:
			var ap: Vector3 = an["pos"]
			_text(font, to_px(Vector2(ap.x, ap.z)) + Vector2(0, 18), str(an.get("label", "")), 13, Color(0.2, 0.18, 0.14), true)
	# icons
	for bl in _blips():
		_draw_blip_on(self, to_px(bl[0]), bl[1], 1.0)
	# GPS route
	if minimap and minimap._route.size() > 1:
		var rp := PackedVector2Array()
		for q: Vector3 in minimap._route:
			rp.append(to_px(Vector2(q.x, q.z)))
		draw_polyline(rp, Color(0.25, 0.05, 0.35, 0.8), maxf(6.0, 9.0 * zoom) + 3.0)
		draw_polyline(rp, ROUTE, maxf(6.0, 9.0 * zoom))
	if world.markers.has("waypoint"):
		var wp: Vector3 = world.markers["waypoint"]["pos"]
		_draw_pin(to_px(Vector2(wp.x, wp.z)))
	# the player: a big arrow with a pulsing ring so it is easy to find
	var me := _me()
	var pp := to_px(Vector2(me.x, me.z))
	var pl: Node3D = world.player.vehicle if world.player.vehicle else world.player
	var yaw: float = pl.global_rotation.y
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(fwd.y, -fwd.x)
	var pulse := 16.0 + 6.0 * sin(Time.get_ticks_msec() * 0.006)
	draw_circle(pp, pulse, Color(1, 0.85, 0.3, 0.25))
	draw_colored_polygon(PackedVector2Array([pp + fwd * 16, pp - fwd * 9 + side * 10, pp - fwd * 4, pp - fwd * 9 - side * 10]), Color(0.1, 0.1, 0.1))
	draw_colored_polygon(PackedVector2Array([pp + fwd * 13, pp - fwd * 7 + side * 8, pp - fwd * 3, pp - fwd * 7 - side * 8]), Color(1, 0.9, 0.3))
	# current area under the player, scale bar, north
	var here := _area_name(me)
	_text(font, Vector2(size.x * 0.5, size.y - 26), "Aap yahan hain: " + here, 20, UIKit.CREAM, true, true)
	_scale_bar(font)
	var nc := Vector2(size.x - 250, size.y - 60)
	draw_circle(nc, 22, UIKit.INK)
	draw_colored_polygon(PackedVector2Array([nc + Vector2(0, -16), nc + Vector2(7, 4), nc + Vector2(-7, 4)]), Color(1, 0.35, 0.3))
	_text(font, nc + Vector2(0, 18), "N", 14, UIKit.CREAM, true)

func _area_name(p: Vector3) -> String:
	for tid: String in Registry.turfs.keys():
		var tr: Array = Registry.turfs[tid].get("rect", [0, 0, 0, 0])
		if p.x >= float(tr[0]) and p.x <= float(tr[2]) and p.z >= float(tr[1]) and p.z <= float(tr[3]):
			return str(Registry.turfs[tid].get("name", tid))
	for zid: String in Registry.zones.keys():
		var zr: Array = Registry.zones[zid].get("rect", [0, 0, 0, 0])
		if p.x >= float(zr[0]) and p.x <= float(zr[2]) and p.z >= float(zr[1]) and p.z <= float(zr[3]):
			return str(Registry.zones[zid].get("name", zid))
	return "Mumbai"

func _scale_bar(font: Font) -> void:
	var metres := 100.0
	for m in [100.0, 250.0, 500.0, 1000.0, 2000.0]:
		if m * zoom <= 180.0:
			metres = m
	var px := metres * zoom
	var o := Vector2(size.x - 250 - px - 50, size.y - 40)
	draw_rect(Rect2(o - Vector2(8, 26), Vector2(px + 16, 36)), UIKit.INK)
	draw_line(o, o + Vector2(px, 0), UIKit.CREAM, 3.0)
	draw_line(o, o + Vector2(0, -8), UIKit.CREAM, 2.0)
	draw_line(o + Vector2(px, 0), o + Vector2(px, -8), UIKit.CREAM, 2.0)
	_text(font, o + Vector2(px * 0.5, -8), ("%d m" % int(metres)) if metres < 1000.0 else ("%d km" % int(metres / 1000.0)), 14, UIKit.CREAM, true)

func _draw_pin(p: Vector2) -> void:
	var c := Color("#c65bff")
	draw_colored_polygon(PackedVector2Array([p, p + Vector2(-9, -16), p + Vector2(9, -16)]), c.darkened(0.2))
	draw_circle(p + Vector2(0, -20), 11, c)
	draw_circle(p + Vector2(0, -20), 4, Color.WHITE)

## Everything worth an icon: story markers plus fixed places of the city.
func _blips() -> Array:
	var out: Array = []
	for aid: String in Registry.anchors.keys():
		var an: Dictionary = Registry.anchors[aid]
		var k := str(an.get("kind", ""))
		var ap: Vector3 = an["pos"]
		match k:
			"hospital":
				out.append([Vector2(ap.x, ap.z), "hospital"])
			"police_station":
				out.append([Vector2(ap.x, ap.z), "police"])
			"shop":
				out.append([Vector2(ap.x, ap.z), "food"])
	for hid: String in Registry.safehouses.keys():
		var h: Dictionary = Registry.safehouses[hid]
		if GameState.has_flag(str(h.get("unlock_flag", ""))):
			var hp := Registry.anchor_pos(str(h.get("anchor", "")))
			out.append([Vector2(hp.x, hp.z), "safehouse"])
	for sid: String in Registry.shops_data.get("stores", {}).keys():
		var st: Dictionary = Registry.shops_data["stores"][sid]
		var d: Array = st.get("door", [0, 0])
		out.append([Vector2(float(d[0]), float(d[1])), "mall" if str(st.get("kind", "")) == "mall" else "store"])
	for id in world.markers.keys():
		var m: Dictionary = world.markers[id]
		if m["kind"] == "waypoint":
			continue
		var mp: Vector3 = m["pos"]
		out.append([Vector2(mp.x, mp.z), str(m["kind"]) if KINDS.has(str(m["kind"])) else "mission"])
	return out

func _draw_blip_on(ci: CanvasItem, p: Vector2, kind: String, s: float) -> void:
	var spec: Array = KINDS.get(kind, KINDS["mission"])
	var col := Color(str(spec[1]))
	if kind == "waypoint":
		ci.draw_circle(p, 9 * s, col)
		ci.draw_circle(p, 3.5 * s, Color.WHITE)
		return
	var r := (13.0 if kind == "mission" else 11.0) * s
	ci.draw_circle(p, r + 2.0, Color(0.05, 0.05, 0.05, 0.9))
	ci.draw_circle(p, r, col)
	var f := get_theme_default_font()
	var fs := int(15 * s)
	var ink := Color(0.08, 0.08, 0.1) if col.get_luminance() > 0.5 else Color.WHITE
	var tw := f.get_string_size(str(spec[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, p + Vector2(-tw * 0.5, fs * 0.36), str(spec[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)

func _text(font: Font, p: Vector2, t: String, fs: int, col: Color, centred: bool = false, boxed: bool = false) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var o := p - Vector2(w * 0.5, 0) if centred else p
	if boxed:
		draw_rect(Rect2(o + Vector2(-12, -fs - 4), Vector2(w + 24, fs + 14)), UIKit.INK)
	draw_string_outline(font, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(1, 1, 1, col.a * 0.45) if col.get_luminance() < 0.5 else Color(0, 0, 0, col.a * 0.6))
	draw_string(font, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
