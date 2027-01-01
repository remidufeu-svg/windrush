extends RefCounted
## Attente debout d'un planchiste à terre (salle d'attente du multi). remi 1er janv. 2027 : « ce idle est pas
## naturel, horrible et pas animé, personne est comme ça » (tous en A, bras écartés, seuls le buste et la tête
## bougeaient un peu). Ici chaque rider tient debout comme quelqu'un qui attend :
##  - appui sur une jambe (bassin décalé et penché, épaules qui compensent, genou libre plié), pieds posés au
##    sol par IK, changement d'appui de temps en temps avec le pied libre qui se replace ;
##  - bras : ballants, mains aux hanches, bras croisés, pouces au harnais, et les mélanges d'un bras à l'autre ;
##  - gestes : regarder un voisin, le ciel, ses pieds, rouler les épaules, secouer les bras, remonter le harnais ;
##  - respiration, petit balancement, doigts relâchés.
## Tout est tiré au sort par rider (graine) avec des durées qui ne se répètent pas : aucune boucle visible.
## Repère : celui du squelette au repos (perso face à +Z, sa gauche à +X, bras en T).
## Pas de class_name : const RiderIdle := preload("res://scripts/ui/rider_idle.gd").

const RiderHands := preload("res://scripts/player/rider_hands.gd")

enum { HANG, HIP, CROSS, HOOK, GRAB }
## Attitudes de base (bras gauche, bras droit) ; tirées au sort, jamais deux fois de suite la même.
const BASES := [[HANG, HANG], [HIP, HIP], [CROSS, CROSS], [HIP, HANG], [HANG, HIP], [HOOK, HOOK], [HOOK, HANG], [HANG, HOOK]]
const SIDES := ["Left", "Right"]
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]

const SHIFT := 0.042          # m : bassin décalé vers la jambe d'appui
const PELVIS_ROLL := 5.0      # ° : hanche libre qui descend
const PELVIS_YAW := 4.0       # ° : hanche libre qui avance
const COUNTER := 1.35         # les épaules penchent à l'opposé du bassin (1 = restent à plat)
const LEG_MAX := 0.996        # jambe d'appui presque tendue, jamais verrouillée
const BREATH := 0.9           # ° : amplitude de la respiration dans le buste
const HIP_CLEAR := 0.226      # m : écart mini du poignet ballant à l'axe du bassin (ne traverse pas la hanche)

var _sk: Skeleton3D
var _i := {}                  # nom -> indice d'os
var _r := {}                  # nom -> pose de repos globale
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _ph: Array[float] = []
var _l_th := 0.39
var _l_sh := 0.39
var _l_ua := {"Left": 0.2, "Right": 0.2}     # les deux bras du modèle n'ont pas tout à fait la même longueur
var _l_fa := {"Left": 0.26, "Right": 0.26}
var _fing0 := {}              # côté -> direction des doigts au repos
var _palm0 := {}              # côté -> normale de la paume au repos
var _fing := {}               # côté -> [[os, axe local, rotation de repos, doigt, phalange]]
var _twist := {}              # côté -> [os de torsion de l'avant-bras]
var _tempo := 1.0             # nervosité du rider (durées divisées)
var _breath_hz := 0.24

# appui
var _w := 0.8
var _w_from := 0.8
var _w_to := 0.8
var _w_u := 1.0
var _w_dur := 1.8
var _w_next := 6.0
var _foot := {}               # côté -> [position de la cheville, angle du pied] en cours
var _foot_from := {}
var _foot_to := {}
var _step_side := ""
# bras
var _base := 0
var _arm := {}                # côté -> [pose de départ, pose d'arrivée, avancement, durée, retard]
var _cross_top := 1.0         # bras croisés : +1 = le gauche par-dessus
var _base_next := 14.0
# regard
var _lk := Vector2.ZERO
var _lk_from := Vector2.ZERO
var _lk_to := Vector2.ZERO
var _lk_u := 1.0
var _lk_dur := 1.0
var _lk_next := 2.0
var _looks: Array[float] = [0.0]     # lacets (rad) des choses à regarder : caméra, voisins
# geste
var _ge := ""
var _ge_t := 0.0
var _ge_dur := 0.0
var _ge_next := 9.0
var _ge_back := [HANG, HANG]
var _nod := -1.0


