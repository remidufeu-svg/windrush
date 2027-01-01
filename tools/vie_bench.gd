extends "res://tools/jump_pose_bench.gd"
## Banc des riders vivants en navigation (regard, tête, visage, corps), sans la carte :
##   godot --headless --path . res://tools/vie_bench.tscn -- bord=1          mesures sur 60 s
##   xvfb-run godot --path . res://tools/vie_bench.tscn -- img=/dossier film duree=8 pas=0.0667   images (visage, corps)
## Options : vent=, bord=, libre (planchiste joueur, sans style), vie=0 (curseur F4 head_life), duree=, graine=,
##   geste=visage|signe|etire|voile|... (joué au début), plan=visage|corps (film : un seul cadrage), virement (mesure le virement vu de l'extérieur).
## Mesures : tete = vitesse et accélération maxi de la tête dans le repère du buste, yeux, main = écart paume / tube.

var _dur := 60.0
var _life := 1.0
var _seed := 3
var _plan := ""
var _ia := true
var _ge := ""


func _ready() -> void:
	_kts = 22.0
	_step = 0.0667
	for a in OS.get_cmdline_user_args():
		if a.begins_with("duree="):
			_dur = float(a.substr(6))
		elif a.begins_with("vie="):
			_life = float(a.substr(4))
		elif a.begins_with("graine="):
			_seed = int(a.substr(7))
		elif a.begins_with("plan="):
			_plan = a.substr(5)
		elif a.begins_with("geste="):
			_ge = a.substr(6)
		elif a == "libre":
			_ia = false
	super()


func _tack(side: float) -> void:
	var r := w.rider as MeshyRider
	if _ext == null:
		_ext = Camera3D.new()
		add_child(_ext)
	m.camera.mode = 0
	Tuning.set_body_g("head_life", _life)
	r.hide_head = false
	if _ia:
		r.set_style({"leg_ext": 0.0})
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(95.0 * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	w._mood_rng.seed = _seed
	r._nl_rng.seed = _seed
	var f: Node = r.find_child("RiderFace", true, false)
	f.set_process(false)
	f._rng.seed = _seed
	_ext.current = true
	_ext.fov = 30.0
	for i in 60 * 14:
		_hold(95.0 * side)
		_cam(r, side, "visage")
		_frame()
		f._process(DT)
	var mx := {"tete deg/s": 0.0, "tete deg/s2": 0.0, "yeux": 0.0, "main cm": 0.0, "bassin m/s": 0.0, "tete/epaules": 0.0}
	var at := {}
	var q0 := Quaternion.IDENTITY
	var v0 := Vector3.INF
	var h0 := Vector3.INF
	var amp := [INF, -INF]
	var seen := {}
	var next := 0.0
	var ge := ""
	var sk := r._sk
	if "virement" in OS.get_cmdline_user_args():
		fi.s.clear()
		w._maneuver_pressed()
		_dur = 5.0
	if _ge != "":
		w.idle_gestures = false
		r.gesture_stop()
		r._ge = ""
		r.gesture(_ge)
	var us := 0
	for i in int(60.0 * _dur):
		var t := float(i) / 60.0
		if not "virement" in OS.get_cmdline_user_args():
			_hold(95.0 * side)
		_frame()
		_cam(r, w.side, _plan if _plan != "" else "visage")
		var u0 := Time.get_ticks_usec()
		f._process(DT)
		us += Time.get_ticks_usec() - u0
		if r.gesture_name() != ge:
			ge = r.gesture_name()
			if ge != "":
				print("  %.1f s geste %s" % [t, ge])
		var g := sk.get_bone_global_pose(r._idx["Head"])
		var q := Quaternion(g.basis.orthonormalized())
		var hp := _bone("Hips").origin
		if h0 != Vector3.INF:
			var dq := q * q0.inverse()
			var v := rad_to_deg(2.0) * Vector3(dq.x, dq.y, dq.z) * (1.0 if dq.w >= 0.0 else -1.0) * 60.0     # petits angles : get_angle() perd sa précision
			var now := {"tete deg/s": v.length(), "tete deg/s2": (v - v0).length() * 60.0 if v0 != Vector3.INF else 0.0, "yeux": rad_to_deg(f._eye.length()),
				"main cm": _hand_gap(), "bassin m/s": hp.distance_to(h0) * 60.0, "tete/epaules": absf(rad_to_deg(r.head_rel + f._hd.x))}
			for k: String in now:
				if now[k] > mx[k]:
					mx[k] = now[k]
					at[k] = t
			v0 = v
		q0 = q
		h0 = hp
		amp = [minf(amp[0], f._hd.x), maxf(amp[1], f._hd.x)]
		seen[f._look] = true
		if _img != "" and t >= next:
			next += _step
			_sea.position.y = w.water_h
			for p: String in ([_plan] if _plan != "" else ["visage", "corps"]):
				_cam(r, w.side, p)
				await _save("%s_%04d" % [p, roundi(t / _step)])
	var out := "BILAN bord %+d %s : regards %d, tête par-dessus %.0f à %.0f deg" % [int(side), w.state_name(), seen.size(), rad_to_deg(amp[0]), rad_to_deg(amp[1])]
	for k: String in mx:
		out += " | %s %.1f (%.2f s)" % [k, mx[k], at.get(k, 0.0)]
	print(out + " | calcul %.0f us par image" % (us / (60.0 * _dur)))


## Le rendu d'une image dure plus de 250 ms ici : sans ça, windsurfer.tick croit à un gros hoquet et remet ses vitesses à zéro.
func _frame() -> void:
	w._tick_us = Time.get_ticks_usec()
	super()


func _cam(r: MeshyRider, side: float, p: String) -> void:
	var hx := w.hull.global_transform
	var fw := Vector3(-hx.basis.z.x, 0.0, -hx.basis.z.z).normalized()
	var ww := fw.cross(Vector3.UP) * side
	var h := r._sk.global_transform * (_bone("Head") * Vector3(0.0, 0.1, 0.02))
	if p == "visage":
		_ext.fov = 7.5 if _ge == "" else 15.0
		_ext.global_position = h + fw * 2.5 + ww * 1.1 + Vector3(0.0, 0.1, 0.0)
		_ext.look_at(h + Vector3(0.0, 0.0 if _ge == "" else -0.1, 0.0), Vector3.UP)
	else:
		_ext.fov = 30.0
		var c := h - Vector3(0.0, 0.55, 0.0)
		_ext.global_position = c + fw * 3.4 + ww * 1.6 + Vector3(0.0, 0.5, 0.0)
		_ext.look_at(c, Vector3.UP)
