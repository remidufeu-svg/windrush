class_name Windsurfer
extends Node3D
## Monnaie FINS : preload (pas de class_name global, non enregistré hors éditeur)
const Wallet = preload("res://scripts/core/wallet.gd")
const RiderLook = preload("res://scripts/player/rider_look.gd")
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
signal killed(reason: String, lost: int, gear: int)  # mort sur impact violent (joueur) : gear 0 rien, 1 casque, 2 gilet, 3 les deux
signal fell_fins(lost: int)  # chute ordinaire (joueur) : FINS vraiment retirés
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
# sauts_c : vent porteur en vol (reglages faciles a ajuster)
## intensite du vent porteur : 0 = saut d'avant, 1 = reglage de base, 1,5 = plane beaucoup
@export var jump_wind_lift := 1.0
## portance de la voile (fraction de la gravite compensee au maximum)
@export var jump_sail_lift := 0.6
## hauteur des sauts à l'appel (remi 25 déc. : longueur bien, mais « pas assez haut, pas fun »).
## Impulsion plus forte, vol moins flottant et vitesse avant en partie changée en hauteur : le
## saut monte 2 à 3 fois plus haut sans aller beaucoup plus loin. 1 = impulsion d'avant.
@export var jump_pop := 1.75
## bornes dures : hauteur max au-dessus du depart (m), vitesse verticale montante max (m/s), vitesse avant max (m/s)
const AIR_LIFT_H_MAX := 7.0
const AIR_LIFT_VY_MAX := 11.5
const JUMP_VY_MAX := 11.5      # impulsion max de l'appel (m/s), rampe de vague comprise
const JUMP_GRAV := 1.12        # gravité pendant un saut à l'appel : vol nerveux, pas flottant
const JUMP_FWD_DRAG := 0.45    # vitesse avant changée en hauteur (1/s, pendant la montée)
const AIR_LIFT_VF_MAX := 15.5
const AIR_LIFT_DIST := Vector2(10.0, 32.0)   # portance eteinte entre ces distances (m) depuis le decollage
const MS_TO_KTS := 1.0 / 0.514444

# --- Matériel (recalculé depuis Settings) ---
var area := 7.8
var cl_max := 1.45
var alpha_stall := 0.40
var cd0 := 0.06
var fin_k := 1.0
var mf := 0.5
var bh := 0.5    # hauteur du wishbone 0..1 (Settings.boom_h)
var plane_on := 4.7
var sail_pow := 1.0
var sail_pump := 1.0        # pompage plus efficace (voile de windfoil)
var sail_stab := 0.0        # aile qui ventile moins (voile de windfoil)
var sail_weight := 1.0      # voile plus lourde (RafaleSail) : waterstart plus long, rotations en l'air plus lentes
var _board_key := ""
var k_plane := 2.7
## Planche (Gear.board_specs + volume, remi 13 déc.) : comportement propre à chaque famille.
var board_vol := 102.0
var _shape_model := "slalom"
var k_disp := K_DISP          # traînée avant le planing (volume, planche qui coule)
var _b_turn := 1.0            # vitesse de rotation en navigation
var _b_jibe := 1.0            # rotation du jibe
var _b_tdrag := 1.0           # freinage dans les courbes
var _b_jump := 1.0            # impulsion du saut
var _b_lift := 1.0            # décollage sur les rampes (nez qui vole)
var _b_nose := 0.0            # assiette cabrée au planing (rad)
var _b_chop := 1.0            # rebonds dans le clapot
var _b_grip := 1.0            # puissance tenable (contrôle)
var _b_wave := 1.0            # glisse sur la face des vagues
var _b_land := 1.0            # tolérance à la réception
var _b_sink := 0.0            # 0 flotte, 1 planche qui coule à l'arrêt (volume < poids)
## --- Foil (planche BABOU SKYFISH, remi 14 déc.) -------------------------------------
## Une aile portante sous la planche : passé ~8 nœuds de vitesse, l'appui pied arrière
## (Espace) cabre la planche, l'aile porte, la carène s'arrache de l'eau (succion) et la
## traînée chute. En vol il faut doser l'assiette : trop haut, l'aile ventile (sort de l'eau)
## et on retombe, voire on chute si on va vite ; trop bas, la coque touche (touchdown).
const RHO_W := 1025.0
## Part de la traînée de carène que l'aile enlève quand elle porte tout le poids (avant vol)
const FOIL_UNLOAD := 0.75
const FOIL_SUCK := 0.55        # succion de la carène mouillée (part du poids à vaincre en plus)
const FOIL_CL_A := TAU * 6.2 / 8.2   # pente de portance de l'aile (allongement 6,2), /rad
const FOIL_AOA0 := 0.035       # calage de l'aile (rad)
const FOIL_H_LO := 0.45        # hauteur de vol visée sans appui (part du mât)
const FOIL_H_HI := 0.66        # hauteur visée Espace tenu
var foil := false
var foil_cm2 := 1750.0
var foil_s := 0.175            # surface de l'aile avant (m²)
var foil_mast := Gear.FOIL_MAST # mât utile (m) : profondeur de l'aile, planche au ras de l'eau
var foil_up := 0.0             # traction vers le haut de la wing à main (N), 0 en windfoil
var foil_fly := 0.0            # 0 sur la coque, 1 en vol
## Pose de vol en windfoil (remi 1er janv. 2027) : pas la pose de l'aileron. Le rider est plus droit
## et plus vers l'avant, le mât bien moins incliné vers l'arrière, la voile ramenée au-dessus de lui.
## Part de la quête et de l'inclinaison au vent de la pose aileron gardée en vol (1 = inchangé) :
const FOIL_RAKE_K := 0.4
const FOIL_RAKE_ADD := 0.0     # rad, ajouté à la quête en vol (négatif = mât vers l'avant)
const FOIL_TILT_K := 0.6        # voile un peu moins couchée au vent qu'en aileron : le corps pend en face, bras tendus
const FOIL_POSE_RATE := 1.4    # 1/s : passage pose aileron <-> pose de vol (décollage, retour sur l'eau)
var _foil_pose := 0.0          # 0 pose aileron, 1 pose de vol, lissé
var foil_trim := 0.0           # appui pied arrière (Espace) lissé, 0..1 (négatif : stick poussé, on rase l'eau)
const FOIL_PUSH := 0.7         # stick poussé à fond : vol plus bas de cette part de l'écart FOIL_H_HI - FOIL_H_LO
var foil_pitch := 0.0          # assiette de la planche (rad, + = nez haut)
var foil_pv := 0.0
var foil_lift := 0.0           # portance / poids
var foil_depth := 1.0          # profondeur de l'aile avant sous la surface (m)
var _foil_l := 0.0             # portance (N)
var _foil_drag := 0.0          # traînée du foil (N)
var _foil_vent := 0.0          # aile ventilée (a touché la surface), 0..1
var _foil_sv := 0.0            # vitesse verticale de la surface sous la planche (m/s)
var _foil_was := false
var _foil_msg_cd := 0.0
var _foil_mi: MeshInstance3D = null
var leash: Node3D = null       # leashs de voile et de planche (windfoil, joueur) : leash_fx.gd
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
var _wet_mat: ShaderMaterial   # effet mouillé de la carène (shaders/board_wet.gdshader)
var rig: SailRig
var rider: Rider
## Embruns en nappes (scripts/player/spray_fx.gd) : rails gauche et droit, poupe, brume,
## ruissellement en l'air, gerbes de réception et de chute.
var spray_fx: Node3D
var _land_boost := 0.0        # gerbes de rail renforcées juste après une réception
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
var no_plane := false         # tutoriel : planing (ou vol en foil) impossible avant sa leçon
var hooked := false
var _seat := 0.0             # assise au harnais pilotée par le planing
var _hook_manual_off := false   # le joueur a décroché exprès : pas d'accroche auto
var in_straps := 0.0
## Pas du rider entre l'arrêt et les straps : 0 = debout devant les straps, 1 = pieds dans les straps.
## Tout ou rien (hystérésis) : un pied ne reste jamais suspendu à mi-chemin.
var _step_k := 0.0
var _step_on := false
var _ws_hold := 0.0
var _step_low := 0.0            # s : durée passée trop lentement pour garder les straps
const STEP_IN := 1.5            # s : pour enfiler les deux straps
const STEP_OUT := 1.3           # s : pour en sortir et revenir près du mât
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
var patch := 0.0          # dans une rafale visible (Wind.patch01) : 0 dehors, 1 au cœur
var _patch_in := false
var _patch_cd := 0.0
## Poussée dans une rafale visible (m/s², au cœur, au planing, bordé) : la récompense pour être
## allé la chercher. Sans effet sur la catapulte (gust_cata ignore la rafale).
const PATCH_PUSH := 0.85
var steer := 0.0
var water_h := 0.0
var on_water := true

var pump_cd := 0.0
var pump_anim := 0.0
const PUMP_RATE := 3.0       # coup de pompe sec : ~0,33 s (tirage rapide, retour vif)
const PUMP_AMP := 1.55       # amplitude de la « porte » (main arrière) au pompage
const PUMP_FRONT_TILT := 0.075  # rad : l'avant (mât) vient légèrement vers le rider au claquement
const PUMP_FRONT_RAKE := 0.04   # rad : et un peu vers l'arrière
const PUMP_SNAP_U := 0.36    # instant du claquement dans le geste (porte qui se ferme)
var _pump_snap := 0.0        # 1 au claquement, retombe vite (vibration de la chute)
var _pump_msg_cd := 0.0
## Surtoilage 0..1 (remi 12 déc. : surtoilé on allait quand même vite) : perte de vitesse,
## direction plus dure, catapultes dans les rafales si on ne choque pas.
func _over_k() -> float:
	return smoothstep(0.4, 1.0, power)
var jump_charge := 0.0
var _foil_air_h := 0.0         # foil : hauteur de vol au moment du saut (la réception revient dessus)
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
const OPEN_EASE := 20.0         # ° : ouverture en plus de open_fast_max, voile choquée à fond en vitesse
var _sa_vis := 0.8
var _ws_sa := 0.0             # waterstart : wishbone tenu bordé (0..1) pendant la sortie de l'eau puis ~3 s après
const WS_SA_TIGHT := 0.42      # angle du wishbone tenu (rad) : voile bordée, pas ouverte
var _chop_p := 0.0         # tangage visuel du clapot à grande vitesse
var _hang_back := 0.0       # planchiste couché en arrière avec la vitesse
var _speed_hang := 0.0   # 0..1 : rappel sévère avec la vitesse et le vent apparent
var air_time := 0.0
var _pop_vf := 0.0            # vitesse avant prise par la montée, rendue à une bonne réception
var air_grav := 1.0           # 1 = décollage sur une rampe, JUMP_GRAV = saut à l'appel
var air_rot := 0.0
var air_start_y := 0.0
var _air_p0 := Vector3.ZERO   # position au decollage (portance bornee en portee)
var max_height := 0.0
var over_t := 0.0
const CATA_TIME := 2.2        # s de surcharge avant la catapulte (remi 13 déc. soir : 1,2 trop court, plus de tolérance)
var _cata_pre := 0.0          # risque de catapulte 0..1 (surtoilé + rafale + bordé), pour l'alerte HUD
var under_t := 0.0
var back_t := 0.0
var beach_t := 0.0
var _coast_t := 0.0         # s passées coincé contre la côte
var _coast_near := false    # terre à moins de COAST_NEAR (relu toutes les 0,3 s)
var _coast_cd := 0.0
var _coast_armed := false   # a déjà navigué loin du bord depuis la mise à l'eau
var _coast_busy := false    # fondu vers le large en cours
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
var _rock_cd := 0.0          # délai entre deux secousses de collision
var _land_soft := 0.0     # après un salto / une réception de travers : redressement lent, sans à-coup
var _loop_k := 0.0        # pivot de looping lissé (ne disparaît pas d'un coup à la réception)
var _skid := 0.0          # réception en biais : écart nez / trajectoire qui se résorbe (rad)
var _stumble := 0.0       # réception imparfaite : le rider plie et se rattrape (0..1)
var _shk_lp_p := 0.0
var _shk_lp_y := 0.0
var _shk_p := 0.0
var _shk_y := 0.0
# amortissement (amorti_a, 23 dec) : le gréement et le corps suivent la hauteur de la planche
# par un filtre passe-bas (ressort amorti) ; la différence est absorbée par les jambes.
@export var iso_freq := 0.9      # Hz : en dessous, on suit la houle ; au dessus, le clapot est filtré
@export var iso_zeta := 0.9
@export var iso_gain := 0.75     # 0 = rigide, 1 = totalement isolé
@export var iso_down := 0.18     # m : le gréement peut descendre (planche qui monte) jusqu'à
@export var iso_up := 0.07       # m : et monter (planche qui descend) jusqu'à
var _iso_y := 0.0
var _iso_v := 0.0
var _iso_by := 0.0
var _iso_k := 0.0
var _iso_was := false       # filtre actif à l'image d'avant
var _iso_res := 0.0         # m : décalage rendu en douceur quand le foil sort de l'eau (le filtre s'arrête)
var _iso_res_v := 0.0
const ISO_RES_W := 5.0      # 1/s : raideur de ce retour
var _iso_off := 0.0
var _iso_off_v := 0.0
var _bounce_s := 0.0      # rebond visuel lissé (pas de saut au décollage)
var _crash_msg := ""
var out_t := 0.0
var fall_kind := ""
var fall_t := 0.0
var man_t := 0.0
var tack_from := 0.0
var tack_d := 0.0
var _tk_dur := 1.6             # durée du virement en cours (plus longue si on lofe depuis le portant)
var jibe_side := 1.0
var jibe_flipped := false
var _jibe_armed := false
const JIBE_WIN := 1.0          # fenêtre de validation de l'empannage (s)
var _jibe_win := -1.0         # temps restant pour valider (-1 = fenêtre pas encore ouverte)
var _jibe_late := false       # fenêtre ratée : la voile est passée toute seule, mal
# remi 12 déc. : fenêtre de jibe visible avant le vent arrière. Elle s'ouvre à JW_OPEN de TWA ;
# passé le vent arrière sans E, on a JW_GRACE s (au lieu de 0,9) avant la voile à contre.
const JW_OPEN := deg_to_rad(140.0)
const JW_FROM := deg_to_rad(120.0)   # début de la jauge (curseur à gauche)
const JW_GRACE := 1.8
const BACK_FALL := 0.9
const DropletsScript := preload("res://scripts/player/droplets.gd")
const SprayFxScript := preload("res://scripts/player/spray_fx.gd")
## Réglages de la voile du mode réglage (F4) : scripts/core/tuning.gd
const Tuning := preload("res://scripts/core/tuning.gd")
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
# enfoncement à la réception (remi 25 déc.) : la planche et le rider plongent selon la vitesse de
# chute, puis la flottabilité les remonte (creux à ~0,2 s, retour à la surface en ~1 s)
@export var land_dunk := 1.0  # 0 = la planche reste au ras de l'eau, comme avant
const DUNK_VMIN := 3.2        # m/s : en dessous (clapot, petit saut) rien ne s'enfonce
const DUNK_MAX := 0.65        # m
const DUNK_W := 5.0           # raideur de la remontée (1/s)
var _dunk := 0.0              # m sous la ligne d'eau normale
var _dunk_v := 0.0
var _dunk_out := false        # gerbe à faire quand la carène ressort
const RIDE_UP := 0.07         # cible du ressort de flottaison au-dessus de la ligne d'eau
const WET_RATE := 6.0         # 1/s : relevé de la voile qui touche l'eau après un saut
const TUCK_LIFT := 0.62       # remontée de la planche quand le rider groupe les jambes
const AIR_TILT := deg_to_rad(18.0)   # saut : gréement penché au-dessus du rider ; plus penché = wishbone et corps plus bas
const AIR_RAKE := deg_to_rad(20.0)   # saut : mât vers l'arrière, avant le réglage F4 « En plus en saut »
const LOOP_PIVOT := Vector3(0.0, 1.6, 0.25)   # centre de rotation des loopings (repère planche)
var _tuck := 0.0
var _wet_soft := false        # après un saut : la voile se relève de l'eau en souplesse, pas d'un coup
var _wet_c := Vector2.ZERO    # ce relevé, lissé (inclinaison, tirage)
var _air_hand := 0.0          # main arrière descendue au footstrap arrière (0..1)
var _grab_roll := -1          # ce saut : -1 = pas encore tiré au sort, 0 = non, 1 = main au footstrap
const AIR_RAKE_LOW := deg_to_rad(10.0)   # le mât se redresse un peu avant l'eau, genoux qui se détendent
var _air_up_l := Vector3.UP   # vraie verticale dans le repère de la planche, lissée
var _air_up_u := Vector3.UP   # la même, brute, à l'image d'avant
var _air_up_w := 0.0          # vitesse de rotation de la planche par rapport à elle (rad/s)
const AIR_HAND_H := 2.2       # m : hauteur de saut à partir de laquelle la main peut aller au footstrap
const AIR_GRAB_P := 0.2       # part de ces sauts où elle y va (remi 26 déc. : « genre 1 fois sur 5 »)
const AIR_OPEN := 38.0        # ° : ouverture de la voile en saut
var _air_pose := 0.0          # saut : 0..1, rider pendu au wishbone (voir MeshyRider, pose de saut)
# sauts_b (22 déc.) : saut moins rigide
var _air_roll := 0.0            # la planche pend et se balance sous le rider en l'air
var _land_roll := 0.0           # roulis de réception (ressort sous-amorti) quand on retombe pas droit
var _land_roll_v := 0.0
var _land_abs := 0.0            # les genoux encaissent la réception (0..1, retombe en ~0,7 s)
var _pre_crouch := 0.0          # compression à l'appel / à la rampe, relâchée au décollage
var _ramp_c := 0.0              # compression sur la face montante d'une vague (rampe)
var _air_rel_f := 0.0           # vent relatif de face en l'air (m/s, négatif = vent dans le nez)
var _air_drift := Vector2.ZERO  # en l'air : le matériel pique / tourne tout seul (x tangage, y lacet)
var _ws_push := -1.0          # fenêtre de la poussée finale (s restantes), -1 : pas encore
var jibe_min_plane := 1.0
var jibe_phi := 0.0
var win_min := 0.0
var win_max := 0.0
var flip_anim := 0.0
var flip_from_side := 1.0
const JIBE_DUR := 1.5          # jibe animé : durée totale de la courbe (s)
var _jb_dur := 2.2             # durée du jibe en cours (remi 13 déc. : trop brutal à 1,5 s) : selon l'angle à tourner
const TACK_DUR := 3.4          # virement animé : durée du passage face au vent (s) (22 déc. : lent, le jibe est la manoeuvre rapide)
const TACK_MAX_TWA := deg_to_rad(55.0)   # virement (E) possible seulement plus près du vent que ça, sinon jibe
const TACK_V_MID := 0.2        # part de la vitesse gardée face au vent
const TACK_V_OUT := 0.36       # part de la vitesse gardée à la sortie (le gréement doit se remplir)
var _jb_from := 0.0            # cap au début du jibe
var _jb_d := 0.0               # rotation totale du jibe (signée)
var _jb_v0 := 0.0              # vitesse à l'entrée du jibe (gardée au planing)
var _jb_cross := 0.5           # avancement où l'arrière passe dans le lit du vent
var _jb_clap := false          # la voile a claqué sur le nouveau bord
var _jb_race := false          # racing jibe (jibe couché) : entré vite au planing
const RACE_JIBE_V := 8.5       # m/s (~16,5 nds) au planing pour un racing jibe
# --- Jibe refait (remi 13 déc.) : une vraie courbe pilotée, continue, 3 variantes ---------
# Le cap n'est plus une courbe imposée : la planche tourne avec une vitesse de rotation qui
# suit un ressort (aucun à-coup), la vitesse évolue par une perte continue qui se fond dans la
# physique normale à la sortie (aucune coupure). Variantes selon la vitesse d'entrée :
#   JK_SLOW  empannage lent / à l'arrêt : la planche pivote, la voile passe par l'avant, pas à pas
#   JK_CARVE jibe planant : courbe sur le rail, la voile passe toute seule au vent arrière
#   JK_RACE  racing jibe : on dose la carre (bande idéale) et on flippe la voile au bon moment (E)
const JK_SLOW := 0
const JK_CARVE := 1
const JK_RACE := 2
const JB_W := 6.0              # pulsation du ressort de rotation (rad/s) : ~0,3 s pour s'engager
const JB_DEC := 1.2            # décélération max de la rotation en fin de courbe (rad/s²)
const JB_FLIP_LO := -0.05      # racing jibe : zone idéale du flip, en angle après le vent arrière (rad)
const JB_FLIP_HI := 0.28
const JB_RACE_LAY := 0.6            # racing jibe : planche plus couchée sur le rail (0,6 = 41° et 1 = 45°, mesurés en jeu sur slalom). 41° choisi le 29 déc. : remi trouvait 45° peut-être abusé et a laissé trancher
const JB_FLIP_RATE := [0.5, 0.8, 1.15]   # remi 26 déc. soir : « accélère un peu le passage » en planant et racing (avant 0,7 / 1,0) ; jibe lent validé, gardé à 0,5 (plus vite, le corps se rapproche du wishbone) ; vitesse du passage de la voile par jibe (JK_SLOW, JK_CARVE, JK_RACE), 1/s ; avant 0,85 / 1,25 / 1,7
const JB_FLIP_C := 0.115        # centre du moment idéal du flip (rad après le vent arrière)
const JB_FLIP_CORE := 0.05      # demi-largeur de la zone parfaite
const JB_FLIP_EXT := 0.40       # distance au centre où la qualité tombe à 0
const JB_FLIP_AUTO := 0.45     # racing jibe sans appui : la voile passe toute seule, en retard
const JB_CARRY_DEC := 0.7       # m/s² : freinage max par la physique en sortie de jibe
const JB_A_FREE := 5.2         # accélération latérale (m/s²) tenue sans perte en jibe
## Réglages du jibe choisis par le joueur (Réglages fins), 0 à 1, 0,5 = jibe d'origine.
const JibeTune := preload("res://scripts/player/jibe_tune.gd")
var _jt_edge := 0.5            # angle de la planche
var _jt_open := 0.5            # ouverture de la voile
var _jt_rig := 0.5             # position de la voile (redressée / couchée)
var _jt_flip := 0.5            # vitesse de passage de la voile
var _jt_exit := 0.5            # cap de sortie
var _jb_kind := JK_CARVE
var _jb_yacc := 0.0            # dérivée de la vitesse de rotation (ressort du 2e ordre)
var _jb_out := 2.2             # |twa| visé à la sortie (rad)
var _jb_v_in := 0.0            # vitesse à l'entrée
var _jb_quit_t := 0.0          # temps de « lofer » tenu pendant le jibe (sortie du jibe)
var _jb_press := 0.0           # racing : pression sur la carre lissée (0..1)
var _jb_band := Vector2(0.45, 0.8)   # racing : bande idéale de pression
var _jb_in_band := 0.0         # racing : temps passé dans la bande (s)
var _jb_carve_t := 0.0         # racing : temps de courbe avant le flip (s)
var _jb_flip_q := -1.0         # racing : qualité du flip (0..1), -1 = pas encore flippé
var _jb_kick := 0.0            # racing : relance (+) après un flip parfait, frein (-) si trop tôt (m/s², crête)
var _jb_kick_t := 0.0          # temps restant de l'impulsion (enveloppe en sinus, sans à-coup)
const JB_KICK_T := 0.55
const JB_QUIT_T := 0.3           # jibe : « lofer » tenu ce temps = on quitte le jibe (joueur)
const JB_QUIT_PHI := -0.05       # avant le vent arrière : retour à la navigation sur le même bord
var _acc_s := 0.0              # jibe : accélération lissée (flip, voile qui se remplit : pas d'à-coup)
var _acc_f := 0.0              # part lissée (1 en jibe, s'efface après)
var _man_k := 0.0              # manœuvre en cours (lissé) : vitesse de glissement des mains et pieds
var _jb_carry_t := 0.0         # après un jibe carvé : décélération physique bornée (s restantes)
var _jb_fill := 1.0            # 0 = vitesse pilotée par le jibe, 1 = physique normale (fondu)
var _jb_lean := 0.0            # engagement visuel du jibe (gîte, gréement couché, accroupi), lissé
var _jb_carve := 0.0         # 0..1 : courbe du jibe planant avant le passage (pose du corps : genoux fléchis, voile près)
var _jb_rig := 0.0             # gréement poussé vers l'intérieur du virage avant le flip (0..1), lissé
var _jb_up := 0.0              # fin de courbe : gréement redressé (relance) avant le flip (0..1)
var _jb_rel := 0.0             # main arrière lâchée avant le flip (0..1)
var _jb_step := 0.0            # courbe : pied arrière sorti du strap, posé sur le rail intérieur (0..1)
var _jb_hk := 0.0              # mains posées sans lissage pendant le jibe (0..1)
const JB_FLIP_RAKE := 0.2      # mât incliné vers l'arrière pendant le passage de la voile (rad)
var _jb_lay := 0.0             # racing : voile couchée dans la courbe (0..1), lissé
# 1er janv. 2027, remi (vidéo de Nico Prien à Bonaire) : en racing jibe la voile est « bien collée à
# l'eau », mât presque à plat, rider accroupi au-dessus du wishbone. Dosé par F4 > NATUREL (nat_lay).
const FOOT_DECK_GAP := 0.03    # m : espace gardé entre la bordure et le pont
const FOOT_DECK_DOWN := 8.0    # 1/s : la bordure remonte vite
const FOOT_DECK_UP := 2.0      # 1/s : et redescend en douceur
const NAT_LAY_TILT := 0.50     # rad : inclinaison en plus vers l'intérieur, à nat_lay = 1
const NAT_LAY_RAKE := 0.26     # rad : mât couché en plus vers l'arrière, à nat_lay = 1
const NAT_LAY_HOLD := 0.25     # la voile reste couchée sans appui sur la carre (part en plus)
const NAT_LAY_SHEET := 0.07    # rad : voile bordée à fond pendant qu'elle est couchée
const NAT_LAY_GAP := 0.14      # m : hauteur gardée entre la toile et l'eau
const NAT_LAY_DOWN := 2.2      # 1/s : la voile se relève quand elle frôle l'eau
const NAT_LAY_UP := 0.7        # 1/s : ... et redescend quand elle est au sec
var _jb_lay_cap := 1.0         # part de la voile couchée permise par l'eau (0..1), lissée : elle rase l'eau sans y entrer
const JB_LAY_TILT := 0.34      # racing : inclinaison ajoutée vers l'intérieur du virage (rad)
const JB_LAY_RAKE := 0.16      # racing : mât couché vers l'arrière au lieu de l'avant (rad)
const JB_STEP_FRONT := 0.30    # changement de pieds : nouveau pied avant, derrière le pied de mât (m)
const JB_STEP_BACK := 0.74     # ... et nouveau pied arrière
const JB_RAIL_X := 0.13        # pied arrière sur le rail intérieur : écart à l'axe de la planche (m)
const JB_BACK_END := 0.75   # part du passage où le gréement a fini de revenir au vent
const JB_NEAR := 0.07     # écart des deux mains à la prise du nouveau côté (part de la longueur du wishbone)
const JB_HEAD_S := 0.035       # main avant glissée contre la tête du wishbone pendant le passage (abscisse)
var _jb_phi0 := 0.0            # angle (phi) à l'entrée, pour l'avancement
var _jb_mute := false          # sortie de jibe : « abattre » encore tenu n'abat pas tout de suite
var _jb_mute_t := 0.0
var _flip_rate := 1.5          # vitesse de l'animation de la voile qui passe devant (1/s)
var _lean_off := 0.0           # absorbe le changement de côté du gréement (inclinaison continue)
var _lean_off_v := 0.0
var _lz_prev := 0.0
var _lz_side := 0.0
var _sp_off := Vector2.ZERO    # position de la voile réglée (mode réglage), radians : x au vent, y vers l'arrière
var _rl_rake := 0.0            # dernier rake / inclinaison de pompage (rafraîchi en pause, mode réglage)
var _rl_pt := 0.0
var _tk_v0 := 0.0              # vitesse à l'entrée du virement
var _rig_pc := 0.0             # gréement redressé : part du tangage lent compensée
const WS_TILT := 1.02           # rad : mât couché au vent dans l'eau (wishbone assez haut pour s'y pendre bras tendus, tête hors de l'eau)
const WS_STEP := 0.62           # waterstart : avancement des pas vers les straps (pied avant chaussé, pied arrière entre les straps)
const WS_FOOT_UP := Vector2(0.36, 0.64)   # waterstart : phases entre lesquelles le pied avant sort de l'eau et se pose
const WS_HOLD := 1.3             # s debout sur ses appuis de waterstart avant de bouger les pieds, sans planing
const WS_HEEL_OUT := 0.13       # m : dans l'eau, talon arrière posé plus près du rail au vent
var _rig_snap := false        # jibe : la voile change de côté sans transition
var score := 0
var max_speed := 0.0
var _plane_msg_cd := 0.0
var _vis_side := 1.0
var _rig_tilt := 0.2
var _rake_off := 0.0
var _rake_v := 0.0
var _rake_prev := 0.0
var _rake_st := -1
var _last_ws := Vector4.ZERO
var _prev_surface := 0.0

# --- Planchistes IA ---------------------------------------------------------
# Une IA est un Windsurfer comme le joueur : même physique, mêmes manœuvres, mêmes figures,
# mêmes modèles (planche, voile, rider). Seules les « mains » changent : quand `ai` est
# défini, les actions viennent du pilote (scripts/ai/ai_pilot.gd) au lieu du clavier, et
# `gear_over` remplace le matériel de l'écran Matériel. Toute modification du joueur
# s'applique donc aussi aux IA.
var ai: Object = null             # AiPilot, ou null pour le joueur
var wing_ctl: Object = null       # mode WINGFOIL (scripts/player/wing_mode.gd) : physique et visuels à part
var gear_over: Dictionary = {}    # sail_m2, outhaul, fin_cm, mast_foot, board_model, sail_model, rider_kg
var lod := 0                      # IA : 0 proche (tout), 1 moyenne (sans gerbes), 2 loin (sans éclaboussures)
var vis_every := 1                # IA lointaine : pose du rider et toile recalculées 1 image sur N
var _vis_n := 0
var _vis_acc := 0.0

# --- Écran partagé (scripts/game/split_screen.gd) ---------------------------------
# inp : entrées d'un seul joueur (scripts/game/split_input.gd), null = tout le clavier et
# toutes les manettes. cam_rig / ocean_over : caméra et mer propres au 2e joueur (secousses,
# sillage, ombre portée) ; null = celles de main.
var inp: Object = null
var cam_rig: Node = null
var ocean_over: Node = null

func _cam() -> Node:
	if cam_rig != null:
		return cam_rig
	return main.get("camera") if main != null else null

func _in_str(a: String) -> float:
	if ai != null:
		return ai.strength(a)
	if inp != null:
		return inp.strength(a)
	return Pad.strength(a, Pad.dev) if Pad.on else Input.get_action_strength(a)

func _in_held(a: String) -> bool:
	if ai != null:
		return ai.held(a)
	if inp != null:
		return inp.held(a)
	# gâchettes et sticks lus sur la manette : tenus depuis l'intro ou la pause, ils comptent tout de suite
	return Input.is_action_pressed(a) or (Pad.on and Pad.analog(a) and Pad.strength(a, Pad.dev) > 0.3)

func _in_tap(a: String) -> bool:
	if ai != null:
		return ai.tapped(a)
	return inp.tapped(a) if inp != null else Input.is_action_just_pressed(a)

## Manette du joueur (écran partagé : la sienne), -1 s'il joue au clavier ou si c'est une IA.
func pad_dev() -> int:
	if ai != null:
		return -1
	if inp != null:
		return int(inp.pad) if inp.has_method("pad_live") and inp.pad_live() else -1
	return Pad.dev if Pad.on else -1

const Pad := preload("res://scripts/core/pad.gd")
const PadSheet := preload("res://scripts/player/pad_sheet.gd")
var pad_sheet := PadSheet.new()                                       # écoute à la gâchette
var haptics := preload("res://scripts/player/haptics.gd").new()       # vibrations

## Border (+) ou choquer (-), clavier ou manette.
func _sheet_in() -> float:
	if PadSheet.active(self):
		return PadSheet.intent(pad_dev())
	return _in_str("border") - _in_str("deborder")

func _vib(weak: float, strong: float, dur: float) -> void:
	if ai == null:
		haptics.hit(weak, strong, dur)

# --- Vibration de chute (joueur seulement) -----------------------------------
# Une chute doit faire mal : un choc sec, un second coup, l'impact du corps dans l'eau,
# puis un grondement qui s'éteint. Tout est dosé par _fv_k (0 chute molle, 1 crash violent).
var _fv_q: Array = []    # [délai s, faible, fort, durée] restants, joués dans l'ordre
var _fv_t := 0.0
var _fv_k := 0.0

func _fall_vib_pad(weak: float, strong: float, dur: float) -> void:
	haptics.hit(weak, strong, dur)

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
	if ai == null:
		haptics.tick(self, dt)
	if _fv_q.is_empty():
		return
	if ai != null or (state != S.FALL and state != S.WATER):
		_fv_q.clear()
		haptics.clear()
		return
	_fv_t += dt
	while not _fv_q.is_empty() and _fv_t >= float(_fv_q[0][0]):
		var e: Array = _fv_q.pop_front()
		_fv_t -= float(e[0])
		if float(e[1]) <= 0.0 and float(e[2]) <= 0.0:
			haptics.clear()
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
	if ai != null and rider.has_method("set_look"):   # IA : tête et couleurs au hasard
		rider.set_look(preload("res://scripts/player/rider_look.gd").ai_look(get_instance_id()))
		_ai_style(get_instance_id())
	apply_gear()
	_build_particles()

## Relit les réglages du jibe (Settings.jibe_*). IA, ou joueur distant sans ces clés : jibe d'origine.
func apply_jibe() -> void:
	var own := ai == null and gear_over.is_empty()
	var g := func(k: String) -> float:
		return clampf(float(Settings.get(k) if own else gear_over.get(k, 0.5)), 0.0, 1.0)
	_jt_edge = g.call("jibe_edge")
	_jt_open = g.call("jibe_open")
	_jt_rig = g.call("jibe_rig")
	_jt_flip = g.call("jibe_flip")
	_jt_exit = g.call("jibe_exit")

