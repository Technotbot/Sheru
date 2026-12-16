class_name Stores
extends Node
## v0.6 enterable shops (data/shops.json "stores"). Each has a lit shopfront on
## the street with a door, and a finished interior (built away from the map,
## like the auction hall) you step into with a fade: shelves of goods, a
## counter, fans, lights, its own music. The shopkeeper stands behind the
## counter, greets Sheru with a line that follows the story, talks when you buy
## (or when you can't pay), and once in a while tells you something about the
## story. Buying heals (food, chai, medicine) or adds followers (style).

var world: Node
var sets := {}         # sid -> {root, entry, exit_pos, keeper, door_pos}
var inside := ""
var _greet_t := 0.0
var _paying := false
const BASE := Vector3(1500, 400, -5650)

func setup(w: Node) -> void:
	world = w
	var stores: Dictionary = Registry.shops_data.get("stores", {})
	var i := 0
	for sid: String in stores.keys():
		_build(sid, stores[sid], i)
		i += 1

func _process(delta: float) -> void:
	if inside == "":
		return
	if _greet_t > 0.0:
		_greet_t -= delta
		if _greet_t <= 0.0:
			_story_line(inside)

# ------------------------------------------------------------ street side

func _build(sid: String, s: Dictionary, idx: int) -> void:
	var d: Array = s.get("door", [0, 0])
	var f: Array = s.get("facing", [-1, 0])
	var face := Vector3(float(f[0]), 0, float(f[1])).normalized()
	var ground := _ground_y(Vector3(float(d[0]), 0, float(d[1])))
	var door := Vector3(float(d[0]), ground, float(d[1]))
	var front := Node3D.new()
	front.name = "Storefront_" + sid
	world.add_child(front)
	front.global_position = door
	front.rotation.y = atan2(face.x, face.z)      # local +Z = toward the road
	if str(s.get("kind", "")) == "mall":
		_mall_front(front, s)
	else:
		_shopfront(front, s)
	var it := Interactable.new()
	world.add_child(it)
	it.global_position = door + face * 1.2
	it.prompt = "E: %s ke andar jao" % str(s.get("name", sid))
	it.available = func(): return Missions.active_id == "" and world.player.vehicle == null
	it.on_use = func(_p): enter(sid)
	# interior
	var root := Node3D.new()
	root.name = "Store_" + sid
	world.interiors.add_child(root)
	root.position = BASE + Vector3(idx * 30.0, 0, 0)
	var info: Dictionary
	if str(s.get("kind", "")) == "mall":
		root.position = Vector3(1750, 400, -5900)
		info = _mall_interior(root, s)
	else:
		info = _interior(root, sid, s)
	info["root"] = root
	info["door_pos"] = door + face * 2.2
	info["face"] = face
	sets[sid] = info
	if str(s.get("kind", "")) != "mall":
		Music.add_place(root, "mall" if str(s.get("kind", "")) == "fashion" else "shop")

func _ground_y(p: Vector3) -> float:
	var space: PhysicsDirectSpaceState3D = (world as Node3D).get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 30, 0), p + Vector3(0, -30, 0), 1)
	var hit: Dictionary = space.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else 0.0

