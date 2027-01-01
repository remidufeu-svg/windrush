class_name CameraRig
extends Camera3D

const Tuning := preload("res://scripts/core/tuning.gd")  # réglages des vues (mode réglage F4)
## Caméra à la troisième personne : derrière et au vent du planchiste, recul et champ de vision
## qui augmentent avec la vitesse, tremblement au planing et à la réception, orbite à la souris.

var player: Windsurfer
var waves: WaveField
var main: Node
var mode := 1           # défaut rapprochée. 0 poursuite au vent, 2 côté, 3 embarquée (1 large : plus dans le cycle)
var orbit := Vector2.ZERO
var _pad_look := false         # regard au stick droit en cours (ou en train de revenir)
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
var _jibe_k := 0.0             # 0..1 jibe en cours : recul léger, moins de retard de lacet
var _tack_k := 0.0             # 0..1 virement de bord en cours : la caméra s'écarte et se centre
var _fall_k := 0.0             # 0..1 chute en cours : la caméra garde son angle et vise la planche
var _ride_yaw := 0.0           # cap et bord d'avant la chute : c'est eux que la caméra garde
var _ride_side := 1.0
var _sf_roll := 0.0            # 22 déc. sensation de vitesse sans flou : roulis fin de vibration (vues 1 et 4)
var _sf_k := 0.0               # 0..1 intensité de la sensation de vitesse, lissée
var _sf_alpha := -1.0
# Ondulation de la caméra (remi 1er janv. : ample et douce, jamais de vibration)
const SWAY_HZ := 0.65         # vitesse du bruit de base (avant 5,0) : environ une ondulation par seconde
const SWAY_FAST_HZ := 1.1     # bruit de la sensation de vitesse (avant 9,0)
const SWAY_AMP := 1.8         # amplitude du bruit de base en 3e personne (plus lent, donc plus ample)
const SWAY_POV_POS := 0.2     # part du déplacement gardée en POV
const JOLT_W := 11.0          # rad/s : ressort du coup de carène (avant 20,5 : choc sec à 3,3 Hz)
const JOLT_Z := 0.7           # amortissement : un seul rebond
const JROLL_W := 9.5
const POV_SAIL_POS := 2.2     # raideur du suivi de la tête en navigation (exp : 9 /s ; avant 5,7 = collé)
const POV_SAIL_ROT := 0.45    # part de la raideur du regard gardée en navigation (F4 « smooth » x 0,45)
const POV_FLOOR_RISE := 14.0  # 1/s : le plancher monte en douceur avec la tête (avant : d'un coup)
# Confort en première personne (remi 1er janv. : ses bêta-testeurs ont la nausée en POV). Réglage
# « pov_comfort », coché par défaut : l'horizon reste droit et presque fixe (la planche, la voile et
# les bras bougent dans l'image, pas le monde), le champ de vision respire moins, plus d'ondulation.
const COMFORT_LEVEL := 0.8    # part du tangage et de la gîte de la planche retirée du regard
const COMFORT_FOV := 0.4      # part gardée des ouvertures de champ (vitesse, rafale)
const COMFORT_TUMBLE := 0.25  # part gardée de la vrille de caméra en chute
const COMFORT_LAND := 0.5     # part gardée de la secousse d'atterrissage
var _comfort_pit := 0.0       # assiette moyenne de la planche (rad), très lissée
var _comfort_ok := false
var _comfort := 0.0           # 0..1, fondu du réglage (et coupé en l'air, en chute)
func _pov_comfort() -> bool:
	return mode == 4 and bool(Settings.q.get("pov_comfort", true))
const POV_FLOOR_HARD := 0.035 # m : écart maxi toléré sous le plancher réel (tête masquée en POV)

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
	m.proximity_fade_distance = 2.5
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 4.0
	m.distance_fade_max_distance = 9.0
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
	streaks.amount = 40   # 19 déc. : 120 -> 40, traits de vent presque invisibles (remi : trop chargé)
	streaks.lifetime = 0.4
	streaks.local_coords = true
	streaks.draw_pass_1 = mesh
	streaks.visibility_aabb = AABB(Vector3(-10, -6, -20), Vector3(20, 12, 24))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(5.0, 2.6, 2.0)
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 2.0
	# 23 déc. (remi : flashs devant la caméra) : avant, v 26-40 m/s x 0,45 s = 12-18 m depuis z -15..-9,
	# donc beaucoup de traits traversaient l'objectif. Maintenant ils meurent au plus à ~3 m devant.
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 24.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.7
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.4, Color(1, 1, 1, 0.22))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	streaks.process_material = pm
	streaks.position = Vector3(0, -0.4, -14.0)
	streaks.emitting = false
	add_child(streaks)

var _surge := 0.0
var _look_s := Vector3.INF
var tune_free := false        # mode réglage : caméra libre autour du rider (tête visible)
var fov_add := 0.0            # écran partagé : vue plus haute que large, champ ouvert en plus
var dist_k := 1.0             # écran partagé : recul et hauteur multipliés (vues 0 et 1)
var tune_snap_fov := false    # mode réglage : FOV appliqué sans lissage
var _far := 0.0               # recul dynamique : saut et waterstart, puis retour en douceur
var _rear := false            # vue arrière (touche « derriere » maintenue)

## Coup d'accélérateur (déjaugeage, rafale, descente de vague) : le champ s'ouvre d'un coup
## puis se referme, la caméra recule un peu, sensation d'être aspiré vers l'avant.
func surge(a: float) -> void:
	_surge = clampf(maxf(_surge, a), 0.0, 1.2)

## Atterrissage (remi 25 déc.) : secousse à chaque saut, windsurf et wing, selon la vitesse de
## chute au contact. Détecté ici, au passage en l'air -> posé : toute réception compte, ratée ou non.
const LAND_MIN_AIR := 0.15   # s : en dessous c'est du clapot, pas un saut
var _land_k := 0.0           # force de la secousse en cours, 0 = aucune
var _land_t := 0.0
var _land_ph := 0.0          # phase au hasard : deux réceptions ne se ressemblent pas
var _air_t := 0.0
var _air_vy := 0.0           # vitesse verticale en l'air, image d'avant (m/s)
var _air_y := INF

## Force de la secousse pour une vitesse de chute v (m/s). Sans palier : 3 m/s (petit saut) 0,2 ;
## 6 m/s (2 m) 0,4 ; 10 m/s (5 m) 0,7 ; 14 m/s (10 m) 0,85 ; tend vers 1,2 même de très haut.
static func land_force(v: float) -> float:
	var x := maxf(v, 0.0) * 0.1
	return 0.12 + 1.1 * x * x / (1.0 + x * x)

func _track_landing(in_air: bool, dt: float) -> void:
	var y := player.global_position.y
	if in_air:
		if _air_y != INF and dt > 0.0:
			_air_vy = (y - _air_y) / dt
		_air_y = y
		_air_t += dt
		return
	if _air_t >= LAND_MIN_AIR and not _snap and _air_vy < 0.0:
		var k := land_force(-_air_vy)
		# rebond : une petite réception n'efface pas la grosse secousse encore en cours
		if k > _land_k * exp(-_land_t / _land_tau()):
			_land_k = k
			_land_t = 0.0
			_land_ph = randf() * TAU
	_air_t = 0.0
	_air_vy = 0.0
	_air_y = INF

