extends Node
## v0.7 full map: open it, check it pauses the game, starts on the player,
## tap sets a waypoint on a road with a GPS route, tapping the pin clears it,
## zoom stays in range, closing unpauses. Prints MAP ok/FAIL; with SHOTS_DIR
## and a display it saves pictures at city, area and street zoom.
var world: GameWorld
var t := 0.0
var step := 0
var errs: Array[String] = []
var shots := OS.get_environment("SHOTS_DIR")
var m: WorldMap

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	Missions.active_id = ""
	world.runner.set_process(false)
	Clock.time_of_day = 12.0
	world.player.teleport(Registry.anchor_pos("DADAR_STATION") + Vector3(0, 0, 40))

func _process(delta: float) -> void:
	t += delta
	match step:
		0:
			if t > 2.0:
				world.hud.toggle_full_map()
				m = world.hud.world_map
				step = 1
				t = 0.0
		1:
			if t > 0.5:
				if not get_tree().paused:
					errs.append("game not paused while the map is open")
				var me := world.player.global_position
				if m.to_px(Vector2(me.x, me.z)).distance_to(m.size * 0.5) > 4.0:
					errs.append("map did not open centred on the player")
				_shot("area")
				# tap 300 px right of the player
				var tp := m.size * 0.5 + Vector2(300, -120)
				m._tap(tp)
				if not world.markers.has("waypoint"):
					errs.append("tap did not set a waypoint")
				else:
					var wp: Vector3 = world.markers["waypoint"]["pos"]
					var n := world.graph.nearest_node(wp)
					if n < 0 or (world.graph.nodes[n] as Vector3).distance_to(wp) > 1.0:
						errs.append("waypoint not on a road node")
				world.hud.minimap._update_route()
				if world.hud.minimap._route.size() < 2:
					errs.append("no GPS route")
				step = 2
				t = 0.0
		2:
			if t > 0.4:
				_shot("route")
				for i in 30:
					m._zoom_at(m.size * 0.5, 0.7)
				if m.zoom < WorldMap.ZMIN - 0.0001:
					errs.append("zoomed out past the limit")
				step = 3
				t = 0.0
		3:
			if t > 0.4:
				_shot("city")
				m.zoom = 1.2
				m.centre_on_me()
				step = 4
				t = 0.0
		4:
			if t > 0.4:
				_shot("street")
				var wp: Vector3 = world.markers["waypoint"]["pos"]
				m._tap(m.to_px(Vector2(wp.x, wp.z)))
				if world.markers.has("waypoint"):
					errs.append("tapping the pin did not clear the waypoint")
				m.close()
				if get_tree().paused:
					errs.append("closing the map did not unpause")
				step = 5
		5:
			print("MAP ", "ok" if errs.is_empty() else "FAIL " + str(errs))
			get_tree().quit(0 if errs.is_empty() else 1)
			step = 6

func _shot(tag: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots + "/map_" + tag + ".png")
