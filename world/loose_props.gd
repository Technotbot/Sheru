class_name LooseProps
extends Node3D
## Street clutter that reacts to cars, fights and people: municipal dustbins,
## wooden crates, cardboard boxes, plastic stools and traffic cones as real
## rigid bodies. Spots are fixed per road edge (deterministic hash), so the same
## bin is always at the same corner; bodies stream in around the player (and
## the camera) and are freed far away, so phones only ever simulate ~40, most
## of them asleep. Each knock plays its own material sound.

const LAYER := 8
const SPAWN_R := 75.0
const FREE_R := 115.0
const MAX_BODIES := 48

const KINDS := {
	"dustbin": {"size": Vector3(0.62, 0.95, 0.62), "mass": 14.0, "color": "#1f6f9a", "lid": "#174f6e", "snd": "clang_bin"},
	"crate": {"size": Vector3(0.6, 0.6, 0.6), "mass": 9.0, "color": "#9a7040", "snd": "thud_wood"},
	"box": {"size": Vector3(0.55, 0.42, 0.45), "mass": 2.5, "color": "#b89466", "snd": "thud_box"},
	"stool": {"size": Vector3(0.38, 0.45, 0.38), "mass": 1.6, "color": "#c0392b", "snd": "thud_box"},
	"cone": {"size": Vector3(0.36, 0.7, 0.36), "mass": 1.8, "color": "#e8601c", "snd": "thud_box"},
}

var graph: RoadGraph
var _live := {}          # spot key -> RigidBody3D
var _prev_v := {}        # body id -> last speed (for knock sounds)
var _t := 0.0
var enabled := true

var _keep_clear: Array[Vector3] = []

func setup(g: RoadGraph) -> void:
	graph = g
	# never drop clutter on a story spot (mission blocking, seats, stalls)
	for id: String in Registry.anchors.keys():
		_keep_clear.append(Registry.anchor_pos(id))

var _clear_cache := {}

func _clear_of_story(p: Vector3) -> bool:
	var ck := Vector2i(int(p.x * 10.0), int(p.z * 10.0))
	if _clear_cache.has(ck):
		return _clear_cache[ck]
	var ok := true
	for q: Vector3 in _keep_clear:
		if absf(q.x - p.x) < 9.0 and absf(q.z - p.z) < 9.0:
			ok = false
			break
	_clear_cache[ck] = ok
	return ok

## Deterministic spots along one road edge: 0-2 props on each side, kept off
## the junctions and pushed to the building side of the pavement.
func _spots(a: int, b: int) -> Array:
	var out := []
	var h := hash("%d-%d" % [mini(a, b), maxi(a, b)])
	var n := h % 3
	for i in n:
		var hh := hash("%d/%d" % [h, i])
		var t := 0.18 + float(hh % 640) / 1000.0
		var side := 1.0 if (hh >> 3) % 2 == 0 else -1.0
		var dir := (graph.nodes[b] - graph.nodes[a]).normalized()
		var left := Vector3(dir.z, 0, -dir.x)
		var p := graph.sidewalk_point(a, b, t, side) + left * side * 1.1
		var kinds := KINDS.keys()
		var kind: String = kinds[(hh >> 5) % kinds.size()]
		var count := 1 if kind in ["dustbin", "cone"] else 1 + (hh >> 9) % 3
		for k in count:
			var off := Vector3(((hh >> (11 + k)) % 3 - 1) * 0.65, 0, 0).rotated(Vector3.UP, atan2(dir.x, dir.z))
			out.append({"key": "%d:%d:%d" % [h, i, k], "pos": p + off + Vector3(0, 0.02, 0), "kind": kind,
				"yaw": float((hh >> (14 + k)) % 628) / 100.0, "stack": kind == "crate" and k == 2})
	return out

# ------------------------------------------------------------ puddles

## In the rain, puddles form in the gutters (deterministic spots near the kerb).
## Cars through a puddle at speed throw a splash.
var _puddles := {}       # key -> MeshInstance3D
var _puddle_mat: StandardMaterial3D
var _splash_cd := {}

