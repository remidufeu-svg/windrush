extends Node
## Longues parties automatiques sans rien toucher : le joueur est piloté par l'IA (plus des touches au
## hasard), et chaque image est contrôlée. Résumé à la fin, une ligne par anomalie, comptée et située.
##   godot --headless --fixed-fps 60 --path . res://tools/soak_test.tscn -- [duree=120] [ia=12] [graine=1] [cas=windsurf:free:4,wing:race:6]
## cas = sport:mode:météo (sport windsurf, windfoil, wingfoil ; mode free, race, storm, nazare, speed, wave, freestyle ; météo 0 à 8)

const SPORTS := ["windsurf", "windfoil", "wingfoil"]
const S := Windsurfer.S
const STATE_MAX := {S.TACK: 6.0, S.JIBE: 14.0, S.AIR: 12.0, S.FALL: 9.0, S.WATERSTART: 12.0, S.WATER: 45.0}

## Touches du joueur : celles d'un pilote IA, remplacées par moments par des appuis au hasard.
class Bot:
	var pad := -1
	var p: AiPilot
	var chaos := false
	var keys := {}
	var fresh := {}
	func strength(a: String) -> float:
		if chaos:
			return float(keys.get(a, 0.0))
		return 0.0 if a in ["gauche", "droite"] else p.strength(a)
	func held(a: String) -> bool:
		return strength(a) > 0.05 if chaos else p.held(a)
	func tapped(a: String) -> bool:
		return fresh.has(a) if chaos else p.tapped(a)

var main: Node
var rng := RandomNumberGenerator.new()
var bot := Bot.new()
var cases: Array = []
var dur := 120.0
var _i := -1
var _t := 0.0
var _goal_t := 0.0
var _chaos_t := 20.0
var _key_t := 0.0
var _home := Vector2.ZERO
var _tr := {}           # suivi par rider
var _sum := {}          # anomalie -> {n, ex}
var _falls := {}
var _arm := {}          # par état : manque de portée des mains sur le wishbone (mm)
var _slow := []
var _us := 0
var _started := false

func _ready() -> void:
	var opt := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	dur = float(opt.get("duree", "120"))
	rng.seed = int(opt.get("graine", "1"))
	seed(rng.seed)
	Terrain._set_id(str(opt.get("carte", "bretagne")))
	Settings.rider_kg_set = true
	Settings.q["ai_n"] = int(opt.get("ia", "12"))
	Settings.meteo_custom = true
	if opt.has("cas"):
		for c in str(opt.cas).split(","):
			cases.append(c.split(":"))
	else:
		for m in 9:
			cases.append([SPORTS[m % 3], "free", str(m)])
		for sp in SPORTS:
			cases.append([sp, "race", "5"])
		for d in ["storm", "nazare", "speed", "wave", "freestyle"]:
			cases.append(["windsurf", d, "6"])
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	process_priority = 1000      # contrôle après la partie
	bot.p = AiPilot.new()

func _start(c: Array) -> void:
	GameMenu.sport = c[0]
	Settings.meteo = int(c[2])
	_tr.clear()
	_t = 0.0
	_started = false
	match str(c[1]):
		"race": main.start_race()
		"storm": main.start_storm()
		"nazare": main.start_nazare()
		"free": main.start_free(int(c[2]))
		_: main.start_discipline(str(c[1]))
	main.player.inp = bot
	bot.p.setup(main.player, main, rng.randi())
	bot.p.style = "jump"
	bot.p.skill = 0.6
	bot.p.configure()
	_goal_t = 0.0

func _add(kind: String, who: String, ex: String) -> void:
	var k := "%s | %s" % [kind, "joueur" if who == "joueur" else "IA"]
	if not _sum.has(k):
		_sum[k] = {"n": 0, "ex": []}
	_sum[k].n += 1
	if _sum[k].ex.size() < 4:
		_sum[k].ex.append("%s t=%.1f %s %s" % [":".join(cases[_i]), _t, who, ex])

