extends Node3D
## Renders every vehicle design in rows (needs xvfb-run + opengl3). Not CI.
## FLEET_CLASS=sedan limits it to one class. Writes /tmp/fleet/*.png.
var out := "/tmp/fleet"
var frame := 0
var cam: Camera3D
var shots: Array = []
var idx := 0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.68, 0.74)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.6, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	MeshKit.box(self, Vector3(900, 0.2, 60), Vector3(300, -0.1, 0), "#77736b")
	var only := OS.get_environment("FLEET_CLASS")
	var x := 0.0
	var all: Array = []
	for cls: String in ["hatchback", "sedan", "taxi", "suv", "police", "van", "pickup", "truck", "bus", "auto", "scooter", "bike", "bicycle"]:
		if only != "" and cls != only:
			continue
		for e: Dictionary in VehicleModel.variants(cls):
			all.append(e)
	var cols := ["#b0141c", "#1e3c78", "#e8e8e8", "#2b2b2b", "#c0c0c0", "#2a6a4a"]
	for i in all.size():
		var e: Dictionary = all[i]
		var sz: Array = e["size"]
		var h := Node3D.new()
		add_child(h)
		var w := float(sz[0])
		x += w * 0.5 + 0.9
		h.position = Vector3(x, 0, 0)
		h.rotation.y = 0.35
		x += w * 0.5 + 0.9 + float(sz[2]) * 0.45
		VehicleModel.build(h, str(e["class"]), {"variant": e["id"]}, cols[i % cols.size()], Vector3(float(sz[0]), float(sz[1]), float(sz[2])))
		var lab := MeshKit.label(h, str(e["id"]), Vector3(0, float(sz[1]) + 0.6, 0), 40, Color(1, 1, 1))
		shots.append([h.position, float(sz[2]), float(sz[1])])
	cam = Camera3D.new()
	add_child(cam)
	cam.fov = 40
	cam.current = true

func _process(_d: float) -> void:
	frame += 1
	if frame % 4 == 1:
		if idx >= shots.size():
			get_tree().quit()
			return
		var p: Vector3 = shots[idx][0]
		var L: float = shots[idx][1]
		var H: float = shots[idx][2]
		var d := maxf(L, H * 1.6) * 1.35 + 1.5
		cam.position = p + Vector3(-d * 0.55, H * 0.7 + 0.6, -d * 0.8)
		cam.look_at(p + Vector3(0, H * 0.45, 0))
	elif frame % 4 == 3:
		get_viewport().get_texture().get_image().save_png(out + "/%02d.png" % idx)
		idx += 1
