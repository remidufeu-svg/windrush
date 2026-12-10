class_name PhotoMode
extends Control
## Mode photo : le jeu est figé (même pause que le menu), la caméra devient libre et l'on règle
## focale, mise au point, ouverture (flou de profondeur), exposition, roulis et étalonnage avant
## d'enregistrer un PNG. Inactif, il ne coûte rien : ni _process, ni entrées, ni dessin.
##
## Clavier/souris : ZQSD (WASD) déplacer, A/E (Q/E) ou Ctrl/Espace descendre/monter, Maj rapide,
## souris regarder, molette focale, flèches haut/bas choisir un réglage, gauche/droite le changer,
## F mise au point auto sur le planchiste, Entrée ou clic gauche photo, H masquer le panneau,
## Retour arrière remettre à zéro, P ou Échap quitter.
## Manette : stick gauche déplacer, stick droit regarder, gâchettes descendre/monter, LB/RB focale,
## croix choisir/changer, A photo, X mise au point auto, Y masquer le panneau, B quitter.

signal closed

const MAX_RANGE := 250.0      # distance maxi au planchiste (m)
const MAX_HEIGHT := 150.0
const SPEED := 6.0            # m/s, x4 avec Maj
const LOOK_SENS := 0.0022     # rad par pixel de souris (à 50 mm)
const PAD_LOOK := 2.0         # rad/s au stick droit
const COC_MM := 0.03          # cercle de confusion plein format
const SENSOR_H_MM := 24.0
const F_STOPS := [1.4, 2.0, 2.8, 4.0, 5.6, 8.0, 11.0, 16.0, 22.0]

## Réglages affichés dans le panneau, dans l'ordre.
const ROWS := ["focal", "focus", "aperture", "exposure", "roll", "saturation", "contrast", "vignette", "grid"]
const LABELS := {
	"focal": "Focale",
	"focus": "Mise au point",
	"aperture": "Ouverture",
	"exposure": "Exposition",
	"roll": "Roulis",
	"saturation": "Saturation",
	"contrast": "Contraste",
	"vignette": "Vignettage",
	"grid": "Grille des tiers",
}
const DEFAULTS := {
	"focal": 35.0, "focus": 8.0, "focus_auto": true, "aperture": 2, "exposure": 0.0,
	"roll": 0.0, "saturation": 1.0, "contrast": 1.0, "vignette": true, "grid": false,
}

var active := false
var main: Node
var camera: Camera3D
var _v := {}                   # valeurs courantes des réglages
var _sel := 0
var _yaw := 0.0
var _pitch := 0.0
var _pos := Vector3.ZERO
var _attr: CameraAttributesPractical
var _panel_on := true
var _capturing := false
var _flash := 0.0
var _toast := ""
var _toast_t := 0.0
var _rep := {"v": 0, "h": 0}   # répétition des touches maintenues (sélection, valeur)
var _rep_t := {"v": 0.0, "h": 0.0}
var _acc := {"v": 0.0, "h": 0.0}
var _focus_m := 8.0            # distance de mise au point effective (auto ou manuelle)

# état du jeu sauvegardé à l'entrée, rendu à la sortie
var _saved := {}
var _hidden_layers: Array = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	# la pause du jeu ne doit pas bloquer la caméra libre
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_unhandled_input(false)
	_v = DEFAULTS.duplicate()

## Ajoute l'action « photo » (P, clic du stick gauche) si elle n'existe pas encore.
static func ensure_action() -> void:
	if InputMap.has_action("photo"):
		return
	InputMap.add_action("photo", 0.2)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_P
	InputMap.action_add_event("photo", k)
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_LEFT_STICK
	InputMap.action_add_event("photo", b)

# --- Entrée / sortie ----------------------------------------------------------

