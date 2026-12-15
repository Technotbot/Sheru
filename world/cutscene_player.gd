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
# film language: handheld drift, dutch tilt, impact shake, focus pull
var _handheld := 0.0
var _dutch := 0.0
var _shake := 0.0
var _focus: Node3D = null
var _cine_t := 0.0
var _attrs: CameraAttributesPractical
var _gesture_n := 0
var _env_saved := {}
const MOOD_GESTURES := {"angry": ["point", "fist", "shake_head", "point"], "surprised": ["shrug", "lean_in", "scratch_head"],
	"happy": ["open_arms", "nod", "palm_up", "wave"], "sad": ["head_down", "hand_heart", "head_down", "wipe_tears"],
	"smug": ["cross_arms", "beckon", "tilt"], "neutral": ["", "nod", "palm_up", "", "tilt"]}
## How listeners take a line (v0.7 acting): their face and a small gesture.
const LISTEN_FACE := {"angry": "surprised", "sad": "sad", "happy": "happy", "surprised": "surprised", "smug": "angry"}
const LISTEN_GESTURE := {"angry": ["", "head_down", "shake_head"], "sad": ["head_down", "hand_heart", ""],
	"happy": ["nod", "", "open_arms"], "surprised": ["lean_in", "scratch_head", ""], "smug": ["cross_arms", "shake_head", ""],
	"neutral": ["nod", "", "tilt", ""]}

func setup(w: Node) -> void:
	world = w
	cam = Camera3D.new()
	cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP   # passing cars and sirens bend in pitch
	cam.name = "CineCam"
	cam.far = 1600.0
	cam.near = 0.05
	w.add_child(cam)
	if Settings.quality_tier() != "low":
		# shallow depth of field: the subject sharp, the room softly blurred
		_attrs = CameraAttributesPractical.new()
		_attrs.dof_blur_far_enabled = true
		_attrs.dof_blur_far_distance = 6.0
		_attrs.dof_blur_far_transition = 5.0
		_attrs.dof_blur_amount = 0.06
		cam.attributes = _attrs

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
	_cine_t += delta
	# handheld: slow, layered drift (never a jitter), plus decaying impact shake
	var hh := (_handheld + _shake) if Settings.motion_ok() else 0.0
	if hh > 0.0:
		var t := _cine_t
		pos += Vector3(sin(t * 1.3) * 0.6 + sin(t * 3.7) * 0.25, sin(t * 1.9 + 1.0) * 0.5 + sin(t * 4.3) * 0.2, sin(t * 1.1 + 2.0) * 0.3) * hh
		look += Vector3(sin(t * 2.1 + 0.5) * 0.5, sin(t * 1.7) * 0.4, 0) * hh
		if _shake > 0.0:
			pos += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.6
			_shake = maxf(0.0, _shake - delta * 0.35)
	_set_clear_t -= delta
	if _set_clear_t <= 0.0:
		_set_clear_t = 0.5
		_clear_set(false)
	cam.global_position = pos
	if pos.distance_to(look) > 0.01:
		cam.look_at(look, Vector3.UP)
		if absf(_dutch) > 0.001 and Settings.motion_ok():
			cam.rotate_object_local(Vector3(0, 0, 1), _dutch)
	cam.fov = lerpf(_fov_from, _fov_to, e)
	if _attrs:
		_attrs.dof_blur_far_enabled = bool(Settings.get_value("cine_dof", true))
		var fd := pos.distance_to(look)
		if _focus and is_instance_valid(_focus):
			fd = pos.distance_to(_head(_focus))
		_attrs.dof_blur_far_distance = lerpf(_attrs.dof_blur_far_distance, fd + 1.2, clampf(delta * 6.0, 0.0, 1.0))
	if Input.is_action_just_pressed("skip") or Input.is_action_just_pressed("pause"):
		skip_requested = true

## Keep the set clear: ambient traffic (never mission, parked or player cars)
## near the scene is removed. At a cut everything within SET_R goes (a cut hides
## the pop); between cuts only cars the camera can't see, so nothing vanishes on
## screen, and no stray bus parks in front of the lens.
const SET_R := 45.0
var _set_clear_t := 0.0

