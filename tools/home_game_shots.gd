extends Node
## Accueil dans le vrai jeu (main.tscn) : captures de la page d'accueil.
## travel = page des modes, custom = page CUSTOM (mêmes 4 captures).
##   godot --path . --resolution 1600x900 res://tools/home_game_shots.tscn -- <dossier> [map=hookoka]
var main: Node
var _t := 0.0
var _n := 0
var _dir := "shots_home_game"
var _cam := ""
var _travel := false
var _went := false
var _page := GameMenu.Page.SPORT   # page visée par travel (custom = page CUSTOM)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "travel":
			_travel = true
		elif a == "custom":
			_travel = true
			_page = GameMenu.Page.CUSTOM
		elif a.begins_with("cam="):
			_cam = a.substr(4)
		elif a.begins_with("map="):
			Terrain.set_map(a.substr(4))
		elif not a.contains("="):
			_dir = a
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built or main.mode != "menu" or not main.menu.visible:
		return
	_t += delta
	if _cam != "" and main.home != null:
		var v := _cam.split_floats(",")
		main.home.cam_pos = Vector3(v[0], v[1], v[2])
		main.home.cam_look = Vector3(v[3], v[4], v[5])
	# travel : accueil à 4 s, puis page des modes -> captures pendant et après le travelling
	var times := [4.0, 5.0, 5.6, 8.5] if _travel else [4.0, 9.0]
	if _travel and not _went and _t > 4.3:
		_went = true
		main.menu._show_now(_page)
	if _n < times.size() and _t > float(times[_n]):
		await RenderingServer.frame_post_draw
		var d := ProjectSettings.globalize_path("res://" + _dir)
		DirAccess.make_dir_recursive_absolute(d)
		get_viewport().get_texture().get_image().save_png(d.path_join("accueil_%d.png" % _n))
		print("SHOT ", _n, " fps=", Engine.get_frames_per_second())
		_n += 1
		if _n >= times.size():
			get_tree().quit()
