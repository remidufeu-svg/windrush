extends Control
## Tutoriel guidé (menu TUTORIEL, proposé au premier lancement).
## remi 12 déc. : arrêts sur image et bulles autour du planchiste, moins linéaire.
## - Bases dans l'ordre (waterstart, partir, diriger, planing), puis les leçons libres
##   (harnais, jibe, virement, saut) se déclenchent quand la situation se présente :
##   vent dans le dos -> jibe, près du vent -> virement, lancé -> saut, accroché -> harnais.
## - Chaque leçon commence par un arrêt sur image (main fige la simulation via holding()),
##   l'explication s'affiche à côté du rider, Entrée / A pour reprendre. Le jibe a un second
##   arrêt au moment où la fenêtre de jibe s'ouvre.
## - La bulle suit le rider et se place selon l'action : du côté où la planche va tourner pour
##   le jibe et le virement, au-dessus pour le saut, près de la voile pour le waterstart.
## Enfant du HUD (masqué avec lui). main.gd : start_tutorial() règle la météo puis start() ;
## update(dt) à chaque image hors pause ; stop() en quittant. Pas de class_name : preload.

## Demande de sortie : fin du tutoriel du premier lancement (auto_exit), main retourne à l'accueil.
signal finish_requested

const CFG := "user://tutorial.cfg"
const ONB_CFG := "user://onboarding.cfg"   # premier lancement : started (tuto auto lancé), done
const FIN_AUTO := 4.5                      # durée de « Tutoriel terminé » avant l'accueil (auto_exit)
## Fichiers de sauvegarde qui prouvent qu'un joueur existe déjà (jamais touchés ici).
const SAVES := ["user://wallet.cfg", "user://progress.cfg", "user://rider.cfg", "user://tutorial.cfg",
	"user://records.cfg", "user://inventory.cfg", "user://disciplines.cfg", "user://achievements.cfg"]
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")

const WHITE := Color(1.0, 0.99, 0.97)
const SHADE := Color(0.0, 0.03, 0.08, 0.62)
const BLUE := Color(0.08, 0.47, 1.0)
const NEXT_DELAY := 1.4        # « Validé » reste affiché avant la suite
const SKIP_HOLD := 0.8         # maintien d'Entrée pour passer une leçon
const FREEZE_MIN := 0.6        # durée mini d'un arrêt sur image avant de pouvoir reprendre
const IDLE_HINT := 15.0        # sans leçon déclenchée : suggestion après ce délai
const TRIGGER_CD := 3.0        # pause entre deux leçons libres

const BASE := ["waterstart", "partir", "diriger", "planing"]
const FREE := ["harnais", "jibe", "virement", "saut"]

## Leçons : titre, explication (arrêt sur image), consigne courte (en jeu), touches,
## ancre de la bulle (sail, ahead, right, above, jibe, tack, waist).
const L := {
	"waterstart": {"title": "Waterstart", "anchor": "sail", "keys": ["border"],
		"text": "Vous êtes à l'eau. La voile se dégage toute seule. Quand l'aide l'indique, maintenez Border jusqu'à être debout.",
		"do": "Maintenez Border"},
	"partir": {"title": "Partir", "anchor": "ahead", "keys": ["sheet"],
		"text": "Bordez pour tendre la voile et avancer. Choquez pour la relâcher et ralentir.",
		"do": "Bordez et avancez"},
	"diriger": {"title": "Diriger", "anchor": "right", "keys": ["steer"],
		"text": "Tournez d'un côté puis de l'autre. Vent sur le côté, la planche va le plus vite.",
		"do": "Tournez à gauche puis à droite"},
	"planing": {"title": "Planing", "anchor": "ahead", "keys": ["sheet", "pomper"],
		"text": "Bordé, un peu abattu : passé le seuil, la planche sort de l'eau et accélère. Pompez pour l'aider.",
		"do": "Passez au planing"},
	"harnais": {"title": "Harnais", "anchor": "waist", "keys": ["harnais"],
		"text": "Vous êtes accroché au harnais : il soulage les bras. Décrochez-le, puis recrochez-le.",
		"do": "Décrochez puis recrochez"},
	"jibe": {"title": "Jibe", "anchor": "jibe", "keys": ["manoeuvre"],
		"text": "Vent dans le dos : c'est le moment du jibe. Abattez encore. Quand la fenêtre de jibe s'allume sous la case {manoeuvre}, appuyez sur {manoeuvre}.",
		"do": "Abattez, puis {manoeuvre} dans la fenêtre"},
	"virement": {"title": "Virement", "anchor": "tack", "keys": ["border", "manoeuvre"],
		"text": "Près du vent : c'est le moment du virement. Appuyez sur {manoeuvre} en bordant, vous passez de l'autre côté de la voile.",
		"do": "{manoeuvre} en bordant"},
	"saut": {"title": "Saut", "anchor": "above", "keys": ["saut"],
		"text": "Lancé, maintenez {saut} : la jauge monte puis redescend. Lâchez dans la zone haute, puis tenez la planche droite en l'air.",
		"do": "Maintenez {saut}, lâchez en haut"},
	"fin": {"title": "Tutoriel terminé", "anchor": "right", "keys": [],
		"text": "Vous avez les bases. Naviguez librement ici, ou {pause} pour revenir au menu.",
		"do": "Vous avez les bases. {pause} : menu"},
}

