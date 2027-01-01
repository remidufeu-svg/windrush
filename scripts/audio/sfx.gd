class_name Sfx
extends Node
## Sons du jeu : enregistrements de res://assets/sounds/ mixés en couches, et sons générés
## par code (AudioStreamWAV 22 050 Hz) pour tout ce qui n'a pas de fichier.
##
## Mix (couches qui se croisent selon la situation) :
## - VENT : claques sèches qui saturent le micro (remi 26 déc.) : une prise de vent très ouverte passe dans un écrêtage du
##   bus « Vent », poussé par le vent apparent et les rafales, puis dans un coupe-bas ; placée en 3D du côté d'où
##   vient le vent apparent (le son tourne quand on change de cap) ;
## - MER : longues vagues lourdes qui arrivent au vent, passent et s'éloignent ; nappe de déferlantes dans la zone de
##   vagues de bord ; côte selon l'endroit, plage, rochers ou côte sauvage (ShoreSound) ;
## - CARÈNE : clapot lent, eau sous la planche au planing, aileron (FinSound) et foil (FoilSound) simulés, claquements de carène sur le
##   clapot (l'eau enfle, _hull_slap), nage quand on est à l'eau ;
## - ÉVÉNEMENTS : éclaboussures 3D au niveau de la planche (appel, réception, chute,
##   catapulte, waterstart), claquement de voile (empannage, virement, pumping, catapulte),
##   corne de départ, tempête (météo forte et Storm Challenge), cliquet d'écoute.
##
## Fichiers : res://assets/sounds/<nom>.ogg|.wav|.mp3 remplace le son généré ; <nom>_1,
## <nom>_2... (jusqu'à _12, trous permis) sont des variantes tirées au hasard.

const RATE := 22050
const SOUND_DIR := "res://assets/sounds/"
const LOOPS := ["wind_loop", "water_slow_loop", "planing_loop", "planing_clear_loop", "sail_flutter_loop", "board_whistle_loop",
	"swell_loop", "swim_loop", "surf_zone_loop", "storm_loop", "gurgle_loop", "storm_surge_loop",
	"leech_loop", "rig_howl_loop", "sea_rumble_loop"]
const ONESHOTS := ["sail_flap", "splash_small", "splash_big", "wave_break", "gulls", "horn",
	"beep", "flip", "planing_on", "takeoff", "waterstart", "pump",
	"horn_long", "sail_flap_burst", "sail_load", "rig_creak", "breath", "breath_short", "success",
	"land_soft", "land_mid", "land_hard", "gust_whoosh", "bone_break",
	"rock_crash", "rock_hit", "fall_splash", "body_hit_sand", "body_hit_rock", "body_hit_wood", "thunder"]
## Sons sans générateur : seulement si le fichier existe.
const FILE_ONLY := ["wind_loop", "planing_loop", "planing_clear_loop", "sail_flutter_loop", "swell_loop",
	"swim_loop", "takeoff", "waterstart", "pump", "horn_long", "surf_zone_loop", "storm_loop",
	"sail_flap_burst", "breath", "breath_short", "success", "gurgle_loop", "storm_surge_loop", "gulls",
	"land_soft", "land_mid", "land_hard", "rock_crash", "rock_hit", "fall_splash", "bone_break",
	"body_hit_sand", "body_hit_rock", "body_hit_wood", "thunder"]
## Sons joués en 3D au niveau de la planche (les autres : 2D, interface et corne).
const WORLD := ["sail_flap", "splash_small", "splash_big", "flip",
	"planing_on", "takeoff", "waterstart", "pump", "sail_flap_burst",
	"land_soft", "land_mid", "land_hard", "rock_crash", "rock_hit", "fall_splash"]
const MAX_VARIANTS := 12
## Correction de niveau par son (dB), ajoutée au volume demandé (prises très fortes).
const GAIN := {"horn": -6.0, "horn_long": -6.0, "beep": -4.0,
	"sail_flap_burst": -2.0, "wave_break": -6.0, "rock_hit": -9.0, "fall_splash": -2.0,
	"land_soft": -8.0, "land_mid": -5.0, "land_hard": -3.0,
	"body_hit_sand": -5.0, "body_hit_rock": -4.0, "body_hit_wood": -4.0, "bone_break": -3.0}
const POOL_SIZE := 4
const POOL3D_SIZE := 12
const SHORE_DB := -4.0     # côte (plage, rochers, sauvage) au bord de l'eau
## Côte coupée quand il n'y a pas de vagues de bord : il reste ce niveau (dB).
const SHORE_CALM_DB := -9.0
const FIN_DB := -7.0        # aileron simulé
const FOIL_DB := 0.0        # foil en vol : un peu sous le vent
## Atténuation de toute l'ambiance quand la musique des menus joue (dB à plein volume).
const MENU_DUCK_DB := -16.0
const AMB_BUS_DB := -5.0
## Respiration de l'ambiance sur les impacts (dB au plus fort, remontée en ~1,5 s).
const DUCK := {"rock_crash": -9.0, "rock_hit": -4.0, "body_hit_sand": -5.0, "body_hit_rock": -8.0, "body_hit_wood": -8.0, "bone_break": -8.0, "land_soft": -3.0, "land_mid": -6.0, "land_hard": -8.0, "splash_big": -6.0, "fall_splash": -7.0, "sail_flap_burst": -4.0,
	"waterstart": -4.0, "flip": -5.0}
const DUCK_RECOVER_DB_S := 4.5
## Respiration du rider : baissée de 12 dB (remi 14 déc. « bruit respiration trop fort »).
const BREATH_DB := -16.0
## Sons coupés à la demande de remi : « planing_on » (souffle aigu 2,2-3,8 kHz joué au
## déjaugeage, au début de chaque bord) jugé strident.
# remi 16 déc. : plus de son de surbordage (le « wumpf » de la toile qui se charge)
const MUTED := ["planing_on", "sail_load"]
## Grincement du wishbone et sifflement de chute : coupés, remi y entendait des « cordes »
## bizarres (résonateurs synthétiques). On garde seulement la toile qui se charge.
const CREAK_ON := false
const LEECH_ON := false
## Mastering du bus Master : coupe-bas, air, compression douce, limiteur -1 dB.
const MASTER_PRE_DB := 1.5

## Génération sur plusieurs cœurs (WorkerThreadPool). Désactivable en cas de souci.
var use_threads := true
## Durée de la dernière génération, en millisecondes (diagnostic).
var gen_ms := 0.0

var main = null
var _duck := 0.0
## Accueil (page principale du menu, sur la plage) : 0..1, lissé. La mer y passe devant
## (remi 13 déc. « menu principal on doit entendre plus la mer ») : moins d'atténuation sous la
## musique, ressac plus fort et quelques vagues qui déferlent tout près.
var _home_k := 0.0
const HOME_DUCK_KEEP := 0.35   # part de MENU_DUCK_DB gardée sur l'accueil (-16 -> ~-5,6 dB)
const HOME_SHORE_DB := 6.0     # ressac en plus sur l'accueil
@warning_ignore("unused_private_class_variable")
var _chop_t := 0.0
## Clapot sous la planche au planing. Cadence = vagues de clapot rencontrées (2 -> 7,5 par seconde selon la vitesse), quelques sauts au-dessus
## d'une vague, accent d'une frappe sur trois ou quatre, plus les vrais impacts de la physique.
var _slap_t := 0.0
## Bouffées de vent (remi 16 déc. « j'aime pas le sifflement ») : le vent n'est plus un souffle
## lisse qui s'éclaircit jusqu'à siffler, mais un grondement grave qui pousse par à-coups.
## _buffet = processus aléatoire lissé (-1..1) qui module gain et coupure ; cadence 1-4 Hz.
var _buffet := 0.0
var _buffet_tgt := 0.0
var _buffet_t := 0.0
## Vent qui claque (remi 26 déc. « pas de saturation dans les micros des claques de vent », « trop de fréquences basses ») :
## les claques arrivent dans un écrêtage dur (bus « Vent »), poussé de plus en plus fort par le vent apparent. Le coupe-bas
## vient APRÈS : le grave fait saturer, mais on ne l'entend presque pas.
const WIND_LP_MIN := 3200.0    # Hz au calme : en dessous, le craquement de la saturation disparaît
const WIND_LP_MAX := 12000.0
const WIND_HP := 150.0
const WIND_DB := 1.5          # niveau général du vent
var _wind_clip: AudioEffectDistortion = null
## Voile dans les rafales : la toile se recharge (« wumpf ») quand une risée arrive bordé.
var _gust_sail_cd := 0.0
## ECHELLE DE TEMPETE (remi 23 dec.) : gale 0..1 = smoothstep(15 noeuds, 35 noeuds) du vent REEL,
## lissee (~1,2 s). 0 = brise (15 nds), 1 = tempete (35 nds). Lisible ailleurs : Sfx.gale. Tout ce
## qui s'entend en tempete (vent, voile, planche, mer, rafales, etouffement) est pilote par elle.
const GALE_KN_LO := 15.0
const GALE_KN_HI := 35.0
const GALE_LP_HZ := 7000.0     # Ambiance (vent compris) a gale = 1 : plus bas, les claques de vent ne saturent plus
const GALE_FX_LP_HZ := 5200.0  # Effets a gale = 1
var gale := 0.0
var _gust_wh_cd := 0.0
var _flap_storm_cd := 0.0
var _gale_lp: Array = []       # [Ambiance, Effets] AudioEffectLowPassFilter
var _gale_cut := 1.0
var _slap_n := 0
var _slap_ch := 0.0
var _surge := 0.0      # clapot sous la planche : pic, puis retombée
var _surge_g := 0.0    # le même, lissé
var _slap_cd := 0.0
var _gust_prev := 1.0
var _gust_push := 0.0
var streams := {}

var _mutex := Mutex.new()
var _gen_names: Array = []
var _amb := {}        # nom -> AudioStreamPlayer ou AudioStreamPlayer3D (couches en boucle)
var _amb_gain := {}   # nom -> gain linéaire lissé
## Niveau de base de chaque couche (dB), avant le gain dynamique.
var _amb_base := {"wind_loop": -3.0, "wind_lee": -5.0, "swell_loop": 4.0,
	"surf_zone_loop": -12.0, "storm_loop": -5.0,
	"storm_surge_loop": -12.0, "gurgle_loop": -27.0, "water_slow_loop": -22.0,
	"planing_loop": -13.0, "sail_flutter_loop": -4.0,
	"board_whistle_loop": 4.0, "swim_loop": -16.0, "leech_loop": -21.0,
	"rig_howl_loop": -22.0, "sea_rumble_loop": -13.0}
var _pool: Array = []
var _pool_i := 0
var _pool3d: Array = []
var _pool3d_i := 0
var _shore: ShoreSound = null   # plage, rochers, côte sauvage : la côte la plus proche
var _fin: FinSound = null
var _foil: FoilSound = null
var _gulls: Array = []     # [{player, next}]
var _flutter_prev := 0.0
var _flap_cd := 0.0
var _cam := Vector3.ZERO
var _warned := {}
var _state_prev := -1
var _side_prev := 0.0
var _surf_next := 2.0
var _wind_lp: AudioEffectLowPassFilter = null
var _sheet_prev := -1.0
var _sheet_acc := 0.0
@warning_ignore("unused_private_class_variable")
var _tick_cd := 0.0
var _load_cd := 0.0
var _creak_cd := 0.0
var _sheet_rate := 0.0
## Respiration d'adrénaline (prise de remi) : jamais plus d'une fois toutes les ~10 s.
const BREATH_CD := 10.0
var _breath_cd := 0.0
var _air_t := 0.0
var _round_ended := false
var _success_cd := 0.0
## Variantes (fichiers <nom>_k ou générées avec d'autres tirages) : nom -> Array d'AudioStream.
var variants := {}
const VARIANTS := {"splash_big": 3, "rig_creak": 5, "sail_load": 3}
const PITCH_VAR := {"splash_big": 0.08, "fall_splash": 0.06, "gulls": 0.0, "thunder": 0.0, "wave_break": 0.1, "sail_flap": 0.1,
	"pump": 0.08, "gust_whoosh": 0.1, "land_soft": 0.06, "land_mid": 0.06, "land_hard": 0.05, "ratchet": 0.0, "sail_load": 0.08, "rig_creak": 0.12, "horn": 0.0, "horn_long": 0.0, "beep": 0.0}


# --- API --------------------------------------------------------------------

## Ambiance retenue pendant le chargement (remi 17 déc. : mer audible avant l'accueil),
## libérée par main au dévoilement du menu, puis fondu d'entrée.
const AMB_HOLD_DB := -80.0
const AMB_FADE_S := 2.5
var _amb_hold := true
var _amb_in := 0.0

func release_ambience() -> void:
	_amb_hold = false


