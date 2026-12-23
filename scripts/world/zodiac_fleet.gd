class_name ZodiacFleet
extends Node3D
## Zodiacs qui planent (lot zodiacs_a, 23 déc.) : semi-rigides pilotés qui filent à fond, nez en l'air, arrière dans l'eau,
## rebondissent sur les vagues, laissent un large sillage de mousse dont les deux bourrelets servent de rampes au joueur.
##
##  - Modèle (lot zodiacs_b) : les zodiacs du port (BoatFleet : zodiac_a de 6,6 m avec console, zodiac_b de 3,7 m avec moteur à
##    barre), mis à l'échelle ~4,5 m ; un rider (le perso du jeu, ZodiacPilot) aux commandes et un drapeau orange à la poupe ;
##    à défaut de GLB, RibZodiac.build() (lot comite_a). Proue vers -Z, y = 0 à la flottaison.
##  - Physique d'un bateau : 3 points d'eau (étrave, milieu, poupe), ressort à sens unique (il ne tire jamais vers le bas :
##    décollage sur une crête, réception, claquement), tangage en oscillateur qui suit la pente des vagues, rebond du nez quand
##    il retouche l'eau, roulis dans les virages. Les bateaux loin du joueur n'échantillonnent la mer qu'au milieu.
##  - Sillage : points posés derrière la poupe ; chacun porte DEUX gaussiennes (une par bourrelet) qui s'écartent en V,
##    s'élargissent et s'éteignent avec l'âge. ZodiacFleet.bump(x, z) renvoie (hauteur, pente x, pente z) : WaveField.sample()
##    l'ajoute, donc le joueur, la caméra et les IA flottent sur ce relief. Le ruban visuel (zodiac_wake.gdshader) recalcule
##    les mêmes gaussiennes dans son vertex shader.
##  - Son : moteur (boucle synthétisée, régime selon la vitesse, monte en l'air), clapotis de coque, claquements et réceptions,
##    tout en 3D avec un Doppler léger.
##  - Apparition : menu debug (spawn_ahead) et en naturel (patrouilles aléatoires loin de la côte, des rochers et du joueur).

const RibPath := "res://scripts/world/rib_zodiac.gd"
const BoatsPath := "res://scripts/world/boat_fleet.gd"
const PilotPath := "res://scripts/world/zodiac_pilot.gd"
const RigPath := "res://scripts/world/committee_rig.gd"
## Modèles du port : nom BoatFleet, variante, échelle (~4,5 m), demi-largeur relative aux boudins du RIB (0,74 m = 1,0), poids
## de tirage, position du pilote (repère du bateau mis à l'échelle ; proue -Z) et pied de mât du drapeau.
const MODELS := [
	{"nm": "zodiac_a", "v": 0, "s": 0.70, "hb": 1.0, "w": 0.5, "pole": Vector3(0.97, 0.28, 1.70),
		"pilot": {"kind": "console", "hips": Vector3(0.0, 0.93, 0.48), "foot_l": Vector3(0.17, 0.16, 0.50), "foot_r": Vector3(-0.17, 0.16, 0.50),
			"hand_l": Vector3(0.17, 0.87, 0.09), "hand_r": Vector3(-0.17, 0.87, 0.09), "lean": 0.2}},
	{"nm": "zodiac_b", "v": 0, "s": 1.20, "hb": 1.2, "w": 0.25, "pole": Vector3(1.10, 0.30, 1.60),
		"pilot": {"kind": "assis", "hips": Vector3(0.10, 0.40, 1.05), "foot_l": Vector3(0.30, 0.30, 0.12), "foot_r": Vector3(-0.05, 0.30, 0.12),
			"hand_r": Vector3(0.10, 0.58, 1.30), "lean": 0.05}},
	{"nm": "zodiac_b", "v": 1, "s": 1.20, "hb": 1.2, "w": 0.25, "pole": Vector3(1.10, 0.30, 1.60),
		"pilot": {"kind": "assis", "hips": Vector3(0.10, 0.40, 1.05), "foot_l": Vector3(0.30, 0.30, 0.12), "foot_r": Vector3(-0.05, 0.30, 0.12),
			"hand_r": Vector3(0.10, 0.58, 1.30), "lean": 0.05}},
]
const SprayScript := preload("res://scripts/player/spray_fx.gd")
const WakeShader := "res://shaders/zodiac_wake.gdshader"
const NoisePath := "res://assets/fx/spray_noise.png"

const MAX_TOTAL := 5
const MAX_NATURAL := 2
const CRUISE := 15.0            # m/s (~29 nds) : à fond
const R_MIN := 24.0             # rayon de virage mini (m)
const SPACING := 2.0            # m entre deux points du sillage
const LIFE := 7.0               # s de vie du sillage
const MAX_PTS := 56
const OFF0 := 1.25              # décalage initial des bourrelets (m)
const OFF_V := 4.0              # m/s d'écartement : angle ~ 15 deg
const SIG0 := 0.95
const SIG_V := 0.35
const H0 := 1.1                 # hauteur d'un bourrelet à pleine vitesse (m)
const DECAY := 2.8              # s (décroissance e)
const Z_BOW := -2.2
const Z_MID := 0.2
const Z_STERN := 2.0
const SEA_RIDE := 0.07          # m : la coque touche l'eau quand elle passe sous mer + 0,07
const ENGINE_SR := 22050

## Réglages à la main (tests) : multiplient la hauteur du sillage et la vitesse de croisière.
static var wake_gain := 1.0
static var speed_gain := 1.0

# --- relief du sillage (lu par WaveField.sample) ---------------------------------------------------------------------
static var _boats: Array = []
static var _active := false
static var skip_id := -1        # -2 : ignorer tous les sillages (échantillonnage de la mer nue)
static var _next_id := 1


