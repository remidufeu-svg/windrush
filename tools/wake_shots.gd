extends Node
## Sillages (test conteneur) : saut du joueur (trace coupée en vol, reprise à la réception)
## et sillage d'une IA à côté (même forme que celui du joueur).
##   xvfb-run godot --fixed-fps 30 --path . --resolution 960x540 res://tools/wake_shots.tscn
var main: Node
var _t := 0.0
var _go := false
var _cam: Camera3D
var _shot := 0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	var pl: Windsurfer = main.player
	if not _go:
		main.start_free(3)
		_go = true
		return
	_t += delta
	if _t > 1.0 and _t - delta <= 1.0:
		pl.yaw = _yaw_for(110.0)
		pl.dbg_plane()
		_cam = Camera3D.new()
		_cam.fov = 55.0
		add_child(_cam)
		_cam.current = true
		for c in main.get_children():
			if c is CanvasLayer:
				c.visible = false
	if _t > 1.2 and _t - delta <= 1.2 and main.crowd != null and main.crowd._active > 0:
		var fw := Vector2(-sin(pl.yaw), -cos(pl.yaw))
		var c: AiCrowd = main.crowd
		c._spawn(0, Vector2(pl.pos.x, pl.pos.z) + Vector2(-fw.y, fw.x) * 16.0 + fw * 4.0, fw)
		var a: Windsurfer = c.riders[0]
		a.dbg_plane()
	if _t > 4.0 and _t - delta <= 4.0:
		pl._take_off()
		pl.vy = 5.5
		print("WAKE take off at ", pl.pos)
	if _cam != null:
		var fw3 := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		var rt3 := Vector3(cos(pl.yaw), 0, -sin(pl.yaw))
		var mid := pl.global_position - fw3 * 10.0 + rt3 * 8.0
		_cam.global_position = mid + Vector3(0, 38.0, 0) - fw3 * 0.5
		_cam.look_at(mid, fw3)
	if int(_t * 2.0) != int((_t - delta) * 2.0):
		print("WAKE t=", snappedf(_t, 0.1), " ", pl.state_name(), " v=", snappedf(pl.vh.length(), 0.1))
	for st in [6.2, 7.2]:
		if _t >= st and _t - delta < st:
			var img := get_viewport().get_texture().get_image()
			var dir := ProjectSettings.globalize_path("res://shots_wake")
			DirAccess.make_dir_recursive_absolute(dir)
			img.save_png(dir.path_join("wake_%d.png" % _shot))
			var neg := 0
			for e in pl.wake.pts:
				if e[2] < 0.0:
					neg += 1
			print("WAKE shot ", _shot, " t=", _t, " state=", pl.state_name(), " pts=", pl.wake.pts.size(), " gaps=", neg, " ai_state=", main.crowd.riders[0].state_name() if main.crowd._active > 0 else "-")
			_shot += 1
	if _t > 7.4:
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
