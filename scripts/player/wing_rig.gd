extends RefCounted
## Aile de wingfoil SHOTSAIL FLUX (remi 14 déc., blueprint v5 validé) : maillage procédural.
## Usage : const WingRig = preload("res://scripts/player/wing_rig.gd") ; WingRig.build(5.0, palette)
## Repère de l'aile : nose (centre du bord d'attaque) à l'origine, X = envergure, Y = côté toile
## (les tips remontent vers +Y), Z = vers l'arrière (strut). Les poignées sont sous le strut (-Y).
## Géométrie = portage de geom2.py (blueprint) ; tailles 2-7 m² par k = racine(S/5), diamètres en k^0,8.
## Livrée : textures masques (R graphismes, G accent, B coutures/trame, A fenêtres) recolorées par
## shaders/wing.gdshader avec 5 couleurs personnalisables (toile, secondaire, boudins, accent, poignées).

const MASK_DIR := "res://assets/wing/"
# boîte de la texture de toile (coordonnées plan x,z de l'aile 5 m², cf. livery.py)
const CX0 := -1.85
const CX1 := 1.85
const CZ0 := -0.15
const CZ1 := 2.10
const HANDLES := [[0.42, 0.26], [0.98, 0.30], [1.34, 0.30]]   # centre (m depuis le nose), longueur
const H_OFF := 0.075
const H_R := 0.021

## Maillages déjà construits, par taille (~0,4 s de calcul par aile) : partagés par toutes les ailes de même
## surface. Seules les couleurs changent, et elles sont posées sur l'instance, jamais sur le maillage.
static var _meshes := {}

const DEFAULT_PALETTE := {
	"toile": Color8(242, 243, 241), "secondaire": Color8(31, 35, 41), "boudins": Color8(242, 243, 241),
	"accent": Color8(255, 84, 20), "poignees": Color8(33, 36, 41),
}

var p := {
	"half_span": 1.70, "sweep": 1.02, "rise": 0.44, "tip_back": 0.28, "te_drop": 0.20,
	"strut_rise": 0.25, "strut_len": 1.98, "le_d0": 0.235, "le_d1": 0.125, "st_d0": 0.215,
	"st_d1": 0.075, "hollow": 0.05, "camber": 0.055, "n_seg": 5,
}
var k := 1.0          # échelle de longueur (taille / 5 m²)
var kd := 1.0         # échelle des diamètres
var _le_len := 0.0
var _le_s := PackedFloat32Array()   # abscisse curviligne du BA (repère 5 m²), table sur t
const _LE_TAB := 400

func _init(size_m2: float = 5.0) -> void:
	k = sqrt(size_m2 / 5.0)
	kd = pow(k, 0.8)
	# abscisse curviligne à l'échelle 5 m² (pour la texture du BA)
	var prev := _le_unit(-1.0)
	_le_s.resize(_LE_TAB + 1)
	_le_s[0] = 0.0
	for i in range(1, _LE_TAB + 1):
		var q := _le_unit(-1.0 + 2.0 * float(i) / _LE_TAB)
		_le_s[i] = _le_s[i - 1] + q.distance_to(prev)
		prev = q
	_le_len = _le_s[_LE_TAB]

# ---------------------------------------------------------------- géométrie (repère 5 m²)
func _le_smooth(t: float) -> Vector3:
	var ph := t * PI * 0.5
	var a := absf(sin(ph))
	return Vector3(p.half_span * sin(ph), p.rise * (0.62 * pow(a, 1.25) + 0.38 * pow(1.0 - cos(ph), 1.6)),
			p.sweep * (1.0 - cos(ph)))

func _le_unit(t: float) -> Vector3:
	var n: int = 2 * int(p.n_seg)
	var x := (clampf(t, -1.0, 1.0) + 1.0) * 0.5 * n
	var i := mini(int(floor(x)), n - 1)
	var f := x - i
	var a := _le_smooth(-1.0 + 2.0 * i / n)
	var b := _le_smooth(-1.0 + 2.0 * (i + 1) / n)
	return a.lerp(b, f) * 0.75 + _le_smooth(t) * 0.25

