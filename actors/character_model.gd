class_name CharacterModel
extends Node3D
## Procedural low-poly animal character built from cast data (species, colours,
## height, build). Placeholder art that stays swappable: a future artist model
## only needs the same public functions (animate, punch, set_pose).

var cast_id := ""
var species := "dog"
var height := 1.8
var build_w := 1.0
var hips: Node3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var tail: Node3D
var phase := 0.0
var punch_t := 0.0
var punch_heavy := false
var pose := "stand"     # stand / sit / ride / knocked / talk / cheer / chashma
var talk_t := 0.0
var outfit := ""        # "" or "white_suit"
var glasses: Node3D

func setup(id: String, outfit_override: String = "") -> void:
	cast_id = id
	outfit = outfit_override
	var c := Registry.character(id)
	species = str(c.get("species", "dog"))
	height = float(c.get("height", 1.8))
	build_w = float(c.get("build", 1.0))
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_build(c)
	_bake_all()
	scale = Vector3.ONE * (height / 1.85)

func _build(c: Dictionary) -> void:
	var body_col := str(c.get("body", "#999999"))
	var clothes := str(c.get("clothes", "#555555"))
	var pants := str(c.get("pants", "#333333"))
	var shoes := str(c.get("shoes", "#2a2420"))
	var suit := outfit == "white_suit"
	if suit:
		clothes = "#f4f2ec"
		pants = "#ecebe4"
		shoes = "#f0ede6"
	var w := build_w
	var light := Color(body_col).lightened(0.35).to_html(false)
	hips = Node3D.new(); hips.position = Vector3(0, 0.95, 0); add_child(hips)
	torso = Node3D.new(); hips.add_child(torso)
	# pelvis + belt
	_ball(hips, 0.25 * w, Vector3(0, 0.02, 0), pants, Vector3(1.05, 0.6, 0.8))
	_ball(hips, 0.255 * w, Vector3(0, 0.1, 0), "#2b2118" if not suit else "#d8d4ca", Vector3(1.03, 0.16, 0.82))
	# torso: chest wider than waist, rounded shoulders
	_ball(torso, 0.25 * w, Vector3(0, 0.3, 0), clothes, Vector3(1.0, 0.85, 0.78))
	_ball(torso, 0.3 * w, Vector3(0, 0.56, 0), clothes, Vector3(1.08, 0.72, 0.8))
	for sx: float in [-1.0, 1.0]:
		_ball(torso, 0.12 * w, Vector3(sx * 0.29 * w, 0.68, 0), clothes)
	# open collar showing fur, plus buttons
	var v_neck := _ball(torso, 0.09, Vector3(0, 0.72, -0.2 * w), light if not suit else body_col, Vector3(1.0, 1.2, 0.4))
	v_neck.rotation.x = 0.3
	for k in 3:
		_ball(torso, 0.014, Vector3(0, 0.55 - k * 0.11, -0.235 * w), "#d9d2c0" if not suit else "#b8b2a4")
	if suit:
		# lapels, waistcoat and gold chain
		for sx: float in [-1.0, 1.0]:
			# wide peaked lapels a shade darker than the jacket so the V reads
			var lap := _ball(torso, 0.085, Vector3(sx * 0.12 * w, 0.58, -0.225 * w), "#dcd8ce", Vector3(0.6, 2.4, 0.3))
			lap.rotation.z = sx * 0.45
		# shirt or waistcoat under the open jacket (cast data: "suit_inner")
		var inner := str(c.get("suit_inner", "#c9c6bd"))
		_ball(torso, 0.2 * w, Vector3(0, 0.42, -0.1 * w), inner, Vector3(0.7, 1.3, 0.7))
		# layered gold chains (cast data: "suit_chains"), each strand longer and lower
		var strands := int(c.get("suit_chains", 1))
		for st in strands:
			var drop := 0.15 + st * 0.05
			var beads := 13 + st * 3
			var spread := 0.13 + st * 0.012
			for k in beads:
				var a := -0.95 + k * (1.9 / float(beads - 1))
				_ball(torso, 0.012 - st * 0.0015, Vector3(sin(a) * spread, 0.76 - cos(a) * drop, -0.245 * w - (1.0 - abs(a)) * 0.03), "#e3b544", Vector3(1.0, 1.0, 0.7))
		if c.get("lapel_pin", false):
			# small gold pin on the wearer's left lapel
			_ball(torso, 0.016, Vector3(-0.16 * w, 0.62, -0.255 * w), "#e3b544", Vector3(1.2, 1.0, 0.5))
	# neck
	_ball(torso, 0.1, Vector3(0, 0.84, 0), body_col, Vector3(1, 0.9, 1))
	# legs and arms (pivot at hip / shoulder; animate() rotates these)
	leg_l = _leg(Vector3(-0.12 * w, 0, 0), 0.1 * w, pants, shoes)
	leg_r = _leg(Vector3(0.12 * w, 0, 0), 0.1 * w, pants, shoes)
	arm_l = _arm(Vector3(-0.33 * w, 0.66, 0), 0.075 * w, clothes, body_col)
	arm_r = _arm(Vector3(0.33 * w, 0.66, 0), 0.075 * w, clothes, body_col)
	# head
	head = Node3D.new(); head.position = Vector3(0, 0.98, 0); torso.add_child(head)
	_species_head(c, body_col)
	if c.get("coat", "") != "":
		var coat := str(c["coat"])
		_ball(torso, 0.31 * w, Vector3(0, 0.45, 0.02), coat, Vector3(1.12, 1.25, 0.9))
		var skirt := MeshKit.cyl(torso, 0.36 * w, 0.85, Vector3(0, -0.15, 0.02), coat, 0.3 * w, 16)
		skirt.material_override = toon(coat)
		for sx: float in [-1.0, 1.0]:
			var collar := _ball(torso, 0.1, Vector3(sx * 0.16, 0.82, 0.02), coat, Vector3(0.7, 1.4, 1.2))
			collar.rotation.z = sx * -0.3
	if suit:
		# gold watch on the left wrist
		_ball(arm_l, 0.06 * w, Vector3(0, -0.6, 0), "#e0b84a", Vector3(1.1, 0.45, 1.1))
	if c.get("ring", false):
		var ring := MeshKit.sphere(arm_r, 0.035, Vector3(0.04, -0.7, -0.05), "#e0b84a")
		ring.material_override = MeshKit.mat("#e0b84a", false, 0.15)
	if suit or c.get("sunglasses", false):
		_add_glasses()

