extends RefCounted
## Eau repoussée par les bateaux à moteur, d'après photos et études (26 déc., remi : « pas du tout réaliste », « regarde s'il
## y a des études sur comment reproduire avec des fonctions »).
##
##  - Chaque bateau a une place : 0 et 1 pour les ferries, 2 à 6 pour les zodiacs. Même forme pour tous, réglages par famille.
##  - Contre la coque : bourrelet devant l'étrave, puis lame d'étrave qui s'ouvre et s'écroule vite. Bosse derrière l'hélice.
##  - Plus loin : petites crêtes lisses décalées, en V. Formules de Kelvin : au point (s derrière l'étrave, d de côté), la
##    vague qui s'y trouve a T = (1 + racine(1 - 8 r²)) / 4r, r = d / s, sa phase vaut k0 racine(1 + T²) (s - d T), son nombre
##    d'onde k0 (1 + T²), avec k0 = g / U². Une coque ne lève pas de vague plus courte qu'elle (KC) : le V d'un bateau rapide
##    se resserre donc tout seul (Darmon, Benzaquen et Raphaël, arXiv 1309.6751).
##  - Dessiné par ocean.gdshader (boat_wake), ressenti par la planche, les IA et la caméra (WaveField.sample -> bump) avec
##    les mêmes formules : on saute sur ce qu'on voit. Toute retouche se fait des DEUX côtés.
## Utilisé par preload, sans class_name.

const FERRIES := 2
const ZODIACS := 5
const SLOTS := FERRIES + ZODIACS
const N := 16                    # points par bateau, le premier est l'étrave

# --- réglages [ferry, zodiac], identiques à ocean.gdshader (BW_*) -------------------------------------------------------
const U: Array[float] = [10.0, 15.0]        # m/s : vitesse de croisière
const OFF_W: Array[float] = [5.4, 1.15]     # m : écart de la lame d'étrave le long de la coque
const OFF_R: Array[float] = [1.5, 5.0]      # 1/s : vitesse à laquelle cet écart s'ouvre
const OFF_V: Array[float] = [1.3, 1.5]      # m/s : ouverture ensuite
const SG_0: Array[float] = [1.7, 0.6]       # m : largeur de la lame
const SG_A: Array[float] = [0.35, 0.5]      # m/s
const H: Array[float] = [1.5, 0.45]          # m : hauteur de la lame
const RISE: Array[float] = [0.9, 0.2]       # s : montée le long de la coque
const DECAY: Array[float] = [3.2, 1.0]      # s
const KA: Array[float] = [1.5, 1.7]        # m : force des vagues de Kelvin
const KC: Array[float] = [0.8, 1.2]         # rad/m : vagues les plus courtes que la coque sait lever
const KM: Array[float] = [0.15, 0.6]        # rad/m : les plus longues, à peine levées
const KS: Array[float] = [60.0, 22.0]       # m : distance d'étalement
const KR: Array[float] = [0.3535, 0.26]      # ouverture du V (d / s) : 19,5 degrés, moins pour un bateau qui plane
const STERN: Array[float] = [42.0, 4.0]     # m entre l'étrave et l'hélice
const HUMP: Array[float] = [0.45, 0.2]      # m : bosse derrière l'hélice
const HUMP_L: Array[float] = [6.0, 1.8]     # m : sa longueur
const HUMP_W: Array[float] = [3.6, 0.75]    # m : sa largeur
const LIFE: Array[float] = [17.0, 5.5]      # s
const STEP: Array[float] = [12.0, 6.0]      # m entre deux points
const BOW_H: Array[float] = [0.9, 0.3]      # m : bourrelet devant l'étrave
const BOW_S: Array[float] = [0.8, 0.3]      # échelle du croissant

const SEA_ONLY := -2             # skip : la mer nue, sans aucun bateau
## Place à ignorer dans bump() : un bateau ne flotte pas sur sa propre vague. -1 = aucune.
static var skip := -1

static var _pts: Array[PackedVector4Array] = _empty()   # x, z, âge, force
static var _bow: Array[Vector4] = [Vector4(), Vector4(), Vector4(), Vector4(), Vector4(), Vector4(), Vector4()]   # cap x, z, force, 0
static var _box: Array[Rect2] = [Rect2(), Rect2(), Rect2(), Rect2(), Rect2(), Rect2(), Rect2()]
static var _live := 0
static var _dirty := false

