class_name StoryBoard
extends Control
## Story v3 "theory board": a corkboard of the clues Sheru has found so far
## (photos, notes, tapes), with three questions the player can pin a guess on,
## and Abba's tapes to replay. Opened from the pause menu. Data:
## data/theory_board.json (clues unlock by story flags) + data/tapes.json.
## Guesses are saved in GameState.evidence_flags["guess_<question id>"].

signal play_tape(id: int)

const CORK := Color("#7a5a3a")
const PAPER := Color("#efe6d0")
const INK := Color("#241c16")

var world: Node
var data: Dictionary = {}
var _body: VBoxContainer

func open(w: Node) -> void:
	world = w
	data = Registry._read_json("res://data/theory_board.json")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var board := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = CORK
	sb.border_color = Color("#3b2a1a")
	sb.set_border_width_all(14)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	board.add_theme_stylebox_override("panel", sb)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.offset_left = 24
	board.offset_top = 18
	board.offset_right = -24
	board.offset_bottom = -18
	add_child(board)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	board.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	col.add_child(top)
	var t := UIKit.label("SHERU KA BOARD", 40, UIKit.GOLD, 8)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(UIKit.button("Suraag", func(): _show_clues()))
	top.add_child(UIKit.button("Abba ki tapes", func(): _show_tapes()))
	top.add_child(UIKit.button("Band karo ✕", queue_free))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 14)
	sc.add_child(_body)
	_show_clues()

func _clear() -> void:
	for c in _body.get_children():
		c.queue_free()

func _note(text: String, sub: String, tilt: float, locked: bool = false) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER if not locked else Color(0.35, 0.28, 0.2)
	sb.set_corner_radius_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(275, 130)
	var v := VBoxContainer.new()
	p.add_child(v)
	var pin := UIKit.label("📌", 20, Color.WHITE, 0)
	pin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(pin)
	var a := UIKit.label(text, 20, INK if not locked else Color(0.7, 0.62, 0.5), 0)
	a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	a.custom_minimum_size.x = 250
	v.add_child(a)
	if sub != "":
		var b := UIKit.label(sub, 16, Color(0.35, 0.25, 0.2) if not locked else Color(0.6, 0.52, 0.42), 0)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = 250
		v.add_child(b)
	p.rotation = deg_to_rad(tilt)
	p.pivot_offset = Vector2(137, 65)
	return p

func _show_clues() -> void:
	_clear()
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 26)
	_body.add_child(grid)
	var i := 0
	var found := 0
	for c: Dictionary in data.get("clues", []):
		var ok := GameState.has_flag(str(c.get("flag", "")))
		if ok:
			found += 1
		grid.add_child(_note(Registry.format_text(str(c.get("title", ""))) if ok else "?  ?  ?",
			Registry.format_text(str(c.get("text", ""))) if ok else "Abhi nahi mila", [-3.0, 2.0, -1.5, 3.0][i % 4], not ok))
		i += 1
	var h := UIKit.label("Suraag mile: %d/%d. Apna shak pin karo:" % [found, data.get("clues", []).size()], 26, UIKit.CREAM, 6)
	_body.add_child(h)
	for q: Dictionary in data.get("questions", []):
		if str(q.get("flag", "")) != "" and not GameState.has_flag(str(q["flag"])):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_body.add_child(row)
		var ql := UIKit.label(Registry.format_text(str(q.get("q", ""))), 24, UIKit.GOLD, 6)
		ql.custom_minimum_size.x = 330
		row.add_child(ql)
		var key := "guess_" + str(q.get("id", ""))
		var cur := str(GameState.evidence_flags.get(key, ""))
		for o: String in q.get("options", []):
			var b := UIKit.button(("📌 " if o == cur else "") + Registry.format_text(o), func():
				GameState.evidence_flags[key] = o
				_show_clues())
			row.add_child(b)

func _show_tapes() -> void:
	_clear()
	var tp: AbbaTapes = world.tapes if world else null
	if tp == null:
		return
	if not GameState.has_flag(str(tp.data.get("unlock_flag", "abba_tapes"))):
		_body.add_child(UIKit.label("Abhi koi tape nahi. (Gajju chacha se milo.)", 26, UIKit.CREAM, 6))
		return
	_body.add_child(UIKit.label("Abba ki tapes: %d/%d mili. Map pe 'T' wali jagah dhoondo." % [tp.found_count(), tp.total()], 26, UIKit.CREAM, 6))
	for t: Dictionary in tp.tapes():
		var id := int(t["id"])
		var ok := GameState.has_flag("tape_%d" % id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		_body.add_child(row)
		var l := UIKit.label(("📼 Tape %d · %s" % [id, Registry.format_text(str(t.get("title", "")))]) if ok else ("📼 Tape %d · ???" % id), 26, Color.WHITE if ok else Color(0.6, 0.55, 0.5), 5)
		l.custom_minimum_size.x = 560
		row.add_child(l)
		if ok:
			row.add_child(UIKit.button("▶ Suno", func(): play_tape.emit(id)))
	var last := UIKit.label("📼 Tape %d · ???  (kahani mein milegi)" % tp.total(), 26, Color(0.6, 0.55, 0.5), 5)
	_body.add_child(last)
