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
var _engine: AudioStreamPlayer3D
var _gear_k := 0.0

const G := 9.8
const ENGINE_SCALE := 0.62   # tuned so a sedan does 0-100 km/h in ~11 s
const BRAKE_SCALE := 0.8     # ~8 m/s^2 max braking on dry road
const ROLL_RES := 0.15       # m/s^2
const DRAG := 0.00045        # quadratic air drag factor
const LAT_STIFF := 9.0       # how hard tyres resist sideways slip

var variant := ""   # which detailed design (data/vehicle_models.json)

func setup(cls: String, col: String = "", var_id: String = "") -> void:
	class_id = cls
	data = Registry.vehicle_class(cls).duplicate()
	var cols: Array = data.get("colors", ["#cccccc"])
	color_hex = col if col != "" else str(cols[randi() % cols.size()])
	var s: Array = data.get("size", [1.6, 1.5, 3.8])
	_size = Vector3(float(s[0]), float(s[1]), float(s[2]))
	mass = float(data.get("mass", 1000))
	variant = var_id if var_id != "" else VehicleModel.pick_variant(cls, col != "", randi())
	var e := VehicleModel.model_entry(variant)
	if e.is_empty():
		variant = ""
		return
	data["variant"] = variant
	if e.has("seat"):
		var st: Array = e["seat"]
		data["seat"] = Vector3(float(st[0]), float(st[1]), float(st[2]))
		data["roof_in"] = float(e.get("roof_in", _size.y - 0.1))
	var base_vol := _size.x * _size.y * _size.z
	var vs: Array = e.get("size", s)
	_size = Vector3(float(vs[0]), float(vs[1]), float(vs[2]))
	if not bool(e.get("tint", false)):
		color_hex = str(e.get("paint", color_hex))
	# each design drives a little differently: heavier/bigger ones are slower
	# to pick up, sporty ones quicker, old ones slower
	var vol_k := pow(_size.x * _size.y * _size.z / maxf(base_vol, 0.01), 0.6)
	mass *= vol_k
	var spd := 1.0
	var acc := 1.0 / sqrt(vol_k)
	for kw: String in ["sport", "fast"]:
		if kw in variant:
			spd *= 1.12
			acc *= 1.18
	for kw: String in ["lux", "premium", "coach"]:
		if kw in variant:
			spd *= 1.05
	for kw: String in ["classic", "micro", "omni", "roadster", "tanker", "container", "decker", "erick", "school"]:
		if kw in variant:
			spd *= 0.9
			acc *= 0.88
	if variant == "auto_erick":
		spd *= 0.8   # battery rickshaw: slow
	data["max_speed"] = float(data.get("max_speed", 20)) * spd
	data["accel"] = float(data.get("accel", 5)) * acc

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
	_add_wheel_contacts()
	if data.get("police", false):
		siren_light = OmniLight3D.new()
		siren_light.position = Vector3(0, _size.y + 0.4, 0)
		siren_light.omni_range = 9.0
		siren_light.light_energy = 0.0
		add_child(siren_light)
	body_entered.connect(_on_body_entered)
	_engine = Audio.engine_player(self, "rickshaw" if class_id == "auto" else ("bike" if is_two_wheeler() else "car"))

## The car stands on its tyres: a sphere collider at every wheel, as big as
## the wheel, so the tyres touch the road instead of the body box carrying
## the car with the wheels sunk into the tarmac (Hiri, v0.7). Spheres roll
## over kerb edges, and friction stays 0 (tyre forces are computed by hand).
func _add_wheel_contacts() -> void:
	for w: Node3D in wheels:
		if not is_instance_valid(w):
			continue
		var lo := INF
		var meshes: Array = w.find_children("*", "MeshInstance3D", true, false)
		if w is MeshInstance3D:
			meshes.append(w)
		for c in meshes:
			var mi := c as MeshInstance3D
			var ab := mi.get_aabb()
			for k in 8:
				lo = minf(lo, (global_transform.affine_inverse() * mi.global_transform * ab.get_endpoint(k)).y)
		var centre := global_transform.affine_inverse() * w.global_position
		var r := centre.y - lo
		if lo == INF or r < 0.08 or r > 0.9:
			continue
		var sc := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = r
		sc.shape = sp
		sc.position = centre
		sc.name = "Tyre"
		add_child(sc)

## Driver's door (right side, India is right-hand drive): a panel in the
## body colour with its window, hinged at the front edge, plus a dark door
## opening behind it that only shows while the door is open.
var _door_pivot: Node3D
var _door_gap: MeshInstance3D

