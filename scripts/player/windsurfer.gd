class_name Windsurfer
extends Node3D
## Monnaie FINS : preload (pas de class_name global, non enregistré hors éditeur)
const Wallet = preload("res://scripts/core/wallet.gd")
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
signal surge(amount: float)  # coup d'accélérateur : FOV qui s'ouvre, vibration
signal feel(amount: float)   # à-coup ressenti (voile qui se tend) : petite secousse caméra

enum S { SAILING, TACK, JIBE, AIR, FALL, WATER, WATERSTART }

const MASS := 92.0          # planchiste de 75 kg + matériel
var mass := MASS            # suit le poids réglé dans l'écran Matériel (Settings.rider_kg)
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
var sail_weight := 1.0      # voile plus lourde (RafaleSail) : waterstart plus long, rotations en l'air plus lentes
var _board_key := ""
var k_plane := 2.7
@warning_ignore("unused_private_class_variable")
var _fin_built := -1.0
# --- États secondaires ---
var power := 0.0
var power_idx := 0.0
var sheet_max := 1.0      # surtoilé : on ne peut plus border à fond (bras, harnais), la voile tire sans faire avancer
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
## Gerbe de poupe au planing (joueur seulement) : rideau d'embruns blancs qui part de l'arrière
## de la planche et reste en l'air derrière elle.
var tail_spray: GPUParticles3D
## Aileron masqué tant qu'il est sous l'eau (la mer transparente le montrait comme un trait).
var _fin_mi: MeshInstance3D = null
var _fin_idx := -1
var _fin_hidden := false
static var _fin_hide_mat: StandardMaterial3D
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
var _seat := 0.0             # assise au harnais pilotée par le planing
var _hook_manual_off := false   # le joueur a décroché exprès : pas d'accroche auto
var in_straps := 0.0
var stamina := 1.0
var energy := Energy.new(self)   # énergie de court terme (scripts/player/energy.gd)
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
const PUMP_RATE := 3.4       # coup de pompe sec : ~0,3 s (tirage rapide, retour vif)
var jump_charge := 0.0
var _jump_dir := 1.0          # la jauge monte puis redescend : il faut lâcher au bon moment
const JUMP_SWEET := 0.84      # zone parfaite de la jauge : de JUMP_SWEET à 1
# figures de style en l'air (faisables sans grosse hauteur) : 0..1 et temps tenu
var _tt := 0.0                # table top (E) : planche couchée sur le côté
var _fo1 := 0.0               # one-footer (F) : pied arrière sorti
var _fo2 := 0.0               # no-footer (F + Espace) : les deux pieds sortis
var _tw := 0.0                # tweak (Espace) : planche kickée sous le corps
var _tt_time := 0.0
var _fo1_time := 0.0
var _fo2_time := 0.0
var _tw_time := 0.0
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
var fins_pop := 0          # FINS gagnés à cette image (monnaie, voir scripts/core/wallet.gd)
var _speed_record_kts := 20.0
var _gust_cd := 0.0
var _safe_hist: Array = []
var _safe_t := 0.0
var _sa_vis := 0.8
var _chop_p := 0.0         # tangage visuel du clapot à grande vitesse
var _hang_back := 0.0       # planchiste couché en arrière avec la vitesse
var _speed_hang := 0.0   # 0..1 : rappel sévère avec la vitesse et le vent apparent
var air_time := 0.0
var air_rot := 0.0
var air_start_y := 0.0
var max_height := 0.0
var over_t := 0.0
var under_t := 0.0
var back_t := 0.0
var beach_t := 0.0
var _ride_s := 0.0          # hauteur d'eau lissée sous la planche (le clapot rapide ne secoue plus)
var _ride_sv := 0.0
var _sp_s := 0.0
var _reach_tilt := 0.0      # gréement ramené vers le rider quand ses mains n'atteignent pas le wishbone
var _bob := 0.0             # tangage rapide amorti au planing (rad)
var brake_k := 0.0          # voile mise à contre (0..1) : freine, voire fait reculer
var _prev_gust := 1.0
var _prev_sheet := 0.0
var _plane_kick := 0.0      # coup d'accélération au déjaugeage
var _slap_done := false
var _feel_cd := 0.0
var _gust_acc := 0.0
var _gkick_cd := 0.0
var _wave_ride := 0.0
var _wave_paid := false
var _spd_rec := 0.0
var _spd_rec_cd := 0.0
var _crash_t := -1.0
var _land_soft := 0.0     # après un salto / une réception de travers : redressement lent, sans à-coup
var _loop_k := 0.0        # pivot de looping lissé (ne disparaît pas d'un coup à la réception)
var _skid := 0.0          # réception en biais : écart nez / trajectoire qui se résorbe (rad)
var _stumble := 0.0       # réception imparfaite : le rider plie et se rattrape (0..1)
var _shk_lp_p := 0.0
var _shk_lp_y := 0.0
var _shk_p := 0.0
var _shk_y := 0.0
var _bounce_s := 0.0      # rebond visuel lissé (pas de saut au décollage)
var _crash_msg := ""
var out_t := 0.0
var fall_kind := ""
var fall_t := 0.0
var man_t := 0.0
var tack_from := 0.0
var tack_d := 0.0
var jibe_side := 1.0
var jibe_flipped := false
var _jibe_armed := false
const JIBE_WIN := 1.0          # fenêtre de validation de l'empannage (s)
var _jibe_win := -1.0         # temps restant pour valider (-1 = fenêtre pas encore ouverte)
var _jibe_late := false       # fenêtre ratée : la voile est passée toute seule, mal
const DropletsScript := preload("res://scripts/player/droplets.gd")
var drops: Node3D
var _lay := 0.0               # empannage couché : voile quasi à plat sur l'eau (0..1)
var _lay_max := 0.0
# pose lissée du rider (repère planche) : pieds et mains glissent d'une cible à l'autre,
# en levant le pied quand il change de place ; échangés quand le rider change de côté
var _vff := Vector3.ZERO
var _vbf := Vector3.ZERO
var _vfh := Vector3.ZERO
var _vbh := Vector3.ZERO
var _v_side := 0.0
# waterstart : équilibre de la voile au-dessus de l'eau (-1 trop bas .. +1 écrasé), puis poussée finale
var ws_bal := 0.0
const RIDE_UP := 0.07         # cible du ressort de flottaison au-dessus de la ligne d'eau
const TUCK_LIFT := 0.48       # remontée de la planche quand le rider groupe les jambes
const LOOP_PIVOT := Vector3(0.0, 1.6, 0.25)   # centre de rotation des loopings (repère planche)
var _tuck := 0.0
var _air_drift := Vector2.ZERO  # en l'air : le matériel pique / tourne tout seul (x tangage, y lacet)
var _ws_push := -1.0          # fenêtre de la poussée finale (s restantes), -1 : pas encore
var jibe_min_plane := 1.0
var jibe_phi := 0.0
var win_min := 0.0
var win_max := 0.0
var flip_anim := 0.0
var flip_from_side := 1.0
const WS_DEPTH := 0.8           # waterstart : pieds sous la surface au départ (m)
const WS_OUT := 0.5             # waterstart : rider au vent de la planche au départ (m)
var _rig_snap := false        # jibe : la voile change de côté sans transition
var score := 0
var max_speed := 0.0
var _plane_msg_cd := 0.0
var _vis_side := 1.0
var _rig_tilt := 0.2
var _last_ws := Vector4.ZERO
var _prev_surface := 0.0

# --- Planchistes IA ---------------------------------------------------------
# Une IA est un Windsurfer comme le joueur : même physique, mêmes manœuvres, mêmes figures,
# mêmes modèles (planche, voile, rider). Seules les « mains » changent : quand `ai` est
# défini, les actions viennent du pilote (scripts/ai/ai_pilot.gd) au lieu du clavier, et
# `gear_over` remplace le matériel de l'écran Matériel. Toute modification du joueur
# s'applique donc aussi aux IA.
var ai: Object = null             # AiPilot, ou null pour le joueur
var gear_over: Dictionary = {}    # sail_m2, outhaul, fin_cm, mast_foot, board_model, sail_model, rider_kg
var lod := 0                      # IA : 0 proche (tout), 1 moyenne (sans gerbes), 2 loin (sans éclaboussures)
var vis_every := 1                # IA lointaine : pose du rider et toile recalculées 1 image sur N
var _vis_n := 0
var _vis_acc := 0.0

func _in_str(a: String) -> float:
	return ai.strength(a) if ai != null else Input.get_action_strength(a)

func _in_held(a: String) -> bool:
	return ai.held(a) if ai != null else Input.is_action_pressed(a)

func _in_tap(a: String) -> bool:
	return ai.tapped(a) if ai != null else Input.is_action_just_pressed(a)

func _vib(weak: float, strong: float, dur: float) -> void:
	if ai == null:
		Input.start_joy_vibration(0, weak, strong, dur)

# --- Vibration de chute (joueur seulement) -----------------------------------
# Une chute doit faire mal : un choc sec, un second coup, l'impact du corps dans l'eau,
# puis un grondement qui s'éteint. Tout est dosé par _fv_k (0 chute molle, 1 crash violent).
var _fv_q: Array = []    # [délai s, faible, fort, durée] restants, joués dans l'ordre
var _fv_t := 0.0
var _fv_k := 0.0

func _fall_vib_pad(weak: float, strong: float, dur: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		pads.append(0)
	for d in pads:
		Input.start_joy_vibration(d, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), dur)

func _fall_vib_start(kind: String, pre_speed: float) -> void:
	if ai != null:
		return
	var k := smoothstep(1.5, 13.0, pre_speed)
	if kind == "catapult":
		k = 0.35 + 0.65 * k
	else:
		k = 0.15 + 0.6 * k
	if _crash_air:
		k = 1.0
	_fv_k = clampf(k, 0.0, 1.0)
	_fv_t = 0.0
	# choc immédiat : moteur fort à fond, sec
	_fall_vib_pad(0.6 + 0.4 * _fv_k, 0.55 + 0.45 * _fv_k, 0.1 + 0.16 * _fv_k)
	_fv_q = [
		# coupure nette puis second coup (le gréement qui arrache les bras)
		[0.07 + 0.1 * _fv_k, 0.0, 0.0, 0.05],
		[0.05, 0.35 + 0.4 * _fv_k, 0.4 + 0.6 * _fv_k, 0.08 + 0.12 * _fv_k],
	]
	# grondement qui s'éteint, haché pour être désagréable
	var steps := int(3 + 6 * _fv_k)
	for i in steps:
		var f := 1.0 - float(i) / steps
		_fv_q.append([0.11, (0.25 + 0.5 * _fv_k) * f, (0.45 * _fv_k) * f * (1.0 if i % 2 == 0 else 0.3), 0.1])

## Le corps tape l'eau à la fin du vol : gros impact sourd.
func _fall_vib_impact(v: float) -> void:
	if ai != null or state != S.FALL:
		return
	var k := clampf(maxf(_fv_k, v / 12.0), 0.0, 1.0)
	_fv_q.clear()
	_fv_t = 0.0
	_fall_vib_pad(0.7 + 0.3 * k, 0.5 + 0.5 * k, 0.16 + 0.22 * k)
	var steps := int(2 + 5 * k)
	_fv_q.append([0.16 + 0.22 * k, 0.0, 0.0, 0.04])
	for i in steps:
		var f := 1.0 - float(i) / steps
		_fv_q.append([0.1, (0.3 + 0.5 * k) * f, 0.35 * k * f * (1.0 if i % 2 == 0 else 0.25), 0.1])

func _fall_vib_tick(dt: float) -> void:
	if _fv_q.is_empty():
		return
	if ai != null or (state != S.FALL and state != S.WATER):
		_fv_q.clear()
		_fall_vib_pad(0.0, 0.0, 0.01)
		return
	_fv_t += dt
	while not _fv_q.is_empty() and _fv_t >= float(_fv_q[0][0]):
		var e: Array = _fv_q.pop_front()
		_fv_t -= float(e[0])
		if float(e[1]) <= 0.0 and float(e[2]) <= 0.0:
			for d in Input.get_connected_joypads():
				Input.stop_joy_vibration(d)
		else:
			_fall_vib_pad(e[1], e[2], e[3])

## Réglage de matériel : celui de l'IA s'il existe, sinon celui de l'écran Matériel.
func _gs(k: String) -> Variant:
	return gear_over[k] if gear_over.has(k) else Settings.get(k)

func setup(p_main: Node) -> void:
	main = p_main
	hull = Node3D.new()
	add_child(hull)
	rig = SailRig.new()
	hull.add_child(rig)
	SailRig.prewarm(rig.accent)
	Gear._mat_cached("rocket_deck", Color.WHITE)
	rider = preload("res://scripts/player/meshy_rider.gd").new()
	hull.add_child(rider)
	apply_gear()
	_build_particles()

## Relit le matériel dans Settings : effets physiques et reconstruction visuelle.
func apply_gear() -> void:
	area = float(_gs("sail_m2"))
	var o: float = float(_gs("outhaul"))
	var fin_cm: float = float(_gs("fin_cm"))
	var board_model: String = str(_gs("board_model"))
	var sail_model: String = str(_gs("sail_model"))
	fin_k = fin_cm / 44.0
	mf = float(_gs("mast_foot"))
	# bordure molle = profil creux : plus de portance max, plus de traînée, décroche plus tard
	cl_max = lerpf(1.62, 1.28, o)
	alpha_stall = lerpf(0.46, 0.35, o)
	cd0 = lerpf(0.10, 0.05, o)
	# grand aileron et pied de mât reculé : la planche déjauge plus tôt
	var bs: Dictionary = Gear.board_specs(board_model)
	var ss: Dictionary = SailRig.sail_specs(sail_model)
	plane_on = (4.7 - (fin_k - 1.0) * 0.9 + (mf - 0.5) * 0.6) * float(bs.get("plane_on_mult", 1.0))
	# grand aileron et pied de mât avancé : plus de surface mouillée au planing
	k_plane = 2.7 * (1.0 + (fin_k - 1.0) * 0.35) * (1.0 + (mf - 0.5) * 0.12)
	# matériel pro : moins de traînée au planing, vitesse de pointe un peu plus haute
	var top := float(bs.get("speed_mult", 1.0)) * float(ss.get("top_speed_mult", 1.0))
	k_plane *= float(bs.get("drag_mult", 1.0)) / top
	sail_pow = float(ss.get("power_mult", 1.0))
	sail_weight = float(ss.get("weight_mult", 1.0))
	mass = MASS - 75.0 + _rider_kg()
	var key := "%s|%s" % [fin_cm, board_model]
	if key != _board_key:
		if board:
			board.queue_free()
		board = Gear.build_board(Color(1.0, 0.42, 0.18), fin_cm, board_model)
		hull.add_child(board)
		hull.move_child(board, 0)
		_board_key = key
	Gear.set_mast_foot(board, mf)
	rig.configure(area, o, sail_model)

func _ws_dur() -> float:
	# sortie lente et continue : la voile tire, le rider monte en restant penché au vent
	return clampf(3.8 - (ws_pull - 160.0) / 300.0, 2.4, 3.8) * sail_weight

func _ws_k() -> float:
	return clampf(man_t / _ws_dur(), 0.0, 1.0)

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
	# un planchiste plus lourd tient plus de puissance (bras de levier du poids)
	cap *= clampf(_rider_kg() / 75.0, 0.7, 1.35)
	# grand aileron à haute vitesse : la planche « vole » sur son aileron, moins de contrôle
	cap *= 1.0 - clampf((speed - 10.0) / 8.0, 0.0, 1.0) * maxf(fin_k - 0.9, 0.0) * 0.6
	return cap

