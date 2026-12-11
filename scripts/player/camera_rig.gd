class_name CameraRig
extends Camera3D
## Caméra à la troisième personne : derrière et au vent du planchiste, recul et champ de vision
## qui augmentent avec la vitesse, tremblement au planing et à la réception, orbite à la souris.

var player: Windsurfer
var waves: WaveField
var main: Node
var mode := 0           # 0 poursuite au vent, 2 côté, 3 embarquée (1 large : plus dans le cycle)
var orbit := Vector2.ZERO
var _yaw_s := 0.0
var _pos := Vector3.ZERO
var _shake_t := 0.0
var _impulse := 0.0
var _dip := 0.0
var _dip_v := 0.0
var streaks: GPUParticles3D
var menu_t := 0.0
var shake_noise := FastNoiseLite.new()
var _air := 0.0          # 0..1 recadrage en saut
var _turn_lag := 0.0     # décalage latéral en virage (caméra souple)
var _bank := 0.0         # roulis de la vue embarquée
# chute : la caméra est arrachée et part en vrille (rotation chaotique, plongeon sous l'eau)
var _tumble_t := -1.0
var _tumble_w := Vector3.ZERO
var _tumble_a := Vector3.ZERO
var _tumble_off := Vector3.ZERO
var _tumble_v := Vector3.ZERO
var _was_fall := false
var _pov_spray_cd := 0.0
# sensation de vitesse (3e personne) : suivi collé au rider (sans traîne qui l'éloigne quand
# on accélère), caméra qui s'abaisse et se rapproche au planing, coups de carène sur le clapot
var _anchor := Vector3.INF     # position du rider lissée en hauteur seulement
var _rel := Vector3.ZERO       # décalage caméra -> rider, lissé
var _look_rel := Vector3.INF   # point visé, relatif au rider, lissé
var _spd_prev := 0.0
var _acc_s := 0.0              # accélération lissée (m/s²) : la caméra décroche puis revient
var _jolt := 0.0               # coup de carène : petit choc vertical amorti
var _jolt_v := 0.0
var _jroll := 0.0
var _jroll_v := 0.0
var _cam_bank := 0.0           # roulis léger en virage (modes 0 et 1)
var _wet_cd := 0.0

func _ready() -> void:
	near = 0.08
	far = 6000.0
	fov = 68.0
	shake_noise.frequency = 1.6
	_build_streaks()
	_build_underwater()

# --- Sous l'eau : jamais de vide ------------------------------------------------------
# Un grand fond bleu sous toute la carte (on ne voit plus le vide sous la mer ni sous la map
# en tournant) et un voile bleu à l'écran si la caméra se retrouvait malgré tout sous la surface.
var _uw_floor: MeshInstance3D
var _uw_veil: ColorRect
const UW_BLUE := Color(0.02, 0.12, 0.16)

func _build_underwater() -> void:
	_uw_floor = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12000.0, 12000.0)
	_uw_floor.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = UW_BLUE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	_uw_floor.material_override = m
	_uw_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_uw_floor.top_level = true
	add_child(_uw_floor)
	# top_level : sans position explicite il resterait à y = 0 (menu, chargement) et couperait la mer
	_uw_floor.global_position = Vector3(0.0, -45.0, 0.0)
	var cl := CanvasLayer.new()
	cl.layer = 0
	add_child(cl)
	_uw_veil = ColorRect.new()
	_uw_veil.color = Color(UW_BLUE, 0.0)
	_uw_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_uw_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_uw_veil.visible = false
	cl.add_child(_uw_veil)

func _update_underwater(gp: Vector3) -> void:
	if _uw_floor == null:
		return
	# fond bleu 45 m sous la surface, qui suit la caméra
	_uw_floor.global_position = Vector3(gp.x, -45.0, gp.z)
	var below := 0.0
	if waves != null and main != null:
		below = waves.sample(gp.x, gp.z, main.time_s).x + 0.05 - gp.y
	_uw_veil.visible = below > 0.0
	if below > 0.0:
		_uw_veil.color = Color(UW_BLUE, clampf(0.75 + below * 0.2, 0.0, 0.92))

