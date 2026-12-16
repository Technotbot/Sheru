class_name GramApp
extends Control
## GullyGram (fictional) social app (v0.8): Sheru's separate follower profile
## (@sheru_official, independent of Chintu's channel), live trend tags reacting to
## Wanted stars / gang wars / Sitara Mall visit, mission-driven feed with Roman
## Hindi comments, and data-driven Reels with cooldown + daily cap.

const REEL_DURATION_SEC := 45.0
const REEL_COOLDOWN_SEC := 30.0
const MAX_REELS_PER_DAY := 3
const MAX_REEL_HISTORY := 10

var _phone: Node
var _follower_lbl: Label
var _stats_lbl: Label
var _trends_box: HBoxContainer
var _feed_box: VBoxContainer
var _scroll: ScrollContainer
var _tick := 0.0
var _social: Dictionary = {}

static func _load_social() -> Dictionary:
	return Registry._read_json("res://data/social.json")

static func post_reel(kind: String) -> Dictionary:
	var data: Dictionary = _load_social()
	var reels_cfg: Dictionary = data.get("reels", {})
	var k: String = kind if reels_cfg.has(kind) else "default"
	var tmpl: Dictionary = reels_cfg.get(k, reels_cfg.get("default", {}))

	var now: float = Time.get_unix_time_from_system()
	var last_post: float = float(GameState.evidence_flags.get("gram_last_post_unix", 0.0))
	if last_post > 0.0 and now - last_post < REEL_COOLDOWN_SEC:
		var rem: int = maxi(1, int(ceil(REEL_COOLDOWN_SEC - (now - last_post))))
		Events.toast.emit("⏳ %ds ruko naya reel daalne ke liye!" % rem)
		return {}

	var today: int = Clock.day if Clock != null else 1
	var daily_v: Variant = GameState.evidence_flags.get("gram_daily", {})
	var daily_day: int = today
	var daily_count: int = 0
	if typeof(daily_v) == TYPE_DICTIONARY:
		var dd: Dictionary = daily_v as Dictionary
		if int(dd.get("day", -1)) == today:
			daily_day = today
			daily_count = int(dd.get("count", 0))
	if daily_count >= MAX_REELS_PER_DAY:
		Events.toast.emit("📅 Aaj ke %d reels ho gaye! Kal phir daalna." % MAX_REELS_PER_DAY)
		return {}

	var existing_v: Variant = GameState.evidence_flags.get("gram_reels", [])
	var list: Array = []
	if typeof(existing_v) == TYPE_ARRAY:
		list = (existing_v as Array).duplicate(true)

	for r_v: Variant in list:
		if typeof(r_v) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = r_v as Dictionary
		if str(r.get("kind", "")) == k and not bool(r.get("finished", false)):
			var created_t: float = float(r.get("created_unix", now))
			if now - created_t < REEL_DURATION_SEC:
				Events.toast.emit("⏳ Yeh %s reel abhi live climb ho raha hai!" % str(r.get("label", k)))
				return {}

	var seq: int = int(GameState.evidence_flags.get("gram_reel_seq", list.size())) + 1
	GameState.evidence_flags["gram_reel_seq"] = seq
	var base_v: int = int(tmpl.get("base_views", 2000))
	var target_v: int = int(tmpl.get("target_views", 120000))
	var fgain: int = int(tmpl.get("follower_gain", 1500))
	var entry := {
		"id": "reel_%d_%s" % [seq, k],
		"kind": k,
		"label": str(tmpl.get("label", "Street Reel")),
		"caption": str(tmpl.get("caption", "Sheru Bhai live!")),
		"base_views": base_v,
		"target_views": target_v,
		"views": base_v,
		"follower_gain": fgain,
		"applied_gain": 0,
		"finished": false,
		"created_unix": now,
		"viral_text": str(tmpl.get("viral_text", "1 Lakh+ views! Sheru ka clip poori galli mein viral!")),
		"viral_sent": false,
	}
	list.append(entry)
	while list.size() > MAX_REEL_HISTORY:
		list.pop_front()
	GameState.evidence_flags["gram_reels"] = list
	GameState.evidence_flags["gram_last_post_unix"] = now
	GameState.evidence_flags["gram_daily"] = {"day": daily_day, "count": daily_count + 1}
	_sync_reels_progress()
	Events.reel_posted.emit(k, base_v)
	Events.toast.emit("🎬 Reel post hua: %s" % str(entry["label"]))
	return entry

static func _current_followers() -> int:
	## Sheru's own @sheru_official reel followers — stored as one int, separate from Chintu's HUD channel.
	return int(GameState.evidence_flags.get("gram_followers", 0))

static func _add_followers(delta_n: int) -> int:
	if delta_n <= 0:
		return _current_followers()
	var nb: int = _current_followers() + delta_n
	GameState.evidence_flags["gram_followers"] = nb
	return nb

