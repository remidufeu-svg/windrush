extends Node
## Succès et badges (remi 18 déc.). 38 succès en trois paliers (bronze, argent, or), lus sur les
## statistiques et records de progress.gd (aucune modification des modes) + niveau, FINS gagnés, matériel.
## Un succès débloqué verse des FINS et de l'XP et passe par l'annonce de level_up_fx.gd.
## Sauvegarde : user://achievements.cfg (section done : id = date). Premier lancement : les succès déjà
## remplis par les statistiques existantes sont marqués SANS récompense ni annonce (pas d'avalanche).
## Créé par main._build (add_child, main, levelfx). Les fonctions statiques servent aussi à la page SUCCÈS.
## Sans class_name : const Achievements := preload("res://scripts/game/achievements.gd").

const Wallet := preload("res://scripts/core/wallet.gd")
const RiderLevel := preload("res://scripts/core/rider_level.gd")
const Shop := preload("res://scripts/core/shop.gd")
const Progress := preload("res://scripts/game/progress.gd")

const SAVE_PATH := "user://achievements.cfg"
const CHECK_EVERY := 1.0

## [id, nom, description, palier 0-2, source, clé, objectif, FINS, groupe]
## source : "stat" (cumul), "rec" (record), "level", "fins", "owned".
const DEFS := [
	["first_jump", "Décollage", "Faire un premier saut", 0, "stat", "jumps", 1, 100, "Premiers pas"],
	["first_jibe", "Premier empannage", "Réussir un jibe", 0, "stat", "jibes", 1, 100, "Premiers pas"],
	["first_flip", "Tête en bas", "Réussir un premier flip", 0, "stat", "flips", 1, 200, "Premiers pas"],
	["first_helico", "Toupie", "Réussir un premier hélico", 0, "stat", "helicos", 1, 200, "Premiers pas"],
	["first_race", "Sur la ligne", "Terminer une première course", 0, "stat", "races", 1, 150, "Premiers pas"],
	["dist_1", "Petit cabotage", "Parcourir 10 km", 0, "stat", "dist_m", 10000, 150, "Navigation"],
	["dist_2", "Long cours", "Parcourir 100 km", 1, "stat", "dist_m", 100000, 500, "Navigation"],
	["dist_3", "Tour du monde", "Parcourir 500 km", 2, "stat", "dist_m", 500000, 1500, "Navigation"],
	["plane_1", "Au planing", "Planer pendant 1 heure en tout", 0, "stat", "plane_s", 3600, 200, "Navigation"],
	["plane_2", "Accro à la glisse", "Planer pendant 10 heures en tout", 1, "stat", "plane_s", 36000, 700, "Navigation"],
	["speed_1", "Vingt-cinq nœuds", "Atteindre 25 nœuds", 0, "rec", "top_kts", 25, 150, "Vitesse"],
	["speed_2", "Bolide", "Atteindre 32 nœuds", 1, "rec", "top_kts", 32, 500, "Vitesse"],
	["speed_3", "Mur du son", "Atteindre 40 nœuds", 2, "rec", "top_kts", 40, 1500, "Vitesse"],
	["srun_1", "Chrono", "Faire 5 runs de vitesse", 0, "stat", "speed_runs", 5, 200, "Vitesse"],
	["jump_1", "Bien haut", "Sauter à 3 m de haut", 0, "rec", "jump_m", 3, 150, "Sauts"],
	["jump_2", "Altitude", "Sauter à 5 m de haut", 1, "rec", "jump_m", 5, 500, "Sauts"],
	["jump_3", "Fusée", "Sauter à 8 m de haut", 2, "rec", "jump_m", 8, 1500, "Sauts"],
	["air_1", "Suspendu", "Voler 2 s en un saut", 0, "rec", "air_s", 2, 150, "Sauts"],
	["air_2", "Planeur", "Voler 3,5 s en un saut", 1, "rec", "air_s", 3.5, 500, "Sauts"],
	["air_3", "Oiseau", "Voler 5 s en un saut", 2, "rec", "air_s", 5, 1500, "Sauts"],
	["jumps_1", "Sauteur", "Faire 50 sauts", 0, "stat", "jumps", 50, 200, "Sauts"],
	["jumps_2", "Kangourou", "Faire 500 sauts", 1, "stat", "jumps", 500, 800, "Sauts"],
	["trick_1", "Stylé", "Réussir 25 figures", 0, "stat", "tricks", 25, 200, "Figures"],
	["trick_2", "Showman", "Réussir 250 figures", 1, "stat", "tricks", 250, 700, "Figures"],
	["trick_3", "Artiste", "Réussir 1 000 figures", 2, "stat", "tricks", 1000, 2000, "Figures"],
	["flip_1", "Acrobate", "Réussir 10 flips", 0, "stat", "flips", 10, 300, "Figures"],
	["flip_2", "Machine à laver", "Réussir 100 flips", 1, "stat", "flips", 100, 1000, "Figures"],
	["heli_1", "Hélicoptère", "Réussir 10 hélicos", 0, "stat", "helicos", 10, 300, "Figures"],
	["combo_1", "Enchaîneur", "Faire un combo x3", 0, "rec", "combo", 3, 250, "Figures"],
	["combo_2", "Rafale de figures", "Faire un combo x5", 1, "rec", "combo", 5, 900, "Figures"],
	["jibe_1", "Empanneur", "Réussir 50 jibes", 0, "stat", "jibes", 50, 200, "Manoeuvres"],
	["jibe_2", "Maître du jibe", "Réussir 500 jibes", 1, "stat", "jibes", 500, 800, "Manoeuvres"],
	["fall_1", "Habitué de l'eau", "Tomber 50 fois (ça fait partie du jeu)", 0, "stat", "falls", 50, 100, "Manoeuvres"],
	["race_1", "Régatier", "Terminer 10 courses", 0, "stat", "races", 10, 300, "Courses"],
	["win_1", "Vainqueur", "Gagner une course", 1, "stat", "wins", 1, 500, "Courses"],
	["win_2", "Champion", "Gagner 10 courses", 2, "stat", "wins", 10, 2000, "Courses"],
	["pod_1", "Sur le podium", "Finir 5 courses sur le podium", 1, "stat", "podiums", 5, 600, "Courses"],
	["storm_1", "Survivant", "Finir le Storm Challenge", 1, "stat", "storms", 1, 600, "Courses"],
	["daily_1", "Assidu", "Réussir 5 défis du jour", 0, "stat", "daily_done", 5, 200, "Défis"],
	["daily_2", "Chasseur de défis", "Réussir 30 défis du jour", 1, "stat", "daily_done", 30, 800, "Défis"],
	["daily_3", "Inarrêtable", "Réussir 100 défis du jour", 2, "stat", "daily_done", 100, 2000, "Défis"],
	["lvl_1", "Rider confirmé", "Atteindre le niveau 10", 0, "level", "", 10, 300, "Progression"],
	["lvl_2", "Rider d'élite", "Atteindre le niveau 20", 1, "level", "", 20, 1000, "Progression"],
	["lvl_3", "Légende WINDCHASERS", "Atteindre le niveau 30", 2, "level", "", 30, 3000, "Progression"],
	["fins_1", "Économe", "Gagner 5 000 FINS en tout", 0, "fins", "", 5000, 200, "Progression"],
	["fins_2", "Pactole", "Gagner 50 000 FINS en tout", 1, "fins", "", 50000, 1000, "Progression"],
	["gear_1", "Collectionneur", "Posséder 4 objets de la boutique", 0, "owned", "", 4, 300, "Progression"],
	["gear_2", "Le quiver complet", "Posséder tout le catalogue", 2, "owned", "", 99, 2000, "Progression"],
]

