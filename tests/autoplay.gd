extends Node
## Bot that plays the story from a new game to the end of Chapter 4 (M32), with
## mini-games on auto-win. Catches runtime errors in missions, cutscenes and
## the systems they touch. Run:
##   godot --headless --path . res://tests/autoplay.tscn
## Optional env STOP_AFTER=M03 to stop early.

var world: GameWorld
var stop_after := "M32"
var started := {}
var t0 := 0.0
var _press := ""
var log_lines: Array = []
var timeout_s := 480.0

func _ready() -> void:
	if OS.get_environment("STOP_AFTER") != "":
		stop_after = OS.get_environment("STOP_AFTER")
	# full-length cutscenes under a software renderer take far longer
	if OS.get_environment("CINE_QA_DIR") != "":
		timeout_s = 5400.0
	if OS.get_environment("TIMEOUT") != "":
		timeout_s = float(OS.get_environment("TIMEOUT"))
	GameState.new_game()
	Economy.reset()
	world = GameWorld.new()
	add_child(world)
	world.runner.autoplay = true
	Events.mission_started.connect(func(id): print("[bot] start ", id, " t=", _t()))
	Events.mission_completed.connect(_on_done)
	Events.mission_failed.connect(func(id, r): _fail("mission %s abandoned: %s" % [id, r]))
	t0 = Time.get_ticks_msec() / 1000.0
	world.start(true)
	# drive from process_frame so presses land before the mission coroutines
	# (which also resume on process_frame) check is_action_just_pressed
	get_tree().process_frame.connect(_tick)

func _t() -> String:
	return "%.1fs" % (Time.get_ticks_msec() / 1000.0 - t0)

func _on_done(id: String) -> void:
	print("[bot] DONE ", id, " wallet=", Economy.wallet, " t=", _t())
	if id == stop_after:
		print("[bot] reached ", stop_after, ". followers flags=", GameState.flags.keys().filter(func(f): return str(f).begins_with("followers")))
		print("AUTOPLAY OK")
		get_tree().quit(0)

func _fail(msg: String) -> void:
	printerr("AUTOPLAY FAIL: ", msg)
	get_tree().quit(1)

func _tick() -> void:
	Engine.time_scale = 3.0
	if _press != "":
		Input.action_release(_press)
		_press = ""
	if Time.get_ticks_msec() / 1000.0 - t0 > timeout_s:
		_fail("timeout in mission " + Missions.active_id + " step " + str(world.runner.current_step.get("type", "")))
		return
	if world.runner.failed and Missions.active_id != "":
		_fail("%s failed: %s (step %s)" % [Missions.active_id, world.runner.fail_reason, world.runner.current_step])
		return
	if world.cutscenes.playing:
		# cinema QA lets every shot play so each beat gets a reviewed frame
		# QA_ONLY=P0,M08 renders just those missions' shots (the rest are skipped)
		var only := OS.get_environment("QA_ONLY")
		if OS.get_environment("CINE_QA_DIR") == "" or (only != "" and not Missions.active_id.to_upper() in only.to_upper().split(",")):
			world.cutscenes.request_skip()
		return
	if Missions.active_id == "":
		var av := Missions.available_missions()
		if av.size() > 0 and not started.has(av[0]):
			started[av[0]] = true
			# like a player: walk up to the mission contact first
			var anc := str(Registry.mission(av[0]).get("start_anchor", ""))
			if anc != "" and Registry.has_anchor(anc) and not Registry.mission(av[0]).get("auto_start", false):
				_put_player(Registry.anchor_pos(anc))
			Missions.start(av[0])
		return
	_drive(world.runner.current_step)

func _press_action(a: String) -> void:
	Input.action_press(a)
	_press = a

func _put_player(pos: Vector3) -> void:
	var p := world.player
	if p.vehicle:
		var v: Vehicle = p.vehicle
		v.global_position = pos + Vector3(0, 0.6, 0)
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
	else:
		p.global_position = pos + Vector3(0, 0.2, 0)
		p.velocity = Vector3.ZERO

func _drive(st: Dictionary) -> void:
	var m: Dictionary = world.markers
	match str(st.get("type", "")):
		"goto", "escort", "race":
			if st.get("on_foot", false) and world.player.vehicle:
				world.player.exit_vehicle(true)
			if m.has("m_goto"):
				_put_player(m["m_goto"]["pos"])
			if st.get("type") == "escort":
				var who := world.get_actor(str(st.get("actor", "")))
				if who:
					who.global_position = world.player.global_position + Vector3(1.5, 0, 0)
		"enter_vehicle":
			var v := world.get_actor(str(st.get("vehicle", ""))) as Vehicle
			if v and world.player.vehicle != v:
				if world.player.vehicle:
					world.player.exit_vehicle(true)
				world.player.enter_vehicle(v)
		"collect":
			for id in m.keys():
				if str(id).begins_with("m_c_"):
					_put_player(m[id]["pos"])
					_press_action("interact")
					break
		"carry":
			if m.has("m_carry"):
				_put_player(m["m_carry"]["pos"])
				if Engine.get_process_frames() % 3 == 0:
					_press_action("interact")
		"brawl":
			for n in get_tree().get_nodes_in_group("npc"):
				if n.mission_tag == "mission" and n.role == "goon" and not n.dead:
					n.knock_out()
		"passenger":
			if m.has("m_pick"):
				if world.player.vehicle == null:
					return
				_put_player(m["m_pick"]["pos"] + Vector3(3, 0, 0))
			elif m.has("m_goto"):
				_put_player(m["m_goto"]["pos"])
		"chase":
			var tgt := world.get_actor(str(st.get("target", ""))) as Vehicle
			if tgt:
				var dest := Registry.anchor_pos(str(st.get("anchor", "")))
				tgt.global_position = dest + Vector3(0, 0.6, 0)
				_put_player(dest + Vector3(0, 0, 12))
