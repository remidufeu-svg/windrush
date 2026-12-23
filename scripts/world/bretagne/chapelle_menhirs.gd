extends RefCounted
## Chapelle de la pointe (granit, clocher-mur a fleche, calvaire a ecots, enclos) et alignement de menhirs.
## build(seed) = la chapelle ; build_menhirs(seed) = l'ile aux Menhirs.
## sol : Callable(x, z) -> y du terrain en repere local (facultatif, plat a 0 sinon).

const Kit := preload("res://scripts/world/bretagne/pierre_kit.gd")
const Menhirs := preload("res://scripts/world/bretagne/menhirs.gd")

const FOOTPRINT := Vector2(26.0, 32.0)
const FOUNDATION := 2.5
const FOOTPRINT_MENHIRS := Menhirs.FOOTPRINT
const FOUNDATION_MENHIRS := Menhirs.FOUNDATION

const LOD1 := 100.0          # batiment ; l'enclos passe plus tot (LOD1_ENCLOS)
const LOD1_ENCLOS := 60.0
const LOD2 := 420.0
const FIN_OMBRES := 300.0

# cotes de la chapelle (m) ; facade vers -Z (le large)
const HX := 4.0          # demi-largeur
const ZF := -7.5         # facade
const ZR := 7.5          # chevet
const EG := 3.9          # egout
const PT := 1.25         # pente du toit
const FT := EG + HX * PT # faitage
const PX := 1.55         # demi-largeur du massif du clocher
const PZ := 0.45         # saillie du massif
const PD := 1.9          # profondeur du massif
const PH := 10.1         # plateforme du clocher

static func build(sd := 0, sol := Callable()) -> Node3D:
	var root := Node3D.new()
	root.name = "chapelle"
	for q in 3:
		var a := _maille(q, 11 + sd, Callable())
		a.warp = 0.045
		_nef(a)
		_facade(a)
		_clocher(a)
		_annexe(a)
		_ajoute(root, a, "corps_lod%d" % q, q)
		var b := _maille(q, 23 + sd, sol)
		b.warp = 0.05
		_enclos(b, sol)
		_calvaire(b, Vector3(-6.0, _y(sol, -6.0, -11.6), -11.6))
		_ajoute(root, b, "enclos_lod%d" % q, q)
	root.add_child(Kit.herbes(_pieds(sol, sd), 3 + sd))
	return root

static func build_menhirs(sd := 0, sol := Callable()) -> Node3D:
	return Menhirs.build(sd, sol)

static func obstacles() -> Array:
	return [
		[Vector2(0, ZF - 0.5), Vector2(0, ZR), 4.6, 9.0, "la chapelle"],
		[Vector2(0, ZF - PZ), Vector2(0, ZF + PD), 1.7, 17.5, "le clocher"],
		[Vector2(4, 3.5), Vector2(7.4, 3.5), 2.2, 4.9, "la chapelle"],
		[Vector2(-6.0, -11.6), Vector2(-6.0, -11.6), 1.5, 6.3, "le calvaire"],
	]

static func obstacles_menhirs(sol := Callable()) -> Array:
	return Menhirs.obstacles(sol)

static func _y(sol: Callable, x: float, z: float) -> float:
	return sol.call(x, z) if sol.is_valid() else 0.0

static func _maille(q: int, sd: int, sol: Callable) -> Kit.Maille:
	var m := Kit.Maille.new(q, sd)
	m.sol = sol
	m.teintes = [Kit.s2l(0.62, 0.59, 0.54), Kit.s2l(0.55, 0.53, 0.50), Kit.s2l(0.66, 0.60, 0.51), Kit.s2l(0.62, 0.55, 0.50), Kit.s2l(0.49, 0.48, 0.46), Kit.s2l(0.66, 0.63, 0.56)]
	m.taille_col = Kit.s2l(0.69, 0.66, 0.59)
	m.mortier = Kit.s2l(0.44, 0.40, 0.34)
	return m

static func _ajoute(root: Node3D, m: Kit.Maille, nom: String, q: int) -> void:
	var d1 := LOD1_ENCLOS if nom.begins_with("enclos") else LOD1
	var mi := MeshInstance3D.new()
	mi.name = nom
	mi.mesh = m.mesh(Kit.material())
	mi.visibility_range_begin = [0.0, d1, LOD2][q]
	mi.visibility_range_end = [d1, LOD2, 0.0][q]
	mi.visibility_range_begin_margin = [0.0, 6.0, 15.0][q]
	mi.visibility_range_end_margin = [6.0, 15.0, 0.0][q]
	if q == 2:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

# ------------------------------------------------------------------ nef

static func _k(x: float) -> Callable:
	return func(_v: float) -> float: return x

## bord d'un pignon : vertical jusqu'a l'egout puis en pente
static func _pignon(sg: float, hx: float, eg: float, pente: float) -> Callable:
	return func(v: float) -> float: return sg * (hx if v < eg else maxf(0.0, hx - (v - eg) / pente))

static func _baie(m: Kit.Maille, f: Transform3D, u: float, w: float, bas: float, nais: float, fl: float, fw: float, meneaux: int) -> Dictionary:
	var n := 7 if m.q == 0 else (3 if m.q == 1 else 2)
	var tr := Kit.arc_trace(u, w, bas, nais, fl, n)
	var prof := PackedVector2Array([Vector2(0.0, -0.42), Vector2(0.0, -0.16), Vector2(0.07, -0.05), Vector2(0.07, 0.03), Vector2(fw, 0.03), Vector2(fw, -0.02)])
	if m.q > 0:
		prof = PackedVector2Array([Vector2(0.0, -0.30), Vector2(0.0, 0.03), Vector2(fw, 0.03)])
	m.moulure(f, tr, prof, 0.34)
	# archivolte en larmier
	if m.q == 0:
		var la := Kit.arc_trace(u, w + fw, nais - 0.12, nais, fl * (w + fw) / w * 0.96, n)
		m.moulure(f, la, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, 0.10), Vector2(0.07, 0.12), Vector2(0.10, 0.0)]), 0.5)
	# appui
	if m.q < 2:
		m.bloc(f * Transform3D(Basis.from_euler(Vector3(-0.25, 0, 0)), Vector3(u, bas - 0.09, 0.0)), Vector3(w + fw * 0.9, 0.09, 0.17), 0.02, m.taille())
	# vitrail
	var hw := Kit.arc_hw(w, bas, nais, fl)
	m.graine = Vector2.ZERO
	var y := bas
	var zv := -0.30 if m.q < 2 else 0.05
	var pas: float = (nais + fl - bas) / [8.0, 4.0, 2.0][m.q]
	while y < nais + fl - 0.01:
		var a: float = maxf(hw.call(y), 0.0)
		var b: float = maxf(hw.call(minf(y + pas, nais + fl - 0.005)), 0.0)
		m.quad(f * Vector3(u - a, y, zv), f * Vector3(u + a, y, zv), f * Vector3(u + b, y + pas, zv), f * Vector3(u - b, y + pas, zv), f.basis.z, Color(0.02, 0.03, 0.035), Kit.K_VITRE, 0.8, 0.6)
		y += pas
	# remplage
	if m.q < 2 and meneaux > 0:
		var bar := PackedVector2Array([Vector2(-0.045, -0.30), Vector2(-0.03, -0.17), Vector2(0.03, -0.17), Vector2(0.045, -0.30)])
		var nl := meneaux + 1
		var lw := w / nl
		for i in nl:
			var uc := u - w + lw * (2 * i + 1)
			m.moulure(f, Kit.arc_trace(uc, lw, bas, nais - lw * 0.4, lw * 1.25, 5 if m.q == 0 else 2), bar, 0.0)
		if m.q == 0:
			for i in meneaux:
				var uc := u - w + lw * (2 * i + 2)
				_quatre_feuilles(m, f, uc, nais + lw * 1.55 + (0.0 if meneaux == 1 else 0.05), lw * 0.62, bar)
			if meneaux > 1:
				_quatre_feuilles(m, f, u, nais + fl * 0.72, lw * 0.5, bar)
	return Kit.trou(u, w, bas - 0.18, nais, fl, fw - 0.03)

