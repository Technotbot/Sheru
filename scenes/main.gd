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
	PrivacyScreen.open_if_needed(menu_root)
	var cover := get_tree().root.get_node_or_null("QuitCover")
	if cover:
		cover.queue_free()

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
	Music.play_score("sheru_theme", 2.5, -3.0)   # title screen: the aura anthem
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
	Music.stop_score(2.0)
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
	var l := UIKit.label("SHERU BHAI: MUMBAI ORIGINS\n\nOriginal game built with Godot Engine (MIT licence).\nCharacters based on the Sheru Bhai reels (licence pending).\nCity, story missions, code: original work.\nMap data © OpenStreetMap contributors, ODbL.\n\nGodot Engine: godotengine.org/license", 22)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(l)
	v.add_child(UIKit.button("Wapas", box.queue_free))

# ------------------------------------------------------------------ settings

func _show_settings(parent: Control) -> void:
	SettingsMenu.open(parent)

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
	UIKit.place(v, Control.PRESET_CENTER, Vector2(-220, -270), Vector2(440, 540))
	root.add_child(v)
	v.add_child(UIKit.label("RUKO ZARA", 48, UIKit.GOLD, 10))
	var info := UIKit.label("", 20)
	info.name = "Info"
	v.add_child(info)
	v.add_child(UIKit.button("Chalo, wapas", toggle_pause))
	v.add_child(UIKit.button("Map", func():
		toggle_pause()
		world.hud.toggle_full_map()))
	v.add_child(UIKit.button("Sheru ka board (suraag, tapes)", func():
		var sbd := StoryBoard.new()
		sbd.theme = UIKit.theme()
		root.add_child(sbd)
		sbd.open(world)
		sbd.play_tape.connect(func(id: int):
			sbd.queue_free()
			toggle_pause()
			world.tapes.play(id))))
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
	# Show a card first: rebuilding the city takes several seconds on a phone,
	# and without it the paused frame looked like a hang (Hiri, Dec 15).
	var cover := CanvasLayer.new()
	cover.name = "QuitCover"
	cover.layer = 120
	cover.process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.02)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(bg)
	var msg := UIKit.label("Game save ho gaya ✓\nMenu khul raha hai...", 34, UIKit.GOLD, 6)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.place(msg, Control.PRESET_CENTER, Vector2(-400, -60), Vector2(800, 120))
	cover.add_child(msg)
	get_tree().root.add_child(cover)
	# leave nothing of this run behind in the autoloads: a mission still marked
	# active would stop the story from starting again after Continue
	Missions.active_id = ""
	Missions.set("_starting", false)
	Missions.world = null
	Wanted.clear()
	Audio.stop_voice()
	Music.stop_score(0.1)
	Engine.time_scale = 1.0
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().paused = false
	get_tree().reload_current_scene()   # the new Main removes the card when ready

func _unhandled_input(event: InputEvent) -> void:
	var phone_key := event.is_action_pressed("phone")
	if not phone_key and event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.physical_keycode == KEY_P:
			phone_key = true
	if phone_key and in_game and not paused and world and world.get("hud") and (world.cutscenes == null or not world.cutscenes.playing):
		world.hud.toggle_phone()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if in_game and not paused and world and world.get("hud") and world.hud.is_phone_open():
			if not world.hud.phone.handle_back():
				world.hud.phone.close_phone()
			get_viewport().set_input_as_handled()
			return
		toggle_pause()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if in_game and not paused and world and world.get("hud") and world.hud.is_phone_open():
			if not world.hud.phone.handle_back():
				world.hud.phone.close_phone()
		elif in_game:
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
