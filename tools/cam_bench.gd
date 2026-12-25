extends Node
## Banc des trois vues du jeu, sans charger la carte (moins d'une minute) :
##   godot --headless --path . res://tools/cam_bench.tscn --          mesures seules
##   xvfb-run godot --path . res://tools/cam_bench.tscn -- shots      + images dans shots/cam/ (vraie mer, vrai ciel)
## Options : wing, vues=0,1,4, vent=25, jeu=mine|conseil (défaut : les deux)
##   photos=lance,saut,arret  allures à capturer (défaut : lance), tribord seulement si « tri »
##   essai=dist:4.2,fov:60  essaie ces valeurs par-dessus le conseil, sans rien enregistrer
## Mesures, bâbord et tribord :
##   fov      champ vertical (degrés)              rider  hauteur du rider (% de l'image)
##   tete_mat haut du mât (% depuis le haut, négatif = coupé)
##   horizon  hauteur de l'horizon (% depuis le haut)   gite  inclinaison de l'horizon (degrés)
##   toile    part de l'image cachée par la voile  route  part de la route devant (±20°, 15 à 120 m) visible
##   axe      part de l'eau droit devant (±6°) visible
##   eau      défilement de l'eau, moitié basse (hauteurs d'image par seconde)

const Tuning := preload("res://scripts/core/tuning.gd")
const DT := 1.0 / 60.0
const NAMES := {0: "poursuite", 1: "rapprochee", 4: "pov"}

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
	var ocean: Ocean
	var sky: SkyEnv
	func fall_fade(change: Callable) -> void:
		change.call()
		camera.reset()

class FakeIn:
	var pad := -1
	var s := {}
	var tap := {}
	func strength(a: String) -> float:
		return float(s.get(a, 0.0))
	func held(a: String) -> bool:
		return strength(a) > 0.05
	func tapped(a: String) -> bool:
		var r: bool = tap.get(a, false)
		tap[a] = false
		return r

var m: FakeMain
var w: Windsurfer
var fi := FakeIn.new()
var _shots := false
var _wing := false
var _kts := 25.0
var _try := {}
var _photos := ["lance"]
var _tri := false

func _ready() -> void:
	var views := [0, 1, 4]
	var sets := ["mine", "conseil"]
	for a in OS.get_cmdline_user_args():
		if a == "shots":
			_shots = true
		elif a == "wing":
			_wing = true
		elif a.begins_with("vues="):
			views = Array(a.substr(5).split(",")).map(func(x: String) -> int: return int(x))
		elif a.begins_with("vent="):
			_kts = float(a.substr(5))
		elif a.begins_with("essai="):
			for p: String in a.substr(6).split(","):
				_try[p.get_slice(":", 0)] = float(p.get_slice(":", 1))
		elif a.begins_with("photos="):
			_photos = Array(a.substr(7).split(","))
		elif a == "tri":
			_tri = true
		elif a.begins_with("jeu="):
			sets = [a.substr(4)]
	_build()
	for i in 5:
		await get_tree().process_frame
	print("%-11s %-8s %-8s %-3s %5s %5s %6s %8s %7s %6s %6s %6s %6s %6s" % ["vue", "jeu", "allure", "bord", "nds", "fov", "rider", "tete_mat", "horizon", "gite", "toile", "route", "axe", "eau"])
	for v: int in views:
		for st: String in sets:
			if st == "conseil" and not _use_preset(v):
				continue
			for side: float in ([1.0] if _tri else [1.0, -1.0]):
				await _run(v, st, side)
			if st == "conseil":
				Tuning.cam_back(v)
	get_tree().quit()

func _use_preset(v: int) -> bool:
	var ok := Tuning.cam_advise(v)
	for k: String in _try:
		Tuning.set_cam(v, k, _try[k])
	return ok

