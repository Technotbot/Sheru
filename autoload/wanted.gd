extends Node
## Wanted level v2 (0..6 stars, heat-based). Part I police never use firearms:
## stars raise unit count, search radius and pursuit pressure only.
##
## Heat model (data/wanted.json):
## - Incidents, not hits: repeated blows to the same victim within incident_window_sec
##   raise that single incident's severity instead of adding stars per slap.
## - Civilian witnesses need line-of-sight + ~120 deg facing within ~35 m and must
##   complete a 3-5.5 s phone call before police hear about it (police seeing a
##   crime directly = immediate heat/star).
## - When no officer sees Sheru, Wanted enters search phase (flashing stars +
##   search circle on minimap) until unseen_time reaches search_time().

const MAX_STARS := 6

var stars: int = 0
var heat: float = 0.0
var last_seen_pos: Vector3 = Vector3.ZERO
var unseen_time: float = 0.0
var player_seen: bool = false
var searching: bool = false
var enabled: bool = true

var _cfg: Dictionary = {}
var _incidents: Dictionary = {}      # victim_id -> {"t": float, "max_heat": float, "committed": float}
var _active_calls: Dictionary = {}   # caller_instance_id -> true
var _pending_report: Dictionary = {} # incident_key -> {"kind": String, "pos": Vector3, "victim_id": int, "target_heat": float}

func _ready() -> void:
	_reload_cfg()
	Events.crime_committed.connect(_on_crime)

func _reload_cfg() -> void:
	var loaded: Dictionary = Registry._read_json("res://data/wanted.json")
	if not loaded.is_empty():
		_cfg = loaded

func _ensure_cfg() -> Dictionary:
	if _cfg.is_empty():
		_reload_cfg()
	return _cfg

func _crime_cfg(kind: String) -> Dictionary:
	var crimes: Dictionary = _ensure_cfg().get("crimes", {})
	var raw: Variant = crimes.get(kind, crimes.get("assault", {}))
	return raw as Dictionary if typeof(raw) == TYPE_DICTIONARY else {}

func search_radius() -> float:
	if stars <= 0:
		return 0.0
	var s: Dictionary = _ensure_cfg().get("search", {})
	return float(s.get("base_radius_m", 55.0)) + float(s.get("per_star_radius_m", 35.0)) * float(stars)

func search_time() -> float:
	if stars <= 0:
		return 0.0
	var s: Dictionary = _ensure_cfg().get("search", {})
	var arr: Array = s.get("time_per_star", [0.0, 10.0, 14.0, 19.0, 24.0, 30.0, 38.0])
	if stars < arr.size():
		return float(arr[stars])
	return 10.0 + 4.5 * float(stars)

func witness_leave_cancel_dist() -> float:
	var w: Dictionary = _ensure_cfg().get("witness", {})
	return float(w.get("leave_cancel_dist_m", 55.0))

func vision_range() -> float:
	var pv: Dictionary = _ensure_cfg().get("police_vision", {})
	var is_night := Clock.time_of_day >= 19.5 or Clock.time_of_day < 5.5
	var base := float(pv.get("night_range_m", 26.0)) if is_night else float(pv.get("day_range_m", 40.0))
	if Clock.weather == "rain":
		base *= float(pv.get("rain_mult", 0.72))
	return base

func vision_fov_deg() -> float:
	var pv: Dictionary = _ensure_cfg().get("police_vision", {})
	return float(pv.get("fov_deg", 60.0))

func units_for_stars() -> Dictionary:
	var base := {"foot": 0, "cars": 0}
	match stars:
		0: base = {"foot": 0, "cars": 0}
		1: base = {"foot": 1, "cars": 0}
		2: base = {"foot": 2, "cars": 1}
		3: base = {"foot": 2, "cars": 2}
		4: base = {"foot": 3, "cars": 3}
		5: base = {"foot": 3, "cars": 4}
		_: base = {"foot": 4, "cars": 5}
	var k := Settings.difficulty_mult("police")
	if stars > 0:
		base["foot"] = maxi(1, int(round(base["foot"] * k)))
		base["cars"] = int(round(base["cars"] * k))
	return base

