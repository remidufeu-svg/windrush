extends RefCounted
## SURF SHOP : catalogue, inventaire, achats, niveaux requis.
## Un objet demande son niveau (RiderLevel) ET son prix en FINS (Wallet). Le matériel de départ
## est offert. Personnaliser (couleurs, motifs) ce qu'on possède est gratuit ; certains motifs et
## couleurs se débloquent par niveau seul (voir PATTERN_LEVEL / COLOR_LEVEL).
## Inventaire : user://inventory.cfg. Pas de class_name : const Shop = preload("res://scripts/core/shop.gd").
##
## Ajouter un objet : une ligne dans ITEMS. "set" = réglages posés à l'équipement (clés de Settings).
## Débloquer tout (essais) : Shop.set_dev_unlock(true) ou [dev] all=true dans user://inventory.cfg.

const RiderLevel := preload("res://scripts/core/rider_level.gd")
const Wallet := preload("res://scripts/core/wallet.gd")
const SailDesignS := preload("res://scripts/player/sail_design.gd")

const SAVE_PATH := "user://inventory.cfg"

## Anciens identifiants (une entrée par taille) -> modèle : un achat ancien vaut le modèle.
const LEGACY := {"foil_1250": "foil_speed", "foil_1450": "foil_speed", "wfoil_1100": "wfoil_speed", "wfoil_1500": "wfoil_speed",
	"wing_3": "wing_pro", "wing_7": "wing_pro"}

## Catégories (onglets de la boutique).
const CATS := [["board", "Planches"], ["fin", "Ailerons"], ["sail", "Voiles"], ["boom", "Wishbones"], ["foil", "Foils"], ["wing", "Wings"], ["acc", "Accessoires"]]