static func _quatre_feuilles(m: Kit.Maille, f: Transform3D, u: float, v: float, rr: float, bar: PackedVector2Array) -> void:
	var p := PackedVector2Array()
	for i in 25:
		var a := -TAU * i / 24.0
		var ph := wrapf(a, -PI * 0.25, PI * 0.25)
		var k := rr * (0.56 * cos(ph) + sqrt(maxf(0.0, 0.2025 - pow(0.56 * sin(ph), 2.0))))
		p.append(Vector2(u + cos(a) * k, v + sin(a) * k))
	m.moulure(f, p, bar, 0.0)

static func _contrefort(m: Kit.Maille, ass: PackedFloat32Array, o: Vector3, dir: Vector3, w: float, d: float, h: float) -> void:
	var cote := dir.cross(Vector3.UP).normalized()
	if m.q == 2:
		m.bloc(Transform3D(Basis(cote, Vector3.UP, cote.cross(Vector3.UP)), o + dir * d * 0.4 + Vector3.UP * (h * 0.5 - 0.6)), Vector3(w, h * 0.5 + 0.8, d * 0.45), 0.0, m.taille(), Kit.K_MACONNE, 0.8)
		return
	var d2 := d * 0.62
	var h1 := h * 0.55
	for e in [[0.0 - FOUNDATION, h1, d], [h1, h, d2]]:
		var dd: float = e[2]
		m.mur(Kit.frame(o + dir * dd, cote, dir), ass, e[0], e[1], _k(-w), _k(w), [], {"ch": [true, false], "l": 0.6})
		for s in [-1.0, 1.0]:
			m.mur(Kit.frame(o + cote * w * s, dir, cote * s), ass, e[0], e[1], _k(-0.3), _k(dd), [], {"ch": [false, true], "l": 0.6})
	# glacis
	for e in [[h1, d, d2], [h, d2, 0.0]]:
		var y: float = e[0]
		var a: float = e[1]
		var b: float = e[2]
		var haut := (a - b) * 1.1
		var p := (o + dir * (a + b) * 0.5) + Vector3.UP * (y + haut * 0.5)
		var pen := Vector3(dir.x * (b - a), haut, dir.z * (b - a)).normalized()
		var n := pen.cross(cote).normalized()
		if n.y < 0.0:
			n = -n
		var ln := Vector2(a - b, haut).length()
		m.bloc(Transform3D(Basis(cote, pen, n), p - n * 0.05), Vector3(w + 0.05, ln * 0.5 + 0.05, 0.10), 0.025, m.taille())
		for s in [-1.0, 1.0]:
			m.graine = Vector2.ZERO
			var q0: Vector3 = o + cote * w * s + Vector3.UP * y
			var bi := b if b > 0.0 else -0.45      # rentre dans l'angle du mur
			m.quad(q0 + dir * b, q0 + dir * bi, q0 + dir * bi + Vector3.UP * haut, q0 + dir * b + Vector3.UP * (haut - 0.02), cote * s, m.taille(), 1.0, 0.8, 0.8)
			m.quad(q0 + dir * a, q0 + dir * b, q0 + dir * b + Vector3.UP * haut, q0 + dir * a + Vector3.UP * 0.01, cote * s, m.teinte(), 1.0, 0.8, 0.8)

static func _nef(m: Kit.Maille) -> void:
	var ass := m.assises(-FOUNDATION, PH, 0.335)
	var L := ZR - ZF
	# longs pans
	for s in [-1.0, 1.0]:
		var f := Kit.frame(Vector3(HX * s, 0, 0), Vector3(0, 0, 1), Vector3(s, 0, 0))
		var trous := []
		var us := [-4.6, 0.0, 4.4] if s < 0.0 else [-4.6, -0.8]
		for u in us:
			trous.append(_baie(m, f, u, 0.40, 1.55, 2.62, 0.62, 0.24, 1))
		if s < 0.0:
			trous.append(_porte(m, f, -2.35, 0.46, 1.75, 0.46, false))
		m.mur(f, ass, -FOUNDATION, EG - 0.14, _k(ZF), _k(ZR), trous, {"ch": [true, true]})
		# corniche moulee
		var c := PackedVector2Array([Vector2(ZF, 0), Vector2(ZR, 0)])
		var fc := f * Transform3D(Basis.IDENTITY, Vector3(0, EG - 0.16, 0))
		m.moulure(fc, c, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.03, 0.07), Vector2(0.10, 0.10), Vector2(0.13, 0.20), Vector2(0.22, 0.20), Vector2(0.24, 0.0)]), 0.95)
		# plinthe
		m.moulure(f, PackedVector2Array([Vector2(ZF, 0.32), Vector2(ZR, 0.32)]), PackedVector2Array([Vector2(-0.9, 0.09), Vector2(-0.02, 0.09), Vector2(0.10, 0.0)]), 0.8)
	for z in [2.2, 5.9]:
		_contrefort(m, ass, Vector3(-HX, 0, z), Vector3.LEFT, 0.30, 0.75, 3.0)
	_contrefort(m, ass, Vector3(HX, 0, -2.7), Vector3.RIGHT, 0.30, 0.75, 3.0)
	for s in [-1.0, 1.0]:
		_contrefort(m, ass, Vector3(HX * s, 0, ZR), Vector3(s, 0, 1).normalized(), 0.34, 0.95, 3.3)
		_contrefort(m, ass, Vector3(HX * s, 0, ZF), Vector3(s, 0, -1).normalized(), 0.34, 0.95, 3.3)
	# chevet
	var g := Kit.frame(Vector3(0, 0, ZR), Vector3(1, 0, 0), Vector3(0, 0, 1))
	var baie := _baie(m, g, 0.0, 1.05, 1.9, 3.9, 1.45, 0.30, 2)
	m.mur(g, ass, -FOUNDATION, FT + 0.2, _pignon(-1, HX, EG + 0.2, PT), _pignon(1, HX, EG + 0.2, PT), [baie], {"ch": [true, true]})
	_revers(m, ass, ZR - 0.45, -1.0, EG + 0.2, FT + 0.2, 0.0)
	_rampants(m, ZR - 0.18, EG + 0.2, HX, PT, 0.0, false)
	m.bloc(Transform3D(Basis.IDENTITY, Vector3(0, FT + 0.36, ZR - 0.18)), Vector3(0.24, 0.17, 0.30), 0.03, m.taille(), 1.0, 0.8)
	_croix(m, Vector3(0, FT + 0.45, ZR - 0.18), 1.0, 0.085)
	# toiture
	var ang := atan(PT)
	var haut := (HX + 0.24) / cos(ang)
	for s in [-1.0, 1.0]:
		var v := Vector3(-s * cos(ang), sin(ang), 0)
		var n := Vector3(s * sin(ang), cos(ang), 0)
		var o := Vector3(s * (HX + 0.24), EG - 0.24 * PT + 0.12, ZF + 0.3)
		m.ardoises(o, Vector3(0, 0, 1), v, n, L - 0.65, haut, func(u: float, h: float) -> bool: return not (u < PD - PZ - 0.45 and h > haut * 0.68), Kit.s2l(0.375, 0.385, 0.40), 0.10)
	# lignolet : ardoises de faitage dressees
	if m.q < 2:
		var pas := 0.24 if m.q == 0 else 1.2
		var z := ZF + PD - PZ
		while z < ZR - 0.4:
			var y := FT + 0.12 - 0.10 * sin(PI * (z - ZF) / L)
			for s in [-1.0, 1.0]:
				var h := m.r(0.12, 0.19) if m.q == 0 else 0.14
				var c := Kit.s2l(0.375, 0.385, 0.40) * m.r(0.7, 1.2)
				m.nouvelle_pierre()
				var p := [Vector3(s * 0.10, y - 0.10, z), Vector3(s * 0.10, y - 0.10, z + pas * 0.94), Vector3(-s * 0.035, y + h, z + pas * m.r(0.6, 0.9)), Vector3(-s * 0.035, y + h, z + pas * m.r(0.1, 0.35))]
				m.quad(p[0], p[1], p[2], p[3], Vector3(s, 0.6, 0), c, Kit.K_ARDOISE, 0.8, 1.0)
				m.quad(p[0], p[1], p[2], p[3], Vector3(-s, -0.6, 0), c, Kit.K_ARDOISE, 0.4, 0.9)
			z += pas

