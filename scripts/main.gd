extends Node3D
## Point d'entrée : construit le monde, branche les modules (voir docs/CONTRAT.md) et fait
## tourner la boucle de jeu (menu, mode libre, régate).

var terrain: Terrain
var weather: Weather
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
var zodiacs: ZodiacFleet   # zodiacs_a : zodiacs qui planent (menu debug + patrouilles)
var reefs: Array = Terrain.reefs()   # Vector4(x, z, rayon, profondeur du plateau) ; vide sur Dakala
var ocean: Ocean
var sargasses: Node3D     # amas d'algues flottantes (scripts/world/sargassum.gd)
var sky: SkyEnv
var hud: Hud
var menu: GameMenu
var forecast: ForecastPanel
var debug_menu: DebugMenu
var setup_panel: SetupPanel
var _setup_from := "menu"   # menu ou pause
var post: Control
var post_mat: ShaderMaterial
var photo: PhotoMode
var _photo_from_pause := false
var _studio_after_photo := false   # Ctrl+K depuis le mode photo : on rouvre le Studio Mode (vidéo) à sa fermeture
const ModeGear := preload("res://scripts/core/mode_gear.gd")
const TuneModeScript := preload("res://scripts/player/tune_mode.gd")
## Vagues qui percutent les rochers : gerbes + écume (14 déc.)
const RockSurfScript := preload("res://scripts/world/rock_surf.gd")
var rock_surf: Node3D
## Événement dauphins (23 déc.) : voir scripts/world/dolphin_event.gd
const DolphinEventScript := preload("res://scripts/world/dolphin_event.gd")
var dolphins: Node3D
var storm_fx: StormFx   # STORM : embruns des crêtes, éclairs, tonnerre
## Ferries qui tournent entre les lieux de la Bretagne (25 déc.) : voir scripts/world/ferry_fleet.gd
const FerryFleetScript := preload("res://scripts/world/ferry_fleet.gd")
var ferries: Node3D
## Ombres des planchistes, phares, bouées et bateaux sur la mer : voir scripts/world/sea_shadows.gd
const SeaShadows := preload("res://scripts/world/sea_shadows.gd")
var sea_shadows: SeaShadows
var tune: Control   # mode réglage caméra / personnage (F4), scripts/player/tune_mode.gd
var _tune_from_pause := false
const CineStudioScript := preload("res://scripts/player/cine_studio.gd")
const TrailerModeScript := preload("res://scripts/player/trailer_mode.gd")
## Debug de l'accueil (Ctrl+H sur l'accueil, ou Réglages > En jeu) : voir scripts/ui/home_debug.gd
const HomeDebugScript := preload("res://scripts/ui/home_debug.gd")
var home_dbg: CanvasLayer
## Réglage des matériaux de la map (Ctrl+M, ou Réglages > Debug) : voir scripts/ui/map_tune.gd
const MapTuneScript := preload("res://scripts/ui/map_tune.gd")
## Réglage de chaque son (Ctrl+N, ou Réglages > Debug) : voir scripts/ui/sound_panel.gd
const SoundPanelScript := preload("res://scripts/ui/sound_panel.gd")
const FreeCamScript := preload("res://scripts/player/free_cam.gd")
var mapt: CanvasLayer
var _maptune_from_pause := false
var sound_panel: CanvasLayer
var _sound_from_pause := false
var home_dbg_k := -1.0   # >= 0 : le debug impose l'avancement du travelling de l'accueil (0 = page 1, 1 = page 2)
var trailer: Control  # mode trailer (F8) : riders, caméras et ralentis réglés d'avance, export 4K 60
var studio: Control   # Ciné Studio (F6) : keypoints, orbite, caméra libre, flou, export TikTok
var _studio_from_pause := false
var free_cam: Control   # caméra libre de debug (Ctrl+T, F7) : toute la map
var _free_cam_from_pause := false
const VideoRecScript := preload("res://scripts/player/video_rec.gd")
var _rec_on := false   # prise de la touche B en cours
var rec: Control   # enregistrement vidéo (touche B), scripts/player/video_rec.gd
const TutorialScript := preload("res://scripts/game/tutorial.gd")
const WalletScript := preload("res://scripts/core/wallet.gd")
var _onboarding := false   # tutoriel du tout premier lancement : sortie vers l'accueil, FINS à 0
const RaceSky := preload("res://scripts/game/race_sky.gd")
const TournamentScript := preload("res://scripts/game/tournament.gd")
var tour := TournamentScript.new()   # mode TOURNOI : manches et classement général
const RaceVictoryScript := preload("res://scripts/game/race_victory.gd")
const SessionBilanScript := preload("res://scripts/game/session_bilan.gd")
const LevelUpFxScript := preload("res://scripts/game/level_up_fx.gd")
const AchievementsScript := preload("res://scripts/game/achievements.gd")
var levelfx: CanvasLayer   # annonces de niveau et de succès (scripts/game/level_up_fx.gd)
const RadioVinylsScript := preload("res://scripts/ui/radio_vinyls.gd")
var radio_vinyls: RadioVinylsScript   # petits vinyles de la radio, affichée quand on change de musique
var achievements: Node     # succès et badges (scripts/game/achievements.gd)
var bilan: CanvasLayer   # bilan de fin de session : FINS et XP gagnés animés (scripts/game/session_bilan.gd)
var victory: Control   # fin de course : écran de victoire + cinématique (scripts/game/race_victory.gd)
var tuto: Control     # tutoriel guidé (scripts/game/tutorial.gd), carte dessinée dans le HUD
const SplitScript := preload("res://scripts/game/split_screen.gd")
const NetGameScript := preload("res://scripts/net/net_game.gd")
var netgame: Node3D   # jeu en réseau local (scripts/net/net_game.gd) : salon, états, planchistes distants
const DeathScreenScript := preload("res://scripts/game/death_screen.gd")
var split: Node       # écran partagé 2 joueurs (scripts/game/split_screen.gd), FREE et RACE
const TUTO_LEVEL := 4  # Brise, 18 nds : assez pour planer, pas trop pour débuter

var mode := "menu"       # menu, free, race, setup
var nazare := false      # mode libre avec houle géante (Nazaré)
var _murk := 0.0          # image bouchée du STORM (post.gdshader murk), fondue à l'entrée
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
var _dying := false             # écran de mort affiché (impact violent) : tout le reste est figé
var _death_screen: Node
var _forecast_from_menu := false
var _map_from_game := false

func _ready() -> void:
	get_tree().node_added.connect(_note_particles)   # avant toute construction (voir _freeze_particles)
	(load("res://scripts/core/shop.gd") as Script).call("split_parts")
	# police du jeu (Barlow Condensed) partout, y compris pour tout texte sans thème explicite
	ThemeDB.fallback_font = UITheme.font()
	# transition commune des changements d'écran (calque du haut, inactive au repos)
	add_child(ScreenTransition.new())
	ScreenTransition.hold = _launch_hold
	var load_layer := CanvasLayer.new()
	load_layer.layer = 10
	add_child(load_layer)
	_loading = LoadingScreen.new()
	load_layer.add_child(_loading)
	_load_lowres(true)
	await get_tree().process_frame
	await get_tree().process_frame
	_pmark("debut _build")
	await _build()
	_pmark("_build fini")
	_loading.finish()
	_loading.finished_free(load_layer)
	# la barre finit de se remplir (au plus 0,35 s, remi 13 déc. : chargement trop long) avant de découvrir le menu
	var wait_t := 0.0
	while is_instance_valid(_loading) and _loading._shown < 0.999 and wait_t < 0.35 and not OS.get_cmdline_user_args().has("shot"):
		await get_tree().process_frame
		wait_t += get_process_delta_time()
	built = true
	if OS.get_cmdline_user_args().has("shot"):
		menu.show_main()
		if sfx:
			sfx.release_ambience()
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

func _menu_progress(k: float, text: String) -> void:
	await _step(k, text)

func _home_wanted() -> bool:
	var pend := Terrain.pending_page
	if pend.begins_with("launch:"):
		return false
	if pend == "" and not _shot_mode and not OS.get_cmdline_user_args().has("shot") and TutorialScript.onboarding_pending():
		return false
	return true

func _home_prebuild() -> void:
	if not HOME_3D or home != null or not _home_wanted() or not HOME_SEA:
		return
	home = HomeSeaScript.new()
	home.visible = false
	add_child(home)
	var n := 0
	var step := func() -> void:
		n += 1
		await _step(0.975 + 0.02 * float(n) / 6.0, "Décor de l'accueil")
	await home.setup_async(self, step)

## Zodiacs et dauphins construits puis montrés quelques images derrière l'écran de chargement : avant, tout se
## faisait en pleine partie, au moment de l'apparition (remi, 26 déc. : chute de FPS).
func _events_warmup() -> void:
	while zodiacs.prepare():
		await _step(0.99, "Zodiacs et dauphins")
	var n := 0
	while dolphins.prepare():
		n += 1
		if n % 4 == 0:
			await _step(0.99, "Zodiacs et dauphins")
	for i in 3:
		var cam := get_viewport().get_camera_3d().global_transform
		zodiacs.warm_up(cam, true)
		dolphins.warm_up(cam, true)
		storm_fx.warm_up(cam, true)
		await _step(0.99, "Zodiacs et dauphins")
	zodiacs.warm_up(Transform3D.IDENTITY, false)
	dolphins.warm_up(Transform3D.IDENTITY, false)
	storm_fx.warm_up(Transform3D.IDENTITY, false)

func _home_warmup() -> void:
	if (HOME_3D and home == null) or not _home_wanted() or _menu_demo:
		return
	_menu_demo_start()
	for i in 4:
		_menu_scene(0.016)
		await _step(0.995, "Mise en scène")

## Avance l'écran de chargement et laisse une image s'afficher.
## remi 22 déc. (chargement saccadé, bloqué sur la dernière image) : le 3D est rendu en petit derrière
## l'écran de chargement (il est entièrement masqué, inutile de payer les pixels, la barre avance à
## chaque image), puis la résolution du réglage est rendue avant l'accueil.
## remi 23 déc. (liseré blanc autour du rider) : le FSR 1 de Godot applique un filtre de netteté (RCAS)
## réglé à 0,2 par défaut (le plus net = 0). Sur un bord sombre contre une mer très contrastée il
## déborde et dessine un contour clair d'un pixel. Plus la valeur est haute, moins il y en a
## (la netteté est divisée par 2 à chaque +1,0). 0,2 = ancien rendu, 2,0 = quasi sans netteté.
const FSR_SHARPNESS := 1.5
var _lowres := false
func _load_lowres(on: bool) -> void:
	if OS.get_cmdline_user_args().has("shot"):
		return
	var vp := get_viewport()
	if on:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 0.25
	else:
		var rs := PerfLog.start_scale(float(Settings.get_q("render_scale")))
		vp.scaling_3d_scale = rs
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if rs < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
		vp.fsr_sharpness = FSR_SHARPNESS
	_lowres = on

## Chronomètre du chargement : WINDRUSH_LOADLOG=1 (variable d'environnement) écrit chaque bloc
## dans la sortie ("LOADPROBE temps total, durée du bloc, repère").
var _pt0 := 0
var _ptl := 0
var _plog := OS.get_environment("WINDRUSH_LOADLOG") != "" or OS.is_debug_build()   # 23 déc. : temps de chargement dans user://logs/godot.log
func _pmark(lbl: String) -> void:
	if not _plog:
		return
	var n := Time.get_ticks_usec()
	if _pt0 == 0:
		_pt0 = n
		_ptl = n
	print("LOADPROBE %7.0f ms  (+%6.0f)  %s" % [(n - _pt0) / 1000.0, (n - _ptl) / 1000.0, lbl])
	_ptl = n

func _step(k: float, text: String) -> void:
	_pmark(text)
	if _loading:
		_loading.set_step(k, text)
	await get_tree().process_frame
	# photos du chargement qui tournent : fondu joué ici, entre deux étapes (pas en mode capture)
	if is_instance_valid(_loading) and _loading.swap_due() and not OS.get_cmdline_user_args().has("shot"):
		await _loading.swap()

