class_name Windsurfer
extends Node3D
## Physique de la planche à voile.
## - Voile : portance et traînée selon l'angle d'incidence sur le vent apparent (bordé = angle de voile).
## - Planche : traînée de carène forte en archimède, faible au planing (déjauge vers 9 nds de vitesse
##   propre, plein planing 11-14 nds), aileron qui annule la dérive avec la vitesse.
## - Planchiste : rappel qui suit la force de la voile avec retard ; trop de force d'un coup =
##   catapulte, chute de force alors qu'on est en rappel = dévent (chute en arrière).
## - Manœuvres : virement (lent, par le lit du vent), empannage (carve + changement de voile dans
##   une fenêtre : plus on va vite, plus il faut changer tôt ; trop tard = catapulte).
## - Sauts : appel (Espace) amplifié par la face des vagues, rotation en l'air, backflip.

signal notify(text: String, kind: String)
signal sound(name: String)
signal died(reason: String)

enum S { SAILING, TACK, JIBE, AIR, FALL, WATER, WATERSTART }

const MASS := 92.0
const SAIL_EFF := 0.78
const RHO := 1.225
const K_DISP := 12.0
const LIN_DRAG := 16.0
const G := 9.81
const MS_TO_KTS := 1.0 / 0.514444

# --- Matériel (recalculé depuis Settings) ---
var area := 7.8
var cl_max := 1.45
var alpha_stall := 0.40
var cd0 := 0.06
var fin_k := 1.0
var mf := 0.5
var plane_on := 4.7
var sail_pow := 1.0
var _board_key := ""
var k_plane := 2.7
var _fin_built := -1.0
# --- États secondaires ---
var power := 0.0
var power_idx := 0.0
var spinout_t := 0.0
var chatter := 0.0
var pitch_v := 0.0
var rig_clear := 0.0
var ws_pull := 0.0
var _hint_cd := 0.0
var _prev_nose := 0.0

var main: Node
var hull: Node3D
var board: Node3D
var rig: SailRig
var rider: Rider
var spray: GPUParticles3D
var splash_fx: SplashFx
var wake: Wake

var state := S.SAILING
var pos := Vector3.ZERO
var vh := Vector3.ZERO
var vy := 0.0
var yaw := 0.0
var yaw_rate := 0.0
var pitch := 0.0
var roll := 0.0
var air_pitch_rate := 0.0
var sheet := 0.55
var sheet_angle := 0.8
var side := 1.0
var lean := 0.0
var force_ratio := 0.0
var planing := 0.0
var hooked := false
var in_straps := 0.0
var stamina := 1.0
var flutter := 0.0
var camber := 0.6
var vf := 0.0
var twa := 0.0
var awa := 0.0
var true_wind := Vector3.ZERO
var app_wind := Vector3.ZERO
var sail_force := Vector3.ZERO
var gust := 1.0
var steer := 0.0
var water_h := 0.0
var on_water := true

var pump_cd := 0.0
var pump_anim := 0.0
var jump_charge := 0.0
var air_back := 0.0
var air_spin := 0.0        # hélico : rotation à plat en l'air (visuelle, la trajectoire ne change pas)
var air_spin_rate := 0.0
# catapulte : le planchiste vole devant la planche selon sa vitesse (repère de la planche)
var fly_off := Vector3.ZERO
var fly_v := Vector3.ZERO
var _fly_landed := true
# jeu : combo de figures, points gagnés, records
var combo := 1
var combo_t := 0.0
var points_pop := 0
var _speed_record_kts := 20.0
var _gust_cd := 0.0
var _safe_hist: Array = []
var _safe_t := 0.0
var _sa_vis := 0.8
var _chop_p := 0.0         # tangage visuel du clapot à grande vitesse
var _hang_back := 0.0       # planchiste couché en arrière avec la vitesse
var air_time := 0.0
var air_rot := 0.0
var air_start_y := 0.0
var max_height := 0.0
var over_t := 0.0
var under_t := 0.0
var back_t := 0.0
var beach_t := 0.0
var out_t := 0.0
var fall_kind := ""
var fall_t := 0.0
var man_t := 0.0
var tack_from := 0.0
var tack_d := 0.0
var jibe_side := 1.0
var jibe_flipped := false
var jibe_min_plane := 1.0
var jibe_phi := 0.0
var win_min := 0.0
var win_max := 0.0
var flip_anim := 0.0
var flip_from_side := 1.0
var score := 0
var max_speed := 0.0
var _plane_msg_cd := 0.0
var _vis_side := 1.0
var _rig_tilt := 0.2
var _last_ws := Vector4.ZERO
var _prev_surface := 0.0

func setup(p_main: Node) -> void:
	main = p_main
	hull = Node3D.new()
	add_child(hull)
	rig = SailRig.new()
	hull.add_child(rig)
	rider = Rider.new()
	hull.add_child(rider)
	apply_gear()
	_build_particles()

## Relit le matériel dans Settings : effets physiques et reconstruction visuelle.
func apply_gear() -> void:
	area = Settings.sail_m2
	var o: float = Settings.outhaul
	fin_k = Settings.fin_cm / 44.0
	mf = Settings.mast_foot
	# bordure molle = profil creux : plus de portance max, plus de traînée, décroche plus tard
	cl_max = lerpf(1.62, 1.28, o)
	alpha_stall = lerpf(0.46, 0.35, o)
	cd0 = lerpf(0.10, 0.05, o)
	# grand aileron et pied de mât reculé : la planche déjauge plus tôt
	var bs: Dictionary = Gear.board_specs(Settings.board_model)
	var ss: Dictionary = SailRig.sail_specs(Settings.sail_model)
	plane_on = (4.7 - (fin_k - 1.0) * 0.9 + (mf - 0.5) * 0.6) * float(bs.get("plane_on_mult", 1.0))
	# grand aileron et pied de mât avancé : plus de surface mouillée au planing
	k_plane = 2.7 * (1.0 + (fin_k - 1.0) * 0.35) * (1.0 + (mf - 0.5) * 0.12)
	# matériel pro : moins de traînée au planing, vitesse de pointe un peu plus haute
	var top := float(bs.get("speed_mult", 1.0)) * float(ss.get("top_speed_mult", 1.0))
	k_plane *= float(bs.get("drag_mult", 1.0)) / top
	sail_pow = float(ss.get("power_mult", 1.0))
	var key := "%s|%s" % [Settings.fin_cm, Settings.board_model]
	if key != _board_key:
		if board:
			board.queue_free()
		board = Gear.build_board(Color(1.0, 0.42, 0.18), Settings.fin_cm, Settings.board_model)
		hull.add_child(board)
		hull.move_child(board, 0)
		_board_key = key
	rig.configure(area, o, Settings.sail_model)

func _ws_k() -> float:
	var dur := clampf(2.2 - (ws_pull - 160.0) / 400.0, 0.8, 2.2)
	return clampf(man_t / dur, 0.0, 1.0)

func mast_foot_pos() -> Vector3:
	return Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, mf)

