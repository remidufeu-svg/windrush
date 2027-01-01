extends Control
## Ciné Studio (F6 en jeu ou en pause). Caméra pour les vidéos TikTok :
##  - SOURCE : ORBITE AUTO (la caméra tourne autour du rider), KEYPOINTS (une piste : « à t = 0 s
##    telle position, à t = 4 s telle autre... », en position RELATIVE au rider ou ABSOLUE dans le
##    monde) ou LIBRE (on vole à la main, ZQSD + clic droit) ;
##  - CADRAGE : cadre 9:16 (ou 4:5, 1:1) déplaçable horizontalement dans le plan, directement
##    dans le jeu ; l'export ne filme que ce cadre ;
##  - FLOU DE MOUVEMENT : post.gdshader (mb_*), plusieurs réglages (obturation, échantillons,
##    zone nette autour du rider...) ;
##  - EXPORT : prise automatique recadrée (video_rec.gd), rendu plein, HUD masqué.
## Inactif, il ne coûte rien (ni _process, ni entrées, ni dessin).
## Script sans class_name : chargé par preload dans main.gd.

signal closed

const RecMp4 := preload("res://scripts/player/rec_mp4.gd")
const BLUE := Color(0.08, 0.47, 1.0)
const PANEL_W := 470.0
const SAVE_PATH := "user://cine_studio.json"
const SAVE_V := 2           # 2 : flou de mouvement coupé d'office
const FRAMES := {"9:16": 0.5625, "4:5": 0.8, "1:1": 1.0, "16:9": 1.7778}
const PRE_ROLL := 1.5       # s entre le début de l'export et le début de la prise
const END_TAIL := 0.8       # s gardées après le dernier keypoint
const SENSOR_H_MM := 24.0   # plein format : 24 mm de haut (focale équivalent 24x36)
const COC_MM := 0.03        # cercle de confusion plein format

var main: Node
var camera: CameraRig
var active := false

# --- Réglages sauvegardés ---------------------------------------------------------------
var src := "orbit"          # "orbit", "track", "free", "pov"
var kf: Array = []          # keypoints : {t, rel, p, yaw, pitch, fov, aim, ease}
var sel := -1
var O := {"mode": "tour", "speed": 4.3, "amp": 130.0, "az0": 35.0, "dist": 9.0, "h": 1.8,
		"fov": 52.0, "look_h": 1.1, "shots": true, "dur": 24.0}
# flou de mouvement : coupé d'office (remi 1er janv. 2027 : « en vidéo, enlève le flou de mouvement »)
var M := {"on": false, "shutter": 180.0, "gain": 1.0, "n": 14, "sharp": 0.10, "soft": 0.16,
		"smooth": 0.10, "zoom": 1.0}
var F := {"on": true, "fmt": "9:16", "x": 0.0, "out": "1080", "fps": 30, "grid": true,
		"hide_hud": true, "hq": true, "no_grain": true, "mp4": true, "locked": true}
# tremblé d'un photographe qui ne tient pas sa caméra parfaitement (angles en degrés)
var S := {"on": false, "amp": 0.22, "drift": 0.6, "roll": 0.25, "pos": 1.0, "freq": 0.8, "zoomk": true}
# objectif : profondeur de champ (ouverture, mise au point, bokeh) ; la focale est le FOV du keypoint
var L := {"on": false, "fstop": 2.8, "focus": 8.0, "af": true, "bokeh": 1.0, "shape": "circle"}
var T := {"follow": 1.2, "aim_h": 1.0, "step": 3.0, "loop": false}

# --- État d'exécution -------------------------------------------------------------------
var _s := 1.0
var _t := 0.0
var _playing := true
var _anchor := Vector3.INF
var _cy := 0.0
var _fp := Vector3.ZERO     # caméra libre
var _fyaw := 0.0
var _fpitch := 0.0
var _ffov := 56.0
var _fspeed := 6.0
var _o_ready := false       # orbite : valeurs lissées initialisées
var _o_d := 9.0
var _o_h := 1.8
var _o_fov := 52.0
var _o_lh := 1.1
var _o_look := Vector3.INF
var _open := {}            # sections dépliées du panneau (non sauvegardé)
var _shot_sel := 0         # plan choisi dans RÉGLAGES DU PLAN
var _last_i := -1          # keypoint courant (détection des coupes)
var _have_prev := false    # flou : image précédente
var _prev_basis := Basis.IDENTITY
var _prev_rel := Vector3.ZERO
var _mv := Vector2.ZERO
var _sk_t := 0.0
var _attr: CameraAttributesPractical
var _foc_s := 8.0            # mise au point lissée (m)
var _foc_snap := true
var _cur_f := 2.8            # ouverture du moment
var _cur_foc := -1.0         # distance de mise au point du moment, < 0 = suivi auto du rider
var _dof_shape := ""
var _dof_zone := Vector2.ZERO
var _tpl_name := ""
var _sk_noise: FastNoiseLite
var _pre_shake := Transform3D.IDENTITY   # pose avant tremblé (pour les keypoints)
var _mz := 0.0
var _exporting := false
var _ex_phase := 0          # 1 = attente avant la prise, 2 = prise en cours
var _ex_t := 0.0
# --- STUDIO MODE : un seul panneau, onglets PHOTO / VIDÉO ---------------------------------
var tab := "video"          # "video" ou "photo" (posé par main.open_studio_mode avant open())
var _clip_fmt := "tiktok"   # "tiktok" (9:16) ou "youtube" (16:9)
var _clip_dur := 45.0       # durée voulue de la vidéo (s)
var _style_sel := -1        # style de clip choisi (indice de TPL_NAMES)
var _ph_fmt := "9:16"       # photo : cadre
var _ph_mm := 50.0          # photo : focale
var _ph_blur := 0.5         # photo : flou d'arrière-plan 0..1
var _in_photo := false
var _o_shots_saved := true
var _src_saved := "orbit"
var _photo_busy := false
var _rec_bar: PanelContainer
var _win_saved: Array = []  # mise à l'échelle de la fenêtre avant une prise rendue à la taille de la vidéo
var _rec_lbl: Label
const STYLES := [["ORBITE", 21], ["SLALOM", 17], ["DRONE", 20], ["GOPRO", 19], ["ÉPIQUE", 18], ["1 MIN", 16]]
var _ex_end := false        # prise verrouillée : durée atteinte, on attend la fin de l'encodage
var _lk_wait := 0
var _lk_last := 0           # prise verrouillée : instant de l'image précédente (µs)
var _lk_real := 0.0         # durée réelle lissée d'une image
const FRAME_DT := 1.0 / 30.0
var _ex_dur := -1.0         # < 0 : prise manuelle (caméra libre)
var _saved := {}
var _running := false
var _dirty := false
var _save_t := 0.0
var _toast_t := 0.0
var _panel_on := true

# --- Interface --------------------------------------------------------------------------
var _root: Panel
var _body: VBoxContainer
var _overlay: Control
var _run_btn: Button
var _toast_lbl: Label
var _state_lbl: Label
var _play_btn: Button
var _tl: HSlider
var _tl_lbl: Label
var _export_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	set_process(false)
	set_process_unhandled_input(false)


# --- Entrée / sortie --------------------------------------------------------------------

func open() -> void:
	if active or camera == null or main == null or main.get("player") == null:
		print("[studio] open() refusé : active=%s camera=%s main=%s player=%s" % [active, camera != null, main != null, main != null and main.get("player") != null])
		return
	print("[studio] open() ok, tab=", tab)
	_load()
	F["fps"] = 30   # 60 i/s coûte trop de perfs à la prise : toujours 30
	active = true
	_saved = {"mode": camera.get("mode"), "fov": camera.fov, "h_offset": camera.h_offset,
			"mouse": Input.mouse_mode, "attributes": camera.attributes,
			"mo": main.sky.mo, "tod": main.sky.get_time_of_day()}
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_s = UITheme.ui_scale(self)
	visible = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	_anchor = Vector3.INF
	_o_ready = false
	_have_prev = false
	_t = 0.0
	_playing = true
	_exporting = false
	_ex_phase = 0
	var tf := camera.global_transform
	var e := tf.basis.get_euler()
	_fp = tf.origin
	_fpitch = e.x
	_fyaw = e.y
	_ffov = camera.fov
	_running = false
	_in_photo = false
	main.paused = true
	_build()
	_fill()
	_enter_tab()
	set_process(true)
	set_process_unhandled_input(true)
	_msg("Ciné Studio : le jeu est en pause")


