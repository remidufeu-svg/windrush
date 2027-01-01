extends RefCounted
## Vague de surf du mode trailer : une crête de 3 à 6 m qui lève, se creuse, jette sa lèvre et déroule sur le côté,
## presque un tube. Les suivantes de la série arrivent derrière et cassent au même endroit.
##  - height() donne l'eau sous la planche ; même formule que vs_shape dans shaders/surf_wave.gdshaderinc, À GARDER IDENTIQUE ;
##  - la lèvre et le bouillon ne sont que dessinés, sur un maillage fin accroché à chaque crête ;
##  - le shader de la mer n'a ce code que pendant le plan (variante VAGUE_SURF) : en jeu normal, aucun coût.
## Repère d'une crête : x = m devant elle, q = m après le point de cassure (voir le .gdshaderinc).
## Script sans class_name : préchargé par trailer_mode.gd.

const BOX := Vector4(-85.0, 75.0, -15.0, 17.0)      # VS_BOX
const WAVES := 3
const SPRAY := [260, 1700, 420, 700]                # fumée, gouttes de l'impact, nuage, gouttes de la lèvre

var H := 4.0
var o := Vector2.ZERO          # point de cassure de la vague 0 à l'instant t0
var d := Vector2(0, 1)         # sens de la marche
var s := Vector2(1, 0)         # sens où elle déroule
var c := 8.0                   # m/s
var vp := 8.0                  # vitesse du point de cassure le long de la crête, m/s
var L := 85.0                  # écart entre deux vagues
var t0 := 0.0

var _ocean: Ocean
var _old: Shader
var _meshes: Array[GeometryInstance3D] = []
static var _smat: ShaderMaterial
static var _mm: MultiMesh
static var _sh: Shader
static var _mesh: ArrayMesh

static func _off(q: float, a: float, n: float) -> float:
	var sh := minf(q, 0.0) / 55.0
	return -6.0 * (1.0 - exp(-sh * sh)) + 0.9 * sin(a * 0.041 + n * 2.1) + 0.35 * sin(a * 0.103 + n * 4.3)

## (x, q, numéro de crête, place le long de la crête)
func loc(px: float, pz: float, t: float) -> Vector4:
	var r := Vector2(px - o.x, pz - o.y)
	var a := r.dot(s)
	var ct := c * (t - t0)
	var f := r.dot(d) - ct
	var n := floorf(f / L + 0.5)
	var q := (ct + n * L) * vp / c - a
	return Vector4(f - n * L - _off(q, a, n), q, n, a)

## Place au sol d'un point (x, q) de la vague n.
func at(x: float, q: float, t: float, n := 0.0) -> Vector2:
	var fc := c * (t - t0) + n * L
	var a := fc * vp / c - q
	return o + s * a + d * (fc + _off(q, a, n) + x)

func amp(q: float, n: float, a: float) -> float:
	var k := 0.0 if n > 0.5 else (1.0 if n > -0.5 else 0.86)
	return H * k * smoothstep(-130.0, -8.0, q) * (1.0 + 0.05 * sin(a * 0.083 + n * 1.7) + 0.03 * sin(a * 0.21 + n * 3.1)) * (1.0 - 0.5 * smoothstep(7.0, 42.0, q)) * (1.0 - smoothstep(60.0, 190.0, q))

static func shape(x: float, q: float, A: float) -> float:
	var st := smoothstep(-34.0, 1.0, q) * (1.0 - 0.45 * smoothstep(12.0, 30.0, q))
	var e := lerpf(3.0, 0.3, st)
	var ax := sqrt(x * x + e * e) - e
	if x < 0.0:
		var b := ax / lerpf(13.0, 10.0, st)
		return A * exp(-b * sqrt(b + 0.05) * 1.1)
	var s1 := ax / 9.0
	var tr := (x - 7.0) / 4.5
	var bo := (x - 2.0) / 2.6
	return A * (lerpf(exp(-s1 * s1), exp(-ax / 2.55), st) - 0.13 * st * exp(-tr * tr) + 0.16 * smoothstep(7.0, 16.0, q) * exp(-bo * bo))

func height(px: float, pz: float, t: float) -> float:
	var l := loc(px, pz, t)
	return shape(l.x, l.y, amp(l.y, l.z, l.w))

## Part gardée du clapot et de la houle : le vent de terre lisse la face (vs_calm).
func calm(px: float, pz: float, t: float) -> float:
	var l := loc(px, pz, t)
	return 1.0 - 0.6 * smoothstep(-14.0, -3.0, l.x) * (1.0 - smoothstep(14.0, 32.0, l.x)) * smoothstep(-120.0, -60.0, l.y)

## Ajoute la vague à un résultat de WaveField.sample (hauteur, pente x, pente z, crête).
func add(px: float, pz: float, t: float, r: Vector4) -> Vector4:
	var h := height(px, pz, t)
	r.x += h
	r.y += (height(px + 0.1, pz, t) - h) / 0.1
	r.z += (height(px, pz + 0.1, t) - h) / 0.1
	return r

# --- Dessin ------------------------------------------------------------------------------------------

func show(ocean: Ocean) -> void:
	_ocean = ocean
	if _sh == null:
		_sh = Shader.new()
		var code: String = (load("res://shaders/ocean.gdshader") as Shader).code
		var i := code.find("//VAGUE_SURF")
		_sh.code = (code.substr(0, i) + "#define VAGUE_SURF" + code.substr(code.find("\n", i))).replace("cull_back", "cull_disabled")
	if ocean.mat.shader != _sh:
		_old = ocean.mat.shader
		ocean.mat.shader = _sh
	if _mesh == null:
		_mesh = _build()
	for n in WAVES:
		var m := MeshInstance3D.new()
		m.mesh = _mesh
		m.material_override = ocean.mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.custom_aabb = AABB(Vector3(-20000, -20, -20000), Vector3(40000, 60, 40000))
		ocean.get_parent().add_child(m)
		m.set_instance_shader_parameter("vs_n", -float(n))
		_meshes.append(m)
	_spray(ocean.get_parent())
	push()

