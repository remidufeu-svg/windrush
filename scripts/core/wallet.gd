extends RefCounted
## FINS : monnaie du jeu, gagnée sur les sauts et les figures du joueur (jamais les IA).
## Solde gardé dans user://wallet.cfg. Servira plus tard aux cosmétiques (pas de boutique pour l'instant).
##
## Barème (Wallet.for_trick) :
##   figure stylée, surf de vague, jibe couché, figure au sol ....... 150
##   hélico 200, double hélico 450
##   backflip / frontflip 300, double 750, triple 1 200
##   plusieurs figures de style dans le même saut : 150 par figure
##   passage en saut entre les pales d'une éolienne : 400, pale frôlée (< 1,5 m) : 600
##   combo (figures enchaînées) : +50 % par cran, jusqu'à x3
##   chute ordinaire : -50 (Windsurfer.FALL_FINS)
##   réglage conseillé de TON MATÉRIEL : -500 (gear_page.gd ADVICE_FINS)

const SAVE_PATH := "user://wallet.cfg"
const BASE := 150
const COMBO_STEP := 0.5
const COMBO_MAX := 3.0

static var balance := 0        # solde actuel
static var total := 0          # tout ce qui a été gagné depuis le début
static var _loaded := false
## Vrai pendant le tutoriel du tout premier lancement : aucun gain ni perte de FINS.
static var suspended := false

## Remet le solde et le total à 0 (fin du tutoriel du premier lancement uniquement).
static func reset() -> void:
	_loaded = true
	balance = 0
	total = 0
	_save()

static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		balance = maxi(0, int(cf.get_value("fins", "balance", 0)))
		total = maxi(balance, int(cf.get_value("fins", "total", balance)))

static func get_balance() -> int:
	_ensure()
	return balance

## Multiplicateur de combo (combo du planchiste : 1 = pas de combo).
static func combo_mult(combo: int) -> float:
	return minf(1.0 + COMBO_STEP * float(maxi(combo, 1) - 1), COMBO_MAX)

## Gain d'une figure : base (voir le barème) x combo, arrondi à la dizaine.
static func for_trick(base: int, combo: int) -> int:
	return maxi(10, roundi(float(base) * combo_mult(combo) / 10.0) * 10)

## Fins d'un flip complet selon le nombre de tours (1 = 300, 2 = 750, 3 = 1 200).
static func flip_fins(turns: int) -> int:
	return 300 + 450 * maxi(turns - 1, 0)

## Fins d'un hélico (1 tour = 200, 2 = 450, 3 = 700).
static func spin_fins(spins: int) -> int:
	return 200 + 250 * maxi(spins - 1, 0)

## Fins d'un saut entre les pales d'une éolienne offshore (close : une pale est passée à < 1,5 m).
static func blade_fins(close: bool) -> int:
	return 600 if close else 400

static func add(n: int) -> void:
	if n <= 0 or suspended:
		return
	_ensure()
	balance += n
	total += n
	_save()

## Perte (chute, ou mort sur impact violent) : jamais en dessous de 0. Renvoie ce qui a vraiment été retiré.
static func lose(n: int) -> int:
	if suspended:
		return 0
	_ensure()
	var k := clampi(n, 0, balance)
	if k > 0:
		balance -= k
		_save()
	return k

## Pour les futurs cosmétiques : renvoie false si le solde ne suffit pas.
static func spend(n: int) -> bool:
	_ensure()
	if n < 0 or n > balance:
		return false
	balance -= n
	_save()
	return true

static func _save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("fins", "balance", balance)
	cf.set_value("fins", "total", total)
	cf.save(SAVE_PATH)
