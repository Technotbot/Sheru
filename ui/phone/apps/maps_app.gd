class_name MapsApp
extends Control
## Phone Maps app: opens the full city map and lists nearby chai stalls, garages,
## hospitals, and police chowkis from Registry anchors; tap sets GPS waypoint.

var _phone: Node
var _filter := "all"
var _list: VBoxContainer
var _wp_btn: Button

func open(phone: Node) -> void:
	_phone = phone
	theme = UIKit.theme()
	_build()
	_refresh()

func close() -> void:
	pass

func _world() -> Node:
	if _phone and _phone.get("world") != null:
		return _phone.get("world") as Node
	return Missions.world

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#111b28")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	col.add_child(UIKit.label("Mumbai Maps", 24, UIKit.GOLD, 3))

	var top_btns := HBoxContainer.new()
	top_btns.add_theme_constant_override("separation", 8)
	col.add_child(top_btns)

	var full_btn := UIKit.button("🗺 Poora Map", _open_full_map)
	full_btn.custom_minimum_size = Vector2(180, 48)
	full_btn.focus_mode = Control.FOCUS_NONE
	full_btn.add_theme_font_size_override("font_size", 16)
	top_btns.add_child(full_btn)

	_wp_btn = UIKit.button("✖ GPS Band", _clear_wp)
	_wp_btn.custom_minimum_size = Vector2(130, 48)
	_wp_btn.focus_mode = Control.FOCUS_NONE
	_wp_btn.add_theme_font_size_override("font_size", 15)
	top_btns.add_child(_wp_btn)

	var tabs := GridContainer.new()
	tabs.columns = 3
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	col.add_child(tabs)
	for spec: Array in [["all", "Sab"], ["chai", "Chai"], ["garage", "Garage"], ["hospital", "Hospital"], ["chowki", "Chowki"]]:
		var cat: String = str(spec[0])
		var tb := UIKit.button(str(spec[1]), func():
			_filter = cat
			_refresh())
		tb.custom_minimum_size = Vector2(96, 40)
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 14)
		tabs.add_child(tb)

	col.add_child(UIKit.label("Aas-paas (tap karke GPS lagao):", 14, UIKit.CREAM, 1))

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	sc.add_child(_list)

func _open_full_map() -> void:
	var w: Node = _world()
	if w and w.get("hud") and (w.get("hud") as Node).has_method("toggle_full_map"):
		(w.get("hud") as Node).call("toggle_full_map")

func _clear_wp() -> void:
	var w: Node = _world()
	if w and w.get("hud") and w.hud.get("minimap"):
		(w.hud.minimap as Minimap).clear_waypoint()
		Events.toast.emit("GPS rasta hata diya.")
	_refresh()

func _nearby_entries() -> Array:
	var out: Array = []
	for aid: String in Registry.anchors.keys():
		var an: Dictionary = Registry.anchors[aid]
		var kind: String = str(an.get("kind", ""))
		var cat := ""
		if kind == "hospital":
			cat = "hospital"
		elif kind == "police_station":
			cat = "chowki"
		elif kind == "shop":
			cat = "chai"
		elif aid == "MAHIM_GARAGE" or aid == "GARAGE_JOB_CAR" or kind == "safehouse":
			cat = "garage"
		if cat == "":
			continue
		if _filter != "all" and cat != _filter:
			continue
		out.append({
			"id": aid,
			"cat": cat,
			"label": str(an.get("label", aid)),
			"pos": an["pos"] as Vector3,
		})
	return out

func _refresh() -> void:
	var w: Node = _world()
	if _wp_btn:
		_wp_btn.visible = w != null and (w.get("markers") as Dictionary).has("waypoint")
	for ch in _list.get_children():
		ch.queue_free()

	var ppos := Vector3.ZERO
	if w and w.get("player"):
		ppos = (w.get("player") as Node3D).global_position

	var items: Array = _nearby_entries()
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["pos"] as Vector3).distance_to(ppos) < (b["pos"] as Vector3).distance_to(ppos))

	var cat_icons := {"chai": "☕", "garage": "🔧", "hospital": "🏥", "chowki": "🚓"}
	for item_v: Variant in items:
		var item: Dictionary = item_v as Dictionary
		var d: float = (item["pos"] as Vector3).distance_to(ppos)
		var dist_str: String = ("%d m" % int(round(d))) if d < 1000.0 else ("%.1f km" % (d / 1000.0))
		var icon: String = str(cat_icons.get(str(item["cat"]), "📍"))
		var text: String = "%s %s  (%s)" % [icon, str(item["label"]), dist_str]
		var target_pos: Vector3 = item["pos"] as Vector3
		var target_lbl: String = str(item["label"])
		var btn := UIKit.button(text, func(): _set_wp(target_pos, target_lbl))
		btn.custom_minimum_size = Vector2(300, 52)
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 15)
		_list.add_child(btn)

func _set_wp(pos: Vector3, label: String) -> void:
	var w: Node = _world()
	if w and w.get("hud") and w.hud.get("minimap"):
		(w.hud.minimap as Minimap).set_waypoint(pos)
		Events.toast.emit("📍 GPS: " + label)
	_refresh()
