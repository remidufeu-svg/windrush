extends RefCounted
## Mode WINGFOIL (remi 14 déc.) : aile à main SHOTSAIL (wing_rig.gd) sur la BABOU SKYWING.
## Quand il est actif, ce contrôleur remplace la physique et les visuels du Windsurfer
## (Windsurfer.tick lui passe la main) et tient à jour les champs lus par le HUD, la caméra,
## le son et les IA (pos, yaw, vh, vf, state, twa, awa, side, power, sheet...).
##
## Physique (ordres de grandeur réels) :
## - wing : portance 0,5·ρ·va²·A·CL, CL jusqu'à ~1,2, tirée un peu vers le haut (la wing est
##   tenue en l'air) : la composante verticale allège la planche ;
## - sur la coque la planche ne plane pas comme un windsurf : elle pousse de l'eau (traînée
##   forte, succion) jusqu'au décollage, qui demande de border et de pomper ;
## - en vol : le foil porte (0,5·ρ_eau·v²·S·CL), le rider règle la hauteur tout seul tant
##   qu'il peut ; trop de puissance (surbordé) = la planche monte et le foil sort de l'eau ;
## - contre-gîte : plus la wing tire, plus la planche penche au vent ;
## - jibe en vol (dur) : la wing passe en drapeau (tenue par la poignée avant), on change de
##   main au vent arrière, la vitesse baisse dans la courbe ; virement en vol (très dur) :
##   changement de pieds et de main dans une fenêtre étroite face au vent.

const WingRig := preload("res://scripts/player/wing_rig.gd")
const Tuning := preload("res://scripts/core/tuning.gd")

const RHO := 1.225
const RHO_W := 1025.0
const G := 9.81
const GEAR_KG := 13.0            # planche + foil + wing
const FOIL_CL_MAX := 0.55        # foil cabré à fond (stab et fuselage compris) : vol mini ~9 nds
const FOIL_CL_MIN := 0.05        # le rider ne peut plus piquer plus : au-delà la planche monte
const RIDE_H := 0.42             # hauteur de vol visée (dessous de la planche au-dessus de l'eau)
const FLOAT_H := -0.07           # planche posée : dessous sous la surface
const BREACH_D := 0.06           # profondeur mini de l'aile du foil avant ventilation
const HOLD_K := 1.0              # force tenable à bout de bras (fois le poids)
const OVER_TIME := 1.4           # s de surpuissance avant d'être arraché
const FRONT_Z := 0.34            # pied avant (repère planche)
const BACK_Z := 0.86             # pied arrière
const JIBE_W := 1.05             # rotation du jibe en vol (rad/s)
const TACK_W := 1.25             # rotation du virement en vol (rad/s)
const JIBE_WIN := [-0.26, 0.44]  # fenêtre du changement de main (rad après le vent arrière)
const TACK_WIN := 0.19           # fenêtre du changement de pieds (|twa| < ~11°)
const JUMP_SWEET := 0.84         # jauge d'appel : zone parfaite
const WFH := Vector3(0.3, 1.62, 0.1)   # main avant en navigation (repère planche, x sous le vent)
const AIR_PIVOT := Vector3(0.0, 1.15, 0.6)   # centre des rotations en l'air (repère planche)
const LAND_TOL := 0.62           # écart toléré à la réception (rad) sur chaque rotation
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
var cl_f := 0.6
var flag := 1.0                  # wing en drapeau (tenue par la poignée avant) 0..1
var pwr := 0.0                   # traction / force tenable
var lift_k := 0.0                # (portance foil + wing) / poids : approche du décollage
var over_t := 0.0
var breach_t := 0.0              # s passees avec l'aile du foil a la surface (ventilation)
var pump_t := 0.0                # coup de pompe en cours (s restantes)
var pump_cd := 0.0
var pump_a := 0.0                # animation du pompage 0..1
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

# manœuvres
var man := ""                    # "", "jibe", "tack"
var man_fly := false             # manœuvre commencée en vol
var man_done := false            # changement de main / de pieds fait
var man_t := 0.0
var _man_side := 1.0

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
	# wing : ~6 m² à 12 nds, 5 à 18, 4 à 24, 3 à 30 (75 kg), plus grande si lourd
	var a := clampf(lerpf(6.0, 3.0, (kts - 12.0) / 18.0), 3.0, 6.0) * clampf(pow(kg / 75.0, 0.6), 0.8, 1.3)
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
	man = ""
	man_t = 0.0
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
	if w.rig != null:
		w.rig.visible = false
	build_wing()