## Durée : 0,2 s pour un petit saut, 0,35 s pour un très gros (temps d'amortissement).
func _land_tau() -> float:
	return 0.15 + 0.17 * _land_k

## La carène tape une vague de clapot (appelé par Sfx à chaque claquement) : la caméra
## encaisse un petit choc sec, plus franc à grande vitesse.
func hull_slap(k: float) -> void:
	if not Settings.get_q("camera_shake"):
		return
	k = clampf(k, 0.0, 1.3)
	_jolt_v -= k * 0.3
	_jroll_v += randf_range(-1.0, 1.0) * k * 0.2
	# grosse gerbe : quelques gouttes sur l'objectif, rarement, et seulement en 3e personne
	if mode < 3 and k > 0.85 and _wet_cd <= 0.0 and randf() < 0.18 and main != null and main.get("weather") != null:
		_wet_cd = randf_range(6.0, 12.0)
		main.weather.splash_wet(0.16 + 0.1 * (k - 0.85))

## Le corps du rider tape du dur (k 0..1,3, n : normale du choc) : même secousse sèche qu'à l'atterrissage, plus
## forte. En vue subjective, la caméra arrachée rebondit sur l'obstacle au lieu de continuer tout droit.
func body_hit(k: float, n: Vector3) -> void:
	if not Settings.get_q("camera_shake"):
		return
	impulse(k)
	var a := 1.7 * k
	if a > _land_k * exp(-_land_t / _land_tau()):
		_land_k = a
		_land_t = 0.0
		_land_ph = randf() * TAU
	if _tumble_t >= 0.0 and _tumble_t < 1.2:
		var vn := _tumble_v.dot(n)
		if vn < 0.0:
			_tumble_v -= n * vn * 1.3
		_tumble_w += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 5.0 * k

func impulse(a: float) -> void:
	_impulse = maxf(_impulse, a)
	# la caméra encaisse : elle plonge puis remonte
	_dip_v -= a * 0.7

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		orbit.x -= e.relative.x * Settings.mouse_sens * 0.01
		orbit.y = clampf(orbit.y - e.relative.y * Settings.mouse_sens * 0.01, -0.5, 0.9)

## Stick droit : on regarde où il pointe (à fond = presque derrière soi) et la vue revient dès qu'on le lâche.
## Rend vrai tant que c'est lui qui tient l'orbite.
const PAD_LOOK := Vector2(2.5, 0.75)   # rad : regard à fond sur le côté, vers le haut ou le bas
func _pad_orbit(dt: float) -> bool:
	var d := player.pad_dev()
	var v := Windsurfer.Pad.look(d) if d >= 0 else Vector2.ZERO
	if v != Vector2.ZERO:
		_pad_look = true
	if not _pad_look:
		return false
	var t := Vector2(-v.x * PAD_LOOK.x, clampf(v.y * PAD_LOOK.y, -0.5, 0.9))
	orbit = orbit.lerp(t, 1.0 - exp(-(8.0 if v != Vector2.ZERO else 5.0) * dt))
	if v == Vector2.ZERO and orbit.length() < 0.01:
		_pad_look = false
	return true

## Trois vues : poursuite (derrière, décalée au vent), cinéma de côté, embarquée (FPS).
## Vues : poursuite (3e personne), caméra sur perche, POV dans la tête du rider.
const MODES := [0, 1, 4]   # poursuite, rapprochée, POV. CINÉ (5) hors cycle (Ciné Studio intact). Poursuite remise dans le cycle le 23 déc.
func cycle() -> void:
	var i := MODES.find(mode)
	mode = MODES[(i + 1) % MODES.size()]

var _side_s := 1.0

func reset() -> void:
	_side_s = player.side
	_yaw_s = player.yaw
	_tack_k = 0.0
	_jibe_k = 0.0
	_fall_k = 0.0
	_ride_yaw = player.yaw
	_ride_side = player.side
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
	_land_k = 0.0
	_air_t = 0.0
	_air_vy = 0.0
	_air_y = INF

# --- Vue CINÉ (5) : travelling continu autour du rider, angle qui change lentement, plans qui
# s'enchaînent sans coupure (large, moyen, près de l'eau, haut). Pour filmer des vidéos verticales.
# Réglage : CINE_SHOTS = [recul m, hauteur m, FOV, hauteur visée m], CINE_SHOT_S = durée d'un plan.
const CINE_SHOTS := [
	[9.0, 1.8, 52.0, 1.1],
	[5.0, 0.7, 62.0, 0.9],
	[15.0, 5.5, 46.0, 0.8],
	[7.0, 1.3, 56.0, 1.2],
	[11.0, 3.0, 50.0, 1.0],
]
const CINE_SHOT_S := 9.0
var _cine_on := false
var _cine_t := 0.0
var _cine_yaw := 0.0
var _cine_dist := 9.0
var _cine_h := 1.8
var _cine_fov := 52.0
var _cine_lh := 1.1

func _cine(dt: float) -> void:
	var speed := player.vh.length()
	var s01 := clampf(speed / 14.0, 0.0, 1.0)
	var pgp := player.global_position
	if _anchor == Vector3.INF or _anchor.distance_to(pgp) > 25.0:
		_anchor = pgp
	_anchor = Vector3(pgp.x, lerpf(_anchor.y, pgp.y, 1.0 - exp(-4.0 * dt)), pgp.z)
	if not _cine_on or _snap:
		_cine_on = true
		_snap = false
		_cine_t = 0.0
		_cine_yaw = player.yaw
		_look_rel = Vector3.INF
		_rel = Vector3.INF
		_pov_ok = false
	_cine_t += dt
	if not _pad_orbit(dt) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		orbit = orbit.lerp(Vector2.ZERO, 1.0 - exp(-0.8 * dt))
	if "hide_head" in player.rider:
		player.rider.hide_head = false
	# cap du rider très lissé : l'angle ne bouge que doucement quand il vire
	var heading := player.yaw
	if speed > 1.0:
		heading = lerp_angle(player.yaw, atan2(-player.vh.x, -player.vh.z), 0.5)
	_cine_yaw = lerp_angle(_cine_yaw, heading, 1.0 - exp(-0.9 * dt))
	# plan courant, fondu lent vers le suivant (jamais de coupure)
	var shot: Array = CINE_SHOTS[int(_cine_t / CINE_SHOT_S) % CINE_SHOTS.size()]
	var kk := 1.0 - exp(-0.9 * dt)
	_cine_dist = lerpf(_cine_dist, float(shot[0]), kk)
	_cine_h = lerpf(_cine_h, float(shot[1]), kk)
	_cine_fov = lerpf(_cine_fov, float(shot[2]), kk)
	_cine_lh = lerpf(_cine_lh, float(shot[3]), kk)
	# angle autour du rider : balayage lent d'un côté à l'autre, passe par l'avant (0 = derrière)
	var az := 2.3 * sin(_cine_t * 0.075) + 0.25 * sin(_cine_t * 0.21) + orbit.x
	var spd_k := 1.0 - 0.15 * s01   # un peu plus près quand ça va vite
	var hd := sqrt(maxf(_cine_dist * _cine_dist - _cine_h * _cine_h, 1.0)) * spd_k
	var a := _cine_yaw + az
	var want_rel := Vector3(sin(a) * hd, _cine_h, cos(a) * hd)
	if _rel == Vector3.INF:
		_rel = want_rel
	_rel = _rel.lerp(want_rel, 1.0 - exp(-3.0 * dt))
	_pos = _anchor + _rel
	var gp := _pos
	gp.y = maxf(gp.y, waves.sample(gp.x, gp.z, main.time_s).x + 0.35)
	global_position = gp
	_update_underwater(gp)
	if streaks:
		var fast := player.planing * smoothstep(0.35, 1.0, s01)
		streaks.emitting = false   # 20 déc. (remi : traits de vent cheap) : retirés
		streaks.amount_ratio = clampf(fast, 0.05, 1.0)
	# visée : sur le rider, très légèrement devant lui (il avance dans le cadre)
	var fwd := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	var lr := Vector3(0, _cine_lh, 0) + fwd * (0.8 + 1.2 * s01) + (pgp - _anchor)
	if _look_rel == Vector3.INF or _look_rel.distance_to(lr) > 30.0:
		_look_rel = lr
	_look_rel = _look_rel.lerp(lr, 1.0 - exp(-5.0 * dt))
	look_at(_anchor + _look_rel, Vector3.UP)
	rotate_object_local(Vector3.FORWARD, 0.025 * sin(_cine_t * 0.31))   # horizon qui respire à peine
	var fov_t := _cine_fov + s01 * 4.0 + player.planing * smoothstep(0.2, 1.0, s01) * 5.0 + fov_add
	fov = lerpf(fov, fov_t, 1.0 - exp(-2.0 * dt))

