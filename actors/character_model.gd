class_name CharacterModel
extends Node3D
## Procedural low-poly animal character built from cast data (species, colours,
## height, build). Placeholder art that stays swappable: a future artist model
## only needs the same public functions (animate, punch, set_pose).

## Called on every heel strike: footstep_hook.call(model, run_amount). Audio sets it.
static var footstep_hook: Callable
var _step_i := 0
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
var knee_l: Node3D
var knee_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
## Live face parts (not baked, so they can move): brows, eyelids, mouth.
var face: Node3D
var brows: Array[Node3D] = []
var lids: Array[Node3D] = []
var mouth: Node3D
var emotion := "neutral"   # neutral / happy / angry / sad / surprised / smug
var _fur := "#999999"
var _brow_base: Array[Vector3] = []
var _blink_t := 2.0
var _blink_left := 0.0
var _hit_t := 0.0
var _hit_dir := 1.0
var _breath := 0.0
var _mouth_amt := 0.0
## Sculpted, skinned model (art/<id>/<id>.glb) driven by the procedural rig above.
var _skel: Skeleton3D
var _model_glasses: Node3D
var _bone_order: Array[int] = []
var _bone_piv: Dictionary = {}
var _piv_rest_inv: Dictionary = {}
var _rest_global: Dictionary = {}
var _S := Basis.IDENTITY
var _hips_rest := Vector3.ZERO
var _jaw := -1
const BONE_MAP := ["hips", "torso", "head", "arm_l", "elbow_l", "arm_r", "elbow_r", "leg_l", "knee_l", "leg_r", "knee_r"]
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
	brows.clear()
	lids.clear()
	_brow_base.clear()
	mouth = null
	face = null
	glasses = null
	tail = null
	_skel = null
	_model_glasses = null
	_build(c)
	var model_path := str(c.get("model", ""))
	# outfit-specific sculpt: the rich prologue suit vs the Chapter 1 street clothes
	if outfit != "white_suit" and c.has("model_street") and ResourceLoader.exists(str(c["model_street"])):
		model_path = str(c["model_street"])
	if model_path != "" and ResourceLoader.exists(model_path):
		_use_model(model_path, c)
	else:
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
	knee_l = leg_l.get_node("Knee")
	knee_r = leg_r.get_node("Knee")
	elbow_l = arm_l.get_node("Elbow")
	elbow_r = arm_r.get_node("Elbow")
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
		_ball(elbow_l, 0.06 * w, Vector3(0, -0.26, 0), "#e0b84a", Vector3(1.1, 0.45, 1.1))
	if c.get("ring", false):
		var ring := MeshKit.sphere(elbow_r, 0.035, Vector3(0.04, -0.36, -0.05), "#e0b84a")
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
	# thigh hangs from the hip pivot; shin + shoe hang from the knee pivot
	_seg(pivot, r * 1.15, r * 0.92, 0.42, Vector3.ZERO, pants)
	var knee := Node3D.new()
	knee.name = "Knee"
	knee.position = Vector3(0, -0.42, 0)
	pivot.add_child(knee)
	_ball(knee, r * 0.93, Vector3.ZERO, pants)            # smooth knee joint
	_seg(knee, r * 0.9, r * 0.78, 0.4, Vector3.ZERO, pants)
	var foot := _ball(knee, r * 1.05, Vector3(0, -0.44, -r * 0.7), shoe, Vector3(1.0, 0.62, 1.7))
	foot.rotation.x = 0.05
	return pivot