func _build() -> void:
	seed(7)
	Settings.wind_kts = _kts
	Settings.board_model = "slalom"
	Settings.sail_m2 = 6.6
	m = FakeMain.new()
	add_child(m)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.6)
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	w.inp = fi
	if _wing:
		w.set_wing(true)
	m.camera = CameraRig.new()
	m.camera.player = w
	m.camera.waves = m.waves
	m.camera.main = m
	m.add_child(m.camera)
	m.camera.current = true
	Tuning.ensure()
	Tuning.edit_wing = _wing
	if _shots:
		m.sky = SkyEnv.new()
		m.add_child(m.sky)
		m.sky.build()
		m.sky.apply_weather(0.35, 0.0, 0.0)
		# fond plat à 30 m : la mer du jeu sans le relief
		var t := Terrain.new()
		var img := Image.create(4, 4, false, Image.FORMAT_RGBAF)
		img.fill(Color(-30.0, 3000.0, 0.0, 1.0))
		t.depth_tex = ImageTexture.create_from_image(img)
		m.ocean = Ocean.new()
		m.add_child(m.ocean)
		m.ocean.setup(m.waves, t, m.wind)

func _frame() -> void:
	m.time_s += DT
	w.rider._sm_us = Time.get_ticks_usec() - int(DT * 1e6)
	w.tick(DT)
	m.camera.follow(DT)

func _yaw(twa_deg: float) -> float:
	var wd: Vector2 = m.wind.at(w.pos.x, w.pos.z)
	return atan2(-wd.x, -wd.y) + PI + deg_to_rad(twa_deg)

## Tient le cap et une écoute raisonnable, comme un joueur.
func _hold(twa_deg: float) -> void:
	var e := wrapf(deg_to_rad(twa_deg) - w.twa, -PI, PI)
	fi.s["gauche"] = clampf(e * 2.0, 0.0, 1.0)
	fi.s["droite"] = clampf(-e * 2.0, 0.0, 1.0)
	if _wing and not w.wing_ctl.get("fly"):
		fi.s["border"] = 1.0
		return
	fi.s["border"] = 1.0 if w.sheet < 0.72 else 0.0
	fi.s["deborder"] = 1.0 if w.sheet > 0.78 else 0.0

func _run(v: int, st: String, side: float) -> void:
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	fi.tap.clear()
	var twa := 105.0 * side
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(twa)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	m.camera.mode = v
	m.camera.reset()
	for i in 90:
		_frame()
	await _report(v, st, "arret", side)
	for i in 60 * 22:
		_hold(twa)
		if _wing and w.sheet > 0.8 and i % 33 == 0 and not w.wing_ctl.get("fly"):
			fi.tap["pomper"] = true
		_frame()
	await _report(v, st, "lance", side)
	if w.state != Windsurfer.S.SAILING:
		return
	if side > 0.0 and not _wing:
		w._take_off()
		w.vy = 5.0
		for i in 34:
			_frame()
		await _report(v, st, "saut", side)

## Point du monde -> image (0..1), z > 0 = devant la caméra.
func _px(p: Vector3) -> Vector3:
	var cam := m.camera
	var l := cam.global_transform.affine_inverse() * p
	var d := maxf(-l.z, 0.01)
	var k := tan(deg_to_rad(cam.fov) * 0.5)
	return Vector3(0.5 + 0.5 * l.x / (d * k * 16.0 / 9.0), 0.5 - 0.5 * l.y / (d * k), -l.z)

func _ray(u: float, v: float) -> Vector3:
	var cam := m.camera
	var k := tan(deg_to_rad(cam.fov) * 0.5)
	return (cam.global_basis * Vector3((u - 0.5) * 2.0 * k * 16.0 / 9.0, (0.5 - v) * 2.0 * k, -1.0)).normalized()

func _in(p: Vector3) -> bool:
	return p.z > 0.0 and p.x > 0.0 and p.x < 1.0 and p.y > 0.0 and p.y < 1.0

