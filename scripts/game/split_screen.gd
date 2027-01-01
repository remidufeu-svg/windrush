extends Node
## ÉCRAN PARTAGÉ 2 JOUEURS (FREE et RACE), coupé verticalement : joueur 1 à gauche, joueur 2 à droite.
##
## - Joueur 1 = main.player et main.camera (rien ne change pour le reste du jeu : IA, course,
##   sons, défis suivent toujours le joueur 1). Joueur 2 = un second Windsurfer avec sa caméra
##   (CameraRig dans la vue de droite), sa mer (copie d'Ocean centrée sur sa caméra : maillage
##   dense sous sa planche, son sillage, son ombre) et son suivi de course.
## - Entrées : scripts/game/split_input.gd. 2 manettes : J1 clavier + manette 1, J2 manette 2.
##   1 manette : J1 clavier, J2 manette. Windsurfer.inp route _in_str/_in_held/_in_tap.
## - Rendu : la vue principale ne dessine plus la 3D (disable_3d) ; deux SubViewport partagent
##   le même monde. Calques de rendu : mer J1 sur L_OCEAN_A, mer J2 sur L_OCEAN_B, traits de vent
##   de chaque caméra sur leur calque ; chaque caméra ignore ceux de l'autre.
## - Qualité réduite (deux images par image) : échelle de rendu plafonnée (RS_MAX), FXAA, sans MSAA.
## - HUD : le même que dans le jeu normal (scripts/ui/hud.gd), un exemplaire réduit par moitié d'écran ;
##   celui de main est masqué. Toute retouche de hud.gd vaut donc aussi ici.

const SplitInput := preload("res://scripts/game/split_input.gd")

## Choix du menu : 1 ou 2 joueurs (gardé pour la session).
static var want := false
## Joueur qui prend l'unique manette branchée (1 ou 2), choisi dans le menu.
static var pad_to := 2
## Écran partagé en cours (null sinon) : lu par le menu pause pour afficher les touches.
static var live: Node = null
## Recul des caméras en duo (remi 13 déc. : dézoomer de 15-20 %).
const DIST_K := 1.18

const L_OCEAN_A := 1 << 12
const L_OCEAN_B := 1 << 13
const L_STREAK_A := 1 << 14
const L_STREAK_B := 1 << 15
const RS_MAX := 0.62          # échelle de rendu maxi par vue en écran partagé
## voile du joueur 2 : modèle "Soleil" (orange/jaune) de la page CUSTOM, on se repère tout de suite
const SailDesign := preload("res://scripts/player/sail_design.gd")
const P2_SAIL := 2
const SIDE_GAP := 14.0
const FOV_ADD := 12.0         # vue haute et étroite : champ vertical ouvert pour garder la mer autour        # écart au départ entre les deux planchistes (m)

var main: Node
var active := false
var p2: Windsurfer
var rig2: CameraRig
var in1: RefCounted
var in2: RefCounted
var ocean2: Ocean
var cam_a: Camera3D
var _layer: CanvasLayer
var _vpc: Array = []      # SubViewportContainer x2
var _vp: Array = []       # SubViewport x2
var _hud: Control         # séparation et fondus au noir, par-dessus les deux HUD
var _huds: Array = []     # Hud x2
var _saved := {}
var _skip := {}
var _uniforms: Array = []
var _p2_dead_t := -1.0
var _built := false
var test_ai := false      # banc conteneur : les deux planchistes pilotés par AiPilot
var _pilots: Array = []

# course du joueur 2 (même règle que Race pour le joueur 1)
var r2 := {}

func setup(p_main: Node) -> void:
	main = p_main
	for k in ["cam_center", "wake_pts", "wake_s", "wake_n", "board_fx", "board_spd", "sh_on", "sh_y", "sh_tri", "sh_board", "sh_body",
			"rf_on", "rf_tri", "rf_tex", "rf_feet", "rf_head", "rf_lit"]:
		_skip[k] = true
	Input.joy_connection_changed.connect(func(_d: int, _c: bool) -> void:
		if active:
			_assign_inputs())

