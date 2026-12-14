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
	# floor, walls, ceiling
	var floor_m := MeshKit.box(n, Vector3(W, 0.4, L), Vector3(0, -0.2, 0), "#e9e4da")
	floor_m.material_override = MeshKit.mat("#e9e4da", false, 0.15)
	MeshKit.static_box(n, Vector3(W, 0.4, L), Vector3(0, -0.2, 0))
	MeshKit.box(n, Vector3(4, 0.02, L - 6), Vector3(0, 0.02, 1), "#7a1420")       # red carpet
	for sx: float in [-1.0, 1.0]:
		MeshKit.box(n, Vector3(0.4, H, L), Vector3(sx * W * 0.5, H * 0.5, 0), "#d9d0bd")
		MeshKit.static_box(n, Vector3(0.4, H, L), Vector3(sx * W * 0.5, H * 0.5, 0))
		for i in 5:
			var pz := -L * 0.4 + i * L * 0.2
			MeshKit.box(n, Vector3(0.8, H, 0.8), Vector3(sx * (W * 0.5 - 0.6), H * 0.5, pz), "#c9b27a")
	MeshKit.box(n, Vector3(W, H, 0.4), Vector3(0, H * 0.5, -L * 0.5), "#3a1418")
	MeshKit.static_box(n, Vector3(W, H, 0.4), Vector3(0, H * 0.5, -L * 0.5))
	MeshKit.box(n, Vector3(W, H, 0.4), Vector3(0, H * 0.5, L * 0.5), "#d9d0bd")
	MeshKit.static_box(n, Vector3(W, H, 0.4), Vector3(0, H * 0.5, L * 0.5))
	MeshKit.box(n, Vector3(W, 0.4, L), Vector3(0, H, 0), "#efe8d6")
	# stage and podium
	MeshKit.box(n, Vector3(W * 0.7, 1.0, 9), Vector3(0, 0.5, -L * 0.5 + 5), "#2a0f12")
	MeshKit.static_box(n, Vector3(W * 0.7, 1.0, 9), Vector3(0, 0.5, -L * 0.5 + 5))
	MeshKit.box(n, Vector3(1.4, 1.3, 0.8), Vector3(-7, 1.65, -L * 0.5 + 7.5), "#5a3a1a")
	var sign_l := MeshKit.label(n, "SONE KI BOLI", Vector3(0, 9.0, -L * 0.5 + 0.4), 260, Color(1.0, 0.82, 0.35))
	sign_l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	var lot := MeshKit.label(n, "LOT 47", Vector3(6, 6.0, -L * 0.5 + 0.4), 160, Color(1, 0.95, 0.85))
	lot.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	build_rusty_taxi(n, Vector3(4, 1.0, -L * 0.5 + 5))
	# chandeliers
	for i in 3:
		var cz := -L * 0.3 + i * L * 0.3
		var ch := MeshKit.sphere(n, 0.9, Vector3(0, H - 2.0, cz), "#ffe6a0")
		ch.material_override = MeshKit.mat("#ffe6a0", true)
		var l := OmniLight3D.new()
		l.position = Vector3(0, H - 2.5, cz)
		l.omni_range = 24.0
		l.light_energy = 2.4
		l.light_color = Color(1.0, 0.88, 0.65)
		n.add_child(l)
	# stage spotlights on lot 47 and the podium
	for target: Vector3 in [Vector3(4, 1.0, -L * 0.5 + 5), Vector3(-7, 1.6, -L * 0.5 + 7.5)]:
		var sp := SpotLight3D.new()
		n.add_child(sp)
		sp.position = target + Vector3(0, 8.0, 8.0)
		sp.look_at_from_position(sp.position, target, Vector3.UP)
		sp.spot_range = 20.0
		sp.spot_angle = 22.0
		sp.light_energy = 6.0
		sp.light_color = Color(1.0, 0.93, 0.8)
	# chairs and audience (models only, no physics: cheap)
	var audience := ["town_0", "town_3", "town_5", "town_7", "town_9", "town_11", "town_2", "town_13", "town_6", "town_14"]
	var k := 0
	for row in 4:
		for col in 6:
			var x := -9.0 + col * 3.6
			if absf(x) < 2.5:
				continue
			var z := -L * 0.5 + 13 + row * 3.2
			MeshKit.box(n, Vector3(1.0, 0.5, 1.0), Vector3(x, 0.45, z), "#8a1a24")
			MeshKit.box(n, Vector3(1.0, 1.0, 0.15), Vector3(x, 0.95, z + 0.45), "#8a1a24")
			if (row * 7 + col * 3) % 4 != 0 and k < audience.size() * 2:
				var m := CharacterModel.new()
				n.add_child(m)
				m.setup(audience[k % audience.size()])
				m.position = Vector3(x, 0.0, z)
				m.pose = "sit"
				m.animate(0, 0.016)
				k += 1
	# anchors (world space)
	Registry.register_anchor("AUCTION_DOOR", o + Vector3(0, 0.05, L * 0.5 - 2.5), "Auction hall door")
	Registry.register_anchor("AUCTION_AISLE", o + Vector3(0, 0.05, 2.0))
	Registry.register_anchor("AUCTION_SEAT_SHERU", o + Vector3(1.6, 0.05, -L * 0.5 + 13.0))
	Registry.register_anchor("AUCTION_KALA", o + Vector3(-5.4, 0.05, -L * 0.5 + 13.0))
	Registry.register_anchor("AUCTION_FOX", o + Vector3(5.4, 0.05, -L * 0.5 + 16.2))
	Registry.register_anchor("AUCTION_HOST", o + Vector3(-7, 1.0, -L * 0.5 + 6.6))
	Registry.register_anchor("AUCTION_LOT", o + Vector3(4, 1.0, -L * 0.5 + 5))
	Registry.register_anchor("AUCTION_STAGE_VIEW", o + Vector3(0, 1.0, -L * 0.5 + 9))
	Registry.register_anchor("AUCTION_PANTHER", o + Vector3(3.2, 0.05, -L * 0.5 + 13.6))
	Registry.register_anchor("AUCTION_SANDU", o + Vector3(-0.2, 0.05, -L * 0.5 + 16.4))
	return n

static func build_rusty_taxi(parent: Node3D, pos: Vector3) -> Node3D:
	## The lot-47 taxi: a static prop (no physics) on the stage.
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.position = pos  # local to parent
	VehicleModel.build(holder, "taxi", {"taxi": true, "roof_color": "#9a7a2a"}, "#4a3a2a", Vector3(1.6, 1.5, 3.7))
	holder.rotation.y = 0.6
	var plate := MeshKit.label(holder, "47", Vector3(0, 0.6, -1.9), 70, Color(1, 1, 1))
	plate.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	plate.rotation.y = PI
	return holder
