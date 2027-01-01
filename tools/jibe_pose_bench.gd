extends "res://tools/cam_bench.gd"
## Banc de la pose des trois jibes, sans la carte (quelques secondes en mesures seules) :
##   godot --headless --path . res://tools/jibe_pose_bench.tscn --              mesures
##   xvfb-run godot --path . res://tools/jibe_pose_bench.tscn -- img=/dossier   + images (POV, côté, dessus)
## Options : foil, jibe=lent|planant|racing (défaut : les trois), bord=1|-1, libre (corps détaché),
##   pas=0.1 (écart entre images, en secondes), film (30 images par seconde), detail (une ligne par pas),
##   vues=pov,avant,arriere,dessus (défaut), ext et int (de côté), mains (gros plan, du dessus)
##   de=2.4 a=3.5 : images entre ces deux instants seulement (secondes)
## Mesures par image : regard = angle entre la tête et la route suivie (0 = il regarde où il va),
##   main = écart entre chaque paume et sa prise (bras trop court ou en retard),
##   corps / gréement = distance entre l'axe du buste et le wishbone ou le mât (jamais collé),
##   en l'air = temps où la prise visée est à plus de 6 cm du wishbone et du mât (main en route), vitesses du bassin, du buste, de la tête.

var _img := ""
var _free := false
var _step := 0.1
var _bords := [1.0]
var _kinds := ["lent", "planant", "racing"]
var _ext: Camera3D
var _sea: MeshInstance3D
var _film := false
var _detail := false
var _foot_min := INF
var _foot_at := 0.0
var _side0 := 1.0
var _room_what := ""
var _vues := ["pov", "avant", "arriere", "dessus"]
var _from := -1.0
var _to := INF

func _ready() -> void:
	_kts = 22.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("img="):
			_img = a.substr(4)
			DirAccess.make_dir_recursive_absolute(_img)
		elif a == "libre":
			_free = true
		elif a.begins_with("bord="):
			_bords = [float(a.substr(5))]
		elif a.begins_with("jibe="):
			_kinds = Array(a.substr(5).split(","))
		elif a == "film":
			_film = true
			_step = 1.0 / 30.0
		elif a == "detail":
			_detail = true
		elif a.begins_with("vues="):
			_vues = Array(a.substr(5).split(","))
		elif a.begins_with("de="):
			_from = float(a.substr(3))
		elif a.begins_with("a="):
			_to = float(a.substr(2))
		elif a.begins_with("pas="):
			_step = float(a.substr(4))
	_build()
	if "foil" in OS.get_cmdline_user_args():
		Settings.board_model = "foil"
		w.apply_gear()
	if _img != "":
		_decor()
	for i in 5:
		await get_tree().process_frame
	for kd: String in _kinds:
		for b: float in _bords:
			await _jibe(kd, b)
	get_tree().quit()

func _decor() -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.62, 0.74, 0.84)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.8, 0.85, 0.9)
	we.environment.ambient_light_energy = 0.7
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	add_child(sun)
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.1, 0.32, 0.42)
	pm.material = mt
	sea.mesh = pm
	add_child(sea)
	_sea = sea
	_ext = Camera3D.new()
	_ext.fov = 42.0
	add_child(_ext)

func _bone(n: String) -> Transform3D:
	var r := w.rider as MeshyRider
	return r._g[r._idx[n]]

func _restb(n: String) -> Basis:
	var r := w.rider as MeshyRider
	return r._rest[r._idx[n]].basis.orthonormalized()

## Direction horizontale vers laquelle l'os regarde (le modèle au repos regarde +Z), repère de la planche.
func _face(t: Transform3D, n: String) -> Vector3:
	var f := t.basis.orthonormalized() * (_restb(n).inverse() * Vector3.BACK)
	return Vector3(f.x, 0.0, f.z).normalized()

func _style() -> void:
	if _free:
		(w.rider as MeshyRider)._style = {"free_body": 1.0}

