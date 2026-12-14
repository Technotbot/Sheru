extends Node
## Ads behind one interface. Providers:
##   - "admob": uses the Godot AdMob Android plugin when present (singleton
##     "PoingGodotAdMob" or "AdMob"); see docs/ADS.md for setup.
##   - "debug": desktop/editor stand-in that shows a 2-second fake ad overlay.
##   - "none": ads off (remove-ads purchase, or config.ads.enabled = false).
##
## Rules from the plan (enforced here, not by callers):
##   - never an interstitial during a mission or in the first N minutes
##   - at least `interstitial_min_gap_sec` between interstitials
##   - rewarded ads are always optional and capped per day

signal rewarded_done(placement: String, success: bool)

var provider := "debug"
var plugin: Object = null
var remove_ads := false
var last_interstitial_t := -10000.0
var rewarded_today := 0
var _day := ""
var _pending_placement := ""
var cfg: Dictionary = {}

func _ready() -> void:
	cfg = Registry.config.get("ads", {})
	remove_ads = FileAccess.file_exists("user://remove_ads.flag")
	if not bool(cfg.get("enabled", true)):
		provider = "none"
	elif OS.get_name() == "Android":
		for name in ["PoingGodotAdMob", "AdMob"]:
			if Engine.has_singleton(name):
				plugin = Engine.get_singleton(name)
				provider = "admob"
				break
		if plugin == null:
			provider = "none"
	_init_plugin()

func _init_plugin() -> void:
	if provider != "admob" or plugin == null:
		return
	# The plugin API differs by version; we only call methods that exist.
	if plugin.has_method("initialize"):
		plugin.initialize()
	if plugin.has_signal("rewarded_ad_user_earned_reward"):
		plugin.connect("rewarded_ad_user_earned_reward", func(_a = null, _b = null): _finish_rewarded(true))
	if plugin.has_signal("rewarded_ad_failed_to_load"):
		plugin.connect("rewarded_ad_failed_to_load", func(_a = null): _finish_rewarded(false))
	_load_ads()

## Ads requests carry the player's choice: non-personalised unless they opted in
## (Settings > Privacy). Plugins expose this under different names.
func _apply_consent() -> void:
	if plugin == null:
		return
	var personal := bool(Settings.get_value("personalised_ads", false))
	for m: String in ["set_non_personalized_ads", "setNonPersonalizedAds"]:
		if plugin.has_method(m):
			plugin.call(m, not personal)
			return

func _load_ads() -> void:
	if plugin == null:
		return
	_apply_consent()
	if plugin.has_method("load_interstitial"):
		plugin.load_interstitial(str(cfg.get("admob_interstitial_android", "")))
	if plugin.has_method("load_rewarded"):
		plugin.load_rewarded(str(cfg.get("admob_rewarded_android", "")))

func _today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]

func can_show_interstitial() -> bool:
	if provider == "none" or remove_ads:
		return false
	if Missions.active_id != "":
		return false
	var t := GameState.play_time_sec
	if t < float(cfg.get("first_interstitial_after_sec", 600)):
		return false
	return t - last_interstitial_t >= float(cfg.get("interstitial_min_gap_sec", 300))

func maybe_show_interstitial(placement: String) -> void:
	## Call at natural breaks (after a mission-passed screen, after a job).
	if not can_show_interstitial():
		return
	last_interstitial_t = GameState.play_time_sec
	Analytics.event("ad_interstitial", {"placement": placement})
	if provider == "admob" and plugin and plugin.has_method("show_interstitial"):
		plugin.show_interstitial()
		_load_ads()
	elif provider == "debug":
		_debug_overlay("Ad (interstitial test)", 1.5, func(): Events.ad_finished.emit(placement, false))

func can_show_rewarded() -> bool:
	if provider == "none":
		return false
	if _day != _today():
		_day = _today()
		rewarded_today = 0
	return rewarded_today < int(cfg.get("rewarded_daily_cap", 12))

func show_rewarded(placement: String) -> void:
	## Result arrives as rewarded_done(placement, success) and Events.ad_finished.
	if not can_show_rewarded():
		rewarded_done.emit(placement, false)
		return
	rewarded_today += 1
	_pending_placement = placement
	Analytics.event("ad_rewarded", {"placement": placement})
	if provider == "admob" and plugin and plugin.has_method("show_rewarded"):
		plugin.show_rewarded()
	elif provider == "debug":
		_debug_overlay("Ad (rewarded test): reward milega!", 2.0, func(): _finish_rewarded(true))
	else:
		_finish_rewarded(false)

func _finish_rewarded(ok: bool) -> void:
	var p := _pending_placement
	_pending_placement = ""
	rewarded_done.emit(p, ok)
	Events.ad_finished.emit(p, ok)
	_load_ads()

func set_remove_ads(on: bool) -> void:
	## Called after a successful "remove_ads" purchase (Play Billing hook goes here).
	remove_ads = on
	if on:
		var f := FileAccess.open("user://remove_ads.flag", FileAccess.WRITE)
		f.store_string("1")
	elif FileAccess.file_exists("user://remove_ads.flag"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://remove_ads.flag"))

func _debug_overlay(text: String, secs: float, done: Callable) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var l := Label.new()
	l.text = text
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.add_theme_font_size_override("font_size", 36)
	layer.add_child(l)
	get_tree().root.add_child(layer)
	get_tree().paused = true
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().create_timer(secs, true, false, true).timeout
	get_tree().paused = false
	layer.queue_free()
	done.call()
