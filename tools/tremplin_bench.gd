extends Node
## Banc du tremplin de l'épave (Bretagne), sans charger la carte, moins d'une minute : vraie
## physique, vrai fond et vrais obstacles. La planche arrive lancée dans l'axe et on mesure le saut.
##   godot --headless --fixed-fps 60 --path . res://tools/tremplin_bench.tscn -- vent=20 planche=slalom
##   planche : slalom, rocket, wave, foil ou wing ; recul=60 (m avant la lèvre) ; trace=1 (détail).

const Epave := preload("res://scripts/world/bretagne/epave.gd")
const Br := preload("res://scripts/world/bretagne.gd")
const DT := 1.0 / 60.0

class FakeProps:
	var dyn_obstacles := []
	var obstacles := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return obstacles

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var terrain: Terrain
	var props := FakeProps.new()
	var time_s := 20.0
	var camera: CameraRig
	func fall_fade(change: Callable) -> void:
		change.call()

class FakeIn:
	var pad := -1
	func strength(_a: String) -> float:
		return 0.0
	func held(_a: String) -> bool:
		return false
	func tapped(_a: String) -> bool:
		return false

var m: FakeMain
var w: Windsurfer
var trace := false
var last_msg := ""

func _ready() -> void:
	var winds := [14, 20, 30]
	var boards := ["slalom", "rocket", "wave", "foil", "wing"]
	var recul := 60.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vent="):
			winds = [int(a.trim_prefix("vent="))]
		elif a.begins_with("planche="):
			boards = [a.trim_prefix("planche=")]
		elif a.begins_with("recul="):
			recul = float(a.trim_prefix("recul="))
		elif a == "trace=1":
			trace = true
	Terrain._set_id("bretagne")
	m = FakeMain.new()
	add_child(m)
	m.terrain = Terrain.new()
	m.terrain.depth_img = Br.data().get_meta("depth")
	for o in Br.obstacles():
		if (o[0] as Vector2).distance_to(Vector2(Br.EPAVE.x, Br.EPAVE.y)) < 120.0:
			m.props.obstacles.append(o)
	_fond()
	for kts in winds:
		Settings.wind_kts = float(kts)
		m.wind = Wind.new()
		m.waves = WaveField.new()
		m.waves.wind = m.wind
		if "terrain" in m.waves:
			m.waves.terrain = m.terrain
		m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.5)
		if w == null:
			w = Windsurfer.new()
			m.add_child(w)
			w.setup(m)
			w.inp = FakeIn.new()
			w.notify.connect(func(t: String, _k: String) -> void: last_msg = t)
		for b in boards:
			w.set_wing(b == "wing")
			if b != "wing":
				Settings.board_model = b
				w.apply_gear()
			for kn in [14.0, 20.0, 26.0]:
				for dx in [0.0, 2.0]:
					_essai(kts, b, kn, dx, recul)
	get_tree().quit()

## Repère de l'épave (x, z) -> monde.
func _monde(l: Vector2) -> Vector2:
	var a := deg_to_rad(Br.EPAVE.z)
	return Vector2(Br.EPAVE.x + l.x * cos(a) + l.y * sin(a), Br.EPAVE.y - l.x * sin(a) + l.y * cos(a))

func _fond() -> void:
	var s := "fond dans l'axe :"
	for z in range(120, -121, -20):
		var p := _monde(Vector2(0.0, z))
		s += " %d:%.1f" % [z, m.terrain.height_fast(p.x, p.y)]
	print(s)

func _essai(kts: int, b: String, kn: float, dx: float, recul: float) -> void:
	seed(7)
	m.time_s = 20.0
	last_msg = ""
	var v := kn * 0.514444
	var p := _monde(Vector2(dx, 2.5 + recul))
	w.respawn({"pos": Vector3(p.x, 0.0, p.y), "yaw": deg_to_rad(Br.EPAVE.z)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.planing = 1.0
	w.in_straps = 1.0
	w.sheet = 0.85
	if w.foil:
		w.foil_fly = 1.0
	if w.is_wing():
		w.wing_ctl.fly = true
		w.wing_ctl.h = 0.5
	w.vf = v
	w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * v
	var lip := -1.0
	var top := 0.0
	var air := 0.0
	var p_air := Vector3.ZERO
	var y_lip := 0.0
	var fin := "passe sans décoller"
	for i in int(12.0 / DT):
		m.time_s += DT
		var q := Vector2(w.pos.x - Br.EPAVE.x, w.pos.z - Br.EPAVE.y)
		var a := deg_to_rad(Br.EPAVE.z)
		var z := q.x * sin(a) + q.y * cos(a)
		if z > 16.0:   # élan : cap et vitesse tenus jusqu'au pied du tremplin
			w.yaw = a
			w.yaw_rate = 0.0
			w.vf = v
			w.vh = Vector3(-sin(a), 0.0, -cos(a)) * v
			if w.state == Windsurfer.S.AIR:
				w.state = Windsurfer.S.SAILING
		w.tick(DT)
		top = maxf(top, w.pos.y)
		if trace and z < 18.0 and z > -25.0 and i % 4 == 0:
			print("   z %.1f x y %.2f eau %.2f vy %.2f vf %.1f etat %d" % [z, w.pos.y, w.water_h, w.vy, w.vf, w.state])
		if w.state == Windsurfer.S.AIR:
			if air == 0.0:
				p_air = w.pos
				y_lip = z
			air += DT
		elif w.state != Windsurfer.S.SAILING:
			fin = "CHUTE à z %.1f (%s)" % [z, last_msg]
			break
		elif air > 0.0:
			fin = "saut réussi"
			break
		if z < -80.0:
			break
	print("vent %2d %-6s %2.0f nds écart %.0f m : %s, décolle à z %.1f, sommet %.1f m, vol %.2f s, %.0f m" % [
			kts, b, kn, dx, fin, y_lip, top, air, Vector2(w.pos.x - p_air.x, w.pos.z - p_air.z).length() if air > 0.0 else 0.0])
