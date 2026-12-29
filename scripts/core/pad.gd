extends Node
## Manette : quel appareil sert en ce moment, lecture analogique des sticks et des gâchettes, navigation
## dans les menus, et envoi des vibrations. Un seul nœud, créé par Settings.
##
## `on` : la manette est le dernier appareil utilisé en solo. Au clavier rien ne change (écoute, textes) et la
## manette posée sur le bureau ne vibre pas. En écran partagé, chaque joueur a la sienne (split_input.gd).
##
## Les valeurs sont lues sur la manette elle-même, pas dans l'état des actions : une gâchette tenue pendant
## l'intro ou la pause est reprise dès le retour en jeu, sans avoir à la relâcher.

const Keybinds := preload("res://scripts/core/keybinds.gd")

const WAKE := 0.35           # course d'un stick ou d'une gâchette qui fait passer à la manette
const STICK_DEAD := 0.14     # zone morte des sticks (jeu du ressort, manette usée)
const TRIG_DEAD := 0.06      # zone morte des gâchettes
const STEER_CURVE := 1.45    # barre : fine autour du centre, entière en butée
const AIR_DEAD := 0.30       # en l'air, un stick à peine penché ne lance pas de rotation
const NAV_ON := 0.55         # menus : stick considéré comme une flèche
const NAV_OFF := 0.35
const NAV_DELAY := 0.38      # répétition quand la direction reste tenue
const NAV_REPEAT := 0.11
const MOUSE_WAKE := 24.0      # px : un vrai mouvement de souris dans un menu rend la main à la souris
const NAV := ["ui_left", "ui_right", "ui_up", "ui_down"]
const GAME_BUTTONS := ["saut", "pomper", "manoeuvre", "harnais", "figure"]

static var on := false
static var dev := 0
static var menu := false              # une page est à l'écran (pad_ui.gd)
static var sent := Vector2.ZERO        # dernier niveau envoyé aux moteurs (faible, fort), pour les bancs
static var _mute_until := 0
static var _binds := {}                # action -> événements manette (relus après un remappage)

var _nav := -1
var _nav_t := 0.0
var _mouse := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_menu_actions()
	get_tree().root.add_child.call_deferred(load("res://scripts/ui/pad_ui.gd").new())
	get_tree().root.window_input.connect(_seen)
	Input.joy_connection_changed.connect(_connected)
	Settings.changed.connect(func(k: String) -> void:
		if k == "keys" or k == "controls":
			refresh_binds())

# --- Quel appareil ---------------------------------------------------------------

func _connected(d: int, connected: bool) -> void:
	if not connected and d == dev and on:
		_switch(false, 0)

func _seen(e: InputEvent) -> void:
	if e is InputEventKey:
		if on and e.pressed and not e.echo:
			_switch(false, dev)
	elif e is InputEventMouseMotion:
		_mouse += (e as InputEventMouseMotion).relative.length() if on and menu else 0.0
		if _mouse > MOUSE_WAKE:
			_switch(false, dev)
	elif e is InputEventMouseButton:
		if on and e.pressed and not _in_game():
			_switch(false, dev)
	elif e is InputEventJoypadButton:
		if e.pressed and (not on or e.device != dev):
			_switch(true, e.device)
	elif e is InputEventJoypadMotion:
		if absf(e.axis_value) > WAKE and (not on or e.device != dev):
			_switch(true, e.device)

func _switch(p_on: bool, p_dev: int) -> void:
	if on and not p_on:
		Input.stop_joy_vibration(dev)
	var changed := on != p_on
	on = p_on
	_mouse = 0.0
	dev = maxi(p_dev, 0)
	if changed:
		Keybinds.pad_names = p_on
		Settings.changed.emit("keys")   # aide des touches réécrite pour l'appareil utilisé

static func _in_game() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

# --- Lecture analogique ------------------------------------------------------------

static func refresh_binds() -> void:
	_binds.clear()

static func _events(action: String) -> Array:
	if not _binds.has(action):
		var l: Array = []
		if InputMap.has_action(action):
			for e in InputMap.action_get_events(action):
				if e is InputEventJoypadButton or e is InputEventJoypadMotion:
					l.append(e)
		_binds[action] = l
	return _binds[action]

## Vrai si l'action est sur un axe (gâchette ou stick), donc dosable.
static func analog(action: String) -> bool:
	for e in _events(action):
		if e is InputEventJoypadMotion:
			return true
	return false

