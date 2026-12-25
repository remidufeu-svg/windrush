extends Node
## Banc des réceptions ratées (sans carte ni menu, quelques secondes) :
##   godot --headless --path . res://tools/crash_test.tscn
##   options après « -- » : log (une ligne par image), shots (captures shots/crash/, écran requis)
## Lâche le rider au-dessus de l'eau de travers, à l'envers, etc., puis mesure image par image les
## sauts de position et de rotation : une chute naturelle n'en a aucun.
## Puis vérifie la réapparition (windsurf et wingfoil) : debout, arrêté, voile en drapeau, et border repart.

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
	var terrain = FakeTerrain.new()
	var props = FakeProps.new()
	var time_s := 20.0
	var camera: CameraRig
	var resets := 0
	func fall_fade(change: Callable) -> void:
		resets += 1
		change.call()
		camera.reset()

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
## nom, lacet (deg), tangage (deg), vitesse (m/s), rotations en cours lacet / tangage (rad/s)
const CASES := [
	["droit", 0.0, 6.0, 10.0, 0.0, 0.0],
	["travers_70", 70.0, 5.0, 10.0, 2.5, 0.0],
	["travers_110", -110.0, 5.0, 12.0, -3.0, 0.0],
	["arriere_180", 180.0, 5.0, 11.0, 3.0, 0.0],
	["nez_80", 0.0, -80.0, 10.0, 0.0, -3.0],
	["envers_150", 0.0, 150.0, 10.0, 0.0, 4.0],
	["mixte", 80.0, 100.0, 9.0, 2.0, 3.0],
	["lent_travers", 90.0, 5.0, 3.5, 2.0, 0.0],
]
## Au-delà, l'œil voit une téléportation (par image, à 60 images/s).
const MAX_JUMP := 0.25      # m, écart à la position prévue par la vitesse de l'image d'avant (un choc à 6 m/s en donne déjà 0,1)
const MAX_ROT := 16.0       # degrés