## Poids unique pour tous, joueur et IA (remi 20h36 : un poids réglable avantage).
const RIDER_KG := 70.0
func _rider_kg() -> float:
	return RIDER_KG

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
	var pw := power_of(full)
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
func _sim_reach(wind_ms: float, twa_deg: float = 100.0, steps: int = 500) -> Vector3:
	var v := 1.0
	var pl := 0.0
	var fmax := 0.0
	var twa_r := deg_to_rad(twa_deg)
	for i in steps:
		# repère planche : avant = -y ; vent apparent = vent réel - vitesse planche
		var aw := Vector2(-wind_ms * sin(twa_r), wind_ms * cos(twa_r) + v)
		var va := aw.length()
		var awa_r := atan2(absf(aw.x), aw.y)
		var q := 0.5 * RHO * area * SAIL_EFF * va * va * sail_pow
		# près du vent, l'incidence ne peut dépasser l'angle du vent apparent (moins le minimum d'écoute)
		var c := _coeffs(minf(alpha_stall * 0.85, awa_r - 0.12))
		fmax = maxf(fmax, q * c.length())
		var cap := _capacity(true, pl, v)
		# on choque juste assez pour rester dans la capacité du planchiste
		var scl := minf(1.0, cap * 0.95 / maxf(q * c.length(), 1.0))
		var drive := q * (c.x * sin(awa_r) - c.y * cos(awa_r)) * scl
		var kp := lerpf(K_DISP, k_plane, pl)
		v += (drive - kp * v * v - LIN_DRAG * v) / mass * 0.05
		v = maxf(v, 0.0)
		if v > plane_on and drive > 120.0:
			pl = minf(pl + 0.07, 1.0)
		elif v < plane_on - 0.8:
			pl = maxf(pl - 0.12, 0.0)
	return Vector3(v, pl, fmax)

## Polaire des vitesses (nœuds) tous les 10° de 0 à 180° du vent réel, pour le vent moyen
## et les réglages en cours. Recalculée un angle par image quand vent ou réglages changent.
var _polar := PackedFloat32Array()
var _polar_key := ""
var _polar_i := 0

func _polar_tick() -> void:
	var key := "%.1f|%s|%s|%.2f|%.2f|%s|%s|%.1f" % [Settings.wind_kts, Settings.sail_model, Settings.board_model,
			mf, Settings.outhaul, Settings.fin_cm, area, sail_pow]
	if key != _polar_key:
		_polar_key = key
		_polar_i = 0
		if _polar.size() != 19:
			_polar.resize(19)
			_polar.fill(0.0)
	if _polar_i < 19:
		var a := float(_polar_i) * 10.0
		_polar[_polar_i] = 0.0 if a < 30.0 else _sim_reach(Settings.wind_ms(), a, 260).x * MS_TO_KTS
		_polar_i += 1

## Indice de toilage -1..1 depuis le rapport force bordée / capacité du planchiste.
## Échelle logarithmique large (remi 22h28 : trop sensible) : 0,85 = idéal, x2,2 = +1, /2,2 = -1.
## « Bien toilé » couvre à peu près de 0,55 à 1,35, soit deux tailles de voile de chaque côté.
static func power_of(idx: float) -> float:
	return clampf(log(maxf(idx, 0.01) / 0.85) / log(2.2), -1.0, 1.0)

func _power_label(p: float) -> String:
	if p < -0.55:
		return "Sous-toilé"
	if p > 0.6:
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

	if ai == null:
		_build_tail_spray(tex)

	splash_fx = SplashFx.new()
	add_child(splash_fx)

	drops = DropletsScript.new()
	hull.add_child(drops)

	if ai == null:
		wake = Wake.new()
		wake.top_level = true
		add_child(wake)