func setup(sk: Skeleton3D, seed_v: int, variant: int = -1) -> bool:
	_sk = sk
	for n: String in ["Hips", "Spine02", "Spine01", "Spine", "neck", "Head"]:
		if sk.find_bone(n) < 0:
			return false
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		_i[nm] = i
		_r[nm] = sk.get_bone_global_rest(i)
	for sd: String in SIDES:
		for n: String in ["Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot"]:
			if not _i.has(sd + n):
				return false
	_rng.seed = seed_v
	for k in 12:
		_ph.append(_rng.randf() * TAU)
	_l_th = _rp("LeftUpLeg").distance_to(_rp("LeftLeg"))
	_l_sh = _rp("LeftLeg").distance_to(_rp("LeftFoot"))
	for sd: String in SIDES:
		_l_ua[sd] = _rp(sd + "Arm").distance_to(_rp(sd + "ForeArm"))
		_l_fa[sd] = _rp(sd + "ForeArm").distance_to(_rp(sd + "Hand"))
	for sd: String in SIDES:
		var s := _s(sd)
		var mid := sd + "HandMiddle1"
		_fing0[sd] = ((_rp(mid) - _rp(sd + "Hand")).normalized() if _i.has(mid) else Vector3(s, 0, 0))
		_palm0[sd] = Vector3.DOWN
		if _i.has(sd + "HandIndex1") and _i.has(sd + "HandPinky1"):
			var nrm := (_fing0[sd] as Vector3).cross(_rp(sd + "HandIndex1") - _rp(sd + "HandPinky1")).normalized()
			_palm0[sd] = nrm if nrm.y < 0.0 else -nrm
		var ax: Vector3 = (_fing0[sd] as Vector3).cross(_palm0[sd]).normalized()
		var fl := []
		for f in FINGERS.size():
			for j in range(1, 4):
				var bn := "%sHand%s%d" % [sd, FINGERS[f], j]
				if _i.has(bn):
					var g: Transform3D = _r[bn]
					fl.append([_i[bn], (g.basis.orthonormalized().inverse() * ax).normalized(), sk.get_bone_rest(_i[bn]).basis.get_rotation_quaternion(), f, j])
		_fing[sd] = fl
		var tw := []
		for k in range(1, RiderHands.TWIST_N + 1):
			var tb := sk.find_bone(RiderHands.twist_bone(sd + "ForeArm", k))
			if tb >= 0:
				tw.append(tb)
		_twist[sd] = tw
	_tempo = _rng.randf_range(0.8, 1.3)
	_breath_hz = _rng.randf_range(0.2, 0.28)
	_base = (variant % BASES.size()) if variant >= 0 else _rng.randi_range(0, BASES.size() - 1)
	_cross_top = 1.0 if _rng.randf() < 0.5 else -1.0
	_w = (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(0.65, 1.0)
	_w_from = _w
	_w_to = _w
	for k in 2:
		var sd: String = SIDES[k]
		_arm[sd] = [BASES[_base][k], BASES[_base][k], 1.0, 1.0, 0.0]
		var st := _stance(sd, _w * _s(sd) < 0.0)
		_foot[sd] = st
		_foot_from[sd] = st
		_foot_to[sd] = st
	_w_next = _rng.randf_range(4.0, 14.0)
	_base_next = _rng.randf_range(9.0, 26.0)
	_lk_next = _rng.randf_range(0.5, 4.0)
	_ge_next = _rng.randf_range(4.0, 16.0)
	_t = _rng.randf() * 50.0
	return true


## Lacets (rad, + = vers sa gauche) de ce qu'il peut regarder : la caméra d'abord, puis ses voisins.
func set_looks(yaws: Array) -> void:
	_looks.clear()
	for y in yaws:
		_looks.append(float(y))
	if _looks.is_empty():
		_looks.append(0.0)


## Petit signe de tête (le joueur vient de se dire prêt).
func nod() -> void:
	_nod = 0.0


func _s(sd: String) -> float:
	return 1.0 if sd == "Left" else -1.0


func _rp(n: String) -> Vector3:
	return (_r[n] as Transform3D).origin


static func _ss(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


## Place d'un pied : cheville et angle. Le pied libre est un peu plus ouvert, écarté et avancé.
func _stance(sd: String, free: bool) -> Array:
	var s := _s(sd)
	var a := _rp(sd + "Foot")
	var p := Vector3(a.x + s * _rng.randf_range(-0.025, 0.005), a.y, a.z + _rng.randf_range(-0.02, 0.02))
	var yaw := _rng.randf_range(5.0, 11.0)
	if free:
		p.x += s * _rng.randf_range(0.0, 0.035)
		p.z += _rng.randf_range(0.01, 0.08)
		yaw += _rng.randf_range(2.0, 9.0)
	return [p, deg_to_rad(yaw) * s]


# --- déroulé : appuis, attitudes, regards, gestes ---------------------------------------------------
func _tick(dt: float) -> void:
	var d := dt * _tempo
	# changement d'appui
	if _w_u < 1.0:
		_w_u = minf(_w_u + dt / _w_dur, 1.0)
		_w = lerpf(_w_from, _w_to, _ss(_w_u))
		if _step_side != "":
			var v := _ss(clampf((_w_u - 0.5) / 0.45, 0.0, 1.0))
			var a: Array = _foot_from[_step_side]
			var b: Array = _foot_to[_step_side]
			var p: Vector3 = (a[0] as Vector3).lerp(b[0], v)
			p.y += 0.022 * sin(PI * v)
			_foot[_step_side] = [p, lerpf(a[1], b[1], v)]
	else:
		_w_next -= d
		if _w_next <= 0.0 and _ge == "":
			_w_next = _rng.randf_range(7.0, 20.0)
			_w_from = _w
			var sg := -signf(_w) if _w != 0.0 else 1.0
			_w_to = sg * _rng.randf_range(0.7, 1.0)
			if _rng.randf() < 0.18:
				_w_to = sg * _rng.randf_range(0.1, 0.35)      # un moment sur les deux pieds
			_w_dur = _rng.randf_range(1.5, 2.4) / _tempo
			_w_u = 0.0
			_step_side = ""
			if _rng.randf() < 0.75:
				_step_side = "Right" if _w_to > 0.0 else "Left"     # le pied qui devient libre se replace
				_foot_from[_step_side] = _foot[_step_side]
				_foot_to[_step_side] = _stance(_step_side, absf(_w_to) > 0.5)
	# bras
	for sd: String in SIDES:
		var ar: Array = _arm[sd]
		if ar[4] > 0.0:
			ar[4] = float(ar[4]) - dt
		elif ar[2] < 1.0:
			ar[2] = minf(float(ar[2]) + dt / float(ar[3]), 1.0)
	# nouvelle attitude
	_base_next -= d
	if _base_next <= 0.0 and _ge == "" and _arms_done():
		_base_next = _rng.randf_range(14.0, 34.0)
		var nb := _rng.randi_range(0, BASES.size() - 2)
		if nb >= _base:
			nb += 1
		_base = nb
		if int(BASES[_base][0]) == CROSS:       # jamais pendant que les bras se décroisent : ils s'échangeraient d'un coup
			_cross_top = 1.0 if _rng.randf() < 0.5 else -1.0
		_go(BASES[_base][0], BASES[_base][1], _rng.randf_range(1.3, 1.9) / _tempo)
	# regard
	if _lk_u < 1.0:
		_lk_u = minf(_lk_u + dt / _lk_dur, 1.0)
		_lk = _lk_from.lerp(_lk_to, _ss(_lk_u))
	else:
		_lk_next -= d
		if _lk_next <= 0.0 and _ge != "harnais":
			var r := _rng.randf()
			var to := Vector2.ZERO
			var hold := _rng.randf_range(1.5, 4.5)
			if r < 0.34 and _looks.size() > 1:
				# un voisin : la tête fait l'essentiel, jamais en butée
				var y: float = _looks[_rng.randi_range(1, _looks.size() - 1)]
				to = Vector2(clampf(y, -1.0, 1.0) * _rng.randf_range(0.75, 1.0), _rng.randf_range(-0.04, 0.1))
			elif r < 0.6:
				to = Vector2(_looks[0] + _rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.03, 0.06))   # devant, vers la caméra
				hold = _rng.randf_range(2.5, 7.0)
			elif r < 0.75:
				to = Vector2(_rng.randf_range(-0.25, 0.25), _rng.randf_range(0.3, 0.5))      # ses pieds, le sol
				hold = _rng.randf_range(1.2, 2.6)
			elif r < 0.87:
				to = Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.42, -0.25))    # le ciel, le vent
			else:
				to = Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.08, 0.08))     # au loin, sur le côté
			_look_to(to, hold)
	# gestes
	if _ge != "":
		_ge_t += dt
		if _ge == "harnais" and _ge_t > _ge_dur - 1.3 and int(_arm["Left"][1]) == GRAB:
			_go(_ge_back[0], _ge_back[1], 1.2 / _tempo)
		if _ge_t >= _ge_dur:
			_ge = ""
			_ge_next = _rng.randf_range(7.0, 19.0)
	else:
		_ge_next -= d
		if _ge_next <= 0.0 and _arms_done() and _w_u >= 1.0:
			var c := _rng.randf()
			gesture("harnais" if c < 0.3 else ("secoue" if c < 0.55 else ("epaules" if c < 0.8 else "cou")))
	if _nod >= 0.0:
		_nod += dt
		if _nod > 0.9:
			_nod = -1.0


