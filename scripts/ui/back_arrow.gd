extends Button
## Bouton retour unique du jeu (remi 25 déc.) : la flèche du SURF SHOP, à gauche du titre de chaque page.
## Plus petite et calée sur le bord gauche du contenu, le même sur toutes les pages (remi 26 déc.).
## Pas de class_name : const BackArrow := preload("res://scripts/ui/back_arrow.gd").
##   BackArrow.attach(root, s, cb)      # pages plein écran : toujours au même endroit
##   BackArrow.place_title(label, s)    # titre posé à sa droite, centré sur la flèche
##   var b := BackArrow.new(); b.sc = s # dans un conteneur ou à une position libre

## Case de la flèche et place sur les pages, en pixels à 1080p.
## MARGIN : marge gauche et droite des pages ; la pointe de la flèche touche le bord gauche de sa case.
const MARGIN := 72.0
const BOX := Vector2(30.0, 32.0)
const POS := Vector2(MARGIN, 92.0)
const GAP := 18.0
## Corps du titre, le même sur toutes les pages.
const TITLE_PX := 48.0
## Capitales de la police des titres, en part du corps : hauteur, et ligne de base sous le milieu de la ligne.
const CAP_H := 0.7
const CAP_BASE := 0.4
## Milieu de l'en-tête (flèche, titre, niveau, FINS).
const MID_Y := POS.y + BOX.y * 0.5
## La zone cliquable déborde du dessin.
const HIT := 22.0
const TITLE_X := POS.x + BOX.x + GAP
## Haut du contenu quand il commence sous l'en-tête.
const CONTENT_Y := 168.0

var sc := 1.0:
	set(v):
		sc = v
		custom_minimum_size = BOX * sc
		queue_redraw()


static func attach(root: Control, s: float, cb: Callable) -> Button:
	var b := new()
	b.sc = s
	b.position = POS * s
	b.size = BOX * s
	b.pressed.connect(cb)
	root.add_child(b)
	return b


static func place_title(l: Label, s: float) -> void:
	l.add_theme_font_override("font", UITheme.font_title())
	l.add_theme_font_size_override("font_size", UITheme.px(TITLE_PX, s))
	l.add_theme_color_override("font_color", Color.WHITE)
	l.offset_left = TITLE_X * s
	l.offset_right = l.offset_left
	l.offset_top = MID_Y * s
	l.offset_bottom = l.offset_top
	l.grow_vertical = Control.GROW_DIRECTION_BOTH


func _init() -> void:
	flat = true
	custom_minimum_size = BOX * sc
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	accessibility_name = "Retour"
	set_meta("ui_sfx_kind", "back")   # son de retour (ui_sfx.gd)
	set_meta("pad_back", true)
	add_to_group("pad_back")   # manette : la touche B s'affiche à côté (pad_ui.gd)
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())


func _has_point(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(HIT * sc).has_point(p)


func _draw() -> void:
	var k := sc * 0.45
	var c := Vector2(15.0, BOX.y * 0.5 + 2.4) * sc   # au milieu des capitales, un peu sous le milieu de la ligne
	var col := Color.WHITE if is_hovered() or has_focus() else Color(0.8, 0.84, 0.9)   # opaque : la tige et la pointe se recouvrent
	var w := maxf(2.5, 4.8 * sc)
	draw_polyline(PackedVector2Array([c + Vector2(-1.8, -22.9) * k, c + Vector2(-26.4, 0.0) * k, c + Vector2(-1.8, 22.9) * k]), col, w, true)
	draw_line(c + Vector2(-24.6, 0.0) * k, c + Vector2(28.2, 0.0) * k, col, w, true)
