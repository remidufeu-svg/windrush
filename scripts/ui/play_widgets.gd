extends RefCounted
## Éléments dessinés de la page MULTIJOUEUR (net_page.gd, lobby_settings.gd) : onglets, lignes de la liste des
## lobbies, mer vide, rose des vents, tuiles à choix. Même pente et mêmes couleurs que SURF SHOP.
## Pas de class_name : const Play := preload("res://scripts/ui/play_widgets.gd").

const FlatButton := preload("res://scripts/ui/gear_widgets.gd").FlatButton
const SAIL := preload("res://assets/ui/sports/windsurf.png")
const BLUE := UITheme.TURQ
const DarkCard := preload("res://scripts/ui/dark_card.gd")
const ORANGE := Color(1.0, 0.54, 0.12)


class Draw:
	## Parallélogramme penché dans r ; k = décalage horizontal du haut par rapport au bas.
	static func para(r: Rect2, k: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(r.position.x + k, r.position.y), Vector2(r.end.x, r.position.y),
			Vector2(r.end.x - k, r.end.y), Vector2(r.position.x, r.end.y)])

	static func skew(h: float) -> float:
		return h * UITheme.BUTTON_SKEW

	## Image recadrée au centre du parallélogramme.
	static func image(ci: CanvasItem, pts: PackedVector2Array, tex: Texture2D, tint: Color) -> void:
		var r := Rect2(pts[3], Vector2.ZERO)
		for p in pts:
			r = r.expand(p)
		var ts := tex.get_size()
		var k := maxf(r.size.x / ts.x, r.size.y / ts.y)
		var uv := PackedVector2Array()
		for p in pts:
			uv.append(((p - r.get_center()) / k + ts * 0.5) / ts)
		ci.draw_colored_polygon(pts, tint, uv, tex)

	static func fit(f: Font, t: String, fs: int, w: float) -> int:
		while fs > 9 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
			fs -= 1
		return fs


## Tuile à choix : gros texte, petit texte dessous. Choisie : fond bleu.
class Choice extends FlatButton:
	var label := ""
	var sub := ""
	var selected := false:
		set(v):
			selected = v
			queue_redraw()
	var big := 26.0

	func _draw() -> void:
		var h := size.y
		var pts := Draw.para(Rect2(Vector2.ZERO, size), Draw.skew(h))
		if selected:
			draw_colored_polygon(pts, BLUE)
		else:
			DarkCard.paint(self, pts, hot)
		var f := UITheme.font_title()
		var w := size.x - Draw.skew(h) - 8.0 * sc
		var t := tr(label)
		var fs := Draw.fit(f, t, UITheme.px(big, sc), w)
		UITheme.text_mid(self, f, Vector2(size.x * 0.5, h * (0.36 if sub != "" else 0.47)), t, fs, Color.WHITE, 0)
		if sub != "":
			var fc := UITheme.font()
			var u := tr(sub)
			UITheme.text_mid(self, fc, Vector2(size.x * 0.5 - h * 0.07, h * 0.74), u, Draw.fit(fc, u, UITheme.px(17, sc), w), Color(1, 1, 1, 0.8), 0)


## Onglet de la liste : nom et nombre de lobbies.
class Tab extends FlatButton:
	var label := ""
	var count := 0
	var selected := false

	func _draw() -> void:
		var h := size.y
		var pts := Draw.para(Rect2(Vector2.ZERO, size), Draw.skew(h))
		if selected:
			draw_colored_polygon(pts, Color(1, 1, 1, 0.95))
		else:
			DarkCard.paint(self, pts, hot)
		var ink := Color(0.04, 0.07, 0.13) if selected else Color.WHITE
		var f := UITheme.font_title()
		var x := Draw.skew(h) + 14.0 * sc
		x += UITheme.text_mid(self, f, Vector2(x, h * 0.47), tr(label), UITheme.px(25, sc), ink) + 14.0 * sc
		if count > 0:
			UITheme.text_mid(self, f, Vector2(x, h * 0.47), str(count), UITheme.px(25, sc), BLUE if selected else ORANGE)


## Bouton rond de relance de la recherche : la flèche fait un tour au clic.
class Refresh extends FlatButton:
	var _turn := 0.0

	func _ready() -> void:
		accessibility_name = "Actualiser"
		tooltip_text = "Actualiser"
		pressed.connect(func() -> void: _turn = 1.0)

	func _process(dt: float) -> void:
		super(dt)
		if _turn > 0.0:
			_turn = maxf(0.0, _turn - dt * 1.6)
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := size.y * 0.27
		var a := -TAU * ease(1.0 - _turn, 0.4) * float(_turn > 0.0)
		var col := Color.WHITE if hot > 0.5 else Color(0.8, 0.84, 0.9)
		draw_arc(c, r, a + 0.5, a + TAU - 0.55, 32, col, 4.0 * sc, true)
		var e := c + Vector2.from_angle(a + TAU - 0.4) * r
		var d := Vector2.from_angle(a + TAU - 0.4 + PI * 0.5)
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([e + d * 11.0 * sc, e + n * 9.0 * sc, e - n * 9.0 * sc]), col)


