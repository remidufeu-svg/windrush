extends Node
## Page de réglage d'une course, sans charger la map : clics, flèches, valeurs enregistrées, et captures.
##   godot --path . --resolution 1920x1200 res://tools/race_page_test.tscn -- [sortie=/dossier]
## Sans « sortie », marche aussi en --headless. Chercher « BILAN : 0 erreur ».

const Progress := preload("res://scripts/game/progress.gd")

class FakeMain extends Node:
	var menu
	var netgame = null

var out := ""
var menu: GameMenu
var page: Control
var errs := 0

func _ready() -> void:
	var tw := Vector2i(1600, 1000)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("sortie="):
			out = a.substr(7)
		elif a.begins_with("taille="):
			tw = Vector2i(int(a.substr(7).get_slice("x", 0)), int(a.substr(7).get_slice("x", 1)))
		elif a.begins_with("langue="):
			Settings.set_value("lang", a.substr(7))
	if DisplayServer.get_name() == "headless":
		get_window().size = tw
	Terrain._set_id("bretagne")
	var m := FakeMain.new()
	add_child(m)
	m.netgame = load("res://scripts/net/net_game.gd").new()
	add_child(m.netgame)
	m.netgame.setup(m)
	m.netgame.set_process(false)
	var cl := CanvasLayer.new()
	m.add_child(cl)
	menu = GameMenu.new()
	m.menu = menu
	cl.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _wait(0.5)
	page = menu.get("_races_box")
	# valeurs de départ connues
	Settings.set_value("ai_race", 2)
	Settings.set_value("ai_n", 5)
	Progress.set_ghost_on(false)
	await _open("downwind", "windsurf", 0)
	await _shot("hasard")
	# souris : chaque choix de chaque barre
	for c in [["type", 1, func(): return Progress.ghost_on, true], ["type", 0, func(): return Progress.ghost_on, false],
			["count", 3, func(): return int(UITheme.qget("ai_n", -1)), 9], ["count", 0, func(): return int(UITheme.qget("ai_race", -1)), 0],
			["count", 2, func(): return int(UITheme.qget("ai_n", -1)), 7], ["level", 2, func(): return int(UITheme.qget("ai_race", -1)), 3],
			["wind", 4, func(): return GameMenu.race_meteo, 6], ["hour", 4, func(): return GameMenu.race_moment, 0]]:
		await _click(c[0], c[1])
		_ok("clic %s %d" % [c[0], c[1]], c[2].call(), c[3])
	await _shot("grand_frais_apres_midi")
	# sans adversaire, le niveau ne se règle plus ; il revient avec eux
	await _click("count", 0)
	await _click("level", 0)
	_ok("niveau sans adversaire", int(UITheme.qget("ai_race", -1)), 0)
	await _shot("sans_adversaire")
	await _click("count", 1)
	_ok("niveau repris", int(UITheme.qget("ai_race", -1)), 3)
	# clavier et manette : haut / bas entre les réglages, gauche / droite pour choisir
	page._bars.type.grab_focus()
	for id in ["count", "level", "wind", "hour"]:
		await _key("ui_down")
		_ok("bas vers " + id, get_viewport().gui_get_focus_owner() == page._bars[id], true)
	await _key("ui_right")
	_ok("droite sur heure", GameMenu.race_moment, 4)
	await _shot("coucher")
	await _key("ui_down")
	_ok("bas vers SUIVANT", get_viewport().gui_get_focus_owner() == page._go, true)
	await _key("ui_up")
	_ok("haut depuis SUIVANT", get_viewport().gui_get_focus_owner() == page._bars.hour, true)
	await _click("wind", 0)
	await _shot("vent_hasard")
	await _click("wind", 2)
	await _click("hour", 0)
	await _shot("heure_hasard")
	await _open("storm", "windsurf", 0)
	_ok("storm sans météo", page._bars.wind.visible, false)
	await _shot("storm")
	await _open("downwind", "windsurf", 5)
	_ok("tournoi sans type", page._bars.type.visible, false)
	await _click("count", 0)
	_ok("tournoi, 1er choix = 5", int(UITheme.qget("ai_n", -1)), 5)
	await _shot("tournoi")
	await _open("foil", "wingfoil", 0)
	await _click("hour", 1)
	await _shot("wingfoil")
	await _click("wind", 0)
	await _shot("wingfoil_vent_hasard")
	GameMenu.tour_n = 0
	print("BILAN : %d erreur" % errs)
	get_tree().quit()

func _open(fmt: String, sport: String, tour: int) -> void:
	GameMenu.race_fmt = fmt
	GameMenu.sport = sport
	GameMenu.tour_n = tour
	menu.call("_show_now", GameMenu.Page.RACES)
	await _wait(0.9)

func _ok(nom: String, got, want) -> void:
	if got != want:
		errs += 1
	print("%s %s : %s" % ["ok    " if got == want else "ERREUR", nom, got])

func _click(id: String, i: int) -> void:
	var b: Control = page._bars[id]
	var p := b.get_global_rect().position + Vector2(b._cell() * (float(i) + 0.5) + b._lean() * 0.5, (b.size.y + 40.0 * b.sc) * 0.5)
	for on in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = on
		e.position = p
		e.global_position = p
		get_viewport().push_input(e)
	await _wait(0.1)

func _key(a: String) -> void:
	for on in [true, false]:
		var e := InputEventAction.new()
		e.action = a
		e.pressed = on
		get_viewport().push_input(e)
	await _wait(0.1)

func _shot(n: String) -> void:
	if out == "":
		return
	await _wait(1.2)
	get_viewport().get_texture().get_image().save_png(out + "/race_%s.png" % n)

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
