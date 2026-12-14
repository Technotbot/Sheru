class_name VehicleModel
extends RefCounted
## Builds stylised low-poly vehicle bodies from primitives, per class.
## Fictional designs only; no real brand shapes or badges.

static var last_wheels: Array[Node3D] = []

static func build(parent: Node3D, cls: String, data: Dictionary, col: String, size: Vector3) -> Node3D:
	last_wheels.clear()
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
