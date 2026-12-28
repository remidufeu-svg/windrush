extends Control
## Tutoriel guidé (menu TUTORIEL, proposé au premier lancement).
## remi 26 déc. : beaucoup moins de texte, et chaque étape attend que le joueur fasse la commande
## (plus d'Entrée pour continuer). Huit étapes dans un ordre fixe, une seule consigne courte à la
## fois avec ses touches, dans un bloc fixe à gauche ; elle change toute seule selon la situation.
## - Des bouées (tutorial_buoys.gd) montrent où aller ; un repère les suit à l'écran.
## - Le planing est bloqué (player.no_plane) tant que son étape n'est pas atteinte.
## - Seul arrêt sur image : la fenêtre de jibe s'ouvre, le jeu attend la touche de manœuvre
##   (main fige la simulation via holding()).
## - Entrée maintenue passe une étape (indiqué dans le menu des commandes seulement).
## Enfant du HUD (masqué avec lui). main.gd : start_tutorial() règle la météo, la mer plate et le
## départ au large, puis start() ; update(dt) à chaque image hors pause ; stop() en quittant.
## Pas de class_name : preload.

## Demande de sortie : fin du tutoriel du premier lancement (auto_exit), main retourne à l'accueil.
signal finish_requested

const CFG := "user://tutorial.cfg"
const ONB_CFG := "user://onboarding.cfg"   # premier lancement : started (tuto auto lancé), done
const FIN_AUTO := 4.5                      # durée de « Tutoriel terminé » avant l'accueil (auto_exit)
## Fichiers de sauvegarde qui prouvent qu'un joueur existe déjà (jamais touchés ici).
const SAVES := ["user://wallet.cfg", "user://progress.cfg", "user://rider.cfg", "user://tutorial.cfg",
	"user://records.cfg", "user://inventory.cfg", "user://disciplines.cfg", "user://achievements.cfg"]
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const Buoys := preload("res://scripts/game/tutorial_buoys.gd")
const Keybinds := preload("res://scripts/core/keybinds.gd")

const WHITE := Color(1.0, 0.99, 0.97)
const SHADE := Color(0.0, 0.03, 0.08, 0.62)
const BLUE := Color(0.08, 0.47, 1.0)
const NEXT_DELAY := 1.2        # « Validé » reste affiché avant la suite
const SKIP_HOLD := 0.8         # maintien d'Entrée pour passer une étape
const REACH := 8.0             # m : bouée atteinte
const TACK_TWA := 55.0         # virement possible sous cet angle au vent (windsurfer.gd, TACK_MAX_TWA)
const JUMP_KTS := 12.0         # vitesse conseillée pour sauter

const STEPS := ["waterstart", "partir", "diriger", "planing", "harnais", "jibe", "virement", "saut"]
const TITLES := {"waterstart": "Waterstart", "partir": "Partir", "diriger": "Diriger", "planing": "Planing",
	"harnais": "Harnais", "jibe": "Jibe", "virement": "Virement", "saut": "Saut", "fin": "Tutoriel terminé"}

## Bouées de chaque étape : [angle au vent de la route (degrés), [[m devant, m sur le côté], ...]].
const MARKS := {
	"partir": [95.0, [[55.0, 0.0]]],
	"diriger": [95.0, [[50.0, -14.0], [100.0, 14.0]]],
	"planing": [105.0, [[160.0, 0.0]]],
	"harnais": [100.0, [[200.0, 0.0]]],
	"jibe": [155.0, [[90.0, 0.0]]],
	"virement": [48.0, [[70.0, 0.0]]],
	"saut": [100.0, [[200.0, 0.0]]],
}

var main: Node
var active := false
var auto_exit := false     # premier lancement : à la fin, finish_requested part tout seul
var _cur := ""             # étape en cours
var _t := 0.0              # temps dans l'étape
var _ok_t := -1.0          # >= 0 : étape validée, compte avant la suite
var _k := 0.0              # progression de l'étape (0..1)
var _acc := 0.0
var _phase := 0
var _flag := false
var _line := ""            # consigne du moment
var _keys: Array = []      # touches du moment (actions)
var _prev := ""
var _skip := 0.0
var _frz := false          # arrêt sur image du jibe
var _jibe_frz := false     # déjà fait pour cette tentative
var _show := 0.0
var _clock := 0.0
var _s := 1.0
# bouées
var _buoys: Buoys
var _mark := 0             # bouée visée
var _from := Vector2.ZERO  # d'où les bouées ont été posées
var _dir := Vector2.ZERO   # route vers elles