## Suggestion quand aucune leçon libre ne se déclenche.
const TRY := {
	"harnais": "Prenez de la vitesse : le harnais s'accroche tout seul",
	"jibe": "Abattez franchement, vent dans le dos, pour le jibe",
	"virement": "Remontez vers le vent pour le virement",
	"saut": "Passez au planing et prenez de la vitesse pour sauter",
}

var main: Node
var active := false
var auto_exit := false     # premier lancement : à la fin, finish_requested part tout seul
var _cur := ""             # leçon en cours ("" : navigation libre entre deux leçons)
var _done := {}
var _t := 0.0              # temps dans la leçon
var _ok_t := -1.0          # >= 0 : leçon validée, compte avant la suite
var _k := 0.0              # progression de la leçon (0..1)
var _acc := 0.0
var _acc2 := 0.0
var _phase := 0
var _flag := false
var _sub := ""             # ligne d'état (ce qu'il reste à faire)
var _prev := ""
var _skip := 0.0
var _need_release := false
var _idle := 0.0           # temps sans leçon (phase libre)
var _cd := 0.0
var _jibe_frz := false     # second arrêt du jibe (fenêtre ouverte) déjà fait
# arrêt sur image
var _frz := false
var _first_delay := 0.0    # délai avant le tout premier arrêt sur image
var _frz_pending := false
var _frz_t := 0.0
var _frz_title := ""
var _frz_text := ""
# bulle
var _bpos := Vector2(-1, -1)
var _show := 0.0
var _clock := 0.0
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
	_done = {}
	_jibe_frz = false
	_bpos = Vector2(-1, -1)
	_first_delay = 0.6   # la scène tourne un instant avant le premier arrêt sur image
	_begin("waterstart")

func stop() -> void:
	active = false
	visible = false
	_frz = false
	_frz_pending = false

## Vrai pendant un arrêt sur image : main.gd fige alors la simulation et la caméra.
func holding() -> bool:
	return active and _frz

func step_id() -> String:
	return _cur if active else ""

func _begin(id: String) -> void:
	_cur = id
	_t = 0.0
	_ok_t = -1.0
	_k = 0.0
	_acc = 0.0
	_acc2 = 0.0
	_phase = 0
	_flag = false
	_sub = ""
	_skip = 0.0
	_idle = 0.0
	_show = 0.0
	if id == "fin":
		mark("done")
		return
	if id != "":
		if _first_delay > 0.0:
			_frz_pending = true
		else:
			_freeze(str(L[id].title), str(L[id].text))
	queue_redraw()

func _freeze(title: String, text: String) -> void:
	_frz = true
	_frz_t = 0.0
	_frz_title = title
	_frz_text = text
	UI_SFX.play("open")

func _unfreeze() -> void:
	_frz = false
	_need_release = true
	UI_SFX.play("confirm")

