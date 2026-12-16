extends Node
## Story mission bookkeeping: which missions are available, starting them from
## contact markers, applying rewards exactly once, and retry from checkpoint.
## The step-by-step execution lives in missions/mission_runner.gd.

var world: Node = null
var active_id := ""
var _contact_ids: Array = []

var start_pos := Vector3.ZERO   # where the player stood when the active mission began

func world_ready(w: Node) -> void:
	world = w
	refresh_contacts()
	var auto := next_auto_start()
	if auto != "":
		start(auto)

func available_missions() -> Array:
	var out := []
	for id in Registry.mission_order:
		if GameState.is_mission_done(id):
			continue
		if is_unlocked(id):
			out.append(id)
	return out

func is_unlocked(id: String) -> bool:
	var m: Dictionary = Registry.mission(id)
	for r in m.get("requires", []):
		if not GameState.is_mission_done(str(r)):
			return false
	for f in m.get("requires_flags", []):
		if not GameState.has_flag(str(f)):
			return false
	return true

func next_auto_start() -> String:
	for id in available_missions():
		if Registry.mission(id).get("auto_start", false):
			return id
	return ""

func refresh_contacts() -> void:
	if world == null:
		return
	for cid in _contact_ids:
		world.clear_marker(cid)
		var it = world.get_node_or_null("Contact_" + cid)
		if it:
			it.queue_free()
	_contact_ids.clear()
	if active_id != "":
		return
	for id in available_missions():
		var m: Dictionary = Registry.mission(id)
		if m.get("auto_start", false):
			continue
		var anchor := str(m.get("start_anchor", ""))
		if anchor == "" or not Registry.has_anchor(anchor):
			continue
		var pos := Registry.anchor_pos(anchor)
		var cid: String = "contact_" + id
		world.set_marker(cid, pos, "contact")
		var it := Interactable.new()
		it.name = "Contact_" + cid
		world.add_child(it)
		it.global_position = pos
		it.prompt = "E: Mission shuru karo: %s" % Registry.format_text(str(m.get("title", id)))
		var mid: String = id
		it.on_use = func(_p): start(mid)
		_contact_ids.append(cid)
		Events.mission_available.emit(id)

var _starting := false

func _episode_busy() -> bool:
	## the mission-passed card, stinger and next-episode card play out first
	if not is_instance_valid(world):
		return false
	if world.hud and world.hud.get("tadban_on"):
		return true
	return world.runner != null and bool(world.runner.get("stinger_on"))

## The story mission that unlocks after `id` (for "Agle episode mein...").
func next_after(id: String) -> String:
	var best := ""
	var best_order := 1 << 30
	for mid in Registry.missions.keys():
		var m: Dictionary = Registry.missions[mid]
		if id in m.get("requires", []) and int(m.get("order", 999)) < best_order:
			best = str(mid)
			best_order = int(m.get("order", 999))
	return best

func start(id: String) -> void:
	if active_id != "" or world == null or _starting:
		return
	# the mission-passed card finishes before the next story beat begins
	if _episode_busy():
		_starting = true
		while _episode_busy():
			await get_tree().process_frame
		_starting = false
		if world == null or active_id != "":
			return
	var m: Dictionary = Registry.mission(id)
	if m.is_empty():
		push_error("Unknown mission " + id)
		return
	active_id = id
	if world and world.player:
		start_pos = world.player.global_position
	refresh_contacts()
	Analytics.event("mission_start", {"id": id})
	Events.mission_started.emit(id)
	world.runner.run(m)

func complete(id: String) -> void:
	var m: Dictionary = Registry.mission(id)
	if not GameState.is_mission_done(id):
		_apply_rewards(m.get("rewards", {}))
		GameState.completed_missions.append(id)
	active_id = ""
	Analytics.event("mission_complete", {"id": id, "t": GameState.play_time_sec})
	Events.mission_completed.emit(id)
	if Settings.get_value("autosave", true):
		SaveSystem.save_game(0, true)
	refresh_contacts()
	var auto := next_auto_start()
	if auto != "":
		start.call_deferred(auto)

func abandon(reason: String) -> void:
	var id := active_id
	active_id = ""
	Events.mission_failed.emit(id, reason)
	refresh_contacts()

func on_player_down(cause: String) -> void:
	if active_id != "" and world and world.runner:
		world.runner.fail("Sheru " + ("behosh ho gaya" if cause == "wasted" else "pakda gaya"))

func _apply_rewards(r: Dictionary) -> void:
	## Rewards are applied atomically at mission completion, and only once.
	if r.has("cash"):
		Economy.add_cash(int(r["cash"]), "mission")
	for f in r.get("flags", []):
		GameState.set_flag(str(f))
	for u in r.get("unlocks", []):
		GameState.grant_unlock(str(u))
	for c in r.get("contacts", []):
		GameState.add_contact(str(c))
	var st: Dictionary = r.get("standing", {})
	for k in st.keys():
		GameState.change_standing(str(k), int(st[k]))
	for it in r.get("items", []):
		GameState.give_item(str(it))
	if r.has("safehouse"):
		GameState.current_safehouse = str(r["safehouse"])
	if r.has("chapter"):
		GameState.chapter = int(r["chapter"])
	if r.has("story_month"):
		GameState.story_month = int(r["story_month"])
