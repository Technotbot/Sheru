class_name ChatsApp
extends Control
## Phone Chats app: mission-unlocked SMS/chat threads from Ammi, allies, and rival gangs.

var _phone: Node
var _title_lbl: Label
var _list: VBoxContainer
var _active_sender := ""

func open(phone: Node) -> void:
	_phone = phone
	theme = UIKit.theme()
	_build()
	var ctx: Variant = null
	if _phone and _phone.has_method("consume_context"):
		ctx = _phone.call("consume_context")
	if typeof(ctx) == TYPE_STRING and str(ctx) != "":
		_open_thread(str(ctx))
	else:
		_show_threads()

func close() -> void:
	pass

func on_back() -> bool:
	if _active_sender != "":
		_active_sender = ""
		_show_threads()
		return true
	return false

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#0e1a18")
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
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	_title_lbl = UIKit.label("Chats", 24, UIKit.GOLD, 3)
	col.add_child(_title_lbl)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	sc.add_child(_list)

func _clear() -> void:
	for ch in _list.get_children():
		ch.queue_free()

func _messages() -> Array:
	if _phone and _phone.has_method("unlocked_messages"):
		var res: Variant = _phone.call("unlocked_messages")
		if typeof(res) == TYPE_ARRAY:
			return res as Array
	return []

func _is_read(msg_id: String) -> bool:
	if _phone and _phone.has_method("is_message_read"):
		return bool(_phone.call("is_message_read", msg_id))
	return false

func _show_threads() -> void:
	_clear()
	_active_sender = ""
	_title_lbl.text = "Chats"
	var msgs: Array = _messages()
	if msgs.is_empty():
		var empty := UIKit.label("Abhi koi message nahi hai.\nMissions poore karo — Ammi aur dost yahin text karenge.", 16, Color(0.8, 0.85, 0.82), 2)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(empty)
		return

	var order: Array[String] = []
	var grouped: Dictionary = {}   # sender -> Array[Dictionary]
	var unread_by_sender: Dictionary = {}
	for i in range(msgs.size() - 1, -1, -1):
		var msg: Dictionary = msgs[i] as Dictionary
		var sender: String = str(msg.get("sender", "unknown"))
		if not grouped.has(sender):
			grouped[sender] = []
			order.append(sender)
			unread_by_sender[sender] = 0
		(grouped[sender] as Array).append(msg)
		if not _is_read(str(msg.get("id", ""))):
			unread_by_sender[sender] = int(unread_by_sender[sender]) + 1

	for sender: String in order:
		var thread_msgs: Array = grouped[sender] as Array
		var latest: Dictionary = thread_msgs[0] as Dictionary
		var unread: int = int(unread_by_sender.get(sender, 0))
		_list.add_child(_thread_button(sender, latest, unread))

func _thread_button(sender: String, latest: Dictionary, unread: int) -> Control:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(310, 74)
	btn.focus_mode = Control.FOCUS_NONE
	var tag: String = str(latest.get("tag", ""))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#2b171b") if tag == "dhamki" else Color("#142622")
	sb.border_color = Color("#e05555") if unread > 0 and tag == "dhamki" else (UIKit.GOLD if unread > 0 else Color(0.3, 0.4, 0.38, 0.6))
	sb.set_border_width_all(2 if unread > 0 else 1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = sb.bg_color.lightened(0.12)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sbh)
	btn.add_theme_stylebox_override("pressed", sbh)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	btn.add_child(vb)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)
	var disp: String = str(latest.get("name", "")) if str(latest.get("name", "")) != "" else Registry.char_name(sender)
	if tag == "dhamki":
		disp += "  ⚠"
	var nl := UIKit.label(disp, 17, UIKit.speaker_color(sender), 2)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(nl)
	if unread > 0:
		var ul := UIKit.label("● %d new" % unread, 13, Color("#ff6b6b") if tag == "dhamki" else UIKit.GOLD, 1)
		ul.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(ul)

	var preview: String = Registry.format_text(str(latest.get("text", "")))
	if preview.length() > 48:
		preview = preview.substr(0, 45) + "..."
	var pl := UIKit.label(preview, 14, Color(0.85, 0.9, 0.88), 0)
	pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(pl)

	btn.pressed.connect(func():
		Audio.play("ui_click", null, -8.0)
		_open_thread(sender))
	return btn

func _open_thread(sender: String) -> void:
	_clear()
	_active_sender = sender
	if _phone and _phone.has_method("mark_sender_read"):
		_phone.call("mark_sender_read", sender)
	var msgs: Array = []
	var disp: String = Registry.char_name(sender)
	for msg_v: Variant in _messages():
		var msg: Dictionary = msg_v as Dictionary
		if str(msg.get("sender", "")) == sender:
			msgs.append(msg)
			if str(msg.get("name", "")) != "":
				disp = str(msg["name"])
	_title_lbl.text = "◀  " + disp

	var back_row := UIKit.button("◀ Sab Chats", func(): _show_threads())
	back_row.custom_minimum_size = Vector2(180, 42)
	back_row.focus_mode = Control.FOCUS_NONE
	back_row.add_theme_font_size_override("font_size", 15)
	_list.add_child(back_row)

	if msgs.is_empty():
		_list.add_child(UIKit.label("Abhi %s ka koi message nahi aaya." % disp, 16, Color(0.8, 0.85, 0.82), 2))
		return

	for msg_v: Variant in msgs:
		var msg: Dictionary = msg_v as Dictionary
		var card := PanelContainer.new()
		var tag: String = str(msg.get("tag", ""))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#34181e") if tag == "dhamki" else (Color("#241b30") if tag == "raaz" else Color("#18302a"))
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		card.add_theme_stylebox_override("panel", sb)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)
		var meta := UIKit.label(str(msg.get("mission_id", "")) + (" · DHAMKI" if tag == "dhamki" else ""), 12, Color(0.75, 0.82, 0.78), 0)
		cv.add_child(meta)
		var txt := UIKit.label(Registry.format_text(str(msg.get("text", ""))), 16, UIKit.CREAM, 1)
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.custom_minimum_size = Vector2(280, 0)
		cv.add_child(txt)
		_list.add_child(card)
