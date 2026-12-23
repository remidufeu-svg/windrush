extends Node3D
## Événement DAUPHINS (23 déc., demande de remi) : 2 à 4 dauphins arrivent, nagent près du joueur,
## sautent autour de lui puis repartent (24 à 36 s). Rare, au large seulement (eau profonde).
##
## Coût : rien n'existe hors événement. Au lancement, le modèle (assets/fx/dolphin/LPP.fbx) est
## chargé et nettoyé dans un thread ; à la fin tout est libéré (dauphins, émetteurs, rubans, modèle).
##   - nage en surface : le centre du corps ondule autour de la mer (dos qui sort, souffle), tangage
##     donné par la vitesse verticale, animation du squelette (queue) à la vitesse de nage ;
##   - saut : arc balistique (g = 9,8), le corps suit la trajectoire, vrille 0 à 2 tours autour de
##     son axe, salto rare ; gerbe + gerbe de sortie, gerbe à l'entrée, bruit d'eau, plongée ;
##   - trajectoires : chacun suit une ancre propre autour du joueur (côté, avance, ondulation lente),
##     nage à 4-8 m du joueur (devant/derrière), garde KEEP_OUT (4 m) aux planchistes (joueur et IA)
##     et aux autres dauphins, ne saute jamais si l'arc passe à moins de JUMP_CLEAR (6,5 m) ;
##   - sillage : ruban d'écume posé sur l'eau derrière chaque dauphin qui affleure ;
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
const KEEP_OUT := 4.0           # distance minimale aux planchistes (voile et sillage compris)
const KEEP_OUT_SOFT := 3.0      # zone de répulsion douce au-delà de KEEP_OUT
const JUMP_CLEAR := 6.5         # un arc de saut reste à plus de 6,5 m de tout planchiste
const TURN_RATE := 2.0          # vitesse de virage des dauphins (rad/s), nécessaire pour rester à 4-8 m
const SWIM_SIDE_MID := 6.0      # nage : distance latérale centrale au joueur (m)
const SWIM_SIDE_VAR := 2.0      # ... +/- cette variation lente (donc 4 à 8 m)
const SWIM_FWD_VAR := 12.0      # nage : décalage avant/arrière +/- (devant et derrière)
const SWIM_MIN_DIST := 5.0      # la cible de nage reste à au moins 5 m du joueur
const SPEED_MAX := 16.0         # vitesse de nage max (m/s) pour suivre le joueur
const PRESENCE_DIST := 25.0     # à moins de 25 m = présence comptée pour les FINS
const JUMP_SEEN_DIST := 25.0    # un saut compte pour les FINS à moins de 25 m
const FINS_BASE := 60
const FINS_PER_JUMP := 25
const FINS_MAX := 250
const SESSION_CAP := 750
const POOL := 6

enum St { SWIM, AIR }

class Dol:
	var root: Node3D
	var model: Node3D
	var ap: AnimationPlayer
	var body: MeshInstance3D
	var eyes: Array = []
	var rib: MeshInstance3D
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
	var side := 1.0
	var ph_a := 0.0
	var ph_b := 0.0
	var scl := 0.9
	var pitch := 0.0
	var anim_acc := 0.0
	var wk := PackedVector3Array()   # x, z, hauteur de l'eau (le plus récent en premier)
	var wk_str := PackedFloat32Array()
	var wk_t := 0.0
	var rib_t := 0.0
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
var _pool: Array = []
var _pi := 0
var _rib_mat: StandardMaterial3D
var _arm := 0.0
var _cool := 0.0
var _roll := ROLL_EVERY
var _was_free := false
var _frame := 0
var _rng := RandomNumberGenerator.new()
static var _session_fins := 0

func setup(p_main: Node) -> void:
	main = p_main
	top_level = true
	_rng.randomize()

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
	var rt := Vector2(-f.y, f.x)
	_manual = manual
	_min_depth = MIN_DEPTH_DEBUG if manual else MIN_DEPTH_AUTO
	# point d'arrivée : 55 à 75 m devant ou sur le côté, eau profonde tout autour
	var c := Vector2.ZERO
	var ok := false
	for k in 14:
		var ang := _rng.randf_range(-1.3, 1.3)
		var dist := _rng.randf_range(55.0, 78.0)
		var dir := f.rotated(ang)
		c = P + dir * dist
		if _deep(c, _min_depth) and _deep(P + dir * dist * 0.5, _min_depth):
			ok = true
			break
	if not ok:
		_note("Pas assez d'eau ici pour les dauphins", "warn")
		return
	var n := 2 + _rng.randi() % 3        # 2 à 4
	active = true
	_tt = 0.0
	_dur = _rng.randf_range(26.0, 36.0)
	_near_t = 0.0
	_jump_seen = 0
	_leaving = false
	var t: float = main.time_s
	for i in n:
		var d := Dol.new()
		d.id = i
		d.calf = n >= 3 and i == n - 1
		d.scl = 0.55 if d.calf else _rng.randf_range(0.8, 0.95)
		d.side = 1.0 if i % 2 == 0 else -1.0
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

