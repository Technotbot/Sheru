extends Node
## Ads behind one clean provider interface (v0.9 Play Store launch prep).
## Providers:
##   - "stub": desktop / editor / headless stub provider (interface for future SDK;
##     no third-party SDK bundled).
##   - "admob": uses Android plugin singleton ("PoingGodotAdMob" or "AdMob") when present.
##   - "none": ads disabled (remove-ads purchase or config.ads.enabled = false).
##
## Rules enforced here:
##   - Interstitials: NEVER during missions or cutscenes; never before first threshold;
##     at most one every 6 minutes (360 s).
##   - Rewarded: optional only (checkpoint_retry, job_double), capped per day.
##   - Consent: passes non-personalised flag unless user opted in via PrivacyScreen / Settings.

signal rewarded_done(placement: String, success: bool)
signal interstitial_shown(placement: String)

const INTERSTITIAL_MIN_GAP_SEC := 360.0   # 6 minutes max frequency rule

var provider := "stub"
var plugin: Object = null
var remove_ads := false
var last_interstitial_t := -10000.0
var rewarded_today := 0
var last_consent_non_personalized := true
var _day := ""
var _pending_placement := ""
var cfg: Dictionary = {}

func _ready() -> void:
	cfg = Registry.config.get("ads", {})
	remove_ads = FileAccess.file_exists("user://remove_ads.flag")
	if not bool(cfg.get("enabled", true)):
		provider = "none"
	elif OS.get_name() == "Android":
		for name: String in ["PoingGodotAdMob", "AdMob"]:
			if Engine.has_singleton(name):
				plugin = Engine.get_singleton(name)
				provider = "admob"
				break
		if plugin == null:
			provider = "none"
	_init_plugin()
	_apply_consent()

func set_sdk_adapter(adapter: Object) -> void:
	## Future real-SDK injection point (AdMob / mediation wrapper implementing
	## initialize(), load_interstitial(), show_interstitial(), load_rewarded(), show_rewarded()).
	plugin = adapter
	if adapter != null:
		provider = "admob"
		_init_plugin()
	else:
		provider = "stub"

func _init_plugin() -> void:
	if provider != "admob" or plugin == null:
		return
	if plugin.has_method("initialize"):
		plugin.initialize()
	if plugin.has_signal("rewarded_ad_user_earned_reward"):
		plugin.connect("rewarded_ad_user_earned_reward", func(_a = null, _b = null): _finish_rewarded(true))
	if plugin.has_signal("rewarded_ad_failed_to_load"):
		plugin.connect("rewarded_ad_failed_to_load", func(_a = null): _finish_rewarded(false))
	_load_ads()

func refresh_consent() -> void:
	_apply_consent()
	if provider == "admob" and plugin != null:
		_load_ads()

func _apply_consent() -> void:
	var consented := bool(Settings.get_value("privacy_consented", false))
	var personal := consented and bool(Settings.get_value("personalised_ads", false))
	last_consent_non_personalized = not personal
	if plugin == null:
		return
	for m: String in ["set_non_personalized_ads", "setNonPersonalizedAds"]:
		if plugin.has_method(m):
			plugin.call(m, last_consent_non_personalized)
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

func _in_cutscene() -> bool:
	if Missions.world == null:
		return false
	var cs: Variant = Missions.world.get("cutscenes")
	if cs != null and is_instance_valid(cs):
		return bool(cs.get("playing"))
	return false

func can_show_interstitial() -> bool:
	if provider == "none" or remove_ads:
		return false
	if Missions.active_id != "" or _in_cutscene():
		return false
	var t := GameState.play_time_sec
	if t < float(cfg.get("first_interstitial_after_sec", 600.0)):
		return false
	var min_gap: float = maxf(INTERSTITIAL_MIN_GAP_SEC, float(cfg.get("interstitial_min_gap_sec", INTERSTITIAL_MIN_GAP_SEC)))
	return t - last_interstitial_t >= min_gap

func maybe_show_interstitial(placement: String) -> bool:
	## Call at natural breaks (after a mission-passed screen or job).
	if not can_show_interstitial():
		return false
	last_interstitial_t = GameState.play_time_sec
	Analytics.event("ad_interstitial", {"placement": placement})
	interstitial_shown.emit(placement)
	if provider == "admob" and plugin and plugin.has_method("show_interstitial"):
		plugin.show_interstitial()
		Events.ad_finished.emit(placement, false)
		_load_ads()
	elif provider in ["stub", "debug"]:
		if DisplayServer.get_name() == "headless":
			Events.ad_finished.emit(placement, false)
		else:
			_stub_overlay("Ad (stub interstitial)", 1.5, func(): Events.ad_finished.emit(placement, false))
	return true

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
		Events.ad_finished.emit(placement, false)
		return
	rewarded_today += 1
	_pending_placement = placement
	Analytics.event("ad_rewarded", {"placement": placement})
	if provider == "admob" and plugin and plugin.has_method("show_rewarded"):
		plugin.show_rewarded()
	elif provider in ["stub", "debug"]:
		if DisplayServer.get_name() == "headless":
			_finish_rewarded(true)
		else:
			_stub_overlay("Ad (stub rewarded): reward milega!", 2.0, func(): _finish_rewarded(true))
	else:
		_finish_rewarded(false)

func request_rewarded_checkpoint_retry(on_retry: Callable) -> void:
	## Rewarded hook for free mission checkpoint retry.
	rewarded_done.connect(func(p: String, ok: bool):
		if p == "checkpoint_retry" and ok and on_retry.is_valid():
			on_retry.call(), CONNECT_ONE_SHOT)
	show_rewarded("checkpoint_retry")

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
		if f:
			f.store_string("1")
	elif FileAccess.file_exists("user://remove_ads.flag"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://remove_ads.flag"))

func _stub_overlay(text: String, secs: float, done: Callable) -> void:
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
	var was_paused: bool = get_tree().paused
	get_tree().paused = true
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().create_timer(secs, true, false, true).timeout
	get_tree().paused = was_paused
	layer.queue_free()
	done.call()