## Pierres de rampant sur un pignon perpendiculaire a Z ; x0 = arret (massif du clocher)
static func _rampants(m: Kit.Maille, z: float, eg: float, hx: float, pente: float, x0: float, choux: bool) -> void:
	var ang := atan(pente)
	var ln := (hx - x0) / cos(ang)
	var n := maxi(1, roundi(ln / (0.62 if m.q == 0 else 3.0)))
	for s in [-1.0, 1.0]:
		var d := Vector3(-s * cos(ang), sin(ang), 0)
		var nn := Vector3(s * sin(ang), cos(ang), 0)
		var o := Vector3(s * hx, eg, z)
		for i in n:
			var c := o + d * ln * (i + 0.5) / n + nn * (0.10 + m.r(-0.01, 0.012))
			m.bloc(Transform3D(Basis(d, nn, d.cross(nn)), c), Vector3(ln / n * 0.5 - 0.004, 0.11, 0.33), 0.025, m.taille())
		# crossette et pinacle au pied
		m.bloc(Transform3D(Basis.IDENTITY, Vector3(s * (hx + 0.06), eg - 0.10, z)), Vector3(0.30, 0.24, 0.36), 0.03, m.taille())
		if m.q < 2:
			_pinacle(m, Vector3(s * (hx + 0.06), eg + 0.14, z), 0.19, 1.25)
		if choux and m.q == 0:
			var k := 0.8
			while k < ln - 0.3:
				_chou(m, o + d * k + nn * 0.22, nn, d, 0.13)
				k += 0.78

## Crochet feuillage erode
static func _chou(m: Kit.Maille, p: Vector3, n: Vector3, d: Vector3, s: float) -> void:
	var b := Basis(d, n, d.cross(n))
	var c := m.taille()
	m.anneaux(Transform3D(b, p - n * 0.03), [m.cercle(0, s * 0.55, s * 0.5, 7), m.cercle(s * 0.7, s * 0.5, s * 0.45, 7, 0.0, s * 0.15), m.cercle(s * 1.3, s * 1.05, s * 0.95, 7, 0.4, s * 0.45, 0.0, 0.18, 3), m.cercle(s * 1.9, s * 0.45, s * 0.4, 7, 0.4, s * 0.7)], c)

static func _pinacle(m: Kit.Maille, p: Vector3, w: float, h: float) -> void:
	var t := Transform3D(Basis.IDENTITY, p)
	m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.18, 0)), Vector3(w * 0.8, h * 0.18, w * 0.8), 0.02, m.taille())
	m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.39, 0)), Vector3(w, h * 0.04, w), 0.015, m.taille())
	m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.66, 0)), Vector3(w * 0.72, h * 0.24, w * 0.72), 0.02, m.taille(), 1.0, 0.24)
	if m.q == 0:
		m.anneaux(t, [m.cercle(h * 0.88, w * 0.12, w * 0.12, 6), m.cercle(h * 0.93, w * 0.42, w * 0.42, 6), m.cercle(h * 0.99, w * 0.34, w * 0.34, 6), m.cercle(h * 1.05, w * 0.08, w * 0.08, 6)], m.taille())

static func _croix(m: Kit.Maille, p: Vector3, h: float, e: float) -> void:
	var c := m.taille()
	m.bloc(Transform3D(Basis.IDENTITY, p + Vector3(0, h * 0.5, 0)), Vector3(e, h * 0.5, e), e * 0.3, c)
	m.bloc(Transform3D(Basis.IDENTITY, p + Vector3(0, h * 0.66, 0)), Vector3(h * 0.33, e * 0.95, e * 0.9), e * 0.3, c)

# ------------------------------------------------------------------ porte

static func _porte(m: Kit.Maille, f: Transform3D, u: float, w: float, nais: float, fl: float, noble: bool) -> Dictionary:
	var n := 9 if m.q == 0 else (4 if m.q == 1 else 2)
	var tr := Kit.arc_trace(u, w, 0.12, nais, fl, n)
	var prof: PackedVector2Array
	var fw := 0.30
	if noble:
		fw = 0.62
		prof = PackedVector2Array([Vector2(0.0, -0.75), Vector2(0.0, -0.50), Vector2(0.06, -0.42), Vector2(0.13, -0.46), Vector2(0.17, -0.34), Vector2(0.17, -0.26), Vector2(0.24, -0.18), Vector2(0.31, -0.22), Vector2(0.35, -0.10), Vector2(0.35, -0.02), Vector2(0.42, 0.05), Vector2(fw, 0.05), Vector2(fw, -0.02)])
		if m.q > 0:
			prof = PackedVector2Array([Vector2(0.0, -0.55), Vector2(0.0, -0.45), Vector2(0.35, -0.05), Vector2(0.42, 0.05), Vector2(fw, 0.05)])
	else:
		prof = PackedVector2Array([Vector2(0.0, -0.40), Vector2(0.0, -0.08), Vector2(0.09, 0.04), Vector2(fw, 0.04), Vector2(fw, -0.02)])
	m.moulure(f, tr, prof, 0.42)
	var zp := (-0.62 if noble else -0.30) if m.q < 2 else 0.02
	# vantaux : planches, bleu delave
	var hw := Kit.arc_hw(w, 0.0, nais, fl)
	var npl := 9 if m.q == 0 and noble else (5 if m.q == 0 else 1)
	for i in npl:
		var x0 := -w + 2.0 * w * i / npl
		var x1 := -w + 2.0 * w * (i + 1) / npl
		var g := m.r(0.75, 1.2)
		var c := Kit.s2l(0.27, 0.40, 0.47) * g
		m.nouvelle_pierre()
		m.bloc(f * Transform3D(Basis.IDENTITY, Vector3(u + (x0 + x1) * 0.5, (nais + fl) * 0.5 + 0.05, zp + m.r(-0.006, 0.006))), Vector3((x1 - x0) * 0.5 - 0.004, (nais + fl) * 0.5 + 0.02, 0.03), 0.008, c, Kit.K_PEINT)
	if m.q == 0:
		var fer := Color(0.025, 0.022, 0.02)
		for y in [0.55, nais - 0.15]:
			for s in ([-1.0, 1.0] if noble else [1.0]):
				m.bloc(f * Transform3D(Basis.IDENTITY, Vector3(u + s * w * 0.55, y, zp + 0.04)), Vector3(w * 0.42, 0.032, 0.012), 0.005, fer, Kit.K_PEINT)
		m.tube(f, _anneau(Vector3(u + 0.12, 1.15, zp + 0.06), 0.07, 9), _rep(0.012, 9), 5, fer, Kit.K_PEINT)
	# seuil et marches
	for i in (2 if noble else 1):
		m.bloc(f * Transform3D(Basis.IDENTITY, Vector3(u, 0.12 - i * 0.13, 0.05 + i * 0.36)), Vector3(w + (0.3 if noble else 0.12) + i * 0.3, 0.10, 0.42 + i * 0.08), 0.03, m.taille(), 1.0, 1.0, 0.008)
	return Kit.trou(u, w, -0.1, nais, fl, fw - 0.03)

static func _anneau(c: Vector3, rr: float, n: int) -> Array:
	var o := []
	for i in n:
		var a := TAU * i / (n - 1)
		o.append(c + Vector3(cos(a), sin(a), 0) * rr)
	return o

static func _rep(v: float, n: int) -> Array:
	var o := []
	o.resize(n)
	o.fill(v)
	return o

# ------------------------------------------------------------------ facade et clocher

