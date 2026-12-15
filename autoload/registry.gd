extends Node
## World registry: every piece of game content is data, loaded from res://data.
## Missions, saves and systems refer to content by stable string IDs only.
##
## Content packs: any folder under res://data/packs/<name>/ may contain the same
## files (cast.json, zones.json, vehicles.json, missions/*.json, ...). Pack entries
## are merged over the base data, so new zones, missions or vehicles can ship as a
## pack without touching the base files.

const DATA_DIR := "res://data"
const PACKS_DIR := "res://data/packs"

var config: Dictionary = {}
var cast_sets: Dictionary = {}
var cast: Dictionary = {}          # active cast: id -> character dict
var zones: Dictionary = {}
var layout: Dictionary = {}
var anchors: Dictionary = {}       # id -> {pos: Vector3, zone, kind, label}
var vehicles: Dictionary = {}
var items: Dictionary = {}
var factions: Dictionary = {}
var shops: Dictionary = {}
var shops_data: Dictionary = {}
var street_life: Dictionary = {}
var turf_cfg: Dictionary = {}
var turfs: Dictionary = {}
var safehouses: Dictionary = {}
var missions: Dictionary = {}      # id -> mission dict
var mission_order: Array = []      # ids sorted by "order"
var jobs: Dictionary = {}
var load_errors: Array = []

func _ready() -> void:
	load_all()

func load_all() -> void:
	load_errors.clear()
	config = _read_json(DATA_DIR + "/config.json")
	cast_sets = _read_json(DATA_DIR + "/cast.json").get("sets", {})
	zones = _read_json(DATA_DIR + "/zones.json").get("zones", {})
	layout = _read_json(DATA_DIR + "/world/layout.json")
	vehicles = _read_json(DATA_DIR + "/vehicles.json").get("classes", {})
	items = _read_json(DATA_DIR + "/items.json").get("items", {})
	factions = _read_json(DATA_DIR + "/factions.json").get("factions", {})
	street_life = _read_json(DATA_DIR + "/street_life.json")
	turf_cfg = _read_json(DATA_DIR + "/turf.json")
	turfs = turf_cfg.get("turfs", {})
	shops_data = _read_json(DATA_DIR + "/shops.json")
	shops = shops_data.get("shops", {})
	safehouses = _read_json(DATA_DIR + "/safehouses.json").get("safehouses", {})
	jobs = _read_json(DATA_DIR + "/jobs.json").get("jobs", {})
	_load_anchors(_read_json(DATA_DIR + "/world/anchors.json").get("anchors", {}))
	missions.clear()
	_load_missions_dir(DATA_DIR + "/missions")
	_load_packs()
	set_cast_set(str(config.get("active_cast_set", "reel")))
	_sort_missions()

func set_cast_set(set_id: String) -> void:
	## Swap the whole cast (names, looks) without touching missions or saves.
	var base: Dictionary = cast_sets.get("reel", {}).get("characters", {})
	var chosen: Dictionary = cast_sets.get(set_id, {}).get("characters", {})
	cast.clear()
	for id in base.keys():
		var c: Dictionary = base[id].duplicate(true)
		if chosen.has(id):
			c.merge(chosen[id], true)
		c["id"] = id
		cast[id] = c
	for id in chosen.keys():
		if not cast.has(id):
			var c2: Dictionary = chosen[id].duplicate(true)
			c2["id"] = id
			cast[id] = c2

func character(id: String) -> Dictionary:
	return cast.get(id, {"id": id, "name": id.capitalize(), "species": "dog", "body": "#9a8f80", "clothes": "#555555"})

func char_name(id: String) -> String:
	return str(character(id).get("name", id))

func format_text(text: String) -> String:
	## Replace {cast_id} tokens with the active display name, so a renamed cast
	## flows into every line of dialogue automatically.
	var out := text
	var start := out.find("{")
	var guard := 0
	while start != -1 and guard < 50:
		guard += 1
		var end := out.find("}", start)
		if end == -1:
			break
		var key := out.substr(start + 1, end - start - 1)
		if cast.has(key):
			out = out.substr(0, start) + char_name(key) + out.substr(end + 1)
			start = out.find("{", start)
		else:
			start = out.find("{", end)
	return out

func anchor_pos(id: String) -> Vector3:
	if anchors.has(id):
		return anchors[id]["pos"]
	push_warning("Unknown anchor: " + id)
	return Vector3.ZERO