func open() -> void:
	if active or camera == null:
		return
	active = true
	var hud: Control = main.get("hud")
	var post_mat: ShaderMaterial = main.get("post_mat")
	_saved = {
		"fov": camera.fov,
		"xform": camera.global_transform,
		"attributes": camera.attributes,
		"orbit": camera.get("orbit"),
		"mouse": Input.mouse_mode,
		"hud": hud.visible if hud else false,
		"dof_q": RenderingServer.DOF_BLUR_QUALITY_MEDIUM,
		"contrast": post_mat.get_shader_parameter("contrast") if post_mat else 1.07,
		"saturation": post_mat.get_shader_parameter("saturation") if post_mat else 1.04,
		"vignette_on": post_mat.get_shader_parameter("vignette_on") if post_mat else 1.0,
	}
	if _saved["contrast"] == null:
		_saved["contrast"] = 1.07
	if _saved["saturation"] == null:
		_saved["saturation"] = 1.04
	if _saved["vignette_on"] == null:
		_saved["vignette_on"] = 1.0
	if hud:
		hud.visible = false
	_hide_overlays(true)
	# la caméra part d'où elle est
	_pos = camera.global_position
	var f := -camera.global_transform.basis.z
	_yaw = atan2(-f.x, -f.z)
	_pitch = asin(clampf(f.y, -1.0, 1.0))
	_v["focal"] = clampf(_fov_to_mm(camera.fov), 12.0, 200.0)
	_v["roll"] = 0.0
	_v["focus_auto"] = true
	_v["vignette"] = float(_saved["vignette_on"]) > 0.5
	# flou de profondeur : réglages de qualité réservés au mode photo
	_attr = CameraAttributesPractical.new()
	camera.attributes = _attr
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, false)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_panel_on = true
	_sel = 0
	_flash = 0.0
	_toast = ""
	visible = true
	set_process(true)
	set_process_unhandled_input(true)
	_apply()
	queue_redraw()

