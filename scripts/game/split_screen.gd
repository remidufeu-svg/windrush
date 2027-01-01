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
## - HUD réduit dessiné ici (vitesse, consigne, messages, course) ; le HUD complet est masqué.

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
var _hud: Control
var _saved := {}
var _skip := {}
var _uniforms: Array = []
var _msgs := [[], []]     # par joueur : [texte, genre, âge]
var _p2_dead_t := -1.0
var _built := false
var _help_t := 0.0       # rappel des touches clavier au départ (s)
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
	_msgs = [[], []]
	r2 = {}
	_help_t = 10.0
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
		_help_t = maxf(_help_t - delta, 0.0)
		PerfLog.b()
		rig2.follow(dt)
		PerfLog.e("camera_j2")
	_sync_cam_a()
	PerfLog.b()
	_sync_ocean2()
	PerfLog.e("ocean_j2")
	for m in _msgs:
		for e in m:
			e[2] += delta
		while not m.is_empty() and float(m[0][2]) > 3.2:
			m.pop_front()
	_hud.queue_redraw()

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
	var m: Array = _msgs[who]
	m.append([text, kind, 0.0])
	while m.size() > 2:
		m.pop_front()

## La cause de la chute disparaît pendant le noir.
func _clear_fall(who: int) -> void:
	_msgs[who] = (_msgs[who] as Array).filter(func(e: Array) -> bool: return e[1] != "bad")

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
				"started": false, "ocs": false, "fin": -1.0, "line_start": true}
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
				notify(1, "Départ réparé : partez", "info")
		elif leg == 0:
			if _crossed2(side, lat):
				r2.leg = 1
				notify(1, "Cap sur la bouée 1", "good")
		elif leg < n:
			if race.track_mark(r2.trk, leg - 1, pp):
				r2.leg = leg + 1
				notify(1, ("Bouée %d passée" % leg) + ("  ·  arrivée" if leg + 1 == n else ""), "good")
		elif _crossed2(side, lat):
			r2.fin = r2.t
			notify(1, "ARRIVÉE  ·  " + _fmt_t(float(r2.fin)), "good")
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

static func _fmt_t(s: float) -> String:
	return "%d:%04.1f" % [int(s) / 60, fmod(s, 60.0)]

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

# --- HUD réduit (une colonne par joueur) ---------------------------------------------------------

