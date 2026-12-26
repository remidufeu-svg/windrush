class_name SoundTune
extends RefCounted
## Réglage de chaque son du jeu (Réglages > Debug > Réglage des sons, Ctrl+N) : volume, graves, aigus et
## spatialisation. Le panneau est dans scripts/ui/sound_panel.gd, ici on garde les valeurs et on les applique.
##
## - Les lecteurs se déclarent avec attach(lecteur, id). Un son resté d'origine garde son bus d'origine : aucun effet
##   ajouté, aucun coût. Un son réglé passe par son propre bus « Son <id> » (volume, graves, aigus, largeur), envoyé
##   ensuite dans le bus d'origine : les volumes, les coupures et les passe-bas du jeu continuent de s'appliquer.
## - Spatialisation d'un son 3D : force gauche / droite et portée (distance à laquelle il s'entend).
##   Un son 2D n'a pas de position dans le monde : c'est sa largeur stéréo qui se règle.

const SAVE_PATH := "user://sound_tune.json"
## Valeurs neutres. vol, dir, reach et width sont des facteurs, low et high des dB.
const DEF := {"vol": 1.0, "low": 0.0, "high": 0.0, "dir": 1.0, "reach": 1.0, "width": 1.0}
const LOW_HZ := 250.0
const HIGH_HZ := 3000.0
## Retard entre les deux oreilles à 200 % de largeur (ms) : élargit aussi les prises mono.
const WIDE_MS := 12.0

const GROUPS := [["vent", "VENT"], ["mer", "MER"], ["planche", "PLANCHE"], ["voile", "VOILE"], ["choc", "CHOCS"],
	["autres", "AUTRES"], ["menus", "MENUS"], ["musique", "MUSIQUE"]]
