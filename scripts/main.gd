extends Node3D
## Point d'entrée : construit le monde, branche les modules (voir docs/CONTRAT.md) et fait
## tourner la boucle de jeu (menu, mode libre, régate).

var terrain: Terrain
var weather: Weather
var _wipe := 0.0
var waves: WaveField
var wind: Wind
var time_s := 0.0
var map_texture: ImageTexture
var map_rect: Rect2
var camera: CameraRig
var player: Windsurfer
var race: Race
var sfx: Sfx
var props: Props
var reefs: Array = Terrain.reefs()   # Vector4(x, z, rayon, profondeur du plateau) ; vide sur Dakala
var ocean: Ocean
var sky: SkyEnv
var hud: Hud
var menu: GameMenu
var forecast: ForecastPanel
var debug_menu: DebugMenu
var stage: SetupStage
var setup_panel: SetupPanel
var _setup_from := "menu"   # menu ou pause
var _focus := ""
var post: Control
var post_mat: ShaderMaterial
var photo: PhotoMode
var _photo_from_pause := false
const VideoRecScript := preload("res://scripts/player/video_rec.gd")
var rec: Control   # enregistrement vidéo (touche B), scripts/player/video_rec.gd
const TutorialScript := preload("res://scripts/game/tutorial.gd")
var tuto: Control     # tutoriel guidé (scripts/game/tutorial.gd), carte dessinée dans le HUD
const TUTO_LEVEL := 4  # Brise, 18 nds : assez pour planer, pas trop pour débuter

var mode := "menu"       # menu, free, race, setup
var nazare := false      # mode libre avec houle géante (Nazaré)
var storm := false       # STORM CHALLENGE : tempête au bord de la côte, figures chronométrées
var challenge: StormChallenge
var disc: Disciplines     # VITESSE, VAGUE, FREESTYLE (scripts/game/disciplines.gd)
var crowd: AiCrowd        # planchistes IA (mode libre et courses), scripts/ai/ai_crowd.gd
var progress: Node        # défis du jour, records, statistiques, fantôme (scripts/game/progress.gd)
const STORM_SAIL_M2 := 5.0
var hour := 14.0         # horloge de la journée de navigation (9 h → 19 h, 1 h de jeu = 6 min réelles)
var paused := false
var built := false
var _fade := 0.0
var _respawn_t := -1.0
var _r_hold := 0.0              # maintien de R (recommencer)
var _r_lock := false            # R doit être relâché avant un nouveau maintien
const R_HOLD := 0.9
var _death := 0.0
var _forecast_from_menu := false
var _map_from_game := false

func _ready() -> void:
	# police du jeu (Barlow Condensed) partout, y compris pour tout texte sans thème explicite
	ThemeDB.fallback_font = UITheme.font()
	# transition commune des changements d'écran (calque du haut, inactive au repos)
	add_child(ScreenTransition.new())
	var load_layer := CanvasLayer.new()
	load_layer.layer = 10
	add_child(load_layer)
	_loading = LoadingScreen.new()
	load_layer.add_child(_loading)
	await get_tree().process_frame
	await get_tree().process_frame
	await _build()
	_loading.finish()
	_loading.finished_free(load_layer)
	built = true
	if OS.get_cmdline_user_args().has("shot"):
		menu.show_main()
	else:
		# fin du chargement : l'écran de chargement est couvert puis le menu découvert
		ScreenTransition.run(_loading_done)
	if OS.get_cmdline_user_args().has("shot"):
		_shot_mode = true
		if OS.get_cmdline_user_args().has("nazare"):
			start_nazare()
		else:
			start_free()
		if OS.get_cmdline_user_args().has("surf"):
			# test : dans les vagues de bord, devant la plage, cap le long du rivage
			Settings.swell_m = 2.0
			waves.shore_on = true
			waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
			player.respawn({"pos": Vector3(60.0, 0.0, -70.0), "yaw": 0.35})
			camera.reset()
		if OS.get_cmdline_user_args().has("reef"):
			# test : départ face au récif R2
			player.respawn({"pos": Vector3(190.0, 0.0, -365.0), "yaw": 0.0})

# --- Mode capture (tests) : godot --path . -- shot ---------------------------
var _shot_mode := false
var _shot_t := 0.0
var _shot_i := 0
var _fps_acc := 0.0
var _fps_n := 0

func _shot_tick(delta: float) -> void:
	_shot_t += delta
	if _shot_t > 2.0:
		_fps_acc += Engine.get_frames_per_second()
		_fps_n += 1
	# pilote automatique simple : borde jusqu'à ~80 % de la capacité, crochète le harnais
	var fr := player.force_ratio
	Input.action_release("border")
	Input.action_release("deborder")
	if fr < 0.75:
		Input.action_press("border", 0.7)
	elif fr > 0.9:
		Input.action_press("deborder", 0.7)
	if not player.hooked and player.lean > 0.2:
		player.hooked = true
	if OS.get_cmdline_user_args().has("fast") and _shot_t > 2.5 and _shot_t - delta <= 2.5:
		# test : lancé au planing pour voir le déjaugeage, le sillage et l'indicateur
		var fw := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
		player.vf = 12.5
		player.vh = fw * 12.5
		player.planing = 0.45
	if OS.get_cmdline_user_args().has("jump") and _shot_t > 3.0 and _shot_t - delta <= 3.0:
		player.vy = 4.0
		player._take_off()
	# chute forcée juste avant la 2e capture pour voir la gerbe
	if _shot_t > 8.55 and _shot_t - delta <= 8.55:
		player._fall("catapult", "Test de chute")
	var times := [4.0, 9.0, 14.0]
	if _shot_i < times.size() and _shot_t >= times[_shot_i]:
		if _shot_i == 1:
			camera.mode = 2
		if _shot_i == 2:
			camera.mode = 0
			paused = false
		var img := get_viewport().get_texture().get_image()
		var dir := ProjectSettings.globalize_path("res://shots")
		DirAccess.make_dir_recursive_absolute(dir)
		img.save_png(dir.path_join("shot_%d.png" % _shot_i))
		print("SHOT ", _shot_i, " speed_kts=", player.vh.length() * 1.9438, " state=", player.state_name(), " planing=", player.planing, " fps=", Engine.get_frames_per_second())
		_shot_i += 1
	if _shot_t > 15.0:
		print("FPS moyen : ", _fps_acc / maxf(_fps_n, 1.0))
		get_tree().quit()

var _loading: LoadingScreen

## Avance l'écran de chargement et laisse une image s'afficher.
func _step(k: float, text: String) -> void:
	if _loading:
		_loading.set_step(k, text)
	await get_tree().process_frame

