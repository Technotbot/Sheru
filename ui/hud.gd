class_name HUD
extends CanvasLayer
## Everything on screen during play: money, stars, health, minimap, objective,
## subtitles, cinematic bars, title cards, the "TADBAN!" mission-passed screen,
## fail/retry panel, boli choices, mini-game meters, toasts and touch controls.

signal choice_made(index: int)

var world: Node
var root: Control
var cash_l: Label
var stars_l: Label
var report_l: Label
var health_bar: ProgressBar
var clock_l: Label
var zone_l: Label
var objective_l: Label
var timer_l: Label
var prompt_l: Label
var hint_l: Label
var followers_l: Label
var sub_panel: PanelContainer
var sub_name: Label
var sub_text: Label
var bar_top: ColorRect
var bar_bot: ColorRect
var fade_rect: ColorRect
var title_box: VBoxContainer
var title_l: Label
var title_sub: Label
var big_l: Label
var big_sub: Label
var toast_box: VBoxContainer
var minimap: Minimap
var world_map: WorldMap
var hud_items: Control
var skip_btn: Button
var banner: VBoxContainer
var meter: ProgressBar
var meter_l: Label
var timing: Control
var choice_box: VBoxContainer
var touch: Control
var speed_l: Label
var _tap := false
var sub_sb: StyleBoxFlat
var fps_l: Label
var cb_layer: CanvasLayer
var cb_rect: ColorRect
var _hud_on := true
var skip_line_btn: Button
var _line_skip := false
const SUB_SIZES := {"small": 24, "medium": 30, "large": 37, "xl": 46}
var tadban_on := false   # mission-passed card on screen: the next mission waits for it
var _letterbox_on := false
var _cash_shown := 0.0
var phone: PhoneUI
var phone_btn: Button
var tutorial: TutorialOverlay
var boli_panel: PanelContainer
var _boli_lot_l: Label
var _boli_rival_l: Label
var _boli_scale_l: Label
var _boli_status_l: Label

func setup(w: Node) -> void:
	world = w
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.theme()
	add_child(root)
	_build()
	var phone_layer := CanvasLayer.new()
	phone_layer.name = "PhoneLayer"
	phone_layer.layer = 25
	add_child(phone_layer)
	phone = PhoneUI.new()
	phone_layer.add_child(phone)
	phone.setup(w)
	tutorial = TutorialOverlay.new()
	hud_items.add_child(tutorial)
	tutorial.setup(w)
	Events.cash_changed.connect(func(_w, _d, _r): pass)
	Events.wanted_changed.connect(_on_wanted)
	Events.witness_reporting.connect(_on_witness_reporting)
	Events.toast.connect(toast)
	Events.prompt.connect(func(t): prompt_l.text = t)
	_on_wanted(Wanted.stars)
	_on_witness_reporting(Wanted.is_witness_calling())
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.changed.connect(_apply_settings)
	_apply_settings()

