class_name MissionRunner
extends Node
## Executes a mission's steps in order. Each step type is one function below;
## adding a new kind of gameplay = adding one `_step_<type>` function and using
## it in mission JSON. Steps are awaited; a failure (player down, timer, vehicle
## broken) stops the mission and offers a retry from the last checkpoint.

var world: Node
var mission: Dictionary = {}
var failed := false
var fail_reason := ""
var running := false
var checkpoint_index := 0
var wallet_at_checkpoint := 0
var timer_left := -1.0
var timer_fail_text := ""
var watch_vehicle: Vehicle = null
var watch_actor: Node3D = null
var watch_actor_max := 0.0
var _carrying := false
var current_step: Dictionary = {}
var autoplay := false      # tests: mini-games auto-win, choices pick option 1
var stinger_on := false    # story v3: the after-credits stinger + next-episode card are playing

func setup(w: Node) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	if not running or failed or get_tree().paused:
		return
	if timer_left > 0.0:
		timer_left -= delta
		world.hud.set_timer(timer_left)
		if timer_left <= 0.0:
			fail(timer_fail_text if timer_fail_text != "" else "Time khatam!")
	if watch_vehicle != null:
		if not is_instance_valid(watch_vehicle) or watch_vehicle.broken:
			fail("Gaadi toot gayi.")
	if watch_actor != null and watch_actor_max > 0.0:
		if not is_instance_valid(watch_actor):
			fail("Saathi kho gaya.")
		elif watch_actor.global_position.distance_to(world.player.global_position) > watch_actor_max:
			fail("Tum bahut door chale gaye.")

func run(m: Dictionary) -> void:
	mission = m
	failed = false
	running = true
	checkpoint_index = 0
	wallet_at_checkpoint = Economy.wallet
	# a scene opens on foot: park and step out (no close-ups through a car roof)
	if world.player.vehicle and not m.get("start_in_vehicle", false):
		world.player.exit_vehicle(true)
	var head := "Chapter %d" % int(m.get("chapter", 1)) if int(m.get("chapter", 0)) > 0 else "Prologue"
	if m.has("episode"):
		head += " · Episode %d" % int(m["episode"])
	# story v3: "Pichhle episode mein..." recap card before the cold open
	if str(m.get("recap", "")) != "" and not autoplay:
		await world.hud.recap(Registry.format_text(str(m["recap"])))
	world.hud.mission_banner(Registry.format_text(str(m.get("title", ""))), head, Registry.format_text(str(m.get("question", ""))))
	await _run_from(0)

func _run_from(start: int) -> void:
	var steps: Array = mission.get("steps", [])
	var i := start
	while i < steps.size():
		var st: Dictionary = steps[i]
		if st.get("checkpoint", false):
			checkpoint_index = i
			wallet_at_checkpoint = Economy.wallet
		current_step = st
		var fn := "_step_" + str(st.get("type", "wait"))
		if not has_method(fn):
			push_error("Unknown mission step type: " + fn)
			i += 1
			continue
		# score cues: chases and fights get their music, any step may name one
		var cue := str(st.get("music", {"chase": "chase", "brawl": "fight"}.get(str(st.get("type", "")), "")))
		if cue != "":
			Music.play_score(cue, 1.0, -5.0)
			Music.set_meta("mission_chase", cue == "chase")
		await call(fn, st)
		if cue != "" and not st.get("music_hold", false):
			Music.stop_score(2.5)
			Music.set_meta("mission_chase", false)
		if failed:
			return
		i += 1
	await _finish()

func _finish() -> void:
	running = false
	_clear_watchers()
	world.hud.set_objective("")
	world.hud.set_timer(-1)
	for id in world.markers.keys():
		if str(id).begins_with("m_"):
			world.clear_marker(id)
	var reward := int(mission.get("rewards", {}).get("cash", 0))
	if not mission.get("no_tadban", false):
		world.hud.tadban(Registry.format_text(str(mission.get("title", ""))), reward, Registry.format_text(str(mission.get("oneliner", ""))))
	var keep: Array = mission.get("keep_actors", [])
	for id in world.actors.keys():
		if id in ["player", "sheru"] or id in keep:
			continue
		var a = world.actors[id]
		if not is_instance_valid(a):
			world.actors.erase(id)
			continue
		if a is Vehicle and a.player_driver != null:
			a.mission_owned = false
			continue
		if is_instance_valid(a):
			a.queue_free()
		world.actors.erase(id)
	Engine.time_scale = 1.0
	world.population.enabled = true
	Music.stop_score(2.0)
	if mission.get("boss", false):
		Music.sting("boss_win")
	var done_mission := mission
	stinger_on = not done_mission.get("stinger", []).is_empty() or not done_mission.get("teaser", []).is_empty()
	Missions.complete(str(done_mission.get("id", "")))
	if stinger_on:
		await _play_stinger(done_mission)

