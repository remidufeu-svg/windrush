extends RefCounted
## Mode WINGFOIL (remi 14 déc.) : aile à main SHOTSAIL (wing_rig.gd) sur la BABOU SKYWING.
## Quand il est actif, ce contrôleur remplace la physique et les visuels du Windsurfer
## (Windsurfer.tick lui passe la main) et tient à jour les champs lus par le HUD, la caméra,
## le son et les IA (pos, yaw, vh, vf, state, twa, awa, side, power, sheet...).
##
## Pilotage (remi 25 déc. : « la même logique que le windfoil ») : barre, écoute, pompage, vol,
## Espace, jibe et virement passent par les fonctions du Windsurfer ; ne restent ici que ce qui est
## propre à la wing :
## - la wing tire aussi vers le haut (elle est tenue en l'air) : elle allège la planche ;
## - contre-gîte : plus la wing tire, plus la planche penche au vent ;
## - remontée sur la planche après une chute, figures (touche Figure) et rotations en l'air.

const WingRig := preload("res://scripts/player/wing_rig.gd")
const Tuning := preload("res://scripts/core/tuning.gd")

const RHO_W := 1025.0
const G := 9.81
const GEAR_KG := 13.0            # planche + foil + wing
const FLOAT_H := -0.07           # planche posée : dessous sous la surface
const BREACH_D := 0.06           # profondeur mini de l'aile du foil avant ventilation
const WING_POW := 1.0            # rendement de la wing par rapport à une voile de même surface
const WING_UP := 0.36            # inclinaison de la traction vers le haut (rad)
const RIDER_CDA := 0.4            # traînée du corps dans le vent (m²)
const FIG_WET := 0.35             # s sur la coque avant de rater une figure (une crête effleurée passe)
const BOTTOM_V := 7.0            # m/s : au-delà, toucher le fond en vol fait chuter
const FRONT_Z := 0.34            # pied avant (repère planche)
const BACK_Z := 0.86             # pied arrière
const JUMP_SWEET := 0.84         # jauge d'appel : zone parfaite
## Pose de navigation (remi 1er janv. 2027, d'après des photos) : la wing est tenue DEVANT le rider, sous
## le vent, mains entre l'épaule et le haut de la tête, bras longs ; elle n'est pas au-dessus de la tête.
const WFH := Vector3(-0.04, 1.5, 0.12)   # main avant en navigation (repère planche, x sous le vent)
const HEEL_K := 0.5              # part de l'ancienne contre-gîte gardée (la planche vole presque à plat)
## Saut : la wing passe à plat au-dessus de la tête, toile vers le bas : elle porte comme un parapente.
const AIR_OVER_RATE := 3.2       # 1/s : montée de la wing au-dessus de la tête
const AIR_OVER_H := Vector3(0.06, 1.98, 0.3)   # main avant, wing au-dessus de la tête
const AIR_LIFT_OVER := 0.76      # part du poids portée au plus, wing au-dessus de la tête et bordée (avant : 0,45)
const AIR_PIVOT := Vector3(0.0, 1.15, 0.6)   # centre des rotations en l'air (repère planche)
const TIP_D := 0.12              # profondeur gardée au-dessus de la pointe d'aile la plus haute, en vol
const HULL_CLEAR := 0.15         # garde mini sous le rail quand la planche est gîtée à fond
const LAND_TOL := 1.0            # écart toléré à la réception (rad) sur chaque rotation, comme en windfoil
const FIG_ACTION := "figure"     # touche Figure (G, LB) : figures de l'étape 3
const FIG_WIN := Vector2(0.72, 0.93)   # 2e appui dans cette zone = figure propre
## Figures au sol / en vol (étape 3) : nom, points, durée (s), vitesse mini (nds, 0 = sur la coque),
## virage ("": aucun, "360", "jibe", "tack"), perte de vitesse (part), fin : changement de côté,
## de pieds (switch) ou de face (toeside).
const FIGS := {
	"flat360": {"name": "360° à plat", "pts": 150, "dur": 4.5, "kts": 0.0, "turn": "360", "loss": 0.1},
	"fly360": {"name": "360° en vol", "pts": 400, "dur": 3.2, "kts": 15.0, "turn": "360", "loss": 0.15},
	"duck_jibe": {"name": "Duck jibe", "pts": 600, "dur": 2.4, "kts": 14.0, "turn": "jibe", "loss": 0.1},
	"duck_tack": {"name": "Duck tack", "pts": 800, "dur": 2.0, "kts": 16.0, "turn": "tack", "loss": 0.05},
	"jibe_toe": {"name": "Jibe toeside", "pts": 500, "dur": 2.4, "kts": 14.0, "turn": "jibe", "loss": 0.1, "toe": true},
	"tack_toe": {"name": "Tack to toeside", "pts": 700, "dur": 2.0, "kts": 16.0, "turn": "tack", "loss": 0.05, "toe": true},
	"jibe_switch": {"name": "Jibe to switch", "pts": 550, "dur": 2.4, "kts": 14.0, "turn": "jibe", "loss": 0.1, "sw": true},
	"wing360": {"name": "360° avec la wing", "pts": 450, "dur": 1.6, "kts": 12.0, "turn": "", "loss": 0.0},
	"nohands360": {"name": "360° sans les mains", "pts": 650, "dur": 1.5, "kts": 12.0, "turn": "", "loss": 0.0},
	"handle_pass": {"name": "Handle pass", "pts": 500, "dur": 1.8, "kts": 12.0, "turn": "", "loss": 0.0},
	"back360": {"name": "Backwinded 360°", "pts": 800, "dur": 3.0, "kts": 15.0, "turn": "360", "loss": 0.2},
	"flaka": {"name": "Flaka", "pts": 1000, "dur": 1.4, "kts": 16.0, "turn": "", "loss": 0.15},
	"feet": {"name": "Changement de pieds", "pts": 200, "dur": 0.8, "kts": 0.0, "turn": "", "loss": 0.0},
}

var w: Windsurfer
var main: Node
var wing: Node3D
var wr: Object = null            # instance WingRig (meta "wing_rig")
var m2 := 5.0                    # surface de la wing
var foil_cm2 := 1500.0
var foil_s := 0.15
var board_l := 85.0
var mass := 88.0

var h := FLOAT_H                 # hauteur du dessous de la planche au-dessus de l'eau
var hv := 0.0
var fly := false
var flag := 1.0                  # wing en drapeau (tenue par la poignée avant) 0..1
var pwr := 0.0                   # traction / poids
var pump_a := 0.0                # animation du pompage 0..1
var _rs := 0.0                   # surface de la mer lissée (hauteur de vol)
var rise := 0.0                  # remontée sur la planche après une chute (0..1)
var drop_msg_cd := 0.0
var _wb := Basis.IDENTITY        # orientation lissée de la wing (repère planche)
var _fh := Vector3.ZERO          # mains lissées
var _bh := Vector3.ZERO
var _init_vis := false
var _pl_side := 0.0              # planche réglée en F4 : bord lissé (-1..1) et part appliquée (0..1)
var _pl_k := 0.0
var _snap := false   # mode réglage en pause : visuels recalés d'un coup, sans sillage ni embruns
var _pitch_v := 0.0
var _sink := 0.0                 # planche descendue (m) pour garder l'aile du foil sous l'eau

# sauts (étape 2)
var charge := 0.0
var _charge_dir := 1.0
var air_t := 0.0
var air_p := 0.0                 # rotation en tangage (+ = nez qui monte : backflip)
var air_r := 0.0                 # rotation autour de l'axe de la planche (loops, + = vers +x)
var air_s := 0.0                 # rotation à plat (360)
var _pv := 0.0
var _rv := 0.0
var _sv := 0.0
var grab := 0.0
var grab_t := 0.0
var air_lift := 0.0
var air_over := 0.0              # 0 wing devant, 1 wing à plat au-dessus de la tête (saut)
var _land_k := 0.0               # jambes qui encaissent la réception, 1 -> 0
var _land_p := 0.0
var _tuck := 0.0                 # m : planche remontée sous le rider en l'air
var _land_age := 9.0
var _air_h0 := 0.0

# figures (étape 3)
var fig := ""
var fig_t := 0.0                 # 0..1 dans la figure
var _fig_press := -1.0
var _fig_yaw0 := 0.0
var _fig_turn := 0.0             # rotation totale signée (rad)
var _fig_side0 := 1.0
var _fig_fail_cd := 0.0
var _fig_wb0 := Basis.IDENTITY   # wing au début de la figure (repère planche)
var _fig_last := ""
var _fig_wet := 0.0              # s passées sur la coque pendant la figure
var _fig_chain := 0.0
var _fig_counts := {}
var toe := false                 # navigation toeside (face tournée)
var sw := false                  # switch (pied arrière devant)
var _toe_t := 0.0
var _toe_n := 0
# vagues : virages détectés sur la face (bottom turn, cutback, snap, re-entry), aerials
var _turn_a := 0.0
var _turn_t := 0.0
var _turn_up0 := 0.0
var _turn_hi := 0.0
var _wave_cd := 0.0
var _toe_wave_t := 0.0
var _air_wave := false

func _init(p_w: Windsurfer) -> void:
	w = p_w
	main = w.main
	preload("res://scripts/core/custom.gd").bus().changed.connect(_on_custom)
	if not InputMap.has_action(FIG_ACTION):
		InputMap.add_action(FIG_ACTION, 0.2)
		var e := InputEventKey.new()
		e.physical_keycode = KEY_G
		InputMap.action_add_event(FIG_ACTION, e)
		var j := InputEventJoypadButton.new()
		j.button_index = JOY_BUTTON_LEFT_SHOULDER
		InputMap.action_add_event(FIG_ACTION, j)

## Matériel imposé par le mode (le joueur garde son écran Matériel pour le windsurf).
static func gear_for(kts: float, kg: float) -> Dictionary:
	# wing : ~6 m² à 12 nds, 5 à 16, 4 à 20, 3 à 26 (75 kg), plus grande si lourd
	# (remi 1er janv. 2027 : une taille en dessous de l'ancien choix, comme sur l'eau)
	var a0 := lerpf(6.0, 4.0, (kts - 12.0) / 8.0) if kts < 20.0 else lerpf(4.0, 3.0, (kts - 20.0) / 6.0)
	var a := clampf(a0, 3.0, 6.0) * clampf(pow(kg / 75.0, 0.6), 0.8, 1.3)
	a = clampf(snappedf(a, 0.5), 2.5, 7.0)
	var fc := 1500.0 if kts >= 14.0 else 1900.0
	var bl := 85.0 if kg < 85.0 else 105.0
	# choix du joueur dans MY RACK (0 = auto)
	if Settings.wing_m2 > 0.0:
		a = Settings.wing_m2
	if Settings.wing_foil_cm2 > 0.0:
		fc = Settings.wing_foil_cm2
	if Settings.wing_board_l > 0.0:
		bl = Settings.wing_board_l
	return {"m2": a, "foil_cm2": fc, "board_l": bl}

## Couleurs de l'onglet WING de RUSHCUSTOM (scripts/ui/custom_wing.gd), sinon livrée d'origine.
func wing_palette() -> Dictionary:
	if not _ai_pal.is_empty():
		return _ai_pal
	return WingRig.saved_palette()

## Wing d'une IA (spots de la Bretagne) : couleurs tirées au sort, puis pose sans physique
## (la cinématique d'AiCrowd donne la position, la vitesse et le cap).
var _ai_pal := {}
func ai_palette(rng: RandomNumberGenerator) -> void:
	var cols := [Color("e8432e"), Color("1f6fd6"), Color("f2b21c"), Color("18a37a"), Color("f4f4f2"), Color("23262e"), Color("e86aa6"), Color("36b9d8")]
	var k := rng.randi_range(0, cols.size() - 1)
	_ai_pal = {"toile": cols[k], "secondaire": cols[(k + rng.randi_range(1, 3)) % cols.size()], "accent": cols[(k + 5) % cols.size()], "boudins": cols[4] if k != 4 else cols[5]}
	build_wing()

