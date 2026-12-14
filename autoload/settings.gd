extends Node
## Player settings and input map. Input actions are defined here in code so the
## control scheme lives in one readable place.

const PATH := "user://settings.json"

var values := {
	"traffic_density": 1.0,      # 0.25 .. 1.5
	"ped_density": 1.0,
	"quality": "auto",           # low / medium / high / auto
	"touch_controls": "auto",    # on / off / auto
	"subtitles": "hinglish",     # hinglish (Roman Hindi) / english / both
	"vibration": true,
	"camera_shake": true,
	"music_volume": 0.8,
	"sfx_volume": 1.0,
}

func _ready() -> void:
	_setup_input()
	load_settings()

func get_value(key: String, fallback = null):
	return values.get(key, fallback)

func set_value(key: String, v) -> void:
	values[key] = v
	save_settings()

func use_touch() -> bool:
	var t: String = values.get("touch_controls", "auto")
	if t == "on":
		return true
	if t == "off":
		return false
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")

func quality_tier() -> String:
	var q: String = values.get("quality", "auto")
	if q != "auto":
		return q
	if OS.has_feature("mobile"):
		var mem := OS.get_memory_info().get("physical", 0)
		if mem > 0 and mem < 5_000_000_000:
			return "low"
		return "medium"
	return "high"

func load_settings() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) == TYPE_DICTIONARY:
		for k in d.keys():
			values[k] = d[k]

func save_settings() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(values, "  "))

func _setup_input() -> void:
	_bind("move_forward", [KEY_W, KEY_UP])
	_bind("move_back", [KEY_S, KEY_DOWN])
	_bind("move_left", [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("sprint", [KEY_SHIFT])
	_bind("jump", [KEY_SPACE])
	_bind("attack", [KEY_J], [MOUSE_BUTTON_LEFT])
	_bind("heavy_attack", [KEY_K], [MOUSE_BUTTON_RIGHT])
	_bind("block", [KEY_L])
	_bind("enter_vehicle", [KEY_F])
	_bind("interact", [KEY_E])
	_bind("handbrake", [KEY_SPACE])
	_bind("horn", [KEY_H])
	_bind("job", [KEY_T])
	_bind("map", [KEY_M])
	_bind("pause", [KEY_ESCAPE, KEY_P])
	_bind("camera_reset", [KEY_C])
	_bind("chashma", [KEY_G])
	_bind("phone", [KEY_TAB])
	_bind("skip", [KEY_ENTER])
	_pad("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_pad("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_pad("move_left", JOY_AXIS_LEFT_X, -1.0)
	_pad("move_right", JOY_AXIS_LEFT_X, 1.0)
	_pad_button("jump", JOY_BUTTON_A)
	_pad_button("attack", JOY_BUTTON_X)
	_pad_button("heavy_attack", JOY_BUTTON_Y)
	_pad_button("enter_vehicle", JOY_BUTTON_B)
	_pad_button("interact", JOY_BUTTON_RIGHT_SHOULDER)
	_pad_button("sprint", JOY_BUTTON_LEFT_SHOULDER)
	_pad_button("pause", JOY_BUTTON_START)

func _bind(action: String, keys: Array, mouse: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for m in mouse:
		var me := InputEventMouseButton.new()
		me.button_index = m
		InputMap.action_add_event(action, me)

func _pad(action: String, axis: int, dir: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = dir
	InputMap.action_add_event(action, e)

func _pad_button(action: String, button: int) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)