func le_d(t: float) -> float:
	return p.le_d1 + (p.le_d0 - p.le_d1) * (1.0 - pow(absf(t), 2.2))

func strut_c(u: float) -> Vector3:
	var uc := clampf(u, 0.0, 1.0)
	return Vector3(0.0, -0.045 + p.strut_rise * sin(PI * 0.88 * pow(uc, 0.85)), 0.02 + (p.strut_len - 0.02) * u)

func strut_d(u: float) -> float:
	return p.st_d0 + (p.st_d1 - p.st_d0) * pow(clampf(u, 0.0, 1.0), 1.35)

func _tail() -> Vector3:
	return strut_c(1.0) + Vector3(0.0, strut_d(1.0) * 0.5, 0.0)

func _tip_te() -> Vector3:
	var a := _le_unit(1.0)
	return Vector3(a.x - 0.06, a.y - p.te_drop, a.z + p.tip_back)

func _te(t: float) -> Vector3:
	var s := absf(t)
	var q := _tail().lerp(_tip_te(), s)
	q.z -= p.hollow * sin(PI * s)
	if t < 0.0:
		q.x = -q.x
	return q

func canopy_unit(t: float, u: float) -> Vector3:
	var a := _le_unit(t)
	var r := le_d(t) * 0.5
	var tg := _le_unit(clampf(t + 1e-3, -1.0, 1.0)) - _le_unit(clampf(t - 1e-3, -1.0, 1.0))
	var n := Vector3(-tg.z, 0.0, tg.x).normalized()
	a += n * (r * 0.85) + Vector3(0.0, r * 0.35, 0.0)
	var b := _te(t)
	var base := a.lerp(b, u)
	var us := clampf(base.z / p.strut_len, 0.0, 1.0)
	var top := strut_c(us).y + strut_d(us) * 0.5
	var w := clampf(1.0 - absf(t) / 0.06, 0.0, 1.0)
	base.y = base.y * (1.0 - w) + top * w
	var chord := a.distance_to(b)
	var f := clampf(absf(t) / 0.12, 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	var f2 := clampf((1.0 - absf(t)) / 0.2, 0.0, 1.0)
	base.y += p.camber * chord * 6.75 * u * pow(1.0 - u, 2.0) * f * f2
	return base

func le_s(t: float) -> float:
	var x := (clampf(t, -1.0, 1.0) + 1.0) * 0.5 * _LE_TAB
	var i := mini(int(x), _LE_TAB - 1)
	return lerpf(_le_s[i], _le_s[i + 1], x - i)

## Points utiles dans le repère de l'aile (à l'échelle de la taille) : poignées, nose.
func handle_point(i: int) -> Vector3:
	var zc: float = HANDLES[i][0]
	var u: float = zc / p.strut_len
	return Vector3(0.0, strut_c(u).y - strut_d(u) * 0.5 * kd / k - H_OFF, zc) * k

# ---------------------------------------------------------------- construction
## Couleurs sauvées par l'onglet WING de RUSHCUSTOM (Custom, section "wing", "#rrggbb").
static func saved_palette() -> Dictionary:
	var out := {}
	var sec: Dictionary = preload("res://scripts/core/custom.gd").section("wing")
	for k in DEFAULT_PALETTE:
		var v := str(sec.get(k, ""))
		if v.begins_with("#") and v.length() >= 7:
			out[k] = Color.html(v)
	return out

static func build(size_m2: float = 5.0, palette: Dictionary = {}) -> Node3D:
	var w = load("res://scripts/player/wing_rig.gd").new(size_m2)
	return w._build(palette)

func _sc(v: Vector3) -> Vector3:
	return v * k

func _build(palette: Dictionary) -> Node3D:
	var pal := DEFAULT_PALETTE.duplicate()
	pal.merge(palette, true)
	var root := Node3D.new()
	root.name = "ShotsailWing"
	root.set_meta("wing_rig", self)
	var cmask := _mask("canopy_mask.png")
	var canopy_mats := [_mat(cmask, pal.toile, pal, true, false), _mat(cmask, pal.toile, pal, true, true)]
	root.add_child(_canopy_mesh(cmask, canopy_mats))
	root.add_child(_le_mesh(_mat(_mask("le_mask.png"), pal.boudins, pal, false, false)))
	root.add_child(_strut_mesh(_mat(_mask("strut_mask.png"), pal.boudins, pal, false, false)))
	root.add_child(_hardware(pal))
	return root

func _mask(n: String) -> Texture2D:
	return load(MASK_DIR + n) as Texture2D

func _mat(mask: Texture2D, base: Color, pal: Dictionary, canopy: bool, window: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/wing.gdshader") if not window else load("res://shaders/wing_window.gdshader")
	m.set_shader_parameter("mask", mask)
	m.set_shader_parameter("col_base", base)
	m.set_shader_parameter("col_toile", pal.toile)
	m.set_shader_parameter("col_second", pal.secondaire)
	m.set_shader_parameter("col_accent", pal.accent)
	m.set_shader_parameter("is_canopy", canopy)
	return m

## Toile : grille (t, u) ; les quads dont le centre tombe dans une fenêtre vont dans une 2e surface
## transparente. Petits plis : frisottis de chute près du bord de fuite et rides de tension en diagonale.
func _canopy_mesh(mask: Texture2D, mats: Array) -> MeshInstance3D:
	var key := _key("Canopy")
	if not _meshes.has(key):
		_meshes[key] = _canopy_build(mask.get_image())
	var mi := MeshInstance3D.new()
	mi.name = "Canopy"
	mi.mesh = _meshes[key]
	for n in mi.mesh.get_surface_count():
		mi.set_surface_override_material(n, mats[n])
	return mi

func _key(part: String) -> String:
	return "%s|%.3f" % [part, k]

func _canopy_build(mask_img: Image) -> ArrayMesh:
	var nt := 200
	var nu := 56
	var pts := PackedVector3Array()
	var uvs := PackedVector2Array()
	pts.resize((nt + 1) * (nu + 1))
	uvs.resize(pts.size())
	for i in nt + 1:
		var t := -1.0 + 2.0 * i / nt
		for j in nu + 1:
			var u := float(j) / nu
			var q := canopy_unit(t, u)
			var at := absf(t)
			# plis : chute qui frisotte + rides diagonales depuis les attaches du BA
			var leech := smoothstep(0.82, 1.0, u) * 0.0045 * sin(t * 90.0 + u * 7.0)
			var diag := 0.0025 * sin(at * 38.0 - u * 21.0) * smoothstep(0.1, 0.35, u) * (1.0 - smoothstep(0.6, 0.9, u)) * smoothstep(0.08, 0.2, at)
			q.y += leech + diag
			pts[i * (nu + 1) + j] = _sc(q)
			var qq := canopy_unit(t, u)
			uvs[i * (nu + 1) + j] = Vector2((qq.x - CX0) / (CX1 - CX0), (qq.z - CZ0) / (CZ1 - CZ0))
	var st := [SurfaceTool.new(), SurfaceTool.new()]
	for s in st:
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mw := mask_img.get_width()
	var mh := mask_img.get_height()
	for i in nt:
		for j in nu:
			var a := i * (nu + 1) + j
			var b := a + nu + 1
			var cuv := (uvs[a] + uvs[b + 1]) * 0.5
			var px := mask_img.get_pixel(clampi(int(cuv.x * mw), 0, mw - 1), clampi(int(cuv.y * mh), 0, mh - 1))
			var s: SurfaceTool = st[1] if px.a < 0.5 else st[0]
			for idx in [a, b, b + 1, a, b + 1, a + 1]:
				s.set_uv(uvs[idx])
				s.add_vertex(pts[idx])
	var mesh := ArrayMesh.new()
	for n in 2:
		var s: SurfaceTool = st[n]
		s.index()
		s.generate_normals()
		s.generate_tangents()
		s.commit(mesh)
	return mesh

## Tube générique : anneaux le long d'un chemin, repère N1 = haut orthogonalisé, N2 = T x N1
## (même convention que livery.py : angle 0 = dessus, 90° = arrière/côté).
func _tube(path: PackedVector3Array, radii: PackedFloat32Array, us: PackedFloat32Array, na: int,
		mat: Material, name: String, wrinkle := 0.0, part := "") -> MeshInstance3D:
	var key := _key(name + part)
	if not _meshes.has(key):
		_meshes[key] = _tube_build(path, radii, us, na, wrinkle)
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = _meshes[key]
	mi.material_override = mat
	return mi

func _tube_build(path: PackedVector3Array, radii: PackedFloat32Array, us: PackedFloat32Array, na: int,
		wrinkle: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := path.size()
	var rings: Array = []
	for i in n:
		var tg := (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		var n1 := (Vector3.UP - tg * tg.dot(Vector3.UP)).normalized()
		var n2 := tg.cross(n1)
		var ring := PackedVector3Array()
		for j in na + 1:
			var a := TAU * j / na
			var r := radii[i] * (1.0 + wrinkle * sin(float(i) * 2.1) * (0.6 + 0.4 * sin(a * 3.0 + i)))
			ring.append(path[i] + (n1 * cos(a) + n2 * sin(a)) * r)
		rings.append(ring)
	for i in n - 1:
		for j in na:
			var v0 := float(j) / na
			var v1 := float(j + 1) / na
			var quad := [[rings[i][j], Vector2(us[i], v0)], [rings[i + 1][j], Vector2(us[i + 1], v0)],
					[rings[i + 1][j + 1], Vector2(us[i + 1], v1)], [rings[i][j + 1], Vector2(us[i], v1)]]
			for idx in [0, 2, 1, 0, 3, 2]:
				st.set_uv(quad[idx][1])
				st.add_vertex(quad[idx][0])
	st.index()
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

func _le_mesh(mat: Material) -> MeshInstance3D:
	var path := PackedVector3Array()
	var rad := PackedFloat32Array()
	var us := PackedFloat32Array()
	var m := 360
	# bout arrondi côté gauche
	var c0 := _le_unit(-1.0)
	var t0 := (_le_unit(-1.0) - _le_unit(-0.995)).normalized()
	for q in range(7, 0, -1):
		var a := PI * 0.5 * q / 8.0
		path.append(_sc(c0 + t0 * le_d(-1.0) * 0.5 * sin(a) * 0.9))
		rad.append(le_d(-1.0) * 0.5 * kd * maxf(cos(a), 0.05))
		us.append(0.0)
	for i in m + 1:
		var t := -1.0 + 2.0 * i / m
		path.append(_sc(_le_unit(t)))
		rad.append(le_d(t) * 0.5 * kd)
		us.append(le_s(t) / _le_len)
	var c1 := _le_unit(1.0)
	var t1 := (_le_unit(1.0) - _le_unit(0.995)).normalized()
	for q in range(1, 8):
		var a := PI * 0.5 * q / 8.0
		path.append(_sc(c1 + t1 * le_d(1.0) * 0.5 * sin(a) * 0.9))
		rad.append(le_d(1.0) * 0.5 * kd * maxf(cos(a), 0.05))
		us.append(1.0)
	return _tube(path, rad, us, 48, mat, "LeadingEdge")

func _strut_mesh(mat: Material) -> MeshInstance3D:
	var path := PackedVector3Array()
	var rad := PackedFloat32Array()
	var us := PackedFloat32Array()
	var m := 120
	for i in m + 1:
		var u := float(i) / m
		path.append(_sc(strut_c(u)))
		rad.append(strut_d(u) * 0.5 * kd)
		us.append(strut_c(u).z / p.strut_len)
	var c := strut_c(1.0)
	for q in range(1, 8):
		var a := PI * 0.5 * q / 8.0
		path.append(_sc(c + Vector3(0, 0, 1) * strut_d(1.0) * 0.5 * sin(a)))
		rad.append(strut_d(1.0) * 0.5 * kd * maxf(cos(a), 0.05))
		us.append(1.0)
	return _tube(path, rad, us, 40, mat, "Strut")

func _hardware(pal: Dictionary) -> Node3D:
	var hw := Node3D.new()
	hw.name = "Hardware"
	var neo := StandardMaterial3D.new()
	neo.albedo_color = pal.poignees
	neo.roughness = 0.85
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.06, 0.06, 0.07)
	strap.roughness = 0.7
	# poignées rigides gainées néoprène (plis), fixées par deux sangles
	for h in HANDLES:
		var z0: float = h[0] - h[1] * 0.5
		var z1: float = h[0] + h[1] * 0.5
		var path := PackedVector3Array()
		var rad := PackedFloat32Array()
		var us := PackedFloat32Array()
		var yb := func(z: float) -> float: return strut_c(z / p.strut_len).y - strut_d(z / p.strut_len) * 0.5
		var n := 40
		for i in n + 1:
			var f := float(i) / n
			var z := lerpf(z0 - 0.03, z1 + 0.03, f)
			var e := smoothstep(0.0, 0.14, f) * (1.0 - smoothstep(0.86, 1.0, f))
			var y := lerpf(yb.call(z) + 0.01, yb.call(clampf(z, z0, z1)) - H_OFF, e)
			path.append(_sc(Vector3(0, y, z)))
			rad.append(H_R * k * lerpf(0.55, 1.0, e))
			us.append(f)
		hw.add_child(_tube(path, rad, us, 18, neo, "Handle", 0.07, str(h[0])))
	# poignée de nose (sangle en U devant le BA)
	var r0 := le_d(0.0) * 0.5
	var pn := PackedVector3Array()
	var rn := PackedFloat32Array()
	var un := PackedFloat32Array()
	for i in 25:
		var x := lerpf(-0.11, 0.11, i / 24.0)
		var e := sqrt(clampf(1.0 - pow(x / 0.11, 2.0), 0.0, 1.0))
		pn.append(_sc(Vector3(x, -0.03 - 0.03 * e, -r0 * 0.8 - 0.08 * e)))
		rn.append(0.014 * k)
		un.append(i / 24.0)
	hw.add_child(_tube(pn, rn, un, 12, strap, "NoseHandle"))
	# valve one-pump sur le dessus du BA + anneau de leash sous la racine du strut
	var valve := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.04 * k
	cy.bottom_radius = 0.045 * k
	cy.height = 0.05 * k
	valve.mesh = cy
	valve.material_override = strap
	var vp := _le_unit(0.07)
	valve.position = _sc(vp + Vector3(0, le_d(0.07) * 0.5 * kd / k + 0.02, 0))
	valve.name = "Valve"
	hw.add_child(valve)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.018 * k
	tor.outer_radius = 0.026 * k
	ring.mesh = tor
	ring.material_override = StandardMaterial3D.new()
	(ring.material_override as StandardMaterial3D).albedo_color = Color(0.75, 0.76, 0.78)
	(ring.material_override as StandardMaterial3D).metallic = 1.0
	(ring.material_override as StandardMaterial3D).roughness = 0.3
	ring.position = _sc(strut_c(0.07) - Vector3(0, strut_d(0.07) * 0.5 + 0.03, 0))
	ring.rotation = Vector3(0, 0, PI * 0.5)
	ring.name = "LeashRing"
	hw.add_child(ring)
	return hw
