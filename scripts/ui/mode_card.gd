class_name ModeCard
extends Control
## Vignette de choix de map : parallélogramme penché (même pente que les crans de la barre de
## chargement et les boutons), aperçu de la map à l'intérieur, titre et description en bas.
## Angles vifs, pas de contour ; au survol la vignette s'éclaire et un cran blanc se pose dessous.

signal chosen

var title := ""
var subtitle := ""
var detail := ""
var preview: Texture2D
var show_image := false      # la photo s'affiche même quand les images des cartes sont coupées dans les réglages d'interface
var focus_x := 0.5           # pareil en largeur (0 = gauche)
var focus_y := 0.5           # hauteur de l'image gardée au centre quand elle est recadrée (0 = haut)
var logo: Texture2D          # remplace le titre texte (STORM CHALLENGE)
var diagram := ""            # schéma du parcours dessiné en blanc : downwind, fig8, foil, speed, storm
var skew_k := UITheme.BUTTON_SKEW
## Map verrouillée (remi 16 déc. : Hookoka, Dakala = futures extensions) : vignette grisée avec
## un cadenas au centre, visible mais pas choisissable (ni clic, ni focus).
var locked := false
## Carte du choix en cours (accueil : sport sélectionné) : allumée comme au survol.
var selected := false
## Sélection à plat (accueil) : pas de lift ni de cran blanc, la carte choisie est pleine lumière
## avec un cadre blanc, les autres sont assombries.
var flat_select := false
## Avec flat_select : la carte choisie s'éclaire en bleu par le bas, sans contour (pages SOLO et MULTIJOUEUR).
var blue_select := false
## Carte-bouton : pleine lumière au repos, aucune marque de sélection.
var plain := false
## Taille du titre en px d'interface (réduite si le titre est plus large que la vignette).
var title_size := 72.0
## Marge supplémentaire sous le titre (en px d'interface), pour les cartes sans description.
var title_pad := 0.0
const LOGO_STRETCH := 1.15

var _hot := 0.0
var _hover := false

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: _hover = true)
	mouse_exited.connect(func() -> void: _hover = false)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

## Verrouille ou libère la carte après sa création.
func set_locked(on: bool) -> void:
	locked = on
	focus_mode = Control.FOCUS_NONE if on else Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_ARROW if on else Control.CURSOR_POINTING_HAND
	queue_redraw()

func _process(dt: float) -> void:
	var target := 1.0 if (_hover or has_focus() or (selected and not flat_select)) else 0.0
	if locked:
		target = 0.0
	var n := move_toward(_hot, target, dt * 6.0)
	if n != _hot:
		_hot = n
		queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if locked:
		if e is InputEventMouseButton and e.pressed:
			accept_event()
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if _inside(e.position):
			accept_event()
			chosen.emit()
	elif e.is_action_pressed("ui_accept"):
		accept_event()
		chosen.emit()

func _has_point(p: Vector2) -> bool:
	return _inside(p)

func _sk() -> float:
	return size.y * skew_k * 0.5

## Parallélogramme : bord haut décalé vers la droite, bord bas vers la gauche.
func _poly(inset: float = 0.0, lift: float = 0.0) -> PackedVector2Array:
	var k := _sk()
	var h := size.y
	var w := size.x - k
	return PackedVector2Array([
		Vector2(k + inset, inset - lift), Vector2(k + w - inset, inset - lift),
		Vector2(w - inset, h - inset - lift), Vector2(inset, h - inset - lift)])

func _inside(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, _poly())

