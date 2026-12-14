class_name GameWorld
extends Node3D
## The running game: city, player, camera, population, missions, cutscenes and
## HUD. Systems reach shared helpers here (spawning, actors, markers, actions).

var graph: RoadGraph
var city: Node3D
var player: Player
var camera_rig: CameraRig
var population: Population
var cutscenes: CutscenePlayer
var hud: Node            # HUD (CanvasLayer)
var runner: Node         # MissionRunner
var sun: DirectionalLight3D
var env: Environment
var rain: CPUParticles3D
var actors: Dictionary = {}       # actor id -> Node3D (mission/cutscene actors)
var markers: Dictionary = {}      # marker id -> {node, pos, kind}
var interiors: Node3D
var _death_busy := false
var chashma_cd := 0.0
var _water_check_t := 0.0

func _ready() -> void:
	add_to_group("world")
	graph = RoadGraph.new()
	graph.build(Registry.layout)
	_setup_environment()
	var cb := CityBuilder.new()
	city = cb.build(self, graph, Registry.layout, Settings.quality_tier())
	interiors = Node3D.new()
	interiors.name = "Interiors"
	add_child(interiors)
	Interiors.build_auction_hall(interiors)
	player = Player.new()
	player.name = "Player"
	add_child(player)
	actors["player"] = player
	actors["sheru"] = player
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	camera_rig.target = player
	population = Population.new()
	add_child(population)
	population.setup(self, graph)
	cutscenes = CutscenePlayer.new()
	add_child(cutscenes)
	cutscenes.setup(self)
	hud = preload("res://ui/hud.gd").new()
	add_child(hud)
	hud.setup(self)
	runner = preload("res://missions/mission_runner.gd").new()
	add_child(runner)
	runner.setup(self)
	_spawn_world_interactables()
	Events.player_died.connect(_on_player_died)
	Events.marker_set.connect(set_marker)
	Events.marker_cleared.connect(clear_marker)
	Clock.weather_changed.connect(_on_weather)
	_on_weather(Clock.weather)

func start(new_game: bool) -> void:
	if new_game:
		var start_pos := Registry.anchor_pos(str(Registry.config.get("start_anchor", "SPAWN_M01")))
		player.teleport(start_pos, 0.0)
	else:
		if GameState.has_position:
			player.teleport(GameState.last_position)
		elif GameState.current_safehouse != "":
			player.teleport(Registry.anchor_pos(str(Registry.safehouses[GameState.current_safehouse]["anchor"])))
		player.health = GameState.player_health
	camera_rig.snap()
	hud.refresh_followers()
	Events.player_spawned.emit(player)
	Missions.world_ready(self)

func _process(delta: float) -> void:
	_update_sky()
	if rain and camera_rig and camera_rig.cam:
		var c := get_viewport().get_camera_3d()
		if c:
			rain.global_position = c.global_position + Vector3(0, 8, 0)
	GameState.last_position = player.global_position if player.vehicle == null else player.vehicle.global_position
	GameState.has_position = player.global_position.y < 100.0
	GameState.player_health = player.health
	chashma_cd = maxf(0.0, chashma_cd - delta)
	if Input.is_action_just_pressed("chashma"):
		try_chashma()

# ------------------------------------------------------------ chashma move

## Signature move: sunglasses on, world slows, nearby goons lose their nerve.
## Cool-down based so it stays special. Unlocked in M06.
func try_chashma() -> bool:
	if not GameState.is_unlocked("chashma") or chashma_cd > 0.0:
		if GameState.is_unlocked("chashma") and chashma_cd > 0.0:
			Events.toast.emit("Chashma thanda ho raha hai... %ds" % int(ceil(chashma_cd)))
		return false
	if cutscenes.playing or player.vehicle != null or player.dead:
		return false
	chashma_cd = 25.0
	player.model.set_glasses(true)
	player.model.pose = "chashma"
	hud.sting("chashma")
	camera_rig.shake = 0.6
	Engine.time_scale = 0.3
	Analytics.event("chashma_used")
	for n in get_tree().get_nodes_in_group("npc"):
		if n.dead or n.global_position.distance_to(player.global_position) > 12.0:
			continue
		if n.role == "goon":
			n.take_hit(n.max_health * 0.35, player.global_position, true, player)
			n.attack_cd = 3.0
		elif n.role == "ped":
			n.startle(player.global_position)
	get_tree().create_timer(1.1, true, false, true).timeout.connect(func():
		Engine.time_scale = 1.0
		if is_instance_valid(player) and player.model.pose == "chashma":
			player.model.pose = "stand")
	get_tree().create_timer(12.0, true, false, true).timeout.connect(func():
		if is_instance_valid(player) and not GameState.has_flag("chashma_always"):
			player.model.set_glasses(false))
	return true