## id, cat, nom, famille, niveau, prix FINS, description, set, stats (0 à 10 : vitesse, planing, maniabilité, saut)
## Prix et niveaux : tableau materiel_a_faire.xlsx (Club 1 500 / 1 000), les planches et voiles Série et Pro
## s'ajouteront ici quand leurs modèles existeront en jeu.
const ITEMS := [
	{"id": "board_rocket", "cat": "board", "name": "BABOU STARSHIPS", "family": "Freeride", "level": 1, "price": 0,
		"desc": "Colle à l'eau, déjauge tôt, stable et tolérante. Offerte au départ.", "set": {"board_model": "rocket"}, "stats": [6, 9, 6, 4]},
	{"id": "board_slalom", "cat": "board", "name": "BABOU SLALOM", "family": "Slalom", "level": 4, "price": 1500,
		"desc": "La plus rapide, nez qui vole, décolle du clapot. Large en virage.", "set": {"board_model": "slalom"}, "stats": [10, 5, 3, 4]},
	# BERNARD SLALOM (remi 19 déc.) : planche haut de gamme, "elle coûte cher"
	{"id": "board_bernard", "cat": "board", "name": "BERNARD SLALOM", "family": "Slalom", "level": 25, "price": 25000,
		"desc": "Slalom de course en carbone. La plus rapide de toutes, exigeante en virage.", "set": {"board_model": "bernard"}, "stats": [10, 5, 2, 3]},
	{"id": "board_wave", "cat": "board", "name": "BABOU REEF", "family": "Vague", "level": 8, "price": 1500,
		"desc": "Courte et vive, tourne serré, saute haut, file sur la face des vagues.", "set": {"board_model": "wave"}, "stats": [4, 4, 10, 9]},
	{"id": "board_foil", "cat": "board", "name": "BABOU SKYFISH", "family": "Foil", "level": 12, "price": 4000,
		"desc": "Vole au-dessus de l'eau dès 8 à 10 nœuds. Rapide, silencieuse, technique.", "set": {"board_model": "foil"}, "stats": [8, 10, 5, 2]},
	{"id": "sail_freeride", "cat": "sail", "name": "SHOTSAIL FREERIDE", "family": "Freeride", "level": 1, "price": 0,
		"desc": "Puissante et douce, facile à régler. Offerte au départ.", "set": {"sail_model": "slalom"}, "stats": [6, 8, 6, 5]},
	{"id": "sail_slalom", "cat": "sail", "name": "SHOTSAIL SLALOM CAM", "family": "Slalom", "level": 6, "price": 1000,
		"desc": "7 lattes, 3 cams, profil fixe. Vitesse de pointe.", "set": {"sail_model": "rafale"}, "stats": [9, 8, 3, 3]},
	{"id": "sail_wave", "cat": "sail", "name": "SHOT WAVE", "family": "Vague", "level": 8, "price": 1000,
		"desc": "Voile de vague : 3 lattes, sans cambers, chute ouverte, fenêtre. Légère et maniable.", "set": {"sail_model": "wave"}, "stats": [4, 6, 10, 9]},
	{"id": "sail_foil", "cat": "sail", "name": "SHOTSAIL FOIL RACE", "family": "Foil", "level": 15, "price": 5000,
		"desc": "Voile de windfoil sportive : wishbone court, 3 cams. Décolle plus tôt, pompe mieux, stable en vol.", "set": {"sail_model": "foil"}, "stats": [8, 9, 4, 3]},
	{"id": "sail_race", "cat": "sail", "name": "SHOTSAIL RACE CAM", "family": "Course", "level": 20, "price": 12000,
		"desc": "7 lattes, 4 cams. Version course, la plus rapide.", "set": {"sail_model": "race"}, "stats": [10, 9, 2, 2]},
	# --- Wishbones, vendus à part des voiles (remi 25 déc.)
	{"id": "boom_alu", "cat": "boom", "name": "KORRIG ALU", "family": "Wishbone", "level": 1, "price": 0, "kind": "boom",
		"desc": "Wishbone en aluminium, simple et solide. Offert au départ.", "set": {"boom_model": "alu"}, "stats": [0, 0, 0, 0]},
	{"id": "boom_carbon", "cat": "boom", "name": "KORRIG CARBONE", "family": "Wishbone", "level": 5, "price": 1200, "kind": "boom",
		"desc": "Wishbone en carbone tissé, à laquer dans la couleur de ton choix.", "set": {"boom_model": "carbon"}, "stats": [0, 0, 0, 0]},
	{"id": "boom_pro", "cat": "boom", "name": "KORRIG PRO", "family": "Wishbone", "level": 14, "price": 5000, "kind": "boom",
		"desc": "Wishbone carbone de course : la bordure se règle en navigation, sans revenir à la plage.", "set": {"boom_model": "pro"}, "stats": [0, 0, 0, 0]},
	# --- Ailerons, vendus à part des planches (remi 25 déc.) : un modèle et ses tailles, comme les foils
	{"id": "fin_babou", "cat": "fin", "name": "AILERON BABOU", "family": "Aileron", "level": 1, "price": 0, "kind": "fin",
		"desc": "Aileron polyvalent en 40 et 44 cm. Offert au départ.", "set": {"fin_cm": 44.0},
		"size_key": "fin_cm", "sizes": [40.0, 44.0], "stats": [0, 0, 0, 0]},
	{"id": "fin_brise", "cat": "fin", "name": "AILERON BRISE", "family": "Aileron", "level": 6, "price": 800, "kind": "fin",
		"desc": "Petit aileron de 36 cm : du contrôle dans la brise et le clapot, mais moins de remontée au vent.", "set": {"fin_cm": 36.0},
		"size_key": "fin_cm", "sizes": [36.0], "stats": [0, 0, 0, 0]},
	{"id": "fin_large", "cat": "fin", "name": "AILERON PUISSANCE", "family": "Aileron", "level": 9, "price": 1000, "kind": "fin",
		"desc": "Grand aileron de 48 cm : déjauge plus tôt et remonte mieux au vent, pour les grandes voiles.", "set": {"fin_cm": 48.0},
		"size_key": "fin_cm", "sizes": [48.0], "stats": [0, 0, 0, 0]},
	# --- Foils (aile avant) : windfoil et wingfoil, vendus à part des planches (remi 19 déc.). "set" = réglage de Settings.
	# Ailes de foil, wings et planche de wingfoil : on achète un MODÈLE, pas une taille. Toutes les tailles du modèle
	# ("sizes", valeurs de Settings "size_key") sont débloquées avec lui ; "set" = taille posée à l'équipement.
	{"id": "foil_babou", "cat": "foil", "name": "BABOU AILE", "family": "Windfoil", "level": 1, "price": 0, "kind": "front",
		"desc": "Aile polyvalente en 1750 et 2000 cm² : décollage facile, stable. Offerte au départ.", "set": {"foil_cm2": 1750.0},
		"size_key": "foil_cm2", "sizes": [1750.0, 2000.0], "stats": [5, 9, 5, 4], "area": 1750.0},
	{"id": "foil_speed", "cat": "foil", "name": "BABOU AILE SPEED", "family": "Windfoil", "level": 10, "price": 2500, "kind": "front",
		"desc": "Ailes de vitesse en 1250 et 1450 cm² : décollage tardif, très rapides, pour la brise.", "set": {"foil_cm2": 1450.0},
		"size_key": "foil_cm2", "sizes": [1250.0, 1450.0], "stats": [9, 5, 7, 5], "area": 1250.0},
	{"id": "wfoil_skywing", "cat": "foil", "name": "SKYWING AILE", "family": "Wingfoil", "level": 1, "price": 0, "kind": "front",
		"desc": "Aile polyvalente en 1900 et 2400 cm² : décolle tôt, facile. Offerte au départ.", "set": {"wing_foil_cm2": 1900.0},
		"size_key": "wing_foil_cm2", "sizes": [1900.0, 2400.0], "stats": [5, 9, 5, 4], "area": 1900.0},
	{"id": "wfoil_speed", "cat": "foil", "name": "SKYWING AILE SPEED", "family": "Wingfoil", "level": 14, "price": 3000, "kind": "front",
		"desc": "Ailes de vitesse en 1100 et 1500 cm² : nerveuses, pour la brise, décollage tardif.", "set": {"wing_foil_cm2": 1500.0},
		"size_key": "wing_foil_cm2", "sizes": [1100.0, 1500.0], "stats": [9, 5, 7, 5], "area": 1100.0},
	{"id": "wing_shotsail", "cat": "wing", "name": "SHOTSAIL WING", "family": "Wingfoil", "level": 1, "price": 0, "kind": "wing",
		"desc": "La wing polyvalente en 4, 5 et 6 m². Offerte au départ.", "set": {"wing_m2": 5.0},
		"size_key": "wing_m2", "sizes": [4.0, 5.0, 6.0], "stats": [6, 7, 7, 6], "area": 5.0},
	{"id": "wing_pro", "cat": "wing", "name": "SHOTSAIL WING PRO", "family": "Wingfoil", "level": 12, "price": 2500, "kind": "wing",
		"desc": "Les extrêmes en 3 et 7 m² : petite wing de brise forte, très grande wing de petit temps.", "set": {"wing_m2": 3.0},
		"size_key": "wing_m2", "sizes": [3.0, 7.0], "stats": [6, 7, 7, 6], "area": 7.0},
	{"id": "wboard_skywing", "cat": "board", "name": "BABOU SKYWING", "family": "Wingfoil", "level": 1, "price": 0, "kind": "wboard",
		"desc": "Planche de wingfoil en 85, 105 et 125 L. Offerte au départ.", "set": {"wing_board_l": 105.0},
		"size_key": "wing_board_l", "sizes": [85.0, 105.0, 125.0], "stats": [7, 7, 7, 6], "vol": 105.0},
	{"id": "acc_helmet", "cat": "acc", "name": "CASQUE IMPACT", "family": "Protection", "level": 5, "price": 1500, "kind": "helmet",
		"desc": "Casque d'impact : réduit d'un quart la perte de FINS après une catapulte.", "custom": ["rider", "helmet"], "set": {}, "stats": [0, 0, 0, 0]},
	{"id": "acc_vest", "cat": "acc", "name": "GILET IMPACT", "family": "Protection", "level": 8, "price": 2500, "kind": "vest",
		"desc": "Gilet d'impact : réduit d'un quart la perte de FINS après une catapulte, et flotte.", "custom": ["rider", "vest"], "set": {}, "stats": [0, 0, 0, 0]},
	{"id": "acc_cap", "cat": "acc", "name": "CASQUETTE WINDCHASERS LOVERS", "family": "Collector", "level": 3, "price": 800, "kind": "cap",
		"desc": "Casquette trucker collector, écusson brodé WINDCHASERS lovers. Purement pour le style.", "custom": ["rider", "cap"], "set": {}, "stats": [0, 0, 0, 0]},
	{"id": "acc_glasses", "cat": "acc", "name": "LUNETTES PAOLO", "family": "Style", "level": 4, "price": 1200, "kind": "glasses",
		"desc": "Lunettes de soleil PAOLO : monture acétate, verres miroir. Cinq montures, cinq verres.", "custom": ["rider", "glasses"], "set": {}, "stats": [0, 0, 0, 0]},
]


