class_name FreestyleContest
extends Node
## Monnaie FINS : preload (pas de class_name global, non enregistré hors éditeur)
const Wallet = preload("res://scripts/core/wallet.gd")
## FREESTYLE : manche de 3 min sur houle régulière (tremplins), peu de clapot, figures au sol et en l'air, score et combos.
## Figures au sol avec la touche Figure (G, LB à la manette) et une direction :
##   G seul        SPOCK     pivot 360° sur le nez
##   G + haut      VULCAN    petit saut, la planche fait le tour sous le rider (planing)
##   G + bas       CULO      360° sur l'arrière, planche qui recule
##   G + côté      FLAKA     360° aérien sur le nez (planing, la plus dure)
## Pendant la figure, une jauge défile : rappuyer sur G dans la zone blanche = réception
## propre (points ×1,3), sinon figure posée (×0,7) ; trop tôt = chute.
## Enchaîner une figure dans la seconde qui suit relance le combo (×2, ×3…), et certaines
## suites ont un bonus (VULCAN puis SPOCK, SPOCK puis CULO…). Répéter la même figure rapporte
## de moins en moins. Les sauts, flips et figures en l'air du jeu comptent aussi.

signal message(text: String, kind: String)

const HEAT_S := 180.0
const ACTION := "figure"
const SPAWN := Vector3(-96.0, 0.0, -360.0)   # 10 m de fond : la houle de saut y garde sa hauteur
const KTS := 1.0 / 0.514444
const WIN_LO := 0.72          # zone de réception propre sur la jauge (0..1)
const WIN_HI := 0.93
const CHAIN_S := 1.1          # fenêtre pour enchaîner
## id : nom, points, durée (s), pivot (-1 arrière, 0 centre, 1 nez), saut (m), bascule (rad),
## vitesse mini (nds)
const MOVES := {
	"spock": {"name": "SPOCK", "pts": 500, "dur": 1.2, "pivot": 1.0, "hop": 0.12, "tilt": 0.22, "min_kts": 7.0},
	"vulcan": {"name": "VULCAN", "pts": 650, "dur": 1.35, "pivot": 0.0, "hop": 0.75, "tilt": 0.0, "min_kts": 12.0},
	"culo": {"name": "CULO", "pts": 700, "dur": 1.45, "pivot": -1.0, "hop": 0.1, "tilt": -0.3, "min_kts": 9.0},
	"flaka": {"name": "FLAKA", "pts": 900, "dur": 1.7, "pivot": 1.0, "hop": 1.1, "tilt": 0.55, "min_kts": 14.0},
}
const CHAINS := {"vulcan>spock": 350, "spock>culo": 300, "flaka>spock": 400, "vulcan>flaka": 450, "culo>vulcan": 300}

var main: Node
var store: Disciplines
var active := false
var done := false
var left := HEAT_S
var best := 0
var last := 0
var _warned := {}
var counts := {}
# figure en cours
var move := ""
var mt := 0.0                # 0..1 dans la figure
var _mdir := 1.0
var _press_k := -1.0         # moment du second appui sur la jauge
var _yaw0 := 0.0
var _vis_t := 0.0            # retour en douceur après la figure
var _last_move := ""
var _chain_t := 0.0
var _fail_cd := 0.0
# Intégré à la manche VAGUE (mode VAGUE ET FREESTYLE) : pas de chrono ni de fin de manche
# propres, chaque figure posée est transmise à on_figure(id, nom, points).
var embedded := false
var on_figure: Callable

func setup(m: Node, s: Disciplines) -> void:
	main = m
	store = s
	best = int(store.rec("freestyle_best", 0))
	ensure_action()

## Touche Figure : G (physique) et LB à la manette, ajoutée si le jeu ne l'a pas déjà.
static func ensure_action() -> void:
	if InputMap.has_action(ACTION):
		return
	InputMap.add_action(ACTION, 0.2)
	var e := InputEventKey.new()
	e.physical_keycode = KEY_G
	InputMap.action_add_event(ACTION, e)
	var j := InputEventJoypadButton.new()
	j.button_index = JOY_BUTTON_LEFT_SHOULDER
	InputMap.action_add_event(ACTION, j)

