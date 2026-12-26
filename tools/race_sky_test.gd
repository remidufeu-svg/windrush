extends Node
## Météo et heure des courses (RaceSky) dans le jeu complet : tirées au lancement, gardées d'une manche à l'autre
## et sur Recommencer, choix du joueur respecté, réglages rendus au retour au menu.
##   godot --headless --fixed-fps 30 --path . res://tools/race_sky_test.tscn

var main: Node
var _bad := 0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.built:
		await get_tree().process_frame
	await _frames(20)
	Settings.moment = 0
	Settings.meteo = 4
	Settings.ciel = 0
	Settings.nuages = -1.0
	Settings.couche = 0
	Settings.meteo_auto = true
	load("res://scripts/game/progress.gd").ghost_on = false
	_tirages()
	await _tournoi()
	await _variees()
	await _choix()
	await _autres_modes()
	print("BILAN : %d erreur(s)" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)

func _ok(c: bool, what: String) -> void:
	if not c:
		_bad += 1
	print("  %s  %s" % ["ok " if c else "ERREUR", what])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _launch(fmt: String, tour: int) -> void:
	GameMenu.sport = "windsurf"
	GameMenu.tour_n = tour
	main.menu.race_format = fmt
	main.open_launch("start_race")
	await _frames(3)
	main._setup_done_now()
	await _frames(5)

## Ce que le jeu applique vraiment : vent, ciel, heure.
func _etat() -> Array:
	return [snappedf(Settings.wind_kts, 0.1), snappedf(main.weather.cur.cover, 0.01), main.sky.get_time_of_day()]

func _tirages() -> void:
	print("TIRAGES")
	var seen := {}
	var suite := false
	var sombre := false
	var prev := {}
	for i in 400:
		var c: Dictionary = main.RaceSky.draw()
		seen["%d/%d/%d" % [c.level, c.ciel, c.moment]] = true
		suite = suite or (not prev.is_empty() and (c.moment == prev.moment or (c.level == prev.level and c.ciel == prev.ciel)))
		sombre = sombre or (c.ciel == 3 and c.moment in [1, 4, 5])
		prev = c
	_ok(seen.size() > 30, "%d combinaisons différentes" % seen.size())
	_ok(not suite, "jamais deux fois de suite le même temps ni la même heure")
	_ok(not sombre, "pas de soleil bas sous un ciel bouché")
	_ok(main.RaceSky.draw(5, -1, 1234) == main.RaceSky.draw(5, -1, 1234), "même tirage sur tous les postes du réseau")
	for m in range(-1, 9):
		for h in range(-1, 6):
			var c: Dictionary = main.RaceSky.draw(m, h)
			if (m >= 0 and c.level != m) or (h >= 0 and c.moment != h):
				_ok(false, "choix %d / %d perdu : %s" % [m, h, c])

func _tournoi() -> void:
	print("TOURNOI")
	await _launch("downwind", 3)
	var c: Dictionary = main.race_sky.duplicate()
	var e := _etat()
	print("  ", main.RaceSky.label(c), "  ", e)
	_ok(main.mode == "race" and main.tour.active, "tournoi lancé")
	_ok(is_equal_approx(e[0], Weather.LEVELS[c.level].kts) and is_equal_approx(e[2], SkyEnv.MOMENT_H[c.moment]), "vent et heure du tirage appliqués")
	main._restart_now()
	await _frames(5)
	_ok(main.tour.heat == 0 and _etat() == e, "manche recommencée : même temps")
	for i in 2:
		main.tour.record([-1, 0, 1])
		main._restart_now()
		await _frames(300)
		_ok(main.tour.heat == i + 1 and main.race_sky == c and _etat() == e, "manche %d après 10 s : même temps %s" % [i + 2, _etat()])
	main._to_menu_now()
	await _frames(5)
	_ok(main.race_sky.is_empty() and is_equal_approx(Settings.wind_kts, 18.0) and not main.weather.tenue, "menu : météo des réglages rendue")

func _variees() -> void:
	print("COURSES")
	var vus := {}
	for i in 5:
		await _launch("fig8", 0)
		vus[str(_etat())] = true
		print("  ", main.RaceSky.label(main.race_sky), "  ", _etat())
		if i == 0:
			var e := _etat()
			main._restart_now()
			await _frames(5)
			_ok(_etat() == e, "Recommencer en course : même temps")
			main.race.phase = "finished"
			main._restart_now()
			await _frames(5)
			_ok(_etat()[2] != e[2] and _etat()[0] == e[0], "Rejouer après l'arrivée : autre heure, même vent")
		main._to_menu_now()
		await _frames(3)
	_ok(vus.size() >= 4, "%d temps différents sur 5 courses" % vus.size())

func _choix() -> void:
	print("CHOIX DU JOUEUR")
	GameMenu.race_meteo = 6
	GameMenu.race_moment = 4
	await _launch("downwind", 5)
	_ok(is_equal_approx(_etat()[0], 30.0) and is_equal_approx(_etat()[2], 20.0), "30 nds au coucher : %s" % [_etat()])
	Settings.set_value("moment", 3)
	Settings.set_value("meteo", 3)
	main._restart_now()
	await _frames(5)
	_ok(is_equal_approx(_etat()[0], 13.5) and is_equal_approx(_etat()[2], 13.0), "changé dans les réglages en course, gardé : %s" % [_etat()])
	Settings.set_value("moment", 0)
	Settings.set_value("meteo", 4)
	GameMenu.race_meteo = -1
	main._to_menu_now()
	await _frames(3)

func _autres_modes() -> void:
	print("AUTRES MODES")
	GameMenu.race_moment = 4
	await _launch("fig8", 0)
	main._set_storm(false)
	main.start_free(5)
	await _frames(5)
	_ok(main.race_sky.is_empty() and is_equal_approx(_etat()[2], 16.0) and is_equal_approx(_etat()[0], 24.0), "FREE après une course : %s" % [_etat()])
	main._to_menu_now()
	await _launch("storm", 0)
	_ok(main.race_sky.is_empty() and main.race.storm and is_equal_approx(_etat()[2], 16.0), "STORM DOWNWIND inchangé : %s" % [_etat()])
	main._to_menu_now()
	await _launch("fig8", 0)
	main._to_menu_now()
	main.start_discipline("tidebull")
	await _frames(5)
	_ok(main.race_sky.is_empty() and main.sky._amb_on() and is_equal_approx(main.weather.cur.cover, Disciplines.TIDE_CIEL.cover), "TIDE BULL garde sa lumière")
	GameMenu.race_moment = -1
