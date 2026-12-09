class_name Gear
extends RefCounted
## Matériel de slalom généré par code (aucun asset) : planche 233 × 66 cm (~100 L, esprit
## Falcon Slalom), aileron Tuttle de 44 cm, quatre straps, pied de mât à cardan, pad EVA.
## Repère planche : origine au centre de la planche, sous la coque. Avant = -Z, tribord = +X.
## Les utilitaires `loft` et `sweep` servent aussi à SailRig et à Rider.

const LENGTH := 2.33
const HALF_L := 1.165
const HALF_W := 0.33
const TAIL_HALF_W := 0.215
const FIN_DEPTH := 0.44

## Pied de mât (dessus du pont, axe du cardan), à 1,30 m du tableau arrière.
const MAST_FOOT := Vector3(0.0, 0.115, -0.135)
## Rail de pied de mât (course de 24 cm) : MAST_FOOT est au milieu.
const MAST_TRACK_BACK := Vector3(0.0, 0.115, -0.015)
const MAST_TRACK_FRONT := Vector3(0.0, 0.115, -0.255)
## Centre des straps tribord, à la surface du pad (bâbord : x opposé).
## Avant à 80 cm du tableau, arrière à 30 cm, collé au rail.
const STRAP_FRONT := Vector3(0.15, 0.115, 0.36)
const STRAP_BACK := Vector3(0.215, 0.078, 0.86)
## Appuis hors straps (allure lente, tribord) : pied avant juste derrière le pied de mât.
const FOOT_FRONT_SLOW := Vector3(0.07, 0.12, 0.04)
const FOOT_BACK_SLOW := Vector3(0.06, 0.108, 0.58)

## Pad EVA (paramètre t de 0 au nez à 1 au tableau, u = |x| / demi-largeur).
const PAD_T0 := 0.50
const PAD_T1 := 0.975
const PAD_U := 0.80
const PAD_H := 0.006

## Demi-profil de la coque (u = x / demi-largeur, v = hauteur / épaisseur),
## du milieu du pont jusqu'au milieu de la carène en passant par le rail.
const HULL_PROF := [
	Vector2(0.0, 1.0), Vector2(0.2, 0.992), Vector2(0.4, 0.968), Vector2(0.58, 0.933),
	Vector2(0.72, 0.896), Vector2(0.82, 0.866), Vector2(0.91, 0.80), Vector2(0.97, 0.68),
	Vector2(1.0, 0.45), Vector2(0.99, 0.22), Vector2(0.965, 0.07), Vector2(0.9, 0.0),
	Vector2(0.65, 0.0), Vector2(0.35, 0.0), Vector2(0.0, 0.0),
]
const DECK_K := 8   # quads 0..7 : pont + haut du rail (carbone)
const EDGE_K := 10  # arête vive de la carène

## Modèles de planche : "slalom" (233 × 66 cm, ~100 L) et "rocket" (« BABou rocket »,
## 228 × 72 cm, ~106 L, nez arrondi, arrière carré à pans coupés, déjauge plus tôt).
const BOARD_MODELS := ["slalom", "rocket"]
const ROCKET_LENGTH := 2.28
const ROCKET_HALF_W := 0.36
const ROCKET_TAIL_HALF_W := 0.25

static var _carbon_tex: ImageTexture
static var _pad_tex: ImageTexture

## Forme active (fixée par build_board ; deck_y & co. suivent la dernière planche construite).
static var _rocket := false
static var _len := LENGTH
static var _hl := HALF_L


## Fiche du modèle, pour l'interface et la physique (multiplicateurs autour de 1).
## plane_on_mult : seuil de vent de déjauge ; speed_mult : vitesse de pointe ;
## drag_mult : traînée planante ; volume_l : flottabilité.
static func board_specs(model: String) -> Dictionary:
	if model == "rocket":
		return {"model": "rocket", "name": "BABou rocket", "pro": true, "length_cm": 228,
				"width_cm": 72, "volume_l": 108.0, "plane_on_mult": 0.86, "speed_mult": 1.05,
				"drag_mult": 0.93}
	return {"model": "slalom", "name": "Slalom 100", "pro": false, "length_cm": 233,
			"width_cm": 66, "volume_l": 100.0, "plane_on_mult": 1.0, "speed_mult": 1.0,
			"drag_mult": 1.0}


