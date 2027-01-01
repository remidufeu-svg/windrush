extends Node3D
## Événement DAUPHINS (23 déc., demande de remi) : 2 à 4 dauphins arrivent, nagent près du joueur,
## sautent autour de lui puis repartent (24 à 36 s). Rare, au large seulement (eau profonde).
##
## Coût : modèle (assets/fx/dolphin/LPP.fbx), dauphins et émetteurs sont préparés derrière l'écran
## de chargement (prepare) et réutilisés d'un événement à l'autre ; hors événement tout est caché.
## Avant le 26 déc. ils étaient construits en pleine partie : chute de FPS à l'apparition (remi).
##   - nage en surface : le centre du corps ondule autour de la mer (dos qui sort, souffle), tangage
##     donné par la vitesse verticale, animation du squelette (queue) à la vitesse de nage ;
##   - saut : arc balistique (g = 9,8) à la vitesse du planchiste, le corps suit la trajectoire, vrille
##     0 à 2 tours autour de son axe, salto rare ; à l'entrée : couronne d'eau, colonne qui rejaillit,
##     cratère et ronds dans la mer (Ocean.add_ring_splash), bruit d'eau, plongée ;
##   - trajectoires (25 déc., remi : beaucoup plus près) : chacun a sa place dans le repère du
##     planchiste (SLOTS : deux flancs, l'étrave, le petit en retrait), à 3-4 m sur les côtés et 5-6 m
##     devant ; à l'arrêt ils tournent autour de lui. Garde KEEP_OUT aux planchistes, ne saute
##     jamais si l'arc passe à moins de JUMP_CLEAR ;
##   - LOD : yeux < 30 m, ombre < 55 m, animation 1 image sur 3 au-delà de 60 m, masqué > 170 m.
## Récompense : jusqu'à 250 FINS par événement, 750 par lancement du jeu (aucun exploit possible :
## délai de 8 min entre deux événements automatiques, cumul plafonné).
## Créé par main (preload, sans class_name). Débug : touche F3 > Développement > Lancer les dauphins.

const SprayFxScript := preload("res://scripts/player/spray_fx.gd")
const Wallet = preload("res://scripts/core/wallet.gd")

const MODEL_PATH := "res://assets/fx/dolphin/LPP.fbx"
const TEX_ALBEDO := "res://assets/fx/dolphin/dolphin_albedo.jpg"
const TEX_NORMAL := "res://assets/fx/dolphin/dolphin_normal.jpg"
## Le modèle : avant = +Z, haut = +Y, longueur 3,14 m, centre du corps en (0,07 ; -1,6 ; -0,16).
const MODEL_OFFSET := Vector3(-0.07, 1.6, 0.16)
const G := 9.81

const MIN_DEPTH_AUTO := 14.0    # profondeur d'eau exigée (m) pour un événement automatique
const MIN_DEPTH_DEBUG := 3.0
const ARM_TIME := 150.0         # jamais avant 2 min 30 de balade
const COOLDOWN := 480.0         # 8 min entre deux événements automatiques
const ROLL_EVERY := 20.0        # un tirage toutes les 20 s...
const ROLL_P := 0.05            # ...à 5 % : en moyenne un événement toutes les 7 minutes
# --- Distances aux planchistes (m) : TOUT SE RÈGLE ICI ---
const KEEP_OUT := 2.6           # distance minimale aux planchistes (planche et voile comprises)
const KEEP_OUT_SOFT := 0.7      # zone de répulsion douce au-delà de KEEP_OUT
const JUMP_CLEAR := 2.7         # un arc de saut reste à plus de 2,7 m de tout planchiste
const TURN_RATE := 2.6          # vitesse de virage des dauphins (rad/s)
# Places autour du planchiste : (m sur le côté, m devant). Toujours devant le mât : visibles en
# poursuite, en vue rapprochée et en POV.
const SLOTS := {"flanc_d": Vector2(3.0, 3.0), "flanc_g": Vector2(-3.0, 3.6), "etrave": Vector2(1.5, 6.0), "petit": Vector2(-3.6, 1.8)}
const TEAMS := {2: ["flanc_d", "etrave"], 3: ["flanc_d", "etrave", "petit"], 4: ["flanc_d", "flanc_g", "etrave", "petit"]}
const SWAY_SIDE := 0.35         # balancement lent autour de la place (m)
const SWAY_FWD := 0.8
const ORBIT_R := 4.2            # planchiste presque à l'arrêt : ils tournent autour de lui à cette distance
const CATCH_UP := 7.0           # m/s de plus que le planchiste, au maximum, pour reprendre sa place
const SPEED_MAX := 26.0         # vitesse de nage max (m/s) pour suivre le joueur
const PRESENCE_DIST := 25.0     # à moins de 25 m = présence comptée pour les FINS
const JUMP_SEEN_DIST := 25.0    # un saut compte pour les FINS à moins de 25 m
const FINS_BASE := 60
const FINS_PER_JUMP := 25
const FINS_MAX := 250
const SESSION_CAP := 750
# Les gerbes suivent « effets photoréalistes » (Settings.fx), pas la clé « spray » : celle-ci coupe les
# gerbes de la planche, elle est éteinte par défaut et rendait les dauphins sans aucune éclaboussure.
const MAX_DOLPHINS := 4
const NEAR_A := 2.0             # m : gerbe invisible plus près de l'objectif, et plus dessinée
const NEAR_B := 4.5             # m : gerbe entière au-delà
const POOL := 10                # groupes de particules : 2 par réception (couronne, colonne), 1 par sortie
enum { K_EXIT, K_CROWN, K_COLUMN }

