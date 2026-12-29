extends CanvasLayer
## Interface à la manette, par-dessus toutes les pages : cadre lumineux autour du bouton sélectionné, touche Xbox
## sur les boutons, rappel des touches en bas de l'écran, et une sélection toujours présente (sans elle, ni la croix
## ni A ne font rien). Rien ne s'affiche au clavier et à la souris. Créé par pad.gd, un seul pour tout le jeu.
##
## Une page se déclare avec PadUi.scope(node, priorité). Elle peut avoir :
##   pad_active() -> bool        la page est à l'écran (sinon : elle est visible)
##   pad_first() -> Control      premier bouton à sélectionner (sinon : le premier trouvé)
##   pad_hints() -> Array        [[touche, texte], ...] à la place de A et B
##   pad_focus_rect() -> Rect2   page qui dessine ses boutons elle-même : celui qui est sélectionné
##   pad_press(bouton) -> bool   touche propre à la page ; pad_badges() -> [[touche, Rect2], ...] pour la montrer
##   pad_busy() -> bool          page en construction : on attend avant de sélectionner
## Un bouton peut avoir sa propre touche : PadUi.key(bouton, JOY_BUTTON_Y). Une rangée d'onglets se change avec
## LB / RB : PadUi.tabs(rangée, func(d)), ou tab_row si chaque onglet est un bouton. Objets sans cadre net : meta
## "pad_soft". Aperçu 3D tourné au stick droit : groupe "pad_spin" (variables _yaw et _idle, ou pad_spin(dx)).
## Pas de class_name : const PadUi := preload("res://scripts/ui/pad_ui.gd").

const Pad := preload("res://scripts/core/pad.gd")
const Glyph := preload("res://scripts/ui/pad_glyph.gd")
const G_SCOPE := &"pad_scope"
const G_KEY := &"pad_key"
const G_TABS := &"pad_tabs"

const RING := Color(1.0, 1.0, 1.0)
const GLOW := Color(0.36, 0.72, 1.0)
const SPIN := 2.6            # rad/s : objet 3D tourné au stick droit
const SCROLL := 1500.0       # px/s à 1080p : page défilée au stick droit

static var capture := false  # la page CONTROLS attend une touche : on ne la prend pas

var _d: Control
var _rect := Rect2()         # cadre affiché, qui glisse d'un bouton à l'autre
var _had := false
var _t := 0.0
var _scope: Node
var _hid := false
static var _tab_out := -1    # image où un onglet a perdu la sélection


# --- Déclarations ---------------------------------------------------------------------

static func scope(n: Node, prio: int) -> void:
	n.set_meta("pad_prio", prio)
	n.add_to_group(G_SCOPE)


static func key(c: Control, button: int) -> void:
	c.set_meta("pad_key", button)
	c.add_to_group(G_KEY)


## area() -> Rect2 : place des onglets, s'ils ne sont pas des nœuds (page dessinée).
static func tabs(c: Control, step: Callable, area := Callable()) -> void:
	c.set_meta("pad_step", step)
	if area.is_valid():
		c.set_meta("pad_area", area)
	c.add_to_group(G_TABS)


static func unkey(c: Control) -> void:
	if c.is_in_group(G_KEY):
		c.remove_from_group(G_KEY)


## Onglets qui sont des boutons : LB / RB passe au suivant, et un onglet s'ouvre dès qu'il est sélectionné.
## En revenant du contenu, on retombe sur l'onglet ouvert, pas sur le plus proche à l'écran.
static func tab_row(box: Control, btns: Array, cur: Callable, show: Callable) -> void:
	tabs(box, func(d: int) -> void:
		var i := posmod(int(cur.call()) + d, btns.size())
		show.call(i)
		(btns[i] as Control).grab_focus(),
		func() -> Rect2: return (btns[0] as Control).get_global_rect().merge((btns[-1] as Control).get_global_rect()))
	for i in btns.size():
		var b: Control = btns[i]
		b.focus_exited.connect(func() -> void: _tab_out = Engine.get_process_frames())
		b.focus_entered.connect(func() -> void:
			if not Pad.on or int(cur.call()) == i:
				return
			if _tab_out == Engine.get_process_frames():
				show.call(i)
			else:
				(btns[int(cur.call())] as Control).grab_focus.call_deferred())


# --- Vie ------------------------------------------------------------------------------

func _ready() -> void:
	layer = 19               # sous la transition d'écran
	process_mode = Node.PROCESS_MODE_ALWAYS
	_d = Control.new()
	_d.set_anchors_preset(Control.PRESET_FULL_RECT)
	_d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_d.draw.connect(_paint)
	add_child(_d)


