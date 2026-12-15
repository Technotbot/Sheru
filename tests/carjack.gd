extends Node
## QA (v0.7): taking a car with a driver. Sheru walks to the driver's door, it
## swings open, the driver is pulled out, Sheru gets in, the door shuts. No
## stars at that moment: only the victim's reaction decides. Runs once per
## reaction (fight, flee, call, photo) via CARJACK_FORCE in tools/qa_all.sh.
var world: GameWorld
var t := 0.0
var car: Vehicle
var phase := 0
var door_seen := false
var victim: NPC
var entered_at := -1.0
var stars_at_entry := -1
var react := ""
var called := false

func _ready() -> void:
	react = OS.get_environment("CARJACK_FORCE")
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	world.start(true)
	world.population.enabled = false
	Missions.active_id = ""
	world.runner.set_process(false)
	Events.crime_committed.connect(func(k, _p, _v): if k == "vehicle_theft": called = true)

func _physics_process(delta: float) -> void:
	t += delta
	var pl := world.player
	if phase == 0 and t > 1.0:
		phase = 1
		var p := pl.global_position + Vector3(3.2, 0.6, 0)
		for ov in get_tree().get_nodes_in_group("vehicles"):
			if (ov as Node3D).global_position.distance_to(pl.global_position) < 30.0:
				ov.queue_free()   # parked cars nearby: the test wants this one
		car = world.spawn_vehicle("car", p, Vector3(0, 0, -1))
		car.persistent = true
		car.set_ai(Node.new(), "town_3")
		Wanted.set_stars(0)
		# a passer-by so the call has a witness
		world.spawn_npc("town_4", p + Vector3(6, 0, 6), "ped")
	if phase == 1 and t > 2.0:
		phase = 2
		pl.try_enter_vehicle()
	if phase == 2:
		var dp := car.get_node_or_null("DriverDoor") as Node3D
		if dp and dp.visible and dp.rotation.y > 0.8:
			door_seen = true
		if victim == null:
			for n in get_tree().get_nodes_in_group("npc"):
				if n is NPC and (n as NPC).carjack_reaction != "":
					victim = n
		if pl.vehicle != null and entered_at < 0.0:
			entered_at = t
			stars_at_entry = Wanted.stars
			print("CARJACK in car t=%.1f door_opened=%s victim=%s reaction=%s stars=%d" % [t, door_seen, victim != null, victim.carjack_reaction if victim else "-", Wanted.stars])
			# drive off so a fighter gives up and calls
			pl.vehicle.throttle = 1.0
		if entered_at > 0.0 and pl.vehicle and t > entered_at + 2.0 and t < entered_at + 2.1:
			# drive away (input is read from the keyboard, so just move the car)
			pl.vehicle.global_position += -pl.vehicle.global_transform.basis.z * 30.0
	if entered_at > 0.0 and t > entered_at + 14.0:
		var dp2 := car.get_node_or_null("DriverDoor") as Node3D
		var closed := dp2 == null or not dp2.visible
		var want_call := react in ["call", "photo", "fight"]
		var ok := door_seen and victim != null and stars_at_entry == 0 and closed and (called == want_call or react == "")
		print("CARJACK reaction=%s called=%s stars=%d door_closed=%s victim_state=%s act=%s d=%.1f" % [victim.carjack_reaction if victim else "-", called, Wanted.stars, closed, victim.state if victim else "-", victim.activity if victim else "-", victim.global_position.distance_to(pl.global_position) if victim else -1.0])
		print("CARJACK ok" if ok else "CARJACK FAIL")
		get_tree().quit(0 if ok else 1)
	if t > 40.0:
		print("CARJACK FAIL timeout entered=", entered_at)
		get_tree().quit(1)