func _coeffs(alpha: float) -> Vector2:
	if alpha <= 0.0:
		return Vector2(0.0, 0.05)
	var cl := alpha / alpha_stall * cl_max if alpha < alpha_stall else maxf(cl_max - (alpha - alpha_stall) * 1.05, 0.3)
	var cd := cd0 + 1.1 * pow(sin(alpha), 2.0)
	return Vector2(cl, cd)

func _capacity(hk: bool, straps: float, speed: float) -> float:
	# force de voile tenable : ~40 % du poids bras tendus, ~75 % crocheté et calé dans les straps
	var cap := (450.0 + (300.0 if hk else 0.0) + 120.0 * straps) * (1.0 + (mf - 0.5) * 0.25)
	# grand aileron à haute vitesse : la planche « vole » sur son aileron, moins de contrôle
	cap *= 1.0 - clampf((speed - 10.0) / 8.0, 0.0, 1.0) * maxf(fin_k - 0.9, 0.0) * 0.6
	return cap

## Estimations au travers (TWA 100°) pour l'écran de réglage, avec le vent moyen actuel.
func estimate() -> Dictionary:
	apply_gear()
	var plane_min := 40.0
	for wk in range(6, 36):
		var r := _sim_reach(float(wk) * Settings.KTS)
		if r.y > 0.9:
			plane_min = float(wk)
			break
	var cur := _sim_reach(Settings.wind_ms())
	var cap := _capacity(true, 1.0, cur.x)
	var full := cur.z / cap
	var pw := clampf((full - 0.75) / 0.35, -1.0, 1.0)
	return {
		"plane_min_kts": plane_min,
		"top_speed_kts": cur.x * MS_TO_KTS,
		"control": clampf(1.0 - (full - 0.9) * 1.6, 0.0, 1.0),
		"power": pw,
		"power_label": _power_label(pw),
		"upwind": clampf(0.2 + 0.45 * (fin_k - 0.75) / 0.35 + 0.2 * mf + 0.15 * (1.0 - Settings.outhaul), 0.0, 1.0),
		"early_planing": clampf(1.0 - (plane_min - 9.0) / 12.0, 0.0, 1.0),
	}

## Simulation 1D au travers : renvoie (vitesse finale m/s, planing, force max bordée).
func _sim_reach(wind_ms: float) -> Vector3:
	var v := 1.0
	var pl := 0.0
	var fmax := 0.0
	var twa_r := deg_to_rad(100.0)
	for i in 500:
		# repère planche : avant = -y ; vent apparent = vent réel - vitesse planche
		var aw := Vector2(-wind_ms * sin(twa_r), wind_ms * cos(twa_r) + v)
		var va := aw.length()
		var awa_r := atan2(absf(aw.x), aw.y)
		var q := 0.5 * RHO * area * SAIL_EFF * va * va
		var c := _coeffs(alpha_stall * 0.85)
		fmax = maxf(fmax, q * c.length())
		var cap := _capacity(true, pl, v)
		# on choque juste assez pour rester dans la capacité du planchiste
		var scale := minf(1.0, cap * 0.95 / maxf(q * c.length(), 1.0))
		var drive := q * (c.x * sin(awa_r) - c.y * cos(awa_r)) * scale
		var kp := lerpf(K_DISP, k_plane, pl)
		v += (drive - kp * v * v - LIN_DRAG * v) / MASS * 0.05
		v = maxf(v, 0.0)
		if v > plane_on and drive > 120.0:
			pl = minf(pl + 0.07, 1.0)
		elif v < plane_on - 0.8:
			pl = maxf(pl - 0.12, 0.0)
	return Vector3(v, pl, fmax)

func _power_label(p: float) -> String:
	if p < -0.45:
		return "Sous-toilé"
	if p > 0.5:
		return "Sur-toilé"
	return "Bien toilé"

func _build_particles() -> void:
	var tex := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 0.9))
	gr.set_color(1, Color(1, 1, 1, 0.0))
	tex.gradient = gr
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.albedo_texture = tex
	dm.albedo_color = Color(0.9, 0.94, 0.96, 0.55)
	dm.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	quad.material = dm

	spray = GPUParticles3D.new()
	spray.amount = 260
	spray.lifetime = 0.9
	spray.local_coords = false
	spray.draw_pass_1 = quad
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(-1, 0.8, 0.4)
	pm.spread = 22.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 6.5
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.3
	pm.scale_max = 1.1
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.6))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1, 0.2))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.05, 0.02, 0.35)
	spray.process_material = pm
	spray.position = Vector3(0, 0.05, -0.1)
	hull.add_child(spray)

	splash_fx = SplashFx.new()
	add_child(splash_fx)

	wake = Wake.new()
	wake.top_level = true
	add_child(wake)

func respawn(spawn: Dictionary) -> void:
	pos = spawn.get("pos", Vector3.ZERO)
	yaw = spawn.get("yaw", 0.0)
	vh = Vector3.ZERO
	vy = 0.0
	yaw_rate = 0.0
	pitch = 0.0
	roll = 0.0
	state = S.SAILING
	sheet = 0.15
	lean = 0.0
	planing = 0.0
	hooked = false
	in_straps = 0.0
	stamina = 1.0
	beach_t = 0.0
	out_t = 0.0
	over_t = 0.0
	under_t = 0.0
	back_t = 0.0
	var w: Vector2 = main.wind.at(pos.x, pos.z)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var from_t := -Vector3(w.x, 0, w.y).normalized()
	twa = atan2(from_t.dot(right), from_t.dot(fwd))
	side = 1.0 if twa >= 0.0 else -1.0
	_vis_side = side
	vh = fwd * 2.0
	pos.y = main.waves.sample(pos.x, pos.z, main.time_s).x
	if wake:
		wake.clear()
	rider.set_fall("", 0.0)

# ---------------------------------------------------------------------------

func tick(dt: float) -> void:
	var n := 1 if dt <= 1.0 / 55.0 else 2
	for i in n:
		_step(dt / n)
	_update_visuals(dt)

