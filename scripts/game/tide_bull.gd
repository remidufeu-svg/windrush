class_name TideBullChallenge
extends Node
## TIDE BULL CHALLENGE (remi, 23 déc.) : manche de 4 min dans la zone TIDE BULL de Port Gwen,
## entourée de grosses bouées gonflables, en pleine tempête (36 nds, grosse houle, déferlantes).
## - Seuls les points gagnés DANS la zone comptent (sauts, figures G + direction, surf de vague,
##   combos) : ce que le planchiste marque dehors est perdu.
## - BULL PASS : frôler une bouée géante à plus de 8 m/s sans la toucher rapporte 200 points
##   (une fois par bouée toutes les 12 s). Les bouées du centre sont là pour ça.
## - Quatre médailles (BRONZE, ARGENT, OR, TIDE BULL) qui paient des FINS en fin de manche.
## - Record gardé dans Disciplines ("tidebull_best"). Même interface que WaveContest.

signal message(text: String, kind: String)

const TideBuoy := preload("res://scripts/world/tide_buoy.gd")
const Wallet := preload("res://scripts/core/wallet.gd")

const HEAT_S := 240.0
const PASS_SPEED := 8.0          # m/s mini pour un BULL PASS
const PASS_NEAR := 4.5           # m au-delà du flanc de la bouée
const PASS_PTS := 200
const PASS_CD := 12.0
## [points, nom, FINS] : réglable, à ajuster d'après les scores réels.
const MEDALS := [[2500, "BRONZE", 300], [6000, "ARGENT", 800], [12000, "OR", 1800], [20000, "TIDE BULL", 4000]]

var main: Node
var store: Disciplines
var active := false
var done := false
var left := HEAT_S
var best := 0.0
var last := 0.0
var zone_pts := 0                # points de figures marqués dans la zone
var bonus_pts := 0               # BULL PASS
var lost_pts := 0                # points marqués hors zone (perdus)
var passes := 0
var fins_won := 0
var inside := true
var _score_prev := 0
var _warned := {}
var _pass_cd := {}
var _medal := -1
var _out_msg := 0.0

func setup(m: Node, s: Disciplines) -> void:
	main = m
	store = s
	best = float(store.rec("tidebull_best", 0.0))

func start() -> void:
	active = true
	done = false
	left = HEAT_S
	zone_pts = 0
	bonus_pts = 0
	lost_pts = 0
	passes = 0
	fins_won = 0
	inside = true
	_warned = {}
	_pass_cd = {}
	_medal = -1
	_out_msg = 0.0
	_score_prev = 0
	var par = _parcours()
	if par != null and not par.passed.is_connected(_on_parcours):
		par.passed.connect(_on_parcours)
	message.emit("TIDE BULL CHALLENGE  ·  4 min  ·  les points comptent dans la zone", "info")

## Anneaux : comptes comme des BULL PASS (les points arrivent deja par le score du planchiste).
func _on_parcours(kind: String, _pts: int) -> void:
	if active and not done and inside and kind == "anneau":
		passes += 1

func stop() -> void:
	active = false

## Départ au bord de la zone, en travers du vent : on la traverse en prenant de la vitesse.
func spawn() -> Dictionary:
	if _parcours() != null:
		return _parcours().spawn()
	var d: Vector2 = Settings.wind_to_dir()
	var p1 := Vector2(-d.y, d.x)
	var cross := p1 if p1.y < 0.0 else -p1
	var pos := TideBuoy.ZONE_C - cross * (TideBuoy.ZONE_R - 40.0)
	return {"pos": Vector3(pos.x, 0.0, pos.y), "yaw": atan2(-cross.x, -cross.y)}

func restart() -> void:
	if done:
		start()
		main.player.score = 0
	main.player.respawn(spawn())
	main.camera.reset()

func total() -> int:
	return zone_pts + bonus_pts

## Parcours de la map Bretagne (anneaux, sauts) ; null sur Port Gwen : la zone reste le cercle.
func _parcours():
	var props = main.get("props") if main != null else null
	return props.get("parcours") if props != null else null

func _in_zone(c: Vector2) -> bool:
	var par = _parcours()
	if par != null:
		return par.in_zone(c, 3.0)
	return c.distance_to(TideBuoy.ZONE_C) < TideBuoy.ZONE_R - 3.0

func zone_dist(p: Windsurfer) -> float:
	if _parcours() != null:
		return Vector2(p.pos.x, p.pos.z).distance_to(_parcours().zone_center())
	return Vector2(p.pos.x, p.pos.z).distance_to(TideBuoy.ZONE_C)