func ai_visuals(dt: float, yr: float) -> void:
	w.state = Windsurfer.S.SAILING
	w.app_wind = w.true_wind - w.vh
	var fwd := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw))
	var from_a := -w.app_wind.normalized()
	w.awa = atan2(from_a.dot(Vector3(cos(w.yaw), 0.0, -sin(w.yaw))), from_a.dot(fwd))
	w.sheet = 0.7
	w.yaw_rate = yr
	fly = w.foil_fly > 0.5
	pwr = 0.35 + 0.4 * w.foil_fly
	rise = 1.0
	h = w.pos.y - w.water_h
	_visuals(dt)

func _on_custom(section: String) -> void:
	if section == "wing" and wing != null:
		build_wing()

## Appelé par Windsurfer.apply_gear (planche wingfoil déjà construite).
func on_gear() -> void:
	w.foil = true
	foil_cm2 = Gear.snap_wfoil(float(w.gear_over.get("foil_cm2", 1500.0)))
	foil_s = foil_cm2 / 10000.0
	board_l = float(w.gear_over.get("board_l", 85.0))
	mass = w._rider_kg() + GEAR_KG
	w.mass = mass
	w.area = m2
	# le foil et la wing passent par la physique du windfoil : ses réglages, sans ceux de la voile
	w.foil_cm2 = foil_cm2
	w.foil_s = foil_s
	# aile à 12 cm sous le bout du mât : elle ventile à BREACH_D de la surface
	w.foil_mast = Gear.WFOIL_MAST - 0.12 - BREACH_D + 0.01
	w.bh = 0.5
	w.sail_pow = WING_POW
	w.sail_pump = 1.0
	w.sail_stab = 0.0
	w.sail_weight = 1.0
	if w.rig != null:
		w.rig.visible = false
	build_wing()

func build_wing() -> void:
	if wing != null:
		wing.queue_free()
	wing = WingRig.build(m2, wing_palette())
	wr = wing.get_meta("wing_rig")
	w.hull.add_child(wing)
	_guard_sample()
	_init_vis = false
	_bf_reset()

## Garde de tête : points de la toile, des lattes et du boudin au-dessus du rider (repère wing).
const GUARD_R := 0.18            # m : rayon de la tête (0,115) + marge
var _gd_p := PackedVector3Array()
var _gd_r := PackedFloat32Array()
var _guard := 0.0

func _guard_sample() -> void:
	_gd_p.clear()
	_gd_r.clear()
	var k: float = wr.k
	for i in 21:
		var t := -0.5 + i / 20.0
		for j in 21:
			_gd_p.append((wr.canopy_unit(t, j / 20.0) as Vector3) * k)
			_gd_r.append(0.0)
		_gd_p.append((wr._le_unit(t) as Vector3) * k)
		_gd_r.append(float(wr.le_d(t)) * 0.5 * float(wr.kd))
	for j in 21:
		_gd_p.append((wr.strut_c(j / 20.0) as Vector3) * k)
		_gd_r.append(float(wr.strut_d(j / 20.0)) * 0.5 * float(wr.kd))

## De combien pousser la wing (le long de sa normale) pour que la tête, en c (repère wing), reste dessous.
func _guard_need(c: Vector3) -> float:
	var need := 0.0
	for i in _gd_p.size():
		var q := _gd_p[i]
		var r := GUARD_R + _gd_r[i]
		var l2 := (q.x - c.x) * (q.x - c.x) + (q.z - c.z) * (q.z - c.z)
		if l2 < r * r:
			var v := q.y - c.y
			if v > -0.3:
				need = maxf(need, sqrt(r * r - l2) - v)
	return need

func set_size(a: float) -> void:
	if absf(a - m2) < 0.01 and wing != null:
		return
	m2 = a
	w.area = a
	build_wing()

func free_wing() -> void:
	var bus = preload("res://scripts/core/custom.gd").bus()
	if bus.changed.is_connected(_on_custom):
		bus.changed.disconnect(_on_custom)
	if wing != null:
		wing.queue_free()
		wing = null
	if w.rig != null:
		w.rig.visible = true

func respawn() -> void:
	h = FLOAT_H
	hv = 0.0
	fly = false
	flag = 0.6
	rise = 1.0
	charge = 0.0
	fig = ""
	toe = false
	sw = false
	air_p = 0.0
	air_r = 0.0
	air_s = 0.0
	grab = 0.0
	w.sheet = 0.55
	w.vh = Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * 1.5
	w.vf = 1.5
	w.foil_fly = 0.0
	w._last_ws = main.waves.sample(w.pos.x, w.pos.z, main.time_s)
	w.water_h = w._last_ws.x
	w.pos.y = w.water_h + h
	w.vy = 0.0
	w.hooked = false
	_rs = w.water_h
	_init_vis = false
	_bf_reset()

# ---------------------------------------------------------------------------

func tick(dt: float) -> void:
	var n := clampi(ceili(dt / 0.0185), 1, 3)   # même pas de calcul que le windfoil
	for i in n:
		_step(dt / n)
	w._fall_vib_tick(dt)
	if w.scripted != null:
		w.scripted.settle(w)
	_visuals(dt)

## Planche réglée en F4 (onglet PLANCHE), dans le repère du rider : décalage puis rotation autour
## du pont, au-dessus du mât (l'aile du foil garde sa profondeur à très peu près). Visuel seulement :
## la physique (hauteur de vol, foil) ne la connaît pas. Effacée en douceur en chute et à l'eau.
var _pl_off := Vector3.ZERO      # décalage seul : retiré du bassin, qui sinon suivrait les pieds
func _board_offset(dt: float, tw: Dictionary, body_k: float) -> Transform3D:
	var down := w.state == Windsurfer.S.FALL or w.state == Windsurfer.S.WATER
	var k_t := 0.0 if down else 1.0
	if not _init_vis:
		_pl_side = w.side
		_pl_k = k_t
	else:
		_pl_side = lerpf(_pl_side, w.side, 1.0 - exp(-6.0 * dt))
		_pl_k = lerpf(_pl_k, k_t, 1.0 - exp(-6.0 * dt))
	_pl_off = Vector3(_pl_side * float(tw["p_out"]), float(tw["p_up"]), -float(tw["p_fwd"])) * _pl_k
	var roll := deg_to_rad(float(tw["p_roll"]) + float(tw["p_roll_speed"]) * body_k) * _pl_k
	var pit := deg_to_rad(float(tw["p_pitch"]) + float(tw["p_pitch_speed"]) * body_k) * _pl_k
	var yw := deg_to_rad(float(tw["p_yaw"])) * _pl_k
	var b := Basis(Vector3.UP, -_pl_side * yw) * Basis(Vector3.RIGHT, pit) * Basis(Vector3.BACK, -_pl_side * roll)
	var piv := Vector3(0.0, Gear.deck_y(0.0, Gear.WFOIL_Z), Gear.WFOIL_Z)
	return Transform3D(b, _pl_off + piv - b * piv)

func _step(dt: float) -> void:
	var t: float = main.time_s
	var fwd := Vector3(-sin(w.yaw), 0, -cos(w.yaw))
	var right := Vector3(cos(w.yaw), 0, -sin(w.yaw))
	var wv: Vector2 = main.wind.at(w.pos.x, w.pos.z)
	w.true_wind = Vector3(wv.x, 0, wv.y)
	w.gust = w.true_wind.length() / maxf(Settings.wind_ms(), 0.1)
	w.patch = main.wind.patch01(w.pos.x, w.pos.z)
	w.app_wind = w.true_wind - w.vh
	var va := w.app_wind.length()
	var from_t := -w.true_wind.normalized() if w.true_wind.length() > 0.01 else -fwd
	w.twa = atan2(from_t.dot(right), from_t.dot(fwd))
	var from_a := -w.app_wind / va if va > 0.01 else from_t
	w.awa = atan2(from_a.dot(right), from_a.dot(fwd))
	w.energy.tick(dt)
	w.points_pop = 0
	w.fins_pop = 0
	if w.combo_t > 0.0:
		w.combo_t -= dt
		if w.combo_t <= 0.0:
			w.combo = 1
	drop_msg_cd -= dt
	pump_a = maxf(pump_a - dt * 2.6, 0.0)
	w.flip_anim = maxf(w.flip_anim - dt * w._flip_rate, 0.0)

	var st := w.state
	var riding := st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK
	# --- commandes -----------------------------------------------------------
	w._steer_step(dt)
	var sheet_in := w._sheet_in()
	if st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE:
		_sheet_step(sheet_in, dt)

	# --- wing : même loi d'écoute qu'une voile, tirée un peu vers le haut ---------
	w.sail_force = Vector3.ZERO
	w.flutter = 0.0
	if (st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE) and va > 0.3:
		w.sail_force = w._sail(w.app_wind, va, right)
	elif st == Windsurfer.S.TACK:
		w.flutter = 0.8
	if fig != "" and fig != "feet":
		# wing en drapeau, passée, lâchée ou à contre : elle ne tire plus qu'au début et à la fin
		w.sail_force *= 1.0 - smoothstep(0.0, 0.18, fig_t) * (1.0 - smoothstep(0.82, 1.0, fig_t))
	var pull := w.sail_force.length()
	w.foil_up = pull * sin(WING_UP)
	w.sail_force *= cos(WING_UP)
	# choquée à fond et poussée au-delà : la wing passe à contre et freine
	if st == Windsurfer.S.SAILING and w.sheet <= 0.02 and sheet_in < -0.5:
		w.brake_k = move_toward(w.brake_k, smoothstep(0.45, 0.95, -sheet_in), dt * 1.4)
	else:
		w.brake_k = maxf(w.brake_k - dt * 3.0, 0.0)
	var cap := w._capacity(true, 1.0, w.vh.length())
	if w.brake_k > 0.0 and va > 0.3:
		var fb := minf(0.5 * Windsurfer.RHO * m2 * va * va * 1.15, cap * 1.1) * w.brake_k
		w.sail_force = w.sail_force * (1.0 - w.brake_k) - fwd * fb * clampf(w.vf / 1.5 + 0.35, 0.0, 1.0)
	# rider debout, sans harnais, dans le vent apparent : la pointe reste sous celle du windfoil
	if riding:
		w.sail_force += w.app_wind * (0.5 * Windsurfer.RHO * va * RIDER_CDA)
	pwr = pull / (mass * G)
	w.force_ratio = pull / cap
	var drive := w.sail_force.dot(fwd)
	if st == Windsurfer.S.SAILING:
		drive *= 1.0 - 0.5 * w._over_k()
		_balance(sheet_in, va, dt)
		if w.state != Windsurfer.S.SAILING:
			return

	# --- planche et foil : ceux du windfoil -------------------------------------------
	w.vf = w.vh.dot(fwd)
	var vl := w.vh.dot(right)
	if st == Windsurfer.S.AIR:
		_air_step(dt, va)
		if w.state != Windsurfer.S.AIR:
			return
	else:
		w._foil_forces(dt)
		w.planing = move_toward(w.planing, w.foil_fly, dt * (1.6 if w.foil_fly > w.planing else 2.5))
		var vf := w.vf
		var ff := w.foil_fly
		var wet := (1.0 - ff) * (1.0 - Windsurfer.FOIL_UNLOAD * clampf(w.foil_lift, 0.0, 1.0))
		var drag := w.k_disp * vf * absf(vf) * wet + Windsurfer.LIN_DRAG * vf * lerpf(1.0, 0.3, ff) + w._foil_drag * signf(vf)
		if fig == "":
			drag += absf(w.yaw_rate) * vf * 14.0 * w._b_tdrag * lerpf(1.0, 0.45, ff)
		else:
			drag += mass * absf(vf) * float(FIGS[fig].loss) / float(FIGS[fig].dur)   # perte réglée par figure
		if not riding:
			drag += 60.0 * vf
		w._speed_step(drive, drag, fwd, dt)
		vl += w.sail_force.dot(right) / mass * dt / (1.0 + 0.5 * absf(w.vf))
		vl *= exp(-(2.5 + 1.4 * absf(w.vf)) * w.fin_k * dt)
		if riding:
			_pump(dt)

	# --- direction ---------------------------------------------------------------
	match w.state:
		Windsurfer.S.SAILING:
			if fig != "":
				_fig_steer(dt)
			else:
				var rate := (0.38 + 0.075 * minf(absf(w.vf), 12.0)) * (1.0 + 0.15 * w.planing)
				rate *= (1.0 - 0.35 * w._over_k()) * w._b_turn
				w.yaw_rate = lerpf(w.yaw_rate, w.steer * w.side * rate, 1.0 - exp(-1.7 * dt))
		Windsurfer.S.JIBE:
			w._jibe_steer(dt)
		Windsurfer.S.TACK:
			pass   # cap piloté par _tack_update
		_:
			w.yaw_rate = lerpf(w.yaw_rate, 0.0, 1.0 - exp(-3.0 * dt))
	if w.state != Windsurfer.S.TACK:
		w.yaw += w.yaw_rate * dt
	w.vh = Vector3(-sin(w.yaw), 0, -cos(w.yaw)) * w.vf + Vector3(cos(w.yaw), 0, -sin(w.yaw)) * vl

	# --- manœuvres : jibe et virement du windfoil ----------------------------------
	_fig_fail_cd -= dt
	_fig_chain -= dt
	if w._in_tap(FIG_ACTION):
		_fig_pressed()
	if w._in_tap("manoeuvre") and fig == "" and w.state != Windsurfer.S.AIR:
		w._maneuver_pressed()
	match w.state:
		Windsurfer.S.SAILING:
			if fig != "":
				_fig_update(dt)
				if w.state != Windsurfer.S.SAILING:
					return
			else:
				_side_check()
				_wave_watch(dt)
		Windsurfer.S.JIBE:
			w._jibe_update(dt)
		Windsurfer.S.TACK:
			w._tack_update(dt)
		Windsurfer.S.FALL:
			w.fall_t += dt / 0.9
			if w._fly_landed:
				w._land_t += dt
			if w.fall_t >= 1.0 and w._fly_landed and w._land_t >= w._cr_wait and not w._fall_fading:
				w._fall_fading = true
				if main.has_method("fall_fade"):
					main.fall_fade(_after_fall)
				else:
					_after_fall()
		Windsurfer.S.WATER:
			_water_update(dt)

	# --- saut : Espace tenu fait voler plus haut, le relâcher fait sauter ---------------
	if w.state == Windsurfer.S.SAILING and fig == "":
		if w._in_held("saut"):
			if charge <= 0.0:
				_charge_dir = 1.0
			charge += dt * 1.25 * _charge_dir
			if charge >= 1.0:
				charge = 1.0
				_charge_dir = -1.0
			elif charge <= 0.05 and _charge_dir < 0.0:
				_charge_dir = 1.0
		elif charge > 0.0:
			if fly and w.vf > 3.0:
				_take_off(va)
			charge = 0.0
	else:
		charge = 0.0
	w.jump_charge = charge

	# --- position et hauteur -----------------------------------------------------
	var p_prev := w.pos
	w.pos += w.vh * dt
	if Terrain.is_bretagne() and (w.state == Windsurfer.S.SAILING or w.state == Windsurfer.S.AIR):
		_tremplin(p_prev, va, dt)
	_height_step(dt, t)
	w.max_speed = maxf(w.max_speed, w.vh.length())
	_bottom_check(dt)
	# rochers, pontons, bateaux, éoliennes : mêmes chocs et même mort qu'en windsurf (avant, la wing
	# passait à travers)
	if w.state != Windsurfer.S.FALL:
		w.rock_hit_start(false)
	w._rock_cd -= dt
	w._obstacles(w.vh.length())
	w._wind_farm_check()
	w._coast_watch(dt)

