class_name Vehicle
extends RigidBody3D
## Arcade vehicle driven by the player or an AI driver through the same inputs.
## Handling comes from data/vehicles.json. Stays upright (angular X/Z locked):
## the launch map is flat, and it keeps touch controls forgiving.

var class_id := "hatchback"
var data: Dictionary = {}
var throttle := 0.0          # -1..1 (negative = reverse)
var brake := 0.0             # 0..1
var steer := 0.0             # -1 (left) .. 1 (right)
var handbrake := false
var player_driver: Node = null
var ai: Node = null          # TrafficDriver / PoliceDriver
var ai_cast := ""            # cast id of the AI driver model
var health := 100.0
var broken := false
var mission_owned := false   # mission/owned vehicles: no theft crime, no despawn
var persistent := false
var color_hex := "#cccccc"
var model: Node3D
var wheels: Array[Node3D] = []
var driver_model: CharacterModel
var _prev_vel := Vector3.ZERO
var _size := Vector3(1.6, 1.5, 3.8)
var _wheel_spin := 0.0
var _horn_cd := 0.0
var siren := false
var siren_light: OmniLight3D
var crash_count := 0
var lean := 0.0
var _skid := false          # tyres sliding (for skid sound/marks)

const G := 9.8
const ENGINE_SCALE := 0.62   # tuned so a sedan does 0-100 km/h in ~11 s
const BRAKE_SCALE := 0.8     # ~8 m/s^2 max braking on dry road
const ROLL_RES := 0.15       # m/s^2
const DRAG := 0.00045        # quadratic air drag factor
const LAT_STIFF := 9.0       # how hard tyres resist sideways slip

func setup(cls: String, col: String = "") -> void:
	class_id = cls
	data = Registry.vehicle_class(cls)
	var cols: Array = data.get("colors", ["#cccccc"])
	color_hex = col if col != "" else str(cols[randi() % cols.size()])
	var s: Array = data.get("size", [1.6, 1.5, 3.8])
	_size = Vector3(float(s[0]), float(s[1]), float(s[2]))
	mass = float(data.get("mass", 1000))

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0   # drag is computed in _physics_process (no hidden project damping)
	angular_damp = 3.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0   # tyre forces are modelled in _physics_process
	pm.bounce = 0.05
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var body_h := _size.y * (0.75 if is_two_wheeler() else 0.85)
	bs.size = Vector3(_size.x, body_h, _size.z)
	cs.shape = bs
	cs.position = Vector3(0, body_h * 0.5 + 0.25, 0)
	add_child(cs)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.3, 0)
	model = VehicleModel.build(self, class_id, data, color_hex, _size)
	wheels = VehicleModel.last_wheels.duplicate()
	if data.get("police", false):
		siren_light = OmniLight3D.new()
		siren_light.position = Vector3(0, _size.y + 0.4, 0)
		siren_light.omni_range = 9.0
		siren_light.light_energy = 0.0
		add_child(siren_light)
	body_entered.connect(_on_body_entered)

func display_name() -> String:
	return str(data.get("name", class_id))

func is_two_wheeler() -> bool:
	return bool(data.get("two_wheeler", false))

func is_open_vehicle() -> bool:
	return class_id in ["auto", "bicycle", "scooter", "bike"]

func can_enter() -> bool:
	return player_driver == null and not broken

func has_ai_driver() -> bool:
	return ai != null

func speed() -> float:
	return linear_velocity.length()

func forward_speed() -> float:
	return linear_velocity.dot(-global_transform.basis.z)

func seat_position() -> Vector3:
	var off := Vector3(0, 0.55, 0.15) if is_two_wheeler() else Vector3(0.35, 0.35, -0.2)  # India: right-hand drive
	if class_id == "auto":
		off = Vector3(0, 0.35, -0.3)
	return global_transform * off

func exit_position() -> Vector3:
	var side := global_transform.basis.x * (_size.x * 0.5 + 0.9)  # driver side is the right
	return global_position + side + Vector3(0, 0.2, 0)

func set_player_driver(p: Node) -> void:
	player_driver = p
	mission_owned = mission_owned or persistent
	freeze = false
	sleeping = false
	if driver_model:
		driver_model.queue_free()
		driver_model = null

func clear_player_driver() -> void:
	player_driver = null
	throttle = 0.0
	steer = 0.0
	brake = 1.0