var _snap := false
var _pov_q := Basis.IDENTITY
var _pov_ok := false
const POV_HEAD_MARGIN := 0.02    # m au-dessus du sommet de la tête (ou du casque / de la casquette)
const POV_FLOOR_SOFT := 0.07     # m : arrondi du plancher (pas de cassure de hauteur)
const POV_FLOOR_RELEASE := 6.0   # 1/s : le plancher redescend en douceur quand la tête plonge (montée immédiate)
var _pov_floor := -INF           # plancher POV lissé (m, monde)
var _pov_loc := Vector3.ZERO     # POV : position de la caméra dans le repère de la planche, filtrée pendant le virement
var _pov_loc_ok := false
var _pov_tk := 0.0
var _pov_jk := 0.0               # POV : 0..1 passage de la voile en jibe (regard vers le mât)
const POV_JIBE_RATE := 8.0       # 1/s : vitesse du fondu vers le regard « mât » et retour
const POV_JIBE_AIM_H := 1.65     # m : hauteur du point visé sur le mât (repère du gréement)
const POV_JIBE_YAW_MAX := 0.9    # rad : écart maxi du regard par rapport à l'axe de la planche
const POV_JIBE_FAR := 0.55       # m : distance mini comptée jusqu'au mât (angle stable)
const POV_JIBE_TURN := 1.0       # part de l'angle vers le mât
const POV_JIBE_PITCH := -0.08    # rad : regard un peu vers le bas (wishbone et mains dans le cadre)
const POV_JIBE_CLEAR := 0.42     # m : distance mini de l'oeil au mât pendant le passage
const POV_JIBE_EYE_UP := 0.2     # m : l'oeil finit un peu au-dessus (plancher au-dessus de la tête)
const POV_JIBE_POS := 2.5        # raideur du suivi de position pendant le passage (exp : 12 /s ; 5,7 en navigation)
const POV_JIBE_LEVEL := 0.5      # 0..1 : horizon redressé pendant le passage
var _pov_my := 0.0               # POV : cap du regard dans le repère de la planche pendant le virement
var _pov_mp := 0.0               # POV : tangage vers le mât (virement)
var _sail_push := 0.0    # POV : écart lissé qui garde la caméra du côté au vent de la voile

func menu_orbit(dt: float) -> void:
	menu_t += dt * 0.025
	var c := Vector3(60.0, 0.0, -380.0)
	var p := c + Vector3(cos(menu_t) * 420.0, 70.0, sin(menu_t) * 300.0)
	global_position = p
	look_at(Vector3(120.0, 4.0, -300.0), Vector3.UP)
	fov = 60.0

