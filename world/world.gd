class_name GameWorld
extends Node3D
## The running game: city, player, camera, population, missions, cutscenes and
## HUD. Systems reach shared helpers here (spawning, actors, markers, actions).

var graph: RoadGraph
var city: Node3D
var player: Player
var camera_rig: CameraRig
var population: Population
var gang_turf: GangTurf
var stores: Stores
var cutscenes: CutscenePlayer
var hud: Node            # HUD (CanvasLayer)
var runner: Node         # MissionRunner
var tapes: AbbaTapes      # story v3: Abba's cassettes
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var sea_near: MeshInstance3D
var env: Environment
var rain: CPUParticles3D
var actors: Dictionary = {}       # actor id -> Node3D (mission/cutscene actors)
var markers: Dictionary = {}      # marker id -> {node, pos, kind}
var interiors: Node3D
var loose_props: LooseProps
var sea_fx: SeaFx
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
	Interiors.build_shared_room(interiors)
	Interiors.build_fox_office(interiors)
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
	gang_turf = GangTurf.new()
	add_child(gang_turf)
	loose_props = LooseProps.new()
	loose_props.name = "LooseProps"
	add_child(loose_props)
	loose_props.setup(graph)
	sea_fx = SeaFx.new()
	add_child(sea_fx)
	sea_fx.setup(graph)
	population.setup(self, graph)
	gang_turf.setup(self)
	stores = Stores.new()
	add_child(stores)
	stores.setup(self)
	cutscenes = CutscenePlayer.new()
	add_child(cutscenes)
	cutscenes.setup(self)
	hud = preload("res://ui/hud.gd").new()
	add_child(hud)
	hud.setup(self)
	runner = preload("res://missions/mission_runner.gd").new()
	add_child(runner)
	runner.setup(self)
	tapes = AbbaTapes.new()
	tapes.name = "AbbaTapes"
	add_child(tapes)
	tapes.setup(self)
	_spawn_world_interactables()
	Events.player_died.connect(_on_player_died)
	Events.marker_set.connect(set_marker)
	Events.marker_cleared.connect(clear_marker)
	Clock.weather_changed.connect(_on_weather)
	_on_weather(Clock.weather)
	Settings.changed.connect(_apply_gfx)
	_apply_gfx()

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

var _sky_t := 0.0

func _process(delta: float) -> void:
	# the sky, sun and fog move slowly: phones refresh them 4x a second
	# (each change re-renders the sky's light), high-end PCs every frame
	_sky_t -= delta
	if _sky_t <= 0.0:
		_sky_t = 0.0 if Settings.quality_tier() == "high" else 0.25
		_update_sky()
	_follow_sea()
	_amb_t -= delta
	if _amb_t <= 0.0:
		_amb_t = 0.5
		_update_ambience()
	if rain and camera_rig and camera_rig.cam:
		var c := get_viewport().get_camera_3d()
		if c:
			rain.global_position = c.global_position + Vector3(0, 8, 0)
			# no rain indoors: interiors (auction hall, rooms, shops) sit far above
			# the street or register themselves in the "interior" group
			rain.emitting = Clock.weather == "rain" and not is_indoors(c.global_position)
			rain.visible = rain.emitting
	GameState.last_position = player.global_position if player.vehicle == null else player.vehicle.global_position
	GameState.has_position = player.global_position.y < 100.0
	GameState.player_health = player.health
	chashma_cd = maxf(0.0, chashma_cd - delta)
	if Input.is_action_just_pressed("chashma"):
		try_chashma()

## True when p is inside an interior: the floating interiors above y=300, or
## any Area3D in the "interior" group (shops and rooms built at street level).
## Keeps the fine wave grid under the camera (snapped to its cells so the swell
## doesn't swim), and only near the coast.
func _follow_sea() -> void:
	if sea_near == null:
		sea_near = city.get_node_or_null("SeaNear") as MeshInstance3D if city else null
		if sea_near == null:
			return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c: float = sea_near.get_meta("cell", 5.0)
	var p := cam.global_position
	var cx := graph.coast_x(clampf(p.z, graph.north_z, 20.0)) if graph else p.x
	# centre the grid at most 250 m out to sea from the camera's side of the coast
	var x := minf(p.x, cx + 40.0)
	sea_near.global_position = Vector3(snappedf(x, c), Ocean.SEA_Y, snappedf(p.z, c))
	sea_near.visible = absf(p.x - cx) < 900.0