## Relit le matériel dans Settings : effets physiques et reconstruction visuelle.
func apply_gear() -> void:
	apply_jibe()
	area = float(_gs("sail_m2"))
	var o: float = float(_gs("outhaul"))
	var fin_cm: float = float(_gs("fin_cm"))
	var board_model: String = str(_gs("board_model"))
	var sail_model: String = str(_gs("sail_model"))
	fin_k = fin_cm / 44.0
	mf = float(_gs("mast_foot"))
	# hauteur du wishbone (IA : milieu, sauf si son matériel la donne)
	bh = float(gear_over.get("boom_h", 0.5)) if ai != null else float(_gs("boom_h"))
	# bordure molle = profil creux : plus de portance max, plus de traînée, décroche plus tard
	cl_max = lerpf(1.62, 1.28, o)
	alpha_stall = lerpf(0.46, 0.35, o)
	cd0 = lerpf(0.10, 0.05, o)
	# grand aileron et pied de mât reculé : la planche déjauge plus tôt
	board_vol = Gear.snap_volume(board_model, float(_gs("board_l")))
	var bs: Dictionary = Gear.board_specs(board_model, board_vol)
	var ss: Dictionary = SailRig.sail_specs(sail_model)
	foil = bool(bs.get("foil", false))
	var fcm = _gs("foil_cm2")
	foil_cm2 = Gear.snap_wing(float(fcm) if fcm != null else Gear.FOIL_DEFAULT)
	foil_s = foil_cm2 / 10000.0
	foil_mast = Gear.FOIL_MAST
	foil_up = 0.0
	if foil:
		# le mât de 1 m tient la dérive bien mieux qu'un aileron
		fin_k = 1.3
	# volume relatif au volume habituel de la famille : plus gros = déjauge plus tôt, plus lent,
	# moins vif ; plus petit = l'inverse, et il coule à l'arrêt si le volume < poids total
	var vr := board_vol / Gear.default_volume(board_model)
	_b_sink = clampf((_rider_kg() + 10.0 - board_vol) / 30.0, 0.0, 1.0)
	plane_on = (4.7 - (fin_k - 1.0) * 0.9 + (mf - 0.5) * 0.6) * float(bs.get("plane_on_mult", 1.0)) * pow(vr, -0.3)
	plane_on += 0.35 * _b_sink
	k_disp = K_DISP * pow(vr, -0.15) * (1.0 + 0.5 * _b_sink)
	_b_turn = float(bs.get("turn_mult", 1.0)) * pow(vr, -0.4)
	_b_jibe = float(bs.get("jibe_mult", 1.0)) * pow(vr, -0.25)
	_b_tdrag = float(bs.get("turn_drag", 1.0))
	_b_jump = float(bs.get("jump_mult", 1.0)) * pow(vr, -0.3)
	_b_lift = float(bs.get("lift_mult", 1.0))
	_b_nose = float(bs.get("nose_lift", 0.0))
	_b_chop = float(bs.get("chop_mult", 1.0)) * pow(vr, 0.35)
	_b_grip = float(bs.get("grip_mult", 1.0)) * pow(vr, -0.12)
	_b_wave = float(bs.get("wave_mult", 1.0)) * pow(vr, -0.2)
	_b_land = float(bs.get("land_mult", 1.0))
	# wishbone haut : la voile soulage la planche (moins de poids sur les pieds), déjauge plus tôt ;
	# bas : le poids reste sur la planche, plus lente à partir (comme en vrai : haut = puissance, bas = contrôle)
	plane_on -= (bh - 0.5) * 0.7
	# grand aileron et pied de mât avancé : plus de surface mouillée au planing
	k_plane = 2.7 * (1.0 + (fin_k - 1.0) * 0.35) * (1.0 + (mf - 0.5) * 0.12)
	# matériel pro : moins de traînée au planing, vitesse de pointe un peu plus haute
	var top := float(bs.get("speed_mult", 1.0)) * float(ss.get("top_speed_mult", 1.0))
	k_plane *= float(bs.get("drag_mult", 1.0)) / top
	# grosse planche : plus de surface mouillée, vitesse de pointe plus basse
	k_plane *= pow(vr, 0.22)
	# wishbone haut : planche plus libre (moins de surface mouillée), un peu plus de vitesse de pointe
	k_plane *= 1.0 - (bh - 0.5) * 0.08
	sail_pow = float(ss.get("power_mult", 1.0))
	sail_pump = 1.0
	sail_stab = 0.0
	if foil and ss.has("foil_power_mult"):
		sail_pow = float(ss.foil_power_mult)
		sail_pump = float(ss.get("foil_pump_mult", 1.0))
		sail_stab = float(ss.get("foil_stab", 0.0))
	sail_weight = float(ss.get("weight_mult", 1.0))
	mass = MASS - 75.0 + _rider_kg()
	# planchiste lourd : planche plus enfoncée, déjauge plus tard et un peu plus de traînée
	plane_on += (_rider_kg() - 75.0) * 0.025
	k_plane *= 1.0 + (_rider_kg() - 75.0) * 0.004
	var key := "%s|%s|%s|%s" % [fin_cm, board_model, board_vol, foil_cm2 if foil else 0.0]
	_shape_model = board_model
	if key != _board_key:
		if board:
			board.queue_free()
		board = Gear.build_board(Color(1.0, 0.42, 0.18), fin_cm, board_model, board_vol, foil_cm2, ai == null)
		_foil_mi = board.get_node_or_null("Foil") as MeshInstance3D
		hull.add_child(board)
		hull.move_child(board, 0)
		_board_wet_apply(board)
		_board_key = key
	Gear.set_mast_foot(board, mf)
	rig.configure(area, o, sail_model, bh)
	_setup_leash(board_model)
	if wing_ctl != null:
		wing_ctl.call("on_gear")

## Leashs du windfoil (remi 14 déc.) : joueur seulement (les IA ne prennent jamais le foil).
func _setup_leash(board_model: String) -> void:
	if not foil or ai != null or wing_ctl != null:
		if leash != null:
			leash.queue_free()
			leash = null
		return
	if leash == null:
		leash = preload("res://scripts/player/leash_fx.gd").new()
		add_child(leash)
		leash.call("setup", self, rig.accent)
	Gear.use_shape(board_model, board_vol)
	var mz := mast_foot_pos().z
	var pz := Gear.TAIL_Z - 0.1
	var plug := Vector3(0.0, Gear.deck_y(0.0, pz) + 0.004, pz)
	var sail := Vector3(0.0, Gear.deck_y(0.0, mz - 0.3) + 0.004, mz - 0.3)
	var da := Vector3(0.0, Gear.deck_y(0.0, mz - 0.4) + 0.012, mz - 0.4)
	var db := Vector3(0.0, Gear.deck_y(0.0, pz) + 0.012, pz)
	leash.call("set_board", plug, sail, da, db, Gear.half_width_t(Gear.station_t(0.55)) * 0.92)

func _ws_dur() -> float:
	# sortie lente et continue : la voile tire, le rider monte en restant penché au vent
	return clampf(3.8 - (ws_pull - 160.0) / 300.0, 2.4, 3.8) * sail_weight

func _ws_k() -> float:
	return clampf(man_t / _ws_dur(), 0.0, 1.0)

## Jibe : tracé du mât et des deux bras du wishbone, dans le repère de la planche, par segments
## (deux points par segment). Le rider s'en tient à distance (remi 26 déc. : jamais collé au wishbone).
func _jb_lines() -> PackedVector3Array:
	var o := PackedVector3Array()
	o.append(hull.to_local(rig.to_global(Vector3(0.0, 0.9, rig.mast_z(0.9)))))
	o.append(hull.to_local(rig.to_global(Vector3(0.0, 2.3, rig.mast_z(2.3)))))
	for sg: float in [-1.0, 1.0]:
		var p0: Vector3 = hull.to_local(rig.boom_grip(0.0))
		for k in range(1, 9):
			var p1: Vector3 = hull.to_local(rig.boom_grip(sg * 0.1 * float(k)))
			o.append(p0)
			o.append(p1)
			p0 = p1
	return o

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
	# wishbone bas : poids du corps bas et sur la planche, on tient plus de puissance (contrôle) ;
	# haut : plus de levier de la voile sur le planchiste, plus dur quand on est surtoilé
	cap *= 1.0 - (bh - 0.5) * 0.24
	# grand aileron à haute vitesse : la planche « vole » sur son aileron, moins de contrôle
	cap *= 1.0 - clampf((speed - 10.0) / 8.0, 0.0, 1.0) * maxf(fin_k - 0.9, 0.0) * 0.6
	# planche : freeride large et stable, slalom nerveuse ; petite planche plus facile à tenir
	cap *= _b_grip
	return cap

## Poids du planchiste : celui saisi par le joueur (Settings.rider_kg), 70 kg pour les IA
## (leur gear_over le donne). remi 12 déc. : le poids compte de nouveau.
const RIDER_KG := 70.0
func _rider_kg() -> float:
	var v = _gs("rider_kg")
	return clampf(float(v), 40.0, 130.0) if v != null else RIDER_KG

## Estimations au travers (TWA 100°) pour l'écran de réglage, avec le vent moyen actuel.
func estimate() -> Dictionary:
	apply_gear()
	# plus petit vent (6 à 35 nds) où la planche plane : recherche par moitiés, 5 calculs au lieu de 30
	var lo := 6
	var hi := 36
	while lo < hi:
		var mid := (lo + hi) / 2
		if _sim_reach(float(mid) * Settings.KTS).y > 0.9:
			hi = mid
		else:
			lo = mid + 1
	var plane_min := float(lo) if lo < 36 else 40.0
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
		# planche : maniabilité et saut, 0..1 (Matériel)
		"turn": clampf((_b_turn - 0.5) / 1.4, 0.0, 1.0),
		"jump": clampf((_b_jump - 0.6) / 1.1, 0.0, 1.0),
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
		var kp := lerpf(k_disp, k_plane, pl)
		var drag := kp * v * v + LIN_DRAG * v
		if foil:
			# foil : vol dès la vitesse de décollage, assiette idéale (portance = poids)
			drag = _foil_sim_drag(v, pl)
			if v > _foil_v_to() and drive > 80.0:
				pl = minf(pl + 0.07, 1.0)
			elif v < _foil_v_to() * 0.78:
				pl = maxf(pl - 0.12, 0.0)
		v += (drive - drag) / mass * 0.05
		v = maxf(v, 0.0)
		if foil:
			pass
		elif v > plane_on and drive > 120.0:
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
	var key := "%.1f|%s|%s|%.2f|%.2f|%.2f|%.0f|%s|%s|%.1f|%.0f" % [Settings.wind_kts, Settings.sail_model, Settings.board_model, bh, _rider_kg(),
			mf, Settings.outhaul, Settings.fin_cm, area, sail_pow, foil_cm2 if foil else 0.0]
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
		return "Surtoilé"
	return "Bien toilé"

func _build_particles() -> void:
	spray_fx = SprayFxScript.new()
	hull.add_child(spray_fx)
	spray_fx.setup(ai == null)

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
	_land_dv = Vector3.ZERO
	pos = spawn.get("pos", Vector3.ZERO)
	yaw = spawn.get("yaw", 0.0)
	vh = Vector3.ZERO
	vy = 0.0
	_dunk_reset()
	yaw_rate = 0.0
	pitch = 0.0
	roll = 0.0
	state = S.SAILING
	sheet = 0.15
	lean = 0.0
	planing = 0.0
	_foil_reset()
	hooked = false
	in_straps = 0.0
	stamina = 1.0
	beach_t = 0.0
	out_t = 0.0
	_coast_t = 0.0
	_coast_busy = false
	_coast_armed = false
	over_t = 0.0
	_cata_pre = 0.0
	under_t = 0.0
	back_t = 0.0
	# jibe : rien ne doit glisser d'un ancien état après une téléportation
	_jb_fill = 1.0
	_jb_kick = 0.0
	_jb_kick_t = 0.0
	_acc_f = 0.0
	_acc_s = 0.0
	_jb_mute = false
	_jb_lean = 0.0
	_jb_rig = 0.0
	_jb_up = 0.0
	_jb_rel = 0.0
	_jb_step = 0.0
	_jb_hk = 0.0
	_jb_lay = 0.0
	_jb_yacc = 0.0
	_lean_off = 0.0
	_lean_off_v = 0.0
	_lz_side = 0.0
	flip_anim = 0.0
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
	rock_hit_start(false)
	if wing_ctl != null:
		wing_ctl.call("respawn")

## Mode WINGFOIL (remi 14 déc.) : planche BABOU SKYWING + wing SHOTSAIL, taille selon le vent.
func set_wing(on: bool) -> void:
	if on == (wing_ctl != null):
		if on:
			_wing_gear()
		return
	if on:
		wing_ctl = preload("res://scripts/player/wing_mode.gd").new(self)
		_wing_gear()
	else:
		wing_ctl.call("free_wing")
		wing_ctl = null
		gear_over = {}
		apply_gear()

func is_wing() -> bool:
	return wing_ctl != null

func _wing_gear() -> void:
	var g: Dictionary = wing_ctl.call("gear_for", Settings.wind_ms() * MS_TO_KTS, _rider_kg())
	gear_over = {"board_model": "wingfoil", "board_l": g.board_l, "foil_cm2": g.foil_cm2,
			"outhaul": 0.4, "mast_foot": 0.5}
	wing_ctl.set("m2", g.m2)
	apply_gear()

# ---------------------------------------------------------------------------

## Mode trailer : rider mené par trailer_mode.gd (settle), sans chute, points, FINS ni obstacle. null en jeu.
var scripted: Object = null
var chute_ok := false            # le mode trailer provoque une chute voulue
var vague_k := 0.0               # 1 : il surfe la grande vague du mode trailer, la planche épouse la face
var vague_v := 0.0               # sa vitesse par rapport à l'eau de la vague, m/s
var _vg_lean := 0.0              # planche, corps et voile couchés ensemble dans le virage

func tick(dt: float) -> void:
	if wing_ctl != null:
		PerfLog.b()
		wing_ctl.call("tick", dt)
		PerfLog.e("j_wing")
		return
	# 22 déc. (remi : saut énorme après un hoquet) : pas fixe <= ~18 ms, jusqu'à 3 sous-pas
	var n := clampi(ceili(dt / 0.0185), 1, 3)
	# gros hoquet (chargement, compilation de shader, fenêtre perdue) : les vitesses déduites de la surface
	# (surf_vy, ressort lissé) repartent de la surface actuelle, sinon la première image les calcule
	# sur un écart de plusieurs secondes et catapulte le rider
	var now_us := Time.get_ticks_usec()
	if now_us - _tick_us > 250000:
		_hitch_reset()
	_tick_us = now_us
	_nav_outhaul(dt)
	for i in n:
		PerfLog.b()
		_step(dt / n)
		PerfLog.e("j_physique")
	_fall_vib_tick(dt)
	_tune_freeze_check(dt)
	if scripted != null:
		scripted.settle(self)
	PerfLog.b()
	_update_visuals(dt)
	if leash != null:
		PerfLog.b()
		leash.call("step", dt)
		PerfLog.e("v_leash")
	PerfLog.e("j_visuel")

## Wishbone PRO (joueur) : la bordure se règle en navigation, touches Bordure plus dure / plus molle (Page haut / Page bas par défaut).
func _nav_outhaul(dt: float) -> void:
	if ai != null or rig == null or int(rig.design.get("boom_model", 1)) != 2:
		return
	var d := (1.0 if Input.is_action_pressed("bordure_plus") else 0.0) - (1.0 if Input.is_action_pressed("bordure_moins") else 0.0)
	if d == 0.0:
		return
	var o := clampf(float(Settings.outhaul) + d * 0.45 * dt, 0.0, 1.0)
	Settings.outhaul = o
	cl_max = lerpf(1.62, 1.28, o)
	alpha_stall = lerpf(0.46, 0.35, o)
	cd0 = lerpf(0.10, 0.05, o)
	rig.set_outhaul(o)


var _tick_us := 0

func _hitch_reset() -> void:
	if main == null or main.waves == null:
		return
	var h: float = main.waves.sample(pos.x, pos.z, main.time_s).x
	_prev_surface = h
	_ride_s = h
	_dunk_reset()
	_ride_sv = 0.0
	vy = clampf(vy, -8.0, 8.0)


func _step(dt: float) -> void:
	var t: float = main.time_s
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var w: Vector2 = main.wind.at(pos.x, pos.z)
	true_wind = Vector3(w.x, 0, w.y)
	gust = true_wind.length() / maxf(Settings.wind_ms(), 0.1)
	patch = main.wind.patch01(pos.x, pos.z)
	# la rafale visible est une récompense : elle n'entre pas dans les seuils de catapulte
	var gust_cata := gust / (1.0 + Wind.PATCH_WIND * patch)
	app_wind = true_wind - vh
	var va := app_wind.length()
	var from_t := -true_wind.normalized() if true_wind.length() > 0.01 else -fwd
	twa = atan2(from_t.dot(right), from_t.dot(fwd))
	var from_a := -app_wind / va if va > 0.01 else from_t
	awa = atan2(from_a.dot(right), from_a.dot(fwd))

	_steer_step(dt)
	var sheet_in := _sheet_in()
	pump_cd -= dt
	var pu0 := 1.0 - pump_anim
	pump_anim = maxf(pump_anim - dt * PUMP_RATE, 0.0)
	_pump_snap = maxf(_pump_snap - dt * 5.0, 0.0)
	if pump_anim > 0.0 and pu0 < PUMP_SNAP_U and 1.0 - pump_anim >= PUMP_SNAP_U:
		_pump_snap_fx()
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
	# en jibe la voile passe devant plus lentement (remi 13 déc. : jibe trop brutal)
	var flip_was := flip_anim
	flip_anim = maxf(flip_anim - dt * _flip_rate, 0.0)
	_jibe_feel(dt, flip_was)

	var sailing := state == S.SAILING or state == S.JIBE or state == S.AIR
	if sailing:
		if PadSheet.active(self):
			pad_sheet.move(self, dt)
		else:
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
		if state == S.JIBE:
			# jibe : on choque en abattant, on reborde quand la voile se remplit de l'autre côté
			var sh_t := JibeTune.sheet_target(_jt_open) if not jibe_flipped else (0.75 if flip_anim < 0.5 else 0.45)
			sheet = move_toward(sheet, minf(sh_t, sheet_max), dt * 1.1)

	# --- Voile -------------------------------------------------------------
	sail_force = Vector3.ZERO
	flutter = 0.0
	if sailing and va > 0.3:
		sail_force = _sail(app_wind, va, right)
	# voile à contre : choquée à fond et poussée au-delà, le vent la plaque à l'envers et freine
	# (utile en régate pour casser sa vitesse avant la ligne ou une bouée)
	if state == S.SAILING and sheet <= 0.02 and sheet_in < -0.5:
		# gâchette : freinage dosé, à fond comme au clavier
		brake_k = move_toward(brake_k, smoothstep(0.45, 0.95, -sheet_in), dt * 1.4)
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
	# remi 12 déc. : nettement plus pénalisant (on écrasait les IA surtoilé)
	if state == S.SAILING:
		drive *= 1.0 - 0.5 * _over_k()
	var sidef := sail_force.dot(right)

	# --- Rappel, catapulte, dévent -------------------------------------------
	var cap := _capacity(hooked, in_straps, vh.length())
	force_ratio = sail_force.length() / cap
	var tau := 0.55 if hooked else 0.38
	lean += (minf(force_ratio, 1.25) - lean) * clampf(dt / tau, 0.0, 1.0)
	if state == S.SAILING:
		var mismatch := force_ratio - lean
		# catapulte seulement si on reste bordé à fond dans une vraie surcharge
		# surtoilé au planing : une rafale arrache le gréement si on ne choque pas
		var ok_ := _over_k()
		# pré-alerte HUD (remi 13 déc.) : on est dans les conditions où la catapulte se prépare
		# remi 13 déc. soir : « dès qu'on borde on catapulte » -> seuils relevés, montée plus lente
		var pre := ok_ * smoothstep(0.3, 0.6, planing) * smoothstep(1.03, 1.08, gust_cata) * smoothstep(0.95, 1.05, force_ratio)
		if sheet_in <= 0.0:
			pre = 0.0
		else:
			pre = maxf(pre, smoothstep(1.7, 2.1, force_ratio))
		_cata_pre = move_toward(_cata_pre, pre, dt * 4.0)
		if force_ratio > 2.1 and sheet_in > 0.0:
			over_t += dt
		elif ok_ > 0.5 and planing > 0.5 and gust_cata > 1.07 and force_ratio > 1.05 and sheet_in > 0.0:
			over_t += dt * ok_ * 0.5
		else:
			over_t = maxf(over_t - dt * 2.5, 0.0)
		# remi 13 déc. soir : plus de message en haut de l'écran, seule l'alerte CHOQUEZ au wishbone reste
		under_t = under_t + dt if (lean > 0.6 and mismatch < -0.75 and brake_k < 0.1) else maxf(under_t - dt * 2.0, 0.0)
		var backwind := signf(awa) != side and absf(awa) > 0.2 and absf(awa) < PI - 0.3 and va > 2.5 and brake_k < 0.1
		back_t = back_t + dt if backwind else maxf(back_t - dt * 2.0, 0.0)
		if over_t > CATA_TIME:
			_fall("catapult", "Catapulte ! Choquez en rafale")
		elif under_t > 0.6:
			_fall("back", "Dévent ! Bordez quand ça mollit")
		elif back_t > _back_limit():
			_fall("back", "Jibe trop tard : voile à contre" if _by_lee() else "Voile à contre : face au vent")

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
	_prev_sheet = sheet

	# --- Endurance et harnais -------------------------------------------------
	if hooked:
		stamina = minf(stamina + 0.07 * dt, 1.0)
	elif force_ratio > 0.35 and sailing:
		stamina = maxf(stamina - 0.05 * force_ratio * dt, 0.0)
		if stamina <= 0.0 and _plane_msg_cd < 0.0:
			notify.emit("Harnais !", "warn")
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
			notify.emit("Pas assez de vent pour crocheter", "info")

	# --- Planche -----------------------------------------------------------
	vf = vh.dot(fwd)
	var vl := vh.dot(right)
	if state != S.AIR and foil:
		_foil_forces(dt)
		planing = move_toward(planing, foil_fly, dt * (1.6 if foil_fly > planing else 2.5))
	if state != S.AIR:
		if foil:
			pass
		elif vf > plane_on and drive > 120.0 and not no_plane:
			var was := planing
			planing = minf(planing + 1.8 * dt, 1.0)
			# déjaugeage : la planche « décolle » de sa vague d'étrave, vraie accélération
			if was < 0.5 and planing >= 0.5 and state == S.SAILING:
				_plane_kick = 1.0
				sound.emit("sail_flap")
				sound.emit("planing_on")
				surge.emit(1.1)
				feel.emit(0.5)
				_vib(0.25, 0.6, 0.25)
		elif vf < plane_on - 0.8 or no_plane:
			planing = maxf(planing - 2.5 * dt, 0.0)
		var k := lerpf(k_disp, k_plane, planing)
		var hull_drag := k * vf * absf(vf) + LIN_DRAG * vf + absf(yaw_rate) * vf * 14.0 * _b_tdrag
		# clapot : chaque choc du nez freine un peu (jusqu'à ~8 % de traînée en plus au planing)
		hull_drag *= 1.0 + 0.08 * clampf(chatter, 0.0, 1.2) * minf(_b_chop, 1.5) * planing
		if foil:
			# la carène porte de moins en moins quand l'aile soulage, plus du tout en vol ;
			# le foil, lui, traîne toujours (aile, mât mouillé, stab)
			var wet := (1.0 - foil_fly) * (1.0 - FOIL_UNLOAD * clampf(foil_lift, 0.0, 1.0))
			hull_drag = k_disp * vf * absf(vf) * wet + LIN_DRAG * vf * lerpf(1.0, 0.3, foil_fly) \
					+ absf(yaw_rate) * vf * 14.0 * _b_tdrag * lerpf(1.0, 0.45, foil_fly) + _foil_drag * signf(vf)
		if state == S.FALL or state == S.WATER or state == S.WATERSTART:
			hull_drag += 60.0 * vf
		_speed_step(drive, hull_drag, fwd, dt)
		vl += sidef / mass * dt / (1.0 + 0.5 * absf(vf))
		# l'aileron tient la dérive (spin-out retiré à la demande de remi)
		spinout_t = 0.0
		# chute après un saut : planche de travers, l'aileron n'accroche plus, elle dérape sur son élan
		vl *= exp(-(3.0 if (_cr_free and state == S.FALL) else (2.5 + 1.4 * absf(vf)) * fin_k) * dt)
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
	_pump_msg_cd -= dt
	if _in_tap("pomper") and energy.exhausted and (state == S.SAILING or state == S.JIBE):
		# à bout de souffle : plus de pompage tant que l'énergie n'est pas remontée
		if ai == null and _pump_msg_cd <= 0.0:
			_pump_msg_cd = 2.5
			notify.emit("À bout de souffle", "warn")
	elif _in_tap("pomper") and (state == S.SAILING or (state == S.JIBE and jibe_flipped)) and pump_cd <= 0.0 and stamina > 0.05:
		# pompage plus efficace juste sous le seuil de planing : c'est là qu'il fait décoller
		var near := 1.0 - clampf(absf(vf - plane_on) / 2.0, 0.0, 1.0)
		vf += 0.32 * (1.0 - planing * 0.6) * clampf(force_ratio * 2.0 + 0.4, 0.4, 1.2) * energy.pump_k() * sail_pump * (1.0 + 0.5 * near * (1.0 - planing))
		stamina -= 0.035
		energy.pumped()
		pump_cd = 0.38
		pump_anim = 1.0

	# --- Direction ---------------------------------------------------------
	match state:
		S.SAILING:
			var rate := (0.38 + 0.075 * minf(absf(vf), 12.0)) * (1.0 + 0.15 * planing)
			# abattée / lof plus progressifs : la planche s'engage puis tourne
			rate *= 1.0 - 0.35 * _over_k()   # surtoilé : la planche tourne mal
			rate *= _b_turn                   # planche : vague très vive, slalom large
			yaw_rate = lerpf(yaw_rate, steer * side * rate, 1.0 - exp(-1.7 * dt))
		S.JIBE:
			_jibe_steer(dt)
		S.TACK:
			pass   # cap piloté par _tack_update (courbe continue)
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
			fall_t += dt / 0.9
			if _fly_landed:
				_land_t += dt
			# freinage continu (avant : vf coupé de 30-40 % en une image au début de la chute)
			if _fall_slow > 0.0:
				_fall_slow = maxf(_fall_slow - dt, 0.0)
				vf *= exp(-_fall_cut * dt)
				vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf + Vector3(cos(yaw), 0, -sin(yaw)) * vl
			# le fondu ne part qu'une fois la chute lue : le rider a touché l'eau, coulé, la planche s'est posée
			if fall_t >= 1.0 and _fly_landed and _land_t >= (_cr_wait if _cr_on else 1.0) and not _fall_fading:
				# fondu court : le rider réapparaît debout, voile en main et en drapeau
				_fall_fading = true
				if ai == null and main.has_method("fall_fade"):
					main.fall_fade(_fall_restart)
				else:
					_fall_restart()
		S.WATER:
			_water_update(dt)
		S.WATERSTART:
			_waterstart_update(dt, t)

	# --- Saut ----------------------------------------------------------------
	# foil : Espace tenu = voler plus haut (hauteur visée), et le relâcher fait sauter (jauge
	# d'appel comme en windsurf) ; remi 18 déc. : saut en windfoil remis
	if state == S.SAILING:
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
			# foil (remi 19 déc. : « j'arrive pas à sauter ») : relâcher Espace saute TOUJOURS en vol,
			# quelle que soit la durée de l'appui (avant, seul un appui < 0,25 s sautait)
			if vf > 3.0 and (not foil or foil_fly > 0.5):
				var face := maxf((_last_ws.y * -sin(yaw) + _last_ws.z * -cos(yaw)) * vf, 0.0)
				var perfect := jump_charge >= JUMP_SWEET
				var pw := jump_charge * (1.3 if perfect else 1.0)
				if foil:
					pw = 0.7 + 0.3 * minf(jump_charge, 1.0)
				# un saut de windsurf part surtout en hauteur : forte impulsion verticale
				# (18 déc. remi : trop arcade, on s'envolait) impulsion réduite : ~1 m à 1,5 m en
				# plat, plus haut seulement sur une rampe de vague
				var jv := maxf(vy, 0.0) + 0.9 + 2.2 * pw * clampf(vf / 10.0, 0.35, 1.1) + face * 0.4
				# vent fort : la voile arrache, on monte plus haut (boost réduit de moitié, petit vent inchangé)
				_jump_wk = smoothstep(7.5, 16.0, true_wind.length())
				jv += _jump_wk * (0.35 + 1.1 * pw * clampf(vf / 12.0, 0.4, 1.2) + face * 0.3)
				if foil:
					jv *= 1.7
				# écart entre planches resserré : la vague saute toujours le plus haut
				vy = minf(jv * jump_pop * pow(_b_jump, 0.75) * energy.jump_k(), JUMP_VY_MAX)
				var foil_h := maxf(pos.y - water_h, 0.0) if (foil and foil_fly > 0.5) else 0.0
				_take_off()
				_foil_air_h = clampf(foil_h, 0.0, Gear.FOIL_MAST * 0.9)
				air_grav = JUMP_GRAV
				_air_drift *= 0.7   # vol plus long : même dérive totale qu'avant à la réception
				if perfect:
					notify.emit("Appel parfait !", "good")
					sound.emit("pump")
			jump_charge = 0.0
	else:
		jump_charge = 0.0

	# --- Hauteur, vagues, sol ------------------------------------------------
	var p_prev := pos
	pos += (vh + _land_dv) * dt
	_land_dv *= exp(-7.0 * dt)
	var ws: Vector4 = main.waves.sample(pos.x, pos.z, t)
	_last_ws = ws
	# tremplin de l'épave (Bretagne) : la lèvre franchie lance toujours la planche
	if state == S.SAILING and Terrain.is_bretagne():
		var kick: float = Terrain.PG_BRETAGNE.tremplin(Vector2(p_prev.x, p_prev.z), Vector2(pos.x, pos.z), dt)
		if kick > 0.0 and pos.y > 1.0:
			vy = maxf(vy, kick)
			_take_off()
	water_h = ws.x
	# vitesse verticale de la surface : bornée, et nulle si la surface a sauté d'un coup (changement
	# de météo/houle, téléportation) : un saut de surface de 1 m en un pas valait 40+ m/s de catapulte
	var surf_dh := ws.x - _prev_surface
	var surf_vy := clampf(surf_dh / maxf(dt, 0.001), -7.0, 7.0) if absf(surf_dh) < 0.6 else 0.0
	_prev_surface = ws.x
	# carène : un peu enfoncée à l'arrêt, au ras de l'eau au planing (plus de planche noyée)
	# petite planche (volume < poids) : bien enfoncée à l'arrêt, remonte en accélérant
	var ride := water_h - (0.012 + 0.07 * _b_sink) * (1.0 - planing)
	if state == S.AIR:
		# la voile porte un peu tant qu'il y a du vent, mais plus quand le matériel tourne
		# (nez levé ou plongé, flip) : la poussée n'est plus dans le bon sens
		var lift_k := clampf(cos(wrapf(pitch, -PI, PI)) * 1.2, 0.0, 1.0)
		var lift := (clampf(0.07 * sheet * force_ratio, 0.0, 0.07) + 0.04 * _jump_wk * clampf(sheet, 0.3, 1.0) * clampf(1.0 - air_time / 1.8, 0.0, 1.0)) * lift_k
		vy -= G * air_grav * (1.0 - lift) * dt
		if air_grav > 1.0 and vy > 0.0:
			var vf_up := vf
			vf *= exp(-JUMP_FWD_DRAG * dt)
			_pop_vf += vf_up - vf
		# sauts_c : vecteurs en vol = gravite + portance de la voile (selon le vent relatif, l'angle
		# de la voile / du materiel et le drap) + trainee verticale. Effet croissant avec le vent :
		# ~15 nds saut normal, 30+ nds grands sauts planes. Inertie : la portance monte en 0,7 s,
		# faiblit apres 3,5 s et s'efface avec la hauteur (pas d'envol sans fin), vy et vf bornees.
		var kn_air := true_wind.length() * 1.944
		var c_wind := pow(smoothstep(12.0, 32.0, kn_air), 1.4) * jump_wind_lift
		if c_wind > 0.001:
			var h_up := pos.y - air_start_y
			var ramp_l := smoothstep(0.15, 0.8, air_time) * (1.0 - smoothstep(1.8, 3.2, air_time)) * (1.0 - smoothstep(2.5, 5.5, h_up)) * (1.0 - smoothstep(AIR_LIFT_DIST.x, AIR_LIFT_DIST.y, Vector2(pos.x - _air_p0.x, pos.z - _air_p0.z).length()))
			var rel_k := clampf((true_wind.length() - 0.4 * vh.length()) / maxf(true_wind.length(), 0.1), 0.0, 1.0)
			var up_a := jump_sail_lift * c_wind * 1.15 * G * ramp_l * (0.6 + 0.4 * rel_k) * clampf(sheet, 0.0, 1.0) * lift_k
			vy += up_a * dt
			# trainee verticale : borne la vitesse (plus on monte vite, plus elle freine)
			vy -= 0.045 * vy * absf(vy) * (1.0 if vy > 0.0 else 0.4) * dt
			vy = minf(vy, AIR_LIFT_VY_MAX)
			# le vent pousse aussi vers l'avant tant que la portance agit (borne en vitesse)
			if vf < minf(true_wind.length() * 1.1, AIR_LIFT_VF_MAX):
				vf += minf(1.8 * c_wind * ramp_l, 3.0) * dt
			# la voile se decharge en vol : vent relatif qui ne pousse plus, trainee avant qui croit
			# avec la duree, vitesse ramenee sous le plafond, gravite renforcee apres 2,5 s
			# (remi 23 dec. : 100 m en l'air sans retomber ; le vol finit toujours en ~2-3 s)
			vf *= exp(-0.28 * smoothstep(1.5, 4.0, air_time) * c_wind * dt)
			if c_wind > 0.3:
				vf = move_toward(vf, minf(vf, AIR_LIFT_VF_MAX), 8.0 * dt)
			vy -= G * 0.5 * smoothstep(2.5, 4.5, air_time) * c_wind * dt
		pos.y += vy * dt
		air_time += dt
		max_height = maxf(max_height, pos.y - water_h)
		# sauts_b : la voile (traînée) travaille avec le vent RELATIF. Au portant le vent continue de
		# pousser : la vitesse tend vers celle du vent au lieu de fondre ; au travers et au près la
		# voile freine comme avant (frein plafonné à 0,5 vf/s) et pousse un peu sous le vent.
		var rel_w := true_wind - vh
		var rel_fw := rel_w.dot(fwd)
		var rel_lw := rel_w.dot(right)
		_air_rel_f = rel_fw
		var sk_air := 0.6 * clampf(0.3 + 0.7 * sheet, 0.3, 1.0) * clampf(sail_weight, 0.8, 1.3)
		vf += clampf(sk_air * rel_fw, -0.5 * maxf(vf, 0.0), 5.0) * dt
		vl += sk_air * 0.4 * rel_lw * dt
		vf *= exp(-0.1 * dt)
		vl *= exp(-0.9 * dt)
		# la voile n'est jamais stable en l'air : rafales qui portent ou lâchent par à-coups, la
		# trajectoire n'est plus une parabole parfaite
		var gust_a := (0.9 * sin(air_time * 2.1 + _air_drift.y * 5.0) + 0.5 * sin(air_time * 5.3 + _air_drift.x * 4.0)) * clampf(true_wind.length() / 12.0, 0.0, 1.0) * clampf(sheet, 0.2, 1.0)
		vy += gust_a * dt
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
		air_pitch_rate = lerpf(air_pitch_rate, ud * 5.6 / sqrt(sail_weight) * energy.air_k(), 1.0 - exp(-2.2 * dt))
		pitch += air_pitch_rate * dt
		air_rot += air_pitch_rate * dt
		# en l'air on part toujours vers l'arrière : buste reculé, voile bordée en arrière
		air_back = lerpf(air_back, 0.65 + 0.35 * maxf(ud, 0.0), 1.0 - exp(-6.0 * dt))
		# flèches gauche / droite : hélico, la planche tourne à plat sous la voile
		air_spin_rate = lerpf(air_spin_rate, lr * 4.2 / sqrt(sail_weight) * energy.air_k(), 1.0 - exp(-1.8 * dt))
		air_spin += air_spin_rate * dt
		# touches lâchées : la planche se recale d'elle-même vers une réception propre
		# (tour complet le plus proche, nez à peine levé), pour que re-atterrir reste facile
		# en vol, le matériel n'est plus stable : il pique ou cabre et tourne de lui-même
		# (rafale dans la voile, appel de travers). Les flèches servent soit à lancer une
		# figure, soit à rééquilibrer ; le rappel automatique ne fait plus qu'aider un peu.
		var wob := sin(air_time * 4.3 + _air_drift.x * 3.0) * 0.35
		pitch += (_air_drift.x + wob * absf(_air_drift.x)) * dt
		# vent dans le nez : la voile pousse le haut vers l'arrière, le nez se lève ; vent dans le dos, il pique
		pitch += clampf(-_air_rel_f / 10.0, -1.0, 1.0) * 0.14 * dt
		air_spin += _air_drift.y * dt
		if absf(ud) < 0.1:
			var surf := atan(_last_ws.y * -sin(yaw) + _last_ws.z * -cos(yaw))
			# nez levé franchement à la montée, encore un peu à la descente (réception sur l'arrière)
			# le nez monte (remi 26 déc., photos), d'autant plus que le saut est haut, et redescend avant l'eau
			var h_a := maxf(pos.y - water_h, 0.0)
			var big := smoothstep(0.5, 3.0, maxf(max_height, h_a + maxf(vy, 0.0) * maxf(vy, 0.0) / (2.0 * G)))
			var up_t := lerpf(0.42, 0.75, big) if vy > 0.0 else lerpf(0.16, 0.45, big * smoothstep(0.8, 2.0, h_a))
			var tgt := surf + up_t + roundf((pitch - surf) / TAU) * TAU
			pitch = lerpf(pitch, tgt, 1.0 - exp(-(lerpf(1.6, 2.6, big) if vy > 0.0 else 0.8 + 2.0 * (1.0 - smoothstep(0.8, 2.0, h_a)) * big) * dt))
			# inertie (sauts_a) : un flip lancé continue, seul l'air le ralentit
			air_pitch_rate = lerpf(air_pitch_rate, 0.0, 1.0 - exp(-1.1 * dt))
		if absf(lr) < 0.1:
			# inertie (sauts_a) : un hélico lancé continue de tourner (seul l'air le freine) ;
			# le recalage vers un tour entier n'agit que sur une rotation presque éteinte
			var calm := 1.0 - smoothstep(0.8, 2.2, absf(air_spin_rate))
			air_spin = lerpf(air_spin, roundf(air_spin / TAU) * TAU, 1.0 - exp(-0.6 * calm * dt))
			air_spin_rate = lerpf(air_spin_rate, 0.0, 1.0 - exp(-0.7 * dt))
		# table top : la planche se couche sur le côté, sous la voile
		roll = lerpf(roll, side * deg_to_rad(clampf(float(Settings.qv("tt_deg", 60.0)), 20.0, 130.0)) * _tt, 1.0 - exp(-(5.0 if _tt > 0.01 else 2.0) * dt))
		# la planche pend sous le rider : balancement lent qui s'éteint en approchant de l'eau
		var ar_t := 0.085 * sin(air_time * 3.4 + _air_drift.y * 3.0) * smoothstep(0.08, 0.4, air_time) * smoothstep(0.1, 0.6, maxf(pos.y - water_h, 0.0))
		_air_roll = lerpf(_air_roll, ar_t, 1.0 - exp(-7.0 * dt))
		# voile dans l'eau pendant une figure : au-delà d'un bout de voile, elle accroche et
		# casse le mouvement (chute) ; si seule une petite part touche, juste de l'écume
		_sail_splash_cd -= dt
		# tolérance : seule une voile franchement plongée (35 cm sous la surface) accroche
		var wets := _sail_wet2(t, 0.0, 0.35)
		var wet: Vector3 = wets[0]
		var wet_deep: Vector3 = wets[1]
		# jamais au décollage ni en montée (sur la face d'une vague, le bas de voile frôle l'eau)
		if wet_deep.x > 0.3 and air_time > 0.6 and vy < 0.0:
			_fall("catapult", "Voile dans l'eau")
		elif wet.x > 0.02 and _sail_splash_cd <= 0.0:
			_sail_splash_cd = 0.35
			_splash_at(Vector3(wet.y, 0.0, wet.z), clampf(wet.x * 4.0, 0.2, 0.6))
		# STORM : une lame peut rattraper la planche par-dessous alors qu'elle monte encore
		elif pos.y <= ride + _foil_air_h and (vy < 0.0 or (main.waves.rage > 0.0 and air_time > 0.15 and pos.y < ride - 0.15)):
			var vh_in := vh
			_land(ws)
			# la réception change la vitesse en un seul pas (freinage de travers, demi-tour) : l'écart
			# s'éteint en ~0,3 s à l'écran au lieu d'un arrêt net
			_land_dv = vh_in + _land_dv - vh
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
		_ride_sv = clampf((_ride_s - ride_p) / maxf(dt, 0.001), -7.0, 7.0)
		# lissage seulement en vitesse : à l'arrêt la planche suit chaque vague (elle flotte)
		var sm_k := 0.75 * smoothstep(3.0, 8.0, vh.length())
		var rt := lerpf(ride, _ride_s, sm_k)
		# 12 déc. (remi : planche à moitié sous l'eau dans les vagues) : le lissage ne laisse
		# jamais la cible plus de 3 cm sous la vraie surface quand l'eau monte
		rt = maxf(rt, ride - 0.03)
		var sv := clampf(lerpf(surf_vy, _ride_sv, sm_k), -6.0, 6.0)
		_dunk_step(dt)
		var ride_d := ride - _dunk
		var sink_v := _dunk_v if _dunk > 0.0 else 0.0
		rt -= _dunk
		sv -= sink_v
		if foil and (state == S.SAILING or state == S.JIBE or state == S.TACK):
			_foil_vertical(dt, rt, sv)
		else:
			# le ressort vise RIDE_UP au-dessus de ride : avec le poids, l'équilibre tombe ~1 cm au-dessus
			if pos.y < rt + RIDE_UP:
				# +3 cm : compense le poids avec ce ressort plus souple (équilibre inchangé)
				vy += ((rt + RIDE_UP + 0.03 - pos.y) * 110.0 - (vy - sv) * 20.0) * dt
			else:
				var above := pos.y - (ride_d + RIDE_UP)
				vy -= (above * 38.0 + maxf(vy - sv, 0.0) * 3.5) * dt
			vy -= G * dt
			pos.y += vy * dt
			# décollage naturel : la planche monte vite et la surface se dérobe sous elle (crête
			# passée), à bonne vitesse ; ou elle est déjà bien au-dessus de l'eau en montant
			# (seuils relevés : seule une vraie rampe lance la planche, plus de petits sauts sur le clapot)
			# planche de slalom : le nez vole, elle quitte l'eau sur moins ; freeride : collée à l'eau
			var ramp := vy > 2.3 / _b_lift and vy - surf_vy > 1.7 / _b_lift and vh.length() > 6.0 and pos.y > ride + RIDE_UP + 0.05 / _b_lift
			if state == S.SAILING and vague_k < 0.5 and (ramp or (pos.y > ride + 0.6 and vy > 2.8)):
				_take_off()
		# la carène reste à la surface : au plus 10 cm sous l'eau (avant 40 cm), plus l'enfoncement
		if pos.y < ride_d - 0.1:
			pos.y = ride_d - 0.1
			vy = maxf(vy, surf_vy - sink_v)

	# foil en vol : la planche est haute mais l'aile et le mât sont dans l'eau
	on_water = state != S.AIR and (pos.y < water_h + 0.3 or (foil and foil_depth > 0.0))
	_ground(dt)
	if ai == null:
		_wind_farm_check()
	_bounds(dt)
	_coast_watch(dt)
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