static func _facade(m: Kit.Maille) -> void:
	var ass := m.assises(-FOUNDATION, PH, 0.335)
	var eg := EG + 0.45
	var f := Kit.frame(Vector3(0, 0, ZF), Vector3(1, 0, 0), Vector3(0, 0, -1))
	var gl := _pignon(-1, HX, eg, PT)
	var gr := _pignon(1, HX, eg, PT)
	var top := eg + (HX - PX) * PT + 0.1
	# ailes du pignon, de part et d'autre du massif
	m.mur(f, ass, -FOUNDATION, top, gl, _k(-PX), [], {"ch": [true, false]})
	m.mur(f, ass, -FOUNDATION, top, _k(PX), gr, [], {"ch": [false, true]})
	# revers du pignon, au-dessus du toit
	_revers(m, ass, ZF + 0.60, 1.0, eg, top, PX - 0.4)
	_rampants(m, ZF + 0.31, eg, HX, PT, PX, true)
	# massif central
	var zp := ZF - PZ
	var fp := Kit.frame(Vector3(0, 0, zp), Vector3(1, 0, 0), Vector3(0, 0, -1))
	var trous := [_porte(m, fp, 0.0, 0.78, 1.95, 1.0, true)]
	trous.append(_oculus(m, fp, 7.75, 0.48))
	trous.append(_niche(m, fp, 5.05))
	m.mur(fp, ass, -FOUNDATION, PH - 0.1, _k(-PX), _k(PX), trous, {"ch": [true, true]})
	var pente := func(v: float) -> float: return PZ + 0.05 if v < eg + (HX - PX) * PT - 0.35 else PD
	for s in [-1.0, 1.0]:
		var fs := Kit.frame(Vector3(PX * s, 0, zp), Vector3(0, 0, 1), Vector3(s, 0, 0))
		m.mur(fs, ass, -FOUNDATION, PH - 0.1, _k(0.0), pente, [], {"ch": [true, true]})
	m.mur(Kit.frame(Vector3(0, 0, zp + PD), Vector3(1, 0, 0), Vector3(0, 0, 1)), ass, FT - PX * PT - 0.4, PH - 0.1, _k(-PX), _k(PX), [], {"ch": [true, true]})
	# accolade au-dessus de la porte
	if m.q < 2:
		var tr := PackedVector2Array()
		var N := 12 if m.q == 0 else 5
		for sgn in [-1.0, 1.0]:
			for i in N + 1:
				var t := float(i) / N
				if sgn > 0.0:
					t = 1.0 - t
				var x := (1.0 - t) * 1.44
				var y := 1.95 + 2.45 * pow(t, 0.75) * (0.55 + 0.45 * t * t) if t < 1.0 else 4.40
				if sgn > 0.0 and i == 0:
					continue
				tr.append(Vector2(sgn * x, y))
		m.moulure(fp, tr, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, 0.13), Vector2(0.06, 0.18), Vector2(0.13, 0.12), Vector2(0.15, 0.0)]), 0.42)
		for s in [-1.0, 1.0]:
			m.bloc(fp * Transform3D(Basis.IDENTITY, Vector3(s * 1.46, 1.84, 0.10)), Vector3(0.14, 0.13, 0.12), 0.03, m.taille(), 1.0, 1.0, 0.012)
	# bandeaux moules sur le massif
	for y in [4.62, 6.75]:
		_ceinture(m, y, 0.0)
	# banc de pierre au pied de la facade
	for s in [-1.0, 1.0]:
		m.bloc(Transform3D(Basis.IDENTITY, Vector3(s * 2.65, 0.44, ZF - 0.24)), Vector3(0.98, 0.07, 0.25), 0.02, m.taille(), 1.0, 1.0, 0.008)
		for k in [-0.7, 0.7]:
			m.bloc(Transform3D(Basis.IDENTITY, Vector3(s * 2.65 + k, 0.17, ZF - 0.22)), Vector3(0.12, 0.22, 0.19), 0.02, m.taille())

static func _ceinture(m: Kit.Maille, y: float, ec: float) -> void:
	var prof := PackedVector2Array([Vector2(-0.10, 0.0), Vector2(-0.04, 0.10), Vector2(0.02, 0.12), Vector2(0.10, 0.0)])
	var x := PX + ec
	for e in [[Vector3(0, y, ZF - PZ), Vector3(1, 0, 0), Vector3(0, 0, -1), x], [Vector3(x, y, ZF - PZ * 0.5), Vector3(0, 0, 1), Vector3(1, 0, 0), PZ * 0.5], [Vector3(-x, y, ZF - PZ * 0.5), Vector3(0, 0, 1), Vector3(-1, 0, 0), PZ * 0.5]]:
		var h: float = e[3]
		m.moulure(Kit.frame(e[0], e[1], e[2]), PackedVector2Array([Vector2(-h - 0.1, 0), Vector2(h + 0.1, 0)]), prof, 0.8)

static func _oculus(m: Kit.Maille, f: Transform3D, y: float, rr: float) -> Dictionary:
	var n := 20 if m.q == 0 else 8
	var p := PackedVector2Array()
	for i in n + 1:
		var a := -TAU * i / n
		p.append(Vector2(cos(a) * rr, y + sin(a) * rr))
	m.moulure(f, p, PackedVector2Array([Vector2(0, -0.4), Vector2(0, -0.12), Vector2(0.10, 0.04), Vector2(0.24, 0.04), Vector2(0.24, -0.02)]), 0.33)
	m.graine = Vector2.ZERO
	m.quad(f * Vector3(-rr, y - rr, -0.28), f * Vector3(rr, y - rr, -0.28), f * Vector3(rr, y + rr, -0.28), f * Vector3(-rr, y + rr, -0.28), f.basis.z, Color(0.02, 0.03, 0.035), Kit.K_VITRE, 0.7, 0.6)
	if m.q == 0:
		_quatre_feuilles(m, f, 0.0, y, rr * 0.72, PackedVector2Array([Vector2(-0.05, -0.28), Vector2(-0.03, -0.14), Vector2(0.03, -0.14), Vector2(0.05, -0.28)]))
	var ro := rr + 0.22
	return {"u": 0.0, "v0": y - ro, "v1": y + ro, "hw": func(v: float) -> float: return sqrt(ro * ro - (v - y) * (v - y)) if absf(v - y) < ro else -1.0}

static func _niche(m: Kit.Maille, f: Transform3D, y: float) -> Dictionary:
	var w := 0.30
	var tr := Kit.arc_trace(0.0, w, y, y + 0.95, 0.34, 6 if m.q == 0 else 2)
	m.moulure(f, tr, PackedVector2Array([Vector2(0, -0.36), Vector2(0, -0.04), Vector2(0.05, 0.05), Vector2(0.17, 0.05), Vector2(0.17, -0.02)]), 0.4)
	m.nouvelle_pierre()
	m.quad(f * Vector3(-w - 0.1, y - 0.1, -0.34), f * Vector3(w + 0.1, y - 0.1, -0.34), f * Vector3(w + 0.1, y + 1.35, -0.34), f * Vector3(-w - 0.1, y + 1.35, -0.34), f.basis.z, m.teinte() * 0.6, 1.0, 0.35, 0.2)
	m.bloc(f * Transform3D(Basis.IDENTITY, Vector3(0, y - 0.09, 0.04)), Vector3(0.40, 0.08, 0.24), 0.02, m.taille())
	if m.q < 2:
		_statue(m, f * Transform3D(Basis.IDENTITY, Vector3(0, y, -0.10)), 1.02, true)
	return Kit.trou(0.0, w, y - 0.15, y + 0.95, 0.34, 0.14)

