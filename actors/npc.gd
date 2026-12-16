class_name NPC
extends CharacterBody3D
## Every non-player character: pedestrians, gang members, police on foot and
## story characters. Behaviour is chosen by `role`. Nobody dies: knocked-out
## characters get up again (PG-13, melee-only Part I).

signal defeated(npc: NPC)

var cast_id := "passenger"
var role := "ped"            # ped / goon / police / story / follower
var faction := ""
var model: CharacterModel
var health := 50.0
var max_health := 50.0
var dead := false            # "knocked out" (kept as `dead` so damage code is shared)
var knocked_time := 0.0
var state := "walk"          # walk / idle / flee / chase / fight / follow / talk / cower / watch
var target: Node3D = null
var flee_from_pos := Vector3.ZERO
var flee_time := 0.0
var speed_walk := 1.4
var speed_run := 4.8
var attack_cd := 0.0
var attack_damage := 7.0
var graph: RoadGraph
var route_a := -1
var route_b := -1
var route_t := 0.0
var side := 1.0
var rng := RandomNumberGenerator.new()
var hold_position := false
var bust_timer := 0.0
var protected := false       # story NPCs: never culled
var face_target: Node3D = null
var mission_tag := ""
var provoked_player := false # true if NPC swung at / attacked player first (self-defense)
const GRAVITY := 18.0

func setup(id: String, r: String, g: RoadGraph) -> void:
	cast_id = id
	role = r
	graph = g
	rng.randomize()

func _ready() -> void:
	add_to_group("npc")
	add_to_group("damageable")
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.33
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.88, 0)
	add_child(cs)
	model = CharacterModel.new()
	add_child(model)
	model.setup(cast_id)
	side = 1.0 if rng.randf() < 0.5 else -1.0
	match role:
		"ped":
			add_to_group("witness")
			health = 35.0
			speed_walk = rng.randf_range(1.1, 1.6)
			_pick_route()
			_life_init()
		"goon":
			add_to_group("hostile")
			health = 55.0
			state = "chase"
			model.pose = "fight"
			attack_damage = 7.0
		"police":
			add_to_group("police")
			add_to_group("witness")
			health = 90.0
			state = "chase"
			attack_damage = 6.0
			speed_run = 5.4
		"gang":
			add_to_group("gang")
			health = 60.0
			state = "idle"
			attack_damage = 8.0
			speed_run = 5.0
			faction = str(Registry.character(cast_id).get("faction", ""))
		"story", "follower":
			protected = true
			health = 999.0
			state = "idle"
	max_health = health

func _physics_process(delta: float) -> void:
	attack_cd = maxf(0.0, attack_cd - delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0
	if dead:
		knocked_time -= delta
		var fr := 20.0 if is_on_floor() else 1.0
		velocity.x = move_toward(velocity.x, 0, fr * delta)
		velocity.z = move_toward(velocity.z, 0, fr * delta)
		move_and_slide()
		model.animate(0, delta)
		if knocked_time <= 0.0 and role not in ["goon", "gang"]:
			_get_up()
		return
	_life(delta)
	var want := Vector3.ZERO
	match state:
		"walk": want = _walk_route(delta)
		"idle", "talk", "cower": want = Vector3.ZERO
		"flee": want = _flee(delta)
		"chase", "fight": want = _chase(delta)
		"follow": want = _follow()
		"watch": want = _watch(delta)
		"activity": want = _activity(delta)
	velocity.x = move_toward(velocity.x, want.x, 25 * delta)
	velocity.z = move_toward(velocity.z, want.z, 25 * delta)
	move_and_slide()
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), minf(1.0, 10 * delta))
	elif face_target and is_instance_valid(face_target):
		var to := face_target.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, 6 * delta))
	model.animate(flat.length(), delta)
	if global_position.y < -3.0:
		if protected:
			global_position = graph.nodes[graph.nearest_node(global_position)] + Vector3(6, 0.5, 6)
		else:
			queue_free()

# ------------------------------------------------------------ behaviours

func _pick_route() -> void:
	if graph == null:
		return
	route_a = graph.nearest_node(global_position)
	route_b = graph.random_next(route_a, -1, rng)
	route_t = 0.0

func _walk_route(delta: float) -> Vector3:
	if graph == null or route_a < 0 or route_b < 0:
		return Vector3.ZERO
	var target_p := graph.sidewalk_point(route_a, route_b, route_t, side)
	var to := target_p - global_position
	to.y = 0
	if to.length() < 1.2:
		var seg_len := graph.nodes[route_a].distance_to(graph.nodes[route_b])
		route_t += 6.0 / maxf(seg_len, 1.0)
		if route_t >= 1.0:
			var nxt := graph.random_next(route_b, route_a, rng)
			route_a = route_b
			route_b = nxt
			route_t = 0.0
			side = 1.0 if rng.randf() < 0.5 else -1.0
	return to.normalized() * speed_walk

