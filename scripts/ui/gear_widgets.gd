extends RefCounted
## Éléments dessinés de la page TON MATÉRIEL (gear_page.gd) : onglets de pièces, cartes de modèles,
## tailles en images à l'échelle, curseurs, jauge de toilage, repères posés sur la vue 3D.
## Pas de class_name : const Widgets := preload("res://scripts/ui/gear_widgets.gd").

const INK := Color(0.04, 0.07, 0.13)
const SOFT := Color(0.85, 0.915, 0.985)     # clair teinté de bleu : jamais de blanc pur sur une forme
const PICK := Color(0.4, 0.62, 0.9, 0.42)   # fond de ce qui est choisi (onglet, taille, modèle)
const EDGE := Color(0.66, 0.83, 1.0, 0.9)   # son contour
const DarkCard := preload("res://scripts/ui/dark_card.gd")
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


	## Molette de réglage : graduations autour, allumées jusqu'au repère.
	static func dial(ci: CanvasItem, c: Vector2, rad: float, sc: float) -> void:
		const N := 11
		const AT := 7                # graduation montrée par le repère
		var a0 := deg_to_rad(135.0)
		var da := deg_to_rad(270.0) / (N - 1)
		for i in N:
			var d := Vector2.from_angle(a0 + da * i)
			ci.draw_line(c + d * rad * 0.84, c + d * rad * 1.1, ADVICE if i <= AT else Color(SOFT, 0.35), 2.4 * sc, true)
		ci.draw_circle(c, rad * 0.64, SOFT, true, -1.0, true)
		var p := Vector2.from_angle(a0 + da * AT)
		ci.draw_line(c + p * rad * 0.16, c + p * rad * 0.48, INK, 3.4 * sc, true)


	static func draw_tex(ci: CanvasItem, t: Texture2D, box: Rect2, sc: float, mod: Color = Color.WHITE) -> void:
		var ts := t.get_size()
		var ds := ts * minf(box.size.x / ts.x, box.size.y / ts.y)
		draw_lit(ci, t, Rect2(box.get_center() - ds * 0.5, ds), sc, mod)


	const HALO := 13.0           # portée de la lueur, en pixels de maquette
	const GLOW := 0.42           # opacité de la lueur au plus fort (au ras d'un grand objet : environ la moitié)
	const DARK := 0.28           # luminosité moyenne sous laquelle un objet se perd sur le fond bleu
	static var _dark := {}       # texture -> silhouette (niveaux d'alpha), ou null si l'objet est assez clair
	static var _glows := {}      # texture et taille -> [lueur floue, marge relative]

	## Image, avec une lueur blanche diffuse derrière si l'objet est trop sombre pour le fond.
	static func draw_lit(ci: CanvasItem, t: Texture2D, r: Rect2, sc: float, mod: Color = Color.WHITE) -> void:
		var id := t.get_instance_id()
		if not _dark.has(id):
			_dark[id] = _silhouette(t)
		if _dark[id] != null and r.size.x > 1.0 and r.size.y > 1.0:
			var side := maxf(r.size.x, r.size.y)
			var key := "%d/%d" % [id, roundi(side / 24.0)]   # le grossissement au survol garde la même lueur
			if not _glows.has(key):
				_glows[key] = _glow(_dark[id], HALO * sc / side)
			var g: Array = _glows[key]
			ci.draw_texture_rect(g[0], Rect2(r.position - r.size * g[1], r.size * (Vector2.ONE + 2.0 * g[1])), false, Color(1, 1, 1, GLOW * mod.a))
			if mod.a > 0.5:
				mod.a = 1.0          # opaque : sinon la lueur se voit à travers et grise l'objet
		ci.draw_texture_rect(t, r, false, mod)


	static func _silhouette(t: Texture2D) -> Image:
		var img := t.get_image()
		if img == null or img.is_empty():
			return null
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		var k := minf(1.0, 96.0 / maxf(img.get_width(), img.get_height()))
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_TRILINEAR)
		var px := img.get_data()
		var sum := 0.0
		var n := 0.0
		for i in range(0, px.size(), 4):
			var a := px[i + 3] / 255.0
			sum += a * (0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2]) / 255.0
			n += a
		return null if n <= 0.0 or sum / n > DARK else img


	## Silhouette blanche floutée ; reach : portée du flou par rapport au grand côté de l'objet.
	static func _glow(sil: Image, reach: float) -> Array:
		var w := sil.get_width()
		var h := sil.get_height()
		var rad := maxi(1, roundi(reach * maxf(w, h) / 3.0))   # trois passes : portée totale de 3 x rad
		var pad := rad * 3 + 1
		var bw := w + pad * 2
		var bh := h + pad * 2
		var a := PackedFloat32Array()
		a.resize(bw * bh)
		var src := sil.get_data()
		for y in h:
			for x in w:
				a[(y + pad) * bw + x + pad] = src[(y * w + x) * 4 + 3]
		for i in 3:
			a = _box(a, bw, bh, rad, 1, bw)
			a = _box(a, bh, bw, rad, bw, 1)
		var top := 1.0
		for v in a:
			top = maxf(top, v)
		var gain := clampf(0.6 * 255.0 / top, 1.0, 5.0)   # un objet fin (wishbone) s'efface au flou : on le remonte
		var px := PackedByteArray()
		px.resize(bw * bh * 4)
		px.fill(255)
		for i in a.size():
			px[i * 4 + 3] = clampi(roundi(a[i] * gain), 0, 255)
		return [ImageTexture.create_from_image(Image.create_from_data(bw, bh, false, Image.FORMAT_RGBA8, px)),
			Vector2(float(pad) / w, float(pad) / h)]


	## Moyenne glissante sur des lignes de n points (pas step), une ligne tous les stride.
	static func _box(a: PackedFloat32Array, n: int, lines: int, rad: int, step: int, stride: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(a.size())
		var k := 1.0 / (rad * 2 + 1)
		for l in lines:
			var o := l * stride
			var sum := 0.0
			for i in mini(rad, n):
				sum += a[o + i * step]
			for i in n:
				if i + rad < n:
					sum += a[o + (i + rad) * step]
				if i - rad - 1 >= 0:
					sum -= a[o + (i - rad - 1) * step]
				out[o + i * step] = sum * k
		return out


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
			draw_rect(r, PICK)
			draw_rect(r.grow(-1.0 * sc), EDGE, false, 2.0 * sc)
		else:
			DarkCard.paint(self, PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]), hot)
		var ink := SOFT
		var box := Rect2(Vector2(10, 9) * sc, Vector2(size.x - 20.0 * sc, 44.0 * sc))
		if thumb != null:
			if kind in ["board", "w_board", "boom"]:
				# planche ou wishbone couché dans l'onglet
				var ts := thumb.get_size()
				var k := minf(box.size.x / ts.y, box.size.y / ts.x)
				draw_set_transform(box.get_center(), PI * 0.5, Vector2.ONE)
				Art.draw_lit(self, thumb, Rect2(-ts * 0.5 * k, ts * k), sc)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				Art.draw_tex(self, thumb, box.grow((-1.0 if kind in ["fin", "foil", "w_foil"] else 3.0) * sc), sc)
		elif kind == "fine":
			Art.dial(self, box.get_center() + Vector2(0, 2.0 * sc), 21.0 * sc, sc)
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
	var kind_text := ""         # type sous le nom (Freeride, Slalom...)
	var plus := false           # accès au SURF SHOP

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var a := 0.35 if disabled else 1.0
		if selected:
			draw_rect(r, PICK)
		else:
			DarkCard.paint(self, PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]), hot)
		var box := Rect2(Vector2(8, 8) * sc, Vector2(size.x - 16.0 * sc, size.y - (46.0 if kind_text == "" else 64.0) * sc))
		if plus:
			var c := box.get_center()
			var l := 15.0 * sc
			draw_line(c - Vector2(l, 0), c + Vector2(l, 0), Color(1, 1, 1, 0.85), 4.0 * sc)
			draw_line(c - Vector2(0, l), c + Vector2(0, l), Color(1, 1, 1, 0.85), 4.0 * sc)
		elif thumb != null:
			Art.draw_tex(self, thumb, box.grow(3.0 * sc * hot), sc, Color(1, 1, 1, a))
		var f := UITheme.font_num()
		var t := tr(title)
		UITheme.text(self, f, Vector2(size.x * 0.5, size.y - (13.0 if kind_text == "" else 32.0) * sc), t, Art.fit(f, t, UITheme.px(20, sc), size.x - 12.0 * sc), Color(1, 1, 1, a), 0)
		if kind_text != "":
			UITheme.text(self, UITheme.font_caps(1), Vector2(size.x * 0.5, size.y - 12.0 * sc), tr(kind_text).to_upper(), UITheme.px(15, sc), Color(ADVICE, a), 0)
		if selected:
			draw_rect(r.grow(-1.0 * sc), EDGE, false, 2.0 * sc)