func close() -> void:
	if not active:
		return
	if _exporting:
		_export_stop()
	if _in_photo:
		_in_photo = false
		O["shots"] = _o_shots_saved
		src = _src_saved
	_save()
	active = false
	set_process(false)
	set_process_unhandled_input(false)
	visible = false
	_post_blur_off()
	if main.post_mat != null:
		main.post_mat.set_shader_parameter("grain_on", 1.0 if Settings.get_q("grain") else 0.0)
	# heure de la journée remise comme avant (la météo choisie reste)
	main.sky._tod = float(_saved["tod"])
	main.sky._apply_mo(_saved["mo"])
	camera.attributes = _saved["attributes"]
	_attr = null
	var qd := int(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_bokeh_quality", 1))
	var jit := bool(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_use_jitter", false))
	RenderingServer.camera_attributes_set_dof_blur_quality(qd, jit)
	var shp0 := int(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_bokeh_shape", 1))
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(shp0)
	camera.set("mode", _saved["mode"])
	camera.h_offset = _saved["h_offset"]
	camera.fov = _saved["fov"]
	camera.call("reset")
	Input.mouse_mode = _saved["mouse"]
	main.hud.visible = main.mode != "menu" and main.mode != "setup" and Settings.q.get("dbg_hud", true)
	for c in get_children():
		c.queue_free()
	closed.emit()


func _unhandled_input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).physical_keycode
		var kc := (e as InputEventKey).ctrl_pressed
		if (k == KEY_F6 or (k == KEY_K and kc)) and tab != "video" and not _exporting:
			set_tab("video")   # Ctrl+K depuis l'onglet PHOTO : on passe à VIDÉO
			get_viewport().set_input_as_handled()
		elif k == KEY_P and not _exporting and not _photo_busy:
			_go_photo()   # P : ancien mode photo
			get_viewport().set_input_as_handled()
		elif k == KEY_ESCAPE or k == KEY_F6 or (k == KEY_K and kc):
			if _exporting:
				_export_stop()
			else:
				close()
			get_viewport().set_input_as_handled()
		elif k == KEY_H and not _exporting:
			_panel_on = not _panel_on
			_root.visible = _panel_on
			get_viewport().set_input_as_handled()
		elif k == KEY_SPACE and src != "free" and not _exporting:
			_toggle_play()
			get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion and src == "free" and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var mm := e as InputEventMouseMotion
		var lk := clampf(_ffov / 56.0, 0.03, 1.5)   # lent en téléobjectif
		_fyaw -= mm.relative.x * 0.003 * lk
		_fpitch = clampf(_fpitch - mm.relative.y * 0.003 * lk, -1.5, 1.5)
	elif e is InputEventMouseButton and src == "free" and e.pressed:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_fspeed = minf(_fspeed * 1.2, 80.0)
			_msg("Vitesse de vol : %.1f m/s" % _fspeed)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_fspeed = maxf(_fspeed / 1.2, 0.5)
			_msg("Vitesse de vol : %.1f m/s" % _fspeed)
	elif e is InputEventJoypadButton and e.pressed and (e as InputEventJoypadButton).button_index == JOY_BUTTON_B:
		close()


# --- Boucle -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not active or main.get("player") == null:
		return
	var dt := minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	if _exporting and _ex_phase == 2 and main.rec != null and bool(main.rec.locked):
		dt = _lock_step(main.rec)
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0 and _toast_lbl != null:
			_toast_lbl.text = ""
	if _dirty:
		_save_t += dt
		if _save_t > 1.0:
			_save()
	_track_rider(dt)
	if _playing:
		_t += dt
	_cur_f = float(L["fstop"])
	_cur_foc = -1.0 if bool(L["af"]) else float(L["focus"])
	match src:
		"orbit":
			_cam_orbit(dt)
		"track":
			_cam_track(dt)
		"pov":
			_cam_pov(dt)
		_:
			_cam_free(dt)
	if bool(F["no_grain"]) and main.post_mat != null:
		main.post_mat.set_shader_parameter("grain_on", 0.0)
	_pre_shake = camera.global_transform
	_shake_apply(dt)
	_lens_apply(dt)
	var pl: Node = main.player
	if pl.rider != null and "hide_head" in pl.rider:
		pl.rider.hide_head = (src == "pov")
	if camera.streaks != null:
		camera.streaks.emitting = false
	_blur_update(dt)
	if bool(F["hide_hud"]) or _exporting:
		main.hud.visible = false
	else:
		main.hud.visible = Settings.q.get("dbg_hud", true)
	if _exporting:
		if main.post_mat != null:
			main.post_mat.set_shader_parameter("mblur_on", 0.0)   # flou de vitesse du jeu
		_export_tick(dt)
	_ui_tick()


## Ancre sur le rider (hauteur lissée) et cap lissé : repère des keypoints RELATIFS.
func _track_rider(dt: float) -> void:
	var pl: Node = main.player
	var pgp: Vector3 = pl.global_position
	if _anchor == Vector3.INF or _anchor.distance_to(pgp) > 25.0:
		_anchor = pgp
		_cy = pl.yaw
	_anchor = Vector3(pgp.x, lerpf(_anchor.y, pgp.y, 1.0 - exp(-4.0 * dt)), pgp.z)
	var speed: float = pl.vh.length()
	var heading: float = pl.yaw
	if speed > 1.0:
		heading = lerp_angle(pl.yaw, atan2(-pl.vh.x, -pl.vh.z), 0.5)
	_cy = lerp_angle(_cy, heading, 1.0 - exp(-float(T["follow"]) * dt))


func _apply(pos: Vector3, bas: Basis, fv: float, keep_above_water := true) -> void:
	var gp := pos
	if keep_above_water:
		gp.y = maxf(gp.y, camera.waves.sample(gp.x, gp.z, main.time_s).x + 0.3)
	camera.global_transform = Transform3D(bas.orthonormalized(), gp)
	camera.fov = fv
	camera.h_offset = 0.0
	camera.call("_update_underwater", gp)


# --- Source ORBITE ----------------------------------------------------------------------

func _cam_orbit(dt: float) -> void:
	var pl: Node = main.player
	var shots: Array = CameraRig.CINE_SHOTS
	var shot: Array = shots[int(_t / CameraRig.CINE_SHOT_S) % shots.size()]
	var use_shots := bool(O["shots"])
	var td: float = float(shot[0]) if use_shots else float(O["dist"])
	var th: float = float(shot[1]) if use_shots else float(O["h"])
	var tfv: float = float(shot[2]) if use_shots else float(O["fov"])
	var tlh: float = float(shot[3]) if use_shots else float(O["look_h"])
	if not _o_ready:
		_o_ready = true
		_o_d = td
		_o_h = th
		_o_fov = tfv
		_o_lh = tlh
	var kk := 1.0 - exp(-0.9 * dt)
	_o_d = lerpf(_o_d, td, kk)
	_o_h = lerpf(_o_h, th, kk)
	_o_fov = lerpf(_o_fov, tfv, kk)
	_o_lh = lerpf(_o_lh, tlh, kk)
	var az: float
	if String(O["mode"]) == "tour":
		az = deg_to_rad(float(O["az0"]) + float(O["speed"]) * _t)
	else:
		az = deg_to_rad(float(O["az0"])) + deg_to_rad(float(O["amp"])) * sin(_t * deg_to_rad(float(O["speed"])))
	var spd: float = pl.vh.length()
	var hd := sqrt(maxf(_o_d * _o_d - _o_h * _o_h, 1.0)) * (1.0 - 0.15 * clampf(spd / 14.0, 0.0, 1.0))
	var a := _cy + az
	var pos := _anchor + Vector3(sin(a) * hd, _o_h, cos(a) * hd)
	var fwd := Vector3(-sin(pl.yaw), 0.0, -cos(pl.yaw))
	var lr: Vector3 = Vector3(0.0, _o_lh, 0.0) + fwd * (0.8 + 1.2 * clampf(spd / 14.0, 0.0, 1.0)) + (pl.global_position - _anchor)
	if _o_look == Vector3.INF or _o_look.distance_to(lr) > 30.0:
		_o_look = lr
	_o_look = _o_look.lerp(lr, 1.0 - exp(-5.0 * dt))
	var target := _anchor + _o_look
	var dir := target - pos
	if dir.length() < 0.1:
		dir = Vector3(0, 0, -1)
	var bas := Basis.looking_at(dir.normalized(), Vector3.UP)
	bas = bas * Basis(Vector3.FORWARD, 0.025 * sin(_t * 0.31))   # horizon qui respire à peine
	_apply(pos, bas, _o_fov)


# --- Source KEYPOINTS -------------------------------------------------------------------

func _duration() -> float:
	return 0.0 if kf.is_empty() else float(kf.back()["t"])


## Pose monde d'un keypoint : {pos, basis, fov, aim}. REL : repère du rider (cap lissé).
func _resolve(k: Dictionary) -> Dictionary:
	var p: Vector3 = k["p"]
	var yaw: float = k["yaw"]
	var pos: Vector3
	if bool(k["rel"]):
		pos = _anchor + Basis(Vector3.UP, _cy) * p
		yaw += _cy
	else:
		pos = p
	return {"pos": pos, "basis": Basis.from_euler(Vector3(float(k["pitch"]), yaw, 0.0)),
			"fov": float(k["fov"]), "aim": bool(k["aim"]), "fstop": float(k.get("fstop", 2.8)),
			"foc": -1.0 if bool(k.get("af", true)) else float(k.get("focus", 8.0))}


func _cam_track(dt: float) -> void:
	var n := kf.size()
	if n == 0:
		_cam_free(dt)
		return
	var dur := _duration()
	var tt := _t
	if _playing and tt > dur:
		if bool(T["loop"]) and dur > 0.01 and not _exporting:
			_t = fmod(_t, dur)
			tt = _t
		elif not _exporting:
			_t = dur
			tt = dur
			_playing = false
			_refresh_play()
	tt = clampf(tt, 0.0, dur)
	var i := 0
	while i < n - 1 and float(kf[i + 1]["t"]) <= tt:
		i += 1
	if i != _last_i:
		if bool(kf[i].get("cut", false)):   # coupe franche : ni flou ni mise au point lissée entre les deux plans
			_have_prev = false
			_foc_snap = true
		_last_i = i
	var pos: Vector3
	var bas: Basis
	var fv: float
	var aim_w: float
	if n == 1 or i >= n - 1 or tt <= float(kf[0]["t"]):
		var r := _resolve(kf[mini(i, n - 1)])
		pos = r["pos"]
		bas = r["basis"]
		fv = r["fov"]
		aim_w = 1.0 if bool(r["aim"]) else 0.0
		_cur_f = float(r["fstop"])
		_cur_foc = float(r["foc"])
	else:
		var ka: Dictionary = kf[i]
		var kb: Dictionary = kf[i + 1]
		var ra := _resolve(ka)
		var rb := _resolve(kb)
		var cut_b := bool(kb.get("cut", false))
		var r0 := _resolve(kf[maxi(i - 1, 0)])
		var r3 := _resolve(kf[mini(i + 2, n - 1)])
		if i == 0 or bool(ka.get("cut", false)):
			r0 = ra     # la tangente ne traverse pas une coupe
		if cut_b or i + 2 >= n or bool(kf[i + 2].get("cut", false)):
			r3 = rb
		var span := maxf(float(kb["t"]) - float(ka["t"]), 0.001)
		var u := 0.0 if cut_b else clampf((tt - float(ka["t"])) / span, 0.0, 1.0)
		var s := smoothstep(0.0, 1.0, u) if bool(ka["ease"]) else u
		var pa: Vector3 = ra["pos"]
		pos = pa.cubic_interpolate(rb["pos"], r0["pos"], r3["pos"], s)
		var qa := Quaternion((ra["basis"] as Basis).orthonormalized())
		var qb := Quaternion((rb["basis"] as Basis).orthonormalized())
		bas = Basis(qa.slerp(qb, s))
		fv = lerpf(float(ra["fov"]), float(rb["fov"]), s)
		aim_w = lerpf(1.0 if bool(ra["aim"]) else 0.0, 1.0 if bool(rb["aim"]) else 0.0, s)
		_cur_f = exp(lerpf(log(maxf(float(ra["fstop"]), 1.0)), log(maxf(float(rb["fstop"]), 1.0)), s))
		var fa: float = ra["foc"]
		var fb: float = rb["foc"]
		if fa < 0.0 and fb < 0.0:
			_cur_foc = -1.0
		else:
			var dh := maxf((_head_pos() - pos).length(), 0.5)
			var da := fa if fa > 0.0 else dh
			var db := fb if fb > 0.0 else dh
			_cur_foc = exp(lerpf(log(da), log(db), s))
	if aim_w > 0.001:
		var at := _anchor + Vector3(0.0, float(T["aim_h"]), 0.0)
		var dir := at - pos
		if dir.length() > 0.2:
			var look := Basis.looking_at(dir.normalized(), Vector3.UP)
			bas = Basis(Quaternion(bas.orthonormalized()).slerp(Quaternion(look), aim_w))
	_apply(pos, bas, fv)


# --- Source POV -------------------------------------------------------------------------

## Vue des yeux du rider : on laisse la vue POV du jeu (camera_rig mode 4) poser la caméra.
func _cam_pov(dt: float) -> void:
	var saved: Variant = camera.get("mode")
	camera.set("mode", 4)
	camera.follow(dt)
	camera.set("mode", saved)
	_cur_foc = -1.0


# --- Source LIBRE -----------------------------------------------------------------------

func _cam_free(dt: float) -> void:
	var bas := Basis.from_euler(Vector3(_fpitch, _fyaw, 0.0))
	if not _exporting or _ex_dur < 0.0:
		var mv := Vector3.ZERO
		if Input.is_physical_key_pressed(KEY_W):
			mv -= bas.z
		if Input.is_physical_key_pressed(KEY_S):
			mv += bas.z
		if Input.is_physical_key_pressed(KEY_D):
			mv += bas.x
		if Input.is_physical_key_pressed(KEY_A):
			mv -= bas.x
		if Input.is_physical_key_pressed(KEY_SPACE):
			mv += Vector3.UP
		if Input.is_physical_key_pressed(KEY_CTRL):
			mv -= Vector3.UP
		if mv.length() > 0.01:
			var sp := _fspeed * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
			_fp += mv.normalized() * sp * dt
	_apply(_fp, bas, _ffov, false)


# --- Tremblé (photographe, main, téléobjectif) -----------------------------------------

## Dérive lente (la visée se promène) + petit tremblement + roulis + léger déplacement.
## Appliqué après la pose de la caméra : il se voit aussi dans le flou de mouvement.
func _shake_apply(dt: float) -> void:
	if not bool(S["on"]):
		return
	if _sk_noise == null:
		_sk_noise = FastNoiseLite.new()
		_sk_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_sk_noise.seed = 4242
		_sk_noise.frequency = 1.0
	_sk_t += dt
	var fq := float(S["freq"])
	var k := 1.0
	if bool(S["zoomk"]):
		k = camera.fov / 60.0   # amplitude constante à l'écran : plus petit angle quand on zoome
	var amp := float(S["amp"]) * k
	var drift := float(S["drift"]) * k
	var t := _sk_t
	var n := _sk_noise
	var yaw := deg_to_rad(drift * n.get_noise_2d(t * 0.35 * fq, 11.0) + amp * n.get_noise_2d(t * 2.4 * fq, 37.0))
	var pit := deg_to_rad(drift * n.get_noise_2d(t * 0.31 * fq, 73.0) + amp * n.get_noise_2d(t * 2.1 * fq, 91.0)
			+ 0.12 * amp * sin(t * 1.3))   # respiration
	var rol := deg_to_rad(float(S["roll"]) * k * n.get_noise_2d(t * 0.6 * fq, 5.0))
	var tf := camera.global_transform
	var bas := tf.basis * Basis.from_euler(Vector3(pit, yaw, rol))
	var cm := float(S["pos"]) * 0.01
	var off := tf.basis * Vector3(n.get_noise_2d(t * 0.9 * fq, 120.0), n.get_noise_2d(t * 0.8 * fq, 150.0), 0.0) * cm
	camera.global_transform = Transform3D(bas.orthonormalized(), tf.origin + off)


# --- Objectif : profondeur de champ -----------------------------------------------------

func _mm_to_fov(mm: float) -> float:
	return rad_to_deg(2.0 * atan(SENSOR_H_MM * 0.5 / mm))


func _fov_to_mm(fov_deg: float) -> float:
	return SENSOR_H_MM * 0.5 / tan(deg_to_rad(fov_deg) * 0.5)


func _head_pos() -> Vector3:
	var pl: Node = main.player
	var h: Vector3 = pl.global_position + Vector3(0, 1.4, 0)
	if pl.rider != null and pl.rider.visible and pl.rider.has_method("head_global"):
		h = pl.rider.head_global()
	return h


## Vraie profondeur de champ (hyperfocale du 24x36), traduite en flou proche / lointain Godot.
func _lens_apply(dt: float) -> void:
	if not bool(L["on"]):
		if _attr != null:
			camera.attributes = _saved["attributes"]
			_attr = null
		_dof_zone = Vector2.ZERO
		return
	if _attr == null:
		# on part des réglages du jeu (exposition automatique, sensibilité) : une caméra neuve les
		# perdrait et l'image de la prise serait bien plus sombre et contrastée que dans le jeu
		var ga := _saved["attributes"] as CameraAttributesPractical
		_attr = (ga.duplicate() as CameraAttributesPractical) if ga != null else CameraAttributesPractical.new()
		camera.attributes = _attr
		RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, false)
		_foc_snap = true
		_dof_shape = ""
	var shp := String(L["shape"])
	if shp != _dof_shape:
		_dof_shape = shp
		RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(
				RenderingServer.DOF_BOKEH_HEXAGON if shp == "hex" else RenderingServer.DOF_BOKEH_CIRCLE)
	var fmm := _fov_to_mm(camera.fov)
	var tf := camera.global_transform
	var tgt: float
	if _cur_foc < 0.0:
		tgt = clampf((_head_pos() - tf.origin).dot(-tf.basis.z), 0.3, 800.0)
	else:
		tgt = clampf(_cur_foc, 0.3, 800.0)
	if _foc_snap:
		_foc_s = tgt
		_foc_snap = false
	else:
		_foc_s = exp(lerpf(log(_foc_s), log(tgt), 1.0 - exp(-14.0 * dt)))
	var n := clampf(_cur_f, 1.0, 32.0)
	var d := _foc_s * 1000.0
	var hyp := fmm * fmm / (n * COC_MM) + fmm
	var near := d * (hyp - fmm) / (hyp + d - 2.0 * fmm) / 1000.0
	_attr.dof_blur_near_enabled = near > 0.05
	_attr.dof_blur_near_distance = near
	_attr.dof_blur_near_transition = clampf((_foc_s - near) * 1.2, 0.05, maxf(near, 0.06))
	var far := -1.0
	if d < hyp:
		far = d * (hyp - fmm) / (hyp - d) / 1000.0
		_attr.dof_blur_far_enabled = true
		_attr.dof_blur_far_distance = far
		_attr.dof_blur_far_transition = maxf((far - _foc_s) * 1.5, 0.2)
	else:
		_attr.dof_blur_far_enabled = false
	# au-delà de ~0,08 le flou lointain de Godot bave sur le sujet net
	_attr.dof_blur_amount = clampf(0.045 * (2.0 / n) * sqrt(fmm / 50.0) * float(L["bokeh"]), 0.004, 0.1)
	_dof_zone = Vector2(near, far)


# --- Flou de mouvement ------------------------------------------------------------------

func _post_blur_off() -> void:
	var pm: ShaderMaterial = main.post_mat
	if pm != null:
		pm.set_shader_parameter("mb_on", 0.0)


## Vitesse apparente du fond : rotation de la caméra (orbite autour du rider = le fond file),
## plus la dilatation due à l'approche du rider. Le rider (centre) reste net.
func _blur_update(dt: float) -> void:
	var pm: ShaderMaterial = main.post_mat
	if pm == null:
		return
	if not bool(M["on"]):
		pm.set_shader_parameter("mb_on", 0.0)
		_have_prev = false
		return
	var tf := camera.global_transform
	var vs := get_viewport_rect().size
	var asp := vs.x / maxf(vs.y, 1.0)
	var rel := tf.origin - _anchor
	if _have_prev and dt > 0.0001:
		var d := _prev_basis.inverse() * tf.basis
		var e := d.get_euler()
		var kk := 1.0 / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
		var v := Vector2(e.y * kk / asp, e.x * kk) / dt
		var fwd := -tf.basis.z
		var dist := maxf((tf.origin - (_anchor + Vector3(0.0, 1.0, 0.0))).length(), 1.5)
		var z := ((rel - _prev_rel) / dt).dot(fwd) / dist
		var lk := 1.0 - exp(-dt / maxf(float(M["smooth"]), 0.01))
		_mv = _mv.lerp(v, lk)
		_mz = lerpf(_mz, z, lk)
	_prev_basis = tf.basis
	_prev_rel = rel
	_have_prev = true
	var shut := float(M["shutter"]) / 360.0 / float(F["fps"]) * float(M["gain"])
	var vec := _mv * shut
	if vec.length() > 0.12:
		vec = vec.normalized() * 0.12
	var zoom := clampf(_mz * float(M["zoom"]) * shut, -0.2, 0.2)
	var ctr := Vector2(0.5, 0.5)
	var subj := _anchor + Vector3(0.0, 1.0, 0.0)
	if not camera.is_position_behind(subj):
		var sp := camera.unproject_position(subj)
		ctr = Vector2(sp.x / maxf(vs.x, 1.0), sp.y / maxf(vs.y, 1.0))
	pm.set_shader_parameter("mb_on", 1.0)
	pm.set_shader_parameter("mb_vec", vec)
	pm.set_shader_parameter("mb_zoom", zoom)
	pm.set_shader_parameter("mb_center", ctr)
	pm.set_shader_parameter("mb_sharp", float(M["sharp"]))
	pm.set_shader_parameter("mb_soft", float(M["soft"]))
	pm.set_shader_parameter("mb_n", int(M["n"]))


# --- Cadrage ----------------------------------------------------------------------------

## Cadre dans le repère de l'écran (unités du Control).
func _crop_units(vs: Vector2) -> Rect2:
	if not bool(F["on"]):
		return Rect2(Vector2.ZERO, vs)
	var asp: float = FRAMES[String(F["fmt"])]
	var w := minf(vs.x, vs.y * asp)
	var h := w / asp
	var x := (vs.x - w) * (0.5 + 0.5 * float(F["x"]))
	return Rect2(x, (vs.y - h) * 0.5, w, h)


func _crop_px() -> Rect2:
	var vs := get_viewport_rect().size
	var tex := Vector2(get_viewport().get_texture().get_size())
	var r := _crop_units(vs)
	var k := Vector2(tex.x / maxf(vs.x, 1.0), tex.y / maxf(vs.y, 1.0))
	return Rect2(r.position * k, r.size * k)


func _out_size(cr: Rect2) -> Vector2i:
	if not bool(F["on"]) or cr.size.y < 1.0:
		return Vector2i.ZERO
	var asp := cr.size.x / cr.size.y
	var w := int(cr.size.x)
	match String(F["out"]):
		"1080":
			w = 1080
		"720":
			w = 720
		"h1920":
			w = int(round(1920.0 * asp))   # TikTok : 1920 px de haut garantis (1080x1920 en 9:16)
		"h1440":
			w = int(round(1440.0 * asp))   # YouTube 16:9 : 2560x1440
	var h := int(round(float(w) / asp))
	return Vector2i(w & ~1, h & ~1)


## `ov` : le Control qui émet le signal draw (pas `_overlay`, qui peut déjà être le nouveau après un _build()).
func _draw_overlay(ov: Control) -> void:
	if _exporting:
		return
	var vs := get_viewport_rect().size
	var fh := UITheme.font_hud()
	if bool(F["on"]):
		var r := _crop_units(vs)
		var dark := Color(0, 0, 0, 0.62)
		ov.draw_rect(Rect2(0, 0, r.position.x, vs.y), dark)
		ov.draw_rect(Rect2(r.end.x, 0, vs.x - r.end.x, vs.y), dark)
		ov.draw_rect(Rect2(r.position.x, 0, r.size.x, r.position.y), dark)
		ov.draw_rect(Rect2(r.position.x, r.end.y, r.size.x, vs.y - r.end.y), dark)
		ov.draw_rect(r, Color(1, 1, 1, 0.55), false, 2.0)
		if bool(F["grid"]):
			var gc := Color(1, 1, 1, 0.22)
			for i in [1, 2]:
				var fx := r.position.x + r.size.x * float(i) / 3.0
				var fy := r.position.y + r.size.y * float(i) / 3.0
				ov.draw_line(Vector2(fx, r.position.y), Vector2(fx, r.end.y), gc, 1.0)
				ov.draw_line(Vector2(r.position.x, fy), Vector2(r.end.x, fy), gc, 1.0)
		ov.draw_string(fh, Vector2(r.position.x + 10.0, r.position.y + 24.0 * _s), String(F["fmt"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, roundi(18 * _s), Color(1, 1, 1, 0.7))
	var txt := "t %.1f s" % _t
	if src == "track" and not kf.is_empty():
		txt += " / %.1f s" % _duration()
	ov.draw_string(fh, Vector2(0, vs.y - 18.0 * _s), txt, HORIZONTAL_ALIGNMENT_CENTER, vs.x,
			roundi(18 * _s), Color(1, 1, 1, 0.75))


# --- Export -----------------------------------------------------------------------------

func _export_start() -> void:
	if _exporting:
		_export_stop()
		return
	if src == "track" and kf.size() < 2:
		_msg("Il faut au moins 2 keypoints pour exporter une piste")
		return
	var rec: Control = main.rec
	if rec == null or rec.recording:
		_msg("Un enregistrement est déjà en cours (B pour l'arrêter)")
		return
	_ex_dur = -1.0
	if src == "track":
		_ex_dur = _duration() + END_TAIL
	elif src == "orbit" or src == "pov":
		_ex_dur = float(O["dur"])
	_exporting = true
	_ex_phase = 1
	_ex_t = 0.0
	_t = 0.0
	_playing = false
	_o_ready = false
	_root.visible = false
	_overlay.visible = false
	if bool(F["hq"]):
		_direct_begin()
		var vp := get_viewport()
		# phares et îles au loin qui tremblent (remi, 1er janv.) : 3D calculée 1,5 fois plus grande puis réduite.
		# Seulement jusqu'au 1080p : au-delà, trop lourd pour une prise avec le son
		var vs := Vector2(get_window().content_scale_size) if not _win_saved.is_empty() else get_viewport_rect().size
		vp.scaling_3d_scale = 1.5 if vs.x * vs.y < 2.2e6 else 1.0
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		main.perf.hold = true   # sinon la résolution dynamique reprend la main pendant la prise
	main.paused = false
	_run_state(true)
	_rec_bar_show()
	_fill()


## Qualité max : tout le jeu est rendu à la taille de la vidéo (1080x1920 en TikTok) au lieu de filmer une
## bande de 900x1600 de l'écran et de l'agrandir. Plus net, et la carte graphique ne calcule pas les côtés
## hors cadre. Seulement si le cadre prend toute la hauteur de l'écran, centré : même champ de vision.
func _direct_begin() -> void:
	var vs := get_viewport_rect().size
	var r := _crop_units(vs)
	if not bool(F["on"]) or absf(float(F["x"])) > 0.001 or r.size.y < vs.y - 1.0:
		return
	var w := get_window()
	_win_saved = [w.content_scale_mode, w.content_scale_aspect, w.content_scale_size]
	var px := _out_size(_crop_px())
	w.content_scale_size = px
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT


func _direct_end() -> void:
	if _win_saved.is_empty():
		return
	var w := get_window()
	w.content_scale_mode = _win_saved[0]
	w.content_scale_aspect = _win_saved[1]
	w.content_scale_size = _win_saved[2]
	_win_saved.clear()


## Compteur + ARRÊTER pendant la prise : seulement si le coin haut gauche est hors du cadre filmé.
func _rec_bar_show() -> void:
	if _rec_bar == null:
		return
	var r := _crop_units(get_viewport_rect().size)
	_rec_bar.visible = _exporting and bool(F["on"]) and r.position.x > 360.0 * _s


## Prise verrouillée : le temps du Studio avance de 1/30 s par image rendue, et le temps du jeu est
## réglé pour que son delta vaille aussi ~1/30 s (le jeu tourne au ralenti si le PC est lent).
## Encodage en retard ou fin de prise : le temps est quasi figé, aucune image n'est perdue.
func _lock_step(rec: Control) -> float:
	var now := Time.get_ticks_usec()
	var real := FRAME_DT if _lk_last == 0 else minf(float(now - _lk_last) / 1e6, 0.5)
	_lk_last = now
	_lk_real = real if _lk_real <= 0.0 else lerpf(_lk_real, real, 0.2)
	rec.hold = _ex_end
	if rec.can_take() and not _ex_end:
		Engine.time_scale = clampf(FRAME_DT / maxf(_lk_real, 0.001) * rec.sync_gain(), 0.05, 1.1)
		return FRAME_DT
	Engine.time_scale = 0.05
	return 0.0


func _export_tick(dt: float) -> void:
	_ex_t += dt
	var rec: Control = main.rec
	if _ex_phase == 1:
		if _ex_t >= PRE_ROLL:
			var cr := _crop_px()
			rec.crop_px = cr if bool(F["on"]) else Rect2()
			rec.out_size = _out_size(cr)
			rec.FPS = 30
			rec.jpg_q = 0.95
			rec.quiet = true
			rec.locked = bool(F["locked"])
			_ex_end = false
			_lk_last = 0
			_lk_real = 0.0
			if not rec.start():
				_export_stop()
				return
			_ex_phase = 2
			_ex_t = 0.0
			_t = 0.0
			_playing = true
		return
	if _ex_phase == 2:
		if not rec.recording:
			_export_stop()
		elif bool(rec.locked):
			if _ex_end:
				_lk_wait += 1
				if rec.idle() or _lk_wait > 300:
					_export_stop()
			elif _ex_dur >= 0.0 and _ex_t >= _ex_dur:
				_ex_end = true
				_lk_wait = 0
		elif _ex_dur >= 0.0 and _ex_t >= _ex_dur:
			_export_stop()


func _export_stop() -> void:
	if not _exporting:
		return
	var rec: Control = main.rec
	_exporting = false
	_ex_phase = 0
	_ex_end = false
	if _rec_bar != null:
		_rec_bar.visible = false
	Engine.time_scale = 1.0
	var vid := ""
	if rec != null:
		if rec.recording:
			rec.stop()
		vid = String(rec.get("_path"))
		rec.crop_px = Rect2()
		rec.out_size = Vector2i.ZERO
		rec.FPS = 30
		rec.jpg_q = 0.92
		rec.quiet = false
		rec.locked = false
		rec.hold = false
	main.perf.hold = false
	_direct_end()
	main._apply_quality()
	main.paused = true
	_run_state(false)
	_root.visible = _panel_on
	_overlay.visible = true
	_playing = false
	_t = 0.0
	_refresh_play()
	_fill()
	if vid != "":
		_msg("Vidéo enregistrée : %s (dans Vidéos/WINDCHASERS)" % vid.get_file())
	else:
		_msg("Export terminé : la vidéo est dans Vidéos/WINDCHASERS")
	_mp4_launch(vid)


func _run_state(on: bool) -> void:
	_running = on
	if _run_btn != null:
		_run_btn.set_pressed_no_signal(on)
		_run_btn.text = "JEU EN MARCHE (cliquer pour pause)" if on else "JEU EN PAUSE (cliquer pour lancer le jeu)"


# --- Keypoints --------------------------------------------------------------------------

func _pose_now() -> Dictionary:
	var tf := _pre_shake if bool(S["on"]) else camera.global_transform
	var e := tf.basis.get_euler()
	return {"pos": tf.origin, "yaw": e.y, "pitch": e.x, "fov": camera.fov}


func _make_kf(t: float, rel: bool, pose: Dictionary, aim := false) -> Dictionary:
	var pos: Vector3 = pose["pos"]
	var yaw: float = pose["yaw"]
	var p := pos
	if rel:
		p = Basis(Vector3.UP, _cy).inverse() * (pos - _anchor)
		yaw = wrapf(yaw - _cy, -PI, PI)
	return {"t": t, "rel": rel, "p": p, "yaw": yaw, "pitch": float(pose["pitch"]),
			"fov": float(pose["fov"]), "aim": aim, "ease": true,
			"fstop": float(L["fstop"]), "focus": float(L["focus"]), "af": bool(L["af"])}


func _sort_kf() -> void:
	kf.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))


func _add_kf(rel: bool) -> void:
	var t := 0.0
	if not kf.is_empty():
		t = _duration() + float(T["step"])
	var k := _make_kf(t, rel, _pose_now())
	kf.append(k)
	_sort_kf()
	sel = kf.size() - 1
	_changed()
	_fill()
	_msg("Keypoint %d ajouté à %.1f s (%s)" % [sel + 1, t, "relatif au rider" if rel else "absolu"])


func _update_kf() -> void:
	if sel < 0 or sel >= kf.size():
		return
	var old: Dictionary = kf[sel]
	var k := _make_kf(float(old["t"]), bool(old["rel"]), _pose_now(), bool(old["aim"]))
	k["ease"] = old["ease"]
	k["fstop"] = old.get("fstop", 2.8)
	k["focus"] = old.get("focus", 8.0)
	k["af"] = old.get("af", true)
	kf[sel] = k
	_changed()
	_fill()
	_msg("Keypoint %d mis à jour avec la caméra actuelle" % (sel + 1))


func _convert_kf() -> void:
	if sel < 0 or sel >= kf.size():
		return
	var old: Dictionary = kf[sel]
	var r := _resolve(old)
	var e: Vector3 = (r["basis"] as Basis).get_euler()
	var k := _make_kf(float(old["t"]), not bool(old["rel"]), {"pos": r["pos"], "yaw": e.y, "pitch": e.x, "fov": r["fov"]}, bool(old["aim"]))
	k["ease"] = old["ease"]
	k["fstop"] = old.get("fstop", 2.8)
	k["focus"] = old.get("focus", 8.0)
	k["af"] = old.get("af", true)
	kf[sel] = k
	_changed()
	_fill()


func _goto_kf() -> void:
	if sel < 0 or sel >= kf.size():
		return
	var r := _resolve(kf[sel])
	var e: Vector3 = (r["basis"] as Basis).get_euler()
	_fp = r["pos"]
	_fyaw = e.y
	_fpitch = e.x
	_ffov = float(r["fov"])
	_set_src("free")


func _delete_kf() -> void:
	if sel < 0 or sel >= kf.size():
		return
	kf.remove_at(sel)
	sel = mini(sel, kf.size() - 1)
	_changed()
	_fill()


func _select_kf(i: int) -> void:
	sel = i
	if src == "track" and i >= 0 and i < kf.size():
		_t = float(kf[i]["t"])
		_playing = false
	_fill()


# --- Interface --------------------------------------------------------------------------

func _build() -> void:
	for c in get_children():
		c.queue_free()
	var s := _s
	var th := UITheme.make(s)
	# boutons plus fins que dans les menus (panneau dense) : marges réduites, texte 15 px
	SetupPanel.style_buttons(th, s, ["Button", "AccentButton"], 0.55)
	for bt in ["Button", "AccentButton"]:
		th.set_font_size("font_size", bt, roundi(15 * s))
	SetupPanel.style_sliders(th, s)
	theme = th

	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay.bind(_overlay))
	add_child(_overlay)

	_root = Panel.new()
	# même fond et même filet que les autres interfaces (menus, réglages)
	_root.add_theme_stylebox_override("panel", UITheme.panel_box(s, UITheme.NIGHT_DEEP))
	_root.anchor_top = 0.0
	_root.anchor_bottom = 1.0
	_root.offset_left = 0.0
	_root.offset_right = PANEL_W * s
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = _panel_on
	add_child(_root)

	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, roundi(18 * s))
	_root.add_child(mc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(8 * s))
	mc.add_child(v)

	var title := Label.new()
	title.text = "STUDIO MODE"
	title.add_theme_font_override("font", UITheme.font_title(1))
	title.add_theme_font_size_override("font_size", roundi(38 * s))
	v.add_child(title)
	var hint := Label.new()
	hint.text = "Échap : quitter.  Ctrl+K : vidéo.  Ctrl+P : photo.  H : masquer le panneau."
	hint.add_theme_font_size_override("font_size", roundi(15 * s))
	hint.modulate = Color(1, 1, 1, 0.6)
	v.add_child(hint)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", roundi(6 * s))
	var tgrp := ButtonGroup.new()
	for td in [["photo", "PHOTO"], ["video", "VIDÉO"]]:
		var tb := Button.new()
		tb.text = String(td[1])
		tb.toggle_mode = true
		tb.button_group = tgrp
		tb.button_pressed = tab == String(td[0])
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid := String(td[0])
		tb.pressed.connect(func() -> void: set_tab(tid))
		tabs.add_child(tb)
	v.add_child(tabs)

	_run_btn = _tog("", _running, func(on: bool) -> void:
		_run_state(on)
		main.paused = not on
		get_viewport().gui_release_focus())
	v.add_child(_run_btn)
	_run_state(_running)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", roundi(5 * s))
	sc.add_child(_body)

	_state_lbl = Label.new()
	_state_lbl.add_theme_font_size_override("font_size", roundi(16 * s))
	_state_lbl.modulate = Color(1, 1, 1, 0.85)
	v.add_child(_state_lbl)
	_toast_lbl = Label.new()
	_toast_lbl.add_theme_font_size_override("font_size", roundi(16 * s))
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_lbl.modulate = Color(1, 1, 1, 0.85)
	v.add_child(_toast_lbl)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", roundi(6 * s))
	v.add_child(foot)
	_export_btn = _btn("", (func() -> void: _main_action()), true)
	_export_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_export_btn)
	var bq := _btn("QUITTER", func() -> void: close())
	bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(bq)

	# pendant la prise : seulement un compteur et ARRÊTER, en haut à gauche (hors cadre si possible)
	_rec_bar = PanelContainer.new()
	_rec_bar.add_theme_stylebox_override("panel", UITheme.panel_box(s, UITheme.NIGHT_DEEP))
	_rec_bar.position = Vector2(16.0 * s, 16.0 * s)
	_rec_bar.visible = false
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", roundi(12 * s))
	_rec_lbl = Label.new()
	_rec_lbl.add_theme_font_override("font", UITheme.font_num())
	_rec_lbl.add_theme_font_size_override("font_size", roundi(18 * s))
	rh.add_child(_rec_lbl)
	rh.add_child(_btn("ARRÊTER", func() -> void: _export_stop(), true))
	_rec_bar.add_child(rh)
	add_child(_rec_bar)