func _ok() -> void:
	if _ok_t >= 0.0:
		return
	_ok_t = 0.0
	_k = 1.0
	_done[_cur] = true
	UI_SFX.play("confirm")

## Leçon suivante : les bases dans l'ordre, puis navigation libre (déclencheurs).
func _next() -> void:
	for id in BASE:
		if not _done.has(id):
			_begin(id)
			return
	for id in FREE:
		if not _done.has(id):
			_begin("")
			_cd = TRIGGER_CD
			return
	_begin("fin")

func _remaining() -> Array:
	var r: Array = []
	for id in FREE:
		if not _done.has(id):
			r.append(id)
	return r

func update(dt: float) -> void:
	if not active or main == null:
		return
	var p: Node = main.player
	var st: String = p.state_name()
	_clock += dt
	_show = minf(_show + dt * 3.0, 1.0)
	queue_redraw()
	if _frz_pending:
		_first_delay -= dt
		if _first_delay <= 0.0:
			_frz_pending = false
			_first_delay = 0.0
			if _cur != "" and L.has(_cur):
				_freeze(str(L[_cur].title), str(L[_cur].text))
			return
	# arrêt sur image : Entrée / A (ou Espace) pour reprendre
	if _frz:
		_frz_t += dt
		if _frz_t >= FREEZE_MIN and Input.is_action_just_pressed("ui_accept"):
			_unfreeze()
		return
	if _need_release:
		if not Input.is_physical_key_pressed(KEY_ENTER):
			_need_release = false
	# Entrée maintenue : passer la leçon
	elif Input.is_physical_key_pressed(KEY_ENTER) and _cur != "" and _cur != "fin" and _ok_t < 0.0:
		_skip += dt
		if _skip >= SKIP_HOLD:
			_skip = 0.0
			_done[_cur] = true
			_next()
			return
	else:
		_skip = 0.0
	_t += dt
	if _cur == "fin" and auto_exit and _t >= FIN_AUTO:
		auto_exit = false
		finish_requested.emit()
		return
	if _ok_t >= 0.0:
		_ok_t += dt
		if _ok_t >= NEXT_DELAY:
			_next()
		_prev = st
		return
	var spd: float = p.vh.length() * 1.94384
	var sailing := st == "sailing"
	if _cur == "":
		_free_roam(p, st, spd, dt)
		_prev = st
		return
	match _cur:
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
					_sub = "Décrochez : F" if hk else "Prenez de la vitesse : le harnais s'accroche"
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
			# second arrêt sur image : la fenêtre de jibe s'ouvre, c'est le moment
			if not _jibe_frz and sailing and p.has_method("jibe_gauge"):
				var jg: Dictionary = p.jibe_gauge()
				if not jg.is_empty() and bool(jg.get("open", false)):
					_jibe_frz = true
					_freeze("Maintenant !", "La fenêtre de jibe est ouverte : appuyez sur {manoeuvre}.")
					return
			if st == "jibe":
				_phase = maxi(_phase, 1)
				if bool(p.jibe_flipped):
					_phase = 2
			elif st in ["fall", "water", "waterstart"]:
				_phase = 0
				_jibe_frz = false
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

## Navigation libre : la prochaine leçon se déclenche quand la situation se présente.
func _free_roam(p: Node, st: String, spd: float, dt: float) -> void:
	_idle += dt
	_cd -= dt
	if st != "sailing" or _cd > 0.0:
		return
	var at := absf(rad_to_deg(float(p.twa)))
	var want := ""
	if not _done.has("harnais") and bool(p.hooked):
		want = "harnais"
	elif not _done.has("jibe") and at > 120.0:
		want = "jibe"
	elif not _done.has("virement") and at < 70.0 and spd > 4.0:
		want = "virement"
	elif not _done.has("saut") and float(p.planing) > 0.7 and spd > 15.0:
		want = "saut"
	if want != "":
		if want == "jibe":
			_jibe_frz = false
		_begin(want)

## Actions de direction du schéma de commandes choisi.
func _steer_actions() -> Array:
	return ["abattre", "lofer"] if UITheme.controls_scheme() == "classique" else ["gauche", "droite"]

func _sheet_actions() -> Array:
	return ["border", "deborder"]

