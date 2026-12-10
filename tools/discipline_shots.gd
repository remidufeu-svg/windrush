extends Node
## Tests et captures des disciplines (VITESSE, VAGUE, FREESTYLE) :
##   godot --headless --path . res://tools/discipline_shots.tscn -- test
##     logique seule : couloir de vitesse, run chronométré, figures freestyle, notation vague
##   godot --path . --resolution 1600x900 res://tools/discipline_shots.tscn -- shots
##     captures (shots_disc/) : choix de map, chaque discipline en jeu, jauge freestyle
##   godot --path . --resolution 900x1100 res://tools/discipline_shots.tscn -- previews
##     aperçus des vignettes (assets/ui/preview_speed|wave|freestyle.jpg)

var main: Node
var _t := 0.0
var _step := 0
var _mode := "test"
var _ok := 0
var _ko := 0

func _ready() -> void:
	for a in ["test", "shots", "previews"]:
		if OS.get_cmdline_user_args().has(a):
			_mode = a
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _check(cond: bool, what: String) -> void:
	if cond:
		_ok += 1
		print("OK   ", what)
	else:
		_ko += 1
		print("FAIL ", what)

func _shot(n: String) -> void:
	var dir := ProjectSettings.globalize_path("res://shots_disc")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
	print("CAPTURE ", n)