func _draw() -> void:
	var s := UITheme.ui_scale(self)
	var lift := _hot * 8.0 * s
	var pts := _poly(0.0, lift)
	var k := _sk()
	# aperçu : couvre tout le parallélogramme, recadré au centre
	if preview != null:
		var tw := float(preview.get_width())
		var th := float(preview.get_height())
		var ca := size.x / size.y
		var ta := tw / th
		var su := 1.0
		var sv := 1.0
		if ta > ca:
			su = ca / ta
		else:
			sv = ta / ca
		# léger zoom au survol
		var z := 1.0 - 0.04 * _hot
		su *= z
		sv *= z
		var uvs := PackedVector2Array()
		for p in pts:
			var q := Vector2(p.x / size.x, (p.y + lift) / size.y)
			uvs.append(Vector2(clampf(focus_x, su * 0.5, 1.0 - su * 0.5) + (q.x - 0.5) * su, clampf(focus_y, sv * 0.5, 1.0 - sv * 0.5) + (q.y - 0.5) * sv))
		var tl := 1.0 if (selected and flat_select) else _hot
		var tint := Color(1, 1, 1).lerp(Color(0.72, 0.74, 0.78), 1.0 - tl)
		if diagram != "":
			tint = tint * Color(0.6, 0.62, 0.66)
		if locked:
			tint = Color(0.3, 0.31, 0.33)
		draw_polygon(pts, PackedColorArray([tint, tint, tint, tint]), uvs, preview)
	else:
		preload("res://scripts/ui/dark_card.gd").paint(self, pts, _hot)
	# dégradé sombre en bas pour lire le texte
	var h := size.y
	var t0 := 0.42
	var ya := h * t0 - lift
	var xa := k * (1.0 - t0)
	var shade := PackedVector2Array([
		Vector2(xa, ya), Vector2(xa + size.x - k, ya), pts[2], pts[3]])
	var c0 := Color(0.02, 0.03, 0.05, 0.0)
	var c1 := Color(0.02, 0.03, 0.05, 0.86 if preview != null else 0.2)
	draw_polygon(shade, PackedColorArray([c0, c0, c1, c1]))
	if selected and blue_select:
		var b0 := Color(UITheme.TURQ, 0.0)
		var b1 := Color(UITheme.TURQ, 0.62)
		draw_polygon(shade, PackedColorArray([b0, b0, b1, b1]))
		var eh := 7.0 * s
		var ek := eh * k / h
		draw_colored_polygon(PackedVector2Array([pts[3] + Vector2(ek, -eh), pts[2] + Vector2(ek, -eh), pts[2], pts[3]]), Color.WHITE)
	if diagram != "":
		_draw_diagram(s, lift)
	if locked:
		draw_lock(self, Vector2(size.x * 0.5, h * 0.5 - lift), minf(size.x, h) * 0.1, Color(1, 1, 1, 0.55))   # centré et discret (remi 26 déc.)
	# texte en bas à gauche, décalé selon la pente
	var pad := 26.0 * s
	var x := pad + k * 0.12
	var y := h - pad - lift - title_pad * s
	var dw := size.x - k - pad * 2.0
	if detail != "":
		y = _wrap(Vector2(x, y), detail, dw, int(15 * s), Color(1, 1, 1, 0.78), true)
		y -= 2.0 * s
	if subtitle != "":
		UITheme.text(self, UITheme.font_caps(2), Vector2(x, y), subtitle.to_upper(), int(14 * s), Color(1, 1, 1, 0.7))
		y -= 17.0 * s
	if logo != null:
		var lw := minf(dw * 0.85, 380.0 * s)
		var lh := lw * float(logo.get_height()) / float(logo.get_width())
		# vignette basse (deux rangées) : le logo prend au plus la moitié de la hauteur
		var lmax := size.y * 0.5
		if lh > lmax:
			lw *= lmax / lh
			lh = lmax
		# logo étiré de 15 % en largeur (demande de remi), hauteur inchangée
		draw_texture_rect(logo, Rect2(Vector2(x, y - lh), Vector2(lw * LOGO_STRETCH, lh)), false)
	elif title != "":
		# taille réduite si le titre est plus large que la vignette ; sans description il va plus près du bord droit
		if detail == "":
			dw += pad * 0.6
		var fs := int(title_size * s)
		var tw := UITheme.font_title().get_string_size(tr(title), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > dw:
			fs = int(float(fs) * dw / tw)
		UITheme.text(self, UITheme.font_title(), Vector2(x, y), title, fs, Color.WHITE)
	if selected and flat_select and not blue_select and not plain:
		var ring := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
		draw_polyline(ring, Color.WHITE, 2.0, true)   # contour 2 px (remi 20 déc.)
	# cran blanc sous la vignette au survol / focus
	if _hot > 0.0 and not flat_select:
		var bh := 6.0 * s
		var by := h + 10.0 * s
		var bk := bh * skew_k * 0.5 * 4.0
		var bw := (size.x - k) * _hot
		draw_colored_polygon(PackedVector2Array([
			Vector2(bk, by), Vector2(bk + bw, by), Vector2(bw, by + bh), Vector2(0, by + bh)]), Color(1, 1, 1, _hot))

## Cadenas blanc, angles vifs (règle HUD de remi : pas de coins arrondis) : corps plein, anse en
## U carré, trou de serrure découpé. c = centre du corps, s = largeur du corps.
static func draw_lock(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var bw := s
	var bh := s * 0.78
	var body := Rect2(c - Vector2(bw, bh) * 0.5, Vector2(bw, bh))
	var t := maxf(2.0, s * 0.13)          # épaisseur de l'anse
	var aw := s * 0.62                    # largeur extérieure de l'anse
	var ah := s * 0.52                    # hauteur de l'anse au-dessus du corps
	var top := body.position.y
	var xl := c.x - aw * 0.5
	var xr := c.x + aw * 0.5 - t
	ci.draw_rect(Rect2(Vector2(xl, top - ah), Vector2(t, ah)), col)
	ci.draw_rect(Rect2(Vector2(xr, top - ah), Vector2(t, ah)), col)
	ci.draw_rect(Rect2(Vector2(xl, top - ah), Vector2(aw, t)), col)
	ci.draw_rect(body, col)
	# trou de serrure : carré + fente, couleur de fond sombre
	var hole := Color(0.05, 0.06, 0.08, col.a)
	var hs := s * 0.15
	ci.draw_rect(Rect2(c + Vector2(-hs * 0.5, -bh * 0.18 - hs * 0.5), Vector2(hs, hs)), hole)
	ci.draw_rect(Rect2(c + Vector2(-hs * 0.22, -bh * 0.18), Vector2(hs * 0.44, bh * 0.36)), hole)

## Texte sur plusieurs lignes, posé de bas en haut (y = ligne de base de la dernière ligne).
## Retourne le haut du bloc.
func _wrap(pos: Vector2, txt: String, width: float, fsize: int, col: Color, _up: bool) -> float:
	txt = tr(txt)
	var f := UITheme.font()
	var words := txt.split(" ")
	var lines: Array[String] = []
	var cur := ""
	for wd in words:
		var tryl := wd if cur == "" else cur + " " + wd
		if f.get_string_size(tryl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > width and cur != "":
			lines.append(cur)
			cur = wd
		else:
			cur = tryl
	if cur != "":
		lines.append(cur)
	var lh := float(fsize) * 1.12
	var y := pos.y - lh * float(lines.size() - 1)
	for l in lines:
		UITheme.text(self, f, Vector2(pos.x, y), l, fsize, col)
		y += lh
	return pos.y - lh * float(lines.size())


const BUOY := Color(1.0, 0.46, 0.12)

## Schéma du parcours en haut de la vignette. Mêmes signes partout : flèche du vent en haut, barre blanche au
## départ, damier à l'arrivée, bouées orange, parcours blanc fléché.
func _draw_diagram(s: float, lift: float) -> void:
	var h := size.y
	var k := _sk()
	var top := h * 0.21 - lift
	var bot := h * 0.78 - lift
	var cx := size.x * 0.5 + k * 0.08
	var w := minf((size.x - k) * 0.5 - 20.0 * s, 96.0 * s)
	var r := 12.0 * s
	match diagram:
		"downwind", "storm":
			# descente sous le vent : un jibe autour de chaque bouée
			if diagram == "storm":
				_swell(cx, top, bot, s)
			var m: Array[Vector2] = []
			for i in 4:
				m.append(Vector2(cx + (w * 0.5 if i % 2 == 0 else -w * 0.5), lerpf(top + 24.0 * s, bot - 26.0 * s, float(i) / 3.0)))
			_slalom(m, r, w * 0.8, s)
		"foil":
			# longs bords presque au travers, d'un bord à l'autre de la vignette
			var m: Array[Vector2] = []
			for i in 4:
				m.append(Vector2(cx + (w if i % 2 == 0 else -w), lerpf(top + 34.0 * s, bot - 34.0 * s, float(i) / 3.0)))
			_slalom(m, r * 0.75, w * 2.3, s)
		"fig8":
			_fig8(Vector2(cx, (top + bot) * 0.5 - 6.0 * s), w * 0.64, minf(w * 0.46, (bot - top) * 0.33), s)
		"speed":
			_speed(Vector2(cx, (top + bot) * 0.5 - 6.0 * s), w, (bot - top) * 0.86, s)
	# vent : une flèche pleine, trois dans la tempête
	var wx := size.x - 26.0 * s if diagram == "speed" else k + 24.0 * s
	for i in (3 if diagram == "storm" else 1):
		_wind_arrow(Vector2(wx + float(i) * 13.0 * s, 16.0 * s - lift + float(i % 2) * 7.0 * s), s)


func _wind_arrow(p: Vector2, s: float) -> void:
	var c := Color(0.62, 0.84, 1.0)
	draw_line(p, p + Vector2(0, 18.0 * s), c, maxf(2.0, 3.0 * s), true)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-6.5 * s, 16.0 * s), p + Vector2(6.5 * s, 16.0 * s), p + Vector2(0, 28.0 * s)]), c)