func _flee(delta: float) -> Vector3:
	flee_time -= delta
	if flee_time <= 0.0:
		state = "walk"
		_pick_route()
		return Vector3.ZERO
	var away := global_position - flee_from_pos
	away.y = 0
	return away.normalized() * speed_run

func _chase(_delta: float) -> Vector3:
	if role == "gang" and target is Player and Missions.active_id != "":
		target = null   # street gangs never jump Sheru in the middle of a story mission
	if role == "gang" and (target == null or not is_instance_valid(target) or (target is NPC and (target as NPC).dead)):
		target = null
		state = "idle"
		model.pose = "stand"
		return Vector3.ZERO
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group("player")
		if target == null:
			return Vector3.ZERO
	var tpos := target.global_position
	var to := tpos - global_position
	to.y = 0
	var dist := to.length()
	if role == "police":
		if Wanted.stars <= 0:
			state = "walk"
			_pick_route()
			return Vector3.ZERO
		if Wanted.can_unit_see(self, tpos):
			Wanted.report_seen(tpos)
		elif Wanted.searching and Wanted.last_seen_pos != Vector3.ZERO:
			var spos := Wanted.last_seen_pos
			var sto := spos - global_position
			sto.y = 0
			if sto.length() > 3.5:
				return sto.normalized() * speed_run * 0.85
			return Vector3.ZERO
		var p := target as Player
		if p and p.vehicle == null and dist < 1.8:
			bust_timer += get_physics_process_delta_time()
			if bust_timer > 1.6 and Vector3(p.velocity.x, 0, p.velocity.z).length() < 2.5:
				p.die("busted")
				bust_timer = 0.0
		else:
			bust_timer = maxf(0.0, bust_timer - get_physics_process_delta_time())
	if role == "ped" and carjack_reaction == "fight" and target is Player and (target as Player).vehicle != null:
		if dist > 14.0:
			carjack_reaction = "gave_up"
			_bark("carjack_call")
			_start_report(target, 6.0)
			return Vector3.ZERO
		return to.normalized() * speed_run   # runs after the car, banging on it
	if target is Player and (target as Player).vehicle != null:
		return _police_vs_car(target as Player, to, dist)
	if dist > 1.5:
		return to.normalized() * speed_run * (1.0 if dist > 3.0 else 0.6)
	if attack_cd <= 0.0:
		attack_cd = rng.randf_range(0.9, 1.6)
		model.punch(rng.randf() < 0.25)
		var tid := target.get_instance_id()   # id, not the node: the target may be freed first
		get_tree().create_timer(0.15).timeout.connect(func():
			var t := instance_from_id(tid) as Node3D
			if t != null and is_instance_valid(self) and not dead and t.global_position.distance_to(global_position) < 2.1 and t.has_method("take_hit"):
				if t.is_in_group("player") and role != "police":
					provoked_player = true
				t.take_hit(attack_damage, global_position, false, self)
		)
	return Vector3.ZERO

## Police on foot against a player in a vehicle (goons just keep back):
## - car stopped or crawling: run to the driver's door, yank it open and drag
##   Sheru out, then the normal arrest takes over unless he breaks free;
## - car coming at them: dive out of its path;
## - car moving: keep up alongside at a few metres and keep reporting it.
var door_t := 0.0

func _police_vs_car(p: Player, to: Vector3, dist: float) -> Vector3:
	var v := p.vehicle as Vehicle
	if role != "police" or v == null:
		return Vector3.ZERO if dist < 6.0 else to.normalized() * speed_run
	var vel := v.linear_velocity
	vel.y = 0.0
	var spd := vel.length()
	# dodge: the car is coming at me
	if spd > 6.0 and dist < 10.0:
		var away := global_position - v.global_position
		away.y = 0.0
		if vel.normalized().dot(away.normalized()) > 0.75:
			door_t = 0.0
			var side := vel.normalized().cross(Vector3.UP)
			if side.dot(away) < 0.0:
				side = -side
			return side.normalized() * speed_run * 1.3
	if spd < 2.5:
		var door := v.exit_position()
		var td := door - global_position
		td.y = 0.0
		if td.length() > 1.2:
			door_t = 0.0
			return td.normalized() * speed_run
		face_target = v
		door_t += get_physics_process_delta_time()
		if door_t > 1.1:
			door_t = 0.0
			Audio.play_varied("car_door", door, -3.0)
			Events.toast.emit("Police ne darwaza khol ke bahar kheench liya!")
			p.exit_vehicle(true)
			p.model.hit_react(true, true)
			bust_timer = 0.9      # the cuffs come out right away; run or fight to break free
			target = p
		return Vector3.ZERO
	door_t = 0.0
	if dist < 5.0:
		return Vector3.ZERO
	return to.normalized() * speed_run