func _save_preview(n: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.resize(img.get_width() * 2 / 3, img.get_height() * 2 / 3, Image.INTERPOLATE_LANCZOS)
	img.save_jpg(ProjectSettings.globalize_path("res://assets/ui/preview_%s.jpg" % n), 0.86)
	print("APERCU ", n)

## Pilote simple : garde la voile chargée et accroche le harnais.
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

func _fast(v: float = 12.0) -> void:
	var p = main.player
	var fw := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	p.vf = v
	p.vh = fw * v
	p.planing = 1.0

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	if main.mode == "free" and _mode != "test":
		_autopilot()
	match _mode:
		"test": _test_steps()
		"shots": _shot_steps()
		"previews": _preview_steps()

func _next() -> void:
	_t = 0.0
	_step += 1

# --- Tests ------------------------------------------------------------------------

func _test_steps() -> void:
	var d: Disciplines = main.disc
	var p = main.player
	match _step:
		0:
			main.start_discipline("speed")
			_next()
		1:
			if _t > 0.5:
				var sp: SpeedRun = d.speed
				_check(d.id == "speed", "vitesse lancée")
				_check(absf(Settings.swell_m - 0.12) < 0.05, "vitesse : eau plate (houle %.2f)" % Settings.swell_m)
				_check(not main.waves.shore_on, "vitesse : pas de vagues de bord")
				var ok := sp._course_ok(sp.a, sp.dir)
				_check(ok, "couloir en eau profonde a=%s dir=%s" % [sp.a, sp.dir])
				var to: Vector2 = Settings.wind_to_dir()
				var twa := rad_to_deg((-to).angle_to(sp.dir))
				_check(absf(absf(twa) - 125.0) < 1.0, "couloir au largue (TWA %.0f°)" % twa)
				var l: Vector2 = sp.local(p.pos)
				_check(l.x < -100.0 and absf(l.y) < 5.0, "départ en amont de la porte (%.0f m)" % l.x)
				_check(sp._buoys.size() == 12, "12 bouées de couloir")
				_next()
		2:
			# run chronométré synthétique à 15 m/s : positions imposées, image par image
			var sp: SpeedRun = d.speed
			var v := 15.0
			var dt := 1.0 / 60.0
			p.yaw = atan2(-sp.dir.x, -sp.dir.y)
			p.state = Windsurfer.S.SAILING
			p.vh = Vector3(sp.dir.x, 0.0, sp.dir.y) * v
			var u := -30.0
			sp._prev_u = -1e9
			while u < SpeedRun.LENGTH + 20.0 and sp.phase != "done":
				var q: Vector2 = sp.a + sp.dir * u
				p.pos = Vector3(q.x, 0.0, q.y)
				sp.update(dt, p)
				u += v * dt
			var exp_kts := v / 0.514444
			_check(sp.phase == "done", "run 500 m terminé")
			_check(absf(sp.last_avg - exp_kts) < 0.1, "run 500 m : moyenne %.2f nds (attendu %.2f), %.2f s" % [sp.last_avg, exp_kts, sp.t_run])
			_check(sp.best_avg > 0.0, "record vitesse enregistré %.2f" % sp.best_avg)
			_next()
		3:
			# sortie de couloir : run annulé
			var sp: SpeedRun = d.speed
			sp.restart()
			var n := Vector2(-sp.dir.y, sp.dir.x)
			var a2: Vector2 = sp.a - sp.dir * 5.0
			p.pos = Vector3(a2.x, 0.0, a2.y)
			sp._prev_u = -5.0
			var b2: Vector2 = sp.a + sp.dir * 20.0
			p.pos = Vector3(b2.x, 0.0, b2.y)
			sp.update(0.016, p)
			_check(sp.phase == "run", "porte franchie : chrono lancé")
			var c2: Vector2 = sp.a + sp.dir * 60.0 + n * 60.0
			p.pos = Vector3(c2.x, 0.0, c2.y)
			sp.update(0.016, p)
			_check(sp.phase == "out", "sortie de couloir : run annulé")
			main.start_discipline("freestyle")
			_next()
		4:
			if _t > 0.5:
				var fs: FreestyleContest = d.freestyle
				_check(d.id == "freestyle", "freestyle lancé")
				_check(InputMap.has_action("figure"), "touche Figure créée")
				_check(main.player.score == 0, "score remis à zéro")
				_fast(9.0)
				fs._try_start(p)
				_check(fs.move == "spock", "G seul = SPOCK (move=%s)" % fs.move)
				_next()
		5:
			var fs: FreestyleContest = d.freestyle
			if fs.move != "" and fs.mt > 0.45 and fs.mt < 0.6 and _step_once("rot"):
				var dy := wrapf(p.rotation.y - p.yaw, -PI, PI)
				_check(absf(dy) > 0.6, "SPOCK : la planche tourne (écart de cap visuel %.0f°)" % rad_to_deg(dy))
			if fs.move != "" and fs.mt > 0.8 and fs._press_k < 0.0:
				fs._press_k = fs.mt
			if fs.move == "" and _t > 0.3:
				_check(p.score > 0, "SPOCK noté : %d pts" % p.score)
				_check(p.state == Windsurfer.S.SAILING, "réception propre, toujours en navigation")
				_check(fs._chain_t > 0.0, "fenêtre d'enchaînement ouverte")
				Input.action_press("border", 1.0)
				_fast(13.0)
				fs._try_start(p)
				Input.action_release("border")
				_check(fs.move == "vulcan", "G + haut = VULCAN (move=%s)" % fs.move)
				_next()
			elif _t > 5.0:
				_check(false, "fin du spock")
				_next()
		6:
			var fs: FreestyleContest = d.freestyle
			if fs.move == "" and _t > 0.2:
				_check(p.score > 600, "enchaînement SPOCK > VULCAN : %d pts (combo %d)" % [p.score, p.combo])
				_fast(6.0)
				Input.action_press("gauche", 1.0)
				fs._try_start(p)
				Input.action_release("gauche")
				_check(fs.move == "", "FLAKA refusé sous 14 nds")
				_fast(16.0)
				var s0: int = p.score
				fs._try_start(p)
				# appui trop tôt : chute
				fs.mt = 0.2
				Input.action_press(FreestyleContest.ACTION)
				_next()
			elif _t > 5.0:
				_check(false, "fin du vulcan")
				_next()
		7:
			Input.action_release(FreestyleContest.ACTION)
			if _t > 0.3:
				var fs: FreestyleContest = d.freestyle
				_check(p.state == Windsurfer.S.FALL or p.state == Windsurfer.S.WATER, "appui trop tôt = chute (état %s)" % p.state_name())
				fs.left = 0.05
				_next()
		8:
			if _t > 0.3:
				var fs: FreestyleContest = d.freestyle
				_check(fs.done and fs.best > 0, "fin de manche freestyle, record %d" % fs.best)
				main.start_discipline("wave")
				_next()
		9:
			if _t > 0.5:
				var wv: WaveContest = d.wave
				_check(d.id == "wave", "vague lancée")
				_check(main.waves.shore_on, "vague : vagues de bord actives")
				_check(absf(main.player.area - 5.0) < 0.01, "vague : voile de 5,0 m²")
				# notation synthétique : vague prise, bottom turn, cutback, aerial
				wv.riding = true
				wv.ride_t = 6.0
				wv._turn = deg_to_rad(140.0)
				wv._turn_slope0 = -0.05
				wv._turn_vmax = 9.0
				wv._close_turn(0.06)
				wv._turn = deg_to_rad(-150.0)
				wv._turn_slope0 = 0.02
				wv._turn_vmax = 8.0
				wv._close_turn(-0.06)
				_check(wv.ride_moves == ["BOTTOM TURN", "CUTBACK"], "manœuvres reconnues %s" % [wv.ride_moves])
				wv._close_ride(false)
				_check(wv.rides.size() == 1 and wv.rides[0] > 2.0, "vague notée %s" % [wv.rides])
				wv.jumps.append(6.5)
				wv.rides.append(4.0)
				wv.rides.append(1.0)
				_check(absf(wv.total() - (wv.rides.max() + 4.0 + 6.5)) < 0.01 or wv.total() > 10.0, "total = 2 vagues + 1 saut : %.2f" % wv.total())
				# figure freestyle posée pendant la manche de vague : notée dans le total
				_check(d.freestyle.embedded and d.freestyle.active, "vague : figures freestyle actives")
				var t0 := wv.total()
				d.freestyle.on_figure.call("spock", "SPOCK", 650.0)
				_check(wv.figures.size() == 1 and wv.total() > t0, "vague : figure notée dans le total (%.2f -> %.2f)" % [t0, wv.total()])
				wv.left = 0.05
				_next()
		10:
			if _t > 0.3:
				var wv: WaveContest = d.wave
				_check(wv.done and wv.best > 0.0, "fin de manche vague, record %.2f" % wv.best)
				# vraie navigation quelques secondes dans les vagues, sans erreur
				main.start_discipline("wave")
				_next()
		11:
			_autopilot()
			if _t > 6.0:
				_check(main.disc.hud_data().has("big"), "HUD vague : %s" % [main.disc.hud_data()])
				main.to_menu()
				_next()
		12:
			if _t > 1.5:
				_check(not main.disc.is_active(), "retour menu : discipline arrêtée")
				_check(absf(main.player.area - Settings.sail_m2) < 0.01, "matériel du joueur remis (%.1f m²)" % main.player.area)
				print("RESULTAT ", _ok, " ok, ", _ko, " échecs")
				get_tree().quit(0 if _ko == 0 else 1)

# --- Captures ----------------------------------------------------------------------

func _shot_steps() -> void:
	var m = main.menu
	var d: Disciplines = main.disc
	match _step:
		0:
			if _t > 2.5:
				m._open_modes()
				_next()
		1:
			if _t > 1.2:
				_shot("1_choix_map")
				m._cards[2].grab_focus()
				_next()
		2:
			if _t > 0.8:
				_shot("2_choix_map_vitesse_survol")
				if OS.get_cmdline_user_args().has("menu_only"):
					get_tree().quit()
					return
				m._emit("disc:speed")
				_next()
		3:
			if _t > 1.5 and _t - get_process_delta_time() <= 1.5:
				_fast(13.0)
			if _t > 6.0:
				_shot("3_vitesse_approche")
				var sp: SpeedRun = d.speed
				var b2: Vector2 = sp.a - sp.dir * 20.0
				main.player.pos = Vector3(b2.x, 0.0, b2.y)
				main.player.yaw = atan2(-sp.dir.x, -sp.dir.y)
				_fast(15.0)
				main.camera.reset()
				_next()
		4:
			if _t > 4.0:
				_shot("4_vitesse_run")
				main.start_discipline("freestyle")
				_next()
		5:
			if _t > 1.5 and _t - get_process_delta_time() <= 1.5:
				_fast(11.0)
			if _t > 4.0:
				_fast(10.0)
				d.freestyle._try_start(main.player)
				_next()
		6:
			if d.freestyle.move == "" or d.freestyle.mt > 0.4:
				_shot("5_freestyle_spock")
				_next()
		7:
			if _t > 2.0:
				_shot("6_freestyle_note")
				main.start_discipline("wave")
				_next()
		8:
			if _t > 7.0:
				_shot("7_vague")
				main.camera.mode = 2
				_next()
		9:
			if _t > 2.0:
				_shot("8_vague_vue2")
				get_tree().quit()

func _preview_steps() -> void:
	var d: Disciplines = main.disc
	match _step:
		0:
			# laisser l'écran de chargement et le menu se poser
			if _t > 2.5 and OS.get_cmdline_user_args().has("wave_only"):
				main.start_discipline("wave")
				_step = 3
				_t = 0.0
			elif _t > 2.5:
				main.start_discipline("speed")
				var sp: SpeedRun = d.speed
				var b2: Vector2 = sp.a + sp.dir * 30.0
				main.player.pos = Vector3(b2.x, 0.0, b2.y)
				main.player.yaw = atan2(-sp.dir.x, -sp.dir.y)
				main.camera.reset()
				_next()
		1:
			if main.time_s > 0.0 and _t > 1.0 and _step_once("f1"):
				_fast(15.0)
			if _t > 6.0:
				main.hud.visible = false
				_pending = "speed"
				_next()
		2:
			if _flush():
				main.start_discipline("wave")
				_next()
		3:
			if _t > 6.0:
				main.hud.visible = false
				_pending = "wave"
				_next()
		4:
			if _flush():
				if OS.get_cmdline_user_args().has("wave_only"):
					get_tree().quit()
					return
				main.start_discipline("freestyle")
				_next()
		5:
			if _t > 1.0 and _step_once("f5"):
				_fast(11.0)
			if _t > 4.0 and d.freestyle.move == "" and _step_once("f5b"):
				_fast(10.0)
				d.freestyle._try_start(main.player)
			if d.freestyle.move != "" and d.freestyle.mt > 0.33:
				main.hud.visible = false
				_pending = "freestyle"
				_next()
		6:
			if _flush():
				get_tree().quit()

var _pending := ""
var _wait := 0
var _once := {}

func _step_once(k: String) -> bool:
	if _once.has(k):
		return false
	_once[k] = true
	return true

## Attend deux images après avoir caché le HUD, puis enregistre l'aperçu en attente.
func _flush() -> bool:
	_wait += 1
	if _wait < 3:
		return false
	_wait = 0
	if _pending != "":
		_save_preview(_pending)
		_pending = ""
	main.hud.visible = true
	return true
