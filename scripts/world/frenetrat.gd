extends RefCounted
## Relief de Frénétrat (falaises de craie normandes) : trait de côte, plages, île du phare.
## Fonctions statiques utilisées par terrain.gd (préchargé, pas de class_name).
## Nord = -Z (la mer), est = +X. La grande plage est vers z = 0, entre x = -200 et 170.

## Trait de côte du continent (x croissant -> z), interpolé sans dépassement (PCHIP).
## Deux pointes : pointe d'Amont à l'ouest (-680, -628), pointe du Phare à l'est (585, -615).
## Trois plages : grande plage (centre), anse des Galets (ouest), plage de l'Est.
const SHORE := [
	Vector2(-1700.0, -1300.0), Vector2(-1350.0, -1170.0), Vector2(-1150.0, -900.0),
	Vector2(-1020.0, -600.0), Vector2(-930.0, -480.0), Vector2(-850.0, -500.0),
	Vector2(-790.0, -560.0), Vector2(-735.0, -612.0), Vector2(-682.0, -630.0),
	Vector2(-632.0, -606.0), Vector2(-585.0, -525.0), Vector2(-545.0, -430.0),
	Vector2(-510.0, -365.0), Vector2(-468.0, -338.0), Vector2(-425.0, -348.0),
	Vector2(-385.0, -378.0), Vector2(-350.0, -360.0), Vector2(-305.0, -285.0),
	Vector2(-252.0, -170.0), Vector2(-205.0, -62.0), Vector2(-140.0, -14.0),
	Vector2(-40.0, 4.0), Vector2(75.0, -2.0), Vector2(165.0, -30.0),
	Vector2(232.0, -92.0), Vector2(300.0, -190.0), Vector2(378.0, -290.0),
	Vector2(448.0, -382.0), Vector2(505.0, -482.0), Vector2(546.0, -570.0),
	Vector2(585.0, -616.0), Vector2(625.0, -604.0), Vector2(663.0, -530.0),
	Vector2(702.0, -432.0), Vector2(745.0, -362.0), Vector2(796.0, -336.0),
	Vector2(850.0, -352.0), Vector2(905.0, -420.0), Vector2(980.0, -560.0),
	Vector2(1080.0, -760.0), Vector2(1250.0, -1050.0), Vector2(1700.0, -1330.0),
]
## Plages : (x début, x fin) ; le sable remplace la roche entre les deux, fondu de 35 m.
const BEACHES := [Vector2(-215.0, 175.0), Vector2(-512.0, -418.0), Vector2(730.0, 862.0)]
## Hauteur des falaises le long de la côte (x -> m) : caps hauts, pointes qui s'abaissent vers la mer.
const CLIFF_H := [
	Vector2(-1700.0, 34.0), Vector2(-1000.0, 30.0), Vector2(-850.0, 24.0), Vector2(-740.0, 20.0),
	Vector2(-680.0, 13.0), Vector2(-610.0, 20.0), Vector2(-540.0, 16.0), Vector2(-465.0, 8.0),
	Vector2(-390.0, 22.0), Vector2(-300.0, 28.0), Vector2(-200.0, 14.0), Vector2(0.0, 10.0),
	Vector2(180.0, 16.0), Vector2(260.0, 34.0), Vector2(400.0, 44.0), Vector2(520.0, 40.0),
	Vector2(585.0, 26.0), Vector2(650.0, 36.0), Vector2(720.0, 18.0), Vector2(800.0, 8.0),
	Vector2(880.0, 26.0), Vector2(1000.0, 44.0), Vector2(1700.0, 40.0),
]

## Île du phare : tête ronde et haute à l'ouest (le phare), corps allongé vers l'est-sud-est,
## queue basse, anse de sable côté sud (abritée, face à la pointe du Phare).
const ISLE_HEAD := Vector3(548.0, -935.0, 58.0)
const ISLE_BODY := Vector2(628.0, -893.0)
const ISLE_AXIS := Vector2(0.86, 0.51)
const ISLE_AB := Vector2(108.0, 44.0)
const ISLE_TAIL := Vector3(722.0, -841.0, 28.0)
const ISLE_COVE := Vector3(603.0, -838.0, 31.0)
const ISLE_BOX := Rect2(320.0, -1190.0, 660.0, 520.0)

static var _m := PackedFloat32Array()
static var _ch_m := PackedFloat32Array()

## Pentes PCHIP (Fritsch-Carlson) d'une suite de points.
static func _slopes(pts: Array) -> PackedFloat32Array:
	var n := pts.size()
	var d := PackedFloat32Array()
	d.resize(n - 1)
	for i in n - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		d[i] = (b.y - a.y) / (b.x - a.x)
	var m := PackedFloat32Array()
	m.resize(n)
	m[0] = d[0]
	m[n - 1] = d[n - 2]
	for i in range(1, n - 1):
		if d[i - 1] * d[i] <= 0.0:
			m[i] = 0.0
		else:
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			var c: Vector2 = pts[i + 1]
			var w1 := 2.0 * (c.x - b.x) + (b.x - a.x)
			var w2 := (c.x - b.x) + 2.0 * (b.x - a.x)
			m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
	return m