func _shopfront(n: Node3D, s: Dictionary) -> void:
	## 6 m wide shop front set into the building line: frame, rolled-up
	## shutter, glass door, lit sign board, awning.
	var sign_col := str(s.get("sign", "#d8382c"))
	MeshKit.box(n, Vector3(6.4, 4.0, 0.3), Vector3(0, 2.0, -0.35), "#d9cfb8")
	MeshKit.static_box(n, Vector3(6.4, 4.0, 0.3), Vector3(0, 2.0, -0.35))
	var glass := MeshKit.box(n, Vector3(4.6, 2.5, 0.05), Vector3(0, 1.3, -0.18), "#9fc0cc")
	var gm := MeshKit.mat("#9fc0cc", false, 0.05)
	gm.metallic = 0.3
	glass.material_override = gm
	var lit := MeshKit.box(n, Vector3(4.4, 2.3, 0.02), Vector3(0, 1.3, -0.22), "#ffe8b8")
	lit.material_override = MeshKit.mat("#ffe0a8", true, 0.6)
	for x: float in [-2.35, -0.6, 0.6, 2.35]:
		MeshKit.box(n, Vector3(0.08, 2.6, 0.08), Vector3(x, 1.3, -0.15), "#2a2a2a")
	MeshKit.box(n, Vector3(4.8, 0.08, 0.08), Vector3(0, 2.6, -0.15), "#2a2a2a")
	MeshKit.box(n, Vector3(1.1, 2.2, 0.05), Vector3(0, 1.1, -0.12), "#3a2a1a")
	MeshKit.box(n, Vector3(0.05, 0.3, 0.05), Vector3(0.4, 1.1, -0.08), "#c9a227")
	var shutter := MeshKit.box(n, Vector3(4.8, 0.45, 0.4), Vector3(0, 2.85, -0.05), "#7a7f84")
	shutter.material_override = MeshKit.mat("#7a7f84", false, 0.4)
	var board := MeshKit.box(n, Vector3(5.6, 0.75, 0.12), Vector3(0, 3.5, -0.12), sign_col)
	board.material_override = MeshKit.mat(sign_col, true, 0.5)
	var l := MeshKit.label(n, str(s.get("name", "")).to_upper(), Vector3(0, 3.5, -0.04), 64, Color(1, 0.97, 0.9))
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.outline_size = 6
	var aw := MeshKit.box(n, Vector3(6.0, 0.06, 1.3), Vector3(0, 2.95, 0.55), "#2a6a4a")
	aw.rotation.x = 0.28
	aw.material_override = MeshKit.mat(sign_col if str(s.get("kind", "")) != "chemist" else "#2c9a4a", false, 0.8)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.86, 0.6)
	lamp.light_energy = 1.2
	lamp.omni_range = 7.0
	lamp.position = Vector3(0, 2.4, 1.2)
	n.add_child(lamp)
	# a step and a couple of crates of stock outside the kirana
	MeshKit.box(n, Vector3(4.0, 0.12, 0.6), Vector3(0, 0.06, 0.1), "#8a8278")
	if str(s.get("kind", "")) == "kirana":
		for x: float in [-2.6, 2.6]:
			MeshKit.box(n, Vector3(0.6, 0.4, 0.45), Vector3(x, 0.2, 0.4), "#a07850")

# ------------------------------------------------------------ interiors