## Force l'allure d'entrée voulue : lent (pas de planing), planant, racing (vite au planing).
func _speed(kd: String) -> void:
	var v := 3.0
	if kd == "planant":
		v = 7.0
	elif kd == "racing":
		v = 11.0
	w.planing = 0.0 if kd == "lent" else 1.0
	w.in_straps = 0.0 if kd == "lent" else 1.0
	w.hooked = kd != "lent"
	w.vf = v
	w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * v

func _jibe(kd: String, side: float) -> void:
	seed(7)
	_side0 = side
	m.time_s = 20.0
	fi.s.clear()
	fi.tap.clear()
	var twa := 120.0 * side
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(twa)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	m.camera.mode = 4
	m.camera.reset()
	for i in 60 * 5:
		_hold(twa)
		_speed(kd)
		_style()
		_frame()
	fi.s.clear()
	w._jibe_start()
	var kn: String = ["lent", "planant", "racing"][w._jb_kind]
	print("JIBE %s bord %+d : variante du jeu %s, %.1f nds, durée prévue %.1f s" % [kd, int(side), kn, w.vh.length() * 1.944, w._jb_dur])
	var next := 0.0
	var prev := {}
	var trail: Array[Vector3] = []
	var trem_t := 0.0
	var worst := {"tremblement cm": 0.0, "regard": 0.0, "bassin m/s": 0.0, "corps deg/s": 0.0, "tete deg/s": 0.0, "main g cm": 0.0, "main d cm": 0.0, "pied cm": 0.0, "mat deg/s": 0.0}
	var wr_worst := [Vector3.ZERO, Vector3.ZERO]   # poignet gauche / droit : pli, travers, vrille maxi (degrés)
	var wr_t := [Vector3.ZERO, Vector3.ZERO]
	var wr_bad := [0.0, 0.0]                        # temps passé hors des limites d'un vrai poignet
	var loose := [0.0, 0.0]          # temps main gauche / droite loin de tout appui
	var near_what := ""
	var near := INF                  # plus petite distance entre le buste et le gréement (m)
	var glued := 0.0                 # temps passé à moins de 25 cm
	var both := 0.0                  # temps avec les deux mains lâchées
	var t_flip := -1.0
	var t_end := -1.0
	var flipped := false
	for i in 60 * 9:
		var t := float(i) / 60.0
		var jb := w.state == Windsurfer.S.JIBE
		if jb:
			fi.s["abattre"] = 0.5
			if kd == "racing" and not w.jibe_flipped and w.jibe_phi >= 0.0 and not flipped:
				flipped = true
				w._maneuver_pressed()
		else:
			fi.s.clear()
			if t_end < 0.0:
				t_end = t
			_hold(-120.0 * side)
		if w.jibe_flipped and t_flip < 0.0:
			t_flip = t
		_style()
		_frame()
		var active := jb or w.flip_anim > 0.0 or (t_end >= 0.0 and t < t_end + 1.0)
		var hips := _bone("Hips")
		var chest := _bone("Spine")
		var head := _bone("Head")
		var inv := w.hull.global_transform.affine_inverse()
		var hf := _face(hips, "Hips")
		var cf := _face(chest, "Spine")
		var gz := _face(head, "Head")
		# route suivie, repère de la planche : là où la planche sera dans 1 s (elle tourne)
		var road := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, w.yaw_rate * 1.0)
		var look := rad_to_deg(gz.signed_angle_to(road, Vector3.UP))
		var gaps := _hand_gaps()
		var room := _body_room()
		var mast_top: Vector3 = inv * w.rig.to_global(Vector3(0.0, 4.0, w.rig.mast_z(4.0)))
		# bordure de la voile au-dessus du pont (négatif = elle le traverse)
		for fi in 18:
			var fp: Vector3 = w.hull.to_local(w.rig.foot_world(fi / 20.0))
			if absf(fp.x) < Gear.half_width_t(Gear.station_t(fp.z)):
				var fg := fp.y - Gear.deck_y(fp.x, fp.z)
				if fg < _foot_min:
					_foot_min = fg
					_foot_at = t
		if active and not prev.is_empty():
			worst["bassin m/s"] = maxf(worst["bassin m/s"], hips.origin.distance_to(prev["p"]) * 60.0)
			worst["corps deg/s"] = maxf(worst["corps deg/s"], rad_to_deg(hf.angle_to(prev["h"])) * 60.0)
			worst["tete deg/s"] = maxf(worst["tete deg/s"], rad_to_deg(Quaternion(head.basis.orthonormalized()).angle_to(prev["t"])) * 60.0)
			worst["mat deg/s"] = maxf(worst["mat deg/s"], rad_to_deg((mast_top - Vector3(prev["m"])).length() / 4.0) * 60.0)
			worst["regard"] = maxf(worst["regard"], absf(look))
			if room < near:
				near = room
				near_what = "%s, à %.2f s" % [_room_what, t]
			if room < 0.25:
				glued += DT
			worst["main g cm"] = maxf(worst["main g cm"], gaps[0].x)
			worst["main d cm"] = maxf(worst["main d cm"], gaps[1].x)
			worst["pied cm"] = maxf(worst["pied cm"], (w.rider as MeshyRider).foot_error * 100.0)
			for k in 2:
				var wv := _wrist("Left" if k == 0 else "Right")
				for c in 3:
					if absf(wv[c]) > absf(wr_worst[k][c]):
						wr_worst[k][c] = wv[c]
						wr_t[k][c] = t
				if absf(wv.x) > WRIST_BEND or absf(wv.y) > WRIST_SIDE or absf(wv.z) > WRIST_TWIST:
					wr_bad[k] += DT
					if _detail:
						print("  poignet %s hors limites à %.2f s (passage %.2f) : pli %.0f°, travers %.0f°, vrille %.0f°" % ["g" if k == 0 else "d", t, 1.0 - w.flip_anim, wv.x, wv.y, wv.z])
			for k in 2:
				if gaps[k].y > 6.0:
					loose[k] += DT
			if gaps[0].y > 6.0 and gaps[1].y > 6.0:
				both += DT
			if _detail and rad_to_deg(Quaternion(head.basis.orthonormalized()).angle_to(prev["t"])) * 60.0 > 200.0:
				print("  tête rapide à %.2f s (passage %.2f) : %.0f deg/s, cap de la tête %.0f°, du buste %.0f°" % [t, 1.0 - w.flip_anim, rad_to_deg(Quaternion(head.basis.orthonormalized()).angle_to(prev["t"])) * 60.0, rad_to_deg(atan2(-gz.x, -gz.z)), rad_to_deg(atan2(-cf.x, -cf.z))])
			if hips.origin.distance_to(prev["p"]) * 60.0 > 2.5:
				print("  à-coup du bassin à %.2f s : %.1f m/s" % [t, hips.origin.distance_to(prev["p"]) * 60.0])
		# tremblement : chemin parcouru par le bassin en 0,1 s, moins son déplacement net
		trail.append(hips.origin)
		if trail.size() > 7:
			trail.pop_front()
		if active and trail.size() == 7:
			var path := 0.0
			for tq in 6:
				path += trail[tq].distance_to(trail[tq + 1])
			if (path - trail[0].distance_to(trail[6])) * 100.0 > worst["tremblement cm"]:
				worst["tremblement cm"] = (path - trail[0].distance_to(trail[6])) * 100.0
				trem_t = t
			if _detail and (path - trail[0].distance_to(trail[6])) * 100.0 > 4.0:
				print("  tremble %.2f s : %.1f cm  %s" % [t, (path - trail[0].distance_to(trail[6])) * 100.0, str(trail.map(func(v): return (v as Vector3).snappedf(0.01)))])
		prev = {"p": hips.origin, "h": hf, "t": Quaternion(head.basis.orthonormalized()), "m": mast_top}
		if t >= next and (active or t < 0.2):
			next += _step
			if _detail:
				var rr := w.rider as MeshyRider
				var al: float = rr._m_uarm + rr._m_farm
				print("  %.2f bras (1 = tendu) g %.2f d %.2f | pendu %.2f" % [t, _bone("LeftArm").origin.distance_to(_bone("LeftHand").origin) / al, _bone("RightArm").origin.distance_to(_bone("RightHand").origin) / al, rr._jb_hang])
				print("  %.2f %-7s phi %5.2f flip %.2f bord %+d | bassin %5.2f %5.2f %5.2f | buste %4.0f° tête %4.0f° regard/route %4.0f° | mât tilt %5.1f° sa %5.1f° cap %.2f | corps/gréement %3.0f cm | mains %4.1f %4.1f cm en l'air %2.0f %2.0f pied %.0f cm | pieds av %5.2f %5.2f ar %5.2f %5.2f | prises av %5.2f %5.2f %5.2f ar %5.2f %5.2f %5.2f" % [t, w.state_name(), w.jibe_phi, w.flip_anim, int(w.side),
					hips.origin.x, hips.origin.y, hips.origin.z, rad_to_deg(atan2(-cf.x, -cf.z)), rad_to_deg(atan2(-gz.x, -gz.z)), look,
					rad_to_deg(w._rig_tilt), rad_to_deg(w._sa_vis), w._jb_lay_cap, room * 100.0, gaps[0].x, gaps[1].x, gaps[0].y, gaps[1].y, (w.rider as MeshyRider).foot_error * 100.0, w._vff.x, w._vff.z, w._vbf.x, w._vbf.z, w._vfh.x, w._vfh.y, w._vfh.z, w._vbh.x, w._vbh.y, w._vbh.z])
			if _detail:
				var wl := _wrist("Left")
				var wd := _wrist("Right")
				print("  %.2f poignets (pli, travers, vrille) g %4.0f %4.0f %4.0f | d %4.0f %4.0f %4.0f | passage %.2f bord %+d" % [t, wl.x, wl.y, wl.z, wd.x, wd.y, wd.z, 1.0 - w.flip_anim, int(w.side)])
			if _img != "" and t >= _from and t <= _to:
				await _views("%s_%s%s_%03d" % [kd, "tri" if side > 0.0 else "bab", "_libre" if _free else "", roundi(t * (30.0 if _film else 100.0))])
		if t_end >= 0.0 and t > t_end + 2.0:
			break
	var o := "BILAN %s bord %+d : voile passée à %.2f s, fin à %.2f s, main gauche en l'air %.2f s, droite %.2f s, les deux %.2f s" % [kd, int(side), t_flip, t_end, loose[0], loose[1], both]
	for q: String in worst:
		o += ", %s %.1f" % [q, worst[q]]
	o += " (tremblement à %.2f s)" % trem_t
	o += ", bordure / pont mini %.0f cm à %.2f s" % [_foot_min * 100.0, _foot_at]
	o += ", corps / gréement mini %.0f cm (%s), à moins de 25 cm pendant %.2f s" % [near * 100.0, near_what, glued]
	print(o)
	for k in 2:
		print("POIGNET %s %s bord %+d : pli %.0f° (à %.2f s), travers %.0f° (à %.2f s), vrille %.0f° (à %.2f s), hors limites %.2f s" % ["gauche" if k == 0 else "droit", kd, int(side),
			wr_worst[k].x, wr_t[k].x, wr_worst[k].y, wr_t[k].y, wr_worst[k].z, wr_t[k].z, wr_bad[k]])