enum St { SWIM, AIR }

class Dol:
	var root: Node3D
	var model: Node3D
	var ap: AnimationPlayer
	var body: MeshInstance3D
	var eyes: Array = []
	var pos := Vector3.ZERO
	var hdg := 0.0                # cap : avant = (sin h, cos h)
	var spd := 7.0
	var st := St.SWIM
	var off := -2.0               # centre du corps au-dessus de la mer (m)
	var voff := 0.0
	var vy := 0.0                 # vitesse verticale en l'air
	var air_t := 0.0
	var air_T := 1.5
	var turns := 0
	var flip := false
	var jump_v := 7.5
	var next_jump := 4.0
	var dive_t := 0.0
	var exited := false
	var wy := 0.0
	var phase := 0.0
	var slot := Vector2(3.0, 3.0)
	var ph_a := 0.0
	var ph_b := 0.0
	var scl := 0.9
	var pitch := 0.0
	var anim_acc := 0.0
	var lod := 0
	var jumps := 0
	var calf := false
	var id := 0

var main: Node
var active := false
var dolphins: Array = []
var _tt := 0.0                  # temps depuis le début de l'événement
var _dur := 30.0
var _min_depth := MIN_DEPTH_AUTO
var _manual := false
var _near_t := 0.0
var _jump_seen := 0
var _leaving := false
var _tpl: Node3D                # modèle nettoyé, hors arbre
var _mat: StandardMaterial3D
var _task := -1
var _pending := false
var _pending_manual := false
var _nodes: Array = []           # dauphins construits, cachés hors événement
var _pool: Array = []
var _mats: Array[ShaderMaterial] = []   # nappes, gouttes, brume
var _pi := 0
var _arm := 0.0
var _cool := 0.0
var _roll := ROLL_EVERY
var _was_free := false
var _frame := 0
var _course := Vector2(0.0, -1.0)   # route du planchiste, lissée (un 360 ne fait pas tourner les dauphins)
var _late: Array = []            # colonnes d'eau à venir : [délai, position, cap, force]
var _rng := RandomNumberGenerator.new()
static var _session_fins := 0

func setup(p_main: Node) -> void:
	main = p_main
	top_level = true
	_rng.randomize()
	visible = false

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _tpl != null and is_instance_valid(_tpl):
		_tpl.free()
	_tpl = null

# --- API ---------------------------------------------------------------------

## Lance l'événement. manual : depuis le debug (pas de profondeur exigée, mais de l'eau quand même).
## Renvoie false si rien n'est lancé.
func start(manual := false) -> bool:
	if active or _pending or main == null:
		return false
	if main.mode != "free" or main.player == null:
		_note("Lance d'abord le mode libre", "warn")
		return false
	if main.netgame != null and main.netgame.active:
		return false
	_pending = true
	_pending_manual = manual
	if _tpl == null and _task < 0:
		_task = WorkerThreadPool.add_task(_prep, false, "dauphins")
	return true

func stop() -> void:
	_pending = false
	if active:
		_end(false)

func is_running() -> bool:
	return active or _pending

## Construit un morceau (un dauphin ou un groupe de particules). Renvoie false quand tout est prêt :
## main l'appelle entre deux images du chargement.
func prepare() -> bool:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _tpl == null:
		_prep()      # sur le fil principal : pas de tâche de plus pendant la compilation des shaders
		return _tpl != null
	if _nodes.size() < MAX_DOLPHINS:
		_nodes.append(_build_node())
		return true
	if _pool.size() < POOL:
		_pool.append(_make_group())
		return true
	return false

