class_name Interiors
extends RefCounted
## Interior sets built away from the street map (floating high above the city,
## out of sight), entered by teleport with a fade. Each registers its anchors.

static func build_auction_hall(parent: Node3D) -> Node3D:
	var o := Vector3(1350, 400, -5400)
	var n := Node3D.new()
	n.name = "AuctionHall"
	n.position = o
	parent.add_child(n)
	var W := 30.0
	var L := 40.0
	var H := 12.0
	var props := PropKit.exists("auction_chair")
	# polished marble floor with a dark inlay border and a red carpet aisle
	var floor_m := MeshKit.box(n, Vector3(W, 0.4, L), Vector3(0, -0.2, 0), "#ece6da")
	floor_m.material_override = MeshKit.mat("#ece6da", false, 0.08)
	MeshKit.static_box(n, Vector3(W, 0.4, L), Vector3(0, -0.2, 0))
	for sx: float in [-1.0, 1.0]:
		var band := MeshKit.box(n, Vector3(0.5, 0.01, L - 2), Vector3(sx * (W * 0.5 - 1.6), 0.005, 0), "#3a2a20")
		band.material_override = MeshKit.mat("#3a2a20", false, 0.1)
	var carpet := MeshKit.box(n, Vector3(2.4, 0.025, L - 12), Vector3(0, 0.0125, 4.5), "#7a1420")
	carpet.material_override = MeshKit.mat("#7a1420", false, 0.95)
	for sx: float in [-1.0, 1.0]:
		MeshKit.box(n, Vector3(0.08, 0.03, L - 12), Vector3(sx * 1.24, 0.015, 4.5), "#c9a040")
	# walls: carved panels with gold mouldings and sconces (fallback: flat boxes)
	for sx: float in [-1.0, 1.0]:
		MeshKit.static_box(n, Vector3(0.4, H, L), Vector3(sx * (W * 0.5 + 0.2), H * 0.5, 0))
		if props:
			for i in 10:
				PropKit.inst(n, "wall_panel", Vector3(sx * W * 0.5, 0, -L * 0.5 + 2.0 + i * 4.0), sx * PI * 0.5)
		else:
			MeshKit.box(n, Vector3(0.4, H, L), Vector3(sx * W * 0.5, H * 0.5, 0), "#d9d0bd")
	MeshKit.static_box(n, Vector3(W, H, 0.4), Vector3(0, H * 0.5, -L * 0.5 - 0.2))
	MeshKit.static_box(n, Vector3(W, H, 0.4), Vector3(0, H * 0.5, L * 0.5 + 0.2))
	MeshKit.box(n, Vector3(W, H, 0.4), Vector3(0, H * 0.5, -L * 0.5 - 0.2), "#3a1418")
	if props:
		for i in 8:
			PropKit.inst(n, "wall_panel", Vector3(-W * 0.5 + 1.875 + i * 3.75, 0, L * 0.5), 0.0, Vector3(0.94, 1, 1))
	else:
		MeshKit.box(n, Vector3(W, H, 0.4), Vector3(0, H * 0.5, L * 0.5 + 0.2), "#d9d0bd")
	# coffered ceiling: cream plaster with gold beams
	MeshKit.box(n, Vector3(W, 0.4, L), Vector3(0, H + 0.2, 0), "#efe8d6")
	for i in 7:
		MeshKit.box(n, Vector3(W, 0.35, 0.35), Vector3(0, H - 0.17, -L * 0.5 + 2.0 + i * 6.0), "#b8913a")
	for sx: float in [-1.0, -0.33, 0.33, 1.0]:
		MeshKit.box(n, Vector3(0.35, 0.35, L), Vector3(sx * W * 0.42, H - 0.17, 0), "#b8913a")
	# marble columns along both walls
	for sx: float in [-1.0, 1.0]:
		for i in 5:
			var pz := -L * 0.4 + i * L * 0.2
			if props:
				PropKit.inst(n, "column", Vector3(sx * (W * 0.5 - 0.9), 0, pz), 0.0, Vector3(1.0, H / 8.0, 1.0))
			else:
				MeshKit.box(n, Vector3(0.8, H, 0.8), Vector3(sx * (W * 0.5 - 0.6), H * 0.5, pz), "#c9b27a")
	# stage with velvet skirt and front steps, curtains framing it
	MeshKit.static_box(n, Vector3(W * 0.7, 1.0, 9), Vector3(0, 0.5, -L * 0.5 + 5))
	if props:
		PropKit.inst(n, "stage", Vector3(0, 0, -L * 0.5 + 5), PI)
		for sx: float in [-1.0, 1.0]:
			var cur := PropKit.inst(n, "curtain", Vector3(sx * 9.0, 1.0, -L * 0.5 + 1.0), PI, Vector3(1.0, 1.25, 1.0))
			if cur and sx > 0:
				cur.scale.x = -1.0  # mirror so both tie-backs face the stage centre
		var drape := MeshKit.box(n, Vector3(W * 0.7, 2.2, 0.3), Vector3(0, H - 1.1, -L * 0.5 + 1.2), "#6e0f1a")
		drape.material_override = MeshKit.mat("#6e0f1a", false, 0.9)
		PropKit.inst(n, "podium", Vector3(-7, 1.0, -L * 0.5 + 7.5), PI)
	else:
		MeshKit.box(n, Vector3(W * 0.7, 1.0, 9), Vector3(0, 0.5, -L * 0.5 + 5), "#2a0f12")
		MeshKit.box(n, Vector3(1.4, 1.3, 0.8), Vector3(-7, 1.65, -L * 0.5 + 7.5), "#5a3a1a")
	var sign_l := MeshKit.label(n, "SONE KI BOLI", Vector3(0, 8.4, -L * 0.5 + 0.6), 190, Color(1.0, 0.82, 0.35))
	sign_l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	var lot := MeshKit.label(n, "LOT 47", Vector3(4, 6.4, -L * 0.5 + 0.6), 130, Color(1, 0.95, 0.85))
	lot.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	build_rusty_taxi(n, Vector3(4, 1.0, -L * 0.5 + 5))
	# warm gold wall sconces + stage brass trim batched into two MultiMesh draw calls
	var sconce_xf: Array[Transform3D] = []
	for sx: float in [-1.0, 1.0]:
		for i in 6:
			sconce_xf.append(Transform3D(Basis.IDENTITY, Vector3(sx * (W * 0.5 - 0.18), 4.2, -L * 0.36 + i * (L * 0.14))))
	MeshKit.multi_box(n, Vector3(0.18, 0.55, 0.24), "#ffd884", sconce_xf, true, 0.3)
	var crest := MeshKit.label(n, "GOLD CIRCLE AUCTIONEERS", Vector3(0, 7.2, -L * 0.5 + 0.62), 78, Color(0.95, 0.86, 0.62))
	crest.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	crest.double_sided = false
	# velvet rope lines along the aisle
	if props:
		for sx: float in [-1.0, 1.0]:
			for i in 3:
				PropKit.inst(n, "rope_post", Vector3(sx * 1.5, 0, L * 0.5 - 4.0 - i * 1.0))
	# chandeliers: real light from three, glow from all
	for i in 3:
		var cz := -L * 0.3 + i * L * 0.3
		if props:
			PropKit.inst(n, "chandelier", Vector3(0, H - 1.7, cz), 0.0, Vector3.ONE * 1.6)
		else:
			var ch := MeshKit.sphere(n, 0.9, Vector3(0, H - 2.0, cz), "#ffe6a0")
			ch.material_override = MeshKit.mat("#ffe6a0", true)
		var l := OmniLight3D.new()
		l.position = Vector3(0, H - 2.8, cz)
		l.omni_range = 22.0
		l.light_energy = 2.0
		l.light_color = Color(1.0, 0.85, 0.6)
		n.add_child(l)
	if props:
		for sx: float in [-1.0, 1.0]:
			for i in 2:
				PropKit.inst(n, "chandelier", Vector3(sx * 8.5, H - 1.4, -L * 0.15 + i * L * 0.3), 0.0, Vector3.ONE * 1.1)
	# stage spotlights on lot 47 and the podium
	for target: Vector3 in [Vector3(4, 1.0, -L * 0.5 + 5), Vector3(-7, 1.6, -L * 0.5 + 7.5)]:
		var sp := SpotLight3D.new()
		n.add_child(sp)
		sp.position = target + Vector3(0, 8.0, 8.0)
		sp.look_at_from_position(sp.position, target, Vector3.UP)
		sp.spot_range = 20.0
		sp.spot_angle = 22.0
		sp.light_energy = 7.0
		sp.light_color = Color(1.0, 0.93, 0.8)
	# reflections for the gold, marble and polished floor
	var probe := ReflectionProbe.new()
	probe.size = Vector3(W, H, L)
	probe.position = Vector3(0, H * 0.5, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.32, 0.24, 0.18)
	probe.ambient_color_energy = 0.6
	n.add_child(probe)
	# seating: 5 rows x 7 per side either side of the aisle. Story seats stay
	# empty for the actors, and so do the seats in their camera lanes.
	var cols: Array[float] = []
	for i in 7:
		cols.append(1.6 + i * (9.2 - 1.6) / 6.0)
	var rows: Array[float] = [-6.4, -3.2, 0.0, 3.2, 6.4]
	var reserved: Array[Vector2] = [Vector2(1.6, -6.4), Vector2(-5.4, -6.4), Vector2(5.4, -6.4), Vector2(6.667, -6.4),
		Vector2(-4.133, 6.4), Vector2(4.133, 6.4)]
	var no_chair: Array[Vector2] = [Vector2(2.867, -6.4)]  # Panther stands here, behind Bhai
	var xf: Array[Transform3D] = []
	var audience := ["town_0", "town_3", "town_5", "town_7", "town_9", "town_11", "town_2", "town_13", "town_6", "town_14",
		"town_1", "town_4", "town_8", "town_10", "town_12", "town_15"]
	var k := 0
	for ri in rows.size():
		for ci in cols.size():
			for sx: float in [-1.0, 1.0]:
				var p := Vector2(sx * cols[ci], rows[ri])
				var skip := false
				for q: Vector2 in no_chair:
					if p.distance_to(q) < 0.3:
						skip = true
				if skip:
					continue
				xf.append(PropKit.xform(Vector3(p.x, 0, p.y), 0.0, 1.05))
				var seat := Node3D.new()
				seat.name = "Seat"
				n.add_child(seat)
				seat.position = Vector3(p.x, 0.0, p.y)
				seat.add_to_group("seat")
				if not props:
					MeshKit.box(n, Vector3(1.0, 0.5, 1.0), Vector3(p.x, 0.45, p.y), "#8a1a24")
					MeshKit.box(n, Vector3(1.0, 1.0, 0.15), Vector3(p.x, 0.95, p.y + 0.45), "#8a1a24")
				var empty := false
				for q: Vector2 in reserved:
					# the seat itself, and the seats just in front (camera side) of it
					if p.distance_to(q) < 0.3 or (absf(p.x - q.x) < 1.5 and p.y < q.y and q.y - p.y < 3.5):
						empty = true
				if ri == 0 and absf(p.x) < 7.0:
					empty = true  # front VIP row stays clear for close-ups
				if empty or (ri * 5 + ci * 3 + int(sx)) % 5 == 0:
					continue
				var m := CharacterModel.new()
				n.add_child(m)
				m.setup(audience[k % audience.size()])
				m.position = Vector3(p.x, 0.0, p.y)
				seat.set_meta("taken_by", m)
				m.pose = "sit"
				m.settle()
				k += 1
	if props:
		PropKit.multi(n, "auction_chair", xf, 45.0)
	# anchors (world space)
	Registry.register_anchor("AUCTION_DOOR", o + Vector3(0, 0.05, L * 0.5 - 2.5), "Auction hall door")
	Registry.register_anchor("AUCTION_AISLE", o + Vector3(0, 0.05, 2.0))
	Registry.register_anchor("AUCTION_SEAT_SHERU", o + Vector3(1.6, 0.05, -L * 0.5 + 13.6))
	Registry.register_anchor("AUCTION_KALA", o + Vector3(-5.4, 0.05, -L * 0.5 + 13.6))
	Registry.register_anchor("AUCTION_FOX", o + Vector3(5.4, 0.05, -L * 0.5 + 13.6))
	Registry.register_anchor("AUCTION_MEERA", o + Vector3(6.667, 0.05, -L * 0.5 + 13.6))
	Registry.register_anchor("AUCTION_FOYER", o + Vector3(0, 0.05, L * 0.5 - 5.0))
	Registry.register_anchor("AUCTION_HOST", o + Vector3(-7, 1.0, -L * 0.5 + 6.6))
	Registry.register_anchor("AUCTION_LOT", o + Vector3(4, 1.0, -L * 0.5 + 5))
	Registry.register_anchor("AUCTION_STAGE_VIEW", o + Vector3(0, 1.0, -L * 0.5 + 9))
	Registry.register_anchor("AUCTION_PANTHER", o + Vector3(3.0, 0.05, -L * 0.5 + 14.2))
	Registry.register_anchor("AUCTION_SANDU", o + Vector3(-0.2, 0.05, -L * 0.5 + 16.4))
	return n

