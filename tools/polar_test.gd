extends Node
## Polaire réelle (physique complète) d'un planchiste piloté par AiPilot, comparée à la polaire
## cinématique des IA (AiCrowd._polar). Banc headless :
##   godot --headless --fixed-fps 30 --path . res://tools/polar_test.tscn -- [meteo=4] [skill=0.7]
## Pour chaque allure : vitesse moyenne stabilisée (nds) en physique et en cinématique.

const TWAS := [48.0, 55.0, 62.0, 75.0, 90.0, 110.0, 130.0, 145.0, 160.0]
const HOLD := 30.0
const MEASURE := 18.0
var main: Node
var _t := 0.0
var _meteo := 4
var _skill := 0.7
var _pp: AiPilot
var _k := -1
var _kt := 0.0
var _acc := 0.0
var _n := 0
var _side := 1.0
var _rows: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("meteo="): _meteo = int(a.substr(6))
		elif a.begins_with("skill="): _skill = float(a.substr(6))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	var dt := minf(delta, 0.05)
	if _k == -1:
		if _t < 0.5:
			return
		main.menu.hide_all()
		Settings.q["ai_race"] = 0
		Settings.meteo = _meteo
		main.weather.set_level(_meteo)
		main.start_race()
		_pp = AiPilot.new()
		_pp.setup(main.player, main, 11)
		_pp.style = "race"
		_pp.skill = _skill
		_pp.configure()
		_pp.twa_up = deg_to_rad(44.0)
		main.player.ai = _pp
		_k = 0
		_kt = 0.0
		print("--- météo %d  vent %.1f nds  skill %.2f" % [_meteo, Settings.wind_kts, _skill])
		return
	if _k >= TWAS.size():
		return
	var pl: Windsurfer = main.player
	var plp := Vector2(pl.pos.x, pl.pos.z)
	_pp.lazy = 0.0
	_pp.set_goal(plp + _pp._dir_of_twa(_side * deg_to_rad(TWAS[_k])) * 400.0)
	_pp.update(dt)
	_kt += dt
	if _kt > HOLD - MEASURE and pl.state == Windsurfer.S.SAILING:
		_acc += pl.vh.length()
		_n += 1
	if _kt >= HOLD:
		var v := _acc / maxf(_n, 1) * 1.944
		var kin: float = main.crowd._polar(deg_to_rad(TWAS[_k]), _pp) * 1.944
		_rows.append([TWAS[_k], v, kin])
		print("  TWA %3.0f  physique %5.1f nds  cinématique %5.1f nds  ratio %.2f  (twa réel %.0f, %d%% du temps en nav)" % [TWAS[_k], v, kin, kin / maxf(v, 0.1), rad_to_deg(absf(pl.twa)), int(100.0 * _n * dt / MEASURE)])
		_k += 1
		_kt = 0.0
		_acc = 0.0
		_n = 0
		_side = -_side
		if _k >= TWAS.size():
			get_tree().quit()