static func _set_model(model: String) -> void:
	_rocket = model == "rocket"
	_len = ROCKET_LENGTH if _rocket else LENGTH
	_hl = _len * 0.5


# ---------------------------------------------------------------------------
# Forme de la planche
# ---------------------------------------------------------------------------

static func station_t(z: float) -> float:
	return clampf((z + _hl) / _len, 0.0, 1.0)


## Demi-largeur au paramètre t (0 = nez, 1 = tableau).
## Slalom : nez pointu, maître-bau à 56 %, arrière carré avec découpes dans les 3 derniers cm.
## Rocket : nez rond en ogive, maître-bau à 57 %, large et trapue, arrière carré à pans coupés.
static func half_width_t(t: float) -> float:
	var w: float
	if _rocket:
		if t < 0.57:
			w = ROCKET_HALF_W * pow(sin(t / 0.57 * PI * 0.5), 0.5)
		else:
			w = lerpf(ROCKET_HALF_W, ROCKET_TAIL_HALF_W, pow((t - 0.57) / 0.43, 1.45))
		# Pans coupés aux coins du tableau (≈ 3 cm à 45°) puis petite encoche.
		if t > 0.975:
			w = minf(w, ROCKET_TAIL_HALF_W - (t - 0.975) / 0.025 * 0.055)
		return maxf(w, 0.003)
	if t < 0.56:
		w = HALF_W * pow(sin(t / 0.56 * PI * 0.5), 0.72)
	else:
		w = lerpf(HALF_W, TAIL_HALF_W, pow((t - 0.56) / 0.44, 1.7))
	if t > 0.987:
		w = minf(w, 0.165)
	return maxf(w, 0.003)


## Hauteur du dessous : rocker plat, un peu de scoop au nez.
static func bottom_t(t: float) -> float:
	var k := maxf(0.0, (0.27 - t) / 0.27)
	return 0.085 * k * k


## Épaisseur au centre : fine au nez, 11 cm au pied de mât, 6,5 cm au tableau.
static func thick_t(t: float) -> float:
	return 0.028 + 0.087 * smoothstep(0.0, 0.38, t) - 0.045 * smoothstep(0.62, 1.0, t)


## Hauteur du pont (sans pad) en un point du plan de la planche.
static func deck_y(x: float, z: float) -> float:
	var t := station_t(z)
	var u := clampf(absf(x) / half_width_t(t), 0.0, 0.82)
	return bottom_t(t) + thick_t(t) * (1.0 - 0.2 * u * u)


## Normale du pont (bombé) en un point.
static func deck_normal(x: float, z: float) -> Vector3:
	var e := 0.01
	var dx := (deck_y(x + e, z) - deck_y(x - e, z)) / (2.0 * e)
	var dz := (deck_y(x, z + e) - deck_y(x, z - e)) / (2.0 * e)
	return Vector3(-dx, 1.0, -dz).normalized()


# ---------------------------------------------------------------------------
# Planche complète
# ---------------------------------------------------------------------------

static func build_board(accent: Color, fin_cm: float = 44.0, model: String = "slalom") -> Node3D:
	_set_model(model)
	var root := Node3D.new()
	root.name = "Board"
	var mesh := ArrayMesh.new()
	if _rocket:
		accent = ROCKET_TURQ

	var st_deck := SurfaceTool.new()
	var st_bot := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bot.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hull(st_deck, st_bot)
	_commit(st_deck, mesh, _rocket_deck_material() if _rocket else _deck_material(accent))
	_commit(st_bot, mesh, _bottom_material())

	var st_pad := SurfaceTool.new()
	st_pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	if _rocket:
		# Deux grands pads autour du rail de mât et des straps avant, deux petits à l'arrière
		# (le centre arrière reste libre pour la position de strap centrale).
		for sgn: float in [1.0, -1.0]:
			_build_pad(st_pad, 0.335, 0.735, 0.06 * sgn, 0.86 * sgn)
			_build_pad(st_pad, 0.79, 0.972, 0.24 * sgn, 0.84 * sgn)
	else:
		_build_pad(st_pad, PAD_T0, PAD_T1, -PAD_U, PAD_U)
	_commit(st_pad, mesh, _pad_material(accent))

	var st_fin := SurfaceTool.new()
	st_fin.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_fin(st_fin, fin_cm)
	var fin_mat := StandardMaterial3D.new()
	fin_mat.albedo_color = Color(0.045, 0.045, 0.05)
	fin_mat.roughness = 0.22
	fin_mat.metallic_specular = 0.6
	_commit(st_fin, mesh, fin_mat)

	var st_hw := SurfaceTool.new()
	st_hw.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hardware(st_hw, accent)
	var hw_mat := StandardMaterial3D.new()
	hw_mat.vertex_color_use_as_albedo = true
	hw_mat.roughness = 0.6
	_commit(st_hw, mesh, hw_mat)

	var mi := MeshInstance3D.new()
	mi.name = "Hull"
	mi.mesh = mesh
	root.add_child(mi)
	return root


