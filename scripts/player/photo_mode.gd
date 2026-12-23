class_name PhotoMode
extends Control
## Mode photo : le jeu est figé (même pause que le menu), la caméra devient libre et l'on règle
## l'heure (lever, coucher), focale, mise au point (planchiste, centre ou manuelle), ouverture
## (flou de profondeur), exposition, roulis, filtre façon pellicule, grain et étalonnage avant
## d'enregistrer un PNG. Inactif, il ne coûte rien : ni _process, ni entrées, ni dessin.
## L'heure et les réglages du jeu sont rendus à la sortie.
##
## Clavier/souris : ZQSD (WASD) déplacer, A/E (Q/E) ou Ctrl/Espace descendre/monter, Maj rapide,
## souris regarder, molette focale, flèches haut/bas choisir un réglage, gauche/droite le changer,
## F mise au point sur le planchiste, clic droit mise au point sur le centre de l'image,
## Entrée ou clic gauche photo, H masquer le panneau,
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
const ALL_ROWS := ["time", "focal", "af", "focus", "aperture", "exposure", "roll", "filter", "grain",
	"saturation", "contrast", "vignette", "grid", "quality"]
const LABELS := {
	"time": "Heure",
	"focal": "Focale",
	"af": "Mise au point",
	"focus": "Distance",
	"filter": "Filtre",
	"grain": "Grain",
	"aperture": "Ouverture",
	"exposure": "Exposition",
	"roll": "Roulis",
	"saturation": "Saturation",
	"contrast": "Contraste",
	"vignette": "Vignettage",
	"grid": "Grille des tiers",
	"quality": "Qualité",
}
const DEFAULTS := {
	"time": 16.0, "focal": 35.0, "af": 0, "focus": 8.0, "aperture": 2, "exposure": 0.0,
	"roll": 0.0, "filter": 0, "grain": 0.0, "saturation": 1.0, "contrast": 1.0, "vignette": true,
	"grid": false, "quality": true,
}
## Modes de mise au point : suit la tête du planchiste, ce qui est au centre de l'image, ou fixe.
const AF_MODES := ["Planchiste", "Centre", "Manuelle"]
const AF_RIDER := 0
const AF_CENTER := 1
const AF_MANUAL := 2

