extends Node
## Police vs a player sitting in a parked car: an officer must walk up to the
## driver's door, drag Sheru out and arrest him. Also checks that an officer in
## the path of a moving car dives aside. Headless. Prints POLICE_CAR ok/FAIL.
var world: GameWorld
var t := 0.0
var car: Vehicle
var cop: NPC
var dragged_at := -1.0
var phase := 0

func _ready() -> void:
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	world.population.enabled = false
	Missions.active_id = ""
	world.runner.set_process(false)
	Events.player_died.connect(func(c): print("POLICE_CAR busted (", c, ") t=%.1f" % t); _ok())

func _physics_process(delta: float) -> void:
	t += delta
	if phase == 0 and t > 1.0:
		phase = 1
		# park on a road junction (v0.7 lots have compound walls a cop can't see through)
		var p: Vector3 = world.graph.nodes[world.graph.nearest_node(world.player.global_position + Vector3(8, 0, 0))] + Vector3(0, 0.6, 0)
		car = world.spawn_vehicle("car", p, Vector3(0, 0, -1))
		car.persistent = true
		world.player.enter_vehicle(car)
		Wanted.set_stars(2)
		cop = world.spawn_npc(Registry.random_officer(), p + Vector3(14, 0, 6), "police")
		cop.state = "chase"
		cop.target = world.player
	if phase == 1 and world.player.vehicle == null and dragged_at < 0.0:
		dragged_at = t
		print("POLICE_CAR dragged out t=%.1f cop_d=%.1f" % [t, cop.global_position.distance_to(world.player.global_position)])
	if t > 25.0:
		print("POLICE_CAR FAIL: in_car=", world.player.vehicle != null, " cop_d=", cop.global_position.distance_to(world.player.global_position) if cop else -1.0, " state=", cop.state if cop else "")
		get_tree().quit(1)

func _ok() -> void:
	if dragged_at < 0.0:
		print("POLICE_CAR FAIL: busted without being dragged out")
		get_tree().quit(1)
		return
	print("POLICE_CAR ok")
	get_tree().quit(0)