func respawn(spawn: Dictionary) -> void:
	_tumble_reset()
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
		PerfLog.b()
		_step(dt / n)
		PerfLog.e("j_physique")
	_fall_vib_tick(dt)
	PerfLog.b()
	_update_visuals(dt)
	PerfLog.e("j_visuel")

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

	var steer_in := _in_str("abattre") - _in_str("lofer")
	# commandes en flèches : gauche/droite tournent la planche à l'écran, quel que soit le bord
	steer_in += (_in_str("gauche") - _in_str("droite")) * side
	steer_in = clampf(steer_in, -1.0, 1.0)
	# inertie : le pied et le mât s'engagent progressivement (~0,35 s), pas de coup de volant
	steer = move_toward(steer, steer_in, dt * (2.8 if absf(steer_in) > absf(steer) else 4.0))
	var sheet_in := _in_str("border") - _in_str("deborder")
	pump_cd -= dt
	pump_anim = maxf(pump_anim - dt * PUMP_RATE, 0.0)
	energy.tick(dt)
	points_pop = 0
	fins_pop = 0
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
	flip_anim = maxf(flip_anim - dt * 1.5, 0.0)

	var sailing := state == S.SAILING or state == S.JIBE or state == S.AIR
	if sailing:
		sheet = clampf(sheet + sheet_in * 0.55 * dt, 0.0, 1.0)
		if stamina <= 0.0:
			sheet = move_toward(sheet, 0.2, dt)
		# réflexe : surchargé, le planchiste choque un peu tout seul (sauf s'il borde volontairement)
		if force_ratio > 1.1 and (sheet_in <= 0.0 or force_ratio > 1.4):
			sheet = maxf(sheet - (force_ratio - 1.1) * 1.2 * dt, 0.0)
		# surtoilé : impossible de border complètement, la voile reste ouverte et tire vers le haut
		# plus tolérant (remi 22h28) : la voile ne reste ouverte qu'en vrai surtoilé
		var op := smoothstep(0.55, 1.0, power)
		sheet_max = lerpf(1.0, 0.55, op)
		if sheet > sheet_max:
			sheet = move_toward(sheet, sheet_max, dt * 1.5)

	# --- Voile -------------------------------------------------------------
	sail_force = Vector3.ZERO
	flutter = 0.0
	if sailing and va > 0.3:
		sail_force = _sail(app_wind, va, right)
	# voile à contre : choquée à fond et poussée au-delà, le vent la plaque à l'envers et freine
	# (utile en régate pour casser sa vitesse avant la ligne ou une bouée)
	if state == S.SAILING and sheet <= 0.02 and sheet_in < -0.5:
		brake_k = minf(brake_k + dt * 1.4, 1.0)
	else:
		brake_k = maxf(brake_k - dt * 3.0, 0.0)
	if brake_k > 0.0 and va > 0.3:
		var qb := 0.5 * RHO * area * va * va
		var fb := minf(qb * 1.15, _capacity(hooked, in_straps, vf) * 1.1) * brake_k
		sail_force = sail_force * (1.0 - brake_k) - fwd * fb * clampf(vf / 1.5 + 0.35, 0.0, 1.0)
		sheet_angle = lerpf(sheet_angle, 2.3, brake_k)
		flutter = maxf(flutter, 0.35 * brake_k)
	if sailing and va > 0.3:
		pass
	elif state == S.TACK:
		flutter = 0.8
	else:
		flutter = 0.3
	var drive := sail_force.dot(fwd)
	# surtoilé : la force part en gîte et en arrachement plutôt qu'en vitesse
	if state == S.SAILING and power > 0.55:
		drive *= 1.0 - 0.25 * smoothstep(0.55, 1.0, power)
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
		under_t = under_t + dt if (lean > 0.6 and mismatch < -0.75 and brake_k < 0.1) else maxf(under_t - dt * 2.0, 0.0)
		var backwind := signf(awa) != side and absf(awa) > 0.2 and absf(awa) < PI - 0.3 and va > 2.5 and brake_k < 0.1
		back_t = back_t + dt if backwind else maxf(back_t - dt * 2.0, 0.0)
		if over_t > 1.2:
			_fall("catapult", "Catapulte ! Choquez dans les rafales")
		elif under_t > 0.6:
			_fall("back", "Dévent ! Bordez quand le vent mollit")
		elif back_t > 0.9:
			_fall("back", "Voile à contre : tombé dans le lit du vent")

	# --- Ressenti bordé / choqué : manette, son, caméra ------------------------
	_feel_cd -= dt
	if sailing:
		var dsh := sheet - _prev_sheet
		if dsh < -0.012 and force_ratio > 0.5 and _feel_cd <= 0.0:
			# on choque sous charge : la voile se relâche et claque un peu
			sound.emit("sail_flap")
			_feel_cd = 0.6
		elif dsh > 0.01 and force_ratio > 0.8 and _feel_cd <= 0.0:
			# on borde dans la charge : la voile se tend d'un coup
			feel.emit(0.25 * clampf(force_ratio, 0.0, 1.5))
			_feel_cd = 0.5
		if ai == null and not Input.get_connected_joypads().is_empty():
			var ld := clampf(force_ratio, 0.0, 1.5)
			var weak := clampf(ld * 0.3 + chatter * 0.5 + planing * 0.08, 0.0, 1.0)
			var strong := clampf((ld - 0.85) * 0.9, 0.0, 1.0) + (0.45 if spinout_t > 0.0 else 0.0) + brake_k * 0.3
			_vib(weak, clampf(strong, 0.0, 1.0), 0.15)
	_prev_sheet = sheet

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
	# harnais automatique : dès qu'on prend un peu de vitesse avec de la pression dans la voile,
	# le rider s'accroche tout seul ; F le décroche (et le laisse décroché jusqu'au prochain
	# ralentissement) ou l'accroche plus tôt
	if vh.length() < 2.0:
		_hook_manual_off = false
		# presque arrêté : on se décroche (accroché à 2 nds, le corps se tordait)
		if hooked and state == S.SAILING:
			hooked = false
	if not hooked and not _hook_manual_off and state == S.SAILING and lean > 0.12 and vh.length() > 3.2:
		hooked = true
	if _in_tap("harnais") and sailing and state != S.AIR:
		if hooked:
			hooked = false
			_hook_manual_off = true
		elif lean > 0.15:
			_hook_manual_off = false
			hooked = true
		else:
			notify.emit("Trop peu de vent dans la voile pour crocheter", "info")

	# --- Planche -----------------------------------------------------------
	vf = vh.dot(fwd)
	var vl := vh.dot(right)
	if state != S.AIR:
		if vf > plane_on and drive > 120.0:
			var was := planing
			planing = minf(planing + 1.4 * dt, 1.0)
			# déjaugeage : la planche « décolle » de sa vague d'étrave, vraie accélération
			if was < 0.5 and planing >= 0.5 and state == S.SAILING:
				_plane_kick = 1.0
				sound.emit("sail_flap")
				sound.emit("planing_on")
				surge.emit(1.1)
				feel.emit(0.5)
				_vib(0.25, 0.6, 0.25)
		elif vf < plane_on - 0.8:
			planing = maxf(planing - 2.5 * dt, 0.0)
		var k := lerpf(K_DISP, k_plane, planing)
		var hull_drag := k * vf * absf(vf) + LIN_DRAG * vf + absf(yaw_rate) * vf * 14.0
		if state == S.FALL or state == S.WATER or state == S.WATERSTART:
			hull_drag += 60.0 * vf
		vf += (drive - hull_drag) / mass * dt
		if _plane_kick > 0.0:
			vf += 1.6 * _plane_kick * dt
			_plane_kick = maxf(_plane_kick - dt * 0.9, 0.0)
		# rafale qui arrive : la planche bondit (surtout au planing), molle : elle cale
		var dg := gust - _prev_gust
		_prev_gust = gust
		if state == S.SAILING and sheet > 0.3:
			vf += clampf(dg, -0.05, 0.05) * (6.0 + 10.0 * planing) * clampf(sheet * 1.4, 0.0, 1.0)
			# la rafale charge la voile : à-coup dans les bras et le champ qui s'ouvre
			_gust_acc = maxf(_gust_acc + dg, 0.0) * exp(-dt * 1.5)
			if _gust_acc > 0.12 and _gkick_cd <= 0.0 and planing > 0.3:
				_gkick_cd = 3.0
				_gust_acc = 0.0
				surge.emit(0.5)
				feel.emit(0.35)
				_vib(0.35, 0.2, 0.3)
		_gkick_cd -= dt
		# glisse sur la face des vagues : la pente pousse (forte en mode Nazaré).
		# Asymétrique : une vague dans le dos pousse franchement, alors que face à une vague
		# le nez relevé (scoop) et le volume avant font passer la planche par-dessus en freinant peu.
		if on_water and (state == S.SAILING or state == S.JIBE):
			var slope_f := _last_ws.y * fwd.x + _last_ws.z * fwd.z
			var wk: float = 0.12 + 0.6 * main.waves.giga
			# descente de vague tenue au planing : ça accélère et ça se récompense
			if slope_f < -0.05 and planing > 0.6 and state == S.SAILING:
				_wave_ride += dt
				if _wave_ride > 1.3 and not _wave_paid:
					_wave_paid = true
					surge.emit(0.7)
					_award(120 + int(absf(slope_f) * 900.0), "SURF DE VAGUE !", "trick", true)
			else:
				_wave_ride = maxf(_wave_ride - dt * 2.0, 0.0)
				if _wave_ride <= 0.0:
					_wave_paid = false
			if slope_f > 0.0:
				vf -= G * slope_f * wk * lerpf(0.4, 0.22, planing) * dt
			else:
				vf -= G * slope_f * (wk * 1.9 + 0.1) * dt
		vl += sidef / mass * dt / (1.0 + 0.5 * absf(vf))
		# l'aileron tient la dérive (spin-out retiré à la demande de remi)
		spinout_t = 0.0
		vl *= exp(-(2.5 + 1.4 * absf(vf)) * fin_k * dt)
		if state == S.WATER:
			# planche et voile dérivent sous le vent
			var drift := true_wind * 0.04
			vf = lerpf(vf, drift.dot(fwd), dt)
			vl = lerpf(vl, drift.dot(right), dt)
	else:
		vf += drive * 0.25 / mass * dt
		vf *= exp(-0.04 * dt)
		vl *= exp(-0.5 * dt)

	# pompage
	if _in_tap("pomper") and (state == S.SAILING or (state == S.JIBE and jibe_flipped)) and pump_cd <= 0.0 and stamina > 0.05:
		vf += 0.32 * (1.0 - planing * 0.6) * clampf(force_ratio * 2.0 + 0.4, 0.4, 1.2) * energy.pump_k()
		stamina -= 0.035
		energy.pumped()
		pump_cd = 0.45
		pump_anim = 1.0
		sound.emit("sail_flap")

	# --- Direction ---------------------------------------------------------
	match state:
		S.SAILING:
			var rate := (0.38 + 0.075 * minf(absf(vf), 12.0)) * (1.0 + 0.15 * planing)
			# abattée / lof plus progressifs : la planche s'engage puis tourne
			yaw_rate = lerpf(yaw_rate, steer * side * rate, 1.0 - exp(-1.7 * dt))
		S.JIBE:
			# tolérant : la planche continue de tourner même si on relâche un peu
			# appui « dans le virage » mesuré à l'écran (steer * side = sens de rotation voulu) :
			# après le passage de la voile, side change de signe ; sans ça les touches s'inversaient
			var cin := steer * side * jibe_side
			var carve := 0.4 + 0.6 * maxf(cin, 0.0) - 0.3 * maxf(-cin, 0.0)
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
	if _in_tap("manoeuvre") and state != S.AIR:
		_maneuver_pressed()
	match state:
		S.TACK:
			_tack_update(dt)
		S.JIBE:
			_jibe_update(dt)
		S.FALL:
			fall_t += dt / (1.1 if fall_kind == "catapult" else 0.9)
			if fall_t >= (1.8 if _tb_on else 1.0) and _fly_landed and not _fall_fading:
				# fondu court : le rider réapparaît prêt pour le waterstart, voile à plat de son côté
				_fall_fading = true
				if ai == null and main.has_method("fall_fade"):
					main.fall_fade(_fall_reset)
				else:
					_fall_reset()
		S.WATER:
			_water_update(dt)
		S.WATERSTART:
			_waterstart_update(dt, t)

	# --- Saut ----------------------------------------------------------------
	if state == S.SAILING or state == S.JIBE:
		if _in_held("saut"):
			# jauge qui monte puis redescend (va-et-vient) : lâcher dans la zone haute = appel parfait
			if jump_charge <= 0.0:
				_jump_dir = 1.0
			jump_charge += dt * 1.25 * _jump_dir
			if jump_charge >= 1.0:
				jump_charge = 1.0
				_jump_dir = -1.0
			elif jump_charge <= 0.05 and _jump_dir < 0.0:
				_jump_dir = 1.0
		elif jump_charge > 0.0:
			if vf > 3.0:
				var face := maxf((_last_ws.y * -sin(yaw) + _last_ws.z * -cos(yaw)) * vf, 0.0)
				var perfect := jump_charge >= JUMP_SWEET
				var pw := jump_charge * (1.3 if perfect else 1.0)
				# un saut de windsurf part surtout en hauteur : forte impulsion verticale
				var jv := maxf(vy, 0.0) + 1.2 + 3.0 * pw * clampf(vf / 10.0, 0.35, 1.1) + face * 0.45
				# vent fort : la voile arrache, on monte plus haut (boost réduit de moitié, petit vent inchangé)
				_jump_wk = smoothstep(7.5, 16.0, true_wind.length())
				jv += _jump_wk * (0.5 + 1.7 * pw * clampf(vf / 12.0, 0.4, 1.2) + face * 0.35)
				vy = jv * energy.jump_k()
				_take_off()
				if perfect:
					notify.emit("Appel parfait !", "good")
					sound.emit("pump")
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
	# carène : un peu enfoncée à l'arrêt, au ras de l'eau au planing (plus de planche noyée)
	var ride := water_h - 0.012 * (1.0 - planing)
	if state == S.AIR:
		var lift := clampf(0.1 * sheet * force_ratio, 0.0, 0.1) + 0.06 * _jump_wk * clampf(sheet, 0.3, 1.0) * clampf(1.0 - air_time / 2.2, 0.0, 1.0)
		vy -= G * (1.0 - lift) * dt
		pos.y += vy * dt
		air_time += dt
		max_height = maxf(max_height, pos.y - water_h)
		# en l'air la voile freine l'avancée : trajectoire plus verticale, moins de distance
		vf *= exp(-0.45 * dt)
		vl *= exp(-1.5 * dt)
		vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf + Vector3(cos(yaw), 0, -sin(yaw)) * vl
		# figures de style, tenues tant que la touche est enfoncée
		var hold_tt := _in_held("manoeuvre")
		var hold_f := _in_held("harnais")
		var hold_sp := _in_held("saut")
		_tt = move_toward(_tt, 1.0 if hold_tt else 0.0, dt * (3.2 if hold_tt else 2.6))
		_fo1 = move_toward(_fo1, 1.0 if hold_f else 0.0, dt * 5.0)
		_fo2 = move_toward(_fo2, 1.0 if (hold_f and hold_sp) else 0.0, dt * 4.0)
		_tw = move_toward(_tw, 1.0 if (hold_sp and not hold_f) else 0.0, dt * 4.5)
		if _tt > 0.8: _tt_time += dt
		if _fo2 > 0.8: _fo2_time += dt
		elif _fo1 > 0.8: _fo1_time += dt
		if _tw > 0.8: _tw_time += dt
		# tenir une figure fatigue (style tenu, flip ou hélico lancé) : pas d'enchaînement sans fin
		if _tt > 0.5 or _fo1 > 0.5 or _tw > 0.5 or absf(air_pitch_rate) > 3.0 or absf(air_spin_rate) > 2.5:
			energy.spend(Energy.AIR_TRICK_DRAIN * dt)
		# flèche haut : on borde, le nez monte, le corps part en arrière ; tenue, la planche passe
		# par-dessus : backflip. Flèche bas : le nez plonge, tenue : frontflip.
		var ud := _arrow_ud()
		var lr := _arrow_lr()
		air_pitch_rate = lerpf(air_pitch_rate, ud * 9.0 / sqrt(sail_weight) * energy.air_k(), 1.0 - exp(-5.0 * dt))
		pitch += air_pitch_rate * dt
		air_rot += air_pitch_rate * dt
		# en l'air on part toujours vers l'arrière : buste reculé, voile bordée en arrière
		air_back = lerpf(air_back, 0.65 + 0.35 * maxf(ud, 0.0), 1.0 - exp(-6.0 * dt))
		# flèches gauche / droite : hélico, la planche tourne à plat sous la voile
		air_spin_rate = lerpf(air_spin_rate, lr * 6.5 / sqrt(sail_weight) * energy.air_k(), 1.0 - exp(-4.0 * dt))
		air_spin += air_spin_rate * dt
		# touches lâchées : la planche se recale d'elle-même vers une réception propre
		# (tour complet le plus proche, nez à peine levé), pour que re-atterrir reste facile
		# en vol, le matériel n'est plus stable : il pique ou cabre et tourne de lui-même
		# (rafale dans la voile, appel de travers). Les flèches servent soit à lancer une
		# figure, soit à rééquilibrer ; le rappel automatique ne fait plus qu'aider un peu.
		var wob := sin(air_time * 4.3 + _air_drift.x * 3.0) * 0.35
		pitch += (_air_drift.x + wob * absf(_air_drift.x)) * dt
		air_spin += _air_drift.y * dt
		if absf(ud) < 0.1:
			var surf := atan(_last_ws.y * -sin(yaw) + _last_ws.z * -cos(yaw))
			# nez levé franchement à la montée, encore un peu à la descente (réception sur l'arrière)
			var tgt := surf + (0.42 if vy > 0.0 else 0.16) + roundf((pitch - surf) / TAU) * TAU
			pitch = lerpf(pitch, tgt, 1.0 - exp(-(1.6 if vy > 0.0 else 0.8) * dt))
			air_pitch_rate = lerpf(air_pitch_rate, 0.0, 1.0 - exp(-4.0 * dt))
		if absf(lr) < 0.1:
			air_spin = lerpf(air_spin, roundf(air_spin / TAU) * TAU, 1.0 - exp(-0.6 * dt))
			air_spin_rate = lerpf(air_spin_rate, 0.0, 1.0 - exp(-4.0 * dt))
		# table top : la planche se couche sur le côté, sous la voile
		roll = lerpf(roll, side * 1.05 * _tt, 1.0 - exp(-(5.0 if _tt > 0.01 else 2.0) * dt))
		# voile dans l'eau pendant une figure : au-delà d'un bout de voile, elle accroche et
		# casse le mouvement (chute) ; si seule une petite part touche, juste de l'écume
		_sail_splash_cd -= dt
		# tolérance : seule une voile franchement plongée (35 cm sous la surface) accroche
		var wets := _sail_wet2(t, 0.0, 0.35)
		var wet: Vector3 = wets[0]
		var wet_deep: Vector3 = wets[1]
		# jamais au décollage ni en montée (sur la face d'une vague, le bas de voile frôle l'eau)
		if wet_deep.x > 0.3 and air_time > 0.6 and vy < 0.0:
			_fall("catapult", "La voile a accroché l'eau")
		elif wet.x > 0.02 and _sail_splash_cd <= 0.0:
			_sail_splash_cd = 0.35
			_splash_at(Vector3(wet.y, 0.0, wet.z), clampf(wet.x * 4.0, 0.2, 0.6))
		elif pos.y <= ride and vy < 0.0:
			_land(ws)
	else:
		# planche plaquée : le poids du rider et la succion de la carène la gardent sur l'eau.
		# Sous la surface, ressort ferme ; au-dessus, un rappel modéré : le petit clapot reste
		# collé, mais une vraie rampe (houle, vague de bord, gros clapot) lance la planche.
		# le ressort suit une surface lissée : la houle porte la planche, le clapot rapide
		# (vagues courtes passées à pleine vitesse) n'est plus recopié en tremblement
		if absf(_ride_s - ride) > 0.4:
			_ride_s = ride
			_ride_sv = surf_vy
		var rk := 1.0 - exp(-4.5 * dt)
		var ride_p := _ride_s
		_ride_s = lerpf(_ride_s, ride, rk)
		_ride_sv = (_ride_s - ride_p) / maxf(dt, 0.001)
		# lissage seulement en vitesse : à l'arrêt la planche suit chaque vague (elle flotte)
		var sm_k := 0.75 * smoothstep(3.0, 8.0, vh.length())
		var rt := lerpf(ride, _ride_s, sm_k)
		var sv := clampf(lerpf(surf_vy, _ride_sv, sm_k), -6.0, 6.0)
		# le ressort vise RIDE_UP au-dessus de ride : avec le poids, l'équilibre tombe ~1 cm au-dessus
		if pos.y < rt + RIDE_UP:
			# +3 cm : compense le poids avec ce ressort plus souple (équilibre inchangé)
			vy += ((rt + RIDE_UP + 0.03 - pos.y) * 110.0 - (vy - sv) * 20.0) * dt
		else:
			var above := pos.y - (ride + RIDE_UP)
			vy -= (above * 38.0 + maxf(vy - sv, 0.0) * 3.5) * dt
		vy -= G * dt
		pos.y += vy * dt
		# décollage naturel : la planche monte vite et la surface se dérobe sous elle (crête
		# passée), à bonne vitesse ; ou elle est déjà bien au-dessus de l'eau en montant
		# (seuils relevés : seule une vraie rampe lance la planche, plus de petits sauts sur le clapot)
		var ramp := vy > 2.3 and vy - surf_vy > 1.7 and vh.length() > 6.0 and pos.y > ride + RIDE_UP + 0.05
		if state == S.SAILING and (ramp or (pos.y > ride + 0.6 and vy > 2.8)):
			_take_off()
		pos.y = maxf(pos.y, ride - 0.4)

	on_water = state != S.AIR and pos.y < water_h + 0.3
	_ground(dt)
	_bounds(dt)
	# nouveau record de vitesse de la session : on le fait sentir
	var spd := vh.length()
	_spd_rec_cd -= dt
	if spd > _spd_rec + 0.5 and spd * MS_TO_KTS > 18.0 and state == S.SAILING:
		if _spd_rec_cd <= 0.0 and _spd_rec > 0.0:
			_spd_rec_cd = 8.0
			notify.emit("Record de vitesse : %d nds" % int(round(spd * MS_TO_KTS)), "good")
			surge.emit(0.6)
		_spd_rec = spd
	max_speed = maxf(max_speed, spd)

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
	camber = clampf(0.35 + cl * 0.4, 0.3, 0.95) * lerpf(1.15, 0.7, float(_gs("outhaul")))
	var q := 0.5 * RHO * area * SAIL_EFF * va * va * sail_pow
	# une bordure dure ouvre la chute : la voile « lâche » une partie des rafales
	q *= 1.0 - 0.28 * float(_gs("outhaul")) * clampf(gust - 1.0, 0.0, 0.5)
	# indice de puissance : force bordée optimale rapportée à la capacité du planchiste
	var full := q * _coeffs(alpha_stall * 0.85).length()
	power_idx = full / _capacity(true, 1.0, vh.length())
	power = lerpf(power, power_of(power_idx), 0.05)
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
		# virement ou empannage : au près on vire, au portant on empanne ; entre les deux
		# (travers, 70 à 115°), c'est le sens où l'on tourne qui décide (abattre = empannage)
		if _wants_tack():
			state = S.TACK
			man_t = 0.0
			tack_from = yaw
			var new_twa := -signf(twa) * deg_to_rad(52.0)
			tack_d = new_twa - twa
			flip_from_side = side
			hooked = false
			pass
		else:
			state = S.JIBE
			man_t = 0.0
			jibe_side = side
			jibe_flipped = false
			jibe_min_plane = planing
			hooked = false
			_jibe_armed = false
			_jibe_win = -1.0
			_jibe_late = false
			_lay = 0.0
			_lay_max = 0.0
			if planing > 0.4:
				notify.emit("Jibe : abattez puis validez", "info")
			else:
				notify.emit("Jibe : abattez, la voile passera devant", "info")
	elif state == S.JIBE and not jibe_flipped:
		# validation : un appui pendant la fenêtre d'une seconde fait passer la voile
		if _jibe_win >= 0.0:
			_jibe_flip()

## Ce que fera la touche de manœuvre : choquer en appuyant = toujours le jibe, border =
## virement ; sinon au près on vire, au portant on jibe, au travers le sens du virage décide.
func _wants_tack() -> bool:
	if _in_str("deborder") > 0.3:
		return false
	if _in_str("border") > 0.3:
		return true
	var a_twa := absf(twa)
	var want_tack := a_twa < deg_to_rad(95.0)
	if a_twa > deg_to_rad(70.0) and a_twa < deg_to_rad(115.0) and absf(steer) > 0.2:
		want_tack = steer < 0.0
	return want_tack

## Temps restant pour valider l'empannage (-1 si la fenêtre n'est pas ouverte).
func jibe_window() -> float:
	return _jibe_win if state == S.JIBE and not jibe_flipped else -1.0

## La voile passe devant le rider : elle pivote autour du mât, wishbone par-dessus le nez.
func _jibe_flip() -> void:
	jibe_flipped = true
	flip_from_side = side
	side = -jibe_side
	# remi : seule manœuvre animée, la voile passe devant le rider en tournant autour du mât
	flip_anim = 1.0
	var mid := (win_min + win_max) * 0.5
	var quality := 1.0 - clampf(absf(jibe_phi - mid) / maxf(win_max - mid, 0.01), 0.0, 1.0)
	_jibe_armed = false
	_jibe_win = -1.0
	vf *= lerpf(0.93, 0.985, quality)
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	sound.emit("flip")

## Waterstart simplifié : 1) la voile se dégage toute seule et passe au vent, côté rider
## (Espace accélère), la planche s'oriente d'elle-même en travers du vent (Z / S aident) ;
## 2) maintenir D (border) : la voile tire le rider hors de l'eau, équilibre très tolérant ;
## 3) en haut, Espace pour un waterstart parfait (sinon il remonte tout seul).
var _fall_fading := false

## Après une chute (à couvert du fondu) : rider dans l'eau en position de waterstart,
## planche en travers du vent, voile déjà dégagée et à plat de son côté.
func _fall_reset() -> void:
	_loop_k = 0.0
	_land_soft = 0.0
	_sink = 0.0
	_fall_fading = false
	_tumble_reset()
	# téléport pendant le noir : plus aucun lissage, tout est en place quand l'image revient
	fly_off = Vector3.ZERO
	fly_v = Vector3.ZERO
	_fly_landed = true
	_v_side = 0.0
	if rider:
		rider.transform = Transform3D.IDENTITY
		if rider.has_method("snap_pose"):
			rider.snap_pose()
	if state != S.FALL:
		return
	state = S.WATER
	man_t = 0.0
	var sd := 1.0 if twa >= 0.0 else -1.0
	side = sd
	var w: Vector2 = main.wind.at(pos.x, pos.z)
	var from_t := -Vector3(w.x, 0.0, w.y).normalized() if w.length() > 0.01 else Vector3.FORWARD
	var want := sd * deg_to_rad(95.0)
	var best := yaw
	var be := 1e9
	for i in 360:
		var y := float(i) * TAU / 360.0
		var f := Vector3(-sin(y), 0.0, -cos(y))
		var r := Vector3(cos(y), 0.0, -sin(y))
		var e := absf(wrapf(atan2(from_t.dot(r), from_t.dot(f)) - want, -PI, PI))
		if e < be:
			be = e
			best = y
	yaw = best
	twa = want
	vh = Vector3.ZERO
	vf = 0.0
	vy = 0.0
	roll = 0.0
	pitch = 0.0
	pos.y = main.waves.sample(pos.x, pos.z, main.time_s).x
	rig_clear = 1.0
	_rig_tilt = 1.57
	if dbg_autoup:
		dbg_up()