## Écoute : même vitesse, mêmes réflexes et même jibe qu'en windfoil.
func _sheet_step(sheet_in: float, dt: float) -> void:
	if Windsurfer.PadSheet.active(w):
		w.pad_sheet.move(w, dt)
	else:
		w.sheet = clampf(w.sheet + sheet_in * 0.55 * dt, 0.0, 1.0)
		# surchargé, le rider choque un peu tout seul (sauf s'il borde volontairement)
		if w.force_ratio > 1.1 and (sheet_in <= 0.0 or w.force_ratio > 1.4):
			w.sheet = maxf(w.sheet - (w.force_ratio - 1.1) * 1.2 * dt, 0.0)
	w.sheet_max = lerpf(1.0, 0.55, smoothstep(0.55, 1.0, w.power))
	if w.sheet > w.sheet_max:
		w.sheet = move_toward(w.sheet, w.sheet_max, dt * 1.5)
	if w.state == Windsurfer.S.JIBE:
		var sh_t := 0.3 if not w.jibe_flipped else (0.75 if w.flip_anim < 0.5 else 0.45)
		w.sheet = move_toward(w.sheet, minf(sh_t, w.sheet_max), dt * 1.1)

## Chutes en navigation : arraché si on borde dans la surcharge, wing à contre trop longtemps.
func _balance(sheet_in: float, va: float, dt: float) -> void:
	var ok := w._over_k()
	var gust_c := w.gust / (1.0 + Wind.PATCH_WIND * w.patch)
	var pre := 0.0
	if sheet_in > 0.0:
		pre = ok * smoothstep(0.3, 0.6, w.planing) * smoothstep(1.03, 1.08, gust_c) * smoothstep(0.95, 1.05, w.force_ratio)
		pre = maxf(pre, smoothstep(1.7, 2.1, w.force_ratio))
	w._cata_pre = move_toward(w._cata_pre, pre, dt * 4.0)
	if w.force_ratio > 2.1 and sheet_in > 0.0:
		w.over_t += dt
	elif ok > 0.5 and w.planing > 0.5 and gust_c > 1.07 and w.force_ratio > 1.05 and sheet_in > 0.0:
		w.over_t += dt * ok * 0.5
	else:
		w.over_t = maxf(w.over_t - dt * 2.5, 0.0)
	var a := absf(w.awa)
	var backwind := fly and fig == "" and signf(w.awa) != w.side and a > 0.2 and a < PI - 0.3 and va > 2.5 and w.brake_k < 0.1
	w.back_t = w.back_t + dt if backwind else maxf(w.back_t - dt * 2.0, 0.0)
	if w.over_t > Windsurfer.CATA_TIME:
		_crash("catapult", "Arraché ! Choquez quand ça tire")
	elif w.back_t > w._back_limit():
		_crash("back", "Wing à contre : manœuvre")

func _pump(dt: float) -> void:
	w.pump_cd -= dt
	w._pump_msg_cd -= dt
	if fig != "" or not w._in_tap("pomper"):
		return
	if w.energy.exhausted:
		if w._pump_msg_cd <= 0.0:
			w._pump_msg_cd = 2.5
			w.notify.emit("À bout de souffle", "warn")
		return
	if w.pump_cd > 0.0 or not (w.state == Windsurfer.S.SAILING or (w.state == Windsurfer.S.JIBE and w.jibe_flipped)):
		return
	# plus efficace juste sous la vitesse de décollage : c'est là qu'il fait voler
	var near := 1.0 - clampf(absf(w.vf - w._foil_v_to()) / 2.0, 0.0, 1.0)
	w.vf += 0.32 * (1.0 - w.planing * 0.6) * clampf(w.force_ratio * 2.0 + 0.4, 0.4, 1.2) * w.energy.pump_k() * (1.0 + 0.5 * near * (1.0 - w.planing))
	w.energy.pumped()
	w.pump_cd = 0.38
	pump_a = 1.0
	w.sound.emit("pump")

## Hauteur : foil du windfoil (décollage à la vitesse, hauteur tenue par le rider, Espace pour
## monter). h reste la hauteur du dessous de la planche au-dessus de l'eau.
func _height_step(dt: float, t: float) -> void:
	var ws: Vector4 = main.waves.sample(w.pos.x, w.pos.z, t)
	w._last_ws = ws
	var dh := ws.x - w.water_h
	var surf_v := clampf(dh / maxf(dt, 0.001), -7.0, 7.0) if absf(dh) < 0.6 else 0.0
	w.water_h = ws.x
	if w.state == Windsurfer.S.SAILING or w.state == Windsurfer.S.JIBE or w.state == Windsurfer.S.TACK:
		# surface lissée en vitesse : la houle porte la planche, pas le petit clapot
		if absf(_rs - ws.x) > 0.4:
			_rs = ws.x
		var r0 := _rs
		_rs = lerpf(_rs, ws.x, 1.0 - exp(-4.5 * dt))
		var k := 0.75 * smoothstep(3.0, 8.0, w.vh.length())
		var ride := -(0.012 + 0.07 * w._b_sink) * (1.0 - w.planing)
		var rt := maxf(lerpf(ws.x, _rs, k), ws.x - 0.03) + ride
		var sv := clampf(lerpf(surf_v, (_rs - r0) / maxf(dt, 0.001), k), -6.0, 6.0)
		w._foil_vertical(dt, rt, sv)
		h = w.pos.y - ws.x
		hv = w.vy - sv
		fly = w.foil_fly > 0.5
		_fig_wet = _fig_wet + dt if fig != "" and not fly else 0.0
		if _fig_wet > FIG_WET and float(FIGS[fig].kts) > 0.0:
			w.notify.emit("%s : touché" % str(FIGS[fig].name), "warn")
			_fig_end(false)
	else:
		if w.state != Windsurfer.S.AIR:
			h = lerpf(h, FLOAT_H, 1.0 - exp(-4.0 * dt))
			hv = 0.0
		w.pos.y = ws.x + h
		w.vy = hv
		_rs = ws.x
	w.on_water = w.state != Windsurfer.S.AIR and (h < 0.3 or w.foil_depth > 0.0)

## Fond : doucement, la planche retombe sur sa coque ; à pleine vitesse, c'est la chute.
func _bottom_check(dt: float) -> void:
	if w.state != Windsurfer.S.SAILING and w.state != Windsurfer.S.JIBE and w.state != Windsurfer.S.TACK:
		return
	var gnd: float = main.terrain.height_fast(w.pos.x, w.pos.z)
	if gnd <= w.water_h - (Gear.WFOIL_MAST - maxf(h, 0.0)) - 0.05:
		return
	if fly:
		if w.vf > BOTTOM_V:
			if not w._lethal(w.vf, "Le foil a touché le fond"):
				_crash("", "Le foil a touché le fond")
		else:
			w._foil_ground(false)
			fly = false
		return
	w.vf = move_toward(w.vf, 0.0, dt * 4.0)
	# la planche elle-même est au sec : elle ne monte pas sur la terre (avant, la wing glissait sur l'herbe)
	if gnd > w.water_h - 0.12:
		var back := w.pos - w.vh * dt
		if gnd >= main.terrain.height_fast(back.x, back.z):
			w.pos.x = back.x
			w.pos.z = back.z
			w.vf = 0.0
			w.vh = Vector3.ZERO
	if drop_msg_cd <= 0.0:
		w.notify.emit("Pas assez de fond", "warn")
		drop_msg_cd = 4.0

## Avancement du virement (0..1).
func _tack_k() -> float:
	return clampf(w.man_t / maxf(w._tk_dur, 0.1), 0.0, 1.0) if w.state == Windsurfer.S.TACK else 0.0

