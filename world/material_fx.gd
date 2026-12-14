class_name MaterialFX
extends RefCounted
## Upgrades imported character materials at load time (shared and cached):
## fur gets a fine strand normal map (triplanar, so no UVs needed), soft wrap
## lighting and a rim sheen; suits get a twill weave; hair cards get wrap
## lighting, back-light translucency and alpha-to-coverage edges.

const FUR_N := "res://art/tex/fur_normal.png"
const FABRIC_N := "res://art/tex/fabric_normal.png"
const SKIN_N := "res://art/tex/skin_normal.png"

static var _done := {}

static func enhance(root: Node) -> void:
	if Settings.quality_tier() == "low":
		return
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s) as StandardMaterial3D
			if m == null:
				continue
			if not _done.has(m):
				_done[m] = _upgrade(m)
			var nm: Material = _done[m]
			if nm != m:
				mi.set_surface_override_material(s, nm)

## Building surfaces (props named Tri*): tiled photo-style textures applied in
## world-space triplanar, so big walls need no UVs. size = metres per tile.
const TRI := {
	"tristone": ["res://art/tex/basalt_blocks.png", "#6a645c", 2.4],
	"tritile": ["res://art/tex/roof_tiles.png", "#a24f2e", 1.8],
	"triplaster": ["res://art/tex/plaster.png", "#e6dcc2", 3.0],
}

static func _kind(m: StandardMaterial3D) -> String:
	var n := m.resource_name.to_lower()
	for k: String in TRI.keys():
		if n.begins_with(k):
			return "tri:" + k
	if n.begins_with("manecard"):
		return "hair"
	if n.begins_with("fur") or n.begins_with("mane"):
		return "fur"
	if n in ["suit", "lapel", "shirt"]:
		return "fabric"
	if n in ["nose", "lip"]:
		return "skin"
	if n.begins_with("m_") and m.metallic < 0.05:
		if m.roughness >= 0.8:
			return "fur"
		if m.roughness >= 0.55 and m.roughness <= 0.65:
			return "fabric"
	return ""

static func _upgrade(src: StandardMaterial3D) -> Material:
	var k := _kind(src)
	if k == "":
		return src
	var m := src.duplicate() as StandardMaterial3D
	if k.begins_with("tri:"):
		var t: Array = TRI[k.substr(4)]
		var tex := load(str(t[0])) as Texture2D
		if tex:
			var ref := Color(str(t[1]))
			var c := src.albedo_color
			m.albedo_texture = tex
			m.albedo_color = Color(clampf(c.r / maxf(ref.r, 0.01), 0.3, 1.6), clampf(c.g / maxf(ref.g, 0.01), 0.3, 1.6), clampf(c.b / maxf(ref.b, 0.01), 0.3, 1.6))
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_triplanar_sharpness = 4.0
			var sc := 1.0 / float(t[2])
			m.uv1_scale = Vector3(sc, sc, sc)
		return m
	match k:
		"hair":
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			m.backlight_enabled = true
			m.backlight = Color(0.22, 0.2, 0.17)
			m.roughness = 0.62
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.38
			m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.rim_enabled = true
			m.rim = 0.15
			m.rim_tint = 0.6
		"fur":
			_detail(m, FUR_N, 0.55, 9.0)
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			m.rim_enabled = true
			m.rim = 0.2
			m.rim_tint = 0.7
		"fabric":
			_detail(m, FABRIC_N, 0.35, 34.0)
			m.rim_enabled = true
			m.rim = 0.15
			m.rim_tint = 0.3
		"skin":
			_detail(m, SKIN_N, 0.5, 40.0)
			m.roughness = 0.36
	return m

static func _detail(m: StandardMaterial3D, tex: String, strength: float, scale: float) -> void:
	if not ResourceLoader.exists(tex):
		return
	m.normal_enabled = true
	m.normal_texture = load(tex)
	m.normal_scale = strength
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE * scale
	m.uv1_triplanar_sharpness = 2.0
