class_name SettingsApp
extends Control
## SheruOS Phone Settings app (v0.8): 4 wallpaper colours and 4 ringtones
## saved in GameState.evidence_flags via PhoneUI helpers.

var _phone: Node
var _wp_buttons: Dictionary = {}
var _rt_buttons: Dictionary = {}

func open(phone: Node) -> void:
	_phone = phone
	_build()
	_refresh()

func close() -> void:
	pass

func _build() -> void:
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 10)
	add_child(pad)

	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pad.add_child(sc)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	sc.add_child(v)

	v.add_child(UIKit.label("⚙ Phone Settings", 22, UIKit.GOLD, 0))
	v.add_child(UIKit.label("WALLPAPER (4 RANG)", 14, UIKit.GOLD, 0))

	var wgrid := GridContainer.new()
	wgrid.columns = 2
	wgrid.add_theme_constant_override("h_separation", 8)
	wgrid.add_theme_constant_override("v_separation", 8)
	v.add_child(wgrid)

	var wps: Array = PhoneUI.WALLPAPERS
	for wp_v: Variant in wps:
		var wp: Dictionary = wp_v as Dictionary
		var wid: String = str(wp.get("id", ""))
		var b := UIKit.button(str(wp.get("name", wid)), func():
			if _phone and _phone.has_method("set_wallpaper_id"):
				_phone.call("set_wallpaper_id", wid)
			_refresh()
			Events.toast.emit("🎨 Wallpaper badal gaya!"))
		b.custom_minimum_size = Vector2(154, 54)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		wgrid.add_child(b)
		_wp_buttons[wid] = b

	v.add_child(UIKit.label("RINGTONE (4 DHUN)", 14, UIKit.GOLD, 0))
	var rts: Array = PhoneUI.RINGTONES
	for rt_v: Variant in rts:
		var rt: Dictionary = rt_v as Dictionary
		var rid: String = str(rt.get("id", ""))
		var b := UIKit.button(str(rt.get("name", rid)), func():
			if _phone and _phone.has_method("set_ringtone_id"):
				_phone.call("set_ringtone_id", rid)
			if _phone and _phone.has_method("play_ringtone"):
				_phone.call("play_ringtone")
			_refresh())
		b.custom_minimum_size = Vector2(316, 48)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 16)
		v.add_child(b)
		_rt_buttons[rid] = b

	var foot := UIKit.label("Wallpaper aur ringtone Game Save mein mehfooz rehte hain.", 14, Color(0.68, 0.72, 0.78), 0)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(foot)

func _refresh() -> void:
	var cur_wp: String = str(_phone.call("wallpaper_id")) if (_phone and _phone.has_method("wallpaper_id")) else "night"
	var cur_rt: String = str(_phone.call("ringtone_id")) if (_phone and _phone.has_method("ringtone_id")) else "classic"

	for wp_v: Variant in PhoneUI.WALLPAPERS:
		var wp: Dictionary = wp_v as Dictionary
		var wid: String = str(wp.get("id", ""))
		var b: Button = _wp_buttons.get(wid) as Button
		if b:
			var nm: String = str(wp.get("name", wid))
			b.text = ("✓ " + nm) if wid == cur_wp else nm
			var col := Color(str(wp.get("color", "#121826")))
			b.modulate = col.lightened(0.65) if wid == cur_wp else col.lightened(0.35)

	for rt_v: Variant in PhoneUI.RINGTONES:
		var rt: Dictionary = rt_v as Dictionary
		var rid: String = str(rt.get("id", ""))
		var b: Button = _rt_buttons.get(rid) as Button
		if b:
			var nm: String = str(rt.get("name", rid))
			b.text = ("🔊 " + nm + " ✓") if rid == cur_rt else ("🔔 " + nm)
			b.modulate = Color(1.0, 0.92, 0.65) if rid == cur_rt else Color.WHITE