func _spawn_node(d: Dol) -> void:
	d.root = Node3D.new()
	d.root.scale = Vector3.ONE * d.scl
	add_child(d.root)
	d.model = _tpl.duplicate() as Node3D
	d.model.position = MODEL_OFFSET
	d.root.add_child(d.model)
	d.ap = d.model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	d.ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	d.ap.play("Scene")
	d.ap.seek(_rng.randf() * 2.24, true)
	for m in d.model.find_children("*", "MeshInstance3D", true, false):
		if str(m.name) == "untitled1_002":
			d.body = m
		else:
			d.eyes.append(m)
	if Settings.qv("spray", true):
		d.rib = MeshInstance3D.new()
		d.rib.top_level = true
		d.rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.rib.mesh = ImmediateMesh.new()
		d.rib.material_override = _ribbon_material()
		d.rib.extra_cull_margin = 40.0
		add_child(d.rib)
	_apply(d, 0.0)

func _ribbon_material() -> StandardMaterial3D:
	if _rib_mat == null:
		_rib_mat = StandardMaterial3D.new()
		_rib_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rib_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_rib_mat.vertex_color_use_as_albedo = true
		_rib_mat.albedo_color = Color(0.93, 0.97, 0.98)
		_rib_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_rib_mat.render_priority = -1
	return _rib_mat

func _make_group() -> Array:
	SprayFxScript._ensure_materials()
	var g: Array = []
	# nappes, gouttes, brume
	for k in 3:
		var kind: int = [SprayFxScript.K_SHEET, SprayFxScript.K_DROP, SprayFxScript.K_MIST][k]
		var p := GPUParticles3D.new()
		p.amount = [26, 40, 8][k]
		p.lifetime = [1.35, 1.25, 2.4][k]
		p.one_shot = true
		p.explosiveness = [0.8, 0.9, 0.7][k]
		p.randomness = 0.6
		p.local_coords = false
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-16, -4, -16), Vector3(32, 24, 32))
		var q := QuadMesh.new()
		q.size = Vector2([0.55, 0.12, 1.5][k], [0.55, 0.12, 1.5][k])
		q.material = [SprayFxScript._mat_sheet, SprayFxScript._mat_drop, SprayFxScript._mat_mist][k]
		p.draw_pass_1 = q
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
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
				pm.color_ramp = SprayFxScript._ramp(0.5)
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
		if is_instance_valid(d.root):
			d.root.queue_free()
		if d.rib != null and is_instance_valid(d.rib):
			d.rib.queue_free()
	dolphins.clear()
	for g: Array in _pool:
		for e in g:
			if is_instance_valid(e):
				e.queue_free()
	_pool.clear()
	_pi = 0
	if _tpl != null and is_instance_valid(_tpl):
		_tpl.free()
	_tpl = null
	_mat = null
	_rib_mat = null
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
	_note("Dauphins : +%d FINS" % n, "info")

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
	var f := Vector2(-sin(pl.yaw), -cos(pl.yaw))
	var rt := Vector2(-f.y, f.x)
	for d: Dol in dolphins:
		_step(d, dt, t, P, Pv, f, rt, riders)
	_lod(cam)
	_trails(dt)