func build_wing() -> void:
	if wing != null:
		wing.queue_free()
	wing = WingRig.build(m2, wing_palette())
	wr = wing.get_meta("wing_rig")
	w.hull.add_child(wing)
	_init_vis = false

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
	over_t = 0.0
	breach_t = 0.0
	pump_t = 0.0
	man = ""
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
	w.pos.y = w.water_h + h
	_init_vis = false

# ---------------------------------------------------------------------------

func tick(dt: float) -> void:
	var n := 1 if dt <= 1.0 / 55.0 else 2
	for i in n:
		_step(dt / n)
	w._fall_vib_tick(dt)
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
	var yaw := w.yaw
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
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
	var ws: Vector4 = main.waves.sample(w.pos.x, w.pos.z, t)
	w._last_ws = ws
	w.water_h = ws.x
	w.energy.tick(dt)
	w.points_pop = 0
	w.fins_pop = 0
	if w.combo_t > 0.0:
		w.combo_t -= dt
		if w.combo_t <= 0.0:
			w.combo = 1
	drop_msg_cd -= dt

	var st := w.state
	var riding := st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK
	# --- commandes -----------------------------------------------------------
	var steer_in := w._in_str("abattre") - w._in_str("lofer") + (w._in_str("gauche") - w._in_str("droite")) * w.side
	steer_in = clampf(steer_in, -1.0, 1.0)
	w.steer = move_toward(w.steer, steer_in, dt * (3.0 if absf(steer_in) > absf(w.steer) else 4.5))
	var sheet_in := w._in_str("border") - w._in_str("deborder")
	if riding:
		if man == "" or man_done:
			w.sheet = clampf(w.sheet + sheet_in * 0.7 * dt, 0.0, 1.0)
			if man != "" and sheet_in == 0.0:
				w.sheet = move_toward(w.sheet, 0.65, dt * 0.8)   # sortie : on reborde
		else:
			w.sheet = move_toward(w.sheet, 0.0, dt * 1.6)        # entrée : wing en drapeau
		# réflexe : arraché, le rider lâche un peu de toile (sauf s'il borde exprès)
		if pwr > 1.0 and sheet_in <= 0.0:
			w.sheet = maxf(w.sheet - (pwr - 1.0) * 1.5 * dt, 0.0)

	# --- pompage ---------------------------------------------------------------
	pump_cd -= dt
	pump_t = maxf(pump_t - dt, 0.0)
	pump_a = maxf(pump_a - dt * 2.6, 0.0)
	if riding and man == "" and w._in_tap("pomper") and pump_cd <= 0.0:
		# à bout de souffle : on pompe encore, mais mollement (sinon impossible de redécoller)
		var pk: float = maxf(w.energy.pump_k(), 0.35) if not w.energy.exhausted else 0.35
		pump_cd = 0.42
		pump_t = 0.35
		pump_a = 1.0
		if not w.energy.exhausted:
			w.energy.pumped()
		# coup de wing + appui sur le foil : relance (plus efficace wing bordée)
		w.vf += (0.42 if not fly else 0.28) * pk * lerpf(0.4, 1.0, smoothstep(0.2, 0.7, w.sheet))
		w.sound.emit("pump")

	# --- wing --------------------------------------------------------------------
	var fl := 0.0   # portance de la wing (N)
	var f_h := Vector3.ZERO
	var f_v := 0.0
	var luff := smoothstep(0.08, 0.2, w.sheet)
	if fig != "" and fig != "feet":
		# wing en drapeau, passée, lâchée ou à contre : elle ne tire plus qu'au début et à la fin
		luff *= 1.0 - smoothstep(0.0, 0.18, fig_t) * (1.0 - smoothstep(0.82, 1.0, fig_t))
	if riding and va > 0.3:
		var alpha := minf(w.sheet * 0.42, maxf(absf(w.awa) - 0.12, 0.0))
		var cl := minf(3.0 * alpha, 1.05) * luff
		if pump_t > 0.0:
			cl *= 1.25
		var cd := 0.07 + 0.09 * cl * cl
		var q := 0.5 * RHO * va * va * m2
		fl = q * cl * 0.85
		var ad := w.app_wind / va
		var perp := Vector3(-ad.z, 0.0, ad.x)
		if perp.dot(fwd) < 0.0:
			perp = -perp
		var th := 0.38 + 0.12 * flag
		# + traînée du rider (debout dans le vent apparent)
		f_h = perp * fl * cos(th) + ad * (q * cd + 0.5 * RHO * va * va * 0.7)
		f_v = fl * sin(th)
	w.sail_force = f_h + Vector3(0, f_v, 0)
	var wgt := mass * G
	pwr = fl / (HOLD_K * wgt)
	w.power = clampf(pwr, 0.0, 1.5)
	w.force_ratio = pwr
	w.power_idx = pwr
	# trop de puissance (bras) : arraché par la wing
	if riding and pwr > 1.0:
		over_t += dt * (pwr - 0.9) * 4.0
		if over_t > OVER_TIME:
			_crash("catapult", "Arraché ! Choquez quand ça tire")
			return
	else:
		over_t = maxf(over_t - dt * 1.5, 0.0)

	# --- foil et coque -------------------------------------------------------------
	var vf := w.vf
	var qw := 0.5 * RHO_W * vf * absf(vf) * foil_s
	var drive := f_h.dot(fwd)
	var drag := 0.0
	var mast_wet := clampf(Gear.WFOIL_MAST - maxf(h, 0.0) - 0.1, 0.0, Gear.WFOIL_MAST)
	if riding:
		if fly:
			# la hauteur est tenue par le rider (assiette) tant que l'aile peut porter moins
			var cl_req := (wgt - f_v) / maxf(qw, 1.0)
			var cmd := cl_req + 0.9 * (RIDE_H - h) - 0.35 * hv
			cl_f = clampf(cmd, FOIL_CL_MIN, FOIL_CL_MAX)
			# surbordé : le rider tire en arrière, appuie sur le pied arrière, le nez monte
			# (il ne peut plus compenser) : la planche grimpe jusqu'à sortir le foil de l'eau
			cl_f += 0.6 * maxf(pwr - 0.2, 0.0) * smoothstep(0.82, 1.0, w.sheet)
			var depth := Gear.WFOIL_MAST - h - 0.12
			var vent := smoothstep(BREACH_D + 0.12, BREACH_D, depth)
			# aile a la surface : le foil ventile, la portance s'effondre d'un coup (audit 23 dec)
			if depth < BREACH_D:
				vent = 1.0
			var lf := qw * cl_f * (1.0 - 0.8 * vent)
			if pump_t > 0.0:
				lf += wgt * 0.25 * (pump_t / 0.35)
			hv += ((lf + f_v - wgt) / mass) * dt
			hv *= exp(-1.2 * dt)
			h += hv * dt
			var ar := Gear.WFOIL_AR
			# aile (profil + induite), stab et fuselage, mât mouillé
			drag = qw * (0.011 + cl_f * cl_f / (PI * ar * 0.85)) + 0.5 * RHO_W * vf * vf * (mast_wet * 0.11 * 0.012 + 0.0012)
			lift_k = (lf + f_v) / wgt
			if depth < BREACH_D:
				# plus de chute immediate : le foil ventile et retombe ; chute seulement si
				# ca dure, si le rider est surpuissant ou si la vitesse est trop basse
				breach_t += dt
				if breach_t > 0.6 or pwr > 1.0 or vf < 5.0:
					_crash("catapult", "Foil sorti de l'eau : choquez")
					return
				if drop_msg_cd <= 0.0:
					w.notify.emit("Foil ventile : choquez", "warn")
					drop_msg_cd = 2.0
			else:
				breach_t = maxf(breach_t - dt * 2.0, 0.0)
			if h <= 0.0:
				# touche l'eau : trop lent, la coque se repose ; sinon rebond (touch and go)
				var v_min := sqrt(maxf(wgt - f_v, 0.0) / (0.5 * RHO_W * foil_s * FOIL_CL_MAX))
				if vf < v_min + 0.3 or hv < -1.6:
					_touchdown(hv)
				else:
					h = 0.0
					hv = absf(hv) * 0.3
					w.vf *= 0.9
					w._splash_at(w.pos, 0.35)
					if drop_msg_cd <= 0.0:
						w.notify.emit("Touché !", "warn")
						drop_msg_cd = 3.0
		else:
			# coque : elle pousse de l'eau (pas de planing), le foil allège avec la vitesse
			var cl_d := 0.22 if w.sheet < 0.8 else 0.45
			var lf := qw * cl_d
			var pump_l := wgt * 0.55 * (pump_t / 0.35) if pump_t > 0.0 else 0.0
			var load := clampf((wgt - f_v - lf - pump_l) / wgt, 0.0, 1.0)
			var vk := pow(105.0 / board_l, 0.5)
			drag = (38.0 * absf(vf) + 22.0 * vf * absf(vf)) * (0.35 + 0.65 * load) * vk
			drag += 0.5 * RHO_W * vf * absf(vf) * mast_wet * 0.11 * 0.012 + qw * 0.012
			lift_k = (lf + f_v + pump_l) / (wgt * 1.15)
			# décollage : la portance dépasse le poids plus la succion de la coque
			if lift_k > 1.0 and vf > 2.2 and man == "":
				fly = true
				hv = 0.55
				h = maxf(h, 0.0)
				w.sound.emit("planing_on")
				if drop_msg_cd <= 0.0:
					w.notify.emit("Décollage !", "good")
					drop_msg_cd = 4.0
			else:
				h = lerpf(h, FLOAT_H, 1.0 - exp(-5.0 * dt))
				hv = 0.0
		# virage : traînée de carve (figures : perte réglée par figure)
		if fig == "":
			drag += mass * 0.1 * absf(vf) * absf(w.yaw_rate)
		else:
			drag += mass * absf(vf) * float(FIGS[fig].loss) / float(FIGS[fig].dur)
		var acc := (drive - drag * signf(vf)) / mass
		w.vf = vf + acc * dt
		w.vf = clampf(w.vf, -0.8, 18.0)
	elif st == Windsurfer.S.AIR:
		_air_step(dt, va)
		if w.state != Windsurfer.S.AIR:
			return
	else:
		w.vf = vf * exp(-1.8 * dt)
		lift_k = 0.0
	w.foil_fly = 1.0 if fly else 0.0
	w.planing = w.foil_fly
	w.foil_lift = lift_k

	# --- direction ---------------------------------------------------------------
	match st:
		Windsurfer.S.SAILING:
			if fig != "":
				_fig_steer(dt)
			else:
				var rate := (0.45 + 0.07 * minf(absf(w.vf), 10.0)) * (1.15 if fly else 0.8)
				w.yaw_rate = lerpf(w.yaw_rate, w.steer * w.side * rate, 1.0 - exp(-2.2 * dt))
		Windsurfer.S.JIBE, Windsurfer.S.TACK:
			_man_steer(dt)
		_:
			w.yaw_rate = lerpf(w.yaw_rate, 0.0, 1.0 - exp(-3.0 * dt))
	w.yaw += w.yaw_rate * dt
	fwd = Vector3(-sin(w.yaw), 0, -cos(w.yaw))
	w.vh = fwd * w.vf

	# --- manœuvres ---------------------------------------------------------------
	_fig_fail_cd -= dt
	_fig_chain -= dt
	if w._in_tap(FIG_ACTION):
		_fig_pressed()
	if w._in_tap("manoeuvre") and fig == "":
		_man_pressed()
	match st:
		Windsurfer.S.SAILING:
			if fig != "":
				_fig_update(dt)
				if w.state != Windsurfer.S.SAILING:
					return
			else:
				_side_check()
				_wave_watch(dt)
		Windsurfer.S.JIBE, Windsurfer.S.TACK:
			_man_update(dt)
		Windsurfer.S.FALL:
			w.fall_t += dt / 0.9
			if w.fall_t >= 1.0 and w._fly_landed and not w._fall_fading:
				w._fall_fading = true
				if main.has_method("fall_fade"):
					main.fall_fade(_after_fall)
				else:
					_after_fall()
		Windsurfer.S.WATER:
			_water_update(dt)

	# --- saut : Espace tenu (jauge qui monte et redescend), lâcher dans le haut ---------
	if w.state == Windsurfer.S.SAILING and fly and fig == "":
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
			if w.vf > 4.5:
				_take_off(va)
			charge = 0.0
	else:
		charge = 0.0
	w.jump_charge = charge

	# --- position --------------------------------------------------------------
	w.pos += w.vh * dt
	if w.state == Windsurfer.S.WATER or w.state == Windsurfer.S.FALL:
		h = lerpf(h, FLOAT_H, 1.0 - exp(-4.0 * dt))
	w.pos.y = w.water_h + h
	w.on_water = true
	w.vy = hv
	w.max_speed = maxf(w.max_speed, w.vh.length())
	# fond : en vol le foil accroche (chute) ; sur la coque il racle et freine
	if w.state != Windsurfer.S.FALL and w.state != Windsurfer.S.WATER and w.state != Windsurfer.S.AIR:
		var gnd: float = main.terrain.height_fast(w.pos.x, w.pos.z)
		if gnd > w.water_h - (Gear.WFOIL_MAST - maxf(h, 0.0)) - 0.05:
			if fly:
				_crash("", "Le foil a touché le fond")
				return
			w.vf = move_toward(w.vf, 0.0, dt * 4.0)
			if drop_msg_cd <= 0.0:
				w.notify.emit("Pas assez de fond : au large", "warn")
				drop_msg_cd = 4.0
	w._coast_watch(dt)

