extends RefCounted
## Physique d'une chute (remi 25 déc. : « la vraie inertie ») : rien n'est animé d'avance.
## Le rider est un corps libre dans le monde : bassin rigide, buste sur ressort, mains et pieds avec leur
## propre masse, reliés aux épaules et aux hanches. Il part avec la vitesse exacte qu'il avait. Le gréement est un
## pendule articulé au pied de mât : quand la planche freine, il continue et tombe vers l'avant.
## Appelé par Windsurfer (planche à voile, foil et wing).

const G := 9.81
const STEP := 0.012
const ARM := 0.6
const LEG := 0.86
const RIG_L := 2.6            # longueur de pendule équivalente du gréement (m)
const MAX_W := 9.0
const MAX_W_HARD := 13.0      # après un choc sur du dur : le corps roule plus vite
## Choc sur du solide : [rebond, frottement]. Un corps rebondit peu ; le sable l'accroche, la roche le laisse glisser.
const HARD := [0.26, 0.5]
const SOFT := [0.05, 0.85]
const INERTIA := 0.18         # inertie du corps par kilo (m²)
## Points du corps qui cognent : [hauteur sur l'axe du corps, rayon] (genoux, bassin, buste, tête).
const BONES := [[-0.45, 0.12], [0.0, 0.16], [0.46, 0.17], [0.78, 0.12]]
const STUN_T := 1.5           # s, retour des muscles après un choc

# --- rider
var on := false
var p := Vector3.ZERO         # bassin (monde)
var v := Vector3.ZERO
var b := Basis.IDENTITY
var w := Vector3.ZERO         # rotation (monde, rad/s)
var piv := Vector3(0.0, 0.95, 0.0)   # bassin dans le repère du rider
var s := 0.0                  # part du corps sous l'eau 0..1
var hit := 0.0                # vitesse du dernier impact sur l'eau (lue puis remise à 0 par Windsurfer)
var landed := false
# solides autour du rider, donnés par Windsurfer à chaque image
var ground_p := Vector3(0.0, -1e6, 0.0)   # un point du sol, et sa normale
var ground_n := Vector3.UP
var ground_hard := false
var solids: Array = []        # [bout a, bout b, rayon, sommet, message] : mêmes obstacles que la planche
var bang := 0.0               # plus gros choc sur du solide, m/s contre la surface (lu puis remis à 0)
var bang_p := Vector3.ZERO
var bang_n := Vector3.UP
var bang_hard := false
var bang_what := ""           # message de l'obstacle touché ("" = le sol)
var stun := 0.0               # 1 = sonné : bras et jambes ballants, revient à 0 en STUN_T
var _wet := false
var _wmax := MAX_W
var _side := 1.0
var _t := 0.0
var _chest := Vector2.ZERO    # inclinaison du buste (repère du rider)
var _chest_v := Vector2.ZERO
var _lp: Array[Vector3] = []  # main avant, main arrière, pied avant, pied arrière (monde)
var _lv: Array[Vector3] = []
var _pin: Array[Vector3] = [] # prise tenue au début : mains dans le repère du gréement, pieds dans celui de la planche
var _pin_t: Array[float] = []

# --- gréement
var rig_on := false
var rig_b := Basis.IDENTITY   # monde
var rig_slap := 0.0           # vitesse de la tête de mât quand la voile claque sur l'eau (lue puis remise à 0)
var _rw := Vector3.ZERO       # vitesse de la direction du mât
var _rt := 0.0
var _slapped := false

## xf : repère du rider dans le monde ; hands et feet : positions actuelles dans ce repère.
func start(xf: Transform3D, pelvis: Vector3, up: Vector3, hands: Array, feet: Array, side: float, vel: Vector3, spin: Vector3) -> void:
	on = true
	landed = false
	_wet = false
	hit = 0.0
	bang = 0.0
	stun = 0.0
	_wmax = MAX_W
	s = 0.0
	_t = 0.0
	_side = side
	piv = pelvis
	b = xf.basis.orthonormalized()
	p = xf * pelvis
	v = vel
	w = spin.limit_length(MAX_W)
	_chest = Vector2(up.x, up.z) / maxf(up.y, 0.4)
	_chest_v = Vector2.ZERO
	_lp = []
	_lv = []
	for q: Vector3 in [hands[0], hands[1], feet[0], feet[1]]:
		var g := xf * q
		_lp.append(g)
		_lv.append(v + w.cross(g - p))
	_pin_t = [0.0, 0.0, 0.0, 0.0]
	_pin = []