func is_witness_calling() -> bool:
	return not _active_calls.is_empty()

func set_witness_calling(caller_id: int, active: bool) -> void:
	var was := not _active_calls.is_empty()
	if active:
		_active_calls[caller_id] = true
	else:
		_active_calls.erase(caller_id)
	var now_on := not _active_calls.is_empty()
	if was != now_on:
		Events.witness_reporting.emit(now_on)

func can_unit_see(unit: Node3D, target_pos: Vector3, range_override: float = -1.0, fov_override: float = -1.0) -> bool:
	## Shared cone + distance + raycast line-of-sight check for police & civilian witnesses.
	if unit == null or not is_instance_valid(unit):
		return false
	var pv: Dictionary = _ensure_cfg().get("police_vision", {})
	var max_r: float = range_override if range_override > 0.0 else vision_range()
	var fov: float = fov_override if fov_override > 0.0 else vision_fov_deg()
	var close_r: float = float(pv.get("close_sense_m", 6.0))
	var delta_v := target_pos - unit.global_position
	var flat := Vector3(delta_v.x, 0.0, delta_v.z)
	var dist := flat.length()
	if dist > max_r:
		return false
	if dist > close_r:
		var fwd := -unit.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length() > 0.01:
			var dot := fwd.normalized().dot(flat.normalized())
			var min_dot := cos(deg_to_rad(fov * 0.5))
			if dot < min_dot:
				return false
	return _has_los(unit, target_pos)

func _has_los(unit: Node3D, target_pos: Vector3) -> bool:
	var world_3d := unit.get_world_3d()
	if world_3d == null:
		return true
	var space := world_3d.direct_space_state
	if space == null:
		return true
	var from_p := unit.global_position + Vector3(0, 1.55, 0)
	var to_p := target_pos + Vector3(0, 1.6, 0)   # head height: a kerb or divider never hides a whole person
	var q := PhysicsRayQueryParameters3D.create(from_p, to_p, 1)
	# a car's windows don't hide its driver: ignore the player's own vehicle
	# the looker, the player and the player's car (windows) never block the view
	var ex: Array[RID] = []
	if unit is CollisionObject3D:
		ex.append((unit as CollisionObject3D).get_rid())
	var pl := get_tree().get_first_node_in_group("player") if get_tree() else null
	if pl is CollisionObject3D:
		ex.append((pl as CollisionObject3D).get_rid())
	if pl and pl.get("vehicle") is CollisionObject3D:
		ex.append((pl.get("vehicle") as CollisionObject3D).get_rid())
	q.exclude = ex
	return space.intersect_ray(q).is_empty()

func report_seen(pos: Vector3) -> void:
	## Police units call this whenever they visually spot the player.
	player_seen = true
	searching = false
	last_seen_pos = pos
	unseen_time = 0.0

func _process(delta: float) -> void:
	if stars <= 0:
		searching = false
		if heat > 0.0:
			var decay := float(_ensure_cfg().get("minor_heat_decay_per_sec", 1.2))
			heat = maxf(0.0, heat - decay * delta)
		_prune_incidents()
		return
	if player_seen:
		player_seen = false
		searching = false
	else:
		searching = true
		var mult := 1.0
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		if pl and pl.global_position.distance_to(last_seen_pos) > search_radius():
			var s_cfg: Dictionary = _ensure_cfg().get("search", {})
			mult = float(s_cfg.get("outside_radius_speed_mult", 1.75))
		unseen_time += delta * mult
		if unseen_time >= search_time():
			clear()
			Events.toast.emit("Police ne peecha chhod diya. You lost them.")

