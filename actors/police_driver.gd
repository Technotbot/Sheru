class_name PoliceDriver
extends Node
## Police car AI: follows the road graph toward the player, then drives straight
## at them when close. Officers get out when the player is on foot.
## No firearms in Part I.

var vehicle: Vehicle
var graph: RoadGraph
var path: Array = []
var repath_t := 0.0
var deployed := false
var stuck := 0.0

func setup(v: Vehicle, g: RoadGraph) -> void:
	vehicle = v
	graph = g
	v.siren = true

func _physics_process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or vehicle.player_driver != null:
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	if Wanted.stars <= 0:
		vehicle.siren = false
		vehicle.throttle = 0.0
		vehicle.brake = 1.0
		return
	vehicle.siren = true
	var pos := vehicle.global_position
	var ppos := player.global_position
	if Wanted.can_unit_see(vehicle, ppos):
		Wanted.report_seen(ppos)
	var nav_pos := Wanted.last_seen_pos if Wanted.searching and Wanted.last_seen_pos != Vector3.ZERO else ppos
	var dist := pos.distance_to(nav_pos)
	repath_t -= delta
	if repath_t <= 0.0 and dist > 70.0:
		repath_t = 2.0
		path = graph.find_path(graph.nearest_node(pos), graph.nearest_node(nav_pos), 2500)
	var target := nav_pos
	if dist > 70.0 and path.size() > 1:
		while path.size() > 1 and graph.nodes[path[0]].distance_to(pos) < 12.0:
			path.pop_front()
		target = graph.nodes[path[0]]
	var to := target - pos
	to.y = 0
	var fwd := -vehicle.global_transform.basis.z
	var right := vehicle.global_transform.basis.x
	var ang := atan2(to.dot(right), to.dot(fwd))
	vehicle.steer = clampf(ang * 2.0, -1.0, 1.0)
	var on_foot := player.vehicle == null
	var pv := player.vehicle as Vehicle
	var player_stopped := pv != null and pv.linear_velocity.length() < 3.0
	if not Wanted.searching and (on_foot or player_stopped) and pos.distance_to(ppos) < 14.0:
		vehicle.throttle = 0.0
		vehicle.brake = 1.0
		if not deployed and vehicle.speed() < 3.0:
			deployed = true
			var world := get_tree().get_first_node_in_group("world")
			if world:
				for i in 2:
					world.spawn_npc(Registry.random_officer(), vehicle.exit_position() + Vector3(i * 1.2, 0, 0), "police")
		return
	var want := 26.0 if absf(ang) < 0.6 else 9.0
	var fs := vehicle.forward_speed()
	vehicle.throttle = 1.0 if fs < want else 0.0
	vehicle.brake = 0.0 if fs < want + 2.0 else 0.5
	if absf(ang) > 2.2 and fs < 4.0:
		vehicle.throttle = -0.8
		vehicle.steer = -vehicle.steer
	if fs < 1.0:
		stuck += delta
		if stuck > 2.5:
			vehicle.throttle = -1.0
			vehicle.steer = -signf(ang)
			if stuck > 4.0:
				stuck = 0.0
	else:
		stuck = 0.0
