extends Control
class_name TouchControls
## On-screen controls for phones. Left half: floating joystick (drives the
## move_* actions, so player and vehicles read the same input). Right half:
## drag to look. Buttons change with context (on foot / in vehicle / mini-game).
## All input is read in _input so this Control never blocks the HUD buttons.

var hud: Node
var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _look_id := -1
var _look_last := Vector2.ZERO
var _btn_touch := {}          # touch index -> action name
var _buttons: Array = []      # [{action, label, pos(anchor-relative), r, hold}]
var _tap_mode := false
var _sprint_toggle := false
var _auto_sprint := false
var _tilt_steer := false
const STICK_R := 110.0
const DEAD := 0.18

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)

func show_tap(on: bool) -> void:
	_tap_mode = on
	queue_redraw()

func _layout() -> void:
	var s := get_viewport_rect().size
	var br := Vector2(s.x - 120, s.y - 130)
	_buttons.clear()
	if _tap_mode:
		_buttons.append({"action": "_tap", "label": "TAP!", "pos": Vector2(s.x - 220, s.y - 230), "r": 120.0, "hold": false})
		return
	var p: Player = hud.world.player if hud and hud.world else null
	var in_vehicle := p != null and p.vehicle != null
	_tilt_steer = in_vehicle and str(Settings.get_value("steering", "stick")) == "tilt" and OS.has_feature("mobile")
	if _tilt_steer:
		# tilt steering: the phone is the wheel, the left thumb gets pedals
		_buttons.append({"action": "move_forward", "label": "GAS", "pos": Vector2(330, s.y - 150), "r": 72.0, "hold": true, "anchor": Vector2(0, s.y)})
		_buttons.append({"action": "move_back", "label": "REV", "pos": Vector2(140, s.y - 135), "r": 56.0, "hold": true, "anchor": Vector2(0, s.y)})
	if in_vehicle:
		_buttons.append({"action": "handbrake", "label": "BRAKE", "pos": br, "r": 70.0, "hold": true})
		_buttons.append({"action": "horn", "label": "HORN", "pos": br + Vector2(-160, 10), "r": 52.0, "hold": false})
		if Music.vehicle_has_radio(p.vehicle):
			_buttons.append({"action": "radio", "label": "📻", "pos": Vector2(s.x - 90, s.y * 0.42 - 210), "r": 40.0, "hold": false, "anchor": Vector2(s.x, s.y * 0.42)})
		_buttons.append({"action": "enter_vehicle", "label": "EXIT", "pos": br + Vector2(-10, -170), "r": 50.0, "hold": false})
		if _any_job_unlocked():
			_buttons.append({"action": "job", "label": "KAAM", "pos": br + Vector2(-150, -150), "r": 48.0, "hold": false})
	else:
		_buttons.append({"action": "attack", "label": "PUNCH", "pos": br, "r": 72.0, "hold": false})
		_buttons.append({"action": "heavy_attack", "label": "HEAVY", "pos": br + Vector2(-165, 25), "r": 54.0, "hold": false})
		_buttons.append({"action": "block", "label": "BLOCK", "pos": br + Vector2(-60, -160), "r": 50.0, "hold": true})
		_buttons.append({"action": "jump", "label": "JUMP", "pos": br + Vector2(-200, -110), "r": 46.0, "hold": false})
		_buttons.append({"action": "enter_vehicle", "label": "GAADI", "pos": br + Vector2(-20, -290), "r": 46.0, "hold": false})
		_buttons.append({"action": "interact", "label": "BAAT", "pos": br + Vector2(-150, -250), "r": 46.0, "hold": false})
		_buttons.append({"action": "sprint", "label": "BHAAG" if not _sprint_toggle else "BHAAG ●", "pos": Vector2(230, s.y - 330), "r": 46.0, "hold": false, "anchor": Vector2(0, s.y)})
	var side := Vector2(s.x, s.y * 0.42)
	if GameState.is_unlocked("chashma"):
		_buttons.append({"action": "chashma", "label": "😎", "pos": Vector2(s.x - 90, s.y * 0.42), "r": 44.0, "hold": false, "anchor": side})
	_buttons.append({"action": "map", "label": "MAP", "pos": Vector2(s.x - 90, s.y * 0.42 - 105), "r": 40.0, "hold": false, "anchor": side})
	# player's layout options: button size grows away from the screen corner,
	# left-handed mirrors everything
	var k := clampf(float(Settings.get_value("button_scale", 1.0)), 0.75, 1.35)
	var mirror := bool(Settings.get_value("left_handed", false))
	for b: Dictionary in _buttons:
		var anchor: Vector2 = b.get("anchor", Vector2(s.x, s.y))
		var bp: Vector2 = anchor + (Vector2(b["pos"]) - anchor) * k
		if mirror:
			bp.x = s.x - bp.x
		b["pos"] = bp
		b["r"] = float(b["r"]) * k