# --- Placement de la bulle ------------------------------------------------------------

func _cam() -> Camera3D:
	var c = main.get("camera") if main != null else null
	if c is Camera3D:
		return c
	return get_viewport().get_camera_3d()

func _proj(cam: Camera3D, wp: Vector3) -> Variant:
	if cam == null or cam.is_position_behind(wp):
		return null
	return cam.unproject_position(wp)

## Point du rider à l'écran (haut du corps) et point visé par la bulle selon l'action.
func _anchors(vp: Vector2) -> Array:
	var r := Vector2(vp.x * 0.5, vp.y * 0.55)
	var a := r + Vector2(_p(240), -_p(60))
	if main == null:
		return [r, a, Rect2(r - Vector2(_p(60), _p(120)), Vector2(_p(120), _p(200)))]
	var p = main.get("player")
	var cam := _cam()
	if not (p is Node3D) or cam == null:
		return [r, a, Rect2(r - Vector2(_p(60), _p(120)), Vector2(_p(120), _p(200)))]
	var body: Vector3 = (p as Node3D).global_position + Vector3(0, 1.3, 0)
	var rp = _proj(cam, body)
	if rp == null:
		return [r, a, Rect2(r - Vector2(_p(60), _p(120)), Vector2(_p(120), _p(200)))]
	r = rp
	var yaw := float(p.get("yaw"))
	var sd := float(p.get("side"))
	var id := _cur if _cur != "" else "right"
	var anchor := str(L[id].anchor) if L.has(id) else "right"
	var wp := Vector3.INF
	match anchor:
		"sail":
			var rig = p.get("rig")
			if rig is Node3D:
				wp = (rig as Node3D).global_position + Vector3(0, 1.6, 0)
		"ahead":
			wp = body + Vector3(-sin(yaw), 0, -cos(yaw)) * 5.0
		"above":
			wp = body + Vector3(0, 3.6, 0)
		"jibe":
			# abattre fait tourner le cap dans le sens de side : la bulle est là où l'on va
			var y2 := yaw + sd * 1.1
			wp = body + Vector3(-sin(y2), 0, -cos(y2)) * 5.0
		"tack":
			var y3 := yaw - sd * 1.1
			wp = body + Vector3(-sin(y3), 0, -cos(y3)) * 5.0
	if wp != Vector3.INF:
		var ap = _proj(cam, wp)
		if ap is Vector2 and (ap as Vector2).distance_to(r) > _p(40):
			a = ap
		else:
			a = r + Vector2(_p(240), -_p(60))
	elif anchor == "waist":
		a = r + Vector2(-_p(240), _p(10))
	else:
		a = r + Vector2(_p(240), -_p(60))
	# encombrement du rider et de la voile à l'écran : la bulle ne doit pas le couvrir
	var box := Rect2(r, Vector2.ZERO)
	var pts: Array = [(p as Node3D).global_position, body + Vector3(0, 0.7, 0)]
	var rg = p.get("rig")
	if rg is Node3D:
		var rgp: Vector3 = (rg as Node3D).global_position
		# mât et chute de la voile (vers l'arrière de la planche, ~2,3 m)
		var back := Vector3(sin(yaw), 0, cos(yaw)) * 2.3
		pts.append_array([rgp + Vector3(0, 4.6, 0), rgp + Vector3(0, 0.4, 0), rgp + Vector3(0, 2.0, 0),
			rgp + back + Vector3(0, 1.6, 0), rgp + back * 0.6 + Vector3(0, 3.4, 0)])
	for q in pts:
		var sp = _proj(cam, q)
		if sp is Vector2:
			box = box.expand(sp)
	return [r, a, box.grow(_p(18))]

# --- Dessin --------------------------------------------------------------------------

func _p(v: float) -> float:
	return v * _s

func _fs(v: float) -> int:
	return maxi(9, roundi(v * _s * 1.2))