func _step(dt: float) -> void:
	var t: float = main.time_s
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var w: Vector2 = main.wind.at(pos.x, pos.z)
	true_wind = Vector3(w.x, 0, w.y)
	gust = true_wind.length() / maxf(Settings.wind_ms(), 0.1)
	app_wind = true_wind - vh
	var va := app_wind.length()
	var from_t := -true_wind.normalized() if true_wind.length() > 0.01 else -fwd
	twa = atan2(from_t.dot(right), from_t.dot(fwd))
	var from_a := -app_wind / va if va > 0.01 else from_t
	awa = atan2(from_a.dot(right), from_a.dot(fwd))

	steer = Input.get_action_strength("abattre") - Input.get_action_strength("lofer")
	# commandes en flèches : gauche/droite tournent la planche à l'écran, quel que soit le bord
	steer += (Input.get_action_strength("gauche") - Input.get_action_strength("droite")) * side
	steer = clampf(steer, -1.0, 1.0)
	var sheet_in := Input.get_action_strength("border") - Input.get_action_strength("deborder")
	pump_cd -= dt
	pump_anim = maxf(pump_anim - dt * 3.0, 0.0)
	points_pop = 0
	if combo_t > 0.0:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 1
	_gust_watch(dt)
	_safe_t -= dt
	if _safe_t <= 0.0:
		_safe_t = 1.0
		if (state == S.SAILING or state == S.JIBE) and main.terrain.height_fast(pos.x, pos.z) < -2.5:
			_safe_hist.append([pos, yaw])
			if _safe_hist.size() > 12:
				_safe_hist.pop_front()
	var kts_now := vh.length() * MS_TO_KTS
	if state == S.SAILING and kts_now > _speed_record_kts + 1.0:
		_speed_record_kts = floorf(kts_now)
		_award(100, "Record : %d nds" % int(_speed_record_kts), "good", false)
	_plane_msg_cd -= dt
	flip_anim = maxf(flip_anim - dt * 2.4, 0.0)

	var sailing := state == S.SAILING or state == S.JIBE or state == S.AIR
	if sailing:
		sheet = clampf(sheet + sheet_in * 0.75 * dt, 0.0, 1.0)
		if stamina <= 0.0:
			sheet = move_toward(sheet, 0.2, dt)
		# réflexe : surchargé, le planchiste choque un peu tout seul (sauf s'il borde volontairement)
		if force_ratio > 1.1 and (sheet_in <= 0.0 or force_ratio > 1.4):
			sheet = maxf(sheet - (force_ratio - 1.1) * 1.2 * dt, 0.0)

	# --- Voile -------------------------------------------------------------
	sail_force = Vector3.ZERO
	flutter = 0.0
	if sailing and va > 0.3:
		sail_force = _sail(app_wind, va, right)
	elif state == S.TACK:
		flutter = 0.8
	else:
		flutter = 0.3
	var drive := sail_force.dot(fwd)
	var sidef := sail_force.dot(right)

	# --- Rappel, catapulte, dévent -------------------------------------------
	var cap := _capacity(hooked, in_straps, vh.length())
	force_ratio = sail_force.length() / cap
	var tau := 0.55 if hooked else 0.38
	lean += (minf(force_ratio, 1.25) - lean) * clampf(dt / tau, 0.0, 1.0)
	if state == S.SAILING:
		var mismatch := force_ratio - lean
		# catapulte seulement si on reste bordé à fond dans une vraie surcharge
		over_t = over_t + dt if (force_ratio > 1.75 and sheet_in > 0.0) else maxf(over_t - dt * 2.0, 0.0)
		under_t = under_t + dt if (lean > 0.6 and mismatch < -0.75) else maxf(under_t - dt * 2.0, 0.0)
		var backwind := signf(awa) != side and absf(awa) > 0.2 and absf(awa) < PI - 0.3 and va > 2.5
		back_t = back_t + dt if backwind else maxf(back_t - dt * 2.0, 0.0)
		if over_t > 1.2:
			_fall("catapult", "Catapulte ! Choquez dans les rafales")
		elif under_t > 0.6:
			_fall("back", "Dévent ! Bordez quand le vent mollit")
		elif back_t > 0.9:
			_fall("back", "Voile à contre : tombé dans le lit du vent")

	# --- Endurance et harnais -------------------------------------------------
	if hooked:
		stamina = minf(stamina + 0.07 * dt, 1.0)
	elif force_ratio > 0.35 and sailing:
		stamina = maxf(stamina - 0.05 * force_ratio * dt, 0.0)
		if stamina <= 0.0 and _plane_msg_cd < 0.0:
			notify.emit("Bras tétanisés : crochetez le harnais (F)", "warn")
			_plane_msg_cd = 4.0
	else:
		stamina = minf(stamina + 0.1 * dt, 1.0)
	if Input.is_action_just_pressed("harnais") and sailing:
		if hooked:
			hooked = false
		elif lean > 0.15:
			hooked = true
		else:
			notify.emit("Trop peu de vent dans la voile pour crocheter", "info")

	# --- Planche -----------------------------------------------------------
	vf = vh.dot(fwd)
	var vl := vh.dot(right)
	if state != S.AIR:
		if vf > plane_on and drive > 120.0:
			planing = minf(planing + 1.4 * dt, 1.0)
		elif vf < plane_on - 0.8:
			planing = maxf(planing - 2.5 * dt, 0.0)
		if planing > 0.85 and _plane_msg_cd < 0.0 and state == S.SAILING and vf < plane_on + 1.5:
			notify.emit("Au planing !", "good")
			_plane_msg_cd = 6.0
		var k := lerpf(K_DISP, k_plane, planing)
		var hull_drag := k * vf * absf(vf) + LIN_DRAG * vf + absf(yaw_rate) * vf * 14.0
		if state == S.FALL or state == S.WATER or state == S.WATERSTART:
			hull_drag += 60.0 * vf
		vf += (drive - hull_drag) / MASS * dt
		# glisse sur la face des vagues : la pente pousse (forte en mode Nazaré)
		if on_water and (state == S.SAILING or state == S.JIBE):
			var slope_f := _last_ws.y * fwd.x + _last_ws.z * fwd.z
			vf -= G * slope_f * (0.12 + 0.6 * main.waves.giga) * dt
		vl += sidef / MASS * dt / (1.0 + 0.5 * absf(vf))
		# l'aileron tient la dérive ; s'il décroche (trop de force latérale pour sa taille), spin-out
		var fin_cap := 900.0 * fin_k * fin_k * clampf(absf(vf) / 7.0, 0.25, 1.6)
		if state == S.SAILING and planing > 0.3 and absf(sidef) > fin_cap:
			if spinout_t == 0.0:
				notify.emit("Spin-out ! Choquez ou abattez", "warn")
				sound.emit("sail_flap")
			spinout_t += dt
		elif spinout_t > 0.0:
			spinout_t = maxf(spinout_t - dt * 2.0, 0.0)
		var grip := 0.25 if spinout_t > 0.0 else 1.0
		vl *= exp(-(2.5 + 1.4 * absf(vf)) * fin_k * grip * dt)
		if spinout_t > 0.0:
			# l'arrière dérape : la planche lofe toute seule et perd de la vitesse
			yaw -= side * 0.9 * dt
			vf *= exp(-0.6 * dt)
			if spinout_t > 1.4:
				spinout_t = 0.0
				_fall("back", "Spin-out : tombé")
		if state == S.WATER:
			# planche et voile dérivent sous le vent
			var drift := true_wind * 0.04
			vf = lerpf(vf, drift.dot(fwd), dt)
			vl = lerpf(vl, drift.dot(right), dt)
	else:
		vf += drive * 0.25 / MASS * dt
		vf *= exp(-0.04 * dt)
		vl *= exp(-0.5 * dt)

	# pompage
	if Input.is_action_just_pressed("pomper") and state == S.SAILING and pump_cd <= 0.0 and stamina > 0.05:
		vf += 0.32 * (1.0 - planing * 0.6) * clampf(force_ratio * 2.0 + 0.4, 0.4, 1.2)
		stamina -= 0.035
		pump_cd = 0.38
		pump_anim = 1.0
		sound.emit("sail_flap")

	# --- Direction ---------------------------------------------------------
	match state:
		S.SAILING:
			var rate := (0.38 + 0.075 * minf(absf(vf), 12.0)) * (1.0 + 0.15 * planing)
			yaw_rate = lerpf(yaw_rate, steer * side * rate, 1.0 - exp(-4.0 * dt))
		S.JIBE:
			var carve := maxf(steer, 0.0)
			var rate_j := (0.55 + 0.1 * minf(absf(vf), 13.0)) * (0.6 + 0.4 * in_straps)
			yaw_rate = lerpf(yaw_rate, carve * jibe_side * rate_j, 1.0 - exp(-5.0 * dt))
		S.AIR:
			yaw_rate = lerpf(yaw_rate, 0.0, 1.0 - exp(-2.0 * dt))
		_:
			yaw_rate = lerpf(yaw_rate, 0.0, 1.0 - exp(-3.0 * dt))
	if state != S.TACK:
		yaw += yaw_rate * dt
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf + Vector3(cos(yaw), 0, -sin(yaw)) * vl

	# --- Manœuvres -----------------------------------------------------------
	if Input.is_action_just_pressed("manoeuvre"):
		_maneuver_pressed()
	match state:
		S.TACK:
			_tack_update(dt)
		S.JIBE:
			_jibe_update(dt)
		S.FALL:
			fall_t += dt / (1.1 if fall_kind == "catapult" else 0.9)
			if fall_t >= 1.0 and _fly_landed:
				state = S.WATER
				man_t = 0.0
		S.WATER:
			_water_update(dt)
		S.WATERSTART:
			man_t += dt
			# plus il y a de vent, plus la voile vous sort vite de l'eau
			var dur := clampf(2.2 - (ws_pull - 160.0) / 400.0, 0.8, 2.2)
			if not (Input.is_action_pressed("border") or Input.is_action_pressed("saut")):
				man_t -= dt * 1.5
				if man_t < 0.0:
					state = S.WATER
					man_t = 2.0
			vf = lerpf(vf, 1.5, dt)
			vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
			if man_t >= dur:
				state = S.SAILING
				sheet = 0.55
				lean = 0.3
				vf = 2.0
				vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
				rig_clear = 0.0
				rider.set_fall("", 0.0)
				notify.emit("Waterstart réussi", "good")

	# --- Saut ----------------------------------------------------------------
	if state == S.SAILING or state == S.JIBE:
		if Input.is_action_pressed("saut"):
			jump_charge = minf(jump_charge + dt * 1.8, 1.0)
		elif jump_charge > 0.0:
			if vf > 3.0:
				var face := maxf((_last_ws.y * -sin(yaw) + _last_ws.z * -cos(yaw)) * vf, 0.0)
				vy = maxf(vy, 0.0) + 1.1 + 2.3 * jump_charge * clampf(vf / 11.0, 0.3, 1.1) + face * 0.45
				_take_off()
			jump_charge = 0.0
	else:
		jump_charge = 0.0

	# --- Hauteur, vagues, sol ------------------------------------------------
	pos += vh * dt
	var ws: Vector4 = main.waves.sample(pos.x, pos.z, t)
	_last_ws = ws
	water_h = ws.x
	var surf_vy := (ws.x - _prev_surface) / maxf(dt, 0.001)
	_prev_surface = ws.x
	var ride := water_h - 0.05 * (1.0 - planing)
	if state == S.AIR:
		var lift := clampf(0.18 * sheet * force_ratio, 0.0, 0.18)
		vy -= G * (1.0 - lift) * dt
		pos.y += vy * dt
		air_time += dt
		max_height = maxf(max_height, pos.y - water_h)
		# flèche haut : on borde, le nez monte, le corps part en arrière ; tenue, la planche passe
		# par-dessus : backflip. Flèche bas : le nez plonge, tenue : frontflip.
		var ud := _arrow_ud()
		var lr := _arrow_lr()
		air_pitch_rate = lerpf(air_pitch_rate, ud * 7.0, 1.0 - exp(-4.0 * dt))
		pitch += air_pitch_rate * dt
		air_rot += air_pitch_rate * dt
		air_back = lerpf(air_back, 0.35 + 0.65 * maxf(ud, 0.0), 1.0 - exp(-5.0 * dt))
		# flèches gauche / droite : hélico, la planche tourne à plat sous la voile
		air_spin_rate = lerpf(air_spin_rate, lr * 6.5, 1.0 - exp(-4.0 * dt))
		air_spin += air_spin_rate * dt
		# touches lâchées : la planche se recale d'elle-même vers une réception propre
		# (tour complet le plus proche, nez à peine levé), pour que re-atterrir reste facile
		if absf(ud) < 0.1:
			var surf := atan(_last_ws.y * -sin(yaw) + _last_ws.z * -cos(yaw))
			var tgt := surf + 0.08 + roundf((pitch - surf) / TAU) * TAU
			pitch = lerpf(pitch, tgt, 1.0 - exp(-3.0 * dt))
			air_pitch_rate = lerpf(air_pitch_rate, 0.0, 1.0 - exp(-4.0 * dt))
		if absf(lr) < 0.1:
			air_spin = lerpf(air_spin, roundf(air_spin / TAU) * TAU, 1.0 - exp(-3.5 * dt))
			air_spin_rate = lerpf(air_spin_rate, 0.0, 1.0 - exp(-4.0 * dt))
		roll = lerpf(roll, 0.0, 1.0 - exp(-2.0 * dt))
		if pos.y <= ride and vy < 0.0:
			_land(ws)
	else:
		if pos.y < ride + 0.06:
			vy += ((ride + 0.06 - pos.y) * 160.0 - (vy - clampf(surf_vy, -6.0, 6.0)) * 20.0) * dt
		vy -= G * dt
		pos.y += vy * dt
		if pos.y > ride + 0.35 and vy > 1.5 and state == S.SAILING:
			_take_off()
		pos.y = maxf(pos.y, ride - 0.4)

	on_water = state != S.AIR and pos.y < water_h + 0.3
	_ground(dt)
	_bounds(dt)
	max_speed = maxf(max_speed, vh.length())

