extends Node
## Headless data + unit tests. Run:
##   godot --headless --path . res://tests/test_data.tscn
## Exits with code 1 if any check fails.

var errors: Array = []
var checks := 0

const ANCHOR_KEYS := ["anchor", "start_anchor", "retry_at", "from", "to", "pickup", "face_anchor"]
const SPECIAL_ACTORS := ["player", "sheru", "_player_vehicle"]

func _ready() -> void:
	# runtime anchors from interiors
	var holder := Node3D.new()
	add_child(holder)
	Interiors.build_auction_hall(holder)
	Interiors.build_shared_room(holder)
	Interiors.build_fox_office(holder)
	_test_missions()
	_test_weapon_policy()
	_test_economy()
	_test_save_roundtrip()
	_test_cast_swap()
	_test_jobs_and_safehouses()
	_test_social_and_news()
	print("checks=%d errors=%d" % [checks, errors.size()])
	for e in errors:
		printerr("FAIL: ", e)
	get_tree().quit(1 if errors.size() > 0 else 0)

func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		errors.append(msg)

func _test_missions() -> void:
	_check(Registry.missions.size() >= 9, "expected at least P0 + M01-M08, got %d" % Registry.missions.size())
	var runner := MissionRunner.new()
	for id in Registry.mission_order:
		var m: Dictionary = Registry.mission(id)
		var where := "mission %s" % id
		_check(m.has("title") and m.has("oneliner"), where + ": title/oneliner missing")
		for r in m.get("requires", []):
			_check(Registry.missions.has(r), where + ": requires unknown " + str(r))
		if not m.get("auto_start", false):
			_check(Registry.has_anchor(str(m.get("start_anchor", ""))), where + ": bad start_anchor")
		var rw: Dictionary = m.get("rewards", {})
		if rw.has("safehouse"):
			_check(Registry.safehouses.has(rw["safehouse"]), where + ": unknown safehouse")
		for f in rw.get("standing", {}).keys():
			_check(Registry.factions.has(f), where + ": unknown faction " + str(f))
		for it in rw.get("items", []):
			_check(WeaponPolicy.can_grant(str(it), "test"), where + ": reward item blocked " + str(it))
		var actors := {}
		for a in SPECIAL_ACTORS:
			actors[a] = true
		var steps: Array = m.get("steps", [])
		for a in m.get("on_quit", []):
			_check_action(a, where + " on_quit", actors)
		for i in steps.size():
			var st: Dictionary = steps[i]
			var sw := "%s step %d (%s)" % [where, i, st.get("type", "?")]
			_check(runner.has_method("_step_" + str(st.get("type", ""))), sw + ": unknown step type")
			for k in ANCHOR_KEYS:
				if st.has(k) and st["type"] != "act":
					_check(Registry.has_anchor(str(st[k])), sw + ": unknown anchor " + str(st[k]))
			for a in st.get("anchors", []):
				_check(Registry.has_anchor(str(a)), sw + ": unknown anchor " + str(a))
			for e in st.get("enemies", []):
				_check(Registry.has_anchor(str(e.get("anchor", ""))), sw + ": enemy anchor")
				_check(not Registry.character(str(e.get("cast", ""))).is_empty(), sw + ": enemy cast " + str(e.get("cast")))
			for a in st.get("do", []):
				_check_action(a, sw, actors)
			for b in st.get("beats", []):
				for a in b.get("do", []):
					_check_action(a, sw, actors)
				if b.has("shot"):
					var s: Dictionary = b["shot"]
					for k in ["a", "b"]:
						if s.has(k):
							_check(actors.has(str(s[k])), sw + ": shot actor not spawned yet: " + str(s[k]))
					if s.has("anchor"):
						_check(Registry.has_anchor(str(s["anchor"])), sw + ": shot anchor " + str(s["anchor"]))
				if b.has("line"):
					_check_speaker(str(b["line"].get("speaker", "")), sw)
			for l in st.get("lines", []) if typeof(st.get("lines")) == TYPE_ARRAY else st.get("lines", {}).values():
				_check_speaker(str(l.get("speaker", "")), sw)
			for k in ["actor", "vehicle", "target", "opponent"]:
				if st.has(k) and st["type"] != "act":
					_check(actors.has(str(st[k])), sw + ": %s '%s' not spawned yet" % [k, st[k]])
			for r in st.get("rounds", []) if typeof(st.get("rounds")) == TYPE_ARRAY else []:
				_check_speaker(str(r.get("rival", "")), sw)
				_check(r.get("options", []).size() > 0, sw + ": boli round without options")
	runner.free()