var m: FakeMain
var w: Windsurfer
var _ko := 0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	seed(7)
	Settings.wind_kts = 20.0
	m = FakeMain.new()
	add_child(m)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.5)
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	w.inp = FakeIn.new()
	m.camera = CameraRig.new()
	m.camera.player = w
	m.camera.waves = m.waves
	m.camera.main = m
	m.add_child(m.camera)
	if args.has("shots"):
		_stage()
	for i in 3:
		await get_tree().process_frame
	for c in CASES:
		await _run(c, args.has("log"), args.has("shots"))
	for c in INERTIA:
		await _inertia(c, args.has("shots"))
	w.set_wing(false)
	await _restart(false, args.has("shots"))
	w.set_wing(true)
	await _restart(true, args.has("shots"))
	print("RESULTAT ", "OK" if _ko == 0 else "%d cas avec un saut visible" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

## nom, cause, vitesse (m/s), virage (rad/s), wingfoil
const INERTIA := [
	["catapulte_12", "catapult", 12.0, 0.0, false],
	["catapulte_5", "catapult", 5.0, 0.0, false],
	["devent_9", "back", 9.0, 0.0, false],
	["simple_8", "normal", 8.0, 0.0, false],
	["virage_9", "normal", 9.0, 0.9, false],
	["choc_11", "choc", 11.0, 0.0, false],
	["wing_8", "", 8.0, 0.0, true],
	["wing_dos_7", "back", 7.0, 0.0, true],
]

## Chute lancée : juste après, le rider et le gréement doivent garder la vitesse et le cap d'avant.
func _inertia(c: Array, shots: bool) -> void:
	w.set_wing(c[4])
	var wd: Vector2 = m.wind.at(0.0, 0.0)
	w.respawn({"pos": Vector3.ZERO, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(80.0)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.planing = 1.0
	var v: float = c[2]
	for i in 60:
		w.yaw_rate = c[3]
		w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * v
		w.vf = v
		_frame()
	var pv := func() -> Vector3: return w.rider.global_transform * (w.rider.fall_body()[0] as Vector3)
	var v0 := Vector3(w.vh.x, 0.0, w.vh.z)
	var dir := v0.normalized()
	var a: Vector3 = pv.call()
	var h0: Vector3 = w.rider.head_global()
	var h1 := h0
	if c[1] == "choc":
		w._violent_hit(v, "test", true, 0.0)
	elif c[4]:
		w.wing_ctl.call("_crash", c[1], "test")
	else:
		w._fall(c[1], "test")
	var start := a
	var early := Vector3.ZERO
	var lp0: Vector3 = Vector3.ZERO
	var worst := 0.0
	var res0 := m.resets
	var t := 0.0
	var land := Vector3.INF
	var arms := 0.0
	var mast := []
	while m.resets == res0 and t < 8.0:
		if shots and int(round(t / DT)) % 7 == 1:
			await _shot("elan_%s_%03d" % [c[0], int(round(t * 100.0))])
		OS.delay_msec(8)
		_frame()
		t += DT
		if m.resets != res0:
			break
		var hd: Vector3 = w.rider.head_global()
		worst = maxf(worst, (hd - h1 - (h1 - h0)).length() if t > DT * 1.5 else 0.0)
		h0 = h1
		h1 = hd
		var b: Vector3 = pv.call()
		if t < 0.2:
			early = (b - start) / t
		if land == Vector3.INF and w._fly_landed:
			land = b - start
		if not c[4] and t > 0.55 and mast.is_empty():
			mast = [(w.hull.global_transform * w.rig.transform).basis.y.normalized().dot(dir)]
	early.y = 0.0
	var keep := early.dot(dir) / v
	var ang := rad_to_deg(early.angle_to(dir))
	var ok: bool = keep > 0.75 and keep < 1.35 and ang < 22.0 and worst < 0.25 and t < 5.0
	if not ok:
		_ko += 1
	print("%s elan %-13s garde=%d%% ecart_cap=%d deg vol=%.1fm mat_vers_avant=%s saut_tete=%.2fm duree=%.1fs" % ["OK  " if ok else "FAIL", c[0], int(keep * 100.0), int(ang), Vector2(land.x, land.z).length() if land != Vector3.INF else -1.0, "%.2f" % mast[0] if not mast.is_empty() else "-", worst, t])

## Chute, réapparition, 3 s sans rien toucher, puis 5 s en bordant.
func _restart(wing: bool, shots: bool) -> void:
	var tag := "wing" if wing else "windsurf"
	var wd: Vector2 = m.wind.at(0.0, 0.0)
	w.respawn({"pos": Vector3.ZERO, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(80.0)})
	for i in 60:
		_frame()
	var res0 := m.resets
	if wing:
		w.wing_ctl.call("_crash", "back", "test")
	else:
		w._fall("catapult", "test")
	var n := 0
	while m.resets == res0 and n < 600:
		n += 1
		_frame()
	var ok: bool = m.resets > res0 and w.state == Windsurfer.S.SAILING and w.sheet < 0.01 and w.vh.length() < 0.1
	var head_min := 99.0
	var vmax := 0.0
	var worst := 0.0
	var worst_i := 0
	var prev := Vector3.INF
	for i in 180:
		# le lissage du corps suit l'horloge réelle : sans attente, la pose vibre ici mais pas en jeu
		OS.delay_msec(13)
		_frame()
		var hd: Vector3 = w.rider.head_global()
		head_min = minf(head_min, hd.y - w.water_h)
		vmax = maxf(vmax, w.vh.length())
		if prev != Vector3.INF:
			if hd.distance_to(prev) > worst:
				worst = hd.distance_to(prev)
				worst_i = i
		prev = hd
		if shots and i in [0, 1, 6, 30, 90, 170]:
			await _shot("retour_%s_%03d" % [tag, i])
		ok = ok and w.state == Windsurfer.S.SAILING
	ok = ok and head_min > 1.2 and vmax < 1.5 and worst < 0.15
	(w.inp as FakeIn).s["border"] = 1.0
	for i in 300:
		_frame()
		if shots and i in [20, 60, 280]:
			await _shot("retour_%s_%03d" % [tag, 200 + i])
	(w.inp as FakeIn).s.clear()
	var v_go := w.vh.length()
	# accident (rochers, plage, large) : même réapparition
	w.recover()
	ok = ok and w.state == Windsurfer.S.SAILING and w.sheet < 0.01
	for i in 60:
		_frame()
	ok = ok and w.vh.length() < 1.0
	ok = ok and v_go > 2.0 and w.state == Windsurfer.S.SAILING
	if not ok:
		_ko += 1
	print("%s retour %-8s tete_min=%.2fm derive=%.1fm/s saut_tete=%.2fm(image %d) vitesse_apres_border=%.1fm/s etat=%s" % ["OK  " if ok else "FAIL", tag, head_min, vmax, worst, worst_i, v_go, w.state_name()])

func _points() -> Array[Vector3]:
	var h: Transform3D = w.hull.global_transform
	return [w.rider.head_global(), w.rider.global_transform * Vector3(0.0, 0.95, 0.0),
			w.hull.global_transform * w.board.transform * Vector3(0.0, 0.1, -1.1),
			h * w.rig.transform * Vector3(0.0, 4.0, 0.0), m.camera.global_position]

func _frame() -> void:
	m.time_s += DT
	# même cadence que le jeu, quel que soit le temps réel du banc
	w.rider._sm_us = Time.get_ticks_usec() - int(DT * 1e6)
	w.tick(DT)
	m.camera.follow(DT)

func _run(c: Array, verbose: bool, shots: bool) -> void:
	var wd: Vector2 = m.wind.at(0.0, 0.0)
	w.respawn({"pos": Vector3.ZERO, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(80.0)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.planing = 1.0
	w.in_straps = 1.0
	w._flat_k = 0.0
	w._rig_tilt = 0.3
	var v: float = c[3]
	for i in 40:
		w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * v
		w.vf = v
		_frame()
	w._take_off()
	w._air_drift = Vector2.ZERO
	w.vy = 2.5
	w.pos.y += 1.4
	# mise en rotation progressive jusqu'à l'orientation voulue au contact
	var n := 0
	var p0 := _points()
	var p1 := p0
	var p2 := p0
	var b0: Array[Basis] = [w.hull.global_basis, w.rider.global_basis]
	while w.state == Windsurfer.S.AIR and n < 200:
		n += 1
		p0 = p1
		p1 = p2
		b0 = [w.hull.global_basis, w.rider.global_basis]
		var k := minf(float(n) / 50.0, 1.0)
		w.air_spin = deg_to_rad(c[1]) * k
		w.pitch = deg_to_rad(c[2]) * k
		w.air_spin_rate = c[4]
		w.air_pitch_rate = c[5]
		if n > 45:
			w.vy = minf(w.vy, -3.5)
		_frame()
		p2 = _points()
	var names := ["tete", "bassin", "nez", "mat", "camera"]
	var worst := [0.0, 0.0, 0.0, 0.0, 0.0]
	var when := [0.0, 0.0, 0.0, 0.0, 0.0]
	var rot := [0.0, 0.0]
	var ms := 0.0
	var res0 := m.resets
	var fell := w.state == Windsurfer.S.FALL
	var t := 0.0
	# première mesure : l'image du contact elle-même, comparée au vol
	while t < 7.0:
		for i in 5:
			var d: float = (p2[i] - p1[i] * 2.0 + p0[i]).length() 
			if d > worst[i]:
				worst[i] = d
				when[i] = t
		var b1: Array[Basis] = [w.hull.global_basis, w.rider.global_basis]
		for i in 2:
			rot[i] = maxf(rot[i], rad_to_deg(Quaternion(b0[i].orthonormalized()).angle_to(Quaternion(b1[i].orthonormalized()))))
		if verbose:
			print("%s %.2f etat=%s tete=%.2v bassin=%.2v nez=%.2v pitch=%.2f vf=%.1f eau=%.2f" % [c[0], t, w.state_name(), p2[0] - w.pos, p2[1] - w.pos, p2[2] - w.pos, w.pitch, w.vf, w.water_h])
		if shots and int(round(t / DT)) % 9 == 1:
			await _shot("%s_%03d" % [c[0], int(round(t * 100.0))])
		p0 = p1
		p1 = p2
		b0 = b1
		if not fell and t > 2.0:
			break
		t += DT
		var us := Time.get_ticks_usec()
		_frame()
		ms = maxf(ms, (Time.get_ticks_usec() - us) / 1000.0)
		if m.resets != res0:
			break
		p2 = _points()
	var bad: bool = rot[0] > MAX_ROT or rot[1] > MAX_ROT
	var s := ""
	for i in 5:
		s += " %s=%.2f(%.2fs)" % [names[i], worst[i], when[i]]
		bad = bad or worst[i] > MAX_JUMP
	if bad:
		_ko += 1
	print("%s %-13s chute=%s duree=%.1fs%s rot_planche=%.0f rot_rider=%.0f image_max=%.1fms" % ["FAIL" if bad else "OK  ", c[0], fell, t, s, rot[0], rot[1], ms])

# --- Captures : ciel uni, eau plate translucide, caméra fixe de côté --------------------------
var _cam: Camera3D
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
	add_child(sun)
	var sea := MeshInstance3D.new()
	sea.name = "Mer"
	var pm := PlaneMesh.new()
	pm.size = Vector2(300.0, 300.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.32, 0.42, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.material = mat
	sea.mesh = pm
	add_child(sea)
	_cam = Camera3D.new()
	_cam.fov = 45.0
	add_child(_cam)

func _shot(n: String) -> void:
	(get_node("Mer") as Node3D).position = Vector3(w.pos.x, w.water_h, w.pos.z)
	var c := w.pos + Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * 0.5
	_cam.global_position = c + Vector3(5.5, 3.2, 8.0)
	_cam.look_at(c + Vector3(0.0, 0.6, 0.0))
	_cam.current = true
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://shots/crash")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_jpg(dir.path_join(n + ".jpg"))
