extends Control
## Banc de la page RUSHCUSTOM seule (fond uni) : chaque onglet en BASIQUE puis en AVANCÉ.
##   godot --path . --resolution 1600x900 res://tools/custom_page_shots.tscn -- <dossier>
const CustomPage := preload("res://scripts/ui/custom_page.gd")
var _dir := "shots_custom"
var _f := 0
var _i := 0
var page: Control

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.contains("="):
			_dir = a
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.45, 0.6)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	page = CustomPage.new()
	add_child(page)
	page.call("build", UITheme.ui_scale(self))
	DirAccess.make_dir_recursive_absolute(_dir)

func _process(_dt: float) -> void:
	_f += 1
	var ids: Array = page.get("_tab_ids")
	if _f % 6 != 0:
		return
	var n := ids.size() * 2
	if _i > 0:
		var k := _i - 1
		get_viewport().get_texture().get_image().save_png(_dir.path_join("custom_%d_%s.png" % [ids[k / 2], "avance" if k % 2 == 1 else "basique"]))
	if _i >= n:
		page.call("_set_advanced", false)
		get_tree().quit()
		return
	page.call("_set_tab", ids[_i / 2])
	page.call("_set_advanced", _i % 2 == 1)
	_i += 1