func _check_action(a: Dictionary, sw: String, actors: Dictionary) -> void:
	for k in ["anchor", "face_anchor", "to"]:
		if a.has(k):
			_check(Registry.has_anchor(str(a[k])), sw + ": action anchor " + str(a[k]))
	if a.has("spawn"):
		var cast := str(a.get("cast", a["spawn"]))
		_check(not Registry.character(cast).is_empty(), sw + ": unknown cast " + cast)
		_check(a.has("anchor") or a.has("at_actor") or a.has("beside_vehicle"), sw + ": spawn without anchor")
		actors[str(a["spawn"])] = true
	if a.has("vehicle"):
		_check(Registry.vehicles.has(str(a.get("class", "hatchback"))), sw + ": unknown vehicle class " + str(a.get("class")))
		actors[str(a["vehicle"])] = true
	for k in ["walk", "glasses", "despawn", "teleport", "seat", "unseat", "drive", "follow", "idle"]:
		if a.has(k):
			_check(actors.has(str(a[k])), sw + ": %s actor '%s' not spawned yet" % [k, a[k]])
	if a.has("face") and not a.has("spawn"):
		_check(actors.has(str(a["face"])), sw + ": face actor " + str(a["face"]))
	if a.has("face") and a.has("spawn"):
		var f := str(a["face"])
		_check(actors.has(f) or Registry.has_anchor(f), sw + ": face target " + f)
	if a.has("seat"):
		_check(actors.has(str(a.get("in", ""))), sw + ": seat vehicle " + str(a.get("in")))
	if a.has("pose") and not a.has("spawn"):
		_check(actors.has(str(a.get("actor", "player"))), sw + ": pose actor " + str(a.get("actor")))

func _check_speaker(sp: String, sw: String) -> void:
	if sp == "" or sp == "narrator":
		return
	_check(not Registry.character(sp).is_empty(), sw + ": unknown speaker " + sp)

func _test_weapon_policy() -> void:
	for id in Registry.items.keys():
		var cat := str(Registry.items[id].get("category", ""))
		if cat in WeaponPolicy.FORBIDDEN_CATEGORIES:
			_check(not WeaponPolicy.can_grant(id, "test"), "WPN-01: forbidden item granted: " + id)
	_check(not GameState.give_item("ak47_does_not_exist"), "unknown item must be blocked")
	_check(GameState.give_item("chai"), "chai should be grantable")

func _test_economy() -> void:
	Economy.reset()
	_check(Economy.wallet == int(Registry.config.get("start_cash", 47)), "start cash should be 47")
	Economy.add_cash(100, "test")
	_check(Economy.wallet == 147, "add_cash")
	_check(not Economy.spend(1000, "test"), "cannot overspend")
	_check(Economy.spend(47, "test") and Economy.wallet == 100, "spend")
	var lost := Economy.penalty(0.1, 500, "test")
	_check(lost == 10 and Economy.wallet == 90, "penalty 10%")
	Economy.reset()

func _test_save_roundtrip() -> void:
	GameState.new_game()
	GameState.set_flag("test_flag")
	GameState.completed_missions.append("M01")
	GameState.inventory.append("ak47_smuggled")   # simulate tampered save
	Economy.wallet = 1234
	_check(SaveSystem.save_game(9), "save slot 9")
	GameState.new_game()
	Economy.reset()
	_check(SaveSystem.load_game(9), "load slot 9")
	_check(GameState.has_flag("test_flag"), "flag survives save")
	_check(GameState.is_mission_done("M01"), "mission survives save")
	_check(Economy.wallet == 1234, "wallet survives save")
	_check(not GameState.inventory.has("ak47_smuggled"), "forbidden/unknown items stripped on load")
	SaveSystem.delete_save(9)
	GameState.new_game()
	Economy.reset()

func _test_cast_swap() -> void:
	var before := Registry.format_text("{sheru} aur {sandu}")
	Registry.set_cast_set("original")
	var after := Registry.format_text("{sheru} aur {sandu}")
	_check(before != after and after.find("{") == -1, "cast swap renames tokens: %s -> %s" % [before, after])
	Registry.set_cast_set("reel")

func _test_jobs_and_safehouses() -> void:
	for j in Registry.jobs.keys():
		for vc in Registry.jobs[j].get("vehicle_classes", []):
			_check(Registry.vehicles.has(vc), "job %s: unknown vehicle %s" % [j, vc])
	var granted := {}
	for id in Registry.missions.keys():
		for u in Registry.mission(id).get("rewards", {}).get("unlocks", []):
			granted[u] = true
	_check(granted.has("job_taxi") and granted.has("job_courier"), "taxi + courier jobs unlocked by story")
	for s in Registry.safehouses.keys():
		_check(Registry.has_anchor(str(Registry.safehouses[s]["anchor"])), "safehouse anchor " + s)

func _test_social_and_news() -> void:
	var social: Dictionary = Registry._read_json("res://data/social.json")
	_check(not social.is_empty(), "social.json loads")
	var posts: Dictionary = social.get("posts", {})
	for pid_v: Variant in posts.keys():
		var pid: String = str(pid_v)
		_check(Registry.missions.has(pid), "social post key is real mission: " + pid)
		var post: Dictionary = posts[pid] as Dictionary
		var cmts: Array = post.get("comments", [])
		_check(cmts.size() >= 3, "social post %s has >= 3 comments" % pid)
	var reels: Dictionary = social.get("reels", {})
	_check(reels.has("default"), "social.json reels has default")
	var news: Dictionary = Registry._read_json("res://data/news.json")
	_check(not news.is_empty(), "news.json loads")
	var nmissions: Dictionary = news.get("missions", {})
	for nid_v: Variant in nmissions.keys():
		var nid: String = str(nid_v)
		_check(Registry.missions.has(nid), "news mission key is real mission: " + nid)
	var wt: Dictionary = news.get("wanted_templates", {})
	for star in range(7):
		_check(wt.has(str(star)), "news wanted_templates has star " + str(star))
	var tt: Dictionary = news.get("turf_templates", {})
	for tk in ["peace", "one_won", "multi_won"]:
		_check(tt.has(tk), "news turf_templates has " + tk)