func _build() -> void:
	# remi 16 déc. : au lancement du jeu, l'accueil est à Port Gwen, la map par défaut
	# (Hookoka et Dakala sont verrouillées, Frénétrat retirée) ; un changement de map
	# recharge la scène
	if Terrain.map_id == "":
		Terrain._set_id(Terrain.DEFAULT_MAP)
	Terrain.load_choice()
	# remi 22 déc. : la scène de Port Gwen (~1 s conteneur, ~3,5 s PC, bloquait tout) se charge
	# dans un fil de fond pendant le ciel ; l'étape du relief attend sans figer l'écran
	var porz_path := ""
	if Terrain.is_porz():
		porz_path = Terrain.PG.SCENE
		ResourceLoader.load_threaded_request(porz_path)
	await _step(0.03, "Ciel de traîne et lumière")
	sky = SkyEnv.new()
	add_child(sky)
	sky.build()
	var relief_txt := "Relief de la côte, falaises et rochers"
	if Terrain.is_dakala():
		relief_txt = "Dunes, mesas et lagon"
	elif Terrain.is_hookoka():
		relief_txt = "Criques, récif et montagne"
	elif Terrain.is_porz():
		relief_txt = "Îles, granit et mouillages"
	await _step(0.08, relief_txt)
	# 23 déc. (remi : "ça reste bloqué là") : au premier lancement d'une map le pilote compile ses shaders (~2 min) ;
	# la barre avance avec la scène et le temps écoulé au lieu de rester figée
	var porz_prog := []
	var porz_t0 := Time.get_ticks_msec()
	while porz_path != "" and ResourceLoader.load_threaded_get_status(porz_path, porz_prog) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if is_instance_valid(_loading) and not porz_prog.is_empty():
			var el := (Time.get_ticks_msec() - porz_t0) / 1000.0
			_loading.set_step(lerpf(0.08, 0.6, clampf(maxf(float(porz_prog[0]) * 0.6, el / (el + 40.0)), 0.0, 1.0)), relief_txt)
		await get_tree().process_frame
	terrain = Terrain.new()
	add_child(terrain)
	terrain.build()
	map_texture = terrain.map_tex
	map_rect = terrain.depth_rect()

	await _step(0.3, "Vent et risées")
	wind = Wind.new()
	wind.terrain = terrain
	waves = WaveField.new()
	waves.terrain = terrain
	waves.wind = wind
	waves.shore_on = Settings.get_q("shore_waves")
	waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)

	await _step(0.34, "Houle, clapot et écume")
	ocean = Ocean.new()
	add_child(ocean)
	ocean.setup(waves, terrain, wind)

	await _step(0.4, "Balises et bouées" if Terrain.is_dakala() or Terrain.is_porz() else ("Rochers de lave et hautes herbes" if Terrain.is_hookoka() else "Phare et blocs de granit"))
	props = Props.new()
	add_child(props)
	props.build(terrain)
	var phares := Props.Phares.new()
	add_child(phares)
	phares.setup(terrain, sky)
	rock_surf = RockSurfScript.new()
	add_child(rock_surf)
	rock_surf.setup(self)
	dolphins = DolphinEventScript.new()
	add_child(dolphins)
	dolphins.setup(self)
	storm_fx = StormFx.new()
	add_child(storm_fx)
	storm_fx.setup(self)

	await _step(0.58, "Planche, voile et planchiste")
	player = Windsurfer.new()
	add_child(player)
	player.setup(self)
	player.notify.connect(_on_player_notify)
	player.sound.connect(_on_sound)
	player.feel.connect(func(a: float) -> void: camera.impulse(a))
	player.surge.connect(func(a: float) -> void: camera.surge(a))
	player.died.connect(_on_died)
	player.killed.connect(_on_killed)
	player.fell_fins.connect(func(lost: int) -> void: hud.add_fins_loss(lost))

	camera = CameraRig.new()
	camera.player = player
	camera.waves = waves
	camera.main = self
	add_child(camera)
	camera.current = true
	split = SplitScript.new()
	split.name = "SplitScreen"
	add_child(split)
	split.setup(self)
	netgame = NetGameScript.new()
	add_child(netgame)
	netgame.setup(self)

	zodiacs = ZodiacFleet.new()
	add_child(zodiacs)
	zodiacs.setup(self)
	ferries = FerryFleetScript.new()
	add_child(ferries)
	ferries.setup(self)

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

	await _step(0.66, "Bouées de régate et sons")
	race = Race.new()
	add_child(race)
	race.setup(self)
	sargasses = load("res://scripts/world/sargassum.gd").new()
	add_child(sargasses)
	sargasses.setup(self)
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

	await _step(0.7, "Les autres planchistes")
	crowd = AiCrowd.new()
	add_child(crowd)
	crowd.setup(self)
	# un planchiste par étape (~0,16 s chacun au conteneur) : la barre avance entre deux
	var n_ai := crowd.count_wanted()
	for i in n_ai:
		crowd.build(i + 1)
		await _step(0.7 + 0.16 * float(i + 1) / float(n_ai), "Les autres planchistes")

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
	post_mat.set_shader_parameter("lens_map", weather.lens.texture())
	post_layer.add_child(post)

	await _step(0.88, "Instruments")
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
	tuto.finish_requested.connect(to_menu)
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
	menu.defer_build = true   # construit par étapes juste après (écran de chargement qui avance)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(menu)
	menu.start_free.connect(start_free)
	menu.start_race.connect(start_race)
	menu.start_storm.connect(start_storm)
	menu.start_wing.connect(start_wing)
	menu.open_forecast.connect(_open_forecast)
	menu.resume.connect(_resume)
	menu.restart.connect(_restart)
	menu.quit_to_menu.connect(to_menu)
	menu.open_setup.connect(_open_setup)
	await menu._build(_menu_progress)
	await _step(0.96, "Équipement")
	Gear.warm()   # images lourdes des planches possédées : sinon premier passage à GEAR bloqué
	setup_panel = SetupPanel.new()
	setup_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(setup_panel)
	setup_panel.set_estimator(_estimate_gear)
	setup_panel.set_forecast_source(_forecast_rows)
	setup_panel.done.connect(_setup_done)
	setup_panel.back.connect(_setup_back)
	setup_panel.shop.connect(_setup_to_shop)
	setup_panel.customize.connect(_setup_to_custom)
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
	# mode réglage (F4) : même calque que le mode photo, inactif il ne tourne pas
	tune = TuneModeScript.new()
	tune.main = self
	tune.camera = camera
	photo_layer.add_child(tune)
	tune.closed.connect(_on_tune_closed)
	# Ciné Studio (F6) : même calque, inactif il ne tourne pas
	studio = CineStudioScript.new()
	studio.main = self
	studio.camera = camera
	photo_layer.add_child(studio)
	studio.closed.connect(_on_studio_closed)
	# mode trailer (F8) : plans de bande-annonce, même calque, inactif il ne tourne pas
	trailer = TrailerModeScript.new()
	trailer.main = self
	trailer.camera = camera
	photo_layer.add_child(trailer)
	# caméra libre de debug (Ctrl+T / F7) : même calque, inactive elle ne tourne pas
	free_cam = FreeCamScript.new()
	free_cam.main = self
	free_cam.camera = camera
	photo_layer.add_child(free_cam)
	free_cam.closed.connect(_on_free_cam_closed)
	# debug de l'accueil : inactif il ne tourne pas
	home_dbg = HomeDebugScript.new()
	home_dbg.main = self
	add_child(home_dbg)
	# réglage des matériaux de la map : réapplique les réglages enregistrés, puis reste inactif
	mapt = MapTuneScript.new()
	mapt.main = self
	add_child(mapt)
	mapt.closed.connect(_on_maptune_closed)
	mapt.apply_saved()
	# réglage des sons : inactif il ne tourne pas
	sound_panel = SoundPanelScript.new()
	sound_panel.main = self
	add_child(sound_panel)
	sound_panel.closed.connect(_on_sound_panel_closed)
	# enregistrement vidéo : calque au-dessus de tout, inactif il ne tourne pas
	VideoRecScript.ensure_action()
	var rec_layer := CanvasLayer.new()
	rec_layer.layer = 4
	add_child(rec_layer)
	rec = VideoRecScript.new()
	rec.main = self
	rec_layer.add_child(rec)
	# fin de course : écran de victoire et cinématique (au-dessus du HUD, sous les menus)
	var vic_layer := CanvasLayer.new()
	vic_layer.layer = 1
	add_child(vic_layer)
	victory = RaceVictoryScript.new()
	victory.main = self
	victory.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vic_layer.add_child(victory)
	bilan = SessionBilanScript.new()
	add_child(bilan)
	levelfx = LevelUpFxScript.new()
	add_child(levelfx)
	radio_vinyls = RadioVinylsScript.new()
	radio_vinyls.main = self
	add_child(radio_vinyls)
	achievements = AchievementsScript.new()
	add_child(achievements)
	achievements.setup(self, levelfx)
	bilan.begin()

	# (PerfLog est ajouté tout à la fin, après le chargement : il lit l'échelle de rendu)
	# défis du jour, records, statistiques et fantôme (RACE, VITESSE) : observe le joueur
	progress = preload("res://scripts/game/progress.gd").new()
	add_child(progress)
	progress.setup(self)
	Settings.changed.connect(_on_setting_changed)
	_apply_quality()
	# volumes des Réglages (les bus de son viennent d'être créés par sfx.gd)
	Settings.apply_audio()
	player.respawn(free_spawn())
	player.visible = false

	# remi 22 déc. : décor de l'accueil (bouée, planchistes du fond) construit ici, derrière l'écran de
	# chargement et par étapes, au lieu d'un bloc de ~1,3 s (conteneur) figé sur la dernière image
	# après la barre pleine ; puis l'accueil est mis en scène quelques images (rendu en petit) pour que
	# les shaders se compilent sous l'écran de chargement et non au dévoilement. Pas pour un lancement
	# direct (tutoriel de départ, session après un changement de map) : l'accueil n'est pas montré.
	_load_lowres(true)
	await _home_prebuild()
	await _events_warmup()
	await _home_warmup()
	_load_lowres(false)
	_pmark("accueil pret")
	perf = PerfLog.new()
	add_child(perf)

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

## Départ du mode FREE sur la plage (remi 17 déc.) : le joueur apparaît sur le sable, à 10 m de
## l'eau, face à la mer ; il avance seul jusqu'à l'eau (BEACH_WALK m/s), puis la session continue
## comme avant (cap de départ habituel, planche à l'eau). Port Gwen seulement (plage de sable
## la plus proche du départ habituel) ; ailleurs, ou si rien de sûr n'est trouvé : départ en mer.
const BEACH_DIST := 10.0     # distance spawn -> ligne d'eau (m)
const WATER_SPAWN_DEPTH := 1.6  # fond mini au départ (m)
const BEACH_WALK := 1.9      # vitesse de marche vers l'eau (m/s)
var _beach_walk := false
var _beach_dir := Vector3(0, 0, -1)
var _beach_yaw := 0.0
var _beach_t := 0.0

func _beach_spawn() -> Dictionary:
	if not Terrain.is_porz() or (Terrain.is_bretagne() and Terrain.PG_BRETAGNE.depart != "grande_plage"):
		return {}
	var fs: Vector3 = Terrain.free_spawn_pos()
	var best := {}
	var best_d := 1.0e12
	var shore_of := func(x: float) -> float: return Terrain.PG.shore_z(x)
	for i in range(-45, 46):
		var x := fs.x + float(i) * 12.0
		if Terrain.PG.beach_k(x) < 0.6:
			continue
		var sz: float = shore_of.call(x)
		# ligne d'eau : premier point émergé en venant du large (le large est vers -z)
		var zw := NAN
		var z := sz - 60.0
		while z < sz + 60.0:
			if terrain.height(x, z) > 0.0:
				zw = z
				break
			z += 1.0
		if is_nan(zw):
			continue
		var sp := Vector3(x, 0.0, zw + BEACH_DIST)
		var h0: float = terrain.height(sp.x, sp.z)
		if h0 < 0.3 or h0 > 3.0:
			continue
		if not Terrain.play_bounds().grow(-60.0).has_point(Vector2(sp.x, sp.z)):
			continue
		# chemin libre : le sol descend sans bosse (pas de rocher) jusqu'à 1 m de fond à 25 m de la ligne d'eau
		var ok := true
		var prev := h0
		var zz := sp.z
		while zz > zw - 25.0:
			zz -= 1.0
			var hh: float = terrain.height(x, zz)
			if hh > prev + 0.35:
				ok = false
				break
			prev = hh
			if absf(terrain.height(x + 1.8, zz) - hh) > 0.9 or absf(terrain.height(x - 1.8, zz) - hh) > 0.9:
				ok = false
				break
		if not ok or prev > -1.0:
			continue
		var d := absf(x - fs.x)
		if d < best_d:
			best_d = d
			best = {"pos": Vector3(x, h0, sp.z), "yaw": 0.0}
	return best

## Remplace le départ en mer par le départ sur la plage (appelé après player.respawn dans FREE).
func _beach_start() -> void:
	_beach_walk = false
	var bs := _beach_spawn()
	if bs.is_empty():
		return
	var sea := free_spawn()
	_beach_yaw = float(sea.get("yaw", 0.0))
	# remi 19 déc. : on apparaît à l'eau (1,6 m de fond mini), près de la plage, plus sur le sable
	var bx: float = bs["pos"].x
	var bz: float = bs["pos"].z
	var wz := NAN
	var zz := bz
	while zz > bz - 90.0:
		zz -= 1.0
		if terrain.height(bx, zz) < -WATER_SPAWN_DEPTH:
			wz = zz - 4.0
			break
	if not is_nan(wz) and terrain.height(bx, wz) < -WATER_SPAWN_DEPTH:
		bs = {"pos": Vector3(bx, 0.0, wz), "yaw": _beach_yaw}
		player.respawn(bs)
		player.pos.y = 0.0
		camera.reset()
		return
	player.respawn(bs)
	player.pos.y = float(bs["pos"].y)
	_beach_dir = Vector3(0, 0, -1)
	_beach_walk = true
	_beach_t = 0.0

## Marche jusqu'à l'eau (avant player.tick) : avance vers la mer, évite l'« Échoué sur la plage »,
## et rend la main au cap de départ habituel dès qu'il y a 70 cm d'eau sous la planche.
func _beach_walk_step(dt: float) -> void:
	if not _beach_walk:
		return
	if mode != "free":
		_beach_walk = false
		return
	_beach_t += dt
	player.beach_t = 0.0
	var p: Vector3 = player.pos
	var h: float = terrain.height(p.x, p.z)
	if h < -0.7 or _beach_t > 30.0:
		_beach_walk = false
		player.yaw = _beach_yaw
		player.vh = Vector3.ZERO
		camera.reset()
		return
	player.vh = Vector3.ZERO
	player.pos = Vector3(p.x + _beach_dir.x * BEACH_WALK * dt, maxf(h, 0.0) if h > 0.0 else p.y, p.z + _beach_dir.z * BEACH_WALK * dt)

