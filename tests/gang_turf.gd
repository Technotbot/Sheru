extends Node
## v0.6 gang turf check (headless): crews of the owning gang spawn round Sheru
## on their turf; hostile standing makes them attack; knocking out members
## starts a war; clearing the waves flips the turf to Safed Panja; a rival
## counter-attack spawns; rival gangs brawl. Prints GANG ok/FAIL.
var world: GameWorld
var t := 0.0
var phase := 0
var log := {}
var tid := "byculla_market"

func _ready() -> void:
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	world.population.enabled = false
	Missions.active_id = ""
	world.runner.set_process(false)
	GameState.completed_missions.append("M08")
	Engine.time_scale = 2.0

func _gangs(fac := "") -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("gang"):
		if not (n as NPC).dead and (fac == "" or (n as NPC).faction == fac):
			out.append(n)
	return out

func _physics_process(delta: float) -> void:
	t += delta
	var p := world.player
	match phase:
		0:
			if t > 1.0:
				var r: Array = Registry.turfs[tid]["rect"]
				var c := Vector3((r[0] + r[2]) * 0.5, 0, (r[1] + r[3]) * 0.5)
				p.global_position = world.graph.nodes[world.graph.nearest_node(c)] + Vector3(0, 1.0, 0)
				phase = 1
		1:
			if t > 6.0:
				log["crews"] = _gangs("black_claw").size()
				_shot("gang_crew")
				log["turf_now"] = world.gang_turf.current
				GameState.faction_standing["black_claw"] = -60
				phase = 2
		2:
			if t > 14.0:
				var chasing := 0
				for n in _gangs("black_claw"):
					if (n as NPC).state == "chase" and (n as NPC).target == p:
						chasing += 1
				log["attacking"] = chasing
				var ds: Array = []
				for n in _gangs("black_claw"):
					ds.append("%.0f/%s" % [(n as NPC).global_position.distance_to(p.global_position), (n as NPC).state])
				log["d"] = ds
				# Sheru knocks out five members
				for i in 5:
					var n: NPC = world.gang_turf._spawn_member("black_claw", p.global_position + Vector3(8 + i, 0, 6))
					n.take_hit(500.0, p.global_position, true, p)
				log["war"] = not world.gang_turf.war.is_empty()
				phase = 3
		3:
			p.health = 100.0 if "health" in p else 0.0
			for n in _gangs("black_claw"):
				(n as NPC).take_hit(500.0, p.global_position, true, p)
			if world.gang_turf.war.is_empty() and t > 16.0:
				log["owner_after"] = GameState.turf_owner[tid]
				phase = 4
			elif t > 60.0:
				log["owner_after"] = "timeout"
				phase = 4
		4:
			world.gang_turf._try_counter_attack(p)
			log["counter_attack"] = not world.gang_turf.attack.is_empty()
			log["defenders"] = _gangs("safed_panja").size()
			for n in get_tree().get_nodes_in_group("gang"):
				n.queue_free()
			world.gang_turf.attack = {}
			# rival skirmish: two gangs next to each other start brawling
			var pp := p.global_position
			for i in 2:
				world.gang_turf._spawn_member("kutta_gang", pp + Vector3(20 + i, 0, 4))
				world.gang_turf._spawn_member("iron_horns", pp + Vector3(20 + i, 0, -4))
			phase = 5
			t = 100.0
		5:
			if t > 104.0:
				var brawl := 0
				for n in get_tree().get_nodes_in_group("gang"):
					var g := n as NPC
					if g.state == "chase" and g.target is NPC:
						brawl += 1
				log["brawling"] = brawl
				_done()

func _shot(name: String) -> void:
	var dir := OS.get_environment("SHOTS_DIR")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	var g := _gangs()
	if g.is_empty():
		return
	var f := g[0] as NPC
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.global_position = f.global_position + Vector3(4.5, 2.0, 4.5)
	cam.look_at(f.global_position + Vector3(0, 1.2, 0))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
	cam.queue_free()

func _done() -> void:
	Engine.time_scale = 1.0
	print("GANG ", log)
	var ok: bool = int(log.get("crews", 0)) >= 2 and str(log.get("turf_now", "")) == tid and int(log.get("attacking", 0)) >= 1 \
		and bool(log.get("war", false)) and str(log.get("owner_after", "")) == "safed_panja" and bool(log.get("counter_attack", false)) \
		and int(log.get("brawling", 0)) >= 2
	print("GANG ok" if ok else "GANG FAIL")
	get_tree().quit(0 if ok else 1)
