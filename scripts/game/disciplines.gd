class_name Disciplines
extends Node
## Disciplines de compétition, choisies dans « Choisir une map » :
## - VITESSE (SpeedRun) : couloir de 500 m chronométré sur eau plate, au largue ;
## - VAGUE (WaveContest) : manche notée dans les déferlantes du bord ;
## - FREESTYLE (FreestyleContest) : figures sur eau plate, score et combos ;
## - TIDE BULL (TideBullChallenge) : manche dans la zone des bouées géantes, en pleine tempête.
## Ce nœud règle la météo et la mer de chaque discipline, place le planchiste, tient les records
## (user://disciplines.cfg) et passe les données au HUD (clé "disc").

signal message(text: String, kind: String)

const SAVE_PATH := "user://disciplines.cfg"
const MS_TO_KTS := 1.0 / 0.514444

## Conditions de chaque discipline : niveau de météo (Weather.LEVELS), vent et houle imposés,
## vagues de bord, voile imposée (0 = matériel du joueur).
## TIDE BULL : lumière de coup de vent au soleil bas (remi, 26 déc. : « la colo est affreuse », tout était
## gris, plat et mauve). Ciel déchiré bleu ardoise, trouées dorées, soleil de côté sur les quatre lignes.
const TIDE_CIEL := {"cover": 0.81, "dark": 0.49, "rain": 0.2}
const TIDE_AMBIANCE := {
	"mo": {"el": 15.0, "az": 250.0, "sun": Color(1.0, 0.86, 0.68), "e": 1.4,
		"zen": Color(0.08, 0.22, 0.46), "hor": Color(0.6, 0.72, 0.82), "glow": Color(0.5, 0.27, 0.08),
		"cl": Color(1.0, 0.94, 0.86), "cs": Color(0.24, 0.33, 0.46), "amb": 0.95, "exp": 1.0},
	"zen": Color(0.08, 0.17, 0.31), "hor": Color(0.42, 0.55, 0.66), "below": Color(0.2, 0.28, 0.33),
	"cl": Color(0.72, 0.73, 0.73), "cs": Color(0.12, 0.18, 0.27),
	"brume": Color(0.5, 0.6, 0.68), "brume_k": 0.5, "amb": Color(0.66, 0.78, 0.92),
	"charge": 0.3, "sat": 1.16,
}
const ENV := {
	"speed": {"level": 5, "kts": 27.0, "gust": 12.0, "swell": 0.12, "shore": false, "sail": 0.0},
	# remi 20h58 : avec autant de vent, la mer est forcément hachée : plein clapot par-dessus
	# remi 17 déc. : "de vraies vagues, plus d'écume, du vrai relief" -> houle 2,1 -> 2,8 m,
	# vagues de bord x1,35, clapot un peu plus fort (réglage à valider en jeu)
	# remi 19 déc. : "encore plus grosses, encore plus le bordel" -> houle 3,8 m, vagues de bord x1,4,
	# clapot x1,5 (plus de chaos, rafales plus marquées)
	"wave": {"level": 5, "kts": 24.0, "gust": 26.0, "swell": 3.8, "shore": true, "sail": 5.0,
		"chop": 1.9, "surf": 4.5},
	"freestyle": {"level": 4, "kts": 19.0, "gust": 10.0, "swell": 1.9, "shore": false, "sail": 0.0,
		"chop": 1.1},
	# remi 23 déc. : mer déchaînée (photo de réf.), 36 nds, houle 4,2 m, déferlantes, ciel voilé ; l'intensité
	# visuelle suit Settings.storm_k (vent 15 -> 35 nds, lot tempete_a), "storm" donne l'embrun et la pluie
	"tidebull": {"level": 7, "kts": 36.0, "gust": 32.0, "swell": 4.2, "shore": true, "sail": 5.0,
		"chop": 2.2, "surf": 4.5, "storm": 0.45, "ciel": TIDE_CIEL, "ambiance": TIDE_AMBIANCE},
}
## remi 12 déc. : VITESSE renommée SPEED, la manche vague et figures WAVES
const TITLES := {"speed": "SPEED", "wave": "WAVES", "freestyle": "FREESTYLE", "tidebull": "TIDE BULL CHALLENGE"}

var main: Node
var id := ""
var speed: SpeedRun
var wave: WaveContest
var freestyle: FreestyleContest
var tidebull: TideBullChallenge
var hud_overlay: DisciplineHud
var _cfg := ConfigFile.new()

func setup(p_main: Node) -> void:
	main = p_main
	_cfg.load(SAVE_PATH)
	speed = SpeedRun.new()
	wave = WaveContest.new()
	freestyle = FreestyleContest.new()
	tidebull = TideBullChallenge.new()
	for d in [speed, wave, freestyle, tidebull]:
		add_child(d)
		d.setup(main, self)
		d.message.connect(func(t: String, k: String) -> void: message.emit(t, k))
	# jauge de figure et repères (au-dessus du HUD, sous les menus)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	hud_overlay = DisciplineHud.new()
	hud_overlay.disc = self
	layer.add_child(hud_overlay)

