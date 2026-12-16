class_name MusicApp
extends Control
## Phone Music player: plays Mumbai FM radio stations on foot via the Music autoload.

var _phone: Node
var _station_lbl: Label
var _track_lbl: Label
var _play_btn: Button
var _list: VBoxContainer
var _poll_t := 0.0

func open(phone: Node) -> void:
	_phone = phone
	theme = UIKit.theme()
	_build()
	_refresh()

func close() -> void:
	pass

func _process(delta: float) -> void:
	_poll_t -= delta
	if _poll_t <= 0.0:
		_poll_t = 0.5
		_update_now_playing()

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#1a1026")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	col.add_child(UIKit.label("Sheru FM", 24, UIKit.GOLD, 3))

	var now_card := PanelContainer.new()
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.22, 0.13, 0.32, 0.92)
	nsb.border_color = Color("#b37feb")
	nsb.set_border_width_all(2)
	nsb.set_corner_radius_all(14)
	nsb.content_margin_left = 12
	nsb.content_margin_right = 12
	nsb.content_margin_top = 10
	nsb.content_margin_bottom = 10
	now_card.add_theme_stylebox_override("panel", nsb)
	col.add_child(now_card)

	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 6)
	now_card.add_child(nv)

	_station_lbl = UIKit.label("Radio band", 19, UIKit.CREAM, 2)
	_station_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nv.add_child(_station_lbl)

	_track_lbl = UIKit.label("", 14, Color(0.85, 0.78, 0.95), 0)
	_track_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nv.add_child(_track_lbl)

	var controls := HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	controls.add_theme_constant_override("separation", 8)
	nv.add_child(controls)

	var prev_btn := UIKit.button("⏮", func(): _step_station(-1))
	prev_btn.custom_minimum_size = Vector2(72, 46)
	prev_btn.focus_mode = Control.FOCUS_NONE
	controls.add_child(prev_btn)

	_play_btn = UIKit.button("▶ Suno", _toggle_play)
	_play_btn.custom_minimum_size = Vector2(126, 46)
	_play_btn.focus_mode = Control.FOCUS_NONE
	_play_btn.add_theme_font_size_override("font_size", 16)
	controls.add_child(_play_btn)

	var next_btn := UIKit.button("⏭", func(): _step_station(1))
	next_btn.custom_minimum_size = Vector2(72, 46)
	next_btn.focus_mode = Control.FOCUS_NONE
	controls.add_child(next_btn)

	col.add_child(UIKit.label("Stations (headphones / on foot):", 14, UIKit.CREAM, 1))

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	sc.add_child(_list)

func _toggle_play() -> void:
	if Music.radio_on:
		Music.radio_stop()
	else:
		Music.radio_start()
	_refresh()

func _step_station(dir: int) -> void:
	if Music.stations.is_empty():
		return
	Music.station = (Music.station + dir + Music.stations.size()) % Music.stations.size()
	Settings.values["radio_station"] = Music.station
	Music.radio_on = true
	Music._tune(true)
	_refresh()

func _tune_index(idx: int) -> void:
	if idx < 0 or idx >= Music.stations.size():
		return
	Music.station = idx
	Settings.values["radio_station"] = idx
	Music.radio_on = true
	Music._tune(true)
	_refresh()

func _refresh() -> void:
	_update_now_playing()
	for ch in _list.get_children():
		ch.queue_free()
	for i in Music.stations.size():
		var st: Dictionary = Music.stations[i] as Dictionary
		var active: bool = Music.radio_on and Music.station == i
		var prefix: String = "🔊 " if active else "📻 "
		var txt: String = "%s%s (%s)\n%s · DJ: %s" % [
			prefix,
			str(st.get("name", "")),
			str(st.get("freq", "")),
			str(st.get("genre", "")),
			str(st.get("dj", "")),
		]
		var idx: int = i
		var btn := UIKit.button(txt, func(): _tune_index(idx))
		btn.custom_minimum_size = Vector2(300, 64)
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 14)
		_list.add_child(btn)

func _update_now_playing() -> void:
	if _station_lbl == null:
		return
	if Music.stations.is_empty():
		_station_lbl.text = "Koi station nahi"
		_track_lbl.text = ""
		return
	var st: Dictionary = Music.stations[Music.station % Music.stations.size()] as Dictionary
	if Music.radio_on:
		_station_lbl.text = "📻 %s  ·  %s FM" % [str(st.get("name", "")), str(st.get("freq", ""))]
		var np: Array = Music._now_playing(st)
		var seg: String = str(np[0]).replace("_", " ").capitalize()
		_track_lbl.text = "Abhi baj raha: %s · DJ %s" % [seg, str(st.get("dj", ""))]
		_play_btn.text = "⏹ Band"
	else:
		_station_lbl.text = "%s (%s FM) — Pause" % [str(st.get("name", "")), str(st.get("freq", ""))]
		_track_lbl.text = "%s · Play dabao" % str(st.get("genre", ""))
		_play_btn.text = "▶ Suno"
