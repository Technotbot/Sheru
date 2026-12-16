class_name MeshKit
extends RefCounted
## Small helpers to build stylised low-poly geometry in code, with shared
## materials so draw calls batch well on mobile.

static var _mats: Dictionary = {}

static func mat(color_hex: String, emissive: bool = false, rough: float = 0.85) -> StandardMaterial3D:
	var key := "%s|%s|%.2f" % [color_hex, emissive, rough]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color_hex)
	m.roughness = rough
	if emissive:
		m.emission_enabled = true
		m.emission = Color(color_hex)
		m.emission_energy_multiplier = 1.5
	_mats[key] = m
	return m

static func box(parent: Node3D, size: Vector3, pos: Vector3, color: String, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat(color)
	mi.position = pos
	mi.rotation.y = rot_y
	parent.add_child(mi)
	return mi

static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, color: String, top_radius: float = -1.0, segments: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi

static func sphere(parent: Node3D, radius: float, pos: Vector3, color: String, scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = mat(color)
	mi.position = pos
	mi.scale = scale_v
	parent.add_child(mi)
	return mi

static func capsule(parent: Node3D, radius: float, height: float, pos: Vector3, color: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	cm.radial_segments = 10
	cm.rings = 2
	mi.mesh = cm
	mi.material_override = mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi

static func label(parent: Node3D, text: String, pos: Vector3, size_px: int = 64, color: Color = Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size_px
	l.pixel_size = 0.01
	l.modulate = color
	l.outline_size = 12
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	l.no_depth_test = false
	parent.add_child(l)
	return l

static func static_box(parent: Node3D, size: Vector3, pos: Vector3, rot_y: float = 0.0) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	sb.position = pos
	sb.rotation.y = rot_y
	parent.add_child(sb)
	return sb

static func multi_box(parent: Node3D, size: Vector3, color: String, xforms: Array[Transform3D], emissive: bool = false, rough: float = 0.85, cast_shadow: bool = false) -> MultiMeshInstance3D:
	## Batch many identical boxes into one draw call (phone-friendly).
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = size
	mm.mesh = bm
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat(color, emissive, rough)
	if not cast_shadow:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi

static func multi_cyl(parent: Node3D, radius: float, height: float, color: String, xforms: Array[Transform3D], rough: float = 0.4, segments: int = 10) -> MultiMeshInstance3D:
	## Batch many identical cylinders into one draw call (milk cans, bollards, etc.).
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	mm.mesh = cm
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat(color, false, rough)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi
