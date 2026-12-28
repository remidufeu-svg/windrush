class_name UiSfx
extends Node
## Sons d'interface (pack « Soft UI Clicks » de remi, 13 déc., découpé et normalisé : tous les
## fichiers au même niveau perçu, -14 LUFS sur 100 ms, crête <= -1 dB) : survol et clic des
## boutons, choix d'une vignette, JOUER, retour, onglets, interrupteurs, curseurs, ouverture et
## fermeture de la pause, transitions d'écran.
## Branché tout seul sur chaque bouton, curseur, liste et vignette qui entre dans l'arbre.
## Bus « Interface », discret, envoyé sur Master : suit le volume général.
## Fichiers : assets/sounds/ui/ui_<nom>.ogg + variantes ui_<nom>_1.._8.ogg (tirées au hasard,
## jamais deux fois la même de suite). Repli sur l'ancien ui_<nom>.wav s'il n'y a pas d'ogg.

const DIR := "res://assets/sounds/ui/"
const NAMES := ["hover", "click", "back", "confirm", "play", "open", "close", "tab", "toggle", "tick", "notify", "error"]
const BUS := "Interface"
const BUS_DB := -9.0
## Les fichiers sont au même niveau : ici seulement la hiérarchie du mix (dB).
## Survol et crans de curseur en retrait, JOUER / NAVIGUER au-dessus du reste.
const GAIN := {"hover": -9.0, "tick": -12.0, "tab": -6.0, "click": -4.0, "back": -4.0, "toggle": -5.0,
		"confirm": -2.5, "play": -1.0, "open": -5.0, "close": -5.0, "notify": -4.0, "error": -4.0}
## Niveau commun de tous les sons d'interface (remi 13 déc. 19h « réduit son UI » : -5 dB).
## Ici et pas sur le bus : Settings.apply_audio repose le volume du bus Interface.
const LEVEL_DB := -5.0
## Écart minimal entre deux déclenchements du même son (s).
const GAP := {"hover": 0.05, "tick": 0.045}
## Textes de boutons qui reviennent en arrière (comparés en minuscules).
const BACK_TEXTS := ["retour", "menu principal", "fermer", "annuler", "back", "main menu", "close", "cancel"]

static var _inst: UiSfx = null

var _streams := {}         # nom -> Array[AudioStream]
var _last_var := {}        # nom -> index de la dernière variante jouée
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _last := {}            # nom -> temps (s) du dernier déclenchement
var _keyboard := false     # dernière entrée au clavier ou à la manette (survol par focus)

## Joue un son d'interface (sans effet si le nœud n'existe pas encore).
## pitch <= 0 : légère variation aléatoire.
static func play(n: String, pitch := 0.0) -> void:
	if _inst != null and is_instance_valid(_inst):
		_inst._play(n, pitch)

## Chemin du son principal (pour les écrans qui jouent eux-mêmes, ex. le chargement).
static func path_of(n: String) -> String:
	var p := DIR + "ui_%s.ogg" % n
	if ResourceLoader.exists(p):
		return p
	return DIR + "ui_%s.wav" % n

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
		var arr: Array[AudioStream] = []
		var p0 := DIR + "ui_%s.ogg" % n
		if ResourceLoader.exists(p0):
			arr.append(load(p0))
			for k in range(1, 9):
				var pk := DIR + "ui_%s_%d.ogg" % [n, k]
				if ResourceLoader.exists(pk):
					arr.append(load(pk))
		elif ResourceLoader.exists(DIR + "ui_%s.wav" % n):
			arr.append(load(DIR + "ui_%s.wav" % n))
		if not arr.is_empty():
			_streams[n] = arr
	# sons sans fichier : se rabattent sur un voisin
	for pair in [["play", "confirm"], ["tab", "click"], ["toggle", "click"], ["tick", "hover"]]:
		if not _streams.has(pair[0]) and _streams.has(pair[1]):
			_streams[pair[0]] = _streams[pair[1]]
	for k in 8:
		var a := AudioStreamPlayer.new()
		a.bus = BUS
		add_child(a)
		_pool.append(a)
	get_tree().node_added.connect(_on_node_added)
	_hook_tree(get_tree().root)

