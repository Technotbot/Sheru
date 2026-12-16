extends Node3D
## Hero turnaround for the Sheru model: front, 3/4, profile and full body with
## film-style key/fill/rim lights (xvfb-run + opengl3). Not CI.
var out := OS.get_environment("HERO_OUT") if OS.get_environment("HERO_OUT") != "" else "/tmp/hero"
var frame := 0
var cam: Camera3D
var m: CharacterModel
var shots: Array = []

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.15, 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.6)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.6, 0.7, 0)
	key.light_energy = 1.6
	key.shadow_enabled = true
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.3, PI + 0.6, 0)
	rim.light_energy = 1.2
	rim.light_color = Color(1.0, 0.92, 0.8)
	add_child(rim)
	MeshKit.box(self, Vector3(10, 0.2, 10), Vector3(0, -0.1, 0), "#6a6560")
	m = CharacterModel.new()
	add_child(m)
	m.setup(OS.get_environment("HERO_ID") if OS.get_environment("HERO_ID") != "" else "sheru", "white_suit")
	if OS.get_environment("HERO_POSE") != "":
		m.pose = OS.get_environment("HERO_POSE")
	if OS.get_environment("HERO_HOLD") != "":
		m.hold(OS.get_environment("HERO_HOLD"))
	m.animate(0.0, 0.016)
	for i in 8:
		m.animate(0.0, 0.1)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var h := m.head.global_position + Vector3(0, 0.12 * m.scale.y, 0) if m.head else Vector3(0, 2.0, 0)
	shots = [
		["front", h + Vector3(0, 0.02, -1.0), h, 32.0],
		["three_q", h + Vector3(0.7, 0.05, -0.75), h, 32.0],
		["profile", h + Vector3(1.0, 0.0, 0.0), h, 32.0],
		["full", Vector3(0.8, 1.3, -3.6), Vector3(0, 1.1, 0), 40.0],
		["mid", h + Vector3(0.6, -0.35, -1.7), h + Vector3(0, -0.35, 0), 34.0],
		["glasses_off", h + Vector3(0.25, 0.02, -0.9), h, 30.0],
	]
	if m.elbow_r:
		var paw := m.elbow_r.global_transform * Vector3(0, -0.38, 0)
		var fa := Vector3(0, 0, -1)
		var ra := Vector3(-1, 0, 0)
		shots.append(["paw", paw + fa * 0.5 + ra * 0.12 + Vector3(0, 0.06, 0), paw, 34.0])
		shots.append(["paw_rev", paw - fa * 0.3 + ra * 0.42 + Vector3(0, 0.4, 0), paw, 34.0])
		var al := (m.elbow_r.global_position - paw).normalized()
		var fc := m.held.global_position if m.held else paw
		var hz := m.held.global_basis.z.normalized() if m.held else al
		var hy := m.held.global_basis.y.normalized() if m.held else Vector3.UP
		shots.append(["paw_pov", fc + hz * 0.34 + hy * 0.12, fc, 34.0])
		shots.append(["paw_rev_l", paw - fa * 0.3 - ra * 0.42 + Vector3(0, 0.4, 0), paw, 34.0])

func _process(_d: float) -> void:
	frame += 1
	var i := frame / 6 - 1
	if frame % 6 == 0 and i >= 0 and i < shots.size():
		var s: Array = shots[i]
		cam.global_position = s[1]
		cam.look_at(s[2])
		cam.fov = s[3]
		if s[0] == "glasses_off":
			m.set_glasses(false)
	if frame % 6 == 5 and i >= 0 and i < shots.size():
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shots[i][0]])
	if i >= shots.size():
		get_tree().quit()
