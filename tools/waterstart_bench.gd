extends "res://tools/jibe_pose_bench.gd"
## Banc du waterstart, sans la carte (quelques secondes en mesures seules) :
##   godot --headless --path . res://tools/waterstart_bench.tscn --              mesures
##   xvfb-run godot --path . res://tools/waterstart_bench.tscn -- img=/dossier   + images
## Options : bord=1|-1 (défaut : les deux), vent=22, foil, libre (corps détaché), pas=0.25 (écart entre
##   images, s), film (30 images par seconde), detail (une ligne par pas), vues=vent,queue,dessus,arriere,avant,pov,sous (mer translucide)
## Déroulé : 1,5 s dans l'eau, Border maintenu jusqu'à la sortie, puis 3 s de navigation.
## Mesures : main = écart entre chaque paume et sa prise, corps / gréement = distance du buste au wishbone
##   et au mât (jamais collé), bras = extension du bras le plus plié (1 = tendu), vitesses et à-coups du
##   bassin, tremblement, pied = écart du pied à son appui.

var _foil := false
var _clear := false

func _ready() -> void:
	_kts = 22.0
	_bords = [1.0, -1.0]
	_step = 0.25
	_vues = ["vent", "queue", "dessus"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("img="):
			_img = a.substr(4)
			DirAccess.make_dir_recursive_absolute(_img)
		elif a == "libre":
			_free = true
		elif a == "foil":
			_foil = true
		elif a.begins_with("bord="):
			_bords = [float(a.substr(5))]
		elif a.begins_with("vent="):
			_kts = float(a.substr(5))
		elif a == "film":
			_film = true
			_step = 1.0 / 30.0
		elif a == "detail":
			_detail = true
		elif a.begins_with("vues="):
			_vues = Array(a.substr(5).split(","))
		elif a.begins_with("pas="):
			_step = float(a.substr(4))
	if _foil:
		Settings.board_model = "foil"
	_build()
	if _foil:
		Settings.board_model = "foil"
		w.respawn({"pos": Vector3.ZERO, "yaw": 0.0})
	if _img != "":
		_decor()
	for i in 5:
		await get_tree().process_frame
	for b: float in _bords:
		await _start(b)
	get_tree().quit()

func _arm_ext() -> float:
	var r := w.rider as MeshyRider
	var lo := 1.0
	for sd: String in ["Left", "Right"]:
		lo = minf(lo, _bone(sd + "Arm").origin.distance_to(_bone(sd + "Hand").origin) / (r._m_uarm + r._m_farm))
	return lo

func _start(side: float) -> void:
	seed(7)
	_side0 = side
	m.time_s = 20.0
	fi.s.clear()
	fi.tap.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(95.0 * side)})
	w.dbg_easy = true
	w.twa = deg_to_rad(95.0) * side
	w.state = Windsurfer.S.FALL
	w._fall_reset()
	m.camera.mode = 4
	m.camera.reset()
	print("WATERSTART bord %+d, %.0f nds%s" % [int(side), _kts, ", foil" if _foil else ""])
	var prev := {}
	var trail: Array[Vector3] = []
	var worst := {"tremblement cm": 0.0, "bassin m/s": 0.0, "bassin m/s2": 0.0, "corps deg/s": 0.0, "tete deg/s": 0.0, "main g cm": 0.0, "main d cm": 0.0, "pied cm": 0.0}
	var at := {}
	var near := INF
	var near_what := ""
	var glued := 0.0
	var arm_lo := 1.0
	var next := 0.0
	var t_go := -1.0
	var t_up := -1.0
	for i in 60 * 14:
		var t := float(i) / 60.0
		if t >= 1.5 and t_up < 0.0:
			fi.s["border"] = 1.0
		if w.state == Windsurfer.S.WATERSTART and t_go < 0.0:
			t_go = t
		if t_go >= 0.0 and t_up < 0.0 and w.state == Windsurfer.S.SAILING:
			t_up = t
		if t_up >= 0.0:
			_hold(95.0 * side)
		_style()
		_frame()
		var hips := _bone("Hips")
		var head := _bone("Head")
		var hf := _face(hips, "Hips")
		var gaps := _hand_gaps()
		var room := _body_room()
		var ext := _arm_ext()
		if not prev.is_empty() and t > 0.5:
			var v: Vector3 = (hips.origin - prev["p"]) * 60.0
			var vals := {"bassin m/s": v.length(), "bassin m/s2": ((v - prev["v"]) * 60.0 as Vector3).length() if prev.has("v") else 0.0,
				"corps deg/s": rad_to_deg(hf.angle_to(prev["h"])) * 60.0,
				"tete deg/s": rad_to_deg(Quaternion(head.basis.orthonormalized()).angle_to(prev["t"])) * 60.0,
				"main g cm": gaps[0].x, "main d cm": gaps[1].x, "pied cm": (w.rider as MeshyRider).foot_error * 100.0}
			for q: String in vals:
				if vals[q] > worst[q]:
					worst[q] = vals[q]
					at[q] = t
			if room < near:
				near = room
				near_what = "%s, à %.2f s" % [_room_what, t]
			if room < 0.25:
				glued += DT
			arm_lo = minf(arm_lo, ext)
			prev["v"] = v
		trail.append(hips.origin)
		if trail.size() > 7:
			trail.pop_front()
		if trail.size() == 7 and t > 0.5:
			var path := 0.0
			for tq in 6:
				path += trail[tq].distance_to(trail[tq + 1])
			var tr := (path - trail[0].distance_to(trail[6])) * 100.0
			if tr > worst["tremblement cm"]:
				worst["tremblement cm"] = tr
				at["tremblement cm"] = t
		prev = {"p": hips.origin, "h": hf, "t": Quaternion(head.basis.orthonormalized()), "v": prev.get("v", Vector3.ZERO)}
		if t >= next and t >= 1.0:
			next = t + _step
			if _detail:
				var lf := _bone("LeftFoot").origin
				var rf := _bone("RightFoot").origin
				print("  %5.2f %-10s k %.2f | bassin %5.2f %5.2f %5.2f | tête %5.2f %5.2f %5.2f | mât %5.1f° wishbone %5.1f° | corps/gréement %3.0f cm | bras %.2f | mains %4.1f %4.1f cm | pied %.0f cm | pieds g %5.2f %5.2f %5.2f d %5.2f %5.2f %5.2f | %.1f nds" % [t, w.state_name(), w._ws_k() if w.state == Windsurfer.S.WATERSTART else -1.0,
					hips.origin.x * side, hips.origin.y, hips.origin.z, head.origin.x * side, head.origin.y, head.origin.z,
					rad_to_deg(w._rig_tilt), rad_to_deg(w._sa_vis), room * 100.0, ext, gaps[0].x, gaps[1].x, (w.rider as MeshyRider).foot_error * 100.0,
					lf.x * side, lf.y, lf.z, rf.x * side, rf.y, rf.z, w.vh.length() * 1.944])
			if _img != "":
				await _ws_shots("ws_%s%s_%03d" % ["tri" if side > 0.0 else "bab", "_libre" if _free else "", roundi(t * (30.0 if _film else 100.0))])
		if t_up >= 0.0 and t > t_up + 3.0:
			break
	var o := "BILAN bord %+d : départ à %.2f s, debout à %.2f s (%.2f s)" % [int(side), t_go, t_up, t_up - t_go]
	for q: String in worst:
		o += ", %s %.1f (à %.2f)" % [q, worst[q], at.get(q, 0.0)]
	o += ", bras le plus plié %.2f, corps / gréement mini %.0f cm (%s), à moins de 25 cm pendant %.2f s" % [arm_lo, near * 100.0, near_what, glued]
	print(o)