func _build() -> void:
	await _step(0.05, "Ciel de traîne et lumière")
	sky = SkyEnv.new()
	add_child(sky)
	sky.build()

	Terrain.load_choice()
	await _step(0.15, "Dunes, mesas et lagon" if Terrain.is_dakala() else ("Criques, récif et montagne" if Terrain.is_hookoka() else "Relief de la côte, falaises et rochers"))
	terrain = Terrain.new()
	add_child(terrain)
	terrain.build()
	map_texture = terrain.map_tex
	map_rect = terrain.depth_rect()

	await _step(0.45, "Vent et risées")
	wind = Wind.new()
	wind.terrain = terrain
	waves = WaveField.new()
	waves.terrain = terrain
	waves.wind = wind
	waves.shore_on = Settings.get_q("shore_waves")
	waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)

	await _step(0.55, "Houle, clapot et écume")
	ocean = Ocean.new()
	add_child(ocean)
	ocean.setup(waves, terrain, wind)

	await _step(0.68, "Balises et bouées" if Terrain.is_dakala() else ("Rochers de lave et hautes herbes" if Terrain.is_hookoka() else "Phare et blocs de granit"))
	props = Props.new()
	add_child(props)
	props.build(terrain)

	stage = SetupStage.new()
	add_child(stage)
	stage.setup(self)

	await _step(0.8, "Planche, voile et planchiste")
	player = Windsurfer.new()
	add_child(player)
	player.setup(self)
	player.notify.connect(_on_notify)
	player.sound.connect(_on_sound)
	player.feel.connect(func(a: float) -> void: camera.impulse(a))
	player.surge.connect(func(a: float) -> void: camera.surge(a))
	player.died.connect(_on_died)

	camera = CameraRig.new()
	camera.player = player
	camera.waves = waves
	camera.main = self
	add_child(camera)
	camera.current = true

	weather = Weather.new()
	add_child(weather)
	weather.setup(self)
	# test : -- shot meteo=7 force un niveau de météo, sans l'enregistrer
	for a in OS.get_cmdline_user_args():
		if a.begins_with("meteo="):
			weather.set_level(int(a.substr(6)))
			weather.splash_wet(0.8)
		if a == "pro":
			Settings.board_model = "rocket"
			Settings.sail_model = "race"
			player.apply_gear()

	await _step(0.9, "Bouées de régate et sons")
	race = Race.new()
	add_child(race)
	race.setup(self)
	race.message.connect(_on_notify)
	race.sound.connect(_on_sound)
	challenge = StormChallenge.new()
	challenge.terrain = terrain
	add_child(challenge)
	challenge.message.connect(_on_notify)
	disc = Disciplines.new()
	add_child(disc)
	disc.setup(self)
	disc.message.connect(_on_notify)

	await _step(0.93, "Les autres planchistes")
	crowd = AiCrowd.new()
	add_child(crowd)
	crowd.setup(self)
	crowd.build(crowd.count_wanted())

	sfx = Sfx.new()
	add_child(sfx)
	sfx.setup(self)

	# post-traitement (entre la 3D et l'interface)
	var post_layer := CanvasLayer.new()
	post_layer.layer = 0
	add_child(post_layer)
	post = preload("res://scripts/ui/post_grid.gd").new()   # grille : rayons de soleil calculés aux sommets (perfs)
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = load("res://shaders/post.gdshader")
	post.material = post_mat
	post_layer.add_child(post)

	await _step(0.97, "Instruments")
	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 1
	add_child(hud_layer)
	hud = Hud.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud)
	hud.set_map(map_texture, map_rect)
	hud.visible = false
	tuto = TutorialScript.new()
	tuto.main = self
	hud.add_child(tuto)

	var ui_layer := CanvasLayer.new()
	_ui_layer = ui_layer
	ui_layer.layer = 2
	add_child(ui_layer)
	forecast = ForecastPanel.new()
	forecast.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(forecast)
	forecast.set_map(map_texture, map_rect)
	forecast.set_wind_sampler(func(x: float, z: float) -> Vector2: return wind.at(x, z))
	forecast.apply_conditions.connect(_on_apply_conditions)
	forecast.closed.connect(_on_forecast_closed)
	forecast.visible = false
	menu = GameMenu.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(menu)
	menu.start_free.connect(start_free)
	menu.start_race.connect(start_race)
	menu.start_storm.connect(start_storm)
	menu.open_forecast.connect(_open_forecast)
	menu.resume.connect(_resume)
	menu.restart.connect(_restart)
	menu.quit_to_menu.connect(to_menu)
	menu.open_setup.connect(_open_setup)
	setup_panel = SetupPanel.new()
	setup_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(setup_panel)
	setup_panel.set_estimator(_estimate_gear)
	setup_panel.set_forecast_source(_forecast_rows)
	setup_panel.focus_part.connect(func(p: String) -> void: _focus = p)
	setup_panel.done.connect(_setup_done)
	setup_panel.back.connect(_setup_back)
	debug_menu = DebugMenu.new()
	debug_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(debug_menu)
	debug_menu.visible = false
	menu.open_photo.connect(_open_photo.bind(true))

	# mode photo : calque à part, au-dessus de tout ; inactif il ne tourne pas
	PhotoMode.ensure_action()
	var photo_layer := CanvasLayer.new()
	photo_layer.layer = 3
	add_child(photo_layer)
	photo = PhotoMode.new()
	photo.main = self
	photo.camera = camera
	photo_layer.add_child(photo)
	photo.closed.connect(_on_photo_closed)
	# enregistrement vidéo : calque au-dessus de tout, inactif il ne tourne pas
	VideoRecScript.ensure_action()
	var rec_layer := CanvasLayer.new()
	rec_layer.layer = 4
	add_child(rec_layer)
	rec = VideoRecScript.new()
	rec.main = self
	rec_layer.add_child(rec)

	add_child(preload("res://scripts/core/perf_log.gd").new())
	# défis du jour, records, statistiques et fantôme (RACE, VITESSE) : observe le joueur
	progress = preload("res://scripts/game/progress.gd").new()
	add_child(progress)
	progress.setup(self)
	Settings.changed.connect(_on_setting_changed)
	_apply_quality()
	player.respawn(free_spawn())
	player.visible = false

# --- Modes ------------------------------------------------------------------

