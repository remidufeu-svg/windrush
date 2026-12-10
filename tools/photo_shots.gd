extends Node
## Test du mode photo (conteneur) : godot --path . res://tools/photo_shots.tscn
## Lance le mode libre, ouvre le mode photo, déplace la caméra, change les réglages et capture.
var main: Node
var _t := 0.0
var _step := 0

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
				_step = -1
				await _shot("0_jeu")
				var ev := InputEventKey.new()
				ev.physical_keycode = KEY_P
				ev.pressed = true
				Input.parse_input_event(ev)
				_step = 2
				_t = 0.0
		2:
			if _t > 0.5:
				print("photo active=", ph.active, " paused=", main.paused, " hud=", main.hud.visible)
				_step = -1
				await _shot("1_ouvert")
				_step = 3
				_t = 0.0
		3:
			# recule et monte un peu : touches maintenues
			if _t > 1.0:
				# cadrage de côté sur le planchiste, 50 mm f/2
				var head: Vector3 = main.player.rider.head_global()
				var r := Vector3(cos(main.player.yaw), 0, -sin(main.player.yaw))
				ph._pos = head + r * 7.0 + Vector3(0, 0.3, 0)
				var f := (head - ph._pos).normalized()
				ph._yaw = atan2(-f.x, -f.z)
				ph._pitch = asin(f.y)
				ph._v["aperture"] = 1
				ph._v["focal"] = 50.0
				_step = 4
				_t = 0.0
		4:
			if _t > 0.6:
				_step = -1
				await _shot("3_cote_50mm_f2")
				ph._v["aperture"] = 9
				ph._v["exposure"] = -1.0
				ph._v["roll"] = 12.0
				ph._v["saturation"] = 0.4
				ph._v["grid"] = true
				_step = 5
				_t = 0.0
		5:
			if _t > 0.6:
				_step = -1
				await _shot("4_sans_flou_reglages")
				ph._v = PhotoMode.DEFAULTS.duplicate()
				ph._pos += Vector3(0, 6, 0)
				ph._v["focus_auto"] = false
				ph._v["focus"] = 60.0
				ph._v["aperture"] = 1
				ph._v["focal"] = 24.0
				_step = 6
				_t = 0.0
		6:
			if _t > 0.6:
				_step = -1
				await _shot("5_map_loin_24mm")
				ph.take_photo()
				_step = 7
				_t = 0.0
		7:
			if _t > 0.6:
				ph.close()
				print("apres fermeture active=", ph.active, " paused=", main.paused, " hud=", main.hud.visible, " attr=", main.camera.attributes)
				_step = 8
				_t = 0.0
		8:
			if _t > 1.5:
				_step = -1
				await _shot("6_reprise")
				get_tree().quit()