## Mains encore fermées sur le wishbone, pieds encore posés : ils suivent le matériel un court instant.
func pin(rig_xf: Transform3D, board_xf: Transform3D, t_hands: float, t_feet: float) -> void:
	var ri := rig_xf.affine_inverse()
	var bi := board_xf.affine_inverse()
	_pin = [ri * _lp[0], ri * _lp[1], bi * _lp[2], bi * _lp[3]]
	# la main arrière lâche la première
	_pin_t = [t_hands, t_hands * 0.7, t_feet, t_feet * 0.8]

func stop() -> void:
	on = false
	rig_on = false

func chest_up() -> Vector3:
	return Vector3(_chest.x, 1.0, _chest.y).normalized()

## Bassin, buste et membres dans le repère du rider, pour la pose.
func limbs() -> Dictionary:
	var inv := rider_xf().affine_inverse()
	return {"pelvis": piv, "up": chest_up(), "l": [inv * _lp[0], inv * _lp[1], inv * _lp[2], inv * _lp[3]]}

func rider_xf() -> Transform3D:
	return Transform3D(b, p - b * piv)

## Attache du membre i (épaule ou hanche), relative au bassin, repère du rider.
func _joint(i: int) -> Vector3:
	var z := -0.19 if i % 2 == 0 else 0.19
	return chest_up() * 0.48 + Vector3(0.0, 0.0, z) if i < 2 else Vector3(0.0, -0.04, z * 0.5)

## Posture vers laquelle les muscles ramènent les membres : bras en balancier en l'air, nage dans l'eau.
func _muscle(i: int) -> Vector3:
	var z := -1.0 if i % 2 == 0 else 1.0
	var tr := clampf(w.length() / 5.0, 0.0, 1.0)
	var wet := smoothstep(0.15, 0.55, s)
	if i < 2:
		var a := _t * 7.0 + float(i) * 2.2
		var air := Vector3(-_side * (0.22 + 0.16 * tr * cos(a)), 0.12 + 0.2 * tr * sin(a), z * 0.4)
		var sw := Vector3(-_side * (0.3 + 0.06 * sin(_t * 2.6 + float(i))), 0.0 + 0.09 * sin(_t * 3.1 + float(i) * 1.7), z * 0.42)
		return chest_up() * 0.48 + Vector3(0.0, 0.0, z * 0.19) + air.lerp(sw, wet)
	var k := _t * lerpf(6.0, 4.6, wet) + float(i) * PI
	return Vector3(-_side * (0.22 + 0.2 * sin(k)), -0.68 + 0.06 * cos(k), z * 0.16)

## wh : hauteur d'eau (le sol et les obstacles sont dans ground_* et solids). board_c, board_f : centre et avant de la planche.
func step(dt: float, wh: float, rig_xf: Transform3D, board_xf: Transform3D, board_f: Vector3) -> void:
	var n := maxi(1, ceili(dt / STEP))
	var h := dt / float(n)
	for _i in n:
		_sub(h, wh, rig_xf, board_xf, board_f)
	b = b.orthonormalized()

func _sub(h: float, wh: float, rig_xf: Transform3D, board_xf: Transform3D, board_f: Vector3) -> void:
	_t += h
	var v0 := v
	s = clampf((wh + 0.1 - p.y) / 0.9, 0.0, 1.0)
	if not _wet and s > 0.12:
		_wet = true
		landed = true
		hit = v.length()
	v.y += (-G + G * 2.0 * s) * h
	var hv := Vector3(v.x, 0.0, v.z)
	var sp := hv.length()
	# à plat et vite, l'eau porte : le corps ricoche avant de s'enfoncer
	v.y += minf(0.09 * sp * sp, 16.0) * 4.0 * s * maxf(0.6 - s, 0.0) * h
	# freinage qui monte avec la vitesse : long dérapage, puis arrêt
	var kd := (1.3 + 0.5 * sp) * s
	v.x *= exp(-kd * h)
	v.z *= exp(-kd * h)
	v.y *= exp(-5.5 * s * h)
	# l'eau freine le bas du corps, le haut continue : la culbute vient de là
	if sp > 0.5:
		w += Vector3.UP.cross(hv / sp) * minf(kd * sp, 30.0) * (1.0 - s) * 0.75 * h
	# la planche ne le traverse pas : elle l'écarte
	var a0 := board_xf.origin - board_f * 1.2
	var c := Geometry3D.get_closest_point_to_segment(p, a0, board_xf.origin + board_f * 1.2)
	var off := Vector3(p.x - c.x, 0.0, p.z - c.z)
	if _t > 0.25 and absf(p.y - c.y) < 0.6 and off.length() < 0.55:
		var dir := off.normalized() if off.length() > 0.03 else board_f.cross(Vector3.UP).normalized() * _side
		v += dir * (0.55 - off.length()) * 45.0 * h
	# le gilet remet le corps à la verticale une fois l'élan passé
	w += b.y.cross(Vector3.UP) * 7.0 * s * h
	w *= exp(-(0.25 + 4.0 * s * smoothstep(0.2, 0.6, s)) * h)
	stun = maxf(stun - h / STUN_T, 0.0)
	_collide(h)
	w = w.limit_length(_wmax)
	p += v * h
	var a := w.length() * h
	if a > 0.00001:
		b = Basis(w.normalized(), a) * b
	# buste : il continue sur sa lancée quand le bassin est freiné
	var acc := b.inverse() * ((v - v0) / h + Vector3(0.0, G, 0.0))
	var pull := Vector2(acc.x, acc.z).limit_length(45.0)
	_chest_v += (-pull * 1.1 - _chest * lerpf(70.0, 32.0, stun) - _chest_v * lerpf(9.0, 5.0, stun)) * h
	_chest += _chest_v * h
	if _chest.length() > 0.8:
		_chest = _chest.limit_length(0.8)
		_chest_v *= 0.5
	for i in 4:
		_limb(i, h, wh, rig_xf, board_xf)

