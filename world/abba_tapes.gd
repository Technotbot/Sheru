class_name AbbaTapes
extends Node
## Story v3: Abba's cassettes. Abba recorded 12 tapes in taxi 47; 11 are hidden
## on footpaths across the city (tape 12 belongs to M28). They appear once
## Gajju hands Sheru the old meter card in M02 (flag "abba_tapes"). Walking
## or driving over one plays its 30-second memory in Abba's voice; found tapes
## can be replayed from the pause menu. Data: data/tapes.json.

const PICK_RADIUS := 2.2

var world: Node
var data: Dictionary = {}
var _spots: Dictionary = {}     # tape id -> Node3D pickup
var playing := false

func setup(w: Node) -> void:
	world = w
	data = Registry._read_json("res://data/tapes.json")
	Events.flag_set.connect(func(f: String):
		if f == str(data.get("unlock_flag", "abba_tapes")):
			_spawn_all()
			if not world.runner.running:
				world.hud.toast("Abba ki tapes shehar mein chhupi hain. Map pe 'T' dekho."))
	_spawn_all()

func tapes() -> Array:
	return data.get("tapes", [])

func found_count() -> int:
	var n := 0
	for t: Dictionary in tapes():
		if GameState.has_flag("tape_%d" % int(t["id"])):
			n += 1
	return n

func total() -> int:
	return int(data.get("total", 12))

func _spawn_all() -> void:
	if not GameState.has_flag(str(data.get("unlock_flag", "abba_tapes"))):
		return
	for t: Dictionary in tapes():
		var id := int(t["id"])
		if t.get("placed", true) == false or GameState.has_flag("tape_%d" % id) or _spots.has(id):
			continue
		var pos := _place(t)
		var n := _make_pickup()
		world.add_child(n)
		n.global_position = pos
		_spots[id] = n
		world.set_marker("tape_%d" % id, pos, "tape")

func _place(t: Dictionary) -> Vector3:
	var p := Registry.anchor_pos(str(t.get("anchor", "")))
	var off: Array = t.get("offset", [0, 0])
	p += Vector3(float(off[0]), 0, float(off[1]))
	# on the footpath beside the nearest road, so it is never inside a building
	var rs: Array = world.road_spot(p, float(t.get("along", 40.0)))
	var dir: Vector3 = rs[1]
	var left := -dir.cross(Vector3.UP).normalized()
	var q: Vector3 = rs[0] + left * 3.4
	q.y = 0.12
	return q

func _make_pickup() -> Node3D:
	var root := Node3D.new()
	root.name = "AbbaTape"
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.34, 0.06, 0.22)   # a cassette, scaled up so it reads on a phone
	body.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#2a2622")
	mat.roughness = 0.5
	body.material_override = mat
	root.add_child(body)
	var lab := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.26, 0.004, 0.11)
	lab.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color("#e9d9a6")
	lmat.emission_enabled = true
	lmat.emission = Color("#e0b050")
	lmat.emission_energy_multiplier = 0.6
	lab.material_override = lmat
	lab.position = Vector3(0, 0.032, -0.02)
	root.add_child(lab)
	root.set_meta("t", randf() * TAU)
	return root

func _process(delta: float) -> void:
	if world == null or _spots.is_empty() or playing:
		return
	var pp: Vector3 = world.player.global_position
	for id: int in _spots.keys():
		var n: Node3D = _spots[id]
		if not is_instance_valid(n):
			_spots.erase(id)
			continue
		var t := float(n.get_meta("t")) + delta
		n.set_meta("t", t)
		n.rotation.y = t * 1.2
		n.position.y = 0.35 + sin(t * 2.0) * 0.08
		if n.global_position.distance_to(pp) < PICK_RADIUS + (2.0 if world.player.vehicle else 0.0):
			if world.runner.running or world.cutscenes.playing:
				continue
			_collect(id)
			return

func _collect(id: int) -> void:
	var n: Node3D = _spots.get(id)
	if is_instance_valid(n):
		n.queue_free()
	_spots.erase(id)
	world.clear_marker("tape_%d" % id)
	GameState.set_flag("tape_%d" % id)
	Audio.play("coin", null, -4.0, 0.7)
	play(id)

func tape(id: int) -> Dictionary:
	for t: Dictionary in tapes():
		if int(t["id"]) == id:
			return t
	return {}

func play(id: int) -> void:
	var t := tape(id)
	if t.is_empty() or playing:
		return
	playing = true
	var hud = world.hud
	hud.toast("▶ ABBA KI TAPE %d/%d · %s" % [id, total(), Registry.format_text(str(t.get("title", "")))])
	Audio.play("ui_click", null, -2.0, 0.6)   # the play key going down
	await get_tree().create_timer(0.6).timeout
	for line: Dictionary in t.get("lines", []):
		if not is_instance_valid(world):
			return
		var spk := str(line.get("speaker", "abba_tape"))
		var txt := Registry.format_text(str(line.get("text", "")))
		hud.show_subtitle(spk, txt, "", Registry.format_text(str(line.get("text_en", ""))), str(line.get("name", "Abba (tape)")))
		Audio.say(spk, str(line.get("text", "")), CutscenePlayer.guess_mood(txt), txt)
		var dur := Audio.line_time(spk, str(line.get("text", "")), clampf(1.0 + txt.length() * 0.06, 2.0, 7.0))
		var t0 := Time.get_ticks_msec()
		hud.take_line_skip()
		while Time.get_ticks_msec() - t0 < int(dur * 1000.0):
			await get_tree().process_frame
			if hud.take_line_skip() and Time.get_ticks_msec() - t0 > 500:
				break
		Audio.stop_voice()
		await get_tree().create_timer(0.35).timeout
	hud.hide_subtitle()
	Audio.play("ui_back", null, -2.0, 0.6)    # stop key
	hud.toast("Abba ki tapes: %d/%d mili" % [found_count(), total()])
	playing = false
