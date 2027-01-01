extends Node
## Réglages globaux (autoload « Settings ») : vent, houle, qualité graphique, commandes.
## Tout réglage graphique est désactivable depuis le menu debug (F3).

signal changed(key: String)

const KTS := 0.514444
const Keybinds := preload("res://scripts/core/keybinds.gd")
const Custom := preload("res://scripts/core/custom.gd")
const SailSizes := preload("res://scripts/core/sail_sizes.gd")
const CFG_PATH := "user://reglages.cfg"
## Version des réglages graphiques : quand elle monte, les clés de PERF_KEYS reprennent
## leurs nouvelles valeurs par défaut (sinon l'ancien fichier garde les réglages lourds).
const Q_VERSION := 2
const PERF_KEYS := ["ocean_detail", "ocean_ssr", "render_scale", "shadows", "ssao", "volumetric_fog", "rocks_detail"]
const GAME_KEYS := ["wind_kts", "wind_from_deg", "gust_pct", "swell_m", "mouse_sens", "sail_m2", "outhaul", "fin_cm", "mast_foot", "controls", "meteo", "meteo_auto", "ciel", "nuages", "nuages_h", "couche", "moment", "board_model", "board_l", "sail_model", "rider_kg", "meteo_custom", "music_on", "sound_on", "radio", "lang", "max_speed_kts", "energy_inf", "vol_master", "vol_music", "vol_sfx", "boom_h", "rider_kg_set", "foil_cm2", "wing_m2", "wing_board_l", "wing_foil_cm2",
	"jibe_edge", "jibe_open", "jibe_rig", "jibe_flip", "jibe_exit", "boom_model", "parts_v", "mode_gear",
	"pad_vibe", "pad_trigger"]
## Tailles de voiles de slalom disponibles (m²) et ailerons (cm).
const SAIL_SIZES := [5.8, 6.8, 7.8, 8.4]
const FIN_SIZES := [36.0, 40.0, 44.0, 48.0]

