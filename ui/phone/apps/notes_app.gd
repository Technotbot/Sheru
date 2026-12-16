class_name NotesApp
extends Control
## SheruOS Notes app (v0.8): opens the existing TheoryBoard (ui/story_board.gd),
## shows unlocked clues from data/theory_board.json, and lists Abba's cassette
## tapes found with one-tap playback.

var _phone: Node

func open(phone: Node) -> void:
	_phone = phone
	_build()

func close() -> void:
	pass

func _world() -> Node:
	if _phone and _phone.get("world"):
		return _phone.get("world") as Node
	return Missions.world

func _build() -> void:
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 10)
	add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	v.add_child(UIKit.label("📝 Notes & Suraag", 22, UIKit.GOLD, 0))

	var board_btn := UIKit.button("📌 Theory Board Kholo (StoryBoard)", _open_story_board)
	board_btn.custom_minimum_size = Vector2(310, 50)
	board_btn.focus_mode = Control.FOCUS_NONE
	board_btn.add_theme_font_size_override("font_size", 16)
	v.add_child(board_btn)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	sc.add_child(list)

	# Abba's Tapes section
	var w := _world()
	var tapes_node: Node = w.get("tapes") as Node if w else null
	var tapes_json: Dictionary = Registry._read_json("res://data/tapes.json")
	var raw_tapes: Array = tapes_json.get("tapes", [])
	var found_tapes := 0
	for tv: Variant in raw_tapes:
		if typeof(tv) == TYPE_DICTIONARY and GameState.has_flag("tape_%d" % int((tv as Dictionary).get("id", 0))):
			found_tapes += 1
	list.add_child(UIKit.label("ABBA KE TAPES (%d / %d)" % [found_tapes, raw_tapes.size()], 14, UIKit.GOLD, 0))

	if raw_tapes.is_empty():
		list.add_child(UIKit.label("Koi tape data nahi.", 14, Color(0.7, 0.72, 0.76), 0))
	else:
		for tv: Variant in raw_tapes:
			if typeof(tv) != TYPE_DICTIONARY:
				continue
			var t: Dictionary = tv as Dictionary
			var tid: int = int(t.get("id", 0))
			var has_it: bool = GameState.has_flag("tape_%d" % tid)
			var card := PanelContainer.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.14, 0.13, 0.17, 0.94) if has_it else Color(0.09, 0.09, 0.12, 0.8)
			sb.set_corner_radius_all(8)
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			sb.content_margin_top = 8
			sb.content_margin_bottom = 8
			card.add_theme_stylebox_override("panel", sb)
			list.add_child(card)

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			card.add_child(row)

			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(info)
			var title_txt: String = ("📼 Tape %d: %s" % [tid, str(t.get("title", ""))]) if has_it else ("🔒 Tape %d (%s)" % [tid, str(t.get("clue", "Mumbai mein kahi"))])
			var tl := UIKit.label(title_txt, 14, UIKit.CREAM if has_it else Color(0.55, 0.56, 0.6), 0)
			tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(tl)

			if has_it and tapes_node:
				var cap_id := tid
				var play_b := UIKit.button("▶", func():
					if _phone and _phone.has_method("close_phone"):
						_phone.call("close_phone")
					tapes_node.call("play", cap_id))
				play_b.custom_minimum_size = Vector2(46, 42)
				play_b.focus_mode = Control.FOCUS_NONE
				row.add_child(play_b)

	# Story Clues section
	var tb: Dictionary = Registry._read_json("res://data/theory_board.json")
	var clues: Array = tb.get("clues", [])
	var unlocked_clues: Array[Dictionary] = []
	for cv: Variant in clues:
		if typeof(cv) == TYPE_DICTIONARY and GameState.has_flag(str((cv as Dictionary).get("flag", ""))):
			unlocked_clues.append(cv as Dictionary)

	list.add_child(UIKit.label("SURAAG / CLUES (%d / %d)" % [unlocked_clues.size(), clues.size()], 14, UIKit.GOLD, 0))
	if unlocked_clues.is_empty():
		var hint := UIKit.label("Abhi koi suraag nahi. Missions khelo aur Camera se photos lo!", 14, Color(0.7, 0.72, 0.76), 0)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(hint)
	else:
		for c: Dictionary in unlocked_clues:
			var cp := PanelContainer.new()
			var csb := StyleBoxFlat.new()
			csb.bg_color = Color(0.12, 0.14, 0.18, 0.92)
			csb.set_corner_radius_all(8)
			csb.content_margin_left = 10
			csb.content_margin_right = 10
			csb.content_margin_top = 8
			csb.content_margin_bottom = 8
			cp.add_theme_stylebox_override("panel", csb)
			list.add_child(cp)

			var cvb := VBoxContainer.new()
			cvb.add_theme_constant_override("separation", 3)
			cp.add_child(cvb)
			cvb.add_child(UIKit.label("• " + str(c.get("title", "")), 15, UIKit.GOLD, 0))
			var body := UIKit.label(Registry.format_text(str(c.get("text", ""))), 14, UIKit.CREAM, 0)
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cvb.add_child(body)

func _open_story_board() -> void:
	var w := _world()
	if w == null or w.get("hud") == null:
		return
	var hud: Node = w.get("hud") as Node
	var cl := CanvasLayer.new()
	cl.layer = 50
	cl.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(cl)

	var sbd := StoryBoard.new()
	sbd.theme = UIKit.theme()
	cl.add_child(sbd)
	sbd.open(w)
	sbd.tree_exited.connect(func():
		if is_instance_valid(cl):
			cl.queue_free())
	sbd.play_tape.connect(func(id: int):
		if is_instance_valid(sbd):
			sbd.queue_free()
		if _phone and _phone.has_method("close_phone"):
			_phone.call("close_phone")
		var tapes_node: Node = w.get("tapes") as Node
		if tapes_node:
			tapes_node.call("play", id))