func _drive(dt: float) -> void:
	var w: Windsurfer = main.player
	_goal_t -= dt
	var p2 := Vector2(w.pos.x, w.pos.z)
	if _goal_t <= 0.0 or p2.distance_to(bot.p.goal) < 25.0:
		_goal_t = rng.randf_range(30.0, 70.0)
		var g := p2 + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(150.0, 700.0)
		if main.mode == "race" and main.race.phase == "racing":
			g = p2 + Vector2.from_angle(rng.randf() * TAU) * 200.0
		bot.p.set_goal(g)
	_chaos_t -= dt
	if _chaos_t <= 0.0:
		bot.chaos = not bot.chaos
		_chaos_t = rng.randf_range(4.0, 12.0) if bot.chaos else rng.randf_range(10.0, 30.0)
		bot.keys.clear()
	bot.fresh.clear()
	if bot.chaos:
		_key_t -= dt
		if _key_t <= 0.0:
			_key_t = rng.randf_range(0.1, 0.9)
			var a: String = ["border", "border", "deborder", "gauche", "droite", "lofer", "abattre", "saut", "saut", "manoeuvre", "harnais", "pomper"][rng.randi() % 12]
			if bot.keys.has(a):
				bot.keys.erase(a)
			else:
				bot.keys[a] = 1.0
				bot.fresh[a] = true
	else:
		bot.p.update(dt)

func _covered() -> bool:
	return ScreenTransition.holding() or main._respawn_t >= 1.3 or main._dying \
			or (main._fade_rect != null and main._fade_rect.color.a > 0.5)

func _check(w: Windsurfer, who: String, dt: float) -> void:
	var isp := who == "joueur"
	var tr: Dictionary = _tr.get(who, {})
	var at := "etat=%s pos=(%.0f, %.1f, %.0f) v=%.1f" % [w.state_name(), w.pos.x, w.pos.y, w.pos.z, w.vh.length()]
	if not (w.pos.is_finite() and w.vh.is_finite() and is_finite(w.yaw) and is_finite(w.pitch) and is_finite(w.roll)):
		_add("valeur infinie", who, at)
		return
	var near := isp or (w.visible and w.pos.distance_to(main.camera.global_position) < 120.0)
	var hide := _covered() if isp else false
	var head: Vector3 = w.rider.head_global() if near else Vector3.INF
	if tr.has("pos") and tr.near and near and not hide and not bool(tr.hide) and _t > 1.5:
		var jump: float = w.pos.distance_to(tr.pos)
		if jump > maxf(1.5, w.vh.length() * dt * 3.0 + 0.6):
			_add("teleportation", who, "%.1f m %s avant=%s" % [jump, at, tr.st])
		elif isp and tr.has("h2") and tr.h1 != Vector3.INF and tr.h2 != Vector3.INF:
			var acc: float = (head - tr.h1 * 2.0 + tr.h2).length()
			if acc > 0.3:
				_add("corps qui saute", who, "%.2f m %s avant=%s" % [acc, at, tr.st])
	tr.h2 = tr.get("h1", Vector3.INF) if near and not hide else Vector3.INF
	tr.h1 = head if not hide else Vector3.INF
	var st: int = w.state
	tr.age = float(tr.get("age", 0.0)) + dt if int(tr.get("sti", -1)) == st else 0.0
	if st == S.FALL and int(tr.get("sti", -1)) != S.FALL:
		var fk := ("joueur " if isp else "IA ") + str(cases[_i][0]) + " " + str(cases[_i][1])
		_falls[fk] = int(_falls.get(fk, 0)) + 1
	if STATE_MAX.has(st) and tr.age > STATE_MAX[st] and tr.age - dt <= STATE_MAX[st]:
		_add("etat bloque " + w.state_name(), who, at)
	var hold: bool = main.mode == "race" and main.race.phase != "racing"
	_timer(tr, "stop", w.vh.length() < 0.6 and st == S.SAILING and not hold and int(cases[_i][2]) > 2, 25.0, dt, "immobile 25 s", who, at)
	var ground: float = main.terrain.height_fast(w.pos.x, w.pos.z)
	_timer(tr, "gnd", ground > w.pos.y + 0.35 and st != S.FALL, 1.5, dt, "dans le sol", who, "%s sol=%.1f" % [at, ground])
	var o_in := ""
	for o: Array in main.props.obstacles_near(w.pos.x, w.pos.z):
		var p := Vector2(w.pos.x, w.pos.z)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, o[0], o[1])) < float(o[2]) - 0.4:
			o_in = str(o)
			break
	_timer(tr, "obs", o_in != "" and st != S.AIR, 1.5, dt, "dans un obstacle", who, at + " " + o_in.left(90))
	if isp and "reach_error" in w.rider and not hide and st != S.FALL and st != S.WATER:
		var ak := w.state_name() + (" wing" if w.is_wing() else "")
		if not _arm.has(ak):
			_arm[ak] = PackedFloat32Array()
		_arm[ak].append(float(w.rider.reach_error) * 1000.0)
	if near:
		var sea: float = main.waves.sample(w.pos.x, w.pos.z, main.time_s).x
		var gap: float = w.pos.y - sea
		if st == S.AIR:
			tr.top = maxf(float(tr.get("top", 0.0)), gap)
		else:
			if float(tr.get("top", 0.0)) > 14.0:
				_add("saut de plus de 14 m", who, "%.1f m %s" % [tr.top, at])
			tr.top = 0.0
		var foil := w.foil or w.is_wing()
		_timer(tr, "haut", st == S.SAILING and gap > (1.8 if foil else 0.8), 0.7, dt, "flotte au-dessus de l'eau", who, "%.2f m %s" % [gap, at])
		_timer(tr, "bas", st == S.SAILING and gap < -0.8, 0.7, dt, "sous l'eau", who, "%.2f m %s" % [gap, at])
		if st == S.SAILING and not hide:
			var hh := head.distance_to(w.global_position)
			_timer(tr, "tete", hh > 3.2 or hh < 0.5, 0.5, dt, "corps loin de la planche", who, "%.2f m %s" % [hh, at])
			var shown: bool = w.board != null and w.board.is_visible_in_tree() and w.hull.is_visible_in_tree()
			_timer(tr, "board", not shown and w.rider.is_visible_in_tree(), 0.3, dt, "planche invisible", who, at)
			if shown:
				var by: float = w.board.global_position.y - sea
				_timer(tr, "bcoul", by < -0.7, 0.8, dt, "planche coulée", who, "%.2f m %s" % [by, at])
	tr.pos = w.pos
	tr.near = near
	tr.hide = hide
	tr.sti = st
	tr.st = w.state_name()
	_tr[who] = tr

