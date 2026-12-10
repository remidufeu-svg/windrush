class_name LoadingScreen
extends Control
## Écran de chargement : photo plein écran (assets/ui/loading_bg.jpg), logo et barre de
## progression en bas à droite sur un léger dégradé sombre. Photo nette, sans filtre ni zoom.
## Barre blanche épaisse découpée en crans en parallélogrammes penchés. Angles droits partout.

const BG_PATH := "res://assets/ui/loading_bg.jpg"
const LOGO_PATH := "res://assets/ui/logo_windrush.png"
const SEGMENTS := 20
const BLUE := Color(0.035, 0.2, 0.62)

var progress := 0.0
var _shown := 0.0
var step_text := ""
var _t := 0.0
var _fade_out := -1.0
var _bg: TextureRect
var _fx: ColorRect
var _fg: Control
var _logo: Texture2D

const GRAIN_SHADER := """
shader_type canvas_item;
// Photo nette telle quelle : seulement un léger dégradé sombre sous le logo et la barre (lisibilité).
void fragment() {
	vec2 uv = SCREEN_UV;
	float br = smoothstep(0.55, 1.3, uv.x * 0.6 + uv.y * 0.8);
	COLOR = vec4(0.0, 0.0, 0.0, br * 0.5);
}
"""

func _ready() -> void:
	# sous un CanvasLayer, les ancres seules laissaient une taille nulle : on cale sur la fenêtre
	_fit()
	get_viewport().size_changed.connect(_fit)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BG_PATH):
		_bg.texture = load(BG_PATH)
	if ResourceLoader.exists(LOGO_PATH):
		_logo = load(LOGO_PATH)
	add_child(_bg)
	_fx = ColorRect.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = GRAIN_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_fx.material = mat
	add_child(_fx)
	_fg = Control.new()
	_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fg.draw.connect(_draw_fg)
	add_child(_fg)
	_fit()

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	for c in [_bg, _fx, _fg]:
		if c != null:
			c.position = Vector2.ZERO
			c.size = size

func set_step(k: float, text: String) -> void:
	progress = clampf(k, 0.0, 1.0)
	step_text = text

## Fondu de sortie, puis suppression du calque qui le porte.
func finished_free(layer: Node) -> void:
	tree_exited.connect(func() -> void: layer.queue_free())

## Fondu de sortie puis suppression.
func finish() -> void:
	progress = 1.0
	_fade_out = 0.0

func _process(dt: float) -> void:
	_t += dt
	_shown = move_toward(_shown, progress, dt * 1.8)
	if _fade_out >= 0.0:
		_fade_out += dt
		modulate.a = clampf(1.0 - _fade_out / 0.6, 0.0, 1.0)
		if _fade_out > 0.6:
			queue_free()
	if _fg != null:
		_fg.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BLUE)

func _draw_fg() -> void:
	var sz := size
	var s := UITheme.ui_scale(self)
	var enter := clampf(_t / 0.6, 0.0, 1.0)
	var mx := sz.x - 64.0 * s
	var by := sz.y - 64.0 * s
	# barre : crans en parallélogrammes penchés
	var bw := minf(460.0 * s, sz.x * 0.45)
	var bh := 22.0 * s
	var gap := 6.0 * s
	var skew := bh * 0.55
	var seg := (bw - gap * float(SEGMENTS - 1) - skew) / float(SEGMENTS)
	var x0 := mx - bw
	var filled := _shown * float(SEGMENTS)
	for i in SEGMENTS:
		var x := x0 + float(i) * (seg + gap)
		var poly := PackedVector2Array([Vector2(x + skew, by - bh), Vector2(x + skew + seg, by - bh), Vector2(x + seg, by), Vector2(x, by)])
		var f := clampf(filled - float(i), 0.0, 1.0)
		var a := lerpf(0.16, 1.0, f)
		_fg.draw_colored_polygon(poly, Color(1, 1, 1, a * enter))
	# logo aligné à droite au-dessus de la barre
	if _logo != null:
		var lh := 190.0 * s
		var lw := lh * float(_logo.get_width()) / float(_logo.get_height())
		_fg.draw_texture_rect(_logo, Rect2(Vector2(mx - lw, by - bh - 18.0 * s - lh), Vector2(lw, lh)), false, Color(1, 1, 1, enter))
	# pourcentage discret à gauche de la barre