func _any_job_unlocked() -> bool:
	for j: String in Registry.jobs.keys():
		if GameState.is_unlocked(str(Registry.jobs[j].get("unlock", "job_" + j))):
			return true
	return false

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		_release_all()
		return
	_layout()
	if _sprint_toggle or _auto_sprint:
		Input.action_press("sprint")
	if _tilt_steer:
		_apply_tilt()
	queue_redraw()

## Tilt steering: rolling the phone like a wheel steers. Uses the direction
## of gravity on the screen plane, so it works the same on every phone.
func _apply_tilt() -> void:
	var g := Input.get_accelerometer()
	if g.length() < 0.5:
		return
	var x := g.normalized().x * 2.4 * float(Settings.get_value("tilt_sens", 1.0))
	_set_axis("move_right", "move_left", clampf(x, -1.0, 1.0) if absf(x) > 0.08 else 0.0)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_on_press(t.index, t.position)
		else:
			_on_release(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_id:
			_stick_pos = d.position
			_apply_stick()
		elif d.index == _look_id:
			if hud and hud.world and hud.world.camera_rig:
				hud.world.camera_rig.add_look(d.position - _look_last)
			_look_last = d.position

func _on_press(idx: int, pos: Vector2) -> void:
	# a real UI button (mission-fail popup, choices, shop, dialogs) under the
	# finger wins: leave the touch to the GUI instead of the joystick/look pad
	if _gui_button_at(pos, get_tree().root):
		return
	for b: Dictionary in _buttons:
		if pos.distance_to(b["pos"]) <= float(b["r"]) * 1.15:
			_press_button(idx, b)
			return
	var s := get_viewport_rect().size
	if pos.y < 150:
		return  # top strip belongs to HUD buttons
	var stick_side := pos.x < s.x * 0.45
	if Settings.get_value("left_handed", false):
		stick_side = pos.x > s.x * 0.55
	if stick_side and _stick_id == -1 and not _tap_mode and not _tilt_steer:
		_stick_id = idx
		_stick_origin = pos
		_stick_pos = pos
		_apply_stick()
	elif _look_id == -1:
		_look_id = idx
		_look_last = pos
	get_viewport().set_input_as_handled()

func _press_button(idx: int, b: Dictionary) -> void:
	var a := str(b["action"])
	get_viewport().set_input_as_handled()
	Settings.vibrate(15)
	if a == "_tap":
		if hud:
			hud.tap()
		return
	if a == "sprint":
		_sprint_toggle = not _sprint_toggle
		if not _sprint_toggle:
			Input.action_release("sprint")
		return
	Input.action_press(a)
	if b["hold"]:
		_btn_touch[idx] = a
	else:
		# release next frame so is_action_just_pressed fires once
		get_tree().process_frame.connect(func(): Input.action_release(a), CONNECT_ONE_SHOT)

func _on_release(idx: int) -> void:
	if idx == _stick_id:
		_stick_id = -1
		for a: String in ["move_left", "move_right", "move_forward", "move_back"]:
			Input.action_release(a)
		if _auto_sprint:
			_auto_sprint = false
			if not _sprint_toggle:
				Input.action_release("sprint")
	elif idx == _look_id:
		_look_id = -1
	if _btn_touch.has(idx):
		Input.action_release(_btn_touch[idx])
		_btn_touch.erase(idx)

func _apply_stick() -> void:
	var v := (_stick_pos - _stick_origin) / STICK_R
	if v.length() > 1.0:
		v = v.normalized()
	_set_axis("move_right", "move_left", v.x)
	_set_axis("move_back", "move_forward", v.y)
	# auto sprint: stick pushed to the edge on foot = run
	var on_foot: bool = hud != null and hud.world != null and hud.world.player.vehicle == null
	var want := bool(Settings.get_value("auto_run", false)) and on_foot and v.length() > 0.92
	if want != _auto_sprint:
		_auto_sprint = want
		if not want and not _sprint_toggle:
			Input.action_release("sprint")

func _set_axis(pos_a: String, neg_a: String, v: float) -> void:
	if v > DEAD:
		Input.action_press(pos_a, v)
		Input.action_release(neg_a)
	elif v < -DEAD:
		Input.action_press(neg_a, -v)
		Input.action_release(pos_a)
	else:
		Input.action_release(pos_a)
		Input.action_release(neg_a)

func _release_all() -> void:
	if _stick_id != -1:
		_on_release(_stick_id)
	for idx: int in _btn_touch.keys():
		Input.action_release(_btn_touch[idx])
	_btn_touch.clear()
	_look_id = -1

func _draw() -> void:
	var font := get_theme_default_font()
	var s := get_viewport_rect().size
	# joystick
	if _stick_id != -1:
		draw_circle(_stick_origin, STICK_R, Color(1, 1, 1, 0.12))
		draw_arc(_stick_origin, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.4), 3.0)
		var knob := _stick_origin + (_stick_pos - _stick_origin).limit_length(STICK_R)
		draw_circle(knob, 44, Color(1, 0.8, 0.2, 0.55))
	elif not _tap_mode and not _tilt_steer:
		var ghost := Vector2(200, s.y - 200)
		if Settings.get_value("left_handed", false):
			ghost.x = s.x - ghost.x
		draw_arc(ghost, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.18), 2.0)
		draw_circle(ghost, 40, Color(1, 1, 1, 0.12))
	var op := clampf(float(Settings.get_value("button_opacity", 1.0)), 0.3, 1.0)
	for b: Dictionary in _buttons:
		var held: bool = _btn_touch.values().has(b["action"])
		var col := Color(0.08, 0.08, 0.1, 0.55) if not held else Color(1, 0.75, 0.1, 0.7)
		if b["action"] == "_tap":
			col = Color(1, 0.55, 0.1, 0.75)
		col.a *= op
		draw_circle(b["pos"], b["r"], col)
		draw_arc(b["pos"], b["r"], 0, TAU, 40, Color(1, 1, 1, 0.5 * op), 2.5)
		var fs := int((22 if float(b["r"]) > 60 else 17) * clampf(float(b["r"]) / (72.0 if float(b["r"]) > 60 else 48.0), 0.8, 1.35))
		var lbl := str(b["label"])
		var w := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(font, b["pos"] + Vector2(-w * 0.5, fs * 0.35), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, maxf(op, 0.6)))

## True if a visible, clickable GUI control (button, slider, text field, list)
## sits under this screen point.
func _gui_button_at(pos: Vector2, n: Node) -> bool:
	if n is CanvasLayer and not (n as CanvasLayer).visible:
		return false
	if n is CanvasItem and not (n as CanvasItem).visible:
		return false
	if n is Control and n != self:
		var c := n as Control
		if (c is BaseButton or c is Slider or c is ScrollBar or c is SpinBox or c is LineEdit or c is ItemList) and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			if c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
				if not (c is BaseButton and (c as BaseButton).disabled):
					return true
	for ch in n.get_children():
		if _gui_button_at(pos, ch):
			return true
	return false
