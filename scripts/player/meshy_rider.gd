class_name MeshyRider
extends Rider
## Planchiste Meshy (squelette type Mixamo avec doigts) qui remplace le rider procédural.
## Rider calcule toujours la pose (planing, empannage, saut, chutes, waterstart) avec ses
## segments, qu'on cache ; on en relit le bassin, le buste, la tête, les pieds et les mains,
## puis on pose le squelette Meshy par IK à ses propres longueurs (pieds dans les straps,
## mains sur les tubes). Le personnage regarde +Z au repos (T-pose, combinaison, v5).

const SCENE := "res://assets/characters/windsurfer.glb"
const HARNESS := "res://assets/characters/harnais.glb"
const HARNESS_SCALE := Vector3(0.93, 0.9, 0.93)       # harnais ajusté à la taille (perso v5 en combinaison)
const HARNESS_SHIFT := Vector3(0.0, 0.02, 0.01)
const HARNESS_CENTER := Vector3(-0.01, 0.97, -0.03)    # centre du bassin (repos)
const HOOK_REST := Vector3(-0.02, 0.985, 0.215)        # crochet du harnais d'origine (repos)
const ANKLE_H := 0.124                                 # cheville au-dessus de la semelle
const ANKLE_BACK := 0.085                             # cheville derrière le strap (strap sur le cou-de-pied)
const M_HIP_HALF := 0.09
const M_SHOULDER_HALF := 0.193
const STAND_UP := 0.45                                # part de redressement du bassin
const BOOM_R := 0.017                                  # rayon du tube (grip compris)
const WRIST_BACK := 0.08                               # poignet en retrait du tube, dans l'axe de l'avant-bras
const WRIST_UP := 0.04                                 # poignet au-dessus de l'axe du tube (paume sur le tube)
const ARM_EXT := 0.93                                  # bras quasi tendus au planing
const FRONT_LEG := 0.92                                # extension de la jambe avant au planing
const HIP_SIT := 0.60                                  # hauteur du bassin au planing (part de la jambe)
const TORSO_MAX := 1.0                                 # inclinaison maxi du buste au harnais (rad)
const HIP_OUT := 0.70                                  # bassin au vent des pieds au planing (m)
const HIP_OUT_HANG := 0.14                             # recul supplémentaire au vent avec la vitesse
const SOLE_GAP := 0.004                                # semelle posée sur le pad (m)
const SOLE_SNAP := 0.05                                # écart pied/pad rattrapé (au-delà : pied levé)
const SLOW_HIP_UP := 0.07                             # basse vitesse : bassin remonté, jambes tendues
const SLOW_OUT := 0.14                                 # basse vitesse : bassin au vent des pieds (m)
const LINE_LEN := 0.7                                  # crochet -> point d'attache des bouts (tendus)
const HIPS_TO_CHEST := 0.7                             # bassin aligné sur le buste (dos moins creusé)

var _sk: Skeleton3D
var _rest: Array[Transform3D] = []
var _rest_local: Array[Transform3D] = []
var _par: PackedInt32Array
var _idx := {}
var _names: PackedStringArray
var _m_thigh := 0.386
var _m_shin := 0.386
var _m_uarm := 0.267
var _m_farm := 0.244
var _m_torso := 0.41
var _hook_rest := HOOK_REST
var _mlines: Array[MeshInstance3D] = []
var _g: Array[Transform3D] = []
var _ready_m := false
## écart entre la prise visée et le poignet (m), et entre la cheville visée et la cheville
var reach_error := 0.0
var foot_error := 0.0


func _init() -> void:
	super._init()
	name = "MeshyRider"
	# on garde les calculs du Rider mais pas ses maillages
	for c in _body.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false
	if _hair_mi:
		_hair_mi.visible = false
	set_process(false)
	var sc: Node3D = (load(SCENE) as PackedScene).instantiate()
	add_child(sc)
	_sk = sc.find_children("*", "Skeleton3D", true, false)[0]
	_detail_materials(sc)
	for i in _sk.get_bone_count():
		_idx[_sk.get_bone_name(i)] = i
		_names.append(_sk.get_bone_name(i))
		_par.append(_sk.get_bone_parent(i))
		_rest.append(_sk.get_bone_global_rest(i))
		_rest_local.append(_sk.get_bone_rest(i))
	_g.resize(_rest.size())
	_m_thigh = _rp("LeftUpLeg").distance_to(_rp("LeftLeg"))
	_m_shin = _rp("LeftLeg").distance_to(_rp("LeftFoot"))
	_m_uarm = _rp("LeftArm").distance_to(_rp("LeftForeArm"))
	_m_farm = _rp("LeftForeArm").distance_to(_rp("LeftHand"))
	_m_torso = (_rp("LeftArm").y + _rp("RightArm").y) * 0.5 - _rp("Hips").y
	# harnais : fixé sur le bassin, réduit autour du centre du bassin
	var ba := BoneAttachment3D.new()
	ba.bone_name = "Hips"
	_sk.add_child(ba)
	var hn: Node3D = (load(HARNESS) as PackedScene).instantiate()
	ba.add_child(hn)
	var shrink := Transform3D(Basis.from_scale(HARNESS_SCALE), HARNESS_CENTER - HARNESS_SCALE * HARNESS_CENTER + HARNESS_SHIFT)
	hn.transform = _rest[_idx["Hips"]].affine_inverse() * shrink
	_hook_rest = shrink * HOOK_REST
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.13, 0.13, 0.14)
	lm.roughness = 0.5
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0075
	cm.bottom_radius = 0.0075
	cm.height = 1.0
	cm.radial_segments = 8
	cm.rings = 1
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = lm
		mi.visible = false
		add_child(mi)
		_mlines.append(mi)
	_ready_m = true
	_drive()