func update(dt: float, p: Windsurfer) -> void:
	if not active:
		return
	var c := Vector2(p.pos.x, p.pos.z)
	var now_in := _in_zone(c)
	var sc: int = p.score
	if sc < _score_prev:
		_score_prev = sc            # score remis à zéro (départ, rejouer)
	var ds := sc - _score_prev
	_score_prev = sc
	if done:
		return
	left = maxf(left - dt, 0.0)
	for mark in [60, 30, 10]:
		if left <= float(mark) and not _warned.has(mark):
			_warned[mark] = true
			message.emit("Plus que %d s" % mark, "info")
	if now_in != inside:
		inside = now_in
		message.emit("Zone TIDE BULL" if inside else "Hors zone : les points ne comptent pas", "info" if inside else "warn")
	_out_msg = maxf(_out_msg - dt, 0.0)
	if ds > 0:
		if inside:
			zone_pts += ds
		else:
			lost_pts += ds
			if _out_msg <= 0.0:
				_out_msg = 5.0
				message.emit("Hors zone : points perdus", "warn")
	_passes(dt, p, c)
	_check_medal()
	if left <= 0.0:
		_finish()

## BULL PASS : frôler une bouée géante à pleine vitesse, sans la toucher.
func _passes(dt: float, p: Windsurfer, c: Vector2) -> void:
	var props = main.get("props")
	var tide = props.get("tide") if props != null else null
	if tide == null:
		return
	for k in _pass_cd.keys():
		_pass_cd[k] = float(_pass_cd[k]) - dt
	var st: int = p.state
	if (st != Windsurfer.S.SAILING and st != Windsurfer.S.JIBE) or p.vh.length() < PASS_SPEED:
		return
	var list: Array = tide.list
	for i in list.size():
		var b: Dictionary = list[i]
		if b.get("out", false):
			continue
		var d := c.distance_to((b.pos as Vector2) + (b.off as Vector2))
		if d < TideBuoy.HALF_W + 0.6 or d > TideBuoy.HALF_W + PASS_NEAR:
			continue
		if float(_pass_cd.get(i, 0.0)) > 0.0:
			continue
		_pass_cd[i] = PASS_CD
		passes += 1
		bonus_pts += PASS_PTS
		message.emit("BULL PASS  +%d" % PASS_PTS, "trick")

func _check_medal() -> void:
	var t := total()
	for i in MEDALS.size():
		if t >= int(MEDALS[i][0]) and i > _medal:
			_medal = i
			message.emit("%s  ·  %d pts" % [str(MEDALS[i][1]), int(MEDALS[i][0])], "good")

func medal_of(pts: int) -> int:
	var m := -1
	for i in MEDALS.size():
		if pts >= int(MEDALS[i][0]):
			m = i
	return m

func _finish() -> void:
	done = true
	last = float(total())
	var m := medal_of(total())
	if m >= 0:
		fins_won = int(MEDALS[m][2])
		Wallet.add(fins_won)
	var medal := ("  ·  " + str(MEDALS[m][1]) + "  +%d FINS" % fins_won) if m >= 0 else ""
	if last > best:
		best = last
		store.set_rec("tidebull_best", best)
		message.emit("%d pts%s  ·  RECORD !" % [int(last), medal], "trick")
	else:
		message.emit("%d pts%s  ·  record %d  ·  R : rejouer" % [int(last), medal, int(best)], "info")
	# bilan des FINS de la manche (session_bilan.gd), après le message de résultat
	if main != null and main.get("bilan") != null:
		main.get_tree().create_timer(1.8, true, false, true).timeout.connect(func() -> void:
			if main != null and main.bilan != null and str(main.mode) != "menu":
				main.bilan.show_bilan("Tide Bull", false))

func hud_data() -> Dictionary:
	var d := {"title": "tide bull challenge", "hide_score": true}
	d["big"] = ("%d pts" % int(last)) if done else Disciplines.fmt_time(left)
	d["warn"] = (not done and left < 10.0) or (not done and not inside)
	var t := total()
	var nxt := ""
	if not done:
		for mm in MEDALS:
			if t < int(mm[0]):
				nxt = "   ·   %s dans %d" % [str(mm[1]), int(mm[0]) - t]
				break
	var sub := ("%d pts" % t) + ("" if done else nxt)
	if not done and not inside:
		sub = "hors zone  ·  retournez entre les bouées"
	d["sub"] = sub
	d["lines"] = ["score  %d  ·  passes  %d  ·  record  %d" % [t, passes, int(best)]]
	return d