static func _sync_reels_progress() -> Array:
	var raw_v: Variant = GameState.evidence_flags.get("gram_reels", [])
	if typeof(raw_v) != TYPE_ARRAY:
		return []
	var list: Array = raw_v as Array
	var now: float = Time.get_unix_time_from_system()
	var changed := false
	for i in list.size():
		if typeof(list[i]) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = list[i] as Dictionary
		var created: float = float(r.get("created_unix", now))
		var elapsed: float = maxf(0.0, now - created)
		# Smooth rise over REEL_DURATION_SEC (45s); award follower gain once on finish.
		var t: float = clampf(elapsed / REEL_DURATION_SEC, 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
		var base_v: int = int(r.get("base_views", 2000))
		var target_v: int = int(r.get("target_views", 120000))
		var cur_v: int = int(round(lerpf(float(base_v), float(target_v), ease_t)))
		if cur_v != int(r.get("views", 0)):
			r["views"] = cur_v
			changed = true
		if t >= 1.0 and not bool(r.get("finished", false)):
			r["finished"] = true
			var full_gain: int = int(r.get("follower_gain", 1500))
			var app_gain: int = int(r.get("applied_gain", 0))
			if full_gain > app_gain:
				_add_followers(full_gain - app_gain)
				r["applied_gain"] = full_gain
			changed = true
		if cur_v >= 100000 and not bool(r.get("viral_sent", false)):
			r["viral_sent"] = true
			GameState.evidence_flags["viral_reel_unlocked"] = true
			var vtxt: String = str(r.get("viral_text", "1 Lakh+ views! Clip Mumbai mein trending!"))
			GameState.evidence_flags["viral_reel_text"] = vtxt
			changed = true
			Events.toast.emit("🔥 1 LAKH+ VIEWS! %s" % vtxt)
	if changed:
		GameState.evidence_flags["gram_reels"] = list
	return list

func open(phone: Node) -> void:
	_phone = phone
	_social = _load_social()
	_check_mall_proximity()
	_sync_reels_progress()
	_build()
	_refresh()

func close() -> void:
	pass

func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.5
		_check_mall_proximity()
		var before: int = _current_followers()
		var list: Array = _sync_reels_progress()
		if not list.is_empty() or _current_followers() != before:
			_refresh_header()
			_refresh_reel_cards()

func _check_mall_proximity() -> void:
	var w: Node = Missions.world
	if w == null or w.get("player") == null:
		return
	var pos: Vector3 = (w.get("player") as Node3D).global_position
	var mall_d: Dictionary = Registry.shops_data.get("stores", {}).get("sitara_mall", {})
	var door: Array = mall_d.get("door", [1212, -5400])
	if door.size() >= 2:
		var md: float = Vector2(pos.x - float(door[0]), pos.z - float(door[1])).length()
		if md < 45.0:
			GameState.evidence_flags["visited_sitara_mall"] = true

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

	# Profile Header
	var prof := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.18, 0.1, 0.16, 0.96)
	psb.set_corner_radius_all(10)
	psb.content_margin_left = 10
	psb.content_margin_right = 10
	psb.content_margin_top = 8
	psb.content_margin_bottom = 8
	prof.add_theme_stylebox_override("panel", psb)
	v.add_child(prof)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 2)
	prof.add_child(pv)
	var ph := HBoxContainer.new()
	pv.add_child(ph)
	var handle := UIKit.label("📸 @sheru_official", 18, UIKit.GOLD, 0)
	handle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(handle)
	_follower_lbl = UIKit.label("0 followers", 16, Color(0.62, 1.0, 0.72), 0)
	ph.add_child(_follower_lbl)
	_stats_lbl = UIKit.label("", 13, Color(0.84, 0.86, 0.9), 0)
	pv.add_child(_stats_lbl)

	# Post Reel action bar
	var reel_row := HBoxContainer.new()
	reel_row.add_theme_constant_override("separation", 6)
	v.add_child(reel_row)
	for pair: Array in [["🥊 Fight Reel", "fight"], ["🚗 Stunt Reel", "stunt"], ["😎 Chashma", "chashma"]]:
		var lbl: String = str(pair[0])
		var kind: String = str(pair[1])
		var rb := UIKit.button(lbl, func():
			GramApp.post_reel(kind)
			_refresh())
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.custom_minimum_size = Vector2(96, 40)
		rb.focus_mode = Control.FOCUS_NONE
		rb.add_theme_font_size_override("font_size", 13)
		reel_row.add_child(rb)

	# Trending strip
	_trends_box = HBoxContainer.new()
	_trends_box.add_theme_constant_override("separation", 6)
	var tsc := ScrollContainer.new()
	tsc.custom_minimum_size = Vector2(332, 34)
	tsc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tsc.add_child(_trends_box)
	v.add_child(tsc)

	# Feed Scroll
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)

	_feed_box = VBoxContainer.new()
	_feed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed_box.add_theme_constant_override("separation", 10)
	_scroll.add_child(_feed_box)