func _btn(text: String, cb: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if accent:
		b.theme_type_variation = "AccentButton"
	b.pressed.connect(cb)
	return b


func _tog(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	b.toggled.connect(cb)
	return b


func _hdr(text: String) -> void:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8 * _s)
	_body.add_child(sp)
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", UITheme.font_title(1))
	l.add_theme_font_size_override("font_size", roundi(21 * _s))
	l.modulate = Color(1, 1, 1, 0.9)
	_body.add_child(l)


func _small(text: String, alpha := 0.6) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", roundi(15 * _s))
	l.modulate = Color(1, 1, 1, alpha)
	_body.add_child(l)
	return l


## Boutons exclusifs : opts = [[id, libellé], ...], cb(id).
func _seg(opts: Array, cur: String, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", roundi(6 * _s))
	var grp := ButtonGroup.new()
	for o in opts:
		var b := Button.new()
		b.text = String(o[1])
		b.toggle_mode = true
		b.button_group = grp
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = String(o[0]) == cur
		b.pressed.connect(cb.bind(String(o[0])))
		hb.add_child(b)
	_body.add_child(hb)


## Curseur « libellé / valeur ». cb(valeur) ; ne reconstruit pas le panneau.
func _sl(label: String, val: float, lo: float, hi: float, stp: float, unit: String, cb: Callable, fmt := "%.1f", expo := false) -> HSlider:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var top := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", roundi(16 * _s))
	l.clip_text = true
	top.add_child(l)
	var vl := Label.new()
	vl.text = (fmt % val) + unit
	vl.add_theme_font_size_override("font_size", roundi(16 * _s))
	top.add_child(vl)
	box.add_child(top)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = stp
	sl.exp_edit = expo
	sl.value = val
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(x: float) -> void:
		vl.text = (fmt % x) + unit
		cb.call(x)
		_changed())
	box.add_child(sl)
	_body.add_child(box)
	return sl


func _set_src(id: String) -> void:
	if id == "free" and src != "free":
		var p := _pose_now()
		_fp = p["pos"]
		_fyaw = p["yaw"]
		_fpitch = p["pitch"]
		_ffov = p["fov"]
	src = id
	_o_ready = false
	_have_prev = false
	_playing = id != "free"
	_changed()
	_fill()


func _fill() -> void:
	if _body == null:
		return
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_play_btn = null
	_tl = null
	_tl_lbl = null
	if tab == "photo":
		_fill_photo_simple()
		_sec("AVANCÉ : caméra (orbite, libre) et mode photo complet", "padv", _fill_photo_adv, false)
		_sec("AVANCÉ : heure et météo", "world", _fill_world, false)
		_sec("AVANCÉ : objectif et profondeur de champ", "lens", _fill_lens, false)
		_sec("AVANCÉ : cadre, qualité", "frame2", _fill_frame_adv, false)
	else:
		_fill_video_simple()
		_sec("AVANCÉ : prise de vue, plans prêts", "plan", _fill_source_plan, false)
		_sec("AVANCÉ : presets 1 minute", "tpl60", (func() -> void: _fill_templates(16, 26)), false)
		_sec("AVANCÉ : réglages de chaque plan", "shots", _fill_shots, false)
		_sec("AVANCÉ : heure et météo", "world", _fill_world, false)
		_sec("AVANCÉ : format, grain, MP4, prise lisse", "frame", _fill_frame, false)
		_sec("AVANCÉ : keypoints, orbite, caméra libre", "adv", _fill_cam_adv, false)
		_sec("AVANCÉ : objectif et profondeur de champ", "lens", _fill_lens, false)
		_sec("AVANCÉ : tremblé", "shake", _fill_shake, false)
		_sec("AVANCÉ : flou de mouvement", "blur", _fill_blur, false)
		_sec("AVANCÉ : cadre, qualité", "frame2", _fill_frame_adv, false)
	_refresh_play()
	if _export_btn != null:
		if tab == "photo":
			_export_btn.text = "PRENDRE LA PHOTO"
		elif _exporting:
			_export_btn.text = "ARRÊTER"
		else:
			_export_btn.text = "DÉMARRER / ARRÊTER LA PRISE" if src == "free" else "ENREGISTRER"


# --- STUDIO MODE : onglets, vidéo en un clic, photo -------------------------------------

## PHOTO = l'ancien mode photo complet (photo_mode.gd) : on ferme le Studio puis on l'ouvre.
func _go_photo() -> void:
	if not active or _exporting or _photo_busy:
		return
	var m := main
	var fp: bool = bool(m.get("_studio_from_pause"))
	close()
	m.call_deferred("_open_photo", fp)


func set_tab(t: String) -> void:
	if t == "photo":
		_go_photo()
		return
	if not active or _exporting or t == tab:
		return
	tab = t
	_build()
	_fill()
	_enter_tab()


## Prépare l'onglet courant (appelé à l'ouverture et à chaque changement d'onglet).
func _enter_tab() -> void:
	if tab == "photo":
		if not _in_photo:
			_in_photo = true
			_o_shots_saved = bool(O["shots"])
			_src_saved = src
		O["shots"] = false
		if src == "track" or src == "pov":
			src = "orbit"
		_o_ready = false
		_have_prev = false
		_playing = src != "free"
		_photo_apply()
	else:
		if _in_photo:
			_in_photo = false
			O["shots"] = _o_shots_saved
			src = _src_saved
			_o_ready = false
			_have_prev = false
			_playing = src != "free"
		_apply_clip_format()
		if src == "track" and kf.size() < 2:
			_pick_style(int(STYLES[0][1]))
	_fill()


func _main_action() -> void:
	if tab == "photo":
		_photo_shot()
	else:
		_record_simple()


func _fill_video_simple() -> void:
	_small("POUR OÙ ?", 0.9)
	_seg([["tiktok", "TIKTOK 9:16"], ["youtube", "YOUTUBE 16:9"]], _clip_fmt, func(id: String) -> void:
		_clip_fmt = id
		_apply_clip_format()
		_fill())
	_small("STYLE DE CLIP", 0.9)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", roundi(6 * _s))
	grid.add_theme_constant_override("v_separation", roundi(6 * _s))
	for st in STYLES:
		var idx := int(st[1])
		var b := Button.new()
		b.text = String(st[0])
		b.toggle_mode = true
		b.button_pressed = _style_sel == idx
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = String(TPL_INFO[idx])
		b.pressed.connect(func() -> void: _pick_style(idx))
		grid.add_child(b)
	_body.add_child(grid)
	if _style_sel >= 0:
		_small(String(TPL_INFO[_style_sel]), 0.6)
	_sl("DURÉE", _clip_dur, 3.0, 180.0, 1.0, " s", (func(x: float) -> void: _clip_dur = x), "%.0f")
	_small("ENREGISTRER lance le jeu et filme tout seul. Tu peux piloter pendant la prise. Échap ou ARRÊTER pour finir.", 0.55)


func _apply_clip_format() -> void:
	F["on"] = true
	F["x"] = 0.0
	F["fps"] = 30
	if _clip_fmt == "tiktok":
		F["fmt"] = "9:16"
		F["out"] = "h1920"
	else:
		F["fmt"] = "16:9"
		F["out"] = "h1440"


## Charge un style de clip (enchaînement de plans) au format choisi, étiré à la durée voulue.
func _pick_style(idx: int) -> void:
	_style_sel = idx
	_apply_template(idx)
	_apply_clip_format()
	if idx == 16:
		_clip_dur = 60.0
	_fit_duration(_clip_dur)
	_fill()


## Étire ou resserre la piste (ou la prise d'orbite / POV) pour que la vidéo dure `dur` secondes.
func _fit_duration(dur: float) -> void:
	if src == "track" and kf.size() >= 2:
		var d0 := _duration()
		if d0 > 0.01:
			var r := maxf(dur - END_TAIL, 1.0) / d0
			for k in kf:
				k["t"] = float(k["t"]) * r
	elif src == "orbit" or src == "pov":
		O["dur"] = dur


func _record_simple() -> void:
	if _exporting:
		_export_stop()
		return
	if src == "track" and kf.size() < 2:
		_pick_style(int(STYLES[0][1]))
	if src != "free":
		_fit_duration(_clip_dur)
	_export_start()


func _fill_photo_simple() -> void:
	_small("FORMAT", 0.9)
	_seg([["9:16", "PORTRAIT 9:16"], ["16:9", "PAYSAGE 16:9"]], _ph_fmt, func(id: String) -> void:
		_ph_fmt = id
		_photo_apply())
	_small("AMBIANCE", 0.9)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", roundi(6 * _s))
	for md in [["APRÈS-MIDI", 0], ["COUCHER", 4], ["MIDI", 3]]:
		var m := int(md[1])
		var b := _btn(String(md[0]), func() -> void:
			main.sky.set_moment(m)
			_msg("Ambiance changée"))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(b)
	_body.add_child(hb)
	var cb_blur := func(x: float) -> void:
		_ph_blur = x
		_photo_apply()
	_sl("FLOU D'ARRIÈRE-PLAN", _ph_blur, 0.0, 1.0, 0.05, "", cb_blur, "%.2f")
	var cb_zoom := func(x: float) -> void:
		_ph_mm = x
		_photo_apply()
	_sl("ZOOM", _ph_mm, 14.0, 300.0, 1.0, " mm", cb_zoom, "%.0f", true)
	_small("PRENDRE LA PHOTO enregistre l'image du cadre dans Images/WINDCHASERS.", 0.55)


func _fill_photo_adv() -> void:
	_small("Caméra", 0.6)
	_seg([["orbit", "ORBITE"], ["free", "LIBRE"]], src, func(id: String) -> void:
		_set_src(id)
		_photo_apply())
	if src == "free":
		_small("ZQSD (ou WASD) : avancer. Espace : monter. Ctrl : descendre. Maj : rapide. Clic droit + souris : regarder. Molette : vitesse.")
	else:
		_play_row()
		_sl("Vitesse de l'orbite", float(O["speed"]), 0.0, 20.0, 0.1, " °/s", (func(x: float) -> void: O["speed"] = x), "%.1f")
		_sl("Distance", float(O["dist"]), 2.0, 60.0, 0.5, " m", (func(x: float) -> void: O["dist"] = x), "%.1f")
	var bf := _btn("MODE PHOTO COMPLET (réglages détaillés)", func() -> void:
		var m := main
		close()
		m.call_deferred("_open_photo", false))
	_body.add_child(bf)


## Applique les réglages simples de l'onglet PHOTO (cadre, focale, flou).
func _photo_apply() -> void:
	F["on"] = true
	F["fmt"] = _ph_fmt
	F["x"] = 0.0
	if src == "free":
		_ffov = _mm_to_fov(_ph_mm)
	else:
		O["fov"] = _mm_to_fov(_ph_mm)
	L["on"] = _ph_blur > 0.02
	L["fstop"] = 16.0 * pow(1.4 / 16.0, _ph_blur)
	_changed()


func _photo_shot() -> void:
	if _photo_busy or _exporting:
		return
	_photo_busy = true
	var vis := _root.visible
	var ov := _overlay.visible
	_root.visible = false
	_overlay.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var cr := _crop_px()
	if bool(F["on"]) and cr.size.x > 8.0 and cr.size.y > 8.0:
		img = img.get_region(Rect2i(cr))
	var path := ""
	if main.photo != null:
		path = String(main.photo._save(img))
	if is_instance_valid(_root):
		_root.visible = _panel_on if vis else false
		_overlay.visible = ov
	_photo_busy = false
	if path != "":
		_msg("Photo enregistrée : " + path)
	else:
		_msg("Impossible d'enregistrer la photo")


## Section repliable : l'en-tête est un bouton, le contenu n'est construit que si elle est ouverte.
func _sec(title: String, key: String, fill: Callable, def_open: bool) -> void:
	var is_open: bool = bool(_open.get(key, def_open))
	var hb := _btn(("-  " if is_open else "+  ") + title, func() -> void:
		_open[key] = not is_open
		_fill())
	hb.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hb.add_theme_font_size_override("font_size", roundi(16 * _s))
	_body.add_child(hb)
	if not is_open:
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(5 * _s))
	var keep := _body
	_body = box
	fill.call()
	_body = keep
	_body.add_child(box)