func start() -> void:
	active = true
	done = false
	left = HEAT_S
	_warned = {}
	counts = {}
	move = ""
	_last_move = ""
	_chain_t = 0.0
	var key := UITheme.key_label(ACTION)
	message.emit("FREESTYLE  ·  3 min  ·  figure : %s + direction" % (key if key != "" else "G"), "info")

## Démarre seulement les figures (sans chrono), pour la manche VAGUE ET FREESTYLE.
func start_embedded() -> void:
	active = true
	embedded = true
	done = false
	counts = {}
	move = ""
	_last_move = ""
	_chain_t = 0.0

func stop() -> void:
	active = false
	embedded = false
	move = ""

func spawn() -> Dictionary:
	var d: Vector2 = Settings.wind_to_dir()
	var p1 := Vector2(-d.y, d.x)
	var p := p1 if p1.y < 0.0 else -p1
	p = (p + d * 0.35).normalized()
	return {"pos": SPAWN, "yaw": atan2(-p.x, -p.y)}

func restart() -> void:
	if done:
		start()
		main.player.score = 0
		main.player.combo = 1
	move = ""
	main.player.respawn(spawn())
	main.camera.reset()

func update(dt: float, p: Windsurfer) -> void:
	if not active:
		return
	_fail_cd -= dt
	if not done and not embedded:
		left = maxf(left - dt, 0.0)
		for mark in [60, 30, 10]:
			if left <= float(mark) and not _warned.has(mark):
				_warned[mark] = true
				message.emit("Plus que %d s" % mark, "info")
		if left <= 0.0:
			_finish(p)
	if _chain_t > 0.0:
		_chain_t -= dt
	if move != "":
		_run_move(dt, p)
	elif not done and Input.is_action_just_pressed(ACTION):
		_try_start(p)

func _arrow_ud() -> float:
	if Settings.controls == "classique":
		return Input.get_action_strength("abattre") - Input.get_action_strength("lofer")
	return Input.get_action_strength("border") - Input.get_action_strength("deborder")

func _arrow_lr() -> float:
	if Settings.controls == "classique":
		return Input.get_action_strength("deborder") - Input.get_action_strength("border")
	return Input.get_action_strength("gauche") - Input.get_action_strength("droite")

func pick() -> String:
	var ud := _arrow_ud()
	var lr := _arrow_lr()
	if absf(lr) > 0.5 and absf(lr) >= absf(ud):
		return "flaka"
	if ud > 0.5:
		return "vulcan"
	if ud < -0.5:
		return "culo"
	return "spock"

func _try_start(p: Windsurfer) -> void:
	if p.state != Windsurfer.S.SAILING or not p.on_water:
		return
	var id := pick()
	var m: Dictionary = MOVES[id]
	var kts := p.vh.length() * KTS
	if kts < float(m.min_kts):
		if _fail_cd <= 0.0:
			_fail_cd = 1.0
			message.emit("%s : %d nds mini" % [m.name, int(m.min_kts)], "warn")
		return
	# énergie : à bout de souffle, plus de figure ; chaque figure coûte, la même enchaînée plus encore
	if p.energy.exhausted:
		if _fail_cd <= 0.0:
			_fail_cd = 1.0
			message.emit("À bout de souffle", "warn")
		return
	p.energy.spend(Energy.MOVE_COST + (Energy.MOVE_REPEAT if id == _last_move and _chain_t > 0.0 else 0.0))
	move = id
	mt = 0.0
	_press_k = -1.0
	_yaw0 = p.yaw
	var lr := _arrow_lr()
	_mdir = signf(lr) if absf(lr) > 0.3 else -p.side
	if main.sfx != null:
		main.sfx.play("sail_flap")

