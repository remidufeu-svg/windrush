class_name BuoyHit
extends RefCounted
## Collision planche / bouée, partagée par les bouées de course (Race), le balisage et les
## bouées de baignade (Props) et le couloir de vitesse (SpeedRun).
## Balayée : on teste toute la trajectoire de l'image (pas de 0,4 m), sinon à 30 nœuds et
## à bas FPS la planche saute par-dessus une bouée d'un mètre sans la toucher.
## Cinq points le long de la planche. Choc de face rapide : chute simple
## (Windsurfer.hit_obstacle(msg, "normal")) ; sinon on frotte et on glisse le long en ralentissant.

const HIT_SPEED := 2.0          # vitesse au-delà de laquelle la bouée réagit au choc
const FALL_CLOSING := 6.5       # vitesse d'approche face à la bouée (m/s) pour tomber
const FRONTAL := 0.8            # choc de face (part de la vitesse dirigée vers la bouée)
const SCRAPE_KEEP := 0.85       # vitesse gardée en frottant la bouée
const STEP := 0.4
# Points testés le long de la planche : [décalage vers l'avant, demi-largeur de la planche à
# cet endroit]. Nez fin, milieu large, arrière moyen : la collision suit la forme de la planche.
const BOARD_PTS := [[1.1, 0.1], [0.55, 0.22], [0.0, 0.3], [-0.6, 0.26], [-1.0, 0.2]]
const PLAN_N := 3.4            # bouées gonflables : carré aux coins arrondis (même forme que le maillage)

var hits := 0                   # chocs qui font tomber
var scraped := 0                # frottements (on glisse le long de la bouée)
var _cd := 0.0
var _prev := Vector2.INF
var _samples: Array = []        # positions du centre de la planche le long de l'image
var _pl = null
var _fw := Vector2.ZERO
var _done := false
var _msg := "Bouée percutée !"

## À appeler une fois par image avant les tests.
func begin(pl, dt: float) -> void:
	_cd = maxf(0.0, _cd - dt)
	_pl = pl
	_samples.clear()
	_done = false
	if pl == null:
		return
	var p3: Vector3 = pl.pos
	var cur := Vector2(p3.x, p3.z)
	var yaw: float = pl.yaw
	_fw = Vector2(-sin(yaw), -cos(yaw))
	var from := cur if _prev == Vector2.INF or _prev.distance_to(cur) > 25.0 else _prev
	var n := clampi(int(ceil(from.distance_to(cur) / STEP)), 1, 60)
	for i in n:
		_samples.append(from.lerp(cur, float(i + 1) / n))
	_prev = cur

## Oubli de la position précédente (téléportation, respawn).
func reset() -> void:
	_prev = Vector2.INF

## Bouée centrée en c : boîte de demi-côté hw tournée de spin (box), ou cylindre de rayon hw.
## top : altitude du sommet (au-dessus, on passe en l'air). Renvoie la normale de contact
## (vers l'extérieur) ou Vector2.ZERO.
func check(c: Vector2, hw: float, spin: float, box: bool, top: float, msg: String) -> Vector2:
	if _pl == null or _done:
		return Vector2.ZERO
	var p3: Vector3 = _pl.pos
	if p3.y > top + 0.2:
		return Vector2.ZERO
	for s: Vector2 in _samples:
		for bp: Array in BOARD_PTS:
			var p: Vector2 = s + _fw * float(bp[0])
			var h: float = hw + float(bp[1])
			var push := Vector2.ZERO
			if box:
				# superellipse |x/h|^n + |y/h|^n < 1 (coins arrondis comme la bouée)
				var d := (p - c).rotated(spin)
				var ax := absf(d.x) / h
				var ay := absf(d.y) / h
				if ax >= 1.0 or ay >= 1.0:
					continue
				var m := pow(pow(ax, PLAN_N) + pow(ay, PLAN_N), 1.0 / PLAN_N)
				if m >= 1.0:
					continue
				var g := Vector2(signf(d.x) * pow(ax, PLAN_N - 1.0), signf(d.y) * pow(ay, PLAN_N - 1.0))
				g = g.normalized() if g.length() > 1e-5 else Vector2(1.0, 0.0)
				push = (g * (1.0 - m) * h).rotated(-spin)
			else:
				var d2 := p - c
				var l := d2.length()
				if l >= h:
					continue
				push = (d2 / l if l > 1e-4 else -_fw) * (h - l)
			_msg = msg
			_respond(s + push, push)
			_done = true
			return push.normalized() if push.length() > 1e-4 else -_fw
	return Vector2.ZERO

func _respond(at: Vector2, push: Vector2) -> void:
	var pl = _pl
	var spd: float = pl.vh.length()
	var np: Vector3 = pl.pos
	np.x = at.x
	np.z = at.y
	pl.pos = np
	_prev = at
	var n := push.normalized() if push.length() > 1e-4 else -_fw
	var v2 := Vector2(pl.vh.x, pl.vh.z)
	var into := v2.dot(n)            # < 0 : on fonce dans la bouée
	var closing := maxf(-into, 0.0)
	# Choc frontal rapide seulement : chute simple (pas de catapulte). Sinon on frotte la
	# bouée, on glisse le long en perdant un peu de vitesse, comme en vrai à l'empannage.
	if closing >= FALL_CLOSING and closing >= spd * FRONTAL:
		if _cd <= 0.0:
			_cd = 1.5
			hits += 1
			if pl.has_method("hit_obstacle"):
				pl.hit_obstacle(_msg, "normal")
	else:
		if into < 0.0:
			v2 -= n * into * 1.15        # léger rebond
		v2 *= SCRAPE_KEEP
		pl.vh = Vector3(v2.x, pl.vh.y, v2.y)
		if "vf" in pl:
			pl.vf = float(pl.vf) * SCRAPE_KEEP
		# la planche est déviée le long de la bouée
		if v2.length() > 1.0 and "yaw" in pl:
			var ty := atan2(-v2.x, -v2.y)
			pl.yaw = lerp_angle(float(pl.yaw), ty, 0.25)
		if closing > 1.0 and _cd <= 0.0:
			_cd = 0.6
			scraped += 1
	_last_speed = spd

var _last_speed := 0.0
func last_speed() -> float:
	return _last_speed