func current() -> Node:
	var best: Node = null
	var bp := -1
	for n in get_tree().get_nodes_in_group(G_SCOPE):
		var up: bool = n.pad_active() if n.has_method("pad_active") else (n is CanvasItem and (n as CanvasItem).is_visible_in_tree())
		if up and int(n.get_meta("pad_prio")) > bp:
			best = n
			bp = int(n.get_meta("pad_prio"))
	return best


func _process(dt: float) -> void:
	# la dernière à entrer dans l'arbre reçoit les touches la première : on reste au bout
	var root := get_parent()
	if get_index() != root.get_child_count() - 1:
		root.move_child.call_deferred(self, -1)
	_t += dt
	var now := current()
	Pad.menu = now != null
	_scope = now if Pad.on else null
	# curseur de la souris caché tant qu'on tient la manette
	if Pad.on and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		_hid = true
	elif not Pad.on and _hid:
		_hid = false
		if Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_d.visible = _scope != null
	if not Pad.on:
		_back_focus(true)
	if _scope == null:
		_had = false
		return
	_back_focus(false)
	_ensure_focus()
	_right_stick(dt)
	var r := focus_rect()
	if r.size == Vector2.ZERO:
		_had = false
	elif not _had:
		_had = true
		_rect = r
	else:
		var k := 1.0 - exp(-26.0 * dt)
		_rect = Rect2(_rect.position.lerp(r.position, k), _rect.size.lerp(r.size, k))
	_d.queue_redraw()


## À la manette, la flèche de retour n'est pas dans le parcours des flèches (B la remplace) : elle attrapait la
## sélection dès qu'on dépassait le bord d'une page.
func _back_focus(on: bool) -> void:
	for c in get_tree().get_nodes_in_group(&"pad_back"):
		if on and c.has_meta("pad_fm"):
			(c as Control).focus_mode = c.get_meta("pad_fm")
			c.remove_meta("pad_fm")
		elif not on and not c.has_meta("pad_fm"):
			c.set_meta("pad_fm", (c as Control).focus_mode)
			(c as Control).focus_mode = Control.FOCUS_NONE


func _focus() -> Control:
	var f := get_viewport().gui_get_focus_owner()
	return f if f != null and f.is_visible_in_tree() and _scope != null and (f == _scope or _scope.is_ancestor_of(f)) else null


func _ensure_focus() -> void:
	if _focus() != null or ScreenTransition.busy() or (_scope.has_method("pad_busy") and _scope.pad_busy()):
		return
	var c: Control = _scope.pad_first() if _scope.has_method("pad_first") else null
	if c == null or not c.is_visible_in_tree():
		c = first_in(_scope)
	if c != null:
		c.grab_focus()


## Premier élément sélectionnable, sans la flèche de retour (B la remplace).
static func first_in(n: Node) -> Control:
	for ch in n.get_children():
		if ch is CanvasItem and not (ch as CanvasItem).visible:
			continue
		if ch is Control and (ch as Control).focus_mode == Control.FOCUS_ALL and not ch.has_meta("pad_back") \
				and not (ch is BaseButton and (ch as BaseButton).disabled):
			return ch
		var r := first_in(ch)
		if r != null:
			return r
	return null


## Rectangle du bouton sélectionné, coupé par la zone qui défile ; vide s'il n'y a rien à encadrer.
func focus_rect() -> Rect2:
	if _scope.has_method("pad_focus_rect"):
		var pr: Rect2 = _scope.pad_focus_rect()
		if pr.size != Vector2.ZERO:
			return pr
	var f := _focus()
	if f == null:
		return Rect2()
	if f.has_method("pad_focus_rect"):
		return f.pad_focus_rect()
	var r := f.get_global_rect()
	if r.size.x > _d.size.x * 0.9 and r.size.y > _d.size.y * 0.8:
		return Rect2()
	var p := f.get_parent()
	while p != null:
		if p is ScrollContainer:
			r = r.intersection((p as Control).get_global_rect().grow(6.0))
		p = p.get_parent()
	return r


# --- Touches --------------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if capture or not Pad.on or _scope == null or not is_instance_valid(_scope):
		return
	if not (e is InputEventJoypadButton) or not e.pressed or ScreenTransition.busy():
		return
	var b: int = (e as InputEventJoypadButton).button_index
	if b == JOY_BUTTON_LEFT_SHOULDER or b == JOY_BUTTON_RIGHT_SHOULDER:
		var t := _tabs()
		if t != null:
			get_viewport().set_input_as_handled()
			(t.get_meta("pad_step") as Callable).call(1 if b == JOY_BUTTON_RIGHT_SHOULDER else -1)
		return
	if _scope.has_method("pad_press") and _scope.pad_press(b):
		get_viewport().set_input_as_handled()
		return
	for c in _keys():
		if int(c.get_meta("pad_key")) == b:
			get_viewport().set_input_as_handled()
			(c as BaseButton).pressed.emit()
			return


