class_name SeaFx
extends Node3D
## Marine Drive sea life: concrete tetrapods along the wall, waves that burst
## into spray against it (with sound), and water physics for anything that goes
## in. Crates and boxes float and drift with the swell, bins and cones sink,
## cars float nose-down for a few seconds, fill up and go under with bubbles.

const TETRA_STEP := 1.7
const CHUNK := 300.0
const SPRAY_R := 70.0
## how heavy things are compared with water (below 1 floats)
const DENSITY := {"crate": 0.55, "box": 0.45, "stool": 0.6, "cone": 1.6, "dustbin": 1.3}

var graph: RoadGraph
var _spray_pool: Array[CPUParticles3D] = []
var _spray_i := 0
var _spray_t := 2.0
var _bubbles: Dictionary = {}     # instance id -> CPUParticles3D
var _tetra_mesh: ArrayMesh

func setup(g: RoadGraph) -> void:
	graph = g
	name = "SeaFx"
	_build_tetrapods()
	for i in 3:
		var p := _make_spray()
		add_child(p)
		_spray_pool.append(p)

# ------------------------------------------------------------ tetrapods

func _tetrapod() -> ArrayMesh:
	# four tapered legs from one centre, pointing at a tetrahedron's corners
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dirs := [Vector3(0, 1, 0), Vector3(0.943, -0.333, 0), Vector3(-0.471, -0.333, 0.816), Vector3(-0.471, -0.333, -0.816)]
	var leg := CylinderMesh.new()
	leg.top_radius = 0.16
	leg.bottom_radius = 0.34
	leg.height = 0.95
	leg.radial_segments = 6
	leg.rings = 1
	for d: Vector3 in dirs:
		var b := Basis()
		var up := Vector3.UP
		if absf(d.dot(up)) > 0.99:
			b = Basis() if d.y > 0 else Basis(Vector3.RIGHT, PI)
		else:
			var axis := up.cross(d).normalized()
			b = Basis(axis, up.angle_to(d))
		st.append_from(leg, 0, Transform3D(b, d * 0.47))
	st.generate_normals()
	return st.commit()

func _build_tetrapods() -> void:
	_tetra_mesh = _tetrapod()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.52, 0.5, 0.46)
	mat.roughness = 0.95
	_tetra_mesh.surface_set_material(0, mat)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4747
	var chunks: Dictionary = {}
	var z := 15.0
	var north := graph.north_z - 30.0
	while z > north:
		var cx := graph.coast_x(z)
		for row in 2:
			var p := Vector3(cx - 1.9 - row * 1.25 + rng.randf_range(-0.25, 0.25), Ocean.SEA_Y - 0.25 + row * -0.2 + rng.randf_range(-0.1, 0.15), z + rng.randf_range(-0.4, 0.4) + row * 0.8)
			var b := Basis.from_euler(Vector3(rng.randf_range(-PI, PI), rng.randf_range(-PI, PI), rng.randf_range(-PI, PI)))
			var key := int(floor(z / CHUNK))
			if not chunks.has(key):
				chunks[key] = []
			chunks[key].append(Transform3D(b.scaled(Vector3.ONE * rng.randf_range(0.9, 1.15)), p))
		z -= TETRA_STEP
	for key: int in chunks.keys():
		var xs: Array = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _tetra_mesh
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = "Tetrapods_%d" % key
		mmi.visibility_range_end = 260.0 if Settings.quality_tier() == "low" else 420.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

# ------------------------------------------------------------ spray

func _make_spray() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 70
	p.lifetime = 1.8
	p.explosiveness = 0.85
	p.direction = Vector3(0.35, 1, 0)
	p.spread = 24.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 8.5
	p.gravity = Vector3(0, -9.8, 0)
	p.damping_min = 0.6
	p.damping_max = 1.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.4, 0.2, 3.5)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.9
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.85))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.92, 0.95, 0.96)
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gg := Gradient.new()
	gg.set_color(0, Color(1, 1, 1, 1))
	gg.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = gg
	gt.width = 32
	gt.height = 32
	m.albedo_texture = gt
	q.material = m
	p.mesh = q
	return p