## Sport choisi dans le menu (remi 16 déc.) : "windsurf", "windfoil" ou "wingfoil".
func _sport() -> String:
	return str(GameMenu.sport)

## Règle le matériel du sport avant de lancer une session : windfoil = planche de foil imposée,
## wingfoil = wing à main (le gréement se règle seul dans start_wing), planche à voile = la sienne.
func _apply_sport() -> void:
	match _sport():
		"windfoil":
			_foil_take()
		"wingfoil":
			_foil_restore()
			_wing_next = true
		_:
			_foil_restore()

## FREE : balade libre sur la map choisie, météo tirée au hasard (de petit temps à grand frais).
func start_free(level: int = -1) -> void:
	if _sport() == "wingfoil":
		start_wing(level)
		return
	_apply_sport()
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
	_beach_start()
	crowd.start_free()
	camera.reset()
	split.on_mode_started()

## WINGFOIL (remi 14 déc.) : balade libre en wing à main sur la map en cours, matériel choisi
## selon le vent (wing SHOTSAIL, BABOU SKYWING) ; les autres planchistes restent en windsurf.
var _wing_next := false
func start_wing(level: int = -1) -> void:
	_foil_restore()
	_map_wind()
	disc.stop()
	_set_storm(false)
	_set_nazare(false)
	race.stop()
	mode = "free"
	_wing_next = true
	_enter_game()
	weather.set_level(level if level >= 0 else (int(Settings.meteo) if Settings.meteo_custom else randi_range(3, 6)))
	if not Settings.meteo_custom:
		weather.min_level = 3
	player.set_wing(true)
	player.respawn(free_spawn())
	crowd.start_free()
	camera.reset()
	split.on_mode_started()

## Départ du tutoriel : le point d'eau le plus loin de toute terre, avec de la place devant (au travers).
const TUTO_RUN := 900.0        # m d'eau libre devant le départ
const TUTO_NORD := 1000.0      # m au-delà de la limite nord : la mer y est libre, et « Trop au large » se tait
static var _tuto_spots := {}   # map et vent -> départ (cherché une seule fois)
func _tuto_spawn() -> Dictionary:
	var to := Settings.wind_to_dir()
	var key := "%s|%d" % [Terrain.map_id, roundi(rad_to_deg(to.angle()))]
	if _tuto_spots.has(key):
		return _tuto_spots[key]
	var pb := Terrain.play_bounds()
	var land := PackedVector2Array()
	var x := pb.position.x
	while x <= pb.end.x:
		var z := pb.position.y
		while z <= pb.end.y:
			if terrain.height_fast(x, z) > -3.0:
				land.append(Vector2(x, z))
			z += 60.0
		x += 60.0
	for o: Array in props.obstacles:
		land.append_array([o[0], o[1]])   # segment : ses deux bouts
	var inner := pb.grow_side(SIDE_TOP, TUTO_NORD)
	var best := -1.0
	var out := free_spawn()
	for sg: float in [1.0, -1.0]:
		var dv := (-to).rotated(deg_to_rad(100.0) * sg)
		x = inner.position.x
		while x <= inner.end.x:
			var z := inner.position.y
			while z <= inner.end.y:
				var s := Vector2(x, z)
				z += 150.0
				var e := s + dv * TUTO_RUN
				if not inner.has_point(e):
					continue
				var near := INF
				for l in land:
					near = minf(near, l.distance_squared_to(Geometry2D.get_closest_point_to_segment(l, s, e)))
					if near <= best:
						break
				if near > best:
					best = near
					out = {"pos": Vector3(s.x, 0.0, s.y), "yaw": atan2(-dv.x, -dv.y)}
			x += 150.0
	_tuto_spots[key] = out
	return out

## Eau plate du tutoriel : ni houle ni zone de vagues, juste des rides. Rendue par _tuto_stop.
func _tuto_sea(on: bool) -> void:
	waves.swell_boost = 0.0 if on else 1.0
	waves.swell_zone = 0.0 if on else 1.0
	waves.chop = 0.15 if on else 1.0
	waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	if ocean:
		ocean.update_waves()

## TUTORIEL : Brise régulière (pas de dérive de la météo), voile conseillée imposée, pas
## d'autres planchistes, très au large sur eau plate, départ à l'eau pour commencer par le waterstart.
func start_tutorial() -> void:
	_foil_restore()
	split.stop()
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
	ModeGear.apply("free", kts, 0.0)
	ModeGear.leave()
	player.apply_gear()
	var want := AiGear.ideal_m2(70.0, kts)
	var sail: float = Settings.SailSizes.nearest(Settings.sail_model, want, AiGear.SIZES)
	player.area = sail
	player.rig.configure(sail, Settings.outhaul, Settings.sail_model)
	_tuto_sea(true)
	tuto.auto_exit = _onboarding
	tuto.start()
	player.respawn(_tuto_spawn())
	player._safe_hist.clear()
	# à l'eau, voile à plat de son côté : comme après une chute
	player.state = Windsurfer.S.FALL
	player._fall_reset()
	# respawn() ne change que pos : sans ce recalage le noeud (donc la caméra et le rider) restait
	# à l'ancien endroit tant que la simulation attend (écran de lancement)
	player.global_position = player.pos
	player.tick(0.016)
	camera.reset()
	camera.follow(0.016)

## Mode Nazaré : mode libre sur une houle géante qui arrive en séries.
func start_nazare() -> void:
	split.stop()
	disc.stop()
	crowd.stop()
	_set_storm(false)
	race.stop()
	mode = "free"
	_enter_game()
	_set_nazare(true)
	player.respawn(free_spawn())
	camera.reset()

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

## Météo et heure de la course ou du tournoi en cours (RaceSky.draw) ; vide : celles des réglages.
var race_sky := {}

## Tirage au lancement. Le fantôme n'a de sens qu'avec le même vent : seuls le ciel et l'heure changent.
func _race_sky_draw() -> void:
	var lv := GameMenu.race_meteo
	if lv < 0 and GameMenu.tour_n == 0 and preload("res://scripts/game/progress.gd").ghost_on:
		lv = int(Settings.meteo)
	race_sky = RaceSky.draw(lv, GameMenu.race_moment)

## Nouvelle course sans repasser par le matériel : autre ciel, autre heure, même vent (la voile est choisie pour lui).
func _race_sky_again() -> void:
	if not race_sky.is_empty():
		race_sky = RaceSky.draw(int(race_sky.level), GameMenu.race_moment)

func _race_weather() -> void:
	if race_sky.is_empty():
		weather.set_level(int(Settings.meteo))
		return
	weather.set_level(int(race_sky.level))
	weather.ciel_tire = int(race_sky.ciel)
	weather.tenue = true
	weather.snap()
	hour = clampf(SkyEnv.MOMENT_H[int(race_sky.moment)], 9.0, 18.9)

## Fin de la course : la météo et l'heure du joueur reviennent.
func _race_sky_end() -> void:
	if race_sky.is_empty():
		return
	race_sky = {}
	weather.set_level(int(Settings.meteo))
	sky.set_moment(int(Settings.moment))

func start_race() -> void:
	race.venue = {}
	race.heat = ""
	if tour.active:   # avant _map_wind : le tirage de la manche fixe aussi le vent
		tour.setup_race(race, _sport())
	_map_wind()
	if menu and "race_format" in menu and not tour.active:
		race.format = menu.race_format
	# STORM DOWNWIND : le parcours du Downwind Slalom, dans la mer et le vent du Storm
	race.storm = race.format == "storm" and _sport() == "windsurf"
	if race.format == "storm":
		race.format = "downwind"
	# windfoil et wingfoil : une seule course, le Foil Race (le wingfoil part contre des IA en windfoil)
	if _sport() != "windsurf":
		race.format = "foil"
	if _sport() == "wingfoil":
		_apply_sport()
	elif race.format == "foil":
		_foil_take()
	else:
		_foil_restore()
	disc.stop()
	_set_storm(false)
	_set_nazare(false)
	_race_weather()
	mode = "race"
	_enter_game()
	if not race_sky.is_empty():
		sky.set_moment(int(race_sky.moment))
	if race.storm:   # après _enter_game, qui remet la mer du joueur à la place de celle des menus
		_storm_race = true
		_storm_env(true)
	race.start()
	player.respawn(race.get_spawn())
	var lvl := int(Settings.q.get("ai_race", 2))
	# un tournoi et une partie en réseau simulée se courent toujours contre des IA
	crowd.start_race(maxi(lvl, 1) if tour.active or not crowd.cast.is_empty() else lvl)
	camera.reset()
	split.on_mode_started()
	_race_helmets(race.format == "foil")

## Casque pour tous en course de foil (joueur, second joueur, IA et joueurs en ligne), tenue normale sinon.
func _race_helmets(on: bool) -> void:
	var ws := [player, split.p2 if split != null else null]
	if crowd != null:
		ws.append_array(crowd.riders)
	if netgame != null:
		ws.append_array(netgame._avatars.values())
	for w in ws:
		if w != null and is_instance_valid(w) and w.rider != null and w.rider.has_method("set_race_helmet"):
			w.rider.set_race_helmet(on)

## STORM CHALLENGE : coup de vent forcé en tempête, grosses vagues de bord, ciel noir et pluie ;
## départ devant la plage et 3 minutes pour marquer un maximum de points en figures.
func start_storm() -> void:
	_foil_restore()
	split.stop()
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
	_apply_sport()
	split.stop()
	_map_wind()
	race.stop()
	crowd.stop()
	_set_storm(false)
	_set_nazare(false)
	mode = "free"
	_enter_game()
	disc.start(id)
	camera.reset()

## Niveau de météo du Storm : Grand frais par défaut, ou celui choisi dans Réglages s'il souffle plus fort
## (avant, une brise choisie pour FREE donnait une tempête à 20 nœuds).
func _storm_level() -> int:
	return maxi(int(Settings.meteo), 6) if Settings.meteo_custom else 6

## STORM DOWNWIND en cours : la tempête sans le défi de figures. Coupée par _set_storm(false), comme le Storm.
var _storm_race := false

func _set_storm(on: bool) -> void:
	if _storm_race and not on:
		_storm_race = false
		_storm_env(false)
	if storm == on:
		return
	storm = on
	if not on:
		challenge.stop()
	# remi 16h50 : plus de sticker du logo sur la voile (on le revoyait en petit après l'intro)
	if player and player.rig:
		player.rig.set_sticker(null)
	_storm_env(on)

## Mer, ciel, vent et petite voile de la tempête (on), ou ceux du joueur.
func _storm_env(on: bool) -> void:
	waves.shore_on = true if on else Settings.get_q("shore_waves")
	# remi 16h22 : vagues bien plus grosses, tempête plus forte, plus de brume
	# remi 20h58 : le Storm était trop gentil -> houle et shorebreak bien plus gros, clapot fort
	# remi 13 déc. soir : encore plus déchaîné -> la plus grosse houle, bien plus longue, plus de clapot
	waves.swell_boost = 1.65 if on else 1.0
	# 1er janv. (remi : on doit ressentir la peur, des vagues énormes) : la houle de 390 m, trop longue pour se
	# voir, laisse la place à des lames raides et croisées de 8 à 15 m (WaveField.rage)
	waves.rage = 1.0 if on else 0.0
	waves.swell_long = 1.35 if on else 1.0
	waves.surf = 1.6 if on else 1.0
	waves.chop = 1.4 if on else 1.0
	if sky:
		sky.set_mist(1.0 if on else 0.0)
		# remi 13 déc. soir : encore plus dégradé (on voit moins loin, flou, sale)
		sky.set_murk(1.0 if on else 0.0)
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
	if victory != null:
		victory.stop()
	_tuto_stop()
	if mode != "race":
		_race_sky_end()
	# la mer plate de l'accueil est rendue avant que le mode règle la sienne
	_menu_demo_stop()
	paused = false
	menu.hide_all()
	forecast.visible = false
	hud.visible = true
	_race_helmets(false)
	player.visible = true
	player.score = 0
	player.max_speed = 0.0
	# mode WINGFOIL : seulement si on le lance (start_wing) ou qu'on y revient (pause)
	player.set_wing(_wing_next)
	_wing_next = false
	if not _shot_mode and intro:
		camera.play_intro(hud)
	# en réseau tout le monde part au même instant : pas d'attente
	_hold_ms = -1 if netgame != null and netgame.in_session() else Time.get_ticks_msec()
	_hold_total = 0
	_hold_pipes = -1
	_hold_calm = 0
	_hold_n = 0
	_hold_fit = false

