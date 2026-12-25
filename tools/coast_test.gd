extends "res://tools/crash_test.gd"
## Coincé contre la côte : pose le planchiste (windsurf puis wingfoil) à l'arrêt le long du vrai trait de côte
## et vérifie qu'il repart debout, voile en drapeau, à 70-100 m du bord. Pas de rendu, pas de carte 3D.
## godot --headless --path . res://tools/coast_test.tscn -- [bretagne|porz_gwenn] [windsurf|wing]

class RealProps:
	var dyn_obstacles := []
	var obstacles: Array = []
	func obstacles_near(x: float, z: float) -> Array:
		return obstacles.filter(func(o: Array) -> bool:
			return Geometry2D.get_closest_point_to_segment(Vector2(x, z), o[0], o[1]).distance_to(Vector2(x, z)) < float(o[2]) + 25.0)

class Prep:
	var phase := "prep"

class CoastMain extends FakeMain:
	var mode := "free"
	var race = null
	var storm := false
	var _beach_walk := false

const PER_SPORT := 16

var _why := ""

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	seed(7)
	Settings.wind_kts = 20.0
	Terrain._set_id(args[0] if args.size() > 0 else "bretagne")
	var cm := CoastMain.new()
	m = cm
	add_child(m)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.5)
	var tr := Terrain.new()
	tr._build_depth()
	m.terrain = tr
	var pr := RealProps.new()
	pr.obstacles = Terrain.PG.obstacles()
	m.props = pr
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	w.inp = FakeIn.new()
	m.camera = CameraRig.new()
	m.camera.player = w
	m.camera.waves = m.waves
	m.camera.main = m
	m.add_child(m.camera)
	w.died.connect(func(r: String) -> void:
		_why = r
		w.recover())
	w.notify.connect(func(t: String, _k: String) -> void:
		if t.begins_with("Coincé"):
			_why = t)
	for i in 3:
		await get_tree().process_frame
	var pts := _shore_points(PER_SPORT)
	for wing: bool in [false, true]:
		if args.size() > 1 and wing != (args[1] == "wing"):
			continue
		w.set_wing(wing)
		for p: Vector3 in pts:
			_case(p, "wing" if wing else "windsurf")
		_hold(pts[0], wing)
	print("RESULTAT ", "OK" if _ko == 0 else "%d cas ratés" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

## Points d'eau à moins de 8 m de la terre, tirés sur toute la zone navigable.
func _shore_points(n: int) -> Array:
	var out: Array = []
	var pb := Terrain.play_bounds().grow(-150.0).intersection(Rect2(Terrain.X0, Terrain.Z0, Terrain.X1 - Terrain.X0, Terrain.Z1 - Terrain.Z0))
	while out.size() < n:
		var q := Vector3(randf_range(pb.position.x, pb.end.x), 0.0, randf_range(pb.position.y, pb.end.y))
		var gh: float = m.terrain.height_fast(q.x, q.z)
		if gh < -0.8 and gh > -6.0 and w._land_within(q.x, q.z, 8.0):
			out.append(q)
	return out

func _dist_land(p: Vector3) -> float:
	var d := 2.0
	while d < 300.0:
		for i in 48:
			var a := float(i) * TAU / 48.0
			if m.terrain.height_fast(p.x + cos(a) * d, p.z + sin(a) * d) > -0.2:
				return d
		d += 2.0
	return d

func _put(p: Vector3) -> void:
	var wd: Vector2 = m.wind.at(p.x, p.z)
	w.respawn({"pos": p, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(80.0)})
	w.sheet = 0.0
	w.vh = Vector3.ZERO
	w.vf = 0.0
	_why = ""

## Arrêté contre le bord sans rien toucher : le retour au large doit venir, une seule fois.
func _case(p: Vector3, tag: String) -> void:
	_put(p)
	w._coast_armed = true
	var t := 0.0
	var worst_ms := 0.0
	while t < 12.0 and Vector2(w.pos.x - p.x, w.pos.z - p.z).length() < 55.0:
		var t0 := Time.get_ticks_usec()
		_frame()
		worst_ms = maxf(worst_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
		t += DT
	var q := w.pos
	var d := _dist_land(q)
	var dep: float = m.terrain.depth_at(q.x, q.z)
	var stand: bool = w.state == Windsurfer.S.SAILING and w.sheet < 0.01
	# 5 s en bordant : on repart sans se rejeter à terre
	(w.inp as FakeIn).s["border"] = 1.0
	_why += "" if _why != "" else "?"
	var why := _why
	for i in 300:
		_frame()
	(w.inp as FakeIn).s.clear()
	var ok: bool = t < 12.0 and d >= 60.0 and d <= 110.0 and dep >= 2.0 and stand and w._free_water(q) and _why == why
	if not ok:
		_ko += 1
	print("%s %-8s (%5d,%5d) apres=%.1fs cote=%dm trajet=%dm fond=%.0fm calcul=%.0fms puis %.1fm/s [%s]" % ["OK  " if ok else "FAIL", tag, int(p.x), int(p.z), t, int(d), int(p.distance_to(q)), dep, worst_ms, w.vh.length(), _why])

## Cas où l'on attend normalement sur place : rien ne doit se déclencher.
func _hold(p: Vector3, wing: bool) -> void:
	var cm := m as CoastMain
	for k: String in ["plage", "course", "depart"]:
		_put(p)
		w._coast_armed = k != "depart"
		cm._beach_walk = k == "plage"
		cm.mode = "race" if k == "course" else "free"
		cm.race = Prep.new()
		var moved := false
		for i in 480:
			w.pos.x = p.x
			w.pos.z = p.z
			_frame()
			moved = moved or w.pos.distance_to(p) > 20.0
		if moved:
			_ko += 1
		print("%s attente %s %s" % ["FAIL" if moved else "OK  ", k, "wing" if wing else "windsurf"])
	cm._beach_walk = false
	cm.mode = "free"
