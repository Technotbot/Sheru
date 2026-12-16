class_name NewsApp
extends Control
## Mumbai Khabar (fictional) crime & street news app (v0.8): mission headlines
## from data/news.json plus live headlines generated from Wanted stars and
## Safed Panja gang turf victories in GameState.

var _phone: Node
var _news: Dictionary = {}
var _feed_box: VBoxContainer

func open(phone: Node) -> void:
	_phone = phone
	_news = Registry._read_json("res://data/news.json")
	_build()
	_refresh()

func close() -> void:
	pass

func _build() -> void:
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 8)
	add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pad.add_child(v)

	# Masthead
	var mast := PanelContainer.new()
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color(0.55, 0.1, 0.12, 0.96)
	msb.set_corner_radius_all(8)
	msb.content_margin_left = 10
	msb.content_margin_right = 10
	msb.content_margin_top = 8
	msb.content_margin_bottom = 8
	mast.add_theme_stylebox_override("panel", msb)
	v.add_child(mast)

	var mh := HBoxContainer.new()
	mast.add_child(mh)
	var title := UIKit.label("📰 MUMBAI KHABAR", 20, Color.WHITE, 0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mh.add_child(title)
	var live_b := UIKit.button("↻ Live", _refresh)
	live_b.custom_minimum_size = Vector2(72, 34)
	live_b.focus_mode = Control.FOCUS_NONE
	live_b.add_theme_font_size_override("font_size", 14)
	mh.add_child(live_b)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)

	_feed_box = VBoxContainer.new()
	_feed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed_box.add_theme_constant_override("separation", 9)
	sc.add_child(_feed_box)

func _refresh() -> void:
	for c in _feed_box.get_children():
		c.queue_free()

	_feed_box.add_child(UIKit.label("LIVE CITY ALERTS · DAY %d (%s)" % [Clock.day, Clock.clock_text()], 13, UIKit.GOLD, 0))

	# 1. Wanted Level live bulletin
	var w_key: String = str(clampi(Wanted.stars, 0, Wanted.MAX_STARS))
	var w_templates: Dictionary = _news.get("wanted_templates", {})
	var w_entry: Dictionary = w_templates.get(w_key, w_templates.get("0", {}))
	var w_col := Color(0.32, 0.1, 0.1, 0.96) if Wanted.stars > 0 else Color(0.11, 0.14, 0.19, 0.95)
	_add_story_card(
		"%s  (%d★ WANTED)" % [str(w_entry.get("beat", "POLICE BEAT")), Wanted.stars],
		str(w_entry.get("headline", "Sadkon par nigrani jaari")),
		str(w_entry.get("subhead", "")),
		w_col
	)

	# 2. Gang Turf live bulletin
	var won_names: Array[String] = []
	for tid_v: Variant in GameState.turf_owner.keys():
		var tid: String = str(tid_v)
		var orig: String = str(Registry.turfs.get(tid, {}).get("owner", ""))
		if str(GameState.turf_owner[tid]) == "safed_panja" and orig != "safed_panja":
			won_names.append(str(Registry.turfs.get(tid, {}).get("name", tid)))

	var turf_tmpls: Dictionary = _news.get("turf_templates", {})
	var t_entry: Dictionary
	if won_names.is_empty():
		t_entry = turf_tmpls.get("peace", {})
	elif won_names.size() == 1:
		t_entry = turf_tmpls.get("one_won", {})
	else:
		t_entry = turf_tmpls.get("multi_won", {})

	var latest_turf: String = won_names[won_names.size() - 1] if not won_names.is_empty() else "Mumbai"
	var t_head: String = str(t_entry.get("headline", "")).replace("{turf_name}", latest_turf.to_upper()).replace("{count}", str(won_names.size()))
	var t_sub: String = str(t_entry.get("subhead", "")).replace("{turf_name}", latest_turf).replace("{count}", str(won_names.size()))
	if not won_names.is_empty():
		t_sub += " (Kabza: " + ", ".join(won_names) + ")"
	_add_story_card(str(t_entry.get("beat", "GULLY MAP")), t_head, t_sub, Color(0.14, 0.13, 0.18, 0.95))

	# 3. Story / Crime Headlines keyed by completed mission
	_feed_box.add_child(UIKit.label("MUMBAI STORY BULLETIN", 13, UIKit.GOLD, 0))
	var m_pool: Dictionary = _news.get("missions", {})
	var shown := 0
	for i in range(GameState.completed_missions.size() - 1, -1, -1):
		var mid: String = str(GameState.completed_missions[i])
		if not m_pool.has(mid):
			continue
		var item: Dictionary = m_pool.get(mid, {})
		_add_story_card(
			"%s · %s" % [str(item.get("beat", "CRIME")), mid],
			str(item.get("headline", "")),
			str(item.get("subhead", "")),
			Color(0.11, 0.12, 0.15, 0.95)
		)
		shown += 1
	if shown == 0:
		var empty := UIKit.label("Abhi koi bada crime bulletin nahi. P0 / M01 khelte hi headlines aayengi!", 14, Color(0.75, 0.78, 0.84), 0)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_feed_box.add_child(empty)

func _add_story_card(beat: String, headline: String, subhead: String, bg: Color) -> void:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)
	_feed_box.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)
	vb.add_child(UIKit.label(beat, 12, Color(1.0, 0.65, 0.55), 0))
	var hl := UIKit.label(headline, 15, UIKit.CREAM, 0)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hl)
	if subhead != "":
		var sl := UIKit.label(subhead, 13, Color(0.8, 0.83, 0.88), 0)
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(sl)
