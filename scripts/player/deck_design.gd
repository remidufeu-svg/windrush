extends RefCounted
## Couleurs des planches BABOU SLALOM, BABOU STARSHIPS et BERNARD SLALOM (remi 25 déc. : « les
## planches de slalom, je peux pas les customiser »), réglées dans CUSTOM (custom_deck.gd) et
## sauvées dans Custom, une section par planche : "deck_slalom", "deck_rocket", "deck_bernard".
## La livrée d'origine est gardée : deck_recolor.gdshader ne change que la teinte des zones, et une
## planche jamais touchée garde ses matériaux d'origine.
## Gear inscrit les surfaces des planches du joueur (track) ; elles suivent Custom en direct. Les IA
## et les autres joueurs en ligne gardent la livrée d'origine (build_board(..., custom = false)).
## Pas de class_name : const DeckDesign = preload("res://scripts/player/deck_design.gd").

const Custom := preload("res://scripts/core/custom.gd")
const SH_DECK := "res://shaders/deck_recolor.gdshader"
const SH_PATCH := "res://shaders/strap_patch.gdshader"
const MASK := "res://assets/textures/boards/mask_%s.png"   # générés par tools/deck_masks.py

const MODELS := ["slalom", "rocket", "bernard"]

## Zones du pont : deck_a, deck_b, deck_c (aplats), accent (liserés, hexagones), logo (lettrage).
## Carène : bottom, bottom_logo (et accent). Pads avant / arrière, patch des straps.
const DEFAULTS := {
	"slalom": {"deck_a": "802121", "deck_b": "541f38", "deck_c": "303052", "accent": "ff814d", "logo": "f2ede6",
		"bottom": "333352", "bottom_logo": "d9dbe6", "pad": "333b57", "pad2": "c73333", "strap": "ff6b2e"},
	"rocket": {"deck_a": "3bc3bd", "deck_b": "0c58b5", "deck_c": "0d2f72", "accent": "c91e25", "logo": "cfe8ed",
		"bottom": "5cccc2", "bottom_logo": "2973c7", "pad": "1f6670", "pad2": "c73333", "strap": "61dbd6"},
	"bernard": {"deck_a": "609aa9", "deck_b": "556269", "deck_c": "1b3646", "accent": "db8678", "logo": "ddeaee",
		"bottom": "3a424b", "bottom_logo": "ced4d9", "pad": "1b1c21", "pad2": "1b1c21", "strap": "ff8f7a"},
}

## Couleur moyenne peinte de chaque zone du masque (ordre deck_a, deck_b, deck_c, accent, lettrage).
## Livrées de starships et bernard : valeurs affichées par tools/deck_masks.py.
const REFS := {
	"slalom|deck": ["802121", "541f38", "303052", "ff814d", "f2ede6"],
	"slalom|bottom": ["333352", "333352", "333352", "db332b", "d9dbe6"],
	"rocket|deck": ["3bc3bd", "0c58b5", "0d2f72", "c91e25", "cfe8ed"],
	"rocket|bottom": ["5cccc2", "5cccc2", "5cccc2", "db332b", "2973c7"],
	"bernard|deck": ["609aa9", "556269", "1b3646", "db8678", "ddeaee"],
	"bernard|bottom": ["3a424b", "3a424b", "3a424b", "ce7e72", "ced4d9"],
}
const ZONES := {
	"deck": ["deck_a", "deck_b", "deck_c", "accent", "logo"],
	"bottom": ["bottom", "bottom", "bottom", "accent", "bottom_logo"],
}

## Styles prêts à l'emploi, communs aux trois planches (Origine = livrée d'usine).
const PRESETS := [
	["Origine", {}],
	["Nuit", {"deck_a": "141619", "deck_b": "3a3f45", "deck_c": "141619", "accent": "dfe03a", "logo": "dfe03a",
		"bottom": "141619", "bottom_logo": "dfe03a", "pad": "3a3f45", "pad2": "141619", "strap": "dfe03a"}],
	["Lagon", {"deck_a": "f2f4f5", "deck_b": "1fb5b0", "deck_c": "0e5e66", "accent": "13204a", "logo": "13204a",
		"bottom": "1fb5b0", "bottom_logo": "f2f4f5", "pad": "0e5e66", "pad2": "1fb5b0", "strap": "f2f4f5"}],
	["Feu", {"deck_a": "f5c518", "deck_b": "f26a1b", "deck_c": "c8202a", "accent": "141619", "logo": "141619",
		"bottom": "c8202a", "bottom_logo": "f5c518", "pad": "141619", "pad2": "141619", "strap": "f5c518"}],
	["Course", {"deck_a": "f2f4f5", "deck_b": "c8202a", "deck_c": "141619", "accent": "c8202a", "logo": "141619",
		"bottom": "f2f4f5", "bottom_logo": "c8202a", "pad": "3a3f45", "pad2": "141619", "strap": "c8202a"}],
]

static var _slots: Array = []      # [[ArrayMesh, surface, modèle, partie, matériau d'origine]]
static var _mats := {}             # "modèle|partie" -> ShaderMaterial
static var _hooked := false