func _water_update(dt: float) -> void:
	man_t += dt
	_hint_cd -= dt
	var rate := 1.0 / ((0.9 if _in_held("saut") else 2.2) * sail_weight)
	rig_clear = clampf(rig_clear + dt * rate, 0.0, 1.0)
	side = 1.0 if twa >= 0.0 else -1.0
	var target := side * deg_to_rad(95.0)
	var err := wrapf(twa - target, -PI, PI)
	# la voile dégagée oriente la planche en travers du vent ; le joueur peut aider
	yaw -= clampf(err * 0.9, -0.6, 0.6) * dt * (0.35 + 0.65 * rig_clear)
	yaw += steer * side * 0.85 * dt
	var tw := true_wind.length()
	ws_pull = 0.5 * RHO * area * SAIL_EFF * tw * tw * 1.25
	var rdy := rig_clear >= 1.0 and absf(err) < deg_to_rad(35.0)
	if man_t > 0.8 and _hint_cd <= 0.0:
		if not rdy:
			pass
		elif ws_pull < 80.0:
			notify.emit("Pas assez de vent pour sortir de l'eau : attendez une risée", "warn")
		else:
			notify.emit("Maintenez D pour repartir", "info")
		_hint_cd = 3.5
	if rdy and ws_pull >= 80.0 and _in_held("border"):
		state = S.WATERSTART
		man_t = 0.0
		ws_bal = 0.0
		_ws_push = -1.0
	if man_t > 40.0:
		died.emit("Trop longtemps à l'eau")

## Waterstart : bordé, la voile tire le rider hors de l'eau. Petit équilibre à tenir
## (lofer / abattre), très tolérant : la voile se recentre d'elle-même.
func _waterstart_update(dt: float, t: float) -> void:
	var dur := _ws_dur()
	if _ws_push >= 0.0:
		_ws_push -= dt
		# la planche prend déjà de la vitesse avant que le rider soit en place
		vf = lerpf(vf, 3.6, 1.0 - exp(-1.2 * dt))
		vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
		if _in_tap("saut"):
			_ws_success(true)
			return
		if _ws_push < 0.0:
			_ws_success(false)
		return
	if not _in_held("border"):
		man_t -= dt * 0.8
		ws_bal = lerpf(ws_bal, 0.0, 1.0 - exp(-2.0 * dt))
		if man_t < 0.0:
			state = S.WATER
			man_t = 0.0
		return
	var heavy := sail_weight
	var push := (sin(t * 1.7) * 0.55 + sin(t * 3.1 + 1.3) * 0.3 + (gust - 0.5) * 1.4) * (0.55 + 0.35 * heavy) * 0.45
	push += clampf((ws_pull - 260.0) / 400.0, -0.2, 0.4)
	ws_bal += (push * 0.8 - steer * side * 2.5) * dt
	ws_bal *= exp(-0.7 * dt)
	ws_bal = clampf(ws_bal, -1.4, 1.4)
	if ws_bal > 1.3:
		_ws_fail("La voile vous a écrasé : retombé dessous")
		return
	if ws_bal < -1.3:
		_ws_fail("Voile trop basse : elle retombe à l'eau")
		return
	var good := 1.0 - 0.7 * smoothstep(0.5, 1.1, absf(ws_bal))
	man_t += dt * good
	vf = lerpf(vf, 3.0 * pow(_ws_k(), 1.4), 1.0 - exp(-1.5 * dt))
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	if man_t >= dur:
		_ws_push = 1.0
		sound.emit("pump")

## Choc contre un obstacle flottant (barge) : la planche s'arrête net, catapulte.
func hit_obstacle(msg: String, kind := "catapult") -> void:
	if state == S.FALL or state == S.WATER:
		return
	var sp := vh.length()
	if sp < 2.0:
		vf = -0.5
		vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
		return
	sound.emit("land")
	_fall(kind, msg)
	vf = -0.8
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf

# --- Outils de développement (menu debug F3) -------------------------------
static var dbg_easy := false      # gameplay simplifié : pas de chute (sauf crash sur le sol)
static var dbg_autoup := false    # relevé direct après une chute, sans waterstart

## Enveloppe douce d'un coup de pompe (0 -> 1 -> 0 sur 0,5 s).
## Pompage = « porte » autour du mât : la main arrière choque un peu (la voile s'ouvre),
## puis borde d'un coup sec (elle se ferme au-delà du réglage), puis revient. La main
## avant et le mât ne bougent pas. -1..+1 : +1 ouverte, -1 bordée à fond.
func _pump_door() -> float:
	if pump_anim <= 0.0:
		return 0.0
	var u := 1.0 - pump_anim
	if u < 0.22:
		return smoothstep(0.0, 1.0, u / 0.22)
	if u < 0.45:
		return lerpf(1.0, -1.0, smoothstep(0.0, 1.0, (u - 0.22) / 0.23))
	return -1.0 + smoothstep(0.0, 1.0, (u - 0.45) / 0.55)

func _pump_e() -> float:
	# geste sec et continu : tirage en ~0,08 s (attaque rapide), puis retour vif et
	# amorti, sans à-coup aux deux bouts
	if pump_anim <= 0.0:
		return 0.0
	var u := 1.0 - pump_anim
	if u < 0.26:
		return sin(u / 0.26 * PI * 0.5)
	var r := (u - 0.26) / 0.74
	return 1.0 - r * r * (3.0 - 2.0 * r)


## Part directement au planing, pieds dans les straps, crocheté.
func dbg_plane() -> void:
	state = S.SAILING
	rider.set_fall("", 0.0)
	rig_clear = 0.0
	planing = 1.0
	in_straps = 1.0
	hooked = true
	lean = 0.8
	sheet = 0.7
	vf = maxf(plane_on + 3.0, 9.0)
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf

## Se relève immédiatement (après une chute ou dans l'eau).
func dbg_up() -> void:
	_fly_landed = true
	_ws_success(false)

## Téléporte le planchiste (cap conservé), arrêté et debout.
func dbg_teleport(p: Vector3) -> void:
	pos = Vector3(p.x, main.waves.sample(p.x, p.z, main.time_s).x, p.z)
	_prev_surface = pos.y
	vh = Vector3.ZERO
	vf = 0.0
	vy = 0.0
	state = S.SAILING
	rider.set_fall("", 0.0)
	planing = 0.0

func _ws_success(perfect: bool) -> void:
	state = S.SAILING
	sheet = 0.55
	# on enchaîne directement sur la posture de navigation penchée, jamais debout et droit
	lean = 0.65
	_seat = 0.6
	vf = maxf(vf, 3.4 if perfect else 3.0)
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	rig_clear = 0.0
	_ws_push = -1.0
	ws_bal = 0.0
	rider.set_fall("", 0.0)
	if perfect:
		_award(60, "Waterstart parfait", "good", false)
	else:
		notify.emit("Waterstart réussi", "good")

func _ws_fail(msg: String) -> void:
	state = S.WATER
	man_t = 0.0
	_ws_push = -1.0
	ws_bal = 0.0
	rig_clear = 0.35
	vf *= 0.3
	sound.emit("splash_big")
	_splash_at(pos, 0.35)
	notify.emit(msg, "warn")

func _tack_update(dt: float) -> void:
	# remi : virement net, sans animation : la planche est d'un coup sur l'autre bord
	yaw = tack_from + tack_d
	side = -flip_from_side
	vf *= 0.6
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	state = S.SAILING
	sheet = 0.45
	score += 50
	notify.emit("Virement réussi", "good")
	_v_side = 0.0
	_rig_snap = true
	if rider.has_method("snap_pose"):
		rider.snap_pose()
	return
	@warning_ignore("unreachable_code")
	man_t += dt
	var dur := 2.6
	var k := smoothstep(0.0, 1.0, man_t / dur)
	yaw = tack_from + tack_d * k
	if man_t / dur > 0.45 and side == flip_from_side:
		side = -flip_from_side
	vf *= exp(-0.8 * dt)
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	if man_t >= dur:
		state = S.SAILING
		sheet = 0.45
		score += 50
		notify.emit("Virement réussi", "good")

func _jibe_update(dt: float) -> void:
	man_t += dt
	var same := signf(twa) == jibe_side
	jibe_phi = (PI - absf(twa)) * (-1.0 if same else 1.0)
	var s01 := clampf(vf / 12.0, 0.0, 1.0)
	var center := lerpf(0.14, -0.1, s01)
	var hw := lerpf(0.8, 0.5, s01)
	win_min = center - hw
	win_max = center + hw
	jibe_min_plane = minf(jibe_min_plane, planing)
	# variante voile couchée : maintenir E pendant la courbe, au planing
	var lay_on := false   # variante couchée retirée (remi : jibe simple)
	_lay = move_toward(_lay, 1.0 if lay_on else 0.0, dt * (2.2 if lay_on else 1.6))
	_lay_max = maxf(_lay_max, _lay)
	if not jibe_flipped:
		# fenêtre de validation d'une seconde dès que la planche entre dans la zone de bascule
		if _jibe_win < 0.0 and jibe_phi >= win_min:
			_jibe_win = JIBE_WIN
		elif _jibe_win >= 0.0:
			if _lay > 0.7 and _in_held("manoeuvre"):
				_jibe_flip()   # empannage couché : le maintien de E vaut validation
			else:
				_jibe_win -= dt
				if _jibe_win <= 0.0:
					# trop tard : la voile passe quand même, mais mal (grosse perte de vitesse)
					_jibe_late = true
					_jibe_flip()
					vf *= 0.8
					vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
					notify.emit("Trop tard : la voile passe mal", "info")
	elif absf(twa) < deg_to_rad(128.0):
		state = S.SAILING
		if _jibe_late:
			score += 30
			notify.emit("Jibe laborieux", "info")
		elif _lay_max > 0.7 and jibe_min_plane > 0.35:
			_award(400, "Jibe couché !", "trick", true)
		elif jibe_min_plane > 0.5:
			score += 250
			notify.emit("Jibe planant !", "trick")
		else:
			score += 100
			notify.emit("Jibe réussi", "good")
	if absf(twa) < deg_to_rad(70.0) and not jibe_flipped:
		state = S.SAILING
		notify.emit("Jibe abandonné", "info")

## Vol du planchiste après une catapulte, puis retour à la nage vers la planche.
func _fly_update(dt: float) -> void:
	if not _fly_landed:
		fly_v.y -= G * dt
		fly_off += fly_v * dt
		if fly_off.y <= 0.0 and fly_v.y < 0.0:
			fly_off.y = 0.0
			_fly_landed = true
			_fall_vib_impact(fly_v.length())
			_splash_at(to_global(fly_off), clampf(0.45 + fly_v.length() / 9.0, 0.5, 1.0))
			_splash_at(to_global(fly_off + Vector3(0.0, 0.0, -0.6)), clampf(fly_v.length() / 10.0, 0.35, 0.9))
			sound.emit("splash_big")
			fly_v = Vector3(fly_v.x, 0.0, fly_v.z) * 0.3
	else:
		fly_v *= exp(-3.0 * dt)
		fly_off += fly_v * dt
		if state == S.WATER or state == S.WATERSTART:
			fly_off = fly_off.lerp(Vector3.ZERO, 1.0 - exp(-1.6 * dt))
		elif state != S.FALL:
			fly_off = Vector3.ZERO
	_tumble_update(dt)

## Points avec le multiplicateur de combo ; une figure ou un boost relance le combo.
## Une figure ("trick") du joueur rapporte aussi des FINS (fins < 0 : barème de base, 150).
func _award(pts: int, msg: String, kind: String, chain: bool, fins: int = -1) -> void:
	var gained := pts * combo
	energy.reward(pts, kind)
	score += gained
	points_pop = gained
	if kind == "trick" and ai == null:
		var fg := Wallet.for_trick(fins if fins >= 0 else Wallet.BASE, combo)
		Wallet.add(fg)
		fins_pop += fg
	notify.emit(msg + ("  ×%d" % combo if combo > 1 else ""), kind)
	if chain:
		combo = mini(combo + 1, 5)
		combo_t = 8.0

## Risée en approche : on regarde au vent si une plaque de vent fort arrive.
func _gust_watch(dt: float) -> void:
	if ai != null:
		return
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
	if dbg_easy and _crash_t <= 0.0:
		return
	if OS.get_cmdline_user_args().has("shot"):
		print("CHUTE ", kind, " : ", msg, " force_ratio=", force_ratio, " lean=", lean, " sheet=", sheet, " vf=", vf, " twa=", rad_to_deg(twa), " awa=", rad_to_deg(awa), " side=", side, " state=", state)
	state = S.FALL
	energy.spend(Energy.CATAPULT_COST if kind == "catapult" else Energy.FALL_COST)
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
	# le rider part en avant et la planche aussi : elle garde de l'élan et glisse encore
	vf *= 0.62 if kind == "catapult" else 0.7
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	_slap_done = false
	if kind == "catapult":
		# le nez pique sous la traction du gréement, puis la planche se recabre
		pitch_v -= 2.2 * clampf(pre_speed / 10.0, 0.3, 1.0)
	# la planche dérive un peu en lacet (léger, lisible)
	yaw_rate += (randf_range(0.2, 0.45) * (1.0 if randf() < 0.5 else -1.0)) * clampf(pre_speed / 9.0, 0.2, 1.0)
	if ai == null and main != null and main.get("camera") != null:
		main.camera.impulse(clampf(pre_speed / 7.0, 0.5, 1.9))
	combo = 1
	combo_t = 0.0
	if kind == "catapult":
		# l'élan projette le planchiste par-dessus le wishbone : plus on va vite, plus il vole loin
		fly_off = Vector3.ZERO
		# catapulte : arraché par-dessus le wishbone, projeté loin et haut, en salto avant
		# violence proportionnelle à la vitesse : lent = il tombe juste devant, sans salto
		var vk := 1.0 if _crash_air else smoothstep(3.5, 10.0, pre_speed)
		# un seul arc propre vers l'avant, dans l'axe de la planche
		fly_v = Vector3(-side * 0.15, 0.0, -1.0).normalized() * pre_speed * lerpf(0.3, 0.6, vk) + Vector3(0.0, lerpf(0.9, 2.2 + pre_speed * 0.12, vk), 0.0)
		_fly_landed = false
		# rotation calée sur la durée du vol : plongeon tête la première (~85°),
		# un salto avant complet seulement sur un saut raté
		var tf := maxf(2.0 * fly_v.y / G, 0.3)
		var turn := TAU if _crash_air else 1.5 * smoothstep(0.3, 0.9, vk)
		_fly_spin_w = -turn / tf
		# saut raté : la planche et le gréement (toujours reliés) font un seul looping lent
		if _crash_air:
			_tb_on = true
			_tb_sep = false
			_tb_p = Vector3.ZERO
			_tb_a = Vector3.ZERO
			_tb_v = Vector3(0.0, 2.6 + pre_speed * 0.08, -pre_speed * 0.2)
			_tb_w = Vector3(-randf_range(3.0, 4.0), 0.0, 0.0)
	elif kind == "back":
		# dévent : il part en arrière, côté au vent, sans être projeté vers l'avant
		fly_off = Vector3.ZERO
		fly_v = Vector3(side, 0.0, 0.25).normalized() * (0.9 + pre_speed * 0.06) + Vector3(0.0, 0.5, 0.0)
		_fly_landed = false
	elif pre_speed > 3.0:
		# chute ordinaire : il bascule vers l'avant de la planche
		fly_off = Vector3.ZERO
		fly_v = Vector3(-side * 0.15, 0.0, -1.0).normalized() * pre_speed * 0.35 + Vector3(0.0, 1.1 + pre_speed * 0.04, 0.0)
		_fly_landed = false
	notify.emit(msg, "bad")
	_fall_vib_start(kind, pre_speed)
	sound.emit("catapult" if kind == "catapult" else "splash_big")
	_splash_at(pos, clampf(pre_speed / 9.0, 0.3, 1.0) * (1.0 if kind == "catapult" else 0.85))
	if pre_speed > 6.0:
		# seconde gerbe au nez qui pique
		_splash_at(pos + Vector3(-sin(yaw), 0, -cos(yaw)) * 1.0, clampf(pre_speed / 12.0, 0.3, 0.9))