# --- Démarrage / arrêt ---------------------------------------------------------------------------

## Appelé à chaque lancement de mode (main._enter_game puis start_*) : démarre ou arrête.
func on_mode_started() -> void:
	var ok: bool = want and (main.mode == "free" or main.mode == "race") and not main.storm and not main.nazare \
			and not (main.disc != null and main.disc.is_active()) and not (main.tuto != null and main.tuto.active)
	if ok:
		start()
		place_p2()
	else:
		stop()

func _build_once() -> void:
	if _built:
		return
	_built = true
	p2 = Windsurfer.new()
	p2.name = "Joueur2"
	add_child(p2)
	p2.setup(main)
	# remi 14 déc. : pas de messages d'état (info / good) pour les joueurs, comme J1
	p2.notify.connect(func(t: String, k: String) -> void:
		if k != "info" and k != "good":
			notify(1, t, k))
	p2.sound.connect(_p2_sound)
	p2.died.connect(_p2_died)
	p2.visible = false
	p2.process_mode = Node.PROCESS_MODE_DISABLED

	ocean2 = Ocean.new()
	ocean2.name = "MerJ2"
	ocean2.waves = main.waves
	ocean2.terrain = main.terrain
	ocean2.wind = main.wind
	ocean2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean2)
	ocean2.visible = false

	_layer = CanvasLayer.new()
	_layer.layer = -1          # sous le post-traitement (calque 0) et le HUD
	add_child(_layer)
	for i in 2:
		var c := SubViewportContainer.new()
		c.stretch = true
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.anchor_top = 0.0
		c.anchor_bottom = 1.0
		c.anchor_left = 0.5 * i
		c.anchor_right = 0.5 * (i + 1)
		_layer.add_child(c)
		var v := SubViewport.new()
		v.handle_input_locally = false
		v.audio_listener_enable_3d = false
		c.add_child(v)
		_vpc.append(c)
		_vp.append(v)
	cam_a = Camera3D.new()
	_vp[0].add_child(cam_a)
	rig2 = CameraRig.new()
	rig2.player = p2
	rig2.waves = main.waves
	rig2.main = main
	_vp[1].add_child(rig2)
	rig2.set_process_unhandled_input(false)
	p2.cam_rig = rig2
	p2.ocean_over = ocean2
	p2.feel.connect(func(a: float) -> void: rig2.impulse(a))
	p2.surge.connect(func(a: float) -> void: rig2.surge(a))

	var hl := CanvasLayer.new()
	hl.layer = 1
	add_child(hl)
	for i in 2:
		var half := Control.new()
		half.clip_contents = true    # rien ne déborde chez l'autre joueur
		half.mouse_filter = Control.MOUSE_FILTER_IGNORE
		half.anchor_left = 0.5 * i
		half.anchor_right = 0.5 * (i + 1)
		half.anchor_bottom = 1.0
		hl.add_child(half)
		var h := Hud.new()
		h.view_cam = cam_a if i == 0 else rig2
		h.view_rig = main.camera if i == 0 else rig2
		h.view_player = main.player if i == 0 else p2
		h.view_tag = "J%d" % (i + 1)
		h.view_fins = i == 0
		h.view_shade = i == 0
		half.add_child(h)
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # après add_child : Hud._ready pose ses ancres
		_huds.append(h)
	_hud = _SplitHud.new()
	_hud.split = self
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hl.add_child(_hud)
	_layer.visible = false
	hl.visible = false

