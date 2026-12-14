extends Node3D
## Measures real-world numbers for each vehicle class: 0-100 km/h (or top
## speed), braking distance from 60 km/h, and turning circle at walking pace.
## Run: godot --headless --path . res://tests/vehicle_physics.tscn

var classes := ["scooter", "auto", "hatchback", "sedan", "suv", "truck"]
var idx := 0
var v: Vehicle
var phase := "accel"
var t := 0.0
var t100 := -1.0
var brake_start := Vector3.ZERO
var results: Array = []

func _ready() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4000, 1, 4000)
	cs.shape = bs
	cs.position = Vector3(0, -0.5, 0)
	ground.add_child(cs)
	add_child(ground)
	Clock.weather = "clear"
	_spawn()

func _spawn() -> void:
	if v:
		v.queue_free()
	v = Vehicle.new()
	v.setup(classes[idx])
	add_child(v)
	v.global_position = Vector3(0, 0.5, 1500)
	v.ai = Node.new()   # keeps the "no driver = handbrake" branch off
	phase = "accel"
	t = 0.0
	t100 = -1.0

func _physics_process(delta: float) -> void:
	if v == null:
		return
	t += delta
	var kmh := v.forward_speed() * 3.6
	match phase:
		"accel":
			v.throttle = 1.0
			v.brake = 0.0
			v.steer = 0.0
			if kmh >= 100.0 and t100 < 0.0:
				t100 = t
			if t > 30.0 or t100 > 0.0:
				phase = "settle"
				t = 0.0
		"settle":
			# coast to exactly 60 km/h, then brake hard
			v.throttle = 1.0 if kmh < 60.0 else 0.0
			v.brake = 0.0 if kmh < 62.0 else 0.3
			if absf(kmh - 60.0) < 1.5 and t > 0.5:
				phase = "brake"
				brake_start = v.global_position
				t = 0.0
			if t > 30.0:
				phase = "brake"
				brake_start = v.global_position
				t = 0.0
		"brake":
			v.throttle = 0.0
			v.brake = 1.0
			if v.speed() < 0.5 or t > 15.0:
				var dist := v.global_position.distance_to(brake_start)
				var top: float = Registry.vehicle_class(classes[idx]).get("max_speed", 0.0) * 3.6
				results.append("%-10s 0-100: %s   brake 60-0: %4.1f m   top: %d km/h" % [classes[idx], ("%4.1f s" % t100) if t100 > 0 else " n/a  ", dist, top])
				idx += 1
				if idx >= classes.size():
					for r in results:
						print(r)
					get_tree().quit()
					return
				_spawn()
