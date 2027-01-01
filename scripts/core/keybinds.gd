extends RefCounted
## Commandes remappables (clavier et manette) : liste des actions, lecture / écriture de l'InputMap,
## sauvegarde dans user://controls.cfg. Les valeurs par défaut sont celles posées par Settings au
## démarrage (relevées une fois, avant d'appliquer la sauvegarde).
##
## Format d'une touche sérialisée : "p:<physical_keycode>" (touche physique, AZERTY et QWERTY),
## "l:<keycode>" (touche logique, anciennes valeurs par défaut), "b:<bouton>" (manette),
## "a:<axe>:<signe>" (stick ou gâchette).

const CFG_PATH := "user://controls.cfg"

## [action, libellé, groupe]
const ACTIONS := [
	["border", "Border", "Navigation"],
	["deborder", "Choquer", "Navigation"],
	["gauche", "Tourner à gauche", "Navigation"],
	["droite", "Tourner à droite", "Navigation"],
	["pomper", "Pomper", "Navigation"],
	["saut", "Saut (maintenir)", "Navigation"],
	["manoeuvre", "Virement / jibe", "Navigation"],
	["harnais", "Harnais", "Navigation"],
	["figure", "Figure (freestyle, wing)", "Navigation"],
	["bordure_plus", "Bordure plus dure (wishbone PRO)", "Navigation"],
	["bordure_moins", "Bordure plus molle (wishbone PRO)", "Navigation"],
	["vue", "Vue", "Caméra et interface"],
	["derriere", "Regarder derrière", "Caméra et interface"],
	["interface", "Interface (complète / épurée / masquée)", "Caméra et interface"],
	["carte", "Carte", "Caméra et interface"],
	["radio_suiv", "Radio, musique suivante", "Caméra et interface"],
	["radio_prec", "Radio, musique précédente", "Caméra et interface"],
	["aide", "Aide des touches", "Caméra et interface"],
	["photo", "Mode photo", "Caméra et interface"],
	["filmer", "Filmer (lance, arrête)", "Caméra et interface"],
	["recommencer", "Recommencer (maintenir)", "Session"],
	["pause", "Pause", "Session"],
	["debug", "Menu debug", "Session"],
]

## Combinaisons expliquées sous les touches (non modifiables ici : elles suivent les touches ci-dessus).
## [titre, précision, [[touches, libellé], ...]] ; {action} = touche réelle de l'action.
const COMBOS := [
	["Figures en l'air", "Windsurf et windfoil : touche maintenue pendant le saut.", [
		["{border}", "Backflip"],
		["{deborder}", "Frontflip"],
		["{gauche} / {droite}", "Hélico"],
		["{manoeuvre}", "Table top"],
		["{harnais}", "One-footer"],
		["{harnais} + {saut}", "No-footer"],
		["{saut}", "Tweak"],
	]],
	["Figures freestyle", "Freestyle, vagues et Tide Bull : rappuie sur la touche Figure dans la zone blanche de la jauge.", [
		["{figure}", "Spock"],
		["{figure} + {border}", "Vulcan"],
		["{figure} + {deborder}", "Culo"],
		["{figure} + {gauche} / {droite}", "Flaka"],
	]],
	["Wingfoil, en l'air", "Touche maintenue pendant le saut.", [
		["{border}", "Backflip"],
		["{deborder}", "Frontflip"],
		["{gauche} / {droite}", "360°"],
		["{harnais} + {border}", "Backloop"],
		["{harnais} + {deborder}", "Frontloop"],
		["{manoeuvre}", "Grab"],
	]],
	["Wingfoil, en vol", "Rappuie sur la touche Figure dans la zone blanche de la jauge.", [
		["{figure}", "360° en vol"],
		["{figure} + {border}", "Duck jibe / duck tack"],
		["{figure} + {deborder}", "Jibe toeside / tack to toeside"],
		["{figure} + {gauche} / {droite}", "360° avec la wing"],
		["{figure} + {manoeuvre}", "Handle pass"],
		["{figure} + {harnais}", "360° sans les mains"],
		["{figure} + {harnais} + {border}", "Backwinded 360°"],
		["{figure} + {harnais} + {deborder}", "Jibe to switch"],
		["{figure} + {harnais} + {gauche} / {droite}", "Flaka"],
	]],
]