## Montre tout devant la caméra, gerbes lancées, sous l'écran de chargement : les shaders se compilent
## et les textures montent dans la carte graphique à ce moment-là. on = false : tout est caché.
func warm_up(cam: Transform3D, on: bool) -> void:
	visible = on
	for i in _nodes.size():
		var root: Node3D = _nodes[i].root
		root.visible = on
		if on:
			root.global_transform = Transform3D(cam.basis, cam * Vector3((i - 1.5) * 1.5, 1.0, -9.0))
	for i in _pool.size():
		if on:
			_burst(cam * Vector3(0.0, -1.0, -9.0), Vector2(0.0, 1.0), 1.0, K_CROWN)
		else:
			for e: GPUParticles3D in _pool[i]:
				e.emitting = false

# --- Préparation du modèle (thread) ---------------------------------------------

func _prep() -> void:
	var ps := ResourceLoader.load(MODEL_PATH) as PackedScene
	if ps == null:
		push_warning("Dauphins : modèle introuvable (%s)" % MODEL_PATH)
		return
	var n := ps.instantiate() as Node3D
	# l'export contient 544 petits cubes parasites sous la racine : on les enlève avant tout
	var junk: Array = []
	for c in n.get_children():
		if str(c.name).begins_with("Cube_"):
			junk.append(c)
	for c in junk:
		n.remove_child(c)
		c.free()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(TEX_ALBEDO)
	mat.normal_enabled = true
	mat.normal_texture = load(TEX_NORMAL)
	mat.normal_scale = 0.7
	mat.roughness = 0.34
	mat.metallic_specular = 0.6
	mat.clearcoat_enabled = true       # peau mouillée
	mat.clearcoat = 0.35
	mat.clearcoat_roughness = 0.2
	mat.rim_enabled = true
	mat.rim = 0.12
	mat.rim_tint = 0.6
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# langue (rouge) et dents (11 000 sommets pour presque rien) : jamais visibles de la mer
	var drop: Array = []
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var nm := str(m.name)
		if nm == "untitled1_2_002" or nm == "Plane_005":
			drop.append(m)
		else:
			m.set_surface_override_material(0, mat)
	for m in drop:
		m.get_parent().remove_child(m)
		m.free()
	var anim := n.find_children("*", "AnimationPlayer", true, false)
	if not anim.is_empty():
		var a: Animation = (anim[0] as AnimationPlayer).get_animation("Scene")
		if a != null:
			a.loop_mode = Animation.LOOP_LINEAR
	_mat = mat
	_tpl = n

# --- Boucle ---------------------------------------------------------------------

## Appelé chaque image par main (dt = 0 en pause, en mode photo, pendant la mort).
func tick(dt: float) -> void:
	if main == null:
		return
	_frame += 1
	var free_ok: bool = main.mode == "free" and not main.split.active
	if not free_ok:
		if active:
			_end(false)
		_pending = false
		_was_free = false
		return
	if not _was_free:
		_was_free = true
		_arm = ARM_TIME
		_roll = ROLL_EVERY
	if _pending:
		if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		if _task < 0:
			_pending = false
			if _tpl != null:
				_begin(_pending_manual)
			else:
				_note("Dauphins : modèle introuvable", "warn")
	if dt <= 0.0:
		return
	if not active:
		_cool = maxf(0.0, _cool - dt)
		_arm = maxf(0.0, _arm - dt)
		_roll -= dt
		if _roll <= 0.0:
			_roll = ROLL_EVERY
			if _arm <= 0.0 and _cool <= 0.0 and not _pending and _eligible() and _rng.randf() < ROLL_P:
				start(false)
		return
	_run(dt)

func _eligible() -> bool:
	var m := main
	if m.storm or m.tuto.active or m.disc.is_active() or m._dying or m._respawn_t >= 0.0 or m.paused:
		return false
	if Settings.storm_k() > 0.6:
		return false
	var p: Vector3 = m.player.pos
	return m.terrain.depth_at(p.x, p.z) >= MIN_DEPTH_AUTO + 2.0

# --- Début / fin ---------------------------------------------------------------

