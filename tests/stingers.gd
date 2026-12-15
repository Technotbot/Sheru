extends Node
## Story v3 QA: plays every episode stinger (M01..M16) where the episode ends,
## then the "Agle episode mein..." card, plus the recap card, a tape pickup and
## the theory board. Headless prints STINGERS ok/FAIL (checks the stinger
## finished, its actors were cleared, its clue flag was set, the next episode's
## GPS was set). With SHOTS_DIR + a display it also saves screenshots (and
## CINE_QA_DIR saves every cutscene shot).
var world: GameWorld
var errs: Array[String] = []
var shots := OS.get_environment("SHOTS_DIR")
const END_AT := {"M01": "MARINE_DRIVE_BREAKUP", "M02": "DADAR_STATION", "M03": "DADAR_TEA_STALL",
	"M04": "MAHIM_DHABA", "M05": "DHARAVI_SAFE", "M06": "CHINTU_SHOP", "M07": "STRANDED_NPC", "M08": "DHARAVI_SHARED_ROOM",
	"M09": "COURIER_DROP", "M10": "MATUNGA_RACE_END", "M11": "RACE_END_DHARAVI", "M12": "DADAR_TEA_STALL",
	"M13": "HOSPITAL_NORTH", "M14": "RING_LOWER_PAREL", "M15": "MAHIM_GARAGE", "M16": "DHARAVI_FINAL"}
const HOUR := {"M01": 20.5, "M02": 23.0, "M03": 23.5, "M04": 16.0, "M05": 21.0, "M06": 21.5, "M07": 15.0, "M08": 22.0,
	"M09": 10.0, "M10": 16.5, "M11": 22.0, "M12": 21.0, "M13": 19.5, "M14": 23.0, "M15": 20.0, "M16": 21.5}
const CLUE := {"M01": "clue_meera_car", "M02": "clue_black_car", "M03": "clue_two_cups", "M04": "clue_sandu_call",
	"M05": "clue_dog_don", "M06": "clue_photos", "M07": "clue_ammi_call", "M08": "clue_S_photo",
	"M09": "clue_meera_money", "M10": "clue_raja_debt", "M11": "clue_black_paw", "M12": "clue_asha_abba",
	"M13": "clue_panther_car", "M14": "clue_panther_photo", "M15": "clue_sandu_taken", "M16": "clue_47_zinda"}

func _ready() -> void:
	GameState.new_game()
	GameState.completed_missions = ["P0", "M01", "M02", "M03", "M04", "M05", "M06", "M07", "M08", "M09", "M10", "M11", "M12", "M13", "M14", "M15", "M16"]
	world = GameWorld.new()
	add_child(world)
	world.start(false)
	world.population.enabled = false
	world.gang_turf.enabled = false
	world.runner.autoplay = OS.get_environment("SHOTS_DIR") == ""
	_run.call_deferred()

func _shot(name: String, wait: float = 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shots)
	img.resize(960, 540)
	img.save_png("%s/%s.png" % [shots, name])

func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	var only := OS.get_environment("ONLY")
	for id: String in END_AT.keys():
		if only != "" and not id in only.split(","):
			continue
		var m: Dictionary = Registry.mission(id)
		Clock.time_of_day = HOUR[id]
		world.player.teleport(Registry.anchor_pos(END_AT[id]) + Vector3(1.5, 0, 1.5))
		await get_tree().create_timer(0.6).timeout
		var before := world.actors.size()
		world.hud.minimap.clear_waypoint()
		world.runner.stinger_on = true
		if shots != "":
			_shot(id + "_teaser", 18.0 if id != "M07" else 12.0)
		await world.runner._play_stinger(m)
		if not GameState.has_flag(CLUE[id]):
			errs.append(id + ": clue flag not set")
		if world.actors.size() > before:
			errs.append(id + ": stinger actors left on set: " + str(world.actors.keys()))
		if world.runner.stinger_on:
			errs.append(id + ": stinger_on stuck")
		var nx := Missions.next_after(id)
		if nx != "" and world.player.global_position.distance_to(Registry.anchor_pos(str(Registry.mission(nx).get("start_anchor", "")))) > 40.0 and not world.markers.has("waypoint"):
			errs.append(id + ": next episode GPS not set")
		if world.cutscenes.playing:
			errs.append(id + ": cutscene still playing")
		print("[stinger] ", id, " done")
	# recap card
	if only == "":
		world.hud.recap(Registry.format_text(str(Registry.mission("M03").get("recap", ""))))
		await _shot("recap_card", 1.2)
		await get_tree().create_timer(4.5).timeout
		# tapes: unlock and walk onto tape 1
		GameState.set_flag("abba_tapes")
		await get_tree().create_timer(0.3).timeout
		if world.tapes._spots.size() != 11:
			errs.append("tapes placed: %d (want 11)" % world.tapes._spots.size())
		var tp: Node3D = world.tapes._spots.get(1)
		if tp:
			world.player.teleport(tp.global_position + Vector3(4, 0, 0))
			await get_tree().create_timer(0.6).timeout
			await _shot("tape_on_footpath", 0.2)
			world.player.teleport(tp.global_position)
			await get_tree().create_timer(1.5).timeout
			await _shot("tape_playing", 0.5)
			while world.tapes.playing:
				await get_tree().process_frame
			if not GameState.has_flag("tape_1"):
				errs.append("tape 1 not collected")
		# theory board
		var sb := StoryBoard.new()
		sb.theme = UIKit.theme()
		world.hud.add_child(sb)
		sb.open(world)
		await _shot("theory_board", 0.6)
		sb._show_tapes()
		await _shot("tapes_list", 0.4)
		sb.queue_free()
	if errs.is_empty():
		print("STINGERS ok")
		get_tree().quit(0)
	else:
		for e in errs:
			printerr("  ", e)
		print("STINGERS FAIL")
		get_tree().quit(1)