## Vues propres au waterstart : « vent » = de trois quarts avant, côté au vent ; « queue » = depuis l'arrière,
## au ras de l'eau (on voit le corps pendu sous le wishbone) ; « sous » rend la mer translucide.
func _ws_shots(n: String) -> void:
	_sea.position.y = w.global_position.y - 0.05
	if _vues.has("sous") and not _clear:
		_clear = true
		var mt := (_sea.mesh as PlaneMesh).material as StandardMaterial3D
		mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mt.albedo_color.a = 0.45
	var c := w.global_position + Vector3(0.0, 0.55, 0.0)
	var f := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	var rt := f.cross(Vector3.UP) * _side0
	_ext.current = true
	if _vues.has("vent"):
		_ext.global_position = c + rt * 3.9 + f * 2.6 + Vector3(0.0, 0.8, 0.0)
		_ext.look_at(c - f * 0.5 + rt * 0.6, Vector3.UP)
		await _save(n + "_vent")
	if _vues.has("queue"):
		_ext.global_position = c - f * 5.6 + rt * 0.9 + Vector3(0.0, 0.5, 0.0)
		_ext.look_at(c - f * 0.6 + rt * 0.6, Vector3.UP)
		await _save(n + "_queue")
	var rest := _vues.filter(func(x: String) -> bool: return not ["vent", "queue", "sous"].has(x))
	if not rest.is_empty():
		var keep := _vues
		_vues = rest
		await _views(n)
		_vues = keep