func _sail(aw: Vector3, va: float, right: Vector3) -> Vector3:
	# wishbone choqué jusqu'à ~100° : la voile faseille et ne tire plus
	# l'écoute règle l'incidence sur le vent APPARENT : quand la vitesse fait remonter le vent
	# apparent vers l'avant, le wishbone se rapproche tout seul de l'axe (on borde avec la vitesse)
	var aoa_target := lerpf(-0.2, alpha_stall * 1.35, sheet)
	var delta := clampf(absf(awa) - aoa_target, 0.12, 1.75)
	var cur_side := side
	if state == S.JIBE and not jibe_flipped:
		cur_side = jibe_side
	var wind_side := signf(awa) if absf(awa) > 0.001 else cur_side
	var backwind := wind_side != cur_side and absf(awa) < PI - 0.12
	var alpha := (absf(awa) - delta) if not backwind else -(absf(awa) + delta)
	var c := _coeffs(alpha)
	var cl := c.x
	var cd := c.y
	if alpha > 0.0:
		flutter = clampf(1.0 - alpha / 0.12, 0.0, 1.0) * 0.6
	else:
		flutter = clampf(0.6 - alpha * 2.0, 0.0, 1.0)
	sheet_angle = delta
	camber = clampf(0.35 + cl * 0.4, 0.3, 0.95) * lerpf(1.15, 0.7, Settings.outhaul)
	var q := 0.5 * RHO * area * SAIL_EFF * va * va * sail_pow
	# une bordure dure ouvre la chute : la voile « lâche » une partie des rafales
	q *= 1.0 - 0.28 * Settings.outhaul * clampf(gust - 1.0, 0.0, 0.5)
	# indice de puissance : force bordée optimale rapportée à la capacité du planchiste
	var full := q * _coeffs(alpha_stall * 0.85).length()
	power_idx = full / _capacity(true, 1.0, vh.length())
	power = lerpf(power, clampf((power_idx - 0.75) / 0.35, -1.0, 1.0), 0.05)
	var drag_dir := aw / va
	if backwind:
		return drag_dir * q * 0.25
	var lift_dir := Vector3(-drag_dir.z, 0, drag_dir.x)
	# la portance part vers l'extrados : normale de la voile, sous le vent et vers l'avant
	# (au largue, wishbone choqué au-delà de 90°, elle tire encore vers l'avant)
	var fwd_v := Vector3(right.z, 0.0, -right.x)
	var suction := fwd_v * sin(delta) - right * cur_side * cos(delta)
	if lift_dir.dot(suction) < 0.0:
		lift_dir = -lift_dir
	return (lift_dir * cl + drag_dir * cd) * q

