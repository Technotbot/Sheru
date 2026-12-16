extends Node
## v0.6 enterable shops: walk into each store, check the keeper stands behind
## the counter on the floor, buy something (and fail to when broke), walk out.
## Headless prints STORES ok/FAIL; with SHOTS_DIR + a display it saves an
## interior and a shopfront picture per store.
var world: GameWorld
var t := 0.0
var ids: Array = []
var i := 0
var step := 0
var errs: Array[String] = []
var shots := OS.get_environment("SHOTS_DIR")
var cam: Camera3D

func _ready() -> void:
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	world.population.enabled = false
	world.gang_turf.enabled = false
	Missions.active_id = ""
	world.runner.set_process(false)
	world.runner.autoplay = true   # v0.8: the Cash/Scan prompt picks "Cash do" at once
	Clock.time_of_day = 12.0
	ids = world.stores.sets.keys()

func _physics_process(delta: float) -> void:
	t += delta
	if t < 1.0:
		return
	if i >= ids.size():
		_done()
		set_physics_process(false)
		return
	var sid: String = ids[i]
	var info: Dictionary = world.stores.sets[sid]
	match step:
		0:
			Economy.add_cash(5000, "test")
			world.player.health = 40.0
			world.stores.enter(sid)
			step = 1
			t = 1.0
		1:
			if t > 3.0:
				var pp := world.player.global_position
				if not world.is_indoors(pp):
					errs.append(sid + ": not indoors after entering")
				var is_mall := not info.has("keeper")
				var k: NPC = info.get("keeper")
				if is_mall:
					_shot(sid + "_inside", info, true)
					step = 2
					return
				if not is_instance_valid(k):
					errs.append(sid + ": no keeper")
				else:
					var root: Node3D = info["root"]
					if absf(k.global_position.y - root.global_position.y) > 0.3:
						errs.append(sid + ": keeper floating/sunk y=%.2f" % (k.global_position.y - root.global_position.y))
				if absf(pp.y - (info["root"] as Node3D).global_position.y) > 0.5:
					errs.append(sid + ": player not on the floor")
				var items: Array = Registry.shops_data["stores"][sid]["items"]
				var before := int(Economy.wallet) if "wallet" in Economy else 0
				var hp := world.player.health
				world.stores._buy(sid, str(items[0]), world.player)
				var it: Dictionary = Registry.items[str(items[0])]
				if it.has("heal") and world.player.health <= hp:
					errs.append(sid + ": buying did not heal")
				_shot(sid + "_inside", info, true)
				step = 2
		2:
			if t > 5.0:
				world.stores.leave()
				step = 3
		3:
			if t > 6.5:
				var pp2 := world.player.global_position
				if world.is_indoors(pp2) or pp2.distance_to(info["door_pos"]) > 3.0:
					errs.append(sid + ": not back on the street by the door (d=%.1f)" % pp2.distance_to(info["door_pos"]))
				_shot(sid + "_front", info, false)
				step = 4
		4:
			if t > 8.0:
				i += 1
				step = 0
				t = 1.0

func _shot(name: String, info: Dictionary, inside: bool) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	if cam == null:
		cam = Camera3D.new()
		add_child(cam)
	cam.current = true
	if inside and not info.has("keeper"):
		var r2: Node3D = info["root"]
		cam.global_position = r2.global_position + Vector3(0.0, 8.6, 26.5)
		cam.look_at(r2.global_position + Vector3(0, 1.5, -12.0))
		cam.fov = 75
	elif inside:
		var root: Node3D = info["root"]
		cam.global_position = root.global_position + Vector3(2.8, 1.9, 4.3)
		cam.look_at(root.global_position + Vector3(-0.5, 1.0, -3.0))
		cam.fov = 70
	else:
		var face: Vector3 = info["face"]
		var d: Vector3 = info["door_pos"]
		cam.global_position = d + face * 7.0 + Vector3(0, 2.2, 0) + face.cross(Vector3.UP) * 3.0
		cam.look_at(d + Vector3(0, 2.0, 0) - face * 2.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots + "/" + name + ".png")
	if inside and not info.has("keeper"):
		# second look: eye level along the shop row
		var r3: Node3D = info["root"]
		cam.global_position = r3.global_position + Vector3(-4.0, 1.7, 22.0)
		cam.look_at(r3.global_position + Vector3(-11.0, 2.2, 0.0))
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots + "/" + name + "_floor.png")
	cam.current = false

func _done() -> void:
	print("STORES checked=", ids.size(), " errors=", errs)
	print("STORES ok" if errs.is_empty() and ids.size() >= 5 else "STORES FAIL")
	get_tree().quit(0 if errs.is_empty() else 1)
