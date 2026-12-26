extends Node
## Captures des pages SOLO, MULTIJOUEUR et création de lobby sans charger la map.
##   godot --path . --resolution 1920x1080 res://tools/menu_page_shots.tscn -- sortie=/dossier

class FakeMain extends Node:
	var menu
	var netgame = null
	func start_free(_l = 0) -> void: pass
	func open_launch(_a = "", _b = "") -> void: pass

func _ready() -> void:
	var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("sortie="):
			out = a.substr(7)
	Terrain._set_id("bretagne")      # spots de départ de la page CONDITIONS
	var m := FakeMain.new()
	add_child(m)
	m.netgame = load("res://scripts/net/net_game.gd").new()
	add_child(m.netgame)
	m.netgame.setup(m)
	m.netgame.set_process(false)
	var cl := CanvasLayer.new()
	m.add_child(cl)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.09, 0.14)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cl.add_child(bg)
	var menu := GameMenu.new()
	m.menu = menu
	cl.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _wait(1.0)
	for p in [["solo_windsurf", "SPORT", "windsurf", "races"], ["solo_tournoi", "SPORT", "windsurf", "tournament"], ["solo_tidebull", "SPORT", "windsurf", "disc:tidebull"],
			["solo_windfoil", "SPORT", "windfoil", "free"], ["solo_wingfoil", "SPORT", "wingfoil", "disc:wave"], ["conditions", "FREE", "windsurf", ""], ["multi", "NET", "windsurf", ""]]:
		GameMenu.sport = p[2]
		if p[3] != "":
			load("res://scripts/ui/solo_page.gd").mode = p[3]
		menu.call("_show", GameMenu.Page.get(p[1]))
		await _wait(2.5)
		get_viewport().get_texture().get_image().save_png(out + "/page_%s.png" % p[0])
		print("PAGE ", p[0])
		if p[1] == "NET":
			_click(menu, "CRÉER UN LOBBY")
			await _wait(2.5)
			get_viewport().get_texture().get_image().save_png(out + "/page_lobby.png")
			_click(menu, "RACE")
			await _wait(1.0)
			get_viewport().get_texture().get_image().save_png(out + "/page_lobby_race.png")
	get_tree().quit()

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _click(n: Node, title: String) -> void:
	for c in n.find_children("*", "Control", true, false):
		if c is ModeCard and c.title == title and c.is_visible_in_tree():
			c.chosen.emit()
			return
