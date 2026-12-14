class_name Ocean
extends RefCounted
## CPU copy of the sea surface in shaders/water.gdshader (same Gerstner swells),
## so floating crates, bins and cars ride the waves the player sees.

const SEA_Y := -0.7
const AMP := 0.22
const WAVES := [
	Vector4(0.96, 0.28, 0.16, 60.0),
	Vector4(0.82, -0.57, 0.14, 34.0),
	Vector4(0.99, 0.12, 0.12, 19.0),
]

## Water surface height (world y) at x,z. Uses the shader clock (TIME is
## seconds since engine start), and the rain multiplier.
static func height(x: float, z: float) -> float:
	var t := Time.get_ticks_msec() / 1000.0
	var a := AMP * (1.0 + _wet() * 0.4)
	var y := 0.0
	for w: Vector4 in WAVES:
		var k := TAU / w.w
		var c := sqrt(9.8 / k)
		var d := Vector2(w.x, w.y).normalized()
		var f := k * (d.dot(Vector2(x, z)) - c * t)
		y += (w.z / k) * sin(f)
	return SEA_Y + y * a

static func _wet() -> float:
	var v: Variant = RenderingServer.global_shader_parameter_get("wetness")
	return float(v) if v != null else 0.0