class ZBoat extends RefCounted:
	var id := 0
	var natural := false
	var root: Node3D
	var ribbon: MeshInstance3D
	var rib_mesh := ArrayMesh.new()
	var rib_mat: ShaderMaterial
	# état
	var p := Vector2.ZERO
	var yaw := 0.0
	var yaw_rate := 0.0
	var spd := 0.0
	var thr := 1.0
	var y := 0.0
	var vy := 0.0
	var th := 0.12
	var thv := 0.0
	var roll := 0.0
	var rollv := 0.0
	var air := false
	var air_t := 0.0
	var wet := 0.0               # contact (0..1 lissé)
	var hc_prev := 0.0
	var hc_t := -1.0
	var hc_rate := 0.0
	var hcf := 0.0               # niveau de l'eau filtré (la coque moyenne le clapot)
	var hcf_prev := 0.0
	var hcf_rate := 0.0
	var wp := Vector2.ZERO       # prochain point de passage
	var has_wp := false
	var wander := 0.0
	var phase := 0.0
	var dist_pl := 0.0
	var hb := 1.0                # largeur relative du modèle (sert à placer les gerbes)
	var obs: Array = []          # obstacle mobile pour les planches (voir Props.dyn_obstacles)
	var obs_half := 1.0          # demi-largeur de la capsule
	var obs_hl := 1.0            # demi-longueur de l'axe de la capsule
	var obs_top := 0.9           # hauteur du boudin au-dessus de la mer
	var pilot: Node3D
	var flag: Node3D
	var lod := 0
	var frame := 0
	var slap_cd := 0.0
	var rpm := 0.5
	var age := 0.0
	var sea := Vector4.ZERO      # dernier échantillon au milieu (h, gx, gz, 0)
	var sea_b := 0.0
	var sea_s := 0.0
	var impact := 0.0            # force du dernier claquement (pour la gerbe)
	var low_t := 0.0
	# sillage : un point toutes les SPACING (px, pz, nx, nz, naissance, force)
	var px := PackedFloat32Array()
	var pz := PackedFloat32Array()
	var nx := PackedFloat32Array()
	var nz := PackedFloat32Array()
	var tb := PackedFloat32Array()
	var tk := PackedFloat32Array()
	var c_off := PackedFloat32Array()
	var c_sig := PackedFloat32Array()
	var c_amp := PackedFloat32Array()
	var cn := 0
	var last_p := Vector2(INF, INF)
	var bx0 := 0.0
	var bx1 := 0.0
	var bz0 := 0.0
	var bz1 := 0.0
	# sons
	var a_eng: AudioStreamPlayer3D
	var a_hiss: AudioStreamPlayer3D
	var a_slap: Array = []
	var a_i := 0
	# embruns
	var em_sheet: Array = []     # GPUParticles3D en continu (nappes)
	var em_drop: Array = []
	var em_mist: GPUParticles3D
	var burst: Array = []        # [nappes, gouttes, brume] à usage unique
	var pivot_cache := Basis.IDENTITY


# --- état du gestionnaire ---------------------------------------------------------------------------------------------
var main = null
var boats: Array = []
var _spawn_t := 12.0
var _env_t := 0.0
var _mat_ok := false
var _noise: Texture2D = null
var _wake_shader: Shader = null
var _rng := RandomNumberGenerator.new()
var _fx: Node3D = null            # fabrique de particules (SprayFX)
var _slaps: Array = []
var _eng_stream: AudioStreamWAV = null
var _hiss_stream: AudioStreamWAV = null
var _bus := "Master"
var _enabled := true
var _rib_script: Script = null
var _shown := true


func setup(m) -> void:
	main = m
	name = "ZodiacFleet"
	_boats.clear()
	_active = false
	skip_id = -1
	_rng.randomize()
	if ResourceLoader.exists(RibPath):
		_rib_script = load(RibPath)
	if ResourceLoader.exists(WakeShader):
		_wake_shader = load(WakeShader)
	if ResourceLoader.exists(NoisePath):
		_noise = load(NoisePath)
	if AudioServer.get_bus_index("Effets") >= 0:
		_bus = "Effets"
	_fx = SprayScript.new()
	add_child(_fx)


func _exit_tree() -> void:
	_boats.clear()
	_active = false
	skip_id = -1

# --- API ----------------------------------------------------------------------------------------------------------------

## Menu debug : un zodiac à ~110 m devant le joueur, d'un côté, qui lui coupe la route à fond (sillage à sauter).
func spawn_ahead() -> void:
	if main == null or main.get("player") == null:
		return
	var pl = main.player
	var pp := Vector2(pl.pos.x, pl.pos.z)
	var f := Vector2(-sin(pl.yaw), -cos(pl.yaw))
	var r := Vector2(cos(pl.yaw), -sin(pl.yaw))
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var start := pp + f * 120.0 + r * side * 75.0
	if not _water_ok(start, 14.0):
		side = -side
		start = pp + f * 120.0 + r * side * 75.0
	var goal := pp + f * 120.0 - r * side * 260.0
	var b := _make_boat(start, atan2(-(goal.x - start.x), -(goal.y - start.y)), false)
	if b == null:
		return
	b.wp = goal
	b.has_wp = true
	b.spd = CRUISE * 0.9 * speed_gain
	b.thr = 1.0

## Un zodiac patrouille à un point donné (tests).
func spawn_at(pos: Vector2, yaw: float, natural := false) -> ZBoat:
	return _make_boat(pos, yaw, natural)

func clear_all() -> void:
	for b in boats:
		_free_boat(b)
	boats.clear()
	_boats.clear()
	_active = false


# --- relief du sillage ----------------------------------------------------------------------------------------------

## (hauteur, pente en x, pente en z) du sillage de tous les zodiacs au point (x, z). Appelé par WaveField.sample().
static func bump(x: float, z: float) -> Vector3:
	if skip_id == -2:
		return Vector3.ZERO
	var h := 0.0
	var gx := 0.0
	var gz := 0.0
	for b in _boats:
		if b.id == skip_id or b.cn == 0:
			continue
		if x < b.bx0 or x > b.bx1 or z < b.bz0 or z > b.bz1:
			continue
		for i in b.cn:
			var sg: float = b.c_sig[i]
			var off: float = b.c_off[i]
			var px: float = b.px[i]
			var pz: float = b.pz[i]
			var dx0 := x - px
			var dz0 := z - pz
			var lim := off + 3.0 * sg
			if dx0 * dx0 + dz0 * dz0 > lim * lim:
				continue
			var nx: float = b.nx[i]
			var nz: float = b.nz[i]
			var a: float = b.c_amp[i]
			var s2 := sg * sg
			for k in 2:
				var s := 1.0 if k == 0 else -1.0
				var dx := dx0 - s * nx * off
				var dz := dz0 - s * nz * off
				var d2 := dx * dx + dz * dz
				if d2 < 9.0 * s2:
					var g := a * exp(-d2 / (2.0 * s2))
					h += g
					gx -= g * dx / s2
					gz -= g * dz / s2
	return Vector3(h, gx, gz)

static func is_active() -> bool:
	return _active

static func _off_at(age: float) -> float:
	return OFF0 + OFF_V * age

static func _sig_at(age: float) -> float:
	return SIG0 + SIG_V * age

func _refresh_cache(b: ZBoat, now: float) -> void:
	var n := b.cn
	if b.c_off.size() < MAX_PTS + 2:
		b.c_off.resize(MAX_PTS + 2)
		b.c_sig.resize(MAX_PTS + 2)
		b.c_amp.resize(MAX_PTS + 2)
	var x0 := 1.0e9
	var x1 := -1.0e9
	var z0 := 1.0e9
	var z1 := -1.0e9
	for i in n:
		var age := maxf(now - b.tb[i], 0.0)
		var off := _off_at(age)
		var sg := _sig_at(age)
		b.c_off[i] = off
		b.c_sig[i] = sg
		var h := H0 * wake_gain * b.tk[i] * exp(-age / DECAY) * smoothstep(0.12, 0.6, age)
		b.c_amp[i] = h * SPACING / (sg * 2.5066)
		var r := off + 3.0 * sg
		x0 = minf(x0, b.px[i] - r)
		x1 = maxf(x1, b.px[i] + r)
		z0 = minf(z0, b.pz[i] - r)
		z1 = maxf(z1, b.pz[i] + r)
	b.bx0 = x0
	b.bx1 = x1
	b.bz0 = z0
	b.bz1 = z1