func free_spawn() -> Dictionary:
	var d := Settings.wind_to_dir()
	var p1 := Vector2(-d.y, d.x)
	var p := p1 if p1.y < 0.0 else -p1
	# un peu abattu pour partir au planing
	p = (p + d * 0.35).normalized()
	var spawn: Vector3 = Terrain.free_spawn_pos()
	if disc != null and disc.is_active():
		return disc.spawn()
	if storm:
		spawn = Terrain.storm_spawn(StormChallenge.SPAWN)
	elif nazare:
		# au large, par 30 m de fond : la houle géante creuse sans découvrir le sol
		spawn = Vector3(-80.0, 0.0, -1080.0)
	return {"pos": spawn, "yaw": atan2(-p.x, -p.y)}

## FREE : balade libre sur la Baie du Phare, météo tirée au hasard (de petit temps à grand frais).
func start_free(level: int = -1) -> void:
	_map_wind()
	disc.stop()
	_set_storm(false)
	_set_nazare(false)
	race.stop()
	mode = "free"
	_enter_game()
	weather.set_level(level if level >= 0 else (int(Settings.meteo) if Settings.meteo_custom else randi_range(4, 6)))
	# remi 17h21 : FREE aléatoire, au moins 17 nds à chaque fois (niveau 4 = 18 nds, la dérive ne descend pas dessous)
	if not Settings.meteo_custom:
		weather.min_level = 4
	player.respawn(free_spawn())
	crowd.start_free()
	camera.reset()
	hud.notify("Balade libre  ·  météo : " + weather.label(), "info")

## TUTORIEL : Brise régulière (pas de dérive de la météo), voile conseillée imposée, pas
## d'autres planchistes, départ à l'eau pour commencer par le waterstart.
func start_tutorial() -> void:
	_map_wind()
	disc.stop()
	crowd.stop()
	race.stop()
	_set_storm(false)
	_set_nazare(false)
	mode = "free"
	_enter_game(false)
	weather.set_level(TUTO_LEVEL)
	weather.min_level = TUTO_LEVEL
	weather._next_drift = 1e9
	var kts := float(Weather.LEVELS[TUTO_LEVEL].kts)
	var want := AiGear.ideal_m2(70.0, kts)
	var sail: float = AiGear.SIZES[0]
	for sz in AiGear.SIZES:
		if absf(float(sz) - want) < absf(sail - want):
			sail = float(sz)
	player.area = sail
	player.rig.configure(sail, Settings.outhaul, Settings.sail_model)
	player.respawn(free_spawn())
	player._safe_hist.clear()
	# à l'eau, voile à plat de son côté : comme après une chute
	player.state = Windsurfer.S.FALL
	player._fall_reset()
	camera.reset()
	tuto.start()

## Mode Nazaré : mode libre sur une houle géante qui arrive en séries.
func start_nazare() -> void:
	disc.stop()
	crowd.stop()
	_set_storm(false)
	race.stop()
	mode = "free"
	_enter_game()
	_set_nazare(true)
	player.respawn(free_spawn())
	camera.reset()
	hud.notify("Grosse houle de tempête : les séries arrivent toutes les 2 min, surfez la face", "info")

func _set_nazare(on: bool) -> void:
	nazare = on
	waves.giga = 1.0 if on else 0.0
	if weather:
		if on:
			weather.set_level(4)
		# ciel de tempête : bas et sombre, pluie, vent qui forcit par rafales
		weather.storm = 0.72 if on else 0.0
	waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	if ocean:
		ocean.update_waves()

func start_race() -> void:
	_map_wind()
	if menu and "race_format" in menu:
		race.format = menu.race_format
	disc.stop()
	_set_storm(false)
	_set_nazare(false)
	weather.set_level(int(Settings.meteo))
	mode = "race"
	_enter_game()
	race.start()
	player.respawn(race.get_spawn())
	crowd.start_race(int(Settings.q.get("ai_race", 2)))
	camera.reset()

## STORM CHALLENGE : coup de vent forcé en tempête, grosses vagues de bord, ciel noir et pluie ;
## départ devant la plage et 3 minutes pour marquer un maximum de points en figures.
func start_storm() -> void:
	_map_wind()
	disc.stop()
	crowd.stop()
	race.stop()
	_set_nazare(false)
	mode = "free"
	_enter_game(false)
	_set_storm(true)
	player.respawn(free_spawn())
	camera.reset()
	challenge.start()
	if not _shot_mode:
		_storm_intro()

## Intro du Storm : fond noir, logo, zoom plein écran puis fondu. Le jeu reste figé derrière.
func _storm_intro() -> void:
	paused = true
	var it: CanvasLayer = preload("res://scripts/ui/storm_intro.gd").new()
	it.finished.connect(func() -> void:
		if mode == "free" and storm and not menu.is_open():
			paused = false)
	add_child(it)

## Disciplines de compétition : "speed" (VITESSE), "wave" (VAGUE), "freestyle" (FREESTYLE).
## Même map pour l'instant ; la discipline règle vent, mer et voile, et place le planchiste.
func start_discipline(id: String) -> void:
	_map_wind()
	race.stop()
	crowd.stop()
	_set_storm(false)
	_set_nazare(false)
	mode = "free"
	_enter_game()
	disc.start(id)
	camera.reset()

## Niveau de météo du Storm : Grand frais par défaut, ou celui choisi dans Réglages.
func _storm_level() -> int:
	return int(Settings.meteo) if Settings.meteo_custom else 6

func _set_storm(on: bool) -> void:
	if storm == on:
		return
	storm = on
	if not on:
		challenge.stop()
	# remi 16h50 : plus de sticker du logo sur la voile (on le revoyait en petit après l'intro)
	if player and player.rig:
		player.rig.set_sticker(null)
	waves.shore_on = true if on else Settings.get_q("shore_waves")
	# remi 16h22 : vagues bien plus grosses, tempête plus forte, plus de brume
	# remi 20h58 : le Storm était trop gentil -> houle et shorebreak bien plus gros, clapot fort
	waves.swell_boost = 1.3 if on else 1.0
	waves.surf = 1.5 if on else 1.0
	waves.chop = 1.15 if on else 1.0
	if sky:
		sky.set_mist(0.7 if on else 0.0)
	if weather:
		# Grand frais (30 nds, 2,2 m de houle) poussé en forte tempête : ~40 nds, rafales, ciel noir, pluie
		weather.storm = 0.85 if on else 0.0
		weather.set_level(_storm_level() if on else int(Settings.meteo))
	waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	if ocean:
		ocean.update_waves()
	# petite voile de vague imposée pendant le défi (sans toucher au matériel enregistré)
	if player:
		if on:
			player.area = STORM_SAIL_M2
			player.rig.configure(STORM_SAIL_M2, Settings.outhaul, Settings.sail_model)
		else:
			player.apply_gear()