func _timer(tr: Dictionary, k: String, on: bool, lim: float, dt: float, kind: String, who: String, ex: String) -> void:
	var a := float(tr.get(k, 0.0))
	tr[k] = a + dt if on else 0.0
	if on and a <= lim and a + dt > lim:
		_add(kind, who, ex)

func _process(dt: float) -> void:
	if main == null or not main.built:
		return
	var now := Time.get_ticks_usec()
	if _i >= 0 and _us > 0 and _t > 3.0 and now - _us > 60000:
		_slow.append([(now - _us) / 1000, "%s t=%.0f" % [":".join(cases[_i]), _t]])
	_t += dt
	if _i < 0 or _t > dur:
		if _i >= 0:
			print("fini ", ":".join(cases[_i]), "  ", main.player.pos.round())
		_i += 1
		if _i >= cases.size():
			_report()
			return
		_start(cases[_i])
		_us = 0
		return
	if main.mode == "menu" and not main._dying and not ScreenTransition.holding():
		# mort sur choc violent : retour à l'accueil, on relance la même partie
		var keep := _t
		if _started:
			_falls["mort violente"] = int(_falls.get("mort violente", 0)) + 1
			_start(cases[_i])
			_t = keep
		return
	if main.paused:
		main.paused = false
	if main.camera.intro and main.camera.intro.active and _t > 1.0:
		main.camera.intro.active = false
	_started = true
	_drive(dt)
	# le corps est lissé sur l'horloge réelle : ici on simule plus vite, on lui donne le temps du jeu
	for r in [main.player] + main.crowd.riders:
		if r.rider != null and "_sm_us" in r.rider:
			r.rider._sm_us = Time.get_ticks_usec() - int(dt * 1e6)
	if not main._dying and not ScreenTransition.holding():
		_check(main.player, "joueur", dt)
		for j in main.crowd._active:
			_check(main.crowd.riders[j], "IA%d" % j, dt)
	_us = Time.get_ticks_usec()

func _report() -> void:
	print("==== RESUME ====")
	var ks := _sum.keys()
	ks.sort_custom(func(a, b): return _sum[a].n > _sum[b].n)
	for k in ks:
		print("%4d  %s" % [_sum[k].n, k])
		for e in _sum[k].ex:
			print("        ", e)
	print("chutes ", _falls)
	for k in _arm:
		var a: PackedFloat32Array = _arm[k]
		a.sort()
		print("mains hors de portée, %s (mm) : médiane %.0f, 95 %% %.0f, 99 %% %.0f, pire %.0f" % [k, a[a.size() / 2], a[int(a.size() * 0.95)], a[int(a.size() * 0.99)], a[-1]])
	_slow.sort_custom(func(a, b): return a[0] > b[0])
	print("images de plus de 60 ms : %d, pires %s" % [_slow.size(), str(_slow.slice(0, 8))])
	get_tree().quit()
