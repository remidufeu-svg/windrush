extends Node
## Captures de la map Dakala : godot --path . res://tools/dakala_shots.tscn -- <dossier> [frenetrat]
## Lance le mode libre sur Dakala, masque le HUD et photographie lagon, dune, mesas et large.

const VIEWS := [
	["b1_chenal", Vector3(470.0, 6.0, -1080.0), Vector3(430.0, 2.0, -800.0)],
	["b2_baignade", Vector3(40.0, 4.0, -260.0), Vector3(110.0, 0.0, -60.0)],
	["b3_danger", Vector3(-440.0, 3.0, -520.0), Vector3(-470.0, 3.0, -560.0)],
	["0_preview", Vector3(260.0, 30.0, -260.0), Vector3(-80.0, 6.0, -760.0)],
	["0_preview_b", Vector3(-420.0, 45.0, -420.0), Vector3(300.0, 0.0, -700.0)],
	["1_lagon_dune", Vector3(-80.0, 2.6, -220.0), Vector3(-40.0, 8.0, -800.0)],
	["2_dune_proche", Vector3(140.0, 3.0, -560.0), Vector3(-40.0, 22.0, -800.0)],
	["3_vue_aerienne", Vector3(0.0, 700.0, 750.0), Vector3(0.0, 0.0, -420.0)],
	["3b_vue_aerienne_nord", Vector3(-300.0, 650.0, -1900.0), Vector3(0.0, 0.0, -200.0)],
	["4_large_cote", Vector3(-200.0, 4.0, -1200.0), Vector3(-150.0, 15.0, -850.0)],
	["5_mesas_sud", Vector3(-420.0, 3.0, -260.0), Vector3(-700.0, 60.0, 430.0)],
	["5b_couloirs", Vector3(300.0, 25.0, 120.0), Vector3(150.0, 60.0, 700.0)],
	["6_estran_algues", Vector3(330.0, 40.0, -330.0), Vector3(480.0, 0.0, -100.0)],
	["7_cap_est", Vector3(850.0, 4.0, -1350.0), Vector3(1160.0, 40.0, -980.0)],
	["8_lagon_ras", Vector3(-350.0, 1.8, -480.0), Vector3(-560.0, 3.0, -140.0)],
	["9_plan_vertical", Vector3(0.0, 2100.0, -300.0), Vector3(0.0, 0.0, -301.0)],
	["c1_falaise_face", Vector3(-60.0, 4.0, -40.0), Vector3(-60.0, 50.0, 300.0)],
	["c2_falaise_biais", Vector3(420.0, 6.0, -60.0), Vector3(150.0, 55.0, 320.0)],
	["c3_falaise_proche", Vector3(-300.0, 5.0, 40.0), Vector3(-200.0, 60.0, 260.0)],
	["l1_rive", Vector3(-20.0, 1.8, -60.0), Vector3(60.0, 0.0, 30.0)],
	["l2_rive_haut", Vector3(100.0, 14.0, -50.0), Vector3(100.0, 0.0, 30.0)],
	["l3_bord", Vector3(70.0, 1.7, 5.0), Vector3(110.0, 0.0, 42.0)],
]

## Vues de Hookoka (-- <dossier> hookoka)
const HK_VIEWS := [
	["h0_preview", Vector3(330.0, 26.0, -120.0), Vector3(-350.0, 0.0, -420.0)],
	["h1_crique", Vector3(-40.0, 3.0, -170.0), Vector3(-40.0, 6.0, 60.0)],
	["h2_recif", Vector3(80.0, 4.5, -480.0), Vector3(-260.0, 0.0, -330.0)],
	["h3_montagne", Vector3(0.0, 3.5, -520.0), Vector3(-4300.0, 350.0, -2900.0)],
	["h4_aerienne", Vector3(0.0, 380.0, 450.0), Vector3(0.0, 0.0, -420.0)],
	["h5_cote_est", Vector3(480.0, 3.0, -330.0), Vector3(820.0, 12.0, -170.0)],
	["h6_herbes", Vector3(330.0, 22.0, 40.0), Vector3(-500.0, 0.0, -500.0)],
	["h7_vague", Vector3(300.0, 2.5, -150.0), Vector3(-80.0, 1.0, -40.0)],
]

var main: Node
var cam: Camera3D
var _t := 0.0
var _i := -1
var _dir := ""

var VIEWS_ := VIEWS

func _ready() -> void:
	process_priority = 100
	var args := OS.get_cmdline_user_args()
	if args.has("cliff"):
		VIEWS_ = [VIEWS[10], VIEWS[11], VIEWS[7], VIEWS[16], VIEWS[17], VIEWS[18]]
	if args.has("lag"):
		VIEWS_ = [VIEWS[19], VIEWS[20], VIEWS[21], VIEWS[1], VIEWS[3], VIEWS[5], VIEWS[17], VIEWS[7]]
	if args.has("l2"):
		VIEWS_ = [VIEWS[20], VIEWS[21]]
	if args.has("c3"):
		VIEWS_ = [VIEWS[11], VIEWS[18]]
	if args.has("few"):
		VIEWS_ = VIEWS.slice(0, 3) + [VIEWS[5], VIEWS[6], VIEWS[9], VIEWS[10], VIEWS[11]]
	Terrain._set_id("frenetrat" if args.has("frenetrat") else ("hookoka" if args.has("hookoka") else "dakala"))
	if args.has("hookoka"):
		VIEWS_ = HK_VIEWS.slice(0, 2) if args.has("few") else HK_VIEWS
		if args.has("hkr"):
			VIEWS_ = [HK_VIEWS[2], HK_VIEWS[4]]
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_dir = ProjectSettings.globalize_path("res://shots/" + (args[0] if args.size() > 0 else "dakala"))
	DirAccess.make_dir_recursive_absolute(_dir)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)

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
	# la mer est centrée sur la caméra de capture (sinon, loin du joueur, son maillage est grossier)
	main.ocean.tick(cam.global_position, main.time_s, -main.sky.sun_dir())
	_t += delta
	if _t > 2.0:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join(str(v[0]) + ".png"))
		print("CAPTURE ", v[0], " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" gpu_ms=", RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
		_i += 1
		_t = 0.0
		if _i >= VIEWS_.size():
			get_tree().quit()