## Trace d'un bateau : points posés tous les STEP mètres, le plus récent en premier.
class Trail extends RefCounted:
	var pts: Array[Vector4] = []   # x, z, instant, force

	func add(fam: int, bow: Vector2, now: float, k: float) -> void:
		if pts.is_empty() or bow.distance_to(Vector2(pts[0].x, pts[0].y)) >= STEP[fam]:
			pts.push_front(Vector4(bow.x, bow.y, now, k))
		while pts.size() > N - 1 or (not pts.is_empty() and now - pts[-1].z > LIFE[fam]):
			pts.pop_back()

static func _empty() -> Array[PackedVector4Array]:
	var a: Array[PackedVector4Array] = []
	for i in SLOTS:
		a.append(PackedVector4Array())
	return a

static func family(slot: int) -> int:
	return 0 if slot < FERRIES else 1

static func offset(fam: int, age: float) -> float:
	return OFF_W[fam] * (1.0 - exp(-age * OFF_R[fam])) + OFF_V[fam] * age

static func width(fam: int, age: float) -> float:
	return SG_0[fam] + SG_A[fam] * age

## Demi-largeur au-delà de laquelle l'eau n'est plus touchée.
static func reach(fam: int, age: float) -> float:
	return maxf(offset(fam, age) + 3.0 * width(fam, age), 2.2 + (KR[fam] + 0.055) * U[fam] * age)

## Met à jour un bateau. bow : étrave à la flottaison ; k : force du sillage (0..1,2) ; bow_k : force du bourrelet d'étrave.
static func set_boat(slot: int, trail: Trail, bow: Vector2, dir: Vector2, now: float, k: float, bow_k: float) -> void:
	var fam := family(slot)
	var a := PackedVector4Array([Vector4(bow.x, bow.y, 0.0, k)])
	var r := Rect2(bow, Vector2.ZERO).grow(14.0 * BOW_S[fam])
	for q in trail.pts:
		var age := maxf(now - q.z, 0.0)
		a.append(Vector4(q.x, q.y, age, q.w))
		r = r.merge(Rect2(Vector2(q.x, q.y), Vector2.ZERO).grow(reach(fam, age)))
	_pts[slot] = a
	_bow[slot] = Vector4(dir.x, dir.y, bow_k, 0.0)
	_box[slot] = r
	_live |= 1 << slot
	_dirty = true

static func clear(slot: int) -> void:
	if _live & (1 << slot):
		_live &= ~(1 << slot)
		_pts[slot] = PackedVector4Array()
		_dirty = true

static func clear_all() -> void:
	for i in SLOTS:
		clear(i)
	skip = -1