## Limites d'un vrai poignet (degrés) : pli paume / dos de la main, travers (vers le pouce ou l'auriculaire),
## vrille de la main par rapport au coude (pronation / supination, portée par l'avant-bras).
const WRIST_BEND := 70.0
const WRIST_SIDE := 35.0
const WRIST_TWIST := 150.0

## Angles du poignet (degrés) : x = pli (+ vers la paume), y = travers, z = vrille main / coude.
func _wrist(sd: String) -> Vector3:
	var r := w.rider as MeshyRider
	var fa_t := _bone(sd + "ForeArm")
	var h_t := _bone(sd + "Hand")
	var fa := (h_t.origin - fa_t.origin).normalized()
	var hd := (_bone(sd + "HandMiddle1").origin - h_t.origin).normalized()
	var hb := h_t.basis.orthonormalized() * _restb(sd + "Hand").inverse()
	var pn := (hb * r._palm(sd)).normalized()
	pn = (pn - hd * pn.dot(hd)).normalized()
	var lat := hd.cross(pn).normalized()
	# direction de l'avant-bras vue dans le repère de la main
	var bend := rad_to_deg(atan2(-fa.dot(pn), fa.dot(hd)))
	var side_a := rad_to_deg(asin(clampf(fa.dot(lat), -1.0, 1.0)))
	# vrille : rotation de la main autour de l'avant-bras, comparée au repos du coude
	var fb := fa_t.basis.orthonormalized() * _restb(sd + "ForeArm").inverse()
	var q := Quaternion((fb.inverse() * hb).orthonormalized())
	var ax := (fb.inverse() * fa).normalized()
	var tw := rad_to_deg(wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(ax), q.w), -PI, PI))
	return Vector3(bend, side_a, tw)

