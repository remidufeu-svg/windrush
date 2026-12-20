extends Node
## Course complète contre les IA avec le joueur piloté (banc headless) : est-ce disputé ?
##   godot --headless --fixed-fps 30 --path . res://tools/race_duel_test.tscn -- [lvl=2] [fmt=classic] [meteo=4] [n=3] [pskill=0.6] [ai=5]
## Mesure : écart (m) entre le joueur et chaque IA toutes les 5 s, part du temps avec au moins
## une IA à moins de 30 m, dépassements joueur/IA, chutes, dévent, classement et écarts à l'arrivée.

var main: Node
var _t := 0.0
var _lvl := 2
var _fmt := "classic"
var _meteo := 4
var _n := 3
var _pskill := 0.6
var _run := 0
var _started := false
var _pp: AiPilot
var _race_t := 0.0
var _near_t := 0.0
var _tot_t := 0.0
var _prev_lead := {}
var _passes := 0
var _passed := 0
var _sh_t := 0.0
var _falls := 0
var _msgs := {}
var _ranks: Array = []
var _gaps: Array = []
var _sample := 0.0
var _flips := 0
var _back0 := false
var _mind := {}
var _full := -1
var _trace := false
var _tr_t := 0.0
var _pend := {}
var _mk_min: Array = []
var _mk_flips: Array = []
var _mk_leg := {}
var _t_l0 := 0.0
var _short := 0
var _boards: Array = []
var _side := {}
var _bt := {}
var _yr_max := 0.0
var _yr_hist := [0, 0, 0, 0]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("lvl="): _lvl = int(a.substr(4))
		elif a.begins_with("fmt="): _fmt = a.substr(4)
		elif a.begins_with("meteo="): _meteo = int(a.substr(6))
		elif a.begins_with("n="): _n = int(a.substr(2))
		elif a.begins_with("pskill="): _pskill = float(a.substr(7))
		elif a == "trace=1": _trace = true
		elif a.begins_with("full="): _full = int(a.substr(5))
		elif a.begins_with("ai="): Settings.q["ai_n"] = int(a.substr(3))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _begin() -> void:
	main.menu.hide_all()
	Settings.q["ai_race"] = _lvl
	Settings.meteo = _meteo
	main.menu.race_format = _fmt
	main.weather.set_level(_meteo)
	main.start_race()
	main.crowd.dbg_full = _full
	main.race.countdown = Race.PREP_S
	_race_t = 0.0
	_back0 = false
	_t_l0 = 0.0
	_prev_lead.clear()
	_sample = 0.0
	if _pp == null:
		_pp = AiPilot.new()
		_pp.setup(main.player, main, 7 + _run)
		_pp.style = "race"
		_pp.skill = _pskill
		_pp.configure()
		main.player.ai = _pp
	print("--- course %d  %s  vent %.0f nds  niveau %d  IA %d  pilote joueur %.2f" % [_run + 1, _fmt, Settings.wind_kts, _lvl, main.crowd._active, _pskill])

