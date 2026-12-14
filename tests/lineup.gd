extends Node3D
## Renders the main cast side by side (needs xvfb-run + opengl3). Not CI.
var out := "/tmp/lineup"
var frame := 0
var cam: Camera3D

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	sun.light_energy = 1.3
	add_child(sun)
	var floor_m := MeshKit.box(self, Vector3(40, 0.2, 20), Vector3(0, -0.1, 0), "#9a958a")
	var ids := ["sheru", "sandu", "chintu", "panther", "meera", "gajju", "asha_tai", "dog_don", "kala_don", "fox_seth", "bagha", "sultan"]
	var t := Time.get_ticks_usec()
	for i in ids.size():
		var m := CharacterModel.new()
		add_child(m)
		m.setup(ids[i], "white_suit" if ids[i] == "sheru" else "")
		m.position = Vector3((i - ids.size() * 0.5) * 1.5, 0, 0)
		m.rotation.y = 0.0
		m.animate(0.0, 0.016)
	print("built %d characters in %.1f ms" % [ids.size(), (Time.get_ticks_usec() - t) / 1000.0])
	t = Time.get_ticks_usec()
	for i in 20:
		var m2 := CharacterModel.new()
		add_child(m2)
		m2.setup("sheru", "white_suit")
		m2.position = Vector3(100 + i, 0, 0)
	print("20 cached rebuilds in %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var c := 0
	for n in find_children("*", "MeshInstance3D", true, false):
		if n.get_parent() is Node3D and n.global_position.x < 50:
			c += 1
	print("mesh instances for 12 characters: ", c - 1)
	cam = Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 1.6, -11.5)
	cam.look_at(Vector3(0, 1.1, 0))
	cam.fov = 60
	cam.current = true

func _process(_d: float) -> void:
	frame += 1
	if frame == 10:
		get_viewport().get_texture().get_image().save_png(out + "/lineup.png")
		# Sheru is ids[0] at x = -9 (see the spacing above)
		cam.position = Vector3(-9.0, 1.95, -1.7)
		cam.look_at(Vector3(-9.0, 1.85, 0))
		cam.fov = 40
	if frame == 20:
		get_viewport().get_texture().get_image().save_png(out + "/sheru_close.png")
		cam.position = Vector3(-8.2, 1.5, -3.4)
		cam.look_at(Vector3(-9.0, 1.25, 0))
		cam.fov = 45
	if frame == 30:
		get_viewport().get_texture().get_image().save_png(out + "/sheru_full.png")
		get_tree().quit()
