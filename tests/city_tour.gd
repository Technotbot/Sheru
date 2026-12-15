extends Node
## Look-dev tour: boots the real game world, then parks a free camera at fixed
## views (street level, Marine Drive, aerial) at day, dusk, night and in rain,
## and saves frames to CITY_DIR (default /tmp/city). Needs xvfb + opengl3.
## CITY_ONLY=name,name limits the views. Not CI.

var main: Node
var out := "/tmp/city"
var t := 0.0
var cam: Camera3D
var idx := -1
var hold := 0.0
var views: Array = []

func _ready() -> void:
	if OS.get_environment("CITY_DIR") != "":
		out = OS.get_environment("CITY_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _setup_views() -> void:
	var md := Registry.anchor_pos("MARINE_DRIVE_BREAKUP")
	var dd := Registry.anchor_pos("DADAR_STATION")
	var dh := Registry.anchor_pos("DHARAVI_SHOP")
	var ws := Registry.anchor_pos("WORLI_SEAFACE")
	var cg := Registry.anchor_pos("CHURCHGATE_FRONT")
	var g: RoadGraph = main.world.graph
	var cx := g.coast_x(md.z)
	views = [
		["wall_day", Vector3(cx + 0.5, 4.5, md.z), Vector3(cx - 5.0, -0.8, md.z - 9.0), 15.0, "clear"],
		["wall_rain", Vector3(cx + 0.5, 4.5, md.z), Vector3(cx - 5.0, -0.8, md.z - 9.0), 17.0, "rain"],
		# name, cam pos, look at, hour, weather
		["md_day", md + Vector3(-6, 3.0, 22), md + Vector3(-30, 0, -60), 11.0, "clear"],
		["md_sea_day", md + Vector3(4, 2.2, 0), md + Vector3(60, -1, -20), 16.0, "clear"],
		["md_dusk", md + Vector3(-6, 4.0, 30), md + Vector3(-10, 0, -120), 18.6, "clear"],
		["md_night", md + Vector3(-6, 3.0, 22), md + Vector3(-30, 0, -60), 22.0, "clear"],
		["dadar_day", dd + Vector3(8, 1.7, 14), dd + Vector3(-10, 3, -30), 10.0, "clear"],
		["dadar_rain", dd + Vector3(8, 1.7, 14), dd + Vector3(-10, 3, -30), 17.0, "rain"],
		["dharavi_day", dh + Vector3(6, 1.7, 10), dh + Vector3(-12, 3, -20), 13.0, "clear"],
		["worli_night", ws + Vector3(-5, 2.5, 10), ws + Vector3(40, 0, -60), 21.0, "clear"],
		["churchgate_day", cg + Vector3(10, 1.8, 20), cg + Vector3(-5, 6, -20), 9.0, "clear"],
		["traffic_day", Vector3.ZERO, Vector3.ZERO, 11.0, "clear"],
		["traffic_night", Vector3.ZERO, Vector3.ZERO, 21.0, "clear"],
		["arterial_day", Vector3(1203.5, 1.7, -4300), Vector3(1203.5, 0.5, -4420), 11.0, "clear"],
		["arterial_side", Vector3(1222, 1.7, -4320), Vector3(1190, 1.0, -4360), 11.0, "clear"],
		["local_day", Vector3(1052, 1.7, -4380), Vector3(1052, 0.5, -4480), 15.0, "clear"],
		["oval_day", Vector3(760, 6.0, -760), Vector3(900, 0, -900), 10.0, "clear"],
		# boot-banner plate: Marine Drive's lit curve at blue hour, low and wide
		["key_plate", md + Vector3(-12, 2.2, 40), md + Vector3(-40, 6, -260), 19.4, "clear"],
		["oval_top", Vector3(830, 40, -830), Vector3(900, 0, -900), 10.0, "clear"],
		["aerial_dadar", Vector3(1300, 70, -4200), Vector3(1150, 0, -4400), 12.0, "clear"],
		["aerial_day", md + Vector3(-120, 90, 120), md + Vector3(-300, 0, -300), 15.0, "clear"],
		["aerial_night", md + Vector3(-120, 90, 120), md + Vector3(-300, 0, -300), 21.5, "clear"],
	]
	var only := OS.get_environment("CITY_ONLY")
	if only != "":
		var keep := only.split(",")
		views = views.filter(func(v: Array) -> bool: return keep.has(v[0]))

func _process(delta: float) -> void:
	t += delta
	if t < 4.0:
		return
	if cam == null:
		GameState.new_game()
		Economy.reset()
		main._enter_game(true)
		_setup_views()
		cam = Camera3D.new()
		cam.far = 3000.0
		cam.fov = 60.0
		add_child(cam)
		hold = t + 2.0
		return
	var w: GameWorld = main.world
	if w and w.hud:
		w.hud.visible = false
	for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	Engine.time_scale = 1.0
	if t < hold:
		if idx >= 0:
			Clock.time_of_day = float(views[idx][3])
			_place(views[idx])
		return
	if idx >= 0:
		var img := get_viewport().get_texture().get_image()
		if img:
			img.save_png("%s/%s.png" % [out, views[idx][0]])
		print("PERF %s draws=%d prims=%dk objects=%d vram=%dMB nodes=%d" % [views[idx][0],
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	idx += 1
	if idx >= views.size():
		get_tree().quit()
		return
	var v: Array = views[idx]
	if str(v[0]).begins_with("traffic"):
		_stage_traffic(v)
	Clock.time_of_day = float(v[3])
	if Clock.weather != str(v[4]):
		Clock.set_weather(str(v[4]))
	# stream the city in around the view
	if w and w.player:
		w.player.global_position = (v[1] as Vector3) + ((v[1] as Vector3) - (v[2] as Vector3)).normalized() * 25.0 * Vector3(1, 0, 1) + Vector3(0, -1.0, 0)
	_place(v)
	hold = t + 2.5

func _place(v: Array) -> void:
	cam.current = true
	cam.global_position = v[1]
	cam.look_at(v[2])

var _traffic_done := false

## Parks a line of mixed vehicles along a straight road near Dadar and frames
## them from the footpath (the fleet in the real city light).
func _stage_traffic(v: Array) -> void:
	var g: RoadGraph = main.world.graph
	var dd := Registry.anchor_pos("DADAR_STATION")
	var a := g.nearest_node(dd + Vector3(0, 0, -40))
	var b := -1
	var best := 0.0
	for n: int in g.adj[a]:
		var d: float = g.nodes[a].distance_to(g.nodes[n])
		if d > best:
			best = d
			b = n
	var pa: Vector3 = g.nodes[a]
	var pb: Vector3 = g.nodes[b]
	var dir := (pb - pa).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	if not _traffic_done:
		_traffic_done = true
		var mix := ["taxi", "auto", "bus", "hatchback", "scooter", "sedan", "truck", "suv", "auto", "bike", "van", "taxi", "police", "pickup"]
		var along := 4.0
		for i in mix.size():
			var lane := 1.8 if i % 2 == 0 else -1.8
			var vh: Vehicle = main.world.spawn_vehicle(mix[i], pa + dir * along + side * lane, dir if lane > 0 else -dir)
			vh.freeze = true
			var cl: Array = Registry.vehicle_class(mix[i]).get("size", [2, 2, 4])
			along += float(cl[2]) * 0.6 + 2.0
	v[1] = pa + side * 7.5 + Vector3(0, 1.7, 0) - dir * 3.0
	v[2] = pa + dir * 22.0 + Vector3(0, 0.6, 0)
