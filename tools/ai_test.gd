extends Node
## Planchistes IA : simulation accélérée et bilan (figures, chutes, tours, course, coût CPU).
##   godot --headless --fixed-fps 30 --path . res://tools/ai_test.tscn -- free [meteo=4] [min=3]
##   godot --headless --fixed-fps 30 --path . res://tools/ai_test.tscn -- race [lvl=2] [fmt=downwind]
##   godot --fixed-fps 30 --path . --resolution 1600x900 res://tools/ai_test.tscn -- shots   (shots_ai/)

var main: Node
var _mode := "free"
var _t := 0.0
var _sim := 0.0
var _started := false
var _meteo := 4
var _minutes := 3.0
var _lvl := 2
var _fmt := "downwind"
var _tricks := {}
var _msgs := {}
var _falls := {}
var _prev_state := {}
var _us_acc := 0.0
var _us_n := 0
var _us_max := 0
var _next_print := 0.0
var _cam: Camera3D
var _shot_i := 0
var _trick_name := ""
var _tr_n := 0
var _tr_air := false
var _away := {}
var _away_hit := {}
var _back := {}
var _gun_seen := false
var _tacks := {}               # virements (physique) + passages face au vent (déplacement simplifié)
var _prev_twa := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("trick="):
			_mode = "trick"
			_trick_name = a.substr(6)
		if a in ["free", "race", "shots"]:
			_mode = a
		elif a.begins_with("meteo="):
			_meteo = int(a.substr(6))
		elif a.begins_with("min="):
			_minutes = float(a.substr(4))
		elif a.begins_with("lvl="):
			_lvl = int(a.substr(4))
		elif a.begins_with("fmt="):
			_fmt = a.substr(4)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	if not _started:
		if _t < 0.5:
			return
		_started = true
		_start()
		return
	_sim += minf(delta, 0.05)
	var c: AiCrowd = main.crowd
	if c.last_us > 0:
		_us_acc += c.last_us
		_us_n += 1
		_us_max = maxi(_us_max, c.last_us)
	for i in c._active:
		var w: Windsurfer = c.riders[i]
		var st := w.state
		if _prev_state.get(i, -1) != st and st == Windsurfer.S.FALL:
			_falls[i] = int(_falls.get(i, 0)) + 1
		if _prev_state.get(i, -1) != st and st == Windsurfer.S.TACK:
			_tacks[i] = int(_tacks.get(i, 0)) + 1
			print("  VIREMENT phys %s twa_prev=%.0f task=%s plan=%s" % [c.pilots[i].nick, rad_to_deg(float(_prev_twa.get(i, 0.0))), str(c.mem[i].get("task", "")), c.pilots[i]._plan])
		if c._kin[i] and _prev_twa.has(i) and signf(w.twa) != signf(float(_prev_twa[i])) and absf(w.twa) < 1.0:
			_tacks[i] = int(_tacks.get(i, 0)) + 1
			print("  VIREMENT kin %s twa %.0f -> %.0f turn=%s task=%s" % [c.pilots[i].nick, rad_to_deg(float(_prev_twa[i])), rad_to_deg(w.twa), str(c._kin_turn[i]), str(c.mem[i].get("task", ""))])
		_prev_twa[i] = w.twa
		_prev_state[i] = st
	if _mode == "race" and not _gun_seen and c.main.race.phase != "prep":
		_gun_seen = true
		var ocs := []
		var line := []
		for i in c._active:
			if c.mem[i].get("ocs", false):
				ocs.append(c.pilots[i].nick)
			var h0: Vector2 = c.main.race.headings[0]
			line.append("%.0f" % (Vector2(c.riders[i].pos.x, c.riders[i].pos.z) - c.main.race.start_c).dot(h0))
		print("CANON  OCS=", ocs, "  distance à la ligne (m, <0 = derrière) ", line)
	if _mode == "race":
		# demi-tours : l'IA s'éloigne franchement de son but pendant plus de 4 s
		for i in c._active:
			var w2: Windsurfer = c.riders[i]
			if float(c.mem[i].get("fin", -1.0)) >= 0.0 or c.main.race.phase == "prep":
				continue
			var tg: Vector2 = c._race_target(i)
			var to := (tg - Vector2(w2.pos.x, w2.pos.z)).normalized()
			var v2 := Vector2(w2.vh.x, w2.vh.z)
			var away := v2.length() > 1.5 and v2.normalized().dot(to) < -0.5
			_away[i] = float(_away.get(i, 0.0)) + minf(delta, 0.05) if away else 0.0
			if float(_away[i]) > 4.0 and not _away_hit.get(i, false):
				_away_hit[i] = true
				_back[i] = int(_back.get(i, 0)) + 1
				print("  DEMI-TOUR %s leg %d t=%.0f" % [c.pilots[i].nick, int(c.mem[i].leg), _sim])
			if float(_away[i]) == 0.0:
				_away_hit[i] = false
	if _mode == "shots":
		_shots()
		return
	if _mode == "trick":
		_trick_test()
		return
	if _sim >= _next_print:
		_next_print += 20.0
		_report(false)
	var end := _minutes * 60.0
	if _mode == "race":
		var all_done: bool = c.race_order.size() >= c._active
		if all_done or _sim > 60.0 * 12.0:
			_report(true)
			get_tree().quit()
	elif _sim > end:
		_report(true)
		get_tree().quit()