func _clear_set(at_cut: bool) -> void:
	var c: Vector3 = world.player.global_position
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v.persistent or v.mission_owned or v.player_driver != null:
			continue
		var p: Vector3 = v.global_position
		var near_set := p.distance_to(c) < SET_R or p.distance_to(cam.global_position) < 18.0
		if not near_set:
			continue
		if at_cut or not cam.is_position_in_frustum(p):
			v.queue_free()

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
			_clear_set(true)
		var line: Dictionary = beat.get("line", {})
		if not line.is_empty():
			world.hud.show_subtitle(str(line.get("speaker", "")), Registry.format_text(str(line.get("text", ""))), str(line.get("via", "")), Registry.format_text(str(line.get("text_en", ""))), str(line.get("name", "")))
			var mood := str(line.get("mood", guess_mood(Registry.format_text(str(line.get("text", ""))))))
			_set_talking(str(line.get("speaker", "")), true, mood)
			_act_line(line, mood, _beat_duration(beat))
			Audio.say(str(line.get("speaker", "")), str(line.get("text", "")), mood, Registry.format_text(str(line.get("text", ""))))
		var t := _beat_duration(beat)
		_qa_shot(t)
		var waited := 0.0
		while waited < t and not skip_requested:
			await get_tree().process_frame
			waited += get_process_delta_time() / maxf(Engine.time_scale, 0.05)
			if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("attack") or world.hud.take_line_skip():
				if not line.is_empty() and waited > 0.6:
					break
		if not line.is_empty():
			_set_talking(str(line.get("speaker", "")), false)
			Audio.stop_voice()
			world.hud.hide_subtitle()
	world.hud.hide_subtitle()
	Engine.time_scale = 1.0
	world.hud.hide_title()
	end_cinematic()
	finished.emit()

## Cinematic mode without a beat list: mini-games such as the boli use it to
## frame their own shots (manual_shot) while the player makes choices.
func begin_cinematic(skippable: bool = false) -> void:
	_grade(true)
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
	_qa_shot(minf(dur, 2.0))

func end_cinematic() -> void:
	_grade(false)
	_shake = 0.0
	for a: Variant in world.actors.values():
		var m := _model_of(a)
		if m:
			m.clear_look()
	world.hud.set_letterbox(false)
	world.hud.set_hud_visible(true)
	world.hud.show_skip(false)
	world.camera_rig.cinematic = false
	world.camera_rig.cam.current = true
	world.camera_rig.snap()
	world.player.controls_enabled = true
	_track = null
	playing = false

## Camera shake for hits, slams and gunshots (also the "shake" action).
func shake(strength: float = 0.25) -> void:
	_shake = maxf(_shake, strength)
	if strength >= 0.3:
		Audio.play("punch_heavy", null, -6.0, 0.7)

## Filmic grade while a cutscene plays: a touch more contrast and colour.
func _grade(on: bool) -> void:
	var env: Environment = world.get("env")
	if env == null:
		return
	# the grade sits on top of the player's display settings
	var c := float(Settings.get_value("contrast", 1.0))
	var sat := float(Settings.get_value("saturation", 1.0))
	env.adjustment_enabled = true
	env.adjustment_brightness = float(Settings.get_value("brightness", 1.0))
	if on:
		env.adjustment_contrast = c * 1.08
		env.adjustment_saturation = sat * 1.12
	else:
		env.adjustment_contrast = c
		env.adjustment_saturation = sat
	_env_saved = {}

func _model_of(a: Variant) -> CharacterModel:
	if a == null or not is_instance_valid(a):
		return null
	if a is Player or a is NPC:
		return (a as Node).get("model") as CharacterModel
	return null