# --- Sauvegarde : tutoriel fait ou refusé (proposé une seule fois) ---------------------

static func seen() -> bool:
	var c := ConfigFile.new()
	if c.load(CFG) != OK:
		return false
	return bool(c.get_value("tuto", "done", false)) or bool(c.get_value("tuto", "declined", false))

static func mark(key: String) -> void:
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("tuto", key, true)
	c.save(CFG)

## Premier lancement : vrai si le jeu doit démarrer directement sur le tutoriel. Un joueur qui a
## déjà une sauvegarde est marqué « fait » sans rien lancer ni effacer (FINS intacts).
static func onboarding_pending() -> bool:
	var c := ConfigFile.new()
	if c.load(ONB_CFG) == OK:
		if bool(c.get_value("onboarding", "done", false)):
			return false
		if bool(c.get_value("onboarding", "started", false)):
			return true   # tuto commencé mais jamais fini : on le relance
	for p in SAVES:
		if FileAccess.file_exists(p):
			onboarding_mark("done")
			return false
	return true

static func onboarding_mark(key: String) -> void:
	var c := ConfigFile.new()
	c.load(ONB_CFG)
	c.set_value("onboarding", key, true)
	c.save(ONB_CFG)

# --- API ---------------------------------------------------------------------------

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false

func start() -> void:
	active = true
	visible = true
	if _buoys == null:
		_buoys = Buoys.new()
		main.add_child(_buoys)
		_buoys.setup(main)
	main.hud.tuto_on = true
	_begin(STEPS[0])

func stop() -> void:
	active = false
	visible = false
	_frz = false
	main.player.no_plane = false
	main.hud.tuto_on = false
	if _buoys != null:
		_buoys.queue_free()
		_buoys = null

## Vrai pendant l'arrêt sur image du jibe : main.gd fige alors la simulation et la caméra. Lu en
## début d'image, avant le joueur : l'appui qui relance le jeu est donc aussi celui qui fait jiber.
func holding() -> bool:
	if active and _frz and not main.paused and main.player._in_tap("manoeuvre"):
		_frz = false
	return active and _frz

func step_id() -> String:
	return _cur if active else ""

func _begin(id: String) -> void:
	_cur = id
	_t = 0.0
	_ok_t = -1.0
	_k = 0.0
	_acc = 0.0
	_phase = 0
	_flag = false
	_jibe_frz = false
	_skip = 0.0
	_show = 0.0
	_mark = 0
	_line = ""
	_keys = []
	_buoys.place([] as Array[Vector2])
	main.player.no_plane = id in STEPS and STEPS.find(id) < STEPS.find("planing")
	if id == "fin":
		mark("done")
	queue_redraw()

func _ok() -> void:
	_ok_t = 0.0
	_k = 1.0
	_buoys.place([] as Array[Vector2])
	UI_SFX.play("confirm")

func _next() -> void:
	var i := STEPS.find(_cur) + 1
	_begin(STEPS[i] if i < STEPS.size() else "fin")

func _say(line: String, keys: Array = []) -> void:
	_line = line
	_keys = keys

func update(dt: float) -> void:
	if not active or main == null:
		return
	var p: Node = main.player
	var st: String = p.state_name()
	_clock += dt
	_show = minf(_show + dt * 3.0, 1.0)
	queue_redraw()
	if _frz:
		return
	_t += dt
	_buoys.tick(dt)
	if _cur == "fin":
		_say("Direction l'accueil" if auto_exit else "{pause} : menu")
		if auto_exit and _t >= FIN_AUTO:
			auto_exit = false
			finish_requested.emit()
		return
	if _ok_t >= 0.0:
		_ok_t += dt
		if _ok_t >= NEXT_DELAY:
			_next()
		_prev = st
		return
	# Entrée maintenue : passer l'étape
	_skip = _skip + dt if Input.is_physical_key_pressed(KEY_ENTER) else 0.0
	if _skip >= SKIP_HOLD:
		_next()
		return
	var sailing := st == "sailing"
	_marks_tick(p, sailing)
	if _cur != "waterstart" and st in ["fall", "water", "waterstart"]:
		_say("Remontez sur la planche", ["border"])
	_step(p, st, sailing, dt)
	_prev = st