## Traits d'air et d'embrun qui filent vers la caméra quand on va vite (sensation de vitesse).
func _build_streaks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# deux rubans croisés le long de z : visibles quel que soit l'endroit de l'écran
	for k in 2:
		var a := Vector3(0.0035, 0, 0) if k == 0 else Vector3(0, 0.0035, 0)
		var v := [-a + Vector3(0, 0, -0.7), a + Vector3(0, 0, -0.7), a + Vector3(0, 0, 0.7), -a + Vector3(0, 0, 0.7)]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.add_vertex(v[i])
	# traits de vent fondus dans l'air : éclairés par la scène (pas de blanc pur), très
	# transparents, qui s'effacent près de l'objectif et au loin, longueurs variées
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.82, 0.86, 0.9, 0.055)
	m.roughness = 1.0
	m.disable_receive_shadows = true
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 1.5
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.0
	m.distance_fade_max_distance = 6.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.7))
	g.add_point(0.6, Color(1, 1, 1, 1))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 32
	m.albedo_texture = gt
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	streaks = GPUParticles3D.new()
	streaks.amount = 70
	streaks.lifetime = 0.45
	streaks.local_coords = true
	streaks.draw_pass_1 = mesh
	streaks.visibility_aabb = AABB(Vector3(-10, -6, -20), Vector3(20, 12, 24))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(5.0, 2.6, 3.0)
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 2.0
	pm.initial_velocity_min = 26.0
	pm.initial_velocity_max = 40.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.7
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.4, Color(1, 1, 1, 0.8))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	streaks.process_material = pm
	streaks.position = Vector3(0, -0.4, -12.0)
	streaks.emitting = false
	add_child(streaks)

var _surge := 0.0
var _look_s := Vector3.INF
var _far := 0.0               # recul dynamique : saut et waterstart, puis retour en douceur
var _rear := false            # vue arrière (touche « derriere » maintenue)

## Coup d'accélérateur (déjaugeage, rafale, descente de vague) : le champ s'ouvre d'un coup
## puis se referme, la caméra recule un peu, sensation d'être aspiré vers l'avant.
func surge(a: float) -> void:
	_surge = clampf(maxf(_surge, a), 0.0, 1.2)

## Réception violente : la caméra est secouée et rebondit plusieurs fois (amorti).
var _slam := 0.0
var _slam_t := 0.0
func slam(a: float) -> void:
	_slam = clampf(maxf(_slam, a * 0.5), 0.0, 1.2)
	_slam_t = 0.0

## La carène tape une vague de clapot (appelé par Sfx à chaque claquement) : la caméra
## encaisse un petit choc sec, plus franc à grande vitesse.
func hull_slap(k: float) -> void:
	if not Settings.get_q("camera_shake"):
		return
	k = clampf(k, 0.0, 1.3)
	_jolt_v -= k * 0.55
	_jroll_v += randf_range(-1.0, 1.0) * k * 0.5
	# grosse gerbe : quelques gouttes sur l'objectif, rarement, et seulement en 3e personne
	if mode < 3 and k > 0.85 and _wet_cd <= 0.0 and randf() < 0.18 and main != null and main.get("weather") != null:
		_wet_cd = randf_range(6.0, 12.0)
		main.weather.splash_wet(0.16 + 0.1 * (k - 0.85))

func impulse(a: float) -> void:
	_impulse = maxf(_impulse, a)
	# la caméra encaisse : elle plonge puis remonte
	_dip_v -= a * 1.1

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		orbit.x -= e.relative.x * Settings.mouse_sens * 0.01
		orbit.y = clampf(orbit.y - e.relative.y * Settings.mouse_sens * 0.01, -0.5, 0.9)

## Trois vues : poursuite (derrière, décalée au vent), cinéma de côté, embarquée (FPS).
## Vues : poursuite (3e personne), caméra sur perche, POV dans la tête du rider.
const MODES := [0, 1, 4]
func cycle() -> void:
	var i := MODES.find(mode)
	mode = MODES[(i + 1) % MODES.size()]