## Houle de tempête derrière le parcours.
func _swell(cx: float, top: float, bot: float, s: float) -> void:
	var hw := (size.x - _sk()) * 0.5 - 8.0 * s
	for j in 4:
		var y := lerpf(top + 8.0 * s, bot, float(j) / 3.0)
		var off := _sk() * (0.5 - y / size.y)
		var pts := PackedVector2Array()
		for i in 49:
			var u := float(i) / 48.0
			pts.append(Vector2(size.x * 0.5 + off + lerpf(-hw, hw, u), y - absf(sin(u * PI * 3.0 + float(j) * 0.9)) * 11.0 * s))
		draw_polyline(pts, Color(0.62, 0.84, 1.0, 0.42), maxf(1.5, 2.0 * s), true)


## Parcours en zigzag : lignes droites tangentes à un demi-tour autour de chaque bouée (première à droite).
func _slalom(m: Array[Vector2], r: float, run: float, s: float) -> void:
	var path := PackedVector2Array()
	var a := 0.0
	var ang: Array[float] = []
	for i in m.size() - 1:
		var d := m[i + 1] - m[i]
		ang.append(atan2(d.y, absf(d.x)) - asin(clampf(2.0 * r / d.length(), 0.0, 0.95)))
	var first := Vector2(-cos(ang[0]), -sin(ang[0]))
	for i in m.size():
		var side := 1.0 if i % 2 == 0 else -1.0
		var a_in := ang[maxi(i - 1, 0)]
		a = ang[mini(i, ang.size() - 1)]
		var t0 := -PI * 0.5 + a_in
		var t1 := PI * 0.5 - a
		for j in 17:
			var t := lerpf(t0, t1, float(j) / 16.0)
			path.append(m[i] + Vector2(cos(t) * side, sin(t)) * r)
	path.insert(0, path[0] + first * run * 0.62)
	var last := Vector2(-cos(a) if (m.size() - 1) % 2 == 0 else cos(a), sin(a))
	path.append(path[path.size() - 1] + last * run * 0.62)
	_track(path, s)
	for i in range(0, m.size() - 1):
		var p := path[1 + i * 17 + 16]
		var q := path[1 + (i + 1) * 17]
		_arrow(p.lerp(q, 0.56), (q - p).normalized(), s)
	_start(path[0], -first, s)
	_finish(path[path.size() - 1], last, s)
	for p in m:
		_buoy(p, s)