## Barre du joueur, lissée (windsurf, windfoil et wingfoil).
func _steer_step(dt: float) -> void:
	var ab_in := _in_str("abattre")
	if _jb_mute:
		# remi : sortie de jibe sans coup de barre. L'appui « abattre » du jibe, encore tenu,
		# ferait repartir vers le vent arrière : ignoré jusqu'au relâché (ou 1,5 s)
		_jb_mute_t += dt
		if ab_in < 0.1 or _jb_mute_t > 1.5 or state != S.SAILING:
			_jb_mute = false
		else:
			ab_in = 0.0
	var steer_in := ab_in - _in_str("lofer")
	# commandes en flèches : gauche/droite tournent la planche à l'écran, quel que soit le bord
	var pd := pad_dev()
	steer_in += (Pad.steer(pd) if pd >= 0 else _in_str("gauche") - _in_str("droite")) * side
	steer_in = clampf(steer_in, -1.0, 1.0)
	# inertie : le pied et le mât s'engagent progressivement (~0,35 s), pas de coup de volant
	steer = move_toward(steer, steer_in, dt * (2.8 if absf(steer_in) > absf(steer) else 4.0))

## Vitesse de la planche (windsurf, windfoil et wingfoil) : poussée moins traînée, erre du jibe,
## relances, rafales et pente des vagues.
func _speed_step(drive: float, hull_drag: float, fwd: Vector3, dt: float) -> void:
	var acc := (drive - hull_drag) / mass
	# remi (16 déc.) : en sortie de jibe carvé la planche garde son erre : la physique du
	# grand largue (vitesse d'équilibre plus basse) ne freine que doucement
	if _jb_kind != JK_SLOW and (state == S.JIBE or _jb_carry_t > 0.0):
		acc = maxf(acc, -JB_CARRY_DEC)
	_jb_carry_t = maxf(_jb_carry_t - dt, 0.0)
	if (state == S.JIBE or state == S.SAILING) and _jb_fill < 1.0:
		# jibe planant / racing : la planche file sur son erre avec une perte continue ;
		# quand la voile se remplit sur le nouveau bord, la physique reprend en fondu
		var acc_j := -maxf(vf, 0.0) * (_jb_loss() if state == S.JIBE else 0.03) + _jb_kick_acc()
		acc = lerpf(acc_j, acc, _jb_fill)
	if state == S.JIBE and _jb_kind != JK_SLOW:
		# le serrage de la courbe freine aussi une fois la voile remplie
		acc -= maxf(vf, 0.0) * _jb_loss() * _jb_fill
	# en jibe (et juste après) l'accélération est lissée : changement de côté de la voile,
	# flip, fin du pilotage... aucun à-coup de vitesse
	_acc_f = 1.0 if state == S.JIBE else move_toward(_acc_f, 0.0, dt * 1.5)
	_acc_s = lerpf(_acc_s, acc, 1.0 - exp(-7.0 * dt))
	if _acc_f > 0.0:
		acc = lerpf(acc, _acc_s, _acc_f)
	vf += acc * dt
	if state == S.JIBE:
		var fill_t := 1.0 if _jb_kind == JK_SLOW else (smoothstep(0.6, 0.0, flip_anim) if jibe_flipped else 0.0)
		_jb_fill = move_toward(_jb_fill, fill_t, dt * 1.6) if fill_t > _jb_fill else fill_t
	else:
		_jb_fill = move_toward(_jb_fill, 1.0, dt * 1.6)
	_jb_kick_t = maxf(_jb_kick_t - dt, 0.0)
	if _plane_kick > 0.0:
		vf += 2.2 * _plane_kick * dt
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
	# rafale visible : poussée franche tant qu'on est dedans, bordé, sur un bord qui avance
	if patch > 0.01 and state == S.SAILING and sheet > 0.25 and absf(twa) > 0.75:
		vf += PATCH_PUSH * patch * lerpf(0.45, 1.0, planing) * clampf(sheet * 1.3, 0.0, 1.0) * dt
	_patch_feedback(dt)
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
		# planche de vague : file sur la face, freine peu en remontant
		if slope_f > 0.0:
			vf -= G * slope_f * wk * lerpf(0.4, 0.22, planing) / sqrt(_b_wave) * dt
		else:
			vf -= G * slope_f * (wk * 1.9 + 0.1) * _b_wave * dt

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
	if state == S.JIBE:
		# E pendant le jibe : on flippe la voile (racing : tout le jeu est dans le timing)
		if not jibe_flipped and jibe_phi >= (-0.45 if _jb_kind != JK_RACE else -0.5):
			_jibe_flip()
		return
	if state == S.SAILING:
		# virement ou empannage : au près on vire, au portant on empanne ; entre les deux
		# (travers, 70 à 115°), c'est le sens où l'on tourne qui décide (abattre = empannage)
		if _wants_tack():
			state = S.TACK
			man_t = 0.0
			tack_from = yaw
			var new_twa := -signf(twa) * deg_to_rad(52.0)
			tack_d = new_twa - twa
			# virement lancé loin du près (on lofe depuis le travers ou le portant) : plus long
			_tk_dur = TACK_DUR * clampf(absf(tack_d) / deg_to_rad(110.0), 1.0, 1.5)
			flip_from_side = side
			hooked = false
			_tk_v0 = maxf(vf, 0.0)
		else:
			_jibe_start()

## Sens dans lequel le joueur tourne au moment d'appuyer sur E : +1 abattre, -1 lofer, 0 rien.
## Touches lues directement (le barreur lissé met ~0,35 s à suivre : un appui flèche + E
## simultané passait sous le seuil et l'angle décidait à la place du joueur).
func turn_intent() -> float:
	var s_in := _in_str("abattre") - _in_str("lofer") + (_in_str("gauche") - _in_str("droite")) * side
	if absf(s_in) > 0.25:
		return signf(s_in)
	if absf(steer) > 0.2:
		return signf(steer)
	return 0.0

## Ce que fera la touche de manœuvre. Règle de remi (14 déc.) : on suit le sens où le joueur
## tourne, à tout angle : en abattant, E empanne toujours ; en lofant, E vire toujours.
## Sans direction : au près on vire, au portant on jibe (choquer / border départagent au travers).
## Passé le vent arrière (voile encore du côté d'avant) : toujours le jibe.
func _wants_tack() -> bool:
	if _by_lee():
		return false
	# remi 22 déc. : le virement (E) n'est possible qu'à moins de TACK_MAX_TWA du vent, sinon c'est un jibe
	# (joueur seulement ; l'IA garde sa règle)
	if ai == null and absf(twa) >= TACK_MAX_TWA:
		return false
	var ti := turn_intent()
	if ti != 0.0 and ai == null:
		return ti < 0.0
	if absf(twa) >= JW_OPEN:
		return false
	if _in_str("deborder") > 0.3:
		return false
	# gâchette directe : elle est toujours tirée, elle ne dit rien de la manœuvre voulue
	if not PadSheet.active(self) and _in_str("border") > 0.3:
		return true
	var a_twa := absf(twa)
	var want_tack := a_twa < deg_to_rad(95.0)
	if a_twa > deg_to_rad(70.0) and a_twa < deg_to_rad(115.0) and ti != 0.0:
		want_tack = ti < 0.0
	return want_tack

## Dépassé le vent arrière en abattant : la voile est encore du côté d'avant (by the lee).
func _by_lee() -> bool:
	return state == S.SAILING and signf(twa) != side and absf(twa) > deg_to_rad(150.0)

## Délai avant la chute « voile à contre » : prolongé dans la fenêtre de jibe.
func _back_limit() -> float:
	return JW_GRACE if _by_lee() else BACK_FALL

## Fenêtre de jibe pour le HUD : {open, pos 0..1 (curseur), a (début de fenêtre), late (0..1)}.
## pos : 0 à 120° de TWA, ~0,7 au vent arrière, 1 = chute (fin du délai après le vent arrière).
func jibe_gauge() -> Dictionary:
	if state != S.SAILING:
		return {}
	var at := absf(twa)
	var lee := _by_lee()
	if at < JW_FROM and not lee:
		return {}
	var a0 := (JW_OPEN - JW_FROM) / (PI - JW_FROM) * 0.7
	var u := 0.0
	var late := 0.0
	if lee:
		late = clampf(back_t / JW_GRACE, 0.0, 1.0)
		u = 0.7 + 0.3 * late
	else:
		u = (at - JW_FROM) / (PI - JW_FROM) * 0.7
	return {"open": at >= JW_OPEN or lee, "pos": clampf(u, 0.0, 1.0), "a": a0, "late": late}

## Temps restant pour valider l'empannage (-1 si la fenêtre n'est pas ouverte).
func jibe_window() -> float:
	return _jibe_win if state == S.JIBE and not jibe_flipped else -1.0

# --- Sensations du jibe (remi 26 déc. : « l'impression de faire un vrai jibe ») ---------------
# Joueur seulement. Trois moments qu'on sent en vrai :
# 1. l'appui sur le rail dans la courbe : grondement continu dans la manette, d'autant plus fort
#    que la planche est couchée et va vite ;
# 2. la voile qui s'allège au passage : plus rien dans les mains (le grondement se coupe) ;
# 3. la voile qui se regonfle sur le nouveau bord : coup sec dans la manette, petite secousse de
#    caméra, et le champ qui s'ouvre si la planche plane encore (la relance).
const JF_REFILL_AT := 0.35       # part du passage restante quand la voile se regonfle
const JF_REFILL := [0.4, 0.8, 1.0]   # force du regonflement : lent, planant, racing
var _jf_cd := 0.0

func _jibe_feel(dt: float, flip_was: float) -> void:
	if ai != null:
		return
	_jf_cd -= dt
	if state == S.JIBE and _jb_kind != JK_SLOW and flip_anim <= 0.0 and not jibe_flipped and on_water and _jf_cd <= 0.0:
		var load := clampf(absf(roll) / 0.8, 0.0, 1.0) * planing * clampf(vf / 9.0, 0.0, 1.0)
		if load > 0.08:
			_jf_cd = 0.08
			haptics.carve(load)
	if jibe_flipped and flip_was > JF_REFILL_AT and flip_anim <= JF_REFILL_AT and (state == S.JIBE or state == S.SAILING):
		var k: float = float(JF_REFILL[_jb_kind]) * lerpf(0.6, 1.0, planing)
		_vib(0.35 * k, 0.6 * k, 0.18 + 0.08 * k)
		feel.emit(0.4 * k)
		if planing > 0.4:
			surge.emit(0.45 * k * planing)

## La voile passe devant le rider : elle pivote autour du mât, wishbone par-dessus le nez.
func _jibe_flip() -> void:
	jibe_flipped = true
	flip_from_side = side
	side = -jibe_side
	# remi : seule manœuvre animée, la voile passe devant le rider en tournant autour du mât
	# lent : elle tourne posément par l'avant ; racing : flip sec, elle claque de l'autre côté
	# remi 23 déc. : la voile passait trop vite de l'autre côté. Durée = 1 / taux : lent 2,0 s, carve 1,4 s, racing 1,0 s
	_flip_rate = float(JB_FLIP_RATE[_jb_kind]) * JibeTune.flip_rate_mult(_jt_flip)
	flip_anim = 1.0
	_jibe_armed = false
	_jibe_win = -1.0
	sound.emit("flip")
	if _jb_kind == JK_RACE:
		# qualité du flip : pile dans la zone = 1 ; trop tôt la voile se met à contre (freine),
		# trop tard elle traîne et la planche sort du planing
		var q := _flip_quality(jibe_phi)
		if jibe_phi < JB_FLIP_C:
			# voile à contre : elle freine franchement, mais en douceur (enveloppe ~0,5 s)
			_jb_kick = -5.0 * (1.0 - q)
			_jb_kick_t = JB_KICK_T
		_jb_flip_q = q
		if q >= 0.8:
			# flip parfait : la voile se remplit d'un coup, la planche est relancée
			_jb_kick = 3.2 * q * JibeTune.kick_mult(_jt_rig)
			_jb_kick_t = JB_KICK_T
			feel.emit(0.45)
			_vib(0.3, 0.55, 0.2)
		elif ai == null:
			notify.emit("Flip trop tôt" if jibe_phi < JB_FLIP_LO else "Flip trop tard", "warn")

## Waterstart simplifié : 1) la voile se dégage toute seule et passe au vent, côté rider
## (Espace accélère), la planche s'oriente d'elle-même en travers du vent (Z / S aident) ;
## 2) maintenir D (border) : la voile tire le rider hors de l'eau, équilibre très tolérant ;
## 3) en haut, Espace pour un waterstart parfait (sinon il remonte tout seul).
var _fall_fading := false
var _land_t := 0.0      # temps écoulé depuis que le rider a touché l'eau (chute)
var _fall_slow := 0.0   # durée restante du freinage progressif de la planche en début de chute
var _fall_cut := 0.0    # taux de ce freinage (1/s)

## Après une chute (à couvert du fondu) : rider dans l'eau en position de waterstart,
## planche en travers du vent, voile déjà dégagée et à plat de son côté.
func _fall_reset() -> void:
	_loop_k = 0.0
	_land_soft = 0.0
	_sink = 0.0
	_fall_fading = false
	_tumble_reset()
	_land_dv = Vector3.ZERO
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
	_foil_reset()
	pos.y = main.waves.sample(pos.x, pos.z, main.time_s).x
	rig_clear = 1.0
	_rig_tilt = 1.57

## Après une chute (remi 25 déc.) : plus de relevage, on réapparaît arrêté, debout sur la planche en
## travers du vent, voile en main et en drapeau (choquée, sans puissance). Border fait repartir.
## _fall_reset seul (rider à l'eau) ne sert plus qu'à la leçon de waterstart du tutoriel.
func _fall_restart() -> void:
	if state != S.FALL:
		_fall_reset()
		return
	_fall_reset()
	if dbg_autoup:
		dbg_up()
		return
	state = S.SAILING
	sheet = 0.0
	lean = 0.0
	planing = 0.0
	in_straps = 0.0
	hooked = false
	yaw_rate = 0.0
	steer = 0.0
	brake_k = 0.0
	flip_anim = 0.0
	_seat = 0.0
	_ws_sa = 0.0
	_flat_k = 0.0
	rig_clear = 0.0
	stamina = maxf(stamina, 0.5)
	# gréement déjà en place quand l'image revient : mât droit, wishbone ouvert sous le vent
	_rig_tilt = deg_to_rad(float(Tuning.sail_of()["tilt_base"]))
	sheet_angle = 1.75
	_sa_vis = sheet_angle
	_rake_off = 0.0
	_rake_v = 0.0
	_rake_st = state
	_lean_off = 0.0
	_lean_off_v = 0.0
	_lz_side = 0.0
	_man_k = 0.0
	_rig_snap = true
	_prev_surface = pos.y
	_ride_s = pos.y
	_ride_sv = 0.0
	rider.set_fall("", 0.0)
	if rider.has_method("snap_pose"):
		rider.snap_pose()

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
			notify.emit("Attendez une risée", "warn")
		_hint_cd = 3.5
	if rdy and ws_pull >= 80.0 and _in_held("border"):
		state = S.WATERSTART
		man_t = 0.0
		ws_bal = 0.0
		_ws_push = -1.0
	if man_t > 40.0:
		died.emit("Trop longtemps à l'eau")

## Waterstart : Border maintenu, la voile tire le rider hors de l'eau (rien d'autre à faire).
func _waterstart_update(dt: float, _t: float) -> void:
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
	# remi 12 déc. : une seule touche (Border maintenu), plus d'équilibre ni de poussée
	# à faire ; le rider sort de l'eau tout seul et repart
	ws_bal = lerpf(ws_bal, 0.0, 1.0 - exp(-2.0 * dt))
	man_t += dt
	vf = lerpf(vf, _ws_exit_v() * 0.85 * pow(_ws_k(), 1.2), 1.0 - exp(-2.5 * dt))
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	if man_t >= dur:
		sound.emit("pump")
		_ws_success(false)

## Choc contre un obstacle flottant (barge) : la planche s'arrête net, catapulte.
# --- Mort sur impact violent (remi 18 déc.) -----------------------------------
## Choc normal (m/s) à partir duquel le joueur ne se relève pas : 20 nds dans un rocher, une balise,
## une éolienne, un autre planchiste (remi 26 déc. : 20 nds au lieu de 25).
const DEATH_IMPACT := 10.28
const HELMET_K := 0.78      # le casque encaisse : l'impact compte 22 % de moins
const VEST_K := 0.85        # le gilet impact : 15 % de moins
const DEATH_FINS_MIN := 1500
const DEATH_FINS_PCT := 0.35
const FALL_FINS := 50        # FINS perdus à chaque chute ordinaire (une figure simple en rapporte 150)
var _dead := false
var death_ms := 0.0           # vitesse du choc mortel (écran de mort)

## Vrai si ce choc tue le joueur : chute en catapulte, perte de FINS (réduite par le casque et
## le gilet) et signal killed (main.gd : écran de mort puis retour au menu principal).
func _lethal(impact: float, msg: String) -> bool:
	if ai != null or _dead or dbg_easy or main == null or scripted != null:
		return false
	var sp = main.get("split")
	if sp != null and sp.active:
		return false
	var tu = main.get("tuto")
	if tu != null and tu.active:
		return false
	if state == S.FALL or state == S.WATER or state == S.WATERSTART:
		return false
	var lk: Dictionary = RiderLook.player_look()
	const ShopD := preload("res://scripts/core/shop.gd")
	var helmet := bool(lk.get("helmet", false)) and ShopD.owned("acc_helmet")   # casque et gilet : SURF SHOP
	var vest := bool(lk.get("vest", false)) and ShopD.owned("acc_vest")
	var eff := impact * (HELMET_K if helmet else 1.0) * (VEST_K if vest else 1.0)
	if eff < DEATH_IMPACT:
		return false
	_dead = true
	death_ms = impact
	var lost := maxi(DEATH_FINS_MIN, roundi(float(Wallet.get_balance()) * DEATH_FINS_PCT))
	if helmet:
		lost = roundi(lost * 0.75)
	if vest:
		lost = roundi(lost * 0.75)
	lost = Wallet.lose(roundi(lost / 10.0) * 10)
	_fall("catapult", msg)
	killed.emit(msg, lost, (1 if helmet else 0) + (2 if vest else 0))
	return true

## Chute ordinaire du joueur : petite perte de FINS, jamais sous 0. Rien pendant un tutoriel, en écran
## partagé (solde non affiché) ni en plus de la perte d'une mort.
func _fall_fee() -> void:
	if ai != null or _dead or main == null or scripted != null:
		return
	var sp = main.get("split")
	if sp != null and sp.active:
		return
	var tu = main.get("tuto")
	if tu != null and tu.active:
		return
	var lost := Wallet.lose(FALL_FINS)
	if lost > 0:
		fell_fins.emit(lost)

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

## Décalage de la voile réglé en mode réglage (radians), selon la part planing de la pose.
## Jibe carvé / racing : la planche gîte fort (35-40°) ; le gréement, enfant de la coque,
## n'en garde qu'une partie, sinon la voile couchée à l'intérieur toucherait l'eau.
func _rig_rc() -> float:
	if _jb_kind == JK_SLOW:
		return 0.0
	return 0.6 * _jb_lean

