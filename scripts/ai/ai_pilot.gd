class_name AiPilot
extends RefCounted
## Pilote IA d'un planchiste. Il ne triche pas : il « appuie » sur les mêmes commandes que le
## joueur (abattre, lofer, border, choquer, manoeuvre, saut, harnais, pomper, flèches en l'air),
## lues par Windsurfer via _in_str / _in_held / _in_tap. Toute la physique, les manœuvres, les
## figures et les chutes viennent donc de windsurfer.gd : quand le script du joueur change,
## les IA suivent.
##
## Trois étages :
##  - navigation : cap vers un but (bouée, point de vague, joueur à frôler...) avec les règles
##    du windsurf (pas plus près que ~48° du vent, pas plus abattu que ~150°, virement ou
##    empannage pour changer de bord, sondage du fond devant pour ne pas finir sur les cailloux) ;
##  - réglage : écoute (bien bordé, choque dans les rafales, borde dans les molles), pompage ;
##  - figures : appel du saut, loopings, hélico, table top, one/no-footer, tweak, empannage couché.
## Le niveau (skill 0..1) joue sur la précision du cap, des réglages et la prise de risque.

const SAILING := 0
const TACK := 1
const JIBE := 2
const AIR := 3
const FALL := 4
const WATER := 5
const WATERSTART := 6

var w: Windsurfer
var main: Node
var rng := RandomNumberGenerator.new()
var nick := ""
var style := "free"          # speed | jump | wave | free | race
var skill := 0.6             # 0 débutant .. 1 pro
var over := 0.0              # > 0 surtoilé, < 0 sous-toilé (choix du matériel)

# --- Commandes « appuyées » ----------------------------------------------------
var _str := {}
var _tap := {}
var arrow_ud := 0.0
var arrow_lr := 0.0

func strength(a: String) -> float:
	return float(_str.get(a, 0.0))

func held(a: String) -> bool:
	return float(_str.get(a, 0.0)) > 0.5

## Un appui bref n'est vu qu'une fois (la physique peut faire 2 sous-pas par image).
func tapped(a: String) -> bool:
	if _tap.get(a, false):
		_tap[a] = false
		return true
	return false

func _press(a: String, v: float = 1.0) -> void:
	_str[a] = v

func _tap_(a: String) -> void:
	_tap[a] = true

# --- Navigation -------------------------------------------------------------------
var goal := Vector2.ZERO
var has_goal := false
var lazy := 0.0              # 0 normal .. 1 balade (voile choquée, vitesse réduite)
var brake := false           # voile à contre : freine (attente avant le départ)
var aggr := 0.5               # caractère : 0 prudent (cède, s'écarte) .. 1 agressif (force le passage)
var jibe_only := false       # slalom : changements de bord uniquement en empannage (jamais de virement)
var force_man := ""         # contournement de bouée : "tack" ou "jibe" imposé (sens du virage autour de la bouée)
var twa_up := deg_to_rad(48.0)
var twa_dn := deg_to_rad(150.0)
var noise_amp := deg_to_rad(3.0)
var tack_margin := deg_to_rad(8.0)   # bords plus ou moins longs au près
var _noise := 0.0
var _noise_t := 0.0
var _noise_tgt := 0.0
var _jibe_tap := 0            # images où l'on force « choquer » après l'appui (empannage garanti)
var _jibe_lag := 0.0          # racing jibe : angle (après le vent arrière) où l'IA flippe la voile
var _jibe_err := 0.0          # racing jibe : erreur de dosage de la carre
var _plan := ""              # "" | "jibe" | "tack"
var _plan_t := 0.0
var _man_cd := 2.0
var _think := 0.0
var _want_twa := 0.0
var _hazard := false
var _lay_this := false
var lay_p := 0.2             # probabilité d'empannage couché quand ça plane
## Nervosité (1er janv., remi : « les IA doivent pomper aussi selon la nervosité »). 0 calme : deux ou trois
## coups espacés, puis il attend la rafale ; 1 nerveux : longues séries serrées, et il relance dès qu'il ralentit.
var nerve := 0.5
var _pu_n := 0               # coups restants dans la série
var _pu_gap := 0.0           # s avant le prochain coup
var _pu_rest := 0.0          # s de repos entre deux séries
var _pu_v := 0.0             # vitesse moyenne récente (relance quand elle chute)

