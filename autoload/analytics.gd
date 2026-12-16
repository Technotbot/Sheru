extends Node
## Consent-gated stub analytics (v0.9 Play Store launch prep).
## Stays completely OFF until Settings["privacy_consented"] == true and
## Settings["analytics"] == true. Logs to memory (stub_events) and
## user://analytics.log (JSON lines), with a clean backend adapter hook.

const PATH := "user://analytics.log"
const MAX_MEM_LOG := 200

var session_start := 0
var stub_events: Array = []
var backend: Object = null
var _session_closed := false

func _ready() -> void:
	session_start = int(Time.get_unix_time_from_system())
	Events.mission_failed.connect(_on_mission_failed)
	Events.ad_finished.connect(_on_ad_finished)
	Events.cash_changed.connect(_on_cash_changed)

func set_backend(sdk_backend: Object) -> void:
	## Future real analytics SDK adapter implementing track(name: String, params: Dictionary).
	backend = sdk_backend

func is_enabled() -> bool:
	return bool(Settings.get_value("privacy_consented", false)) and bool(Settings.get_value("analytics", false))

func session_length_sec() -> int:
	return maxi(0, int(Time.get_unix_time_from_system()) - session_start)

func clear_stub_log() -> void:
	stub_events.clear()

func event(name: String, params: Dictionary = {}) -> bool:
	if not is_enabled():
		return false
	var rec := {"e": name, "t": int(Time.get_unix_time_from_system()), "p": params.duplicate(true)}
	stub_events.append(rec)
	if stub_events.size() > MAX_MEM_LOG:
		stub_events.pop_front()
	if backend != null and backend.has_method("track"):
		backend.call("track", name, params)
	var f := FileAccess.open(PATH, FileAccess.READ_WRITE if FileAccess.file_exists(PATH) else FileAccess.WRITE)
	if f != null:
		if f.get_length() > 2_000_000:
			f.close()
			f = FileAccess.open(PATH, FileAccess.WRITE)
		if f != null:
			f.seek_end()
			f.store_line(JSON.stringify(rec))
			f.close()
	return true

func end_session() -> void:
	if _session_closed:
		return
	_session_closed = true
	event("session_length", {"seconds": session_length_sec(), "os": OS.get_name()})

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		end_session()

func _on_mission_failed(id: String, reason: String) -> void:
	event("mission_fail", {"id": id, "reason": reason, "t": GameState.play_time_sec})

func _on_ad_finished(placement: String, success: bool) -> void:
	event("ad_watched", {"placement": placement, "success": success})

func _on_cash_changed(_wallet: int, delta: int, reason: String) -> void:
	if delta < 0 and reason.begins_with("shop:"):
		event("store_purchase", {"item": reason.substr(5), "spent": -delta})
