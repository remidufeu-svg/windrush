extends Node
## Départs de course des IA et duels avec le joueur (banc headless).
##   godot --headless --fixed-fps 30 --path . res://tools/race_start_test.tscn -- [lvl=2] [fmt=downwind] [meteo=4] [n=6] [drive=1] [race_s=90]
## Pour chaque départ : distance à la ligne (m, < 0 = derrière) et vitesse de chaque IA au canon.
## drive=1 : le joueur est piloté (AiPilot) et suit le parcours ; on compte frôlements et duels.

var main: Node
var _t := 0.0
var _lvl := 2
var _fmt := "downwind"
var _meteo := 4
var _n := 6
var _drive := false
var _race_s := 25.0
var _run := 0
var _started := false
var _gun := false
var _after := 0.0
var _pp: AiPilot
var _all_d: Array = []
var _all_v: Array = []
var _ocs := 0
var _tot := 0
var _min_d := {}
var _close := 0
var _duels := {}
var _prev_duel := {}
var _msgs := {}
var _go_log := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("lvl="): _lvl = int(a.substr(4))
		elif a.begins_with("fmt="): _fmt = a.substr(4)
		elif a.begins_with("meteo="): _meteo = int(a.substr(6))
		elif a.begins_with("full="): _full = int(a.substr(5))
		elif a.begins_with("ai="): Settings.q["ai_n"] = int(a.substr(3))
		elif a.begins_with("n="): _n = int(a.substr(2))
		elif a.begins_with("drive="): _drive = a.substr(6) == "1"
		elif a.begins_with("race_s="): _race_s = float(a.substr(7))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _begin() -> void:
	main.menu.hide_all()
	Settings.q["ai_race"] = _lvl
	main.menu.race_format = _fmt
	main.weather.set_level(_meteo)
	main.start_race()
	main.crowd.dbg_full = _full
	main.race.countdown = Race.PREP_S
	_gun = false
	_after = 0.0
	_go_log.clear()
	var c: AiCrowd = main.crowd
	print("--- départ %d  format %s  vent %.0f nds  IA %d  recul joueur %.0f m" % [_run + 1, _fmt, Settings.wind_kts, c._active, main.race.spawn_back])
	for i in c._active:
		var m: Dictionary = c.mem[i]
		print("  %-7s skill %.2f  attente %.0f m  vise %.1f m derrière  lat %.0f" % [c.pilots[i].nick, c.pilots[i].skill, float(m.hover), float(m.off), float(m.lat)])
	if _drive and _pp == null:
		_pp = AiPilot.new()
		_pp.setup(main.player, main, 7)
		_pp.style = "race"
		_pp.skill = 0.75
		_pp.configure()
		main.player.ai = _pp

func _on_hud(text: String, _k: String) -> void:
	_msgs[text] = int(_msgs.get(text, 0)) + 1