func _follow() -> Vector3:
	if target == null or not is_instance_valid(target):
		return Vector3.ZERO
	var goal := target.global_position
	if follow_slot != Vector3.ZERO:
		# escort formation: keep a slot beside/behind the target, turned with it
		var fb: Basis = target.global_transform.basis
		var tm = target.get("model")
		if tm is Node3D:
			fb = (tm as Node3D).global_transform.basis
		var flat := Vector3(fb.z.x, 0, fb.z.z).normalized()
		if flat.length() < 0.1:
			flat = Vector3.BACK
		var right := Vector3.UP.cross(flat).normalized()
		goal = target.global_position + right * follow_slot.x + flat * follow_slot.z
	var to := goal - global_position
	to.y = 0
	var d := to.length()
	if d > 30.0:
		global_position = goal
		return Vector3.ZERO
	var stop_r := 0.6 if follow_slot != Vector3.ZERO else 2.2
	if d < stop_r:
		if follow_slot != Vector3.ZERO and target.has_method("get") :
			face_target = null
		return Vector3.ZERO
	var tv = target.get("velocity")
	var tspeed: float = (tv as Vector3).length() if tv is Vector3 else 0.0
	var spd := speed_run if d > 6.0 else clampf(maxf(tspeed, d * 1.6), 1.2, speed_run)
	return to.normalized() * spd

func _can_see(t: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.6, 0), t.global_position + Vector3(0, 1.2, 0), 1)
	return space.intersect_ray(q).is_empty()

# ------------------------------------------------------------ reactions

func take_hit(dmg: float, from: Vector3, heavy: bool, attacker: Node = null) -> void:
	if dead:
		return
	health -= dmg
	Events.combat_hit.emit(self, dmg, attacker)
	Audio.play_varied("punch_heavy" if heavy or dmg > 20.0 else "punch_light", global_position)
	var push := global_position - from
	push.y = 0
	var to_att := -push.normalized()
	model.hit_react(heavy, (-global_transform.basis.z).dot(to_att) > 0.0)
	if attacker is VehicleBody3D or (attacker and attacker.get("vehicle") != null and dmg > 20.0):
		# struck by a car: thrown along the car's path and up, then down hard
		velocity += push.normalized() * minf(dmg * 0.3, 11.0) + Vector3.UP * minf(dmg * 0.1, 4.5)
		health = minf(health, 0.0)
	else:
		velocity += push.normalized() * (6.0 if heavy else 3.0)
	# stagger: a hit interrupts the next attack (no instant counter-punch)
	attack_cd = maxf(attack_cd, 0.9 if heavy else 0.55)
	if activity == "police_call":
		cancel_report()
	if attacker and attacker.is_in_group("player"):
		if role == "police":
			Events.crime_committed.emit("assault_police", global_position, self)
		elif not provoked_player and role in ["ped", "gang"]:
			var crime_kind := "assault_ko" if health <= 0.0 else ("assault_heavy" if heavy else "assault_slap")
			Events.crime_committed.emit(crime_kind, global_position, self)
		_alert_nearby(attacker)
	if role == "ped" and health > 0.0:
		flee_from(attacker if attacker is Node3D else null)
	_gather_watchers()
	if health <= 0.0:
		knock_out()
	elif role in ["goon", "police", "gang"]:
		state = "chase"
		if attacker is Node3D:
			target = attacker
	if role == "gang":
		_gang_hit(attacker)

func knock_out() -> void:
	if activity == "police_call":
		cancel_report()
	Audio.crowd_react(global_position)
	_weighty_fall()
	dead = true
	knocked_time = 8.0
	model.pose = "knocked"
	# never fall on top of someone already down: slide clear and lie pointing away
	for o in get_tree().get_nodes_in_group("npc"):
		if o != self and o is NPC and (o as NPC).dead:
			var d: Vector3 = global_position - (o as NPC).global_position
			d.y = 0.0
			if d.length() < 1.9:
				var away := d.normalized() if d.length() > 0.05 else Vector3(1, 0, 0)
				global_position = (o as NPC).global_position + away * 1.9 + Vector3(0, global_position.y - (o as NPC).global_position.y, 0)
				rotation.y = atan2(-away.x, -away.z)
	remove_from_group("damageable")
	defeated.emit(self)