# --- création / suppression -------------------------------------------------------------------------------------------

func _water_ok(p: Vector2, min_depth: float) -> bool:
	var tr = main.get("terrain") if main else null
	if tr == null:
		return true
	return float(tr.depth_at(p.x, p.y)) >= min_depth

func _make_boat(pos: Vector2, yaw: float, natural: bool) -> ZBoat:
	if boats.size() >= MAX_TOTAL:
		# on retire d'abord un naturel, sinon le plus ancien
		var victim: ZBoat = null
		for b in boats:
			if b.natural and (victim == null or b.age > victim.age):
				victim = b
		if victim == null:
			victim = boats[0]
		_remove(victim)
	var b := ZBoat.new()
	b.id = _next_id
	_next_id += 1
	b.natural = natural
	b.p = pos
	b.yaw = yaw
	b.spd = CRUISE * 0.8 * speed_gain
	b.phase = _rng.randf() * TAU
	b.y = _sea_h(pos.x, pos.y, b.id) + SEA_RIDE
	b.hc_prev = b.y
	_build_visual(b)
	_build_ribbon(b)
	_build_audio(b)
	_build_spray(b)
	boats.append(b)
	_boats.append(b)
	_active = true
	b.obs = [Vector2.ZERO, Vector2.ZERO, b.obs_half, b.y + b.obs_top, "Zodiac percuté !"]
	if main != null and main.get("props") != null:
		main.props.dyn_obstacles.append(b.obs)
	b.last_p = Vector2(INF, INF)
	_apply_pose(b)
	return b

func _remove(b: ZBoat) -> void:
	boats.erase(b)
	_boats.erase(b)
	_active = not _boats.is_empty()
	_free_boat(b)

func _free_boat(b: ZBoat) -> void:
	if main != null and main.get("props") != null:
		main.props.dyn_obstacles.erase(b.obs)
	if b.root != null and is_instance_valid(b.root):
		b.root.queue_free()
	if b.ribbon != null and is_instance_valid(b.ribbon):
		b.ribbon.queue_free()
	for e in b.burst:
		if is_instance_valid(e):
			e.queue_free()

func _sea_h(x: float, z: float, id: int) -> float:
	var s := skip_id
	skip_id = id
	var h: float = main.waves.sample(x, z, main.time_s).x
	skip_id = s
	return h

func _build_visual(b: ZBoat) -> void:
	var root := Node3D.new()
	root.name = "Zodiac%d" % b.id
	root.top_level = true
	add_child(root)
	b.root = root
	var inner := Node3D.new()
	inner.name = "Modele"
	root.add_child(inner)
	var built := false
	if ResourceLoader.exists(BoatsPath):
		var BF = load(BoatsPath)
		# tirage pondéré du modèle (stable pour un identifiant donné)
		var r := RandomNumberGenerator.new()
		r.seed = b.id * 7919 + 13
		var tot := 0.0
		for m in MODELS:
			tot += float(m.w)
		var pick := r.randf() * tot
		var mdl: Dictionary = MODELS[0]
		for m in MODELS:
			pick -= float(m.w)
			if pick <= 0.0:
				mdl = m
				break
		if BF.scene(mdl.nm, int(mdl.v)) != null:
			inner.add_child(BF.instance(mdl.nm, 700.0, int(mdl.v)))
			inner.scale = Vector3.ONE * float(mdl.s)
			b.hb = float(mdl.hb)
			var bm: Dictionary = BF.MODELS.get(mdl.nm, {})
			if not bm.is_empty():
				b.obs_half = float(bm.B) * float(mdl.s) * 0.5
				b.obs_hl = maxf(float(bm.L) * float(mdl.s) * 0.5 - b.obs_half, 0.05)
			_set_range(inner, 700.0)
			_add_pilot(b, mdl)
			_add_flag(b, mdl)
			built = true
	if not built:
		if _rib_script != null:
			_rib_script.call("build", inner)
		else:
			return
		_set_range(inner, 700.0)

## Le rider aux commandes (perso du jeu). Pas visible au-delà de 180 m : il ne sert qu'aux vues proches.
func _add_pilot(b: ZBoat, mdl: Dictionary) -> void:
	if not ResourceLoader.exists(PilotPath):
		return
	var P = load(PilotPath)
	var pn: Node3D = P.build(b.root, mdl.pilot, b.id * 131 + 7)
	if pn == null:
		return
	_set_range(pn, 180.0)
	b.pilot = pn

## Drapeau orange en tissu sur une hampe, à la poupe côté tribord ; il file vers l'arrière.
func _add_flag(b: ZBoat, mdl: Dictionary) -> void:
	if not ResourceLoader.exists(RigPath) or not ResourceLoader.exists("res://shaders/cloth_flag.gdshader"):
		return
	var CR = load(RigPath)
	var base: Vector3 = mdl.pole
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.31, 0.33)
	mat.metallic = 0.7
	mat.roughness = 0.4
	var cm := CylinderMesh.new()
	cm.top_radius = 0.009
	cm.bottom_radius = 0.014
	cm.height = 1.3
	cm.radial_segments = 6
	cm.rings = 1
	var pole := MeshInstance3D.new()
	pole.name = "Hampe"
	pole.mesh = cm
	pole.material_override = mat
	pole.position = base + Vector3(0.0, 0.65, 0.0)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pole.visibility_range_end = 300.0
	b.root.add_child(pole)
	var fs := Vector2(0.55, 0.38)
	var fm = CR.flag_material(CR.ORANGE, fs)
	fm.set_shader_parameter("wave_amp", 0.13)
	var piv: Node3D = CR.make_flag(b.root, base + Vector3(0.02, 1.26, 0.0), fs.x, fs.y, fm)
	piv.rotation = Vector3(0.0, -PI * 0.5, 0.0)     # tissu vers +Z : le drapeau file vers l'arrière
	b.flag = piv

func _set_range(n: Node, far: float) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		if g.visibility_range_end <= 0.0 or g.visibility_range_end > far:
			g.visibility_range_end = far
	for c in n.get_children():
		_set_range(c, far)

func _build_ribbon(b: ZBoat) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sillage%d" % b.id
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.ignore_occlusion_culling = true
	mi.mesh = b.rib_mesh
	mi.extra_cull_margin = 60.0
	var m := ShaderMaterial.new()
	if _wake_shader != null:
		m.shader = _wake_shader
	if _noise != null:
		m.set_shader_parameter("noise_tex", _noise)
	m.render_priority = -50
	var pa := PackedVector4Array()
	pa.resize(64)
	m.set_shader_parameter("pts", pa)
	m.set_shader_parameter("cf", pa.duplicate())
	m.set_shader_parameter("count", 0)
	mi.material_override = m
	add_child(mi)
	b.ribbon = mi
	b.rib_mat = m