## Acting for one line: the speaker gestures (data "gesture", or one picked from
## the mood), everyone nearby turns to watch the speaker, the speaker looks at
## the closest listener.
func _act_line(line: Dictionary, mood: String, dur: float) -> void:
	var sp: Node3D = world.get_actor(str(line.get("speaker", "")))
	var sm := _model_of(sp)
	if sm == null:
		return
	var g := str(line.get("gesture", ""))
	if g == "" and not line.has("gesture"):
		var opts: Array = MOOD_GESTURES.get(mood, [""])
		g = str(opts[_gesture_n % opts.size()])
		_gesture_n += 1
	if g != "" and g != "none":
		sm.play_gesture(g, minf(dur, 3.0))
	var sh := _head(sp)
	var best: CharacterModel = null
	var best_d := 1e9
	var seen := {}
	for a: Variant in world.actors.values():
		var m := _model_of(a)
		if m == null or m == sm or seen.has(m):
			continue
		seen[m] = true
		var d := (a as Node3D).global_position.distance_to(sp.global_position)
		if d < 12.0:
			m.look_at_point(sh)
			if d < best_d:
				best_d = d
				best = m
			# listeners react: a face that takes the line, never the same beat twice
			if m.pose in ["stand", "sit", "talk"] and not line.get("no_react", false):
				var lf := str(LISTEN_FACE.get(mood, ""))
				if lf != "":
					m.set_emotion(lf)
					m.fade_emotion(dur + 0.8)
	if best and not line.get("no_react", false):
		var lg: Array = LISTEN_GESTURE.get(mood, [""])
		var react := str(lg[(_gesture_n + 1) % lg.size()])
		if react != "" and best.gesture == "" and best.pose in ["stand", "sit"]:
			# the reaction lands a moment after the line starts, like a real listener
			var bm := best
			get_tree().create_timer(minf(0.6 + dur * 0.25, 1.6)).timeout.connect(func():
				if is_instance_valid(bm) and bm.gesture == "":
					bm.play_gesture(react, minf(dur, 2.4)))
	if best:
		sm.look_at_point(best.head.global_position if best.head else best.global_position + Vector3(0, 1.7, 0))
	else:
		sm.clear_look()

## Cinema QA: with CINE_QA_DIR set (tests/cine_qa), a frame of every beat is
## saved, so every shot of every cutscene can be reviewed for missing props,
## floating or clipping characters and bad framing.
static var _qa_n := 0

func _qa_shot(dur: float) -> void:
	var dir := OS.get_environment("CINE_QA_DIR")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	_qa_n += 1
	var n := _qa_n
	DirAccess.make_dir_recursive_absolute(dir)
	await get_tree().create_timer(minf(dur * 0.55, 1.6) * Engine.time_scale).timeout
	var img := get_viewport().get_texture().get_image()
	if img:
		img.resize(640, 360)
		img.save_png("%s/%04d_%s.png" % [dir, n, Missions.active_id])

func _beat_duration(beat: Dictionary) -> float:
	var line: Dictionary = beat.get("line", {})
	if beat.has("time"):
		if line.is_empty():
			return float(beat["time"])
		return Audio.line_time(str(line.get("speaker", "")), str(line.get("text", "")), float(beat["time"]))
	if line.is_empty():
		return 1.5
	var n := Registry.format_text(str(line.get("text", ""))).length()
	return Audio.line_time(str(line.get("speaker", "")), str(line.get("text", "")), clampf(1.0 + n * 0.055, 2.0, 6.5))

func _set_talking(speaker: String, on: bool, mood: String = "neutral") -> void:
	var a: Node = world.get_actor(speaker)
	if a and a.get("model"):
		var m: CharacterModel = a.model
		if on and m.pose in ["stand", "talk"]:
			m.pose = "talk"
		elif not on and m.pose == "talk":
			m.pose = "stand"
		if on:
			m.set_emotion(mood)
			m.blink()
		else:
			m.fade_emotion(1.4)   # the feeling stays on the face for a beat

