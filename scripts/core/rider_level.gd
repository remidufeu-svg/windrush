extends RefCounted
## Niveau du rider (XP) : il décide ce qu'on a le droit d'acheter (scripts/core/shop.gd).
## L'XP ne se dépense pas et ne baisse jamais. 30 niveaux.
## Sauvegarde : user://rider.cfg. Pas de class_name : const RiderLevel = preload("res://scripts/core/rider_level.gd").
##
## Courbe : passer du niveau n au suivant coûte 200 + 80 x n XP (niveau 30 = 40 600 XP en tout,
## environ 30 sessions de jeu). Chaque niveau donne des FINS (REWARD_BASE + REWARD_STEP x niveau).
##
## Barème (appelé par progress.gd) :
##   course terminée 100 (+150 podium, +250 victoire), figure 15 à 60, défi du jour 150 (+300 si les trois),
##   record battu 200, première fois (discipline, map) 300, distance : 10 par km, planing : 5 par minute.

const Wallet := preload("res://scripts/core/wallet.gd")

const SAVE_PATH := "user://rider.cfg"
const MAX_LEVEL := 30
const REWARD_BASE := 100
const REWARD_STEP := 50

static var xp := 0                 # XP total gagné
static var _rewarded := 1          # plus haut niveau dont les FINS ont déjà été versés
static var _loaded := false
static var _bus: Bus = null


class Bus extends RefCounted:
	signal xp_gained(amount: int, why: String)
	signal leveled(level: int, fins: int)


static func bus() -> Bus:
	if _bus == null:
		_bus = Bus.new()
	return _bus


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		xp = maxi(0, int(cf.get_value("rider", "xp", 0)))
		_rewarded = maxi(1, int(cf.get_value("rider", "rewarded", level())))
	else:
		# première fois : ce que le joueur a déjà gagné en FINS compte (un tiers), sans FINS de rattrapage
		Wallet.get_balance()   # charge la sauvegarde des FINS
		xp = mini(Wallet.total / 3, total_for(12))
		_rewarded = level()
		_save()


## XP à gagner pour passer du niveau n au suivant.
static func cost(n: int) -> int:
	return 200 + 80 * n


## XP total nécessaire pour atteindre le niveau n (niveau 1 = 0).
static func total_for(n: int) -> int:
	var t := 0
	for k in range(1, clampi(n, 1, MAX_LEVEL)):
		t += cost(k)
	return t


static func level() -> int:
	var lv := 1
	while lv < MAX_LEVEL and xp >= total_for(lv + 1):
		lv += 1
	return lv


static func get_level() -> int:
	_ensure()
	return level()


## {level, into (XP dans le niveau), need (XP du niveau), frac (0..1), max}
static func progress() -> Dictionary:
	_ensure()
	var lv := level()
	if lv >= MAX_LEVEL:
		return {"level": lv, "into": 0, "need": 0, "frac": 1.0, "max": true}
	var into := xp - total_for(lv)
	var need := cost(lv)
	return {"level": lv, "into": into, "need": need, "frac": clampf(float(into) / float(need), 0.0, 1.0), "max": false}


static func level_fins(lv: int) -> int:
	return REWARD_BASE + REWARD_STEP * lv


## Ajoute de l'XP. Renvoie les niveaux gagnés (liste vide si aucun). Les FINS de niveau sont versés ici.
static func add(amount: int, why: String = "") -> Array[int]:
	_ensure()
	var gained: Array[int] = []
	if amount <= 0:
		return gained
	var before := level()
	xp += amount
	bus().xp_gained.emit(amount, why)
	var after := level()
	for lv in range(before + 1, after + 1):
		gained.append(lv)
		if lv > _rewarded:
			_rewarded = lv
			var f := level_fins(lv)
			Wallet.add(f)
			bus().leveled.emit(lv, f)
	_save()
	return gained


static func _save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("rider", "xp", xp)
	cf.set_value("rider", "rewarded", _rewarded)
	cf.save(SAVE_PATH)