static func build_rusty_taxi(parent: Node3D, pos: Vector3) -> Node3D:
	## The lot-47 taxi: a static prop (no physics) on the stage.
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.position = pos  # local to parent
	VehicleModel.build(holder, "taxi", {"taxi": true, "roof_color": "#9a7a2a", "variant": "taxi_kaalipeeli", "grime": 0.55}, "#4a3a2a", Vector3(1.6, 1.5, 3.7))
	holder.rotation.y = 0.6
	var plate := MeshKit.label(holder, "47", Vector3(0, 0.6, -1.9), 70, Color(1, 1, 1))
	plate.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	plate.rotation.y = PI
	return holder

## Sheru's first room in Dharavi (M08): 5 x 4 m, cement floor, teal distemper
## walls, tin roof, a slow ceiling fan, one bare bulb, a charpai to sit on, a
## steel trunk, a calendar, clothes on hooks, a barred window and a wooden door
## with a gap under it (the envelope slides in there).
static func build_shared_room(parent: Node3D) -> Node3D:
	var o := Vector3(1350, 400, -5300)
	var n := Node3D.new()
	n.name = "SharedRoom"
	n.position = o
	parent.add_child(n)
	var W := 4.0
	var L := 5.0
	var H := 3.0
	# floor + rug
	MeshKit.box(n, Vector3(W, 0.3, L), Vector3(0, -0.15, 0), "#8c8a84")
	MeshKit.static_box(n, Vector3(W, 0.3, L), Vector3(0, -0.15, 0))
	var rug := MeshKit.box(n, Vector3(1.4, 0.012, 0.9), Vector3(0.2, 0.006, 0.2), "#7a3b2e")
	rug.material_override = MeshKit.mat("#7a3b2e", false, 0.98)
	# walls (collision + plaster + darker skirting)
	var walls := [[Vector3(W + 0.3, H, 0.15), Vector3(0, H * 0.5, L * 0.5 + 0.075)],
		[Vector3(0.15, H, L), Vector3(-W * 0.5 - 0.075, H * 0.5, 0)],
		[Vector3(0.15, H, L), Vector3(W * 0.5 + 0.075, H * 0.5, 0)]]
	for w: Array in walls:
		MeshKit.box(n, w[0], w[1], "#4f8f8c")
		MeshKit.static_box(n, w[0], w[1])
	# front wall with the door opening (door at x = 0.9)
	for seg: Array in [[Vector3(2.45, H, 0.15), Vector3(-0.775, H * 0.5, -L * 0.5 - 0.075)],
			[Vector3(0.65, H, 0.15), Vector3(1.675, H * 0.5, -L * 0.5 - 0.075)],
			[Vector3(0.9, 0.6, 0.15), Vector3(0.9, H - 0.3, -L * 0.5 - 0.075)]]:
		MeshKit.box(n, seg[0], seg[1], "#4f8f8c")
		MeshKit.static_box(n, seg[0], seg[1])
	for sk: Array in [[Vector3(W, 0.14, 0.02), Vector3(0, 0.07, L * 0.5 - 0.01)],
			[Vector3(0.02, 0.14, L), Vector3(-W * 0.5 + 0.01, 0.07, 0)],
			[Vector3(0.02, 0.14, L), Vector3(W * 0.5 - 0.01, 0.07, 0)]]:
		MeshKit.box(n, sk[0], sk[1], "#2f5654")
	# a damp patch and a crack: lived-in, not new
	MeshKit.box(n, Vector3(0.9, 0.6, 0.01), Vector3(-1.1, 2.1, L * 0.5 - 0.005), "#467e7b")
	# door (closed), with a 3 cm gap at the floor
	var door := MeshKit.box(n, Vector3(0.86, 2.07, 0.05), Vector3(0.9, 0.035 + 1.035, -L * 0.5 - 0.02), "#5a3a22")
	door.name = "RoomDoor"
	MeshKit.static_box(n, Vector3(0.86, 2.07, 0.05), Vector3(0.9, 1.07, -L * 0.5 - 0.02))
	MeshKit.box(n, Vector3(0.05, 0.05, 0.05), Vector3(0.6, 1.0, -L * 0.5 + 0.03), "#b8b8b8")   # latch
	# envelope (hidden until it slides in under the door)
	var env := MeshKit.box(n, Vector3(0.22, 0.004, 0.12), Vector3(0.95, 0.004, -L * 0.5 + 0.22), "#e8dcc0", 0.25)
	env.name = "RoomEnvelope"
	env.visible = false
	# barred window on the left wall, night outside
	var win_c := Vector3(-W * 0.5 + 0.01, 1.55, -0.4)
	var night := MeshKit.box(n, Vector3(0.02, 0.8, 0.9), win_c, "#0e1a33")
	night.material_override = MeshKit.mat("#16264a", true, 0.9)
	for i in 5:
		MeshKit.box(n, Vector3(0.03, 0.82, 0.02), win_c + Vector3(0.02, 0, -0.36 + i * 0.18), "#3a3a3a")
	MeshKit.box(n, Vector3(0.05, 0.06, 1.0), win_c + Vector3(0.02, -0.43, 0), "#3e6f6c")
	# tin roof with ribs
	MeshKit.box(n, Vector3(W + 0.3, 0.04, L + 0.3), Vector3(0, H + 0.02, 0), "#7d7f80")
	for i in 9:
		MeshKit.box(n, Vector3(0.05, 0.03, L), Vector3(-W * 0.5 + 0.25 + i * 0.44, H - 0.015, 0), "#6b6d6e")
	# ceiling fan ("Ek pankha"), turning slowly
	var fan := Node3D.new()
	fan.name = "Fan"
	n.add_child(fan)
	fan.position = Vector3(0, H - 0.42, 0.2)
	MeshKit.box(n, Vector3(0.03, 0.4, 0.03), Vector3(0, H - 0.21, 0.2), "#4a4a4a")
	MeshKit.box(fan, Vector3(0.16, 0.08, 0.16), Vector3.ZERO, "#5c5246")
	for k in 3:
		var blade := MeshKit.box(fan, Vector3(0.62, 0.012, 0.11), Vector3(0.38, 0, 0), "#6a5c4c")
		var piv := Node3D.new()
		fan.add_child(piv)
		piv.rotation.y = k * TAU / 3.0
		blade.reparent(piv, false)
	var tw := fan.create_tween().set_loops()
	tw.tween_property(fan, "rotation:y", TAU, 1.6).from(0.0)
	# bare bulb, warm
	MeshKit.box(n, Vector3(0.01, 0.35, 0.01), Vector3(1.2, H - 0.17, -1.0), "#202020")
	var bulb := MeshKit.box(n, Vector3(0.07, 0.09, 0.07), Vector3(1.2, H - 0.38, -1.0), "#ffd890")
	bulb.material_override = MeshKit.mat("#ffd890", true, 0.5)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 1.6
	lamp.omni_range = 7.0
	lamp.shadow_enabled = true
	lamp.position = Vector3(1.2, H - 0.5, -1.0)
	n.add_child(lamp)
	# charpai along the back wall: wooden frame, woven top, the seat
	var cot := Vector3(-0.4, 0, 1.75)
	for lx: float in [-0.9, 0.9]:
		for lz: float in [-0.38, 0.38]:
			MeshKit.box(n, Vector3(0.07, 0.4, 0.07), cot + Vector3(lx, 0.2, lz), "#5e3d22")
	for lz2: float in [-0.4, 0.4]:
		MeshKit.box(n, Vector3(1.95, 0.06, 0.06), cot + Vector3(0, 0.4, lz2), "#6b4628")
	var weave := MeshKit.box(n, Vector3(1.85, 0.03, 0.76), cot + Vector3(0, 0.42, 0), "#c9b48a")
	weave.material_override = MeshKit.mat("#c9b48a", false, 0.95)
	MeshKit.box(n, Vector3(0.5, 0.1, 0.3), cot + Vector3(-0.65, 0.48, 0.15), "#d8d2c4")   # pillow
	MeshKit.static_box(n, Vector3(1.95, 0.44, 0.8), cot + Vector3(0, 0.22, 0))
	var seat := Node3D.new()
	seat.name = "CotSeat"
	n.add_child(seat)
	seat.position = cot + Vector3(0.25, 0.0, -0.22)
	seat.add_to_group("seat")
	# steel trunk, calendar, hooks with clothes
	MeshKit.box(n, Vector3(0.75, 0.42, 0.45), Vector3(1.5, 0.21, 1.95), "#8f9496")
	MeshKit.box(n, Vector3(0.77, 0.03, 0.47), Vector3(1.5, 0.43, 1.95), "#a9aeb0")
	MeshKit.box(n, Vector3(0.38, 0.5, 0.01), Vector3(1.4, 1.6, L * 0.5 - 0.01), "#e9e2d0")
	MeshKit.box(n, Vector3(0.3, 0.2, 0.012), Vector3(1.4, 1.72, L * 0.5 - 0.012), "#b0403a")
	for hx: float in [-1.6, -1.2]:
		MeshKit.box(n, Vector3(0.03, 0.03, 0.08), Vector3(hx, 1.75, L * 0.5 - 0.05), "#777777")
	MeshKit.box(n, Vector3(0.45, 0.7, 0.05), Vector3(-1.6, 1.35, L * 0.5 - 0.1), "#5a6a8a")   # shirt
	MeshKit.box(n, Vector3(0.35, 0.8, 0.05), Vector3(-1.2, 1.3, L * 0.5 - 0.1), "#3a3a3a")    # trousers
	# matka with a steel glass by the door
	MeshKit.box(n, Vector3(0.3, 0.34, 0.3), Vector3(-1.6, 0.17, -L * 0.5 + 0.4), "#9a5a34")
	MeshKit.box(n, Vector3(0.07, 0.09, 0.07), Vector3(-1.35, 0.045, -L * 0.5 + 0.4), "#b8bcbe")
	# interior volume, so ambience, footsteps and rain know this is indoors
	var area := Area3D.new()
	area.add_to_group("interior")
	area.set_meta("ambience", "room_small")
	var acs := CollisionShape3D.new()
	var abs_ := BoxShape3D.new()
	abs_.size = Vector3(W, H, L)
	acs.shape = abs_
	acs.position = Vector3(0, H * 0.5, 0)
	area.add_child(acs)
	area.monitoring = false
	area.monitorable = false
	n.add_child(area)
	Registry.register_anchor("ROOM_IN", o + Vector3(0.9, 0.05, -L * 0.5 + 0.8), "Sheru's room")
	Registry.register_anchor("ROOM_COT", o + cot + Vector3(0.25, 0.05, -0.75))
	Registry.register_anchor("ROOM_VIEW", o + Vector3(0.0, 0.0, 0.6))
	Registry.register_anchor("ROOM_ENVELOPE", o + Vector3(0.95, 0.0, -L * 0.5 + 0.22))
	return n

