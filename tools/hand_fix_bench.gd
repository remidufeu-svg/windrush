extends "res://tools/tack_bench.gd"
## Banc « mains fixes sur le wishbone », sans la carte (20 s environ) :
##   godot --headless --path . res://tools/hand_fix_bench.tscn -- [libre] [foil] [vent=20]
##   xvfb-run godot --path . res://tools/hand_fix_bench.tscn -- img=/dossier   + images voile bordée / choquée (travers, tribord)
## Le pilote se lance, puis borde à fond et choque en boucle, sur trois allures et les deux bords. Pour chaque main :
##   place = distance de la paume à la tête du wishbone le long du tube (cm), mini / maxi,
##   course = maxi - mini (0 = main fixe), bout = écart mini entre le bord de la main et les attaches
##   du bout de harnais (cm, négatif = la main passe dessus), lâche = écart maxi paume / tube (cm).


func _ready() -> void:
	_kts = 20.0
	var foil := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("img="):
			_img = a.substr(4)
			DirAccess.make_dir_recursive_absolute(_img)
		elif a == "libre":
			_free = true
		elif a == "foil":
			foil = true
		elif a.begins_with("vent="):
			_kts = float(a.substr(5))
	_build()
	if foil:
		Settings.board_model = "foil"
		w.apply_gear()
	if _img != "":
		_decor()
	for i in 5:
		await get_tree().process_frame
	if _img != "":
		m.camera.mode = 4
		await _run_fix(1.0, 100.0)
		get_tree().quit()
		return
	for side: float in [1.0, -1.0]:
		for twa: float in [60.0, 100.0, 140.0]:
			await _run_fix(side, twa)
	get_tree().quit()

## Abscisse (m depuis la tête) du point du bras au vent le plus proche de p (global).
func _s_of(p: Vector3, sg: float) -> Vector2:
	var best := INF
	var bs := 0.0
	for i in 401:
		var s := float(i) / 400.0 * 0.8
		var d := p.distance_squared_to(w.rig._to_global_turn(w.rig.boom_point(s, sg)))
		if d < best:
			best = d
			bs = s
	return Vector2(bs * w.rig._boom_len, sqrt(best))

func _palm_pt(sd: String) -> Vector3:
	var r := w.rider as MeshyRider
	var sk: Skeleton3D = r._sk
	var h := sk.get_bone_global_pose(sk.find_bone(sd + "Hand"))
	var c := sk.get_bone_global_pose(sk.find_bone(sd + "HandMiddle1")).origin
	var x := (c - h.origin).normalized()
	var y := h.basis * r._rest[sk.find_bone(sd + "Hand")].basis.inverse() * r._palm(sd)
	y = (y - x * y.dot(x)).normalized()
	return sk.global_transform * (c - x * 0.0145 + y * 0.0403)

func _run_fix(side: float, twa: float) -> void:
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(twa * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	var st := [[INF, -INF, INF, 0.0], [INF, -INF, INF, 0.0]]
	var sh := Vector2(INF, -INF)
	var up := true
	for i in 60 * 34:
		_hold(twa * side)
		if i > 60 * 14:
			# lancé : le pilote borde à fond puis choque jusqu'à 0,35, en boucle
			if w.sheet > 0.98:
				if _img != "" and up:
					await _views("borde%s_%02d" % ["_libre" if _free else "", i / 60])
				up = false
			elif w.sheet < 0.35:
				if _img != "" and not up:
					await _views("choque%s_%02d" % ["_libre" if _free else "", i / 60])
				up = true
			fi.s["border"] = 1.0 if up else 0.0
			fi.s["deborder"] = 0.0 if up else 1.0
		if _free:
			(w.rider as MeshyRider)._style = {"free_body": 1.0}
		_frame()
		if i < 60 * 12 or w.state != Windsurfer.S.SAILING:
			continue
		sh = Vector2(minf(sh.x, w.sheet), maxf(sh.y, w.sheet))
		var sg := 1.0 if w.side >= 0.0 else -1.0
		var l0: float = w.rig._line_s(0) * w.rig._boom_len
		var l1: float = w.rig._line_s(1) * w.rig._boom_len
		for k in 2:
			var sd := ("Left" if k == 0 else "Right") if w.side < 0.0 else ("Right" if k == 0 else "Left")
			var a := _s_of(_palm_pt(sd), sg)
			st[k][0] = minf(st[k][0], a.x)
			st[k][1] = maxf(st[k][1], a.x)
			st[k][2] = minf(st[k][2], minf(absf(a.x - l0), absf(a.x - l1)) - 0.045 - 0.015)   # demi-largeur de main, demi-sangle
			st[k][3] = maxf(st[k][3], a.y)
	var o := "bord %+d allure %3.0f° %4.1f nds écoute %.2f-%.2f" % [int(side), twa, w.vh.length() * 1.944, sh.x, sh.y]
	for k in 2:
		o += " | %s place %3.0f-%3.0f course %4.1f bout %+5.1f lâche %.1f" % ["AV" if k == 0 else "AR", st[k][0] * 100.0, st[k][1] * 100.0, (st[k][1] - st[k][0]) * 100.0, st[k][2] * 100.0, st[k][3] * 100.0]
	print(o)
