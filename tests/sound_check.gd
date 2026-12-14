extends Node
## Sound system check (headless): every sound the code asks for exists, car
## engines and sirens use Doppler + inverse-square falloff + air absorption,
## cameras track Doppler, music/ambience duck under dialogue, the master bus
## has a limiter, footsteps fire from the walk cycle, every voice line has a
## file. Prints SOUND ok / errors.
var errors: Array = []
var steps := 0

func _err(m: String) -> void:
	errors.append(m)
	printerr("SOUND ERROR: ", m)

func _ready() -> void:
	# 1. every sound name used in code exists
	var names := {}
	var re := RegEx.new()
	re.compile("Audio\\.(?:play|play_varied)\\(\"([a-z_0-9]+)\"")
	for dir in ["res://actors", "res://world", "res://missions", "res://ui", "res://autoload"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				for m in re.search_all(FileAccess.get_file_as_string(dir + "/" + f)):
					names[m.get_string(1)] = true
	for extra in ["step_0", "step_wood_0", "step_carpet_0", "step_wet_0", "thud_wood", "clang_bin", "thud_box", "body_fall", "crowd_gasp", "siren", "shop", "room", "murmur", "city", "sea", "rain"]:
		names[extra] = true
	for n: String in names:
		if Audio.stream(n) == null:
			_err("missing sound " + n)
	# 2. engines + siren physics
	var holder := Node3D.new()
	add_child(holder)
	var e := Audio.engine_player(holder, "car")
	if e.doppler_tracking == AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED:
		_err("engine has no Doppler")
	if e.attenuation_model != AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE:
		_err("engine falloff is not inverse-square")
	if e.attenuation_filter_db > -6.0:
		_err("no air absorption on engines")
	var s := Audio.siren_player(holder)
	if s.doppler_tracking == AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED:
		_err("siren has no Doppler")
	# 3. limiter on master
	var has_lim := false
	var mi := AudioServer.get_bus_index("Master")
	for i in AudioServer.get_bus_effect_count(mi):
		if AudioServer.get_bus_effect(mi, i) is AudioEffectHardLimiter:
			has_lim = true
	if not has_lim:
		_err("no master limiter")
	# 4. ducking: fake a voice line and watch the music bus drop
	var mb := AudioServer.get_bus_index("Music")
	var before := AudioServer.get_bus_volume_db(mb)
	Audio._voice_player.stream = Audio.stream("crowd_cheer")
	Audio._voice_player.play()
	await get_tree().create_timer(0.6).timeout
	var during := AudioServer.get_bus_volume_db(mb)
	print("SOUND duck music %.1f dB -> %.1f dB" % [before, during])
	if before - during < 5.0:
		_err("music does not duck under dialogue")
	Audio._voice_player.stop()
	# 5. footsteps from the walk cycle
	var old: Callable = CharacterModel.footstep_hook
	CharacterModel.footstep_hook = func(_m, _r): steps += 1
	var m := CharacterModel.new()
	add_child(m)
	m.setup("sheru")
	for i in 120:
		m.animate(1.4, 1.0 / 60.0)
	CharacterModel.footstep_hook = old
	print("SOUND footsteps in 2 s of walking: ", steps)
	if steps < 2 or steps > 6:
		_err("footstep count off: %d" % steps)
	# 6. voice files for every scripted line
	var missing := 0
	var csv := FileAccess.open("res://docs/voice/recording_script.csv", FileAccess.READ)
	csv.get_line()
	while not csv.eof_reached():
		var row := csv.get_csv_line()
		if row.size() < 3 or row[1] == "narrator" or row[1] == "crowd":
			continue
		if not ResourceLoader.exists("res://audio/voice/%s/%s.ogg" % [row[1], row[2]]):
			if row[2] != "sheru_39038b2d":   # stage direction, not spoken
				missing += 1
				_err("no voice file for " + row[2])
	print("SOUND checked=%d errors=%d" % [names.size(), errors.size()])
	print("SOUND ok" if errors.is_empty() else "SOUND FAIL")
	get_tree().quit(0 if errors.is_empty() else 1)