func _play_stinger(m: Dictionary) -> void:
	## Story v3 episode engine: after "TADBAN!" a new problem lands (a threat,
	## a photo, a call), then "Agle episode mein..." flashes the next episode.
	## Actors the stinger spawns are cleared again afterwards.
	while is_instance_valid(world) and world.hud and world.hud.get("tadban_on"):
		await get_tree().process_frame
	if not is_instance_valid(world) or not stinger_on:
		stinger_on = false
		return
	var before: Array = world.actors.keys()
	failed = false
	for st in m.get("stinger", []):
		if not stinger_on or not is_instance_valid(world):
			break
		var fn := "_step_" + str(st.get("type", "wait"))
		if has_method(fn):
			await call(fn, st)
	if is_instance_valid(world):
		for id in world.actors.keys():
			if id in before or id in ["player", "sheru"]:
				continue
			var a = world.actors[id]
			if is_instance_valid(a) and not (a is Vehicle and a.player_driver != null):
				a.queue_free()
			world.actors.erase(id)
		var teaser: Array = m.get("teaser", [])
		if not teaser.is_empty() and stinger_on:
			var nxt := Missions.next_after(str(m.get("id", "")))
			await world.hud.next_episode(teaser, nxt, autoplay)
	stinger_on = false

func fail(reason: String) -> void:
	if failed or not running:
		return
	failed = true
	fail_reason = reason
	running = false
	_clear_watchers()
	Engine.time_scale = 1.0
	Music.stop_score(1.0)
	world.hud.set_timer(-1)
	world.hud.set_objective("")
	world.hud.show_fail(reason, func(): retry(), func(): quit_mission())

func retry() -> void:
	Economy.wallet = wallet_at_checkpoint
	Events.cash_changed.emit(Economy.wallet, 0, "retry")
	failed = false
	running = true
	world.clear_actors()
	Wanted.clear()
	await _replay_setup_until(checkpoint_index)
	await _run_from(checkpoint_index)

func _replay_setup_until(idx: int) -> void:
	## Re-run instant setup steps (spawns, vehicles, teleports) before the checkpoint
	## so the scene is rebuilt, without replaying dialogue or gameplay.
	var steps: Array = mission.get("steps", [])
	for i in idx:
		var st: Dictionary = steps[i]
		var t := str(st.get("type", ""))
		if t == "act":
			for a in st.get("do", []):
				world.run_action(a, true)
		elif t == "cutscene":
			for beat in st.get("beats", []):
				for a in beat.get("do", []):
					if a.has("spawn") or a.has("vehicle") or a.has("teleport") or a.has("outfit") or a.has("seat") or a.has("weather") or a.has("hour") or a.has("traffic"):
						world.run_action(a, true)
	if steps.size() > idx and steps[idx].has("retry_at"):
		world.player.teleport(Registry.anchor_pos(str(steps[idx]["retry_at"])))
	world.hud.fade(false, 0.4)

func quit_mission() -> void:
	failed = true
	running = false
	world.clear_actors()
	for id in world.markers.keys():
		if str(id).begins_with("m_"):
			world.clear_marker(id)
	Engine.time_scale = 1.0
	world.population.enabled = true
	world.hud.hide_boli_panel()
	world.hud.fade(false, 0.3)
	if world.player.vehicle and world.player.vehicle.mission_owned:
		world.player.exit_vehicle(true)
	for a in mission.get("on_quit", []):
		world.run_action(a, true)
	Missions.abandon(fail_reason)

func _clear_watchers() -> void:
	timer_left = -1.0
	watch_vehicle = null
	watch_actor = null
	watch_actor_max = 0.0
	if is_instance_valid(world) and world.hud:
		world.hud.hide_boli_panel()