## Matériel
var sail_m2 := 7.8
var _sail_mem := {}           # dernière taille choisie par modèle de voile (le temps de la partie)
## Bordure : 0 = molle (voile creuse, puissante), 1 = dure (voile plate, rapide, contrôlable).
var outhaul := 0.5
var fin_cm := 44.0
## Pied de mât dans le rail : 0 = tout en arrière (libre, déjauge tôt, nez qui lève), 1 = tout en avant (collé, contrôle).
var mast_foot := 0.5
## Modèles : planche "slalom" (de base) ou "rocket" (BABOU STARSHIPS, pro) ;
## voile "slalom" (de base) ou "race" (voile course, pro).
var board_model := "slalom"
## Volume de la planche (L) ; 0 = volume habituel du modèle (Gear.BOARD_VOLUMES / snap_volume).
var board_l := 0.0
## Aile avant du foil (cm²), planche "foil" seulement (Gear.FOIL_SIZES).
var foil_cm2 := 1750.0
## Wingfoil (MY RACK) : 0 = réglé seul selon le vent (WingMode.gear_for), sinon le choix du joueur.
var wing_m2 := 0.0           # surface de la wing (m²)
var wing_board_l := 0.0      # volume de la planche (L)
var wing_foil_cm2 := 0.0     # aile avant du foil (cm²)
var sail_model := "slalom"
## Wishbone équipé (objet de la SURF SHOP) : "alu", "carbon" ou "pro" (SailDesign.BOOM_IDS).
var boom_model := "alu"
## 1 = passage aux wishbones et ailerons vendus à part déjà fait (Shop.split_parts).
var parts_v := 0
## Matériel choisi à la main dans chaque mode : mode -> {réglage: valeur} (ModeGear).
var mode_gear := {}
var rider_kg := 75.0          # poids du planchiste (kg) : saisi au premier lancement, puis Réglages > Jeu
var rider_kg_set := false     # poids déjà saisi (sinon la page POIDS s'ouvre avant les modes)
## Hauteur du wishbone : 0 = bas (contrôle, poids sur la planche), 1 = haut (puissance, déjauge tôt).
var boom_h := 0.5
## Jibe (0 à 1, 0,5 = jibe d'origine ; effets dans scripts/player/jibe_tune.gd).
var jibe_edge := 0.5          # angle de la planche : 0 = à plat, 1 = sur la tranche
var jibe_open := 0.5          # ouverture de la voile : 0 = fermée, 1 = ouverte
var jibe_rig := 0.5           # position de la voile : 0 = redressée, 1 = couchée dans le virage
var jibe_flip := 0.5          # passage de la voile : 0 = lent, 1 = rapide
var jibe_exit := 0.5          # cap de sortie : 0 = vers le vent, 1 = vent arrière
## Son : musique des menus et sons du jeu (ambiance, effets, interface), coupables dans Réglages.
var music_on := true
var sound_on := true
## Radio en navigation (Radio.WHEEL) : fichier du morceau, "auto" = musique du mode, "off" = aucune musique.
var radio := "auto"
## Langue de l'interface : "fr" ou "en" (Réglages). Premier lancement : français si le système est en français.
var lang := "fr" if OS.get_locale_language() == "fr" else "en"
## Volumes (0..1) : général (bus Master), musique (bus Musique), effets et ambiance.
var vol_master := 1.0
var vol_music := 1.0
var vol_sfx := 1.0
## Jeu (Réglages > JEU) : vitesse maximum du planchiste en nœuds (0 = illimitée),
## énergie illimitée (la jauge reste pleine).
var max_speed_kts := 0.0
var energy_inf := false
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
## Manette : force des vibrations (0 à 1,5) et gâchettes "directe" (la course = la position de l'écoute) ou
## "progressive" (l'appui = la vitesse à laquelle elle se borde).
var pad_vibe := 1.0
var pad_trigger := "directe"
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
## Quantité de nuages choisie (0 à 100 %) ; -1 = celle du ciel choisi (changer de ciel y revient).
var nuages := -1.0
## Hauteur de la base des nuages bas (m) ; -1 = celle du ciel choisi (changer de ciel y revient).
var nuages_h := -1.0
## Couche de nuages (Weather.COUCHES) : 0 = celle du ciel choisi (changer de ciel y revient).
var couche := 0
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
	"volfog_dist": 220.0,       # distance couverte par le brouillard volumétrique (m), 20 à 220
	"shadows": true,
	"ssao": false,
	"glow": true,
	"photo_fx": true,           # MASTER : effets photoréalistes (exposition auto, percées, étalonnage, rides FFT, nuages 3D, embruns, gouttes). Faux = jeu « sans effets » (avant/après)
	"auto_exposure": true,      # exposition automatique (plage étroite, SkyEnv.AE_*)
	"grading": true,            # étalonnage couleur
	"img_brightness": 1.0,      # Réglages > Image : luminosité (Environment.adjustment_brightness), 0,7 à 1,4
	"img_contrast": 1.0,        # contraste, multiplie l'étalonnage météo (SkyEnv._apply_light)
	"img_saturation": 1.0,      # saturation, multiplie l'étalonnage météo
	"look": 0,                  # Réglages > Image : style d'image (Looks : 0 Origine, 1 Naturel, 2 Cinéma, 3 Magazine, 4 Atlantique)
	"vignette": true,
	"grain": true,
	"chromatic": true,
	"speed_lines": true,
	"speed_feel": true,        # 22 déc. : sensation de vitesse sans flou (vues rapprochée et POV) : FOV, vibrations, rapprochement, traits de vent
	"speed_fov": 1.0,         # force de chaque effet, 0 = coupé, 1 = normal, 2 = double
	"speed_shake": 1.0,
	"speed_zoom": 1.0,
	"speed_wind": 1.0,
	"motion_blur": false,       # 22 déc. : flou de mouvement de vitesse (filé radial des bords), éteint par défaut ; nouvelle clé donc éteint aussi chez ceux qui ont déjà un fichier de réglages
	"spray": false,             # gerbes en particules de la planche (coupées : l'écume est dans la mer)
	"wake": true,
	"wake_chaos": 1.0,          # trace d'eau derrière les planches : 0 = régulière, 1 = normale, 2 = très cassée (ocean.gdshader)
	"camera_shake": true,
	"pov_comfort": true,       # 1er janv. : première personne confortable (horizon stable, anti-nausée), voir CameraRig
	"rider": true,
	"props": true,
	"rocks_detail": false,      # rochers en granit détaillés (sinon blocs low poly, plus léger)
	"veg_trees": true,          # Porz Gwenn : pins et bosquets de petits arbres
	"veg_bush": true,           # Porz Gwenn : maquis et ajoncs
	"shore_blocks": true,       # Porz Gwenn : chaos de blocs au pied des îles
	"veg_mass": true,          # Porz Gwenn : feuillus massifs (dômes sans tronc, le couvert boisé)
	"veg_oyat": true,          # Porz Gwenn : oyats des dunes et du haut de plage
	"veg_debris": true,        # Porz Gwenn : branchages secs et petits troncs échoués
	"rocks_coast": true,       # Porz Gwenn : rochers de la côte (scans en 3 niveaux de détail)
	"fxaa": true,              # réglage « Anticrénelage » du menu, le seul : MSAA (halo blanc) et TAA (traînées) retirés le 26 déc.
	"render_scale": 0.8,
	"render_auto": true,        # résolution dynamique : baisse l'échelle de rendu quand le GPU sature
	"cloud_shadows": true,      # ombres des nuages sur la mer
	"relief_light": true,       # ombres longues du relief, des arbres et des maisons (carte calculée une fois par position du soleil)
	"local_tone": true,         # exposition locale : ombres débouchées et ciel retenu zone par zone (post.gdshader)
	"gfx_preset": 2,            # préréglage graphique : 0 bas, 1 moyen, 2 haut, 3 élevé, -1 personnalisé
	"vsync": true,
	"fullscreen": true,
	"show_fps": true,
	"rec_lock": true,           # touche B : prise lisse 30 FPS fixes avec le son (le jeu ralentit si besoin)
	"rec_clean": true,          # touche B : ni flou de vitesse ni grain dans la vidéo
	"rec_mp4": true,            # touche B : copie .mp4 à côté de l'AVI, si ffmpeg est installé
	"rec_trash": true,          # AVI de la touche B à la corbeille une fois le MP4 vérifié (remi 26 déc.)
	"rec_monitor": true,        # fenêtre de contrôle (REC, FPS) hors de la vidéo pendant la prise
	"hud_mode": 0,              # interface en jeu : 0 complète, 1 épurée, 2 masquée (touche I)
	"weather_fx": true,        # pluie, embruns arrachés, gouttes sur l'objectif
	"lens_size": 0.6,           # taille des gouttes d'objectif (0.2..1.5)
	"lens_density": 1.3,        # quantité de gouttes d'objectif (0..2)
	"sun_rays": true,          # rayons de soleil
	"droplets": true,          # gouttelettes autour de la planche
	"ai_free": true,           # planchistes IA en balade libre (FREE)
	"foil_keep": "",           # Foil Race : planche du joueur avant la course ("modèle|litres"), remise après
	"ai_race": 2,              # adversaires IA en course : 0 aucun, 1 facile, 2 moyen, 3 difficile
	"net_names": true,         # multijoueur : pseudo au-dessus de chaque joueur
	"ai_n": 5,                 # nombre de planchistes IA par map (0 à 12) ; remplace l'ancienne clé ai_count (11)
	"tt_deg": 60.0,            # table top en saut : angle de la planche par rapport à la voile (20 à 130°, 90+ = dessus vers le sol)
	"wing_heel": 1.0,          # wingfoil : intensité de la gîte au vent de la planche (0 à 2)
	"fin_whistle": false,      # sifflement de l'aileron au planing (le foil garde le sien)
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
const CUT_KEEP := ["hud_mode", "show_fps", "fullscreen", "render_scale", "fxaa", "photo_fx"]
## Valeurs imposées par photo_fx = false (sans toucher aux réglages sauvegardés) : tout ce qui a été
## ajouté pour le photoréalisme ou qui est purement cosmétique. Lues via get_q() / qv().
const FX_OFF := {
	"auto_exposure": false, "glow": false, "grading": false, "vignette": false, "grain": false,
	"chromatic": false, "speed_lines": false, "sun_rays": false, "ocean_sss": false, "ocean_micro": false,
	"ocean_caustics": false, "gust_patches": false, "cloud_shadows": false, "relief_light": false, "local_tone": false, "clouds_hq": false,
	"rig_reflect": false, "embruns": false, "droplets": false, "spray": false, "ssao": false,
	"volumetric_fog": false, "ocean_ssr": false,
}
## Vrai quand les effets photoréalistes sont actifs (réglage unique, Réglages > Graphismes).
func fx() -> bool:
	return bool(q.get("photo_fx", true))