func _start() -> void:
	main.menu.hide_all()
	if _mode == "race":
		Settings.q["ai_race"] = _lvl
		main.menu.race_format = _fmt
		main.weather.set_level(_meteo)
		main.start_race()
		main.race.countdown = Race.PREP_S
	else:
		main.start_free(_meteo)
	var c: AiCrowd = main.crowd
	for i in c._active:
		c.riders[i].notify.connect(func(text: String, kind: String) -> void:
			var k := text.split("  ×")[0]
			if kind == "trick":
				_tricks[k] = int(_tricks.get(k, 0)) + 1
			else:
				_msgs[k] = int(_msgs.get(k, 0)) + 1)
	print("START mode=", _mode, " vent=", Settings.wind_kts, " nds  IA=", c._active)
	for i in c._active:
		var p: AiPilot = c.pilots[i]
		var g: Dictionary = c.riders[i].gear_over
		print("  %-8s %-6s skill %.2f  voile %.1f %-7s planche %-7s  %d kg  over %+.0f%%" % [p.nick, p.style, p.skill,
			float(g.sail_m2), g.sail_model, g.board_model, int(g.rider_kg), float(g.over) * 100.0])
	if _mode == "free":
		print("  bouées A=", c.mark_a, " B=", c.mark_b, " dist=", c.mark_a.distance_to(c.mark_b))

func _report(final: bool) -> void:
	var c: AiCrowd = main.crowd
	print("--- t=%.0f s  tick IA moyen %.2f ms  max %.2f ms  (physique %.2f ms, visuel %.2f ms par image)" % [_sim, _us_acc / maxf(_us_n, 1) / 1000.0, _us_max / 1000.0,
		c.us_step / maxf(_us_n, 1) / 1000.0, c.us_vis / maxf(_us_n, 1) / 1000.0])
	for i in c._active:
		var w: Windsurfer = c.riders[i]
		var p: AiPilot = c.pilots[i]
		var m: Dictionary = c.mem[i]
		var extra := ""
		if _mode == "race":
			extra = "leg %d fin %.0f" % [int(m.leg), float(m.fin)]
		else:
			extra = "%s laps %d" % [str(m.task), int(m.get("laps", 0))]
		print("  %-8s %-10s %5.1f nds  twa %4.0f  plan %.1f  chutes %d  %s  goal %.0f m  pos (%.0f, %.0f)" % [p.nick, w.state_name(),
			w.vh.length() * Windsurfer.MS_TO_KTS, rad_to_deg(w.twa), w.planing, int(_falls.get(i, 0)), extra,
			p.pos2().distance_to(p.goal), w.pos.x, w.pos.z])
	if final:
		print("FIGURES ", _tricks)
		print("MESSAGES ", _msgs)
		var ts := {}
		for i in c._active:
			for k in c.pilots[i].trick_stats:
				ts[k] = int(ts.get(k, 0)) + int(c.pilots[i].trick_stats[k])
		print("TENTATIVES ", ts)
		if _mode == "race":
			var names: Array = []
			for i in c.race_order:
				names.append("%s %.0f s" % [c.pilots[i].nick, float(c.mem[i].fin)])
			print("ARRIVÉE ", names)
			print("DEMI-TOURS ", _back)
		print("VIREMENTS ", _tacks)

var _shot_wait := 0.0
var _shot_cd := 0

