extends Node
## Banc des sauts (sans carte ni menu, moins d'une minute) : hauteur, longueur et durée des sauts
## lancés avec un appel parfait, planche par planche et vent par vent.
##   godot --headless --path . res://tools/jump_bench.tscn -- vent=20 planche=slalom
##   puis enfoncement à la réception : profondeur max sous l'eau, moment du creux, retour en surface.
##   vent et planche facultatifs ; appel=0.4 pour un appui court ; houle=2 (m)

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
	var camera: CameraRig
	func fall_fade(change: Callable) -> void:
		change.call()

class FakeIn:
	var pad := -1
	var s := {}
	func strength(a: String) -> float:
		return float(s.get(a, 0.0))
	func held(a: String) -> bool:
		return strength(a) > 0.05
	func tapped(_a: String) -> bool:
		return false

const DT := 1.0 / 60.0
const REPS := 8
## vent (nds) : vitesse de la planche au moment de l'appel (nds)
const SPEEDS := {12: 14.0, 16: 19.0, 20: 23.0, 25: 26.0, 32: 28.0}
const BOARDS := ["slalom", "rocket", "wave", "foil"]

var m: FakeMain
var w: Windsurfer

func _ready() -> void:
	var winds := SPEEDS.keys()
	var boards := BOARDS.duplicate()
	var hold := 0.9
	var swell := 0.3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vent="):
			winds = [int(a.trim_prefix("vent="))]
		elif a.begins_with("planche="):
			boards = [a.trim_prefix("planche=")]
		elif a.begins_with("appel="):
			hold = float(a.trim_prefix("appel="))
		elif a.begins_with("houle="):
			swell = float(a.trim_prefix("houle="))
	m = FakeMain.new()
	add_child(m)
	for kts in winds:
		Settings.wind_kts = float(kts)
		m.wind = Wind.new()
		m.waves = WaveField.new()
		m.waves.wind = m.wind
		m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), swell)
		if w == null:
			w = Windsurfer.new()
			m.add_child(w)
			w.setup(m)
			w.inp = FakeIn.new()
		for b in boards:
			Settings.board_model = b
			w.apply_gear()
			_measure(kts, b, hold)
	get_tree().quit()

func _frame() -> void:
	m.time_s += DT
	w.tick(DT)

func _measure(kts: int, b: String, hold: float) -> void:
	var v: float = float(SPEEDS.get(kts, 22.0)) * 0.514444
	var ds := []
	var ts := []
	var vis := []
	var falls := 0
	var sink := []
	var t_low := []
	var t_up := []
	var v_out := 0.0
	for r in REPS:
		seed(100 + r)
		m.time_s = 20.0 + r * 7.3
		var wd: Vector2 = m.wind.at(0.0, 0.0)
		var i: FakeIn = w.inp
		i.s.clear()
		w.respawn({"pos": Vector3.ZERO, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(80.0)})
		w._fall_reset()
		w.state = Windsurfer.S.SAILING
		w.planing = 1.0
		w.in_straps = 1.0
		w.sheet = 0.85
		if w.foil:
			w.foil_fly = 1.0
		var n := int(1.0 / DT)
		w.jump_charge = 0.0
		for k in n + 400:
			w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * v
			w.vf = v
			w.sheet = 0.85
			if k >= n:
				i.s["saut"] = 1.0
			if k > n and w.jump_charge >= hold:
				break
			_frame()
			if w.state == Windsurfer.S.AIR:
				# tremplin de houle : on repart de l'eau
				w.state = Windsurfer.S.SAILING
		i.s.clear()
		var p0 := w.pos
		var t := 0.0
		_frame()
		while w.state == Windsurfer.S.AIR and t < 8.0:
			t += DT
			_frame()
		if w.state != Windsurfer.S.SAILING:
			falls += 1
		vis.append(w.max_height)
		v_out += w.vf / REPS
		# 2,5 s après le contact
		var low := 0.0
		var tl := 0.0
		var tu := 0.0
		if w.state == Windsurfer.S.SAILING:
			for k in 150:
				var d := w.water_h - w.pos.y
				if d > low:
					low = d
					tl = k * DT
				if d > 0.08:
					tu = k * DT
				_frame()
				if w.state != Windsurfer.S.SAILING:
					if w.state != Windsurfer.S.AIR:
						falls += 1
					break
			sink.append(low)
			t_low.append(tl)
			t_up.append(tu)
		ds.append(Vector2(w.pos.x - p0.x, w.pos.z - p0.z).length())
		ts.append(t)
	print("vent %2d nds %-7s vitesse %2.0f nds : hauteur %.2f m (max %.2f), longueur %4.1f m, duree %.2f s, chutes %d/%d, vitesse apres %2.0f nds, enfonce %.2f m (max %.2f) creux %.2f s surface %.2f s" % [
			kts, b, v / 0.514444, _avg(vis), vis.max(), _avg(ds), _avg(ts), falls, REPS, v_out / 0.514444,
			_avg(sink), sink.max() if not sink.is_empty() else 0.0, _avg(t_low), _avg(t_up)])

func _avg(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += x
	return s / maxf(a.size(), 1.0)
