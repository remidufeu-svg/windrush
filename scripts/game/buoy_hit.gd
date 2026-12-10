class_name BuoyHit
extends RefCounted
## Collision planche / bouée, partagée par les bouées de course (Race), le balisage et les
## bouées de baignade (Props) et le couloir de vitesse (SpeedRun).
## Balayée : on teste toute la trajectoire de l'image (pas de 0,4 m), sinon à 30 nœuds et
## à bas FPS la planche saute par-dessus une bouée d'un mètre sans la toucher.
## Trois points par position : nez, pieds, arrière. Rapide (> 2 m/s) : on percute et on
## tombe (Windsurfer.hit_obstacle) ; lent : on est repoussé et on glisse le long.

const HIT_SPEED := 2.0
const STEP := 0.4
const MARGIN := 0.25           # demi-largeur de la planche

var hits := 0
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
	var h := hw + MARGIN
	for s: Vector2 in _samples:
		for off: float in [1.1, 0.0, -1.0]:
			var p: Vector2 = s + _fw * off
			var push := Vector2.ZERO
			if box:
				var d := (p - c).rotated(spin)
				if absf(d.x) >= h or absf(d.y) >= h:
					continue
				var pl := Vector2(signf(d.x) * (h - absf(d.x)), 0.0) if h - absf(d.x) < h - absf(d.y) \
					else Vector2(0.0, signf(d.y) * (h - absf(d.y)))
				push = pl.rotated(-spin)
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
	if spd >= HIT_SPEED:
		if _cd <= 0.0:
			_cd = 1.5
			hits += 1
			pl.hit_obstacle(_msg)
	else:
		var v2 := Vector2(pl.vh.x, pl.vh.z)
		var into := v2.dot(n)
		if into < 0.0:
			v2 -= n * into
			pl.vh = Vector3(v2.x, pl.vh.y, v2.y)
	_last_speed = spd

var _last_speed := 0.0
func last_speed() -> float:
	return _last_speed