var _full := -1
var _orb_y := {}
var _orb_acc := {}
var _orb_t := {}
var _orbits := 0
var _chk_n := 0
var _bad_side := {}
var _bad_rider := {}

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	if not _started:
		if _t < 0.5:
			return
		_started = true
		_begin()
		return
	var c: AiCrowd = main.crowd
	var race: Race = main.race
	var h0: Vector2 = race.headings[0]
	var perp := Vector2(-h0.y, h0.x)
	if _pp != null:
		var pl: Windsurfer = main.player
		var plp := Vector2(pl.pos.x, pl.pos.z)
		if race.phase == "prep":
			var side := (plp - race.start_c).dot(h0)
			if race.countdown < 13.0 or side > -60.0:
				_pp.set_goal(race.start_c + h0 * 80.0)
				_pp.lazy = 0.0
			else:
				_pp.set_goal(plp + perp * 50.0)
				_pp.lazy = 0.9
		else:
			_pp.lazy = 0.0
			_pp.set_goal(race._target_point())
		_pp.update(minf(delta, 0.05))
	for i in c._active:
		var wq: Windsurfer = c.riders[i]
		if not wq.visible or wq.state != Windsurfer.S.SAILING or wq.flip_anim > 0.0:
			continue
		_chk_n += 1
		var key := "kin" if c._kin[i] else "full"
		if absf(wq.twa) > 0.35 and absf(wq.twa) < 2.8:
			var ws := 1.0 if wq.twa >= 0.0 else -1.0
			var rs: float = wq.rig._side if "_side" in wq.rig else wq.side
			if signf(rs) != ws or signf(wq._vis_side) != ws:
				_bad_side[key] = int(_bad_side.get(key, 0)) + 1
				if int(_bad_side[key]) % 8 == 1:
					print("    BAD %s %s twa %.2f side %.0f rig %.0f vis %.0f pen %.2f pose %.2f v %.1f" % [wq.name, key, wq.twa, wq.side, rs, wq._vis_side, float(c._kin_pen[i]), float(c._kin_pose[i]) if "_kin_pose" in c else -1.0, wq.vf])
		if wq.rider.position.length() > 1.2:
			_bad_rider[key] = int(_bad_rider.get(key, 0)) + 1
	if race.phase == "prep":
		for i in c._active:
			if c.mem[i].go and not _go_log.has(i):
				_go_log[i] = race.countdown
				print("    %-7s se lance à %.1f s du top (t_need %.1f, %.0f m de la ligne, kin=%s)" % [c.pilots[i].nick, race.countdown, float(c.mem[i].get("t_need", 0.0)), -(Vector2(c.riders[i].pos.x, c.riders[i].pos.z) - race.start_c).dot(h0), str(c._kin[i])])
	if not _gun and race.phase != "prep":
		_gun = true
		var line := []
		for i in c._active:
			var w: Windsurfer = c.riders[i]
			var d := (Vector2(w.pos.x, w.pos.z) - race.start_c).dot(h0)
			var v := w.vh.length() * 1.944
			var vmax: float = c._polar(PI * 0.5, c.pilots[i]) * 1.944
			_all_d.append(d)
			_all_v.append(v / vmax)
			_tot += 1
			if d >= 0.0:
				_ocs += 1
			line.append("%s %+.1f m %.0f nds (%.0f%%)%s" % [c.pilots[i].nick, d, v, 100.0 * v / vmax, " kin" if c._kin[i] else ""])
		print("  CANON : ", ", ".join(line))
	if _gun and race.phase != "prep":
		_after += minf(delta, 0.05)
		if OS.get_cmdline_user_args().has("trace=1") and fmod(_after, 0.5) < minf(delta, 0.05):
			var w0: Windsurfer = c.riders[0]
			var lg0 := int(c.mem[0].leg)
			if lg0 >= 1 and lg0 <= race.gybe_marks.size():
				var k0 := lg0 - 1
				var mk0: Vector2 = race.gybe_marks[k0]
				var rl := Vector2(w0.pos.x, w0.pos.z) - mk0
				var hi: Vector2 = race.headings[k0]
				var ho: Vector2 = race.headings[k0 + 1] if k0 + 1 < race.headings.size() else -hi
				if rl.length() < 80.0:
					var gl: Vector2 = c.pilots[0].goal - mk0
					print("      TR t=%.1f leg%d kind %s side %d a %.0f b %.0f latin %.0f latout %.0f | goal a %.0f b %.0f | st %s back %s apex %s yaw %.2f twa %.2f v %.1f kin %s st %d" % [_after, lg0, race._kind(k0), race.mark_side(k0), rl.dot(hi), rl.dot(ho), -rl.dot(Vector2(-hi.y, hi.x)) * race.mark_side(k0), -rl.dot(Vector2(-ho.y, ho.x)) * race.mark_side(k0), gl.dot(hi), gl.dot(ho), str(c.mem[0].trk.get("stage", -1)), str(c.mem[0].back), str(c.mem[0].get("apex_ok", false)), w0.yaw, w0.twa, w0.vf, str(c._kin[0]), w0.state])
		for i in c._active:
			var wy: Windsurfer = c.riders[i]
			var key2 := str(i)
			var py: float = _orb_y.get(key2, wy.yaw)
			_orb_acc[key2] = float(_orb_acc.get(key2, 0.0)) + absf(wrapf(wy.yaw - py, -PI, PI))
			_orb_y[key2] = wy.yaw
			_orb_t[key2] = float(_orb_t.get(key2, 0.0)) + minf(delta, 0.05)
			if float(_orb_t[key2]) > 20.0:
				if float(_orb_acc[key2]) > 1.7 * TAU and float(c.mem[i].fin) < 0.0:
					_orbits += 1
					var lg := int(c.mem[i].leg)
					var dm := -1.0
					if lg >= 1 and lg <= race.gybe_marks.size():
						dm = Vector2(wy.pos.x, wy.pos.z).distance_to(race.gybe_marks[lg - 1])
					print("    TOURNE %s %.1f tours/20 s leg %d bouée à %.0f m kin=%s back=%s stage=%s" % [c.pilots[i].nick, float(_orb_acc[key2]) / TAU, lg, dm, str(c._kin[i]), str(c.mem[i].get("back", false)), str(c.mem[i].get("trk", {}).get("stage", -1))])
				_orb_acc[key2] = 0.0
				_orb_t[key2] = 0.0
		var pl2: Windsurfer = main.player
		for i in c._active:
			var dd: float = c.riders[i].pos.distance_to(pl2.pos)
			var was: float = _min_d.get(i, 99.0)
			if dd < 5.0 and was >= 5.0:
				_close += 1
			_min_d[i] = dd
			var du := str(c.mem[i].get("duel", ""))
			if du != str(_prev_duel.get(i, "")) and du != "":
				_duels[du] = int(_duels.get(du, 0)) + 1
				print("    t=%.0f %s duel %s (dist %.0f m)" % [_after, c.pilots[i].nick, du, dd])
			_prev_duel[i] = du
		if fmod(_after, 10.0) < minf(delta, 0.05) and _pp != null:
			var pf := Vector2(pl2.vh.x, pl2.vh.z).normalized()
			var row := []
			for i in c._active:
				var rel := Vector2(c.riders[i].pos.x - pl2.pos.x, c.riders[i].pos.z - pl2.pos.z)
				row.append("%s L%d %+.0f/%.0f rb%.2f" % [c.pilots[i].nick, int(c.mem[i].leg), rel.dot(pf), rel.length(), float(c._rb[i])])
			print("    t=%.0f joueur L%d %.0f nds | %s" % [_after, race.leg, pl2.vh.length() * 1.944, ", ".join(row)])
		if _after > _race_s:
			_run += 1
			if _run >= _n:
				_summary()
				get_tree().quit()
				return
			main.crowd.stop()
			main.race.stop()
			_begin()

func _summary() -> void:
	var inside := 0
	var vs := 0.0
	var sum_d := 0.0
	for k in _all_d.size():
		var d: float = _all_d[k]
		sum_d += d
		if d < -1.0 + 0.001 and d > -8.0 - 0.001 or (d <= -0.5 and d >= -8.5):
			inside += 1
		vs += float(_all_v[k])
	print("BILAN : %d départs IA, %d dans [-8.5, -0.5] m, %d volés, distance moyenne %.1f m, vitesse moyenne au canon %.0f %% du travers" % [_tot, inside, _ocs, sum_d / maxf(_tot, 1), 100.0 * vs / maxf(_tot, 1)])
	print("TOURNE EN ROND : %d fenêtres de 20 s" % _orbits)
	print("POSES : %d images IA vues, voile mauvais côté %s, rider décalé %s" % [_chk_n, str(_bad_side), str(_bad_rider)])
	if _drive:
		print("DUELS ", _duels, "  passages < 5 m : ", _close, "  messages ", _msgs)
