class_name Player
extends CharacterBody3D
## Sheru on foot: movement, melee, interaction, entering vehicles.

const WALK := 2.4
const RUN := 4.6
const SPRINT := 7.2
const JUMP_V := 5.0
const GRAVITY := 18.0

var model: CharacterModel
var health: float = 100.0
var max_health: float = 100.0
var vehicle: Node = null          # Vehicle while driving
var controls_enabled := true
var cam_yaw := 0.0                # set by CameraRig
var attack_cd := 0.0
var hurt_cd := 0.0
var last_combat := -100.0
var stamina := 100.0
var dead := false
var block_on := false
var combo := 0
var _last_punch_t := -10.0
var _interact_target: Node = null
var _prompt_text := ""

func _ready() -> void:
	add_to_group("player")
	add_to_group("damageable")
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	model = CharacterModel.new()
	add_child(model)
	model.setup("sheru")
	floor_snap_length = 0.4

func set_outfit(outfit: String) -> void:
	model.setup("sheru", outfit)

func _physics_process(delta: float) -> void:
	if vehicle != null:
		global_position = vehicle.seat_position(model)
		rotation.y = vehicle.global_rotation.y
		return
	attack_cd = maxf(0.0, attack_cd - delta)
	hurt_cd = maxf(0.0, hurt_cd - delta)
	var input := Vector2.ZERO
	if controls_enabled and not dead:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_y := Basis(Vector3.UP, cam_yaw)
	var dir := basis_y * Vector3(input.x, 0, input.y)
	var sprinting := Input.is_action_pressed("sprint") and stamina > 5.0 and controls_enabled
	var speed := RUN
	if input.length() < 0.5:
		speed = WALK * 1.4
	if sprinting:
		speed = SPRINT
		stamina = maxf(0.0, stamina - 18.0 * delta)
	else:
		stamina = minf(100.0, stamina + 12.0 * delta)
	var target_v := dir * speed * minf(1.0, input.length() * 1.3)
	# human-like inertia: ~0.4 s to reach a run, quicker to stop, and
	# heavier when sprinting (no instant 180-degree turns at full speed)
	var flat_v := Vector3(velocity.x, 0, velocity.z)
	var accel := 22.0 if target_v.length() > flat_v.length() else 28.0
	if flat_v.length() > RUN and target_v.length() > 0.1 and flat_v.normalized().dot(target_v.normalized()) < 0.3:
		accel = 12.0
	velocity.x = move_toward(velocity.x, target_v.x, accel * delta)
	velocity.z = move_toward(velocity.z, target_v.z, accel * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif controls_enabled and Input.is_action_just_pressed("jump") and not dead:
		velocity.y = JUMP_V
	move_and_slide()
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() > 0.3:
		var want := atan2(-flat.x, -flat.z)
		rotation.y = lerp_angle(rotation.y, want, minf(1.0, 12.0 * delta))
	if model.pose != "knocked":
		model.animate(flat.length(), delta)
	# regen outside combat, up to 60%
	if Time.get_ticks_msec() / 1000.0 - last_combat > 8.0 and health < 60.0:
		health = minf(60.0, health + 2.0 * delta)
	if global_position.y < -3.0:
		_fell_in_sea()
	if controls_enabled and not dead:
		_handle_actions()
	_update_prompt()

func _handle_actions() -> void:
	if Input.is_action_just_pressed("attack"):
		do_attack(false)
	elif Input.is_action_just_pressed("heavy_attack"):
		do_attack(true)
	block_on = Input.is_action_pressed("block")
	if Input.is_action_just_pressed("enter_vehicle"):
		try_enter_vehicle()
	if Input.is_action_just_pressed("interact"):
		if _interact_target and is_instance_valid(_interact_target):
			_interact_target.interact(self)
		Events.interact_pressed.emit()

func do_attack(heavy: bool) -> void:
	if attack_cd > 0.0:
		return
	var item: Dictionary = Registry.items.get(GameState.equipped, Registry.items.get("fists", {}))
	attack_cd = float(item.get("cooldown", 0.35)) * (1.6 if heavy else 1.0)
	model.punch(heavy)
	last_combat = Time.get_ticks_msec() / 1000.0
	var dmg := float(item.get("heavy_damage" if heavy else "damage", 10))
	# combo: jab, cross, then a finishing hook if the rhythm is kept
	var now := Time.get_ticks_msec() / 1000.0
	combo = combo + 1 if now - _last_punch_t < 0.7 and not heavy else 1
	_last_punch_t = now
	var finisher := combo >= 3
	if finisher:
		dmg *= 1.6
		combo = 0
	if not heavy:
		stamina = maxf(0.0, stamina - 4.0)
	else:
		stamina = maxf(0.0, stamina - 12.0)
	if stamina < 5.0:
		dmg *= 0.6   # exhausted punches are weak
	var reach := float(item.get("range", 1.6)) + 0.4
	# soft lock-on: face the nearest enemy in front
	var best: Node3D = null
	var best_d := 4.0
	for n in get_tree().get_nodes_in_group("damageable"):
		if n == self or not (n is Node3D) or not n.has_method("take_hit"):
			continue
		if n.get("dead") == true:
			continue
		var d: float = (n.global_position - global_position).length()
		if d < best_d:
			best_d = d
			best = n
	if best:
		var to := best.global_position - global_position
		rotation.y = atan2(-to.x, -to.z)
	get_tree().create_timer(0.12).timeout.connect(func():
		if not is_instance_valid(self):
			return
		var fwd := -global_transform.basis.z
		for n in get_tree().get_nodes_in_group("damageable"):
			if n == self or not (n is Node3D) or not n.has_method("take_hit"):
				continue
			var to2: Vector3 = n.global_position - global_position
			to2.y = 0
			if to2.length() <= reach and fwd.dot(to2.normalized()) > 0.4:
				n.take_hit(dmg, global_position, heavy or finisher, self)
				_hit_stop(0.09 if (heavy or finisher) else 0.05)
	)

func take_hit(dmg: float, from: Vector3, heavy: bool, attacker: Node = null) -> void:
	if dead or hurt_cd > 0.0:
		return
	if vehicle != null:
		return
	if not controls_enabled:
		return   # never hurt while a cutscene holds the controls
	dmg *= Settings.difficulty_mult("player_damage")
	Audio.play_varied("punch_heavy" if heavy else "punch_light", global_position)
	if block_on:
		# blocking only works against hits from the front, and tires you out
		var to_att := from - global_position
		to_att.y = 0
		if to_att.length() > 0.01 and (-global_transform.basis.z).dot(to_att.normalized()) > 0.2 and stamina > 5.0:
			dmg *= 0.25
			stamina = maxf(0.0, stamina - dmg * 2.0 - 6.0)
	hurt_cd = 0.25
	health -= dmg
	var to_a := from - global_position
	to_a.y = 0
	model.hit_react(heavy, to_a.length() < 0.01 or (-global_transform.basis.z).dot(to_a.normalized()) > 0.0)
	last_combat = Time.get_ticks_msec() / 1000.0
	var push := (global_position - from)
	push.y = 0
	velocity += push.normalized() * (5.0 if heavy else 2.5)
	Settings.vibrate(60)
	if health <= 0.0:
		health = 0.0
		die("wasted")

## Freeze-frame on impact: a few hundredths of a second that sell the punch.
func _hit_stop(secs: float) -> void:
	if Engine.time_scale < 0.99:
		return   # already in slow motion (chashma / cutscene)
	Engine.time_scale = 0.05
	get_tree().create_timer(secs, true, false, true).timeout.connect(func():
		if Engine.time_scale < 0.06:
			Engine.time_scale = 1.0)
	var rig := get_tree().get_first_node_in_group("world")
	if rig and rig.get("camera_rig"):
		rig.camera_rig.shake = maxf(rig.camera_rig.shake, 0.25)

func heal(amount: float) -> void:
	health = minf(max_health, health + amount)

func die(cause: String) -> void:
	if dead:
		return
	dead = true
	model.pose = "knocked"
	Events.player_died.emit(cause)

func revive(pos: Vector3, yaw: float = 0.0) -> void:
	dead = false
	health = max_health * 0.8
	model.pose = "stand"
	teleport(pos, yaw)

func teleport(pos: Vector3, yaw: float = 0.0) -> void:
	if vehicle != null:
		exit_vehicle(true)
	velocity = Vector3.ZERO
	global_position = pos + Vector3(0, 0.2, 0)
	rotation.y = yaw

func try_enter_vehicle() -> void:
	var best: Node = null
	var best_d := 4.5
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not v.can_enter():
			continue
		var d: float = v.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = v
	if best:
		if best.is_two_wheeler() or best.is_open_vehicle() or best.speed() > 3.0:
			enter_vehicle(best)
		else:
			_enter_by_door(best)

var _entering := false

## Like a real carjack: walk to the driver's door, open it, drag the driver
## out if there is one, get in, shut the door (Hiri, v0.7).
func _enter_by_door(v: Node) -> void:
	if _entering:
		return
	_entering = true
	controls_enabled = false
	velocity = Vector3.ZERO
	var spot: Vector3 = v.door_spot()
	var to_car: Vector3 = v.global_position - spot
	var tw := create_tween()
	tw.tween_property(self, "global_position", Vector3(spot.x, global_position.y, spot.z), clampf(global_position.distance_to(spot) / 4.0, 0.15, 0.6))
	model.pose = "walk"
	await tw.finished
	if not is_instance_valid(v) or not v.can_enter() or dead:
		_entering = false
		controls_enabled = true
		model.pose = "stand"
		return
	look_at(Vector3(v.global_position.x, global_position.y, v.global_position.z), Vector3.UP)
	model.pose = "stand"
	v.door_open()
	await get_tree().create_timer(0.3, false).timeout
	if is_instance_valid(v) and v.has_ai_driver():
		model.punch(true)   # grab and haul
		await get_tree().create_timer(0.2, false).timeout
		if is_instance_valid(v) and v.has_ai_driver():
			v.eject_driver(self)
			Events.street_incident.emit("carjack", global_position, self)
		await get_tree().create_timer(0.45, false).timeout
	_entering = false
	controls_enabled = true
	if is_instance_valid(v) and v.can_enter() and not dead:
		enter_vehicle(v, true)
		v.door_close()

func enter_vehicle(v: Node, door_done: bool = false) -> void:
	# No instant wanted level for a theft: the owner decides what to do
	# (fight, run, call the police, photo then call) - see NPC.carjacked().
	if v.has_ai_driver():
		v.eject_driver(self)
		Events.street_incident.emit("carjack", global_position, self)
	vehicle = v
	if not door_done and not v.is_two_wheeler() and not v.is_open_vehicle():
		Audio.play_varied("car_door", v.global_position, -6.0)
	add_collision_exception_with(v)
	v.set_player_driver(self)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	model.pose = "ride" if v.is_two_wheeler() else "drive"
	model.settle()
	model.visible = v.is_two_wheeler() or v.is_open_vehicle()
	Events.player_entered_vehicle.emit(v)

func exit_vehicle(force: bool = false) -> void:
	if vehicle == null:
		return
	if not force and vehicle.speed() > 6.0:
		return
	var v := vehicle
	vehicle = null
	if not v.is_two_wheeler() and not v.is_open_vehicle():
		Audio.play_varied("car_door", v.global_position, -5.0)
	v.clear_player_driver()
	global_position = v.exit_position()
	rotation.y = v.rotation.y
	# while seated, the physics body sat inside the vehicle: keep ignoring that
	# vehicle for a moment, or the first physics step shoves it away violently
	var vid := v.get_instance_id()   # capture the id, not the node: it may be freed first
	get_tree().create_timer(0.6, false, true).timeout.connect(func():
		var vv := instance_from_id(vid) as Node
		if vv != null and is_instance_valid(self) and vehicle != vv:
			remove_collision_exception_with(vv))
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	model.pose = "stand"
	model.scale = Vector3.ONE * (model.height / 1.85)   # undo any cabin fit
	model.visible = true
	Events.player_exited_vehicle.emit(v)

func _fell_in_sea() -> void:
	Audio.play("splash", Vector3(global_position.x, 0.0, global_position.z), 0.0)
	Events.toast.emit("Samundar mein kood gaya? Bhai, tairna nahi aata!")
	health = maxf(10.0, health - 30.0)
	var g: RoadGraph = get_tree().get_first_node_in_group("world").graph
	var n := g.nearest_node(global_position)
	teleport(g.nodes[n] + Vector3(6, 0, 6))

func _update_prompt() -> void:
	var best: Node = null
	var best_d := 2.8
	if vehicle == null:
		for n in get_tree().get_nodes_in_group("interactable"):
			if not (n is Node3D):
				continue
			if n.has_method("is_available") and not n.is_available():
				continue
			var d: float = (n as Node3D).global_position.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = n
	_interact_target = best
	var txt := ""
	if best:
		txt = best.prompt_text()
	elif vehicle == null:
		for v in get_tree().get_nodes_in_group("vehicles"):
			if v.can_enter() and v.global_position.distance_to(global_position) < 4.0:
				txt = "F: Gaadi mein baith (%s)" % v.display_name()
				break
	if txt != _prompt_text:
		_prompt_text = txt
		Events.prompt.emit(txt)