# --- Sauts et figures ---------------------------------------------------------------
var jump_rate := 0.0         # 0 jamais .. 1 dès que possible
var repertoire: Array = ["jump"]
var _jump_cd := 4.0
var _jump_hold := false
var _jump_rel := 0.9
var _jump_t := 0.0
var _trick := ""
var _trick_done := false
var _spin_dir := 1.0
@warning_ignore("unused_private_class_variable")
var _t_need := 0.0
var _air_prev := false
var _greed_t := 0.0          # sur-bordé par gourmandise (débutants : catapultes)
var _greed_cd := 20.0
var _trim_bias := 0.0         # écoute plus ouverte (-) ou plus bordée (+), propre à chaque IA
var _trim_ph := 0.0
var _trim_rate := 0.5
var _ease_bias := 0.0
var _aul_t := 0.0             # auloffée en cours (lofe dans une rafale, petite faute visible)
var _aul_cd := 30.0
var _ws_delay := 0.0
var _water_t := 0.0
var landed_tricks := 0
var trick_stats := {}          # tests : figures tentées, réussies (ok) ou ratées (KO)
var crashes := 0

func setup(p_w: Windsurfer, p_main: Node, seed_v: int) -> void:
	w = p_w
	main = p_main
	rng.seed = seed_v
	_jump_cd = rng.randf_range(2.0, 8.0)
	_greed_cd = rng.randf_range(15.0, 60.0)
	_think = rng.randf() * 0.12
	_trim_bias = rng.randf_range(-0.07, 0.07)
	_trim_ph = rng.randf() * TAU
	_trim_rate = rng.randf_range(0.35, 0.8)
	_ease_bias = rng.randf_range(-0.06, 0.06)

## Réglages selon le style et le niveau (appelé après le choix de skill/style).
func configure() -> void:
	noise_amp = deg_to_rad(lerpf(9.0, 1.5, skill))
	# chacune a sa façon de tenir le cap (avant : toutes les IA d'un niveau sur le même angle,
	# bords parallèles comme sur des rails)
	twa_up = deg_to_rad(lerpf(55.0, 46.0, skill) + clampf(rng.randfn(0.0, 1.8), -3.5, 3.5))
	twa_dn = deg_to_rad(lerpf(140.0, 155.0, skill) + clampf(rng.randfn(0.0, 3.0), -6.0, 6.0))
	tack_margin = deg_to_rad(rng.randf_range(4.0, 22.0))
	nerve = clampf(0.25 + 0.3 * aggr + 0.2 * skill + rng.randfn(0.0, 0.3), 0.0, 1.0)
	if style == "race" or style == "speed":
		nerve = maxf(nerve, 0.45)     # en course, personne ne regarde passer les autres
	match style:
		"speed":
			jump_rate = 0.05
			lay_p = 0.08
			repertoire = ["jump"]
		"jump":
			jump_rate = 1.0
			lay_p = 0.35
			repertoire = ["jump", "tweak", "one", "table", "no", "backloop", "frontloop", "helico", "back_one", "table_back"]
		"wave":
			jump_rate = 0.75
			lay_p = 0.25
			repertoire = ["jump", "tweak", "one", "table", "backloop"]
		"race":
			jump_rate = 0.0
			lay_p = 0.0
			repertoire = ["jump"]
		_:
			jump_rate = 0.3
			lay_p = 0.5
			repertoire = ["jump", "tweak", "one", "table"]

# --- Outils de cap ------------------------------------------------------------------

func _from_yaw() -> float:
	var tw := w.true_wind
	if tw.length() < 0.1:
		var d := Settings.wind_to_dir()
		tw = Vector3(d.x, 0.0, d.y)
	var f := -tw.normalized()
	return atan2(-f.x, -f.z)

## TWA (rad, signé comme Windsurfer.twa) d'une direction au sol.
func _twa_of(dir: Vector2) -> float:
	return wrapf(atan2(-dir.x, -dir.y) - _from_yaw(), -PI, PI)

