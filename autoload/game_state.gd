extends Node
## Persistent story and progression state. Everything here is saved.
## Money lives in Economy; wanted level is session-only (not saved).

var flags: Dictionary = {}               # flag -> true
var unlocks: Dictionary = {}             # unlock id -> true
var completed_missions: Array = []
var chapter: int = 1
var story_month: int = 1
var inventory: Array = []                # item ids
var equipped: String = "fists"
var faction_standing: Dictionary = {}
var turf_owner: Dictionary = {}         # turf id -> faction id (v0.6)
var crew_loyalty: Dictionary = {}
var contacts: Array = []
var current_safehouse: String = ""
var owned_vehicles: Array = []           # [{id, class, color, safehouse}]
var leased_properties: Array = []
var evidence_flags: Dictionary = {}
var play_time_sec: float = 0.0
var first_launch_unix: int = 0
var last_daily_reset: String = ""
var daily_jobs_done: Array = []
var player_health: float = 100.0
var last_position: Vector3 = Vector3.ZERO
var has_position: bool = false
var part1_complete: bool = false

func _ready() -> void:
	new_game()

func _process(delta: float) -> void:
	play_time_sec += delta

func new_game() -> void:
	flags.clear()
	unlocks.clear()
	completed_missions.clear()
	chapter = 1
	story_month = 1
	inventory = ["fists"]
	equipped = "fists"
	faction_standing.clear()
	for f in Registry.factions.keys():
		faction_standing[f] = int(Registry.factions[f].get("start", 0))
	turf_owner.clear()
	for tid: String in Registry.turfs.keys():
		turf_owner[tid] = str(Registry.turfs[tid].get("owner", ""))
	crew_loyalty.clear()
	contacts.clear()
	current_safehouse = ""
	owned_vehicles.clear()
	leased_properties.clear()
	evidence_flags.clear()
	play_time_sec = 0.0
	first_launch_unix = int(Time.get_unix_time_from_system())
	last_daily_reset = ""
	daily_jobs_done.clear()
	player_health = 100.0
	has_position = false
	part1_complete = false

func set_flag(flag: String) -> void:
	if not flags.has(flag):
		flags[flag] = true
		Events.flag_set.emit(flag)

func has_flag(flag: String) -> bool:
	return flags.has(flag)

func grant_unlock(id: String) -> void:
	if not unlocks.has(id):
		unlocks[id] = true
		Events.unlock_granted.emit(id)

func is_unlocked(id: String) -> bool:
	return unlocks.has(id)

func change_standing(faction_id: String, delta: int) -> void:
	var v: int = clampi(int(faction_standing.get(faction_id, 0)) + delta, -100, 100)
	faction_standing[faction_id] = v
	Events.standing_changed.emit(faction_id, v)

func add_contact(cast_id: String) -> void:
	if not contacts.has(cast_id):
		contacts.append(cast_id)

func give_item(item_id: String) -> bool:
	## All item grants go through WeaponPolicy. Returns false if blocked.
	if not WeaponPolicy.can_grant(item_id, "grant"):
		return false
	if not inventory.has(item_id):
		inventory.append(item_id)
	return true

func is_mission_done(id: String) -> bool:
	return completed_missions.has(id)

func to_dict() -> Dictionary:
	return {
		"flags": flags.keys(),
		"unlocks": unlocks.keys(),
		"completed_missions": completed_missions,
		"chapter": chapter,
		"story_month": story_month,
		"inventory": inventory,
		"equipped": equipped,
		"faction_standing": faction_standing,
		"turf_owner": turf_owner,
		"crew_loyalty": crew_loyalty,
		"contacts": contacts,
		"current_safehouse": current_safehouse,
		"owned_vehicles": owned_vehicles,
		"leased_properties": leased_properties,
		"evidence_flags": evidence_flags,
		"play_time_sec": play_time_sec,
		"first_launch_unix": first_launch_unix,
		"last_daily_reset": last_daily_reset,
		"daily_jobs_done": daily_jobs_done,
		"player_health": player_health,
		"last_position": [last_position.x, last_position.y, last_position.z],
		"has_position": has_position,
		"part1_complete": part1_complete,
	}

func from_dict(d: Dictionary) -> void:
	new_game()
	for f in d.get("flags", []):
		flags[str(f)] = true
	for u in d.get("unlocks", []):
		unlocks[str(u)] = true
	completed_missions = Array(d.get("completed_missions", [])).map(func(x): return str(x))
	chapter = int(d.get("chapter", 1))
	story_month = int(d.get("story_month", 1))
	inventory = []
	for it in d.get("inventory", ["fists"]):
		# Saved inventory is re-validated: forbidden items are stripped on load.
		if WeaponPolicy.can_grant(str(it), "save_load"):
			inventory.append(str(it))
	if not inventory.has("fists"):
		inventory.append("fists")
	equipped = str(d.get("equipped", "fists"))
	if not inventory.has(equipped):
		equipped = "fists"
	var fs: Dictionary = d.get("faction_standing", {})
	for k in fs.keys():
		faction_standing[k] = clampi(int(fs[k]), -100, 100)
	var to: Dictionary = d.get("turf_owner", {})
	for k in to.keys():
		if Registry.turfs.has(k):
			turf_owner[k] = str(to[k])
	crew_loyalty = d.get("crew_loyalty", {})
	contacts = Array(d.get("contacts", []))
	current_safehouse = str(d.get("current_safehouse", ""))
	owned_vehicles = Array(d.get("owned_vehicles", []))
	leased_properties = Array(d.get("leased_properties", []))
	evidence_flags = d.get("evidence_flags", {})
	play_time_sec = float(d.get("play_time_sec", 0.0))
	first_launch_unix = int(d.get("first_launch_unix", first_launch_unix))
	last_daily_reset = str(d.get("last_daily_reset", ""))
	daily_jobs_done = Array(d.get("daily_jobs_done", []))
	player_health = clampf(float(d.get("player_health", 100.0)), 1.0, 100.0)
	var lp: Array = d.get("last_position", [0, 0, 0])
	last_position = Vector3(float(lp[0]), float(lp[1]), float(lp[2]))
	has_position = bool(d.get("has_position", false))
	part1_complete = bool(d.get("part1_complete", false))
