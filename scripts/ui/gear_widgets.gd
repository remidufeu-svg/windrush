extends RefCounted
## Éléments dessinés de la page TON MATÉRIEL (gear_page.gd) : onglets de pièces, cartes de modèles,
## tailles en silhouettes, curseurs, jauge de toilage, repères posés sur la vue 3D.
## Pas de class_name : const Widgets := preload("res://scripts/ui/gear_widgets.gd").

const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const INK := Color(0.04, 0.07, 0.13)
const DarkCard := preload("res://scripts/ui/dark_card.gd")
const PALE := Color(0.62, 0.72, 0.86, 0.55)
const ADVICE := Color(0.45, 0.76, 1.0)      # bleu clair : tout ce qui est « conseillé »


## Bouton sans fond, redessiné au survol et au focus.
class FlatButton extends Button:
	var sc := 1.0
	var hot := 0.0

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())

	func _process(dt: float) -> void:
		var n := move_toward(hot, 1.0 if (is_hovered() or has_focus()) and not disabled else 0.0, dt * 8.0)
		if n != hot:
			hot = n
			queue_redraw()


## Dessins partagés (les classes internes ne voient pas les fonctions du fichier, seulement ses classes).
class Art:
	## Texte réduit s'il dépasse la largeur donnée.
	static func fit(f: Font, t: String, fs: int, w: float) -> int:
		while fs > 9 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
			fs -= 1
		return fs


	static func draw_tex(ci: CanvasItem, t: Texture2D, box: Rect2, mod: Color = Color.WHITE) -> void:
		var ts := t.get_size()
		var ds := ts * minf(box.size.x / ts.x, box.size.y / ts.y)
		ci.draw_texture_rect(t, Rect2(box.get_center() - ds * 0.5, ds), false, mod)


	## Silhouette d'une pièce posée sur le bas de la boîte, k = taille relative (0..1).
	static func draw_glyph(ci: CanvasItem, kind: String, box: Rect2, k: float, col: Color) -> void:
		var h := box.size.y * k
		var x := box.get_center().x
		var y := box.end.y
		var pts := PackedVector2Array()
		match kind:
			"sail":
				var w := minf(h * 0.42, box.size.x * k)
				h = w / 0.42
				for q in [[0.62, 0.0], [0.4, 0.02], [0.2, 0.35], [0.0, 0.74], [0.45, 0.86], [0.92, 1.0], [1.0, 0.7], [0.9, 0.3]]:
					pts.append(Vector2(x + (float(q[0]) - 0.5) * w, y - h + float(q[1]) * h))
			"fin":
				var w := h * 0.34
				for q in [[0.0, 0.0], [1.0, 0.0], [1.02, 0.35], [1.12, 0.7], [1.2, 0.97], [1.05, 1.0], [0.8, 0.9], [0.45, 0.6], [0.15, 0.25]]:
					pts.append(Vector2(x + (float(q[0]) - 0.6) * w, y - h + float(q[1]) * h))
			"foil", "wing":
				var w := box.size.x * k
				var d := w * (0.2 if kind == "foil" else 0.42)
				var cy := box.end.y - box.size.y * 0.35
				for i in 13:
					var u := float(i) / 12.0 * 2.0 - 1.0
					pts.append(Vector2(x + u * w * 0.5, cy - d * 0.5 + d * 0.7 * u * u))
				for i in 13:
					var u := 1.0 - float(i) / 12.0 * 2.0
					pts.append(Vector2(x + u * w * 0.5, cy + d * 0.5 - d * 0.22 * u * u))
			_:
				var w := minf(h * 0.34, box.size.x * k)
				for i in 24:
					var a := TAU * float(i) / 24.0
					var sy := sin(a)
					pts.append(Vector2(x + cos(a) * w * 0.5 * (1.0 if sy < 0.0 else 1.0 - 0.25 * sy * sy), y - h * 0.5 + sy * h * 0.5))
		ci.draw_colored_polygon(pts, col)
		pts.append(pts[0])
		ci.draw_polyline(pts, col, 1.0, true)


