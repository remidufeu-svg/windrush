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
var logo: Texture2D          # remplace le titre texte (STORM CHALLENGE)
var diagram := ""            # schéma du parcours dessiné en blanc : classic, downwind, fig8, foil, speed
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
			uvs.append(Vector2(0.5 + (q.x - 0.5) * su, 0.5 + (q.y - 0.5) * sv))
		var tl := 1.0 if (selected and flat_select) else _hot
		var tint := Color(1, 1, 1).lerp(Color(0.72, 0.74, 0.78), 1.0 - tl)
		if diagram != "":
			tint = tint * Color(0.6, 0.62, 0.66)
		if locked:
			tint = Color(0.3, 0.31, 0.33)
		draw_polygon(pts, PackedColorArray([tint, tint, tint, tint]), uvs, preview)
	else:
		preload("res://scripts/ui/dark_card.gd").paint(self, pts, _hot)
	if diagram != "":
		_draw_diagram(s, lift)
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
	if locked:
		draw_lock(self, Vector2((size.x + k) * 0.5 - k * 0.3, h * 0.3 - lift), minf(size.x, h) * 0.2, Color(1, 1, 1, 0.9))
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
		var lw := minf(dw * 0.7, 220.0 * s)
		var lh := lw * float(logo.get_height()) / float(logo.get_width())
		# vignette basse (deux rangées) : le logo ne dépasse pas la moitié de la hauteur
		var lmax := size.y * 0.32
		if lh > lmax:
			lw *= lmax / lh
			lh = lmax
		# logo étiré de 15 % en largeur (demande de remi), hauteur inchangée
		draw_texture_rect(logo, Rect2(Vector2(x, y - lh), Vector2(lw * LOGO_STRETCH, lh)), false)
	elif title != "":
		# taille réduite si le titre est plus large que la vignette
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


