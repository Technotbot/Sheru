extends Node
## Music and car radio. Everything here is original (art_src/music_gen.py).
##
## Layers, highest wins: a sting (Sheru's entrance, slow-mo, boss win) ducks
## everything for a few seconds; score (chase, fight, a cutscene cue) plays on
## the Music bus; the car radio plays on the Radio bus while you drive; place
## music (shops, chai stalls) is positional, so it comes from the shop itself.
##
## Radio works like real radio: every station runs on one shared clock, so when
## you tune away and come back the song has moved on.

const RADIO_CLASSES_OFF := ["bike", "scooter", "cycle"]

var stations: Array = []
var station := 0
var radio_on := false
var _score_a: AudioStreamPlayer
var _score_b: AudioStreamPlayer
var _score_name := ""
var _radio: AudioStreamPlayer
var _sting: AudioStreamPlayer
var _duck := 0.0               # dB pulled off score + radio during a sting
var _clock0 := 0.0
var _seg_end := 0.0
var _place_players: Array = []   # untyped: freed entries must be removable
var _cache := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var f := FileAccess.open("res://data/radio.json", FileAccess.READ)
	if f:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			stations = d.get("stations", [])
	_score_a = _player("Music")
	_score_b = _player("Music")
	_radio = _player("Radio")
	_sting = _player("Music")
	_clock0 = float(Time.get_unix_time_from_system()) - 4747.0
	station = int(Settings.get_value("radio_station", 0)) if Settings.values.has("radio_station") else 0
	_make_tiny_radio_bus()
	Events.player_entered_vehicle.connect(func(v: Node) -> void:
		if vehicle_has_radio(v):
			radio_start())
	Events.player_exited_vehicle.connect(func(_v: Node) -> void:
		if radio_on:
			radio_stop())
	Events.wanted_changed.connect(_on_wanted)

## Chai-stall transistor: a narrow, slightly crunchy band like a tiny speaker.
func _make_tiny_radio_bus() -> void:
	if AudioServer.get_bus_index("TinyRadio") != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, "TinyRadio")
	AudioServer.set_bus_send(i, "Music")
	var bp := AudioEffectBandPassFilter.new()
	bp.cutoff_hz = 1600.0
	bp.resonance = 0.6
	AudioServer.add_bus_effect(i, bp)
	var dist := AudioEffectDistortion.new()
	dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
	dist.drive = 0.25
	dist.post_gain = -4.0
	AudioServer.add_bus_effect(i, dist)

## Police on your tail on foot: tension score. In a car the radio keeps playing.
func _on_wanted(stars: int) -> void:
	if stars >= 3 and not radio_on and _score_name == "":
		play_score("chase", 2.0, -8.0)
	elif stars == 0 and _score_name == "chase" and not get_meta("mission_chase", false):
		stop_score(3.0)

func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p

func track(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var s: AudioStream = null
	for dir: String in ["music", "radio", "radio/dj"]:
		var p := "res://audio/%s/%s.ogg" % [dir, name]
		if ResourceLoader.exists(p):
			s = load(p)
			break
	_cache[name] = s
	return s

# ------------------------------------------------------------------ score

## Crossfade to a score cue ("chase", "fight", "auction_hall", "sheru_theme").
func play_score(name: String, fade := 1.5, vol_db := -4.0) -> void:
	if name == _score_name:
		return
	var s := track(name)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	var old := _score_a
	_score_a = _score_b
	_score_b = old
	_score_a.stream = s
	_score_a.volume_db = -40.0
	_score_a.play()
	_score_name = name
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_score_a, "volume_db", vol_db, fade)
	tw.tween_property(_score_b, "volume_db", -60.0, fade)
	tw.chain().tween_callback(_score_b.stop)

func stop_score(fade := 2.0) -> void:
	if _score_name == "":
		return
	_score_name = ""
	var p := _score_a
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(p.stop)

func score_playing() -> String:
	return _score_name

## One-shot cue over everything (entrance, slow-mo, boss win, mission passed).
func sting(name: String, vol_db := -2.0) -> void:
	var s := track(name)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = false
	_sting.stream = s
	_sting.volume_db = vol_db
	_sting.play()
	_duck = 14.0

# ------------------------------------------------------------------ radio

func vehicle_has_radio(v: Node) -> bool:
	return v != null and v.has_method("is_two_wheeler") and not v.is_two_wheeler()

func radio_start() -> void:
	if stations.is_empty():
		return
	radio_on = true
	_tune(false)

