extends CanvasLayer
## Intro du STORM CHALLENGE : fond noir, logo au centre, puis zoom sur le logo jusqu'au
## plein écran et fondu vers le jeu. Remplace l'intro caméra pour ce mode.

signal finished

const LOGO_PATH := "res://assets/ui/storm_challenge_logo.png"
const HOLD := 1.1      # logo posé sur le noir
const ZOOM := 1.15     # zoom + fondu
const START_H := 0.42  # hauteur du logo au départ, en part de l'écran

var _bg: ColorRect
var _logo: TextureRect
var _t := 0.0
var _done := false

func _ready() -> void:
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg = ColorRect.new()
	_bg.color = Color.BLACK  # remi 16h50 : fond noir
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bg)
	_logo = TextureRect.new()
	_logo.texture = load(LOGO_PATH) if ResourceLoader.exists(LOGO_PATH) else null
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.modulate.a = 0.0
	add_child(_logo)
	_layout(1.0)

func _layout(k: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	var h := vs.y * START_H * k
	var w := h * 1.336 * 1.15
	_logo.size = Vector2(w, h)
	_logo.position = (vs - _logo.size) * 0.5

func _process(dt: float) -> void:
	if _done or ScreenTransition.holding():   # le jeu finit de se préparer : le logo attend
		return
	_t += minf(dt, 0.1)
	# apparition douce du logo, très léger zoom pendant qu'il est posé
	if _t < HOLD:
		_logo.modulate.a = smoothstep(0.0, 0.35, _t)
		_layout(1.0 + 0.05 * _t / HOLD)
		return
	var u := clampf((_t - HOLD) / ZOOM, 0.0, 1.0)
	# zoom accéléré jusqu'à remplir l'écran (le logo passe "à travers"), puis tout s'efface
	# le logo a totalement disparu avant que le fond noir ne s'efface : rien ne traîne sur le jeu
	var e := u * u
	_layout(1.05 + 16.0 * e)
	_logo.modulate.a = 1.0 - smoothstep(0.3, 0.62, u)
	_bg.color.a = 1.0 - smoothstep(0.62, 1.0, u)
	if _logo.modulate.a <= 0.0:
		_logo.visible = false
	if u >= 1.0:
		_done = true
		finished.emit()
		queue_free()
