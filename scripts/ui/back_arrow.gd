extends Button
## Bouton retour unique du jeu (remi 25 déc.) : la flèche du SURF SHOP, à gauche du titre de chaque page.
## Pas de class_name : const BackArrow := preload("res://scripts/ui/back_arrow.gd").
##   BackArrow.attach(root, s, cb)      # pages plein écran : toujours au même endroit
##   BackArrow.place_title(label, s)    # titre posé à sa droite, centré sur la flèche
##   var b := BackArrow.new(); b.sc = s # dans un conteneur ou à une position libre

## Case de la flèche et place sur les pages, en pixels à 1080p.
const BOX := Vector2(68.0, 68.0)
const POS := Vector2(110.0, 74.0)
const GAP := 24.0
const TITLE_X := POS.x + BOX.x + GAP
## Haut du contenu quand il commence sous l'en-tête.
const CONTENT_Y := POS.y + BOX.y + 26.0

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


static func place_title(l: Label, s: float, px: float = 48.0) -> void:
	l.add_theme_font_override("font", UITheme.font_title())
	l.add_theme_font_size_override("font_size", UITheme.px(px, s))
	l.offset_left = TITLE_X * s
	l.offset_right = l.offset_left
	l.offset_top = (POS.y + BOX.y * 0.5) * s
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
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())


func _draw() -> void:
	var c := Vector2(33.0, BOX.y * 0.5) * sc
	var col := Color.WHITE if is_hovered() or has_focus() else Color(0.8, 0.84, 0.9)   # opaque : la tige et la pointe se recouvrent
	var w := maxf(5.0, 9.7 * sc)
	draw_polyline(PackedVector2Array([c + Vector2(-1.8, -22.9) * sc, c + Vector2(-26.4, 0.0) * sc, c + Vector2(-1.8, 22.9) * sc]), col, w, true)
	draw_line(c + Vector2(-24.6, 0.0) * sc, c + Vector2(28.2, 0.0) * sc, col, w, true)