func _on_note(text: String, _k := "") -> void:
	_msgs[text] = int(_msgs.get(text, 0)) + 1

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	var dt := minf(delta, 0.05)
	if not _started:
		if _t < 0.5:
			return
		_started = true
		_begin()
		return
	var c: AiCrowd = main.crowd
	var race: Race = main.race
	var pl: Windsurfer = main.player
	var plp := Vector2(pl.pos.x, pl.pos.z)
	var h0: Vector2 = race.headings[0]
	if race.phase == "prep":
		var side := (plp - race.start_c).dot(h0)
		if race.countdown < 13.0 or side > -60.0:
			_pp.set_goal(race.start_c + h0 * 80.0)
			_pp.lazy = 0.0
		else:
			_pp.set_goal(plp + Vector2(-h0.y, h0.x) * 50.0)
			_pp.lazy = 0.9
	else:
		_pp.lazy = 0.0
		_pp.set_goal(_round_goal(race, plp))
		# ligne pas franchie dans les règles (parti trop tôt ou passé à côté) : on revient derrière
		if race.leg <= 0:
			var sd := (plp - race.start_c).dot(h0)
			if sd > 4.0 and _t_l0 > 0.0:
				_back0 = true
			if sd < -18.0:
				_back0 = false
			_t_l0 += dt
			if _back0:
				_pp.set_goal(race.start_c - h0 * 40.0)
	_pp.update(dt)
	if race.phase == "prep":
		return
	_race_t += dt
	var n := race.headings.size()
	var pl_tgt: Vector2 = race.start_c if race.leg <= 0 else (race.finish_c if race.leg >= n else race.gybe_marks[race.leg - 1])
	var pl_prog := float(race.leg) * 400.0 - plp.distance_to(pl_tgt)
	var finished: bool = race.phase != "racing" and race.phase != "ocs"
	if not finished:
		_tot_t += dt
		var near := false
		for i in c._active:
			if c.riders[i].pos.distance_to(pl.pos) < 30.0:
				near = true
		if near:
			_near_t += dt
		if float(c.get("_pl_shadow") if c.get("_pl_shadow") != null else 0.0) > 0.02:
			_sh_t += dt
		for i in c._active:
			if float(c.mem[i].fin) >= 0.0:
				continue
			var pr := float(int(c.mem[i].leg)) * 400.0 - Vector2(c.riders[i].pos.x, c.riders[i].pos.z).distance_to(c._race_target(i))
			var lead := pr - pl_prog
			if _prev_lead.has(i) and signf(lead) != signf(float(_prev_lead[i])) and absf(lead) < 40.0:
				if lead < 0.0: _passes += 1
				else: _passed += 1
			_prev_lead[i] = lead
		# changements de bord des IA (cinématiques et physiques), longueur des bords, vitesse de rotation
		for i in c._active:
			var wi: Windsurfer = c.riders[i]
			if float(c.mem[i].fin) >= 0.0:
				continue
			_bt[i] = float(_bt.get(i, 0.0)) + dt
			if _pend.has(i):
				var pd: Dictionary = _pend[i]
				pd.t += dt
				pd.mx = maxf(pd.mx, absf(wi.twa))
				pd.mn = minf(pd.mn, absf(wi.twa))
				if pd.t > 9.0:
					_mk_flips.append([pd.a, pd.d, float(pd.mx) > 2.35 and float(pd.mn) > 0.9])
					_pend.erase(i)
			if _trace and i == 0 and int(c.mem[0].leg) >= 1 and int(c.mem[0].leg) < race.headings.size():
				_tr_t += dt
				var kk := int(c.mem[0].leg) - 1
				var mkq: Vector2 = race.gybe_marks[kk]
				var relq := Vector2(wi.pos.x, wi.pos.z) - mkq
				if relq.length() < 80.0 and _tr_t > 0.5:
					_tr_t = 0.0
					var hq: Vector2 = race.headings[kk]
					print("      TR k%d t=%.0f a=%.0f lat=%.0f twa=%.0f side=%.0f v=%.1f st=%d m=%s" % [kk, _race_t, relq.dot(hq), relq.dot(Vector2(-hq.y, hq.x)), rad_to_deg(wi.twa), wi.side, wi.vf, int(c.mem[0].get("trk", {}).get("stage", -1)), str(c.mem[0].get("man", ""))])
			var lg := int(c.mem[i].leg)
			var nn := race.headings.size()
			if lg >= 1 and lg < nn and race._kind(lg - 1) != "gate":
				var mkp: Vector2 = race.gybe_marks[lg - 1]
				var dm := Vector2(wi.pos.x, wi.pos.z).distance_to(mkp)
				var key2 := "%d_%d" % [i, lg]
				_mind[key2] = minf(float(_mind.get(key2, 1e9)), dm)
				if _side.has(i) and float(_side[i]) != wi.side and dm < 140.0:
					var hin: Vector2 = race.headings[lg - 1]
					var aa := (Vector2(wi.pos.x, wi.pos.z) - mkp).dot(hin)
					_pend[i] = {"t": 0.0, "mx": absf(wi.twa), "mn": absf(wi.twa), "a": aa, "d": dm}
			if _side.has(i) and float(_side[i]) != wi.side:
				_flips += 1
				_boards.append(float(_bt[i]))
				if float(_bt[i]) < 10.0:
					_short += 1
				_bt[i] = 0.0
			_side[i] = wi.side
			if c._kin[i] and "_kin_yr" in c:
				var yr := absf(float(c._kin_yr[i]))
				_yr_max = maxf(_yr_max, yr)
				_yr_hist[0 if yr < 0.05 else (1 if yr < 0.3 else (2 if yr < 0.8 else 3))] += 1
		_sample += dt
		if _sample >= 10.0:
			_sample = 0.0
			var row := []
			for i in c._active:
				if _prev_lead.has(i):
					row.append("%s %+.0f%s" % [c.pilots[i].nick, float(_prev_lead[i]), " F" if ("_kin_fall" in c and float(c._kin_fall[i]) > 0.0) else ""])
			print("    t=%3.0f L%d %4.1f nds | %s" % [_race_t, race.leg, pl.vh.length() * 1.944, ", ".join(row)])
	if finished or _race_t > 600.0:
		var pr2: Dictionary = c.player_rank()
		var t_pl := _race_t
		var fins := []
		for i in c._active:
			fins.append(float(c.mem[i].fin))
		fins.sort()
		var rank := 1
		for f in fins:
			if f >= 0.0 and f < race.elapsed - 0.01:
				rank += 1
		print("  ARRIVÉE joueur %s  temps %.0f s  place %d/%d  IA : %s  rank() %s" % ["oui" if finished else "NON", race.elapsed, rank, c._active + 1, ", ".join(fins.map(func(f): return "%.0f" % f)), str(pr2)])
		_ranks.append(rank)
		var g := []
		for f in fins:
			if f >= 0.0:
				g.append(f - race.elapsed)
		_gaps.append(g)
		_run += 1
		if _run >= _n:
			_summary()
			get_tree().quit()
			return
		c.stop()
		race.stop()
		_begin()