## remi 25 déc. (3 à 4 s de freeze au début d'un mode) : le spot de départ se remplissait en pleine partie,
## un rider à la fois, et les shaders de la session se compilaient à la première image visible. Tout se
## fait maintenant à couvert ; ScreenTransition n'ouvre l'écran que lorsque ceci renvoie 1.
const HOLD_CALM := 5         # images de suite sans nouveau shader
const HOLD_MAX_MS := 6000    # attente maxi des shaders
var _hold_ms := -1           # -1 : rien à préparer
var _hold_total := 0
var _hold_pipes := -1
var _hold_calm := 0
var perf: PerfLog            # résolution dynamique, réglée à couvert avant de découvrir la map
var _hold_fit := false       # shaders prêts, résolution en cours d'ajustement
var _hold_n := 0             # images passées à attendre les shaders
func _launch_hold() -> float:
	if _hold_ms < 0:
		return 1.0
	if mode != "free" and mode != "race":
		_hold_ms = -1
		_hold_events(false)
		return 1.0
	if _hold_pipes < 0:
		var left: int = crowd.spots.prime() if crowd.mode == "free" and crowd.spots != null else 0
		_hold_total = maxi(_hold_total, left)
		if left > 0:
			return 0.7 * (1.0 - float(left) / float(_hold_total))
		_hold_ms = Time.get_ticks_msec()
	if _hold_fit:
		if perf != null and not perf.fit():
			return 0.97
		_hold_ms = -1
		return 1.0
	var n := 0
	for m in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
			Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(Performance.get_monitor(m))
	_hold_calm = _hold_calm + 1 if n == _hold_pipes else 0
	_hold_pipes = n
	_hold_n += 1
	if _hold_calm >= HOLD_CALM or (_hold_n > HOLD_CALM and Time.get_ticks_msec() - _hold_ms > HOLD_MAX_MS):
		_hold_fit = true
		_hold_events(false)
		if perf != null:
			perf.fit_begin()
		return 0.96
	return 0.7 + 0.05 * float(_hold_calm)

## Zodiacs et dauphins dessinés une fois devant la caméra de la partie, encore à couvert. Ils l'étaient seulement
## pendant le chargement, dans le décor de l'accueil : leur ombre et leurs gerbes se préparaient donc encore à leur
## première apparition en jeu (remi, 1er janv. : « freeze quand ya des dauphins »).
var _hold_ev := false
func _hold_events(on: bool) -> void:
	if not on and not _hold_ev:
		return
	_hold_ev = on
	var cam := camera.global_transform if on else Transform3D.IDENTITY
	zodiacs.warm_up(cam, on)
	dolphins.warm_up(cam, on)

## Pendant cette attente la partie ne tourne pas : rider, IA et caméra sont seulement mis à leur place de
## départ, pour que ce qui sera visible soit dessiné (donc compilé) d'avance. L'intro caméra attend.
func _hold_view() -> void:
	# deux pas de simulation : ils créent sillage, embruns et poses, compilés eux aussi à couvert
	if _hold_n in [1, 2] and not paused:
		player.tick(1.0 / 60.0)
		crowd.tick(1.0 / 60.0)
	player.global_position = player.pos
	for w: Windsurfer in crowd.riders:
		if w.visible:
			w.global_position = w.pos
	var it: CameraIntro = camera.intro
	var playing := it != null and it.active
	if playing:
		it.active = false
	camera.follow(1.0 / 60.0)
	if playing:
		it.active = true
		it._idle = 0.0
	# la résolution se règle ensuite (_hold_fit) sans eux : elle doit mesurer la vraie scène
	if _hold_ms >= 0 and _hold_pipes >= 0 and not _hold_fit:
		_hold_events(true)

## Arrêt sur image du tutoriel : particules figées et filtre « freeze » du post-traitement.
var _tuto_hold := false
func _tuto_hold_set(on: bool) -> void:
	if on:
		post_mat.set_shader_parameter("freeze", 1.0)
	if on == _tuto_hold:
		return
	_tuto_hold = on
	_freeze_particles(self, on)
	post_mat.set_shader_parameter("freeze", 1.0 if on else 0.0)

## Fin du tutoriel : on rend au joueur son matériel et la dérive normale de la météo.
func _tuto_stop() -> void:
	if tuto == null or not tuto.active:
		return
	tuto.stop()
	_tuto_sea(false)
	weather._next_drift = 240.0
	player.apply_gear()

## Réglages > JEU : vitesse maximum (0 = illimitée) et énergie illimitée, appliquées au joueur
## après sa physique (windsurfer.gd n'est pas touché).
func _game_rules() -> void:
	var cap := float(Settings.max_speed_kts)
	if cap > 0.0 and player.vh.length() > cap * Settings.KTS:
		player.vh = player.vh.normalized() * cap * Settings.KTS
	if Settings.energy_inf and player.energy != null and player.energy.on:
		player.energy.value = 1.0
		player.energy.exhausted = false

func to_menu() -> void:
	# bilan des FINS gagnés pendant la session, puis retour (sauf mort, écran partagé, tutoriel,
	# écran de victoire de course qui a déjà sa propre animation)
	if bilan != null and not _dying and not split.active and not (victory != null and victory.active) \
			and not (tuto != null and tuto.active):
		if bilan.show_bilan(_bilan_title(), true, func() -> void: ScreenTransition.run(_to_menu_now)):
			menu.hide_all()   # le bilan a son propre fond flou : plus rien de la pause dessous
			return
	ScreenTransition.run(_to_menu_now)

func _bilan_title() -> String:
	if mode == "race":
		if tour.active:
			return "Tournoi"
		return race.format_name() if race != null else "Course"
	if disc != null and disc.is_active():
		match str(disc.id):
			"speed": return "Vitesse"
			"wave": return "Vague"
			"tidebull": return "Tide Bull"
			"freestyle": return "Freestyle"
	return "Mode libre"

## Page du menu où l'on revient en quittant une session (remi 12 déc.) : une course ou SPEED
## ramène au choix des courses, FREE et WAVES au choix du mode, le tutoriel à l'accueil.
var _quit_home := false

func _quit_page() -> int:
	if _quit_home:
		return GameMenu.Page.MAIN
	if tuto != null and tuto.active:
		return GameMenu.Page.MAIN
	if mode == "race" or (disc != null and disc.is_active() and str(disc.id) == "speed"):
		return GameMenu.Page.RACES
	if mode == "free":
		return GameMenu.Page.SPORT
	return GameMenu.Page.MAIN

func _loading_done() -> void:
	_pmark("_loading_done")
	if sfx:
		sfx.release_ambience()
	if is_instance_valid(_loading):
		_loading.queue_free()
	# retour d'un changement de map : on rouvre directement le choix du mode
	var pend := Terrain.pending_page
	Terrain.pending_page = ""
	# tout premier lancement : on démarre directement sur le tutoriel, sans passer par l'accueil
	# (un joueur qui a déjà une sauvegarde est marqué « fait » sans rien toucher)
	if pend == "" and not _shot_mode and TutorialScript.onboarding_pending():
		_onboarding = true
		WalletScript.suspended = true
		TutorialScript.onboarding_mark("started")
		start_tutorial()
		return
	if pend == "modes":
		menu._sport_refresh()
		menu._show_now(GameMenu.Page.SPORT)
		return
	# FREE : map chargée -> choix de la météo
	if pend == "free":
		menu.launch_from = GameMenu.Page.FREE
		menu._show_now(GameMenu.Page.FREE)
		return
	# RACE (map choisie ou shuffle), WAVES, STORM : la session part sur la nouvelle map
	if pend.begins_with("launch:"):
		var sig := pend.substr(7)
		menu.launch_from = GameMenu.Page.RACES if (sig == "start_race" or sig == "disc:speed") else GameMenu.Page.SPORT
		menu.race_format = GameMenu.race_fmt
		menu._launch_now(self, sig)
		return
	menu.show_main()

## Change de map : la scène est rechargée (relief, mer, carte, IA), puis le menu des modes revient.
func switch_map(id: String, then: String = "modes") -> void:
	if id == Terrain.map_id:
		return
	Terrain.set_map(id)
	Terrain.pending_page = then
	ScreenTransition.run(func() -> void: get_tree().call_deferred("reload_current_scene"))

func _to_menu_now() -> void:
	if bilan != null:
		bilan.begin()   # la session suivante repart de zéro
	split.stop()
	_foil_restore()
	ModeGear.leave()
	if victory != null:
		victory.stop()
	var page := _quit_page()
	if netgame != null and netgame.active:
		netgame.end()   # on quitte la partie, pas le salon
		page = GameMenu.Page.NET
	if _onboarding and tuto != null and tuto.active:
		_onboarding_finish()   # fin ou « Quitter le tutoriel » du premier lancement
	_tuto_stop()
	race.stop()
	tour.stop()
	crowd.stop()
	disc.stop()
	_set_storm(false)
	_race_sky_end()
	mode = "menu"
	paused = false
	hud.visible = false
	player.visible = false
	menu._show_now(page)

## Fin ou sortie du tutoriel du premier lancement : onboarding fait, FINS remis à 0.
func _onboarding_finish() -> void:
	_onboarding = false
	WalletScript.suspended = false
	WalletScript.reset()
	TutorialScript.onboarding_mark("done")
	TutorialScript.mark("done")

# --- Réglage du matériel ------------------------------------------------------

var _setup_prev_mode := "menu"
var _setup_home := false   # Matériel ouvert depuis l'accueil : VALIDER / RETOUR reviennent à l'accueil

## title, sail_lock, board_lock : contexte d'un lancement (open_launch), vide pour l'accueil et la pause.
func _open_setup(title := "", sail_lock := 0.0, board_lock := "") -> void:
	_setup_from = "pause" if (paused and mode != "menu") else "menu"
	if _setup_from == "menu" and _launch == "":
		_foil_restore()       # Matériel ouvert depuis l'accueil : la planche du joueur
	_setup_prev_mode = mode
	# changement de matériel en pleine session : on retient où l'on était (remi 14 déc.)
	_setup_keep = {"pos": player.pos, "yaw": player.yaw} if _setup_from == "pause" else {}
	mode = "setup"
	menu.hide_all()
	hud.visible = false
	player.visible = false
	_setup_beach(_setup_from != "pause")
	# matériel propre à chaque sport (windsurf, windfoil, wingfoil) ; la planche de foil n'est prise
	# que pour le windfoil, et rendue dès qu'on ouvre le matériel d'un autre sport
	if _setup_from != "pause":
		if _sport() == "windfoil" and not _setup_home:
			_foil_take()
		else:
			_foil_restore()   # CUSTOM (accueil) : toujours la planche à voile du joueur
	setup_panel.set_rack(_setup_home and _setup_from == "menu")
	setup_panel.set_sport(_sport())
	if _setup_on_beach and home != null:
		home.call("set_actors_visible", true)
	camera.h_offset = 0.0
	if title == "":
		board_lock = "foil" if ((_setup_prev_mode == "race" and race.format == "foil") or (_sport() == "windfoil" and _setup_prev_mode != "menu")) else ""
	setup_panel.set_context(title, sail_lock, board_lock)   # avant open : la page n'est remplie qu'une fois
	setup_panel.set_go_label("VALIDER" if _setup_home else "NAVIGUER")
	setup_panel.set_shop_visible(_setup_from != "pause")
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
	var title := "FREE RIDE"
	match sig:
		"start_free":
			# météo choisie par le joueur dans Réglages, sinon tirée au hasard
			_launch_level = int(Settings.meteo) if Settings.meteo_custom else randi_range(4, 6)
			weather.set_level(_launch_level)
			if not Settings.meteo_custom:
				weather.min_level = 4
		"start_race":
			title = "RACE"
			if menu.race_format == "storm" and _sport() == "windsurf":
				weather.storm = 0.85
				weather.set_level(_storm_level())
				_launch_sail = STORM_SAIL_M2
			else:
				_race_sky_draw()   # dès maintenant : la voile se choisit pour ce vent
				_race_weather()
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
	var board_lock := ""
	var foil_race := false
	if sig == "start_race" and menu and "race_format" in menu:
		for r in GameMenu.RACES:
			if r[0] == menu.race_format:
				title = "RACE  ·  " + str(r[1])
		foil_race = menu.race_format == "foil"
		if GameMenu.tour_n > 0:
			title = "TOURNOI  ·  %d MANCHES" % GameMenu.tour_n
	# Foil Race et tout le windfoil : la planche BABOU SKYFISH est imposée
	if foil_race or _sport() == "windfoil":
		_foil_take()
		board_lock = "foil"
		if _sport() == "windfoil":
			title = "WINDFOIL  ·  " + title
	else:
		_foil_restore()
	# planche, voile, aileron ou foil du mode, pour le vent réglé plus haut
	ModeGear.apply(ModeGear.mode_of(sig, _sport(), menu.race_format), Settings.wind_kts, _launch_sail)
	player.apply_gear()
	paused = false
	_open_setup(title + "  ·  " + Terrain.map_name().to_upper(), _launch_sail, board_lock)
	_setup_from = "launch"

func _run_launch() -> void:
	var sig := _launch
	_launch = ""
	match sig:
		"start_free":
			start_free(_launch_level)
		"start_race":
			if GameMenu.tour_n > 0:
				tour.begin(GameMenu.tour_n)
			else:
				tour.stop()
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
	ModeGear.leave()
	_race_sky_end()
	_foil_restore()
	weather.storm = 0.0
	waves.shore_on = Settings.get_q("shore_waves")
	waves.chop = 1.0
	waves.swell_style = ""
	waves.surf = 1.0
	weather.set_level(int(Settings.meteo))
	player.apply_gear()

## Foil Race : le joueur passe en foil le temps de la course. Sa planche d'avant est gardée
## dans Settings.q.foil_keep (sauvée sur disque : si le jeu est fermé en pleine course, elle
## revient au prochain lancement) et remise en sortant de la course.
func _foil_take() -> void:
	if Settings.board_model == "foil":
		return
	if str(Settings.q.get("foil_keep", "")) == "":
		Settings.q["foil_keep"] = "%s|%s" % [Settings.board_model, str(Settings.board_l)]
	Settings.board_model = "foil"
	Settings.board_l = 145.0 if Settings.rider_kg >= 85.0 else 135.0
	Settings.save_cfg()
	player.apply_gear()

