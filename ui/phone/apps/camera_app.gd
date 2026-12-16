class_name CameraApp
extends Control
## SheruOS Camera app (v0.8): Photo mode (free orbit, HUD hidden, 3 ColorRect
## shader filters) and Selfie mode (camera in front of Sheru in chashma pose).
## Saves PNGs to user://photos/ and unlocks matching data/theory_board.json clues.

const PHOTO_DIR := "user://photos"

const FILTERS := [
	{"id": "normal", "name": "Normal"},
	{"id": "gold", "name": "Mumbai Gold"},
	{"id": "noir", "name": "Noir"},
	{"id": "monsoon", "name": "Monsoon"},
]

const CLUE_SPOTS := [
	{"anchor": "BOLI_HALL_EXT", "flag": "clue_sultan", "title": "Naqaabposh 'S'"},
	{"anchor": "MARINE_DRIVE_BREAKUP", "flag": "clue_meera_car", "title": "Meera ki gaadi"},
	{"anchor": "MARINE_DRIVE_TAXI_STAND", "flag": "clue_meter_card", "title": "Taxi 47 meter card"},
	{"anchor": "DADAR_STATION", "flag": "clue_black_car", "title": "Kaali gaadi"},
	{"anchor": "DADAR_SHELTER", "flag": "clue_two_cups", "title": "Do cup chai"},
	{"anchor": "MAHIM_DHABA", "flag": "clue_sandu_call", "title": "Sandu ka dhaba"},
	{"anchor": "CHINTU_SHOP", "flag": "clue_photos", "title": "Chintu studio"},
	{"anchor": "RAJA_SPOT", "flag": "clue_raja_debt", "title": "Raja ka gully"},
	{"anchor": "MATUNGA_RACE_END", "flag": "clue_black_paw", "title": "Kaala panja"},
	{"anchor": "DHARAVI_SHOP", "flag": "clue_asha_abba", "title": "Asha Tai ki dukaan"},
	{"anchor": "COURIER_OFFICE", "flag": "clue_panther_car", "title": "Panther ka courier"},
	{"anchor": "RING_LOWER_PAREL", "flag": "clue_panther_photo", "title": "Panther ki raat"},
	{"anchor": "MAHIM_GARAGE", "flag": "clue_sandu_taken", "title": "Paw print garage"},
	{"anchor": "DHARAVI_FINAL", "flag": "clue_47_zinda", "title": "47 wala zinda hai"},
]

const FILTER_SHADER := """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform int filter_id = 0;

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	vec2 d = SCREEN_UV - vec2(0.5);
	float vig = clamp(1.0 - dot(d, d) * 0.65, 0.45, 1.0);
	if (filter_id == 1) {
		// Mumbai Gold: warm amber highlights and soft contrast
		vec3 warm = vec3(c.r * 1.14 + 0.04, c.g * 1.04 + 0.02, c.b * 0.84);
		c = mix(c, warm * vig, 0.85);
	} else if (filter_id == 2) {
		// Noir: punchy monochrome with vignette
		float luma = dot(c, vec3(0.299, 0.587, 0.114));
		float mono = clamp((luma - 0.5) * 1.32 + 0.5, 0.0, 1.0);
		c = vec3(mono) * vig;
	} else if (filter_id == 3) {
		// Monsoon: cool slate-teal shadows
		vec3 cool = vec3(c.r * 0.82, c.g * 0.98 + 0.02, c.b * 1.18 + 0.04);
		c = mix(c, cool * vig, 0.82);
	}
	COLOR = vec4(c, 1.0);
}
"""

var _phone: Node
var _filter_idx := 0
var _status_label: Label
var _list_box: VBoxContainer
var _filter_btns: Array[Button] = []

var viewfinder_active := false
var _mode := "photo"   # "photo" or "selfie"
var _layer: CanvasLayer
var _filter_rect: ColorRect
var _vf_ui: Control
var _mode_label: Label
var _vf_filter_btn: Button
var _photo_cam: Camera3D
var _orbit_yaw := 0.0
var _orbit_pitch := 0.18
var _orbit_dist := 4.4
var _dragging := false
var _prev_pose := "stand"
var _capturing := false

func open(phone: Node) -> void:
	_phone = phone
	_build_launcher()

func close() -> void:
	_exit_viewfinder()

func on_back() -> bool:
	if viewfinder_active:
		_exit_viewfinder()
		_refresh_launcher()
		return true
	return false

