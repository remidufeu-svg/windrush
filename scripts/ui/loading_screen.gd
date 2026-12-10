class_name LoadingScreen
extends Control
## Écran de chargement : photo plein écran (assets/ui/loading_bg.jpg), logo et barre de
## progression en bas à droite sur un léger dégradé sombre.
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
// Filtres légers sur la photo : aberration chromatique fine, étalonnage un peu désaturé et froid,
// vignettage doux, dégradé sombre sous le logo et la barre, grain fin animé.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float time = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	vec2 ca = c * 0.0025;
	vec3 col;
	col.r = texture(screen_tex, uv + ca).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - ca).b;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(l), 0.18);
	col *= vec3(0.96, 0.99, 1.04);
	col = mix(col, col * col * (3.0 - 2.0 * col), 0.25);
	float vig = smoothstep(0.38, 0.9, length(c * vec2(1.15, 1.0)));
	col *= 1.0 - vig * 0.38;
	float br = smoothstep(0.45, 1.25, uv.x * 0.6 + uv.y * 0.8);
	col *= 1.0 - br * 0.6;
	float g = h(floor(FRAGCOORD.xy) + floor(time * 12.0) * 17.31) - 0.5;
	col += g * 0.045;
	COLOR = vec4(col, 1.0);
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
	if _fx != null:
		(_fx.material as ShaderMaterial).set_shader_parameter("time", _t)
	if _bg != null:
		# très léger zoom lent sur la photo
		var z := 1.0 + 0.06 * clampf(_t / 20.0, 0.0, 1.0)
		_bg.pivot_offset = size * 0.5
		_bg.scale = Vector2(z, z)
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