func _wait_until(cond: Callable) -> void:
	while not failed and not cond.call():
		await get_tree().process_frame

func _objective(st: Dictionary) -> void:
	if st.has("text"):
		world.hud.set_objective(Registry.format_text(str(st["text"])))

# ======================================================= step types

func _step_act(st: Dictionary) -> void:
	for a in st.get("do", []):
		world.run_action(a, false)
	if st.has("time"):
		await get_tree().create_timer(float(st["time"])).timeout

func _step_cutscene(st: Dictionary) -> void:
	await world.cutscenes.play(st.get("beats", []))

func _step_say(st: Dictionary) -> void:
	## In-game dialogue: the player keeps control (phone calls, car talk).
	var call := false
	for line in st.get("lines", []):
		if str(line.get("via", "")) == "phone":
			call = true
	var pm: CharacterModel = world.player.model
	if call and world.player.vehicle == null:
		pm.hold("phone")
		pm.on_phone = true
	for line in st.get("lines", []):
		if failed:
			break
		var txt := Registry.format_text(str(line.get("text", "")))
		world.hud.show_subtitle(str(line.get("speaker", "")), txt, str(line.get("via", "")), Registry.format_text(str(line.get("text_en", ""))), str(line.get("name", "")))
		var mood := str(line.get("mood", CutscenePlayer.guess_mood(txt)))
		Audio.say(str(line.get("speaker", "")), str(line.get("text", "")), mood, txt)
		var dur := Audio.line_time(str(line.get("speaker", "")), str(line.get("text", "")), clampf(1.0 + txt.length() * 0.055, 2.0, 6.0))
		# in-game talk acts too: face, gesture, listeners turn (not over a phone line)
		var acted := str(line.get("via", "")) != "phone" and world.get_actor(str(line.get("speaker", ""))) != null
		if acted:
			world.cutscenes._set_talking(str(line.get("speaker", "")), true, mood)
			world.cutscenes._act_line(line, mood, dur)
		var t_start := Time.get_ticks_msec()
		var t_end := t_start + int(dur * 1000.0 / maxf(Engine.time_scale, 0.05))
		world.hud.take_line_skip()
		while Time.get_ticks_msec() < t_end and not failed:
			await get_tree().process_frame
			if world.hud.take_line_skip() and Time.get_ticks_msec() - t_start > 500:
				break
		Audio.stop_voice()
		if acted:
			world.cutscenes._set_talking(str(line.get("speaker", "")), false)
	world.hud.hide_subtitle()
	if pm.on_phone:
		pm.on_phone = false
		pm.hold("")

func _step_wait(st: Dictionary) -> void:
	await get_tree().create_timer(float(st.get("time", 1.0))).timeout

func _step_objective(st: Dictionary) -> void:
	_objective(st)

func _step_timer(st: Dictionary) -> void:
	timer_left = float(st.get("time", 60.0))
	timer_fail_text = Registry.format_text(str(st.get("fail", "")))

func _step_stop_timer(_st: Dictionary) -> void:
	timer_left = -1.0
	world.hud.set_timer(-1)

func _step_goto(st: Dictionary) -> void:
	_objective(st)
	var pos := Registry.anchor_pos(str(st.get("anchor", "")))
	var radius := float(st.get("radius", 3.5))
	world.set_marker("m_goto", pos, str(st.get("marker", "mission")))
	var need_vehicle := str(st.get("in_vehicle", ""))
	# escorts walk with Sheru (formation slots: behind-right, behind-left, behind)
	var escorts: Array = st.get("escort", [])
	var slots := [Vector3(1.3, 0, 1.4), Vector3(-1.3, 0, 1.4), Vector3(0, 0, 2.6), Vector3(2.4, 0, 2.6)]
	var escort_ids: Array = []
	for i in escorts.size():
		var ent = escorts[i]
		var eid := str(ent.get("id", "")) if ent is Dictionary else str(ent)
		var slot: Vector3 = slots[i % slots.size()]
		if ent is Dictionary and ent.has("slot"):
			slot = Vector3(float(ent["slot"][0]), 0, float(ent["slot"][1]))
		escort_ids.append(eid)
		var e := world.get_actor(eid) as NPC
		if e:
			e.set_follow(world.player, slot)
	if st.get("flashes", false):
		_paparazzi(pos)
	await _wait_until(func():
		var p: Player = world.player
		var at: Vector3 = p.vehicle.global_position if p.vehicle else p.global_position
		if Vector2(at.x - pos.x, at.z - pos.z).length() > radius or absf(at.y - pos.y) > 6.0:
			return false
		if need_vehicle == "any":
			return p.vehicle != null
		if need_vehicle != "":
			return p.vehicle != null and p.vehicle == world.get_actor(need_vehicle)
		if st.get("on_foot", false):
			return p.vehicle == null
		return true)
	world.clear_marker("m_goto")
	world.hud.set_objective("")
	for en in escort_ids:
		var e2 := world.get_actor(str(en)) as NPC
		if e2:
			e2.set_idle_facing(world.player)
	if st.get("stop", false) and world.player.vehicle:
		await _wait_until(func(): return world.player.vehicle == null or world.player.vehicle.speed() < 1.5)

