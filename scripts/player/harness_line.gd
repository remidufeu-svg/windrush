extends RefCounted
## Bout de harnais procédural, photoréaliste (21 déc.). Sans class_name : preload("res://scripts/player/harness_line.gd").
## Repère local : X = axe du wishbone (avant -> arrière), Y = vers le haut, le bout pend vers -Y,
## Z = côté extérieur du wishbone (la plaque à vis de la pièce de réglage est du côté +Z * side).
## build(opts) -> Node3D (un MeshInstance3D par matière), pour un rendu isolé.
## En jeu : meshes(opts) (maillages mis en cache, partagés entre tous les gréements) + materials(opts)
## (matières partagées) ; sail_rig.gd échange seulement les maillages quand la forme change.
## La queue de sangle ("tail", "tailtab") flotte au vent dans le shader (uniforms d'instance sway, tail_pivot).
## (v6, 21 déc.) Brin avant : attache + fourreau tissu couleur gaine. Brin arrière : attache, languette,
## boucle à came métal, sangle de serrage claire SHOTSAIL dont la queue repliée sert à tirer. Plus de pièce à vis.
## Anciens éléments : attaches velcro néoprène à panneau couleur, languette tissu renforcée, D-ring, sangle graduée
## + boucle à came (brin avant), manchons moulés, gaine ronde brillante arrondie en bas, pièce de réglage
## à 2 vis (brin arrière), cordelette tressée + noeud + poignée de tirage pour la main arrière.

const TEX := "res://assets/textures/harness/"
const SHADER := "res://shaders/harness_pbr.gdshader"
# luminance linéaire moyenne de chaque carte de couleur (lum_ref.json) : sert à neutraliser la teinte du PBR
const LUM := {"web": 0.0932, "tab": 0.1587, "velcro": 0.1339, "neo": 0.02154, "rope": 0.1020, "plastic": 0.1903, "steel": 0.4946}

const DEFAULTS := {
	"col": Color(0.13, 0.25, 0.44),     # panneaux, poignée (couleur CUSTOM)
	"tube": Color(0.13, 0.25, 0.44),    # gaine caoutchouc
	"web": Color(0.13, 0.14, 0.16),     # sangle et languette
	"cord": Color(0.05, 0.05, 0.055),   # (ancienne cordelette, plus utilisée)
	"pull": Color(0.66, 0.68, 0.72),    # sangle de tirage, plus claire que la sangle des brins
	"depth": 0.34,                       # profondeur du bas de la boucle sous le wishbone (m), 0,24 à 0,45
	"spread": 0.14,                      # écart des deux attaches sur le wishbone (m)
	"side": 1.0,                         # +1 / -1 : côté du rider (miroir en Z)
	"boom_r": 0.0205,
	"logo": true,
	"hook_x": 0.0,                       # décalage du crochet le long du wishbone (m)
	"taut": 0.0,                         # 0 = bout au repos (U qui pend), 1 = tendu par le crochet (V à fond arrondi)
}

const RTUBE := 0.0072   # rayon de la gaine (remi 22 déc. : partie bleue trop épaisse, 21 mm -> 14,4 mm)
const HOOK_R := 0.022   # rayon du fond de la boucle quand le crochet tire (axe de la gaine)

static var _tex_cache := {}

static func _tex(nm: String) -> Texture2D:
	if _tex_cache.has(nm):
		return _tex_cache[nm]
	var path := TEX + nm + (".png" if nm.begins_with("logo") else ".jpg")
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	else:
		var im := Image.load_from_file(path)
		if im != null and not im.is_empty():
			im.generate_mipmaps()
			t = ImageTexture.create_from_image(im)
	_tex_cache[nm] = t
	if t == null:
		push_warning("harness_line: texture absente " + path)
	return t

