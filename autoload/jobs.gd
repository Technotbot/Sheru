extends Node
## Repeatable free-roam jobs (taxi fares, courier, freight). Start one with the
## Job button while in a suitable vehicle. Daily bonus for the first jobs each
## day; repeats pay a little less (diminishing returns); optional rewarded ad
## doubles a payout.

var world: Node
var active: Dictionary = {}      # {id, pickup, drop, pay, time_left, stage, passenger, crashes}
var done_today: int = 0
var repeat_count: Dictionary = {}
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	Events.player_spawned.connect(func(_p): world = get_tree().get_first_node_in_group("world"))

func job_for_vehicle(v: Node) -> String:
	if v == null:
		return ""
	for id in Registry.jobs.keys():
		var j: Dictionary = Registry.jobs[id]
		if not GameState.is_unlocked(str(j.get("unlock", ""))):
			continue
		if v.class_id in j.get("vehicle_classes", []):
			return id
	return ""

func _process(delta: float) -> void:
	if world == null:
		return
	var p: Player = world.player
	if active.is_empty():
		if Missions.active_id == "" and Input.is_action_just_pressed("job") and p.vehicle:
			var id := job_for_vehicle(p.vehicle)
			if id != "":
				start(id)
			else:
				Events.toast.emit("Is gaadi se koi kaam nahi milta (abhi).")
		return
	active["time_left"] = float(active["time_left"]) - delta
	world.hud.set_timer(float(active["time_left"]))
	if float(active["time_left"]) <= 0.0:
		fail("Time khatam")
		return
	if Missions.active_id != "":
		fail("Mission shuru ho gaya")
		return
	var at: Vector3 = p.vehicle.global_position if p.vehicle else p.global_position
	if active["stage"] == "pickup":
		if p.vehicle and at.distance_to(active["pickup"]) < 8.0 and p.vehicle.speed() < 3.0:
			active["stage"] = "drop"
			active["crashes"] = p.vehicle.crash_count
			if active.get("passenger") and is_instance_valid(active["passenger"]):
				active["passenger"].queue_free()
			world.clear_marker("job")
			world.set_marker("job", active["drop"], "job")
			world.hud.set_objective("Drop karo: %s" % str(active.get("drop_label", "destination")))
	elif active["stage"] == "drop":
		if p.vehicle and at.distance_to(active["drop"]) < 8.0 and p.vehicle.speed() < 3.0:
			_complete(p)

func start(id: String) -> void:
	var j: Dictionary = Registry.jobs[id]
	var g: RoadGraph = world.graph
	var here: Vector3 = world.player.vehicle.global_position
	var near := g.nodes_within(here, 220.0)
	if near.size() < 2:
		return
	var a: int = near[rng.randi() % near.size()]
	var pickup := g.sidewalk_point(a, g.adj[a][0], 0.5, 1.0) if g.adj[a].size() > 0 else g.nodes[a]
	var km := rng.randf_range(float(j.get("min_km", 0.6)), float(j.get("max_km", 2.0)))
	var far := g.nodes_within(pickup, km * 1000.0 + 150.0).filter(func(n): return g.nodes[n].distance_to(pickup) > km * 1000.0 - 150.0)
	if far.is_empty():
		far = [g.nearest_node(pickup + Vector3(0, 0, -km * 1000.0))]
	var b: int = far[rng.randi() % far.size()]
	var drop := g.nodes[b] + Vector3(6, 0, 6)
	var dist_km := pickup.distance_to(drop) / 1000.0
	var rep := int(repeat_count.get(id, 0))
	var pay := int((float(j.get("base_pay", 100)) + dist_km * float(j.get("pay_per_km", 60))) * maxf(0.6, 1.0 - rep * 0.05))
	active = {
		"id": id, "pickup": pickup, "drop": drop, "pay": pay, "stage": "pickup",
		"time_left": 40.0 + dist_km * float(j.get("time_per_km", 75)) * 1.4,
		"careful_bonus": float(j.get("careful_bonus", 0.0)),
		"drop_label": Registry.zones.get(Registry.zone_at(drop), {}).get("name", "destination"),
	}
	if id == "taxi_fare":
		var npc: NPC = world.spawn_npc("town_%d" % rng.randi_range(0, 15), pickup, "story")
		npc.mission_tag = "job"
		active["passenger"] = npc
	world.set_marker("job", pickup, "job")
	world.hud.set_objective("%s: savari/saamaan uthao" % str(j.get("name", id)))
	Events.job_started.emit(id)

func _complete(p: Player) -> void:
	var id := str(active["id"])
	var pay := int(active["pay"])
	var crashes: int = p.vehicle.crash_count - int(active.get("crashes", 0))
	if crashes <= 1 and float(active["careful_bonus"]) > 0.0:
		pay += int(pay * float(active["careful_bonus"]))
	if done_today < int(Registry.config.get("daily_bonus_jobs", 3)):
		pay += int(pay * 0.5)
		done_today += 1
	repeat_count[id] = int(repeat_count.get(id, 0)) + 1
	Economy.add_cash(pay, "job:" + id)
	world.clear_marker("job")
	world.hud.set_objective("")
	world.hud.set_timer(-1)
	Events.job_completed.emit(id, pay)
	world.hud.job_done(pay, func():
		AdService.show_rewarded("job_double")
		var res = await AdService.rewarded_done
		if res[1]:
			Economy.add_cash(pay, "ad_double")
			Events.toast.emit("Double! +Rs %d" % pay))
	active = {}
	AdService.maybe_show_interstitial("after_job")

func fail(reason: String) -> void:
	if active.is_empty():
		return
	world.clear_marker("job")
	world.hud.set_objective("")
	world.hud.set_timer(-1)
	if active.get("passenger") and is_instance_valid(active["passenger"]):
		active["passenger"].queue_free()
	Events.job_failed.emit(str(active["id"]), reason)
	Events.toast.emit("Kaam fail: " + reason)
	active = {}