func _build() -> void:
	hud_items = Control.new()
	hud_items.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_items)
	# top-right: money, stars, health
	var tr := VBoxContainer.new()
	UIKit.place(tr, Control.PRESET_TOP_RIGHT, Vector2(-330, 16), Vector2(310, 140))
	tr.alignment = BoxContainer.ALIGNMENT_BEGIN
	hud_items.add_child(tr)
	cash_l = UIKit.label("₹47", 44, Color(0.55, 1.0, 0.55), 8)
	cash_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(cash_l)
	stars_l = UIKit.label("", 30, UIKit.GOLD, 6)
	stars_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(stars_l)
	report_l = UIKit.label("", 17, Color(1.0, 0.72, 0.35), 4)
	report_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(report_l)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(220, 14)
	health_bar.show_percentage = false
	health_bar.max_value = 100
	var hb_fill := StyleBoxFlat.new()
	hb_fill.bg_color = Color(0.85, 0.25, 0.25)
	hb_fill.set_corner_radius_all(6)
	var hb_bg := StyleBoxFlat.new()
	hb_bg.bg_color = Color(0, 0, 0, 0.5)
	hb_bg.set_corner_radius_all(6)
	health_bar.add_theme_stylebox_override("fill", hb_fill)
	health_bar.add_theme_stylebox_override("background", hb_bg)
	health_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	tr.add_child(health_bar)
	followers_l = UIKit.label("", 18, Color(0.6, 1.0, 0.7), 5)
	followers_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(followers_l)
	# top-left: clock + zone
	var tl := VBoxContainer.new()
	tl.position = Vector2(20, 14)
	hud_items.add_child(tl)
	clock_l = UIKit.label("09:00", 24)
	tl.add_child(clock_l)
	zone_l = UIKit.label("", 18, Color(0.9, 0.9, 0.8))
	tl.add_child(zone_l)
	fps_l = UIKit.label("", 16, Color(0.7, 1.0, 0.7), 4)
	fps_l.visible = false
	tl.add_child(fps_l)
	# objective + timer, top centre
	objective_l = UIKit.label("", 26, Color(1, 0.95, 0.7), 8)
	UIKit.place(objective_l, Control.PRESET_CENTER_TOP, Vector2(-450, 70), Vector2(900, 40))
	objective_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_items.add_child(objective_l)
	timer_l = UIKit.label("", 34, Color(1, 0.85, 0.4), 8)
	UIKit.place(timer_l, Control.PRESET_CENTER_TOP, Vector2(-100, 112), Vector2(200, 40))
	timer_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_items.add_child(timer_l)
	# minimap bottom-left
	minimap = Minimap.new()
	minimap.world = world
	UIKit.place(minimap, Control.PRESET_BOTTOM_LEFT, Vector2(20, -250), Vector2(230, 230))
	hud_items.add_child(minimap)
	speed_l = UIKit.label("", 22, Color(0.9, 0.95, 1.0))
	UIKit.place(speed_l, Control.PRESET_BOTTOM_LEFT, Vector2(260, -50), Vector2(-1, -1))
	hud_items.add_child(speed_l)
	# prompt + hint above the subtitle area
	prompt_l = UIKit.label("", 22, Color(1, 1, 1), 6)
	UIKit.place(prompt_l, Control.PRESET_CENTER_BOTTOM, Vector2(-400, -220), Vector2(800, 30))
	prompt_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_items.add_child(prompt_l)
	hint_l = UIKit.label("", 26, UIKit.GOLD, 8)
	UIKit.place(hint_l, Control.PRESET_CENTER_BOTTOM, Vector2(-400, -260), Vector2(800, 30))
	hint_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_items.add_child(hint_l)
	# toasts
	toast_box = VBoxContainer.new()
	UIKit.place(toast_box, Control.PRESET_CENTER_LEFT, Vector2(20, -60), Vector2(520, 200))
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_box)
	# letterbox
	bar_top = ColorRect.new()
	bar_top.color = Color.BLACK
	bar_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar_top.offset_bottom = 0
	bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_top)
	bar_bot = ColorRect.new()
	bar_bot.color = Color.BLACK
	bar_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_bot)
	# subtitles
	sub_panel = PanelContainer.new()
	UIKit.place(sub_panel, Control.PRESET_CENTER_BOTTOM, Vector2(-520, -175), Vector2(1040, 100))
	sub_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN   # long / large subtitles grow upward
	sub_panel.visible = false
	sub_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	sub_panel.add_theme_stylebox_override("panel", sb)
	sub_sb = sb
	var sv := VBoxContainer.new()
	sub_panel.add_child(sv)
	sub_name = UIKit.label("", 22, UIKit.GOLD, 4)
	sv.add_child(sub_name)
	sub_text = UIKit.label("", 30, Color.WHITE, 6)
	sub_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_text.custom_minimum_size = Vector2(990, 0)
	sv.add_child(sub_text)
	# "tap to skip lines": an invisible button over the subtitle box
	skip_line_btn = Button.new()
	skip_line_btn.flat = true
	skip_line_btn.focus_mode = Control.FOCUS_NONE
	skip_line_btn.visible = false
	skip_line_btn.pressed.connect(func(): _line_skip = true)
	sub_panel.add_child(skip_line_btn)
	root.add_child(sub_panel)
	# title card
	title_box = VBoxContainer.new()
	UIKit.place(title_box, Control.PRESET_CENTER, Vector2(-600, -120), Vector2(1200, 240))
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.visible = false
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_l = UIKit.label("", 76, UIKit.GOLD, 12)
	title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(title_l)
	title_sub = UIKit.label("", 32, UIKit.CREAM, 8)
	title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(title_sub)
	root.add_child(title_box)
	# big message (WASTED / BUSTED)
	big_l = UIKit.label("", 110, Color(0.9, 0.2, 0.2), 14)
	UIKit.place(big_l, Control.PRESET_CENTER, Vector2(-600, -110), Vector2(1200, 140))
	big_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(big_l)
	big_sub = UIKit.label("", 30, UIKit.CREAM, 8)
	UIKit.place(big_sub, Control.PRESET_CENTER, Vector2(-600, 30), Vector2(1200, 50))
	big_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(big_sub)
	# mission banner
	banner = VBoxContainer.new()
	UIKit.place(banner, Control.PRESET_CENTER_TOP, Vector2(-500, 150), Vector2(1000, 120))
	banner.visible = false
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner)
	# meters
	meter_l = UIKit.label("", 30, UIKit.GOLD, 8)
	UIKit.place(meter_l, Control.PRESET_CENTER, Vector2(-400, 80), Vector2(800, 40))
	meter_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter_l.visible = false
	root.add_child(meter_l)
	meter = ProgressBar.new()
	UIKit.place(meter, Control.PRESET_CENTER, Vector2(-300, 130), Vector2(600, 30))
	meter.max_value = 1.0
	meter.show_percentage = false
	meter.visible = false
	root.add_child(meter)
	timing = Control.new()
	UIKit.place(timing, Control.PRESET_CENTER, Vector2(-300, 130), Vector2(600, 34))
	timing.visible = false
	timing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(timing)
	choice_box = VBoxContainer.new()
	UIKit.place(choice_box, Control.PRESET_CENTER, Vector2(-330, -40), Vector2(660, 300))
	choice_box.visible = false
	choice_box.add_theme_constant_override("separation", 12)
	root.add_child(choice_box)
	# touch controls
	if Settings.use_touch():
		touch = preload("res://ui/touch_controls.gd").new()
		touch.hud = self
		touch.set_anchors_preset(Control.PRESET_FULL_RECT)
		hud_items.add_child(touch)
	# skip button (cutscenes)
	skip_btn = UIKit.button(UIKit.t("hud.skip"), func(): world.cutscenes.request_skip())
	UIKit.place(skip_btn, Control.PRESET_TOP_RIGHT, Vector2(-210, 20), Vector2(190, 56))
	skip_btn.custom_minimum_size = Vector2(170, 56)
	skip_btn.visible = false
	root.add_child(skip_btn)
	# pause button
	var pause_btn := UIKit.button("II", func(): world.get_parent().toggle_pause())
	pause_btn.custom_minimum_size = Vector2(64, 56)
	UIKit.place(pause_btn, Control.PRESET_TOP_LEFT, Vector2(20, 90), Vector2(-1, -1))
	hud_items.add_child(pause_btn)
	# phone button (v0.8)
	phone_btn = UIKit.button("📱", toggle_phone)
	phone_btn.custom_minimum_size = Vector2(72, 56)
	phone_btn.focus_mode = Control.FOCUS_NONE
	UIKit.place(phone_btn, Control.PRESET_TOP_LEFT, Vector2(94, 90), Vector2(-1, -1))
	hud_items.add_child(phone_btn)
	# fade on top of everything
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 0)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)
	# the fade covers the world and HUD, never the subtitles, title cards or
	# Skip: narration and "KUCH SAAL PEHLE..." play over black
	root.move_child(fade_rect, bar_bot.get_index() + 1)

