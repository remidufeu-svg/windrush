extends Node
## Défis du jour, records et statistiques du joueur (jamais les IA), + fantôme (ghost.gd).
## Créé par main._build (add_child), tourne après main._process et observe le planchiste :
## états (sauts, chutes), messages (figures, jibes, virements), vitesse, distance, et les modes
## (course terminée, run de vitesse, manche Storm). Rien n'est modifié dans windsurfer.gd.
##
## Sauvegarde : user://progress.cfg (sections stats, records, daily, options).
## Les fonctions statiques (stats(), records(), daily(), ...) servent aussi au menu, sans main.
##
## Défis du jour : 3 par jour (un de navigation, un de saut/figure, un de mode), tirés avec la
## date comme graine (mêmes défis toute la journée), récompensés en FINS + bonus si les trois.
## Pas de class_name (un class_name ajouté hors éditeur casse le jeu chez remi) : preload.

const Wallet = preload("res://scripts/core/wallet.gd")
const GhostScript = preload("res://scripts/game/ghost.gd")
const RiderLevel = preload("res://scripts/core/rider_level.gd")   # BOUTIQUE

const SAVE_PATH := "user://progress.cfg"
const MS_TO_KTS := 1.0 / 0.514444
const BONUS_ALL := 500          # FINS en plus quand les trois défis du jour sont réussis

## Défis : [id, groupe, texte (format %d, ou un texte par valeur), valeurs possibles, FINS par valeur].
## groupe 0 = navigation, 1 = saut / figure, 2 = mode de jeu. Un défi de chaque groupe par jour.
const POOL := [
	["speed", 0, "Atteindre %d nds", [30, 33, 36], [300, 450, 650]],
	["dist", 0, "Parcourir %d km", [3, 5, 8], [300, 450, 650]],
	["jibes", 0, "Réussir %d jibes", [5, 8, 12], [300, 450, 650]],
	["plane", 0, "Planer %d minutes", [3, 5, 8], [300, 450, 650]],
	["jump", 1, "Sauter à %d m de haut", [3, 4, 6], [350, 500, 750]],
	["air", 1, "Voler %d s en un saut", [2, 3, 4], [350, 500, 750]],
	["tricks", 1, "Réussir %d figures", [3, 6, 10], [350, 500, 750]],
	["flip", 1, ["Réussir un backflip ou un frontflip", "Réussir 2 backflips ou frontflips", "Réussir 3 backflips ou frontflips"], [1, 2, 3], [500, 800, 1100]],
	["helico", 1, ["Réussir un hélico", "Réussir 2 hélicos", "Réussir 3 hélicos"], [1, 2, 3], [450, 700, 1000]],
	["combo", 1, "Enchaîner un combo ×%d", [3, 4, 5], [350, 550, 800]],
	["race", 2, ["Terminer une course", "Terminer 2 courses", "Terminer 3 courses"], [1, 2, 3], [400, 650, 900]],
	["podium", 2, ["Finir une course sur le podium", "Finir 2 courses sur le podium"], [1, 2], [600, 900]],
	["speedrun", 2, "Faire un 500 m à plus de %d nds de moyenne", [24, 27, 30], [400, 600, 850]],
	["storm", 2, "Marquer %d points au Storm Challenge", [3000, 6000, 10000], [400, 650, 900]],
]

## Défis dont la valeur est un maximum atteint (et non un cumul de la journée).
const BEST_KIND := ["speed", "jump", "air", "combo", "speedrun", "storm"]

static var _cf: ConfigFile
static var _loaded := false
static var ghost_on := false

# --- Données (statiques, partagées avec le menu) ------------------------------------

static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	_cf = ConfigFile.new()
	_cf.load(SAVE_PATH)
	ghost_on = bool(_cf.get_value("options", "ghost", false))

static func _save() -> void:
	_ensure()
	_cf.save(SAVE_PATH)

static func stat(key: String) -> float:
	_ensure()
	return float(_cf.get_value("stats", key, 0.0))

static func add_stat(key: String, v: float) -> void:
	_ensure()
	_cf.set_value("stats", key, stat(key) + v)

static func record(key: String) -> float:
	_ensure()
	return float(_cf.get_value("records", key, 0.0))

## Renvoie true si c'est un nouveau record.
static func set_record(key: String, v: float) -> bool:
	_ensure()
	if v > record(key):
		_cf.set_value("records", key, v)
		return true
	return false

static func set_ghost_on(on: bool) -> void:
	_ensure()
	ghost_on = on
	_cf.set_value("options", "ghost", on)
	_save()

## Date du jour (heure locale), clé des défis.
static func today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]

