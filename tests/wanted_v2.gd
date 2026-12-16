extends Node
## Headless QA test for T12 Wanted system v2 ("heat", incidents, witnesses, search):
## 1. Two slaps on one civilian, no police around -> 0 stars.
## 2. Knocking someone out in front of a civilian crowd -> 1 star after witness finishes call; scaring/KO'ing caller stops it.
## 3. Hitting a cop -> 2 stars at once.
## 4. Losing police -> break LOS, leave search circle, stars clear after search timer.
## Run: godot --headless --path . res://tests/wanted_v2.tscn

var world: GameWorld

func _fail(msg: String) -> void:
	printerr("WANTED_V2 FAIL: ", msg)
	get_tree().quit(1)

func _ready() -> void:
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	world.population.enabled = false
	Missions.active_id = ""
	world.runner.set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	# a new game opens on the prologue cutscene; crimes never count during one
	var guard := 0
	while world.cutscenes.playing and guard < 600:
		world.cutscenes.request_skip()
		await get_tree().process_frame
		guard += 1
	Missions.active_id = ""

	var pl := world.player
	Wanted.clear()
	Wanted.enabled = true
	var p0 := pl.global_position

	# Case 1: Two slaps on one person, no police around -> 0 stars
	var vic1: NPC = world.spawn_npc("town_1", p0 + Vector3(0, 0, -2.0), "ped")
	vic1.health = 80.0
	vic1.max_health = 80.0
	vic1.take_hit(8.0, p0, false, pl)
	vic1.take_hit(8.0, p0, false, pl)
	await get_tree().process_frame
	if Wanted.stars != 0:
		_fail("Case 1 failed: expected 0 stars after 2 slaps, got %d (heat=%.1f)" % [Wanted.stars, Wanted.heat])
		return

	# Case 2a: KO in front of a facing witness, then interrupt/scare caller -> 0 stars
	Wanted.clear()
	var wit: NPC = world.spawn_npc("town_2", p0 + Vector3(0, 0, -14.0), "ped")
	wit.rotation.y = PI   # facing +Z toward player at p0
	var vic2: NPC = world.spawn_npc("town_3", p0 + Vector3(0, 0, -2.0), "ped")
	vic2.health = 10.0
	vic2.take_hit(25.0, p0, true, pl)
	await get_tree().process_frame
	if wit.activity != "police_call" or not Wanted.is_witness_calling():
		_fail("Case 2a failed: expected witness in police_call, act=%s calling=%s" % [wit.activity, Wanted.is_witness_calling()])
		return
	wit.flee_from(pl)   # scare the caller before call finishes
	await get_tree().create_timer(0.2).timeout
	if Wanted.stars != 0 or Wanted.is_witness_calling():
		_fail("Case 2a failed: scaring caller should cancel report cleanly")
		return

	# Case 2b: KO in front of a facing witness and let the call finish -> 1 star
	Wanted.clear()
	var wit2: NPC = world.spawn_npc("town_4", p0 + Vector3(0, 0, -12.0), "ped")
	wit2.rotation.y = PI
	var vic3: NPC = world.spawn_npc("town_5", p0 + Vector3(0, 0, -2.0), "ped")
	vic3.health = 10.0
	vic3.take_hit(25.0, p0, true, pl)
	var elapsed := 0.0
	while Wanted.stars == 0 and elapsed < 7.5:
		await get_tree().create_timer(0.25).timeout
		elapsed += 0.25
	if Wanted.stars != 1:
		_fail("Case 2b failed: expected 1 star after completed witness call, got %d" % Wanted.stars)
		return

	# Case 3: Hitting a cop -> 2 stars at once
	Wanted.clear()
	var cop: NPC = world.spawn_npc("officer_0", p0 + Vector3(0, 0, -2.2), "police")
	cop.take_hit(12.0, p0, false, pl)
	await get_tree().process_frame
	if Wanted.stars < 2:
		_fail("Case 3 failed: expected >= 2 stars immediately on hitting cop, got %d" % Wanted.stars)
		return

	# Case 4: Losing police: break LOS & move outside search circle, wait out search timer -> 0 stars
	cop.queue_free()
	var escape_pos := Wanted.last_seen_pos + Vector3(Wanted.search_radius() + 35.0, 0, 0)
	pl.global_position = escape_pos
	await get_tree().process_frame
	await get_tree().process_frame
	if not Wanted.searching:
		_fail("Case 4 failed: expected Wanted.searching=true after breaking sight")
		return
	var max_wait := Wanted.search_time() + 1.5
	var w := 0.0
	while Wanted.stars > 0 and w < max_wait:
		await get_tree().create_timer(0.3).timeout
		w += 0.3
	if Wanted.stars != 0:
		_fail("Case 4 failed: stars did not clear after search timer (stars=%d unseen=%.1f)" % [Wanted.stars, Wanted.unseen_time])
		return

	print("WANTED_V2 ok")
	get_tree().quit(0)
