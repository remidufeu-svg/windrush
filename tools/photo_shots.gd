extends Node
## Test du mode photo (conteneur) : godot --path . res://tools/photo_shots.tscn
## Lance le mode libre, ouvre le mode photo, change l'heure, la mise au point et les filtres, capture.
var main: Node
var _t := 0.0
var _step := 0
var _tod0 := 0.0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join("photo_%s.png" % n))
	print("SHOT ", n, " fps=", Engine.get_frames_per_second())

func _frame_rider(ph: PhotoMode, dist: float, side: float) -> void:
	var head: Vector3 = main.player.rider.head_global()
	var r := Vector3(cos(main.player.yaw), 0, -sin(main.player.yaw)) * side
	ph._pos = head + r * dist + Vector3(0, 0.3, 0)
	var f := (head - ph._pos).normalized()
	ph._yaw = atan2(-f.x, -f.z)
	ph._pitch = asin(f.y)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	var ph: PhotoMode = main.photo
	if _step < 0:
		return
	match _step:
		0:
			main.start_free()
			_step = 1
			_t = 0.0
		1:
			if _t > 4.0:
				_tod0 = main.sky.get_time_of_day()
				main._open_photo(false)
				_step = 2
				_t = 0.0
		2:
			if _t > 1.5:
				_frame_rider(ph, 7.0, 1.0)
				ph._v["aperture"] = 1
				ph._v["focal"] = 50.0
				_step = 3
				_t = 0.0
		3:
			if _t > 0.6:
				_step = -1
				await _shot("1_16h_planchiste_f2")
				ph._set_time(7.0)
				ph._v["filter"] = 1
				ph._v["grain"] = 0.3
				_step = 4
				_t = 0.0
		4:
			if _t > 0.6:
				_step = -1
				await _shot("2_lever_chaud")
				ph._set_time(20.0)
				ph._v["filter"] = 5
				ph._v["grain"] = 0.2
				_frame_rider(ph, 9.0, -1.0)
				_step = 5
				_t = 0.0
		5:
			if _t > 0.6:
				_step = -1
				await _shot("3_coucher_cinema")
				ph._set_time(13.0)
				ph._v["filter"] = 6
				ph._v["grain"] = 0.45
				ph._v["af"] = PhotoMode.AF_CENTER
				ph._v["aperture"] = 0
				ph._pitch -= 0.25
				_step = 6
				_t = 0.0
		6:
			if _t > 0.8:
				_step = -1
				print("centre af tgt=", ph._focus_tgt, " m=", ph._focus_m)
				await _shot("4_midi_nb_af_centre")
				ph._set_time(5.6)
				ph._v["filter"] = 3
				ph._v["grain"] = 0.4
				ph._v["af"] = PhotoMode.AF_RIDER
				ph._v["aperture"] = 2
				_frame_rider(ph, 12.0, 1.0)
				_step = 7
				_t = 0.0
		7:
			if _t > 0.8:
				_step = -1
				await _shot("5_heure_bleue_delave")
				ph.close()
				await get_tree().create_timer(1.5).timeout
				print("apres fermeture active=", ph.active, " tod=", main.sky.get_time_of_day(), " tod0=", _tod0, " film=", ph._film.visible, " hud=", main.hud.visible, " attr=", main.camera.attributes)
				_step = 8
				_t = 0.0
		8:
			if _t > 1.0:
				_step = -1
				await _shot("6_reprise")
				get_tree().quit()