## Filtres façon pellicule (noms génériques). Paramètres de shaders/photo_film.gdshader ;
## « grain » est la valeur proposée dans la ligne Grain quand on choisit le filtre.
const FILM_SHADER := preload("res://shaders/photo_film.gdshader")
const FILTERS := [
	{"name": "Aucun", "grain": 0.0},
	{"name": "Chaud", "sat": 0.9, "contrast": 0.96, "sh_tint": Vector3(1.02, 0.98, 0.94),
		"hi_tint": Vector3(1.06, 1.0, 0.88), "fade_col": Vector3(0.09, 0.06, 0.05), "fade": 0.05,
		"soft_hi": 0.35, "halation": 0.25, "vig": 0.12, "grain": 0.3},
	{"name": "Froid", "sat": 0.82, "contrast": 1.06, "sh_tint": Vector3(0.9, 0.99, 1.08),
		"hi_tint": Vector3(0.97, 1.0, 1.04), "fade_col": Vector3(0.02, 0.05, 0.08), "fade": 0.04,
		"soft_hi": 0.2, "grain": 0.25},
	{"name": "Délavé", "sat": 0.68, "contrast": 0.84, "sh_tint": Vector3(0.95, 1.02, 1.02),
		"hi_tint": Vector3(1.05, 1.02, 0.9), "fade_col": Vector3(0.12, 0.13, 0.15), "fade": 0.13,
		"soft_hi": 0.5, "halation": 0.15, "vig": 0.2, "grain": 0.4},
	{"name": "Diapositive", "sat": 1.28, "contrast": 1.2, "sh_tint": Vector3(0.95, 0.97, 1.06),
		"hi_tint": Vector3(1.02, 1.0, 0.97), "soft_hi": 0.15, "vig": 0.15, "grain": 0.15},
	{"name": "Cinéma", "sat": 1.02, "contrast": 1.12, "sh_tint": Vector3(0.88, 1.01, 1.08),
		"hi_tint": Vector3(1.08, 1.0, 0.88), "soft_hi": 0.3, "halation": 0.1, "vig": 0.18, "grain": 0.2},
	{"name": "Noir et blanc", "bw": 1.0, "bw_w": Vector3(0.55, 0.36, 0.09), "contrast": 1.16,
		"soft_hi": 0.25, "vig": 0.15, "grain": 0.45},
	{"name": "Sépia", "bw": 1.0, "bw_w": Vector3(0.4, 0.45, 0.15), "contrast": 1.05,
		"sh_tint": Vector3(0.92, 0.84, 0.72), "hi_tint": Vector3(1.08, 1.0, 0.86),
		"fade_col": Vector3(0.1, 0.07, 0.04), "fade": 0.08, "soft_hi": 0.4, "vig": 0.25, "grain": 0.4},
]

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
var _focus_m := 8.0            # distance de mise au point effective, lissée (moteur d'AF)
var _focus_tgt := 8.0          # distance visée par l'AF
var _focus_snap := true        # première image : pas de lissage
var _rows: Array = []          # lignes affichées (sans « Heure » si le ciel ne sait pas la régler)
var _film: ColorRect           # filtre pellicule, créé à la première ouverture
var _film_mat: ShaderMaterial
var _sky: Node
var _sky_mo := {}              # ambiance du ciel à l'entrée (rendue telle quelle à la sortie)
var _tod_changed := false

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
		"contrast": post_mat.get_shader_parameter("contrast") if post_mat else 1.15,
		"saturation": post_mat.get_shader_parameter("saturation") if post_mat else 0.98,
		"vignette_on": post_mat.get_shader_parameter("vignette_on") if post_mat else 1.0,
	}
	if _saved["contrast"] == null:
		_saved["contrast"] = 1.15
	if _saved["saturation"] == null:
		_saved["saturation"] = 0.98
	if _saved["vignette_on"] == null:
		_saved["vignette_on"] = 1.0
	if hud:
		hud.visible = false
	_hide_overlays(true)
	# heure : seulement si le ciel sait la régler
	_sky = main.get("sky")
	_rows = ALL_ROWS.duplicate()
	if _sky != null and _sky.has_method("set_time_of_day") and _sky.has_method("get_time_of_day"):
		_saved["tod"] = float(_sky.get_time_of_day())
		var mo = _sky.get("mo")
		_sky_mo = (mo as Dictionary).duplicate() if mo is Dictionary else {}
	else:
		_rows.erase("time")
		_saved["tod"] = 16.0
	_v["time"] = _saved["tod"]
	_tod_changed = false
	# la caméra part d'où elle est
	_pos = camera.global_position
	var f := -camera.global_transform.basis.z
	_yaw = atan2(-f.x, -f.z)
	_pitch = asin(clampf(f.y, -1.0, 1.0))
	_v["focal"] = clampf(_fov_to_mm(camera.fov), 12.0, 200.0)
	_v["roll"] = 0.0
	_v["af"] = AF_RIDER
	_focus_snap = true
	_v["vignette"] = float(_saved["vignette_on"]) > 0.5
	# flou de profondeur : réglages de qualité réservés au mode photo
	_attr = CameraAttributesPractical.new()
	camera.attributes = _attr
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, false)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	_ensure_film()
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
	if _film:
		_film.visible = false
	_restore_time()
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

## Rend au ciel l'ambiance exacte d'avant le mode photo (si l'heure a été changée).
func _restore_time() -> void:
	if not _tod_changed or _sky == null:
		return
	_tod_changed = false
	if not _sky_mo.is_empty() and _sky.has_method("_apply_mo"):
		_sky.set("_tod", _saved["tod"])
		_sky.call("_apply_mo", _sky_mo)
	else:
		_sky.call("set_time_of_day", _saved["tod"])

func _set_time(h: float) -> void:
	_v["time"] = clampf(h, 5.5, 21.5)
	if _sky == null or not _rows.has("time"):
		return
	_tod_changed = true
	_sky.call("set_time_of_day", float(_v["time"]))