## Phones out: camera flashes pop around the crowd while Sheru walks in.
func _paparazzi(dest: Vector3) -> void:
	var tw_until := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < tw_until and running and not failed:
		await get_tree().create_timer(randf_range(0.35, 0.9)).timeout
		var p: Vector3 = world.player.global_position
		if Vector2(p.x - dest.x, p.z - dest.z).length() < 4.0:
			break
		var l := OmniLight3D.new()
		l.light_energy = 1.5 if Settings.get_value("flash_reduce", false) else 6.0
		l.omni_range = 5.0
		l.light_color = Color(1, 1, 1)
		world.add_child(l)
		l.global_position = p + Vector3(randf_range(-6, 6), 1.7, randf_range(-6, 6))
		Audio.play_varied("camera_click", l.global_position, -4.0)
		var tw := l.create_tween()
		tw.tween_property(l, "light_energy", 0.0, 0.12)
		tw.tween_callback(l.queue_free)

func _step_enter_vehicle(st: Dictionary) -> void:
	_objective(st)
	var v := world.get_actor(str(st.get("vehicle", ""))) as Vehicle
	if v == null:
		return
	world.set_marker("m_veh", v.global_position, "mission")
	await _wait_until(func(): return world.player.vehicle == v)
	world.clear_marker("m_veh")
	world.hud.set_objective("")
	if st.get("watch", true):
		watch_vehicle = v

func _step_watch(st: Dictionary) -> void:
	if st.has("vehicle"):
		watch_vehicle = world.get_actor(str(st["vehicle"])) as Vehicle
	if st.has("actor"):
		watch_actor = world.get_actor(str(st["actor"]))
		watch_actor_max = float(st.get("max_distance", 60.0))
	if st.get("clear", false):
		_clear_watchers()

func _step_brawl(st: Dictionary) -> void:
	_objective(st)
	var enemies: Array = []
	for e in st.get("enemies", []):
		var n := int(e.get("count", 1))
		var base := Registry.anchor_pos(str(e.get("anchor", "")))
		for i in n:
			var npc: NPC = world.spawn_npc(str(e.get("cast", "goon")), base + Vector3((i - n * 0.5) * 1.6, 0, randf_range(-1, 1)), "goon")
			npc.mission_tag = "mission"
			npc.health = float(e.get("health", 45))
			npc.max_health = npc.health
			npc.attack_damage = float(e.get("damage", 6))
			enemies.append(npc)
			world.actors["enemy_%d" % world.actors.size()] = npc
	Wanted.enabled = false
	await _wait_until(func():
		for e2 in enemies:
			if is_instance_valid(e2) and not e2.dead:
				return false
		return true)
	Wanted.enabled = true

