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
##  - Nez (26 déc., remi : « l'avant du zodiac doit rebondir sur l'eau ») : il tape, rebondit, vole une demi-seconde et
##    retombe, arrière dans l'eau (NOSE_*). Chaque choc fait une gerbe de chaque côté de l'étrave.
##  - Sillage : la même eau repoussée que les ferries, en plus petit (boat_wake.gd) : bourrelet d'étrave, deux vagues en V,
##    mousse. Relief et écume dans la mer elle-même, donc le joueur, la caméra et les IA flottent dessus.
##  - Son : scripts/audio/zodiac_sound.gd (moteur selon le régime, eau sous la coque, claquements), en 3D sur le bus Effets.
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
const BoatWake := preload("res://scripts/world/boat_wake.gd")

const MAX_TOTAL := 5
const MAX_NATURAL := 2
const RESERVE := 3               # bateaux construits pendant le chargement, puis réutilisés (voir prepare)
const CRUISE := 15.0            # m/s (~29 nds) : à fond
const R_MIN := 24.0             # rayon de virage mini (m)
const Z_BOW := -2.2
const Z_MID := 0.2
const Z_STERN := 2.0
const SEA_RIDE := 0.07          # m : la coque touche l'eau quand elle passe sous mer + 0,07
# rebond du nez : il quitte l'eau avec une vitesse de NOSE_KICK (rad/s, au hasard entre les deux) et retombe avec NOSE_G
const NOSE_REST := 0.10         # rad : assiette quand le nez porte sur l'eau plate
const NOSE_G := 4.6             # rad/s²
const NOSE_KICK := Vector2(0.35, 0.85)
const NOSE_PIVOT := 1.35        # m derrière le centre : la coque se cabre autour de l'arrière, qui reste dans l'eau

## Réglage à la main (tests) : multiplie la vitesse de croisière.
static var speed_gain := 1.0
static var _next_id := 1


class ZBoat extends RefCounted:
	var id := 0
	var natural := false
	var root: Node3D
	var slot := -1               # place dans BoatWake
	var trail := BoatWake.Trail.new()
	var nose_c := 0.1            # assiette à laquelle le nez touche l'eau, lissée
	var nose := 0.0              # nez dans l'eau (1) ou en l'air (0), lissé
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
	# sons
	var snd: ZodiacSound
	# embruns
	var em_sheet: Array = []     # GPUParticles3D en continu (nappes)
	var em_drop: Array = []
	var em_mist: GPUParticles3D
	var burst: Array = []        # [nappes, gouttes, brume] à usage unique
	var nose_burst: Array = []   # deux jeux de gerbes d'étrave, utilisés à tour de rôle
	var nose_i := 0
	var pivot_cache := Basis.IDENTITY


# --- état du gestionnaire ---------------------------------------------------------------------------------------------
var main = null
var boats: Array = []
var _reserve: Array = []         # ZBoat rangés : construits, cachés, prêts à servir
var _spawn_t := 12.0
var _rng := RandomNumberGenerator.new()
var _fx: Node3D = null            # fabrique de particules (SprayFX)
var _enabled := true
var _rib_script: Script = null
var _shown := true


func setup(m) -> void:
	main = m
	name = "ZodiacFleet"
	for i in range(BoatWake.FERRIES, BoatWake.SLOTS):
		BoatWake.clear(i)
	_rng.randomize()
	if ResourceLoader.exists(RibPath):
		_rib_script = load(RibPath)
	_fx = SprayScript.new()
	add_child(_fx)


func _exit_tree() -> void:
	for i in range(BoatWake.FERRIES, BoatWake.SLOTS):
		BoatWake.clear(i)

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
	_push_wake()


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
	var b := _take_kit()
	b.natural = natural
	b.p = pos
	b.yaw = yaw
	b.spd = CRUISE * 0.8 * speed_gain
	b.phase = _rng.randf() * TAU
	b.slot = _free_slot()
	b.y = _sea_h(pos.x, pos.y, b.slot) + SEA_RIDE
	b.hc_prev = b.y
	boats.append(b)
	b.obs = [Vector2.ZERO, Vector2.ZERO, b.obs_half, b.y + b.obs_top, "Zodiac percuté !"]
	if main != null and main.get("props") != null:
		main.props.dyn_obstacles.append(b.obs)
	_apply_pose(b)
	return b

