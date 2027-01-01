class_name Replay
extends Control
## Replay : le jeu garde en continu les dernières secondes de navigation et permet de les
## revoir (ralenti, retour arrière, plusieurs caméras) puis d'en tirer une photo.
##
## Pas d'images ni de vidéo : on note, environ 30 fois par seconde, ce qui bouge à l'écran
## (transformées des pièces du planchiste, os du squelette, état de la voile, sillage et ombre
## sur la mer, caméra du jeu). Une prise coûte une fraction de milliseconde, sans allocation :
## tout tient dans des tableaux préalloués (anneau). À la lecture, la simulation est en pause
## et l'on repose ces valeurs, interpolées entre deux prises ; la mer suit l'horloge du replay.
##
## Clavier : Espace lecture/pause, flèches gauche/droite reculer/avancer (image par image en
## pause), haut/bas vitesse, C caméra, P mode photo sur l'image, H masquer, Échap ou B quitter.
## Caméra libre : ZQSD (WASD), A/E (Q/E) descendre/monter, Maj rapide, souris, molette zoom.
## Manette : A lecture/pause, croix gauche/droite et haut/bas, Y caméra, X photo, B quitter,
## sticks pour la caméra libre.

signal closed
signal photo_requested

const SECONDS := 20.0          # durée gardée
const HZ := 30.0               # prises par seconde au maximum
const CAP := int(SECONDS * HZ) + 4
const SPEEDS := [1.0, 0.5, 0.25, 0.1]
const CAMS := ["JEU", "POURSUITE", "TRÉPIED", "LIBRE"]
const OCEAN_KEYS := ["board_fx", "board_spd", "sh_on", "sh_y", "sh_tri", "sh_board", "sh_body", "wake_pts", "wake_s", "wake_n"]
const RIG_KEYS := ["_rot", "_belly", "_clock", "_side", "_camber", "_twist", "_flutter", "head_flick"]
const FREE_SPEED := 6.0

var main: Node
var camera: Camera3D
var active := false
var enabled := true            # Settings.q "replay" (faux = aucun enregistrement)

# --- enregistrement ---
var _nodes: Array[Node3D] = []
var _sk: Skeleton3D
var _head_bone := -1
var _rig: Node3D
var _spray: GPUParticles3D
var _nb := 0                    # os
var _o_bones := 0               # décalages dans une prise
var _o_rig := 0
var _o_cam := 0
var _o_misc := 0
var _stride := 0
var _buf := PackedFloat32Array()
var _vis := PackedByteArray()
var _times := PackedFloat64Array()
var _ocean: Array = []
var _head := 0                  # prochaine case libre
var _count := 0
var _last_t := -1.0
var _player_id := 0

# --- lecture ---
var _pt := 0.0                  # temps de lecture (horloge de main.time_s)
var _playing := true
var _speed_i := 0
var _cam := 1
var _ui_on := true
var _saved := {}
var _off_particles: Array = []
var _photo := false             # le mode photo est ouvert par-dessus le replay
var _scrub_hold := 0.0
var _toast := ""
var _toast_t := 0.0
# caméras
var _c_pos := Vector3.ZERO
var _c_look := Vector3.ZERO
var _c_ang := 0.0
@warning_ignore("unused_private_class_variable")
var _c_fov := 55.0
var _c_zoom := 1.0
var _c_snap := true            # la poursuite se place d'un coup (sans traverser la voile)
var _f_yaw := 0.0
var _f_pitch := 0.0
var _rec_us := 0.0              # coût moyen d'une prise (µs), pour le banc de test

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_unhandled_input(false)

## Touche du replay (B, bouton Select maintenu non : le menu pause a un bouton).
static func ensure_action() -> void:
	if InputMap.has_action("replay"):
		return
	InputMap.add_action("replay", 0.2)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_B
	InputMap.action_add_event("replay", k)

func has_data() -> bool:
	return _count >= 2

func clear() -> void:
	_count = 0
	_head = 0
	_last_t = -1.0

# --- Enregistrement --------------------------------------------------------------

