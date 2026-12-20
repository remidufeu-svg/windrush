extends Node
## Mode libre : IA qui viennent jiber autour du joueur (tâche "show" d'AiCrowd).
##   godot --headless --fixed-fps 30 --path . res://tools/show_test.tscn -- [meteo=5] [min=3] [still=1]
## Le joueur est piloté (AiPilot) en aller-retour entre les deux bouées (still=1 : il reste au travers).
## Bilan : jibes faits par les IA en frime (physique complète ou non), distance au joueur à chaque
## jibe, chutes, chutes du joueur.

var main: Node
var _t := 0.0
var _sim := 0.0
var _started := false
var _meteo := 5
var _minutes := 3.0
var _pp: AiPilot
var _to_b := true
var _prev := {}
var _jibes_full := 0
var _jibes_kin := 0
var _jd: Array = []
var _falls := 0
var _pl_falls := 0
var _pl_prev := -1
var _shows := 0
var _show_time := 0.0
var _prev_task := {}
var _prev_side := {}
var _next_print := 0.0
var _min_d := 1e9
var _noshow := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("meteo="):
			_meteo = int(a.substr(6))
		elif a == "noshow=1":
			_noshow = true
		elif a.begins_with("min="):
			_minutes = float(a.substr(4))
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
		main.start_free(_meteo)
		_pp = AiPilot.new()
		_pp.setup(main.player, main, 7)
		_pp.style = "free"
		_pp.skill = 0.8
		_pp.configure()
		_pp.jibe_only = true
		_pp.jump_rate = 0.0
		main.player.ai = _pp
		main.player.notify.connect(func(text: String, _k: String) -> void:
			if text.contains("percut") or text.contains("Collision") or text.contains("frôle"):
				print("  NOTIF t=%.0f %s" % [_sim, text]))
		return
	var dt := minf(delta, 0.05)
	_sim += dt
	var c: AiCrowd = main.crowd
	var pl: Windsurfer = main.player
	var plp := Vector2(pl.pos.x, pl.pos.z)
	var tgt: Vector2 = c.mark_b if _to_b else c.mark_a
	if plp.distance_to(tgt) < 40.0:
		_to_b = not _to_b
	_pp.set_goal(tgt)
	_pp.update(dt)
	if _noshow:
		c._show_cd = 1e9
	if pl.state == Windsurfer.S.FALL and _pl_prev != Windsurfer.S.FALL:
		_pl_falls += 1
		var nd := 1e9
		var who := ""
		for i in c._active:
			var dd := Vector2(c.riders[i].pos.x, c.riders[i].pos.z).distance_to(plp)
			if dd < nd:
				nd = dd
				who = "%s(%s)" % [c.pilots[i].nick, str(c.mem[i].get("task", ""))]
		print("  CHUTE joueur t=%.0f kind=%s IA la plus proche %s à %.1f m" % [_sim, str(pl.get("fall_kind")), who, nd])
	_pl_prev = pl.state
	var n_show := 0
	for i in c._active:
		var w: Windsurfer = c.riders[i]
		var task := str(c.mem[i].get("task", ""))
		if task == "show" and str(_prev_task.get(i, "")) != "show":
			_shows += 1
		_prev_task[i] = task
		var d := Vector2(w.pos.x, w.pos.z).distance_to(plp)
		if task == "show" and str(c.mem[i].ph) == "loop":
			n_show += 1
			_min_d = minf(_min_d, d)
			if w.state == Windsurfer.S.JIBE and _prev.get(i, -1) != Windsurfer.S.JIBE:
				_jibes_full += 1
				_jd.append(d)
			if c._kin[i] and _prev_side.has(i) and w.side != float(_prev_side[i]):
				_jibes_kin += 1
				_jd.append(d)
			if w.state == Windsurfer.S.FALL and _prev.get(i, -1) != Windsurfer.S.FALL:
				_falls += 1
		_prev[i] = w.state
		_prev_side[i] = w.side
	if n_show > 0:
		_show_time += dt
	if _sim >= _next_print:
		_next_print += 10.0
		var line := "t=%3.0f joueur %4.1f m/s" % [_sim, pl.vh.length()]
		for i in c._active:
			if str(c.mem[i].get("task", "")) == "show":
				var w: Windsurfer = c.riders[i]
				line += " | %s %s d=%.0f n=%d/%d %s v=%.1f" % [c.pilots[i].nick, str(c.mem[i].ph), Vector2(w.pos.x, w.pos.z).distance_to(plp), int(c.mem[i].n), int(c.mem[i].max), "kin" if c._kin[i] else "PHYS", w.vh.length()]
		print(line)
	if _sim >= _minutes * 60.0:
		_jd.sort()
		var med: float = _jd[_jd.size() / 2] if _jd.size() > 0 else -1.0
		print("BILAN %.0f s : frimes lancées %d, présence %.0f %% du temps, jibes IA physiques %d, cinématiques %d, distance médiane au joueur au jibe %.0f m (min passage %.1f m), chutes IA en frime %d, chutes joueur %d" % [_sim, _shows, 100.0 * _show_time / _sim, _jibes_full, _jibes_kin, med, _min_d, _falls, _pl_falls])
		print("distances jibes : ", _jd)
		get_tree().quit()
