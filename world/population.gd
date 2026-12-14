class_name Population
extends Node
## Keeps traffic, pedestrians and police alive around the player.
## Spawns out of close view, despawns far away, and respects quality budgets,
## the time of day (Clock.density_factor) and the player's density settings.

var world: Node
var graph: RoadGraph
var rng := RandomNumberGenerator.new()
var max_cars := 22
var max_peds := 30
var car_spawn_r := 140.0
var car_despawn_r := 230.0
var ped_spawn_r := 70.0
var ped_despawn_r := 120.0
var enabled := true
var _t := 0.0
const PED_CAST := ["passenger", "shopkeeper", "landlord", "stranded", "asha_tai"]
const PED_SPECIES_POOL := ["deer", "goat", "bear", "dog", "monkey", "elephant", "buffalo", "fox", "tiger"]

func setup(w: Node, g: RoadGraph) -> void:
	world = w
	graph = g
	rng.randomize()
	var q := Settings.quality_tier()
	var t: Dictionary = Registry.config.get("traffic", {})
	var p: Dictionary = Registry.config.get("peds", {})
	max_cars = int(t.get("max_cars_" + q, 22))
	max_peds = int(p.get("max_" + q, 30))
	car_spawn_r = float(t.get("spawn_radius", 140))
	car_despawn_r = float(t.get("despawn_radius", 230))
	ped_spawn_r = float(p.get("spawn_radius", 70))
	ped_despawn_r = float(p.get("despawn_radius", 120))
	_register_ambient_cast()

func _register_ambient_cast() -> void:
	## Generic townsfolk so crowds look varied; not story characters.
	var palette := ["#a07850", "#8a6a4a", "#c9a06a", "#6a5040", "#d8c8b0", "#5a4a3a", "#b88a5c", "#7a7a7a"]
	var shirts := ["#3a5a8a", "#8a3a3a", "#3a8a5a", "#d8d0b0", "#6a3a8a", "#e0a030", "#2a2a2a", "#f0f0f0", "#c05080"]
	for i in 16:
		var id := "town_%d" % i
		if Registry.cast.has(id):
			continue
		Registry.cast[id] = {
			"id": id, "name": "Mumbaikar",
			"species": PED_SPECIES_POOL[i % PED_SPECIES_POOL.size()],
			"body": palette[i % palette.size()],
			"clothes": shirts[(i * 7) % shirts.size()],
			"pants": ["#2a2a3a", "#4a3a2a", "#3a3a3a", "#d8d0c0"][i % 4],
			"height": 1.6 + (i % 5) * 0.06,
		}

func _physics_process(delta: float) -> void:
	_t += delta
	if _t < 0.5 or not enabled:
		return
	_t = 0.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var focus := player.global_position
	var dens := Clock.density_factor()
	_cull(focus)
	_spawn_cars(focus, int(max_cars * dens * float(Settings.get_value("traffic_density", 1.0))))
	_spawn_peds(focus, int(max_peds * dens * float(Settings.get_value("ped_density", 1.0))))
	_police(focus)

func _cull(focus: Vector3) -> void:
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v.persistent or v.mission_owned or v.player_driver != null:
			continue
		if v.global_position.distance_to(focus) > car_despawn_r:
			v.queue_free()
	for n in get_tree().get_nodes_in_group("npc"):
		if n.protected or n.mission_tag != "":
			continue
		var lim := ped_despawn_r if n.role != "police" else car_despawn_r
		if n.global_position.distance_to(focus) > lim:
			n.queue_free()

func _count(group: String, filter: Callable) -> int:
	var c := 0
	for n in get_tree().get_nodes_in_group(group):
		if filter.call(n):
			c += 1
	return c

