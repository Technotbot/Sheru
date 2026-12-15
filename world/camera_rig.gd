class_name CameraRig
extends Node3D
## Third-person follow camera for on-foot and driving, with drag-to-look,
## auto-recentre, speed-based FOV, and a hand-off to cutscene shots.

var target: Node3D
var cam: Camera3D
var yaw := 0.0
var pitch := -0.28
var distance := 4.6
var height := 1.6
var look_drag := Vector2.ZERO
var idle_look := 0.0
var cinematic := false
var shake := 0.0
var _cur_pos := Vector3.ZERO
var _cur_look := Vector3.ZERO

func _ready() -> void:
	cam = Camera3D.new()
	cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP   # passing cars and sirens bend in pitch
	cam.fov = 62.0
	cam.near = 0.1
	cam.far = 1400.0
	add_child(cam)
	cam.current = true

func add_look(delta: Vector2) -> void:
	look_drag += delta

func snap() -> void:
	if target:
		yaw = target.global_rotation.y
		_cur_pos = Vector3.ZERO

func _unhandled_input(event: InputEvent) -> void:
	if cinematic:
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		add_look(event.relative)
	if event.is_action_pressed("camera_reset"):
		snap()

func _process(delta: float) -> void:
	if cinematic or target == null or not is_instance_valid(target):
		return
	var player := target as Player
	var veh: Vehicle = null
	if player and player.vehicle:
		veh = player.vehicle
	if look_drag.length() > 0.0:
		var sx := float(Settings.get_value("look_sens_x", 1.0)) * (-1.0 if Settings.get_value("invert_x", false) else 1.0)
		var sy := float(Settings.get_value("look_sens_y", 1.0)) * (-1.0 if Settings.get_value("invert_y", false) else 1.0)
		yaw -= look_drag.x * 0.006 * sx
		pitch = clampf(pitch - look_drag.y * 0.004 * sy, -1.1, 0.25)
		look_drag = Vector2.ZERO
		idle_look = 0.0
	else:
		idle_look += delta
	var focus := target.global_position
	var want_dist := 4.6
	var want_h := 1.6
	var base_fov := float(Settings.get_value("fov", 62.0))
	var fov := base_fov
	var auto_c := bool(Settings.get_value("auto_center", true))
	cam.far = {"near": 650.0, "medium": 1000.0, "far": 1600.0}.get(str(Settings.get_value("draw_distance", "medium")), 1000.0)
	if veh:
		focus = veh.global_position
		var l: float = veh._size.z
		want_dist = 4.0 + l * 0.9
		want_h = 1.2 + veh._size.y * 0.6
		var sp := veh.speed()
		if Settings.motion_ok():
			fov = base_fov + clampf(sp / 30.0, 0.0, 1.0) * 14.0
		# recentre behind the vehicle when moving
		if auto_c and idle_look > 0.8 and absf(veh.forward_speed()) > 3.0:
			var behind := veh.global_rotation.y if veh.forward_speed() > 0 else veh.global_rotation.y + PI
			yaw = lerp_angle(yaw, behind, minf(1.0, 2.5 * delta))
			pitch = lerpf(pitch, -0.22, delta)
	else:
		if auto_c and idle_look > 2.5 and player and Vector3(player.velocity.x, 0, player.velocity.z).length() > 1.0:
			yaw = lerp_angle(yaw, player.rotation.y, minf(1.0, 1.2 * delta))
	want_dist *= float(Settings.get_value("cam_distance", 1.0))
	distance = lerpf(distance, want_dist, minf(1.0, 3.0 * delta))
	height = lerpf(height, want_h, minf(1.0, 3.0 * delta))
	cam.fov = lerpf(cam.fov, fov, minf(1.0, 3.0 * delta))
	var off := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Vector3(0, 0, distance)
	var look := focus + Vector3(0, height, 0)
	var want_pos := look + off
	# keep the camera out of walls
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(look, want_pos, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		want_pos = hit["position"] + (look - want_pos).normalized() * 0.3
	if _cur_pos == Vector3.ZERO:
		_cur_pos = want_pos
		_cur_look = look
	_cur_pos = _cur_pos.lerp(want_pos, minf(1.0, 12.0 * delta))
	_cur_look = _cur_look.lerp(look, minf(1.0, 16.0 * delta))
	var shake_off := Vector3.ZERO
	if shake > 0.0 and Settings.get_value("camera_shake", true) and Settings.motion_ok():
		shake = maxf(0.0, shake - delta * 2.0)
		shake_off = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.15
	cam.global_position = _cur_pos + shake_off
	if cam.global_position.distance_to(_cur_look) > 0.05:
		cam.look_at(_cur_look, Vector3.UP)
	if player:
		player.cam_yaw = yaw