# ==========================================================================================
## Fond : bleu de l'accueil, éclairé derrière le matériel, tramé pour éviter les bandes.
class Backdrop extends ColorRect:
	static func make() -> Backdrop:
		var b := Backdrop.new()
		b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.42)) * vec2(1.5, 1.05);
	float t = smoothstep(0.0, 0.95, length(p));
	vec3 c = mix(vec3(0.24, 0.47, 0.74), vec3(0.035, 0.10, 0.22), t);
	c = mix(c, vec3(0.03, 0.08, 0.18), 0.55 * smoothstep(0.62, 1.0, UV.y));
	float n = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	COLOR = vec4(c + (n - 0.5) / 255.0 * 1.5, 1.0);
}
"""
		var m := ShaderMaterial.new()
		m.shader = sh
		b.material = m
		return b


# ==========================================================================================
## Onglet d'une pièce : image, nom, valeur en cours.
class PartTab extends FlatButton:
	var title := ""
	var value := ""
	var kind := ""
	var thumb: Texture2D
	var selected := false

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if selected:
			draw_rect(r, Color(1, 1, 1, 0.95))
		else:
			DarkCard.paint(self, PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]), hot)
		var ink := INK if selected else Color.WHITE
		var box := Rect2(Vector2(10, 9) * sc, Vector2(size.x - 20.0 * sc, 44.0 * sc))
		if thumb != null:
			if kind == "boom" and not selected:
				draw_rect(box, PALE)
			if kind == "board" or kind == "boom":
				# planche ou wishbone couché dans l'onglet
				var ts := thumb.get_size()
				var k := minf(box.size.x / ts.y, box.size.y / ts.x)
				draw_set_transform(box.get_center(), PI * 0.5, Vector2.ONE * k)
				draw_texture(thumb, -ts * 0.5)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				Art.draw_tex(self, thumb, box.grow(3.0 * sc))
		elif kind == "fine":
			for i in 3:
				var y := box.position.y + (8.0 + 14.0 * i) * sc
				var x0 := box.get_center().x - 26.0 * sc
				draw_line(Vector2(x0, y), Vector2(x0 + 52.0 * sc, y), Color(ink, 0.45), 2.5 * sc)
				draw_circle(Vector2(x0 + [36.0, 16.0, 28.0][i] * sc, y), 5.5 * sc, ink, true, -1.0, true)
		else:
			var g: String = {"fin": "fin", "foil": "foil", "w_foil": "foil", "wing": "wing"}.get(kind, "board")
			var gw := minf(box.size.x, 66.0 * sc)
			Art.draw_glyph(self, g, Rect2(box.get_center().x - gw * 0.5, box.position.y, gw, box.size.y), 0.95, ink)
		var f := UITheme.font_caps(1)
		var t := tr(title)
		UITheme.text(self, f, Vector2(size.x * 0.5, 72.0 * sc), t, Art.fit(f, t, UITheme.px(14, sc), size.x - 8.0 * sc), Color(ink, 0.75), 0)
		var n := UITheme.font_num()
		var v := tr(value)
		UITheme.text(self, n, Vector2(size.x * 0.5, 94.0 * sc), v, Art.fit(n, v, UITheme.px(20, sc), size.x - 10.0 * sc), ink, 0)


# ==========================================================================================
## Carte d'un modèle : grande image et nom ; contour blanc sur le modèle choisi.
class ModelCard extends FlatButton:
	var title := ""
	var thumb: Texture2D
	var selected := false
	var plus := false           # accès au SURF SHOP
	var pale := false           # fond clair derrière un objet fin et noir (wishbone)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var a := 0.35 if disabled else 1.0
		if selected:
			draw_rect(r, Color(1, 1, 1, 0.2))
		else:
			DarkCard.paint(self, PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]), hot)
		var box := Rect2(Vector2(8, 8) * sc, Vector2(size.x - 16.0 * sc, size.y - 46.0 * sc))
		if plus:
			var c := box.get_center()
			var l := 15.0 * sc
			draw_line(c - Vector2(l, 0), c + Vector2(l, 0), Color(1, 1, 1, 0.85), 4.0 * sc)
			draw_line(c - Vector2(0, l), c + Vector2(0, l), Color(1, 1, 1, 0.85), 4.0 * sc)
		elif thumb != null:
			if pale:
				draw_rect(box, PALE)
			Art.draw_tex(self, thumb, box.grow(3.0 * sc * hot), Color(1, 1, 1, a))
		var f := UITheme.font_num()
		var t := tr(title)
		UITheme.text(self, f, Vector2(size.x * 0.5, size.y - 13.0 * sc), t, Art.fit(f, t, UITheme.px(20, sc), size.x - 12.0 * sc), Color(1, 1, 1, a), 0)
		if selected:
			draw_rect(r.grow(-1.5 * sc), Color.WHITE, false, 3.0 * sc)


# ==========================================================================================
## Tailles d'une pièce, dessinées à l'échelle. La taille conseillée porte un repère bleu clair.
class SizePicker extends Control:
	signal picked(v: float)
	var sc := 1.0
	var title := ""
	var glyph := "board"
	var values: Array = []
	var current := 0.0
	var advised := -1.0
	var value_text := ""
	var detail := ""
	var locked := false
	var _hover := -1
	var _down := false

	func _ready() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_exited.connect(func() -> void:
			_hover = -1
			queue_redraw())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _cell() -> float:
		return minf(size.x / maxf(values.size(), 1.0), 114.0 * sc)

	func _index(x: float) -> int:
		return clampi(int(x / _cell()), 0, values.size() - 1)

	func _pick(i: int) -> void:
		if locked or i < 0 or i >= values.size() or is_equal_approx(float(values[i]), current):
			return
		picked.emit(float(values[i]))

	func _gui_input(e: InputEvent) -> void:
		if values.is_empty():
			return
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_down = e.pressed
			if _down:
				grab_focus()
				_pick(_index(e.position.x))
			accept_event()
		elif e is InputEventMouseMotion:
			var i := _index(e.position.x)
			if i != _hover:
				_hover = i
				queue_redraw()
			if _down:
				_pick(i)
		elif e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true):
			_pick(_current_index() + (1 if e.is_action_pressed("ui_right", true) else -1))
			accept_event()

	func _current_index() -> int:
		for i in values.size():
			if absf(float(values[i]) - current) < 0.05:
				return i
		return -1

	func _draw() -> void:
		var tl := tr(title).to_upper()
		UITheme.text(self, UITheme.font_caps(2), Vector2(0, 24.0 * sc), tl, UITheme.px(16, sc), Color(1, 1, 1, 0.75))
		var vw := UITheme.font_num().get_string_size(value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.px(32, sc)).x
		UITheme.text(self, UITheme.font_num(), Vector2(size.x, 28.0 * sc), value_text, UITheme.px(32, sc), Color.WHITE, 1)
		if detail != "":
			UITheme.text(self, UITheme.font(), Vector2(size.x - vw - 12.0 * sc, 27.0 * sc), tr(detail), UITheme.px(17, sc), Color(1, 1, 1, 0.7), 1)
		if values.is_empty():
			return
		var top := 40.0 * sc
		var bottom := size.y - 24.0 * sc
		var cw := _cell()
		var big := 0.0
		var small := INF
		for v in values:
			big = maxf(big, float(v))
			if float(v) > 0.0:
				small = minf(small, float(v))
		var ci := _current_index()
		var fs := UITheme.px(17 if values.size() < 10 else 15, sc)
		for i in values.size():
			var v := float(values[i])
			var r := Rect2(Vector2(cw * i, top), Vector2(cw, bottom - top))
			var on := i == ci
			if on:
				draw_rect(Rect2(r.position + Vector2(1, 0), Vector2(cw - 2.0, size.y - top)), Color(1, 1, 1, 0.96))
			elif i == _hover and not locked:
				draw_rect(Rect2(r.position + Vector2(1, 0), Vector2(cw - 2.0, size.y - top)), Color(1, 1, 1, 0.12))
			var ink := INK if on else Color(1, 1, 1, 0.62 if i != _hover else 0.95)
			var box := Rect2(r.position + Vector2(cw * 0.1, 20.0 * sc), Vector2(cw * 0.8, r.size.y - 26.0 * sc))
			if v <= 0.0:
				UITheme.text_mid(self, UITheme.font_num(), box.get_center(), "A", UITheme.px(34, sc), ink, 0)
			else:
				# écart de taille accentué : les silhouettes voisines se distinguent
				var k := 1.0 if big <= small else lerpf(0.55, 1.0, (v - small) / (big - small))
				Art.draw_glyph(self, glyph, box, k, ink)
			var t := "AUTO" if v <= 0.0 else (UITheme.fr(v) if glyph == "sail" else str(roundi(v)))
			UITheme.text(self, UITheme.font_bold(), Vector2(r.get_center().x, size.y - 7.0 * sc), t, fs, INK if on else Color(1, 1, 1, 0.85), 0)
			if absf(v - advised) < 0.05:
				var c := Vector2(r.get_center().x, top + 9.0 * sc)
				var d := 6.0 * sc
				draw_colored_polygon(PackedVector2Array([c + Vector2(-d, -d * 0.7), c + Vector2(d, -d * 0.7), c + Vector2(0, d * 0.7)]), ShopStyle.BLUE if on else ADVICE)
		draw_line(Vector2(0, bottom), Vector2(cw * values.size(), bottom), Color(1, 1, 1, 0.25), 1.0)
		if has_focus():
			draw_rect(Rect2(Vector2(0, top), Vector2(cw * values.size(), size.y - top)), Color(1, 1, 1, 0.5), false, 1.5 * sc)


# ==========================================================================================
## Curseur d'un réglage fin : les deux bouts disent ce qu'on gagne, la phrase explique la position.
class Tuner extends VBoxContainer:
	signal moved(x: float)
	signal touched
	var _val: Label
	var _hint: Label
	var _sl: HSlider

	func build(s: float, title: String, lo: String, hi: String, hinted: bool) -> void:
		add_theme_constant_override("separation", roundi(2.0 * s))
		var top := HBoxContainer.new()
		add_child(top)
		var l := Label.new()
		l.text = title
		l.add_theme_font_override("font", UITheme.font_num())
		l.add_theme_font_size_override("font_size", UITheme.px(24, s))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(l)
		_val = Label.new()
		_val.add_theme_font_override("font", UITheme.font_num())
		_val.add_theme_font_size_override("font_size", UITheme.px(24, s))
		top.add_child(_val)
		_sl = HSlider.new()
		_sl.min_value = 0.0
		_sl.max_value = 1.0
		_sl.step = 0.05
		_sl.custom_minimum_size = Vector2(0, 28.0 * s)
		_sl.value_changed.connect(func(x: float) -> void:
			touched.emit()
			moved.emit(x))
		_sl.drag_started.connect(func() -> void: touched.emit())
		_sl.focus_entered.connect(func() -> void: touched.emit())
		add_child(_sl)
		var ends := HBoxContainer.new()
		add_child(ends)
		for i in 2:
			var e := Label.new()
			e.text = [lo, hi][i]
			e.add_theme_font_size_override("font_size", UITheme.px(17, s))
			e.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
			e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			e.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
			ends.add_child(e)
		_hint = Label.new()
		_hint.visible = hinted
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", UITheme.px(16, s))
		_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.68))
		_hint.custom_minimum_size = Vector2(0, 62.0 * s)
		add_child(_hint)
		if not hinted:
			var g := Control.new()
			g.custom_minimum_size = Vector2(0, 10.0 * s)
			add_child(g)

	func value() -> float:
		return _sl.value

	func show_value(x: float, text: String, hint: String) -> void:
		_sl.set_value_no_signal(x)
		_val.text = text
		_hint.text = hint


# ==========================================================================================
## Toilage pour le vent du moment. Les zones ont les mêmes limites que le verdict du jeu
## (Windsurfer._power_label) : le curseur et le texte disent toujours la même chose.
class PowerGauge extends Control:
	const LOW := -0.55
	const HIGH := 0.6
	var sc := 1.0
	var value := 0.0
	var label := ""
	var wind := 0.0
	var _shown := 0.0

	func _process(dt: float) -> void:
		if absf(_shown - value) > 0.002:
			_shown = lerpf(_shown, value, 1.0 - exp(-8.0 * dt))
			queue_redraw()

	func _x(v: float) -> float:
		return size.x * (0.5 + 0.5 * clampf(v, -1.0, 1.0))

	func _draw() -> void:
		UITheme.text(self, UITheme.font_title(), Vector2(0, 32.0 * sc), tr(label), UITheme.px(38, sc), Color.WHITE)
		UITheme.text(self, UITheme.font(), Vector2(size.x, 30.0 * sc), tr("Vent %d nds") % roundi(wind), UITheme.px(20, sc), Color(1, 1, 1, 0.85), 1)
		var y := 58.0 * sc
		var h := 14.0 * sc
		var a := _x(LOW)
		var b := _x(HIGH)
		var g := 3.0 * sc
		draw_rect(Rect2(0, y, a - g, h), Color(1, 1, 1, 0.2))
		draw_rect(Rect2(a, y, b - a, h), ADVICE)
		draw_rect(Rect2(b + g, y, size.x - b - g, h), Color(1, 1, 1, 0.2))
		var x := clampf(_x(_shown), 4.0 * sc, size.x - 4.0 * sc)
		draw_rect(Rect2(x - 6.0 * sc, y - 9.0 * sc, 12.0 * sc, h + 18.0 * sc), INK)
		draw_rect(Rect2(x - 3.5 * sc, y - 7.0 * sc, 7.0 * sc, h + 14.0 * sc), Color.WHITE)
		var f := UITheme.font()
		var fs := UITheme.px(16, sc)
		var ty := y + h + 26.0 * sc
		UITheme.text(self, f, Vector2(0, ty), tr("Pas assez"), fs, Color(1, 1, 1, 0.75))
		UITheme.text(self, f, Vector2((a + b) * 0.5, ty), tr("Bonne puissance"), fs, Color(1, 1, 1, 0.95), 0)
		UITheme.text(self, f, Vector2(size.x, ty), tr("Trop"), fs, Color(1, 1, 1, 0.75), 1)


# ==========================================================================================
## Grand chiffre en nœuds, avec l'écart apporté par le dernier changement.
class BigNumber extends Control:
	var sc := 1.0
	var title := ""
	var lower_better := false
	var _v := -1
	var _d := 0

	func set_value(v: int) -> void:
		if v == _v:
			return
		_d = 0 if _v < 0 else v - _v
		_v = v
		queue_redraw()

	func _draw() -> void:
		UITheme.text(self, UITheme.font(), Vector2(0, 18.0 * sc), tr(title), UITheme.px(18, sc), Color(1, 1, 1, 0.75))
		if _v < 0:
			return
		var y := 66.0 * sc
		var x := UITheme.text(self, UITheme.font_title(), Vector2(0, y), str(_v), UITheme.px(52, sc), Color.WHITE)
		x = UITheme.font_title().get_string_size(str(_v), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.px(52, sc)).x
		UITheme.text(self, UITheme.font(), Vector2(x + 8.0 * sc, y), tr("nds"), UITheme.px(20, sc), Color(1, 1, 1, 0.8))
		if _d != 0:
			var good := (_d < 0) == lower_better
			UITheme.text(self, UITheme.font_num(), Vector2(x + 8.0 * sc, y - 24.0 * sc), "%+d" % _d, UITheme.px(22, sc), ADVICE if good else Color(1, 1, 1, 0.6))


# ==========================================================================================
## Une qualité du matériel : nom, barre, et trait à l'ancienne valeur après un changement.
class StatBar extends Control:
	var sc := 1.0
	var title := ""
	var _v := -1.0
	var _old := -1.0
	var _shown := 0.0

	func set_value(v: float) -> void:
		if absf(v - _v) < 0.005:
			return
		_old = _v
		_v = v
		queue_redraw()

	func _process(dt: float) -> void:
		if _v >= 0.0 and absf(_shown - _v) > 0.002:
			_shown = lerpf(_shown, _v, 1.0 - exp(-8.0 * dt))
			queue_redraw()

	func _draw() -> void:
		UITheme.text_mid(self, UITheme.font(), Vector2(0, size.y * 0.5), tr(title), UITheme.px(18, sc), Color(1, 1, 1, 0.9))
		var x0 := size.x * 0.42
		var w := size.x - x0
		var h := 10.0 * sc
		var y := (size.y - h) * 0.5
		draw_rect(Rect2(x0, y, w, h), Color(1, 1, 1, 0.16))
		draw_rect(Rect2(x0, y, w * _shown, h), Color.WHITE)
		if _old >= 0.0:
			draw_rect(Rect2(x0 + w * _old - 1.5 * sc, y - 4.0 * sc, 3.0 * sc, h + 8.0 * sc), ADVICE)


# ==========================================================================================
## Repère cliquable posé sur une pièce de la vue 3D.
class Spot extends FlatButton:
	const DOT := 34.0
	var title := ""
	var side := 1

	func _ready() -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var f := UITheme.font_caps(1)
		size = Vector2(DOT * sc + f.get_string_size(tr(title), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.px(16, sc)).x + 10.0 * sc, DOT * sc)

	func place(p: Vector2) -> void:
		var r := DOT * 0.5 * sc
		position = p - Vector2(r if side > 0 else size.x - r, r)

	func _draw() -> void:
		var r := DOT * 0.5 * sc
		var c := Vector2(r if side > 0 else size.x - r, r)
		draw_circle(c, (9.0 + 3.0 * hot) * sc, Color(INK, 0.55), true, -1.0, true)
		draw_arc(c, (9.0 + 3.0 * hot) * sc, 0.0, TAU, 32, Color.WHITE, 2.0 * sc, true)
		draw_circle(c, 3.5 * sc, Color.WHITE, true, -1.0, true)
		var x := c.x + side * 18.0 * sc
		var f := UITheme.font_caps(1)
		var fs := UITheme.px(16, sc)
		var t := tr(title)
		var y := r + 6.0 * sc
		draw_string_outline(f, Vector2(x if side > 0 else x - f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, roundi(5.0 * sc), Color(INK, 0.6))
		UITheme.text(self, f, Vector2(x, y), t, fs, Color(1, 1, 1, 0.85 + 0.15 * hot), -1 if side > 0 else 1)