static func _commit(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
	st.generate_normals()
	st.index()
	st.set_material(mat)
	st.commit(mesh)


static func _stations() -> PackedFloat32Array:
	var ts := PackedFloat32Array()
	var n := 64
	for i in n + 1:
		ts.append(float(i) / float(n))
	for extra: float in [0.004, 0.011, 0.024, 0.975, 0.986, 0.988, 0.995]:
		ts.append(extra)
	ts.sort()
	return ts


static func _mx(v: Vector3, sgn: float) -> Vector3:
	return Vector3(v.x * sgn, v.y, v.z)


static func _hv(st: SurfaceTool, v: Vector3, t: float, w: float) -> void:
	st.set_uv(Vector2(0.5 + 0.5 * v.x / w, t))
	st.set_uv2(Vector2(v.x, v.z) * 5.0)
	st.add_vertex(v)


static func _build_hull(st_deck: SurfaceTool, st_bot: SurfaceTool) -> void:
	var ts := _stations()
	var np := HULL_PROF.size()
	var rings: Array[PackedVector3Array] = []
	for t in ts:
		var w := half_width_t(t)
		var b := bottom_t(t)
		var th := thick_t(t)
		var z := -_hl + t * _len
		var ring := PackedVector3Array()
		for pv: Vector2 in HULL_PROF:
			ring.append(Vector3(pv.x * w, b + pv.y * th, z))
		rings.append(ring)

	for i in ts.size() - 1:
		var t0 := ts[i]
		var t1 := ts[i + 1]
		var w0 := half_width_t(t0)
		var w1 := half_width_t(t1)
		var step := absf(w1 - w0) > 0.01
		var ra := rings[i]
		var rb := rings[i + 1]
		for k in np - 1:
			var st := st_deck if k < DECK_K else st_bot
			if step:
				st.set_smooth_group(-1)
			elif k >= EDGE_K:
				st.set_smooth_group(1)
			else:
				st.set_smooth_group(0)
			for sgn: float in [1.0, -1.0]:
				var a := _mx(ra[k], sgn)
				var b := _mx(ra[k + 1], sgn)
				var c := _mx(rb[k], sgn)
				var d := _mx(rb[k + 1], sgn)
				if sgn > 0.0:
					_hv(st, a, t0, w0); _hv(st, b, t0, w0); _hv(st, d, t1, w1)
					_hv(st, a, t0, w0); _hv(st, d, t1, w1); _hv(st, c, t1, w1)
				else:
					_hv(st, a, t0, w0); _hv(st, d, t1, w1); _hv(st, b, t0, w0)
					_hv(st, a, t0, w0); _hv(st, c, t1, w1); _hv(st, d, t1, w1)

	# Tableau arrière (plat) et pointe du nez.
	st_deck.set_smooth_group(-1)
	var last := ts.size() - 1
	var tail := rings[last]
	var wt := half_width_t(1.0)
	var ct := Vector3(0.0, bottom_t(1.0) + thick_t(1.0) * 0.5, _hl)
	var nose := rings[0]
	var wn := half_width_t(0.0)
	var cn := Vector3(0.0, bottom_t(0.0) + thick_t(0.0) * 0.5, -_hl)
	for k in np - 1:
		for sgn: float in [1.0, -1.0]:
			var p0 := _mx(tail[k], sgn)
			var p1 := _mx(tail[k + 1], sgn)
			if sgn > 0.0:
				_hv(st_deck, ct, 1.0, wt); _hv(st_deck, p0, 1.0, wt); _hv(st_deck, p1, 1.0, wt)
			else:
				_hv(st_deck, ct, 1.0, wt); _hv(st_deck, p1, 1.0, wt); _hv(st_deck, p0, 1.0, wt)
			var q0 := _mx(nose[k], sgn)
			var q1 := _mx(nose[k + 1], sgn)
			if sgn > 0.0:
				_hv(st_deck, cn, 0.0, wn); _hv(st_deck, q1, 0.0, wn); _hv(st_deck, q0, 0.0, wn)
			else:
				_hv(st_deck, cn, 0.0, wn); _hv(st_deck, q0, 0.0, wn); _hv(st_deck, q1, 0.0, wn)


## Pad EVA entre les stations t0..t1 et les fractions de demi-largeur u0..u1 (signées).
static func _build_pad(st: SurfaceTool, t0: float, t1: float, u0: float, u1: float) -> void:
	var ua := minf(u0, u1)
	var ub := maxf(u0, u1)
	var ni := maxi(8, int(round((t1 - t0) * 60.0)))
	var nk := maxi(4, int(round((ub - ua) * 9.0)))
	var grid := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in ni + 1:
		var t := lerpf(t0, t1, float(i) / ni)
		var z := -_hl + t * _len
		var w := half_width_t(t)
		for k in nk + 1:
			var x := lerpf(ua, ub, float(k) / nk) * w
			grid.append(Vector3(x, deck_y(x, z) + PAD_H, z))
			uvs.append(Vector2(float(k) / nk, float(i) / ni))
	var row := nk + 1
	st.set_smooth_group(0)
	for i in ni:
		for k in nk:
			var a := i * row + k
			var b := a + 1
			var c := a + row
			var d := c + 1
			for id in [a, b, d, a, d, c]:
				st.set_uv(uvs[id])
				st.add_vertex(grid[id])
	# Bords du pad (6 mm).
	st.set_smooth_group(-1)
	var drop := Vector3(0.0, PAD_H + 0.003, 0.0)
	for i in ni:
		var t_r0 := grid[i * row + nk]
		var t_r1 := grid[(i + 1) * row + nk]
		_wall(st, t_r1, t_r0, drop)
		var t_l0 := grid[i * row]
		var t_l1 := grid[(i + 1) * row]
		_wall(st, t_l0, t_l1, drop)
	for k in nk:
		var f0 := grid[k]
		var f1 := grid[k + 1]
		_wall(st, f1, f0, drop)
		var b0 := grid[ni * row + k]
		var b1 := grid[ni * row + k + 1]
		_wall(st, b0, b1, drop)


## Mur vertical sous l'arête p (gauche vue de l'extérieur) -> q (droite).
static func _wall(st: SurfaceTool, p: Vector3, q: Vector3, drop: Vector3) -> void:
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p)
	st.add_vertex(q)
	st.add_vertex(q - drop)
	st.add_vertex(p)
	st.add_vertex(q - drop)
	st.add_vertex(p - drop)


