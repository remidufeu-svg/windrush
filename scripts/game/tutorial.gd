extends Control
## Tutoriel guidé (menu TUTORIEL, proposé au premier lancement) : une suite d'étapes courtes,
## chacune validée quand le joueur fait l'action (waterstart, partir, diriger, planing, harnais,
## jibe, virement, saut). Carte sobre à gauche de l'écran, enfant du HUD (masquée avec lui).
## main.gd : start_tutorial() règle la météo et la voile, puis appelle start() ; update(dt) à
## chaque image hors pause ; stop() en quittant. Pas de class_name : chargé par preload.

const CFG := "user://tutorial.cfg"
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")

const WHITE := Color(1.0, 0.99, 0.97)
const SHADE := Color(0.0, 0.03, 0.08, 0.62)
const BLUE := Color(0.08, 0.47, 1.0)
const NEXT_DELAY := 1.5        # « Validé » reste affiché avant l'étape suivante
const SKIP_HOLD := 0.8         # maintien d'Entrée pour passer une étape

## Étapes : id, titre, texte, touches (actions, ou "steer" / "sheet" selon le schéma de commandes).
const STEPS := [
	{"id": "intro", "title": "Bienvenue", "keys": [],
		"text": "Quelques minutes pour apprendre les bases. Chaque étape se valide en la faisant."},
	{"id": "waterstart", "title": "Waterstart", "keys": ["saut", "border"],
		"text": "Vous êtes à l'eau. Laissez la voile se dégager (Espace pour aller plus vite), puis maintenez Border quand l'aide vous le dit."},
	{"id": "partir", "title": "Partir", "keys": ["sheet"],
		"text": "Bordez pour tendre la voile et avancer. Choquez pour la relâcher et ralentir."},
	{"id": "diriger", "title": "Diriger", "keys": ["steer"],
		"text": "Tournez d'un côté puis de l'autre. Vent sur le côté, la planche va le plus vite."},
	{"id": "planing", "title": "Planing", "keys": ["sheet", "pomper"],
		"text": "Bordé, un peu abattu : passé le seuil, la planche sort de l'eau et accélère. Pompez pour l'aider."},
	{"id": "harnais", "title": "Harnais", "keys": ["harnais"],
		"text": "Lancé, le harnais s'accroche tout seul et soulage les bras. Décrochez-le, puis recrochez-le."},
	{"id": "jibe", "title": "Jibe", "keys": ["steer", "manoeuvre"],
		"text": "Abattez pour mettre le vent dans le dos, appuyez sur E, puis validez avec E quand la voile doit passer devant vous."},
	{"id": "virement", "title": "Virement", "keys": ["steer", "manoeuvre"],
		"text": "Remontez vers le vent, puis E en bordant : vous passez de l'autre côté de la voile d'un coup."},
	{"id": "saut", "title": "Saut", "keys": ["saut"],
		"text": "Lancé, maintenez Espace : la jauge monte puis redescend. Lâchez dans la zone haute, puis tenez la planche droite en l'air."},
	{"id": "fin", "title": "Tutoriel terminé", "keys": [],
		"text": "Vous avez les bases. Naviguez librement ici, ou Échap pour revenir au menu."},
]

var main: Node
var active := false
var _i := 0
var _t := 0.0              # temps dans l'étape
var _ok_t := -1.0          # >= 0 : étape validée, compte avant la suivante
var _k := 0.0              # progression de l'étape (0..1)
var _acc := 0.0
var _acc2 := 0.0
var _phase := 0
var _flag := false
var _sub := ""             # ligne d'état sous le texte (ce qu'il reste à faire)
var _prev := ""
var _skip := 0.0
var _show := 0.0           # apparition de la carte
var _s := 1.0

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

# --- API ---------------------------------------------------------------------------

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false

func start() -> void:
	active = true
	visible = true
	_go(0)

func stop() -> void:
	active = false
	visible = false

func step_id() -> String:
	return str(STEPS[_i].id) if active else ""