func _interior(n: Node3D, sid: String, s: Dictionary) -> Dictionary:
	var kind := str(s.get("kind", "kirana"))
	var W := 8.0
	var L := 10.0
	var H := 3.4
	var floor_c := {"kirana": "#b8aa90", "chemist": "#eeeeea", "cafe": "#e8e4dc", "fashion": "#8a5a36"}.get(kind, "#b8aa90")
	var wall_c := {"kirana": "#e8d8a8", "chemist": "#e8f2ee", "cafe": "#e9dcc4", "fashion": "#f4efe8"}.get(kind, "#e8d8a8")
	var fl := MeshKit.box(n, Vector3(W, 0.3, L), Vector3(0, -0.15, 0), floor_c)
	fl.material_override = MeshKit.mat(floor_c, false, 0.25 if kind != "fashion" else 0.4)
	MeshKit.static_box(n, Vector3(W, 0.3, L), Vector3(0, -0.15, 0))
	# checker tiles in the cafe and kirana (classic Bombay floor)
	if kind in ["cafe", "kirana"]:
		for ix in 8:
			for iz in 10:
				if (ix + iz) % 2 == 0:
					var t := MeshKit.box(n, Vector3(1.0, 0.01, 1.0), Vector3(-W * 0.5 + 0.5 + ix, 0.005, -L * 0.5 + 0.5 + iz), "#3a3a3a" if kind == "cafe" else "#8a7a5a")
					t.material_override = MeshKit.mat("#2e2e2e" if kind == "cafe" else "#8a7a5a", false, 0.25)
	for w: Array in [[Vector3(W, H, 0.2), Vector3(0, H * 0.5, -L * 0.5 - 0.1)],
			[Vector3(0.2, H, L), Vector3(-W * 0.5 - 0.1, H * 0.5, 0)], [Vector3(0.2, H, L), Vector3(W * 0.5 + 0.1, H * 0.5, 0)],
			[Vector3(3.4, H, 0.2), Vector3(-2.3, H * 0.5, L * 0.5 + 0.1)], [Vector3(3.4, H, 0.2), Vector3(2.3, H * 0.5, L * 0.5 + 0.1)],
			[Vector3(1.2, H - 2.3, 0.2), Vector3(0, H - (H - 2.3) * 0.5, L * 0.5 + 0.1)]]:
		MeshKit.box(n, w[0], w[1], wall_c)
		MeshKit.static_box(n, w[0], w[1])
	# dado (lower wall band) and skirting
	for w2: Array in [[Vector3(W, 1.1, 0.02), Vector3(0, 0.55, -L * 0.5 + 0.01)], [Vector3(0.02, 1.1, L), Vector3(-W * 0.5 + 0.01, 0.55, 0)], [Vector3(0.02, 1.1, L), Vector3(W * 0.5 - 0.01, 0.55, 0)]]:
		MeshKit.box(n, w2[0], w2[1], {"kirana": "#6a8a7a", "chemist": "#b8d8c8", "cafe": "#5a3a22", "fashion": "#e0d6c8"}.get(kind, "#6a8a7a"))
	# exit door (closed glass door with the street glowing through)
	var exit_door := MeshKit.box(n, Vector3(1.2, 2.3, 0.05), Vector3(0, 1.15, L * 0.5 + 0.02), "#ffe8c0")
	exit_door.material_override = MeshKit.mat("#f8e8c8", true, 0.5)
	MeshKit.box(n, Vector3(1.3, 0.1, 0.1), Vector3(0, 2.33, L * 0.5), "#2a2a2a")
	MeshKit.box(n, Vector3(W, 0.2, L), Vector3(0, H + 0.1, 0), "#f2eee6")
	# tube lights + one warm light, a spinning ceiling fan
	for x: float in [-2.2, 2.2]:
		var tl := MeshKit.box(n, Vector3(1.2, 0.05, 0.08), Vector3(x, H - 0.05, -1.0), "#ffffff")
		tl.material_override = MeshKit.mat("#f4fbff", true, 0.5)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.93, 0.82) if kind != "chemist" else Color(0.92, 1.0, 0.98)
	light.light_energy = 2.2
	light.omni_range = 13.0
	light.position = Vector3(0, H - 0.4, -0.5)
	light.shadow_enabled = Settings.quality_tier() != "low"
	n.add_child(light)
	if kind != "fashion" and PropKit.exists("ceiling_fan"):
		var fan := Node3D.new()
		n.add_child(fan)
		fan.position = Vector3(0, H, 1.0)
		PropKit.inst(fan, "ceiling_fan", Vector3.ZERO)
		var tw := fan.create_tween().set_loops()
		tw.tween_property(fan, "rotation:y", TAU, 1.4).from(0.0)
	var counter_z := -2.0
	var keeper_pos := Vector3(0, 0, -3.0)
	match kind:
		"kirana":
			for x: float in [-2.6, 0.0, 2.6]:
				PropKit.inst(n, "shop_shelf", Vector3(x, 0, -L * 0.5 + 0.05), PI)
			for z: float in [-1.5, 1.0]:
				PropKit.inst(n, "shop_shelf", Vector3(-W * 0.5 + 0.05, 0, z), -PI * 0.5)
			PropKit.inst(n, "shop_counter", Vector3(0.6, 0, counter_z), PI)
			PropKit.inst(n, "shop_fridge", Vector3(W * 0.5 - 0.5, 0, 1.6), PI * 0.5)
			# sacks of rice and dal by the counter
			for i in 3:
				var sack := MeshKit.sphere(n, 0.32, Vector3(W * 0.5 - 0.6, 0.3, -1.2 + i * 0.7), "#d8c8a0", Vector3(1, 1.2, 1))
				sack.material_override = MeshKit.mat("#d8c8a0", false, 0.95)
		"chemist":
			for x: float in [-2.2, 0.0, 2.2]:
				PropKit.inst(n, "medicine_shelf", Vector3(x, 0, -L * 0.5 + 0.05), PI)
			PropKit.inst(n, "medicine_shelf", Vector3(W * 0.5 - 0.05, 0, 0.5), PI * 0.5)
			PropKit.inst(n, "shop_counter", Vector3(0, 0, counter_z), PI)
			var cross := MeshKit.box(n, Vector3(0.7, 0.22, 0.05), Vector3(0, 2.9, -L * 0.5 + 0.06), "#2c9a4a")
			cross.material_override = MeshKit.mat("#2cc05a", true, 0.4)
			var cross2 := MeshKit.box(n, Vector3(0.22, 0.7, 0.05), Vector3(0, 2.9, -L * 0.5 + 0.07), "#2c9a4a")
			cross2.material_override = MeshKit.mat("#2cc05a", true, 0.4)
		"cafe":
			PropKit.inst(n, "shop_counter", Vector3(-1.5, 0, counter_z - 0.6), PI)
			keeper_pos = Vector3(-1.5, 0, -3.6)
			counter_z -= 0.6
			for p: Vector3 in [Vector3(-2.4, 0, 1.0), Vector3(2.2, 0, 1.0), Vector3(-2.4, 0, 3.4), Vector3(2.2, 0, 3.4), Vector3(2.2, 0, -1.6)]:
				PropKit.inst(n, "cafe_table", p, PI * 0.5)
			# the cafe's famous house rules board and old family photos
			var rules := MeshKit.label(n, "CAFE NOOR — RULES\nNo credit\nNo bargaining\nNo combing hair\nNo talking loudly\nPay at counter", Vector3(W * 0.5 - 0.06, 1.9, -1.0), 28, Color(0.95, 0.92, 0.85))
			rules.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			rules.rotation.y = -PI * 0.5
			rules.outline_size = 0
			MeshKit.box(n, Vector3(0.04, 1.3, 1.4), Vector3(W * 0.5 - 0.04, 1.9, -1.0), "#1e2a22")
			for i in 4:
				MeshKit.box(n, Vector3(0.04, 0.45, 0.35), Vector3(-W * 0.5 + 0.04, 2.1, -3.0 + i * 1.6), "#4a2a16")
				MeshKit.box(n, Vector3(0.05, 0.36, 0.26), Vector3(-W * 0.5 + 0.05, 2.1, -3.0 + i * 1.6), "#a89a80")
		"fashion":
			for p2: Vector3 in [Vector3(-2.5, 0, 1.5), Vector3(2.5, 0, 1.5), Vector3(-2.5, 0, -1.2), Vector3(2.5, 0, -1.2)]:
				PropKit.inst(n, "clothes_rack", p2, PI * 0.5)
			for x2: float in [-3.6, 3.6]:
				PropKit.inst(n, "mirror_stand", Vector3(x2, 0, -L * 0.5 + 0.4), PI)
			PropKit.inst(n, "shop_counter", Vector3(0, 0, -3.2), PI)
			counter_z = -3.2
			keeper_pos = Vector3(0, 0, -4.1)
			for x3: float in [-2.0, 0.0, 2.0]:
				var spot := SpotLight3D.new()
				spot.position = Vector3(x3, H - 0.1, 0.0)
				spot.rotation.x = -PI * 0.5
				spot.light_energy = 2.0
				spot.spot_range = 5.0
				n.add_child(spot)
	# keeper behind the counter, facing the door
	var keeper: NPC = world.spawn_npc(str(s.get("keeper", "shopkeeper")), n.global_position + keeper_pos, "story")
	keeper.mission_tag = "store"
	keeper.rotation.y = 0.0
	keeper.hold_position = true
	# buy spots along the front of the counter, one per item
	var items: Array = s.get("items", [])
	for i in items.size():
		var item_id := str(items[i])
		var item: Dictionary = Registry.items.get(item_id, {})
		var it := Interactable.new()
		n.add_child(it)
		var cx := (float(i) - (items.size() - 1) * 0.5) * 0.9 + (keeper_pos.x)
		it.position = Vector3(cx, 0.9, counter_z + 0.9)
		var price := int(item.get("price", 20))
		it.prompt = "E: %s kharido (Rs %d)" % [str(item.get("name", item_id)), price]
		it.on_use = func(p): _buy(sid, item_id, p)
	var ex := Interactable.new()
	n.add_child(ex)
	ex.position = Vector3(0, 0.9, L * 0.5 - 0.6)
	ex.prompt = "E: Bahar jao"
	ex.on_use = func(_p): leave()
	# indoor volume: no rain, shop footsteps and ambience
	var area := Area3D.new()
	area.add_to_group("interior")
	area.set_meta("ambience", "shop")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(W, H, L)
	cs.shape = bs
	cs.position = Vector3(0, H * 0.5, 0)
	area.add_child(cs)
	n.add_child(area)
	return {"entry": Vector3(0, 0.2, L * 0.5 - 1.3), "keeper": keeper}

