extends Node
## Test du replay (conteneur) : godot --path . res://tools/replay_test.tscn [-- shots]
## Navigue ~12 s en mode libre, mesure le coût de l'enregistrement, ouvre le replay, passe les
## caméras (captures si "shots"), ouvre le mode photo par-dessus, referme et vérifie la reprise.
var main: Node
var _t := 0.0
var _step := 0
var _shots := false
var _pre := {}

func _ready() -> void:
	_shots = "shots" in OS.get_cmdline_user_args()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _shot(n: String) -> void:
	if not _shots:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join("replay_%s.png" % n))
	print("SHOT ", n)

func _key(k: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	var r: Replay = main.replay
	if _step < 0:
		return
	match _step:
		0:
			main.start_free(3)
			_step = 1
			_t = 0.0
		1:
			# borde et abat pour partir au planing, puis lofe un peu
			Input.action_press("border")
			if _t > 6.0:
				Input.action_press("abattre")
			if _t > 9.0:
				Input.action_release("abattre")
				Input.action_press("lofer")
			if _t > 12.0 and not main.paused:
				Input.action_release("lofer")
				Input.action_release("border")
				print("noeuds suivis=", r._nodes.size(), " os=", r._nb, " stride=", r._stride, " prises=", r._count,
					" duree=", snappedf(r.t_last() - r.t_first(), 0.01), " cout prise=", roundi(r._rec_us), " us",
					" memoire=", roundi((r._buf.size() * 4 + r._vis.size()) / 1024.0), " Ko")
				_pre = {"pos": main.player.global_position, "time": main.time_s, "cam": main.camera.global_transform}
				_step = -1
				await _shot("0_jeu")
				_key(KEY_B)
				_step = 2
				_t = 0.0
		2:
			if _t > 2.5:
				print("replay active=", r.active, " paused=", main.paused, " 3d_off=", get_viewport().disable_3d)
				_step = -1
				await _shot("1_poursuite")
				r._pt = r.t_first() + (r.t_last() - r.t_first()) * 0.7
				_key(KEY_C)   # trépied
				_step = 3
				_t = 0.0
		3:
			if _t > 1.0:
				_step = -1
				await _shot("2_trepied")
				_key(KEY_C)   # libre
				_step = 4
				_t = 0.0
		4:
			if _t > 0.6:
				_step = -1
				await _shot("3_libre")
				_key(KEY_C)   # jeu
				_key(KEY_DOWN)
				_key(KEY_DOWN)
				_step = 5
				_t = 0.0
		5:
			if _t > 0.8:
				_step = -1
				await _shot("4_camera_jeu_ralenti")
				_key(KEY_C)   # poursuite
				_key(KEY_SPACE)   # pause
				_key(KEY_P)
				_step = 6
				_t = 0.0
		6:
			if _t > 1.2:
				print("photo active=", main.photo.active, " replay visible=", r.visible)
				_step = -1
				await _shot("5_photo")
				_key(KEY_P)
				_step = 7
				_t = 0.0
		7:
			if _t > 1.2:
				print("apres photo : photo=", main.photo.active, " replay=", r.active, " visible=", r.visible)
				_key(KEY_ESCAPE)
				_step = 8
				_t = 0.0
		8:
			if _t > 1.5:
				print("apres replay : replay=", r.active, " paused=", main.paused,
					" ecart pos=", snappedf(main.player.global_position.distance_to(_pre["pos"]), 0.001),
					" ecart temps=", snappedf(main.time_s - _pre["time"], 0.001), " (1,5 s de jeu en plus attendus)")
				_step = -1
				await _shot("6_reprise")
				get_tree().quit()
