extends "res://tools/jump_pose_bench.gd"
## Banc de la posture à l'arrêt et du passage arrêt <-> planing, sans la carte :
##   godot --headless --path . res://tools/stand_bench.tscn --               mesures
##   xvfb-run godot --path . res://tools/stand_bench.tscn -- img=/dossier    + images (travers, arrière, dessus)
## Options : foil, libre, vent=, bord=, pas= (écart entre images pendant le passage, s),
##   reglages=/chemin.json (réglages F4 à essayer, rien n'est enregistré), trace (distance buste - wishbone au fil du temps)
## Mesures : celles du banc de saut, plus strap = du pied (talon - orteils) au strap le plus proche (cm),
##   buste-wishbone = de l'axe du tube à la colonne ou à la tête (cm), bras = extension du bras le plus plié.

var _side := 1.0
var _p0 := {}
var _max := {}
var _trace := false
var _geo := false

func _ready() -> void:
	_step = 0.25
	for a in OS.get_cmdline_user_args():
		if a == "trace":
			_trace = true
		if a == "geo":
			_trace = true
			_geo = true
		if a.begins_with("reglages="):
			Tuning.ensure()
			Tuning.load_text(FileAccess.get_file_as_string(a.substr(9)))
	super()

func _tack(side: float) -> void:
	_side = side
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(95.0 * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	print("BORD %+d" % int(side))
	await _phase("arret", 4.0, "choquer")
	await _shot_line("arret", 0.0)
	await _phase("borde", 1.2, "border")
	await _shot_line("borde", 0.0)
	await _phase("depart", 22.0, "border", true)
	await _shot_line("planing", 0.0)
	await _phase("freine", 14.0, "choquer", true)
	await _shot_line("fin", 0.0)

func _sk_now() -> float:
	var v: Variant = w.get("_step_k")
	return float(v) if v != null else w.in_straps * smoothstep(2.5, 5.0, w.vh.length())

## Fait tourner le jeu ; film = images pendant que les pieds bougent, arrêt 2,5 s après.
func _phase(n: String, dur: float, act: String, film: bool = false) -> void:
	_max = {}
	_p0 = {}
	var k0 := _sk_now()
	var t0 := -1.0
	var tdone := -1.0
	var next := 0.0
	for i in int(dur * 60.0):
		if act == "border":
			_hold(95.0 * _side)
		else:
			fi.s = {"deborder": 1.0}
		_free_on()
		_frame()
		var t := float(i) / 60.0
		_measure(n, t)
		var k := _sk_now()
		if film:
			if t0 < 0.0 and absf(k - k0) > 0.01:
				t0 = t
			if t0 >= 0.0 and tdone < 0.0 and t - t0 >= next:
				next += _step
				await _shot_line(n, t - t0)
			if tdone < 0.0 and absf(k - k0) > 0.995:
				tdone = t
			if tdone >= 0.0 and t - tdone > 2.5:
				break
	var o := "  BILAN %-7s pieds %s :" % [n, ("en %.1f s" % (tdone - t0)) if tdone >= 0.0 else "immobiles"]
	for q: String in _max:
		o += " %s %.1f (à %.1f)" % [q, _max[q][0], _max[q][1]]
	print(o)

func _measure(n: String, t: float) -> void:
	var hp := _bone("Hips")
	var ch := _bone("Spine")
	var cur := {"bassin": hp.origin, "tete": _bone("Head").origin, "pied_g": _bone("LeftFoot").origin, "pied_d": _bone("RightFoot").origin}
	var v := {}
	for q: String in cur:
		if _p0.has(q):
			v[q] = (cur[q] - _p0[q]) * 60.0
			_top(q + " m/s", (v[q] as Vector3).length(), t)
			if q == "bassin" and (v[q] as Vector3).length() > 2.5 and t > 0.1:
				var r := w.rider as MeshyRider
				print("  à-coup %s à %.2f : %s cm, debout %.2f, planing %.2f, pas %.2f" % [n, t, ((cur[q] - _p0[q]) * 100.0).snapped(Vector3.ONE * 0.1), r.get("_st_k") if r.get("_st_k") != null else 0.0, r._tk, _sk_now()])
			if _p0.has("v") and (_p0["v"] as Dictionary).has(q) and not q.begins_with("pied"):
				_top(q + " m/s2", ((v[q] - _p0["v"][q]) * 60.0 as Vector3).length(), t)
	if _p0.has("c"):
		_top("buste deg/s", rad_to_deg(Quaternion(ch.basis.orthonormalized()).angle_to(_p0["c"])) * 60.0, t)
	_top("main cm", _hand_gap(), t)
	_top("pied cm", (w.rider as MeshyRider).foot_error * 100.0, t)
	var wg := _wish_gap()
	_low("buste-wishbone cm", wg[0], t)
	_low("bras", wg[1], t)
	if _trace and int(round(t * 60.0)) % 9 == 0:
		print("    %-7s %5.2f borde %.2f voile %4.0f debout %.2f planing %.2f | buste-wishbone %3.0f (os %s) bras %.2f %.2f" % [n, t, w.sheet, rad_to_deg(w.rig.rotation.y), (w.rider as MeshyRider)._st_k, (w.rider as MeshyRider)._tk, wg[0], wg[2], wg[3], wg[4]])
		if _geo:
			var g := "      "
			for q: String in ["Hips", "LeftArm", "RightArm", "LeftHand", "RightHand", "LeftFoot", "RightFoot", "Head"]:
				var o := _bone(q).origin * 100.0
				g += " %s %.0f %.0f %.0f |" % [q, o.x * _side, o.y, o.z]
			var r := w.rider as MeshyRider
			print(g, " prises %s %s | appris r %.2f z %.2f, recul %s, voile %s m/s, cap %.0f mer %.2f" % [(r._fh * 100.0).round(), (r._bh * 100.0).round(), r._st_r, r._st_z, (r._gap * 100.0).round(), (r._st_wv * 100.0).round() * 0.01, rad_to_deg(w.yaw), w.water_h])
	cur["v"] = v
	cur["c"] = Quaternion(ch.basis.orthonormalized())
	_p0 = cur

func _low(q: String, x: float, t: float) -> void:
	q += " mini"
	if not _max.has(q) or x < _max[q][0]:
		_max[q] = [x, t]

## [distance mini axe du tube - colonne et tête (cm), extension mini des bras, os le plus proche, bras g, bras d]
func _wish_gap() -> Array:
	var r := w.rider as MeshyRider
	var ab := r._bh - r._fh
	var a := r._fh - ab * 0.5
	var b := r._bh + ab * 0.5
	var best := INF
	var who := ""
	for n: String in ["Hips", "Spine02", "Spine01", "Spine", "neck", "Head"]:
		if not r._idx.has(n):
			continue
		var p := _bone(n).origin
		var d := p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)) * 100.0
		if d < best:
			best = d
			who = n
	var e: Array = _pose()["bras"]
	return [best, minf(e[0], e[1]), who, e[0], e[1]]