func is_indoors(p: Vector3) -> bool:
	if p.y > 300.0:
		return true
	return interior_at(p) != null

## What kind of indoors p is: the "ambience" meta of the interior volume it is
## in ("room_small", "shop", ...), "hall" for the auction hall, "" outdoors.
func interior_kind(p: Vector3) -> String:
	var a := interior_at(p)
	if a:
		return str(a.get_meta("ambience", "shop"))
	return "hall" if p.y > 300.0 else ""

func interior_at(p: Vector3) -> Area3D:
	for a: Node in get_tree().get_nodes_in_group("interior"):
		if a is Area3D:
			for cs: Node in a.get_children():
				if cs is CollisionShape3D and (cs as CollisionShape3D).shape is BoxShape3D:
					var local := (cs as Node3D).global_transform.affine_inverse() * p
					var half := ((cs as CollisionShape3D).shape as BoxShape3D).size * 0.5
					if absf(local.x) < half.x and absf(local.y) < half.y and absf(local.z) < half.z:
						return a as Area3D
	return null

# ------------------------------------------------------------ seats
## Nobody ever sits on thin air: a sitting actor is moved onto the nearest
## seat (chairs register themselves in the "seat" group), and if there is no
## seat nearby, a fitting one is placed under them (a stone bench on the sea
## front, a red plastic chair anywhere else).
func ensure_seat(a: Node3D) -> void:
	if a == null or (a is Player and (a as Player).vehicle != null):
		return
	var best: Node3D = null
	var bd := 2.2
	for s: Node3D in get_tree().get_nodes_in_group("seat"):
		var tb: Variant = s.get_meta("taken_by") if s.has_meta("taken_by") else null
		if tb != null and is_instance_valid(tb) and tb != a:
			continue
		var d := Vector2(s.global_position.x - a.global_position.x, s.global_position.z - a.global_position.z).length()
		if d < bd and absf(s.global_position.y - a.global_position.y) < 0.8:
			bd = d
			best = s
	if best == null and _distance_to_sea(a.global_position) < 30.0:
		_sit_on_sea_wall(a)
		return
	if best == null:
		var prop := "stone_bench" if _distance_to_sea(a.global_position) < 12.0 else "plastic_chair"
		var holder := Node3D.new()
		holder.name = "AutoSeat"
		add_child(holder)
		holder.global_position = a.global_position
		holder.rotation.y = a.global_rotation.y
		PropKit.inst(holder, prop, Vector3.ZERO)
		holder.add_to_group("seat")
		best = holder
	for s2: Node3D in get_tree().get_nodes_in_group("seat"):
		if s2.has_meta("taken_by") and s2.get_meta("taken_by") == a:
			s2.remove_meta("taken_by")
	best.set_meta("taken_by", a)
	a.global_position = Vector3(best.global_position.x, best.global_position.y + 0.02, best.global_position.z)
	a.global_rotation.y = best.global_rotation.y

## Marine Drive style: sit on the sea wall with the legs over the promenade side.
## The body stays on the paving right in front of the wall (physics untouched);
## only the model is lifted onto the 0.9 m wall top. Neighbours keep ~0.95 m apart.
var _wall_sitters: Array = []

const WALL_TOP := 0.9

func _sit_on_sea_wall(a: Node3D) -> void:
	var z := a.global_position.z
	_wall_sitters = _wall_sitters.filter(func(s): return is_instance_valid(s) and s != a and s.get("model") and s.model.pose == "sit")
	# someone already on the wall within a few steps: sit right beside them
	var near: Node3D = null
	for s: Node3D in _wall_sitters:
		if absf(z - s.global_position.z) < 12.0 and (near == null or absf(z - s.global_position.z) < absf(z - near.global_position.z)):
			near = s
	if near:
		var dz := z - near.global_position.z
		z = near.global_position.z + (0.95 if dz >= 0.0 else -0.95)
		for s2: Node3D in _wall_sitters:
			if s2 != near and absf(s2.global_position.z - z) < 0.9:
				z = near.global_position.z - (0.95 if dz >= 0.0 else -0.95)
	var wall_x := graph.coast_x(z) - 1.0          # wall centre line, 0.7 m thick
	var lift := WALL_TOP - 0.45                    # sit pose has its seat ~0.45 m up
	a.global_position = Vector3(wall_x + 0.35 + 0.32, a.global_position.y, z)
	a.global_rotation.y = -PI * 0.5                # facing the road, back to the sea
	var m: Variant = a.get("model")
	if m is Node3D:
		(m as Node3D).position = Vector3(0, lift, 0.3)
	_wall_sitters.append(a)