func setup(m) -> void:
	main = m
	_ensure_bus("Ambiance")
	var _ab := AudioServer.get_bus_index("Ambiance")
	if _ab != -1:
		AudioServer.set_bus_volume_db(_ab, AMB_HOLD_DB)
	_ensure_bus("Effets")
	_ensure_bus("Vent")
	_master_chain()
	_hook_messages()
	generate_all()
	_build_players()
	_build_music()
	SoundTune.refresh()   # les bus existent : les sons réglés à la main prennent leur propre bus
	_start_loops()


func update(d: Dictionary) -> void:
	var dt := get_process_delta_time()
	if dt <= 0.0 or dt > 0.25:
		dt = 1.0 / 60.0
	var speed: float = d.get("speed_ms", 0.0)
	var planing: float = clampf(d.get("planing", 0.0), 0.0, 1.0)
	var flutter: float = clampf(d.get("flutter", 0.0), 0.0, 1.0)
	var app: float = d.get("app_wind_ms", 0.0)
	var in_air: bool = d.get("in_air", false)
	var on_water: bool = d.get("on_water", true)
	# foil en vol (0..1) : plus de bruit de carène, seuls le mât et l'aile sont dans l'eau
	var foil_k: float = clampf(d.get("foil", 0.0), 0.0, 1.0)
	_cam = d.get("cam_pos", _cam)
	var pl = main.get("player") if main != null else null
	var ppos: Vector3 = pl.pos if pl != null else _cam
	var tw := Settings.wind_ms() if pl == null else (pl.true_wind as Vector3).length()
	var st: int = pl.state if pl != null else 0
	var swimming := st == Windsurfer.S.WATER or st == Windsurfer.S.FALL
	var active := on_water or in_air   # faux dans le menu, l'écran Matériel et la pause
	gale = lerpf(gale, smoothstep(GALE_KN_LO, GALE_KN_HI, tw * 1.94384), clampf(dt * 0.8, 0.0, 1.0))
	var gl := gale

	# --- vent : deux lectures décalées, placées du côté d'où vient le vent apparent ---------
	var wet := on_water and not in_air
	# la vitesse se sent au vent apparent : plus fort, plus clair (le passe-bas s'ouvre) et plus saturé
	# rafales : le vent gonfle vite quand la risée arrive et retombe plus lentement
	var gu: float = float(pl.gust) if pl != null and pl.get("gust") != null else 1.0
	var gk := clampf((gu - 1.0) / 0.3, -1.0, 1.0)
	_gust_push = maxf(_gust_push * exp(-dt * 1.2), clampf((gu - _gust_prev) / maxf(dt, 0.001) * 0.8, 0.0, 1.0))
	_gust_prev = gu
	# bouffées : cible aléatoire renouvelée toutes les 0,25-1 s (plus vite dans le vent fort),
	# suivie avec une montée rapide et une retombée plus lente ; amplitude selon le vent apparent
	_buffet_t -= dt
	if _buffet_t <= 0.0:
		_buffet_t = randf_range(0.25, 1.0) / (0.6 + 0.4 * smoothstep(4.0, 14.0, app))
		_buffet_tgt = randf_range(-1.0, 1.0)
		if randf() < 0.25:
			_buffet_tgt = randf_range(0.6, 1.0)   # coup de vent franc de temps en temps
	var bspeed := 7.0 if _buffet_tgt > _buffet else 3.0
	_buffet = lerpf(_buffet, _buffet_tgt, clampf(dt * bspeed, 0.0, 1.0))
	var bamp := 0.12 + 0.3 * smoothstep(2.0, 12.0, app) + 0.22 * gl
	var bmul := 1.0 + bamp * _buffet
	var gmul := (1.0 + 0.5 * maxf(gk, 0.0) - 0.3 * maxf(-gk, 0.0)) * (1.0 + (0.6 + 0.7 * gl) * _gust_push) * bmul * (1.0 + 0.5 * gl)
	# les lecteurs gardent un niveau fixe : c'est le bus qui pousse dans l'écrêtage puis règle le volume
	var wk := clampf(app / 18.5, 0.0, 1.3)
	var there := smoothstep(0.5, 4.0, app)
	_amb_set("wind_loop", there, 1.02, dt, 1.6, 6.0)
	_amb_set("wind_lee", there * (0.75 + 0.25 * _buffet), 0.985, dt, 1.6, 6.0)
	if _wind_clip != null:
		var push := (1.2 + 3.6 * smoothstep(4.0, 16.5, app)) * (1.0 + 0.5 * maxf(gk, -0.5) + 0.5 * _gust_push) \
			+ (0.8 if in_air else 0.0)
		var lvl := (0.32 + 0.95 * wk) * gmul / (1.0 + 0.5 * gl) * (1.35 if in_air else 1.0) / pow(push, 0.72)
		var wq := 1.0 - exp(-dt * 12.0)
		_wind_clip.pre_gain = lerpf(_wind_clip.pre_gain, linear_to_db(push), wq)
		_wind_clip.post_gain = lerpf(_wind_clip.post_gain, WIND_DB + linear_to_db(maxf(lvl, 0.001)), wq)
	if _wind_lp != null:
		var fc := minf(WIND_LP_MAX, WIND_LP_MIN * pow(2.0, 1.7 * wk + 0.4 * gk + 0.4 * _gust_push))
		_wind_lp.cutoff_hz = lerpf(_wind_lp.cutoff_hz, fc, clampf(dt * 8.0, 0.0, 1.0))
	_place_wind(pl, dt)

	# --- mer : large / côte / rochers / déferlantes selon la position -------------
	var co := Vector3(-1000.0, 0.0, 0.0)
	var terrain = main.get("terrain") if main != null else null
	# hors de l'eau (menus, accueil) : la mer s'écoute depuis la caméra, pas depuis la planche
	var spos: Vector3 = ppos if active and _cam.distance_to(ppos) < 12.0 else _cam
	for bn in BOARD_LOOPS:
		var bp = _amb.get(bn)
		if bp is AudioStreamPlayer3D:
			bp.position = ppos + Vector3(0.0, 0.3, 0.0)
	if terrain != null and terrain.has_method("coast_at"):
		co = terrain.coast_at(spos.x, spos.z)
	var offshore := smoothstep(60.0, 550.0, -co.x)
	var seaf := clampf(0.45 + tw / 12.0, 0.45, 1.25) * (1.0 + 0.5 * gl)
	_swell(pl, offshore, seaf, dt)
	var surf_k := 1.0
	var wv = main.get("waves") if main != null else null
	if wv != null:
		surf_k = 0.0 if not wv.shore_on else clampf(float(wv.surf), 0.3, 2.0)
	_amb_set("surf_zone_loop", clampf(co.z, 0.0, 1.0) * surf_k, 1.0, dt, 1.0)
	var weather = main.get("weather") if main != null else null
	var storm := maxf(smoothstep(14.0, 21.0, tw), gl)
	if weather != null:
		storm = maxf(storm, maxf(float(weather.storm), float(weather.grain_k) * 0.6))
	# grondement grave de la mer (houle qui pousse) : monte avec l'echelle de tempete
	_amb_set("sea_rumble_loop", pow(gl, 1.2) * (0.6 + 0.4 * offshore), 1.0, dt, 0.6, 0.5)
	_amb_set("storm_loop", storm, 1.0, dt, 0.5)
	_amb_set("storm_surge_loop", storm, 1.0, dt, 0.5)
	if _shore != null:
		var sdb := 0.0
		if wv != null:
			sdb = SHORE_CALM_DB if not wv.shore_on else linear_to_db(clampf(0.55 + 0.45 * float(wv.surf), 0.5, 1.6))
		_shore.tick(terrain, spos, SHORE_DB + sdb + HOME_SHORE_DB * _home_k + 4.0 * gl, dt)
	if active:
		_surf_breaks(terrain, ppos, co, dt)
	elif _home_k > 0.5:
		_home_breaks(spos, dt)

	# --- carène et nage ----------------------------------------------------------
	var slow := (1.0 - 0.75 * planing) * clampf(0.35 + speed / 4.0, 0.35, 1.0)
	_amb_set("water_slow_loop", slow if wet and not swimming else 0.0,
		1.0, dt, 20.0 if in_air else 4.0)
	# eau qui file sous la planche (remi 26 déc. : « planche au planing ») : monte avec le planing, s'arrête net en l'air
	var plane := (0.1 + 0.95 * planing + 0.35 * smoothstep(5.0, 18.5, speed)) * smoothstep(2.0, 6.0, speed) * (1.0 - foil_k)
	_amb_set("planing_loop", plane * (1.0 + 0.3 * gl) if wet and not swimming else 0.0,
		1.02, dt, 25.0 if in_air else 5.0, 12.0)
	# chaque clapot fait enfler et s'éclaircir cette eau, puis elle retombe en un huitième de seconde
	_surge_g = lerpf(_surge_g, _surge, 1.0 - exp(-dt / 0.015))
	_surge *= exp(-dt / 0.13)
	if _amb.has("planing_loop"):
		var eau = _amb["planing_loop"]
		var clair = _amb.get("planing_clear_loop")
		var enfle := 0.55 + 1.7 * _surge_g
		if clair != null:
			# la même eau sans ses graves (900 Hz et plus) : muette au repos, elle porte les aigus à 0,55 + 2,6 x au lieu de 0,55 + 1,7 x (dosage de la page d'écoute)
			clair.volume_db = eau.volume_db + linear_to_db(maxf(sqrt(maxf(pow(0.55 + 2.6 * _surge_g, 2.0) - enfle * enfle, 0.0)), 0.0001))
			clair.pitch_scale = eau.pitch_scale
		eau.volume_db += linear_to_db(enfle)
	# aileron : simulé, il force avec l'appui de la voile et décroche en spin out
	if _fin != null:
		var fk := (1.0 - foil_k) if wet and active and not swimming and pl != null else 0.0
		_fin.tick(dt, ppos + Vector3(0.0, -0.2, 0.0), speed, clampf(float(pl.force_ratio), 0.0, 1.3) * 0.6 if pl != null else 0.0,
			gk, 1.0 if pl != null and pl.spinout_t > 0.0 else 0.0, fk * smoothstep(0.1, 0.6, planing))
	_amb_set("swim_loop", 0.8 if swimming and active else 0.0, 1.0, dt, 1.5)
	# gargouillis sous la coque : planche lente ou arrêtée, et quand on est à l'eau
	var gurgle := (1.0 - planing) * (1.0 - smoothstep(2.0, 6.0, speed)) if wet else 0.0
	_amb_set("gurgle_loop", maxf(gurgle, 0.7 if swimming else 0.0) if active else 0.0, 1.0, dt, 2.0)
	# foil : l'eau sur le mât et l'aile, selon la vitesse, la hauteur de vol et l'appui (windfoil et wing)
	if _foil != null:
		_foil.tick(dt, ppos + Vector3(0.0, -0.4, 0.0), speed, float(d.get("foil_rise", 0.5)), float(d.get("foil_load", 1.0)),
			float(d.get("foil_vent", 0.0)), gk, foil_k if wet and active and not swimming else 0.0)
	# sifflement d'aileron (Réglages > Son, coupé par défaut) : à peine audible, plafonné pour rester grave. Pas en foil.
	var wh := 0.0
	if wet and bool(Settings.q.get("fin_whistle", false)):
		wh = smoothstep(7.0, 15.0, speed) * smoothstep(0.5, 0.9, planing) * (1.0 - foil_k)
	_amb_set("board_whistle_loop", wh * 0.07 * clampf(0.45 + (speed - 7.0) / 10.0, 0.45, 1.25),
		0.75, dt, 1.5 if in_air else 2.5, 0.6)
	# la chute siffle quand la voile est bordée et tire fort (vent apparent soutenu)
	var fr: float = clampf(float(pl.force_ratio), 0.0, 1.5) if pl != null else 0.0
	var leech := smoothstep(0.45, 1.1, fr) * smoothstep(5.0, 13.0, app) * (1.0 - flutter)
	_amb_set("leech_loop", leech if LEECH_ON and active and st == Windsurfer.S.SAILING else 0.0,
		1.05, dt, 1.5, 2.0)
	# faseyement continu (prise de remi) : plus on choque ou plus on est dévent, plus il bat
	# en tempete la toile vibre meme bordee (vibration de la chute), de plus en plus fort
	var vibe := 0.6 * gl * smoothstep(8.0, 16.0, app) * (1.0 if st == Windsurfer.S.SAILING else 0.0)
	_amb_set("sail_flutter_loop", maxf(pow(flutter, 0.8) * clampf(app / 8.0, 0.25, 1.3), vibe) if active else 0.0,
		1.03, dt, 4.0, 5.0)
	# sifflement dans le greement et les haubans : seulement en tempete, bouffees et rafales
	var howl := smoothstep(0.3, 1.0, gl) * smoothstep(8.0, 20.0, app) \
		* clampf(0.4 + 0.35 * (0.5 + 0.5 * _buffet) + 0.6 * _gust_push, 0.0, 1.3)
	_amb_set("rig_howl_loop", howl if active and not swimming else 0.0,
		1.0, dt, 1.5, 1.8)

	# Carène qui claque sur le clapot au planing : cadence et force suivent la vitesse
	# (remplace les petites éclaboussures, jugées comme des « gouttes » en fond).
	_slap_t -= dt
	_slap_cd -= dt
	var ch: float = float(pl.chatter) if pl != null else 0.0
	var sk := smoothstep(4.5, 15.0, speed) * smoothstep(0.35, 0.85, planing) * (1.0 - foil_k)
	if wet and active and not swimming and sk > 0.02 and pl != null:
		var chop_k := 1.0
		if wv != null and wv.get("chop") != null:
			chop_k = clampf(float(wv.chop), 0.3, 1.6)
		# le nez percute vraiment une vague (détecté par la physique) : frappe franche
		if ch - _slap_ch > 0.03 and _slap_cd <= 0.0:
			_hull_slap(clampf(0.75 + (ch - _slap_ch) * 5.0, 0.75, 1.3) * maxf(sk, 0.5))
			_slap_t = maxf(_slap_t, 0.08)
		elif _slap_t <= 0.0:
			var rate := lerpf(2.2, 7.5, sk) * (0.75 + 0.3 * chop_k) * (1.0 + 0.25 * gl)
			_slap_t = randf_range(0.7, 1.35) / rate
			_slap_n += 1
			# de temps en temps la planche survole une vague : un trou dans le rythme
			if randf() < 0.88:
				var acc := 1.25 if _slap_n % randi_range(3, 4) == 0 else 1.0
				_hull_slap(sk * randf_range(0.55, 0.95) * acc * (0.8 + 0.25 * chop_k))
	_slap_ch = ch

	# Claquement franc quand la voile se met brusquement à faseyer.
	_flap_cd -= dt
	if flutter > 0.6 and _flutter_prev <= 0.6 and _flap_cd <= 0.0:
		play("sail_flap", -4.0 + 4.0 * clampf(app / 10.0, 0.0, 1.0) + 3.0 * gl)
		_flap_cd = 1.5
	_flutter_prev = flutter
	# Rafale qui arrive voile bordée : la toile se recharge d'un coup (« wumpf » grave), et un
	# claquement de monofilm si la voile faseyait un peu.
	_gust_sail_cd -= dt
	if active and wet and pl != null and st == Windsurfer.S.SAILING and _gust_push > 0.55 - 0.2 * gl and _gust_sail_cd <= 0.0:
		var frg: float = clampf(float(pl.force_ratio), 0.0, 1.5)
		if frg > 0.3:
			play_at("sail_load", _rig_pos(pl), -13.0 + 7.0 * clampf(frg, 0.0, 1.2))
			if flutter > 0.2 or gl > 0.35:
				play_at("sail_flap", _rig_pos(pl), -10.0 + 4.0 * clampf(app / 10.0, 0.0, 1.0) + 4.0 * gl)
			_gust_sail_cd = randf_range(2.5, 4.5) / (1.0 + gl)
	# tempete : la voile claque d'elle-meme de temps en temps, de plus en plus souvent
	_flap_storm_cd -= dt
	if active and pl != null and st == Windsurfer.S.SAILING and gl > 0.25 and _flap_storm_cd <= 0.0:
		_flap_storm_cd = randf_range(0.9, 2.6) / (0.4 + gl)
		play_at("sail_flap", _rig_pos(pl), -16.0 + 10.0 * gl + 3.0 * _gust_push)
	# rafale audible : coup de vent qui passe (balayage grave -> medium -> grave)
	_gust_wh_cd -= dt
	if active and _gust_push > 0.6 and gl > 0.2 and _gust_wh_cd <= 0.0:
		play("gust_whoosh", -18.0 + 9.0 * gl)
		_gust_wh_cd = randf_range(2.5, 5.0)

	if pl != null and active:
		_watch_player(pl, speed, app)
	_watch_round_end()
	_music_update(dt)
	_gale_lp_update(gl if active else 0.0, dt)

	# Goélands : cris de temps en temps, seulement si la caméra n'est pas trop loin.
	for g in _gulls:
		g.next -= dt
		if g.next <= 0.0:
			g.next = randf_range(5.0, 16.0)
			# tempete : les oiseaux se taisent (plus aucun cri vers 28 nds)
			if randf() < smoothstep(0.05, 0.6, gl):
				continue
			var gp: AudioStreamPlayer3D = g.player
			if g.follow:
				if not active or _shore == null:
					continue
				gp.position = _shore.nearest() + Vector3(randf_range(-80.0, 80.0), 25.0, 30.0)
			var gs := _pick("gulls")
			if gs != null:
				gp.stream = gs
			if gp.is_inside_tree() and gp.position.distance_to(_cam) < 700.0:
				gp.pitch_scale = randf_range(0.92, 1.08)
				gp.volume_db = randf_range(-2.0, 4.0) - 8.0 * gl
				gp.play()