## Lance un geste : "harnais" (le remonte à deux mains), "secoue" (bras secoués pour les détendre),
## "epaules" (roulé d'épaules), "cou" (tête penchée d'un côté puis de l'autre). Refusé si les bras ne s'y
## prêtent pas : renvoie false et un roulé d'épaules ou de cou part à la place.
func gesture(nm: String) -> bool:
	if _ge != "" or not _arms_done():
		return false
	var l := int(_arm["Left"][1])
	var rr := int(_arm["Right"][1])
	var ok := true
	if (nm == "harnais" and l == CROSS) or (nm == "secoue" and (l != HANG or rr != HANG)):
		nm = "epaules" if _rng.randf() < 0.55 else "cou"
		ok = false
	_ge = nm
	_ge_t = 0.0
	match nm:
		"harnais":
			_ge_dur = 4.4 / _tempo
			_ge_back = [l, rr]
			_go(GRAB, GRAB, 0.95 / _tempo)
			_look_to(Vector2(_rng.randf_range(-0.1, 0.1), 0.5), 2.4)
		"secoue":
			_ge_dur = 2.6 / _tempo
		"epaules":
			_ge_dur = 3.4 / _tempo
		_:
			_ge = "cou"
			_ge_dur = 4.2 / _tempo
	return ok


