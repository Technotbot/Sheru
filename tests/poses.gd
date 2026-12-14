extends Node3D
## Renders every pose and emotion side by side (needs xvfb-run + opengl3). Not CI.
## Output: /tmp/poses/poses_<n>.png at a few moments of the cycles, plus face close-ups.
var out := "/tmp/poses"
var frame := 0
var cam: Camera3D
var models: Array[CharacterModel] = []
var speeds: Array[float] = []
const SETUPS := [
	["sheru", "white_suit", "stand", 0.0, "neutral"],
	["sheru", "white_suit", "walk", 1.4, "neutral"],
	["sandu", "", "run", 5.5, "neutral"],
	["chintu", "", "sit", 0.0, "neutral"],
	["panther", "", "ride", 0.0, "neutral"],
	["kala_don", "", "fight", 0.0, "angry"],
	["meera", "", "talk", 0.0, "happy"],
	["gajju", "", "cheer", 0.0, "happy"],
	["dog_don", "", "knocked", 0.0, "neutral"],
	["sheru", "white_suit", "chashma", 0.0, "smug"],
	["fox_seth", "", "talk", 0.0, "surprised"],
	["asha_tai", "", "stand", 0.0, "sad"],
]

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
	MeshKit.box(self, Vector3(40, 0.2, 20), Vector3(0, -0.1, 0), "#9a958a")
	for i in SETUPS.size():
		var su: Array = SETUPS[i]
		var m := CharacterModel.new()
		add_child(m)
		m.setup(str(su[0]), str(su[1]))
		var p := str(su[2])
		m.pose = p if not (p in ["walk", "run"]) else "stand"
		m.set_emotion(str(su[4]))
		m.position = Vector3((i - SETUPS.size() * 0.5 + 0.5) * 1.6, 0, 0)
		m.rotation.y = 0.5 if p in ["walk", "run", "sit", "ride", "knocked"] else 0.0
		models.append(m)
		speeds.append(float(su[3]))
	cam = Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 2.2, -14.0)
	cam.look_at(Vector3(0, 1.0, 0))
	cam.fov = 50
	cam.current = true

func _process(_d: float) -> void:
	frame += 1
	var dt := 1.0 / 60.0
	for i in models.size():
		models[i].animate(speeds[i], dt)
		if frame == 40 and i == 5:
			models[i].punch(false)
		if frame == 95 and i == 5:
			models[i].punch(true)
	if frame in [45, 60, 101]:
		get_viewport().get_texture().get_image().save_png("%s/poses_%d.png" % [out, frame])
	if frame == 102:
		# face close-ups: talking + emotions
		cam.position = Vector3(models[6].position.x, 2.0, -1.9)
		cam.look_at(Vector3(models[6].position.x, 1.95, 0))
		cam.fov = 40
	if frame == 110:
		get_viewport().get_texture().get_image().save_png(out + "/face_talk_happy.png")
		cam.position = Vector3(models[5].position.x, 2.05, -2.0)
		cam.look_at(Vector3(models[5].position.x, 2.0, 0))
	if frame == 118:
		get_viewport().get_texture().get_image().save_png(out + "/face_angry.png")
		get_tree().quit()