# --- Manœuvres --------------------------------------------------------------

func _maneuver_pressed() -> void:
	if state == S.SAILING:
		if absf(twa) < deg_to_rad(80.0):
			state = S.TACK
			man_t = 0.0
			tack_from = yaw
			var new_twa := -signf(twa) * deg_to_rad(52.0)
			tack_d = new_twa - twa
			flip_from_side = side
			hooked = false
			notify.emit("Virement de bord", "info")
		elif absf(twa) > deg_to_rad(100.0):
			state = S.JIBE
			jibe_side = side
			jibe_flipped = false
			jibe_min_plane = planing
			hooked = false
			notify.emit("Empannage : abattez (Z), puis E pour changer la voile", "info")
		else:
			notify.emit("Lofez pour virer, abattez pour empanner", "info")
	elif state == S.JIBE and not jibe_flipped:
		if jibe_phi < win_min:
			_fall("back", "Trop tôt : la voile vous repousse")
		elif jibe_phi <= win_max:
			jibe_flipped = true
			flip_from_side = side
			side = -jibe_side
			flip_anim = 1.0
			var mid := (win_min + win_max) * 0.5
			var quality := 1.0 - clampf(absf(jibe_phi - mid) / maxf(win_max - mid, 0.01), 0.0, 1.0)
			vf *= lerpf(0.9, 0.98, quality)
			vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
			sound.emit("flip")
			if quality > 0.7:
				notify.emit("Changement de voile parfait", "good")
		else:
			_fall("catapult", "Trop tard : catapulte !")

## Waterstart : 1) dégager la voile de l'eau (maintenir Espace), 2) placer la planche en travers
## du vent avec la voile (Z abattre / S lofer), 3) border (D) pour se faire tirer hors de l'eau.
## Il faut assez de vent dans la voile pour soulever le planchiste.
func _water_update(dt: float) -> void:
	man_t += dt
	_hint_cd -= dt
	# le planchiste dégage seul la voile, la garde de son côté (au vent de lui)
	# et remet la planche en travers du vent : il ne reste qu'à border
	rig_clear = clampf(rig_clear + dt / 1.2, 0.0, 1.0)
	side = 1.0 if twa >= 0.0 else -1.0
	var target := side * deg_to_rad(95.0)
	var err := wrapf(twa - target, -PI, PI)
	# le joueur peut encore corriger un peu (lofer / abattre)
	yaw += clampf(err * 1.4, -1.0, 1.0) * dt * rig_clear + steer * side * 0.3 * dt
	var tw := true_wind.length()
	ws_pull = 0.5 * RHO * area * SAIL_EFF * tw * tw * 1.25
	var ready := rig_clear >= 1.0 and absf(err) < deg_to_rad(25.0)
	if man_t > 0.8 and _hint_cd <= 0.0:
		if not ready:
			pass
		elif ws_pull < 110.0:
			notify.emit("Pas assez de vent pour sortir de l'eau : attendez une risée", "warn")
		else:
			notify.emit("Bordez (D) pour repartir", "info")
		_hint_cd = 3.5
	if ready and ws_pull >= 110.0 and (Input.is_action_pressed("border") or Input.is_action_pressed("saut")):
		state = S.WATERSTART
		man_t = 0.0
	if man_t > 40.0:
		died.emit("Trop longtemps à l'eau")

func _tack_update(dt: float) -> void:
	man_t += dt
	var dur := 2.6
	var k := smoothstep(0.0, 1.0, man_t / dur)
	yaw = tack_from + tack_d * k
	if k > 0.5 and side == flip_from_side:
		side = -flip_from_side
	vf *= exp(-1.1 * dt)
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	if man_t >= dur:
		state = S.SAILING
		sheet = 0.45
		score += 50
		notify.emit("Virement réussi", "good")

func _jibe_update(dt: float) -> void:
	var same := signf(twa) == jibe_side
	jibe_phi = (PI - absf(twa)) * (-1.0 if same else 1.0)
	var s01 := clampf(vf / 12.0, 0.0, 1.0)
	var center := lerpf(0.14, -0.1, s01)
	var hw := lerpf(0.42, 0.17, s01)
	win_min = center - hw
	win_max = center + hw
	jibe_min_plane = minf(jibe_min_plane, planing)
	if not jibe_flipped:
		if jibe_phi > win_max + 0.3:
			_fall("catapult", "Voile pas changée : catapulte !")
	elif absf(twa) < deg_to_rad(128.0):
		state = S.SAILING
		if jibe_min_plane > 0.5:
			score += 250
			notify.emit("Empannage planant !", "trick")
		else:
			score += 100
			notify.emit("Empannage réussi", "good")
	if absf(twa) < deg_to_rad(70.0) and not jibe_flipped:
		state = S.SAILING
		notify.emit("Empannage abandonné", "info")

## Vol du planchiste après une catapulte, puis retour à la nage vers la planche.
func _fly_update(dt: float) -> void:
	if not _fly_landed:
		fly_v.y -= G * dt
		fly_off += fly_v * dt
		if fly_off.y <= 0.0 and fly_v.y < 0.0:
			fly_off.y = 0.0
			_fly_landed = true
			_splash_at(to_global(fly_off), clampf(fly_v.length() / 10.0, 0.3, 1.0))
			sound.emit("splash_big")
			fly_v = Vector3(fly_v.x, 0.0, fly_v.z) * 0.3
	else:
		fly_v *= exp(-3.0 * dt)
		fly_off += fly_v * dt
		if state == S.WATER or state == S.WATERSTART:
			fly_off = fly_off.lerp(Vector3.ZERO, 1.0 - exp(-1.6 * dt))
		elif state != S.FALL:
			fly_off = Vector3.ZERO
	rider.position = fly_off