static var _cf: ConfigFile = null

var main: Node = null
var levelfx: Node = null
var _t := 0.0


static func _file() -> ConfigFile:
	if _cf == null:
		_cf = ConfigFile.new()
		_cf.load(SAVE_PATH)
	return _cf


static func _save() -> void:
	_file().save(SAVE_PATH)


static func defs() -> Array:
	return DEFS


static func is_done(id: String) -> bool:
	return _file().has_section_key("done", id)


static func count_done() -> int:
	var n := 0
	for d in DEFS:
		if is_done(str(d[0])):
			n += 1
	return n


static func goal_of(d: Array) -> float:
	if str(d[4]) == "owned" and float(d[6]) >= 99.0:
		return float(Shop.ITEMS.size())
	return float(d[6])


## Valeur actuelle de la source du succès.
static func value_of(d: Array) -> float:
	match str(d[4]):
		"stat":
			return Progress.stat(str(d[5]))
		"rec":
			return Progress.record(str(d[5]))
		"level":
			return float(RiderLevel.get_level())
		"fins":
			Wallet.get_balance()
			return float(Wallet.total)
		"owned":
			var n := 0
			for it in Shop.ITEMS:
				if Shop.owned(str(it.id)):
					n += 1
			return float(n)
	return 0.0


## Avancement 0..1 (1 si débloqué).
static func ratio(d: Array) -> float:
	if is_done(str(d[0])):
		return 1.0
	return clampf(value_of(d) / maxf(goal_of(d), 0.0001), 0.0, 1.0)