func _summary() -> void:
	print("BILAN niveau %d : places %s  écarts à l'arrivée (s, < 0 = IA devant) %s" % [_lvl, str(_ranks), str(_gaps)])
	_boards.sort()
	var med: float = _boards[_boards.size() / 2] if _boards.size() > 0 else 0.0
	print("  MANOEUVRES IA %d, bords < 10 s %d, bord médian %.0f s ; rotation cinématique max %.2f rad/s, histo %s" % [_flips, _short, med, _yr_max, str(_yr_hist)])
	var mins: Array = _mind.values()
	mins.sort()
	var med_m: float = mins[mins.size() / 2] if mins.size() > 0 else 0.0
	var graze := 0
	for v in mins:
		if float(v) < 6.0: graze += 1
	var early := 0
	var jb := 0
	for fl in _mk_flips:
		if float(fl[0]) < -12.0: early += 1
		if bool(fl[2]): jb += 1
	print("  BOUEES : passages %d, distance mini médiane %.1f m, < 6 m : %d ; changements de bord à < 140 m : %d (empannages %d, virements %d), > 12 m AVANT la bouée : %d" % [mins.size(), med_m, graze, _mk_flips.size(), jb, _mk_flips.size() - jb, early])
	print("  flips (a le long du bord, m ; dist bouée) : %s" % str(_mk_flips.slice(0, 24).map(func(fl): return "%.0f/%.0f%s" % [fl[0], fl[1], "J" if fl[2] else "T"])))
	print("  temps avec une IA à < 30 m : %.0f %%   dépassements par le joueur %d, subis %d   dévent subi %.0f s" % [100.0 * _near_t / maxf(_tot_t, 0.1), _passes, _passed, _sh_t])

var _back := false
var _apex_ok := false
var _gk := -1

## But du joueur piloté : contournement des bouées avec la même règle que le jeu (comme les IA).
func _round_goal(race: Race, pp: Vector2) -> Vector2:
	var n := race.headings.size()
	if race.leg <= 0:
		return race.start_c + race.headings[0] * 80.0
	if race.leg >= n:
		var hl: Vector2 = race.headings[n - 1]
		return race._target_point() + hl * 40.0
	var k := race.leg - 1
	if k != _gk:
		_gk = k
		_back = false
		_apex_ok = false
	var mk: Vector2 = race.gybe_marks[k]
	var rel := pp - mk
	var rr := 10.0
	if race._kind(k) == "gate":
		var sd := rel.dot(race._t)
		return mk - race._t * 20.0 if sd > 30.0 else mk + race._t * 60.0
	var sgn := float(race.mark_side(k))
	var h_in: Vector2 = race.headings[k]
	var h_out: Vector2 = race.headings[k + 1] if k + 1 < n else -h_in
	var r_in := Vector2(-h_in.y, h_in.x)
	var r_out := Vector2(-h_out.y, h_out.x)
	var a := rel.dot(h_in)
	var bo := rel.dot(h_out)
	var stg := int(race._trk.get("stage", 0)) if int(race._trk.get("k", -1)) == k else 0
	if not _back and ((stg == 0 and a > 6.0) or (stg == 1 and bo > 6.0)):
		_back = true
	if _back:
		if stg == 0:
			if a < -12.0: _back = false
			return mk - h_in * 22.0 - r_in * sgn * rr
		if bo < -12.0: _back = false
		return mk - h_out * 22.0 - r_out * sgn * rr
	if stg == 0:
		return mk - r_in * sgn * rr + h_in * 10.0
	var apex := mk + (h_in - h_out).normalized() * rr if h_in.dot(h_out) < -0.3 else Vector2.INF
	var far_side := rel.dot(-r_out * sgn) > rr * 0.25
	if apex != Vector2.INF and not _apex_ok and pp.distance_to(apex) > 7.0 and not far_side:
		return apex
	_apex_ok = true
	return mk - r_out * sgn * rr + h_out * 35.0