func register_anchor(id: String, pos: Vector3, label: String = "") -> void:
	## Runtime anchors (interiors, generated spots). Same lookup as data anchors.
	anchors[id] = {"pos": pos, "zone": zone_at(pos), "kind": "runtime", "label": label, "clear_radius": 0.0, "prop": ""}

func has_anchor(id: String) -> bool:
	return anchors.has(id)

func zone_at(pos: Vector3) -> String:
	for zid in zones.keys():
		var r: Array = zones[zid].get("rect", [0, 0, 0, 0])   # [x_min, z_min, x_max, z_max]
		if pos.x >= r[0] and pos.x <= r[2] and pos.z >= r[1] and pos.z <= r[3]:
			return zid
	return ""

func vehicle_class(id: String) -> Dictionary:
	return vehicles.get(id, vehicles.get("hatchback", {}))

func mission(id: String) -> Dictionary:
	return missions.get(id, {})

# ---------------------------------------------------------------- loading

func _load_anchors(raw: Dictionary) -> void:
	for id in raw.keys():
		var a: Dictionary = raw[id]
		var p: Array = a.get("pos", [0, 0])
		var v := Vector3(float(p[0]), 0.0, float(p[1]))
		if p.size() >= 3:
			v = Vector3(float(p[0]), float(p[1]), float(p[2]))
		anchors[id] = {
			"pos": v,
			"zone": a.get("zone", ""),
			"kind": a.get("kind", "point"),
			"label": a.get("label", id),
			"clear_radius": float(a.get("clear_radius", 0.0)),
			"prop": a.get("prop", ""),
		}

func _load_missions_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for f in dir.get_files():
		var fname := f.trim_suffix(".remap")
		if not fname.ends_with(".json"):
			continue
		var m := _read_json(dir_path + "/" + fname)
		if m.has("id"):
			missions[m["id"]] = m

func _load_packs() -> void:
	var dir := DirAccess.open(PACKS_DIR)
	if dir == null:
		return
	for pack in dir.get_directories():
		var p := PACKS_DIR + "/" + pack
		_merge_into(zones, _read_json_opt(p + "/zones.json").get("zones", {}))
		_merge_into(vehicles, _read_json_opt(p + "/vehicles.json").get("classes", {}))
		_merge_into(items, _read_json_opt(p + "/items.json").get("items", {}))
		_merge_into(shops, _read_json_opt(p + "/shops.json").get("shops", {}))
		_merge_into(safehouses, _read_json_opt(p + "/safehouses.json").get("safehouses", {}))
		_merge_into(jobs, _read_json_opt(p + "/jobs.json").get("jobs", {}))
		_load_anchors(_read_json_opt(p + "/anchors.json").get("anchors", {}))
		var cs: Dictionary = _read_json_opt(p + "/cast.json").get("sets", {})
		for set_id in cs.keys():
			if not cast_sets.has(set_id):
				cast_sets[set_id] = {"characters": {}}
			_merge_into(cast_sets[set_id]["characters"], cs[set_id].get("characters", {}))
		_load_missions_dir(p + "/missions")

func _merge_into(target: Dictionary, extra: Dictionary) -> void:
	for k in extra.keys():
		target[k] = extra[k]

func _sort_missions() -> void:
	mission_order = missions.keys()
	mission_order.sort_custom(func(a, b): return int(missions[a].get("order", 0)) < int(missions[b].get("order", 0)))

func _read_json_opt(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return _read_json(path)

func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		load_errors.append("Missing data file: " + path)
		push_error("Missing data file: " + path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		load_errors.append("Bad JSON: " + path)
		push_error("Bad JSON: " + path)
		return {}
	return parsed


## A random street cop: one of the officer_N uniforms (different animals,
## men and women) so patrols don't look like clones. Falls back to "officer".
func turf_at(pos: Vector3) -> String:
	for tid: String in turfs.keys():
		var r: Array = turfs[tid].get("rect", [0, 0, 0, 0])
		if pos.x >= float(r[0]) and pos.z >= float(r[1]) and pos.x <= float(r[2]) and pos.z <= float(r[3]):
			return tid
	return ""

func random_officer() -> String:
	var ids: Array = []
	for k: String in cast.keys():
		if k.begins_with("officer_"):
			ids.append(k)
	if ids.is_empty():
		return "officer"
	return str(ids[randi() % ids.size()])