## Matériau du perso : mêmes textures Meshy + grain, pores et humidité ajoutés en jeu.
static var _skin_shader: Shader
func _detail_materials(sc: Node) -> void:
	if _skin_shader == null:
		_skin_shader = load("res://shaders/rider_skin.gdshader")
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm == null or sm.albedo_texture == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = _skin_shader
			m.set_shader_parameter("albedo_tex", sm.albedo_texture)
			if sm.roughness_texture:
				m.set_shader_parameter("orm_tex", sm.roughness_texture)
			if sm.normal_texture:
				m.set_shader_parameter("normal_tex", sm.normal_texture)
			mi.set_surface_override_material(i, m)


var _pump := 0.0
var _cruise := 0.0   # navigation normale (pas de manœuvre) : pose bras tendus à basse vitesse
# lissage de la pose (ressorts amortis critiques, indépendants du framerate)
const SM_PARAM := 2.6      # assis/debout, accroupi, couché : transitions douces
const SM_PELVIS := 7.0    # bassin
const SM_TORSO := 6.0      # buste
var _sm := {}
var _shake_y := 0.0      # secousse verticale de la planche, absorbée par les jambes
var hide_head := false
var flail := 0.0          # chute en vol (0..1) : bras en moulinets, jambes qui battent
var _flail_k := 0.0
var _ep_s: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # pôles des coudes lissés
var _flail_t := 0.0   # vue POV : tête masquée (échelle quasi nulle)
var _sm_us := 0
var _sm_dt := 0.0
var _sm_pel := Vector3.ZERO
var _sm_pel_v := Vector3.ZERO
var _sm_tup := Vector3.UP
var _sm_tup_v := Vector3.ZERO
var _sm_init := false

static func _spring_f(x: float, v: float, target: float, w: float, dt: float) -> Vector2:
	var f := 1.0 + 2.0 * dt * w
	var hoo := dt * w * w
	var det := 1.0 / (f + dt * hoo)
	return Vector2((f * x + dt * v + dt * hoo * target) * det, (v + hoo * (target - x)) * det)

func _spring_v(x: Vector3, v: Vector3, target: Vector3, w: float, dt: float) -> Array:
	var f := 1.0 + 2.0 * dt * w
	var hoo := dt * w * w
	var det := 1.0 / (f + dt * hoo)
	return [(x * f + v * dt + target * (dt * hoo)) * det, (v + (target - x) * hoo) * det]

func _smooth_param(p: Dictionary, key: String, w: float) -> void:
	if not p.has(key):
		return
	var t := float(p[key])
	if not _sm.has(key) or _sm_dt <= 0.0:
		if not _sm.has(key):
			_sm[key] = Vector2(t, 0.0)
		p[key] = _sm[key].x
		return
	var st: Vector2 = _sm[key]
	st = _spring_f(st.x, st.y, t, w, _sm_dt)
	_sm[key] = st
	p[key] = st.x

func update_pose(p: Dictionary) -> void:
	_pump = float(p.get("pump", 0.0))
	_shake_y = float(p.get("shake_y", 0.0))
	var now := Time.get_ticks_usec()
	_sm_dt = clampf(float(now - _sm_us) / 1e6, 0.0, 0.1) if _sm_us > 0 else 0.0
	_sm_us = now
	if _fall_kind == "":
		var q := p.duplicate()
		_smooth_param(q, "hip_out", SM_PARAM)
		_smooth_param(q, "hang", SM_PARAM)
		_smooth_param(q, "crouch", SM_PARAM * 1.6)
		_smooth_param(q, "back_lean", SM_PARAM * 1.4)
		_smooth_param(q, "cruise", SM_PARAM * 1.5)
		_cruise = float(q.get("cruise", 0.0))
		_pump = float(q.get("pump", 0.0))
		super.update_pose(q)
	else:
		_cruise = 0.0
		super.update_pose(p)
	_drive()
	_sm_dt = 0.0


