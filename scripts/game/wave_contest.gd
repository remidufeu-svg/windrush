class_name WaveContest
extends Node
## VAGUE : manche de 5 min dans les déferlantes du bord, notée comme en compétition.
## - Chaque vague surfée est notée sur 10 : bottom turns, cutbacks (top turns), aerials,
##   plus un peu pour la durée. Une chute sur la vague divise la note par deux.
## - Chaque saut hors vague est noté sur 10 : hauteur, rotations (backflip, hélico), figures.
## - Chaque figure freestyle (G + direction, voir FreestyleContest) est notée sur 10.
## - Total de manche = les 2 meilleures vagues + le meilleur saut + la meilleure figure
##   (sur 40). Record gardé. (remi : VAGUE et FREESTYLE ne font plus qu'un mode.)

signal message(text: String, kind: String)

const HEAT_S := 300.0
const SPAWN := Vector3(60.0, 0.0, -110.0)
const TURN_RATE := 0.55       # rad/s : au-dessus, on est dans un virage
const FACE_GRAD := 0.045      # pente de surface : on est sur une face de vague

var main: Node
var store: Disciplines
var active := false
var done := false
var left := HEAT_S
var best := 0.0
var last := 0.0
var rides: Array = []         # notes des vagues (sur 10)
var jumps: Array = []         # notes des sauts (sur 10)
var figures: Array = []       # notes des figures freestyle (sur 10)
const FIG_PTS_PER_10 := 1200.0   # points de figure (combo compris) pour un 10
var _warned := {}
# vague en cours
var riding := false
var ride_pts := 0.0
var ride_t := 0.0
var ride_moves: Array = []
var _ride_in := 0.0
var _off_t := 0.0
# virage en cours
var _turn := 0.0
var _turn_quiet := 0.0
var _turn_slope0 := 0.0
var _turn_vmax := 0.0
# saut en cours
var _air := false
var _air_wave := false
var _air_h := 0.0
var _air_rot := 0.0
var _air_spin := 0.0
var _air_score0 := 0
var _prev_state := 0

func setup(m: Node, s: Disciplines) -> void:
	main = m
	store = s
	best = float(store.rec("wave_free_best", 0.0))

func start() -> void:
	active = true
	done = false
	left = HEAT_S
	rides.clear()
	jumps.clear()
	figures.clear()
	_warned = {}
	_reset_ride()
	_air = false
	var key := UITheme.key_label(FreestyleContest.ACTION)
	message.emit("VAGUE  ·  5 min  ·  2 vagues + 1 saut + 1 figure (%s + direction)" % (key if key != "" else "G"), "info")

func stop() -> void:
	active = false

func spawn() -> Dictionary:
	# face aux vagues, un peu abattu, pour sortir vers le large
	var d: Vector2 = Settings.wind_to_dir()
	var p1 := Vector2(-d.y, d.x)
	var p := p1 if p1.y < 0.0 else -p1
	p = (p - Vector2(0.0, 0.6)).normalized()
	return {"pos": Terrain.PG_BRETAGNE.WAVE_SPAWN if Terrain.is_bretagne() else SPAWN, "yaw": atan2(-p.x, -p.y)}

func restart() -> void:
	if done:
		start()
		main.player.score = 0
	main.player.respawn(spawn())
	main.camera.reset()

func total() -> float:
	var r := rides.duplicate()
	r.sort()
	r.reverse()
	var j := jumps.duplicate()
	j.sort()
	j.reverse()
	var t := 0.0
	for i in mini(2, r.size()):
		t += float(r[i])
	if not j.is_empty():
		t += float(j[0])
	if not figures.is_empty():
		t += float(figures.max())
	return t

## Figure freestyle posée (appelée par FreestyleContest intégré).
func add_figure(_id: String, label: String, pts: float) -> void:
	if done or not active:
		return
	var s := clampf(pts / FIG_PTS_PER_10 * 10.0, 0.5, 10.0)
	figures.append(s)
	message.emit("%s : %.1f / 10" % [label, s], "good")

