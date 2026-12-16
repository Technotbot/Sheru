class_name ContactsApp
extends Control
## Phone Contacts app: shows Ammi and unlocked story allies, with Call and Chat actions.

const DESCRIPTIONS := {
	"ammi": "Ghar · Ammi",
	"gajju": "Taxi Stand · Chacha",
	"asha_tai": "Dadar · Chai ki taparee",
	"sandu": "Mahim · Dhaba & Garage",
	"chintu": "Chor Bazaar · Reel Creator",
	"raja": "Matunga · Gully Captain",
	"panther": "Crew · Kaala Panther",
}

const CALL_REPLIES := {
	"ammi": "Ammi: Beta khana time pe kha lena. Main theek hoon.",
	"gajju": "Gajju Chacha: Meter chalu rakh, beta! Stand pe milte hain.",
	"asha_tai": "Asha Tai: Chai garam hai, jab aana ho aa jana.",
	"sandu": "Sandu: Bhai! Engine check kar raha hoon, garage pe aa!",
	"chintu": "Chintu: Bhai naya reel idea hai! Jaldi mil!",
	"raja": "Raja Bhai: Matunga mein sab theek hai, sher.",
	"panther": "Kaala Panther: ...Bolo.",
}

var _phone: Node
var _list: VBoxContainer
var _status_lbl: Label

func open(phone: Node) -> void:
	_phone = phone
	theme = UIKit.theme()
	_build()
	_refresh()

func close() -> void:
	pass

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#101720")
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

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 8)
	margin.add_child(root_col)

	root_col.add_child(UIKit.label("Contacts", 24, UIKit.GOLD, 3))
	_status_lbl = UIKit.label("", 15, Color(0.75, 0.92, 0.75), 2)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_col.add_child(_status_lbl)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_col.add_child(sc)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	sc.add_child(_list)

func _refresh() -> void:
	for ch in _list.get_children():
		ch.queue_free()
	var ids: Array[String] = ["ammi"]
	for c: Variant in GameState.contacts:
		var cid: String = str(c)
		if not ids.has(cid):
			ids.append(cid)
	for cid: String in ids:
		_list.add_child(_contact_card(cid))

func _contact_card(cid: String) -> Control:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.19, 0.26, 0.95)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	vbox.add_child(top)

	var ch_data: Dictionary = Registry.character(cid)
	var swatch := ColorRect.new()
	swatch.color = Color(str(ch_data.get("clothes", "#4f8fa8")))
	swatch.custom_minimum_size = Vector2(14, 38)
	top.add_child(swatch)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	info.add_child(UIKit.label(Registry.char_name(cid), 18, UIKit.CREAM, 2))
	var desc: String = str(DESCRIPTIONS.get(cid, "Mumbai Contact"))
	info.add_child(UIKit.label(desc, 13, Color(0.75, 0.8, 0.85), 0))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var call_btn := UIKit.button("📞 Call", func(): _call_contact(cid))
	call_btn.custom_minimum_size = Vector2(130, 44)
	call_btn.focus_mode = Control.FOCUS_NONE
	call_btn.add_theme_font_size_override("font_size", 15)
	row.add_child(call_btn)

	var chat_btn := UIKit.button("💬 Chat", func():
		if _phone and _phone.has_method("open_app"):
			_phone.call("open_app", "chats", cid))
	chat_btn.custom_minimum_size = Vector2(130, 44)
	chat_btn.focus_mode = Control.FOCUS_NONE
	chat_btn.add_theme_font_size_override("font_size", 15)
	row.add_child(chat_btn)
	return panel

func _call_contact(cid: String) -> void:
	if _phone and _phone.has_method("play_ringtone"):
		_phone.call("play_ringtone")
	else:
		Audio.play("ui_click", null, -6.0)
	var line: String = Registry.format_text(str(CALL_REPLIES.get(cid, "%s: Abhi thoda busy hoon, baad mein baat karte hain." % Registry.char_name(cid))))
	if _status_lbl:
		_status_lbl.text = line
	Events.toast.emit("📞 " + line)