## Weight on a knockdown: a split-second hit-stop on the blow, the body hits
## the ground a beat later with a thud and a puff of dust, the camera jolts.
func _weighty_fall() -> void:
	var world := get_tree().get_first_node_in_group("world")
	var in_cut: bool = world != null and world.cutscenes.playing
	if is_equal_approx(Engine.time_scale, 1.0) and not in_cut:
		Engine.time_scale = 0.2
		get_tree().create_timer(0.07, true, false, true).timeout.connect(func():
			if is_equal_approx(Engine.time_scale, 0.2):
				Engine.time_scale = 1.0)
	var nid := get_instance_id()
	get_tree().create_timer(0.32).timeout.connect(func():
		var me := instance_from_id(nid) as NPC
		if me == null:
			return
		Audio.play_varied("body_fall", me.global_position, -4.0)
		var dust := CPUParticles3D.new()
		dust.one_shot = true
		dust.amount = 10
		dust.lifetime = 0.7
		dust.explosiveness = 0.9
		dust.direction = Vector3.UP
		dust.spread = 70.0
		dust.initial_velocity_min = 0.6
		dust.initial_velocity_max = 1.6
		dust.gravity = Vector3(0, -1.5, 0)
		var sm := SphereMesh.new()
		sm.radius = 0.12
		sm.height = 0.24
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.62, 0.57, 0.5, 0.5) if Clock.weather != "rain" else Color(0.7, 0.75, 0.8, 0.4)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.material = m
		dust.mesh = sm
		me.add_child(dust)
		dust.position = Vector3(0, 0.15, 0)
		dust.emitting = true
		me.get_tree().create_timer(1.2).timeout.connect(dust.queue_free)
		var w2 := me.get_tree().get_first_node_in_group("world")
		if w2 and w2.camera_rig and me.global_position.distance_to(w2.player.global_position) < 12.0:
			w2.camera_rig.shake = maxf(w2.camera_rig.shake, 0.25))

func _get_up() -> void:
	dead = false
	health = max_health * 0.5
	model.pose = "stand"
	add_to_group("damageable")
	if role == "ped":
		flee_from(null)

func flee_from(n: Node) -> void:
	if protected:
		return
	if activity == "police_call" and n != null:
		cancel_report()
	elif activity != "" and activity != "police_call":
		_clear_activity()
	if model and model.held_id != "":
		model.hold("")
		if model.pose == "phone_video":
			model.pose = "stand"
	state = "flee"
	flee_time = 6.0
	flee_from_pos = n.global_position if n is Node3D else global_position + Vector3(1, 0, 0)

func startle(from: Vector3) -> void:
	if role != "ped" or dead:
		return
	var away := global_position - from
	away.y = 0
	velocity += away.normalized() * 4.0

func _alert_nearby(attacker: Node) -> void:
	for n in get_tree().get_nodes_in_group("npc"):
		if n == self or n.dead:
			continue
		if n.global_position.distance_to(global_position) < 6.0:
			if n.role == "ped":
				n.flee_from(attacker)

# ------------------------------------------------------------ crowds watch fights

## A fight draws a ring of onlookers: people 6-40 m away walk up to 6-8.5 m,
## stop, face it, and about a third hold their phones up to film it. They drift
## back to their day ~18 s after the last blow.
var watch_pos := Vector3.ZERO
var watch_center := Vector3.ZERO
var watch_time := 0.0
var filming := false
static var _last_gather := 0.0

func _gather_watchers() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_gather < 1.5:
		return
	_last_gather = now
	for n in get_tree().get_nodes_in_group("npc"):
		if n is NPC and n != self:
			var d: float = (n as NPC).global_position.distance_to(global_position)
			if d > 6.0 and d < 40.0:
				(n as NPC).watch_fight(global_position)

func watch_fight(center: Vector3) -> void:
	if role != "ped" or dead or protected or state == "flee" or activity == "police_call":
		return
	# a carjack victim busy fighting, filming or calling keeps at it (a crash
	# nearby, e.g. the car bumping a kerb, must not turn them into a watcher)
	if state == "chase" or activity == "carjack_photo" or carjack_reaction in ["fight", "photo", "call", "gave_up"]:
		return
	if activity != "":
		_clear_activity()
	if state != "watch" and rng.randf() < 0.25:
		_bark("fight")
	watch_center = center
	watch_time = 18.0
	if state != "watch":
		var dir := global_position - center
		dir.y = 0.0
		if dir.length() < 0.1:
			dir = Vector3(1, 0, 0)
		dir = dir.normalized().rotated(Vector3.UP, rng.randf_range(-0.35, 0.35))
		watch_pos = center + dir * rng.randf_range(6.0, 8.5)
		filming = rng.randf() < 0.35
	state = "watch"

func _watch(delta: float) -> Vector3:
	watch_time -= delta
	if watch_time <= 0.0:
		_stop_watching()
		return Vector3.ZERO
	var to := watch_pos - global_position
	to.y = 0.0
	if to.length() > 0.8:
		if model.pose == "phone_video":
			model.pose = "stand"
		return to.normalized() * speed_walk * 1.3
	var tc := watch_center - global_position
	rotation.y = lerp_angle(rotation.y, atan2(-tc.x, -tc.z), minf(1.0, 5.0 * delta))
	if filming and model.held_id != "phone":
		model.hold("phone")
		model.pose = "phone_video"
	return Vector3.ZERO

func _stop_watching() -> void:
	if model.held_id != "":
		model.hold("")
	if model.pose == "phone_video":
		model.pose = "stand"
	state = "walk"
	_pick_route()

var follow_slot := Vector3.ZERO   # escort position relative to the target's facing