## Aileron Tuttle de slalom : 44 cm, corde 15,5 cm en pied, flèche marquée, profil fin.
## La taille (36 à 48 cm) met à l'échelle profondeur, cordes et flèche ; le pied reste dans le boîtier.
static func _build_fin(st: SurfaceTool, fin_cm: float) -> void:
	var depth := clampf(fin_cm, 20.0, 70.0) / 100.0
	var k := depth / FIN_DEPTH
	var kc := pow(k, 0.75)
	var fx := [0.0, 0.015, 0.05, 0.12, 0.25, 0.42, 0.6, 0.78, 0.92, 1.0]
	var rings: Array[PackedVector3Array] = []
	var n := 16
	for si in n + 1:
		var s := float(si) / n
		var y := 0.004 - depth * s
		var base_c := (0.155 - 0.09 * s) * kc
		var chord := maxf(base_c * sqrt(maxf(0.0, 1.0 - pow(s, 6.0))), 0.003)
		var le := 1.01 - 0.155 * kc + 0.215 * k * pow(s, 1.15) + (base_c - chord) * 0.35
		var tc := lerpf(0.095, 0.07, s)
		var ring := PackedVector3Array()
		for x: float in fx:
			ring.append(Vector3(_naca(x, tc) * chord, y, le + x * chord))
		for j in range(fx.size() - 2, 0, -1):
			var x: float = fx[j]
			ring.append(Vector3(-_naca(x, tc) * chord, y, le + x * chord))
		rings.append(ring)
	st.set_smooth_group(0)
	ring_strip(st, rings, true, true)