## Liste des pièces suivies : tout le Node3D du planchiste, sauf particules, sillage
## (top_level), corps procédural caché du Rider, intérieur des scènes importées (on garde leur
## racine) et intérieur du squelette (les os sont notés à part).
func _collect() -> bool:
	_nodes.clear()
	var p: Node3D = main.get("player")
	if p == null:
		return false
	_player_id = p.get_instance_id()
	var rider: Node = p.get("rider")
	var skip := {}
	if rider:
		for k in ["_body", "_hair_mi", "_line_a", "_line_b"]:
			var n = rider.get(k)
			if n is Node:
				skip[n] = true
	_walk(p, skip)
	_sk = null
	if rider:
		var found := rider.find_children("*", "Skeleton3D", true, false)
		if not found.is_empty():
			_sk = found[0]
	_nb = _sk.get_bone_count() if _sk else 0
	_head_bone = _sk.find_bone("Head") if _sk else -1
	_rig = p.get("rig")
	_spray = p.get("spray")
	_o_bones = _nodes.size() * 12
	_o_rig = _o_bones + _nb * 7
	_o_cam = _o_rig + RIG_KEYS.size() + 1
	_o_misc = _o_cam + 13
	_stride = _o_misc + 4
	_buf.resize(CAP * _stride)
	_vis.resize(CAP * _nodes.size())
	_times.resize(CAP)
	_ocean.resize(CAP)
	clear()
	return true

func _walk(n: Node, skip: Dictionary) -> void:
	if skip.has(n) or n is GPUParticles3D or n is CPUParticles3D or n is Skeleton3D:
		return
	if n is Node3D:
		if (n as Node3D).top_level:
			return
		_nodes.append(n)
	if n.scene_file_path != "" and n != main.get("player"):
		# scène importée (GLB) : sa racine suffit, sauf le squelette qu'on va chercher à part
		return
	for c in n.get_children():
		_walk(c, skip)

func _valid() -> bool:
	if _nodes.is_empty():
		return false
	var p: Node = main.get("player")
	if p == null or p.get_instance_id() != _player_id:
		return false
	for n in _nodes:
		if not is_instance_valid(n):
			return false
	return _sk == null or is_instance_valid(_sk)

func _can_record() -> bool:
	if not enabled or main == null or not main.get("built"):
		return false
	var m: String = main.get("mode")
	if m != "free" and m != "race":
		return false
	return not main.get("paused")