func _input(e: InputEvent) -> void:
	if e is InputEventKey or e is InputEventAction or e is InputEventJoypadButton or e is InputEventJoypadMotion:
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
	if c is OptionButton:
		c.set_meta("_ui_sfx", true)
		c.mouse_entered.connect(_hover.bind(c))
		c.focus_entered.connect(_focus.bind(c))
		(c as OptionButton).pressed.connect(_play.bind("open", 0.0))
		(c as OptionButton).item_selected.connect(func(_i: int) -> void: _play("click"))
	elif c is CheckButton or c is CheckBox:
		c.set_meta("_ui_sfx", true)
		c.mouse_entered.connect(_hover.bind(c))
		c.focus_entered.connect(_focus.bind(c))
		# pressed (clic du joueur seulement) : toggled part aussi quand le menu pose la valeur
		var bb := c as BaseButton
		bb.pressed.connect(func() -> void: _play("toggle", 1.06 if bb.button_pressed else 0.9))
	elif c is BaseButton:
		c.set_meta("_ui_sfx", true)
		c.mouse_entered.connect(_hover.bind(c))
		c.focus_entered.connect(_focus.bind(c))
		(c as BaseButton).pressed.connect(_pressed.bind(c))
	elif c is ModeCard:
		c.set_meta("_ui_sfx", true)
		c.mouse_entered.connect(_hover.bind(c))
		c.focus_entered.connect(_focus.bind(c))
		(c as ModeCard).chosen.connect(_play.bind("confirm", 0.0))
	elif c is TabBar:
		c.set_meta("_ui_sfx", true)
		(c as TabBar).tab_changed.connect(func(_i: int) -> void: _play("tab"))
	elif c is Range and (c is Slider or c is ScrollBar):
		c.set_meta("_ui_sfx", true)
		if c is Slider:
			c.mouse_entered.connect(_hover.bind(c))
			c.focus_entered.connect(_focus.bind(c))
			# cran à chaque pas, plus aigu vers la droite
			(c as Range).value_changed.connect(_tick.bind(c))

func _hover(c: Control) -> void:
	if c is BaseButton and (c as BaseButton).disabled:
		return
	_play("hover")

func _focus(c: Control) -> void:
	# focus donné au clavier ou à la manette seulement (pas celui posé à l'ouverture d'une page)
	if _keyboard:
		_hover(c)

func _tick(_v: float, r: Range) -> void:
	# seulement quand le joueur bouge le curseur (pas quand le menu pose la valeur)
	if not r.is_visible_in_tree() or not (r.has_focus() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		return
	var span := r.max_value - r.min_value
	var u := 0.5 if span <= 0.0 else clampf((r.value - r.min_value) / span, 0.0, 1.0)
	_play("tick", 0.88 + 0.3 * u)

func _pressed(c: Control) -> void:
	if c.has_meta("ui_sfx_kind"):
		_play(String(c.get_meta("ui_sfx_kind")))
		return
	var t := ""
	if c is Button:
		t = (c as Button).text.strip_edges().to_lower()
	if t in BACK_TEXTS or tr("Retour").to_lower() == t:
		_play("back")
	elif t in ["naviguer", "jouer", "sail", "play", "lancer le tutoriel"]:
		_play("play")
	elif c.theme_type_variation == "AccentButton":
		_play("confirm")
	elif c is Button and (c as Button).toggle_mode and (c as Button).button_group != null:
		_play("tab")
	else:
		_play("click")

func _pick(n: String) -> AudioStream:
	var arr: Array = _streams.get(n, [])
	if arr.is_empty():
		return null
	if arr.size() == 1:
		return arr[0]
	var prev := int(_last_var.get(n, -1))
	var i := randi() % arr.size()
	if i == prev:
		i = (i + 1 + randi() % (arr.size() - 1)) % arr.size()
	_last_var[n] = i
	return arr[i]

func _play(n: String, pitch := 0.0) -> void:
	if _pool.is_empty():
		return
	# anti-rafale : un même son pas plus d'une fois toutes les 60 ms (survol, crans : moins)
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(n, -1.0)) < float(GAP.get(n, 0.06)):
		return
	var st := _pick(n)
	if st == null:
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
	SoundTune.attach(p, "ui_" + n)
	p.volume_db = LEVEL_DB + float(GAIN.get(n, -4.0))
	p.pitch_scale = pitch if pitch > 0.0 else randf_range(0.97, 1.03)
	p.play()