func _foil_restore() -> void:
	var keep := str(Settings.q.get("foil_keep", ""))
	if keep == "":
		return
	Settings.q["foil_keep"] = ""
	var parts := keep.split("|")
	if parts.size() == 2 and Settings.board_model == "foil":
		Settings.board_model = parts[0]
		Settings.board_l = float(parts[1])
	Settings.save_cfg()
	if player:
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
## Accueil (remi 12 déc., refait en Bretagne le 16) : crique de granit rose et planchiste qui
## porte son matériel, scène construite par scripts/world/home_scene.gd + home_coast.gd (posée au
## large, sur l'eau profonde, orientée vers l'horizon le plus riche de la map).
const HomeSceneScript := preload("res://scripts/world/home_scene.gd")
## remi 20 déc. : accueil = un seul plan au ras de l'eau, grosse bouée devant, contre-jour,
## planchistes au fond, sans le perso (scripts/world/home_sea.gd). false = ancienne crique.
const HOME_SEA := true
const HomeSeaScript := preload("res://scripts/world/home_sea.gd")
## remi 25 déc. : l'accueil et les menus ont un fond bleu opaque, l'ancienne scène (mer, bouée, planchistes)
## tournait encore derrière. Elle n'est plus construite ni rendue dès que toutes les pages sont en bleu ;
## "home" reste un simple repère (caméra, place du matériel de MY SETUP).
const HOME_3D := not (GameMenu.ALL_BLUE and GameMenu.HomeScreen.HOME_MOSAIC and GameMenu.HomeScreen.HOME_BLUE)
const SetupBgScript := preload("res://scripts/ui/setup_bg.gd")
var home: Node3D
var _menu_demo := false
var _menu_cam_t := 0.0
var _menu_shot := -1
var _menu_anchor := Vector3.ZERO

func _menu_scene(dt: float) -> void:
	if not _menu_demo:
		_menu_demo_start()
	_menu_cam_t += dt
	if home != null:
		home.tick(dt)
	_menu_camera(0, dt)

## Menus : fond bleu posé sous toutes les pages (aussi pendant les transitions et l'ouverture de la carte)
## et rendu 3D principal coupé. Appelé en différé, après tous les _process : au départ d'une session la 3D
## revient dans la même image que le changement de mode, sous la transition.
var _menu_3d_off := false
var _menu_fond: TextureRect

func _menu_3d_sync() -> void:
	# sous l'écran de chargement la 3D reste active : elle y compile ses shaders
	var loading := is_instance_valid(_loading) and not _loading.is_queued_for_deletion()
	var off := not HOME_3D and built and not loading and (mode == "menu" or (mode == "setup" and _setup_on_beach and not _setup_needs_3d()))
	if off:
		if _menu_fond == null:
			_menu_fond = TextureRect.new()
			_menu_fond.texture = SetupBgScript.blue_tex()
			_menu_fond.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_menu_fond.stretch_mode = TextureRect.STRETCH_SCALE
			_menu_fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_menu_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
			_ui_layer.add_child(_menu_fond)
			_ui_layer.move_child(_menu_fond, 0)
		get_viewport().disable_3d = true
	elif _menu_3d_off:
		get_viewport().disable_3d = false
	if _menu_fond != null:
		_menu_fond.visible = off
	_menu_3d_off = off

## MY SETUP montre le matériel monté dans la 3D principale ; MY RACK a son propre atelier.
func _setup_needs_3d() -> bool:
	return setup_panel.has_method("uses_stage") and bool(setup_panel.call("uses_stage"))

## Mer plate pour la scène de l'accueil (remi 16h40) : houle presque nulle, léger clapot, pas de
## vagues de bord. Les réglages de la mer sont rendus en quittant l'accueil.
var _menu_sea_saved := {}
func _menu_sea(on: bool) -> void:
	if on:
		_menu_sea_saved = {"boost": waves.swell_boost, "long": waves.swell_long, "chop": waves.chop, "shore": waves.shore_on}
		waves.swell_boost = 0.35
		waves.swell_long = 1.0
		waves.chop = 0.5
		waves.shore_on = true
	elif not _menu_sea_saved.is_empty():
		waves.swell_boost = _menu_sea_saved.boost
		waves.swell_long = _menu_sea_saved.get("long", 1.0)
		waves.chop = _menu_sea_saved.chop
		waves.shore_on = _menu_sea_saved.shore
		_menu_sea_saved = {}
	else:
		return
	waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	if ocean:
		ocean.update_waves()

func _menu_demo_start() -> void:
	_pmark("accueil: debut")
	_menu_demo = true
	_menu_sea(true)
	var sp := free_spawn()
	player.respawn(sp)
	player.vf = 0.0
	player.vh = Vector3.ZERO
	player.visible = false
	var spot := _menu_cove(sp.get("pos", player.global_position))
	_menu_anchor = spot[0]
	if home == null:
		home = HomeSeaScript.new() if HOME_SEA or not HOME_3D else HomeSceneScript.new()
		add_child(home)
		if HOME_3D:
			home.setup(self)
	if HOME_SEA or not HOME_3D:
		# regard vers le large le plus riche (îles, côte au loin), soleil bas en face
		var face0: Vector3 = spot[1]
		home.place(_menu_anchor, -face0.rotated(Vector3.UP, -0.3))
	else:
		# dos à la mer, face à la terre : la mer et l'horizon sont en fond derrière lui
		home.place(_menu_anchor, spot[1])
	home.visible = true
	if sky != null and sky.env != null:
		_menu_sat = sky.env.adjustment_saturation
		sky.env.adjustment_saturation = _menu_sat * home.MENU_SAT
	_pmark("accueil: pret")
	_menu_dof(true)
	# remi 17 déc. : soleil bas en contre-jour face à la caméra (un peu à droite du cadre), ciel bleu, mer bleue
	var sea_d: Vector3 = home.global_transform.basis * Vector3(0.0, 0.0, -1.0)
	if sky != null:
		sky.set_menu_mood(true, rad_to_deg(atan2(sea_d.x, sea_d.z)) - home.SUN_SIDE_DEG, home.SUN_EL_DEG)
	if ocean != null:
		ocean.set_menu_tint(true)
	if home_dbg != null and not HOME_SEA:
		home_dbg.on_menu_start()   # réapplique les réglages enregistrés du debug de l'accueil

var _menu_sat := 1.0

## Fond flou pendant l'accueil (remi 16 déc.) : le planchiste et le matériel (~5 m) sont nets,
## rochers, côte et horizon passent dans le flou de profondeur de champ.
func _menu_dof(on: bool) -> void:
	if sky == null or sky.cam_attr == null:
		return
	if on and not home.MENU_DOF:
		return
	sky.cam_attr.dof_blur_far_enabled = on
	if on:
		sky.cam_attr.dof_blur_far_distance = home.DOF_FAR
		sky.cam_attr.dof_blur_far_transition = home.DOF_TRANS
		sky.cam_attr.dof_blur_amount = home.DOF_AMOUNT

## Crique de l'accueil : [origine monde des pieds du planchiste, direction planchiste -> caméra].
## Le décor (home_coast.gd, ~120 m de large) est posé sur de l'eau profonde, le plus près possible
## du départ ; la caméra regarde vers le cap qui montre le plus de terre au loin (îles, côte)
## sans rien de proche : horizon breton de la map, pas un plan d'eau vide.
func _menu_cove(p0: Vector3) -> Array:
	var spot := p0
	var found := false
	for r: float in [0.0, 150.0, 300.0, 500.0, 800.0]:
		for k in 16:
			var a := k * TAU / 16.0
			var q: Vector3 = p0 + Vector3(sin(a), 0.0, cos(a)) * (r if r > 0.0 else 0.0)
			if _menu_deep(q, 90.0):
				spot = q
				found = true
				break
		if found:
			break
	var best_a := 0.0
	var best_s := -1.0e9
	for k in 24:
		var a := k * TAU / 24.0
		var dv := Vector3(sin(a), 0.0, cos(a))   # sens du regard (vers la mer)
		var sc := 0.0
		var near := false
		for d in range(120, 2700, 60):
			var q := spot + dv * float(d)
			if absf(q.x) > 2500.0 or q.z < -3400.0 or q.z > 1300.0:
				break
			var h: float = terrain.height(q.x, q.z)
			if h > 0.4:
				if d < 220:
					near = true
				sc += 1.0 + (3.0 if d > 300 and d < 1400 else 0.0)
		if near:
			sc -= 40.0
		if sc > best_s:
			best_s = sc
			best_a = a
	var sea_dir := Vector3(sin(best_a), 0.0, cos(best_a))
	var origin: Vector3 = HomeSceneScript.origin_for_sea(spot.x, spot.z, 0.0)
	# un peu de trois quarts, comme avant (0,3 rad) : la mer reste derrière lui
	var face := (-sea_dir).rotated(Vector3.UP, 0.3)
	return [origin, face]

## Vrai si l'eau fait plus de 4 m de fond partout dans un rayon r autour de q.
func _menu_deep(q: Vector3, r: float) -> bool:
	if terrain.height(q.x, q.z) > -4.0:
		return false
	for k in 12:
		var a := k * TAU / 12.0
		var h: float = terrain.height(q.x + sin(a) * r, q.z + cos(a) * r)
		if h > -4.0:
			return false
	return true

func _menu_demo_stop() -> void:
	if not _menu_demo:
		return
	_menu_demo = false
	if home_dbg != null:
		home_dbg.on_menu_stop()
	_menu_sea(false)
	_menu_shot = -1
	_menu_dof(false)
	if home != null:
		home.visible = false
	if sky != null:
		sky.set_menu_mood(false)
	if ocean != null:
		ocean.set_menu_tint(false)
	if sky != null and sky.env != null:
		sky.env.adjustment_saturation = _menu_sat
	player.visible = true
	camera.h_offset = 0.0

## Caméra de l'accueil : plan fixe sur le planchiste, qui respire à peine (léger travelling
## latéral et petite montée, très lents). Quand on quitte l'accueil (JOUER, réglages, défis...),
## travelling qui tourne autour de lui vers un 2e point de vue, fond des menus suivants
## (remi 13 déc.) ; retour inverse en revenant à l'accueil.
var _menu_cam_p := 0.0   # avancement linéaire 0 (accueil) -> 1 (menus suivants)

func _menu_camera(_shot: int, dt: float) -> void:
	if home == null:
		return
	var want := 0.0 if ((menu == null or menu._page == GameMenu.Page.MAIN or menu._page == GameMenu.Page.NONE) and mode != "setup") else 1.0
	if home_dbg_k >= 0.0:
		_menu_cam_p = home_dbg_k   # debug de l'accueil : on impose la position du travelling
	else:
		_menu_cam_p = move_toward(_menu_cam_p, want, dt / maxf(home.cam_travel_s, 0.05))
	var k := _menu_cam_p * _menu_cam_p * (3.0 - 2.0 * _menu_cam_p)
	var xf: Transform3D = home.cam_global_k(k)
	var t := _menu_cam_t
	var side: Vector3 = (xf.basis.x * (0.18 * sin(t * 0.13)) + Vector3.UP * (0.05 * sin(t * 0.21 + 1.0))) * float(home.cam_sway)
	xf.origin += side
	var look: Vector3 = home.cam_look_k(k)
	var cam_b := Basis.looking_at(look - xf.origin, Vector3.UP)
	if home.cam_roll != 0.0:
		cam_b = cam_b * Basis(Vector3.BACK, deg_to_rad(home.cam_roll))
	camera.global_transform = Transform3D(cam_b, xf.origin)
	camera.fov = home.cam_fov
	camera.h_offset = 0.0

## Matériel ouvert depuis le menu : la scène d'accueil continue derrière (fond de CUSTOM). Depuis la
## pause, c'est le jeu figé. TON MATÉRIEL a son propre studio 3D (scripts/ui/gear_stage.gd).
var _setup_on_beach := false

func _setup_beach(on: bool) -> void:
	if on and not _menu_demo:
		_menu_demo_start()
	_setup_on_beach = on and home != null

func _close_setup() -> void:
	if _setup_from != "menu":
		ModeGear.remember()
	setup_panel.visible = false
	_setup_beach(false)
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
		_wing_next = player.is_wing()
		_enter_game()
		# on repart là où l'on était, même cap (pas de retour au départ)
		player.respawn(_kept_spawn())
		camera.reset()
	elif _setup_home:
		_setup_home = false
		mode = "menu"
		menu.show_main()
	else:
		start_free()

## Position gardée au changement de matériel (Matériel depuis la pause) : même point et même
## cap qu'avant, sauf si l'endroit n'est pas sûr (à terre, sur un rocher ou un récif qui affleure,
## hors zone) : on prend alors le point d'eau libre le plus proche, sinon le départ habituel.
var _setup_keep := {}
const KEEP_DEPTH := 1.0   # profondeur d'eau minimum sous la planche (m) : ni l'aileron ni le foil ne touchent
const KEEP_RING := 9.0    # rayon contrôlé autour du point (m) : planche, voile, aileron/foil