## Valeur d'une clé q avec le réglage maître appliqué.
func qv(key: String, default = null):
	if not fx() and FX_OFF.has(key):
		return FX_OFF[key]
	return q.get(key, default)

## Molette : elle fait défiler la page et ne change jamais la valeur du curseur survolé (remi 25 déc.).
## Branché ici une seule fois pour tous les curseurs du jeu, y compris ceux créés plus tard.
func _enter_tree() -> void:
	get_tree().node_added.connect(_slider_no_wheel)

func _slider_no_wheel(n: Node) -> void:
	if n is Slider:
		(n as Slider).scrollable = false

func _ready() -> void:
	q_defaults = q.duplicate()
	load_cfg()
	_apply_lang()
	apply_audio()
	_setup_inputs()
	Keybinds.init()
	add_child(preload("res://scripts/core/pad.gd").new())

func wind_ms() -> float:
	return wind_kts * KTS

## Intensité de gros temps CONTINUE (23 déc.) : 0 sous 15 nds, 1 à 35 nds. Pilote ciel, mer, caméra,
## voile, planche : pas d'interrupteur, on sent la différence entre 15 et 35. Réglage q "storm_feel".
func storm_k() -> float:
	if not bool(q.get("storm_feel", true)):
		return 0.0
	return smoothstep(15.0, 35.0, wind_kts)
