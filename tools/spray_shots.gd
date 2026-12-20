extends Node
## Embruns et sillage (test conteneur) : planing, saut, réception, reprise du sillage.
##   xvfb-run godot --fixed-fps 30 --path . --resolution 960x540 res://tools/spray_shots.tscn -- <dossier>
var main: Node
var _t := 0.0
var _go := false
var _cam: Camera3D
var _out := "shots_spray"
var _land_t := -1.0
const SHOTS := [[1.6, "front_l"], [2.1, "front_r"], [2.6, "chase"], [3.35, "air"], [3.6, "air_side"]]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		_out = a
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _snap(tag: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://" + _out)
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join("%s.png" % tag))
	var pl: Windsurfer = main.player
	var neg := 0
	for e in pl.wake.pts:
		if e[2] < 0.0:
			neg += 1
	print("SPRAY shot ", tag, " t=", snappedf(_t, 0.01), " ", pl.state_name(), " v=", snappedf(pl.vh.length(), 0.1), " wake pts=", pl.wake.pts.size(), " gaps=", neg)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	var pl: Windsurfer = main.player
	if not _go:
		main.start_free(5)
		_go = true
		return
	_t += delta
	if _t > 0.5 and _t - delta <= 0.5:
		pl.yaw = _yaw_for(115.0)
		pl.dbg_plane()
		_cam = Camera3D.new()
		_cam.fov = 60.0
		add_child(_cam)
		_cam.current = true
		for c in main.get_children():
			if c is CanvasLayer:
				c.visible = false
		if main.crowd != null:
			main.crowd.visible = false
	if _t > 3.0 and _t - delta <= 3.0:
		pl._take_off()
		pl.vy = 5.0
	if _land_t < 0.0 and _t > 3.2 and pl.state != Windsurfer.S.AIR:
		_land_t = _t
		print("SPRAY landed t=", _t)
	if _cam == null:
		return
	var fw := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
	var rt := Vector3(cos(pl.yaw), 0, -sin(pl.yaw))
	var p: Vector3 = pl.global_position
	var mode := "chase"
	for s in SHOTS:
		if _t < s[0] + 0.05:
			mode = s[1]
			break
	if _land_t > 0.0:
		var lt := _t - _land_t
		mode = "land" if lt < 0.7 else "top"
		for st in [[0.12, "land_a"], [0.35, "land_b"], [0.6, "land_c"], [1.3, "wake_a"], [2.2, "wake_b"]]:
			if lt >= st[0] and lt - delta < st[0]:
				_snap(st[1])
		if lt > 2.3:
			get_tree().quit()
	else:
		for s in SHOTS:
			if _t >= s[0] and _t - delta < s[0]:
				_snap(s[1])
	match mode:
		"front_l", "front_r":
			var sd := -1.0 if mode == "front_l" else 1.0
			_cam.global_position = p + fw * 5.5 + rt * 2.5 * sd + Vector3(0, 1.8, 0)
			_cam.look_at(p - fw * 2.0 + Vector3(0, 0.6, 0))
		"chase", "air":
			_cam.global_position = p - fw * 6.5 + rt * 2.6 + Vector3(0, 2.3, 0)
			_cam.look_at(p + fw * 2.0 + Vector3(0, 0.6, 0))
		"air_side", "land":
			_cam.global_position = p + rt * 7.5 - fw * 1.5 + Vector3(0, 1.6, 0)
			_cam.look_at(p + Vector3(0, 0.5, 0))
		"top":
			_cam.global_position = p - fw * 7.0 + rt * 3.0 + Vector3(0, 9.0, 0)
			_cam.look_at(p - fw * 6.0)
	if _t > 12.0:
		get_tree().quit()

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