## Curseur de durée de la vidéo : pistes de keypoints (les temps sont étirés ou resserrés) et prises ORBITE/POV.
func _fill_duration() -> void:
	if src == "track" and kf.size() >= 2:
		var d0 := _duration()
		var t0s: Array = []
		for k in kf:
			t0s.append(float(k["t"]))
		var cb := func(x: float) -> void:
			var r := maxf(x - END_TAIL, 1.0) / maxf(d0, 0.1)
			for i in kf.size():
				kf[i]["t"] = float(t0s[i]) * r
		_sl("Durée de la vidéo (étire ou resserre tout le mouvement)", d0 + END_TAIL, 3.0, 180.0, 0.5, " s", cb, "%.1f")
	elif src == "orbit" or src == "pov":
		_sl("Durée de la vidéo", float(O["dur"]), 3.0, 180.0, 0.5, " s", (func(x: float) -> void: O["dur"] = x), "%.1f")


func _fill_source_plan() -> void:
	_seg([["track", "PLANS"], ["orbit", "ORBITE AUTO"], ["pov", "POV"], ["free", "LIBRE"]], src, _set_src)
	_fill_duration()
	if src == "pov":
		_fill_pov()
	elif src == "orbit":
		_small("La caméra tourne autour du rider et change de plan toute seule. Réglages dans AVANCÉ.")
		_play_row()
	elif src == "free":
		_small("Caméra libre : réglages dans AVANCÉ.")
	_fill_templates()
	if src == "track":
		_play_row()