func _step_collect(st: Dictionary) -> void:
	## Visit each anchor and press E (rooms, parts, debris, deliveries on foot).
	var anchors: Array = st.get("anchors", [])
	var done := 0
	var total := anchors.size()
	var base_text := Registry.format_text(str(st.get("text", "")))
	for a in anchors:
		var pos := Registry.anchor_pos(str(a))
		world.set_marker("m_c_" + str(a), pos, "mission")
	while done < total and not failed:
		world.hud.set_objective("%s (%d/%d)" % [base_text, done, total])
		var got := ""
		for a in anchors:
			if world.markers.has("m_c_" + str(a)) and Registry.anchor_pos(str(a)).distance_to(world.player.global_position) < 3.0:
				world.hud.show_action_hint(Registry.format_text(str(st.get("prompt", "E dabao"))))
				if Input.is_action_just_pressed("interact"):
					got = str(a)
				break
		if got != "":
			world.clear_marker("m_c_" + got)
			done += 1
			world.hud.show_action_hint("")
			var lines: Dictionary = st.get("lines", {})
			if lines.has(got):
				var lv = lines[got]
				var l: Dictionary = lv if lv is Dictionary else {"speaker": "", "text": str(lv)}
				world.hud.show_subtitle(str(l.get("speaker", "")), Registry.format_text(str(l.get("text", ""))))
				get_tree().create_timer(3.0).timeout.connect(func(): world.hud.hide_subtitle())
			var prop: Node = world.city.get_node_or_null("Prop_" + got)
			if prop and st.get("remove_prop", false):
				prop.queue_free()
		await get_tree().process_frame
	world.hud.show_action_hint("")

func _step_carry(st: Dictionary) -> void:
	## Porter shift: pick up at `from`, drop at `to`, `count` times.
	var count := int(st.get("count", 3))
	var a := Registry.anchor_pos(str(st.get("from", "")))
	var b := Registry.anchor_pos(str(st.get("to", "")))
	var box: Node3D = null
	for i in count:
		world.hud.set_objective(Registry.format_text(str(st.get("text", "Saamaan uthao"))) + " (%d/%d)" % [i, count])
		world.set_marker("m_carry", a, "mission")
		await _wait_until(func(): return world.player.global_position.distance_to(a) < 2.8 and Input.is_action_just_pressed("interact"))
		if failed:
			return
		box = MeshKit.box(world.player, Vector3(0.6, 0.45, 0.5), Vector3(0, 2.05, 0), "#9a7040")
		world.set_marker("m_carry", b, "mission")
		await _wait_until(func(): return world.player.global_position.distance_to(b) < 2.8 and Input.is_action_just_pressed("interact"))
		if is_instance_valid(box):
			box.queue_free()
		if failed:
			return
		if st.has("pay_each"):
			Economy.add_cash(int(st["pay_each"]), "porter")
	world.clear_marker("m_carry")

func _step_mash(st: Dictionary) -> void:
	## Strength challenge: tap fast to fill the bar before time runs out.
	_objective(st)
	var assist := bool(Settings.get_value("minigame_assist", false))
	var need := int(st.get("presses", 25))
	if assist:
		need = maxi(5, int(need * 0.65))
	var t := float(st.get("time", 8.0))
	var opp: Node3D = world.get_actor(str(st.get("opponent", "")))
	world.player.controls_enabled = false
	var got := 0.0
	world.hud.show_meter(Registry.format_text(str(st.get("text", "Zor lagao!"))), 0.0)
	if autoplay:
		got = need
	while t > 0.0 and got < need and not failed:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t -= dt
		got = maxf(0.0, got - dt * float(st.get("drain", 2.0)) * (0.6 if assist else 1.0))
		if Input.is_action_just_pressed("attack") or Input.is_action_just_pressed("interact") or world.hud.consume_tap():
			got += 1.0
			world.camera_rig.shake = 0.3
		world.hud.show_meter(Registry.format_text(str(st.get("text", "Zor lagao!"))), got / need)
		if opp and opp.get("model"):
			opp.model.pose = "fight"
	world.hud.hide_meter()
	world.player.controls_enabled = true
	if got < need and st.get("must_win", false):
		fail("Zor kam pad gaya!")

func _step_timing(st: Dictionary) -> void:
	## Repair mini-game: stop the needle inside the green zone `rounds` times.
	var rounds := int(st.get("rounds", 3))
	world.player.controls_enabled = false
	var hits := 0
	var tries := 0
	if autoplay:
		hits = rounds
	while hits < rounds and not failed and tries < rounds + 4:
		tries += 1
		var zone_c := randf_range(0.3, 0.75)
		var assist := bool(Settings.get_value("minigame_assist", false))
		var zone_w := float(st.get("zone", 0.16)) * (1.6 if assist else 1.0)
		var x := 0.0
		var dir := 1.0
		var speed := (float(st.get("speed", 1.2)) + hits * 0.25) * (0.8 if assist else 1.0)
		var pressed := false
		while not pressed and not failed:
			await get_tree().process_frame
			x += dir * speed * get_process_delta_time()
			if x > 1.0 or x < 0.0:
				dir = -dir
				x = clampf(x, 0.0, 1.0)
			world.hud.show_timing(Registry.format_text(str(st.get("text", "Sahi waqt pe dabao!"))) + " (%d/%d)" % [hits, rounds], x, zone_c, zone_w)
			if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("attack") or world.hud.consume_tap():
				pressed = true
		if absf(x - zone_c) <= zone_w * 0.5:
			hits += 1
			Events.toast.emit("Perfect!")
		else:
			Events.toast.emit("Chook gaya... phir se.")
	world.hud.hide_timing()
	world.player.controls_enabled = true