func _spawn_cars(focus: Vector3, budget: int) -> void:
	var cur := _count("vehicles", func(v): return v.ai is TrafficDriver)
	var tries := 0
	while cur < budget and tries < 6:
		tries += 1
		# roads are a 150 m grid, so pick a point ALONG a road edge (not only
		# junction nodes) in the ring between 55% and 100% of the spawn radius
		var nodes := graph.nodes_within(focus, car_spawn_r + 160.0)
		if nodes.is_empty():
			return
		var na: int = nodes[rng.randi() % nodes.size()]
		if graph.adj[na].is_empty():
			continue
		var nb: int = graph.adj[na][rng.randi() % graph.adj[na].size()]
		var pos := graph.lane_point(na, nb, rng.randf_range(0.1, 0.8))
		var d := pos.distance_to(focus)
		if d < car_spawn_r * 0.55 or d > car_spawn_r:
			continue
		if _occupied(pos, 7.0):
			continue
		var cls := _pick_class(pos)
		var v: Vehicle = world.spawn_vehicle(cls, pos, graph.nodes[nb] - graph.nodes[na])
		var drv := TrafficDriver.new()
		v.add_child(drv)
		drv.setup(v, graph, na, nb)
		v.set_ai(drv, "town_%d" % (rng.randi() % 16) if cls != "bus" else "gajju")
		cur += 1

func _spawn_peds(focus: Vector3, budget: int) -> void:
	var cur := _count("npc", func(n): return n.role == "ped")
	var tries := 0
	while cur < budget and tries < 4:
		tries += 1
		var nodes := graph.nodes_within(focus, ped_spawn_r)
		if nodes.is_empty():
			return
		var na: int = nodes[rng.randi() % nodes.size()]
		if graph.adj[na].is_empty():
			continue
		var nb: int = graph.adj[na][rng.randi() % graph.adj[na].size()]
		var pos := graph.sidewalk_point(na, nb, rng.randf(), 1.0 if rng.randf() < 0.5 else -1.0)
		if pos.distance_to(focus) < 25.0:
			continue
		world.spawn_npc("town_%d" % (rng.randi() % 16), pos, "ped")
		cur += 1

func _police(focus: Vector3) -> void:
	if Wanted.stars <= 0:
		return
	var want := Wanted.units_for_stars()
	var cars := _count("vehicles", func(v): return v.ai is PoliceDriver)
	if cars < int(want["cars"]):
		var nodes := graph.nodes_within(focus, 160.0)
		for i in 6:
			if nodes.is_empty():
				break
			var na: int = nodes[rng.randi() % nodes.size()]
			var p := graph.nodes[na]
			if p.distance_to(focus) < 70.0 or graph.adj[na].is_empty():
				continue
			var nb: int = graph.adj[na][0]
			var v: Vehicle = world.spawn_vehicle("police", graph.lane_point(na, nb, 0.2), focus - p)
			var drv := PoliceDriver.new()
			v.add_child(drv)
			drv.setup(v, graph)
			v.set_ai(drv, Registry.random_officer())
			break
	var foot := _count("npc", func(n): return n.role == "police" and not n.dead)
	if foot < int(want["foot"]):
		var nodes2 := graph.nodes_within(focus, 70.0)
		if not nodes2.is_empty():
			var na2: int = nodes2[rng.randi() % nodes2.size()]
			var p2 := graph.nodes[na2] + Vector3(5, 0, 5)
			if p2.distance_to(focus) > 25.0:
				world.spawn_npc(Registry.random_officer(), p2, "police")

func _occupied(pos: Vector3, r: float) -> bool:
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v.global_position.distance_to(pos) < r:
			return true
	return false

func _pick_class(pos: Vector3) -> String:
	var zone: Dictionary = Registry.zones.get(Registry.zone_at(pos), {})
	var weights: Dictionary = zone.get("traffic", {"hatchback": 1})
	var total := 0.0
	for k in weights.keys():
		total += float(weights[k])
	var r := rng.randf() * total
	for k in weights.keys():
		r -= float(weights[k])
		if r <= 0.0:
			return str(k)
	return "hatchback"

func clear_all() -> void:
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not v.persistent and not v.mission_owned and v.player_driver == null:
			v.queue_free()
	for n in get_tree().get_nodes_in_group("npc"):
		if not n.protected and n.mission_tag == "":
			n.queue_free()