## Rareté (remi 21 déc.) : base gratuite = 4 coloris unis (blanc, gris perle, anthracite, noir), uni et classique ;
## le reste se gagne par niveau. Les mêmes verrous valent pour les styles, l'aléatoire et les préréglages.
## Motifs de voile (index de SailDesign.PATTERN) : niveau requis, sans FINS. Absent = libre (0 Classique, 7 Uni).
const PATTERN_LEVEL := {1: 4, 2: 7, 3: 10, 4: 13, 5: 17, 6: 21, 8: 25, 9: 28}
## Couleurs de la palette (index de SailDesign.PALETTE) : les 4 premières sont libres.
const COLOR_LEVEL := {4: 2, 5: 3, 6: 4, 7: 5, 8: 7, 9: 8, 10: 9, 11: 11, 12: 12, 13: 13, 14: 14, 15: 16, 16: 17, 17: 18, 18: 20, 19: 21, 20: 22, 21: 23, 22: 25, 23: 26, 24: 27}
## Réglages de détail verrouillés : clé -> {valeur: niveau}.
const SEG_LEVEL := {"film": {1: 8, 2: 12, 3: 16}, "film_tint": {1: 14, 2: 20}, "finish": {2: 10}}

static var _cf: ConfigFile = null
static var _bus: Bus = null