## Valeur (x) et dérivée (y) de la courbe PCHIP en x.
static func _eval(pts: Array, m: PackedFloat32Array, x: float) -> Vector2:
	var n := pts.size()
	var p0: Vector2 = pts[0]
	if x <= p0.x:
		return Vector2(p0.y + m[0] * (x - p0.x), m[0])
	var pl: Vector2 = pts[n - 1]
	if x >= pl.x:
		return Vector2(pl.y + m[n - 1] * (x - pl.x), m[n - 1])
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if (pts[mid] as Vector2).x <= x:
			lo = mid
		else:
			hi = mid
	var a: Vector2 = pts[lo]
	var b: Vector2 = pts[hi]
	var h := b.x - a.x
	var t := (x - a.x) / h
	var t2 := t * t
	var t3 := t2 * t
	var v := (2.0 * t3 - 3.0 * t2 + 1.0) * a.y + (t3 - 2.0 * t2 + t) * h * m[lo] \
		+ (-2.0 * t3 + 3.0 * t2) * b.y + (t3 - t2) * h * m[hi]
	var dv := ((6.0 * t2 - 6.0 * t) * a.y + (3.0 * t2 - 4.0 * t + 1.0) * h * m[lo] \
		+ (-6.0 * t2 + 6.0 * t) * b.y + (3.0 * t2 - 2.0 * t) * h * m[hi]) / h
	return Vector2(v, dv)

static func _init_tables() -> void:
	if _m.size() == 0:
		_m = _slopes(SHORE)
		_ch_m = _slopes(CLIFF_H)

## Trait de côte de base (sans découpe) en x : Vector2(z, dz/dx).
static func shore(x: float) -> Vector2:
	_init_tables()
	return _eval(SHORE, _m, x)

## Distance vraie (m) au trait de côte de base, sur une grille de 20 m (calculée une fois) :
## sert au fond du large, que la distance « verticale » déformerait au droit des pointes.
const DG_X0 := -1700.0
const DG_Z0 := -1700.0
const DG_STEP := 20.0
const DG_W := 171
const DG_H := 131
static var _dg := PackedFloat32Array()

static func _build_dg() -> void:
	var n := DG_W * DG_H
	var near := PackedVector2Array()
	near.resize(n)
	var best := PackedFloat32Array()
	best.resize(n)
	best.fill(INF)
	var xx := DG_X0
	while xx <= DG_X0 + DG_STEP * (DG_W - 1):
		var c := Vector2(xx, shore(xx).x)
		var gi := int(round((c.x - DG_X0) / DG_STEP))
		var gj := int(round((c.y - DG_Z0) / DG_STEP))
		for dj in range(-1, 2):
			for di in range(-1, 2):
				var i := gi + di
				var j := gj + dj
				if i < 0 or j < 0 or i >= DG_W or j >= DG_H:
					continue
				var k := j * DG_W + i
				var dd := c.distance_squared_to(Vector2(DG_X0 + i * DG_STEP, DG_Z0 + j * DG_STEP))
				if dd < best[k]:
					best[k] = dd
					near[k] = c
		xx += 4.0
	# balayages 8SSEDT : lignes descendantes puis montantes, chaque ligne dans les deux sens
	for pass_i in 2:
		var sg := 1 if pass_i == 0 else -1
		for jj in DG_H:
			var j := jj if sg > 0 else DG_H - 1 - jj
			for ii in DG_W:
				var i := ii if sg > 0 else DG_W - 1 - ii
				for o: Vector2i in [Vector2i(-sg, 0), Vector2i(0, -sg), Vector2i(-sg, -sg), Vector2i(sg, -sg)]:
					_dg_try(near, best, i, j, i + o.x, j + o.y)
			for ii in DG_W:
				var i := DG_W - 1 - ii if sg > 0 else ii
				_dg_try(near, best, i, j, i + sg, j)
	_dg.resize(n)
	for k in n:
		_dg[k] = sqrt(best[k])

static func _dg_try(near: PackedVector2Array, best: PackedFloat32Array, i: int, j: int, ni: int, nj: int) -> void:
	if ni < 0 or nj < 0 or ni >= DG_W or nj >= DG_H:
		return
	var nk := nj * DG_W + ni
	if best[nk] == INF:
		return
	var k := j * DG_W + i
	var dd := near[nk].distance_squared_to(Vector2(DG_X0 + i * DG_STEP, DG_Z0 + j * DG_STEP))
	if dd < best[k]:
		best[k] = dd
		near[k] = near[nk]

