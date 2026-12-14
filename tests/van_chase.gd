extends "res://tests/autoplay.gd"
## Regression test: in P0 the black van must drive off on its own during the
## chase (the autoplay bot teleports it, which hid a stuck van).
##   godot --headless --path . res://tests/van_chase.tscn

var _chase_t := -1.0
var _van_start := Vector3.ZERO
var _last_log := 0.0

func _drive(st: Dictionary) -> void:
	if str(st.get("type", "")) != "chase":
		if _chase_t > 0.0 and OS.get_environment("FULL") != "":
			print("VAN REACHED DEST, chase step finished t=%.0f" % (Time.get_ticks_msec() / 1000.0 - _chase_t))
			get_tree().quit(0)
			return
		super._drive(st)
		return
	var van := world.get_actor(str(st.get("target", ""))) as Vehicle
	if van == null:
		_fail("no van")
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _chase_t < 0.0:
		_chase_t = now
		_van_start = van.global_position
	# keep the player's car right behind so the 'waits for player' rule never triggers
	var pv: Vehicle = world.player.vehicle
	if pv and OS.get_environment("FOLLOW") != "":
		pv.global_position = van.global_position + van.global_transform.basis.z * 30.0
		pv.rotation.y = van.rotation.y
		pv.linear_velocity = van.linear_velocity
	if now - _last_log > (5.0 if OS.get_environment("FULL") != "" else 0.5):
		_last_log = now
		var drv = van.ai
		print("[van] t=%.1f d_player=%.0f pos=%s spd=%.1f thr=%.2f brk=%.2f sleep=%s steer=%.2f blocked=%s arrived=%s" % [now - _chase_t, van.global_position.distance_to(world.player.global_position), van.global_position, van.speed(), van.throttle, van.brake, van.sleeping, van.steer, drv._blocked() if drv else "nodrv", drv.arrived if drv else "-"])
	var moved := van.global_position.distance_to(_van_start)
	if OS.get_environment("FULL") != "":
		var dest := Registry.anchor_pos(str(st.get("anchor", "")))
		if Missions.active_id == "P0" and str(world.runner.current_step.get("type", "")) != "chase":
			print("VAN REACHED DEST t=%.0f" % (now - _chase_t))
			get_tree().quit(0)
		elif now - _chase_t > 150.0:
			_fail("van did not reach dest; dist=%.0f" % van.global_position.distance_to(dest))
		return
	if moved > 60.0:
		print("VAN MOVES OK moved=%.0f" % moved)
		get_tree().quit(0)
	elif now - _chase_t > 12.0:
		_fail("van stuck, moved only %.1f m" % moved)
