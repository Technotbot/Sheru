extends Node
## Game audio: one-shot effects, looping ambience layers, vehicle engines and
## character voices. Every sound is original and synthesized by
## art_src/sfx_gen.py (audio/sfx, audio/amb, audio/voice_syl).
##
## Voices: a recorded line at audio/voice/<cast id>/<line id>.ogg plays if it
## exists; otherwise the character "speaks" in pitched syllables that follow the
## vowels of the subtitle, with the timbre/pitch/rate set in data/voices.json.
## Line ids come from line_id() and tools/export_voice_script.py.

const BUSES := ["Music", "Radio", "SFX", "Voice", "Ambience"]
const POOL := 12

var _streams := {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _next2d := 0
var _next3d := 0
var _layers := {}          # name -> {"p": AudioStreamPlayer, "target": db}
var voices := {}
var _voice_player: AudioStreamPlayer
var _bark_pool: Array[AudioStreamPlayer3D] = []
var _next_bark := 0
var _last_bark := -10.0
const BABBLE_PLACEHOLDER := false   # robotic placeholder voice, off since v0.3
var _babble_q: Array = []  # [stream, pitch, gap] queue
var _babble_t := 0.0
var _syl: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	apply_volumes()
	_make_master_limiter()
	for i in STEP_POOL:
		var sp := AudioStreamPlayer3D.new()
		sp.bus = "SFX"
		setup_3d(sp, 3.0, 22.0)
		add_child(sp)
		_step_pool.append(sp)
	CharacterModel.footstep_hook = _on_footstep
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		setup_3d(p3, 6.0, 90.0)
		add_child(p3)
		_pool3d.append(p3)
	for i in 3:
		var bp := AudioStreamPlayer3D.new()
		bp.bus = "Voice"
		setup_3d(bp, 4.0, 40.0)
		add_child(bp)
		_bark_pool.append(bp)
	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = "Voice"
	add_child(_voice_player)
	_syl = AudioStreamPlayer.new()
	_syl.bus = "Voice"
	add_child(_syl)
	var f := FileAccess.open("res://data/voices.json", FileAccess.READ)
	if f:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			voices = d
	Events.mission_completed.connect(func(_id: String) -> void: play("mission_pass", null, 2.0))
	Events.mission_failed.connect(func(_id: String, _r: String) -> void: play("mission_fail"))
	Events.wanted_changed.connect(_on_wanted)
	Events.cash_changed.connect(_on_cash)

## Real-world 3D sound for a positional player: inverse-square falloff (6 dB
## per doubling of distance, like real air), high frequencies dulled with
## distance (air absorption), and optional Doppler for moving sources.
static func setup_3d(p: AudioStreamPlayer3D, unit: float, max_d: float, doppler := false) -> void:
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	p.unit_size = unit
	p.max_distance = max_d
	p.attenuation_filter_cutoff_hz = 6500.0
	p.attenuation_filter_db = -14.0
	p.panning_strength = 1.0
	if doppler:
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP

# Ducking: while someone speaks, background buses dip so the line is clear.
const DUCK_DB := {"Ambience": -8.0, "Music": -9.0, "Radio": -7.0, "SFX": -3.0}
var _base_db := {}
var _duck := 0.0

func _make_master_limiter() -> void:
	var m := AudioServer.get_bus_index("Master")
	for i in AudioServer.get_bus_effect_count(m):
		if AudioServer.get_bus_effect(m, i) is AudioEffectHardLimiter:
			return
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.8
	AudioServer.add_bus_effect(m, lim)

# ------------------------------------------------------------ footsteps & crowds

const STEP_POOL := 6
var _step_pool: Array[AudioStreamPlayer3D] = []
var _next_step := 0
var _crowd_cd := 0.0

## Heel strike from any CharacterModel. Only feet near the camera are heard
## (cheap on phones); the surface comes from where they walk: carpet in the
## auction hall, wooden floors in shops and rooms, wet stone in the rain.
func _on_footstep(m: Node3D, run: float) -> void:
	if not is_instance_valid(m) or not m.is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var pos := m.global_position
	var d := cam.global_position.distance_to(pos)
	if d > 20.0:
		return
	var surf := "step_%d" % randi_range(0, 2)
	var w: Node = get_tree().get_first_node_in_group("world")
	var kind: String = w.interior_kind(pos) if w and w.has_method("interior_kind") else ""
	if kind == "hall":
		surf = "step_carpet_%d" % randi_range(0, 1)
	elif kind == "shop":
		surf = "step_wood_%d" % randi_range(0, 1)
	elif Clock.weather == "rain":
		surf = "step_wet_%d" % randi_range(0, 1)
	var s := stream(surf)
	if s == null:
		return
	var sp := _step_pool[_next_step]
	_next_step = (_next_step + 1) % STEP_POOL
	sp.stream = s
	sp.global_position = pos
	var is_player := m.get_parent() != null and m.get_parent().is_in_group("player")
	sp.volume_db = (-7.0 if is_player else -12.0) + run * 4.0 + randf_range(-1.5, 1.0)
	sp.pitch_scale = randf_range(0.92, 1.08) * (0.9 if m.get("height") != null and float(m.height) > 2.0 else 1.0)
	sp.play()

## People nearby gasp when someone goes down in a fight (rate-limited).
func crowd_react(pos: Vector3) -> void:
	if _crowd_cd > 0.0:
		return
	var n := 0
	for p: Node in get_tree().get_nodes_in_group("npc"):
		if p is Node3D and (p as Node3D).global_position.distance_to(pos) < 14.0:
			n += 1
	if n < 3:
		return
	_crowd_cd = 6.0
	play("crowd_gasp", pos, clampf(-12.0 + n * 0.8, -12.0, -3.0), randf_range(0.95, 1.05))

func voice_playing() -> bool:
	return _voice_player != null and _voice_player.playing

## Length of a line's recorded/generated voice clip, 0 if there is none.
func voice_length(speaker: String, raw_text: String) -> float:
	var rec := "res://audio/voice/%s/%s.ogg" % [speaker, line_id(speaker, raw_text)]
	if not ResourceLoader.exists(rec):
		return 0.0
	var s: AudioStream = load(rec)
	return s.get_length() if s else 0.0

## How long a spoken line should stay up: at least `fallback` (the reading-time
## estimate), and never shorter than its voice clip plus a short breath, so a
## generated voice is never cut off mid-word.
func line_time(speaker: String, raw_text: String, fallback: float) -> float:
	var v := voice_length(speaker, raw_text)
	return maxf(fallback, v + 0.35) if v > 0.0 else fallback

func apply_volumes() -> void:
	var map := {"Master": "master_volume", "Music": "music_volume", "Radio": "radio_volume",
		"SFX": "sfx_volume", "Voice": "voice_volume", "Ambience": "ambience_volume"}
	for b: String in map.keys():
		var i := AudioServer.get_bus_index(b)
		if i == -1:
			continue
		var v := float(Settings.get_value(map[b], 1.0))
		_base_db[b] = linear_to_db(maxf(v, 0.0001))
		AudioServer.set_bus_volume_db(i, float(_base_db[b]) + float(DUCK_DB.get(b, 0.0)) * _duck)
		AudioServer.set_bus_mute(i, v <= 0.001)

## "Mute when in background": silence everything while the app is not in
## front (home button, notification shade, split-screen focus lost).
func _notification(what: int) -> void:
	var m := AudioServer.get_bus_index("Master")
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if Settings.get_value("mute_background", true):
			AudioServer.set_bus_mute(m, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		AudioServer.set_bus_mute(m, float(Settings.get_value("master_volume", 1.0)) <= 0.001)

func stream(sname: String) -> AudioStream:
	if _streams.has(sname):
		return _streams[sname]
	var s: AudioStream = null
	for dir: String in ["sfx", "amb", "voice_syl"]:
		var p := "res://audio/%s/%s.ogg" % [dir, sname]
		if ResourceLoader.exists(p):
			s = load(p)
			if dir == "amb" and s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			break
	_streams[sname] = s
	return s

## One-shot. pos = Vector3 for a positional sound, null for a flat (UI) sound.
func play(sname: String, pos: Variant = null, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := stream(sname)
	if s == null:
		return
	if pos is Vector3:
		var p3 := _pool3d[_next3d]
		_next3d = (_next3d + 1) % POOL
		p3.stream = s
		p3.global_position = pos
		p3.volume_db = vol_db
		p3.pitch_scale = pitch
		p3.play()
	else:
		var p := _pool2d[_next2d]
		_next2d = (_next2d + 1) % POOL
		p.stream = s
		p.volume_db = vol_db
		p.pitch_scale = pitch
		p.play()

func play_varied(sname: String, pos: Variant = null, vol_db: float = 0.0) -> void:
	play(sname, pos, vol_db + randf_range(-2.0, 1.0), randf_range(0.9, 1.1))

## Ambience layer (rain, city, sea, murmur, wind, room): fades to vol_db; pass
## -80 (or call layer_off) to fade it out.
func layer(lname: String, vol_db: float = -6.0) -> void:
	if not _layers.has(lname):
		var s := stream(lname)
		if s == null:
			return
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.bus = "Ambience"
		p.volume_db = -60.0
		add_child(p)
		p.play()
		_layers[lname] = {"p": p, "target": vol_db}
	_layers[lname]["target"] = vol_db

func layer_off(lname: String) -> void:
	if _layers.has(lname):
		_layers[lname]["target"] = -80.0

## A looping engine sound that follows a vehicle; the vehicle sets pitch/volume.
func engine_player(parent: Node3D, kind: String) -> AudioStreamPlayer3D:
	var s := stream("engine_" + kind)
	if s == null:
		s = stream("engine_car")
	if s == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "SFX"
	# bigger engines carry further; all of them shift pitch as they pass (Doppler)
	setup_3d(p, 7.0 if kind == "car" else 5.0, 95.0, true)
	p.volume_db = -8.0
	parent.add_child(p)
	return p

## Police siren loop on a vehicle: loud, carries far, Doppler as it passes.
func siren_player(parent: Node3D) -> AudioStreamPlayer3D:
	var s := stream("siren")
	if s == null:
		return null
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "SFX"
	setup_3d(p, 14.0, 220.0, true)
	p.volume_db = -6.0
	parent.add_child(p)
	return p

# ------------------------------------------------------------------ voices

static func line_id(speaker: String, text: String) -> String:
	## Stable id for a line: tools/export_voice_script.py computes the same.
	return "%s_%s" % [speaker, text.md5_text().substr(0, 8)]

func voice_of(speaker: String) -> Dictionary:
	var ch: Dictionary = voices.get("characters", {})
	if ch.has(speaker):
		return ch[speaker]
	var cdata: Dictionary = Registry.cast.get(speaker, {})
	var d: Dictionary = voices.get("default", {"timbre": "mid", "pitch": 1.0, "rate": 9.0})
	if bool(cdata.get("female", false)):
		d = d.duplicate()
		d["timbre"] = "female"
	return d

## Speak one line. raw_text is the line as written in the mission data (its id
## must match the recording script); shown_text is what the player reads.
func say(speaker: String, raw_text: String, mood: String = "neutral", shown_text: String = "") -> void:
	stop_voice()
	if speaker == "" or speaker == "narrator":
		return
	if speaker == "crowd":
		var t := (shown_text if shown_text != "" else raw_text).to_lower()
		play("crowd_laugh" if "haha" in t else ("crowd_gasp" if "?!" in t or "?" in t else "crowd_cheer"), null, -4.0)
		return
	var rec := "res://audio/voice/%s/%s.ogg" % [speaker, line_id(speaker, raw_text)]
	if ResourceLoader.exists(rec):
		_voice_player.stream = load(rec)
		_voice_player.play()
		return
	# The pitched-syllable babble sounded robotic in playtests: lines without a
	# recorded/generated voice file now play as subtitles only.
	if not BABBLE_PLACEHOLDER:
		return
	var v := voice_of(speaker)
	var timbre := str(v.get("timbre", "mid"))
	if timbre == "none":
		return
	var pitch := float(v.get("pitch", 1.0))
	var rate := float(v.get("rate", 9.0))
	match mood:
		"angry":
			pitch *= 0.97
			rate *= 1.12
		"sad":
			pitch *= 0.94
			rate *= 0.8
		"surprised":
			pitch *= 1.1
		"happy":
			pitch *= 1.04
	var txt := (shown_text if shown_text != "" else raw_text).to_lower()
	var vowels := []
	for c in txt:
		if c in "aeiou":
			if vowels.is_empty() or randf() < 0.75:
				vowels.append(c)
	var n := clampi(vowels.size(), 2, 26)
	var q := []
	for i in n:
		var vw: String = vowels[i] if i < vowels.size() else "a"
		var s := stream("%s_%s" % [timbre, vw])
		if s == null:
			continue
		var p := pitch * randf_range(0.93, 1.07)
		if i == n - 1 and txt.strip_edges().ends_with("?"):
			p *= 1.15
		var gap := 1.0 / rate * randf_range(0.8, 1.25)
		if i > 0 and txt.find(" ") >= 0 and randf() < 0.18:
			gap += 0.08   # word breaks
		q.append([s, p, gap])
	_babble_q = q
	_babble_t = 0.0

## Street bark: a passer-by's voiced line, positional, never over dialogue.
## At most one every 1.2 s so a crowd doesn't talk over itself.
func bark(speaker: String, text: String, pos: Vector3, vol_db: float = 0.0) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_bark < 1.2 or voice_playing():
		return false
	var rec := "res://audio/voice/%s/%s.ogg" % [speaker, line_id(speaker, text)]
	if not ResourceLoader.exists(rec):
		return false
	_last_bark = now
	var bp := _bark_pool[_next_bark]
	_next_bark = (_next_bark + 1) % _bark_pool.size()
	bp.stream = load(rec)
	bp.global_position = pos + Vector3(0, 1.7, 0)
	bp.volume_db = vol_db
	bp.pitch_scale = randf_range(0.96, 1.05)
	bp.play()
	return true

func stop_voice() -> void:
	_babble_q.clear()
	_voice_player.stop()

func _process(delta: float) -> void:
	_crowd_cd = maxf(0.0, _crowd_cd - delta)
	# duck the background under dialogue: fast attack, slow release
	var want := 1.0 if voice_playing() else 0.0
	var nd := move_toward(_duck, want, delta * (6.0 if want > _duck else 1.2))
	if absf(nd - _duck) > 0.0001:
		_duck = nd
		for b: String in DUCK_DB.keys():
			var bi := AudioServer.get_bus_index(b)
			if bi != -1 and _base_db.has(b):
				AudioServer.set_bus_volume_db(bi, float(_base_db[b]) + float(DUCK_DB[b]) * _duck)
	for lname: String in _layers:
		var L: Dictionary = _layers[lname]
		var p: AudioStreamPlayer = L["p"]
		p.volume_db = move_toward(p.volume_db, float(L["target"]), delta * 20.0)
	if not _babble_q.is_empty():
		_babble_t -= delta
		if _babble_t <= 0.0:
			var item: Array = _babble_q.pop_front()
			_syl.stream = item[0]
			_syl.pitch_scale = item[1]
			_syl.play()
			_babble_t = float(item[2])

func _on_wanted(stars: int) -> void:
	if stars > 0:
		play("wanted_up", null, -6.0)

func _on_cash(_w: int, delta: int, reason: String) -> void:
	if delta > 0:
		play("coin", null, -8.0)
	elif delta < 0 and reason in ["purchase", "shop", "buy"]:
		play("cash", null, -6.0)
