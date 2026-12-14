extends Node
## Runs the live city for 60 simulated seconds and reports how traffic behaves
## (average speed, stuck cars, crashes). Run with --fixed-fps 60.
var world: GameWorld
var t := 0.0
var samples := 0
var speed_sum := 0.0
var stuck := {}

func _ready() -> void:
	GameState.new_game()
	world = GameWorld.new()
	add_child(world)
	Missions.world = null
	world.player.teleport(Registry.anchor_pos("DADAR_STATION"))

func _physics_process(delta: float) -> void:
	t += delta
	if t < 5.0:
		return
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v.ai == null:
			continue
		speed_sum += v.speed()
		samples += 1
		if v.speed() < 0.5:
			stuck[v] = stuck.get(v, 0.0) + delta
	if int(t * 60) % 600 == 0:
		print("t=", int(t), " vehicles=", get_tree().get_nodes_in_group("vehicles").size(), " player=", get_tree().get_nodes_in_group("player").size(), " npc=", get_tree().get_nodes_in_group("npc").size())
	if t > 65.0:
		var crashes := 0
		var cars := 0
		var long_stuck := 0
		for v in get_tree().get_nodes_in_group("vehicles"):
			if v.ai == null:
				continue
			cars += 1
			crashes += v.crash_count
			if stuck.get(v, 0.0) > 30.0:
				long_stuck += 1
		print("traffic cars=%d avg_speed=%.1f km/h crashes=%d stuck>30s=%d" % [cars, speed_sum / maxf(1, samples) * 3.6, crashes, long_stuck])
		get_tree().quit()