# ------------------------------------------------------------ environment

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.35, 0.55, 0.85)
	psm.sky_horizon_color = Color(0.85, 0.8, 0.72)
	psm.ground_horizon_color = Color(0.7, 0.68, 0.62)
	psm.ground_bottom_color = Color(0.3, 0.3, 0.3)
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.8, 0.86)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.78, 0.72)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.4
	env.glow_enabled = Settings.quality_tier() != "low"
	env.glow_intensity = 0.6
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = Settings.quality_tier() != "low"
	sun.directional_shadow_max_distance = 80.0
	sun.light_energy = 1.2
	add_child(sun)

func _update_sky() -> void:
	var t := Clock.time_of_day
	var day_k := clampf(sin((t - 6.0) / 12.0 * PI), -1.0, 1.0)     # 1 at noon, <0 at night
	var elev := lerpf(-0.15, 1.2, clampf(day_k, 0.0, 1.0))
	sun.rotation = Vector3(-elev - 0.15, deg_to_rad(-35.0 + (t - 12.0) * 8.0), 0)
	var night := clampf(-day_k * 3.0 + 0.3, 0.0, 1.0) if day_k < 0.1 else 0.0
	var dusk := clampf(1.0 - absf(day_k) * 4.0, 0.0, 1.0)
	# daytime sun; at night the same light becomes a cool high moon so the
	# street stays readable on a phone screen
	if night > 0.0:
		sun.rotation = Vector3(-lerpf(elev + 0.15, 0.95, night), deg_to_rad(-60.0), 0)
	var sun_e := maxf(0.05, day_k) * 1.3 * (0.6 if Clock.weather != "clear" else 1.0)
	sun.light_energy = lerpf(sun_e, 0.32, night)
	sun.light_color = Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.6, 0.35), dusk).lerp(Color(0.62, 0.72, 1.0), night)
	var psm := env.sky.sky_material as ProceduralSkyMaterial
	var top := Color(0.35, 0.55, 0.85).lerp(Color(0.02, 0.03, 0.08), night)
	var hor := Color(0.85, 0.8, 0.72).lerp(Color(0.95, 0.55, 0.35), dusk * 0.7).lerp(Color(0.08, 0.08, 0.14), night)
	if Clock.weather != "clear":
		top = top.lerp(Color(0.45, 0.48, 0.52), 0.6 * (1.0 - night))
		hor = hor.lerp(Color(0.6, 0.62, 0.64), 0.6 * (1.0 - night))
	psm.sky_top_color = top
	psm.sky_horizon_color = hor
	env.fog_light_color = hor
	# warm sodium-lamp city glow at night instead of black
	env.ambient_light_color = Color(0.78, 0.8, 0.86).lerp(Color(0.62, 0.5, 0.42), night)
	env.ambient_light_energy = lerpf(0.9, 0.78, night)
	env.fog_density = 0.0016 + (0.0025 if Clock.weather == "rain" else 0.0)
	RenderingServer.global_shader_parameter_set("night_factor", night)

func _on_weather(w: String) -> void:
	RenderingServer.global_shader_parameter_set("wetness", 0.8 if w == "rain" else 0.0)
	if w == "rain" and rain == null:
		rain = CPUParticles3D.new()
		rain.amount = 600 if Settings.quality_tier() != "low" else 250
		rain.lifetime = 0.8
		rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		rain.emission_box_extents = Vector3(18, 1, 18)
		rain.direction = Vector3(0.1, -1, 0)
		rain.spread = 2.0
		rain.initial_velocity_min = 22.0
		rain.initial_velocity_max = 26.0
		rain.gravity = Vector3.ZERO
		var dm := BoxMesh.new()
		dm.size = Vector3(0.02, 0.6, 0.02)
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(0.75, 0.82, 0.9, 0.5)
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.material = rm
		rain.mesh = dm
		add_child(rain)
	elif w != "rain" and rain:
		rain.queue_free()
		rain = null

# ------------------------------------------------------------ spawning

