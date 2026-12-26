extends RefCounted
## Traînées des autres planchistes (IA, joueurs en ligne) : mémorise la trace de chacun et l'envoie à
## la mer (ocean.gdshader, ai_tr), qui les dessine comme le sillage du joueur (wake.gd).
## Pas de class_name : preload.
##
## Règle de fluidité : rien ne doit changer d'un coup quand un point est posé ou retiré, sinon toute la
## traînée saute à la cadence des points (1 à 2 fois par seconde). Donc :
##   - chaque point garde sa distance parcourue `s` : le motif d'écume est accroché à l'eau ;
##   - la tête et les points posés suivent la même loi de force (breath) ;
##   - la trace est fondue avant son dernier point (FADE_LEN dans le shader), jamais coupée net.

const MAX := 12          # planchistes (ai_tr_box)
const PTS := 20          # points par planchiste : la tête (poupe) + 19 posés (AI_PTS dans le shader)
const STEP := 2.5        # un point tous les 2,5 m -> 45 m de trace
const RANGE := 410.0     # au-delà, la traînée n'est plus envoyée
const AGE_MAX := 9.0     # s (le shader l'a déjà éteinte)
const HOP := 0.25        # m au-dessus de l'eau : en dessous, un rebond ne coupe pas la trace
const WRAP := 1000.0     # m : le motif d'écume se répète exactement sur cette longueur

var _trk: Array = []     # par planchiste : Array de [pos, instant, force, s] ; le plus récent en dernier
var _gap: Array = []     # vol ou chute depuis le dernier point : la trace reprend à la réception
var _on := false
var _pts := PackedVector4Array()
var _s := PackedFloat32Array()
var _box := PackedVector4Array()

func _init() -> void:
	_pts.resize(MAX * PTS)
	_s.resize(MAX * PTS)
	_box.resize(MAX)
	for i in MAX:
		_trk.append([])
		_gap.append(false)

## Respiration de la force le long de la trace (chocs sur le clapot), 0,65 à 1 : fonction continue de
## la distance parcourue.
static func breath(s: float) -> float:
	return 0.825 + 0.175 * sin(s * 0.37) * sin(s * 0.11 + 1.0)

static func _wet(w: Windsurfer) -> bool:
	# petits rebonds sur le clapot : la trace reste accrochée à la planche (HOP, comme le joueur)
	if w.state == Windsurfer.S.AIR:
		return w.pos.y - w.water_h < HOP
	return w.state != Windsurfer.S.FALL and w.state != Windsurfer.S.WATER

## Tête du sillage : point fixe au tiers avant de la planche.
static func _tail(w: Windsurfer) -> Vector2:
	var k := Gear.LENGTH / 3.0 - Gear.TAIL_Z
	return Vector2(w.pos.x - sin(w.yaw) * k, w.pos.z - cos(w.yaw) * k)

static func _force(w: Windsurfer) -> float:
	return clampf((w.vh.length() - 0.5) / 6.0, 0.0, 1.0)

func reset(i: int) -> void:
	if i < MAX:
		_trk[i] = []
		_gap[i] = false

func clear(ocean: Ocean) -> void:
	for i in MAX:
		reset(i)
	if _on and ocean != null:
		_box.fill(Vector4.ZERO)
		ocean.set_ai_trails(_pts, _s, _box)
	_on = false

## Pose un point si le planchiste a avancé de STEP (à chaque image).
func track(i: int, w: Windsurfer, now: float) -> void:
	if i >= MAX:
		return
	var trk: Array = _trk[i]
	var p := _tail(w)
	if not _wet(w):
		# décollage : dernier point là où la planche quitte l'eau
		if not _gap[i] and not trk.is_empty() and p.distance_to(trk[trk.size() - 1][0]) < STEP * 1.5:
			var se: float = float(trk[trk.size() - 1][3]) + p.distance_to(trk[trk.size() - 1][0])
			trk.append([p, now, _force(w) * breath(se), se])
			if trk.size() > PTS - 1:
				trk.pop_front()
		_gap[i] = true
		return
	var s := 0.0
	var cut := false
	if not trk.is_empty():
		var last: Array = trk[trk.size() - 1]
		var dl: float = p.distance_to(last[0])
		if dl < STEP and not _gap[i]:
			return
		cut = _gap[i] or dl > STEP * 6.0   # saut, chute ou téléport
		s = float(last[3]) + dl
	# force négative = pas de trace entre ce point et le précédent
	var f := _force(w) * breath(s)
	_gap[i] = false
	trk.append([p, now, -maxf(f, 0.01) if cut else f, s])
	if trk.size() > PTS - 1:
		trk.pop_front()

## Envoie les traînées des `n` premiers planchistes au shader de la mer (à chaque image).
func send(riders: Array, n: int, cp: Vector3, now: float, ocean: Ocean) -> void:
	if ocean == null:
		return
	_box.fill(Vector4.ZERO)
	for i in mini(n, MAX):
		var w: Windsurfer = riders[i]
		var trk: Array = _trk[i]
		if trk.is_empty() or cp.distance_to(w.pos) > RANGE:
			continue
		var o := i * PTS
		var m := 0
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		var last: Array = trk[trk.size() - 1]
		var base := floorf(float(trk[0][3]) / WRAP) * WRAP
		# le plus récent en premier : la tête suit la planche en continu, puis les points posés
		if _wet(w) and not _gap[i]:
			var hp := _tail(w)
			var hs: float = float(last[3]) + hp.distance_to(last[0])
			_pts[o] = Vector4(hp.x, hp.y, 0.0, _force(w) * breath(hs))
			_s[o] = hs - base
			lo = hp
			hi = hp
			m = 1
		for k in range(trk.size() - 1, -1, -1):
			var e: Array = trk[k]
			var q: Vector2 = e[0]
			var age: float = now - float(e[1])
			_pts[o + m] = Vector4(q.x, q.y, age, e[2])
			_s[o + m] = float(e[3]) - base
			lo = lo.min(q)
			hi = hi.max(q)
			m += 1
			if age > AGE_MAX:
				break   # ce point-là est gardé : le dernier segment s'éteint sans disparaître d'un coup
		if m < 2:
			continue
		# marge : le V s'ouvre en vieillissant
		var c := (lo + hi) * 0.5
		_box[i] = Vector4(c.x, c.y, lo.distance_to(hi) * 0.5 + 6.0, float(m))
	ocean.set_ai_trails(_pts, _s, _box)
	_on = true
