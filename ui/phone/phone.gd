class_name PhoneUI
extends Control
## SheruOS in-game smartphone (v0.8): slides up on the right without pausing the
## world, loads apps from data/phone_apps.json, tracks story chat messages and
## unread counts, and provides shared phone state (wallpaper, ringtone, world).

const SCREEN_W := 360.0
const SCREEN_H := 720.0

const WALLPAPERS := [
	{"id": "night", "name": "Mumbai Night", "color": "#121826"},
	{"id": "marine", "name": "Marine Teal", "color": "#122a2e"},
	{"id": "boli", "name": "Boli Maroon", "color": "#2c141c"},
	{"id": "gold", "name": "Saffron Gold", "color": "#2a2112"},
]

const RINGTONES := [
	{"id": "classic", "name": "Classic Chime", "sfx": "bid_ding", "pitch": 1.0},
	{"id": "cash", "name": "Sikka Ping", "sfx": "coin", "pitch": 1.0},
	{"id": "gavel", "name": "Boli Gavel", "sfx": "gavel", "pitch": 1.1},
	{"id": "aura", "name": "Sheru Aura", "sfx": "sheru_slowmo", "pitch": 1.0},
]

var world: Node
var is_open := false
var apps_data: Array = []
var chats_data: Dictionary = {}
var current_app: Control = null
var current_app_id := ""

var _frame: PanelContainer
var _status_clock: Label
var _status_title: Label
var _content_host: Control
var _home: PhoneHomeScreen
var _back_btn: Button
var _tween: Tween
var _pending_context: Variant = null
var _ui_t := 0.0
var _notified_missions: Dictionary = {}

func setup(w: Node) -> void:
	world = w
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_data()
	_build()
	_sync_notified_initial()
	apply_wallpaper()
	refresh_badges()
	Events.mission_completed.connect(_on_mission_completed)

func _load_data() -> void:
	var apps_json: Dictionary = Registry._read_json("res://data/phone_apps.json")
	var raw_apps: Array = apps_json.get("apps", [])
	apps_data = []
	for item: Variant in raw_apps:
		if typeof(item) == TYPE_DICTIONARY:
			apps_data.append(item)
	apps_data.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 999)) < int(b.get("order", 999)))
	chats_data = Registry._read_json("res://data/chats.json")

func _build() -> void:
	_frame = PanelContainer.new()
	_frame.custom_minimum_size = Vector2(SCREEN_W, SCREEN_H)
	_frame.size = Vector2(SCREEN_W, SCREEN_H)
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.06, 0.08, 0.98)
	sb.border_color = Color(0.88, 0.72, 0.3, 0.85)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	_frame.add_theme_stylebox_override("panel", sb)
	UIKit.place(_frame, Control.PRESET_TOP_RIGHT, Vector2(-SCREEN_W - 20.0, SCREEN_H), Vector2(SCREEN_W, SCREEN_H))
	add_child(_frame)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 0)
	_frame.add_child(vbox)

	# Status bar (36 px)
	var top_bar := PanelContainer.new()
	top_bar.custom_minimum_size = Vector2(SCREEN_W, 36)
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.04, 0.04, 0.06, 0.96)
	tsb.content_margin_left = 14
	tsb.content_margin_right = 14
	tsb.content_margin_top = 4
	tsb.content_margin_bottom = 4
	top_bar.add_theme_stylebox_override("panel", tsb)
	vbox.add_child(top_bar)

	var th := HBoxContainer.new()
	top_bar.add_child(th)
	_status_clock = UIKit.label("09:00", 15, UIKit.CREAM, 0)
	th.add_child(_status_clock)
	_status_title = UIKit.label("SHERU OS", 14, UIKit.GOLD, 0)
	_status_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	th.add_child(_status_title)
	var sig := UIKit.label("4G  88%", 14, Color(0.75, 0.9, 0.75), 0)
	th.add_child(sig)

	# Content host (624 px)
	_content_host = Control.new()
	_content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_host.clip_contents = true
	vbox.add_child(_content_host)

	_home = PhoneHomeScreen.new()
	_content_host.add_child(_home)
	_home.set_apps(apps_data)
	_home.app_selected.connect(open_app)

	# Bottom navigation bar (60 px)
	var nav := PanelContainer.new()
	nav.custom_minimum_size = Vector2(SCREEN_W, 60)
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.05, 0.05, 0.07, 0.98)
	nsb.content_margin_left = 10
	nsb.content_margin_right = 10
	nsb.content_margin_top = 4
	nsb.content_margin_bottom = 4
	nav.add_theme_stylebox_override("panel", nsb)
	vbox.add_child(nav)

	var nh := HBoxContainer.new()
	nh.alignment = BoxContainer.ALIGNMENT_CENTER
	nh.add_theme_constant_override("separation", 8)
	nav.add_child(nh)

	_back_btn = _nav_button(UIKit.t("phone.back"), func():
		if not handle_back():
			close_phone())
	nh.add_child(_back_btn)
	nh.add_child(_nav_button(UIKit.t("phone.home"), go_home))
	nh.add_child(_nav_button(UIKit.t("phone.close"), close_phone))

	visible = false

