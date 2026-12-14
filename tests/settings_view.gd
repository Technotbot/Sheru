extends Node
## Renders the in-game Settings menu over a live city view, one frame per
## tab, plus the HUD with accessibility options on. Output /tmp/settings_*.png.
## Run under xvfb with --rendering-driver opengl3.

var world: GameWorld

func _ready() -> void:
	GameState.new_game()
	Economy.reset()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	await _frames(40)
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	layer.add_child(ui)
	var menu := SettingsMenu.open(ui)
	for t: String in Settings.TABS:
		menu.call("_show_tab", t)
		await _frames(6)
		_shot("settings_" + t)
	menu.queue_free()
	await _frames(3)
	# HUD with options: subtitles large + names off, high contrast, rotating minimap, FPS
	Settings.set_value("subtitle_size", "xl")
	Settings.set_value("high_contrast", true)
	Settings.set_value("show_fps", true)
	world.hud.show_subtitle("sheru", "Yeh shehar mera hai. Bas abhi isko pata nahi.", "", "This city is mine. It just doesn't know it yet.")
	await _frames(6)
	_shot("settings_hud_hc")
	Settings.set_value("subtitles", "both")
	world.hud.show_subtitle("sheru", "Yeh shehar mera hai. Bas abhi isko pata nahi.", "", "This city is mine. It just doesn't know it yet.")
	await _frames(4)
	_shot("settings_hud_both")
	Settings.set_value("colorblind", "deutan")
	await _frames(4)
	_shot("settings_cb_deutan")
	# restore defaults so the test leaves no settings file changes behind
	for t: String in Settings.TABS:
		Settings.reset_tab(t)
	Settings.set_value("quality", "auto")
	print("SETTINGS VIEW OK")
	get_tree().quit(0)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png("/tmp/%s.png" % name)
	print("saved /tmp/%s.png" % name)
