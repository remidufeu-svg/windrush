extends "res://tools/tack_bench.gd"
## Banc de la pose de saut, sans la carte :
##   godot --headless --path . res://tools/jump_pose_bench.tscn --               mesures
##   xvfb-run godot --path . res://tools/jump_pose_bench.tscn -- img=/dossier    + images (travers, arrière)
## Options : celles de tack_bench (foil, libre, vent=, bord=, pas= en secondes), appel=0.9 (jauge d'appel),
##   touche=border|gauche|manoeuvre|harnais : tenue pendant le vol (looping, hélico, table top, pied sorti),
##   mains : avec img=, gros plan de chaque main en plus,
##   grab : main au footstrap à chaque saut s'il est assez haut et long (sinon jamais ici),
##   f4 : vérifie que chaque curseur des keyframes du saut change la pose, jeu en pause.
## Mesures : bras = extension (1 = tendu), leve = angle bras / verticale (0 = droit vers le haut),
##   mat = angle de profil entre le mât et l'arrière de la planche, nez = nez au-dessus de l'horizon,
##   genou = angle (180 = jambe tendue), fesses = bassin au-dessus des chevilles (cm) et recul derrière
##   elles (cm, au vent), buste = angle / verticale, main = écart paume / tube, pied = écart au strap.

var _hold_s := 0.9
var _f4 := false
var _key := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("appel="):
			_hold_s = float(a.substr(6))
		elif a.begins_with("touche="):
			_key = a.substr(7)
		elif a == "f4":
			_f4 = true
	super()

func _free_on() -> void:
	if _free:
		(w.rider as MeshyRider)._style = {"free_body": 1.0}