func _in_scope(group: StringName) -> Array:
	return get_tree().get_nodes_in_group(group).filter(func(c: Node) -> bool:
		return (c as Control).is_visible_in_tree() and (c == _scope or _scope.is_ancestor_of(c)))


func _keys() -> Array:
	return _in_scope(G_KEY).filter(func(c: Node) -> bool: return not (c as BaseButton).disabled)


func _tabs() -> Control:
	var l := _in_scope(G_TABS)
	return l[-1] if not l.is_empty() else null


## Stick droit : tourne l'objet 3D de la page (gauche / droite), fait défiler la page (haut / bas).
func _right_stick(dt: float) -> void:
	var v := Pad.look(Pad.dev)
	if v == Vector2.ZERO:
		return
	if absf(v.x) > 0.05:
		for n in _in_scope(&"pad_spin"):
			if n.has_method("pad_spin"):
				n.pad_spin(v.x * SPIN * dt)
			else:
				n.set("_yaw", float(n.get("_yaw")) + v.x * SPIN * dt)
				n.set("_idle", 0.0)
	var f := _focus()
	if f != null and f.has_method("pad_scroll"):
		f.pad_scroll(-v.y * SCROLL * dt)
		return
	var p: Node = f
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p != null and absf(v.y) > 0.05:
		(p as ScrollContainer).scroll_vertical -= roundi(v.y * SCROLL * dt * UITheme.ui_scale(_d))


# --- Dessin ---------------------------------------------------------------------------

func _paint() -> void:
	if _scope == null or not is_instance_valid(_scope) or ScreenTransition.busy():
		return
	var s := UITheme.ui_scale(_d)
	var f := _focus()
	for c in _keys():
		if c != f:
			_badge("b:%d" % int(c.get_meta("pad_key")), shape(c, 0.0), s)
	if _scope.has_method("pad_badges"):
		for it in _scope.pad_badges():
			var q: Rect2 = it[1]
			_badge(it[0], PackedVector2Array([q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]), s)
	for c in get_tree().get_nodes_in_group(&"pad_back"):
		if (c as Control).is_visible_in_tree() and (c == _scope or _scope.is_ancestor_of(c)):
			var br := (c as Control).get_global_rect()
			Glyph.draw(_d, "b:1", Vector2(br.position.x - 27.0 * s, br.get_center().y + 2.0 * s), 34.0 * s)
	_paint_tabs(s)
	if _had:
		_paint_focus(f, s)
	_paint_hints(s)


func _paint_tabs(s: float) -> void:
	var t := _tabs()
	if t == null:
		return
	var r: Rect2 = (t.get_meta("pad_area") as Callable).call() if t.has_meta("pad_area") else t.get_global_rect()
	var h := 27.0 * s
	if r.size.y > r.size.x:      # onglets en colonne : au-dessus et en dessous
		var x := r.position.x + 40.0 * s
		Glyph.draw(_d, "b:9", Vector2(x, r.position.y - 22.0 * s), h)
		Glyph.draw(_d, "b:10", Vector2(x, r.end.y + 24.0 * s), h)
	else:
		Glyph.draw(_d, "b:9", Vector2(r.position.x - 25.0 * s, r.get_center().y), h)
		Glyph.draw(_d, "b:10", Vector2(r.end.x + 27.0 * s, r.get_center().y), h)


## Touche d'un bouton : dans son coin haut droit, ou à cheval sur le bord droit s'il est bas.
func _badge(code: String, p: PackedVector2Array, s: float) -> void:
	var h := 36.0 * s
	Glyph.draw(_d, code, _spot(p, h, s), h)


static func small(p: PackedVector2Array, s: float) -> bool:
	return p[1].x - p[0].x < 76.0 * s and p[2].y - p[1].y < 66.0 * s


func _spot(p: PackedVector2Array, h: float, s: float) -> Vector2:
	var c := p[1] + Vector2(-h * 0.72, h * 0.72)
	if small(p, s):              # pastille de couleur : au-dessus du coin, sans cacher les voisines
		c = p[1] + Vector2(h * 0.2, -h * 0.25)
	elif p[2].y - p[1].y < 125.0 * s and p[1].x - p[0].x > 1.5 * (p[2].y - p[1].y):
		c = (p[1] + p[2]) * 0.5 + Vector2(h * 0.3, 0.0)
	return c.clamp(Vector2(h, h) * 0.6, _d.size - Vector2(h, h) * 0.6)