## Facial mood for a line when the mission data gives none ("mood" overrides).
static func guess_mood(text: String) -> String:
	var t := text.to_lower().strip_edges()
	for w in ["haha", "hehe", "wah", "mast", "badhai", "shabaash", "shukriya", "five star", "khushkhabri", "zinda"]:
		if w in t:
			return "happy"
	for w in ["saala", "kutt", "maar", "bhaag", "chup", "khabardar", "himmat", "hafta", "tu gaya", "dekh lunga", "nikal"]:
		if w in t:
			return "angry"
	for w in ["sorry", "maaf", "doob", "rone", "aakhri", "thandi", "yaad rakh"]:
		if w in t:
			return "sad"
	for w in ["darling", "billion", "crore", "arab"]:
		if w in t:
			return "smug"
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
	# two people too far apart for one frame: hold on the first instead of an empty midpoint
	if type == "two_shot" and b and a.global_position.distance_to(b.global_position) > 14.0:
		type = "medium"
	var ha := _head(a)
	var fa := _fwd(a)
	var ra := fa.cross(Vector3.UP).normalized()
	match type:
		"insert":
			# a detail on the set (envelope, photo on a table): look straight at the anchor
			var ci := _center(s, a)
			var yi := float(s.get("yaw", 0.0))
			var di := float(s.get("dist", 1.2))
			var hi := float(s.get("height", 0.6))
			_from_pos = ci + Basis(Vector3.UP, yi) * Vector3(0, 0, di) + Vector3(0, hi, 0)
			_to_pos = ci + Basis(Vector3.UP, yi) * Vector3(0, 0, di * 0.8) + Vector3(0, hi * 0.85, 0)
			_from_look = ci
			_to_look = ci
		"insert_hand":
			# extreme close-up on the right paw (rings, cash, phone screens)
			var paw := ha - Vector3(0, 0.5, 0)
			var mdl: Variant = a.get("model")
			if mdl is CharacterModel and (mdl as CharacterModel).elbow_r:
				(mdl as CharacterModel).settle()   # the cut lands on the finished gesture
				paw = (mdl as CharacterModel).elbow_r.global_transform * Vector3(0, -0.38, 0)
			var cm: CharacterModel = mdl as CharacterModel if mdl is CharacterModel else null
			var focus := paw
			if cm and cm.held:
				focus = cm.held.global_position
			if s.get("reverse", false):
				# point of view down the forearm onto what they hold (a phone screen, a
				# photo); lifted along the card's long edge so the paw stays below frame
				var along := -fa
				var lift := Vector3.UP
				if cm and cm.elbow_r:
					along = (cm.elbow_r.global_position - paw).normalized()
				if cm and cm.held:
					along = cm.held.global_basis.z.normalized()
					lift = cm.held.global_basis.y.normalized()
				if cm and cm.head:
					along = (cm.head.global_position - focus).normalized()
				var lh := 0.05
				_from_pos = focus + along * 0.32 + lift * (lh + 0.02) + ra * 0.03 * side
				_to_pos = focus + along * 0.27 + lift * lh + ra * 0.02 * side
			else:
				var near := float(s.get("near", 0.5))
				_from_pos = paw + fa * (near + 0.25) + ra * 0.2 * side + Vector3(0, 0.1, 0)
				_to_pos = paw + fa * near + ra * 0.12 * side + Vector3(0, 0.06, 0)
			_from_look = focus
			_to_look = focus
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
			if s.has("look_at") and world.get_actor(str(s["look_at"])) != null:
				lb = (world.get_actor(str(s["look_at"])) as Node3D).global_position
			var o3: Array = s.get("offset_end", o2)
			# "local": offsets in the actor's own frame (x right, z behind), for cars
			var bas := a.global_transform.basis.orthonormalized() if s.get("local", false) else Basis.IDENTITY
			_from_pos = base + bas * Vector3(float(o2[0]), float(o2[1]), float(o2[2]))
			_to_pos = base + bas * Vector3(float(o3[0]), float(o3[1]), float(o3[2]))
			_from_look = lb + (bas * Vector3(float(lk[0]), float(lk[1]), float(lk[2])) if not s.has("look_at") else Vector3(float(lk[0]), float(lk[1]), float(lk[2])))
			_to_look = _from_look
	if s.has("raise"):
		_from_pos.y += float(s["raise"])
		_to_pos.y += float(s["raise"])
	# film language defaults per shot type (data can override each one)
	if type in ["closeup", "medium", "over_shoulder", "two_shot", "low_hero"] and not s.get("no_avoid", false):
		_avoid_blockers(a, b, type in ["closeup", "medium", "low_hero"])
	var hh_def := {"closeup": 0.012, "medium": 0.018, "over_shoulder": 0.016, "two_shot": 0.014, "low_hero": 0.01}
	_handheld = float(s.get("handheld", hh_def.get(type, 0.0)))
	_dutch = deg_to_rad(float(s.get("dutch", 0.0)))
	_focus = a if type in ["closeup", "medium", "over_shoulder", "low_hero", "orbit", "track"] else null
	if s.has("shake"):
		shake(float(s["shake"]))

