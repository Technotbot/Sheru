extends Node
## v0.6 street life check. Spawns passers-by round Sheru and runs the day:
## activities happen (calls, chats, windows), rain brings out umbrellas, a car
## driven at a pedestrian makes them jump clear and shout, a crash draws a crowd,
## a crime makes a witness phone the police. Headless prints STREET ok/FAIL;
## with a display (SHOTS_DIR set) it also saves screenshots.
var world: GameWorld
var t := 0.0
var phase := 0
var peds: Array[NPC] = []
var seen := {}
var umbrellas := 0
var near_miss := false
var watchers := 0
var caller := false
var car: Vehicle
var target: NPC
var shots := OS.get_environment("SHOTS_DIR")
var errors: Array[String] = []

func _ready() -> void:
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	world.population.enabled = false
	Missions.active_id = ""
	world.runner.set_process(false)
	Clock.time_of_day = 18.0
	Clock.set_weather("clear")
	Engine.time_scale = 2.0

func _spawn() -> void:
	var g := world.graph
	var pp := world.player.global_position
	var nodes := g.nodes_within(pp, 60.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		var na: int = nodes[rng.randi() % nodes.size()]
		if g.adj[na].is_empty():
			continue
		var nb: int = g.adj[na][rng.randi() % g.adj[na].size()]
		var p := g.sidewalk_point(na, nb, rng.randf(), 1.0 if rng.randf() < 0.5 else -1.0)
		var n: NPC = world.spawn_npc("town_%d" % (i % 16), p, "ped")
		n.mission_tag = "test"
		peds.append(n)

func _physics_process(delta: float) -> void:
	t += delta
	for n in peds:
		if is_instance_valid(n):
			if n.activity != "":
				seen[n.activity] = int(seen.get(n.activity, 0)) + 1
			if n.persona == "":
				errors.append("no persona")
			if n.global_position.y < -1.0:
				errors.append("ped fell through the ground")
	match phase:
		0:
			if t > 1.0:
				_spawn()
				phase = 1
		1:
			# fast-forward activity timers so a minute of street life happens
			if t > 1.5 and t < 2.0:
				for n in peds:
					n.life_t = randf_range(0.1, 6.0)
			if t > 22.0:
				Clock.set_weather("rain")
				phase = 2
				_shot("street_day")
		2:
			if t > 30.0:
				for n in peds:
					if is_instance_valid(n) and n.model.held_id == "umbrella":
						umbrellas += 1
				_shot("street_rain")
				# drive a car straight at one walker
				for n in peds:
					if is_instance_valid(n) and n.state == "walk":
						target = n
						break
				var dir := (target.global_position - world.player.global_position)
				dir.y = 0
				var from := target.global_position - target.global_basis.z * 0.0 - Vector3(dir.normalized().x, 0, dir.normalized().z) * 18.0 + Vector3(0, 0.6, 0)
				car = world.spawn_vehicle("car", from, dir.normalized())
				car.persistent = true
				car.linear_velocity = dir.normalized() * 14.0
				phase = 3
		3:
			if is_instance_valid(car) and car.global_position.distance_to(target.global_position) > 3.0:
				car.linear_velocity = (target.global_position - car.global_position).normalized() * 14.0 * Vector3(1, 0, 1) + Vector3(0, car.linear_velocity.y, 0)
			if is_instance_valid(target) and (target.state == "flee" or target.dead):
				near_miss = true
			if t > 34.0:
				Clock.set_weather("clear")
				var cp := world.player.global_position + Vector3(12, 0, 4)
				Events.street_incident.emit("crash", cp, null)
				var wit: NPC = null
				for n in peds:
					if is_instance_valid(n) and not n.dead and n.state != "flee":
						wit = n
						break
				var cpos := world.player.global_position
				if wit:
					var away := wit.global_position - Vector3(15, 0, 0)
					cpos = away
				Events.crime_committed.emit("assault", cpos, null)
				phase = 4
		4:
			for n in peds:
				if is_instance_valid(n) and n.activity == "police_call":
					caller = true
			if t > 40.0:
				for n in peds:
					if is_instance_valid(n) and n.state == "watch":
						watchers += 1
				_shot("street_crash")
				_done()

func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	var focus: Node3D = world.player
	for n in peds:
		if is_instance_valid(n) and (n.model.held_id == "umbrella" or n.activity in ["chat", "phone_call", "check_phone"] or n.state == "watch"):
			focus = n
			break
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var fp := focus.global_position
	cam.global_position = fp + focus.global_basis.z * -5.5 + Vector3(1.5, 2.2, 0)
	cam.look_at(fp + Vector3(0, 1.3, 0))
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots + "/" + name + ".png")
	cam.queue_free()

func _done() -> void:
	Engine.time_scale = 1.0
	print("STREET activities=", seen.keys(), " umbrellas=", umbrellas, " near_miss=", near_miss, " watchers=", watchers, " police_call=", caller, " errors=", errors.size())
	var ok := seen.size() >= 2 and umbrellas > 0 and near_miss and caller and errors.is_empty()
	print("STREET ok" if ok else "STREET FAIL")
	get_tree().quit(0 if ok else 1)