static func _naca(x: float, tc: float) -> float:
	return 5.0 * tc * (0.2969 * sqrt(x) - 0.126 * x - 0.3516 * x * x + 0.2843 * x * x * x - 0.1036 * x * x * x * x)


static func _build_hardware(st: SurfaceTool, accent: Color) -> void:
	var black := Color(0.035, 0.035, 0.04)
	var grey := Color(0.5, 0.52, 0.55)
	# Rail de pied de mât (encastré).
	st.set_smooth_group(-1)
	st.set_color(Color(0.03, 0.03, 0.035))
	var y0 := deck_y(0.0, -0.16) + 0.0015
	var z_f := MAST_TRACK_FRONT.z - 0.03
	var z_b := MAST_TRACK_BACK.z + 0.03
	var p00 := Vector3(-0.017, y0, z_f)
	var p01 := Vector3(0.017, y0, z_f)
	var p10 := Vector3(-0.017, y0, z_b)
	var p11 := Vector3(0.017, y0, z_b)
	st.add_vertex(p00); st.add_vertex(p01); st.add_vertex(p11)
	st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p10)

	# Pied de mât : embase, cardan caoutchouc, tête.
	var xf := Transform3D(Basis(), MAST_FOOT)
	st.set_smooth_group(0)
	loft(st, [Vector4(-0.004, 0.044, 0.044, 0.0), Vector4(0.01, 0.044, 0.044, 0.0),
			Vector4(0.016, 0.034, 0.034, 0.0)], 16, xf, func(_y: float, _a: float) -> Color: return grey,
			Callable(), true)
	loft(st, [Vector4(0.014, 0.02, 0.02, 0.0), Vector4(0.025, 0.025, 0.025, 0.0),
			Vector4(0.04, 0.022, 0.022, 0.0), Vector4(0.05, 0.016, 0.016, 0.0)], 12, xf,
			func(_y: float, _a: float) -> Color: return black, Callable(), true)

	# Straps : deux devant, deux derrière près des rails.
	for sgn: float in [1.0, -1.0]:
		var fpos := _mx(STRAP_FRONT, sgn)
		_strap(st, fpos, Vector3(0.85 * sgn, 0.0, -0.53), accent)
		var bpos := _mx(STRAP_BACK, sgn)
		_strap(st, bpos, Vector3(0.12 * sgn, 0.0, 1.0), accent)

	if _rocket:
		# Position de strap centrale arrière : deux paires d'inserts libres dans l'axe.
		for z: float in [0.80, 0.93]:
			for sx: float in [-0.075, 0.075]:
				var p := Vector3(sx, deck_y(sx, z), z)
				var xi := Transform3D(Basis(), p)
				loft(st, [Vector4(-0.002, 0.011, 0.011, 0.0), Vector4(0.0025, 0.009, 0.009, 0.0)],
						10, xi, func(_y: float, _a: float) -> Color: return grey, Callable(), true)


static func _strap(st: SurfaceTool, center: Vector3, span: Vector3, accent: Color) -> void:
	var n := deck_normal(center.x, center.z)
	var x := (span - n * span.dot(n)).normalized()
	var z := x.cross(n)
	var xf := Transform3D(Basis(x, n, z), Vector3(center.x, deck_y(center.x, center.z) + PAD_H - 0.002, center.z))
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var m := 16
	for i in m + 1:
		var th := PI * float(i) / m
		path.append(Vector3(-0.07 * cos(th), 0.004 + 0.07 * pow(sin(th), 0.8), 0.0))
		radii.append(Vector2(0.008, 0.027))
	var acc := accent
	var col := func(_i: int, a: float) -> Color:
		if cos(a) < -0.3:
			return Color(0.22, 0.22, 0.24)
		if absf(sin(a)) > 0.82:
			return acc
		return Color(0.04, 0.04, 0.045)
	sweep(st, path, radii, Vector3(0.0, 0.0, 1.0), 10, xf, col, true)
	# Vis d'ancrage.
	var grey := Color(0.55, 0.56, 0.58)
	for sx: float in [-0.07, 0.07]:
		var xs := Transform3D(xf.basis, xf * Vector3(sx, 0.0, 0.0))
		loft(st, [Vector4(-0.002, 0.016, 0.016, 0.0), Vector4(0.006, 0.014, 0.014, 0.0)], 10, xs,
				func(_y: float, _a: float) -> Color: return grey, Callable(), true)