# ------------------------------------------------------------ in and out

func enter(sid: String) -> void:
	var info: Dictionary = sets[sid]
	world.hud.fade(true, 0.35)
	await get_tree().create_timer(0.4).timeout
	var root: Node3D = info["root"]
	world.player.global_position = root.global_position + (info["entry"] as Vector3)
	world.player.rotation.y = 0.0
	world.camera_rig.snap()
	inside = sid
	world.hud.fade(false, 0.4)
	if str(Registry.shops_data["stores"][sid].get("kind", "")) == "mall":
		_mall_entrance(info)
		return
	_say(sid, "greet")
	_greet_t = 5.0

func leave() -> void:
	_paying = false
	if inside == "":
		return
	var info: Dictionary = sets[inside]
	world.hud.fade(true, 0.35)
	await get_tree().create_timer(0.4).timeout
	var face: Vector3 = info["face"]
	world.player.global_position = (info["door_pos"] as Vector3) + Vector3(0, 0.3, 0)
	world.player.rotation.y = atan2(-face.x, -face.z) + PI
	world.camera_rig.snap()
	inside = ""
	world.hud.fade(false, 0.4)

# ------------------------------------------------------------ talk and trade

func _lines(sid: String, kind: String) -> Array:
	return Registry.shops_data.get("stores", {}).get(sid, {}).get("lines", {}).get(kind, [])

