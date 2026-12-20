extends Node
## Voiles procédurales en jeu : joueur (style choisi) + IA placées devant la caméra, captures.
##   xvfb-run godot --fixed-fps 30 --path . --resolution 1600x900 res://tools/sail_game_shots.tscn -- <dossier> [preset=2]
const SailDesign := preload("res://scripts/player/sail_design.gd")
var main: Node
var _t := 0.0
var _phase := 0
var _f := 0
var _dir := "shots_sail_game"
var _preset := 2

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("preset="):
			_preset = int(a.substr(7))
		elif not a.contains("="):
			_dir = a
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _stage() -> void:
	var c: AiCrowd = main.crowd
	var pl: Windsurfer = main.player
	var fw := Vector2(-sin(pl.yaw), -cos(pl.yaw))
	var dists := [14.0, 22.0, 30.0, 40.0, 55.0]
	for i in c._active:
		var d: float = dists[i % dists.size()]
		var p := Vector2(pl.pos.x, pl.pos.z) + fw * d + Vector2(-fw.y, fw.x) * (7.0 if i % 2 == 0 else -7.0)
		c._spawn(i, c._wet_point(p), fw)

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_dir)
	get_viewport().get_texture().get_image().save_png(_dir.path_join(n + ".png"))

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	match _phase:
		0:
			if _t > 0.5:
				main.menu.hide_all()
				SailDesign.save_player(SailDesign.preset(_preset))
				Settings.q["ai_n"] = 5
				main.start_free(4)
				_phase = 1
				_t = 0.0
		1:
			if _t > 1.0:
				_stage()
				_phase = 2
				_t = 0.0
		2:
			_f += 1
			if _f == 40:
				_shot("jeu_ia")
			if _f == 50:
				# style changé en cours de partie : le gréement du joueur suit tout de suite
				SailDesign.save_player(SailDesign.preset((_preset + 2) % SailDesign.PRESETS.size()))
			if _f == 60:
				_shot("jeu_ia_2")
			if _f == 70:
				SailDesign.save_player(SailDesign.DEFAULT.duplicate(true))
				get_tree().quit()
