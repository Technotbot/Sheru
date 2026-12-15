extends Node3D
## Renders the Sheru head-and-shoulders used for the app icon on a transparent
## background (xvfb-run + opengl3). art_src/icon_make.py composes the final
## launcher icons from it. Not CI.
var frame := 0
var cam: Camera3D
var m: CharacterModel

func _ready() -> void:
	get_viewport().transparent_bg = true
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.58, 0.62)
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.5, 0.55, 0)
	key.light_energy = 1.05
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.25, PI + 0.8, 0)
	rim.light_energy = 1.3
	rim.light_color = Color(1.0, 0.85, 0.55)
	add_child(rim)
	var rim2 := DirectionalLight3D.new()
	rim2.rotation = Vector3(-0.2, PI - 0.9, 0)
	rim2.light_energy = 0.7
	rim2.light_color = Color(1.0, 0.8, 0.5)
	add_child(rim2)
	m = CharacterModel.new()
	add_child(m)
	m.setup("sheru", "white_suit")
	for i in 8:
		m.animate(0.0, 0.1)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var h := m.head.global_position if m.head else Vector3(0, 1.8, 0)
	var sc := m.scale.y
	var target := h + Vector3(0, -0.22 * sc, 0)
	cam.fov = 30.0
	cam.global_position = target + Vector3(0.75 * sc, 0.12 * sc, -2.3 * sc)
	cam.look_at(target)

func _process(_d: float) -> void:
	frame += 1
	if frame == 10:
		get_viewport().get_texture().get_image().save_png("/tmp/sheru_icon_raw.png")
		get_tree().quit()
