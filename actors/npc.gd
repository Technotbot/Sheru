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
		if knocked_time <= 0.0 and role != "goon":
			_get_up()
		return
	var want := Vector3.ZERO
	match state:
		"walk": want = _walk_route(delta)
		"idle", "talk", "cower": want = Vector3.ZERO
		"flee": want = _flee(delta)
		"chase", "fight": want = _chase(delta)
		"follow": want = _follow()
		"watch": want = _watch(delta)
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
		if dist < 45.0 and _can_see(target):
			Wanted.report_seen(tpos)
		var p := target as Player
		if p and p.vehicle == null and dist < 1.8:
			bust_timer += get_physics_process_delta_time()
			if bust_timer > 1.6 and Vector3(p.velocity.x, 0, p.velocity.z).length() < 2.5:
				p.die("busted")
				bust_timer = 0.0
		else:
			bust_timer = maxf(0.0, bust_timer - get_physics_process_delta_time())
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
	if attacker and attacker.is_in_group("player"):
		if role == "ped":
			Events.crime_committed.emit("assault", global_position, self)
		elif role == "police":
			Events.crime_committed.emit("assault_police", global_position, self)
		_alert_nearby(attacker)
	if role == "ped" and not dead:
		flee_from(attacker if attacker is Node3D else null)
	_gather_watchers()
	if health <= 0.0:
		knock_out()
	elif role in ["goon", "police"]:
		state = "chase"
		if attacker is Node3D:
			target = attacker

func knock_out() -> void:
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
	if role != "ped" or dead or protected or state == "flee":
		return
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