func _process(delta: float) -> void:
	if absf(_cash_shown - Economy.wallet) > 1000000.0:
		_cash_shown = Economy.wallet   # huge jumps (prologue <-> Rs 47) snap, no long count
	_cash_shown = lerpf(_cash_shown, float(Economy.wallet), minf(1.0, 8.0 * delta))
	if absf(_cash_shown - Economy.wallet) < 1.0:
		_cash_shown = Economy.wallet
	var shown := int(round(_cash_shown))
	if shown >= 47000000000:
		cash_l.text = "₹ ∞  ghop ghop"   # prologue: boss of the universe, money has no number
	elif shown >= 10000000:
		cash_l.text = "₹%s Cr" % _fmt_inr(shown / 10000000)   # rich-Sheru prologue: crores
	else:
		cash_l.text = "₹" + _fmt_inr(shown)
	var p: Player = world.player
	health_bar.value = p.health
	clock_l.text = Clock.clock_text() + ("  🌧" if Clock.weather == "rain" else "")
	var zid := Registry.zone_at(p.global_position)
	zone_l.text = str(Registry.zones.get(zid, {}).get("name", ""))
	speed_l.text = ("%d km/h" % int(p.vehicle.speed() * 3.6)) if p.vehicle else ""
	if fps_l.visible:
		fps_l.text = "%d FPS" % Engine.get_frames_per_second()
	var h := get_viewport().get_visible_rect().size.y
	var target := h * 0.11 if _letterbox_on else 0.0
	bar_top.offset_bottom = lerpf(bar_top.offset_bottom, target, minf(1.0, 6.0 * delta))
	bar_bot.offset_top = -bar_top.offset_bottom
	if Wanted.stars > 0 and Wanted.searching:
		var pulse := 0.35 + 0.65 * absf(sin(Time.get_ticks_msec() * 0.006))
		stars_l.modulate.a = pulse
	else:
		stars_l.modulate.a = 1.0

static func _fmt_inr(n: int) -> String:
	## Indian digit grouping: 1,23,45,678
	var neg := n < 0
	var s := str(absi(n))
	if s.length() <= 3:
		return ("-" if neg else "") + s
	var last3 := s.substr(s.length() - 3)
	var rest := s.substr(0, s.length() - 3)
	var parts := []
	while rest.length() > 2:
		parts.push_front(rest.substr(rest.length() - 2))
		rest = rest.substr(0, rest.length() - 2)
	if rest != "":
		parts.push_front(rest)
	return ("-" if neg else "") + ",".join(parts) + "," + last3

func _on_wanted(stars: int) -> void:
	var s := ""
	for i in Wanted.MAX_STARS:
		s += "★" if i < stars else ("☆" if stars > 0 else "")
	stars_l.text = s

func _on_witness_reporting(active: bool) -> void:
	if report_l:
		report_l.text = "📞 Kisi ne police ko phone kiya..." if active else ""

# ------------------------------------------------------------ public API