func _begin(manual: bool) -> void:
	var pl = main.player
	var P := Vector2(pl.pos.x, pl.pos.z)
	var f := Vector2(-sin(pl.yaw), -cos(pl.yaw))
	_manual = manual
	_min_depth = MIN_DEPTH_DEBUG if manual else MIN_DEPTH_AUTO
	# point d'arrivée (sous l'eau, invisible) : 30 à 45 m devant ou sur le côté, eau profonde tout autour
	var c := Vector2.ZERO
	var ok := false
	for k in 14:
		var ang := _rng.randf_range(-1.3, 1.3)
		var dist := _rng.randf_range(30.0, 45.0)
		var dir := f.rotated(ang)
		c = P + dir * dist
		if _deep(c, _min_depth) and _deep(P + dir * dist * 0.5, _min_depth):
			ok = true
			break
	if not ok:
		_note("Pas assez d'eau ici pour les dauphins", "warn")
		return
	var n := 2 + _rng.randi() % 3        # 2 à 4
	PerfLog.mark("arrivée des dauphins")
	active = true
	visible = true
	_tt = 0.0
	_dur = _rng.randf_range(26.0, 36.0)
	_near_t = 0.0
	_jump_seen = 0
	_leaving = false
	var t: float = main.time_s
	_course = f
	var mirror := 1.0 if _rng.randf() < 0.5 else -1.0
	for i in n:
		var d := Dol.new()
		d.id = i
		d.calf = n >= 3 and i == n - 1
		d.scl = 0.55 if d.calf else _rng.randf_range(0.8, 0.95)
		d.slot = SLOTS[TEAMS[n][i]] * Vector2(mirror, 1.0)
		d.ph_a = _rng.randf() * TAU
		d.ph_b = _rng.randf() * TAU
		d.phase = _rng.randf() * TAU
		d.jump_v = _rng.randf_range(6.4, 9.0) * (0.78 if d.calf else 1.0)
		d.next_jump = 2.5 + i * 0.9 + _rng.randf() * 1.5
		var q := c + Vector2(_rng.randf_range(-7.0, 7.0), _rng.randf_range(-7.0, 7.0))
		d.pos = Vector3(q.x, 0.0, q.y)
		d.wy = _water(q.x, q.y, t)
		d.off = -2.2
		d.pos.y = d.wy + d.off
		var to := P - q
		d.hdg = atan2(to.x, to.y) + _rng.randf_range(-0.3, 0.3)
		d.spd = _rng.randf_range(8.0, 10.0)
		_spawn_node(d)
		dolphins.append(d)
	_note("Des dauphins arrivent !", "info")

func _deep(p: Vector2, depth: float) -> bool:
	if main.terrain.depth_at(p.x, p.y) < depth:
		return false
	for a in 6:
		var q := p + Vector2.RIGHT.rotated(a * TAU / 6.0) * 38.0
		if main.terrain.depth_at(q.x, q.y) < depth * 0.5:
			return false
	return true

func _build_node() -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	add_child(root)
	var model := _tpl.duplicate() as Node3D
	model.position = MODEL_OFFSET
	root.add_child(model)
	var ap := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("Scene")
	var o := {"root": root, "model": model, "ap": ap, "body": null, "eyes": []}
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if str(m.name) == "untitled1_002":
			o.body = m
		else:
			o.eyes.append(m)
	return o

func _spawn_node(d: Dol) -> void:
	while _nodes.size() <= d.id:
		_nodes.append(_build_node())
	var o: Dictionary = _nodes[d.id]
	d.root = o.root
	d.model = o.model
	d.ap = o.ap
	d.body = o.body
	d.eyes = o.eyes
	# état d'un dauphin neuf (niveau de détail 0)
	d.root.visible = true
	for e in d.eyes:
		e.visible = true
	if d.body != null:
		d.body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	d.ap.seek(_rng.randf() * 2.24, true)
	_apply(d, 0.0)

## Matières des embruns du joueur, avec un fondu plus loin devant l'objectif : on traverse ces gerbes à pleine vitesse.
## Avant, les nappes à moins de 2 m couvraient tout l'écran, presque invisibles mais payées en entier : l'image
## mettait deux fois plus de temps à chaque saut groupé (1er janv., remi : « freeze quand ya des dauphins »).
func _sync_mats() -> void:
	SprayFxScript._ensure_materials()
	var src := [SprayFxScript._mat_sheet, SprayFxScript._mat_drop, SprayFxScript._mat_mist]
	if _mats.is_empty():
		for s: ShaderMaterial in src:
			var m := s.duplicate() as ShaderMaterial
			m.set_shader_parameter("near_a", NEAR_A)
			m.set_shader_parameter("near_b", NEAR_B)
			m.set_shader_parameter("near_cut", NEAR_A)
			_mats.append(m)
	# couleurs de la mer et du ciel, tenues à jour par le joueur sur ses matières
	for i in src.size():
		for k in ["body_col", "foam_c", "sky_k"]:
			var v = src[i].get_shader_parameter(k)
			if v != null:
				_mats[i].set_shader_parameter(k, v)