## Appui 0..1 d'une action sur une manette, zone morte retirée.
static func strength(action: String, d: int) -> float:
	if d < 0 or muted():
		return 0.0
	var best := 0.0
	for e in _events(action):
		if e is InputEventJoypadButton:
			if Input.is_joy_button_pressed(d, (e as InputEventJoypadButton).button_index):
				return 1.0
		else:
			var m := e as InputEventJoypadMotion
			var trig := m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT
			best = maxf(best, dead(Input.get_joy_axis(d, m.axis) * (1.0 if m.axis_value >= 0.0 else -1.0), TRIG_DEAD if trig else STICK_DEAD))
	return best

## Zone morte puis course remise à l'échelle : pas de marche à la sortie, 1 un peu avant la butée.
static func dead(v: float, dz: float) -> float:
	return signf(v) * clampf((absf(v) - dz) / (0.97 - dz), 0.0, 1.0)

## Barre : -1 droite à +1 gauche, douce autour du centre.
static func steer(d: int) -> float:
	var v := strength("gauche", d) - strength("droite", d)
	return signf(v) * pow(absf(v), STEER_CURVE)

## Stick gauche haut / bas, +1 vers soi (tiré).
static func pull(d: int, dz := AIR_DEAD) -> float:
	return 0.0 if muted() else dead(Input.get_joy_axis(d, JOY_AXIS_LEFT_Y), dz)

## Stick droit : regard (x vers la droite, y vers le haut).
static func look(d: int) -> Vector2:
	if muted():
		return Vector2.ZERO
	var v := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X), -Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y))
	var l := dead(v.length(), 0.18)
	return v.normalized() * pow(l, 1.4) if l > 0.0 else Vector2.ZERO

## Commandes coupées un instant (intro de la caméra, retour de pause).
static func mute(ms: int) -> void:
	_mute_until = maxi(_mute_until, Time.get_ticks_msec() + ms)

static func muted() -> bool:
	return Time.get_ticks_msec() < _mute_until

## Retour en jeu depuis un menu : le A qui a validé « Reprendre » ne doit pas faire sauter en se relâchant.
static func flush() -> void:
	for a in GAME_BUTTONS:
		if InputMap.has_action(a) and Input.is_action_pressed(a):
			Input.action_release(a)

# --- Vibrations --------------------------------------------------------------------

## Force réglée par le joueur, 0 à 1,5.
static func vibe() -> float:
	return clampf(Settings.pad_vibe, 0.0, 1.5)

## weak : petit moteur rapide (droite), strong : gros moteur grave (gauche).
static func rumble(d: int, weak: float, strong: float, dur: float) -> void:
	if d < 0:
		return
	var k := vibe()
	sent = Vector2(clampf(weak * k, 0.0, 1.0), clampf(strong * k, 0.0, 1.0))
	if sent == Vector2.ZERO:
		Input.stop_joy_vibration(d)
	else:
		Input.start_joy_vibration(d, sent.x, sent.y, dur)

# --- Menus -------------------------------------------------------------------------
# Godot ne met plus la manette dans ses actions ui_* : A valide, B revient. LB / RB (onglets) passent par pad_ui.gd :
# branchés sur ui_focus_next, un bouton resté sélectionné en jeu avalait RB, et la vue ne changeait pas.
# Croix et stick gauche envoient une flèche par cran (avec répétition) : branché directement, un stick envoie
# des dizaines d'événements par seconde et les pages défilent toutes seules.

func _menu_actions() -> void:
	for p in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.device = -1
		e.button_index = p[1]
		if InputMap.has_action(p[0]):
			_strip_pad(p[0])
			InputMap.action_add_event(p[0], e)
	for a in NAV + ["ui_focus_next", "ui_focus_prev"]:
		if InputMap.has_action(a):
			_strip_pad(a)

static func _strip_pad(action: String) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton or e is InputEventJoypadMotion:
			InputMap.action_erase_event(action, e)

func _nav_dir() -> int:
	for i in 4:
		if Input.is_joy_button_pressed(dev, [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN][i]):
			return i
	var v := Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
	var th := NAV_ON if _nav < 0 else NAV_OFF
	if absf(v.x) >= absf(v.y):
		return -1 if absf(v.x) < th else (0 if v.x < 0.0 else 1)
	return -1 if absf(v.y) < th else (2 if v.y < 0.0 else 3)

func _process(dt: float) -> void:
	if not on:
		return
	_mouse = maxf(0.0, _mouse - 60.0 * dt)   # une table qui vibre ne compte pas
	var n := _nav_dir()
	if n != _nav:
		_nav = n
		_nav_t = NAV_DELAY
		if n >= 0:
			_press(n)
	elif n >= 0:
		_nav_t -= dt
		if _nav_t <= 0.0:
			_nav_t = NAV_REPEAT
			_press(n)

func _press(i: int) -> void:
	for down in [true, false]:
		var e := InputEventAction.new()
		e.action = NAV[i]
		e.pressed = down
		Input.parse_input_event(e)