## Fox Seth's BKC penthouse office (Chapter 3): marble & walnut floor, panoramic
## night-glass skyline (batched MultiMesh backdrop), mahogany CEO desk, VIP sofa,
## trophy cabinet and seats.
static func build_fox_office(parent: Node3D) -> Node3D:
	var o := Vector3(1350, 400, -5150)
	var n := Node3D.new()
	n.name = "FoxOffice"
	n.position = o
	parent.add_child(n)
	var W := 20.0
	var L := 16.0
	var H := 4.4
	# dark marble floor + gold wool carpet under the CEO desk
	var floor_m := MeshKit.box(n, Vector3(W, 0.3, L), Vector3(0, -0.15, 0), "#2b2d34")
	floor_m.material_override = MeshKit.mat("#2b2d34", false, 0.14)
	MeshKit.static_box(n, Vector3(W, 0.3, L), Vector3(0, -0.15, 0))
	var rug := MeshKit.box(n, Vector3(6.5, 0.02, 5.2), Vector3(0, 0.01, -2.5), "#6e5220")
	rug.material_override = MeshKit.mat("#6e5220", false, 0.92)
	# walnut side walls + glass curtain wall behind desk (-Z) overlooking BKC night skyline
	for sx: float in [-1.0, 1.0]:
		MeshKit.box(n, Vector3(0.25, H, L), Vector3(sx * (W * 0.5 + 0.125), H * 0.5, 0), "#3e2b20")
		MeshKit.static_box(n, Vector3(0.25, H, L), Vector3(sx * (W * 0.5 + 0.125), H * 0.5, 0))
	MeshKit.box(n, Vector3(W, H, 0.25), Vector3(0, H * 0.5, L * 0.5 + 0.125), "#262830")
	MeshKit.static_box(n, Vector3(W, H, 0.25), Vector3(0, H * 0.5, L * 0.5 + 0.125))
	MeshKit.box(n, Vector3(W, 0.4, L), Vector3(0, H + 0.2, 0), "#1f222a")
	# invisible collision on panoramic back window wall + mullions batched
	MeshKit.static_box(n, Vector3(W, H, 0.2), Vector3(0, H * 0.5, -L * 0.5))
	var mul_xf: Array[Transform3D] = []
	for mx in 6:
		mul_xf.append(Transform3D(Basis.IDENTITY, Vector3(-W * 0.42 + mx * (W * 0.84 / 5.0), H * 0.5, -L * 0.5)))
	MeshKit.multi_box(n, Vector3(0.16, H, 0.16), "#c9a227", mul_xf, false, 0.25)
	# outside BKC night backdrop slab + distant lit windows (2 draw calls total)
	MeshKit.box(n, Vector3(44, 24, 0.4), Vector3(0, 2.0, -L * 0.5 - 14.0), "#0a1222")
	var sky_xf: Array[Transform3D] = []
	for si in 18:
		sky_xf.append(Transform3D(Basis.IDENTITY, Vector3(-16.0 + (si % 6) * 6.4, -1.5 + int(si / 6) * 3.8, -L * 0.5 - 13.5)))
	MeshKit.multi_box(n, Vector3(2.2, 1.1, 0.2), "#ffd98a", sky_xf, true, 0.2)
	# mahogany CEO desk + brass nameplate
	var desk_p := Vector3(0, 0, -4.0)
	MeshKit.box(n, Vector3(3.6, 0.82, 1.5), desk_p + Vector3(0, 0.41, 0), "#542a18")
	MeshKit.static_box(n, Vector3(3.6, 0.82, 1.5), desk_p + Vector3(0, 0.41, 0))
	MeshKit.box(n, Vector3(0.75, 0.22, 0.14), desk_p + Vector3(0, 0.93, 0.55), "#d4af37")
	var plaque := MeshKit.label(n, "FOX HOLDINGS · GOLD CIRCLE", Vector3(0, 2.6, L * 0.5 - 0.1), 86, Color(0.95, 0.82, 0.4))
	plaque.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	plaque.rotation.y = PI
	# executive chair behind desk + 2 visitor chairs in front (added to "seat" group)
	var exec_seat := Node3D.new()
	exec_seat.name = "FoxChair"
	exec_seat.position = desk_p + Vector3(0, 0, -1.35)
	exec_seat.add_to_group("seat")
	n.add_child(exec_seat)
	MeshKit.box(n, Vector3(0.9, 0.55, 0.85), exec_seat.position + Vector3(0, 0.28, 0), "#1c1c20")
	MeshKit.box(n, Vector3(0.9, 1.1, 0.18), exec_seat.position + Vector3(0, 0.82, -0.34), "#1c1c20")
	# leather lounge sofa + glass coffee table on left side
	var sofa_p := Vector3(-6.2, 0, 1.8)
	MeshKit.box(n, Vector3(1.1, 0.5, 3.2), sofa_p + Vector3(0, 0.25, 0), "#3b2316")
	MeshKit.box(n, Vector3(0.22, 0.9, 3.2), sofa_p + Vector3(-0.45, 0.45, 0), "#3b2316")
	MeshKit.static_box(n, Vector3(1.1, 0.8, 3.2), sofa_p + Vector3(0, 0.4, 0))
	var tbl := MeshKit.box(n, Vector3(1.2, 0.42, 2.0), sofa_p + Vector3(1.9, 0.21, 0), "#7eb2c9")
	tbl.material_override = MeshKit.mat("#7eb2c9", false, 0.1)
	# trophy/bar cabinet on right wall
	MeshKit.box(n, Vector3(0.8, 2.4, 3.6), Vector3(W * 0.5 - 0.5, 1.2, 0), "#2e1e16")
	MeshKit.box(n, Vector3(0.28, 0.45, 0.28), Vector3(W * 0.5 - 0.45, 1.6, -0.6), "#d4af37")
	# warm ceiling lights (no shadows for 30+ FPS on phones)
	for lz: float in [-3.5, 3.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(0, H - 0.4, lz)
		l.omni_range = 14.0
		l.light_energy = 1.8
		l.light_color = Color(1.0, 0.9, 0.72)
		n.add_child(l)
	var probe := ReflectionProbe.new()
	probe.size = Vector3(W, H, L)
	probe.position = Vector3(0, H * 0.5, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.22, 0.2, 0.18)
	probe.ambient_color_energy = 0.55
	n.add_child(probe)
	var area := Area3D.new()
	area.add_to_group("interior")
	area.set_meta("ambience", "room_small")
	var acs := CollisionShape3D.new()
	var abs_ := BoxShape3D.new()
	abs_.size = Vector3(W, H, L)
	acs.shape = abs_
	acs.position = Vector3(0, H * 0.5, 0)
	area.add_child(acs)
	area.monitoring = false
	area.monitorable = false
	n.add_child(area)
	Registry.register_anchor("FOX_OFFICE_IN", o + Vector3(0, 0.05, L * 0.5 - 1.5), "Fox Seth Office")
	Registry.register_anchor("FOX_OFFICE_DESK", o + exec_seat.position + Vector3(0, 0.05, 0))
	Registry.register_anchor("FOX_OFFICE_SHERU", o + desk_p + Vector3(0, 0.05, 2.2))
	Registry.register_anchor("FOX_OFFICE_MEERA", o + Vector3(4.2, 0.05, -2.5))
	Registry.register_anchor("FOX_OFFICE_SOFA", o + sofa_p + Vector3(1.8, 0.05, 0.0))
	Registry.register_anchor("FOX_OFFICE_VIEW", o + Vector3(0, 0.05, 1.5))
	Registry.register_anchor("FOX_OFFICE_WINDOW", o + Vector3(-3.5, 0.05, -L * 0.5 + 1.4))
	return n