## Manette : les mêmes figures, gestes de la manette (les gâchettes tiennent la voile, le stick gauche lance la figure).
## Même ordre que COMBOS.
const PAD_COMBOS := [
	["Stick G ↓", "Stick G ↑", "Stick G ← / →", "{manoeuvre}", "{harnais}", "{harnais} + {saut}", "{saut}"],
	["{figure}", "{figure} + Stick G ↑", "{figure} + Stick G ↓", "{figure} + Stick G ← / →"],
	["Stick G ↓", "Stick G ↑", "Stick G ← / →", "{harnais} + Stick G ↓", "{harnais} + Stick G ↑", "{manoeuvre}"],
	["{figure}", "{figure} + Stick G ↑", "{figure} + Stick G ↓", "{figure} + Stick G ← / →", "{figure} + {manoeuvre}", "{figure} + {harnais}",
		"{figure} + {harnais} + Stick G ↑", "{figure} + {harnais} + Stick G ↓", "{figure} + {harnais} + Stick G ← / →"],
]

## Gestes de la manette qui n'ont pas de case à eux (fixes) : [geste, libellé]
const PAD_FIXED := [
	["Stick D", "Regarder autour, revient au centre en le lâchant"],
	["Stick G ↓ / ↑", "En foil : voler plus haut / plus bas"],
	["Stick G ↓ / ↑", "En l'air : backflip / frontflip"],
	["LT à fond, voile choquée", "Voile à contre : freiner"],
	["LB / RB", "Menus : changer d'onglet"],
	["Palettes au dos", "Saut, virement / jibe, pomper, harnais (selon la manette)"],
]

## Écran partagé : actions lues au clavier par joueur (touches fixes de split_input.gd).
const DUO := ["border", "deborder", "gauche", "droite", "pomper", "saut", "manoeuvre", "harnais", "recommencer", "vue", "derriere"]

## Raccourcis fixes (non modifiables) : [touche, libellé]
const FIXED := [
	["Clic droit (maintenir)", "Regarder autour à la souris"],
	["Ctrl + K  /  F6", "Ciné Studio"],
	["F8", "Mode trailer (plans de bande-annonce)"],
	["Ctrl + J  /  F4", "Mode réglage"],
	["Ctrl + P", "Mode photo"],
	["Ctrl + T  /  F7", "Caméra libre (debug)"],
	["Ctrl + M", "Réglage des matériaux de la map"],
	["Ctrl + N", "Réglage des sons"],
	["F11  /  Alt + Entrée", "Plein écran"],
	["Entrée (maintenir)", "Passer une étape du tutoriel"],
	["Ctrl + H", "Debug de l'accueil (sur l'accueil)"],
	["F9  /  Ctrl + L", "Mesure des performances"],
]

static var _defaults: Dictionary = {}   # action -> Array[InputEvent]
static var _ready_done := false

# --- Démarrage -----------------------------------------------------------------

## À appeler après Settings._setup_inputs() : complète les actions manquantes, relève les valeurs
## par défaut, puis applique la sauvegarde.
static func init() -> void:
	_ensure_defaults()
	_snapshot()
	load_and_apply()
	_ready_done = true

static func _ensure_defaults() -> void:
	_mk("figure", [["p", KEY_G]], [["b", JOY_BUTTON_LEFT_SHOULDER]])
	# photo : pas de bouton. Le clic du stick gauche partait tout seul en carvant fort, et coupait la session
	_mk("photo", [["p", KEY_P]], [])
	_mk("filmer", [["p", KEY_B]], [])
	_mk("aide", [["p", KEY_H]], [])
	_mk("radio_suiv", [["p", KEY_T]], [["b", JOY_BUTTON_DPAD_RIGHT]])
	_mk("radio_prec", [["p", KEY_Y]], [["b", JOY_BUTTON_DPAD_LEFT]])
	_mk("bordure_plus", [["p", KEY_PAGEUP]], [["b", JOY_BUTTON_DPAD_UP]])
	_mk("bordure_moins", [["p", KEY_PAGEDOWN]], [["b", JOY_BUTTON_DPAD_DOWN]])
	# palettes sous la manette (Elite) : les quatre touches de façade, sans lâcher les sticks. Droite haut, gauche haut,
	# droite bas, gauche bas. Beaucoup de manettes ne les déclarent pas : elles recopient une touche, réglée sur la manette
	for p in [["saut", JOY_BUTTON_PADDLE1], ["manoeuvre", JOY_BUTTON_PADDLE2], ["pomper", JOY_BUTTON_PADDLE3], ["harnais", JOY_BUTTON_PADDLE4]]:
		if InputMap.has_action(p[0]):
			InputMap.action_add_event(p[0], from_str("b:%d" % p[1]))