## Saint erode, robe a plis, mains jointes. Regarde vers +Z du repere t.
static func _statue(m: Kit.Maille, t: Transform3D, h: float, mitre := false) -> void:
	var c := m.taille()
	m.nouvelle_pierre()
	var k := h / 1.7
	var n := 14 if m.q == 0 else 6
	var pr := [[0.0, 0.25, 0.20, 0.10], [0.35, 0.22, 0.17, 0.10], [0.8, 0.20, 0.155, 0.08], [1.05, 0.215, 0.15, 0.04], [1.28, 0.23, 0.14, 0.02], [1.38, 0.16, 0.11, 0.0], [1.43, 0.065, 0.065, 0.0], [1.47, 0.075, 0.085, 0.0], [1.55, 0.095, 0.11, 0.0], [1.64, 0.088, 0.10, 0.0], [1.71, 0.045, 0.05, 0.0]]
	if mitre:
		pr = pr.slice(0, 10) + [[1.66, 0.105, 0.10, 0.0], [1.78, 0.10, 0.07, 0.0], [1.95, 0.02, 0.02, 0.0]]
	var rs := []
	for p in pr:
		rs.append(m.cercle(p[0] * k, p[1] * k, p[2] * k, n, 0.0, 0.0, 0.0, p[3], 7))
	m.anneaux(t, rs, c, 1.0, true, true, 0.6)
	if m.q > 0:
		return
	for s in [-1.0, 1.0]:
		m.tube(t, [Vector3(s * 0.20, 1.27, 0.0) * k, Vector3(s * 0.26, 1.02, 0.06) * k, Vector3(s * 0.13, 0.98, 0.17) * k, Vector3(s * 0.02, 1.08, 0.20) * k], [0.07 * k, 0.075 * k, 0.065 * k, 0.035 * k], 7, c)

static func _clocher(m: Kit.Maille) -> void:
	var zc := ZF - PZ + PD * 0.5
	var c0 := Vector3(0, 0, zc)
	# corniche a corbeaux et plateforme
	if m.q == 0:
		for e in [[Vector3(0, 0, -1), PX, PD * 0.5], [Vector3(0, 0, 1), PX, PD * 0.5], [Vector3(1, 0, 0), PD * 0.5, PX], [Vector3(-1, 0, 0), PD * 0.5, PX]]:
			var d: Vector3 = e[0]
			var u := d.cross(Vector3.UP)
			var n := roundi(e[1] / 0.26)
			for i in n:
				var x: float = lerpf(-e[1] + 0.12, e[1] - 0.12, float(i) / (n - 1))
				m.bloc(Transform3D(Basis(u, Vector3.UP, u.cross(Vector3.UP)), c0 + d * (e[2] + 0.07) + u * x + Vector3.UP * (PH - 0.17)), Vector3(0.075, 0.13, 0.15), 0.025, m.taille())
	m.bloc(Transform3D(Basis.IDENTITY, c0 + Vector3.UP * (PH + 0.03)), Vector3(PX + 0.27, 0.075, PD * 0.5 + 0.27), 0.03, m.taille())
	m.bloc(Transform3D(Basis.IDENTITY, c0 + Vector3.UP * (PH + 0.17)), Vector3(PX + 0.20, 0.07, PD * 0.5 + 0.20), 0.03, m.taille())
	var y0 := PH + 0.24
	# balustrade a jours
	var bx := PX + 0.08
	var bz := PD * 0.5 + 0.08
	if m.q < 2:
		for e in [[Vector3(0, 0, -1), bx, bz], [Vector3(0, 0, 1), bx, bz], [Vector3(1, 0, 0), bz, bx], [Vector3(-1, 0, 0), bz, bx]]:
			var d: Vector3 = e[0]
			var u := d.cross(Vector3.UP)
			var f := Kit.frame(c0 + d * e[2] + Vector3.UP * y0, u, d)
			m.bloc(f * Transform3D(Basis.IDENTITY, Vector3(0, 0.62, 0)), Vector3(e[1], 0.055, 0.10), 0.02, m.taille())
			m.bloc(f * Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)), Vector3(e[1], 0.05, 0.085), 0.015, m.taille())
			var n := roundi(e[1] * 2.0 / 0.42)
			var lw: float = e[1] / n
			for i in n:
				var uc: float = -e[1] + lw * (2 * i + 1)
				if m.q == 0:
					for s in [1.0, -1.0]:
						m.moulure(f * Transform3D(Basis(Vector3(s, 0, 0), Vector3.UP, Vector3(0, 0, s)), Vector3.ZERO), Kit.arc_trace(uc * s, lw - 0.045, 0.1, 0.36, 0.19, 4), PackedVector2Array([Vector2(0, -0.05), Vector2(0, 0.05), Vector2(0.05, 0.05)]), 0.0)
				m.bloc(f * Transform3D(Basis.IDENTITY, Vector3(uc - lw, 0.33, 0)), Vector3(0.045, 0.24, 0.05), 0.012, m.taille())
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_pinacle(m, c0 + Vector3(sx * bx, y0, sz * bz), 0.17, 1.65)
	# chambre de la cloche : quatre piles et arcs brises
	var hx := 0.98
	var hz := 0.74
	var h := 2.55
	var ass := m.assises(0.0, h, 0.29)
	for e in [[Vector3(0, 0, -1), hx, hz, 0.46], [Vector3(0, 0, 1), hx, hz, 0.46], [Vector3(1, 0, 0), hz, hx, 0.30], [Vector3(-1, 0, 0), hz, hx, 0.30]]:
		var d: Vector3 = e[0]
		var u := d.cross(Vector3.UP)
		var f := Kit.frame(c0 + d * e[2] + Vector3.UP * y0, u, d)
		var w: float = e[3]
		var trou := Kit.trou(0.0, w, 0.28, 1.55, w * 1.35, 0.12)
		m.moulure(f, Kit.arc_trace(0.0, w, 0.28, 1.55, w * 1.35, 7 if m.q == 0 else 2), PackedVector2Array([Vector2(0, -0.30), Vector2(0, -0.05), Vector2(0.06, 0.04), Vector2(0.15, 0.04), Vector2(0.15, -0.02)]), 0.33)
		m.mur(f, ass, 0.0, h, _k(-e[1]), _k(e[1]), [trou], {"ch": [true, true], "l": 0.5, "s": 0.02, "jour": true})
		if m.q < 2:
			var fi := Kit.frame(c0 + d * (e[2] - 0.30) + Vector3.UP * y0, u, -d)
			m.mortier = Kit.s2l(0.40, 0.38, 0.34)
			m.mur(fi, ass, 0.0, h, _k(-e[1] + 0.3), _k(e[1] - 0.3), [Kit.trou(0.0, w, 0.28, 1.55, w * 1.35, 0.0)], {"nu": true})
			m.mortier = Kit.s2l(0.44, 0.40, 0.34)
		# gable aigu au-dessus de chaque baie
		if m.q == 0:
			var gb := PackedVector2Array([Vector2(-w - 0.22, h - 0.45), Vector2(0, h + 0.75), Vector2(w + 0.22, h - 0.45)])
			m.moulure(f, gb, PackedVector2Array([Vector2(0, 0), Vector2(0, 0.10), Vector2(0.05, 0.14), Vector2(0.11, 0.10), Vector2(0.12, -0.1)]), 0.4)
			m.nouvelle_pierre()
			m.quad(f * Vector3(gb[0].x, gb[0].y, 0.05), f * Vector3(gb[2].x, gb[2].y, 0.05), f * Vector3(0.01, gb[1].y, 0.05), f * Vector3(-0.01, gb[1].y, 0.05), d, m.taille(), 1.0, 0.7, 0.9)
	# cloche, joug
	if m.q < 2:
		var br := Kit.s2l(0.36, 0.44, 0.36)
		var t := Transform3D(Basis(Vector3.RIGHT, 0.10), c0 + Vector3.UP * (y0 + 0.75))
		var pr := [[0.0, 0.37], [0.05, 0.355], [0.14, 0.30], [0.32, 0.245], [0.50, 0.225], [0.58, 0.19], [0.63, 0.10], [0.70, 0.05]]
		var rs := []
		for p in pr:
			rs.append(m.cercle(p[0], p[1], p[1], 18 if m.q == 0 else 8))
		m.anneaux(t, rs, br, Kit.K_PEINT)
		m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, 0.78, 0)), Vector3(0.60, 0.075, 0.085), 0.015, Kit.s2l(0.36, 0.29, 0.21), Kit.K_PEINT)
	# corniche haute
	var y1 := y0 + h
	m.bloc(Transform3D(Basis.IDENTITY, c0 + Vector3.UP * (y1 + 0.06)), Vector3(hx + 0.12, 0.07, hz + 0.12), 0.03, m.taille())
	m.bloc(Transform3D(Basis.IDENTITY, c0 + Vector3.UP * (y1 + 0.17)), Vector3(hx + 0.05, 0.05, hz + 0.05), 0.02, m.taille())
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_pinacle(m, c0 + Vector3(sx * (hx - 0.06), y1 + 0.2, sz * (hz - 0.06)), 0.13, 1.25)
	# fleche octogonale en assises, crochets sur les aretes
	var yb := y1 + 0.2
	var hf := 4.5
	var nc := 13 if m.q == 0 else (3 if m.q == 1 else 1)
	for k in nc:
		var a := float(k) / nc
		var b := float(k + 1) / nc
		var ra := lerpf(0.80, 0.09, a)
		var rb := lerpf(0.80, 0.09, b)
		for i in 8:
			var an := TAU * i / 8.0
			var d := Vector3(cos(an), 0, sin(an))
			var u := Vector3(-sin(an), 0, cos(an))
			var ta := ra * tan(PI / 8.0)
			var tb := rb * tan(PI / 8.0)
			var elz := 0.86
			var o := c0 + Vector3.UP * (yb + a * hf) + d * ra
			var up := (Vector3.UP * hf / nc + d * (rb - ra))
			var ln := up.length()
			up /= ln
			var f := Transform3D(Basis(u, up, u.cross(up) * (1.0 if u.cross(up).dot(d) > 0.0 else -1.0)), o)
			f.origin.z = zc + (f.origin.z - zc) * elz
			m.pierre(f, PackedVector2Array([Vector2(-ta, 0), Vector2(ta, 0), Vector2(tb, ln), Vector2(-tb, ln)]), 0.012, 0.018, m.taille())
	if m.q == 0:
		for i in 8:
			var an := TAU * (i + 0.5) / 8.0
			var d := Vector3(cos(an), 0, sin(an) * 0.86).normalized()
			for k in 7:
				var a := 0.10 + 0.115 * k
				var rr := lerpf(0.80, 0.09, a) / cos(PI / 8.0)
				_chou(m, c0 + Vector3.UP * (yb + a * hf) + Vector3(cos(an) * rr, 0, sin(an) * rr * 0.86), d, Vector3.UP, 0.055)
	var ys := yb + hf
	m.anneaux(Transform3D(Basis.IDENTITY, c0 + Vector3.UP * ys), [m.cercle(-0.05, 0.10, 0.10, 8), m.cercle(0.05, 0.17, 0.17, 8), m.cercle(0.14, 0.17, 0.17, 8), m.cercle(0.24, 0.05, 0.05, 8)], m.taille())
	# croix de fer et coq
	var fer := Color(0.03, 0.026, 0.022)
	m.bloc(Transform3D(Basis.IDENTITY, c0 + Vector3.UP * (ys + 0.75)), Vector3(0.022, 0.55, 0.022), 0.0, fer, Kit.K_PEINT)
	m.bloc(Transform3D(Basis.IDENTITY, c0 + Vector3.UP * (ys + 0.80)), Vector3(0.24, 0.022, 0.022), 0.0, fer, Kit.K_PEINT)
	if m.q == 0:
		var t := Transform3D(Basis(Vector3.UP, 0.7), c0 + Vector3.UP * (ys + 1.32))
		var coq := [Vector2(-0.26, 0.20), Vector2(-0.17, 0.03), Vector2(0.05, 0.0), Vector2(0.17, 0.10), Vector2(0.20, 0.24), Vector2(0.28, 0.26), Vector2(0.19, 0.34), Vector2(0.09, 0.22), Vector2(-0.06, 0.13), Vector2(-0.14, 0.30)]
		for i in range(1, coq.size() - 1):
			for z in [0.008, -0.008]:
				m.quad(t * Vector3(coq[0].x * 0.2, 0.1, z), t * Vector3(coq[i].x, coq[i].y, z), t * Vector3(coq[i + 1].x, coq[i + 1].y, z), t * Vector3(coq[0].x * 0.2 + 0.001, 0.1, z), t.basis * Vector3(0, 0, z), fer * 1.6, Kit.K_PEINT)