func _dir_of_twa(twa: float) -> Vector2:
	var y := _from_yaw() + twa
	return Vector2(-sin(y), -cos(y))

func pos2() -> Vector2:
	return Vector2(w.pos.x, w.pos.z)

func dist_to(p: Vector2) -> float:
	return pos2().distance_to(p)

## Fond assez profond le long d'un cap (sonde à quelques distances devant).
func _safe_dir(dir: Vector2, reach: float) -> bool:
	var p := pos2()
	var terr = main.terrain
	for k in [0.3, 0.6, 1.0]:
		var q: Vector2 = p + dir * reach * float(k)
		if terr.depth_at(q.x, q.y) < 2.4:
			return false
		# marge de 120 m à l'intérieur de la zone navigable de la map
		var pb := Terrain.play_bounds().grow(-120.0)
		if q.x < pb.position.x or q.x > pb.end.x or q.y < pb.position.y:
			return false
	return true

func set_goal(p: Vector2) -> void:
	goal = p
	has_goal = true

# --- Boucle principale -----------------------------------------------------------------

## À appeler avant Windsurfer.tick(dt).
func update(dt: float) -> void:
	_str.clear()
	arrow_ud = 0.0
	arrow_lr = 0.0
	_man_cd -= dt
	_jump_cd -= dt
	_noise_t -= dt
	if _noise_t <= 0.0:
		_noise_t = rng.randf_range(2.5, 6.0)
		_noise_tgt = rng.randfn(0.0, noise_amp)
	_noise = lerpf(_noise, _noise_tgt, 1.0 - exp(-0.6 * dt))
	var st := w.state
	if st != WATER:
		_water_t = 0.0
	if st == AIR:
		_air(dt)
		_air_prev = true
		return
	if _air_prev:
		_air_prev = false
		var key := _trick + (" ok" if st != FALL else " KO")
		trick_stats[key] = int(trick_stats.get(key, 0)) + 1
		_trick = ""
	match st:
		WATER:
			_water(dt)
			return
		WATERSTART:
			_waterstart(dt)
			return
		FALL, TACK:
			_plan = ""
			return
		JIBE:
			_jibe(dt)
			_sheet(dt)
			return
	# --- SAILING ---
	_think -= dt
	if _think <= 0.0:
		_think = 0.12
		_decide()
	var tgt := _want_twa
	if _plan == "jibe":
		_plan_t += dt
		# on abat franchement avant de déclencher : la manœuvre part toujours en empannage
		tgt = w.side * deg_to_rad(135.0)
		# jamais d'appui tant que le joueur-planche ferait un virement à la place (au près, ou en
		# lofant au travers) : sinon l'« empannage » partait en virement de bord (slalom)
		if absf(w.twa) > deg_to_rad(112.0) or (_plan_t > 6.0 and absf(w.twa) > deg_to_rad(75.0)):
			_tap_("manoeuvre")
			_jibe_tap = 3
			_jibe_roll()
			_plan = ""
			_man_cd = rng.randf_range(3.5, 6.0)
			_lay_this = w.planing > 0.4 and rng.randf() < lay_p
		elif _plan_t > 12.0:
			_plan = ""
			_man_cd = 1.0
	elif _plan == "tack" and jibe_only and force_man != "tack":
		_plan = "jibe"
		_plan_t = 0.0
	elif _plan == "tack":
		_plan_t += dt
		tgt = w.side * deg_to_rad(55.0)
		if absf(w.twa) < deg_to_rad(82.0) or _plan_t > 6.0:
			_tap_("manoeuvre")
			_plan = ""
			_man_cd = rng.randf_range(4.0, 7.0)
	# auloffée de temps en temps au planing (rafale mal gérée) : elle lofe 1-2 s puis revient
	_aul_cd -= dt
	if _aul_t > 0.0:
		_aul_t -= dt
		if _plan == "":
			var lo := deg_to_rad(22.0) * sin(clampf(_aul_t / 1.4, 0.0, 1.0) * PI)
			tgt = w.side * maxf(absf(tgt) - lo, twa_up * 0.9)
	elif _aul_cd <= 0.0:
		_aul_cd = rng.randf_range(25.0, 70.0) * lerpf(0.7, 2.2, skill)
		if _plan == "" and not brake and lazy < 0.3 and w.planing > 0.6 and absf(w.twa) > deg_to_rad(65.0) \
				and rng.randf() < lerpf(0.6, 0.25, skill):
			_aul_t = 1.4
	_steer_twa(tgt)
	_sheet(dt)
	if _jibe_tap > 0:
		# l'appui « border » (écoute) ferait partir un virement au travers (Windsurfer._wants_tack) :
		# à l'appui de la manœuvre on choque, ce qui force l'empannage
		_jibe_tap -= 1
		_str["border"] = 0.0
		_str["deborder"] = 1.0
	_pump(dt)
	_jump_logic(dt)