## Solide touché par une boule (centre q, rayon rad) : [normale, enfoncement, dur, obstacle], ou [] si rien.
func _touch(q: Vector3, rad: float) -> Array:
	var best := []
	var pen := rad - (q - ground_p).dot(ground_n)
	if pen > 0.0:
		best = [ground_n, pen, ground_hard, ""]
	for o: Array in solids:
		var top: float = o[3]
		var up := top - (q.y - rad)
		if up <= 0.0:
			continue
		var c := Geometry2D.get_closest_point_to_segment(Vector2(q.x, q.z), o[0], o[1])
		var d := Vector2(q.x, q.z) - c
		var l := d.length()
		var out := float(o[2]) + rad - l
		if out <= 0.0:
			continue
		# par-dessus ou par le côté, au plus court
		if up < out or l < 0.01:
			if best.is_empty() or up > float(best[1]):
				best = [Vector3.UP, up, true, str(o[4]) if o.size() > 4 else "ponton"]
		elif best.is_empty() or out > float(best[1]):
			best = [Vector3(d.x / l, 0.0, d.y / l), out, true, str(o[4]) if o.size() > 4 else "ponton"]
	return best

## Choc du corps contre le sol, la roche, un ponton... : l'impulsion est appliquée au point touché (tête, buste,
## bassin, genoux), c'est elle qui le fait rebondir, rouler et glisser.
func _collide(h: float) -> void:
	var touched := false
	for e: Array in BONES:
		var y: float = e[0]
		var arm := b * (chest_up() * y if y > 0.0 else Vector3(0.0, y, 0.0))
		var t := _touch(p + arm, e[1])
		if t.is_empty():
			continue
		touched = true
		var n: Vector3 = t[0]
		var mat: Array = HARD if t[2] else SOFT
		p += n * minf(float(t[1]) * minf(h * 25.0, 1.0), 0.05)
		var at := arm - n * float(e[1])
		if t[2] and str(t[3]) == "" and (v + w.cross(at)).dot(n) < -1.5:
			# la roche n'est jamais plate : chaque choc dévie et fait rouler autrement
			n = (n + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))).normalized()
		var vc := v + w.cross(at)
		var vn := vc.dot(n)
		if vn >= 0.0:
			continue
		var rn := at.cross(n)
		var jn := -(1.0 + (float(mat[0]) if vn < -1.0 else 0.0)) * vn / (1.0 + rn.length_squared() / INERTIA)
		var dv := n * jn
		var vt := vc - n * vn
		var sl := vt.length()
		if sl > 0.01:
			var tg := vt / sl
			dv -= tg * minf(float(mat[1]) * jn, sl / (1.0 + at.cross(tg).length_squared() / INERTIA))
		v += dv
		w += at.cross(dv) / INERTIA
		if -vn > bang:
			bang = -vn
			bang_p = p + at
			bang_n = n
			bang_hard = t[2]
			bang_what = t[3]
		if vn < -1.5:
			_wmax = MAX_W_HARD if t[2] else MAX_W
			stun = maxf(stun, smoothstep(1.5, 7.0, -vn) * (1.0 if t[2] else 0.6))
			# coup du lapin : le buste continue quand le bassin s'arrête
			var dl := b.inverse() * dv
			_chest_v -= Vector2(dl.x, dl.z).limit_length(9.0) * 0.8
	if touched:
		landed = true
		w *= exp(-2.5 * h)