## Côté de la wing : sur la coque, passer face au vent ou vent arrière sans manœuvre fait
## simplement changer de main (lentement) ; en vol, c'est la chute.
func _side_check() -> void:
	var s := 1.0 if w.twa >= 0.0 else -1.0
	if s == w.side or absf(w.twa) < 0.25 or absf(w.twa) > PI - 0.25:
		return
	if fly:
		_crash("back", "Wing à contre : manœuvre")
		return
	w.side = s
	flag = 1.0

func _touchdown(v: float) -> void:
	if fig != "" and FIGS[fig].kts > 0.0:
		w.notify.emit("%s : touché" % str(FIGS[fig].name), "warn")
		_fig_end(false)
	fly = false
	h = 0.0
	hv = 0.0
	w.vf *= 0.55 if v > -1.0 else 0.35
	w._splash_at(w.pos, clampf(0.4 + absf(v) * 0.3, 0.4, 0.9))
	w.sound.emit("splash_big")
	if drop_msg_cd <= 0.0:
		w.notify.emit("Retour sur la coque", "warn")
		drop_msg_cd = 2.5

func _crash(kind: String, msg: String) -> void:
	if fig != "":
		_fig_end(false)
	toe = false
	sw = false
	var was_fly := fly
	fly = false
	man = ""
	over_t = 0.0
	breach_t = 0.0
	w.foil_fly = 0.0
	if was_fly:
		h = maxf(h, 0.0)
	w._fall(kind, msg)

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