var _sail_splash_cd := 0.0
# chutes spectaculaires : salto du rider en catapulte, planche qui part seule en loopings
var _crash_air := false
var _fly_spin := 0.0
var _fly_spin_w := 0.0
var _tb_on := false
var _tb_sep := false
var _tb_p := Vector3.ZERO
var _tb_v := Vector3.ZERO
var _tb_a := Vector3.ZERO
var _tb_w := Vector3.ZERO

func _tumble_update(dt: float) -> void:
	# salto du rider pendant le vol (pivot au bassin), redressé une fois dans l'eau
	if not _fly_landed and state == S.FALL:
		_fly_spin += _fly_spin_w * dt
	else:
		_fly_spin = lerpf(_fly_spin, roundf(_fly_spin / TAU) * TAU, 1.0 - exp(-5.0 * dt))
		if absf(_fly_spin - roundf(_fly_spin / TAU) * TAU) < 0.01:
			_fly_spin = 0.0
	var piv := Vector3(0.0, 0.95, 0.0)
	var rb := Basis(Vector3.RIGHT, _fly_spin)
	# chute : une fois dans l'eau, le rider coule et disparaît sous la surface jusqu'au fondu
	var sink_t := 2.0 if (state == S.FALL and _fly_landed and fall_t > 0.3) else 0.0
	_sink = move_toward(_sink, sink_t, dt * (3.2 if sink_t > _sink else 6.0))
	rider.transform = Transform3D(rb, fly_off + piv - rb * piv - Vector3(0.0, _sink, 0.0))
	if board == null:
		return
	if not _tb_on:
		board.transform = Transform3D.IDENTITY
		return
	_tb_v.y -= G * dt
	_tb_p += _tb_v * dt
	_tb_a += _tb_w * dt
	if _tb_p.y <= 0.0 and _tb_v.y < 0.0:
		var hit := -_tb_v.y
		_tb_p.y = 0.0
		if hit > 1.2:
			# grosses gerbes à chaque impact (planche, et voile quand elles sont liées)
			var gp := to_global(_tb_p)
			_splash_at(gp, clampf(0.45 + hit / 6.0, 0.5, 1.0))
			if not _tb_sep:
				_splash_at(to_global(_tb_p + board.transform.basis.y * 2.0), clampf(0.4 + hit / 7.0, 0.45, 1.0))
			if hit > 3.0:
				sound.emit("splash_big")
			_tb_v = Vector3(_tb_v.x * 0.5, hit * 0.2, _tb_v.z * 0.5)
			_tb_w *= 0.3
		else:
			_tb_v = Vector3(_tb_v.x * 0.9, 0.0, _tb_v.z * 0.9)
	if _tb_p.y <= 0.001 and absf(_tb_v.y) < 0.01:
		# à plat sur l'eau : la planche se repose à l'endroit et revient sous le gréement
		_tb_w = _tb_w.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * dt))
		var up_a := Vector3(roundf(_tb_a.x / TAU) * TAU, _tb_a.y, roundf(_tb_a.z / TAU) * TAU)
		_tb_a = _tb_a.lerp(up_a, 1.0 - exp(-3.0 * dt))
		_tb_p = _tb_p.lerp(Vector3.ZERO, 1.0 - exp(-0.8 * dt))
		_tb_v *= exp(-3.0 * dt)
	var bb := Basis.from_euler(_tb_a)
	var cg := Vector3(0.0, 0.1, 0.5) if _tb_sep else Vector3(0.0, 0.6, 0.2)
	board.transform = Transform3D(bb, _tb_p + cg - bb * cg)
	if not _tb_sep and rig:
		# le gréement suit la planche (pied de mât) : ils volent ensemble
		rig.transform = board.transform * rig.transform

func _tumble_reset() -> void:
	_tb_on = false
	_tb_sep = false
	_crash_air = false
	_fly_spin = 0.0
	_fly_spin_w = 0.0
	if board:
		board.transform = Transform3D.IDENTITY

var _flat_k := 0.0
var _sink := 0.0               # enfoncement du rider sous l'eau après une chute
var _jump_wk := 0.0            # part du vent fort dans le dernier saut (0..1)
var _jibe_dip_cd := 0.4       # pas de chute voile plantée juste en entrant dans l'empannage

## Part de la voile sous la surface (0..1) et point moyen du contact : Vector3(part, x, z).
func _sail_wet(t: float, depth := 0.0) -> Vector3:
	return _sail_wet2(t, depth, depth)[0]

## Même test pour deux profondeurs à la fois (une seule lecture de la mer par point).
## Perfs : un point de la voile plus haut que la plus haute vague possible (_sea_top) ne peut
## pas être mouillé, on ne calcule pas la mer dessous (l'empannage testait 28 points jusqu'à
## 7 fois par pas : ~10 ms par planchiste). Résultat identique.
## reuse : reprend les hauteurs de mer du dernier appel (même voile, à peine déplacée : boucle
## qui redresse le gréement pendant l'empannage) au lieu de les recalculer.
var _wet_h := PackedFloat32Array()

func _sail_wet2(t: float, d0: float, d1: float, reuse := false) -> Array:
	if rig == null:
		return [Vector3.ZERO, Vector3.ZERO]
	# IA (sauf tout près de la caméra) : moins de points testés, et seulement ceux assez bas
	var cheap := ai != null and lod > 0
	var pts := rig.sail_points(3 if cheap else 6)
	var top := _sea_top() - minf(d0, d1)
	var n0 := 0
	var n1 := 0
	var s0 := Vector2.ZERO
	var s1 := Vector2.ZERO
	if not reuse or _wet_h.size() != pts.size():
		reuse = false
		_wet_h.resize(pts.size())
		_wet_h.fill(-1e9)
	for pi in pts.size():
		var p: Vector3 = pts[pi]
		if cheap and p.y > water_h + 2.5:
			continue
		if p.y >= top:
			continue
		var h: float = _wet_h[pi]
		if not reuse or h < -1e8:
			h = main.waves.height(p.x, p.z, t)
			_wet_h[pi] = h
		if p.y < h - d0:
			n0 += 1
			s0 += Vector2(p.x, p.z)
		if p.y < h - d1:
			n1 += 1
			s1 += Vector2(p.x, p.z)
	var r0 := Vector3.ZERO if n0 == 0 else Vector3(float(n0) / pts.size(), s0.x / n0, s0.y / n0)
	var r1 := Vector3.ZERO if n1 == 0 else Vector3(float(n1) / pts.size(), s1.x / n1, s1.y / n1)
	return [r0, r1]

## Plus haute surface possible de la mer : borne stricte de WaveField._sum (chaque facteur
## de groupe, de zone, de rafale et d'enveloppe pris à son maximum).
func _sea_top() -> float:
	var wf = main.waves
	var ga := absf(Settings.gust_pct / 100.0)
	var chop_k := 1.65 * 1.35 * 1.7 * (1.0 + 0.6 * ga)
	var s := 0.0
	for i in wf.a_list.size():
		var a: Vector4 = wf.a_list[i]
		if a.w <= 0.0:
			continue
		var kz: float = wf.b_list[i].z
		s += a.w * (1.6 if kz < 0.5 else (1.35 if kz > 1.5 else chop_k))
	return s + 0.05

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
	_style_reset()
	# instabilité du vol : plus on part vite et chargé, plus ça dérive
	var kk := clampf(vh.length() / 10.0, 0.4, 1.3) * (0.7 + 0.3 * sail_weight)
	_air_drift = Vector2(randf_range(0.25, 0.6) * (1.0 if randf() < 0.5 else -1.0),
			randf_range(0.2, 0.55) * (1.0 if randf() < 0.5 else -1.0)) * kk

## Remet à zéro les figures en l'air (au décollage et à la réception).
func _style_reset() -> void:
	_tt = 0.0
	_fo1 = 0.0
	_fo2 = 0.0
	_tw = 0.0
	_tt_time = 0.0
	_fo1_time = 0.0
	_fo2_time = 0.0
	_tw_time = 0.0

## Flèches haut / bas et gauche / droite, quel que soit le schéma de commandes.
func _arrow_ud() -> float:
	if ai != null:
		return ai.arrow_ud
	if Settings.controls == "classique":
		return _in_str("abattre") - _in_str("lofer")
	return _in_str("border") - _in_str("deborder")

func _arrow_lr() -> float:
	if ai != null:
		return ai.arrow_lr
	if Settings.controls == "classique":
		return _in_str("deborder") - _in_str("border")
	return _in_str("gauche") - _in_str("droite")

func _land(ws: Vector4) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var surf_pitch := atan(ws.y * fwd.x + ws.z * fwd.z)
	var e := wrapf(pitch - surf_pitch, -PI, PI)
	# après un salto, pitch vaut 2*PI + e : on le ramène au même angle visuel, sinon le
	# clamp de l'assiette le recale d'un coup (téléportation à l'endroit)
	pitch = surf_pitch + e
	var impact := -vy
	var h := max_height
	# les jambes et la carène encaissent : on garde une partie de la vitesse verticale, le
	# ressort de flottaison finit d'amortir (plus de planche recollée d'un coup à l'eau)
	vy *= 0.3
	# hélico : il faut retomber dans l'axe de la trajectoire
	var spin_err := wrapf(air_spin, -PI, PI)
	var spins := absf(air_spin) / TAU
	air_spin = 0.0
	air_spin_rate = 0.0
	# le nez garde l'orientation de la réception : la planche dérape puis se recale
	_skid = spin_err
	# figure de style pas rentrée à la réception : chute
	if _tt > 0.45:
		_style_reset()
		_fall("catapult", "Table top pas rentrée à temps")
		return
	if maxf(_fo1, _fo2) > 0.5:
		_style_reset()
		_fall("normal", "Pieds hors des straps à la réception")
		return
	# retombé hors de l'axe : sans vitesse ce n'est pas grave, la planche s'arrête dans son
	# nouveau cap (demi-tours en l'air possibles) ; avec de la vitesse, ça reste une chute
	var spin_tol := lerpf(PI + 0.1, 0.9, smoothstep(4.0, 9.0, absf(vf)))
	var soft_off := absf(e) < 0.9 and absf(spin_err) >= 0.9 and absf(spin_err) < spin_tol
	if soft_off:
		yaw += spin_err
		_skid = 0.0
		vf *= maxf(cos(spin_err), 0.0) * 0.35
		fwd = Vector3(-sin(yaw), 0, -cos(yaw))
		vh = fwd * vf
		var wv: Vector2 = main.wind.at(pos.x, pos.z)
		if wv.length() > 0.01:
			var ft := -Vector3(wv.x, 0.0, wv.y).normalized()
			var rt := Vector3(cos(yaw), 0, -sin(yaw))
			twa = atan2(ft.dot(rt), ft.dot(fwd))
			var ns := 1.0 if twa >= 0.0 else -1.0
			if ns != side:
				# la voile passe de l'autre côté, comme un empannage
				flip_from_side = side
				side = ns
				flip_anim = 1.0
		if absf(spin_err) > 2.2:
			notify.emit("Demi-tour !", "info")
		spin_err = 0.0
	if absf(e) < 0.9 and absf(spin_err) < 0.9:
		state = S.SAILING
		# réception à peu près bonne : on se redresse progressivement (assiette et cap)
		if absf(e) > 0.25 or absf(spin_err) > 0.25 or soft_off or absf(air_rot) > 2.5 or spins > 0.8:
			_land_soft = 1.0
		var turns := absf(air_rot) / TAU
		var pts := int(h * 40.0 + air_time * 30.0)
		var trick := false
		if turns > 0.8:
			trick = true
			var fname := "BACKFLIP" if air_rot > 0.0 else "FRONTFLIP"
			var nt := int(round(turns))
			var fl_name := fname + " !"
			if nt == 2:
				fl_name = "DOUBLE " + fname + " !"
			elif nt >= 3:
				fl_name = "TRIPLE " + fname + " !"
			_award(600 * nt, fl_name, "trick", true, Wallet.flip_fins(nt))
		elif spins > 0.8:
			trick = true
			_award(500 * int(round(spins)), "HÉLICO !" if spins < 1.5 else "DOUBLE HÉLICO !", "trick", true, Wallet.spin_fins(int(round(spins))))
		# figures de style : moins de hauteur requise, points selon la difficulté et la tenue
		var style: Array[String] = []
		var spts := 0
		if _tt_time > 0.2:
			style.append("TABLE TOP")
			spts += 350 + int(_tt_time * 200.0)
		if _fo2_time > 0.15:
			style.append("NO-FOOTER")
			spts += 450 + int(_fo2_time * 250.0)
		elif _fo1_time > 0.2:
			style.append("ONE-FOOTER")
			spts += 220 + int(_fo1_time * 150.0)
		if _tw_time > 0.2:
			style.append("TWEAK")
			spts += 150 + int(_tw_time * 100.0)
		if not style.is_empty():
			trick = true
			if style.size() > 1:
				spts = int(spts * (1.0 + 0.35 * (style.size() - 1)))
			_award(spts, " + ".join(style) + " !", "trick", true, Wallet.BASE * style.size())
		_style_reset()
		# réception propre (à plat, dans l'axe) : la planche repart plus vite
		if absf(e) < 0.35 and absf(spin_err) < 0.35 and not soft_off and (h > 0.6 or trick):
			var gain := 1.2 + h * 0.5 + (1.5 if trick else 0.0)
			vf += gain
			vh = fwd * vf
			_award(80, "BOOST +%d nds" % maxi(1, int(round(gain * MS_TO_KTS))), "boost", true)
		if h > 2.0 and not trick:
			notify.emit("Saut de %.1f m" % h, "good")
		score += pts * combo
		# réception dure : on perd de la vitesse et la planche claque, sans jamais en mourir
		var hard := clampf((impact - 4.0) / 8.0, 0.0, 1.0)
		vf *= (0.98 if absf(e) < 0.35 else 0.9) - hard * 0.05
		if impact > 11.0:
			notify.emit("Réception dure", "info")
		vh = fwd * vf
		# réception pas parfaite : dérapage puis on se rattrape, accroupi, sans chute
		var bad := clampf(maxf(absf(e) - 0.2, absf(spin_err) - 0.15) / 0.6, 0.0, 1.0)
		_stumble = maxf(_stumble, 0.35 + 0.65 * bad if bad > 0.0 else 0.25 * clampf(impact / 8.0, 0.0, 1.0))
		vf *= 1.0 - 0.18 * bad
		vh = fwd * vf
		# réception amortie : les jambes encaissent, la planche ne claque plus
		pitch_v = -clampf(impact * 0.22, 0.3, 2.0)
		sound.emit("land")
		# le choc se sent : la caméra rebondit selon la hauteur et la qualité de réception
		var violence := clampf(impact / 12.0 + h * 0.08 + (0.0 if absf(e) < 0.35 else 0.25), 0.25, 1.2)
		if ai == null and main.get("camera") != null:
			main.camera.impulse(violence)
			main.camera.slam(violence)
		_vib(clampf(violence * 0.4, 0.2, 1.0), clampf(violence * 0.5, 0.3, 1.0), 0.18 + 0.1 * violence)
		if violence > 1.0:
			sound.emit("splash_big")
		_splash_at(pos, clampf(impact / 9.0, 0.35, 1.0))
	else:
		# pas de remise à l'endroit : la planche garde son orientation réelle (cap compris),
		# c'est la physique de la chute qui la fait taper, rebondir et se coucher
		yaw += spin_err
		_skid = 0.0
		_crash_air = true
		_fall("catapult", "Hélico raté : retombé de travers" if absf(spin_err) >= 0.6 else "Mauvaise réception")
		_crash_air = false