static func _mk(action: String, keys: Array, pads: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for k in keys:
		InputMap.action_add_event(action, from_str("%s:%d" % [k[0], k[1]]))
	for p in pads:
		InputMap.action_add_event(action, from_str("b:%d" % p[1]))

static func _snapshot() -> void:
	_defaults.clear()
	for a in ACTIONS:
		var id: String = a[0]
		var evs: Array = []
		if InputMap.has_action(id):
			for e in InputMap.action_get_events(id):
				evs.append(e.duplicate())
		_defaults[id] = evs

# --- Sérialisation ---------------------------------------------------------------

static func to_str(e: InputEvent) -> String:
	if e is InputEventKey:
		var k := e as InputEventKey
		if k.physical_keycode != 0:
			return "p:%d" % k.physical_keycode
		return "l:%d" % k.keycode
	if e is InputEventJoypadButton:
		return "b:%d" % (e as InputEventJoypadButton).button_index
	if e is InputEventJoypadMotion:
		var m := e as InputEventJoypadMotion
		return "a:%d:%d" % [m.axis, 1 if m.axis_value >= 0.0 else -1]
	return ""

static func from_str(s: String) -> InputEvent:
	var p := s.split(":")
	if p.size() < 2:
		return null
	match p[0]:
		"p":
			var k := InputEventKey.new()
			k.physical_keycode = int(p[1]) as Key
			return k
		"l":
			var k := InputEventKey.new()
			k.keycode = int(p[1]) as Key
			return k
		"b":
			var b := InputEventJoypadButton.new()
			b.device = -1
			b.button_index = int(p[1]) as JoyButton
			return b
		"a":
			if p.size() < 3:
				return null
			var m := InputEventJoypadMotion.new()
			m.device = -1
			m.axis = int(p[1]) as JoyAxis
			m.axis_value = float(int(p[2]))
			return m
	return null

static func _is_key(s: String) -> bool:
	return s.begins_with("p:") or s.begins_with("l:")

# --- Lecture ---------------------------------------------------------------------

## Touches clavier d'une action (chaînes sérialisées), au plus 2.
static func keys_of(action: String) -> Array:
	var out: Array = []
	if not InputMap.has_action(action):
		return out
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and out.size() < 2:
			out.append(to_str(e))
	return out

## Première commande manette d'une action ("" si aucune).
static func pad_of(action: String) -> String:
	if not InputMap.has_action(action):
		return ""
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton or e is InputEventJoypadMotion:
			return to_str(e)
	return ""

static func _label_code(s: String) -> int:
	var p := s.split(":")
	var code := int(p[1])
	if p[0] == "p":
		var l := 0
		if DisplayServer.get_name() != "headless":
			l = DisplayServer.keyboard_get_label_from_physical(code as Key)
		return l if l != 0 else code
	return code

## Nom lisible d'une touche clavier sérialisée, selon la disposition réelle (Z en AZERTY, W en QWERTY).
static func key_name(s: String) -> String:
	if s == "":
		return ""
	var code := _label_code(s)
	match code:
		KEY_SPACE:
			return _t("Espace")
		KEY_SHIFT:
			return _t("Maj")
		KEY_CTRL:
			return "Ctrl"
		KEY_ALT:
			return "Alt"
		KEY_ESCAPE:
			return _t("Échap")
		KEY_TAB:
			return "Tab"
		KEY_ENTER, KEY_KP_ENTER:
			return _t("Entrée")
		KEY_BACKSPACE:
			return _t("Retour")
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
		KEY_PAGEUP:
			return _t("Page haut")
		KEY_PAGEDOWN:
			return _t("Page bas")
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return _t("Pavé") + " %d" % (code - KEY_KP_0)
	if code == KEY_KP_PERIOD:
		return _t("Pavé") + " ."
	# ponctuation : le signe lui-même (« ; ») au lieu de son nom anglais (« SEMICOLON »)
	if code > 32 and code < 127:
		return char(code).to_upper()
	return OS.get_keycode_string(code as Key).to_upper()

const PAD_BUTTONS := {0: "A", 1: "B", 2: "X", 3: "Y", 4: "Back", 6: "Start", 7: "Clic stick G", 8: "Clic stick D",
	9: "LB", 10: "RB", 16: "Palette 1", 17: "Palette 2", 18: "Palette 3", 19: "Palette 4", 11: "Croix haut", 12: "Croix bas", 13: "Croix gauche", 14: "Croix droite"}

static func _t(x: String) -> String:
	return String(TranslationServer.translate(x))

static func pad_name(s: String) -> String:
	if s == "":
		return ""
	var p := s.split(":")
	if p[0] == "b":
		return _t(str(PAD_BUTTONS.get(int(p[1]), "Bouton " + p[1])))
	if p[0] == "a":
		var ax := int(p[1])
		var sg := int(p[2]) if p.size() > 2 else 1
		match ax:
			JOY_AXIS_TRIGGER_LEFT:
				return "LT"
			JOY_AXIS_TRIGGER_RIGHT:
				return "RT"
			JOY_AXIS_LEFT_X:
				return _t("Stick G") + " " + ("→" if sg > 0 else "←")
			JOY_AXIS_LEFT_Y:
				return _t("Stick G") + " " + ("↓" if sg > 0 else "↑")
			JOY_AXIS_RIGHT_X:
				return _t("Stick D") + " " + ("→" if sg > 0 else "←")
			JOY_AXIS_RIGHT_Y:
				return _t("Stick D") + " " + ("↓" if sg > 0 else "↑")
		return _t("Axe") + " %d" % ax
	return ""

## Texte « Z / ↑ » : toutes les touches clavier d'une action (pour l'aide).
static func keys_text(action: String) -> String:
	var out: Array = []
	for s in keys_of(action):
		out.append(key_name(s))
	return " / ".join(out)

## Remplace les jetons {action} d'un texte par la touche réelle (Espace, E, Échap...).
## dev : "" = l'appareil utilisé en ce moment, "clavier" ou "manette" pour le forcer.
static func subst(text: String, dev := "") -> String:
	if not text.contains("{"):
		return text
	var out := text
	for a in ACTIONS:
		var tok := "{%s}" % a[0]
		if out.contains(tok):
			var k := first_name(a[0], dev)
			out = out.replace(tok, k if k != "" else "?")
	return out

## Première touche non fléchée (sinon la première), pour les textes et les cases d'aide.
static var pad_names := false   # vrai quand on joue à la manette (scripts/core/pad.gd) : les aides montrent ses boutons

static func first_name(action: String, dev := "") -> String:
	if dev == "manette" or (dev == "" and pad_names):
		var pn := pad_name(pad_of(action))
		if pn != "" or dev == "manette":
			return pn
	var ks := keys_of(action)
	for s in ks:
		if not key_name(s) in ["↑", "↓", "←", "→"]:
			return key_name(s)
	return key_name(ks[0]) if not ks.is_empty() else ""

static func label_of(action: String) -> String:
	for a in ACTIONS:
		if a[0] == action:
			return str(a[1])
	return action

# --- Écriture --------------------------------------------------------------------

## Remplace la touche clavier d'une case (0 ou 1). s == "" efface la case.
static func set_key(action: String, slot: int, s: String) -> void:
	var ks := keys_of(action)
	while ks.size() < 2:
		ks.append("")
	ks[slot] = s
	var out: Array = []
	for x in ks:
		if x != "" and not out.has(x):
			out.append(x)
	_apply(action, out, pad_of(action))
	save()

static func set_pad(action: String, s: String) -> void:
	_apply(action, keys_of(action), s)
	save()

static func _apply(action: String, keys: Array, pad: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	# on garde les autres commandes manette de l'action tant qu'on ne change pas la case manette
	var old_pad := pad_of(action)
	var keep: Array = []
	if pad == old_pad:
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				keep.append(e)
	InputMap.action_erase_events(action)
	for s in keys:
		var e := from_str(s)
		if e != null:
			InputMap.action_add_event(action, e)
	if not keep.is_empty():
		for e in keep:
			InputMap.action_add_event(action, e)
	elif pad != "":
		var pe := from_str(pad)
		if pe != null:
			InputMap.action_add_event(action, pe)
	_notify()

static func reset_action(action: String) -> void:
	if not _defaults.has(action):
		return
	InputMap.action_erase_events(action)
	for e in _defaults[action]:
		InputMap.action_add_event(action, (e as InputEvent).duplicate())
	save()
	_notify()

static func reset_all() -> void:
	for a in ACTIONS:
		if _defaults.has(a[0]):
			InputMap.action_erase_events(a[0])
			for e in _defaults[a[0]]:
				InputMap.action_add_event(a[0], (e as InputEvent).duplicate())
	if FileAccess.file_exists(CFG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG_PATH))
	_notify()

## Action qui utilise déjà cette commande (autre que `except`), "" si libre.
static func conflict(except: String, s: String) -> String:
	var key := _is_key(s)
	var lab := _label_code(s) if key else 0
	for a in ACTIONS:
		var id: String = a[0]
		if id == except or not InputMap.has_action(id):
			continue
		if key:
			for x in keys_of(id):
				if _label_code(x) == lab:
					return id
		else:
			var pd := pad_of(id)
			if pd == s:
				return id
			# un autre événement manette de la même action
			for e in InputMap.action_get_events(id):
				if (e is InputEventJoypadButton or e is InputEventJoypadMotion) and to_str(e) == s:
					return id
	return ""

## Retire une commande (clavier ou manette) à une action : sert à l'échange après un conflit.
static func strip(action: String, s: String) -> void:
	if _is_key(s):
		var lab := _label_code(s)
		var out: Array = []
		for x in keys_of(action):
			if _label_code(x) != lab:
				out.append(x)
		_apply(action, out, pad_of(action))
	else:
		var evs: Array = []
		for e in InputMap.action_get_events(action):
			if e is InputEventKey or to_str(e) != s:
				evs.append(e)
		InputMap.action_erase_events(action)
		for e in evs:
			InputMap.action_add_event(action, e)
		_notify()
	save()

## Vrai si l'action diffère de sa valeur par défaut.
static func is_modified(action: String) -> bool:
	return _sig(_events_of(action)) != _sig(_defaults.get(action, []))

static func _events_of(action: String) -> Array:
	return InputMap.action_get_events(action) if InputMap.has_action(action) else []

static func _sig(evs: Array) -> String:
	var l: Array = []
	for e in evs:
		l.append(to_str(e))
	l.sort()
	return ",".join(l)

# --- Sauvegarde ------------------------------------------------------------------

static func save() -> void:
	var c := ConfigFile.new()
	for a in ACTIONS:
		var id: String = a[0]
		if is_modified(id):
			var l: Array = []
			for e in _events_of(id):
				l.append(to_str(e))
			c.set_value("controls", id, l)
	if c.get_sections().is_empty():
		if FileAccess.file_exists(CFG_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG_PATH))
		return
	c.save(CFG_PATH)

static func load_and_apply() -> void:
	var c := ConfigFile.new()
	if c.load(CFG_PATH) != OK:
		return
	for a in ACTIONS:
		var id: String = a[0]
		if not c.has_section_key("controls", id):
			continue
		var l = c.get_value("controls", id)
		if not (l is Array) or not InputMap.has_action(id):
			continue
		InputMap.action_erase_events(id)
		for s in l:
			var e := from_str(str(s))
			if e != null:
				InputMap.action_add_event(id, e)

static func _notify() -> void:
	if not _ready_done:
		return
	var st = Engine.get_main_loop().root.get_node_or_null("Settings") if Engine.get_main_loop() is SceneTree else null
	if st != null and st.has_signal("changed"):
		st.emit_signal("changed", "keys")
