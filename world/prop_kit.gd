class_name PropKit
extends RefCounted
## Places the Blender-built prop models (art/props/<name>.glb, made by
## art_src/props.py). Props face -Z with their origin on the floor.
## `inst` adds one copy; `multi` draws many copies of a prop in one draw call
## per material (MultiMesh), for rows of chairs, lamps and so on.

static var _scenes := {}
static var _meshes := {}


static func path(prop: String) -> String:
	return "res://art/props/%s.glb" % prop


static func exists(prop: String) -> bool:
	return ResourceLoader.exists(path(prop))


static func _scene(prop: String) -> PackedScene:
	if not _scenes.has(prop):
		_scenes[prop] = load(path(prop)) if exists(prop) else null
	return _scenes[prop] as PackedScene


static func inst(parent: Node3D, prop: String, pos: Vector3, rot_y: float = 0.0, scl: Vector3 = Vector3.ONE) -> Node3D:
	var ps := _scene(prop)
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	n.name = prop.capitalize().replace(" ", "")
	parent.add_child(n)
	n.position = pos
	n.rotation.y = rot_y
	n.scale = scl
	return n


static func _collect(prop: String) -> Array:
	## [[Mesh, Transform3D relative to the prop root], ...]
	if _meshes.has(prop):
		return _meshes[prop]
	var out := []
	var ps := _scene(prop)
	if ps != null:
		var root := ps.instantiate() as Node3D
		var stack: Array[Node] = [root]
		while not stack.is_empty():
			var nd: Node = stack.pop_back()
			if nd is MeshInstance3D:
				var mi := nd as MeshInstance3D
				var t := Transform3D.IDENTITY
				var p: Node = mi
				while p != root and p is Node3D:
					t = (p as Node3D).transform * t
					p = p.get_parent()
				out.append([mi.mesh, t])
			for ch in nd.get_children():
				stack.append(ch)
		root.free()
	_meshes[prop] = out
	return out


static func multi(parent: Node3D, prop: String, xforms: Array[Transform3D], vis_end: float = 0.0) -> Array[MultiMeshInstance3D]:
	var made: Array[MultiMeshInstance3D] = []
	for pair: Array in _collect(prop):
		var mesh: Mesh = pair[0]
		var local: Transform3D = pair[1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i] * local)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if vis_end > 0.0:
			mmi.visibility_range_end = vis_end
		parent.add_child(mmi)
		made.append(mmi)
	return made


static func xform(pos: Vector3, rot_y: float = 0.0, scl: float = 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3.ONE * scl), pos)