## Barre : vise un TWA (signé) sur le bord courant.
func _steer_twa(twa_t: float) -> void:
	var yt := _from_yaw() + twa_t
	var err := wrapf(yt - w.yaw, -PI, PI)
	var s := clampf(err * 2.4 - w.yaw_rate * 0.45, -1.0, 1.0)
	_set_steer(s * w.side)

func _set_steer(v: float) -> void:
	_str["abattre"] = maxf(v, 0.0)
	_str["lofer"] = maxf(-v, 0.0)

## Choix du cap (TWA voulu) vers le but, et du changement de bord si besoin.
func _decide() -> void:
	var s := w.side
	var want := s * deg_to_rad(100.0)
	if has_goal:
		var d := goal - pos2()
		var beta := _twa_of(d)
		var ab := absf(beta)
		var same := beta * s >= 0.0
		if ab < twa_up:
			want = s * twa_up
			if beta * s < -(twa_up - tack_margin) and _man_cd <= 0.0:
				_start_plan(force_man if force_man != "" else ("jibe" if jibe_only else "tack"))
		elif ab > twa_dn:
			want = s * twa_dn
			if not same and ab < twa_dn + deg_to_rad(12.0) + tack_margin * 0.5 and _man_cd <= 0.0:
				_start_plan("jibe")
		elif same:
			want = beta
		else:
			want = s * ab
			if _man_cd <= 0.0:
				# au planing on empanne dès que le but est un peu sous le travers (plus fluide)
				if force_man != "":
					_start_plan(force_man)
				else:
					_start_plan("jibe" if jibe_only or ab > deg_to_rad(78.0 if w.planing > 0.5 else 100.0) else "tack")
	want += _noise * s
	want = s * clampf(absf(want), twa_up * 0.95, deg_to_rad(165.0))
	# fond ou bord de carte devant : on cherche un cap sûr sur ce bord, sinon on change de bord
	var reach := clampf(w.vh.length() * 4.0, 25.0, 70.0)
	_hazard = false
	if not _safe_dir(_dir_of_twa(want), reach):
		_hazard = true
		var found := false
		for k in range(1, 12):
			for sg in [1.0, -1.0]:
				var a: float = absf(want) + sg * deg_to_rad(10.0) * k
				if a < twa_up * 0.95 or a > deg_to_rad(165.0):
					continue
				if _safe_dir(_dir_of_twa(s * a), reach):
					want = s * a
					found = true
					break
			if found:
				break
		if not found and _plan == "" and _man_cd <= 0.0:
			_start_plan("jibe" if jibe_only or absf(w.twa) > deg_to_rad(100.0) else "tack")
	_want_twa = want

## Jibe demandé de l'extérieur (frime autour du joueur) : part tout de suite, même si la dernière
## manœuvre est récente. Rien si une manœuvre est déjà prévue ou en cours.
func jibe_now() -> bool:
	if w.state != SAILING or _plan != "":
		return false
	_plan = "jibe"
	_plan_t = 0.0
	return true

func busy() -> bool:
	return _plan != "" or w.state != SAILING

func _start_plan(kind: String) -> void:
	if _plan != "":
		return
	_plan = kind
	_plan_t = 0.0