## Points avec le multiplicateur de combo ; une figure ou un boost relance le combo.
func _award(pts: int, msg: String, kind: String, chain: bool) -> void:
	var gained := pts * combo
	score += gained
	points_pop = gained
	notify.emit(msg + ("  ×%d" % combo if combo > 1 else ""), kind)
	if chain:
		combo = mini(combo + 1, 5)
		combo_t = 8.0

## Risée en approche : on regarde au vent si une plaque de vent fort arrive.
func _gust_watch(dt: float) -> void:
	_gust_cd -= dt
	if _gust_cd > 0.0 or not (state == S.SAILING or state == S.WATER):
		return
	var g0: float = main.wind.gust01(pos.x, pos.z)
	if g0 > 0.55:
		return
	var from := -Settings.wind_to_dir()
	var speed := maxf(Settings.wind_ms() * 0.85, 1.0)
	var d := 40.0
	while d <= 260.0:
		var p := Vector2(pos.x, pos.z) + from * d
		if main.wind.gust01(p.x, p.y) > 0.72:
			var eta := int(round(d / speed))
			var names := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
			var dn: String = names[int(round(fposmod(Settings.wind_from_deg, 360.0) / 45.0)) % 8]
			notify.emit("Risée en approche · du %s · %d s" % [dn, maxi(eta, 1)], "gust")
			_gust_cd = 14.0
			return
		d += 20.0

## Après un accident (rochers, plage, large) : retour à l'eau, en position de waterstart,
## là où on naviguait quelques secondes plus tôt.
func recover() -> void:
	var p := pos
	var y := yaw
	if _safe_hist.size() > 0:
		var e: Array = _safe_hist[maxi(0, _safe_hist.size() - 6)]
		p = e[0]
		y = e[1]
	pos = p
	yaw = y
	vh = Vector3.ZERO
	vf = 0.0
	vy = 0.0
	pitch = 0.0
	roll = 0.0
	state = S.WATER
	man_t = 0.0
	rig_clear = 0.0
	hooked = false
	in_straps = 0.0
	planing = 0.0
	beach_t = 0.0
	out_t = 0.0
	fly_off = Vector3.ZERO
	_fly_landed = true
	combo = 1
	combo_t = 0.0

func _fall(kind: String, msg: String) -> void:
	if state == S.FALL or state == S.WATER:
		return
	if OS.get_cmdline_user_args().has("shot"):
		print("CHUTE ", kind, " : ", msg, " force_ratio=", force_ratio, " lean=", lean, " sheet=", sheet, " vf=", vf, " twa=", rad_to_deg(twa), " awa=", rad_to_deg(awa), " side=", side, " state=", state)
	state = S.FALL
	rig_clear = 0.0
	spinout_t = 0.0
	var pre_speed := vh.length()
	fall_kind = kind
	fall_t = 0.0
	hooked = false
	in_straps = 0.0
	lean = 0.0
	over_t = 0.0
	under_t = 0.0
	back_t = 0.0
	vf *= 0.3 if kind == "catapult" else 0.45
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	combo = 1
	combo_t = 0.0
	if kind == "catapult":
		# l'élan projette le planchiste par-dessus le wishbone : plus on va vite, plus il vole loin
		fly_off = Vector3.ZERO
		fly_v = Vector3(-side * 0.3, 0.0, -1.0).normalized() * pre_speed * 0.72 + Vector3(0.0, 2.2 + pre_speed * 0.18, 0.0)
		_fly_landed = false
	notify.emit(msg, "bad")
	sound.emit("catapult" if kind == "catapult" else "splash_big")
	_splash_at(pos, clampf(pre_speed / 11.0, 0.25, 1.0) * (1.0 if kind == "catapult" else 0.8))

func _take_off() -> void:
	state = S.AIR
	air_time = 0.0
	air_rot = 0.0
	air_start_y = pos.y
	max_height = 0.0
	air_pitch_rate = 0.0
	air_spin = 0.0
	air_spin_rate = 0.0
	vy = maxf(vy, 1.0)

## Flèches haut / bas et gauche / droite, quel que soit le schéma de commandes.
func _arrow_ud() -> float:
	if Settings.controls == "classique":
		return Input.get_action_strength("abattre") - Input.get_action_strength("lofer")
	return Input.get_action_strength("border") - Input.get_action_strength("deborder")

func _arrow_lr() -> float:
	if Settings.controls == "classique":
		return Input.get_action_strength("deborder") - Input.get_action_strength("border")
	return Input.get_action_strength("gauche") - Input.get_action_strength("droite")

func _land(ws: Vector4) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var surf_pitch := atan(ws.y * fwd.x + ws.z * fwd.z)
	var e := wrapf(pitch - surf_pitch, -PI, PI)
	var impact := -vy
	var h := max_height
	vy = 0.0
	pos.y = water_h
	# hélico : il faut retomber dans l'axe de la trajectoire
	var spin_err := wrapf(air_spin, -PI, PI)
	var spins := absf(air_spin) / TAU
	air_spin = 0.0
	air_spin_rate = 0.0
	if absf(e) < 0.9 and absf(spin_err) < 0.9:
		state = S.SAILING
		var turns := absf(air_rot) / TAU
		var pts := int(h * 40.0 + air_time * 30.0)
		var trick := false
		if turns > 0.8:
			trick = true
			var fname := "BACKFLIP" if air_rot > 0.0 else "FRONTFLIP"
			_award(600 * int(round(turns)), (fname + " !") if turns < 1.5 else ("DOUBLE " + fname + " !"), "trick", true)
		elif spins > 0.8:
			trick = true
			_award(500 * int(round(spins)), "HÉLICO !" if spins < 1.5 else "DOUBLE HÉLICO !", "trick", true)
		# réception propre (à plat, dans l'axe) : la planche repart plus vite
		if absf(e) < 0.35 and absf(spin_err) < 0.35 and (h > 0.6 or trick):
			var gain := 1.2 + h * 0.5 + (1.5 if trick else 0.0)
			vf += gain
			vh = fwd * vf
			_award(80, "BOOST +%d nds" % maxi(1, int(round(gain * MS_TO_KTS))), "boost", true)
		if h > 2.0 and not trick:
			notify.emit("Saut de %.1f m" % h, "good")
		score += pts * combo
		# réception dure : on perd de la vitesse et la planche claque, sans jamais en mourir
		var hard := clampf((impact - 3.0) / 7.0, 0.0, 1.0)
		vf *= (0.97 if absf(e) < 0.35 else 0.85) - hard * 0.1
		if impact > 9.0:
			notify.emit("Réception dure", "info")
		vh = fwd * vf
		pitch = surf_pitch
		pitch_v = -clampf(impact * 0.45, 0.8, 4.5)
		sound.emit("land")
		if main.get("camera") != null:
			main.camera.impulse(clampf(impact / 6.0, 0.6, 1.8))
		_splash_at(pos, clampf(impact / 9.0, 0.35, 1.0))
	else:
		pitch = 0.0
		_fall("catapult", "Hélico raté : retombé de travers" if absf(spin_err) >= 0.6 else "Mauvaise réception")

