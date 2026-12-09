class_name Wake
extends MeshInstance3D
## Sillage d'écume posé sur la mer : un ruban qui s'élargit et s'efface avec le temps,
## plus marqué à grande vitesse.

const MAX_PTS := 140
const SPACING := 0.6
const LIFE := 4.5

var pts: Array = []   # [pos: Vector3, right: Vector3, age: float, strength: float]
var imesh := ImmediateMesh.new()
var _last := Vector3(INF, 0, 0)
var _gust_w := 1.0     # intensité qui varie : traînée par paquets, pas un ruban uniforme
var _tw := 0.0

func _ready() -> void:
	mesh = imesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float n = texture(noise_tex, vec2(UV.x * 0.8, UV.y * 0.45)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 0.27 + 0.3, UV.y * 0.06)).r;
	// plus la traînée vieillit (COLOR.a baisse), plus elle se déchire en plaques
	float cut = mix(0.74, 0.36, clamp(COLOR.a / 0.3, 0.0, 1.0));
	float a = COLOR.a * smoothstep(0.0, 0.5, edge) * smoothstep(cut, cut + 0.3, n * 0.65 + n2 * 0.55 + edge * 0.15);
	ALBEDO = vec3(0.9, 0.95, 0.96);
	ALPHA = a * 0.75;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = 0.08
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 128
	nt.height = 128
	nt.noise = n
	m.set_shader_parameter("noise_tex", nt)
	material_override = m

func clear() -> void:
	pts.clear()
	_last = Vector3(INF, 0, 0)
	imesh.clear_surfaces()

func track(p: Vector3, right: Vector3, speed: float, active: bool, waves: WaveField, t: float, dt: float) -> void:
	for e in pts:
		e[2] += dt
	while pts.size() > 0 and pts[0][2] > LIFE:
		pts.pop_front()
	if active and speed > 1.5 and p.distance_to(_last) > SPACING:
		_tw += SPACING
		# paquets d'écume séparés par des trous, au rythme des chocs sur le clapot
		var g := 0.5 + 0.5 * sin(_tw * 0.37) * sin(_tw * 0.11 + 1.0) + randf_range(-0.3, 0.3)
		_gust_w = lerpf(_gust_w, 0.2 + 0.8 * smoothstep(0.2, 0.7, g), 0.6)
		pts.append([Vector3(p.x, 0, p.z), right, 0.0, clampf(speed / 12.0, 0.2, 1.0) * _gust_w])
		_last = p
		if pts.size() > MAX_PTS:
			pts.pop_front()
	if not visible:
		return
	imesh.clear_surfaces()
	if pts.size() < 2:
		return
	imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := pts.size()
	for i in n:
		var e = pts[i]
		var age: float = e[2]
		var base: Vector3 = e[0]
		var r: Vector3 = e[1]
		var st: float = e[3]
		var w := minf((0.1 + age * 0.06) * (0.6 + st * 0.4), 0.42) * (0.75 + 0.45 * sin(float(i) * 0.9 + age))
		# sillage discret : traînée d'écume qui se dilue vite
		var fade := 1.0 - age / LIFE
		var a := fade * fade * (0.3 + st) * 0.26
		if i == n - 1:
			a *= 0.3
		var h := waves.sample(base.x, base.z, t).x + 0.04
		var v := float(i) * SPACING
		imesh.surface_set_color(Color(1, 1, 1, a))
		imesh.surface_set_uv(Vector2(0, v))
		imesh.surface_add_vertex(base - r * w + Vector3(0, h, 0))
		imesh.surface_set_color(Color(1, 1, 1, a))
		imesh.surface_set_uv(Vector2(1, v))
		imesh.surface_add_vertex(base + r * w + Vector3(0, h, 0))
	imesh.surface_end()