func _prune_incidents() -> void:
	var win := float(_ensure_cfg().get("incident_window_sec", 20.0))
	var now := Time.get_ticks_msec() / 1000.0
	for k: Variant in _incidents.keys():
		var inc: Dictionary = _incidents[k] as Dictionary
		if now - float(inc.get("t", 0.0)) > win:
			_incidents.erase(k)

func _on_crime(kind: String, pos: Vector3, victim: Node) -> void:
	if not enabled:
		return
	var tree := get_tree()
	if tree:
		var world := tree.get_first_node_in_group("world")
		if world and world.get("cutscenes") and (world.get("cutscenes") as Node).get("playing"):
			return

	var cd: Dictionary = _crime_cfg(kind)
	if cd.is_empty():
		return

	# Self-defense against an aggressive civilian/fighter (police excluded)
	if victim != null and is_instance_valid(victim) and bool(victim.get("provoked_player")) and not victim.is_in_group("police"):
		return

	var base_heat := float(cd.get("heat", 10.0))
	var police_seen := bool(cd.get("police_instant", false)) or _police_witnessed(pos)

	# Gang-turf fights with no civilian nearby produce minimal heat unless police see them
	if victim != null and is_instance_valid(victim) and victim.get("role") == "gang" and not police_seen:
		var near_civ := false
		if tree:
			for n in tree.get_nodes_in_group("witness"):
				if n is NPC and (n as NPC).role == "ped" and not (n as NPC).dead and (n as NPC).global_position.distance_to(pos) <= 35.0:
					near_civ = true
					break
		if not near_civ:
			base_heat *= float(cd.get("gang_mult", 0.25))

	# Per-victim incident tracking (~20 s window): multiple slaps in one fight only
	# raise severity up to the new crime's heat instead of adding stars per hit.
	var inc_key: int = victim.get_instance_id() if (victim != null and is_instance_valid(victim)) else -int(round(pos.x * 31.0 + pos.z))
	var now := Time.get_ticks_msec() / 1000.0
	var win := float(_ensure_cfg().get("incident_window_sec", 20.0))
	var inc: Dictionary = _incidents.get(inc_key, {}) as Dictionary
	if inc.is_empty() or (now - float(inc.get("t", 0.0)) > win):
		inc = {"t": now, "max_heat": base_heat, "committed": 0.0}
	else:
		inc["t"] = now
		inc["max_heat"] = maxf(float(inc.get("max_heat", 0.0)), base_heat)
	_incidents[inc_key] = inc

	# Completed carjack owner report ("vehicle_theft" emitted after caller finished phone call)
	if kind == "vehicle_theft" and victim != null and is_instance_valid(victim) and victim is NPC and (victim as NPC).carjack_reaction != "":
		commit_witness_report(kind, pos, inc_key)
		return

	if police_seen:
		var min_star := int(cd.get("instant_star_if_police", 1))
		_commit_incident_heat(inc_key, pos, min_star)
		return

	# Civilian witness must spot it (LOS + ~120 deg FOV + <= 35m) & finish phone call.
	_dispatch_civilian_witnesses(kind, pos, victim, inc_key)

func _police_witnessed(pos: Vector3) -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for n in tree.get_nodes_in_group("police"):
		if n is NPC and not (n as NPC).dead and can_unit_see(n as Node3D, pos):
			return true
	for v in tree.get_nodes_in_group("vehicles"):
		if v is Vehicle and (v as Vehicle).ai is PoliceDriver and can_unit_see(v as Node3D, pos):
			return true
	return false