func _enter_game(intro: bool = true) -> void:
	_tuto_stop()
	# la mer plate de l'accueil est rendue avant que le mode règle la sienne
	_menu_demo_stop()
	paused = false
	menu.hide_all()
	forecast.visible = false
	hud.visible = true
	player.visible = true
	player.score = 0
	player.max_speed = 0.0
	if not _shot_mode and intro:
		camera.play_intro(hud)

## Fin du tutoriel : on rend au joueur son matériel et la dérive normale de la météo.
func _tuto_stop() -> void:
	if tuto == null or not tuto.active:
		return
	tuto.stop()
	weather._next_drift = 240.0
	player.apply_gear()

func to_menu() -> void:
	ScreenTransition.run(_to_menu_now)

func _loading_done() -> void:
	if is_instance_valid(_loading):
		_loading.queue_free()
	# retour d'un changement de map : on rouvre directement le choix du mode
	if Terrain.pending_page == "modes":
		Terrain.pending_page = ""
		menu._show_now(GameMenu.Page.MODES)
		return
	menu.show_main()

## Change de map : la scène est rechargée (relief, mer, carte, IA), puis le menu des modes revient.
func switch_map(id: String) -> void:
	if id == Terrain.map_id:
		return
	Terrain.set_map(id)
	Terrain.pending_page = "modes"
	ScreenTransition.run(func() -> void: get_tree().call_deferred("reload_current_scene"))

func _to_menu_now() -> void:
	_tuto_stop()
	race.stop()
	crowd.stop()
	disc.stop()
	_set_storm(false)
	mode = "menu"
	paused = false
	hud.visible = false
	player.visible = false
	menu.show_main()

# --- Réglage du matériel ------------------------------------------------------

var _setup_prev_mode := "menu"

func _open_setup() -> void:
	_setup_from = "pause" if (paused and mode != "menu") else "menu"
	_setup_prev_mode = mode
	mode = "setup"
	menu.hide_all()
	hud.visible = false
	player.visible = false
	_focus = ""
	stage.rebuild()
	stage.visible = true
	camera.h_offset = 0.0
	setup_panel.set_context("", 0.0)
	setup_panel.open()

# --- Lancement d'une map : on passe d'abord par l'écran Matériel -----------------------

var _launch := ""            # signal du menu : start_free, start_race, start_storm, disc:<id>
var _launch_level := -1      # FREE : météo tirée au hasard, gardée jusqu'au départ
var _launch_sail := 0.0      # voile imposée par le mode (Storm, Vague), 0 = matériel du joueur

## Appelé par le menu quand on choisit une map : on règle déjà la météo du mode (pour que
## les prévisions et les estimations soient justes), puis on ouvre Matériel.
func open_launch(sig: String) -> void:
	_tuto_stop()
	_launch = sig
	_launch_sail = 0.0
	menu.hide_all()
	race.stop()
	crowd.stop()
	disc.stop()
	_set_storm(false)
	_set_nazare(false)
	var title := "FREE"
	match sig:
		"start_free":
			# météo choisie par le joueur dans Réglages, sinon tirée au hasard
			_launch_level = int(Settings.meteo) if Settings.meteo_custom else randi_range(4, 6)
			weather.set_level(_launch_level)
			if not Settings.meteo_custom:
				weather.min_level = 4
		"start_race":
			weather.set_level(int(Settings.meteo))
			title = "RACE"
		"start_storm":
			weather.storm = 0.85
			weather.set_level(_storm_level())
			_launch_sail = STORM_SAIL_M2
			title = "STORM CHALLENGE"
		_:
			if sig.begins_with("disc:"):
				var id := sig.substr(5)
				var e: Dictionary = Disciplines.ENV.get(id, {})
				if not e.is_empty():
					disc._apply_env(e)
				_launch_sail = float(e.get("sail", 0.0))
				title = str(Disciplines.TITLES.get(id, id.to_upper()))
	if sig == "start_race" and menu and "race_format" in menu:
		for r in GameMenu.RACES:
			if r[0] == menu.race_format:
				title = "RACE  ·  " + str(r[1])
	paused = false
	_open_setup()
	_setup_from = "launch"
	stage.sail_lock = _launch_sail
	stage.rebuild()
	setup_panel.set_context(title + "  ·  " + Terrain.map_name().to_upper(), _launch_sail)

func _run_launch() -> void:
	var sig := _launch
	_launch = ""
	stage.sail_lock = 0.0
	match sig:
		"start_free":
			start_free(_launch_level)
		"start_race":
			start_race()
		"start_storm":
			start_storm()
		_:
			if sig.begins_with("disc:"):
				start_discipline(sig.substr(5))
			else:
				start_free()

## Retour au menu sans lancer : on remet la mer et la météo du joueur.
func _launch_cancel() -> void:
	_launch = ""
	stage.sail_lock = 0.0
	weather.storm = 0.0
	waves.shore_on = Settings.get_q("shore_waves")
	waves.chop = 1.0
	waves.swell_style = ""
	waves.surf = 1.0
	weather.set_level(int(Settings.meteo))
	player.apply_gear()

## Estimations de l'écran Matériel, avec la voile imposée par le mode s'il y en a une.
func _estimate_gear() -> Dictionary:
	if _launch != "" and _launch_sail > 0.0:
		var keep := Settings.sail_m2
		Settings.sail_m2 = _launch_sail
		var e: Dictionary = player.estimate()
		Settings.sail_m2 = keep
		player.apply_gear()
		return e
	return player.estimate()

## Prévisions heure par heure (mêmes données que la carte WindProphet).
func _forecast_rows() -> Dictionary:
	if forecast == null or not forecast.has_method("_generate"):
		return {}
	forecast._generate()
	return {"rows": forecast._rows, "now": forecast._now_i}

## Fond de l'accueil (remi 17h16) : plus de planchiste, seulement des plans aériens de la mer en
## travelling, au ras de l'eau (1 à 5 m), qui s'enchaînent. Les trajets passent tous par un point
## au large (free_spawn), loin des côtes.
const MENU_SHOT_S := 7.0
var _menu_demo := false
var _menu_cam_t := 0.0
var _menu_shot := -1
var _menu_anchor := Vector3.ZERO

func _menu_scene(dt: float) -> void:
	if not _menu_demo:
		_menu_demo_start()
	_menu_cam_t += dt
	var shot := int(_menu_cam_t / MENU_SHOT_S) % 4
	if shot != _menu_shot:
		_menu_shot = shot
	_menu_camera(shot, dt)