## Une ligne de la liste : photo de la map, nom, réglages, une voile par place, et REJOINDRE.
class LobbyRow extends FlatButton:
	var title := ""
	var info := ""
	var players := 0
	var seats := 8
	var action := ""          # REJOINDRE, COMPLET, EN COURSE
	var thumb: Texture2D

	func _draw() -> void:
		var h := size.y
		var k := Draw.skew(h)
		DarkCard.paint(self, Draw.para(Rect2(Vector2.ZERO, size), k), hot)
		var tw := 150.0 * sc
		var dim := 0.45 if disabled else 0.85 + 0.15 * hot
		if thumb != null:
			Draw.image(self, Draw.para(Rect2(0, 0, tw, h), k), thumb, Color(dim, dim, dim))
		# bouton à droite
		var bw := 178.0 * sc
		var br := Rect2(size.x - bw, 0, bw, h)
		draw_colored_polygon(Draw.para(br, k), Color(1, 1, 1, 0.07) if disabled else BLUE.lightened(0.14 * hot))
		var f := UITheme.font_title()
		var a := tr(action)
		UITheme.text_mid(self, f, Vector2(br.get_center().x, h * 0.48), a, Draw.fit(f, a, UITheme.px(26, sc), bw - k - 14.0 * sc), Color(1, 1, 1, 0.5 if disabled else 1.0), 0)
		# une voile par place, les places prises sont pleines
		var sw := 25.0 * sc
		var px := br.position.x - 14.0 * sc - float(seats) * sw
		for i in seats:
			draw_texture_rect(SAIL, Rect2(px + float(i) * sw, h * 0.2, sw * 1.15, sw * 1.15), false, Color(1, 1, 1, 0.95 if i < players else 0.2))
		UITheme.text_mid(self, UITheme.font_num(), Vector2(br.position.x - 18.0 * sc, h * 0.7), "%d / %d" % [players, seats], UITheme.px(20, sc), Color(1, 1, 1, 0.8), 1)
		var x := tw + 14.0 * sc
		var w := px - x - 14.0 * sc
		var t := title.to_upper()
		UITheme.text_mid(self, f, Vector2(x + k * 0.3, h * 0.33), t, Draw.fit(f, t, UITheme.px(30, sc), w), Color(1, 1, 1, 0.6 if disabled else 1.0))
		var fi := UITheme.font()
		var u := tr(info)
		UITheme.text_mid(self, fi, Vector2(x, h * 0.71), u, Draw.fit(fi, u, UITheme.px(19, sc), w), Color(1, 1, 1, 0.72))


## Liste vide : une voile seule qui tire des bords sur la houle.
class EmptySea extends Control:
	var sc := 1.0
	var title := ""
	var text := ""
	var _t := 0.0

	func _process(dt: float) -> void:
		if is_visible_in_tree():
			_t += dt
			queue_redraw()

	func _wave(x: float, i: int) -> float:
		return (sin(x / (74.0 * sc) + _t * (1.1 - 0.25 * float(i)) + float(i) * 1.9) * 9.0 + sin(x / (31.0 * sc) - _t * 0.7) * 3.0) * sc

	func _draw() -> void:
		DarkCard.paint(self, Draw.para(Rect2(Vector2.ZERO, size), 0.0), 0.0, 0.75)
		var y0 := size.y * 0.42
		var x := size.x * (0.5 + 0.32 * sin(_t * 0.22))
		var way := signf(cos(_t * 0.22))
		var y := y0 + _wave(x, 0)
		var tilt := atan((_wave(x + 12.0 * sc, 0) - _wave(x - 12.0 * sc, 0)) / (24.0 * sc)) - 0.12 * way
		var s := 104.0 * sc
		draw_set_transform(Vector2(x, y), tilt, Vector2(way, 1.0))
		draw_texture_rect(SAIL, Rect2(-s * 0.5, -s * 0.93, s, s), false)
		draw_set_transform(Vector2.ZERO)
		for i in 3:
			var line := PackedVector2Array()
			var n := 90
			for j in n + 1:
				var px := size.x * float(j) / float(n)
				line.append(Vector2(px, y0 + 6.0 * sc + float(i) * 22.0 * sc + _wave(px, i)))
			draw_polyline(line, Color(0.55, 0.8, 1.0, 0.75 - 0.24 * float(i)), 3.5 * sc, true)
		var f := UITheme.font_title()
		var c := size.x * 0.5
		var t := tr(title)
		UITheme.text(self, f, Vector2(c, y0 + 136.0 * sc), t, Draw.fit(f, t, UITheme.px(34, sc), size.x - 40.0 * sc), Color.WHITE, 0)
		var b := UITheme.font()
		var u := tr(text)
		UITheme.text(self, b, Vector2(c, y0 + 172.0 * sc), u, Draw.fit(b, u, UITheme.px(21, sc), size.x - 40.0 * sc), Color(1, 1, 1, 0.75), 0)