## La planche rencontre un clapot (k 0..1,3) : pas de bruit de coup (remi a refusé tous ceux proposés), c'est l'eau sous la planche
## qui enfle, s'éclaircit et retombe (_surge, appliqué à planing_loop et planing_clear_loop). La caméra encaisse le même choc.
func _hull_slap(k: float) -> void:
	_slap_cd = 0.07
	k *= 1.0 + 0.45 * gale   # clapot de tempete : la planche tape plus fort
	# un clapot sur deux s'entend à peine, un sur cinq pousse vraiment : sinon l'eau reste gonflée en continu
	var w := randf()
	_surge = maxf(_surge, clampf(k * (randf_range(0.05, 0.25) if w < 0.5 else (randf_range(0.5, 0.9) if w < 0.8 else randf_range(1.2, 1.7))), 0.0, 1.8))
	var cam = main.get("camera") if main != null else null
	if cam != null and cam.has_method("hull_slap"):
		cam.hull_slap(k)


## Joue un son. Les sons « du monde » (éclaboussures, voile) partent en 3D de la planche,
## les autres (corne, bips) en 2D.
## Noms émis par le jeu -> sons. Une chute à l'eau est la même que la planche parte en catapulte ou non (remi 26 déc.).
const ALIAS := {"land": "land_mid", "catapult": "fall_splash"}
var _land_ms := -10000
var _fall_ms := -10000

func play(sound_name: String, volume_db := 0.0) -> void:
	var burst := sound_name in ["catapult", "rock_crash"]
	sound_name = ALIAS.get(sound_name, sound_name)
	var now := Time.get_ticks_msec()
	if sound_name == "splash_big":
		# gerbe demandée par la planche : chute, ou simple coque qui retombe à plat
		if now - _land_ms < 80:
			return   # la réception vient d'être jouée, son plouf est dedans
		var who = main.get("player") if main != null else null
		sound_name = "land_hard" if who != null and who.state in [Windsurfer.S.SAILING, Windsurfer.S.AIR] else "fall_splash"
	if sound_name.begins_with("land_"):
		_land_ms = now
	elif sound_name == "fall_splash":
		if now - _fall_ms < 2500:
			volume_db -= 6.0   # le corps, puis la planche ou la voile : la suite de la même chute
		_fall_ms = now
	if sound_name in MUTED:
		return
	if burst and is_inside_tree():
		# la voile part en vrac : rafale de claquements juste après le plongeon
		get_tree().create_timer(0.12).timeout.connect(play.bind("sail_flap_burst", volume_db - 3.0))
	if sound_name == "rock_crash" and is_inside_tree():
		# le corps suit la planche de 0,13 s dans cette prise : c'est là que l'os casse
		get_tree().create_timer(0.13).timeout.connect(func() -> void:
			var who = main.get("player") if main != null else null
			bones((who.pos if who != null else _cam) + Vector3(0.0, 0.6, 0.0)))
	if sound_name in WORLD and not _pool3d.is_empty():
		var at: Vector3 = _cam
		var pl = main.get("player") if main != null else null
		if pl != null:
			at = pl.pos + Vector3(0.0, 0.6, 0.0)
		play_at(sound_name, at, volume_db)
		return
	var st := _pick(sound_name)
	if st == null or _pool.is_empty() or not is_inside_tree():
		return
	var p := _free_player(_pool, _pool_i) as AudioStreamPlayer
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = st
	_tune(p, sound_name)
	p.volume_db = volume_db + GAIN.get(sound_name, 0.0)
	p.pitch_scale = _pitch(sound_name)
	p.play()
	_duck_on(sound_name, volume_db)


## Son de succès léger (prise de remi) sur les messages « trick » et « good » du joueur et
## des modes (figure, saut, empannage, waterstart, record...). Appelable d'ailleurs : success().
func _hook_messages() -> void:
	if main == null:
		return
	for k in ["player", "race", "challenge", "disc"]:
		var o = main.get(k)
		if o == null or not is_instance_valid(o):
			continue
		for sig in ["notify", "message"]:
			if o.has_signal(sig) and not o.is_connected(sig, _on_game_message):
				o.connect(sig, _on_game_message)


func _on_game_message(_text: String, kind: String) -> void:
	if kind == "trick":
		success(true)
	elif kind == "good":
		success(false)


func success(big := true, volume_db := 0.0) -> void:
	# remi 17 déc. : le son de succès fait « arcade », supprimé partout
	return
	if _success_cd > 0.0 or not is_inside_tree() or _pool.is_empty():
		return
	var st := _pick("success")
	if st == null:
		return
	_success_cd = 1.5
	var p := _free_player(_pool, _pool_i) as AudioStreamPlayer
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = st
	p.volume_db = volume_db + (-7.0 if big else -12.0)
	p.pitch_scale = 1.0 if big else 1.06
	p.play()


## Réglages : musique et sons du jeu coupables séparément (Settings.music_on / sound_on).
func _apply_mutes() -> void:
	var mus_on: bool = Settings.get("music_on") != false
	var snd_on: bool = Settings.get("sound_on") != false
	for b in [["Musique", mus_on], ["Ambiance", snd_on], ["Effets", snd_on], ["Interface", snd_on]]:
		var i := AudioServer.get_bus_index(b[0])
		if i != -1 and AudioServer.is_bus_mute(i) == bool(b[1]):
			AudioServer.set_bus_mute(i, not bool(b[1]))


## Fin de manche Race ou Storm : on souffle (lecture seule de main.race / main.challenge).
func _watch_round_end() -> void:
	if main == null:
		return
	var rc = main.get("race")
	var ended := false
	if rc != null and is_instance_valid(rc):
		ended = str(rc.get("phase")) == "finished"
	var ch = main.get("challenge")
	if ch != null and is_instance_valid(ch):
		ended = ended or (bool(ch.get("active")) and bool(ch.get("done")))
	if ended and not _round_ended:
		_breath_cd = 0.0
		breath(true, 0.8, 1.0)
	_round_ended = ended


## Respiration haletante au premier plan (2D, près de l'oreille) : strong = plusieurs souffles,
## sinon un seul. Appelable d'ailleurs (fin de manche Race/Storm : Sfx.breath(true)).
func breath(strong := true, delay := 0.0, volume_db := 0.0) -> void:
	if _breath_cd > 0.0 or not is_inside_tree():
		return
	_breath_cd = BREATH_CD * randf_range(0.9, 1.4)
	var n := "breath" if strong else "breath_short"
	if not streams.has(n) and not variants.has(n):
		return
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(_breath_now.bind(n, volume_db))
	else:
		_breath_now(n, volume_db)


func _breath_now(n: String, volume_db: float) -> void:
	var st := _pick(n)
	if st == null or _pool.is_empty():
		return
	var p := _free_player(_pool, _pool_i) as AudioStreamPlayer
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = st
	_tune(p, n)
	p.volume_db = volume_db + BREATH_DB + randf_range(-1.5, 1.0)
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()


## L'ambiance respire sous un impact : creux proportionnel à la force du son.
func _duck_on(sound_name: String, volume_db: float) -> void:
	if DUCK.has(sound_name):
		_duck = minf(_duck, DUCK[sound_name] * clampf(db_to_linear(volume_db) * 1.6, 0.25, 1.0))


## Joue un son en 3D à une position du monde.
## Corps du rider contre du solide. kind : sable, roche, bois, metal ; k : force 0..1,3 (elle règle le volume).
const BODY_HIT := {"sable": "body_hit_sand", "roche": "body_hit_rock", "bois": "body_hit_wood", "metal": "body_hit_wood"}