# ---------------------------------------------------------------------------
# Utilitaires de maillage partagés
# ---------------------------------------------------------------------------

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Tube d'ellipses le long de +Y local. Chaque anneau : Vector4(y, rayon x, rayon z, décalage z).
## col.call(y, angle) -> Color ; rsc (optionnel) .call(y, angle) -> facteur de rayon.
## L'angle 0 est +X, PI/2 est +Z (arrière), -PI/2 est -Z (avant).
static func loft(st: SurfaceTool, rings: Array, segs: int, xf: Transform3D, col: Callable,
		rsc: Callable, caps: bool) -> void:
	var n := rings.size()
	var pts: Array[PackedVector3Array] = []
	for i in n:
		var r: Vector4 = rings[i]
		var ring := PackedVector3Array()
		ring.resize(segs + 1)
		for j in segs + 1:
			var a := TAU * float(j % segs) / float(segs)
			var k := 1.0
			if rsc.is_valid():
				k = float(rsc.call(r.x, a))
			ring[j] = xf * Vector3(cos(a) * r.y * k, r.x, sin(a) * r.z * k + r.w)
		pts.append(ring)
	for i in n - 1:
		var r0: Vector4 = rings[i]
		var r1: Vector4 = rings[i + 1]
		var ym := (r0.x + r1.x) * 0.5
		var ra := pts[i]
		var rb := pts[i + 1]
		for j in segs:
			var c: Color = col.call(ym, TAU * (float(j) + 0.5) / float(segs))
			st.set_color(c)
			_tri(st, rb[j + 1], rb[j], ra[j])
			_tri(st, rb[j + 1], ra[j], ra[j + 1])
	if caps and n > 1:
		var f: Vector4 = rings[0]
		var l: Vector4 = rings[n - 1]
		var c0 := xf * Vector3(0.0, f.x, f.w)
		var c1 := xf * Vector3(0.0, l.x, l.w)
		var ra := pts[0]
		var rb := pts[n - 1]
		for j in segs:
			var a := TAU * (float(j) + 0.5) / float(segs)
			var cf: Color = col.call(f.x, a)
			st.set_color(cf)
			_tri(st, c0, ra[j + 1], ra[j])
			var cl: Color = col.call(l.x, a)
			st.set_color(cl)
			_tri(st, c1, rb[j], rb[j + 1])


## Tube le long d'une courbe. radii[i] = (rayon selon N, rayon selon B), N = ref × T.
## col.call(index du point, angle) -> Color.
static func sweep(st: SurfaceTool, path: PackedVector3Array, radii: PackedVector2Array, ref: Vector3,
		segs: int, xf: Transform3D, col: Callable, caps: bool) -> void:
	var n := path.size()
	var pts: Array[PackedVector3Array] = []
	for i in n:
		var t := path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]
		t = t.normalized()
		var nn := ref.cross(t)
		if nn.length_squared() < 1e-8:
			nn = Vector3(0.0, 1.0, 0.0).cross(t)
			if nn.length_squared() < 1e-8:
				nn = Vector3(1.0, 0.0, 0.0)
		nn = nn.normalized()
		var bb := t.cross(nn)
		var r := radii[i]
		var ring := PackedVector3Array()
		ring.resize(segs + 1)
		for j in segs + 1:
			var a := TAU * float(j % segs) / float(segs)
			ring[j] = xf * (path[i] + nn * (cos(a) * r.x) + bb * (sin(a) * r.y))
		pts.append(ring)
	for i in n - 1:
		var ra := pts[i]
		var rb := pts[i + 1]
		for j in segs:
			var c: Color = col.call(i, TAU * (float(j) + 0.5) / float(segs))
			st.set_color(c)
			_tri(st, rb[j + 1], ra[j], rb[j])
			_tri(st, rb[j + 1], ra[j + 1], ra[j])
	if caps and n > 1:
		var c0 := xf * path[0]
		var c1 := xf * path[n - 1]
		var ra := pts[0]
		var rb := pts[n - 1]
		for j in segs:
			var cf: Color = col.call(0, 0.0)
			st.set_color(cf)
			_tri(st, c0, ra[j], ra[j + 1])
			var cl: Color = col.call(n - 1, 0.0)
			st.set_color(cl)
			_tri(st, c1, rb[j + 1], rb[j])