## Mer plate pour la scène de l'accueil (remi 16h40) : houle presque nulle, léger clapot, pas de
## vagues de bord. Les réglages de la mer sont rendus en quittant l'accueil.
var _menu_sea_saved := {}
func _menu_sea(on: bool) -> void:
	if on:
		_menu_sea_saved = {"boost": waves.swell_boost, "chop": waves.chop, "shore": waves.shore_on}
		waves.swell_boost = 0.08
		waves.chop = 0.4
		waves.shore_on = false
	elif not _menu_sea_saved.is_empty():
		waves.swell_boost = _menu_sea_saved.boost
		waves.chop = _menu_sea_saved.chop
		waves.shore_on = _menu_sea_saved.shore
		_menu_sea_saved = {}
	else:
		return
	waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	if ocean:
		ocean.update_waves()

func _menu_demo_start() -> void:
	_menu_demo = true
	_menu_sea(true)
	stage.visible = false
	var sp := free_spawn()
	player.respawn(sp)
	player.vf = 0.0
	player.vh = Vector3.ZERO
	player.visible = false
	_menu_anchor = _menu_open_water(sp.get("pos", player.global_position))

## Point au large pour les plans de l'accueil : fond à plus de 4 m sur 50 m autour, sinon on
## cherche plus loin en étoile autour du départ.
func _menu_open_water(p0: Vector3) -> Vector3:
	for r in [0.0, 120.0, 240.0, 400.0, 600.0]:
		for k in range(8 if r > 0.0 else 1):
			var a := k * TAU / 8.0
			var c: Vector3 = p0 + Vector3(sin(a), 0.0, cos(a)) * r
			var ok := true
			for j in 8:
				var b := j * TAU / 8.0
				var q: Vector3 = c + Vector3(sin(b), 0.0, cos(b)) * 50.0
				if terrain.height(q.x, q.z) > -4.0 or terrain.height(c.x, c.z) > -4.0:
					ok = false
					break
			if ok:
				return Vector3(c.x, 0.0, c.z)
	return Vector3(p0.x, 0.0, p0.z)

func _menu_demo_stop() -> void:
	if not _menu_demo:
		return
	_menu_demo = false
	_menu_sea(false)
	_menu_shot = -1
	player.visible = true
	camera.h_offset = 0.0

## Plans de 7 s : chaque trajet traverse le point au large, dans une direction différente.
## 0 = travelling avant au ras de l'eau, 1 = travelling latéral regard de côté,
## 2 = montée douce face à l'horizon, 3 = rase-mottes rapide regard plongeant.
func _menu_camera(shot: int, _dt: float) -> void:
	var u := fposmod(_menu_cam_t, MENU_SHOT_S) / MENU_SHOT_S   # avancement du plan 0..1
	var wt := Settings.wind_to_dir()
	var base := atan2(wt.x, wt.y)
	var ang: float = base + [0.35, 2.1, 3.6, 5.0][shot]
	var dir := Vector3(sin(ang), 0.0, cos(ang))
	var side := dir.cross(Vector3.UP).normalized()
	var speed: float = [7.0, 5.0, 4.0, 11.0][shot]
	var travel := speed * MENU_SHOT_S
	var pos := _menu_anchor + dir * lerpf(-travel * 0.5, travel * 0.5, u)
	var eye := pos
	var look := pos
	var fov := 55.0
	match shot:
		0:
			eye.y = 1.8 + 0.25 * sin(u * TAU)
			look = pos + dir * 30.0 + Vector3.UP * -1.5
			fov = 58.0
		1:
			eye.y = 3.0
			look = pos + side * 25.0 + dir * 6.0 + Vector3.UP * -2.0
			fov = 50.0
		2:
			eye.y = lerpf(1.2, 5.0, smoothstep(0.0, 1.0, u))
			look = pos + dir * 80.0 + Vector3.UP * 1.5
			fov = 48.0
		_:
			eye.y = 1.0
			look = pos + dir * 14.0 + Vector3.UP * -2.2
			fov = 64.0
	# jamais sous la surface ni dans une crête
	var sea := waves.height(eye.x, eye.z, time_s) if waves.has_method("height") else 0.0
	eye.y = maxf(eye.y, sea + 0.6)
	camera.global_position = eye
	camera.look_at(look, Vector3.UP)
	# léger roulis sur le rase-mottes
	if shot == 3:
		camera.rotate_object_local(Vector3.BACK, 0.06 * sin(u * PI))
	camera.fov = fov
	camera.h_offset = 0.0

func _close_setup() -> void:
	setup_panel.visible = false
	stage.visible = false
	camera.h_offset = 0.0
	camera.orbit = Vector2.ZERO

func _setup_done() -> void:
	ScreenTransition.run(_setup_done_now)

func _setup_done_now() -> void:
	_close_setup()
	if _setup_from == "launch":
		_run_launch()
	elif _setup_from == "pause":
		mode = _setup_prev_mode
		_enter_game()
		player.respawn(race.get_spawn() if mode == "race" else free_spawn())
		camera.reset()
	else:
		start_free()

func _setup_back() -> void:
	ScreenTransition.run(_setup_back_now)

func _setup_back_now() -> void:
	_close_setup()
	if _setup_from == "launch":
		_launch_cancel()
		mode = "menu"
		menu.show_main()
	elif _setup_from == "pause":
		mode = _setup_prev_mode
		player.visible = true
		hud.visible = true
		menu.show_pause()
	else:
		mode = "menu"
		menu.show_main()

func _resume() -> void:
	ScreenTransition.run(_resume_now, {"light": true})

func _resume_now() -> void:
	paused = false
	menu.hide_all()

func _restart() -> void:
	ScreenTransition.run(_restart_now)

func _restart_now() -> void:
	paused = false
	menu.hide_all()
	if tuto.active:
		start_tutorial()
	elif mode == "race":
		start_race()
	elif disc.is_active():
		start_discipline(disc.id)
	elif storm:
		start_storm()
	elif nazare:
		start_nazare()
	else:
		start_free(weather.level)

# --- Mode photo -------------------------------------------------------------------

func _open_photo(from_pause: bool) -> void:
	if photo.active or _respawn_t >= 0.0 or not (mode == "free" or mode == "race"):
		return
	_photo_from_pause = from_pause
	paused = true
	ScreenTransition.run(_open_photo_now)

func _open_photo_now() -> void:
	menu.hide_all()
	photo.open()

func _on_photo_closed() -> void:
	ScreenTransition.run(_on_photo_closed_now, {"light": true})

func _on_photo_closed_now() -> void:
	if _photo_from_pause:
		menu.show_pause()
	else:
		paused = false

func _open_forecast() -> void:
	_map_from_game = false
	_forecast_from_menu = mode == "menu" or paused
	menu.hide_all()
	forecast.open()