func _dispatch_civilian_witnesses(kind: String, pos: Vector3, victim: Node, inc_key: int) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var w_cfg: Dictionary = _ensure_cfg().get("witness", {})
	var w_range := float(w_cfg.get("range_m", 35.0))
	var w_fov := float(w_cfg.get("fov_deg", 120.0))
	var cmin := float(w_cfg.get("call_time_min", 3.0))
	var cmax := float(w_cfg.get("call_time_max", 5.5))
	var max_callers := int(w_cfg.get("max_callers", 2))

	var pl := tree.get_first_node_in_group("player") as Node3D
	var candidates: Array[NPC] = []
	for n in tree.get_nodes_in_group("witness"):
		if not (n is NPC):
			continue
		var npc := n as NPC
		if npc == victim or npc.role != "ped" or npc.dead or npc.state == "flee" or npc.activity == "police_call":
			continue
		if can_unit_see(npc, pos, w_range, w_fov):
			candidates.append(npc)

	candidates.sort_custom(func(a: NPC, b: NPC) -> bool:
		return a.global_position.distance_squared_to(pos) < b.global_position.distance_squared_to(pos)
	)

	var callers := 0
	for npc in candidates:
		if callers >= max_callers:
			break
		var dur := randf_range(cmin, cmax)
		if npc.has_method("start_crime_call"):
			npc.start_crime_call(pl, dur, kind, pos, inc_key)
			callers += 1

func commit_witness_report(kind: String, pos: Vector3, inc_key: int) -> void:
	if not enabled:
		return
	if not _incidents.has(inc_key):
		var base_h := float(_crime_cfg(kind).get("heat", 25.0))
		_incidents[inc_key] = {"t": Time.get_ticks_msec() / 1000.0, "max_heat": base_h, "committed": 0.0}
	_commit_incident_heat(inc_key, pos, 0)

func _commit_incident_heat(inc_key: int, pos: Vector3, min_police_star: int) -> void:
	var inc: Dictionary = _incidents.get(inc_key, {}) as Dictionary
	var want_h: float = float(inc.get("max_heat", 0.0))
	var done_h: float = float(inc.get("committed", 0.0))
	var delta_h: float = maxf(0.0, want_h - done_h)
	inc["committed"] = maxf(done_h, want_h)
	_incidents[inc_key] = inc

	if delta_h > 0.0:
		heat += delta_h
	var target_stars := _stars_for_heat(heat)
	if min_police_star > 0 and target_stars < min_police_star:
		var thr := _heat_threshold(min_police_star)
		heat = maxf(heat, thr)
		target_stars = min_police_star
	if target_stars > stars:
		set_stars(target_stars)
	if stars > 0:
		last_seen_pos = pos
		unseen_time = 0.0
		searching = false

func _heat_threshold(star: int) -> float:
	var arr: Array = _ensure_cfg().get("heat_per_star", [0, 25, 50, 75, 100, 130, 165])
	var s := clampi(star, 0, arr.size() - 1)
	return float(arr[s])

func _stars_for_heat(h: float) -> int:
	var arr: Array = _ensure_cfg().get("heat_per_star", [0, 25, 50, 75, 100, 130, 165])
	var res := 0
	for i in range(1, arr.size()):
		if h >= float(arr[i]):
			res = i
	return clampi(res, 0, MAX_STARS)

func set_stars(n: int) -> void:
	n = clampi(n, 0, MAX_STARS)
	heat = maxf(heat, _heat_threshold(n))
	if n > 0 and last_seen_pos == Vector3.ZERO:
		var tree := get_tree()
		if tree:
			var pl := tree.get_first_node_in_group("player") as Node3D
			if pl:
				last_seen_pos = pl.global_position
	if n == 0:
		heat = 0.0
		searching = false
		unseen_time = 0.0
	if n != stars:
		stars = n
		Events.wanted_changed.emit(stars)

func clear() -> void:
	unseen_time = 0.0
	player_seen = false
	searching = false
	heat = 0.0
	last_seen_pos = Vector3.ZERO
	_incidents.clear()
	_pending_report.clear()
	var had_call := not _active_calls.is_empty()
	_active_calls.clear()
	if had_call:
		Events.witness_reporting.emit(false)
	set_stars(0)