## Pour chaque main (gauche, droite) : x = écart (cm) entre la paume et sa prise (la prise visée, ou le
## tube / le mât s'ils sont plus près : bras trop court, retard), y = distance (cm) de cette prise au tube du wishbone ou au mât (plus de 6 cm = main en l'air,
## en route d'une prise à l'autre).
func _hand_gaps() -> Array:
	var r := w.rider as MeshyRider
	var sk: Skeleton3D = r._sk
	var out := []
	var tg: Array[Vector3] = [w.hull.to_global(w._vfh), w.hull.to_global(w._vbh)]
	for sd: String in ["Left", "Right"]:
		var h := sk.get_bone_global_pose(sk.find_bone(sd + "Hand"))
		var c := sk.get_bone_global_pose(sk.find_bone(sd + "HandMiddle1")).origin
		var x := (c - h.origin).normalized()
		var y := h.basis * r._rest[sk.find_bone(sd + "Hand")].basis.inverse() * r._palm(sd)
		y = (y - x * y.dot(x)).normalized()
		var q := sk.global_transform * (c - x * 0.0145 + y * 0.0403)
		var t := tg[0] if q.distance_to(tg[0]) < q.distance_to(tg[1]) else tg[1]
		var pts := w.rig.tube_near(t)
		var b := INF
		for j in pts.size() - 1:
			b = minf(b, t.distance_to(Geometry3D.get_closest_point_to_segment(t, pts[j], pts[j + 1])))
		var m0: Vector3 = w.rig.to_global(Vector3(0.0, 0.3, w.rig.mast_z(0.3)))
		var m1: Vector3 = w.rig.to_global(Vector3(0.0, 2.2, w.rig.mast_z(2.2)))
		b = minf(b, maxf(t.distance_to(Geometry3D.get_closest_point_to_segment(t, m0, m1)) - 0.06, 0.0))
		# la paume elle-même contre le tube ou le mât (les retouches F4 la font glisser le long du tube)
		var pq := w.rig.tube_near(q)
		var bq := INF
		for j in pq.size() - 1:
			bq = minf(bq, q.distance_to(Geometry3D.get_closest_point_to_segment(q, pq[j], pq[j + 1])))
		bq = minf(bq, maxf(q.distance_to(Geometry3D.get_closest_point_to_segment(q, m0, m1)) - 0.06, 0.0))
		out.append(Vector2(minf(maxf(q.distance_to(t) - 0.045, 0.0), bq) * 100.0, b * 100.0))
	return out