func _kept_spawn() -> Dictionary:
	var keep := _setup_keep
	_setup_keep = {}
	if keep.is_empty():
		return race.get_spawn() if mode == "race" else free_spawn()
	var p: Vector3 = keep.pos
	var yaw: float = keep.yaw
	if _safe_water(p.x, p.z):
		return {"pos": Vector3(p.x, 0.0, p.z), "yaw": yaw}
	# spirale autour du point, pas de 6 m, jusqu'à 400 m : premier point sûr trouvé
	var r := 6.0
	while r <= 400.0:
		var n := maxi(8, int(TAU * r / 6.0))
		for k in n:
			var a := k * TAU / n
			var q := Vector2(p.x + sin(a) * r, p.z + cos(a) * r)
			if _safe_water(q.x, q.y):
				return {"pos": Vector3(q.x, 0.0, q.y), "yaw": yaw}
		r += 6.0
	return race.get_spawn() if mode == "race" else free_spawn()

func _safe_water(x: float, z: float) -> bool:
	if not Terrain.play_bounds().grow(-40.0).has_point(Vector2(x, z)):
		return false
	if terrain.height(x, z) > -KEEP_DEPTH:
		return false
	for k in 8:
		var a := k * TAU / 8.0
		if terrain.height(x + sin(a) * KEEP_RING, z + cos(a) * KEEP_RING) > 0.0:
			return false
	return true

## Lien SURF SHOP de CUSTOM : on quitte l'écran comme avec RETOUR, puis la boutique s'ouvre.
func _setup_to_shop() -> void:
	ScreenTransition.run(func() -> void:
		_setup_back_now()
		menu._open_shop())

## Bouton CUSTOMISER d'un objet de CUSTOM, ou onglet RIDER : on ouvre son espace de personnalisation, RETOUR revient à l'atelier.
func _setup_to_custom(tab: int, title: String) -> void:
	ScreenTransition.run(func() -> void:
		_setup_back_now()
		menu._open_custom_space(tab, title))

func _setup_back() -> void:
	ScreenTransition.run(_setup_back_now)

func _setup_back_now() -> void:
	_close_setup()
	if _setup_from == "launch":
		_launch_cancel()
		mode = "menu"
		# retour sur la page d'où l'on a lancé (choix des courses, météo FREE, modes)
		menu._show_now(menu.launch_from)
	elif _setup_from == "pause":
		mode = _setup_prev_mode
		player.visible = true
		hud.visible = true
		menu.show_pause()
	else:
		_setup_home = false
		mode = "menu"
		menu.show_main()

func _resume() -> void:
	ScreenTransition.run(_resume_now, {"light": true})

func _resume_now() -> void:
	paused = false
	preload("res://scripts/core/pad.gd").flush()
	menu.hide_all()

func _restart() -> void:
	ScreenTransition.run(_restart_now)

func _restart_now() -> void:
	paused = false
	menu.hide_all()
	if netgame != null and netgame.active:
		# en réseau, on ne relance pas la session des autres : retour au départ seulement
		player.respawn(race.get_spawn() if mode == "race" else free_spawn())
		camera.reset()
		return
	if tuto.active:
		start_tutorial()
	elif mode == "race":
		if race.phase == "finished" and (not tour.active or (tour.recorded and tour.last())):
			_race_sky_again()
		if tour.active:
			tour.advance()   # manche déjà courue : la suivante ; sinon la même
		start_race()
	elif disc.is_active():
		start_discipline(disc.id)
	elif storm:
		start_storm()
	elif nazare:
		start_nazare()
	elif player.is_wing():
		start_wing(weather.level)
	else:
		start_free(weather.level)

# --- Mode photo -------------------------------------------------------------------

func _open_photo(from_pause: bool) -> void:
	if photo.active or _respawn_t >= 0.0 or not (mode == "free" or mode == "race") or split.active:
		return
	_photo_from_pause = from_pause
	paused = true
	ScreenTransition.run(_open_photo_now)

func _open_photo_now() -> void:
	menu.hide_all()
	photo.open()

# --- Mode réglage (caméra et personnage) ----------------------------------------------

func open_tune(from_pause: bool) -> void:
	if tune == null or tune.active or photo.active or _respawn_t >= 0.0 or mode == "menu" or mode == "setup":
		return
	_tune_from_pause = from_pause
	paused = true
	menu.hide_all()
	tune.open()

## STUDIO MODE (photo + vidéo) : point d'entrée unique. Déjà ouvert : même onglet = ferme, autre onglet = bascule.
func open_studio_mode(from_pause: bool = false, tab: String = "video") -> void:
	print("[studio] open_studio_mode from_pause=%s tab=%s mode=%s studio=%s active=%s photo=%s respawn=%s" % [from_pause, tab, mode, studio != null, studio != null and studio.active, photo != null and photo.active, _respawn_t])
	if studio == null:
		return
	if tab == "photo":
		# l'onglet PHOTO, c'est l'ancien mode photo complet (photo_mode.gd), inchangé
		if photo.active:
			photo.close()
		elif studio.active:
			studio._go_photo()
		else:
			_open_photo(from_pause)
		return
	if studio.active:
		if not studio._exporting:
			studio.close()
		return
	studio.tab = tab
	open_studio(from_pause)
	if not studio.active and hud != null and mode != "menu" and mode != "setup":
		hud.notify("Studio Mode indisponible pour l'instant", "warn")


## Ciné Studio (F6) : caméra pilotée par keypoints / orbite / libre, flou de mouvement, export recadré.
func open_studio(from_pause: bool) -> void:
	if studio == null or studio.active or photo.active or (tune != null and tune.active) or _respawn_t >= 0.0 \
			or mode == "menu" or mode == "setup" or split.active:
		print("[studio] open_studio refusé : studio=%s active=%s photo=%s tune=%s respawn=%s mode=%s split=%s" % [studio != null, studio != null and studio.active, photo.active, tune != null and tune.active, _respawn_t, mode, split.active])
		return
	_studio_from_pause = from_pause
	menu.hide_all()
	studio.open()

## Caméra libre de debug (Ctrl+T, F7, menu F3, Réglages > Debug) : on se balade dans toute la map.
## Mode trailer : relance une session libre pour lui seul, puis une neuve en sortant.
func open_trailer() -> void:
	if trailer == null or trailer.active or photo.active or tune.active or studio.active or mapt.active or free_cam.active \
			or sound_panel.active or forecast.visible or _respawn_t >= 0.0 or split.active or rec.recording or ScreenTransition.busy() \
			or (netgame != null and netgame.in_session()) or not (mode == "free" or mode == "race"):
		if hud != null and mode != "menu" and mode != "setup":
			hud.notify("Mode trailer indisponible pour l'instant", "warn")
		return
	paused = false
	menu.hide_all()
	trailer.open()

func open_free_cam(from_pause: bool) -> void:
	if free_cam == null or free_cam.active or photo.active or tune.active or studio.active or mapt.active \
			or _respawn_t >= 0.0 or not (mode == "free" or mode == "race") or split.active or ScreenTransition.busy():
		return
	_free_cam_from_pause = from_pause
	paused = true
	menu.hide_all()
	free_cam.open()

func _on_free_cam_closed() -> void:
	paused = _free_cam_from_pause
	if _free_cam_from_pause:
		menu.show_pause()

## Debug de l'accueil : caméra, ciel, mer, bord de l'eau, planchiste et matériel en direct.
func open_home_debug() -> void:
	if home_dbg == null or home_dbg.active or mode != "menu" or HOME_SEA:
		return
	if not _menu_demo:
		_menu_demo_start()
	home_dbg.open()

## Réglage des matériaux de la map : jeu en pause, caméra libre, panneau à gauche.
func open_map_tune(from_pause: bool) -> void:
	if mapt == null or mapt.active or photo.active or (tune != null and tune.active) or (studio != null and studio.active) \
			or _respawn_t >= 0.0 or mode == "menu" or mode == "setup" or split.active:
		return
	_maptune_from_pause = from_pause
	paused = true
	menu.hide_all()
	mapt.open()

## Réglage de chaque son : le jeu continue de tourner derrière le panneau, pour entendre ce qu'on règle.
func open_sound_panel(from_pause: bool) -> void:
	if sound_panel == null or sound_panel.active or photo.active or tune.active or studio.active or mapt.active or free_cam.active \
			or _respawn_t >= 0.0 or mode == "setup" or split.active or ScreenTransition.busy():
		return
	_sound_from_pause = from_pause and mode != "menu"
	if _sound_from_pause:
		_resume_now()
	sound_panel.open()

func _on_sound_panel_closed() -> void:
	if _sound_from_pause and mode != "menu" and mode != "setup":
		paused = true
		menu.show_pause()

func _on_maptune_closed() -> void:
	if _maptune_from_pause:
		menu.show_pause()
		paused = true
	else:
		paused = false

func _on_studio_closed() -> void:
	if _studio_from_pause:
		menu.show_pause()
		paused = true
	else:
		paused = false

func _on_tune_closed() -> void:
	if _tune_from_pause:
		menu.show_pause()
	else:
		paused = false

func _on_photo_closed() -> void:
	ScreenTransition.run(_on_photo_closed_now, {"light": true})

func _on_photo_closed_now() -> void:
	if _photo_from_pause:
		menu.show_pause()
	else:
		paused = false
	if _studio_after_photo:
		_studio_after_photo = false
		open_studio_mode(paused, "video")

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
## side-onshore), à quelques degrés près d'une session à l'autre. Port Gwen retrouve la
## direction choisie par le joueur.
static var _player_wind_deg := -1.0
func _map_wind() -> void:
	if Terrain.is_dakala() or Terrain.is_hookoka() or Terrain.is_bretagne():
		if _player_wind_deg < 0.0:
			_player_wind_deg = Settings.wind_from_deg
		# Dakala : de la mer à 30° ; Hookoka : alizé d'ENE, de côté-terre venant de la droite
		var base := 30.0 if Terrain.is_dakala() else (300.0 if Terrain.is_bretagne() else 65.0)   # Bretagne : ONO
		var swing := randf_range(-10.0, 10.0)
		if race.spot_seed >= 0:   # course en réseau : même vent, donc même parcours, sur tous les postes
			var rng := RandomNumberGenerator.new()
			rng.seed = race.spot_seed
			swing = rng.randf_range(-10.0, 10.0)
		Settings.set_value("wind_from_deg", fposmod(base + swing, 360.0))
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

## remi 14 déc. : trop de texte à l'écran. Les messages d'état du joueur (waterstart réussi,
## jibe réussi, saut de x m, en vol...) ne s'affichent plus ; restent les alertes (warn),
## les chutes (bad), les figures (trick), les rafales (gust, boost).
func _on_player_notify(text: String, kind: String) -> void:
	if kind == "info" or kind == "good":
		return
	_on_notify(text, kind)


func _on_notify(text: String, kind: String) -> void:
	if split != null and split.active:
		split.notify(0, text, kind)
		return
	if hud:
		hud.notify(text, kind)

## Chute : fondu au noir court, le rider est replacé à couvert (change), puis on rouvre.
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
func fall_fade(change: Callable) -> void:
	if free_cam != null and free_cam.active:
		change.call()   # pas de fondu au noir devant la caméra libre
		return
	# écran partagé : fondu sur la moitié du joueur qui est tombé
	if split != null and split.fall_fade(change):
		return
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
		if hud:
			hud.clear_fall()
		if camera:
			camera.reset()
	)
	tw.tween_interval(0.3)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _on_sound(snd: String) -> void:
	if sfx:
		var heard: String = player.rock_sound(snd)
		if heard != "":
			sfx.play(heard)
	if snd == "land":
		camera.impulse(0.7)
		if weather and camera.mode in [3, 4]:
			weather.splash_wet(0.5)
	elif snd == "catapult" or snd == "splash_big":
		camera.impulse(1.0)
		if weather:
			weather.splash_wet(0.9)

## Mort sur impact violent : ralenti, écran de mort, puis nouvelle partie ou menu principal.
func _on_killed(reason: String, lost: int, gear: int) -> void:
	if _dying:
		return
	_dying = true
	paused = false
	if not Windsurfer.is_rock(reason):   # rochers : le choc sur la roche vient d'être joué
		sfx.play("splash_big")
	camera.impulse(1.5)
	Engine.time_scale = 0.35
	hud.visible = false
	var again := "Recommencer"
	if tour.active and mode == "race" and tour.recorded:   # choc pendant la cinématique d'arrivée
		again = "Nouveau tournoi" if tour.last() else "Manche suivante"
	_death_screen = DeathScreenScript.new()
	_death_screen.setup(reason, lost, gear, roundi(player.death_ms / Settings.KTS), again)
	add_child(_death_screen)
	_death_screen.settled.connect(func() -> void:
		# le choix n'a pas de délai : le jeu s'arrête derrière (pas en réseau, les autres continuent)
		Engine.time_scale = 1.0
		paused = not (netgame != null and netgame.active))
	_death_screen.finished.connect(func(restart: bool) -> void:
		ScreenTransition.run(_after_death.bind(restart)))

func _after_death(restart: bool) -> void:
	_respawn_t = -1.0
	_fade = 0.0
	_death = 0.0
	Engine.time_scale = 1.0
	if _death_screen != null:
		_death_screen.queue_free()
		_death_screen = null
	_dying = false
	player._dead = false
	hud.clear_fall()
	if restart:
		_restart_now()
		if netgame != null and netgame.active:   # simple retour au départ : rien d'autre ne remet l'interface
			hud.visible = bool(Settings.q.get("dbg_hud", true)) and camera.mode != 5
		return
	_to_menu_now_main()

func _to_menu_now_main() -> void:
	# toujours l'accueil, pas la page de la session quittée
	_quit_home = true
	_to_menu_now()
	_quit_home = false