# --- Manœuvres -----------------------------------------------------------------

func _man_pressed() -> void:
	if w.state == Windsurfer.S.SAILING:
		# règle de remi (14 déc.) : le sens où l'on tourne décide (abattre = jibe, lofer =
		# virement) ; sans direction, l'angle au vent
		var up := absf(w.twa) < deg_to_rad(88.0)
		var ti: float = w.turn_intent()
		if ti != 0.0 and w.ai == null:
			up = ti < 0.0
		man = "tack" if up else "jibe"
		man_fly = fly
		man_done = false
		man_t = 0.0
		_man_side = w.side
		w.state = Windsurfer.S.TACK if up else Windsurfer.S.JIBE
		w.man_t = 0.0
		if fly and up and w.vf < 6.0 and drop_msg_cd <= 0.0:
			w.notify.emit("Virement en vol : trop lent", "warn")
			drop_msg_cd = 2.0
	elif (w.state == Windsurfer.S.JIBE or w.state == Windsurfer.S.TACK) and not man_done:
		_man_switch()

## Angle après le vent arrière (jibe) ou au-delà du lit du vent (virement), en rad, signé
## par rapport au bord de départ : négatif avant, positif après.
func _man_phase() -> float:
	if man == "jibe":
		# avant le vent arrière : side·twa va de ~1,7 à PI ; après, il repart de -PI
		return -wrapf(PI - _man_side * w.twa, -PI, PI)
	return -_man_side * w.twa

