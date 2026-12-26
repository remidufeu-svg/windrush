extends "res://tools/race_duel_test.gd"
## Tournoi complet joué tout seul (banc headless) : lieux, obstacles, classement, IA coincées dans les rochers.
##   godot --headless --fixed-fps 30 --path . res://tools/tournament_test.tscn -- [n=3] [sport=windsurf] [lvl=2] [pskill=0.6] [ai=5]
##   Option « sargasses » : trois groupes de tas posés devant le joueur, vitesse perdue à chaque traversée (30 s) ; avec « temoin », sans algues ; avec « plein », un carré plein de 24 m (pire cas).
##   Option « lieux » : pose seulement les trois parcours dans chaque lieu, sans courir (20 s).

const MAX_S := 700.0          # une manche plus longue est abandonnée
var _heat := -1
var _wait := 0.0
var _slow_t := {}             # IA presque arrêtée près d'un obstacle : durée
var _stuck := {}
var _downs := {}              # chutes des IA près d'un obstacle
var _down := {}
var _deaths := 0
var _was_dying := false
var _total_down := 0

func _ready() -> void:
	super._ready()
	_n = 3 if _n not in [3, 5, 7] else _n

func _process(dt: float) -> void:
	if main == null or not main.built:
		return
	_t += dt
	if not _started:
		if _t < 0.5:
			return
		_started = true
		if "lieux" in OS.get_cmdline_user_args():
			_places()
			get_tree().quit()
			return
		for a in OS.get_cmdline_user_args():
			if a.begins_with("sport="):
				GameMenu.sport = a.substr(6)
		main.menu.hide_all()
		Settings.q["ai_race"] = _lvl
		Settings.meteo = _meteo
		main.weather.set_level(_meteo)
		main.tour.begin(_n)
		main.start_race()
		return
	var race: Race = main.race
	var c: AiCrowd = main.crowd
	if main._dying:
		if not _was_dying:
			_deaths += 1
			print("  JOUEUR MORT manche %d" % (main.tour.heat + 1))
		_was_dying = true
		return
	_was_dying = false
	if main.mode != "race":
		print("SORTI DU MODE : ", main.mode)
		get_tree().quit(1)
		return
	if main.tour.heat != _heat or _race_t < 0.0:
		_new_heat()
	if "sargasses" in OS.get_cmdline_user_args():
		_weed_run(dt)
		return
	if race.phase == "finished" or main.tour.recorded:
		_wait += dt
		if _wait > 3.0:
			_end_heat()
		return
	_race_t += dt
	_pilot_player(minf(dt, 0.05))
	_watch(dt)
	if _race_t > MAX_S:
		print("  ABANDON : manche trop longue, bord %d, joueur en %s" % [race.leg, main.player.pos])
		get_tree().quit(1)

var _weed_c := Vector2.INF
var _weed_t := 0.0
var _weed_v: Array = []
var _weed_runs := 0
var _weed_fell := false
var _weed_in := 0.0           # s passées dans les algues
var _weed_st := {}            # états du joueur pendant la traversée

func _weed_run(dt: float) -> void:
	var w: Windsurfer = main.player
	var p := Vector2(w.pos.x, w.pos.z)
	var v := Vector2(w.vh.x, w.vh.z)
	_pp.set_goal(p + (main.race.headings[0] as Vector2) * 200.0)
	_pp.lazy = 0.0
	_pp.update(minf(dt, 0.05))
	_weed_t += dt
	if _weed_c == Vector2.INF:
		if _weed_t > (11.0 if _weed_runs == 0 else 7.0):
			_weed_c = p + v.normalized() * 45.0
			main.sargasses.clear_groups()
			var rng := RandomNumberGenerator.new()
			rng.seed = _weed_runs
			if not "temoin" in OS.get_cmdline_user_args():
				main.sargasses.add_group(_weed_c, 17.0, rng)
			if "plein" in OS.get_cmdline_user_args():
				var sg = main.sargasses
				sg._race.fill_rect(Rect2i(Vector2i((_weed_c - sg._org) / sg.PX) - Vector2i(12, 12), Vector2i(24, 24)), Color.WHITE)
			_weed_in = 0.0
			_weed_st = {}
			_weed_v = []
			_weed_fell = false
			_weed_t = 0.0
	elif p.distance_to(_weed_c) < 17.0:
		_weed_v.append(v.length())
		_weed_st[w.state] = true
		if main.sargasses.thick(p) >= main.sargasses.THICK:
			_weed_in += dt
		_weed_fell = _weed_fell or w.state == Windsurfer.S.FALL
	elif not _weed_v.is_empty() or _weed_t > 15.0:
		if not _weed_v.is_empty():
			print("SARGASSES : entrée %.1f m/s, minimum %.1f, perte %.0f %%, %.1f s dont %.1f dans les algues, états %s%s" % [_weed_v[0], _weed_v.min(), 100.0 * (1.0 - _weed_v.min() / _weed_v[0]), _weed_v.size() * dt, _weed_in, _weed_st.keys(), " (chute)" if _weed_fell else ""])
		_weed_runs += 1
		_weed_c = Vector2.INF
		_weed_t = 0.0
		if _weed_runs == 6:
			get_tree().quit()

