extends Node
## Banc de la perte de FINS à la chute (sans carte ni menu, quelques secondes) :
##   godot --headless --path . res://tools/fall_fee_test.tscn
## Attention : remet le solde d'origine à la fin, à ne pas couper en route.

const Wallet := preload("res://scripts/core/wallet.gd")

class FakeTerrain:
	func height_fast(_x: float, _z: float) -> float:
		return -20.0
	func slope_at(_x: float, _z: float) -> float:
		return 0.0

class FakeProps:
	var dyn_obstacles := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return []

class FakeMode:
	var active := false

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var terrain = FakeTerrain.new()
	var props = FakeProps.new()
	var time_s := 20.0
	var split = FakeMode.new()
	var tuto = FakeMode.new()

var m: FakeMain
var w: Windsurfer
var _ko := 0
var _lost: Array[int] = []

func _ready() -> void:
	var b0 := Wallet.get_balance()
	var t0 := Wallet.total
	m = FakeMain.new()
	add_child(m)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.5)
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	w.fell_fins.connect(func(n: int) -> void: _lost.append(n))
	var fee := Windsurfer.FALL_FINS
	_case("windsurf", 1000, func() -> void: w._fall("catapult", "test"), 1000 - fee, [fee])
	_case("une seule fois par chute", 1000, func() -> void:
		w._fall("back", "test")
		w._fall("normal", "test"), 1000 - fee, [fee])
	_case("jamais sous zero", 20, func() -> void: w._fall("normal", "test"), 0, [20])
	_case("solde vide", 0, func() -> void: w._fall("normal", "test"), 0, [])
	_case("retour au large", 1000, func() -> void: w.recover(), 1000, [])
	m.tuto.active = true
	_case("tutoriel", 1000, func() -> void: w._fall("normal", "test"), 1000, [])
	m.tuto.active = false
	m.split.active = true
	_case("ecran partage", 1000, func() -> void: w._fall("normal", "test"), 1000, [])
	m.split.active = false
	_case("mort : pas de double perte", 10000, func() -> void: w._lethal(40.0, "test"), 6500, [])
	w._dead = false
	w.ai = preload("res://scripts/ai/ai_pilot.gd").new()
	_case("IA", 1000, func() -> void: w._fall("normal", "test"), 1000, [])
	w.ai = null
	w.set_wing(true)
	_case("wingfoil", 1000, func() -> void: w.wing_ctl.call("_crash", "back", "test"), 1000 - fee, [fee])
	Wallet.balance = b0
	Wallet.total = t0
	Wallet._save()
	print("RESULTAT ", "OK" if _ko == 0 else "%d echec(s)" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

func _case(label: String, start: int, act: Callable, want: int, want_lost: Array) -> void:
	w.respawn({"pos": Vector3.ZERO, "yaw": 0.0})
	w.state = Windsurfer.S.SAILING
	Wallet.balance = start
	_lost.clear()
	act.call()
	var ok := Wallet.balance == want and Array(_lost) == want_lost
	if not ok:
		_ko += 1
	print("%s %-28s solde %d -> %d (attendu %d) annonce %s" % ["OK  " if ok else "FAIL", label, start, Wallet.balance, want, _lost])
