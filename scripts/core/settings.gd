extends Node
## Réglages globaux (autoload « Settings ») : vent, houle, qualité graphique, commandes.
## Tout réglage graphique est désactivable depuis le menu debug (F3).

signal changed(key: String)

const KTS := 0.514444
const CFG_PATH := "user://reglages.cfg"
## Version des réglages graphiques : quand elle monte, les clés de PERF_KEYS reprennent
## leurs nouvelles valeurs par défaut (sinon l'ancien fichier garde les réglages lourds).
const Q_VERSION := 2
const PERF_KEYS := ["ocean_detail", "ocean_ssr", "msaa", "render_scale", "shadows", "ssao", "volumetric_fog", "rocks_detail", "taa"]
const GAME_KEYS := ["wind_kts", "wind_from_deg", "gust_pct", "swell_m", "mouse_sens", "sail_m2", "outhaul", "fin_cm", "mast_foot", "controls", "meteo", "meteo_auto", "ciel", "moment", "board_model", "sail_model", "rider_kg", "meteo_custom", "music_on", "sound_on", "lang"]
## Tailles de voiles de slalom disponibles (m²) et ailerons (cm).
const SAIL_SIZES := [5.8, 6.8, 7.8, 8.4]
const FIN_SIZES := [36.0, 40.0, 44.0, 48.0]

## Matériel
var sail_m2 := 7.8
## Bordure : 0 = molle (voile creuse, puissante), 1 = dure (voile plate, rapide, contrôlable).
var outhaul := 0.5
var fin_cm := 44.0
## Pied de mât dans le rail : 0 = tout en arrière (libre, déjauge tôt, nez qui lève), 1 = tout en avant (collé, contrôle).
var mast_foot := 0.5
## Modèles : planche "slalom" (de base) ou "rocket" (BABOU STARSHIPS, pro) ;
## voile "slalom" (de base) ou "race" (voile course, pro).
var board_model := "slalom"
var sail_model := "slalom"
var rider_kg := 75.0          # poids du planchiste (kg), écran Matériel
## Son : musique des menus et sons du jeu (ambiance, effets, interface), coupables dans Réglages.
var music_on := true
var sound_on := true
## Langue de l'interface : "fr" ou "en" (Réglages). Premier lancement : français si le système est en français.
var lang := "fr" if OS.get_locale_language() == "fr" else "en"
var _lang_tr: Translation = null

## Vent moyen en nœuds.
var wind_kts := 18.0
## Direction météo d'où vient le vent, en degrés (0 = nord, 90 = est, 270 = ouest).
var wind_from_deg := 250.0
## Amplitude des rafales en % du vent moyen.
var gust_pct := 25.0
## Hauteur de houle du large en mètres.
var swell_m := 1.0
var mouse_sens := 0.2
## Schéma de commandes : "fleches" (haut/bas = border/choquer, gauche/droite = tourner)
## ou "classique" (haut/bas = abattre/lofer, gauche/droite = choquer/border).
var controls := "fleches"
## Météo : niveau 0 (pétole) à 8 (tempête), voir Weather.LEVELS. 4 = brise.
var meteo := 4
var meteo_custom := false   # vrai dès que le joueur a choisi sa météo dans Réglages : Free et Storm la respectent
## Météo évolutive : le temps dérive d'un cran et des grains passent.
var meteo_auto := true
## Ciel : 0 selon le vent, 1 beau temps, 2 temps moyen, 3 mauvais temps (nuages, lumière, pluie).
var ciel := 0
var moment := 0   # moment de la journée : SkyEnv.MOMENTS (0 après-midi, 1 lever, 2 matin, 3 midi, 4 coucher, 5 heure bleue)