func _arm(at: Vector3, r: float, sleeve: String, skin: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	torso.add_child(pivot)
	# upper arm hangs from the shoulder; forearm + paw hang from the elbow
	_seg(pivot, r * 1.15, r * 0.95, 0.34, Vector3.ZERO, sleeve)
	var elbow := Node3D.new()
	elbow.name = "Elbow"
	elbow.position = Vector3(0, -0.34, 0)
	pivot.add_child(elbow)
	var fore := sleeve if outfit == "white_suit" else skin
	_ball(elbow, r * 0.95, Vector3.ZERO, fore)             # smooth elbow joint
	_seg(elbow, r * 0.9, r * 0.8, 0.3, Vector3.ZERO, fore)
	_ball(elbow, r * 1.2, Vector3(0, -0.36, -0.01), skin, Vector3(0.95, 1.1, 0.8))
	_ball(elbow, r * 0.45, Vector3(0.0, -0.34, -r * 1.0), skin)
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
		# brow: calm, slightly lowered toward the nose (live, for expressions)
		var bp := e.position + Vector3(0, hr * 0.27, -hr * 0.04)
		var brow := MeshKit.box(face, Vector3(hr * 0.42, hr * 0.07, hr * 0.08), bp, brow_col)
		brow.material_override = toon(brow_col)
		brow.rotation.z = -sx * brow_tilt
		brow.set_meta("side", sx)
		brow.set_meta("tilt", brow_tilt)
		brows.append(brow)
		_brow_base.append(bp)
		# eyelid in fur colour: hidden when the eye is open
		var lid := _ball(face, hr * 0.215, e.position + Vector3(0, 0, -hr * 0.03), _fur, Vector3(0.95, 1.1, 0.72))
		lid.visible = false
		lid.set_meta("base", lid.position)
		lids.append(lid)

func _muzzle(hr: float, fur: String, nose_col: String, length: float, mouth_col: String) -> void:
	# two cheek pads, a chin and a nose: reads as an animal face from far away
	for sx: float in [-1.0, 1.0]:
		_ball(head, hr * 0.36, Vector3(sx * hr * 0.25, -hr * 0.12, -hr * (0.72 + length * 0.4)), fur, Vector3(1, 0.85, 1.0 + length))
	_ball(head, hr * 0.26, Vector3(0, -hr * 0.38, -hr * (0.62 + length * 0.3)), fur, Vector3(1.1, 0.7, 1.0))
	var nose := _ball(head, hr * 0.16, Vector3(0, hr * 0.02, -hr * (1.02 + length * 0.75)), nose_col, Vector3(1.35, 0.85, 0.9))
	nose.rotation.x = -0.2
	var line := MeshKit.box(head, Vector3(hr * 0.34, hr * 0.03, hr * 0.05), Vector3(0, -hr * 0.27, -hr * (0.98 + length * 0.6)), mouth_col)
	line.material_override = toon(mouth_col)
	_add_mouth(Vector3(0, -hr * 0.3, -hr * (0.98 + length * 0.6) - 0.006), hr)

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
	_fur = col
	face = Node3D.new()
	face.name = "Face"
	head.add_child(face)
	if species != "masked":
		_ball(head, hr, Vector3(0, 0.12, 0), col, Vector3(1.0, 0.98, 0.95))
	match species:
		"lion":
			var mane := str(c.get("mane", Color(col).darkened(0.15).to_html(false)))
			var mane_shade := (Color(mane).lerp(Color("#cdbb9a"), 0.35) if Color(mane).get_luminance() > 0.6 else Color(mane).darkened(0.18)).to_html(false)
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
	if mouth == null and species != "masked":
		_add_mouth(Vector3(0, 0.12 - hr * 0.42, -hr * 0.9), hr)
	# far away nobody sees faces: skip drawing the live parts there
	for n in face.get_children():
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).visibility_range_end = 18.0

## Open-mouth shape used for talking and emotions (hidden when closed).
func _add_mouth(pos: Vector3, hr: float) -> void:
	mouth = _ball(face, hr * 0.13, pos, "#2a1212", Vector3(1.5, 0.15, 0.45))
	mouth.visible = false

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
	t.rotation.x = -0.4   # hang down and slightly back, away from the face side (-Z)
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
	var pivots := [hips, torso, head, arm_l, arm_r, leg_l, leg_r, knee_l, knee_r, elbow_l, elbow_r]
	var names := ["hips", "torso", "head", "arm_l", "arm_r", "leg_l", "leg_r", "knee_l", "knee_r", "elbow_l", "elbow_r", "tail"]
	if tail:
		pivots.append(tail)
	for i in pivots.size():
		var others: Array = pivots.filter(func(p): return p != pivots[i])
		if glasses:
			others.append(glasses)
		if face:
			others.append(face)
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
	if _skel:
		if _model_glasses:
			_model_glasses.visible = on
		return
	if on and glasses == null:
		_add_glasses()
	elif not on and glasses != null:
		glasses.queue_free()
		glasses = null

## Prop in the right paw: "phone" (lit screen, for calls and video calls) or "" to
## put it away. Parented to the rig's forearm, so it follows both the procedural
## body and sculpted models whose bones the rig drives.
var held: Node3D
var held_id := ""
var on_phone := false