func _ensure_door() -> void:
	if _door_pivot != null and is_instance_valid(_door_pivot):
		return
	var seat := driver_seat_local()
	var fl := float(data.get("floor", 0.04))
	var y0 := fl + 0.22
	var y1 := roof_inner_y() - 0.06
	var h := maxf(0.6, y1 - y0)
	var l := 1.0 if _size.z > 3.2 else 0.85
	var zf := seat.z - l * 0.6
	var xs := _size.x * 0.5 + 0.012
	_door_pivot = Node3D.new()
	_door_pivot.name = "DriverDoor"
	_door_pivot.position = Vector3(xs, y0, zf)
	add_child(_door_pivot)
	var low := MeshKit.box(_door_pivot, Vector3(0.05, h * 0.58, l), Vector3(0.0, h * 0.29, l * 0.5), color_hex)
	low.material_override = MeshKit.mat(color_hex, false, 0.35)
	var glass := MeshKit.box(_door_pivot, Vector3(0.035, h * 0.4, l * 0.92), Vector3(0.0, h * 0.79, l * 0.52), "#1c2228")
	glass.material_override = MeshKit.mat("#1c2228", false, 0.1)
	MeshKit.box(_door_pivot, Vector3(0.06, 0.03, 0.16), Vector3(0.03, h * 0.5, l * 0.82), "#9a9a9a")
	_door_gap = MeshKit.box(self, Vector3(0.02, h, l), Vector3(xs - 0.004, y0 + h * 0.5, zf + l * 0.5), "#0d0c0b")
	_door_pivot.visible = false
	_door_gap.visible = false