func _text(pos: Vector2, s: String, sz: float, col: Color, caps: bool = false, width: float = -1.0, ttl: bool = false) -> float:
	var f: Font = UITheme.font_title() if ttl else UITheme.font_hud()
	s = preload("res://scripts/core/keybinds.gd").subst(tr(s))
	if caps:
		s = s.to_upper()
	var fs := _fs(sz)
	var o := maxi(2, roundi(_p(5.0 if sz >= 20.0 else (4.0 if sz >= 15.0 else 2.5))))
	if width > 0.0:
		draw_multiline_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, width, fs, -1, o, Color(SHADE, SHADE.a * col.a))
		draw_multiline_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, width, fs, -1, col)
		return f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, width, fs).y
	draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o, Color(SHADE, SHADE.a * col.a))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

func _text_h(s: String, sz: float, width: float) -> float:
	return UITheme.font_hud().get_multiline_string_size(preload("res://scripts/core/keybinds.gd").subst(tr(s)), HORIZONTAL_ALIGNMENT_LEFT, width, _fs(sz)).y

## Direction de la flèche pour une action de direction ou d'écoute (selon le schéma).
func _arrow_dir(action: String) -> Vector2:
	var classic := UITheme.controls_scheme() == "classique"
	var m := {"abattre": Vector2.UP, "lofer": Vector2.DOWN, "deborder": Vector2.LEFT, "border": Vector2.RIGHT} if classic \
		else {"border": Vector2.UP, "deborder": Vector2.DOWN, "gauche": Vector2.LEFT, "droite": Vector2.RIGHT}
	return m.get(action, Vector2.ZERO)

const KEY_NAMES := {"border": "Border", "deborder": "Choquer", "gauche": "Gauche", "droite": "Droite",
	"abattre": "Abattre", "lofer": "Lofer", "saut": "Saut", "pomper": "Pomper", "harnais": "Harnais",
	"manoeuvre": "Manœuvre"}

## Case de touche en parallélogramme (même case que l'aide « E » du HUD) ; renvoie la largeur.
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
	# même case que l'aide en jeu (hud._key_box) : trait 2,4 px, blanc à 70 %
	draw_polyline(outl, Color(1, 1, 1, 0.7 * a), maxf(1.5, _p(2.4)), true)
	var c := Vector2(x + w * 0.5, y)
	if dir != Vector2.ZERO:
		UITheme.arrow(self, c + Vector2(_p(1), _p(1.5)), dir, _p(16), _p(6.5), Color(SHADE, SHADE.a * a))
		UITheme.arrow(self, c, dir, _p(16), _p(6.5), Color(WHITE, a))
	else:
		var f: Font = UITheme.font_hud()
		var fs := _fs(15)
		var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(c.x - tw * 0.5, y + _p(6)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(WHITE, 0.95 * a))
	var nm := str(KEY_NAMES.get(action, ""))
	if nm != "":
		_text(Vector2(x - sk, y + hh + _p(18)), nm, 12, Color(WHITE, 0.85 * a), true)
	return w + _p(14)

func _keys_of(id: String) -> Array:
	var keys: Array = []
	if not L.has(id):
		return keys
	for kk in L[id].keys:
		match str(kk):
			"steer":
				keys.append_array(_steer_actions())
			"sheet":
				keys.append_array(_sheet_actions())
			_:
				keys.append(str(kk))
	return keys

