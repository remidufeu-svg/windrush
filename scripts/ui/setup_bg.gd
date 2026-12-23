extends Control
## Fond commun des pages de setup (remi 22 déc.) : l'image du SURF SHOP (assets/ui/shop_bg.*),
## teintée et assombrie pour que les textes restent lisibles. Pas de class_name :
## const SetupBg := preload("res://scripts/ui/setup_bg.gd"). La page SURF SHOP dessine le même fond
## elle-même (surf_shop.gd _draw_bg) : garder les deux teintes identiques.

## false = fond désactivé partout (remi 22 déc. : l image ne sert que pour la tuile et la page SURF SHOP)
const ON := false
const BASE := "res://assets/ui/shop_bg"
const TINT := Color(0.55, 0.62, 0.78, 0.5)
const VEIL := Color(0.02, 0.05, 0.12, 0.42)
static var _tex: Texture2D = null
static var _tried := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func texture() -> Texture2D:
	if _tried:
		return _tex
	_tried = true
	for e in ["png", "jpg", "jpeg", "webp"]:
		var p := "%s.%s" % [BASE, e]
		if ResourceLoader.exists(p):
			var t = load(p)
			if t is Texture2D:
				_tex = t
				return _tex
	for e in ["png", "jpg", "jpeg", "webp"]:
		var gp := ProjectSettings.globalize_path("%s.%s" % [BASE, e])
		if FileAccess.file_exists(gp):
			var img := Image.load_from_file(gp)
			if img != null and not img.is_empty():
				_tex = ImageTexture.create_from_image(img)
				return _tex
	return null


func _draw() -> void:
	var t := texture()
	if t == null:
		return
	var ts := t.get_size()
	var cs := maxf(size.x / ts.x, size.y / ts.y)
	var rs := ts * cs
	draw_texture_rect(t, Rect2((size - rs) * 0.5, rs), false, TINT)
	draw_rect(Rect2(Vector2.ZERO, size), VEIL)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


## Fond bleu dégradé commun (même dégradé que menu.gd : _home_blue), utilisé par MY RACK (setup_panel.gd).
static var _blue: GradientTexture2D = null

static func blue_tex() -> Texture2D:
	if _blue == null:
		var gr := Gradient.new()
		gr.colors = PackedColorArray([Color(0.2, 0.34, 0.54), Color(0.07, 0.16, 0.32), Color(0.03, 0.08, 0.19)])
		gr.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
		_blue = GradientTexture2D.new()
		_blue.gradient = gr
		_blue.fill = GradientTexture2D.FILL_RADIAL
		_blue.fill_from = Vector2(0.4, 0.5)
		_blue.fill_to = Vector2(1.0, 1.0)
		_blue.width = 512
		_blue.height = 288
	return _blue