func close() -> void:
	if not active or _capturing:
		return
	active = false
	set_process(false)
	set_process_unhandled_input(false)
	visible = false
	camera.attributes = _saved["attributes"]
	camera.fov = _saved["fov"]
	camera.global_transform = _saved["xform"]
	if _saved["orbit"] != null:
		camera.set("orbit", _saved["orbit"])
	var q := int(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_bokeh_quality", 1))
	var jit := bool(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_use_jitter", false))
	RenderingServer.camera_attributes_set_dof_blur_quality(q, jit)
	var sh := int(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_bokeh_shape", 1))
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(sh)
	_attr = null
	var post_mat: ShaderMaterial = main.get("post_mat")
	if post_mat:
		post_mat.set_shader_parameter("contrast", _saved["contrast"])
		post_mat.set_shader_parameter("saturation", _saved["saturation"])
		post_mat.set_shader_parameter("vignette_on", _saved["vignette_on"])
		# on rend l'effet d'arrêt sur image si le jeu reste en pause (retour au menu pause)
		post_mat.set_shader_parameter("freeze", 1.0 if main.get("_sim_frozen") else 0.0)
	_hide_overlays(false)
	var hud: Control = main.get("hud")
	if hud:
		hud.visible = _saved["hud"]
	Input.mouse_mode = _saved["mouse"]
	closed.emit()

## Masque toute l'interface du jeu (HUD, disciplines, menus, fondus) : tous les calques 2D
## du jeu sauf le post-traitement et celui du mode photo. Les particules et la simulation sont
## figées par la pause de main.gd.
func _hide_overlays(on: bool) -> void:
	if on:
		_hidden_layers.clear()
		var post: Node = main.get("post")
		var post_layer: Node = post.get_parent() if post else null
		for n in main.find_children("*", "CanvasLayer", true, false):
			if n == get_parent() or n == post_layer or not n.visible:
				continue
			n.visible = false
			_hidden_layers.append(n)
	else:
		for n in _hidden_layers:
			if is_instance_valid(n):
				n.visible = true
		_hidden_layers.clear()

# --- Entrées --------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not active:
		return
	get_viewport().set_input_as_handled()
	if _capturing:
		return
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var k := LOOK_SENS * clampf(50.0 / float(_v["focal"]), 0.08, 2.0) * (float(UITheme.sget("mouse_sens", 0.2)) / 0.2)
			_yaw -= e.relative.x * k
			_pitch = clampf(_pitch - e.relative.y * k, -1.5, 1.5)
		return
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				take_photo()
			MOUSE_BUTTON_WHEEL_UP:
				_change("focal", 1, 2)
			MOUSE_BUTTON_WHEEL_DOWN:
				_change("focal", -1, 2)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE, KEY_P:
				close()
			KEY_ENTER, KEY_KP_ENTER:
				take_photo()
			KEY_H:
				_panel_on = not _panel_on
			KEY_F:
				_v["focus_auto"] = true
				_toast_msg("Mise au point auto sur le planchiste")
			KEY_BACKSPACE:
				_reset()
		return
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B, JOY_BUTTON_START, JOY_BUTTON_LEFT_STICK:
				close()
			JOY_BUTTON_A:
				take_photo()
			JOY_BUTTON_Y:
				_panel_on = not _panel_on
			JOY_BUTTON_X:
				_v["focus_auto"] = true
				_toast_msg("Mise au point auto sur le planchiste")
			JOY_BUTTON_BACK:
				_reset()

func _reset() -> void:
	var keep_vig: bool = float(_saved.get("vignette_on", 1.0)) > 0.5
	_v = DEFAULTS.duplicate()
	_v["vignette"] = keep_vig
	_toast_msg("Réglages remis à zéro")

# --- Boucle ---------------------------------------------------------------------

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if not _capturing:
		_move(dt)
		_repeat_keys(dt)
	_apply()
	_flash = maxf(_flash - dt * 3.0, 0.0)
	if _toast_t > 0.0:
		_toast_t -= dt
	queue_redraw()

func _move(dt: float) -> void:
	var dz := 0.0
	var dx := 0.0
	var dy := 0.0
	if Input.is_physical_key_pressed(KEY_W): dz += 1.0
	if Input.is_physical_key_pressed(KEY_S): dz -= 1.0
	if Input.is_physical_key_pressed(KEY_D): dx += 1.0
	if Input.is_physical_key_pressed(KEY_A): dx -= 1.0
	if Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE): dy += 1.0
	if Input.is_physical_key_pressed(KEY_Q) or Input.is_physical_key_pressed(KEY_CTRL): dy -= 1.0
	# manette (zone morte 0,15)
	var lx := _dead(Input.get_joy_axis(0, JOY_AXIS_LEFT_X))
	var ly := _dead(Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	var rx := _dead(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X))
	var ry := _dead(Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	dx += lx
	dz -= ly
	dy += _dead(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)) - _dead(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
	var zoom_k := clampf(50.0 / float(_v["focal"]), 0.08, 2.0)
	_yaw -= rx * PAD_LOOK * zoom_k * dt
	_pitch = clampf(_pitch - ry * PAD_LOOK * zoom_k * dt, -1.5, 1.5)
	if Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER):
		_v["focal"] = clampf(float(_v["focal"]) * (1.0 + 0.9 * dt), 12.0, 200.0)
	if Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER):
		_v["focal"] = clampf(float(_v["focal"]) / (1.0 + 0.9 * dt), 12.0, 200.0)
	var sp := SPEED * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var mv := fwd * dz + right * dx
	if mv.length() > 1.0:
		mv = mv.normalized()
	_pos += (mv + Vector3(0.0, dy, 0.0)) * sp * dt
	# reste près du planchiste, au-dessus de l'eau
	var player: Node3D = main.get("player")
	if player:
		var c := player.global_position
		var off := _pos - c
		if off.length() > MAX_RANGE:
			_pos = c + off.normalized() * MAX_RANGE
	var waves = main.get("waves")
	var wh := 0.0
	if waves:
		wh = waves.sample(_pos.x, _pos.z, main.get("time_s")).x
	_pos.y = clampf(_pos.y, wh + 0.2, MAX_HEIGHT)

func _dead(a: float) -> float:
	return 0.0 if absf(a) < 0.15 else (a - signf(a) * 0.15) / 0.85

## Flèches / croix : un cran à l'appui, puis répétition tant que la touche est tenue.
func _repeat_keys(dt: float) -> void:
	var v := 0
	if Input.is_physical_key_pressed(KEY_UP) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_UP): v -= 1
	if Input.is_physical_key_pressed(KEY_DOWN) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_DOWN): v += 1
	var h := 0
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_LEFT): h -= 1
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT): h += 1
	if _tick_repeat("v", v, dt, 0.35, 0.12):
		_sel = posmod(_sel + v, ROWS.size())
	if _tick_repeat("h", h, dt, 0.3, 0.045):
		var held: float = _rep_t["h"]
		_change(ROWS[_sel], h, 1 if held < 1.2 else 3)

