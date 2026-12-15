class_name GangTurf
extends Node
## v0.6 gang turf. Seven gangs own areas of the city (data/turf.json, owners
## saved in GameState.turf_owner). Around Sheru it keeps a few crews of the
## owning gang hanging out on the street in their colours; their attitude
## follows his standing with that gang. Knock out enough of a gang's members
## on their turf and a war starts: waves come at him, and if he wins the turf
## flips to Safed Panja (only once the story has reached that gang). Rivals
## counter-attack turf he holds, and crews brawl with rival gangs at borders.
## Off during missions so story scenes are never crowded by gangs.

var world: Node
var rng := RandomNumberGenerator.new()
var cfg: Dictionary
var current := ""
var war := {}              # {turf, owner, wave, members: Array[NPC]}
var attack := {}           # {turf, gang, members, t, away_t}
var _ko := {}              # turf -> knockouts by Sheru in the last few minutes
var _ko_t := {}
var _t := 0.0
var _attack_t := 0.0
var _skirmish_t := 0.0
var enabled := true

func setup(w: Node) -> void:
	world = w
	cfg = Registry.turf_cfg
	rng.randomize()
	if GameState.turf_owner.is_empty():
		for tid: String in Registry.turfs.keys():
			GameState.turf_owner[tid] = str(Registry.turfs[tid].get("owner", ""))

func owner_of(tid: String) -> String:
	return str(GameState.turf_owner.get(tid, ""))

func can_capture(tid: String) -> bool:
	var need := str(Registry.turfs.get(tid, {}).get("capture_after", ""))
	if need == "" or need == "PART2":
		return need == ""
	return GameState.is_mission_done(need)

func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or not enabled:
		return
	for n in get_tree().get_nodes_in_group("gang"):
		(n as NPC).gang_tick(delta, player)
	_t += delta
	if _t < 0.5:
		return
	var step := _t
	_t = 0.0
	var busy := Missions.active_id != ""
	var tid := Registry.turf_at(player.global_position)
	if tid != current:
		current = tid
		if tid != "" and not busy:
			_announce(tid)
	_cull(player)
	if busy:
		return
	if not war.is_empty():
		_war_tick(player)
	elif not attack.is_empty():
		_attack_tick(player, step)
	elif tid != "":
		_keep_crews(player, tid)
	_attack_t += step
	_skirmish_t += step
	var ca: Dictionary = cfg.get("counter_attack", {})
	if _attack_t > float(ca.get("every", 240)) and war.is_empty() and attack.is_empty():
		_attack_t = 0.0
		if rng.randf() < float(ca.get("chance", 0.5)):
			_try_counter_attack(player)
	var sk: Dictionary = cfg.get("skirmish", {})
	if _skirmish_t > float(sk.get("every", 90)) and war.is_empty():
		_skirmish_t = 0.0
		if rng.randf() < float(sk.get("chance", 0.35)):
			_try_skirmish(player, float(sk.get("border", 70)))

func _announce(tid: String) -> void:
	var o := owner_of(tid)
	var fname := str(Registry.factions.get(o, {}).get("name", o))
	var st := int(GameState.faction_standing.get(o, 0))
	var mood := "dost" if st >= 30 or o == "safed_panja" else ("dushman" if st <= -30 else "neutral")
	Events.toast.emit("%s — %s ka ilaaka (%s)" % [str(Registry.turfs[tid]["name"]), fname, mood])

# ------------------------------------------------------------ crews

func _member_ids(fac: String) -> Array:
	var ids: Array = []
	for k: String in Registry.cast.keys():
		if k.begins_with("gang_" + fac + "_"):
			ids.append(k)
	return ids

func _spawn_member(fac: String, pos: Vector3) -> NPC:
	var ids := _member_ids(fac)
	if ids.is_empty():
		return null
	var n: NPC = world.spawn_npc(ids[rng.randi() % ids.size()], pos, "gang")
	if fac != "safed_panja":
		n.gang_knocked.connect(_on_knocked)
	return n

func _spot(near: Vector3, rmin: float, rmax: float, in_turf := "") -> Variant:
	var g: RoadGraph = world.graph
	var nodes := g.nodes_within(near, rmax + 40.0)
	for i in 10:
		if nodes.is_empty():
			return null
		var na: int = nodes[rng.randi() % nodes.size()]
		if g.adj[na].is_empty():
			continue
		var nb: int = g.adj[na][rng.randi() % g.adj[na].size()]
		var p := g.sidewalk_point(na, nb, rng.randf(), 1.0 if rng.randf() < 0.5 else -1.0)
		var d := p.distance_to(near)
		if d < rmin or d > rmax:
			continue
		if in_turf != "" and Registry.turf_at(p) != in_turf:
			continue
		return p
	return null

