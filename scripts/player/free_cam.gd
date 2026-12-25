extends Control
## Caméra libre de debug (remi 25 déc.) : Ctrl+T ou F7 en jeu, bouton dans F3 et dans Réglages > Debug.
## On vole partout sur la map, sans la limite de 250 m autour du planchiste du mode photo, à travers le
## décor et sous l'eau. Le jeu est en pause à l'ouverture ; P le relance (le planchiste ne reçoit alors
## aucune commande) sans quitter la caméra. F3 reste utilisable pendant le vol.
## Inactif, ce script ne coûte rien. Script sans class_name : preload dans main.gd.

signal closed

const LOOK_SENS := 0.0022     # rad par pixel de souris, à la sensibilité par défaut (0,2)
const PAD_LOOK := 2.0         # rad/s au stick droit
const SPEED_MIN := 1.0        # m/s
const SPEED_MAX := 400.0
const FAST := 4.0             # Maj
const FOV := 65.0
const MARGIN := 1500.0        # m autour de la map
const Y_MIN := -40.0          # au-dessus du fond bleu de camera_rig (-45 m)
const Y_MAX := 1500.0

## Entrées neutres du planchiste pendant le vol (même interface que split_input.gd).
class NoInput extends RefCounted:
	var pad := -1
	func strength(_a: String) -> float:
		return 0.0
	func held(_a: String) -> bool:
		return false
	func tapped(_a: String) -> bool:
		return false

var active := false
var main: Node
var camera: Camera3D
var speed := 20.0             # gardée d'une ouverture à l'autre
var _pos := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _panel_on := true
var _ran := false             # le jeu a tourné pendant le vol : la caméra du jeu est à recaler
var _saved := {}
var _hidden_layers: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_unhandled_input(false)


# --- Entrée / sortie ----------------------------------------------------------

func open() -> void:
	if active:
		return
	active = true
	_ran = false
	_saved = {"xform": camera.global_transform, "fov": camera.fov, "h_offset": camera.h_offset,
			"orbit": camera.get("orbit"), "mouse": Input.mouse_mode, "inp": main.player.inp}
	main.player.inp = NoInput.new()
	_pos = camera.global_position
	var e := camera.global_transform.basis.get_euler()
	_pitch = clampf(e.x, -1.5, 1.5)
	_yaw = e.y
	_hide_overlays(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	visible = true
	set_process(true)
	set_process_unhandled_input(true)
	_apply()


func close() -> void:
	if not active:
		return
	if main.debug_menu.visible:
		main.debug_menu.toggle()
	active = false
	visible = false
	set_process(false)
	set_process_unhandled_input(false)
	main.player.inp = _saved["inp"]
	_hide_overlays(false)
	camera.fov = _saved["fov"]
	camera.h_offset = _saved["h_offset"]
	camera.global_transform = _saved["xform"]
	if _ran:
		camera.call("reset")   # le planchiste a bougé : la vue du jeu repart derrière lui
	else:
		camera.set("orbit", _saved["orbit"])
	camera.call("_update_underwater", camera.global_position)
	camera._uw_floor.visible = true
	main.hud.visible = Settings.q.get("dbg_hud", true)
	Input.mouse_mode = _saved["mouse"]
	closed.emit()


## Masque les calques 2D du jeu, sauf : post-traitement, menus (F3 doit rester accessible),
## voile sous-marin de la caméra, et le calque de ce mode.
func _hide_overlays(on: bool) -> void:
	if on:
		var keep: Array = [get_parent(), main.post.get_parent(), main.debug_menu.get_parent()]
		for n in main.find_children("*", "CanvasLayer", true, false):
			if n.visible and not keep.has(n) and not camera.is_ancestor_of(n):
				n.visible = false
				_hidden_layers.append(n)
	else:
		for n in _hidden_layers:
			if is_instance_valid(n):
				n.visible = true
		_hidden_layers.clear()


# --- Entrées --------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if e.is_action_pressed("debug"):
		main.debug_menu.toggle()
		return
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var k := LOOK_SENS * float(UITheme.sget("mouse_sens", 0.2)) / 0.2
			_yaw -= e.relative.x * k
			_pitch = clampf(_pitch - e.relative.y * k, -1.5, 1.5)
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_set_speed(1.2)
			MOUSE_BUTTON_WHEEL_DOWN:
				_set_speed(1.0 / 1.2)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE:
				close()
			KEY_P:
				_toggle_run()
			KEY_R:
				_to_player()
			KEY_H:
				_panel_on = not _panel_on
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B, JOY_BUTTON_START:
				close()
			JOY_BUTTON_X:
				_toggle_run()
			JOY_BUTTON_A:
				_to_player()
			JOY_BUTTON_Y:
				_panel_on = not _panel_on
			JOY_BUTTON_RIGHT_SHOULDER:
				_set_speed(1.5)
			JOY_BUTTON_LEFT_SHOULDER:
				_set_speed(1.0 / 1.5)


func _set_speed(k: float) -> void:
	speed = clampf(speed * k, SPEED_MIN, SPEED_MAX)


func _toggle_run() -> void:
	main.paused = not main.paused
	_ran = _ran or not main.paused


## Retour derrière le planchiste, tourné vers lui.
func _to_player() -> void:
	var pl: Node3D = main.player
	_yaw = pl.global_rotation.y
	_pitch = -0.25
	_pos = pl.global_position + Vector3(sin(_yaw), 0.0, cos(_yaw)) * 9.0 + Vector3(0.0, 3.5, 0.0)


# --- Boucle ---------------------------------------------------------------------

func _process(delta: float) -> void:
	# temps réel : ni le ralenti d'une chute ni un hoquet ne changent la vitesse de vol
	_move(minf(delta / maxf(Engine.time_scale, 0.05), 0.1))
	_apply()
	queue_redraw()


func _move(dt: float) -> void:
	_yaw -= _axis(JOY_AXIS_RIGHT_X) * PAD_LOOK * dt
	_pitch = clampf(_pitch - _axis(JOY_AXIS_RIGHT_Y) * PAD_LOOK * dt, -1.5, 1.5)
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	var fwd := _key_on(KEY_W) - _key_on(KEY_S) - _axis(JOY_AXIS_LEFT_Y)
	var side := _key_on(KEY_D) - _key_on(KEY_A) + _axis(JOY_AXIS_LEFT_X)
	var up := maxf(_key_on(KEY_E), _key_on(KEY_SPACE)) - maxf(_key_on(KEY_Q), _key_on(KEY_CTRL)) \
			+ _axis(JOY_AXIS_TRIGGER_RIGHT) - _axis(JOY_AXIS_TRIGGER_LEFT)
	# on avance dans la direction du regard, monter / descendre reste vertical
	var mv := (-b.z * fwd + b.x * side + Vector3.UP * up).limit_length(1.0)
	_pos += mv * speed * (FAST if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0) * dt
	var r: Rect2 = (main.map_rect as Rect2).grow(MARGIN)
	_pos = _pos.clamp(Vector3(r.position.x, Y_MIN, r.position.y), Vector3(r.end.x, Y_MAX, r.end.y))


func _key_on(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0


func _axis(a: JoyAxis) -> float:
	var v := Input.get_joy_axis(0, a)
	return 0.0 if absf(v) < 0.15 else (v - signf(v) * 0.15) / 0.85


func _apply() -> void:
	camera.global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0.0)), _pos)
	camera.fov = FOV
	camera.h_offset = 0.0
	camera.call("_update_underwater", _pos)
	# de haut, le fond bleu dépasse du bord de la mer et dessine une barre noire à l'horizon
	camera._uw_floor.visible = _pos.y < 20.0
	if camera.streaks != null:
		camera.streaks.emitting = false
	if main.player.rider != null:
		main.player.rider.hide_head = false   # ouverte depuis la vue POV
	# main._process est passé avant : on retire ce qui est lié à la vue du planchiste
	main.hud.visible = false
	for u in ["speed01", "gopro", "flash", "death"]:
		main.post_mat.set_shader_parameter(u, 0.0)


