extends Node
## Game audio: one-shot effects, looping ambience layers, vehicle engines and
## character voices. Every sound is original and synthesized by
## art_src/sfx_gen.py (audio/sfx, audio/amb, audio/voice_syl).
##
## Voices: a recorded line at audio/voice/<cast id>/<line id>.ogg plays if it
## exists; otherwise the character "speaks" in pitched syllables that follow the
## vowels of the subtitle, with the timbre/pitch/rate set in data/voices.json.
## Line ids come from line_id() and tools/export_voice_script.py.

const BUSES := ["Music", "SFX", "Voice", "Ambience"]
const POOL := 12

var _streams := {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _next2d := 0
var _next3d := 0
var _layers := {}          # name -> {"p": AudioStreamPlayer, "target": db}
var voices := {}
var _voice_player: AudioStreamPlayer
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
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 6.0
		p3.max_distance = 90.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool3d.append(p3)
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

func apply_volumes() -> void:
	var sfx := float(Settings.get_value("sfx_volume", 1.0))
	var mus := float(Settings.get_value("music_volume", 0.8))
	for b: String in ["SFX", "Voice", "Ambience"]:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(b), linear_to_db(maxf(sfx, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(mus, 0.0001)))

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
	p.unit_size = 5.0
	p.max_distance = 60.0
	p.volume_db = -8.0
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

func stop_voice() -> void:
	_babble_q.clear()
	_voice_player.stop()

func _process(delta: float) -> void:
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
