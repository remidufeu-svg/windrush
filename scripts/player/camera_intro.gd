class_name CameraIntro
extends Node
## Intro caméra à l'arrivée en jeu : on part un peu plus loin du rider et on se rapproche
## doucement de lui, en fondu depuis le noir. La caméra garde exactement l'orientation et le
## champ de vision de la caméra de jeu ; elle recule seulement le long de son axe de visée
## (P - avant * d), d passant de START_DIST à 0 avec une décélération douce à l'arrivée.
##
## Branchement : CameraRig.play_intro() la lance ; CameraRig.follow() appelle pre() au début et
## post() à la fin. Pendant l'intro, les commandes du joueur sont ignorées et le HUD est masqué
## puis revient en fondu ; une touche ou un bouton la saute (raccord rapide). Terminée, elle ne
## tourne plus.

const START_DIST := 14.0   # m de recul au départ, sur l'axe de visée
const MOVE_S := 2.0        # rapprochement jusqu'à la caméra de jeu
const SKIP_S := 0.25       # raccord rapide quand on saute l'intro
const FADE_S := 0.8        # fondu depuis le noir, en même temps que le rapprochement
const HUD_FADE_S := 0.45

var active := false
var _t := 0.0
var _dur := MOVE_S
var _d0 := START_DIST
var _d := START_DIST
var _started := false
var _hud: CanvasItem = null
var _hud_tw: Tween = null
var _idle := 0.0          # temps sans follow() (caméra de jeu inactive)

func _ready() -> void:
	# avant main._process : les commandes sont relâchées avant que le joueur ne les lise
	process_priority = -100
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)

## Lance l'intro ; le fondu démarre avec la première image de follow().
func play(_cam: Camera3D, hud: CanvasItem) -> void:
	_hud = hud
	active = true
	_started = false
	_t = 0.0
	_dur = MOVE_S
	_d0 = START_DIST
	_d = START_DIST
	_idle = 0.0
	if _hud_tw != null and _hud_tw.is_valid():
		_hud_tw.kill()
	if _hud != null:
		_hud.modulate.a = 0.0
	set_process(true)
	set_process_input(true)

## Début de follow() : rien à faire, l'intro ne touche ni à l'orientation ni au champ de vision.
func pre(_cam: Camera3D) -> void:
	pass

## Fin de follow() : la caméra porte la pose de jeu ; on la recule le long de son axe de visée.
func post(cam: Camera3D, dt: float) -> void:
	_idle = 0.0
	if not _started:
		_started = true
		_fade_from_black()
	_t += dt
	var k := clampf(_t / _dur, 0.0, 1.0)
	if k >= 1.0:
		_finish()
		return
	# ease-out doux : décélération jusqu'à l'arrivée
	var e := 1.0 - pow(1.0 - k, 3.0)
	_d = _d0 * (1.0 - e)
	var fwd := -cam.global_transform.basis.z
	cam.global_position -= fwd * _d

## Fondu doux depuis le noir, toujours joué à l'arrivée.
func _fade_from_black() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 19
	add_child(layer)
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(r)
	r.position = Vector2.ZERO
	r.size = get_viewport().get_visible_rect().size
	var tw := r.create_tween()
	tw.tween_property(r, "color:a", 0.0, FADE_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(layer.queue_free)

## Saut de l'intro : raccord rapide depuis le recul actuel.
func skip() -> void:
	if not active:
		return
	if not _started:
		_finish()
		return
	_d0 = _d
	_t = 0.0
	_dur = SKIP_S

func _finish() -> void:
	active = false
	_started = false
	set_process(false)
	set_process_input(false)
	if _hud != null and is_instance_valid(_hud):
		_hud_tw = _hud.create_tween()
		_hud_tw.tween_property(_hud, "modulate:a", 1.0, HUD_FADE_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _process(dt: float) -> void:
	# sécurité : si la caméra de jeu ne tourne plus (menu, photo, réglages), on arrête
	_idle += dt
	if _idle > 0.5:
		_finish()
		return
	# commandes du joueur ignorées pendant l'intro
	preload("res://scripts/core/pad.gd").mute(80)
	for act in InputMap.get_actions():
		if not str(act).begins_with("ui_") and Input.is_action_pressed(act):
			Input.action_release(act)

func _input(e: InputEvent) -> void:
	var press: bool = (e is InputEventKey and e.pressed and not e.echo) \
		or (e is InputEventJoypadButton and e.pressed) \
		or (e is InputEventMouseButton and e.pressed)
	if press:
		skip()
		get_viewport().set_input_as_handled()
