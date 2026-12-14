extends Node
## Minimal local analytics. Logs events to user://analytics.log (JSON lines)
## so retention (D1/D7) and mission funnels can be measured in beta.
## To use Firebase or GameAnalytics later, forward `event()` to that SDK here.

const PATH := "user://analytics.log"
var session_start := 0

func _ready() -> void:
	session_start = int(Time.get_unix_time_from_system())
	event("session_start", {"os": OS.get_name()})

func event(name: String, params: Dictionary = {}) -> void:
	if not Settings.get_value("analytics", true):
		return
	var rec := {"e": name, "t": int(Time.get_unix_time_from_system()), "p": params}
	var f := FileAccess.open(PATH, FileAccess.READ_WRITE if FileAccess.file_exists(PATH) else FileAccess.WRITE)
	if f == null:
		return
	if f.get_length() > 2_000_000:
		f.close()
		f = FileAccess.open(PATH, FileAccess.WRITE)
	f.seek_end()
	f.store_line(JSON.stringify(rec))
	f.close()
