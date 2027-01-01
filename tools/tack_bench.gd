extends "res://tools/cam_bench.gd"
## Banc du virement de bord, sans la carte (environ 10 s en mesures seules) :
##   godot --headless --path . res://tools/tack_bench.tscn --               mesures
##   xvfb-run godot --path . res://tools/tack_bench.tscn -- img=/dossier    + images (POV, avant, mains en gros plan, dessus)
## Options : foil, libre (corps détaché, F4 > CORPS), vent=20, bord=1|-1, pas=0.1 (écart entre images), film (images serrées)
## Mesures : face = angle entre le regard du corps et le mât (0 = il regarde le mât),
##   mât = distance du bassin à l'axe du mât, cam = angle caméra / mât, main = écart paume / tube.

var _img := ""
var _foil := false
var _board := ""   # planche= : slalom (par défaut), rocket, wave
var _free := false
var _step := 0.1
var _bords := [1.0, -1.0]
var _ext: Camera3D
var _sea: MeshInstance3D
var _film := false              # film : deux vues seulement (POV et avant), images serrées

func _ready() -> void:
	_kts = 18.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("img="):
			_img = a.substr(4)
			DirAccess.make_dir_recursive_absolute(_img)
		elif a == "foil":
			_foil = true
		elif a == "libre":
			_free = true
		elif a.begins_with("planche="):
			_board = a.substr(8)
		elif a.begins_with("vent="):
			_kts = float(a.substr(5))
		elif a.begins_with("bord="):
			_bords = [float(a.substr(5))]
		elif a == "film":
			_film = true
			_step = 0.02
		elif a.begins_with("pas="):
			_step = float(a.substr(4))
	_build()
	if _foil or _board != "":
		Settings.board_model = "foil" if _foil else _board
		w.apply_gear()
	if _img != "":
		_decor()
	for i in 5:
		await get_tree().process_frame
	for b: float in _bords:
		await _tack(b)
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