class _SplitHud extends Control:
	var split: Node
	var fade := [0.0, 0.0]

	func _draw() -> void:
		if split == null or not split.active:
			return
		var vs := size
		var half := vs.x * 0.5
		var s := vs.y / 1080.0
		# séparation fine entre les deux vues
		draw_rect(Rect2(half - 1.5 * s, 0, 3.0 * s, vs.y), Color(0.02, 0.03, 0.05, 1.0))
		var rk: Array = split.ranks() if split.main.mode == "race" and split.main.race.active else []
		for who in 2:
			var x0 := half * who
			var r := Rect2(x0, 0, half, vs.y)
			if fade[who] > 0.001:
				draw_rect(r, Color(0, 0, 0, fade[who]))
			_player(who, r, s, rk)

	func _txt(font: Font, pos: Vector2, text: String, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
		text = tr(text)   # mode anglais (lang_en.gd) : les textes arrivent en français
		draw_string(font, pos + Vector2(1.5, 1.5), text, align, w, fs, Color(0, 0, 0, col.a * 0.45))
		draw_string(font, pos, text, align, w, fs, col)

	func _player(who: int, r: Rect2, s: float, rk: Array) -> void:
		var p: Windsurfer = split.main.player if who == 0 else split.p2
		var inp = split.in1 if who == 0 else split.in2
		var fn := UITheme.font_num()
		var ft := UITheme.font_title(1)
		var fh := UITheme.font_hud()
		var m := 34.0 * s
		var white := Color(1, 1, 1, 0.95)
		var dim := Color(1, 1, 1, 0.6)
		# étiquette du joueur
		_txt(ft, r.position + Vector2(m, m + 30.0 * s), "J%d" % (who + 1), int(34 * s), white)
		_txt(fh, r.position + Vector2(m + 46.0 * s, m + 28.0 * s), str(inp.label()).to_upper() if inp else "", int(18 * s), dim)
		if split._help_t > 0.0 and inp != null and bool(inp.keyboard):
			_help(inp, r, s, minf(split._help_t, 1.0))
		var d := p.hud_data()
		# vitesse en bas à gauche
		var by := r.end.y - m
		var kts := float(d.get("speed_kts", 0.0))
		_txt(fn, Vector2(r.position.x + m, by - 26.0 * s), "%.1f" % kts, int(72 * s), white)
		_txt(fh, Vector2(r.position.x + m + 4.0 * s, by), "NDS  ·  MAX %.1f" % float(d.get("max_speed_kts", 0.0)), int(20 * s), dim)
		# énergie : barre fine au-dessus de la vitesse
		var en = d.get("energy", {})
		if en is Dictionary and bool(en.get("on", false)):
			var bw := 180.0 * s
			var bp := Vector2(r.position.x + m, by - 110.0 * s)
			draw_rect(Rect2(bp, Vector2(bw, 5.0 * s)), Color(1, 1, 1, 0.18))
			draw_rect(Rect2(bp, Vector2(bw * clampf(float(en.get("v", 0.0)), 0.0, 1.0), 5.0 * s)), Color(0.08, 0.47, 1.0, 0.95))
		# consigne du moment (jibe, waterstart, harnais...) au centre bas
		var pr = d.get("prompt", {})
		if pr is Dictionary and not pr.is_empty() and str(pr.get("text", "")) != "":
			var t := tr(str(pr.text))
			var key := _key_name(str(pr.get("action", "")), inp)
			if key != "":
				t = key + "  " + t
			var col := Color(1, 1, 1, 1) if not bool(pr.get("urgent", false)) else Color(0.55, 0.78, 1.0, 1)
			var py := r.end.y - 150.0 * s
			_txt(ft, Vector2(r.position.x, py), t.to_upper(), int(28 * s), col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			var fill := clampf(float(pr.get("fill", 0.0)), 0.0, 1.0)
			if fill > 0.0:
				var w := 220.0 * s
				var x := r.get_center().x - w * 0.5
				draw_rect(Rect2(x, py + 10.0 * s, w, 4.0 * s), Color(1, 1, 1, 0.2))
				draw_rect(Rect2(x, py + 10.0 * s, w * fill, 4.0 * s), Color(1, 1, 1, 0.9))
		# messages (chute, figure, course)
		var msgs: Array = split._msgs[who]
		var y := r.position.y + r.size.y * 0.24
		for e in msgs:
			var a := clampf(1.0 - (float(e[2]) - 2.6) / 0.6, 0.0, 1.0)
			var c := Color(1, 1, 1, a)
			if str(e[1]) == "bad":
				c = Color(1.0, 0.45, 0.4, a)
			elif str(e[1]) == "good":
				c = Color(0.6, 0.85, 1.0, a)
			_txt(ft, Vector2(r.position.x, y), tr(str(e[0])).to_upper(), int(30 * s), c, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			y += 38.0 * s
		# course : compte à rebours, bord, classement, cap vers la bouée
		if split.main.mode == "race" and split.main.race.active:
			_race(who, p, r, s, rk)

	func _race(who: int, p: Windsurfer, r: Rect2, s: float, rk: Array) -> void:
		var race: Race = split.main.race
		var ft := UITheme.font_title(1)
		var fn := UITheme.font_num()
		var fh := UITheme.font_hud()
		var m := 34.0 * s
		var x1 := r.end.x - m
		var white := Color(1, 1, 1, 0.95)
		var dim := Color(1, 1, 1, 0.6)
		var n := race.headings.size()
		var leg := race.leg if who == 0 else int(split.r2.get("leg", 0))
		var fin: float = (race.elapsed if race.phase == "finished" else -1.0) if who == 0 else float(split.r2.get("fin", -1.0))
		var t: float = race.elapsed if who == 0 else float(split.r2.get("t", 0.0))
		var big := ""
		var sub := ""
		if race.phase == "prep":
			big = "%d" % ceili(race.countdown)
			sub = tr("DÉPART DANS")
		elif fin >= 0.0:
			big = split._fmt_t(fin)
			sub = tr("ARRIVÉE")
		else:
			big = split._fmt_t(maxf(t, 0.0))
			sub = ("BORD %d / %d" % [leg, n]) if leg > 0 else tr("FRANCHISSEZ LA LIGNE")
		_txt(fh, Vector2(r.position.x, m + 22.0 * s), sub, int(18 * s), dim, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - m)
		_txt(fn, Vector2(r.position.x, m + 70.0 * s), big, int(48 * s), white, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - m)
		if rk.size() == 3:
			var pos := int(rk[who])
			_txt(ft, Vector2(r.position.x, m + 112.0 * s), ("%de" % pos if pos > 1 else "1er") + " / %d" % int(rk[2]), int(30 * s), white, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - m)
		if fin >= 0.0:
			return
		# flèche vers le prochain objectif, relative au cap de la planche
		var tgt: Vector2 = race._target_point() if who == 0 else split._target2()
		var pp := Vector2(p.pos.x, p.pos.z)
		var to := tgt - pp
		var dist := to.length()
		var fw := Vector2(-sin(p.yaw), -cos(p.yaw))
		var ang := fw.angle_to(to)
		var c := Vector2(x1 - 30.0 * s, m + 170.0 * s)
		var dir := Vector2(sin(ang), -cos(ang))
		var nrm := Vector2(-dir.y, dir.x)
		var L := 22.0 * s
		draw_colored_polygon(PackedVector2Array([c + dir * L, c - dir * L * 0.6 + nrm * L * 0.7, c - dir * L * 0.25, c - dir * L * 0.6 - nrm * L * 0.7]), white)
		_txt(fh, Vector2(r.position.x, c.y + 8.0 * s), "%d m" % roundi(dist), int(22 * s), white, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - m - 66.0 * s)
		x1 = x1

	## Rappel des touches du clavier de ce joueur, quelques secondes au départ.
	func _help(inp, r: Rect2, s: float, a: float) -> void:
		var fh := UITheme.font_hud()
		var rows := [["border", "BORDER"], ["deborder", "DÉBORDER"], ["gauche", "GAUCHE"], ["droite", "DROITE"],
				["saut", "SAUT"], ["manoeuvre", "MANŒUVRE"], ["pomper", "POMPER"], ["harnais", "HARNAIS"], ["vue", "VUE"]]
		var x := r.position.x + 34.0 * s
		var y := r.position.y + 120.0 * s
		var lh := 24.0 * s
		draw_rect(Rect2(x - 12.0 * s, y - 22.0 * s, 300.0 * s, lh * rows.size() + 16.0 * s), Color(0, 0, 0, 0.35 * a))
		for row in rows:
			var k := str(inp.key_label(row[0]))
			if k == "":
				continue
			_txt(fh, Vector2(x, y), k, int(18 * s), Color(1, 1, 1, 0.95 * a))
			_txt(fh, Vector2(x + 130.0 * s, y), tr(row[1]), int(18 * s), Color(1, 1, 1, 0.65 * a))
			y += lh

	## Nom court de la touche d'une action pour ce joueur (clavier ou manette).
	func _key_name(a: String, inp) -> String:
		if a == "" or not InputMap.has_action(a):
			return ""
		if inp != null and bool(inp.keyboard):
			var kl := str(inp.key_label(a))
			return ("[" + kl + "]") if kl != "" else ""
		var pad: bool = inp != null and int(inp.pad) >= 0
		for e in InputMap.action_get_events(a):
			if pad and e is InputEventJoypadButton:
				var names := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
						JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_START: "START",
						JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3"}
				return "[" + str(names.get((e as InputEventJoypadButton).button_index, "?")) + "]"
			if pad and e is InputEventJoypadMotion:
				var jm := e as InputEventJoypadMotion
				if jm.axis == JOY_AXIS_TRIGGER_RIGHT:
					return "[RT]"
				if jm.axis == JOY_AXIS_TRIGGER_LEFT:
					return "[LT]"
			if not pad and e is InputEventKey:
				var k := e as InputEventKey
				var code := k.physical_keycode
				if code != KEY_NONE:
					var lk := DisplayServer.keyboard_get_keycode_from_physical(code) if DisplayServer.get_name() != "headless" else code
					return "[" + OS.get_keycode_string(lk if lk != KEY_NONE else code) + "]"
				return "[" + OS.get_keycode_string(k.keycode) + "]"
		return ""
