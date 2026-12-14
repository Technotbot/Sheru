extends Node
## Game entry: builds the city once, shows the title menu over a slow cinematic
## fly-by of Marine Drive, then hands control to GameWorld. Owns pause and the
## settings screen. Android back button = pause / back.

var world: GameWorld
var menu_layer: CanvasLayer
var menu_root: Control
var pause_layer: CanvasLayer
var menu_cam: Camera3D
var _menu_t := 0.0
var in_game := false
var paused := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)
	Analytics.event("app_open")
	world = GameWorld.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.player.controls_enabled = false
	world.hud.set_hud_visible(false)
	world.population.enabled = true
	Clock.time_of_day = 19.2   # menu always opens on Marine Drive at night
	menu_cam = Camera3D.new()
	menu_cam.fov = 55
	world.add_child(menu_cam)
	menu_cam.current = true
	_build_menu()
	_build_pause()

func _process(delta: float) -> void:
	if in_game:
		if not paused and Input.is_action_just_pressed("map"):
			world.hud.toggle_full_map()
		return
	_menu_t += delta
	# Marine Drive from over the sea: the promenade, the curve and the lit city
	var c := Registry.anchor_pos("MARINE_DRIVE_BREAKUP")
	var sway := sin(_menu_t * 0.05)
	menu_cam.global_position = Vector3(c.x - 110.0, 26.0 + sin(_menu_t * 0.2) * 2.0, c.z + 60.0 + sway * 90.0)
	menu_cam.look_at(Vector3(c.x + 120.0, 14.0, c.z - 80.0 + sway * 60.0), Vector3.UP)
	Clock.time_of_day = 19.2

# ------------------------------------------------------------------ menu

