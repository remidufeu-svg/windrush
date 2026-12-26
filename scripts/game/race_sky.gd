extends RefCounted
## Météo et heure d'une course ou d'un tournoi (remi 26 déc. : « des parties variées »). Tirées au lancement,
## puis gardées jusqu'au bout : toutes les manches, Recommencer compris. Ce que le joueur a choisi sur la page
## de la course (GameMenu.race_meteo, race_moment) n'est jamais tiré.
## Résultat : {"level": Weather.LEVELS, "ciel": comme Settings.ciel, "moment": SkyEnv.MOMENTS}.
## Pas de class_name : preload.

## Temps possibles : [niveau de vent, ciel (0 selon le vent, 1 beau, 2 moyen, 3 mauvais)].
const TEMPS := [[3, 1], [3, 2], [4, 1], [4, 2], [4, 3], [5, 1], [5, 2], [5, 3], [6, 1], [6, 0]]
## Heures possibles. Pas d'heure bleue : on ne verrait plus les bouées.
const HEURES := [0, 1, 2, 3, 4]
## Sous un ciel bouché, seulement les heures où le soleil est haut : sinon tout est noir.
const HEURES_CLAIRES := [0, 2, 3]

static var _last := {}   # dernier tirage : le suivant en est différent


## meteo et moment : choix du joueur, -1 = au hasard. p_seed >= 0 : même tirage sur tous les postes du réseau.
static func draw(meteo := -1, moment := -1, p_seed := -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if p_seed >= 0:
		rng.seed = p_seed
	else:
		rng.randomize()
	var temps := TEMPS.filter(func(t: Array) -> bool:
		return (meteo < 0 or t[0] == meteo) and (moment < 0 or moment in HEURES_CLAIRES or not _sombre(t)))
	if temps.is_empty():
		temps = [[meteo if meteo >= 0 else 4, 0]]   # vent hors de la liste, ou choix sombre voulu
	if p_seed < 0:
		temps = _autres(temps, func(t: Array) -> bool: return t == [_last.get("level"), _last.get("ciel")])
	var t: Array = temps[rng.randi() % temps.size()]
	var h := moment
	if h < 0:
		var heures: Array = HEURES_CLAIRES if _sombre(t) else HEURES
		if p_seed < 0:
			heures = _autres(heures, func(x: int) -> bool: return x == int(_last.get("moment", -1)))
		h = heures[rng.randi() % heures.size()]
	var out := {"level": int(t[0]), "ciel": int(t[1]), "moment": h}
	if p_seed < 0:
		_last = out.duplicate()
	return out


static func _sombre(t: Array) -> bool:
	return t[1] == 3 or (t[1] == 0 and t[0] >= 6)


## La liste sans le dernier tirage, sauf s'il ne reste que lui.
static func _autres(l: Array, dernier: Callable) -> Array:
	var r := l.filter(func(x) -> bool: return not dernier.call(x))
	return l if r.is_empty() else r


## « 24 nds  ·  beau temps  ·  coucher du soleil »
static func label(c: Dictionary) -> String:
	var ciel: String = ["", "beau temps", "temps moyen", "mauvais temps"][clampi(int(c.ciel), 0, 3)]
	if ciel == "":
		ciel = str(Weather.LEVELS[int(c.level)].name).to_lower()
	return "%d nds  ·  %s  ·  %s" % [roundi(float(Weather.LEVELS[int(c.level)].kts)), ciel, str(SkyEnv.MOMENTS[int(c.moment)].name).to_lower()]