func _refresh() -> void:
	_refresh_header()
	_refresh_trends()
	_refresh_feed()

func _refresh_header() -> void:
	var f: int = _current_followers()
	_follower_lbl.text = _fmt_num(f) + " followers"
	var reels_v: Variant = GameState.evidence_flags.get("gram_reels", [])
	var rcount: int = (reels_v as Array).size() if typeof(reels_v) == TYPE_ARRAY else 0
	var posts_done: int = GameState.completed_missions.size()
	_stats_lbl.text = "Sheru Bhai • %d posts • %d reels • ₹47 -> Legend" % [posts_done, rcount]

func _refresh_trends() -> void:
	for c in _trends_box.get_children():
		c.queue_free()
	var trends: Dictionary = _social.get("trends", {})
	var tags: Array = []
	if _won_turfs_count() > 0 and trends.has("gang_war_won"):
		tags.append(trends["gang_war_won"])
	if _visited_mall() and trends.has("mall_visit"):
		tags.append(trends["mall_visit"])
	if Wanted.stars > 0 and trends.has("wanted_high"):
		var wt: Dictionary = (trends["wanted_high"] as Dictionary).duplicate()
		wt["tag"] = "%s (%d★)" % [str(wt.get("tag", "#Alert")), Wanted.stars]
		tags.append(wt)
	for base_v: Variant in trends.get("base", []):
		tags.append(base_v)

	for tv: Variant in tags:
		if typeof(tv) != TYPE_DICTIONARY:
			continue
		var td: Dictionary = tv as Dictionary
		var tag_s: String = str(td.get("tag", "#Mumbai"))
		var sub_s: String = str(td.get("sub", ""))
		var b := UIKit.button(tag_s, func(): Events.toast.emit(tag_s + ": " + sub_s))
		b.custom_minimum_size = Vector2(0, 30)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)
		_trends_box.add_child(b)