func _say(sid: String, kind: String) -> void:
	var lst := _lines(sid, kind)
	var pick: Dictionary = {}
	if kind == "greet":
		for l: Dictionary in lst:
			var a := str(l.get("after", ""))
			if a == "" or GameState.is_mission_done(a):
				pick = l
	elif not lst.is_empty():
		pick = lst[randi() % lst.size()]
	if pick.is_empty():
		return
	_speak(sid, str(pick.get("t", "")))

func _speak(sid: String, text: String) -> void:
	var keeper_id := str(Registry.shops_data["stores"][sid].get("keeper", "shopkeeper"))
	world.hud.show_subtitle(keeper_id, text)
	Audio.say(keeper_id, text, "happy")
	var info: Dictionary = sets[sid]
	var k: NPC = info.get("keeper")
	if k != null and is_instance_valid(k):
		k.model.pose = "talk"
	var t := Audio.line_time(keeper_id, text, 3.0) + 0.6
	get_tree().create_timer(t).timeout.connect(func():
		world.hud.hide_subtitle()
		if k != null and is_instance_valid(k):
			k.model.pose = "stand")

func _story_line(sid: String) -> void:
	var lst := _lines(sid, "story")
	for i in lst.size():
		var l: Dictionary = lst[i]
		var flag := "storeline_%s_%d" % [sid, i]
		if GameState.has_flag(flag):
			continue
		if GameState.is_mission_done(str(l.get("after", ""))):
			GameState.set_flag(flag)
			_speak(sid, str(l.get("t", "")))
			return

func _buy(sid: String, item_id: String, p: Node) -> void:
	if _paying:
		return
	var item: Dictionary = Registry.items.get(item_id, {})
	var price := int(item.get("price", 20))
	var item_name := str(item.get("name", item_id))
	var store_name := str(Registry.shops_data.get("stores", {}).get(sid, {}).get("name", sid))
	if not Economy.can_afford(price):
		Economy.spend(price, "shop:" + item_id)
		_say(sid, "broke")
		return
	var mode := 0
	if world and world.hud and world.hud.has_method("choose"):
		_paying = true
		mode = await world.hud.choose("%s — ₹%d\nCash ya Scan?" % [item_name, price], ["💵 Cash do", "📱 PaisaPay Scan"])
		_paying = false
		if inside != sid or not is_instance_valid(p):
			return
	if mode == 1 and has_node("/root/Pay"):
		_paying = true
		var pay_node := get_node("/root/Pay")
		pay_node.call("open_qr_modal", store_name, item_name, price, func():
			_paying = false
			if not is_instance_valid(p):
				return
			if not bool(pay_node.call("pay_scan", price, store_name, "shop:" + item_id)):
				_say(sid, "broke")
				return
			_complete_buy(sid, item_id, item, p), func():
			_paying = false)
		return
	var paid: bool = bool(get_node("/root/Pay").call("pay_cash", price, store_name, "shop:" + item_id)) if has_node("/root/Pay") else Economy.spend(price, "shop:" + item_id)
	if not paid:
		_say(sid, "broke")
		return
	if not has_node("/root/Pay"):
		Audio.play("cash", null, -4.0)
	_complete_buy(sid, item_id, item, p)

