class_name ScreenTransition
extends CanvasLayer
## Transition d'écran commune, dans le langage de l'ouverture de la carte : l'écran se floute,
## se désature et passe au bleu nuit en reculant légèrement, le changement se fait à couvert,
## puis le nouvel écran est découvert par un balayage diagonal lumineux ; aberration très
## légère au plus fort. Les éléments du nouvel écran peuvent glisser en décalé (stagger).
##
## ScreenTransition.run(func(): ..., {"light": true})  # light : sous-panneaux, pause
## ScreenTransition.stagger([boutons...])
## Au repos : calque caché, aucun traitement par image.

## sons d'interface (préchargé : ne dépend pas du cache des classes globales de l'éditeur)
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")

const OUT_S := 0.30        # sortie (on couvre)
const IN_S := 0.55         # entrée (balayage)
const LIGHT_OUT_S := 0.14
const LIGHT_IN_S := 0.32
const OPEN_S := 0.55       # carte : ouverture
const CLOSE_S := 0.36      # carte : fermeture

static var _inst: ScreenTransition = null

var _rect: ColorRect
var _mat: ShaderMaterial
var _phase := 0            # 0 repos, 1 sortie, 2 entrée
var _cover := 0.0
var _reveal := 0.0
var _light := false
var _changes: Array[Callable] = []
var _in_change := false
var _time := 0.0

## Courbe commune (carte et transitions).
static func ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)

static func busy() -> bool:
	return _inst != null and is_instance_valid(_inst) and _inst._phase != 0

## Joue la sortie, appelle change à couvert, puis joue l'entrée. Sans transition disponible,
## ou appelé pendant un changement déjà à couvert, change est appelé tout de suite.
static func run(change: Callable, opts: Dictionary = {}) -> void:
	if _inst == null or not is_instance_valid(_inst) or not _inst.is_inside_tree() or _inst._in_change:
		change.call()
		return
	_inst._start(change, opts)

## Fait glisser et apparaître en décalé une liste de Controls (une image plus tard, une fois
## les conteneurs placés). opts : delay, step, dist (px à 1080p), dur.
static func stagger(controls: Array, opts: Dictionary = {}) -> void:
	if _inst == null or not is_instance_valid(_inst) or not _inst.is_inside_tree():
		return
	_inst._stagger(controls, opts)

func _enter_tree() -> void:
	_inst = self

func _exit_tree() -> void:
	if _inst == self:
		_inst = null

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/screen_transition.gdshader")
	_rect.material = _mat
	add_child(_rect)
	visible = false
	set_process(false)
	# sons d'interface : un seul nœud pour tout le jeu, posé avec la transition commune
	if UI_SFX._inst == null:
		add_sibling.call_deferred(UI_SFX.new())

func _start(change: Callable, opts: Dictionary) -> void:
	if _phase == 1:
		# déjà en train de couvrir : ce changement suit le précédent, au même moment
		_changes.append(change)
		return
	if _phase == 2:
		# pendant l'entrée : on recouvre à partir de ce qui est déjà découvert
		_cover = clampf(1.0 - ease_out(_reveal), 0.0, 1.0)
	else:
		_cover = 0.0
	_light = bool(opts.get("light", false))
	_changes = [change]
	_reveal = 0.0
	_phase = 1
	visible = true
	set_process(true)
	_push()

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	if _phase == 1:
		_cover = minf(1.0, _cover + dt / (LIGHT_OUT_S if _light else OUT_S))
		if _cover >= 1.0:
			if not _light:
				UI_SFX.play("open")
			_do_changes()
			_phase = 2
			_reveal = 0.0
	elif _phase == 2:
		_reveal = minf(1.0, _reveal + dt / (LIGHT_IN_S if _light else IN_S))
		if _reveal >= 1.0:
			_phase = 0
			_cover = 0.0
			visible = false
			set_process(false)
			return
	_push()

func _do_changes() -> void:
	var list := _changes.duplicate()
	_changes.clear()
	_in_change = true
	for c in list:
		if c.is_valid():
			c.call()
	_in_change = false

func _push() -> void:
	var c := _cover
	if _phase == 1:
		c = smoothstep(0.0, 1.0, _cover)
	_mat.set_shader_parameter("cover", c)
	_mat.set_shader_parameter("reveal", ease_out(_reveal) if _phase == 2 else 0.0)
	_mat.set_shader_parameter("darken", 0.4 if _light else 0.72)
	_mat.set_shader_parameter("zoom", 0.0 if _light else 0.035)
	_mat.set_shader_parameter("time", _time)

func _stagger_done(ctl: Control) -> void:
	if is_instance_valid(ctl):
		ctl.remove_meta("_st_to")
		ctl.remove_meta("_st_tw")

func _stagger(controls: Array, opts: Dictionary) -> void:
	await get_tree().process_frame
	var delay0: float = float(opts.get("delay", 0.04))
	var step: float = float(opts.get("step", 0.035))
	var dur: float = float(opts.get("dur", 0.38))
	var i := 0
	for c in controls:
		if not (c is Control) or not is_instance_valid(c):
			continue
		var ctl := c as Control
		if not ctl.is_visible_in_tree():
			continue
		var dist := float(opts.get("dist", 26.0)) * UITheme.ui_scale(ctl)
		# position d'arrivée : celle mémorisée si une glissade précédente est en cours
		var to: Vector2 = ctl.get_meta("_st_to") if ctl.has_meta("_st_to") else ctl.position
		if ctl.has_meta("_st_tw"):
			var old = ctl.get_meta("_st_tw")
			if old is Tween and (old as Tween).is_valid():
				(old as Tween).kill()
		ctl.set_meta("_st_to", to)
		var d := delay0 + step * float(i)
		i += 1
		ctl.modulate.a = 0.0
		ctl.position = to + Vector2(-dist, 0.0)
		var tw := ctl.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(ctl, "modulate:a", 1.0, dur * 0.85).set_delay(d)
		tw.tween_property(ctl, "position", to, dur).set_delay(d)
		tw.chain().tween_callback(_stagger_done.bind(ctl))
		ctl.set_meta("_st_tw", tw)
