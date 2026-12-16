extends Node3D
## v0.7 boot banner, character layer: Sheru front and centre with Panther and
## Sandu behind him, low heroic angle, warm sodium rim + cool key, rendered on
## a transparent background (xvfb-run + opengl3, --resolution 1920x1080).
## art_src/key_art.py grades it over the city plate (tests/city_tour view
## "key_plate") into the boot splash. Not CI.
var frame := 0
var cam: Camera3D
var cast: Array = []

func _ready() -> void:
	get_viewport().transparent_bg = true
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.5, 0.62)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.78
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()     # cool moon/city key from camera left
	key.rotation = Vector3(-0.5, 0.55, 0)
	key.light_energy = 0.95
	key.light_color = Color(0.85, 0.9, 1.0)
	key.shadow_enabled = true
	add_child(key)
	var rim := DirectionalLight3D.new()     # hot sodium rim from behind right
	rim.rotation = Vector3(-0.25, PI + 0.8, 0)
	rim.light_energy = 1.3
	rim.light_color = Color(1.0, 0.68, 0.32)
	add_child(rim)
	var rim2 := DirectionalLight3D.new()
	rim2.rotation = Vector3(-0.15, PI - 0.8, 0)
	rim2.light_energy = 0.7
	rim2.light_color = Color(1.0, 0.82, 0.55)
	add_child(rim2)
	var fill := OmniLight3D.new()           # gold bounce off the chains, from below
	fill.position = Vector3(0.4, 0.6, -1.6)
	fill.omni_range = 4.0
	fill.light_energy = 0.3
	fill.light_color = Color(1.0, 0.8, 0.45)
	add_child(fill)
	for spec in [["panther", Vector3(-1.1, 0, 1.1), -0.2], ["sandu", Vector3(1.15, 0, 1.2), 0.25], ["sheru", Vector3(0, 0, 0), 0.0]]:
		var m := CharacterModel.new()
		add_child(m)
		m.setup(str(spec[0]), "white_suit" if spec[0] == "sheru" else "")
		m.position = spec[1]
		m.rotation.y = float(spec[2])
		m.pose = "chashma" if spec[0] == "sheru" else "stand"
		m.animate(0.0, 0.016)
		for i in 8:
			m.animate(0.0, 0.1)
		cast.append(m)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 34.0
	cam.global_position = Vector3(0.55, 0.75, -4.4)
	cam.look_at(Vector3(0.0, 1.45, 0.3))

func _process(_d: float) -> void:
	frame += 1
	for m: CharacterModel in cast:
		m.animate(0.0, 0.0)
	if frame == 12:
		get_viewport().get_texture().get_image().save_png("/tmp/key_cast.png")
		get_tree().quit()