## Deux bouées en travers du vent, départ et arrivée sur la ligne du milieu.
func _fig8(c: Vector2, d: float, r: float, s: float) -> void:
	var b := asin(clampf(r / d, 0.0, 0.95))
	var path := PackedVector2Array()
	for j in 33:
		var t := lerpf(-PI * 0.5 - b, PI * 0.5 + b, float(j) / 32.0)
		path.append(c + Vector2(d, 0) + Vector2(cos(t), sin(t)) * r)
	for j in 33:
		var t := lerpf(-PI * 0.5 + b, -PI * 1.5 - b, float(j) / 32.0)
		path.append(c - Vector2(d, 0) + Vector2(cos(t), sin(t)) * r)
	path.append(path[0])
	_finish(c, Vector2.RIGHT, s, 3.0)
	_track(path, s)
	_arrow(path[16], Vector2.DOWN, s)
	_arrow(path[49], Vector2.DOWN, s)
	_buoy(c + Vector2(d, 0), s)
	_buoy(c - Vector2(d, 0), s)


## Couloir de 500 m en ligne droite, au largue : deux portes de bouées, la vitesse en chevrons.
func _speed(c: Vector2, w: float, hh: float, s: float) -> void:
	var d := Vector2(sin(deg_to_rad(125.0)), -cos(deg_to_rad(125.0)))
	var n := Vector2(-d.y, d.x)
	var ln := minf(w * 2.0 / d.x, hh / d.y) * 0.74
	var a := c - d * ln * 0.5
	var b := c + d * ln * 0.5
	var g := 17.0 * s
	draw_colored_polygon(PackedVector2Array([a + n * g, b + n * g, b - n * g, a - n * g]), Color(1, 1, 1, 0.16))
	_track(PackedVector2Array([a - d * 16.0 * s, b + d * 22.0 * s]), s)
	_arrow(b + d * 24.0 * s, d, s)
	for i in 3:
		_arrow(a.lerp(b, 0.26 + 0.24 * float(i)), d, s)
	_start(a, d, s)
	_finish(b, d, s)
	for p: Vector2 in [a + n * g, a - n * g, b + n * g, b - n * g]:
		_buoy(p, s)
	UITheme.text_mid(self, UITheme.font_caps(1), c + n * (g + 16.0 * s) + Vector2(-16.0 * s, 0), "500 M", int(15.0 * s), Color.WHITE, 0)