func _step(d: Dol, dt: float, t: float, P: Vector2, Pv: Vector2, f: Vector2, rt: Vector2, riders: Array) -> void:
	var p2 := Vector2(d.pos.x, d.pos.z)
	# hauteur de l'eau : chaque image de près, une image sur trois au loin
	if d.lod == 0 or (_frame + d.id) % 3 == 0 or d.st == St.AIR:
		d.wy = _water(p2.x, p2.y, t)
	var fwd := Vector2(sin(d.hdg), cos(d.hdg))
	if d.st == St.SWIM:
		# --- cap : ancre autour du joueur, évitement, profondeur
		var steer := Vector2.ZERO
		var dist := 0.0
		if _leaving:
			steer = (p2 - P).normalized()
			dist = 60.0
		else:
			var lat := d.side * (SWIM_SIDE_MID + SWIM_SIDE_VAR * sin(_tt * 0.31 + d.ph_a))
			var fw := SWIM_FWD_VAR * sin(_tt * 0.21 + d.ph_b)
			var tgt := P + Pv * 0.8 + f * fw + rt * lat
			if tgt.distance_to(P) < SWIM_MIN_DIST:
				tgt = P + (tgt - P).normalized() * SWIM_MIN_DIST
			var to := tgt - p2
			dist = to.length()
			steer = to / maxf(dist, 1.0)
		for r in riders:
			var q: Vector2 = r[0]
			var v := p2 - q
			var l := v.length()
			if l < KEEP_OUT + KEEP_OUT_SOFT:
				steer += v / maxf(l, 0.1) * (KEEP_OUT + KEEP_OUT_SOFT - l) / KEEP_OUT_SOFT * 3.0
		for o: Dol in dolphins:
			if o != d:
				var v2 := p2 - Vector2(o.pos.x, o.pos.z)
				var l2 := v2.length()
				if l2 < 6.0:
					steer += v2 / maxf(l2, 0.1) * (6.0 - l2) / 6.0
		# fond : on s'écarte des petits fonds
		var ahead := p2 + fwd * 22.0
		if main.terrain.depth_at(ahead.x, ahead.y) < _min_depth * 0.5:
			steer += (P - p2).normalized() * 1.5 + rt * d.side * 0.4
		if steer.length() > 0.01:
			var want := atan2(steer.x, steer.y)
			var dh := wrapf(want - d.hdg, -PI, PI)
			d.hdg += clampf(dh, -TURN_RATE * dt, TURN_RATE * dt)
		var spd_t := clampf(Pv.length() * 0.95 + dist * 0.45, 5.0, SPEED_MAX)
		if _leaving:
			spd_t = 10.5
		d.spd += (spd_t - d.spd) * minf(1.0, dt * 1.4)
		fwd = Vector2(sin(d.hdg), cos(d.hdg))
		p2 += fwd * d.spd * dt
		# garde-fou : jamais plus près que KEEP_OUT d'un planchiste (repoussé si besoin)
		for r in riders:
			var rq: Vector2 = r[0]
			var vv := p2 - rq
			var ll := vv.length()
			if ll < KEEP_OUT:
				p2 = rq + (vv / maxf(ll, 0.05) if ll > 0.05 else Vector2.RIGHT) * KEEP_OUT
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
		p2 += fwd * d.spd * dt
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
	# --- ruban de sillage
	d.wk_t -= dt
	if d.wk_t <= 0.0:
		d.wk_t = 0.16
		d.wk.insert(0, Vector3(d.pos.x, d.pos.z, d.wy))
		var s := clampf(1.0 + d.off * 1.15, 0.0, 1.0) * clampf((d.spd - 3.0) / 5.0, 0.0, 1.0)
		if d.st == St.AIR:
			s = 0.0
		d.wk_str.insert(0, s)
		while d.wk.size() > 10:
			d.wk.resize(10)
			d.wk_str.resize(10)

func _try_jump(d: Dol, P: Vector2, Pv: Vector2, riders: Array) -> bool:
	var hs := clampf(d.spd, 6.2, 9.8)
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

