extends RefCounted
## Titre du film, posé dans le décor : le logo en toile blanche au-dessus de la mer, les riders passent devant.
## Une rafale le traverse : les lettres se gonflent comme une voile puis se reposent. Puis une ligne de texte à l'écran.
## Plan : titre = {logo : vrai, dist : m de la caméra, larg : m, haut : m sous le logo, x : m à droite, de : s d'arrivée, txt, txt_de}.
## Tout se calcule depuis le temps du plan : image fixe pendant les passes de lissage.

const CODE := "shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D logo : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float ts;
uniform float larg = 40.0;
uniform vec3 teinte : source_color = vec3(1.0);
varying float pli;
// toile tenue par le bord gauche (le mât) : elle se creuse au passage de la rafale, et frissonne vers la chute
float z(vec2 u) {
	float raf = exp(-pow((ts - 1.5) - 1.1 * u.x, 2.0) * 3.2) + 0.55 * exp(-pow((ts - 4.3) - 1.1 * u.x, 2.0) * 2.4);
	float creux = sin(3.14159 * clamp(u.x, 0.0, 1.0)) * sin(3.14159 * clamp(u.y, 0.0, 1.0));
	float fris = sin(u.x * 15.0 - ts * 6.5 + u.y * 2.4) * u.x * u.x;
	return larg * (creux * (0.014 + 0.07 * raf) + fris * (0.0022 + 0.007 * raf));
}
void vertex() {
	vec2 u = vec2(UV.x, 1.0 - UV.y);
	float a = z(u);
	VERTEX.z += a;
	pli = (z(u + vec2(0.01, 0.0)) - a) / (0.01 * larg);
}
void fragment() {
	// arrivée : la toile se déroule du mât vers la chute
	float ouvert = smoothstep(0.0, 1.0, ts / 1.3) * 1.12;
	ALPHA = texture(logo, UV).a * step(UV.x, ouvert - 0.03 * sin(UV.y * 9.0 + ts * 4.0));
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = teinte * clamp(0.97 - pli * 1.25, 0.62, 1.0);
}"

var _m: MeshInstance3D
var _mat: ShaderMaterial
var _lab: Label
var _c := {}
var _pose := false

func prepare(t: Control, c: Dictionary) -> void:
	_c = c
	_pose = false
	if c.is_empty():
		fin()
		return
	if _m == null and bool(c.get("logo", true)):
		_m = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.subdivide_width = 120
		q.subdivide_depth = 50
		_m.mesh = q
		_mat = ShaderMaterial.new()
		_mat.shader = Shader.new()
		_mat.shader.code = CODE
		_mat.set_shader_parameter("logo", load("res://assets/ui/logo_trailer.png"))
		_m.material_override = _mat
		_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_m.extra_cull_margin = 30.0
		t.main.add_child(_m)
	if _lab == null:
		_lab = Label.new()
		_lab.add_theme_font_override("font", UITheme.font_title(6))
		_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lab.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_lab.add_theme_color_override("font_shadow_color", Color(0, 0.03, 0.08, 0.45))
		t.add_child(_lab)
		t.move_child(_lab, 0)
	tick(t, 0.0)

func tick(t: Control, s: float) -> void:
	if _c.is_empty():
		return
	var ts := s - float(_c.get("de", 0.3))
	if _m != null:
		_m.visible = ts > 0.0 and bool(_c.get("logo", true))
		_mat.set_shader_parameter("ts", ts)
		if not _pose and ts > 0.0:
			# posé une fois pour toutes devant la caméra, droit sur l'horizon
			_pose = true
			var cam: Camera3D = t.camera
			var f := -cam.global_basis.z
			f = Vector3(f.x, 0.0, f.z).normalized()
			var l := float(_c.get("larg", 46.0))
			var h := l * 1693.0 / 3072.0
			(_m.mesh as QuadMesh).size = Vector2(l, h)
			_mat.set_shader_parameter("larg", l)
			var p := cam.global_position + f * float(_c.get("dist", 90.0)) + f.cross(Vector3.UP) * float(_c.get("x", 0.0))
			p.y = float(_c.get("haut", 7.0)) + h * 0.5
			_m.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), p)
	if _lab != null:
		var txt := str(_c.get("txt", ""))
		var a := smoothstep(0.0, 0.7, s - float(_c.get("txt_de", 2.5)))
		_lab.visible = txt != "" and a > 0.0
		if _lab.visible:
			var r: Rect2 = t.montage.cadre() if t.montage != null and t.montage.on and t.phase != "film" else t.get_viewport_rect()
			_lab.text = txt
			_lab.add_theme_font_size_override("font_size", roundi(r.size.y * 0.052))
			_lab.add_theme_constant_override("shadow_offset_y", roundi(r.size.y * 0.003))
			_lab.position = r.position + Vector2(0.0, r.size.y * (float(_c.get("txt_y", 0.84)) + 0.012 * (1.0 - a)))
			_lab.size = Vector2(r.size.x, 0.0)
			_lab.modulate.a = a

func fin() -> void:
	if _m != null:
		_m.queue_free()
		_m = null
	if _lab != null and is_instance_valid(_lab):
		_lab.queue_free()
	_lab = null
	_c = {}
