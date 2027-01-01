extends "res://tools/foil_pose_bench.gd"
## Banc « rien ne traverse » de la wing, sans la carte : à chaque image, profondeur de pénétration du corps
## (tête, buste, bassin, bras, jambes) dans la wing (toile, boudin, latte), sur toutes les figures, tous les sauts,
## la navigation, le jibe et le virement simples, sur les deux bords.
##   godot --headless --path . --fixed-fps 60 res://tools/wing_clip_bench.tscn
##   xvfb-run godot --path . --fixed-fps 60 res://tools/wing_clip_bench.tscn -- img=/dossier seul=flaka,nav
## Options : seul= (liste), bord=1|-1, taille=5, vent=22, detail (une ligne toutes les 0,1 s)
## Colonnes : corps (cm, 0 = ne touche pas), images touchées, mains (écart paume / poignée quand elle tient),
##   pieds (écart cheville / sa place sur la planche), wing sous l'eau (cm), vitesse du bassin (m/s, repère planche).

const PARTS := [["tete", "Head", "", 0.115], ["cou", "neck", "Head", 0.06], ["buste", "Spine02", "neck", 0.13],
	["bassin", "Hips", "Spine02", 0.14],
	["bras G", "LeftArm", "LeftForeArm", 0.05], ["bras D", "RightArm", "RightForeArm", 0.05],
	["avbras G", "LeftForeArm", "LeftHand", 0.04], ["avbras D", "RightForeArm", "RightHand", 0.04],
	["cuisse G", "LeftUpLeg", "LeftLeg", 0.08], ["cuisse D", "RightUpLeg", "RightLeg", 0.08],
	["jambe G", "LeftLeg", "LeftFoot", 0.055], ["jambe D", "RightLeg", "RightFoot", 0.055]]
const JUMPS := ["petit", "grab", "backflip", "frontflip", "spin", "backloop", "frontloop"]
var _only: PackedStringArray = []
var _pts := PackedVector3Array()
var _rad := PackedFloat32Array()
var _kind := PackedByteArray()     # 0 toile, 1 boudin, 2 latte
var _acc := {}
var _det := false
var _bad := 0
var _tot := 0
var _prev := Vector3.INF

func _ready() -> void:
	_wing = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seul="):
			_only = a.substr(5).split(",")
		elif a == "detail":
			_det = true
	super()

func _want(n: String) -> bool:
	return _only.is_empty() or n in _only

func _sample() -> void:
	var wr: Object = w.wing_ctl.wr
	var k: float = wr.k
	_pts.clear()
	_rad.clear()
	_kind.clear()
	for i in 85:
		var t := -1.0 + 2.0 * i / 84.0
		for j in 41:
			_pts.append((wr.canopy_unit(t, j / 40.0) as Vector3) * k)
			_rad.append(0.0)
			_kind.append(0)
		_pts.append((wr._le_unit(t) as Vector3) * k)
		_rad.append(float(wr.le_d(t)) * 0.5 * float(wr.kd))
		_kind.append(1)
	for j in 40:
		var u := j / 39.0
		_pts.append((wr.strut_c(u) as Vector3) * k)
		_rad.append(float(wr.strut_d(u)) * 0.5 * float(wr.kd))
		_kind.append(2)