## id -> [libellé, groupe, bus d'origine, genre, niveau d'écoute (dB)]
## genre : "3d" direction et portée, "dir" direction seule, "2d" largeur stéréo.
const SOUNDS := {
	"wind_loop": ["Vent de face", "vent", "Vent", "dir", -3.0],
	"wind_lee": ["Vent, côté opposé", "vent", "Vent", "dir", -10.0],
	"wind_strong_loop": ["Vent fort", "vent", "Vent", "dir", -7.0],
	"gust_whoosh": ["Rafale qui passe", "vent", "Effets", "2d", -9.0],
	"coast_wind_loop": ["Vent près de la côte", "vent", "Ambiance", "2d", -14.0],
	"sea_wind_loop": ["Mer et vent", "vent", "Ambiance", "2d", -13.0],
	"sea_wind_strong_loop": ["Mer et vent fort", "vent", "Ambiance", "2d", -12.0],
	"storm_loop": ["Tempête", "vent", "Ambiance", "2d", -5.0],
	"storm_surge_loop": ["Tempête, houle", "vent", "Ambiance", "2d", -12.0],
	"sea_open_loop": ["Mer du large", "mer", "Ambiance", "2d", -16.0],
	"sea_mid_loop": ["Vagues à mi-distance", "mer", "Ambiance", "2d", -15.0],
	"surf_zone_loop": ["Zone de déferlantes", "mer", "Ambiance", "2d", -12.0],
	"sea_rumble_loop": ["Grondement de la mer", "mer", "Ambiance", "2d", -13.0],
	"shore": ["Ressac sur la côte", "mer", "Ambiance", "3d", -9.0],
	"reefs": ["Mer sur les récifs", "mer", "Ambiance", "3d", -7.0],
	"cliffs": ["Mer au pied des falaises", "mer", "Ambiance", "3d", -7.0],
	"wave_break": ["Vague qui casse", "mer", "Effets", "3d", -9.0],
	"water_slow_loop": ["Clapot à basse vitesse", "planche", "Ambiance", "2d", -22.0],
	"gurgle_loop": ["Gargouillis sous la coque", "planche", "Ambiance", "3d", -27.0],
	"planing_loop": ["Eau sous la planche au planing", "planche", "Ambiance", "3d", -10.0],
	"planing_hiss_loop": ["Chuintement au planing", "planche", "Ambiance", "3d", -19.0],
	"board_whistle_loop": ["Sifflement du foil et de l'aileron", "planche", "Ambiance", "3d", -6.0],
	"hull_slap": ["Coque qui tape sur le clapot", "planche", "Effets", "3d", -9.5],
	"takeoff": ["Appel du saut", "planche", "Effets", "3d", -3.0],
	"sail_flutter_loop": ["Voile qui faseye", "voile", "Ambiance", "3d", -4.0],
	"sail_flap": ["Claquement de voile", "voile", "Effets", "3d", -3.0],
	"sail_flap_burst": ["Rafale de claquements", "voile", "Effets", "3d", -5.0],
	"pump": ["Pumping", "voile", "Effets", "3d", 0.0],
	"flip": ["Voile qui bascule", "voile", "Effets", "3d", 0.0],
	"rig_howl_loop": ["Hurlement du gréement (tempête)", "voile", "Ambiance", "3d", -22.0],
	"land_soft": ["Réception douce", "choc", "Effets", "3d", 0.0],
	"land_mid": ["Réception moyenne", "choc", "Effets", "3d", 0.0],
	"land_hard": ["Réception forte", "choc", "Effets", "3d", 0.0],
	"splash_small": ["Petite éclaboussure", "choc", "Effets", "3d", -8.0],
	"splash_big": ["Grosse éclaboussure", "choc", "Effets", "3d", 0.0],
	"catapult": ["Catapulte", "choc", "Effets", "3d", -1.0],
	"rock_hit": ["Choc sur un rocher", "choc", "Effets", "3d", -5.0],
	"rock_crash": ["Crash sur un rocher", "choc", "Effets", "3d", 2.0],
	"body_hit": ["Corps contre du dur", "choc", "Effets", "3d", 1.0],
	"swim_loop": ["Nage", "autres", "Ambiance", "3d", -18.0],
	"waterstart": ["Waterstart", "autres", "Effets", "3d", -3.0],
	"breath": ["Respiration haletante", "autres", "Effets", "2d", -16.0],
	"breath_short": ["Souffle court", "autres", "Effets", "2d", -16.0],
	"gulls": ["Goélands", "autres", "Ambiance", "3d", -3.0],
	"zodiac_engine": ["Moteur des zodiacs", "autres", "Effets", "3d", 0.0],
	"zodiac_hull": ["Coque des zodiacs", "autres", "Effets", "3d", -2.0],
	"zodiac_slap": ["Chocs des zodiacs sur l'eau", "autres", "Effets", "3d", -3.0],
	"ferry_engine": ["Moteur des ferries", "autres", "Effets", "3d", -4.0],
	"ferry_horn": ["Corne des ferries", "autres", "Effets", "3d", -6.0],
	"horn": ["Corne de départ", "autres", "Effets", "2d", -6.0],
	"beep": ["Bip du compte à rebours", "autres", "Effets", "2d", -4.0],
	"ui_hover": ["Survol d'un bouton", "menus", "Interface", "2d", -14.0],
	"ui_click": ["Clic", "menus", "Interface", "2d", -9.0],
	"ui_back": ["Retour en arrière", "menus", "Interface", "2d", -9.0],
	"ui_confirm": ["Validation", "menus", "Interface", "2d", -7.5],
	"ui_play": ["Bouton JOUER", "menus", "Interface", "2d", -6.0],
	"ui_open": ["Ouverture d'une page", "menus", "Interface", "2d", -10.0],
	"ui_close": ["Fermeture d'une page", "menus", "Interface", "2d", -10.0],
	"ui_tab": ["Onglet", "menus", "Interface", "2d", -11.0],
	"ui_toggle": ["Interrupteur", "menus", "Interface", "2d", -10.0],
	"ui_tick": ["Cran de curseur", "menus", "Interface", "2d", -17.0],
	"ui_notify": ["Notification", "menus", "Interface", "2d", -9.0],
	"ui_error": ["Erreur", "menus", "Interface", "2d", -9.0],
	"music_menu": ["Musique des menus", "musique", "Musique", "2d", -2.0],
	"music_race": ["Musique des courses", "musique", "Musique", "2d", -8.0],
	"music_wave": ["Musique Vague et Freestyle", "musique", "Musique", "2d", -8.0],
	"music_storm": ["Musique Storm Challenge", "musique", "Musique", "2d", -7.0],
	"music_tide": ["Musique Tide Bull", "musique", "Musique", "2d", -8.0],
	"music_radio": ["Radio en navigation", "musique", "Musique", "2d", -8.0],
}

## Son joué par les lecteurs partagés mais absent du panneau : bus normal, sans réglage.
const OTHER := ["", "", "Effets", "3d", 0.0]

static var _vals := {}      # id -> {clé: valeur}, seulement ce qui n'est pas d'origine
static var _players := {}   # identifiant d'instance du lecteur -> id du son
static var _loaded := false


static func value(id: String, key: String) -> float:
	_load()
	return float((_vals.get(id, {}) as Dictionary).get(key, DEF[key]))


static func _def(id: String) -> Array:
	return SOUNDS.get(id, OTHER)


static func is_tuned(id: String) -> bool:
	_load()
	return _vals.has(id)


static func set_value(id: String, key: String, v: float) -> void:
	_load()
	var d: Dictionary = _vals.get(id, {})
	if is_equal_approx(v, DEF[key]):
		d.erase(key)
	else:
		d[key] = v
	if d.is_empty():
		_vals.erase(id)
	else:
		_vals[id] = d
	refresh(id)


## Remet un son d'origine, ou tous (id vide).
static func reset(id := "") -> void:
	_load()
	var ids: Array = _vals.keys() if id == "" else [id]
	for k: String in ids:
		_vals.erase(k)
		refresh(k)


