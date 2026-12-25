extends Node
## Banc wing / windfoil (sans carte ni menu, headless, quelques secondes) :
##   godot --headless --path . res://tools/wing_compare.tscn -- [vent=20]
## Joue les mêmes touches sur les deux matériels et compare : décollage, vitesse, hauteur de vol,
## Espace, jibe, virement, voile à contre, surcharge.

class FakeTerrain:
	func height_fast(_x: float, _z: float) -> float:
		return -20.0
	func slope_at(_x: float, _z: float) -> float:
		return 0.0

class FakeProps:
	var dyn_obstacles := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return []

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var terrain := FakeTerrain.new()
	var props := FakeProps.new()
	var time_s := 20.0

class FakeIn:
	var s := {}
	var tap := {}
	var pad := -1
	func strength(a: String) -> float:
		return float(s.get(a, 0.0))
	func held(a: String) -> bool:
		return float(s.get(a, 0.0)) > 0.5
	func tapped(a: String) -> bool:
		var r: bool = tap.get(a, false)
		tap[a] = false
		return r

const DT := 1.0 / 60.0
var m: FakeMain
var w: Windsurfer
var fi := FakeIn.new()
var _ko := 0
var _msgs: Array[String] = []

func _ready() -> void:
	m = FakeMain.new()
	add_child(m)
	Settings.sail_m2 = 7.8
	Settings.board_model = "foil"
	Settings.foil_cm2 = 1750.0
	Settings.wing_m2 = 0.0
	var winds := [14.0, 20.0, 28.0]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vent="):
			winds = [float(a.substr(5))]
	for kts in winds:
		for wing in [false, true]:
			_scene(kts, wing)
	print("RESULTAT ", "OK" if _ko == 0 else "%d échecs" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

func _new(kts: float, wing: bool) -> void:
	if w != null:
		w.free()
	seed(7)
	Settings.wind_kts = kts
	Settings.sail_m2 = 7.8 if kts < 24.0 else 5.8
	m.time_s = 20.0
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.5)
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	w.inp = fi
	if wing:
		w.set_wing(true)
	w.notify.connect(func(t: String, _k: String) -> void: _msgs.append(t))

func _yaw(twa_deg: float) -> float:
	var wd: Vector2 = m.wind.at(w.pos.x, w.pos.z)
	return atan2(-wd.x, -wd.y) + PI + deg_to_rad(twa_deg)

func _reset(twa_deg: float) -> void:
	fi.s.clear()
	fi.tap.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(twa_deg)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = signf(twa_deg)
	w.rider.set_fall("", 0.0)
	_msgs.clear()

func _frame() -> void:
	# physique seule : les visuels ne changent rien aux mesures et coûtent cher sans carte graphique
	m.time_s += DT
	if w.wing_ctl != null:
		w.wing_ctl.call("_step", DT)
	else:
		w._step(DT)
	w._fly_update(DT)

## Tient le cap et une écoute raisonnable, comme un joueur.
func _hold(twa_deg: float, sheet := 0.75) -> void:
	var e := wrapf(deg_to_rad(twa_deg) - w.twa, -PI, PI)
	fi.s["gauche"] = clampf(e * 2.0, 0.0, 1.0)
	fi.s["droite"] = clampf(-e * 2.0, 0.0, 1.0)
	fi.s["border"] = 1.0 if w.sheet < sheet - 0.03 else 0.0
	fi.s["deborder"] = 1.0 if w.sheet > sheet + 0.03 else 0.0

func _fly_up(twa_deg: float, secs := 25.0) -> float:
	_reset(twa_deg)
	var t := 0.0
	var up := -1.0
	while t < secs:
		t += DT
		_hold(twa_deg)
		if w.foil_fly < 0.5 and t > 3.0 and fmod(t, 0.6) < DT:
			fi.tap["pomper"] = true
		_frame()
		if up < 0.0 and w.foil_fly > 0.5:
			up = t
		if w.state != Windsurfer.S.SAILING:
			return -2.0
	return up

func _check(label: String, ok: bool, txt: String) -> void:
	print("   %s %-16s %s" % ["OK " if ok else "KO ", label, txt])
	if not ok:
		_ko += 1

func _hgt() -> float:
	return w.pos.y - w.water_h