func _on_died(reason: String) -> void:
	if _dying:
		return
	if split != null and split.active:
		split.p1_died(reason)   # pas de ralenti global : l'autre joueur continue
		return
	if _respawn_t >= 0.0:
		return
	hud.notify(reason, "bad")
	sfx.play("rock_hit" if Windsurfer.is_rock(reason) else "splash_big")
	camera.impulse(1.2)
	_respawn_t = 0.0
	_death = 0.0

## Réglages sans effet sur l'image : rien à réappliquer. Avant le 1er janv., changer de musique à la radio repassait
## par _apply_quality, qui recrée la sortie d'image (remi : « quand on change radio freeze du jeu »).
const NOT_VISUAL := ["radio", "music_on", "sound_on", "mouse_sens", "controls", "keys", "pad_vibe", "pad_trigger",
	"max_speed_kts", "energy_inf", "mode_gear", "parts_v", "rider_kg_set"]

func _on_setting_changed(key: String) -> void:
	if key in NOT_VISUAL or key.begins_with("vol_"):
		return
	if key.begins_with("jibe_"):
		player.apply_jibe()   # rien à reconstruire
		return
	if key in ["sail_m2", "outhaul", "fin_cm", "mast_foot", "board_model", "board_l", "sail_model", "rider_kg", "boom_h", "foil_cm2"]:
		player.apply_gear()
		return
	if key == "ai_free" and mode == "free" and not storm and not nazare and not disc.is_active():
		if bool(Settings.q.get("ai_free", true)):
			crowd.start_free()
		else:
			crowd.stop()
		return
	if key in ["ai_race", "ai_n"]:
		return
	if key in ["ciel", "couche", "nuages"]:
		weather.ciel_tire = -1   # en course, le choix du joueur remplace le tirage
		if not race_sky.is_empty():
			race_sky.ciel = 0
	if key == "ciel":
		hud.notify("Ciel : " + ["selon le vent", "beau temps", "temps moyen", "mauvais temps"][clampi(Settings.ciel, 0, 3)], "info")
		if weather != null:
			weather.snap()   # tout de suite (avant : 40 s de lissage par à-coups)
	if key == "couche" and weather != null:
		weather.snap()
		hud.notify("Couche de nuages : " + str(Weather.COUCHES[clampi(Settings.couche, 0, Weather.COUCHES.size() - 1)].name).to_lower(), "info")
	if key == "nuages" and weather != null:
		weather.snap()
		hud.notify("Nuages : %d %%" % roundi(weather.nuages_pct()), "info")
	if key in ["ciel", "couche", "nuages"]:
		sky.refresh_layer()
	if key == "nuages_h":
		sky.refresh_layer()
		hud.notify("Hauteur des nuages : %d m" % roundi(Settings.nuages_h), "info")
	if key == "moment":
		if not race_sky.is_empty():
			race_sky.moment = int(Settings.moment)
		sky.set_moment(int(Settings.moment))
		hud.notify("Moment : " + str(SkyEnv.MOMENTS[clampi(int(Settings.moment), 0, SkyEnv.MOMENTS.size() - 1)].name).to_lower(), "info")
	if key == "meteo":
		if race_sky.is_empty():
			weather.set_level(int(Settings.meteo))
		else:
			race_sky.level = int(Settings.meteo)
			race_sky.ciel = 0
			_race_weather()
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
	# image figée : seulement pour le menu pause (le mode photo et la carte ont besoin de la 3D ;
	# l'écran de mort est déjà affiché, il se retrouverait dans l'image)
	var img_want: bool = paused and not _dying and mode != "menu" and mode != "setup" and not (photo != null and photo.active) \
			and not (tune != null and tune.active) \
			and not (mapt != null and mapt.active) \
			and not (studio != null and studio.active) \
			and not (free_cam != null and free_cam.active) \
			and not (forecast != null and forecast.visible) and not ScreenTransition.busy()
	if img_want != _img_frozen:
		_img_frozen = img_want
		_freeze_frame(img_want)
	var want := paused and mode != "menu" and mode != "setup"
	# filtre gris de la pause : jamais en mode photo, Ciné Studio ou mode réglage (remi 19 déc.)
	var look_free: bool = _dying or (photo != null and photo.active) or (tune != null and tune.active) or (studio != null and studio.active) or (mapt != null and mapt.active) \
			or (free_cam != null and free_cam.active)
	post_mat.set_shader_parameter("freeze", 1.0 if ((want and not look_free) or _tuto_hold) else 0.0)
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
	hud.visible = not want and mode != "setup" and mode != "menu" and Settings.q.get("dbg_hud", true) and camera.mode != 5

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
	# cacher l'interface fait perdre la sélection : on la rend, sinon à la manette A ne valide pas « Reprendre »
	var sel := get_viewport().gui_get_focus_owner()
	if _ui_layer:
		_ui_layer.visible = false
	await RenderingServer.frame_post_draw
	if _ui_layer:
		_ui_layer.visible = true
	if is_instance_valid(sel) and sel.is_visible_in_tree() and get_viewport().gui_get_focus_owner() == null:
		sel.grab_focus()
	if not _img_frozen:
		return
	var img := get_viewport().get_texture().get_image()
	_freeze_rect.texture = ImageTexture.create_from_image(img)
	_freeze_layer.visible = true
	get_viewport().disable_3d = true

var _p_speed := {}
const PARTICLES_GROUP := &"_particules"
func _note_particles(n: Node) -> void:
	if n is GPUParticles3D or n is CPUParticles3D:
		n.add_to_group(PARTICLES_GROUP)

func _freeze_particles(n: Node, on: bool) -> void:
	if on:
		# groupe tenu à jour par _note_particles : parcourir les ~8000 nœuds prenait 7 ms à chaque pause
		for c in get_tree().get_nodes_in_group(PARTICLES_GROUP):
			if n.is_ancestor_of(c):
				_p_speed[c.get_instance_id()] = c.get("speed_scale")
				c.set("speed_scale", 0.0)
		return
	for id: int in _p_speed:
		var c := instance_from_id(id)
		if c != null:
			c.set("speed_scale", _p_speed[id])
	_p_speed.clear()

## Ce que les changements de mode remettent visible : on le recoupe à chaque image.
func _enforce_debug_blocks() -> void:
	var q: Dictionary = Settings.q
	if not q.get("dbg_hud", true):
		hud.visible = false
	if player != null:
		if player.rig:
			player.rig.visible = q.get("dbg_sail", true) and not player.is_wing()
		if player.board:
			player.board.visible = q.get("dbg_board", true)

var _fs_applied := -1   # dernier état plein écran appliqué (-1 = pas encore)

## Prise vidéo (touche B) : image plus fine que celle du jeu à 45 images/s, voir PerfLog.rec_begin.
func rec_look(on: bool) -> void:
	_rec_on = on
	if on:
		perf.rec_begin()
	else:
		perf.rec_end()
		post_mat.set_shader_parameter("grain_on", 1.0 if Settings.get_q("grain") else 0.0)
		post_mat.set_shader_parameter("mblur_on", 1.0 if Settings.q.get("motion_blur", false) else 0.0)
	_rec_clean()

## Ni flou de vitesse (il étire la mer sur les bords) ni grain (il se compresse très mal) dans la vidéo.
func _rec_clean() -> void:
	if _rec_on and Settings.q.get("rec_clean", true):
		post_mat.set_shader_parameter("grain_on", 0.0)
		post_mat.set_shader_parameter("mblur_on", 0.0)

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
	post_mat.set_shader_parameter("local_k", 1.0 if Settings.get_q("local_tone") else 0.0)
	post_mat.set_shader_parameter("vignette_on", 1.0 if Settings.get_q("vignette") else 0.0)
	post_mat.set_shader_parameter("grain_on", 1.0 if Settings.get_q("grain") else 0.0)
	post_mat.set_shader_parameter("ca_on", 1.0 if Settings.get_q("chromatic") else 0.0)
	post_mat.set_shader_parameter("lines_on", 1.0 if Settings.get_q("speed_lines") else 0.0)
	# flou de mouvement de vitesse : éteint par défaut (clé "motion_blur", jamais touchée par les styles d'image)
	post_mat.set_shader_parameter("mblur_on", 1.0 if Settings.q.get("motion_blur", false) else 0.0)
	_rec_clean()
	post_mat.set_shader_parameter("rays_on", 1.0 if Settings.get_q("sun_rays") else 0.0)
	# style d'image (Looks) : courbe, teintes, vignette, grain, noirs (mêmes uniforms que d'origine)
	var lk: Dictionary = Looks.cur()
	for lkey in ["contrast", "saturation", "brightness", "shadow_tint", "high_tint"]:
		post_mat.set_shader_parameter(lkey, lk[lkey])
	post_mat.set_shader_parameter("vig_k", float(lk.vig))
	post_mat.set_shader_parameter("grain_k", float(lk.grain))
	post_mat.set_shader_parameter("lift_k", float(lk.lift))
	var vp := get_viewport()
	var rs: float = Settings.get_q("render_scale")
	var rs_now := PerfLog.start_scale(rs)      # l'échelle dynamique déjà trouvée est gardée
	vp.scaling_3d_scale = rs_now
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if rs_now < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.fsr_sharpness = FSR_SHARPNESS
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if Settings.get_q("fxaa") else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = false
	# jamais de MSAA en jeu (26 déc., essai de remi) : il pose un halo de points blancs sur le contour du rider et de la planche
	vp.msaa_3d = Viewport.MSAA_DISABLED
	# Plein écran : on ne touche à la fenêtre QUE quand le réglage change vraiment. Avant, chaque
	# réglage modifié (donc la plupart des boutons) relançait cette comparaison : avec
	# fullscreen=false sauvegardé et une fenêtre démarrée en plein écran (project.godot), la
	# fenêtre repassait en petit à chaque clic et le jeu plantait (19 déc.).
	var fs: bool = Settings.get_q("fullscreen")
	var wm := DisplayServer.window_get_mode()
	var is_fs := wm == DisplayServer.WINDOW_MODE_FULLSCREEN or wm == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	var can_win := not _shot_mode and DisplayServer.get_name() != "headless"
	if _fs_applied == -1:
		_fs_applied = int(is_fs)
		if OS.is_debug_build():
			# fenêtre de l'éditeur : on adopte l'état réel sans le changer
			Settings.q["fullscreen"] = is_fs
		elif fs != is_fs and can_win:
			_fs_applied = int(fs)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)
	elif int(fs) != _fs_applied and can_win:
		_fs_applied = int(fs)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)
	# seulement si ça change : même avec la même valeur, Godot recrée la sortie d'image (swapchain) et le jeu se fige
	var vs := DisplayServer.VSYNC_ENABLED if Settings.get_q("vsync") else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != vs:
		DisplayServer.window_set_vsync_mode(vs)
	if split != null:
		split.apply_quality()

# --- Boucle -----------------------------------------------------------------