func _hid(o: Vector3, d: Vector3, tri: PackedVector3Array) -> bool:
	if tri.size() != 3:
		return false
	if Geometry3D.ray_intersects_triangle(o, d, tri[0], tri[1], tri[2]) != null:
		return true
	# mât et fourreau : environ 20 cm de large, juste devant la toile
	var q := Geometry3D.get_closest_points_between_segments(o, o + d * 30.0, tri[0], tri[1])
	return q[0].distance_to(q[1]) < 0.1

func _report(v: int, st: String, al: String, side: float) -> void:
	var cam := m.camera
	var o := cam.global_position
	var fwd := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	var tri := PackedVector3Array()
	if w.rig != null and w.rig.visible:
		tri = w.rig.sail_tri()
	var head := _px(w.rider.head_global() + Vector3(0, 0.12, 0))
	var feet := _px(w.global_position)
	var mast := _px(tri[1]).y * 100.0 if tri.size() == 3 else NAN
	var gite := rad_to_deg(asin(clampf(cam.global_basis.x.y, -1.0, 1.0)))
	var hz := _px(o + Vector3(-cam.global_basis.z.x, 0.0, -cam.global_basis.z.z).normalized() * 5000.0)
	# part de l'image cachée par la voile
	var n := 0
	var nh := 0
	for i in 32:
		for j in 18:
			n += 1
			if _hid(o, _ray((i + 0.5) / 32.0, (j + 0.5) / 18.0), tri):
				nh += 1
	# route : points sur l'eau devant la planche, dans l'image et pas derrière la voile
	var r := 0
	var rs := 0
	for a in range(-20, 21, 4):
		for d: float in [15.0, 25.0, 40.0, 70.0, 120.0]:
			var p := w.global_position + fwd.rotated(Vector3.UP, deg_to_rad(a)) * d
			p.y = 0.3
			r += 1
			if _in(_px(p)) and not _hid(o, (p - o).normalized(), tri):
				rs += 1
	var ax := 0
	for a in range(-6, 7):
		var p := w.global_position + fwd.rotated(Vector3.UP, deg_to_rad(a)) * 60.0
		p.y = 0.3
		if _in(_px(p)) and not _hid(o, (p - o).normalized(), tri):
			ax += 1
	# défilement de l'eau dans la moitié basse
	var sum := 0.0
	var ns := 0
	for i in 16:
		for j in 8:
			var dir := _ray((i + 0.5) / 16.0, 0.5 + (j + 0.5) / 16.0)
			if dir.y > -0.002:
				continue
			var p := o + dir * ((o.y - w.water_h) / -dir.y)
			if p.distance_to(o) > 400.0:
				continue
			var a := _px(p)
			var b := _px(p - w.vh * 0.01)
			if b.z > 0.02:
				sum += Vector2((b.x - a.x) * 16.0 / 9.0, b.y - a.y).length() / 0.01
				ns += 1
	print("%-11s %-8s %-8s %-3s %5.1f %5.1f %5.0f%% %7.0f%% %6.0f%% %6.1f %5.0f%% %5.0f%% %5.0f%% %6.2f" % [NAMES[v], st, al if w.state != Windsurfer.S.FALL else "CHUTE", "tri" if side > 0.0 else "bab",
		w.vh.length() * 1.94384, cam.fov, (feet.y - head.y) * 100.0 if v != 4 else 0.0, mast, hz.y * 100.0, gite, 100.0 * nh / n, 100.0 * rs / r, 100.0 * ax / 13.0, sum / maxf(ns, 1.0)])
	if _shots and al in _photos:
		await _shot("%s_%s_%s_%s%s" % [NAMES[v], al, "tri" if side > 0.0 else "bab", st, "_wing" if _wing else ""])

func _shot(n: String) -> void:
	m.ocean.tick(m.camera.global_position, m.time_s, -m.sky.sun_dir())
	m.ocean.update_rig_reflect(w, m.sky)
	for i in 2:
		await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://shots/cam")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