func _tack(side: float) -> void:
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(50.0 * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	m.camera.mode = 4
	m.camera.reset()
	for i in 60 * 8:
		_hold(50.0 * side)
		if _free:
			(w.rider as MeshyRider)._style = {"free_body": 1.0}
		_frame()
	fi.s.clear()
	var n0 := w.state_name()
	w._maneuver_pressed()
	print("BORD %+d  avant %s, après appui %s, %.1f nds, %.1f s" % [int(side), n0, w.state_name(), w.vh.length() * 1.944, w._tk_dur])
	var next := 0.0
	var prev := {}
	var worst := {"face": 0.0, "bassin m/s": 0.0, "corps deg/s": 0.0, "tete deg/s": 0.0, "cam deg/s": 0.0, "main cm": 0.0, "pied cm": 0.0, "cam mat": 0.0}
	var dmin := INF
	var crossed := 0
	for i in 60 * 7:
		if _free:
			(w.rider as MeshyRider)._style = {"free_body": 1.0}
		_frame()
		var tk := w.state_name() == "tack"
		var k := w._man_phase() if tk else 1.0 + float(i) / 60.0 / w._tk_dur - 1.0
		var hips := _bone("Hips")
		var chest := _bone("Spine")
		var head := _bone("Head")
		var inv := w.hull.global_transform.affine_inverse()
		var base := inv * w.rig.to_global(Vector3(0.0, 1.0, w.rig.mast_z(1.0)))
		var to := base - hips.origin
		to.y = 0.0
		var hf := _face(hips, "Hips")
		var cf := _face(chest, "Spine")
		var face := rad_to_deg(cf.angle_to(to.normalized()))
		var cb: Basis = inv.basis.orthonormalized() * m.camera.global_basis
		var cm := inv * w.rig.to_global(Vector3(0.0, 1.2, w.rig.mast_z(1.2))) - inv * m.camera.global_position
		var ca := rad_to_deg(Vector2(-cb.z.x, -cb.z.z).angle_to(Vector2(cm.x, cm.z)))
		# pied gauche à gauche du pied droit, vu du bassin
		var ft := _bone("LeftFoot").origin - _bone("RightFoot").origin
		if tk and ft.dot(hips.basis.orthonormalized() * (_restb("Hips").inverse() * Vector3.RIGHT)) < 0.0:
			crossed += 1
		var hd := _hand_gap()
		if not prev.is_empty() and i < int(w._tk_dur * 60.0) + 90:
			worst["main cm"] = maxf(worst["main cm"], hd)
		if not prev.is_empty() and i < int(w._tk_dur * 60.0) + 90:
			worst["bassin m/s"] = maxf(worst["bassin m/s"], hips.origin.distance_to(prev["p"]) * 60.0)
			worst["corps deg/s"] = maxf(worst["corps deg/s"], rad_to_deg(hf.angle_to(prev["h"])) * 60.0)
			worst["tete deg/s"] = maxf(worst["tete deg/s"], rad_to_deg(Quaternion(head.basis.orthonormalized()).angle_to(prev["t"])) * 60.0)
			worst["cam deg/s"] = maxf(worst["cam deg/s"], rad_to_deg(Quaternion(cb.orthonormalized()).angle_to(prev["c"])) * 60.0)
			if hips.origin.distance_to(prev["p"]) * 60.0 > 2.5:
				print("  à-coup du bassin à %.2f : %.1f m/s %s" % [float(i) / 60.0 / w._tk_dur, hips.origin.distance_to(prev["p"]) * 60.0, hips.origin - prev["p"]])
		prev = {"p": hips.origin, "h": hf, "t": Quaternion(head.basis.orthonormalized()), "c": Quaternion(cb.orthonormalized())}
		if tk:
			dmin = minf(dmin, Vector2(to.x, to.z).length())
			worst["pied cm"] = maxf(worst["pied cm"], (w.rider as MeshyRider).foot_error * 100.0)
			if k > 0.25 and k < 0.75:
				worst["face"] = maxf(worst["face"], face)
				worst["cam mat"] = maxf(worst["cam mat"], absf(ca))
		var gk := float(i) / 60.0 / w._tk_dur
		if gk >= next:
			next += _step
			print("  %.2f %-7s bord %+d | bassin %5.2f %5.2f %5.2f | mât %.2f | corps %4.0f° face %3.0f° | cam cap %4.0f° cam/mât %4.0f° | main %.1f pied %.0f cm" % [gk, w.state_name(), int(w.side),
				hips.origin.x, hips.origin.y, hips.origin.z, Vector2(to.x, to.z).length(), rad_to_deg(atan2(-cf.x, -cf.z)), face, rad_to_deg(atan2(cb.z.x, cb.z.z)), ca, hd, (w.rider as MeshyRider).foot_error * 100.0])
			if _img != "" and gk <= 1.21:
				await _views("%s%s_%03d" % ["tri" if side > 0.0 else "bab", "_libre" if _free else "", roundi(gk * 100.0)])
	var o := "BILAN bord %+d : bassin/mât mini %.2f m, pieds croisés %d images" % [int(side), dmin, crossed]
	for q: String in worst:
		o += ", %s %.1f" % [q, worst[q]]
	print(o)

## Écart le plus grand entre une paume et l'axe du tube du wishbone (cm).
func _hand_gap() -> float:
	var r := w.rider as MeshyRider
	var sk: Skeleton3D = r._sk
	var worst := 0.0
	for sd: String in ["Left", "Right"]:
		if r._air_hand > 0.0 and sd == ("Left" if w.side > 0.0 else "Right"):
			continue   # main au footstrap en saut
		if r._ge_hand > 0.0 and sd == r._back_sd():
			continue   # main arrière occupée par un geste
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

func _restb(n: String) -> Basis:
	var r := w.rider as MeshyRider
	return r._rest[r._idx[n]].basis.orthonormalized()

## Direction horizontale vers laquelle l'os regarde (le modèle au repos regarde +Z).
func _face(t: Transform3D, n: String) -> Vector3:
	var f := t.basis.orthonormalized() * (_restb(n).inverse() * Vector3.BACK)
	return Vector3(f.x, 0.0, f.z).normalized()

func _views(n: String) -> void:
	var hx := w.hull.global_transform
	_sea.position.y = hx.origin.y - 0.05
	m.camera.current = true
	await _save(n + "_pov")
	(w.rider as MeshyRider)._sk.set_bone_pose_scale((w.rider as MeshyRider)._idx["Head"], Vector3.ONE)
	_ext.current = true
	var c := hx * Vector3(0.0, 1.0, -0.1)
	var f := -hx.basis.z
	f.y = 0.0
	f = f.normalized()
	_ext.global_position = c + f * 3.6 + Vector3(0.0, 0.7, 0.0) + f.cross(Vector3.UP) * 1.6
	_ext.look_at(c, Vector3.UP)
	await _save(n + "_avant")
	# gros plan des mains : au-dessus de la tête du wishbone, du côté du rider
	var bh: Vector3 = w.rig._to_global_turn(w.rig.boom_point(0.04, 1.0)).lerp(w.rig._to_global_turn(w.rig.boom_point(0.04, -1.0)), 0.5)
	var rd := w.rider.head_global() - bh
	rd.y = 0.0
	rd = rd.normalized()
	_ext.fov = 50.0
	_ext.global_position = bh + rd * 0.55 + Vector3(0.0, 0.5, 0.0) + rd.cross(Vector3.UP) * 0.25
	_ext.look_at(bh - rd * 0.1, Vector3.UP)
	await _save(n + "_mains")
	_ext.fov = 42.0
	if _film:
		return
	_ext.global_position = c + Vector3(0.0, 4.6, 0.0) + f * 0.6
	_ext.look_at(c, f)
	await _save(n + "_dessus")

func _save(n: String) -> void:
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_img.path_join(n + ".jpg"), 0.9)