func _tick_repeat(k: String, d: int, dt: float, first: float, every: float) -> bool:
	if d == 0:
		_rep[k] = 0
		_rep_t[k] = 0.0
		_acc[k] = 0.0
		return false
	if _rep[k] != d:
		_rep[k] = d
		_rep_t[k] = 0.0
		_acc[k] = every - first
		return true
	_rep_t[k] += dt
	_acc[k] += dt
	if _acc[k] >= every:
		_acc[k] -= every
		return true
	return false

func _change(id: String, d: int, mult: int = 1) -> void:
	match id:
		"focal":
			_v["focal"] = clampf(float(_v["focal"]) * pow(1.04, d * mult), 12.0, 200.0)
		"focus":
			if _v["focus_auto"]:
				_v["focus"] = _focus_m
				_v["focus_auto"] = false
			_v["focus"] = clampf(float(_v["focus"]) * pow(1.05, d * mult), 0.3, 500.0)
		"aperture":
			# un cran de plus que la liste : « sans flou »
			_v["aperture"] = clampi(int(_v["aperture"]) + d, 0, F_STOPS.size())
		"exposure":
			_v["exposure"] = clampf(snappedf(float(_v["exposure"]) + 0.1 * d * mult, 0.1), -3.0, 3.0)
		"roll":
			_v["roll"] = clampf(float(_v["roll"]) + 1.0 * d * mult, -45.0, 45.0)
		"saturation":
			_v["saturation"] = clampf(snappedf(float(_v["saturation"]) + 0.05 * d * mult, 0.05), 0.0, 2.0)
		"contrast":
			_v["contrast"] = clampf(snappedf(float(_v["contrast"]) + 0.05 * d * mult, 0.05), 0.5, 1.6)
		"vignette", "grid":
			_v[id] = not _v[id]

# --- Application à la caméra et au post-traitement -----------------------------

func _apply() -> void:
	var basis := Basis.from_euler(Vector3(_pitch, _yaw, 0.0), EULER_ORDER_YXZ)
	basis = basis * Basis(Vector3.FORWARD, deg_to_rad(float(_v["roll"])))
	camera.global_transform = Transform3D(basis, _pos)
	var fmm: float = _v["focal"]
	camera.fov = _mm_to_fov(fmm)
	# mise au point : auto = profondeur de la tête du planchiste dans l'axe de visée
	if _v["focus_auto"]:
		var player = main.get("player")
		var tgt: Vector3 = player.global_position + Vector3(0, 1.4, 0)
		var rider = player.get("rider")
		if rider and rider.visible and rider.has_method("head_global"):
			tgt = rider.head_global()
		_focus_m = clampf((tgt - _pos).dot(-basis.z), 0.3, 500.0)
	else:
		_focus_m = _v["focus"]
	_apply_dof(fmm, _focus_m)
	_attr.exposure_multiplier = pow(2.0, float(_v["exposure"]))
	var post_mat: ShaderMaterial = main.get("post_mat")
	if post_mat:
		post_mat.set_shader_parameter("contrast", float(_saved["contrast"]) * float(_v["contrast"]))
		post_mat.set_shader_parameter("saturation", float(_saved["saturation"]) * float(_v["saturation"]))
		post_mat.set_shader_parameter("vignette_on", 1.0 if _v["vignette"] else 0.0)
		# pas d'effets de vitesse ni d'objectif embarqué sur une image figée
		post_mat.set_shader_parameter("speed01", 0.0)
		post_mat.set_shader_parameter("gopro", 0.0)
		# rendu du jeu, pas celui de la pause (arrêt sur image désaturé, cadre sombre)
		post_mat.set_shader_parameter("freeze", 0.0)
		post_mat.set_shader_parameter("death", 0.0)
		post_mat.set_shader_parameter("flash", 0.0)