## Secondes avant minuit (nouveaux défis).
static func seconds_to_reset() -> int:
	var t := Time.get_time_dict_from_system()
	return maxi(0, 86400 - (int(t.hour) * 3600 + int(t.minute) * 60 + int(t.second)))

## Les trois défis du jour : [{id, text, goal, fins, prog, done}]. Tirés avec la date comme graine.
static func daily() -> Array:
	_ensure()
	var day := today()
	if str(_cf.get_value("daily", "date", "")) != day:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("windrush-" + day)
		var list: Array = []
		for g in 3:
			var cands: Array = []
			for c in POOL:
				if int(c[1]) == g:
					cands.append(c)
			var c: Array = cands[rng.randi_range(0, cands.size() - 1)]
			var k := rng.randi_range(0, (c[3] as Array).size() - 1)
			list.append({"id": c[0], "goal": float(c[3][k]), "fins": int(c[4][k]), "text": str(c[2][k]) if c[2] is Array else str(c[2]) % int(c[3][k]),
				"prog": 0.0, "done": false})
		_cf.set_value("daily", "date", day)
		_cf.set_value("daily", "list", list)
		_cf.set_value("daily", "bonus", false)
		_save()
	return _cf.get_value("daily", "list", [])

static func daily_bonus_done() -> bool:
	_ensure()
	return bool(_cf.get_value("daily", "bonus", false))

## Texte de progression d'un défi (menu, pause).
static func progress_text(c: Dictionary) -> String:
	if bool(c.done):
		return "RÉUSSI"
	var p := float(c.prog)
	var g := float(c.goal)
	match str(c.id):
		"dist":
			return "%s / %d km" % [_fr(p, 1), int(g)]
		"plane":
			var sec := int(p * 60.0)
			@warning_ignore("integer_division")
			return "%d:%02d / %d:00" % [sec / 60, sec % 60, int(g)]
		"speed", "speedrun":
			return "%s / %d nds" % [_fr(p, 1), int(g)]
		"jump":
			return "%s / %d m" % [_fr(p, 1), int(g)]
		"air":
			return "%s / %d s" % [_fr(p, 1), int(g)]
		"combo":
			return "×%d / ×%d" % [int(p), int(g)]
	return "%d / %d" % [int(p), int(g)]

static func _fr(v: float, dec: int) -> String:
	return (("%." + str(dec) + "f") % v).replace(".", ",")

## Records venus des autres sauvegardes (modes) : vitesse 500 m, courses, Storm.
static func mode_records() -> Dictionary:
	var out := {}
	var c := ConfigFile.new()
	if c.load("user://disciplines.cfg") == OK:
		out["speed_avg"] = float(c.get_value("records", "speed_avg", 0.0))
		out["speed_peak"] = float(c.get_value("records", "speed_peak", 0.0))
	var r := ConfigFile.new()
	if r.load("user://records.cfg") == OK:
		for sec in r.get_sections():
			var b := float(r.get_value(sec, "best_s", 0.0))
			if b <= 0.0:
				continue
			var pre := str(sec).get_slice("_", 0)
			var key := "race_" + pre
			if not out.has(key) or b < float(out[key]):
				out[key] = b
	var s := ConfigFile.new()
	if s.load("user://storm_challenge.cfg") == OK:
		out["storm"] = int(s.get_value("storm", "best", 0))
	return out

static func fmt_race(t: float) -> String:
	var m := int(t / 60.0)
	return ("%d:%04.1f" % [m, t - m * 60.0]).replace(".", ",")

# --- Suivi en jeu -------------------------------------------------------------------

var main: Node
var ghost: Node3D
var _prev_state := -1
var _spd_s := 0.0
var _sess_m := 0.0
var _save_t := 0.0
var _race_phase := ""
var _race_counted := false
@warning_ignore("unused_private_class_variable")
var _sr_phase := ""
var _sr_runs := 0
var _storm_done := false
var _xp_flux := 0.0      # XP de distance et de planing, versée par paquets
var _lv_connected := false

func setup(p_main: Node) -> void:
	main = p_main
	_ensure()
	daily()
	ghost = GhostScript.new()
	ghost.main = main
	add_child(ghost)
	if main.player != null:
		main.player.notify.connect(_on_player_notify)
	RiderLevel.get_level()
	if not _lv_connected:
		_lv_connected = true
		RiderLevel.bus().leveled.connect(_on_level_up)