func set_hud_visible(v: bool) -> void:
	_hud_on = v
	hud_items.visible = v
	objective_l.visible = v and bool(Settings.get_value("hints", true))
	toast_box.visible = v
	if not v and phone and phone.is_open:
		var in_cam: bool = phone.current_app != null and bool(phone.current_app.get("viewfinder_active"))
		if not in_cam:
			phone.close_phone()

## Display, subtitle and accessibility options from the Settings menu, live.
func _apply_settings(_k: String = "", _v: Variant = null) -> void:
	hud_items.modulate.a = clampf(float(Settings.get_value("hud_opacity", 1.0)), 0.3, 1.0)
	minimap.visible = bool(Settings.get_value("minimap", true)) or minimap.full_map
	minimap.rotate_with_camera = bool(Settings.get_value("minimap_rotate", true))
	fps_l.visible = bool(Settings.get_value("show_fps", false))
	objective_l.visible = _hud_on and bool(Settings.get_value("hints", true))
	if sub_sb:
		sub_sb.bg_color.a = clampf(float(Settings.get_value("subtitle_bg", 0.55)), 0.0, 1.0)
	_apply_contrast(root, bool(Settings.get_value("high_contrast", false)))
	skip_line_btn.visible = bool(Settings.get_value("subtitle_skip", false))
	skip_btn.text = UIKit.t("hud.skip")
	_apply_colorblind(str(Settings.get_value("colorblind", "off")))

## High-contrast HUD: every label gets a thick solid outline (originals kept
## in meta so turning it off restores the designed look).
func _apply_contrast(n: Node, on: bool) -> void:
	if n is Label:
		var l := n as Label
		if not l.has_meta("hc_outline"):
			l.set_meta("hc_outline", l.get_theme_constant("outline_size"))
		var base := int(l.get_meta("hc_outline"))
		l.add_theme_constant_override("outline_size", maxi(base, 12) if on else base)
		if on or base > 0:
			l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1.0 if on else 0.85))
	for c in n.get_children():
		_apply_contrast(c, on)

## Colour-blind filter: a full-screen daltonize pass over the game and HUD.
func _apply_colorblind(mode: String) -> void:
	var idx := {"protan": 1, "deutan": 2, "tritan": 3}.get(mode, 0) as int
	if idx == 0:
		if cb_layer:
			cb_layer.visible = false
		return
	if cb_layer == null:
		cb_layer = CanvasLayer.new()
		cb_layer.layer = 90
		add_child(cb_layer)
		cb_rect = ColorRect.new()
		cb_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		cb_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://ui/colorblind.gdshader")
		cb_rect.material = mat
		cb_layer.add_child(cb_rect)
	cb_layer.visible = true
	(cb_rect.material as ShaderMaterial).set_shader_parameter("mode", idx)

func set_letterbox(on: bool) -> void:
	_letterbox_on = on

func show_skip(on: bool) -> void:
	skip_btn.visible = on

func show_subtitle(speaker_id: String, text: String, via: String = "", text_en: String = "", name_override: String = "") -> void:
	match str(Settings.get_value("subtitles", "hinglish")):
		"off":
			text = ""
		"english":
			if text_en != "":
				text = text_en
		"both":
			if text_en != "" and text != "":
				text = text + "\n" + text_en
	sub_panel.visible = text != ""
	var nm := ""
	if speaker_id != "" and speaker_id != "narrator":
		nm = Registry.char_name(speaker_id)
		if speaker_id == "sheru" and GameState.has_flag("named_sheru_bhai"):
			nm = str(Registry.character("sheru").get("title", nm))
	if name_override != "":
		nm = name_override
	if via == "phone" and nm != "":
		nm += "  ☎ phone pe"
	sub_name.text = nm
	sub_name.visible = nm != "" and bool(Settings.get_value("speaker_names", true))
	sub_name.add_theme_color_override("font_color", UIKit.speaker_color(speaker_id))
	sub_text.text = text
	var fs := int(SUB_SIZES.get(str(Settings.get_value("subtitle_size", "medium")), 30))
	sub_text.add_theme_font_size_override("font_size", fs if speaker_id != "narrator" else fs + 2)
	sub_name.add_theme_font_size_override("font_size", int(fs * 0.73))
	sub_text.add_theme_color_override("font_color", Color.WHITE if speaker_id != "narrator" else Color(1, 0.93, 0.75))

func hide_subtitle() -> void:
	sub_panel.visible = false
	_line_skip = false

## True once after the player tapped the subtitle box (tap-to-skip setting).
func take_line_skip() -> bool:
	var t := _line_skip
	_line_skip = false
	return t

func show_title(t: String, sub: String = "") -> void:
	title_box.visible = true
	title_l.text = t
	title_sub.text = sub
	title_box.modulate.a = 0.0
	create_tween().tween_property(title_box, "modulate:a", 1.0, 0.8)

func hide_title() -> void:
	if title_box.visible:
		var tw := create_tween()
		tw.tween_property(title_box, "modulate:a", 0.0, 0.5)
		tw.tween_callback(func(): title_box.visible = false)

func fade(to_black: bool, time: float = 0.6) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0 if to_black else 0.0, time)