func _splash_at(p: Vector3, force := -1.0) -> void:
	if lod > 1:
		return
	if splash_fx:
		if force < 0.0:
			force = clampf(vh.length() / 12.0, 0.2, 1.0)
		splash_fx.burst(p, force, water_h)
	if drops and Settings.q.get("droplets", true):
		drops.burst(Vector3(p.x, water_h + 0.05, p.z), force)

func _ground(dt: float) -> void:
	var gh: float = main.terrain.height_fast(pos.x, pos.z)
	var spd := vh.length()
	if _crash_t >= 0.0:
		_crash_t += dt
		if _crash_t > 2.2:
			_crash_t = -1.0
			died.emit(_crash_msg)
			return
	# l'aileron (44 cm) touche avant la coque : lancé, il accroche le fond et tout s'arrête net
	var fin_depth := 0.44 * fin_k
	if gh > water_h - fin_depth:
		var slope: float = main.terrain.slope_at(pos.x, pos.z)
		var rocky := slope > 0.3 or gh > water_h + 0.3
		if spd > 3.0 and (state == S.SAILING or state == S.JIBE) and _crash_t < 0.0:
			_fall("catapult", "Aileron planté dans les rochers !" if rocky else "L'aileron a touché le sable !")
			# la planche s'arrête presque net, le rider continue (vol de catapulte)
			vf *= 0.12
			vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
			pitch_v -= 4.0
			if ai == null:
				main.camera.impulse(1.3)
			if rocky or spd > 9.0:
				_crash_t = 0.0
				_crash_msg = "Dans les rochers !" if rocky else "Planté sur la plage"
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
		if absf(pos.x - a.x) > 60.0 and absf(pos.x - b.x) > 60.0:
			continue
		var p := Vector2(pos.x, pos.z)
		var ab := b - a
		var tt := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * tt)
		var half: float = o[2]
		var top: float = o[3]
		if d < half and pos.y < top:
			if spd > 2.5:
				died.emit(str(o[4]) if o.size() > 4 else "Dans le ponton !")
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
	# IA lointaine : la toile et le corps ne sont recalculés qu'une image sur vis_every
	_vis_acc += dt
	_vis_n += 1
	var vis_full := _vis_n >= vis_every
	if vis_full:
		_vis_n = 0
	_land_soft = move_toward(_land_soft, 0.0, dt * 0.9)
	_skid = lerp_angle(_skid, 0.0, 1.0 - exp(-lerpf(2.6, 1.3, _land_soft) * dt))
	_stumble = move_toward(_stumble, 0.0, dt * 0.9)
	rotation = Vector3(0, yaw + (air_spin if state == S.AIR else _skid), 0)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var bounce_y := 0.0
	if state != S.AIR:
		# assiette : pente locale nez/talon (le clapot fait taper le nez au planning)
		var nose_p := pos + fwd * 1.05
		var tail_p := pos - fwd * 1.0
		var hn: float
		var ht: float
		if ai != null and lod > 0:
			# IA éloignée : pente locale déjà connue au centre de la planche (pas de 2 échantillons)
			hn = water_h + _last_ws.y * (nose_p.x - pos.x) + _last_ws.z * (nose_p.z - pos.z)
			ht = water_h + _last_ws.y * (tail_p.x - pos.x) + _last_ws.z * (tail_p.z - pos.z)
		else:
			hn = main.waves.sample(nose_p.x, nose_p.z, main.time_s).x
			ht = main.waves.sample(tail_p.x, tail_p.z, main.time_s).x
		var sp := atan((hn - ht) / 2.05)
		# pente lissée : le tangage suit la houle, pas chaque ride de clapot
		_sp_s = lerpf(_sp_s, sp, 1.0 - exp(-4.0 * dt))
		sp = _sp_s
		# pied de mât reculé = nez qui se lève, avancé = planche collée
		sp += planing * (0.02 + 0.035 * (1.0 - mf))
		var sr := atan(-(_last_ws.y * right.x + _last_ws.z * right.z))
		var carve := yaw_rate * 0.32 * clampf(vf / 8.0, 0.0, 1.0)
		if state == S.JIBE and not jibe_flipped:
			# empannage planant « à plat » : la planche se couche franchement sur le rail intérieur
			carve = yaw_rate * 0.55 * clampf(vf / 7.0, 0.0, 1.2) * (1.0 + 0.6 * _lay)
		if state == S.FALL or state == S.WATER:
			carve = 0.0
		# ressort sous-amorti : la planche rebondit sur le clapot
		var w0 := lerpf(9.0, 3.2, _land_soft)
		var zeta := lerpf(0.75, 0.55, planing) * (0.8 + mf * 0.4)
		if state != S.SAILING and state != S.JIBE:
			zeta = 0.9
		zeta = lerpf(zeta, 1.0, _land_soft)
		var nose_rise := (hn - _prev_nose) / maxf(dt, 0.001)
		_prev_nose = hn
		chatter = lerpf(chatter, 0.0, 1.0 - exp(-4.0 * dt))
		if planing > 0.3 and nose_rise > 0.4 and on_water:
			# le nez percute une vague de clapot
			var kick := nose_rise * planing * clampf(vh.length() / 12.0, 0.3, 1.5) * (1.3 - mf * 0.6)
			pitch_v += kick * 0.35
			chatter = minf(chatter + kick * 0.08, 1.0)
		var e := wrapf(sp - pitch, -PI, PI)
		pitch_v += (w0 * w0 * e - 2.0 * zeta * w0 * pitch_v) * dt
		pitch_v = clampf(pitch_v, -6.0, 6.0)
		pitch += pitch_v * dt
		var plim := 1.0 + 0.6 * _land_soft
		pitch = clampf(pitch, -plim, plim)
		# grande vitesse : la planche clapote en continu, de plus en plus fort et vite
		var hs := 0.0
		if on_water and (state == S.SAILING or state == S.JIBE):
			hs = clampf((vh.length() - 8.0) / 9.0, 0.0, 1.0) * planing
		chatter = maxf(chatter, hs * 0.55)
		var ts: float = main.time_s
		var fq := 1.0 + hs * 0.6
		# rebonds lents et doux (2 à 4 par seconde au lieu d'une vibration à 5-6 Hz)
		var tap := maxf(sin(ts * 8.5 * fq) + 0.6 * sin(ts * 13.0 * fq + 1.3) + 0.4 * sin(ts * 4.1 + 0.4), 0.0)
		bounce_y = maxf(pitch - sp, 0.0) * 0.25 + chatter * 0.012 * sin(ts * 15.0) + hs * 0.022 * tap
		_chop_p = hs * (0.014 * sin(ts * 9.5 * fq + 0.7) + 0.011 * tap)
		# au planing la planche « sautille » : 1 à 2° de tangage rapide que les jambes amortissent,
		# la voile et le haut du corps restent stables (le gréement compense, voir plus bas)
		if on_water and (state == S.SAILING or state == S.JIBE):
			var amp := deg_to_rad(0.5 + 0.7 * hs + 0.3 * chatter) * planing
			_bob = amp * (sin(ts * 3.4 * fq + 0.3) * 0.6 + sin(ts * 5.3 * fq + 2.1) * 0.3 + sin(ts * 1.9 + 1.0) * 0.25)
		else:
			_bob = lerpf(_bob, 0.0, 1.0 - exp(-6.0 * dt))
		roll = lerp_angle(roll, sr + carve, 1.0 - exp(-3.2 * dt))
	else:
		pitch_v = 0.0
		chatter = lerpf(chatter, 0.0, 1.0 - exp(-6.0 * dt))
		_chop_p = lerpf(_chop_p, 0.0, 1.0 - exp(-8.0 * dt))
	# rebond lissé : au décollage la planche ne retombe pas d'un coup sur sa position de vol
	_bounce_s = lerpf(_bounce_s, bounce_y, 1.0 - exp(-(10.0 if state != S.AIR else 6.0) * dt))
	bounce_y = _bounce_s
	# secousses : la planche encaisse tout ; on isole leur part rapide (passe-haut) pour que
	# les jambes l'absorbent et que gréement, buste, bras et tête restent stables
	var hp_p := pitch + _chop_p + _bob
	_shk_lp_p = lerpf(_shk_lp_p, hp_p, 1.0 - exp(-2.2 * dt))
	_shk_lp_y = lerpf(_shk_lp_y, bounce_y, 1.0 - exp(-2.2 * dt))
	if state == S.SAILING or state == S.JIBE:
		_shk_p = clampf(hp_p - _shk_lp_p, -0.1, 0.1)
		_shk_y = clampf(bounce_y - _shk_lp_y, -0.05, 0.05)
	else:
		_shk_p = lerpf(_shk_p, 0.0, 1.0 - exp(-8.0 * dt))
		_shk_y = lerpf(_shk_y, 0.0, 1.0 - exp(-8.0 * dt))
	# saut : impulsion jambes tendues, puis genoux groupés qui ramènent la planche sous le
	# rider (la planche monte, le corps garde sa trajectoire), jambes tendues avant l'impact
	var tuck_t := 0.0
	if state == S.AIR:
		var hgt := maxf(pos.y - water_h, 0.0)
		tuck_t = smoothstep(0.08, 0.32, air_time)
		if vy < 0.0:
			tuck_t *= smoothstep(0.25, 1.1, hgt)
	_tuck = lerpf(_tuck, tuck_t, 1.0 - exp(-12.0 * dt))
	var hb := Basis(Vector3.UP, -side * 0.5 * _tw) * Basis(Vector3.RIGHT, pitch + _chop_p + _bob - 0.25 * _tw) * Basis(Vector3.BACK, roll)
	var h_org := Vector3(0, bounce_y + TUCK_LIFT * _tuck, 0)
	# looping : on tourne autour du centre de masse planchiste + gréement (~1,6 m au-dessus
	# de la planche), pas autour de la planche ; sinon la voile passe sous l'eau à mi-tour.
	# Seulement pendant une vraie rotation (air_rot), les sauts simples ne changent pas.
	# À la réception le pivot s'efface en douceur (avant : saut de position d'un coup).
	var lk := smoothstep(0.4, 1.2, absf(air_rot)) if state == S.AIR else 0.0
	if lk >= _loop_k:
		_loop_k = lk
	else:
		_loop_k = lerpf(_loop_k, lk, 1.0 - exp(-2.5 * dt))
	if _loop_k > 0.001:
		h_org += (LOOP_PIVOT - hb * LOOP_PIVOT) * _loop_k
	hull.transform = Transform3D(hb, h_org)

	# pieds dans les footstraps dès qu'on approche du planing (vitesse qui monte), en reculant
	# progressivement : pied avant puis pied arrière glissent vers l'arrière de la planche
	# hors planing : pieds hors des straps ; on les enfile une fois la planche lancée
	var pre_plane := smoothstep(0.15, 0.55, planing) * smoothstep(3.8, 5.8, vh.length())
	var straps_target := pre_plane if (state == S.SAILING or state == S.JIBE or state == S.AIR) else 0.0
	in_straps = move_toward(in_straps, straps_target, dt * 1.4)

	# côté visuel de la voile (bascule animée à l'empannage)
	var vis_side := side
	# le wishbone suit l'écoute en douceur, et se rapproche de l'axe avec la vitesse
	var spd01 := clampf((vh.length() - 5.0) / 10.0, 0.0, 1.0) * planing
	var sa_t := sheet_angle * lerpf(1.0, 0.55, planing * clampf(sheet * 1.4, 0.0, 1.0)) * lerpf(1.0, 0.45, spd01 * clampf(sheet * 1.4, 0.0, 1.0))
	_sa_vis = lerpf(_sa_vis, sa_t, 1.0 - exp(-3.0 * dt))
	var hb_t := spd01 * 0.65 if (state == S.SAILING or state == S.JIBE) else 0.0
	_hang_back = lerpf(_hang_back, hb_t, 1.0 - exp(-2.5 * dt))
	var sh_t := 0.0
	if state == S.SAILING and hooked:
		sh_t = maxf(spd01, smoothstep(9.0, 16.0, app_wind.length()) * planing)
	_speed_hang = lerpf(_speed_hang, sh_t, 1.0 - exp(-2.0 * dt))
	# pompage : on tire la voile vers soi (bordée un peu plus), puis on la relâche
	var pd := _pump_door()
	var sa := maxf(_sa_vis + (0.2 if pd > 0.0 else 0.42) * pd, 0.05)
	if flip_anim > 0.0:
		var k := 1.0 - flip_anim
		# la voile pivote autour du mât, le wishbone passe par-dessus le nez, devant le rider
		if k < 0.5:
			vis_side = flip_from_side
			sa = lerpf(_sa_vis, PI, smoothstep(0.0, 1.0, k * 2.0))
		else:
			sa = lerpf(PI, _sa_vis, smoothstep(0.0, 1.0, (k - 0.5) * 2.0))
	elif state == S.TACK:
		# la voile passe dans le lit du vent, wishbone dans l'axe
		var k2 := clampf(man_t / 2.6, 0.0, 1.0)
		sa = lerpf(_sa_vis, 0.12, sin(k2 * PI))
	elif state == S.WATER or state == S.FALL and fall_t > 0.6:
		# dans l'eau : voile à plat (sinon, mât couché, la voile se dresse comme un mur)
		_flat_k = 1.0
	elif state == S.WATERSTART:
		# le vent passe sous la voile : elle se borde en se soulevant, avant que le corps suive
		_flat_k = 1.0 - smoothstep(0.0, 0.3, _ws_k())
	else:
		_flat_k = 0.0
	_vis_side = vis_side

	# vite : voile très bordée, couchée au vent et vers l'arrière
	# vite : gréement nettement couché au vent et vers l'avant, rider en contrepoids
	# à haute vitesse le gréement reste vers 27° au vent (plus couché, il paraissait renversé)
	# à basse vitesse la voile reste plus droite, même si elle tire (sinon elle tombe sur le rider)
	var tilt_target := 0.12 + 0.38 * lean * lerpf(0.3, 1.0, smoothstep(3.0, 6.5, vh.length())) * (1.0 - 0.35 * spd01) + 0.05 * spd01 + 0.06 * _speed_hang + _reach_tilt * lerpf(0.3, 1.0, smoothstep(3.0, 6.5, vh.length()))
	# vite : mât nettement incliné vers la poupe, bordure fermée contre la planche
	var rake := 0.12 + 0.05 * planing + 0.2 * spd01 + 0.1 * _speed_hang - steer * 0.32 + (0.32 * air_back if state == S.AIR else 0.0)
	if flip_anim > 0.0:
		# pendant le passage de la voile : gréement droit, un peu vers l'avant
		var fk := sin((1.0 - flip_anim) * PI)
		tilt_target = lerpf(tilt_target, 0.05, fk)
		rake = lerpf(rake, -0.1, fk)
	if state == S.TACK:
		tilt_target = 0.0
		rake = 0.25
	elif state == S.FALL:
		tilt_target = -1.45
		if fall_kind == "back":
			# dévent / voile à contre : la voile tombe vers le rider, de son côté (au vent)
			tilt_target = 1.45
			rake = lerpf(rake, 0.3, smoothstep(0.0, 0.6, fall_t))
		if fall_kind == "catapult":
			# catapulte : le gréement bascule vers l'avant par-dessus le nez et claque à plat
			var ck := smoothstep(0.0, 0.7, fall_t)
			tilt_target = lerpf(0.2, -0.5, ck)
			rake = lerpf(rake, -1.4, ck)
			flutter = 1.0
			if fall_t > 0.68 and not _slap_done:
				_slap_done = true
				sound.emit("sail_flap")
				sound.emit("splash_big")
				var tip := pos + Vector3(-sin(yaw), 0, -cos(yaw)) * 3.2
				_splash_at(tip, 0.9)
	elif state == S.WATER:
		# voile sortie de l'eau et tenue bras tendus au-dessus de la tête, mât couché vers
		# le rider (côté au vent), presque à plat au-dessus de l'eau pour prendre le vent
		# le rider fait passer la voile au vent, de son côté : mât couché vers le vent (tête de
		# mât face au vent), puis il la soulève, bras hors de l'eau, pour que le vent passe dessous
		# la voile passe vite au vent, puis reste à plat sur l'eau (à peine soulevée)
		var rc := smoothstep(0.0, 0.3, rig_clear)
		tilt_target = lerpf(-1.45, 1.1, rc)   # levée au-dessus du rider, à plat (remi : pose normale)
	elif state == S.WATERSTART:
		# la voile reste basse et à plat tant qu'elle tire le rider hors de l'eau, puis se
		# redresse quand il remonte sur la planche
		# à plat sur l'eau pendant que le rider se fait tirer ; elle ne se redresse qu'au départ
		# ordre : la voile sort d'abord de l'eau avec le vent, les bras suivent (mains sur le
		# wishbone), puis le corps est tiré hors de l'eau et se place sur la planche
		tilt_target = lerpf(1.1, 0.45, smoothstep(0.0, 0.85, _ws_k()))
	if state == S.AIR:
		# en l'air : le rider tire sur le wishbone, le gréement vient vers lui (bras fléchis)
		tilt_target += 0.3 * _tuck
		rake += 0.1 * _tuck
	_rig_tilt = lerpf(_rig_tilt, tilt_target, 1.0 - exp(-(3.0 if state != S.FALL else 3.0) * (2.0 if state == S.WATER else 1.0) * dt))
	# le gréement compense le petit tangage du planing : il reste stable dans l'espace ;
	# le coup de pompe s'ajoute après le lissage, pour rester sec
	rig.transform = Transform3D(Basis(Vector3.RIGHT, -_shk_p) * Basis(Vector3.BACK, -roll * 0.5 * _tt - vis_side * _rig_tilt) * Basis(Vector3.RIGHT, rake), mast_foot_pos() - Vector3(0.0, _shk_y, 0.0))
	if state == S.JIBE:
		# empannage : la voile frôle ou claque à plat sur l'eau mais ne la traverse jamais.
		# Si le virage est trop serré et qu'elle plonge franchement, elle accroche : chute.
		var wts := _sail_wet2(main.time_s, 0.0, 0.35)
		var wt: Vector3 = wts[0]
		if wts[1].x > 0.3 and absf(yaw_rate) > 1.25 and _jibe_dip_cd <= 0.0:
			_fall("catapult", "Virage trop serré : la voile a planté dans l'eau")
		_sail_splash_cd -= dt
		var it := 0
		while state == S.JIBE and wt.x > 0.0 and it < (5 if lod == 0 else 1):
			_rig_tilt = lerpf(_rig_tilt, 0.15, 0.22)
			rig.transform = Transform3D(Basis(Vector3.RIGHT, -_shk_p) * Basis(Vector3.BACK, -roll * 0.5 * _tt - vis_side * _rig_tilt) * Basis(Vector3.RIGHT, rake), mast_foot_pos() - Vector3(0.0, _shk_y, 0.0))
			if it == 0 and _sail_splash_cd <= 0.0:
				_sail_splash_cd = 0.3
				_splash_at(Vector3(wt.y, 0.0, wt.z), clampf(wt.x * 3.0, 0.2, 0.5))
			wt = _sail_wet2(main.time_s, 0.0, 0.0, true)[0]
			it += 1
		_jibe_dip_cd = maxf(_jibe_dip_cd - dt, 0.0)
	else:
		_jibe_dip_cd = 0.4
	var tw := clampf(0.3 + 0.5 * (1.0 - sheet) + 0.3 * (gust - 1.0), 0.1, 1.0)
	# voile lattée : profil tenu, seule la chute vibre un peu
	# haut de chute sans latte : gigote selon le vent apparent
	rig.head_flick = clampf(app_wind.length() / 14.0, 0.0, 1.6)
	# crocheté : la boucle du bras au vent est tendue en V vers le crochet (dessinée par le
	# rider) ; décroché : elle pend arrondie
	rig.set_hooked(hooked and (state == S.SAILING or state == S.JIBE))
	if _flat_k > 0.0:
		# angle du wishbone qui couche la toile à plat, quelle que soit l'orientation du mât
		var rb := rig.transform.basis
		var r := atan2(-rb.z.y, rb.x.y)
		var sf := wrapf(-r * vis_side, -PI, PI)
		var sf2 := wrapf(sf + PI, -PI, PI)
		# des deux angles à plat, on garde celui qui met le creux (extrados bombé) vers le ciel :
		# le bras du wishbone côté rider passe alors dessous, dans l'eau, sous ses mains
		var sd := 1.0 if vis_side >= 0.0 else -1.0
		var th := -sd * sf
		var up_y := -sd * cos(th) * rb.x.y + sd * sin(th) * rb.z.y
		if up_y < 0.0:
			sf = sf2
		sa = sa + wrapf(sf - sa, -PI, PI) * _flat_k
	if vis_full:
		PerfLog.b()
		rig.set_state(vis_side, sa, camber, tw, flutter * 0.3, 0.0 if _rig_snap else _vis_acc)
		PerfLog.e("v_voile")
		_rig_snap = false

	rider.visible = Settings.get_q("rider")
	_fly_update(dt)
	if vis_full:
		_vis_acc = 0.0
		match state:
			S.FALL:
				if "flail" in rider:
					rider.flail = 0.45 if not _fly_landed else clampf(1.0 - fall_t, 0.0, 1.0) * 0.2
				rider.set_fall(fall_kind, fall_t)
			S.WATER:
				if "flail" in rider:
					rider.flail = 0.0
				rider.set_fall("", 0.0)
				PerfLog.b()
				_pose_rider(vis_side)
				PerfLog.e("v_rider")
			S.WATERSTART:
				# corps en retard sur la voile : il ne sort de l'eau qu'une fois la voile levée
				rider.set_fall("", 0.0)
				PerfLog.b()
				_pose_rider(vis_side)
				PerfLog.e("v_rider")
			_:
				rider.set_fall("", 0.0)
				PerfLog.b()
				_pose_rider(vis_side)
				PerfLog.e("v_rider")

	# gerbes et sillage
	var speed := vh.length()
	if spray:
		spray.emitting = Settings.get_q("spray") and lod <= 1 and on_water and speed > 3.0
		# gerbe par bouffées : elle suit les chocs du clapot au lieu d'un jet constant
		var ts2: float = main.time_s
		var puff := clampf(0.5 + 0.5 * sin(ts2 * 3.1) * sin(ts2 * 1.7 + 2.0) + 0.35 * sin(ts2 * 8.3 + 0.6), 0.0, 1.0)
		puff = clampf(puff * 0.75 + chatter * 0.9, 0.08, 1.0)
		spray.amount_ratio = clampf((speed - 3.0) / 10.0, 0.05, 1.0) * puff
		if state == S.JIBE and not jibe_flipped and planing > 0.4:
			# grosse gerbe derrière le rail dans l'empannage planant
			spray.emitting = lod <= 1 and on_water and speed > 3.0
			spray.amount_ratio = clampf(0.6 + absf(yaw_rate) * 0.6, 0.6, 1.0)
		var pm0 := spray.process_material as ParticleProcessMaterial
		pm0.initial_velocity_max = 3.5 + 4.5 * puff
		var pm := spray.process_material as ParticleProcessMaterial
		pm.direction = Vector3(-vis_side, 0.9, 0.5)
		spray.position = Vector3(-vis_side * 0.28, 0.06, -0.15)
		if drops:
			# éclaboussures liquides au rail sous le vent : par bouffées sur le clapot
			var d_on: bool = Settings.q.get("droplets", true) and on_water and speed > 3.5 and (state == S.SAILING or state == S.JIBE)
			var d_amt := clampf((speed - 3.5) / 9.0, 0.05, 1.0) * puff
			if state == S.JIBE and not jibe_flipped and planing > 0.4:
				d_amt = clampf(0.7 + absf(yaw_rate) * 0.5, 0.7, 1.0)
			# rail qui frotte (planche gîtée, carre enfoncée) : gerbes par à-coups de ce côté
			var rub := smoothstep(0.1, 0.28, absf(roll)) * clampf((speed - 4.0) / 6.0, 0.0, 1.0)
			if rub > 0.0 and sin(main.time_s * 7.3) + 0.6 * sin(main.time_s * 13.1 + 1.7) > 0.4:
				d_amt = maxf(d_amt, 0.55 + 0.45 * rub)
				d_on = d_on or (on_water and speed > 4.0)
			if lod > 0:
				d_on = false
			drops.set_rail(d_on, Vector3(-vis_side * 0.3, 0.05, -0.1), Vector3(-vis_side, 0.85, 0.55), d_amt, 3.0 + 4.0 * puff + 2.0 * chatter)
	if tail_spray:
		# gerbe de poupe : naît vers 12 nœuds, pleine vers 30, par bouffées sur le clapot
		var tk := smoothstep(6.0, 15.0, speed) * smoothstep(0.4, 0.9, planing)
		var t_on: bool = Settings.get_q("spray") and on_water and tk > 0.03 and (state == S.SAILING or state == S.JIBE)
		tail_spray.emitting = t_on
		if t_on:
			var tp := clampf(0.55 + 0.45 * sin(main.time_s * 2.3) * sin(main.time_s * 1.3 + 0.8) + 0.5 * chatter, 0.3, 1.0)
			tail_spray.amount_ratio = clampf(tk * tp, 0.05, 1.0)
			var tpm := tail_spray.process_material as ParticleProcessMaterial
			tpm.initial_velocity_max = 2.5 + 4.0 * tk
			# un peu plus du côté sous le vent
			tpm.direction = Vector3(-vis_side * 0.25, 0.75, 1.0)
	_update_fin()
	PerfLog.b()
	_cast_shadow()
	PerfLog.e("v_ombre")
	if wake:
		wake.visible = Settings.get_q("wake")
		wake.track(pos, Vector3(sin(yaw), 0, cos(yaw)), speed, on_water and state != S.WATER and state != S.AIR, dt)

