extends Node
## Renders real frames (needs a display; use xvfb-run) of the menu and the
## prologue, saved to user://shots or SHOTS_DIR. Not part of CI.

var main: Node
var out := "user://shots"
var t := 0.0
var next_shot := 0.0
var n := 0
var started := false
var choice_t := 0.0
var limit := 70.0

func _ready() -> void:
	if OS.get_environment("SHOTS_DIR") != "":
		out = OS.get_environment("SHOTS_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	t += delta / maxf(Engine.time_scale, 0.05)
	if not started and t > 4.0:
		_shot("00_menu")
		started = true
		GameState.new_game()
		Economy.reset()
		main._enter_game(true)
		next_shot = t + 1.5
		return
	if not started:
		return
	var w: GameWorld = main.world
	if t >= next_shot:
		_shot("%02d_%s" % [n, Missions.active_id])
		next_shot = t + 2.2
	if not w.cutscenes.playing and w.markers.has("m_goto") and not w.player.vehicle:
		w.player.global_position = w.markers["m_goto"]["pos"] + Vector3(0, 0.2, 0)
	var st: Dictionary = w.runner.current_step
	if st.get("type", "") == "chase":
		var tgt := w.get_actor("black_van") as Vehicle
		if tgt and t > choice_t + 12.0 and choice_t > 0:
			tgt.global_position = Registry.anchor_pos("VAN_STOP_MD") + Vector3(0, 0.6, 0)
			w.player.vehicle.global_position = Registry.anchor_pos("VAN_STOP_MD") + Vector3(0, 0.6, 14)
	if w.hud.choice_box.visible:
		if choice_t == 0.0 or t - choice_t > 30.0:
			choice_t = t
		elif t - choice_t > 1.8:
			w.hud.choice_made.emit(0)
			choice_t = t
	elif st.get("type", "") == "goto" and w.player.vehicle and w.markers.has("m_goto"):
		w.player.vehicle.global_position = w.markers["m_goto"]["pos"] + Vector3(0, 0.6, 0)
	if t > limit or Missions.active_id == "M01":
		_shot("%02d_end" % n)
		get_tree().quit()

func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	n += 1