## Idem sans les effets quand le mode « sans effets » (F8) est actif (image et ressenti caméra).
func storm_fx() -> float:
	return storm_k() if fx() else 0.0
## Look de tempête (ciel, brume, eau grise) : pas sous les tropiques (Hookoka, Dakala restent ensoleillées).
func storm_look() -> float:
	if Terrain.is_hookoka() or Terrain.is_dakala():
		return 0.0
	return storm_fx()

## Direction (x, z) VERS laquelle souffle le vent. Nord = -Z, Est = +X.
func wind_to_dir() -> Vector2:
	var b := deg_to_rad(wind_from_deg + 180.0)
	return Vector2(sin(b), -cos(b))

## Direction (x, z) D'OÙ vient le vent.
func wind_from_dir() -> Vector2:
	return -wind_to_dir()

func set_value(key: String, v) -> void:
	# la taille reste dans la gamme du modèle de voile ; en changeant de modèle, on retrouve sa dernière taille
	if key == "sail_m2":
		v = SailSizes.clamp_to(sail_model, float(v))
	elif key == "sail_model" and str(v) != sail_model:
		_sail_mem[sail_model] = sail_m2
		sail_m2 = SailSizes.clamp_to(str(v), float(_sail_mem.get(str(v), sail_m2)))
	if q.has(key):
		q[key] = v
	else:
		set(key, v)
	if key == "ciel":
		couche = 0
	if key == "ciel" or key == "couche":
		nuages = -1.0
		nuages_h = -1.0
	if key == "controls":
		_setup_inputs()
		Keybinds.load_and_apply()
	if key == "lang":
		_apply_lang()
	if key.begins_with("vol_"):
		apply_audio()
	# toucher un réglage graphique à la main : le préréglage devient « personnalisé »
	if key != "gfx_preset" and _preset_keys().has(key) and int(q.get("gfx_preset", -1)) >= 0:
		if GFX_PRESETS[int(q["gfx_preset"])].get(key) != v:
			q["gfx_preset"] = -1
	changed.emit(key)
	save_cfg()

