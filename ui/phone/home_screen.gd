class_name PhoneHomeScreen
extends Control
## SheruOS Home Screen: wallpaper, quick status strip, and 3-column app grid
## populated dynamically from data/phone_apps.json.

signal app_selected(app_id: String)

const APP_GLYPHS := {
	"contacts": "👤",
	"chats": "💬",
	"camera": "📷",
	"maps": "🗺",
	"music": "🎵",
	"notes": "📒",
	"settings": "⚙",
	"gram": "📸",
	"news": "📰",
	"pay": "₹",
	"bank": "🏦",
	"jobs": "🛵",
}

var _bg: ColorRect
var _wallet_lbl: Label
var _sub_lbl: Label
var _grid: GridContainer
var _badges: Dictionary = {}   # app_id -> Label
var _apps: Array = []

func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()

func _build() -> void:
	_bg = ColorRect.new()
	_bg.color = Color("#121826")
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.06, 0.07, 0.1, 0.72)
	csb.border_color = Color(1.0, 0.8, 0.3, 0.45)
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(12)
	csb.content_margin_left = 12
	csb.content_margin_right = 12
	csb.content_margin_top = 10
	csb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", csb)
	col.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 2)
	card.add_child(cv)
	_wallet_lbl = UIKit.label("₹47", 24, UIKit.GOLD, 3)
	cv.add_child(_wallet_lbl)
	_sub_lbl = UIKit.label("Free Roam", 15, UIKit.CREAM, 2)
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_sub_lbl)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 14)
	sc.add_child(_grid)

func set_wallpaper(col: Color) -> void:
	if _bg:
		_bg.color = col

func set_apps(apps: Array) -> void:
	_apps = apps.duplicate()
	if _grid == null:
		return
	for ch in _grid.get_children():
		ch.queue_free()
	_badges.clear()
	for entry_v: Variant in _apps:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_v
		var app_id: String = str(entry.get("id", ""))
		var title: String = str(entry.get("title", app_id.capitalize()))
		var col_str: String = str(entry.get("icon_color", "#3a4a5a"))
		var base_col := Color(col_str)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(96, 94)
		btn.focus_mode = Control.FOCUS_NONE
		btn.clip_text = false
		var sb := StyleBoxFlat.new()
		sb.bg_color = base_col
		sb.border_color = base_col.lightened(0.35)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(16)
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		var sbp := sb.duplicate() as StyleBoxFlat
		sbp.bg_color = base_col.lightened(0.18)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sbp)
		btn.add_theme_stylebox_override("pressed", sbp)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 4)
		btn.add_child(vb)

		var glyph: String = str(APP_GLYPHS.get(app_id, title.substr(0, 1).to_upper()))
		var gl := UIKit.label(glyph, 28, Color.WHITE, 2)
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(gl)

		var tl := UIKit.label(title, 15, Color.WHITE, 2)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(tl)

		var badge := UIKit.label("", 13, Color.WHITE, 0)
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color("#e03c3c")
		bsb.set_corner_radius_all(10)
		bsb.content_margin_left = 6
		bsb.content_margin_right = 6
		bsb.content_margin_top = 1
		bsb.content_margin_bottom = 1
		badge.add_theme_stylebox_override("normal", bsb)
		badge.position = Vector2(64, 4)
		badge.visible = false
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(badge)
		_badges[app_id] = badge

		var target_id: String = app_id
		btn.pressed.connect(func():
			Audio.play("ui_click", null, -8.0)
			app_selected.emit(target_id))
		_grid.add_child(btn)

func set_badge(app_id: String, count: int) -> void:
	var lbl: Label = _badges.get(app_id) as Label
	if lbl == null:
		return
	lbl.visible = count > 0
	if count > 0:
		lbl.text = str(count) if count < 100 else "99+"

func refresh_status(world: Node) -> void:
	if _wallet_lbl == null:
		return
	if Economy.wallet >= 47000000000:
		_wallet_lbl.text = "₹ ∞  ghop ghop"
	else:
		_wallet_lbl.text = "₹" + HUD._fmt_inr(Economy.wallet)
	var status_parts: PackedStringArray = []
	if Missions.active_id != "":
		var m: Dictionary = Registry.mission(Missions.active_id)
		status_parts.append(UIKit.t("phone.active_mission") % Registry.format_text(str(m.get("title", Missions.active_id))))
	else:
		status_parts.append(UIKit.t("phone.free_roam"))
	if world and world.get("player"):
		var zid: String = Registry.zone_at((world.player as Node3D).global_position)
		var zname: String = str(Registry.zones.get(zid, {}).get("name", ""))
		if zname != "":
			status_parts.append(zname)
	_sub_lbl.text = " · ".join(status_parts)