func set_follow(t: Node3D, slot: Vector3 = Vector3.ZERO) -> void:
	target = t
	follow_slot = slot
	state = "follow"

func set_idle_facing(t: Node3D) -> void:
	state = "idle"
	face_target = t

# ------------------------------------------------------------ v0.6 street life
## Pedestrians have a day: a persona picked by the hour (morning joggers and
## commuters, afternoon strollers, evening chai chats, night owls on phones),
## little activities on the way (phone calls while walking, checking the phone,
## stopping to chat with someone, looking in a shop window), umbrellas or a
## hurried walk in the rain, shouts at cars that nearly hit them, crowds and
## phones out at crashes, someone calling the police when they see a crime,
## and fans who stop Sheru for a selfie. All data in data/street_life.json.
var persona := ""
var life_t := 8.0
var activity := ""
var activity_time := 0.0
var chat_partner: NPC = null
var chat_spot := Vector3.ZERO
var female := false
var voice_id := "ped_m"
var umbrella_pref := false
var _base_walk := 1.4
var _sense_t := 0.0
var _talk_t := 0.0
var _was_rain := false
static var _last_police_call := -100.0
static var _last_fan := -100.0

func _life_init() -> void:
	var sl: Dictionary = Registry.street_life
	if sl.is_empty():
		return
	var c: Dictionary = Registry.cast.get(cast_id, {})
	female = bool(c.get("female", false)) or str(c.get("style", "")) == "saree"
	voice_id = ("ped_f" if female else "ped_m") + ("2" if rng.randf() < 0.5 else "")
	persona = _pick_persona(sl)
	var pd: Dictionary = sl.get("personas", {}).get(persona, {})
	var sp: Array = pd.get("speed", [1.1, 1.6])
	_base_walk = rng.randf_range(float(sp[0]), float(sp[1]))
	speed_walk = _base_walk
	umbrella_pref = rng.randf() < float(sl.get("rain", {}).get("umbrella", 0.6))
	var ev: Array = sl.get("activity_every", [14, 40])
	life_t = rng.randf_range(float(ev[0]) * 0.3, float(ev[1]))
	_was_rain = Clock.weather == "rain"
	Events.street_incident.connect(_on_street_incident)
	Events.crime_committed.connect(_on_crime_seen)

func _pick_persona(sl: Dictionary) -> String:
	var h := Clock.time_of_day
	if h < 5.0:
		h += 24.0
	for slot: Dictionary in sl.get("schedule", []):
		if h >= float(slot.get("from", 0)) and h < float(slot.get("to", 24)):
			var mix: Dictionary = slot.get("mix", {})
			var r := rng.randf()
			for k: String in mix.keys():
				r -= float(mix[k])
				if r <= 0.0:
					return k
			return str(mix.keys()[0]) if not mix.is_empty() else "stroller"
	return "stroller"

func _life(delta: float) -> void:
	if role != "ped" or dead or persona == "":
		return
	_sense_t -= delta
	if _sense_t <= 0.0:
		_sense_t = rng.randf_range(0.25, 0.4)
		_sense()
	var rain := Clock.weather == "rain"
	if rain and not _was_rain and rng.randf() < 0.2:
		_bark("rain")
	_was_rain = rain
	# a call while walking: phone at the ear, still on the move
	if activity == "phone_call" and state == "walk":
		activity_time -= delta
		if activity_time <= 0.0:
			_clear_activity()
	if model.pose == "umbrella" and model.held_id != "umbrella":
		model.pose = "stand"
	if state != "walk":
		return
	if rain and umbrella_pref and model.held_id == "" and activity == "":
		model.hold("umbrella")
		model.pose = "umbrella"
	elif not rain and model.held_id == "umbrella":
		model.hold("")
		model.pose = "stand"
	var hurry := float(Registry.street_life.get("rain", {}).get("hurry", 1.35))
	speed_walk = _base_walk * (hurry if rain and model.held_id != "umbrella" and persona != "jogger" else 1.0)
	if activity == "":
		life_t -= delta
		if life_t <= 0.0:
			_start_activity()

func _start_activity() -> void:
	var sl: Dictionary = Registry.street_life
	var ev: Array = sl.get("activity_every", [14, 40])
	life_t = rng.randf_range(float(ev[0]), float(ev[1]))
	var acts: Dictionary = sl.get("personas", {}).get(persona, {}).get("activities", {})
	var kind := ""
	var r := rng.randf()
	for k: String in acts.keys():
		r -= float(acts[k])
		if r <= 0.0:
			kind = k
			break
	if kind == "" or (model.held_id == "umbrella" and kind in ["phone_call", "check_phone"]):
		return
	var tr: Array = sl.get("activity_time", {}).get(kind, [6, 10])
	var t := rng.randf_range(float(tr[0]), float(tr[1]))
	match kind:
		"phone_call":
			activity = kind
			activity_time = t
			model.hold("phone")
			model.on_phone = true
			_bark("phone_call")
		"check_phone":
			_begin(kind, t)
			model.hold("phone")
			model.pose = "phone_video"
		"chat":
			var other := _chat_partner_near()
			if other == null:
				return
			_begin(kind, t)
			other._begin(kind, t)
			chat_partner = other
			other.chat_partner = self
			var mid := (global_position + other.global_position) * 0.5
			var dir := other.global_position - global_position
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 0.1 else Vector3(1, 0, 0)
			chat_spot = mid - dir * 0.65
			other.chat_spot = mid + dir * 0.65
			other._talk_t = 2.6
		"window", "stretch":
			_begin(kind, t)