func start() -> void:
	_build_once()
	if active:
		_assign_inputs()
		return
	active = true
	_assign_inputs()
	var oc: Ocean = main.ocean
	ocean2.mat = oc.mat.duplicate() as ShaderMaterial
	ocean2.mesh = oc.mesh
	ocean2.material_override = ocean2.mat
	ocean2._cl_set = false
	_uniforms.clear()
	for u in oc.mat.shader.get_shader_uniform_list():
		var n := str(u.get("name", ""))
		if n != "" and not _skip.has(n):
			_uniforms.append(n)
	_saved = {
		"ocean_layers": oc.layers,
		"streaks": main.camera.streaks.layers if main.camera.streaks else 1,
	}
	oc.layers = L_OCEAN_A
	ocean2.layers = L_OCEAN_B
	ocean2.visible = true
	if main.camera.streaks:
		main.camera.streaks.layers = L_STREAK_A
	if rig2.streaks:
		rig2.streaks.layers = L_STREAK_B
	cam_a.cull_mask = 0xFFFFF & ~(L_OCEAN_B | L_STREAK_B)
	rig2.cull_mask = 0xFFFFF & ~(L_OCEAN_A | L_STREAK_A)
	rig2.current = true
	cam_a.current = true
	main.camera.fov_add = FOV_ADD
	rig2.fov_add = FOV_ADD
	main.camera.dist_k = DIST_K
	rig2.dist_k = DIST_K
	live = self
	p2.process_mode = Node.PROCESS_MODE_INHERIT
	p2.visible = true
	p2.apply_gear()
	if main.crowd != null and main.crowd.has_method("_sail_material"):
		main.crowd._sail_material(p2, {"sail_design": SailDesign.preset(P2_SAIL)})
	_views_big(true)
	_layer.visible = true
	_hud.get_parent().visible = true
	apply_quality()
	r2 = {}
	main.hud.mirrors = _huds
	for h: Hud in _huds:
		h.split_reset()
	if test_ai:
		_setup_test_ai()

## Hors écran partagé, les deux vues tiennent dans 2 pixels : arrêtées à leur taille, elles gardaient 250 à 350 Mo de
## mémoire vidéo en 4K jusqu'à la fermeture du jeu.
func _views_big(on: bool) -> void:
	for i in _vp.size():
		(_vpc[i] as SubViewportContainer).stretch = on
		if not on:
			(_vp[i] as SubViewport).size = Vector2i(2, 2)