func _keep_crews(player: Node3D, tid: String) -> void:
	var o := owner_of(tid)
	var mx: int = int(cfg.get("members_max", {}).get(Settings.quality_tier(), 6))
	var have := 0
	for n in get_tree().get_nodes_in_group("gang"):
		if not (n as NPC).dead:
			have += 1
	if have + 3 > mx:
		return
	var p: Variant = _spot(player.global_position, 30.0, 60.0, tid)
	if p == null:
		return
	var crew := 2 + rng.randi() % 2
	var members: Array[NPC] = []
	for i in crew:
		var off := Vector3(cos(i * 2.1) * 1.3, 0, sin(i * 2.1) * 1.3)
		var n := _spawn_member(o, (p as Vector3) + off)
		if n:
			members.append(n)
	# a crew faces in: they're hanging out together
	for n in members:
		n.face_target = members[0] if n != members[0] else (members[1] if members.size() > 1 else null)
		n.model.pose = "talk" if rng.randf() < 0.5 else "stand"

func _cull(player: Node3D) -> void:
	for n in get_tree().get_nodes_in_group("gang"):
		var g := n as NPC
		if g.mission_tag != "":
			continue
		var lim := 120.0 if (war.is_empty() and attack.is_empty()) else 220.0
		if g.global_position.distance_to(player.global_position) > lim or (Missions.active_id != "" and g.global_position.distance_to(player.global_position) > 30.0):
			g.queue_free()

# ------------------------------------------------------------ wars

func _on_knocked(n: NPC) -> void:
	if not is_instance_valid(n) or not war.is_empty():
		return
	var tid := Registry.turf_at(n.global_position)
	if tid == "" or owner_of(tid) != n.faction or n.faction == "safed_panja":
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_ko_t.get(tid, 0.0)) > 180.0:
		_ko[tid] = 0
	_ko_t[tid] = now
	_ko[tid] = int(_ko.get(tid, 0)) + 1
	if int(_ko[tid]) >= int(cfg.get("war", {}).get("trigger_knockouts", 5)):
		_ko[tid] = 0
		_start_war(tid)

func _start_war(tid: String) -> void:
	var o := owner_of(tid)
	var fname := str(Registry.factions.get(o, {}).get("name", o))
	if not can_capture(tid):
		Events.toast.emit("%s ab gussa hai. Par %s ka waqt abhi nahi aaya (story aage badhao)." % [fname, str(Registry.turfs[tid]["name"])])
		return
	war = {"turf": tid, "owner": o, "wave": 0, "members": []}
	Events.toast.emit("GANG WAR! %s ke liye %s se takkar." % [str(Registry.turfs[tid]["name"]), fname])
	Audio.play("crowd_gasp", null, -2.0)
	Music.play_score("fight", 1.0, -5.0)
	for n in get_tree().get_nodes_in_group("gang"):
		if (n as NPC).faction == o:
			(n as NPC).gang_war = true
	_next_wave()

func _next_wave() -> void:
	var waves: Array = cfg.get("war", {}).get("waves", [3, 4, 5])
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var w := int(war["wave"])
	if w >= waves.size():
		_win_war()
		return
	war["wave"] = w + 1
	var mem: Array = []
	for i in int(waves[w]):
		var p: Variant = _spot(player.global_position, 22.0, 40.0)
		if p == null:
			p = player.global_position + Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(18, 26))
		var n := _spawn_member(str(war["owner"]), p)
		if n:
			n.gang_war = true
			n.target = player
			n.state = "chase"
			n.model.pose = "fight"
			mem.append(n)
	war["members"] = mem
	if w > 0:
		Events.toast.emit("Wave %d/%d — aur aa rahe hain!" % [w + 1, waves.size()])

func _war_tick(player: Node3D) -> void:
	var tid := str(war["turf"])
	var r: Array = Registry.turfs[tid]["rect"]
	var cx := clampf(player.global_position.x, float(r[0]), float(r[2]))
	var cz := clampf(player.global_position.z, float(r[1]), float(r[3]))
	var out := Vector2(player.global_position.x - cx, player.global_position.z - cz).length()
	if out > float(cfg.get("war", {}).get("leave_distance", 140)):
		Music.stop_score(2.0)
		Events.toast.emit("War chhod di. %s abhi bhi %s ka hai." % [str(Registry.turfs[tid]["name"]), str(Registry.factions.get(str(war["owner"]), {}).get("name", ""))])
		_end_war()
		return
	var alive := 0
	for n in war["members"]:
		if is_instance_valid(n) and not (n as NPC).dead:
			alive += 1
	if alive == 0:
		_next_wave()

