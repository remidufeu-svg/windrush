extends RefCounted
## Matériel adapté au mode (remi 26 déc.) : à l'entrée d'un mode, TON MATÉRIEL s'ouvre avec la planche, la voile,
## l'aileron ou le foil faits pour lui, pris dans ce que le joueur possède. Le choix reste libre, et ce qu'on change
## à la main dans un mode y est retrouvé la fois suivante (Settings.mode_gear).
## Une taille n'est corrigée que si elle ne va pas du tout avec le vent, et jamais dans le vent où on l'a choisie : le réglage exact reste le conseil payant.
## Pas de class_name : const ModeGear := preload("res://scripts/core/mode_gear.gd").

const ShopData := preload("res://scripts/core/shop.gd")
const SailSizes := preload("res://scripts/core/sail_sizes.gd")

const KEYS := ["board_model", "board_l", "sail_model", "sail_m2", "fin_cm", "foil_cm2"]
## Matériel de chaque mode, du meilleur au dépannage : le premier modèle possédé est monté.
## La freeride (planche et voile) est offerte au départ : il y a toujours une réponse.
const MODES := {
	"race": {"board": ["bernard", "slalom", "rocket"], "sail": ["race", "rafale", "slalom"]},
	"speed": {"board": ["bernard", "slalom", "rocket"], "sail": ["race", "rafale", "slalom"]},
	"storm_race": {"board": ["bernard", "slalom", "rocket"], "sail": ["wave", "slalom"]},   # 5,0 m² imposés
	"wave": {"board": ["wave", "rocket"], "sail": ["wave", "slalom"]},
	"freestyle": {"board": ["wave", "rocket"], "sail": ["wave", "slalom"]},
	"free": {"board": ["rocket"], "sail": ["slalom"]},
	"windfoil": {"board": ["foil"], "sail": ["foil", "race", "rafale", "slalom"]},
}
## Modèles d'une même famille : équiper l'un d'eux (boutique, CUSTOM) le fait préférer dans les modes de cette famille.
const FAMILIES := [["board_model", ["bernard", "slalom"]], ["sail_model", ["race", "rafale"]]]
const FREESTYLE_WAVE_KTS := 22.0   # en dessous, une voile de vague (5,8 m² au plus) ne plane pas
const FREE_WAVE_M2 := 4.7          # surface idéale sous laquelle la plus petite freeride (5,3 m²) est bien trop grande
const SAME_KTS := 4.0              # écart de vent sous lequel les tailles choisies à la main sont reprises telles quelles
const SIZE_LO := 0.85              # taille gardée entre ces deux parts de la surface idéale
const SIZE_LO_RACE := 0.95         # une planche de slalom demande plus de toile pour planer
const SIZE_HI := 1.15

static var _mode := ""             # mode dont le matériel est monté, "" = aucun
static var _kts := 0.0
static var _proposed := {}         # ce que apply() a monté, pour reconnaître les choix faits à la main


## Mode d'un lancement (signal du menu), "" pour le wingfoil dont le matériel se règle déjà seul selon le vent.
static func mode_of(sig: String, sport: String, race_format: String) -> String:
	if sport == "wingfoil":
		return ""
	if sport == "windfoil":
		return "windfoil"
	match sig:
		"start_race":
			return {"foil": "windfoil", "storm": "storm_race"}.get(race_format, "race")
		"disc:speed":
			return "speed"
		"disc:freestyle":
			return "freestyle"
		"disc:wave", "disc:tidebull", "start_storm":
			return "wave"
	return "free"


## Monte dans Settings le matériel du mode pour ce vent. sail_lock : surface imposée par le mode, 0 = libre.
## Au joueur ensuite de relire son matériel (player.apply_gear).
static func apply(mode: String, kts: float, sail_lock: float) -> void:
	_mode = mode
	_kts = kts
	_proposed = {}
	if mode == "":
		return
	var mem: Dictionary = Settings.mode_gear.get(mode, {})
	var same := mem.has("kts") and absf(float(mem.kts) - kts) < SAME_KTS
	var ideal := AiGear.ideal_m2(Settings.rider_kg, kts)
	var lo := ideal * (SIZE_LO_RACE if mode in ["race", "speed"] else SIZE_LO)
	Settings.set_block_signals(true)   # une seule relecture du matériel, à la fin
	# planche (en windfoil elle est imposée et prêtée : seulement son volume)
	var board: String = Settings.board_model
	if mode != "windfoil":
		board = _model("board_model", MODES[mode].board, mem)
	var vol := Gear.snap_volume(board, float(mem.get("board_l", Settings.board_l)))
	if not mem.has("board_l") and (board != Settings.board_model or board == "wave"):
		vol = _volume(board, kts)
	_put("board_model", board)
	_put("board_l", vol)
	# voile
	var sails: Array = MODES[mode].sail
	if (mode == "freestyle" and kts < FREESTYLE_WAVE_KTS) or (mode == "free" and ideal < FREE_WAVE_M2):
		sails = ["slalom"] if mode == "freestyle" else ["wave", "slalom"]
	# voile choisie un jour de brise et bien trop petite aujourd'hui : celle du mode reprend la main
	var small := not same and sail_lock <= 0.0 and mem.has("sail_model") and SailSizes.clamp_to(str(mem.sail_model), 99.0) < lo - 0.05
	_put("sail_model", _model("sail_model", sails, {} if small else mem))
	var m2 := float(mem.get("sail_m2", Settings.sail_m2))
	if not (same and mem.has("sail_m2")):
		m2 = clampf(m2, lo, ideal * SIZE_HI)
	_put("sail_m2", SailSizes.nearest(Settings.sail_model, m2, AiGear.SIZES.filter(func(x: float) -> bool: return x < 8.5)))
	# aileron ou aile de foil : une taille d'écart avec l'idéal est permise, pas deux
	if mode == "windfoil":
		_put("foil_cm2", _size("foil_cm2", mem, same, foil_for(kts), Gear.FOIL_SIZES))
	else:
		_put("fin_cm", _size("fin_cm", mem, same, fin_for(sail_lock if sail_lock > 0.0 else Settings.sail_m2), AiGear.FINS))
	Settings.set_block_signals(false)
	for k in KEYS:
		_proposed[k] = Settings.get(k)