func _splash_at(p: Vector3, force := -1.0) -> void:
	if splash_fx and Settings.get_q("spray"):
		if force < 0.0:
			force = clampf(vh.length() / 12.0, 0.2, 1.0)
		splash_fx.burst(p, force, water_h)

func _ground(dt: float) -> void:
	var gh: float = main.terrain.height_fast(pos.x, pos.z)
	var spd := vh.length()
	# l'aileron (44 cm) touche avant la coque
	if gh > water_h - 0.4:
		var slope: float = main.terrain.slope_at(pos.x, pos.z)
		if spd > 4.0 and (slope > 0.3 or gh > water_h + 0.3):
			died.emit("Dans les rochers !")
			return
		vh *= exp(-4.0 * dt)
		vf = vh.length()
		pos.y = maxf(pos.y, gh + 0.02)
		beach_t += dt
		if beach_t > 2.5:
			died.emit("Échoué sur la plage")
	else:
		beach_t = 0.0
	for o in main.props.obstacles:
		var a: Vector2 = o[0]
		var b: Vector2 = o[1]
		var p := Vector2(pos.x, pos.z)
		var ab := b - a
		var tt := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * tt)
		var half: float = o[2]
		var top: float = o[3]
		if d < half and pos.y < top:
			if spd > 2.5:
				died.emit("Dans le ponton !")
			else:
				var push := (p - (a + ab * tt)).normalized() * (half - d)
				pos.x += push.x
				pos.z += push.y

func _bounds(dt: float) -> void:
	var out := pos.z < -1550.0 or absf(pos.x) > 1500.0
	if out:
		if out_t == 0.0:
			notify.emit("Trop au large : revenez dans la baie", "warn")
		out_t += dt
		if out_t > 8.0:
			died.emit("Perdu au large")
	else:
		out_t = 0.0

# --- Visuel -----------------------------------------------------------------

func _update_visuals(dt: float) -> void:
	global_position = pos
	rotation = Vector3(0, yaw + (air_spin if state == S.AIR else 0.0), 0)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var bounce_y := 0.0
	if state != S.AIR:
		# assiette : pente locale nez/talon (le clapot fait taper le nez au planning)
		var nose_p := pos + fwd * 1.05
		var tail_p := pos - fwd * 1.0
		var hn: float = main.waves.sample(nose_p.x, nose_p.z, main.time_s).x
		var ht: float = main.waves.sample(tail_p.x, tail_p.z, main.time_s).x
		var sp := atan((hn - ht) / 2.05)
		# pied de mât reculé = nez qui se lève, avancé = planche collée
		sp += planing * (0.02 + 0.035 * (1.0 - mf))
		var sr := atan(-(_last_ws.y * right.x + _last_ws.z * right.z))
		var carve := yaw_rate * 0.32 * clampf(vf / 8.0, 0.0, 1.0)
		if state == S.FALL or state == S.WATER:
			carve = 0.0
		# ressort sous-amorti : la planche rebondit sur le clapot
		var w0 := 16.0
		var zeta := lerpf(0.45, 0.22, planing) * (0.8 + mf * 0.4)
		if state != S.SAILING and state != S.JIBE:
			zeta = 0.9
		var nose_rise := (hn - _prev_nose) / maxf(dt, 0.001)
		_prev_nose = hn
		chatter = lerpf(chatter, 0.0, 1.0 - exp(-4.0 * dt))
		if planing > 0.3 and nose_rise > 0.4 and on_water:
			# le nez percute une vague de clapot
			var kick := nose_rise * planing * clampf(vh.length() / 12.0, 0.3, 1.5) * (1.3 - mf * 0.6)
			pitch_v += kick * 0.9
			chatter = minf(chatter + kick * 0.15, 1.0)
		var e := wrapf(sp - pitch, -PI, PI)
		pitch_v += (w0 * w0 * e - 2.0 * zeta * w0 * pitch_v) * dt
		pitch_v = clampf(pitch_v, -6.0, 6.0)
		pitch += pitch_v * dt
		pitch = clampf(pitch, -0.6, 0.6)
		# grande vitesse : la planche clapote en continu, de plus en plus fort et vite
		var hs := 0.0
		if on_water and (state == S.SAILING or state == S.JIBE):
			hs = clampf((vh.length() - 8.0) / 9.0, 0.0, 1.0) * planing
		chatter = maxf(chatter, hs * 0.55)
		var ts: float = main.time_s
		var fq := 1.0 + hs * 0.6
		var tap := maxf(sin(ts * 19.0 * fq) + 0.6 * sin(ts * 31.0 * fq + 1.3) + 0.4 * sin(ts * 7.3 + 0.4), 0.0)
		bounce_y = maxf(pitch - sp, 0.0) * 0.35 + chatter * 0.02 * sin(ts * 37.0) + hs * 0.035 * tap
		_chop_p = hs * (0.022 * sin(ts * 23.0 * fq + 0.7) + 0.018 * tap)
		roll = lerp_angle(roll, sr + carve, 1.0 - exp(-6.0 * dt))
	else:
		pitch_v = 0.0
		chatter = 0.0
		_chop_p = 0.0
	hull.transform = Transform3D(Basis(Vector3.RIGHT, pitch + _chop_p) * Basis(Vector3.BACK, roll), Vector3(0, bounce_y, 0))

	var straps_target := 1.0 if (planing > 0.6 and (state == S.SAILING or state == S.JIBE or state == S.AIR)) else 0.0
	in_straps = move_toward(in_straps, straps_target, dt * 1.6)

	# côté visuel de la voile (bascule animée à l'empannage)
	var vis_side := side
	# le wishbone suit l'écoute en douceur, et se rapproche de l'axe avec la vitesse
	var spd01 := clampf((vh.length() - 5.0) / 10.0, 0.0, 1.0) * planing
	var sa_t := sheet_angle * lerpf(1.0, 0.55, planing * clampf(sheet * 1.4, 0.0, 1.0)) * lerpf(1.0, 0.6, spd01 * clampf(sheet * 1.4, 0.0, 1.0))
	_sa_vis = lerpf(_sa_vis, sa_t, 1.0 - exp(-3.0 * dt))
	var hb_t := spd01 * 0.65 if (state == S.SAILING or state == S.JIBE) else 0.0
	_hang_back = lerpf(_hang_back, hb_t, 1.0 - exp(-2.5 * dt))
	var sa := _sa_vis
	if flip_anim > 0.0:
		var k := 1.0 - flip_anim
		if k < 0.5:
			vis_side = flip_from_side
			sa = lerpf(_sa_vis, 1.55, k * 2.0)
		else:
			sa = lerpf(1.55, _sa_vis, (k - 0.5) * 2.0)
	elif state == S.TACK:
		var k2 := clampf(man_t / 2.6, 0.0, 1.0)
		sa = 1.2 + sin(k2 * PI) * 0.3
	_vis_side = vis_side

	# vite : voile très bordée, couchée au vent et vers l'arrière
	var tilt_target := 0.12 + 0.38 * lean + 0.14 * spd01
	var rake := 0.12 + 0.05 * planing + 0.2 * spd01 - steer * 0.32 - pump_anim * 0.15
	if state == S.TACK:
		tilt_target = 0.0
		rake = 0.25
	elif state == S.FALL:
		tilt_target = -1.45
	elif state == S.WATER:
		# voile sortie de l'eau en la tenant au-dessus de la tête
		tilt_target = lerpf(-1.45, -0.5, rig_clear)
	elif state == S.WATERSTART:
		tilt_target = lerpf(-0.5, 0.15, smoothstep(0.0, 1.0, _ws_k()))
	_rig_tilt = lerpf(_rig_tilt, tilt_target, 1.0 - exp(-(5.0 if state != S.FALL else 3.0) * dt))
	rig.transform = Transform3D(Basis(Vector3.BACK, -vis_side * _rig_tilt) * Basis(Vector3.RIGHT, rake), mast_foot_pos())
	var tw := clampf(0.3 + 0.5 * (1.0 - sheet) + 0.3 * (gust - 1.0), 0.1, 1.0)
	# voile lattée : profil tenu, seule la chute vibre un peu
	rig.set_state(vis_side, sa, camber, tw, flutter * 0.3, dt)

	rider.visible = Settings.get_q("rider")
	_fly_update(dt)
	match state:
		S.FALL:
			rider.set_fall(fall_kind, fall_t)
		S.WATER:
			rider.set_fall("water", rig_clear)
		S.WATERSTART:
			rider.set_fall("waterstart", _ws_k())
		_:
			rider.set_fall("", 0.0)
			_pose_rider(vis_side)

	# gerbes et sillage
	var speed := vh.length()
	if spray:
		spray.emitting = Settings.get_q("spray") and on_water and speed > 3.0
		# gerbe par bouffées : elle suit les chocs du clapot au lieu d'un jet constant
		var ts2: float = main.time_s
		var puff := clampf(0.5 + 0.5 * sin(ts2 * 3.1) * sin(ts2 * 1.7 + 2.0) + 0.35 * sin(ts2 * 8.3 + 0.6), 0.0, 1.0)
		puff = clampf(puff * 0.75 + chatter * 0.9, 0.08, 1.0)
		spray.amount_ratio = clampf((speed - 3.0) / 10.0, 0.05, 1.0) * puff
		var pm0 := spray.process_material as ParticleProcessMaterial
		pm0.initial_velocity_max = 3.5 + 4.5 * puff
		var pm := spray.process_material as ParticleProcessMaterial
		pm.direction = Vector3(-vis_side, 0.9, 0.5)
		spray.position = Vector3(-vis_side * 0.28, 0.06, -0.15)
	if wake:
		wake.visible = Settings.get_q("wake")
		wake.track(pos, right, speed, on_water and state != S.WATER, main.waves, main.time_s, dt)

