extends Node
## Vues de la côte pour juger les couleurs : godot --path . res://tools/coast_shots.tscn -- <dossier> [niveau]
const VIEWS := [
	["c1_falaises_est", Vector3(470.0, 4.0, -700.0), Vector3(620.0, 12.0, -380.0)],
	["c2_plage_lande", Vector3(60.0, 4.0, -260.0), Vector3(260.0, 12.0, 20.0)],
	["c4_falaise_proche", Vector3(820.0, 3.0, -520.0), Vector3(860.0, 14.0, -390.0)],
	["c6_haut", Vector3(700.0, 45.0, -560.0), Vector3(900.0, 10.0, -300.0)],
]
## -- <dossier> <niveau> pres : rochers vus de près (matière PBR)
const PRES := [
	["r1_recif_pres", Vector3(176.0, 2.2, -452.0), Vector3(186.0, 1.0, -474.0)],
	["r2_recif_moyen", Vector3(166.0, 3.0, -435.0), Vector3(186.0, 1.5, -474.0)],
	["r3_ilot", Vector3(395.0, 4.0, -650.0), Vector3(430.0, 3.0, -715.0)],
	["r4_cap", Vector3(-530.0, 3.0, -330.0), Vector3(-560.0, 2.0, -285.0)],
]
var views: Array = VIEWS
var main: Node
var cam: Camera3D
var _t := 0.0
var _i := -1
var _dir := ""
var _lvl := 2

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		_lvl = int(args[1])
	if args.has("pres"):
		views = PRES
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_dir = ProjectSettings.globalize_path("res://shots/" + (args[0] if args.size() > 0 else "cote"))
	DirAccess.make_dir_recursive_absolute(_dir)

func _hide_ui(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer and c.layer != 0 and not String(c.name).to_lower().contains("post"):
			c.visible = false
		if c is CanvasItem and not (c is Node3D):
			if c.get_parent() == main:
				c.visible = false

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	if _i < 0:
		main.start_free(_lvl)
		cam = Camera3D.new()
		cam.fov = 60.0
		cam.far = 4000.0
		main.add_child(cam)
		_i = 0
		_t = 0.0
	_hide_ui(main)
	if main.menu:
		main.menu.visible = false
	main.hud.visible = false
	cam.make_current()
	var v = views[_i]
	cam.look_at_from_position(v[1], v[2], Vector3.UP)
	_t += delta
	if _t > 2.5:
		get_viewport().get_texture().get_image().save_png(_dir.path_join(v[0] + ".png"))
		print("CAPTURE ", v[0])
		_i += 1
		_t = 0.0
		if _i >= views.size():
			get_tree().quit()