func _complete_buy(sid: String, item_id: String, item: Dictionary, p: Node) -> void:
	if item.has("heal"):
		p.heal(float(item["heal"]))
		Events.toast.emit("%s  +%d health" % [str(item.get("name", item_id)), int(item["heal"])])
	if item.has("followers"):
		var best := 0
		for f in GameState.flags.keys():
			var fs := str(f)
			if fs.begins_with("followers_") and fs.substr(10).is_valid_int():
				best = maxi(best, int(fs.substr(10)))
		var nb := best + int(item["followers"])
		GameState.flags["followers_%d" % nb] = true
		world.hud.set_followers(nb)
		Events.toast.emit("%s — naya look! +%d followers" % [str(item.get("name", item_id)), int(item["followers"])])
		Music.sting("sheru_slowmo", -4.0)     # aura moment: the new look
	_say(sid, "buy")

# ------------------------------------------------------------ the mall

func _mall_front(n: Node3D, s: Dictionary) -> void:
	## Sitara Mall entrance: a 22 m glass-and-steel front with a lit name,
	## revolving-door style entrance, planters and a canopy.
	MeshKit.box(n, Vector3(22, 10, 0.4), Vector3(0, 5, -0.5), "#2a2e36")
	MeshKit.static_box(n, Vector3(22, 10, 0.4), Vector3(0, 5, -0.5))
	var glass := MeshKit.box(n, Vector3(18, 7, 0.06), Vector3(0, 3.8, -0.26), "#7fa8c0")
	var gm := MeshKit.mat("#86b0c8", true, 0.05)
	gm.emission_energy_multiplier = 0.35
	glass.material_override = gm
	for i in 10:
		MeshKit.box(n, Vector3(0.12, 7.2, 0.12), Vector3(-9 + i * 2.0, 3.8, -0.2), "#c8c8cc")
	for z2: float in [1.0, 4.0, 7.2]:
		MeshKit.box(n, Vector3(18.2, 0.12, 0.12), Vector3(0, z2, -0.2), "#c8c8cc")
	var name_l := MeshKit.label(n, "SITARA MALL", Vector3(0, 8.6, -0.25), 200, Color(1.0, 0.86, 0.45))
	name_l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	var canopy := MeshKit.box(n, Vector3(8, 0.2, 3), Vector3(0, 3.4, 1.2), "#c8c8cc")
	canopy.material_override = MeshKit.mat("#d8d8dc", false, 0.3)
	for x: float in [-3.8, 3.8]:
		MeshKit.cyl(n, 0.08, 3.4, Vector3(x, 1.7, 2.5), "#c8c8cc")
	var doors := MeshKit.box(n, Vector3(4, 2.6, 0.08), Vector3(0, 1.3, -0.15), "#ffe8c0")
	doors.material_override = MeshKit.mat("#fff0d0", true, 0.4)
	for x2: float in [-6.5, 6.5]:
		if PropKit.exists("planter"):
			PropKit.inst(n, "planter", Vector3(x2, 0, 1.2))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.9, 0.7)
	lamp.light_energy = 2.0
	lamp.omni_range = 12.0
	lamp.position = Vector3(0, 3.0, 2.0)
	n.add_child(lamp)

