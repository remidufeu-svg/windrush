extends Node
## Deux voiles ne portent jamais le même coloris (banc headless, 5 s) :
##   HOME=/tmp/essai godot --headless --path . res://tools/sail_colors_test.tscn
## HOME à part : le banc écrit un inventaire et des décors.

const SD := preload("res://scripts/player/sail_design.gd")
const Custom := preload("res://scripts/core/custom.gd")
const Shop := preload("res://scripts/core/shop.gd")
var _bad := 0


func _ready() -> void:
	if OS.get_environment("HOME") in ["", "/root"] or OS.has_feature("windows"):
		push_error("Lancer avec un HOME à part : ce banc écrit dans la sauvegarde")
		get_tree().quit(1)
		return
	Shop.set_dev_unlock(true)
	_fresh()
	check(_all_different(), "voiles neuves : quatre coloris")
	# ancien décor commun recopié dans chaque voile, comme chez les joueurs d'avant
	_fresh()
	var old := SD.DEFAULT.duplicate()
	old["number"] = 12
	Settings.sail_model = "race"
	for m in SD.COLORED:
		Custom.set_many(SD.section(m), old)
	check(_all_different(), "copies de l'ancien décor : séparées")
	check(SD.same_colors(SD.player("slalom"), old), "la FREERIDE garde ses couleurs d'origine")
	check(int(SD.player("race").number) == 12 and not Custom.section("sail_race_avant").is_empty(), "numéro gardé, ancien décor conservé")
	# voile achetée aux couleurs d'une voile personnalisée
	_fresh()
	Shop.set_dev_unlock(false)
	SD.player("slalom")
	SD.save_player(SD.preset(2), "slalom")
	Shop.set_dev_unlock(true)
	check(SD.same_colors(SD.player("slalom"), SD.preset(2)) and _all_different(), "achat : la voile du joueur garde ses couleurs, la neuve change")
	# page CUSTOM : tous les choix
	_fresh()
	Settings.sail_model = "slalom"
	var layer := CanvasLayer.new()
	add_child(layer)
	var page: Control = load("res://scripts/ui/custom_page.gd").new()
	page.size = Vector2(1600, 900)
	layer.add_child(page)
	page.build(1.0)
	page.refresh()
	page._set_all(SD.preset(2))
	check(_all_different() and page._taken.text != "", "style d'une autre voile refusé : " + page._taken.text)
	for m in SD.COLORED:
		Settings.sail_model = m
		page.refresh()
		for sw in page._swatches:
			for i in SD.PALETTE.size():
				sw.picked.emit(sw.key, sw._val(i))
				if not _all_different():
					check(false, "%s %s %s" % [m, sw.key, SD.PALETTE[i][0]])
					return
		page._reset_sail()
		check(_all_different(), "%s : aucune couleur de la palette ne crée de doublon" % m)
	print("ÉCHECS : %d" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
	print("%s  %s" % ["ok " if ok else "NON", what])


func _fresh() -> void:
	for m in SD.COLORED:
		Custom.clear_section(SD.section(m))
		Custom.clear_section(SD.section(m) + "_avant")
	SD._checked = []
	Settings.sail_model = "slalom"


func _all_different() -> bool:
	for a in SD.COLORED:
		for b in SD.COLORED:
			if a != b and SD.same_colors(SD.player(a), SD.player(b)):
				return false
	return true