func set_fall(kind: String, t: float) -> void:
	var changed := kind != _fall_kind or not is_equal_approx(t, _fall_t)
	super.set_fall(kind, t)
	if changed:
		_drive()


func head_global() -> Vector3:
	if not _ready_m:
		return super.head_global()
	var p := _g[_idx["Head"]] * Vector3(0.0, 0.1, 0.02)
	return global_transform * p if is_inside_tree() else transform * p


func _rp(n: String) -> Vector3:
	return _rest[_idx[n]].origin


static func _frame(y: Vector3, z: Vector3) -> Basis:
	var yy := y.normalized()
	var zz := z - yy * z.dot(yy)
	if zz.length_squared() < 1e-8:
		zz = Vector3.FORWARD - yy * yy.z
		if zz.length_squared() < 1e-8:
			zz = Vector3.RIGHT
	zz = zz.normalized()
	return Basis(yy.cross(zz), yy, zz)


static func _aim_frame(d0: Vector3, p0: Vector3, d1: Vector3, p1: Vector3) -> Basis:
	return _frame(d1, p1) * _frame(d0, p0).inverse()


static func _pole_of(root: Vector3, mid: Vector3, tip: Vector3) -> Vector3:
	var d := tip - root
	if d.length_squared() < 1e-8:
		return mid - root
	d = d.normalized()
	return mid - (root + d * (mid - root).dot(d))


## Repère d'une pièce du Rider dans le repère du rider.
func _rx(mi: MeshInstance3D) -> Transform3D:
	return _body.transform * mi.transform