## Sur la coque, passer face au vent ou vent arrière sans manœuvre fait simplement changer de main.
func _side_check() -> void:
	var s := 1.0 if w.twa >= 0.0 else -1.0
	if fly or s == w.side or absf(w.twa) < 0.25 or absf(w.twa) > PI - 0.25:
		return
	w.side = s
	flag = 1.0

func _crash(kind: String, msg: String) -> void:
	if w.scripted != null:
		return
	fall_start()
	w._fall(kind, msg)

## Début de toute chute, choc contre un obstacle compris : figure, vol et élan remis à zéro.
func fall_start() -> void:
	if fig != "":
		_fig_end(false)
	toe = false
	sw = false
	fly = false
	w.over_t = 0.0
	w.back_t = 0.0
	w._cata_pre = 0.0
	w.foil_fly = 0.0
	w.foil_up = 0.0
	_wf_on = false

## Wing lâchée : elle garde la vitesse du rider, le vent la prend, puis elle se pose sur l'eau, retenue par le leash.
const LEASH := 2.4
var _wf_on := false
var _wf_p := Vector3.ZERO
var _wf_v := Vector3.ZERO
var _wf_b := Basis.IDENTITY

func _wing_fall(dt: float) -> void:
	if not _wf_on:
		_wf_on = true
		_wf_b = wing.global_basis.orthonormalized()
		_wf_p = wing.global_position
		_wf_v = w.vh
	var wh: float = w.main.waves.sample(_wf_p.x, _wf_p.z, w.main.time_s).x + 0.2
	var wet := clampf((wh + 0.15 - _wf_p.y) / 0.3, 0.0, 1.0)
	# grande et légère : le vent l'emporte vite, l'eau la colle ensuite
	_wf_v += (w.true_wind * 0.6 - _wf_v) * (1.0 - exp(-1.6 * (1.0 - wet) * dt))
	_wf_v = _wf_v.lerp(w.true_wind * 0.05, 1.0 - exp(-3.0 * wet * dt))
	_wf_v.y += (-3.5 + 14.0 * wet) * dt
	_wf_v.y *= exp(-(0.8 + 5.0 * wet) * dt)
	_wf_p += _wf_v * dt
	# leash au poignet avant
	var hand: Vector3 = w._fb._lp[0]
	var d := _wf_p - hand
	if d.length() > LEASH:
		var n := d.normalized()
		_wf_p = _wf_p.lerp(hand + n * LEASH, 1.0 - exp(-14.0 * dt))
		var out := (_wf_v - w._fb.v).dot(n)
		if out > 0.0:
			_wf_v -= n * out * (1.0 - exp(-14.0 * dt))
	# nez au vent, toile à plat
	var z := Vector3(w.true_wind.x, 0.0, w.true_wind.z)
	if z.length() > 0.5:
		z = z.normalized()
		var flat := Basis(Vector3.UP.cross(z), Vector3.UP, z).orthonormalized()
		_wf_b = Basis(_wf_b.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), 1.0 - exp(-2.6 * dt)))
	wing.global_transform = Transform3D(_wf_b, _wf_p)

## Après une chute (remi 25 déc.) : plus de relevage, on réapparaît debout sur la planche arrêtée, wing en
## main et en drapeau. Border fait repartir.
func _after_fall() -> void:
	var was_fall := w.state == Windsurfer.S.FALL
	w._fall_reset()
	if not was_fall:
		return
	w.state = Windsurfer.S.SAILING
	h = FLOAT_H
	hv = 0.0
	fly = false
	flag = 1.0
	rise = 0.0
	w.sheet = 0.0
	w.man_t = 0.0
	w.vf = 0.0
	w.vh = Vector3.ZERO
	w.planing = 0.0
	w.foil_fly = 0.0
	w.yaw_rate = 0.0
	w.steer = 0.0
	w.rider.set_fall("", 0.0)

## Dans l'eau : maintenir « border » pour remonter sur la planche (genoux puis debout).
func _water_update(dt: float) -> void:
	w.man_t += dt
	var hold := w._in_held("border")
	if w.man_t > 0.6 and hold:
		rise = minf(rise + dt / 1.5, 1.0)
	else:
		rise = maxf(rise - dt * 0.8, 0.0)
	# la planche se met en travers du vent (wing en drapeau sous le vent)
	var target := w.side * deg_to_rad(95.0)
	var err := wrapf(w.twa - target, -PI, PI)
	w.yaw -= clampf(err * 0.8, -0.6, 0.6) * dt
	if rise >= 1.0:
		w.state = Windsurfer.S.SAILING
		w.sheet = 0.3
		w.vf = 0.6
		flag = 1.0
		w.fly_off = Vector3.ZERO
		w._fly_landed = true
		w.rider.set_fall("", 0.0)
	if w.man_t > 40.0:
		w.died.emit("Trop longtemps à l'eau")

# --- Figures (étape 3) -------------------------------------------------------------------
# Touche Figure (G / LB) + direction au moment de l'appui ; un 2e appui dans la zone haute de
# la jauge = figure propre (comme le freestyle). En vol :
#   G seul : 360° en vol (toeside / switch : changement de pieds)
#   G + haut : duck jibe (vent arrière) ou duck tack (près)
#   G + bas : jibe toeside ou tack to toeside
#   G + gauche / droite : 360° avec la wing
#   G + manœuvre (E) tenue : handle pass
#   harnais (F) + G : 360° sans les mains ; F + G + haut : backwinded 360° ;
#   F + G + bas : jibe to switch ; F + G + gauche / droite : flaka
# Sur la coque : G = 360° à plat. Vagues : bottom turn, cutback, snap, re-entry détectés
# dans les virages sur la face, aerial = saut lancé sur la face, riding toeside sur la face.

func _fig_pick() -> String:
	var ud: float = w._arrow_ud()
	var lr: float = w._arrow_lr()
	var f := w._in_held("harnais")
	var down := absf(w.twa) > deg_to_rad(95.0)
	if not fly:
		return "feet" if (toe or sw) else "flat360"
	if w._in_held("manoeuvre"):
		return "handle_pass"
	if f:
		if absf(lr) > 0.5 and absf(lr) >= absf(ud):
			return "flaka"
		if ud > 0.5:
			return "back360"
		if ud < -0.5:
			return "jibe_switch" if down else "tack_toe"
		return "nohands360"
	if absf(lr) > 0.5 and absf(lr) >= absf(ud):
		return "wing360"
	if ud > 0.5:
		return "duck_jibe" if down else "duck_tack"
	if ud < -0.5:
		return "jibe_toe" if down else "tack_toe"
	return "feet" if (toe or sw) else "fly360"

func _fig_pressed() -> void:
	if fig != "":
		if _fig_press < 0.0:
			_fig_press = fig_t
			if fig_t < 0.45:
				_crash("", "%s lâché trop tôt" % str(FIGS[fig].name))
		return
	if w.state != Windsurfer.S.SAILING or charge > 0.0:
		return
	var id := _fig_pick()
	var m: Dictionary = FIGS[id]
	var kts := w.vh.length() * Windsurfer.MS_TO_KTS
	if float(m.kts) > 0.0 and (not fly or kts < float(m.kts)):
		if _fig_fail_cd <= 0.0:
			_fig_fail_cd = 1.2
			w.notify.emit("%s : %d nds mini en vol" % [str(m.name), int(m.kts)], "warn")
		return
	if w.energy.exhausted:
		if _fig_fail_cd <= 0.0:
			_fig_fail_cd = 1.2
			w.notify.emit("À bout de souffle", "warn")
		return
	w.energy.spend(Energy.MOVE_COST + (Energy.MOVE_REPEAT if id == _fig_last and _fig_chain > 0.0 else 0.0))
	fig = id
	fig_t = 0.0
	_fig_press = -1.0
	_fig_yaw0 = w.yaw
	_fig_side0 = w.side
	_fig_wb0 = _wb
	var tw := absf(w.twa)
	match str(m.turn):
		"360":
			_fig_turn = w.side * TAU          # on abat d'abord : le tour passe par le vent arrière
		"jibe":
			_fig_turn = w.side * 2.0 * (PI - clampf(tw, deg_to_rad(95.0), deg_to_rad(165.0)))
		"tack":
			_fig_turn = -w.side * 2.0 * clampf(tw, deg_to_rad(35.0), deg_to_rad(88.0))
		_:
			_fig_turn = 0.0
	w.sound.emit("sail_flap")

func _fig_steer(dt: float) -> void:
	var m: Dictionary = FIGS[fig]
	var dur := float(m.dur)
	# rotation en cloche (s'engage, tourne, se redresse) : vitesse = dérivée de la courbe
	var target := _fig_turn * (PI * 0.5) * sin(PI * clampf(fig_t, 0.0, 1.0)) / dur
	w.yaw_rate = lerpf(w.yaw_rate, target, 1.0 - exp(-8.0 * dt))

func _fig_update(dt: float) -> void:
	var m: Dictionary = FIGS[fig]
	fig_t += dt / float(m.dur)
	var t_turn := str(m.turn)
	# changement de côté de la wing à mi-figure (jibes, virements)
	if (t_turn == "jibe" or t_turn == "tack") and fig_t >= 0.5 and w.side == _fig_side0:
		w.side = -_fig_side0
	if fig_t >= 1.0:
		_fig_end(true)

func _fig_end(ok: bool) -> void:
	var id := fig
	var m: Dictionary = FIGS[id]
	fig = ""
	if not ok:
		w.side = 1.0 if w.twa >= 0.0 else -1.0
		return
	# cap final exact (la courbe intégrée peut dériver un peu)
	if absf(_fig_turn) > 0.0:
		var want := _fig_yaw0 + _fig_turn
		w.yaw = lerp_angle(w.yaw, want, 0.6)
	w.yaw_rate *= 0.3
	if str(m.turn) == "jibe" or str(m.turn) == "tack":
		w.side = -_fig_side0
	else:
		w.side = _fig_side0
	var clean := _fig_press >= FIG_WIN.x and _fig_press <= FIG_WIN.y
	var n: int = _fig_counts.get(id, 0)
	_fig_counts[id] = n + 1
	var rep_k: float = [1.0, 0.6, 0.35, 0.2][mini(n, 3)]
	var pts := float(m.pts) * rep_k * (1.3 if clean else 0.8)
	var label: String = str(m.name) + (" propre" if clean else "")
	if id == "feet":
		toe = false
		sw = false
	if bool(m.get("toe", false)):
		toe = true
		_toe_t = 0.0
		_toe_n = 0
	if bool(m.get("sw", false)):
		sw = true
		_toe_t = 0.0
		_toe_n = 0
	# on reborde progressivement après la figure (pas de coup de puissance d'un coup)
	w.sheet = minf(w.sheet, 0.7)
	var bonus := 0
	if _fig_chain > 0.0 and _fig_last != "" and _fig_last != id:
		bonus = 200
		label = str(FIGS[_fig_last].name) + " > " + label
	w._award(int(pts) + bonus, label + " !", "trick", true)
	if not clean:
		w.vf *= 0.85
	_fig_last = id
	_fig_chain = 1.3

## Pente de la face sous la planche, dans le sens de la marche (+ = on monte la vague).
func _wave_face() -> float:
	var ws: Vector4 = w._last_ws
	var g := Vector2(ws.y, ws.z)
	if g.length() < 0.06:
		return 0.0
	return g.length()

func _wave_up() -> float:
	var ws: Vector4 = w._last_ws
	var vh := w.vh
	return ws.y * vh.x + ws.z * vh.z   # > 0 : on grimpe la face