## Style personnel d'une IA (17 déc., remi : « chaque IA a exactement la même position ») :
## posture du rider et inclinaison du gréement tirées une fois par IA, graine = identifiant.
var ai_sail_off := Vector2.ZERO   # degrés (x au vent, y vers l'arrière), ajouté à la pose de voile
func _ai_style(seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v * 7919 + 13
	# deux tempéraments : « compact » (bas, buste couché, bras fléchis) ou « grand » (haut, bras tendus)
	var tall := r.randf_range(-1.0, 1.0)
	var st := {
		"leg_ext": clampf(tall * 0.05 + r.randfn(0.0, 0.015), -0.08, 0.04),
		"hip_out": r.randf_range(-0.12, 0.14),
		"hip_back": r.randf_range(-0.07, 0.07),
		"torso_lean": r.randf_range(-7.0, 7.0) - tall * 2.0,
		"hip_open": r.randf_range(-6.0, 6.0),
		"arm_ext": clampf(tall * 0.04 + r.randfn(0.0, 0.015), -0.07, 0.03),
		# un tiers des IA tiennent le corps surtout par les jambes (harnais peu sollicité)
		"harness_k": 0.55 + 0.45 * r.randf() if r.randf() < 0.35 else 1.0,
	}
	_ai_st = st
	_ai_sail0 = Vector2(r.randf_range(-3.5, 3.5), r.randf_range(-3.5, 3.5))
	_ai_open0 = r.randf_range(-2.0, 4.0)
	_mood_rng.seed = seed_v * 104729 + 7
	ai_mood_new()
	ai_mood_step(0.0, true)

## Allure du moment d'une IA (1er janv. 2027, remi : « même position de corps, de voile et de direction »).
## Au style fixe ci-dessus s'ajoute une allure qui change toutes les 5 à 12 s, chacune à son rythme.
## Colonnes : les clés de AI_MOOD_KEYS, puis voile au vent, vers l'arrière et ouverte (degrés).
const AI_MOOD_KEYS := ["leg_ext", "hip_out", "hip_back", "torso_lean", "hip_open", "arm_ext", "head_sail"]
const AI_MOODS := [
	[0.0, 0.05, 0.05, 4.0, -4.0, 0.0, 0.0, 2.0, 4.0, -4.0],          # calé dans la rafale, voile fermée
	[0.0, -0.22, -0.10, -24.0, 6.0, -0.04, 0.1, -12.0, -5.0, 9.0],   # redressé, voile droite et ouverte
	[-0.14, -0.05, 0.0, -9.0, 0.0, -0.05, -0.2, -4.0, 1.0, 2.0],     # genoux fléchis, encaisse le clapot
	[-0.03, -0.12, -0.05, -15.0, 10.0, -0.02, 0.45, -7.0, -2.0, 5.0],  # regarde dans sa voile
	[-0.05, -0.10, -0.30, -9.0, -8.0, 0.0, -0.5, -3.0, -8.0, 0.0],   # poids vers l'avant, regarde au vent
]
var ai_loose := 1.0               # ampleur des allures (course : plus serré)
var ai_open := 0.0                # degrés, ouverture de voile ajoutée à l'écran seulement
var _ai_st := {}
var _ai_sail0 := Vector2.ZERO
var _ai_open0 := 0.0
var _mood_rng := RandomNumberGenerator.new()
var _mood := PackedFloat32Array()
var _mood_to := PackedFloat32Array()
var _mood_i := -1
var _mood_t := 0.0

## Tire la prochaine allure, jamais deux fois la même de suite ; kind impose la ligne de AI_MOODS.
func ai_mood_new(kind := -1) -> void:
	if kind < 0:
		kind = _mood_rng.randi_range(0, AI_MOODS.size() - 1)
		if kind == _mood_i:
			kind = (kind + 1) % AI_MOODS.size()
	_mood_i = kind
	_mood_t = _mood_rng.randf_range(5.0, 12.0)
	var k := _mood_rng.randf_range(0.65, 1.1) * ai_loose
	_mood_to.resize(AI_MOODS[kind].size())
	for j in _mood_to.size():
		_mood_to[j] = float(AI_MOODS[kind][j]) * k

## Fait glisser le corps et la voile vers l'allure visée (snap : tout de suite). Aucun calcul de pose ici.
func ai_mood_step(dt: float, snap := false) -> void:
	_mood_t -= dt
	if _mood_t <= 0.0:
		ai_mood_new()
	if snap or _mood.size() != _mood_to.size():
		_mood = _mood_to.duplicate()
	else:
		var a := 1.0 - exp(-1.8 * dt)
		for j in _mood.size():
			_mood[j] = lerpf(_mood[j], _mood_to[j], a)
	var st := _ai_st.duplicate()
	for j in AI_MOOD_KEYS.size():
		st[AI_MOOD_KEYS[j]] = float(st.get(AI_MOOD_KEYS[j], 0.0)) + _mood[j]
	rider.call("set_style", st)
	ai_sail_off = _ai_sail0 + Vector2(_mood[7], _mood[8])
	ai_open = _ai_open0 + _mood[9]

## Petits gestes du joueur quand il navigue droit sans rien demander (vue extérieure seulement). Une main ne
## quitte le wishbone qu'accroché au harnais, en plein planing. La moindre manoeuvre les interrompt.
var idle_gestures := true         # bancs : false
var _pg_cd := 12.0
var _pg_last := ""
func _idle_gesture(dt: float) -> void:
	var r := rider as MeshyRider
	var calm: bool = state == S.SAILING and r.head_calm_base() and pump_anim <= 0.0 and flip_anim <= 0.0 and jump_charge <= 0.0 and vf > 2.5
	if r.gesture_name() != "":
		if not calm or (not r.gesture_name() in MeshyRider.GEST_HOLD and (not hooked or planing < 0.6)):
			r.gesture_stop()
		return
	if not calm or r.head_life() <= 0.0:
		_pg_cd = maxf(_pg_cd, 4.0)
		return
	_pg_cd -= dt
	if _pg_cd > 0.0:
		return
	_pg_cd = _mood_rng.randf_range(14.0, 32.0)
	var can := ["voile", "etire", "derriere"]
	if hooked and planing > 0.95:
		can.append_array(["visage", "harnais"])
	can.erase(_pg_last)
	_pg_last = can[_mood_rng.randi() % can.size()]
	r.gesture(_pg_last, _mood_rng.randf_range(0.95, 1.15))

## Geste « main dans l'eau » : filet de gouttes sous les doigts (adversaires proches seulement).
var _ge_drip := 0.0
func ai_hand_drip(dt: float) -> void:
	_ge_drip -= dt
	if _ge_drip <= 0.0 and lod <= 1 and spray_fx and rider.get("ge_touch") == true and Settings.qv("embruns", true):
		_ge_drip = 0.16
		spray_fx.trickle(hull.to_global(rider.ge_tip), vh)

func _sail_pose_target() -> Vector2:
	var k := planing
	if rider != null and rider.has_method("tune_state"):
		k = (rider.call("tune_state") as Vector2).x
	var d := Tuning.sail_pose_blend(k) + ai_sail_off
	if ai != null and "_ge" in rider:
		d += rider.ge_sail()
	return Vector2(deg_to_rad(d.x), deg_to_rad(d.y))

## Mode réglage, jeu en pause : réapplique tout de suite la position de la voile (et les mains
## du rider qui la tiennent).
## Manœuvre en cours pour les poses par étape du mode réglage, et sa phase 0..1.
func _man_name() -> String:
	match state:
		S.WATER, S.WATERSTART:
			return "ws"
		S.TACK:
			return "tack"
		S.JIBE:
			return "jibe"
	return ""

func _man_phase() -> float:
	match state:
		S.WATERSTART:
			return clampf(_ws_k(), 0.0, 1.0)
		S.TACK:
			return clampf(man_t / _tk_dur, 0.0, 1.0)
		S.JIBE:
			# jibe refait (fil jibe) : avancement réel dans la courbe, du début à la sortie
			return jibe_progress()
	return 0.0

## Keyframes de pose (F4 > KEYFRAMES) : manœuvre suivie et avancement 0..1. Comme _man_name,
## avec en plus le racing jibe et le saut (décollage 0, sommet 0,5, réception 1).
func _kf_name() -> String:
	if state == S.AIR:
		return "jump"
	if state == S.JIBE and _jb_kind == JK_RACE:
		return "jibe_r"
	return _man_name()

func _kf_phase() -> float:
	if state == S.AIR:
		return clampf(0.5 - vy / 12.0, 0.0, 1.0)
	return _man_phase()

## Mode réglage : « figer à cette étape ». Quand la manœuvre du joueur atteint la phase de
## l'étape choisie, le jeu se met en pause et le mode réglage s'ouvre dessus.
var _frz_done := false
var _frz_man := ""
var _frz_t := 0.0
func _tune_freeze_check(dt: float) -> void:
	if main == null or main.get("player") != self or Tuning.freeze_step == "" or bool(main.get("paused")):
		return
	var info: Array = Tuning.step_info(Tuning.freeze_step)
	var m: String = info[0]
	var ph: float = info[1]
	var cur := _kf_name()
	if cur != _frz_man:
		_frz_man = cur
		_frz_done = false
		_frz_t = 0.0
	if cur != m or _frz_done:
		return
	_frz_t += dt
	var hit := false
	if ph <= 0.0:
		# étape de début : on laisse la manœuvre s'installer (0,25 s, 1 s dans l'eau)
		hit = _frz_t >= (1.0 if state == S.WATER else 0.25)
	else:
		# la manœuvre finit à 1 : la dernière étape se fige juste avant
		hit = _kf_phase() >= minf(ph, 0.95)
	if hit and main.has_method("open_tune"):
		_frz_done = true
		main.call("open_tune", false)
		var tm = main.get("tune")
		if tm != null and tm.has_method("_set_profile"):
			tm.call("_set_profile", Tuning.freeze_step)

## Le pied du gréement reste sur le pied de mât, même quand l'amorti du clapot décale le gréement.
func _rig_foot() -> void:
	if rig != null:
		rig.set_foot_shift(rig.transform.basis.inverse() * (mast_foot_pos() - rig.transform.origin))

func tune_refresh_rig() -> void:
	if wing_ctl != null:
		wing_ctl.tune_refresh()
		return
	if rig == null:
		return
	_sp_off = _sail_pose_target() if (state == S.SAILING or state == S.JIBE) else Vector2.ZERO
	rig.transform = Transform3D(Basis(Vector3.RIGHT, -_shk_p - _rig_pc) * Basis(Vector3.BACK, -roll * (0.5 * _tt + _rig_rc()) - _vis_side * (_rig_tilt + _wet_c.x + _rl_pt + _sp_off.x) + _lean_off) * Basis(Vector3.RIGHT, _rl_rake + _sp_off.y), mast_foot_pos() - Vector3(0.0, _shk_y - _iso_off, 0.0))
	# saut compris (26 déc.) : figé en l'air, les curseurs F4 ne bougeaient ni la voile ni les mains
	if state == S.SAILING or state == S.JIBE or state == S.AIR:
		_pose_rider(_vis_side)

## Avant de la voile au pompage : quand la main arrière ouvre, le mât part à peine ;
## au claquement il vient légèrement vers le rider (main avant qui tire aussi), puis revient.
func _pump_front() -> float:
	var pd := _pump_door()
	return -pd if pd < 0.0 else -0.3 * pd

## Claquement du pompage : la voile se referme d'un coup sec (son appuyé, chute qui
## vibre, petit choc caméra pour le joueur).
func _pump_snap_fx() -> void:
	_pump_snap = 1.0
	if main == null or (main.get("player") != self and cam_rig == null):
		sound.emit("sail_flap")
		return
	var sfx: Node = main.get("sfx")
	if sfx != null:
		var app := clampf(app_wind.length() / 10.0, 0.0, 1.0)
		sfx.play("sail_flap", 1.5 + 3.0 * app)
		sfx.play("pump", -3.0)
	var cam: Node = _cam()
	if cam != null and cam.has_method("hull_slap"):
		cam.hull_slap(0.28)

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
## Tronçon du wishbone sous une main (repère du planchiste), voir SailRig.tube_near.
func _tube_local(hand: Vector3) -> PackedVector3Array:
	# 22 déc. : la prise et le rider sont dans le repère de la COQUE (hull), pas dans celui du
	# planchiste : avant, le tracé du tube était décalé de tout le roulis / tangage / pilonnement
	# de la planche, et les mains flottaient autour du wishbone au lieu d'y rester cramponnées
	var pts: PackedVector3Array = rig.tube_near(hull.to_global(hand))
	var inv := hull.global_transform.affine_inverse()
	for i in pts.size():
		pts[i] = inv * pts[i]
	return pts


func dbg_plane() -> void:
	state = S.SAILING
	rider.set_fall("", 0.0)
	rig_clear = 0.0
	planing = 1.0
	in_straps = 1.0
	_step_k = 1.0
	_step_on = true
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

## Vitesse de sortie du waterstart : au travers, bordé, on part directement au planing si le
## vent le permet (remi 12 déc.).
func _ws_exit_v() -> float:
	return clampf(true_wind.length() * 0.62, 3.4, 7.5)

func _ws_success(perfect: bool) -> void:
	state = S.SAILING
	# remi : la voile reste bordée et on part au planing, posture de planing directe
	sheet = maxf(sheet, 0.75)
	lean = 0.85
	_seat = 0.8
	# élan net mais sans téléportation de vitesse : la voile bordée fait le reste
	vf = maxf(vf, minf(_ws_exit_v() * 0.9 + (0.4 if perfect else 0.0), vf + 2.2))
	if vf > 5.5 and not no_plane:
		planing = maxf(planing, 0.8)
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

## Courbe sans à-coup : vitesse et accélération nulles aux deux bouts (pas de coup de volant).
static func _smoother(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * k * (k * (k * 6.0 - 15.0) + 10.0)

func _tack_update(dt: float) -> void:
	# remi : mouvement continu ; la planche pivote face au vent pendant que le rider fait
	# le tour du mât, puis repart sur l'autre bord (elle perd de la vitesse, sans arrêt sec)
	man_t += dt
	var k := clampf(man_t / _tk_dur, 0.0, 1.0)
	var y0 := yaw
	yaw = tack_from + tack_d * _smoother(k)
	yaw_rate = wrapf(yaw - y0, -PI, PI) / maxf(dt, 0.001)
	# la voile change de côté quand on passe le lit du vent (mi-parcours d'un virement normal)
	if k > 0.5 and side == flip_from_side and (signf(twa) != flip_from_side or k > 0.85):
		side = -flip_from_side
		sound.emit("sail_flap")
	# perte de vitesse nette : la planche s'arrête presque face au vent, puis la voile se
	# remplit et elle repart (le jibe garde sa vitesse, le virement la paie)
	vf = _tk_v0 * lerpf(lerpf(1.0, TACK_V_MID, smoothstep(0.0, 0.55, k)), TACK_V_OUT, smoothstep(0.55, 1.0, k))
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	if k >= 1.0:
		state = S.SAILING
		yaw_rate = 0.0
		sheet = 0.45
		score += 50
		notify.emit("Virement réussi", "good")

const TACK_HAND_MIN := 0.09   # jamais plus près de la tête : la main ne monte pas sur la poignée
const TACK_HAND_GAP := 0.11   # la 2e main se pose derrière la 1re sur le nouveau bras
const TACK_HAND_LAND := 0.11  # la 1re main se pose là sur le nouveau bras (part de la longueur)
const TACK_HAND := 0.07       # virement : mains de chaque côté du mât (part de la longueur du wishbone)

## Point du pont où poser le pied.
func _tk_deck(x: float, z: float) -> Vector3:
	return Vector3(x, Gear.deck_y(x, z) + Gear.PAD_H + MeshyRider.SOLE_GAP, z)

## Valeur continue par jalons [k, valeur].
static func _tk_val(k: float, keys: Array) -> float:
	for i in range(1, keys.size()):
		if k <= float(keys[i][0]):
			return lerpf(keys[i - 1][1], keys[i][1], smoothstep(float(keys[i - 1][0]), float(keys[i][0]), k))
	return keys[-1][1]

## Main qui change de côté du wishbone (remi 26 déc. soir : les mains se croisent, aucune ne glisse
## sur la poignée de tête) : elle lâche le tube en a, passe en l'air par-dessus la tête du wishbone
## et l'autre main, et reprend le tube en b. t 0..1.
const HAND_OVER_UP := 0.17     # hauteur du passage au-dessus de la tête du wishbone (m)
const HAND_OVER_FWD := 0.05    # ... et devant elle (m)
const HAND_OVER_LIFT := 0.14   # virement : la main monte d'abord droit au-dessus du tube et redescend droit dessus (m)
func _hand_over(a: Vector3, b: Vector3, t: float, lift_m := 0.0) -> Vector3:
	if t <= 0.0:
		return a
	if t >= 1.0:
		return b
	var top: Vector3 = rig._to_global_turn(rig.boom_point(0.0, 1.0) + Vector3(0.0, HAND_OVER_UP, -HAND_OVER_FWD))
	var e := smoothstep(0.0, 1.0, t)
	# 1er janv. 2027 (« la main passe à travers le wish ») : la courbe seule rasait le tube au départ et à
	# l'arrivée, doigts ouverts dedans. La main se lève franchement avant de partir de côté.
	var up: Vector3 = rig._to_global_turn(Vector3.UP) - rig._to_global_turn(Vector3.ZERO)
	var lift := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.78, 1.0, t))
	return a.lerp(top, e).lerp(top.lerp(b, e), e) + up * (lift_m * lift)

## Part « en l'air » (0 = posée sur le tube, 1 = lâchée) d'une main pendant son passage t 0..1 :
## elle décolle franchement au départ et ne se repose qu'au tout dernier moment.
const HAND_AIR_UP := 0.12
const HAND_AIR_DOWN := 0.90
static func _hand_air_k(t: float) -> float:
	if t <= 0.0 or t >= 1.0:
		return 0.0
	return smoothstep(0.0, HAND_AIR_UP, t) * (1.0 - smoothstep(HAND_AIR_DOWN, 1.0, t))

## Chemin continu par jalons [k, position] : courbe douce entre deux jalons différents,
## avec un petit lever de pied (lift, m) pendant le déplacement.
static func _tk_path(k: float, keys: Array, lift: float = 0.07) -> Vector3:
	if k <= float(keys[0][0]):
		return keys[0][1]
	for i in range(1, keys.size()):
		var k1 := float(keys[i][0])
		if k <= k1:
			var k0 := float(keys[i - 1][0])
			var a: Vector3 = keys[i - 1][1]
			var b: Vector3 = keys[i][1]
			var u := clampf((k - k0) / maxf(k1 - k0, 0.0001), 0.0, 1.0)
			var p := a.lerp(b, smoothstep(0.0, 1.0, u))
			if lift > 0.0 and a.distance_to(b) > 0.05:
				p.y += lift * sin(PI * u)
			return p
	return keys[keys.size() - 1][1]

## Entrée du jibe : variante choisie selon la vitesse, rien n'est remis à zéro brutalement
## (cap, vitesse de rotation, dérive et vitesse continuent depuis la navigation).
func _jibe_start() -> void:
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
	back_t = 0.0
	_jb_clap = false
	_jb_mute = false
	var v := maxf(vf, 0.0)
	_jb_v_in = v
	_jb_v0 = v
	if planing < 0.35 or v < 4.0:
		_jb_kind = JK_SLOW
	elif planing > 0.7 and v > RACE_JIBE_V:
		_jb_kind = JK_RACE
	else:
		_jb_kind = JK_CARVE
	_jb_race = _jb_kind == JK_RACE
	_jb_yacc = 0.0
	_jb_press = 0.0
	_jb_quit_t = 0.0
	_jb_in_band = 0.0
	_jb_carve_t = 0.0
	_jb_flip_q = -1.0
	_jb_kick = 0.0
	_jb_kick_t = 0.0
	_jb_fill = 1.0 if _jb_kind == JK_SLOW else 0.0
	# racing : bande idéale plus étroite quand on va vite
	var hw := lerpf(0.19, 0.12, smoothstep(RACE_JIBE_V, 13.0, v))
	_jb_band = Vector2(0.64 - hw, 0.64 + hw)
	# sortie : lent au largue, planant au grand largue, racing un peu plus haut pour relancer
	_jb_out = deg_to_rad(float([120.0, 128.0, 122.0][_jb_kind]) + JibeTune.exit_offset(_jt_exit))
	var same := signf(twa) == jibe_side
	jibe_phi = (PI - absf(twa)) * (-1.0 if same else 1.0)
	_jb_phi0 = minf(jibe_phi, (PI - _jb_out) - 0.2)
	# durée estimée (HUD, IA, poses par étapes)
	_jb_dur = clampf(((PI - _jb_out) - _jb_phi0) / float([0.75, 0.62, 0.55][_jb_kind]) + 0.5, 1.2, 4.5)

## Appui du jibe, relatif au virage : « abattre » (ou la flèche du sens du virage) serre la
## courbe, « lofer » l'élargit. Même touche du début à la fin, quel que soit le bord.
func _jibe_input() -> float:
	var c := _in_str("abattre") - _in_str("lofer") + (_in_str("gauche") - _in_str("droite")) * jibe_side
	return clampf(c, -1.0, 1.0)

## Rotation du jibe : vitesse de rotation visée selon la variante et l'appui, freinée en fin de
## courbe pour arriver pile au cap de sortie ; la vitesse de rotation suit un ressort critique.
func _jibe_steer(dt: float) -> void:
	var same := signf(twa) == jibe_side
	jibe_phi = (PI - absf(twa)) * (-1.0 if same else 1.0)
	var cin := _jibe_input()
	var v := maxf(vf, 0.0)
	var w_t := 0.0
	match _jb_kind:
		JK_SLOW:
			# pivot : la planche tourne sur sa poupe, le rider fait basculer le gréement
			w_t = lerpf(0.62, 0.92, clampf(v / 4.0, 0.0, 1.0)) * (1.0 + 0.25 * cin)
		JK_CARVE:
			# remi (16 déc.) : grands arcs ; lofer élargit encore, abattre serre (et freine)
			w_t = JB_A_FREE * (0.95 + (0.7 if cin > 0.0 else 0.45) * cin) / maxf(v, 5.0)
		JK_RACE:
			# la pression sur la carre suit l'appui (pied arrière qui enfonce le rail) ;
			# sans appui la planche garde une carre légère = grand arc qui garde la vitesse
			var p_t := 0.4 + (0.6 if cin > 0.0 else 0.4) * cin
			_jb_press = move_toward(_jb_press, clampf(p_t, 0.0, 1.0), dt * 2.4)
			w_t = JB_A_FREE * (0.6 + 0.85 * _jb_press) / maxf(v, 6.0)
			if not jibe_flipped:
				_jb_carve_t += dt
				if _jb_press >= _jb_band.x and _jb_press <= _jb_band.y:
					_jb_in_band += dt
	# planche : la vague tourne serré, la slalom large ; rotation = accélération latérale / vitesse
	# (rayon d'arc constant : plus on va vite, plus l'arc est grand)
	# réglage du joueur : planche plus sur la tranche = courbe plus serrée
	w_t *= _b_jibe * (JibeTune.turn_mult(_jt_edge) if _jb_kind != JK_SLOW else 1.0)
	# fin de courbe : décélération bornée vers le cap de sortie (rem = angle restant)
	var rem := (PI - _jb_out) - jibe_phi
	# anticipe le retard du ressort (~0,3 s) pour s'arrêter pile, sans dépasser le cap
	var rem_e := rem - absf(yaw_rate) * 0.28
	w_t = minf(w_t, sqrt(2.0 * JB_DEC * maxf(rem_e, 0.0)))
	var tgt := jibe_side * w_t
	_jb_yacc += (JB_W * JB_W * (tgt - yaw_rate) - 2.0 * JB_W * _jb_yacc) * dt
	yaw_rate += _jb_yacc * dt

## Perte de vitesse dans la courbe (fraction de la vitesse par seconde).
## remi (16 déc.) : elle dépend du serrage de la courbe (accélération latérale v x rotation) :
## un grand arc garde la vitesse, un empannage serré la fait perdre.
func _jb_loss() -> float:
	if _jb_kind == JK_SLOW:
		return 0.0
	var a_lat := maxf(vf, 0.0) * absf(yaw_rate)
	# voile couchée : le rail tient un virage plus serré ; voile ouverte : elle traîne
	var l := (0.004 + 0.05 * maxf(a_lat - JB_A_FREE * JibeTune.grip_mult(_jt_rig), 0.0)) * JibeTune.loss_mult(_jt_open)
	if _jb_kind == JK_RACE:
		var p := _jb_press
		if p >= _jb_band.x and p <= _jb_band.y:
			# carre bien dosée : le rail tient, la planche file
			l *= 0.6
		elif p > _jb_band.y:
			# trop de carre : le rail mord, le nez plonge, ça freine
			var o := (p - _jb_band.y) / maxf(1.0 - _jb_band.y, 0.01)
			l += 0.2 * o * o
	l = minf(l, 0.4)
	# racing, pas encore flippé après la zone : la voile traîne, la planche ralentit un peu
	if _jb_kind == JK_RACE and not jibe_flipped and jibe_phi > JB_FLIP_HI:
		l += 0.08 * clampf((jibe_phi - JB_FLIP_HI) / 0.3, 0.0, 1.0)
	# la voile à contre (flip trop tôt) ou qui traîne (trop tard) freine aussi
	if jibe_flipped and flip_anim > 0.0 and _jb_flip_q >= 0.0:
		l += 0.12 * (1.0 - _jb_flip_q) * flip_anim
	return l

## Relance / frein du flip : crête _jb_kick, enveloppe en demi-sinus (accélération continue).
func _jb_kick_acc() -> float:
	if _jb_kick_t <= 0.0:
		return 0.0
	return _jb_kick * sin(PI * (1.0 - _jb_kick_t / JB_KICK_T))

## Avancement du jibe (0..1) pour le HUD, l'IA et les poses par étapes.
func jibe_progress() -> float:
	if state != S.JIBE:
		return 0.0
	return clampf((jibe_phi - _jb_phi0) / maxf((PI - _jb_out) - _jb_phi0, 0.05), 0.0, 1.0)

## Racing jibe pour le HUD : pression de carre, bande idéale, position du flip.
## Qualité du flip 0..1 : 1 au moment idéal, décroît en douceur de chaque côté.
func _flip_quality(ph: float) -> float:
	return 1.0 - smoothstep(JB_FLIP_CORE, JB_FLIP_EXT * JibeTune.flip_tol_mult(_jt_open), absf(ph - JB_FLIP_C))

func jibe_race_gauge() -> Dictionary:
	if state != S.JIBE or _jb_kind != JK_RACE:
		return {}
	# curseur du flip : 0 = début de la jauge (phi -0,9), zone idéale au milieu, 1 = flip auto
	var p0 := -0.9
	var u := func(ph: float) -> float: return clampf((ph - p0) / (JB_FLIP_AUTO - p0), 0.0, 1.0)
	var prof := PackedFloat32Array()
	for i in 41:
		prof.append(_flip_quality(p0 + (JB_FLIP_AUTO - p0) * float(i) / 40.0))
	# zone de carre : même dégradé que le flip, qui blanchit vers le centre de la bande idéale
	var pc := (_jb_band.x + _jb_band.y) * 0.5
	var phw := maxf((_jb_band.y - _jb_band.x) * 0.5, 0.02)
	var pq := func(p: float) -> float: return 1.0 - smoothstep(phw * 0.3, phw * 1.25, absf(p - pc))
	var pprof := PackedFloat32Array()
	for i in 41:
		pprof.append(pq.call(float(i) / 40.0))
	return {"press": _jb_press, "lo": _jb_band.x, "hi": _jb_band.y, "prof": prof, "q_now": _flip_quality(jibe_phi),
		"pprof": pprof, "p_now": pq.call(_jb_press),
		"flip": u.call(jibe_phi), "f_lo": u.call(JB_FLIP_LO), "f_hi": u.call(JB_FLIP_HI),
		"flipped": jibe_flipped, "q": _jb_flip_q}

## Renonce au jibe avant le flip : retour en navigation, voile restée du même côté.
func _jibe_quit() -> void:
	state = S.SAILING
	man_t = 0.0
	_jibe_armed = false
	_jibe_win = -1.0
	_jb_kick = 0.0
	_jb_kick_t = 0.0
	_jb_quit_t = 0.0
	_jb_carry_t = 1.0
	_jb_mute = false
	notify.emit("Jibe annulé", "good")

func _jibe_update(dt: float) -> void:
	man_t += dt
	win_min = -0.3   # jauge du HUD : zone où la voile passe (autour du vent arrière)
	win_max = 0.3
	jibe_min_plane = minf(jibe_min_plane, planing)
	# remi (22 déc.) : on peut quitter le jibe. « Lofer » tenu (flèche vers le vent, ou lofer)
	# avant le vent arrière : retour à la navigation sur le même bord, la rotation s'inverse
	# en douceur (le barreur lisse le changement). Après le flip : le jibe se termine aussitôt.
	var quit_now := false
	if ai == null and (not jibe_flipped or flip_anim < 0.35):
		if _jibe_input() < -0.6:
			_jb_quit_t += dt
		else:
			_jb_quit_t = maxf(_jb_quit_t - 2.0 * dt, 0.0)
		quit_now = _jb_quit_t >= JB_QUIT_T
	else:
		_jb_quit_t = 0.0
	if quit_now and not jibe_flipped:
		if jibe_phi < JB_QUIT_PHI:
			_jibe_quit()
			return
		_jibe_flip()   # déjà passé le vent arrière : la voile passe tout de suite, puis fin
	# la voile passe devant : toute seule au vent arrière (lent, planant), au flip en racing
	if not jibe_flipped:
		var auto_phi: float = [-0.12, -0.22, JB_FLIP_AUTO][_jb_kind]
		if jibe_phi >= auto_phi:
			_jibe_flip()
	# elle se remplit sur le nouveau bord : claquement
	if jibe_flipped and not _jb_clap and flip_anim < 0.3:
		_jb_clap = true
		sound.emit("sail_flap")
		feel.emit(0.2 + (0.2 if _jb_flip_q >= 0.8 else 0.0))
		_vib(0.2, 0.3, 0.15)
	var rem := (PI - _jb_out) - jibe_phi
	var done := jibe_flipped and flip_anim < 0.35 and ((rem < 0.06 and absf(yaw_rate) < 0.2) or rem < -0.08 or quit_now)
	if man_t > 7.0:
		done = true
	if done:
		if not jibe_flipped:
			_jibe_flip()
		state = S.SAILING
		_jb_carry_t = 2.0
		# la rotation restante s'éteint toute seule en navigation (pas de remise à zéro)
		_jb_mute = _in_str("abattre") > 0.1
		_jb_mute_t = 0.0
		if quit_now:
			notify.emit("Jibe annulé", "good")
			return
		var r := vf / maxf(_jb_v_in, 0.1)
		var pct := int(round(clampf(r, 0.0, 1.2) * 100.0))
		if _jb_kind == JK_RACE and jibe_min_plane > 0.5:
			var band_k := _jb_in_band / maxf(_jb_carve_t, 0.3)
			if r >= 0.93 and _jb_flip_q >= 0.8 and band_k >= 0.6:
				_award(600, "Racing jibe parfait !  ·  %d %%" % pct, "trick", true, 300)
			else:
				_award(400, "Racing jibe !  ·  %d %%" % pct, "trick", true, 200)
		elif _jb_kind != JK_SLOW and jibe_min_plane > 0.5:
			score += 250
			notify.emit("Jibe planant !  ·  %d %%" % pct, "trick")
		elif _jb_kind != JK_SLOW:
			score += 120
			notify.emit("Jibe réussi : planing perdu", "good")
		else:
			score += 100
			notify.emit("Jibe réussi", "good")

## Vol du planchiste après une catapulte, puis retour à la nage vers la planche.
func _fly_update(dt: float) -> void:
	if not _fly_landed and not _cr_on:
		fly_v.y -= G * dt
		fly_off += fly_v * dt
		if fly_off.y <= 0.0 and fly_v.y < 0.0:
			fly_off.y = 0.0
			_fly_landed = true
			_fall_vib_impact(fly_v.length())
			_splash_at(to_global(fly_off), clampf(0.45 + fly_v.length() / 9.0, 0.5, 1.0))
			_splash_at(to_global(fly_off + Vector3(0.0, 0.0, -0.6)), clampf(fly_v.length() / 10.0, 0.35, 0.9))
			sound.emit("splash_big")
			fly_v = Vector3(fly_v.x, 0.0, fly_v.z) * 0.6
	else:
		fly_v *= exp(-(4.5 if state == S.FALL and _land_t < 0.5 else 3.0) * dt)
		fly_off += fly_v * dt
		if state == S.WATER or state == S.WATERSTART:
			fly_off = fly_off.lerp(Vector3.ZERO, 1.0 - exp(-1.6 * dt))
		elif state != S.FALL:
			fly_off = Vector3.ZERO
	_tumble_update(dt)

## Points avec le multiplicateur de combo ; une figure ou un boost relance le combo.
## Une figure ("trick") du joueur rapporte aussi des FINS (fins < 0 : barème de base, 150).
func _award(pts: int, msg: String, kind: String, chain: bool, fins: int = -1) -> void:
	if scripted != null:
		return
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

## Rafale en approche : on regarde au vent si une rafale visible (Wind.patch01) arrive sur nous.
func _gust_watch(dt: float) -> void:
	if ai != null:
		return
	_gust_cd -= dt
	if _gust_cd > 0.0 or not (state == S.SAILING or state == S.WATER):
		return
	if patch > 0.2:
		return
	var from := -Settings.wind_to_dir()
	var speed := maxf(Settings.wind_ms() * 0.85, 1.0)
	var d := 30.0
	while d <= 200.0:
		var p := Vector2(pos.x, pos.z) + from * d
		if main.wind.patch01(p.x, p.y) > 0.5:
			var eta := int(round(d / speed))
			var names := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
			var dn: String = names[int(round(fposmod(Settings.wind_from_deg, 360.0) / 45.0)) % 8]
			notify.emit("Rafale en approche · du %s · %d s" % [dn, maxi(eta, 1)], "gust")
			_gust_cd = 12.0
			return
		d += 15.0

## Entrée dans une rafale visible : petit retour (pop + vibration), joueur seulement.
func _patch_feedback(dt: float) -> void:
	_patch_cd -= dt
	if ai != null:
		return
	if not _patch_in and patch > 0.55 and state == S.SAILING:
		_patch_in = true
		if _patch_cd <= 0.0:
			_patch_cd = 6.0
			notify.emit("RAFALE", "boost")
			_vib(0.2, 0.15, 0.25)
	elif _patch_in and patch < 0.2:
		_patch_in = false

## Après un accident (rochers, plage, large) : on réapparaît debout, voile en drapeau, comme après une chute,
## là où on naviguait quelques secondes plus tôt, ou au large si c'était contre la côte.
func recover() -> void:
	var p := pos
	var y := yaw
	if _safe_hist.size() > 0:
		var e: Array = _safe_hist[maxi(0, _safe_hist.size() - 6)]
		p = e[0]
		y = e[1]
	var off := _offshore_point(pos) if _against_coast() else {}
	pos = p
	yaw = y
	if not off.is_empty():
		pos = off["pos"]
		twa = _offshore_tack(pos)
		_safe_hist.clear()
		_safe_hist.append([pos, yaw])
	_coast_t = 0.0
	_coast_busy = false
	_coast_near = false
	vh = Vector3.ZERO
	vf = 0.0
	vy = 0.0
	pitch = 0.0
	roll = 0.0
	state = S.FALL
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
	if wing_ctl != null:
		wing_ctl.call("_after_fall")
	else:
		_fall_restart()

func _fall(kind: String, msg: String) -> void:
	if (scripted != null and not chute_ok) or state == S.FALL or state == S.WATER:
		return
	if dbg_easy and _crash_t <= 0.0:
		return
	if OS.get_cmdline_user_args().has("shot"):
		print("CHUTE ", kind, " : ", msg, " force_ratio=", force_ratio, " lean=", lean, " sheet=", sheet, " vf=", vf, " twa=", rad_to_deg(twa), " awa=", rad_to_deg(awa), " side=", side, " state=", state)
	var from_air := state == S.AIR
	if wing_ctl != null:
		wing_ctl.call("fall_start")
	state = S.FALL
	_cr_on = false
	_cr_free = from_air
	if from_air:
		# le matériel garde l'orientation exacte qu'il avait en l'air (cap et assiette) : l'hélico en
		# cours passe dans le cap, le salto est ramené au même angle visuel
		yaw += air_spin
		air_spin = 0.0
		_skid = 0.0
		pitch = wrapf(pitch, -PI, PI)
	energy.spend(Energy.CATAPULT_COST if kind == "catapult" else Energy.FALL_COST)
	rig_clear = 0.0
	spinout_t = 0.0
	var pre_speed := maxf(vh.length(), _hit_speed)
	fall_kind = "crash"
	_fall_cause = kind
	fall_t = 0.0
	hooked = false
	in_straps = 0.0
	lean = 0.0
	over_t = 0.0
	_cata_pre = 0.0
	under_t = 0.0
	back_t = 0.0
	# le rider part en avant et la planche aussi : elle garde de l'élan et glisse encore
	# (chute fluide) la perte de vitesse est étalée sur 0,45 s au lieu d'un saut en une image
	_fall_slow = 0.45
	_fall_cut = -log(0.62 if kind == "catapult" else 0.7) / 0.45
	_land_t = 0.0
	if from_air:
		# l'élan continue dans le sens de la trajectoire, même planche de travers
		vf = vh.dot(Vector3(-sin(yaw), 0, -cos(yaw)))
	_slap_done = false
	if from_air:
		pitch_v = clampf(air_pitch_rate, -3.0, 3.0)
		yaw_rate = clampf(air_spin_rate, -2.5, 2.5) * 0.6
	elif kind == "catapult":
		# le nez pique sous la traction du gréement, puis la planche se recabre
		pitch_v -= 2.2 * clampf(pre_speed / 10.0, 0.3, 1.0)
	if ai == null and main != null and _cam() != null:
		_cam().impulse(clampf(pre_speed / 7.0, 0.5, 1.9))
	combo = 1
	combo_t = 0.0
	_crash_start(kind, pre_speed, from_air)
	# le gréement qui tombe tire le nez : la planche abat
	if not from_air:
		yaw_rate += side * 0.3 * clampf(pre_speed / 9.0, 0.2, 1.0)
	notify.emit(msg, "bad")
	_fall_fee()
	_fall_vib_start(kind, pre_speed)
	sound.emit("catapult" if kind == "catapult" else "splash_big")
	_splash_at(pos, clampf(pre_speed / 9.0, 0.3, 1.0) * (1.0 if kind == "catapult" else 0.85))
	if pre_speed > 6.0:
		# seconde gerbe au nez qui pique
		_splash_at(pos + Vector3(-sin(yaw), 0, -cos(yaw)) * 1.0, clampf(pre_speed / 12.0, 0.3, 0.9))

var _sail_splash_cd := 0.0
# choc violent : la planche part en loopings, le gréement avec
var _crash_air := false
var _tb_on := false
var _tb_sep := false
var _tb_p := Vector3.ZERO
var _tb_v := Vector3.ZERO
var _tb_a := Vector3.ZERO
var _tb_w := Vector3.ZERO

# Chute : le rider et le gréement sont des corps libres (fall_body.gd), qui partent de leur position exacte
# avec l'élan du moment. Seule l'impulsion de départ dépend de la cause de la chute.
const FallBody := preload("res://scripts/player/fall_body.gd")
const CR_POSE_K := 0.1                    # la pose est recalculée tant que ce temps avance (borné à 1)
var _fb := FallBody.new()
var _fall_cause := ""
var _cr_on := false
var _cr_free := false                     # chute partie d'un saut : assiette de la planche non bornée
var _cr_wait := 1.7                       # s dans l'eau avant le fondu
var _cr_vh := Vector3.ZERO                # vitesse de la planche à l'image précédente
var _land_dv := Vector3.ZERO              # vitesse perdue d'un coup à la réception, rendue en fondu

func _crash_start(kind: String, pre_speed: float, from_air: bool) -> void:
	fly_off = Vector3.ZERO
	fly_v = Vector3.ZERO
	_fly_landed = true
	_cr_vh = vh
	if rider == null or not rider.is_inside_tree():
		return
	_cr_on = true
	_fly_landed = false
	var k := smoothstep(3.0, 11.0, pre_speed)
	_cr_wait = lerpf(1.2, 1.7, k)
	var up := Vector3.UP
	var fw := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var wd := Vector3(cos(yaw), 0.0, -sin(yaw)) * side      # au vent
	var dir := Vector3(vh.x, 0.0, vh.z).normalized() if Vector2(vh.x, vh.z).length() > 0.5 else fw
	var xf := rider.global_transform
	xf.origin += pos - global_position
	var body: Array = rider.fall_body()                     # bassin et axe du buste, tels qu'affichés
	var bv := vh
	var spin := up * yaw_rate
	if from_air:
		# la planche accroche l'eau, lui continue sur la trajectoire, un peu soulevé par le choc
		# (à l'envers rien ne le soulève : il continue de tomber) et écarté du matériel, côté au vent
		var upright := clampf(xf.basis.y.normalized().y * 1.5, 0.0, 1.0)
		var rt := Vector3(cos(yaw), 0.0, -sin(yaw))
		bv += wd * 0.8 + up * lerpf(-1.5, 0.5 + 1.3 * k, upright)
		spin = (rt * air_pitch_rate + up * air_spin_rate).limit_length(5.0) + up.cross(dir) * lerpf(0.3, 1.2, k)
	elif kind == "catapult":
		# la voile l'arrache vers l'avant et sous le vent, les pieds retenus par la planche : il bascule
		bv += dir * (0.5 + 0.08 * pre_speed) - wd * (0.3 + 0.05 * pre_speed) + up * lerpf(0.9, 1.5 + pre_speed * 0.1, k)
		spin += up.cross(dir) * lerpf(1.0, 4.4, k)
	elif kind == "back":
		# plus rien ne le retient : il tombe au vent, toujours lancé dans le sens de la marche
		bv += wd * 1.3 + up * 0.3
		spin += up.cross(wd) * 1.6
	else:
		bv += wd * 0.5 + up * (0.6 + 0.04 * pre_speed)
		spin += up.cross(dir) * lerpf(0.6, 2.6, k)
	_fb.start(xf, body[0], body[1], [rider._fh, rider._bh], [rider._ff, rider._bf], side, bv, spin)
	if wing_ctl == null:
		var hx := hull.global_transform
		hx.origin += pos - global_position
		_fb.pin(hx * rig.transform, hx, 0.0 if from_air else 0.22, 0.0 if from_air else 0.12)
		_fb.rig_start(hx.basis * rig.transform.basis, (up * air_spin_rate * 0.4) if from_air else Vector3.ZERO)

## Choc : le corps repart avec cette vitesse et cette rotation (obstacle, autre planchiste).
func _crash_kick(v: Vector3, spin: Vector3) -> void:
	if not _cr_on:
		return
	_fb.v = v
	_fb.w = spin.limit_length(FallBody.MAX_W)
	for i in 4:
		_fb._pin_t[i] = 0.0

func _crash_update(dt: float) -> void:
	var wh := water_h
	if ai == null or lod == 0:
		wh = main.waves.sample(_fb.p.x, _fb.p.z, main.time_s).x
	var hx := hull.global_transform
	_crash_solids()
	_fb.step(dt, wh, hx * rig.transform, hx, -hx.basis.z)
	if _fb.landed:
		_fly_landed = true
	_bang_cd -= dt
	if _fb.bang > 1.2 and _bang_cd <= 0.0:
		_solid_hit(_fb.bang, _fb.bang_p, _fb.bang_n, _fb.bang_hard, _fb.bang_what)
	_fb.bang = 0.0
	if _fb.hit > 0.0:
		_fly_landed = true
		_fall_vib_impact(_fb.hit)
		_splash_at(_fb.p, clampf(0.4 + _fb.hit / 10.0, 0.45, 1.0))
		sound.emit("splash_big")
		_fb.hit = 0.0
	rider.global_transform = _fb.rider_xf()
	rider.fall_limbs = _fb.limbs()