## Écoute : bien bordé, on choque dans la surcharge, on borde dans les molles.
func _sheet(dt: float) -> void:
	var fr := w.force_ratio
	# façon de border propre à chaque IA (écoute plus ou moins ouverte) + petites corrections
	# lentes (le bordage respire au lieu de rester figé)
	_trim_ph += dt * _trim_rate
	var tgt := lerpf(0.78, 0.3, lazy) + _trim_bias + 0.05 * sin(_trim_ph) * (1.0 - 0.5 * skill)
	var sh := 0.0
	_greed_cd -= dt
	if _greed_cd <= 0.0 and w.planing > 0.5:
		# coup de gourmandise : il borde dans la rafale au lieu de choquer (plus souvent si débutant
		# ou surtoilé) ; les bons choquent à temps, les autres partent en catapulte
		_greed_cd = rng.randf_range(25.0, 70.0) * lerpf(0.6, 2.5, skill) / (1.0 + maxf(over, 0.0) * 3.0)
		_greed_t = rng.randf_range(0.8, 2.2) * lerpf(1.3, 0.4, skill)
	if _greed_t > 0.0:
		_greed_t -= dt
		_press("border")
		return
	if brake:
		_press("deborder")
		return
	var ease_at := lerpf(1.05, 1.2, skill) + _ease_bias
	if fr > ease_at:
		sh = -1.0
	elif fr < w.lean - 0.4 and w.sheet < w.sheet_max - 0.02:
		sh = 1.0     # molle : on reborde pour ne pas tomber au vent
	elif w.sheet < tgt - 0.04 and fr < 1.0:
		sh = 1.0
	elif w.sheet > tgt + 0.05:
		sh = -0.6
	if sh > 0.0:
		_press("border", sh)
	elif sh < 0.0:
		_press("deborder", -sh)

func _pump(dt: float) -> void:
	_pu_gap -= dt
	_pu_rest -= dt
	_pu_v = lerpf(_pu_v, w.vf, 1.0 - exp(-0.5 * dt))
	var twa := absf(w.twa)
	var can := lazy < 0.5 and not brake and not w.is_wing() and w.stamina > lerpf(0.45, 0.2, nerve) and w.force_ratio > 0.25 \
			and w.force_ratio < 1.05 and twa > deg_to_rad(65.0) and twa < deg_to_rad(145.0) and _plan == ""
	# à pomper : pas encore au planing, ou (les nerveux) vitesse qui retombe dans une molle
	var slow := w.planing < 0.35 or (nerve > 0.4 and w.planing < 0.97 and w.vf < _pu_v - 0.5)
	if not can or (w.planing > 0.97 and w.vf >= _pu_v):
		_pu_n = 0
		return
	if _pu_n <= 0:
		if slow and _pu_rest <= 0.0:
			_pu_n = rng.randi_range(2, 3) + roundi(nerve * 5.0 * rng.randf_range(0.5, 1.2))
		return
	if _pu_gap <= 0.0 and w.pump_cd <= 0.0:
		_tap_("pomper")
		_pu_n -= 1
		_pu_gap = pump_gap()
		if _pu_n <= 0:
			_pu_rest = pump_rest()

## Temps entre deux coups (les nerveux enchaînent dès que le geste est fini) et repos entre deux séries.
func pump_gap() -> float:
	return lerpf(0.85, 0.38, nerve) * rng.randf_range(0.92, 1.15)

func pump_rest() -> float:
	return lerpf(4.5, 0.7, nerve) * rng.randf_range(0.7, 1.3)

# --- Empannage -----------------------------------------------------------------------

func _jibe(_dt: float) -> void:
	# appui relatif au virage (cf. Windsurfer._jibe_input) : « abattre » serre la courbe
	var c := lerpf(0.2, 0.55, skill)
	if w._jb_kind == Windsurfer.JK_RACE:
		# racing jibe : vise la bande idéale de pression, plus ou moins juste selon le niveau.
		# Physique du 16 déc. : pression visée par le jeu = 0,4 + 0,6 c (c > 0), 0,4 + 0,4 c (c < 0),
		# donc on convertit la pression voulue en appui
		var tp := clampf((w._jb_band.x + w._jb_band.y) * 0.5 + _jibe_err, 0.0, 1.0)
		c = (tp - 0.4) / 0.6 if tp >= 0.4 else (tp - 0.4) / 0.4
		# puis flippe la voile : les bons dans la zone idéale, les débutants trop tôt ou tard
		if not w.jibe_flipped and w.jibe_phi >= _jibe_lag:
			_tap_("manoeuvre")
	_str["abattre"] = maxf(c, 0.0)
	_str["lofer"] = maxf(-c, 0.0)