func spawn_npc(cast_id: String, pos: Vector3, role: String = "ped") -> NPC:
	var n := NPC.new()
	n.setup(cast_id, role, graph)
	add_child(n)
	n.global_position = pos + Vector3(0, 0.1, 0)
	return n

func spawn_vehicle(cls: String, pos: Vector3, facing: Vector3 = Vector3.FORWARD, color: String = "") -> Vehicle:
	var v := Vehicle.new()
	v.setup(cls, color)
	add_child(v)
	v.global_position = pos + Vector3(0, 0.3, 0)
	if facing.length() > 0.01:
		v.rotation.y = atan2(-facing.x, -facing.z)
	return v

func get_actor(id: String) -> Node3D:
	if id == "" :
		return null
	var a = actors.get(id)
	if a != null and is_instance_valid(a):
		return a
	return null

func clear_actors() -> void:
	for id in actors.keys():
		if id in ["player", "sheru"]:
			continue
		var a = actors[id]
		if a and is_instance_valid(a) and not (a is Vehicle and (a as Vehicle).player_driver != null):
			a.queue_free()
	for id in actors.keys():
		if id not in ["player", "sheru"]:
			actors.erase(id)

# ------------------------------------------------------------ markers

func set_marker(id: String, pos: Vector3, kind: String) -> void:
	clear_marker(id)
	var m := ObjectiveMarker.new()
	add_child(m)
	m.setup(kind, kind == "mission")
	m.global_position = pos
	markers[id] = {"node": m, "pos": pos, "kind": kind}

func clear_marker(id: String) -> void:
	if markers.has(id):
		var n = markers[id]["node"]
		if is_instance_valid(n):
			n.queue_free()
		markers.erase(id)

# ------------------------------------------------------------ actions (cutscenes and missions)