## Calque du filtre pellicule : sous le panneau, dans le même calque, pour rester sur la photo.
func _ensure_film() -> void:
	if _film != null:
		return
	_film = ColorRect.new()
	_film.name = "PhotoFilm"
	_film.set_anchors_preset(Control.PRESET_FULL_RECT)
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_film_mat = ShaderMaterial.new()
	_film_mat.shader = FILM_SHADER
	_film.material = _film_mat
	_film.visible = false
	get_parent().add_child(_film)
	get_parent().move_child(_film, get_index())

func _apply_film() -> void:
	var fi: int = _v["filter"]
	var g: float = _v["grain"]
	var on := fi > 0 or g > 0.001
	_film.visible = on
	if not on:
		return
	var p: Dictionary = FILTERS[fi]
	var m := _film_mat
	m.set_shader_parameter("bw", p.get("bw", 0.0))
	m.set_shader_parameter("bw_w", p.get("bw_w", Vector3(0.3, 0.59, 0.11)))
	m.set_shader_parameter("sat", p.get("sat", 1.0))
	m.set_shader_parameter("contrast", p.get("contrast", 1.0))
	m.set_shader_parameter("sh_tint", p.get("sh_tint", Vector3.ONE))
	m.set_shader_parameter("hi_tint", p.get("hi_tint", Vector3.ONE))
	m.set_shader_parameter("fade_col", p.get("fade_col", Vector3.ZERO))
	m.set_shader_parameter("fade", p.get("fade", 0.0))
	m.set_shader_parameter("soft_hi", p.get("soft_hi", 0.0))
	m.set_shader_parameter("halation", p.get("halation", 0.0))
	m.set_shader_parameter("vig", p.get("vig", 0.0) if _v["vignette"] else 0.0)
	m.set_shader_parameter("grain", g)
	var vs := get_viewport_rect().size
	m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	# grain fixe tant que rien ne bouge, nouveau tirage à chaque photo
	m.set_shader_parameter("seed", float(_grain_seed))

var _grain_seed := 0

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
			MOUSE_BUTTON_RIGHT:
				_lock_center()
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
				_v["af"] = AF_RIDER
				_toast_msg("Mise au point sur le planchiste")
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
				_v["af"] = AF_RIDER
				_toast_msg("Mise au point sur le planchiste")
			JOY_BUTTON_RIGHT_STICK:
				_lock_center()
			JOY_BUTTON_BACK:
				_reset()

func _reset() -> void:
	var keep_vig: bool = float(_saved.get("vignette_on", 1.0)) > 0.5
	_v = DEFAULTS.duplicate()
	_v["vignette"] = keep_vig
	_v["time"] = _saved.get("tod", 16.0)
	_restore_time()
	_toast_msg("Réglages remis à zéro")

## Clic droit : mise au point sur ce qui est au centre de l'image, puis verrouillée (manuelle).
func _lock_center() -> void:
	var d := _center_depth(camera.global_transform.basis)
	_v["af"] = AF_MANUAL
	_v["focus"] = d
	_toast_msg(tr("Mise au point verrouillée à %s") % _dist_text(d))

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
		_sel = posmod(_sel + v, _rows.size())
	var id: String = _rows[_sel]
	# listes (mode, filtre, oui/non) : répétition lente ; heure : un quart d'heure par cran
	var slow := id in ["af", "filter", "aperture", "vignette", "grid", "quality"]
	var every := 0.25 if slow else (0.09 if id == "time" else 0.045)
	if _tick_repeat("h", h, dt, 0.3, every):
		var held: float = _rep_t["h"]
		_change(id, h, 1 if slow or held < 1.2 else 3)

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
		"time":
			_set_time(snappedf(float(_v["time"]) + 0.25 * d * mult, 0.25))
		"af":
			_v["af"] = posmod(int(_v["af"]) + d, AF_MODES.size())
			if _v["af"] == AF_MANUAL:
				_v["focus"] = _focus_m
		"focus":
			if _v["af"] != AF_MANUAL:
				_v["focus"] = _focus_m
				_v["af"] = AF_MANUAL
			# pas plus fin de près : 3 % par cran, 9 % en maintenant
			_v["focus"] = clampf(float(_v["focus"]) * pow(1.03, d * mult), 0.3, 800.0)
		"filter":
			_v["filter"] = posmod(int(_v["filter"]) + d, FILTERS.size())
			_v["grain"] = FILTERS[_v["filter"]].get("grain", 0.0)
		"grain":
			_v["grain"] = clampf(snappedf(float(_v["grain"]) + 0.05 * d * mult, 0.05), 0.0, 1.0)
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
		"vignette", "grid", "quality":
			_v[id] = not _v[id]