## Tirage des erreurs du prochain jibe (carre et moment du flip), selon le niveau.
func _jibe_roll() -> void:
	_jibe_err = rng.randf_range(-1.0, 1.0) * lerpf(0.3, 0.05, skill)
	_jibe_lag = lerpf(0.32, 0.1, skill) + rng.randf_range(-1.0, 1.0) * lerpf(0.3, 0.07, skill)

# --- Waterstart --------------------------------------------------------------------------

func _water(dt: float) -> void:
	_water_t += dt
	if skill > 0.3:
		_press("saut")   # dégage la voile plus vite
	var target := w.side * deg_to_rad(95.0)
	var err := wrapf(w.twa - target, -PI, PI)
	if absf(err) > deg_to_rad(15.0):
		_set_steer(-w.side * signf(err))
	if w.rig_clear >= 1.0 and absf(err) < deg_to_rad(30.0) and w.ws_pull >= 80.0:
		_ws_delay -= dt
		if _ws_delay <= 0.0:
			_press("border")
	else:
		_ws_delay = rng.randf_range(0.2, lerpf(2.5, 0.5, skill))

func _waterstart(_dt: float) -> void:
	_press("border")
	_set_steer(w.side * clampf(w.ws_bal * lerpf(0.8, 1.6, skill), -1.0, 1.0))
	if w._ws_push >= 0.0 and w._ws_push < 1.0 - lerpf(0.6, 0.15, skill) * rng.randf():
		if rng.randf() < lerpf(0.02, 0.2, skill):
			_tap_("saut")

# --- Sauts ---------------------------------------------------------------------------------

func _slope_ahead() -> float:
	var ws := w._last_ws
	return ws.y * -sin(w.yaw) + ws.z * -cos(w.yaw)

func _jump_logic(dt: float) -> void:
	if _jump_hold:
		_jump_t += dt
		_press("saut")
		# lâcher dans la zone haute de la jauge (les bons visent juste, les autres à peu près)
		if (w.jump_charge >= _jump_rel and w._jump_dir > 0.0) or _jump_t > 1.5 or w.vf < 4.0:
			_str.erase("saut")
			_jump_hold = false
			_jump_cd = rng.randf_range(3.0, 7.0) / maxf(jump_rate, 0.05)
		return
	if jump_rate <= 0.0 or _jump_cd > 0.0 or _plan != "" or _hazard:
		return
	if w.planing < 0.7 or w.vf < 6.5 or lazy > 0.3:
		return
	var face := _slope_ahead()
	# tremplin : on attaque la face d'une vague ; sur plan d'eau plat, de temps en temps quand même
	if face > 0.035 or rng.randf() < 0.004 * jump_rate:
		_jump_hold = true
		_jump_t = 0.0
		_jump_rel = clampf(rng.randfn(lerpf(0.7, 0.93, skill), lerpf(0.18, 0.04, skill)), 0.35, 1.0)

# --- En l'air ------------------------------------------------------------------------------

## Temps de vol restant (s) estimé sur une chute balistique.
func _t_land() -> float:
	var g := Windsurfer.G * 0.9 * w.air_grav
	var h := maxf(w.pos.y - w.water_h, 0.0)
	return (w.vy + sqrt(maxf(w.vy * w.vy + 2.0 * g * h, 0.0))) / g

const NEED := {"jump": 0.0, "tweak": 0.45, "one": 0.6, "table": 0.75, "no": 0.8,
	"backloop": 1.25, "frontloop": 1.3, "helico": 1.35, "back_one": 1.35, "table_back": 1.45}
const LEVEL := {"jump": 0.0, "tweak": 0.1, "one": 0.2, "table": 0.3, "no": 0.45,
	"backloop": 0.5, "frontloop": 0.65, "helico": 0.7, "back_one": 0.75, "table_back": 0.8}