func _fill_cam_adv() -> void:
	match src:
		"orbit":
			_fill_orbit()
		"track":
			_fill_track()
		"pov":
			_small("Le POV n'a pas d'autres réglages.")
		_:
			_fill_free()


# --- Plans (suites de keypoints séparées par des coupes) -----------------------------------

func _shots() -> Array:
	var out: Array = []
	if kf.is_empty():
		return out
	var s0 := 0
	for i in range(1, kf.size()):
		if bool(kf[i].get("cut", false)):
			out.append([s0, i - 1])
			s0 = i
	out.append([s0, kf.size() - 1])
	return out


func _fill_shots() -> void:
	var sh := _shots()
	if src != "track" or sh.is_empty():
		_small("Choisis un plan prêt dans 1 : chaque plan aura ici sa focale, sa distance et son flou.")
		_sl("Flou de mouvement (toute la vidéo)", float(M["shutter"]) if bool(M["on"]) else 0.0, 0.0, 360.0, 5.0, " °",
				_set_motion_blur, "%.0f")
		return
	_shot_sel = clampi(_shot_sel, 0, sh.size() - 1)
	var opts: Array = []
	for i in sh.size():
		opts.append([str(i), "PLAN %d" % (i + 1)])
	_seg(opts, str(_shot_sel), func(id: String) -> void:
		_shot_sel = int(id)
		_goto_shot(int(id))
		_fill())
	var a: int = sh[_shot_sel][0]
	var z: int = sh[_shot_sel][1]
	var t0 := float(kf[a]["t"])
	var t1 := float(kf[z]["t"])
	if _shot_sel + 1 < sh.size():
		t1 = float(kf[int(sh[_shot_sel + 1][0])]["t"])
	_small("Plan %d : de %.1f s à %.1f s" % [_shot_sel + 1, t0, t1], 0.6)
	var mm0: Array = []
	var mean_mm := 0.0
	var p0: Array = []
	var mean_d := 0.0
	var all_rel := true
	var mean_f := 0.0
	for i in range(a, z + 1):
		var k: Dictionary = kf[i]
		var mm := clampf(_fov_to_mm(float(k["fov"])), 12.0, 800.0)
		mm0.append(mm)
		mean_mm += mm
		var pp: Vector3 = k["p"]
		p0.append(pp)
		mean_d += pp.length()
		if not bool(k["rel"]):
			all_rel = false
		mean_f += float(k.get("fstop", 2.8))
	var n := float(z - a + 1)
	mean_mm /= n
	mean_d /= n
	mean_f /= n
	var cb_mm := func(x: float) -> void:
		var r := x / maxf(mean_mm, 1.0)
		for j in mm0.size():
			kf[a + j]["fov"] = _mm_to_fov(clampf(float(mm0[j]) * r, 12.0, 800.0))
	_sl("Focale", mean_mm, 12.0, 400.0, 1.0, " mm", cb_mm, "%.0f", true)
	if all_rel:
		var cb_d := func(x: float) -> void:
			var r := x / maxf(mean_d, 0.1)
			for j in p0.size():
				kf[a + j]["p"] = (p0[j] as Vector3) * r
		_sl("Distance du rider", mean_d, 1.5, 120.0, 0.5, " m", cb_d, "%.1f", true)
	else:
		_small("Plan placé dans le monde : la distance ne se règle pas ici.", 0.5)
	var cb_f := func(x: float) -> void:
		for j in range(a, z + 1):
			kf[j]["fstop"] = x
		L["on"] = true
	_sl("Flou d'arrière-plan (petit = plus flou)", mean_f, 1.2, 16.0, 0.1, "", cb_f, "f/%.1f", true)
	_sl("Flou de mouvement (toute la vidéo)", float(M["shutter"]) if bool(M["on"]) else 0.0, 0.0, 360.0, 5.0, " °",
			_set_motion_blur, "%.0f")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", roundi(6 * _s))
	var bv := _btn("VOIR CE PLAN", func() -> void: _goto_shot(_shot_sel))
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(bv)
	_body.add_child(hb)


func _set_motion_blur(x: float) -> void:
	M["on"] = x > 1.0
	M["shutter"] = maxf(x, 1.0)
	_changed()


## Positionne la lecture au début d'un plan et la lance.
func _goto_shot(i: int) -> void:
	var sh := _shots()
	if i < 0 or i >= sh.size():
		return
	_t = float(kf[int(sh[i][0])]["t"])
	_playing = true
	_have_prev = false
	_foc_snap = true
	_refresh_play()


func _fill_orbit() -> void:
	_small("La caméra tourne autour du rider en continu et change de plan toute seule. Réglages ci-dessous.")
	_play_row()
	_seg([["tour", "TOUR COMPLET"], ["sweep", "BALAYAGE"]], String(O["mode"]), func(id: String) -> void:
		O["mode"] = id
		_changed())
	_sl("Vitesse de rotation (négatif = sens inverse)", float(O["speed"]), -30.0, 30.0, 0.1, " °/s", func(x: float) -> void: O["speed"] = x)
	_sl("Amplitude du balayage", float(O["amp"]), 10.0, 180.0, 1.0, " °", (func(x: float) -> void: O["amp"] = x), "%.0f")
	_sl("Angle de départ (0 = derrière)", float(O["az0"]), -180.0, 180.0, 1.0, " °", (func(x: float) -> void: O["az0"] = x), "%.0f")
	_body.add_child(_tog("PLANS AUTO (recul, hauteur, FOV changent toutes les 9 s)", bool(O["shots"]), func(on: bool) -> void:
		O["shots"] = on
		_changed()))
	_sl("Recul (sans plans auto)", float(O["dist"]), 2.0, 40.0, 0.1, " m", func(x: float) -> void: O["dist"] = x)
	_sl("Hauteur (sans plans auto)", float(O["h"]), 0.3, 25.0, 0.1, " m", func(x: float) -> void: O["h"] = x)
	_focal_row("Focale (sans plans auto)", float(O["fov"]), func(f: float) -> void: O["fov"] = f)
	_sl("Hauteur visée", float(O["look_h"]), 0.0, 3.0, 0.05, " m", (func(x: float) -> void: O["look_h"] = x), "%.2f")
	_sl("Durée de l'export", float(O["dur"]), 5.0, 120.0, 1.0, " s", (func(x: float) -> void: O["dur"] = x), "%.0f")


func _fill_pov() -> void:
	_small("Caméra dans la tête du rider (vue POV du jeu), tête masquée. Jeu en marche : tu pilotes, la vue suit ton regard.")
	_play_row()


func _fill_free() -> void:
	_small("ZQSD (ou WASD) : avancer. Espace : monter. Ctrl : descendre. Maj : rapide. Clic droit + souris : regarder. Molette : vitesse. Ajoute ensuite des keypoints depuis cette pose.")
	_focal_row("Focale", _ffov, func(f: float) -> void: _ffov = f)
	_sl("Vitesse de vol", _fspeed, 0.5, 80.0, 0.5, " m/s", func(x: float) -> void: _fspeed = x)
	_add_row()


func _add_row() -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", roundi(6 * _s))
	var a := _btn("+ KEYPOINT RELATIF AU RIDER", func() -> void: _add_kf(true), true)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(a)
	var b := _btn("+ KEYPOINT ABSOLU", func() -> void: _add_kf(false))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(b)
	_body.add_child(hb)
	_sl("Intervalle avec le keypoint précédent", float(T["step"]), 0.5, 20.0, 0.5, " s", func(x: float) -> void: T["step"] = x)


func _play_row() -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", roundi(6 * _s))
	_play_btn = _btn("", func() -> void: _toggle_play())
	_play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(_play_btn)
	var r := _btn("RETOUR À 0", func() -> void:
		_t = 0.0
		_o_ready = false)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(r)
	_body.add_child(hb)


func _fill_track() -> void:
	_small("KEYPOINTS : la caméra passe par chaque position à l'heure indiquée. RELATIF = la position suit le rider (repère de son cap). ABSOLU = point fixe dans le monde. Va en LIBRE pour placer la caméra, puis ajoute un keypoint.")
	_play_row()
	_tl = HSlider.new()
	_tl.min_value = 0.0
	_tl.max_value = maxf(_duration(), 1.0)
	_tl.step = 0.01
	_tl.value = clampf(_t, 0.0, _tl.max_value)
	_tl.focus_mode = Control.FOCUS_NONE
	_tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tl.value_changed.connect(func(x: float) -> void:
		_t = x
		_playing = false
		_refresh_play())
	_body.add_child(_tl)
	_tl_lbl = _small("")
	_body.add_child(_tog("BOUCLE", bool(T["loop"]), func(on: bool) -> void:
		T["loop"] = on
		_changed()))
	_sl("Suivi du cap du rider (bas = cadre stable)", float(T["follow"]), 0.2, 6.0, 0.1, "", func(x: float) -> void: T["follow"] = x)
	_sl("Hauteur visée (keypoints VISER)", float(T["aim_h"]), 0.0, 3.0, 0.05, " m", (func(x: float) -> void: T["aim_h"] = x), "%.2f")
	_add_row()
	_hdr("Keypoints (%d)" % kf.size())
	if kf.is_empty():
		_small("Aucun keypoint. Passe en LIBRE, place la caméra, puis clique « + KEYPOINT ».")
	for i in kf.size():
		var k: Dictionary = kf[i]
		var txt := "%d   %.1f s   %s   %d mm  f/%.1f%s" % [i + 1, float(k["t"]), "REL" if bool(k["rel"]) else "ABS", roundi(_fov_to_mm(float(k["fov"]))), float(k.get("fstop", 2.8)), "   VISE" if bool(k["aim"]) else ""]
		var b := Button.new()
		b.text = txt
		b.toggle_mode = true
		b.button_pressed = i == sel
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_select_kf.bind(i))
		_body.add_child(b)
	if sel >= 0 and sel < kf.size():
		_fill_kf_edit(kf[sel])