func _on_forecast_closed() -> void:
	forecast.visible = false
	if _map_from_game:
		# carte ouverte en jeu (touche Carte) : on reprend la navigation directement
		_map_from_game = false
		paused = false
		return
	if mode == "menu":
		menu.show_main()
	elif paused:
		menu.show_pause()

## Dakala (remi 11 déc.) : le vent vient toujours de la mer, du nord-nord-est (30°, alizé
## side-onshore), à quelques degrés près d'une session à l'autre. Frénétrat retrouve la
## direction choisie par le joueur.
static var _player_wind_deg := -1.0
func _map_wind() -> void:
	if Terrain.is_dakala() or Terrain.is_hookoka():
		if _player_wind_deg < 0.0:
			_player_wind_deg = Settings.wind_from_deg
		# Dakala : de la mer à 30° ; Hookoka : alizé d'ENE, de côté-terre venant de la droite
		var base := 30.0 if Terrain.is_dakala() else 65.0
		Settings.set_value("wind_from_deg", fposmod(base + randf_range(-10.0, 10.0), 360.0))
	elif _player_wind_deg >= 0.0:
		Settings.set_value("wind_from_deg", _player_wind_deg)
		_player_wind_deg = -1.0

func _on_apply_conditions(kts: float, from_deg: float, gust_pct: float, swell: float) -> void:
	Settings.set_value("wind_kts", kts)
	Settings.set_value("wind_from_deg", from_deg)
	Settings.set_value("gust_pct", gust_pct)
	Settings.set_value("swell_m", swell)
	hud.notify("Conditions : %d nds du %s" % [int(round(kts)), _compass(from_deg)], "info")

func _compass(deg: float) -> String:
	var names := ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSO", "SO", "OSO", "O", "ONO", "NO", "NNO"]
	return names[int(round(fposmod(deg, 360.0) / 22.5)) % 16]

# --- Événements ---------------------------------------------------------------

func _on_notify(text: String, kind: String) -> void:
	if hud:
		hud.notify(text, kind)

## Chute : fondu au noir court, le rider est replacé à couvert (change), puis on rouvre.
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
func fall_fade(change: Callable) -> void:
	if _shot_mode:
		change.call()
		return
	if _fade_layer == null:
		_fade_layer = CanvasLayer.new()
		_fade_layer.layer = 15
		add_child(_fade_layer)
		_fade_rect = ColorRect.new()
		_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
		_fade_layer.add_child(_fade_rect)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		change.call()
		if camera:
			camera.reset()
	)
	tw.tween_interval(0.3)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _on_sound(snd: String) -> void:
	if sfx:
		sfx.play(snd)
	if snd == "land":
		camera.impulse(0.7)
		if weather and camera.mode >= 3:
			weather.splash_wet(0.5)
	elif snd == "catapult" or snd == "splash_big":
		camera.impulse(1.0)
		if weather:
			weather.splash_wet(0.9)

func _on_died(reason: String) -> void:
	if _respawn_t >= 0.0:
		return
	hud.notify(reason + " : retour à l'eau", "bad")
	sfx.play("splash_big")
	camera.impulse(1.2)
	_respawn_t = 0.0
	_death = 0.0

func _on_setting_changed(key: String) -> void:
	if key in ["sail_m2", "outhaul", "fin_cm", "mast_foot", "board_model", "sail_model", "rider_kg"]:
		player.apply_gear()
		stage.rebuild()
		return
	if key == "ai_free" and mode == "free" and not storm and not nazare and not disc.is_active():
		if bool(Settings.q.get("ai_free", true)):
			crowd.start_free()
		else:
			crowd.stop()
		return
	if key in ["ai_race", "ai_n"]:
		return
	if key == "ciel":
		hud.notify("Ciel : " + ["selon le vent", "beau temps", "temps moyen", "mauvais temps"][clampi(Settings.ciel, 0, 3)], "info")
	if key == "moment":
		sky.set_moment(int(Settings.moment))
		hud.notify("Moment : " + str(SkyEnv.MOMENTS[clampi(int(Settings.moment), 0, SkyEnv.MOMENTS.size() - 1)].name).to_lower(), "info")
	if key == "meteo":
		weather.set_level(int(Settings.meteo))
		hud.notify("Météo : " + weather.label(), "info")
	if key in ["wind_kts", "gust_pct", "swell_m"]:
		weather.adopt_manual()
	if key in ["wind_kts", "wind_from_deg", "gust_pct", "swell_m", "shore_waves"]:
		waves.shore_on = Settings.get_q("shore_waves")
		waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
		ocean.update_waves()
	_apply_quality()

## Debug F3 : blocs entiers coupés (mer, terrain, ciel, soleil, post, son...).
func _apply_debug_blocks() -> void:
	var q: Dictionary = Settings.q
	ocean.visible = q.get("dbg_ocean", true)
	if terrain.mesh_inst:
		terrain.mesh_inst.visible = q.get("dbg_terrain", true)
	if terrain.cliff_mesh:
		terrain.cliff_mesh.visible = q.get("dbg_cliffs", true)
	sky.env.background_mode = Environment.BG_SKY if q.get("dbg_sky", true) else Environment.BG_COLOR
	sky.env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if q.get("dbg_sky", true) else Environment.AMBIENT_SOURCE_COLOR
	sky.env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if q.get("dbg_sky", true) else Environment.REFLECTION_SOURCE_DISABLED
	sky.sun.visible = q.get("dbg_sun", true)
	post.visible = q.get("dbg_post", true)
	AudioServer.set_bus_mute(0, not q.get("dbg_audio", true))

## Pause (Échap, mode photo) : toute la simulation s'arrête, pas seulement le rider :
## particules (embruns, gouttes, gerbes des déferlantes), drapeaux, météo, course.
var _sim_frozen := false
func _sync_pause() -> void:
	# image figée : seulement pour le menu pause (le mode photo et la carte ont besoin de la 3D)
	var img_want: bool = paused and mode != "menu" and mode != "setup" and not (photo != null and photo.active) \
			and not (forecast != null and forecast.visible) and not ScreenTransition.busy()
	if img_want != _img_frozen:
		_img_frozen = img_want
		_freeze_frame(img_want)
	var want := paused and mode != "menu" and mode != "setup"
	if want == _sim_frozen:
		return
	_sim_frozen = want
	var pm := Node.PROCESS_MODE_DISABLED if want else Node.PROCESS_MODE_INHERIT
	for n: Node in [player, props, weather, race, ocean, challenge, disc, camera, crowd]:
		if n != null:
			n.process_mode = pm
	# toutes les particules (traits de vent, pluie, embruns, gouttes) s'arrêtent net
	_freeze_particles(self, want)
	# HUD masqué pendant la pause (arrêt sur image)
	hud.visible = not want and mode != "setup" and mode != "menu" and Settings.q.get("dbg_hud", true)
	post_mat.set_shader_parameter("freeze", 1.0 if want else 0.0)