# ------------------------------------------------------------------ sacristie

## Dos d'un pignon qui depasse du toit
static func _revers(m: Kit.Maille, ass: PackedFloat32Array, z: float, sens: float, eg: float, top: float, x0: float) -> void:
	if m.q == 2:
		return
	var f := Kit.frame(Vector3(0, 0, z), Vector3(1, 0, 0), Vector3(0, 0, sens))
	for s in [-1.0, 1.0]:
		var haut := _pignon(s, HX, eg, PT)
		var bas := _pignon(s, HX, EG, PT)
		var dedans := func(v: float) -> float: return s * maxf(absf(bas.call(v)) - 0.12, x0)
		if s < 0.0:
			m.mur(f, ass, EG, top, haut, dedans)
		else:
			m.mur(f, ass, EG, top, dedans, haut)

static func _annexe(m: Kit.Maille) -> void:
	var ass := m.assises(-FOUNDATION, PH, 0.335)
	var x1 := 7.2
	var z0 := 1.5
	var z1 := 5.5
	var zc := 3.5
	var eg := 2.35
	var p := 1.15
	var ft := eg + 2.0 * p
	for s in [-1.0, 1.0]:
		var f := Kit.frame(Vector3(0, 0, zc + 2.0 * s), Vector3(1, 0, 0), Vector3(0, 0, s))
		var tr := []
		if s < 0.0:
			tr.append(_porte(m, f, 5.5, 0.42, 1.62, 0.42, false))
		m.mur(f, ass, -FOUNDATION, eg, _k(HX - 0.1), _k(x1), tr, {"ch": [false, true]})
	var g := Kit.frame(Vector3(x1, 0, zc), Vector3(0, 0, 1), Vector3(1, 0, 0))
	m.mur(g, ass, -FOUNDATION, ft + 0.15, _pignon(-1, 2.0, eg + 0.15, p), _pignon(1, 2.0, eg + 0.15, p), [_baie(m, g, 0.0, 0.26, 1.25, 1.95, 0.32, 0.2, 0)], {"ch": [true, true]})
	var ang := atan(p)
	var haut := 2.2 / cos(ang)
	for s in [-1.0, 1.0]:
		var v := Vector3(0, sin(ang), -s * cos(ang))
		var n := Vector3(0, cos(ang), s * sin(ang))
		var lx := x1 - 0.42 - 1.2
		m.ardoises(Vector3(1.2, eg - 0.2 * p + 0.08, zc + s * 2.2), Vector3(1, 0, 0), v, n, lx, haut, func(u: float, h: float) -> bool: return u > HX - 1.2 or EG + (HX - (1.2 + u)) * PT < eg + h * sin(ang) + 0.25, Kit.s2l(0.375, 0.385, 0.40), 0.04)
	# rampants (pignon perpendiculaire a X)
	var ln := 2.0 / cos(ang)
	var nn := 5 if m.q == 0 else 1
	for s in [-1.0, 1.0]:
		var d := Vector3(0, sin(ang), -s * cos(ang))
		var no := Vector3(0, cos(ang), s * sin(ang))
		for i in nn:
			m.bloc(Transform3D(Basis(d, no, d.cross(no)), Vector3(x1 - 0.20, eg + 0.15, zc + s * 2.0) + d * ln * (i + 0.5) / nn + no * 0.08), Vector3(ln / nn * 0.5 - 0.004, 0.09, 0.27), 0.022, m.taille())
		m.bloc(Transform3D(Basis.IDENTITY, Vector3(x1 - 0.20, eg + 0.06, zc + s * 2.05)), Vector3(0.29, 0.18, 0.24), 0.03, m.taille())
	# souche de cheminee
	var yc := ft - 0.35
	for i in (5 if m.q == 0 else 1):
		var hh := 1.45 / (5 if m.q == 0 else 1)
		m.bloc(Transform3D(Basis.IDENTITY, Vector3(x1 - 0.32, yc + hh * (i + 0.5), zc)), Vector3(0.30, hh * 0.5 - 0.004, 0.42), 0.025, m.taille(), 1.0, 1.0, 0.008)
	m.bloc(Transform3D(Basis.IDENTITY, Vector3(x1 - 0.32, yc + 1.50, zc)), Vector3(0.37, 0.05, 0.49), 0.02, m.taille())