## Sol et obstacles autour du corps pour cette image : la roche, le béton, un ponton ou un bateau l'arrêtent
## pour de vrai (avant, il passait à travers).
func _crash_solids() -> void:
	const E := 0.5
	var q := _fb.p
	var gh: float = main.terrain.height_fast(q.x, q.z)
	_fb.ground_p = Vector3(q.x, gh, q.z)
	_fb.ground_n = Vector3.UP
	_fb.ground_hard = false
	if q.y - gh < 4.0:
		var n := Vector3(main.terrain.height_fast(q.x - E, q.z) - main.terrain.height_fast(q.x + E, q.z), 2.0 * E,
				main.terrain.height_fast(q.x, q.z - E) - main.terrain.height_fast(q.x, q.z + E)).normalized()
		_fb.ground_n = n
		_fb.ground_hard = n.y < 0.958 or _rock_snd      # pente de plus de 0,3 : roche, sinon sable
	_fb.solids = []
	for o: Array in main.props.obstacles_near(q.x, q.z) + main.props.dyn_obstacles:
		if q.y - float(o[3]) > 3.0:
			continue
		var c := Geometry2D.get_closest_point_to_segment(Vector2(q.x, q.z), o[0], o[1])
		if c.distance_to(Vector2(q.x, q.z)) < float(o[2]) + 3.0:
			_fb.solids.append(o)

var _bang_cd := 0.0

## Matière d'un obstacle d'après son message : roche (et béton), bois ou métal (coques comprises).
static func solid_kind(what: String) -> String:
	for m: String in ["ponton", "épave", "rampe", "bouchots", "tables"]:
		if what.contains(m):
			return "bois"
	for m: String in ["bateau", "chaland", "conteneur", "pylône", "pales", "anneau", "mât"]:
		if what.contains(m):
			return "metal"
	return "roche"

## Le corps tape du solide : bruit sourd à l'endroit du choc, caméra et manette selon la force, et on laisse le
## temps de voir la suite avant le fondu.
func _solid_hit(v: float, at: Vector3, n: Vector3, hard: bool, what: String) -> void:
	_bang_cd = 0.14
	var k := clampf(v / 9.0, 0.0, 1.3) * (1.0 if hard else 0.6)
	if v > 4.0:
		_cr_wait = maxf(_cr_wait, lerpf(1.7, 2.3, minf(k, 1.0)))
	if ai != null:
		return
	var sx = main.get("sfx")
	if sx != null:
		sx.body_hit(solid_kind(what) if hard else "sable", k, at)
	if v > 2.0:
		_fall_vib_impact(v * (1.3 if hard else 0.8))
		var cm := _cam()
		if cm != null and cm.has_method("body_hit"):
			cm.body_hit(k, n)

## Gréement en chute : pendule dans le monde, ramené au repère de la coque.
func _rig_fall(dt: float) -> void:
	var hx := hull.global_transform
	# la voile se couche sur l'eau, ou sur la terre si elle dépasse
	var tp := hx * rig.transform.origin + _fb.rig_b.y * 3.0
	var gt: float = main.terrain.height_fast(tp.x, tp.z)
	_fb.rig_step(dt, hx * rig.transform.origin, vh - _cr_vh, true_wind - vh, maxf(water_h, gt), hx.basis.y.normalized())
	_cr_vh = vh
	rig.transform.basis = hx.basis.orthonormalized().inverse() * _fb.rig_b
	if _fb.rig_slap > 0.0:
		var tip := hx * rig.transform * Vector3(0.0, 3.0, 0.0)
		sound.emit("sail_flap")
		if gt < water_h:
			_splash_at(tip, clampf(0.3 + _fb.rig_slap / 14.0, 0.4, 0.9))
		elif _rock_snd:
			sound.emit("rock_hit")
		_fb.rig_slap = 0.0

func _tumble_update(dt: float) -> void:
	if _cr_on and state == S.FALL:
		_crash_update(dt)
	else:
		_sink = move_toward(_sink, 0.0, dt * 6.0)
		rider.transform = Transform3D(Basis.IDENTITY, fly_off - Vector3(0.0, _sink, 0.0))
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
		# le pied de mât suit la planche ; le mât, lui, tombe selon son élan (_rig_fall)
		if _fb.rig_on:
			rig.transform.origin = board.transform * rig.transform.origin
		else:
			rig.transform = board.transform * rig.transform

func _tumble_reset() -> void:
	_tb_on = false
	_tb_sep = false
	_crash_air = false
	_cr_on = false
	_cr_free = false
	_fb.stop()
	if rider:
		rider.fall_limbs = {}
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

var _wb := PackedFloat32Array()
var _wb_frame := -1

func _sail_wet2(t: float, d0: float, d1: float, reuse := false) -> Array:
	if rig == null:
		return [Vector3.ZERO, Vector3.ZERO]
	# IA (sauf tout près de la caméra) : moins de points testés, et seulement ceux assez bas
	var cheap := ai != null and lod > 0
	var pts := rig.sail_points(3 if cheap else 6)
	var top := _sea_top() - minf(d0, d1)
	_wet_bounds()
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
		# borne locale : plan tangent de la mer sous la planche + écart probable maximal à cette
		# distance (houle longue presque plane, seul le clapot court compte vraiment)
		var dx := p.x - pos.x
		var dz := p.z - pos.z
		var bi := mini(int(ceilf(sqrt(dx * dx + dz * dz))), _wb.size() - 1)
		if p.y >= water_h + _last_ws.y * dx + _last_ws.z * dz + _wb[bi] - minf(d0, d1):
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

## Écart probable entre la mer et son plan tangent sous la planche, par distance horizontale
## (1 m par case). Les composantes ont des phases sans rapport : l'écart suit une loi proche
## de la normale, d'écart-type sqrt(Σ A²·f(kd)) avec f = (kd)⁴/8 près de la planche (la houle
## longue reste plane) et 1,5 au-delà. On garde 3,5 écarts-types + 10 cm (amplitudes prises
## à 1,3x pour les groupes). Un point au-dessus ne peut presque jamais être mouillé : on ne
## calcule pas la mer sous lui (c'était 28 WaveField.height par image et par planchiste).
## Calculé une fois par image et par planchiste.
func _wet_bounds() -> void:
	var fr := Engine.get_process_frames()
	if fr == _wb_frame:
		return
	_wb_frame = fr
	var wf = main.waves
	var n: int = wf.a_list.size()
	if _wb.size() != 9:
		_wb.resize(9)
	for bk in 9:
		var d := float(bk)
		var v := 0.0
		for i in n:
			var a: Vector4 = wf.a_list[i]
			if a.w <= 0.0:
				continue
			var kd := TAU / a.z * d
			var am := a.w * 1.3
			v += am * am * minf(kd * kd * kd * kd * 0.125, 1.5)
		_wb[bk] = 3.5 * sqrt(v) + 0.1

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
		if kz >= 0.5 and kz <= 1.5:
			# clapot : plafonné par WaveField.sat_amp (A < SAT_AK / k quel que soit le facteur)
			s += minf(a.w * chop_k, wf.SAT_AK * a.z / TAU)
		else:
			s += a.w * (1.6 if kz < 0.5 else 1.35)
	return s + 0.05

## Violence du contact -> élan vers le bas ; profondeur atteinte = élan / (e * DUNK_W).
func _dunk_hit(impact: float) -> void:
	var depth := minf(DUNK_MAX, 0.08 * maxf(impact - DUNK_VMIN, 0.0)) * land_dunk
	_dunk_v = maxf(_dunk_v, depth * exp(1.0) * DUNK_W)
	_dunk_out = depth > 0.2
	vy = minf(vy, -minf(_dunk_v, impact))   # la chute continue dans l'eau, sans arrêt net

## Remontée : ressort amorti juste ce qu'il faut (pas de rebond hors de l'eau).
func _dunk_step(dt: float) -> void:
	if _dunk == 0.0 and _dunk_v == 0.0:
		return
	# solution exacte : même profondeur quel que soit le nombre d'images par seconde
	var b := _dunk_v + DUNK_W * _dunk
	var k := exp(-DUNK_W * dt)
	_dunk = (_dunk + b * dt) * k
	_dunk_v = b * k - DUNK_W * _dunk
	if _dunk_out and _dunk_v < 0.0 and _dunk < 0.12:
		_dunk_out = false
		_splash_at(pos, 0.3)
	if _dunk < 0.002 and _dunk_v <= 0.0:
		_dunk_reset()

func _dunk_reset() -> void:
	_dunk = 0.0
	_dunk_v = 0.0
	_dunk_out = false

func _take_off() -> void:
	state = S.AIR
	if ai == null:
		haptics.take_off(clampf(vy / 6.0, 0.0, 1.0))
	_dunk_reset()
	air_grav = 1.0
	_pop_vf = 0.0
	_foil_air_h = 0.0
	air_time = 0.0
	air_rot = 0.0
	air_start_y = pos.y
	_air_p0 = pos
	_grab_roll = -1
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

## Main au footstrap (remi 26 déc.) : les deux mains restent au wishbone ; un saut assez haut sur cinq,
## la main arrière descend tenir le footstrap arrière autour du sommet et revient avant la réception.
## Pas pendant une figure lancée par le joueur.
func _air_hand_step(dt: float) -> void:
	var on := false
	if state == S.AIR and air_time > 0.25:
		var h := maxf(pos.y - water_h, 0.0)
		var g := G * maxf(air_grav, 1.0)
		var top := maxf(h + pow(maxf(vy, 0.0), 2.0) / (2.0 * g), max_height)
		var left := (vy + sqrt(vy * vy + 2.0 * g * h)) / g   # temps avant l'eau
		on = top > float(Tuning.sail_of().get("air_hand_h", AIR_HAND_H)) and vy < 5.0 and left > 0.42 \
				and maxf(maxf(_tt, _tw), maxf(_fo1, _fo2)) < 0.05 and absf(air_rot) < 1.0 and absf(air_spin) < 1.0
		if on and _grab_roll < 0:
			# tiré au sort une fois par saut ; trop près de l'eau pour aller et revenir : pas cette fois
			_grab_roll = 1 if left > 0.88 and randf() < float(Tuning.sail_of().get("air_grab_p", AIR_GRAB_P)) else 0
		on = on and _grab_roll == 1
	_air_hand = move_toward(_air_hand, 1.0 if on else 0.0, (2.4 if on else 2.6) * dt)

## Vraie verticale vue de la planche : le corps pend selon elle, jusqu'à 50° d'écart. Planche presque
## à l'envers ou qui tourne vite (looping), il reste dans l'axe de la planche, tenu par les straps.
func _air_up_step(hb: Basis, dt: float) -> void:
	var u := (hb.inverse() * Vector3.UP).normalized()
	if state != S.AIR or dt <= 0.0:
		_air_up_u = u
		_air_up_w = 0.0
	else:
		_air_up_w = lerpf(_air_up_w, u.angle_to(_air_up_u) / dt, 1.0 - exp(-10.0 * dt))
		_air_up_u = u
	var a := u.angle_to(Vector3.UP)
	var k := minf(a, deg_to_rad(50.0)) * (1.0 - smoothstep(deg_to_rad(60.0), deg_to_rad(130.0), a)) * (1.0 - smoothstep(1.0, 2.8, _air_up_w))
	var ax := Vector3.UP.cross(u)
	var up := Vector3.UP.rotated(ax.normalized(), k) if ax.length_squared() > 1e-6 else Vector3.UP
	_air_up_l = _air_up_l.lerp(up, 1.0 - exp(-7.0 * dt)).normalized()   # aussi après la réception : pas de saut de pose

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
	# manette : les gâchettes tiennent la voile, le stick gauche fait les figures. En l'air, tirer le stick vers soi
	# lève le nez (backflip) ; sur l'eau, pour choisir une figure, stick en haut = flèche haut
	if PadSheet.active(self):
		return Pad.pull(pad_dev()) * (1.0 if state == S.AIR else -1.0)
	return _in_str("border") - _in_str("deborder")

func _arrow_lr() -> float:
	if ai != null:
		return ai.arrow_lr
	if Settings.controls == "classique":
		return _in_str("deborder") - _in_str("border")
	if state == S.AIR and pad_dev() >= 0:
		var lr := _in_str("gauche") - _in_str("droite")
		return Pad.dead(lr, Pad.AIR_DEAD * 0.7)   # stick encore un peu penché en décollant : pas d'hélico involontaire
	return _in_str("gauche") - _in_str("droite")

var _spin_rate_in := 0.0      # rotation à plat au moment de toucher l'eau

func _land(ws: Vector4) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var vl_in := vh.dot(Vector3(cos(yaw), 0, -sin(yaw)))   # glissade latérale à l'arrivée (vent sous la voile)
	var vf_in := maxf(absf(vf), 3.0)
	var surf_pitch := atan(ws.y * fwd.x + ws.z * fwd.z)
	var e := wrapf(pitch - surf_pitch, -PI, PI)
	# après un salto, pitch vaut 2*PI + e : on le ramène au même angle visuel, sinon le
	# clamp de l'assiette le recale d'un coup (téléportation à l'endroit)
	pitch = surf_pitch + e
	var impact := -vy
	var h := max_height
	var on_foil := _foil_air_h > 0.0
	_foil_air_h = 0.0
	# les jambes et la carène encaissent : on garde une partie de la vitesse verticale, le
	# ressort de flottaison finit d'amortir (plus de planche recollée d'un coup à l'eau)
	vy *= 0.3
	# hélico : il faut retomber dans l'axe de la trajectoire
	var spin_err := wrapf(air_spin, -PI, PI)
	var spin0 := spin_err
	var spins := absf(air_spin) / TAU
	air_spin = 0.0
	_spin_rate_in = air_spin_rate
	air_spin_rate = 0.0
	# le nez garde l'orientation de la réception : la planche dérape puis se recale
	_skid = spin_err
	# figure de style pas rentrée à la réception : chute
	if _tt > 0.45:
		_land_fail(spin_err)
		_fall("catapult", "Table top pas rentrée")
		return
	if maxf(_fo1, _fo2) > 0.5:
		_land_fail(spin_err)
		_fall("normal", "Pieds hors des straps")
		return
	# retombé hors de l'axe : sans vitesse ce n'est pas grave, la planche s'arrête dans son
	# nouveau cap (demi-tours en l'air possibles) ; avec de la vitesse, ça reste une chute
	var spin_tol := lerpf(PI + 0.1, 0.9, smoothstep(4.0, 9.0, absf(vf)))
	# planche de vague : retombe plus de travers sans tomber
	var lt := 1.0 * _b_land   # sauts_b : un peu plus tolérant (0,9 avant), on rattrape après
	var soft_off := absf(e) < lt and absf(spin_err) >= lt and absf(spin_err) < maxf(spin_tol, lt)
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
	if absf(e) < lt and absf(spin_err) < lt:
		state = S.SAILING
		if on_foil:
			# foil : on retombe sur l'aile, pas sur la coque ; le régulateur reprend la hauteur
			foil_fly = 1.0
			_foil_was = true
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
		if not soft_off:
			vf += _pop_vf
		var hard := clampf((impact - 4.0) / 8.0, 0.0, 1.0)
		vf *= (0.98 if absf(e) < 0.35 else 0.9) - hard * 0.05
		# contact avec l'eau (sauts_a) : planche en travers elle frotte et freine ; nez d'abord
		# il se plante et freine net, arrière d'abord la planche s'assoit puis se redresse
		if not soft_off:
			vf *= 1.0 - 0.45 * absf(sin(spin0))
		if e > 0.12:
			vf *= 1.0 - 0.5 * clampf(e, 0.0, 0.9)
			if not on_foil:
				_splash_at(pos + fwd * 1.1, clampf(0.4 + e, 0.4, 1.0))
		elif e < -0.12:
			vf *= 1.0 - 0.25 * clampf(-e, 0.0, 0.9)
			if not on_foil:
				_splash_at(pos - fwd * 1.1, clampf(0.35 - e * 0.5, 0.35, 0.8))
		if impact > 11.0:
			notify.emit("Réception dure", "info")
		vh = fwd * vf
		# réception pas parfaite : dérapage puis on se rattrape, accroupi, sans chute
		var bad := clampf(maxf(absf(e) - 0.2, absf(spin_err) - 0.15) / 0.6, 0.0, 1.0)
		_stumble = maxf(_stumble, 0.35 + 0.65 * bad if bad > 0.0 else 0.25 * clampf(impact / 8.0, 0.0, 1.0))
		vf *= 1.0 - 0.18 * bad
		vh = fwd * vf
		# réception amortie : les jambes encaissent, la planche ne claque plus
		pitch_v = -clampf(impact * 0.12, 0.2, 1.1)
		# intensité du son : hauteur de chute et vitesse d'impact (remi 17 déc.)
		var _lk := impact / 12.0 + h * 0.1
		sound.emit("land_hard" if _lk > 0.75 else ("land_mid" if _lk > 0.32 else "land_soft"))
		# le choc se sent : la caméra rebondit selon la hauteur et la qualité de réception
		var violence := clampf(impact / 12.0 + h * 0.08 + (0.0 if absf(e) < 0.35 else 0.25), 0.25, 1.2)
		if ai == null and _cam() != null:
			_cam().impulse(violence)   # la grosse secousse est faite par CameraRig (_track_landing)
		if ai == null:
			haptics.land(violence, on_foil)
		if violence > 1.0:
			sound.emit("splash_big")
		# réception : la carène claque à plat, l'eau gicle des deux rails sur toute la planche
		if not on_foil:
			_splash_at(pos, clampf(0.25 + impact / 7.0 + h * 0.08, 0.55, 1.0))
			_dunk_hit(impact)   # foil : l'aile porte, la planche reste au-dessus de l'eau
		_land_boost = clampf(0.6 + impact / 10.0, 0.6, 1.0)
		# sauts_b : arrivée pas droite = la planche ripe, roule d'un côté puis se rattrape (ressort
		# de roulis), les genoux encaissent ; plus c'est de travers, plus ça bouge et ça freine
		var slip_a := absf(atan2(vl_in, vf_in))
		var rough := clampf(maxf(maxf(absf(e), absf(spin0)), slip_a) / maxf(lt, 0.3), 0.0, 1.0)
		var ks := signf(spin0) if absf(spin0) > 0.02 else (signf(vl_in) if absf(vl_in) > 0.05 else (1.0 if randf() < 0.5 else -1.0))
		_land_roll_v += ks * (0.35 + 1.8 * rough) * clampf(0.5 + impact / 12.0, 0.6, 1.3)
		_land_abs = clampf(0.5 + impact / 10.0 + 0.5 * rough, 0.5, 1.0)
		vf *= 1.0 - 0.3 * clampf(absf(vl_in) / vf_in, 0.0, 1.0)
		vh = fwd * vf
	else:
		# pas de remise à l'endroit : la planche garde son orientation réelle (cap compris),
		# c'est la physique de la chute qui la fait taper et se coucher
		_land_fail(spin_err)
		_crash_air = true
		_fall("catapult", "Hélico raté : de travers" if absf(spin_err) >= 0.6 else "Mauvaise réception")
		_crash_air = false

## Réception ratée : rend à _fall l'orientation et la rotation réelles du vol.
func _land_fail(spin_err: float) -> void:
	air_spin = spin_err
	air_spin_rate = _spin_rate_in
	_skid = 0.0

func _splash_at(p: Vector3, force := -1.0) -> void:
	if lod > 1:
		return
	if splash_fx:
		if force < 0.0:
			force = clampf(vh.length() / 12.0, 0.2, 1.0)
		splash_fx.burst(p, force, water_h)
	if spray_fx and Settings.qv("embruns", true):
		spray_fx.burst(Vector3(p.x, water_h + 0.02, p.z), force, hull.global_transform.basis, vh)
	if drops and Settings.qv("droplets", true) and not Settings.qv("embruns", true):
		drops.burst(Vector3(p.x, water_h + 0.05, p.z), force)

# --- Son de choc sur la roche (remi 25 déc.) ----------------------------------
var _rock_snd := false        # le choc en cours est contre de la roche
var _rock_crashed := false    # le gros choc a déjà été joué pour cette chute

static func is_rock(msg: String) -> bool:
	return msg.contains("rocher") or msg.contains("roche ")

func _on_rocky_ground() -> bool:
	var gh: float = main.terrain.height_fast(pos.x, pos.z)
	return gh > water_h - Gear.WFOIL_MAST - 0.05 and (gh > water_h + 0.3 or main.terrain.slope_at(pos.x, pos.z) > 0.3)

## Nouveau choc : contre de la roche ou non.
func rock_hit_start(rock: bool) -> void:
	_rock_snd = rock
	_rock_crashed = false

## Son à jouer à la place de celui émis : pendant une chute dans les rochers, la roche remplace
## l'eau. "" = rien (le gros choc ne se répète pas).
func rock_sound(snd: String) -> String:
	if wing_ctl != null:
		# wingfoil : _ground ne tourne pas, on regarde le fond sous le foil au moment de la chute
		# (un choc contre un rocher ou un obstacle a déjà donné sa matière)
		if state == S.FALL and fall_t <= 0.0 and not _rock_snd:
			rock_hit_start(_on_rocky_ground())
	if not _rock_snd:
		return snd
	match snd:
		"catapult":
			if _rock_crashed:
				return ""
			_rock_crashed = true
			return "rock_crash"
		"splash_big":
			return "rock_hit" if _rock_crashed else rock_sound("catapult")
		"land", "land_soft", "land_mid", "land_hard":
			return "rock_hit"
	return snd

func _ground(dt: float) -> void:
	if state != S.FALL:
		rock_hit_start(false)
	_rock_cd -= dt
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
	if foil:
		# foil : l'aile est ~90 cm sous la carène ; lente, on la remonte à la main (coque seule)
		fin_depth = (Gear.FOIL_MAST + 0.1 - maxf(pos.y - water_h, 0.0)) if spd > 3.0 else 0.25
	# en l'air (saut), la référence est la planche et non l'eau : on survole les rochers et
	# la terre tant que l'aileron passe au-dessus (remi 19 déc. : « sauter par-dessus les rochers »)
	var air := state == S.AIR
	var ref_y := pos.y if air else water_h
	if air:
		fin_depth = 0.44 * fin_k if not foil else 0.3
	if gh > ref_y - fin_depth:
		var slope: float = main.terrain.slope_at(pos.x, pos.z)
		var rocky := slope > 0.3 or gh > water_h + 0.3
		if air:
			# toucher le sol en l'air : réception ratée sur la terre ou sur un rocher
			if pos.y < gh + 0.1 or vy < -1.0 or spd > 3.0:
				_violent_hit(spd, "Réception dans les rochers !" if rocky else "Réception sur la plage !", rocky, absf(vy))
			return
		if spd > 3.0 and (state == S.SAILING or state == S.JIBE) and _crash_t < 0.0:
			if foil:
				# foil : l'aile racle ; doucement la planche retombe, à vitesse elle explose (remi 19 déc.)
				if spd > 7.0 and foil_fly > 0.3:
					_violent_hit(spd, "Foil dans les rochers !" if rocky else "Foil sur le fond !", rocky, 0.0)
					return
				_foil_ground(rocky)
				return
			else:
				if spd > 4.5:
					# aileron qui accroche à vitesse : catapulte énorme, la planche s'arrête net
					_violent_hit(spd, "Aileron dans les rochers !" if rocky else "Aileron dans le sable !", rocky, 0.0)
					if _crash_t < 0.0 and (rocky or spd > 9.0):
						_crash_t = 0.0
						_crash_msg = "Dans les rochers !" if rocky else "Planté sur la plage"
					return
				rock_hit_start(rocky)
				_fall("catapult", "Aileron dans les rochers !" if rocky else "Aileron dans le sable !")
			# la planche s'arrête presque net, le rider continue (vol de catapulte)
			vf *= 0.12
			vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
			pitch_v -= 4.0
			if ai == null and _cam() != null:
				_cam().impulse(1.3)
			return
		if state == S.FALL or state == S.WATER or state == S.WATERSTART or spd <= 3.0:
			vh *= exp(-4.0 * dt)
			vf = vh.length()
			pos.y = maxf(pos.y, gh + 0.02)
			beach_t += dt
			if beach_t > 2.5:
				died.emit("Échoué sur la plage")
		return
	else:
		beach_t = 0.0
	_obstacles(spd)

## Rochers, pontons, bateaux et base sous-marine autour de la planche (appelé aussi par le wingfoil).
func _obstacles(spd: float) -> void:
	if scripted != null:
		return
	var _obs_list: Array = main.props.obstacles_near(pos.x, pos.z)
	if not main.props.dyn_obstacles.is_empty():
		_obs_list = _obs_list + main.props.dyn_obstacles   # bateaux mouillés et zodiacs (lot bateaux_collision_a)
	for o in _obs_list:
		var a: Vector2 = o[0]
		var b: Vector2 = o[1]
		if absf(pos.x - a.x) > 60.0 and absf(pos.x - b.x) > 60.0:
			continue
		var p := Vector2(pos.x, pos.z)
		var ab := b - a
		var tt := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var cp := a + ab * tt
		var d := p.distance_to(cp)
		# la planche (pas seulement son centre) touche l'obstacle
		var half: float = float(o[2]) + 0.6
		var top: float = o[3]
		# en saut, la planche passe par-dessus si elle dépasse le sommet (rocher, balise, ponton)
		var clear_y := top - 0.15
		# en vol sur le foil, le mât est dans l'eau : il bute dans l'obstacle même si la planche est au-dessus
		var low := minf(pos.y, water_h) if foil and state != S.AIR else pos.y
		if d < half and low < clear_y:
			_obstacle_hit(p, cp, d, half, str(o[4]) if o.size() > 4 else "Dans le ponton !")
		elif d < half - 0.3 and state == S.AIR and vy < -0.5 and pos.y < top + 0.25:
			# retombé sur le sommet : réception ratée sur l'obstacle
			pos.y = top + 0.05
			_violent_hit(maxf(spd, absf(vy)), str(o[4]) if o.size() > 4 else "Réception ratée !", true, absf(vy))
	if state == S.AIR and Terrain.is_bretagne():
		# base sous-marine : la tête de mât cogne au plafond, ou le saut finit dans la façade
		var bsm := Terrain.PG_BRETAGNE.BaseSousMarine
		match bsm.choc_toit(pos):
			1:
				pos.y = bsm.PLAFOND - bsm.MAT
				vy = minf(vy, 0.0)
			2:
				pos = bsm.devant(pos)
				_violent_hit(spd, bsm.MSG, true, 0.0)

## Vraie collision contre un rocher, un ponton, un bateau (remi 14 déc. : « je veux pas juste un
## message de mort, faut qu'il y ait de la collision, avec une physique ») : la planche est
## repoussée hors de l'obstacle, la vitesse vers l'obstacle rebondit faiblement, la glissade le
## long continue en perdant de la vitesse et le cap suit la nouvelle trajectoire. Choc léger =
## secousse ; choc frontal fort (> 6,5 m/s vers l'obstacle) = chute en catapulte, sans mort.
func _obstacle_hit(p: Vector2, cp: Vector2, d: float, half: float, msg: String) -> void:
	var v2 := Vector2(vh.x, vh.z)
	var nrm := (p - cp) / d if d > 0.01 else (-v2.normalized() if v2.length() > 0.1 else Vector2(1.0, 0.0))
	pos.x += nrm.x * (half - d + 0.02)
	pos.z += nrm.y * (half - d + 0.02)
	var vn := v2.dot(nrm)
	if vn >= 0.0:
		return
	var impact := -vn
	var v0 := Vector3(vh.x, 0.0, vh.z)
	var vt := v2 - nrm * vn
	v2 = vt * 0.72 - nrm * vn * 0.25
	vh = Vector3(v2.x, vh.y, v2.y)
	var sailing := state == S.SAILING or state == S.JIBE
	if v2.length() > 1.0 and sailing:
		# la planche glisse le long du rocher : le nez suit la trajectoire
		yaw = lerp_angle(yaw, atan2(-v2.x, -v2.y), 0.6)
	vf = v2.dot(Vector2(-sin(yaw), -cos(yaw)))
	if state != S.FALL:
		rock_hit_start(is_rock(msg))
	if impact > (8.0 if sailing else DEATH_IMPACT) and (sailing or state == S.AIR):
		# mortel ou non, le rider est projeté dans l'axe d'arrivée (avant, un choc mortel le laissait sur place)
		_rock_cd = 0.35
		_violent_hit(maxf(impact, v0.length() * 0.9), msg, true, 0.0, v0)
		return
	if _rock_cd > 0.0:
		return
	_rock_cd = 0.35
	if impact > 5.0 and sailing and _crash_t < 0.0:
		# plein pot dans une balise ou un rocher : la planche et la voile s'arrêtent net, le rider
		# est arraché du harnais et part en catapulte vers l'avant, dans l'axe d'arrivée
		_violent_hit(maxf(impact, v0.length() * 0.9), msg, true, 0.0, v0)
		return
	if impact > 1.0:
		rock_hit_start(is_rock(msg))
		sound.emit("land")
		var k := clampf(impact / 6.5, 0.15, 1.0)
		pitch_v -= 2.0 * k
		if ai == null and _cam() != null:
			_cam().impulse(0.3 + 0.6 * k)
		_vib(0.3 + 0.5 * k, 0.4 + 0.5 * k, 0.12 + 0.1 * k)
		if lod <= 1:
			_splash_at(pos, clampf(0.3 + k * 0.6, 0.3, 0.9))
		if impact > 3.0 and ai == null:
			notify.emit("Touché les rochers", "warn")

var _wt_prev := Vector3(1e9, 0.0, 0.0)
var _hit_speed := 0.0

## Choc violent (remi 19 déc.) : aileron qui accroche, foil qui touche, balise ou rocher pleine balle,
## réception sur la terre. Planche et voile s'arrêtent net, le rider est arraché et catapulté
## dans l'axe d'arrivée, d'autant plus loin et haut que le choc est fort, avec salto et looping
## du matériel. Événement ponctuel : aucun coût par image.
func _violent_hit(spd: float, msg: String, rocky: bool, vdown: float, dir := Vector3.ZERO) -> void:
	if state == S.FALL or state == S.WATER or state == S.WATERSTART:
		return
	var d := dir if dir.length() > 0.5 else vh
	d.y = 0.0
	d = d.normalized() if d.length() > 0.1 else Vector3(-sin(yaw), 0, -cos(yaw))
	var e := maxf(spd, vdown)
	var k := smoothstep(4.0, 15.0, e)
	_hit_speed = e
	rock_hit_start(is_rock(msg))
	_crash_air = true
	if not _lethal(e, msg):
		_fall("catapult", msg)
	_crash_air = false
	_hit_speed = 0.0
	# projection : plus on y va fort, plus on vole (jusqu'à ~2,4 fois la catapulte de base)
	# rebond adapté à la vitesse (remi 22 déc. : « même lent on est projeté trop loin ») : m = 0 à
	# basse vitesse (juste un tombé devant), 1 à partir de ~11 m/s (projection pleine d'avant)
	var m := smoothstep(2.0, 11.0, e)
	var up := lerpf(0.6 + e * 0.2, 1.6 + e * 0.2, m)
	# lui garde presque tout son élan ; les pieds arrêtés net le font basculer
	_crash_kick(d * e * lerpf(0.7, 1.0, m) + Vector3(0.0, up, 0.0), Vector3.UP.cross(d) * lerpf(1.2, 7.0, k))
	# matériel : planche et voile stoppées, la planche se met à rouler
	_tb_on = true
	_tb_sep = false
	_tb_p = Vector3.ZERO
	_tb_a = Vector3.ZERO
	_tb_v = Vector3(0.0, lerpf(0.8, 2.2 + e * 0.12, m), -e * 0.05)
	_tb_w = Vector3(-randf_range(1.6, 2.4 + 1.2 * k), randf_range(-1.2, 1.2), randf_range(-1.0, 1.0) * k) * lerpf(0.4, 1.0, m)
	vf = 0.0
	vh = Vector3.ZERO
	if dir.length() > 0.5:
		# choc de face : la planche, légère et rigide, est renvoyée en arrière
		vh = -d * e * 0.2
		vf = vh.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))
		_tb_w *= 1.3
	vy = 0.0
	yaw_rate += randf_range(-1.0, 1.0) * (1.0 + 3.0 * k)
	pitch_v -= 3.0 + 4.0 * k
	if ai == null:
		var cm := _cam()
		if cm != null:
			cm.impulse((1.4 + 1.6 * k) * lerpf(0.5, 1.0, m))
		_vib(0.6 + 0.4 * k, 0.9, 0.35 + 0.3 * k)
		feel.emit(1.0)
	sound.emit("catapult")
	_splash_at(pos, 1.0 if rocky or k > 0.5 else 0.7)
	if lod <= 1:
		_splash_at(pos + d * 1.2, clampf(0.5 + k * 0.5, 0.5, 1.0))

## Éoliennes offshore de Port Gwen (offshore_wind.gd) : franchissement du plan du rotor. Une pale
## touche le gréement = catapulte ; en saut, entre les pales sans les toucher = FINS (une pale
## passée à moins de 1,5 m rapporte plus).
func _wind_farm_check() -> void:
	var farm = main.props.get("farm") if main != null and main.props != null else null
	if farm == null or scripted != null or state == S.FALL or state == S.WATER or state == S.WATERSTART:
		_wt_prev = Vector3(1e9, 0.0, 0.0)
		return
	var r: Dictionary = farm.crossing(_wt_prev, pos)
	_wt_prev = pos
	if r.is_empty():
		return
	var i: int = r["idx"]
	if r["hit"]:
		_crash_air = state == S.AIR
		if not _lethal(vh.length() * 1.15, "Dans les pales !"):
			_fall("catapult", "Dans les pales !")
		_crash_air = false
		return
	if state == S.AIR and r["through"] and pos.y - water_h > 0.5 and farm.cooldown_ready(i):
		farm.start_cooldown(i)
		var close: bool = float(r["margin"]) < farm.NEAR_MISS
		_award(1400 if close else 900, "PALE FRÔLÉE !" if close else "ENTRE LES PALES !", "trick", true, Wallet.blade_fins(close))
		sound.emit("pump")

func _bounds(dt: float) -> void:
	if scripted != null:
		return
	# zone navigable de la map (Porz Gwenn : le large jusqu'à 3,3 km au nord)
	var pb := Terrain.play_bounds()
	var out := pos.z < pb.position.y or pos.x < pb.position.x or pos.x > pb.end.x
	var tu = main.get("tuto")
	if tu != null and tu.active:
		out = false   # le tutoriel se passe exprès au large de la zone
	if out:
		if out_t == 0.0:
			notify.emit("Trop au large : revenez", "warn")
		out_t += dt
		if out_t > 8.0:
			died.emit("Perdu au large")
	else:
		out_t = 0.0

# --- Coincé contre la côte (remi 25 déc.) -------------------------------------
## Presque arrêté trop longtemps à moins de 10 m d'une côte (ou posé sur le fond) : fondu, puis on repart
## debout, voile en drapeau, entre 70 et 100 m du bord.
const COAST_NEAR := 10.0
const COAST_CLEAR := 70.0
const COAST_WAIT := 5.0          # s presque arrêté avant le retour au large
const COAST_WAIT_START := 20.0   # s tant qu'on n'a pas quitté le bord depuis la mise à l'eau
const COAST_STOP := 1.2          # m/s

