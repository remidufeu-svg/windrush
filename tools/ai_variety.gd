extends Node
## Les adversaires se ressemblent-ils ? Vraie partie sans carte graphique, relevé toutes les 0,5 s :
##   godot --headless --fixed-fps 30 --path . res://tools/ai_variety.tscn -- [duree=60] [meteo=4] [course] [depart=port] [reglages=/chemin.json] [csv=/fichier]
## Affiche, entre planchistes du même instant : écart de cap (à 180 degrés près : aller et retour comptent pareil),
## de buste, de bassin, d'angle de voile et de mât ; puis l'écart main / tube, et le coût des adversaires.

const Tun := preload("res://scripts/core/tuning.gd")
var main: Node
var opt := {"duree": "60", "meteo": "4", "reglages": "", "csv": "", "depart": "port"}
var _race := false
var _t := -1.0
var _next := 0.0
var _acc := {}
var _n := 0
var _hands: Array = []
var _us := 0
var _fr := 0
var _last := 0
var _csv := PackedStringArray()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
		elif a == "course":
			_race = true
	if opt.reglages != "":
		Tun.ensure()
		Tun.load_text(FileAccess.get_file_as_string(opt.reglages))
	Terrain._set_id("bretagne")
	Terrain.PG_BRETAGNE.depart = str(opt.depart)
	Settings.rider_kg_set = true
	Settings.q["ai_n"] = 5
	Settings.meteo_custom = true
	Settings.meteo = int(opt.meteo)
	process_priority = 1000
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _bone(w: Windsurfer, n: String) -> Transform3D:
	var r := w.rider as MeshyRider
	return r._g[r._idx[n]]

func _hand_gap(w: Windsurfer) -> float:
	var r := w.rider as MeshyRider
	var sk: Skeleton3D = r._sk
	var worst := 0.0
	for sd: String in ["Left", "Right"]:
		var h := sk.get_bone_global_pose(sk.find_bone(sd + "Hand"))
		var c := sk.get_bone_global_pose(sk.find_bone(sd + "HandMiddle1")).origin
		var x := (c - h.origin).normalized()
		var y := h.basis * r._rest[sk.find_bone(sd + "Hand")].basis.inverse() * r._palm(sd)
		y = (y - x * y.dot(x)).normalized()
		var q := sk.global_transform * (c - x * 0.0145 + y * 0.0403)
		var pts := w.rig.tube_near(q)
		var b := INF
		for j in pts.size() - 1:
			b = minf(b, q.distance_to(Geometry3D.get_closest_point_to_segment(q, pts[j], pts[j + 1])))
		worst = maxf(worst, b * 100.0)
	return worst

func _process(dt: float) -> void:
	if main == null or not main.built:
		return
	if _t < 0.0:
		_t = 0.0
		if _race:
			main.menu.race_format = "downwind"
			main.start_race()
		else:
			main.start_free(int(opt.meteo))
		return
	if ScreenTransition.holding():
		return
	_t += dt
	# les poses lisent l'horloge réelle : on la recale sur le temps simulé, qui va bien plus vite
	var now := Time.get_ticks_usec()
	for w: Windsurfer in main.crowd.riders:
		w.rider._sm_us -= maxi(int(dt * 1e6) - (now - _last), 0)
	_last = now
	# vue plongeante sur le groupe : toutes à l'écran, donc toutes animées comme en jeu
	var c := Vector3.ZERO
	var cam: Camera3D = main.camera
	for i in main.crowd._active:
		c += main.crowd.riders[i].pos / main.crowd._active
	if c.is_finite():
		cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), c + Vector3.UP * 45.0)
		cam.fov = 150.0
	main.player.dbg_easy = true
	if _t < 8.0:
		_us = 0
		return
	_fr += 1
	_us += main.crowd.last_us
	if _t >= _next:
		_next = _t + 0.5
		_sample()
	if _t > 8.0 + float(opt.duree):
		_end()

func _sample() -> void:
	var rows: Array = []
	for i in main.crowd._active:
		var w: Windsurfer = main.crowd.riders[i]
		if not w.visible or w.pos.distance_to(main.camera.global_position) > 130.0 or w.is_wing() or w.state != Windsurfer.S.SAILING or w.flip_anim > 0.0 or int(main.crowd._kin_man[i]) != 0:
			continue
		var hp := _bone(w, "Hips").origin
		var up := (_bone(w, "LeftArm").origin + _bone(w, "RightArm").origin) * 0.5 - hp
		var ft := (_bone(w, "LeftFoot").origin + _bone(w, "RightFoot").origin) * 0.5
		var ma := w.rig.transform.basis.y.normalized()
		var hg := _hand_gap(w)
		_hands.append(hg)
		rows.append({"cap": rad_to_deg(w.yaw), "buste": rad_to_deg(up.angle_to(Vector3.UP)), "bassin_vent_cm": (hp.x - ft.x) * w.side * 100.0,
			"bassin_haut_cm": (hp.y - ft.y) * 100.0, "voile": rad_to_deg(absf(w._sa_vis)), "mat_arriere": rad_to_deg(atan2(ma.z, ma.y)), "mat_vent": rad_to_deg(atan2(ma.x * w.side, ma.y))})
		_csv.append("%.1f,%d,%s,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f" % [_t, i, str(main.crowd._kin[i]), w.pos.x, w.pos.z, w.vh.length(), rows[-1].cap, rows[-1].buste, rows[-1].bassin_vent_cm, rows[-1].bassin_haut_cm, rows[-1].voile, rows[-1].mat_arriere, rows[-1].mat_vent, hg])
	if rows.size() < 2:
		return
	_n += 1
	for k: String in rows[0]:
		var s := 0.0
		var c := 0
		for a in rows.size():
			for b in range(a + 1, rows.size()):
				var d := absf(float(rows[a][k]) - float(rows[b][k]))
				if k == "cap":
					d = fposmod(d, 180.0)
					d = minf(d, 180.0 - d)
				s += d
				c += 1
		_acc[k] = float(_acc.get(k, 0.0)) + s / c

func _end() -> void:
	set_process(false)
	var o := "VARIETE %d relevés, écart moyen entre deux planchistes :" % _n
	for k: String in _acc:
		o += " %s %.1f |" % [k, _acc[k] / maxi(_n, 1)]
	print(o)
	_hands.sort()
	if not _hands.is_empty():
		print("MAIN / TUBE cm : médiane %.1f, 95 %% %.1f, pire %.1f" % [_hands[_hands.size() / 2], _hands[_hands.size() * 95 / 100], _hands[-1]])
	print("COUT adversaires %.2f ms par image" % [_us / 1000.0 / maxi(_fr, 1)])
	if opt.csv != "":
		var f := FileAccess.open(opt.csv, FileAccess.WRITE)
		f.store_string("t,i,kin,x,z,v,cap,buste,bassin_vent,bassin_haut,voile,mat_ar,mat_vent,main\n" + "\n".join(_csv))
	get_tree().quit()