func follow(dt: float) -> void:
	if player == null:
		return
	if intro != null and intro.active:
		intro.pre(self)
	if mode == 5 and not tune_free and (intro == null or not intro.active):
		_cine(dt)
		return
	_cine_on = false
	var speed := player.vh.length()
	var s01 := clampf(speed / 14.0, 0.0, 1.0)
	# valeurs de la vue (code ou mode réglage) ; les vues 2 et 3 (hors cycle) gardent la poursuite
	var tw := 1 if player.is_wing() else 0   # réglages séparés windsurf / wingfoil
	var c: Dictionary = Tuning.cam_of(mode if mode in [0, 1, 4] else 0, tw)
	# chute (remi 26 déc.) : la planche pivote, et après un saut raté en rotation son cap change
	# d'un coup de l'angle déjà tourné en l'air. Avant, la caméra visait devant le nez : elle partait
	# de côté et la planche sortait de l'image. En 3e personne elle garde l'angle qu'elle avait et
	# vise la planche ; reset() la remet derrière le rider pendant le fondu.
	var fallen := player.state_name() == "fall" and mode < 3
	if not fallen:
		_ride_yaw = player.yaw
		_ride_side = player.side
	_fall_k = lerpf(_fall_k, 1.0 if fallen else 0.0, 1.0 - exp(-(5.0 if fallen else 1.5) * dt))
	var heading := player.yaw
	if fallen:
		heading = _yaw_s
	elif speed > 1.0:
		var vel_yaw := atan2(-player.vh.x, -player.vh.z)
		heading = lerp_angle(player.yaw, vel_yaw, 0.5)
	# virages : la caméra suit en souplesse, avec un léger retard qui laisse voir la courbe
	# (POV : valeurs du code, pas celles que le joueur a réglées pour la poursuite)
	var c3: Dictionary = c if mode != 4 else Tuning.CAM_DEFAULTS[0]
	# virement de bord : le planchiste passe face au vent et change de côté. Avant, la caméra
	# restait décalée du mauvais côté (décalage au vent + retard de virage) et regardait loin
	# devant le long d'un cap qui tourne : le rider sortait de l'écran. Pendant le virement elle
	# recule, monte, se recentre derrière lui et le vise ; elle revient doucement ensuite.
	var tacking := player.state_name() == "tack"
	_tack_k = lerpf(_tack_k, 1.0 if tacking else 0.0, 1.0 - exp(-(4.0 if tacking else 1.4) * dt))
	_yaw_s = lerp_angle(_yaw_s, heading, 1.0 - exp(-float(c3["yaw_smooth"]) * (1.0 + 1.2 * _tack_k) * dt))
	# jibe (remi 16 déc.) : la caméra suit l'arc sans se laisser déporter à l'extérieur
	var jibing := player.state_name() == "jibe"
	_jibe_k = lerpf(_jibe_k, 1.0 if jibing else 0.0, 1.0 - exp(-(2.5 if jibing else 1.0) * dt))
	_turn_lag = lerpf(_turn_lag, clampf(player.yaw_rate * float(c3["turn_lag"]), -1.2, 1.2) * (0.0 if fallen else 1.0 - _tack_k) * (1.0 - 0.55 * _jibe_k), 1.0 - exp(-2.0 * dt))
	var in_air := player.state_name() == "air"
	_track_landing(in_air, dt)
	_air = lerpf(_air, 1.0 if in_air else 0.0, 1.0 - exp(-(3.0 if in_air else 1.5) * dt))
	# recul dynamique : on s'éloigne vite au décollage et au waterstart, on revient lentement
	var stn := player.state_name()
	var far_t := 1.0 if in_air else (0.85 if stn in ["water", "waterstart"] else 0.0)
	_far = lerpf(_far, far_t, 1.0 - exp(-(2.6 if far_t > _far else 0.7) * dt))
	if not _pad_orbit(dt) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		orbit = orbit.lerp(Vector2.ZERO, 1.0 - exp(-0.8 * dt))
	# regarder derrière soi (touche maintenue) : caméra retournée d'un coup, dans toutes les vues
	var rear_now := InputMap.has_action("derriere") and player._in_held("derriere") and (intro == null or not intro.active)
	if rear_now != _rear:
		_rear = rear_now
		_snap = true
		_look_s = Vector3.INF
		# bascule instantanée (remi) : le point visé repart aussi d'un coup, sans glisser
		_look_rel = Vector3.INF
		_cam_bank = 0.0
		_pov_ok = false
	var rear_a := PI if _rear else 0.0
	var yaw := _yaw_s + orbit.x + rear_a
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var side_dir := Vector3(cos(yaw), 0, -sin(yaw))
	var target := player.global_position + Vector3(0, float(c3["target_h"]), 0)
	# côté au vent (côté du rider), avec une bascule douce à l'empannage et au virement
	_side_s = lerpf(_side_s, _ride_side, 1.0 - exp(-float(c3["side_smooth"]) * dt))
	# au planing la caméra descend vers l'eau et se rapproche : l'eau défile tout près
	var lowk := player.planing * smoothstep(0.3, 1.0, s01)
	# sensation de vitesse SANS flou (22 déc.) : vues rapprochée (1) et POV (4) seulement, poursuite inchangée.
	# Réglages > Graphismes > Vitesse : champ de vision, vibrations, rapprochement, traits de vent.
	var sf_t := 0.0
	if (mode == 1 or mode == 4) and not tune_free and (intro == null or not intro.active) and Settings.q.get("speed_feel", true):
		sf_t = smoothstep(0.12, 1.0, s01) * (0.4 + 0.6 * player.planing) * (1.0 - 0.8 * _air)
	_sf_k = lerpf(_sf_k, sf_t, 1.0 - exp(-3.0 * dt))
	var sf := _sf_k
	# accélération lissée : un coup de rafale fait décrocher la caméra, elle revient ensuite
	var acc := (speed - _spd_prev) / maxf(dt, 0.001)
	_spd_prev = speed
	_acc_s = lerpf(_acc_s, clampf(acc, -6.0, 6.0), 1.0 - exp(-3.0 * dt))
	var acc_back := clampf(_acc_s * 0.16, -0.35, 0.8) * player.planing
	var desired: Vector3
	# POV : plancher de hauteur = sommet de la tête + marge. Monte immédiatement avec la tête, redescend
	# lentement (la caméra ne suit pas un plongeon de tête en chute, mais reste toujours au-dessus)
	# (calculé dans les trois vues : c'est aussi la place des oreilles, voir hear())
	var pov_floor := -INF
	if mode in MODES and player.rider.visible and player.rider.has_method("head_top_global"):
		var fl_raw: float = player.rider.head_top_global().y + POV_HEAD_MARGIN
		if _snap or _pov_floor == -INF:
			_pov_floor = fl_raw
		elif fl_raw >= _pov_floor:
			# montée lissée (avant : immédiate, la caméra recopiait chaque sursaut de la tête), sans
			# jamais rester à plus de 3,5 cm sous le vrai plancher
			_pov_floor = maxf(lerpf(_pov_floor, fl_raw, 1.0 - exp(-POV_FLOOR_RISE * dt)), fl_raw - POV_FLOOR_HARD)
		else:
			_pov_floor = lerpf(_pov_floor, fl_raw, 1.0 - exp(-POV_FLOOR_RELEASE * dt))
		pov_floor = _pov_floor
	else:
		_pov_floor = -INF
	var cp: Dictionary = c if mode == 4 else Tuning.cam_of(4, tw)
	var pov_at := Vector3.ZERO
	if mode in MODES:
		pov_at = _pov_point(cp, pov_floor, dt)
		_ears_at = pov_at
	match mode:
		0, 1:
			# poursuite (0) et 3e personne rapprochée (1) : mêmes formules, valeurs propres à
			# chaque vue (Tuning, réglables en jeu). Au planing on reste près du rider : le
			# recul ne grandit presque plus avec la vitesse ; légèrement au vent pour voir la
			# voile de trois quarts ; en saut, recul et hauteur pour garder rider, voile et
			# réception dans le cadre
			var dist := float(c["dist"]) + s01 * float(c["dist_speed"]) - float(c["dist_planing"]) * lowk \
					+ acc_back * float(c["acc_back"]) + float(c["air_dist"]) * _air + float(c["far_dist"]) * _far
			var hgt := float(c["height"]) + orbit.y * (4.0 if mode == 0 else 3.0) + s01 * float(c["height_speed"]) \
					- float(c["height_planing"]) * lowk + float(c["air_h"]) * _air + float(c["far_h"]) * _far
			dist += 2.2 * _tack_k + 1.2 * _jibe_k
			dist -= 0.8 * sf * float(Settings.q.get("speed_zoom", 1.0))   # léger rapprochement quand ça va vite
			hgt += 1.0 * _tack_k + 0.5 * _jibe_k
			hgt -= 0.12 * sf * float(Settings.q.get("speed_zoom", 1.0))
			dist *= dist_k
			hgt *= dist_k
			desired = target + back * dist + side_dir * (_side_s * float(c["side"]) * (1.0 - 0.85 * _tack_k) - _turn_lag * float(c["lag_side"])) + Vector3(0, hgt, 0)
		2:
			desired = target + side_dir * player.side * 9.0 + back * 2.0 + Vector3(0, 1.2 + orbit.y * 5.0, 0)
		_:
			# vue embarquée façon GoPro sur perche : derrière et au-dessus de la tête, décalée
			# du côté au vent (côté du rider), assez reculée pour voir rider, voile et planche
			var head: Vector3 = player.rider.head_global() if player.rider.visible else target + Vector3(0, 0.3, 0)
			var fwd_b := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
			var side_b := Vector3(cos(player.yaw), 0, -sin(player.yaw))
			if mode == 4:
				desired = pov_at
			else:
				desired = head - fwd_b * 1.9 + side_b * player.side * 0.95 + Vector3(0, 0.15, 0)
			# caméra fixée au matériel : elle gîte avec la planche
			_bank = lerpf(_bank, -player.roll * 0.8, 1.0 - exp(-6.0 * dt))
	if "hide_head" in player.rider:
		player.rider.hide_head = mode == 4 and (intro == null or not intro.active) and float(c.get("hide_head", 1.0)) > 0.5 and not tune_free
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
		_rel = _rel.lerp(desired - _anchor, 1.0 - exp(-float(c3["follow"]) * dt))
		_pos = _anchor + _rel
	var wh := waves.sample(_pos.x, _pos.z, main.time_s).x
	_pos.y = maxf(_pos.y, wh + float(c3["min_water"]))
	# --- chute : départ de la vrille ---
	var falling := player.state_name() == "fall"
	# la vrille de chute n'a de sens qu'en vue subjective ; en 3e personne on regarde la chute de loin
	if falling and not _was_fall and mode == 4 and Settings.get_q("camera_shake"):
		var sp := clampf(speed / 9.0, 0.4, 1.4)
		_tumble_t = 0.0
		_tumble_w = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized() * randf_range(5.0, 9.0) * sp * (COMFORT_TUMBLE if _pov_comfort() else 1.0)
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
	_sf_roll = 0.0
	if Settings.get_q("camera_shake"):
		_shake_t += dt
		# tremblement léger qui monte avec la vitesse (au-delà de ~20 nds surtout)
		var hi := smoothstep(0.55, 1.0, s01)
		# lent et ample plutôt que vibrant (le tremblement rapide était fatigant)
		# remi 16 déc. : tremblement réduit de moitié ou plus (POV insupportable), vitesse gardée par le FOV et le flou
		var amp := player.planing * (s01 * 0.003 + hi * 0.005) + _impulse * 0.05 + player.chatter * 0.002
		# 23 déc. gros temps : le vent secoue la caméra (léger, présent même à faible vitesse)
		var stk := Settings.storm_fx()
		amp += stk * (0.0012 + 0.0025 * player.planing)
		# en l'air et en jibe : pas de tremblement parasite (seuls les chocs restent)
		amp *= (1.0 - 0.85 * _air) * (1.0 - 0.5 * _jibe_k)
		# remi 1er janv. (« ça vibrote, surtout en première personne ») : plus de vibration rapide. Le bruit
		# tournait à 8 Hz et plus (image qui saccade même à 55 images/s) ; il ondule maintenant à 1 Hz
		# environ, plus ample en 3e personne. En POV la caméra ne bouge presque plus de place : les
		# bras et le wishbone sont à 40 cm de l'oeil, 5 mm d'écart y faisaient sauter l'image de 1°.
		var pos_k := (0.0 if _pov_comfort() else SWAY_POV_POS) if mode == 4 else 1.0
		shake = Vector3(shake_noise.get_noise_2d(_shake_t * SWAY_HZ, 0.0), shake_noise.get_noise_2d(0.0, _shake_t * SWAY_HZ), 0.0) * amp * SWAY_AMP * pos_k * float(c["shake"])
		# vibrations fines de vitesse (22 déc.) : plus rapides que le tremblement de base, proportionnelles à la vitesse
		_sf_roll = 0.0
		if sf > 0.001:
			var kv := float(Settings.q.get("speed_shake", 1.0))
			var t2 := _shake_t * SWAY_FAST_HZ
			var a2 := sf * kv * (0.016 if mode == 1 else 0.006 * pos_k)
			shake += Vector3(shake_noise.get_noise_2d(t2, 31.0), shake_noise.get_noise_2d(47.0, t2), 0.0) * a2
			_sf_roll = shake_noise.get_noise_2d(t2 * 0.7, 83.0) * sf * kv * 0.006
		_sf_roll += shake_noise.get_noise_2d(_shake_t * SWAY_HZ * 0.8, 12.0) * stk * 0.005
		if _pov_comfort():
			_sf_roll = 0.0
	_impulse = maxf(_impulse - dt * 2.5, 0.0)
	# atterrissage : la caméra s'écrase puis remonte, et tremble en position et en angle.
	# POV : même choc, amplitude réduite (les yeux du rider, sinon illisible).
	var land_rot := Vector3.ZERO
	if _land_k > 0.0:
		_land_t += dt
		var env := exp(-_land_t / _land_tau())
		if env < 0.01 or tune_free:
			_land_k = 0.0
		elif Settings.get_q("camera_shake"):
			var a := _land_k * float(c["land_shake"]) * (0.45 if mode == 4 else 1.0) * (COMFORT_LAND if _pov_comfort() else 1.0)
			var t := _land_t
			shake.y -= 0.42 * a * exp(-7.0 * t) * sin(13.0 * t)
			# 1er janv. : secousse deux fois moins rapide (5 Hz au lieu de 11), même course
			shake += Vector3(sin(31.0 * t + _land_ph), 0.8 * sin(37.0 * t + 2.0 * _land_ph), 0.0) * 0.045 * a * env * (SWAY_POV_POS * 2.0 if mode == 4 else 1.0)
			land_rot = Vector3(sin(33.0 * t + _land_ph), 0.5 * sin(27.0 * t + 1.7 * _land_ph), 0.9 * sin(29.0 * t + 0.6 * _land_ph)) \
					* deg_to_rad(1.6) * a * env
			land_rot.x -= deg_to_rad(2.2) * a * exp(-7.0 * t) * sin(13.0 * t)
	# ressort de la plongée à la réception
	_dip_v += (-_dip * 90.0 - _dip_v * 11.0) * dt
	_dip += _dip_v * dt
	# coups de carène : ressort raide et amorti (choc sec, pas de flottement)
	_wet_cd -= dt
	_jolt_v += (-_jolt * JOLT_W * JOLT_W - _jolt_v * 2.0 * JOLT_Z * JOLT_W) * dt
	_jolt += _jolt_v * dt
	_jroll_v += (-_jroll * JROLL_W * JROLL_W - _jroll_v * 2.0 * JOLT_Z * JROLL_W) * dt
	_jroll += _jroll_v * dt
	var jk := (0.12 if mode == 4 else 0.55) * float(c["shake"])
	var gp := _pos + shake + Vector3(0, _dip + _jolt * jk, 0)
	# POV : la caméra ne traverse jamais la voile (en saut la tête colle au gréement) :
	# repoussée du côté au vent du plan de la voile, attaque immédiate, retour progressif
	if mode == 4 and "rig" in player and player.rig != null and is_instance_valid(player.rig) and player.rig.visible and player.rig.has_method("sail_tri"):   # wingfoil : voile cachée, elle ne pousse plus la caméra
		var tri: PackedVector3Array = player.rig.sail_tri()
		var sn := (tri[1] - tri[0]).cross(tri[2] - tri[0])
		if sn.length_squared() > 0.0001:
			sn = sn.normalized()
			var wind_dir: Vector3 = player.rig.global_transform.basis.x * (1.0 if player.side >= 0.0 else -1.0)
			if sn.dot(wind_dir) < 0.0:
				sn = -sn
			var sd := (gp - tri[0]).dot(sn)
			# poids : 1 devant la voile, tombe à 0 un peu au-delà de ses bords (barycentrique)
			var q := gp - sn * sd
			var e0 := tri[1] - tri[0]
			var e1 := tri[2] - tri[0]
			var e2 := q - tri[0]
			var d00 := e0.dot(e0)
			var d01 := e0.dot(e1)
			var d11 := e1.dot(e1)
			var d20 := e2.dot(e0)
			var d21 := e2.dot(e1)
			var den := d00 * d11 - d01 * d01
			var wgt := 0.0
			if absf(den) > 0.000001:
				var bv := (d11 * d20 - d01 * d21) / den
				var bw := (d00 * d21 - d01 * d20) / den
				wgt = smoothstep(-0.1, 0.0, minf(bv, minf(bw, 1.0 - bv - bw)))
			# marge : creux de la toile et plan proche de la caméra
			# jibe (remi 26 déc.) : pendant le passage, le plan de la voile balaie l'oeil et le « côté au
			# vent » change avec le bord : cette poussée téléportait la caméra de 0,6 à 1,3 m devant le
			# mât pendant 2 ou 3 images (image vide). Là, c'est la distance au mât qui protège l'oeil.
			var need_push := maxf(0.0, 0.3 - sd) * wgt * (1.0 - _pov_tk) * (1.0 - _pov_jk)
			if need_push >= _sail_push:
				_sail_push = need_push
			else:
				_sail_push = lerpf(_sail_push, need_push, 1.0 - exp(-7.0 * dt))
			gp += sn * _sail_push
	else:
		_sail_push = 0.0
	# POV : plancher dur après secousses, plongée de réception et poussée de voile
	if mode == 4 and pov_floor > -1e8:
		gp.y = maxf(gp.y, pov_floor)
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
		# 22 déc. : traits de vent très discrets, vues 1 et 4 seulement (avant : coupés partout)
		var kl := float(Settings.q.get("speed_wind", 1.0))
		# 26 déc. (remi : traits de vent moches) : remplacés par les filets de vent de weather.gd, qui
		# suivent le vrai vent ; ceux-ci fonçaient vers la caméra quelle que soit sa direction
		streaks.emitting = false
		var want_a := 0.055 * (0.4 + 1.1 * kl) * (1.0 + 0.6 * Settings.storm_fx())
		if absf(want_a - _sf_alpha) > 0.002:
			_sf_alpha = want_a
			var sm := streaks.draw_pass_1.surface_get_material(0) as StandardMaterial3D
			if sm != null:
				sm.albedo_color.a = want_a
		# sensation de vitesse (sans toucher au champ) : au planing les traits sont plus
		# nombreux, filent plus vite et descendent au ras de l'eau (là où l'oeil lit la vitesse)
		streaks.amount_ratio = clampf(maxf(amt * 0.6, fast), 0.05, 1.0)
		streaks.speed_scale = 1.35 + 1.0 * wk + 1.1 * fast
		streaks.position.y = -0.4 - 0.7 * fast
	# près de l'eau, regard porté loin devant (vers l'horizon)
	var look_yaw := _ride_yaw + rear_a
	var look := target + Vector3(-sin(look_yaw), 0, -cos(look_yaw)) * (float(c3["look_dist"]) + s01 * float(c3["look_dist_speed"])) \
			+ Vector3(cos(look_yaw), 0, -sin(look_yaw)) * _side_s * float(c3["look_side"]) + Vector3(0, float(c3["look_h"]), 0)
	if _tack_k > 0.01 and mode < 3:
		# virement : on vise le rider lui-même (le cap tourne trop vite pour viser devant)
		look = look.lerp(target + Vector3(0, -0.3, 0), 0.75 * _tack_k)
	if _jibe_k > 0.01 and mode < 3:
		# jibe : visée à mi-chemin entre devant et le rider, l'arc reste lisible
		look = look.lerp(target, 0.4 * _jibe_k)
	if _air > 0.01 and mode <= 1:
		# regarde entre le rider et l'eau en dessous : la réception reste visible
		look = look.lerp(player.global_position + Vector3(0, 0.6, 0), 0.35 * _air)
	if _fall_k > 0.01 and mode < 3:
		look = look.lerp(player.global_position + Vector3(0, 0.6, 0), _fall_k)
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
		_look_rel = _look_rel.lerp(lr, 1.0 - exp(-float(c["look_smooth"]) * dt))
		look = _anchor + _look_rel
		_look_s = look
	look_at(look, Vector3.UP)
	if mode in MODES and player.hull != null and (intro == null or not intro.active):
		_pov_look(cp, global_position if mode == 4 else pov_at, rear_a, falling, dt)
		if mode == 4:
			basis = _pov_q
	else:
		_pov_ok = false
	if not mode in MODES:
		_pov_loc_ok = false
	if mode < 3:
		# virage appuyé à pleine vitesse : l'horizon penche un peu avec la planche
		var bk := clampf(-player.yaw_rate * speed * 0.006, -0.07, 0.07) * player.planing * float(c["bank"])
		_cam_bank = lerpf(_cam_bank, bk, 1.0 - exp(-2.5 * dt))
		rotate_object_local(Vector3.FORWARD, _cam_bank + _jroll * 0.02)
		# angles fixes réglés à la main (rotation comptée vers le vent)
		if float(c["yaw"]) != 0.0:
			rotate_object_local(Vector3.UP, deg_to_rad(float(c["yaw"])) * signf(_side_s if _side_s != 0.0 else 1.0) * (1.0 - _tack_k) * (1.0 - _fall_k))
		if float(c["pitch"]) != 0.0:
			rotate_object_local(Vector3.RIGHT, deg_to_rad(float(c["pitch"])))
	if mode in [0, 1, 4] and float(c["roll"]) != 0.0:
		# POV confortable : pas de roulis fixe (celui du jeu, 5° du même côté sur les deux bords, penchait l'horizon)
		rotate_object_local(Vector3.FORWARD, deg_to_rad(float(c["roll"])) * (0.0 if _pov_comfort() else 1.0))
	if _sf_roll != 0.0:
		rotate_object_local(Vector3.FORWARD, _sf_roll)
	if Settings.get_q("camera_shake"):
		# le choc de carène fait aussi piquer l'image d'un rien
		rotate_object_local(Vector3.RIGHT, _jolt * 0.9 * jk)
	if land_rot != Vector3.ZERO:
		rotate_object_local(Vector3.RIGHT, land_rot.x)
		rotate_object_local(Vector3.UP, land_rot.y)
		rotate_object_local(Vector3.FORWARD, land_rot.z)
	if mode == 3:
		rotate_object_local(Vector3.FORWARD, _bank)
		# caméra fixée sur perche : elle encaisse le clapot (petits coups en tangage)
		rotate_object_local(Vector3.RIGHT, (player.pitch_v * 0.0015 + player.chatter * 0.001 * sin(_shake_t * 6.0)))
	if _tumble_t >= 0.0:
		rotate_object_local(Vector3.RIGHT, _tumble_a.x)
		rotate_object_local(Vector3.UP, _tumble_a.y)
		rotate_object_local(Vector3.FORWARD, _tumble_a.z)
	# champ de vision qui s'ouvre fort au planing : c'est lui qui donne la vitesse
	# 56° à l'arrêt -> ~74° lancé à fond : l'eau s'étire sur les bords
	var fov_t := 56.0 + s01 * 4.0 + player.planing * smoothstep(0.2, 1.0, s01) * 14.0
	if mode == 0 or mode == 1:
		fov_t = float(c["fov"]) + s01 * float(c["fov_speed"]) + player.planing * smoothstep(0.2, 1.0, s01) * float(c["fov_planing"])
	elif mode == 3:
		fov_t = 82.0 + player.planing * s01 * 5.0    # caméra sur perche, grand angle modéré
	elif mode == 4:
		fov_t = float(c["fov"]) + player.planing * s01 * float(c["fov_speed"]) * (COMFORT_FOV if _pov_comfort() else 1.0)    # POV : large sans déformer
	var fov_k := COMFORT_FOV if _pov_comfort() else 1.0
	if sf > 0.001:
		fov_t += fov_k * sf * float(Settings.q.get("speed_fov", 1.0)) * (9.0 if mode == 1 else 7.0) * (1.0 + 0.3 * Settings.storm_fx())   # champ qui s'ouvre avec la vitesse (+30 % à 35 nds)
	_surge = maxf(_surge - dt * 1.3, 0.0)
	fov_t += fov_k * float(c["surge_fov"]) * _surge * _surge
	fov_t += fov_add
	if tune_snap_fov:
		fov = fov_t
	else:
		fov = lerpf(fov, fov_t, 1.0 - exp(-(float(c["fov_smooth"]) + 6.0 * _surge) * dt))
	if intro != null and intro.active:
		intro.post(self, dt)