func _tack(side: float) -> void:
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(95.0 * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	for i in 60 * 8:
		_hold(95.0 * side)
		_free_on()
		_frame()
	# vraie allure de saut : planing et vitesse imposés, comme dans jump_bench
	for i in 120:
		_cruise(side)
	fi.s["saut"] = 1.0
	while w.jump_charge < _hold_s:
		w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * 11.0
		w.vf = 11.0
		_free_on()
		_frame()
	print("BORD %+d  %s, %.1f nds" % [int(side), w.state_name(), w.vh.length() * 1.944])
	_line("appel", 0.0)
	# toutes les touches relâchées : « border », restée enfoncée, lançait un looping (pas de main au footstrap)
	fi.s.clear()
	Tuning.set_sail("air_grab_p", 1.0 if "grab" in OS.get_cmdline_user_args() else 0.0)
	var next := 0.0
	var prev := Vector3.INF
	var vmax := 0.0
	var hand := 0.0
	var foot := 0.0
	var land := -1.0
	var held := 0
	var sgap := 0.0
	var hmax := 0.0
	var done_f4 := false
	for i in 60 * 7:
		_free_on()
		if _key != "":
			fi.s[_key] = 1.0 if w.state_name() == "air" else 0.0
		_frame()
		var t := float(i) / 60.0
		if w._air_hand >= 1.0:
			held += 1
			sgap = maxf(sgap, (w.rider as MeshyRider).strap_error * 100.0)
		var air := w.state_name() == "air"
		hmax = maxf(hmax, w.pos.y - w.water_h)
		var hp := _bone("Hips").origin
		if prev != Vector3.INF:
			if hp.distance_to(prev) * 60.0 > 3.5 or _hand_gap() > 3.0:
				print("  à-coup à %.2f (%s) : bassin %.1f m/s %s, main %.1f cm" % [t, w.state_name(), hp.distance_to(prev) * 60.0, ((hp - prev) * 100.0).snapped(Vector3.ONE * 0.1), _hand_gap()])
			vmax = maxf(vmax, hp.distance_to(prev) * 60.0)
		prev = hp
		hand = maxf(hand, _hand_gap())
		foot = maxf(foot, (w.rider as MeshyRider).foot_error * 100.0)
		if t >= next:
			next += _step
			_line(w.state_name(), t)
			if _img != "":
				await _views("%s%s_%03d" % ["tri" if side > 0.0 else "bab", "_libre" if _free else "", roundi(t * 100.0)])
		if _f4 and not done_f4 and air and w.vy < 0.0:
			done_f4 = true
			_check_f4()
		if not air and i > 5:
			if land < 0.0:
				land = t
			if t > land + 1.0:
				break
	print("BILAN bord %+d : hauteur %.1f m, vol %.2f s, bassin %.1f m/s maxi, main %.1f cm, pied %.1f cm, footstrap tenu %.2f s (écart %.1f cm)" % [int(side), hmax, land, vmax, hand, foot, held / 60.0, sgap])

func _cruise(side: float) -> void:
	_hold(95.0 * side)
	_free_on()
	w.planing = 1.0
	w.in_straps = 1.0
	w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * 11.0
	w.vf = 11.0
	_frame()
	if w.state == Windsurfer.S.AIR:
		w.state = Windsurfer.S.SAILING

func _pose() -> Dictionary:
	var r := w.rider as MeshyRider
	var out := {"bras": [], "leve": [], "genou": []}
	for sd: String in ["Left", "Right"]:
		var sh := _bone(sd + "Arm").origin
		var el := _bone(sd + "ForeArm").origin
		var ha := _bone(sd + "Hand").origin
		out["bras"].append(sh.distance_to(ha) / (sh.distance_to(el) + el.distance_to(ha)))
		out["leve"].append(rad_to_deg((ha - sh).angle_to(Vector3.UP)))
		var hi := _bone(sd + "UpLeg").origin
		var kn := _bone(sd + "Leg").origin
		var an := _bone(sd + "Foot").origin
		out["genou"].append(rad_to_deg((hi - kn).angle_to(an - kn)))
	var am := (_bone("LeftFoot").origin + _bone("RightFoot").origin) * 0.5
	var hp := _bone("Hips").origin
	out["haut"] = (hp.y - am.y) * 100.0
	out["recul"] = (hp.x - am.x) * w.side * 100.0
	out["avant"] = (am.z - hp.z) * 100.0
	var up := (_bone("LeftArm").origin + _bone("RightArm").origin) * 0.5 - hp
	out["buste"] = rad_to_deg(up.angle_to(Vector3.UP))
	out["wish"] = (((r._fh + r._bh) * 0.5).y - am.y) * 100.0
	var ma := w.rig.transform.basis.y.normalized()   # mât dans le repère de la planche
	out["mat"] = rad_to_deg(atan2(ma.y, ma.z))
	out["nez"] = rad_to_deg(asin(clampf((w.hull.global_transform.basis * Vector3.FORWARD).normalized().y, -1.0, 1.0)))
	return out

func _line(n: String, t: float) -> void:
	var p := _pose()
	print("  %.2f %-7s h %4.1f | bras %.2f %.2f leve %3.0f %3.0f | genou %3.0f %3.0f | fesses haut %3.0f vent %3.0f avant %3.0f | buste %2.0f | wish %3.0f | mat %2.0f nez %2.0f | main %.1f pied %.1f" % [t, n, w.pos.y - w.water_h,
		p["bras"][0], p["bras"][1], p["leve"][0], p["leve"][1], p["genou"][0], p["genou"][1], p["haut"], p["recul"], p["avant"], p["buste"], p["wish"], p["mat"], p["nez"], _hand_gap(), (w.rider as MeshyRider).foot_error * 100.0])

## Jeu en pause : chaque curseur poussé dans les deux sens, plus grand déplacement d'un os (cm).
func _check_f4() -> void:
	var r := w.rider as MeshyRider
	var st := "jump_2"
	var rx := w.rig.transform
	var hp := _bone("Hips").origin
	w.tune_refresh_rig()
	print("  F4 ouvert : gréement %.1f cm, bassin %.1f cm (0 = rien ne bouge)" % [(rx * Vector3.UP * 2.0).distance_to(w.rig.transform * Vector3.UP * 2.0) * 100.0, hp.distance_to(_bone("Hips").origin) * 100.0])
	for p: Array in Tuning.KF_PARAMS:
		var old := Tuning.get_kf(st, p[0])
		var s := "  F4 %-11s" % p[0]
		for v: float in [p[2] * 0.5, p[3] * 0.5]:
			Tuning.set_kf(st, p[0], old)
			r.tune_refresh()
			var a := []
			for b: String in ["Hips", "Spine", "Head", "LeftLeg", "RightLeg", "LeftForeArm", "RightForeArm"]:
				a.append(_bone(b).origin)
			Tuning.set_kf(st, p[0], old + v)
			r.tune_refresh()
			var d := 0.0
			var j := 0
			for b: String in ["Hips", "Spine", "Head", "LeftLeg", "RightLeg", "LeftForeArm", "RightForeArm"]:
				d = maxf(d, _bone(b).origin.distance_to(a[j]) * 100.0)
				j += 1
			s += "  %+.2f -> %.1f cm (main %.1f)" % [v, d, _hand_gap()]
		Tuning.set_kf(st, p[0], old)
		r.tune_refresh()
		print(s)

func _views(n: String) -> void:
	var hx := w.hull.global_transform
	_sea.position.y = w.water_h - 0.05
	(w.rider as MeshyRider)._sk.set_bone_pose_scale((w.rider as MeshyRider)._idx["Head"], Vector3.ONE)
	_ext.current = true
	var c := hx * Vector3(w.side * 0.2, 1.0, 0.2)
	var f := -hx.basis.z
	f.y = 0.0
	f = f.normalized()
	var ww := f.cross(Vector3.UP) * w.side
	for v: Array in [["travers", f * 1.9 + ww * 3.6], ["arriere", -f * 4.0 + ww * 0.6]]:
		_ext.global_position = c + (v[1] as Vector3) + Vector3(0.0, 0.25, 0.0)
		_ext.look_at(c, Vector3.UP)
		await _save(n + "_" + v[0])
	if "mains" in OS.get_cmdline_user_args():
		var sk: Skeleton3D = (w.rider as MeshyRider)._sk
		for sd: String in ["Left", "Right"]:
			var gp := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(sd + "Hand")).origin
			_ext.global_position = gp + f * 0.2 + ww * 0.65 + Vector3(0.0, 0.1, 0.0)
			if w._air_hand > 0.0 and sd == ("Left" if w.side > 0.0 else "Right"):
				_ext.global_position = gp - f * 0.55 - ww * 0.35 + Vector3(0.0, 0.4, 0.0)   # de derrière, sous le vent : le corps cache la main
			_ext.look_at(gp, Vector3.UP)
			await _save(n + "_main" + sd)