func run_action(act: Dictionary, instant: bool = false) -> void:
	if act.has("spawn"):
		var id := str(act["spawn"])
		if actors.has(id) and is_instance_valid(actors[id]):
			actors[id].queue_free()
		var pos := _anchor_with_offset(act)
		var npc := spawn_npc(str(act.get("cast", id)), pos, str(act.get("role", "story")))
		npc.mission_tag = "mission"
		if act.has("outfit"):
			npc.model.setup(npc.cast_id, str(act["outfit"]))
		actors[id] = npc
		if act.has("yaw"):
			npc.rotation.y = deg_to_rad(float(act["yaw"]))
		if act.has("face"):
			_face(npc, str(act["face"]))
		if act.has("pose"):
			npc.model.pose = str(act["pose"])
			npc.model.animate(0, 0.016)
	if act.has("despawn"):
		var a = get_actor(str(act["despawn"]))
		if a:
			a.queue_free()
		actors.erase(str(act["despawn"]))
	if act.has("walk"):
		var w := get_actor(str(act["walk"]))
		var to := _anchor_with_offset({"anchor": act.get("to", ""), "offset": act.get("offset", [0, 0])})
		if w is NPC:
			if instant:
				w.global_position = to
			else:
				var dummy := Node3D.new()
				add_child(dummy)
				dummy.global_position = to
				(w as NPC).target = dummy
				(w as NPC).state = "follow"
				get_tree().create_timer(float(act.get("time", 4.0))).timeout.connect(func():
					if is_instance_valid(w):
						(w as NPC).state = "idle"
					dummy.queue_free())
		elif w is Player:
			if instant:
				player.teleport(to, player.rotation.y)
			else:
				var tw := create_tween()
				var from := player.global_position
				var dur := maxf(0.5, from.distance_to(to) / 2.2)
				player.rotation.y = atan2(-(to - from).x, -(to - from).z)
				tw.tween_method(func(k: float):
					player.global_position = from.lerp(to, k)
					player.model.animate(2.2, get_process_delta_time()), 0.0, 1.0, dur)
	if act.has("face"):
		if not act.has("spawn"):
			var f := get_actor(str(act["face"]))
			if f:
				_face(f, str(act.get("target", "player")))
	if act.has("pose") and not act.has("spawn"):
		var p := get_actor(str(act.get("actor", "player")))
		if p and p.get("model"):
			p.model.pose = str(act["pose"])
	if act.has("glasses"):
		var g := get_actor(str(act["glasses"]))
		if g and g.get("model"):
			g.model.set_glasses(bool(act.get("on", true)))
	if act.has("outfit"):
		if not act.has("spawn"):
			var o := get_actor(str(act.get("actor", "player")))
			if o == player:
				player.set_outfit(str(act["outfit"]))
			elif o and o.get("model"):
				o.model.setup(o.cast_id, str(act["outfit"]))
	if act.has("slowmo"):
		Engine.time_scale = 1.0 if instant else float(act["slowmo"])
	if act.has("fade"):
		hud.fade(str(act["fade"]) == "out", 0.05 if instant else float(act.get("fade_time", 0.6)))
	if act.has("title"):
		if not instant:
			hud.show_title(Registry.format_text(str(act["title"])), Registry.format_text(str(act.get("sub", ""))))
	if act.has("hide_title"):
		hud.hide_title()
	if act.has("weather"):
		Clock.set_weather(str(act["weather"]))
	if act.has("hour"):
		Clock.time_of_day = float(act["hour"])
	if act.has("teleport"):
		var tgt := get_actor(str(act["teleport"]))
		var tp := _anchor_with_offset(act)
		if tgt == player:
			player.teleport(tp, deg_to_rad(float(act.get("yaw", 0.0))))
			if act.has("face_anchor"):
				var d := Registry.anchor_pos(str(act["face_anchor"])) - tp
				player.rotation.y = atan2(-d.x, -d.z)
			camera_rig.snap()
		elif tgt:
			tgt.global_position = tp
			if act.has("yaw"):
				tgt.rotation.y = deg_to_rad(float(act["yaw"]))
	if act.has("vehicle"):
		var vid := str(act["vehicle"])
		var vp := _anchor_with_offset(act)
		var facing := Vector3.FORWARD
		if act.has("face_anchor"):
			facing = Registry.anchor_pos(str(act["face_anchor"])) - vp
		var v := spawn_vehicle(str(act.get("class", "hatchback")), vp, facing, str(act.get("color", "")))
		v.mission_owned = true
		actors[vid] = v
	if act.has("seat"):
		var who := get_actor(str(act["seat"]))
		var veh := get_actor(str(act.get("in", ""))) as Vehicle
		if who == player and veh:
			player.enter_vehicle(veh)
		elif who is NPC and veh:
			who.visible = false
			who.process_mode = Node.PROCESS_MODE_DISABLED
	if act.has("unseat"):
		var who2 := get_actor(str(act["unseat"]))
		if who2 == player:
			player.exit_vehicle(true)
		elif who2 is NPC:
			who2.visible = true
			who2.process_mode = Node.PROCESS_MODE_INHERIT
			var vv := get_actor(str(act.get("from", ""))) as Vehicle
			if vv:
				who2.global_position = vv.exit_position()
	if act.has("shake"):
		camera_rig.shake = float(act["shake"])
	if act.has("flash") and not instant:
		hud.flash(float(act["flash"]))
	if act.has("cash"):
		Economy.wallet = int(act["cash"])
		Events.cash_changed.emit(Economy.wallet, 0, "story")
	if act.has("sting"):
		if not instant:
			hud.sting(str(act["sting"]))
	if act.has("flag"):
		GameState.set_flag(str(act["flag"]))
	if act.has("drive"):
		# AI drives a mission vehicle to an anchor
		var dv := get_actor(str(act["drive"])) as Vehicle
		if dv:
			var drv := TrafficDriver.new()
			dv.add_child(drv)
			var na := graph.nearest_node(dv.global_position)
			var nb: int = graph.adj[na][0] if graph.adj[na].size() > 0 else na
			drv.setup(dv, graph, na, nb)
			drv.cruise = float(act.get("speed", 14.0))
			drv.aggressive = true
			drv.drive_to(graph.nearest_node(Registry.anchor_pos(str(act.get("to", "")))))
			dv.set_ai(drv, str(act.get("driver", "goon")))
	if act.has("follow"):
		var fl := get_actor(str(act["follow"])) as NPC
		if fl:
			fl.set_follow(get_actor(str(act.get("target", "player"))))
	if act.has("idle"):
		var il := get_actor(str(act["idle"])) as NPC
		if il:
			il.set_idle_facing(player)
	if act.has("traffic"):
		population.enabled = bool(act["traffic"])
		if not population.enabled:
			population.clear_all()
	if act.has("wanted"):
		Wanted.set_stars(int(act["wanted"]))
	if act.has("followers"):
		GameState.flags["followers_" + str(act["followers"])] = true
		hud.set_followers(int(act["followers"]))