func _win_war() -> void:
	var tid := str(war["turf"])
	var o := str(war["owner"])
	GameState.turf_owner[tid] = "safed_panja"
	GameState.change_standing(o, int(cfg.get("standing", {}).get("war_won", -25)))
	var reward := int(cfg.get("war", {}).get("reward", 500))
	Economy.add_cash(reward, "turf_" + tid)
	Events.toast.emit("ILAAKA JEET LIYA! %s ab Safed Panja ka. +₹%d" % [str(Registry.turfs[tid]["name"]), reward])
	Audio.play("mission_pass", null, 1.0)
	Music.stop_score(1.0)
	Music.sting("sheru_entrance", -2.0)    # aura moment: the turf is his
	_end_war()

func _end_war() -> void:
	for n in get_tree().get_nodes_in_group("gang"):
		(n as NPC).gang_war = false
	war = {}

# ------------------------------------------------------------ counter-attacks

func _try_counter_attack(player: Node3D) -> void:
	var tid := Registry.turf_at(player.global_position)
	if tid == "" or owner_of(tid) != "safed_panja":
		return
	var old := str(Registry.turfs[tid].get("owner", ""))
	if old == "" or old == "safed_panja" or int(GameState.faction_standing.get(old, 0)) >= 0:
		return
	var mem: Array = []
	for i in int(cfg.get("counter_attack", {}).get("attackers", 4)):
		var p: Variant = _spot(player.global_position, 25.0, 45.0)
		if p == null:
			continue
		var n := _spawn_member(old, p)
		if n:
			n.gang_war = true
			n.target = player
			n.state = "chase"
			n.model.pose = "fight"
			mem.append(n)
	# Sheru's own crew turns out to defend
	for i in 3:
		var p2: Variant = _spot(player.global_position, 6.0, 18.0)
		if p2 != null:
			_spawn_member("safed_panja", p2)
	attack = {"turf": tid, "gang": old, "members": mem, "away_t": 0.0}
	Events.toast.emit("%s ka hamla! %s bachao!" % [str(Registry.factions.get(old, {}).get("name", old)), str(Registry.turfs[tid]["name"])])
	Audio.play("crowd_gasp", null, -2.0)

func _attack_tick(player: Node3D, step: float) -> void:
	var alive := 0
	for n in attack["members"]:
		if is_instance_valid(n) and not (n as NPC).dead:
			alive += 1
	if alive == 0:
		Music.sting("boss_win", -3.0)
		Events.toast.emit("Hamla nakaam! %s Safed Panja ka hi rahega." % str(Registry.turfs[str(attack["turf"])]["name"]))
		attack = {}
		return
	if Registry.turf_at(player.global_position) != str(attack["turf"]):
		attack["away_t"] = float(attack["away_t"]) + step
		if float(attack["away_t"]) > float(cfg.get("counter_attack", {}).get("lose_after", 75)):
			var tid := str(attack["turf"])
			GameState.turf_owner[tid] = str(attack["gang"])
			Events.toast.emit("%s haath se gaya. %s ne wapas le liya." % [str(Registry.turfs[tid]["name"]), str(Registry.factions.get(str(attack["gang"]), {}).get("name", ""))])
			attack = {}

# ------------------------------------------------------------ gang vs gang

func _try_skirmish(player: Node3D, border: float) -> void:
	var tid := Registry.turf_at(player.global_position)
	var pp := player.global_position
	# find a neighbouring turf of a different owner within `border` m
	for other: String in Registry.turfs.keys():
		if other == tid:
			continue
		var r: Array = Registry.turfs[other]["rect"]
		var cx := clampf(pp.x, float(r[0]), float(r[2]))
		var cz := clampf(pp.z, float(r[1]), float(r[3]))
		var gap := Vector2(pp.x - cx, pp.z - cz).length()
		if gap > border:
			continue
		var a := owner_of(other)
		var b := owner_of(tid) if tid != "" else ""
		if b == "" or b == a:
			continue
		var p: Variant = _spot(pp, 30.0, 55.0)
		if p == null:
			return
		for i in 2:
			_spawn_member(a, (p as Vector3) + Vector3(i * 1.2, 0, 4.0))
			_spawn_member(b, (p as Vector3) + Vector3(i * 1.2, 0, -4.0))
		return