## Trace blanche sur un liseré sombre : lisible sur toutes les photos.
func _track(path: PackedVector2Array, s: float) -> void:
	draw_polyline(path, Color(0.01, 0.05, 0.12, 0.5), maxf(4.0, 7.0 * s), true)
	draw_polyline(path, Color.WHITE, maxf(2.0, 3.2 * s), true)


func _arrow(p: Vector2, d: Vector2, s: float) -> void:
	var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([p + d * 8.0 * s, p - d * 5.0 * s + n * 7.0 * s, p - d * 5.0 * s - n * 7.0 * s]), Color.WHITE)


func _buoy(p: Vector2, s: float) -> void:
	draw_circle(p, 7.5 * s, Color(0.01, 0.05, 0.12, 0.55), true, -1.0, true)
	draw_circle(p, 6.0 * s, BUOY, true, -1.0, true)


func _start(p: Vector2, d: Vector2, s: float) -> void:
	var n := Vector2(-d.y, d.x) * 11.0 * s
	draw_line(p - n, p + n, Color.WHITE, maxf(3.0, 5.0 * s), true)


## Damier en travers de la route, sur deux rangs.
func _finish(p: Vector2, d: Vector2, s: float, half: float = 2.0) -> void:
	var n := Vector2(-d.y, d.x)
	var q := 6.0 * s
	for i in roundi(half * 2.0):
		for j in 2:
			var o := p + n * (float(i) - half) * q + d * float(j) * q
			draw_colored_polygon(PackedVector2Array([o, o + n * q, o + n * q + d * q, o + d * q]),
				Color.WHITE if (i + j) % 2 == 0 else Color(0.04, 0.07, 0.12))