## Place des yeux du rider (vue POV). Calculée dans les trois vues, car on entend toujours depuis là.
## cp : réglages de la vue POV ; pov_floor : plancher de hauteur (-INF sans rider visible).
func _pov_point(cp: Dictionary, pov_floor: float, dt: float) -> Vector3:
	var head: Vector3 = player.rider.head_global() if player.rider.visible \
			else player.global_position + Vector3(0, float(Tuning.CAM_DEFAULTS[0]["target_h"]) + 0.3, 0)
	var fwd_b := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var side_b := Vector3(cos(player.yaw), 0, -sin(player.yaw))
	# POV : dans la tête, décalé vers le bord où se tient le rider (côté au vent)
	# vrai POV : à la place des yeux, la tête du rider est masquée (on ne voit plus
	# l'intérieur du visage), mains, wishbone et planche restent dans le cadre
	# à l'arrêt le rider est collé au gréement : la caméra reste toujours du côté au
	# vent du mât (jamais dans la toile), et recule un peu quand on va lentement
	var slow := 1.0 - smoothstep(2.0, 6.0, player.vh.length())
	var need := float(cp["lat_slow"]) * slow
	# pleine vitesse : un peu plus bas et à gauche pour voir le bras
	var fast := smoothstep(6.0, 14.0, player.vh.length())
	var lat := float(cp["lat"]) + float(cp["lat_fast"]) * fast
	if player.side > 0.0:
		lat = maxf(lat, need)
	else:
		lat = minf(lat, -need)
	# écart au vent à pleine vitesse, symétrique d'un bord à l'autre : dégage l'axe du mât
	lat += float(cp.get("wind_fast", 0.0)) * fast * (1.0 if player.side > 0.0 else -1.0)
	var at := head + fwd_b * (float(cp["fwd"]) + float(cp["fwd_slow"]) * slow) + side_b * lat \
			+ Vector3(0, float(cp["up"]) + float(cp["up_slow"]) * slow + float(cp["up_fast"]) * fast, 0)
	# virement : les écarts réglés pour la navigation (côté au vent, avant / arrière) n'ont
	# plus de sens quand le rider tourne autour du mât : l'oeil est à la place de la tête
	if _pov_tk > 0.0:
		at = at.lerp(head + Vector3(0, 0.06, 0), _pov_tk)
	# jibe, passage de la voile (remi 26 déc. : illisible en POV) : même règle, sinon l'écart
	# au vent change de côté d'un coup avec le bord
	if _pov_jk > 0.0:
		at = at.lerp(head + Vector3(0, 0.06, 0), _pov_jk)
		# le mât penche au-dessus du rider pendant le passage : l'oeil, placé au-dessus de la
		# tête, se retrouvait dans le mât ou dans la toile (image vide, on voyait à travers).
		# Il s'en écarte du côté où se tient le rider, par rapport au pied de mât.
		if player.rig != null:
			var away := head - player.rig.global_position
			away.y = 0.0
			if away.length_squared() > 1e-4:
				away = away.normalized()
				var jm0: Vector3 = player.rig.to_global(Vector3(0, 0.3, player.rig.mast_z(0.3)))
				var jm1: Vector3 = player.rig.to_global(Vector3(0, 4.4, player.rig.mast_z(4.4)))
				for _i in 2:
					var eye_j := at + Vector3(0, POV_JIBE_EYE_UP, 0)
					var jd := eye_j.distance_to(Geometry3D.get_closest_point_to_segment(eye_j, jm0, jm1))
					if jd < POV_JIBE_CLEAR:
						at += away * (POV_JIBE_CLEAR - jd) * _pov_jk
	# remi 22 déc. (virement) : la tête fait le tour du mât, la planche tourne : la position
	# est filtrée dans le repère de la planche (plus de saccades), de moins en moins
	# raide pendant le virement
	if player.hull != null:
		var hbp: Basis = player.hull.global_transform.basis.orthonormalized()
		var loc := hbp.inverse() * (at - player.global_position)
		if not _pov_loc_ok or _snap:
			_pov_loc = loc
		else:
			# navigation : la tête n'est plus recopiée telle quelle (chaque à-coup du corps passait à l'image) ;
			# en l'air et en chute la caméra reste collée (looping, vrille)
			var loose := 1.0 - maxf(_air, 1.0 if player.state_name() in ["fall", "air"] else 0.0)
			_pov_loc = _pov_loc.lerp(loc, 1.0 - exp(-exp(lerpf(lerpf(lerpf(5.7, POV_SAIL_POS, loose), 3.0, _tack_k), POV_JIBE_POS, _pov_jk)) * dt))
		_pov_loc_ok = true
		at = player.global_position + hbp * _pov_loc
	# remi 22 déc. : la caméra reste toujours AU-DESSUS de la tête (jamais au niveau du
	# menton ni dans le buste) ; plancher arrondi pour ne pas casser la hauteur
	if pov_floor > -1e8:
		var dd := at.y - pov_floor
		at.y = pov_floor + 0.5 * (dd + sqrt(dd * dd + POV_FLOOR_SOFT * POV_FLOOR_SOFT))
	return at