func update(dt: float, p: Windsurfer) -> void:
	if not active:
		return
	if not done:
		left = maxf(left - dt, 0.0)
		for mark in [60, 30, 10]:
			if left <= float(mark) and not _warned.has(mark):
				_warned[mark] = true
				message.emit("Plus que %d s" % mark, "info")
	var st: int = p.state
	var fwd := Vector3(-sin(p.yaw), 0.0, -cos(p.yaw))
	var ws: Vector4 = p._last_ws
	var slope_f := ws.y * fwd.x + ws.z * fwd.z
	var grad := Vector2(ws.y, ws.z).length()
	var spd := p.vh.length()
	if not done:
		_track_air(st, p)
		_track_ride(dt, st, p, slope_f, grad, spd)
	_prev_state = st
	if not done and left <= 0.0:
		_finish()

# --- Vagues ------------------------------------------------------------------------

func _reset_ride() -> void:
	riding = false
	ride_pts = 0.0
	ride_t = 0.0
	ride_moves = []
	_ride_in = 0.0
	_off_t = 0.0
	_turn = 0.0
	_turn_quiet = 0.0

func _track_ride(dt: float, st: int, p: Windsurfer, slope_f: float, grad: float, spd: float) -> void:
	var sailing := st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE
	if not riding:
		# on prend la vague : descente de face tenue au planing
		if sailing and slope_f < -0.05 and p.planing > 0.4:
			_ride_in += dt
			if _ride_in > 0.5:
				riding = true
				ride_t = 0.0
				ride_pts = 0.0
				ride_moves = []
				message.emit("Vague prise", "info")
		else:
			_ride_in = maxf(_ride_in - dt * 2.0, 0.0)
		return
	ride_t += dt
	if st == Windsurfer.S.FALL or st == Windsurfer.S.WATER:
		_close_ride(true)
		return
	if st == Windsurfer.S.AIR:
		return
	# virages : on cumule le cap tant que la planche tourne dans le même sens
	var r: float = p.yaw_rate
	if absf(r) > TURN_RATE and (signf(r) == signf(_turn) or _turn == 0.0):
		if _turn == 0.0:
			_turn_slope0 = slope_f
			_turn_vmax = 0.0
		_turn += r * dt
		_turn_vmax = maxf(_turn_vmax, spd)
		_turn_quiet = 0.0
	elif _turn != 0.0:
		_turn_quiet += dt
		if _turn_quiet > 0.2 or (absf(r) > TURN_RATE and signf(r) != signf(_turn)):
			_close_turn(slope_f)
	# fin de vague : plus de face sous la planche depuis 2 s
	if grad > FACE_GRAD or slope_f < -0.03:
		_off_t = 0.0
	else:
		_off_t += dt
		if _off_t > 2.0:
			_close_ride(false)

func _close_turn(slope_now: float) -> void:
	var ang := rad_to_deg(absf(_turn))
	_turn = 0.0
	_turn_quiet = 0.0
	if ang < 45.0 or _turn_vmax < 4.5:
		return
	var vk := clampf(_turn_vmax / 9.0, 0.5, 1.4)
	var ak := clampf(ang / 120.0, 0.4, 1.5)
	var nm := "CARVE"
	var pts := 0.6 * ak * vk
	if slope_now > 0.02 or (_turn_slope0 < -0.02 and slope_now >= -0.01):
		# on finit le virage en remontant la face : bottom turn
		nm = "BOTTOM TURN"
		pts = 1.4 * ak * vk
	elif slope_now < -0.02 and _turn_slope0 >= -0.01:
		# on repart vers le bas depuis le haut de la vague : cutback / top turn
		nm = "CUTBACK" if ang > 120.0 else "TOP TURN"
		pts = (1.9 if ang > 120.0 else 1.5) * ak * vk
	_add_move(nm, pts)

func _add_move(nm: String, pts: float) -> void:
	# la même manœuvre répétée sur une vague vaut de moins en moins
	var n := ride_moves.count(nm)
	pts *= [1.0, 0.7, 0.45, 0.3][mini(n, 3)]
	ride_moves.append(nm)
	ride_pts += pts
	message.emit("%s  +%.1f" % [nm, pts], "trick")

func ride_score() -> float:
	return clampf(ride_pts + minf(ride_t, 12.0) * 0.12, 0.0, 10.0)

