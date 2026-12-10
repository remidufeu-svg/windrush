class_name CameraIntro
extends Node
## Intro caméra à l'arrivée en jeu : la baie vue de loin, en plongée de 3/4 (côte, phare,
## plan d'eau), un temps d'arrêt, puis un mouvement continu et légèrement courbe jusqu'à la
## position exacte de la caméra de jeu derrière le rider (raccord invisible).
##
## Branchement : CameraRig.play_intro() la lance ; CameraRig.follow() appelle pre() au début
## (rend à la caméra de jeu son propre champ de vision) et post() à la fin (mélange la vue
## aérienne avec la pose calculée par follow). Pendant l'intro, les commandes du joueur sont
## ignorées et le HUD est masqué puis revient en fondu ; une touche ou un bouton la saute
## (raccord rapide). Terminée, elle ne tourne plus.

const HOLD_S := 0.35       # vue de loin, immobile
const MOVE_S := 1.6        # descente jusqu'au rider
const SKIP_S := 0.25       # raccord rapide quand on saute l'intro
const HUD_FADE_S := 0.45
const START_FOV := 55.0
const BAY := Vector3(60.0, 0.0, -380.0)

var active := false
var _cam: Camera3D
var _t := 0.0
var _hold := HOLD_S
var _dur := MOVE_S
var _curve := 1.0
var _started := false
var _from_pos := Vector3.ZERO
var _from_rot := Quaternion.IDENTITY
var _from_fov := START_FOV
var _bend := Vector3.ZERO
var _game_fov := 50.0
var _hud: CanvasItem = null
var _hud_tw: Tween = null
var _idle := 0.0          # temps sans follow() (caméra de jeu inactive)

func _ready() -> void:
	# avant main._process : les commandes sont relâchées avant que le joueur ne les lise
	process_priority = -100
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)

## Lance l'intro ; la pose de départ est calculée à la première image de follow().
func play(cam: Camera3D, hud: CanvasItem) -> void:
	_cam = cam
	_hud = hud
	active = true
	_started = false
	_t = 0.0
	_hold = HOLD_S
	_dur = MOVE_S
	_curve = 1.0
	_idle = 0.0
	if _hud_tw != null and _hud_tw.is_valid():
		_hud_tw.kill()
	if _hud != null:
		_hud.modulate.a = 0.0
	set_process(true)
	set_process_input(true)

## Début de follow() : la caméra de jeu repart de son propre champ de vision, pas de celui
## de l'intro.
func pre(cam: Camera3D) -> void:
	if _started:
		cam.fov = _game_fov

## Fin de follow() : la caméra porte la pose de jeu ; on la mélange avec la vue aérienne.
func post(cam: Camera3D, dt: float) -> void:
	_idle = 0.0
	var to_pos := cam.global_position
	var to_rot := cam.global_transform.basis.get_rotation_quaternion()
	_game_fov = cam.fov
	if not _started:
		_begin(cam, to_pos, to_rot)
	_t += dt
	var k := 0.0
	if _t > _hold:
		k = clampf((_t - _hold) / _dur, 0.0, 1.0)
	# ease-in-out doux (smootherstep)
	var e := k * k * k * (k * (k * 6.0 - 15.0) + 10.0)
	if k >= 1.0:
		_finish()
		return
	# trajectoire courbe : Bézier quadratique avec un point de contrôle décalé sur le côté
	var mid := _from_pos.lerp(to_pos, 0.5) + _bend * _curve
	var p := _from_pos.lerp(mid, e).lerp(mid.lerp(to_pos, e), e)
	var q := _from_rot.slerp(to_rot, e)
	cam.global_transform = Transform3D(Basis(q), p)
	cam.fov = lerpf(_from_fov, _game_fov, e)

func _begin(cam: Camera3D, to_pos: Vector3, to_rot: Quaternion) -> void:
	_started = true
	var player := cam.get("player") as Node3D
	var pp := player.global_position if player != null else to_pos
	# axe de la vue de jeu (derrière le rider), à plat
	var back := to_pos - pp
	back.y = 0.0
	if back.length() < 0.1:
		back = Vector3(0, 0, 1)
	back = back.normalized()
	var side := Vector3(back.z, 0.0, -back.x)
	# point visé : entre le rider et le phare (ou le centre de la baie), pour voir côte et plan d'eau
	var lh := BAY
	var lh2 = UITheme.class_const("Terrain", "LIGHTHOUSE", null)
	if lh2 is Vector2:
		lh = Vector3(lh2.x, 0.0, lh2.y)
	var look := pp.lerp(lh, 0.3)
	# haut et loin derrière, décalé de 3/4 : ~300 m du rider
	_from_pos = pp + back * 220.0 + side * 90.0 + Vector3(0.0, 175.0, 0.0)
	var xf := Transform3D(Basis.IDENTITY, _from_pos).looking_at(look, Vector3.UP)
	_from_rot = xf.basis.get_rotation_quaternion()
	_from_fov = START_FOV
	_bend = side * 70.0 + Vector3(0.0, 25.0, 0.0)

## Saut de l'intro : raccord rapide depuis la pose actuelle.
func skip() -> void:
	if not active or _cam == null:
		return
	if not _started:
		_finish()
		return
	_from_pos = _cam.global_position
	_from_rot = _cam.global_transform.basis.get_rotation_quaternion()
	_from_fov = _cam.fov
	_t = 0.0
	_hold = 0.0
	_dur = SKIP_S
	_curve = 0.0

func _finish() -> void:
	active = false
	_started = false
	set_process(false)
	set_process_input(false)
	if _cam != null:
		_cam.fov = _game_fov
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