func _build_menu() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 20
	add_child(menu_layer)
	menu_root = Control.new()
	menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_root.theme = UIKit.theme()
	menu_layer.add_child(menu_root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(shade)
	var title := UIKit.label("SHERU BHAI", 96, UIKit.GOLD, 18)
	UIKit.place(title, Control.PRESET_CENTER_LEFT, Vector2(80, -260), Vector2(800, 110))
	menu_root.add_child(title)
	var sub := UIKit.label(Registry.format_text("Mumbai Origins  ·  Part I: Sadak Se Izzat Tak"), 28, UIKit.CREAM, 8)
	UIKit.place(sub, Control.PRESET_CENTER_LEFT, Vector2(86, -150), Vector2(800, 40))
	menu_root.add_child(sub)
	var tag := UIKit.label("\"Jeb mein ₹47. Sapne mein poori Mumbai.\"", 24, Color(1, 1, 1, 0.85), 6)
	UIKit.place(tag, Control.PRESET_CENTER_LEFT, Vector2(86, -105), Vector2(800, 34))
	menu_root.add_child(tag)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	UIKit.place(v, Control.PRESET_CENTER_LEFT, Vector2(86, -40), Vector2(380, 320))
	menu_root.add_child(v)
	if SaveSystem.has_save(0):
		v.add_child(UIKit.button("Continue", _on_continue))
	v.add_child(UIKit.button("Naya Game" if SaveSystem.has_save(0) else "Shuru Karo", _on_new_game))
	v.add_child(UIKit.button("Settings", func(): _show_settings(menu_root)))
	v.add_child(UIKit.button("Credits", func(): _show_credits()))
	var foot := UIKit.label("Yeh kahaani kaalpanik hai. Koi asli vyakti ya sanstha se sambandh nahi. v%s" % ProjectSettings.get_setting("application/config/version", "0"), 16, Color(1, 1, 1, 0.6), 4)
	UIKit.place(foot, Control.PRESET_BOTTOM_LEFT, Vector2(86, -44), Vector2(1100, 26))
	menu_root.add_child(foot)
	var first := v.get_child(0) as Button
	if first:
		first.call_deferred("grab_focus")

func _on_new_game() -> void:
	if SaveSystem.has_save(0) and not await _confirm("Naya game? Purana autosave mit jayega."):
		return
	GameState.new_game()
	Economy.reset()
	Clock.time_of_day = 19.0
	Clock.weather = "clear"
	Analytics.event("new_game")
	_enter_game(true)

func _on_continue() -> void:
	if not SaveSystem.load_game(0):
		Events.toast.emit("Save load nahi hua: " + SaveSystem.last_error)
		return
	Analytics.event("continue_game")
	_enter_game(false)

func _enter_game(new_game: bool) -> void:
	in_game = true
	menu_layer.visible = false
	world.hud.fade(true, 0.01)
	menu_cam.current = false
	world.camera_rig.cam.current = true
	world.player.controls_enabled = true
	world.hud.set_hud_visible(true)
	world.start(new_game)
	world.hud.fade(false, 1.2)

func _confirm(text: String) -> bool:
	var box := PanelContainer.new()
	UIKit.place(box, Control.PRESET_CENTER, Vector2(-320, -110), Vector2(640, 220))
	menu_root.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	box.add_child(v)
	var l := UIKit.label(text, 26)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(l)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	var res := [false]
	var done := [false]
	h.add_child(UIKit.button("Haan", func(): res[0] = true; done[0] = true))
	h.add_child(UIKit.button("Nahi", func(): done[0] = true))
	while not done[0]:
		await get_tree().process_frame
	box.queue_free()
	return res[0]

func _show_credits() -> void:
	var box := PanelContainer.new()
	UIKit.place(box, Control.PRESET_CENTER, Vector2(-360, -200), Vector2(720, 400))
	menu_root.add_child(box)
	var v := VBoxContainer.new()
	box.add_child(v)
	var l := UIKit.label("SHERU BHAI: MUMBAI ORIGINS\n\nOriginal game built with Godot Engine (MIT licence).\nCharacters based on the Sheru Bhai reels (licence pending).\nCity, story missions, code: original work.\n\nGodot Engine: godotengine.org/license", 22)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(l)
	v.add_child(UIKit.button("Wapas", box.queue_free))

# ------------------------------------------------------------------ settings

func _show_settings(parent: Control) -> void:
	var box := PanelContainer.new()
	UIKit.place(box, Control.PRESET_CENTER, Vector2(-380, -260), Vector2(760, 520))
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	v.add_child(UIKit.label("Settings", 34, UIKit.GOLD))
	_cycle_row(v, "Graphics", "quality", ["auto", "low", "medium", "high"])
	_cycle_row(v, "Touch controls", "touch_controls", ["auto", "on", "off"])
	_cycle_row(v, "Subtitles", "subtitles", ["hinglish", "english", "both"])
	_cycle_row(v, "Traffic", "traffic_density", [0.5, 0.75, 1.0, 1.25])
	_cycle_row(v, "Log", "ped_density", [0.5, 0.75, 1.0, 1.25])
	_cycle_row(v, "Vibration", "vibration", [true, false])
	_cycle_row(v, "Camera shake", "camera_shake", [true, false])
	var note := UIKit.label("Graphics aur touch ka badlaav agle start par lagega.", 16, Color(1, 1, 1, 0.6), 4)
	v.add_child(note)
	v.add_child(UIKit.button("Wapas", box.queue_free))

func _cycle_row(parent: Control, label: String, key: String, options: Array) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var l := UIKit.label(label, 24)
	l.custom_minimum_size = Vector2(300, 0)
	h.add_child(l)
	var b := Button.new()
	b.custom_minimum_size = Vector2(260, 48)
	b.text = _fmt_opt(Settings.get_value(key))
	b.pressed.connect(func():
		var cur = Settings.get_value(key)
		var i := options.find(cur)
		var nv = options[(i + 1) % options.size()]
		Settings.set_value(key, nv)
		b.text = _fmt_opt(nv))
	h.add_child(b)

func _fmt_opt(v) -> String:
	if typeof(v) == TYPE_BOOL:
		return "On" if v else "Off"
	if typeof(v) == TYPE_FLOAT:
		return "%d%%" % int(v * 100)
	return str(v).capitalize()

# ------------------------------------------------------------------ pause

func _build_pause() -> void:
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 30
	pause_layer.visible = false
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_layer)
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UIKit.theme()
	pause_layer.add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	UIKit.place(v, Control.PRESET_CENTER, Vector2(-200, -230), Vector2(400, 460))
	root.add_child(v)
	v.add_child(UIKit.label("RUKO ZARA", 48, UIKit.GOLD, 10))
	var info := UIKit.label("", 20)
	info.name = "Info"
	v.add_child(info)
	v.add_child(UIKit.button("Chalo, wapas", toggle_pause))
	v.add_child(UIKit.button("Map", func():
		toggle_pause()
		world.hud.toggle_full_map()))
	v.add_child(UIKit.button("Game Save karo", _save_from_pause))
	v.add_child(UIKit.button("Settings", func(): _show_settings(root)))
	v.add_child(UIKit.button("Save karke Menu", _quit_to_menu))

func toggle_pause() -> void:
	if not in_game:
		return
	paused = not paused
	get_tree().paused = paused
	pause_layer.visible = paused
	if paused:
		var info := pause_layer.get_node("Root").find_child("Info", true, false) as Label
		if info:
			var m := Missions.active_id
			info.text = "%s\n%s" % [
				("Mission: " + Registry.format_text(str(Registry.mission(m).get("title", m)))) if m != "" else "Free roam",
				"Missions poore: %d" % GameState.completed_missions.size()]

func _save_from_pause() -> void:
	var ok := SaveSystem.save_game(0, true)
	var info := pause_layer.get_node("Root").find_child("Info", true, false) as Label
	if info:
		if ok:
			info.text = "Game save ho gaya ✓" + ("\n(Mission shuru se chalega)" if Missions.active_id != "" else "")
		else:
			info.text = "Save nahi hua: " + SaveSystem.last_error

func _quit_to_menu() -> void:
	SaveSystem.save_game(0, true)
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		toggle_pause()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if in_game:
			toggle_pause()
		else:
			get_tree().quit()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if in_game:
			SaveSystem.save_game(0, true)
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		# phone call / home button: pause so the player doesn't get busted offscreen
		if in_game:
			SaveSystem.save_game(0, true)
		if in_game and not paused:
			toggle_pause()