# ------------------------------------------------------------ shape helpers

## Smooth, cel-shaded sphere (the basic "clay" piece of every character).
func _ball(parent: Node3D, r: float, pos: Vector3, col: String, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere_mesh(r)
	mi.material_override = toon(col)
	mi.position = pos
	mi.scale = sc
	parent.add_child(mi)
	return mi

## Tapered limb segment with rounded ends.
func _seg(parent: Node3D, r_top: float, r_bot: float, length: float, top: Vector3, col: String) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = length
	cm.radial_segments = 14
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	mi.material_override = toon(col)
	mi.position = top + Vector3(0, -length * 0.5, 0)
	parent.add_child(mi)
	_ball(parent, r_top, top, col)
	_ball(parent, r_bot, top + Vector3(0, -length, 0), col)

func _leg(at: Vector3, r: float, pants: String, shoe: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	hips.add_child(pivot)
	_seg(pivot, r * 1.15, r * 0.9, 0.42, Vector3.ZERO, pants)
	_seg(pivot, r * 0.9, r * 0.78, 0.4, Vector3(0, -0.42, 0), pants)
	# rounded shoe
	var foot := _ball(pivot, r * 1.05, Vector3(0, -0.86, -r * 0.7), shoe, Vector3(1.0, 0.62, 1.7))
	foot.rotation.x = 0.05
	return pivot

func _arm(at: Vector3, r: float, sleeve: String, skin: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	torso.add_child(pivot)
	_seg(pivot, r * 1.15, r * 0.95, 0.34, Vector3.ZERO, sleeve)
	_seg(pivot, r * 0.9, r * 0.8, 0.3, Vector3(0, -0.34, 0), sleeve if outfit == "white_suit" else skin)
	# paw: palm + thumb
	_ball(pivot, r * 1.2, Vector3(0, -0.7, -0.01), skin, Vector3(0.95, 1.1, 0.8))
	_ball(pivot, r * 0.45, Vector3(0.0, -0.68, -r * 1.0), skin)
	return pivot

static var _toon_cache: Dictionary = {}
static var _sphere_cache: Dictionary = {}

static func _sphere_mesh(r: float) -> SphereMesh:
	var key := snappedf(r, 0.001)
	if _sphere_cache.has(key):
		return _sphere_cache[key]
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	_sphere_cache[key] = sm
	return sm

## Cartoon material: toon diffuse bands, soft rim light and an ink outline
## (inverted hull) on medium/high quality.
static func toon(col: String) -> StandardMaterial3D:
	if _toon_cache.has(col):
		return _toon_cache[col]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = 0.55
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	if Settings.quality_tier() != "low":
		var o := StandardMaterial3D.new()
		o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o.albedo_color = Color(col).darkened(0.75)
		o.cull_mode = BaseMaterial3D.CULL_FRONT
		o.grow = true
		o.grow_amount = 0.008
		m.next_pass = o
	_toon_cache[col] = m
	return m

# ------------------------------------------------------------ heads

func _eyes(hr: float, spread: float, y: float, iris: String, brow_col: String, brow_tilt: float) -> void:
	for sx: float in [-1.0, 1.0]:
		var e := Node3D.new()
		e.position = Vector3(sx * hr * spread, y, -hr * 0.84)
		head.add_child(e)
		_ball(e, hr * 0.2, Vector3.ZERO, "#f7f4ec", Vector3(0.9, 1.05, 0.6))
		_ball(e, hr * 0.12, Vector3(0, -0.004, -hr * 0.09), iris, Vector3(1, 1, 0.5))
		_ball(e, hr * 0.065, Vector3(0, -0.004, -hr * 0.13), "#0d0d0d", Vector3(1, 1, 0.5))
		var hl := MeshKit.sphere(e, hr * 0.03, Vector3(sx * -0.01 + 0.012, 0.014, -hr * 0.16), "#ffffff")
		hl.material_override = MeshKit.mat("#ffffff", true)
		# brow: calm, slightly lowered toward the nose
		var brow := MeshKit.box(e, Vector3(hr * 0.42, hr * 0.07, hr * 0.08), Vector3(0, hr * 0.27, -hr * 0.04), brow_col)
		brow.material_override = toon(brow_col)
		brow.rotation.z = sx * brow_tilt

func _muzzle(hr: float, fur: String, nose_col: String, length: float, mouth_col: String) -> void:
	# two cheek pads, a chin and a nose: reads as an animal face from far away
	for sx: float in [-1.0, 1.0]:
		_ball(head, hr * 0.36, Vector3(sx * hr * 0.25, -hr * 0.12, -hr * (0.72 + length * 0.4)), fur, Vector3(1, 0.85, 1.0 + length))
	_ball(head, hr * 0.26, Vector3(0, -hr * 0.38, -hr * (0.62 + length * 0.3)), fur, Vector3(1.1, 0.7, 1.0))
	var nose := _ball(head, hr * 0.16, Vector3(0, hr * 0.02, -hr * (1.02 + length * 0.75)), nose_col, Vector3(1.35, 0.85, 0.9))
	nose.rotation.x = -0.2
	var mouth := MeshKit.box(head, Vector3(hr * 0.34, hr * 0.03, hr * 0.05), Vector3(0, -hr * 0.27, -hr * (0.98 + length * 0.6)), mouth_col)
	mouth.material_override = toon(mouth_col)

func _round_ears(hr: float, col: String, inner: String, y: float, spread: float, size: float) -> void:
	for sx: float in [-1.0, 1.0]:
		_ball(head, hr * size, Vector3(sx * hr * spread, y, 0.02), col, Vector3(1, 1, 0.55))
		_ball(head, hr * size * 0.6, Vector3(sx * hr * spread, y, -hr * size * 0.25), inner, Vector3(1, 1, 0.4))

func _species_head(c: Dictionary, col: String) -> void:
	var light := Color(col).lightened(0.35).to_html(false)
	var dark := Color(col).darkened(0.45).to_html(false)
	var hr := 0.27
	match species:
		"rhino", "elephant", "buffalo":
			hr = 0.31
	var iris := str(c.get("eyes", "#b8862b" if species in ["lion", "lioness", "tiger", "panther"] else "#5a3a1e"))
	if species != "masked":
		_ball(head, hr, Vector3(0, 0.12, 0), col, Vector3(1.0, 0.98, 0.95))
	match species:
		"lion":
			var mane := str(c.get("mane", Color(col).darkened(0.15).to_html(false)))
			var mane_shade := Color(mane).lerp(Color("#cdbb9a"), 0.35).to_html(false)
			# mane: ring of tufts around the face, fuller at the top and back
			for k in 14:
				var a := TAU * k / 14.0
				var tuft := _ball(head, hr * 0.42, Vector3(cos(a) * hr * 0.95, 0.12 + sin(a) * hr * 0.98, 0.06), mane if k % 2 == 0 else mane_shade, Vector3(1, 1, 0.9))
				tuft.rotation.z = a
			_ball(head, hr * 1.05, Vector3(0, 0.14, 0.16), mane, Vector3(1.05, 1.05, 0.85))
			if str(c.get("mane_style", "")) == "long":
				# long flowing mane: a second, bigger ring of locks that falls over the
				# shoulders and onto the chest, plus a full back so the head reads big
				for k in 12:
					var a := PI + PI * (k + 0.5) / 12.0   # lower half: sides, chin, sides
					var lx := cos(a) * hr * 1.25
					var ly := 0.02 + sin(a) * hr * 1.15
					var lock := _ball(head, hr * 0.46, Vector3(lx, ly, 0.02 + abs(cos(a)) * 0.06), mane if k % 2 == 0 else mane_shade, Vector3(0.85, 1.35, 0.85))
					lock.rotation.z = a + PI * 0.5
				for k in 9:
					var a := PI * 0.15 + PI * 0.7 * k / 8.0   # upper half: crown and temples
					_ball(head, hr * 0.44, Vector3(cos(a) * hr * 1.18, 0.12 + sin(a) * hr * 1.12, 0.1), mane_shade if k % 2 == 0 else mane, Vector3(1, 1, 0.85))
				# back of the mane drapes down behind the neck
				_ball(head, hr * 1.1, Vector3(0, -0.06, 0.22), mane_shade, Vector3(1.15, 1.35, 0.8))
				# chest ruff under the chin (sits above the chains)
				_ball(head, hr * 0.5, Vector3(0, -hr * 0.78, -hr * 0.45), mane, Vector3(1.3, 0.9, 0.7))
			_head_face(hr, col, light, "#3b2622", 0.25, iris, dark)
			if c.get("mouth_open", false):
				# confident half-open snarl: dark mouth with two small fangs
				var z := -hr * (0.98 + 0.25 * 0.6) - 0.012
				_ball(head, hr * 0.16, Vector3(0, -hr * 0.3, z), "#2a1414", Vector3(1.4, 0.55, 0.4))
				for sx: float in [-1.0, 1.0]:
					_ball(head, hr * 0.045, Vector3(sx * hr * 0.11, -hr * 0.25, z - 0.01), "#fbf8f0", Vector3(0.8, 1.4, 0.6))
			_round_ears(hr, col, "#d9a38c", 0.12 + hr * 0.92, 0.62, 0.26)
			tail = _tail(col, 0.6, mane)
		"lioness", "panther", "tiger":
			_head_face(hr, col, light if species != "panther" else Color(col).lightened(0.12).to_html(false), "#2a1a1a", 0.25, iris, dark)
			_round_ears(hr, col, dark if species == "panther" else "#d9a38c", 0.12 + hr * 0.85, 0.66, 0.24)
			if species == "tiger":
				for k in 3:
					var st := MeshKit.box(head, Vector3(0.035, 0.02, 0.18), Vector3(-0.09 + k * 0.09, 0.12 + hr * 0.97, 0.0), "#1a1a1a")
					st.material_override = toon("#1a1a1a")
			tail = _tail(col, 0.75, dark)
		"rhino":
			_ball(head, hr * 0.72, Vector3(0, -0.02, -hr * 0.85), col, Vector3(1, 0.82, 1.25))
			var horn := MeshKit.cyl(head, 0.075, 0.3, Vector3(0, 0.16, -hr * 1.5), "#e2d8c4", 0.0, 12)
			horn.rotation.x = -0.45
			horn.material_override = toon("#e2d8c4")
			_eyes(hr, 0.5, 0.2, iris, dark, 0.2)
			_round_ears(hr, col, dark, 0.12 + hr * 0.9, 0.6, 0.2)
		"elephant":
			for sx: float in [-1.0, 1.0]:
				var ear := _ball(head, hr * 0.75, Vector3(sx * (hr + 0.1), 0.1, 0.06), col, Vector3(0.25, 1.1, 0.95))
				ear.rotation.y = sx * 0.35
			for k in 4:
				_ball(head, 0.075 - k * 0.008, Vector3(0, -0.05 - k * 0.11, -hr * 1.0 - k * 0.03), col)
			for sx: float in [-1.0, 1.0]:
				var tusk := MeshKit.cyl(head, 0.026, 0.18, Vector3(sx * 0.11, -0.08, -hr * 0.92), "#f2ecdc", 0.01, 8)
				tusk.rotation.x = -1.0
				tusk.material_override = toon("#f2ecdc")
			_eyes(hr, 0.48, 0.2, iris, dark, 0.15)
		"monkey":
			_ball(head, hr * 0.66, Vector3(0, 0.08, -hr * 0.52), "#e0bf96", Vector3(1.1, 1.0, 0.62))
			_eyes(hr, 0.36, 0.2, iris, dark, 0.1)
			_ball(head, hr * 0.32, Vector3(0, -0.04, -hr * 0.95), "#e0bf96", Vector3(1.2, 0.8, 0.9))
			var mouth := MeshKit.box(head, Vector3(hr * 0.3, hr * 0.03, hr * 0.05), Vector3(0, -0.06, -hr * 1.18), "#5a2a22")
			mouth.material_override = toon("#5a2a22")
			_round_ears(hr, col, "#e0bf96", 0.14, 1.02, 0.25)
			tail = _tail(col, 0.85, col)
		"dog", "fox":
			_eyes(hr, 0.42, 0.2, iris, dark, 0.25)
			_ball(head, hr * 0.44, Vector3(0, 0.02, -hr * 1.05), light, Vector3(0.95, 0.75, 1.45))
			var nose := _ball(head, hr * 0.15, Vector3(0, 0.07, -hr * 1.65), "#161616", Vector3(1.3, 0.9, 1.0))
			nose.rotation.x = -0.2
			var mouth := MeshKit.box(head, Vector3(hr * 0.3, hr * 0.03, hr * 0.05), Vector3(0, -0.06, -hr * 1.5), "#3a1a16")
			mouth.material_override = toon("#3a1a16")
			for sx: float in [-1.0, 1.0]:
				if species == "fox":
					var e := MeshKit.cyl(head, 0.09, 0.24, Vector3(sx * hr * 0.6, 0.12 + hr * 0.98, 0.02), col, 0.0, 10)
					e.rotation.z = -sx * 0.25
					e.material_override = toon(col)
				else:
					var ear2 := _ball(head, hr * 0.32, Vector3(sx * (hr * 0.92), 0.04, 0.02), dark, Vector3(0.45, 1.25, 0.8))
					ear2.rotation.z = sx * 0.35
			tail = _tail(col, 0.55, light if species == "fox" else col)
		"deer", "goat":
			_eyes(hr, 0.48, 0.2, iris, dark, 0.12)
			_ball(head, hr * 0.46, Vector3(0, 0.0, -hr * 0.95), light, Vector3(0.9, 0.82, 1.3))
			_ball(head, hr * 0.12, Vector3(0, 0.04, -hr * 1.5), "#2a1e1a", Vector3(1.3, 0.8, 1))
			for sx: float in [-1.0, 1.0]:
				var e2 := _ball(head, hr * 0.3, Vector3(sx * (hr + 0.08), 0.2, 0.02), col, Vector3(1.5, 0.5, 0.8))
				e2.rotation.y = sx * 0.6
				if species == "goat":
					var hn := MeshKit.cyl(head, 0.032, 0.22, Vector3(sx * 0.1, 0.12 + hr * 0.95, 0.05), "#ddd3bf", 0.012, 8)
					hn.rotation.x = 0.5
					hn.material_override = toon("#ddd3bf")
			if species == "goat":
				_ball(head, hr * 0.16, Vector3(0, -0.16, -hr * 1.05), "#efe7d6", Vector3(0.8, 1.6, 0.8))
		"bear":
			_head_face(hr, col, light, "#1a1a1a", 0.15, iris, dark)
			_round_ears(hr, col, light, 0.12 + hr * 0.9, 0.72, 0.28)
		"buffalo":
			_eyes(hr, 0.5, 0.2, iris, dark, 0.3)
			_ball(head, hr * 0.62, Vector3(0, -0.03, -hr * 0.88), dark, Vector3(1.15, 0.82, 1.0))
			for sx: float in [-1.0, 1.0]:
				_ball(head, 0.035, Vector3(sx * 0.07, -0.02, -hr * 1.45), "#0d0d0d")
				var hb := MeshKit.cyl(head, 0.065, 0.48, Vector3(sx * (hr + 0.14), hr * 0.85, 0.0), "#ddd3bf", 0.015, 10)
				hb.rotation.z = sx * 1.1
				hb.material_override = toon("#ddd3bf")
		"masked":
			# hooded figure: deep hood, pale expressionless mask, no species shown
			_ball(head, hr * 1.25, Vector3(0, 0.14, 0.05), "#141416", Vector3(1, 1.15, 1.0))
			var mask := _ball(head, hr * 0.85, Vector3(0, 0.1, -hr * 0.78), "#ece8de", Vector3(0.88, 1.12, 0.55))
			mask.material_override = MeshKit.mat("#ece8de", false, 0.3)
			for sx: float in [-1.0, 1.0]:
				var slit := MeshKit.box(head, Vector3(0.11, 0.022, 0.03), Vector3(sx * hr * 0.3, 0.17, -hr * 1.25), "#0a0a0a")
				slit.rotation.z = sx * -0.12
		_:
			_eyes(hr, 0.45, 0.2, iris, dark, 0.2)

## Cat-family / bear face: eyes, muzzle, nose and mouth.
func _head_face(hr: float, fur: String, muzzle: String, nose: String, length: float, iris: String, brow: String) -> void:
	_eyes(hr, 0.4, 0.2, iris, brow, 0.22)
	_muzzle(hr, muzzle, nose, length, "#3a1e1a")

func _tail(col: String, length: float, tip: String) -> Node3D:
	var t := Node3D.new()
	t.position = Vector3(0, -0.02, 0.2)
	hips.add_child(t)
	_seg(t, 0.035, 0.028, length, Vector3.ZERO, col)
	_ball(t, 0.075, Vector3(0, -length, 0), tip)
	t.rotation.x = -0.9   # hang back and down, away from the face side (-Z)
	return t

func _add_glasses() -> void:
	if glasses:
		glasses.queue_free()
	glasses = Node3D.new()
	head.add_child(glasses)
	var hr := 0.27
	# frame colour comes from cast data ("glasses_frame"), default black
	var frame := "#0b0b0b"
	var cd: Dictionary = Registry.character(cast_id) if cast_id != "" else {}
	if cd.has("glasses_frame"):
		frame = str(cd["glasses_frame"])
	for sx: float in [-1.0, 1.0]:
		# rim first (slightly bigger), then the dark lens in front of it
		var rim := _ball(glasses, hr * 0.27, Vector3(sx * hr * 0.4, 0.2, -hr * 0.96), frame, Vector3(1.15, 0.95, 0.3))
		rim.material_override = MeshKit.mat(frame, false, 0.2)
		var lens := _ball(glasses, hr * 0.24, Vector3(sx * hr * 0.4, 0.2, -hr * 0.99), "#141010", Vector3(1.15, 0.95, 0.35))
		lens.material_override = MeshKit.mat("#141010", false, 0.1)
		# arm towards the ear
		var arm := MeshKit.box(glasses, Vector3(0.012, 0.012, hr * 0.8), Vector3(sx * hr * 0.72, 0.22, -hr * 0.55), frame)
		arm.material_override = MeshKit.mat(frame, false, 0.2)
	var bridge := MeshKit.box(glasses, Vector3(hr * 0.9, 0.016, 0.02), Vector3(0, 0.25, -hr * 1.0), frame)
	bridge.material_override = MeshKit.mat(frame, false, 0.2)
	_bake(glasses, [], "glasses")

# ------------------------------------------------------------ baking (performance)
# A character is built from ~80 small shapes. Drawing them one by one would be
# ~80 draw calls per character, too many for low-end phones. After building,
# each body part (the nodes animate() moves) is merged into ONE mesh with
# per-vertex colours and a shared toon material: ~9 draw calls per character.
# Merged meshes are cached per cast member + outfit, so spawning is cheap.

static var _bake_cache: Dictionary = {}
static var _vc_mat: StandardMaterial3D

static func vc_toon() -> StandardMaterial3D:
	if _vc_mat:
		return _vc_mat
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = 0.55
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	if Settings.quality_tier() != "low":
		var o := StandardMaterial3D.new()
		o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o.vertex_color_use_as_albedo = true
		o.albedo_color = Color(0.22, 0.2, 0.2)
		o.cull_mode = BaseMaterial3D.CULL_FRONT
		o.grow = true
		o.grow_amount = 0.008
		m.next_pass = o
	_vc_mat = m
	return m

func _bake_all() -> void:
	var pivots := [hips, torso, head, arm_l, arm_r, leg_l, leg_r]
	if tail:
		pivots.append(tail)
	var names := ["hips", "torso", "head", "arm_l", "arm_r", "leg_l", "leg_r", "tail"]
	for i in pivots.size():
		var others: Array = pivots.filter(func(p): return p != pivots[i])
		if glasses:
			others.append(glasses)
		_bake(pivots[i], others, names[i])

func _bake(pivot: Node3D, exclude: Array, part: String) -> void:
	var key := "%s|%s|%s" % [cast_id, outfit, part]
	var parts: Array = []
	_collect(pivot, pivot, exclude, Transform3D.IDENTITY, parts)
	if parts.is_empty():
		return
	var mesh: ArrayMesh = _bake_cache.get(key)
	if mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for e in parts:
			var mi: MeshInstance3D = e[0]
			var xf: Transform3D = e[1]
			var col := Color.WHITE
			if mi.material_override is BaseMaterial3D:
				col = (mi.material_override as BaseMaterial3D).albedo_color
			var arr: Array = mi.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var nb := xf.basis.inverse().transposed()
			var order: PackedInt32Array = idx
			if order.is_empty():
				order.resize(verts.size())
				for k in verts.size():
					order[k] = k
			for k in order:
				st.set_color(col)
				st.set_normal((nb * norms[k]).normalized())
				st.add_vertex(xf * verts[k])
		st.index()
		mesh = st.commit()
		_bake_cache[key] = mesh
	for e in parts:
		var mi2: MeshInstance3D = e[0]
		mi2.get_parent().remove_child(mi2)
		mi2.free()
	var out := MeshInstance3D.new()
	out.name = "Baked_" + part
	out.mesh = mesh
	out.material_override = vc_toon()
	pivot.add_child(out)

func _collect(n: Node, pivot: Node3D, exclude: Array, xf: Transform3D, out: Array) -> void:
	for ch in n.get_children():
		if ch in exclude:
			continue
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is PrimitiveMesh:
			out.append([ch, xf * (ch as Node3D).transform])
		elif ch is Node3D and not (ch is MeshInstance3D):
			_collect(ch, pivot, exclude, xf * (ch as Node3D).transform, out)

func set_glasses(on: bool) -> void:
	if on and glasses == null:
		_add_glasses()
	elif not on and glasses != null:
		glasses.queue_free()
		glasses = null

func punch(heavy: bool) -> void:
	punch_t = 0.32 if heavy else 0.22
	punch_heavy = heavy

func animate(speed: float, delta: float) -> void:
	## speed in m/s; drives the walk/run cycle.
	if hips == null:
		return
	match pose:
		"sit", "ride":
			leg_l.rotation.x = -1.45
			leg_r.rotation.x = -1.45
			arm_l.rotation.x = -0.9
			arm_r.rotation.x = -0.9
			hips.position.y = 0.55 if pose == "sit" else 0.75
			hips.rotation.x = 0.0
			return
		"knocked":
			hips.rotation.x = lerpf(hips.rotation.x, -1.5, delta * 8.0)
			hips.position.y = lerpf(hips.position.y, 0.3, delta * 8.0)
			return
	hips.rotation.x = lerpf(hips.rotation.x, 0.0, delta * 8.0)
	hips.position.y = 0.95
	var amp := clampf(speed / 6.0, 0.0, 1.0)
	phase += delta * (4.0 + speed * 1.6)
	var s := sin(phase)
	leg_l.rotation.x = s * 0.9 * amp
	leg_r.rotation.x = -s * 0.9 * amp
	arm_l.rotation.x = -s * 0.7 * amp
	arm_r.rotation.x = s * 0.7 * amp
	hips.position.y = 0.95 + absf(cos(phase)) * 0.06 * amp
	torso.rotation.x = -0.12 * amp
	arm_l.rotation.z = 0.0
	arm_r.rotation.z = 0.0
	if tail:
		tail.rotation.z = sin(phase * 0.5) * 0.3
	if pose == "talk":
		talk_t += delta
		arm_r.rotation.x = -0.6 + sin(talk_t * 5.0) * 0.25
		arm_r.rotation.z = 0.25
		head.rotation.y = sin(talk_t * 1.3) * 0.15
	elif pose == "cheer":
		talk_t += delta
		arm_l.rotation.x = -2.8 + sin(talk_t * 8.0) * 0.2
		arm_r.rotation.x = -2.8 - sin(talk_t * 8.0) * 0.2
	elif pose == "chashma":
		arm_r.rotation.x = -2.3
		arm_r.rotation.z = 0.5
	elif pose == "fight":
		arm_l.rotation.x = -1.3
		arm_r.rotation.x = -1.1
	if punch_t > 0.0:
		punch_t -= delta
		var total := 0.32 if punch_heavy else 0.22
		var k := 1.0 - absf((punch_t / total) * 2.0 - 1.0)
		var arm := arm_r if (int(phase * 10.0) % 2 == 0 or punch_heavy) else arm_l
		arm.rotation.x = -1.6 * k - (0.6 if punch_heavy else 0.0) * k
		torso.rotation.y = 0.35 * k * (1.0 if arm == arm_r else -1.0)
	else:
		torso.rotation.y = 0.0
