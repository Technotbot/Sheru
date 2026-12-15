extends Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run()

func _frames(n: int) -> float:
	var t0 := Time.get_ticks_msec()
	var worst := 0.0
	for i in n:
		var a := Time.get_ticks_msec()
		await get_tree().process_frame
		worst = maxf(worst, Time.get_ticks_msec() - a)
	return worst

func _run() -> void:
	await _frames(30)
	var m := get_tree().current_scene
	print("QUITMENU scene=", m.name)
	GameState.new_game()
	Economy.reset()
	m._enter_game(true)
	await _frames(240)
	print("QUITMENU mission before quit: '", Missions.active_id, "'")
	m.toggle_pause()
	await _frames(10)
	var t := Time.get_ticks_msec()
	m._quit_to_menu()
	var worst := await _frames(120)
	var m2 := get_tree().current_scene
	print("QUITMENU active after quit: '", Missions.active_id, "'")
	print("QUITMENU after quit: scene=", m2.name if m2 else "null", " in_game=", m2.in_game if m2 else "?", " paused=", get_tree().paused, " took_ms=", Time.get_ticks_msec() - t, " worst_frame_ms=", worst)
	m2._on_continue()
	worst = await _frames(240)
	print("QUITMENU continue: in_game=", m2.in_game, " worst_frame_ms=", worst, " fps=", Engine.get_frames_per_second())
	print("QUITMENU mission after continue: '", Missions.active_id, "' cover=", get_tree().root.get_node_or_null("QuitCover") != null)
	var ok: bool = m2.in_game and Missions.active_id != "" and get_tree().root.get_node_or_null("QuitCover") == null
	print("QUITMENU ok" if ok else "QUITMENU FAIL")
	get_tree().quit()