var _side_s := 1.0

func reset() -> void:
	_side_s = player.side
	_yaw_s = player.yaw
	_pos = player.global_position + Vector3(sin(player.yaw), 0.4, cos(player.yaw)) * 8.0 + Vector3(0, 2.5, 0)
	orbit = Vector2.ZERO
	_snap = true
	_look_s = Vector3.INF
	_tumble_t = -1.0
	_tumble_off = Vector3.ZERO
	_tumble_a = Vector3.ZERO
	_anchor = Vector3.INF
	_look_rel = Vector3.INF
	_acc_s = 0.0
	_spd_prev = player.vh.length()
	_jolt = 0.0
	_jolt_v = 0.0
	_jroll = 0.0
	_jroll_v = 0.0

var _snap := false
var _pov_q := Basis.IDENTITY
var _pov_ok := false

func menu_orbit(dt: float) -> void:
	menu_t += dt * 0.025
	var c := Vector3(60.0, 0.0, -380.0)
	var p := c + Vector3(cos(menu_t) * 420.0, 70.0, sin(menu_t) * 300.0)
	global_position = p
	look_at(Vector3(120.0, 4.0, -300.0), Vector3.UP)
	fov = 60.0

## Gros plan fixe sur une pièce du matériel (scène de réglage).
var _focus_t := Vector3.ZERO
var _focus_d := 8.0
var _focus_yaw := 0.6
func focus_orbit(f: Dictionary, dt: float) -> void:
	var tgt: Vector3 = f.get("target", Vector3.ZERO)
	var dist: float = f.get("dist", 8.0)
	var pitch: float = f.get("pitch", 0.15)
	if _focus_t == Vector3.ZERO:
		_focus_t = tgt
		_focus_d = dist
	var k := 1.0 - exp(-3.0 * dt)
	_focus_t = _focus_t.lerp(tgt, k)
	_focus_d = lerpf(_focus_d, dist, k)
	# plan fixe (pas de rotation automatique) : angle donné par la scène, rotation seulement
	# au clic droit
	if f.has("yaw"):
		_focus_yaw = lerp_angle(_focus_yaw, float(f["yaw"]), k)
	var yaw := _focus_yaw + orbit.x
	var el := clampf(pitch + orbit.y * 0.8, -0.3, 1.2)
	var off := Vector3(sin(yaw) * cos(el), sin(el), cos(yaw) * cos(el)) * _focus_d
	var p := _focus_t + off
	p.y = maxf(p.y, _focus_t.y - 0.6)
	global_position = p
	look_at(_focus_t, Vector3.UP)
	fov = lerpf(fov, 50.0, k)