func _build_launcher() -> void:
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 10)
	add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	v.add_child(UIKit.label("📷 Sheru Cam", 22, UIKit.GOLD, 0))
	_status_label = UIKit.label("", 15, Color(0.84, 0.88, 0.94), 0)
	v.add_child(_status_label)

	var photo_btn := UIKit.button("📷 Photo Mode (Free Orbit)", func(): _enter_viewfinder("photo"))
	photo_btn.custom_minimum_size = Vector2(310, 50)
	photo_btn.focus_mode = Control.FOCUS_NONE
	photo_btn.add_theme_font_size_override("font_size", 17)
	v.add_child(photo_btn)

	var selfie_btn := UIKit.button("🤳 Selfie Mode (Chashma)", func(): _enter_viewfinder("selfie"))
	selfie_btn.custom_minimum_size = Vector2(310, 50)
	selfie_btn.focus_mode = Control.FOCUS_NONE
	selfie_btn.add_theme_font_size_override("font_size", 17)
	v.add_child(selfie_btn)

	v.add_child(UIKit.label("FILTER", 14, UIKit.GOLD, 0))
	var fgrid := GridContainer.new()
	fgrid.columns = 2
	fgrid.add_theme_constant_override("h_separation", 8)
	fgrid.add_theme_constant_override("v_separation", 8)
	v.add_child(fgrid)
	_filter_btns.clear()
	for i in FILTERS.size():
		var f: Dictionary = FILTERS[i] as Dictionary
		var idx := i
		var b := UIKit.button(str(f.get("name", "")), func():
			_filter_idx = idx
			_refresh_filter_buttons())
		b.custom_minimum_size = Vector2(150, 42)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		fgrid.add_child(b)
		_filter_btns.append(b)

	v.add_child(UIKit.label("RECENT PHOTOS (user://photos/)", 14, UIKit.GOLD, 0))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	sc.add_child(_list_box)

	_refresh_filter_buttons()
	_refresh_launcher()

func _refresh_filter_buttons() -> void:
	for i in _filter_btns.size():
		var b: Button = _filter_btns[i]
		var f: Dictionary = FILTERS[i] as Dictionary
		var nm: String = str(f.get("name", ""))
		b.text = ("✓ " + nm) if i == _filter_idx else nm
		b.modulate = Color(1.0, 0.92, 0.65) if i == _filter_idx else Color.WHITE

func _refresh_launcher() -> void:
	var files: PackedStringArray = _list_photos()
	_status_label.text = "%d photos saved • Story spots pe clue milte hain" % files.size()
	for c in _list_box.get_children():
		c.queue_free()
	if files.is_empty():
		var empty := UIKit.label("Abhi koi photo nahi li. Photo ya Selfie mode kholo!", 15, Color(0.7, 0.72, 0.76), 0)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(empty)
		return
	var shown := 0
	for i in range(files.size() - 1, -1, -1):
		if shown >= 8:
			break
		var l := UIKit.label("🖼  %s" % files[i], 14, UIKit.CREAM, 0)
		_list_box.add_child(l)
		shown += 1

func _list_photos() -> PackedStringArray:
	var d := DirAccess.open(PHOTO_DIR)
	if d == null:
		return PackedStringArray()
	var out := PackedStringArray()
	for f: String in d.get_files():
		if f.ends_with(".png"):
			out.append(f)
	out.sort()
	return out

# ------------------------------------------------------------------ viewfinder

func _world() -> Node:
	if _phone and _phone.get("world"):
		return _phone.get("world") as Node
	return Missions.world

func _enter_viewfinder(mode: String) -> void:
	var w := _world()
	if w == null or w.get("player") == null or w.get("hud") == null:
		Events.toast.emit("Camera sirf Mumbai world mein chalta hai")
		return
	_mode = mode
	viewfinder_active = true
	var p: Node3D = w.get("player") as Node3D
	var hud: Node = w.get("hud") as Node
	var rig: Node = w.get("camera_rig") as Node

	hud.call("set_hud_visible", false)
	if _phone and _phone.has_method("set_frame_hidden"):
		_phone.call("set_frame_hidden", true)

	p.set("controls_enabled", false)
	if rig:
		rig.set("cinematic", true)

	var rot_y: float = p.rotation.y
	if mode == "selfie":
		_orbit_yaw = rot_y + PI
		_orbit_pitch = 0.08
		_orbit_dist = 2.05
		if p.get("vehicle") == null and p.get("model"):
			var cm: Node = p.get("model") as Node
			_prev_pose = str(cm.get("pose"))
			cm.set("pose", "chashma")
			if cm.has_method("set_glasses"):
				cm.call("set_glasses", true)
	else:
		_orbit_yaw = rot_y
		_orbit_pitch = 0.22
		_orbit_dist = 4.6

	_photo_cam = Camera3D.new()
	_photo_cam.fov = 52.0 if mode == "selfie" else 62.0
	w.add_child(_photo_cam)
	_photo_cam.make_current()
	_update_camera_transform()

	_build_viewfinder_ui(hud)