func _make_group() -> Array:
	_sync_mats()
	var g: Array = []
	# nappes, gouttes, brume
	for k in 3:
		var kind: int = [SprayFxScript.K_SHEET, SprayFxScript.K_DROP, SprayFxScript.K_MIST][k]
		var p := GPUParticles3D.new()
		p.amount = [70, 130, 6][k]
		p.lifetime = [1.35, 1.4, 1.5][k]
		p.one_shot = true
		p.explosiveness = [0.8, 0.9, 0.7][k]
		p.randomness = 0.6
		p.local_coords = false
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-16, -4, -16), Vector3(32, 24, 32))
		var q := QuadMesh.new()
		q.size = Vector2.ONE * [0.8, 0.12, 1.0][k]
		q.material = _mats[k]
		p.draw_pass_1 = q
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_height = 0.2
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		match kind:
			SprayFxScript.K_MIST:
				pm.gravity = Vector3(0, -0.6, 0)
				pm.particle_flag_align_y = false
				pm.damping_min = 1.5
				pm.damping_max = 2.8
				pm.scale_min = 0.6
				pm.scale_max = 1.3
				pm.scale_curve = SprayFxScript._curve_tex([Vector2(0, 0.35), Vector2(0.4, 1.4), Vector2(1, 2.4)])
				pm.color_ramp = SprayFxScript._ramp(0.2)
			SprayFxScript.K_DROP:
				pm.gravity = Vector3(0, -9.8, 0)
				pm.particle_flag_align_y = true
				pm.damping_min = 0.2
				pm.damping_max = 0.8
				pm.scale_min = 0.5
				pm.scale_max = 1.2
				pm.scale_curve = SprayFxScript._curve_tex([Vector2(0, 1.0), Vector2(1, 0.7)])
				pm.color_ramp = SprayFxScript._ramp(1.0)
			_:
				pm.gravity = Vector3(0, -9.8, 0)
				pm.particle_flag_align_y = true
				pm.damping_min = 0.5
				pm.damping_max = 1.4
				pm.scale_min = 0.5
				pm.scale_max = 1.3
				pm.scale_curve = SprayFxScript._curve_tex([Vector2(0, 0.45), Vector2(0.35, 1.25), Vector2(1, 1.7)])
				pm.color_ramp = SprayFxScript._ramp(0.95)
		p.process_material = pm
		add_child(p)
		g.append(p)
	return g

func _end(reward: bool) -> void:
	active = false
	if reward:
		_pay()
	for d: Dol in dolphins:
		d.root.visible = false
	dolphins.clear()
	for g: Array in _pool:
		for e: GPUParticles3D in g:
			e.emitting = false
	_late.clear()
	_pi = 0
	visible = false
	_cool = COOLDOWN
	_roll = ROLL_EVERY

func _pay() -> void:
	if _near_t < 8.0:
		return
	var n := clampi(FINS_BASE + FINS_PER_JUMP * _jump_seen, 0, FINS_MAX)
	n = mini(n, SESSION_CAP - _session_fins)
	n = (n / 10) * 10
	if n <= 0:
		return
	_session_fins += n
	Wallet.add(n)
	if main.hud != null:
		main.hud.add_fins_gain(n)

func _note(text: String, kind: String) -> void:
	if main != null and main.hud != null:
		main.hud.notify(text, kind)

# --- Simulation ----------------------------------------------------------------

func _water(x: float, z: float, t: float) -> float:
	return main.waves.sample(x, z, t).x

func _run(dt: float) -> void:
	_tt += dt
	var pl = main.player
	var P := Vector2(pl.pos.x, pl.pos.z)
	var Pv := Vector2(pl.vh.x, pl.vh.z)
	var t: float = main.time_s
	var cam: Vector3 = main.camera.global_position
	# planchistes à éviter : joueur + IA proches
	var riders: Array = [[P, Pv]]
	if main.crowd != null:
		for w in main.crowd.riders:
			if w != null and is_instance_valid(w) and w.visible:
				var q := Vector2(w.pos.x, w.pos.z)
				if q.distance_to(P) < 260.0:
					riders.append([q, Vector2(w.vh.x, w.vh.z)])
	# fin : trop loin, ou joueur en eau peu profonde
	var nearest := 1e9
	for d: Dol in dolphins:
		nearest = minf(nearest, Vector2(d.pos.x, d.pos.z).distance_to(P))
	if nearest < PRESENCE_DIST:
		_near_t += dt
	var pd: float = main.terrain.depth_at(P.x, P.y)
	if not _leaving and (_tt > _dur - 6.0 or pd < _min_depth * 0.45):
		_leaving = true
	if _tt > _dur + 6.0 or nearest > 170.0 or dolphins.is_empty():
		_end(_tt > 14.0)
		return
	var route := Pv.normalized() if Pv.length() > 3.0 else Vector2(-sin(pl.yaw), -cos(pl.yaw))
	_course = _course.rotated(clampf(_course.angle_to(route), -1.6 * dt, 1.6 * dt))
	var f := _course
	var rt := Vector2(-f.y, f.x)
	for i in range(_late.size() - 1, -1, -1):
		_late[i][0] -= dt
		if _late[i][0] <= 0.0:
			var l: Array = _late.pop_at(i)
			_burst(l[1], l[2], l[3], K_COLUMN)
	for d: Dol in dolphins:
		_step(d, dt, t, P, Pv, f, rt, riders)
	_lod(cam)