## Vagues : on suit chaque virage appuyé sur une face (angle, durée, monte / descend).
func _wave_watch(dt: float) -> void:
	_wave_cd -= dt
	var on_face := _wave_face() > 0.08
	# navigation toeside (points réguliers), « riding toeside » sur une vague
	if toe or sw:
		_toe_t += dt
		if _toe_t > 5.0 and fly:
			_toe_t = 0.0
			_toe_n += 1
			if _toe_n <= 3:
				w._award(100, "Navigation toeside" if toe else "Navigation en switch", "trick", true)
		if toe and on_face:
			_toe_wave_t += dt
			if _toe_wave_t > 2.5:
				_toe_wave_t = -6.0
				w._award(450, "Riding toeside !", "trick", true)
		else:
			_toe_wave_t = minf(_toe_wave_t, 0.0)
	var yr := absf(w.yaw_rate)
	if yr > 0.55 and (on_face or _turn_t > 0.0):
		if _turn_t <= 0.0:
			_turn_up0 = _wave_up()
			_turn_hi = 0.0
		_turn_t += dt
		_turn_a += w.yaw_rate * dt
		_turn_hi = maxf(_turn_hi, w.water_h)
	elif _turn_t > 0.0 and yr < 0.3:
		var a := absf(_turn_a)
		var up1 := _wave_up()
		var tt := _turn_t
		_turn_t = 0.0
		_turn_a = 0.0
		if _wave_cd > 0.0 or not fly:
			return
		var label := ""
		var pts := 0
		if _turn_up0 < -0.05 and up1 > 0.05 and a > deg_to_rad(55.0):
			label = "Bottom turn"
			pts = 300
		elif _turn_up0 > 0.05 and a > deg_to_rad(95.0) and tt < 1.0:
			if _turn_hi > 0.55:
				label = "Re-entry"
				pts = 600
			else:
				label = "Snap"
				pts = 450
		elif a > deg_to_rad(140.0) and tt >= 1.0:
			label = "Cutback"
			pts = 500
		if label != "":
			_wave_cd = 1.0
			w._award(pts, label + " !", "trick", true)

# --- Sauts ------------------------------------------------------------------------------
# Le foil sort de l'eau avec la planche ; la wing bordée porte (gravité apparente plus
# faible) : on monte bien plus haut qu'en windsurf et on reste plus longtemps en l'air.

func _take_off(va: float) -> void:
	var perfect := charge >= JUMP_SWEET
	var pk := charge * (1.25 if perfect else 1.0)
	# pop des jambes + rebond du foil + traction de la wing (vent apparent)
	var jv := 3.0 + 3.1 * pk * clampf(w.vf / 9.0, 0.5, 1.25) + 0.08 * maxf(va - 8.0, 0.0) * w.sheet
	jv *= w.energy.jump_k()
	w.state = Windsurfer.S.AIR
	hv = maxf(hv, 0.0) + jv
	air_t = 0.0
	air_p = 0.0
	air_r = 0.0
	air_s = 0.0
	_pv = 0.0
	_rv = 0.0
	_sv = 0.0
	grab_t = 0.0
	_air_h0 = h
	_air_wave = _wave_face() > 0.06
	w.max_height = 0.0
	w.air_time = 0.0
	w._splash_at(w.pos, 0.45)
	if w.ai == null:
		w.haptics.take_off(clampf(jv / 6.5, 0.0, 1.0))
	w.sound.emit("pump")
	if perfect:
		w.notify.emit("Appel parfait !", "good")

## Tremplin de l'épave (Bretagne) : la lèvre franchie lance la planche. h est compté au-dessus de
## l'eau : on y ajoute la hauteur de la lèvre, sinon la planche tombait d'un coup au bout.
func _tremplin(p0: Vector3, va: float, dt: float) -> void:
	var kick: float = Terrain.PG_BRETAGNE.tremplin(Vector2(p0.x, p0.z), Vector2(w.pos.x, w.pos.z), dt)
	if kick <= 0.0:
		return
	var sea: float = main.waves.sample(w.pos.x, w.pos.z, main.time_s).x
	h += maxf(w.water_h - sea, 0.0)
	w.water_h = sea
	if w.state == Windsurfer.S.SAILING:
		if fig != "":
			_fig_end(false)
		charge = 0.0
		_take_off(va)
		hv = kick
		_air_h0 = h
		fly = true

func _air_step(dt: float, va: float) -> void:
	air_t += dt
	w.air_time = air_t
	# la wing bordée porte un peu : jusqu'à ~35 % du poids, moins en fin de saut
	var q := 0.5 * Windsurfer.RHO * va * va * m2
	# wing au-dessus de la tête, toile vers le bas (remi 1er janv.) : elle porte bien plus, le saut plane
	air_over = move_toward(air_over, 1.0, AIR_OVER_RATE * dt)
	var lift_max := lerpf(0.45, AIR_LIFT_OVER, smoothstep(0.0, 1.0, air_over))
	air_lift = clampf(q * 1.0 * clampf(w.sheet, 0.2, 1.0) * lerpf(0.4, 1.0, air_over) / (mass * G), 0.0, lift_max) * clampf(1.0 - air_t / 4.5, 0.3, 1.0)
	hv -= G * (1.0 - air_lift) * dt
	h += hv * dt
	w.vf *= exp(-0.1 * dt)
	# hauteur de saut = dessous de la planche au-dessus de l'eau (audit 23 dec : on ajoutait la
	# longueur du mat, ce qui affichait 1,2 m de plus au repos et gonflait les points)
	w.max_height = maxf(w.max_height, h)
	# figures : flèches haut / bas = backflip / frontflip ; gauche / droite = 360 ;
	# harnais (F) + haut / bas = backloop / frontloop ; manœuvre (E) tenue = grab
	var ud: float = w._arrow_ud()
	var lr: float = w._arrow_lr()
	var loop_k := w._in_held("harnais")
	var ak: float = w.energy.air_k()
	# rotation lancée progressivement, arrêtée vite au relâché (le rider se regroupe / s'ouvre)
	var tp := (0.0 if loop_k else ud) * 7.2 * ak
	var tr := (-w.side * ud if loop_k else 0.0) * 6.6 * ak
	var ts := lr * 6.8 * ak
	_pv = lerpf(_pv, tp, 1.0 - exp(-(5.0 if absf(tp) > 0.1 else 9.0) * dt))
	_rv = lerpf(_rv, tr, 1.0 - exp(-(5.0 if absf(tr) > 0.1 else 9.0) * dt))
	_sv = lerpf(_sv, ts, 1.0 - exp(-(4.5 if absf(ts) > 0.1 else 9.0) * dt))
	air_p += _pv * dt
	air_r += _rv * dt
	air_s += _sv * dt
	# touches lâchées : le rider se recale vers la rotation complète la plus proche
	if absf(ud) < 0.1:
		air_p = lerpf(air_p, roundf(air_p / TAU) * TAU + (0.12 if hv > 0.0 else 0.04), 1.0 - exp(-2.2 * dt))
		air_r = lerpf(air_r, roundf(air_r / TAU) * TAU, 1.0 - exp(-2.2 * dt))
	if absf(lr) < 0.1:
		air_s = lerpf(air_s, roundf(air_s / TAU) * TAU, 1.0 - exp(-1.8 * dt))
	var hold_g := w._in_held("manoeuvre")
	grab = move_toward(grab, 1.0 if hold_g else 0.0, dt * 4.0)
	if grab > 0.8:
		grab_t += dt
	if absf(_pv) > 3.0 or absf(_rv) > 3.0 or absf(_sv) > 3.0 or grab > 0.5:
		w.energy.spend(0.32 * dt)
	w.air_rot = maxf(absf(air_p), absf(air_r))
	# réception : l'aile du foil rentre dans l'eau
	if hv < 0.0 and h <= clampf(_air_h0, 0.2, 0.6):
		_land()

func _land() -> void:
	var ep := wrapf(air_p, -PI, PI)
	var er := wrapf(air_r, -PI, PI)
	var es := wrapf(air_s, -PI, PI)
	var np := roundi((air_p - ep) / TAU)
	var nr := roundi((air_r - er) / TAU)
	var ns := roundi((air_s - es) / TAU)
	var vy := hv
	air_p = ep
	air_r = er
	air_s = es
	grab = 0.0
	if absf(ep) > LAND_TOL or absf(er) > LAND_TOL or absf(es) > LAND_TOL * 1.2:
		w.state = Windsurfer.S.SAILING
		_crash("catapult", "Réception ratée")
		return
	# figure réussie
	var names: Array[String] = []
	var pts := 0
	if nr != 0:
		var back := (nr * -int(w.side)) > 0
		names.append(("Double " if absi(nr) > 1 else "") + ("Backloop" if back else "Frontloop"))
		pts += (900 if back else 1100) * absi(nr)
	if np != 0:
		names.append(("Double " if absi(np) > 1 else "") + ("Backflip" if np > 0 else "Frontflip"))
		pts += (1000 if np > 0 else 1200) * absi(np)
	if ns != 0:
		names.append("Jump %d°" % (360 * absi(ns)))
		pts += 600 * absi(ns)
	if grab_t > 0.25:
		names.append("grab")
		pts += 250 + int(grab_t * 300.0)
	var hm := w.max_height
	if _air_wave:
		names.push_front("Aerial")
		pts += 500
	var label := ""
	if names.size() == 1 and names[0] == "Aerial":
		label = "Aerial"
	elif names.is_empty() or (names.size() == 1 and names[0] == "grab"):
		label = "Saut avec grab" if names.size() == 1 else "Petit saut"
		pts += 150 + int(hm * 80.0)
	else:
		label = " + ".join(names)
		pts += int(hm * 80.0)
	w._award(pts, "%s  %.1f m" % [label, hm], "trick", true)
	w._splash_at(w.pos, clampf(0.4 + absf(vy) * 0.08, 0.4, 0.9))
	if w.ai == null:
		w.haptics.land(clampf(absf(vy) / 9.0 + hm * 0.06, 0.25, 1.2), true)
	w.sound.emit("land")
	w.state = Windsurfer.S.SAILING
	# amorti : rien pour un simple retour sur l'eau, genoux bien pliés après un grand saut
	_land_p = clampf(absf(vy) * 0.11, 0.0, 0.9) if absf(vy) > 1.5 else 0.0
	_land_age = 0.0
	# comme en windfoil : on retombe sur l'aile, pas sur la coque ; le régulateur reprend la hauteur
	# (trop lent, l'aile ne porte plus et la planche redescend d'elle-même)
	var bad := clampf((maxf(absf(ep), maxf(absf(er), absf(es))) - 0.2) / 0.6, 0.0, 1.0)
	w.vf *= 0.95 - 0.25 * bad
	fly = true
	w.foil_fly = 1.0
	w._foil_was = true
	hv = maxf(vy * 0.3, -1.5)
	w.vy = hv

# --- Figures et manœuvres : le corps d'abord ------------------------------------------
# remi 1er janv. 2027 : « on traverse encore la voile ». Le corps était tiré par les mains, donc dans la
# toile. Ici on pose les pieds, le bassin et le buste, puis la wing est tenue au bout des bras, le rider
# toujours du côté des poignées (sous la wing) : elle ne peut plus le traverser.
const BF_REACH := 0.47            # des épaules aux poignées, bras levés (m)
const BF_ARM := 0.5             # portée d'une épaule à une poignée tenue
const BF_TORSO := 0.415          # bassin -> épaules (MeshyRider.TORSO_LEN)
const BF_LEGS := 0.84            # longueur des jambes du rider
var _bf := 0.0                   # part de la pose « corps d'abord » (0..1, avant adoucissement)
var _bf_st := -1.0               # appuis : -1 = face à -x, pied droit devant ; 0 = face à l'étrave ; 1 = face à +x
var _bf_hd := 1.0                # mains : 1 = droite sur la poignée avant, -1 = gauche
var _bf_psi := 0.0               # cap de la latte (0 = vers l'arrière), lissé
var _bf_low := 0.35              # genoux pliés, lissé
var _bf_toe := 0.0               # toeside : hanches ouvertes vers l'étrave, buste tourné vers la wing
var _bf_ok := false

func _bf_reset() -> void:
	_bf = 0.0
	_bf_ok = false

