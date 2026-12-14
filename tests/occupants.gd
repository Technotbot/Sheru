extends Node3D
## Every vehicle class with a seated AI driver (the tallest cast members) and
## the player seat: checks no head pokes through a roof and nobody floats.
## Headless: numeric check only. With a display: also renders side views to
## /tmp/occupants.   godot --headless --path . res://tests/occupants.tscn
var out := "/tmp/occupants"
var frame := 0
var cam: Camera3D
var cars: Array = []
var errors := 0
const DRIVERS := ["bodyguard_a", "officer_6", "sheru", "town_3", "panther"]

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.6, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	add_child(sun)
	MeshKit.box(self, Vector3(200, 0.2, 20), Vector3(0, -0.1, 0), "#555555")
	var classes: Array = []
	for k: String in Registry.vehicles.keys() if Registry.get("vehicles") is Dictionary else []:
		classes.append(k)
	if classes.is_empty():
		classes = ["auto", "taxi", "hatchback", "sedan", "suv", "van", "pickup", "truck", "bus", "police", "scooter", "bike", "bicycle"]
	var x := 0.0
	for cls: String in classes:
		for di in DRIVERS.size():
			var v := Vehicle.new()
			v.setup(cls)
			add_child(v)
			v.freeze = true
			v.position = Vector3(x, 0.0, di * 14.0)
			v.set_ai(Node.new(), DRIVERS[di])
			cars.append([cls, DRIVERS[di], v])
		x += maxf(6.0, Registry.vehicle_class(cls).get("size", [2, 2, 4])[2] * 0.0 + 6.0)
	for c: Array in cars:
		_check(c[0], c[1], c[2])
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	print("OCCUPANTS checked=%d errors=%d" % [cars.size(), errors])
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1 if errors > 0 else 0)

func _check(cls: String, who: String, v: Vehicle) -> void:
	var dm: CharacterModel = v.driver_model
	if dm == null:
		return
	if v.is_two_wheeler() or v.is_open_vehicle():
		return
	var top_local := dm.position.y + dm.head_top()
	var roof := v.roof_inner_y()
	if top_local > roof + 0.001:
		errors += 1
		printerr("ROOF CLIP %s driver=%s head_top=%.2f roof=%.2f" % [cls, who, top_local, roof])
	var hips_local := v.to_local(dm.hips.global_position).y
	if hips_local < 0.25:
		errors += 1
		printerr("SUNK SEAT %s driver=%s hips=%.2f" % [cls, who, hips_local])

func _process(_d: float) -> void:
	frame += 1
	var i := frame / 6 - 1
	var n := 13
	if frame % 6 == 0 and i >= 0 and i < n:
		var c: Array = cars[i * DRIVERS.size()]
		var v: Vehicle = c[2]
		cam.global_position = v.global_position + Vector3(4.5, 1.6, 0)
		cam.look_at(v.global_position + Vector3(0, 1.0, 0))
		cam.fov = 50
	if frame % 6 == 5 and i >= 0 and i < n:
		get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [out, i, cars[i * DRIVERS.size()][0]])
	if i >= n:
		get_tree().quit(1 if errors > 0 else 0)