func _draw() -> void:
	if not active:
		return
	_s = UITheme.ui_scale(self)
	var vp := get_viewport_rect().size
	var a := ease(_show, 0.4)
	var is_fin := _cur == "fin"
	if is_fin and _t > 14.0:
		a *= clampf(1.0 - (_t - 14.0) / 1.0, 0.0, 1.0)
	# contenu de la bulle
	var title := ""
	var body := ""
	var keys: Array = []
	var big := _frz
	if _frz:
		title = _frz_title
		body = _frz_text
		keys = _keys_of(_cur)
		if _frz_title == "Maintenant !":
			keys = ["manoeuvre"]
	elif _cur != "":
		title = str(L[_cur].title)
		body = str(L[_cur].do)
		if is_fin and auto_exit:
			body = "Vous avez les bases. Direction l'accueil."
		keys = _keys_of(_cur)
	else:
		# navigation libre : suggestion après un moment sans leçon
		var rem := _remaining()
		if rem.is_empty() or _idle < IDLE_HINT:
			return
		title = "À essayer"
		body = str(TRY[rem[0]])
		a *= clampf((_idle - IDLE_HINT) / 0.6, 0.0, 1.0)
	if a <= 0.01:
		return
	var w := _p(380) if big else _p(290)
	var tsz := 34.0 if big else 24.0
	var bsz := 17.0 if big else 15.0
	# hauteur du contenu, pour placer la bulle
	var bh := _text_h(body, bsz, w)
	var h := _p(18) + _p(tsz * 1.05) + _p(8) + bh + (_p(76) if not keys.is_empty() else 0.0) + _p(54)
	var an := _anchors(vp)
	var rp: Vector2 = an[0]
	var ap: Vector2 = an[1]
	# la bulle part du point visé, du côté opposé au rider
	var d := ap - rp
	if d.length() < 1.0:
		d = Vector2(1, -0.3)
	d = d.normalized()
	var tl := ap + d * _p(24)
	if d.x < -0.3:
		tl.x -= w
	elif absf(d.x) <= 0.3:
		tl.x -= w * 0.5
	if d.y < -0.3:
		tl.y -= h
	elif absf(d.y) <= 0.3:
		tl.y -= h * 0.5
	# dans l'écran, au-dessus du HUD du bas, sans cacher le rider
	tl.x = clampf(tl.x, _p(24), vp.x - w - _p(24))
	tl.y = clampf(tl.y, _p(70), vp.y - h - _p(230))
	# à côté du rider et de sa voile, jamais dessus : on décale du côté visé, sinon de
	# l'autre, sinon au-dessus
	var rbox: Rect2 = an[2]
	if Rect2(tl, Vector2(w, h)).intersects(rbox):
		var right_x := rbox.end.x + _p(16)
		var left_x := rbox.position.x - w - _p(16)
		var fits_r := right_x + w <= vp.x - _p(24)
		var fits_l := left_x >= _p(24)
		if (d.x >= 0.0 and fits_r) or (not fits_l and fits_r):
			tl.x = right_x
		elif fits_l:
			tl.x = left_x
		else:
			tl.y = clampf(rbox.position.y - h - _p(16), _p(70), vp.y - h - _p(230))
	# mouvement doux : la bulle glisse vers sa place et flotte un peu
	var dt := get_process_delta_time()
	if _bpos.x < 0.0:
		_bpos = tl
	else:
		_bpos = _bpos.lerp(tl, 1.0 - exp(-(7.0 if big else 4.0) * maxf(dt, 0.001)))
	var pos := _bpos + Vector2(0, sin(_clock * 1.8) * _p(3.0))
	pos.x -= _p(20) * (1.0 - a)
	# trait de rappel vers le rider
	var near := Vector2(clampf(rp.x, pos.x, pos.x + w), clampf(rp.y, pos.y, pos.y + h))
	if near.distance_to(rp) > _p(40):
		var from := near + (rp - near).normalized() * _p(8)
		var to := rp + (near - rp).normalized() * _p(26)
		draw_line(from, to, Color(SHADE, SHADE.a * a), maxf(2.0, _p(4.5)), true)
		draw_line(from, to, Color(WHITE, 0.8 * a), maxf(1.5, _p(2.2)), true)
		draw_circle(to, _p(4.5), Color(SHADE, SHADE.a * a), true, -1.0, true)
		draw_circle(to, _p(3.0), Color(WHITE, a), true, -1.0, true)
	var x := pos.x
	var y := pos.y
	# repère : tutoriel + leçons faites
	var n_all := BASE.size() + FREE.size()
	var tag := "%s  ·  %d / %d" % [tr("Tutoriel"), mini(_done.size(), n_all), n_all]
	if is_fin:
		tag = "Tutoriel"
	_text(Vector2(x, y + _p(12)), tag, 12, Color(WHITE, 0.7 * a), true)
	# barre de progression de la leçon
	if _cur != "" and not is_fin and not _frz:
		draw_rect(Rect2(x + _p(1), y + _p(19.5), w * 0.5, maxf(3.0, _p(4))), Color(SHADE, SHADE.a * a))
		draw_rect(Rect2(x, y + _p(18), w * 0.5, maxf(3.0, _p(4))), Color(1, 1, 1, 0.3 * a))
		draw_rect(Rect2(x, y + _p(18), w * 0.5 * clampf(_k, 0.0, 1.0), maxf(3.0, _p(4))), Color(BLUE, a))
	y += _p(18) + _p(tsz * 1.05)
	_text(Vector2(x, y), title, tsz, Color(WHITE, a), true, -1.0, true)
	y += _p(8) + _p(bsz * 1.2)
	_text(Vector2(x, y), body, bsz, Color(WHITE, a), false, w)
	y += bh - _p(bsz * 1.2) + _p(14)
	if not keys.is_empty():
		var kx := x + _p(6)
		for act in keys:
			kx += _key(kx, y + _p(18), act, a)
		y += _p(76)
	# pied : reprendre, validation, état
	if _frz:
		var blink := 0.55 + 0.45 * sin(_clock * 4.0) if _frz_t >= FREEZE_MIN else 0.25
		var kx2 := x + _p(6)
		kx2 += _enter_key(kx2, y + _p(4), a * blink)
		_text(Vector2(kx2, y + _p(10)), "Continuer", 15, Color(WHITE, a * blink), true)
		_text(Vector2(x, y + _p(40)), "{pause} : quitter le tutoriel", 11, Color(WHITE, 0.4 * a), true)
	elif _ok_t >= 0.0 and not is_fin:
		var ka := clampf(_ok_t / 0.15, 0.0, 1.0)
		var vw := _text(Vector2(x, y + _p(10)), "Validé", 22, Color(WHITE, a * ka), true)
		_check(Vector2(x + vw + _p(18), y + _p(2)), a * ka)
	elif _cur != "" and not is_fin:
		if _sub != "":
			_text(Vector2(x, y + _p(6)), _sub, 15, Color(WHITE, 0.8 * a), true)
		var rem2 := _remaining()
		if _done.has("planing") and not rem2.is_empty():
			var names: Array = []
			for id in rem2:
				names.append(tr(str(L[id].title)).to_upper())
			_text(Vector2(x, y + _p(26)), tr("À découvrir") + " : " + "  ·  ".join(names), 11, Color(WHITE, 0.55 * a), false)
		var sw := _text(Vector2(x, y + _p(44)), "Maintenir Entrée : passer", 11, Color(WHITE, 0.4 * a), true)
		if _skip > 0.0:
			draw_rect(Rect2(x, y + _p(48), sw * clampf(_skip / SKIP_HOLD, 0.0, 1.0), maxf(2.0, _p(2))), Color(WHITE, 0.8 * a))
		_text(Vector2(x, y + _p(62)), "{pause} : quitter le tutoriel", 11, Color(WHITE, 0.4 * a), true)