func _fill_kf_edit(k: Dictionary) -> void:
	_hdr("Keypoint %d" % (sel + 1))
	var tsl := _sl("Heure", float(k["t"]), 0.0, 120.0, 0.1, " s", func(x: float) -> void:
		k["t"] = x)
	# tri et reconstruction seulement quand on lâche le curseur
	tsl.drag_ended.connect(func(_c: bool) -> void:
		_sort_kf()
		sel = kf.find(k)
		_fill())
	_focal_row("Focale", float(k["fov"]), func(f: float) -> void: k["fov"] = f)
	_sl("Ouverture", float(k.get("fstop", 2.8)), 1.2, 22.0, 0.1, "", (func(x: float) -> void: k["fstop"] = x), "f/%.1f", true)
	_body.add_child(_tog("SUIVI AUTO du rider (mise au point)", bool(k.get("af", true)), func(on: bool) -> void:
		k["af"] = on
		_changed()))
	_sl("Distance de mise au point (suivi coupé)", float(k.get("focus", 8.0)), 0.5, 300.0, 0.1, " m", (func(x: float) -> void: k["focus"] = x), "%.1f", true)
	_body.add_child(_tog("VISER LE RIDER (la caméra le garde dans le cadre)", bool(k["aim"]), func(on: bool) -> void:
		k["aim"] = on
		_changed()
		_fill()))
	_body.add_child(_tog("COUPE FRANCHE sur ce keypoint (saut direct depuis le précédent)", bool(k.get("cut", false)), func(on: bool) -> void:
		k["cut"] = on
		_changed()))
	_body.add_child(_tog("LISSER vers le suivant (accélère/ralentit en douceur)", bool(k["ease"]), func(on: bool) -> void:
		k["ease"] = on
		_changed()))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", roundi(6 * _s))
	for d in [["RELATIF <-> ABSOLU", _convert_kf], ["METTRE À JOUR (caméra actuelle)", _update_kf]]:
		var b := _btn(String(d[0]), d[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(b)
	_body.add_child(hb)
	var hb2 := HBoxContainer.new()
	hb2.add_theme_constant_override("separation", roundi(6 * _s))
	for d2 in [["ALLER À (caméra libre)", _goto_kf], ["SUPPRIMER", _delete_kf]]:
		var b2 := _btn(String(d2[0]), d2[1])
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb2.add_child(b2)
	_body.add_child(hb2)


func _format_preset(id: String) -> void:
	_clip_fmt = id
	_apply_clip_format()
	_changed()
	_fill()
	_msg("Format %s réglé" % id.to_upper())


## Convertit l'AVI MJPEG en MP4 H.264 (ffmpeg) dans un processus séparé : le jeu n'attend pas.
func _mp4_launch(path: String) -> void:
	if not bool(F["mp4"]) or path == "" or OS.get_name() != "Windows":
		return
	var crf := "12" if String(F["fmt"]) == "16:9" else "14"
	if not RecMp4.launch([path], path.get_basename() + ".mp4", "-preset slow -crf %s -r 30" % crf, "-c:a aac -b:a 192k"):
		return
	_msg("Conversion MP4 lancée : le fichier .mp4 apparaît à côté de l'AVI dans Vidéos/WINDCHASERS")


func _fill_frame() -> void:
	var fb := HBoxContainer.new()
	fb.add_theme_constant_override("separation", roundi(6 * _s))
	for d in [["TIKTOK 1080x1920", "tiktok"], ["YOUTUBE 2560x1440", "youtube"]]:
		var b := _btn(String(d[0]), _format_preset.bind(String(d[1])), true)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.add_child(b)
	_body.add_child(fb)
	_small("Format actuel : %s, 30 images par seconde." % String(F["fmt"]), 0.6)
	_body.add_child(_tog("COUPER LE GRAIN (il se compresse très mal)", bool(F["no_grain"]), func(on: bool) -> void:
		F["no_grain"] = on
		_changed()))
	_body.add_child(_tog("PRISE LISSE (vidéo fluide, mais le jeu ralentit : décocher pour piloter en direct)", bool(F["locked"]), func(on: bool) -> void:
		F["locked"] = on
		_changed()))
	_body.add_child(_tog("CONVERTIR EN MP4 H.264 à la fin", bool(F["mp4"]), func(on: bool) -> void:
		F["mp4"] = on
		_changed()))
	_body.add_child(_tog("MASQUER LE HUD", bool(F["hide_hud"]), func(on: bool) -> void:
		F["hide_hud"] = on
		_changed()))


func _fill_frame_adv() -> void:
	_body.add_child(_tog("CADRE ACTIF : l'export ne filme que le cadre", bool(F["on"]), func(on: bool) -> void:
		F["on"] = on
		_changed()))
	_seg([["9:16", "9:16"], ["16:9", "16:9"], ["4:5", "4:5"], ["1:1", "1:1"]], String(F["fmt"]), func(id: String) -> void:
		F["fmt"] = id
		_changed())
	_sl("Position horizontale du cadre dans le plan", float(F["x"]), -1.0, 1.0, 0.01, "", (func(x: float) -> void: F["x"] = x), "%.2f")
	_small("Taille de sortie", 0.6)
	_seg([["h1920", "1920 DE HAUT"], ["h1440", "1440 DE HAUT"], ["native", "NATIF"], ["1080", "1080 DE LARGE"], ["720", "720"]], String(F["out"]), func(id: String) -> void:
		F["out"] = id
		_changed())
	_body.add_child(_tog("GRILLE DES TIERS", bool(F["grid"]), func(on: bool) -> void:
		F["grid"] = on
		_changed()))
	_body.add_child(_tog("QUALITÉ MAX À L'EXPORT (rendu 100 %)", bool(F["hq"]), func(on: bool) -> void:
		F["hq"] = on
		_changed()))


func _shake_preset(id: String) -> void:
	S["on"] = id != "off"
	match id:
		"hand":
			S.merge({"amp": 0.12, "drift": 0.25, "roll": 0.15, "pos": 0.5, "freq": 1.2}, true)
		"photo":
			S.merge({"amp": 0.22, "drift": 0.6, "roll": 0.25, "pos": 1.0, "freq": 0.8}, true)
		"shoulder":
			S.merge({"amp": 0.45, "drift": 0.5, "roll": 0.5, "pos": 2.5, "freq": 2.2}, true)
		"strong":
			S.merge({"amp": 0.9, "drift": 1.0, "roll": 1.0, "pos": 4.0, "freq": 3.0}, true)


func _blur_preset(id: String) -> void:
	M["on"] = true
	match id:
		"soft":
			M["shutter"] = 90.0
			M["gain"] = 1.0
		"cine":
			M["shutter"] = 180.0
			M["gain"] = 1.0
		"strong":
			M["shutter"] = 270.0
			M["gain"] = 1.5
		"wild":
			M["shutter"] = 360.0
			M["gain"] = 2.5


## Focale en mm (équivalent 24x36) : curseur exponentiel + raccourcis. cb reçoit un FOV en degrés.
func _focal_row(label: String, fov_deg: float, cb: Callable) -> void:
	var sl := _sl(label, clampf(_fov_to_mm(fov_deg), 12.0, 800.0), 12.0, 800.0, 1.0, " mm",
			(func(mm: float) -> void: cb.call(_mm_to_fov(mm))), "%.0f", true)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", roundi(3 * _s))
	for pm in [14, 24, 35, 50, 85, 135, 200, 400, 600]:
		var b := Button.new()
		b.text = str(pm)
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", roundi(14 * _s))
		b.pressed.connect(func() -> void: sl.value = float(pm))
		hb.add_child(b)
	_body.add_child(hb)


func _fill_lens() -> void:
	_hdr("Objectif et profondeur de champ")
	_small("La focale se règle par keypoint (piste), ou ici-dessus pour l'orbite et la caméra libre. Ouverture et mise au point valent pour l'orbite et la caméra libre ; chaque keypoint garde les siennes.")
	_body.add_child(_tog("PROFONDEUR DE CHAMP ACTIVE (bokeh)", bool(L["on"]), func(on: bool) -> void:
		L["on"] = on
		_changed()))
	_sl("Ouverture (petit nombre = fond très flou)", float(L["fstop"]), 1.2, 22.0, 0.1, "", (func(x: float) -> void: L["fstop"] = x), "f/%.1f", true)
	_body.add_child(_tog("SUIVI AUTO : la mise au point reste sur le rider", bool(L["af"]), func(on: bool) -> void:
		L["af"] = on
		_changed()))
	_sl("Distance de mise au point (suivi coupé)", float(L["focus"]), 0.5, 300.0, 0.1, " m", (func(x: float) -> void: L["focus"] = x), "%.1f", true)
	_sl("Force du bokeh", float(L["bokeh"]), 0.2, 3.0, 0.05, " x", (func(x: float) -> void: L["bokeh"] = x), "%.2f")
	_seg([["circle", "BOKEH ROND"], ["hex", "HEXAGONE"]], String(L["shape"]), func(id: String) -> void:
		L["shape"] = id
		_changed())


## 15 plans prêts à l'emploi. rows = [heure, x (droite), y (haut), z (derrière), focale mm, ouverture].
## REL : x/y/z dans le repère du rider (x vers son côté au vent) ; ABS : point du monde calculé
## depuis la position et la vitesse actuelles du rider (à lancer jeu en marche).
func _orbit_rows(a0: float, a1: float, n: int, dur: float, r0: float, r1: float, h0: float, h1: float, mm: float, f: float) -> Array:
	var rows: Array = []
	for i in n:
		var u := float(i) / float(n - 1)
		var a := deg_to_rad(lerpf(a0, a1, u))
		var r := lerpf(r0, r1, u)
		rows.append([dur * u, sin(a) * r, lerpf(h0, h1, u), cos(a) * r, mm, f])
	return rows


const TPL_NAMES := [
	"PHOTOGRAPHE LOIN 200 mm", "PHOTOGRAPHE TRÈS LOIN 400 mm", "SUIVI CÔTÉ 35 mm", "SUIVI CÔTÉ RASANT",
	"SUIVI DEVANT 35 mm", "SUIVI DEVANT RASANT 18 mm", "SUIVI DERRIÈRE HAUT", "ORBITE 180° DEVANT -> DERRIÈRE",
	"ORBITE 360° RAPIDE", "SPIRALE MONTANTE", "PUSH-IN DEPUIS LOIN", "PULL-BACK RÉVÉLATION",
	"ZOOM TÉLÉ 60 -> 200 mm", "PASSAGE EN TÉLÉ (ABSOLU)", "RASANT SUR L'EAU (ABSOLU)",
	"TIKTOK SLALOM 45 s (APRÈS-MIDI)",
	"1 MIN : TOUR COMPLET", "1 MIN : SLALOM RYTHMÉ", "1 MIN : ÉPIQUE TÉLÉOBJECTIF", "1 MIN : GOPRO RASANT",
	"1 MIN : DRONE", "1 MIN : ORBITES CONTINUES", "1 MIN : PUSH-IN / PULL-BACK", "1 MIN : COUPES RAPIDES",
	"1 MIN : SAUT PUIS GAMEPLAY", "1 MIN : FINAL CINÉMA LENT"]
const TPL_INFO := [
	"Photographe à 50 m, téléobjectif 200 mm ouvert à f/2.8 : fond écrasé et flou, la caméra dérive doucement, tremblé photographe.",
	"Photographe à 95 m, 400 mm f/4 : plan très compressé, vague de chaleur de l'eau, tremblé photographe.",
	"Travelling de côté à 9 m en 35 mm, léger balancement avant/arrière, flou ciné.",
	"Travelling de côté à ras de l'eau en 24 mm : l'eau défile, fort flou, tremblé épaule.",
	"Face au rider à 10 m en 35 mm, la caméra se décale doucement de gauche à droite.",
	"Face au rider, au ras de l'eau, 18 mm : le rider arrive sur l'objectif, fort flou.",
	"Plan large en hauteur derrière le rider qui monte lentement : effet drone.",
	"Orbite d'un demi-tour : on passe de face au rider à derrière lui, 35 mm f/2.8.",
	"Tour complet rapide autour du rider en 28 mm (10 s), flou fort : plan signature TikTok.",
	"Spirale qui s'écarte et monte depuis l'eau : plan de révélation.",
	"Travelling avant : de loin face au rider jusqu'à un plan serré, 35 mm f/2.8.",
	"Contraire : on part serré face au rider et on recule en hauteur pour révéler la mer.",
	"Caméra fixe loin du côté, focale qui passe de 60 à 200 mm : zoom avant, mise au point suivie, bokeh.",
	"Caméra fixe devant le rider sur le bord (point calculé), 135 mm : le rider arrive et passe, la caméra pivote. Lancer jeu en marche.",
	"Caméra posée au ras de l'eau devant le rider, 24 mm f/5.6 : le rider passe tout près, fort flou, tremblé fort. Lancer jeu en marche.",
	"45 s pour TikTok : orbite à pleine vitesse, plan loin de côté, plan LARGE 20 mm pour un saut, reprise gameplay rasante côté au vent (dynamique), plan haut final. Coupes franches, sans tremblé, après-midi, 9:16 1080x1920. Lancer le jeu en marche ; sauter pendant le plan 3 (18,5 à 28,5 s)",
	"60 s, 6 plans : orbite proche, plan loin de côté 85 mm, rasant face 18 mm, orbite basse inverse, drone final, grande orbite. Le plus complet.",
	"60 s, 9 plans de 6 s qui alternent côté au vent, côté sous le vent, face, derrière, loin : rythme TikTok pour enchaîner les virages de slalom.",
	"60 s en 135 et 200 mm depuis très loin, puis 85 et 50 mm, pour un rendu compressé de film. Flou doux.",
	"60 s, 5 plans à ras de l'eau en 14-16 mm : sensation de vitesse maximale, flou fort.",
	"60 s de plans hauts : spirale montante, drone qui recule, grande orbite haute, descente en orbite jusqu'au rider.",
	"60 s en un seul mouvement continu, sans coupe : trois tours autour du rider, distance, hauteur et focale qui respirent.",
	"60 s, 6 plans qui alternent avance vers le rider et recul révélation.",
	"60 s, 20 plans de 3 s : changements d'angle, de distance et de focale très rapides.",
	"60 s : plan large 20 mm pour un saut, gameplay rasant, orbite, plan loin, nouveau plan large pour un 2e saut. Saute pendant les plans larges.",
	"60 s lent, sans coupe : grand arc depuis très loin jusqu'au plan serré puis retour en hauteur. Pour un montage calme."]


func _tpl(i: int) -> Dictionary:
	var rows: Array = []
	var d := {"rel": true, "aim_h": 1.1, "shake": "hand", "blur": "cine", "f": 2.8}
	match i:
		0:
			rows = [[0, 38, 5, 32, 200, 2.8], [9, 34, 5, 40, 200, 2.8], [18, 38, 6, 34, 200, 2.8]]
			d["shake"] = "photo"
			d["blur"] = "soft"
			d["aim_h"] = 1.3
		1:
			rows = [[0, 75, 8, 58, 400, 4.0], [10, 70, 8, 65, 400, 4.0], [20, 78, 9, 60, 400, 4.0]]
			d["shake"] = "photo"
			d["blur"] = "soft"
			d["aim_h"] = 1.3
		2:
			rows = [[0, 9, 1.5, 1.5, 35, 2.8], [4, 8, 1.2, -1.5, 35, 2.8], [8, 9, 1.6, 1.5, 35, 2.8], [12, 9, 1.4, 0, 35, 2.8]]
		3:
			rows = [[0, 7, 0.45, 2, 24, 4.0], [4, 6.5, 0.4, -2, 24, 4.0], [8, 7, 0.5, 2, 24, 4.0]]
			d["shake"] = "shoulder"
			d["blur"] = "strong"
		4:
			rows = [[0, 0, 1.8, -10, 35, 2.8], [4, 3, 1.4, -9, 35, 2.8], [8, -3, 2.0, -10.5, 35, 2.8], [12, 0, 1.8, -10, 35, 2.8]]
		5:
			rows = [[0, 1.5, 0.5, -6, 18, 4.0], [5, -1.5, 0.7, -6.5, 18, 4.0], [10, 1.5, 0.5, -6, 18, 4.0]]
			d["shake"] = "shoulder"
			d["blur"] = "strong"
		6:
			rows = [[0, 0, 6, 12, 35, 4.0], [6, 3, 9, 16, 35, 4.0], [12, -3, 12, 18, 35, 4.0]]
		7:
			rows = _orbit_rows(170.0, 10.0, 6, 10.0, 9.0, 9.0, 1.8, 2.2, 35.0, 2.8)
		8:
			rows = _orbit_rows(0.0, 360.0, 9, 10.0, 8.0, 8.0, 1.5, 2.5, 28.0, 4.0)
			d["shake"] = "off"
			d["blur"] = "strong"
		9:
			rows = _orbit_rows(90.0, 270.0, 5, 9.0, 5.0, 18.0, 0.6, 12.0, 28.0, 4.0)
			d["shake"] = "off"
		10:
			rows = [[0, 7, 3, -20, 35, 2.8], [6, 2, 1.4, -6, 35, 2.8]]
		11:
			rows = [[0, 1.5, 1.5, -4, 35, 2.8], [7, 9, 6, -24, 35, 4.0]]
		12:
			rows = [[0, 22, 3, 20, 60, 2.8], [8, 22, 3, 20, 200, 2.8]]
			d["shake"] = "photo"
			d["blur"] = "soft"
		13, 14:
			var pl: Node = main.player
			var sgn := 1.0 if float(pl.side) >= 0.0 else -1.0
			var spd := maxf(pl.vh.length(), 9.0)
			var fwd := Vector3(-sin(pl.yaw), 0.0, -cos(pl.yaw))
			var right := Vector3(cos(pl.yaw), 0.0, -sin(pl.yaw))
			var lat := 12.0 if i == 13 else 6.0
			var ahead := 3.0 if i == 13 else 2.5
			var pt: Vector3 = pl.global_position + fwd * spd * ahead + right * sgn * lat
			var hh := 1.6 if i == 13 else 0.4
			pt.y = camera.waves.sample(pt.x, pt.z, main.time_s).x + hh
			var mm := 135.0 if i == 13 else 24.0
			var fs := 2.8 if i == 13 else 5.6
			rows = [[0, pt.x, pt.y, pt.z, mm, fs], [8, pt.x, pt.y, pt.z, mm, fs]]
			d["rel"] = false
			d["shake"] = "photo" if i == 13 else "strong"
			d["blur"] = "cine" if i == 13 else "strong"
			d["f"] = fs
		15:
			# 45 s : A orbite 360 (0-9,5), B loin de côté (9,5-18,5), C SAUT large 20 mm (18,5-28,5), D gameplay au vent rasant (28,5-38), E haut qui approche (38-44,2)
			# ligne = [t, x, y, z, mm, f, coupe, lisse] ; chaque plan commence par une coupe franche (sauf le 1er) ; x est multiplié par le côté de la voile (au vent)
			_shot_rows(rows, 0.0, _orbit_rows(200.0, -160.0, 9, 9.46, 9.5, 9.5, 1.2, 2.2, 24.0, 4.0), false)
			_shot_rows(rows, 9.5, [[0, 30, 4.0, -30, 70, 2.8], [4.5, 34, 4.8, -8, 70, 2.8], [8.96, 31, 4.4, 16, 70, 2.8]], true)
			_shot_rows(rows, 18.5, [[0, 15, 2.2, -12, 20, 5.6], [4.5, 15, 2.6, -2, 20, 5.6], [9.96, 14, 3.2, 8, 20, 5.6]], true)
			_shot_rows(rows, 28.5, [[0, 6.5, 0.6, -9, 20, 4.0], [4.7, 6.0, 0.5, 0, 20, 4.0], [9.46, 7.0, 0.9, 9, 20, 4.0]], false)
			_shot_rows(rows, 38.0, [[0, -24, 12, 36, 50, 4.0], [6.2, -12, 4.5, 14, 35, 4.0]], true)
			d["shake"] = "off"
			d["blur"] = "cine"
			d["aim_h"] = 1.0
		16, 17, 18, 19, 20, 21, 22, 23, 24, 25:
			rows = _long_rows(i)
			d["shake"] = "off"
			d["blur"] = ["cine", "strong", "soft", "strong", "cine", "cine", "cine", "strong", "cine", "soft"][i - 16]
			d["aim_h"] = 1.0
	d["rows"] = rows
	return d


## Enchaîne des plans [durée, lignes (temps relatifs, rééchelonnés pour tenir dans la durée), lissé].
func _chain(rows: Array, shots: Array) -> void:
	var t0 := 0.0
	for n in shots.size():
		var sh: Array = shots[n]
		var dur := float(sh[0])
		var base: Array = sh[1]
		var last_t := float((base[base.size() - 1] as Array)[0])
		var span := dur - (0.04 if n < shots.size() - 1 else 0.0)
		var k := span / maxf(last_t, 0.001)
		var fitted: Array = []
		for r in base:
			var rr: Array = (r as Array).duplicate()
			rr[0] = float(rr[0]) * k
			fitted.append(rr)
		_shot_rows(rows, t0, fitted, bool(sh[2]))
		t0 += dur


## 10 enchaînements de 60 s (durée de la piste 59,2 s + 0,8 s de fin).
func _long_rows(i: int) -> Array:
	var rows: Array = []
	match i:
		16:
			_chain(rows, [
				[12.0, _orbit_rows(200.0, -160.0, 9, 1.0, 9.5, 9.5, 1.2, 2.2, 24.0, 4.0), false],
				[10.0, [[0, 30, 4.0, -30, 85, 2.8], [5, 34, 4.8, -8, 85, 2.8], [10, 31, 4.4, 16, 85, 2.8]], true],
				[8.0, [[0, 1.5, 0.5, -7, 18, 4.0], [4, -1.5, 0.7, -7.5, 18, 4.0], [8, 1.5, 0.5, -7, 18, 4.0]], true],
				[12.0, _orbit_rows(100.0, -170.0, 8, 1.0, 8.0, 11.0, 0.7, 2.0, 28.0, 5.6), false],
				[8.2, [[0, -24, 12, 36, 50, 4.0], [8, -12, 4.5, 14, 35, 4.0]], true],
				[9.0, _orbit_rows(0.0, 360.0, 9, 1.0, 14.0, 14.0, 3.0, 5.0, 35.0, 5.6), false]])
		17:
			_chain(rows, [
				[6.0, [[0, 6.5, 0.6, -9, 20, 4.0], [6, 6.0, 0.5, 9, 20, 4.0]], true],
				[6.0, [[0, -9, 1.5, -4, 35, 2.8], [6, -9, 1.4, 5, 35, 2.8]], true],
				[6.0, [[0, 1.5, 0.6, -7, 24, 4.0], [6, -1.5, 0.8, -6, 24, 4.0]], true],
				[6.0, [[0, 0, 5, 12, 28, 4.0], [6, 3, 6, 15, 28, 4.0]], true],
				[6.0, [[0, 30, 3, -20, 100, 2.8], [6, 34, 4, 6, 100, 2.8]], true],
				[6.0, [[0, 5.5, 0.5, 8, 24, 4.0], [6, 6.5, 0.6, -8, 24, 4.0]], true],
				[6.0, [[0, 0.8, 0.4, -5, 18, 4.0], [6, -0.8, 0.5, -4.5, 18, 4.0]], true],
				[6.0, _orbit_rows(180.0, 0.0, 5, 1.0, 8.0, 8.0, 1.4, 1.8, 28.0, 4.0), false],
				[11.2, _orbit_rows(0.0, 360.0, 9, 1.0, 8.0, 10.0, 1.5, 2.5, 24.0, 4.0), false]])
		18:
			_chain(rows, [
				[15.0, [[0, 45, 6, -30, 135, 2.8], [7.5, 50, 6.5, -6, 135, 2.8], [15, 46, 6, 20, 135, 2.8]], true],
				[15.0, [[0, 70, 9, -45, 200, 3.2], [15, 74, 10, 15, 200, 3.2]], true],
				[12.0, [[0, 22, 3.5, -20, 85, 2.8], [12, 24, 3.8, 12, 85, 2.8]], true],
				[8.0, [[0, 2, 1.5, -14, 50, 2.8], [8, -2, 1.6, -8, 50, 2.8]], true],
				[9.2, _orbit_rows(0.0, 300.0, 8, 1.0, 7.0, 7.0, 1.3, 2.0, 24.0, 4.0), false]])
		19:
			_chain(rows, [
				[11.84, [[0, 1.2, 0.35, -5, 14, 5.6], [1, -1.2, 0.45, -4.5, 14, 5.6]], true],
				[11.84, [[0, 4.5, 0.3, -6, 16, 5.6], [1, 4.2, 0.35, 6, 16, 5.6]], true],
				[11.84, [[0, 0.5, 0.4, 7, 16, 5.6], [1, -0.5, 0.5, 8, 16, 5.6]], true],
				[11.84, [[0, -4.5, 0.3, 6, 16, 5.6], [1, -4.2, 0.35, -6, 16, 5.6]], true],
				[11.84, _orbit_rows(0.0, 360.0, 9, 1.0, 4.5, 4.5, 0.4, 0.6, 16.0, 5.6), false]])
		20:
			_chain(rows, [
				[14.8, _orbit_rows(90.0, 300.0, 7, 1.0, 10.0, 22.0, 4.0, 16.0, 24.0, 5.6), false],
				[14.8, [[0, 0, 12, 18, 35, 5.6], [1, 4, 16, 30, 35, 5.6]], true],
				[14.8, _orbit_rows(-60.0, 200.0, 7, 1.0, 22.0, 22.0, 16.0, 14.0, 28.0, 5.6), false],
				[14.8, _orbit_rows(200.0, 560.0, 9, 1.0, 22.0, 7.0, 14.0, 1.8, 28.0, 5.6), false]])
		21:
			for j in 28:
				var u := float(j) / 27.0
				var a := deg_to_rad(1080.0 * u)
				var r := 9.0 + 4.0 * sin(u * TAU * 1.5)
				var h := 1.5 + 1.2 * (0.5 + 0.5 * sin(u * TAU * 2.0))
				var mm := 28.0 + 10.0 * sin(u * TAU)
				rows.append([59.2 * u, sin(a) * r, h, cos(a) * r, mm, 4.0, false, false])
		22:
			_chain(rows, [
				[9.8667, [[0, 8, 3, -22, 35, 2.8], [1, 2.5, 1.3, -5, 35, 2.8]], true],
				[9.8667, [[0, 1.5, 1.5, -4, 35, 2.8], [1, 9, 6, -24, 35, 4.0]], true],
				[9.8667, [[0, -9, 2.5, -16, 35, 2.8], [1, -3.5, 1.2, -4, 35, 2.8]], true],
				[9.8667, [[0, -2, 1.5, 4, 35, 2.8], [1, -6, 7, 20, 35, 4.0]], true],
				[9.8667, [[0, 3, 1.2, -12, 24, 4.0], [1, 1, 0.5, -3.5, 24, 4.0]], true],
				[9.8667, [[0, 3, 0.8, -3, 24, 4.0], [1, 18, 8, -30, 24, 4.0]], true]])
		23:
			var shots: Array = []
			var radii := [6.0, 9.0, 14.0, 26.0]
			var heights := [0.8, 1.6, 3.0, 8.0]
			var lens := [24.0, 35.0, 50.0, 85.0]
			for n in 20:
				var a := deg_to_rad(float(n) * 137.5)
				var r: float = radii[n % 4]
				var h: float = heights[n % 4]
				var m: float = lens[n % 4]
				shots.append([2.96, [[0, sin(a) * r, h, cos(a) * r, m, 4.0],
						[1, sin(a + 0.5) * r, h, cos(a + 0.5) * r, m, 4.0]], true])
			_chain(rows, shots)
		24:
			_chain(rows, [
				[14.0, [[0, 15, 2.2, -12, 20, 5.6], [7, 15, 2.6, -2, 20, 5.6], [14, 14, 3.2, 8, 20, 5.6]], true],
				[10.0, [[0, 6.5, 0.6, -9, 20, 4.0], [5, 6.0, 0.5, 0, 20, 4.0], [10, 7.0, 0.9, 9, 20, 4.0]], false],
				[12.0, _orbit_rows(200.0, -160.0, 9, 1.0, 9.5, 9.5, 1.2, 2.2, 24.0, 4.0), false],
				[10.0, [[0, 30, 4.0, -30, 70, 2.8], [5, 34, 4.8, -8, 70, 2.8], [10, 31, 4.4, 16, 70, 2.8]], true],
				[13.2, [[0, 15, 2.5, -14, 20, 5.6], [6.6, 15, 2.8, -3, 20, 5.6], [13.2, 14, 3.2, 8, 20, 5.6]], true]])
		25:
			for r in [[0, 30, 5, -30, 35], [12, 18, 3, -16, 50], [24, 8, 1.5, -8, 50], [36, -8, 2, -6, 35],
					[48, -14, 5, 12, 28], [59.2, -24, 10, 30, 24]]:
				rows.append([r[0], r[1], r[2], r[3], r[4], 4.0, false, true])
	return rows


## Ajoute les lignes d'un plan décalées de t0 ; coupe franche sur la 1re ligne si t0 > 0 ; lisse = adoucit chaque segment.
func _shot_rows(out: Array, t0: float, base: Array, smooth: bool) -> void:
	for j in base.size():
		var r: Array = (base[j] as Array).duplicate()
		r[0] = t0 + float(r[0])
		while r.size() < 6:
			r.append(2.8)
		r.append(j == 0 and t0 > 0.0)
		r.append(smooth)
		out.append(r)


## Réglages d'ensemble du plan TikTok : après-midi, météo figée, cadre 9:16 1080x1920 30 i/s, HUD masqué, qualité max.
func _tiktok_setup() -> void:
	main.sky.set_moment(0)
	UITheme.sset("meteo_auto", false)
	main.weather.snap()
	F["on"] = true
	F["fmt"] = "9:16"
	F["x"] = 0.0
	F["out"] = "h1920"
	F["fps"] = 30
	F["no_grain"] = true
	F["mp4"] = true
	F["locked"] = true
	F["hide_hud"] = true
	F["hq"] = true
	T["loop"] = false


func _apply_template(i: int) -> void:
	if main.get("player") == null:
		return
	var d := _tpl(i)
	var rel: bool = d["rel"]
	var sgn := 1.0 if float(main.player.side) >= 0.0 else -1.0
	kf.clear()
	for r in (d["rows"] as Array):
		var p := Vector3(float(r[1]), float(r[2]), float(r[3]))
		if rel:
			p.x *= sgn
		kf.append({"t": float(r[0]), "rel": rel, "p": p, "yaw": 0.0, "pitch": 0.0,
				"fov": _mm_to_fov(float(r[4])), "aim": true,
				"ease": bool(r[7]) if r.size() > 7 else true,
				"cut": bool(r[6]) if r.size() > 6 else false,
				"fstop": float(r[5]), "focus": 8.0, "af": true})
	T["aim_h"] = float(d["aim_h"])
	if i >= 15:
		_tiktok_setup()
	_shake_preset(String(d["shake"]))
	L["on"] = true
	L["af"] = true
	src = "track"
	sel = -1
	_t = 0.0
	_playing = true
	_have_prev = false
	_foc_snap = true
	_tpl_name = String(TPL_NAMES[i])
	_changed()
	_fill()
	_msg("Plan « %s » chargé (%d keypoints, %.0f s). Modifie ce que tu veux ensuite." % [_tpl_name, kf.size(), _duration()])


## Météo et heure : appliquées tout de suite (reflets compris).
func _fill_world() -> void:
	_hdr("Météo et heure")
	_small("Heure de la journée", 0.6)
	var moments := [[0, "APRÈS-MIDI"], [1, "LEVER"], [2, "MATIN"], [3, "MIDI"], [4, "COUCHER"], [5, "HEURE BLEUE"]]
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", roundi(6 * _s))
	grid.add_theme_constant_override("v_separation", roundi(6 * _s))
	var hold: Array = []   # les lambdas copient les variables : le curseur est mis ici après coup
	for mdef in moments:
		var b := Button.new()
		b.text = String(mdef[1])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", roundi(15 * _s))
		var idx: int = mdef[0]
		b.pressed.connect(func() -> void:
			main.sky.set_moment(idx)
			if not hold.is_empty():
				(hold[0] as HSlider).set_value_no_signal(main.sky.get_time_of_day())
			_changed())
		grid.add_child(b)
	_body.add_child(grid)
	hold.append(_sl("Heure exacte", main.sky.get_time_of_day(), 5.5, 21.5, 0.05, " h",
			(func(h: float) -> void: main.sky.set_time_of_day(h)), "%.2f"))
	_small("Météo (niveau de vent, ciel, houle)", 0.6)
	var g2 := GridContainer.new()
	g2.columns = 3
	g2.add_theme_constant_override("h_separation", roundi(6 * _s))
	g2.add_theme_constant_override("v_separation", roundi(6 * _s))
	for i in Weather.LEVELS.size():
		var wb := Button.new()
		wb.text = String(Weather.LEVELS[i]["name"]).to_upper()
		wb.focus_mode = Control.FOCUS_NONE
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wb.clip_text = true
		wb.add_theme_font_size_override("font_size", roundi(14 * _s))
		wb.pressed.connect(func() -> void:
			UITheme.sset("meteo_custom", true)
			UITheme.sset("meteo", i)
			main.weather.snap()
			_msg("Météo : " + main.weather.label()))
		g2.add_child(wb)
	_body.add_child(g2)
	_small("Ciel", 0.6)
	_seg([["0", "SELON LE VENT"], ["1", "BEAU"], ["2", "MOYEN"], ["3", "MAUVAIS"]], str(int(Settings.ciel)), func(id: String) -> void:
		UITheme.sset("ciel", int(id))
		main.weather.snap())
	_body.add_child(_tog("FIGER LA MÉTÉO (plus de grain ni de dérive pendant la prise)", not bool(UITheme.sget("meteo_auto", true)), func(on: bool) -> void:
		UITheme.sset("meteo_auto", not on)))


func _fill_templates(lo := 0, hi := 16) -> void:
	_small("Choisis un plan : il remplace la piste et règle focale, ouverture, tremblé et flou. Tu peux ensuite tout modifier.")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", roundi(6 * _s))
	grid.add_theme_constant_override("v_separation", roundi(6 * _s))
	for i in range(lo, mini(hi, TPL_NAMES.size())):
		var b := Button.new()
		b.text = "%d  %s" % [i + 1, String(TPL_NAMES[i])]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.tooltip_text = String(TPL_INFO[i])
		b.add_theme_font_size_override("font_size", roundi(15 * _s))
		b.pressed.connect(_apply_template.bind(i))
		b.mouse_entered.connect(func() -> void: _tpl_name = String(TPL_INFO[i]))
		grid.add_child(b)
	_body.add_child(grid)
	if _tpl_name != "":
		_small(_tpl_name, 0.85)


func _fill_shake() -> void:
	_hdr("Tremblé (photographe)")
	_body.add_child(_tog("TREMBLÉ ACTIF : la caméra n'est pas tenue parfaitement", bool(S["on"]), func(on: bool) -> void:
		S["on"] = on
		_changed()))
	_small("Préréglages", 0.6)
	_seg([["hand", "MAIN"], ["photo", "PHOTOGRAPHE"], ["shoulder", "ÉPAULE"], ["strong", "FORT"]], "", func(id: String) -> void:
		_shake_preset(id)
		_changed()
		_fill())
	_sl("Tremblement fin", float(S["amp"]), 0.0, 2.0, 0.01, " °", (func(x: float) -> void: S["amp"] = x), "%.2f")
	_sl("Dérive lente de la visée", float(S["drift"]), 0.0, 3.0, 0.01, " °", (func(x: float) -> void: S["drift"] = x), "%.2f")
	_sl("Roulis de l'horizon", float(S["roll"]), 0.0, 3.0, 0.01, " °", (func(x: float) -> void: S["roll"] = x), "%.2f")
	_sl("Déplacement des mains", float(S["pos"]), 0.0, 10.0, 0.1, " cm", (func(x: float) -> void: S["pos"] = x))
	_sl("Vitesse (1 = calme, 3 = nerveux)", float(S["freq"]), 0.2, 4.0, 0.05, " x", (func(x: float) -> void: S["freq"] = x), "%.2f")
	_body.add_child(_tog("AMPLITUDE CONSTANTE À L'ÉCRAN (compense le zoom)", bool(S["zoomk"]), func(on: bool) -> void:
		S["zoomk"] = on
		_changed()))


func _fill_blur() -> void:
	_hdr("Flou de mouvement")
	_body.add_child(_tog("FLOU ACTIF (aperçu et export)", bool(M["on"]), func(on: bool) -> void:
		M["on"] = on
		_changed()))
	_small("Préréglages", 0.6)
	_seg([["soft", "DOUX"], ["cine", "CINÉ"], ["strong", "FORT"], ["wild", "TIKTOK"]], "", func(id: String) -> void:
		_blur_preset(id)
		_changed()
		_fill())
	_sl("Obturation (180 ° = cinéma)", float(M["shutter"]), 0.0, 360.0, 5.0, " °", (func(x: float) -> void: M["shutter"] = x), "%.0f")
	_sl("Intensité (gain de la vitesse du fond)", float(M["gain"]), 0.0, 4.0, 0.05, " x", (func(x: float) -> void: M["gain"] = x), "%.2f")
	_sl("Échantillons (qualité)", float(M["n"]), 4.0, 48.0, 1.0, "", (func(x: float) -> void: M["n"] = int(x)), "%.0f")
	_sl("Zone nette autour du rider", float(M["sharp"]), 0.0, 0.5, 0.01, "", (func(x: float) -> void: M["sharp"] = x), "%.2f")
	_sl("Douceur du passage net -> flou", float(M["soft"]), 0.02, 0.6, 0.01, "", (func(x: float) -> void: M["soft"] = x), "%.2f")
	_sl("Lissage du mouvement", float(M["smooth"]), 0.01, 0.6, 0.01, " s", (func(x: float) -> void: M["smooth"] = x), "%.2f")
	_sl("Flou d'approche (travelling avant/arrière)", float(M["zoom"]), 0.0, 4.0, 0.05, " x", (func(x: float) -> void: M["zoom"] = x), "%.2f")


func _toggle_play() -> void:
	_playing = not _playing
	if _playing and src == "track" and not kf.is_empty() and _t >= _duration() - 0.01:
		_t = 0.0
	_refresh_play()


func _refresh_play() -> void:
	if _play_btn != null:
		_play_btn.text = "PAUSE" if _playing else "LECTURE"


func _clock(t: float) -> String:
	var sec := int(maxf(t, 0.0))
	return "%02d:%02d" % [int(floor(sec / 60.0)), sec % 60]


func _ui_tick() -> void:
	if _tl != null:
		_tl.max_value = maxf(_duration(), 1.0)
		_tl.set_value_no_signal(clampf(_t, 0.0, _tl.max_value))
	if _tl_lbl != null:
		_tl_lbl.text = "t = %.1f s sur %.1f s" % [_t, _duration()]
	if _rec_lbl != null and _exporting:
		var el := _ex_t if _ex_phase == 2 else 0.0
		var txt := _clock(el)
		if _ex_dur >= 0.0:
			txt += " / " + _clock(_ex_dur)
		_rec_lbl.text = txt
	if _state_lbl != null:
		if _exporting:
			if _ex_phase == 1:
				_state_lbl.text = "Export : préparation..."
			else:
				_state_lbl.text = "PRISE EN COURS  %.1f s%s" % [_ex_t, "" if _ex_dur < 0.0 else " / %.1f s" % _ex_dur]
		elif bool(L["on"]) and _dof_zone.x > 0.0:
			_state_lbl.text = "Mise au point %.1f m   zone nette %.1f - %s" % [_foc_s, _dof_zone.x, "infini" if _dof_zone.y < 0.0 else "%.1f m" % _dof_zone.y]
		else:
			_state_lbl.text = ""
	if _overlay != null and _overlay.visible:
		_overlay.queue_redraw()


func _msg(text: String) -> void:
	if _toast_lbl != null:
		_toast_lbl.text = text
	_toast_t = 4.0


func _changed() -> void:
	_dirty = true
	_save_t = 0.0


# --- Sauvegarde -------------------------------------------------------------------------

func _save() -> void:
	_dirty = false
	var arr: Array = []
	for k in kf:
		var p: Vector3 = k["p"]
		arr.append([float(k["t"]), bool(k["rel"]), p.x, p.y, p.z, float(k["yaw"]), float(k["pitch"]),
				float(k["fov"]), bool(k["aim"]), bool(k["ease"]),
				float(k.get("fstop", 2.8)), float(k.get("focus", 8.0)), bool(k.get("af", true)),
				bool(k.get("cut", false))])
	var data := {"src": src, "kf": arr, "O": O, "M": M, "F": F, "T": T, "S": S, "L": L, "v": SAVE_V}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	var data: Variant = JSON.parse_string(txt)
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	src = String(d.get("src", src))
	if src not in ["orbit", "track", "free", "pov"]:
		src = "orbit"
	for pair in [[O, "O"], [M, "M"], [F, "F"], [T, "T"], [S, "S"], [L, "L"]]:
		var dst: Dictionary = pair[0]
		var got: Variant = d.get(pair[1], null)
		if got is Dictionary:
			for key in (got as Dictionary).keys():
				if dst.has(key):
					dst[key] = (got as Dictionary)[key]
	if int(d.get("v", 1)) < 2:
		M["on"] = false
	kf.clear()
	var arr: Variant = d.get("kf", [])
	if arr is Array:
		for a in (arr as Array):
			if a is Array and (a as Array).size() >= 10:
				var r: Array = a
				kf.append({"t": float(r[0]), "rel": bool(r[1]), "p": Vector3(float(r[2]), float(r[3]), float(r[4])),
						"yaw": float(r[5]), "pitch": float(r[6]), "fov": float(r[7]), "aim": bool(r[8]), "ease": bool(r[9]),
						"fstop": float(r[10]) if r.size() > 10 else 2.8, "focus": float(r[11]) if r.size() > 11 else 8.0,
						"af": bool(r[12]) if r.size() > 12 else true,
						"cut": bool(r[13]) if r.size() > 13 else false})
	_sort_kf()
	sel = -1