func _man_window() -> bool:
	var ph := _man_phase()
	if man == "jibe":
		return ph >= JIBE_WIN[0] and ph <= JIBE_WIN[1]
	return absf(ph) <= TACK_WIN

func _man_switch() -> void:
	if not man_fly:
		return   # sur la coque, le changement se fait tout seul
	if _man_window():
		man_done = true
		w.side = -_man_side
		flag = 1.0
		w.sound.emit("flip")
		var q := 1.0 - absf(_man_phase() - (0.09 if man == "jibe" else 0.0)) / 0.35
		w.notify.emit(("Changement de main" if man == "jibe" else "Changement de pieds") + (" parfait" if q > 0.6 else ""), "good")
	else:
		var early := _man_phase() < (JIBE_WIN[0] if man == "jibe" else -TACK_WIN)
		if early:
			_crash("back", "Trop tôt : wing à contre")
		else:
			_crash("", "Trop tard : %s raté" % ("jibe" if man == "jibe" else "virement"))

func _man_steer(dt: float) -> void:
	var c := w._in_str("abattre") - w._in_str("lofer") + (w._in_str("gauche") - w._in_str("droite")) * w.side
	var sgn := _man_side if man == "jibe" else -_man_side
	var om: float
	if man_fly:
		om = (JIBE_W if man == "jibe" else TACK_W) * (1.0 + 0.35 * clampf(c * (1.0 if man == "jibe" else -1.0), -1.0, 1.0))
	else:
		om = 0.65 if man == "jibe" else 0.55
	w.yaw_rate = lerpf(w.yaw_rate, sgn * om, 1.0 - exp(-3.0 * dt))