func _build_tail_spray(tex: Texture2D) -> void:
	# embruns éclairés par la scène (pas de blanc qui brille), bords doux contre l'eau
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = tex
	m.albedo_color = Color(0.93, 0.96, 0.98, 0.5)
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.disable_receive_shadows = true
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.25
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	q.material = m
	tail_spray = GPUParticles3D.new()
	tail_spray.amount = 150
	tail_spray.lifetime = 0.95
	tail_spray.local_coords = false
	tail_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail_spray.draw_pass_1 = q
	tail_spray.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 8, 20))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.2, 0.02, 0.06)
	pm.direction = Vector3(0, 0.75, 1)
	pm.spread = 20.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -6.5, 0)
	pm.damping_min = 0.8
	pm.damping_max = 2.0
	pm.scale_min = 0.4
	pm.scale_max = 1.6
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.35))
	sc.add_point(Vector2(0.35, 1.0))
	sc.add_point(Vector2(1, 1.4))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.1, Color(1, 1, 1, 0.9))
	g.add_point(0.55, Color(1, 1, 1, 0.45))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	tail_spray.process_material = pm
	tail_spray.position = Vector3(0, 0.03, 1.18)
	tail_spray.emitting = false
	hull.add_child(tail_spray)

## Aileron : invisible sous l'eau, visible dès qu'il sort (saut, planche retournée).
func _update_fin() -> void:
	var mi: MeshInstance3D = board.get_node_or_null("Hull") as MeshInstance3D if board != null else null
	if mi != _fin_mi:
		_fin_mi = mi
		_fin_idx = mi.mesh.surface_find_by_name("fin") if mi != null and mi.mesh is ArrayMesh else -1
		_fin_hidden = false
	if _fin_mi == null or _fin_idx < 0:
		return
	var upright := hull.global_transform.basis.y.y > 0.3
	var fin_hide := upright and pos.y - water_h < 0.35
	if fin_hide == _fin_hidden:
		return
	_fin_hidden = fin_hide
	if _fin_hide_mat == null:
		_fin_hide_mat = StandardMaterial3D.new()
		_fin_hide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fin_hide_mat.albedo_color = Color(0, 0, 0, 0)
		_fin_hide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fin_mi.set_surface_override_material(_fin_idx, _fin_hide_mat if fin_hide else null)

## Ombre portée sur l'eau (shader de la mer) : voile, planche et corps projetés le long du soleil.
func _cast_shadow() -> void:
	if ai != null:
		return   # l'ombre portée analytique de la mer est réservée au joueur
	var oc: Ocean = main.get("ocean")
	var sk: SkyEnv = main.get("sky")
	if oc == null or oc.mat == null or sk == null or sk.sun == null:
		return
	var on := 0.0
	if Settings.get_q("shadows") and sk.sun.visible:
		on = clampf(sk.sun.shadow_opacity, 0.0, 1.0) * clampf(sk.sun.light_energy, 0.0, 1.0) * 0.8
	var L := -sk.sun.global_transform.basis.z
	if L.y > -0.08:
		on = 0.0
	oc.mat.set_shader_parameter("board_fx", Vector4(pos.x, pos.z, -sin(yaw), -cos(yaw)))
	oc.mat.set_shader_parameter("board_spd", vh.length() if state_name() != "fall" else 0.0)
	oc.mat.set_shader_parameter("sh_on", on)
	if on <= 0.0:
		return
	var wy := water_h
	var proj := func(q: Vector3) -> Vector2:
		var k := (q.y - wy) / -L.y
		var r := q + L * k
		return Vector2(r.x, r.z)
	var tri := rig.sail_tri()
	oc.mat.set_shader_parameter("sh_tri", PackedVector2Array([proj.call(tri[0]), proj.call(tri[1]), proj.call(tri[2])]))
	var c: Vector2 = proj.call(pos + Vector3(0, 0.1, 0))
	var fw := Vector2(-sin(yaw), -cos(yaw))
	oc.mat.set_shader_parameter("sh_board", Vector4(c.x, c.y, fw.x, fw.y))
	var feet: Vector2 = proj.call(global_position + Vector3(0, 0.15, 0))
	var head: Vector2 = proj.call(rider.head_global() if rider.visible else global_position)
	oc.mat.set_shader_parameter("sh_body", Vector4(feet.x, feet.y, head.x, head.y))