func hold(prop: String, caller_color: String = "") -> void:
	if held:
		held.queue_free()
		held = null
	held_id = prop
	if prop == "" or elbow_r == null:
		return
	held = Node3D.new()
	held.name = "Held_" + prop
	elbow_r.add_child(held)
	held.position = Vector3(0.0, -0.4, -0.07)
	if prop == "phone":
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.075, 0.155, 0.009)
		body.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#15161a")
		mat.metallic = 0.6
		mat.roughness = 0.3
		body.material_override = mat
		held.add_child(body)
		var scr := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.066, 0.142)
		scr.mesh = qm
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.55, 0.75, 1.0)
		sm.emission_enabled = true
		sm.emission = Color(0.55, 0.75, 1.0)
		sm.emission_energy_multiplier = 1.6
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		scr.material_override = sm
		scr.name = "Screen"
		# the screen faces the holder (+Z of the forearm frame points back at the face)
		scr.position = Vector3(0, 0, 0.0052)
		held.add_child(scr)
		if caller_color != "":
			# video call: the caller's face fills the screen (round face, two dark stripes, eyes)
			var face_m := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.026
			fm.height = 0.052
			face_m.mesh = fm
			face_m.scale = Vector3(1, 1, 0.12)
			face_m.material_override = MeshKit.mat(caller_color, true, 0.6)
			face_m.position = Vector3(0, 0.012, 0.007)
			held.add_child(face_m)
			for sx: float in [-1.0, 1.0]:
				var eye := MeshKit.box(held, Vector3(0.008, 0.005, 0.002), Vector3(sx * 0.01, 0.018, 0.0105), "#101010")
				eye.material_override = MeshKit.mat("#101010", true, 0.6)
				var stripe := MeshKit.box(held, Vector3(0.004, 0.016, 0.002), Vector3(sx * 0.019, 0.012, 0.0105), "#2a1608")
				stripe.material_override = MeshKit.mat("#2a1608", true, 0.6)
		var glow := OmniLight3D.new()
		glow.light_color = Color(0.6, 0.78, 1.0)
		glow.light_energy = 0.5
		glow.omni_range = 0.6
		glow.position = Vector3(0, 0, 0.12)
		held.add_child(glow)
	if prop == "umbrella":
		# street umbrella: shaft from the paw up, a ribbed canopy over the head.
		# Kept upright in animate() whatever the forearm does.
		var col: String = ["#1a1a1e", "#20304a", "#5a1820", "#2a4a2a", "#7a2a6a", "#c8a020", "#e8e8e8"][absi(hash(get_instance_id())) % 7]
		MeshKit.cyl(held, 0.012, 1.0, Vector3(0, 0.5, 0), "#2a2a2a", -1.0, 6)
		var hook := MeshKit.cyl(held, 0.014, 0.08, Vector3(0, -0.03, 0), "#4a2a18", -1.0, 6)
		hook.rotation.z = 0.5
		var canopy := MeshKit.cyl(held, 0.56, 0.24, Vector3(0, 0.98, 0), col, 0.02, 10)
		(canopy.material_override as StandardMaterial3D).roughness = 0.45
		(canopy.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		MeshKit.cyl(held, 0.012, 0.06, Vector3(0, 1.12, 0), "#2a2a2a", -1.0, 6)
		return
	if prop == "ring":
		# heavy gold signet ring with an engraved 'S' on the knuckle side (faces away
		# from the wearer, so a front insert reads it). Band axis runs along the finger.
		var band := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.02
		tm.outer_radius = 0.03
		band.mesh = tm
		band.rotation.z = PI * 0.5   # finger runs across the fist
		band.material_override = MeshKit.mat("#e3b544", true, 0.25)
		held.add_child(band)
		var seal := MeshKit.box(held, Vector3(0.04, 0.034, 0.014), Vector3(0, 0.0, 0.034), "#e8c050")
		seal.material_override = MeshKit.mat("#f0c858", true, 0.2)
		var s_lbl := Label3D.new()
		s_lbl.text = "S"
		s_lbl.font_size = 40
		s_lbl.pixel_size = 0.0009
		s_lbl.modulate = Color(0.3, 0.16, 0.02)
		s_lbl.outline_size = 0
		s_lbl.position = Vector3(0, 0, 0.0415)
		held.add_child(s_lbl)
		held.position = Vector3(0.0, -0.47, 0.04)
		held.rotation = Vector3.ZERO
		return
	if prop == "photo" or prop == "photo_out":
		# photo_out: the same print turned round, picture to the world (showing it / the
		# insert from the front); "photo": picture to the holder, red ink outward
		var pc: Node3D = held
		if prop == "photo_out":
			pc = Node3D.new()
			pc.rotation.y = PI
			held.add_child(pc)
		# old print, white border, faded sepia picture facing the holder
		var card := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(0.1, 0.14, 0.002)
		card.mesh = cb
		card.material_override = MeshKit.mat("#efe6d2")
		pc.add_child(card)
		var pic := MeshInstance3D.new()
		var pq := QuadMesh.new()
		pq.size = Vector2(0.084, 0.1)
		pic.mesh = pq
		pic.material_override = MeshKit.mat("#8a6a44")
		pic.position = Vector3(0, 0.012, 0.0015)
		pc.add_child(pic)
		# a black-and-yellow taxi and a man beside it, plate 47 (sepia-faded)
		MeshKit.box(pc, Vector3(0.05, 0.014, 0.001), Vector3(-0.008, -0.012, 0.0022), "#c9a23a")
		MeshKit.box(pc, Vector3(0.05, 0.012, 0.001), Vector3(-0.008, 0.002, 0.0022), "#2a2218")
		MeshKit.box(pc, Vector3(0.008, 0.034, 0.001), Vector3(0.028, 0.0, 0.0022), "#3a2a1c")
		MeshKit.sphere(pc, 0.007, Vector3(0.028, 0.024, 0.0022), "#5a4030")
		var plate := Label3D.new()
		plate.text = "47"
		plate.font_size = 24
		plate.pixel_size = 0.0004
		plate.modulate = Color(0.1, 0.08, 0.05)
		plate.outline_size = 0
		plate.double_sided = false
		plate.position = Vector3(-0.008, -0.022, 0.0026)
		pc.add_child(plate)
		# the back: red ink
		var ink := Label3D.new()
		ink.text = "Hisaab baaki hai.\n— S"
		ink.font_size = 22
		ink.pixel_size = 0.00035
		ink.modulate = Color(0.7, 0.05, 0.05)
		ink.outline_size = 0
		ink.double_sided = false
		ink.position = Vector3(0, 0, -0.0016)
		ink.rotation.y = PI
		pc.add_child(ink)
	# the phone stands up in the paw with its screen to the face
	held.rotation = Vector3(-PI * 0.5, 0, 0)
	if prop == "photo" or prop == "photo_out":
		# pinched at its bottom edge, so the print stands clear above the fingers
		held.position = Vector3(0.0, -0.42, -0.15)

func punch(heavy: bool) -> void:
	punch_t = 0.34 if heavy else 0.24
	if is_inside_tree():
		Audio.play_varied("whoosh", global_position, -10.0)
	punch_heavy = heavy
	_punch_left = false if heavy else not _punch_left

var _punch_left := false

## Jump straight into the current pose (props, seated extras, drivers): one
## animate() call only starts the blend, so the body would stay half-standing.
func settle() -> void:
	for i in 20:
		animate(0.0, 0.1)

## Height of the top of the head (ears and mane included) above this model's
## origin, in the parent's units, for the current (settled) pose.
func head_top() -> float:
	if head == null:
		return height
	var local_head := to_local(head.global_position)
	return (local_head.y + 0.36) * scale.y

func set_emotion(e: String) -> void:
	emotion = e
	_emotion_hold = 0.0

## Real people keep a feeling for a moment after they stop talking: the face
## eases back to neutral after `hold` seconds instead of snapping (v0.7 acting).
var _emotion_hold := 0.0
func fade_emotion(hold: float = 1.4) -> void:
	if emotion != "neutral":
		_emotion_hold = maxf(hold, 0.01)

## A blink on demand (on a cut, or when a line lands).
func blink() -> void:
	_blink_left = 0.13
	_blink_t = randf_range(2.0, 5.5)

## Acting: a short upper-body gesture layered over the current pose.
## point / shrug / cross_arms / fist / open_arms / head_down / nod / facepalm,
## and (v0.7 acting) hand_heart / wipe_tears / shake_head / wave / count /
## scratch_head / lean_in / beckon / palm_up / tilt
var gesture := ""
var _gest_t := 0.0
var _gest_len := 0.0
const GESTURES := ["point", "shrug", "cross_arms", "fist", "open_arms", "head_down", "nod", "facepalm",
	"hand_heart", "wipe_tears", "shake_head", "wave", "count", "scratch_head", "lean_in", "beckon", "palm_up", "tilt"]

func play_gesture(g: String, length: float = 2.2) -> void:
	if not g in GESTURES:
		return
	gesture = g
	_gest_t = 0.0
	_gest_len = maxf(length, 0.6)

## Turn the head toward a world point (cutscene listeners watch the speaker).
var look_on := false
var look_pos := Vector3.ZERO

func look_at_point(p: Vector3) -> void:
	look_on = true
	look_pos = p

func clear_look() -> void:
	look_on = false

## Flinch when hit (from_front: the blow came from in front of the character).
func hit_react(heavy: bool = false, from_front: bool = true) -> void:
	_hit_t = 0.32 if heavy else 0.22
	_hit_dir = 1.0 if from_front else -1.0

func _j(n: Node3D, x: float, z: float, k: float) -> void:
	n.rotation.x = lerpf(n.rotation.x, x, k)
	n.rotation.z = lerpf(n.rotation.z, z, k)

## Joint convention: +rotation.x swings a limb FORWARD (the face side is -Z).
## Knees bend with negative x (shin goes back), elbows with positive x.
func animate(speed: float, delta: float) -> void:
	## speed in m/s; drives the walk/run cycle.
	if hips == null:
		return
	if held_id == "umbrella" and held:
		var sc := held.global_basis.get_scale()
		held.global_basis = Basis.from_scale(sc).rotated(Vector3(1, 0, 0), -0.08 * minf(speed, 3.0) / 3.0).rotated(Vector3.UP, global_rotation.y)
	var k := clampf(delta * 14.0, 0.0, 1.0)
	_breath += delta
	_update_face(delta)
	var hip_l := 0.0
	var hip_r := 0.0
	var kn_l := -0.06
	var kn_r := -0.06
	var sh_l := 0.05
	var sh_r := 0.05
	var el_l := 0.18
	var el_r := 0.18
	var sh_lz := -0.07
	var sh_rz := 0.07
	var body_y := 0.95
	var lean := 0.0
	var twist := 0.0
	var roll := 0.0
	var head_x := 0.0
	var head_y := 0.0
	var hips_x := 0.0
	var moving := speed > 0.15 and not (pose in ["sit", "drive", "ride", "knocked"])
	if moving:
		var run := clampf((speed - 2.2) / 3.5, 0.0, 1.0)
		var amp := lerpf(0.42, 0.72, run) * clampf(speed / 1.3, 0.35, 1.0)
		var stride := 4.0 * 0.84 * sin(maxf(amp, 0.2))
		phase += delta * TAU * speed / stride
		# heel strike = the hip at its swing extreme (phase = pi/2 + n*pi)
		var si := int(floor((phase - PI * 0.5) / PI))
		if si != _step_i:
			_step_i = si
			if footstep_hook.is_valid():
				footstep_hook.call(self, run)
		var s := sin(phase)
		var c := cos(phase)
		hip_l = amp * s
		hip_r = -amp * s
		# knee flexes in mid-swing for foot clearance, nearly straight at heel strike
		var kk := lerpf(0.95, 1.7, run)
		kn_l = -(0.1 + kk * maxf(0.0, c))
		kn_r = -(0.1 + kk * maxf(0.0, -c))
		sh_l = -amp * 0.85 * s
		sh_r = amp * 0.85 * s
		el_l = lerpf(0.25, 1.45, run) + 0.25 * maxf(0.0, -s)
		el_r = lerpf(0.25, 1.45, run) + 0.25 * maxf(0.0, s)
		body_y = 0.95 - 0.84 * (1.0 - cos(amp * s)) + 0.03 * run * absf(c)
		lean = -lerpf(0.04, 0.24, run)
		twist = -0.14 * amp * s
		roll = 0.035 * s
		head_x = -lean * 0.6
	else:
		phase = 0.0
		# idle: breathing, a slow weight shift and a look around
		var b := sin(_breath * 1.7)
		body_y = 0.95 + 0.006 * b
		lean = 0.015 * b
		roll = 0.02 * sin(_breath * 0.45)
		hip_l = 0.03 * sin(_breath * 0.45)
		hip_r = -hip_l
		head_y = 0.16 * sin(_breath * 0.31) * sin(_breath * 0.13)
		sh_l = 0.04 + 0.02 * b
		sh_r = 0.04 + 0.02 * b
	match pose:
		"sit":
			hip_l = 1.5
			hip_r = 1.5
			kn_l = -1.5
			kn_r = -1.5
			# hands resting on the thighs / armrests, not held out in front
			sh_l = 0.18
			sh_r = 0.18
			el_l = 1.15
			el_r = 1.15
			sh_lz = -0.16
			sh_rz = 0.16
			body_y = 0.55
			lean = 0.05
		"drive":
			# low car seat: legs stretched to the pedals, reclined back,
			# hands on the wheel. Keeps the head under the roof line.
			hip_l = 1.38
			hip_r = 1.38
			kn_l = -0.4
			kn_r = -0.4
			sh_l = 0.95
			sh_r = 0.95
			el_l = 0.55
			el_r = 0.55
			sh_lz = 0.1
			sh_rz = -0.1
			body_y = 0.42
			lean = -0.12
			head_x = 0.08
		"ride":
			hip_l = 1.2
			hip_r = 1.2
			kn_l = -1.15
			kn_r = -1.15
			sh_l = 1.05
			sh_r = 1.05
			el_l = 0.35
			el_r = 0.35
			sh_lz = 0.12
			sh_rz = -0.12
			body_y = 0.75
			lean = -0.15
		"knocked":
			# flat on the back, one knee up, arms out
			hips_x = 1.5
			body_y = 0.28
			hip_l = 0.2
			kn_l = -0.3
			hip_r = 0.7
			kn_r = -1.3
			sh_lz = -1.1
			sh_rz = 1.1
			el_l = 0.3
			el_r = 0.3
			head_x = 0.2
			head_y = 0.35
		"fight":
			# boxer's guard: fists up by the chin, knees soft
			sh_l = 0.85
			sh_r = 0.75
			el_l = 1.95
			el_r = 2.05
			sh_lz = 0.25
			sh_rz = -0.25
			if not moving:
				kn_l = -0.3
				kn_r = -0.3
				hip_l = 0.12 + 0.03 * sin(_breath * 6.0)
				hip_r = -0.08 + 0.03 * sin(_breath * 6.0)
				body_y = 0.92 + 0.012 * sin(_breath * 6.0)
			lean = minf(lean, -0.08)
		"talk":
			talk_t += delta
			sh_r = 0.45 + 0.22 * sin(talk_t * 3.1)
			el_r = 1.0 + 0.35 * sin(talk_t * 4.3)
			sh_rz = 0.18
			sh_l = 0.12 + 0.08 * sin(talk_t * 2.2 + 1.0)
			el_l = 0.35 + 0.2 * sin(talk_t * 2.9)
			head_x = 0.06 * sin(talk_t * 2.7)
			head_y = 0.13 * sin(talk_t * 1.3)
		"cheer":
			talk_t += delta
			sh_l = 2.85
			sh_r = 2.85
			el_l = 0.35 + 0.25 * sin(talk_t * 8.0)
			el_r = 0.35 - 0.25 * sin(talk_t * 8.0)
			sh_lz = -0.35
			sh_rz = 0.35
			head_x = -0.2
		"show_ring":
			# back of the paw raised to the camera: the ring is the shot
			sh_r = 1.15
			el_r = 1.35
			sh_rz = -0.2
			head_x = 0.1
		"phone_video":
			# video call: phone up in front of the chin, eyes on the screen
			sh_r = 0.85
			el_r = 1.25
			sh_rz = -0.25
			head_x = 0.18
		"umbrella":
			# umbrella held up in front of the shoulder
			sh_r = 0.5
			el_r = 1.45
			sh_rz = -0.05
		"phone_ear":
			# phone call: paw at the ear
			sh_r = 0.55
			el_r = 2.45
			sh_rz = 0.45
			head_y = -0.12
		"chashma":
			# adjust the shades: right hand up to the face, chin raised
			sh_r = 1.75
			el_r = 2.15
			sh_rz = -0.3
			head_x = -0.12
	# on a phone call: the right paw stays at the ear, even while walking
	if on_phone:
		sh_r = 0.55
		el_r = 2.45
		sh_rz = 0.45
	# acting gesture, blended in and out over the pose
	# a phone or a ring held up to camera owns the right arm: no acting gestures over it
	if gesture != "" and (on_phone or pose in ["phone_video", "phone_ear", "show_ring"]):
		gesture = ""
	if gesture != "":
		_gest_t += delta
		var gw := clampf(_gest_t / 0.25, 0.0, 1.0) * clampf((_gest_len - _gest_t) / 0.35, 0.0, 1.0)
		if _gest_t >= _gest_len:
			gesture = ""
		var g := {}
		match gesture:
			"point":
				g = {"sh_r": 1.45, "el_r": 0.12, "sh_rz": 0.05, "hx": 0.05, "lean": 0.06}
			"shrug":
				g = {"sh_l": 0.3, "sh_r": 0.3, "el_l": 1.45, "el_r": 1.45, "sh_lz": -0.5, "sh_rz": 0.5, "hx": 0.08, "hy": 0.18}
			"cross_arms":
				g = {"sh_l": 0.6, "sh_r": 0.6, "el_l": 2.05, "el_r": 2.05, "sh_lz": 0.32, "sh_rz": -0.32, "hx": 0.1}
			"fist":
				g = {"sh_r": 2.1, "el_r": 1.7, "sh_rz": 0.12, "sh_l": 0.3, "el_l": 0.9, "lean": 0.08, "hx": -0.05}
			"open_arms":
				g = {"sh_l": 0.75, "sh_r": 0.75, "el_l": 0.35, "el_r": 0.35, "sh_lz": -0.85, "sh_rz": 0.85, "hx": 0.12, "lean": -0.05}
			"head_down":
				g = {"sh_l": 0.02, "sh_r": 0.02, "el_l": 0.25, "el_r": 0.25, "hx": -0.38, "lean": 0.1}
			"nod":
				g = {"hx": -0.12 + 0.16 * sin(_gest_t * 9.0)}
			"facepalm":
				g = {"sh_r": 1.85, "el_r": 2.35, "sh_rz": -0.38, "hx": -0.25, "lean": 0.06}
			"hand_heart":
				g = {"sh_r": 0.42, "el_r": 1.95, "sh_rz": -0.6, "hx": -0.1, "lean": 0.03}
			"wipe_tears":
				g = {"sh_r": 1.6, "el_r": 2.45, "sh_rz": -0.22 + 0.06 * sin(_gest_t * 7.0), "hx": -0.22, "hy": 0.1, "lean": 0.05}
			"shake_head":
				g = {"hy": 0.22 * sin(_gest_t * 8.5), "hx": -0.04}
			"wave":
				g = {"sh_r": 2.4, "el_r": 0.5, "sh_rz": 0.35 + 0.25 * sin(_gest_t * 9.0), "hx": 0.04}
			"count":
				g = {"sh_l": 0.7, "sh_r": 0.7, "el_l": 1.35, "el_r": 1.35 + 0.18 * sin(_gest_t * 10.0), "sh_lz": 0.12, "sh_rz": -0.12, "hx": -0.28, "lean": 0.08}
			"scratch_head":
				g = {"sh_r": 2.55, "el_r": 2.2, "sh_rz": 0.1, "hx": -0.06, "hy": -0.12}
			"lean_in":
				g = {"sh_l": 0.08, "sh_r": 0.08, "el_l": 0.2, "el_r": 0.2, "hx": 0.06, "lean": 0.16}
			"beckon":
				g = {"sh_r": 0.9, "el_r": 1.1 + 0.45 * sin(_gest_t * 7.0), "sh_rz": 0.1, "hx": 0.06, "lean": -0.04}
			"palm_up":
				g = {"sh_r": 0.75, "el_r": 1.25, "sh_rz": 0.32, "sh_l": 0.2, "hx": 0.05, "hy": 0.08}
			"tilt":
				g = {"hy": 0.14, "hx": 0.07}
		sh_l = lerpf(sh_l, float(g.get("sh_l", sh_l)), gw)
		sh_r = lerpf(sh_r, float(g.get("sh_r", sh_r)), gw)
		el_l = lerpf(el_l, float(g.get("el_l", el_l)), gw)
		el_r = lerpf(el_r, float(g.get("el_r", el_r)), gw)
		sh_lz = lerpf(sh_lz, float(g.get("sh_lz", sh_lz)), gw)
		sh_rz = lerpf(sh_rz, float(g.get("sh_rz", sh_rz)), gw)
		head_x = lerpf(head_x, float(g.get("hx", head_x)), gw)
		head_y = lerpf(head_y, float(g.get("hy", head_y)), gw)
		lean += float(g.get("lean", 0.0)) * gw
	# look at a point (listeners watch the speaker), within neck limits
	if look_on and pose != "knocked":
		var lp := global_transform.affine_inverse() * look_pos
		var hl := lp - Vector3(0, 1.75, 0)
		var yaw := clampf(atan2(-hl.x, -hl.z), -1.1, 1.1)
		var pitch := clampf(atan2(hl.y, Vector2(hl.x, hl.z).length()), -0.4, 0.4)
		head_y = yaw * 0.75 + head_y * 0.25
		head_x = pitch * 0.8 + head_x * 0.3
		twist += yaw * 0.2
	# punches: wind-up, snap out, recover (jab alternates hands; heavy = right hook)
	if punch_t > 0.0:
		punch_t -= delta
		var total := 0.34 if punch_heavy else 0.24
		var u := 1.0 - clampf(punch_t / total, 0.0, 1.0)
		var out := 0.0
		if u < 0.3:
			out = -u / 0.3 * 0.3
		elif u < 0.55:
			out = (u - 0.3) / 0.25
		else:
			out = 1.0 - (u - 0.55) / 0.45
		out = clampf(out, -0.3, 1.0)
		var o := maxf(out, 0.0)
		if punch_heavy:
			sh_r = lerpf(0.9, 1.35, o)
			el_r = lerpf(2.0, 0.55, o)
			sh_rz = lerpf(-0.2, -0.75, o)
			twist = 0.55 * out
		elif _punch_left:
			sh_l = lerpf(0.9, 1.55, o)
			el_l = lerpf(2.0, 0.05, o)
			twist = -0.3 * out
		else:
			sh_r = lerpf(0.9, 1.55, o)
			el_r = lerpf(2.0, 0.05, o)
			twist = 0.3 * out
		lean -= 0.1 * o
	# flinch when hit: upper body snaps away from the blow, head whips
	if _hit_t > 0.0:
		_hit_t -= delta
		var h := sin(clampf(_hit_t / 0.3, 0.0, 1.0) * PI)
		lean += 0.4 * h * _hit_dir
		head_x += 0.35 * h * _hit_dir
		sh_l += 0.3 * h
		sh_r += 0.3 * h
	var kf := clampf(delta * 22.0, 0.0, 1.0) if moving else k
	_j(leg_l, hip_l, 0.0, kf)
	_j(leg_r, hip_r, 0.0, kf)
	_j(knee_l, kn_l, 0.0, kf)
	_j(knee_r, kn_r, 0.0, kf)
	_j(arm_l, sh_l, sh_lz, kf)
	_j(arm_r, sh_r, sh_rz, kf)
	_j(elbow_l, el_l, 0.0, kf)
	_j(elbow_r, el_r, 0.0, kf)
	hips.position.y = lerpf(hips.position.y, body_y, kf)
	hips.rotation.x = lerpf(hips.rotation.x, hips_x, clampf(delta * 6.0, 0.0, 1.0))
	hips.rotation.z = lerpf(hips.rotation.z, roll, k)
	torso.rotation.x = lerpf(torso.rotation.x, lean, kf)
	torso.rotation.y = lerpf(torso.rotation.y, twist, clampf(delta * 25.0, 0.0, 1.0))
	head.rotation.x = lerpf(head.rotation.x, head_x, k)
	head.rotation.y = lerpf(head.rotation.y, head_y, k)
	if tail:
		tail.rotation.z = sin(_breath * (2.0 if moving else 0.9)) * 0.3
	if _skel:
		_drive_skeleton()
	_aim_held()

## A photo or a video-call phone held up to look at turns its face to the
## holder's eyes, whatever rig or sculpted model carries it.
func _aim_held() -> void:
	if held == null or head == null or not held.is_inside_tree():
		return
	if not (held_id.begins_with("photo") or (held_id == "phone" and not on_phone)):
		return
	if pose != "phone_video":
		return
	var c := held.global_position
	var z := head.global_position - c
	if z.length() < 0.05:
		return
	z = z.normalized()
	var up := Vector3.UP - z * z.dot(Vector3.UP)
	if up.length() < 0.05:
		return
	up = up.normalized()
	var sc := held.global_basis.get_scale()
	held.global_basis = Basis(up.cross(z), up, z).scaled(sc)

# ------------------------------------------------------------ sculpted model

func _rel_basis(n: Node3D) -> Basis:
	var b := Basis.IDENTITY
	var x: Node = n
	while x != null and x != self:
		if x is Node3D:
			b = (x as Node3D).transform.basis * b
		x = x.get_parent()
	return b.orthonormalized()

func _use_model(path: String, c: Dictionary) -> void:
	var ps: PackedScene = load(path)
	var inst := ps.instantiate()
	# the procedural rig stays (invisible) and drives the model's bones
	for n in find_children("*", "MeshInstance3D", true, false):
		n.get_parent().remove_child(n)
		n.free()
	if glasses:
		glasses.free()
		glasses = null
	brows.clear()
	lids.clear()
	_brow_base.clear()
	mouth = null
	add_child(inst)
	MaterialFX.enhance(inst)
	_skel = inst.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_model_glasses = inst.find_child("Glasses", true, false) as Node3D
	if _model_glasses:
		_model_glasses.visible = outfit == "white_suit" or c.get("sunglasses", false)
	_S = _rel_basis(_skel)
	_hips_rest = hips.position
	var pivs := {"hips": hips, "torso": torso, "head": head, "arm_l": arm_l, "elbow_l": elbow_l, "arm_r": arm_r,
		"elbow_r": elbow_r, "leg_l": leg_l, "knee_l": knee_l, "leg_r": leg_r, "knee_r": knee_r}
	if tail:
		pivs["tail"] = tail
	for i in _skel.get_bone_count():
		_rest_global[i] = _skel.get_bone_global_rest(i)
		var bn := _skel.get_bone_name(i)
		if bn == "jaw":
			_jaw = i
		if pivs.has(bn):
			_bone_piv[i] = pivs[bn]
			_piv_rest_inv[i] = _rel_basis(pivs[bn]).inverse()
	# parents before children
	var depth := {}
	for i in _skel.get_bone_count():
		var d := 0
		var p := _skel.get_bone_parent(i)
		while p >= 0:
			d += 1
			p = _skel.get_bone_parent(p)
		depth[i] = d
	_bone_order.clear()
	for i in _skel.get_bone_count():
		_bone_order.append(i)
	_bone_order.sort_custom(func(a: int, b: int) -> bool: return int(depth[a]) < int(depth[b]))
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _drive_skeleton() -> void:
	var s_inv := _S.inverse()
	var globals := {}
	for b in _bone_order:
		var parent := _skel.get_bone_parent(b)
		var pg: Transform3D = globals[parent] if parent >= 0 else Transform3D.IDENTITY
		var rest_local := _skel.get_bone_rest(b)
		var rest_g: Transform3D = _rest_global[b]
		var basis_g: Basis
		if _bone_piv.has(b):
			var d: Basis = _rel_basis(_bone_piv[b]) * (_piv_rest_inv[b] as Basis)
			basis_g = (s_inv * d * _S) * rest_g.basis
		else:
			# unmapped bone (jaw): follow the parent, plus the mouth opening
			basis_g = pg.basis * rest_local.basis
		var origin := pg * rest_local.origin
		if parent < 0:
			origin = rest_local.origin + s_inv * (hips.position - _hips_rest)
		var g := Transform3D(basis_g, origin)
		globals[b] = g
		var local := pg.affine_inverse() * g
		var q := local.basis.get_rotation_quaternion()
		if b == _jaw:
			q = q * Quaternion(Vector3.RIGHT, _mouth_amt * 0.32)
		_skel.set_bone_pose_rotation(b, q)
		if parent < 0:
			_skel.set_bone_pose_position(b, local.origin)

func _update_face(delta: float) -> void:
	if _emotion_hold > 0.0:
		_emotion_hold -= delta
		if _emotion_hold <= 0.0:
			emotion = "neutral"
	if face == null:
		return
	_blink_t -= delta
	if _blink_t <= 0.0:
		_blink_left = 0.13
		_blink_t = randf_range(2.0, 5.5)
	_blink_left -= delta
	var closed := pose == "knocked" or _blink_left > 0.0
	var half := emotion in ["angry", "smug"]
	for lid in lids:
		var base: Vector3 = lid.get_meta("base")
		if closed:
			lid.visible = true
			lid.position = base
		elif half:
			lid.visible = true
			lid.position = base + Vector3(0, 0.045, 0)
		else:
			lid.visible = false
	# brows: (height offset, extra inward tilt) per emotion
	for i in brows.size():
		var b := brows[i]
		var side: float = b.get_meta("side")
		var tilt: float = b.get_meta("tilt")
		var dy := 0.0
		var add := 0.0
		match emotion:
			"happy":
				dy = 0.014
				add = -0.32
			"angry":
				dy = -0.014
				add = 0.38
			"sad":
				dy = 0.008
				add = -0.5
			"surprised":
				dy = 0.032
				add = -0.12
			"smug":
				dy = 0.022 if side < 0.0 else -0.006
				add = -0.15 if side < 0.0 else 0.25
		b.position = b.position.lerp(_brow_base[i] + Vector3(0, dy, 0), clampf(delta * 12.0, 0.0, 1.0))
		b.rotation.z = lerpf(b.rotation.z, -side * (tilt + add), clampf(delta * 12.0, 0.0, 1.0))
	var open := 0.0
	var wide := 1.5
	if pose == "talk":
		open = absf(sin(talk_t * 11.0)) * (0.55 + 0.45 * sin(talk_t * 3.7))
	match emotion:
		"happy":
			open = maxf(open, 0.25)
			wide = 1.9
		"angry":
			open = maxf(open, 0.2)
			wide = 1.7
		"surprised":
			open = maxf(open, 0.65)
			wide = 1.0
	_mouth_amt = lerpf(_mouth_amt, open, clampf(delta * 20.0, 0.0, 1.0))
	if mouth == null:
		return
	mouth.visible = open > 0.06
	mouth.scale = Vector3(wide, 0.15 + 0.9 * open, 0.45)