func _begin(kind: String, t: float) -> void:
	if model.held_id != "":
		model.hold("")
	model.on_phone = false
	activity = kind
	activity_time = t
	_talk_t = 0.0
	state = "activity"
	chat_spot = global_position

func _chat_partner_near() -> NPC:
	for n in get_tree().get_nodes_in_group("npc"):
		if n is NPC and n != self:
			var o := n as NPC
			if o.role == "ped" and not o.dead and o.state == "walk" and o.activity == "" and o.persona != "jogger" \
					and o.global_position.distance_to(global_position) < 6.0:
				return o
	return null

func _activity(delta: float) -> Vector3:
	# a carjacked owner calls about the stolen car after you have driven off, so
	# distance never cancels their call (only street witnesses lose interest)
	if activity == "police_call" and carjack_reaction == "" and _report_target != null and is_instance_valid(_report_target):
		if global_position.distance_to(_report_target.global_position) > Wanted.witness_leave_cancel_dist():
			cancel_report()
			state = "walk"
			_pick_route()
			return Vector3.ZERO
	activity_time -= delta
	if activity_time <= 0.0:
		var was := activity
		var ft := face_target
		_clear_activity()
		if was == "carjack_photo" and not dead:
			_start_report(ft if ft else get_tree().get_first_node_in_group("player"), 6.0)
		return Vector3.ZERO
	match activity:
		"chat":
			if chat_partner == null or not is_instance_valid(chat_partner) or chat_partner.activity != "chat":
				_clear_activity()
				return Vector3.ZERO
			var to := chat_spot - global_position
			to.y = 0.0
			if to.length() > 0.25:
				return to.normalized() * speed_walk
			face_target = chat_partner
			# take turns: one talks with their hands, the other listens and nods
			_talk_t -= delta
			if _talk_t <= -2.6:
				_talk_t = 2.6
				if rng.randf() < 0.35:
					_bark("chat")
			model.pose = "talk" if _talk_t > 0.0 else "stand"
		"window":
			# turn to the shop fronts on this side of the street
			if graph and route_a >= 0 and route_b >= 0:
				var d := graph.nodes[route_b] - graph.nodes[route_a]
				var perp := Vector3(-d.z, 0, d.x).normalized() * side
				rotation.y = lerp_angle(rotation.y, atan2(perp.x, perp.z), minf(1.0, 4.0 * delta))
		"fan", "police_call", "carjack_photo":
			if face_target and is_instance_valid(face_target):
				var tf := face_target.global_position - global_position
				rotation.y = lerp_angle(rotation.y, atan2(-tf.x, -tf.z), minf(1.0, 6.0 * delta))
	return Vector3.ZERO

## v0.7: the owner of a car Sheru takes reacts like a person, not a siren.
## Some fight him, some run off shouting, some ring the police on the spot,
## some film him first and then call. Only a call that goes through brings
## the police.
var _report_kind := ""
var _report_pos := Vector3.ZERO
var _report_inc_key := 0
var _report_target: Node3D = null
var _carjack_car: Node3D
var carjack_reaction := ""

func carjacked(by: Node, car: Node) -> void:
	if dead:
		return
	_carjack_car = car as Node3D
	var r := rng.randf()
	var cfg: Dictionary = Registry.street_life.get("carjack", {})
	var p_fight := float(cfg.get("fight", 0.3))
	var p_flee := float(cfg.get("flee", 0.25))
	var p_call := float(cfg.get("call", 0.25))
	if OS.has_environment("CARJACK_FORCE"):
		carjack_reaction = OS.get_environment("CARJACK_FORCE")
	elif r < p_fight:
		carjack_reaction = "fight"
	elif r < p_fight + p_flee:
		carjack_reaction = "flee"
	elif r < p_fight + p_flee + p_call:
		carjack_reaction = "call"
	else:
		carjack_reaction = "photo"
	model.hit_react(true, true)   # hauled out of the seat
	match carjack_reaction:
		"fight":
			_bark("carjack_fight")
			provoked_player = true
			target = by as Node3D
			state = "chase"
			model.pose = "fight"
			attack_damage = 5.0
			speed_run = 4.6
		"flee":
			_bark("carjack_flee")
			flee_from(by)
			flee_time = 8.0
		"call":
			_bark("carjack_shout")
			_start_report(by, 7.0)
		"photo":
			_bark("carjack_shout")
			_clear_activity()
			_begin("carjack_photo", 2.4)
			face_target = by as Node3D
			model.hold("phone")
			model.pose = "phone_video"
			get_tree().create_timer(0.9, false).timeout.connect(func():
				if is_instance_valid(self) and not dead and activity == "carjack_photo":
					Audio.play("camera_click", global_position, -4.0))