## Profondeur de champ d'un vrai objectif (hyperfocale), traduite en flou proche / lointain.
func _apply_dof(fmm: float, d_m: float) -> void:
	var ai: int = _v["aperture"]
	if ai >= F_STOPS.size():
		_attr.dof_blur_far_enabled = false
		_attr.dof_blur_near_enabled = false
		return
	var n: float = F_STOPS[ai]
	var d := d_m * 1000.0
	var hyp := fmm * fmm / (n * COC_MM) + fmm
	var near := d * (hyp - fmm) / (hyp + d - 2.0 * fmm) / 1000.0
	_attr.dof_blur_near_enabled = near > 0.05
	_attr.dof_blur_near_distance = near
	_attr.dof_blur_near_transition = clampf((d_m - near) * 1.2, 0.05, near)
	if d < hyp:
		var far := d * (hyp - fmm) / (hyp - d) / 1000.0
		_attr.dof_blur_far_enabled = true
		_attr.dof_blur_far_distance = far
		_attr.dof_blur_far_transition = maxf((far - d_m) * 1.5, 0.2)
	else:
		_attr.dof_blur_far_enabled = false
	# au-delà de ~0,08 le flou lointain de Godot bave sur le sujet net
	_attr.dof_blur_amount = clampf(0.045 * (2.0 / n) * sqrt(fmm / 50.0), 0.008, 0.08)

func _mm_to_fov(mm: float) -> float:
	return rad_to_deg(2.0 * atan(SENSOR_H_MM * 0.5 / mm))

func _fov_to_mm(fov_deg: float) -> float:
	return SENSOR_H_MM * 0.5 / tan(deg_to_rad(fov_deg) * 0.5)

# --- Photo ----------------------------------------------------------------------

func take_photo() -> void:
	if _capturing:
		return
	_capturing = true
	visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _save(img)
	visible = true
	_capturing = false
	_flash = 1.0
	if path != "":
		_toast_msg("Photo enregistrée : " + path)
	else:
		_toast_msg("Impossible d'enregistrer la photo")

func _save(img: Image) -> String:
	var name := "windrush_%s.png" % Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")
	var dirs: Array = []
	var pics := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pics != "":
		dirs.append(pics.path_join("WINDRUSH"))
	dirs.append(ProjectSettings.globalize_path("user://screenshots"))
	for dir in dirs:
		if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
			continue
		var p: String = dir.path_join(name)
		if img.save_png(p) == OK:
			return p
	return ""

func _toast_msg(t: String) -> void:
	_toast = t
	_toast_t = 3.5

# --- Interface --------------------------------------------------------------------

func _value_text(id: String) -> String:
	match id:
		"focal":
			return "%d mm" % roundi(float(_v["focal"]))
		"focus":
			var d := "%.1f m" % _focus_m if _focus_m < 20.0 else "%d m" % roundi(_focus_m)
			return ("Auto  " + d) if _v["focus_auto"] else d
		"aperture":
			var ai: int = _v["aperture"]
			if ai >= F_STOPS.size():
				return "Sans flou"
			var n: float = F_STOPS[ai]
			return "f/%s" % (str(n) if n < 10.0 and n != floorf(n) else str(int(n)))
		"exposure":
			return "%+.1f EV" % float(_v["exposure"])
		"roll":
			return "%d°" % roundi(float(_v["roll"]))
		"saturation", "contrast":
			return "%d %%" % roundi(float(_v[id]) * 100.0)
		"vignette", "grid":
			return "Oui" if _v[id] else "Non"
	return ""