func _remove(b: ZBoat) -> void:
	boats.erase(b)
	_free_boat(b)

func _free_slot() -> int:
	for i in range(BoatWake.FERRIES, BoatWake.SLOTS):
		if boats.all(func(o: ZBoat) -> bool: return o.slot != i):
			return i
	return BoatWake.SLOTS - 1

func _free_boat(b: ZBoat) -> void:
	BoatWake.clear(b.slot)
	if main != null and main.get("props") != null:
		main.props.dyn_obstacles.erase(b.obs)
	_park(b)

# --- réserve ------------------------------------------------------------------------------------------------------------
# remi, 26 déc. : chute de FPS à chaque apparition. Coque, pilote, drapeau, son et une vingtaine d'émetteurs étaient
# construits d'un coup au milieu de la partie, puis jetés. Ils le sont maintenant derrière l'écran de chargement.

func _build_kit() -> ZBoat:
	var b := ZBoat.new()
	b.id = _next_id
	_next_id += 1
	_build_visual(b)
	_build_audio(b)
	_build_spray(b)
	return b

## Construit un bateau de la réserve. Renvoie false quand elle est pleine (main l'appelle entre deux images du chargement).
func prepare() -> bool:
	if _reserve.size() >= RESERVE:
		return false
	ZodiacSound.preload_all()
	_park(_build_kit())
	return true

## Bateau neuf (état remis à zéro) sur un visuel de la réserve ; réserve vide : construit sur place.
func _take_kit() -> ZBoat:
	if _reserve.is_empty():
		return _build_kit()
	var k: ZBoat = _reserve.pop_front()
	var b := ZBoat.new()
	for f in ["id", "root", "hb", "obs_half", "obs_hl", "pilot", "flag", "snd", "em_sheet", "em_drop", "em_mist", "burst", "nose_burst"]:
		b.set(f, k.get(f))
	for e: GPUParticles3D in _emitters(b):
		e.restart()          # oublie les gouttes du passage précédent
		e.emitting = false
		e.visible = true
	b.root.visible = true
	return b

## Range un bateau : caché et muet, à la fin de la file (les bateaux tournent).
func _park(b: ZBoat) -> void:
	b.root.visible = false
	for e: GPUParticles3D in _emitters(b):
		e.emitting = false
		if e.top_level:
			e.visible = false
	b.snd.rearm()
	_reserve.append(b)

func _emitters(b: ZBoat) -> Array:
	return b.em_sheet + b.em_drop + [b.em_mist] + b.burst + b.nose_burst[0] + b.nose_burst[1]

## Montre la réserve devant la caméra, embruns lancés, sous l'écran de chargement : les shaders se compilent et les
## textures montent dans la carte graphique à ce moment-là. on = false : tout est rangé.
func warm_up(cam: Transform3D, on: bool) -> void:
	visible = on or _shown
	for i in _reserve.size():
		var b: ZBoat = _reserve[i]
		b.root.visible = on
		if on:
			b.root.global_transform = Transform3D(cam.basis, cam * Vector3((i - 1) * 4.0, -1.0, -12.0))
		for e: GPUParticles3D in _emitters(b):
			if e.top_level:
				e.visible = on
				if on:
					e.global_position = b.root.global_position
			if on:
				e.amount_ratio = 1.0
				e.restart()
			else:
				e.emitting = false

