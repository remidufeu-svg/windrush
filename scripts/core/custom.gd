extends RefCounted
## Personnalisation du joueur (page CUSTOM de l'accueil), sauvegardée dans user://custom.cfg.
## Sections : "sail_<modèle>" (décor de chaque voile, voir SailDesign ; "sail" = ancien décor commun) et "rider" (planchiste, fil rider).
## Pas de class_name (cache global de l'éditeur) : const Custom = preload("res://scripts/core/custom.gd").
##   Custom.get_v("sail_slalom", "main", "0e5e66")   Custom.set_v("sail_slalom", "main", "c8202a")
##   Custom.bus().changed.connect(func(section: String) -> void: ...)

const PATH := "user://custom.cfg"

static var _cfg: ConfigFile = null
static var _bus: Bus = null


class Bus extends RefCounted:
	signal changed(section: String)


static func bus() -> Bus:
	if _bus == null:
		_bus = Bus.new()
	return _bus


## Fermeture du jeu : à lâcher avant la fin de GDScript. Les abonnés sont des fonctions de scripts que Godot
## libère sans ordre garanti : un _bus encore vivant à ce moment-là le fait planter.
static func close() -> void:
	_bus = null


static func _file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)   # absent au premier lancement : reste vide
	return _cfg


static func get_v(section: String, key: String, default: Variant = null) -> Variant:
	return _file().get_value(section, key, default)


## Écrit une valeur, sauve le fichier tout de suite et prévient les abonnés (signal changed).
static func set_v(section: String, key: String, value: Variant) -> void:
	_file().set_value(section, key, value)
	_file().save(PATH)
	bus().changed.emit(section)


## Plusieurs valeurs d'un coup (une seule sauvegarde, un seul signal).
static func set_many(section: String, values: Dictionary) -> void:
	for k in values:
		_file().set_value(section, k, values[k])
	_file().save(PATH)
	bus().changed.emit(section)


## Toute la section (copie), {} si absente.
static func section(section_name: String) -> Dictionary:
	var out := {}
	var f := _file()
	if f.has_section(section_name):
		for k in f.get_section_keys(section_name):
			out[k] = f.get_value(section_name, k)
	return out


static func clear_section(section_name: String) -> void:
	var f := _file()
	if f.has_section(section_name):
		f.erase_section(section_name)
	f.save(PATH)
	bus().changed.emit(section_name)