func _step(d: Dol, dt: float, t: float, P: Vector2, Pv: Vector2, f: Vector2, rt: Vector2, riders: Array) -> void:
	var p2 := Vector2(d.pos.x, d.pos.z)
	# hauteur de l'eau : chaque image de près, une image sur trois au loin
	if d.lod == 0 or (_frame + d.id) % 3 == 0 or d.st == St.AIR:
		d.wy = _water(p2.x, p2.y, t)
	var fwd := Vector2(sin(d.hdg), cos(d.hdg))
	if d.st == St.SWIM:
		# --- vitesse voulue : celle du planchiste + de quoi rejoindre sa place, évitement, profondeur
		var want_v := Vector2.ZERO
		if _leaving:
			want_v = (p2 - P).normalized() * 8.0 + Pv * 0.6
		else:
			var along := f * (d.slot.y + SWAY_FWD * sin(_tt * 0.43 + d.ph_b)) + rt * (d.slot.x + SWAY_SIDE * sin(_tt * 0.61 + d.ph_a))
			var orb := Vector2.RIGHT.rotated(_tt * 0.8 + float(d.id) * TAU / float(dolphins.size())) * ORBIT_R
			var go := smoothstep(2.5, 5.0, Pv.length())
			want_v = Pv + ((P + orb.lerp(along, go) - p2) * 1.3).limit_length(CATCH_UP)
			want_v += orb.orthogonal() * -0.8 * (1.0 - go)
		for r in riders:
			var v: Vector2 = p2 - (r[0] as Vector2)
			var l := v.length()
			if l < KEEP_OUT + KEEP_OUT_SOFT:
				want_v += v / maxf(l, 0.1) * (KEEP_OUT + KEEP_OUT_SOFT - l) / KEEP_OUT_SOFT * 4.0
		for o: Dol in dolphins:
			if o != d:
				var v2 := p2 - Vector2(o.pos.x, o.pos.z)
				var l2 := v2.length()
				if l2 < 2.6:
					want_v += v2 / maxf(l2, 0.1) * (2.6 - l2) * 1.5
		# fond : on s'écarte des petits fonds
		var ahead := p2 + fwd * 22.0
		if main.terrain.depth_at(ahead.x, ahead.y) < _min_depth * 0.5:
			want_v += (P - p2).normalized() * 4.0
		var dh := 0.0
		if want_v.length() > 0.3:
			dh = wrapf(atan2(want_v.x, want_v.y) - d.hdg, -PI, PI)
			d.hdg += clampf(dh * 5.0, -TURN_RATE, TURN_RATE) * dt
		var spd_t := clampf(want_v.length() * maxf(cos(dh), 0.35), 2.5, SPEED_MAX)
		d.spd += (spd_t - d.spd) * minf(1.0, dt * 3.0)
		fwd = Vector2(sin(d.hdg), cos(d.hdg))
		p2 = _guard(p2 + fwd * d.spd * dt, riders)
		# --- verticale : ondulation de nage, plongée après un saut
		d.phase += (1.9 + d.spd * 0.13) * dt
		var target := -0.5 + 0.42 * sin(d.phase)
		if d.dive_t > 0.0:
			d.dive_t -= dt
			target = -2.1
		if _leaving and _tt > _dur - 3.5:
			target = -3.2           # repart en profondeur : disparition progressive
		d.voff += (15.0 * (target - d.off) - 5.8 * d.voff) * dt
		d.off += d.voff * dt
		d.pos = Vector3(p2.x, d.wy + d.off, p2.y)
		d.pitch = lerpf(d.pitch, clampf(atan2(d.voff, maxf(d.spd, 1.0)), -0.7, 0.7), minf(1.0, dt * 8.0))
		# --- saut
		d.next_jump -= dt
		if d.next_jump <= 0.0 and not _leaving and _tt > 2.0 and d.dive_t <= 0.0:
			if p2.distance_to(P) < 75.0 and _try_jump(d, P, Pv, riders):
				pass
			else:
				d.next_jump = 0.4
	else:
		# --- en l'air : arc balistique
		d.air_t += dt
		d.vy -= G * dt
		fwd = Vector2(sin(d.hdg), cos(d.hdg))
		p2 = _guard(p2 + fwd * d.spd * dt, riders)
		var y := d.pos.y + d.vy * dt
		d.pos = Vector3(p2.x, y, p2.y)
		if not d.exited and y >= d.wy - 0.1 and d.vy > 0.0:
			d.exited = true
			_splash(Vector3(p2.x, d.wy, p2.y), fwd, 0.55, true)
		if d.exited and y <= d.wy + 0.05 and d.vy < 0.0:
			_land(d, fwd)
	d.off = d.pos.y - d.wy if d.st == St.AIR else d.off
	# --- pose
	_apply(d, dt)