func _joint(sk: Skeleton3D, n: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin

func _reset_acc() -> void:
	_acc = {"worst": 0.0, "part": "", "at": 0.0, "n": 0, "tot": 0, "hand": 0.0, "hat": 0.0, "foot": 0.0, "fat": 0.0, "wet": 0.0, "gap": 16.0, "v": 0.0, "vat": 0.0, "h": [0.0, 0.0], "ht": [0.0, 0.0], "parts": {}}
	_prev = Vector3.INF

func _measure(t: float) -> void:
	var r := w.rider as MeshyRider
	var sk: Skeleton3D = r._sk
	sk.force_update_all_bone_transforms()
	var wx: Transform3D = (w.wing_ctl.wing as Node3D).global_transform
	var inv := wx.affine_inverse()
	var hit := 0.0
	for pt: Array in PARTS:
		var a := inv * _joint(sk, pt[1])
		var b: Vector3
		if pt[2] == "":
			b = inv * (sk.global_transform * (sk.get_bone_global_pose(sk.find_bone("Head")) * Vector3(0.0, 0.1, 0.02)))
			a = b
		else:
			b = inv * _joint(sk, pt[2])
		if (pt[0] as String).begins_with("avbras"):
			b = a.lerp(b, 0.72)          # le poignet touche la poignée : normal
		var rb: float = pt[3]
		var d := b - a
		var dd := maxf(d.length_squared(), 1e-9)
		var box := AABB(a, Vector3.ZERO).expand(b).grow(rb + 0.16)
		var deep := 0.0
		var trunk: bool = pt[0] in ["tete", "cou", "buste", "bassin"]
		for i in _pts.size():
			var q := _pts[i]
			if not box.has_point(q):
				continue
			var e := rb + _rad[i] - q.distance_to(a + d * clampf((q - a).dot(d) / dd, 0.0, 1.0))
			if trunk:
				_acc.gap = minf(_acc.gap, -e * 100.0)
			if e > deep:
				deep = e
		if deep > 0.0:
			_acc.parts[pt[0]] = maxf(_acc.parts.get(pt[0], 0.0), deep * 100.0)
		if deep > hit:
			hit = deep
			if deep * 100.0 > _acc.worst:
				_acc.worst = deep * 100.0
				_acc.part = pt[0]
				_acc.at = t
	_acc.tot += 1
	if hit > 0.005:
		_acc.n += 1
	# mains : écart entre le creux de la main et la poignée visée, quand la pose la veut dessus
	var wc: Object = w.wing_ctl
	for i in 2:
		if wc.has_method("holds") and not wc.holds(i):
			continue
		var sd: String = ("Left" if (w.side > 0.0) == (i == 0) else "Right")
		var g := INF
		for sd2: String in ["Left", "Right"]:
			g = minf(g, _joint(sk, sd2 + "HandMiddle1").distance_to(wx * (wc.wr.call("handle_point", i) as Vector3)))
		if g * 100.0 > _acc.h[i]:
			_acc.h[i] = g * 100.0
			_acc.ht[i] = t
		if g * 100.0 > _acc.hand:
			_acc.hand = g * 100.0
			_acc.hat = t
	# pieds : cheville par rapport au pont
	var hi := w.hull.global_transform.affine_inverse()
	for sd: String in ["Left", "Right"]:
		var f := hi * _joint(sk, sd + "Foot")
		var fh := (f.y - Gear.deck_y(f.x, f.z)) * 100.0 - 10.0
		if fh > _acc.foot:
			_acc.foot = fh
			_acc.fat = t
	var low := INF
	for i in range(0, _pts.size(), 7):
		low = minf(low, (wx * _pts[i]).y - w.water_h)
	_acc.wet = maxf(_acc.wet, -low * 100.0)
	var hp := hi * _joint(sk, "Hips")
	if _prev != Vector3.INF:
		var v1 := hp.distance_to(_prev) * 60.0
		if v1 > _acc.v:
			_acc.v = v1
			_acc.vat = t
	_prev = hp
	if _det and _acc.tot % 6 == 1:
		var gs: Array[float] = [0.0, 0.0]
		for i in 2:
			gs[i] = minf(_joint(sk, "LeftHandMiddle1").distance_to(wx * (wc.wr.call("handle_point", i) as Vector3)), _joint(sk, "RightHandMiddle1").distance_to(wx * (wc.wr.call("handle_point", i) as Vector3))) * 100.0
		var ea: float = (r._m_uarm + r._m_farm)
		print("      %.2f  touche %.1f  av %.0f ar %.0f  brasG %.2f brasD %.2f  bf %.2f st %.2f hd %.2f cote %d  bassin %s  %s  (bras %.2f)" % [t, hit * 100.0, gs[0], gs[1], _joint(sk, "LeftArm").distance_to(_joint(sk, "LeftHand")) / ea, _joint(sk, "RightArm").distance_to(_joint(sk, "RightHand")) / ea, wc._bf, wc._bf_st, wc._bf_hd, int(w.side), hi * _joint(sk, "Hips"), w.state_name(), ea])

func _report2(n: String) -> void:
	_tot += 1
	var ok: bool = _acc.worst < 0.5
	if not ok:
		_bad += 1
	var ps := ""
	for k: String in _acc.parts:
		if _acc.parts[k] > 0.5:
			ps += " %s %.0f" % [k, _acc.parts[k]]
	print("CLIP %-12s bord %+d %s pire %4.1f cm (%s a %.2f) %3d/%3d images | mains %4.1f (%.2f) | pieds %4.1f (%.2f) | marge %.0f | eau %3.0f | bassin %.1f m/s (%.2f) | av %.0f (%.2f) ar %.0f (%.2f) |%s" % [n, int(_sd), "OK " if ok else "NON", _acc.worst, _acc.part, _acc.at, _acc.n, _acc.tot, _acc.hand, _acc.hat, _acc.foot, _acc.fat, _acc.gap, _acc.wet, _acc.v, _acc.vat, _acc.h[0], _acc.ht[0], _acc.h[1], _acc.ht[1], ps])

var _sd := 1.0
func _start(side: float) -> void:
	_sd = side
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(_twa * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	var wc: Object = w.wing_ctl
	wc.toe = false
	wc.sw = false
	wc.fig = ""
	for i in 60 * 40:
		_pump(i, _twa * side)
		_frame()
		if wc.get("fly") and w.vh.length() > 10.0:
			break

func _pump(i: int, twa: float) -> void:
	_hold(twa)
	if not w.wing_ctl.get("fly") and i % 33 == 0:
		fi.tap["pomper"] = true

func _clear() -> void:
	for k in ["gauche", "droite", "border", "deborder", "harnais", "manoeuvre", "saut", "abattre", "lofer"]:
		fi.s[k] = 0.0

func _shoot(n: String) -> void:
	if _img != "":
		await _views3("%s%s" % [_name, n])

func _tack(side: float) -> void:
	_sample()
	var sn := "tri" if side > 0.0 else "bab"
	var wc: Object = w.wing_ctl
	if _want("nav"):
		for a: float in [60.0, 95.0, 130.0]:
			_start(side)
			for i in 240:
				_pump(i, a * side)
				_frame()
			_reset_acc()
			for i in 240:
				_pump(i, a * side)
				_frame()
				if i % 3 == 0:
					_measure(i / 60.0)
			_report2("nav%d" % int(a))
			await _shoot("nav%d_%s" % [int(a), sn])
	for f: String in FIG_KEYS:
		if not _want(f):
			continue
		_start(side)
		var it: Array = FIG_KEYS[f]
		var twa: float = float(it[1]) if float(it[1]) > 0.0 else _twa
		for i in 60 * 5:
			_pump(i, twa * side)
			_frame()
			if i > 30 and absf(absf(rad_to_deg(w.twa)) - twa) < 6.0 and w.vh.length() * 1.944 > float(wc.FIGS[f].kts) + 0.5 and i > (150 if twa > 80.0 else 30):
				break
		if f == "feet":
			wc.toe = true
			for i in 60:
				_pump(i, twa * side)
				_frame()
		_clear()
		for k in it[0]:
			fi.s[k] = 1.0
		wc.call("_fig_pressed")
		if str(wc.fig) != f:
			print("CLIP %s bord %+d : NON LANCEE (%s)" % [f, int(side), wc.fig])
		_clear()
		_reset_acc()
		var shots := [0.15, 0.3, 0.5, 0.7, 0.85]
		var si := 0
		var tail := 0
		for i in 60 * 7:
			_frame()
			var ft: float = wc.fig_t if str(wc.fig) != "" else 1.0 + tail / 60.0
			_measure(ft)
			if si < shots.size() and ft >= shots[si]:
				await _shoot("%s_%s_%d" % [f, sn, si])
				si += 1
			if str(wc.fig) == "":
				tail += 1
				_hold(_twa * w.side)
				if tail > 60:
					break
		_report2(f)
	for j: String in JUMPS:
		if not _want(j):
			continue
		_start(side)
		await _do_jump(j, side, sn)
	if _want("jibe"):
		await _do_turn("jibe", side, sn)
	if _want("tack"):
		await _do_turn("tack", side, sn)
	if _want("jibe_m"):
		await _do_turn("jibe_m", side, sn)
	if _want("tack_m"):
		await _do_turn("tack_m", side, sn)
	if side < 0.0 or _bords.size() == 1:
		print("TOTAL : %d cas sur %d touchent" % [_bad, _tot])

func _do_jump(j: String, side: float, sn: String) -> void:
	var wc: Object = w.wing_ctl
	for i in 240:
		_pump(i, _twa * side)
		_frame()
	_clear()
	for i in 120:
		_hold(_twa * side)
		fi.s["saut"] = 1.0
		_frame()
		if float(wc.charge) >= 0.9:
			break
	_clear()
	_reset_acc()
	var shots := [0.25, 0.7, 1.2, 1.8, 2.4]
	var si := 0
	var land := 0
	var t := 0.0
	for i in 60 * 8:
		var air := w.state == Windsurfer.S.AIR
		_clear()
		if air:
			var p := absf(wc.air_p)
			var r := absf(wc.air_r)
			var sp := absf(wc.air_s)
			match j:
				"grab": fi.s["manoeuvre"] = 1.0 if t < 0.9 else 0.0
				"backflip": fi.s["border"] = 1.0 if p < TAU - 0.45 else 0.0
				"frontflip": fi.s["deborder"] = 1.0 if p < TAU - 0.45 else 0.0
				"spin": fi.s["gauche"] = 1.0 if sp < TAU - 0.5 else 0.0
				"backloop", "frontloop":
					if r < TAU - 0.45:
						fi.s["harnais"] = 1.0
						fi.s["border" if j == "backloop" else "deborder"] = 1.0
		else:
			_hold(_twa * w.side)
		_frame()
		t += 1.0 / 60.0
		_measure(t)
		if si < shots.size() and t >= shots[si]:
			await _shoot("%s_%s_%d" % [j, sn, si])
			si += 1
		if t > 0.3 and w.state != Windsurfer.S.AIR:
			land += 1
			if land == 10:
				await _shoot("%s_%s_r" % [j, sn])
			if land > 70:
				break
	_report2(j + ("" if w.state == Windsurfer.S.SAILING else "!CHUTE"))

## Jibe et virement simples, en tenant la barre.
func _do_turn(k: String, side: float, sn: String) -> void:
	_start(side)
	var man := k.ends_with("_m")       # avec la touche Manœuvre
	var twa := _twa if not man else (130.0 if k == "jibe_m" else 50.0)
	for i in 180:
		_pump(i, twa * side)
		_frame()
	_clear()
	_reset_acc()
	var s0 := w.side
	var key := "gauche" if k.begins_with("jibe") == (side > 0.0) else "droite"
	var after := 0
	for i in 60 * 9:
		_clear()
		if man:
			if k == "tack_m" and w.side == s0 and w.state == Windsurfer.S.SAILING:
				_hold(twa * w.side)
			elif w.side == s0 and w.state != Windsurfer.S.TACK:
				fi.s[key] = 1.0
			if k == "tack_m" and i <= 1:
				_clear()
				w.steer = 0.0
			if i == (1 if k == "tack_m" else 6) or (w.state == Windsurfer.S.JIBE and not w.jibe_flipped and w.jibe_phi > -0.15):
				w._maneuver_pressed()
			if w.side != s0 and w.state == Windsurfer.S.SAILING:
				_hold(twa * w.side)
				after += 1
		elif w.side == s0:
			fi.s[key] = 1.0
		else:
			_hold(_twa * w.side)
			after += 1
		_frame()
		_measure(i / 60.0)
		if i % 40 == 20 and i < 260:
			await _shoot("%s_%s_%d" % [k, sn, i / 40])
		if after > 120:
			break
	_report2(k + ("" if w.side != s0 else "!RATE"))