func stop() -> void:
	if not active:
		return
	active = false
	_susp = false
	_p1_dead_t = -1.0
	_p2_dead_t = -1.0
	main.player.inp = null
	main.camera.fov_add = 0.0
	main.camera.dist_k = 1.0
	live = null
	main.player.ai = null if _pilots.size() > 0 else main.player.ai
	main.ocean.layers = int(_saved.get("ocean_layers", 1))
	if main.camera.streaks:
		main.camera.streaks.layers = int(_saved.get("streaks", 1))
	ocean2.visible = false
	p2.visible = false
	p2.process_mode = Node.PROCESS_MODE_DISABLED
	if p2.wake:
		p2.wake.clear()
	_layer.visible = false
	_hud.get_parent().visible = false
	main.hud.mirrors = []
	for v in _vp:
		(v as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	_views_big(false)
	main.get_viewport().disable_3d = false
	if main.hud and main.mode != "menu" and main.mode != "setup":
		main.hud.visible = true
	_pilots.clear()

## Un seul clavier : J1 en ZQSD (+ E, Q, F, espace...), J2 aux flèches (+ Ctrl/Maj droits,
## Entrée, pavé numérique). Les manettes s'ajoutent : 2 manettes = une chacun, une seule =
## au joueur choisi dans le menu (pad_to, J2 par défaut). Le clavier reste actif dans tous les cas.
func _assign_inputs() -> void:
	var pads := Input.get_connected_joypads()
	var pa := -1
	var pb := -1
	if pads.size() >= 2:
		pa = pads[0]
		pb = pads[1]
	elif pads.size() == 1:
		if pad_to == 1:
			pa = pads[0]
		else:
			pb = pads[0]
	in1 = SplitInput.new("zqsd", pa)
	in2 = SplitInput.new("fleches", pb)
	main.player.inp = in1
	if p2 != null:
		p2.inp = in2
	if _huds.size() == 2:
		_huds[0].view_inp = in1
		_huds[1].view_inp = in2

## Qualité des deux vues : échelle de rendu plafonnée, FXAA, pas de MSAA ni de TAA.
func apply_quality() -> void:
	if not active:
		return
	var rs := minf(float(Settings.get_q("render_scale")), RS_MAX)
	for v: SubViewport in _vp:
		v.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if rs < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
		v.scaling_3d_scale = rs
		v.msaa_3d = Viewport.MSAA_DISABLED
		v.use_taa = false
		v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if Settings.get_q("fxaa") else Viewport.SCREEN_SPACE_AA_DISABLED
		v.positional_shadow_atlas_size = 0

## Joueur 2 : à côté du joueur 1, au départ de la course ou du mode libre.
func place_p2() -> void:
	if not active:
		return
	p2.respawn(_p2_spawn())
	p2.score = 0
	p2.max_speed = 0.0
	rig2.reset()

func _p2_spawn() -> Dictionary:
	var sp: Dictionary = main.race.get_spawn() if main.mode == "race" else {"pos": main.player.pos, "yaw": main.player.yaw}
	var yaw := float(sp.get("yaw", 0.0))
	var p0: Vector3 = sp.get("pos", main.player.pos)
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var best := p0 + right * SIDE_GAP
	for k in [1.0, -1.0, 2.0, -2.0]:
		var c: Vector3 = p0 + right * SIDE_GAP * k
		if main.terrain.height(c.x, c.z) < -1.5:
			best = c
			break
	return {"pos": Vector3(best.x, 0.0, best.z), "yaw": yaw}

# --- Boucle --------------------------------------------------------------------------------------

## Avant le tick du joueur 1 (main._process) : lit les entrées des deux joueurs pour l'image.
func pre_tick() -> void:
	if not active:
		return
	in1.poll()
	in2.poll()

func _process(delta: float) -> void:
	if not active:
		return
	# écran Matériel ouvert depuis la pause : on met l'écran partagé de côté, il reprend au retour
	_suspend(main.mode != "free" and main.mode != "race")
	if _susp:
		return
	var dt := minf(delta, 0.05)
	# la pause fige la 3D (main._freeze_frame) : on coupe aussi nos deux rendus
	var frozen: bool = main._img_frozen
	for v: SubViewport in _vp:
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED if frozen else SubViewport.UPDATE_ALWAYS
	main.get_viewport().disable_3d = true
	if main.hud:
		main.hud.visible = false
	# pause : le menu affiche les touches des deux joueurs, on retire le HUD des moitiés
	_hud.get_parent().visible = not main.paused
	var sim: bool = not main.paused and not main._tuto_hold and not (main.photo != null and main.photo.active)
	if sim:
		for p in _pilots:
			p.update(dt)
		PerfLog.b()
		p2.tick(dt)
		PerfLog.e("j2")
		_rules(p2)
		_race_tick(dt)
		if _p1_dead_t >= 0.0:
			_p1_dead_t += dt
			if _p1_dead_t > 1.6:
				_p1_dead_t = -1.0
				main.player.recover()
				_clear_fall(0)
				main.camera.reset()
		if _p2_dead_t >= 0.0:
			_p2_dead_t += dt
			if _p2_dead_t > 1.6:
				_p2_dead_t = -1.0
				p2.recover()
				_clear_fall(1)
				rig2.reset()
		_hold_restart(delta)
		if in1.tapped("vue"):
			main.camera.cycle()
		if in2.tapped("vue"):
			rig2.cycle()
		PerfLog.b()
		rig2.follow(dt)
		PerfLog.e("camera_j2")
	_sync_cam_a()
	PerfLog.b()
	_sync_ocean2()
	PerfLog.e("ocean_j2")
	PerfLog.b()
	_update_huds()
	PerfLog.e("hud_duo")
	_hud.queue_redraw()

## Les deux HUD : mêmes données que dans main._process, course du joueur 2 comprise.
func _update_huds() -> void:
	var photo: bool = main.photo != null and main.photo.active
	var racing: bool = main.mode == "race" and main.race.active
	var rk: Array = ranks() if racing else []
	for i in 2:
		var h: Hud = _huds[i]
		var rig: CameraRig = main.camera if i == 0 else rig2
		h.visible = not main.paused and not photo and rig.mode != 5 and bool(Settings.q.get("dbg_hud", true))
		if not h.visible:
			continue
		var d: Dictionary = (main.player if i == 0 else p2).hud_data()
		d["race"] = {}
		if racing:
			d["race"] = main.race.hud_data() if i == 0 else _race_hud2()
			d["race"].merge({"rank": rk[i], "field": rk[2]}, true)
		d["fps"] = Engine.get_frames_per_second()
		h.hold_override = main.hud.hold_override if i == 0 else ({"id": "restart", "action": "recommencer",
				"text": "Retour au départ", "fill": clampf(_r2_hold / 0.9, 0.0, 1.0), "urgent": false} if _r2_hold > 0.08 else {})
		h.update_data(d)

func _rules(p: Windsurfer) -> void:
	var cap := float(Settings.max_speed_kts)
	if cap > 0.0 and p.vh.length() > cap * Settings.KTS:
		p.vh = p.vh.normalized() * cap * Settings.KTS
	if Settings.energy_inf and p.energy != null and p.energy.on:
		p.energy.value = 1.0
		p.energy.exhausted = false

## Joueur 2 : maintenir « recommencer » sur sa manette = retour au départ (le joueur 1 garde
## le sien dans main._tick_restart_hold, lu sur ses propres appareils).
var _r2_hold := 0.0
var _r2_lock := false
func _hold_restart(delta: float) -> void:
	var held: bool = in2.held("recommencer")
	if not held:
		_r2_lock = false
		_r2_hold = 0.0
		return
	if _r2_lock:
		return
	_r2_hold += delta
	if _r2_hold >= 0.9:
		_r2_hold = 0.0
		_r2_lock = true
		p2.energy.spend(Energy.RESTART_COST)
		place_p2()

func _sync_cam_a() -> void:
	var c: Camera3D = main.camera
	cam_a.global_transform = c.global_transform
	cam_a.fov = c.fov
	cam_a.near = c.near
	cam_a.far = c.far
	cam_a.h_offset = c.h_offset
	cam_a.v_offset = c.v_offset
	cam_a.attributes = c.attributes
	cam_a.environment = c.environment

func _sync_ocean2() -> void:
	var a: ShaderMaterial = main.ocean.mat
	var b: ShaderMaterial = ocean2.mat
	if ocean2.mesh != main.ocean.mesh:
		ocean2.mesh = main.ocean.mesh
	for n in _uniforms:
		b.set_shader_parameter(n, a.get_shader_parameter(n))
	ocean2.tick(rig2.global_position, main.time_s, -main.sky.sun_dir())
	ocean2.update_rig_reflect(p2, main.sky)

# --- Événements du joueur 2 ---------------------------------------------------------------------

func notify(who: int, text: String, kind: String) -> void:
	if who < _huds.size():
		_huds[who].notify(text, kind)

## La cause de la chute disparaît pendant le noir.
func _clear_fall(who: int) -> void:
	_huds[who].clear_fall()

func _p2_sound(snd: String) -> void:
	var heard: String = p2.rock_sound(snd)
	if main.sfx and heard != "":
		main.sfx.play(heard, -4.0)
	if snd == "land":
		rig2.impulse(0.7)
	elif snd == "catapult" or snd == "splash_big":
		rig2.impulse(1.0)

var _p1_dead_t := -1.0
func p1_died(reason: String) -> void:
	if _p1_dead_t >= 0.0:
		return
	notify(0, reason, "bad")
	if main.sfx:
		main.sfx.play("rock_hit" if Windsurfer.is_rock(reason) else "splash_big")
	main.camera.impulse(1.2)
	_p1_dead_t = 0.0

var _susp := false
func _suspend(on: bool) -> void:
	if on == _susp:
		return
	_susp = on
	_layer.visible = not on
	_hud.get_parent().visible = not on
	p2.visible = not on and main.mode != "menu"
	for v: SubViewport in _vp:
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED if on else SubViewport.UPDATE_ALWAYS
	if on:
		main.get_viewport().disable_3d = false

func _p2_died(reason: String) -> void:
	if _p2_dead_t >= 0.0:
		return
	notify(1, reason, "bad")
	rig2.impulse(1.2)
	_p2_dead_t = 0.0

## Chute du joueur 2 : fondu au noir sur sa moitié d'écran seulement.
func fall_fade(change: Callable) -> bool:
	if not active:
		return false
	var who := 1 if change.get_object() == p2 else 0
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _hud.fade[who] = v, 0.0, 1.0, 0.28)
	tw.tween_callback(func() -> void:
		change.call()
		_clear_fall(who)
		(rig2 if who == 1 else main.camera).reset())
	tw.tween_interval(0.3)
	tw.tween_method(func(v: float) -> void: _hud.fade[who] = v, 1.0, 0.0, 0.5)
	return true