func _run_move(dt: float, p: Windsurfer) -> void:
	var m: Dictionary = MOVES[move]
	if p.state == Windsurfer.S.FALL or p.state == Windsurfer.S.WATER:
		move = ""
		return
	mt += dt / float(m.dur)
	# la figure mange la vitesse : on repart doucement
	var k := exp(-dt * (1.6 if m.hop < 0.3 else 0.9))
	p.vf *= k
	p.vh *= k
	if Input.is_action_just_pressed(ACTION) and _press_k < 0.0:
		_press_k = mt
		if mt < 0.5:
			move = ""
			p._fall("normal", "Figure lâchée trop tôt")
			return
	if mt >= 1.0:
		_land(p, m)

func _land(p: Windsurfer, m: Dictionary) -> void:
	var id := move
	move = ""
	_vis_t = 0.25
	var clean := _press_k >= WIN_LO and _press_k <= WIN_HI
	var n: int = counts.get(id, 0)
	counts[id] = n + 1
	var pts: float = float(m.pts) * [1.0, 0.6, 0.35, 0.2][mini(n, 3)]
	pts *= 1.3 if clean else 0.7
	var label: String = m.name + (" PROPRE" if clean else "")
	var bonus := 0
	if _chain_t > 0.0 and _last_move != "":
		bonus = int(CHAINS.get(_last_move + ">" + id, 120))
		label = MOVES[_last_move].name + " > " + label
	# FINS : 150 la première fois, moins si on répète la même figure, +100 si enchaînée
	var fins := int(Wallet.BASE * [1.0, 0.6, 0.35, 0.2][mini(n, 3)]) + (100 if bonus > 0 else 0)
	p._award(int(pts) + bonus, label + " !", "trick", true, fins)
	if embedded and on_figure.is_valid():
		on_figure.call(id, label, float(int(pts) + bonus))
	if not clean:
		# figure posée : on perd encore un peu de vitesse
		p.vf *= 0.75
		p.vh *= 0.75
	_last_move = id
	_chain_t = CHAIN_S

## Après la physique du planchiste : pose visuelle propre à chaque figure (voir _pose).
## La trajectoire reste celle de la planche ; tout revient à zéro en fin de figure.
func after_player(_dt: float, p: Windsurfer) -> void:
	if move == "":
		return
	var k := clampf(mt, 0.0, 1.0)
	var q := _pose(move, k)
	# 1) rotation autour du centre (en l'air), 2) rotation à plat autour du point accroché
	# (nez, arrière), 3) bascule et gîte autour de ce même point
	var yc: float = q.yc * _mdir
	var th: float = q.yaw * _mdir
	var anchor_l := Vector3(0.0, 0.0, -float(q.piv))
	var b1 := Basis(Vector3.UP, p.yaw + yc)
	var anchor_w: Vector3 = p.pos + b1 * anchor_l + Vector3(0.0, q.hop, 0.0)
	var bas := Basis(Vector3.UP, p.yaw + yc + th) * Basis(Vector3.FORWARD, -q.roll * _mdir) * Basis(Vector3.RIGHT, -q.pitch)
	p.global_transform = Transform3D(bas, anchor_w - bas * anchor_l)

static func _ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

## Bosse 0 -> 1 -> 0 entre a et b, avec un plateau au milieu.
static func _hump(a: float, b: float, x: float, edge := 0.25) -> float:
	var w := (b - a) * edge
	return _ss(a, a + w, x) * (1.0 - _ss(b - w, b, x))