func set_ai(driver: Node, cast_id: String = "") -> void:
	ai = driver
	ai_cast = cast_id
	if cast_id != "" and not is_two_wheeler():
		driver_model = CharacterModel.new()
		add_child(driver_model)
		driver_model.setup(cast_id)
		driver_model.pose = "sit"
		driver_model.position = Vector3(0.35, 0.15, -0.2)
		driver_model.animate(0, 0.016)
	elif cast_id != "":
		driver_model = CharacterModel.new()
		add_child(driver_model)
		driver_model.setup(cast_id)
		driver_model.pose = "ride"
		driver_model.position = Vector3(0, 0.3, 0.15)
		driver_model.animate(0, 0.016)

func eject_driver(by: Node) -> void:
	## Player pulls the AI driver out: spawns a fleeing pedestrian.
	var cast_id := ai_cast
	if ai and is_instance_valid(ai):
		ai.queue_free()
	ai = null
	if driver_model:
		driver_model.queue_free()
		driver_model = null
	var world := get_tree().get_first_node_in_group("world")
	if world and cast_id != "":
		var npc: Node = world.spawn_npc(cast_id, exit_position(), "ped")
		if npc:
			npc.flee_from(by)

func _physics_process(delta: float) -> void:
	_horn_cd = maxf(0.0, _horn_cd - delta)
	if player_driver != null:
		_read_player_input()
	elif ai == null:
		throttle = 0.0
		steer = 0.0
		brake = 1.0
	if broken:
		throttle = 0.0
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var v := linear_velocity
	var fs := v.dot(fwd)
	var ls := v.dot(right)
	var max_s := float(data.get("max_speed", 25))
	var on_ground := global_position.y < 1.5 and global_position.y > -0.8
	var long_a := 0.0
	var lat_a := 0.0
	if on_ground:
		# --- tyre grip: one friction budget (mu * g) shared by all forces.
		# Dry tarmac ~0.85 g for a normal car; rain cuts it (Clock.road_grip).
		var mu := 0.85 * float(data.get("grip", 7.0)) / 7.0 * Clock.road_grip()
		var limit := mu * G
		# --- engine: strong at low speed, fading to zero at top speed
		# (torque curve + gearing in one smooth curve)
		var ratio := clampf(absf(fs) / max_s, 0.0, 1.0)
		var engine := float(data.get("accel", 6.0)) * ENGINE_SCALE * (1.0 - ratio * ratio)
		var braking := 0.0
		if throttle > 0.05:
			if fs < -0.8:
				braking = 1.0            # moving backwards, pressing forward = brake
			else:
				long_a += engine * throttle
		elif throttle < -0.05:
			if fs > 0.8:
				braking = -throttle      # pressing back while moving forward = brake
			elif fs > -float(data.get("reverse", 4)):
				long_a -= engine * 0.55 * -throttle
		braking = maxf(braking, brake)
		if braking > 0.01 and absf(fs) > 0.05:
			var dec := minf(float(data.get("brake", 10)) * BRAKE_SCALE, limit) * braking
			# never overshoot through zero in one step
			dec = minf(dec, absf(fs) / delta)
			long_a -= signf(fs) * dec
		# rolling resistance + air drag (quadratic)
		long_a -= signf(fs) * (ROLL_RES + DRAG * fs * fs)
		# traction limit on driving/braking
		long_a = clampf(long_a, -limit, limit)
		# --- lateral: tyres push against sideways sliding until grip runs out,
		# then the car slides (skids, drifts, spins with the handbrake)
		var lat_grip := limit * (0.3 if handbrake else 1.0)
		lat_a = clampf(-ls * LAT_STIFF, -lat_grip, lat_grip)
		apply_central_force((fwd * long_a + right * lat_a) * mass)
		# --- steering (bicycle model): yaw rate = speed / wheelbase * tan(angle)
		# Steering angle shrinks with speed, and the turn is capped by grip
		# (understeer) unless the handbrake breaks the rear loose.
		var wheelbase := maxf(1.0, _size.z * 0.62)
		var max_angle := lerpf(0.62, 0.1, clampf(absf(fs) / 30.0, 0.0, 1.0)) * float(data.get("steer", 1.2)) / 1.2
		var yaw_target := -fs / wheelbase * tan(steer * max_angle)
		var yaw_cap := limit / maxf(absf(fs), 2.0) * (1.6 if handbrake else 1.05)
		yaw_target = clampf(yaw_target, -yaw_cap, yaw_cap)
		angular_velocity.y = lerpf(angular_velocity.y, yaw_target, minf(1.0, 7.0 * delta))
		_skid = absf(ls) > 3.0 or (braking > 0.8 and absf(fs) > 8.0 and float(data.get("brake", 10)) * BRAKE_SCALE > limit)
	# --- body motion: pitch under braking/acceleration, roll in corners
	if model and not is_two_wheeler():
		var pitch_t := clampf(long_a / G, -1.0, 1.0) * 0.045
		var roll_t := clampf(-lat_a / G, -1.0, 1.0) * 0.06
		model.rotation.x = lerpf(model.rotation.x, pitch_t, minf(1.0, 6.0 * delta))
		model.rotation.z = lerpf(model.rotation.z, roll_t, minf(1.0, 6.0 * delta))
	# impact damage
	var dv := (linear_velocity - _prev_vel).length()
	if dv > 7.0 and _prev_vel.length() > 6.0:
		_on_impact(dv)
	_prev_vel = linear_velocity
	# visuals
	_wheel_spin += fs * delta * 2.0
	for i in wheels.size():
		var w := wheels[i]
		w.rotation.x = -_wheel_spin
		if i < 2 or (class_id == "auto" and i == 0):
			w.rotation.y = -steer * 0.4 if not is_two_wheeler() else 0.0
	if is_two_wheeler() and model:
		lean = lerpf(lean, steer * clampf(fs / 12.0, 0.0, 1.0) * 0.35, delta * 6.0)
		model.rotation.z = lean
	if siren_light:
		siren_light.light_energy = (2.5 if int(Time.get_ticks_msec() / 200) % 2 == 0 else 0.0) if siren else 0.0
		siren_light.light_color = Color(0.2, 0.3, 1.0) if int(Time.get_ticks_msec() / 400) % 2 == 0 else Color(1.0, 0.15, 0.15)
	if global_position.y < -3.0:
		_sank()