func _go(i: int) -> void:
	_i = clampi(i, 0, STEPS.size() - 1)
	_t = 0.0
	_ok_t = -1.0
	_k = 0.0
	_acc = 0.0
	_acc2 = 0.0
	_phase = 0
	_flag = false
	_sub = ""
	_skip = 0.0
	_show = 0.0
	if STEPS[_i].id == "fin":
		mark("done")
	queue_redraw()

func _ok() -> void:
	if _ok_t >= 0.0:
		return
	_ok_t = 0.0
	_k = 1.0
	UI_SFX.play("confirm")

func update(dt: float) -> void:
	if not active or main == null:
		return
	var p: Node = main.player
	var st: String = p.state_name()
	_t += dt
	_show = minf(_show + dt * 3.0, 1.0)
	queue_redraw()
	# Entrée maintenue : passer l'étape
	if Input.is_physical_key_pressed(KEY_ENTER) and _ok_t < 0.0 and STEPS[_i].id != "fin":
		_skip += dt
		if _skip >= SKIP_HOLD:
			_skip = 0.0
			_go(_i + 1)
			return
	else:
		_skip = 0.0
	if _ok_t >= 0.0:
		_ok_t += dt
		if _ok_t >= NEXT_DELAY and _i < STEPS.size() - 1:
			_go(_i + 1)
		_prev = st
		return
	var spd: float = p.vh.length() * 1.94384
	var sailing := st == "sailing"
	match str(STEPS[_i].id):
		"intro":
			_k = clampf(_t / 6.0, 0.0, 1.0)
			if _t >= 6.0:
				_ok()
		"waterstart":
			if st in ["water", "waterstart", "fall"]:
				_flag = true
			_k = 0.5 if st == "waterstart" else (0.15 if st == "water" else _k)
			if sailing and (_flag or _t > 2.0):
				_ok()
		"partir":
			if sailing and spd > 6.0:
				_acc += dt
			_k = clampf(_acc / 2.0, 0.0, 1.0)
			_sub = "%d nds" % roundi(spd)
			if _acc >= 2.0:
				_ok()
		"diriger":
			var acts := _steer_actions()
			if sailing:
				if Input.get_action_strength(acts[0]) > 0.3:
					_acc = minf(_acc + dt, 0.6)
				if Input.get_action_strength(acts[1]) > 0.3:
					_acc2 = minf(_acc2 + dt, 0.6)
			_k = (_acc + _acc2) / 1.2
			if _acc >= 0.6 and _acc2 >= 0.6:
				_ok()
		"planing":
			if sailing and float(p.planing) > 0.6:
				_acc += dt
			_k = clampf(_acc / 2.5, 0.0, 1.0)
			_sub = "Seuil : %d nds" % roundi(float(p.plane_on) * 1.94384)
			if _acc >= 2.5:
				_ok()
		"harnais":
			var hk := bool(p.hooked)
			match _phase:
				0:
					_sub = "Prenez de la vitesse : le harnais s'accroche"
					if hk and sailing:
						_phase = 1
				1:
					_sub = "Décrochez : F"
					if not hk and sailing and spd > 4.0:
						_phase = 2
					elif not sailing:
						_phase = 0
				2:
					_sub = "Recrochez : F"
					if hk and sailing:
						_ok()
					elif not sailing:
						_phase = 0
			_k = float(_phase) / 3.0
		"jibe":
			if st == "jibe":
				_phase = maxi(_phase, 1)
				if bool(p.jibe_flipped):
					_phase = 2
			elif st in ["fall", "water", "waterstart"]:
				_phase = 0
			elif sailing and _phase == 2:
				_ok()
			elif sailing:
				_phase = 0
			_k = float(_phase) / 3.0
		"virement":
			if st == "tack":
				_flag = true
			elif sailing and _flag:
				_ok()
			elif not sailing:
				_flag = false
			_k = 0.5 if _flag else 0.0
		"saut":
			if st == "air":
				_flag = true
				_acc = maxf(_acc, float(p.air_time))
			elif sailing and _flag and _prev in ["air", "sailing"]:
				_ok()
			elif st in ["fall", "water"] and _flag:
				_flag = false
				_sub = "Raté : réessayez"
			_k = 0.5 if _flag else 0.0
		"fin":
			_k = 1.0
	_prev = st