func _sea_h(x: float, z: float, slot: int) -> float:
	BoatWake.skip = slot
	var h: float = main.waves.sample(x, z, main.time_s).x
	BoatWake.skip = -1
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
	# choc du nez : de chaque côté de l'étrave, une nappe basse et large, des gouttes, un peu de brume
	for i in 2:
		var jets: Array = []
		for s in [-1.0, 1.0]:
			for d: Array in [[34, 0.8, SprayScript.K_SHEET, 0.95, 3.0, 6.5, 0.75], [60, 0.8, SprayScript.K_DROP, 0.075, 3.5, 8.0, 1.0], [7, 1.3, SprayScript.K_MIST, 1.2, 1.2, 2.6, 0.5]]:
				var e: GPUParticles3D = fx._make(d[0], d[1], d[2], d[3], true)
				e.top_level = true
				var npm := e.process_material as ParticleProcessMaterial
				npm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
				npm.emission_box_extents = Vector3(0.12, 0.05, 0.7)
				npm.direction = Vector3(s, d[6], -0.35)
				npm.spread = 26.0
				npm.initial_velocity_min = d[4]
				npm.initial_velocity_max = d[5]
				e.set_meta("side", s)
				add_child(e)
				jets.append(e)
		b.nose_burst.append(jets)


# --- audio ----------------------------------------------------------------------------------------------------------------

func _build_audio(b: ZBoat) -> void:
	b.snd = ZodiacSound.new()
	b.snd.name = "Son"
	b.root.add_child(b.snd)

func _slap(b: ZBoat, force: float, big: bool) -> void:
	if b.snd != null:
		b.snd.slap(force, big)

func _hold_audio(dt: float) -> void:
	for b in boats:
		if b.snd != null:
			b.snd.hold(dt)


# --- boucle principale --------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if main == null or main.get("waves") == null or main.get("player") == null:
		return
	var mode: String = str(main.get("mode"))
	var show := mode == "free" or mode == "race"
	if show != _shown:
		_shown = show
		visible = show
	if not show:
		if mode == "menu" or mode == "setup":
			if not boats.is_empty():
				clear_all()
		_hold_audio(delta)
		return
	# pause, carte, arrêt sur image du tutoriel : les bateaux s'arrêtent et se taisent
	if main.get("paused") == true or main.get("_tuto_hold") == true:
		_hold_audio(delta)
		return
	var dt := minf(delta, 0.05)
	var now: float = main.time_s
	var pl = main.player
	var ppos := Vector2(pl.pos.x, pl.pos.z)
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
		_wake(b, now)
		_apply_pose(b)
		_update_fx(b, dt)
		_update_audio(b, dt)
	for b in to_remove:
		_remove(b)
	_push_wake()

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
	BoatWake.skip = b.slot
	var r: Vector4 = main.waves.sample(q.x, q.y, now)
	BoatWake.skip = -1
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
		b.thv += 0.8 * force            # arrière d'abord : le nez se lève
		_slap(b, force, force > 0.55)
		_burst(b, force)
	_nose(b, dt, slope_f, maxf(b.y - level, 0.0), plane)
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

## Tangage : le nez est une balle qui rebondit. En l'air il retombe (NOSE_G) ; quand il touche l'eau il tape, fait sa gerbe et
## repart vers le haut, d'autant plus fort qu'il tombait vite ou que la vague montait. À basse vitesse il flotte simplement.
func _nose(b: ZBoat, dt: float, slope_f: float, up: float, plane: float) -> void:
	# assiette pour laquelle l'étrave touche l'eau (plus basse quand toute la coque a décollé)
	var c := clampf(NOSE_REST * lerpf(0.5, 1.0, plane) + 0.7 * atan(slope_f), -0.08, 0.3) - minf(up, 0.6) / (NOSE_PIVOT - Z_BOW)
	var before := b.nose_c
	b.nose_c = lerpf(b.nose_c, c, 1.0 - exp(-dt / 0.07))
	var rate := clampf((b.nose_c - before) / maxf(dt, 0.001), -1.5, 1.5)
	b.thv -= NOSE_G * dt
	b.th += b.thv * dt
	if b.th <= b.nose_c:
		var hit := maxf(rate - b.thv, 0.0)
		b.th = b.nose_c
		b.thv = rate
		if plane > 0.25 and hit > 0.25:
			b.thv = minf((_rng.randf_range(NOSE_KICK.x, NOSE_KICK.y) + 0.3 * hit) * plane + maxf(rate, 0.0) * 0.4, 1.9)
			var force := clampf(hit / 2.0, 0.0, 1.0) * plane
			_nose_splash(b, force)
			if force > 0.3 and b.slap_cd <= 0.0:
				b.slap_cd = 0.22
				b.impact = force
				_slap(b, force * 0.75, false)
	if b.th > 0.42:
		b.th = 0.42
		b.thv = minf(b.thv, 0.0)
	b.nose = lerpf(b.nose, 1.0 if b.th < b.nose_c + 0.06 else 0.0, 1.0 - exp(-dt * 14.0))