# --- Application à la caméra et au post-traitement -----------------------------

func _apply() -> void:
	var basis := Basis.from_euler(Vector3(_pitch, _yaw, 0.0), EULER_ORDER_YXZ)
	basis = basis * Basis(Vector3.FORWARD, deg_to_rad(float(_v["roll"])))
	camera.global_transform = Transform3D(basis, _pos)
	var fmm: float = _v["focal"]
	camera.fov = _mm_to_fov(fmm)
	# mise au point : planchiste = profondeur de sa tête dans l'axe de visée ; centre = ce qui
	# est au milieu de l'image (eau, côte, planchiste) ; manuelle = distance réglée
	match int(_v["af"]):
		AF_RIDER:
			_focus_tgt = clampf((_head_pos() - _pos).dot(-basis.z), 0.3, 800.0)
		AF_CENTER:
			_focus_tgt = _center_depth(basis)
		_:
			_focus_tgt = _v["focus"]
	# moteur d'AF : rattrape vite mais sans à-coup (en échelle log, comme une bague)
	if _focus_snap or int(_v["af"]) == AF_MANUAL:
		_focus_m = _focus_tgt
		_focus_snap = false
	else:
		var k := 1.0 - exp(-14.0 * get_process_delta_time())
		_focus_m = exp(lerpf(log(_focus_m), log(_focus_tgt), k))
	_apply_dof(fmm, _focus_m)
	if _film:
		_apply_film()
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

func _head_pos() -> Vector3:
	var player = main.get("player")
	var tgt: Vector3 = player.global_position + Vector3(0, 1.4, 0)
	var rider = player.get("rider")
	if rider and rider.visible and rider.has_method("head_global"):
		tgt = rider.head_global()
	return tgt

## Distance de ce qui est au centre de l'image : planchiste (sphère autour de lui), sinon le
## premier point du rayon sous la surface de l'eau ou du relief. Ciel = 800 m (l'infini).
func _center_depth(basis: Basis) -> float:
	var dir := -basis.z
	var o := camera.global_position
	var best := 800.0
	var player: Node3D = main.get("player")
	if player:
		var c := player.global_position + Vector3(0, 1.1, 0)
		var tp := (c - o).dot(dir)
		if tp > 0.3 and (c - o - dir * tp).length() < 1.5:
			best = tp
	var waves = main.get("waves")
	var terrain = main.get("terrain")
	var ts: float = main.get("time_s")
	var t := 0.3
	var prev := 0.3
	while t < best:
		var p := o + dir * t
		if p.y <= _ground(p, waves, terrain, ts):
			# affine entre le pas précédent et celui-ci
			var a := prev
			var b := t
			for i in 5:
				var m := (a + b) * 0.5
				var q := o + dir * m
				if q.y <= _ground(q, waves, terrain, ts):
					b = m
				else:
					a = m
			best = minf(best, b)
			break
		prev = t
		t += maxf(t * 0.05, 0.1)
	return clampf(best, 0.3, 800.0)

func _ground(p: Vector3, waves, terrain, ts: float) -> float:
	var h := 0.0
	if waves:
		h = waves.sample(p.x, p.z, ts).x
	if terrain and terrain.has_method("height_fast"):
		h = maxf(h, terrain.height_fast(p.x, p.z))
	return h

## Zone nette (proche, lointain) pour la distance d_m ; lointain < 0 = jusqu'à l'infini.
func _dof_range(fmm: float, d_m: float) -> Vector2:
	var ai: int = _v["aperture"]
	if ai >= F_STOPS.size():
		return Vector2(0.0, -1.0)
	var n: float = F_STOPS[ai]
	var d := d_m * 1000.0
	var hyp := fmm * fmm / (n * COC_MM) + fmm
	var near := d * (hyp - fmm) / (hyp + d - 2.0 * fmm) / 1000.0
	var far := -1.0 if d >= hyp else d * (hyp - fmm) / (hyp - d) / 1000.0
	return Vector2(near, far)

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
	_grain_seed = (_grain_seed + 1) % 997
	visible = false
	var maxq: bool = bool(_v["quality"])
	if maxq:
		await _q_enter()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if maxq:
		_q_leave()
	var path := _save(img)
	visible = true
	_capturing = false
	_flash = 1.0
	if path != "":
		_toast_msg("Photo enregistrée : " + path)
	else:
		_toast_msg("Impossible d'enregistrer la photo")