## Actions de direction du schéma de commandes choisi.
func _steer_actions() -> Array:
	return ["abattre", "lofer"] if UITheme.controls_scheme() == "classique" else ["gauche", "droite"]

func _sheet_actions() -> Array:
	return ["border", "deborder"]

# --- Dessin --------------------------------------------------------------------------

func _p(v: float) -> float:
	return v * _s

func _fs(v: float) -> int:
	return maxi(9, roundi(v * _s * 1.2))

func _text(pos: Vector2, s: String, sz: float, col: Color, caps: bool = false, width: float = -1.0, ttl: bool = false) -> float:
	var f: Font = UITheme.font_title() if ttl else UITheme.font_hud()
	s = tr(s)
	if caps:
		s = s.to_upper()
	var fs := _fs(sz)
	var o := maxi(2, roundi(_p(5.0 if sz >= 20.0 else (4.0 if sz >= 15.0 else 2.5))))
	if width > 0.0:
		draw_multiline_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, width, fs, -1, o, Color(SHADE, SHADE.a * col.a))
		draw_multiline_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, width, fs, -1, col)
		var lines := f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, width, fs).y
		return lines
	draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o, Color(SHADE, SHADE.a * col.a))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

## Direction de la flèche pour une action de direction ou d'écoute (selon le schéma).
func _arrow_dir(action: String) -> Vector2:
	var classic := UITheme.controls_scheme() == "classique"
	var m := {"abattre": Vector2.UP, "lofer": Vector2.DOWN, "deborder": Vector2.LEFT, "border": Vector2.RIGHT} if classic \
		else {"border": Vector2.UP, "deborder": Vector2.DOWN, "gauche": Vector2.LEFT, "droite": Vector2.RIGHT}
	return m.get(action, Vector2.ZERO)

const KEY_NAMES := {"border": "Border", "deborder": "Choquer", "gauche": "Gauche", "droite": "Droite",
	"abattre": "Abattre", "lofer": "Lofer", "saut": "Saut", "pomper": "Pomper", "harnais": "Harnais",
	"manoeuvre": "Manœuvre"}

## Case de touche en parallélogramme (style de l'aide en jeu) ; renvoie la largeur occupée.
func _key(x: float, y: float, action: String, a: float) -> float:
	var hh := _p(17)
	var sk := _p(6)
	var dir := _arrow_dir(action)
	var label := ""
	var w := _p(46)
	if dir == Vector2.ZERO:
		label = UITheme.key_label(action)
		if label == "":
			label = "?"
		label = tr(label).to_upper()
		w = maxf(_p(46), UITheme.font_hud().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(15)).x + _p(22))
	var box := PackedVector2Array([Vector2(x + sk, y - hh), Vector2(x + w + sk, y - hh),
		Vector2(x + w - sk, y + hh), Vector2(x - sk, y + hh)])
	draw_colored_polygon(box, Color(0.0, 0.03, 0.08, 0.45 * a))
	var outl := box.duplicate()
	outl.append(box[0])
	draw_polyline(outl, Color(1, 1, 1, 0.85 * a), maxf(2.0, _p(3.0)), true)
	var c := Vector2(x + w * 0.5, y)
	if dir != Vector2.ZERO:
		UITheme.arrow(self, c + Vector2(_p(1), _p(1.5)), dir, _p(22), _p(10), Color(SHADE, SHADE.a * a))
		UITheme.arrow(self, c, dir, _p(22), _p(10), Color(WHITE, a))
	else:
		var f: Font = UITheme.font_hud()
		var fs := _fs(15)
		var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(c.x - tw * 0.5, y + _p(6)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(WHITE, 0.95 * a))
	var nm := str(KEY_NAMES.get(action, ""))
	if nm != "":
		_text(Vector2(x - sk, y + hh + _p(18)), nm, 12, Color(WHITE, 0.85 * a), true)
	return w + _p(14)