## Pose de chaque figure à l'avancement k (0..1) :
## yc (rotation autour du centre, en l'air), yaw (rotation à plat autour du point accroché), piv (point accroché : +1 nez, -1 arrière, en m),
## hop (hauteur, m), pitch (+ = nez vers l'eau, arrière en l'air), roll (gîte, rad).
## SPOCK : la planche pivote d'un tour sur le nez, l'arrière levé.
## VULCAN : saut avec demi-tour en l'air, réception en marche arrière, puis demi-tour à plat.
## CULO : glisse en marche arrière en tournant à plat sur l'arrière, nez levé.
## FLAKA : grand saut avec demi-tour couché sur le rail, puis un tour et demi à plat sur l'arrière.
static func _pose(id: String, k: float) -> Dictionary:
	var d := {"yc": 0.0, "yaw": 0.0, "piv": 0.0, "hop": 0.0, "pitch": 0.0, "roll": 0.0}
	match id:
		"spock":
			d.piv = 1.1
			d.yaw = TAU * _ss(0.12, 0.92, k)
			d.pitch = 0.62 * _hump(0.0, 1.0, k, 0.18)
			d.hop = 0.04 * _hump(0.0, 1.0, k)
		"vulcan":
			# envol nez levé, demi-tour en l'air, réception arrière
			var air := _hump(0.0, 0.46, k, 0.5)
			d.hop = 0.95 * sin(PI * clampf(k / 0.46, 0.0, 1.0))
			d.yc = PI * _ss(0.06, 0.42, k)
			d.yaw = PI * _ss(0.62, 0.96, k)
			d.pitch = -0.35 * _hump(0.0, 0.2, k, 0.5) + 0.2 * _hump(0.3, 0.5, k, 0.5)
			d.roll = 0.25 * air
			# glisse arrière puis retour : on pivote sur l'arrière (qui est devant dans la marche)
			d.piv = -0.9
			d.pitch += -0.28 * _hump(0.5, 1.0, k, 0.3)
		"culo":
			# l'arrière s'enfonce, le nez monte, la planche tourne lentement à plat
			d.piv = -1.0
			d.yaw = TAU * _ss(0.05, 0.97, k)
			d.pitch = -0.5 * _hump(0.0, 1.0, k, 0.15)
			d.roll = -0.12 * sin(TAU * k)
			d.hop = 0.03 * _hump(0.0, 1.0, k)
		"flaka":
			# grand saut, demi-tour en l'air couché sur le rail, nez plongeant
			d.hop = 1.25 * sin(PI * clampf(k / 0.4, 0.0, 1.0))
			d.yc = PI * _ss(0.04, 0.38, k)
			d.yaw = 3.0 * PI * _ss(0.42, 0.98, k)
			d.roll = 0.6 * _hump(0.02, 0.4, k, 0.4)
			d.pitch = 0.3 * _hump(0.05, 0.35, k, 0.5) - 0.42 * _hump(0.42, 1.0, k, 0.15)
			d.piv = -0.95
	return d

func _finish(p: Windsurfer) -> void:
	done = true
	move = ""
	last = p.score
	if last > best:
		best = last
		store.set_rec("freestyle_best", best)
		message.emit("%d pts  ·  RECORD !" % last, "trick")
	else:
		message.emit("%d pts  ·  record %d  ·  R : rejouer" % [last, best], "info")
	# bilan des FINS de la manche (session_bilan.gd) : après le message de résultat
	if main != null and main.get("bilan") != null:
		main.get_tree().create_timer(1.8, true, false, true).timeout.connect(func() -> void:
			if main != null and main.bilan != null and str(main.mode) != "menu":
				main.bilan.show_bilan("Freestyle", false))

## Jauge de la figure en cours pour le HUD : {name, k, lo, hi, pressed}.
func gauge() -> Dictionary:
	if move == "":
		return {}
	return {"name": MOVES[move].name, "k": clampf(mt, 0.0, 1.0), "lo": WIN_LO, "hi": WIN_HI, "pressed": _press_k}

func hud_data() -> Dictionary:
	var d := {"title": "freestyle  ·  fin de manche" if done else "freestyle"}
	d["big"] = ("%d pts" % last) if done else Disciplines.fmt_time(left)
	d["warn"] = not done and left < 10.0
	var key := UITheme.key_label(ACTION)
	if key == "":
		key = "G"
	var lines: Array = []
	lines.append("%s spock   %s + haut vulcan   %s + bas culo   %s + côté flaka" % [key, key, key, key])
	lines.append("record  %d%s" % [best, "   ·   R pour rejouer" if done else ""])
	d["lines"] = lines
	return d