## Envoie les traces à la mer (une fois par image, après la mise à jour des bateaux).
static func push(mat: ShaderMaterial) -> void:
	if not _dirty or mat == null:
		return
	_dirty = false
	var all := PackedVector4Array()
	all.resize(SLOTS * N)
	var boxes := PackedVector4Array()
	var bows := PackedVector4Array()
	var ns := PackedInt32Array()
	for i in SLOTS:
		var a := _pts[i]
		for j in a.size():
			all[i * N + j] = a[j]
		ns.append(a.size())
		var r := _box[i]
		boxes.append(Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
		bows.append(_bow[i])
	mat.set_shader_parameter("bw_pts", all)
	mat.set_shader_parameter("bw_box", boxes)
	mat.set_shader_parameter("bw_bow", bows)
	mat.set_shader_parameter("bw_n", ns)
	mat.set_shader_parameter("bw_on", _live != 0)

## Vagues au point (s derrière l'étrave, d de côté) : hauteur, pente vers l'arrière, pente vers le côté. e : force (0..1).
static func _waves(f: int, s: float, d: float, age: float, e: float) -> Vector3:
	var out := Vector3.ZERO
	# lame d'étrave
	var sg := width(f, age)
	var u := (d - offset(f, age)) / sg
	if absf(u) < 3.5:
		var h := H[f] * e * smoothstep(0.0, RISE[f], age) * exp(-age / DECAY[f] - 0.5 * u * u)
		out.x += h
		out.z -= u / sg * h
	# bosse derrière l'hélice
	var v := (s - STERN[f] - HUMP_L[f] * 1.4) / HUMP_L[f]
	var w := d / HUMP_W[f]
	if absf(v) < 2.5 and w < 2.5:
		var h := HUMP[f] * e * exp(-v * v - w * w)
		out += Vector3(h, -2.0 * v / HUMP_L[f] * h, -2.0 * w / HUMP_W[f] * h)
	# crêtes en V de Kelvin
	var r := clampf(d / maxf(s, 0.5), 0.02, 0.35355)
	var t := (1.0 + sqrt(maxf(1.0 - 8.0 * r * r, 0.0))) / (4.0 * r)
	var k0 := 9.81 / (U[f] * U[f])
	var c := sqrt(1.0 + t * t)
	var k := k0 * c * c
	var q := k / KC[f]
	if q < 2.6:
		var over := maxf(d - KR[f] * s, 0.0) / (1.0 + 0.025 * s)
		var a := KA[f] * e * k / (k + KM[f]) * exp(-q * q - over * over) * smoothstep(0.0, KS[f] * 0.6, s) / sqrt(1.0 + s / KS[f])
		a = minf(a, 0.3 / k)
		var ph := k0 * c * (s - d * t)
		var dh := -a * (sin(ph) + 0.4 * sin(2.0 * ph)) * k / c
		out += Vector3(a * (cos(ph) + 0.2 * cos(2.0 * ph)), dh, -dh * t)
	return out

## (hauteur, pente en x, pente en z) de l'eau repoussée au point (x, z). Appelé par WaveField.sample().
static func bump(x: float, z: float) -> Vector3:
	var out := Vector3.ZERO
	if _live == 0 or skip == SEA_ONLY:
		return out
	var p := Vector2(x, z)
	for i in SLOTS:
		if i == skip or not (_live & (1 << i)) or not _box[i].has_point(p):
			continue
		var f := 0 if i < FERRIES else 1
		var a := _pts[i]
		# bourrelet poussé devant l'étrave
		var bw := _bow[i]
		if bw.z > 0.01:
			var s := BOW_S[f]
			var dir := Vector2(bw.x, bw.y)
			var q0 := (p - Vector2(a[0].x, a[0].y)) / s
			var l := q0.dot(Vector2(-dir.y, dir.x))
			var b := (q0.dot(dir) - 2.0 + 0.16 * l * l) / 1.9
			if absf(b) < 3.0 and absf(l) < 14.0:
				var hb := BOW_H[f] * bw.z * exp(-b * b - l * l / 30.0)
				var da := -2.0 * b / 1.9 * hb / s
				var dl := da * 0.32 * l - l / 15.0 * hb / s
				out += Vector3(hb, da * dir.x - dl * dir.y, da * dir.y + dl * dir.x)
		# vagues en V : distance au segment de route le plus proche
		var bd := INF
		var bc := Vector2.ZERO
		var aft := Vector2.ZERO
		var age := 0.0
		var k := 0.0
		for j in a.size() - 1:
			var q := Vector2(a[j].x, a[j].y)
			var sv := Vector2(a[j + 1].x, a[j + 1].y) - q
			var t := clampf((p - q).dot(sv) / maxf(sv.length_squared(), 0.01), 0.0, 1.0)
			var c := q + sv * t
			var d := p.distance_squared_to(c)
			if d < bd:
				bd = d
				bc = c
				aft = sv
				age = lerpf(a[j].z, a[j + 1].z, t)
				k = lerpf(a[j].w, a[j + 1].w, t)
		if bd == INF:
			continue
		var dist := sqrt(bd)
		if dist > reach(f, age):
			continue
		var e := k * (1.0 - smoothstep(0.7, 1.0, age / LIFE[f]))
		var h := _waves(f, U[f] * age, dist, age, e)
		var g := aft.normalized() * h.y
		if dist > 0.01:
			g += (p - bc) / dist * h.z
		out += Vector3(h.x, g.x, g.y)
	return out
