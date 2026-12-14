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
	if now - _chase_t > 5.0 and van.speed() < 1.0 and OS.get_environment("PROBE") != "" and not has_meta("probed"):
		set_meta("probed", true)
		var q := PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(4.0, 2.0, 8.0)
		q.shape = bs
		q.transform = van.global_transform
		q.exclude = [van.get_rid()]
		for h in van.get_world_3d().direct_space_state.intersect_shape(q, 16):
			var c: Object = h["collider"]
			print("[probe] ", c, " ", (c as Node).get_path() if c is Node else "", " at ", (c as Node3D).global_position if c is Node3D else "")
		print("[probe] van fwd=", -van.global_transform.basis.z, " up=", van.global_transform.basis.y)
	if OS.get_environment("TRACE") != "" and now - _chase_t < 16.0:
		if not van.contact_monitor:
			van.contact_monitor = true
			van.max_contacts_reported = 8
		print("[trace] t=%.2f pos=%s v=%s fs=%.2f thr=%.2f brk=%.2f steer=%.2f angv=%s contacts=%s lin_damp=%.2f mass=%.0f frz=%s" % [now - _chase_t, van.global_position, van.linear_velocity, van.forward_speed(), van.throttle, van.brake, van.steer, van.angular_velocity, van.get_colliding_bodies(), van.linear_damp, van.mass, van.freeze])
	var moved := van.global_position.distance_to(_van_start)
	if OS.get_environment("FULL") != "":
		var dest := Registry.anchor_pos(str(st.get("anchor", "")))
		if Missions.active_id == "P0" and str(world.runner.current_step.get("type", "")) != "chase":
			print("VAN REACHED DEST t=%.0f" % (now - _chase_t))
			get_tree().quit(0)
		elif van.ai and van.ai.arrived and OS.get_environment("FOLLOW") == "":
			# player sat still: the van must still drive the whole route on its own
			print("VAN REACHED DEST (player idle) t=%.0f" % (now - _chase_t))
			get_tree().quit(0)
		elif now - _chase_t > 150.0:
			_fail("van did not reach dest; dist=%.0f" % van.global_position.distance_to(dest))
		return
	# must clear the first junctions and the old ground seams (z -620, -570)
	if moved > 200.0:
		print("VAN MOVES OK moved=%.0f" % moved)
		get_tree().quit(0)
	elif now - _chase_t > 40.0:
		_fail("van stuck, moved only %.1f m" % moved)