## Case « Entrée » du pied de l'arrêt sur image.
func _enter_key(x: float, y: float, a: float) -> float:
	var hh := _p(12)
	var sk := _p(4)
	var label := tr("Entrée").to_upper()
	var f: Font = UITheme.font_hud()
	var fs := _fs(12)
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + _p(18)
	var box := PackedVector2Array([Vector2(x + sk, y - hh), Vector2(x + w + sk, y - hh),
		Vector2(x + w - sk, y + hh), Vector2(x - sk, y + hh)])
	draw_colored_polygon(box, Color(0.0, 0.03, 0.08, 0.45 * a))
	var outl := box.duplicate()
	outl.append(box[0])
	draw_polyline(outl, Color(1, 1, 1, 0.7 * a), maxf(1.5, _p(2.4)), true)
	draw_string(f, Vector2(x + _p(9), y + _p(5)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(WHITE, 0.95 * a))
	return w + _p(14)

## Coche de validation, traits droits.
func _check(c: Vector2, a: float) -> void:
	var pts := PackedVector2Array([c + Vector2(-_p(9), 0), c + Vector2(-_p(2), _p(7)), c + Vector2(_p(11), -_p(9))])
	draw_polyline(pts, Color(SHADE, SHADE.a * a), _p(8), true)
	draw_polyline(pts, Color(WHITE, a), _p(5), true)