func _puddle_spots(a: int, b: int) -> Array:
	var out := []
	var h := hash("p%d-%d" % [mini(a, b), maxi(a, b)])
	for i in h % 3:
		var hh := hash("%d#%d" % [h, i])
		var t := 0.15 + float(hh % 700) / 1000.0
		var side := 1.0 if (hh >> 4) % 2 == 0 else -1.0
		var dir := (graph.nodes[b] - graph.nodes[a]).normalized()
		var left := Vector3(dir.z, 0, -dir.x)
		var p := graph.nodes[a].lerp(graph.nodes[b], t) + left * side * (graph.width(a, b) * 0.5 - 1.4)
		out.append({"key": "%d:%d" % [h, i], "pos": p + Vector3(0, 0.012, 0), "r": 0.9 + float((hh >> 7) % 120) / 100.0, "yaw": atan2(dir.x, dir.z)})
	return out

func _update_puddles(focus: Vector3) -> void:
	var wet := Clock.weather == "rain"
	for key: String in _puddles.keys():
		var pm: MeshInstance3D = _puddles[key]
		if not wet or pm.global_position.distance_to(focus) > FREE_R:
			pm.queue_free()
			_puddles.erase(key)
	if not wet:
		return
	if _puddle_mat == null:
		_puddle_mat = StandardMaterial3D.new()
		_puddle_mat.albedo_color = Color(0.08, 0.09, 0.1, 0.55)
		_puddle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puddle_mat.roughness = 0.03
		_puddle_mat.metallic = 0.4
	for a: int in graph.nodes_within(focus, SPAWN_R + 160.0):
		for b: int in graph.adj[a]:
			if a > b:
				continue
			for s: Dictionary in _puddle_spots(a, b):
				if _puddles.has(s["key"]) or (s["pos"] as Vector3).distance_to(focus) > SPAWN_R:
					continue
				var mi := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = float(s["r"])
				cm.bottom_radius = float(s["r"])
				cm.height = 0.01
				cm.radial_segments = 14
				cm.rings = 1
				mi.mesh = cm
				mi.material_override = _puddle_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
				mi.global_position = s["pos"]
				mi.scale = Vector3(1.6, 1.0, 0.8)
				mi.rotation.y = float(s["yaw"])
				_puddles[s["key"]] = mi

func _puddle_splashes() -> void:
	if _puddles.is_empty():
		return
	var now := Time.get_ticks_msec()
	for v: Node in get_tree().get_nodes_in_group("vehicles"):
		var vb := v as RigidBody3D
		if vb == null or vb.linear_velocity.length() < 6.0:
			continue
		for key: String in _puddles:
			var pm: MeshInstance3D = _puddles[key]
			var d := Vector2(pm.global_position.x - vb.global_position.x, pm.global_position.z - vb.global_position.z).length()
			if d < 1.6 and now - int(_splash_cd.get(key, 0)) > 1500:
				_splash_cd[key] = now
				Audio.play("splash", pm.global_position, clampf(-16.0 + vb.linear_velocity.length() * 0.4, -16.0, -6.0), randf_range(1.2, 1.5))

func _physics_process(delta: float) -> void:
	if graph == null or not enabled:
		return
	_knock_sounds()
	if Engine.get_physics_frames() % 6 == 0:
		_puddle_splashes()
	_t += delta
	if _t < 0.6:
		return
	_t = 0.0
	var focus_n := get_tree().get_first_node_in_group("player") as Node3D
	if focus_n == null:
		return
	var focus := focus_n.global_position
	if focus.y > 300.0:   # interiors float above the map
		return
	_update_puddles(focus)
	# free far bodies
	for key: String in _live.keys():
		var body: RigidBody3D = _live[key]
		if not is_instance_valid(body):
			_live.erase(key)
		elif body.global_position.distance_to(focus) > FREE_R:
			_prev_v.erase(body.get_instance_id())
			body.queue_free()
			_live.erase(key)
	if _live.size() >= MAX_BODIES:
		return
	var seen := {}
	for a: int in graph.nodes_within(focus, SPAWN_R + 160.0):
		for b: int in graph.adj[a]:
			var ek := "%d-%d" % [mini(a, b), maxi(a, b)]
			if seen.has(ek):
				continue
			seen[ek] = true
			for s: Dictionary in _spots(a, b):
				if _live.has(s["key"]):
					continue
				var p: Vector3 = s["pos"]
				if p.distance_to(focus) > SPAWN_R or p.distance_to(focus) < 18.0 or not _clear_of_story(p):
					continue
				_live[s["key"]] = _spawn(s)
				if _live.size() >= MAX_BODIES:
					return