## Distance (m) entre l'axe du buste (du bassin au cou) et le gréement : tube du wishbone des deux
## côtés et mât. remi 26 déc. : le corps ne doit jamais être collé au wishbone.
func _body_room() -> float:
	var sk: Skeleton3D = (w.rider as MeshyRider)._sk
	var a := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
	var b := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin
	var best := INF
	var se := w.rig.boom_end_s()
	var m0: Vector3 = w.rig.to_global(Vector3(0.0, 0.3, w.rig.mast_z(0.3)))
	var m1: Vector3 = w.rig.to_global(Vector3(0.0, 2.4, w.rig.mast_z(2.4)))
	# points le long du buste (deux segments presque parallèles : la fonction de Godot se trompe)
	for i in 7:
		var c := a.lerp(b, float(i) / 6.0)
		var d := c.distance_to(Geometry3D.get_closest_point_to_segment(c, m0, m1))
		if d < best:
			best = d
			_room_what = "mât, à %.0f %% du bassin vers la tête" % (100.0 * float(i) / 6.0)
		for sg: float in [-1.0, 1.0]:
			var p0: Vector3 = w.rig.boom_grip(0.0)
			for k in range(1, 25):
				var p1: Vector3 = w.rig.boom_grip(sg * se * float(k) / 24.0)
				d = c.distance_to(Geometry3D.get_closest_point_to_segment(c, p0, p1))
				if d < best:
					best = d
					_room_what = "wishbone à %.2f m de la tête, à %.0f %% du bassin vers la tête" % [se * float(k) / 24.0, 100.0 * float(i) / 6.0]
				p0 = p1
	return best