## Regard du rider (vue POV), filtré dans _pov_q : l'image en POV, et le sens des oreilles dans les trois vues.
func _pov_look(cp: Dictionary, eye: Vector3, rear_a: float, falling: bool, dt: float) -> void:
	# POV : la caméra suit le regard du rider, collée à la planche, y compris en looping,
	# vrille ou rotation (orientation complète, pas seulement le cap)
	var hb: Basis = player.hull.global_transform.basis.orthonormalized()
	var n_yaw := player.side * deg_to_rad(float(cp["yaw"])) + orbit.x + rear_a
	var n_pit := deg_to_rad(float(cp["pitch"]) + float(cp["pitch_fast"]) * smoothstep(6.0, 14.0, player.vh.length())) + orbit.y
	# virement (remi 26 déc.) : on fait le tour du mât EN LE REGARDANT, donc face à l'arrière de
	# la planche quand on passe devant. Le cap du regard est compté sans repli (0 à un tour
	# complet du même côté) : l'image tourne toujours dans le même sens, sans demi-tour.
	if player.state_name() == "tack":
		var kt: float = player._man_phase()
		var fs: float = player.flip_from_side
		_pov_tk = MeshyRider.tack_weight(kt)
		var ml: Vector3 = hb.inverse() * (player.rig.to_global(Vector3(0, 1.15, 0)) - eye)
		var my := fposmod(fs * atan2(-ml.x, -ml.z) + 0.5, TAU) - 0.5
		if kt < 0.5:
			_pov_my = lerpf(n_yaw, fs * my, _pov_tk)
		else:
			_pov_my = lerpf(fs * TAU + n_yaw, fs * my, _pov_tk)
		_pov_mp = clampf(atan2(ml.y, maxf(Vector2(ml.x, ml.z).length(), 0.3)), -0.7, 0.15)
		n_yaw = _pov_my
	elif _pov_tk > 0.0:
		# virement interrompu : retour au regard normal par le plus court chemin
		_pov_tk = move_toward(_pov_tk, 0.0, 2.5 * dt)
		n_yaw = lerp_angle(n_yaw, _pov_my, smoothstep(0.0, 1.0, _pov_tk))
	n_pit = lerpf(n_pit, _pov_mp + orbit.y, _pov_tk)
	# jibe, passage de la voile (remi 26 déc.) : le regard restait fixé dans l'axe de la planche,
	# décalé du côté du bord : la voile sortait du cadre, l'image restait vide puis la voile
	# revenait de l'autre côté, et l'angle sautait au changement de bord. Pendant le passage on
	# regarde vers le mât, comme le rider (qui fait face au gréement), et l'horizon se redresse à moitié.
	var jk_t := 0.0
	if player.rider is MeshyRider and player.state_name() != "tack":
		# tout le passage : dès que la voile part (flip_anim saute à 1) jusqu'à ce qu'elle soit
		# presque rebordée de l'autre côté, fondu de sortie sur son dernier quart
		jk_t = maxf(smoothstep(0.0, 1.0, float((player.rider as MeshyRider).pov_jibe_weight())), smoothstep(0.0, 0.25, player.flip_anim) if player.state_name() == "jibe" or _pov_jk > 0.0 else 0.0)
	_pov_jk = lerpf(_pov_jk, jk_t, 1.0 - exp(-POV_JIBE_RATE * dt))
	if _pov_jk > 0.001:
		var mlj: Vector3 = hb.inverse() * (player.rig.to_global(Vector3(0, POV_JIBE_AIM_H, 0)) - eye)
		# le mât est à 30-60 cm de l'oeil : viser le point lui-même ferait sauter l'angle de 100° en
		# 0,1 s. On regarde devant, tourné vers le mât comme s'il était à 55 cm au moins.
		var myj := clampf(atan2(-mlj.x, maxf(-mlj.z, POV_JIBE_FAR)) * POV_JIBE_TURN, -POV_JIBE_YAW_MAX, POV_JIBE_YAW_MAX)
		n_yaw = lerp_angle(n_yaw, myj + orbit.x, _pov_jk)
		n_pit = lerpf(n_pit, POV_JIBE_PITCH + orbit.y, _pov_jk)
	# confort : le regard part d'une planche « à plat » (cap seul) ; il reste COMFORT_LEVEL de moins de
	# tangage et de gîte. Rien de changé en l'air, en chute, ni pendant virement et jibe.
	var cf_t := 0.0
	if _pov_comfort() and not falling and player.state_name() != "air":
		cf_t = (1.0 - _air) * (1.0 - clampf(maxf(_pov_tk, _pov_jk), 0.0, 1.0)) * smoothstep(0.3, 0.7, hb.y.y)
	_comfort = lerpf(_comfort, cf_t, 1.0 - exp(-4.0 * dt)) if _pov_ok else cf_t
	if _comfort > 0.001:
		var fz := Vector3(hb.z.x, 0.0, hb.z.z)
		if fz.length_squared() > 0.01:
			# l'assiette moyenne de la planche (nez levé au planing) reste dans le cadrage : seuls ses
			# mouvements sont retirés
			var nose_up := asin(clampf(-hb.z.y, -1.0, 1.0))
			_comfort_pit = lerpf(_comfort_pit, nose_up, 1.0 - exp(-0.5 * dt)) if _comfort_ok else nose_up
			_comfort_ok = true
			var flat := Basis.looking_at(-fz.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, _comfort_pit)
			hb = Basis(Quaternion(hb).slerp(Quaternion(flat), COMFORT_LEVEL * _comfort))
	else:
		_comfort_ok = false
	var want := hb * Basis(Vector3.UP, n_yaw) * Basis(Vector3.RIGHT, n_pit)
	# horizon redressé (F4, 0 = penché comme la planche) : la tête compense la gîte, comme en vrai.
	# Rien en saut, en chute ni tête en bas : là le regard reste collé à la planche.
	var hz := maxf(maxf(float(cp.get("horizon", 0.0)), POV_JIBE_LEVEL * _pov_jk), _comfort) * (1.0 - _air) * smoothstep(0.3, 0.7, want.y.y)
	if hz > 0.0 and not falling:
		want = want * Basis(Vector3.BACK, -atan2(want.x.y, want.y.y) * hz)
	var qa := Quaternion(_pov_q if _pov_ok else want).normalized()
	# navigation : regard plus posé que la planche (elle tangue sur le clapot, la tête compense) ; collé à la
	# planche en l'air, en chute et pendant virement et jibe (réglés à part)
	var stiff := lerpf(POV_SAIL_ROT, 1.0, clampf(maxf(maxf(_air, 1.0 if falling or player.state_name() == "air" else 0.0), maxf(_pov_tk, _pov_jk)), 0.0, 1.0))
	_pov_q = Basis(qa.slerp(Quaternion(want.orthonormalized()), 1.0 - exp(-float(cp["smooth"]) * stiff * dt)))
	_pov_ok = true