func is_active() -> bool:
	return id != ""

func current() -> Node:
	match id:
		"speed": return speed
		"wave": return wave
		"freestyle": return freestyle
		"tidebull": return tidebull
	return null

## Lance une discipline (main a déjà coupé les autres modes et affiché la scène de jeu).
func start(p_id: String) -> void:
	if id != "" and id != p_id:
		stop()
	id = p_id
	_apply_env(ENV.get(id, ENV.freestyle))
	var d := current()
	if d == null:
		id = ""
		return
	d.start()
	if id == "wave":
		# VAGUE ET FREESTYLE : les figures freestyle sont notées dans la manche de vague
		freestyle.on_figure = wave.add_figure
		freestyle.start_embedded()
	elif id == "tidebull":
		# les figures G + direction comptent aussi dans le TIDE BULL (points marqués dans la zone)
		freestyle.on_figure = Callable()
		freestyle.start_embedded()
	elif id == "speed":
		# vitesse à plusieurs : planchistes IA dans le couloir (fil IA : AiCrowd.start_speed)
		var crowd = main.get("crowd")
		if crowd != null and crowd.has_method("start_speed"):
			crowd.start_speed(int(Settings.q.get("ai_race", 2)))
	main.player.score = 0
	main.player.combo = 1
	main.player.combo_t = 0.0
	main.player.respawn(spawn())

func stop() -> void:
	if id == "":
		return
	var d := current()
	if d != null:
		d.stop()
	freestyle.stop()
	if id == "tidebull":
		main.weather.storm = 0.0
	main.weather.ciel_mode = {}
	main.sky.set_ambiance({})
	id = ""
	# remet la mer et la voile du joueur
	main.waves.shore_on = Settings.get_q("shore_waves")
	main.waves.chop = 1.0
	main.waves.swell_style = ""
	main.waves.surf = 1.0
	main.weather.set_level(int(Settings.meteo))
	main.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	if main.ocean:
		main.ocean.update_waves()
	if main.player:
		main.player.apply_gear()

func spawn() -> Dictionary:
	var d := current()
	if d != null:
		return d.spawn()
	return {}

## R : chaque discipline décide (nouveau run, manche rejouée, simple retour au départ).
func on_restart() -> void:
	var d := current()
	if d != null:
		d.restart()
	if id == "wave" or id == "tidebull":
		freestyle.start_embedded()

func update(dt: float) -> void:
	var d := current()
	if d == null:
		return
	_hold_env()
	d.update(dt, main.player)
	if (id == "wave" or id == "tidebull") and freestyle.embedded:
		freestyle.update(dt, main.player)

## Visuel à poser après la physique du planchiste (figures freestyle).
func after_player(dt: float) -> void:
	if id == "freestyle" or ((id == "wave" or id == "tidebull") and freestyle.embedded):
		freestyle.after_player(dt, main.player)

func hud_data() -> Dictionary:
	var d := current()
	if d == null:
		return {}
	var h: Dictionary = d.hud_data()
	h["id"] = id
	return h

# --- Records ------------------------------------------------------------------

func rec(key: String, def: Variant = 0.0) -> Variant:
	return _cfg.get_value("records", key, def)

func set_rec(key: String, v: Variant) -> void:
	_cfg.set_value("records", key, v)
	_cfg.save(SAVE_PATH)

# --- Conditions ----------------------------------------------------------------

func _apply_env(e: Dictionary) -> void:
	var w: Weather = main.weather
	w.storm = float(e.get("storm", 0.0))
	w.ciel_mode = e.get("ciel", {})
	main.sky.set_ambiance(e.get("ambiance", {}))
	w.set_level(int(e.level))
	# vent et houle de la discipline : eau plate pour la vitesse et le freestyle
	w._custom = {"kts": float(e.kts), "gust": float(e.gust), "swell": float(e.swell)}
	var t := w._target()
	for k in w.cur:
		w.cur[k] = t[k]
	main.waves.shore_on = bool(e.shore)
	# clapot, style de houle et vagues de bord propres à chaque discipline
	main.waves.chop = float(e.get("chop", 1.0))
	main.waves.swell_style = str(e.get("swell_style", ""))
	main.waves.surf = float(e.get("surf", 1.0))
	w._push(true)
	main.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
	if main.ocean:
		main.ocean.update_waves()
	var sail: float = e.sail
	if sail > 0.0 and main.player and not main.player.is_wing():
		main.player.area = sail
		main.player.rig.configure(sail, Settings.outhaul, Settings.sail_model)
	elif main.player:
		main.player.apply_gear()

## La météo évolutive ne doit pas changer de niveau pendant une manche (houle, vent imposés).
func _hold_env() -> void:
	var w: Weather = main.weather
	if w._offset != 0:
		w._offset = 0
	if w._custom.is_empty():
		var e: Dictionary = ENV.get(id, ENV.freestyle)
		w._custom = {"kts": float(e.kts), "gust": float(e.gust), "swell": float(e.swell)}

static func fmt_time(t: float) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [int(t) / 60, int(t) % 60]