func _step(p: Node, st: String, sailing: bool, dt: float) -> void:
	var spd: float = p.vh.length() * 1.94384
	var at := absf(rad_to_deg(float(p.twa)))
	match _cur:
		"waterstart":
			_say("Maintenez Border", ["border"])
			_k = 0.5 if st == "waterstart" else 0.0
			if sailing:
				_ok()
		"partir":
			if sailing:
				_say("Bordez jusqu'à la bouée", ["border"])
				if p._in_str("border") > 0.3:
					_acc += dt
			if _mark >= 1:
				_ok()
		"diriger":
			if sailing:
				_say("Passez aux deux bouées", _steer_actions())
			_k = float(_mark) / 2.0
			if _mark >= 2:
				_ok()
		"planing":
			if sailing:
				_say("Bordez et pompez", ["border", "pomper"])
				if p._in_tap("pomper"):
					_flag = true
				if _flag and float(p.planing) > 0.6:
					_acc += dt
			_k = clampf(_acc / 2.5, 0.0, 1.0)
			if _acc >= 2.5:
				_ok()
		"harnais":
			var hk := bool(p.hooked)
			if not sailing:
				_phase = 0
			elif _phase == 0:
				if hk:
					_say("Décrochez", ["harnais"])
					_flag = true
				elif _flag and p._hook_manual_off:
					_phase = 1
				else:
					_say("Prenez de la vitesse", ["border"])
			else:
				_say("Recrochez", ["harnais"])
				if hk:
					_ok()
			_k = maxf(_k, 0.5 if _phase == 1 else 0.0)
		"jibe":
			if sailing:
				if _phase == 2:
					_ok()
					return
				_phase = 0
				_k = 0.0
				if bool(p.jibe_gauge().get("open", false)):
					_say("Maintenant !", ["manoeuvre"])
					if not _jibe_frz:
						# le jeu attend la touche, juste au bon moment
						_jibe_frz = true
						_frz = true
						UI_SFX.play("open")
				else:
					_say("Tournez dos au vent", [_turn_action(p, true)])
					if at < 120.0:
						_jibe_frz = false
			elif st == "jibe":
				_phase = 2 if bool(p.jibe_flipped) else 1
				_k = 0.4 * float(_phase)
				if _phase == 1:
					_say("Encore, pour passer la voile", ["manoeuvre"])
				else:
					_say("Tenez jusqu'au bout")
			else:
				_phase = 0
				_k = 0.0
				_jibe_frz = false
		"virement":
			if st == "tack":
				_flag = true
				_say("Tenez jusqu'au bout")
			elif sailing and _flag:
				_ok()
				return
			elif not sailing:
				_flag = false
			elif at < TACK_TWA:
				_say("Maintenant !", ["manoeuvre"])
			else:
				_say("Tournez face au vent", [_turn_action(p, false)])
			_k = 0.5 if _flag else 0.0
		"saut":
			if st == "air":
				_flag = true
				_say("Gardez la planche droite")
			elif sailing and _flag:
				_ok()
				return
			elif sailing and spd < JUMP_KTS and float(p.jump_charge) <= 0.0:
				_say("Prenez de la vitesse", ["border"])
			elif sailing:
				_say("Maintenez, puis lâchez", ["saut"])
			else:
				_flag = false
			_k = 0.5 if _flag else 0.0

## Actions de direction du schéma de commandes choisi.
func _steer_actions() -> Array:
	return ["abattre", "lofer"] if UITheme.controls_scheme() == "classique" else ["gauche", "droite"]

## Touche qui tourne dos au vent (away) ou face au vent, selon le côté d'où il vient.
func _turn_action(p: Node, away: bool) -> String:
	if UITheme.controls_scheme() == "classique":
		return "abattre" if away else "lofer"
	return "gauche" if (float(p.twa) > 0.0) == away else "droite"

# --- Bouées ---------------------------------------------------------------------------

## Pose les bouées de l'étape devant le joueur, les fait valider au passage, et les repose devant
## lui s'il les a dépassées ou s'il s'en est trop éloigné.
func _marks_tick(p: Node, sailing: bool) -> void:
	if not MARKS.has(_cur) or not sailing:
		return
	var pp := Vector2(p.pos.x, p.pos.z)
	if _mark < _buoys.points.size():
		var b := _buoys.points[_mark]
		# la planche avance un peu toute seule : la première bouée ne compte que si l'on a bordé
		if pp.distance_to(b) < REACH and not (_cur == "partir" and _acc < 0.4):
			_mark += 1
			if _mark >= _buoys.points.size() and not _cur in ["partir", "diriger"]:
				_place(p, pp)   # simple cap à suivre : la suivante plus loin
			return
		var past := (pp - b).dot(_dir) > REACH
		if not past and pp.distance_to(b) < _from.distance_to(b) + 60.0:
			return
	elif not _buoys.points.is_empty():
		return
	_place(p, pp)

