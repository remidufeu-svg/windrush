extends Node
## Aperçus des vignettes de map (assets/ui/preview_*.jpg) et captures du menu :
##   godot --path . --resolution 900x1100 res://tools/mode_previews.tscn -- previews
##   godot --path . --resolution 1600x900 res://tools/mode_previews.tscn -- menu
## Les captures du menu vont dans shots_menu/.

var main: Node
var _t := 0.0
var _step := 0
var _menu := false

func _ready() -> void:
	if OS.get_cmdline_user_args().has("loading"):
		var ls := LoadingScreen.new()
		add_child(ls)
		ls.set_step(0.45, "")
		await get_tree().create_timer(1.5).timeout
		_shot("0_chargement")
		get_tree().quit()
		return
	_menu = OS.get_cmdline_user_args().has("menu")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _save_preview(n: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.resize(img.get_width() * 2 / 3, img.get_height() * 2 / 3, Image.INTERPOLATE_LANCZOS)
	img.save_jpg(ProjectSettings.globalize_path("res://assets/ui/preview_%s.jpg" % n), 0.86)
	print("APERCU ", n, " fps=", Engine.get_frames_per_second())

func _shot(n: String) -> void:
	var dir := ProjectSettings.globalize_path("res://shots_menu")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
	print("CAPTURE ", n)

func _clean() -> void:
	main.hud.visible = false
	main.hud.queue_redraw()

func _autopilot() -> void:
	var p = main.player
	Input.action_release("border")
	Input.action_release("deborder")
	if p.force_ratio < 0.75:
		Input.action_press("border", 0.7)
	elif p.force_ratio > 0.9:
		Input.action_press("deborder", 0.7)
	if not p.hooked and p.lean > 0.2:
		p.hooked = true

var _lt := 0.0
var _load_shot := false
func _process(delta: float) -> void:
	if main == null:
		return
	if not main.built:
		_lt += delta
		if _menu and not _load_shot and _lt > 1.2:
			_load_shot = true
			_shot("0_chargement")
		return
	_t += delta
	if main.mode != "menu":
		_autopilot()
	if OS.get_cmdline_user_args().has("menudemo"):
		_menu_demo_steps()
	elif OS.get_cmdline_user_args().has("stormintro"):
		_storm_intro_steps()
	elif OS.get_cmdline_user_args().has("launch"):
		_launch_steps()
	elif OS.get_cmdline_user_args().has("setup"):
		_setup_steps()
	elif _menu:
		_menu_steps()
	else:
		_preview_steps()

func _fast() -> void:
	var p = main.player
	var fw := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	p.vf = 11.0
	p.vh = fw * 11.0
	p.planing = 0.45

func _preview_steps() -> void:
	match _step:
		0:
			main.start_free(3)
			_t = 0.0
			_step = 1
		1:
			if _t > 1.5 and _t - get_process_delta_time() <= 1.5:
				_fast()
			if _t > 5.7:
				_clean()
			if _t > 6.0:
				_save_preview("free")
				main.start_race()
				_t = 0.0
				_step = 2
		2:
			if _t > 1.5 and _t - get_process_delta_time() <= 1.5:
				_fast()
			if _t > 6.7:
				_clean()
			if _t > 7.0:
				_save_preview("race")
				main.start_storm()
				_t = 0.0
				_step = 3
		3:
			if _t > 7.6:
				_clean()
			if _t > 8.0:
				_save_preview("storm")
				_t = 0.0
				_step = 4
		4:
			if _t > 0.5:
				get_tree().quit()

func _menu_steps() -> void:
	var m = main.menu
	match _step:
		0:
			if _t > 1.5:
				_shot("1_menu_principal")
				m._open_modes()
				_t = 0.0
				_step = 1
		1:
			if _t > 0.13 and _t - get_process_delta_time() <= 0.13:
				_shot("1b_transition")
			if _t > 1.0:
				_shot("2_choix_map")
				m._show(m.Page.RACES)
				_t = 0.0
				_step = 10
		10:
			if _t > 1.0:
				_shot("2b_formats_race")
				m._race_cards[1].grab_focus()
				_t = 0.0
				_step = 11
		11:
			if _t > 0.8:
				_shot("2c_formats_race_survol")
				m._show(m.Page.SPORT)
				m._cards[2].grab_focus()
				_t = 0.0
				_step = 2
		2:
			if _t > 0.8:
				_shot("3_choix_map_storm_survol")
				m._emit("start_storm")
				_t = 0.0
				_step = 3
		3:
			if _t > 8.0:
				_shot("4_storm_en_jeu")
				main.paused = true
				m.show_pause()
				_t = 0.0
				_step = 30
		30:
			if _t > 1.0:
				_shot("4b_pause")
				m._emit("resume")
				main.paused = false
				main.camera.mode = 2
				_t = 0.0
				_step = 4
		4:
			if _t > 1.5:
				_shot("5_storm_voile_sticker")
				main.challenge.left = 0.5
				_t = 0.0
				_step = 5
		5:
			if _t > 1.5:
				_shot("6_storm_fin_manche")
				get_tree().quit()

func _setup_steps() -> void:
	match _step:
		0:
			if _t < 1.5:
				return
			main._open_setup()
			_t = 0.0
			_step = 1
		1:
			if _t > 3.0:
				_shot("7_materiel")
				main.setup_panel._page.select("board")
				_t = 0.0
				_step = 2
		2:
			if _t > 3.0:
				_shot("8_materiel_planche_sable")
				main.setup_panel._page.select("sail")
				_t = 0.0
				_step = 3
		3:
			if _t > 3.0:
				_shot("9_materiel_voile")
				main.setup_panel._page.select("fin")
				_t = 0.0
				_step = 4
		4:
			if _t > 3.0:
				_shot("9b_materiel_aileron")
				main.setup_panel._page.select("fine")
				_t = 0.0
				_step = 5
		5:
			if _t > 3.0:
				_shot("9c_materiel_reglages")
				get_tree().quit()

## Réglages, lancement Storm / Free via Matériel, Matériel ouvert depuis la pause (HUD masqué).
func _launch_steps() -> void:
	match _step:
		0:
			if _t < 1.5:
				return
			main.menu._open_settings()
			_t = 0.0
			_step = 1
		1:
			if _t > 1.5:
				_shot("10_reglages")
				main.open_launch("start_storm")
				_t = 0.0
				_step = 2
		2:
			if _t > 3.5:
				_shot("11_lancement_storm_materiel")
				main._setup_back_now()
				_t = 0.0
				_step = 3
		3:
			if _t > 1.5:
				main.open_launch("start_free")
				_t = 0.0
				_step = 4
		4:
			if _t > 3.5:
				_shot("12_lancement_free_materiel")
				get_tree().quit()
				return
				main._setup_done_now()
				_t = 0.0
				_step = 5
		5:
			if _t > 4.0:
				_shot("13_free_en_jeu")
				main.paused = true
				main.menu.show_pause()
				_t = 0.0
				_step = 6
		6:
			if _t > 1.0:
				main._open_setup()
				_t = 0.0
				_step = 7
		7:
			if _t > 3.5:
				_shot("14_materiel_depuis_pause")
				get_tree().quit()

## Intro du Storm (noir, logo, zoom, fondu) puis la plage sans club ni banderoles.
func _storm_intro_steps() -> void:
	match _step:
		0:
			if _t < 5.0:
				return
			_shot("1_accueil")
			if OS.get_cmdline_user_args().has("accueil"):
				get_tree().quit()
				return
			main.open_launch("start_storm")
			_t = 0.0
			_step = 1
		1:
			if _t > 3.0:
				_shot("15_storm_materiel_plage")
				main._setup_done_now()
				_t = 0.0
				_step = 2
		2, 3, 4, 5:
			var at: float = [0.6, 1.5, 1.85, 3.5][_step - 2]
			if _t > at:
				_shot("16_storm_intro_%d" % (_step - 1))
				_step += 1
		6:
			if _t > 5.0:
				_shot("17_storm_en_jeu")
				main.paused = true
				main.menu.show_pause()
				_t = 0.0
				_step = 7
		7:
			if _t > 1.5:
				_shot("18_pause")
				get_tree().quit()

## Fond de l'accueil : un plan de chaque (on avance l'horloge des plans, le conteneur tourne à ~1 fps).
func _menu_demo_steps() -> void:
	if _step == 0:
		if _t < 4.0:
			return
		_step = 1
		_t = 0.0
		main._menu_cam_t = 2.5
		return
	if _step >= 1 and _step <= 4:
		main._menu_cam_t = (_step - 1) * 6.0 + 2.5 + _t * 0.05
		if _t > 2.0:
			_shot("19_accueil_plan_%d" % _step)
			_step += 1
			_t = 0.0
		return
	get_tree().quit()