# --- Préréglages graphiques ----------------------------------------------------
## Du plus léger au plus beau. Les postes les plus chers sautent d'abord (mesures du fil perfs) :
## nombre de pixels (échelle de rendu), ombres, détail de la mer, réfraction et caustiques,
## rayons de soleil (calculés à la résolution de l'écran), reflets, SSAO, brouillard volumétrique.
const PRESET_NAMES := ["Bas", "Moyen", "Haut", "Élevé"]
const GFX_PRESETS := [
	{ # BAS : tourne sur un petit portable
		"render_scale": 0.6, "render_auto": true, "ocean_detail": 0, "shadows": false, "ssao": false,
		"volumetric_fog": false, "ocean_ssr": false, "ocean_refraction": false, "ocean_caustics": false,
		"ocean_sss": false, "ocean_micro": false, "rig_reflect": false, "breakers_3d": false,
		"clouds": true, "clouds_hq": false, "cloud_shadows": false, "relief_light": false, "local_tone": false, "sun_rays": false, "glow": false, "auto_exposure": false,
		"rocks_detail": false, "fxaa": true, "grain": false, "chromatic": false,
		"droplets": false, "gust_patches": true, "fog": true, "veg_trees": true, "veg_bush": false, "shore_blocks": false,
		"veg_mass": true, "veg_oyat": false, "veg_debris": false, "rocks_coast": true,
	},
	{ # MOYEN
		"render_scale": 0.7, "render_auto": true, "ocean_detail": 1, "shadows": true, "ssao": false,
		"volumetric_fog": false, "ocean_ssr": false, "ocean_refraction": true, "ocean_caustics": false,
		"ocean_sss": true, "ocean_micro": true, "rig_reflect": false, "breakers_3d": true,
		"clouds": true, "clouds_hq": false, "cloud_shadows": true, "relief_light": true, "local_tone": true, "sun_rays": false, "glow": true, "auto_exposure": true,
		"rocks_detail": false, "fxaa": true, "grain": true, "chromatic": true,
		"droplets": true, "gust_patches": true, "fog": true, "veg_trees": true, "veg_bush": true, "shore_blocks": true,
		"veg_mass": true, "veg_oyat": true, "veg_debris": true, "rocks_coast": true,
	},
	{ # HAUT : réglages d'origine du jeu
		"render_scale": 0.8, "render_auto": true, "ocean_detail": 1, "shadows": true, "ssao": false,
		"volumetric_fog": false, "ocean_ssr": false, "ocean_refraction": true, "ocean_caustics": true,
		"ocean_sss": true, "ocean_micro": true, "rig_reflect": true, "breakers_3d": true,
		"clouds": true, "clouds_hq": false, "cloud_shadows": true, "relief_light": true, "local_tone": true, "sun_rays": true, "glow": true, "auto_exposure": true,
		"rocks_detail": false, "fxaa": true, "grain": true, "chromatic": true,
		"droplets": true, "gust_patches": true, "fog": true, "veg_trees": true, "veg_bush": true, "shore_blocks": true,
		"veg_mass": true, "veg_oyat": true, "veg_debris": true, "rocks_coast": true,
	},
	{ # ÉLEVÉ : grosse carte graphique
		"render_scale": 1.0, "render_auto": true, "ocean_detail": 2, "shadows": true, "ssao": true,
		"volumetric_fog": false, "ocean_ssr": true, "ocean_refraction": true, "ocean_caustics": true,
		"ocean_sss": true, "ocean_micro": true, "rig_reflect": true, "breakers_3d": true,
		"clouds": true, "clouds_hq": true, "cloud_shadows": true, "relief_light": true, "local_tone": true, "sun_rays": true, "glow": true, "auto_exposure": true,
		"rocks_detail": true, "fxaa": true, "grain": true, "chromatic": true,
		"droplets": true, "gust_patches": true, "fog": true, "veg_trees": true, "veg_bush": true, "shore_blocks": true,
		"veg_mass": true, "veg_oyat": true, "veg_debris": true, "rocks_coast": true,
	},
]