func _step_boli(st: Dictionary) -> void:
	## Auction battle v2: each round a rival AI bidder raises along the Indian
	## number scale, the player bids or bluffs, and room hype / personalities react.
	var cfg: Dictionary = st
	if st.has("preset") and str(st["preset"]) != "":
		var presets_doc: Dictionary = Registry._read_json("res://data/boli_presets.json")
		var presets: Dictionary = presets_doc.get("presets", {})
		var key: String = str(st["preset"])
		if presets.has(key):
			cfg = (presets[key] as Dictionary).duplicate(true)
	var rounds: Array = cfg.get("rounds", [])
	var state: Dictionary = BoliEngine.new_state(cfg)
	var v2_ui: bool = str(cfg.get("mode", "")) == "v2" or rounds.size() >= 3

	var cs: CutscenePlayer = world.cutscenes
	cs.begin_cinematic(false)
	if st.has("pose"):
		world.player.model.pose = str(st["pose"])
		if world.player.model.pose == "sit":
			world.ensure_seat(world.player)
	for r_v: Variant in rounds:
		if failed:
			break
		if typeof(r_v) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = r_v as Dictionary
		var rival := str(r.get("rival", "kala_don"))
		var rline := str(r.get("rival_line", ""))
		state = BoliEngine.advance_on_rival_line(state, rival, rline)
		if v2_ui:
			world.hud.show_boli_panel(
				str(state["lot_title"]),
				rival,
				int(state["scale_idx"]),
				int(state["hype"]),
				str(state["status_note"])
			)
		var rival_actor: Node3D = world.get_actor(rival)
		cs.manual_shot({"type": "closeup", "a": rival} if rival_actor else {"type": "medium", "a": "player"}, 2.6)
		world.hud.show_subtitle(rival, Registry.format_text(rline))
		Audio.say(rival, rline, "smug", Registry.format_text(rline))
		Audio.play("bid_ding", null, -8.0)
		await get_tree().create_timer(Audio.line_time(rival, rline, 2.4)).timeout
		var opts: Array = r.get("options", [])
		cs.manual_shot({"type": "medium", "a": "player", "side": -1}, 8.0)
		var choice: int = await world.hud.choose(Registry.format_text(str(r.get("prompt", "Boli lagao!"))), opts.map(func(o): return Registry.format_text(str(o))))
		var bid_res: Dictionary = BoliEngine.resolve_bid(state, r, choice)
		if v2_ui:
			world.hud.show_boli_panel(
				str(state["lot_title"]),
				rival,
				int(bid_res["scale_idx"]),
				int(bid_res["hype"]),
				str(bid_res["status_note"])
			)
		cs.manual_shot({"type": "low_hero", "a": "player"}, 2.4)
		var clean_opt: String = str(opts[choice]).replace("[BLUFF] ", "")
		world.hud.show_subtitle("sheru", Registry.format_text(clean_opt))
		Audio.say("sheru", clean_opt, "smug", Registry.format_text(clean_opt))
		Audio.play("gavel", null, -4.0)
		cs.shake(0.14 if bool(bid_res["is_bluff"]) else 0.12)
		world.camera_rig.shake = 0.24 if bool(bid_res["is_bluff"]) else 0.2
		await get_tree().create_timer(Audio.line_time("sheru", clean_opt, 2.2)).timeout
		var reactions: Array = r.get("reactions", [])
		if reactions.size() > choice:
			var rx: Dictionary = reactions[choice]
			var who := str(rx.get("speaker", rival))
			if world.get_actor(who):
				cs.manual_shot({"type": "closeup", "a": who, "side": -1}, 2.6)
			elif cfg.has("crowd_anchor"):
				cs.manual_shot({"type": "wide", "anchor": str(cfg["crowd_anchor"]), "dist": 12, "height": 4, "yaw": 3.1}, 2.6)
			world.hud.show_subtitle(who, Registry.format_text(str(rx.get("text", ""))))
			Audio.say(who, str(rx.get("text", "")), CutscenePlayer.guess_mood(str(rx.get("text", ""))), Registry.format_text(str(rx.get("text", ""))))
			await get_tree().create_timer(Audio.line_time(who, str(rx.get("text", "")), 2.4)).timeout
	world.hud.hide_boli_panel()
	world.hud.hide_subtitle()
	cs.end_cinematic()
	if st.has("pose"):
		world.player.model.pose = str(st["pose"])

