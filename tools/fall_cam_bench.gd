extends "res://tools/crash_test.gd"
## Banc de la caméra pendant une chute (sans carte, headless, environ 30 s) :
##   godot --headless --path . res://tools/fall_cam_bench.tscn
##   options après « -- » : log (une ligne tous les 0,1 s), vues=0,1,4
## Chaque chute est jouée jusqu'au fondu ; on mesure où la planche se trouve dans l'image :
##   ecart_h  angle horizontal entre le centre de l'image et la planche (degrés, le pire)
##   fin      le même angle juste avant le fondu
##   pano     vitesse de rotation la plus forte de la caméra (degrés/s)
##   hors     part du temps où la planche est hors de l'image (16/9)

## nom, cause, vitesse (m/s), virage (rad/s), wingfoil, saut raté (lacet en l'air, deg)
const FALLS := [
	["catapulte", "catapult", 12.0, 0.0, false, 0.0],
	["devent", "back", 9.0, 0.0, false, 0.0],
	["virage", "normal", 9.0, 0.9, false, 0.0],
	["virage_inverse", "normal", 9.0, -0.9, false, 0.0],
	["lente", "normal", 3.0, 0.3, false, 0.0],
	["choc", "choc", 11.0, 0.0, false, 0.0],
	["saut_70", "", 10.0, 0.0, false, 70.0],
	["saut_-110", "", 11.0, 0.0, false, -110.0],
	["saut_180", "", 11.0, 0.0, false, 180.0],
	["wing", "back", 7.0, 0.0, true, 0.0],
]

func _ready() -> void:
	var views := [0, 1]
	var verbose := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vues="):
			views = Array(a.substr(5).split(",")).map(func(x: String) -> int: return int(x))
		elif a == "log":
			verbose = true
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
	for i in 3:
		await get_tree().process_frame
	for v: int in views:
		m.camera.mode = v
		print("--- vue %d" % v)
		for side: float in [80.0, -80.0]:
			for c in FALLS:
				seed(7)
				_fall_view(c, side, verbose)
	get_tree().quit()

## Position de la planche dans l'image : angle horizontal et vertical depuis le centre (degrés).
func _board_deg() -> Vector2:
	var q: Vector3 = m.camera.global_transform.affine_inverse() * (w.global_position + Vector3(0.0, 0.2, 0.0))
	return Vector2(rad_to_deg(atan2(q.x, -q.z)), rad_to_deg(atan2(q.y, Vector2(q.x, q.z).length())))

func _fall_view(c: Array, twa: float, verbose: bool) -> void:
	w.set_wing(c[4])
	var wd: Vector2 = m.wind.at(0.0, 0.0)
	w.respawn({"pos": Vector3.ZERO, "yaw": atan2(-wd.x, -wd.y) + deg_to_rad(twa)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.planing = 1.0
	m.camera.reset()
	var v: float = c[2]
	for i in 90:
		w.yaw_rate = c[3]
		w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * v
		w.vf = v
		_frame()
	var spin: float = c[5]
	if spin != 0.0:
		w._take_off()
		w.vy = 2.5
		w.pos.y += 1.4
		var n := 0
		while w.state == Windsurfer.S.AIR and n < 200:
			n += 1
			w.air_spin = deg_to_rad(spin) * minf(float(n) / 50.0, 1.0)
			w.air_spin_rate = signf(spin) * 2.5
			if n > 45:
				w.vy = minf(w.vy, -3.5)
			_frame()
	elif c[1] == "choc":
		w._violent_hit(v, "test", true, 0.0)
	elif c[4]:
		w.wing_ctl.call("_crash", c[1], "test")
	else:
		w._fall(c[1], "test")
	var fell := w.state == Windsurfer.S.FALL
	if not fell:
		print("%-15s bord=%+d réception réussie, pas de chute" % [c[0], int(signf(twa))])
		return
	var yaw0 := w.yaw
	var res0 := m.resets
	var d0 := _board_deg()
	var last := d0
	var worst := 0.0
	var pan := 0.0
	var out := 0
	var n2 := 0
	var turn := 0.0
	var q0 := m.camera.global_basis.get_rotation_quaternion()
	while n2 < 480:
		_frame()
		if m.resets != res0:
			break
		n2 += 1
		var d := _board_deg()
		var q1 := m.camera.global_basis.get_rotation_quaternion()
		pan = maxf(pan, rad_to_deg(q0.angle_to(q1)) / DT)
		q0 = q1
		worst = maxf(worst, absf(d.x))
		turn = maxf(turn, absf(wrapf(w.yaw - yaw0, -PI, PI)))
		var hv := deg_to_rad(m.camera.fov * 0.5)
		if absf(d.x) > rad_to_deg(atan(tan(hv) * 16.0 / 9.0)) or absf(d.y) > rad_to_deg(hv):
			out += 1
		last = d
		if verbose and n2 % 6 == 1:
			print("   %.1fs h=%.0f v=%.0f cap=%.0f vit=%.1f dist=%.1f" % [n2 * DT, d.x, d.y, rad_to_deg(wrapf(w.yaw - yaw0, -PI, PI)), w.vh.length(), m.camera.global_position.distance_to(w.global_position)])
	print("%-15s bord=%+d chute=%s depart=%.0f ecart_h=%.0f fin=%.0f/%.0f pano=%.0f hors=%d%% cap_planche=%.0f duree=%.1fs" % [c[0], int(signf(twa)), fell, d0.x, worst, last.x, last.y, pan, int(100.0 * out / maxi(n2, 1)), rad_to_deg(turn), n2 * DT])
