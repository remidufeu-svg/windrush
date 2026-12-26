extends RefCounted
## Eau repoussée par les bateaux à moteur (26 déc., remi : « le ferry doit déformer l'eau devant lui avec de la mousse, des
## déformations plus abusées pour les sauts, idem pour le zodiac à échelle réduite »).
##
##  - Chaque bateau a une place : 0 et 1 pour les ferries, 2 à 6 pour les zodiacs. Même forme pour tous, réglages par famille.
##  - Un bourrelet en croissant poussé devant l'étrave, puis deux grosses vagues en V, un creux et une seconde vague derrière.
##  - Dessiné par ocean.gdshader (boat_wake), ressenti par la planche, les IA et la caméra (WaveField.sample -> bump) avec
##    les mêmes formules : on saute sur ce qu'on voit. Toute retouche se fait des DEUX côtés.
## Utilisé par preload, sans class_name.

const FERRIES := 2
const ZODIACS := 5
const SLOTS := FERRIES + ZODIACS
const N := 16                    # points par bateau, le premier est l'étrave

# --- réglages [ferry, zodiac], identiques à ocean.gdshader (BW_*) -------------------------------------------------------
const OFF_W: Array[float] = [5.4, 1.25]     # m : écart des vagues le long de la coque
const OFF_R: Array[float] = [1.5, 5.0]      # 1/s : vitesse à laquelle cet écart s'ouvre
const OFF_V: Array[float] = [2.1, 2.6]      # m/s : ouverture du V
const SG_0: Array[float] = [1.9, 0.9]       # m : largeur d'une vague
const SG_A: Array[float] = [0.13, 0.24]    # m/s
const H: Array[float] = [1.5, 0.9]         # m : hauteur des vagues en V
const RISE: Array[float] = [1.1, 0.35]      # s : montée le long de la coque
const DECAY: Array[float] = [11.0, 3.4]     # s
const LIFE: Array[float] = [23.0, 7.0]      # s
const STEP: Array[float] = [16.0, 7.6]      # m entre deux points
const BOW_H: Array[float] = [1.25, 0.35]      # m : bourrelet devant l'étrave
const BOW_S: Array[float] = [1.0, 0.3]      # échelle du croissant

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

## Met à jour un bateau. bow : étrave à la flottaison ; k : force du sillage (0..1,2) ; bow_k : force du bourrelet d'étrave.
static func set_boat(slot: int, trail: Trail, bow: Vector2, dir: Vector2, now: float, k: float, bow_k: float) -> void:
	var fam := family(slot)
	var a := PackedVector4Array([Vector4(bow.x, bow.y, 0.0, k)])
	var r := Rect2(bow, Vector2.ZERO).grow(14.0 * BOW_S[fam])
	for q in trail.pts:
		var age := maxf(now - q.z, 0.0)
		a.append(Vector4(q.x, q.y, age, q.w))
		r = r.merge(Rect2(Vector2(q.x, q.y), Vector2.ZERO).grow(offset(fam, age) + 3.0 * width(fam, age)))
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

## Coupe de la vague à d mètres de la route : crête, creux derrière elle, seconde vague.
static func _cut(d: float, off: float, sg: float) -> float:
	var u := (d - off) / sg
	var v := u + 2.1
	var w := u + 4.2
	return exp(-0.5 * u * u) + (0.5 * exp(-0.5 * w * w) - 0.42 * exp(-0.5 * v * v)) * smoothstep(0.0, sg * 1.5, d)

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
				age = lerpf(a[j].z, a[j + 1].z, t)
				k = lerpf(a[j].w, a[j + 1].w, t)
		if bd == INF:
			continue
		var dist := sqrt(bd)
		var off := offset(f, age)
		var sg := width(f, age)
		if dist > off + 3.0 * sg:
			continue
		var amp := H[f] * k * smoothstep(0.0, RISE[f], age) * exp(-age / DECAY[f]) * (1.0 - smoothstep(0.7, 1.0, age / LIFE[f]))
		var h := _cut(dist, off, sg)
		out.x += amp * h
		if dist > 0.01:
			var g := (p - bc) / dist * (amp * (_cut(dist + 0.05, off, sg) - h) / 0.05)
			out.y += g.x
			out.z += g.y
	return out
