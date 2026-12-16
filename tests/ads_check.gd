extends Node
## Headless check for T10 AdService frequency/context gating & Analytics consent.
## Run: godot --headless --path . res://tests/ads_check.tscn
## Prints "ADS ok" or "ADS FAIL <reason>".

var _errors: Array = []

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_errors.append(msg)

func _ready() -> void:
	var old_consented: Variant = Settings.get_value("privacy_consented", false)
	var old_ana: Variant = Settings.get_value("analytics", false)
	var old_ads: Variant = Settings.get_value("personalised_ads", false)
	var old_t: float = GameState.play_time_sec
	var old_m: String = Missions.active_id
	var old_provider: String = AdService.provider
	var old_rem: bool = AdService.remove_ads
	var old_last: float = AdService.last_interstitial_t
	var old_rew: int = AdService.rewarded_today

	# 1. Consent gating on Analytics: OFF until user agrees
	Settings.values["privacy_consented"] = false
	Settings.values["analytics"] = false
	Analytics.clear_stub_log()
	_check(not Analytics.is_enabled(), "analytics must be off before privacy_consented")
	_check(not Analytics.event("mission_start", {"id": "P0"}), "event() should return false when unconsented")
	_check(Analytics.stub_events.is_empty(), "stub log must stay empty before consent")

	Settings.values["privacy_consented"] = true
	Settings.values["analytics"] = false
	_check(not Analytics.is_enabled(), "analytics must stay off if consented=true but analytics=false")
	_check(not Analytics.event("mission_start", {"id": "P0"}), "event() blocked when analytics=false")

	Settings.values["analytics"] = true
	_check(Analytics.is_enabled(), "analytics enabled after consent + analytics=true")
	_check(Analytics.event("mission_start", {"id": "P0"}), "mission_start logged when consented")
	_check(Analytics.event("mission_complete", {"id": "P0"}), "mission_complete logged when consented")
	Events.mission_failed.emit("M01", "test")
	Events.ad_finished.emit("job_double", true)
	Events.cash_changed.emit(100, -25, "shop:chai")
	_check(Analytics.stub_events.size() == 5, "expected 5 logged events, got %d" % Analytics.stub_events.size())

	# 2. Interstitial gating: mission, cutscene, 6-minute (360 s) gap
	AdService.provider = "stub"
	AdService.remove_ads = false
	AdService.last_interstitial_t = -10000.0
	GameState.play_time_sec = 900.0
	Missions.active_id = "M01"
	_check(not AdService.can_show_interstitial(), "interstitial blocked during mission")
	Missions.active_id = ""
	_check(AdService.can_show_interstitial(), "interstitial allowed outside mission after threshold")
	var shown1: bool = AdService.maybe_show_interstitial("mission_passed")
	_check(shown1, "first interstitial should trigger")

	# Within 6 minutes (359 s): must be blocked
	GameState.play_time_sec = 900.0 + 359.0
	_check(not AdService.can_show_interstitial(), "interstitial blocked before 6-minute (360s) cooldown")
	# At >= 360 s (6 minutes): allowed again
	GameState.play_time_sec = 900.0 + 360.0
	_check(AdService.can_show_interstitial(), "interstitial allowed after 360s")

	# 3. Rewarded hook & daily cap
	AdService.rewarded_today = 0
	var got_reward := [false]
	AdService.request_rewarded_checkpoint_retry(func(): got_reward[0] = true)
	_check(got_reward[0], "rewarded checkpoint_retry stub should invoke callback")
	_check(AdService.rewarded_today == 1, "rewarded count incremented")
	AdService.rewarded_today = int(AdService.cfg.get("rewarded_daily_cap", 12))
	_check(not AdService.can_show_rewarded(), "rewarded daily cap blocks extra ads")
	AdService.remove_ads = true
	_check(not AdService.can_show_interstitial(), "remove_ads blocks interstitials")
	Analytics.end_session()
	var saw_session := false
	for rec_v: Variant in Analytics.stub_events:
		if str((rec_v as Dictionary).get("e", "")) == "session_length":
			saw_session = true
	_check(saw_session, "session_length event logged on end_session when consented")

	# Restore settings cleanly
	Settings.values["privacy_consented"] = old_consented
	Settings.values["analytics"] = old_ana
	Settings.values["personalised_ads"] = old_ads
	GameState.play_time_sec = old_t
	Missions.active_id = old_m
	AdService.provider = old_provider
	AdService.remove_ads = old_rem
	AdService.last_interstitial_t = old_last
	AdService.rewarded_today = old_rew

	if _errors.is_empty():
		print("ADS ok")
		get_tree().quit(0)
	else:
		for e in _errors:
			print("ADS FAIL ", e)
		get_tree().quit(1)