## Qualité / debug : chaque clé se coupe à la volée.
var q := {
	"ocean_detail": 1,          # 0 bas, 1 moyen, 2 haut (densité du maillage de la mer)
	"ocean_foam": true,         # écume des crêtes, du rivage et des moutons
	"ocean_sss": true,          # lumière à travers les vagues
	"ocean_micro": true,        # rides fines (normales de détail)
	"ocean_refraction": true,   # transparence et réfraction près du bord
	"ocean_caustics": true,     # caustiques sur le fond
	"gust_patches": true,       # risées visibles sur l'eau
	"shore_waves": true,        # vagues de bord qui déferlent
	"ocean_ssr": false,         # reflets nets dans l'eau (coûteux)
	"breakers_3d": true,        # déferlantes 3D (lèvre qui surplombe) sur les vagues de bord
	"clouds": true,
	"clouds_hq": false,         # nuages calculés à mi-résolution (sinon quart de résolution)
	"rig_reflect": true,        # reflet de la voile et du rider dans l'eau
	"fog": true,
	"volumetric_fog": false,
	"shadows": true,
	"ssao": false,
	"glow": true,
	"grading": true,            # étalonnage couleur
	"vignette": true,
	"grain": true,
	"chromatic": true,
	"speed_lines": true,
	"spray": false,             # gerbes en particules de la planche (coupées : l'écume est dans la mer)
	"wake": true,
	"camera_shake": true,
	"rider": true,
	"props": true,
	"rocks_detail": false,      # rochers en granit détaillés (sinon blocs low poly, plus léger)
	"msaa": 0,                  # 0 off, 1 2x, 2 4x : lisse les arêtes (mât, wishbone, rails, bouts)
	"fxaa": true,
	"taa": false,
	"render_scale": 0.8,
	"vsync": true,
	"fullscreen": true,
	"show_fps": true,
	"weather_fx": true,        # pluie, embruns arrachés, gouttes sur l'objectif
	"sun_rays": true,          # rayons de soleil
	"droplets": true,          # gouttelettes autour de la planche
	"ai_free": true,           # planchistes IA en balade libre (FREE)
	"ai_race": 2,              # adversaires IA en course : 0 aucun, 1 facile, 2 moyen, 3 difficile
	"ai_n": 5,                 # nombre de planchistes IA par map (0 à 12) ; remplace l'ancienne clé ai_count (11)
	# Debug (F3) : couper un bloc entier pour trouver ce qui rame. Jamais sauvegardés.
	"dbg_ocean": true,
	"dbg_terrain": true,
	"dbg_cliffs": true,
	"dbg_sky": true,
	"dbg_sun": true,
	"dbg_post": true,
	"dbg_hud": true,
	"dbg_audio": true,
	"dbg_sail": true,
	"dbg_board": true,
}
## Valeurs par défaut (copie prise avant la lecture du fichier) : « Tout remettre ».
var q_defaults := {}
## Clés que « Tout couper » ne touche pas.
const CUT_KEEP := ["show_fps", "fullscreen", "render_scale", "fxaa"]

func _ready() -> void:
	q_defaults = q.duplicate()
	load_cfg()
	_apply_lang()
	_setup_inputs()

func wind_ms() -> float:
	return wind_kts * KTS

## Direction (x, z) VERS laquelle souffle le vent. Nord = -Z, Est = +X.
func wind_to_dir() -> Vector2:
	var b := deg_to_rad(wind_from_deg + 180.0)
	return Vector2(sin(b), -cos(b))

## Direction (x, z) D'OÙ vient le vent.
func wind_from_dir() -> Vector2:
	return -wind_to_dir()

func set_value(key: String, v) -> void:
	if q.has(key):
		q[key] = v
	else:
		set(key, v)
	if key == "controls":
		_setup_inputs()
	if key == "lang":
		_apply_lang()
	changed.emit(key)
	save_cfg()

## Debug : coupe tout ce qui coûte (vsync aussi, pour voir les vrais fps).
func cut_all() -> void:
	for k in q:
		if k in CUT_KEEP:
			continue
		var v = q[k]
		if v is bool:
			q[k] = false
		elif v is int:
			q[k] = 0
	changed.emit("all")
	save_cfg()

## Debug : remet toutes les valeurs par défaut.
func restore_all() -> void:
	for k in q_defaults:
		if k in ["fullscreen"]:
			continue
		q[k] = q_defaults[k]
	changed.emit("all")
	save_cfg()

func get_q(key: String):
	return q.get(key)

func save_cfg() -> void:
	var c := ConfigFile.new()
	for k in GAME_KEYS:
		c.set_value("jeu", k, get(k))
	for k in q:
		if str(k).begins_with("dbg_"):
			continue
		c.set_value("graphismes", k, q[k])
	c.set_value("meta", "q_version", Q_VERSION)
	c.save(CFG_PATH)