# ------------------------------------------------------------------ calvaire

static func _calvaire(m: Kit.Maille, p: Vector3) -> void:
	m.dessous = true
	var t := Transform3D(Basis(Vector3.UP, PI), p)     # le Christ regarde le large (-Z)
	# emmarchement en blocs
	for e in [[1.45, -0.10, 0.36, 3], [1.08, 0.24, 0.30, 2], [0.74, 0.53, 0.28, 2]]:
		var w: float = e[0]
		var hh: float = e[2] * 0.5
		var n: int = e[3] if m.q == 0 else 1
		if n == 1:
			m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, e[1] + hh, 0)), Vector3(w, hh, w), 0.0, m.taille())
			continue
		for i in n:
			for j in n:
				if n == 3 and i == 1 and j == 1:
					continue
				var c := w / n
				m.bloc(t * Transform3D(Basis(Vector3.UP, m.r(-0.012, 0.012)), Vector3(-w + c * (2 * i + 1), e[1] + hh + m.r(-0.012, 0.012), -w + c * (2 * j + 1))), Vector3(c - 0.006, hh, c - 0.006), 0.035, m.taille(), 1.0, 1.0, 0.01)
	m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, -1.2, 0)), Vector3(1.4, 1.1, 1.4), 0.0, m.teinte())
	# socle a niche
	m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, 1.22, 0)), Vector3(0.42, 0.42, 0.42), 0.04, m.taille(), 1.0, 0.9)
	m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, 1.69, 0)), Vector3(0.47, 0.06, 0.47), 0.03, m.taille())
	# fut octogonal a ecots (branches coupees)
	var fut := m.taille()
	m.nouvelle_pierre()
	var o := PI / 8.0
	m.anneaux(t, [m.cercle(1.72, 0.20, 0.20, 8, o), m.cercle(1.95, 0.155, 0.155, 8, o), m.cercle(3.1, 0.14, 0.14, 8, o), m.cercle(4.15, 0.125, 0.125, 8, o)], fut, 1.0, false)
	if m.q == 0:
		for k in 9:
			var a := k * 2.4 + 0.5
			var y := 2.15 + k * 0.225
			var d := Vector3(cos(a), 0.75, sin(a)).normalized()
			m.tube(t, [Vector3(cos(a) * 0.09, y, sin(a) * 0.09), Vector3(0, y, 0) + d * 0.20, Vector3(0, y, 0) + d * 0.235], [0.062, 0.055, 0.045], 7, fut)
	# console des deux saints
	m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, 4.22, 0)), Vector3(0.24, 0.10, 0.20), 0.03, fut)
	m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, 4.33, 0)), Vector3(0.72, 0.065, 0.17), 0.03, fut)
	if m.q == 0:
		for s in [-1.0, 1.0]:
			m.tube(t, [Vector3(s * 0.10, 4.02, 0), Vector3(s * 0.32, 4.13, 0), Vector3(s * 0.55, 4.28, 0)], [0.09, 0.085, 0.07], 7, fut)
	# croix
	m.anneaux(t, [m.cercle(4.38, 0.115, 0.10, 8, o), m.cercle(6.05, 0.09, 0.085, 8, o), m.cercle(6.10, 0.12, 0.11, 8, o), m.cercle(6.20, 0.10, 0.10, 8, o)], fut, 1.0, false)
	var bt := t * Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(0, 5.62, 0))
	m.anneaux(bt, [m.cercle(-0.72, 0.10, 0.09, 8, o), m.cercle(-0.64, 0.08, 0.075, 8, o), m.cercle(0.64, 0.08, 0.075, 8, o), m.cercle(0.72, 0.10, 0.09, 8, o)], fut, 1.0, false)
	if m.q > 1:
		return
	for s in [-1.0, 1.0]:
		_statue(m, t * Transform3D(Basis(Vector3.UP, -s * 0.35), Vector3(s * 0.53, 4.39, 0.02)), 0.86)
	# Christ, use par le vent
	var ct := t * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.10))
	var n := 10 if m.q == 0 else 5
	m.anneaux(ct, [m.cercle(4.62, 0.045, 0.05, n, 0, 0, 0.05), m.cercle(4.72, 0.05, 0.05, n, 0, 0, 0.03), m.cercle(4.95, 0.075, 0.07, n, 0, 0.02, 0.05), m.cercle(5.10, 0.095, 0.075, n, 0, 0.01, 0.03, 0.08, 5), m.cercle(5.22, 0.10, 0.075, n, 0, 0, 0.02, 0.08, 5), m.cercle(5.30, 0.075, 0.06, n, 0, 0, 0.02), m.cercle(5.48, 0.105, 0.075, n, 0, 0, 0.03), m.cercle(5.58, 0.10, 0.065, n, 0, 0, 0.02), m.cercle(5.62, 0.035, 0.04, n, 0, 0.01, 0.03), m.cercle(5.67, 0.045, 0.055, n, 0, 0.025, 0.05), m.cercle(5.75, 0.058, 0.065, n, 0, 0.035, 0.055), m.cercle(5.82, 0.035, 0.04, n, 0, 0.035, 0.045)], fut)
	if m.q == 0:
		for s in [-1.0, 1.0]:
			m.tube(ct, [Vector3(s * 0.07, 5.55, 0.02), Vector3(s * 0.28, 5.57, 0.02), Vector3(s * 0.50, 5.66, 0.0), Vector3(s * 0.57, 5.68, 0.0)], [0.04, 0.034, 0.027, 0.02], 6, fut)

# ------------------------------------------------------------------ enclos

const TRACE := [Vector2(-1.9, -17.4), Vector2(-6.5, -17.0), Vector2(-10.2, -15.8), Vector2(-11.6, -12.6), Vector2(-12.0, -6.0), Vector2(-11.8, 1.0), Vector2(-11.4, 7.5), Vector2(-9.6, 11.6), Vector2(-5.0, 13.4), Vector2(2.0, 13.6), Vector2(8.6, 12.8), Vector2(12.0, 9.8), Vector2(12.8, 3.0), Vector2(12.6, -5.0), Vector2(12.0, -12.2), Vector2(9.8, -15.9), Vector2(6.0, -17.2), Vector2(1.9, -17.4)]

static func _trace(pas: float) -> Array:
	var o := []
	var c := Curve2D.new()
	for i in TRACE.size():
		var a: Vector2 = TRACE[maxi(i - 1, 0)]
		var b: Vector2 = TRACE[mini(i + 1, TRACE.size() - 1)]
		var tg := (b - a) / 6.0
		c.add_point(TRACE[i], -tg, tg)
	var L := c.get_baked_length()
	var n := roundi(L / pas)
	for i in n + 1:
		o.append(c.sample_baked(L * i / n))
	return o

static func _normale(pts: Array, i: int) -> Vector3:
	var d: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
	return Vector3(d.y, 0, -d.x)