## La main tient-elle la poignée i (0 avant, 1 arrière) ? Lu par tools/wing_clip_bench.gd.
func holds(i: int) -> bool:
	if w.state == Windsurfer.S.AIR:
		return i == 0 or grab < 0.02
	if fig == "nohands360":
		return fig_t < 0.05 or fig_t > 0.97
	if i == 0:
		return true
	if fig != "" and _bf_one() > 0.02:
		return false
	return absf(_bf_hd) > 0.98 and flag < 0.5

func _win(a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, fig_t) * (1.0 - smoothstep(c, d, fig_t))

## La planche passe vent arrière ou vent debout : la wing monte au-dessus de la tête avant de changer de côté.
func _bf_cross() -> bool:
	if w.state != Windsurfer.S.SAILING:
		return false
	var d := minf(absf(w.twa), PI - absf(w.twa))
	return d < (0.75 if _bf > 0.0 else 0.55) and (absf(w.yaw_rate) > (0.05 if _bf > 0.0 else 0.2) or signf(w.twa) != w.side)

## Part du temps où la main arrière a lâché (la wing tourne autour de la main avant).
func _bf_one() -> float:
	if fig.begins_with("duck"):
		return _win(0.12, 0.3, 0.72, 0.9)
	if fig == "wing360" or fig == "handle_pass":
		return _win(0.04, 0.16, 0.84, 0.96)
	return smoothstep(0.0, 1.0, grab) if w.state == Windsurfer.S.AIR else 0.0

## Pose du corps et de la wing dans le repère planche. lee : sous le vent, beta : ouverture de la wing.
func _body_first(dt: float, hb: Basis, lee: Vector3, beta: float, ff: Vector3, bf: Vector3, deck: Transform3D) -> Dictionary:
	var st := w.state
	var s := w.side
	var off_feet := toe or sw
	if fig != "" and (bool(FIGS[fig].get("toe", false)) or bool(FIGS[fig].get("sw", false))):
		off_feet = s != _fig_side0      # les pieds ne changent pas, seule la wing passe de l'autre côté
	var st_t := s if (off_feet and fig != "feet") else -s
	var hd_t := s
	if fig == "handle_pass" and fig_t > 0.34 and fig_t < 0.66:
		hd_t = -s       # la main libre reprend la wing derrière la tête
	var on := st != Windsurfer.S.FALL and st != Windsurfer.S.WATER
	if not on or not _bf_ok:
		_bf = 0.0
		_bf_st = st_t
		_bf_hd = hd_t
		_bf_psi = -s * beta
		_bf_toe = 1.0 if off_feet else 0.0
		_bf_ok = true
	on = on and (fig != "" or off_feet or st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK or _bf_st != st_t or _bf_hd != hd_t
		or _bf_cross() or (st == Windsurfer.S.AIR and grab > 0.0))
	_bf = move_toward(_bf, 1.0 if on else 0.0, dt * (3.0 if on else 2.0))
	if _bf <= 0.0:
		_bf_psi = -s * beta
		_bf_low = 0.35
		return {"w": 0.0}
	if _bf > 0.5:
		_bf_st = move_toward(_bf_st, st_t, dt * 2.4)
		_bf_hd = move_toward(_bf_hd, hd_t, dt * 3.4)
	_bf_psi = lerpf(_bf_psi, -s * clampf(beta, 0.35, 1.1), 1.0 - exp(-4.5 * dt))
	var low_t := 0.35
	var tilt := 0.32                 # wing couchée sous le vent (part d'horizontale)
	var back := 0.0
	var psi := _bf_psi
	var reach := BF_REACH
	var tail_y := -0.1
	var hold := Vector3.ZERO         # décalage horizontal de la prise
	var fwd := 0.1
	var s0 := _fig_side0
	if fig.begins_with("duck"):
		# la wing recule au-dessus du rider qui passe dessous : bord de fuite en premier, par l'étrave
		psi += -s0 * TAU * smoothstep(0.15, 0.85, fig_t)
		low_t = lerpf(0.35, 1.0, _win(0.05, 0.35, 0.6, 0.85))
		tail_y = lerpf(-0.1, -0.06, _win(0.1, 0.4, 0.6, 0.9))
		tilt = lerpf(0.32, 0.15, _win(0.1, 0.4, 0.6, 0.9))
	elif fig == "wing360":
		# la wing fait un tour au-dessus de la tête, inclinée, autour de la main avant
		psi += -s0 * TAU * smoothstep(0.12, 0.88, fig_t)
		low_t = 0.55
		tilt = 0.4
	elif fig == "handle_pass":
		# la wing fait le tour de la tête, elle change de main dans le dos
		var a := s0 * TAU * smoothstep(0.1, 0.9, fig_t)
		psi += a
		low_t = 0.5
		tilt = 0.2
		var k := _win(0.05, 0.2, 0.8, 0.95)
		fwd = lerpf(0.1, 0.0, k)
		hold = (Vector3(-s0, 0.0, 0.0) * 0.16).rotated(Vector3.UP, a) * k
	elif fig == "back360":
		back = _win(0.15, 0.35, 0.65, 0.85)
		low_t = 0.5 + 0.2 * sin(PI * fig_t)
	elif fig == "flaka":
		low_t = 0.35 + 0.5 * _win(0.0, 0.1, 0.16, 0.26) + 0.45 * _win(0.25, 0.45, 0.6, 0.78) + 0.55 * _win(0.84, 0.92, 0.94, 1.0)
	elif fig == "nohands360":
		low_t = 0.3
	elif fig != "" and fig != "feet":
		low_t = 0.35 + 0.35 * sin(PI * fig_t)
	elif st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK:
		low_t = 0.5
	elif off_feet:
		tilt = 0.45
	low_t = maxf(low_t, maxf(_land_k, 2.2 * _tuck if st == Windsurfer.S.AIR else 0.0))
	var gr := smoothstep(0.0, 1.0, grab) if st == Windsurfer.S.AIR else 0.0
	low_t = lerpf(low_t, 1.5, gr)
	_bf_low = lerpf(_bf_low, minf(low_t, 1.5), 1.0 - exp(-12.0 * dt))
	# pieds : ils tournent avec les appuis, l'un après l'autre
	var up := Vector3.UP.slerp(hb.inverse() * Vector3.UP, 0.4) if st != Windsurfer.S.AIR else Vector3.UP
	var half := (bf.z - ff.z) * 0.5
	var inv := deck.affine_inverse()
	var c0 := (inv * ff + inv * bf) * 0.5
	var feet: Array[Vector3] = []     # droite, gauche
	var dirs: Array[Vector3] = []
	var dir_s := signf(st_t) if _bf_st != st_t else 0.0
	for i in 2:
		var sd := 1.0 if i == 0 else -1.0
		# le pied arrière part le premier
		var early := 1.0 if sd * dir_s < 0.0 else -1.0
		var q := clampf(_bf_st + dir_s * early * 0.3 * (1.0 - absf(_bf_st)), -1.0, 1.0)
		var an := q * PI * 0.5
		var ps := Vector3(c0.x + sd * 0.15 * cos(an), 0.0, c0.z + sd * half * sin(an))
		ps.y = Gear.deck_y(ps.x, ps.z) + Gear.PAD_H + 0.05 * cos(an) * absf(dir_s)
		feet.append(deck * ps)
		var fv := Vector2(0.78, 0.62).lerp(Vector2(0.97, 0.25), 0.5 + 0.5 * sd * q)
		dirs.append(Vector3(fv.x * sin(an), 0.0, -lerpf(1.0, fv.y, absf(sin(an)))).normalized())
	# bassin et buste
	_bf_toe = move_toward(_bf_toe, 1.0 if off_feet and st_t == _bf_st else 0.0, dt * 2.6)
	var tk := smoothstep(0.0, 1.0, _bf_toe)
	var af := _bf_st * lerpf(1.1, 0.6, tk)
	var face := Vector3(sin(af), 0.0, -cos(af))
	var ac := _bf_st * lerpf(0.85, -0.35, tk)
	if absf(_fig_turn) > 0.0 and fig != "":
		ac -= signf(_fig_turn) * 0.35 * sin(PI * clampf(fig_t, 0.0, 1.0))
	var chest := Vector3(sin(ac), 0.0, -cos(ac))
	var mid := (feet[0] + feet[1]) * 0.5
	mid.y = (deck * Vector3(c0.x, Gear.deck_y(c0.x, c0.z), c0.z)).y
	var lc := lee * (1.0 - 1.6 * back)
	var pel := mid + up * (0.22 + BF_LEGS * lerpf(0.97, 0.62, _bf_low)) - face * (0.05 + 0.1 * minf(_bf_low, 1.0)) - lc * 0.08
	var bup := (up + face * (0.1 + 0.36 * minf(_bf_low, 1.0)) - lc * 0.12).normalized()
	if gr > 0.0:
		# grab : accroupi, buste couché vers l'arrière, la main arrière descend jusqu'au rail au vent
		bup = bup.slerp(Vector3(s * 0.25, 0.42, 0.85).normalized(), gr)
		pel += Vector3(0.0, 0.0, -0.1) * gr
	var ch := pel + bup * BF_TORSO
	# wing : toile du côté opposé au rider, qui reste toujours sous elle
	var wy := (up + lc * tilt).normalized()
	if back > 0.0:
		wy = (up + lee * lerpf(tilt, -0.75, back)).normalized()
	var wz := Vector3(sin(psi), 0.0, cos(psi))
	wz = (wz - wy * wz.dot(wy)).normalized()
	wz = (wz + wy * tail_y).normalized()
	wy = (wy - wz * wy.dot(wz)).normalized()
	var wb := Basis(wy.cross(wz), wy, wz).orthonormalized()
	var h0: Vector3 = wr.call("handle_point", 0)
	var h1: Vector3 = wr.call("handle_point", 1)
	var one := maxf(_bf_one(), 1.0 - absf(_bf_hd))
	one = smoothstep(0.0, 1.0, one)
	var grip := ((h0 + h1) * 0.5).lerp(h0, one)
	var free := 0.0
	var lift := 0.0
	if fig == "nohands360":
		free = _win(0.05, 0.18, 0.84, 0.97)
		lift = 0.25 * free
	var at := ch + wy * (reach + lift) + chest * fwd + hold + Vector3(0.0, 0.0, -0.1 if off_feet else 0.0)
	var xf := Transform3D(wb, at - wb * grip)
	# la wing vient au rider : chaque poignée tenue reste à portée de son épaule
	var left := up.cross(chest).normalized()
	for _i in 8:
		var mv := Vector3.ZERO
		for i in 2:
			var sd := 1.0 if i == 0 else -1.0
			var q := clampf(-_bf_hd * sd, 0.0, 1.0)
			var wq := (1.0 if q <= 0.0 else smoothstep(0.7, 1.0, q) * (1.0 - _bf_one())) * (1.0 - free)
			var d := xf * h0.lerp(h1, smoothstep(0.0, 1.0, q)) - (ch - left * sd * 0.18)
			var v := d.dot(up)
			var hz := d - up * v
			var lim := sqrt(maxf(BF_ARM * BF_ARM - v * v, 0.02))
			if hz.length() > lim:
				mv -= hz.normalized() * (hz.length() - lim) * wq
		xf.origin += mv * 0.6
	# mains : chacune sur sa poignée ; au changement de bord la main arrière rejoint l'avant, puis l'autre recule
	var hands: Array[Vector3] = []    # droite, gauche
	var airs: Array[float] = []       # main lâchée : doigts ouverts
	for i in 2:
		var sd := 1.0 if i == 0 else -1.0
		var q := smoothstep(0.0, 1.0, clampf(-_bf_hd * sd, 0.0, 1.0))      # 0 poignée avant, 1 arrière
		var lp := h0.lerp(h1, q) + Vector3(0.0, -0.2 * sin(PI * q), 0.0)
		lp.z += sd * -0.055 * (1.0 - absf(_bf_hd))
		var gp := xf * lp
		var rest := ch - left * sd * 0.42 + chest * 0.22 - up * 0.1
		var rel := maxf(free, _bf_one() * q)
		airs.append(maxf(rel, sin(PI * q)) if gr <= 0.0 else 0.0)
		if gr > 0.0:
			rest = deck * Vector3(s * 0.2, Gear.deck_y(0.0, 0.8) + 0.05, 0.8)
		hands.append(gp.lerp(rest, smoothstep(0.0, 1.0, rel)))
	var r0 := 0 if s > 0.0 else 1      # main et pied avant = droite quand s > 0
	return {"w": smoothstep(0.0, 1.0, _bf), "pelvis": pel, "up": bup, "face": face, "chest": chest,
		"dirs": [dirs[r0], dirs[1 - r0]], "feet": [feet[r0], feet[1 - r0]], "hands": [hands[r0], hands[1 - r0]], "airs": [airs[r0], airs[1 - r0]],
		"wing": xf, "tan": -wb.z}

