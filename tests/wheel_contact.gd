extends Node3D
## QA: every vehicle design rests with its tyres ON the road: the lowest point
## of each wheel within 3 cm of the ground (Hiri: "tyres go inside roads").
var errors: Array = []
var checked := 0

func _ready() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2000, 1, 40)
	cs.shape = bs
	cs.position = Vector3(0, -0.5, 0)
	ground.add_child(cs)
	add_child(ground)
	MeshKit.box(self, Vector3(2000, 0.02, 40), Vector3(0, -0.01, 0), "#555555")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle_models.json"))
	var ids: Array = d["models"]
	var only := OS.get_environment("WHEEL_IDS")
	var vs: Array = []
	var x := 0.0
	for e: Dictionary in ids:
		if only != "" and not (str(e["id"]) in only.split(",")):
			continue
		var v := Vehicle.new()
		v.setup(str(e["class"]), "", str(e["id"]))
		add_child(v)
		v.global_position = Vector3(x, 0.6, 0)
		x += 8.0
		vs.append(v)
	for i in 120:
		await get_tree().physics_frame
	for v: Vehicle in vs:
		for w: Node3D in v.wheels:
			var lo := _lowest(w)
			checked += 1
			if absf(lo) > 0.03:
				errors.append("%s wheel bottom %.2f m" % [v.variant, lo])
	print("WHEELS checked=", checked, " errors=", errors.size())
	for e in errors.slice(0, 12):
		print("  ", e)
	var shots := OS.get_environment("SHOTS_DIR")
	if shots != "" and DisplayServer.get_name() != "headless" and not vs.is_empty():
		var cam := Camera3D.new()
		add_child(cam)
		var t: Vehicle = vs[0]
		cam.global_position = t.global_position + t.global_transform.basis.x * 5.0 + Vector3(0, 0.6, 0)
		cam.look_at(t.global_position + Vector3(0, 0.4, 0))
		cam.current = true
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.7, 0.6, 0)
		add_child(sun)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots + "/wheels.png")
	print("WHEELS ok" if errors.is_empty() else "WHEELS FAIL")
	get_tree().quit(0 if errors.is_empty() else 1)

func _lowest(n: Node3D) -> float:
	var lo := INF
	for c in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
		var mi := c as MeshInstance3D
		var ab := mi.get_aabb()
		var xf := mi.global_transform
		for k in 8:
			var p := xf * ab.get_endpoint(k)
			lo = minf(lo, p.y)
	return lo
