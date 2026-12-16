class_name SettingsMenu
extends Control
## Full settings screen in the style of big console games: tabs on the left,
## options on the right, a description of the selected option along the
## bottom, and per-tab "reset". Built entirely from Settings.SCHEMA, so new
## options appear here automatically. Works with touch, mouse and controller.

var _tab := "graphics"
var _list: VBoxContainer
var _scroll: ScrollContainer
var _desc: Label
var _tab_buttons := {}
var _refreshers := {}          # key -> Callable that re-reads the value
var _confirm_delete := false
var _head_lbl: Label
var _back_btn: Button
var _reset_btn: Button

static func open(parent: Control) -> SettingsMenu:
	var m := SettingsMenu.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(m)
	return m

func _ready() -> void:
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.02, 0.04, 0.94)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	margin.add_child(outer)
	# header
	var head := HBoxContainer.new()
	outer.add_child(head)
	_head_lbl = UIKit.label(UIKit.t("settings.title"), 46, UIKit.GOLD, 10)
	head.add_child(_head_lbl)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_back_btn = UIKit.button(UIKit.t("settings.back"), _close)
	_back_btn.custom_minimum_size = Vector2(200, 60)
	head.add_child(_back_btn)
	# body: tabs | options
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	outer.add_child(body)
	var tabs_scroll := ScrollContainer.new()
	tabs_scroll.custom_minimum_size = Vector2(290, 0)
	tabs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(tabs_scroll)
	var tabs := VBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_scroll.add_child(tabs)
	for t: String in Settings.TABS:
		var tb := Button.new()
		tb.text = str(Settings.TAB_NAMES.get(t, t))
		tb.custom_minimum_size = Vector2(270, 58)
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.toggle_mode = true
		tb.pressed.connect(_show_tab.bind(t))
		tabs.add_child(tb)
		_tab_buttons[t] = tb
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)
	# footer: description + reset
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	right.add_child(foot)
	_desc = UIKit.label("", 20, Color(1, 1, 1, 0.8), 4)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc.custom_minimum_size = Vector2(0, 56)
	foot.add_child(_desc)
	_reset_btn = UIKit.button(UIKit.t("settings.reset"), func(): Settings.reset_tab(_tab); _show_tab(_tab))
	_reset_btn.custom_minimum_size = Vector2(200, 56)
	foot.add_child(_reset_btn)
	Settings.changed.connect(_on_setting_changed)

func _on_setting_changed(k: String, _v: Variant) -> void:
	if k == "ui_language" and is_inside_tree():
		if _head_lbl:
			_head_lbl.text = UIKit.t("settings.title")
		if _back_btn:
			_back_btn.text = UIKit.t("settings.back")
		if _reset_btn:
			_reset_btn.text = UIKit.t("settings.reset")
	Settings.changed.connect(_on_changed)
	_show_tab("graphics")

func _close() -> void:
	Settings.save_settings()
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()

func _on_changed(key: String, _v: Variant) -> void:
	if _refreshers.has(key):
		(_refreshers[key] as Callable).call()

func _show_tab(t: String) -> void:
	_tab = t
	_confirm_delete = false
	for k: String in _tab_buttons.keys():
		(_tab_buttons[k] as Button).button_pressed = k == t
	for c in _list.get_children():
		c.queue_free()
	_refreshers.clear()
	var first: Control = null
	for e: Dictionary in Settings.SCHEMA:
		if e["tab"] != t:
			continue
		var row := _row(e)
		_list.add_child(row)
		if first == null:
			first = row
	_scroll.scroll_vertical = 0
	_desc.text = ""
	if first and first.get_child_count() > 1:
		var ctl := first.get_child(1) as Control
		if ctl:
			ctl.call_deferred("grab_focus")