## Garde-fou : jamais plus près que KEEP_OUT d'un planchiste (il glisse le long du cercle), même en
## l'air si le planchiste vire vers lui pendant le saut.
func _guard(p2: Vector2, riders: Array) -> Vector2:
	for r in riders:
		var v: Vector2 = p2 - (r[0] as Vector2)
		var l := v.length()
		if l < KEEP_OUT:
			p2 = r[0] + (v / l if l > 0.05 else Vector2.RIGHT) * KEEP_OUT
	return p2

func _try_jump(d: Dol, P: Vector2, Pv: Vector2, riders: Array) -> bool:
	var hs := maxf(d.spd, 6.2)      # à la vitesse du planchiste : il retombe à côté de lui, pas derrière
	var fwd := Vector2(sin(d.hdg), cos(d.hdg))
	var y0 := d.wy - 0.8
	# durée jusqu'au retour à la surface (racine positive de y0 + v t - g t² / 2 = wy)
	var disc := d.jump_v * d.jump_v - 2.0 * G * (0.8)
	if disc < 1.0:
		return false
	var T := (d.jump_v + sqrt(disc)) / G
	var p2 := Vector2(d.pos.x, d.pos.z)
	# l'arc ne passe pas près d'un planchiste (position prévue le long de l'arc)
	for k in 10:
		var tt := T * float(k) / 9.0
		var q := p2 + fwd * hs * tt
		for r in riders:
			var rp: Vector2 = r[0] + (r[1] as Vector2) * tt
			if q.distance_to(rp) < JUMP_CLEAR:
				return false
	var land := p2 + fwd * hs * T
	if main.terrain.depth_at(land.x, land.y) < _min_depth * 0.6:
		return false
	d.st = St.AIR
	d.spd = hs
	d.vy = d.jump_v
	d.air_t = 0.0
	d.air_T = T
	d.exited = false
	d.turns = [0, 0, 1, 1, 2][_rng.randi() % 5]
	if d.calf:
		d.turns = mini(d.turns, 1)
	d.flip = _rng.randf() < 0.1 and not d.calf
	d.pos.y = y0
	d.off = -0.8
	if p2.distance_to(P) < JUMP_SEEN_DIST:
		_jump_seen += 1
	# sauts groupés : les autres qui s'apprêtent à sauter le font avec lui
	for o: Dol in dolphins:
		if o != d and o.st == St.SWIM and o.next_jump < 1.6 and _rng.randf() < 0.55:
			o.next_jump = _rng.randf_range(0.15, 0.6)
	return true

func _land(d: Dol, fwd: Vector2) -> void:
	var force := clampf(absf(d.vy) / 9.5, 0.2, 1.0)
	_splash(Vector3(d.pos.x, d.wy, d.pos.z), fwd, force, false)
	d.st = St.SWIM
	d.off = d.pos.y - d.wy
	d.voff = clampf(d.vy * 0.7, -6.0, 0.0)
	d.dive_t = _rng.randf_range(0.9, 1.6)
	d.next_jump = _rng.randf_range(2.8, 5.6)
	d.jumps += 1

## Gerbe + bruit + ronds et écume dans la mer. exit : sortie de l'eau (plus petite, vers l'avant).
func _splash(p: Vector3, fwd: Vector2, force: float, exit: bool) -> void:
	PerfLog.mark("saut de dauphin" if exit else "réception de dauphin")
	var near: bool = p.distance_to(main.camera.global_position) < 140.0
	if main.sfx != null and p.distance_to(main.camera.heard_from().origin) < 140.0:
		main.sfx.play_at("splash_small" if exit else "splash_big", p, -9.0 if exit else -1.0)
	if main.ocean != null and Settings.qv("ocean_foam", true):
		main.ocean.add_ring_splash(p.x, p.z, 0.3 if exit else 0.55 + 0.45 * force)
	if not near or not Settings.fx():
		return
	_burst(p, fwd, force, K_EXIT if exit else K_CROWN)
	if not exit:
		_late.append([0.22, p, fwd, force])