## Ctrl/Maj de droite (touches du J2) : seul l'événement dit de quel côté vient la touche.
func _input(e: InputEvent) -> void:
	SplitInput.note_event(e)

# --- Course du joueur 2 ---------------------------------------------------------------------------

func _race_tick(dt: float) -> void:
	var race: Race = main.race
	if main.mode != "race" or race == null or not race.active or race.headings.is_empty():
		return
	if r2.is_empty():
		r2 = {"leg": 0, "trk": Race.new_tracker(), "have": false, "ps": 0.0, "pl": 0.0, "t": 0.0,
				"started": false, "ocs": false, "fin": -1.0, "fin_t": 0.0, "side": -1.0, "line_start": true}
	var pp := Vector2(p2.pos.x, p2.pos.z)
	var n := race.headings.size()
	var leg := int(r2.leg)
	var line_c: Vector2 = race.finish_c if leg == n else race.start_c
	var h: Vector2 = race.headings[n - 1] if leg == n else race.headings[0]
	var side := (pp - line_c).dot(h)
	var lat := (pp - line_c).dot(Vector2(-h.y, h.x))
	if not bool(r2.have) or (leg == n and bool(r2.line_start)):
		r2.ps = side
		r2.pl = lat
	r2.side = side
	if float(r2.fin) >= 0.0:
		r2.fin_t += dt
	if not bool(r2.started) and race.phase != "prep":
		r2.started = true
		r2.t = race.elapsed
		if side > 0.0:
			r2.ocs = true
			notify(1, "DÉPART VOLÉ", "bad")
	if bool(r2.started) and float(r2.fin) < 0.0:
		r2.t += dt
		if bool(r2.ocs):
			if side < 0.0:
				r2.ocs = false
				notify(1, "Partez !", "good")
		elif leg == 0:
			if _crossed2(side, lat):
				r2.leg = 1
		elif leg < n:
			if race.track_mark(r2.trk, leg - 1, pp):
				r2.leg = leg + 1
				notify(1, "Bouée %d" % leg, "good")
				if leg + 1 == n:
					notify(1, "Dernier bord", "info")
		elif _crossed2(side, lat):
			r2.fin = r2.t
			notify(1, "Arrivée  ·  " + Race._fmt(float(r2.fin)), "good")
	r2.ps = side
	r2.pl = lat
	r2.have = true
	r2.line_start = int(r2.leg) != n