func _spray_tick(delta: float, cam_p: Vector3) -> void:
	_spray_t -= delta
	if _spray_t > 0.0:
		return
	var wet := 1.0 if Clock.weather == "rain" else 0.0
	_spray_t = randf_range(2.2, 5.0) * (0.6 if wet > 0.0 else 1.0)
	var cx := graph.coast_x(cam_p.z)
	if absf(cam_p.x - cx) > SPRAY_R:
		return
	var z := cam_p.z + randf_range(-35.0, 35.0)
	var at := Vector3(graph.coast_x(z) - 1.2, Ocean.SEA_Y + 0.6, z)
	var p := _spray_pool[_spray_i]
	_spray_i = (_spray_i + 1) % _spray_pool.size()
	p.global_position = at
	p.rotation.y = 0.0
	p.initial_velocity_max = 8.5 + wet * 3.0
	p.restart()
	Audio.play("wave_crash", at, -6.0 + wet * 3.0)

# ------------------------------------------------------------ floating

func _in_sea(p: Vector3) -> bool:
	return p.z <= 30.0 and p.x < graph.coast_x(p.z) - 0.4

func _physics_process(delta: float) -> void:
	if graph == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		_spray_tick(delta, cam.global_position)
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as RigidBody3D
		if v and is_instance_valid(v):
			_float(v, 0.0, delta)
	var lp: Node = get_parent().get("loose_props") if get_parent() else null
	if lp and lp.get("_live") is Dictionary:
		for b: Variant in (lp.get("_live") as Dictionary).values():
			if b is RigidBody3D and is_instance_valid(b):
				_float(b as RigidBody3D, float(DENSITY.get(str((b as RigidBody3D).get_meta("kind", "crate")), 0.6)), delta)

## Buoyancy against the CPU copy of the swell. density 0 = a vehicle (floats,
## then floods over ~7 s and sinks).
func _float(b: RigidBody3D, density: float, _delta: float) -> void:
	var p := b.global_position
	if not _in_sea(p):
		if b.has_meta("sea_t"):
			b.remove_meta("sea_t")
		return
	var h := Ocean.height(p.x, p.z)
	var depth := h - p.y
	if depth < -1.5:
		return
	if not b.has_meta("sea_t"):
		b.set_meta("sea_t", Time.get_ticks_msec() / 1000.0)
		var hit := clampf(-b.linear_velocity.y / 8.0, 0.3, 1.0)
		Audio.play("splash", Vector3(p.x, h, p.z), -4.0 + hit * 6.0, 1.0 if b.mass < 200.0 else 0.75)
		var sp := _spray_pool[_spray_i]
		_spray_i = (_spray_i + 1) % _spray_pool.size()
		sp.global_position = Vector3(p.x, h, p.z)
		sp.restart()
	b.sleeping = false
	var t_in: float = Time.get_ticks_msec() / 1000.0 - float(b.get_meta("sea_t"))
	var dens := density
	if density <= 0.0:
		# cars: float high at first, then flood (heavier at the engine end) and sink
		dens = lerpf(0.45, 1.6, clampf((t_in - 1.5) / 9.0, 0.0, 1.0))
		_bubble(b, t_in > 2.0 and depth > 0.2)
	var sub := clampf((depth + 0.3) / 0.8, 0.0, 1.0)
	var lift := b.mass * 9.8 * sub / maxf(dens, 0.05)
	b.apply_central_force(Vector3(0, lift, 0))
	# water drag, and the swell nudging things toward the wall
	b.apply_central_force(-b.linear_velocity * b.mass * 1.6 * sub)
	b.apply_central_force(Vector3(0.6, 0, 0.15) * b.mass * sub)
	b.apply_torque(-b.angular_velocity * b.mass * 0.8 * sub)
	if density <= 0.0:
		# the heavy engine pulls the nose down
		b.apply_torque(b.global_basis.x * b.mass * 1.4 * sub * clampf(t_in / 3.0, 0.0, 1.0))

func _bubble(b: RigidBody3D, on: bool) -> void:
	var id := b.get_instance_id()
	var p: CPUParticles3D = _bubbles.get(id)
	if on and p == null:
		p = CPUParticles3D.new()
		p.amount = 40
		p.lifetime = 1.2
		p.direction = Vector3.UP
		p.spread = 30.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 1.6
		p.gravity = Vector3(0, 1.5, 0)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.7, 0.2, 1.6)
		p.scale_amount_min = 0.1
		p.scale_amount_max = 0.3
		var s := SphereMesh.new()
		s.radius = 0.12
		s.height = 0.24
		s.radial_segments = 6
		s.rings = 3
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.9, 0.95, 1.0, 0.6)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s.material = m
		p.mesh = s
		b.add_child(p)
		_bubbles[id] = p
	elif p != null and is_instance_valid(p):
		p.emitting = on