# ==========================================================================================
## Tailles d'une pièce, dessinées à l'échelle. La taille conseillée porte un repère bleu clair.
class SizePicker extends Control:
	signal picked(v: float)
	var sc := 1.0
	var title := ""
	var pics := {}               # taille -> [Texture2D, dimensions] ; même unité pour toute la rangée
	var decimals := false        # surface de voile : 5,3 ; volume et longueur : 122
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
		# une seule échelle pour toute la rangée : les écarts dessinés sont les vrais
		var span := Vector2(0.01, 0.01)
		for v in pics:
			span = span.max(pics[v][1])
		var ppu := minf(cw * 0.86 / span.x, (bottom - top - 26.0 * sc) / span.y)
		var ci := _current_index()
		var fs := UITheme.px(17 if values.size() < 10 else 15, sc)
		for i in values.size():
			var v := float(values[i])
			var r := Rect2(Vector2(cw * i, top), Vector2(cw, bottom - top))
			var on := i == ci
			if on:
				var cell := Rect2(r.position + Vector2(1, 0), Vector2(cw - 2.0, size.y - top))
				draw_rect(cell, PICK)
				draw_rect(cell.grow(-1.0 * sc), EDGE, false, 2.0 * sc)
			elif i == _hover and not locked:
				draw_rect(Rect2(r.position + Vector2(1, 0), Vector2(cw - 2.0, size.y - top)), Color(1, 1, 1, 0.12))
			if v <= 0.0:
				UITheme.text_mid(self, UITheme.font_num(), Vector2(r.get_center().x, (top + bottom) * 0.5), "A", UITheme.px(34, sc), SOFT if on else Color(SOFT, 0.7), 0)
			elif pics.has(v) and pics[v][0] != null:
				var ds: Vector2 = pics[v][1] * ppu
				Art.draw_lit(self, pics[v][0], Rect2(Vector2(r.get_center().x - ds.x * 0.5, bottom - 6.0 * sc - ds.y), ds), sc, Color(1, 1, 1, 1.0 if on else (0.95 if i == _hover else 0.75)))
			var t := "AUTO" if v <= 0.0 else (UITheme.fr(v) if decimals else str(roundi(v)))
			UITheme.text(self, UITheme.font_bold(), Vector2(r.get_center().x, size.y - 7.0 * sc), t, fs, SOFT if on else Color(SOFT, 0.8), 0)
			if absf(v - advised) < 0.05:
				var c := Vector2(r.get_center().x, top + 9.0 * sc)
				var d := 6.0 * sc
				draw_colored_polygon(PackedVector2Array([c + Vector2(-d, -d * 0.7), c + Vector2(d, -d * 0.7), c + Vector2(0, d * 0.7)]), ADVICE)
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
