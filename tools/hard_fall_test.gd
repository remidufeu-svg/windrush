extends Node
## Chutes sur du dur, sans carte (quelques secondes) :
##   godot --headless --path . res://tools/hard_fall_test.tscn
##   options après « -- » : shots (captures shots/hard/, écran requis), only=<cas>
## Lance le rider contre une paroi, un rocher bas, un ponton, une côte rocheuse et une plage, puis vérifie qu'il ne
## traverse rien, qu'il encaisse un vrai choc, qu'il finit couché et qu'aucune image ne saute.

class FakeTerrain:
	var h0 := -20.0        # hauteur au bord (z = -6) puis pente vers -z
	var slope := 0.0
	func height_fast(_x: float, z: float) -> float:
		return minf(h0 + maxf(-6.0 - z, 0.0) * slope, 6.0) if z < -6.0 else minf(h0, -3.0)
	func slope_at(_x: float, _z: float) -> float:
		return slope

class FakeProps:
	var dyn_obstacles := []
	var obs := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return obs

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var terrain = FakeTerrain.new()
	var props = FakeProps.new()
	var camera: CameraRig
	var time_s := 20.0
	var resets := 0
	func fall_fade(_change: Callable) -> void:
		resets += 1

const DT := 1.0 / 60.0
## nom, vitesse (m/s), hauteur du sol au bord, pente, obstacle [demi-largeur, rayon, sommet, message], wing, choc mini (m/s)
const CASES := [
	["paroi", 11.0, -20.0, 0.0, [4.0, 1.5, 5.0, "Dans les rochers !"], false, 6.0],
	["paroi_lent", 6.0, -20.0, 0.0, [4.0, 1.5, 5.0, "Dans les rochers !"], false, 2.5],
	["rocher_bas", 11.0, -20.0, 0.0, [4.0, 6.0, 0.7, "Dans les rochers !"], false, 2.5],
	["ponton", 10.0, -20.0, 0.0, [8.0, 1.6, 1.1, "Touché le ponton"], false, 2.5],
	["cote_rocheuse", 10.0, -0.3, 0.45, [], false, 2.0],
	["plage", 10.0, -0.3, 0.07, [], false, 2.5],
	["eau", 10.0, -20.0, 0.0, [], false, 0.0],
]

