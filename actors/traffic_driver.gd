class_name TrafficDriver
extends Node
## AI driver that follows lanes on the road graph (keep left), slows for
## junctions and brakes for anything in front. Also used for mission drivers
## with a fixed destination (`goal_node`).

var vehicle: Vehicle
var graph: RoadGraph
var a := -1
var b := -1
var rng := RandomNumberGenerator.new()
var cruise := 11.0
var stuck_time := 0.0
var jam_time := 0.0
var path: Array = []           # optional fixed route (node indices)
var goal_node := -1
var arrived := false
var aggressive := false
var _ray_len := 10.0
var _swerve := 0.0
var _swerve_t := 0.0

func setup(v: Vehicle, g: RoadGraph, start_a: int, start_b: int) -> void:
	vehicle = v
	graph = g
	a = start_a
	b = start_b
	rng.randomize()
	var w := graph.width(a, b)
	cruise = (13.0 if w > 12.0 else 9.0) * rng.randf_range(0.85, 1.1)
	cruise = minf(cruise, float(v.data.get("max_speed", 20)) * 0.8)

func drive_to(node: int) -> void:
	goal_node = node
	path = graph.find_path(b, node)
	arrived = false

func _physics_process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or graph == null:
		return
	if vehicle.player_driver != null:
		return
	var pos := vehicle.global_position
	var target := graph.lane_point(a, b, 1.0)
	var seg_end := graph.nodes[b]
	var to_end := seg_end - pos
	to_end.y = 0
	# advance to the next segment near the junction
	if to_end.length() < graph.node_width(b) * 0.5 + 3.0:
		_advance()
		target = graph.lane_point(a, b, 1.0)
	# aim at a point a little ahead on the lane
	var seg_dir := (graph.nodes[b] - graph.nodes[a]).normalized()
	var lane_origin := graph.nodes[a] + graph.lane_offset(a, b)
	var along := (pos - lane_origin).dot(seg_dir)
	var look := lane_origin + seg_dir * (along + 8.0 + vehicle.speed() * 0.6)
	var seg_len := graph.nodes[a].distance_to(graph.nodes[b])
	if along + 8.0 > seg_len:
		look = target
	var to := look - pos
	to.y = 0
	var fwd := -vehicle.global_transform.basis.z
	var right := vehicle.global_transform.basis.x
	var ang := atan2(to.dot(right), to.dot(fwd))
	# obstacle check
	_ray_len = 6.0 + vehicle.speed() * 1.1
	var block := _blocked()
	if block and aggressive:
		# fleeing / mission driver: swerve round traffic instead of queueing
		var side := _free_side()
		if side != 0.0:
			_swerve = side
			_swerve_t = 1.2
			block = false
	if _swerve_t > 0.0:
		_swerve_t -= delta
		ang += _swerve * 0.45
	vehicle.steer = clampf(ang * 1.8, -1.0, 1.0)
	# target speed: slow for junctions and turns
	var want := cruise
	if to_end.length() < 25.0:
		want = minf(want, 7.0)
	if absf(ang) > 0.5:
		want = minf(want, 5.0)
	if _swerve_t > 0.0:
		want = minf(want, maxf(7.0, cruise * 0.6))
	if arrived:
		want = 0.0
	if block:
		want = 0.0
	var fs := vehicle.forward_speed()
	if arrived:
		# parked at the goal: hold still (no creeping in circles)
		vehicle.throttle = 0.0
		vehicle.brake = 1.0
		vehicle.steer = 0.0
		return
	if fs < want - 0.5:
		vehicle.throttle = clampf((want - fs) * 0.4, 0.2, 1.0)
		vehicle.brake = 0.0
	elif fs > want + 1.0:
		vehicle.throttle = 0.0
		vehicle.brake = clampf((fs - want) * 0.25, 0.2, 1.0)
	else:
		vehicle.throttle = 0.15
		vehicle.brake = 0.0
	# stuck recovery
	if fs < 0.5 and not arrived:
		stuck_time += delta
		jam_time += delta
		# gridlock fix: a car jammed for 20 s out of the player's sight is
		# quietly removed; population spawns a fresh one elsewhere
		if jam_time > 20.0 and not vehicle.mission_owned and vehicle.player_driver == null:
			var pl := get_tree().get_first_node_in_group("player") as Node3D
			if pl and pl.global_position.distance_to(vehicle.global_position) > 45.0:
				vehicle.queue_free()
				return
		if stuck_time > 3.0 and not block and stuck_time < 4.0:
			vehicle.throttle = -0.6
			vehicle.steer = -vehicle.steer
		if stuck_time > 7.0:
			stuck_time = 0.0
			vehicle.honk()
			if goal_node >= 0:
				# wedged somewhere off the lane: pick the route up again from here
				var na := graph.nearest_node(vehicle.global_position)
				a = na
				b = graph.adj[na][0] if graph.adj[na].size() > 0 else na
				drive_to(goal_node)
	else:
		stuck_time = 0.0
		jam_time = maxf(0.0, jam_time - delta * 2.0)

func _advance() -> void:
	if b == goal_node and goal_node >= 0:
		arrived = true
		return
	var nxt := -1
	if path.size() > 0:
		var idx := path.find(b)
		if idx >= 0 and idx + 1 < path.size():
			nxt = path[idx + 1]
	if nxt < 0:
		nxt = graph.random_next(b, a, rng)
	a = b
	b = nxt

func _blocked() -> bool:
	var space := vehicle.get_world_3d().direct_space_state
	var fwd := -vehicle.global_transform.basis.z
	var origin := vehicle.global_position + Vector3(0, 0.8, 0) + fwd * (vehicle._size.z * 0.5 + 0.3)
	for off: float in [-0.6, 0.0, 0.6]:
		var o := origin + vehicle.global_transform.basis.x * off
		var q := PhysicsRayQueryParameters3D.create(o, o + fwd * _ray_len, 2 | 4)
		q.exclude = [vehicle.get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return true
	return false

## Which side is clear for overtaking: -1 left, 1 right, 0 neither.
## The player's own car never counts as clear-able (no swerving into them).
func _free_side() -> float:
	var space := vehicle.get_world_3d().direct_space_state
	var fwd := -vehicle.global_transform.basis.z
	var rt := vehicle.global_transform.basis.x
	var origin := vehicle.global_position + Vector3(0, 0.8, 0) + fwd * (vehicle._size.z * 0.5 + 0.3)
	for side: float in [1.0, -1.0]:
		var o := origin + rt * side * (vehicle._size.x + 0.6)
		var q := PhysicsRayQueryParameters3D.create(o, o + fwd * maxf(_ray_len, 10.0), 1 | 2 | 4)
		q.exclude = [vehicle.get_rid()]
		if space.intersect_ray(q).is_empty():
			var q2 := PhysicsRayQueryParameters3D.create(vehicle.global_position + Vector3(0, 0.8, 0), o, 1 | 2 | 4)
			q2.exclude = [vehicle.get_rid()]
			if space.intersect_ray(q2).is_empty():
				return side
	return 0.0