func _apply_pose(b: ZBoat) -> void:
	var bas := Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, b.th) * Basis(Vector3.BACK, b.roll)
	# la coque se cabre autour de son arrière : sans ça, nez en l'air, le moteur coulerait
	var lift := NOSE_PIVOT * (sin(b.th) - sin(NOSE_REST + 0.04))
	b.root.global_transform = Transform3D(bas, Vector3(b.p.x, b.y + maxf(lift, 0.0), b.p.y))
	if b.obs.size() >= 4:
		var f := Vector2(-sin(b.yaw), -cos(b.yaw)) * b.obs_hl
		b.obs[0] = b.p - f
		b.obs[1] = b.p + f
		b.obs[3] = b.y + b.obs_top


# --- eau repoussée --------------------------------------------------------------------------------------------------------

func _wake(b: ZBoat, now: float) -> void:
	var f := Vector2(-sin(b.yaw), -cos(b.yaw))
	var bow := b.p + f * 1.2
	var v := clampf((b.spd - 2.0) / (CRUISE - 2.0), 0.0, 1.0)
	# coque ou nez en l'air : moins d'eau déplacée, le sillage sort par paquets
	var k := v * (0.45 + 0.55 * b.wet) * b.hb
	b.trail.add(1, bow, now, k)
	BoatWake.set_boat(b.slot, b.trail, bow, f, now, k, v * b.wet * (0.3 + 0.9 * b.nose))

func _push_wake() -> void:
	if main != null and main.get("ocean") != null:
		BoatWake.push(main.ocean.mat)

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

## Gerbe du nez qui tape l'eau : deux jeux à tour de rôle, pour ne pas couper la précédente.
func _nose_splash(b: ZBoat, force: float) -> void:
	if b.lod >= 2 or force < 0.12:
		return
	var f := Vector3(-sin(b.yaw), 0.0, -cos(b.yaw))
	var bas := Basis.looking_at(f, Vector3.UP)
	b.nose_i = 1 - b.nose_i
	for e: GPUParticles3D in b.nose_burst[b.nose_i]:
		var side: float = e.get_meta("side")
		e.global_transform = Transform3D(bas, Vector3(b.p.x, b.sea_b + 0.05, b.p.y) + f * 1.5 + bas.x * side * 0.5 * b.hb)
		e.amount_ratio = clampf(0.3 + 0.8 * force, 0.2, 1.0)
		e.restart()

func _update_audio(b: ZBoat, dt: float) -> void:
	if b.snd == null:
		return
	var pl = main.player
	# point d'écoute : la tête du rider en jeu (CameraRig.hear), sinon la caméra
	var ear: Node3D = get_viewport().get_audio_listener_3d()
	if ear == null:
		ear = get_viewport().get_camera_3d()
	var cam: Vector3 = ear.global_position if ear != null else pl.pos
	# caméra accrochée au planchiste : elle avance avec lui ; caméra libre ou plan fixe : à l'arrêt
	var lv: Vector3 = pl.vh if cam.distance_to(pl.pos) < 40.0 else Vector3.ZERO
	var fwd := Vector3(-sin(b.yaw), 0.0, -cos(b.yaw))
	var at := Vector3(b.p.x, b.y + 0.6, b.p.y) - fwd * 1.8
	b.snd.tick(dt, at, fwd * b.spd, fwd, cam, lv, b.rpm, b.spd, b.wet)