## Rose des vents : on clique ou on glisse pour choisir d'où vient le vent (8 directions).
class WindDial extends Control:
	signal picked(deg: float)
	const NAMES := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
	var sc := 1.0
	var locked := false
	var deg := 0.0:
		set(v):
			deg = v
			queue_redraw()
	var _shown := 0.0

	func _ready() -> void:
		set_meta("pad_side", true)
		focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_POINTING_HAND
		_shown = deg_to_rad(deg)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _index() -> int:
		return posmod(roundi(deg / 45.0), 8)

	func _set_index(i: int) -> void:
		i = posmod(i, 8)
		if i != _index():
			deg = float(i) * 45.0
			picked.emit(deg)

	func _gui_input(e: InputEvent) -> void:
		if locked:
			return
		var press: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
		var drag: bool = e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if press or drag:
			var d: Vector2 = e.position - size * 0.5
			if d.length() > 12.0 * sc:
				_set_index(roundi(rad_to_deg(atan2(d.x, -d.y)) / 45.0))
			accept_event()
		elif e.is_action_pressed("ui_left"):
			_set_index(_index() - 1)
			accept_event()
		elif e.is_action_pressed("ui_right"):
			_set_index(_index() + 1)
			accept_event()

	func _process(dt: float) -> void:
		var to := deg_to_rad(deg)
		if absf(angle_difference(_shown, to)) > 0.002:
			_shown = lerp_angle(_shown, to, 1.0 - exp(-10.0 * dt))
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var disc := PackedVector2Array()
		for i in 64:
			disc.append(c + Vector2.from_angle(TAU * float(i) / 64.0) * (r - 1.0 * sc))
		DarkCard.paint(self, disc)
		draw_arc(c, r - 1.5 * sc, 0.0, TAU, 64, Color(1, 1, 1, 0.8 if has_focus() else 0.25), 2.5 * sc, true)
		for i in 8:
			var d := Vector2.from_angle(float(i) * PI * 0.25 - PI * 0.5)
			var on := i == _index()
			var fs := UITheme.px(20.0 if on or i % 2 == 0 else 15.0, sc)
			UITheme.text_mid(self, UITheme.font_title(), c + d * (r - 21.0 * sc), tr(NAMES[i]), fs, Color(1, 1, 1, 1.0 if on else 0.5), 0)
		# flèche : du bord d'où vient le vent vers le centre, et au-delà
		var dv := Vector2.from_angle(_shown - PI * 0.5)
		UITheme.arrow(self, c, -dv, (r - 38.0 * sc) * 2.0, 13.0 * sc, Color(0.45, 0.76, 1.0))


## AU HASARD : deux dés qui roulent au clic.
class Dice extends FlatButton:
	const DOTS := [[4], [0, 8], [0, 4, 8], [0, 2, 6, 8], [0, 2, 4, 6, 8], [0, 2, 3, 5, 6, 8]]
	var _roll := 0.0
	var _faces := [4, 2]

	func _ready() -> void:
		pressed.connect(func() -> void: _roll = 1.0)

	func _process(dt: float) -> void:
		super(dt)
		if _roll > 0.0:
			var was := int(_roll * 9.0)
			_roll = maxf(0.0, _roll - dt * 1.7)
			if int(_roll * 9.0) != was:
				_faces = [randi() % 6, randi() % 6]
			queue_redraw()

	func _draw() -> void:
		var h := size.y
		DarkCard.paint(self, Draw.para(Rect2(Vector2.ZERO, size), Draw.skew(h)), hot)
		var a := 40.0 * sc
		for i in 2:
			var c := Vector2(size.x * 0.5 + (float(i) - 0.5) * 56.0 * sc, h * 0.37 - absf(sin(_roll * 9.0 + float(i))) * _roll * 16.0 * sc)
			draw_set_transform(c, (0.16 if i == 0 else -0.12) + _roll * _roll * (9.0 if i == 0 else -7.0))
			draw_rect(Rect2(-a * 0.5, -a * 0.5, a, a), Color.WHITE)
			for d in DOTS[_faces[i]]:
				draw_circle(Vector2(float(d % 3) - 1.0, float(int(d) / 3) - 1.0) * a * 0.27, a * 0.1, Color(0.04, 0.12, 0.28), true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
		UITheme.text_mid(self, UITheme.font_title(), Vector2(size.x * 0.5 - h * 0.06, h * 0.78), tr("AU HASARD"), UITheme.px(22, sc), Color.WHITE, 0)