## En quittant TON MATÉRIEL : retient pour ce mode ce que le joueur a changé.
static func remember() -> void:
	if _mode == "" or _proposed.is_empty():
		return
	var mem: Dictionary = Settings.mode_gear.get(_mode, {}).duplicate()
	for k in KEYS:
		if _mode == "windfoil" and k == "board_model":
			continue   # planche imposée
		if Settings.get(k) != _proposed[k]:
			mem[k] = Settings.get(k)
			_proposed[k] = Settings.get(k)
			if k == "board_model":
				mem["board_l"] = Settings.board_l   # le volume va avec la planche
			elif k != "board_l":
				mem["kts"] = _kts
	if mem != Settings.mode_gear.get(_mode, {}):
		Settings.mode_gear[_mode] = mem
		Settings.save_cfg()


## Fin du mode : le matériel changé ensuite (CUSTOM, tutoriel, réseau) ne le concerne plus.
static func leave() -> void:
	_mode = ""


## Modèle équipé depuis la boutique ou CUSTOM : préféré à ceux de sa famille dans les modes qui s'en servent.
static func prefer(key: String, model: String) -> void:
	for f in FAMILIES:
		if f[0] != key or not (f[1] as Array).has(model):
			continue
		for mode in MODES:
			if (MODES[mode]["board" if key == "board_model" else "sail"] as Array)[0] == f[1][0]:
				var mem: Dictionary = Settings.mode_gear.get(mode, {}).duplicate()
				mem[key] = model
				Settings.mode_gear[mode] = mem
		Settings.save_cfg()


## Aileron qui va avec la surface de voile (cm).
static func fin_for(m2: float) -> float:
	return 36.0 if m2 <= 5.0 else (40.0 if m2 <= 6.3 else (44.0 if m2 <= 7.8 else 48.0))


## Aile avant du foil selon le vent (cm²) : grande pour décoller, petite pour rester contrôlable.
static func foil_for(kts: float) -> float:
	return 1250.0 if kts > 25.0 else (1450.0 if kts > 19.0 else (1750.0 if kts > 14.0 else 2000.0))


static func _put(key: String, v: Variant) -> void:
	if Settings.get(key) != v:
		Settings.set_value(key, v)


## Choix retenu pour ce mode s'il est encore possédé, sinon le premier modèle possédé de la liste.
static func _model(key: String, wanted: Array, mem: Dictionary) -> String:
	if mem.has(key) and ShopData.model_owned(key, str(mem[key])):
		return str(mem[key])
	for m in wanted:
		if ShopData.model_owned(key, m):
			return m
	return str(wanted.back())


## Volume pour ce vent : l'habituel, un cran de plus dans le petit temps, un de moins dans la brise. Une planche de
## vague ne plane pas dans 19 nœuds sous 100 L.
static func _volume(board: String, kts: float) -> float:
	if board == "wave":
		return 100.0 if kts < 22.0 else (90.0 if kts < 28.0 else 80.0)
	var vols: Array = Gear.BOARD_VOLUMES[board]
	var i := vols.find(Gear.default_volume(board)) + (1 if kts < 16.0 else (-1 if kts > 26.0 else 0))
	return float(vols[clampi(i, 0, vols.size() - 1)])


## Taille retenue ou actuelle si elle est à une taille au plus de l'idéale, sinon la plus proche qu'on possède.
static func _size(key: String, mem: Dictionary, same: bool, ideal: float, sizes: Array) -> float:
	var own := sizes.filter(func(x: float) -> bool: return ShopData.size_owned(key, x))
	var near := func(a: float, b: float) -> bool: return absf(a - ideal) < absf(b - ideal)
	own.sort_custom(near)
	var cur := float(mem.get(key, Settings.get(key)))
	if own.has(cur) and ((same and mem.has(key)) or absi(sizes.find(cur) - sizes.find(ideal)) <= 1):
		return cur
	return own[0]