## Pause : vraie image figée. On capture l'image (sans menu), on l'affiche en fond fixe et on
## coupe le rendu 3D : plus rien ne bouge ni ne tremble (eau, IK, caméra, TAA, grain).
var _ui_layer: CanvasLayer
var _img_frozen := false
var _freeze_layer: CanvasLayer
var _freeze_rect: TextureRect
func _freeze_frame(on: bool) -> void:
	if _freeze_layer == null:
		_freeze_layer = CanvasLayer.new()
		_freeze_layer.layer = 1
		add_child(_freeze_layer)
		_freeze_rect = TextureRect.new()
		_freeze_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_freeze_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_freeze_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_freeze_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_freeze_layer.add_child(_freeze_rect)
		_freeze_layer.visible = false
	if not on:
		_freeze_layer.visible = false
		get_viewport().disable_3d = false
		return
	# une image sans les menus, avec l'effet arrêt sur image déjà appliqué
	if _ui_layer:
		_ui_layer.visible = false
	await RenderingServer.frame_post_draw
	if _ui_layer:
		_ui_layer.visible = true
	if not _img_frozen:
		return
	var img := get_viewport().get_texture().get_image()
	_freeze_rect.texture = ImageTexture.create_from_image(img)
	_freeze_layer.visible = true
	get_viewport().disable_3d = true

var _p_speed := {}
func _freeze_particles(n: Node, on: bool) -> void:
	for c in n.get_children():
		if c is GPUParticles3D or c is CPUParticles3D:
			if on:
				_p_speed[c.get_instance_id()] = c.speed_scale
				c.speed_scale = 0.0
			elif _p_speed.has(c.get_instance_id()):
				c.speed_scale = _p_speed[c.get_instance_id()]
		_freeze_particles(c, on)
	if not on and n == self:
		_p_speed.clear()

## Ce que les changements de mode remettent visible : on le recoupe à chaque image.
func _enforce_debug_blocks() -> void:
	var q: Dictionary = Settings.q
	if not q.get("dbg_hud", true):
		hud.visible = false
	if player != null:
		if player.rig:
			player.rig.visible = q.get("dbg_sail", true)
		if player.board:
			player.board.visible = q.get("dbg_board", true)

func _apply_quality() -> void:
	ocean.apply_settings()
	sky.apply_settings()
	_apply_debug_blocks()
	props.visible = Settings.get_q("props")
	terrain.material.set_shader_parameter("caustics_on", 1.0 if Settings.get_q("ocean_caustics") else 0.0)
	var keys := ["grading", "vignette", "grain", "chromatic", "speed_lines"]
	var any := false
	for k in keys:
		any = any or Settings.get_q(k)
	post.visible = Settings.q.get("dbg_post", true)
	post_mat.set_shader_parameter("grading_on", 1.0 if Settings.get_q("grading") else 0.0)
	post_mat.set_shader_parameter("vignette_on", 1.0 if Settings.get_q("vignette") else 0.0)
	post_mat.set_shader_parameter("grain_on", 1.0 if Settings.get_q("grain") else 0.0)
	post_mat.set_shader_parameter("ca_on", 1.0 if Settings.get_q("chromatic") else 0.0)
	post_mat.set_shader_parameter("lines_on", 1.0 if Settings.get_q("speed_lines") else 0.0)
	post_mat.set_shader_parameter("rays_on", 1.0 if Settings.get_q("sun_rays") else 0.0)
	var vp := get_viewport()
	var rs: float = Settings.get_q("render_scale")
	vp.scaling_3d_scale = rs
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if rs < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if Settings.get_q("fxaa") else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = Settings.get_q("taa")
	var ms := int(Settings.get_q("msaa"))
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(ms, 0, 2)]
	# FXAA seul suffit quand le rendu est sous-échantillonné ; le MSAA y coûte sans rien apporter
	if rs < 0.99:
		vp.msaa_3d = Viewport.MSAA_DISABLED
	var fs: bool = Settings.get_q("fullscreen")
	var wm := DisplayServer.window_get_mode()
	var is_fs := wm == DisplayServer.WINDOW_MODE_FULLSCREEN or wm == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fs != is_fs and not _shot_mode and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Settings.get_q("vsync") else DisplayServer.VSYNC_DISABLED)

# --- Boucle -----------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not built:
		return
	if e is InputEventKey and e.pressed and not e.echo and (e.physical_keycode == KEY_F11 or (e.physical_keycode == KEY_ENTER and e.alt_pressed)):
		Settings.set_value("fullscreen", not Settings.get_q("fullscreen"))
		return
	# B : filmer / arrêter, en jeu comme en pause
	if e.is_action_pressed("filmer") and mode != "menu" and mode != "setup" and rec != null:
		rec.toggle()
		get_viewport().set_input_as_handled()
		return
	if photo and photo.active:
		return
	if mode == "setup":
		if e.is_action_pressed("pause"):
			_setup_back()
		elif e.is_action_pressed("debug"):
			debug_menu.toggle()
		return
	if e.is_action_pressed("debug"):
		debug_menu.toggle()
	elif e.is_action_pressed("pause") and mode != "menu":
		if forecast.visible:
			forecast.close()
		elif paused:
			_resume()
		else:
			paused = true
			menu.show_pause()
	elif mode != "menu" and not paused:
		if e.is_action_pressed("carte"):
			paused = true
			_open_forecast()
			_map_from_game = true
		elif e.is_action_pressed("vue"):
			camera.cycle()
		elif e.is_action_pressed("photo"):
			_open_photo(false)

