extends Node
## Banc des IA en wing (sans carte, headless, quelques secondes) : mesure la vibration à l'écran.
##   godot --headless --fixed-fps 60 --path . res://tools/wing_ai_test.tscn -- [vent=20] [trace]
## La vraie boucle AiCrowd.tick fait naviguer une IA en wing 40 s devant la caméra. On relève à
## chaque image la planche telle qu'affichée : un va-et-vient d'une image à l'autre = vibration.

class FakeTerrain:
	func height_fast(_x: float, _z: float) -> float:
		return -20.0
	func depth_at(_x: float, _z: float) -> float:
		return 20.0
	func slope_at(_x: float, _z: float) -> float:
		return 0.0

class FakeProps:
	var dyn_obstacles := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return []

class FakeHud:
	func notify(_t: String, _k := "info") -> void:
		pass

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var terrain := FakeTerrain.new()
	var props := FakeProps.new()
	var hud := FakeHud.new()
	var time_s := 20.0
	var camera: Camera3D
	var player: Windsurfer
	var ocean = null
	var split = null
	var race = null
	var disc = null

const DT := 1.0 / 60.0
const SECS := 40.0
const WARM := 3.0
const MAX_DEG := 0.1           # retour en arrière moyen toléré d'une image à l'autre (degrés)
const MAX_MM := 1.0            # idem pour la hauteur (mm)
var m: FakeMain
var c: AiCrowd
var winds := [12.0, 14.0, 20.0, 28.0]
var skills := [0.35, 0.9]
var _runs: Array = []
var _run := -1
var _t := 0.0
var _ang: Array[Vector3] = []
var _tip: PackedFloat32Array = []
var _fly_n := 0
var _air := 0.0
var _us := 0
var _was := false
var _ko := 0
var _trace := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vent="):
			winds = [float(a.substr(5))]
		if a == "trace":
			_trace = true
	for k in winds:
		for s in skills:
			_runs.append([k, s])
	_next()

func _next() -> void:
	_run += 1
	if m != null:
		m.free()
		m = null
	if _run >= _runs.size():
		print("RESULTAT ", "OK" if _ko == 0 else "%d échecs" % _ko)
		get_tree().quit(1 if _ko > 0 else 0)
		return
	seed(7)
	Settings.wind_kts = float(_runs[_run][0])
	m = FakeMain.new()
	add_child(m)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.5)
	m.camera = Camera3D.new()
	m.add_child(m.camera)
	m.camera.current = true
	m.player = Windsurfer.new()
	m.add_child(m.player)
	m.player.setup(m)
	m.player.pos = Vector3(3000.0, 0.0, 3000.0)
	c = AiCrowd.new()
	m.add_child(c)
	c.setup(m)
	c._rng.seed = 11
	c.build(1)
	c.mode = "free"
	c.visible = true
	c._buzz_cd = 1e9
	c._show_cd = 1e9
	var wd := Settings.wind_to_dir()
	var perp := Vector2(-wd.y, wd.x)
	c.mark_a = -perp * 150.0
	c.mark_b = perp * 150.0
	c.spot_rider(0, "wing", Vector2.ZERO, {})
	c.pilots[0].skill = float(_runs[_run][1])
	_t = 0.0
	_ang.clear()
	_tip.clear()
	_fly_n = 0
	_air = 0.0
	_us = 0
	_was = false

func _process(_d: float) -> void:
	if m == null:
		return
	var w: Windsurfer = c.riders[0]
	m.time_s += DT
	_t += DT
	m.wind.tick_patches(m.time_s, Vector2.ZERO)
	m.camera.global_position = w.pos + Vector3(12.0, 4.0, 6.0)
	m.camera.look_at(w.pos + Vector3.UP * 1.5)
	c.tick(DT)
	_us += c.last_us
	if _t > WARM:
		var gt := w.hull.global_transform
		var e := gt.basis.get_euler()
		_ang.append(Vector3(rad_to_deg(e.x), 0.0, rad_to_deg(e.z)))
		_tip.append(gt.origin.y * 1000.0)
		var f := w.foil_fly > 0.5
		if f != _was:
			_fly_n += 1
			_was = f
		_air += DT if f else 0.0
		if _trace and _ang.size() < 40:
			print("%6.2f y=%.3f tang=%6.2f gite=%6.2f vol=%.2f v=%.2f/%.2f" % [_t, gt.origin.y, e.x * 57.3, e.z * 57.3, w.foil_fly, w.vf, w._foil_v_to()])
	if _t >= SECS:
		_report(w)
		_next()

## Va-et-vient moyen : part du mouvement annulée à l'image suivante.
func _back(a: float, b: float) -> float:
	return minf(absf(a), absf(b)) if a * b < 0.0 else 0.0

func _report(w: Windsurfer) -> void:
	var sp := 0.0
	var sr := 0.0
	var sy := 0.0
	var acc := 0.0
	var n := _ang.size() - 2
	for i in range(1, n + 1):
		var a := _ang[i] - _ang[i - 1]
		var b := _ang[i + 1] - _ang[i]
		sp += _back(a.x, b.x)
		sr += _back(a.z, b.z)
		sy += _back(_tip[i] - _tip[i - 1], _tip[i + 1] - _tip[i])
		acc += absf(_tip[i + 1] - 2.0 * _tip[i] + _tip[i - 1])
	acc /= n
	sp /= n
	sr /= n
	sy /= n
	var ok := sp < MAX_DEG and sr < MAX_DEG and sy < MAX_MM and _fly_n <= 12
	if not ok:
		_ko += 1
	print("%2.0f nds niveau %.2f : va-et-vient tangage %.2f deg, gite %.2f deg, hauteur %.1f mm par image (à-coups %.1f mm) ; %d passages vol/coque, en vol %.0f %%, v=%.1f décollage=%.1f, %.2f ms par image  %s" % [
		_runs[_run][0], _runs[_run][1], sp, sr, sy, acc, _fly_n, 100.0 * _air / (SECS - WARM), w.vf, w._foil_v_to(), _us / 1000.0 / (SECS / DT), "OK" if ok else "KO"])
