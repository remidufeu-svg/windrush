extends Node
## Banc (remi 16 déc.) : Port Gwen map par défaut, Hookoka/Dakala verrouillées, Frénétrat retirée.
##   godot --path . --resolution 1600x900 res://tools/porz_launch_test.tscn -- [dossier]
## 1) sauvegarde map.cfg périmée (frenetrat, hookoka, dakala, vide) -> Terrain.load_choice = Port Gwen
## 2) captures : accueil, page MAPS (cadenas), page RACES (tuiles map)
## 3) lance chaque mode par le même chemin que le menu (écran Matériel puis NAVIGUER) et
##    photographie la session : FREE, RACE downwind, RACE fig8, SPEED, WAVES, STORM, WINGFOIL,
##    TUTORIEL. Imprime map, mode, position du joueur et fond sous lui.
var main: Node
var _dir := "shots/porz_launch"
var _t := 0.0
var _i := -1
var _phase := ""
var _fails: Array = []
const RUNS := [
	["maps", ""], ["races", ""],
	["free", "start_free"], ["downwind", "start_race"], ["fig8", "start_race"],
	["speed", "disc:speed"], ["waves", "disc:wave"], ["storm", "start_storm"],
	["wing", "start_wing"], ["tuto", "tuto"],
]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.contains("="):
			_dir = a
	for saved in ["frenetrat", "hookoka", "dakala", "inconnue", ""]:
		var cf := ConfigFile.new()
		if saved != "":
			cf.set_value("map", "id", saved)
		cf.save(Terrain.MAP_CFG)
		Terrain.map_id = ""
		Terrain.load_choice()
		print("CFG ", saved, " -> ", Terrain.map_id)
		if Terrain.map_id != "porz_gwenn":
			_fails.append("cfg " + saved)
	Terrain.map_id = ""
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var d := ProjectSettings.globalize_path("res://" + _dir)
	DirAccess.make_dir_recursive_absolute(d)
	get_viewport().get_texture().get_image().save_png(d.path_join(name + ".png"))

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	if _i < 0:
		if _t < 4.0:
			return
		print("ACCUEIL map=", Terrain.map_id, " home=", main.home != null and main.home.visible)
		if Terrain.map_id != "porz_gwenn":
			_fails.append("accueil " + Terrain.map_id)
		await _shot("00_accueil")
		_next()
		return
	if _i >= RUNS.size():
		return
	var r: Array = RUNS[_i]
	if _phase == "page":
		if _t > 2.5:
			await _shot("%02d_page_%s" % [_i + 1, r[0]])
			_next()
	elif _phase == "setup":
		if _t > 2.5:
			await _shot("%02d_%s_materiel" % [_i + 1, r[0]])
			main._run_launch()
			_phase = "run"
			_t = 0.0
	elif _phase == "run":
		if _t > 7.0:
			var p: Vector3 = main.player.global_position
			var depth: float = main.terrain.depth_at(p.x, p.z)
			print("RUN ", r[0], " map=", Terrain.map_id, " mode=", main.mode, " joueur=", Vector2(p.x, p.z).round(), " fond=", snappedf(depth, 0.1), " v=", snappedf(main.player.vf, 0.1))
			if Terrain.map_id != "porz_gwenn" or main.mode == "menu":
				_fails.append(r[0])
			await _shot("%02d_%s" % [_i + 1, r[0]])
			_next()

func _next() -> void:
	if _i >= 0 and _phase == "run":
		main._to_menu_now()
	_i += 1
	_t = 0.0
	if _i >= RUNS.size():
		print("FIN echecs=", _fails)
		get_tree().quit()
		return
	var r: Array = RUNS[_i]
	match r[0]:
		"maps":
			main.menu._show_now(GameMenu.Page.MAPS)
			_phase = "page"
		"races":
			main.menu._show_now(GameMenu.Page.RACES)
			main.menu._race_set_step("downwind")
			_phase = "page"
		"wing":
			main.menu.hide_all()
			main.start_wing()
			_phase = "run"
		"tuto":
			main.menu.hide_all()
			main.start_tutorial()
			_phase = "run"
		_:
			if r[1] == "start_race":
				main.menu.race_format = r[0]
				GameMenu.race_fmt = r[0]
			main.open_launch(r[1])
			_phase = "setup"