## Change d'attitude tout de suite (indice dans BASES).
func pose(base: int) -> void:
	_base = posmod(base, BASES.size())
	_go(BASES[_base][0], BASES[_base][1], 1.6 / _tempo)
	_base_next = _rng.randf_range(14.0, 34.0)


func _arms_done() -> bool:
	return float(_arm["Left"][2]) >= 1.0 and float(_arm["Right"][2]) >= 1.0


func _look_to(to: Vector2, hold: float) -> void:
	_lk_from = _lk
	_lk_to = to
	_lk_u = 0.0
	# un grand mouvement de tête prend plus de temps, rien de sec
	_lk_dur = (0.55 + 0.9 * (to - _lk).length()) / _tempo
	_lk_next = hold


## Lance les deux bras vers une attitude ; un bras part un peu après l'autre.
func _go(l: int, r: int, dur: float) -> void:
	var first := 0 if _rng.randf() < 0.5 else 1
	if l == CROSS:
		first = 0 if _cross_top < 0.0 else 1       # le bras du dessous d'abord
	for k in 2:
		var sd: String = SIDES[k]
		var ar: Array = _arm[sd]
		var to := l if k == 0 else r
		if int(ar[1]) == to:
			continue
		_arm[sd] = [ar[1], to, 0.0, dur * _rng.randf_range(0.92, 1.12), 0.0 if k == first else _rng.randf_range(0.18, 0.4)]