func _crossed2(side: float, lat: float) -> bool:
	if not bool(r2.have):
		return false
	var ps := float(r2.ps)
	if not (ps < 0.0 and side >= 0.0):
		return false
	var t := ps / (ps - side) if absf(ps - side) > 1e-6 else 0.0
	return absf(lerpf(float(r2.pl), lat, t)) <= Race.LINE_HALF + 3.0

func _target2() -> Vector2:
	var race: Race = main.race
	var leg := int(r2.get("leg", 0))
	var n := race.headings.size()
	if leg <= 0:
		return race.start_c
	if leg >= n:
		return race.finish_c
	return race.gybe_marks[leg - 1]

## Données de course du joueur 2, au format de Race.hud_data (le reste du parcours est commun).
func _race_hud2() -> Dictionary:
	var race: Race = main.race
	var d := race.hud_data()
	if r2.is_empty():
		return d
	var n := race.headings.size()
	var leg := int(r2.leg)
	var k := leg - 1
	var phase := "prep"
	if float(r2.fin) >= 0.0:
		phase = "finished"
	elif bool(r2.started):
		phase = "ocs" if bool(r2.ocs) else "racing"
	var nk := "line"
	var side := 0
	if leg >= n:
		nk = "finish"
	elif leg >= 1:
		nk = race._kind(k)
		side = race.mark_side(k)
		if nk == "gate":
			var gp := Vector2(-race._t.y, race._t.x) * Race.GATE_HALF
			d["gate_a"] = race.gybe_marks[k] - gp
			d["gate_b"] = race.gybe_marks[k] + gp
	var on_mark: bool = int(r2.trk.get("k", -1)) == k
	var tgt := _target2()
	d.merge({
		"phase": phase,
		"leg": leg,
		"elapsed_s": float(r2.t),
		"line_side": float(r2.side),
		"fin_t": float(r2.fin_t),
		"best_s": 0.0,          # le record enregistré est celui du joueur 1
		"next_kind": nk,
		"next_side": side,
		"next_xz": tgt,
		"next_dist": tgt.distance_to(Vector2(p2.pos.x, p2.pos.z)),
		"round_stage": int(r2.trk.get("stage", 0)) if on_mark else 0,
		"round_wrong": on_mark and bool(r2.trk.get("wrong", false)),
	}, true)
	return d