## Facteur gauche / droite, pour les sons dont le jeu recalcule le panoramique à chaque image (zodiacs).
static func pan(id: String) -> float:
	return value(id, "dir")


## Déclare un lecteur, à sa création ou à chaque lecture s'il sert à plusieurs sons.
static func attach(p: Node, id: String) -> void:
	if p is AudioStreamPlayer3D and not p.has_meta(&"son_base"):
		p.set_meta(&"son_base", Vector3(p.unit_size, p.max_distance, p.panning_strength))
	if _players.size() > 200:
		for k: int in _players.keys():
			if not is_instance_id_valid(k):
				_players.erase(k)
	_players[p.get_instance_id()] = id
	_apply(p, id)


## Réapplique les réglages d'un son, ou de tous (id vide) : à appeler une fois les bus du jeu créés.
static func refresh(id := "") -> void:
	for k: int in _players.keys():
		var p := instance_from_id(k) as Node
		if p == null:
			_players.erase(k)
		elif id == "" or _players[k] == id:
			_apply(p, _players[k])


## Vrai si le son sort en ce moment à un niveau qui s'entend.
static func is_heard(id: String) -> bool:
	for k: int in _players:
		if _players[k] == id:
			var p := instance_from_id(k) as Node
			if p != null and p.get("playing") and not p.get("stream_paused") and float(p.get("volume_db")) > -45.0:
				return true
	return false


static func _apply(p: Node, id: String) -> void:
	p.set("bus", _bus(id))
	if p is AudioStreamPlayer3D:
		var b: Vector3 = p.get_meta(&"son_base")
		var reach := value(id, "reach") if _def(id)[3] == "3d" else 1.0
		p.unit_size = b.x * reach
		p.max_distance = b.y * maxf(reach, 1.0)
		p.panning_strength = b.z * value(id, "dir")


## Bus à utiliser pour ce son : le sien s'il est réglé, sinon celui d'origine.
static func _bus(id: String) -> StringName:
	var base: String = _def(id)[2]
	var nm := "Son " + id
	var i := AudioServer.get_bus_index(nm)
	if i == -1:
		# Godot n'envoie un bus que vers un bus créé avant lui : sans bus d'origine, on attend refresh()
		if not is_tuned(id) or AudioServer.get_bus_index(base) == -1:
			return base
		i = make_bus(nm, base)
	tune_bus(i, id)
	return StringName(nm) if is_tuned(id) else StringName(base)


static func make_bus(nm: String, send: String) -> int:
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, nm)
	AudioServer.set_bus_send(i, send)
	AudioServer.add_bus_effect(i, AudioEffectStereoEnhance.new())
	for s: Array in [[AudioEffectLowShelfFilter.new(), LOW_HZ], [AudioEffectHighShelfFilter.new(), HIGH_HZ]]:
		(s[0] as AudioEffectFilter).cutoff_hz = s[1]
		(s[0] as AudioEffectFilter).resonance = 0.7
		AudioServer.add_bus_effect(i, s[0])
	return i


## Pose le volume et les effets d'un son sur un bus fait par make_bus.
static func tune_bus(i: int, id: String) -> void:
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(value(id, "vol"), 0.0001)))
	var width := value(id, "width") if SOUNDS[id][3] == "2d" else 1.0
	var st := AudioServer.get_bus_effect(i, 0) as AudioEffectStereoEnhance
	st.pan_pullout = width
	st.time_pullout_ms = WIDE_MS * maxf(width - 1.0, 0.0)
	AudioServer.set_bus_effect_enabled(i, 0, not is_equal_approx(width, 1.0))
	for s: Array in [[1, "low"], [2, "high"]]:
		var db := value(id, s[1])
		# le gain d'un filtre en plateau de Godot compte double : 6 dB demandés = 12 dB entendus
		(AudioServer.get_bus_effect(i, s[0]) as AudioEffectFilter).gain = db_to_linear(db * 0.5)
		AudioServer.set_bus_effect_enabled(i, s[0], not is_zero_approx(db))


# --- Sauvegarde -----------------------------------------------------------------

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (data is Dictionary):
		return
	for id in data:
		if not SOUNDS.has(id) or not (data[id] is Dictionary):
			continue
		var d := {}
		for k in data[id]:
			if DEF.has(k):
				d[k] = float(data[id][k])
		if not d.is_empty():
			_vals[id] = d


static func save() -> void:
	_load()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_vals, "\t"))


## Valeurs modifiées, en texte lisible.
static func export_text() -> String:
	_load()
	var lines: Array[String] = ["RÉGLAGE DES SONS : sons modifiés (les autres sont d'origine)"]
	for id: String in SOUNDS:
		if _vals.has(id):
			lines.append("%s (%s) : %s" % [SOUNDS[id][0], id, JSON.stringify(_vals[id])])
	return "\n".join(lines)