func _record() -> void:
	var t: float = main.get("time_s")
	if _last_t >= 0.0 and t < _last_t:
		clear()   # horloge remise à zéro (nouvelle session)
	if _last_t >= 0.0 and t - _last_t < 1.0 / HZ - 0.002:
		return
	if not _valid():
		if not _collect():
			return
	var t0 := Time.get_ticks_usec()
	var i := _head
	var o := i * _stride
	var b := _buf
	var nn := _nodes.size()
	var vo := i * nn
	for k in nn:
		var n: Node3D = _nodes[k]
		var x := n.transform
		b[o] = x.basis.x.x; b[o + 1] = x.basis.x.y; b[o + 2] = x.basis.x.z
		b[o + 3] = x.basis.y.x; b[o + 4] = x.basis.y.y; b[o + 5] = x.basis.y.z
		b[o + 6] = x.basis.z.x; b[o + 7] = x.basis.z.y; b[o + 8] = x.basis.z.z
		b[o + 9] = x.origin.x; b[o + 10] = x.origin.y; b[o + 11] = x.origin.z
		_vis[vo + k] = 1 if n.visible else 0
		o += 12
	o = i * _stride + _o_bones
	for k in _nb:
		var pp := _sk.get_bone_pose_position(k)
		var q := _sk.get_bone_pose_rotation(k)
		b[o] = pp.x; b[o + 1] = pp.y; b[o + 2] = pp.z
		b[o + 3] = q.x; b[o + 4] = q.y; b[o + 5] = q.z; b[o + 6] = q.w
		o += 7
	o = i * _stride + _o_rig
	if _rig:
		for k in RIG_KEYS.size():
			b[o + k] = float(_rig.get(RIG_KEYS[k]))
		b[o + RIG_KEYS.size()] = 1.0 if _rig.get("_hooked") else 0.0
	o = i * _stride + _o_cam
	var cx := camera.global_transform
	b[o] = cx.basis.x.x; b[o + 1] = cx.basis.x.y; b[o + 2] = cx.basis.x.z
	b[o + 3] = cx.basis.y.x; b[o + 4] = cx.basis.y.y; b[o + 5] = cx.basis.y.z
	b[o + 6] = cx.basis.z.x; b[o + 7] = cx.basis.z.y; b[o + 8] = cx.basis.z.z
	b[o + 9] = cx.origin.x; b[o + 10] = cx.origin.y; b[o + 11] = cx.origin.z
	b[o + 12] = camera.fov
	o = i * _stride + _o_misc
	b[o] = 1.0 if (_spray and _spray.emitting) else 0.0
	b[o + 1] = _spray.amount_ratio if _spray else 0.0
	b[o + 2] = _sk.get_bone_pose_scale(_head_bone).x if (_sk and _head_bone >= 0) else 1.0
	var pl = main.get("player")
	b[o + 3] = pl.vh.length() if pl else 0.0
	var oc = main.get("ocean")
	var ov: Array = _ocean[i] if _ocean[i] is Array else []
	ov.resize(OCEAN_KEYS.size())
	if oc and oc.mat:
		for k in OCEAN_KEYS.size():
			ov[k] = oc.mat.get_shader_parameter(OCEAN_KEYS[k])
	_ocean[i] = ov
	_times[i] = t
	_head = (_head + 1) % CAP
	_count = mini(_count + 1, CAP)
	_last_t = t
	_rec_us = lerpf(_rec_us, float(Time.get_ticks_usec() - t0), 0.05) if _rec_us > 0.0 else float(Time.get_ticks_usec() - t0)

# --- Lecture : accès à l'anneau -------------------------------------------------------

func _phys(li: int) -> int:
	return posmod(_head - _count + li, CAP)

func t_first() -> float:
	return _times[_phys(0)]

func t_last() -> float:
	return _times[_phys(_count - 1)]

## Prises encadrant le temps t : [indice physique a, indice physique b, poids de b].
func _find(t: float) -> Array:
	var lo := 0
	var hi := _count - 1
	if t <= _times[_phys(0)]:
		return [_phys(0), _phys(0), 0.0]
	if t >= _times[_phys(hi)]:
		return [_phys(hi), _phys(hi), 0.0]
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if _times[_phys(mid)] <= t:
			lo = mid
		else:
			hi = mid
	var a := _phys(lo)
	var c := _phys(hi)
	var span := _times[c] - _times[a]
	return [a, c, clampf((t - _times[a]) / span, 0.0, 1.0) if span > 1e-6 else 0.0]

func _xf(o: int) -> Transform3D:
	var b := _buf
	return Transform3D(Basis(Vector3(b[o], b[o + 1], b[o + 2]), Vector3(b[o + 3], b[o + 4], b[o + 5]), Vector3(b[o + 6], b[o + 7], b[o + 8])), Vector3(b[o + 9], b[o + 10], b[o + 11]))

func _xf_at(a: int, c: int, k: float, off: int) -> Transform3D:
	var xa := _xf(a * _stride + off)
	if k <= 0.0 or a == c:
		return xa
	return xa.interpolate_with(_xf(c * _stride + off), k)

