extends Node
## Versioned JSON saves in user://. Load validates and migrates by stable IDs.
## Save slots: 0 = autosave (mission complete), 1..3 = manual from safehouses.

const SLOT_FMT := "user://save_%d.json"
const SCHEMA := 1

var last_error := ""
var last_saved_unix := 0

func save_game(slot: int = 0, quiet: bool = false) -> bool:
	var keep_pos := GameState.last_position
	var keep_has := GameState.has_position
	if Missions.active_id != "":
		# mid-mission: everything earned so far is kept; on Continue the player
		# is back where this mission began, ready to play it again
		GameState.last_position = Missions.start_pos
		GameState.has_position = Missions.start_pos.y < 100.0 and Missions.start_pos != Vector3.ZERO
	var data := {
		"schema_version": SCHEMA,
		"game_version": ProjectSettings.get_setting("application/config/version", "0"),
		"world_build": "launch_map_v1",
		"saved_unix": int(Time.get_unix_time_from_system()),
		"state": GameState.to_dict(),
		"economy": Economy.to_dict(),
		"clock": Clock.to_dict(),
		"cast_set": str(Registry.config.get("active_cast_set", "reel")),
	}
	GameState.last_position = keep_pos
	GameState.has_position = keep_has
	# write to a temp file, then swap, so a crash mid-write never corrupts the save
	var path := SLOT_FMT % slot
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_error = "cannot write save (%s)" % error_string(FileAccess.get_open_error())
		if not quiet:
			Events.toast.emit("Save fail: " + last_error)
		return false
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err != OK:
		last_error = "cannot replace save (%s)" % error_string(err)
		if not quiet:
			Events.toast.emit("Save fail: " + last_error)
		return false
	last_saved_unix = int(Time.get_unix_time_from_system())
	if not quiet:
		Events.toast.emit("Game save ho gaya ✓" if Missions.active_id == "" else "Game save ✓ (mission shuru se chalega)")
	return true

func has_save(slot: int = 0) -> bool:
	return FileAccess.file_exists(SLOT_FMT % slot)

func load_game(slot: int = 0) -> bool:
	if not has_save(slot):
		last_error = "no save"
		return false
	var f := FileAccess.open(SLOT_FMT % slot, FileAccess.READ)
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		last_error = "corrupt save"
		return false
	var d: Dictionary = migrate(parsed)
	GameState.from_dict(d.get("state", {}))
	Economy.from_dict(d.get("economy", {}))
	Clock.from_dict(d.get("clock", {}))
	# drop missions that no longer exist; keep the rest by ID
	GameState.completed_missions = GameState.completed_missions.filter(func(id): return Registry.missions.has(id))
	return true

func migrate(d: Dictionary) -> Dictionary:
	var v := int(d.get("schema_version", 0))
	if v < 1:
		# v0 (pre-release) had wallet at top level
		if d.has("wallet"):
			d["economy"] = {"wallet": d["wallet"]}
		d["schema_version"] = 1
	return d

func delete_save(slot: int = 0) -> void:
	if has_save(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT_FMT % slot))