func _build_spray(b: ZBoat) -> void:
	var fx = _fx
	for s in [-1.0, 1.0]:
		var bow = fx._make(26, 0.6, SprayScript.K_SHEET, 0.7)
		var pm := bow.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.05, 0.02, 0.4)
		pm.direction = Vector3(s * 1.0, 0.6, 0.55)
		pm.spread = 24.0
		pm.initial_velocity_min = 2.0
		pm.initial_velocity_max = 5.0
		bow.position = Vector3(s * 0.55, 0.08, -1.55)
		b.root.add_child(bow)
		b.em_sheet.append(bow)
		var side = fx._make(30, 0.65, SprayScript.K_SHEET, 0.65)
		var sm := side.process_material as ParticleProcessMaterial
		sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		sm.emission_box_extents = Vector3(0.04, 0.02, 1.1)
		sm.direction = Vector3(s * 1.0, 0.45, 0.8)
		sm.spread = 22.0
		sm.initial_velocity_min = 1.8
		sm.initial_velocity_max = 4.2
		side.position = Vector3(s * 1.0 * b.hb, 0.06, 0.2)
		b.root.add_child(side)
		b.em_sheet.append(side)
		var dr = fx._make(70, 0.5, SprayScript.K_DROP, 0.07)
		var dm := dr.process_material as ParticleProcessMaterial
		dm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		dm.emission_box_extents = Vector3(0.05, 0.03, 1.4)
		dm.direction = Vector3(s * 1.0, 0.9, 0.3)
		dm.spread = 35.0
		dm.initial_velocity_min = 2.5
		dm.initial_velocity_max = 6.0
		dr.position = Vector3(s * 0.9 * b.hb, 0.1, -0.5)
		b.root.add_child(dr)
		b.em_drop.append(dr)
	# crête de poupe (hélice)
	var roost = fx._make(34, 0.8, SprayScript.K_SHEET, 0.85)
	var rm := roost.process_material as ParticleProcessMaterial
	rm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rm.emission_box_extents = Vector3(0.3, 0.03, 0.12)
	rm.direction = Vector3(0.0, 0.85, 1.0)
	rm.spread = 20.0
	rm.initial_velocity_min = 3.0
	rm.initial_velocity_max = 7.0
	roost.position = Vector3(0.0, 0.12, 2.75)
	b.root.add_child(roost)
	b.em_sheet.append(roost)
	var rd = fx._make(80, 0.7, SprayScript.K_DROP, 0.07)
	var rdm := rd.process_material as ParticleProcessMaterial
	rdm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rdm.emission_box_extents = Vector3(0.35, 0.04, 0.12)
	rdm.direction = Vector3(0.0, 1.0, 0.7)
	rdm.spread = 30.0
	rdm.initial_velocity_min = 3.5
	rdm.initial_velocity_max = 8.0
	rd.position = Vector3(0.0, 0.15, 2.75)
	b.root.add_child(rd)
	b.em_drop.append(rd)
	var mist = fx._make(14, 1.4, SprayScript.K_MIST, 1.2)
	var mm := mist.process_material as ParticleProcessMaterial
	mm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mm.emission_box_extents = Vector3(0.8, 0.08, 1.8)
	mm.direction = Vector3(0.0, 0.5, 1.0)
	mm.spread = 40.0
	mm.initial_velocity_min = 0.8
	mm.initial_velocity_max = 2.4
	mist.position = Vector3(0.0, 0.15, 0.6)
	b.root.add_child(mist)
	b.em_mist = mist
	# gerbe de réception : nappes, gouttes, brume, à usage unique, posées en monde
	var bs = fx._make(60, 0.8, SprayScript.K_SHEET, 0.8, true)
	var bd = fx._make(110, 0.7, SprayScript.K_DROP, 0.07, true)
	var bm = fx._make(14, 1.6, SprayScript.K_MIST, 1.3, true)
	for e in [bs, bd, bm]:
		e.top_level = true
		var epm := e.process_material as ParticleProcessMaterial
		epm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		epm.direction = Vector3.UP
		add_child(e)
		b.burst.append(e)


# --- audio ----------------------------------------------------------------------------------------------------------------

func _build_audio(b: ZBoat) -> void:
	if _eng_stream == null:
		_eng_stream = _make_engine()
		_hiss_stream = _make_hiss()
		for k in 4:
			_slaps.append(_make_slap(k, k >= 2))
	b.a_eng = _player3d(_eng_stream, 16.0, -3.0)
	b.a_eng.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	b.a_eng.position = Vector3(0.0, 0.8, 2.3)
	b.root.add_child(b.a_eng)
	b.a_eng.play()
	b.a_hiss = _player3d(_hiss_stream, 9.0, -9.0)
	b.a_hiss.position = Vector3(0.0, 0.0, 0.5)
	b.root.add_child(b.a_hiss)
	b.a_hiss.play()
	for k in 3:
		var s := _player3d(_slaps[0], 12.0, -2.0)
		s.position = Vector3(0.0, 0.0, -0.8)
		b.root.add_child(s)
		b.a_slap.append(s)