func _process(delta: float) -> void:
	if not built:
		return
	_enforce_debug_blocks()
	_sync_pause()
	if crowd != null:
		crowd.visible = crowd.mode != "" and (mode == "free" or mode == "race")
	var dt := minf(delta, 0.05)
	if _shot_mode:
		_shot_tick(delta)
	if not paused:
		time_s += dt
		wind.t = time_s
	_tick_restart_hold(delta)
	if mode != "menu" and _menu_demo:
		_menu_demo_stop()
	if mode == "menu":
		_menu_scene(dt)
	elif mode == "setup":
		stage.tick(dt)
		var f := stage.focus(_focus)
		camera.focus_orbit(f, dt)
		# la moitié droite est prise par le panneau : on décale la vue vers la gauche
		camera.h_offset = lerpf(camera.h_offset, float(f.get("dist", 8.0)) * 0.42, 1.0 - exp(-3.0 * dt))
	else:
		if not paused:
			PerfLog.b()
			player.tick(dt)
			PerfLog.e("player")
			PerfLog.b()
			crowd.tick(dt)
			PerfLog.e("crowd")
			if mode == "race":
				race.update(dt, player.pos)
				if race.phase == "finished":
					crowd.race_finished_note()
			elif storm:
				challenge.update(dt, player.score)
			elif disc.is_active():
				disc.update(dt)
				disc.after_player(dt)
			if tuto.active:
				tuto.update(dt)
		if not photo.active:
			PerfLog.b()
			camera.follow(dt)
			PerfLog.e("camera")
	if _respawn_t >= 0.0:
		# temps réel (le ralenti ne doit pas rallonger la transition)
		var rd := delta / maxf(Engine.time_scale, 0.05)
		_respawn_t += rd
		# 0 - 1,0 s : ralenti et image qui se brouille ; 1,0 - 1,5 : fondu bleu nuit ;
		# retour à l'eau ; 1,6 - 2,2 : l'image revient
		_death = clampf(_respawn_t / 0.35, 0.0, 1.0) if _respawn_t < 1.5 else clampf(1.0 - (_respawn_t - 1.5) / 0.5, 0.0, 1.0)
		Engine.time_scale = lerpf(1.0, 0.3, smoothstep(0.0, 0.25, _respawn_t)) if _respawn_t < 1.0 else 1.0
		_fade = smoothstep(0.9, 1.45, _respawn_t) if _respawn_t < 1.55 else clampf(1.0 - (_respawn_t - 1.6) / 0.6, 0.0, 1.0)
		if _respawn_t >= 1.55 and _respawn_t - rd < 1.55:
			# fondu au noir puis retour en position de waterstart, pas au départ
			player.recover()
			camera.reset()
		if _respawn_t > 2.2:
			_respawn_t = -1.0
			_fade = 0.0
			_death = 0.0
			Engine.time_scale = 1.0
	var sun := sky.sun_dir()
	PerfLog.b()
	ocean.tick(camera.global_position, time_s, -sun)
	ocean.update_rig_reflect(player, sky)
	PerfLog.e("ocean")
	terrain.material.set_shader_parameter("time_s", time_s)
	terrain.material.set_shader_parameter("sun_dir", -sun)
	props.update_flag(Settings.wind_to_dir(), Settings.wind_ms())
	var s01 := clampf((player.vh.length() - 6.0) / 9.0, 0.0, 1.0) if (mode == "free" or mode == "race") else 0.0
	post_mat.set_shader_parameter("speed01", s01 * player.planing)
	post_mat.set_shader_parameter("flash", _fade)
	post_mat.set_shader_parameter("death", _death)
	post_mat.set_shader_parameter("gopro", 1.0 if (camera.mode == 3 and (mode == "free" or mode == "race")) else 0.0)
	if not paused:
		PerfLog.b()
		weather.tick(dt, camera)
		PerfLog.e("weather")
		if mode == "free" or mode == "race":
			hour += dt / 360.0
			if hour >= 19.0:
				hour = 9.0
	var vps := get_viewport().get_visible_rect().size
	post_mat.set_shader_parameter("aspect", vps.x / maxf(vps.y, 1.0))
	_wipe += dt * player.vh.length() * 0.004
	post_mat.set_shader_parameter("wipe", _wipe)
	post_mat.set_shader_parameter("wet", weather.wet if Settings.get_q("weather_fx") and mode != "setup" else 0.0)
	var sun_pos := camera.global_position - sun * 2000.0
	var sv := 0.0
	if not camera.is_position_behind(sun_pos):
		var su := camera.unproject_position(sun_pos) / vps
		post_mat.set_shader_parameter("sun_uv", su)
		# visible si à l'écran ou juste en dehors, et si le ciel n'est pas bouché
		var inside := 1.0 - smoothstep(0.0, 0.35, maxf(maxf(-su.x, su.x - 1.0), maxf(-su.y, su.y - 1.0)))
		sv = inside * clampf(1.0 - sky.dark * 1.4, 0.0, 1.0)
	post_mat.set_shader_parameter("sun_vis", sv)
	if mode == "free" or mode == "race":
		PerfLog.b()
		var d := player.hud_data()
		PerfLog.e("hud_build0")
		d["race"] = race.hud_data() if mode == "race" else {}
		if mode == "race" and crowd.mode == "race":
			d["race"].merge(crowd.player_rank(), true)
		d["marks"] = race.mark_positions() if mode == "race" else []
		d["storm"] = challenge.hud_data() if storm else {}
		d["disc"] = disc.hud_data() if disc.is_active() else {}
		d["fps"] = Engine.get_frames_per_second()
		d["meteo"] = weather.label()
		d["meteo_level"] = weather._lvl()
		PerfLog.b()
		hud.update_data(d)
		PerfLog.e("hud_data")
	var sd := player.sfx_data()
	sd["cam_pos"] = camera.global_position
	if mode == "menu" or mode == "setup" or paused:
		sd["speed_ms"] = 0.0
		sd["flutter"] = 0.0
		sd["on_water"] = false
	PerfLog.b()
	sfx.update(sd)
	PerfLog.e("sfx")


## Recommencer : il faut maintenir R, la bulle de maintien du HUD se remplit.
func _tick_restart_hold(delta: float) -> void:
	var held := Input.is_action_pressed("recommencer")
	var can: bool = mode != "menu" and mode != "setup" and not paused and not photo.active and _respawn_t < 0.0
	if not held:
		_r_lock = false
	if held and can and not _r_lock:
		_r_hold += delta / maxf(Engine.time_scale, 0.05)
	else:
		_r_hold = 0.0
	if hud:
		hud.hold_override = {"id": "restart", "action": "recommencer", "text": "Maintenir : retour au départ",
				"fill": clampf(_r_hold / R_HOLD, 0.0, 1.0), "urgent": false} if _r_hold > 0.08 else {}
	if _r_hold >= R_HOLD:
		_r_hold = 0.0
		_r_lock = true
		if hud:
			hud.hold_override = {}
		# retour au départ : coûte un peu d'énergie (scripts/player/energy.gd)
		player.energy.spend(Energy.RESTART_COST)
		if storm and challenge.done:
			start_storm()
		elif disc.is_active():
			disc.on_restart()
		else:
			player.respawn(race.get_spawn() if mode == "race" else free_spawn())
			camera.reset()