## Lens check: a shot must not start inside a wall, a stall, a car or another
## person, and nothing may stand between the lens and the subject. If the
## planned angle is blocked, swing around the subject (small turns first) to
## the nearest clear angle; failing that, move in in front of the blocker.
const AVOID_TURNS := [0.0, 0.4, -0.4, 0.8, -0.8, 1.25, -1.25, 1.75, -1.75, 2.4, -2.4, PI]

func _avoid_blockers(a: Node3D, b: Node3D, face_shot: bool) -> void:
	var space := cam.get_world_3d().direct_space_state
	var ex: Array[RID] = []
	for n in [a, b]:
		if n is CollisionObject3D:
			ex.append((n as CollisionObject3D).get_rid())
	for turn in AVOID_TURNS:
		# a face shot never swings round to the back of the head
		if face_shot and absf(turn) > 1.3:
			continue
		var f := _turned(_from_pos, _from_look, turn)
		var t := _turned(_to_pos, _to_look, turn)
		if _lens_clear(space, _from_look, f, ex) and _lens_clear(space, _to_look, t, ex):
			_from_pos = f
			_to_pos = t
			return
	# nowhere clear all round: come in close, in front of whatever blocks
	_from_pos = _pull_in(space, _from_look, _from_pos, ex)
	_to_pos = _pull_in(space, _to_look, _to_pos, ex)

func _turned(pos: Vector3, look: Vector3, turn: float) -> Vector3:
	if turn == 0.0:
		return pos
	return look + Basis(Vector3.UP, turn) * (pos - look)

func _lens_clear(space: PhysicsDirectSpaceState3D, look: Vector3, pos: Vector3, ex: Array[RID]) -> bool:
	## a ball the size of a head travels from the subject to the lens: manes,
	## shoulders and stall poles beside the line of sight count as blockers too
	var d := pos - look
	if d.length() < 0.05:
		return true
	var ball := SphereShape3D.new()
	ball.radius = 0.28 if pos.y - look.y > -0.9 else 0.12
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = ball
	sq.transform = Transform3D(Basis(), look)
	sq.motion = d + d.normalized() * 0.2
	sq.exclude = ex
	var frac := space.cast_motion(sq)
	if frac.is_empty() or frac[0] < 1.0:
		return false
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = pos
	pq.exclude = ex
	if not space.intersect_point(pq, 1).is_empty():
		return false
	# nobody's head or shoulder filling the edge of the frame right at the lens
	var near := SphereShape3D.new()
	near.radius = 0.85
	var nq := PhysicsShapeQueryParameters3D.new()
	nq.shape = near
	nq.transform = Transform3D(Basis(), pos)
	nq.collision_mask = 2
	nq.exclude = ex
	return space.intersect_shape(nq, 1).is_empty()

func _pull_in(space: PhysicsDirectSpaceState3D, look: Vector3, pos: Vector3, ex: Array[RID]) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(look, pos)
	q.exclude = ex
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return pos
	var dd := look.distance_to(hit["position"]) - 0.3
	if dd < 0.7:
		return pos
	return look + (pos - look).normalized() * dd

func _center(s: Dictionary, a: Node3D) -> Vector3:
	if s.has("anchor"):
		return Registry.anchor_pos(str(s["anchor"]))
	return a.global_position

# ------------------------------------------------------------ actions

func _run_actions(actions: Array, instant: bool) -> void:
	for act in actions:
		if act.has("shake"):
			if not instant:
				shake(float(act["shake"]))
			continue
		if act.has("gesture"):
			var m := _model_of(world.get_actor(str(act.get("actor", "player"))))
			if m and not instant:
				m.play_gesture(str(act["gesture"]), float(act.get("time", 2.2)))
			continue
		world.run_action(act, instant)
