extends Node
## Water physics: a crate must float on the swell, a dustbin must sink, a car
## must float for a while then flood and sink (and throw the driver out), and
## the wave function must move. Headless. Prints SEA ok / SEA FAIL.
var world: GameWorld
var t := 0.0
var crate: RigidBody3D
var bin: RigidBody3D
var car: Vehicle
var car_y2 := 99.0
var car_gone_t := -1.0
var errors := 0
var h0 := 99.0
var checked := false

func _ready() -> void:
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	world.population.enabled = false
	Missions.active_id = ""
	world.runner.set_process(false)

func _drop(kind: String, at: Vector3) -> RigidBody3D:
	var rb: RigidBody3D = world.loose_props._spawn({"kind": kind, "pos": at, "yaw": 0.3, "key": "sea_" + kind})
	world.loose_props._live["sea_" + kind] = rb
	rb.sleeping = false
	return rb

func _physics_process(delta: float) -> void:
	t += delta
	var z := Registry.anchor_pos("MARINE_DRIVE_BREAKUP").z
	var cx := world.graph.coast_x(z)
	if t > 0.2 and h0 == 99.0:
		h0 = Ocean.height(cx - 8.0, z)
	if t > 0.5 and crate == null:
		var h1 := Ocean.height(cx - 8.0, z)
		print("SEA swell moves: %.3f -> %.3f" % [h0, h1])
		if absf(h1 - h0) < 0.005:
			errors += 1
		crate = _drop("crate", Vector3(cx - 8.0, 1.5, z))
		bin = _drop("dustbin", Vector3(cx - 8.0, 1.5, z + 4.0))
		car = world.spawn_vehicle("car", Vector3(cx - 9.0, 2.0, z + 12.0), Vector3(0, 0, -1))
		world.player.enter_vehicle(car)
	if crate == null:
		return
	if is_instance_valid(car) and int(t * 10) % 10 == 0 and t > 1.0:
		print("SEA car t=%.0f y=%.2f" % [t, car.global_position.y])
	if t > 3.0 and car_y2 == 99.0 and is_instance_valid(car):
		car_y2 = car.global_position.y
		print("SEA car at 2.5 s: y=%.2f (still afloat?)" % car_y2)
	if car_gone_t < 0.0 and not is_instance_valid(car):
		car_gone_t = t
		print("SEA car sank at t=%.1f, driver in car=%s" % [t, world.player.vehicle != null])
	if t > 9.0 and not checked:
		checked = true
		var cy := crate.global_position.y
		var by := bin.global_position.y if is_instance_valid(bin) else -99.0
		var h := Ocean.height(crate.global_position.x, crate.global_position.z)
		print("SEA crate y=%.2f surface=%.2f  bin y=%.2f" % [cy, h, by])
		if absf(cy - h) > 0.8:
			print("SEA FAIL crate not floating")
			errors += 1
		if by > -2.0:
			print("SEA FAIL bin did not sink")
			errors += 1
	if t > 20.0:
		if car_y2 < -2.0:
			print("SEA FAIL car sank at once")
			errors += 1
		if car_gone_t < 0.0:
			print("SEA FAIL car never sank y=", car.global_position.y if is_instance_valid(car) else 0.0)
			errors += 1
		if world.player.vehicle != null:
			errors += 1
		print("SEA ok" if errors == 0 else "SEA FAIL errors=%d" % errors)
		get_tree().quit(0 if errors == 0 else 1)