## Pose tout l'état noté au temps t.
func _apply(t: float) -> void:
	var f := _find(t)
	var a: int = f[0]
	var c: int = f[1]
	var k: float = f[2]
	var near := a if k < 0.5 else c
	var nn := _nodes.size()
	for j in nn:
		var n := _nodes[j]
		n.transform = _xf_at(a, c, k, j * 12)
		n.visible = _vis[near * nn + j] == 1
	var b := _buf
	if _sk:
		var oa := a * _stride + _o_bones
		var oc := c * _stride + _o_bones
		for j in _nb:
			var pa := Vector3(b[oa], b[oa + 1], b[oa + 2])
			var qa := Quaternion(b[oa + 3], b[oa + 4], b[oa + 5], b[oa + 6])
			if k > 0.0 and a != c:
				pa = pa.lerp(Vector3(b[oc], b[oc + 1], b[oc + 2]), k)
				qa = qa.slerp(Quaternion(b[oc + 3], b[oc + 4], b[oc + 5], b[oc + 6]), k)
			_sk.set_bone_pose_position(j, pa)
			_sk.set_bone_pose_rotation(j, qa)
			oa += 7
			oc += 7
		if _head_bone >= 0:
			# tête cachée seulement pour la vue embarquée du jeu
			var hs := b[near * _stride + _o_misc + 2] if _cam == 0 else 1.0
			_sk.set_bone_pose_scale(_head_bone, Vector3.ONE * hs)
	if _rig:
		var oa := a * _stride + _o_rig
		var oc := c * _stride + _o_rig
		for j in RIG_KEYS.size():
			var v := b[oa + j]
			if k > 0.0 and a != c:
				v = lerp_angle(v, b[oc + j], k) if j == 0 else lerpf(v, b[oc + j], k)
			_rig.set(RIG_KEYS[j], v)
		_rig.set("_hooked", b[near * _stride + _o_rig + RIG_KEYS.size()] > 0.5)
		if _rig.has_method("_rebuild"):
			_rig.call("_rebuild")
	if _spray:
		var om := near * _stride + _o_misc
		_spray.emitting = b[om] > 0.5 and Settings.get_q("spray")
		_spray.amount_ratio = b[om + 1]
	var oc2 = main.get("ocean")
	var va: Array = _ocean[a]
	var vc: Array = _ocean[c]
	if oc2 and oc2.mat and va.size() == OCEAN_KEYS.size():
		for j in OCEAN_KEYS.size():
			var v = va[j]
			if v == null:
				continue
			if k > 0.0 and vc.size() == va.size() and vc[j] != null and typeof(v) in [TYPE_FLOAT, TYPE_VECTOR2, TYPE_VECTOR3, TYPE_VECTOR4] and typeof(vc[j]) == typeof(v):
				v = lerp(v, vc[j], k)
			elif k >= 0.5 and vc.size() == va.size() and vc[j] != null:
				v = vc[j]
			oc2.mat.set_shader_parameter(OCEAN_KEYS[j], v)
	# la mer, le vent et le terrain suivent l'horloge du replay
	main.set("time_s", t)
	var w = main.get("wind")
	if w:
		w.t = t
	if oc2:
		var sky = main.get("sky")
		var sun: Vector3 = sky.sun_dir() if sky else Vector3.DOWN
		oc2.tick(camera.global_position, t, -sun)
	var ter = main.get("terrain")
	if ter and ter.material:
		ter.material.set_shader_parameter("time_s", t)

func _cam_at(t: float) -> Array:
	var f := _find(t)
	var a: int = f[0]
	var c: int = f[1]
	var k: float = f[2]
	var x := _xf_at(a, c, k, _o_cam)
	var fov := lerpf(_buf[a * _stride + _o_cam + 12], _buf[c * _stride + _o_cam + 12], k)
	return [x, fov]

func _speed_at(t: float) -> float:
	var f := _find(t)
	return lerpf(_buf[int(f[0]) * _stride + _o_misc + 3], _buf[int(f[1]) * _stride + _o_misc + 3], float(f[2]))

# --- Entrée / sortie ----------------------------------------------------------------

func open() -> bool:
	if active or not has_data():
		return false
	active = true
	_photo = false
	var post_mat: ShaderMaterial = main.get("post_mat")
	_saved = {
		"time_s": main.get("time_s"),
		"xform": camera.global_transform,
		"fov": camera.fov,
		"h_offset": camera.h_offset,
		"mouse": Input.mouse_mode,
		"hud": main.hud.visible if main.get("hud") else false,
		"vignette_on": post_mat.get_shader_parameter("vignette_on") if post_mat else 1.0,
	}
	camera.h_offset = 0.0
	# particules du planchiste (gouttes, gerbes) coupées : elles repartiraient de la pose figée
	_off_particles.clear()
	var p: Node = main.get("player")
	for n in p.find_children("*", "GPUParticles3D", true, false):
		if n != _spray and (n as GPUParticles3D).emitting:
			(n as GPUParticles3D).emitting = false
			_off_particles.append(n)
	_pt = maxf(t_first(), t_last() - 8.0)
	_playing = true
	_speed_i = 0
	_cam = 1
	_ui_on = true
	_init_cams(true)
	visible = true
	set_process_unhandled_input(true)
	_apply(_pt)
	queue_redraw()
	return true