func _man_update(dt: float) -> void:
	man_t += dt
	w.man_t = man_t
	var ph := _man_phase()
	if not man_fly:
		# sur la coque (lent) : la wing passe en drapeau et change de main toute seule
		if not man_done and ph > (0.0 if man == "jibe" else 0.12):
			man_done = true
			w.side = -_man_side
		if man_done and _man_exit():
			_man_end(false)
		elif man_t > 9.0:
			_man_end(false)
		return
	if fly == false and not man_done:
		# touché pendant la manœuvre : on la finit sur la coque
		man_fly = false
		w.notify.emit("%s touché" % ("Jibe" if man == "jibe" else "Virement"), "warn")
		return
	if not man_done:
		var late := JIBE_WIN[1] + 0.15 if man == "jibe" else TACK_WIN + 0.12
		if ph > late:
			_crash("back" if man == "tack" else "", "Trop tard : %s raté" % ("jibe" if man == "jibe" else "virement"))
			return
	elif _man_exit():
		_man_end(fly)

func _man_exit() -> bool:
	var a := absf(w.twa)
	if man == "jibe":
		return a < deg_to_rad(115.0)
	return a > deg_to_rad(52.0)

func _man_end(in_air: bool) -> void:
	w.state = Windsurfer.S.SAILING
	var kind := man
	man = ""
	man_done = false
	w.yaw_rate *= 0.4
	if in_air:
		if kind == "jibe":
			w._award(250, "Jibe en vol", "trick", true)
		else:
			w._award(400, "Virement en vol", "trick", true)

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
	if w.state != Windsurfer.S.SAILING or man != "" or charge > 0.0:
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
	w.sound.emit("pump")
	if perfect:
		w.notify.emit("Appel parfait !", "good")