func _place(p: Node, pp: Vector2) -> void:
	var def: Array = MARKS[_cur]
	var from_wind := -Settings.wind_to_dir()
	var fwd := Vector2(-sin(float(p.yaw)), -cos(float(p.yaw)))
	var a := deg_to_rad(float(def[0]))
	var d1 := from_wind.rotated(a)
	var d2 := from_wind.rotated(-a)
	_dir = d1 if d1.dot(fwd) > d2.dot(fwd) else d2   # même amure
	_from = pp
	var n := Vector2(-_dir.y, _dir.x)
	var pts: Array[Vector2] = []
	for i in def[1].size():
		if i >= mini(_mark, def[1].size() - 1):
			pts.append(pp + _dir * float(def[1][i][0]) + n * float(def[1][i][1]))
		else:
			pts.append(_buoys.points[i])   # déjà passée : elle reste où elle est
	_mark = mini(_mark, pts.size() - 1)
	_buoys.place(pts)

# --- Dessin --------------------------------------------------------------------------

func _p(v: float) -> float:
	return v * _s

func _fs(v: float) -> int:
	return maxi(9, roundi(v * _s * 1.2))

func _text(pos: Vector2, s: String, sz: float, col: Color, caps: bool = false, ttl: bool = false, center: bool = false) -> float:
	var f: Font = UITheme.font_title() if ttl else UITheme.font_hud()
	s = Keybinds.subst(tr(s))
	if caps:
		s = s.to_upper()
	var fs := _fs(sz)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if center:
		pos.x -= w * 0.5
	var o := maxi(2, roundi(_p(5.0 if sz >= 20.0 else (4.0 if sz >= 15.0 else 2.5))))
	draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o, Color(SHADE, SHADE.a * col.a))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return w

## Direction de la flèche pour une action de direction ou d'écoute (selon le schéma).
func _arrow_dir(action: String) -> Vector2:
	var classic := UITheme.controls_scheme() == "classique"
	var m := {"abattre": Vector2.UP, "lofer": Vector2.DOWN, "deborder": Vector2.LEFT, "border": Vector2.RIGHT} if classic \
		else {"border": Vector2.UP, "deborder": Vector2.DOWN, "gauche": Vector2.LEFT, "droite": Vector2.RIGHT}
	return m.get(action, Vector2.ZERO)

## Case de touche en parallélogramme (même case que l'aide « E » du HUD) ; renvoie la largeur.
func _key(x: float, y: float, action: String, a: float) -> float:
	var hh := _p(21)
	var sk := _p(8)
	var dir := _arrow_dir(action) if not Keybinds.pad_names else Vector2.ZERO
	var label := ""
	var w := _p(58)
	if dir == Vector2.ZERO:
		label = UITheme.key_label(action)
		if label == "":
			label = "?"
		label = tr(label).to_upper()
		w = maxf(_p(58), UITheme.font_hud().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(15)).x + _p(22))
	var box := PackedVector2Array([Vector2(x + sk, y - hh), Vector2(x + w + sk, y - hh),
		Vector2(x + w - sk, y + hh), Vector2(x - sk, y + hh)])
	draw_colored_polygon(box, Color(0.0, 0.03, 0.08, 0.45 * a))
	var outl := box.duplicate()
	outl.append(box[0])
	# même case que l'aide en jeu (hud._key_box) : trait 2,4 px, blanc à 70 %
	draw_polyline(outl, Color(1, 1, 1, 0.7 * a), maxf(1.5, _p(2.4)), true)
	var c := Vector2(x + w * 0.5, y)
	if dir != Vector2.ZERO:
		UITheme.arrow(self, c + Vector2(_p(1), _p(1.5)), dir, _p(19), _p(7.5), Color(SHADE, SHADE.a * a))
		UITheme.arrow(self, c, dir, _p(19), _p(7.5), Color(WHITE, a))
	else:
		var f: Font = UITheme.font_hud()
		var fs := _fs(15)
		var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(c.x - tw * 0.5, y + _p(6)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(WHITE, 0.95 * a))
	return w + _p(18)