func close() -> void:
	if not active:
		return
	active = false
	visible = false
	set_process_unhandled_input(false)
	# retour à l'état vivant : dernière prise, horloge et caméra d'avant
	_apply(t_last())
	main.set("time_s", _saved["time_s"])
	var w = main.get("wind")
	if w:
		w.t = _saved["time_s"]
	if _sk and _head_bone >= 0:
		_sk.set_bone_pose_scale(_head_bone, Vector3.ONE * _buf[_phys(_count - 1) * _stride + _o_misc + 2])
	for n in _off_particles:
		if is_instance_valid(n):
			n.emitting = true
	_off_particles.clear()
	camera.global_transform = _saved["xform"]
	camera.fov = _saved["fov"]
	camera.h_offset = _saved["h_offset"]
	Input.mouse_mode = _saved["mouse"]
	closed.emit()

## Le mode photo s'ouvre sur l'image courante, replay figé ; on reprend à sa fermeture.
func photo_closed() -> void:
	_photo = false
	_playing = false
	visible = true

func _toast_msg(s: String) -> void:
	_toast = s
	_toast_t = 2.0

# --- Boucle ----------------------------------------------------------------------

func _process(delta: float) -> void:
	if not active:
		if _can_record():
			_record()
		return
	if _photo:
		return
	var dt := minf(delta, 0.1)
	_tick_keys(dt)
	if _playing:
		_pt += dt * SPEEDS[_speed_i]
		if _pt >= t_last():
			# en boucle, avec un petit arrêt sur la dernière image
			_pt = t_first() if _pt > t_last() + 0.6 else _pt
	var t := clampf(_pt, t_first(), t_last())
	_apply(t)
	_update_camera(t, dt)
	var post_mat: ShaderMaterial = main.get("post_mat")
	if post_mat:
		post_mat.set_shader_parameter("freeze", 0.0)
		post_mat.set_shader_parameter("death", 0.0)
		post_mat.set_shader_parameter("flash", 0.0)
		post_mat.set_shader_parameter("gopro", 0.0)
		post_mat.set_shader_parameter("speed01", 0.0)
	if _toast_t > 0.0:
		_toast_t -= dt
	queue_redraw()

## Gauche/droite maintenus : défilement rapide ; un appui en pause = une prise.
func _tick_keys(dt: float) -> void:
	var d := 0.0
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_LEFT):
		d -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT):
		d += 1.0
	if d == 0.0:
		_scrub_hold = 0.0
		return
	_scrub_hold += dt
	if _scrub_hold > 0.25:
		_pt = clampf(_pt + d * dt * lerpf(1.5, 5.0, clampf((_scrub_hold - 0.25) / 1.5, 0.0, 1.0)), t_first(), t_last())

func _step_frame(d: int) -> void:
	_playing = false
	_pt = clampf(_pt + d / HZ, t_first(), t_last())

# --- Caméras -----------------------------------------------------------------------

func _subject(_t: float) -> Vector3:
	var p: Node3D = main.get("player")
	var rider = p.get("rider") if p else null
	if rider and rider.has_method("head_global"):
		return (p.global_position + rider.head_global()) * 0.5
	return p.global_position + Vector3(0, 1.0, 0)

func _init_cams(reset_free: bool) -> void:
	var x: Transform3D = _cam_at(_pt)[0]
	_c_look = _subject(_pt)
	_c_zoom = 1.0
	# poursuite : on part de la caméra du jeu
	_c_pos = x.origin
	_c_ang = 0.0
	_c_snap = true
	if reset_free:
		var f := -x.basis.z
		_f_yaw = atan2(-f.x, -f.z)
		_f_pitch = asin(clampf(f.y, -1.0, 1.0))

