extends Node
## Captures de la map Dakala : godot --path . res://tools/dakala_shots.tscn -- <dossier> [frenetrat]
## Lance le mode libre sur Dakala, masque le HUD et photographie lagon, dune, mesas et large.

const VIEWS := [
	["0_preview", Vector3(260.0, 30.0, -260.0), Vector3(-80.0, 6.0, -760.0)],
	["0_preview_b", Vector3(-420.0, 45.0, -420.0), Vector3(300.0, 0.0, -700.0)],
	["1_lagon_dune", Vector3(-80.0, 2.6, -220.0), Vector3(-40.0, 8.0, -800.0)],
	["2_dune_proche", Vector3(140.0, 3.0, -560.0), Vector3(-40.0, 22.0, -800.0)],
	["3_vue_aerienne", Vector3(0.0, 520.0, 520.0), Vector3(0.0, 0.0, -420.0)],
	["4_large_cote", Vector3(-200.0, 4.0, -1200.0), Vector3(-150.0, 15.0, -850.0)],
	["5_mesas_sud", Vector3(-420.0, 3.0, -260.0), Vector3(-700.0, 30.0, 430.0)],
	["6_estran_algues", Vector3(330.0, 40.0, -330.0), Vector3(480.0, 0.0, -100.0)],
	["7_cap_est", Vector3(850.0, 4.0, -1350.0), Vector3(1160.0, 40.0, -980.0)],
	["8_lagon_ras", Vector3(-350.0, 1.8, -480.0), Vector3(-560.0, 3.0, -140.0)],
	["9_plan_vertical", Vector3(0.0, 2100.0, -300.0), Vector3(0.0, 0.0, -301.0)],
]

var main: Node
var cam: Camera3D
var _t := 0.0
var _i := -1
var _dir := ""

var VIEWS_ := VIEWS

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("few"):
		VIEWS_ = [VIEWS[0], VIEWS[1], VIEWS[4], VIEWS[7]]
	Terrain._set_id("frenetrat" if args.has("frenetrat") else "dakala")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_dir = ProjectSettings.globalize_path("res://shots/" + (args[0] if args.size() > 0 else "dakala"))
	DirAccess.make_dir_recursive_absolute(_dir)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	if _i < 0:
		main.start_free(4)
		main.hud.visible = false
		main.menu.hide_all()
		cam = Camera3D.new()
		cam.fov = 60.0
		cam.far = 6000.0
		main.add_child(cam)
		_i = 0
		_t = 0.0
		return
	cam.make_current()
	if main.menu.visible:
		main.menu.hide_all()
	var v = VIEWS_[_i]
	cam.look_at_from_position(v[1], v[2], Vector3.UP if absf((v[2] - v[1]).normalized().y) < 0.99 else Vector3(0, 0, -1))
	_t += delta
	if _t > 2.0:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join(str(v[0]) + ".png"))
		print("CAPTURE ", v[0], " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_i += 1
		_t = 0.0
		if _i >= VIEWS_.size():
			get_tree().quit()
