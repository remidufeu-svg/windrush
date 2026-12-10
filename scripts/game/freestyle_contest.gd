class_name FreestyleContest
extends Node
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
	"spock": {"name": "SPOCK", "pts": 500, "dur": 1.15, "pivot": 1.0, "hop": 0.12, "tilt": 0.22, "min_kts": 7.0},
	"vulcan": {"name": "VULCAN", "pts": 650, "dur": 0.85, "pivot": 0.0, "hop": 0.75, "tilt": 0.0, "min_kts": 12.0},
	"culo": {"name": "CULO", "pts": 700, "dur": 1.35, "pivot": -1.0, "hop": 0.1, "tilt": -0.3, "min_kts": 9.0},
	"flaka": {"name": "FLAKA", "pts": 900, "dur": 1.0, "pivot": 1.0, "hop": 1.1, "tilt": 0.55, "min_kts": 14.0},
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
	message.emit("FREESTYLE : 3 min. %s + direction = figure, rappuyez %s dans la zone blanche" % [key if key != "" else "G", key if key != "" else "G"], "info")

func stop() -> void:
	active = false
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
	if not done:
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
			message.emit("Trop lent pour un %s (%d nds mini)" % [m.name, int(m.min_kts)], "warn")
		return
	# énergie : à bout de souffle, plus de figure ; chaque figure coûte, la même enchaînée plus encore
	if p.energy.exhausted:
		if _fail_cd <= 0.0:
			_fail_cd = 1.0
			message.emit("À bout de souffle : récupérez avant la prochaine figure", "warn")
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
	p._award(int(pts) + bonus, label + " !", "trick", true)
	if not clean:
		# figure posée : on perd encore un peu de vitesse
		p.vf *= 0.75
		p.vh *= 0.75
	_last_move = id
	_chain_t = CHAIN_S

## Après la physique du planchiste : rotation visuelle autour du nez ou de l'arrière, petit saut,
## bascule. La trajectoire reste celle de la planche ; tout revient à zéro en fin de figure.
func after_player(dt: float, p: Windsurfer) -> void:
	if move == "":
		return
	var m: Dictionary = MOVES[move]
	var k := clampf(mt, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var th := TAU * e * _mdir
	var fwd := Vector3(-sin(p.yaw), 0.0, -cos(p.yaw))
	var piv: Vector3 = p.pos + fwd * (1.05 if m.pivot > 0.0 else 1.0) * float(m.pivot)
	var off: Vector3 = Basis(Vector3.UP, th) * (p.pos - piv)
	var hop := float(m.hop) * sin(PI * k)
	p.global_position = piv + off + Vector3(0.0, hop, 0.0)
	var tilt := float(m.tilt) * sin(PI * k)
	p.rotation = Vector3(0.0, p.yaw + th, 0.0)
	p.rotate_object_local(Vector3.RIGHT, -tilt)

func _finish(p: Windsurfer) -> void:
	done = true
	move = ""
	last = p.score
	if last > best:
		best = last
		store.set_rec("freestyle_best", best)
		message.emit("Fin de manche : %d points. Nouveau record !" % last, "trick")
	else:
		message.emit("Fin de manche : %d points (record %d). R pour rejouer" % [last, best], "info")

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