static func _preset_keys() -> Dictionary:
	return GFX_PRESETS[2]

## Applique un préréglage graphique (0 bas .. 3 élevé) d'un coup.
func apply_preset(i: int) -> void:
	i = clampi(i, 0, GFX_PRESETS.size() - 1)
	for k in GFX_PRESETS[i]:
		q[k] = GFX_PRESETS[i][k]
	q["gfx_preset"] = i
	changed.emit("all")
	save_cfg()

## Volumes des bus (créés par sfx.gd : on rappelle aussi après sa construction).
func apply_audio() -> void:
	var m := AudioServer.get_bus_index("Master")
	if m != -1:
		AudioServer.set_bus_volume_db(m, linear_to_db(maxf(vol_master, 0.0001)))
	# musique : décalage par rapport au -2 dB posé par sfx.gd
	var mu := AudioServer.get_bus_index("Musique")
	if mu != -1:
		AudioServer.set_bus_volume_db(mu, -2.0 + linear_to_db(maxf(vol_music, 0.0001)))
	for b in ["Effets", "Interface"]:
		var i := AudioServer.get_bus_index(b)
		if i != -1:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(vol_sfx, 0.0001)))
	# mer et vent (le bus Vent passe par Ambiance) : sfx.gd repose le volume de ce bus à chaque image, le curseur agit
	# donc par un gain à part
	var am := AudioServer.get_bus_index("Ambiance")
	if am != -1:
		var amp: AudioEffectAmplify = null
		for k in AudioServer.get_bus_effect_count(am):
			if AudioServer.get_bus_effect(am, k) is AudioEffectAmplify:
				amp = AudioServer.get_bus_effect(am, k)
		if amp == null:
			amp = AudioEffectAmplify.new()
			AudioServer.add_bus_effect(am, amp)
		amp.volume_db = linear_to_db(maxf(vol_sfx, 0.0001))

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
	return qv(key)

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
		# premier lancement : préréglage graphique choisi d'après la carte graphique
		_first_launch_preset()
		return
	for k in GAME_KEYS:
		if c.has_section_key("jeu", k):
			set(k, c.get_value("jeu", k))
	sail_m2 = SailSizes.clamp_to(sail_model, sail_m2)   # ancienne taille sortie de la gamme du modèle
	var old_q: bool = int(c.get_value("meta", "q_version", 1)) < Q_VERSION
	for k in q.keys():
		if old_q and k in PERF_KEYS:
			continue
		if c.has_section_key("graphismes", k):
			q[k] = c.get_value("graphismes", k)
	if old_q:
		save_cfg.call_deferred()

## Premier lancement (aucun fichier de réglages) : applique le préréglage adapté à la carte graphique.
func _first_launch_preset() -> void:
	var i := detect_gfx_preset()
	for k in GFX_PRESETS[i]:
		q[k] = GFX_PRESETS[i][k]
	q["gfx_preset"] = i
	print("[graphismes] carte : %s -> préréglage %s" % [RenderingServer.get_video_adapter_name(), PRESET_NAMES[i]])
	save_cfg.call_deferred()

## Estime le préréglage (0 Bas, 1 Moyen, 2 Haut, 3 Élevé) d'après le nom et le type de la carte
## graphique. Prudent : la résolution dynamique rattrape les cas limites.
static func detect_gfx_preset() -> int:
	return preset_for(RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, DisplayServer.screen_get_size())