static func _mat(tex: String, tint: Color, o := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	if tex != "":
		m.set_shader_parameter("use_tex", true)
		m.set_shader_parameter("alb_tex", _tex(tex + "_c"))
		m.set_shader_parameter("nrm_tex", _tex(tex + "_n"))
		m.set_shader_parameter("rgh_tex", _tex(tex + "_r"))
		m.set_shader_parameter("lum_ref", LUM[tex])
	else:
		m.set_shader_parameter("use_tex", false)
	m.set_shader_parameter("tint", tint)
	for k in o:
		m.set_shader_parameter(k, o[k])
	return m

# ---------------------------------------------------------------- maillage

class MB:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var T := PackedFloat32Array()
	var UV := PackedVector2Array()
	var I := PackedInt32Array()
	var zs := 1.0

	func vtx(p: Vector3, n: Vector3, t: Vector3, w: float, uv: Vector2) -> int:
		p.z *= zs
		n.z *= zs
		t.z *= zs
		if zs < 0.0:
			w = -w
		P.append(p)
		N.append(n)
		T.append_array([t.x, t.y, t.z, w])
		UV.append(uv)
		return P.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		var g := (P[b] - P[a]).cross(P[c] - P[a])
		# Godot : face avant = sens horaire, donc normale géométrique opposée à la normale voulue
		if g.dot(N[a] + N[b] + N[c]) < 0.0:
			I.append_array([a, b, c])
		else:
			I.append_array([a, c, b])

	func array_mesh() -> ArrayMesh:
		if P.is_empty():
			return null
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = P
		arr[Mesh.ARRAY_NORMAL] = N
		arr[Mesh.ARRAY_TANGENT] = T
		arr[Mesh.ARRAY_TEX_UV] = UV
		arr[Mesh.ARRAY_INDEX] = I
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am

	## Balayage d'un profil fermé (m points, dernier = premier) le long d'un chemin.
	## size_fn(t 0..1) -> Vector2(largeur, hauteur) ; up = direction de "hauteur" du profil.
	func sweep(path: PackedVector3Array, prof: PackedVector2Array, prof_n: PackedVector2Array,
			size_fn: Callable, up: Vector3, caps := true, uvs := 1.0) -> void:
		var n := path.size()
		var m := prof.size()
		if n < 2:
			return
		var Ts: Array[Vector3] = []
		for i in n:
			var a := path[maxi(i - 1, 0)]
			var b := path[mini(i + 1, n - 1)]
			Ts.append((b - a).normalized())
		var Ns: Array[Vector3] = []
		var Bs: Array[Vector3] = []
		var nv := up - Ts[0] * up.dot(Ts[0])
		if nv.length() < 1e-4:
			nv = Vector3.RIGHT - Ts[0] * Vector3.RIGHT.dot(Ts[0])
		nv = nv.normalized()
		for i in n:
			nv = (nv - Ts[i] * nv.dot(Ts[i])).normalized()
			Ns.append(nv)
			Bs.append(Ts[i].cross(nv).normalized())
		var base := P.size()
		var vlen := 0.0
		for i in n:
			if i > 0:
				vlen += path[i].distance_to(path[i - 1])
			var sz: Vector2 = size_fn.call(float(i) / float(n - 1))
			for j in m:
				var pp := prof[j]
				var pn := prof_n[j]
				var pos := path[i] + Bs[i] * pp.x * sz.x + Ns[i] * pp.y * sz.y
				var nn := (Bs[i] * pn.x / maxf(sz.x, 1e-5) + Ns[i] * pn.y / maxf(sz.y, 1e-5)).normalized()
				var d2 := prof[mini(j + 1, m - 1)] - prof[maxi(j - 1, 0)]
				var tt := (Bs[i] * d2.x * sz.x + Ns[i] * d2.y * sz.y).normalized()
				var w := 1.0 if nn.cross(tt).dot(Ts[i]) >= 0.0 else -1.0
				vtx(pos, nn, tt, w, Vector2(float(j) / float(m - 1), vlen * uvs))
		for i in n - 1:
			for j in m - 1:
				var a := base + i * m + j
				var c := a + m
				tri(a, a + 1, c)
				tri(a + 1, c + 1, c)
		if caps:
			for e in 2:
				var i := 0 if e == 0 else n - 1
				var dir := -Ts[i] if e == 0 else Ts[i]
				var sz2: Vector2 = size_fn.call(float(i) / float(n - 1))
				var cen := vtx(path[i], dir, Bs[i], 1.0, Vector2(0.5, 0.5))
				var ring0 := P.size()
				for j in m - 1:
					var pos2 := path[i] + Bs[i] * prof[j].x * sz2.x + Ns[i] * prof[j].y * sz2.y
					vtx(pos2, dir, Bs[i], 1.0, Vector2(0.5 + prof[j].x * 0.5, 0.5 + prof[j].y * 0.5))
				for j in m - 1:
					tri(cen, ring0 + j, ring0 + (j + 1) % (m - 1))

static func _super(n: int, p: float) -> Array:
	# profil superellipse fermé : [positions, normales]
	var pos := PackedVector2Array()
	var nor := PackedVector2Array()
	for j in n + 1:
		var a := TAU * float(j) / float(n)
		var c := cos(a)
		var s := sin(a)
		var x := signf(c) * pow(absf(c), 2.0 / p)
		var y := signf(s) * pow(absf(s), 2.0 / p)
		pos.append(Vector2(x, y))
		var nx := signf(x) * pow(absf(x), p - 1.0)
		var ny := signf(y) * pow(absf(y), p - 1.0)
		nor.append(Vector2(nx, ny).normalized())
	return [pos, nor]

static func _bez(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / float(n)
		var u := 1.0 - t
		out.append(u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3)
	return out

static func _herm(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, n: int, skip_first := false) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		if skip_first and i == 0:
			continue
		var t := float(i) / float(n)
		var t2 := t * t
		var t3 := t2 * t
		out.append((2.0 * t3 - 3.0 * t2 + 1.0) * p0 + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * p1 + (t3 - t2) * m1)
	return out

static func _line(a: Vector3, b: Vector3, n := 2) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		out.append(a.lerp(b, float(i) / float(n)))
	return out

static func _tr(b: Basis, o: Vector3, pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in pts:
		out.append(o + b * p)
	return out

static func _tangent_dir(p: Vector3, c: Vector3, r: float, left: bool) -> Vector3:
	# direction de la tangente menée de p au cercle (c, r) dans le plan XY, côté gauche ou droit du cercle
	var v := c - p
	var l := maxf(v.length(), r * 1.05)
	var a := asin(clampf(r / l, 0.0, 0.95))
	var u := v / v.length()
	var sgn := -1.0 if left else 1.0
	return Vector3(u.x * cos(a * sgn) - u.y * sin(a * sgn), u.x * sin(a * sgn) + u.y * cos(a * sgn), 0.0)

static func _fillet(s: Vector3, e: Vector3, c: Vector3, r: float) -> PackedVector3Array:
	var d1 := _tangent_dir(s, c, r, true)
	var d2 := _tangent_dir(e, c, r, false)
	var t1 := s + d1 * sqrt(maxf(s.distance_squared_to(c) - r * r, 0.0))
	var t2 := e + d2 * sqrt(maxf(e.distance_squared_to(c) - r * r, 0.0))
	var a1 := atan2(t1.y - c.y, t1.x - c.x)
	var a2 := atan2(t2.y - c.y, t2.x - c.x)
	if a1 > 0.0:
		a1 -= TAU          # côté gauche : entre -270 et -90 degrés
	if a2 > 0.0:
		a2 -= TAU
	if a1 > -PI * 0.5:
		a1 -= TAU
	if a2 < -PI * 0.5:
		a2 += TAU          # côté droit : entre -90 et +90 degrés
	var out := PackedVector3Array([s])
	for i in 25:
		var a := lerpf(a1, a2, float(i) / 24.0)
		out.append(c + Vector3(cos(a), sin(a), 0.0) * r)
	out.append(e)
	return out

static func _resample(pts: PackedVector3Array, n: int) -> PackedVector3Array:
	var acc := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		acc.append(acc[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := acc[acc.size() - 1]
	var out := PackedVector3Array()
	var j := 0
	for i in n:
		var t := total * float(i) / float(n - 1)
		while j < pts.size() - 2 and acc[j + 1] < t:
			j += 1
		var seg := maxf(acc[j + 1] - acc[j], 1e-9)
		out.append(pts[j].lerp(pts[j + 1], clampf((t - acc[j]) / seg, 0.0, 1.0)))
	return out

static func _const(x: float, y: float) -> Callable:
	return func(_t: float) -> Vector2: return Vector2(x, y)

# ---------------------------------------------------------------- bout complet

## Matières du bout, partagées entre tous les bouts de mêmes couleurs (une seule série par couleur et par côté).
static var _mat_sets := {}

static func materials(opts := {}) -> Dictionary:
	var o := DEFAULTS.duplicate()
	o.merge(opts, true)
	var col: Color = o["col"]
	var tube_col: Color = o["tube"]
	var web_col: Color = o["web"]
	var side: float = o["side"]
	var key := "%s|%s|%s|%s|%d|%d" % [col.to_html(), tube_col.to_html(), web_col.to_html(), (o["pull"] as Color).to_html(), int(signf(side)), int(bool(o["logo"]))]
	if _mat_sets.has(key):
		return _mat_sets[key]
	var thread := Color(0.55, 0.56, 0.6)
	var dark := Color(0.075, 0.08, 0.09)
	# grain des PBR grossi le 21 déc. à la demande de remi (échelles UV x 0,42)
	var mats := {
		"tube": _mat("plastic", tube_col, {"uv_scale_u": 0.42, "uv_scale_v": 5.88, "normal_k": 1.0, "contrast": 0.75, "rough_mul": 1.0, "rough_add": 0.05, "clear": 0.10}),
		"sleeve": _mat("plastic", dark, {"uv_scale_u": 0.63, "uv_scale_v": 9.24, "normal_k": 0.8, "rough_mul": 0.85, "contrast": 0.8}),
		"accent": _mat("plastic", col, {"uv_scale_u": 0.63, "uv_scale_v": 9.24, "normal_k": 0.6, "rough_mul": 0.8, "contrast": 0.4}),
		"neo": _mat("neo", Color(0.05, 0.052, 0.058), {"uv_scale_u": 0.67, "uv_scale_v": 6.72, "normal_k": 1.1, "contrast": 0.9}),
		"velcro": _mat("velcro", Color(0.16, 0.165, 0.18), {"uv_scale_u": 0.59, "uv_scale_v": 8.40, "normal_k": 1.4}),
		"panel": _mat("tab", col, {"stitch": 1.0, "stitch_col": col.lightened(0.55), "stitch_off": 0.092, "uv_scale_u": 0.67, "uv_scale_v": 7.56, "normal_k": 1.0, "contrast": 0.7,
			"logo_on": 1.0 if o["logo"] else 0.0, "logo_tex": _tex("logo_shotsail"), "logo_flip_u": 1.0 if side > 0.0 else 0.0, "logo_flip_v": 1.0}),
		"tab": _mat("tab", web_col.lightened(0.04), {"stitch": 1.0, "stitch_col": thread, "stitch_off": 0.07, "uv_scale_u": 0.67, "uv_scale_v": 7.56, "normal_k": 1.1, "contrast": 0.9}),
		"pull": _mat("web", o["pull"], {"stitch": 0.0, "uv_scale_u": 0.59, "uv_scale_v": 10.5, "normal_k": 1.1, "contrast": 0.8,
			"logo_tex": _tex("logo_shotsail"), "logo_rep": 0.128 if o["logo"] else 0.0, "logo_w": 0.086, "logo_fill": 0.86, "logo_col": Color(0.08, 0.09, 0.11), "logo_flip_v": 1.0 if side > 0.0 else 0.0}),
		"fabtube": _mat("web", tube_col.darkened(0.06), {"stitch": 1.0, "stitch_col": tube_col.lightened(0.5), "stitch_off": 0.085, "uv_scale_u": 0.59, "uv_scale_v": 10.5, "normal_k": 1.1, "contrast": 0.7}),
		"steel": _mat("steel", Color(0.60, 0.61, 0.64), {"uv_scale_u": 0.84, "uv_scale_v": 12.60, "metal": 0.88, "normal_k": 0.5, "rough_mul": 0.75, "contrast": 0.5}),
	}
	# queue de sangle : mêmes matières, avec le flottement au vent
	for pair in [["tail", "pull"], ["tailtab", "tab"]]:
		var m: ShaderMaterial = (mats[pair[1]] as ShaderMaterial).duplicate()
		m.set_shader_parameter("sway", 1.0)
		mats[pair[0]] = m
	_mat_sets[key] = mats
	return mats


## Pièces vues seulement de près (LOD) et pièces qui projettent une ombre.
const DETAIL := ["steel", "velcro", "tab", "tailtab", "accent", "body", "webtick", "web", "rope", "handle"]
const LOD_NEAR := 14.0
const LOD_FAR := 45.0

static var _mesh_sets := {}
static var _mesh_order: Array[String] = []
static var _pending := {}
const MESH_CACHE_MAX := 96

## Maillages du bout (nom de matière -> ArrayMesh) + "_meta" {hook, handle, pivot, depth, tail_len}.
## Mis en cache par forme arrondie (depth au pas de 2 cm, taut 1/4) et partagés entre tous les gréements :
## sail_rig ajuste l'écart restant avec la base du nœud (échelle et cisaillement), sans refaire de maillage.
static func _norm(opts: Dictionary) -> Dictionary:
	var o := DEFAULTS.duplicate()
	o.merge(opts, true)
	o["depth"] = snappedf(clampf(o["depth"], 0.22, 0.75), 0.02)
	o["hook_x"] = snappedf(o["hook_x"], 0.006)
	o["taut"] = snappedf(clampf(o["taut"], 0.0, 1.0), 0.25)
	o["spread"] = snappedf(o["spread"], 0.002)
	o["boom_r"] = snappedf(o["boom_r"], 0.0005)
	o["_key"] = "%.3f|%.3f|%.3f|%.3f|%.4f|%d" % [o["depth"], o["hook_x"], o["taut"], o["spread"], o["boom_r"], int(signf(o["side"]))]
	return o


static func _store(key: String, ms: Dictionary) -> void:
	_pending.erase(key)
	if _mesh_sets.has(key):
		return
	_mesh_sets[key] = ms
	_mesh_order.append(key)
	if _mesh_order.size() > MESH_CACHE_MAX:
		_mesh_sets.erase(_mesh_order.pop_front())


## Construction immédiate (à la création du gréement, pendant le chargement).
static func meshes(opts := {}) -> Dictionary:
	var o := _norm(opts)
	var key: String = o["_key"]
	if not _mesh_sets.has(key):
		_store(key, _build_meshes(o))
	return _mesh_sets[key]


## En jeu : rend {} si la forme n'est pas encore prête et la construit dans un thread (aucun à-coup),
## l'appelant garde alors sa forme actuelle.
static func meshes_ready(opts := {}) -> Dictionary:
	var o := _norm(opts)
	var key: String = o["_key"]
	if _mesh_sets.has(key):
		return _mesh_sets[key]
	if not _pending.has(key):
		_pending[key] = true
		WorkerThreadPool.add_task(_build_task.bind(key, o))
	return {}


static func _build_task(key: String, o: Dictionary) -> void:
	var ms := _build_meshes(o)
	_store.call_deferred(key, ms)


## Règle un MeshInstance3D du bout : distance d'affichage, ombre.
static func setup_instance(mi: MeshInstance3D, nm: String) -> void:
	mi.visibility_range_end = LOD_NEAR if nm in DETAIL else LOD_FAR
	mi.visibility_range_end_margin = 2.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if nm == "tube" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func build(opts := {}) -> Node3D:
	var o := DEFAULTS.duplicate()
	o.merge(opts, true)
	var mats: Dictionary = materials(o)
	var ms := _build_meshes(o)
	var root := Node3D.new()
	root.name = "HarnessLine"
	for k in ms:
		if k == "_meta":
			continue
		var mi := MeshInstance3D.new()
		mi.name = k
		mi.mesh = ms[k]
		mi.material_override = mats[k]
		if k.begins_with("tail"):
			mi.set_instance_shader_parameter("tail_pivot", Vector4(ms["_meta"]["pivot"].x, ms["_meta"]["pivot"].y, ms["_meta"]["pivot"].z, 0.0))
		root.add_child(mi)
	root.set_meta("hook_point", ms["_meta"]["hook"])
	root.set_meta("handle_point", ms["_meta"]["handle"])
	root.set_meta("depth", ms["_meta"]["depth"])
	return root


const MAT_NAMES := ["tube", "sleeve", "accent", "neo", "velcro", "panel", "tab", "pull", "fabtube", "steel", "tail", "tailtab"]

static func _build_meshes(o: Dictionary) -> Dictionary:
	var D: float = clampf(o["depth"], 0.22, 0.75)
	var sp: float = o["spread"]
	var side: float = o["side"]
	var br: float = o["boom_r"]
	var taut: float = clampf(o["taut"], 0.0, 1.0)

	var mb := {}
	for k in MAT_NAMES:
		var b := MB.new()
		b.zs = side
		mb[k] = b

	var circ := _super(14, 2.0)
	var rrect := _super(20, 6.0)
	var rsoft := _super(20, 3.5)
	var Z := Vector3(0, 0, 1)
	var rb := br + 0.0030
	var xf := -sp * 0.5
	var xr := sp * 0.5
	var M := Vector3(clampf(o["hook_x"], -sp * 0.45, sp * 0.45), -D, 0.0)

	# ---------- attaches sur le wishbone (fixes) : néoprène, velcro, panneau de couleur avec la marque
	for xa in [xf, xr]:
		var arc := PackedVector3Array()
		var a0 := deg_to_rad(-72.0)
		for i in 41:
			var a := lerpf(a0, deg_to_rad(250.0), float(i) / 40.0)
			arc.append(Vector3(xa, rb * sin(a), rb * cos(a)))
		mb["neo"].sweep(arc, rsoft[0], rsoft[1], _const(0.030, 0.0030), Vector3(0, sin(a0), cos(a0)), false)
		var arc2 := PackedVector3Array()
		for i in 13:
			var a := lerpf(deg_to_rad(205.0), deg_to_rad(262.0), float(i) / 12.0)
			arc2.append(Vector3(xa, (rb + 0.0043) * sin(a), (rb + 0.0043) * cos(a)))
		mb["velcro"].sweep(arc2, rrect[0], rrect[1], _const(0.0295, 0.0013), Vector3(0, sin(deg_to_rad(205.0)), cos(deg_to_rad(205.0))), true)
		var arc3 := PackedVector3Array()
		for i in 25:
			var a := lerpf(deg_to_rad(-42.0), deg_to_rad(42.0), float(i) / 24.0) + deg_to_rad(8.0)
			arc3.append(Vector3(xa, (rb + 0.0045) * sin(a), (rb + 0.0045) * cos(a)))
		mb["panel"].sweep(arc3, rrect[0], rrect[1], _const(0.0240, 0.0015), Vector3(0, sin(deg_to_rad(-34.0)), cos(deg_to_rad(-34.0))), true)

	# ---------- les deux brins : repère local par brin (le brin s'aligne vers le crochet quand le bout est tendu)
	# Brin avant : pas de sangle, un fourreau de tissu de la couleur de la gaine.
	# Brin arrière : languette, boucle à came métal, sangle de serrage claire, manchon moulé.
	var Lf := clampf(0.38 * D - 0.035, 0.085, 0.15)          # longueur du fourreau tissu avant
	var Lr := clampf(0.03 + 0.36 * D - rb, 0.125, 0.21)      # fin de la sangle de serrage arrière
	var ends := []
	for is_front in [true, false]:
		var xa: float = xf if is_front else xr
		var piv := Vector3(xa, -rb + 0.0006, 0.0)
		var dn := Vector3(0, -1, 0)
		var d := dn.lerp(_tangent_dir(piv, M + Vector3(0, HOOK_R, 0), HOOK_R, is_front), taut).normalized()
		var bs := Basis((-d).cross(Z).normalized(), -d, Z)
		if is_front:
			# simple bout de sangle de la couleur de la gaine, cousu sur le haut de la gaine :
			# une épaisseur sous l'attache, puis deux épaisseurs qui prennent la gaine en sandwich
			var zt := RTUBE + 0.0018
			var split := -(Lf - 0.060)
			for sg in [1.0, -1.0]:
				var lay := PackedVector3Array()
				if sg > 0.0:
					lay.append_array(_line(Vector3(0, 0, 0), Vector3(0, split, 0.0), 6))
				else:
					lay.append(Vector3(0, split + 0.012, -0.0016))
					lay.append(Vector3(0, split, -0.0018))
				for i in range(1, 9):
					var t := float(i) / 8.0
					lay.append(Vector3(0, split - 0.018 * t, sg * lerpf(0.0018, zt, smoothstep(0.0, 1.0, t))))
				lay.append_array(_line(Vector3(0, split - 0.022, sg * zt), Vector3(0, -Lf, sg * zt), 6))
				mb["fabtube"].sweep(_tr(bs, piv, lay), rrect[0], rrect[1], _const(0.0150, 0.0016), Z, true)
				# points d'arrêt (surpiqûres en travers) au-dessus de la gaine
				for yy in [split - 0.004, split + 0.006]:
					if sg > 0.0:
						mb["tab"].sweep(_tr(bs, piv, _line(Vector3(-0.0130, yy, 0.0019), Vector3(0.0130, yy, 0.0019), 2)), rrect[0], rrect[1], _const(0.0014, 0.0004), Z, true)
			ends.append([piv + bs * Vector3(0, -Lf + 0.004, 0), d])
		else:
			# languette tissu renforcé
			var tab_path := _bez(Vector3(0, 0, 0), Vector3(0, -0.02, 0.001), Vector3(0, -0.04, 0.002), Vector3(0, -0.062, 0.0015), 10)
			mb["tab"].sweep(_tr(bs, piv, tab_path), rrect[0], rrect[1], _const(0.0195, 0.0024), Z, true)
			# boucle à came métal, tenue par la languette : flasques, barres, axe, levier cintré
			var by := -0.076
			for sx in [-0.0168, 0.0168]:
				var fl := _line(Vector3(sx, by + 0.0165, 0.0046), Vector3(sx, by - 0.0165, 0.0046), 4)
				mb["steel"].sweep(_tr(bs, piv, fl), rrect[0], rrect[1], func(t: float) -> Vector2:
					return Vector2(0.0011, 0.0040 + 0.0024 * sin(clampf((t - 0.15) / 0.5, 0.0, 1.0) * PI)), Z, true)
			for yy in [by + 0.0150, by - 0.0150]:
				var bar := _line(Vector3(-0.0168, yy, 0.0030), Vector3(0.0168, yy, 0.0030), 2)
				mb["steel"].sweep(_tr(bs, piv, bar), circ[0], circ[1], _const(0.0019, 0.0019), Z, true)
			var pin := _line(Vector3(-0.0183, by + 0.0050, 0.0086), Vector3(0.0183, by + 0.0050, 0.0086), 2)
			mb["steel"].sweep(_tr(bs, piv, pin), circ[0], circ[1], _const(0.0018, 0.0018), Z, true)
			var lev := _bez(Vector3(0, by + 0.0085, 0.0084), Vector3(0, by + 0.0010, 0.0108), Vector3(0, by - 0.0130, 0.0078), Vector3(0, by - 0.0245, 0.0122), 10)
			mb["steel"].sweep(_tr(bs, piv, lev), rrect[0], rrect[1], func(t: float) -> Vector2:
				return Vector2(0.0147 - 0.0010 * t, 0.0012), Z, true)
			# sangle de serrage claire : de la boucle jusqu'au manchon
			var wr := _line(Vector3(0, by + 0.010, 0.0), Vector3(0, -(Lr - 0.014), 0.0), 12)
			mb["pull"].sweep(_tr(bs, piv, wr), rrect[0], rrect[1], _const(0.0150, 0.0016), Z, true)
			# manchon moulé : plat en haut (la sangle y entre), rond en bas, nervures et bague couleur
			var s_top := -(Lr - 0.024)
			var s_len := 0.066
			mb["sleeve"].sweep(_tr(bs, piv, _line(Vector3(0, s_top, 0), Vector3(0, s_top - s_len, 0), 72)), rsoft[0], rsoft[1], func(t: float) -> Vector2:
				var k := smoothstep(0.05, 0.50, t)
				var rib := 0.0007 * maxf(0.0, sin((t - 0.55) * TAU * 7.5)) * smoothstep(0.52, 0.58, t) * (1.0 - smoothstep(0.90, 0.95, t))
				var endk := 1.0 - 0.10 * smoothstep(0.93, 1.0, t)
				return Vector2(lerpf(0.0176, 0.0138, k) + rib, lerpf(0.0060, 0.0138, k) + rib) * endk, Z, true)
			var ry := s_top - s_len * 0.49
			mb["accent"].sweep(_tr(bs, piv, _line(Vector3(0, ry, 0), Vector3(0, ry - 0.0045, 0), 2)), rsoft[0], rsoft[1], _const(0.0145, 0.0145), Z, true)
			ends.append([piv + bs * Vector3(0, s_top - s_len + 0.006, 0), d])
			# départ de la queue de sangle : sous le levier de la boucle
			ends.append(piv + bs * Vector3(0, by - 0.012, 0.0040))

	# ---------- gaine caoutchouc : U arrondi au repos, V à fond arrondi quand le crochet tire
	var S: Vector3 = ends[0][0]
	var dS: Vector3 = ends[0][1]
	var E: Vector3 = ends[1][0]
	var dE: Vector3 = ends[1][1]
	var dxS := absf(M.x - S.x)
	var dxE := absf(E.x - M.x)
	var NP := 60
	# forme au repos : U qui pend (Hermite)
	var out_k := 0.20
	var rel := _herm(S, (dS + Vector3(-out_k, 0, 0)) * 1.55 * (S.y - M.y), M, Vector3(dxS * 1.7, 0, 0), 26)
	rel.append_array(_herm(M, Vector3(dxE * 1.7, 0, 0), E, (-dE + Vector3(-out_k, 0, 0)) * 1.55 * (E.y - M.y), 26, true))
	rel = _resample(rel, NP)
	# forme tendue : deux brins droits tangents à un arc de cercle autour du crochet (pas de retour, pas de pointe)
	var tau := _fillet(S, E, M + Vector3(0, HOOK_R, 0), HOOK_R)
	tau = _resample(tau, NP)
	var tpath := PackedVector3Array([S - dS * 0.036])
	for i in NP:
		tpath.append(rel[i].lerp(tau[i], taut))
	tpath.append(E - dE * 0.020)
	var rtube := RTUBE
	mb["tube"].sweep(tpath, circ[0], circ[1], _const(rtube, rtube), Z, true)

	# ---------- queue de la sangle de serrage : courte, pend à la verticale, bout replié et cousu (pas de poignée)
	var Lc := clampf(0.66 - D * 0.60, 0.30, 0.48)
	var c0: Vector3 = ends[2]
	var c3 := c0 + Vector3(0.004, -Lc, 0.0150)
	var cpath := _bez(c0, c0 + Vector3(0.0, -0.018, 0.022), c3 + Vector3(-0.002, 0.5 * Lc, 0.004), c3, 22)
	mb["tail"].sweep(cpath, rrect[0], rrect[1], _const(0.0145, 0.0014), Z, true)
	# pliure : le bout revient sur lui-même sur 2,4 cm, bourrelet du pli en bas et point d'arrêt cousu
	var fold := PackedVector3Array()
	for i in 9:
		var a := PI * float(i) / 8.0
		fold.append(c3 + Vector3(0, -0.0034 * sin(a), 0.0034 - 0.0034 * cos(a)))
	fold.append_array(_line(c3 + Vector3(0, 0.004, 0.0066), c3 + Vector3(0, 0.034, 0.0036), 6))
	mb["tail"].sweep(fold, rrect[0], rrect[1], _const(0.0145, 0.0014), Z, true)
	mb["tailtab"].sweep(_line(c3 + Vector3(-0.0128, 0.028, 0.0057), c3 + Vector3(0.0128, 0.028, 0.0057), 2), rrect[0], rrect[1], _const(0.0016, 0.0004), Z, true)
	mb["tailtab"].sweep(_line(c3 + Vector3(-0.0128, 0.016, 0.0069), c3 + Vector3(0.0128, 0.016, 0.0069), 2), rrect[0], rrect[1], _const(0.0016, 0.0004), Z, true)
	var hc := c3
	var hh := 0.0

	var out := {}
	for k in MAT_NAMES:
		var am: ArrayMesh = mb[k].array_mesh()
		if am != null:
			out[k] = am
	# repères pour l'intégration : bas de la boucle (crochet du harnais), bout de la queue (main arrière),
	# départ de la queue (pivot du flottement au vent)
	out["_meta"] = {"hook": Vector3(M.x, M.y, 0.0), "handle": Vector3(hc.x, hc.y - hh, hc.z * side),
		"pivot": Vector3(c0.x, c0.y, c0.z * side), "depth": D, "tail_len": Lc}
	return out
