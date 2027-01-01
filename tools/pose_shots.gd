extends Node
## Captures de la posture au planing (conteneur) : -- spd=fast|mid
var main: Node
var _t := 0.0
var _go := false
var _cam: Camera3D
var _i := 0
var _views := ["back", "side", "front", "feet", "top"]
var _lvl := 3
var _pilot: AiPilot
var _t0 := 7.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("lvl="):
			_lvl = int(a.substr(4))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _yaw_for(twa_deg: float) -> float:
	var pl: Windsurfer = main.player
	var w: Vector2 = main.wind.at(pl.pos.x, pl.pos.z)
	var from_t := -Vector3(w.x, 0, w.y).normalized()
	var best := 0.0
	var be := 1e9
	for i in 720:
		var y := float(i) * TAU / 720.0
		var fwd := Vector3(-sin(y), 0, -cos(y))
		var right := Vector3(cos(y), 0, -sin(y))
		var t := rad_to_deg(atan2(from_t.dot(right), from_t.dot(fwd)))
		if absf(t - twa_deg) < be:
			be = absf(t - twa_deg)
			best = y
	return best

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	var pl: Windsurfer = main.player
	if not _go:
		main.start_free(_lvl)
		_go = true
		_t = 0.0
		return
	_t += delta
	if _t > 1.0 and _t - delta <= 1.0:
		pl.dbg_teleport(pl.pos)
		pl.yaw = _yaw_for(100.0)
		pl.dbg_plane()
		_pilot = AiPilot.new()
		_pilot.setup(pl, main, 7)
		_pilot.style = "speed"
		_pilot.skill = 1.0
		_pilot.configure()
		_pilot.jump_rate = 0.0
		_pilot._pu_rest = 1e9
		var fw0 := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		_pilot.set_goal(Vector2(pl.pos.x, pl.pos.z) + Vector2(fw0.x, fw0.z) * 3000.0)
		pl.ai = _pilot
		_cam = Camera3D.new()
		_cam.fov = 40.0
		add_child(_cam)
		_cam.current = true
		for c in main.get_children():
			if c is CanvasLayer:
				c.visible = false
	if _pilot != null:
		_pilot.update(delta)
	if _cam == null:
		return
	var hb: Basis = pl.hull.global_transform.basis
	var ho: Vector3 = pl.hull.global_position
	var fw := -hb.z.normalized()
	var ww := hb.x.normalized() * pl.side
	var up := Vector3.UP
	var v: String = _views[mini(_i, _views.size() - 1)]
	var tgt := ho + up * 0.8
	match v:
		"back": _cam.global_position = ho - fw * 4.5 + ww * 0.8 + up * 1.2
		"side": _cam.global_position = ho + ww * 4.5 + fw * 0.3 + up * 1.0
		"front": _cam.global_position = ho + fw * 3.5 + ww * 2.5 + up * 1.3
		"feet":
			_cam.global_position = ho + ww * 1.6 - fw * 0.1 + up * 0.35
			tgt = ho + up * 0.15 - fw * 0.5
		"top": _cam.global_position = ho + ww * 2.0 - fw * 1.5 + up * 2.6
	_cam.look_at(tgt, Vector3.UP)
	if _t > _t0 + 0.4 * _i:
		var img := get_viewport().get_texture().get_image()
		var dir := ProjectSettings.globalize_path("res://shots")
		DirAccess.make_dir_recursive_absolute(dir)
		img.save_png(dir.path_join("pose_%d_%s.png" % [_lvl, v]))
		var r = pl.rider
		print("POSE ", v, " v=", pl.vh.length(), " planing=", pl.planing, " lean=", pl.lean, " seat=", pl._seat, " hang=", pl._speed_hang, " hooked=", pl.hooked, " foot_err=", r.foot_error, " reach_err=", r.reach_error, " hip_out=", r._hip_out)
		var g: Array = r._g
		var ix: Dictionary = r._idx
		var hk: Vector3 = g[ix["Hips"]] * (r._rest[ix["Hips"]].affine_inverse() * r._hook_rest)
		print("  side=", r._side, " hips=", g[ix["Hips"]].origin, " head=", g[ix["Head"]].origin, " hook=", hk, " ha=", r._ha, " hb=", r._hb)
		print("  Lfoot=", g[ix["LeftFoot"]].origin, " Rfoot=", g[ix["RightFoot"]].origin, " Lknee=", g[ix["LeftLeg"]].origin, " Rknee=", g[ix["RightLeg"]].origin)
		print("  Lhand=", g[ix["LeftHand"]].origin, " Rhand=", g[ix["RightHand"]].origin, " Lsh=", g[ix["LeftArm"]].origin, " Rsh=", g[ix["RightArm"]].origin)
		print("  restFootY=", r._rp("LeftFoot").y, " restToeY=", r._rp("LeftToeBase").y, " toeEnd=", r._rp("LeftToe_end"))
		_i += 1
		if _i >= _views.size():
			get_tree().quit()