func follow(dt: float) -> void:
	if player == null:
		return
	if intro != null and intro.active:
		intro.pre(self)
	var speed := player.vh.length()
	var s01 := clampf(speed / 14.0, 0.0, 1.0)
	var heading := player.yaw
	if speed > 1.0:
		var vel_yaw := atan2(-player.vh.x, -player.vh.z)
		heading = lerp_angle(player.yaw, vel_yaw, 0.5)
	# virages : la caméra suit en souplesse, avec un léger retard qui laisse voir la courbe
	_yaw_s = lerp_angle(_yaw_s, heading, 1.0 - exp(-1.6 * dt))
	_turn_lag = lerpf(_turn_lag, clampf(player.yaw_rate * 1.4, -1.2, 1.2), 1.0 - exp(-2.0 * dt))
	var in_air := player.state_name() == "air"
	_air = lerpf(_air, 1.0 if in_air else 0.0, 1.0 - exp(-(3.0 if in_air else 1.5) * dt))
	# recul dynamique : on s'éloigne vite au décollage et au waterstart, on revient lentement
	var stn := player.state_name()
	var far_t := 1.0 if in_air else (0.85 if stn in ["water", "waterstart"] else 0.0)
	_far = lerpf(_far, far_t, 1.0 - exp(-(2.6 if far_t > _far else 0.7) * dt))
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		orbit = orbit.lerp(Vector2.ZERO, 1.0 - exp(-0.8 * dt))
	# regarder derrière soi (touche maintenue) : caméra retournée d'un coup, dans toutes les vues
	var rear_now := InputMap.has_action("derriere") and Input.is_action_pressed("derriere") and (intro == null or not intro.active)
	if rear_now != _rear:
		_rear = rear_now
		_snap = true
		_look_s = Vector3.INF
		_pov_ok = false
	var rear_a := PI if _rear else 0.0
	var yaw := _yaw_s + orbit.x + rear_a
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var side_dir := Vector3(cos(yaw), 0, -sin(yaw))
	var target := player.global_position + Vector3(0, 1.6, 0)
	# côté au vent (côté du rider), avec une bascule douce à l'empannage et au virement
	_side_s = lerpf(_side_s, player.side, 1.0 - exp(-1.2 * dt))
	# au planing la caméra descend vers l'eau et se rapproche : l'eau défile tout près
	var lowk := player.planing * smoothstep(0.3, 1.0, s01)
	# accélération lissée : un coup de rafale fait décrocher la caméra, elle revient ensuite
	var acc := (speed - _spd_prev) / maxf(dt, 0.001)
	_spd_prev = speed
	_acc_s = lerpf(_acc_s, clampf(acc, -6.0, 6.0), 1.0 - exp(-3.0 * dt))
	var acc_back := clampf(_acc_s * 0.16, -0.35, 0.8) * player.planing
	var desired: Vector3
	match mode:
		0:
			# au planing on reste près du rider : le recul ne grandit presque plus avec la vitesse
			var dist := 4.1 + s01 * 0.35 - 0.55 * lowk + acc_back
			# légèrement au vent pour voir la voile de trois quarts
			# en saut : recul et hauteur pour garder rider, voile et réception dans le cadre
			dist += 3.2 * _air + 2.6 * _far
			desired = target + back * dist + side_dir * (_side_s * 1.9 - _turn_lag) + Vector3(0, -0.45 + orbit.y * 4.0 + s01 * 0.15 - 0.5 * lowk + 1.9 * _air + 0.9 * _far, 0)
		1:
			# 3e personne rapprochée : même cadrage que la poursuite, plus près du rider
			var dist1 := 2.9 + s01 * 0.25 - 0.35 * lowk + acc_back * 0.7 + 2.4 * _air + 2.0 * _far
			desired = target + back * dist1 + side_dir * (_side_s * 1.4 - _turn_lag * 0.7) + Vector3(0, -0.55 + orbit.y * 3.0 + s01 * 0.1 - 0.4 * lowk + 1.4 * _air + 0.7 * _far, 0)
		2:
			desired = target + side_dir * player.side * 9.0 + back * 2.0 + Vector3(0, 1.2 + orbit.y * 5.0, 0)
		_:
			# vue embarquée façon GoPro sur perche : derrière et au-dessus de la tête, décalée
			# du côté au vent (côté du rider), assez reculée pour voir rider, voile et planche
			var head: Vector3 = player.rider.head_global() if player.rider.visible else target + Vector3(0, 0.3, 0)
			var fwd_b := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
			var side_b := Vector3(cos(player.yaw), 0, -sin(player.yaw))
			if mode == 4:
				# POV : dans la tête, décalé vers le bord où se tient le rider (côté au vent)
				# vrai POV : à la place des yeux, la tête du rider est masquée (on ne voit plus
				# l'intérieur du visage), mains, wishbone et planche restent dans le cadre
				# à l'arrêt le rider est collé au gréement : la caméra reste toujours du côté au
				# vent du mât (jamais dans la toile), et recule un peu quand on va lentement
				var slow := 1.0 - smoothstep(2.0, 6.0, player.vh.length())
				var need := 0.4 * slow
				# pleine vitesse : un peu plus bas et à gauche pour voir le bras
				var fast := smoothstep(6.0, 14.0, player.vh.length())
				var lat := -0.2 - 0.12 * fast
				if player.side > 0.0:
					lat = maxf(lat, need)
				else:
					lat = minf(lat, -need)
				desired = head + fwd_b * (0.08 - 0.18 * slow) + side_b * lat + Vector3(0, 0.04 + 0.06 * slow - 0.12 * fast, 0)
			else:
				desired = head - fwd_b * 1.9 + side_b * player.side * 0.95 + Vector3(0, 0.15, 0)
			# caméra fixée au matériel : elle gîte avec la planche
			_bank = lerpf(_bank, -player.roll * 0.8, 1.0 - exp(-6.0 * dt))
	if "hide_head" in player.rider:
		player.rider.hide_head = mode == 4 and (intro == null or not intro.active)
	# point d'ancrage : suit le rider exactement à l'horizontale (avant, la caméra traînait
	# de ~v/3,6 m derrière lui : à 15 m/s elle reculait de 4 m et le rider rapetissait) ;
	# en hauteur il est lissé pour ne pas sauter avec la planche sur le clapot
	var pgp := player.global_position
	if _anchor == Vector3.INF or _anchor.distance_to(pgp) > 25.0:
		_anchor = pgp
	_anchor = Vector3(pgp.x, lerpf(_anchor.y, pgp.y, 1.0 - exp(-4.0 * dt)), pgp.z)
	if mode >= 3 or _snap:
		_pos = desired
		_rel = desired - _anchor
		_snap = false
	else:
		# suivi souple du cadrage (cap, côté, hauteur), mais collé au rider en vitesse
		_rel = _rel.lerp(desired - _anchor, 1.0 - exp(-(3.6 if mode != 1 else 4.2) * dt))
		_pos = _anchor + _rel
	var wh := waves.sample(_pos.x, _pos.z, main.time_s).x
	_pos.y = maxf(_pos.y, wh + 0.55)
	# --- chute : départ de la vrille ---
	var falling := player.state_name() == "fall"
	# la vrille de chute n'a de sens qu'en vue subjective ; en 3e personne on regarde la chute de loin
	if falling and not _was_fall and mode == 4 and Settings.get_q("camera_shake"):
		var sp := clampf(speed / 9.0, 0.4, 1.4)
		_tumble_t = 0.0
		_tumble_w = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized() * randf_range(5.0, 9.0) * sp
		_tumble_a = Vector3.ZERO
		_tumble_off = Vector3.ZERO
		_tumble_v = Vector3(-sin(player.yaw), 0.0, -cos(player.yaw)) * speed * 0.55 + Vector3(randf_range(-1.5, 1.5), 3.0 * sp, randf_range(-1.0, 1.0))
	_was_fall = falling
	if _tumble_t >= 0.0:
		_tumble_t += dt
		var settle := smoothstep(0.9, 2.2, _tumble_t)
		_tumble_w *= exp(-1.4 * dt)
		_tumble_a += _tumble_w * dt * (1.0 - settle)
		_tumble_a = _tumble_a.lerp(Vector3.ZERO, settle * (1.0 - exp(-5.0 * dt)))
		_tumble_v += Vector3(0.0, -9.81, 0.0) * dt
		_tumble_v *= exp(-0.8 * dt)
		_tumble_off += _tumble_v * dt
		_tumble_off = _tumble_off.lerp(Vector3.ZERO, settle * (1.0 - exp(-4.0 * dt)))
		var p_t := _pos + _tumble_off
		var wh_t := waves.sample(p_t.x, p_t.z, main.time_s).x
		# la caméra rase l'eau mais ne passe jamais dessous
		var floor_y := wh_t + 0.4
		if p_t.y < floor_y:
			_tumble_off.y += floor_y - p_t.y
			if _tumble_v.y < -1.0 and main.get("weather") != null:
				main.weather.splash_wet(1.0)
			_tumble_v.y = absf(_tumble_v.y) * 0.25
			_tumble_w *= 0.6
		_pos += _tumble_off
		if _tumble_t > 2.4:
			_tumble_t = -1.0
	# vue embarquée : les gerbes viennent perler sur l'objectif
	_pov_spray_cd -= dt
	if mode >= 3 and player.planing > 0.5 and player.chatter > 0.35 and _pov_spray_cd <= 0.0 and main.get("weather") != null:
		_pov_spray_cd = randf_range(1.2, 3.5)
		main.weather.splash_wet(0.35 + 0.3 * player.chatter)
	var shake := Vector3.ZERO
	if Settings.get_q("camera_shake"):
		_shake_t += dt
		# tremblement léger qui monte avec la vitesse (au-delà de ~20 nds surtout)
		var hi := smoothstep(0.55, 1.0, s01)
		# lent et ample plutôt que vibrant (le tremblement rapide était fatigant)
		var amp := player.planing * (s01 * 0.008 + hi * 0.012) + _impulse * 0.12 + player.chatter * 0.006
		shake = Vector3(shake_noise.get_noise_2d(_shake_t * 9.0, 0.0), shake_noise.get_noise_2d(0.0, _shake_t * 9.0), 0.0) * amp
	_impulse = maxf(_impulse - dt * 2.5, 0.0)
	if _slam > 0.01:
		# rebonds secs et rapides, puis tremblement qui s'éteint
		_slam_t += dt
		var env := exp(-_slam_t * 4.5)
		var b := sin(_slam_t * 34.0) * env * 0.09 * _slam
		shake += Vector3(sin(_slam_t * 51.0) * 0.05, b - absf(b) * 0.4, cos(_slam_t * 43.0) * 0.03) * _slam * env * 2.0
		if env < 0.02:
			_slam = 0.0
	# ressort de la plongée à la réception
	_dip_v += (-_dip * 90.0 - _dip_v * 11.0) * dt
	_dip += _dip_v * dt
	# coups de carène : ressort raide et amorti (choc sec, pas de flottement)
	_wet_cd -= dt
	_jolt_v += (-_jolt * 420.0 - _jolt_v * 26.0) * dt
	_jolt += _jolt_v * dt
	_jroll_v += (-_jroll * 300.0 - _jroll_v * 22.0) * dt
	_jroll += _jroll_v * dt
	var jk := 0.35 if mode == 4 else 1.0
	var gp := _pos + shake + Vector3(0, _dip + _jolt * jk, 0)
	# jamais sous l'eau, même avec la plongée de réception et les secousses
	gp.y = maxf(gp.y, waves.sample(gp.x, gp.z, main.time_s).x + 0.3)
	global_position = gp
	_update_underwater(gp)
	if streaks:
		var fast := player.planing * smoothstep(0.35, 1.0, s01)
		# traits de vent : plus nombreux et plus rapides quand le vent forcit (même à
		# l'arrêt on sent le vent fort), et encore plus avec la vitesse de la planche
		var wk := smoothstep(4.0, 18.0, Settings.wind_ms())
		var amt := maxf(fast, wk * 0.55)
		streaks.emitting = Settings.get_q("speed_lines") and amt > 0.05 and player.on_water
		streaks.amount_ratio = clampf(amt, 0.05, 1.0)
		streaks.speed_scale = 1.35 + 1.0 * wk + 0.5 * fast
	# près de l'eau, regard porté loin devant (vers l'horizon)
	var look_yaw := player.yaw + rear_a
	var look := target + Vector3(-sin(look_yaw), 0, -cos(look_yaw)) * (9.0 + s01 * 6.0) + Vector3(0, -0.5, 0)
	if _air > 0.01 and mode == 0:
		# regarde entre le rider et l'eau en dessous : la réception reste visible
		look = look.lerp(player.global_position + Vector3(0, 0.6, 0), 0.35 * _air)
	if mode >= 3:
		# vue embarquée : tourne avec la planche ; la souris permet de regarder autour
		var ly := player.yaw + orbit.x + rear_a
		look = player.global_position + Vector3(0, 0.9 + orbit.y * 6.0, 0) + Vector3(-sin(ly), 0.0, -cos(ly)) * 9.0
		if mode == 4:
			# regard vers l'avant, un peu au vent du mât : la voile reste sur le côté de l'image
			look += Vector3(cos(ly), 0.0, -sin(ly)) * player.side * 1.2 + Vector3(0, -1.4, 0)
	# point visé lissé (relatif au rider : plus de retard qui grandit avec la vitesse) :
	# plus d'à-coups quand la planche tape le clapot
	if mode < 3:
		var lr := look - _anchor
		if _look_rel == Vector3.INF or _look_rel.distance_to(lr) > 30.0:
			_look_rel = lr
		_look_rel = _look_rel.lerp(lr, 1.0 - exp(-3.0 * dt))
		look = _anchor + _look_rel
		_look_s = look
	look_at(look, Vector3.UP)
	if mode == 4 and player.hull != null and (intro == null or not intro.active):
		# POV : la caméra suit le regard du rider, collée à la planche, y compris en looping,
		# vrille ou rotation (orientation complète, pas seulement le cap)
		var hb: Basis = player.hull.global_transform.basis.orthonormalized()
		var want := hb * Basis(Vector3.UP, player.side * 0.12 + orbit.x + rear_a) * Basis(Vector3.RIGHT, -0.16 - 0.06 * smoothstep(6.0, 14.0, player.vh.length()) + orbit.y)
		var qa := Quaternion(_pov_q if _pov_ok else want).normalized()
		_pov_q = Basis(qa.slerp(Quaternion(want.orthonormalized()), 1.0 - exp(-14.0 * dt)))
		_pov_ok = true
		basis = _pov_q
	else:
		_pov_ok = false
	if mode < 3:
		# virage appuyé à pleine vitesse : l'horizon penche un peu avec la planche
		var bk := clampf(-player.yaw_rate * speed * 0.006, -0.07, 0.07) * player.planing
		_cam_bank = lerpf(_cam_bank, bk, 1.0 - exp(-2.5 * dt))
		rotate_object_local(Vector3.FORWARD, _cam_bank + _jroll * 0.05)
	if Settings.get_q("camera_shake"):
		# le choc de carène fait aussi piquer l'image d'un rien
		rotate_object_local(Vector3.RIGHT, _jolt * 0.9 * jk)
	if mode == 3:
		rotate_object_local(Vector3.FORWARD, _bank)
		# caméra fixée sur perche : elle encaisse le clapot (petits coups en tangage)
		rotate_object_local(Vector3.RIGHT, (player.pitch_v * 0.003 + player.chatter * 0.003 * sin(_shake_t * 11.0)))
	if _tumble_t >= 0.0:
		rotate_object_local(Vector3.RIGHT, _tumble_a.x)
		rotate_object_local(Vector3.UP, _tumble_a.y)
		rotate_object_local(Vector3.FORWARD, _tumble_a.z)
	# champ de vision qui s'ouvre fort au planing : c'est lui qui donne la vitesse
	# 56° à l'arrêt -> ~74° lancé à fond : l'eau s'étire sur les bords
	var fov_t := 56.0 + s01 * 4.0 + player.planing * smoothstep(0.2, 1.0, s01) * 14.0
	if mode == 3:
		fov_t = 82.0 + player.planing * s01 * 5.0    # caméra sur perche, grand angle modéré
	elif mode == 4:
		fov_t = 92.0 + player.planing * s01 * 5.0    # POV : large sans déformer
	_surge = maxf(_surge - dt * 1.3, 0.0)
	fov_t += 9.0 * _surge * _surge
	fov = lerpf(fov, fov_t, 1.0 - exp(-(2.5 + 6.0 * _surge) * dt))
	if intro != null and intro.active:
		intro.post(self, dt)

## Intro à l'arrivée en jeu (vue de la baie de loin puis descente derrière le rider) : voir CameraIntro.
var intro: CameraIntro = null
func play_intro(hud: CanvasItem = null) -> void:
	if intro == null:
		intro = CameraIntro.new()
		add_child(intro)
	intro.play(self, hud)