# --- poses des bras --------------------------------------------------------------------------------
## Cible d'un bras : [poignet, doigts, paume, coude, doigts dans l'axe de l'avant-bras, fermeture, épaule (levée, avancée en °)]
func _arm_pose(pose: int, sd: String, f: Dictionary) -> Array:
	var s := _s(sd)
	var sh: Vector3 = f.sh[sd]
	var hp: Vector3 = f.hips_o
	var hb: Basis = f.hips_d
	var cb: Basis = f.chest_d
	match pose:
		HIP:
			var w := hp + hb * Vector3(s * 0.212, 0.105, -0.012)
			return [w, hb * Vector3(-s * 0.3, -0.5, 0.8), hb * Vector3(-s * 0.85, -0.35, -0.35), cb * Vector3(s * 0.8, 0.0, -0.6), 0.25, 0.55, Vector2(2.5, -2.0)]
		CROSS:
			var top := s * _cross_top > 0.0
			var pr := Vector3(s * (0.0 if top else 0.015), 1.222 if top else 1.19, 0.172 if top else 0.14)
			var w2: Vector3 = f.chest_o + cb * (pr - _rp("Spine"))
			var fd := Vector3(-s * 0.9, 0.3 if top else 0.12, -0.3 if top else -0.42)
			return [w2, cb * fd, cb * Vector3(0.0, -0.15, -1.0), cb * Vector3(s * 0.45, -1.0, -0.05), 0.55, 0.75 if top else 0.5, Vector2(1.5, 7.0)]
		HOOK:
			var w3 := hp + hb * Vector3(s * 0.168, 0.1, 0.112)
			return [w3, hb * Vector3(-s * 0.42, -0.86, 0.3), hb * Vector3(-s * 0.55, 0.2, -0.8), cb * Vector3(s * 0.85, -0.1, -0.5), 0.3, 0.9, Vector2(1.0, 2.0)]
		GRAB:
			var w4 := hp + hb * Vector3(s * 0.222, 0.05 + float(f.tug), 0.03)
			return [w4, hb * Vector3(-s * 0.25, -0.75, 0.6), hb * Vector3(-s * 0.95, -0.1, -0.2), cb * Vector3(s * 0.7, 0.0, -0.7), 0.3, 1.5, Vector2(2.0 + 60.0 * float(f.tug), 1.0)]
	# HANG : le bras pend à la verticale quel que soit le buste, coude à peine plié, paume vers la cuisse
	var sw: Vector2 = f.swing
	var w0 := sh + Vector3(s * 0.015 + sw.x, -(float(_l_ua[sd]) + float(_l_fa[sd])) * 0.972, 0.055 + sw.y * s)
	var lim := hp.x + s * HIP_CLEAR
	if (w0.x - lim) * s < 0.0:
		w0.x = lim
	return [w0, Vector3(0.0, -0.95, 0.3), Vector3(-s * 0.86, 0.0, -0.5), Vector3(s * 0.3, 0.0, -1.0), 0.8, 1.0, Vector2.ZERO]


static func _frame(y: Vector3, z: Vector3) -> Basis:
	var yy := y.normalized()
	var zz := z - yy * z.dot(yy)
	if zz.length_squared() < 1e-8:
		zz = Vector3.FORWARD - yy * yy.z
		if zz.length_squared() < 1e-8:
			zz = Vector3.RIGHT
	zz = zz.normalized()
	return Basis(yy.cross(zz), yy, zz)


static func _aim(d0: Vector3, p0: Vector3, d1: Vector3, p1: Vector3) -> Basis:
	return _frame(d1, p1) * _frame(d0, p0).inverse()


static func _swing(a: Vector3, b: Vector3) -> Basis:
	a = a.normalized()
	b = b.normalized()
	var ax := a.cross(b)
	if ax.length_squared() < 1e-10:
		return Basis.IDENTITY
	return Basis(ax.normalized(), a.angle_to(b))