func _in_game() -> bool:
	if main == null or not main.built or main.paused:
		return false
	if not (main.mode == "free" or main.mode == "race"):
		return false
	# mode photo, replay (ancien) ou autre écran plein : rien ne compte
	for k in ["photo", "replay"]:
		var o = main.get(k)
		if o != null and bool(o.get("active")):
			return false
	return true

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	var playing := _in_game()
	ghost.enabled = ghost_on
	ghost.tick(delta, playing)
	if not playing:
		_prev_state = -1
		_sess_m = 0.0 if main.mode == "menu" else _sess_m
		return
	var dt := minf(delta, 0.05)
	var p = main.player
	var st: int = p.state
	var moving: bool = st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK or st == Windsurfer.S.AIR
	# temps et distance (pas pendant les chutes ni dans l'eau)
	add_stat("time_s", dt)
	if moving:
		var m: float = Vector2(p.vh.x, p.vh.z).length() * dt
		if m < 3.0:   # téléportation : ne compte pas
			add_stat("dist_m", m)
			_sess_m += m
			_xp_flux += m / 1000.0 * 10.0
			_daily_add("dist", m / 1000.0)
		if p.planing > 0.8 and st != Windsurfer.S.AIR:
			add_stat("plane_s", dt)
			_xp_flux += dt / 60.0 * 5.0
			_daily_add("plane", dt / 60.0)
	# vitesse de pointe (lissée : pas de pic d'une image)
	var v: float = p.vh.length() * MS_TO_KTS if moving else 0.0
	_spd_s = lerpf(_spd_s, v, clampf(dt * 5.0, 0.0, 1.0)) if v > 0.0 else 0.0
	if _spd_s < 70.0:
		set_record("top_kts", _spd_s)
		_daily_best("speed", _spd_s)
	set_record("session_km", _sess_m / 1000.0)
	_daily_best("combo", float(p.combo))
	set_record("combo", float(p.combo))
	# sauts : à la réception (valeurs gardées jusqu'au prochain décollage)
	if _prev_state == Windsurfer.S.AIR and st != Windsurfer.S.AIR:
		var h: float = p.max_height
		var at: float = p.air_time
		if h > 0.8 or at > 0.8:
			add_stat("jumps", 1)
			if st != Windsurfer.S.FALL:
				var rj := set_record("jump_m", h)
				var ra := set_record("air_s", at)
				_daily_best("jump", h)
				_daily_best("air", at)
				if rj and h > 2.5:
					_notify("Record de hauteur : %s m" % _fr(h, 1), "good")
					_xp(200, "record")
				elif ra and at > 2.0:
					_notify("Record de vol : %s s" % _fr(at, 1), "good")
					_xp(200, "record")
	if st == Windsurfer.S.FALL and _prev_state != Windsurfer.S.FALL and _prev_state != -1:
		add_stat("falls", 1)
	_prev_state = st
	_watch_modes()
	_save_t += dt
	if _save_t > 10.0:
		_save_t = 0.0
		_save()
		if _xp_flux >= 1.0:
			var fx := int(_xp_flux)
			_xp_flux -= float(fx)
			RiderLevel.add(fx, "route")

func _exit_tree() -> void:
	if _lv_connected and RiderLevel.bus().leveled.is_connected(_on_level_up):
		RiderLevel.bus().leveled.disconnect(_on_level_up)
	if _xp_flux >= 1.0:
		RiderLevel.add(int(_xp_flux), "route")
	if _loaded:
		_save()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _loaded:
		_save()

## Messages du planchiste (textes français du code, avant traduction).
func _on_player_notify(text: String, kind: String) -> void:
	if not _in_game():
		return
	if text.begins_with("Jibe réussi") or text.begins_with("Jibe planant") or text.begins_with("Racing jibe") or text.begins_with("Jibe couché") or text.begins_with("Jibe laborieux"):
		add_stat("jibes", 1)
		_daily_add("jibes", 1.0)
	elif text.begins_with("Virement réussi"):
		add_stat("tacks", 1)
	if kind != "trick" or text.begins_with("Jibe"):
		return
	add_stat("tricks", 1)
	_daily_add("tricks", 1.0)
	var xp := 15
	if text.contains("FLIP"):
		var n := 3 if text.begins_with("TRIPLE") else (2 if text.begins_with("DOUBLE") else 1)
		add_stat("flips", n)
		_daily_add("flip", float(n))
		xp = 30 + 15 * n
		_first("first_flip", "premier flip")
	elif text.contains("HÉLICO"):
		var n2 := 2 if text.begins_with("DOUBLE") else 1
		add_stat("helicos", n2)
		_daily_add("helico", float(n2))
		xp = 25 + 15 * n2
		_first("first_helico", "premier hélico")
	_xp(xp, "figure")

