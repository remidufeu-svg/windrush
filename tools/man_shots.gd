extends Node
## Captures des manœuvres (test conteneur) : godot --path . res://tools/man_shots.tscn -- man=jibe|tack|water|lay
var main: Node
var _t := 0.0
var _go := false
var _kind := "jibe"
var _shots := []
var _i := 0
var _cam: Camera3D
var _fix_set := false
var _fix_pos := Vector3.ZERO
var _fix_at := Vector3.ZERO

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("man="):
			_kind = a.substr(4)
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
		main.start_race()
		main.camera.mode = 2
		_go = true
		_t = 0.0
		return
	_t += delta
	if _t > 1.0 and _t - delta <= 1.0:
		pl.dbg_teleport(pl.pos)
		if _kind != "photo":
			_cam = Camera3D.new()
			_cam.fov = 45.0
			add_child(_cam)
			_cam.current = true
		match _kind:
			"tack":
				pl.yaw = _yaw_for(60.0)
				pl.dbg_plane()
				pl.vf = 6.0
				pl.planing = 0.0
				_shots = [2.1, 2.5, 2.9, 3.3, 3.7, 4.1, 4.5]
			"jibe", "lay":
				pl.yaw = _yaw_for(120.0)
				pl.dbg_plane()
				_shots = [2.2, 2.6, 3.0, 3.3, 3.6, 3.9, 4.3]
			"photo":
				main.weather.set_level(3)
				pl.yaw = _yaw_for(105.0)
				pl.dbg_plane()
				_cam = main.camera
				_cam.set_process(false)
				_cam.set_physics_process(false)
				_cam.fov = 50.0
				process_priority = 100
				_shots = [4.0, 4.6, 5.2]
				for c in main.get_children():
					if c is CanvasLayer:
						c.visible = false
			"water":
				pl.yaw = _yaw_for(100.0)
				pl._fall("back", "test")
				_shots = [3.0, 4.0, 5.0, 6.0, 7.5, 9.0]
	if _cam != null and _kind != "photo" and _fix_set:
		_cam.global_position = _fix_pos + (pl.global_position - _fix_at) * 0.85
		_cam.look_at(pl.global_position + Vector3(0, 1.0, 0), Vector3.UP)
	elif _cam != null and _kind == "photo":
		var fw := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		var rt := Vector3(cos(pl.yaw), 0, -sin(pl.yaw))
		var tgt := pl.global_position + Vector3(0, 1.15, 0) + fw * 0.2
		_cam.global_position = pl.global_position + fw * 4.6 + rt * pl.side * 1.5 + Vector3(0, 0.55, 0)
		_cam.look_at(tgt, Vector3.UP)
		# rider dans le tiers gauche : on tourne un peu la vue vers la droite
		_cam.rotate_object_local(Vector3.UP, -0.2)
	if _cam != null and not _fix_set and _t > 1.05:
		var fw0 := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		var rt0 := Vector3(cos(pl.yaw), 0, -sin(pl.yaw))
		_fix_at = pl.global_position
		_fix_pos = pl.global_position + fw0 * 3.0 + rt0 * pl.side * 7.0 + Vector3(0, 2.2, 0)
		_fix_set = true
	if _t > 2.0 and _t - delta <= 2.0 and _kind != "water" and _kind != "photo" and _kind != "lay":
		pl._maneuver_pressed()
	if _kind == "lay" and _t > 2.0:
		Input.action_press("manoeuvre")
	if _kind == "water" and _t > 6.2:
		Input.action_press("border")
	if _i < _shots.size() and _t >= _shots[_i]:
		var img := get_viewport().get_texture().get_image()
		var dir := ProjectSettings.globalize_path("res://shots")
		DirAccess.make_dir_recursive_absolute(dir)
		img.save_png(dir.path_join("man_%s_%d.png" % [_kind, _i]))
		print("MAN ", _kind, " ", _i, " state=", pl.state_name(), " twa=", rad_to_deg(pl.twa), " side=", pl.side, " flip=", pl.flip_anim, " lay=", pl._lay, " clear=", pl.rig_clear, " ws=", pl._ws_k() if pl.state == Windsurfer.S.WATERSTART else -1.0)
		_i += 1
		if _i >= _shots.size():
			get_tree().quit()