static func _enclos(m: Kit.Maille, sol: Callable) -> void:
	var pts := _trace([1.55, 4.6, 9.0][m.q])
	var ep := 0.29
	m.dessous = false
	var bruit := FastNoiseLite.new()
	bruit.seed = 9
	bruit.frequency = 0.16
	var hpt := func(p: Vector2) -> float:
		var br := 1.0 - 0.62 * exp(-pow(p.distance_to(Vector2(-11.9, -3.0)) / 1.7, 2.0)) - 0.45 * exp(-pow(p.distance_to(Vector2(12.4, 8.0)) / 1.3, 2.0))
		return (1.12 + 0.16 * bruit.get_noise_2dv(p)) * br
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ya := _y(sol, a.x, a.y)
		var yb := _y(sol, b.x, b.y)
		var L := a.distance_to(b)
		var ux := Vector3(b.x - a.x, yb - ya, b.y - a.y) / L
		var na := _normale(pts, i)
		var nb := _normale(pts, i + 1)
		var nz := Vector3(ux.z, 0, -ux.x).normalized()
		var ha: float = hpt.call(a)
		var hb: float = hpt.call(b)
		var hm := (ha + hb) * 0.5
		for s in [-1.0, 1.0]:
			var pa: Vector3 = Vector3(a.x, ya, a.y) + na * s * ep
			var pb: Vector3 = Vector3(b.x, yb, b.y) + nb * s * ep
			var Ls := Vector2(pb.x - pa.x, pb.z - pa.z).length()
			var f := Transform3D(Basis((pb - pa) / Ls, Vector3.UP + nz * s * -0.09, nz * s), pa)
			# joints decales d'un rang a l'autre : pas de couture verticale entre troncons
			var bord := func(v: float, k: int, x0: float) -> float:
				return x0 + (0.17 * sin(v * 6.0 + k * 2.4 + s) if m.q == 0 and k > 0 and k < pts.size() - 1 else 0.0)
			# rangs propres a ce troncon, pierres de lande plus grosses au pied
			var ass := PackedFloat32Array([-1.6, -0.12])
			if m.q == 2:
				ass = PackedFloat32Array([-1.6, hm])
			else:
				for y in [0.21, 0.50, 0.76, 1.0]:
					if y < hm - 0.09:
						ass.append(y)
				ass.append(hm)
			var q0 := m.q
			m.mur(f, ass, -1.6, hm, bord.bind(i, 0.0), bord.bind(i + 1, Ls), [], {"l": [0.66, 0.9, 5.0][q0], "s": 0.06})
		# couronnement : pierres posees de chant ou a plat
		var x := 0.0
		while x < L - 0.05:
			var w: float = minf(m.r(0.5, 1.0) if m.q == 0 else L, L - x)
			var yy := lerpf(ha, hb, (x + w * 0.5) / L)
			var pc := Vector3(a.x, ya, a.y) + ux * (x + w * 0.5) + Vector3.UP * (hm * 0.6 + yy * 0.4 + 0.045)
			var bb := Basis(ux.normalized(), Vector3.UP, ux.normalized().cross(Vector3.UP).normalized())
			bb = bb * Basis.from_euler(Vector3(m.r(-0.08, 0.08), m.r(-0.10, 0.10), m.r(-0.05, 0.05)) * (1.0 if m.q == 0 else 0.0))
			m.bloc(Transform3D(bb, pc), Vector3(w * 0.5, m.r(0.07, 0.12), ep + m.r(-0.02, 0.05)), 0.04, m.teinte(), 1.0, 0.94, 0.022 if m.q == 0 else 0.0)
			x += w
	# piliers de l'entree, face au large
	for s in [-1.0, 1.0]:
		var o := Vector3(s * 1.62, _y(sol, s * 1.62, -17.4), -17.4)
		var n := 6 if m.q == 0 else 1
		for k in n:
			var h := 2.0 / n
			m.bloc(Transform3D(Basis(Vector3.UP, m.r(-0.02, 0.02)), o + Vector3.UP * (h * (k + 0.5) - 0.15)), Vector3(0.31, h * 0.5 - 0.004, 0.31), 0.035, m.taille(), 1.0, 1.0, 0.008)
		m.bloc(Transform3D(Basis.IDENTITY, o + Vector3.UP * -0.9), Vector3(0.3, 0.8, 0.3), 0.0, m.teinte())
		m.bloc(Transform3D(Basis.IDENTITY, o + Vector3.UP * 1.92), Vector3(0.38, 0.07, 0.38), 0.03, m.taille())
		m.bloc(Transform3D(Basis.IDENTITY, o + Vector3.UP * 2.14), Vector3(0.33, 0.15, 0.33), 0.03, m.taille(), 1.0, 0.45)
		if m.q == 0:
			m.anneaux(Transform3D(Basis.IDENTITY, o + Vector3.UP * 2.28), [m.cercle(0, 0.08, 0.08, 9), m.cercle(0.06, 0.16, 0.16, 9), m.cercle(0.17, 0.19, 0.19, 9), m.cercle(0.28, 0.13, 0.13, 9), m.cercle(0.33, 0.04, 0.04, 9)], m.taille())
	if m.q > 0:
		return
	# pierres tombees des breches
	for e in [[Vector2(-12.7, -3.0), 13, 1.3], [Vector2(13.2, 8.0), 8, 1.0], [Vector2(-11.2, -3.2), 7, 1.0]]:
		for i in e[1]:
			var p: Vector2 = e[0] + Vector2(m.rng.randfn(0, 0.45), m.rng.randfn(0, 0.8)) * e[2]
			var s := m.r(0.10, 0.24)
			m.bloc(Transform3D(Basis.from_euler(Vector3(m.r(-0.5, 0.5), m.r(0, TAU), m.r(-0.5, 0.5))), Vector3(p.x, _y(sol, p.x, p.y) + s * 0.35, p.y)), Vector3(s * m.r(1.0, 1.7), s * m.r(0.6, 0.9), s), s * 0.25, m.teinte(), 1.0, 0.88, s * 0.12)
	# allee de dalles usees, du portail a la porte
	var z := -17.3
	while z < ZF - 1.5:
		var h := m.r(0.45, 0.8)
		var x := -0.95 + m.r(-0.1, 0.1)
		while x < 0.8:
			var w := m.r(0.45, 0.95)
			var px := x + w * 0.5 + sin(z * 0.7) * 0.12
			m.bloc(Transform3D(Basis.from_euler(Vector3(m.r(-0.02, 0.02), m.r(-0.05, 0.05), m.r(-0.02, 0.02))), Vector3(px, _y(sol, px, z) - 0.03 + m.r(-0.012, 0.012), z + h * 0.5)), Vector3(w * 0.5 - 0.03, 0.07, h * 0.5 - 0.03), 0.03, m.teinte(), 1.0, 1.0, 0.03)
			x += w
		z += h
	# trois vieilles stèles penchees contre le muret
	for e in [[Vector2(9.6, -11.0), 0.95, 0.10], [Vector2(9.9, -8.6), 0.75, -0.14], [Vector2(9.5, -6.4), 1.15, 0.06]]:
		var p: Vector2 = e[0]
		var h: float = e[1]
		var t := Transform3D(Basis.from_euler(Vector3(e[2], 1.5 + e[2], e[2] * 0.8)), Vector3(p.x, _y(sol, p.x, p.y), p.y))
		m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.3, 0)), Vector3(0.12, h * 0.75, 0.085), 0.03, m.taille(), 1.0, 0.85, 0.012)
		m.bloc(t * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.72, 0)), Vector3(0.33, 0.10, 0.08), 0.03, m.taille(), 1.0, 1.0, 0.012)

static func _pieds(sol: Callable, sd: int) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = 40 + sd
	var o := []
	var pose := func(x: float, z: float) -> void: o.append(Vector3(x, _y(sol, x, z) - 0.02, z))
	for p in _trace(0.42):
		for s in [-1.0, 1.0]:
			if g.randf() < 0.75:
				var d: Vector2 = (p as Vector2).normalized() * s * g.randf_range(0.36, 0.60)
				pose.call(p.x + d.x, p.y + d.y)
	for i in 150:
		var s := -1.0 if g.randf() < 0.55 else 1.0
		var z := g.randf_range(ZF, ZR)
		if s > 0.0 and z > 1.2 and z < 5.8:
			continue
		if s < 0.0 and absf(z + 2.35) < 0.6:
			continue
		pose.call(s * (HX + g.randf_range(0.14, 0.45)), z)
	for i in 50:
		pose.call(g.randf_range(-HX, HX), ZR + g.randf_range(0.14, 0.45))
	for i in 30:
		pose.call(HX + 3.2 + g.randf_range(0.12, 0.4), g.randf_range(1.3, 5.7))
	for i in 60:
		var a := g.randf() * TAU
		pose.call(-6.0 + cos(a) * g.randf_range(1.55, 2.1), -11.6 + sin(a) * g.randf_range(1.55, 2.1))
	for i in 170:
		pose.call(g.randf_range(-1.35, 1.35), g.randf_range(-17.0, -9.2))
	return o