func push() -> void:
	var m := _ocean.mat
	m.set_shader_parameter("vs_H", H)
	m.set_shader_parameter("vs_o", o)
	m.set_shader_parameter("vs_d", d)
	m.set_shader_parameter("vs_s", s)
	m.set_shader_parameter("vs_p", Vector4(c, vp, L, t0))
	for k in ["vs_H", "vs_o", "vs_d", "vs_s", "vs_p"]:
		_smat.set_shader_parameter(k, m.get_shader_parameter(k))

## Appelé à chaque image, après Ocean.tick : les embruns suivent l'heure de la mer et la lumière du ciel.
func tick(t: float) -> void:
	_smat.set_shader_parameter("time_s", t)
	_smat.set_shader_parameter("wind_to", Settings.wind_to_dir() * Settings.wind_ms())
	var l = _ocean.mat.get_shader_parameter("rf_lit")
	if l is Color:
		# la lumière traverse les gouttes : plus clair qu'un objet blanc éclairé, sinon gris devant le ciel
		_smat.set_shader_parameter("lit", (Vector3(l.r, l.g, l.b) * 1.2).clamp(Vector3.ONE * 0.05, Vector3.ONE * 1.4))

## Embruns des deux premières vagues : fumée de la crête, gouttes de l'impact, nuage du bouillon, gouttes de la lèvre.
func _spray(parent: Node) -> void:
	if _smat == null:
		_smat = ShaderMaterial.new()
		_smat.shader = load("res://shaders/surf_spray.gdshader")
		_smat.render_priority = 5
		var nt := NoiseTexture2D.new()
		nt.width = 128
		nt.height = 128
		nt.seamless = true
		nt.generate_mipmaps = true
		var fn := FastNoiseLite.new()
		fn.frequency = 0.03
		nt.noise = fn
		_smat.set_shader_parameter("noise_tex", nt)
		var q := QuadMesh.new()
		_mm = MultiMesh.new()
		_mm.transform_format = MultiMesh.TRANSFORM_3D
		_mm.use_custom_data = true
		_mm.mesh = q
		var n := 0
		for k in SPRAY:
			n += k
		_mm.instance_count = n
		var rng := RandomNumberGenerator.new()
		rng.seed = 12
		var i := 0
		for k in SPRAY.size():
			for j in SPRAY[k]:
				_mm.set_instance_transform(i, Transform3D.IDENTITY)
				_mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), k / 4.0))
				i += 1
	for n in 2:
		var m := MultiMeshInstance3D.new()
		m.multimesh = _mm
		m.material_override = _smat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.custom_aabb = AABB(Vector3(-20000, -20, -20000), Vector3(40000, 60, 40000))
		parent.add_child(m)
		m.set_instance_shader_parameter("vs_n", -float(n))
		_meshes.append(m)

func embruns() -> ShaderMaterial:
	return _smat

func hide() -> void:
	for m in _meshes:
		m.queue_free()
	_meshes.clear()
	if _ocean != null and _old != null:
		_ocean.mat.shader = _old
	_old = null

static func _steps(pts: Array) -> PackedFloat32Array:
	# [de, pas], ... , fin : pas qui change en douceur d'un palier au suivant
	var out := PackedFloat32Array()
	var x: float = pts[0][0]
	while x < float(pts[-1][0]):
		out.append(x)
		var i := 0
		while i < pts.size() - 2 and x >= float(pts[i + 1][0]):
			i += 1
		x += lerpf(pts[i][1], pts[i + 1][1], clampf((x - float(pts[i][0])) / (float(pts[i + 1][0]) - float(pts[i][0])), 0.0, 1.0))
	out.append(pts[-1][0])
	return out

static func _build() -> ArrayMesh:
	var qs := _steps([[BOX.x, 1.6], [-20.0, 0.7], [-3.0, 0.22], [24.0, 0.28], [45.0, 0.8], [BOX.y, 1.4]])
	# rangées de l'avant vers l'arrière : la face, puis la lèvre (dessous, bout, dessus), puis le dos
	var rows: Array[Vector2] = []            # x, place dans la lèvre
	var f := _steps([[0.0, 0.11], [6.0, 0.22], [10.0, 0.5], [BOX.w, 0.9]])
	for i in range(f.size() - 1, -1, -1):
		rows.append(Vector2(f[i], 0.0))
	for i in range(1, 32):
		rows.append(Vector2(-0.02 * i / 32.0, i / 32.0))
	var b := _steps([[0.02, 0.12], [3.0, 0.3], [-BOX.z, 0.9]])
	for v in b:
		rows.append(Vector2(-v, 1.0))
	var vs := PackedVector3Array()
	var u2 := PackedVector2Array()
	var nn := PackedVector3Array()
	for r in rows:
		for q in qs:
			vs.append(Vector3(q, r.y, r.x))
			u2.append(Vector2.ONE)
			nn.append(Vector3.UP)
	var idx := PackedInt32Array()
	var w := qs.size()
	for j in rows.size() - 1:
		for i in w - 1:
			var k := j * w + i
			idx.append_array([k, k + 1, k + w, k + 1, k + w + 1, k + w])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV2] = u2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