func _coast_watch(dt: float) -> void:
	if scripted != null:
		return
	if _coast_busy or _crash_t >= 0.0 or beach_t > 0.0 or state == S.FALL or state == S.AIR:
		return
	_coast_cd -= dt
	if _coast_cd <= 0.0:
		_coast_cd = 0.3
		# à bonne allure on n'est pas coincé : inutile de sonder le fond
		_coast_near = vh.length() < 3.0 and _against_coast()
		if not _coast_near and not _coast_armed:
			_coast_armed = not _land_within(pos.x, pos.z, COAST_NEAR * 2.5)
	if not _coast_near or _coast_hold():
		_coast_t = 0.0
		return
	if vh.length() > COAST_STOP:
		_coast_t = maxf(_coast_t - dt, 0.0)
		return
	_coast_t += dt
	if _coast_t < (COAST_WAIT if _coast_armed else COAST_WAIT_START):
		return
	_coast_t = 0.0
	if ai == null and main.has_method("fall_fade"):
		_coast_busy = true
		notify.emit("Retour au large", "warn")
		main.fall_fade(recover)
	else:
		recover()

## Départ à pied depuis la plage, tutoriel, compte à rebours de course : on attend normalement sur place.
func _coast_hold() -> bool:
	if main.get("_beach_walk") == true:
		return true
	var tu = main.get("tuto")
	if tu != null and tu.active:
		return true
	var ra = main.get("race")
	return ra != null and str(main.get("mode")) == "race" and ra.phase == "prep"

## Le fond touche la planche (ou le foil de la wing, qui bloque sur les plages en pente douce).
func _aground() -> bool:
	var draft := Gear.WFOIL_MAST + 0.05 if wing_ctl != null else 0.25
	return main.terrain.height_fast(pos.x, pos.z) > water_h - draft

## Terre à moins de 10 m, fond qui touche, ou calé contre un quai, un rocher ou un bateau tout près du bord.
func _against_coast() -> bool:
	if _aground() or _land_within(pos.x, pos.z, COAST_NEAR, 2.5):
		return true
	var p := Vector2(pos.x, pos.z)
	for o: Array in main.props.obstacles_near(pos.x, pos.z) + main.props.dyn_obstacles:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, o[0], o[1])) < float(o[2]) + 1.5:
			return _land_within(pos.x, pos.z, 40.0)
	return false

## Terre = moins de 50 cm d'eau. step : écart entre les sondes (m), sous la maille du fond (8 m) pour qu'un îlot isolé ne passe pas entre deux.
func _land_within(x: float, z: float, dist: float, step := 7.0) -> bool:
	var rings := maxi(2, ceili(dist / step))
	for r in range(rings, 0, -1):
		var d := dist * float(r) / float(rings)
		var n := maxi(8, ceili(TAU * d / step))
		for i in n:
			var a := float(i) * TAU / float(n)
			if main.terrain.height_fast(x + cos(a) * d, z + sin(a) * d) > -0.5:
				return true
	return false

## Point d'eau libre le plus proche à COAST_CLEAR de toute terre : assez de fond, dans la zone navigable, sans
## obstacle. De préférence sans traverser de terre depuis « from ». Crique fermée : on se contente de moins.
func _offshore_point(from: Vector3) -> Dictionary:
	for clear: float in [COAST_CLEAR, COAST_CLEAR * 0.6, COAST_CLEAR * 0.35]:
		var o := _offshore_at(from, clear)
		if not o.is_empty():
			return o
	return {}

func _offshore_at(from: Vector3, clear: float) -> Dictionary:
	var pb := Terrain.play_bounds().grow(-60.0)
	var across := {}
	for ri in 17:
		var r := clear - 10.0 + 15.0 * float(ri)
		var best := {}
		var deep := 0.0
		for i in 24:
			var a := float(i) * TAU / 24.0
			var dir := Vector3(cos(a), 0.0, sin(a))
			var q := from + dir * r
			var dep: float = -main.terrain.height_fast(q.x, q.z)
			if dep < 2.0 or dep <= deep or not pb.has_point(Vector2(q.x, q.z)):
				continue
			if _land_within(q.x, q.z, clear, 7.0 if ai == null else 12.0) or not _free_water(q):
				continue
			if _land_between(from, dir, r):
				if across.is_empty():
					across = {"pos": q}
				continue
			deep = dep
			best = {"pos": q}
		if not best.is_empty():
			return best
	return across

## Terre retrouvée après avoir quitté le bord (îlot, pointe, digue).
func _land_between(from: Vector3, dir: Vector3, r: float) -> bool:
	var wet := false
	var d := 0.0
	while d < r:
		var land: bool = main.terrain.height_fast(from.x + dir.x * d, from.z + dir.z * d) > -0.2
		if land and (wet or d > 45.0):
			return true
		wet = wet or not land
		d += 6.0
	return false

## Ni rocher, ni ponton, ni bateau à moins de 20 m, ni autre rider à moins de 15 m.
func _free_water(q: Vector3) -> bool:
	var p := Vector2(q.x, q.z)
	var obs: Array = main.props.dyn_obstacles.duplicate()
	for c: Vector2 in [Vector2(-20, -20), Vector2(20, -20), Vector2(-20, 20), Vector2(20, 20)]:
		obs.append_array(main.props.obstacles_near(p.x + c.x, p.y + c.y))
	for o: Array in obs:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, o[0], o[1])) < float(o[2]) + 20.0:
			return false
	var others: Array = []
	var cr = main.get("crowd")
	if cr != null:
		others.append_array(cr.riders)
	others.append(main.get("player"))
	var sp = main.get("split")
	if sp != null and sp.active:
		others.append(sp.p2)
	for o in others:
		if o != null and o != self and p.distance_to(Vector2(o.pos.x, o.pos.z)) < 15.0:
			return false
	return true

## Amure (signe de twa, lu par _fall_reset qui met la planche au travers) : on garde la même, sauf si elle ramène
## sur la terre et que l'autre est dégagée.
func _offshore_tack(q: Vector3) -> float:
	var keep := 1.0 if twa >= 0.0 else -1.0
	var wd: Vector2 = main.wind.at(q.x, q.z)
	var from_a := atan2(wd.x, wd.y)
	for s: float in [keep, -keep]:
		var y := from_a + s * deg_to_rad(95.0)
		var free := true
		for d in range(20, 201, 15):
			if main.terrain.height_fast(q.x - sin(y) * d, q.z - cos(y) * d) > -1.0:
				free = false
				break
		if free:
			return s
	return keep

# --- Visuel -----------------------------------------------------------------

## Vrai si le prochain _update_visuals recalcule la toile et le corps (voir vis_every).
func vis_due() -> bool:
	return _vis_n + 1 >= vis_every


func _update_visuals(dt: float) -> void:
	PerfLog.b()
	global_position = pos
	# IA lointaine : la toile et le corps ne sont recalculés qu'une image sur vis_every
	_vis_acc += dt
	_vis_n += 1
	var vis_full := _vis_n >= vis_every
	if vis_full:
		_vis_n = 0
	_land_soft = move_toward(_land_soft, 0.0, dt * 0.9)
	# sauts_b : ressort de roulis de réception (w0 9, amortissement 0,3) et genoux qui encaissent
	if absf(_land_roll) > 0.0005 or absf(_land_roll_v) > 0.0005:
		_land_roll_v += (-81.0 * _land_roll - 5.4 * _land_roll_v) * dt
		_land_roll = clampf(_land_roll + _land_roll_v * dt, -0.45, 0.45)
	else:
		_land_roll = 0.0
		_land_roll_v = 0.0
	_land_abs = move_toward(_land_abs, 0.0, dt * 1.4)
	if state != S.AIR:
		_air_roll = lerpf(_air_roll, 0.0, 1.0 - exp(-10.0 * dt))
		_tt = move_toward(_tt, 0.0, dt * 2.6)
		_fo1 = move_toward(_fo1, 0.0, dt * 5.0)
		_fo2 = move_toward(_fo2, 0.0, dt * 4.0)
		_tw = move_toward(_tw, 0.0, dt * 4.5)
	_skid = lerp_angle(_skid, 0.0, 1.0 - exp(-lerpf(2.6, 1.3, _land_soft) * dt))
	_stumble = move_toward(_stumble, 0.0, dt * 0.9)
	if vague_k > 0.0 or _vg_lean != 0.0:
		var vgl := clampf(0.85 * atan(maxf(vague_v, 9.0) * yaw_rate / G), -0.95, 0.95) * vague_k * (0.0 if state == S.AIR else 1.0)
		_vg_lean = lerpf(_vg_lean, vgl, 1.0 - exp(-6.0 * dt)) if absf(_vg_lean) + absf(vgl) > 0.001 else 0.0
	rotation = Vector3(0, yaw + (air_spin if state == S.AIR else _skid), _vg_lean)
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
		_sp_s = lerpf(_sp_s, sp, 1.0 - exp(-(4.0 + 10.0 * vague_k) * dt))
		# remi : sur les vagues la planche se cabrait : pente prise en compte bornée
		sp = clampf(_sp_s, -0.35 - 0.65 * vague_k, 0.35 + 0.65 * vague_k)
		# pied de mât reculé = nez qui se lève, avancé = planche collée
		sp += planing * (0.02 + 0.035 * (1.0 - mf) + 0.012 * (bh - 0.5))
		# slalom : le nez se lève avec la vitesse (la planche vole sur l'arrière et l'aileron)
		sp += _b_nose * planing * smoothstep(6.0, 14.0, vh.length())
		var sr := atan(-(_last_ws.y * right.x + _last_ws.z * right.z))
		if foil:
			# en vol l'assiette est celle du foil (appui des pieds), plus la pente de la mer
			sp = lerpf(sp, foil_pitch, foil_fly)
			sr *= 1.0 - foil_fly
		# jibe : la planche se couche sur le rail intérieur, d'autant plus que la courbe est
		# engagée (même formule tout du long, _jb_lean lissé : pas de saut au passage de la voile)
		# remi (14 déc.) : en jibe carvé / racing la planche se couche franchement sur la carre
		# intérieure, 25-30° en carve, 35-40° en racing (avant ~16° et ~25°, pieds tordus)
		# remi (26 déc.) : racing jibe encore plus couché, pour une sensation plus impressionnante :
		# environ 50° au lieu de 36° (pas en vol sur foil : l'aile sortirait de l'eau)
		var lay_more := JB_RACE_LAY * (1.0 - foil_fly) if foil else JB_RACE_LAY
		var ck: float = 0.32 + _jb_lean * [0.0, 0.38, 0.6 + 0.25 * _jb_press + 0.6 * lay_more][_jb_kind]
		var c_max: float = 0.6 + _jb_lean * [0.0, 0.15, 0.22 + 0.2 * lay_more][_jb_kind]
		# angle de la planche réglé par le joueur, engagé et relâché avec la courbe
		var jh := lerpf(1.0, JibeTune.heel_mult(_jt_edge), _jb_lean)
		ck *= jh
		c_max *= jh
		# réglage « angle de la planche » au maximum : pas plus de 56°, au-delà les mains décrochent
		c_max = minf(c_max, maxf(0.98, (0.6 + _jb_lean * 0.22) * jh))
		var carve: float = yaw_rate * ck * clampf(vf / 8.0, 0.0, 1.0)
		carve = c_max * tanh(carve / c_max)
		if vague_k > 0.0:
			carve = -0.25 * _vg_lean        # le reste de la gîte vient de l'ensemble, couché d'un bloc
		if state == S.FALL or state == S.WATER:
			carve = 0.0
		# ressort sous-amorti : la planche rebondit sur le clapot
		# remi 1er janv. (« ça vibrote, l'amorti doit être plus ample et plus doux ») : ressort plus lent
		# (1 Hz au lieu de 1,4) et mieux amorti : la planche répond par un grand mouvement, sans rebondir
		var w0 := lerpf(CHOP_W0, 3.2, _land_soft)
		var zeta := lerpf(0.8, CHOP_ZETA, planing) * (0.8 + mf * 0.4)
		if state != S.SAILING and state != S.JIBE:
			zeta = 0.9
		zeta = lerpf(zeta, 1.0, _land_soft)
		w0 = lerpf(w0, 10.0, vague_k)
		if _cr_free and state == S.FALL:
			w0 = 5.0   # planche à l'envers ou sur la tranche : elle se retourne et se couche sans claquer
		var nose_rise := (hn - _prev_nose) / maxf(dt, 0.001)
		_prev_nose = hn
		chatter = lerpf(chatter, 0.0, 1.0 - exp(-4.0 * dt))
		if planing > 0.3 and nose_rise > 0.4 and on_water and foil_fly < 0.5:
			# le nez percute une vague de clapot
			# wishbone haut : planche plus légère sur les pieds, elle tape et décolle plus dans le clapot
			var kick := minf(nose_rise * planing * clampf(vh.length() / 12.0, 0.3, 1.5) * (1.3 - mf * 0.6) * (1.0 + (bh - 0.5) * 0.5) * _b_chop, 2.4)
			pitch_v += kick * 0.12
			chatter = minf(chatter + kick * 0.05, 1.0)
		var e := wrapf(sp - pitch, -PI, PI)
		pitch_v += (w0 * w0 * e - 2.0 * zeta * w0 * pitch_v) * dt
		pitch_v = clampf(pitch_v, -3.0, 3.0)
		pitch += pitch_v * dt
		var plim := 1.0 + 0.6 * _land_soft
		if state != S.FALL or not _cr_free:
			pitch = clampf(pitch, -plim, plim)
		# sur l'eau (hors réception amortie) : le nez ne monte jamais franchement au-dessus de
		# la pente de la mer, la poupe ne s'enfonce pas (plus de planche cabrée vers l'arrière)
		if _land_soft < 0.05 and (state == S.SAILING or state == S.JIBE or state == S.TACK):
			var p_hi := sp + 0.1
			var p_lo := sp - 0.2
			if pitch > p_hi:
				pitch = p_hi
				pitch_v = minf(pitch_v, 0.0)
			elif pitch < p_lo:
				pitch = p_lo
				pitch_v = maxf(pitch_v, 0.0)
		# grande vitesse : la planche clapote en continu, de plus en plus fort et vite
		var hs := 0.0
		if on_water and (state == S.SAILING or state == S.JIBE):
			hs = clampf((vh.length() - 8.0) / 9.0, 0.0, 1.0) * planing * (1.0 - foil_fly)
			# 23 déc. gros temps : la planche tape et rebondit plus dans le clapot (+30 % à 35 nds)
			hs = minf(hs * (1.0 + 0.3 * Settings.storm_fx()), 1.3)
		chatter = maxf(chatter, hs * 0.55 * minf(_b_chop, 1.6))
		if hs > 0.0:
			chatter = maxf(chatter, 0.2 * Settings.storm_fx() * planing)
		var ts: float = main.time_s
		var fq := 1.0 + hs * 0.6
		# rebonds lents et doux (2 à 4 par seconde au lieu d'une vibration à 5-6 Hz)
		# 1er janv. : toutes les cadences du clapot ralenties d'environ 40 %, amplitudes montées de 40 à 60 %
		var tap := maxf(sin(ts * 5.2 * fq) + 0.6 * sin(ts * 7.9 * fq + 1.3) + 0.4 * sin(ts * 2.6 + 0.4), 0.0)
		# remi 16 déc. : tremblements atténués (POV insupportable) : amplitudes /2-3, fréquences plus basses
		# remi 18 déc. : la planche clapote plus (rebonds et tangage x1,8), y compris à vitesse moyenne
		var lo := clampf(vh.length() / 6.0, 0.0, 1.0) * (1.0 - hs) * (1.0 if (on_water and (state == S.SAILING or state == S.JIBE)) else 0.0)
		var tap2 := maxf(sin(ts * 4.0) + 0.7 * sin(ts * 6.1 + 2.0), 0.0)
		bounce_y = maxf(pitch - sp, 0.0) * 0.2 + chatter * 0.009 * sin(ts * 5.0) + hs * 0.03 * tap * _b_chop + lo * 0.012 * tap2 * _b_chop
		_chop_p = hs * (0.019 * sin(ts * 4.4 * fq + 0.7) + 0.014 * tap) * _b_chop + lo * 0.013 * sin(ts * 3.0 + 0.2) * _b_chop
		# visuel : nez et poupe ne plongent pas dans la face d'une vague (pente bornée plus
		# haut) : la planche est relevée pour que le dessous reste à moins de 4 cm sous l'eau
		# aux deux bouts ; un peu d'eau peut passer sur le pont, jamais la moitié de la planche
		var by := pos.y + bounce_y
		# sauf pendant l'enfoncement d'une réception, voulu
		var dip := -_dunk + maxf(hn - 0.04 - (by + sin(pitch) * 1.05), ht - 0.04 - (by - sin(pitch) * 1.0))
		bounce_y += clampf(dip, 0.0, 0.4)
		# au planing la planche « sautille » : 1 à 2° de tangage rapide que les jambes amortissent,
		# la voile et le haut du corps restent stables (le gréement compense, voir plus bas)
		if on_water and (state == S.SAILING or state == S.JIBE):
			var amp := deg_to_rad(0.85 + 1.25 * hs + 0.3 * chatter) * planing
			_bob = amp * (sin(ts * 2.2 * fq + 0.3) * 0.6 + sin(ts * 3.3 * fq + 2.1) * 0.3 + sin(ts * 1.3 + 1.0) * 0.25)
		else:
			_bob = lerpf(_bob, 0.0, 1.0 - exp(-6.0 * dt))
		roll = lerp_angle(roll, sr + carve, 1.0 - exp(-(3.2 + 5.0 * vague_k) * dt))
	else:
		pitch_v = 0.0
		chatter = lerpf(chatter, 0.0, 1.0 - exp(-6.0 * dt))
		_chop_p = lerpf(_chop_p, 0.0, 1.0 - exp(-8.0 * dt))
	# rebond lissé : au décollage la planche ne retombe pas d'un coup sur sa position de vol
	_bounce_s = lerpf(_bounce_s, bounce_y, 1.0 - exp(-6.0 * dt))
	bounce_y = _bounce_s
	# secousses : la planche encaisse tout ; on isole leur part rapide (passe-haut) pour que
	# les jambes l'absorbent et que gréement, buste, bras et tête restent stables
	var hp_p := pitch + _chop_p + _bob
	_shk_lp_p = lerpf(_shk_lp_p, hp_p, 1.0 - exp(-2.2 * dt))
	_shk_lp_y = lerpf(_shk_lp_y, bounce_y, 1.0 - exp(-2.2 * dt))
	if state == S.SAILING or state == S.JIBE:
		_shk_p = clampf(hp_p - _shk_lp_p, -0.1, 0.1) * 0.5
		_shk_y = clampf(bounce_y - _shk_lp_y, -0.05, 0.05) * 0.5
	else:
		_shk_p = lerpf(_shk_p, 0.0, 1.0 - exp(-8.0 * dt))
		_shk_y = lerpf(_shk_y, 0.0, 1.0 - exp(-8.0 * dt))
	# amorti_a : hauteur filtrée du gréement et du corps (voir iso_* plus haut)
	var by_now := pos.y + bounce_y
	var iso_on := (state == S.SAILING or state == S.JIBE or state == S.TACK) and foil_fly < 0.5 and _land_abs < 0.05
	var bvy := (by_now - _iso_by) / maxf(dt, 0.0001)
	_iso_by = by_now
	if iso_on and absf(by_now - _iso_y) < 0.8:
		var iw := TAU * iso_freq
		var isub := maxi(1, int(ceil(dt / 0.008)))
		var ih := dt / float(isub)
		for _i in isub:
			_iso_v += (iw * iw * (by_now - _iso_y) - 2.0 * iso_zeta * iw * _iso_v) * ih
			_iso_y += _iso_v * ih
	else:
		_iso_y = by_now
		_iso_v = clampf(bvy, -6.0, 6.0)
	_iso_k = lerpf(_iso_k, 1.0 if iso_on else 0.0, 1.0 - exp(-(4.0 if iso_on else 9.0) * dt))
	var iso_new := clampf((_iso_y - by_now) * iso_gain, -iso_down, iso_up) * _iso_k
	# foil qui sort de l'eau : le filtre s'arrête d'un coup, la voile et le corps sautaient de 10 cm en une image
	if _iso_was and not iso_on and foil_fly >= 0.5 and (state == S.SAILING or state == S.JIBE or state == S.TACK):
		_iso_res = _iso_off - iso_new
		_iso_res_v = clampf(_iso_off_v, -1.0, 1.0)
	_iso_was = iso_on
	_iso_res_v += (-ISO_RES_W * ISO_RES_W * _iso_res - 2.0 * ISO_RES_W * _iso_res_v) * dt
	_iso_res += _iso_res_v * dt
	iso_new = clampf(iso_new + _iso_res, -iso_down, iso_up)
	_iso_off_v = (iso_new - _iso_off) / maxf(dt, 0.0001)
	_iso_off = iso_new
	# saut : impulsion jambes tendues, puis genoux groupés qui ramènent la planche sous le
	# rider (la planche monte, le corps garde sa trajectoire), jambes tendues avant l'impact
	var tuck_t := 0.0
	if state == S.AIR:
		var hgt := maxf(pos.y - water_h, 0.0)
		tuck_t = smoothstep(0.08, 0.3, air_time)   # sauts_b : d'abord l'appel jambes tendues, puis groupé
		if vy < 0.0:
			# groupé jusqu'à l'approche de l'eau (remi 18 déc.), jambes tendues juste avant l'impact
			tuck_t *= smoothstep(0.1, 0.5, hgt)
	_tuck = lerpf(_tuck, tuck_t, 1.0 - exp(-12.0 * dt))
	# pose de saut : tout le vol, sauf les petits rebonds sur le clapot (moins de 25 cm)
	var ap_t := 0.0
	if state == S.AIR:
		var apex := maxf(maxf(pos.y - water_h, 0.0) + pow(maxf(vy, 0.0), 2.0) / (2.0 * G * maxf(air_grav, 1.0)), max_height)
		# pied sorti du strap (one-footer, no-footer) : la figure garde sa propre pose
		ap_t = smoothstep(0.25, 0.6, apex) * (1.0 - maxf(_fo1, _fo2))
	_air_pose = move_toward(_air_pose, ap_t, 4.0 * dt)
	_air_hand_step(dt)
	var hb := Basis(Vector3.UP, -side * 0.5 * _tw) * Basis(Vector3.RIGHT, pitch + _chop_p + _bob - 0.25 * _tw) * Basis(Vector3.BACK, roll + _air_roll + _land_roll)
	var h_org := Vector3(0, bounce_y + TUCK_LIFT * _tuck, 0)
	# looping : on tourne autour du centre de masse planchiste + gréement (~1,6 m au-dessus
	# de la planche), pas autour de la planche ; sinon la voile passe sous l'eau à mi-tour.
	# Seulement pendant une vraie rotation (air_rot), les sauts simples ne changent pas.
	# À la réception le pivot s'efface en douceur (avant : saut de position d'un coup).
	var lk := smoothstep(0.4, 1.2, absf(air_rot)) if state == S.AIR else 0.0
	if lk >= _loop_k:
		_loop_k = lk
	else:
		_loop_k = lerpf(_loop_k, lk, 1.0 - exp(-(4.5 if _cr_free else 2.5) * dt))
	if _loop_k > 0.001:
		h_org += (LOOP_PIVOT - hb * LOOP_PIVOT) * _loop_k
	hull.transform = Transform3D(hb, h_org)
	_air_up_step(hb, dt)

	# pieds dans les footstraps dès qu'on approche du planing (vitesse qui monte), en reculant
	# progressivement : pied avant puis pied arrière glissent vers l'arrière de la planche
	# hors planing : pieds hors des straps ; on les enfile une fois la planche lancée
	var pre_plane := smoothstep(0.15, 0.55, planing) * smoothstep(3.8, 5.8, vh.length())
	var straps_target := pre_plane if (state == S.SAILING or state == S.JIBE or state == S.AIR) else 0.0
	if state == S.AIR:
		straps_target = in_straps   # en l'air le planing retombe : le pied avant sortait du strap en plein vol
	in_straps = move_toward(in_straps, straps_target, dt * 1.4)
	if state == S.WATER or state == S.WATERSTART:
		# waterstart : pied arrière entre les straps, pied avant à son strap ; debout, il n'a plus qu'un
		# pas à faire pour chausser l'arrière (ou il avance vers le mât s'il ne plane pas)
		_step_on = true
		_step_k = WS_STEP
		_ws_hold = WS_HOLD
	elif _ws_hold > 0.0 and straps_target <= 0.6 and state != S.AIR:
		# à peine debout et pas encore au planing : il se pose avant d'avancer vers le mât, sinon le pied
		# partait pendant que le corps finissait de se redresser (bassin tiré de 10 cm d'un coup)
		_ws_hold -= dt
		_step_low = 0.0
	elif state != S.AIR:
		_ws_hold = 0.0
		if straps_target > 0.6:
			_step_on = true
			_step_low = 0.0
		elif straps_target < 0.25:
			# ralentissement bref (réception, creux de vague) : les pieds restent dans les straps
			_step_low += dt
			if _step_low > 0.4:
				_step_on = false
		else:
			_step_low = 0.0
		_step_k = move_toward(_step_k, 1.0 if _step_on else 0.0, dt / (STEP_IN if _step_on else STEP_OUT))

	# côté visuel de la voile (bascule animée à l'empannage)
	var vis_side := side
	# le wishbone suit l'écoute en douceur (elle se rapproche déjà de l'axe quand le vent apparent avance)
	var spd01 := clampf((vh.length() - 5.0) / 10.0, 0.0, 1.0) * planing
	# réglages de la voile (mode réglage F4, valeurs du code par défaut ; angles en degrés)
	var tv: Dictionary = Tuning.sail_of()
	var sspd := clampf((vh.length() - float(tv["spd_v0"])) / maxf(float(tv["spd_v1"]) - float(tv["spd_v0"]), 0.1), 0.0, 1.0) * planing
	# open_fast remplace open_speed (0,45) : à fond, la voile affichée était deux fois plus fermée que
	# l'angle d'écoute calculé (10° au lieu de 24° au travers) ; remi 26 déc. : « trop fermée »
	var sa_t := sheet_angle * lerpf(1.0, float(tv["open_planing"]), planing * clampf(sheet * 1.4, 0.0, 1.0)) * lerpf(1.0, float(tv["open_fast"]), sspd * clampf(sheet * 1.4, 0.0, 1.0))
	# angle maxi plus petit en vitesse (remi 26 déc. : au largue la voile partait trop loin) ; en
	# choquant, elle peut encore s'ouvrir un peu pour que le geste se voie
	var op_fast := float(tv["open_fast_max"]) + OPEN_EASE * (1.0 - smoothstep(0.0, 0.5, sheet))
	var op_max := float(tv["open_max"])
	sa_t = minf(sa_t, deg_to_rad(lerpf(op_max, minf(op_max, op_fast), clampf(sspd * 2.0, 0.0, 1.0))))
	if ai_open != 0.0 and state == S.SAILING:
		sa_t = maxf(sa_t + deg_to_rad(ai_open), deg_to_rad(float(tv["open_min"])))   # IA : chacune sa façon de border
	# jibe planant / racing : wishbone tenu près de l'axe pendant que le gréement se couche
	# vers l'intérieur du virage (la toile s'ouvre à plat au-dessus de l'eau)
	sa_t = lerpf(sa_t, JibeTune.sheet_angle(_jt_open), _jb_rig)
	# voile couchée : bordée à fond, le wishbone reste parallèle à l'eau (sinon son bout plonge)
	sa_t = lerpf(sa_t, NAT_LAY_SHEET, _jb_lay * clampf(float(Tuning.body_g_of().get("nat_lay", 1.0)), 0.0, 1.0))
	# waterstart (remi 18 déc.) : la voile ne s'ouvre pas en sortant de l'eau, elle reste bordée
	# pendant la sortie puis se desserre doucement quand la planche a pris de la vitesse
	if state == S.WATERSTART:
		_ws_sa = maxf(_ws_sa, smoothstep(0.1, 0.7, _ws_k()))
	elif state == S.SAILING:
		_ws_sa = move_toward(_ws_sa, 0.0, dt * 0.3 * clampf(vh.length() / 4.0, 0.35, 1.0))
	else:
		_ws_sa = 0.0
	sa_t = lerpf(sa_t, minf(sa_t, WS_SA_TIGHT), smoothstep(0.0, 0.5, _ws_sa))
	# en saut la voile est plutôt ouverte (remi 26 déc., photos), un peu moins si on borde
	if state == S.AIR:
		sa_t = lerpf(sa_t, maxf(sa_t, deg_to_rad(float(tv.get("air_open", AIR_OPEN)))), _air_pose)
	_sa_vis = lerpf(_sa_vis, sa_t, 1.0 - exp(-float(tv["open_smooth"]) * dt))
	var hb_t := spd01 * 0.65 if (state == S.SAILING or state == S.JIBE) else 0.0
	_hang_back = lerpf(_hang_back, hb_t, 1.0 - exp(-2.5 * dt))
	var sh_t := 0.0
	if state == S.SAILING and hooked:
		sh_t = maxf(spd01, smoothstep(9.0, 16.0, app_wind.length()) * planing)
	_speed_hang = lerpf(_speed_hang, sh_t, 1.0 - exp(-2.0 * dt))
	# pompage : on tire la voile vers soi (bordée un peu plus), puis on la relâche
	var pd := _pump_door()
	var sa := maxf(_sa_vis + deg_to_rad(float(tv["pump_pull"]) if pd > 0.0 else float(tv["pump_release"])) * pd * PUMP_AMP, deg_to_rad(float(tv["open_min"])))
	if flip_anim > 0.0:
		var k := 1.0 - flip_anim
		# la voile pivote autour du mât, le wishbone passe par-dessus le nez, devant le rider :
		# un seul mouvement continu (pas d'arrêt du wishbone devant le nez), de l'angle
		# d'écoute de l'ancien bord jusqu'à celui du nouveau, en passant par PI
		var th := lerpf(_sa_vis, TAU - _sa_vis, smoothstep(0.0, 1.0, k))
		if th <= PI:
			vis_side = flip_from_side
			sa = th
		else:
			sa = TAU - th
	elif state == S.TACK:
		# la voile passe dans le lit du vent, wishbone dans l'axe
		var k2 := clampf(man_t / _tk_dur, 0.0, 1.0)
		sa = lerpf(_sa_vis, 0.12, sin(k2 * PI))
	elif state == S.WATER or state == S.FALL and fall_t > 0.45:
		# dans l'eau : voile à plat (sinon, mât couché, la voile se dresse comme un mur)
		# (chute fluide) rampe continue : avant, le wishbone sautait d'un coup à plat
		_flat_k = move_toward(_flat_k, 1.0, dt * 2.2) if state == S.FALL else 1.0
	elif state == S.WATERSTART:
		# le vent passe sous la voile : elle se borde en se soulevant, avant que le corps suive
		_flat_k = 1.0 - smoothstep(0.0, 0.75, _ws_k())
	else:
		_flat_k = 0.0
	_vis_side = vis_side

	# vite : voile très bordée, couchée au vent et vers l'arrière
	# vite : gréement nettement couché au vent et vers l'avant, rider en contrepoids
	# à haute vitesse le gréement reste vers 27° au vent (plus couché, il paraissait renversé)
	# à basse vitesse la voile reste plus droite, même si elle tire (sinon elle tombe sur le rider)
	# remi (12 déc.) : beaucoup moins couché au vent avec la vitesse (il partait à 40-50°
	# et la voile finissait dans l'eau) : ~10° au départ, ~17° plafond à fond
	var v_k := smoothstep(float(tv["tilt_v0"]), maxf(float(tv["tilt_v1"]), float(tv["tilt_v0"]) + 0.01), vh.length())
	var tilt_target := deg_to_rad(float(tv["tilt_base"])) + deg_to_rad(float(tv["tilt_lean"])) * minf(lean, 1.0) * lerpf(float(tv["tilt_lean_slow"]), 1.0, v_k) * (1.0 - float(tv["tilt_lean_cut"]) * sspd) \
			+ deg_to_rad(float(tv["tilt_speed"])) * sspd + deg_to_rad(float(tv["tilt_hang"])) * _speed_hang + minf(_reach_tilt, deg_to_rad(float(tv["tilt_reach"]))) * v_k
	# 23 déc. (remi) : la voile de wave est moins penchée au vent ; le slalom reste comme avant
	if Settings.sail_model == "wave":
		tilt_target *= 0.85
	if state == S.SAILING or state == S.JIBE:
		tilt_target = minf(tilt_target, deg_to_rad(float(tv["tilt_max"])))
	# vite : mât incliné vers la poupe (un peu moins qu'avant), bordure fermée contre la planche
	var rake := deg_to_rad(float(tv["rake_base"])) + deg_to_rad(float(tv["rake_planing"])) * planing + deg_to_rad(float(tv["rake_speed"])) * sspd \
			+ deg_to_rad(float(tv["rake_hang"])) * _speed_hang - steer * deg_to_rad(float(tv["rake_steer"])) + (deg_to_rad(float(tv["rake_air"])) * air_back if state == S.AIR else 0.0)
	if state != S.AIR:
		rake = clampf(rake, deg_to_rad(float(tv["rake_min"])), deg_to_rad(float(tv["rake_max"])))
	# windfoil en vol : gréement redressé (bien moins de quête), un peu moins couché au vent ; les
	# manœuvres et le saut, réglés à part plus bas, gardent leurs inclinaisons
	_foil_pose = move_toward(_foil_pose, foil_fly if (foil and wing_ctl == null and state != S.FALL and state != S.WATER) else 0.0, dt * FOIL_POSE_RATE)
	if _foil_pose > 0.0:
		var fpk := smoothstep(0.0, 1.0, _foil_pose)
		tilt_target = lerpf(tilt_target, tilt_target * FOIL_TILT_K, fpk)
		rake = lerpf(rake, rake * FOIL_RAKE_K + FOIL_RAKE_ADD, fpk)
	if flip_anim > 0.0:
		# pendant le passage de la voile : gréement droit, un peu vers l'avant
		# remi 19 déc. : le gréement se redresse vite puis reprend son inclinaison dès la 2e moitié
		# du passage (avant, il restait droit presque jusqu'à la fin, rider collé au wishbone)
		var fp := 1.0 - flip_anim
		var fk := sin(fp * PI) if fp <= 0.5 else 1.0 - smoothstep(0.5, JB_BACK_END, fp)
		tilt_target = lerpf(tilt_target, 0.05, fk)
		# 26 déc. : mât ramené vers le rider (avant : poussé vers l'avant, prises à 50 cm devant lui et
		# plus haut que sa tête, il devait se coucher sur le mât pour les tenir)
		rake = lerpf(rake, JB_FLIP_RAKE, fk)
	# jibe planant / racing (remi 13 déc.) : 1) à l'entrée du virage, le rider pousse le
	# gréement vers l'avant et vers l'intérieur de la courbe (côté sous le vent) : le haut du
	# mât vise le centre du virage, la toile s'ouvre à plat au-dessus de l'eau (jamais dedans :
	# boucle anti-plongée plus bas) ; 2) en fin de courbe il le redresse (relance de puissance)
	# et lâche la main arrière ; 3) la voile passe de l'autre côté. Tout est lissé.
	var jr_t := 0.0
	var up_t := 0.0
	if state == S.JIBE and not jibe_flipped and _jb_kind != JK_SLOW:
		# redressement juste avant le flip (racing : avant la zone de flip idéale)
		up_t = smoothstep(-0.3, -0.06, jibe_phi) if _jb_kind == JK_RACE else smoothstep(-0.48, -0.24, jibe_phi)
		jr_t = (0.75 if _jb_kind == JK_CARVE else 0.8 + 0.2 * _jb_press) * (1.0 - up_t)
	elif state == S.JIBE and not jibe_flipped:
		up_t = smoothstep(-0.5, -0.15, jibe_phi)
	_jb_rig = lerpf(_jb_rig, jr_t, 1.0 - exp(-(4.0 if jr_t > _jb_rig else 4.5) * dt))
	_jb_up = lerpf(_jb_up, up_t, 1.0 - exp(-5.0 * dt))
	# main arrière lâchée dans la fin du redressement ; tenue jusqu'à la fin du passage
	if state == S.JIBE and not jibe_flipped:
		_jb_rel = lerpf(_jb_rel, smoothstep(0.55, 1.0, up_t), 1.0 - exp(-6.0 * dt))
	elif flip_anim <= 0.0:
		_jb_rel = 0.0
	var jc_t := 1.0 if state == S.JIBE and not jibe_flipped and _jb_kind != JK_SLOW else 0.0
	# le pied arrière va sur le rail intérieur dès l'entrée de la courbe et y reste jusqu'au changement de pieds
	var js_t := 1.0 if (state == S.JIBE and not jibe_flipped and _jb_kind != JK_SLOW and man_t > 0.15) or (flip_anim > 0.6 and _jb_step > 0.5) else 0.0
	_jb_step = move_toward(_jb_step, js_t, dt * (2.6 if js_t > _jb_step else 4.0))
	_jb_carve = lerpf(_jb_carve, jc_t, 1.0 - exp(-5.0 * dt))
	var jl_t := 1.0 if (state == S.JIBE and (PI - _jb_out) - jibe_phi > 0.35) else 0.0
	_jb_lean = lerpf(_jb_lean, jl_t, 1.0 - exp(-3.0 * dt))
	# racing : voile couchée (laydown) vers l'intérieur et l'arrière, toile presque à plat sur l'eau,
	# tant que la carre est tenue ; elle se relève avec le redressement d'avant passage
	var nat_lay := clampf(float(Tuning.body_g_of().get("nat_lay", 1.0)), 0.0, 1.5)
	var lay_b := minf(0.6 + NAT_LAY_HOLD * nat_lay, 0.9)
	var lay_t := (lay_b + (1.0 - lay_b) * _jb_press) * (1.0 - up_t) if (state == S.JIBE and not jibe_flipped and _jb_kind == JK_RACE and man_t > 0.25) else 0.0
	_jb_lay = lerpf(_jb_lay, lay_t, 1.0 - exp(-(2.6 if lay_t > _jb_lay else 4.0) * dt))
	if _jb_rig > 0.001:
		# ramené vers le rider si ses mains n'atteignent plus le wishbone (curseurs extrêmes)
		tilt_target = lerpf(tilt_target, -(JibeTune.TILT_IN + (JB_LAY_TILT + NAT_LAY_TILT * nat_lay * _jb_lay_cap) * _jb_lay) * JibeTune.rig_mult(_jt_rig) + minf(_reach_tilt, 0.12), _jb_rig)
		rake = lerpf(rake, lerpf(JibeTune.RAKE_IN, JB_LAY_RAKE + NAT_LAY_RAKE * nat_lay * _jb_lay_cap, _jb_lay) * JibeTune.rig_mult(_jt_rig), _jb_rig)
	if _jb_up > 0.001:
		# redressé : mât droit, un peu au vent, toile bordée = elle tire
		tilt_target = lerpf(tilt_target, 0.12, _jb_up * (1.0 - _jb_rig))
	if state == S.TACK:
		tilt_target = 0.0
		# mât presque droit pendant que le rider passe devant (incliné vers l'arrière, il s'éloigne des bras)
		rake = lerpf(0.25, 0.02, sin(PI * clampf(man_t / _tk_dur, 0.0, 1.0)))
	elif state == S.FALL:
		# gréement libre : voir _rig_fall
		flutter = 1.0
	elif state == S.WATER:
		# voile sortie de l'eau et tenue bras tendus au-dessus de la tête, mât couché vers
		# le rider (côté au vent), presque à plat au-dessus de l'eau pour prendre le vent
		# le rider fait passer la voile au vent, de son côté : mât couché vers le vent (tête de
		# mât face au vent), puis il la soulève, bras hors de l'eau, pour que le vent passe dessous
		# la voile passe vite au vent, puis reste à plat sur l'eau (à peine soulevée)
		var rc := smoothstep(0.0, 0.3, rig_clear)
		tilt_target = lerpf(-1.45, WS_TILT, rc)   # au vent, côté rider, wishbone au-dessus de sa tête
	elif state == S.WATERSTART:
		# la voile reste basse et à plat tant qu'elle tire le rider hors de l'eau, puis se
		# redresse quand il remonte sur la planche
		# à plat sur l'eau pendant que le rider se fait tirer ; elle ne se redresse qu'au départ
		# ordre : la voile sort d'abord de l'eau avec le vent, les bras suivent (mains sur le
		# wishbone), puis le corps est tiré hors de l'eau et se place sur la planche
		# remi 12 déc. : seule la voile se relève (bordée), le rider garde la pose de planing
		tilt_target = lerpf(WS_TILT, 0.45, smoothstep(0.0, 0.85, _ws_k()))
	if state == S.AIR:
		# en l'air le gréement se redresse au-dessus du rider (26 déc.) : couché et reculé, le wishbone
		# descendait à la taille et le rider ne pouvait pas s'y pendre bras tendus vers le haut
		tilt_target = lerpf(tilt_target, AIR_TILT, _air_pose) + lerpf(0.09, 0.03, _air_pose) * sin(air_time * 4.7 + _air_drift.x * 3.0) * smoothstep(0.1, 0.4, air_time) * clampf(true_wind.length() / 10.0, 0.3, 1.2)
		rake = lerpf(rake, lerpf(AIR_RAKE_LOW, AIR_RAKE, _tuck) + deg_to_rad(float(tv["rake_air"])) * air_back, _air_pose)
	# jibe : le rider manie le gréement à bras (plus vif que le réglage de navigation)
	var jb_k := maxf(_jb_rig, _jb_up) if (state == S.JIBE and _jb_kind != JK_SLOW) else 0.0
	_rig_tilt = lerpf(_rig_tilt, tilt_target, 1.0 - exp(-float(tv["tilt_smooth"]) * (2.0 if state == S.WATER else 1.0) * (1.0 + 1.2 * jb_k) * (1.0 + 1.2 * (_air_pose if state == S.AIR else 0.0)) * (2.2 if (state == S.JIBE and jibe_flipped) else 1.0) * dt))
	var pc_t := 0.5 * clampf(_shk_lp_p, -0.5, 0.5) if (state == S.SAILING or state == S.JIBE or state == S.TACK) else 0.0
	_rig_pc = lerpf(_rig_pc, pc_t, 1.0 - exp(-4.0 * dt))
	# décollage, réception, chute après un saut : l'inclinaison du mât change de règle d'un coup ;
	# l'écart est absorbé puis rendu en douceur (avant : le haut du mât sautait de plus d'un mètre)
	if state != _rake_st:
		if state == S.AIR or _rake_st == S.AIR:
			_rake_off += _rake_prev - rake
		_rig_tilt += _wet_c.x   # manœuvre lancée pendant le relevé : la voile repart d'où elle est
		_wet_soft = _rake_st == S.AIR and state == S.SAILING
		_wet_c = Vector2.ZERO
		_rake_st = state
	_rake_prev = rake
	_rake_v += (-49.0 * _rake_off - 14.0 * _rake_v) * dt
	_rake_off += _rake_v * dt
	rake += _rake_off
	# pompage : l'avant de la voile suit légèrement la main arrière (après le lissage, sec)
	var pf := _pump_front() if (state == S.SAILING or state == S.JIBE) else 0.0
	var pt := PUMP_FRONT_TILT * pf
	rake += PUMP_FRONT_RAKE * pf
	# position de la voile réglée à la souris (mode réglage F4), mélangée lent/planing
	_rl_pt = pt
	_rl_rake = rake
	var spo := _sail_pose_target() if (state == S.SAILING or state == S.JIBE) else Vector2.ZERO
	# dans la courbe du jibe, la pose de voile de navigation (lente : 16° sous le vent, 15° vers
	# l'avant) s'ajoutait à l'inclinaison du jibe : la voile partait hors de portée des bras
	spo *= 1.0 - _jb_carve
	_sp_off = _sp_off.lerp(spo, 1.0 - exp(-6.0 * dt))
	pt += _sp_off.x
	rake += _sp_off.y
	# remi 1er janv. : « la voile doit faire plus d'amplitude, mais plus doucement ». Le gréement respire :
	# il penche et recule de 1 à 2° en 3 à 5 s, plus dans les rafales. Seulement en navigation établie.
	var sw_t := (0.45 + 0.55 * planing) * (1.0 - _jb_carve) if (state == S.SAILING and flip_anim <= 0.0 and on_water) else 0.0
	_rig_sway = lerpf(_rig_sway, sw_t, 1.0 - exp(-1.5 * dt))
	if _rig_sway > 0.001:
		var st: float = main.time_s
		var gk := 1.0 + 0.8 * clampf(gust - 1.0, -0.3, 0.6)
		pt += RIG_SWAY_TILT * _rig_sway * gk * (0.6 * sin(st * 1.55 + 0.4) + 0.4 * sin(st * 2.35 + 1.9))
		rake += RIG_SWAY_RAKE * _rig_sway * gk * (0.6 * sin(st * 1.25 + 2.2) + 0.4 * sin(st * 2.05 + 0.3))
	# le gréement compense le petit tangage du planing : il reste stable dans l'espace ;
	# le coup de pompe s'ajoute après le lissage, pour rester sec
	# changement de côté du gréement (voile qui passe devant, virement) : l'inclinaison au vent
	# change de signe ; l'écart est absorbé puis rendu par un ressort (aucun saut du mât)
	var lz := -vis_side * (_rig_tilt + pt)
	if _lz_side != 0.0 and vis_side != _lz_side:
		_lean_off += _lz_prev - lz
	_lz_side = vis_side
	_lean_off_v += (-49.0 * _lean_off - 14.0 * _lean_off_v) * dt
	_lean_off += _lean_off_v * dt
	if absf(_lean_off) < 0.0005 and absf(_lean_off_v) < 0.005:
		_lean_off = 0.0
		_lean_off_v = 0.0
	rig.transform = Transform3D(Basis(Vector3.RIGHT, -_shk_p - _rig_pc) * Basis(Vector3.BACK, -roll * (0.5 * _tt + _rig_rc()) - vis_side * (_rig_tilt + pt) + _lean_off) * Basis(Vector3.RIGHT, rake), mast_foot_pos() - Vector3(0.0, _shk_y - _iso_off, 0.0))
	if state == S.FALL and _fb.rig_on:
		_rig_fall(dt)
	PerfLog.e("v_assiette")
	PerfLog.b()
	_rig_foot()
	# bordure de la voile : elle longe le pont, mais ne le traverse pas quand le mât se couche (racing
	# jibe, sauts). Le creux de la bordure diminue tant qu'un point est à moins de 3 cm du pont.
	if lod == 0 and rig != null and not rig._wave:
		var fg_min := INF
		for fi in 18:
			var fp: Vector3 = hull.to_local(rig.foot_world(fi / 20.0))
			if absf(fp.x) < Gear.half_width_t(Gear.station_t(fp.z)):
				fg_min = minf(fg_min, fp.y - Gear.deck_y(fp.x, fp.z))
		var fk_t := 1.0 if fg_min == INF else clampf(rig.foot_sag_k + (fg_min - FOOT_DECK_GAP) / 0.3, 0.0, 1.0)
		rig.foot_sag_k = move_toward(rig.foot_sag_k, fk_t, (FOOT_DECK_DOWN if fk_t < rig.foot_sag_k else FOOT_DECK_UP) * dt)
	if state == S.JIBE or state == S.SAILING or state == S.TACK:
		# en navigation et en manœuvre, la voile frôle ou claque sur l'eau mais ne la traverse
		# jamais : le gréement se redresse tant qu'un bout de toile est sous la surface
		# (jibe : plus de chute « voile plantée », remi veut un jibe facile)
		if _jb_lay > 0.05 and lod == 0:
			# voile couchée du racing jibe : elle rase l'eau. Dès qu'un bout de toile approche de la
			# surface, la part couchée diminue en douceur (au lieu du redressement sec plus bas)
			var skim: bool = _sail_wet2(main.time_s, -NAT_LAY_GAP, -NAT_LAY_GAP)[0].x > 0.0
			_jb_lay_cap = clampf(_jb_lay_cap + (-NAT_LAY_DOWN if skim else NAT_LAY_UP) * dt, 0.0, 1.0)
		else:
			_jb_lay_cap = minf(_jb_lay_cap + NAT_LAY_UP * dt, 1.0)
		var wts := _sail_wet2(main.time_s, 0.0, 0.35)
		var wt: Vector3 = wts[0]
		_sail_splash_cd -= dt
		var it := 0
		var tilt0 := _rig_tilt
		var rake0 := rake
		while wt.x > 0.0 and it < (5 if lod == 0 else 1):
			_rig_tilt = lerpf(_rig_tilt, 0.05, 0.25)
			rake = lerpf(rake, 0.0, 0.25)
			rig.transform = Transform3D(Basis(Vector3.RIGHT, -_shk_p - _rig_pc) * Basis(Vector3.BACK, -roll * (0.5 * _tt + _rig_rc()) - vis_side * (_rig_tilt + pt) + _lean_off) * Basis(Vector3.RIGHT, rake), mast_foot_pos() - Vector3(0.0, _shk_y - _iso_off, 0.0))
			if it == 0 and _sail_splash_cd <= 0.0:
				_sail_splash_cd = 0.3
				_splash_at(Vector3(wt.y, 0.0, wt.z), clampf(wt.x * 3.0, 0.2, 0.5))
			wt = _sail_wet2(main.time_s, 0.0, 0.0, true)[0]
			it += 1
		if _wet_soft:
			# réception : la planche s'enfonce et la voile touche ; redressée d'un coup, elle arrachait
			# les mains et tirait le corps. Elle peut plonger un court instant, puis remonte.
			_wet_c = _wet_c.lerp(Vector2(_rig_tilt - tilt0, rake - rake0), 1.0 - exp(-WET_RATE * dt))
			_rig_tilt = tilt0
			rake = rake0 + _wet_c.y
			rig.transform = Transform3D(Basis(Vector3.RIGHT, -_shk_p - _rig_pc) * Basis(Vector3.BACK, -roll * (0.5 * _tt + _rig_rc()) - vis_side * (_rig_tilt + _wet_c.x + pt) + _lean_off) * Basis(Vector3.RIGHT, rake), mast_foot_pos() - Vector3(0.0, _shk_y - _iso_off, 0.0))
			if it == 0 and _wet_c.length() < 0.02 and _land_abs <= 0.0:
				_wet_soft = false
				_wet_c = Vector2.ZERO
		_jibe_dip_cd = maxf(_jibe_dip_cd - dt, 0.0)
	else:
		_jibe_dip_cd = 0.4
	_rig_foot()
	PerfLog.e("v_mouille")
	_lz_prev = -vis_side * (_rig_tilt + _wet_c.x + pt)
	var tw := clampf(float(tv["twist_base"]) + float(tv["twist_sheet"]) * (1.0 - sheet) + float(tv["twist_gust"]) * (gust - 1.0), 0.1, 1.0)
	# voile lattée : profil tenu, seule la chute vibre un peu
	# haut de chute sans latte : gigote selon le vent apparent
	rig.head_flick = clampf(app_wind.length() / 14.0, 0.0, 1.6) * float(tv["flick_k"])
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
		rig.set_state(vis_side, sa, camber * float(tv["camber_k"]), tw, maxf(maxf(flutter, 0.9 * _pump_snap), 0.45 * Settings.storm_fx()) * 0.3 * float(tv["flutter_k"]), 0.0 if _rig_snap else _vis_acc)
		PerfLog.e("v_voile")
		_rig_snap = false

	rider.visible = Settings.get_q("rider")
	PerfLog.b()
	_fly_update(dt)
	PerfLog.e("v_vol")
	if vis_full:
		# pas de temps de la pose = temps de jeu écoulé depuis la dernière pose (voir _pdt)
		_pose_dt = _vis_acc
		_vis_acc = 0.0
		match state:
			S.FALL:
				if "flail" in rider:
					rider.flail = 0.0
				rider.set_fall(fall_kind, fall_t * CR_POSE_K)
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
		_pose_dt = 0.0

	# gerbes et sillage
	var speed := vh.length()
	PerfLog.b()
	if spray_fx:
		# gerbe par bouffées : elle suit les chocs du clapot au lieu d'un jet constant
		var ts2: float = main.time_s
		var puff := clampf(0.5 + 0.5 * sin(ts2 * 3.1) * sin(ts2 * 1.7 + 2.0) + 0.35 * sin(ts2 * 8.3 + 0.6), 0.0, 1.0)
		puff = clampf(puff * 0.75 + chatter * 0.9 + 0.2 * Settings.storm_fx(), 0.08, 1.0)   # 23 déc. : gerbes plus denses par gros vent
		_land_boost = maxf(_land_boost - dt * 1.6, 0.0)
		var boost := _land_boost
		if _jb_lean > 0.05 and _jb_kind != JK_SLOW and planing > 0.4:
			# grosse gerbe derrière le rail dans le jibe planant (fondue avec l'engagement)
			boost = maxf(boost, clampf(0.45 + absf(yaw_rate) * 0.4 + 0.3 * maxf(_jb_press - _jb_band.y, 0.0), 0.45, 1.0) * _jb_lean)
		# rail qui frotte (planche gîtée, carre enfoncée) : gerbes par à-coups de ce côté
		var rub := smoothstep(0.1, 0.28, absf(roll)) * clampf((speed - 4.0) / 6.0, 0.0, 1.0)
		if rub > 0.0 and sin(main.time_s * 7.3) + 0.6 * sin(main.time_s * 13.1 + 1.7) > 0.4:
			boost = maxf(boost, 0.4 + 0.4 * rub)
		# clé "embruns" (13 déc.) : nouvelles nappes ; l'ancienne clé "spray" (points flous) n'est plus lue
		var emb: bool = Settings.qv("embruns", true)
		var sp_on: bool = emb and on_water and (state == S.SAILING or state == S.JIBE) and foil_fly < 0.5
		var sp_air: bool = emb and state == S.AIR
		spray_fx.tick(dt, sp_on, sp_air, speed, planing, -vis_side, puff, chatter, boost, lod)
		if ai == null:
			spray_fx.sync_env(ocean_over if ocean_over != null else main.get("ocean"), dt)
		if drops:
			# éclaboussures liquides au rail sous le vent : par bouffées sur le clapot
			var d_on: bool = Settings.qv("droplets", true) and on_water and speed > 3.5 and (state == S.SAILING or state == S.JIBE) and foil_fly < 0.5
			var d_amt := clampf((speed - 3.5) / 9.0, 0.05, 1.0) * puff
			d_amt = maxf(d_amt, boost)
			if rub > 0.0 and boost > 0.0:
				d_on = d_on or (on_water and speed > 4.0)
			# les nappes remplacent les gouttelettes réfractives (elles relisaient l'écran)
			if lod > 0 or emb:
				d_on = false
			drops.set_rail(d_on, Vector3(-vis_side * 0.3, 0.05, -0.1), Vector3(-vis_side, 0.85, 0.55), d_amt, 3.0 + 4.0 * puff + 2.0 * chatter)
	PerfLog.e("v_embruns")
	PerfLog.b()
	_update_fin()
	PerfLog.e("v_fin")
	PerfLog.b()
	_cast_shadow()
	PerfLog.e("v_ombre")
	PerfLog.b()
	if wake:
		wake.visible = Settings.get_q("wake")
		# petits rebonds sur le clapot : la trace reste accrochée à la poupe (avant, elle s'arrêtait au
		# dernier point posé et la planche filait devant)
		var hop := state == S.AIR and pos.y - water_h < Wake.Trails.HOP
		# foil en vol : seul le mât fend l'eau, sillage fin
		wake.track(pos, Vector3(sin(yaw), 0, cos(yaw)), speed * (1.0 - 0.7 * foil_fly), (on_water and state != S.WATER and state != S.AIR) or hop, dt)
	PerfLog.e("v_sillage")

