extends Node3D
## Renders a prop / building GLB from 4 angles with daylight (env PROP=name).
## xvfb-run ... res://tests/prop_view.tscn  -> /tmp/prop_<name>_*.png
var frame := 0
var cam: Camera3D
var shots: Array = []
var pname := "police_chowki"

func _ready() -> void:
	if OS.get_environment("PROP") != "":
		pname = OS.get_environment("PROP")
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.35, 0.55, 0.85)
	sm.sky_horizon_color = Color(0.8, 0.85, 0.9)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = false
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.9, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	MeshKit.box(self, Vector3(80, 0.2, 80), Vector3(0, -0.1, 0), "#6e6a64")
	var n := PropKit.inst(self, pname, Vector3.ZERO, 0.0)
	if OS.get_environment("NOFX") == "":
		MaterialFX.enhance(n)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 55
	shots = [
		["front", Vector3(0, 1.7, -20), Vector3(0, 4.5, 0)],
		["three_q", Vector3(-14, 2.5, -16), Vector3(0, 4, 0)],
		["street", Vector3(5, 1.6, -11.5), Vector3(-1, 3.5, 0)],
		["verandah", Vector3(1.5, 1.7, -6.2), Vector3(-3, 1.8, -2.5)],
		["aerial", Vector3(-16, 22, -20), Vector3(0, 6, 0)],
	]

func _process(_d: float) -> void:
	frame += 1
	var i := frame / 8 - 1
	if frame % 8 == 0 and i >= 0 and i < shots.size():
		cam.global_position = shots[i][1]
		cam.look_at(shots[i][2])
	if frame % 8 == 7 and i >= 0 and i < shots.size():
		get_viewport().get_texture().get_image().save_png("/tmp/prop_%s_%s.png" % [pname, shots[i][0]])
	if i >= shots.size():
		get_tree().quit()