## Un groupe de particules : K_EXIT = gerbe vers l'avant ; K_CROWN = couronne qui s'ouvre autour du
## point d'entrée ; K_COLUMN = eau qui rejaillit au centre quand le cratère se referme.
func _burst(p: Vector3, fwd: Vector2, force: float, kind: int) -> void:
	while _pool.size() < POOL:
		_pool.append(_make_group())
	_sync_mats()
	var g: Array = _pool[_pi]
	_pi = (_pi + 1) % POOL
	var b := Basis.looking_at(Vector3(fwd.x, 0.0, fwd.y), Vector3.UP)
	for j in g.size():
		var e: GPUParticles3D = g[j]
		var pm := e.process_material as ParticleProcessMaterial
		e.global_transform = Transform3D(b, p + Vector3(0, 0.1, 0))
		var k: float = [1.0, 1.2, 0.35][j]      # nappes, gouttes (plus vives), brume (lente)
		match kind:
			K_EXIT:
				pm.emission_ring_radius = 0.45
				pm.emission_ring_inner_radius = 0.0
				pm.direction = Vector3(0, 1.0, -0.4)
				pm.spread = 34.0
				pm.radial_velocity_min = 0.0
				pm.radial_velocity_max = 0.8 * k
				pm.initial_velocity_min = (2.2 + 2.6 * force) * k
				pm.initial_velocity_max = (3.4 + 4.6 * force) * k
				e.amount_ratio = 0.45
			K_CROWN:
				pm.emission_ring_radius = 0.55 + 0.45 * force
				pm.emission_ring_inner_radius = 0.3
				pm.direction = Vector3.UP
				pm.spread = 16.0
				pm.radial_velocity_min = (1.2 + 1.2 * force) * k
				pm.radial_velocity_max = (2.2 + 2.8 * force) * k
				pm.initial_velocity_min = (2.4 + 1.8 * force) * k
				pm.initial_velocity_max = (3.8 + 3.8 * force) * k
				e.amount_ratio = clampf(0.55 + 0.45 * force, 0.1, 1.0)
			_:
				pm.emission_ring_radius = 0.35
				pm.emission_ring_inner_radius = 0.0
				pm.direction = Vector3.UP
				pm.spread = 13.0
				pm.radial_velocity_min = 0.0
				pm.radial_velocity_max = 0.7 * k
				pm.initial_velocity_min = (2.5 + 2.0 * force) * k
				pm.initial_velocity_max = (5.0 + 4.6 * force) * k
				e.amount_ratio = clampf(0.3 + 0.35 * force, 0.1, 1.0)
		e.restart()
		e.emitting = true

## Orientation et position du nœud du dauphin.
func _apply(d: Dol, dt: float) -> void:
	var f2 := Vector2(sin(d.hdg), cos(d.hdg))
	var b: Basis
	if d.st == St.AIR:
		var v := Vector3(f2.x * d.spd, d.vy, f2.y * d.spd)
		b = Basis.looking_at(-v.normalized(), Vector3.UP)
		var prog := clampf(d.air_t / maxf(d.air_T, 0.5), 0.0, 1.0)
		var e := prog * prog * (3.0 - 2.0 * prog)
		if d.turns > 0:
			b = b * Basis(Vector3(0, 0, 1), TAU * float(d.turns) * e)
		if d.flip:
			b = b * Basis(Vector3(1, 0, 0), -TAU * e)
	else:
		var v2 := Vector3(f2.x * d.spd, d.voff, f2.y * d.spd)
		b = Basis.looking_at(-v2.normalized(), Vector3.UP)
		b = b * Basis(Vector3(0, 0, 1), 0.10 * sin(d.phase * 0.5 + d.ph_a))   # léger roulis
	d.root.global_transform = Transform3D(b.scaled(Vector3.ONE * d.scl), d.pos)
	# animation : queue plus vive à vitesse de nage élevée, presque raide en l'air
	var sp := clampf(d.spd / 6.0, 0.7, 1.8)
	if d.st == St.AIR:
		sp = 0.45
	d.anim_acc += dt * sp
	if d.lod < 2 or (_frame + d.id) % 3 == 0:
		d.ap.advance(d.anim_acc)
		d.anim_acc = 0.0

func _lod(cam: Vector3) -> void:
	for d: Dol in dolphins:
		var dist := d.pos.distance_to(cam)
		var l := 0 if dist < 30.0 else (1 if dist < 60.0 else 2)
		d.root.visible = dist < 170.0
		if l != d.lod:
			d.lod = l
			for e in d.eyes:
				e.visible = l == 0
			if d.body != null:
				d.body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if dist < 55.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