func _new_heat() -> void:
	_heat = main.tour.heat
	_race_t = 0.0
	_t_l0 = 0.0
	_wait = 0.0
	_gk = -1
	_back0 = false
	_slow_t.clear()
	_pp = AiPilot.new()
	_pp.setup(main.player, main, 7 + _heat)
	_pp.style = "race"
	_pp.skill = _pskill
	_pp.configure()
	main.player.ai = _pp
	var kinds := {}
	for g in main.race.nature.groups:
		kinds[g.kind] = int(kinds.get(g.kind, 0)) + 1
	print("--- %s  %s  lieu voulu %s, obtenu %s  obstacles %s  longueur %.0f m  %d IA" % [main.race.heat, main.race.format, main.tour.venues[_heat][0], main.race.spot_name, kinds, main.race.course_len, main.crowd._active])

func _pilot_player(dt: float) -> void:
	var race: Race = main.race
	var pl := Vector2(main.player.pos.x, main.player.pos.z)
	var h0: Vector2 = race.headings[0]
	_pp.lazy = 0.0
	if race.phase == "prep":
		if race.countdown < 13.0 or (pl - race.start_c).dot(h0) > -60.0:
			_pp.set_goal(race.start_c + h0 * 80.0)
		else:
			_pp.set_goal(pl + Vector2(-h0.y, h0.x) * 50.0)
			_pp.lazy = 0.9
	else:
		_pp.set_goal(_round_goal(race, pl))
		if race.leg <= 0:
			var sd := (pl - race.start_c).dot(h0)
			if sd > 4.0 and _t_l0 > 0.0:
				_back0 = true
			if sd < -18.0:
				_back0 = false
			_t_l0 += dt
			if _back0:
				_pp.set_goal(race.start_c - h0 * 40.0)
	_pp.set_goal(race.nature.detour(pl, _pp.goal, 1.0))
	_pp.update(dt)

func _watch(dt: float) -> void:
	var c: AiCrowd = main.crowd
	for i in c._active:
		var w: Windsurfer = c.riders[i]
		var near := ""
		for g in main.race.nature.groups:
			if Vector2(w.pos.x, w.pos.z).distance_to(g.c) < float(g.r) + 4.0:
				near = g.kind
		var v: float = c._kin_v[i] if c._kin[i] else w.vh.length()
		var dn: bool = w.state == Windsurfer.S.FALL
		if dn and not bool(_down.get(i, false)):
			_total_down += 1
			if near != "":
				_downs[near] = int(_downs.get(near, 0)) + 1
		_down[i] = dn
		_slow_t[i] = float(_slow_t.get(i, 0.0)) + dt if near != "" and v < 1.5 else 0.0
		if float(_slow_t[i]) > 20.0:
			_stuck["%s manche %d (%s)" % [c.pilots[i].nick, _heat + 1, near]] = true

func _end_heat() -> void:
	var tour = main.tour
	var c: AiCrowd = main.crowd
	var row := []
	for id in tour.ranking():
		row.append("%s %d (+%d)" % ["JOUEUR" if id == -1 else c.pilots[id].nick, tour.points[id], tour.gained.get(id, 0)])
	print("  arrivée en %.0f s ; IA arrivées %d" % [main.race.elapsed, c.race_order.size()])
	print("  classement : ", ", ".join(row))
	var finished: bool = tour.last()
	_race_t = -1.0
	main._restart_now()
	if finished:
		print("BILAN : IA coincées %s ; chutes d'IA près d'un obstacle %s sur %d ; morts du joueur %d ; nouveau tournoi, manche %d, points %s" % [_stuck.keys(), _downs, _total_down, _deaths, tour.heat + 1, tour.points])
		get_tree().quit()

## Tous les lieux de manche avec les trois parcours, par les vents que le jeu peut tirer.
func _places() -> void:
	var r: Race = main.race
	var bad := 0
	for l in Terrain.PG_BRETAGNE.MANCHES:
		var row := "%-16s" % l[0]
		for f in ["downwind", "fig8", "foil"]:
			for w in [290, 300, 310]:
				Settings.wind_from_deg = float(w)
				r.format = f
				r.venue = {"name": l[0], "pos": l[1], "r": Terrain.PG_BRETAGNE.MANCHE_R, "nature": l[2]}
				r.spot_seed = 5
				r._place_course()
				r.nature.build(r, l[2], 5)
				var ok: bool = r.spot_name == l[0] and not r.nature.groups.is_empty()
				bad += 0 if ok else 1
				row += "  %s/%d %s %d obst." % [f, w, "oui" if ok else "NON", r.nature.groups.size()]
		print(row)
	print("LIEUX REFUSÉS : ", bad)