func _face(n: Node3D, target_id: String) -> void:
	var t := get_actor(target_id)
	if t == null and Registry.has_anchor(target_id):
		var d := Registry.anchor_pos(target_id) - n.global_position
		n.rotation.y = atan2(-d.x, -d.z)
		return
	if t:
		var d2 := t.global_position - n.global_position
		n.rotation.y = atan2(-d2.x, -d2.z)
		if n is NPC:
			(n as NPC).face_target = t

func _anchor_with_offset(act: Dictionary) -> Vector3:
	var p := Vector3.ZERO
	if act.has("anchor") and str(act["anchor"]) != "":
		p = Registry.anchor_pos(str(act["anchor"]))
	elif act.has("at_actor"):
		var a := get_actor(str(act["at_actor"]))
		if a:
			p = a.global_position
	var off: Array = act.get("offset", [0, 0])
	if off.size() >= 2:
		p += Vector3(float(off[0]), 0, float(off[off.size() - 1]))
	return p

# ------------------------------------------------------------ interactables

func _spawn_world_interactables() -> void:
	for sid in Registry.shops.keys():
		var s: Dictionary = Registry.shops[sid]
		var it := Interactable.new()
		add_child(it)
		it.global_position = Registry.anchor_pos(str(s["anchor"]))
		var sells: Array = s.get("sells", [])
		if sells.is_empty():
			it.queue_free()
			continue
		var item_id := str(sells[0])
		var item: Dictionary = Registry.items.get(item_id, {})
		var price := int(item.get("price", 20))
		it.prompt = "E: %s kharido (Rs %d)" % [str(item.get("name", item_id)), price]
		var req := str(s.get("requires_flag", ""))
		it.available = func(): return req == "" or GameState.has_flag(req)
		it.on_use = func(p):
			if Economy.spend(price, "shop:" + item_id):
				p.heal(float(item.get("heal", 20)))
				Events.toast.emit("%s piya/khaya. +%d health" % [str(item.get("name", item_id)), int(item.get("heal", 20))])
	for hid in Registry.safehouses.keys():
		var h: Dictionary = Registry.safehouses[hid]
		var it2 := Interactable.new()
		add_child(it2)
		it2.global_position = Registry.anchor_pos(str(h["anchor"]))
		it2.prompt = "E: Save game (%s)" % str(h.get("name", hid))
		var flag := str(h.get("unlock_flag", ""))
		it2.available = func(): return flag == "" or GameState.has_flag(flag)
		var hid_c: String = hid
		it2.on_use = func(_p):
			if Missions.active_id != "":
				Events.toast.emit("Mission ke beech save nahi hota.")
				return
			GameState.current_safehouse = hid_c
			Clock.time_of_day = fmod(Clock.time_of_day + 6.0, 24.0)
			player.health = player.max_health
			SaveSystem.save_game()
			Events.toast.emit("Game saved. Neend poori, health full.")

# ------------------------------------------------------------ death and arrest

func _on_player_died(cause: String) -> void:
	if _death_busy:
		return
	_death_busy = true
	hud.big_message("WASTED" if cause == "wasted" else "BUSTED", "Ho gaya kaam tamaam..." if cause == "wasted" else "Havaldar ne pakad liya!")
	Engine.time_scale = 0.4
	await get_tree().create_timer(1.2, true, false, true).timeout
	Engine.time_scale = 1.0
	hud.fade(true, 0.6)
	await get_tree().create_timer(0.8).timeout
	var kind := "hospital" if cause == "wasted" else "police_station"
	var best := ""
	var best_d := INF
	for id in Registry.anchors.keys():
		if Registry.anchors[id]["kind"] == kind:
			var d: float = Registry.anchors[id]["pos"].distance_to(player.global_position)
			if d < best_d:
				best_d = d
				best = id
	var lost := Economy.penalty(float(Registry.config.get("death_penalty_fraction", 0.1)), int(Registry.config.get("death_penalty_cap", 500)), cause)
	Wanted.clear()
	Missions.on_player_down(cause)
	player.revive(Registry.anchor_pos(best) if best != "" else Registry.anchor_pos("HOSPITAL_SOUTH"))
	camera_rig.snap()
	Clock.time_of_day = fmod(Clock.time_of_day + 3.0, 24.0)
	hud.fade(false, 0.8)
	hud.big_message("", "")
	if lost > 0:
		Events.toast.emit("Bill: Rs %d" % lost)
	Events.player_respawned.emit(best)
	_death_busy = false
