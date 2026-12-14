extends Node
func _unused():
	pass
func _ready():
	var g := RoadGraph.new()
	g.build(Registry.layout)
	print("nodes=", g.nodes.size(), " edges=", g.edges.size())
	var root3 := Node3D.new()
	add_child(root3)
	var t := Time.get_ticks_msec()
	var cb := CityBuilder.new()
	cb.build(root3, g, Registry.layout, "medium")
	print("buildings=", cb.building_count, " chunks=", cb.chunks.size(), " ms=", Time.get_ticks_msec() - t)
	var p := g.find_path(g.nearest_node(Registry.anchor_pos("SPAWN_M01")), g.nearest_node(Registry.anchor_pos("MAHIM_DHABA")))
	print("path len=", p.size())
	get_tree().quit()
