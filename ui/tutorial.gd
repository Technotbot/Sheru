class_name TutorialOverlay
extends Control
## Contextual first-play tutorial cards (v0.9): move, run, fight, enter car,
## phone, map, missions. Non-blocking, skippable, persisted in GameState.evidence_flags.

var world: Node
var _cards: Array = []
var _panel: PanelContainer
var _head_l: Label
var _title_l: Label
var _body_l: Label
var _skip_b: Button
var _skip_all_b: Button
var _active_id := ""
var _start_pos := Vector3.ZERO
var _moved_dist := 0.0
var _near_veh_hinted := false
var _cooldown := 1.0

func setup(w: Node) -> void:
	world = w
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_cards()
	_build()
	Events.mission_started.connect(_on_mission_started)
	Events.player_entered_vehicle.connect(_on_entered_vehicle)
	Events.phone_toggled.connect(_on_phone_toggled)
	Events.combat_hit.connect(_on_combat_hit)
	Settings.changed.connect(_on_settings_changed)
	if world and world.get("player"):
		_start_pos = (world.get("player") as Node3D).global_position

func _load_cards() -> void:
	var raw: Dictionary = Registry._read_json("res://data/tutorial.json")
	var arr: Variant = raw.get("cards", [])
	_cards = arr as Array if typeof(arr) == TYPE_ARRAY else []

func _build() -> void:
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.1, 0.90)
	sb.border_color = Color(1.0, 0.8, 0.3, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", sb)
	UIKit.place(_panel, Control.PRESET_CENTER_TOP, Vector2(-240, 158), Vector2(480, 175))
	_panel.visible = false
	add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)

	_head_l = UIKit.label(UIKit.t("tut.header"), 13, UIKit.GOLD, 2)
	v.add_child(_head_l)
	_title_l = UIKit.label("", 20, UIKit.CREAM, 4)
	v.add_child(_title_l)
	_body_l = UIKit.label("", 16, Color(0.88, 0.9, 0.94), 2)
	_body_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body_l)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)

	_skip_all_b = UIKit.button(UIKit.t("tut.skip_all"), skip_all)
	_skip_all_b.custom_minimum_size = Vector2(140, 38)
	_skip_all_b.focus_mode = Control.FOCUS_NONE
	_skip_all_b.add_theme_font_size_override("font_size", 14)
	row.add_child(_skip_all_b)

	_skip_b = UIKit.button(UIKit.t("tut.skip"), dismiss_current)
	_skip_b.custom_minimum_size = Vector2(160, 38)
	_skip_b.focus_mode = Control.FOCUS_NONE
	_skip_b.add_theme_font_size_override("font_size", 14)
	row.add_child(_skip_b)

func _seen_list() -> Array:
	var raw: Variant = GameState.evidence_flags.get("tutorial_seen", [])
	if typeof(raw) == TYPE_ARRAY:
		return raw as Array
	return []

func is_seen(id: String) -> bool:
	return _seen_list().has(id)

func mark_seen(id: String) -> void:
	var arr: Array = _seen_list().duplicate()
	if not arr.has(id):
		arr.append(id)
		GameState.evidence_flags["tutorial_seen"] = arr

func is_disabled() -> bool:
	return bool(GameState.evidence_flags.get("tutorial_disabled", false))

func dismiss_current() -> void:
	if _active_id != "":
		mark_seen(_active_id)
		_active_id = ""
	if _panel:
		_panel.visible = false
	_cooldown = 1.2

func skip_all() -> void:
	for c_v: Variant in _cards:
		if typeof(c_v) == TYPE_DICTIONARY:
			mark_seen(str((c_v as Dictionary).get("id", "")))
	GameState.evidence_flags["tutorial_disabled"] = true
	_active_id = ""
	if _panel:
		_panel.visible = false

func show_card(id: String) -> bool:
	if is_disabled() or is_seen(id) or _active_id == id:
		return false
	for c_v: Variant in _cards:
		if typeof(c_v) != TYPE_DICTIONARY:
			continue
		var c: Dictionary = c_v as Dictionary
		if str(c.get("id", "")) == id:
			_active_id = id
			_render_active(c)
			_panel.visible = true
			return true
	return false

func _find_card(id: String) -> Dictionary:
	for c_v: Variant in _cards:
		if typeof(c_v) == TYPE_DICTIONARY and str((c_v as Dictionary).get("id", "")) == id:
			return c_v as Dictionary
	return {}

func _render_active(c: Dictionary) -> void:
	if c.is_empty():
		return
	_head_l.text = UIKit.t("tut.header")
	_title_l.text = UIKit.t(str(c.get("title_key", "")))
	_body_l.text = UIKit.t(str(c.get("body_key", "")))
	_skip_all_b.text = UIKit.t("tut.skip_all")
	_skip_b.text = UIKit.t("tut.skip")

func _on_settings_changed(k: String, _v: Variant) -> void:
	if k == "ui_language" and _active_id != "":
		_render_active(_find_card(_active_id))

func _process(delta: float) -> void:
	if is_disabled() or world == null or not is_instance_valid(world):
		if _panel:
			_panel.visible = false
		return
	var cs: Variant = world.get("cutscenes")
	var hud: Node = world.get("hud") as Node
	var hidden_ctx: bool = (cs != null and bool(cs.get("playing"))) or (hud != null and hud.has_method("is_phone_open") and bool(hud.call("is_phone_open")))
	if _panel:
		_panel.visible = (_active_id != "") and not hidden_ctx

	var p: Node3D = world.get("player") as Node3D
	if p == null or not bool(p.get("controls_enabled")):
		return
	if _cooldown > 0.0:
		_cooldown -= delta
		return

	# Track player movement to transition naturally from Move -> Run -> Phone -> Map -> Missions
	if _start_pos != Vector3.ZERO:
		_moved_dist = maxf(_moved_dist, p.global_position.distance_to(_start_pos))
	else:
		_start_pos = p.global_position

	if _active_id == "move" and _moved_dist > 5.0:
		dismiss_current()
		show_card("run")
		return
	if _active_id == "run" and Input.is_action_pressed("sprint"):
		dismiss_current()
		return
	if _active_id == "map" and hud and hud.get("world_map") and (hud.get("world_map") as Control).visible:
		dismiss_current()
		return
	if _active_id != "":
		return

	if not is_seen("move"):
		show_card("move")
	elif not is_seen("run") and _moved_dist > 5.0:
		show_card("run")
	elif not is_seen("vehicle") and not _near_veh_hinted:
		for v: Variant in get_tree().get_nodes_in_group("vehicle"):
			if v is Node3D and (v as Node3D).global_position.distance_to(p.global_position) < 9.0:
				_near_veh_hinted = true
				show_card("vehicle")
				return
	elif not is_seen("fight") and is_seen("run") and Missions.active_id != "":
		show_card("fight")
	elif not is_seen("phone") and is_seen("run") and _moved_dist > 14.0:
		show_card("phone")
	elif not is_seen("map") and is_seen("phone"):
		show_card("map")
	elif not is_seen("missions") and is_seen("map"):
		show_card("missions")

func _on_mission_started(_id: String) -> void:
	if _active_id == "missions":
		dismiss_current()
	elif not is_seen("fight"):
		show_card("fight")

func _on_entered_vehicle(_v: Node) -> void:
	if _active_id == "vehicle":
		dismiss_current()

func _on_phone_toggled(is_open: bool) -> void:
	if is_open and _active_id == "phone":
		dismiss_current()

func _on_combat_hit(_target: Node, _dmg: float, attacker: Node) -> void:
	if world and attacker == world.get("player") and _active_id == "fight":
		dismiss_current()
