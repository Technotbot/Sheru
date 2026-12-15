extends Node
## Loose street props check (xvfb-run + opengl3): rain, puddles, a car driven
## through a row of bins/crates. Saves frames to /tmp/props and prints how many
## props got knocked. Not CI.
var world: GameWorld
var t := 0.0
var n := 0
var car: Vehicle
var target: RigidBody3D
var cam: Camera3D
var start_pos := {}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/props")
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	world.population.enabled = false
	Clock.set_weather("rain")
	Clock.time_of_day = 17.5

func _physics_process(delta: float) -> void:
	t += delta
	if t > 2.0 and target == null:
		# pick the nearest spawned prop and line a car up to hit it
		var best_d := 1e9
		for c in world.loose_props.get_children():
			if c is RigidBody3D:
				var d: float = (c as RigidBody3D).global_position.distance_to(world.player.global_position)
				if d < best_d:
					best_d = d
					target = c
		if target == null:
			print("PROPS none spawned")
			get_tree().quit(1)
			return
		for c in world.loose_props.get_children():
			if c is RigidBody3D:
				start_pos[c.get_instance_id()] = (c as RigidBody3D).global_position
		var tp := target.global_position
		var back := Vector3(1, 0, 0)
		car = world.spawn_vehicle("car", tp + back * 12.0 + Vector3(0, 0.6, 0), -back)
		car.persistent = true
		world.player.global_position = tp + Vector3(-6, 0.2, 7)
		cam = Camera3D.new()
		add_child(cam)
		cam.global_position = tp + Vector3(-7, 2.2, 6)
		cam.look_at(tp + Vector3(4, 0.5, 0))
		cam.current = true
	if car and is_instance_valid(car):
		var to := target.global_position - car.global_position
		to.y = 0.0
		if t < 6.0:
			car.linear_velocity = car.linear_velocity.lerp(to.normalized() * 12.0, 0.1)
		car.global_position.y = maxf(car.global_position.y, 0.3)

func _process(_d: float) -> void:
	if target == null:
		return
	if int(t * 4.0) > n and n < 44:
		n += 1
		var img := get_viewport().get_texture().get_image()
		if img:
			img.save_png("/tmp/props/%02d.png" % n)
	if t > 11.5:
		var moved := 0
		for c in world.loose_props.get_children():
			if c is RigidBody3D and start_pos.has(c.get_instance_id()):
				if (c as RigidBody3D).global_position.distance_to(start_pos[c.get_instance_id()]) > 0.3:
					moved += 1
		print("PROPS spawned=%d knocked=%d puddles=%d" % [start_pos.size(), moved, world.loose_props._puddles.size()])
		get_tree().quit(0)