func body_hit(kind: String, k: float, at: Vector3) -> void:
	if kind == "roche" and k >= BONE_K and bones(at):
		return   # la prise des os contient déjà le choc du corps
	play_at(BODY_HIT.get(kind, "body_hit_wood"), at, linear_to_db(clampf(k, 0.12, 1.2)))


## Le rider se prend un rocher : un os casse (remi, 27 déc. 2026). Une seule fois par chute.
const BONE_K := 0.35          # force mini du choc du corps (environ 3 m/s)
const BONE_CD_MS := 5000
var _bone_ms := -BONE_CD_MS

func bones(at: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	if now - _bone_ms < BONE_CD_MS or not streams.has("bone_break"):
		return false
	_bone_ms = now
	play_at("bone_break", at)
	return true


func play_at(sound_name: String, at: Vector3, volume_db := 0.0) -> void:
	sound_name = ALIAS.get(sound_name, sound_name)
	if sound_name in MUTED:
		return
	var st := _pick(sound_name)
	if st == null or _pool3d.is_empty() or not is_inside_tree():
		return
	var p := _free_player(_pool3d, _pool3d_i) as AudioStreamPlayer3D
	_pool3d_i = (_pool3d_i + 1) % _pool3d.size()
	p.stream = st
	_tune(p, sound_name)
	p.position = at
	p.volume_db = volume_db + GAIN.get(sound_name, 0.0)
	p.pitch_scale = _pitch(sound_name)
	p.play()
	_duck_on(sound_name, volume_db)


## Réglages du son (SoundTune) sur un lecteur partagé ; un son hors de la liste reprend le bus normal.
func _tune(p: Node, sound_name: String) -> void:
	SoundTune.attach(p, "horn" if sound_name == "horn_long" else sound_name)


func _pick(sound_name: String) -> AudioStream:
	var st: AudioStream = streams.get(sound_name)
	if st == null:
		if not _warned.has(sound_name):
			_warned[sound_name] = true
			push_warning("Sfx : son inconnu « %s »" % sound_name)
		return null
	var vs: Array = variants.get(sound_name, [])
	if vs.size() > 1:
		st = vs[randi() % vs.size()]
	return st


func _pitch(sound_name: String) -> float:
	var pv: float = PITCH_VAR.get(sound_name, 0.06)
	return randf_range(1.0 - pv, 1.0 + pv) if pv > 0.0 else 1.0


func _free_player(pool: Array, start: int) -> Node:
	for k in pool.size():
		var c = pool[(start + k) % pool.size()]
		if not c.playing:
			return c
	return pool[start]


# --- Musique des menus --------------------------------------------------------------

## Morceaux de chaque mode : scripts/audio/music_list.gd. Dans les menus ils s'enchaînent ;
## dans un mode, un morceau est tiré au départ de la manche et tourne en boucle.
## Volume du bus Musique (dB), réglable : Sfx.set_music_db().
var music_db := -2.0
var _music: AudioStreamPlayer = null
## STORM CHALLENGE, pendant la manche.
const STORM_MUSIC_DB := -5.0
var _storm: AudioStreamPlayer = null
var _storm_gain := 0.0
var storm_music_force := false   # le fil menu peut l'allumer pendant l'intro du challenge
## Courses (Race) et mode Vitesse.
const RACE_MUSIC_DB := -6.0
var _race_mus: AudioStreamPlayer = null
var _race_gain := 0.0
## Modes Vague et Freestyle.
const WAVE_MUSIC_DB := -6.0
var _wave_mus: AudioStreamPlayer = null
var _wave_gain := 0.0
## TIDE BULL CHALLENGE : s'arrête à la fin de la manche.
const TIDE_MUSIC_DB := -6.0
var _tide_mus: AudioStreamPlayer = null
var _tide_gain := 0.0
## Radio en navigation : un morceau choisi remplace la musique du mode.
const Radio := preload("res://scripts/audio/radio.gd")
var radio: Radio = null
var _music_lp: AudioEffectLowPassFilter = null
var _music_cut := 20000.0
var _music_gain := 0.0
var _music_trim := 0.0   # correction de niveau du morceau en cours (dB)


func set_music_db(db: float) -> void:
	music_db = db
	var i := AudioServer.get_bus_index("Musique")
	if i != -1:
		AudioServer.set_bus_volume_db(i, db)


func _build_music() -> void:
	MusicList.warm()
	if AudioServer.get_bus_index("Musique") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Musique")
		AudioServer.set_bus_send(i, "Master")
		_music_lp = AudioEffectLowPassFilter.new()
		_music_lp.cutoff_hz = 20000.0
		_music_lp.resonance = 0.6
		AudioServer.add_bus_effect(i, _music_lp)
	else:
		var i := AudioServer.get_bus_index("Musique")
		for k in AudioServer.get_bus_effect_count(i):
			if AudioServer.get_bus_effect(i, k) is AudioEffectLowPassFilter:
				_music_lp = AudioServer.get_bus_effect(i, k)
	set_music_db(music_db)
	_music = AudioStreamPlayer.new()
	_music.name = "MusiqueMenu"
	_music.bus = "Musique"
	_music.volume_db = -80.0
	_music.finished.connect(_menu_next)   # fin du morceau : le suivant part aussitôt
	add_child(_music)
	SoundTune.attach(_music, "music_menu")
	_storm = _track_player("storm", "MusiqueStorm")
	_race_mus = _track_player("race", "MusiqueCourse")
	_wave_mus = _track_player("wave", "MusiqueVague")
	_tide_mus = _track_player("tide", "MusiqueTideBull")
	radio = Radio.new()
	add_child(radio)


## Tous les lecteurs du bus Musique : l'enregistrement vidéo les garde à vitesse normale (rec_music.gd).
func music_players() -> Array:
	return [_music, _storm, _race_mus, _wave_mus, _tide_mus] + radio.players()


func _menu_next() -> void:
	var tr := MusicList.next("menu", false)
	if tr.is_empty():
		return
	_music.stream = tr["stream"]
	_music_trim = tr["db"]
	_music.play(tr["start"])


func _track_player(mode: String, nm: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = nm
	p.bus = "Musique"
	p.volume_db = -80.0
	p.set_meta("mode", mode)
	add_child(p)
	SoundTune.attach(p, "music_" + mode)
	return p


## Fondu d'une musique de mode : renvoie le nouveau gain.
func _track_fade(p: AudioStreamPlayer, g: float, on: bool, base_db: float, dt: float) -> float:
	if p == null:
		return 0.0
	var tg := 1.0 if on else 0.0
	if on and not p.playing:
		var tr := MusicList.next(str(p.get_meta("mode")), true)
		if tr.is_empty():
			return 0.0
		p.stream = tr["stream"]
		p.play(tr["start"])
		g = maxf(g, 0.6)
	g = move_toward(g, tg, dt / (0.5 if tg > g else 2.5))
	p.volume_db = base_db + linear_to_db(maxf(g, 0.0001))
	if g <= 0.001 and p.playing and not on:
		p.stop()
	return g


## Passe-bas des bus Ambiance (vent compris) et Effets pendant la cinématique de fin de course
## (race_victory.gd) : créé à la première fin de course, désactivé le reste du temps.
const GAME_LP_HZ := 850.0
var _game_lp: Array = []           # AudioEffectLowPassFilter, un par bus
var _game_cut := 20000.0

func _game_lp_update(on: bool, rdt: float) -> void:
	if _game_lp.is_empty():
		if not on:
			return
		for bn in ["Ambiance", "Effets"]:
			var bi := AudioServer.get_bus_index(bn)
			if bi == -1:
				continue
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 20000.0
			lp.resonance = 0.55
			AudioServer.add_bus_effect(bi, lp)
			_game_lp.append(lp)
		_game_cut = 20000.0
	_game_cut = exp(lerpf(log(_game_cut), log(GAME_LP_HZ if on else 20000.0), clampf(rdt * (1.8 if on else 3.0), 0.0, 1.0)))
	var enabled := on or _game_cut < 18000.0
	for bn in ["Ambiance", "Effets"]:
		var bi := AudioServer.get_bus_index(bn)
		if bi == -1:
			continue
		for k in AudioServer.get_bus_effect_count(bi):
			var fx := AudioServer.get_bus_effect(bi, k)
			if fx in _game_lp:
				(fx as AudioEffectLowPassFilter).cutoff_hz = _game_cut
				if AudioServer.is_bus_effect_enabled(bi, k) != enabled:
					AudioServer.set_bus_effect_enabled(bi, k, enabled)


## Son plus ferme en tempete : passe-bas sur Ambiance (vent compris) et Effets, d'autant plus
## bas que gale monte (20 kHz -> 3,2 kHz / 5,2 kHz). Indépendant du passe-bas de fin de course.
func _gale_lp_update(k: float, dt: float) -> void:
	_gale_cut = lerpf(_gale_cut, k, clampf(dt * 1.5, 0.0, 1.0))
	if _gale_lp.is_empty():
		if _gale_cut < 0.02:
			return
		for bn in ["Ambiance", "Effets"]:
			var bi := AudioServer.get_bus_index(bn)
			if bi == -1:
				continue
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 20000.0
			lp.resonance = 0.5
			AudioServer.add_bus_effect(bi, lp)
			_gale_lp.append(lp)
	var on := _gale_cut > 0.01
	for i in _gale_lp.size():
		var lp: AudioEffectLowPassFilter = _gale_lp[i]
		var lo := GALE_LP_HZ if i == 0 else GALE_FX_LP_HZ
		lp.cutoff_hz = exp(lerpf(log(20000.0), log(lo), clampf(_gale_cut, 0.0, 1.0)))
		var bi := AudioServer.get_bus_index("Ambiance" if i == 0 else "Effets")
		for e in AudioServer.get_bus_effect_count(bi):
			if AudioServer.get_bus_effect(bi, e) == lp and AudioServer.is_bus_effect_enabled(bi, e) != on:
				AudioServer.set_bus_effect_enabled(bi, e, on)


## Musique des menus : démarre sur le premier beat, passe-bas selon l'écran (ouverte sur
## l'accueil, étouffée dans les sous-menus, Matériel et la carte) ; coupée en jeu et en pause.
func _music_update(dt: float) -> void:
	_apply_mutes()
	if _music == null or not is_inside_tree():
		return
	var mode: String = str(main.get("mode")) if main != null else "menu"
	var paused: bool = bool(main.get("paused")) if main != null else false
	var fc = main.get("forecast") if main != null else null
	var map_open: bool = fc != null and fc.visible
	var cut := 20000.0
	var gain := 1.0
	var home := false
	if paused:
		cut = 6000.0   # menu pause (Échap) : la musique joue, un peu feutrée
	elif map_open:
		cut = 1500.0
	elif mode == "setup":
		cut = 2200.0
	elif mode == "menu":
		var mn = main.get("menu") if main != null else null
		var pg: int = int(mn.get("_page")) if mn != null and mn.get("_page") != null else 1
		cut = 20000.0 if pg <= 1 else 6000.0
		home = pg <= 1
	else:
		gain = 0.0
	# fin de course (scripts/game/race_victory.gd) : la musique de l'accueil part sur son premier
	# temps et accompagne la cinématique au ralenti, puis enchaîne sur le menu sans coupure
	var vic = main.get("victory") if main != null else null
	var vic_on: bool = vic != null and is_instance_valid(vic) and bool(vic.get("cam_on"))
	if vic_on:
		gain = 1.0
		if not paused:
			cut = 20000.0
	# et les sons du jeu (mer, vent, planche) passent sous un passe-bas : la musique reste claire
	_game_lp_update(vic_on and not paused, dt / maxf(Engine.time_scale, 0.05))
	# STORM CHALLENGE : sa musique remplace celle des menus pendant la manche (pause comprise)
	var ch = main.get("challenge") if main != null else null
	var storm_on := storm_music_force or (ch != null and is_instance_valid(ch)
		and bool(ch.get("active")) and not bool(ch.get("done")))
	# Course (jusqu'à l'arrivée) et mode Vitesse : musique des courses
	var rc = main.get("race") if main != null else null
	var dc = main.get("disc") if main != null else null
	var race_on := (rc != null and is_instance_valid(rc) and bool(rc.get("active"))
		and str(rc.get("phase")) != "finished") \
		or (dc != null and is_instance_valid(dc) and str(dc.get("id")) == "speed")
	race_on = race_on and not storm_on
	var did: String = str(dc.get("id")) if dc != null and is_instance_valid(dc) else ""
	var wave_on := (did == "wave" or did == "freestyle") and not storm_on and not race_on
	# Tide Bull : jusqu'à la fin de la manche
	var tb = dc.get("tidebull") if did == "tidebull" else null
	var tide_on := tb != null and is_instance_valid(tb) and not bool(tb.get("done")) \
		and not storm_on and not race_on
	# radio : un morceau choisi prend la place de la musique du mode, « off » la coupe
	# (menus et cinématique de victoire gardent leur musique)
	var sailing := mode != "menu" and mode != "setup" and not vic_on
	var radio_on := sailing and Radio.tuned()
	if sailing and not Radio.auto():
		storm_on = false
		race_on = false
		wave_on = false
		tide_on = false
	if storm_on or race_on or wave_on or tide_on or radio_on:
		gain = 0.0
	radio.update(radio_on, dt)
	_storm_gain = _track_fade(_storm, _storm_gain, storm_on, STORM_MUSIC_DB, dt)
	_race_gain = _track_fade(_race_mus, _race_gain, race_on, RACE_MUSIC_DB, dt)
	_wave_gain = _track_fade(_wave_mus, _wave_gain, wave_on, WAVE_MUSIC_DB, dt)
	_tide_gain = _track_fade(_tide_mus, _tide_gain, tide_on, TIDE_MUSIC_DB, dt)
	# coupure lissée en échelle log ; fondu de sortie 2 s
	_music_cut = exp(lerpf(log(_music_cut), log(cut), clampf(dt * 2.5, 0.0, 1.0)))
	if _music_lp != null:
		_music_lp.cutoff_hz = _music_cut
	if gain > 0.0 and not _music.playing:
		# départ sur le beat, presque sans fondu pour garder l'attaque ; si l'écran de
		# chargement joue déjà la musique, on la reprend au même endroit, sans coupure
		var lp: AudioStreamPlayer = LoadingScreen.take_music()
		if lp != null:
			_music.stream = lp.stream
			_music_trim = lp.get_meta("trim", 0.0)
			_music.play(lp.get_playback_position())
			_music_gain = 1.0
			lp.queue_free()
		else:
			_menu_next()
			_music_gain = maxf(_music_gain, 0.85)
	_music_gain = move_toward(_music_gain, gain, dt / (0.3 if gain > _music_gain else 2.0))
	_home_k = move_toward(_home_k, 1.0 if home else 0.0, dt / 1.2)
	_music.volume_db = _music_trim + linear_to_db(maxf(_music_gain, 0.0001))
	# la musique domine : l'ambiance (mer, vent) passe loin derrière dans les menus
	var ai := AudioServer.get_bus_index("Ambiance")
	if ai != -1:
		_duck = move_toward(_duck, 0.0, DUCK_RECOVER_DB_S * dt)
		_amb_in = move_toward(_amb_in, 0.0 if _amb_hold else 1.0, dt / AMB_FADE_S)
		AudioServer.set_bus_volume_db(ai, lerpf(AMB_HOLD_DB, 0.0, _amb_in) + AMB_BUS_DB + MENU_DUCK_DB * _music_gain * lerpf(1.0, HOME_DUCK_KEEP, _home_k) - 3.0 * maxf(maxf(maxf(_storm_gain, _race_gain), maxf(_wave_gain, _tide_gain)), radio.gain) + _duck)
	if _music_gain <= 0.001 and _music.playing and gain == 0.0:
		_music.stop()


# --- Réactions à l'état du planchiste ------------------------------------------

## Sons déduits des changements d'état (sans toucher à windsurfer.gd) : appel du saut,
## sortie de l'eau, voile qui passe de bord (empannage, virement).
func _watch_player(pl, speed: float, app: float) -> void:
	var st: int = pl.state
	var sd: float = pl.side
	var dt := get_process_delta_time()
	_breath_cd -= dt
	_success_cd -= dt
	_air_t = _air_t + dt if st == Windsurfer.S.AIR else _air_t
	if _state_prev >= 0 and st != _state_prev:
		if st == Windsurfer.S.AIR:
			_air_t = 0.0
			play("takeoff", -6.0 + 5.0 * clampf(speed / 12.0, 0.0, 1.0))
		elif _state_prev == Windsurfer.S.AIR and st != Windsurfer.S.FALL and _air_t > 1.1:
			breath(false, 0.35, -2.0)   # réception d'un gros saut
		elif st == Windsurfer.S.FALL:
			breath(true, 1.1)           # grosse chute, catapulte : on reprend son souffle en remontant
		elif st == Windsurfer.S.WATERSTART and _state_prev == Windsurfer.S.WATER:
			play("waterstart", -3.0)
			breath(false, 0.2, -3.0)    # effort du waterstart
		elif st == Windsurfer.S.SAILING and _state_prev == Windsurfer.S.WATERSTART:
			play("splash_small", -8.0)
	if _side_prev != 0.0 and signf(sd) != signf(_side_prev):
		# la voile change de bord : claque (plus fort à l'empannage, vent apparent)
		var jibe := st == Windsurfer.S.JIBE or _state_prev == Windsurfer.S.JIBE
		play("sail_flap", (-2.0 if jibe else -7.0) + 3.0 * clampf(app / 10.0, 0.0, 1.0))
	_state_prev = st
	_side_prev = sd
	_ratchet(pl)


## Tension dans l'écoute : quand on borde sous charge, la toile se gonfle (« wumpf » grave),
## le wishbone et l'écoute grincent sous l'effort, et la chute siffle quand la voile tire fort.
## Pas de clic mécanique. La manette vibre légèrement pendant qu'on borde ou qu'on choque.
func _ratchet(pl) -> void:
	var sh: float = pl.sheet
	var dt := maxf(get_process_delta_time(), 0.001)
	_load_cd -= dt
	_creak_cd -= dt
	var f := clampf(float(pl.force_ratio), 0.0, 1.5)
	if _sheet_prev < 0.0 or pl.state != Windsurfer.S.SAILING:
		_sheet_prev = sh
		_sheet_acc = 0.0
		_sheet_rate = 0.0
		return
	var dsh := sh - _sheet_prev
	_sheet_prev = sh
	_sheet_rate = lerpf(_sheet_rate, dsh / dt, clampf(dt * 10.0, 0.0, 1.0))
	_sheet_acc += absf(dsh)
	# la toile se charge : un « wumpf » quand on borde franchement
	if _sheet_rate > 0.22 and f > 0.25 and _load_cd <= 0.0:
		var k := clampf(f, 0.0, 1.2) * clampf(_sheet_rate / 0.8, 0.4, 1.2)
		play_at("sail_load", _rig_pos(pl), -14.0 + 10.0 * clampf(k, 0.0, 1.0))
		_load_cd = randf_range(0.9, 1.4)
	# grincement du wishbone et de l'écoute : quand l'écoute bouge sous charge, et parfois
	# tout seul quand la voile tire fort
	var moved := _sheet_acc > 0.1 and f > 0.35
	var held := f > 0.85 and randf() < dt * 0.22
	if CREAK_ON and (moved or held) and _creak_cd <= 0.0:
		play_at("rig_creak", _rig_pos(pl), -18.0 + 9.0 * clampf(f, 0.0, 1.2) - (4.0 if held else 0.0))
		_creak_cd = randf_range(0.8, 1.8)
		_sheet_acc = 0.0


func _rig_pos(pl) -> Vector3:
	return (pl.pos as Vector3) + Vector3(0.0, 1.6, 0.0)


# --- Spatialisation des couches -------------------------------------------------

## Vent : la couche principale vient du côté d'où souffle le vent apparent, à 6 m de la
## caméra ; la couche « sous le vent » part de l'autre côté, décalée vers l'arrière.
func _place_wind(pl, _dt: float) -> void:
	var from := Vector3(0.0, 0.0, -1.0)
	if pl != null:
		var aw: Vector3 = pl.app_wind
		aw.y = 0.0
		if aw.length() > 0.3:
			from = -aw.normalized()
	var side := from.cross(Vector3.UP)
	var p = _amb.get("wind_loop")
	if p is AudioStreamPlayer3D:
		p.position = _cam + from * 6.0 + side * 1.5 + Vector3.UP
	var lee = _amb.get("wind_lee")
	if lee is AudioStreamPlayer3D:
		lee.position = _cam - from * 5.0 - side * 3.0


## Longues vagues lourdes (remi 26 déc.) : une à la fois. Elle arrive du côté du vent, passe sur le flanc et s'éloigne sous
## le vent ; plus on va vite, plus on en croise.
var _swell_ph := 0.0
var _swell_side := 1.0
var _swell_amp := 1.0

func _swell(pl, offshore: float, seaf: float, dt: float) -> void:
	var v: float = (pl.vh as Vector3).length() if pl != null else 0.0
	_swell_ph += dt * (0.09 + v * 0.0117)
	if _swell_ph > 1.0:
		_swell_ph = 0.0
		_swell_side = -1.0 if randf() < 0.5 else 1.0
		_swell_amp = randf_range(0.45, 1.2)
	var crest := pow(sin(PI * _swell_ph), 2.0)
	_amb_set("swell_loop", (0.3 + 0.75 * crest * _swell_amp) * (0.55 + 0.45 * offshore) * seaf, 1.0, dt, 1.0, 1.5)
	var p = _amb.get("swell_loop")
	if p is AudioStreamPlayer3D:
		var from := Vector3(0.0, 0.0, -1.0)
		if pl != null and (pl.true_wind as Vector3).length() > 0.3:
			from = -(pl.true_wind as Vector3).normalized()
		var dir := from.rotated(Vector3.UP, _swell_side * PI * (0.1 + 0.8 * _swell_ph))
		p.position = _cam + dir * 8.0


## Déferlantes : dans la zone de vagues de bord, des vagues cassent autour du joueur
## (devant lui vers la côte, à gauche, à droite), plus souvent quand la zone est forte.
func _surf_breaks(_terrain, ppos: Vector3, co: Vector3, dt: float) -> void:
	var band := co.z
	var waves = main.get("waves") if main != null else null
	var surf := 1.0
	if waves != null:
		if not waves.shore_on:
			return
		surf = clampf(float(waves.surf), 0.3, 2.5)
	_surf_next -= dt * band * surf * (1.0 + 0.6 * gale)
	if band < 0.12 or _surf_next > 0.0:
		return
	_surf_next = randf_range(2.5, 6.5)
	# la côte est vers +Z (distance à la côte < 0 en mer)
	var to_land := Vector3(0.0, 0.0, 1.0)
	var lat := to_land.cross(Vector3.UP)
	var at := ppos + to_land * randf_range(-15.0, 70.0) + lat * randf_range(-70.0, 70.0)
	at.y = 0.5
	play_at("wave_break", at, -3.0 + 4.0 * clampf(band, 0.0, 1.0) + 3.5 * gale)


## Accueil : une vague déferle de temps en temps à 10-45 m devant la plage (côté mer, -Z),
## en douceur, pour que le ressac vive sous la musique.
func _home_breaks(spos: Vector3, dt: float) -> void:
	var waves = main.get("waves") if main != null else null
	if waves != null and not waves.shore_on:
		return
	_surf_next -= dt
	if _surf_next > 0.0:
		return
	_surf_next = randf_range(3.0, 7.0)
	var at := spos + Vector3(randf_range(-40.0, 40.0), 0.0, -randf_range(10.0, 45.0))
	at.y = 0.5
	play_at("wave_break", at, -7.0)


# --- Lecteurs -----------------------------------------------------------------

func _ensure_bus(bus_name: String) -> void:
	var have := AudioServer.get_bus_index(bus_name)
	if have != -1:
		if bus_name == "Vent":
			for k in AudioServer.get_bus_effect_count(have):
				if AudioServer.get_bus_effect(have, k) is AudioEffectLowPassFilter:
					_wind_lp = AudioServer.get_bus_effect(have, k)
				elif AudioServer.get_bus_effect(have, k) is AudioEffectDistortion:
					_wind_clip = AudioServer.get_bus_effect(have, k)
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, "Ambiance" if bus_name == "Vent" else "Master")
	if bus_name == "Vent":
		# le vent s'éclaircit avec la vitesse (coupure pilotée dans update)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = WIND_LP_MIN
		lp.resonance = 0.5
		AudioServer.add_bus_effect(i, lp)
		_wind_lp = lp
		# le micro qui sature : écrêtage dur, puis coupe-bas
		_wind_clip = AudioEffectDistortion.new()
		_wind_clip.mode = AudioEffectDistortion.MODE_CLIP
		_wind_clip.drive = 0.0
		_wind_clip.keep_hf_hz = 20000.0
		_wind_clip.pre_gain = 0.0
		_wind_clip.post_gain = -40.0
		AudioServer.add_bus_effect(i, _wind_clip)
		var hp := AudioEffectHighPassFilter.new()
		hp.cutoff_hz = WIND_HP
		hp.resonance = 0.5
		AudioServer.add_bus_effect(i, hp)
		return
	if bus_name == "Ambiance":
		AudioServer.set_bus_volume_db(i, AMB_BUS_DB)


## Chaîne de mastering sur Master (posée une seule fois, seulement si Master est vide) :
## coupe-bas 30 Hz, un peu d'air vers 10 kHz, compresseur doux 2:1, limiteur à -1 dB.
func _master_chain() -> void:
	if AudioServer.get_bus_effect_count(0) > 0:
		return
	var hp := AudioEffectHighPassFilter.new()
	hp.cutoff_hz = 30.0
	hp.resonance = 0.5
	AudioServer.add_bus_effect(0, hp)
	var air := AudioEffectHighShelfFilter.new()
	air.cutoff_hz = 10000.0
	air.gain = 1.3
	AudioServer.add_bus_effect(0, air)
	var comp := AudioEffectCompressor.new()
	comp.threshold = -14.0
	comp.ratio = 2.0
	comp.attack_us = 15000.0
	comp.release_ms = 220.0
	comp.gain = 1.0
	AudioServer.add_bus_effect(0, comp)
	var lim := AudioEffectHardLimiter.new()
	lim.pre_gain_db = MASTER_PRE_DB
	lim.ceiling_db = -1.0
	lim.release = 0.12
	AudioServer.add_bus_effect(0, lim)


func _amb2d(n: String, src: String) -> void:
	if not streams.has(src):
		return
	var p := AudioStreamPlayer.new()
	p.name = "Amb_" + n
	p.stream = streams[src]
	p.bus = "Ambiance"
	p.volume_db = -80.0
	add_child(p)
	if SoundTune.SOUNDS.has(n):
		SoundTune.attach(p, n)
	_amb[n] = p
	_amb_gain[n] = 0.0


## Couches qui sortent de la planche : suivent sa position, s'éloignent avec la caméra.
const BOARD_LOOPS := ["gurgle_loop", "planing_loop", "planing_clear_loop",
	"sail_flutter_loop", "board_whistle_loop", "swim_loop", "leech_loop", "rig_howl_loop"]

func _amb_board(n: String) -> void:
	if not streams.has(n):
		return
	var p := AudioStreamPlayer3D.new()
	p.name = "Board3D_" + n
	p.stream = streams[n]
	p.bus = "Ambiance"
	p.unit_size = 6.0
	# à moins de 2 m, Godot plafonne le volume à max_db (3 dB par défaut) : au-delà, un son ne varie plus du tout
	if n in ["planing_loop", "planing_clear_loop"]:
		p.max_db = 6.0
	p.max_distance = 600.0
	p.panning_strength = 0.9
	p.attenuation_filter_cutoff_hz = 6000.0
	p.volume_db = -80.0
	add_child(p)
	if SoundTune.SOUNDS.has(n):
		SoundTune.attach(p, n)
	elif n == "planing_clear_loop":
		SoundTune.attach(p, "planing_loop")   # même réglage que l'eau dont elle vient
	_amb[n] = p
	_amb_gain[n] = 0.0


## Couche 3D sans atténuation : seule la direction compte (panoramique stéréo).
func _amb3d(n: String, src: String, bus := "Vent") -> void:
	if not streams.has(src):
		return
	var p := AudioStreamPlayer3D.new()
	p.name = "Amb3D_" + n
	p.stream = streams[src]
	p.bus = bus
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.panning_strength = 0.8
	p.volume_db = -80.0
	add_child(p)
	if SoundTune.SOUNDS.has(n):
		SoundTune.attach(p, n)
	_amb[n] = p
	_amb_gain[n] = 0.0


func _build_players() -> void:
	_amb3d("wind_loop", "wind_loop")
	_amb3d("wind_lee", "wind_loop")
	_amb3d("swell_loop", "swell_loop", "Ambiance")
	for n in ["storm_loop", "storm_surge_loop", "surf_zone_loop", "sea_rumble_loop"]:
		_amb2d(n, n)
	# remi 20 déc. : tout ce qui vient de la planche est localisé sur elle (distance + panoramique)
	for n in BOARD_LOOPS:
		_amb_board(n)

	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "Fx%d" % i
		p.bus = "Effets"
		add_child(p)
		_pool.append(p)
	for i in POOL3D_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.name = "Fx3D%d" % i
		p.bus = "Effets"
		p.unit_size = 10.0
		p.max_distance = 600.0
		p.panning_strength = 0.9
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_pool3d.append(p)

	var terrain = null
	if main != null:
		terrain = main.get("terrain")

	# Côte : plage, rochers ou côte sauvage selon l'endroit. Aileron : simulé, posé sous la planche.
	_shore = ShoreSound.new()
	_shore.name = "Cote"
	add_child(_shore)
	_fin = FinSound.new()
	_fin.name = "Aileron"
	_fin.gain_db = FIN_DB
	add_child(_fin)
	_foil = FoilSound.new()
	_foil.name = "Foil"
	_foil.gain_db = FOIL_DB
	add_child(_foil)

	# Goélands : falaise est et phare.
	if streams.has("gulls"):
		var spots: Array = []
		for x in [330.0, 380.0]:
			var z := -40.0
			if terrain != null and terrain.has_method("shore_z"):
				z = terrain.shore_z(x) - 30.0
			var y := 20.0
			if terrain != null and terrain.has_method("height"):
				y = maxf(terrain.height(x, z), 0.0) + 15.0
			spots.append(Vector3(x, y, z))
		spots.append(Vector3(430.0, 22.0, -720.0))
		spots.append(Vector3.ZERO)   # dernier : suit la côte au droit du joueur
		for i in spots.size():
			var p := AudioStreamPlayer3D.new()
			p.name = "Goelands%d" % i
			p.stream = streams["gulls"]
			p.bus = "Ambiance"
			p.unit_size = 35.0
			p.max_distance = 650.0
			p.position = spots[i]
			add_child(p)
			SoundTune.attach(p, "gulls")
			_gulls.append({"player": p, "next": randf_range(1.0, 10.0), "follow": i == spots.size() - 1})


## Lance les boucles à une position aléatoire (dès que le nœud est dans l'arbre).
func _start_loops() -> void:
	if not is_inside_tree():
		if not tree_entered.is_connected(_start_loops):
			tree_entered.connect(_start_loops, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
		return
	if _shore != null:
		_shore.start()
	for p in _amb.values():
		if not p.playing:
			p.play(randf() * _length(p.stream) * 0.9)


## pitch : fixe pour toutes les couches (remi 26 déc. : « tout se pitche, c'est horrible »). La vitesse, le vent et les
## rafales jouent sur le volume et les filtres, jamais sur la hauteur.
func _amb_set(n: String, target: float, pitch: float, dt: float, rate: float, up := 2.5) -> void:
	var p = _amb.get(n)
	if p == null:
		return
	var g: float = _amb_gain[n]
	g = move_toward(g, target, rate * dt) if target < g else move_toward(g, target, up * dt)
	_amb_gain[n] = g
	p.volume_db = _amb_base.get(n, 0.0) + linear_to_db(maxf(g, 0.0001))
	p.pitch_scale = lerpf(p.pitch_scale, pitch, clampf(dt * 3.0, 0.0, 1.0))


func _length(st: AudioStream) -> float:
	return maxf(st.get_length(), 0.01)


# --- Chargement / génération ------------------------------------------------------

func generate_all() -> void:
	var t0 := Time.get_ticks_usec()
	_gen_names.clear()
	for n in LOOPS + ONESHOTS:
		var loop: bool = n in LOOPS
		var f := _load_file(n, loop)
		if f != null:
			streams[n] = f
			var vs: Array = [f]
			for k in range(1, MAX_VARIANTS + 1):
				var v := _load_file("%s_%d" % [n, k], loop)
				if v != null:
					vs.append(v)
			if vs.size() > 1:
				variants[n] = vs
		elif not n in FILE_ONLY:
			_gen_names.append(n)
			for v in range(1, VARIANTS.get(n, 1)):
				_gen_names.append("%s#%d" % [n, v])
	if use_threads and _gen_names.size() > 1:
		var id := WorkerThreadPool.add_group_task(_gen_task, _gen_names.size(), -1, true, "Sfx")
		WorkerThreadPool.wait_for_group_task_completion(id)
	else:
		for i in _gen_names.size():
			_gen_task(i)
	gen_ms = (Time.get_ticks_usec() - t0) / 1000.0


## Charge res://assets/sounds/<n>.ogg|.wav|.mp3 : ressource importée par Godot si elle
## existe (jeu exporté), sinon lecture directe du fichier.
func _load_file(n: String, loop: bool) -> AudioStream:
	for ext in ["ogg", "wav", "mp3"]:
		var path: String = SOUND_DIR + n + "." + ext
		var st: AudioStream = null
		if ResourceLoader.exists(path):
			st = load(path) as AudioStream
		elif FileAccess.file_exists(path):
			var g := ProjectSettings.globalize_path(path)
			match ext:
				"ogg": st = AudioStreamOggVorbis.load_from_file(g)
				"wav": st = AudioStreamWAV.load_from_file(g)
				"mp3": st = AudioStreamMP3.load_from_file(g)
		if st == null:
			continue
		if st is AudioStreamOggVorbis or st is AudioStreamMP3:
			st.loop = loop
		elif st is AudioStreamWAV:
			var w := st as AudioStreamWAV
			if loop:
				w.loop_mode = AudioStreamWAV.LOOP_FORWARD
				w.loop_begin = 0
				w.loop_end = int(w.get_length() * w.mix_rate)
			else:
				w.loop_mode = AudioStreamWAV.LOOP_DISABLED
		return st
	return null


func _gen_task(i: int) -> void:
	var full: String = _gen_names[i]
	var n := full.get_slice("#", 0)
	var r := RandomNumberGenerator.new()
	r.seed = hash(full)
	var st: AudioStreamWAV
	match n:
		"water_slow_loop": st = _gen_water(r)
		"board_whistle_loop": st = _gen_whistle(r)
		"sail_flap": st = _gen_flap(r)
		"splash_small":
			var b := _alloc(0.45)
			_add_splash(b, r, 0.0, 0.45, 0.07, 95.0, 0.6, 10, 1.0)
			st = _finish(b, 0, 0.85)
		"splash_big":
			var b := _alloc(1.35)
			_add_body_splash(b, r, 0.0, 1.0)
			st = _finish(b, 0, 0.9)
		"wave_break": st = _gen_wave_break(r)
		"horn": st = _gen_horn()
		"beep": st = _gen_beep()
		"ratchet": st = _gen_ratchet(r)
		"sail_load": st = _gen_sail_load(r)
		"rig_creak": st = _gen_creak(r)
		"leech_loop": st = _gen_leech(r)
		"rig_howl_loop": st = _gen_rig_howl(r)
		"sea_rumble_loop": st = _gen_sea_rumble(r)
		"gust_whoosh":
			var b := _alloc(2.4)
			_add_whoosh(b, r, 0.0, 2.4, 160.0, 800.0, 240.0, 1.0)
			_add_whoosh(b, r, 0.15, 2.2, 320.0, 1300.0, 420.0, 0.5)
			var wa := _lpa(1800.0)
			var w1 := 0.0
			var w2 := 0.0
			for k in b.size():
				w1 += wa * (b[k] - w1)
				w2 += wa * (w1 - w2)
				b[k] = w2
			st = _finish(b, 0, 0.8)
		"flip": st = _gen_flip(r)
		"planing_on":
			# déjaugeage : souffle qui monte puis chuintement d'eau qui file sous la carène
			var b := _alloc(1.3)
			_add_whoosh(b, r, 0.0, 1.0, 250.0, 1600.0, 900.0, 0.55)
			_add_whoosh(b, r, 0.25, 1.3, 2200.0, 3800.0, 2600.0, 0.25)
			st = _finish(b, 0, 0.8)
	if st != null:
		_mutex.lock()
		if full == n:
			streams[n] = st
		if VARIANTS.has(n):
			if not variants.has(n):
				variants[n] = []
			variants[n].append(st)
		_mutex.unlock()


# --- Outils DSP -----------------------------------------------------------------------

func _alloc(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	b.fill(0.0)
	return b


## Coefficient d'un filtre passe-bas à un pôle de fréquence de coupure fc.
static func _lpa(fc: float) -> float:
	return 1.0 - exp(-TAU * fc / RATE)


## Coefficient de décroissance exponentielle de constante de temps tau (s).
static func _dec(tau: float) -> float:
	return exp(-1.0 / (tau * RATE))


## Fondu enchaîné de bouclage (xf échantillons en trop à la fin), normalisation, 16 bits.
func _finish(b: PackedFloat32Array, xf: int, peak: float) -> AudioStreamWAV:
	var n := b.size()
	if xf > 0:
		n -= xf
		for i in xf:
			var t := float(i) / xf * PI * 0.5
			b[i] = b[i] * sin(t) + b[n + i] * cos(t)
	var mx := 0.0001
	for i in n:
		var v := absf(b[i])
		if v > mx:
			mx = v
	var g := peak / mx * 32767.0
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(b[i] * g))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if xf > 0:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w


## Claquements de toile : impulsions de bruit à décroissance rapide.
func _add_cracks(b: PackedFloat32Array, r: RandomNumberGenerator, times: PackedFloat32Array,
		amps: PackedFloat32Array, tau: float, gain: float) -> void:
	var n := b.size()
	var dec := _dec(tau)
	var a_hi := _lpa(2600.0)
	var a_lo := _lpa(260.0)
	var a_att := _lpa(400.0)
	var hi := 0.0
	var lo := 0.0
	var es := 0.0
	var ea := 0.0
	var k := 0
	var next := int(times[0] * RATE) if times.size() > 0 else n
	var start := next
	for i in range(start, n):
		if i >= next:
			es += amps[k]
			k += 1
			next = int(times[k] * RATE) if k < times.size() else n + 1
		es *= dec
		ea += a_att * (es - ea)
		if k >= times.size() and es < 0.0003 and ea < 0.0003:
			break
		var x := r.randf() * 2.0 - 1.0
		hi += a_hi * (x - hi)
		lo += a_lo * (x - lo)
		b[i] += gain * ea * ((hi - lo) * 1.6 + lo * 2.5)


## Éclaboussure : impact grave, gerbe de bruit qui s'assombrit, gouttelettes.
func _add_splash(b: PackedFloat32Array, r: RandomNumberGenerator, offset: float, dur: float,
		tau: float, thump_f: float, thump_amp: float, drops: int, gain: float) -> void:
	var n0 := int(offset * RATE)
	var n := mini(int(dur * RATE), b.size() - n0)
	var dec := _dec(tau)
	var dec2 := _dec(tau * 3.5)
	var dec_th := _dec(tau * 0.45)
	var a_hi := _lpa(5000.0)
	var a_lo := _lpa(550.0)
	var a_body := _lpa(180.0)
	var dec_drop := _dec(0.007)
	# Gouttelettes : instants triés, plus denses au début.
	var dt_ := PackedFloat32Array()
	for k in drops:
		var u := r.randf()
		dt_.append((0.05 + 0.85 * u * u) * dur)
	dt_.sort()
	var dk := 0
	var dnext := int(dt_[0] * RATE) if drops > 0 else n + 1
	var dph := 0.0
	var dw := 0.0
	var de := 0.0
	var e := 1.0
	var e2 := 0.15
	var eth := 1.0
	var ea := 0.0
	var ph := 0.0
	var thw := TAU * thump_f / RATE
	var l := 0.0
	var body := 0.0
	var a := a_hi
	var nn := float(n)
	for i in n:
		if (i & 63) == 0:
			a = lerpf(a_hi, a_lo, minf(1.0, i / (nn * 0.55)))
		if i >= dnext:
			var age := float(i) / nn
			de = (0.12 + 0.25 * r.randf()) * (1.0 - 0.7 * age)
			dw = TAU * r.randf_range(1100.0, 3400.0) / RATE
			dk += 1
			dnext = int(dt_[dk] * RATE) if dk < drops else n + 1
		var x := r.randf() * 2.0 - 1.0
		l += a * (x - l)
		body += a_body * (x - body)
		e *= dec
		e2 *= dec2
		eth *= dec_th
		ea += 0.03 * (1.0 - ea)
		ph += thw * (1.0 - 0.25 * (1.0 - eth))
		var s := (l * 1.8 + body * 3.0) * (e + e2) * ea + sin(ph) * eth * ea * thump_amp * 0.35
		if de > 0.002:
			dph += dw
			dw *= 1.00025
			de *= dec_drop
			s += sin(dph) * de
		b[n0 + i] += s * gain


## Balayage de bruit résonant (souffle de la voile qui passe).
func _add_whoosh(b: PackedFloat32Array, r: RandomNumberGenerator, t0: float, t1: float,
		f0: float, f1: float, f2: float, gain: float) -> void:
	var i0 := int(t0 * RATE)
	var i1 := mini(int(t1 * RATE), b.size())
	var span := float(i1 - i0)
	var low := 0.0
	var band := 0.0
	var f := 0.1
	var env := 0.0
	var q := 0.6
	for i in range(i0, i1):
		if ((i - i0) & 31) == 0:
			var u := (i - i0) / span
			var fc := lerpf(f0, f1, u * 2.0) if u < 0.5 else lerpf(f1, f2, u * 2.0 - 1.0)
			f = 2.0 * sin(PI * fc / RATE)
			env = sin(PI * u)
			env *= env
		var x := r.randf() * 2.0 - 1.0
		low += f * band
		var high := x - low - q * band
		band += f * high
		b[i] += band * env * gain


# --- Générateurs -------------------------------------------------------------------------

## Hurlement du vent dans le greement (tempete) : bruit passe dans trois bandes larges
## (520, 780, 1180 Hz, Q ~3 : pas de note pure, c'est un « fffouuu » rauque), dont les centres
## ondulent lentement (periodes entieres de la boucle) et dont chaque voix a sa propre enveloppe
## aleatoire. Boucle de 7 s. Remplace par rig_howl_loop.ogg si remi fournit une vraie prise.
func _gen_rig_howl(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 7.0
	var xf := int(0.6 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	var base := [520.0, 780.0, 1180.0]
	var gain := [1.0, 0.7, 0.4]
	var per := [1.0, 2.0, 3.0]
	var ph := [r.randf() * TAU, r.randf() * TAU, r.randf() * TAU]
	var low := [0.0, 0.0, 0.0]
	var band := [0.0, 0.0, 0.0]
	var env := [0.5, 0.5, 0.5]
	var tgt := [0.5, 0.5, 0.5]
	var next := [0, 0, 0]
	var a_env := _lpa(3.0)
	var q := 0.33
	var f := [0.1, 0.1, 0.1]
	var a_lp := _lpa(1500.0)
	var y1 := 0.0
	var y2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := r.randf() * 2.0 - 1.0
		var s := 0.0
		for v in 3:
			if (i & 15) == 0:
				var fc: float = base[v] * (1.0 + 0.16 * sin(TAU * t / dur * per[v] + ph[v]) + 0.07 * sin(TAU * t / dur * per[v] * 3.0 + ph[v] * 2.0))
				f[v] = 2.0 * sin(PI * fc / RATE)
			if i >= next[v]:
				next[v] = i + int(RATE * r.randf_range(0.4, 1.4))
				tgt[v] = r.randf_range(0.1, 1.0)
			env[v] += a_env * (tgt[v] - env[v])
			low[v] += f[v] * band[v]
			var high: float = x - low[v] - q * band[v]
			band[v] += f[v] * high
			s += band[v] * gain[v] * env[v]
		# deux poles a 1,5 kHz : un hurlement rauque, pas de souffle clair
		y1 += a_lp * (s - y1)
		y2 += a_lp * (y1 - y2)
		b[i] = y2
	return _finish(b, xf, 0.75)


## Grondement grave de la mer (houle qui pousse, 40-250 Hz) : bruit tres filtre, gonfle
## par une houle lente (periodes entieres), un peu de medium-grave pour passer sur de petits
## haut-parleurs. Boucle de 9 s.
func _gen_sea_rumble(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 9.0
	var xf := int(1.0 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	var a1 := _lpa(80.0)
	var a2 := _lpa(80.0)
	var a3 := _lpa(240.0)
	var ahp := _lpa(25.0)
	var l1 := 0.0
	var l2 := 0.0
	var l3 := 0.0
	var hp := 0.0
	var p1 := r.randf() * TAU
	var p2 := r.randf() * TAU
	for i in n:
		var t := float(i) / RATE
		var x := r.randf() * 2.0 - 1.0
		l1 += a1 * (x - l1)
		l2 += a1 * (l1 - l2)
		l3 += a3 * (x - l3)
		hp += ahp * (l2 - hp)
		var swell := 0.55 + 0.3 * sin(TAU * t / dur + p1) + 0.15 * sin(TAU * t / dur * 3.0 + p2)
		b[i] = ((l2 - hp) * 5.0 + (l3 - l1) * 0.5) * swell
	return _finish(b, xf, 0.8)


func _gen_water(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 4.0
	var xf := int(0.4 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	# Instants des petites claques de l'eau sur la coque.
	var ev := PackedInt32Array()
	var t := 0.08
	while t < dur + 0.4:
		ev.append(int(t * RATE))
		t += r.randf_range(0.28, 0.75)
	var k := 0
	var next := ev[0]
	var dec_s := _dec(0.09)
	var dec_b := _dec(0.045)
	var a_att := _lpa(60.0)
	var a_n := _lpa(750.0)
	var a_r := _lpa(120.0)
	var es := 0.0
	var ea := 0.0
	var eb := 0.0
	var ln := 0.0
	var lr := 0.0
	var ph := 0.0
	var fw := 0.03
	var low := 0.0
	var band := 0.0
	var f := 2.0 * sin(PI * 1500.0 / RATE)
	var gm := 0.5
	var gt := 0.5
	for i in n:
		if i >= next:
			var amp := r.randf_range(0.35, 1.0)
			es += amp
			eb += amp * r.randf_range(0.3, 1.0)
			fw = TAU * r.randf_range(110.0, 190.0) / RATE
			k += 1
			next = ev[k] if k < ev.size() else n + 1
		if (i & 255) == 0:
			gt = r.randf_range(0.1, 1.0)
		gm += 0.002 * (gt - gm)
		es *= dec_s
		ea += a_att * (es - ea)
		eb *= dec_b
		ph += fw
		fw *= 0.99996
		var x := r.randf() * 2.0 - 1.0
		ln += a_n * (x - ln)
		lr += a_r * (x - lr)
		low += f * band
		var high := x - low - 0.35 * band
		band += f * high
		b[i] = ln * ea * 1.6 + sin(ph) * eb * 0.22 + band * gm * 0.06 + lr * 0.6
	return _finish(b, xf, 0.75)


## Sifflement de planche : son tonal (≈ 1,05 kHz et ses harmoniques impaires) qui vibre
## un peu, mêlé d'une bande de bruit étroite, avec des « chants » qui enflent et retombent.
func _gen_whistle(r: RandomNumberGenerator) -> AudioStreamWAV:
	# chant d'aileron façon foil : note pure qui ondule (deux sinus à 1,5 Hz d'écart), une
	# octave très discrète, et un souffle étroit centré sur la note ; boucle de 4 s sans couture
	var dur := 4.0
	var xf := int(0.5 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	var w := TAU / dur
	var f0 := 820.0
	var ph1 := 0.0
	var ph2 := 0.0
	var ph3 := 0.0
	var low := 0.0
	var band := 0.0
	var fq := 2.0 * sin(PI * f0 / RATE)
	var q := 0.015
	var p1 := r.randf() * TAU
	var p2 := r.randf() * TAU
	for i in n:
		var t := float(i) / RATE
		var drift := 1.0 + 0.004 * sin(w * t + p1) + 0.002 * sin(w * 3.0 * t + p2)
		ph1 += TAU * f0 * drift / RATE
		ph2 += TAU * (f0 + 1.5) * drift / RATE
		ph3 += TAU * f0 * 2.003 * drift / RATE
		var tone := 0.5 * (sin(ph1) + sin(ph2)) + 0.12 * sin(ph3)
		var swell := 0.75 + 0.15 * sin(w * t + p2) + 0.1 * sin(w * 2.0 * t + p1)
		var x := r.randf() * 2.0 - 1.0
		low += fq * band
		var high := x - low - q * band
		band += fq * high
		b[i] = (tone * 0.3 + band * 0.035) * swell
	return _finish(b, xf, 0.6)


func _gen_flap(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(0.6)
	_add_cracks(b, r, PackedFloat32Array([0.0, 0.085, 0.18, 0.3, 0.44]),
		PackedFloat32Array([1.0, 0.8, 0.6, 0.4, 0.25]), 0.02, 1.0)
	return _finish(b, 0, 0.9)


## Vague : grondement qui enfle, déferlement, nappe d'écume (cycle de `cycle` s).
func _surf(b: PackedFloat32Array, r: RandomNumberGenerator, cycle: float, brk: float,
		c_tau: float) -> void:
	var n := b.size()
	var a_r := _lpa(260.0)
	var a_h := _lpa(2600.0)
	var a_hi := _lpa(4200.0)
	var a_lo := _lpa(800.0)
	var lr := 0.0
	var lc := 0.0
	var lh := 0.0
	var r_env := 0.0
	var c_env := 0.0
	var f_env := 0.0
	var a_c := a_hi
	var click := 0.0
	var dec_click := _dec(0.0012)
	for i in n:
		if (i & 63) == 0:
			var p := fmod(float(i) / RATE, cycle) / cycle
			if p < brk:
				var u := p / brk
				r_env = 0.15 + 0.6 * u * u
				c_env = 0.0
				f_env = 0.25 * exp(-p * 4.0)
				a_c = a_hi
			else:
				var q := (p - brk) * cycle
				r_env = 0.15 + 0.6 * exp(-q / (c_tau * 1.5))
				c_env = minf(1.0, q / 0.03) * exp(-q / c_tau)
				f_env = 0.5 * sin(PI * minf(1.0, (p - brk) / (1.0 - brk))) + 0.25 * exp(-q * 2.0)
				a_c = lerpf(a_hi, a_lo, minf(1.0, q / (c_tau * 2.0)))
		var x := r.randf() * 2.0 - 1.0
		lr += a_r * (x - lr)
		lc += a_c * (x - lc)
		lh += a_h * (x - lh)
		if r.randf() < 0.0025 * f_env:
			click += r.randf_range(0.3, 1.0)
		click *= dec_click
		b[i] += lr * r_env * 3.0 + lc * c_env * 1.3 + (x - lh) * f_env * 0.3 + x * click * 0.5


func _gen_wave_break(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(1.6)
	_surf(b, r, 1.6, 0.16, 0.42)
	# Fondu de sortie pour finir sans coupure.
	var n := b.size()
	var f0 := int(n * 0.8)
	for i in range(f0, n):
		b[i] *= float(n - i) / (n - f0)
	return _finish(b, 0, 0.9)


func _gen_horn() -> AudioStreamWAV:
	var b := _alloc(1.25)
	var n := b.size()
	var f := 415.0
	var p1 := 0.0
	var p2 := 0.0
	var l := 0.0
	var a := _lpa(3200.0)
	for i in n:
		var t := float(i) / RATE
		var env := 1.0
		if t < 0.04:
			env = t / 0.04
		elif t > 1.12:
			env = maxf(0.0, (1.22 - t) / 0.1)
		var fm := f * (0.93 + 0.07 * minf(1.0, t / 0.07))
		p1 += TAU * fm / RATE
		p2 += TAU * fm * 1.006 / RATE
		var s := tanh(3.0 * sin(p1)) + 0.7 * tanh(3.0 * sin(p2)) + 0.25 * sin(2.0 * p1)
		l += a * (s - l)
		b[i] = l * env
	return _finish(b, 0, 0.85)


func _gen_beep() -> AudioStreamWAV:
	var b := _alloc(0.16)
	var n := b.size()
	var w := TAU * 1300.0 / RATE
	var ramp := 0.005 * RATE
	for i in n:
		var env := minf(1.0, minf(i / ramp, (n - i) / ramp))
		b[i] = (sin(w * i) + 0.15 * sin(3.0 * w * i)) * env
	return _finish(b, 0, 0.6)


## Clic de cliquet (poulie d'écoute) : choc métallique très court (deux modes à 2,4 et
## 3,9 kHz) + grain de bruit aigu, 25 ms.
func _gen_ratchet(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(0.03)
	var n := b.size()
	var w1 := TAU * 2400.0 / RATE
	var w2 := TAU * 3900.0 / RATE
	var dec := _dec(0.0035)
	var dec2 := _dec(0.0012)
	var e := 1.0
	var e2 := 1.0
	var a_hi := _lpa(1800.0)
	var lo := 0.0
	for i in n:
		var x := r.randf() * 2.0 - 1.0
		lo += a_hi * (x - lo)
		e *= dec
		e2 *= dec2
		b[i] = (sin(w1 * i) * 0.6 + sin(w2 * i + 0.7) * 0.35) * e + (x - lo) * e2 * 0.9
	return _finish(b, 0, 0.8)


## Toile qui se charge : souffle grave qui enfle (attaque 40 ms), membrane qui descend de
## 110 à 65 Hz, et un froissement bref de tissu dans les médiums.
func _gen_sail_load(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 0.7
	var b := _alloc(dur)
	var n := b.size()
	var a_lo := _lpa(260.0)
	var a_lo2 := _lpa(180.0)
	var a_m := _lpa(2400.0)
	var a_m2 := _lpa(900.0)
	var lo := 0.0
	var lo2 := 0.0
	var m1 := 0.0
	var m2 := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := (1.0 - exp(-t / 0.035)) * exp(-t / 0.2)
		var x := r.randf() * 2.0 - 1.0
		lo += a_lo * (x - lo)
		lo2 += a_lo2 * (lo - lo2)
		var fq := 65.0 + 45.0 * exp(-t / 0.12)
		ph += TAU * fq / RATE
		m1 += a_m * (x - m1)
		m2 += a_m2 * (m1 - m2)
		var cloth := (m1 - m2) * exp(-t / 0.06) * (1.0 - exp(-t / 0.008))
		b[i] = lo2 * 3.2 * env + sin(ph) * 0.35 * env + cloth * 0.5
	for i in int(0.03 * RATE):
		b[n - 1 - i] *= float(i) / (0.03 * RATE)
	return _finish(b, 0, 0.85)


## Grincement : frottement collé-glissé (impulsions irrégulières qui accélèrent puis
## ralentissent) qui excite deux modes boisés-plastique vers 600 Hz et 1,45 kHz.
func _gen_creak(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := r.randf_range(0.3, 0.45)
	var b := _alloc(dur + 0.08)
	var n := b.size()
	var f1 := r.randf_range(520.0, 700.0)
	var f2 := f1 * r.randf_range(2.1, 2.5)
	var res := [[f1, 0.0, 0.0, 0.006], [f2, 0.0, 0.0, 0.003]]
	var next := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := clampf(t / dur, 0.0, 1.0)
		var imp := 0.0
		if t >= next and t < dur:
			var per := lerpf(0.016, 0.006, sin(u * PI)) * r.randf_range(0.8, 1.25)
			next = t + per
			imp = (0.5 + 0.5 * sin(u * PI)) * r.randf_range(0.6, 1.0)
		var y := 0.0
		for m in res:
			# résonateur à deux pôles
			var w: float = TAU * float(m[0]) / RATE
			var rr: float = exp(-1.0 / (float(m[3]) * RATE))
			var v: float = 2.0 * rr * cos(w) * float(m[1]) - rr * rr * float(m[2]) + imp
			m[2] = m[1]
			m[1] = v
			y += v
		b[i] = y * 0.02 + imp * 0.05 * (r.randf() * 2.0 - 1.0)
	return _finish(b, 0, 0.75)


## Sifflement de chute : souffle étroit autour de 1,7 et 2,8 kHz qui ondule lentement.
func _gen_leech(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 5.0
	var xf := int(0.6 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	var fq1 := 2.0 * sin(PI * 1100.0 / RATE)
	var fq2 := 2.0 * sin(PI * 1650.0 / RATE)
	var q := 0.06
	var l1 := 0.0
	var b1 := 0.0
	var l2 := 0.0
	var b2 := 0.0
	var p1 := r.randf() * TAU
	var p2 := r.randf() * TAU
	var w := TAU / dur
	for i in n:
		var t := float(i) / RATE
		var x := r.randf() * 2.0 - 1.0
		l1 += fq1 * b1
		var h1 := x - l1 - q * b1
		b1 += fq1 * h1
		l2 += fq2 * b2
		var h2 := x - l2 - q * b2
		b2 += fq2 * h2
		var sw1 := 0.6 + 0.4 * sin(w * 2.0 * t + p1)
		var sw2 := 0.5 + 0.5 * sin(w * 3.0 * t + p2)
		b[i] = b1 * sw1 + b2 * 0.6 * sw2
	return _finish(b, xf, 0.6)


## Chute d'un corps dans l'eau, en trois temps :
## 1) impact : bruit 150-400 Hz très bref + sinus amorti qui descend de 120 à 60 Hz ;
## 2) « plouf » de la cavité d'air qui se referme : bulle résonante 300 -> 700 Hz ;
## 3) eau qui retombe : bruit 2-8 kHz crépitant (grains aléatoires) + bulles tardives.
## `s` = force (1 = chute normale, > 1 = catapulte).
func _add_body_splash(b: PackedFloat32Array, r: RandomNumberGenerator, offset: float,
		s: float) -> void:
	var n0 := int(offset * RATE)
	var tail := r.randf_range(0.6, 1.2) * (0.85 + 0.15 * s)
	var n := mini(int((tail + 0.05) * RATE), b.size() - n0)
	if n <= 0:
		return
	# 1) Impact.
	var a150 := _lpa(150.0)
	var a400 := _lpa(400.0)
	var dec_imp := _dec(r.randf_range(0.018, 0.028) * s)
	var dec_th := _dec(0.05 * s)
	var th_tau := r.randf_range(0.035, 0.05)
	# 2) Plouf : départ juste après l'impact.
	var pl_t0 := int(r.randf_range(0.025, 0.055) * RATE)
	var pl_len := int(r.randf_range(0.06, 0.12) * RATE)
	var pl_f0 := 300.0 * r.randf_range(0.92, 1.08)
	var pl_f1 := 700.0 * r.randf_range(0.9, 1.1)
	var pl_amp := r.randf_range(0.45, 0.7) * s
	# 3) Eau qui retombe.
	var a2k := _lpa(2000.0)
	var a8k := _lpa(8000.0)
	var a500 := _lpa(500.0)
	var rise := int(0.04 * RATE)
	var tau3 := r.randf_range(0.18, 0.28) * s
	var dec3 := _dec(tau3)
	var fade0 := int(n * 0.75)
	var grain_p := 0.004 * s
	# Bulles tardives : instants triés.
	var nb := r.randi_range(4, 8) + int((s - 1.0) * 6.0)
	var bt := PackedInt32Array()
	for k in nb:
		bt.append(int(r.randf_range(0.15, tail * 0.85) * RATE))
	bt.sort()
	var bk := 0
	var bnext := bt[0] if nb > 0 else n + 1
	var bw := 0.0
	var bph := 0.0
	var be := 0.0
	var bdec := 0.99
	var bstep := 1.0

	var l150 := 0.0
	var l400 := 0.0
	var l2k := 0.0
	var l8k := 0.0
	var l500 := 0.0
	var e_imp := 1.0
	var e_th := 1.0
	var ph := 0.0
	var plph := 0.0
	var e3 := 1.0
	var grain := 0.0
	var gdec := _dec(0.005)
	for i in n:
		var t := float(i) / RATE
		var x := r.randf() * 2.0 - 1.0
		l150 += a150 * (x - l150)
		l400 += a400 * (x - l400)
		l2k += a2k * (x - l2k)
		l8k += a8k * (x - l8k)
		l500 += a500 * (x - l500)
		var att := minf(1.0, i / 60.0)
		# 1) Impact.
		var v := 0.0
		if e_th > 0.002:
			e_imp *= dec_imp
			e_th *= dec_th
			ph += TAU * (60.0 + 60.0 * exp(-t / th_tau)) / RATE
			v += (l400 - l150) * e_imp * 9.0 * s * att + sin(ph) * e_th * 0.85 * s * att
		# 2) Plouf.
		var k2 := i - pl_t0
		if k2 >= 0 and k2 < pl_len:
			var u := float(k2) / pl_len
			plph += TAU * lerpf(pl_f0, pl_f1, 1.0 - (1.0 - u) * (1.0 - u)) / RATE
			v += sin(plph) * pl_amp * minf(1.0, k2 / 40.0) * exp(-u * 4.0)
		# 3) Eau qui retombe, modulée par des grains.
		if r.randf() < grain_p:
			grain += r.randf_range(0.3, 1.0)
		grain *= gdec
		e3 *= dec3
		var env3 := minf(1.0, float(i) / rise) * (e3 + 0.12)
		if i > fade0:
			env3 *= float(n - i) / (n - fade0)
		v += ((l8k - l2k) * 1.4 + (l2k - l500) * 0.35) * env3 * (0.35 + grain) * s
		# Bulles tardives.
		if i >= bnext:
			bw = TAU * r.randf_range(800.0, 1500.0) / RATE
			be = r.randf_range(0.08, 0.2) * (1.0 - t / (tail + 0.05))
			bdec = _dec(r.randf_range(0.02, 0.04) / 3.0)
			bstep = 1.0 + r.randf_range(0.00002, 0.00006)
			bk += 1
			bnext = bt[bk] if bk < nb else n + 1
		if be > 0.001:
			bph += bw
			bw *= bstep
			be *= bdec
			v += sin(bph) * be
		b[n0 + i] += v


func _gen_flip(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(0.5)
	_add_whoosh(b, r, 0.0, 0.42, 300.0, 950.0, 450.0, 0.4)
	_add_cracks(b, r, PackedFloat32Array([0.2, 0.27]), PackedFloat32Array([0.8, 0.4]), 0.015, 0.9)
	return _finish(b, 0, 0.85)