class Bus extends RefCounted:
	signal changed


static func bus() -> Bus:
	if _bus == null:
		_bus = Bus.new()
	return _bus


static func _file() -> ConfigFile:
	if _cf == null:
		_cf = ConfigFile.new()
		_cf.load(SAVE_PATH)
	return _cf


## Passage aux wishbones et ailerons vendus à part (25 déc.), une seule fois, au lancement du jeu. Avant, tous
## les wishbones allaient avec les voiles et toutes les tailles d'aileron avec les planches : un joueur qui a
## déjà une partie garde tout, et son wishbone équipé. Un nouveau joueur part avec le matériel offert.
## Lit les sauvegardes sans en créer : leur présence dit au tutoriel si c'est un premier lancement.
static func split_parts() -> void:
	var st := _settings()
	if st == null or int(st.get("parts_v")) >= 1:
		return
	const CustomS := preload("res://scripts/core/custom.gd")
	var sail: Dictionary = CustomS.section("sail")
	var rider := ConfigFile.new()
	rider.load(RiderLevel.SAVE_PATH)
	Wallet.get_balance()
	if not sail.is_empty() or _file().has_section("owned") or Wallet.total > 0 or int(rider.get_value("rider", "xp", 0)) > 0:
		for it in ITEMS:
			if str(it.cat) in ["boom", "fin"] and int(it.price) > 0:
				_file().set_value("owned", str(it.id), true)
		_file().save(SAVE_PATH)
		st.set("boom_model", SailDesignS.BOOM_IDS[clampi(int(sail.get("boom_model", 1)), 0, 2)])
	st.call("set_value", "parts_v", 1)


static func items(cat: String = "") -> Array:
	var out: Array = []
	for it in ITEMS:
		if cat == "" or str(it.cat) == cat:
			out.append(it)
	return out


static func item(id: String) -> Dictionary:
	for it in ITEMS:
		if str(it.id) == id:
			return it
	return {}


static func dev_unlock() -> bool:
	return bool(_file().get_value("dev", "all", false))


static func set_dev_unlock(on: bool) -> void:
	_file().set_value("dev", "all", on)
	_file().save(SAVE_PATH)
	bus().changed.emit()


## L'objet est-il à nous ? (départ offert, acheté, ou débloquer tout)
static func owned(id: String) -> bool:
	var it := item(id)
	if it.is_empty():
		return false
	if dev_unlock() or (int(it.price) == 0 and int(it.level) <= 1):
		return true
	if bool(_file().get_value("owned", id, false)):
		return true
	for old in LEGACY:
		if str(LEGACY[old]) == id and bool(_file().get_value("owned", old, false)):
			return true
	return false


static func level_ok(id: String) -> bool:
	var it := item(id)
	return not it.is_empty() and RiderLevel.get_level() >= int(it.level)


## "owned" | "buyable" | "need_level" | "need_fins"
static func status(id: String) -> String:
	if owned(id):
		return "owned"
	if not level_ok(id):
		return "need_level"
	if Wallet.get_balance() < int(item(id).price):
		return "need_fins"
	return "buyable"