## Distance vraie au trait de côte de base (bilinéaire).
static func coast_dist(x: float, z: float) -> float:
	if _dg.size() == 0:
		_build_dg()
	var u := clampf((x - DG_X0) / DG_STEP, 0.0, DG_W - 1.001)
	var v := clampf((z - DG_Z0) / DG_STEP, 0.0, DG_H - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var k := j * DG_W + i
	return lerpf(lerpf(_dg[k], _dg[k + 1], fu), lerpf(_dg[k + DG_W], _dg[k + DG_W + 1], fu), fv)

## Hauteur des falaises en x.
static func cliff_h(x: float) -> float:
	_init_tables()
	return _eval(CLIFF_H, _ch_m, x).x

## Part de plage en x : 1 sur le sable, 0 le long des falaises.
static func beach_k(x: float) -> float:
	var k := 0.0
	for b: Vector2 in BEACHES:
		k = maxf(k, smoothstep(b.x - 35.0, b.x + 5.0, x) * (1.0 - smoothstep(b.y - 5.0, b.y + 35.0, x)))
	return k

## Part de plage pour le relief à terre : la valleuse derrière chaque plage se referme vers
## l'intérieur des terres (d = distance à la côte, m).
static func valley_k(x: float, d: float) -> float:
	var nar := maxf(d - 40.0, 0.0) * 0.42
	var k := 0.0
	for b: Vector2 in BEACHES:
		var a := b.x + nar
		var e := b.y - nar
		if e - a < 10.0:
			continue
		k = maxf(k, smoothstep(a - 45.0, a + 10.0, x) * (1.0 - smoothstep(e - 10.0, e + 45.0, x)))
	return k

static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

## Distance signée au bord de l'île (m, < 0 sur l'île), sans le bruit du rivage.
static func isle_sd(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d_head := p.distance_to(Vector2(ISLE_HEAD.x, ISLE_HEAD.y)) - ISLE_HEAD.z
	var q := p - ISLE_BODY
	var u := q.dot(ISLE_AXIS)
	var v := q.dot(Vector2(-ISLE_AXIS.y, ISLE_AXIS.x))
	var qe := Vector2(u / ISLE_AB.x, v / ISLE_AB.y)
	var ke := maxf(qe.length(), 1e-4)
	var d_body := Vector2(u, v).length() * (1.0 - 1.0 / ke)
	var d_tail := p.distance_to(Vector2(ISLE_TAIL.x, ISLE_TAIL.y)) - ISLE_TAIL.z
	var d := _smin(_smin(d_head, d_body, 30.0), d_tail, 24.0)
	# anse de sable creusée côté sud
	var d_cove := ISLE_COVE.z - p.distance_to(Vector2(ISLE_COVE.x, ISLE_COVE.y))
	return -_smin(-d, -d_cove, 10.0)

## Part de l'anse (plage) de l'île au point : 1 dans l'anse.
static func isle_cove_k(x: float, z: float) -> float:
	var r := Vector2(x, z).distance_to(Vector2(ISLE_COVE.x, ISLE_COVE.y))
	return 1.0 - smoothstep(ISLE_COVE.z + 10.0, ISLE_COVE.z + 48.0, r)

## Hauteur du relief de l'île (et de son plateau sous-marin), -INF loin d'elle.
## n = bruit (-1..1) du rivage, n2 = bruit fin.
static func isle_height(x: float, z: float, n: float, n2: float) -> float:
	if not ISLE_BOX.has_point(Vector2(x, z)):
		return -INF
	var sd := isle_sd(x, z) + n * 7.0
	var cove := isle_cove_k(x, z)
	var hd := Vector2(x, z).distance_squared_to(Vector2(ISLE_HEAD.x, ISLE_HEAD.y))
	# sommet de la tête (le phare) ~23 m, corps 9-12 m, queue basse
	var top := 6.0 + 17.0 * exp(-hd / 6400.0) + 4.0 * exp(-Vector2(x, z).distance_squared_to(ISLE_BODY) / 4000.0)
	top *= 1.0 - 0.75 * cove
	if sd > 0.0:
		# fond autour de l'île : tombe vite au pied des falaises, en pente douce devant l'anse
		var k := lerpf(0.13, 0.05, cove)
		return lerpf(-1.6, -0.4, cove) - sd * k - maxf(sd - 70.0, 0.0) * 0.12 + n2 * 0.6
	var inner := -sd
	# falaise : monte sur ~12 m ; anse : plage de sable puis pente herbeuse
	var cliff := lerpf(0.2, top, smoothstep(0.0, 12.0, inner))
	var sand := minf(inner * 0.045, 2.4) + clampf((inner - 50.0) * 0.14, 0.0, top)
	var h := lerpf(cliff, minf(sand, top + 2.0), cove)
	h += n2 * 1.4 * smoothstep(4.0, 20.0, inner) * (1.0 - cove * 0.7)
	return h

## Part de roche du relief de l'île (couleur du maillage) : 0 sur l'anse.
static func isle_rock(x: float, z: float) -> float:
	if not ISLE_BOX.has_point(Vector2(x, z)):
		return 0.0
	var sd := isle_sd(x, z)
	if sd > 60.0:
		return 0.0
	return 1.0 - isle_cove_k(x, z)