# --- Panneau --------------------------------------------------------------------

func _key(k: Key) -> String:
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(k))


func _draw() -> void:
	if not _panel_on:
		return
	var s := UITheme.ui_scale(self)
	var pad := 18.0 * s
	var row := 24.0 * s
	var dist := roundi(_pos.distance_to(main.player.global_position))
	var place := tr("Hors de la map   Planchiste : %d m") % dist
	if (main.map_rect as Rect2).has_point(Vector2(_pos.x, _pos.z)):
		place = tr("Sol : %.1f m   Planchiste : %d m") % [main.terrain.height_fast(_pos.x, _pos.z), dist]
	var info: Array = [
		tr("Jeu en pause") if main.paused else tr("Jeu en marche"),
		"X %d   Y %.1f   Z %d" % [roundi(_pos.x), _pos.y, roundi(_pos.z)],
		place,
		tr("Vitesse : %d m/s   FPS : %d") % [roundi(speed), int(Engine.get_frames_per_second())],
	]
	var hints: Array = [
		tr("%s%s%s%s  voler   %s / %s  descendre / monter") % [_key(KEY_W), _key(KEY_A), _key(KEY_S), _key(KEY_D), _key(KEY_Q), _key(KEY_E)],
		tr("Souris  regarder   Molette  vitesse   Maj  x4"),
		tr("%s  pause / marche   %s  revenir au planchiste") % [_key(KEY_P), _key(KEY_R)],
		tr("F3  debug   %s  masquer   Échap  quitter") % _key(KEY_H),
	]
	var w := 420.0 * s
	var h := pad * 2.0 + 34.0 * s + row * (info.size() + hints.size()) + 10.0 * s
	var o := Vector2(40.0 * s, get_viewport_rect().size.y - h - 40.0 * s)
	draw_rect(Rect2(o, Vector2(w, h)), UITheme.NIGHT)
	var x := o.x + pad
	var y := o.y + pad + 22.0 * s
	draw_string(UITheme.font_title(), Vector2(x, y), tr("CAMÉRA LIBRE"), HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, roundi(28 * s), UITheme.TEXT)
	y += 34.0 * s
	for t in info:
		draw_string(UITheme.font(), Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, roundi(20 * s), UITheme.TEXT)
		y += row
	y += 10.0 * s
	for t in hints:
		draw_string(UITheme.font(), Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, roundi(17 * s), UITheme.TEXT_DIM)
		y += row
