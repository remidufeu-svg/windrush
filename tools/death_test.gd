extends Node
## Chocs mortels en windsurf, windfoil et wingfoil, sans carte (environ 20 s) :
##   godot --headless --audio-driver Dummy --path . res://tools/death_test.tscn
## Lance le rider sur un rocher, un ponton, une côte rocheuse et une plage : chute sous 13 m/s (25 nds),
## mort au-dessus (sans casque ni gilet), et jamais à travers l'obstacle.

const Base := preload("res://tools/hard_fall_test.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")
const DT := 1.0 / 60.0
## nom, hauteur du sol, pente, obstacle [demi-largeur, rayon, sommet, message]
const CASES := [
	["rocher", -20.0, 0.0, [4.0, 1.5, 5.0, "Dans les rochers !"]],
	["ponton", -20.0, 0.0, [8.0, 1.6, 1.1, "Touché le ponton"]],
	["cote_rocheuse", 0.6, 0.6, []],
	["plage", -0.3, 0.07, []],
]
const KTS := [15, 20, 24, 26, 30, 35]

var m
var w: Windsurfer
var _dead := false
var _ko := 0

func _ready() -> void:
	var lk: Dictionary = RiderLook.player_look()
	if bool(lk.helmet) or bool(lk.vest):
		print("Casque ou gilet équipé : seuils décalés, à retirer pour ce test")
	seed(7)
	Settings.wind_kts = 20.0
	m = Base.FakeMain.new()
	add_child(m)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.1)
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	m.camera = CameraRig.new()
	m.camera.player = w
	m.camera.waves = m.waves
	m.camera.main = m
	m.add_child(m.camera)
	w.killed.connect(func(_r: String, _l: int, _g: int) -> void: _dead = true)
	for i in 3:
		await get_tree().process_frame
	for sport: String in ["windsurf", "windfoil", "wingfoil"]:
		w.foil = sport != "windsurf"
		if sport == "wingfoil":
			w.set_wing(true)
		for c: Array in CASES:
			var line := "%-9s %-14s" % [sport, c[0]]
			for kn: int in KTS:
				var r := _run(c, kn / 1.94384)
				var ok := r == ("mort" if kn > 25 else "chute")
				if not ok:
					_ko += 1
				line += " %d:%s%s" % [kn, r, "" if ok else "(KO)"]
			print(line)
	print("RESULTAT ", "OK" if _ko == 0 else "%d KO" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

func _run(c: Array, v: float) -> String:
	var ob: Array = c[3]
	m.terrain.h0 = c[1]
	m.terrain.slope = c[2]
	m.props.obs = [] if ob.is_empty() else [[Vector2(-ob[0], -10.0), Vector2(ob[0], -10.0), ob[1], ob[2], ob[3]]]
	w.respawn({"pos": Vector3.ZERO, "yaw": 0.0})
	w._fall_reset()
	w._dead = false
	w._crash_t = -1.0
	w.state = Windsurfer.S.SAILING
	w.planing = 1.0
	_dead = false
	for n in 400:
		w.pos.x = 0.0
		w.yaw = 0.0
		w.vf = v
		w.vh = Vector3(0.0, 0.0, -v)
		m.time_s += DT
		w.tick(DT)
		if _dead:
			return "mort"
		if w.state == Windsurfer.S.FALL:
			return "chute"
		if w.pos.z < -16.0:
			return "traverse"
	return "rien"