## Texte de progression (page SUCCÈS).
static func progress_text(d: Array) -> String:
	var g := goal_of(d)
	var v := minf(value_of(d), g)
	match str(d[5]):
		"dist_m":
			return "%s / %s km" % [_n(v / 1000.0), _n(g / 1000.0)]
		"plane_s":
			return "%s / %s h" % [_n(v / 3600.0), _n(g / 3600.0)]
		"top_kts":
			return "%s / %s nds" % [_n(v), _n(g)]
		"jump_m":
			return "%s / %s m" % [_n(v), _n(g)]
		"air_s":
			return "%s / %s s" % [_n(v), _n(g)]
	return "%s / %s" % [_n(v), _n(g)]


static func _n(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return str(int(roundf(v)))
	return ("%.1f" % v).replace(".", ",")


# --- Suivi en jeu -------------------------------------------------------------------------

func setup(p_main: Node, p_fx: Node) -> void:
	main = p_main
	levelfx = p_fx
	if not _file().has_section_key("meta", "seeded"):
		# première fois : ce que les statistiques remplissent déjà est acquis, sans avalanche
		for d in DEFS:
			if value_of(d) >= goal_of(d):
				_file().set_value("done", str(d[0]), "retro")
		_file().set_value("meta", "seeded", true)
		_save()


func _process(delta: float) -> void:
	if main == null or not main.built or main.mode == "menu":
		return
	_t += delta
	if _t < CHECK_EVERY:
		return
	_t = 0.0
	check()


## Débloque ce qui est atteint. Renvoie le nombre de succès débloqués.
func check() -> int:
	var n := 0
	for d in DEFS:
		var id := str(d[0])
		if is_done(id):
			continue
		if value_of(d) >= goal_of(d):
			_unlock(d)
			n += 1
	if n > 0:
		_save()
	return n


func _unlock(d: Array) -> void:
	_file().set_value("done", str(d[0]), Time.get_date_string_from_system())
	var fins := int(d[7])
	Wallet.add(fins)
	RiderLevel.add(maxi(int(fins * 0.25), 25), "succès")
	if main != null and main.hud != null and main.hud.has_method("add_fins_gain"):
		main.hud.add_fins_gain(fins)
	if levelfx != null:
		# picto de l'annonce : celui du groupe, sauf les chutes (rangées dans Manoeuvres)
		var group := "Chutes" if str(d[5]) == "falls" else str(d[8])
		levelfx.badge({"name": str(d[1]), "desc": str(d[2]), "tier": int(d[3]), "fins": fins, "group": group})
