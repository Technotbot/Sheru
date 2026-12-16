class_name RidesApp
extends Control
## Sawari (fictional) side-jobs app (v0.8): taxi, tiffin/parcel courier, and
## freight gigs wired to the existing Jobs autoload and data/jobs.json.

var _phone: Node
var _list_box: VBoxContainer
var _head_lbl: Label
var _active_lbl: Label
var _was_active := false
var _tick := 0.0

func open(phone: Node) -> void:
	_phone = phone
	_build()
	_refresh()

func close() -> void:
	pass

func _process(delta: float) -> void:
	if not visible:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		var has_act: bool = not Jobs.active.is_empty()
		if has_act != _was_active:
			_refresh()
		elif has_act and _active_lbl and is_instance_valid(_active_lbl):
			var stg: String = str(Jobs.active.get("stage", "pickup")).to_upper()
			var tleft: int = maxi(0, int(round(float(Jobs.active.get("time_left", 0.0)))))
			_active_lbl.text = "Stage: %s · Pay: ₹%d · Time: %ds\nDrop: %s" % [
				stg, int(Jobs.active.get("pay", 0)), tleft, str(Jobs.active.get("drop_label", "Mumbai"))
			]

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

	v.add_child(UIKit.label("🛺 SAWARI · SIDE JOBS", 20, UIKit.GOLD, 0))
	_head_lbl = UIKit.label("", 14, Color(0.84, 0.88, 0.92), 0)
	_head_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_head_lbl)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 9)
	sc.add_child(_list_box)

func _refresh() -> void:
	var daily_max: int = int(Registry.config.get("daily_bonus_jobs", 3))
	_head_lbl.text = "Aaj ke jobs: %d  ·  Daily +50%% bonus: %d/%d  ·  Cash: ₹%d" % [
		Jobs.done_today, mini(Jobs.done_today, daily_max), daily_max, Economy.wallet
	]
	for c in _list_box.get_children():
		c.queue_free()

	_active_lbl = null
	_was_active = not Jobs.active.is_empty()
	# Active job card
	if _was_active:
		var act: PanelContainer = _card(Color(0.24, 0.16, 0.08, 0.96))
		_list_box.add_child(act)
		var av := VBoxContainer.new()
		av.add_theme_constant_override("separation", 4)
		act.add_child(av)
		var jid: String = str(Jobs.active.get("id", "job"))
		var jinfo: Dictionary = Registry.jobs.get(jid, {})
		av.add_child(UIKit.label("ACTIVE: " + str(jinfo.get("name", jid)), 16, UIKit.GOLD, 0))
		var stg: String = str(Jobs.active.get("stage", "pickup")).to_upper()
		var tleft: int = maxi(0, int(round(float(Jobs.active.get("time_left", 0.0)))))
		_active_lbl = UIKit.label("Stage: %s · Pay: ₹%d · Time: %ds\nDrop: %s" % [
			stg, int(Jobs.active.get("pay", 0)), tleft, str(Jobs.active.get("drop_label", "Mumbai"))
		], 13, UIKit.CREAM, 0)
		_active_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		av.add_child(_active_lbl)
		var cancel_b := UIKit.button("✕ Cancel Kaam", func():
			Jobs.fail("Sawari app se cancel")
			_refresh())
		cancel_b.custom_minimum_size = Vector2(200, 38)
		cancel_b.focus_mode = Control.FOCUS_NONE
		av.add_child(cancel_b)

	# Viral bonus notice from GullyGram if unlocked
	if bool(GameState.evidence_flags.get("viral_job_unlocked", false)):
		var vb: PanelContainer = _card(Color(0.16, 0.12, 0.22, 0.95))
		_list_box.add_child(vb)
		var vl := UIKit.label("🔥 Viral Bonus Tip: " + str(GameState.evidence_flags.get("viral_job_text", "")), 13, UIKit.CREAM, 0)
		vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(vl)

	var w: Node = Missions.world
	var veh: Node = w.get("player").get("vehicle") as Node if (w and w.get("player")) else null
	var cur_cls: String = str(veh.get("class_id")) if veh else ""

	# Available job types from data/jobs.json
	for jid_v: Variant in Registry.jobs.keys():
		var jid: String = str(jid_v)
		var j: Dictionary = Registry.jobs[jid] as Dictionary
		var unlocked: bool = GameState.is_unlocked(str(j.get("unlock", "")))
		var classes: Array = j.get("vehicle_classes", [])
		var cls_names: PackedStringArray = PackedStringArray()
		for c_v: Variant in classes:
			cls_names.append(str(c_v))
		var matches_veh: bool = cur_cls != "" and classes.has(cur_cls)
		var rep: int = int(Jobs.repeat_count.get(jid, 0))
		var base_p: int = int(j.get("base_pay", 100))
		var km_p: int = int(j.get("pay_per_km", 60))

		var card: PanelContainer = _card(Color(0.11, 0.13, 0.17, 0.95) if unlocked else Color(0.08, 0.09, 0.11, 0.85))
		_list_box.add_child(card)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var title_s: String = str(j.get("name", jid)) + (" (Unlocked)" if unlocked else " 🔒 (Story se khulega)")
		vb.add_child(UIKit.label(title_s, 15, UIKit.GOLD if unlocked else Color(0.6, 0.62, 0.66), 0))
		var desc := UIKit.label("Pay: ₹%d + ₹%d/km · Gaadi: %s · Kiye: %d" % [
			base_p, km_p, ", ".join(cls_names), rep
		], 13, UIKit.CREAM, 0)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(desc)

		if unlocked:
			var start_b := UIKit.button("🚗 Start Kaam" if matches_veh else ("Baitho: " + ", ".join(cls_names)), func(): pass)
			start_b.custom_minimum_size = Vector2(280, 40)
			start_b.focus_mode = Control.FOCUS_NONE
			start_b.add_theme_font_size_override("font_size", 14)
			var cap_id := jid
			start_b.pressed.connect(func():
				if not Jobs.active.is_empty():
					Events.toast.emit("Pehle chal raha kaam khatam karo!")
					return
				if Missions.active_id != "":
					Events.toast.emit("Story mission chal raha hai!")
					return
				var ww: Node = Missions.world
				var vv: Node = ww.get("player").get("vehicle") as Node if (ww and ww.get("player")) else null
				if vv == null or not classes.has(str(vv.get("class_id"))):
					Events.toast.emit("Is kaam ke liye %s mein baitho!" % ", ".join(cls_names))
					return
				Jobs.start(cap_id)
				if _phone and _phone.has_method("close_phone"):
					_phone.call("close_phone"))
			vb.add_child(start_b)

func _card(bg: Color) -> PanelContainer:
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