## Contour d'un bouton à l'écran, élargi de g : haut gauche, haut droite, bas droite, bas gauche.
func shape(f: Control, g: float, r := Rect2()) -> PackedVector2Array:
	if f != null and f.has_method("pad_shape"):
		return f.pad_shape(g)
	if f != null and f.has_method("_poly"):
		var out := PackedVector2Array()
		var xf := f.get_global_transform()
		var l: PackedVector2Array = f.call("_poly")
		for i in 4:
			out.append(xf * l[i] + Vector2(g if i in [1, 2] else -g, g if i > 1 else -g))
		return out
	r = (r if r.size != Vector2.ZERO else f.get_global_rect()).grow(g)
	var k := 0.0
	if f != null and f.has_meta("pad_rect"):   # onglet souligné : du texte sans fond
		r = r.grow_individual(10.0, 0.0, 10.0, 0.0)
	elif f is Button and not (f is CheckButton) and not (f is OptionButton) and not (f as Button).flat:
		k = UITheme.BUTTON_SKEW * r.size.y
	return PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(k, 0), Vector2(r.position.x, r.end.y)])


func _paint_focus(f: Control, s: float) -> void:
	var pulse := 0.5 + 0.5 * sin(_t * 4.2)
	var soft := f != null and f.has_meta("pad_soft")
	var g := (5.0 + 1.5 * pulse) * s
	var pts := shape(f if f != null or not _scope.has_method("pad_shape") else _scope, g, _rect)
	if not soft:
		var loop := pts.duplicate()
		loop.append(pts[0])
		loop.append(pts[1])
		_d.draw_polyline(loop, Color(GLOW, 0.13 + 0.07 * pulse), 17.0 * s, true)
		_d.draw_polyline(loop, Color(GLOW, 0.30 + 0.12 * pulse), 9.0 * s, true)
		_d.draw_polyline(loop, RING, maxf(2.0, 3.4 * s), true)
	else:                        # objet posé sur le fond : lueur seule, sans trait net
		var halo := pts.duplicate()
		halo.append(pts[0])
		halo.append(pts[1])
		for w in [56.0, 46.0, 37.0, 29.0, 22.0, 15.0, 9.0]:
			_d.draw_polyline(halo, Color(GLOW.lightened(0.25), 0.05 + 0.025 * pulse), w * s, true)
	# touche à presser : A, ou la croix pour ce qui se règle à gauche et à droite
	var side: bool = f is Range or (f != null and f.has_meta("pad_side"))
	var code := "nav" if side else "b:0"
	var h := (28.0 if small(pts, s) else (34.0 if pts[2].y - pts[1].y < 66.0 * s else 40.0)) * s
	if not (f is BaseButton and (f as BaseButton).disabled):   # objet verrouillé : rien à valider
		Glyph.draw(_d, code, _spot(pts, h, s), h * (1.0 + 0.05 * pulse))


## Rappel des touches de la page, en bas à droite.
func _paint_hints(s: float) -> void:
	var hints: Array = _scope.pad_hints() if _scope.has_method("pad_hints") else [["b:0", "Valider"], ["b:1", "Retour"]]
	if _tabs() != null:
		hints = hints + [["b:9", ""], ["b:10", "Onglets"]]
	if hints.is_empty():
		return
	var font := UITheme.font_num()
	var fs := UITheme.px(19, s)
	var h := 30.0 * s
	var gap := 9.0 * s
	var w := 0.0
	for it in hints:
		w += Glyph.width(it[0], h) + gap
		if it[1] != "":
			w += font.get_string_size(tr(it[1]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 26.0 * s
	var y := _d.size.y - 27.0 * s
	var x := _d.size.x - 40.0 * s - w
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.05, 0.10, 0.62)
	bg.set_corner_radius_all(roundi(6.0 * s))
	_d.draw_style_box(bg, Rect2(x - 16.0 * s, y - 21.0 * s, w + 16.0 * s, 42.0 * s))
	for it in hints:
		var gw := Glyph.width(it[0], h)
		Glyph.draw(_d, it[0], Vector2(x + gw * 0.5, y), h)
		x += gw + gap
		if it[1] != "":
			var t := tr(it[1]).to_upper()
			_d.draw_string(font, Vector2(x, y + fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
			x += font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 26.0 * s