func _read_player_input() -> void:
	var p: Node = player_driver
	if not p.controls_enabled:
		throttle = 0.0
		brake = 1.0
		steer = 0.0
		return
	var acc := Input.get_action_strength("move_forward")
	var rev := Input.get_action_strength("move_back")
	throttle = acc - rev
	brake = 0.0
	steer = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	handbrake = Input.is_action_pressed("handbrake")
	if Input.is_action_just_pressed("horn") and _horn_cd <= 0.0:
		honk()
	if Input.is_action_just_pressed("enter_vehicle"):
		p.exit_vehicle()

func honk() -> void:
	_horn_cd = 0.8
	for n in get_tree().get_nodes_in_group("npc"):
		if n.global_position.distance_to(global_position) < 12.0 and n.has_method("startle"):
			n.startle(global_position)

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("npc") and speed() > 5.0 and body.has_method("take_hit"):
		body.take_hit(speed() * 3.0, global_position, true, player_driver if player_driver else self)
		if player_driver:
			Events.crime_committed.emit("hit_police_vehicle" if body.is_in_group("police") else "hit_pedestrian", global_position, body)

func _on_impact(dv: float) -> void:
	crash_count += 1
	var dmg := (dv - 7.0) * 3.0 * (1500.0 / maxf(mass, 300.0)) * 0.5
	health -= dmg
	if player_driver and Settings.get_value("vibration", true) and OS.has_feature("mobile"):
		Input.vibrate_handheld(80)
	if health <= 0.0 and not broken:
		break_down()

func break_down() -> void:
	broken = true
	health = 0.0
	if model:
		var smoke := CPUParticles3D.new()
		smoke.amount = 16
		smoke.lifetime = 2.0
		smoke.direction = Vector3.UP
		smoke.initial_velocity_min = 1.0
		smoke.initial_velocity_max = 2.0
		smoke.gravity = Vector3(0, 0.5, 0)
		smoke.scale_amount_min = 0.6
		smoke.scale_amount_max = 1.4
		var sm := SphereMesh.new()
		sm.radius = 0.3
		sm.height = 0.6
		sm.material = MeshKit.mat("#3a3a3a")
		smoke.mesh = sm
		smoke.position = Vector3(0, _size.y, -_size.z * 0.35)
		add_child(smoke)
	if player_driver:
		Events.toast.emit("Gaadi ka dum nikal gaya! Vehicle broken down.")

func repair() -> void:
	broken = false
	health = 100.0
	for c in get_children():
		if c is CPUParticles3D:
			c.queue_free()

func _sank() -> void:
	if player_driver:
		var p := player_driver
		p.exit_vehicle(true)
		p._fell_in_sea()
	queue_free()