func flash(strength: float = 1.0) -> void:
	## Lightning / camera flash: brief white frame that fades out.
	if Settings.get_value("flash_reduce", false):
		strength *= 0.25   # accessibility: soft flashes only
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, clampf(strength, 0.0, 1.0) * 0.85)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(r)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(r, "color:a", 0.0, 0.35)
	tw.tween_callback(r.queue_free)

func big_message(t: String, sub: String) -> void:
	big_l.text = t
	big_sub.text = sub

func set_objective(t: String) -> void:
	objective_l.text = t

func set_timer(seconds: float) -> void:
	if seconds < 0.0:
		timer_l.text = ""
	else:
		timer_l.text = "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]
		timer_l.add_theme_color_override("font_color", Color(1, 0.3, 0.3) if seconds < 15.0 else Color(1, 0.85, 0.4))

func show_action_hint(t: String) -> void:
	hint_l.text = t

func refresh_followers() -> void:
	## Highest followers_N flag wins (flags persist in saves).
	var best := 0
	for f in GameState.flags.keys():
		var fs := str(f)
		if fs.begins_with("followers_") and fs.substr(10).is_valid_int():
			best = maxi(best, int(fs.substr(10)))
	set_followers(best)

func set_followers(n: int) -> void:
	var s := str(n)
	if n >= 1_000_000:
		s = "%.1fM" % (n / 1_000_000.0)
	elif n >= 1000:
		s = "%dK" % (n / 1000)
	followers_l.text = "Chintu ka channel: %s followers" % s if n > 0 else ""

func toast(t: String) -> void:
	var l := UIKit.label(t, 22, Color(1, 1, 0.92), 6)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(500, 0)
	toast_box.add_child(l)
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)
	while toast_box.get_child_count() > 4:
		toast_box.get_child(0).queue_free()
		break

func mission_banner(t: String, chapter: String, question: String = "") -> void:
	# don't fight the opening cutscene's title card: show the banner after it
	await get_tree().process_frame
	while world.cutscenes.playing:
		await get_tree().process_frame
	for c in banner.get_children():
		c.queue_free()
	var a := UIKit.label(chapter.to_upper(), 24, Color(0.9, 0.9, 0.85), 6)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_child(a)
	var b := UIKit.label(t, 52, UIKit.GOLD, 10)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_child(b)
	if question != "":
		# story v3 episode card: the question this episode plants
		var q := UIKit.label(question, 26, Color(1, 0.92, 0.78), 6)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.add_child(q)
	banner.visible = true
	banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.5)
	tw.tween_interval(2.6)
	tw.tween_property(banner, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func(): banner.visible = false)

func sting(kind: String) -> void:
	if kind == "chashma":
		var c := UIKit.label(UIKit.t("hud.chashma_on"), 64, UIKit.GOLD, 10)
		UIKit.place(c, Control.PRESET_CENTER_TOP, Vector2(-400, 150), Vector2(800, 90))
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		root.add_child(c)
		var tc := create_tween()
		tc.set_ignore_time_scale(true)
		tc.tween_interval(0.9)
		tc.tween_property(c, "modulate:a", 0.0, 0.4)
		tc.tween_callback(c.queue_free)
		return
	if kind == "tadban":
		var l := UIKit.label(UIKit.t("hud.tadban"), 120, UIKit.GOLD, 16)
		UIKit.place(l, Control.PRESET_CENTER, Vector2(-500, -90), Vector2(1000, 160))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.pivot_offset = Vector2(500, 80)
		root.add_child(l)
		l.scale = Vector2(2.2, 2.2)
		var tw := create_tween()
		tw.tween_property(l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(1.2)
		tw.tween_property(l, "modulate:a", 0.0, 0.5)
		tw.tween_callback(l.queue_free)

# ---------------------------------------------------------------- story v3 episode engine

func _episode_layer() -> CanvasLayer:
	var cl := CanvasLayer.new()
	cl.layer = 55
	add_child(cl)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.name = "Bg"
	cl.add_child(bg)
	return cl

func recap(text: String) -> void:
	## "Pichhle episode mein..." : one card before the cold open; tap skips.
	var cl := _episode_layer()
	var bg := cl.get_node("Bg") as ColorRect
	var v := VBoxContainer.new()
	UIKit.place(v, Control.PRESET_CENTER, Vector2(-580, -140), Vector2(1160, 280))
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	cl.add_child(v)
	var h := UIKit.label(UIKit.t("hud.recap_head"), 30, UIKit.GOLD, 6)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	var t := UIKit.label(text, 32, UIKit.CREAM, 6)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	v.modulate.a = 0.0
	var skip := [false]
	bg.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			skip[0] = true)
	var tw := create_tween()
	tw.tween_property(bg, "color:a", 0.82, 0.4)
	tw.parallel().tween_property(v, "modulate:a", 1.0, 0.6)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4200 and not skip[0]:
		await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(cl.get_node("Bg"), "color:a", 0.0, 0.4)
	tw2.parallel().tween_property(v, "modulate:a", 0.0, 0.4)
	await tw2.finished
	cl.queue_free()