func _scene(kts: float, wing: bool) -> void:
	_new(kts, wing)
	print("%s  %.0f nds  %.1f m²  foil %.0f cm²  décolle à %.1f nds" % ["WING    " if wing else "WINDFOIL", kts, w.area, w.foil_s * 10000.0, w._foil_v_to() * Windsurfer.MS_TO_KTS])
	var up := _fly_up(100.0)
	var v0 := w.vf * Windsurfer.MS_TO_KTS
	# hauteur sur 10 s, puis Espace tenu
	var lo := 9.0
	var hi := -9.0
	var sum := 0.0
	var air_n := 0
	for i in 600:
		_hold(100.0)
		_frame()
		lo = minf(lo, _hgt())
		hi = maxf(hi, _hgt())
		sum += _hgt() / 600.0
		air_n += int(w.foil_fly > 0.5)
	_check("vol", up > 0.0 and w.state == Windsurfer.S.SAILING, "en %.1f s, %.1f nds, hauteur %.2f m (%.2f à %.2f), en vol %d %% du temps, force %.2f" % [up, v0, sum, lo, hi, air_n / 6, w.force_ratio])
	var s2 := 0.0
	for i in 480:
		_hold(100.0)
		fi.s["saut"] = 1.0
		_frame()
		if i >= 120:
			s2 += _hgt() / 360.0
	_check("Espace tenu", s2 > sum + 0.05, "hauteur %.2f m" % s2)
	fi.s["saut"] = 0.0
	_frame()
	var air := w.state == Windsurfer.S.AIR
	var t := 0.0
	while w.state == Windsurfer.S.AIR and t < 8.0:
		fi.s.clear()
		_frame()
		t += DT
	for i in 60:
		_hold(100.0)
		_frame()
	_check("saut au relâché", air and w.state == Windsurfer.S.SAILING, "%.1f s en l'air, %.1f m, vol=%s" % [t, w.max_height, w.foil_fly > 0.5])
	# grand bord bordé à fond : pas de montée incontrôlée
	_fly_up(100.0)
	hi = 0.0
	for i in 480:
		_hold(100.0, 1.2)
		_frame()
		hi = maxf(hi, _hgt())
	_check("bordé à fond", hi < w.foil_mast or w.state != Windsurfer.S.SAILING, "8 s, hauteur max %.2f m, état %d" % [hi, w.state])
	# polaires
	var line := ""
	for a in [50.0, 70.0, 120.0, 140.0]:
		var u := _fly_up(a, 30.0)
		line += "  %d° %.1f%s" % [a, w.vf * Windsurfer.MS_TO_KTS, "" if u > 0.0 else " (coque)"]
	print("       vitesses       ", line)
	# jibe : un seul appui
	for tk in [["jibe", 125.0, "gauche"], ["virement", 48.0, "droite"], ["annulé", 125.0, "gauche"]]:
		_fly_up(100.0)
		for i in 180:
			_hold(float(tk[1]))
			_frame()
		var side0 := w.side
		var v1 := w.vf
		fi.s.clear()
		fi.s[tk[2]] = 1.0
		fi.tap["manoeuvre"] = true
		_frame()
		var st := w.state
		fi.s.clear()
		t = 0.0
		var land := w.foil_fly < 0.5
		while (w.state == Windsurfer.S.JIBE or w.state == Windsurfer.S.TACK) and t < 12.0:
			if tk[0] == "annulé" and t > 0.4:
				fi.s["droite"] = 1.0
			_frame()
			t += DT
			land = land or w.foil_fly < 0.5
		var want := Windsurfer.S.TACK if tk[0] == "virement" else Windsurfer.S.JIBE
		var side_ok := w.side == side0 if tk[0] == "annulé" else w.side == -side0
		_check(tk[0], st == want and w.state == Windsurfer.S.SAILING and side_ok, "%.1f s, %.1f -> %.1f nds, touché=%s, twa %.0f°, %s" % [t, v1 * Windsurfer.MS_TO_KTS, w.vf * Windsurfer.MS_TO_KTS, land, rad_to_deg(w.twa), _msgs.back() if not _msgs.is_empty() else ""])
	# lofer face au vent sans manœuvre : même délai avant la chute
	_fly_up(100.0)
	fi.s.clear()
	fi.s["droite"] = 1.0
	t = 0.0
	while w.state == Windsurfer.S.SAILING and t < 12.0:
		_frame()
		t += DT
	print("       lofer sans E    chute=%s à %.1f s" % [w.state != Windsurfer.S.SAILING, t])