func _draw() -> void:
	if not active or _cur == "":
		return
	_s = UITheme.ui_scale(self)
	var vp := get_viewport_rect().size
	var is_fin := _cur == "fin"
	var a := ease(_show, 0.4)
	if is_fin and _t > 14.0:
		a *= clampf(15.0 - _t, 0.0, 1.0)
	if a <= 0.01:
		return
	_draw_marker(vp)
	# bloc fixe à gauche : étapes, titre, consigne, touches
	var x := _p(48)
	var y := vp.y * 0.24
	_draw_steps(Vector2(x, y))
	y += _p(58)
	_text(Vector2(x, y), str(TITLES[_cur]), 40.0, Color(WHITE, a), true, true)
	y += _p(38)
	if _ok_t >= 0.0:
		var w := _text(Vector2(x, y), "Validé", 20.0, Color(WHITE, a), true)
		_check(Vector2(x + w + _p(20), y - _p(8)), a)
		return
	_text(Vector2(x, y), _line, 20.0, Color(WHITE, a))
	var kx := x + _p(6)
	for act in _keys:
		kx += _key(kx, y + _p(44), str(act), a)

## Une case penchée par étape : pleine = faite, bleue = en cours (se remplit), pâle = à venir.
func _draw_steps(pos: Vector2) -> void:
	var w := _p(30)
	var h := _p(10)
	var sk := _p(3.5)
	var i_cur := STEPS.find(_cur) if _cur != "fin" else STEPS.size()
	for i in STEPS.size():
		var x := pos.x + float(i) * _p(36)
		var bar := func(x1: float) -> PackedVector2Array:
			return PackedVector2Array([Vector2(x + sk, pos.y), Vector2(x1 + sk, pos.y), Vector2(x1 - sk, pos.y + h), Vector2(x - sk, pos.y + h)])
		draw_colored_polygon(Transform2D(0.0, Vector2(_p(1), _p(1.5))) * (bar.call(x + w) as PackedVector2Array), SHADE)
		draw_colored_polygon(bar.call(x + w), WHITE if i < i_cur else Color(1, 1, 1, 0.3))
		if i == i_cur:
			draw_colored_polygon(bar.call(x + w * maxf(_k, 0.2)), BLUE)

## Repère au-dessus de la bouée visée, avec sa distance ; au bord de l'écran si elle est hors champ.
func _draw_marker(vp: Vector2) -> void:
	if _buoys == null or _mark >= _buoys.points.size():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var b := _buoys.points[_mark]
	var wp := Vector3(b.x, 2.4, b.y)
	var pad := _p(60)
	var area := Rect2(Vector2.ZERO, vp).grow(-pad)
	var tip := cam.unproject_position(wp)
	var dir := Vector2.DOWN
	if cam.is_position_behind(wp) or not area.has_point(tip):
		var loc: Vector3 = cam.global_transform.affine_inverse() * wp
		dir = Vector2.RIGHT if loc.x > 0.0 else Vector2.LEFT
		tip = Vector2(area.end.x if loc.x > 0.0 else area.position.x, vp.y * 0.5)
	var s := _p(13)
	var n := Vector2(-dir.y, dir.x)
	var tri := func(k: float) -> PackedVector2Array:
		return PackedVector2Array([tip + dir * (k * 0.6), tip - dir * (s * 1.4 + k * 0.4) + n * (s + k), tip - dir * (s * 1.4 + k * 0.4) - n * (s + k)])
	draw_colored_polygon(tri.call(_p(3)), SHADE)
	draw_colored_polygon(tri.call(0.0), WHITE)
	var pp: Vector3 = main.player.pos
	_text(tip + Vector2(0, -s * 1.4 - _p(8)), "%d M" % roundi(Vector2(pp.x, pp.z).distance_to(b)), 16.0, WHITE, false, false, true)

## Coche de validation, traits droits.
func _check(c: Vector2, a: float) -> void:
	var pts := PackedVector2Array([c + Vector2(-_p(9), 0), c + Vector2(-_p(2), _p(7)), c + Vector2(_p(11), -_p(9))])
	draw_polyline(pts, Color(SHADE, SHADE.a * a), _p(8), true)
	draw_polyline(pts, Color(WHITE, a), _p(5), true)
