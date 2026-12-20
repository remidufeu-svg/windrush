extends RefCounted
## Couleurs des planches foil et des foils (remi 14 déc. : tout le matériel se personnalise),
## réglées dans la page CUSTOM (onglet FOIL) et sauvées dans Custom (user://custom.cfg).
## Deux sections : "foil" (planche de windfoil BABOU SKYFISH + son foil) et "wingfoil"
## (planche BABOU SKYWING + foil de wing). Couleurs = codes de SailDesign.PALETTE ou "carbon".
## Gear lit player(section) et suit Custom.bus().changed (Gear.refresh_foil_design).
## Pas de class_name : const FoilDesign = preload("res://scripts/player/foil_design.gd").

const Custom := preload("res://scripts/core/custom.gd")
const CARBON := "carbon"

## Clés : deck_a couleur 1 du pont, deck_b couleur 2 (dégradé ou marbrure), tail poupe,
## logo marquages BABOU, pad / pad2 pads (pad2 = pad arrière de la SKYWING), wing aile
## (couleur de résine ou carbone), wing_ink marquages de l'aile, label étiquette du mât.
const DEFAULTS := {
	"foil": {"deck_a": "13204a", "deck_b": "f26a1b", "tail": "f26a1b", "logo": "ff9a1e",
		"pad": "f2f4f5", "pad2": "f2f4f5", "wing": "1fb5b0", "wing_ink": "0e5e66", "label": "1fb5b0"},
	"wingfoil": {"deck_a": "f26a1b", "deck_b": "c8202a", "tail": "3a3f45", "logo": "f2f4f5",
		"pad": "b9c0c5", "pad2": "3a3f45", "wing": CARBON, "wing_ink": "b9c0c5", "label": CARBON},
}

## Modèles prêts à l'emploi (boutons de l'onglet FOIL).
const PRESETS := [
	["Origine", {}],
	["Nuit", {"deck_a": "141619", "deck_b": "3a3f45", "tail": "141619", "logo": "dfe03a", "pad": "3a3f45",
		"pad2": "141619", "wing": CARBON, "wing_ink": "dfe03a", "label": CARBON}],
	["Lagon", {"deck_a": "f2f4f5", "deck_b": "1fb5b0", "tail": "0e5e66", "logo": "0e5e66", "pad": "f2f4f5",
		"pad2": "0e5e66", "wing": "1fb5b0", "wing_ink": "13204a", "label": "f2f4f5"}],
	["Feu", {"deck_a": "c8202a", "deck_b": "f5c518", "tail": "141619", "logo": "f2f4f5", "pad": "141619",
		"pad2": "141619", "wing": "f26a1b", "wing_ink": "141619", "label": "c8202a"}],
	["Course", {"deck_a": "f2f4f5", "deck_b": "1f5fd1", "tail": "13204a", "logo": "c8202a", "pad": "3a3f45",
		"pad2": "3a3f45", "wing": CARBON, "wing_ink": "f2f4f5", "label": "1f5fd1"}],
]


static func defaults(section: String) -> Dictionary:
	return (DEFAULTS.get(section, DEFAULTS["foil"]) as Dictionary).duplicate()


## Design du joueur pour une section : défauts complétés par la sauvegarde.
static func player(section: String) -> Dictionary:
	var d := defaults(section)
	var saved := Custom.section(section)
	for k in saved:
		if d.has(k):
			d[k] = saved[k]
	return d


static func save_player(section: String, d: Dictionary) -> void:
	var out := {}
	for k in defaults(section):
		out[k] = d.get(k, defaults(section)[k])
	Custom.set_many(section, out)


static func preset(section: String, i: int) -> Dictionary:
	var d := defaults(section)
	var p: Dictionary = PRESETS[clampi(i, 0, PRESETS.size() - 1)][1]
	for k in p:
		d[k] = p[k]
	return d


static func is_carbon(v: Variant) -> bool:
	return str(v) == CARBON


static func color_of(v: Variant) -> Color:
	if v is Color:
		return v
	var s := str(v)
	if s == CARBON or s == "":
		return Color(0.05, 0.05, 0.055)
	return Color.html(s)