func _player3d(st: AudioStream, unit: float, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.bus = _bus
	p.unit_size = unit
	p.max_distance = 520.0
	p.volume_db = db
	p.attenuation_filter_cutoff_hz = 9000.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	return p

func _wav(data: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var n := data.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = ENGINE_SR
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w

## Bruit périodique (boucle sans raccord) : bruit blanc filtré deux fois en cercle.
func _noise_loop(n: int, lp: float, hp: float, seed_v: int) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		a[i] = r.randf() * 2.0 - 1.0
	var y := 0.0
	for pass_i in 2:
		for i in n:
			y += (a[i] - y) * lp
			a[i] = y
	var z := 0.0
	for pass_i in 2:
		for i in n:
			z += (a[i] - z) * hp
			a[i] = a[i] - z
	var mx := 0.0001
	for i in n:
		mx = maxf(mx, absf(a[i]))
	for i in n:
		a[i] /= mx
	return a

## Hors-bord : 1 s en boucle, fondamentale 100 Hz (explosions), sous-harmonique, harmoniques, raclement de l'échappement
## modulé au rythme des cylindres. pitch_scale 0,6 (ralenti) à 2,2 (plein régime).
func _make_engine() -> AudioStreamWAV:
	var n := ENGINE_SR
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	var ph: Array = []
	for h in 14:
		ph.append(r.randf() * TAU)
	var nz := _noise_loop(n, 0.35, 0.02, 11)
	var rasp := _noise_loop(n, 0.6, 0.15, 12)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(n)
		var f := 0.0
		for h in 14:
			var k := float(h + 1)
			f += sin(TAU * 100.0 * k * t + ph[h]) / pow(k, 0.85) * (1.0 if h < 9 else 0.5)
		var sub := sin(TAU * 50.0 * t + 0.7) * 0.8
		var firing := 0.62 + 0.38 * pow(0.5 + 0.5 * cos(TAU * 100.0 * t), 2.0)
		var wob := 1.0 + 0.10 * sin(TAU * 7.0 * t) + 0.05 * sin(TAU * 13.0 * t + 1.1)
		out[i] = ((f * 0.38 + sub * 0.55) * wob + (nz[i] * 0.4 + rasp[i] * 0.35) * firing) * 0.33
	return _wav(out, true)

## Eau qui glisse sous la coque : bruit large, boucle de 2 s.
func _make_hiss() -> AudioStreamWAV:
	var a := _noise_loop(ENGINE_SR * 2, 0.55, 0.01, 21)
	for i in a.size():
		a[i] *= 0.55
	return _wav(a, true)

## Claquement de coque : poum grave qui glisse de 150 à 55 Hz + gerbe de bruit ; big = réception plus longue.
func _make_slap(seed_v: int, big: bool) -> AudioStreamWAV:
	var r := RandomNumberGenerator.new()
	r.seed = 900 + seed_v
	var dur := 0.7 if big else 0.4
	var n := int(ENGINE_SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var f0 := 150.0 + r.randf() * 30.0
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / ENGINE_SR
		var f := lerpf(f0, 52.0, 1.0 - exp(-t * 18.0))
		phase += TAU * f / ENGINE_SR
		var thump := sin(phase) * exp(-t / (0.09 if big else 0.055))
		var w := r.randf() * 2.0 - 1.0
		lp += (w - lp) * (0.5 if t < 0.03 else 0.28)
		var splash := lp * exp(-t / (0.22 if big else 0.1)) * (0.9 if big else 0.7)
		var click := w * exp(-t / 0.004) * 0.7
		out[i] = (thump * 0.95 + splash + click) * 0.7
	return _wav(out, false)

func _slap(b: ZBoat, force: float, big: bool) -> void:
	if b.a_slap.is_empty():
		return
	var s: AudioStreamPlayer3D = b.a_slap[b.a_i % b.a_slap.size()]
	b.a_i += 1
	s.stream = _slaps[(2 if big else 0) + _rng.randi() % 2]
	s.volume_db = lerpf(-12.0, 2.0, clampf(force, 0.0, 1.0))
	s.pitch_scale = _rng.randf_range(0.88, 1.12)
	s.play()


# --- boucle principale --------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if main == null or main.get("waves") == null or main.get("player") == null:
		return
	var mode: String = str(main.get("mode"))
	var show := mode == "free" or mode == "race"
	if show != _shown:
		_shown = show
		visible = show
		for b in boats:
			_set_audio(b, show)
	if not show:
		if mode == "menu" or mode == "setup":
			if not boats.is_empty():
				clear_all()
		return
	if main.get("paused") == true:
		return
	var dt := minf(delta, 0.05)
	var now: float = main.time_s
	var pl = main.player
	var ppos := Vector2(pl.pos.x, pl.pos.z)
	_env_t -= dt
	if _env_t <= 0.0:
		_env_t = 0.6
		_sync_env()
	SprayScript.sync_env(main.get("ocean"), dt)
	# apparition naturelle : au large, hors de vue, seulement en mode libre
	if mode == "free" and _enabled:
		_spawn_t -= dt
		if _spawn_t <= 0.0:
			_spawn_t = _rng.randf_range(20.0, 40.0)
			var nat := 0
			for b in boats:
				if b.natural:
					nat += 1
			if nat < MAX_NATURAL:
				_spawn_natural(ppos)
	elif mode == "race":
		for b in boats.duplicate():
			if b.natural:
				_remove(b)
	var to_remove: Array = []
	for b in boats:
		b.age += dt
		b.dist_pl = b.p.distance_to(ppos)
		if b.natural and b.dist_pl > 1000.0:
			to_remove.append(b)
			continue
		b.lod = 0 if b.dist_pl < 100.0 else (1 if b.dist_pl < 240.0 else 2)
		b.frame += 1
		_steer(b, dt, ppos, pl)
		_sim(b, dt, now)
		_wake_emit(b, now)
		_refresh_cache(b, now)
		_apply_pose(b)
		_update_ribbon(b, now)
		_update_fx(b, dt)
		_update_audio(b, dt)
	for b in to_remove:
		_remove(b)

func _set_audio(b: ZBoat, on: bool) -> void:
	for a in [b.a_eng, b.a_hiss]:
		if a != null:
			a.stream_paused = not on

func _spawn_natural(ppos: Vector2) -> void:
	for tries in 14:
		var ang := _rng.randf() * TAU
		var d := _rng.randf_range(380.0, 620.0)
		var q := ppos + Vector2(cos(ang), sin(ang)) * d
		if not _in_play(q) or not _water_ok(q, 16.0):
			continue
		if not _lane_ok(q, Vector2(cos(ang + PI), sin(ang + PI)), 160.0, 14.0):
			continue
		var tgt := ppos + Vector2(_rng.randf_range(-150.0, 150.0), _rng.randf_range(-150.0, 150.0))
		var b := _make_boat(q, atan2(-(tgt.x - q.x), -(tgt.y - q.y)), true)
		if b != null:
			b.wp = tgt
			b.has_wp = true
			b.spd = CRUISE * 0.85
		return

func _in_play(q: Vector2) -> bool:
	var rc: Rect2 = Terrain.ai_box()
	return rc.grow(-120.0).has_point(q)

## Le couloir de longueur len dans la direction dir est-il assez profond de bout en bout ?
func _lane_ok(from: Vector2, dir: Vector2, len: float, min_depth: float) -> bool:
	var steps := 6
	for i in steps + 1:
		var q := from + dir * len * float(i) / float(steps)
		if not _water_ok(q, min_depth):
			return false
	return true

func _sync_env() -> void:
	var om = main.get("ocean")
	if om == null:
		return
	var mat := om.get("mat") as ShaderMaterial
	if mat == null:
		return
	var sss = mat.get_shader_parameter("sss_col")
	var ins = mat.get_shader_parameter("inscatter")
	var fc = mat.get_shader_parameter("foam_col")
	var st = mat.get_shader_parameter("storm")
	var storm := clampf(float(st) if st != null else 0.0, 0.0, 1.0)
	var c_sss: Color = sss if sss is Color else Color(0.08, 0.3, 0.26)
	var c_ins: Color = ins if ins is Color else Color(0.03, 0.2, 0.27)
	var c_foam: Color = fc if fc is Color else Color(0.86, 0.89, 0.88)
	var wc := Color(c_sss.r * 1.2 + c_ins.r * 0.9 + 0.03, c_sss.g * 1.2 + c_ins.g * 0.9 + 0.03, c_sss.b * 1.2 + c_ins.b * 0.9 + 0.03)
	var foam := Color(maxf(c_foam.r, 0.86), maxf(c_foam.g, 0.88), maxf(c_foam.b, 0.89)).lerp(Color(0.74, 0.77, 0.79), storm * 0.4)
	for b in boats:
		b.rib_mat.set_shader_parameter("water_col", Vector3(wc.r, wc.g, wc.b))
		b.rib_mat.set_shader_parameter("foam_col", Vector3(foam.r, foam.g, foam.b))
		b.rib_mat.set_shader_parameter("sky_k", 1.0 - 0.5 * storm)


# --- pilotage automatique -----------------------------------------------------------------------------------------------

func _pick_wp(b: ZBoat, ppos: Vector2) -> void:
	var rc: Rect2 = Terrain.ai_box().grow(-150.0)
	for tries in 16:
		var q: Vector2
		if _rng.randf() < 0.88:
			var ang := _rng.randf() * TAU
			q = ppos + Vector2(cos(ang), sin(ang)) * _rng.randf_range(180.0, 480.0)
		else:
			q = Vector2(_rng.randf_range(rc.position.x, rc.end.x), _rng.randf_range(rc.position.y, rc.end.y))
		if not rc.has_point(q) or not _water_ok(q, 16.0):
			continue
		var dir := (q - b.p)
		var ln := dir.length()
		if ln < 150.0:
			continue
		if not _lane_ok(b.p, dir / ln, minf(ln, 260.0), 12.0):
			continue
		b.wp = q
		b.has_wp = true
		return
	# rien de propre : demi-tour vers le joueur (toujours en eau libre)
	b.wp = ppos
	b.has_wp = true

func _steer(b: ZBoat, dt: float, ppos: Vector2, pl) -> void:
	if not b.has_wp or b.p.distance_to(b.wp) < 40.0:
		_pick_wp(b, ppos)
	var fwd := Vector2(-sin(b.yaw), -cos(b.yaw))
	var want := atan2(-(b.wp.x - b.p.x), -(b.wp.y - b.p.y))
	# trajectoires courbes : le cap voulu ondule lentement
	b.wander += dt
	want += 0.22 * sin(b.wander * 0.37 + b.phase) + 0.1 * sin(b.wander * 0.91 + b.phase * 2.0)
	var steer := wrapf(want - b.yaw, -PI, PI)
	# côtes et rochers : sondes devant (centre, +-30 deg) ; sous 11 m de fond, virer vers le côté le plus profond
	if b.frame % 3 == 0 or b.lod == 0:
		var danger := 0.0
		var best_side := 0.0
		var best_d := -1.0
		for k in [1, 2, 3]:
			var dist := b.spd * 1.5 * float(k) + 12.0
			var dc := _depth_at(b.p + fwd * dist)
			if dc < 11.0:
				danger = maxf(danger, 1.0 - float(k) * 0.22)
		if danger > 0.0:
			for sd in [-1.0, 1.0]:
				var ang: float = b.yaw + sd * 0.55
				var dv := Vector2(-sin(ang), -cos(ang))
				var dd := _depth_at(b.p + dv * (b.spd * 3.0 + 20.0)) + _depth_at(b.p + dv * (b.spd * 1.5 + 12.0))
				if dd > best_d:
					best_d = dd
					best_side = sd
			steer = best_side * 1.2 * danger + steer * (1.0 - danger) * 0.2
			b.has_wp = b.has_wp and danger < 0.5
	# joueur : on le contourne par l'arrière à plus de 35 m, jamais de collision
	var rel := b.p - ppos
	var dpl := rel.length()
	if dpl < 55.0 and dpl > 0.5:
		var away := atan2(-rel.x, -rel.y)
		var diff := wrapf(away - b.yaw, -PI, PI)
		var k := clampf((55.0 - dpl) / 30.0, 0.0, 1.0)
		steer = lerpf(steer, diff, k * 0.85)
	# virement : vitesse angulaire limitée par le rayon mini, lissée
	var wmax := b.spd / R_MIN
	var tgt_rate := clampf(steer * 1.4, -wmax, wmax)
	b.yaw_rate = lerpf(b.yaw_rate, tgt_rate, clampf(dt * 1.6, 0.0, 1.0))
	b.yaw += b.yaw_rate * dt
	# vitesse : à fond, un peu moins dans les virages serrés
	var vt := CRUISE * speed_gain * (1.0 - 0.22 * clampf(absf(b.yaw_rate) / maxf(wmax, 0.01), 0.0, 1.0)) * b.thr
	b.spd = lerpf(b.spd, vt, clampf(dt * 0.5, 0.0, 1.0))
	b.p += Vector2(-sin(b.yaw), -cos(b.yaw)) * b.spd * dt

func _depth_at(q: Vector2) -> float:
	var tr = main.get("terrain")
	if tr == null:
		return 30.0
	return float(tr.depth_at(q.x, q.y))


# --- physique de la coque ---------------------------------------------------------------------------------------------

func _sample(b: ZBoat, lz: float, now: float) -> Vector4:
	var s := Vector2(-sin(b.yaw), -cos(b.yaw))
	var q := b.p + s * (-lz)
	var sv := skip_id
	skip_id = b.id
	var r: Vector4 = main.waves.sample(q.x, q.y, now)
	skip_id = sv
	return r

func _sim(b: ZBoat, dt: float, now: float) -> void:
	# échantillons de mer : trois points de près, un seul (milieu) de loin
	var do_full := b.lod == 0 or (b.lod == 1 and b.frame % 2 == 0)
	var sampled := false
	if do_full:
		b.sea_b = _sample(b, Z_BOW, now).x
		b.sea = _sample(b, Z_MID, now)
		b.sea_s = _sample(b, Z_STERN, now).x
		sampled = true
	elif b.frame % 3 == 0:
		b.sea = _sample(b, Z_MID, now)
		var sl := b.sea.y * -sin(b.yaw) + b.sea.z * -cos(b.yaw)
		b.sea_b = b.sea.x + sl * (-Z_BOW + Z_MID)
		b.sea_s = b.sea.x - sl * (Z_STERN - Z_MID)
		sampled = true
	# niveau de l'eau sous la coque (moyenne des trois points), puis filtré : la longueur de la coque lisse le clapot court
	if sampled:
		b.hc_prev = b.sea_b * 0.2 + b.sea.x * 0.35 + b.sea_s * 0.45
		b.hc_t = now
	var hc_raw := b.hc_prev
	if b.hcf == 0.0 and b.hcf_prev == 0.0:
		b.hcf = hc_raw
		b.hcf_prev = hc_raw
	var kf := 1.0 - exp(-dt / 0.11)
	b.hcf += (hc_raw - b.hcf) * kf
	var r_now := clampf((b.hcf - b.hcf_prev) / maxf(dt, 0.001), -6.0, 6.0)
	b.hcf_rate = lerpf(b.hcf_rate, r_now, 0.35)
	b.hcf_prev = b.hcf
	var hc := b.hcf
	var hc_dot := b.hcf_rate
	var fwd := Vector2(-sin(b.yaw), -cos(b.yaw))
	var slope_f := (b.sea_b - b.sea_s) / (Z_STERN - Z_BOW)         # montée de la mer vers l'étrave
	var slope_r := b.sea.y * cos(b.yaw) + b.sea.z * -sin(b.yaw)     # montée de la mer vers tribord
	var plane := smoothstep(4.0, 11.0, b.spd)
	# --- vertical : ressort à sens unique sur le niveau de l'eau (+ amortisseur, sans traction vers le bas)
	var level := hc + SEA_RIDE - 0.05 * (1.0 - plane)
	var pen := level - b.y
	var K := 430.0
	var C := 17.0
	var was_air := b.air
	var acc := -9.81
	if pen > 0.0:
		var rel := b.vy - hc_dot
		var f := K * pen - C * rel
		acc += maxf(f, 0.0)
		b.air = false
		b.air_t = 0.0
	else:
		b.air = pen < -0.06
		if b.air:
			b.air_t += dt
	b.vy += acc * dt
	b.y += b.vy * dt
	# plafond souple : un zodiac reste « presque » dans l'eau (petits décollages seulement)
	var ceil_y := level + 0.7
	if b.y > ceil_y:
		b.y = ceil_y
		b.vy = minf(b.vy, 0.0)
	if b.y < level - 0.25:
		b.y = level - 0.25
		b.vy = maxf(b.vy, 0.0)
	# réception : choc vertical -> claquement + gerbe, et coup de tangage
	var landed := (was_air and not b.air) or (pen > 0.0 and b.vy - hc_dot < -1.6 and b.slap_cd <= 0.0)
	b.slap_cd = maxf(b.slap_cd - dt, 0.0)
	if landed and b.slap_cd <= 0.0:
		var force := clampf((-(b.vy - hc_dot) - 0.8) / 4.5, 0.15, 1.0)
		if was_air:
			force = maxf(force, clampf(b.air_t * 1.2, 0.25, 1.0))
		b.slap_cd = 0.18
		b.impact = force
		b.thv += 1.3 * force            # arrière d'abord : le nez se lève
		_slap(b, force, force > 0.55)
		_burst(b, force)
	# --- tangage : oscillateur (≈1,3 Hz) autour d'un assiette de planing qui suit la pente des vagues
	var th_t := lerpf(0.05, 0.15, plane) + 0.55 * atan(slope_f) * (1.0 if not b.air else 0.35)
	if b.air:
		th_t = 0.11 + clampf(-b.vy * 0.045, -0.12, 0.18)
	th_t = clampf(th_t, 0.02, 0.32)
	var w2 := 64.0
	b.thv += (w2 * (th_t - b.th) - 2.0 * 0.42 * sqrt(w2) * b.thv) * dt
	b.th += b.thv * dt
	# nez qui retombe trop bas : il tape l'eau et rebondit
	if b.th < 0.03 and b.thv < -0.5 and not b.air and b.spd > 5.0 and b.slap_cd <= 0.0:
		var fb := clampf(-b.thv / 2.2, 0.2, 1.0)
		b.thv = 1.3 + 0.8 * fb
		b.th = 0.03
		b.slap_cd = 0.22
		b.impact = fb
		_slap(b, fb * 0.85, false)
		_burst(b, fb * 0.6)
	b.th = clampf(b.th, -0.12, 0.45)
	# --- roulis : pente latérale + inclinaison dans les virages + bascule des vagues
	var lean := clampf(b.yaw_rate * b.spd * 0.034, -0.32, 0.32)
	var rt := -atan(slope_r) * 0.8 + lean * plane
	b.rollv += (46.0 * (rt - b.roll) - 2.0 * 0.3 * sqrt(46.0) * b.rollv) * dt
	b.roll += b.rollv * dt
	b.roll = clampf(b.roll, -0.5, 0.5)
	b.wet = lerpf(b.wet, 0.0 if b.air else 1.0, clampf(dt * 8.0, 0.0, 1.0))
	# régime moteur : monte avec la vitesse, s'emballe quand l'hélice sort de l'eau
	var rpm_t := 0.3 + 0.55 * plane + (0.35 if b.air else 0.0) + 0.04 * sin(now * 5.0 + b.phase)
	b.rpm = lerpf(b.rpm, rpm_t, clampf(dt * (6.0 if b.air else 2.5), 0.0, 1.0))

func _apply_pose(b: ZBoat) -> void:
	var bas := Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, b.th) * Basis(Vector3.BACK, b.roll)
	b.root.global_transform = Transform3D(bas, Vector3(b.p.x, b.y, b.p.y))
	if b.obs.size() >= 4:
		var f := Vector2(-sin(b.yaw), -cos(b.yaw)) * b.obs_hl
		b.obs[0] = b.p - f
		b.obs[1] = b.p + f
		b.obs[3] = b.y + b.obs_top


# --- sillage ---------------------------------------------------------------------------------------------------------------

func _wake_emit(b: ZBoat, now: float) -> void:
	# retirer les points trop vieux
	while b.cn > 0 and now - b.tb[0] > LIFE:
		b.px.remove_at(0)
		b.pz.remove_at(0)
		b.nx.remove_at(0)
		b.nz.remove_at(0)
		b.tb.remove_at(0)
		b.tk.remove_at(0)
		b.cn -= 1
	var back := Vector2(sin(b.yaw), cos(b.yaw))
	var stern := b.p + back * 2.0
	if b.spd < 2.0:
		return
	if b.last_p.x == INF or stern.distance_to(b.last_p) >= SPACING:
		var k := clampf(pow(b.spd / CRUISE, 1.4), 0.25, 1.2)
		if b.air:
			k *= 0.4
		b.last_p = stern
		b.px.append(stern.x)
		b.pz.append(stern.y)
		b.nx.append(cos(b.yaw))
		b.nz.append(-sin(b.yaw))
		b.tb.append(now)
		b.tk.append(k)
		b.cn += 1
		while b.cn > MAX_PTS:
			b.px.remove_at(0)
			b.pz.remove_at(0)
			b.nx.remove_at(0)
			b.nz.remove_at(0)
			b.tb.remove_at(0)
			b.tk.remove_at(0)
			b.cn -= 1

func _update_ribbon(b: ZBoat, now: float) -> void:
	if b.rib_mat == null:
		return
	var every := 3 if b.lod == 0 else (5 if b.lod == 1 else 9)
	if (b.frame + b.id) % every != 0:
		return
	b.ribbon.visible = b.cn >= 1
	if b.cn < 1:
		return
	# uniformes : les mêmes gaussiennes que bump()
	var pa := PackedVector4Array()
	var ca := PackedVector4Array()
	pa.resize(64)
	ca.resize(64)
	for i in b.cn:
		pa[i] = Vector4(b.px[i], b.pz[i], b.nx[i], b.nz[i])
		ca[i] = Vector4(b.c_off[i], b.c_sig[i], b.c_amp[i], 0.0)
	b.rib_mat.set_shader_parameter("pts", pa)
	b.rib_mat.set_shader_parameter("cf", ca)
	b.rib_mat.set_shader_parameter("count", b.cn)
	b.rib_mat.set_shader_parameter("t", now)
	# maillage : 3 rangées de coque (étrave, milieu, quart arrière : l'eau repoussée le long des boudins), la poupe, puis une
	# rangée par point du sillage ; K colonnes
	var K := 13
	var HN := 3
	var rows := b.cn + HN + 1
	var back := Vector2(sin(b.yaw), cos(b.yaw))
	var cxs := PackedFloat32Array()
	var czs := PackedFloat32Array()
	var rxs := PackedFloat32Array()
	var rzs := PackedFloat32Array()
	var ags := PackedFloat32Array()
	var sts := PackedFloat32Array()
	var hws := PackedFloat32Array()
	cxs.resize(rows)
	czs.resize(rows)
	rxs.resize(rows)
	rzs.resize(rows)
	ags.resize(rows)
	sts.resize(rows)
	hws.resize(rows)
	var spd_k := clampf(pow(b.spd / CRUISE, 1.2), 0.3, 1.1)
	var rgt := Vector2(cos(b.yaw), -sin(b.yaw))
	var hz := [-2.6, -0.8, 0.9, 2.0]          # position le long de la coque (z local, + vers l'arrière)
	var hw_head := [1.8, 2.6, 3.0, 3.0]
	var st_head := [0.75, 0.95, 1.0, 1.0]
	for r in HN + 1:
		var q: Vector2 = b.p + back * float(hz[r])
		cxs[r] = q.x
		czs[r] = q.y
		rxs[r] = rgt.x
		rzs[r] = rgt.y
		ags[r] = 0.0
		sts[r] = float(st_head[r]) * spd_k
		hws[r] = float(hw_head[r])
	for r in range(HN + 1, rows):
		var i := b.cn - (r - HN)
		cxs[r] = b.px[i]
		czs[r] = b.pz[i]
		rxs[r] = b.nx[i]
		rzs[r] = b.nz[i]
		var age := maxf(now - b.tb[i], 0.0)
		ags[r] = age
		sts[r] = clampf(b.tk[i] * 1.05 * exp(-age / 3.4) - 0.04, 0.0, 1.0)
		hws[r] = _off_at(age) + 2.6 * _sig_at(age) + 0.6
	# mer nue (sans sillage) : un échantillon toutes les `step` rangées, interpolé entre deux
	var step := 5 if b.lod == 0 else 8
	var hs := PackedFloat32Array()
	var gxs := PackedFloat32Array()
	var gzs := PackedFloat32Array()
	hs.resize(rows)
	gxs.resize(rows)
	gzs.resize(rows)
	var sv := skip_id
	skip_id = -2
	var samp: Array = []
	for r in rows:
		if r == 0 or r == HN or (r > HN and (r - HN) % step == 0) or r == rows - 1:
			var sm: Vector4 = main.waves.sample(cxs[r], czs[r], now)
			hs[r] = sm.x
			gxs[r] = sm.y
			gzs[r] = sm.z
			samp.append(r)
	skip_id = sv
	for k in range(samp.size() - 1):
		var r0: int = samp[k]
		var r1: int = samp[k + 1]
		for r in range(r0 + 1, r1):
			var f := float(r - r0) / float(r1 - r0)
			hs[r] = lerpf(hs[r0], hs[r1], f)
			gxs[r] = lerpf(gxs[r0], gxs[r1], f)
			gzs[r] = lerpf(gzs[r0], gzs[r1], f)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize(rows * K)
	cols.resize(rows * K)
	uvs.resize(rows * K)
	nrm.resize(rows * K)
	for r in rows:
		var age := ags[r]
		var off := _off_at(age)
		var hw := hws[r]
		var arm_u := off / hw
		var age01 := clampf(age / LIFE, 0.0, 1.0)
		for j in K:
			var u := -1.0 + 2.0 * float(j) / float(K - 1)
			var x := cxs[r] + rxs[r] * u * hw
			var z := czs[r] + rzs[r] * u * hw
			var vi := r * K + j
			verts[vi] = Vector3(x, hs[r] + gxs[r] * (x - cxs[r]) + gzs[r] * (z - czs[r]), z)
			cols[vi] = Color(age01, arm_u, sts[r], clampf(hw / 48.0, 0.0, 1.0))
			uvs[vi] = Vector2(u, age01)
			nrm[vi] = Vector3.UP
	for r in rows - 1:
		for j in K - 1:
			var a := r * K + j
			idx.append(a)
			idx.append(a + 1)
			idx.append(a + K)
			idx.append(a + 1)
			idx.append(a + K + 1)
			idx.append(a + K)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	b.rib_mesh.clear_surfaces()
	b.rib_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


# --- embruns et sons ------------------------------------------------------------------------------------------------------

func _update_fx(b: ZBoat, dt: float) -> void:
	var on := not b.air and b.spd > 3.0 and b.lod <= 1
	var k := clampf((b.spd - 3.0) / 11.0, 0.0, 1.0) * (0.4 + 0.6 * b.wet)
	for i in b.em_sheet.size():
		var e: GPUParticles3D = b.em_sheet[i]
		e.emitting = on and k > 0.05
		e.amount_ratio = clampf(k, 0.05, 1.0)
	for e in b.em_drop:
		var d: GPUParticles3D = e
		d.emitting = on and k > 0.12 and b.lod == 0
		d.amount_ratio = clampf(k * 0.9, 0.05, 1.0)
	b.em_mist.emitting = on and k > 0.25
	b.em_mist.amount_ratio = clampf(k, 0.1, 1.0)
	# en l'air : ça ruisselle encore un peu
	if b.air and b.air_t < 0.6:
		for e in b.em_drop:
			var d2: GPUParticles3D = e
			d2.emitting = b.lod == 0
			d2.amount_ratio = 0.3

func _burst(b: ZBoat, force: float) -> void:
	if b.lod >= 2 or b.burst.size() < 3:
		return
	var fwd := Vector3(-sin(b.yaw), 0.0, -cos(b.yaw))
	var at := Vector3(b.p.x, b.y, b.p.y) + fwd * 0.4
	var basis := Basis.looking_at(fwd, Vector3.UP)
	for j in 3:
		var e: GPUParticles3D = b.burst[j]
		var pm := e.process_material as ParticleProcessMaterial
		e.global_transform = Transform3D(basis, at)
		pm.emission_box_extents = Vector3(0.9 + 0.5 * force, 0.04, 1.8 + 0.8 * force)
		match j:
			0:
				pm.spread = 55.0
				pm.initial_velocity_min = 2.0 + 2.0 * force
				pm.initial_velocity_max = 4.0 + 4.0 * force
			1:
				pm.spread = 45.0
				pm.initial_velocity_min = 3.0 + 3.0 * force
				pm.initial_velocity_max = 6.0 + 6.0 * force
			_:
				pm.spread = 70.0
				pm.initial_velocity_min = 0.6 + 0.6 * force
				pm.initial_velocity_max = 1.4 + 1.6 * force
		e.amount_ratio = clampf(0.35 + 0.65 * force, 0.2, 1.0)
		e.restart()
		e.emitting = true

func _update_audio(b: ZBoat, dt: float) -> void:
	if b.a_eng == null:
		return
	b.a_eng.pitch_scale = lerpf(0.62, 2.1, clampf(b.rpm, 0.0, 1.0))
	b.a_eng.volume_db = lerpf(-8.0, 1.0, clampf(b.rpm, 0.0, 1.0)) + (2.0 if b.air else 0.0)
	var k := clampf((b.spd - 2.0) / 12.0, 0.0, 1.0) * b.wet
	b.a_hiss.volume_db = lerpf(-40.0, -4.0, k)
	b.a_hiss.pitch_scale = lerpf(0.8, 1.3, k)