## Achète l'objet : niveau, solde, débit, sauvegarde. Renvoie true si c'est fait.
static func buy(id: String) -> bool:
	if status(id) != "buyable":
		return false
	if not Wallet.spend(int(item(id).price)):
		return false
	_file().set_value("owned", id, true)
	_file().save(SAVE_PATH)
	bus().changed.emit()
	return true


static func _settings() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Settings")
	return null


## Équipe un objet possédé : pose ses réglages dans Settings.
static func equip(id: String) -> bool:
	if not owned(id):
		return false
	var st := _settings()
	if st == null:
		return false
	var it := item(id)
	if it.has("custom"):
		var cu: Array = it.custom
		const CustomS := preload("res://scripts/core/custom.gd")
		CustomS.set_v(str(cu[0]), str(cu[1]), not bool(CustomS.get_v(str(cu[0]), str(cu[1]), false)))
		bus().changed.emit()
		return true
	if it.has("sizes"):
		# un modèle à tailles : on garde la taille actuelle si elle en fait partie, sinon la taille par défaut
		var sk := str(it.size_key)
		if not _in_sizes(it, _sv(st, sk)):
			st.call("set_value", sk, it.set[sk])
		bus().changed.emit()
		return true
	for k in it.set:
		if str(st.get(k)) != str(it.set[k]):
			if str(k) == "board_model":
				st.call("set_value", "board_l", 0.0)   # volume habituel du nouveau modèle
			st.call("set_value", k, it.set[k])
		load("res://scripts/core/mode_gear.gd").call("prefer", str(k), str(it.set[k]))   # load : ModeGear lit déjà la boutique
	bus().changed.emit()
	return true


## L'objet est-il équipé en ce moment ?
static func equipped(id: String) -> bool:
	var st := _settings()
	if st == null:
		return false
	var it := item(id)
	if it.has("custom"):
		const CustomS := preload("res://scripts/core/custom.gd")
		var cu: Array = it.custom
		return bool(CustomS.get_v(str(cu[0]), str(cu[1]), false))
	if it.has("sizes"):
		return _in_sizes(it, _sv(st, str(it.size_key)))
	for k in it.set:
		if str(st.get(k)) != str(it.set[k]):
			return false
	return true


## Mention de l'objet équipé, accordée : une planche, une voile ; un wishbone, un aileron.
static func equipped_text(id: String) -> String:
	return "ÉQUIPÉ" if str(item(id).get("cat", "")) in ["boom", "fin"] else "ÉQUIPÉE"


## Modèles de Settings (clé "board_model", "sail_model" ou "boom_model") qu'on possède, pour le menu Matériel.
static func owned_models(key: String) -> Array:
	var out: Array = []
	for it in ITEMS:
		if it.set.has(key) and owned(str(it.id)):
			out.append(str(it.set[key]))
	return out


## Modèle possédé pour un modèle donné ? (les modèles inconnus de la boutique restent permis)
static func model_owned(key: String, model: String) -> bool:
	var known := false
	for it in ITEMS:
		if it.set.has(key) and str(it.set[key]) == model:
			known = true
			if owned(str(it.id)):
				return true
	return not known


## Au lancement ou à l'ouverture du Matériel : si le modèle choisi n'est pas à nous, repasse sur un modèle possédé.
static func fix_selection() -> void:
	var st := _settings()
	if st == null:
		return
	for key in ["board_model", "sail_model", "boom_model"]:
		if key == "board_model" and str(st.get(key)) == "foil" and str(st.get("q").get("foil_keep", "")) != "":
			continue   # planche de windfoil prêtée le temps du mode
		if not model_owned(key, str(st.get(key))):
			var list := owned_models(key)
			if not list.is_empty():
				if key == "board_model":
					st.call("set_value", "board_l", 0.0)
				st.call("set_value", key, list[0])
	# tailles d'ailerons, d'ailes et de wing, planche de wingfoil : repasse sur une taille possédée
	for key in ["fin_cm", "foil_cm2", "wing_foil_cm2", "wing_m2", "wing_board_l"]:
		var cur := float(st.get(key))
		if not size_owned(key, cur):
			for it in ITEMS:
				if it.has("set") and (it.set as Dictionary).has(key) and owned(str(it.id)):
					st.call("set_value", key, it.set[key])
					break
	# casque et gilet non possédés : désactivés
	const CustomS := preload("res://scripts/core/custom.gd")
	for acc in ["helmet", "vest", "cap", "glasses"]:
		if bool(CustomS.get_v("rider", acc, false)) and not owned("acc_" + acc):
			CustomS.set_v("rider", acc, false)