## Classement des deux joueurs parmi les IA : [rang J1, rang J2, partants].
func ranks() -> Array:
	var race: Race = main.race
	var cr = main.crowd
	var e: Array = []   # [joueur (0, 1, -1 IA), arrivé (temps ou -1), progression]
	var p1p := Vector2(main.player.pos.x, main.player.pos.z)
	var f1 := race.elapsed if race.phase == "finished" else -1.0
	e.append([0, f1, float(race.leg) * 100000.0 - p1p.distance_to(race._target_point())])
	var p2p := Vector2(p2.pos.x, p2.pos.z)
	e.append([1, float(r2.get("fin", -1.0)), float(r2.get("leg", 0)) * 100000.0 - p2p.distance_to(_target2())])
	if cr != null and cr.mode == "race":
		for i in cr._active:
			var w: Windsurfer = cr.riders[i]
			var q := Vector2(w.pos.x, w.pos.z)
			e.append([-1, float(cr.mem[i].get("fin", -1.0)), cr._progress(int(cr.mem[i].get("leg", 0)), q, cr._race_target(i))])
	e.sort_custom(func(a: Array, b: Array) -> bool:
		var fa := float(a[1]) >= 0.0
		var fb := float(b[1]) >= 0.0
		if fa != fb:
			return fa
		if fa:
			return float(a[1]) < float(b[1])
		return float(a[2]) > float(b[2]))
	var r := [0, 0, e.size()]
	for i in e.size():
		if int(e[i][0]) >= 0:
			r[int(e[i][0])] = i + 1
	return r

# --- Banc conteneur ------------------------------------------------------------------------------

func _setup_test_ai() -> void:
	_pilots.clear()
	for w: Windsurfer in [main.player, p2]:
		var p := AiPilot.new()
		p.setup(w, main, 11 + _pilots.size())
		p.style = "speed"
		p.configure()
		w.ai = p
		var fw := Vector2(-sin(w.yaw), -cos(w.yaw))
		p.set_goal(Vector2(w.pos.x, w.pos.z) + fw * 600.0)
		_pilots.append(p)

# --- Par-dessus les deux HUD : séparation et fondus au noir ---------------------------------------

class _SplitHud extends Control:
	var split: Node
	var fade := [0.0, 0.0]

	func _draw() -> void:
		if split == null or not split.active:
			return
		var half := size.x * 0.5
		var s := size.y / 1080.0
		for who in 2:
			if fade[who] > 0.001:
				draw_rect(Rect2(half * who, 0, half, size.y), Color(0, 0, 0, fade[who]))
		draw_rect(Rect2(half - 1.5 * s, 0, 3.0 * s, size.y), Color(0.02, 0.03, 0.05, 1.0))