## Schéma du parcours en haut de la vignette : flèche du vent, bouées, trajectoire. Blanc simple.
func _draw_diagram(s: float, lift: float) -> void:
	var h := size.y
	var k := _sk()
	var top := h * 0.1 - lift
	var bot := h * 0.46 - lift
	var cx := (size.x - k) * 0.5 + k * (1.0 - 0.28)
	var w := (size.x - k) * 0.32
	var col := Color(1, 1, 1, 0.92)
	var dim := Color(1, 1, 1, 0.55)
	var lw := maxf(1.5, 2.0 * s)
	# vent : flèche vers le bas à gauche
	var ax := cx - w - 34.0 * s
	draw_line(Vector2(ax, top), Vector2(ax, top + 44.0 * s), dim, lw)
	draw_colored_polygon(PackedVector2Array([Vector2(ax - 7 * s, top + 40 * s), Vector2(ax + 7 * s, top + 40 * s), Vector2(ax, top + 54 * s)]), dim)
	UITheme.text(self, UITheme.font_caps(2), Vector2(ax - 10 * s, top - 8 * s), "VENT", int(11 * s), dim)
	var marks: Array = []
	var path := PackedVector2Array()
	match diagram:
		"classic":
			# parcours banane, tracé lisse : remontée en S réguliers (couloir de gauche), arc
			# autour de la bouée au vent par le haut, courbe douce puis descente droite au
			# milieu de la porte (couloir de droite) ; aucun croisement
			var wm := Vector2(cx - w * 0.05, top + 16 * s)
			var r := w * 0.26
			var rx := wm.x + r                 # couloir du portant
			var lx := cx - w * 0.62            # départ du couloir de remontée
			var gy := lerpf(top, bot, 0.74)
			var gw := w * 0.36
			var g1 := Vector2(rx - gw, gy)
			var g2 := Vector2(rx + gw, gy)
			marks = [wm, g1, g2]
			# ligne de départ en pointillés sous le couloir de gauche
			var xx := lx - w * 0.32
			while xx < lx + w * 0.32:
				draw_line(Vector2(xx, bot), Vector2(minf(xx + 5 * s, lx + w * 0.32), bot), dim, 1.5)
				xx += 9 * s
			# remontée : une sinusoïde (3 demi-bords), amplitude qui s'éteint aux deux bouts
			var a0 := Vector2(lx, bot)
			var a1 := Vector2(wm.x - r, wm.y)
			var amp := w * 0.26
			for i in 49:
				var u := float(i) / 48.0
				var q := a0.lerp(a1, u)
				q.x += amp * sin(u * PI * 3.0) * sin(u * PI) * 1.15
				path.append(q)
			# contournement : demi-cercle par le haut (de la gauche vers la droite)
			for i in range(1, 25):
				var an := PI + PI * float(i) / 24.0
				path.append(wm + Vector2(cos(an), sin(an)) * r)
			# descente droite au milieu de la porte, jusque sous la porte
			var yb := bot + 2 * s
			for i in range(1, 13):
				path.append(Vector2(rx, lerpf(wm.y, yb, float(i) / 12.0)))
			var e := Vector2(rx, yb + 4 * s)
			draw_colored_polygon(PackedVector2Array([e + Vector2(-5 * s, -9 * s), e + Vector2(5 * s, -9 * s), e + Vector2(0, 1 * s)]), col)
		"downwind":
			var n := 4
			for i in n:
				var t := float(i) / (n - 1)
				marks.append(Vector2(cx + (w if i % 2 == 0 else -w), lerpf(top + 10 * s, bot - 10 * s, t)))
			for i in 61:
				var t := float(i) / 60.0
				var y := lerpf(top - 4 * s, bot + 6 * s, t)
				var x := cx + w * 1.12 * cos(t * PI * 3.0)
				path.append(Vector2(x, y))
		"fig8":
			var ym := (top + bot) * 0.5
			marks = [Vector2(cx - w, ym), Vector2(cx + w, ym)]
			for i in 81:
				var t := float(i) / 80.0 * TAU
				path.append(Vector2(cx + w * 1.25 * sin(t), ym + (bot - top) * 0.32 * sin(t) * cos(t)))
		"foil":
			# FOIL RACE : 5 longs bords presque au travers (descente lente), 4 bouées de jibe
			# contournées par l'extérieur, comme le schéma du downwind mais plus aplati
			var y0 := top + 4 * s
			var y1 := bot - 8 * s
			for j in range(1, 5):
				marks.append(Vector2(cx + (w if j % 2 == 1 else -w), lerpf(y0, y1, float(j) / 5.0)))
			for i in 81:
				var t := float(i) / 80.0
				path.append(Vector2(cx - w * 1.12 * cos(t * PI * 5.0), lerpf(y0, y1, t)))
			var e: Vector2 = path[path.size() - 1]
			var d := Vector2(1, 0)
			draw_colored_polygon(PackedVector2Array([e + d * 10.0 * s, e + Vector2(0, -5 * s), e + Vector2(0, 5 * s)]), col)
		"speed":
			# SPEED : couloir de 500 m en ligne droite au largue (TWA 125°, vent du haut) :
			# élan, porte de départ, ligne chronométrée, porte d'arrivée, flèche de sortie
			var d := Vector2(sin(deg_to_rad(125.0)), -cos(deg_to_rad(125.0)))   # vers le bas à droite
			var nrm := Vector2(-d.y, d.x)
			var len := minf(w * 1.7, (bot - top) / maxf(d.y, 0.3) * 0.8)
			var mid := Vector2(cx + w * 0.25, (top + bot) * 0.5 + 6.0 * s)
			var a := mid - d * len * 0.5
			var b := a + d * len
			var gw := 10.0 * s
			marks = [a + nrm * gw, a - nrm * gw, b + nrm * gw, b - nrm * gw]
			# élan en pointillés avant la porte
			var st := a - d * len * 0.28
			var u := 0.0
			while u < 1.0:
				draw_line(st.lerp(a, u), st.lerp(a, minf(u + 0.12, 1.0)), dim, lw)
				u += 0.22
			path = PackedVector2Array([a, b])
			# couloir : deux traits fins de part et d'autre
			draw_line(a + nrm * gw, b + nrm * gw, Color(1, 1, 1, 0.3), maxf(1.0, s))
			draw_line(a - nrm * gw, b - nrm * gw, Color(1, 1, 1, 0.3), maxf(1.0, s))
			var e := b + d * 14.0 * s
			draw_line(b, e - d * 4.0 * s, col, lw)
			draw_colored_polygon(PackedVector2Array([e, e - d * 11.0 * s + nrm * 6.0 * s, e - d * 11.0 * s - nrm * 6.0 * s]), col)
			UITheme.text(self, UITheme.font_caps(2), (a + b) * 0.5 + nrm * 18.0 * s + Vector2(0, 4 * s), "500 M", int(12 * s), col)
	if path.size() > 1:
		draw_polyline(path, col, lw, true)
	for m in marks:
		var r := 6.0 * s
		draw_colored_polygon(PackedVector2Array([m + Vector2(-r * 0.6, -r), m + Vector2(r * 0.6, -r), m + Vector2(r, r), m + Vector2(-r, r)]), Color(1, 1, 1, 1))


## Lissage de Chaikin (coins arrondis), extrémités conservées.
static func _smooth(pts: PackedVector2Array, it: int) -> PackedVector2Array:
	var p := pts
	for _k in it:
		var q := PackedVector2Array()
		q.append(p[0])
		for i in p.size() - 1:
			q.append(p[i].lerp(p[i + 1], 0.25))
			q.append(p[i].lerp(p[i + 1], 0.75))
		q.append(p[p.size() - 1])
		p = q
	return p