static func _ik(a: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d := t - a
	var dist := clampf(d.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.999)
	var dir := d.normalized() if d.length_squared() > 1e-8 else Vector3.DOWN
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var p := pole - dir * dir.dot(pole)
	p = p.normalized() if p.length_squared() > 1e-8 else Vector3.FORWARD
	return a + dir * (l1 * ca) + p * (l1 * sqrt(1.0 - ca * ca))


# --- pose --------------------------------------------------------------------------------------------
func update(dt: float) -> void:
	if _sk == null:
		return
	dt = minf(dt, 0.1)
	_t += dt
	_tick(dt)
	var d := {}      # nom -> rotation globale depuis le repos
	var o := {}      # nom -> origine globale
	var t := _t
	var w := _w
	var mid: float = sin(PI * _w_u) if _w_u < 1.0 else 0.0
	# respiration : inspiration un peu plus courte que l'expiration
	var bp := fposmod(t * _breath_hz, 1.0)
	var br := 0.5 + 0.5 * sin((bp / 0.42 - 0.5) * PI) if bp < 0.42 else 0.5 + 0.5 * cos((bp - 0.42) / 0.58 * PI)
	# balancement lent, jamais périodique (fréquences sans rapport entre elles)
	var sx := 0.0045 * sin(t * 0.31 + _ph[0]) + 0.003 * sin(t * 0.73 + _ph[1])
	var sz := 0.004 * sin(t * 0.27 + _ph[2]) + 0.003 * sin(t * 0.61 + _ph[3])
	var syaw := deg_to_rad(1.4) * sin(t * 0.19 + _ph[4]) + deg_to_rad(0.8) * sin(t * 0.47 + _ph[5])
	# gestes : enveloppes
	var g_u := clampf(_ge_t / maxf(_ge_dur, 0.01), 0.0, 1.0) if _ge != "" else 0.0
	var g_env := sin(PI * g_u)
	var tug := 0.0
	var wig := 0.0
	var sh_roll := Vector2.ZERO
	var neck_tilt := 0.0
	var shake := 0.0
	match _ge:
		"harnais":
			# deux coups vers le haut une fois les mains posées, le bassin se tortille avec
			var k := clampf((_ge_t * _tempo - 1.1) / 1.7, 0.0, 1.0)
			var e := sin(PI * k)
			tug = 0.028 * e * (0.5 - 0.5 * cos(k * TAU * 2.0))
			wig = e * sin(k * TAU * 2.0)
		"epaules":
			var e2 := _ss(minf(g_u * 4.0, 1.0)) * _ss(minf((1.0 - g_u) * 4.0, 1.0))
			sh_roll = Vector2(7.0 * (0.5 - 0.5 * cos(g_u * TAU * 2.0)), -6.0 * sin(g_u * TAU * 2.0)) * e2
		"cou":
			var e3 := _ss(minf(g_u * 5.0, 1.0)) * _ss(minf((1.0 - g_u) * 5.0, 1.0))
			neck_tilt = deg_to_rad(17.0) * sin(g_u * TAU) * e3
		"secoue":
			shake = _ss(minf(g_u * 3.0, 1.0)) * _ss(minf((1.0 - g_u) * 2.5, 1.0))

	# bassin
	var hr: Transform3D = _r["Hips"]
	var roll := deg_to_rad(PELVIS_ROLL) * w
	var yaw := deg_to_rad(PELVIS_YAW) * w + syaw + deg_to_rad(3.0) * wig
	d["Hips"] = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll + deg_to_rad(1.5) * wig) * Basis(Vector3.RIGHT, deg_to_rad(-1.5))
	var ho := hr.origin + Vector3(w * SHIFT + sx + 0.006 * wig, -0.004 - 0.008 * absf(w) - 0.007 * mid, sz + 0.012)
	# jambes : le bassin descend s'il le faut pour que les deux pieds restent au sol
	for it in 2:
		for sd: String in SIDES:
			var hip: Vector3 = ho + (d["Hips"] as Basis) * (_rp(sd + "UpLeg") - hr.origin)
			var an: Vector3 = _foot[sd][0]
			var dist := hip.distance_to(an)
			var mx := (_l_th + _l_sh) * LEG_MAX
			if dist > mx:
				ho.y -= (dist - mx) * dist / maxf(hip.y - an.y, 0.2)
	o["Hips"] = ho
	for sd: String in SIDES:
		var hip2: Vector3 = ho + (d["Hips"] as Basis) * (_rp(sd + "UpLeg") - hr.origin)
		var fy: float = _foot[sd][1]
		var an2: Vector3 = _foot[sd][0]
		var pole := Basis(Vector3.UP, fy * 0.35) * Vector3.BACK
		var knee := _ik(hip2, an2, _l_th, _l_sh, pole)
		d[sd + "UpLeg"] = _aim(_rp(sd + "Leg") - _rp(sd + "UpLeg"), Vector3.BACK, knee - hip2, pole)
		d[sd + "Leg"] = _aim(_rp(sd + "Foot") - _rp(sd + "Leg"), Vector3.BACK, an2 - knee, pole)
		# pied qui se replace : la pointe traîne un peu, le talon décolle d'abord
		var lift := (an2.y - _rp(sd + "Foot").y) / 0.022
		d[sd + "Foot"] = Basis(Vector3.UP, fy) * Basis(Vector3.RIGHT, deg_to_rad(9.0) * lift)

	# colonne : les épaules compensent le bassin, le buste respire
	var c_roll := -roll * COUNTER
	var c_yaw := -deg_to_rad(PELVIS_YAW) * w * 0.8 + _lk.x * 0.12
	var lean := deg_to_rad(1.2) * sin(t * 0.23 + _ph[6])
	var parts := [["Spine02", "Hips", 0.42, 0.25], ["Spine01", "Spine02", 0.33, 0.35], ["Spine", "Spine01", 0.25, 0.4]]
	for pt in parts:
		var k2: float = pt[2]
		var b := Basis(Vector3.UP, c_yaw * float(pt[3])) * Basis(Vector3.BACK, c_roll * k2) * Basis(Vector3.RIGHT, (lean + deg_to_rad(1.5)) * k2 - deg_to_rad(BREATH) * (br - 0.5) * float(pt[3]))
		d[pt[0]] = b * (d[pt[1]] as Basis)
		o[pt[0]] = (o[pt[1]] as Vector3) + (d[pt[1]] as Basis) * (_rp(pt[0]) - _rp(pt[1]))
	var chest: Basis = d["Spine"]

	# cou et tête : la tête reste d'aplomb, le regard la tourne
	var nodp := deg_to_rad(9.0) * sin(PI * minf(_nod / 0.9, 1.0)) * sin(_nod * 9.0) if _nod >= 0.0 else 0.0
	var lk := _lk + Vector2(deg_to_rad(1.5) * sin(t * 0.37 + _ph[7]), deg_to_rad(1.0) * sin(t * 0.53 + _ph[8]) + nodp)
	var up := chest * Vector3.UP
	var lv_ax := up.cross(Vector3.UP)
	var lv_an := up.angle_to(Vector3.UP)
	var level := Basis(lv_ax.normalized(), lv_an * 0.5) if lv_ax.length_squared() > 1e-9 else Basis.IDENTITY
	var cy := atan2((chest * Vector3.BACK).x, (chest * Vector3.BACK).z)
	var rx := Basis(Vector3.UP, cy + lk.x) * Vector3.RIGHT
	d["neck"] = Basis(Vector3.UP, lk.x * 0.35) * Basis(rx, lk.y * 0.35 + deg_to_rad(BREATH) * (br - 0.5) * 0.6) * Basis(chest * Vector3.BACK, neck_tilt * 0.45) * level * chest
	o["neck"] = (o["Spine"] as Vector3) + chest * (_rp("neck") - _rp("Spine"))
	var nk: Basis = d["neck"]
	var up2 := nk * Vector3.UP
	var lv2 := up2.cross(Vector3.UP)
	var level2 := Basis(lv2.normalized(), up2.angle_to(Vector3.UP) * 0.6 * (1.0 - clampf(absf(lk.y) * 3.0, 0.0, 1.0))) if lv2.length_squared() > 1e-9 else Basis.IDENTITY
	# tête tournée : elle penche un rien du côté où elle regarde
	d["Head"] = Basis(Vector3.UP, lk.x * 0.65) * Basis(rx, lk.y * 0.65) * Basis(nk * Vector3.BACK, neck_tilt * 0.55 - lk.x * 0.06) * level2 * nk
	o["Head"] = (o["neck"] as Vector3) + nk * (_rp("Head") - _rp("neck"))

	# épaules et bras
	var f := {"hips_o": ho, "hips_d": d["Hips"], "chest_o": o["Spine"], "chest_d": chest, "tug": tug, "sh": {}, "swing": Vector2.ZERO}
	var cl := {}
	for sd: String in SIDES:
		var ar: Array = _arm[sd]
		var e4 := _ss(float(ar[2]))
		var pa := _arm_pose(int(ar[0]), sd, {"hips_o": ho, "hips_d": d["Hips"], "chest_o": o["Spine"], "chest_d": chest, "tug": tug, "sh": {sd: Vector3.ZERO}, "swing": Vector2.ZERO})
		var pb := _arm_pose(int(ar[1]), sd, {"hips_o": ho, "hips_d": d["Hips"], "chest_o": o["Spine"], "chest_d": chest, "tug": tug, "sh": {sd: Vector3.ZERO}, "swing": Vector2.ZERO})
		cl[sd] = (pa[6] as Vector2).lerp(pb[6], e4) + sh_roll + Vector2(1.1 * (br - 0.5), 0.0)
	for sd: String in SIDES:
		var s := _s(sd)
		var c2: Vector2 = cl[sd]
		d[sd + "Shoulder"] = Basis(chest * Vector3.BACK, deg_to_rad(c2.x) * s) * Basis(chest * Vector3.UP, -deg_to_rad(c2.y) * s) * chest
		o[sd + "Shoulder"] = (o["Spine"] as Vector3) + chest * (_rp(sd + "Shoulder") - _rp("Spine"))
		f.sh[sd] = (o[sd + "Shoulder"] as Vector3) + (d[sd + "Shoulder"] as Basis) * (_rp(sd + "Arm") - _rp(sd + "Shoulder"))
	for sd: String in SIDES:
		var s2 := _s(sd)
		var ar2: Array = _arm[sd]
		var e5 := _ss(float(ar2[2]))
		# bras ballant : il traîne un peu derrière le balancement du corps
		f.swing = Vector2(0.006 * sin(t * 0.43 + _ph[9] + s2), 0.012 * sin(t * 0.36 + _ph[10] + s2 * 0.7))
		var pa2 := _arm_pose(int(ar2[0]), sd, f)
		var pb2 := _arm_pose(int(ar2[1]), sd, f)
		var wr: Vector3 = (pa2[0] as Vector3).lerp(pb2[0], e5)
		# en chemin la main passe devant le corps, pas au travers
		wr += chest * Vector3(s2 * 0.05, 0.02, 0.1) * sin(PI * e5) * (1.0 if int(ar2[0]) != int(ar2[1]) else 0.0)
		var fd: Vector3 = (pa2[1] as Vector3).normalized().slerp((pb2[1] as Vector3).normalized(), e5)
		var pn: Vector3 = (pa2[2] as Vector3).normalized().slerp((pb2[2] as Vector3).normalized(), e5)
		var el: Vector3 = (pa2[3] as Vector3).lerp(pb2[3], e5)
		var follow := lerpf(pa2[4], pb2[4], e5)
		var curl := lerpf(pa2[5], pb2[5], e5)
		if shake > 0.0:
			# bras secoués pour les détendre : les mains montent un peu et ballottent
			wr += Vector3(s2 * 0.03, 0.07, 0.07) * shake + Vector3(s2 * 0.012 * sin(t * 27.0 + s2), 0.018 * sin(t * 31.0 + s2 * 2.0), 0.0) * shake
			fd = (fd + Vector3(0.25 * sin(t * 29.0 + s2), 0.0, 0.3 * sin(t * 31.0 + 1.0 + s2)) * shake).normalized()
			curl = lerpf(curl, 0.6, shake)
		var sp: Vector3 = f.sh[sd]
		var l1: float = _l_ua[sd]
		var l2: float = _l_fa[sd]
		var da := wr - sp
		if da.length() > (l1 + l2) * 0.995:
			wr = sp + da.normalized() * (l1 + l2) * 0.995
		var elb := _ik(sp, wr, l1, l2, el)
		var fore := wr - elb
		var ua := elb - sp
		var bend := fore - ua.normalized() * fore.dot(ua.normalized())
		if bend.length_squared() < 1e-6:
			bend = -el
		d[sd + "Arm"] = _aim(_rp(sd + "ForeArm") - _rp(sd + "Arm"), Vector3.BACK, ua, bend)
		var d_fa := _swing((d[sd + "Arm"] as Basis) * (_rp(sd + "Hand") - _rp(sd + "ForeArm")), fore) * (d[sd + "Arm"] as Basis)
		d[sd + "ForeArm"] = d_fa
		fd = fd.slerp(fore.normalized(), follow).normalized()
		d[sd + "Hand"] = _aim(_fing0[sd], _palm0[sd], fd, pn)
		# torsion de l'avant-bras répartie du coude au poignet
		var ax0 := (_rp(sd + "Hand") - _rp(sd + "ForeArm")).normalized()
		var q := Quaternion((d_fa.inverse() * (d[sd + "Hand"] as Basis)).orthonormalized())
		var tw_a := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(ax0), q.w)
		tw_a = clampf(wrapf(tw_a, -PI, PI), -2.5, 2.5)
		var fa_rest: Basis = (_r[sd + "ForeArm"] as Transform3D).basis.orthonormalized()
		var ax_l := (fa_rest.inverse() * ax0).normalized()
		var tws: Array = _twist[sd]
		for k3 in tws.size():
			_sk.set_bone_pose_rotation(tws[k3], Quaternion(ax_l, tw_a * float(k3 + 1) / float(tws.size())))
		# doigts relâchés : de plus en plus fermés de l'index à l'auriculaire, ils vivent un peu
		var live := 1.0 + 0.12 * sin(t * 0.8 + _ph[11] + s2)
		for fg in _fing[sd]:
			var fi: int = fg[3]
			var j: int = fg[4]
			var an3 := 0.0
			if fi == 0:
				an3 = [0.1, 0.16, 0.12][j - 1] * curl
			else:
				an3 = [0.32, 0.5, 0.34][j - 1] * (0.78 + 0.17 * float(fi - 1)) * curl * live
			_sk.set_bone_pose_rotation(fg[0], (fg[2] as Quaternion) * Quaternion(fg[1], an3))

	# écriture : rotation locale = parent global inverse x global
	_sk.set_bone_pose_position(_i["Hips"], ho)
	for nm in d:
		var bi: int = _i[nm]
		var par := _sk.get_bone_parent(bi)
		var g: Basis = (d[nm] as Basis) * (_r[nm] as Transform3D).basis.orthonormalized()
		if par >= 0:
			var pn2 := _sk.get_bone_name(par)
			g = ((d[pn2] as Basis) * (_r[pn2] as Transform3D).basis.orthonormalized()).inverse() * g
		_sk.set_bone_pose_rotation(bi, Quaternion(g.orthonormalized()))
