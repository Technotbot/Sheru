class_name ObjectiveMarker
extends Node3D
## Glowing column + bobbing arrow that marks where to go. Colour by kind:
## mission = yellow, contact = blue, job = green, enemy = red.

var kind := "mission"
var _arrow: Node3D
var _t := 0.0
const COLORS := {"mission": "#ffcc33", "contact": "#4fa8ff", "job": "#55dd77", "enemy": "#ff4444", "shop": "#ff9f43", "save": "#c77dff", "waypoint": "#c65bff", "tape": "#e0b050"}

func setup(k: String, big: bool = false) -> void:
	kind = k
	var col: String = COLORS.get(k, "#ffcc33")
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9 if big else 0.6
	cm.bottom_radius = cm.top_radius
	cm.height = 6.0 if big else 3.0
	cm.radial_segments = 16
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, 0.28)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = m
	beam.position.y = cm.height * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	_arrow = Node3D.new()
	add_child(_arrow)
	var cone := MeshInstance3D.new()
	var cn := CylinderMesh.new()
	cn.top_radius = 0.45
	cn.bottom_radius = 0.0
	cn.height = 0.8
	cone.mesh = cn
	cone.material_override = MeshKit.mat(col, true)
	_arrow.add_child(cone)
	_arrow.position.y = cm.height + 0.8

func _process(delta: float) -> void:
	_t += delta
	if _arrow:
		_arrow.position.y = (_arrow.position.y - sin((_t - delta) * 3.0) * 0.25) + sin(_t * 3.0) * 0.25
		_arrow.rotation.y += delta * 2.0
