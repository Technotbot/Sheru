class_name UIKit
extends RefCounted
## Shared UI look: fonts, colours and small widget builders.

const GOLD := Color(1.0, 0.8, 0.3)
const INK := Color(0.08, 0.08, 0.1, 0.82)
const CREAM := Color(1.0, 0.97, 0.9)

static var _theme: Theme

static func theme() -> Theme:
	if _theme:
		return _theme
	_theme = Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Noto Sans", "Roboto", "Noto Sans Devanagari", "DejaVu Sans", "sans-serif"])
	f.font_weight = 600
	_theme.default_font = f
	_theme.default_font_size = 22
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.12, 0.14, 0.92)
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_theme.set_stylebox("normal", "Button", sb)
	var sbh := sb.duplicate()
	sbh.bg_color = Color(0.25, 0.2, 0.1, 0.95)
	_theme.set_stylebox("hover", "Button", sbh)
	_theme.set_stylebox("pressed", "Button", sbh)
	_theme.set_stylebox("focus", "Button", sbh)
	_theme.set_color("font_color", "Button", CREAM)
	_theme.set_font_size("font_size", "Button", 26)
	var panel := StyleBoxFlat.new()
	panel.bg_color = INK
	panel.set_corner_radius_all(12)
	panel.content_margin_left = 20
	panel.content_margin_right = 20
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	_theme.set_stylebox("panel", "PanelContainer", panel)
	return _theme

static func label(text: String, size: int = 22, color: Color = CREAM, outline: int = 6) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	return l

static func button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	b.custom_minimum_size = Vector2(220, 64)
	return b

static func speaker_color(id: String) -> Color:
	match id:
		"sheru": return Color(1.0, 0.95, 0.75)
		"sandu": return Color(0.6, 0.8, 1.0)
		"chintu": return Color(0.5, 1.0, 0.6)
		"meera": return Color(1.0, 0.6, 0.8)
		"dog_don", "dholu", "goon": return Color(1.0, 0.5, 0.4)
		"kala_don", "bagha", "sultan": return Color(0.85, 0.45, 1.0)
		"fox_seth": return Color(1.0, 0.75, 0.3)
		_: return Color(0.9, 0.9, 0.9)

## Place a control relative to its anchor point (e.g. BOTTOM_LEFT + (20,-250)
## means 20 px right of the left edge and 250 px above the bottom edge).
## size (-1,-1) uses the control's minimum size. Grow direction follows the
## anchor so right/centre anchored labels grow the right way as text changes.
static func place(c: Control, preset: int, pos: Vector2, sz: Vector2 = Vector2(-1, -1)) -> void:
	c.set_anchors_preset(preset)
	if sz.x < 0.0 or sz.y < 0.0:
		var ms := c.get_combined_minimum_size()
		sz = Vector2(maxf(ms.x, 1.0), maxf(ms.y, 1.0))
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + sz.x
	c.offset_bottom = pos.y + sz.y
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if c.anchor_left >= 1.0 else (Control.GROW_DIRECTION_BOTH if c.anchor_left == 0.5 else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if c.anchor_top >= 1.0 else (Control.GROW_DIRECTION_BOTH if c.anchor_top == 0.5 else Control.GROW_DIRECTION_END)