## Un écran 4K a quatre fois plus de pixels qu'un 1080p : les cartes moyennes y démarrent un niveau plus bas.
static func preset_for(card: String, discrete: bool, screen: Vector2i) -> int:
	var i := _card_preset(card, discrete)
	if screen.x * screen.y > 6500000 and i in [1, 2]:
		i -= 1
	return i

static func _card_preset(card: String, discrete: bool) -> int:
	var nm := card.to_lower()
	if nm == "":
		return 1
	for bad in ["llvmpipe", "swiftshader", "software", "basic render", "microsoft", "offscreen"]:
		if nm.contains(bad):
			return 0
	var n := 0
	var rx := RegEx.new()
	rx.compile("(\\d{3,4})")
	var m := rx.search(nm)
	if m != null:
		n = int(m.get_string(1))
	var t := n % 1000
	if nm.contains("rtx"):
		# 20xx/30xx/40xx/50xx : le dernier chiffre de série (50, 60, 70, 80, 90) donne le niveau
		@warning_ignore("integer_division")
		var gen := n / 1000
		if t >= 80 or (t >= 70 and gen >= 4):
			return 3
		if t >= 60:
			return 2
		return 1
	if nm.contains("gtx"):
		if n >= 1070 and n < 1100:
			return 2
		if n in [1060, 1650, 1660]:
			return 1
		return 0
	if nm.contains("geforce"):
		return 0   # GT, MX et anciennes séries M
	if nm.contains("radeon") or nm.contains("amd"):
		if nm.contains(" rx ") or nm.contains("rx "):
			if n >= 9000:
				return 3 if n >= 9070 else 2
			if n < 1000:
				return 0 if n in [550, 560] else 1   # RX 400 et 500, Vega
			if t >= 800 or (t >= 700 and n >= 7000):
				return 2 if nm.contains("%ds" % n) or nm.contains("%dm" % n) else 3   # S et M : puces de portable
			return 2 if t >= 600 else 1
		if nm.contains("780m") or nm.contains("890m") or nm.contains("8060s") or nm.contains("8050s"):
			return 1
		return 0
	if nm.contains("arc"):
		if n >= 750:
			return 2
		return 1 if n >= 380 else 0
	if nm.contains("intel") or nm.contains("uhd") or nm.contains("iris") or nm.contains("hd graphics"):
		return 0
	if nm.contains("apple") or nm.begins_with("m1") or nm.begins_with("m2") or nm.begins_with("m3") or nm.begins_with("m4"):
		return 2
	if nm.contains("adreno") or nm.contains("mali") or nm.contains("powervr"):
		return 0
	return 1 if discrete else 0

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

## Fermeture du jeu (un autoload ne sort de l'arbre qu'à ce moment) : ce que le moteur ou une variable statique
## garde au-delà de la fin de GDScript fait planter Godot (corruption mémoire). Ici, la traduction (lang_en.gd,
## une Translation avec un script, gardée par le serveur du moteur) et les abonnés de Custom.
func _exit_tree() -> void:
	if _lang_tr != null:
		TranslationServer.remove_translation(_lang_tr)
		_lang_tr = null
	Custom.close()

# --- Commandes -------------------------------------------------------------
# Touches physiques : Z/Q/S/D sur AZERTY = W/A/S/D sur QWERTY.

const STEER_ACTIONS := ["abattre", "lofer", "border", "deborder", "gauche", "droite"]

func _setup_inputs() -> void:
	# un seul schéma (remi, 12 déc.) : flèches et ZQSD font la même chose, plus de choix « classique »
	controls = "fleches"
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
	# interface en jeu : I (complète / épurée / masquée). Pas de manette
	if not InputMap.has_action("interface"):
		_phys("interface", [KEY_I])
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
	e.device = -1   # n'importe quelle manette : sous Windows, la seule branchée n'est pas toujours la n° 0
	e.axis = axis as JoyAxis
	e.axis_value = dir
	InputMap.action_add_event(action, e)

func _joy_btn(action: String, btn: int) -> void:
	_ensure(action)
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = btn as JoyButton
	InputMap.action_add_event(action, e)