func _nav_button(txt: String, cb: Callable) -> Button:
	var b := UIKit.button(txt, cb)
	b.custom_minimum_size = Vector2(104, 50)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	return b

func _process(delta: float) -> void:
	if not is_open:
		return
	_ui_t -= delta
	if _ui_t <= 0.0:
		_ui_t = 0.5
		if _status_clock:
			_status_clock.text = Clock.clock_text()
		if _home and _home.visible:
			_home.refresh_status(world)

func toggle() -> void:
	if is_open:
		close_phone()
	else:
		open_phone()

func open_phone() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	apply_wallpaper()
	refresh_badges()
	if _home:
		_home.refresh_status(world)
	Audio.play("ui_click", null, -8.0)
	_slide_to(0.0, false)
	Events.phone_toggled.emit(true)

func close_phone() -> void:
	if not is_open:
		return
	is_open = false
	_close_current_app()
	if _home:
		_home.visible = true
	_status_title.text = "SHERU OS"
	Audio.play("ui_back", null, -8.0)
	_slide_to(SCREEN_H, true)
	Events.phone_toggled.emit(false)

func set_frame_hidden(hidden: bool) -> void:
	if _frame:
		_frame.visible = not hidden

func _slide_to(target_y: float, hide_after: bool) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	var dur: float = 0.22 if Settings.motion_ok() else 0.01
	_tween = create_tween()
	_tween.set_ignore_time_scale(true)
	_tween.tween_property(_frame, "offset_top", target_y, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_frame, "offset_bottom", target_y + SCREEN_H, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if hide_after:
		_tween.tween_callback(func():
			if not is_open:
				visible = false)

func open_app(id: String, context: Variant = null) -> void:
	var entry := _find_app(id)
	if entry.is_empty():
		return
	_close_current_app()
	var scr_path: String = str(entry.get("script", ""))
	var scr: Variant = load(scr_path)
	if not (scr is Script):
		push_error("PhoneUI: failed to load app script " + scr_path)
		return
	var inst: Variant = (scr as Script).new()
	if not (inst is Control):
		push_error("PhoneUI: app is not a Control: " + scr_path)
		return
	var app_ctrl: Control = inst as Control
	app_ctrl.theme = UIKit.theme()
	app_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pending_context = context
	_content_host.add_child(app_ctrl)
	current_app = app_ctrl
	current_app_id = id
	if _home:
		_home.visible = false
	_status_title.text = str(entry.get("title", id.capitalize())).to_upper()
	if app_ctrl.has_method("open"):
		app_ctrl.call("open", self)
	_pending_context = null
	Events.phone_app_opened.emit(id)

func consume_context() -> Variant:
	var c: Variant = _pending_context
	_pending_context = null
	return c

func go_home() -> void:
	_close_current_app()
	if _home:
		_home.visible = true
		_home.refresh_status(world)
	_status_title.text = "SHERU OS"
	refresh_badges()

func handle_back() -> bool:
	if current_app != null:
		if current_app.has_method("on_back") and bool(current_app.call("on_back")):
			return true
		go_home()
		return true
	return false

func _close_current_app() -> void:
	if current_app != null and is_instance_valid(current_app):
		if current_app.has_method("close"):
			current_app.call("close")
		current_app.queue_free()
	current_app = null
	current_app_id = ""

func _find_app(id: String) -> Dictionary:
	for entry_v: Variant in apps_data:
		var entry: Dictionary = entry_v as Dictionary
		if str(entry.get("id", "")) == id:
			return entry
	return {}

# ------------------------------------------------------------------ wallpaper & ringtone

func wallpaper_id() -> String:
	return str(GameState.evidence_flags.get("phone_wallpaper", "night"))

func set_wallpaper_id(wid: String) -> void:
	GameState.evidence_flags["phone_wallpaper"] = wid
	apply_wallpaper()

func apply_wallpaper() -> void:
	var wid: String = wallpaper_id()
	var col := Color("#121826")
	for wp_v: Variant in WALLPAPERS:
		var wp: Dictionary = wp_v as Dictionary
		if str(wp.get("id", "")) == wid:
			col = Color(str(wp.get("color", "#121826")))
			break
	if _home:
		_home.set_wallpaper(col)

func ringtone_id() -> String:
	return str(GameState.evidence_flags.get("phone_ringtone", "classic"))

func set_ringtone_id(rid: String) -> void:
	GameState.evidence_flags["phone_ringtone"] = rid

func play_ringtone() -> void:
	var rid: String = ringtone_id()
	for rt_v: Variant in RINGTONES:
		var rt: Dictionary = rt_v as Dictionary
		if str(rt.get("id", "")) == rid:
			var sfx_name: String = str(rt.get("sfx", "bid_ding"))
			var pitch: float = float(rt.get("pitch", 1.0))
			if sfx_name == "sheru_slowmo":
				Music.sting("sheru_slowmo", -6.0)
			else:
				Audio.play(sfx_name, null, -6.0, pitch)
			return
	Audio.play("bid_ding", null, -6.0)

# ------------------------------------------------------------------ chats & badges

func _sync_notified_initial() -> void:
	for mid: Variant in GameState.completed_missions:
		_notified_missions[str(mid)] = true

func _on_mission_completed(id: String) -> void:
	if _notified_missions.has(id):
		return
	_notified_missions[id] = true
	var by_m: Dictionary = chats_data.get("missions", {})
	var msgs: Array = by_m.get(id, [])
	if msgs.is_empty():
		return
	play_ringtone()
	for msg_v: Variant in msgs:
		var msg: Dictionary = msg_v as Dictionary
		var sender: String = str(msg.get("sender", ""))
		var msg_id: String = str(msg.get("id", ""))
		Events.chat_received.emit(sender, msg_id)
	var last_msg: Dictionary = msgs[msgs.size() - 1] as Dictionary
	var disp: String = _sender_name(last_msg)
	Events.toast.emit("📱 Naya message: %s" % disp)
	refresh_badges()

func _sender_name(msg: Dictionary) -> String:
	if msg.has("name") and str(msg["name"]) != "":
		return str(msg["name"])
	var sp: String = str(msg.get("sender", ""))
	return Registry.char_name(sp)

func unlocked_messages() -> Array:
	var out: Array = []
	var by_m: Dictionary = chats_data.get("missions", {})
	for mid: Variant in GameState.completed_missions:
		var key: String = str(mid)
		for msg_v: Variant in by_m.get(key, []):
			if typeof(msg_v) != TYPE_DICTIONARY:
				continue
			var copy: Dictionary = (msg_v as Dictionary).duplicate(true)
			copy["mission_id"] = key
			out.append(copy)
	return out

func _read_set() -> Dictionary:
	var arr: Variant = GameState.evidence_flags.get("phone_read_chats", [])
	var out := {}
	if typeof(arr) == TYPE_ARRAY:
		for x: Variant in (arr as Array):
			out[str(x)] = true
	return out

func is_message_read(msg_id: String) -> bool:
	return _read_set().has(msg_id)

func mark_sender_read(sender_id: String) -> void:
	var read := _read_set()
	var changed := false
	for msg_v: Variant in unlocked_messages():
		var msg: Dictionary = msg_v as Dictionary
		if str(msg.get("sender", "")) == sender_id:
			var mid: String = str(msg.get("id", ""))
			if not read.has(mid):
				read[mid] = true
				changed = true
	if changed:
		GameState.evidence_flags["phone_read_chats"] = read.keys()
		refresh_badges()

func unread_count() -> int:
	var read := _read_set()
	var n := 0
	for msg_v: Variant in unlocked_messages():
		var msg: Dictionary = msg_v as Dictionary
		if not read.has(str(msg.get("id", ""))):
			n += 1
	return n

func refresh_badges() -> void:
	var n: int = unread_count()
	if _home:
		_home.set_badge("chats", n)
	if world and world.get("hud"):
		var h: Node = world.get("hud") as Node
		if h and h.has_method("set_phone_unread"):
			h.call("set_phone_unread", n)