# --- Visuels -----------------------------------------------------------------------

func _visuals(dt: float) -> void:
	w.global_position = w.pos
	w.rotation = Vector3(0, w.yaw, 0)
	var fwd := Vector3(-sin(w.yaw), 0, -cos(w.yaw))
	var right := Vector3(cos(w.yaw), 0, -sin(w.yaw))
	var s := w.side
	var st := w.state
	# drapeau : wing choquée, manœuvre, arrêt, dans l'eau
	var flag_t := 0.0
	if st == Windsurfer.S.WATER or st == Windsurfer.S.FALL:
		flag_t = 1.0
	elif st == Windsurfer.S.JIBE:
		# la wing passe en drapeau autour du changement de main, puis se remplit
		flag_t = smoothstep(0.1, 0.5, w.flip_anim) if w.jibe_flipped else smoothstep(-0.7, -0.2, w.jibe_phi)
	elif st == Windsurfer.S.TACK:
		var tk0 := _tack_k()
		flag_t = smoothstep(0.1, 0.4, tk0) * (1.0 - smoothstep(0.65, 0.95, tk0))
	else:
		flag_t = 1.0 - smoothstep(0.08, 0.3, w.sheet)
	flag = move_toward(flag, flag_t, dt * 2.2)
	# assiette et gîte
	var pitch_t := 0.0
	var roll_t := 0.0
	# contre-gîte (remi 14 déc. : « beaucoup plus » avec la vitesse) : la planche se couche au
	# vent avec la vitesse et la puissance ; intensité réglable (Réglages > Jeu > Wingfoil)
	var heel_k := clampf(float(Settings.q.get("wing_heel", 1.0)), 0.0, 2.0)
	var spd_k := smoothstep(3.5, 11.0, w.vf)
	if fly:
		pitch_t = w.foil_pitch   # assiette du régulateur, comme en windfoil
		roll_t = -s * clampf((0.05 + 0.22 * clampf(pwr, 0.0, 1.2) + 0.38 * spd_k) * heel_k * HEEL_K, 0.0, 0.9)
	else:
		var ws: Vector4 = w._last_ws
		# nez qui monte sur la pente qui monte (le signe était inversé : la planche piquait dans la vague)
		pitch_t = atan(ws.y * fwd.x + ws.z * fwd.z) * 0.8
		roll_t = atan(-(ws.y * right.x + ws.z * right.z)) - s * (0.04 * clampf(pwr, 0.0, 1.0) + 0.1 * spd_k) * heel_k
		pitch_t += maxf(w.foil_pitch, 0.0)
	# carve : la planche se couche dans le virage
	roll_t += 0.45 * tanh(w.yaw_rate * 0.32 * clampf(w.vf / 7.0, 0.0, 1.2) / 0.45)
	if fly:
		roll_t = clampf(roll_t, -_heel_max(), _heel_max())
	if st == Windsurfer.S.WATER or st == Windsurfer.S.FALL:
		roll_t = 0.0
	w.pitch = lerp_angle(w.pitch, pitch_t, 1.0 - exp(-4.0 * dt))
	w.roll = lerp_angle(w.roll, roll_t, 1.0 - exp(-3.0 * dt))
	var hb := Basis(Vector3.RIGHT, w.pitch) * Basis(Vector3.BACK, w.roll)
	if st != Windsurfer.S.AIR:
		# après la réception, l'écart restant se résorbe en douceur
		var k := 1.0 - exp(-5.0 * dt)
		air_p = lerpf(air_p, 0.0, k)
		air_r = lerpf(air_r, 0.0, k)
		air_s = lerpf(air_s, 0.0, k)
	var spin_v := air_s
	var hop := 0.0
	if fig == "flaka":
		spin_v += -s * TAU * smoothstep(0.15, 0.85, fig_t)
		hop = 0.9 * sin(PI * fig_t)
	var hb_air := Basis(Vector3.UP, spin_v) * Basis(Vector3.RIGHT, air_p) * Basis(Vector3.BACK, air_r) * hb
	var hx := Transform3D(hb_air, AIR_PIVOT - hb_air * AIR_PIVOT + Vector3(0.0, hop, 0.0))
	var sink_t := _sink_for(hx) if fly and st != Windsurfer.S.AIR and hop <= 0.0 else 0.0
	_sink = lerpf(_sink, sink_t, 1.0 - exp(-(35.0 if sink_t > _sink else 5.0) * dt))
	hx.origin.y -= _sink
	w.hull.transform = hx
	w._update_fin()
	if w._foil_mi != null:
		# découpe à la surface : l'eau au droit du foil, pas sous le rider
		w._foil_mi.set_instance_shader_parameter("water_y", w.pos.y + _sea_y(hx * Vector3(0.0, -Gear.WFOIL_MAST, Gear.WFOIL_Z)))

	# --- wing : orientation dans le repère de cap, puis ramenée au repère planche ---
	Gear.use_shape("wingfoil", board_l)
	# réglages F4 (onglet VOILE en wingfoil) : corps entier reculé / sorti au vent
	var tw: Dictionary = Tuning.wing_of()
	var fz := float(tw["f_back"])
	var fx := s * float(tw["f_out"])
	var ff := Vector3(fx, Gear.deck_y(fx, FRONT_Z + fz) + Gear.PAD_H, FRONT_Z + fz)
	var bf := Vector3(fx, Gear.deck_y(fx, BACK_Z + fz) + Gear.PAD_H, BACK_Z + fz)
	var pw := clampf(pwr, 0.0, 1.0)
	var body_k := clampf(0.5 * spd_k + 0.5 * pw, 0.0, 1.0) * (0.5 if st == Windsurfer.S.AIR else 1.0)
	# réglages F4 (onglet PLANCHE) : planche déplacée et inclinée, pieds dessus
	var deck := _board_offset(dt, tw, body_k)
	ff = deck * ff
	bf = deck * bf
	var aa := absf(w.awa)
	var alpha := minf(w.sheet * 0.42, maxf(aa - 0.12, 0.0))
	var beta := clampf(aa - alpha - 0.18, 0.05, 1.35)
	var zc := Vector3(-s * sin(beta), 0.0, cos(beta))
	var nh := Vector3(-s * cos(beta), 0.0, -sin(beta))
	var th := 0.62 + 0.2 * pw
	var yw := (nh * cos(th) + Vector3.UP * sin(th)).normalized()
	var zw := (zc + Vector3(0, -0.24, 0)).normalized()
	zw = (zw - yw * zw.dot(yw)).normalized()
	var bp := Basis(yw.cross(zw), yw, zw).orthonormalized()
	# drapeau : la wing suit le vent apparent, à plat au-dessus de la tête
	var ad := w.app_wind.normalized() if w.app_wind.length() > 0.3 else w.true_wind.normalized()
	if ad.length() < 0.5:
		ad = Vector3(-s, 0, 0)
	var adl := w.basis.inverse() * ad   # repère de cap
	var lee_w := w.basis.inverse() * w.true_wind
	if fig == "flaka":
		lee_w = lee_w.rotated(Vector3.UP, -spin_v)   # la wing tourne avec le rider mais reste couchée par le vent
	var lee_h := Vector3(lee_w.x, 0.0, lee_w.z).normalized() if Vector2(lee_w.x, lee_w.z).length() > 0.3 else Vector3(-s, 0.0, 0.0)
	var zf := (Vector3(adl.x, 0.0, adl.z).normalized() + Vector3(0, -0.35, 0)).normalized()
	var yf := Vector3.UP + Vector3(s, 0, 0) * 0.35
	yf = (yf - zf * yf.dot(zf)).normalized()
	var bfl := Basis(yf.cross(zf), yf, zf).orthonormalized()
	var bt := Basis(bp.get_rotation_quaternion().slerp(bfl.get_rotation_quaternion(), flag))
	# saut : la wing monte à plat au-dessus de la tête, nez vers l'avant, toile vers le bas
	if st != Windsurfer.S.AIR:
		air_over = move_toward(air_over, 0.0, dt * 2.4)
	_land_age += dt
	_land_k = _land_p * smoothstep(0.0, 0.12, _land_age) * (1.0 - smoothstep(0.2, 0.85, _land_age))
	var ov := smoothstep(0.0, 1.0, air_over) * (1.0 - flag)
	var tuck_t := 0.0
	if st == Windsurfer.S.AIR:
		var near := smoothstep(0.0, 1.5, -hv) * (1.0 - smoothstep(0.8, 2.2, h))
		tuck_t = lerpf(lerpf(0.36, 0.12, near), 0.44, grab)
	_tuck = lerpf(_tuck, tuck_t, 1.0 - exp(-7.0 * dt))
	if ov > 0.001:
		var oz := (zc + Vector3(0.0, -0.1, 0.0)).normalized()
		var oy := (Vector3.UP + nh * 0.18).normalized()
		oy = (oy - oz * oy.dot(oz)).normalized()
		var bo := Basis(oy.cross(oz), oy, oz).orthonormalized()
		bt = Basis(bt.get_rotation_quaternion().slerp(bo.get_rotation_quaternion(), ov))
	# réglages F4 : ouverture, inclinaison au vent, nez de la wing
	bt = Basis(Vector3.UP, s * deg_to_rad(float(tw["w_open"]))) * Basis(Vector3.BACK, -s * deg_to_rad(float(tw["w_tilt"]))) * bt * Basis(Vector3.RIGHT, deg_to_rad(float(tw["w_rake"])))
	# repère planche
	bt = hb.inverse() * bt
	if not _init_vis:
		_wb = bt
	else:
		_wb = Basis(_wb.get_rotation_quaternion().slerp(bt.get_rotation_quaternion(), 1.0 - exp(-7.0 * dt)))
	# mains : poignée avant au-dessus de l'épaule avant, poussée sous le vent par la traction
	var pa := sin(pump_a * PI) * 0.12
	# pose de vol (remi 14 déc.) : bras presque tendus, wing haute devant et sous le vent,
	# le corps tire en arrière au vent (bassin bas, buste droit) au lieu de se plier dessus
	var fh := Vector3(-s * (WFH.x + 0.08 * pw), WFH.y + 0.06 * pw, WFH.z)
	var fh_flag := Vector3(s * 0.02, 1.92, 0.42)
	fh = fh.lerp(Vector3(-s * AIR_OVER_H.x, AIR_OVER_H.y - _tuck, AIR_OVER_H.z), ov)
	fh = fh.lerp(fh_flag, flag) + Vector3(-s * pa, -pa * 0.6, 0.0)
	fh += Vector3(s * float(tw["w_out"]) + fx, float(tw["w_up"]), -float(tw["w_fwd"]) + fz)
	var wpos := fh - _wb * (wr.call("handle_point", 0) as Vector3)
	var bh_w: Vector3 = wpos + _wb * (wr.call("handle_point", 1) as Vector3)
	var bh_rest := Vector3(s * 0.28, 0.98, 0.72)
	var bh := bh_w.lerp(bh_rest, smoothstep(0.55, 0.95, flag))
	if not _init_vis:
		_fh = fh
		_bh = bh
		_init_vis = true
	else:
		_fh = _fh.lerp(fh, 1.0 - exp(-14.0 * dt))
		_bh = _bh.lerp(bh, 1.0 - exp(-10.0 * dt))
	wpos = _fh - _wb * (wr.call("handle_point", 0) as Vector3)
	# la tête ne touche jamais la toile (petites ailes, wing choquée à la sortie d'une manœuvre)
	var gn := 0.0
	if st == Windsurfer.S.SAILING or st == Windsurfer.S.AIR:
		var hd: Vector3 = w.hull.global_transform.affine_inverse() * w.rider.head_global()
		gn = minf(_guard_need(Transform3D(_wb, wpos).affine_inverse() * hd), 0.3)
	_guard = lerpf(_guard, gn, 1.0 - exp(-(20.0 if gn > _guard else 3.0) * dt))
	var gv := _wb.y * _guard
	wpos += gv
	var wxf := Transform3D(_wb, wpos)
	# figures, manœuvres, toeside : corps d'abord, wing tenue autour de lui
	var bw := _body_first(dt, hb, lee_h, beta, ff, bf, deck)
	var bk := float(bw["w"])
	if bk > 0.0:
		wxf = wxf.interpolate_with(bw["wing"], bk)
	if wing != null:
		wing.visible = true
		if st == Windsurfer.S.FALL and w._cr_on:
			_wing_fall(dt)
		elif st == Windsurfer.S.WATER or st == Windsurfer.S.FALL:
			# wing posée sur l'eau, sous le vent, en drapeau
			var k := smoothstep(0.0, 0.6, w.fall_t) if st == Windsurfer.S.FALL else 1.0 - rise
			var lay_b := hb.inverse() * Basis(Vector3.UP, -s * 0.9)   # toile à plat
			var lay_p := hb.inverse() * Vector3(-s * 2.2, -h + 0.25, 0.6)
			wing.transform = Transform3D(_wb, wpos).interpolate_with(Transform3D(lay_b, lay_p), k)
		else:
			wing.transform = wxf

	# --- rider ---
	if not _snap:
		w._fly_update(dt)
	if w.board != null and not w._tb_on:
		w.board.transform = deck
	if fig == "nohands360":
		# le rider lâche la wing (leash au poignet) et fait un tour sur lui-même
		var rph := -s * TAU * smoothstep(0.2, 0.82, fig_t)
		var rc := Vector3(0.0, 0.0, 0.6)
		var rr := Basis(Vector3.UP, rph)
		w.rider.transform = Transform3D(rr, rc - rr * rc) * w.rider.transform
	w.rider.visible = Settings.get_q("rider")
	if st == Windsurfer.S.FALL:
		w.rider.set_fall(w.fall_kind, w.fall_t * Windsurfer.CR_POSE_K)
	elif st == Windsurfer.S.WATER and rise < 0.05:
		w.rider.set_fall("back", 1.0)
	else:
		w.rider.set_fall("", 0.0)
		var crouch := (0.2 if fly else 0.3) + 0.2 * smoothstep(0.5, 1.0, w.foil_lift) * (0.0 if fly else 1.0)
		if st == Windsurfer.S.WATER:
			crouch = lerpf(1.0, 0.3, rise)
		if st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK:
			crouch = maxf(crouch, 0.4)
		if charge > 0.0:
			crouch = maxf(crouch, 0.3 + 0.5 * charge)
		var bh_pose := _bh + gv
		# réception : les genoux encaissent puis se redéplient
		crouch = maxf(crouch, _land_k)
		if st == Windsurfer.S.AIR:
			# pendu sous la wing : jambes groupées en haut du saut, qui se détendent avant l'eau
			crouch = lerpf(lerpf(0.75, 0.35, smoothstep(0.0, 1.2, -hv) * (1.0 - smoothstep(0.6, 1.6, h))), 0.95, grab)
			# grab : la main arrière lâche la wing et attrape le rail au vent
			bh_pose = (_bh + gv).lerp(deck * Vector3(s * 0.2, Gear.deck_y(0.0, 0.62) + 0.06, 0.62), grab)
		# en l'air le rider pend sous la wing et remonte la planche sous lui (genoux au ventre en haut du
		# saut, jambes qui se rallongent avant l'eau) ; à la réception le bassin descend pour encaisser
		var tuck_y := maxf(_land_k * 0.34, _tuck)
		var front := ff
		var back := bf
		var fh_pose := _fh + gv
		if sw or toe:
			# switch / toeside : pied arrière devant (toeside : le corps se retourne avec)
			front = bf
			back = ff
		if fig == "feet":
			var kf := sin(PI * fig_t)
			front = ff.lerp(bf, 0.5 * kf) if not (sw or toe) else bf.lerp(ff, 0.5 * kf)
			crouch = maxf(crouch, 0.5 * kf)
		if bk > 0.0:
			fh_pose = fh_pose.lerp(bw["hands"][0], bk)
			bh_pose = bh_pose.lerp(bw["hands"][1], bk)
			front = front.lerp(bw["feet"][0], bk) if not (sw or toe) else bw["feet"][0]
			back = back.lerp(bw["feet"][1], bk) if not (sw or toe) else bw["feet"][1]
		w.rider.update_pose({
			"dt": dt,   # pas du jeu, pas l'horloge réelle (voir Windsurfer._pdt)
			"side": s,
			"front_foot": front,
			"back_foot": back,
			"deck": deck,
			"front_hand": fh_pose,
			"back_hand": bh_pose,
			"man": "",
			"man_k": 0.0,
			"sheet_pose": clampf(0.35 + 0.65 * w.sheet * (1.0 - flag), 0.0, 1.0),
			"hip_out": clampf(0.25 + 0.6 * pw, 0.0, 1.0) * (1.0 - flag * 0.7),
			"hang": 0.0,
			"pump": pa * 6.0,
			"hooked": false,
			"back_free": smoothstep(0.55, 0.95, flag),
			"tune_wing": true,   # réglages F4 propres au wingfoil
			"crouch": crouch,
			"back_lean": 0.18 * pw,
			# corps sorti au vent avec la vitesse et la puissance (remi 14 déc.), réglable en F4
			"pelvis_add": Vector3(s * (float(tw["b_out"]) + float(tw["b_out_speed"]) * body_k) * (1.0 - 0.6 * ov), -float(tw.get("b_low", 0.0)) - tuck_y, float(tw["b_back"])) * (1.0 - 0.7 * flag) - _pl_off,
			"torso_add": deg_to_rad(float(tw["b_lean"]) + float(tw["b_lean_speed"]) * body_k) * (1.0 - 0.7 * flag),
			"absorb": 0.0,
			# le buste se tord dans le sens de la rotation à plat et contre le roulis / tangage du saut
			"air_twist": clampf(_sv / 6.8, -1.0, 1.0) if st == Windsurfer.S.AIR else 0.0,
			"wing_body": bw,
			"front_air": float(bw["airs"][0]) * bk if bk > 0.0 else 0.0,
			"back_air": float(bw["airs"][1]) * bk if bk > 0.0 else 0.0,
			"front_tan": bw.get("tan", Vector3.ZERO),
			"back_tan": bw.get("tan", Vector3.ZERO),
			"ctr": Vector2(-0.3 * sin(air_r), -0.25 * sin(air_p)) if st == Windsurfer.S.AIR else Vector2.ZERO,
			"land_abs": _land_k,
			"fast_crouch": st == Windsurfer.S.AIR,
			"shake_y": 0.0,
			"tuck": 0.0,
			"cruise": 0.0,
			"harness": [],
			"look_turn": clampf(w.yaw_rate * 0.6, -1.0, 1.0),
			"peer": Vector3.INF,
		})
	w._cast_shadow()
	# sillage : en vol, seul le mât fend l'eau
	if _snap:
		return
	if w.wake:
		w.wake.visible = Settings.get_q("wake")
		w.wake.track(w.pos, Vector3(sin(w.yaw), 0, cos(w.yaw)), w.vh.length() * (0.3 if fly else 1.0), st != Windsurfer.S.WATER, dt)
	if w.spray_fx:
		var emb: bool = Settings.qv("embruns", true)
		var on: bool = emb and not fly and w.vh.length() > 2.0 and (st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK)
		w.spray_fx.tick(dt, on, false, w.vh.length(), 0.3, -s, 0.5, 0.0, 0.0, w.lod)
		w.spray_fx.sync_env(w.ocean_over if w.ocean_over != null else main.get("ocean"), dt)