func _top(q: String, x: float, t: float) -> void:
	if not _max.has(q) or x > _max[q][0]:
		_max[q] = [x, t]

## Distance à plat entre le pied (talon -> bout) et le centre du strap le plus proche (cm).
func _strap_gap(sd: String) -> float:
	var a := _bone(sd + "Foot").origin
	var b := _bone(sd + "ToeBase").origin
	var f := Vector2(b.x - a.x, b.z - a.z).normalized()
	var p := Vector2(a.x, a.z)
	var best := INF
	Gear.use_shape(w._shape_model, w.board_vol)
	for st: Vector3 in [Gear.strap_front(), Gear.strap_back()]:
		for sg: float in [1.0, -1.0]:
			var c := Vector2(st.x * sg, st.z)
			best = minf(best, c.distance_to(Geometry2D.get_closest_point_to_segment(c, p - f * 0.05, p + f * 0.2)))
	return best * 100.0

func _shot_line(n: String, t: float) -> void:
	_line(n, t)
	print("        %.1f nds, bordé %.2f, planing %.2f, straps %.2f | strap g %.0f d %.0f | bassin/verticale %.0f" % [w.vh.length() * 1.944, w.sheet, w.planing, _sk_now(), _strap_gap("Left"), _strap_gap("Right"),
		rad_to_deg((_bone("Hips").origin - (_bone("LeftFoot").origin + _bone("RightFoot").origin) * 0.5).angle_to(Vector3.UP))])
	if _img != "":
		await _views("%s%s_%s_%03d" % ["tri" if _side > 0.0 else "bab", "_libre" if _free else "", n, roundi(t * 100.0)])

func _views(n: String) -> void:
	await super(n)
	var hx := w.hull.global_transform
	var f := -hx.basis.z
	f.y = 0.0
	f = f.normalized()
	var c := hx * Vector3(w.side * 0.1, 0.8, 0.3)
	_ext.global_position = c + Vector3(0.0, 2.6, 0.0) - f * 1.2 + f.cross(Vector3.UP) * w.side * 1.4
	_ext.look_at(c, Vector3.UP)
	await _save(n + "_dessus")