func start_crime_call(by: Node3D, t: float, kind: String, pos: Vector3, inc_key: int) -> void:
	if role != "ped" or dead or activity == "police_call":
		return
	_clear_activity()
	_begin("police_call", t)
	face_target = by
	model.hold("phone")
	model.on_phone = true
	_report_kind = kind
	_report_pos = pos
	_report_inc_key = inc_key
	_report_target = by
	Wanted.set_witness_calling(get_instance_id(), true)
	_bark("police_call")

func cancel_report() -> void:
	if _report_kind == "" and activity != "police_call":
		return
	_report_kind = ""
	_report_inc_key = 0
	_report_target = null
	Wanted.set_witness_calling(get_instance_id(), false)
	if activity == "police_call":
		activity = ""
		activity_time = 0.0
		if model:
			model.on_phone = false
			if model.held_id == "phone":
				model.hold("")
			if model.pose in ["talk", "phone_video", "phone_ear"]:
				model.pose = "stand"
		face_target = null
		if state == "activity":
			state = "walk"
			_pick_route()

func _start_report(by: Node, t: float) -> void:
	_clear_activity()
	_begin("police_call", t)
	face_target = by as Node3D
	model.hold("phone")
	model.on_phone = true
	_report_kind = "vehicle_theft"
	_report_pos = global_position
	_report_inc_key = 0
	_report_target = by as Node3D
	Wanted.set_witness_calling(get_instance_id(), true)
	get_tree().create_timer(1.2, false).timeout.connect(func():
		if is_instance_valid(self) and not dead and activity == "police_call":
			_bark("carjack_call"))

func _clear_activity() -> void:
	var was := activity
	var finished := activity_time <= 0.0
	activity = ""
	activity_time = 0.0
	if model:
		model.on_phone = false
		if model.held_id in ["phone"]:
			model.hold("")
		if model.pose in ["talk", "phone_video", "phone_ear"]:
			model.pose = "stand"
	face_target = null
	var p := chat_partner
	chat_partner = null
	if p and is_instance_valid(p) and p.activity == "chat":
		p._clear_activity()
	if state == "activity":
		state = "walk"
		_pick_route()
	if was == "police_call":
		Wanted.set_witness_calling(get_instance_id(), false)
		var rkind := _report_kind
		var rpos := _report_pos
		var rkey := _report_inc_key
		_report_kind = ""
		_report_inc_key = 0
		_report_target = null
		if not dead and finished and rkind != "":
			if rkind == "vehicle_theft" and carjack_reaction != "":
				Events.crime_committed.emit(rkind, global_position, self)
			else:
				Wanted.commit_witness_report(rkind, rpos, rkey)
		flee_from(null)

## Every ~0.3 s: cars coming at us, and Sheru walking past.
func _sense() -> void:
	if state == "flee" or (state == "chase" and carjack_reaction == "fight"):
		return
	for v in get_tree().get_nodes_in_group("vehicles"):
		var vv := v as Node3D
		var off := global_position - vv.global_position
		off.y = 0.0
		if off.length() > 7.0:
			continue
		var vel: Vector3 = (v as RigidBody3D).linear_velocity if v is RigidBody3D else Vector3.ZERO
		vel.y = 0.0
		if vel.length() < 6.5:
			continue
		var along := off.dot(vel.normalized())
		var lateral := (off - vel.normalized() * along).length()
		if along > 0.0 and along < 6.0 and lateral < 2.2:
			if activity == "carjack_photo" or activity == "police_call":
				# filming the thief or on the phone to the police: jump
				# aside but keep the evidence / the call going
				startle(vv.global_position)
				return
			_clear_activity()
			startle(vv.global_position)
			_bark("near_miss")
			flee_from(vv)
			flee_time = 2.0
			return
	if state != "walk" or activity != "":
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_fan < 35.0:
		return
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl == null or pl.get("vehicle") != null or Wanted.stars > 0 or Missions.active_id != "":
		return
	if not GameState.is_mission_done("M16"):
		return   # nobody knows poor old Sheru yet: fans only after he becomes the gully's don (M16)
	if pl.global_position.distance_to(global_position) < 4.5 and rng.randf() < 0.3:
		_last_fan = now
		_begin("fan", 5.0)
		face_target = pl
		model.hold("phone")
		model.pose = "phone_video"
		_bark("fan")
		Audio.play("camera_click", global_position, -6.0)