func next_episode(flashes: Array, next_id: String, auto: bool = false) -> void:
	## "Agle episode mein..." : three 1-second flashes of the next episode,
	## then its card with "Agla episode" (sets the GPS to it) and "Baad mein".
	## After 8 seconds the GPS is set anyway, so the story keeps pulling.
	var cl := _episode_layer()
	var bg := cl.get_node("Bg") as ColorRect
	var tw := create_tween()
	tw.tween_property(bg, "color:a", 0.9, 0.35)
	await tw.finished
	var head := UIKit.label(UIKit.t("hud.next_ep_head"), 40, UIKit.GOLD, 8)
	UIKit.place(head, Control.PRESET_CENTER_TOP, Vector2(-600, 90), Vector2(1200, 60))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.add_child(head)
	var fl := UIKit.label("", 46, Color.WHITE, 10)
	UIKit.place(fl, Control.PRESET_CENTER, Vector2(-600, -80), Vector2(1200, 160))
	fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.add_child(fl)
	for f in flashes:
		fl.text = Registry.format_text(str(f))
		fl.modulate.a = 1.0
		flash(0.35)
		Audio.play("slowmo", null, -8.0, 1.6)
		var tf := create_tween()
		tf.tween_interval(0.85)
		tf.tween_property(fl, "modulate:a", 0.0, 0.2)
		await tf.finished
	fl.queue_free()
	var m: Dictionary = Registry.mission(next_id) if next_id != "" else {}
	if m.is_empty():
		head.text = "KAHANI JAARI HAI..."
		await get_tree().create_timer(1.6).timeout
		cl.queue_free()
		return
	var v := VBoxContainer.new()
	UIKit.place(v, Control.PRESET_CENTER, Vector2(-520, -150), Vector2(1040, 340))
	v.theme = UIKit.theme()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	cl.add_child(v)
	var ep := UIKit.label((UIKit.t("hud.ep_num") % int(m.get("episode", 0))) if m.has("episode") else UIKit.t("hud.next_ep_fallback"), 26, UIKit.CREAM, 6)
	ep.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ep)
	var ti := UIKit.label(Registry.format_text(str(m.get("title", ""))), 60, UIKit.GOLD, 10)
	ti.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ti)
	if str(m.get("question", "")) != "":
		var q := UIKit.label(Registry.format_text(str(m["question"])), 28, Color(1, 0.92, 0.78), 6)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(q)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	v.add_child(row)
	var done := [false, false]   # [closed, set gps]
	var b1 := UIKit.button(UIKit.t("hud.next_ep_play"), func(): done[0] = true; done[1] = true)
	var b2 := UIKit.button(UIKit.t("hud.next_ep_later"), func(): done[0] = true)
	b1.custom_minimum_size = Vector2(320, 84)
	b2.custom_minimum_size = Vector2(240, 84)
	row.add_child(b1)
	row.add_child(b2)
	var cnt := UIKit.label("", 22, Color(0.8, 0.8, 0.75), 4)
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cnt)
	var t0 := Time.get_ticks_msec()
	var limit := 1500 if auto else 8000
	while not done[0]:
		var left := limit - (Time.get_ticks_msec() - t0)
		if left <= 0:
			done[0] = true
			done[1] = true
			break
		cnt.text = "GPS %d second mein lag jayega" % int(ceil(left / 1000.0))
		await get_tree().process_frame
	if done[1]:
		var an := str(m.get("start_anchor", ""))
		if an != "" and Registry.has_anchor(an) and minimap:
			var ap := Registry.anchor_pos(an)
			if world.player.global_position.distance_to(ap) < 40.0:
				toast("Agla episode yahin se: " + Registry.format_text(str(m.get("title", ""))))
			else:
				minimap.set_waypoint(ap)
				toast("GPS laga: " + Registry.format_text(str(m.get("title", ""))))
	var tw2 := create_tween()
	tw2.tween_property(bg, "color:a", 0.0, 0.35)
	tw2.parallel().tween_property(v, "modulate:a", 0.0, 0.3)
	tw2.parallel().tween_property(head, "modulate:a", 0.0, 0.3)
	await tw2.finished
	cl.queue_free()

