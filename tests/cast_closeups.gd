extends Node3D
## Renders a portrait (3/4 view, head and chest) of every cast member (xvfb + opengl3).
## Output: /tmp/cast/<id>.png. Not CI.
var out := "/tmp/cast"
var frame := 0
var ids: Array = []
var idx := 0
var cam: Camera3D
var current: CharacterModel

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.36, 0.42, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, -0.6, 0)
	sun.light_energy = 1.4
	add_child(sun)
	var only := OS.get_environment("CAST_IDS")
	ids = only.split(",") if only != "" else Registry.characters_ids() if Registry.has_method("characters_ids") else []
	cam = Camera3D.new()
	add_child(cam)
	cam.fov = 35
	cam.current = true

func _process(_d: float) -> void:
	frame += 1
	if idx >= ids.size():
		get_tree().quit()
		return
	if frame % 6 == 1:
		if current:
			current.queue_free()
		current = CharacterModel.new()
		add_child(current)
		current.setup(str(ids[idx]), "")
		current.rotation.y = 0.45
		var h := current.height / 1.85
		cam.position = Vector3(-0.9 * h, 1.95 * h, -2.6 * h)
		cam.look_at(Vector3(0, 1.75 * h, 0))
	if current:
		current.animate(0.0, 1.0 / 60.0)
	if frame % 6 == 5:
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, ids[idx]])
		idx += 1