## Undo a sea-wall seat lift when someone stands up.
func clear_seat_lift(a: Node3D) -> void:
	var m: Variant = a.get("model") if a else null
	if m is Node3D:
		(m as Node3D).position = Vector3.ZERO

# ------------------------------------------------------------ ambience
var _amb_t := 0.0
var _thunder_t := 20.0

## Ambience layers follow where the camera is: inside the auction hall (it sits
## high above the map), on the sea front, or in the streets; rain on top.
func _update_ambience() -> void:
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	var p := c.global_position
	var indoors := is_indoors(p)
	var raining := Clock.weather == "rain"
	if indoors:
		Audio.layer("room", -15.0)
		var kind := interior_kind(p)
		var bed := "murmur" if kind == "hall" else ("shop" if kind == "shop" else "")
		for l: String in ["murmur", "shop"]:
			if l == bed:
				Audio.layer(l, -21.0 if cutscenes.playing else -18.0)
			else:
				Audio.layer_off(l)
		if kind == "room_small":
			# a small room at night: the city and rain heard faintly through the tin
			Audio.layer("city", -34.0)
			if Clock.weather == "rain":
				Audio.layer("rain", -20.0)
			return
		Audio.layer_off("city")
		Audio.layer_off("sea")
		Audio.layer_off("rain")
		Audio.layer_off("wind")
		return
	Audio.layer_off("room")
	Audio.layer_off("murmur")
	Audio.layer_off("shop")
	# sea front: the coast runs along the map's west side (sea plane west of x ~ 0..)
	var sea_d := _distance_to_sea(p)
	# background stays well under dialogue and engines (mix by ear: ambience is a bed, not a wall)
	Audio.layer("sea", lerpf(-11.0, -42.0, clampf(sea_d / 120.0, 0.0, 1.0)))
	Audio.layer("city", lerpf(-26.0, -16.0, clampf(sea_d / 150.0, 0.0, 1.0)))
	Audio.layer("wind", -22.0 if p.y > 25.0 else -42.0)
	if raining:
		Audio.layer("rain", -11.0)
		_thunder_t -= 0.5
		if _thunder_t <= 0.0:
			_thunder_t = randf_range(18.0, 45.0)
			Audio.play("thunder", null, randf_range(-10.0, -3.0), randf_range(0.85, 1.1))
	else:
		Audio.layer_off("rain")

func _distance_to_sea(p: Vector3) -> float:
	## The sea lies west of the coastline (Marine Drive), see RoadGraph.coast_x.
	if graph == null:
		return 1e6
	return maxf(0.0, p.x - graph.coast_x(p.z))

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
	Audio.play("slowmo")
	Music.sting("sheru_slowmo", -3.0)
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
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/sky.gdshader")
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_REALTIME if Settings.quality_tier() == "high" else Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.74, 0.82)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX keeps bright sun and white suits from clipping to flat white
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.8, 0.78, 0.72)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.25
	env.fog_sun_scatter = 0.25
	env.fog_aerial_perspective = 0.35
	env.glow_enabled = Settings.quality_tier() != "low"
	env.glow_intensity = 0.6
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = Settings.quality_tier() != "low"
	sun.directional_shadow_max_distance = 80.0
	sun.light_energy = 1.2
	sun.light_angular_distance = 0.8   # soft shadow edges
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 2.2
	add_child(sun)