const ROT_TRICKS := ["backloop", "frontloop", "helico", "back_one", "table_back"]
const ROT_RARE := 0.3

func _pick_trick(t_fly: float) -> String:
	var opts: Array = []
	var wsum := 0.0
	# les moins bons tentent parfois au-dessus de leur niveau ou de la hauteur : chutes
	var bold := 1.0 + rng.randfn(0.0, lerpf(0.25, 0.08, skill))
	var sw := sqrt(w.sail_weight)
	for t in repertoire:
		var need: float = float(NEED[t]) * sw
		if t != "jump" and t_fly * bold < need:
			continue
		if float(LEVEL[t]) > skill + 0.15:
			continue
		var wt := 1.0 + float(LEVEL[t]) * 2.5 * skill
		if t == "jump":
			wt = 0.6
		# remi 23 déc. : IA « bien trop penchées » en l'air = loops et hélicos vus de loin ;
		# les rotations complètes restent possibles mais rares (x0,3), les figures sages dominent
		if t in ROT_TRICKS:
			wt *= ROT_RARE
		opts.append([t, wt])
		wsum += wt
	if opts.is_empty():
		return "jump"
	var r := rng.randf() * wsum
	for o in opts:
		r -= float(o[1])
		if r <= 0.0:
			return o[0]
	return opts[-1][0]

func _air(_dt: float) -> void:
	_jump_hold = false
	var tl := _t_land()
	if not _air_prev:
		_trick = _pick_trick(tl)
		_trick_done = false
		_spin_dir = 1.0 if rng.randf() < 0.5 else -1.0
	var loop_dir := 0.0
	var spin := false
	match _trick:
		"backloop", "back_one", "table_back":
			loop_dir = 1.0
		"frontloop":
			loop_dir = -1.0
		"helico":
			spin = true
	if loop_dir != 0.0 and not _trick_done:
		# rotation tenue jusqu'à ce que l'élan restant finisse le tour (le rappel recale ensuite)
		var proj := w.air_rot * loop_dir + absf(w.air_pitch_rate) / 9.0
		if proj < TAU - lerpf(0.35, 0.12, skill):
			arrow_ud = loop_dir
		else:
			_trick_done = true
	elif spin and not _trick_done:
		var projs := w.air_spin * _spin_dir + absf(w.air_spin_rate) / 8.0
		if projs < TAU - lerpf(0.4, 0.15, skill):
			arrow_lr = _spin_dir
		else:
			_trick_done = true
	# figures de style (touches tenues), relâchées à temps avant la réception
	match _trick:
		"tweak":
			if tl > 0.25:
				_press("saut")
		"one", "back_one":
			if tl > 0.32 and (_trick != "back_one" or w.air_rot > 1.5):
				_press("harnais")
		"no":
			if tl > 0.45:
				_press("harnais")
				_press("saut")
		"table", "table_back":
			if tl > 0.42 and (_trick != "table_back" or w.air_rot > 0.8):
				_press("manoeuvre")
	# rééquilibrage en descente (les bons corrigent, les autres laissent faire)
	if (loop_dir == 0.0 or _trick_done) and (not spin or _trick_done):
		var fwd := Vector3(-sin(w.yaw), 0, -cos(w.yaw))
		var surf := atan(w._last_ws.y * fwd.x + w._last_ws.z * fwd.z)
		var tgt := surf + 0.2 + roundf((w.pitch - surf) / TAU) * TAU
		var e := wrapf(w.pitch - tgt, -PI, PI)
		if absf(e) > 0.3 and skill > 0.35:
			arrow_ud = clampf(-e * 0.6 * skill, -1.0, 1.0)
		var se := wrapf(w.air_spin, -PI, PI)
		if absf(se) > 0.3 and skill > 0.45:
			arrow_lr = clampf(-se * 0.5 * skill, -1.0, 1.0)
	# on garde la voile bordée en l'air
	_press("border", 0.4)

# --- Repères pour la foule ------------------------------------------------------------------

func is_planing() -> bool:
	return w.planing > 0.5
