class_name PrivacyScreen
extends Control
## First-launch & Settings-accessible Privacy and Consent modal (v0.9).
## Analytics and personalised ads stay OFF until the player explicitly agrees.

const PRIVACY_POLICY_URL := "https://sherubhai.example/privacy"

var _on_done: Callable = Callable()
var _analytics_on := false
var _ads_on := false
var _ana_btn: Button
var _ads_btn: Button

static func open_if_needed(parent: Control, on_done: Callable = Callable()) -> PrivacyScreen:
	if bool(Settings.get_value("privacy_consented", false)):
		return null
	return open(parent, on_done)

static func open(parent: Control, on_done: Callable = Callable()) -> PrivacyScreen:
	var scr := PrivacyScreen.new()
	scr._on_done = on_done
	scr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(scr)
	return scr

func _ready() -> void:
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_analytics_on = bool(Settings.get_value("analytics", false))
	_ads_on = bool(Settings.get_value("personalised_ads", false))
	_build()

func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.02, 0.04, 0.90)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)

	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.12, 0.98)
	sb.border_color = UIKit.GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", sb)
	UIKit.place(card, Control.PRESET_CENTER, Vector2(-360, -250), Vector2(720, 500))
	add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	v.add_child(UIKit.label("PRIVACY & CONSENT", 28, UIKit.GOLD, 0))
	var intro := UIKit.label(
		"Sheru Bhai aapki privacy ka sammaan karta hai. Game khelne ke liye tracking zaroori nahi hai. " +
		"Neeche chunein kya share karna hai (Settings > Privacy mein kabhi bhi badal sakte hain):",
		17, UIKit.CREAM, 0
	)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(intro)

	_ana_btn = UIKit.button("", func():
		_analytics_on = not _analytics_on
		_refresh_toggles())
	_ana_btn.custom_minimum_size = Vector2(660, 54)
	v.add_child(_ana_btn)

	_ads_btn = UIKit.button("", func():
		_ads_on = not _ads_on
		_refresh_toggles())
	_ads_btn.custom_minimum_size = Vector2(660, 54)
	v.add_child(_ads_btn)

	var url_btn := UIKit.button("🔗 Privacy Policy: %s (Copy placeholder URL)" % PRIVACY_POLICY_URL, func():
		DisplayServer.clipboard_set(PRIVACY_POLICY_URL)
		Events.toast.emit("Privacy policy placeholder URL copied."))
	url_btn.custom_minimum_size = Vector2(660, 44)
	url_btn.add_theme_font_size_override("font_size", 15)
	v.add_child(url_btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 16)
	v.add_child(actions)

	var essential_b := UIKit.button("Essential Only (Off)", func(): _commit(false, false))
	essential_b.custom_minimum_size = Vector2(300, 58)
	actions.add_child(essential_b)

	var agree_b := UIKit.button("Save & Continue ✓", func(): _commit(_analytics_on, _ads_on))
	agree_b.custom_minimum_size = Vector2(300, 58)
	actions.add_child(agree_b)

	_refresh_toggles()
	agree_b.call_deferred("grab_focus")

func _refresh_toggles() -> void:
	if _ana_btn:
		_ana_btn.text = "Share Anonymous Analytics: %s" % ("ON ✓" if _analytics_on else "OFF")
		_ana_btn.modulate = Color(0.85, 1.0, 0.88) if _analytics_on else Color.WHITE
	if _ads_btn:
		_ads_btn.text = "Personalised Ads: %s" % ("ON ✓" if _ads_on else "OFF (Non-personalised)")
		_ads_btn.modulate = Color(1.0, 0.94, 0.78) if _ads_on else Color.WHITE

func _commit(ana: bool, ads: bool) -> void:
	Settings.set_value("privacy_consented", true)
	Settings.set_value("analytics", ana)
	Settings.set_value("personalised_ads", ads)
	AdService.refresh_consent()
	if ana:
		Analytics.event("consent_agreed", {"analytics": ana, "personalised_ads": ads})
	if _on_done.is_valid():
		_on_done.call()
	queue_free()