func _air_step(dt: float, va: float) -> void:
	air_t += dt
	w.air_time = air_t
	# la wing bordée porte un peu : jusqu'à ~35 % du poids, moins en fin de saut
	var q := 0.5 * RHO * va * va * m2
	air_lift = clampf(q * 1.0 * clampf(w.sheet, 0.2, 1.0) * 0.4 / (mass * G), 0.0, 0.45) * clampf(1.0 - air_t / 3.0, 0.3, 1.0)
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
	if hv < 0.0 and h <= Gear.WFOIL_MAST - 0.27:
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
	w.sound.emit("land")
	w.state = Windsurfer.S.SAILING
	# le foil reprend : on continue en vol si on garde de la vitesse et une réception souple
	var v_min := sqrt(mass * G / (0.5 * RHO_W * foil_s * FOIL_CL_MAX))
	if w.vf > v_min + 0.4 and vy > -6.5 - 0.5 * w._b_land:
		fly = true
		hv = vy * 0.2
		w.vf *= 0.93
	else:
		_touchdown(vy)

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
	elif (st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK) and not man_done:
		flag_t = smoothstep(0.1, 0.5, man_t)
	elif st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK:
		flag_t = 1.0 - smoothstep(0.15, 0.55, w.sheet)
	else:
		flag_t = 1.0 - smoothstep(0.08, 0.3, w.sheet)
	# figures : wing en drapeau dans les tours et les changements de bord (duck : à l'envers)
	var fk := 0.0
	if fig != "":
		fk = smoothstep(0.0, 0.18, fig_t) * (1.0 - smoothstep(0.82, 1.0, fig_t))
		var tk := str(FIGS[fig].turn)
		if tk != "" and not fig.begins_with("duck") and fig != "back360":
			flag_t = maxf(flag_t, fk)
		elif fig.begins_with("duck") or fig == "back360" or fig == "flaka":
			flag_t = 0.0
	flag = move_toward(flag, flag_t, dt * 2.2)
	# assiette et gîte
	var pitch_t := 0.0
	var roll_t := 0.0
	# contre-gîte (remi 14 déc. : « beaucoup plus » avec la vitesse) : la planche se couche au
	# vent avec la vitesse et la puissance ; intensité réglable (Réglages > Jeu > Wingfoil)
	var heel_k := clampf(float(Settings.q.get("wing_heel", 1.0)), 0.0, 2.0)
	var spd_k := smoothstep(3.5, 11.0, w.vf)
	if fly:
		pitch_t = (cl_f - 0.35) * 0.14 + clampf(hv, -1.0, 1.0) * 0.05
		roll_t = -s * clampf((0.05 + 0.22 * clampf(pwr, 0.0, 1.2) + 0.38 * spd_k) * heel_k, 0.0, 0.9)
	else:
		var ws: Vector4 = w._last_ws
		pitch_t = atan(-(ws.y * fwd.x + ws.z * fwd.z)) * 0.8
		roll_t = atan(-(ws.y * right.x + ws.z * right.z)) - s * (0.04 * clampf(pwr, 0.0, 1.0) + 0.1 * spd_k) * heel_k
		if lift_k > 0.6:
			pitch_t += 0.06 * smoothstep(0.6, 1.0, lift_k)
	# carve : la planche se couche dans le virage
	roll_t += 0.45 * tanh(w.yaw_rate * 0.32 * clampf(w.vf / 7.0, 0.0, 1.2) / 0.45)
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
	w.hull.transform = Transform3D(hb_air, AIR_PIVOT - hb_air * AIR_PIVOT + Vector3(0.0, hop, 0.0))
	w._update_fin()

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
	var zf := (Vector3(adl.x, 0.0, adl.z).normalized() + Vector3(0, -0.35, 0)).normalized()
	var yf := Vector3.UP + Vector3(s, 0, 0) * 0.35
	yf = (yf - zf * yf.dot(zf)).normalized()
	var bfl := Basis(yf.cross(zf), yf, zf).orthonormalized()
	var bt := Basis(bp.get_rotation_quaternion().slerp(bfl.get_rotation_quaternion(), flag))
	if fig.begins_with("duck"):
		# duck : la wing passe par-dessus la tête à l'envers, bord de fuite en premier
		var dz := Vector3(0.0, -0.15, 1.0).normalized()
		var dy := Vector3(-s * 0.25, -1.0, 0.0)
		dy = (dy - dz * dy.dot(dz)).normalized()
		var bd := Basis(dy.cross(dz), dy, dz).orthonormalized()
		bt = Basis(bt.get_rotation_quaternion().slerp(bd.get_rotation_quaternion(), fk))
	elif fig == "back360" or fig == "flaka":
		# wing à contre : retournée autour de la latte (toile côté vent)
		var bb := bp * Basis(Vector3.BACK, PI)
		bt = Basis(bt.get_rotation_quaternion().slerp(bb.get_rotation_quaternion(), fk))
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
	var wxf := Transform3D(_wb, wpos)
	if fig == "wing360" or fig == "handle_pass":
		# la wing tourne autour du rider (au-dessus de la tête ; handle pass : dans le dos)
		var ph := TAU * smoothstep(0.08, 0.92, fig_t) * (-s if fig == "wing360" else s)
		var pv := Vector3(0.0, 1.5, 0.55)
		var low := Vector3(0.0, -0.4 * sin(PI * fig_t), 0.0) if fig == "handle_pass" else Vector3.ZERO
		var rb := Basis(Vector3.UP, ph)
		wxf = Transform3D(rb, pv - rb * pv + low) * wxf
	if wing != null:
		wing.visible = true
		if st == Windsurfer.S.WATER or st == Windsurfer.S.FALL:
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
		var rph := -s * TAU * smoothstep(0.1, 0.9, fig_t)
		var rc := Vector3(0.0, 0.0, 0.6)
		var rr := Basis(Vector3.UP, rph)
		w.rider.transform = Transform3D(rr, rc - rr * rc) * w.rider.transform
	w.rider.visible = Settings.get_q("rider")
	if st == Windsurfer.S.FALL:
		w.rider.set_fall(w.fall_kind, w.fall_t)
	elif st == Windsurfer.S.WATER and rise < 0.05:
		w.rider.set_fall("back", 1.0)
	else:
		w.rider.set_fall("", 0.0)
		var crouch := (0.42 if fly else 0.3) + 0.2 * smoothstep(0.5, 1.0, lift_k) * (0.0 if fly else 1.0)
		if st == Windsurfer.S.WATER:
			crouch = lerpf(1.0, 0.3, rise)
		if st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK:
			crouch = maxf(crouch, 0.4)
		if charge > 0.0:
			crouch = maxf(crouch, 0.3 + 0.5 * charge)
		var bh_pose := _bh
		if st == Windsurfer.S.AIR:
			crouch = lerpf(0.55, 0.95, grab)
			# grab : la main arrière lâche la wing et attrape le rail au vent
			bh_pose = _bh.lerp(deck * Vector3(s * 0.2, Gear.deck_y(0.0, 0.62) + 0.06, 0.62), grab)
		var front := ff
		var back := bf
		var fh_pose := _fh
		if sw or toe:
			# switch / toeside : pied arrière devant (toeside : le corps se retourne avec)
			front = bf
			back = ff
		if fig == "feet":
			var kf := sin(PI * fig_t)
			front = ff.lerp(bf, 0.5 * kf) if not (sw or toe) else bf.lerp(ff, 0.5 * kf)
			crouch = maxf(crouch, 0.5 * kf)
		elif fig == "nohands360":
			var kh := sin(PI * clampf(fig_t, 0.0, 1.0))
			fh_pose = _fh.lerp(Vector3(-s * 0.35, 1.25, 0.45), kh)
			bh_pose = bh_pose.lerp(Vector3(s * 0.35, 1.2, 0.7), kh)
		elif fig == "flaka":
			crouch = maxf(crouch, 0.6 * sin(PI * fig_t))
		if st == Windsurfer.S.TACK and man_fly:
			# changement de pieds : le pied arrière passe devant
			var k := clampf(man_t / 0.8, 0.0, 1.0) if not man_done else 1.0
			front = ff.lerp(bf, 0.5 * sin(k * PI))
		w.rider.update_pose({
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
			"back_free": smoothstep(0.55, 0.95, flag) if fig == "" else 0.0,
			"tune_wing": true,   # réglages F4 propres au wingfoil
			"crouch": crouch,
			"back_lean": 0.18 * pw,
			# corps sorti au vent avec la vitesse et la puissance (remi 14 déc.), réglable en F4
			"pelvis_add": Vector3(s * (float(tw["b_out"]) + float(tw["b_out_speed"]) * body_k), -float(tw.get("b_low", 0.0)), float(tw["b_back"])) * (1.0 - 0.7 * flag) - _pl_off,
			"torso_add": deg_to_rad(float(tw["b_lean"]) + float(tw["b_lean_speed"]) * body_k) * (1.0 - 0.7 * flag),
			"absorb": 0.0,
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

# --- Aide à l'écran -------------------------------------------------------------------

## Mode réglage (F4), jeu en pause : réapplique tout de suite la wing et la pose du rider.
func tune_refresh() -> void:
	_snap = true
	_visuals(1.0)
	_snap = false

func prompt() -> Dictionary:
	var st := w.state
	if st == Windsurfer.S.WATER:
		return {"id": "wing_up", "action": "border", "text": "Maintenez : remontez", "fill": rise, "urgent": false}
	if st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK:
		if not man_fly or man_done:
			return {"id": "wing_man", "action": "border", "text": "Rebordez", "fill": w.sheet, "urgent": false}
		var ph := _man_phase()
		if _man_window():
			return {"id": "wing_switch", "action": "manoeuvre", "text": "Changez de main !" if man == "jibe" else "Changez de pieds !", "fill": 1.0, "urgent": true}
		var lo: float = JIBE_WIN[0] if man == "jibe" else -TACK_WIN
		return {"id": "wing_man", "action": "manoeuvre", "text": "Attendez le vent arrière" if man == "jibe" else "Attendez le lit du vent", "fill": clampf(1.0 + (ph - lo) / 1.4, 0.0, 1.0), "urgent": false}
	if st == Windsurfer.S.AIR:
		return {}
	if st != Windsurfer.S.SAILING:
		return {}
	if charge > 0.0:
		var sweet := charge >= JUMP_SWEET
		return {"id": "jump", "action": "saut", "text": "LÂCHEZ !" if sweet else "Appel...", "fill": charge, "urgent": sweet, "sweet": JUMP_SWEET}
	if over_t > 0.2:
		return {"id": "wing_over", "action": "deborder", "text": "Choquez !", "fill": clampf(over_t / OVER_TIME, 0.0, 1.0), "urgent": true}
	if fly:
		var depth := Gear.WFOIL_MAST - h - 0.12
		if depth < 0.3:
			return {"id": "wing_high", "action": "deborder", "text": "Foil trop haut : choquez !", "fill": clampf(1.0 - (depth - BREACH_D) / 0.24, 0.0, 1.0), "urgent": true}
		return {}
	if w.sheet < 0.75:
		return {"id": "wing_sheet", "action": "border", "text": "Bordez", "fill": w.sheet / 0.75, "urgent": false}
	return {"id": "wing_pump", "action": "pomper", "text": "Pompez", "fill": clampf(lift_k, 0.0, 1.0), "urgent": false}