func load_cfg() -> void:
	var c := ConfigFile.new()
	if c.load(CFG_PATH) != OK:
		return
	for k in GAME_KEYS:
		if c.has_section_key("jeu", k):
			set(k, c.get_value("jeu", k))
	var old_q: bool = int(c.get_value("meta", "q_version", 1)) < Q_VERSION
	for k in q.keys():
		if old_q and k in PERF_KEYS:
			continue
		if c.has_section_key("graphismes", k):
			q[k] = c.get_value("graphismes", k)
	if old_q:
		save_cfg.call_deferred()

## Langue : traduction anglaise (scripts/core/lang_en.gd) chargée une fois, locale fr ou en.
## Les Label/Button se retraduisent seuls ; les dessins (_draw) sont relancés.
func _apply_lang() -> void:
	if _lang_tr == null:
		var sc = load("res://scripts/core/lang_en.gd")
		if sc != null:
			_lang_tr = sc.new()
			TranslationServer.add_translation(_lang_tr)
	TranslationServer.set_locale("en" if lang == "en" else "fr")
	if is_inside_tree():
		for n in get_tree().root.find_children("*", "CanvasItem", true, false):
			(n as CanvasItem).queue_redraw()

# --- Commandes -------------------------------------------------------------
# Touches physiques : Z/Q/S/D sur AZERTY = W/A/S/D sur QWERTY.

const STEER_ACTIONS := ["abattre", "lofer", "border", "deborder", "gauche", "droite"]

func _setup_inputs() -> void:
	for a in STEER_ACTIONS:
		_ensure(a)
		InputMap.action_erase_events(a)
	if controls == "classique":
		_phys("abattre", [KEY_W, KEY_UP])
		_phys("lofer", [KEY_S, KEY_DOWN])
		_phys("border", [KEY_D, KEY_RIGHT])
		_phys("deborder", [KEY_A, KEY_LEFT])
		_joy_axis("abattre", JOY_AXIS_LEFT_Y, -1.0)
		_joy_axis("lofer", JOY_AXIS_LEFT_Y, 1.0)
	else:
		# flèches : haut = border, bas = choquer, gauche/droite = tourner la planche
		_phys("border", [KEY_W, KEY_UP])
		_phys("deborder", [KEY_S, KEY_DOWN])
		_phys("gauche", [KEY_A, KEY_LEFT])
		_phys("droite", [KEY_D, KEY_RIGHT])
		_joy_axis("gauche", JOY_AXIS_LEFT_X, -1.0)
		_joy_axis("droite", JOY_AXIS_LEFT_X, 1.0)
	_joy_axis("border", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_joy_axis("deborder", JOY_AXIS_TRIGGER_LEFT, 1.0)
	# regarder derrière soi : V (même place en AZERTY et QWERTY), clic du stick droit
	if not InputMap.has_action("derriere"):
		_phys("derriere", [KEY_V])
		_joy_btn("derriere", JOY_BUTTON_RIGHT_STICK)
	if InputMap.has_action("saut") and not InputMap.action_get_events("saut").is_empty():
		return
	_phys("saut", [KEY_SPACE])
	_phys("manoeuvre", [KEY_E])
	_phys("pomper", [KEY_Q])
	_phys("harnais", [KEY_F])
	_phys("pause", [KEY_ESCAPE])
	_phys("debug", [KEY_F3])
	_logical("carte", [KEY_M, KEY_TAB])
	_logical("recommencer", [KEY_R])
	_logical("vue", [KEY_C])
	_joy_btn("saut", JOY_BUTTON_A)
	_joy_btn("manoeuvre", JOY_BUTTON_X)
	_joy_btn("pomper", JOY_BUTTON_B)
	_joy_btn("harnais", JOY_BUTTON_Y)
	_joy_btn("pause", JOY_BUTTON_START)
	_joy_btn("carte", JOY_BUTTON_BACK)
	_joy_btn("vue", JOY_BUTTON_RIGHT_SHOULDER)

func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)

func _phys(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)

func _logical(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var e := InputEventKey.new()
		e.keycode = k
		InputMap.action_add_event(action, e)

func _joy_axis(action: String, axis: int, dir: float) -> void:
	_ensure(action)
	var e := InputEventJoypadMotion.new()
	e.axis = axis as JoyAxis
	e.axis_value = dir
	InputMap.action_add_event(action, e)

func _joy_btn(action: String, btn: int) -> void:
	_ensure(action)
	var e := InputEventJoypadButton.new()
	e.button_index = btn as JoyButton
	InputMap.action_add_event(action, e)