func _refresh_feed() -> void:
	for c in _feed_box.get_children():
		c.queue_free()

	# Viral milestone banner if unlocked
	if bool(GameState.evidence_flags.get("viral_reel_unlocked", false)):
		var vb := _card_panel(Color(0.24, 0.16, 0.08, 0.96))
		_feed_box.add_child(vb)
		var vcol := VBoxContainer.new()
		vcol.add_theme_constant_override("separation", 4)
		vb.add_child(vcol)
		vcol.add_child(UIKit.label("🔥 VIRAL REEL (1L+ VIEWS)!", 15, UIKit.GOLD, 0))
		var vmsg := UIKit.label(str(GameState.evidence_flags.get("viral_reel_text", "")), 14, UIKit.CREAM, 0)
		vmsg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vcol.add_child(vmsg)

	# Player-posted Reels (newest first)
	var reels_v: Variant = GameState.evidence_flags.get("gram_reels", [])
	if typeof(reels_v) == TYPE_ARRAY:
		var reels: Array = reels_v as Array
		for i in range(reels.size() - 1, -1, -1):
			if typeof(reels[i]) != TYPE_DICTIONARY:
				continue
			var r: Dictionary = reels[i] as Dictionary
			var rc := _card_panel(Color(0.16, 0.12, 0.2, 0.95))
			rc.set_meta("reel_id", str(r.get("id", "")))
			_feed_box.add_child(rc)
			var rv := VBoxContainer.new()
			rv.add_theme_constant_override("separation", 4)
			rc.add_child(rv)
			var top := UIKit.label("🎬 @sheru_official · " + str(r.get("label", "Reel")), 15, UIKit.GOLD, 0)
			rv.add_child(top)
			var cap := UIKit.label(str(r.get("caption", "")), 14, UIKit.CREAM, 0)
			cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rv.add_child(cap)
			var views_n: int = int(r.get("views", 0))
			var viral_mark: String = "  🔥 VIRAL (1L+)" if views_n >= 100000 else "  📈 Climbing..."
			var vl := UIKit.label("👁 %s views · +%d followers%s" % [_fmt_num(views_n), int(r.get("applied_gain", 0)), viral_mark], 13, Color(0.65, 0.95, 0.72), 0)
			vl.name = "ViewsLabel"
			rv.add_child(vl)

	# Story Posts (completed missions, newest first)
	var posts: Dictionary = _social.get("posts", {})
	var ids: Array[String] = []
	for mid_v: Variant in GameState.completed_missions:
		var mid: String = str(mid_v)
		if posts.has(mid):
			ids.append(mid)
	if ids.is_empty():
		var intro := UIKit.label("Missions poore karte jao — har story moment yahan viral hoga! Upar 'Post Reel' bhi try karo.", 14, Color(0.75, 0.78, 0.84), 0)
		intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_feed_box.add_child(intro)
		return

	var liked_map: Dictionary = {}
	var raw_liked: Variant = GameState.evidence_flags.get("gram_liked", {})
	if typeof(raw_liked) == TYPE_DICTIONARY:
		liked_map = raw_liked as Dictionary

	for i in range(ids.size() - 1, -1, -1):
		var mid: String = ids[i]
		var post: Dictionary = posts.get(mid, {})
		var pid: String = str(post.get("id", mid))
		var pcard := _card_panel(Color(0.11, 0.12, 0.16, 0.95))
		_feed_box.add_child(pcard)

		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 5)
		pcard.add_child(pv)

		pv.add_child(UIKit.label("%s (%s)" % [str(post.get("author", "")), str(post.get("handle", ""))], 14, UIKit.GOLD, 0))
		var loc := UIKit.label("📍 " + str(post.get("location", "Mumbai")) + " · " + mid, 12, Color(0.65, 0.7, 0.78), 0)
		pv.add_child(loc)

		var cap := UIKit.label(str(post.get("caption", "")), 14, UIKit.CREAM, 0)
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pv.add_child(cap)

		var likes_base: int = int(post.get("likes", 100))
		var is_liked: bool = bool(liked_map.get(pid, false))
		var like_b := UIKit.button(("❤️ %s" if is_liked else "🤍 %s") % _fmt_num(likes_base + (1 if is_liked else 0)), func(): pass)
		like_b.pressed.connect(func():
			var lm: Dictionary = {}
			var cur_v: Variant = GameState.evidence_flags.get("gram_liked", {})
			if typeof(cur_v) == TYPE_DICTIONARY:
				lm = (cur_v as Dictionary).duplicate()
			var now_liked: bool = not bool(lm.get(pid, false))
			lm[pid] = now_liked
			GameState.evidence_flags["gram_liked"] = lm
			like_b.text = ("❤️ %s" if now_liked else "🤍 %s") % _fmt_num(likes_base + (1 if now_liked else 0)))
		like_b.custom_minimum_size = Vector2(110, 32)
		like_b.focus_mode = Control.FOCUS_NONE
		like_b.add_theme_font_size_override("font_size", 13)
		pv.add_child(like_b)

		var comments: Array = post.get("comments", [])
		for cv: Variant in comments:
			if typeof(cv) != TYPE_DICTIONARY:
				continue
			var cm: Dictionary = cv as Dictionary
			var cl := UIKit.label("%s: %s" % [str(cm.get("user", "@fan")), str(cm.get("text", ""))], 13, Color(0.84, 0.87, 0.92), 0)
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pv.add_child(cl)

func _refresh_reel_cards() -> void:
	var reels_v: Variant = GameState.evidence_flags.get("gram_reels", [])
	if typeof(reels_v) != TYPE_ARRAY:
		return
	var by_id: Dictionary = {}
	for rv: Variant in (reels_v as Array):
		if typeof(rv) == TYPE_DICTIONARY:
			var r: Dictionary = rv as Dictionary
			by_id[str(r.get("id", ""))] = r
	for c in _feed_box.get_children():
		if not c.has_meta("reel_id"):
			continue
		var rid: String = str(c.get_meta("reel_id"))
		if not by_id.has(rid):
			continue
		var rd: Dictionary = by_id[rid] as Dictionary
		var vl: Label = c.find_child("ViewsLabel", true, false) as Label
		if vl:
			var views_n: int = int(rd.get("views", 0))
			var viral_mark: String = "  🔥 VIRAL (1L+)" if views_n >= 100000 else "  📈 Climbing..."
			vl.text = "👁 %s views · +%d followers%s" % [_fmt_num(views_n), int(rd.get("applied_gain", 0)), viral_mark]

func _won_turfs_count() -> int:
	var n := 0
	for tid_v: Variant in GameState.turf_owner.keys():
		var tid: String = str(tid_v)
		var orig: String = str(Registry.turfs.get(tid, {}).get("owner", ""))
		if str(GameState.turf_owner[tid]) == "safed_panja" and orig != "safed_panja":
			n += 1
	return n

func _visited_mall() -> bool:
	if GameState.has_flag("mall_visited") or bool(GameState.evidence_flags.get("visited_sitara_mall", false)):
		return true
	for f: Variant in GameState.flags.keys():
		if str(f).begins_with("storeline_sitara_mall"):
			return true
	return false

func _card_panel(bg: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	return p

func _fmt_num(n: int) -> String:
	if n >= 1000000:
		return "%.1fM" % (n / 1000000.0)
	if n >= 100000:
		return "%.1fL" % (n / 100000.0)
	if n >= 1000:
		return "%.1fK" % (n / 1000.0)
	return str(n)
