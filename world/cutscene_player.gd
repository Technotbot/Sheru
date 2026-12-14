class_name CutscenePlayer
extends Node
## In-engine cinematic director. A cutscene is a list of "beats" in mission
## JSON. Each beat can set a camera shot, show a subtitle line, and run actions
## (walk, face, pose, sunglasses, slow motion, fades, title cards, weather...).
##
## Shot types: closeup, medium, over_shoulder, two_shot, wide, establishing,
## low_hero, orbit, track, custom. Every shot slowly pushes in by default, which
## keeps even simple placeholder scenes feeling directed.

signal finished

var world: Node
var cam: Camera3D
var playing := false
var skip_requested := false
var _beat_t := 0.0
var _beat_len := 1.0
var _from_pos := Vector3.ZERO
var _to_pos := Vector3.ZERO
var _from_look := Vector3.ZERO
var _to_look := Vector3.ZERO
var _track: Node3D = null
var _track_off := Vector3.ZERO
var _fov_from := 50.0
var _fov_to := 50.0

func setup(w: Node) -> void:
	world = w
	cam = Camera3D.new()
	cam.name = "CineCam"
	cam.far = 1600.0
	cam.near = 0.05
	w.add_child(cam)

func _process(delta: float) -> void:
	if not playing:
		return
	_beat_t += delta / maxf(Engine.time_scale, 0.05)
	var k := clampf(_beat_t / maxf(_beat_len, 0.01), 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var pos := _from_pos.lerp(_to_pos, e)
	var look := _from_look.lerp(_to_look, e)
	if _track and is_instance_valid(_track):
		pos = _track.global_position + _track.global_transform.basis * _track_off
		look = _track.global_position + Vector3(0, 1.2, 0)
	cam.global_position = pos
	if pos.distance_to(look) > 0.01:
		cam.look_at(look, Vector3.UP)
	cam.fov = lerpf(_fov_from, _fov_to, e)
	if Input.is_action_just_pressed("skip") or Input.is_action_just_pressed("pause"):
		skip_requested = true

func request_skip() -> void:
	if playing:
		skip_requested = true

func play(beats: Array) -> void:
	## Await this. Restores gameplay camera and controls when done.
	begin_cinematic(true)
	var player: Player = world.player
	for beat in beats:
		if skip_requested:
			_run_actions(beat.get("do", []), true)
			continue
		_run_actions(beat.get("do", []), false)
		if beat.has("shot"):
			_set_shot(beat["shot"], _beat_duration(beat))
		var line: Dictionary = beat.get("line", {})
		if not line.is_empty():
			world.hud.show_subtitle(str(line.get("speaker", "")), Registry.format_text(str(line.get("text", ""))))
			_set_talking(str(line.get("speaker", "")), true, str(line.get("mood", guess_mood(Registry.format_text(str(line.get("text", "")))))))
		var t := _beat_duration(beat)
		var waited := 0.0
		while waited < t and not skip_requested:
			await get_tree().process_frame
			waited += get_process_delta_time() / maxf(Engine.time_scale, 0.05)
			if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("attack"):
				if not line.is_empty() and waited > 0.6:
					break
		if not line.is_empty():
			_set_talking(str(line.get("speaker", "")), false)
	world.hud.hide_subtitle()
	Engine.time_scale = 1.0
	world.hud.hide_title()
	end_cinematic()
	finished.emit()

## Cinematic mode without a beat list: mini-games such as the boli use it to
## frame their own shots (manual_shot) while the player makes choices.
func begin_cinematic(skippable: bool = false) -> void:
	playing = true
	skip_requested = false
	world.player.controls_enabled = false
	world.camera_rig.cinematic = true
	cam.current = true
	world.hud.set_letterbox(true)
	world.hud.set_hud_visible(false)
	world.hud.show_skip(skippable)

func manual_shot(shot: Dictionary, dur: float = 3.0) -> void:
	_set_shot(shot, dur)

func end_cinematic() -> void:
	world.hud.set_letterbox(false)
	world.hud.set_hud_visible(true)
	world.hud.show_skip(false)
	world.camera_rig.cinematic = false
	world.camera_rig.cam.current = true
	world.camera_rig.snap()
	world.player.controls_enabled = true
	_track = null
	playing = false

func _beat_duration(beat: Dictionary) -> float:
	if beat.has("time"):
		return float(beat["time"])
	var line: Dictionary = beat.get("line", {})
	if line.is_empty():
		return 1.5
	var n := Registry.format_text(str(line.get("text", ""))).length()
	return clampf(1.0 + n * 0.055, 2.0, 6.5)

func _set_talking(speaker: String, on: bool, mood: String = "neutral") -> void:
	var a: Node = world.get_actor(speaker)
	if a and a.get("model"):
		var m: CharacterModel = a.model
		if on and m.pose in ["stand", "talk"]:
			m.pose = "talk"
		elif not on and m.pose == "talk":
			m.pose = "stand"
		m.set_emotion(mood if on else "neutral")

## Facial mood for a line when the mission data gives none ("mood" overrides).
static func guess_mood(text: String) -> String:
	var t := text.to_lower().strip_edges()
	for w in ["haha", "hehe", "wah", "mast", "badhai"]:
		if w in t:
			return "happy"
	for w in ["saala", "kutt", "maar", "bhaag", "chup", "khabardar", "himmat"]:
		if w in t:
			return "angry"
	if t.ends_with("?!") or t.ends_with("!?"):
		return "surprised"
	if t.ends_with("!"):
		return "happy"
	if t.ends_with("..."):
		return "sad"
	return "neutral"

# ------------------------------------------------------------ shots

func _head(a: Node3D) -> Vector3:
	var h := 1.65
	if a is Player or a is NPC:
		var m: CharacterModel = a.model
		if m and m.head and m.head.is_inside_tree():
			# frame the real head (eye line), whatever the pose or body size
			return m.head.global_position + Vector3(0, 0.14 * m.scale.y, 0)
		h = 2.0 * m.scale.y
	if a is Vehicle:
		h = 1.3
	return a.global_position + Vector3(0, h, 0)

func _fwd(a: Node3D) -> Vector3:
	var f := -a.global_transform.basis.z
	f.y = 0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD

func _set_shot(s: Dictionary, dur: float) -> void:
	_track = null
	var type := str(s.get("type", "medium"))
	var a: Node3D = world.get_actor(str(s.get("a", "player")))
	var b: Node3D = world.get_actor(str(s.get("b", ""))) if s.has("b") else null
	var side := float(s.get("side", 1.0))
	var push := float(s.get("push", 0.12))
	var fov := float(s.get("fov", 45.0))
	_fov_from = fov
	_fov_to = fov * (1.0 - push * 0.35)
	_beat_t = 0.0
	_beat_len = dur
	if a == null:
		a = world.player
	var ha := _head(a)
	var fa := _fwd(a)
	var ra := fa.cross(Vector3.UP).normalized()
	match type:
		"closeup":
			_from_pos = ha + fa * 1.9 + ra * 0.45 * side + Vector3(0, 0.05, 0)
			_to_pos = ha + fa * 1.45 + ra * 0.35 * side
			_from_look = ha + Vector3(0, -0.05, 0)
			_to_look = _from_look
		"medium":
			_from_pos = ha + fa * 3.6 + ra * 0.9 * side - Vector3(0, 0.15, 0)
			_to_pos = ha + fa * 3.0 + ra * 0.7 * side - Vector3(0, 0.15, 0)
			_from_look = ha - Vector3(0, 0.35, 0)
			_to_look = _from_look
		"over_shoulder":
			var hb := _head(b) if b else ha + fa * 3.0
			var dir := (ha - hb).normalized()
			var r2 := dir.cross(Vector3.UP).normalized() * side
			_from_pos = ha + dir * 1.5 + r2 * 0.85 + Vector3(0, 0.3, 0)
			_to_pos = ha + dir * 1.25 + r2 * 0.75 + Vector3(0, 0.25, 0)
			_from_look = hb - Vector3(0, 0.1, 0)
			_to_look = _from_look
		"two_shot":
			var hb2 := _head(b) if b else ha + fa * 2.0
			var mid := (ha + hb2) * 0.5
			var sep := ha.distance_to(hb2)
			var perp := (hb2 - ha).cross(Vector3.UP).normalized() * side
			_from_pos = mid + perp * (sep * 1.1 + 2.6) + Vector3(0, 0.1, 0)
			_to_pos = mid + perp * (sep * 1.0 + 2.1)
			_from_look = mid - Vector3(0, 0.25, 0)
			_to_look = _from_look
		"wide":
			var c := _center(s, a)
			var yaw := float(s.get("yaw", 0.6))
			var d := float(s.get("dist", 15.0))
			_from_pos = c + Basis(Vector3.UP, yaw) * Vector3(0, 0, d) + Vector3(0, float(s.get("height", 6.0)), 0)
			_to_pos = c + Basis(Vector3.UP, yaw + 0.18 * side) * Vector3(0, 0, d * 0.92) + Vector3(0, float(s.get("height", 6.0)) * 0.9, 0)
			_from_look = c + Vector3(0, 1.2, 0)
			_to_look = _from_look
		"establishing":
			var c2 := _center(s, a)
			var yaw2 := float(s.get("yaw", 0.4))
			_from_pos = c2 + Basis(Vector3.UP, yaw2) * Vector3(0, 0, 55) + Vector3(0, 45, 0)
			_to_pos = c2 + Basis(Vector3.UP, yaw2 + 0.25) * Vector3(0, 0, 24) + Vector3(0, 9, 0)
			_from_look = c2 + Vector3(0, 2, 0)
			_to_look = c2 + Vector3(0, 1.5, 0)
		"low_hero":
			_from_pos = a.global_position + fa * 2.8 + ra * 0.6 * side + Vector3(0, 0.35, 0)
			_to_pos = a.global_position + fa * 2.2 + ra * 0.4 * side + Vector3(0, 0.3, 0)
			_from_look = ha + Vector3(0, 0.15, 0)
			_to_look = _from_look
			_fov_from = 50.0
			_fov_to = 42.0
		"orbit":
			var r := float(s.get("dist", 3.6))
			var y0 := atan2(fa.x, fa.z)
			_from_pos = a.global_position + Basis(Vector3.UP, y0 - 0.5 * side) * Vector3(0, 0, r) + Vector3(0, 1.7, 0)
			_to_pos = a.global_position + Basis(Vector3.UP, y0 + 0.5 * side) * Vector3(0, 0, r) + Vector3(0, 1.5, 0)
			_from_look = ha - Vector3(0, 0.2, 0)
			_to_look = _from_look
		"track":
			_track = a
			var o: Array = s.get("offset", [2.5, 1.6, 5.5])
			_track_off = Vector3(float(o[0]), float(o[1]), float(o[2]))
			_from_pos = a.global_position + a.global_transform.basis * _track_off
			_to_pos = _from_pos
		_:
			var base := Registry.anchor_pos(str(s.get("anchor", ""))) if s.has("anchor") else a.global_position
			var o2: Array = s.get("offset", [0, 3, 6])
			var lk: Array = s.get("look", [0, 1.5, 0])
			var lb := Registry.anchor_pos(str(s.get("look_anchor", ""))) if s.has("look_anchor") else base
			_from_pos = base + Vector3(float(o2[0]), float(o2[1]), float(o2[2]))
			var o3: Array = s.get("offset_end", o2)
			_to_pos = base + Vector3(float(o3[0]), float(o3[1]), float(o3[2]))
			_from_look = lb + Vector3(float(lk[0]), float(lk[1]), float(lk[2]))
			_to_look = _from_look
	if s.has("raise"):
		_from_pos.y += float(s["raise"])
		_to_pos.y += float(s["raise"])

func _center(s: Dictionary, a: Node3D) -> Vector3:
	if s.has("anchor"):
		return Registry.anchor_pos(str(s["anchor"]))
	return a.global_position

# ------------------------------------------------------------ actions

func _run_actions(actions: Array, instant: bool) -> void:
	for act in actions:
		world.run_action(act, instant)