func _pose_rider(vis_side: float) -> void:
	var s := vis_side
	var ff: Vector3 = Gear.FOOT_FRONT_SLOW.lerp(Gear.STRAP_FRONT, in_straps)
	var bf: Vector3 = Gear.FOOT_BACK_SLOW.lerp(Gear.STRAP_BACK, in_straps)
	ff.x *= s
	bf.x *= s
	if state == S.TACK:
		# le planchiste passe devant le mât
		var k := clampf(man_t / 2.6, 0.0, 1.0)
		var mid := Gear.MAST_FOOT + Vector3(0, 0, -0.35)
		ff = Gear.FOOT_FRONT_SLOW * Vector3(flip_from_side, 1, 1)
		ff = ff.lerp(mid, sin(k * PI)).lerp(Gear.FOOT_FRONT_SLOW * Vector3(-flip_from_side, 1, 1), smoothstep(0.5, 1.0, k))
	var hands := rig.hand_targets(s)
	var hp := rig.harness_points(s)
	var harness := []
	for p in hp:
		harness.append(hull.to_local(p))
	var crouch := maxf(jump_charge, 0.0)
	if state == S.AIR:
		crouch = 0.75
	rider.update_pose({
		"side": s,
		"front_foot": ff,
		"back_foot": bf,
		"front_hand": hull.to_local(hands.get("front", Vector3.ZERO)),
		"back_hand": hull.to_local(hands.get("back", Vector3.ZERO)),
		"hip_out": clampf(lean, 0.0, 1.0),
		"hooked": hooked,
		"crouch": crouch,
		"back_lean": air_back if state == S.AIR else _hang_back,
		"harness": harness,
	})

# --- Données pour l'interface et le son ----------------------------------

func state_name() -> String:
	match state:
		S.TACK: return "tack"
		S.JIBE: return "jibe"
		S.AIR: return "air"
		S.FALL: return "fall"
		S.WATER: return "water"
		S.WATERSTART: return "waterstart"
	if beach_t > 0.0:
		return "beached"
	return "sailing"

func hud_data() -> Dictionary:
	var jibe := {}
	if state == S.JIBE:
		jibe = {"phi": jibe_phi, "win_min": win_min, "win_max": win_max, "flipped": jibe_flipped}
	return {
		"speed_kts": vh.length() * MS_TO_KTS,
		"max_speed_kts": max_speed * MS_TO_KTS,
		"planing": planing,
		"planing_kts": plane_on * MS_TO_KTS,
		"sheet": sheet,
		"combo": combo,
		"combo_t": clampf(combo_t / 8.0, 0.0, 1.0),
		"points_pop": points_pop,
		"force_ratio": force_ratio,
		"lean": lean,
		"hooked": hooked,
		"in_straps": in_straps,
		"stamina": stamina,
		"heading_deg": fposmod(rad_to_deg(atan2(-sin(yaw), cos(yaw))), 360.0),
		"twa_deg": rad_to_deg(twa),
		"awa_deg": rad_to_deg(awa),
		"true_wind_kts": true_wind.length() * MS_TO_KTS,
		"apparent_wind_kts": app_wind.length() * MS_TO_KTS,
		"wind_from_deg": Settings.wind_from_deg,
		"gust": gust,
		"state": state_name(),
		"height_m": maxf(pos.y - water_h, 0.0) if state == S.AIR else 0.0,
		"air_time": air_time if state == S.AIR else 0.0,
		"air_rot_deg": rad_to_deg(air_rot) if state == S.AIR else 0.0,
		"jibe": jibe,
		"score": score,
		"pos": pos,
		"yaw": yaw,
		"power": power,
		"power_label": _power_label(power),
		"spinout": spinout_t > 0.0,
		"chatter": chatter,
	}

func sfx_data() -> Dictionary:
	return {
		"speed_ms": vh.length(),
		"planing": planing,
		"flutter": flutter,
		"app_wind_ms": app_wind.length(),
		"in_air": state == S.AIR,
		"on_water": on_water,
	}