func _place_tripod(t: float) -> void:
	# trépied posé en avant de la trajectoire, de côté, un peu au-dessus de l'eau
	var p: Node3D = main.get("player")
	var fwd := -p.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var s := _subject(t)
	_c_pos = s + fwd * 22.0 + side * 9.0
	_c_pos.y = _water(_c_pos) + 1.6
	_c_look = s

func _water(p: Vector3) -> float:
	var w = main.get("waves")
	if w == null:
		return 0.0
	return w.sample(p.x, p.z, main.get("time_s")).x

func _update_camera(t: float, dt: float) -> void:
	var s := _subject(t)
	var a := 1.0 - exp(-4.0 * dt)
	match _cam:
		0:
			var r := _cam_at(t)
			camera.global_transform = r[0]
			camera.fov = r[1]
			return
		1:
			# poursuite cinéma : derrière et de côté, lente rotation autour du planchiste
			var p: Node3D = main.get("player")
			var back := p.global_transform.basis.z
			back.y = 0.0
			back = back.normalized() if back.length() > 0.01 else Vector3.BACK
			if _playing:
				_c_ang += dt * SPEEDS[_speed_i] * 0.12
			var dir := back.rotated(Vector3.UP, 0.75 + 0.55 * sin(_c_ang))
			var want := s + dir * 9.0 * _c_zoom + Vector3(0, 1.8 + 0.6 * _c_zoom, 0)
			_c_pos = want if _c_snap else _c_pos.lerp(want, 1.0 - exp(-2.2 * dt))
			if _c_snap:
				_c_look = s
				_c_snap = false
			_c_pos.y = maxf(_c_pos.y, _water(_c_pos) + 0.5)
			_c_look = _c_look.lerp(s, a)
			_look(_c_pos, _c_look)
			camera.fov = 50.0
		2:
			# trépied : posé, il ne fait que suivre et zoomer pour garder le planchiste cadré
			_c_look = _c_look.lerp(s, a)
			var d := _c_pos.distance_to(_c_look)
			if d > 70.0:
				_place_tripod(t)
				d = _c_pos.distance_to(_c_look)
			_look(_c_pos, _c_look)
			camera.fov = clampf(rad_to_deg(2.0 * atan(3.2 / maxf(d, 0.5))) / _c_zoom, 6.0, 70.0)
		3:
			_free_move(dt)
	camera.fov = clampf(camera.fov, 6.0, 90.0)

func _look(from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 0.01:
		return
	camera.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)

func _free_move(dt: float) -> void:
	var dz := 0.0
	var dx := 0.0
	var dy := 0.0
	if Input.is_physical_key_pressed(KEY_W): dz += 1.0
	if Input.is_physical_key_pressed(KEY_S): dz -= 1.0
	if Input.is_physical_key_pressed(KEY_D): dx += 1.0
	if Input.is_physical_key_pressed(KEY_A): dx -= 1.0
	if Input.is_physical_key_pressed(KEY_E): dy += 1.0
	if Input.is_physical_key_pressed(KEY_Q) or Input.is_physical_key_pressed(KEY_CTRL): dy -= 1.0
	dx += _dead(Input.get_joy_axis(0, JOY_AXIS_LEFT_X))
	dz -= _dead(Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	dy += _dead(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)) - _dead(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
	_f_yaw -= _dead(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)) * 2.0 * dt
	_f_pitch = clampf(_f_pitch - _dead(Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)) * 2.0 * dt, -1.5, 1.5)
	var sp := FREE_SPEED * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	var fwd := Vector3(-sin(_f_yaw), 0.0, -cos(_f_yaw))
	var right := Vector3(cos(_f_yaw), 0.0, -sin(_f_yaw))
	var mv := fwd * dz + right * dx
	if mv.length() > 1.0:
		mv = mv.normalized()
	var pos := camera.global_position + (mv + Vector3(0, dy, 0)) * sp * dt
	var p: Node3D = main.get("player")
	if p and pos.distance_to(p.global_position) > 250.0:
		pos = p.global_position + (pos - p.global_position).normalized() * 250.0
	pos.y = clampf(pos.y, _water(pos) + 0.2, 150.0)
	camera.global_transform = Transform3D(Basis.from_euler(Vector3(_f_pitch, _f_yaw, 0.0), EULER_ORDER_YXZ), pos)
	camera.fov = 55.0 / _c_zoom