func _limb(i: int, h: float, wh: float, rig_xf: Transform3D, board_xf: Transform3D) -> void:
	var j := b * _joint(i)
	var lmax := ARM if i < 2 else LEG
	var vj := v + w.cross(j)
	if _t < _pin_t[i] and not _pin.is_empty():
		var g := (rig_xf if i < 2 else board_xf) * _pin[i]
		if g.distance_to(p + j) < lmax * 1.04:
			_lv[i] = _lv[i].lerp((g - _lp[i]) / h, 0.3).limit_length(maxf(v.length() * 1.5, 6.0))
			_lp[i] = g
			return
		_pin_t[i] = 0.0
	var t := b * _muscle(i)
	var sl := clampf((wh + 0.1 - _lp[i].y) / 0.3, 0.0, 1.0)
	var vt := v + w.cross(t)
	var acc := (p + t - _lp[i]) * lerpf(38.0, 26.0, sl) * (1.0 - 0.85 * stun) + (vt - _lv[i]) * lerpf(4.5, 1.2, stun)
	acc.y += -G + G * 1.05 * sl
	_lv[i] += acc * h
	_lv[i] *= exp(-4.0 * sl * h)
	_lp[i] += _lv[i] * h
	# articulation : le membre ne s'étire pas et ne se replie pas dans le corps
	var d := _lp[i] - (p + j)
	var l := d.length()
	if l < 0.001:
		return
	var n := d / l
	var lim := clampf(l, lmax * 0.35, lmax)
	if lim != l:
		_lp[i] = p + j + n * lim
		var rv := (_lv[i] - vj).dot(n)
		if (l > lmax and rv > 0.0) or (l < lmax and rv < 0.0):
			_lv[i] -= n * rv
	# les pieds restent sous les hanches
	if i >= 2:
		var loc := b.inverse() * (_lp[i] - p)
		if loc.y > -0.2:
			loc.y = lerpf(loc.y, -0.2, minf(h * 30.0, 1.0))
			_lp[i] = p + b * loc
	# mains et pieds traînent sur le sol au lieu de passer à travers
	var c := _touch(_lp[i], 0.05)
	if not c.is_empty():
		var cn: Vector3 = c[0]
		_lp[i] += cn * minf(float(c[1]), 0.08)
		_lv[i] -= cn * minf(_lv[i].dot(cn), 0.0) * 1.15
		_lv[i] *= exp(-5.0 * h)

# --- Gréement ---------------------------------------------------------------------------------------------

func rig_start(world: Basis, spin: Vector3) -> void:
	rig_on = true
	rig_b = world.orthonormalized()
	_rw = spin.cross(rig_b.y)
	_rt = 0.0
	_slapped = false
	rig_slap = 0.0

## foot : pied de mât (monde). dv : vitesse perdue par la planche pendant l'image. deck : normale du pont.
func rig_step(dt: float, foot: Vector3, dv: Vector3, wind: Vector3, wh: float, deck: Vector3) -> void:
	var n := maxi(1, ceili(dt / STEP))
	var h := dt / float(n)
	dv = dv.limit_length(14.0) / float(n)
	for _i in n:
		_rt += h
		var u := rig_b.y
		# la planche freine, le gréement garde son élan
		var acc := Vector3.DOWN * G / RIG_L
		# vent : la voile lâchée porte encore un instant, puis elle bat
		acc += wind * wind.length() * (0.004 + 0.02 * exp(-_rt / 0.3))
		var dep := wh + 0.12 - (foot.y + u.y * 3.2)
		if dep > 0.0:
			if not _slapped:
				_slapped = true
				rig_slap = maxf(_rw.length() * 3.2, 0.5)
			acc.y += minf(dep, 1.0) * 38.0
			_rw *= exp(-7.0 * h)
		_rw += acc * h - dv / RIG_L
		_rw *= exp(-0.35 * h)
		_rw -= u * _rw.dot(u)
		_rw = _rw.limit_length(7.0)
		var u2 := (u + _rw * h).normalized()
		# le mât bute sur le pont
		var k := u2.dot(deck)
		if k < -0.08:
			u2 = (u2 - deck * (k + 0.08)).normalized()
			_rw -= deck * minf(_rw.dot(deck), 0.0)
		var ax := u.cross(u2)
		if ax.length() > 1e-6:
			rig_b = Basis(ax.normalized(), u.angle_to(u2)) * rig_b
	rig_b = rig_b.orthonormalized()