func _draw() -> void:
	if not active:
		return
	_s = UITheme.ui_scale(self)
	var vp := size
	var step: Dictionary = STEPS[_i]
	var a := ease(_show, 0.4)
	var is_fin: bool = step.id == "fin"
	if is_fin and _t > 14.0:
		a *= clampf(1.0 - (_t - 14.0) / 1.0, 0.0, 1.0)
	if a <= 0.01:
		return
	var x := _p(24) - _p(30) * (1.0 - a)
	var y0 := vp.y * 0.24
	var w := _p(470)
	# touches de l'étape (directions selon le schéma de commandes)
	var keys: Array = []
	for kk in step.keys:
		match str(kk):
			"steer":
				keys.append_array(_steer_actions())
			"sheet":
				keys.append_array(_sheet_actions())
			_:
				keys.append(str(kk))
	# mise en page d'abord, pour caler le fond sur le contenu
	var f: Font = UITheme.font_hud()
	var th := f.get_multiline_string_size(tr(str(step.text)), HORIZONTAL_ALIGNMENT_LEFT, w, _fs(17)).y
	var sy := y0 + _p(12)
	var ty := sy + _p(50)
	var by := ty + _p(30)
	var ky := by + th + _p(10)
	var keys_h := _p(62) if not keys.is_empty() else 0.0
	var st_y := ky + keys_h + _p(18)
	var show_skip := not is_fin and _ok_t < 0.0 and _i > 0
	var bottom := st_y + _p(16) + (_p(30) if show_skip else 0.0)
	# étape n / N et barre de progression en segments
	var n := STEPS.size() - 2   # sans l'accueil ni la fin
	var idx := clampi(_i, 0, n)
	var tag := "Tutoriel" if (_i == 0 or is_fin) else "%s  ·  %d / %d" % [tr("Tutoriel"), idx, n]
	_text(Vector2(x, y0), tag, 12, Color(WHITE, 0.7 * a), true)
	var seg_w := (w - _p(4) * float(n - 1)) / float(n)
	for k in n:
		var sx := x + float(k) * (seg_w + _p(4))
		var col := Color(1, 1, 1, 0.3 * a)
		if k + 1 < _i or is_fin:
			col = Color(WHITE, 0.85 * a)
		draw_rect(Rect2(sx + _p(1), sy + _p(1.5), seg_w, maxf(4.0, _p(6))), Color(SHADE, SHADE.a * a))
		draw_rect(Rect2(sx, sy, seg_w, maxf(4.0, _p(6))), col)
		if k + 1 == _i:
			draw_rect(Rect2(sx, sy, seg_w * clampf(_k, 0.0, 1.0), maxf(4.0, _p(6))), Color(BLUE, a))
	# titre et consigne
	_text(Vector2(x, ty), str(step.title), 34, Color(WHITE, a), true, -1.0, true)
	_text(Vector2(x, by), str(step.text), 17, Color(WHITE, a), false, w)
	if not keys.is_empty():
		var kx := x + _p(6)
		for act in keys:
			kx += _key(kx, ky + _p(18), act, a)
	# état / validation
	if _ok_t >= 0.0 and not is_fin:
		var ka := clampf(_ok_t / 0.15, 0.0, 1.0)
		var vw := _text(Vector2(x, st_y + _p(6)), "Validé", 22, Color(WHITE, a * ka), true)
		_check(Vector2(x + vw + _p(18), st_y - _p(2)), a * ka)
	elif _sub != "":
		_text(Vector2(x, st_y), _sub, 15, Color(WHITE, 0.75 * a), true)
	if show_skip:
		var sa := 0.45 * a
		var sw := _text(Vector2(x, bottom - _p(12)), "Maintenir Entrée : passer l'étape", 12, Color(WHITE, sa), true)
		if _skip > 0.0:
			draw_rect(Rect2(x, bottom - _p(7), sw * clampf(_skip / SKIP_HOLD, 0.0, 1.0), maxf(2.0, _p(2))), Color(WHITE, 0.8 * a))

## Coche de validation, traits droits.
func _check(c: Vector2, a: float) -> void:
	var pts := PackedVector2Array([c + Vector2(-_p(9), 0), c + Vector2(-_p(2), _p(7)), c + Vector2(_p(11), -_p(9))])
	draw_polyline(pts, Color(SHADE, SHADE.a * a), _p(8), true)
	draw_polyline(pts, Color(WHITE, a), _p(5), true)
