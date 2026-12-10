class_name UiSfx
extends Node
## Sons d'interface (pack de remi, assets/sounds/ui) : survol et clic des boutons, choix d'une
## vignette, retour, ouverture et fermeture de la pause, transitions d'écran.
## Branché tout seul sur chaque bouton, curseur et vignette qui entre dans l'arbre.
## Bus « Interface », discret, envoyé sur Master : suit le volume général.

const DIR := "res://assets/sounds/ui/"
const NAMES := ["hover", "click", "back", "confirm", "open", "close", "notify", "error"]
const BUS := "Interface"
const BUS_DB := -9.0
## volume propre à chaque son (dB), le survol très bas
const GAIN := {"hover": -10.0, "click": -4.0, "back": -4.0, "confirm": -2.0, "open": -5.0, "close": -5.0, "notify": -4.0, "error": -4.0}

static var _inst: UiSfx = null

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _last := {}            # nom -> temps (s) du dernier déclenchement
var _keyboard := false     # dernière entrée au clavier ou à la manette (survol par focus)

## Joue un son d'interface (sans effet si le nœud n'existe pas encore).
static func play(n: String) -> void:
	if _inst != null and is_instance_valid(_inst):
		_inst._play(n)

func _enter_tree() -> void:
	_inst = self

func _exit_tree() -> void:
	if _inst == self:
		_inst = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, "Master")
		AudioServer.set_bus_volume_db(i, BUS_DB)
	for n in NAMES:
		var p: String = DIR + "ui_%s.wav" % n
		if ResourceLoader.exists(p):
			_streams[n] = load(p)
	for k in 6:
		var a := AudioStreamPlayer.new()
		a.bus = BUS
		add_child(a)
		_pool.append(a)
	get_tree().node_added.connect(_on_node_added)
	_hook_tree(get_tree().root)

func _input(e: InputEvent) -> void:
	if e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion:
		_keyboard = true
	elif e is InputEventMouseMotion or e is InputEventMouseButton:
		_keyboard = false

func _hook_tree(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children():
		_hook_tree(c)

func _on_node_added(n: Node) -> void:
	if not (n is Control) or n.has_meta("_ui_sfx"):
		return
	var c := n as Control
	if c is BaseButton:
		c.set_meta("_ui_sfx", true)
		c.mouse_entered.connect(_hover.bind(c))
		c.focus_entered.connect(_focus.bind(c))
		(c as BaseButton).pressed.connect(_pressed.bind(c))
	elif c is ModeCard:
		c.set_meta("_ui_sfx", true)
		c.mouse_entered.connect(_hover.bind(c))
		c.focus_entered.connect(_focus.bind(c))
		(c as ModeCard).chosen.connect(_play.bind("confirm"))
	elif c is Slider:
		c.set_meta("_ui_sfx", true)
		c.mouse_entered.connect(_hover.bind(c))
		(c as Slider).drag_ended.connect(func(_changed: bool) -> void: _play("click"))

func _hover(c: Control) -> void:
	if c is BaseButton and (c as BaseButton).disabled:
		return
	_play("hover")

func _focus(c: Control) -> void:
	# focus donné au clavier ou à la manette seulement (pas celui posé à l'ouverture d'une page)
	if _keyboard:
		_hover(c)

func _pressed(c: Control) -> void:
	var t := ""
	if c is Button:
		t = (c as Button).text.strip_edges().to_lower()
	if t in ["retour", "menu principal", "fermer"]:
		_play("back")
	elif c.theme_type_variation == "AccentButton":
		_play("confirm")
	else:
		_play("click")

func _play(n: String) -> void:
	var st: AudioStream = _streams.get(n)
	if st == null or _pool.is_empty():
		return
	# anti-rafale : un même son pas plus d'une fois toutes les 60 ms
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(n, -1.0)) < 0.06:
		return
	_last[n] = now
	var p := _pool[_pool_i]
	for k in _pool.size():
		var q := _pool[(_pool_i + k) % _pool.size()]
		if not q.playing:
			p = q
			break
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = st
	p.volume_db = float(GAIN.get(n, -4.0))
	p.pitch_scale = randf_range(0.97, 1.03)
	p.play()
