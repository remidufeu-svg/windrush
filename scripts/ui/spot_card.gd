class_name SpotCard
extends Button
## Carte d'un spot de départ (page CONDITIONS) : photo du lieu, nom et ambiance.
## Remi 26 déc. : gros texte et marge large. La photo est toujours affichée, quel que soit le réglage
## d'images des autres cartes (elle dit où on part).

const PAD := 24.0        # px à 1080p, entre le texte et les bords
const TITLE := 32.0
const SUB := 18.0
const SHADE := Color(0.02, 0.07, 0.17)      # ombre bleue sous le texte, pas noire : la photo reste gaie (remi 26 déc.)
const DIM := 0.94        # clarté de la photo quand la carte n'est pas choisie

var val := ""
var label := ""
var sub := ""
var sc := 1.0
var tex: Texture2D = null
var _hot := 0.0

func _ready() -> void:
	flat = true
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	toggled.connect(func(_on: bool) -> void: queue_redraw())

func _process(dt: float) -> void:
	var n := move_toward(_hot, 1.0 if (is_hovered() or has_focus()) else 0.0, dt * 6.0)
	if n != _hot:
		_hot = n
		queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var k := h * UITheme.BUTTON_SKEW * 0.5
	var on := button_pressed
	var pts := PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)])
	if tex != null:
		# photo recadrée pour remplir la carte
		var r := (w / h) / (tex.get_size().x / tex.get_size().y)
		var span := Vector2(minf(r, 1.0), minf(1.0 / r, 1.0))
		var uvs := PackedVector2Array()
		for p in pts:
			uvs.append(Vector2(0.5, 0.5) + (p / size - Vector2(0.5, 0.5)) * span)
		var d := 1.0 if on else lerpf(DIM, 1.0, 0.66 * _hot)
		draw_colored_polygon(pts, Color(d, d, d), uvs, tex)
	else:
		draw_colored_polygon(pts, Color(1, 1, 1, 0.14 + 0.1 * _hot))
	# ombre en bas pour lire le texte
	var y0 := h * 0.42
	var s0 := k * (1.0 - y0 / h)
	draw_polygon(PackedVector2Array([Vector2(s0, y0), Vector2(w - k + s0, y0), Vector2(w - k, h), Vector2(0, h)]),
		PackedColorArray([Color(SHADE, 0.0), Color(SHADE, 0.0), Color(SHADE, 0.8), Color(SHADE, 0.8)]))
	# le texte suit la pente du bord gauche
	var pad := PAD * sc
	var room := w - k - 2.0 * pad
	var ys := h - pad
	var yt := ys - (SUB + 9.0) * sc
	_line(UITheme.font_title(), Vector2(pad + k * (1.0 - yt / h), yt), label.to_upper(), TITLE, room, Color.WHITE)
	_line(UITheme.font(), Vector2(pad + k * (1.0 - ys / h), ys), sub, SUB, room, Color(1, 1, 1, 0.88))
	if on:
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(1, 1, 1, 0.9), 2.0)
		var ub := 5.0 * sc
		var kb := k * ub / h
		draw_colored_polygon(PackedVector2Array([Vector2(kb, h - ub), Vector2(w - k + kb, h - ub), Vector2(w - k, h), Vector2(0, h)]), Color.WHITE)

## Une ligne, réduite si une traduction dépasse la largeur disponible.
func _line(f: Font, pos: Vector2, s: String, px: float, room: float, col: Color) -> void:
	var fs := px * sc
	var tw := f.get_string_size(TranslationServer.translate(s), HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs)).x
	if tw > room:
		fs *= room / tw
	UITheme.text(self, f, pos, s, int(fs), col)