func _on_street_incident(kind: String, pos: Vector3, _src: Node) -> void:
	if role != "ped" or dead or not is_inside_tree():
		return
	var d := global_position.distance_to(pos)
	if d > 32.0 or state == "flee":
		return
	if carjack_reaction in ["fight", "photo", "call", "gave_up"]:
		return
	if kind == "carjack" and _src != self:
		if d < 22.0 and rng.randf() < 0.5:
			_clear_activity()
			watch_fight(pos)
			watch_time = 6.0
		return
	if kind == "crash":
		if d < 9.0:
			_clear_activity()
			startle(pos)
		if rng.randf() < 0.3:
			_bark("crash")
		if rng.randf() < 0.4:
			_clear_activity()
			watch_fight(pos)
			watch_time = 10.0

func _on_crime_seen(_kind: String, pos: Vector3, victim: Node) -> void:
	# Preserve synthetic null-victim events (tests/street_life.tscn); real crimes
	# are dispatched with LOS/FOV via Wanted._dispatch_civilian_witnesses.
	if victim != null:
		return
	if role != "ped" or dead or not is_inside_tree():
		return
	if Wanted.enabled == false:
		return
	var d := global_position.distance_to(pos)
	if d < 8.0 or d > 30.0 or state == "flee":
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_police_call < 10.0:
		return
	_last_police_call = now
	_clear_activity()
	_begin("police_call", 6.0)
	model.hold("phone")
	model.on_phone = true
	_bark("police_call")

func _bark(kind: String) -> void:
	var lst: Array = Registry.street_life.get("barks", {}).get(kind, [])
	if lst.is_empty():
		return
	var b: Dictionary = lst[rng.randi() % lst.size()]
	var t := str(b.get("f", b.get("t", ""))) if female else str(b.get("t", ""))
	Audio.bark(voice_id, t, global_position)

# ------------------------------------------------------------ v0.6 gang members
## Gang members hang out in twos and threes on their turf, in their colours.
## What they do depends on Sheru's standing with their gang: friendly crews
## nod him through, neutral ones stare and warn him off if he crowds them,
## hostile ones (or any during a war) jump him. They brawl with rival gangs on
## sight. GangTurf spawns them and runs wars and counter-attacks.
var gang_war := false
var _crowd_t := 0.0
var _warned := false
signal gang_knocked(n: NPC)

func gang_tick(delta: float, player: Node3D) -> void:
	# street crews leave Sheru alone while a story mission plays (its own
	# goons do the fighting); one already swinging backs off
	if mission_tag == "" and Missions.active_id != "":
		if state == "chase" and target == player:
			target = null
			state = "idle"
			model.pose = "stand"
		return
	if dead or state == "chase":
		return
	# rival gang member close by: go for them
	for o in get_tree().get_nodes_in_group("gang"):
		var g := o as NPC
		if g == self or g.dead or g.faction == faction:
			continue
		if g.global_position.distance_to(global_position) < 12.0:
			target = g
			state = "chase"
			model.pose = "fight"
			return
	if player == null:
		return
	var d := player.global_position.distance_to(global_position)
	var st := int(GameState.faction_standing.get(faction, 0))
	var cfg: Dictionary = Registry.turf_cfg.get("standing", {})
	if faction == "safed_panja":
		st = 100
	if gang_war or st <= int(cfg.get("hostile", -30)):
		if player.get("vehicle") == null and (d < 18.0 or (d < 45.0 and _can_see(player))):
			target = player
			provoked_player = true
			state = "chase"
			model.pose = "fight"
		return
	if d < 7.0:
		face_target = player
		if st >= int(cfg.get("friendly", 30)) and d < 4.0 and model.pose != "talk":
			model.pose = "talk"
	elif face_target == player:
		face_target = null
		model.pose = "stand"
	# neutral crews don't like Sheru standing over them
	if st < int(cfg.get("friendly", 30)) and d < 2.6 and player.get("vehicle") == null:
		_crowd_t += delta
		if _crowd_t > 4.0 and not _warned:
			_warned = true
			Events.toast.emit("%s: \"Kya dekh raha hai? Chal, nikal yahan se.\"" % str(Registry.factions.get(faction, {}).get("name", "Gang")))
		elif _crowd_t > 8.0:
			target = player
			state = "chase"
			model.pose = "fight"
	else:
		_crowd_t = maxf(0.0, _crowd_t - delta)

func _gang_hit(attacker: Node) -> void:
	if attacker and attacker.is_in_group("player"):
		var cfg: Dictionary = Registry.turf_cfg.get("standing", {})
		GameState.change_standing(faction, int(cfg.get("knockout" if health <= 0.0 else "hit", -4)))
		for o in get_tree().get_nodes_in_group("gang"):
			var g := o as NPC
			if g != self and not g.dead and g.faction == faction and g.global_position.distance_to(global_position) < 16.0:
				g.target = attacker as Node3D
				g.state = "chase"
				g.model.pose = "fight"
		if health <= 0.0:
			gang_knocked.emit(self)