## Graphics and display options from the Settings menu, applied live.
func _apply_gfx(key: String = "", _v: Variant = null) -> void:
	if env == null or sun == null:
		return
	env.glow_enabled = bool(Settings.get_value("glow", true))
	env.fog_enabled = bool(Settings.get_value("fog", true))
	var sh := str(Settings.get_value("shadows", "high"))
	sun.shadow_enabled = sh != "off"
	if sh == "low":
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 45.0
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 80.0
	if key == "" or key == "shadows":
		RenderingServer.directional_shadow_atlas_set_size(1024 if sh == "low" else 2048, true)
	get_viewport().mesh_lod_threshold = {"near": 2.0, "medium": 1.0, "far": 0.6}.get(str(Settings.get_value("draw_distance", "medium")), 1.0)
	if cutscenes and cutscenes.playing:
		cutscenes.call("_grade", true)
	else:
		env.adjustment_enabled = true
		env.adjustment_brightness = float(Settings.get_value("brightness", 1.0))
		env.adjustment_contrast = float(Settings.get_value("contrast", 1.0))
		env.adjustment_saturation = float(Settings.get_value("saturation", 1.0))
	if rain and (key == "" or key == "rain_detail"):
		rain.amount = _rain_amount()
	for id: String in markers.keys():
		var mn: Variant = markers[id]["node"]
		if is_instance_valid(mn):
			(mn as Node3D).visible = bool(Settings.get_value("markers", true))

func _rain_amount() -> int:
	return 600 if str(Settings.get_value("rain_detail", "high")) == "high" else 220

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
	var wet := 0.0 if Clock.weather == "clear" else (1.0 if Clock.weather == "rain" else 0.5)
	var sun_e := maxf(0.05, day_k) * 1.6 * (1.0 - wet * 0.55)
	sun.light_energy = lerpf(sun_e, 0.38, night)
	VehicleModel.set_lights(maxf(night, dusk * 0.6))
	sun.light_color = Color(1.0, 0.94, 0.84).lerp(Color(1.0, 0.55, 0.28), dusk).lerp(Color(0.62, 0.72, 1.0), night)
	# Mumbai air: humid, warm haze by day, sodium-orange glow by night
	var top := Color(0.30, 0.48, 0.76).lerp(Color(0.32, 0.30, 0.42), dusk * 0.6).lerp(Color(0.02, 0.03, 0.07), night)
	var hor := Color(0.86, 0.80, 0.68).lerp(Color(1.0, 0.56, 0.30), dusk * 0.8).lerp(Color(0.12, 0.10, 0.13), night)
	top = top.lerp(Color(0.42, 0.45, 0.5).lerp(Color(0.05, 0.05, 0.07), night), 0.75 * wet)
	hor = hor.lerp(Color(0.58, 0.6, 0.62).lerp(Color(0.1, 0.09, 0.1), night), 0.75 * wet)
	if sky_mat:
		sky_mat.set_shader_parameter("top_color", top)
		sky_mat.set_shader_parameter("horizon_color", hor)
		sky_mat.set_shader_parameter("ground_color", hor.darkened(0.55))
		sky_mat.set_shader_parameter("night", night)
		sky_mat.set_shader_parameter("dusk", dusk)
		sky_mat.set_shader_parameter("overcast", wet)
		sky_mat.set_shader_parameter("cloud_shade", Color(0.55, 0.57, 0.62).lerp(Color(0.62, 0.42, 0.40), dusk))
	env.fog_light_color = hor.lerp(Color(0.9, 0.85, 0.75), 0.2 * (1.0 - night))
	# fill light: sky-blue by day, warm sodium street glow by night
	env.ambient_light_color = Color(0.66, 0.72, 0.84).lerp(Color(0.62, 0.48, 0.38), night).lerp(Color(0.7, 0.72, 0.76), wet * (1.0 - night))
	env.ambient_light_energy = lerpf(0.55, 0.42, night) + wet * 0.2 * (1.0 - night)
	env.fog_density = 0.0012 + dusk * 0.0006 + wet * 0.0026
	RenderingServer.global_shader_parameter_set("night_factor", night)

func _on_weather(w: String) -> void:
	RenderingServer.global_shader_parameter_set("wetness", 0.8 if w == "rain" else 0.0)
	if w == "rain" and rain == null:
		rain = CPUParticles3D.new()
		rain.amount = _rain_amount()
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

