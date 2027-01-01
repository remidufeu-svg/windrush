extends "res://tools/jump_pose_bench.gd"
## Banc des gestes des adversaires (derrière, montre, harnais, eau), sans la carte :
##   godot --headless --path . res://tools/gestes_bench.tscn --            mesures
##   xvfb-run godot --path . res://tools/gestes_bench.tscn -- img=/dossier geste=montre
## Options : film (une vue, avec pas=0.0333), geste=, bord=1|-1, vent=, reglages=/chemin.json, coupe=1.2 (geste interrompu à cet instant), pas= (images)
## Mesures : main avant / tube (cm), vitesse maxi de la main libre, de la tête, du bassin, distance du poignet au
## buste, coude, bout des doigts par rapport à l'eau (cm, négatif = dedans).

var _only := ""
var _cut := -1.0


func _ready() -> void:
	_kts = 20.0
	_step = 0.25
	for a in OS.get_cmdline_user_args():
		if a.begins_with("geste="):
			_only = a.substr(6)
		elif a.begins_with("coupe="):
			_cut = float(a.substr(6))
		elif a.begins_with("reglages="):
			Tuning.ensure()
			Tuning.load_text(FileAccess.get_file_as_string(a.substr(9)))
	super()

func _tack(side: float) -> void:
	w.idle_gestures = false
	var r := w.rider as MeshyRider
	r.set_style({"leg_ext": 0.0})    # un style, même neutre, donne la posture des adversaires
	if r.watch_sd == "":
		r.set_watch("Left" if side > 0.0 else "Right")
	else:
		r.watch_sd = "Left" if side > 0.0 else "Right"
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(95.0 * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	for i in 60 * 14:
		_hold(95.0 * side)
		_frame()
	print("BORD %+d  %s %.1f nds planing %.2f crochet %s" % [int(side), w.state_name(), w.vh.length() * 1.944, w.planing, w.hooked])
	for g: String in MeshyRider.GEST_DUR:
		if _only == "" or g == _only:
			await _geste(g, side)

func _geste(g: String, side: float) -> void:
	var r := w.rider as MeshyRider
	var sd := r._back_sd()
	if not r.gesture(g):
		print("  refusé ", g)
		return
	var prev := {}
	var mx := {"main": 0.0, "tete": 0.0, "bassin": 0.0, "libre": 0.0, "acc": 0.0, "coude": 0.0}
	var at := {}
	var near := INF
	var dip := INF
	var touch := 0
	var next := 0.0
	for i in 60 * 7:
		var t := float(i) / 60.0
		if _cut > 0.0 and t >= _cut:
			r.gesture_stop()
		_hold(95.0 * side)
		if g == "eau":
			var hi := w.hull.global_transform.affine_inverse()
			r.ge_plane = Plane((hi.basis * Vector3.UP).normalized(), hi * Vector3(w.global_position.x, w.water_h, w.global_position.z))
			w.ai_sail_off = r.ge_sail()
		_frame()
		var h := _bone(sd + "Hand")
		var el := _bone(sd + "ForeArm").origin
		var hd := Quaternion(_bone("Head").basis.orthonormalized())
		var hp := _bone("Hips").origin
		var now := {"h": h.origin, "e": el, "t": hd, "p": hp, "q": Quaternion(h.basis.orthonormalized())}
		if not prev.is_empty():
			var v := {"libre": h.origin.distance_to(prev["h"]) * 60.0, "tete": rad_to_deg(hd.angle_to(prev["t"])) * 60.0, "bassin": hp.distance_to(prev["p"]) * 60.0,
				"main": _hand_gap(), "coude": el.distance_to(prev["e"]) * 60.0, "acc": rad_to_deg((now["q"] as Quaternion).angle_to(prev["q"])) * 60.0}
			for q: String in v:
				if v[q] > mx[q]:
					mx[q] = v[q]
					at[q] = t
		prev = now
		if r._ge_hand > 0.5:
			near = minf(near, Geometry3D.get_closest_point_to_segment(h.origin, hp, _bone("neck").origin).distance_to(h.origin))
			if g == "eau":
				dip = minf(dip, r.ge_plane.distance_to(r.ge_tip) * 100.0)
				touch += 1 if r.ge_touch else 0
		if t >= next:
			next += _step
			if _img != "" and r.gesture_name() != "":
				await _vue("%s_%s_%03d" % [g, "tri" if side > 0.0 else "bab", roundi(t * 100.0)])
		if r.gesture_name() == "" and t > 0.5 and t > float(r.GEST_DUR[g]) + 0.5:
			break
	print("  %-9s main avant %.1f cm (%.2f s) | libre %.1f m/s (%.2f) tourne %.0f deg/s (%.2f) coude %.1f m/s (%.2f) | tête %.0f deg/s | bassin %.2f m/s | poignet / buste mini %.0f cm%s" % [g, mx["main"], at.get("main", 0.0),
		mx["libre"], at.get("libre", 0.0), mx["acc"], at.get("acc", 0.0), mx["coude"], at.get("coude", 0.0), mx["tete"], mx["bassin"], near * 100.0, (" | doigts %.0f cm, dans l'eau %.1f s" % [dip, touch / 60.0]) if g == "eau" else ""])
	for i in 60:
		_hold(95.0 * side)
		_frame()

func _vue(n: String) -> void:
	var hx := w.hull.global_transform
	_sea.position.y = w.water_h
	_ext.current = true
	_ext.fov = 38.0
	var c := hx * Vector3(w.side * 0.9, 0.75, 0.2)
	if _film:     # film : une seule vue, pour juger le mouvement (pas=0.0333)
		var ff := Vector3(-hx.basis.z.x, 0.0, -hx.basis.z.z).normalized()
		_ext.fov = 36.0
		_ext.global_position = c + ff * 3.1 + ff.cross(Vector3.UP) * w.side * 0.9 + Vector3(0.0, 0.75, 0.0)
		_ext.look_at(c + Vector3(0.0, 0.1, 0.0), Vector3.UP)
		await _save(n)
		return
	var f := -hx.basis.z
	f.y = 0.0
	f = f.normalized()
	var ww := f.cross(Vector3.UP) * w.side
	_ext.global_position = c + f * 2.4 + ww * 2.6 + Vector3(0.0, 0.5, 0.0)
	_ext.look_at(c, Vector3.UP)
	await _save(n + "_a")
	_ext.global_position = c - f * 2.6 + ww * 2.2 + Vector3(0.0, 0.5, 0.0)
	_ext.look_at(c, Vector3.UP)
	await _save(n + "_b")
	if "pres" in OS.get_cmdline_user_args():
		var hd := (w.rider as MeshyRider)._sk.global_transform * _bone("Spine").origin
		_ext.fov = 30.0
		_ext.global_position = hd + f * 1.9 - ww * 0.5 + Vector3(0.0, 0.5, 0.0)
		_ext.look_at(hd - Vector3(0.0, 0.12, 0.0), Vector3.UP)
		await _save(n + "_c")