func _row(e: Dictionary) -> Control:
	var key := str(e["key"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size = Vector2(0, 62)
	var l := UIKit.label(str(e["label"]) + ("  ↻" if key in ["quality", "touch_controls"] else ""), 24)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	var desc := str(e.get("desc", ""))
	match str(e["type"]):
		"cycle":
			var box := HBoxContainer.new()
			box.add_theme_constant_override("separation", 6)
			var prev := Button.new()
			prev.text = "‹"
			prev.custom_minimum_size = Vector2(64, 56)
			var val := Label.new()
			val.custom_minimum_size = Vector2(300, 56)
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			val.add_theme_font_size_override("font_size", 23)
			val.add_theme_color_override("font_color", UIKit.GOLD)
			var next := Button.new()
			next.text = "›"
			next.custom_minimum_size = Vector2(64, 56)
			box.add_child(prev)
			box.add_child(val)
			box.add_child(next)
			row.add_child(box)
			var refresh := func(): val.text = _cycle_label(e, Settings.get_value(key))
			refresh.call()
			_refreshers[key] = refresh
			prev.pressed.connect(func(): _cycle(e, -1); _desc.text = desc)
			next.pressed.connect(func(): _cycle(e, 1); _desc.text = desc)
			prev.focus_entered.connect(func(): _desc.text = desc)
			next.focus_entered.connect(func(): _desc.text = desc)
		"slider":
			var box2 := HBoxContainer.new()
			var sl := HSlider.new()
			sl.min_value = float(e["min"])
			sl.max_value = float(e["max"])
			sl.step = float(e["step"])
			sl.custom_minimum_size = Vector2(330, 56)
			sl.value = float(Settings.get_value(key, e.get("default", 0.0)))
			var vl := Label.new()
			vl.custom_minimum_size = Vector2(110, 56)
			vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			vl.add_theme_font_size_override("font_size", 23)
			vl.add_theme_color_override("font_color", UIKit.GOLD)
			vl.text = _fmt(e, sl.value)
			box2.add_child(sl)
			box2.add_child(vl)
			row.add_child(box2)
			sl.value_changed.connect(func(v: float):
				vl.text = _fmt(e, v)
				_desc.text = desc
				Settings.set_value(key, v))
			sl.focus_entered.connect(func(): _desc.text = desc)
			_refreshers[key] = func():
				sl.set_value_no_signal(float(Settings.get_value(key, e.get("default", 0.0))))
				vl.text = _fmt(e, sl.value)
		"toggle":
			var tb := Button.new()
			tb.toggle_mode = true
			tb.custom_minimum_size = Vector2(160, 56)
			var refresh2 := func():
				var on := bool(Settings.get_value(key, e.get("default", false)))
				tb.set_pressed_no_signal(on)
				tb.text = UIKit.t("settings.on") if on else UIKit.t("settings.off")
				tb.add_theme_color_override("font_color", UIKit.GOLD if on else Color(0.7, 0.7, 0.7))
			refresh2.call()
			_refreshers[key] = refresh2
			tb.toggled.connect(func(on: bool):
				Settings.set_value(key, on)
				if key in ["analytics", "personalised_ads"]:
					Settings.set_value("privacy_consented", true)
					AdService.refresh_consent()
				_desc.text = desc)
			tb.focus_entered.connect(func(): _desc.text = desc)
			row.add_child(tb)
		"action":
			var ab := Button.new()
			ab.text = str(e.get("btn_text", "Delete"))
			ab.custom_minimum_size = Vector2(240, 56)
			ab.pressed.connect(func():
				_desc.text = desc
				if key == "open_privacy_consent":
					PrivacyScreen.open(self, func():
						for rk: String in _refreshers.keys():
							(_refreshers[rk] as Callable).call())
				elif key == "privacy_policy":
					DisplayServer.clipboard_set(PrivacyScreen.PRIVACY_POLICY_URL)
					Events.toast.emit(UIKit.t("settings.policy_copied"))
				elif key == "delete_save":
					if not _confirm_delete:
						_confirm_delete = true
						ab.text = UIKit.t("settings.confirm_delete")
						return
					SaveSystem.delete_save(0)
					ab.text = UIKit.t("settings.deleted")
					ab.disabled = true)
			ab.focus_entered.connect(func(): _desc.text = desc)
			row.add_child(ab)
	row.mouse_entered.connect(func(): _desc.text = desc)
	return row

func _cycle(e: Dictionary, dir: int) -> void:
	var opts: Array = e.get("options", [])
	if opts.is_empty():
		return
	var cur = Settings.get_value(str(e["key"]), e.get("default"))
	var i := opts.find(cur)
	if i < 0:
		i = 0
	Settings.set_value(str(e["key"]), opts[(i + dir + opts.size()) % opts.size()])

func _cycle_label(e: Dictionary, v) -> String:
	var opts: Array = e.get("options", [])
	var labels: Array = e.get("labels", [])
	var i := opts.find(v)
	if i >= 0 and i < labels.size():
		return str(labels[i])
	return str(v).capitalize()

func _fmt(e: Dictionary, v: float) -> String:
	match str(e.get("fmt", "")):
		"pct":
			return "%d%%" % int(round(v * 100.0))
		"deg":
			return "%d°" % int(round(v))
		"x":
			return "%.1fx" % v
	return str(v)