func spawn_vehicle(cls: String, pos: Vector3, facing: Vector3 = Vector3.FORWARD, color: String = "", variant: String = "") -> Vehicle:
	var v := Vehicle.new()
	v.setup(cls, color, variant)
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
	m.visible = bool(Settings.get_value("markers", true))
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
		if act.has("beside_vehicle") and get_actor(str(act["beside_vehicle"])) is Vehicle:
			# standing at a car's kerbside door (stingers: someone talks from inside)
			pos = (get_actor(str(act["beside_vehicle"])) as Vehicle).exit_position()
		elif act.get("on_footpath", false):
			# on the footpath beside the nearest road, never in a lane or a wall
			var fr := road_spot(pos, float(act.get("along", 30.0)))
			pos = fr[0] - (fr[1] as Vector3).cross(Vector3.UP).normalized() * 3.4
		elif not act.has("pose") and not act.get("exact", false):
			pos = free_spot(pos)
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
			if npc.model.pose == "sit":
				ensure_seat(npc)
			npc.model.settle()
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
				var wid := w.get_instance_id()
				var did := dummy.get_instance_id()
				get_tree().create_timer(float(act.get("time", 4.0))).timeout.connect(func():
					var ww := instance_from_id(wid) as NPC
					if ww != null:
						ww.state = "idle"
					var dd := instance_from_id(did) as Node
					if dd != null:
						dd.queue_free())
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
			if p.model.pose == "sit":
				ensure_seat(p)
			else:
				clear_seat_lift(p)
	if act.has("reveal") or act.has("conceal"):
		var nm := str(act.get("reveal", act.get("conceal", "")))
		var nd := interiors.find_child(nm, true, false) as Node3D
		if nd:
			nd.visible = act.has("reveal")
	if act.has("hold"):
		var h := get_actor(str(act.get("actor", "player")))
		if h and h.get("model"):
			h.model.hold(str(act["hold"]), str(act.get("caller_color", "")))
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
			tgt.global_position = free_spot(tp) if (tgt is NPC and not act.get("exact", false)) else tp
			if act.has("yaw"):
				tgt.rotation.y = deg_to_rad(float(act["yaw"]))
			if act.has("face_anchor"):
				var fd := Registry.anchor_pos(str(act["face_anchor"])) - tp
				tgt.rotation.y = atan2(-fd.x, -fd.z)
				if tgt is NPC:
					(tgt as NPC).set_idle_facing(null)
	if act.has("vehicle"):
		var vid := str(act["vehicle"])
		var vp := _anchor_with_offset(act)
		var facing := Vector3.FORWARD
		if act.has("face_anchor"):
			facing = Registry.anchor_pos(str(act["face_anchor"])) - vp
		elif act.has("yaw"):
			facing = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(float(act["yaw"])))
		# story vehicles keep one look: the taxi Sheru drives is always the
		# black-and-yellow kaali-peeli (Abba's taxi 47 is one), unless a
		# mission names its own design
		if act.get("on_road", false):
			# story cars parked or idling in a real lane near the spot, never inside a building
			var rs := road_spot(vp, float(act.get("along", 30.0)))
			vp = rs[0]
			if not act.has("face_anchor") and not act.has("yaw"):
				facing = rs[1]
		var vcls := str(act.get("class", "hatchback"))
		var vvar := str(act.get("variant", "taxi_kaalipeeli" if vcls == "taxi" and str(act.get("color", "")) == "" else ""))
		var v := spawn_vehicle(vcls, vp, facing, str(act.get("color", "")), vvar)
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
	if act.has("score"):
		Music.play_score(str(act["score"]), float(act.get("score_fade", 1.5)), float(act.get("score_vol", -4.0)))
	if act.has("score_stop"):
		var sv: Variant = act["score_stop"]
		Music.stop_score(float(sv) if (sv is float or sv is int) else 2.0)
	if act.has("music_sting") and not instant:
		Music.sting(str(act["music_sting"]))
	if act.has("cash"):
		Economy.wallet = int(act["cash"])
		Events.cash_changed.emit(Economy.wallet, 0, "story")
	if act.has("polaroid") and not instant:
		hud.polaroid(Registry.format_text(str(act["polaroid"])), Color(1.0, 0.93, 0.82))
	if act.has("sfx") and not instant:
		Audio.play(str(act["sfx"]), null, float(act.get("sfx_db", 0.0)))
	if act.has("smoke_stop"):
		var ss := get_actor(str(act["smoke_stop"]))
		if ss and ss.has_node("StorySmoke"):
			for c in ss.get_node("StorySmoke").get_children():
				(c as CPUParticles3D).emitting = false
	if act.has("smoke"):
		# story fx: smoke (and with "fire": true, flames) rising from an actor,
		# e.g. a burnt-out engine; "time" seconds (0 = until the actor is freed)
		var sa := get_actor(str(act["smoke"]))
		if sa:
			_story_smoke(sa, bool(act.get("fire", false)), float(act.get("time", 0.0)), act.get("at", [0, 0.7, 0]))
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

