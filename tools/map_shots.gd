extends Node
## Captures de la carte plein écran : godot --path . res://tools/map_shots.tscn
## Lance le jeu en mode libre, ouvre la carte comme la touche Carte et enregistre des PNG dans
## captures_carte/ (transition, vue par défaut, zoom avant, aperçu d'une heure, régate).

var main: Node
var _t := 0.0
var _step := 0
var _dir := ""

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_dir = ProjectSettings.globalize_path("res://captures_carte")
	DirAccess.make_dir_recursive_absolute(_dir)

func _shot(n: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join(n + ".png"))
	print("CAPTURE ", n, " fps=", Engine.get_frames_per_second())

func _open_map() -> void:
	main.paused = true
	main._open_forecast()
	main._map_from_game = true

func _process(delta: float) -> void:
	if main == null or not main.built or ScreenTransition.busy():
		return
	_t += delta
	var fc = main.forecast
	match _step:
		0:
			main.start_race()
			_t = 0.0
			_step = 1
		1:
			if _t > 3.0:
				_open_map()
				_t = 0.0
				_step = 2
		2:
			if _t > 0.33:
				_shot("1_transition_ouverture_v3")
				_step = 3
		3:
			if _t > 2.5:
				_shot("2_carte_vue_par_defaut_v3")
				var pp: Vector2 = fc._player_pos()
				fc._zoom_at(fc._to_px(pp), 2.2)
				_t = 0.0
				_step = 4
		4:
			if _t > 2.5:
				_shot("3_carte_zoom_avant_v3")
				fc._zoom_at(fc.size * 0.5, 1.0 / 2.2)
				fc._hover = 6
				_t = 0.0
				_step = 5
		5:
			if _t > 2.5:
				_shot("4_apercu_vent_15h_v3")
				fc._hover = -1
				fc.close()
				_t = 0.0
				_step = 6
		6:
			if _t > 0.15:
				_shot("5_transition_fermeture_v3")
				_step = 7
		7:
			if _t > 1.0:
				print("main.paused=", main.paused, " carte visible=", fc.visible)
				get_tree().quit()