## Aileron : invisible sous l'eau, visible dès qu'il sort (saut, planche retournée).
func _update_fin() -> void:
	if foil:
		# foil : la partie immergée est découpée à la surface (shaders/foil.gdshader)
		if _foil_mi == null or not is_instance_valid(_foil_mi):
			_foil_mi = board.get_node_or_null("Foil") as MeshInstance3D if board != null else null
		if _foil_mi != null:
			_foil_mi.set_instance_shader_parameter("water_y", water_h)
		return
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

## Ombre portée du joueur sur l'eau (shader de la mer) ; les autres planchistes : sea_shadows.gd.
const SeaShadows := preload("res://scripts/world/sea_shadows.gd")
func _cast_shadow() -> void:
	if ai != null:
		return   # les autres planchistes passent par sea_shadows.gd
	var oc: Ocean = (ocean_over if ocean_over != null else main.get("ocean")) as Ocean
	var sk: SkyEnv = main.get("sky")
	if oc == null or oc.mat == null or sk == null or sk.sun == null:
		return
	var on := 0.0
	if Settings.get_q("shadows") and sk.sun.visible:
		on = SeaShadows.strength(sk)
	var L := -sk.sun.global_transform.basis.z
	if L.y > -0.08:
		on = 0.0
	oc.mat.set_shader_parameter("board_fx", Vector4(pos.x, pos.z, -sin(yaw), -cos(yaw)))
	if _wet_mat != null:
		var foil_up := bool(foil) and float(foil_fly) > 0.5
		_wet_mat.set_shader_parameter("sea", Vector4(_last_ws.x, _last_ws.y, _last_ws.z, 0.0 if foil_up else 1.0))
		_wet_mat.set_shader_parameter("sea_o", Vector2(pos.x, pos.z))
		_wet_mat.set_shader_parameter("spd", vh.length() if state_name() != "fall" else 0.0)
	oc.mat.set_shader_parameter("board_spd", vh.length() if state_name() != "fall" else 0.0)
	oc.mat.set_shader_parameter("sh_on", on)
	if on <= 0.0:
		return
	oc.mat.set_shader_parameter("sh_y", water_h)
	var f := shadow_shape(L)
	oc.mat.set_shader_parameter("sh_tri", f[0])
	oc.mat.set_shader_parameter("sh_board", f[1])
	oc.mat.set_shader_parameter("sh_body", f[2])

## Voile (ou wing), planche et corps projetés le long du soleil L sur l'eau à la hauteur water_h :
## [triangle (3 Vector2), centre et cap de la planche, segment pieds -> tête].
func shadow_shape(L: Vector3) -> Array:
	var wy := water_h
	var proj := func(q: Vector3) -> Vector2:
		var r := q + L * ((q.y - wy) / -L.y)
		return Vector2(r.x, r.z)
	var tri: PackedVector3Array = wing_ctl.shadow_tri() if wing_ctl != null else rig.sail_tri()
	var c: Vector2 = proj.call(pos + Vector3(0, 0.1, 0))
	var fw := Vector2(-sin(yaw), -cos(yaw))
	var feet: Vector2 = proj.call(global_position + Vector3(0, 0.15, 0))
	var head: Vector2 = proj.call(rider.head_global() if rider.visible else global_position)
	return [PackedVector2Array([proj.call(tri[0]), proj.call(tri[1]), proj.call(tri[2])]),
		Vector4(c.x, c.y, fw.x, fw.y), Vector4(feet.x, feet.y, head.x, head.y)]

## Anticipation du regard (rad, + = vers la gauche du nez) : on regarde où l'on va, plus loin
## dans le virage pendant un jibe ou un virement (vers la sortie de la manœuvre).
func _look_turn() -> float:
	var g := 0.45
	# jibe : le regard part vers la sortie pendant la courbe ; dès que la voile passe, il revient devant
	# (26 déc. : il restait à 55° dans le virage pendant que le buste se retournait, la tête était
	# entraînée par les épaules à plus de 250°/s)
	var k := 1.0
	if state == S.JIBE and jibe_flipped:
		k = smoothstep(0.35, 0.95, flip_anim)
	# 1er janv. 2027, remi : « la tête regarde là où elle va ». En jibe le regard porte plus loin dans
	# la courbe, vers la sortie (F4 > NATUREL, nat_look ; 0 = comme avant)
	var nl := clampf(float(Tuning.body_g_of().get("nat_look", 1.0)), 0.0, 1.5) if (state == S.JIBE and _jb_kind != JK_SLOW) else 0.0
	if state == S.JIBE or state == S.TACK or flip_anim > 0.0:
		g = lerpf(0.45, 1.1 + 0.2 * nl, k)
	var lt := clampf(yaw_rate * g, -1.3 - 0.1 * nl, 1.3 + 0.1 * nl)
	if (state == S.JIBE or state == S.TACK) and absf(yaw_rate) > 0.15:
		lt = signf(yaw_rate) * maxf(absf(lt), (0.75 + 0.1 * nl) * k)
	return lt

## Planchiste le plus proche (repère de la planche) à moins de 12 m, pour le joueur seulement ;
## Vector3.INF sinon.
var _peer_cd := 0.0
var _peer_last := Vector3.INF
func _peer_local() -> Vector3:
	if ai != null or main == null or main.get("crowd") == null:
		return Vector3.INF
	# recherche 5 fois par seconde (la tête est lissée de toute façon)
	_peer_cd -= get_physics_process_delta_time()
	if _peer_cd > 0.0:
		return _peer_last if _peer_last == Vector3.INF else hull.to_local(_peer_last)
	_peer_cd = 0.2
	var best := 144.0
	_peer_last = Vector3.INF
	for w in main.crowd.riders:
		var o := w as Node3D
		if o == null or o == self or not o.is_inside_tree() or not o.visible:
			continue
		var d2 := o.global_position.distance_squared_to(global_position)
		if d2 < best:
			best = d2
			_peer_last = o.global_position + Vector3(0.0, 1.5, 0.0)
	return _peer_last if _peer_last == Vector3.INF else hull.to_local(_peer_last)

## Appuis à l'arrêt (tribord) : pied avant à côté du pied de mât, pied arrière devant les straps avant.
const STAND_FRONT := Vector2(0.13, 0.05)   # x au vent ; z derrière le pied de mât
const STAND_BACK := Vector2(0.03, 0.16)    # x au vent ; z devant le centre des straps avant
const STAND_MID := Vector2(0.05, 0.60)     # pas intermédiaire du pied arrière, entre les straps (x, z)
const STEP_LIFT := 0.09                    # m : hauteur du pied pendant un pas

func stand_front() -> Vector3:
	return _tk_deck(STAND_FRONT.x, mast_foot_pos().z + STAND_FRONT.y)

func stand_back() -> Vector3:
	return _tk_deck(STAND_BACK.x, Gear.strap_front().z - STAND_BACK.y)

## Pas de temps de la pose du rider. Avant (jusqu'au 1er janv.) : 1/60 s fixe ici, et l'horloge réelle
## dans le rider, alors que la planche avance du pas du jeu. À 55 images/s irrégulières les trois ne
## concordaient plus : les ressorts du corps recevaient de fausses accélérations et le rider tremblait.
## Hors de la boucle de jeu (mode réglage en pause) : 1/60 s comme avant.
var _pose_dt := 0.0
# Mouvements amples et doux (remi 1er janv.)
const CHOP_W0 := 6.5           # rad/s : ressort de tangage de la planche sur le clapot (avant 9)
const CHOP_ZETA := 0.72        # son amortissement au planing (avant 0,55 : elle rebondissait)
const RIG_SWAY_TILT := 0.03    # rad : respiration du gréement au vent / sous le vent (1,7°)
const RIG_SWAY_RAKE := 0.022   # rad : et vers l'avant / l'arrière (1,3°)
var _rig_sway := 0.0
func _pdt() -> float:
	return _pose_dt if _pose_dt > 0.0 else get_physics_process_delta_time()

