extends Node3D
## Renders the auction hall from several cutscene angles (xvfb-run + opengl3). Not CI.
var out := "/tmp/hall"
var frame := 0
var cam: Camera3D
var shots: Array = []
var o := Vector3(1350, 400, -5400)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.04, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.45, 0.38)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	we.environment = env
	add_child(we)
	var t := Time.get_ticks_usec()
	Interiors.build_auction_hall(self)
	print("hall built in %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var actors := {"sheru": "AUCTION_SEAT_SHERU", "kala_don": "AUCTION_KALA", "fox_seth": "AUCTION_FOX",
		"panther": "AUCTION_PANTHER", "boli_master": "AUCTION_HOST", "sandu": "AUCTION_SANDU"}
	var models := {}
	for id: String in actors:
		var m := CharacterModel.new()
		add_child(m)
		m.setup(id, "white_suit" if id == "sheru" else "")
		m.global_position = Registry.anchor_pos(actors[id])
		if id in ["sheru", "kala_don", "fox_seth"]:
			m.pose = "sit"
		if id == "boli_master":
			m.rotation.y = PI
		m.animate(0.0, 0.016)
		for i in 10:
			m.animate(0.0, 0.1)
		models[id] = m
	var c := 0
	for nd in find_children("*", "", true, false):
		if nd is MeshInstance3D or nd is MultiMeshInstance3D:
			c += 1
	print("mesh nodes: ", c)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var L := 40.0
	shots = [
		["door", o + Vector3(0, 2.2, L * 0.5 - 3), o + Vector3(0, 2.5, -L * 0.5 + 4), 62.0],
		["stage", o + Vector3(-6, 4.0, -L * 0.5 + 23), o + Vector3(0, 1.5, -L * 0.5 + 7), 50.0],
		["from_stage", o + Vector3(-7, 3.0, -L * 0.5 + 6), o + Vector3(0, 1.0, 0), 62.0],
		["kala_close", _head(models["kala_don"]) + Vector3(0.45, 0.05, -1.9), _head(models["kala_don"]), 45.0],
		["fox_medium", _head(models["fox_seth"]) + Vector3(0.9, -0.15, -3.6), _head(models["fox_seth"]) - Vector3(0, 0.35, 0), 45.0],
		["sheru_low", models["sheru"].global_position + Vector3(0.6, 0.35, -2.8), _head(models["sheru"]) + Vector3(0, 0.15, 0), 50.0],
		["chairs", o + Vector3(8, 1.4, -6), o + Vector3(4, 0.6, 0), 55.0],
		["row_side", o + Vector3(12.5, 1.0, 1.6), o + Vector3(6, 0.7, 1.6), 50.0],
	]

func _head(m: Node3D) -> Vector3:
	return m.global_position + Vector3(0, 1.75, 0)

func _process(_d: float) -> void:
	frame += 1
	var i := frame / 6 - 1
	if frame % 6 == 0 and i >= 0 and i < shots.size():
		var s: Array = shots[i]
		cam.global_position = s[1]
		cam.look_at(s[2])
		cam.fov = s[3]
	if frame % 6 == 5 and i >= 0 and i < shots.size():
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shots[i][0]])
	if i >= shots.size():
		get_tree().quit()