func _close_ride(fell: bool) -> void:
	if _turn != 0.0:
		_close_turn(0.0)
	var s := ride_score()
	if fell:
		s *= 0.5
	_reset_ride()
	if s < 0.3:
		return
	rides.append(s)
	message.emit("Vague %.1f / 10%s" % [s, "  (chute)" if fell else ""], "good")

# --- Sauts ---------------------------------------------------------------------------

func _track_air(st: int, p: Windsurfer) -> void:
	if st == Windsurfer.S.AIR:
		if not _air:
			_air = true
			_air_wave = riding
			_air_h = 0.0
			_air_rot = 0.0
			_air_spin = 0.0
			_air_score0 = p.score
		_air_h = maxf(_air_h, p.pos.y - p.water_h)
		_air_rot = maxf(_air_rot, absf(p.air_rot))
		_air_spin = maxf(_air_spin, absf(p.air_spin))
		return
	if not _air:
		return
	_air = false
	var landed := st == Windsurfer.S.SAILING
	var turns := _air_rot / TAU
	var spins := _air_spin / TAU
	var style := p.score - _air_score0 > 0   # figures en l'air validées par le planchiste
	if _air_wave:
		# aerial : décollage sur la vague, compte dans la note de la vague
		if landed and _air_h > 0.4:
			var pts := 2.0 + _air_h * 0.6 + (2.0 if turns > 0.8 or spins > 0.8 else 0.0)
			_add_move("AERIAL" if turns < 0.8 and spins < 0.8 else "AERIAL 360", pts)
		elif not landed:
			_close_ride(true)
		return
	if not landed:
		message.emit("Saut raté", "warn")
		return
	if _air_h < 0.8:
		return
	var s := 1.5 + _air_h * 0.9
	if turns > 1.6:
		s += 6.0
	elif turns > 0.8:
		s += 3.5
	elif spins > 0.8:
		s += 2.5
	if style:
		s += 0.8
	s = clampf(s, 0.0, 10.0)
	jumps.append(s)
	message.emit("Saut %.1f / 10" % s, "good")

func _finish() -> void:
	if riding:
		_close_ride(false)
	done = true
	last = total()
	if last > best:
		best = last
		store.set_rec("wave_free_best", best)
		message.emit("%.2f / 40  ·  RECORD !" % last, "trick")
	else:
		message.emit("%.2f / 40  ·  record %.2f  ·  R : rejouer" % [last, best], "info")
	# bilan des FINS de la manche (session_bilan.gd) : après le message de résultat
	if main != null and main.get("bilan") != null:
		main.get_tree().create_timer(1.8, true, false, true).timeout.connect(func() -> void:
			if main != null and main.bilan != null and str(main.mode) != "menu":
				main.bilan.show_bilan("Vague", false))

func _top(arr: Array, n: int) -> Array:
	var r := arr.duplicate()
	r.sort()
	r.reverse()
	return r.slice(0, n)

func hud_data() -> Dictionary:
	var d := {"title": "vague et freestyle  ·  fin de manche" if done else "vague et freestyle", "hide_score": true}
	d["big"] = ("%.2f / 40" % last) if done else Disciplines.fmt_time(left)
	d["warn"] = not done and left < 10.0
	var lines: Array = []
	var trk := _top(rides, 2)
	var tj := _top(jumps, 1)
	var rs := "vagues  " + ("  ·  ".join(trk.map(func(v): return "%.1f" % v)) if not trk.is_empty() else "-")
	var js := "saut  " + ("%.1f" % tj[0] if not tj.is_empty() else "-")
	var fs := "figure  " + ("%.1f" % float(figures.max()) if not figures.is_empty() else "-")
	lines.append(rs + "     " + js + "     " + fs + "     total %.2f" % total())
	if riding:
		lines.append("sur la vague  %.1f / 10  ·  %s" % [ride_score(), " ".join(ride_moves.slice(-3)) if not ride_moves.is_empty() else "faites des bottom turns"])
	lines.append("record  %.2f / 40%s" % [best, "   ·   R : rejouer" if done else ""])
	d["lines"] = lines
	return d
