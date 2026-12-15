class_name VehicleModel
extends RefCounted
## Builds stylised low-poly vehicle bodies from primitives, per class.
## Fictional designs only; no real brand shapes or badges.

static var last_wheels: Array[Node3D] = []
static var _models := {}        # class -> Array of model entries (data/vehicle_models.json)
static var _by_id := {}
static var _scenes := {}        # glb path -> PackedScene
static var _paint_mats := {}    # colour hex -> material
static var _light_mats := {}    # lamp materials of the detailed models -> base emission
static var _lights_k := -1.0

## Head and tail lamps glow after dark (all detailed models share them).
static func set_lights(k: float) -> void:
	if absf(k - _lights_k) < 0.02:
		return
	_lights_k = k
	for m: BaseMaterial3D in _light_mats.keys():
		if is_instance_valid(m):
			m.emission_energy_multiplier = float(_light_mats[m]) * lerpf(0.6, 6.0, k)

## Detailed Blender-built models (art_src/vehicles.py). Each class has several
## fictional designs; the vehicle picks one at spawn.
static func _load_models() -> void:
	if not _by_id.is_empty():
		return
	var f := FileAccess.open("res://data/vehicle_models.json", FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return
	for e: Dictionary in d.get("models", []):
		_by_id[str(e["id"])] = e
		var c := str(e["class"])
		if not _models.has(c):
			_models[c] = []
		_models[c].append(e)

static func variants(cls: String) -> Array:
	_load_models()
	return _models.get(cls, [])

static func model_entry(id: String) -> Dictionary:
	_load_models()
	return _by_id.get(id, {})

## Picks a design for a class. need_tint: the caller asked for a colour, so
## only designs whose paint can be recoloured qualify.
static func pick_variant(cls: String, need_tint: bool, rng_val: int) -> String:
	var pool: Array = []
	for e: Dictionary in variants(cls):
		if not need_tint or bool(e.get("tint", false)):
			pool.append(e)
	if pool.is_empty():
		return ""
	return str(pool[absi(rng_val) % pool.size()]["id"])

static func build(parent: Node3D, cls: String, data: Dictionary, col: String, size: Vector3) -> Node3D:
	last_wheels.clear()
	var vid := str(data.get("variant", ""))
	if vid != "":
		var gm := _build_glb(parent, vid, data, col)
		if gm:
			return gm
	var m := Node3D.new()
	m.name = "Model"
	parent.add_child(m)
	var w := size.x
	var h := size.y
	var l := size.z
	var roof := str(data.get("roof_color", col))
	var glass := "#26323c"
	match cls:
		"bicycle", "scooter", "bike":
			var frame_col := col
			MeshKit.box(m, Vector3(0.14, 0.14, l * 0.7), Vector3(0, 0.55, 0), frame_col)
			if cls == "scooter":
				MeshKit.box(m, Vector3(0.5, 0.45, 0.8), Vector3(0, 0.55, 0.35), col)
				MeshKit.box(m, Vector3(0.45, 0.7, 0.18), Vector3(0, 0.65, -0.55), col)
				MeshKit.box(m, Vector3(0.4, 0.12, 0.6), Vector3(0, 0.85, 0.3), "#1a1a1a")
			elif cls == "bike":
				MeshKit.box(m, Vector3(0.35, 0.3, 0.55), Vector3(0, 0.8, -0.15), col)
				MeshKit.box(m, Vector3(0.3, 0.12, 0.7), Vector3(0, 0.92, 0.35), "#1a1a1a")
				MeshKit.box(m, Vector3(0.3, 0.3, 0.4), Vector3(0, 0.45, 0.1), "#555555")
			else:
				MeshKit.box(m, Vector3(0.18, 0.08, 0.3), Vector3(0, 0.95, 0.3), "#1a1a1a")
			MeshKit.box(m, Vector3(0.7, 0.05, 0.05), Vector3(0, 1.1, -l * 0.38), "#333333")
			MeshKit.box(m, Vector3(0.05, 0.5, 0.05), Vector3(0, 0.85, -l * 0.38), "#333333")
			_wheel(m, Vector3(0, 0.33, -l * 0.38), 0.33, 0.1)
			_wheel(m, Vector3(0, 0.33, l * 0.36), 0.33, 0.1)
		"auto":
			MeshKit.box(m, Vector3(w, 0.5, l * 0.9), Vector3(0, 0.6, 0.05), col)
			MeshKit.box(m, Vector3(w * 0.98, 0.12, l * 0.85), Vector3(0, h - 0.05, 0.05), roof)
			for sx: float in [-1.0, 1.0]:
				MeshKit.box(m, Vector3(0.06, h - 0.8, 0.06), Vector3(sx * w * 0.46, 0.95 + (h - 0.8) * 0.5 - 0.1, -l * 0.35), "#1d1d1d")
				MeshKit.box(m, Vector3(0.06, h - 0.8, 0.06), Vector3(sx * w * 0.46, 0.95 + (h - 0.8) * 0.5 - 0.1, l * 0.45), "#1d1d1d")
			MeshKit.box(m, Vector3(w * 0.9, 0.7, 0.06), Vector3(0, 1.25, -l * 0.42), glass)
			MeshKit.box(m, Vector3(w * 0.95, 0.5, 0.4), Vector3(0, 0.95, l * 0.35), "#2a2a2a")
			MeshKit.box(m, Vector3(0.5, 0.5, 0.5), Vector3(0, 0.6, -l * 0.45), col)
			_wheel(m, Vector3(0, 0.28, -l * 0.42), 0.28, 0.16)
			_wheel(m, Vector3(-w * 0.45, 0.28, l * 0.3), 0.28, 0.16)
			_wheel(m, Vector3(w * 0.45, 0.28, l * 0.3), 0.28, 0.16)
		"bus":
			MeshKit.box(m, Vector3(w, h - 0.5, l), Vector3(0, 0.4 + (h - 0.5) * 0.5, 0), col)
			MeshKit.box(m, Vector3(w + 0.02, 0.15, l), Vector3(0, h - 0.05, 0), roof)
			for sx: float in [-1.0, 1.0]:
				MeshKit.box(m, Vector3(0.04, 0.9, l * 0.85), Vector3(sx * w * 0.5, h * 0.62, 0.3), glass)
			MeshKit.box(m, Vector3(w * 0.9, 1.1, 0.04), Vector3(0, h * 0.6, -l * 0.5), glass)
			MeshKit.label(m, "BUS", Vector3(0, h - 0.4, -l * 0.5 - 0.05), 50, Color(1, 0.9, 0.4)).billboard = BaseMaterial3D.BILLBOARD_DISABLED
			for z in [-l * 0.35, l * 0.33]:
				for sx: float in [-1.0, 1.0]:
					_wheel(m, Vector3(sx * w * 0.45, 0.5, z), 0.5, 0.3)
		"truck", "pickup":
			var cab_l := 1.8 if cls == "truck" else 1.5
			MeshKit.box(m, Vector3(w, h * 0.7, cab_l), Vector3(0, 0.5 + h * 0.35, -l * 0.5 + cab_l * 0.5), col)
			MeshKit.box(m, Vector3(w * 0.9, h * 0.25, 0.04), Vector3(0, h * 0.75, -l * 0.5 - 0.01), glass)
			var bed_h := h * (0.8 if cls == "truck" else 0.35)
			MeshKit.box(m, Vector3(w, bed_h, l - cab_l - 0.2), Vector3(0, 0.6 + bed_h * 0.5, cab_l * 0.5 + 0.1), "#7a5a3a" if cls == "truck" else col)
			if cls == "truck":
				MeshKit.box(m, Vector3(w * 0.6, 0.4, 0.05), Vector3(0, h * 0.95, -l * 0.5 + 0.02), "#e8c21b")
			for z in [-l * 0.36, l * 0.3]:
				for sx: float in [-1.0, 1.0]:
					_wheel(m, Vector3(sx * w * 0.45, 0.45, z), 0.45, 0.28)
		"van":
			MeshKit.box(m, Vector3(w, h - 0.35, l), Vector3(0, 0.35 + (h - 0.35) * 0.5, 0), col)
			MeshKit.box(m, Vector3(w * 0.92, 0.55, 0.04), Vector3(0, h * 0.72, -l * 0.5 - 0.01), glass)
			for sx: float in [-1.0, 1.0]:
				MeshKit.box(m, Vector3(0.04, 0.5, 0.9), Vector3(sx * w * 0.5, h * 0.72, -l * 0.3), glass)
			for z in [-l * 0.33, l * 0.33]:
				for sx: float in [-1.0, 1.0]:
					_wheel(m, Vector3(sx * w * 0.45, 0.33, z), 0.33, 0.2)
		_:
			# cars: hatchback, sedan, taxi, suv, police
			var body_h := h * 0.45
			MeshKit.box(m, Vector3(w, body_h, l), Vector3(0, 0.3 + body_h * 0.5, 0), col)
			var cabin_l := l * (0.5 if cls != "hatchback" else 0.6)
			var cabin_z := l * (0.02 if cls != "hatchback" else 0.12)
			if cls == "suv" or cls == "police":
				cabin_l = l * 0.68
				cabin_z = l * 0.1
			var cab := MeshKit.box(m, Vector3(w * 0.88, h - body_h - 0.3, cabin_l), Vector3(0, 0.3 + body_h + (h - body_h - 0.3) * 0.5, cabin_z), roof)
			cab.name = "Cabin"
			MeshKit.box(m, Vector3(w * 0.8, (h - body_h - 0.3) * 0.7, 0.04), Vector3(0, 0.3 + body_h + (h - body_h - 0.3) * 0.45, cabin_z - cabin_l * 0.5 - 0.01), glass)
			MeshKit.box(m, Vector3(w * 0.8, (h - body_h - 0.3) * 0.7, 0.04), Vector3(0, 0.3 + body_h + (h - body_h - 0.3) * 0.45, cabin_z + cabin_l * 0.5 + 0.01), glass)
			for sx: float in [-1.0, 1.0]:
				MeshKit.box(m, Vector3(0.04, (h - body_h - 0.3) * 0.6, cabin_l * 0.85), Vector3(sx * w * 0.445, 0.3 + body_h + (h - body_h - 0.3) * 0.45, cabin_z), glass)
				var hl := MeshKit.box(m, Vector3(0.3, 0.12, 0.04), Vector3(sx * w * 0.32, 0.3 + body_h * 0.7, -l * 0.5 - 0.01), "#fff6d0")
				hl.material_override = MeshKit.mat("#fff6d0", true)
				var tl := MeshKit.box(m, Vector3(0.3, 0.12, 0.04), Vector3(sx * w * 0.32, 0.3 + body_h * 0.7, l * 0.5 + 0.01), "#c0201a")
				tl.material_override = MeshKit.mat("#c0201a", true)
			if data.get("taxi", false):
				MeshKit.box(m, Vector3(w, body_h * 0.5, l * 0.96), Vector3(0, 0.3 + body_h * 0.25, 0), roof)
				MeshKit.box(m, Vector3(0.5, 0.18, 0.25), Vector3(0, h + 0.05, cabin_z), "#f2c81a")
			if data.get("police", false):
				MeshKit.box(m, Vector3(w * 1.01, 0.2, l * 0.7), Vector3(0, 0.3 + body_h * 0.6, 0), "#1f3f8f")
				MeshKit.box(m, Vector3(0.9, 0.15, 0.3), Vector3(0, h + 0.05, cabin_z), "#d02020")
			var wr := 0.33 if cls != "suv" and cls != "police" else 0.4
			for z in [-l * 0.33, l * 0.33]:
				for sx: float in [-1.0, 1.0]:
					_wheel(m, Vector3(sx * w * 0.45, wr, z), wr, 0.22)
	return m

static func _wheel(parent: Node3D, pos: Vector3, r: float, width: float) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	var spin := Node3D.new()
	pivot.add_child(spin)
	var c := MeshKit.cyl(spin, r, width, Vector3.ZERO, "#151515", -1.0, 10)
	c.rotation.z = PI / 2
	MeshKit.cyl(spin, r * 0.5, width + 0.02, Vector3.ZERO, "#8a8a8a", -1.0, 6).rotation.z = PI / 2
	last_wheels.append(spin)

static func _build_glb(parent: Node3D, vid: String, data: Dictionary, col: String) -> Node3D:
	var e := model_entry(vid)
	if e.is_empty():
		return null
	var path := str(e["glb"])
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _scenes[path]
	if ps == null:
		return null
	var m := Node3D.new()
	m.name = "Model"
	parent.add_child(m)
	var inst := ps.instantiate()
	m.add_child(inst)
	var tint := bool(e.get("tint", false)) and col != ""
	var grime := float(data.get("grime", 0.0))
	var wheel_nodes := {}
	for c in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.name.begins_with("Wheel_"):
			wheel_nodes[int(str(mi.name).substr(6))] = mi
			continue
		mi.set_meta("glb_body", true)
		for si in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(si)
			if sm == null:
				continue
			var mname := sm.resource_name
			if mname in ["Headlight", "Taillight", "DestBoard"] and sm is BaseMaterial3D and not _light_mats.has(sm):
				_light_mats[sm] = (sm as BaseMaterial3D).emission_energy_multiplier
				(sm as BaseMaterial3D).emission_energy_multiplier *= lerpf(0.6, 6.0, maxf(_lights_k, 0.0))
			if mname == "Detail" and sm is BaseMaterial3D and not (sm as BaseMaterial3D).vertex_color_use_as_albedo:
				(sm as BaseMaterial3D).vertex_color_use_as_albedo = true
			if mname == "Paint" and tint:
				mi.set_surface_override_material(si, _paint(col, sm))
			elif grime > 0.0 and sm is BaseMaterial3D and mname != "Glass":
				var gm := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
				gm.albedo_color = gm.albedo_color.darkened(grime * 0.6).lerp(Color("#5a4630"), grime * 0.35)
				gm.roughness = minf(1.0, gm.roughness + grime * 0.4)
				gm.metallic *= 1.0 - grime
				mi.set_surface_override_material(si, gm)
	var keys := wheel_nodes.keys()
	keys.sort()
	for k: int in keys:
		var w: Node3D = wheel_nodes[k]
		# a pivot at the axle so spin (x) and steer (y) both turn about it
		var pivot := Node3D.new()
		pivot.name = "WheelPivot_%d" % k
		w.get_parent().add_child(pivot)
		pivot.position = w.position
		w.reparent(pivot, false)
		w.position = Vector3.ZERO
		w.rotation = Vector3.ZERO
		last_wheels.append(pivot)
	return m

static func _paint(col: String, base: Material) -> Material:
	var key := col
	if _paint_mats.has(key):
		return _paint_mats[key]
	var pm: BaseMaterial3D
	if base is BaseMaterial3D:
		pm = (base as BaseMaterial3D).duplicate() as BaseMaterial3D
	else:
		pm = StandardMaterial3D.new()
	pm.albedo_color = Color(col)
	pm.metallic = 0.55
	pm.roughness = 0.32
	pm.clearcoat_enabled = true
	pm.clearcoat = 0.6
	_paint_mats[key] = pm
	return pm

## Visible crash damage on a one-piece model: pushes the body's vertices near
## the hit in and makes the panel there a little uneven. The mesh is copied
## per vehicle on first damage, so other cars that share it stay clean.
static func dent_mesh(mi: MeshInstance3D, hit_local: Vector3, dir_local: Vector3, amt: float, seed_v: int) -> void:
	if mi.mesh == null:
		return
	if not mi.has_meta("own_mesh"):
		var mats := []
		for si in mi.mesh.get_surface_count():
			mats.append(mi.get_active_material(si))
		mi.mesh = mi.mesh.duplicate(true)
		for si in mats.size():
			mi.set_surface_override_material(si, mats[si])
		mi.set_meta("own_mesh", true)
	var am := mi.mesh as ArrayMesh
	if am == null:
		return
	var out := ArrayMesh.new()
	var mats2 := []
	for si in am.get_surface_count():
		mats2.append(mi.get_surface_override_material(si))
		var arr := am.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for vi in verts.size():
			var v := verts[vi]
			var d := v.distance_to(hit_local)
			if d < 0.9:
				var k := 1.0 - d / 0.9
				var n := sin(v.x * 23.0 + v.y * 17.0 + v.z * 13.0 + seed_v) * 0.3 + 0.7
				verts[vi] = v - dir_local * amt * k * k * n
		arr[Mesh.ARRAY_VERTEX] = verts
		out.add_surface_from_arrays(am.surface_get_primitive_type(si), arr)
	mi.mesh = out
	for si in mats2.size():
		mi.set_surface_override_material(si, mats2[si])
