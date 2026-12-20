extends Node
## Rendus de contrôle photoréalisme (conteneur) :
##   xvfb-run godot --path . --resolution 960x540 res://tools/pr_shots.tscn -- <dossier> [lvl=N] [storm] [noae] [wet] [moment=N]
## Vues : chase (planing), side, back (voile en contre-jour), far (côte). Écrit aussi ae.txt
## (exposition mesurée : luminance moyenne de l'image LDR) pour étalonner SkyEnv.AE_*.
var main: Node
var _t := 0.0
var _go := false
var _cam: Camera3D
var _out := "shots_pr"
var _lvl := 4
var _storm := false
var _noae := false
var _wet := false
var _moment := -1
var _cal := ""
const SHOTS := [[2.5, "chase"], [3.2, "side"], [3.9, "back"], [4.6, "far"], [5.3, "top"]]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("lvl="):
			_lvl = int(s.substr(4))
		elif s.begins_with("moment="):
			_moment = int(s.substr(7))
		elif s == "storm":
			_storm = true
		elif s == "noae":
			_noae = true
		elif s == "wet":
			_wet = true
		elif s == "aecal" or s == "exp2":
			_cal = s
		else:
			_out = s
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _snap(tag: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://" + _out)
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join("%s.png" % tag))
	# luminance moyenne (linéarisée) de l'image pour l'étalonnage de l'exposition auto
	var sum := 0.0
	var n := 0
	for y in range(0, img.get_height(), 6):
		for x in range(0, img.get_width(), 6):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * pow(c.r, 2.2) + 0.7152 * pow(c.g, 2.2) + 0.0722 * pow(c.b, 2.2)
			n += 1
	var f := FileAccess.open(dir.path_join("ae.txt"), FileAccess.READ_WRITE if FileAccess.file_exists(dir.path_join("ae.txt")) else FileAccess.WRITE)
	f.seek_end()
	f.store_line("%s lum=%.4f sun_e=%.2f brk=%.2f" % [tag, sum / maxf(n, 1.0), main.sky.sun.light_energy, main.sky.sun_break()])
	f.close()
	print("PR shot ", tag, " lum=", snappedf(sum / maxf(n, 1.0), 0.001))

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	var pl: Windsurfer = main.player
	if not _go:
		main.start_free(_lvl)
		if _moment >= 0:
			main.sky.set_moment(_moment)
		if _noae:
			Settings.q["auto_exposure"] = false
			main.sky.apply_settings()
		if _storm:
			main._set_storm(true)
		if _cal == "aecal":
			# étalonnage : multiplicateur = 1 / luminance moyenne mesurée (plage très large)
			var ca: CameraAttributesPractical = main.sky.cam_attr
			ca.auto_exposure_scale = 1.0
			ca.auto_exposure_min_sensitivity = 0.8
			ca.auto_exposure_max_sensitivity = 80000.0
			ca.auto_exposure_enabled = true
		elif _cal == "exp2":
			Settings.q["auto_exposure"] = false
			main.sky.apply_settings()
			var m: Dictionary = main.sky.mo.duplicate()
			m["exp"] = float(m["exp"]) * 2.0
			main.sky._apply_mo(m)
		_go = true
		return
	_t += delta
	if _t > 0.5 and _t - delta <= 0.5:
		pl.yaw = _yaw_for(110.0)
		pl.dbg_plane()
		if _wet:
			pl.rider.set_wet(1.0)
		_cam = Camera3D.new()
		_cam.fov = 60.0
		_cam.far = 4000.0
		add_child(_cam)
		_cam.current = true
		for c in main.get_children():
			if c is CanvasLayer and not String(c.name).to_lower().contains("post"):
				c.visible = false
		if main.menu:
			main.menu.visible = false
		if main.hud:
			main.hud.visible = false
	if _cam == null:
		return
	# garder le planing pendant toute la séquence
	if pl.state != Windsurfer.S.SAILING or pl.vh.length() < 6.0:
		pl.dbg_plane()
	var fw := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
	var rt := Vector3(cos(pl.yaw), 0, -sin(pl.yaw))
	var p: Vector3 = pl.global_position
	var mode := "chase"
	for s in SHOTS:
		if _t < s[0] + 0.05:
			mode = s[1]
			break
	match mode:
		"chase":
			_cam.global_position = p - fw * 6.5 + rt * 2.6 + Vector3(0, 2.3, 0)
			_cam.look_at(p + fw * 2.0 + Vector3(0, 0.6, 0))
		"side":
			_cam.global_position = p + rt * 6.0 - fw * 1.0 + Vector3(0, 1.4, 0)
			_cam.look_at(p + Vector3(0, 0.9, 0))
		"back":
			# côté sous le vent, vers le soleil si possible : voile en contre-jour
			var sd: Vector3 = main.sky.sun_dir()
			var h := Vector3(sd.x, 0, sd.z).normalized()
			_cam.global_position = p + h * 7.0 + Vector3(0, 1.6, 0)
			_cam.look_at(p + Vector3(0, 1.4, 0))
		"far":
			_cam.global_position = p - fw * 3.0 + Vector3(0, 3.0, 0)
			_cam.look_at(p + fw * 40.0 + Vector3(0, 4.0, 0))
		"top":
			_cam.global_position = p - fw * 5.0 + rt * 2.0 + Vector3(0, 6.0, 0)
			_cam.look_at(p - fw * 3.0)
	for s in SHOTS:
		if _t >= s[0] and _t - delta < s[0]:
			_snap(s[1])
	if _t > 5.6:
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