## Story actors never stand on counters, crates, benches or car roofs: if the
## spot is inside something solid, step to the nearest clear floor nearby.
func free_spot(pos: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.45
	q.shape = cap
	for ring in 8:
		var r := ring * 0.6
		var steps := 1 if ring == 0 else 10 + ring * 2
		for k in steps:
			var a := TAU * k / steps
			var p := pos + Vector3(cos(a) * r, 0, sin(a) * r)
			q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.0, 0))
			var blocked := false
			for h: Dictionary in space.intersect_shape(q, 6):
				var col: Object = h["collider"]
				if col is StaticBody3D or col is RigidBody3D:
					blocked = true
					break
			if not blocked:
				return p
	return pos

## A kerbside lane spot on the road edge nearest `near`: [position, facing].
func road_spot(near: Vector3, along: float = 30.0) -> Array:
	var n := graph.nearest_node(near)
	var p0: Vector3 = graph.nodes[n]
	var best_dir := Vector3.FORWARD
	var best_d := INF
	var best_w := 9.0
	for nb in graph.adj[n]:
		var dir: Vector3 = (graph.nodes[nb] - p0)
		dir.y = 0.0
		var ln := dir.length()
		if ln < along * 2.0:
			continue
		dir /= ln
		var cand := p0 + dir * along
		var d := cand.distance_to(near)
		if d < best_d:
			best_d = d
			best_dir = dir
			best_w = graph.width(n, nb)
	var right := best_dir.cross(Vector3.UP).normalized()
	var pos := p0 + best_dir * along - right * (best_w * 0.5 - 1.6)   # Mumbai drives on the left
	return [pos, best_dir]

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


func _story_smoke(on: Node3D, fire: bool, secs: float, at: Array) -> void:
	var root := Node3D.new()
	root.name = "StorySmoke"
	on.add_child(root)
	root.position = Vector3(float(at[0]), float(at[1]), float(at[2]))
	# [colour, amount, lifetime, radius, gravity (drift)]
	var specs := [[Color(0.28, 0.27, 0.26, 0.55), 26, 3.2, 0.35, Vector3(0.25, 0.9, 0.1)]]
	if fire:
		specs.append([Color(1.0, 0.5, 0.12, 0.9), 22, 0.6, 0.16, Vector3(0, 1.6, 0)])
	for sp in specs:
		var p := CPUParticles3D.new()
		p.amount = int(sp[1])
		p.lifetime = float(sp[2])
		p.direction = Vector3.UP
		p.spread = 14.0
		p.initial_velocity_min = 0.5
		p.initial_velocity_max = 1.1
		p.gravity = sp[4]
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.18
		var curve := Curve.new()
		var flame: bool = float(sp[3]) < 0.2
		curve.add_point(Vector2(0, 1.0 if flame else 0.45))
		curve.add_point(Vector2(1, 0.15 if flame else 1.0))
		p.scale_amount_curve = curve
		var sm := SphereMesh.new()
		sm.radius = float(sp[3])
		sm.height = float(sp[3]) * 2.0
		sm.radial_segments = 8
		sm.rings = 4
		var m := StandardMaterial3D.new()
		m.albedo_color = sp[0]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sm.material = m
		p.mesh = sm
		root.add_child(p)
	if secs > 0.0:
		get_tree().create_timer(secs).timeout.connect(func():
			if is_instance_valid(root):
				for c in root.get_children():
					(c as CPUParticles3D).emitting = false
				get_tree().create_timer(3.5).timeout.connect(func():
					if is_instance_valid(root):
						root.queue_free()))