func door_open(t: float = 0.32) -> void:
	if is_two_wheeler() or is_open_vehicle():
		return
	_ensure_door()
	_door_pivot.visible = true
	_door_gap.visible = true
	Audio.play_varied("car_door", global_position, -6.0)
	var tw := _door_pivot.create_tween()
	tw.tween_property(_door_pivot, "rotation:y", 1.15, t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func door_close(t: float = 0.28) -> void:
	if _door_pivot == null or not is_instance_valid(_door_pivot):
		return
	var tw := _door_pivot.create_tween()
	tw.tween_property(_door_pivot, "rotation:y", 0.0, t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		Audio.play_varied("car_door", global_position, -4.0)
		_door_pivot.visible = false
		_door_gap.visible = false)

func door_spot() -> Vector3:
	## Where someone stands to open the driver's door (just behind its swing).
	var seat := driver_seat_local()
	return global_transform * Vector3(_size.x * 0.5 + 0.75, 0.05, seat.z + 0.35)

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

## Driver seat in vehicle space (x right, -z forward, y = model origin).
## India is right-hand drive. The height is the seat base for an average
## driver; fit_occupant() lowers it so the head stays under the roof.
func driver_seat_local() -> Vector3:
	var w := _size.x
	var l := _size.z
	if is_two_wheeler():
		return Vector3(0, 0.3, 0.15)
	if data.has("seat"):
		return data["seat"]
	match class_id:
		"auto":
			return Vector3(0, 0.3, -0.3)
		"bus":
			return Vector3(w * 0.28, 0.55, -l * 0.5 + 1.3)
		"truck":
			return Vector3(w * 0.25, 0.55, -l * 0.5 + 0.95)
		"pickup":
			return Vector3(w * 0.22, 0.3, -l * 0.5 + 0.9)
		"van":
			return Vector3(w * 0.22, 0.2, -l * 0.28)
		"suv", "police":
			return Vector3(w * 0.22, 0.2, -l * 0.05)
		"hatchback":
			return Vector3(w * 0.22, 0.15, l * 0.02)
	return Vector3(w * 0.22, 0.15, -l * 0.08)

## Inside height of the roof above the vehicle origin (open two-wheelers: none).
func roof_inner_y() -> float:
	var h := _size.y
	if data.has("roof_in"):
		return float(data["roof_in"])
	match class_id:
		"bicycle", "scooter", "bike":
			return 99.0
		"auto":
			return h - 0.14
		"truck":
			return 0.5 + h * 0.7 - 0.12
		"pickup":
			return 0.5 + h * 0.7 - 0.1
		"bus":
			return h - 0.2
	return h - 0.1

var _seat_fit := {}   # occupant instance id -> fitted seat (vehicle space)

## Seat for this occupant model: same x/z as the driver seat, lowered just
## enough that the head (ears and mane included) clears the roof. The model
## must already be in its seated pose.
func fit_occupant(cm: CharacterModel) -> Vector3:
	var seat := driver_seat_local()
	if cm == null or is_two_wheeler():
		return seat
	var top := cm.head_top()
	var hips_rel := cm.to_local(cm.hips.global_position).y * cm.scale.y if cm.hips else 0.5
	var roof := roof_inner_y() - 0.05
	var floor_y := 0.3   # hips never sink below the cabin floor
	if roof - top >= seat.y:
		return seat
	if roof - top >= floor_y - hips_rel:
		seat.y = roof - top
		return seat
	# too tall for this cabin even fully slumped: shrink the occupant a little
	# (hidden behind glass, reads as the right size) rather than clip the roof
	var f := clampf((roof - floor_y) / maxf(top - hips_rel, 0.1), 0.72, 1.0)
	cm.scale = cm.scale * f
	seat.y = roof - top * f
	return seat

func seat_position(occupant: CharacterModel = null) -> Vector3:
	var off := driver_seat_local()
	if occupant:
		var key := occupant.get_instance_id()
		if not _seat_fit.has(key):
			_seat_fit[key] = fit_occupant(occupant)
		off = _seat_fit[key]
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
		driver_model.pose = "drive"
		driver_model.settle()
		driver_model.position = fit_occupant(driver_model)
	elif cast_id != "":
		driver_model = CharacterModel.new()
		add_child(driver_model)
		driver_model.setup(cast_id)
		driver_model.pose = "ride"
		driver_model.settle()
		driver_model.position = driver_seat_local()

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
			if npc.has_method("carjacked"):
				npc.carjacked(by, self)
			else:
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
		# aquaplaning: a puddle at speed lifts the tyres off the road for a moment
		if player_driver and absf(fs) > 14.0 and _in_puddle():
			mu *= 0.4
		var limit := mu * G
		# --- engine: strong at low speed, fading to zero at top speed
		# (torque curve + gearing in one smooth curve)
		var ratio := clampf(absf(fs) / max_s, 0.0, 1.0)
		var engine := float(data.get("accel", 6.0)) * ENGINE_SCALE * (1.0 - ratio * ratio)
		engine *= 0.55 + 0.45 * clampf(health / 100.0, 0.0, 1.0)   # a battered engine loses power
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
		# weight transfer: braking loads the front tyres (sharper turn-in),
		# accelerating unloads them (the nose pushes wide)
		yaw_cap *= clampf(1.0 - 0.35 * long_a / maxf(limit, 0.1), 0.7, 1.3)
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
		_on_impact(dv, linear_velocity - _prev_vel)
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
	_update_engine_sound(fs, max_s, delta)
	_update_spray(fs)
	if global_position.y < -3.0:
		_sank()

## Engine note: rises with speed through 4 "gears", dips on each shift, louder
## on throttle. Only engines near the camera play (cheap on phones).
func _update_engine_sound(fs: float, max_s: float, delta: float) -> void:
	if _engine == null:
		return
	var active := not broken and (player_driver != null or ai != null)
	var near := false
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_d := 1e9
	if cam:
		cam_d = cam.global_position.distance_to(global_position)
		near = cam_d < 90.0   # only nearby engines run (cheap on phones); inverse-square falloff makes the cut silent
	_update_siren(cam, cam_d, delta)
	if not (active and near):
		if _engine.playing:
			_engine.stop()
		return
	if not _engine.playing:
		_engine.play()
	_update_occlusion(cam, cam_d, delta)
	var r := clampf(absf(fs) / maxf(max_s, 1.0), 0.0, 1.0) * 4.0
	var in_gear := r - floorf(minf(r, 3.999))
	_gear_k = lerpf(_gear_k, in_gear, clampf(delta * 8.0, 0.0, 1.0))
	var rpm := 0.75 + 0.9 * _gear_k + 0.12 * minf(r, 4.0) / 4.0
	_engine.pitch_scale = clampf(rpm * (1.15 if is_two_wheeler() else 1.0), 0.5, 2.6)
	_engine.volume_db = lerpf(-14.0, -4.0, clampf(absf(throttle), 0.0, 1.0)) + (2.0 if player_driver else -3.0) + _occl_db

# Buildings between the camera and a sound muffle it: highs drop and it gets
# quieter, like hearing traffic round a corner. One cheap ray every 0.3 s.
var _occl_t := 0.0
var _occl_db := 0.0
var _occl_k := 0.0
func _update_occlusion(cam: Camera3D, cam_d: float, delta: float) -> void:
	_occl_t -= delta
	if _occl_t <= 0.0 and cam and player_driver == null:
		_occl_t = 0.3
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, global_position + Vector3(0, 1.0, 0), 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var blocked := not hit.is_empty() and not (hit["collider"] is Node and (hit["collider"] as Node).name == "Ground")
		_occl_k = 1.0 if blocked else 0.0
	elif player_driver != null:
		_occl_k = 0.0
	var k := lerpf(0.0, 1.0, _occl_k)
	_occl_db = lerpf(_occl_db, -7.0 * k, minf(1.0, delta * 4.0))
	_engine.attenuation_filter_cutoff_hz = lerpf(_engine.attenuation_filter_cutoff_hz, 6500.0 - 5300.0 * k, minf(1.0, delta * 4.0))
	if _siren_p:
		_siren_p.attenuation_filter_cutoff_hz = _engine.attenuation_filter_cutoff_hz + 1500.0

var _siren_p: AudioStreamPlayer3D
func _update_siren(_cam: Camera3D, cam_d: float, _delta: float) -> void:
	var on := siren and not broken and cam_d < 230.0
	if on and _siren_p == null:
		_siren_p = Audio.siren_player(self)
	if _siren_p:
		if on and not _siren_p.playing:
			_siren_p.play(randf() * 3.0)
		elif not on and _siren_p.playing:
			_siren_p.stop()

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
	if Input.is_action_just_pressed("radio") and Music.vehicle_has_radio(self):
		Music.next_station()
	if Input.is_action_just_pressed("enter_vehicle"):
		p.exit_vehicle()

func honk() -> void:
	_horn_cd = 0.8
	Audio.play("horn_rickshaw" if class_id == "auto" else ("horn_taxi" if data.get("taxi", false) else "horn_car"), global_position, -2.0, randf_range(0.95, 1.05))
	for n in get_tree().get_nodes_in_group("npc"):
		if n.global_position.distance_to(global_position) < 12.0 and n.has_method("startle"):
			n.startle(global_position)

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("npc") and speed() > 5.0 and body.has_method("take_hit"):
		body.take_hit(speed() * 3.0, global_position, true, player_driver if player_driver else self)
		if player_driver:
			Events.crime_committed.emit("hit_police_vehicle" if body.is_in_group("police") else "hit_pedestrian", global_position, body)

func _on_impact(dv: float, dvec: Vector3 = Vector3.ZERO) -> void:
	# a speed change above ~45 m/s in one step is a physics glitch (teleport,
	# depenetration), not a crash a vehicle could survive: clamp it
	dv = minf(dv, 45.0)
	crash_count += 1
	if dv > 9.0:
		Events.street_incident.emit("crash", global_position, self)
	Audio.play_varied("crash", global_position, clampf((dv - 7.0) * 1.5 - 6.0, -10.0, 3.0))
	if dv > 16.0:
		Audio.play_varied("glass", global_position, clampf((dv - 16.0) - 8.0, -8.0, 0.0))
	var dmg := (dv - 7.0) * 3.0 * (1500.0 / maxf(mass, 300.0)) * 0.5
	health -= dmg
	if dvec != Vector3.ZERO:
		_dent(dvec, dv)
	if health < 45.0 and health > 0.0:
		_light_smoke()
	if player_driver:
		Settings.vibrate(80)
	if health <= 0.0 and not broken:
		break_down()

## Crash damage you can see: panels near the hit get pushed in and bent (each
## part only so far), the body sags on that side.
func _dent(dvec: Vector3, dv: float) -> void:
	if model == null:
		return
	var hit_dir := (global_transform.basis.inverse() * -dvec).normalized()
	var hit := hit_dir * _size * 0.5
	var push := minf(0.012 + dv * 0.003, 0.09)
	var rng := RandomNumberGenerator.new()
	rng.seed = crash_count * 977 + get_instance_id()
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi in wheels or mi.get_parent() in wheels:
			continue
		if mi.has_meta("glb_body"):
			var done_b: float = mi.get_meta("dent", 0.0)
			if done_b < 0.14:
				var amt_b := minf(push, 0.14 - done_b)
				mi.set_meta("dent", done_b + amt_b)
				var inv := mi.global_transform.affine_inverse()
				var hit_w := global_transform * (hit + Vector3(0, _size.y * 0.5, 0))
				var dir_l := (inv.basis * (global_transform.basis * hit_dir)).normalized()
				VehicleModel.dent_mesh(mi, inv * hit_w, dir_l, amt_b * 2.2, crash_count)
			continue
		var lp := model.global_transform.affine_inverse() * mi.global_position
		if lp.distance_to(hit) > 1.0:
			continue
		var done: float = mi.get_meta("dent", 0.0)
		if done > 0.16:
			continue
		var amt := minf(push * (1.0 - lp.distance_to(hit)), 0.16 - done)
		if not mi.has_meta("rest_xf"):
			mi.set_meta("rest_xf", mi.transform)
		mi.set_meta("dent", done + amt)
		mi.position -= mi.get_parent().global_transform.basis.inverse() * (global_transform.basis * hit_dir) * amt
		mi.rotation += Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * amt * 0.9

var _smoke_light: CPUParticles3D

func _light_smoke() -> void:
	if _smoke_light and is_instance_valid(_smoke_light):
		_smoke_light.amount = 10 if health > 25.0 else 16
		return
	_smoke_light = CPUParticles3D.new()
	_smoke_light.amount = 8
	_smoke_light.lifetime = 1.6
	_smoke_light.direction = Vector3.UP
	_smoke_light.spread = 20.0
	_smoke_light.initial_velocity_min = 0.6
	_smoke_light.initial_velocity_max = 1.4
	_smoke_light.gravity = Vector3(0, 0.4, 0)
	_smoke_light.scale_amount_min = 0.4
	_smoke_light.scale_amount_max = 1.0
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.75, 0.75, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = m
	_smoke_light.mesh = sm
	_smoke_light.position = Vector3(0, _size.y * 0.8, -_size.z * 0.38)
	add_child(_smoke_light)

func _in_puddle() -> bool:
	var w := get_tree().get_first_node_in_group("world")
	if w == null or w.get("loose_props") == null:
		return false
	for pm: Node3D in w.loose_props._puddles.values():
		if Vector2(pm.global_position.x - global_position.x, pm.global_position.z - global_position.z).length() < 1.3:
			return true
	return false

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

## Wet roads: a fine spray kicked up behind the rear wheels at speed in the
## rain (only near the camera, a handful of particles: cheap on phones).
var _spray: CPUParticles3D

func _update_spray(fs: float) -> void:
	var want := Clock.weather == "rain" and absf(fs) > 7.0 and global_position.y < 3.0
	if want:
		var cam := get_viewport().get_camera_3d()
		want = cam != null and cam.global_position.distance_to(global_position) < 60.0
	if not want:
		if _spray and is_instance_valid(_spray):
			_spray.emitting = false
		return
	if _spray == null or not is_instance_valid(_spray):
		_spray = CPUParticles3D.new()
		_spray.name = "WetSpray"
		_spray.amount = 24
		_spray.lifetime = 0.55
		_spray.local_coords = false
		_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_spray.emission_box_extents = Vector3(_size.x * 0.45, 0.05, 0.1)
		_spray.direction = Vector3(0, 0.6, 1)
		_spray.spread = 25.0
		_spray.initial_velocity_min = 1.5
		_spray.initial_velocity_max = 3.5
		_spray.gravity = Vector3(0, -6, 0)
		_spray.scale_amount_min = 0.5
		_spray.scale_amount_max = 1.2
		var qm := QuadMesh.new()
		qm.size = Vector2(0.18, 0.18)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.9, 0.95, 0.35)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qm.material = m
		_spray.mesh = qm
		_spray.position = Vector3(0, 0.15, _size.z * 0.45)
		add_child(_spray)
	_spray.emitting = true

func repair() -> void:
	broken = false
	health = 100.0
	# garage work: panels straightened
	if model:
		for c in model.find_children("*", "MeshInstance3D", true, false):
			if c.has_meta("rest_xf"):
				(c as Node3D).transform = c.get_meta("rest_xf")
				c.remove_meta("rest_xf")
			if c.has_meta("dent"):
				c.remove_meta("dent")
		_smoke_light = null
	for c in get_children():
		if c is CPUParticles3D:
			c.queue_free()

func _sank() -> void:
	Audio.play("splash", Vector3(global_position.x, 0.0, global_position.z), 3.0, 0.7)
	if player_driver:
		var p := player_driver
		p.exit_vehicle(true)
		p._fell_in_sea()
	queue_free()