func _mall_interior(n: Node3D, s: Dictionary) -> Dictionary:
	## Two-level atrium: shops down both sides on both floors, an upper
	## gallery with glass railings, a bridge across the middle reached by an
	## escalator, a fountain, palms, a skylight, shoppers, its own music.
	var W := 30.0
	var L := 56.0
	var H := 10.0
	var UP := 4.6
	var brands: Array = s.get("brands", [])
	var fl := MeshKit.box(n, Vector3(W, 0.3, L), Vector3(0, -0.15, 0), "#e8e2d6")
	fl.material_override = MeshKit.mat("#ece6da", false, 0.08)
	MeshKit.static_box(n, Vector3(W, 0.3, L), Vector3(0, -0.15, 0))
	for iz in 13:
		var band := MeshKit.box(n, Vector3(W - 18, 0.01, 0.25), Vector3(0, 0.005, -L * 0.5 + 4 + iz * 4.0), "#b8a888")
		band.material_override = MeshKit.mat("#b8a888", false, 0.1)
	for w: Array in [[Vector3(W, H, 0.3), Vector3(0, H * 0.5, -L * 0.5 - 0.15)], [Vector3(0.3, H, L), Vector3(-W * 0.5 - 0.15, H * 0.5, 0)],
			[Vector3(0.3, H, L), Vector3(W * 0.5 + 0.15, H * 0.5, 0)], [Vector3(W, H, 0.3), Vector3(0, H * 0.5, L * 0.5 + 0.15)]]:
		MeshKit.box(n, w[0], w[1], "#d8d0c2")
		MeshKit.static_box(n, w[0], w[1])
	# ceiling with a long glowing skylight
	MeshKit.box(n, Vector3(W, 0.3, L), Vector3(0, H + 0.15, 0), "#f4f0e8")
	var sky := MeshKit.box(n, Vector3(10, 0.05, L - 8), Vector3(0, H - 0.03, 0), "#ffffff")
	sky.material_override = MeshKit.mat("#f8fbff", true, 0.5)
	# upper galleries along both sides + the bridge across the middle
	for sx: float in [-1.0, 1.0]:
		var gx := sx * (W * 0.5 - 4.5)
		var slab := MeshKit.box(n, Vector3(9, 0.35, L), Vector3(gx, UP - 0.175, 0), "#e8e2d6")
		slab.material_override = MeshKit.mat("#ece6da", false, 0.12)
		MeshKit.static_box(n, Vector3(9, 0.35, L), Vector3(gx, UP - 0.175, 0))
		var rail_x := sx * (W * 0.5 - 9.0)
		for seg: Array in [[-L * 0.5, -7.6], [-4.4, L * 0.5]]:
			var zl: float = seg[1] - seg[0]
			var zc: float = (seg[0] + seg[1]) * 0.5
			var gl := MeshKit.box(n, Vector3(0.04, 1.05, zl), Vector3(rail_x, UP + 0.53, zc), "#c8dce0")
			var glm := MeshKit.mat("#c8dce0", false, 0.05)
			glm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glm.albedo_color.a = 0.3
			gl.material_override = glm
			MeshKit.box(n, Vector3(0.08, 0.06, zl), Vector3(rail_x, UP + 1.08, zc), "#c8c8cc")
			MeshKit.static_box(n, Vector3(0.1, 1.1, zl), Vector3(rail_x, UP + 0.55, zc))
	var bridge := MeshKit.box(n, Vector3(12, 0.35, 3.2), Vector3(0, UP - 0.175, -6.0), "#e8e2d6")
	bridge.material_override = MeshKit.mat("#ece6da", false, 0.12)
	MeshKit.static_box(n, Vector3(12, 0.35, 3.2), Vector3(0, UP - 0.175, -6.0))
	for bz: float in [-7.6, -4.4]:
		MeshKit.box(n, Vector3(12, 0.06, 0.08), Vector3(0, UP + 1.08, bz), "#c8c8cc")
		if bz < -5.0:
			MeshKit.static_box(n, Vector3(12, 1.1, 0.1), Vector3(0, UP + 0.55, bz))
	# escalator up to the bridge (and a ramp collider under it)
	if PropKit.exists("escalator"):
		PropKit.inst(n, "escalator", Vector3(0, 0, 3.6))
	var ramp := MeshKit.static_box(n, Vector3(1.2, 0.2, 9.2), Vector3(0, UP * 0.5 - 0.05, -0.4))
	ramp.rotation.x = atan2(UP, 8.0)
	for sx2: float in [-1.0, 1.0]:
		MeshKit.static_box(n, Vector3(0.1, 1.2, 9.2), Vector3(sx2 * 0.7, UP * 0.5 + 0.6, -0.4)).rotation.x = atan2(UP, 8.0)
	# shops: both sides, both floors, every 8 m
	var bi := 0
	for lvl: float in [0.0, UP]:
		for sx3: float in [-1.0, 1.0]:
			for k in 6:
				var z3 := -L * 0.5 + 6.0 + k * 8.8
				if lvl > 0.0 and z3 > -9.0 and z3 < -3.0:
					continue
				var x3 := sx3 * (W * 0.5 - 4.0)
				if PropKit.exists("mall_store"):
					PropKit.inst(n, "mall_store", Vector3(x3, lvl, z3), sx3 * PI * 0.5)
				var brand := str(brands[bi % maxi(1, brands.size())]) if not brands.is_empty() else "STORE"
				bi += 1
				var lb := MeshKit.label(n, brand.to_upper(), Vector3(x3 - sx3 * 0.26, lvl + 3.75, z3), 46, Color(0.12, 0.1, 0.08))
				lb.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				lb.rotation.y = -sx3 * PI * 0.5
				lb.outline_size = 0
	# fountain, palms, benches
	if PropKit.exists("fountain"):
		PropKit.inst(n, "fountain", Vector3(0, 0, 14))
		MeshKit.static_box(n, Vector3(4.4, 0.6, 4.4), Vector3(0, 0.3, 14))
	for p4: Vector3 in [Vector3(-4, 0, 20), Vector3(4, 0, 20), Vector3(-4, 0, -14), Vector3(4, 0, -14), Vector3(-4, 0, 8), Vector3(4, 0, 8)]:
		if PropKit.exists("planter"):
			PropKit.inst(n, "planter", p4)
			MeshKit.static_box(n, Vector3(1.2, 0.6, 1.2), p4 + Vector3(0, 0.3, 0))
	for p5: Vector3 in [Vector3(-4, 0, 23.5), Vector3(4, 0, 23.5), Vector3(-4, 0, -18), Vector3(4, 0, -18)]:
		if PropKit.exists("stone_bench"):
			PropKit.inst(n, "stone_bench", p5, PI * 0.5)
	for i in 4:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.95, 0.86)
		lamp.light_energy = 2.4
		lamp.omni_range = 22.0
		lamp.position = Vector3(0, H - 1.5, -L * 0.5 + 7 + i * 14.0)
		n.add_child(lamp)
	# shoppers: some window-shop, some chat, some walk loops round the floor
	var rng := RandomNumberGenerator.new()
	rng.seed = 47
	for i2 in 8:
		var sx4 := -1.0 if i2 % 2 == 0 else 1.0
		var pz := -L * 0.5 + 8.0 + i2 * 5.5
		var shopper: NPC = world.spawn_npc("town_%d" % (i2 % 16), n.global_position + Vector3(sx4 * (W * 0.5 - 6.2), 0.05, pz), "story")
		shopper.mission_tag = "mall"
		shopper.rotation.y = -sx4 * PI * 0.5
		if i2 % 3 == 0:
			shopper.model.hold("phone")
			shopper.model.pose = "phone_video"
	var loop_pts: Array[Vector3] = [Vector3(-6, 0, 24), Vector3(-6, 0, -22), Vector3(6, 0, -22), Vector3(6, 0, 24)]
	for j in 5:
		var wp := Node3D.new()
		n.add_child(wp)
		wp.position = loop_pts[0]
		var tw := wp.create_tween().set_loops()
		var start := j % 4
		for q in 4:
			var a: Vector3 = loop_pts[(start + q) % 4]
			var b: Vector3 = loop_pts[(start + q + 1) % 4]
			tw.tween_property(wp, "position", b, a.distance_to(b) / 1.25).from(a)
		var walker: NPC = world.spawn_npc("town_%d" % ((j * 5 + 3) % 16), n.global_position + loop_pts[start] + Vector3(0, 0.05, 0), "story")
		walker.mission_tag = "mall"
		walker.set_follow(wp)
		walker.speed_run = 2.0
	# security guard at the doors
	var guard: NPC = world.spawn_npc(Registry.random_officer(), n.global_position + Vector3(2.6, 0.05, L * 0.5 - 2.5), "story")
	guard.mission_tag = "mall"
	Music.add_place(n, "mall")
	var p2 := Node3D.new()
	n.add_child(p2)
	p2.position = Vector3(0, 2, -18)
	Music.add_place(p2, "mall")
	var ex := Interactable.new()
	n.add_child(ex)
	ex.position = Vector3(0, 0.9, L * 0.5 - 1.0)
	ex.prompt = "E: Mall se bahar jao"
	ex.on_use = func(_p): leave()
	var area := Area3D.new()
	area.add_to_group("interior")
	area.set_meta("ambience", "hall")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(W, H, L)
	cs.shape = bs
	cs.position = Vector3(0, H * 0.5, 0)
	area.add_child(cs)
	n.add_child(area)
	var door := MeshKit.box(n, Vector3(4, 2.6, 0.08), Vector3(0, 1.3, L * 0.5 - 0.05), "#ffe8c0")
	door.material_override = MeshKit.mat("#fff0d0", true, 0.4)
	return {"entry": Vector3(0, 0.2, L * 0.5 - 2.5)}

func _mall_entrance(info: Dictionary) -> void:
	## A big Sheru moment: the aura sting plays, shoppers nearby turn, and a
	## couple pull out phones.
	Music.sting("sheru_entrance", -3.0)
	var n_film := 0
	for o in get_tree().get_nodes_in_group("npc"):
		var npc := o as NPC
		if npc.mission_tag == "mall" and npc.global_position.distance_to(world.player.global_position) < 22.0 and npc.state != "follow":
			npc.face_target = world.player
			if n_film < 2 and npc.model.held_id == "":
				npc.model.hold("phone")
				npc.model.pose = "phone_video"
				n_film += 1
	Audio.play("camera_click", world.player.global_position + Vector3(2, 1, -3), -4.0)