## Hauteur de l'eau (repère de cap, 0 = w.pos.y) sous le point p, d'après la pente de la vague.
func _sea_y(p: Vector3) -> float:
	var d := w.basis * p
	return w.water_h - w.pos.y + w._last_ws.y * d.x + w._last_ws.z * d.z

## Wing réduite à un triangle (deux oreilles, bord de fuite) pour son ombre sur l'eau.
func shadow_tri() -> PackedVector3Array:
	if wing == null or not wing.is_visible_in_tree():
		return PackedVector3Array([w.pos, w.pos, w.pos])
	var x := wing.global_transform
	var k := sqrt(m2 / 5.0)
	return PackedVector3Array([x * (Vector3(-1.7, 0.44, 0.6) * k), x * (Vector3(1.7, 0.44, 0.6) * k), x * (Vector3(0.0, 0.1, 2.0) * k)])

func _half_span() -> float:
	return 0.5 * sqrt(Gear.WFOIL_AR * foil_s)

## Gîte maxi en vol (rad) : au-delà, le mât est trop court pour garder à la fois la pointe
## d'aile sous l'eau et le rail de la planche au-dessus.
func _heel_max() -> float:
	var b := _half_span() + 0.33
	return acos((TIP_D + HULL_CLEAR) / Vector2(Gear.WFOIL_MAST, b).length()) - atan2(b, Gear.WFOIL_MAST)

## De combien descendre la planche pour que l'aile du foil reste immergée. La gîte tourne autour
## du corps du rider (AIR_PIVOT) : penchée, la planche monte et le foil avec, ce que la hauteur h
## de la physique ne voit pas. Près de la ventilation (BREACH_D) la pointe affleure, puis sort.
func _sink_for(hx: Transform3D) -> float:
	var hs := _half_span()
	var y := -Gear.WFOIL_MAST + 0.02
	var up := -INF
	for p: Vector3 in [Vector3(-hs, y, Gear.WFOIL_Z - 0.25), Vector3(hs, y, Gear.WFOIL_Z - 0.25), Vector3(0.0, y, Gear.WFOIL_Z + 0.36)]:
		var q := hx * p
		up = maxf(up, q.y - _sea_y(q))
	var depth := Gear.WFOIL_MAST - h - 0.12
	return clampf(up + minf(TIP_D, (depth - BREACH_D) * 0.5), 0.0, 0.8)

# --- Aide à l'écran -------------------------------------------------------------------

## Mode réglage (F4), jeu en pause : réapplique tout de suite la wing et la pose du rider.
func tune_refresh() -> void:
	_snap = true
	_visuals(1.0)
	_snap = false

## Aides propres à la wing ; vide : le Windsurfer donne la même aide qu'en windfoil
## (pompage, hauteur, saut, fenêtre de jibe, virement).
func prompt() -> Dictionary:
	if w.state == Windsurfer.S.WATER:
		return {"id": "wing_up", "action": "border", "text": "Maintenez", "fill": rise, "urgent": false}
	if w.state == Windsurfer.S.SAILING and not fly and w.sheet < 0.35 and charge <= 0.0:
		return {"id": "wing_sheet", "action": "border", "text": "Bordez", "fill": w.sheet / 0.35, "urgent": false}
	return {}
