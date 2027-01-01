extends Node
## Banc de douceur (remi 1er janv. : « ça vibrote ») : enregistre image par image ce que l'oeil voit
## bouger (planche, gréement, corps, caméra, mot SHEET OUT) pendant un bord lancé, sans carte.
##   godot --headless --path . res://tools/smooth_bench.tscn -- out=/tmp/a.csv
## Options : vent=25, vue=4 (0 poursuite, 1 rapprochée, 4 POV), duree=20, bord=1|-1, cap=105, wing, foil
##   reel   images irrégulières comme sur un vrai PC (55 images/s, ±15 %, un hoquet de temps en temps)
##          et horloge réelle décalée de ±2 ms par rapport au pas du jeu
## Le fichier se lit avec tools/smooth_bench.py (amplitude par bande : lent < 1,5 Hz, vibration > 3 Hz).

const Tuning := preload("res://scripts/core/tuning.gd")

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
var _kts := 25.0
var _view := 4
var _dur := 20.0
var _side := 1.0
var _twa := 105.0
var _real := false
var _wing := false
var _foil := false
var _out := "/tmp/smooth.csv"
var _rng := RandomNumberGenerator.new()
var _clock_us := 1000000   # fausse horloge réelle du rider (µs)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vent="):
			_kts = float(a.substr(5))
		elif a.begins_with("vue="):
			_view = int(a.substr(4))
		elif a.begins_with("duree="):
			_dur = float(a.substr(6))
		elif a.begins_with("bord="):
			_side = signf(float(a.substr(5)))
		elif a.begins_with("cap="):
			_twa = float(a.substr(4))
		elif a.begins_with("out="):
			_out = a.substr(4)
		elif a == "reel":
			_real = true
		elif a == "wing":
			_wing = true
		elif a == "foil":
			_foil = true
	_build()
	for i in 5:
		await get_tree().process_frame
	_run()
	get_tree().quit()

func _build() -> void:
	seed(7)
	_rng.seed = 11
	Settings.wind_kts = _kts
	Settings.board_model = "foil" if _foil else "slalom"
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

## Pas de temps de l'image : régulier, ou irrégulier comme en vrai.
func _next_dt() -> float:
	if not _real:
		return 1.0 / 60.0
	var dt := (1.0 / 55.0) * (1.0 + _rng.randf_range(-0.15, 0.15))
	if _rng.randf() < 0.012:
		dt += _rng.randf_range(0.012, 0.03)   # hoquet : une image longue
	return dt

func _frame() -> float:
	var dt := _next_dt()
	m.time_s += dt
	# horloge réelle vue par le rider : celle du jeu, décalée de ±2 ms en mode « reel »
	var real_dt := dt + (_rng.randf_range(-0.002, 0.002) if _real else 0.0)
	_clock_us += int(real_dt * 1e6)
	if "_sm_us" in w.rider:
		w.rider._sm_us = Time.get_ticks_usec() - int(real_dt * 1e6)
	w.tick(dt)
	m.camera.follow(dt)
	return dt

func _yaw(twa_deg: float) -> float:
	var wd: Vector2 = m.wind.at(w.pos.x, w.pos.z)
	return atan2(-wd.x, -wd.y) + PI + deg_to_rad(twa_deg)

func _hold(twa_deg: float) -> void:
	var e := wrapf(deg_to_rad(twa_deg) - w.twa, -PI, PI)
	fi.s["gauche"] = clampf(e * 2.0, 0.0, 1.0)
	fi.s["droite"] = clampf(-e * 2.0, 0.0, 1.0)
	if _wing and not w.wing_ctl.get("fly"):
		fi.s["border"] = 1.0
		return
	fi.s["border"] = 1.0 if w.sheet < 0.72 else 0.0
	fi.s["deborder"] = 1.0 if w.sheet > 0.78 else 0.0

func _bone(n: String) -> Vector3:
	var r = w.rider
	if not ("_g" in r) or not r._idx.has(n):
		return Vector3.ZERO
	var g: Transform3D = r._g[r._idx[n]]
	return w.global_transform.affine_inverse() * (r.global_transform * g.origin)