static func handles(model: String) -> bool:
	return DEFAULTS.has(model)


static func section(model: String) -> String:
	return "deck_" + model


static func defaults(model: String) -> Dictionary:
	return (DEFAULTS.get(model, DEFAULTS["slalom"]) as Dictionary).duplicate()


## Design du joueur : livrée d'usine complétée par la sauvegarde (codes "rrggbb").
static func player(model: String) -> Dictionary:
	var d := defaults(model)
	var saved := Custom.section(section(model))
	for k in saved:
		var v := str(saved[k]).trim_prefix("#").to_lower()
		if d.has(k) and v.length() == 6 and v.is_valid_hex_number():
			d[k] = v
	return d


static func save_player(model: String, d: Dictionary) -> void:
	var out := {}
	var defs := defaults(model)
	for k in defs:
		out[k] = str(d.get(k, defs[k])).trim_prefix("#").to_lower()
	Custom.set_many(section(model), out)


static func preset(model: String, i: int) -> Dictionary:
	var d := defaults(model)
	d.merge(PRESETS[clampi(i, 0, PRESETS.size() - 1)][1], true)
	return d


# --- Planches construites ----------------------------------------------------------------

## Inscrit une surface d'une planche du joueur. part : deck, bottom, pad, pad2, pad_edge, patch.
static func track(mesh: ArrayMesh, surface: int, model: String, part: String) -> void:
	if not _hooked:
		_hooked = true
		Custom.bus().changed.connect(func(sec: String) -> void:
			for m: String in MODELS:
				if sec == section(m):
					refresh(m))
	var slot := [mesh, surface, model, part, mesh.surface_get_material(surface)]
	_slots.append(slot)
	_apply(slot, player(model))


## Planche recopiée avec un autre aileron (Gear._swap_fin) : ses surfaces suivent aussi les couleurs.
static func retrack(old: ArrayMesh, mesh: ArrayMesh) -> void:
	for slot: Array in _slots.duplicate():
		if slot[0] == old:
			_slots.append([mesh, slot[1], slot[2], slot[3], slot[4]])


## Remet les couleurs du joueur sur toutes les planches déjà construites (jeu, accueil, aperçu).
static func refresh(model: String) -> void:
	var d := player(model)
	for slot: Array in _slots:
		if slot[2] == model:
			_apply(slot, d)


static func _apply(slot: Array, d: Dictionary) -> void:
	var mesh: ArrayMesh = slot[0]
	var model: String = slot[2]
	mesh.surface_set_material(int(slot[1]), _material(model, str(slot[3]), d, slot[4]))


## Matériau d'une partie : celui d'origine tant que ses couleurs sont celles d'usine.
static func _material(model: String, part: String, d: Dictionary, orig: Material) -> Material:
	var defs: Dictionary = DEFAULTS[model]
	var keys: Array = ZONES.get(part, [{"pad": "pad", "pad_edge": "pad", "pad2": "pad2", "patch": "strap"}.get(part, "pad")])
	var touched := false
	for k: String in keys:
		if d[k] != defs[k]:
			touched = true
	if not touched:
		return orig
	if part == "pad" or part == "pad2":
		return Gear._mat_cached("pad", Color.html(d[part]))
	if part == "pad_edge":
		return Gear._mat_cached("pad_edge", Color.html(d["pad"]))
	var id := model + "|" + part
	var m: ShaderMaterial = _mats.get(id)
	if m == null:
		m = ShaderMaterial.new()
		if part == "patch":
			m.shader = load(SH_PATCH)
			m.set_shader_parameter("from_col", Color.html(defs["strap"]))
		else:
			_setup_paint(m, model, part, orig as StandardMaterial3D)
		_mats[id] = m
	if part == "patch":
		m.set_shader_parameter("to_col", Color.html(d["strap"]))
		return m
	var from := PackedColorArray()
	var to := PackedColorArray()
	for i in keys.size():
		var ref := Color.html(REFS[id][i])
		from.append(ref)
		to.append(ref if d[keys[i]] == defs[keys[i]] else Color.html(d[keys[i]]))
	m.set_shader_parameter("from_col", from)
	m.set_shader_parameter("to_col", to)
	return m


## Même livrée et même vernis que le matériau d'origine, plus le masque des zones.
static func _setup_paint(m: ShaderMaterial, model: String, part: String, orig: StandardMaterial3D) -> void:
	m.shader = load(SH_DECK)
	m.set_shader_parameter("src_tex", orig.albedo_texture)
	m.set_shader_parameter("micro_n", orig.detail_normal)
	m.set_shader_parameter("rough", orig.roughness)
	m.set_shader_parameter("spec", orig.metallic_specular)
	m.set_shader_parameter("clear", orig.clearcoat if orig.clearcoat_enabled else 0.0)
	m.set_shader_parameter("clear_rough", orig.clearcoat_roughness)
	var mask: Texture2D
	if model == "bernard" or (model == "rocket" and part == "deck"):
		mask = load(MASK % ("starships_deck" if model == "rocket" else "bernard_" + part))
	else:
		mask = Gear.deck_zone_mask(model, part == "bottom")
	m.set_shader_parameter("mask_tex", mask)