func polaroid(caption: String, tint: Color = Color(1, 1, 1)) -> void:
	## A freeze-frame of what the camera sees right now, pinned like a photo
	## (black-car stingers: someone is photographing Sheru).
	for old in get_tree().get_nodes_in_group("polaroid"):
		old.queue_free()
	var was := visible
	visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	visible = was
	var cl := CanvasLayer.new()
	cl.layer = 54
	cl.add_to_group("polaroid")
	get_parent().add_child(cl)
	var frame := ColorRect.new()
	frame.color = Color(0.95, 0.94, 0.9)
	var w := 520.0
	var h := w * img.get_height() / maxf(img.get_width(), 1.0)
	UIKit.place(frame, Control.PRESET_CENTER, Vector2(-w * 0.5 - 18, -h * 0.5 - 40), Vector2(w + 36, h + 110))
	frame.pivot_offset = Vector2(w * 0.5 + 18, h * 0.5 + 55)
	frame.rotation = deg_to_rad(randf_range(-6.0, 6.0))
	cl.add_child(frame)
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(img)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.position = Vector2(18, 18)
	tr.size = Vector2(w, h)
	tr.modulate = tint
	frame.add_child(tr)
	var cap := UIKit.label(caption, 26, Color(0.12, 0.1, 0.1), 0)
	cap.position = Vector2(18, h + 30)
	cap.size = Vector2(w, 50)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame.add_child(cap)
	frame.scale = Vector2(1.4, 1.4)
	flash(0.8)
	Audio.play("camera_click", null, -2.0)
	var tw := create_tween()
	tw.tween_property(frame, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.6)
	tw.tween_property(frame, "modulate:a", 0.0, 0.5)
	tw.tween_callback(cl.queue_free)

func tadban(mission_title: String, reward: int, oneliner: String) -> void:
	## The mission-passed screen: chant sting, comic money counter, one-liner card.
	tadban_on = true
	var panel := VBoxContainer.new()
	UIKit.place(panel, Control.PRESET_CENTER, Vector2(-560, -230), Vector2(1120, 460))
	panel.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_theme_constant_override("separation", 10)
	root.add_child(panel)
	var head := UIKit.label(UIKit.t("hud.tadban"), 128, UIKit.GOLD, 16)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(head)
	var mt := UIKit.label(mission_title + UIKit.t("hud.passed_suffix"), 34, UIKit.CREAM, 8)
	mt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(mt)
	var money := UIKit.label("", 44, Color(0.55, 1, 0.55), 10)
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(money)
	var quote := UIKit.label("", 30, Color(1, 0.95, 0.8), 8)
	quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(quote)
	panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.3)
	var seq := ["₹1 lakh...", "₹1 crore...", "₹1 arab...", "Billion trillion ghop ghop...", "...nahi yaar. ₹%s" % _fmt_inr(reward)]
	if reward <= 0:
		seq = [UIKit.t("hud.respect_plus")]
	for s in seq:
		tw.tween_callback(func(): money.text = s)
		tw.tween_interval(0.45)
	if oneliner != "":
		tw.tween_callback(func(): quote.text = "“" + oneliner + "”")
	tw.tween_interval(3.2)
	tw.tween_property(panel, "modulate:a", 0.0, 0.6)
	tw.tween_callback(panel.queue_free)
	tw.tween_callback(func(): tadban_on = false)
	tw.tween_callback(func(): AdService.maybe_show_interstitial("mission_passed"))

func show_fail(reason: String, on_retry: Callable, on_quit: Callable) -> void:
	var panel := PanelContainer.new()
	UIKit.place(panel, Control.PRESET_CENTER, Vector2(-330, -150), Vector2(660, 300))
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var t := UIKit.label(UIKit.t("hud.mission_fail"), 54, Color(1, 0.35, 0.3), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var r := UIKit.label(reason, 26)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(r)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	h.add_child(UIKit.button(UIKit.t("hud.retry"), func():
		panel.queue_free()
		on_retry.call()))
	h.add_child(UIKit.button(UIKit.t("hud.leave"), func():
		panel.queue_free()
		on_quit.call()))

func choose(prompt: String, options: Array) -> int:
	for c in choice_box.get_children():
		c.queue_free()
	var p := UIKit.label(prompt, 32, UIKit.GOLD, 8)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	choice_box.add_child(p)
	for i in options.size():
		var idx := i
		var b := UIKit.button(str(options[i]), func(): choice_made.emit(idx))
		b.custom_minimum_size = Vector2(640, 70)
		choice_box.add_child(b)
	choice_box.visible = true
	var keys := [KEY_1, KEY_2, KEY_3, KEY_4]
	var res := [-1]   # array: lambdas capture locals by value
	var cb := func(i: int): res[0] = i
	choice_made.connect(cb, CONNECT_ONE_SHOT)
	if choice_box.get_child_count() > 1:
		(choice_box.get_child(1) as Control).call_deferred("grab_focus")
	while res[0] < 0:
		if world.runner and world.runner.autoplay:
			res[0] = 0
			break
		await get_tree().process_frame
		for k in mini(options.size(), keys.size()):
			if Input.is_key_pressed(keys[k]):
				res[0] = k
	var result: int = res[0]
	if choice_made.is_connected(cb):
		choice_made.disconnect(cb)
	choice_box.visible = false
	return result

func _ensure_boli_panel() -> void:
	if boli_panel != null and is_instance_valid(boli_panel):
		return
	boli_panel = PanelContainer.new()
	UIKit.place(boli_panel, Control.PRESET_CENTER_TOP, Vector2(-460, 14), Vector2(920, 128))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.05, 0.9)
	sb.border_color = UIKit.GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	boli_panel.add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	boli_panel.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	_boli_lot_l = UIKit.label("🔨 SONE KI BOLI", 20, UIKit.GOLD, 4)
	_boli_lot_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_boli_lot_l)
	_boli_rival_l = UIKit.label("", 17, Color(0.95, 0.78, 0.58), 3)
	top.add_child(_boli_rival_l)
	_boli_scale_l = UIKit.label("", 15, UIKit.CREAM, 3)
	_boli_scale_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_boli_scale_l)
	_boli_status_l = UIKit.label("", 17, Color(0.62, 1.0, 0.72), 3)
	col.add_child(_boli_status_l)
	root.add_child(boli_panel)