## F4 pris avant tout le reste (remi 13 déc. : « F4 marche pas ») : un nœud de l'interface
## ne peut plus l'avaler, et si le mode réglage ne peut pas s'ouvrir on dit pourquoi.
func _input(e: InputEvent) -> void:
	if not built or _dying or not (e is InputEventKey):
		return
	var ke := e as InputEventKey
	if not ke.pressed or ke.echo or trailer.active:
		return      # le mode trailer a ses propres touches
	# F8 : mode trailer, en jeu comme en pause
	if ke.physical_keycode == KEY_F8:
		open_trailer()
		get_viewport().set_input_as_handled()
		return
	# Ctrl+T / F7 : caméra libre de debug (ouvre / ferme), en jeu comme en pause
	if ke.physical_keycode == KEY_F7 or (ke.ctrl_pressed and ke.physical_keycode == KEY_T):
		if free_cam.active:
			free_cam.close()
		else:
			if forecast.visible:
				forecast.close()
			open_free_cam(paused)
		get_viewport().set_input_as_handled()
		return
	if free_cam.active:
		return   # les autres modes de caméra attendent qu'on en sorte
	# Ctrl+N : réglage des sons (ouvre / ferme), en jeu, en pause et sur l'accueil
	if ke.ctrl_pressed and ke.physical_keycode == KEY_N:
		if sound_panel.active:
			sound_panel.close()
		else:
			if forecast.visible:
				forecast.close()
			open_sound_panel(paused)
		get_viewport().set_input_as_handled()
		return
	if sound_panel.active:
		return   # les autres modes attendent qu'on ferme le panneau
	# Ctrl+M : réglage des matériaux de la map (ouvre / ferme), en jeu comme en pause
	# touche M écrite sur le clavier (en AZERTY elle n'est pas à la place du M QWERTY), ancienne place gardée
	if ke.ctrl_pressed and (ke.keycode == KEY_M or ke.physical_keycode == KEY_M):
		if mapt != null and mode != "menu" and mode != "setup":
			if mapt.active:
				mapt.close()
			else:
				open_map_tune(paused)
			get_viewport().set_input_as_handled()
		return
	# Ctrl+H : debug de l'accueil (ouvre / ferme), seulement sur l'accueil
	if ke.ctrl_pressed and ke.physical_keycode == KEY_H:
		if home_dbg != null and mode == "menu":
			if home_dbg.active:
				home_dbg.close()
			else:
				open_home_debug()
			get_viewport().set_input_as_handled()
		return
	# PC portable : les touches F envoient souvent les fonctions multimédia sans Fn ->
	# raccourcis de secours sans touche F : Ctrl+K = Ciné Studio, Ctrl+J = mode réglage, Ctrl+P = mode photo
	var is_f6 := ke.physical_keycode == KEY_F6 or ke.keycode == KEY_F6 or (ke.ctrl_pressed and ke.physical_keycode == KEY_K)
	var is_f4 := ke.physical_keycode == KEY_F4 or ke.keycode == KEY_F4 or (ke.ctrl_pressed and ke.physical_keycode == KEY_J)
	# Ctrl+P : mode photo (ouvre / ferme), en jeu comme en pause (la touche P seule marche aussi en jeu)
	if ke.ctrl_pressed and ke.physical_keycode == KEY_P:
		if photo != null and photo.active:
			photo.close()
		elif not (tune != null and tune.active) and mode != "menu" and mode != "setup":
			open_studio_mode(paused, "photo")
		get_viewport().set_input_as_handled()
		return
	if is_f6:
		if photo != null and photo.active:
			_studio_after_photo = true   # Ctrl+K / F6 depuis le mode photo : retour au Studio Mode
			photo.close()
			get_viewport().set_input_as_handled()
		elif studio != null and not studio.active:
			open_studio_mode(paused, "video")
			get_viewport().set_input_as_handled()
		return
	if not is_f4:
		return
	if tune == null or tune.active:
		return   # le mode réglage se ferme lui-même (F4 / Échap)
	var why := ""
	if mode == "menu" or mode == "setup":
		why = "lance d'abord une session"
	elif photo != null and photo.active:
		why = "quitte d'abord le mode photo"
	elif _respawn_t >= 0.0:
		why = "attends le retour à l'eau"
	if why != "":
		print("F4 : mode réglage indisponible (", why, ")")
		if hud != null and mode != "menu" and mode != "setup":
			hud.notify("Mode réglage : " + why, "warn")
		get_viewport().set_input_as_handled()
		return
	if forecast != null and forecast.visible:
		forecast.close()
	open_tune(paused)
	if not tune.active:
		print("F4 : open_tune n'a pas ouvert le mode réglage (mode=", mode, ")")
	get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if not built or _dying or trailer.active:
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
	if tune and tune.active:
		return
	if studio and studio.active:
		return
	if free_cam and free_cam.active:
		return
	# réglage des sons ouvert : on joue et on change de vue, rien d'autre
	if sound_panel and sound_panel.active and not e.is_action_pressed("vue"):
		return
	# (17 déc. : plus de raccourci F8 pour les effets photoréalistes, l'interrupteur est dans
	# Réglages > Graphismes > Image et dans le menu F3)
	# F4 : mode réglage (caméra et personnage), en jeu comme en pause
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == KEY_F4 \
			and mode != "menu" and mode != "setup" and not forecast.visible:
		open_tune(paused)
		get_viewport().set_input_as_handled()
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
		elif e.is_action_pressed("vue") and not split.active:
			camera.cycle()
			# vue CINÉ : image propre pour la vidéo, sans HUD (il revient en quittant la vue)
			hud.visible = camera.mode != 5 and Settings.q.get("dbg_hud", true)
		elif e.is_action_pressed("radio_suiv") or e.is_action_pressed("radio_prec"):
			radio_vinyls.turn(1 if e.is_action_pressed("radio_suiv") else -1)
			get_viewport().set_input_as_handled()
		elif e.is_action_pressed("photo"):
			_open_photo(false)
		elif e.is_action_pressed("interface"):
			# I : interface complète -> épurée -> masquée -> complète
			var hm := (int(Settings.get_q("hud_mode")) + 1) % 3
			Settings.set_value("hud_mode", hm)
			Settings.save_cfg()
			if hud != null and hud.has_method("hud_mode_toast"):
				hud.hud_mode_toast()
			get_viewport().set_input_as_handled()

## Repères d'aide du jeu (bouées surlignées, ligne de départ / d'arrivée) cachés : photo, Ciné Studio,
## vue CINÉ, interface masquée (touche I). 23 déc. : remi voulait des images propres.
func aids_hidden() -> bool:
	return (photo != null and photo.active) or (studio != null and studio.active) or trailer.active or camera.mode == 5 \
		or int(UITheme.qget("hud_mode", 0)) == 2

func _process(delta: float) -> void:
	if not built:
		return
	if trailer != null and trailer.active and trailer.sub_step():
		return
	_enforce_debug_blocks()
	_sync_pause()
	if camera.mode == 5 and hud.visible:
		hud.visible = false   # vue CINÉ : pas de HUD
	if race != null:
		race.set_aids_hidden(aids_hidden())
	if crowd != null:
		crowd.visible = crowd.mode != "" and (mode == "free" or mode == "race")
	# 22 déc. : un hoquet de plus de 0,25 s (chargement, compilation) compte pour une image normale,
	# sinon la simulation rattrape 0,05 s d'un coup au milieu d'un saut ; ralenti, pas de catapulte
	var dt := minf(delta, 0.05) if delta < 0.25 else 1.0 / 60.0
	if trailer.active:
		dt = trailer.frame_dt()      # pas exact du plan, hors de la borne ci-dessus
	if _shot_mode:
		_shot_tick(delta)
	# tutoriel : arrêt sur image (la simulation et la caméra s'arrêtent, l'explication s'affiche)
	var tuto_hold: bool = tuto != null and tuto.active and tuto.holding() and mode != "menu" and mode != "setup"
	_tuto_hold_set(tuto_hold)
	var launching := ScreenTransition.holding()
	if not paused and not tuto_hold and not launching:
		time_s += dt
		wind.t = time_s
	_tick_restart_hold(delta)
	if mode != "menu" and _menu_demo and not (mode == "setup" and _setup_on_beach):
		_menu_demo_stop()
	if (mode == "menu" or mode == "setup") and camera.streaks != null and camera.streaks.emitting:
		camera.streaks.emitting = false   # rack_centre_a : plus de traits de vent dans les menus
	_menu_3d_sync.call_deferred()
	if mode == "menu":
		_menu_scene(dt)
	elif launching and mode != "setup":
		_hold_view()
	elif mode == "setup":
		# fond de CUSTOM : la scène d'accueil (depuis le menu) ou le jeu figé (depuis la pause), floutée
		if _setup_on_beach:
			_menu_scene(dt)
		camera.h_offset = lerpf(camera.h_offset, 0.0, 1.0 - exp(-3.0 * dt))
	else:
		if not paused and tuto_hold:
			tuto.update(dt)
		elif not paused:
			if victory != null and victory.active:
				victory.pre_tick(dt)
			PerfLog.b()
			split.pre_tick()
			_beach_walk_step(dt)
			if trailer.active:
				trailer.pre_tick()
			player.tick(dt)
			_game_rules()
			PerfLog.e("player")
			PerfLog.b()
			crowd.tick(dt)
			if trailer.active:
				trailer.tick(dt)
			PerfLog.e("crowd")
			netgame.frame(dt)
			sargasses.update(dt)
			if mode == "race":
				race.update(dt, player.pos)
				if race.phase == "finished":
					if victory != null and not split.active:
						victory.on_finished()
			elif storm:
				challenge.update(dt, player.score)
			elif disc.is_active():
				disc.update(dt)
				disc.after_player(dt)
			if tuto.active:
				tuto.update(dt)
		if studio != null and studio.active:
			pass   # le Ciné Studio place la caméra lui-même (studio._process)
		elif free_cam != null and free_cam.active:
			pass   # idem pour la caméra libre (free_cam._process)
		elif trailer.active:
			trailer.camera_tick(dt)
		elif victory != null and victory.cam_on and not photo.active and not (tune != null and tune.active):
			victory.camera_tick(dt)
		elif not tuto_hold and not photo.active and not (tune != null and tune.active and camera.tune_free) \
				and not (mapt != null and mapt.active):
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
			# fondu au noir puis retour debout, voile en drapeau, pas au départ
			player.recover()
			hud.clear_fall()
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
	if sea_shadows == null:
		sea_shadows = SeaShadows.new(self)
	sea_shadows.tick(delta, camera.global_position)
	if rock_surf:
		rock_surf.tick(camera.global_position, time_s, delta)
	if storm_fx:
		storm_fx.tick(0.0 if paused else dt, get_viewport().get_camera_3d())
	if dolphins:
		dolphins.tick(0.0 if (paused or tuto_hold or _dying or _respawn_t >= 0.0 or photo.active) else dt)
	if ferries:
		ferries.tick(0.0 if (paused or tuto_hold or photo.active) else dt)
	PerfLog.e("ocean")
	terrain.material.set_shader_parameter("time_s", time_s)
	terrain.material.set_shader_parameter("sun_dir", -sun)
	props.update_flag(Settings.wind_to_dir(), Settings.wind_ms())
	var s01 := clampf((player.vh.length() - 6.0) / 9.0, 0.0, 1.0) if (mode == "free" or mode == "race") else 0.0
	post_mat.set_shader_parameter("speed01", s01 * player.planing)
	post_mat.set_shader_parameter("flash", _fade)
	post_mat.set_shader_parameter("death", _death)
	post_mat.set_shader_parameter("gopro", 1.0 if (camera.mode == 3 and (mode == "free" or mode == "race")) else 0.0)
	_murk = move_toward(_murk, 1.0 if (storm or _storm_race) and mode != "setup" else 0.0, dt * 0.5)
	post_mat.set_shader_parameter("murk", _murk)
	if not paused:
		PerfLog.b()
		weather.tick(dt, camera)
		if trailer.active:
			trailer.sky_tick()
		PerfLog.e("weather")
		if mode == "free" or mode == "race":
			if race_sky.is_empty():
				hour += dt / 360.0
			if hour >= 19.0:
				hour = 9.0
	var vps := get_viewport().get_visible_rect().size
	post_mat.set_shader_parameter("aspect", vps.x / maxf(vps.y, 1.0))
	# gouttes sur l'objectif : carte d'eau (LensRain) lue par le post-traitement
	var lens: LensRain = weather.lens
	if Settings.get_q("weather_fx") and Settings.fx() and mode != "setup" and mode != "menu":
		lens.size_k = float(Settings.q.get("lens_size", 0.6)) / 0.6
		lens.tick(0.0 if paused or _sim_frozen else dt, weather.wet, float(Settings.q.get("lens_density", 1.3)), s01 * player.planing, vps)
	else:
		lens.clear()
	post_mat.set_shader_parameter("wet", 1.0 if lens.active() else 0.0)
	var sun_pos := camera.global_position - sun * 2000.0
	var sv := 0.0
	if not camera.is_position_behind(sun_pos):
		var su := camera.unproject_position(sun_pos) / vps
		post_mat.set_shader_parameter("sun_uv", su)
		# visible si à l'écran ou juste en dehors, et si le ciel n'est pas bouché
		var inside := 1.0 - smoothstep(0.0, 0.35, maxf(maxf(-su.x, su.x - 1.0), maxf(-su.y, su.y - 1.0)))
		sv = inside * clampf(1.0 - sky.dark * 1.4, 0.0, 1.0)
	# 23 déc. (remi : gros flashs dus au soleil) : sun_vis commandait tout l'éblouissement d'un coup
	# (entrée/sortie du soleil à l'écran, ciel qui se bouche) : montée/descente en ~0,35 s
	var sv_prev = post_mat.get_shader_parameter("sun_vis")
	sv = move_toward(float(sv_prev) if sv_prev != null else sv, sv, delta * 3.0)
	post_mat.set_shader_parameter("sun_vis", sv)
	# rayon du disque du soleil à l'écran (1,5° de rayon) : sert à mesurer la part encore visible
	post_mat.set_shader_parameter("sun_rad", 0.0265 / (2.0 * tan(deg_to_rad(camera.fov) * 0.5)))
	if split.active:
		# écran partagé : le post-traitement couvre les deux vues, sans effets liés à la caméra 1
		post_mat.set_shader_parameter("sun_vis", 0.0)
		post_mat.set_shader_parameter("speed01", 0.0)
		post_mat.set_shader_parameter("gopro", 0.0)
	if (mode == "free" or mode == "race") and not split.active:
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
	# le même son dans les trois vues : on entend depuis la tête du rider (voir CameraRig.hear)
	sd["cam_pos"] = camera.hear(_hear_rider(), delta)
	if mode == "menu" or mode == "setup" or paused:
		sd["speed_ms"] = 0.0
		sd["flutter"] = 0.0
		sd["on_water"] = false
	PerfLog.b()
	sfx.update(sd)
	PerfLog.e("sfx")


## Vrai en jeu dans une des trois vues ; faux dès qu'une autre caméra filme (l'écoute la suit alors).
func _hear_rider() -> bool:
	return mode != "menu" and mode != "setup" and camera.mode in CameraRig.MODES \
			and not (camera.intro != null and camera.intro.active) \
			and not (studio != null and studio.active) and not (free_cam != null and free_cam.active) \
			and not (victory != null and victory.cam_on) and not photo.active and not trailer.active \
			and not (tune != null and tune.active and camera.tune_free) and not (mapt != null and mapt.active)


## Recommencer : il faut maintenir R, la bulle de maintien du HUD se remplit.
func _tick_restart_hold(delta: float) -> void:
	var held := player._in_held("recommencer")   # écran partagé : seulement les appareils du joueur 1
	var can: bool = mode != "menu" and mode != "setup" and not paused and not photo.active and _respawn_t < 0.0 \
			and not (victory != null and victory.cam_on)
	if not held:
		_r_lock = false
	if held and can and not _r_lock:
		_r_hold += delta / maxf(Engine.time_scale, 0.05)
	else:
		_r_hold = 0.0
	if hud:
		hud.hold_override = {"id": "restart", "action": "recommencer", "text": "Retour au départ",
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