func _spawn(s: Dictionary) -> RigidBody3D:
	var kind: String = s["kind"]
	var k: Dictionary = KINDS[kind]
	var size: Vector3 = k["size"]
	var rb := RigidBody3D.new()
	rb.name = "Loose_" + kind
	rb.mass = float(k["mass"])
	rb.collision_layer = LAYER
	rb.collision_mask = 1 | 2 | 4 | LAYER
	rb.can_sleep = true
	rb.linear_damp = 0.4
	rb.angular_damp = 0.8
	rb.set_meta("snd", k["snd"])
	rb.set_meta("kind", kind)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.05 if kind != "cone" else 0.15
	rb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	if kind in ["dustbin", "cone", "stool"]:
		var cyl := CylinderShape3D.new()
		cyl.radius = size.x * 0.5
		cyl.height = size.y
		cs.shape = cyl
	else:
		var bx := BoxShape3D.new()
		bx.size = size
		cs.shape = bx
	cs.position.y = size.y * 0.5
	rb.add_child(cs)
	_build_mesh(rb, kind, k, size)
	add_child(rb)
	var p: Vector3 = s["pos"]
	if s.get("stack", false):
		p += Vector3(0, 0.6, 0)
	rb.global_position = p
	rb.rotation.y = float(s["yaw"])
	rb.sleeping = true
	return rb

func _build_mesh(rb: Node3D, kind: String, k: Dictionary, size: Vector3) -> void:
	match kind:
		"dustbin":
			MeshKit.cyl(rb, size.x * 0.5, size.y * 0.92, Vector3(0, size.y * 0.46, 0), str(k["color"]), size.x * 0.46, 14)
			MeshKit.cyl(rb, size.x * 0.52, size.y * 0.08, Vector3(0, size.y * 0.96, 0), str(k["lid"]), -1.0, 14)
			MeshKit.box(rb, Vector3(0.22, 0.05, 0.05), Vector3(0, size.y * 0.72, -size.x * 0.48), "#e8e8e8")
		"crate":
			MeshKit.box(rb, size, Vector3(0, size.y * 0.5, 0), str(k["color"]))
			for y: float in [0.12, 0.48]:
				MeshKit.box(rb, Vector3(size.x + 0.01, 0.06, size.z + 0.01), Vector3(0, y, 0), "#7a5530")
		"box":
			MeshKit.box(rb, size, Vector3(0, size.y * 0.5, 0), str(k["color"]))
			MeshKit.box(rb, Vector3(size.x + 0.005, 0.01, 0.06), Vector3(0, size.y + 0.002, 0), "#d9c9a0")
		"stool":
			MeshKit.cyl(rb, size.x * 0.5, 0.04, Vector3(0, size.y - 0.02, 0), str(k["color"]), -1.0, 12)
			MeshKit.cyl(rb, size.x * 0.42, size.y - 0.04, Vector3(0, (size.y - 0.04) * 0.5, 0), str(k["color"]), size.x * 0.32, 12)
		"cone":
			MeshKit.box(rb, Vector3(size.x, 0.04, size.z), Vector3(0, 0.02, 0), "#222222")
			MeshKit.cyl(rb, size.x * 0.45, size.y - 0.04, Vector3(0, size.y * 0.5, 0), str(k["color"]), 0.02, 12)
			MeshKit.cyl(rb, size.x * 0.24, 0.1, Vector3(0, size.y * 0.6, 0), "#f2f2f2", size.x * 0.18, 12)

## A knock = a sudden change of speed on an awake body.
func _knock_sounds() -> void:
	for key: String in _live:
		var body: RigidBody3D = _live[key]
		if not is_instance_valid(body) or body.sleeping:
			continue
		var id := body.get_instance_id()
		var v := body.linear_velocity.length()
		var pv: float = _prev_v.get(id, 0.0)
		if absf(v - pv) > 2.2:
			Audio.play_varied(str(body.get_meta("snd", "thud_box")), body.global_position, clampf(-14.0 + absf(v - pv) * 1.2, -14.0, -2.0))
		_prev_v[id] = v
