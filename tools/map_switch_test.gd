extends Node
## Test du changement de map : godot --path . res://tools/map_switch_test.tscn
## Port Gwen -> page des maps (capture, Hookoka/Dakala verrouillées) -> DAKALA forcée par
## main.switch_map (outil de dev, le menu la refuse) -> rechargement -> page des modes (capture).
static var phase := 0
var main: Node
var _t := 0.0
var _done := false

func _ready() -> void:
	if phase == 0:
		Terrain._set_id(Terrain.DEFAULT_MAP)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built or _done:
		return
	_t += delta
	if _t < 4.0:
		return
	var dir := ProjectSettings.globalize_path("res://shots/maps")
	DirAccess.make_dir_recursive_absolute(dir)
	if phase == 0:
		main.menu._show_now(GameMenu.Page.MAPS)
		if _t < 6.0:
			return
		get_viewport().get_texture().get_image().save_png(dir.path_join("menu_maps.png"))
		print("PHASE0 map=", Terrain.map_id, " page=", main.menu._page)
		phase = 1
		_done = true
		main.switch_map("dakala")
	else:
		print("PHASE1 map=", Terrain.map_id, " page=", main.menu._page, " (MODES=", GameMenu.Page.MODES, ") pending='", Terrain.pending_page, "'")
		get_viewport().get_texture().get_image().save_png(dir.path_join("menu_modes_dakala.png"))
		_done = true
		get_tree().quit()