# --- Écoute (remi 26 déc.) : le son de la vue POV dans les trois vues. On entend depuis la tête du
# rider, tournée comme son regard, que la caméra soit derrière, tout près ou dans sa tête. Sans ça
# l'écoute est à la caméra : planche et chocs plus faibles, plus sourds et placés ailleurs en 3e personne.
const EARS_BLEND_S := 0.4    # s : passage en douceur entre la tête et la caméra (intro, photo, ralenti d'arrivée)
var _ears: AudioListener3D
var _ears_k := 0.0           # 0 = à la caméra, 1 = dans la tête du rider
var _ears_at := Vector3.ZERO

## À appeler à chaque image après la caméra. on : jeu dans une des trois vues ; sinon on écoute
## depuis la caméra (menus, caméra libre, photo, plans de cinéma). Renvoie le point d'écoute.
func hear(on: bool, dt: float) -> Vector3:
	_ears_k = move_toward(_ears_k, 1.0 if on and _pov_ok else 0.0, dt / EARS_BLEND_S)
	if _ears_k <= 0.0:
		if _ears != null and _ears.is_current():
			_ears.clear_current()
		return global_position
	if _ears == null:
		_ears = AudioListener3D.new()
		_ears.top_level = true
		add_child(_ears)
	var k := smoothstep(0.0, 1.0, _ears_k)
	var q := global_transform.basis.get_rotation_quaternion().slerp(_pov_q.get_rotation_quaternion(), k)
	_ears.global_transform = Transform3D(Basis(q), global_position.lerp(_ears_at, k))
	if not _ears.is_current():
		_ears.make_current()
	return _ears.global_position

## D'où l'on entend en ce moment : la tête du rider en jeu, sinon la caméra.
func heard_from() -> Transform3D:
	return _ears.global_transform if _ears != null and _ears.is_current() else global_transform


## Intro à l'arrivée en jeu (vue de la baie de loin puis descente derrière le rider) : voir CameraIntro.
var intro: CameraIntro = null
func play_intro(hud: CanvasItem = null) -> void:
	if intro == null:
		intro = CameraIntro.new()
		add_child(intro)
	intro.play(self, hud)
