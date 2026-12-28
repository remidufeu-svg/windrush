extends RefCounted
## Entrées d'UN joueur en écran partagé : mêmes actions que l'InputMap (Settings._setup_inputs),
## mais lues seulement sur ses appareils. windsurfer.gd les lit par _in_str/_in_held/_in_tap
## (champ `inp`), comme les IA lisent leur pilote.
##   side : "zqsd" (J1, moitié gauche du clavier), "fleches" (J2, flèches + touches autour),
##          "" = pas de clavier. En solo rien de tout ça : flèches et ZQSD restent identiques.
##   pad  : numéro de manette (-1 = aucune), en plus du clavier.
## poll() une fois par image avant le tick du planchiste : calcule les appuis de l'image.

## Touches physiques (position QWERTY : W = Z en AZERTY, A = Q). Les actions absentes
## (pause, carte, debug...) restent globales et sont gérées par main.gd.
const KEYS := {
	"zqsd": {
		"border": [KEY_W], "deborder": [KEY_S], "gauche": [KEY_A], "droite": [KEY_D],
		"saut": [KEY_SPACE], "manoeuvre": [KEY_E], "pomper": [KEY_Q], "harnais": [KEY_F],
		"recommencer": [KEY_R], "vue": [KEY_C], "derriere": [KEY_V],
	},
	"fleches": {
		"border": [KEY_UP], "deborder": [KEY_DOWN], "gauche": [KEY_LEFT], "droite": [KEY_RIGHT],
		"saut": [KEY_CTRL, KEY_KP_0], "manoeuvre": [KEY_SHIFT, KEY_KP_1], "pomper": [KEY_ENTER, KEY_KP_2],
		"harnais": [KEY_SLASH, KEY_KP_3], "recommencer": [KEY_BACKSPACE, KEY_KP_PERIOD],
		"vue": [KEY_PERIOD, KEY_KP_5], "derriere": [KEY_COMMA, KEY_KP_4],
	},
}

const Pad := preload("res://scripts/core/pad.gd")

var side := ""
var keyboard := false
var pad := -1
var _held := {}      # action -> bool (image courante)
var _prev := {}      # action -> bool (image précédente)
var _actions: Array = []

func _init(p_side: String, p_pad: int) -> void:
	side = p_side
	keyboard = side != ""
	pad = p_pad
	for a in InputMap.get_actions():
		var s := String(a)
		if not s.begins_with("ui_"):
			_actions.append(s)

func label() -> String:
	var k: String = "ZQSD" if side == "zqsd" else (String(TranslationServer.translate("FLÈCHES")) if side == "fleches" else "")
	if pad >= 0:
		var m: String = String(TranslationServer.translate("MANETTE")) + " %d" % (pad + 1)
		return (k + " + " + m) if k != "" else m
	return k

## Vrai si ce joueur joue à la manette en ce moment (dernier appareil touché, clavier ou manette).
func pad_live() -> bool:
	return pad >= 0 and _pad_last

var _pad_last := false

func _watch_device() -> void:
	if pad < 0:
		return
	if not keyboard:
		_pad_last = true
		return
	for a in ["border", "deborder", "gauche", "droite", "saut", "manoeuvre"]:
		for k in KEYS.get(side, {}).get(a, []):
			if _key_down(int(k)):
				_pad_last = false
				return
		if Pad.strength(a, pad) > 0.3:
			_pad_last = true

func poll() -> void:
	_watch_device()
	_prev = _held
	_held = {}
	for a in _actions:
		_held[a] = strength(a) >= 0.5

## Ctrl et Maj de droite seulement (ceux de gauche sont du côté du joueur 1).
static func _key_down(k: int) -> bool:
	if k == KEY_CTRL or k == KEY_SHIFT:
		return Input.is_physical_key_pressed(k) and _right_mod(k)
	return Input.is_physical_key_pressed(k)

static var _mods := {}   # KEY_CTRL/KEY_SHIFT -> côté droit enfoncé (suivi par note_event)
static func _right_mod(k: int) -> bool:
	return bool(_mods.get(k, false))

## Appelé par split_screen pour chaque événement clavier : sait si Ctrl/Maj est celui de droite.
static func note_event(e: InputEvent) -> void:
	if e is InputEventKey:
		var k := e as InputEventKey
		if k.physical_keycode == KEY_CTRL or k.physical_keycode == KEY_SHIFT:
			if k.location == KEY_LOCATION_RIGHT:
				_mods[int(k.physical_keycode)] = k.pressed

func strength(a: String) -> float:
	if not InputMap.has_action(a):
		return 0.0
	var best := 0.0
	if keyboard:
		var ks: Array = KEYS.get(side, {}).get(a, [])
		for k in ks:
			if _key_down(int(k)):
				return 1.0
	if pad < 0:
		return best
	return maxf(best, Pad.strength(a, pad))

func held(a: String) -> bool:
	if _held.has(a):
		return bool(_held[a])
	return strength(a) >= 0.5

func tapped(a: String) -> bool:
	return bool(_held.get(a, false)) and not bool(_prev.get(a, false))

## Nom de la touche clavier de l'action pour ce joueur ("" si aucune).
func key_label(a: String) -> String:
	var ks: Array = KEYS.get(side, {}).get(a, [])
	if ks.is_empty():
		return ""
	var k := int(ks[0])
	if k == KEY_CTRL:
		return String(TranslationServer.translate("CTRL DROIT"))
	if k == KEY_SHIFT:
		return String(TranslationServer.translate("MAJ DROITE"))
	var lk := k
	if DisplayServer.get_name() != "headless":
		var l := DisplayServer.keyboard_get_keycode_from_physical(k)
		if l != KEY_NONE:
			lk = l
	return OS.get_keycode_string(lk).to_upper()