func _px(p: Vector3) -> Vector2:
	var cam := m.camera
	var l := cam.global_transform.affine_inverse() * p
	var d := maxf(-l.z, 0.01)
	var k := tan(deg_to_rad(cam.fov) * 0.5)
	# pixels d'une image de 1080 lignes
	return Vector2(960.0 + 540.0 * l.x / (d * k), 540.0 - 540.0 * l.y / (d * k))

func _run() -> void:
	m.time_s = 20.0
	var twa := _twa * _side
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(twa)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = _side
	m.camera.mode = _view
	m.camera.reset()
	for i in 90:
		_frame()
	var t := 0.0
	while t < 20.0:
		_hold(twa)
		if _wing and w.sheet > 0.8 and int(t * 60.0) % 33 == 0 and not w.wing_ctl.get("fly"):
			fi.tap["pomper"] = true
		t += _frame()
	var f := FileAccess.open(_out, FileAccess.WRITE)
	var cols := ["t", "dt", "nds", "etat", "pl_tang", "pl_roul", "pl_y", "gr_x", "gr_y", "gr_z", "gr_h",
		"bassin_x", "bassin_y", "bassin_z", "tete_x", "tete_y", "tete_z", "genou_av_y", "genou_ar_y", "genou_av_x",
		"main_x", "main_y", "main_z", "cam_x", "cam_y", "cam_z", "cam_lacet", "cam_tang", "cam_roul", "fov",
		"hor_px", "mot_x", "mot_y", "cata", "cata_pre", "wb_y", "eau"]
	f.store_line(",".join(cols))
	t = 0.0
	var falls := 0
	while t < _dur:
		_hold(twa)
		var dt := _frame()
		t += dt
		if w.state != Windsurfer.S.SAILING:
			falls += 1
		var hb: Vector3 = w.hull.transform.basis.get_euler()
		var rb: Vector3 = w.rig.transform.basis.get_euler() if w.rig != null else Vector3.ZERO
		var inv := w.global_transform.affine_inverse()
		var cam := m.camera
		var cl := inv * cam.global_position
		var ce := (Basis(Vector3.UP, -w.yaw) * cam.global_basis).get_euler()
		var hd: Dictionary = w.hud_data()
		var sp := _px(hd["cata_wb"])
		# hauteur de l'horizon à l'image, au centre (px sur 1080) : ce que l'oeil voit trembler
		var fw := -cam.global_basis.z
		var hz := _px(cam.global_position + Vector3(fw.x, 0.0, fw.z).normalized() * 5000.0)
		var hip := _bone("Hips")
		var head := _bone("Head")
		var k0 := _bone("LeftLeg")
		var k1 := _bone("RightLeg")
		var hand := _bone("LeftHand")
		var wbl: Vector3 = inv * (hd["cata_wb"] as Vector3)
		var row := [t, dt, w.vh.length() * 1.94384, w.state_name(), rad_to_deg(hb.x), rad_to_deg(hb.z), w.hull.transform.origin.y * 100.0,
			rad_to_deg(rb.x), rad_to_deg(rb.y), rad_to_deg(rb.z), (w.rig.transform.origin.y if w.rig != null else 0.0) * 100.0,
			hip.x * 100.0, hip.y * 100.0, hip.z * 100.0, head.x * 100.0, head.y * 100.0, head.z * 100.0, k0.y * 100.0, k1.y * 100.0, k0.x * 100.0,
			hand.x * 100.0, hand.y * 100.0, hand.z * 100.0, cl.x * 100.0, cl.y * 100.0, cl.z * 100.0, rad_to_deg(ce.y), rad_to_deg(ce.x), rad_to_deg(ce.z), cam.fov,
			hz.y, sp.x, sp.y, hd["cata"], hd["cata_pre"], wbl.y * 100.0, w.water_h * 100.0]
		var s := PackedStringArray()
		for v in row:
			s.append(str(v) if v is String else "%.5f" % float(v))
		f.store_line(",".join(s))
	f.close()
	print("ecrit ", _out, " | images hors navigation : ", falls, " | vitesse finale ", "%.1f" % (w.vh.length() * 1.94384), " nds")
