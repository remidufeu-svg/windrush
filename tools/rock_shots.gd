extends Node
## Captures des zones rocheuses : godot --path . res://tools/rock_shots.tscn -- <dossier>
## Lance le mode libre, masque le HUD et photographie récifs, îlot du phare et aiguilles.

const VIEWS := [
	["1_recif_R2", Vector3(160.0, 2.5, -425.0), Vector3(186.0, 1.5, -474.0)],
	["2_recif_R1", Vector3(-296.0, 2.5, -350.0), Vector3(-338.0, 1.5, -400.0)],
	["3_ilot_phare", Vector3(360.0, 7.0, -590.0), Vector3(430.0, 3.0, -715.0)],
	["4_aiguilles_est", Vector3(700.0, 5.0, -480.0), Vector3(630.0, 7.0, -395.0)],
	["5_cap_ouest", Vector3(-500.0, 4.0, -370.0), Vector3(-560.0, 3.0, -285.0)],
	# x seulement : caméra à 90 m de la côte, regard vers le pied de falaise
	["6_platier_est", Vector3(980.0, 3.0, -90.0), Vector3(980.0, 4.0, -15.0)],
	["7_platier_ouest", Vector3(-760.0, 3.0, -90.0), Vector3(-760.0, 4.0, -15.0)],
]

## -- <dossier> cote : vues de la côte (falaises, plage, lande) depuis la mer
const COTE := [
	["c1_falaises_est", Vector3(470.0, 4.0, -700.0), Vector3(620.0, 12.0, -380.0)],
	["c2_plage_lande", Vector3(60.0, 4.0, -260.0), Vector3(260.0, 12.0, 20.0)],
	["c3_falaises_ouest", Vector3(-420.0, 4.0, -560.0), Vector3(-620.0, 10.0, -280.0)],
	["c4_falaise_proche", Vector3(820.0, 3.0, -520.0), Vector3(860.0, 14.0, -390.0)],
	["c5_pied_falaise", Vector3(860.0, 2.5, -470.0), Vector3(860.0, 10.0, -390.0)],
]

var main: Node
var views: Array = VIEWS
var cam: Camera3D
var _t := 0.0
var _i := -1
var _dir := ""

func _ready() -> void:
	# -- <dossier> detail : rochers détaillés (sinon cubes, réglage par défaut)
	Settings.q["rocks_detail"] = OS.get_cmdline_user_args().has("detail")
	if OS.get_cmdline_user_args().has("cote"):
		views = COTE
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var args := OS.get_cmdline_user_args()
	_dir = ProjectSettings.globalize_path("res://shots/" + (args[0] if args.size() > 0 else "rochers"))
	DirAccess.make_dir_recursive_absolute(_dir)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	if _i < 0:
		main.start_free()
		main.hud.visible = false
		cam = Camera3D.new()
		cam.fov = 60.0
		cam.far = 4000.0
		main.add_child(cam)
		_i = 0
		_t = 0.0
		_place()
		return
	cam.make_current()
	_place()
	_t += delta
	if _t > 2.5:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join(views[_i][0] + ".png"))
		print("CAPTURE ", views[_i][0], " fps=", Engine.get_frames_per_second(),
			" prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_i += 1
		_t = 0.0
		if OS.get_cmdline_user_args().has("bascule") and _i == 1:
			# test de la bascule à chaud depuis le menu debug
			Settings.q["rocks_detail"] = not Settings.q["rocks_detail"]
			Settings.changed.emit("rocks_detail")
		if _i >= views.size():
			get_tree().quit()

func _place() -> void:
	if _i < views.size():
		var v = views[_i]
		var c: Vector3 = v[1]
		var t: Vector3 = v[2]
		if String(v[0]).begins_with("6") or String(v[0]).begins_with("7"):
			var sz: float = main.terrain.shore_z(c.x)
			c.z += sz
			t.z += sz
		cam.look_at_from_position(c, t, Vector3.UP)