func _drive() -> void:
	if not _ready_m:
		return
	_line_a.visible = false
	_line_b.visible = false
	var pel := _rx(_pelvis_mi)
	var tor := _rx(_torso_mi)
	var hed := _rx(_head_mi)
	var pelvis := pel.origin
	var pup := pel.basis.y
	var pf := -pel.basis.z
	var tup := tor.basis.y.normalized()
	var fwd := -tor.basis.z
	# pieds : centre de semelle du Rider -> cheville Meshy
	var ank: Array[Vector3] = []
	var fdirs: Array[Vector3] = []
	var fys: Array[Vector3] = []
	var kpole: Array[Vector3] = []
	for i in 2:
		var ft := _rx(_foot[i])
		var fy := ft.basis.y.normalized()
		var fd := -ft.basis.z.normalized()
		var sole := ft.origin - fy * FOOT_H + fd * FOOT_FWD
		# semelle posée sur le pad : le Rider vise le haut du strap, 1 à 3 cm au-dessus du pont
		if _fall_kind == "" and _tuck_d < 0.05:
			var gap := sole.y - (Gear.deck_y(sole.x, sole.z) + Gear.PAD_H + SOLE_GAP)
			if gap > 0.0:
				sole.y -= minf(gap, SOLE_SNAP)
		ank.append(sole + fy * ANKLE_H - fd * ANKLE_BACK)
		fdirs.append(fd)
		fys.append(fy)
		var th := _rx(_thigh[i])
		kpole.append(_pole_of(th.origin, th.origin + th.basis.y * THIGH, ft.origin))
	# genoux écartés : chaque genou part du côté de son pied (avant vers l'avant, arrière vers
	# l'arrière), sinon l'IK les ramène l'un contre l'autre
	# au planing les genoux restent dans l'axe du corps (légère flexion vers la voile),
	# sans s'ouvrir vers l'avant et l'arrière de la planche
	var k_leg := smoothstep(0.02, 0.25, _hip_out) if _fall_kind == "" else 0.0
	# à basse vitesse aussi : genoux dans l'axe, pas de position accroupie jambes ouvertes
	var k_knee := k_leg if _fall_kind == "" else 0.0   # debout à l'arrêt : jambes tendues
	var sep := ank[0] - ank[1]
	if sep.length() > 0.05:
		sep = sep.normalized()
		var so := lerpf(0.8, 0.2, k_knee)
		var lee := Vector3(-_side, 0.15, 0.0) * 1.2 * k_knee
		kpole[0] = (kpole[0] + sep * so + lee).normalized()
		kpole[1] = (kpole[1] - sep * so + lee).normalized()
	# mains : prise du Rider -> poignet Meshy
	var grip: Array[Vector3] = []
	var wt: Array[Vector3] = []
	var epole: Array[Vector3] = []
	for i in 2:
		var hx := _rx(_hand[i])
		var hy := hx.basis.y.normalized()
		var gp := hx.origin + hy * HAND
		grip.append(gp)
		# coudes stables (remi : les bras partaient dans tous les sens) : pli toujours vers le
		# bas et vers l'extérieur du corps, sans dépendre du coude procédural qui pouvait
		# basculer ; lissé dans le temps pour qu'il ne saute jamais d'une image à l'autre
		var ls := _rx(_uarm[i]).origin - _rx(_uarm[1 - i]).origin
		ls = ls.normalized() if ls.length_squared() > 1e-8 else Vector3.ZERO
		var ep_t := (Vector3.DOWN + ls * 0.55).normalized()
		if _ep_s[i] == Vector3.ZERO or _sm_dt <= 0.0:
			_ep_s[i] = ep_t
		else:
			_ep_s[i] = _ep_s[i].slerp(ep_t, 1.0 - exp(-8.0 * _sm_dt)).normalized()
		epole.append(_ep_s[i])
	# à l'eau et au waterstart : jamais les bras croisés (chaque main prend le côté du wishbone
	# qui est de son côté du corps)
	if _fall_kind == "water" or _fall_kind == "waterstart":
		var ls := _rx(_uarm[0]).origin - _rx(_uarm[1]).origin
		if (grip[0] - grip[1]).dot(ls) < 0.0:
			var g0 := grip[0]
			grip[0] = grip[1]
			grip[1] = g0
			var e0 := epole[0]
			epole[0] = epole[1]
			epole[1] = e0
	# chute : le corps part dans tous les sens, bras en moulinets pour se rattraper,
	# jambes qui battent (le tout autour du bassin, mêlé à la pose de chute)
	_flail_k = move_toward(_flail_k, flail, maxf(_sm_dt, 0.0) * 4.0)
	if _flail_k > 0.01 and _fall_kind != "" and _fall_kind != "water" and _fall_kind != "waterstart":
		_flail_t += maxf(_sm_dt, 0.0)
		var up := tup
		var fw := fwd - up * fwd.dot(up)
		fw = fw.normalized() if fw.length_squared() > 1e-6 else Vector3.FORWARD
		var lat := up.cross(fw).normalized()
		for i in 2:
			var sgn := 1.0 if i == 0 else -1.0
			var sh := pelvis + up * 0.45 + lat * sgn * 0.2
			var ph := _flail_t * (5.5 + 0.9 * float(i)) + float(i) * 2.1
			var arm_p := sh + lat * sgn * 0.3 + (up * cos(ph) + fw * sin(ph)) * 0.32
			grip[i] = grip[i].lerp(arm_p, _flail_k)
			var lp := _flail_t * (4.2 + 1.0 * float(i)) + float(i) * 1.4
			var leg_p := pelvis + lat * sgn * (0.16 + 0.12 * sin(lp * 0.7)) - up * (0.62 + 0.12 * cos(lp)) + fw * 0.35 * sin(lp)
			ank[i] = ank[i].lerp(leg_p, _flail_k * 0.85)
	else:
		_flail_t = 0.0
	var tube := grip[0] - grip[1]
	tube = tube.normalized() if tube.length_squared() > 1e-6 else Vector3.FORWARD
	var hdir: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]
	var hpalm: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN]
	var lat_h := _rx(_thigh[0]).origin - pelvis
	lat_h = lat_h.normalized() if lat_h.length_squared() > 1e-8 else Vector3.FORWARD
	var lat_s := _rx(_uarm[0]).origin - (pelvis + tup * TORSO)
	lat_s = lat_s - tup * lat_s.dot(tup)
	lat_s = lat_s.normalized() if lat_s.length_squared() > 1e-8 else Vector3.FORWARD

	# bassin et buste aux longueurs Meshy : pieds atteignables, mains atteignables.
	# Le corps reste à peu près droit des pieds aux épaules, comme au harnais.
	var legs := (_m_thigh + _m_shin) * 0.985
	var arm := (_m_uarm + _m_farm) * 0.98
	for i in 2:
		var sh0 := pelvis + tup * _m_torso + lat_s * (M_SHOULDER_HALF if i == 0 else -M_SHOULDER_HALF)
		wt.append(grip[i] + (sh0 - grip[i]).normalized() * WRIST_BACK + Vector3.UP * WRIST_UP)
	# moins assis que le rider procédural : bassin plus haut, jambes plus tendues
	var k_sl := 0.0
	if _fall_kind == "":
		var tuck_k := 1.0 - clampf(_tuck_d / 0.32, 0.0, 1.0)
		# f : force dans la voile (0 voile vide, 1 pleine puissance au harnais)
		var f := smoothstep(0.04, 0.45, _hip_out)
		var k_pl := smoothstep(0.02, 0.25, _hip_out) * tuck_k
		var su := STAND_UP * (1.0 - _crouch) * tuck_k * (1.0 - k_pl)
		var midf := (ank[0] + ank[1]) * 0.5
		var tall := Vector3(midf.x, midf.y + legs, pelvis.z)
		pelvis = pelvis.lerp(tall, su)
		# basse vitesse, voile tenue : debout entre les pieds, bassin et buste reculés au
		# vent, genoux souples, bras tendus ; la voile reste à distance du corps
		k_sl = _cruise * (1.0 - k_pl) * tuck_k * (1.0 - _crouch)
		if k_sl > 0.0:
			var ps := ank[0].lerp(ank[1], 0.55)
			ps.x += _side * SLOW_OUT
			# jambes tendues (remi : à l'arrêt on est debout, pas en fente) : hauteur calculée
			# pour que chaque jambe, écartée vers son pied, soit presque à pleine longueur
			var rs := legs * 0.99
			var hx := Vector2(ank[0].x - ank[1].x, ank[0].z - ank[1].z).length() * 0.5
			# + écart os Hips -> articulations des hanches (sinon les genoux restent pliés)
			ps.y = midf.y + sqrt(maxf(rs * rs - hx * hx - SLOW_OUT * SLOW_OUT, 0.1)) + SLOW_HIP_UP
			pelvis = pelvis.lerp(ps, k_sl)
		# au planing : assis dans le harnais, fesses au vent hors du rail, au-dessus du pied
		# arrière ; genoux fléchis, c'est le harnais qui porte le poids
		if k_pl > 0.0:
			# plus il y a de puissance, plus le corps recule et part au vent (contrepoids)
			var pt := ank[0].lerp(ank[1], lerpf(0.55, 0.62, f))
			var out := lerpf(0.12, HIP_OUT, f) + HIP_OUT_HANG * _hang
			pt.x += _side * out
			# jambes presque tendues : la hauteur suit l'écart au vent (corps gainé, pas assis)
			var reach := legs * lerpf(0.97, HIP_SIT + 0.1, f)
			pt.y = midf.y + sqrt(maxf(reach * reach - out * out, (legs * 0.5) * (legs * 0.5))) - 0.03 * _hang
			# remi : au harnais on place d'abord le corps par le bout tendu. Le crochet est à
			# LINE_LEN des attaches du wishbone, dans la direction du contrepoids ; le bassin
			# s'en déduit, les jambes et les bras suivent ensuite.
			if _hooked and _ha != _hb:
				var lm := (_ha + _hb) * 0.5
				var pfh := Vector3(pf.x, 0.0, pf.z)
				pfh = pfh.normalized() if pfh.length_squared() > 1e-6 else Vector3(-_side, 0.0, 0.0)
				var dv := pt + pfh * 0.22 - lm
				if dv.length_squared() > 1e-6:
					pt = pt.lerp(lm + dv.normalized() * LINE_LEN - pfh * 0.22, 0.85)
			pelvis = pelvis.lerp(pt, k_pl)
		# en l'air (et vite) : bassin reculé vers la poupe, sous la voile bordée en arrière
		if _back > 0.0:
			pelvis += Vector3(0.0, -0.05, 0.12) * _back
	# corps gainé : le buste prolonge la jambe avant (suspendu au harnais, pas assis)
	if _fall_kind == "" and _tuck_d < 0.05:
		pelvis = _pull(pelvis + lat_h * M_HIP_HALF, ank[0], legs, 1.0) - lat_h * M_HIP_HALF
		# buste dans le prolongement des jambes (des pieds au bassin), au vent, un peu
		# plus redressé que les jambes : contrepoids, pas penché vers la voile
		var line := (pelvis - (ank[0] + ank[1]) * 0.5).normalized()
		# au planing le buste descend encore un peu plus bas que la ligne des jambes
		# (contrepoids) ; à basse vitesse il reste un peu plus droit
		var lax := Vector3.UP.cross(line)
		if lax.length_squared() > 1e-6:
			line = line.rotated(lax.normalized(), 0.24 * smoothstep(0.1, 0.45, _hip_out) - 0.1 * k_sl)
		tup = tup.slerp(line, maxf(0.9 * smoothstep(0.02, 0.4, _hip_out), 0.75 * k_sl)).normalized()
		# au harnais : le buste s'incline juste assez pour que les épaules soient à bras presque
		# tendus des mains (cherché entre la ligne des jambes et la direction des mains)
		if _hooked and _ha != _hb and k_leg > 0.5:
			var hm := (wt[0] + wt[1]) * 0.5
			var toh := (hm - pelvis).normalized()
			var best := tup
			var be := 1e9
			for j in 13:
				var cand := tup.slerp(toh, float(j) / 12.0 * 0.8).normalized()
				var e := absf((pelvis + cand * _m_torso).distance_to(hm) - arm * 0.97)
				if e < be:
					be = e
					best = cand
			tup = tup.slerp(best, k_leg).normalized()
	var straight := _fall_kind == "" and _tuck_d < 0.05 and _crouch < 0.3
	var hang_lines := straight and _hooked and _ha != _hb and k_leg > 0.5
	var body_lock := hang_lines or (straight and k_sl > 0.5)
	var line_mid := (_ha + _hb) * 0.5
	var tup_body := tup
	var pf_h := Vector3(pf.x, 0.0, pf.z)
	pf_h = pf_h.normalized() if pf_h.length_squared() > 1e-6 else Vector3(-_side, 0.0, 0.0)
	for _it in 14:
		if straight:
			# jambe avant quasi tendue : le corps reste droit, suspendu au harnais
			var hf := pelvis + lat_h * M_HIP_HALF
			var dfl := hf - ank[0]
			var want := legs * (0.92 if hang_lines else FRONT_LEG)
			if dfl.length() < want and dfl.length_squared() > 1e-6:
				pelvis += dfl.normalized() * (want - dfl.length()) * 0.6
			if hang_lines:
				# jambe arrière aussi presque tendue (genoux à peine fléchis)
				var hb := pelvis - lat_h * M_HIP_HALF
				var dbl := hb - ank[1]
				var wb := legs * 0.86
				if dbl.length() < wb and dbl.length_squared() > 1e-6:
					pelvis += dbl.normalized() * (wb - dbl.length()) * 0.5
		pelvis = _pull(pelvis + lat_h * M_HIP_HALF, ank[0], legs, 1.0) - lat_h * M_HIP_HALF
		pelvis = _pull(pelvis - lat_h * M_HIP_HALF, ank[1], legs, 1.0) + lat_h * M_HIP_HALF
		var sc := pelvis + tup * _m_torso
		var push := Vector3.ZERO
		for i in 2:
			var sh := sc + lat_s * (M_SHOULDER_HALF if i == 0 else -M_SHOULDER_HALF)
			var d := wt[i] - sh
			var ex := d.length() - arm
			if ex > 0.0:
				push += d.normalized() * ex
			elif straight and d.length() < arm * ARM_EXT:
				# bras presque tendus : le corps part en arrière, suspendu au wishbone
				push += d.normalized() * (d.length() - arm * ARM_EXT)
		# bouts de harnais toujours tendus : le corps pend au wishbone, fesses au vent
		# (contrepoids) ; s'ils se détendent, le bassin recule au lieu d'avancer vers la voile
		var line_push := Vector3.ZERO
		if hang_lines:
			var hk := pelvis + pf_h * 0.22
			var dl := hk - line_mid
			if dl.length_squared() > 1e-6 and dl.length() < LINE_LEN:
				line_push = dl.normalized() * (LINE_LEN - dl.length())
		if push.length_squared() < 1e-6 and line_push.length_squared() < 1e-6:
			break
		pelvis += line_push * 0.5
		if push.length_squared() < 1e-6:
			continue
		# le buste s'incline vers la prise ; au planing il reste dans l'axe des jambes (gainé)
		# et ne plonge pas vers le wishbone : seuls les bras vont chercher la prise
		var t_arm := (sc + push * 1.1 - pelvis).normalized()
		tup = t_arm if not body_lock else tup_body.slerp(t_arm, 0.2 if hang_lines else 0.3).normalized()
		if straight:
			# dos droit, buste à 35° maxi : au-delà c'est le bassin qui part au vent
			var ang := tup.angle_to(Vector3.UP)
			var tmax := lerpf(0.3, TORSO_MAX, smoothstep(0.04, 0.45, _hip_out))
			if ang > tmax:
				var ax := Vector3.UP.cross(tup)
				if ax.length_squared() > 1e-8:
					tup = Vector3.UP.rotated(ax.normalized(), tmax)
			pelvis += push * (0.15 if hang_lines else 0.3)
		else:
			pelvis += push * 0.12
	# le bassin reste bien au-dessus du pont : assis dans le harnais, jamais fesses dans l'eau
	if _fall_kind == "":
		# en l'air, genoux groupés : la planche remonte sous les fesses, le plancher s'abaisse
		var floor_y := (ank[0].y + ank[1].y) * 0.5 + legs * lerpf(0.62, 0.3, clampf(_tuck_d / 0.32, 0.0, 1.0))
		pelvis.y = maxf(pelvis.y, floor_y)
	# pas de saut de pose d'une image à l'autre : bassin et buste suivent leur cible en
	# ressort amorti ; les membres sont ensuite résolus vers les pieds et mains (IK)
	if not _sm_init or pelvis.distance_to(_sm_pel) > 0.8:
		_sm_init = true
		_sm_pel = pelvis
		_sm_pel_v = Vector3.ZERO
		_sm_tup = tup
		_sm_tup_v = Vector3.ZERO
	elif _sm_dt > 0.0:
		var wp := SM_PELVIS * (1.6 if _fall_kind != "" else 1.0)
		var r1 := _spring_v(_sm_pel, _sm_pel_v, pelvis, wp, _sm_dt)
		_sm_pel = r1[0]
		_sm_pel_v = r1[1]
		var r2 := _spring_v(_sm_tup, _sm_tup_v, tup, SM_TORSO * (1.6 if _fall_kind != "" else 1.0), _sm_dt)
		_sm_tup = r2[0]
		_sm_tup_v = r2[1]
	pelvis = _sm_pel - Vector3(0.0, _shake_y, 0.0)
	# pompage : ajouté après le ressort pour rester sec ; léger appui du corps quand la
	# main arrière borde d'un coup (la voile fait le travail)
	if _pump > 0.0 and _fall_kind == "":
		pelvis += Vector3(_side * 0.04, -0.035, 0.03) * _pump
	if _sm_tup.length_squared() > 1e-6:
		tup = _sm_tup.normalized()
	var front_bone := "Right" if _side > 0.0 else "Left"
	var base := _frame(Vector3.UP, Vector3.BACK)
	# bassin : il prend l'inclinaison du buste (dos droit) mais garde son orientation
	# (hanches dans l'axe de la planche) ; sinon les jambes se ferment et se croisent
	var up_h := pup.slerp(tup, 0.85 if _fall_kind == "" else 0.3).normalized()
	var r_hips := _frame(up_h, pf) * base.inverse()
	var r_chest := _frame(tup, fwd) * base.inverse()
	var r_head := _frame(hed.basis.y, -hed.basis.z) * base.inverse()
	var q_c := Quaternion(r_chest.orthonormalized())
	# dos droit et gainé (pas de cambrure) : le bassin suit le buste, la colonne reste
	# alignée ; c'est la flexion des hanches et des genoux qui « assoit » le rider
	var q_h := Quaternion(r_hips.orthonormalized())
	var rot := {
		"Spine02": Basis(q_h.slerp(q_c, 0.4)),
		"Spine01": Basis(q_h.slerp(q_c, 0.75)),
		"Spine": r_chest,
		"neck": Basis(q_c.slerp(Quaternion(r_head.orthonormalized()), 0.5)),
		"Head": r_head,
	}
	var lim := {}
	var curl := {}
	reach_error = 0.0
	foot_error = 0.0
	var n := _rest.size()
	for i in n:
		var bn := _names[i]
		var pi := _par[i]
		var xf: Transform3D
		if pi < 0:
			xf = Transform3D(r_hips * _rest[i].basis, pelvis)
		else:
			xf = _g[pi] * _rest_local[i]
			if rot.has(bn):
				xf.basis = (rot[bn] as Basis) * _rest[i].basis
		var sd := "Left" if bn.begins_with("Left") else ("Right" if bn.begins_with("Right") else "")
		if sd != "":
			var k := 0 if sd == front_bone else 1
			var part := bn.substr(sd.length())
			match part:
				"UpLeg":
					var hip := xf.origin
					var knee := _ik(hip, ank[k], _m_thigh, _m_shin, kpole[k])
					lim[sd + "Leg"] = _pole_of(hip, knee, ank[k])
					xf.basis = _aim(i, _idx[sd + "Leg"], knee - hip, lim[sd + "Leg"], Vector3.BACK)
				"Leg":
					if lim.has(bn):
						xf.basis = _aim(i, _idx[sd + "Foot"], ank[k] - xf.origin, lim[bn], Vector3.BACK)
				"Foot":
					foot_error = maxf(foot_error, (xf.origin - ank[k]).length())
					var r0 := _rp(sd + "ToeBase") - _rp(sd + "Foot")
					var hz := Vector2(r0.x, r0.z).length()
					xf.basis = _aim(i, _idx[sd + "ToeBase"], fdirs[k] * hz + fys[k] * r0.y, fys[k], Vector3.UP)
				"ToeBase":
					var r0 := _rp(sd + "Toe_end") - _rp(sd + "ToeBase")
					var hz := Vector2(r0.x, r0.z).length()
					xf.basis = _aim(i, _idx[sd + "Toe_end"], fdirs[k] * hz + fys[k] * minf(r0.y, -0.005), fys[k], Vector3.UP)
				"Arm":
					# prise par-dessus : paume posée sur le tube, poignet dans l'axe de l'avant-bras
					var sh := xf.origin
					var fa := (grip[k] - sh).normalized()
					var elbow := sh
					for _r in 2:
						var pn := tube.cross(fa)
						pn = pn.normalized() if pn.length_squared() > 1e-6 else Vector3.DOWN
						if pn.y > 0.0:
							pn = -pn
						wt[k] = grip[k] - fa * WRIST_BACK - pn * WRIST_UP
						hpalm[k] = pn
						elbow = _ik(sh, wt[k], _m_uarm, _m_farm, epole[k])
						var nf := wt[k] - elbow
						if nf.length_squared() > 1e-6:
							fa = nf.normalized()
					hdir[k] = fa
					lim[sd + "ForeArm"] = _pole_of(sh, elbow, wt[k])
					xf.basis = _aim(i, _idx[sd + "ForeArm"], elbow - sh, lim[sd + "ForeArm"], Vector3.FORWARD)
				"ForeArm":
					if lim.has(bn):
						xf.basis = _aim(i, _idx[sd + "Hand"], wt[k] - xf.origin, lim[bn], Vector3.FORWARD)
				"Hand":
					reach_error = maxf(reach_error, (xf.origin - wt[k]).length())
					var dh := hdir[k]
					var pn := hpalm[k] - dh * hpalm[k].dot(dh)
					pn = pn.normalized() if pn.length_squared() > 1e-6 else Vector3.DOWN
					xf.basis = _aim_frame(_rp(sd + "HandMiddle1") - _rp(sd + "Hand"), _palm(sd), dh, pn) * _rest[i].basis
					curl[sd] = dh.cross(pn).normalized()
				_:
					# doigts enroulés autour du tube
					if curl.has(sd) and part.begins_with("Hand") and (bn.ends_with("1") or bn.ends_with("2") or bn.ends_with("3")):
						var ang := 0.4 if bn.contains("Thumb") else (1.15 if bn.ends_with("1") else (1.25 if bn.ends_with("2") else 0.8))
						xf.basis = Basis(curl[sd], ang) * xf.basis
		_g[i] = xf
	for i in n:
		var pi := _par[i]
		var loc := _g[i] if pi < 0 else _g[pi].affine_inverse() * _g[i]
		_sk.set_bone_pose_position(i, loc.origin)
		_sk.set_bone_pose_rotation(i, Quaternion(loc.basis.orthonormalized()))
	_sk.set_bone_pose_scale(_idx["Head"], Vector3.ONE * (0.001 if hide_head else 1.0))
	# bout de harnais accroché : V du crochet aux deux attaches du wishbone
	var show := _hooked and _fall_kind == "" and _flail_k < 0.05 and _ha != _hb
	var hook := _g[_idx["Hips"]] * (_rest[_idx["Hips"]].affine_inverse() * _hook_rest)
	for k in 2:
		_mlines[k].visible = show
		if show:
			var b: Vector3 = _ha if k == 0 else _hb
			var d := b - hook
			if d.length_squared() < 1e-6:
				_mlines[k].visible = false
				continue
			_mlines[k].transform = Transform3D(_frame(d, Vector3.FORWARD).scaled_local(Vector3(1.0, d.length(), 1.0)), (hook + b) * 0.5)