func _dead(v: float) -> float:
	return 0.0 if absf(v) < 0.15 else (v - signf(v) * 0.15) / 0.85

func _set_cam(i: int) -> void:
	var cur := camera.global_transform
	_cam = posmod(i, CAMS.size())
	_c_zoom = 1.0
	match _cam:
		1:
			_c_snap = true
		2:
			_place_tripod(_pt)
		3:
			var f := -cur.basis.z
			_f_yaw = atan2(-f.x, -f.z)
			_f_pitch = asin(clampf(f.y, -1.0, 1.0))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _cam == 3 else _saved.get("mouse", Input.MOUSE_MODE_VISIBLE)
	_toast_msg("Caméra : " + CAMS[_cam])

# --- Entrées ---------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not active or _photo:
		return
	get_viewport().set_input_as_handled()
	if e is InputEventMouseMotion:
		if _cam == 3 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var k := 0.0022 * (float(UITheme.sget("mouse_sens", 0.2)) / 0.2) / _c_zoom
			_f_yaw -= e.relative.x * k
			_f_pitch = clampf(_f_pitch - e.relative.y * k, -1.5, 1.5)
		return
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_c_zoom = clampf(_c_zoom * 1.08, 0.5, 6.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_c_zoom = clampf(_c_zoom / 1.08, 0.5, 6.0)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE, KEY_B:
				close()
			KEY_SPACE:
				_toggle_play()
			KEY_LEFT:
				if not _playing:
					_step_frame(-1)
			KEY_RIGHT:
				if not _playing:
					_step_frame(1)
			KEY_UP:
				_speed(-1)
			KEY_DOWN:
				_speed(1)
			KEY_C:
				_set_cam(_cam + 1)
			KEY_P:
				_open_photo()
			KEY_H:
				_ui_on = not _ui_on
			KEY_HOME:
				_pt = t_first()
		return
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B, JOY_BUTTON_START:
				close()
			JOY_BUTTON_A:
				_toggle_play()
			JOY_BUTTON_DPAD_LEFT:
				if not _playing:
					_step_frame(-1)
			JOY_BUTTON_DPAD_RIGHT:
				if not _playing:
					_step_frame(1)
			JOY_BUTTON_DPAD_UP:
				_speed(-1)
			JOY_BUTTON_DPAD_DOWN:
				_speed(1)
			JOY_BUTTON_Y:
				_set_cam(_cam + 1)
			JOY_BUTTON_X:
				_open_photo()
			JOY_BUTTON_BACK:
				_ui_on = not _ui_on
			JOY_BUTTON_LEFT_SHOULDER:
				_c_zoom = clampf(_c_zoom / 1.15, 0.5, 6.0)
			JOY_BUTTON_RIGHT_SHOULDER:
				_c_zoom = clampf(_c_zoom * 1.15, 0.5, 6.0)

func _toggle_play() -> void:
	if not _playing and _pt >= t_last() - 0.01:
		_pt = t_first()
	_playing = not _playing

func _speed(d: int) -> void:
	_speed_i = clampi(_speed_i + d, 0, SPEEDS.size() - 1)
	_toast_msg("Vitesse : " + _speed_label())

func _speed_label() -> String:
	var s: float = SPEEDS[_speed_i]
	return "x1" if s >= 1.0 else ("x" + str(s).replace(".", ","))

func _open_photo() -> void:
	_photo = true
	_playing = false
	visible = false
	photo_requested.emit()

# --- Interface : bandeau bas, parallélogrammes, Barlow gras italique blanc ---------------

func _draw() -> void:
	if not _ui_on or not has_data():
		return
	var vs := get_viewport_rect().size
	var s := UITheme.ui_scale(self)
	var fh := UITheme.font_game()
	var W := Color(1, 1, 1)
	# dégradé léger en bas pour la lisibilité (pas de panneau plein)
	var gh := 170.0 * s
	var cols := PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.45)])
	draw_polygon(PackedVector2Array([Vector2(0, vs.y - gh), Vector2(vs.x, vs.y - gh), Vector2(vs.x, vs.y), Vector2(0, vs.y)]), cols)
	var m := 48.0 * s
	# titre
	draw_string(fh, Vector2(m, m + 30.0 * s), "REPLAY", HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(40 * s), W)
	var tag := "%s   %s" % [CAMS[_cam], _speed_label()]
	if not _playing:
		tag += "   PAUSE"
	draw_string(fh, Vector2(m + 2.0 * s, m + 58.0 * s), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(20 * s), Color(W, 0.8))
	# frise du temps : parallélogramme vide, remplissage jusqu'à la tête de lecture
	var y1 := vs.y - 74.0 * s
	var h := 14.0 * s
	var sk := 5.0 * s
	var x0 := m
	var x1 := vs.x - m
	var k := clampf((_pt - t_first()) / maxf(t_last() - t_first(), 0.001), 0.0, 1.0)
	var xk := lerpf(x0, x1, k)
	if xk - x0 > 1.0:
		draw_colored_polygon(_para(x0, xk, y1, h, sk), Color(W, 0.85))
	draw_polyline(_para(x0, x1, y1, h, sk, true), Color(W, 0.6), maxf(1.0, 1.5 * s), true)
	# temps : écoulé / total, à droite au-dessus de la frise
	var cur := "%s / %s" % [_fmt(clampf(_pt, t_first(), t_last()) - t_first()), _fmt(t_last() - t_first())]
	draw_string(fh, Vector2(x1 - 300.0 * s, y1 - 12.0 * s), cur, HORIZONTAL_ALIGNMENT_RIGHT, 300.0 * s, roundi(22 * s), W)
	# vitesse du planchiste à l'instant affiché
	var kts := _speed_at(clampf(_pt, t_first(), t_last())) / 0.514444
	draw_string(fh, Vector2(x0, y1 - 12.0 * s), "%d NDS" % roundi(kts), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(22 * s), W)
	# commandes, touches dans de petits parallélogrammes
	var hints := [["ESPACE", "lecture"], ["← →", "reculer / avancer"], ["↑ ↓", "vitesse"], [_key(KEY_C), "caméra"], [_key(KEY_P), "photo"], [_key(KEY_H), "masquer"], [_key(KEY_B), "quitter"]]
	if _cam == 3:
		hints.insert(5, ["%s%s%s%s" % [_key(KEY_W), _key(KEY_A), _key(KEY_S), _key(KEY_D)], "déplacer"])
	var fs := roundi(15 * s)
	var x := x0
	var yb := vs.y - 30.0 * s
	for hnt in hints:
		var key: String = hnt[0]
		var kw := fh.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16.0 * s
		draw_polyline(_para(x, x + kw, yb - 16.0 * s, 21.0 * s, 4.0 * s, true), Color(W, 0.55), maxf(1.0, s), true)
		draw_string(fh, Vector2(x + 8.0 * s, yb), key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(W, 0.95))
		x += kw + 8.0 * s
		var lw := fh.get_string_size(str(hnt[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(fh, Vector2(x, yb), str(hnt[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(W, 0.7))
		x += lw + 22.0 * s
	if _toast_t > 0.0 and _toast != "":
		var a := clampf(_toast_t / 0.4, 0.0, 1.0)
		draw_string(fh, Vector2(0, m + 30.0 * s), _toast.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, vs.x, roundi(24 * s), Color(W, a))

func _para(xa: float, xb: float, y: float, h: float, sk: float, closed_loop := false) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(xa + sk, y), Vector2(xb + sk, y), Vector2(xb - sk, y + h), Vector2(xa - sk, y + h)])
	if closed_loop:
		pts.append(pts[0])
	return pts

func _fmt(t: float) -> String:
	return "%d,%d s" % [int(t), int(fmod(t, 1.0) * 10.0)]

func _key(k: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(k)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(k))