func _key(k: Key) -> String:
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(k))

func _draw() -> void:
	var vs := get_viewport_rect().size
	var s := UITheme.ui_scale(self)
	if _v["grid"] and _panel_on:
		var gc := Color(1, 1, 1, 0.28)
		for i in [1, 2]:
			draw_line(Vector2(vs.x * i / 3.0, 0), Vector2(vs.x * i / 3.0, vs.y), gc, maxf(1.0, s))
			draw_line(Vector2(0, vs.y * i / 3.0), Vector2(vs.x, vs.y * i / 3.0), gc, maxf(1.0, s))
	if _panel_on:
		_draw_panel(vs, s)
	if _toast_t > 0.0 and _toast != "":
		var f := UITheme.font()
		var fs := roundi(22 * s)
		var a := clampf(_toast_t / 0.5, 0.0, 1.0)
		var w := f.get_string_size(tr(_toast), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 36 * s
		var r := Rect2(Vector2((vs.x - w) * 0.5, vs.y - 96 * s), Vector2(w, 42 * s))
		draw_rect(r, Color(UITheme.NIGHT, UITheme.NIGHT.a * a))
		draw_string(f, r.position + Vector2(18 * s, 29 * s), tr(_toast), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UITheme.TEXT, a))
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, 0.55 * _flash * _flash))

func _draw_panel(vs: Vector2, s: float) -> void:
	var w := 340.0 * s
	var row_h := 38.0 * s
	var pad := 20.0 * s
	var hints := [
		"%s%s%s%s  déplacer   %s / %s  descendre / monter" % [_key(KEY_W), _key(KEY_A), _key(KEY_S), _key(KEY_D), _key(KEY_Q), _key(KEY_E)],
		"Maj  rapide   Souris  regarder   Molette  focale",
		"Flèches  choisir et régler   %s  mise au point auto" % _key(KEY_F),
		"Entrée ou clic  photo   %s  masquer   %s  quitter" % [_key(KEY_H), _key(KEY_P)],
	]
	var hint_h := 24.0 * s
	var h := pad + 44.0 * s + ROWS.size() * row_h + 14.0 * s + hints.size() * hint_h + pad
	var x := vs.x - w - 40.0 * s
	var y := 40.0 * s
	draw_rect(Rect2(x, y, w, h), UITheme.NIGHT)
	var fb := UITheme.font_bold()
	var f := UITheme.font()
	draw_string(fb, Vector2(x + pad, y + pad + 26.0 * s), tr("MODE PHOTO"), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(30 * s), UITheme.TEXT)
	var ry := y + pad + 44.0 * s
	for i in ROWS.size():
		var id: String = ROWS[i]
		var on := i == _sel
		if on:
			draw_rect(Rect2(x, ry, w, row_h), Color(1, 1, 1, 0.08))
			draw_rect(Rect2(x, ry, 3.0 * s, row_h), UITheme.TEXT)
		var base := ry + row_h * 0.5 + 8.0 * s
		draw_string(f, Vector2(x + pad, base), tr(LABELS[id]), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(22 * s), UITheme.TEXT if on else UITheme.TEXT_DIM)
		var val := tr(_value_text(id))
		if on:
			val = "<  " + val + "  >"
		draw_string(fb, Vector2(x + pad, base), val, HORIZONTAL_ALIGNMENT_RIGHT, w - pad * 2.0, roundi(22 * s), UITheme.TEXT)
		ry += row_h
	ry += 14.0 * s
	draw_line(Vector2(x + pad, ry - 6.0 * s), Vector2(x + w - pad, ry - 6.0 * s), UITheme.LINE, maxf(1.0, s))
	for t in hints:
		draw_string(f, Vector2(x + pad, ry + 17.0 * s), tr(t), HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, roundi(17 * s), UITheme.TEXT_FAINT)
		ry += hint_h