## Taille possédée pour un réglage (fin_cm, foil_cm2, wing_m2, wing_board_l, wing_foil_cm2) ? Valeur 0 (AUTO) et tailles
## inconnues de la boutique : toujours permises.
static func size_owned(key: String, value: float) -> bool:
	if value <= 0.0:
		return true
	var known := false
	for it in ITEMS:
		if it.has("sizes") and str(it.size_key) == key and _in_sizes(it, value):
			known = true
			if owned(str(it.id)):
				return true
	return not known


static func _sv(st: Node, key: String) -> float:
	var v: Variant = st.get(key)
	return float(v) if v != null else 0.0


static func _in_sizes(it: Dictionary, v: float) -> bool:
	for x in it.sizes:
		if absf(float(x) - v) < 0.5:
			return true
	return false


static func pattern_unlocked(i: int) -> bool:
	return dev_unlock() or RiderLevel.get_level() >= int(PATTERN_LEVEL.get(i, 1))


static func color_unlocked(i: int) -> bool:
	return dev_unlock() or RiderLevel.get_level() >= int(COLOR_LEVEL.get(i, 1))


## Niveau demandé par une couleur "#rrggbb" / "rrggbb" de la palette (1 = libre ou hors palette).
static func hex_level(h: String) -> int:
	var t := h.trim_prefix("#").to_lower()
	if t.length() != 6 or not t.is_valid_hex_number():
		return 1
	var pal: Array = SailDesignS.PALETTE
	for i in pal.size():
		if str(pal[i][1]) == t:
			return int(COLOR_LEVEL.get(i, 1))
	return 1


## Niveau demandé par un design complet (couleurs, motif, détails) : le plus haut de ses éléments.
static func design_level(d: Dictionary) -> int:
	var lv := 1
	for k in d:
		var v: Variant = d[k]
		if str(k) == "pattern":
			lv = maxi(lv, int(PATTERN_LEVEL.get(int(v), 1)))
		elif SEG_LEVEL.has(str(k)):
			lv = maxi(lv, int((SEG_LEVEL[str(k)] as Dictionary).get(int(v), 1)))
		elif v is String:
			lv = maxi(lv, hex_level(str(v)))
	return lv


static func design_ok(d: Dictionary) -> bool:
	return dev_unlock() or RiderLevel.get_level() >= design_level(d)


## Bouton de style : si le design demande un niveau qu'on n'a pas, il est grisé avec "NIV. n".
static func lock_style_button(b: Button, d: Dictionary) -> void:
	if design_ok(d):
		return
	b.text = "%s  NIV. %d" % [b.text, design_level(d)]
	b.disabled = true


static func seg_unlocked(key: String, i: int) -> bool:
	return dev_unlock() or RiderLevel.get_level() >= int((SEG_LEVEL.get(key, {}) as Dictionary).get(i, 1))


## Couleur au hasard parmi celles qu'on a débloquées ("rrggbb").
static func random_hex(rng: RandomNumberGenerator) -> String:
	var pal: Array = SailDesignS.PALETTE
	var ok: Array = []
	for i in pal.size():
		if color_unlocked(i):
			ok.append(str(pal[i][1]))
	return str(ok[rng.randi_range(0, ok.size() - 1)])


## Remplace dans un design tout ce qui est verrouillé : couleurs par une couleur libre au hasard, motif et détails par 0.
static func sanitize(d: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var out := d.duplicate()
	for k in out:
		var v: Variant = out[k]
		if str(k) == "pattern":
			var p := int(v)
			if not pattern_unlocked(p):
				out[k] = 0
		elif SEG_LEVEL.has(str(k)):
			if not seg_unlocked(str(k), int(v)):
				out[k] = 0
		elif v is String and hex_level(str(v)) > (99 if dev_unlock() else RiderLevel.get_level()):
			out[k] = ("#" if str(v).begins_with("#") else "") + random_hex(rng)
	return out


## Nombre avec espaces fines : 12 500 -> "12 500".
static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += "\u202f"
		out += s[i]
	return ("-" if n < 0 else "") + out


## Ligne d'aide du menu Matériel.
static func hint_text() -> String:
	return "Plus de matériel dans la SURF SHOP (niveau %d)." % RiderLevel.get_level()
