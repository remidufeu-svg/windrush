extends RefCounted
## Récompenses de niveau (remi 18 déc.) : ce que débloque chaque niveau du rider, pour l'annonce de
## montée de niveau (level_up_fx.gd) et le bilan. NE POSSÈDE RIEN : lit les tables de la boutique
## (shop.gd : ITEMS.level, PATTERN_LEVEL, COLOR_LEVEL) et ajoute un TITRE de rider à chaque niveau, de sorte
## que tous les niveaux donnent quelque chose, même ceux où la boutique n'ouvre rien.
## Pas de class_name : const LevelRewards := preload("res://scripts/core/level_rewards.gd").

const Shop := preload("res://scripts/core/shop.gd")
const SailDesign := preload("res://scripts/player/sail_design.gd")

## Titre de rider par niveau (affiché sous "NIVEAU X").
const TITLES := [
	"Mousse", "Novice", "Apprenti", "Glisseur", "Régatier", "Planeur", "Barreur", "Fonceur", "Équilibriste", "Rider confirmé",
	"Chasseur de rafales", "Loup de mer", "Aviateur", "Gréeur", "Sauteur", "Compétiteur", "Maître du jibe", "Tacticien", "Cap Horn", "Rider d'élite",
	"Champion de baie", "Foudre", "Légende locale", "Seigneur du large", "Virtuose", "Titan", "Tempête vivante", "Maître des vents", "Mythe", "Légende WINDCHASERS",
]


static func title(level: int) -> String:
	return str(TITLES[clampi(level, 1, TITLES.size()) - 1])


## Ce que débloque ce niveau : [{kind: "board"|"sail"|"pattern"|"color"|"title", label, sub, color (hex, couleurs)}].
## Le titre est toujours en premier.
static func rewards_for(level: int) -> Array:
	var out: Array = [{"kind": "title", "label": title(level), "sub": "Titre de rider"}]
	for it in Shop.ITEMS:
		if int(it.level) == level and level > 1:
			out.append({"kind": str(it.cat), "label": str(it.name), "sub": "Disponible en SURF SHOP"})
	for k in Shop.PATTERN_LEVEL:
		if int(Shop.PATTERN_LEVEL[k]) == level and int(k) < SailDesign.PATTERNS.size():
			out.append({"kind": "pattern", "label": "Motif " + str(SailDesign.PATTERNS[int(k)]), "sub": "Pour tes voiles"})
	for k in Shop.COLOR_LEVEL:
		if int(Shop.COLOR_LEVEL[k]) == level and int(k) < SailDesign.PALETTE.size():
			out.append({"kind": "color", "label": "Couleur " + str(SailDesign.PALETTE[int(k)][0]), "sub": "Pour tes voiles", "color": str(SailDesign.PALETTE[int(k)][1])})
	return out