func _step_pay(st: Dictionary) -> void:
	Economy.add_cash(int(st.get("amount", 0)), str(st.get("reason", "mission")))

func _step_charge(st: Dictionary) -> void:
	## Pay a cost; if `partial` is true and the wallet is short, pay what you have
	## (story never blocks on money).
	var amt := int(st.get("amount", 0))
	if st.get("partial", true):
		amt = mini(amt, Economy.wallet)
	Economy.spend(amt, str(st.get("reason", "cost")))

func _step_checkpoint(_st: Dictionary) -> void:
	pass

func _step_escort(st: Dictionary) -> void:
	## Walk or drive somewhere with an actor following; fails if they get left behind.
	var who: Node3D = world.get_actor(str(st.get("actor", "")))
	if who is NPC:
		(who as NPC).set_follow(world.player)
	watch_actor = who
	watch_actor_max = float(st.get("max_distance", 45.0))
	await _step_goto(st)
	watch_actor = null
	watch_actor_max = 0.0
	if who is NPC and is_instance_valid(who):
		(who as NPC).set_idle_facing(world.player)

func _step_passenger(st: Dictionary) -> void:
	## Pick up a waiting actor in the current vehicle, then drive them somewhere.
	var who: Node3D = world.get_actor(str(st.get("actor", "")))
	var pick: Vector3 = who.global_position if who else Registry.anchor_pos(str(st.get("pickup", "")))
	world.hud.set_objective(Registry.format_text(str(st.get("pickup_text", "Savari ko utha"))))
	world.set_marker("m_pick", pick, "mission")
	await _wait_until(func():
		var p: Player = world.player
		return p.vehicle != null and p.vehicle.global_position.distance_to(pick) < 8.0 and p.vehicle.speed() < 3.0)
	world.clear_marker("m_pick")
	if failed:
		return
	if who:
		world.run_action({"seat": str(st.get("actor", "")), "in": "_player_vehicle"})
		who.visible = false
		who.process_mode = Node.PROCESS_MODE_DISABLED
	var start_crashes: int = world.player.vehicle.crash_count
	if st.has("time"):
		timer_left = float(st["time"])
		timer_fail_text = "Savari late ho gayi. Customer naraaz!"
	await _step_say({"lines": st.get("lines", [])})
	await _step_goto({"anchor": st.get("anchor", ""), "radius": st.get("radius", 8.0), "text": st.get("text", "Savari ko chhod"), "in_vehicle": "any", "stop": true})
	timer_left = -1.0
	world.hud.set_timer(-1)
	if failed:
		return
	if who and is_instance_valid(who):
		who.visible = true
		who.process_mode = Node.PROCESS_MODE_INHERIT
		who.global_position = world.player.vehicle.exit_position() if world.player.vehicle else world.player.global_position + Vector3(2, 0, 0)
	var careful: bool = world.player.vehicle != null and world.player.vehicle.crash_count - start_crashes <= int(st.get("careful_max_crashes", 1))
	if careful and st.has("careful_bonus"):
		Economy.add_cash(int(st["careful_bonus"]), "careful driving")
		Events.toast.emit("Aaram se chalaya! Bonus Rs %d" % int(st["careful_bonus"]))