## Bande entre anneaux successifs de même taille (couleur courante du SurfaceTool).
## Même sens que `loft` quand les anneaux tournent de +X vers +Z et se suivent vers +Y ;
## `flip` inverse les faces.
static func ring_strip(st: SurfaceTool, rings: Array[PackedVector3Array], closed: bool, flip: bool) -> void:
	var m := rings[0].size()
	var cols := m if closed else m - 1
	for i in rings.size() - 1:
		var ra := rings[i]
		var rb := rings[i + 1]
		for j in cols:
			var j1 := (j + 1) % m
			if flip:
				_tri(st, rb[j1], ra[j], rb[j])
				_tri(st, rb[j1], ra[j1], ra[j])
			else:
				_tri(st, rb[j1], rb[j], ra[j])
				_tri(st, rb[j1], ra[j], ra[j1])


# ---------------------------------------------------------------------------
# Matériaux et textures procédurales
# ---------------------------------------------------------------------------

## Sergé de carbone 2/2 en niveaux de gris clairs (sert de détail multiplié).
static func carbon_texture() -> ImageTexture:
	if _carbon_tex != null:
		return _carbon_tex
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var tow := 8
	for y in s:
		for x in s:
			var cx := x / tow
			var cy := y / tow
			var horiz := posmod(cx - cy, 4) < 2
			var f := float(y % tow) + 0.5 if horiz else float(x % tow) + 0.5
			var shade := sin(PI * f / tow)
			var v := (0.6 + 0.32 * shade) if horiz else (0.52 + 0.3 * shade)
			img.set_pixel(x, y, Color(v, v, v * 1.02, 1.0))
	img.generate_mipmaps()
	_carbon_tex = ImageTexture.create_from_image(img)
	return _carbon_tex


static func _deck_material(accent: Color) -> StandardMaterial3D:
	var w := 64
	var h := 512
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var carbon := Color(0.12, 0.12, 0.13)
	var light := Color(0.75, 0.76, 0.78)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var a := absf((float(x) + 0.5) / w * 2.0 - 1.0)
			var c := carbon
			# Chevron d'accent vers le nez, doublé d'un filet clair.
			var chev := t - 0.10 * a
			if chev > 0.155 and chev < 0.2:
				c = accent
			elif chev > 0.207 and chev < 0.214:
				c = light
			# Filet d'accent le long des rails.
			if a > 0.855 and a < 0.885 and t > 0.12 and t < 0.97:
				c = accent
			# Ligne centrale fine à l'avant.
			if a < 0.015 and t > 0.03 and t < 0.15:
				c = light
			# Haut du rail plus sombre.
			if a > 0.93:
				c = c.darkened(0.25)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.detail_enabled = true
	m.detail_albedo = carbon_texture()
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.roughness = 0.28
	m.metallic_specular = 0.55
	m.clearcoat_enabled = true
	m.clearcoat = 0.6
	m.clearcoat_roughness = 0.15
	return m


## Police bitmap 5 × 7 pour le nom peint sur le pont (seulement les glyphes utiles).
const _GLYPHS := {
	"B": ["1111.", "1...1", "1...1", "1111.", "1...1", "1...1", "1111."],
	"A": [".111.", "1...1", "1...1", "11111", "1...1", "1...1", "1...1"],
	"o": [".....", ".....", ".111.", "1...1", "1...1", "1...1", ".111."],
	"u": [".....", ".....", "1...1", "1...1", "1...1", "1..11", ".11.1"],
	"r": [".....", ".....", "1.11.", "11..1", "1....", "1....", "1...."],
	"c": [".....", ".....", ".1111", "1....", "1....", "1....", ".1111"],
	"k": ["1....", "1....", "1..1.", "1.1..", "11...", "1.1..", "1..1."],
	"e": [".....", ".....", ".111.", "1...1", "11111", "1....", ".1111"],
	"t": [".1...", ".1...", "1111.", ".1...", ".1...", ".1..1", "..11."],
}
const ROCKET_TURQ := Color(0.38, 0.86, 0.84)
const ROCKET_NAME := "BABou rocket"