func show_boli_panel(lot_title: String, rival_id: String, scale_idx: int, hype: int, status_note: String) -> void:
	_ensure_boli_panel()
	boli_panel.visible = true
	_boli_lot_l.text = "🔨 " + lot_title
	var rname: String = Registry.char_name(rival_id)
	var rstyle: String = BoliEngine.bidder_label(rival_id)
	_boli_rival_l.text = "%s (%s) · Room Hype %d%%" % [rname, rstyle, hype]
	var rungs: Array[String] = []
	for i in BoliEngine.SCALES.size():
		var s: String = BoliEngine.SCALES[i]
		if i == BoliEngine.SCALES.size() - 1:
			s = "GHOP GHOP"
		rungs.append(("[%s]" % s.to_upper()) if i == scale_idx else s)
	_boli_scale_l.text = "Scale: " + "  ›  ".join(rungs)
	_boli_status_l.text = status_note if status_note != "" else BoliEngine.scale_text(scale_idx)

func hide_boli_panel() -> void:
	if boli_panel != null and is_instance_valid(boli_panel):
		boli_panel.visible = false

func show_meter(t: String, v: float) -> void:
	meter_l.visible = true
	meter.visible = true
	meter_l.text = t
	meter.value = v
	if touch:
		touch.show_tap(true)

func hide_meter() -> void:
	meter_l.visible = false
	meter.visible = false
	if touch:
		touch.show_tap(false)

func show_timing(t: String, x: float, zc: float, zw: float) -> void:
	meter_l.visible = true
	meter_l.text = t
	timing.visible = true
	timing.set_meta("x", x)
	timing.set_meta("zc", zc)
	timing.set_meta("zw", zw)
	if not timing.draw.is_connected(_draw_timing):
		timing.draw.connect(_draw_timing)
	timing.queue_redraw()
	if touch:
		touch.show_tap(true)

func _draw_timing() -> void:
	var s := timing.size
	timing.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.6))
	var zc: float = timing.get_meta("zc", 0.5)
	var zw: float = timing.get_meta("zw", 0.15)
	timing.draw_rect(Rect2(Vector2((zc - zw * 0.5) * s.x, 0), Vector2(zw * s.x, s.y)), Color(0.3, 0.85, 0.4, 0.85))
	var x: float = timing.get_meta("x", 0.0)
	timing.draw_rect(Rect2(Vector2(x * s.x - 3, -6), Vector2(6, s.y + 12)), UIKit.GOLD)

func hide_timing() -> void:
	timing.visible = false
	meter_l.visible = false
	if touch:
		touch.show_tap(false)

## Full-screen GTA-style city map (ui/world_map.gd, v0.7).
func toggle_full_map() -> void:
	if world_map == null:
		world_map = WorldMap.new()
		world_map.world = world
		world_map.minimap = minimap
		# its own layer, above cutscene bars and touch controls
		var ml := CanvasLayer.new()
		ml.name = "MapLayer"
		ml.layer = 60
		ml.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(ml)
		ml.add_child(world_map)
	if world_map.visible:
		world_map.close()
	else:
		world_map.open()

## v0.8 in-game smartphone toggle & unread badge.
func toggle_phone() -> void:
	if phone == null:
		return
	if world and world.get("cutscenes") and world.cutscenes.playing and not phone.is_open:
		return
	phone.toggle()

func is_phone_open() -> bool:
	return phone != null and phone.is_open

func set_phone_unread(n: int) -> void:
	if phone_btn:
		phone_btn.text = ("📱 %d" % n) if n > 0 else "📱"

func tap() -> void:
	_tap = true

func consume_tap() -> bool:
	var t := _tap
	_tap = false
	return t

func job_done(pay: int, on_double: Callable) -> void:
	var box := PanelContainer.new()
	UIKit.place(box, Control.PRESET_CENTER_RIGHT, Vector2(-460, -80), Vector2(420, 160))
	root.add_child(box)
	var v := VBoxContainer.new()
	box.add_child(v)
	v.add_child(UIKit.label(UIKit.t("hud.job_done") % _fmt_inr(pay), 28, Color(0.55, 1, 0.55)))
	if AdService.can_show_rewarded():
		v.add_child(UIKit.button(UIKit.t("hud.double_ad"), func():
			box.queue_free()
			on_double.call()))
	var bid := box.get_instance_id()
	get_tree().create_timer(6.0).timeout.connect(func():
		var bb := instance_from_id(bid) as Node
		if bb != null:
			bb.queue_free())