func _build_viewfinder_ui(hud: Node) -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 45
	hud.add_child(_layer)

	_filter_rect = ColorRect.new()
	_filter_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_filter_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = FILTER_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_filter_rect.material = mat
	_layer.add_child(_filter_rect)

	var drag_area := Control.new()
	drag_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drag_area.mouse_filter = Control.MOUSE_FILTER_STOP
	drag_area.gui_input.connect(_on_viewfinder_input)
	_layer.add_child(drag_area)

	_vf_ui = Control.new()
	_vf_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vf_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_vf_ui)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	UIKit.place(top_bar, Control.PRESET_TOP_WIDE, Vector2(20, 18), Vector2(-20, 74))
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vf_ui.add_child(top_bar)

	var back_b := UIKit.button("◀ Wapas", func():
		_exit_viewfinder()
		_refresh_launcher())
	back_b.custom_minimum_size = Vector2(130, 50)
	back_b.focus_mode = Control.FOCUS_NONE
	top_bar.add_child(back_b)

	_mode_label = UIKit.label("", 18, UIKit.GOLD, 4)
	_mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_bar.add_child(_mode_label)

	var switch_b := UIKit.button("🔄 Switch", _toggle_mode)
	switch_b.custom_minimum_size = Vector2(130, 50)
	switch_b.focus_mode = Control.FOCUS_NONE
	top_bar.add_child(switch_b)

	_vf_filter_btn = UIKit.button("Filter", _cycle_filter)
	_vf_filter_btn.custom_minimum_size = Vector2(180, 50)
	_vf_filter_btn.focus_mode = Control.FOCUS_NONE
	top_bar.add_child(_vf_filter_btn)

	var bottom_bar := HBoxContainer.new()
	bottom_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_bar.add_theme_constant_override("separation", 16)
	UIKit.place(bottom_bar, Control.PRESET_CENTER_BOTTOM, Vector2(-240, -96), Vector2(480, 72))
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vf_ui.add_child(bottom_bar)

	var zin := UIKit.button("+", func(): _adjust_zoom(-0.6))
	zin.custom_minimum_size = Vector2(64, 56)
	zin.focus_mode = Control.FOCUS_NONE
	bottom_bar.add_child(zin)

	var snap := UIKit.button("📸 Khichik!", _take_photo)
	snap.custom_minimum_size = Vector2(190, 62)
	snap.focus_mode = Control.FOCUS_NONE
	snap.add_theme_font_size_override("font_size", 22)
	bottom_bar.add_child(snap)

	var zout := UIKit.button("−", func(): _adjust_zoom(0.6))
	zout.custom_minimum_size = Vector2(64, 56)
	zout.focus_mode = Control.FOCUS_NONE
	bottom_bar.add_child(zout)

	_apply_viewfinder_filter()
	_refresh_vf_labels()

func _refresh_vf_labels() -> void:
	if _mode_label:
		_mode_label.text = ("🤳 SELFIE MODE (Chashma)" if _mode == "selfie" else "📷 PHOTO MODE (Drag to orbit)")
	if _vf_filter_btn:
		var f: Dictionary = FILTERS[_filter_idx] as Dictionary
		_vf_filter_btn.text = "🎨 " + str(f.get("name", "Normal"))

func _apply_viewfinder_filter() -> void:
	if _filter_rect == null:
		return
	_filter_rect.visible = _filter_idx > 0
	var mat := _filter_rect.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("filter_id", _filter_idx)

func _cycle_filter() -> void:
	_filter_idx = (_filter_idx + 1) % FILTERS.size()
	_apply_viewfinder_filter()
	_refresh_vf_labels()
	_refresh_filter_buttons()

func _toggle_mode() -> void:
	var target := "photo" if _mode == "selfie" else "selfie"
	_exit_viewfinder()
	_enter_viewfinder(target)

func _adjust_zoom(delta_d: float) -> void:
	_orbit_dist = clampf(_orbit_dist + delta_d, 1.5, 9.0)
	_update_camera_transform()