func radio_stop() -> void:
	radio_on = false
	var tw := create_tween()
	tw.tween_property(_radio, "volume_db", -60.0, 0.4)
	tw.tween_callback(_radio.stop)

func next_station(dir := 1) -> void:
	if stations.is_empty():
		return
	# the last slot is "radio off", like a real car
	var n := stations.size() + 1
	var cur := station if radio_on else stations.size()
	cur = (cur + dir + n) % n
	if cur == stations.size():
		radio_stop()
		Events.toast.emit("📻 Radio band")
		return
	station = cur
	Settings.values["radio_station"] = station
	radio_on = true
	_tune(true)

func station_name() -> String:
	if not radio_on or stations.is_empty():
		return ""
	var st: Dictionary = stations[station]
	return "%s %s" % [st.get("name", ""), st.get("freq", "")]

## Where this station's shared clock is: [segment name, offset seconds, seconds left].
func _now_playing(st: Dictionary) -> Array:
	var segs: Array = []
	for s: String in st.get("songs", []):
		segs.append(s)
		for c: String in st.get("clips", []):
			if c.begins_with("after_" + s + ":"):
				segs.append(c.split(":")[1])
	var lens: Array = []
	var total := 0.0
	for s: String in segs:
		var a := track(s)
		var ln := a.get_length() if a else 0.0
		lens.append(ln)
		total += ln
	if total <= 0.0:
		return ["", 0.0, 0.0]
	var t := fmod(float(Time.get_unix_time_from_system()) - _clock0 + float(station) * 137.0, total)
	for i in segs.size():
		if t < float(lens[i]):
			return [segs[i], t, float(lens[i]) - t]
		t -= float(lens[i])
	return [segs[0], 0.0, float(lens[0])]

func _tune(announce: bool) -> void:
	var st: Dictionary = stations[station]
	var np := _now_playing(st)
	var s := track(str(np[0]))
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = false
	_radio.stream = s
	_radio.volume_db = -6.0
	_radio.play(float(np[1]))
	_seg_end = Time.get_ticks_msec() / 1000.0 + float(np[2])
	if announce:
		Audio.play("ui_click", null, -10.0)
		Events.toast.emit("📻 %s  ·  %s" % [station_name(), str(st.get("genre", ""))])

func _process(delta: float) -> void:
	_duck = maxf(0.0, _duck - delta * (14.0 / 6.0)) if not _sting.playing else _duck
	var duck_db := -_duck
	_radio.volume_db = lerpf(_radio.volume_db, -6.0 + duck_db, minf(1.0, delta * 4.0)) if radio_on else _radio.volume_db
	if radio_on and Time.get_ticks_msec() / 1000.0 > _seg_end:
		_tune(false)
	_update_places()

# ------------------------------------------------------------------ place music

## Shops, chai stalls and malls play their own music from where they stand.
## Only the ones near the player run, so phones don't pay for the whole city.
func add_place(node: Node3D, kind: String) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Music"
	p.unit_size = 3.0
	p.max_distance = 22.0
	p.volume_db = -10.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	p.set_meta("kind", kind)
	node.add_child(p)
	_place_players.append(p)

var _place_t := 0.0

func _update_places() -> void:
	_place_t -= get_process_delta_time()
	if _place_t > 0.0:
		return
	_place_t = 0.5
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	# places belong to the world: after "Save karke Menu" reloads the scene
	# they are freed, so drop them before touching them as players
	_place_players = _place_players.filter(func(o): return is_instance_valid(o) and (o as Node).is_inside_tree())
	for o in _place_players:
		var p := o as AudioStreamPlayer3D
		var near := p.global_position.distance_to(at) < 30.0
		if near and not p.playing:
			var kind := str(p.get_meta("kind"))
			var nm := ""
			match kind:
				"shop":
					nm = ["shop_sitar", "shop_lofi"][absi(int(p.global_position.x * 7.0)) % 2]
				"mall":
					nm = "mall_pop"
				"chai":
					# a tinny transistor playing one of the stations
					nm = str((stations[absi(int(p.global_position.z)) % stations.size()] as Dictionary)["songs"][0]) if not stations.is_empty() else ""
					p.bus = "TinyRadio" if AudioServer.get_bus_index("TinyRadio") != -1 else "Music"
			var s := track(nm)
			if s:
				if s is AudioStreamOggVorbis:
					(s as AudioStreamOggVorbis).loop = true
				p.stream = s
				p.play(randf() * maxf(0.0, s.get_length() - 5.0))
		elif not near and p.playing:
			p.stop()