func _pose_rider(vis_side: float) -> void:
	var s := vis_side
	# hors planing les deux pieds sont devant les straps, de part et d'autre du pied de mât ; on les
	# enfile en trois pas, chacun levé puis posé : pied arrière entre les straps, pied avant dans le
	# sien, pied arrière dans le sien. À l'arrêt, les mêmes pas dans l'autre sens.
	Gear.use_shape(_shape_model, board_vol)
	var st_f := smoothstep(0.30, 0.68, _step_k)
	var st_b := smoothstep(0.62, 1.0, _step_k)
	var ff := _tk_path(_step_k, [[0.30, stand_front()], [0.68, Gear.strap_front()]], STEP_LIFT)
	var bf := _tk_path(_step_k, [[0.0, stand_back()], [0.36, _tk_deck(STAND_MID.x, STAND_MID.y)], [0.62, _tk_deck(STAND_MID.x, STAND_MID.y)], [1.0, Gear.strap_back()]], STEP_LIFT)
	# pieds au bord au vent de la planche (juste le bout du pied dans le strap)
	# recul DANS L'AXE du pied : en x seul, le pied glissait de côté dans la sangle (22 déc.)
	ff += Vector3(0.0201, 0.0, 0.0187) * st_f
	bf += Vector3(0.0286, 0.0, 0.0062) * st_b
	ff.x *= s
	bf.x *= s
	# les mains reculent sur le wishbone quand on borde et qu'on va vite
	if state == S.SAILING or state == S.JIBE:
		rig.update_hands(0.2 + 0.45 * planing * clampf(vh.length() / 12.0, 0.0, 1.0) + 0.9 * (sheet - 0.55), _pdt())
	# jibe et waterstart : la main avant garde la prise sur laquelle ces animations ont été réglées
	var old_grip := state == S.JIBE or flip_anim > 0.0 and state != S.TACK or state == S.WATER or state == S.WATERSTART
	rig.man_hands = move_toward(rig.man_hands, 1.0 if old_grip else 0.0, _pdt() * 4.0)
	rig.foil_hands = smoothstep(0.0, 1.0, _foil_pose)
	var hands := rig.hand_targets(s)
	var hand_air := Vector2.ZERO   # part « en l'air » de la main avant (x) et arrière (y), virement
	# remi 19 déc. : pendant le flip les bras partaient en l'air (mains à 1,6 m, bras tendus à fond) :
	# la prise du mât est maintenant à hauteur d'épaule, un peu sous l'ancien point
	var hy := rig.BOOM_H - 0.08
	var mg: Vector3 = rig.to_global(Vector3(0.0, hy, rig.mast_z(hy) + 0.1))
	var mg2: Vector3 = rig.to_global(Vector3(0.0, hy - 0.2, rig.mast_z(hy - 0.2) + 0.1))
	if state == S.TACK:
		# tour du mât par l'avant, corps toujours tourné vers le mât (remi 26 déc.) :
		#  1) le pied avant passe devant le mât et se pose de l'autre côté
		#  2) le pied arrière le rejoint devant le mât : dos à l'étrave, face à l'arrière de la planche
		#  3) l'ancien pied avant recule sur le nouveau bord, l'autre finit le tour et devient le pied avant
		var k := clampf(man_t / _tk_dur, 0.0, 1.0)
		var A := flip_from_side
		var B := -A
		var mp := mast_foot_pos()
		var ffA := stand_front() * Vector3(A, 1, 1)
		var bfA := stand_back() * Vector3(A, 1, 1)
		var ffB := stand_front() * Vector3(B, 1, 1)
		var bfB := stand_back() * Vector3(B, 1, 1)
		var a1 := _tk_deck(mp.x + A * 0.13, mp.z - 0.14)
		var a2 := _tk_deck(mp.x + A * 0.13, mp.z - 0.34)
		var b1 := _tk_deck(mp.x + B * 0.13, mp.z - 0.14)
		var b2 := _tk_deck(mp.x + B * 0.13, mp.z - 0.34)
		var mA := _tk_deck(A * 0.08, 0.3)
		var mB := _tk_deck(B * 0.08, 0.3)
		var l1 := _tk_path(k, [[0.0, ffA], [0.08, ffA], [0.20, a1], [0.26, a1], [0.42, b2], [0.56, b2], [0.70, mB], [0.84, mB], [0.96, bfB]])
		var l2 := _tk_path(k, [[0.0, bfA], [0.04, bfA], [0.16, mA], [0.30, mA], [0.44, a2], [0.58, a2], [0.74, b1], [0.80, b1], [0.92, ffB]])
		# abscisse sur le wishbone comptée depuis la tête, + côté A, - côté B
		var hs := rig.hand_s()
		# remi 26 déc. soir : les mains se croisent. La main avant glisse vers la tête sans monter sur
		# la poignée ; la main arrière lâche, passe par-dessus elle et prend l'autre bras ; puis la
		# main avant lâche à son tour, passe par-dessus et se pose derrière. Toujours une main posée.
		var th := maxf(TACK_HAND, TACK_HAND_MIN)
		var t2 := smoothstep(0.20, 0.40, k)
		var t1 := smoothstep(0.48, 0.66, k)
		# 1er janv. 2027 (« les mains fusionnent ») : la main qui arrive se pose à TACK_HAND_LAND du mât
		# sur le nouveau bras, loin de celle restée de l'autre côté de la tête, et n'avance vers sa place
		# de main avant qu'une fois l'autre posée derrière elle.
		var h2 := _hand_over(rig.boom_grip(A * _tk_val(k, [[0.0, hs.y], [0.10, hs.y], [0.22, lerpf(hs.x, hs.y, 0.5)]])),
			rig.boom_grip(B * _tk_val(k, [[0.0, TACK_HAND_LAND], [0.68, TACK_HAND_LAND], [0.92, hs.x]])), t2, HAND_OVER_LIFT)
		var h1 := _hand_over(rig.boom_grip(A * _tk_val(k, [[0.0, hs.x], [0.12, hs.x], [0.36, th]])),
			rig.boom_grip(B * _tk_val(k, [[0.0, TACK_HAND_LAND + TACK_HAND_GAP], [0.66, TACK_HAND_LAND + TACK_HAND_GAP], [0.92, hs.y]])), t1, HAND_OVER_LIFT)
		# remi 1er janv. 2027 : « les mains restent collées en virement, elles devraient se décaler et les
		# doigts s'ouvrir, attraper comme des pinces ». Le rider aimantait au tube toute prise à moins de
		# 25 cm : la main qui change de bras glissait sur la poignée de tête, poing fermé. Il reçoit
		# maintenant la part « en l'air » de chaque main : elle décolle, s'ouvre, et se referme en arrivant.
		var air2 := _hand_air_k(t2)
		var air1 := _hand_air_k(t1)
		# pied / main avant = 1 tant que le bord n'a pas changé, 2 ensuite. Le rang suit le BORD et
		# non la phase : décalés, les jambes se croisaient et le corps faisait un tour sur lui-même.
		if s == A:
			ff = l1
			bf = l2
			hands = {"front": h1, "back": h2}
			hand_air = Vector2(air1, air2)
		else:
			ff = l2
			bf = l1
			hands = {"front": h2, "back": h1}
			hand_air = Vector2(air2, air1)
	elif flip_anim > 0.0 or state == S.JIBE:
		# jibe (26 déc.) : pieds et mains suivis membre par membre, comme au virement. Le rang avant /
		# arrière suit le BORD affiché, jamais la phase : avant, les deux pieds et le corps changeaient
		# de côté en 0,2 s au milieu du passage de la voile.
		#  courbe  : le pied arrière sort du strap et se pose sur le rail intérieur (planant, racing)
		#  passage : l'ancien pied arrière avance vers le pied de mât, puis l'ancien pied avant recule ;
		#            la main arrière lâche et prend le mât, la main avant glisse jusqu'à la tête du
		#            wishbone ; la main du mât prend le nouveau côté, l'autre la suit. Toujours une main
		#            posée, et chaque prise est un point du gréement : aucun retard quand la voile tourne.
		var kf := 1.0 - flip_anim if flip_anim > 0.0 else 0.0
		var A := flip_from_side if flip_anim > 0.0 else s
		if kf > 0.4:
			_jb_step = 0.0   # le pied du rail est reparti vers l'avant : rien à rendre en fin de passage
		var B := -A
		var ffA := ff * Vector3(s * A, 1, 1)
		var bfA := bf * Vector3(s * A, 1, 1)
		var ffB := ffA * Vector3(-1, 1, 1)
		var bfB := bfA * Vector3(-1, 1, 1)
		var rail := _tk_deck(-A * JB_RAIL_X, lerpf(ffA.z, bfA.z, 0.62))
		var bfR := bfA.lerp(rail, smoothstep(0.0, 1.0, _jb_step))
		# places du changement de pieds, comptées depuis le pied de mât (les mêmes dans ou hors des straps)
		var mz := mast_foot_pos().z
		var nb := _tk_deck(B * 0.04, mz + JB_STEP_BACK)
		var nf := _tk_deck(A * 0.03, mz + JB_STEP_FRONT)
		var l1 := _tk_path(kf, [[0.0, ffA], [0.30, ffA], [0.56, nb], [0.86, nb], [1.0, bfB]])
		var l2 := _tk_path(kf, [[0.0, bfR], [0.04, bfR], [0.31, nf], [0.76, nf], [0.92, ffB]])
		var hs := rig.hand_s()
		var hy2 := rig.BOOM_H - 0.22
		var mast_g: Vector3 = rig.to_global(Vector3(0.0, hy2, rig.mast_z(hy2) + 0.035))
		# remi 26 déc. soir : les mains se croisent, aucune ne glisse sur la poignée de tête. La main
		# avant avance sur son bras sans monter sur la tête ; la main arrière (au mât) passe la première
		# sur le nouveau bras, par-dessus elle ; puis la main avant lâche, passe par-dessus et se pose
		# derrière, près du mât (voile encore ouverte, le reste du tube est loin sous le vent), et
		# glisse à sa place quand la voile se borde.
		var jh := maxf(JB_HEAD_S, minf(hs.x, TACK_HAND_MIN))
		var h1: Vector3 = _hand_over(rig.boom_grip(A * _tk_val(kf, [[0.0, hs.x], [0.08, hs.x], [0.30, jh]])),
			rig.boom_grip(B * lerpf(minf(hs.y, hs.x + JB_NEAR), hs.y, smoothstep(0.84, 1.0, kf))), smoothstep(0.62, 0.80, kf))
		var h2: Vector3 = rig.boom_grip(A * hs.y).lerp(mast_g, maxf(_jb_rel, smoothstep(0.04, 0.24, kf)))
		h2 = h2.lerp(rig.boom_grip(B * lerpf(jh, hs.x, smoothstep(0.80, 0.96, kf))), smoothstep(0.42, 0.60, kf))
		if s == A:
			ff = l1
			bf = l2
			hands = {"front": h1, "back": h2}
		else:
			ff = l2
			bf = l1
			hands = {"front": h2, "back": h1}
	# waterstart (remi 26 déc., refait de zéro) : dans l'eau, le talon arrière est posé sur la planche,
	# côté au vent, et la jambe avant pend dans l'eau (meshy_rider la place sous le corps) ; pendant la
	# sortie le pied arrière roule vers l'axe et le pied avant monte sur le pont
	var ws_on := state == S.WATER or state == S.WATERSTART
	var ws_foot := 1.0
	if ws_on:
		var wk := _ws_k() if state == S.WATERSTART else 0.0
		ws_foot = smoothstep(WS_FOOT_UP.x, WS_FOOT_UP.y, wk)
		bf.x += s * WS_HEEL_OUT * (1.0 - smoothstep(0.25, 0.7, wk))
	# lissage : pieds et mains rejoignent leur cible, le pied se lève quand il se déplace
	var dt := _pdt()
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
	# sortie de manœuvre : on repasse progressivement au suivi serré (pas de rattrapage sec)
	_man_k = 1.0 if man else move_toward(_man_k, 0.0, dt * 2.0)
	var af := 1.0 - exp(-lerpf(30.0, 9.0, _man_k) * dt)
	# 23 déc. : mains collées au wishbone (taux réglable F4 > Mains sur le wishbone, avant 30 : retard
	# de 2 images qui faisait sautiller la prise quand le gréement bouge)
	var ah := 1.0 - exp(-lerpf(float(Tuning.body_g_of().get("hg_rate", 90.0)), 8.0, _man_k) * dt)
	_vff = _vff.lerp(ff + Vector3(0.0, minf(_vff.distance_to(ff), 0.3) * 0.5, 0.0), af)
	_vbf = _vbf.lerp(bf + Vector3(0.0, minf(_vbf.distance_to(bf), 0.3) * 0.5, 0.0), af)
	# remi 22 déc. : mains cramponnées. Hors manœuvre la prise EST le point du wishbone (aucun
	# retard) ; le lissage ne sert plus qu'à passer d'une prise à l'autre pendant les manœuvres.
	ah = lerpf(1.0, ah, clampf(_man_k * 3.0, 0.0, 1.0))
	# jibe : les prises sont des points du gréement, déjà continus ; lissées dans le repère de la
	# planche elles traînaient de 15 à 35 cm derrière le wishbone quand la voile tourne
	_jb_hk = move_toward(_jb_hk, 1.0 if (flip_anim > 0.0 or state == S.JIBE) else 0.0, dt * 4.0)
	ah = lerpf(ah, 1.0, _jb_hk)
	_vfh = _vfh.lerp(fh_t, ah)
	_vbh = _vbh.lerp(bh_t, ah)
	ff = _vff
	bf = _vbf
	var hp := rig.harness_points(s)
	var harness := []
	for p in hp:
		harness.append(hull.to_local(p))
	# sauts_b : compression sur la face montante d'une vague (rampe), relâchée au décollage
	var slope_up: float = _last_ws.y * -sin(yaw) + _last_ws.z * -cos(yaw)
	var ramp_t: float = smoothstep(0.1, 0.35, slope_up) * smoothstep(5.0, 9.0, vh.length()) * 0.7 if (state == S.SAILING and on_water) else 0.0
	_ramp_c = lerpf(_ramp_c, ramp_t, 1.0 - exp(-6.0 * dt))
	if state == S.SAILING:
		_pre_crouch = maxf(jump_charge * 0.85, _ramp_c)
	var crouch := maxf(maxf(maxf(jump_charge, 0.0), _stumble * 0.9), _ramp_c)
	# jibe : genoux fléchis dans la courbe (racing : bien bas sur le rail), fondu
	crouch = maxf(crouch, 0.5 * _jb_rig + (0.35 + 0.3 * clampf(float(Tuning.body_g_of().get("nat_low", 1.0)), 0.0, 1.5)) * _jb_lay)
	# remi 12 déc. : au waterstart le rider garde la pose de planing (pas accroupi) : il est
	# seulement plus bas dans l'eau, au vent ; il remonte pendant que la voile se relève
	if state == S.AIR:
		# sauts_b : l'appel (jambes qui se détendent depuis la compression), puis genoux groupés en
		# haut du saut, puis jambes tendues vers l'eau avant l'impact (_tuck retombe près de l'eau)
		crouch = maxf(_pre_crouch * (1.0 - smoothstep(0.0, 0.12, air_time)), lerpf(0.0, 0.95, _tuck))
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
	_seat += (seat_t - _seat) * clampf(_pdt() * (1.5 if seat_t > _seat else 5.0), 0.0, 1.0)
	# deck_y & co. suivent la planche de CE planchiste (les IA n'ont pas toutes la même)
	Gear.use_shape(_shape_model, board_vol)
	if ai != null and rider.get("_ge") == "eau":
		# surface de l'eau sous la main, dans le repère de la planche
		var wn := Vector3(-_last_ws.y, 1.0, -_last_ws.z).normalized()
		var hi := hull.global_transform.affine_inverse()
		var n_l := (hi.basis * wn).normalized()
		rider.ge_plane = Plane(n_l, hi * Vector3(global_position.x, water_h, global_position.z))
	if ai == null and idle_gestures and rider is MeshyRider and not is_wing():
		_idle_gesture(dt)
	rider.update_pose({
		"dt": _pose_dt,
		"side": s,
		"front_foot": ff,
		"back_foot": bf,
		"front_hand": _vfh,
		"back_hand": _vbh,
		"front_air": hand_air.x,
		"back_air": hand_air.y,
		# tangente du vrai tube tenu (mains procédurales 21 déc.) : les doigts s'enroulent sur lui
		"front_tan": hull.global_basis.inverse() * rig.tube_tangent_at(hull.to_global(_vfh)),
		"back_tan": hull.global_basis.inverse() * rig.tube_tangent_at(hull.to_global(_vbh)),
		"front_crv": hull.global_basis.inverse() * rig.tube_curve_at(hull.to_global(_vfh)),
		# tracé du vrai tube sous chaque main : les doigts suivent l'arrondi du wishbone (22 déc.)
		"front_tube": _tube_local(_vfh),
		"back_tube": _tube_local(_vbh),
		"back_crv": hull.global_basis.inverse() * rig.tube_curve_at(hull.to_global(_vbh)),
		# remi : à l'arrêt debout bien droit ; au près buste plus droit, bassin moins bas
		# remi 12 déc. : en bordant, le buste part vers la pose planing autant que la voile recule
		# étapes de manœuvre réglables dans F4 (scripts/core/tuning.gd MAN_STEPS)
		"man": _man_name(),
		"man_k": _man_phase(),
		"tack": {"from": flip_from_side, "k": _man_phase() if state == S.TACK else 1.0 - flip_anim, "jibe": state != S.TACK,
			"foot": hull.to_local(rig.global_position),
			"top": hull.to_local(rig.to_global(Vector3(0.0, rig.BOOM_H, rig.mast_z(rig.BOOM_H)))),
			# axe du wishbone, de sa tête vers le point d'écoute (repère de la planche)
			"boom": hull.to_local((rig.boom_grip(0.8) + rig.boom_grip(-0.8)) * 0.5) - hull.to_local(rig.boom_grip(0.0))} if (state == S.TACK or flip_anim > 0.0) else {},
		"kf": _kf_name(),
		"kf_k": _kf_phase(),
		"rig_lines": _jb_lines() if (state == S.JIBE or flip_anim > 0.0) and state != S.TACK else PackedVector3Array(),
		"ws_foot": ws_foot,
		"sheet_pose": clampf(sheet, 0.0, 1.0) if state == S.SAILING or state == S.TACK or state == S.JIBE or state == S.AIR else (1.0 if state == S.WATERSTART else 0.0),
		"hip_out": 0.8 if ws_on else clampf(maxf(lean, _seat), 0.0, 1.0) * smoothstep(3.0, 6.5, vh.length()) * smoothstep(0.15, 0.6, planing) * lerpf(0.8, 1.0, smoothstep(deg_to_rad(55.0), deg_to_rad(85.0), absf(twa))),
		# posture : debout tant que les pieds ne sont pas dans les straps (jibe et saut gardent leur pose)
		"plane": smoothstep(0.1, 0.95, _step_k) if state == S.SAILING or state == S.TACK else 1.0,
		"stand": 1.0 if (state == S.SAILING and beach_t <= 0.0) or state == S.TACK else 0.0,
		"hang": 0.0 if ws_on else _speed_hang,
		"foil": smoothstep(0.0, 1.0, _foil_pose) if state == S.SAILING else 0.0,
		"pump": maxf(-_pump_door(), 0.0) * 1.4,
		"hooked": hooked,
		"crouch": crouch,
		"carve": _jb_carve,
		"lay": _jb_lay,
		"jibe_slow": _jb_kind == JK_SLOW,
		"air_twist": clampf(air_spin_rate / 4.2, -1.0, 1.0) if state == S.AIR else 0.0,
		"back_lean": air_back if state == S.AIR else _hang_back,
		"absorb": _shk_p,
		"land_abs": _land_abs,
		"fast_crouch": state == S.AIR or _land_abs > 0.0,
		# sauts_b : le buste contre-balance les mouvements de la planche (roulis, tangage) en l'air
		"ctr": Vector2(-0.6 * (_air_roll + _land_roll), -0.35 * clampf(pitch, -0.8, 0.8) if state == S.AIR else 0.0),
		"shake_y": _shk_y,
		"iso_y": _iso_off,
		"life": clampf((0.3 + 0.7 * planing) * (1.0 + 0.8 * clampf(chatter, 0.0, 1.0)), 0.0, 1.6) if (state == S.SAILING or state == S.JIBE) else 0.25,
		"tuck": _tuck * TUCK_LIFT,
		"air": _air_pose if state == S.AIR else 0.0,
		"air_tuck": _tuck,
		"air_up": _air_up_l,
		"air_hand": _air_hand,
		"strap_grab": Gear.strap_back_grab(s, MeshyRider.AIR_GRAB_U) if _air_hand > 0.0 else Transform3D.IDENTITY,
		# navigation normale (pas de manœuvre) : pose « bras tendus, corps au vent » à basse vitesse
		"cruise": 1.0 if ((state == S.SAILING or state == S.JIBE or ws_on) and flip_anim <= 0.0 and beach_t <= 0.0) else 0.0,
		"harness": harness,
		# regard (remi 13 déc.) : la tête anticipe le virage, regarde la sortie du jibe / virement
		# et jette un coup d'œil aux planchistes qu'on frôle
		"look_turn": _look_turn(),
		"peer": _peer_local(),
	})
	# bout de harnais : le gréement tend le bout vers le crochet du rider, la queue de sangle suit le vent apparent
	var hk_g: Variant = rider.get("hook_global")
	if hk_g is Vector3:
		rig.set_hook(bool(rider.get("hook_on")), hk_g, float(rider.get("hook_len")), app_wind)
	# mains toujours sur le wishbone : si les bras n'y arrivent pas, la voile vient vers le
	# rider (plus de contre-gîte) au lieu d'étirer les bras ; elle repart quand c'est réglé
	var re := float(rider.get("reach_error")) if rider.get("reach_error") != null else 0.0
	var want := clampf((re - 0.015) * 3.0, -0.1, 0.4) if ((state == S.SAILING or state == S.JIBE) and flip_anim <= 0.0) else -0.5
	_reach_tilt = clampf(_reach_tilt + want * _pdt() * 2.0, 0.0, 0.4)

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
	if state == S.JIBE and _jb_kind != JK_RACE:
		jibe = {"phi": jibe_phi, "win_min": win_min, "win_max": win_max, "flipped": jibe_flipped}
	# alerte catapulte (remi 13 déc.) : 0..1 jusqu'à la catapulte (over_t CATA_TIME), point au vent
	var cata := clampf(over_t / CATA_TIME, 0.0, 1.0) if state == S.SAILING else 0.0
	# ancre de l'alerte : milieu du bras au vent du wishbone (attaches du harnais), un peu au vent
	var right := Vector3(cos(yaw), 0.0, -sin(yaw)) * side
	var wb := pos + Vector3(0.0, 1.45, 0.0)
	if wing_ctl == null and rig != null and rig.is_inside_tree():
		var hp := rig.harness_points(side)
		wb = (hp[0] + hp[1]) * 0.5
	return {
		"cata": cata if scripted == null else 0.0,      # mode trailer : pas d'alerte à l'image
		"cata_pre": _cata_pre if state == S.SAILING and scripted == null else 0.0,
		"cata_wb": wb + right * 0.55 + Vector3(0.0, 0.3, 0.0),
		"cata_w": pos + right * 1.6 + Vector3(0.0, 1.3, 0.0),
		"cata_c": pos + Vector3(0.0, 1.3, 0.0),
		"speed_kts": vh.length() * MS_TO_KTS,
		"max_speed_kts": max_speed * MS_TO_KTS,
		"planing": planing,
		"planing_kts": (_foil_v_to() if foil else plane_on) * MS_TO_KTS,
		"foil": foil,
		"foil_fly": foil_fly,
		"foil_h": maxf(pos.y - water_h, 0.0) if foil else 0.0,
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
	if scripted != null:
		return {}      # mode trailer : personne ne joue, pas de touches à l'image
	if wing_ctl != null:
		# wing : aide propre à la remise sur la planche et à l'écoute, sinon la même qu'en windfoil
		var wp: Dictionary = wing_ctl.call("prompt")
		if not wp.is_empty() or state == S.AIR or state == S.WATER:
			return wp
	match state:
		S.WATER:
			var target := side * deg_to_rad(95.0)
			var err := absf(wrapf(twa - target, -PI, PI))
			# remi 12 déc. : une seule touche au waterstart. La voile se dégage et la planche
			# se place toute seule (Espace / flèches aident toujours, sans être affichés)
			if rig_clear < 1.0 or err > deg_to_rad(35.0):
				return {"id": "ws_clear", "action": "", "text": "Patientez", "fill": rig_clear * clampf(1.0 - (err - 0.6) / 1.2, 0.0, 1.0), "urgent": false}
			if ws_pull < 80.0:
				return {"id": "ws_wait", "action": "", "text": "Attendez une risée", "fill": clampf(ws_pull / 80.0, 0.0, 1.0), "urgent": false}
			return {"id": "ws_go", "action": "border", "text": "Maintenez", "fill": 0.0, "urgent": true}
		S.WATERSTART:
			return {"id": "ws_go", "action": "border", "text": "Maintenez", "fill": _ws_k(), "urgent": false}
		S.JIBE:
			if _jb_kind == JK_RACE and not jibe_flipped:
				# racing jibe : doser la carre (abattre), puis flipper la voile au bon moment (E)
				var in_zone := _flip_quality(jibe_phi) >= 0.8
				var txt := "FLIPPEZ !" if in_zone else ("Dosez la carre" if jibe_phi < JB_FLIP_C else "Flippez !")
				return {"id": "jibe_race", "action": "manoeuvre", "text": txt, "fill": 0.0, "urgent": in_zone, "jibe_race": jibe_race_gauge()}
			var jt := "Jibe lent" if _jb_kind == JK_SLOW else "Jibe"
			return {"id": "jibe_carve", "action": "", "text": jt, "fill": jibe_progress(), "urgent": false}
		S.SAILING, S.JIBE when jump_charge > 0.0 and (not foil or foil_fly > 0.5):
			var sweet := jump_charge >= JUMP_SWEET
			return {"id": "jump", "action": "saut", "text": "LÂCHEZ !" if sweet else "Appel...", "fill": jump_charge, "urgent": sweet, "sweet": JUMP_SWEET}
		S.AIR when vy < 0.0:
			# descente : indique comment se rééquilibrer pour une réception propre
			var fwd2 := Vector3(-sin(yaw), 0, -cos(yaw))
			var e2 := wrapf(pitch - atan(_last_ws.y * fwd2.x + _last_ws.z * fwd2.z), -PI, PI)
			var se := wrapf(air_spin, -PI, PI)
			var classic := Settings.controls == "classique"
			if absf(e2) > 0.35 and absf(air_rot) < 1.0:
				var up_a := "abattre" if classic else "border"
				var dn_a := "lofer" if classic else "deborder"
				return {"id": "air_pitch", "action": up_a if e2 < 0.0 else dn_a, "text": "Nez trop bas" if e2 < 0.0 else "Nez trop haut", "fill": clampf(1.0 - absf(e2) / 0.9, 0.0, 1.0), "urgent": absf(e2) > 0.65}
			if absf(se) > 0.35:
				var l_a := "deborder" if classic else "gauche"
				var r_a := "border" if classic else "droite"
				return {"id": "air_spin", "action": r_a if se > 0.0 else l_a, "text": "Redressez", "fill": clampf(1.0 - absf(se) / 0.9, 0.0, 1.0), "urgent": absf(se) > 0.65}
			return {}
		S.SAILING:
			if spinout_t > 0.0:
				return {"id": "spinout", "action": "deborder", "text": "Choquez !", "fill": clampf(spinout_t / 1.4, 0.0, 1.0), "urgent": true}
			if under_t > 0.15:
				return {"id": "under", "action": "border", "text": "Bordez !", "fill": clampf(under_t / 0.6, 0.0, 1.0), "urgent": true}
			if foil:
				var fp := _foil_prompt()
				if not fp.is_empty():
					return fp
			# fenêtre de jibe : vent dans le dos, appuyez sur E (curseur sur la jauge) ;
			# prioritaire sur harnais / pompage : rater le jibe fait tomber
			var jg := jibe_gauge()
			if not jg.is_empty() and bool(jg.open):
				var lee := _by_lee()
				return {"id": "jibe_win", "action": "manoeuvre", "text": "Jibez !" if lee else "Jibez",
					"fill": 0.0, "urgent": lee, "jibe_win": jg}
			if not no_plane and not hooked and lean > 0.35 and (stamina < 0.6 or force_ratio > 0.7):
				return {"id": "hook", "action": "harnais", "text": "Harnais", "fill": 1.0 - stamina, "urgent": stamina < 0.25}
			if not no_plane and planing < 0.5 and vf > plane_on - 1.3 and vf < plane_on + 0.3 and stamina > 0.1:
				return {"id": "pump", "action": "pomper", "text": "Pompez", "fill": clampf((vf - plane_on + 1.3) / 1.6, 0.0, 1.0), "urgent": false}
			# approche de la fenêtre (130-140°) : la jauge apparaît, curseur à gauche
			if not jg.is_empty() and absf(twa) > deg_to_rad(133.0):
				return {"id": "man_jibe_pre", "action": "manoeuvre", "text": "Abattez", "fill": 0.0, "urgent": false, "jibe_win": jg}
			# remi 12 déc. : « Virez » seulement vraiment au près (face au vent) ; « Jibez »
			# seulement vent dans le dos (fenêtre de jibe ci-dessus). Rien entre les deux.
			if absf(twa) < TACK_MAX_TWA:
				return {"id": "man_tack", "action": "manoeuvre", "text": "Virez", "fill": 0.0, "urgent": false}
	return {}

func sfx_data() -> Dictionary:
	return {
		"speed_ms": vh.length(),
		"planing": planing,
		"flutter": flutter,
		"app_wind_ms": app_wind.length(),
		"in_air": state == S.AIR,
		"on_water": on_water,
		"foil": foil_fly if foil else 0.0,
		"foil_rise": maxf(pos.y - water_h, 0.0) / maxf(foil_mast, 0.1),
		"foil_load": foil_lift,
		"foil_vent": _foil_vent,
	}


# ---------------------------------------------------------------------------
# Foil (remi 14 déc.)
# ---------------------------------------------------------------------------

func _foil_reset() -> void:
	foil_fly = 0.0
	foil_trim = 0.0
	foil_pitch = 0.0
	foil_pv = 0.0
	foil_lift = 0.0
	_foil_l = 0.0
	_foil_drag = 0.0
	_foil_vent = 0.0
	_foil_was = false
	foil_depth = foil_mast

## Coefficient de portance max utilisable (appui pied arrière à fond, avant décrochage).
func _foil_cl_max() -> float:
	return FOIL_CL_A * (0.12 + FOIL_AOA0)

## Vitesse (m/s) où l'aile, cabrée à fond, arrache la planche (poids + succion de la carène).
func _foil_v_to() -> float:
	var need := maxf(mass * G * (1.0 + FOIL_SUCK * 0.4) - foil_up, 1.0)
	return sqrt(2.0 * need / (RHO_W * foil_s * _foil_cl_max()))

## Traînée du foil seul (N) à la vitesse v et au coefficient de portance cl.
func _foil_d(v: float, cl: float, depth: float) -> float:
	var q := 0.5 * RHO_W * v * v
	var cdi := cl * cl / (PI * Gear.FOIL_AR * 0.85)
	var mast_wet := clampf(depth, 0.0, foil_mast)
	# aile (profil + induite), stab, mât mouillé (corde 12,5 cm), fuselage
	return q * (foil_s * (0.0085 + cdi) + Gear.FOIL_STAB_CM2 / 10000.0 * 0.012 + mast_wet * 0.125 * 0.011 + 0.0012)

## Estimation (écran Matériel) : traînée totale à vitesse v, en vol si fly > 0,5.
func _foil_sim_drag(v: float, fly: float) -> float:
	if fly > 0.5:
		var q := 0.5 * RHO_W * maxf(v, 0.5) * maxf(v, 0.5)
		var cl := clampf(mass * G / (q * foil_s), 0.0, _foil_cl_max())
		return _foil_d(v, cl, foil_mast - 0.45) + LIN_DRAG * 0.3 * v
	# avant le décollage, l'aile cabrée soulage déjà la carène (comme en jeu, appui arrière)
	var lr := clampf(0.5 * RHO_W * v * v * foil_s * _foil_cl_max() / (mass * G), 0.0, 1.0)
	return k_disp * v * v * (1.0 - FOIL_UNLOAD * lr) + LIN_DRAG * v + _foil_d(v, _foil_cl_max() * lr, foil_mast)

## Portance et traînée de l'aile, assiette pilotée par l'appui pied arrière (Espace).
func _foil_forces(dt: float) -> void:
	var v := maxf(vf, 0.0)
	var ok := state == S.SAILING or state == S.JIBE or state == S.TACK
	if not ok:
		foil_fly = move_toward(foil_fly, 0.0, dt * 5.0)
		_foil_was = false
	var u_in := _in_str("saut") if ok and ai == null else 0.0
	# manette : la hauteur de vol se dose au stick gauche, tiré vers soi on monte, poussé on rase l'eau
	if ok and pad_dev() >= 0:
		var pull := Pad.pull(pad_dev())
		if pull > 0.0:
			u_in = maxf(u_in, pull)
		elif u_in <= 0.0:
			u_in = FOIL_PUSH * pull
	foil_trim = move_toward(foil_trim, u_in, dt * (2.4 if u_in > foil_trim else 3.2))
	# sur la coque (remi 14 déc. soir : « on doit juste décoller avec la vitesse ») : le rider
	# cabre tout seul quand la vitesse de décollage approche, le foil sort sans toucher à rien.
	var tk := smoothstep(0.78, 0.96, v / maxf(_foil_v_to(), 0.1))
	var p_t := lerpf(-0.045, 0.12, tk) if ok else 0.0
	# en vol (remi 14 déc. : « beaucoup trop sensible ») : le rider tient la hauteur tout seul.
	# Espace ne règle plus l'assiette mais la hauteur visée (mi-mât relâché, 2/3 tenu) ; l'assiette
	# vient d'un régulateur : portance d'équilibre (poids) corrigée par l'écart de hauteur et la
	# vitesse verticale, bornée sous le décrochage. Trop lent : l'aile ne porte plus, on redescend
	# doucement sur la coque.
	var hgt := maxf(pos.y - water_h, 0.0)
	var auto_k := smoothstep(0.05, 0.16, hgt) * foil_fly if ok else 0.0
	var a_auto := 0.0
	if auto_k > 0.0 and v > 1.0:
		var h_t := lerpf(FOIL_H_LO, FOIL_H_HI, foil_trim) * foil_mast
		var cl_eq := maxf(mass * G - foil_up, 0.0) / maxf(0.5 * RHO_W * v * v * foil_s, 1.0)
		# vitesse verticale prise par rapport à la surface (la houle monte et descend sous la planche)
		var corr := (h_t - hgt) * 2.2 - (vy - _foil_sv) * 1.0
		# garde-fou : l'aile approche de la surface (crête de houle) -> on redescend franchement
		corr -= clampf((0.25 - (foil_mast + 0.02 - hgt)) * 4.0, 0.0, 0.5)
		corr = clampf(corr, -0.6, 0.6)
		var a_cmd := minf(cl_eq * (1.0 + corr) / FOIL_CL_A, 0.18)
		a_auto = a_cmd
		var p_auto := clampf(a_cmd - FOIL_AOA0 + atan2(vy, maxf(v, 1.0)), -0.08, 0.16)
		p_t = lerpf(p_t, p_auto, auto_k)
	foil_pv += ((p_t - foil_pitch) * 26.0 - foil_pv * 8.0) * dt
	foil_pitch = clampf(foil_pitch + foil_pv * dt, -0.2, 0.25)
	foil_depth = foil_mast + 0.02 - maxf(pos.y - water_h, 0.0)
	# ventilation : l'aile frôle la surface, aspire de l'air et lâche tout d'un coup
	var vent0 := _foil_vent
	if foil_depth < 0.03 - 0.012 * sail_stab and v > 2.0:
		_foil_vent = 1.0
	else:
		_foil_vent = move_toward(_foil_vent, 0.0, dt * (2.5 if foil_depth > 0.25 else 0.5))
	# incidence : assiette + calage, moins la montée (amortit le pompage vertical)
	var aoa := foil_pitch + FOIL_AOA0 - atan2(vy * foil_fly, maxf(v, 1.0))
	# en vol, l'incidence suit directement le régulateur (le rider dose au pied, sans retard) ;
	# l'assiette affichée de la planche le suit avec son inertie
	if auto_k > 0.0 and v > 1.0:
		aoa = lerpf(aoa, a_auto, auto_k)
	var cl := FOIL_CL_A * aoa
	if aoa > 0.2:
		cl = FOIL_CL_A * 0.2 - (aoa - 0.2) * 3.0   # décrochage
	cl = clampf(cl, -0.5, 1.2)
	var q := 0.5 * RHO_W * v * v
	var dk := smoothstep(0.0, 0.16, foil_depth) * (1.0 - 0.85 * _foil_vent)
	_foil_l = q * foil_s * cl * dk
	foil_lift = (_foil_l + foil_up) / (mass * G)
	_foil_drag = _foil_d(v, cl, foil_depth) + q * 0.004 * _foil_vent
	_foil_msg_cd -= dt
	if vent0 < 0.5 and _foil_vent >= 0.5 and foil_fly > 0.3 and ok:
		# plus de catapulte (remi 14 déc. soir) : l'aile lâche, la planche retombe sur sa coque
		sound.emit("splash_big")
		feel.emit(0.5)
		if ai == null:
			haptics.foil_vent()
		if ai == null and _foil_msg_cd <= 0.0:
			_foil_msg_cd = 4.0
			notify.emit("Foil trop haut", "warn")

## Vertical en foil : flottaison de la carène (avec succion) tant qu'elle touche l'eau,
## portance seule en vol, touchdown quand la coque retombe.
func _foil_vertical(dt: float, rt: float, sv: float) -> void:
	_foil_sv = sv
	var lz := (0.0 if no_plane else _foil_l * cos(foil_pitch)) + foil_up
	var top := rt + RIDE_UP
	var acc := -G
	if pos.y < top:
		# carène dans l'eau : flottaison, et la succion retient tant que l'aile ne porte pas
		# nettement plus que le poids
		acc += (top + 0.03 - pos.y) * 110.0 - (vy - sv) * 20.0
		acc += maxf(lz - mass * G * FOIL_SUCK, 0.0) / mass
	else:
		# en vol : portance, amortissement du stab et de l'aile (pas de rebond infini)
		acc += lz / mass - vy * 1.6
	vy += acc * dt
	vy = clampf(vy, -4.0, 3.0)
	pos.y += vy * dt
	var h := pos.y - (rt + 0.011)
	var fly_t := smoothstep(0.08, 0.2, h)
	foil_fly = move_toward(foil_fly, fly_t, dt * 5.0)
	var flying := foil_fly > 0.5
	if flying and not _foil_was:
		# décollage : la carène s'arrache, la traînée tombe d'un coup, silence
		_plane_kick = 0.8
		sound.emit("sail_flap")
		surge.emit(1.3)
		feel.emit(0.6)
		if ai == null:
			haptics.foil_up()
		if ai == null and _foil_msg_cd <= 0.0:
			_foil_msg_cd = 6.0
			notify.emit("En vol !", "good")
	elif not flying and _foil_was and pos.y < top + 0.02:
		# touchdown : la coque retombe, freine, et pique si on arrive vite et nez bas
		var hard := clampf(-vy / 2.0, 0.0, 1.0)
		vf *= 1.0 - 0.06 - 0.12 * hard
		_splash_at(pos, 0.4 + 0.5 * hard)
		sound.emit("splash_big" if hard > 0.4 else "land")
		feel.emit(0.4 + 0.5 * hard)
		if ai == null:
			haptics.foil_down(hard)
	_foil_was = flying
	if pos.y < rt - 0.1:
		pos.y = rt - 0.1
		vy = maxf(vy, sv)

## Le foil touche le fond : la planche retombe sur sa coque et ralentit fort, sans chute.
func _foil_ground(rocky: bool) -> void:
	foil_fly = 0.0
	vf = minf(vf, 2.5)
	vh = Vector3(-sin(yaw), 0, -cos(yaw)) * vf
	rock_hit_start(rocky)
	sound.emit("land")
	feel.emit(0.5)
	if ai == null and _foil_msg_cd <= 0.0:
		_foil_msg_cd = 4.0
		notify.emit("Foil dans les rochers !" if rocky else "Foil sur le fond !", "warn")

## Aide à l'écran : décoller, puis tenir la hauteur (jauge = hauteur de vol / mât).
func _foil_prompt() -> Dictionary:
	var v_to := _foil_v_to()
	if foil_fly < 0.5:
		if vf < 1.5 or no_plane:
			return {}
		return {"id": "foil_up", "action": "pomper", "text": "Pompez",
				"fill": clampf(vf / v_to, 0.0, 1.0), "urgent": false}
	var hgt := maxf(pos.y - water_h, 0.0)
	var hk := clampf(hgt / foil_mast, 0.0, 1.0)
	if jump_charge > 0.0:
		var sw := jump_charge >= JUMP_SWEET
		return {"id": "jump", "action": "saut", "text": "LÂCHEZ !" if sw else "Appel...", "fill": jump_charge, "urgent": sw, "sweet": JUMP_SWEET}
	if foil_depth < 0.15:
		return {"id": "foil_hi", "action": "saut", "text": "Trop haut !", "fill": hk, "urgent": true}
	if vf < _foil_v_to() * 0.75:
		return {"id": "foil_lo", "action": "pomper", "text": "Pompez", "fill": hk, "urgent": true}
	# remi 19 déc. : plus d'indicateur de hauteur (« 56 CM / SPACE ») en vol normal
	return {}


## Surcouche « mouillé » sur tous les maillages de la planche : la coque s'assombrit et brille sous
## la flottaison, l'eau remonte en languettes au-dessus (shaders/board_wet.gdshader).
func _board_wet_apply(root: Node) -> void:
	if _wet_mat == null:
		_wet_mat = ShaderMaterial.new()
		_wet_mat.shader = load("res://shaders/board_wet.gdshader")
		_wet_mat.render_priority = 1
	if root is MeshInstance3D:
		(root as MeshInstance3D).material_overlay = _wet_mat
	for c in root.get_children():
		_board_wet_apply(c)