func _views(n: String) -> void:
	_sea.position.y = w.global_position.y - 0.05
	if _vues.has("pov"):
		m.camera.current = true
		await _save(n + "_pov")
	(w.rider as MeshyRider)._sk.set_bone_pose_scale((w.rider as MeshyRider)._idx["Head"], Vector3.ONE)
	_ext.current = true
	# caméras liées au cap de la planche (pas à sa gîte), dans l'axe : le rider reste visible des deux bords
	var c := w.global_position + Vector3(0.0, 1.05, 0.0)
	var f := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	if _vues.has("avant"):
		_ext.global_position = c + f * 5.2 + Vector3(0.0, 1.5, 0.0)
		_ext.look_at(c, Vector3.UP)
		await _save(n + "_avant")
	if _vues.has("arriere"):
		_ext.global_position = c - f * 4.8 + Vector3(0.0, 1.6, 0.0)
		_ext.look_at(c, Vector3.UP)
		await _save(n + "_arriere")
	# de côté : « ext » = côté où se tient le rider à l'entrée, « int » = côté intérieur du virage
	var rt := f.cross(Vector3.UP) * _side0
	if _vues.has("ext"):
		_ext.global_position = c + rt * 5.4 + Vector3(0.0, 0.9, 0.0) - f * 0.6
		_ext.look_at(c, Vector3.UP)
		await _save(n + "_ext")
	if _vues.has("int"):
		_ext.global_position = c - rt * 5.4 + Vector3(0.0, 0.9, 0.0) - f * 0.6
		_ext.look_at(c, Vector3.UP)
		await _save(n + "_int")
	# gros plan des mains et des poignets, du dessus, le rider en bas de l'image
	if _vues.has("mains"):
		var sk: Skeleton3D = (w.rider as MeshyRider)._sk
		var hl := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
		var hr := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand")).origin
		var hm := (hl + hr) * 0.5
		var hd := w.rider.head_global()
		var bk := hd - hm
		bk.y = 0.0
		bk = bk.normalized() if bk.length_squared() > 1e-4 else -f
		_ext.fov = 55.0
		_ext.global_position = hm + bk * 0.22 + Vector3(0.0, 0.6, 0.0)
		_ext.look_at(hm, -bk)
		await _save(n + "_mains")
		_ext.fov = 42.0
	if _vues.has("dessus"):
		_ext.global_position = c + Vector3(0.0, 5.6, 0.0) + f * 0.4
		_ext.look_at(c, f)
		await _save(n + "_dessus")

func _save(n: String) -> void:
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_img.path_join(n + ".jpg"), 0.9)