## Gerbe + bruit + rond d'écume dans la mer. exit : sortie de l'eau (plus petite, vers l'avant).
func _splash(p: Vector3, fwd: Vector2, force: float, exit: bool) -> void:
	var near: bool = p.distance_to(main.camera.global_position) < 140.0
	if main.sfx != null and near:
		main.sfx.play_at("splash_small" if exit else "splash_big", p, -9.0 if exit else -3.0)
	if not exit and force > 0.5 and Settings.fx() and main.ocean != null:
		var om = main.ocean.mat
		if om != null and om.get_shader_parameter("splashes") != null:
			main.ocean.add_splash(p.x, p.z, force * 0.8)
	if not near or not Settings.qv("spray", true):
		return
	if _pool.is_empty():
		for i in POOL:
			_pool.append(_make_group())
	var g: Array = _pool[_pi]
	_pi = (_pi + 1) % POOL
	var dir := Vector3(fwd.x, 0.0, fwd.y)
	var b := Basis.looking_at(dir, Vector3.UP)
	var w := 0.35 + 0.5 * force
	for j in g.size():
		var e: GPUParticles3D = g[j]
		var pm := e.process_material as ParticleProcessMaterial
		e.global_transform = Transform3D(b, p + Vector3(0, 0.1, 0))
		match j:
			0:
				pm.emission_box_extents = Vector3(w, 0.15, w)
				pm.direction = Vector3(0, 1.0, -0.35 if exit else 0.1)
				pm.spread = 38.0 if exit else 55.0
				pm.initial_velocity_min = 2.4 + 3.2 * force
				pm.initial_velocity_max = 3.5 + 6.5 * force
			1:
				pm.emission_box_extents = Vector3(w, 0.2, w)
				pm.direction = Vector3(0, 1.0, -0.4 if exit else 0.05)
				pm.spread = 34.0 if exit else 60.0
				pm.initial_velocity_min = 3.0 + 3.5 * force
				pm.initial_velocity_max = 4.5 + 7.5 * force
			_:
				pm.emission_box_extents = Vector3(w, 0.3, w)
				pm.direction = Vector3(0, 1.0, 0.0)
				pm.spread = 50.0
				pm.initial_velocity_min = 0.4 + 1.2 * force
				pm.initial_velocity_max = 1.0 + 2.6 * force
		e.amount_ratio = clampf((0.35 if exit else 0.55) + 0.45 * force, 0.1, 1.0)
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

## Rubans d'écume : mis à jour à 20 Hz, seulement tant que le dauphin affleure.
func _trails(dt: float) -> void:
	for d: Dol in dolphins:
		if d.rib == null:
			continue
		d.rib_t -= dt
		if d.rib_t > 0.0:
			continue
		d.rib_t = 0.05
		var im := d.rib.mesh as ImmediateMesh
		im.clear_surfaces()
		var n := d.wk.size()
		if n < 2 or d.lod == 2 and (_frame % 2) == 0:
			continue
		var any := false
		for s in d.wk_str:
			if s > 0.04:
				any = true
				break
		if not any:
			continue
		var rows: Array = []
		# point de tête : position actuelle
		var pts: Array = [Vector3(d.pos.x, d.wy, d.pos.z)]
		var str_a: Array = [clampf(1.0 + d.off * 1.15, 0.0, 1.0) if d.st == St.SWIM else 0.0]
		for i in n:
			pts.append(d.wk[i])
			str_a.append(d.wk_str[i])
		for i in pts.size():
			var a: Vector3 = pts[i]
			var nx: Vector3 = pts[mini(i + 1, pts.size() - 1)]
			var pv: Vector3 = pts[maxi(i - 1, 0)]
			var dir := Vector2(pv.x - nx.x, pv.y - nx.y)
			if dir.length() < 0.01:
				dir = Vector2(sin(d.hdg), cos(d.hdg))
			dir = dir.normalized()
			var per := Vector2(-dir.y, dir.x)
			var age := float(i) / float(pts.size() - 1)
			var wd := (0.3 + 0.9 * age) * d.scl
			var al: float = float(str_a[i]) * pow(1.0 - age, 1.6) * 0.42
			var y := a.z + 0.05
			rows.append([Vector3(a.x + per.x * wd, y, a.y + per.y * wd), Vector3(a.x, y, a.y), Vector3(a.x - per.x * wd, y, a.y - per.y * wd), al])
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in rows.size() - 1:
			var r0: Array = rows[i]
			var r1: Array = rows[i + 1]
			for s in 2:
				var a0: Vector3 = r0[s]
				var a1: Vector3 = r0[s + 1]
				var b0: Vector3 = r1[s]
				var b1: Vector3 = r1[s + 1]
				var ca := Color(1, 1, 1, 0.0 if s == 0 else float(r0[3]))
				var cb := Color(1, 1, 1, float(r0[3]) if s == 0 else 0.0)
				var da := Color(1, 1, 1, 0.0 if s == 0 else float(r1[3]))
				var db := Color(1, 1, 1, float(r1[3]) if s == 0 else 0.0)
				for v in [[a0, ca], [a1, cb], [b0, da], [a1, cb], [b1, db], [b0, da]]:
					im.surface_set_color(v[1])
					im.surface_add_vertex(v[0])
		im.surface_end()