func _on_viewfinder_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_adjust_zoom(-0.4)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_adjust_zoom(0.4)
	elif e is InputEventMouseMotion and _dragging:
		var mm := e as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * 0.007
		_orbit_pitch = clampf(_orbit_pitch + mm.relative.y * 0.006, -0.35, 1.05)
		_update_camera_transform()
	elif e is InputEventScreenDrag:
		var sd := e as InputEventScreenDrag
		_orbit_yaw -= sd.relative.x * 0.007
		_orbit_pitch = clampf(_orbit_pitch + sd.relative.y * 0.006, -0.35, 1.05)
		_update_camera_transform()

func _update_camera_transform() -> void:
	var w := _world()
	if w == null or _photo_cam == null or not is_instance_valid(_photo_cam):
		return
	var p: Node3D = w.get("player") as Node3D
	if p == null:
		return
	var target: Vector3 = p.global_position + Vector3(0.0, 1.38 if _mode == "selfie" else 1.25, 0.0)
	var cos_p := cos(_orbit_pitch)
	var offset := Vector3(
		sin(_orbit_yaw) * cos_p,
		sin(_orbit_pitch),
		cos(_orbit_yaw) * cos_p
	) * _orbit_dist
	_photo_cam.global_position = target + offset
	_photo_cam.look_at(target, Vector3.UP)

func _take_photo() -> void:
	if _capturing or not viewfinder_active:
		return
	_capturing = true
	var w := _world()
	var hud: Node = w.get("hud") as Node if w else null

	if _vf_ui:
		_vf_ui.visible = false
	await get_tree().process_frame
	await get_tree().process_frame

	DirAccess.make_dir_recursive_absolute(PHOTO_DIR)
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path: String = "%s/sheru_%s_%s.png" % [PHOTO_DIR, _mode, stamp]
	var tex := get_viewport().get_texture()
	if tex:
		var img := tex.get_image()
		if img:
			img.save_png(path)

	if _vf_ui:
		_vf_ui.visible = true
	Audio.play("camera_click", null, -4.0)
	if hud and hud.has_method("flash"):
		hud.call("flash", 0.7)

	var clue_flag: String = _check_story_clue()
	Events.photo_taken.emit(path, clue_flag)
	if clue_flag == "":
		Events.toast.emit("📸 Photo save hua!")
	_capturing = false

func _check_story_clue() -> String:
	var w := _world()
	if w == null or w.get("player") == null:
		return ""
	var p_pos: Vector3 = (w.get("player") as Node3D).global_position
	var best_flag := ""
	var best_title := ""
	var best_d := 28.0
	for spot_v: Variant in CLUE_SPOTS:
		var spot: Dictionary = spot_v as Dictionary
		var aid: String = str(spot.get("anchor", ""))
		var fl: String = str(spot.get("flag", ""))
		if GameState.has_flag(fl):
			continue
		var ap: Vector3 = Registry.anchor_pos(aid)
		if ap == Vector3.ZERO and not Registry.anchors.has(aid):
			continue
		var d: float = Vector2(p_pos.x - ap.x, p_pos.z - ap.z).length()
		if d < best_d:
			best_d = d
			best_flag = fl
			best_title = str(spot.get("title", fl))
	if best_flag != "":
		GameState.set_flag(best_flag)
		Events.toast.emit("📌 Clue photo mili: %s!" % best_title)
	return best_flag

func _exit_viewfinder() -> void:
	if not viewfinder_active:
		return
	viewfinder_active = false
	_capturing = false
	_dragging = false
	var w := _world()
	if w:
		var hud: Node = w.get("hud") as Node
		var rig: Node = w.get("camera_rig") as Node
		var p: Node = w.get("player") as Node
		if is_instance_valid(_photo_cam):
			_photo_cam.queue_free()
		_photo_cam = null
		if rig:
			rig.set("cinematic", false)
			var orig_cam: Camera3D = rig.get("cam") as Camera3D
			if orig_cam:
				orig_cam.make_current()
			if rig.has_method("snap"):
				rig.call("snap")
		if p and is_instance_valid(p):
			p.set("controls_enabled", true)
			if _mode == "selfie" and p.get("model"):
				var cm: Node = p.get("model") as Node
				if str(cm.get("pose")) == "chashma":
					cm.set("pose", _prev_pose if _prev_pose != "" else "stand")
				if not GameState.has_flag("chashma_always") and cm.has_method("set_glasses"):
					cm.call("set_glasses", false)
		if hud and is_instance_valid(hud):
			hud.call("set_hud_visible", true)
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_filter_rect = null
	_vf_ui = null
	if _phone and is_instance_valid(_phone) and _phone.has_method("set_frame_hidden"):
		_phone.call("set_frame_hidden", false)