func _step_chase(st: Dictionary) -> void:
	## Follow a fleeing vehicle to its destination without losing it.
	var tgt := world.get_actor(str(st.get("target", ""))) as Vehicle
	_objective(st)
	if tgt == null:
		return
	world.set_marker("m_chase", tgt.global_position, "enemy")
	var lost_t := 0.0
	var base_cruise := -1.0
	var dest := Registry.anchor_pos(str(st.get("anchor", "")))
	# a story chase that cannot fail is the scene's beat: police heat from
	# bumping traffic on the way must not end it with a bust
	var story_chase: bool = st.get("cannot_fail", false)
	if story_chase:
		Wanted.clear()
		Wanted.enabled = false
	while not failed:
		await get_tree().process_frame
		if not is_instance_valid(tgt):
			break
		var m = world.markers.get("m_chase")
		if m:
			m["node"].global_position = tgt.global_position
			m["pos"] = tgt.global_position
		var d: float = tgt.global_position.distance_to(world.player.global_position)
		if d > float(st.get("lose_distance", 160.0)):
			lost_t += get_process_delta_time()
			if lost_t > 6.0 and not st.get("cannot_fail", false):
				fail("Woh bhaag gaya!")
				return
		else:
			lost_t = 0.0
		var tgt_drv := tgt.ai as TrafficDriver
		var at_dest := tgt.global_position.distance_to(dest) < 25.0 or (tgt_drv != null and tgt_drv.arrived)
		if at_dest and d < 40.0:
			break
		# rubber band: the target never parks; it eases off when the player
		# falls behind and pushes on when they close in, so it always reads
		# as fleeing.
		var drv := tgt.ai as TrafficDriver
		if drv:
			if base_cruise < 0.0:
				base_cruise = drv.cruise
			var k := 1.0
			if d > 150.0:
				k = 0.35
			elif d > 90.0:
				k = 0.6
			elif d < 35.0:
				k = 1.2
			drv.cruise = lerpf(drv.cruise, base_cruise * k, clampf(get_process_delta_time() * 2.0, 0.0, 1.0))
	if story_chase:
		Wanted.enabled = true
	world.clear_marker("m_chase")

func _step_race(st: Dictionary) -> void:
	## Street race (v0.7, M11): rival cars drive to the finish on the road graph;
	## reach it first. Rivals rubber-band so it stays close all the way.
	_objective(st)
	var dest := Registry.anchor_pos(str(st.get("anchor", "")))
	var radius := float(st.get("radius", 14.0))
	var rivals: Array = []
	for rid in st.get("rivals", []):
		world.run_action({"drive": str(rid), "to": str(st.get("anchor", "")), "speed": float(st.get("speed", 17.0))})
		var rv := world.get_actor(str(rid)) as Vehicle
		if rv:
			rivals.append(rv)
	world.set_marker("m_goto", dest, "mission")
	var base := float(st.get("speed", 17.0))
	while not failed:
		await get_tree().process_frame
		var p: Player = world.player
		var at: Vector3 = p.vehicle.global_position if p.vehicle else p.global_position
		var my_d := Vector2(at.x - dest.x, at.z - dest.z).length()
		if p.vehicle and my_d < radius:
			break
		for rv: Vehicle in rivals:
			if not is_instance_valid(rv):
				continue
			var rd := Vector2(rv.global_position.x - dest.x, rv.global_position.z - dest.z).length()
			if rd < radius + 6.0 and not autoplay:
				fail(Registry.format_text(str(st.get("fail", "Woh pehle pahunch gaye. Phir se!"))))
				return
			var drv := rv.ai as TrafficDriver
			if drv:
				var lead := my_d - rd   # > 0: rival is ahead
				var k := 1.0
				if lead > 120.0:
					k = 0.7
				elif lead < -80.0:
					k = 1.25
				drv.cruise = lerpf(drv.cruise, base * k, clampf(get_process_delta_time() * 2.0, 0.0, 1.0))
	world.clear_marker("m_goto")
	world.hud.set_objective("")

func _step_followers(st: Dictionary) -> void:
	GameState.flags["followers_%d" % int(st.get("count", 0))] = true
	world.hud.set_followers(int(st.get("count", 0)))
	if st.has("toast"):
		Events.toast.emit(Registry.format_text(str(st["toast"])))

func _step_unlock_chashma(_st: Dictionary) -> void:
	GameState.grant_unlock("chashma")
	world.player.model.set_glasses(true)
	Events.toast.emit("Naya move: CHASHMA! (G dabao ya chashma button)")

func _step_save(_st: Dictionary) -> void:
	SaveSystem.save_game()