func _aim(i: int, c: int, dir: Vector3, pole: Vector3, rest_pole: Vector3) -> Basis:
	var r0 := _rest[c].origin - _rest[i].origin
	return _aim_frame(r0, rest_pole, dir, pole) * _rest[i].basis


## Normale de paume au repos : en A-pose la paume regarde la cuisse.
func _palm(sd: String) -> Vector3:
	var a := _rp(sd + "HandIndex1") - _rp(sd + "HandPinky1")
	var d := _rp(sd + "HandMiddle1") - _rp(sd + "Hand")
	var nrm := d.cross(a).normalized()
	# A-pose : la paume regarde la cuisse ; T-pose (bras à l'horizontale) : elle regarde le sol
	if absf(nrm.y) > absf(nrm.x):
		return nrm if nrm.y < 0.0 else -nrm
	var inward := Vector3(-1.0 if sd == "Left" else 1.0, 0.0, 0.0)
	return nrm if nrm.dot(inward) > 0.0 else -nrm


## Recalage instantané (téléport après une chute) : ressorts remis à zéro au prochain calcul.
func snap_pose() -> void:
	_ep_s = [Vector3.ZERO, Vector3.ZERO]
	_sm_init = false
	_sm.clear()
	_sm_us = 0
	_flail_k = 0.0