## Rendus : simulation accélérée entre deux captures (le rendu logiciel est lent).
func _shots() -> void:
	var c: AiCrowd = main.crowd
	if _shot_cd > 0:
		_shot_cd -= 1
		if _shot_cd == 0:
			var dir := ProjectSettings.globalize_path("res://shots_ai")
			DirAccess.make_dir_recursive_absolute(dir)
			get_viewport().get_texture().get_image().save_png(dir.path_join("ai_%d.png" % _shot_i))
			print("CAPTURE ", _shot_i, " t=", _sim)
			_shot_i += 1
			if _shot_i >= 4:
				get_tree().quit()
		return
	# accélère : plusieurs pas de simulation par image rendue
	for k in 5:
		main.time_s += 0.05
		main.wind.t = main.time_s
		main.player.tick(0.05)
		c.tick(0.05)
		_sim += 0.05
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 4000.0
		_cam.fov = 50.0
		add_child(_cam)
		_cam.make_current()
	var want := -1
	match _shot_i:
		0:
			# vue large du circuit depuis la bouée du bord, vers celle du large
			if _sim > 30.0:
				var a3 := Vector3(c.mark_a.x, 0.0, c.mark_a.y)
				var b3 := Vector3(c.mark_b.x, 0.0, c.mark_b.y)
				var d := (b3 - a3).normalized()
				var side := Vector3(-d.z, 0, d.x)
				_cam.global_position = a3 - d * 40.0 + side * 25.0 + Vector3(0, 9.0, 0)
				_cam.look_at(a3 + d * 160.0, Vector3.UP)
				_shot_cd = 3
			return
		1, 2:
			# une IA en pleine figure (looping de préférence), sinon en l'air
			for i in c._active:
				var w: Windsurfer = c.riders[i]
				if w.state == Windsurfer.S.AIR and w.pos.y - w.water_h > 1.4:
					if absf(w.air_rot) > 2.0 or (_sim > 140.0 + 60.0 * (_shot_i - 1)) or w._tt > 0.6 or w._fo1 > 0.6:
						want = i
						break
		3:
			var best := 0
			for i in c._active:
				if c.riders[i].vh.length() > c.riders[best].vh.length():
					best = i
			want = best
	if want < 0:
		return
	var w2: Windsurfer = c.riders[want]
	var fw := Vector3(-sin(w2.yaw), 0, -cos(w2.yaw))
	var rt := Vector3(cos(w2.yaw), 0, -sin(w2.yaw)) * w2.side
	_cam.global_position = w2.pos + fw * 6.0 + rt * 13.0 + Vector3(0, 2.2, 0)
	_cam.global_position.y = maxf(_cam.global_position.y, main.waves.sample(_cam.global_position.x, _cam.global_position.z, main.time_s).x + 1.2)
	_cam.look_at(w2.pos + Vector3(0, 1.6, 0), Vector3.UP)
	main.camera.global_position = _cam.global_position
	print("CIBLE vis=", w2.rider.visible, " tier=", c._tier[want], "  ", c.pilots[want].nick, " ", w2.state_name(), " rot=", w2.air_rot)
	_shot_cd = 2

## Figure forcée : une IA au planing décolle (vy imposé), on trace le vol.
func _trick_test() -> void:
	var c: AiCrowd = main.crowd
	var w: Windsurfer = c.riders[0]
	var p: AiPilot = c.pilots[0]
	if _sim < 6.0:
		return
	if w.state == Windsurfer.S.AIR:
		_tr_air = true
		var wet := w._sail_wet(main.time_s)
		print("  air t=%.2f h=%.2f vy=%.2f rot=%.2f pitch=%.2f spin=%.2f ud=%.1f lr=%.1f wet=%.2f tl=%.2f tt=%.2f fo=%.2f/%.2f" % [w.air_time,
			w.pos.y - w.water_h, w.vy, w.air_rot, w.pitch, w.air_spin, p.arrow_ud, p.arrow_lr, wet.x, p._t_land(), w._tt, w._fo1, w._fo2])
		return
	if _tr_air:
		_tr_air = false
		print("FIN ", w.state_name(), " ", p.trick_stats)
		_tr_n += 1
		if _tr_n >= 3:
			get_tree().quit()
		return
	if w.state == Windsurfer.S.SAILING and w.planing > 0.8 and w.vf > 7.0 and fmod(_sim, 4.0) < 0.05:
		p.repertoire = [_trick_name]
		p.skill = 0.95
		w.vy = float(OS.get_environment("VY")) if OS.get_environment("VY") != "" else 6.0
		w._take_off()
		print("DÉCOLLE ", _trick_name, " vf=", w.vf, " vy=", w.vy)
	elif w.state != Windsurfer.S.SAILING and w.state != Windsurfer.S.AIR and fmod(_sim, 2.0) < 0.05:
		w.dbg_up()
		w.dbg_plane()