## Pont de la « BABou rocket » : nez lie-de-vin, bande diagonale bleu-violet au milieu,
## carbone à l'arrière, petit hexagone au nez et nom peint le long des deux rails avant.
static func _rocket_deck_material() -> StandardMaterial3D:
	var w := 128
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var wine := Color(0.36, 0.04, 0.1)
	var violet := Color(0.25, 0.2, 0.62)
	var carbon := Color(0.13, 0.13, 0.145)
	var light := Color(0.9, 0.92, 0.94)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var s := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(s)
			# Frontières diagonales (montent vers tribord-avant).
			var d := t + 0.11 * s
			var c := carbon
			if d < 0.31:
				c = wine.lerp(Color(0.5, 0.06, 0.14), clampf(1.0 - d / 0.31, 0.0, 1.0) * 0.5)
			elif d < 0.318:
				c = ROCKET_TURQ
			elif d < 0.335:
				c = wine.darkened(0.3)
			elif d < 0.52:
				c = violet.lerp(Color(0.18, 0.26, 0.72), (d - 0.335) / 0.185)
			elif d < 0.527:
				c = light
			# Filet turquoise le long des rails sur tout l'arrière.
			if a > 0.87 and a < 0.89 and t > 0.33 and t < 0.97:
				c = ROCKET_TURQ
			if a > 0.93:
				c = c.darkened(0.3)
			img.set_pixel(x, y, c)
	# Hexagone abstrait au nez (contour).
	var hc := Vector2(64.0, 0.06 * h)
	for y in range(int(hc.y) - 14, int(hc.y) + 15):
		for x in range(int(hc.x) - 14, int(hc.x) + 15):
			var q := Vector2(absf(x + 0.5 - hc.x), absf(y + 0.5 - hc.y))
			var hd := maxf(q.x * 0.866 + q.y * 0.5, q.y)
			if hd > 7.5 and hd < 10.5:
				img.set_pixel(x, y, ROCKET_TURQ)
			elif hd < 3.0:
				img.set_pixel(x, y, light)
	# Nom le long du rail tribord (haut des lettres vers le rail, lecture vers l'arrière),
	# recopié côté bâbord par rotation de 180°.
	var sv := 4       # pixels par colonne de glyphe, le long de la planche
	var su := 2       # pixels par ligne de glyphe, en travers
	var v0 := int(0.105 * h)
	var x_top := 108  # bord haut des lettres
	var n := ROCKET_NAME.length()
	var v1 := v0 + n * 6 * sv
	for ci in n:
		var ch := ROCKET_NAME[ci]
		if not _GLYPHS.has(ch):
			continue
		var rows: Array = _GLYPHS[ch]
		for ry in 7:
			var line: String = rows[ry]
			for cx in 5:
				if line[cx] != "1":
					continue
				for dy in sv:
					for dx in su:
						var py := v0 + (ci * 6 + cx) * sv + dy
						var px := x_top - ry * su - dx
						img.set_pixel(px, py, light)
						img.set_pixel(w - 1 - px, v0 + v1 - 1 - py, light)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.detail_enabled = true
	m.detail_albedo = carbon_texture()
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.texture_repeat = false
	m.roughness = 0.26
	m.metallic_specular = 0.55
	m.clearcoat_enabled = true
	m.clearcoat = 0.7
	m.clearcoat_roughness = 0.12
	return m


static func _bottom_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.87, 0.88)
	m.roughness = 0.3
	return m


static func _pad_material(accent: Color) -> StandardMaterial3D:
	var w := 64
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base := Color(0.15, 0.155, 0.16)
	var groove := Color(0.07, 0.07, 0.075)
	var edge := accent.darkened(0.25)
	if _rocket:
		base = Color(0.55, 0.88, 0.86)
		groove = Color(0.36, 0.7, 0.69)
		edge = Color(0.86, 0.96, 0.95)
	for y in h:
		var v := (float(y) + 0.5) / h
		for x in w:
			var u := (float(x) + 0.5) / w
			var c := base
			var g1 := fposmod(u * 9.0 + v * 22.0, 1.0)
			var g2 := fposmod(u * 9.0 - v * 22.0, 1.0)
			if g1 < 0.09 or g2 < 0.09:
				c = groove
			var a := absf(u * 2.0 - 1.0)
			if a > 0.9 and a < 0.94:
				c = edge
			if v > 0.965:
				c = edge
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.95
	m.metallic_specular = 0.2
	return m