func _pose_rider(vis_side: float) -> void:
	var s := vis_side
	# entrée dans les straps en deux pas : pied arrière d'abord (les pieds restent écartés), puis pied avant,
	# chacun levé puis glissé dans sa sangle
	# remi : presque arrêté, les pieds sortent des straps (debout, pieds rapprochés)
	var ins := in_straps
	if state == S.SAILING or state == S.JIBE:
		ins *= smoothstep(2.5, 5.0, vh.length())
	var st_b := smoothstep(0.0, 0.55, ins)
	var st_f := smoothstep(0.45, 1.0, ins)
	var ff: Vector3 = Gear.FOOT_FRONT_SLOW.lerp(Gear.STRAP_FRONT, st_f) + Vector3.UP * 0.13 * sin(st_f * PI)
	var bf: Vector3 = Gear.FOOT_BACK_SLOW.lerp(Gear.STRAP_BACK, st_b) + Vector3.UP * 0.13 * sin(st_b * PI)
	# pieds au bord au vent de la planche (juste le bout du pied dans le strap)
	ff.x += 0.035 * st_f
	bf.x += 0.03 * st_b
	ff.x *= s
	bf.x *= s
	# les mains reculent sur le wishbone quand on borde et qu'on va vite
	if state == S.SAILING or state == S.JIBE:
		rig.update_hands(0.2 + 0.45 * planing * clampf(vh.length() / 12.0, 0.0, 1.0) + 0.9 * (sheet - 0.55), get_physics_process_delta_time())
	var hands := rig.hand_targets(s)
	var hy := SailRig.BOOM_H + 0.12
	var mg: Vector3 = rig.to_global(Vector3(0.0, hy, rig.mast_z(hy) - 0.04))
	var mg2: Vector3 = rig.to_global(Vector3(0.0, hy - 0.24, rig.mast_z(hy - 0.24) - 0.04))
	if state == S.TACK:
		# tour du mât par l'avant en 3 pas :
		#  1) pied avant devant le mât, main avant sur le mât
		#  2) pied arrière qui passe devant le mât et devient le nouveau pied avant (changement de côté)
		#  3) l'ancien pied avant recule en pied arrière, les mains reprennent le wishbone
		var k := clampf(man_t / 2.6, 0.0, 1.0)
		var A := flip_from_side
		var B := -A
		var ffA := Gear.FOOT_FRONT_SLOW * Vector3(A, 1, 1)
		var bfA := Gear.FOOT_BACK_SLOW * Vector3(A, 1, 1)
		var ffB := Gear.FOOT_FRONT_SLOW * Vector3(B, 1, 1)
		var bfB := Gear.FOOT_BACK_SLOW * Vector3(B, 1, 1)
		var p1 := Gear.MAST_FOOT + Vector3(A * 0.15, 0.0, -0.2)     # pas 1 : devant le mât côté A
		var p2a := Gear.MAST_FOOT + Vector3(B * 0.02, 0.0, -0.4)    # pas 2 : contourne par l'avant
		var p2 := Gear.MAST_FOOT + Vector3(B * 0.16, 0.0, -0.16)    # pas 2 : posé côté B
		var l1 := ffA     # ancien pied avant
		var l2 := bfA     # ancien pied arrière
		if k >= 0.16:
			l1 = p1
		if k >= 0.42:
			l2 = p2a
		if k >= 0.56:
			l2 = p2
		if k >= 0.72:
			l1 = bfB
		if k >= 0.86:
			l2 = ffB
		var hA := rig.hand_targets(A)
		var fhA: Vector3 = hA.get("front", mg)
		var bhA: Vector3 = hA.get("back", mg)
		var hB := rig.hand_targets(B)
		var fhB: Vector3 = hB.get("front", mg)
		var bhB: Vector3 = hB.get("back", mg)
		var h1 := fhA if k < 0.08 else (mg if k < 0.8 else bhB)
		var h2 := bhA if k < 0.36 else (mg2 if k < 0.64 else fhB)
		# avant le changement de côté (0,45) : pied/main avant = 1 ; après : 2
		if k < 0.45:
			ff = l1
			bf = l2
			hands = {"front": h1, "back": h2}
		else:
			ff = l2
			bf = l1
			hands = {"front": h2, "back": h1}
	elif flip_anim > 0.0:
		# empannage : les mains lâchent le wishbone et tiennent le mât pendant que la voile
		# passe devant, puis reprennent le wishbone de l'autre côté
		var kf := 1.0 - flip_anim
		var hn := rig.hand_targets(s)
		if kf < 0.5:
			hands = {"front": mg, "back": mg2}
		else:
			hands = {"front": mg2 if kf < 0.68 else hn.get("front", mg), "back": mg if kf < 0.8 else hn.get("back", mg)}
	# waterstart (remi) : même pose qu'en navigation, mais corps dans l'eau au vent de la
	# planche et jambes pliées ; il se relève en dépliant les jambes, sans autre geste
	var ws_rise := -1.0
	if state == S.WATER:
		ws_rise = 0.0
	elif state == S.WATERSTART:
		ws_rise = smoothstep(0.15, 1.0, _ws_k())
	if ws_rise >= 0.0:
		var dn := 1.0 - ws_rise
		var off := Vector3(s * WS_OUT * dn, -WS_DEPTH * dn, 0.0)
		ff += off
		bf += off
	# lissage : pieds et mains rejoignent leur cible, le pied se lève quand il se déplace
	var dt := get_physics_process_delta_time()
	var fh_t: Vector3 = hull.to_local(hands.get("front", Vector3.ZERO))
	var bh_t: Vector3 = hull.to_local(hands.get("back", Vector3.ZERO))
	if _v_side == 0.0:
		_vff = ff
		_vbf = bf
		_vfh = fh_t
		_vbh = bh_t
	elif s != _v_side:
		var tf := _vff
		_vff = _vbf
		_vbf = tf
		var th := _vfh
		_vfh = _vbh
		_vbh = th
	_v_side = s
	var man := state == S.TACK or state == S.JIBE or flip_anim > 0.0 or state == S.WATER or state == S.WATERSTART
	var af := 1.0 - exp(-(9.0 if man else 30.0) * dt)
	var ah := 1.0 - exp(-(8.0 if man else 30.0) * dt)
	_vff = _vff.lerp(ff + Vector3(0.0, minf(_vff.distance_to(ff), 0.3) * 0.5, 0.0), af)
	_vbf = _vbf.lerp(bf + Vector3(0.0, minf(_vbf.distance_to(bf), 0.3) * 0.5, 0.0), af)
	_vfh = _vfh.lerp(fh_t, ah)
	_vbh = _vbh.lerp(bh_t, ah)
	ff = _vff
	bf = _vbf
	var hp := rig.harness_points(s)
	var harness := []
	for p in hp:
		harness.append(hull.to_local(p))
	var crouch := maxf(maxf(jump_charge, 0.0), _stumble * 0.9)
	if ws_rise >= 0.0:
		# waterstart : jambes pliées tant qu'il est dans l'eau, il les déplie en se relevant
		crouch = maxf(crouch, 1.0 - ws_rise)
	if state == S.AIR:
		crouch = 0.75
		# one-footer / no-footer : pieds sortis des straps, jambes tendues sur le côté
		if _fo1 > 0.0 or _fo2 > 0.0:
			bf = bf.lerp(bf + Vector3(s * 0.45, 0.5, 0.25), _fo1)
			ff = ff.lerp(ff + Vector3(s * 0.4, 0.45, -0.1), _fo2)
			crouch = lerpf(crouch, 0.35, maxf(_fo1, _fo2))
	# assis au harnais dès qu'on planche crocheté, même si la force est modérée
	var seat_t := 0.0
	if state == S.SAILING:
		# contrepoids seulement si la voile tire vraiment : voile choquée = rider plus droit
		# remi : au planing on est toujours bas et assis au harnais, même petite voile / peu de traction
		seat_t = smoothstep(0.2, 0.7, planing) * (0.95 if hooked else 0.7) * lerpf(0.75, 1.0, smoothstep(0.1, 0.5, force_ratio))
	_seat += (seat_t - _seat) * clampf(get_physics_process_delta_time() * (1.5 if seat_t > _seat else 5.0), 0.0, 1.0)
	rider.update_pose({
		"side": s,
		"front_foot": ff,
		"back_foot": bf,
		"front_hand": _vfh,
		"back_hand": _vbh,
		# remi : à l'arrêt debout bien droit ; au près buste plus droit, bassin moins bas
		"hip_out": clampf(maxf(lean, _seat), 0.0, 1.0) * smoothstep(3.0, 6.5, vh.length()) * smoothstep(0.15, 0.6, planing) * lerpf(0.8, 1.0, smoothstep(deg_to_rad(55.0), deg_to_rad(85.0), absf(twa))),
		"hang": _speed_hang,
		"pump": maxf(-_pump_door(), 0.0),
		"hooked": hooked,
		"crouch": crouch,
		"back_lean": air_back if state == S.AIR else _hang_back,
		"absorb": _shk_p,
		"shake_y": _shk_y,
		"tuck": _tuck * TUCK_LIFT,
		# navigation normale (pas de manœuvre) : pose « bras tendus, corps au vent » à basse vitesse
		"cruise": 1.0 if ((state == S.SAILING or state == S.JIBE) and flip_anim <= 0.0 and beach_t <= 0.0) else 0.0,
		"harness": harness,
	})
	# mains toujours sur le wishbone : si les bras n'y arrivent pas, la voile vient vers le
	# rider (plus de contre-gîte) au lieu d'étirer les bras ; elle repart quand c'est réglé
	var re := float(rider.get("reach_error")) if rider.get("reach_error") != null else 0.0
	var want := clampf((re - 0.015) * 3.0, -0.1, 0.4) if ((state == S.SAILING or state == S.JIBE) and flip_anim <= 0.0) else -0.5
	_reach_tilt = clampf(_reach_tilt + want * get_physics_process_delta_time() * 2.0, 0.0, 0.4)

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
	_polar_tick()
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
		"fins_pop": fins_pop,
		"force_ratio": force_ratio,
		"lean": lean,
		"hooked": hooked,
		"in_straps": in_straps,
		"stamina": stamina,
		"energy": energy.hud(),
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
		"sheet_max": sheet_max,
		"power_label": _power_label(power),
		"spinout": spinout_t > 0.0,
		"chatter": chatter,
		"prompt": _prompt(),
		"polar": _polar,
		"polar_ready": _polar_i >= 19,
	}

## Action à faire maintenant, pour le cercle d'aide au centre bas de l'écran.
## {id, action (InputMap), text, fill 0..1 (maintien ou approche du bon moment), urgent}.
func _prompt() -> Dictionary:
	match state:
		S.WATER:
			var target := side * deg_to_rad(95.0)
			var err := absf(wrapf(twa - target, -PI, PI))
			if rig_clear < 1.0:
				return {"id": "ws_clear", "action": "saut", "text": "La voile passe au vent (maintenir : plus vite)", "fill": rig_clear, "urgent": false}
			if err > deg_to_rad(35.0):
				var sgn := wrapf(twa - target, -PI, PI)
				return {"id": "ws_prep", "action": "abattre" if sgn * side < 0.0 else "lofer", "text": "Orientez la planche en travers du vent", "fill": clampf(1.0 - (err - 0.44) / 1.2, 0.0, 1.0), "urgent": false}
			if ws_pull < 80.0:
				return {"id": "ws_wait", "action": "", "text": "Attendez une risée", "fill": clampf(ws_pull / 80.0, 0.0, 1.0), "urgent": false}
			return {"id": "ws_go", "action": "border", "text": "Maintenir : waterstart", "fill": 0.0, "urgent": true}
		S.WATERSTART:
			if _ws_push >= 0.0:
				return {"id": "ws_push", "action": "saut", "text": "Poussez pour un waterstart parfait", "fill": clampf(_ws_push, 0.0, 1.0), "urgent": true}
			if absf(ws_bal) > 0.6:
				return {"id": "ws_bal", "action": "lofer" if ws_bal * side > 0.0 else "abattre", "text": "Équilibre : la voile " + ("écrase" if ws_bal > 0.0 else "retombe"), "fill": _ws_k(), "urgent": absf(ws_bal) > 1.0}
			return {"id": "ws_go", "action": "border", "text": "Tenez l'équilibre, bordé", "fill": _ws_k(), "urgent": false}
		S.JIBE:
			if jibe_flipped:
				return {"id": "jibe_out", "action": "abattre", "text": "Sortez du jibe", "fill": 1.0, "urgent": false}
			if _jibe_win >= 0.0:
				# la barre du parallélogramme se vide pendant la seconde de validation
				return {"id": "jibe_go", "action": "manoeuvre", "text": "Validez : la voile passe devant", "fill": clampf(_jibe_win / JIBE_WIN, 0.0, 1.0), "urgent": true}
			var k := clampf((jibe_phi - (win_min - 1.2)) / 1.2, 0.0, 1.0)
			if false and planing > 0.35 and _lay < 0.7:
				return {"id": "jibe_lay", "action": "manoeuvre", "text": "Maintenez : couchez la voile", "fill": _lay, "urgent": false}
			return {"id": "jibe_carve", "action": "abattre", "text": "Abattez : la voile passe devant", "fill": k, "urgent": false}
		S.SAILING, S.JIBE when jump_charge > 0.0:
			var sweet := jump_charge >= JUMP_SWEET
			return {"id": "jump", "action": "saut", "text": "LÂCHEZ !" if sweet else "Appel du saut...", "fill": jump_charge, "urgent": sweet, "sweet": JUMP_SWEET}
		S.AIR when vy < 0.0:
			# descente : indique comment se rééquilibrer pour une réception propre
			var fwd2 := Vector3(-sin(yaw), 0, -cos(yaw))
			var e2 := wrapf(pitch - atan(_last_ws.y * fwd2.x + _last_ws.z * fwd2.z), -PI, PI)
			var se := wrapf(air_spin, -PI, PI)
			var classic := Settings.controls == "classique"
			if absf(e2) > 0.35 and absf(air_rot) < 1.0:
				var up_a := "abattre" if classic else "border"
				var dn_a := "lofer" if classic else "deborder"
				return {"id": "air_pitch", "action": up_a if e2 < 0.0 else dn_a, "text": "Rééquilibrez : " + ("nez trop bas" if e2 < 0.0 else "nez trop haut"), "fill": clampf(1.0 - absf(e2) / 0.9, 0.0, 1.0), "urgent": absf(e2) > 0.65}
			if absf(se) > 0.35:
				var l_a := "deborder" if classic else "gauche"
				var r_a := "border" if classic else "droite"
				return {"id": "air_spin", "action": r_a if se > 0.0 else l_a, "text": "Rééquilibrez : remettez la planche dans l'axe", "fill": clampf(1.0 - absf(se) / 0.9, 0.0, 1.0), "urgent": absf(se) > 0.65}
			return {}
		S.SAILING:
			if spinout_t > 0.0:
				return {"id": "spinout", "action": "deborder", "text": "Spin-out : choquez", "fill": clampf(spinout_t / 1.4, 0.0, 1.0), "urgent": true}
			if over_t > 0.25:
				return {"id": "catapult", "action": "deborder", "text": "Choquez, catapulte !", "fill": clampf(over_t / 1.2, 0.0, 1.0), "urgent": true}
			if under_t > 0.15:
				return {"id": "under", "action": "border", "text": "Bordez !", "fill": clampf(under_t / 0.6, 0.0, 1.0), "urgent": true}
			if not hooked and lean > 0.35 and (stamina < 0.6 or force_ratio > 0.7):
				return {"id": "hook", "action": "harnais", "text": "Crochetez le harnais", "fill": 1.0 - stamina, "urgent": stamina < 0.25}
			if planing < 0.5 and vf > plane_on - 1.3 and vf < plane_on + 0.3 and stamina > 0.1:
				return {"id": "pump", "action": "pomper", "text": "Pompez pour déjauger", "fill": clampf((vf - plane_on + 1.3) / 1.6, 0.0, 1.0), "urgent": false}
			# aide débutant : ce que fera la touche de manœuvre maintenant
			if _wants_tack():
				return {"id": "man_tack", "action": "manoeuvre", "text": "Virez", "fill": 0.0, "urgent": false}
			return {"id": "man_jibe", "action": "manoeuvre", "text": "Jibez", "fill": 0.0, "urgent": false}
	return {}

func sfx_data() -> Dictionary:
	return {
		"speed_ms": vh.length(),
		"planing": planing,
		"flutter": flutter,
		"app_wind_ms": app_wind.length(),
		"in_air": state == S.AIR,
		"on_water": on_water,
	}