# --- Qualité maximale (le temps de la capture seulement) -------------------------------
## Ce que « Qualité : Maximale » change pendant la prise, puis rend tel quel :
## rendu 3D sur-échantillonné (jusqu'à x2, ramené à la taille de l'écran par le viewport),
## MSAA 4x (2x si l'image est très grande) + FXAA, filtrage anisotrope 16x, LOD à zéro,
## débandage, ombres du soleil en 4 cascades plus loin, SSAO, reflets d'eau (SSR), maillage
## de mer au maximum, nuages haute qualité. Les réglages du joueur (Settings) sont seulement
## surchargés en mémoire et rendus à la sortie ; « sans effets » (photo_fx) reste respecté.
const Q_FORCE := {"shadows": true, "ssao": true, "ocean_ssr": true, "ocean_detail": 2,
	"clouds_hq": true, "ocean_refraction": true, "render_auto": false}
const Q_PIXELS := 16.0e6      # budget de pixels 3D sur-échantillonnés
const Q_MSAA4_PIXELS := 9.5e6 # au-delà, MSAA 2x au lieu de 4x
var _q_on := false
var _q_vp := {}
var _q_set := {}
var _q_sun := {}

func _q_enter() -> void:
	if _q_on:
		return
	_q_on = true
	var vp := get_viewport()
	_q_vp = {
		"scale": vp.scaling_3d_scale, "mode": vp.scaling_3d_mode, "msaa": vp.msaa_3d,
		"ssaa": vp.screen_space_aa, "taa": vp.use_taa, "lod": vp.mesh_lod_threshold,
		"aniso": vp.anisotropic_filtering_level, "deband": vp.use_debanding,
	}
	var win := Vector2(get_window().size)
	var sc := clampf(sqrt(Q_PIXELS / maxf(win.x * win.y, 1.0)), 1.0, 2.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = sc
	vp.msaa_3d = Viewport.MSAA_4X if win.x * win.y * sc * sc <= Q_MSAA4_PIXELS else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.use_taa = false
	vp.mesh_lod_threshold = 0.0
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	vp.use_debanding = true
	_q_set.clear()
	for k in Q_FORCE:
		_q_set[k] = Settings.q.get(k)
		Settings.q[k] = Q_FORCE[k]
	var sky = main.get("sky")
	var sun = sky.get("sun") if sky else null
	_q_sun.clear()
	if sun != null:
		_q_sun = {"mode": sun.directional_shadow_mode, "dist": sun.directional_shadow_max_distance,
			"s1": sun.directional_shadow_split_1, "s2": sun.directional_shadow_split_2,
			"s3": sun.directional_shadow_split_3}
	_q_refresh(sky)
	if sun != null:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 130.0
		sun.directional_shadow_split_1 = 0.06
		sun.directional_shadow_split_2 = 0.18
		sun.directional_shadow_split_3 = 0.45
	_q_scale = sc
	# le temps que maillage, nuages HQ, ombres et SSAO soient prêts, et surtout que le moteur ait
	# compilé les variantes de shaders (MSAA, SSAO, ombres) : tant qu'un pipeline n'est pas prêt,
	# Godot ne dessine pas l'objet (22 déc. : décor, planchiste et planche manquaient à la photo)
	await _q_settle()

var _q_scale := 1.0

func _q_pipes() -> int:
	var n := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(RenderingServer.get_rendering_info(k))
	return n

## Attend que plus aucun pipeline ne se compile, mais selon l'HORLOGE et non le nombre d'images :
## en x2 + MSAA + ombres 4 cascades une image peut durer 0,5 a 2 s sur un portable, et l'ancienne
## attente (45 images mini, 900 maxi) ne finissait jamais (22 déc. : « aucune photo même après
## 2 minutes »). Ici : 8 images de calme d'affilée et 1,5 s mini, 6 s MAXI quoi qu'il arrive.
## L'échelle dynamique (PerfLog) est coupée pendant la prise (render_auto), on re-impose l'échelle
## par sécurité.
const Q_SETTLE_MIN_MS := 1500
const Q_SETTLE_MAX_MS := 6000
func _q_settle() -> void:
	var vp := get_viewport()
	var last := -1
	var calm := 0
	var frames := 0
	var t0 := Time.get_ticks_msec()
	while true:
		await RenderingServer.frame_post_draw
		frames += 1
		var el := Time.get_ticks_msec() - t0
		if el >= Q_SETTLE_MAX_MS:
			break
		if not is_equal_approx(vp.scaling_3d_scale, _q_scale):
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = _q_scale
			calm = 0
		var n := _q_pipes()
		if n == last:
			calm += 1
		else:
			calm = 0
			last = n
		if frames >= 3 and calm >= 8 and el >= Q_SETTLE_MIN_MS:
			break

func _q_leave() -> void:
	if not _q_on:
		return
	_q_on = false
	var vp := get_viewport()
	vp.scaling_3d_scale = _q_vp["scale"]
	vp.scaling_3d_mode = _q_vp["mode"]
	vp.msaa_3d = _q_vp["msaa"]
	vp.screen_space_aa = _q_vp["ssaa"]
	vp.use_taa = _q_vp["taa"]
	vp.mesh_lod_threshold = _q_vp["lod"]
	vp.anisotropic_filtering_level = _q_vp["aniso"]
	vp.use_debanding = _q_vp["deband"]
	for k in _q_set:
		if _q_set[k] == null:
			Settings.q.erase(k)
		else:
			Settings.q[k] = _q_set[k]
	_q_set.clear()
	var sky = main.get("sky")
	var sun = sky.get("sun") if sky else null
	if sun != null and not _q_sun.is_empty():
		sun.directional_shadow_mode = _q_sun["mode"]
		sun.directional_shadow_max_distance = _q_sun["dist"]
		sun.directional_shadow_split_1 = _q_sun["s1"]
		sun.directional_shadow_split_2 = _q_sun["s2"]
		sun.directional_shadow_split_3 = _q_sun["s3"]
	_q_refresh(sky)

func _q_refresh(sky) -> void:
	if sky != null and sky.has_method("apply_settings"):
		sky.apply_settings()
	var ocean = main.get("ocean")
	if ocean != null and ocean.has_method("apply_settings"):
		ocean.apply_settings()

func _notification(what: int) -> void:
	# fenêtre fermée en pleine prise : on rend les réglages avant de quitter
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _q_on:
			_q_leave()

func _save(img: Image) -> String:
	var nm := "windrush_%s.png" % Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")
	var dirs: Array = []
	var pics := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pics != "":
		dirs.append(pics.path_join("WINDRUSH"))
	dirs.append(ProjectSettings.globalize_path("user://screenshots"))
	for dir in dirs:
		if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
			continue
		var p: String = dir.path_join(nm)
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
		"time":
			var h: float = _v["time"]
			var mn := roundi(h * 60.0)
			@warning_ignore("integer_division")
			return "%02d:%02d   %s" % [mn / 60, mn % 60, tr(_time_label(h))]
		"af":
			return tr(AF_MODES[int(_v["af"])])
		"focus":
			return _dist_text(_focus_m)
		"filter":
			return tr(FILTERS[int(_v["filter"])]["name"])
		"grain":
			return "%d %%" % roundi(float(_v["grain"]) * 100.0)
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
		"quality":
			return "Maximale" if _v[id] else "Normale"
	return ""

func _time_label(h: float) -> String:
	if h < 6.4:
		return "Heure bleue"
	if h < 8.0:
		return "Lever du soleil"
	if h < 11.5:
		return "Matin"
	if h < 14.5:
		return "Midi"
	if h < 18.5:
		return "Après-midi"
	if h < 21.0:
		return "Coucher du soleil"
	return "Heure bleue"

## Distance lisible : virgule décimale en français, point en anglais.
func _dist_text(d: float) -> String:
	if d >= 790.0:
		return tr("Infini")
	var t := "%.1f m" % d if d < 20.0 else "%d m" % roundi(d)
	if not TranslationServer.get_locale().begins_with("en"):
		t = t.replace(".", ",")
	return t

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
		_draw_af(vs, s)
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

## Repère de mise au point : cadre autour de la tête du planchiste, ou au centre de l'image.
## Plein quand l'AF est calé, pâle pendant qu'il cherche.
func _draw_af(vs: Vector2, s: float) -> void:
	var settled := absf(log(maxf(_focus_m, 0.01)) - log(maxf(_focus_tgt, 0.01))) < 0.03
	var col := Color(UITheme.TEXT, 0.9 if settled else 0.4)
	match int(_v["af"]):
		AF_RIDER:
			var hp := _head_pos()
			if not camera.is_position_behind(hp):
				_brackets(camera.unproject_position(hp), 26.0 * s, 9.0 * s, col, s)
		AF_CENTER:
			_brackets(vs * 0.5, 38.0 * s, 12.0 * s, col, s)
		_:
			var c := vs * 0.5
			draw_line(c - Vector2(7 * s, 0), c + Vector2(7 * s, 0), Color(col, 0.5), maxf(1.0, s))
			draw_line(c - Vector2(0, 7 * s), c + Vector2(0, 7 * s), Color(col, 0.5), maxf(1.0, s))

func _brackets(c: Vector2, half: float, ln: float, col: Color, s: float) -> void:
	var w := maxf(1.5, 2.0 * s)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := c + Vector2(sx * half, sy * half)
			draw_line(p, p - Vector2(sx * ln, 0), col, w)
			draw_line(p, p - Vector2(0, sy * ln), col, w)

func _draw_panel(vs: Vector2, s: float) -> void:
	var w := 340.0 * s
	var row_h := 38.0 * s
	var pad := 20.0 * s
	var hints := [
		"%s%s%s%s  déplacer   %s / %s  descendre / monter" % [_key(KEY_W), _key(KEY_A), _key(KEY_S), _key(KEY_D), _key(KEY_Q), _key(KEY_E)],
		"Maj  rapide   Souris  regarder   Molette  focale",
		"Flèches  choisir et régler   %s  planchiste   Clic droit  centre" % _key(KEY_F),
		"Entrée ou clic  photo   %s  masquer   %s  quitter" % [_key(KEY_H), _key(KEY_P)],
		"Ctrl+K  Studio Mode (vidéo)",
	]
	var hint_h := 24.0 * s
	var h := pad + 44.0 * s + _rows.size() * row_h + 34.0 * s + hints.size() * hint_h + pad
	var x := vs.x - w - 40.0 * s
	var y := 40.0 * s
	draw_rect(Rect2(x, y, w, h), UITheme.NIGHT)
	var fb := UITheme.font_bold()
	var f := UITheme.font()
	draw_string(UITheme.font_title(), Vector2(x + pad, y + pad + 26.0 * s), tr("MODE PHOTO"), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(30 * s), UITheme.TEXT)
	var ry := y + pad + 44.0 * s
	for i in _rows.size():
		var id: String = _rows[i]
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
	# zone nette (profondeur de champ) pour la mise au point actuelle
	var zr := _dof_range(float(_v["focal"]), _focus_m)
	var zt: String
	if zr.y < 0.0 and zr.x <= 0.0:
		zt = tr("Tout est net")
	elif zr.y < 0.0:
		zt = tr("Zone nette : de %s à l'infini") % _dist_text(zr.x)
	else:
		zt = tr("Zone nette : de %s à %s") % [_dist_text(zr.x), _dist_text(zr.y)]
	draw_string(f, Vector2(x + pad, ry + 20.0 * s), zt, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, roundi(18 * s), UITheme.TEXT_DIM)
	ry += 34.0 * s
	draw_line(Vector2(x + pad, ry - 6.0 * s), Vector2(x + w - pad, ry - 6.0 * s), UITheme.LINE, maxf(1.0, s))
	for t in hints:
		draw_string(f, Vector2(x + pad, ry + 17.0 * s), tr(t), HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, roundi(17 * s), UITheme.TEXT_FAINT)
		ry += hint_h
