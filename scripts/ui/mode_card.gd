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
var skew_k := UITheme.BUTTON_SKEW

var _hot := 0.0
var _hover := false

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: _hover = true)
	mouse_exited.connect(func() -> void: _hover = false)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _process(dt: float) -> void:
	var target := 1.0 if (_hover or has_focus()) else 0.0
	var n := move_toward(_hot, target, dt * 6.0)
	if n != _hot:
		_hot = n
		queue_redraw()

func _gui_input(e: InputEvent) -> void:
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
		var tint := Color(1, 1, 1).lerp(Color(0.72, 0.74, 0.78), 1.0 - _hot)
		draw_polygon(pts, PackedColorArray([tint, tint, tint, tint]), uvs, preview)
	else:
		draw_colored_polygon(pts, Color(0.1, 0.13, 0.17))
	# dégradé sombre en bas pour lire le texte
	var h := size.y
	var t0 := 0.42
	var ya := h * t0 - lift
	var xa := k * (1.0 - t0)
	var shade := PackedVector2Array([
		Vector2(xa, ya), Vector2(xa + size.x - k, ya), pts[2], pts[3]])
	var c0 := Color(0.02, 0.03, 0.05, 0.0)
	var c1 := Color(0.02, 0.03, 0.05, 0.86)
	draw_polygon(shade, PackedColorArray([c0, c0, c1, c1]))
	# texte en bas à gauche, décalé selon la pente
	var pad := 26.0 * s
	var x := pad + k * 0.12
	var y := h - pad - lift
	var dw := size.x - k - pad * 2.0
	if detail != "":
		y = _wrap(Vector2(x, y), detail, dw, int(15 * s), Color(1, 1, 1, 0.78), true)
		y -= 6.0 * s
	if subtitle != "":
		UITheme.text(self, UITheme.font_caps(2), Vector2(x, y), subtitle.to_upper(), int(14 * s), Color(1, 1, 1, 0.7))
		y -= 22.0 * s
	if logo != null:
		var lw := minf(dw, 300.0 * s)
		var lh := lw * float(logo.get_height()) / float(logo.get_width())
		draw_texture_rect(logo, Rect2(Vector2(x, y - lh), Vector2(lw, lh)), false)
	elif title != "":
		UITheme.text(self, UITheme.font_num(), Vector2(x, y), title, int(72 * s), Color.WHITE)
	# cran blanc sous la vignette au survol / focus
	if _hot > 0.0:
		var bh := 6.0 * s
		var by := h + 10.0 * s
		var bk := bh * skew_k * 0.5 * 4.0
		var bw := (size.x - k) * _hot
		draw_colored_polygon(PackedVector2Array([
			Vector2(bk, by), Vector2(bk + bw, by), Vector2(bw, by + bh), Vector2(0, by + bh)]), Color(1, 1, 1, _hot))

## Texte sur plusieurs lignes, posé de bas en haut (y = ligne de base de la dernière ligne).
## Retourne le haut du bloc.
func _wrap(pos: Vector2, txt: String, width: float, fsize: int, col: Color, _up: bool) -> float:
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
	var lh := float(fsize) * 1.3
	var y := pos.y - lh * float(lines.size() - 1)
	for l in lines:
		UITheme.text(self, f, Vector2(pos.x, y), l, fsize, col)
		y += lh
	return pos.y - lh * float(lines.size())