var m: FakeMain
var w: Windsurfer
var _ko := 0
var _cam: Camera3D
var _props := []

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	seed(7)
	Settings.wind_kts = 20.0
	m = FakeMain.new()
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
	var shots := args.has("shots")
	if shots:
		_stage()
	for i in 3:
		await get_tree().process_frame
	for c in CASES:
		if args.has("only=" + str(c[0])) or not "only=" in " ".join(args):
			await _run(c, shots)
	print("RESULTAT ", "OK" if _ko == 0 else "%d KO" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

## Enfoncement d'un point dans le solide du cas en cours.
func _depth(q: Vector3) -> float:
	var d: float = m.terrain.height_fast(q.x, q.z) - q.y
	for o: Array in m.props.obs:
		var l := Geometry2D.get_closest_point_to_segment(Vector2(q.x, q.z), o[0], o[1]).distance_to(Vector2(q.x, q.z))
		d = maxf(d, minf(float(o[2]) - l, float(o[3]) - q.y))
	return d

func _run(c: Array, shots: bool) -> void:
	var ob: Array = c[4]
	m.terrain.h0 = c[2]
	m.terrain.slope = c[3]
	m.props.obs = [] if ob.is_empty() else [[Vector2(-ob[0], -10.0), Vector2(ob[0], -10.0), ob[1], ob[2], ob[3]]]
	w.respawn({"pos": Vector3.ZERO, "yaw": 0.0})
	w._fall_reset()
	w._dead = false
	w._crash_t = -1.0
	w.state = Windsurfer.S.SAILING
	w.planing = 1.0
	m.camera.reset()
	if shots:
		_decor(c)
	var n := 0
	while w.state != Windsurfer.S.FALL and n < 400:
		n += 1
		w.pos.x = 0.0
		w.yaw = 0.0
		w.vf = c[1]
		w.vh = Vector3(0.0, 0.0, -float(c[1]))
		if ob.is_empty() and float(c[2]) < -10.0 and n > 40:
			w._fall("catapult", "test")
		_frame()
	var t := 0.0
	var res0 := m.resets
	var into := 0.0
	var choc := 0.0
	var jump := 0.0
	var shake := 0.0
	var v0: Vector3 = w._fb.v
	var h1: Vector3 = w.rider.head_global()
	var hv := Vector3.INF
	while t < 3.2 and m.resets == res0:
		if shots and int(round(t / DT)) % 2 == 0:
			await _shot("%s_%03d" % [c[0], int(round(t / DT))])
		OS.delay_msec(6)
		_frame()
		t += DT
		if m.resets != res0:
			break
		choc = maxf(choc, (w._fb.v - v0).length())
		v0 = w._fb.v
		var hd: Vector3 = w.rider.head_global()
		into = maxf(into, maxf(_depth(hd), _depth(w._fb.p)))
		if hv != Vector3.INF:
			jump = maxf(jump, (hd - h1 - hv).length())
		hv = hd - h1
		h1 = hd
		shake = maxf(shake, m.camera._land_k)
	var ok := into < 0.15 and choc >= float(c[6]) and jump < 0.45 and w._fb.p.is_finite()
	if not ok:
		_ko += 1
	print("%s %-14s enfoncement=%.2fm choc=%.1fm/s saut_tete=%.2fm secousse=%.2f debout=%.2f vitesse_fin=%.1fm/s duree=%.1fs" % ["ok" if ok else "KO", c[0], maxf(into, 0.0), choc, jump, shake, w._fb.b.y.y, w._fb.v.length(), t])

func _frame() -> void:
	m.time_s += DT
	w.rider._sm_us = Time.get_ticks_usec() - int(DT * 1e6)
	w.tick(DT)
	m.camera.follow(DT)

# --- Captures : décor simple, caméra fixe de côté ---------------------------------------------------------
func _mat(c: Color) -> StandardMaterial3D:
	var r := StandardMaterial3D.new()
	r.albedo_color = c
	r.roughness = 0.95
	return r

func _stage() -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.62, 0.74, 0.84)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE
	we.environment.ambient_light_energy = 0.6
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 40.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300.0, 300.0)
	pm.material = _mat(Color(0.08, 0.32, 0.42))
	sea.mesh = pm
	add_child(sea)
	_cam = Camera3D.new()
	_cam.fov = 45.0
	add_child(_cam)

func _decor(c: Array) -> void:
	for d: Node in _props:
		d.queue_free()
	_props = []
	for o: Array in m.props.obs:
		var r: float = o[2]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(float(o[1].x - o[0].x) + 2.0 * r, float(o[3]) + 2.0, 2.0 * r)
		bm.material = _mat(Color(0.42, 0.38, 0.34))
		mi.mesh = bm
		mi.position = Vector3(0.0, (float(o[3]) - 2.0) * 0.5, -10.0)
		add_child(mi)
		_props.append(mi)
	if float(c[2]) > -10.0:
		var g := MeshInstance3D.new()
		var pl := PlaneMesh.new()
		pl.size = Vector2(40.0, 60.0)
		pl.material = _mat(Color(0.42, 0.38, 0.34) if float(c[3]) > 0.3 else Color(0.82, 0.74, 0.56))
		g.mesh = pl
		var a := atan(float(c[3]))
		g.rotation.x = a
		g.position = Vector3(0.0, float(c[2]) + sin(a) * 30.0, -6.0 - cos(a) * 30.0)
		add_child(g)
		_props.append(g)

func _shot(n: String) -> void:
	var c: Vector3 = w._fb.p
	_cam.global_position = Vector3(6.0, 2.6, c.z + 3.0)
	_cam.look_at(Vector3(c.x * 0.5, 0.9, c.z + 0.5))
	_cam.current = true
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://shots/hard")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_jpg(dir.path_join(n + ".jpg"))