## Fins de course, runs de vitesse, manches Storm.
func _watch_modes() -> void:
	# course
	if main.mode == "race" and main.race.active:
		var ph: String = main.race.phase
		if ph == "prep" and _race_phase != "prep":
			_race_counted = false
		if ph == "finished" and not _race_counted:
			_race_counted = true
			add_stat("races", 1)
			_daily_add("race", 1.0)
			_first("first_race", "première course")
			var rk := 1
			if main.crowd != null and main.crowd.mode == "race":
				rk = int(main.crowd.player_rank().get("rank", 1))
			_xp(100 + (250 if rk == 1 else (150 if rk <= 3 else 0)), "course")
			if rk == 1:
				add_stat("wins", 1)
			if rk <= 3:
				add_stat("podiums", 1)
				_daily_add("podium", 1.0)
			_save()
		_race_phase = ph
	else:
		_race_phase = ""
	# vitesse 500 m
	var d = main.disc
	if d != null and d.is_active() and d.id == "speed":
		var sr = d.speed
		if sr.runs > _sr_runs:
			add_stat("speed_runs", sr.runs - _sr_runs)
			_xp(100, "vitesse")
			_first("first_speed", "premier run de vitesse")
			_daily_best("speedrun", float(sr.last_avg))
			_save()
		_sr_runs = sr.runs
	else:
		_sr_runs = 0
	# Storm Challenge
	if main.storm and main.challenge != null:
		var done: bool = main.challenge.done
		if done and not _storm_done:
			add_stat("storms", 1)
			_xp(100, "storm")
			_daily_best("storm", float(main.challenge.last))
			_save()
		_storm_done = done
	else:
		_storm_done = false

# --- Défis du jour --------------------------------------------------------------------

func _daily_add(id: String, v: float) -> void:
	_daily_set(id, v, false)

func _daily_best(id: String, v: float) -> void:
	_daily_set(id, v, true)

func _daily_set(id: String, v: float, best: bool) -> void:
	var list := daily()
	for c in list:
		if str(c.id) != id or bool(c.done):
			continue
		c.prog = maxf(float(c.prog), v) if best else float(c.prog) + v
		if float(c.prog) >= float(c.goal) - 1e-4:
			c.prog = float(c.goal)
			c.done = true
			_complete(c, list)
		_cf.set_value("daily", "list", list)

func _complete(c: Dictionary, list: Array) -> void:
	add_stat("daily_done", 1)
	_give(int(c.fins))
	_xp(150, "défi")
	_notify("DÉFI RÉUSSI : %s · +%d FINS" % [str(c.text), int(c.fins)], "trick")
	var all := true
	for o in list:
		all = all and bool(o.done)
	if all and not daily_bonus_done():
		_cf.set_value("daily", "bonus", true)
		_give(BONUS_ALL)
		_xp(300, "défis")
		_notify("TOUS LES DÉFIS · +%d FINS" % BONUS_ALL, "trick")
	_save()

## XP du rider (niveau, boutique). Les montées de niveau sont annoncées par _on_level_up.
func _xp(n: int, why: String) -> void:
	RiderLevel.add(n, why)
	if why != "figure" and main != null and main.hud != null and n >= 100:
		_notify("+%d XP" % n, "good")

## Première fois : 300 XP une seule fois.
func _first(key: String, label: String) -> void:
	if stat(key) > 0.0:
		return
	add_stat(key, 1)
	_xp(300, "première fois")
	_notify("Première fois : %s" % label, "good")

func _on_level_up(level: int, fins: int) -> void:
	if main != null and main.hud != null:
		if main.get("levelfx") == null:   # sinon la bannière de niveau (level_up_fx.gd) l'annonce
			_notify("NIVEAU %d · +%d FINS" % [level, fins], "trick")
		if main.hud.has_method("add_fins_gain"):
			main.hud.add_fins_gain(fins)
		elif "_fins_gain" in main.hud:
			main.hud._fins_gain = (int(main.hud._fins_gain) if float(main.hud._fins_gain_t) < 1.4 else 0) + fins
			main.hud._fins_gain_t = 0.0

func _give(n: int) -> void:
	Wallet.add(n)
	var hud = main.hud
	if hud != null and hud.has_method("add_fins_gain"):
		hud.add_fins_gain(n)
	elif hud != null and "_fins_gain" in hud:
		hud._fins_gain = (int(hud._fins_gain) if float(hud._fins_gain_t) < 1.4 else 0) + n
		hud._fins_gain_t = 0.0

func _notify(text: String, kind: String) -> void:
	if main.hud != null:
		main.hud.notify(text, kind)
