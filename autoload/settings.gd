extends Node
## Player settings and input map. Input actions are defined here in code so the
## control scheme lives in one readable place.

const PATH := "user://settings.json"

signal changed(key: String, value: Variant)

## Every option the Settings menu shows, by tab, in order. The menu, the
## defaults and "reset" all come from this table, so a new option is one line.
## type: cycle (options + labels), slider (min/max/step/fmt), toggle, action.
const TABS := ["graphics", "display", "controls", "audio", "language", "gameplay", "accessibility", "privacy"]
const TAB_NAMES := {"graphics": "Graphics", "display": "Display", "controls": "Controls", "audio": "Audio",
	"language": "Subtitles", "gameplay": "Gameplay", "accessibility": "Accessibility", "privacy": "Privacy & Data"}
const SCHEMA := [
	# ---- graphics
	{"tab": "graphics", "key": "quality", "label": "Graphics preset", "type": "cycle", "default": "auto",
		"options": ["auto", "low", "medium", "high", "ultra"], "labels": ["Auto (by phone)", "Low", "Medium", "High", "Ultra"],
		"desc": "Sets all graphics options at once. Auto picks the best for your phone. Model detail changes after a restart."},
	{"tab": "graphics", "key": "render_scale", "label": "Resolution scale", "type": "slider", "default": 1.0,
		"min": 0.5, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": "Lower = faster and cooler phone, a bit softer image."},
	{"tab": "graphics", "key": "fps_cap", "label": "Frame rate limit", "type": "cycle", "default": 60,
		"options": [30, 45, 60, 90, 0], "labels": ["30 FPS (battery saver)", "45 FPS", "60 FPS", "90 FPS", "Unlimited"],
		"desc": "30 saves battery and heat. 60+ feels smoother on fast phones."},
	{"tab": "graphics", "key": "shadows", "label": "Shadows", "type": "cycle", "default": "high",
		"options": ["off", "low", "high"], "labels": ["Off", "Low", "High"], "desc": "Sun and moon shadows."},
	{"tab": "graphics", "key": "draw_distance", "label": "Draw distance", "type": "cycle", "default": "medium",
		"options": ["near", "medium", "far"], "labels": ["Near", "Medium", "Far"], "desc": "How far the city is drawn. Far needs a strong phone. Distant buildings update on the next start."},
	{"tab": "graphics", "key": "aa", "label": "Anti-aliasing", "type": "cycle", "default": "fxaa",
		"options": ["off", "fxaa", "msaa2", "msaa4"], "labels": ["Off", "FXAA (fast)", "MSAA 2x", "MSAA 4x"], "desc": "Smooths jagged edges."},
	{"tab": "graphics", "key": "glow", "label": "Glow and bloom", "type": "toggle", "default": true, "desc": "Neon signs, lamps and sunsets glow."},
	{"tab": "graphics", "key": "fog", "label": "Atmospheric haze", "type": "toggle", "default": true, "desc": "Mumbai's sea haze and monsoon mist."},
	{"tab": "graphics", "key": "cine_dof", "label": "Cutscene depth of field", "type": "toggle", "default": true, "desc": "Film-style background blur in cutscenes."},
	{"tab": "graphics", "key": "rain_detail", "label": "Rain detail", "type": "cycle", "default": "high",
		"options": ["low", "high"], "labels": ["Low", "High"], "desc": "Number of raindrops in the monsoon."},
	{"tab": "graphics", "key": "traffic_density", "label": "Traffic", "type": "slider", "default": 1.0,
		"min": 0.25, "max": 1.5, "step": 0.25, "fmt": "pct", "desc": "How many cars, autos and buses are on the road."},
	{"tab": "graphics", "key": "ped_density", "label": "People on the street", "type": "slider", "default": 1.0,
		"min": 0.25, "max": 1.5, "step": 0.25, "fmt": "pct", "desc": "How crowded the footpaths are."},
	{"tab": "graphics", "key": "vsync", "label": "V-Sync", "type": "toggle", "default": true, "desc": "Stops screen tearing (PC). Phones always sync."},
	# ---- display
	{"tab": "display", "key": "brightness", "label": "Brightness", "type": "slider", "default": 1.0,
		"min": 0.6, "max": 1.5, "step": 0.05, "fmt": "pct", "desc": "Raise it if night scenes look too dark on your screen."},
	{"tab": "display", "key": "contrast", "label": "Contrast", "type": "slider", "default": 1.0,
		"min": 0.7, "max": 1.3, "step": 0.05, "fmt": "pct", "desc": ""},
	{"tab": "display", "key": "saturation", "label": "Colour", "type": "slider", "default": 1.0,
		"min": 0.5, "max": 1.5, "step": 0.05, "fmt": "pct", "desc": "How strong the colours are."},
	{"tab": "display", "key": "fov", "label": "Field of view", "type": "slider", "default": 62.0,
		"min": 50.0, "max": 85.0, "step": 1.0, "fmt": "deg", "desc": "How wide the camera sees."},
	{"tab": "display", "key": "cam_distance", "label": "Camera distance", "type": "slider", "default": 1.0,
		"min": 0.75, "max": 1.4, "step": 0.05, "fmt": "x", "desc": "How far the camera sits behind Sheru and vehicles."},
	{"tab": "display", "key": "ui_scale", "label": "Interface size", "type": "slider", "default": 1.0,
		"min": 0.8, "max": 1.3, "step": 0.05, "fmt": "pct", "desc": "Size of all text, buttons and the HUD."},
	{"tab": "display", "key": "hud_opacity", "label": "HUD opacity", "type": "slider", "default": 1.0,
		"min": 0.3, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": "Fade the HUD for a cleaner, cinematic screen."},
	{"tab": "display", "key": "minimap", "label": "Minimap", "type": "toggle", "default": true, "desc": ""},
	{"tab": "display", "key": "minimap_rotate", "label": "Minimap rotates with you", "type": "toggle", "default": true,
		"desc": "On: the way you face is always up. Off: north is always up."},
	{"tab": "display", "key": "markers", "label": "Objective markers", "type": "toggle", "default": true, "desc": "Show 3D markers over mission targets."},
	{"tab": "display", "key": "show_fps", "label": "Show FPS counter", "type": "toggle", "default": false, "desc": ""},
	# ---- controls
	{"tab": "controls", "key": "touch_controls", "label": "Touch controls", "type": "cycle", "default": "auto",
		"options": ["auto", "on", "off"], "labels": ["Auto", "On", "Off (controller)"], "desc": "Takes effect on the next start."},
	{"tab": "controls", "key": "button_scale", "label": "Button size", "type": "slider", "default": 1.0,
		"min": 0.75, "max": 1.35, "step": 0.05, "fmt": "pct", "desc": "Size of the on-screen buttons."},
	{"tab": "controls", "key": "button_opacity", "label": "Button opacity", "type": "slider", "default": 1.0,
		"min": 0.3, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": ""},
	{"tab": "controls", "key": "left_handed", "label": "Left-handed layout", "type": "toggle", "default": false,
		"desc": "Swaps the joystick and the action buttons."},
	{"tab": "controls", "key": "look_sens_x", "label": "Look sensitivity (sideways)", "type": "slider", "default": 1.0,
		"min": 0.3, "max": 2.5, "step": 0.1, "fmt": "x", "desc": ""},
	{"tab": "controls", "key": "look_sens_y", "label": "Look sensitivity (up/down)", "type": "slider", "default": 1.0,
		"min": 0.3, "max": 2.5, "step": 0.1, "fmt": "x", "desc": ""},
	{"tab": "controls", "key": "invert_y", "label": "Invert look up/down", "type": "toggle", "default": false, "desc": ""},
	{"tab": "controls", "key": "invert_x", "label": "Invert look sideways", "type": "toggle", "default": false, "desc": ""},
	{"tab": "controls", "key": "auto_center", "label": "Camera auto-centre", "type": "toggle", "default": true,
		"desc": "Camera swings back behind you when you stop looking around."},
	{"tab": "controls", "key": "steering", "label": "Vehicle steering", "type": "cycle", "default": "stick",
		"options": ["stick", "tilt"], "labels": ["Joystick", "Tilt the phone"], "desc": "Tilt steers like a real steering wheel."},
	{"tab": "controls", "key": "tilt_sens", "label": "Tilt sensitivity", "type": "slider", "default": 1.0,
		"min": 0.5, "max": 2.0, "step": 0.1, "fmt": "x", "desc": ""},
	{"tab": "controls", "key": "auto_run", "label": "Auto sprint", "type": "toggle", "default": false,
		"desc": "Push the joystick all the way to sprint, no button needed."},
	{"tab": "controls", "key": "vibration", "label": "Vibration", "type": "toggle", "default": true, "desc": ""},
	{"tab": "controls", "key": "vibration_strength", "label": "Vibration strength", "type": "slider", "default": 1.0,
		"min": 0.3, "max": 1.5, "step": 0.1, "fmt": "pct", "desc": ""},
	# ---- audio
	{"tab": "audio", "key": "master_volume", "label": "Master volume", "type": "slider", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": ""},
	{"tab": "audio", "key": "music_volume", "label": "Music", "type": "slider", "default": 0.8, "min": 0.0, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": "Theme songs and score."},
	{"tab": "audio", "key": "radio_volume", "label": "Car radio", "type": "slider", "default": 0.8, "min": 0.0, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": ""},
	{"tab": "audio", "key": "voice_volume", "label": "Dialogue", "type": "slider", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": ""},
	{"tab": "audio", "key": "sfx_volume", "label": "Sound effects", "type": "slider", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": "Punches, engines, horns, crashes."},
	{"tab": "audio", "key": "ambience_volume", "label": "City ambience", "type": "slider", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": "Rain, sea, traffic, crowd murmur."},
	{"tab": "audio", "key": "mute_background", "label": "Mute when in background", "type": "toggle", "default": true, "desc": ""},
	# ---- subtitles / language
	{"tab": "language", "key": "ui_language", "label": "UI Language", "type": "cycle", "default": "hi_roman",
		"options": ["hi_roman", "en"], "labels": ["Roman Hindi", "English"],
		"desc": "Menus and UI labels only (story dialogue stays Roman Hindi)."},
	{"tab": "language", "key": "subtitles", "label": "Subtitles", "type": "cycle", "default": "hinglish",
		"options": ["hinglish", "english", "both", "off"], "labels": ["Hinglish", "English", "Hinglish + English", "Off"],
		"desc": "English shows a translation where one exists."},
	{"tab": "language", "key": "subtitle_size", "label": "Subtitle size", "type": "cycle", "default": "medium",
		"options": ["small", "medium", "large", "xl"], "labels": ["Small", "Medium", "Large", "Extra large"], "desc": ""},
	{"tab": "language", "key": "subtitle_bg", "label": "Subtitle background", "type": "slider", "default": 0.55,
		"min": 0.0, "max": 1.0, "step": 0.05, "fmt": "pct", "desc": "Darker = easier to read on bright scenes."},
	{"tab": "language", "key": "speaker_names", "label": "Show speaker names", "type": "toggle", "default": true, "desc": ""},
	# ---- gameplay
	{"tab": "gameplay", "key": "difficulty", "label": "Difficulty", "type": "cycle", "default": "normal",
		"options": ["easy", "normal", "hard"], "labels": ["Aasaan (story)", "Normal", "Mushkil"],
		"desc": "Changes how hard enemies hit and how aggressive police are."},
	{"tab": "gameplay", "key": "minigame_assist", "label": "Mini-game assist", "type": "toggle", "default": false,
		"desc": "Easier tap and timing challenges."},
	{"tab": "gameplay", "key": "camera_shake", "label": "Camera shake", "type": "toggle", "default": true, "desc": ""},
	{"tab": "gameplay", "key": "hints", "label": "Objective text", "type": "toggle", "default": true, "desc": "Off: a cleaner screen. The minimap still shows where to go."},
	{"tab": "gameplay", "key": "autosave", "label": "Autosave", "type": "toggle", "default": true, "desc": "Saves after every mission."},
	{"tab": "gameplay", "key": "subtitle_skip", "label": "Tap to skip lines", "type": "toggle", "default": false,
		"desc": "Tap the screen to jump to the next line in conversations."},
	# ---- accessibility
	{"tab": "accessibility", "key": "colorblind", "label": "Colour-blind mode", "type": "cycle", "default": "off",
		"options": ["off", "protan", "deutan", "tritan"], "labels": ["Off", "Protanopia (red)", "Deuteranopia (green)", "Tritanopia (blue)"], "desc": ""},
	{"tab": "accessibility", "key": "reduce_motion", "label": "Reduce motion", "type": "toggle", "default": false,
		"desc": "No camera shake, handheld wobble or tilted shots."},
	{"tab": "accessibility", "key": "flash_reduce", "label": "Reduce flashes", "type": "toggle", "default": false,
		"desc": "Softer lightning, camera flashes and screen flashes."},
	{"tab": "accessibility", "key": "high_contrast", "label": "High-contrast HUD", "type": "toggle", "default": false, "desc": "Thicker outlines on all HUD text."},
	# ---- privacy & data
	{"tab": "", "key": "privacy_consented", "type": "toggle", "default": false},
	{"tab": "privacy", "key": "personalised_ads", "label": "Personalised ads", "type": "toggle", "default": false,
		"desc": "Off: ads are not based on your interests."},
	{"tab": "privacy", "key": "analytics", "label": "Share anonymous play stats", "type": "toggle", "default": false,
		"desc": "Helps us find hard missions and crashes. Off until you agree."},
	{"tab": "privacy", "key": "open_privacy_consent", "label": "Privacy & Consent", "type": "action", "btn_text": "Review",
		"desc": "Review and update analytics and ads consent choices."},
	{"tab": "privacy", "key": "privacy_policy", "label": "Privacy Policy", "type": "action", "btn_text": "Policy URL",
		"desc": "Placeholder before launch: https://sherubhai.example/privacy"},
	{"tab": "privacy", "key": "delete_save", "label": "Delete saved game", "type": "action", "btn_text": "Delete", "desc": "Starts the story from zero. Cannot be undone."},
]

const QUALITY_PRESETS := {
	"low": {"render_scale": 0.7, "fps_cap": 30, "shadows": "off", "draw_distance": "near", "aa": "off", "glow": false, "rain_detail": "low", "cine_dof": false},
	"medium": {"render_scale": 0.85, "fps_cap": 30, "shadows": "low", "draw_distance": "medium", "aa": "fxaa", "glow": true, "rain_detail": "high", "cine_dof": true},
	"high": {"render_scale": 1.0, "fps_cap": 60, "shadows": "high", "draw_distance": "medium", "aa": "fxaa", "glow": true, "rain_detail": "high", "cine_dof": true},
	"ultra": {"render_scale": 1.0, "fps_cap": 60, "shadows": "high", "draw_distance": "far", "aa": "msaa2", "glow": true, "rain_detail": "high", "cine_dof": true},
}

var values := {}

func _init() -> void:
	values = defaults()

func defaults() -> Dictionary:
	var d := {}
	for e: Dictionary in SCHEMA:
		if e.has("default"):
			d[e["key"]] = e["default"]
	return d

func entry(key: String) -> Dictionary:
	for e: Dictionary in SCHEMA:
		if e["key"] == key:
			return e
	return {}

func _ready() -> void:
	_setup_input()
	var first_run := not FileAccess.file_exists(PATH)
	load_settings()
	if first_run:
		_apply_preset("auto")   # first launch: pick graphics that suit this phone
	apply_runtime()

func get_value(key: String, fallback = null):
	return values.get(key, fallback)

func set_value(key: String, v) -> void:
	values[key] = v
	if key == "quality":
		_apply_preset(str(v))
	save_settings()
	apply_runtime()
	changed.emit(key, v)

func reset_tab(tab: String) -> void:
	var d := defaults()
	for e: Dictionary in SCHEMA:
		if e["tab"] == tab and e.has("default"):
			values[e["key"]] = d[e["key"]]
			changed.emit(e["key"], values[e["key"]])
	save_settings()
	apply_runtime()

func _apply_preset(q: String) -> void:
	var tier := q if q != "auto" else quality_tier()
	var pr: Dictionary = QUALITY_PRESETS.get(tier, {})
	for k: String in pr.keys():
		values[k] = pr[k]
		changed.emit(k, pr[k])

func use_touch() -> bool:
	var t: String = values.get("touch_controls", "auto")
	if t == "on":
		return true
	if t == "off":
		return false
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")

func quality_tier() -> String:
	var q: String = values.get("quality", "auto")
	if q == "ultra":
		return "high"
	if q != "auto":
		return q
	if OS.has_feature("mobile"):
		var mem := OS.get_memory_info().get("physical", 0)
		if mem > 0 and mem < 5_000_000_000:
			return "low"
		return "medium"
	return "high"

## Engine-level settings that apply instantly anywhere (the world, HUD,
## camera and audio read their own options live or on `changed`).
func apply_runtime() -> void:
	if not is_inside_tree():
		return
	var root := get_tree().root
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = clampf(float(values.get("render_scale", 1.0)), 0.5, 1.0)
	Engine.max_fps = int(values.get("fps_cap", 60))
	match str(values.get("aa", "fxaa")):
		"off":
			root.msaa_3d = Viewport.MSAA_DISABLED
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		"fxaa":
			root.msaa_3d = Viewport.MSAA_DISABLED
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		"msaa2":
			root.msaa_3d = Viewport.MSAA_2X
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		"msaa4":
			root.msaa_3d = Viewport.MSAA_4X
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	root.content_scale_factor = clampf(float(values.get("ui_scale", 1.0)), 0.8, 1.3)
	if not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.get("vsync", true) else DisplayServer.VSYNC_DISABLED)
	var audio := get_node_or_null("/root/Audio")
	if audio and audio.has_method("apply_volumes"):
		audio.apply_volumes()

## Vibrate scaled by the player's strength setting (no-op when turned off).
func vibrate(ms: int) -> void:
	if values.get("vibration", true) and OS.has_feature("mobile"):
		Input.vibrate_handheld(int(ms * float(values.get("vibration_strength", 1.0))))

## Difficulty multipliers: damage the player takes, enemy damage, police count.
func difficulty_mult(kind: String) -> float:
	var d := str(values.get("difficulty", "normal"))
	var table := {
		"easy": {"player_damage": 0.6, "enemy_damage": 0.7, "police": 0.6},
		"normal": {"player_damage": 1.0, "enemy_damage": 1.0, "police": 1.0},
		"hard": {"player_damage": 1.35, "enemy_damage": 1.25, "police": 1.4},
	}
	return float(table.get(d, table["normal"]).get(kind, 1.0))

func motion_ok() -> bool:
	return not values.get("reduce_motion", false)

func load_settings() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) == TYPE_DICTIONARY:
		for k in d.keys():
			values[k] = d[k]
		# JSON numbers come back as floats; keep whole-number options as ints
		for e: Dictionary in SCHEMA:
			if e.get("type") == "cycle" and values.has(e["key"]):
				for o in e.get("options", []):
					if typeof(o) == TYPE_INT and typeof(values[e["key"]]) == TYPE_FLOAT and int(values[e["key"]]) == o:
						values[e["key"]] = o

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
	_bind("radio", [KEY_R])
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
