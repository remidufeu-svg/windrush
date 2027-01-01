class_name MeshyRider
extends Rider
## Planchiste Meshy (squelette type Mixamo avec doigts) qui remplace le rider procédural.
## remi 13 déc. soir : corps refait de zéro. Debout sur la planche, la pose vient d'une chaîne
## de contraintes simple (pieds dans les straps -> bassin tenu par un bout de harnais de
## longueur fixe -> buste qui suit le wishbone -> IK à deux os des membres, pôles fixes) réglée
## dans le mode réglage (F4, onglet PERSONNAGE, règles dans tuning.gd BODY_PARAMS).
## Le Rider procédural ne sert plus qu'aux chutes (vol, plongeon). Le personnage regarde +Z au
## repos (T-pose, combinaison).

const RiderLook := preload("res://scripts/player/rider_look.gd")  # apparence CUSTOM > RIDER
const SCENE := RiderLook.SCENE   # corps + 4 têtes + casque + gilet (windsurfer_custom.glb)
const HARNESS := "res://assets/characters/harnais.glb"
const HARNESS_SCALE := Vector3(0.93, 0.9, 0.93)       # harnais ajusté à la taille (perso v5 en combinaison)
const HARNESS_SHIFT := Vector3(0.0, 0.02, 0.01)
const HARNESS_CENTER := Vector3(-0.01, 0.97, -0.03)    # centre du bassin (repos)
const HOOK_REST := Vector3(-0.02, 0.985, 0.215)        # crochet du harnais d'origine (repos)
const ANKLE_H := 0.124                                 # cheville au-dessus de la semelle
const ANKLE_BACK := 0.085                             # cheville derrière le strap (strap sur le cou-de-pied)
const M_SHOULDER_HALF := 0.193
const SEAT_LIFT := 0.07        # accroché : hauteur maxi du bassin au-dessus de la pose sans harnais
const KNUCKLE_PAST := 0.014    # m : base des doigts au-delà de l'axe du tube (calée sur la peau de la main, voir GRIP_FIX)
const FOLLOW_RATE := 10.0   # 1/s : vitesse maxi à laquelle la paume tourne autour du tube pour garder le poignet droit
const FOLLOW_DEAD := 0.05   # rad : écart de poignet toléré sans bouger la main (elle reste calée sur le tube)
const FOLLOW_MAX := 1.9     # rad : rotation maxi de la paume depuis le dessus du tube
const FOLLOW_BACK := 3.0    # main presque à l'envers (au-delà de 135°) : retour progressif à la paume dessus
const GRIP_PALM := 0.020   # m : os de la base des doigts au-dessus du tube (épaisseur réelle de la paume)
const FA_RATE := 6.0   # 1/s : vitesse à laquelle la paume suit l'avant-bras
## remi 23 déc. (« les doigts et la main doivent être figés en position prise de bar, calcul pas ça ») :
## pose des doigts PRÉENREGISTRÉE pour la prise du wishbone. Plus aucun calcul sur les doigts : la main est
## posée sur le tube (_grip_wrist), les phalanges prennent cette rotation fixe, exprimée dans le repère de
## la main (X = direction de la main, Y = normale de paume, Z = axe de flexion, degrés, composée Z puis Y puis X).
## Un seul réglage : GRIP_CLOSE (1 = pose enregistrée, 0 = pose de repos) ; les retouches F4 doigts / pouce restent ajoutées après.
const GRIP_CLOSE := 1.0
## 25 déc. : pose calée sur la peau de la main pour un tube de 20,5 mm (paume, doigts et pouce au contact à 1 mm
## près, pouce dessous). Main gauche = miroir de la droite. Vérifier avec tools/grip_shots.tscn.
const GRIP_FIX := {
	"Right": {
		"Index1": Vector3(0, 0, 27), "Index2": Vector3(0, 0, 62), "Index3": Vector3(0, 0, 25),
		"Middle1": Vector3(0, 0, 42), "Middle2": Vector3(0, 0, 38), "Middle3": Vector3(0, 0, 49),
		"Ring1": Vector3(0, 0, 44), "Ring2": Vector3(0, 0, 11), "Ring3": Vector3(0, 0, 54),
		"Pinky1": Vector3(0, 0, 26), "Pinky2": Vector3(0, 0, 5), "Pinky3": Vector3(0, 0, 31),
		"Thumb1": Vector3(-6, 27, 32), "Thumb2": Vector3(0, 2, 7), "Thumb3": Vector3(0, 1, -18)},
	"Left": {
		"Index1": Vector3(0, 0, 27), "Index2": Vector3(0, 0, 62), "Index3": Vector3(0, 0, 25),
		"Middle1": Vector3(0, 0, 42), "Middle2": Vector3(0, 0, 38), "Middle3": Vector3(0, 0, 49),
		"Ring1": Vector3(0, 0, 44), "Ring2": Vector3(0, 0, 11), "Ring3": Vector3(0, 0, 54),
		"Pinky1": Vector3(0, 0, 26), "Pinky2": Vector3(0, 0, 5), "Pinky3": Vector3(0, 0, 31),
		"Thumb1": Vector3(6, -27, 32), "Thumb2": Vector3(0, -2, 7), "Thumb3": Vector3(0, -1, -18)},
}
## Mêmes doigts, main en biais de -16 et +16 degrés sur le tube (main droite, seule la flexion change, pouce entier).
## Calé comme GRIP_FIX sur la peau de la main ; entre les deux, mélange linéaire. Gauche = miroir.
const GRIP_YAW_DEG := 16.0
const GRIP_YAW := [
	{"Thumb1": Vector3(-17, 15, 15), "Thumb2": Vector3(0, 2, 23), "Thumb3": Vector3(0, 1, -12), "Index1": Vector3(0, 0, 15), "Index2": Vector3(0, 0, 64), "Index3": Vector3(0, 0, 23), "Ring1": Vector3(0, 0, 56), "Ring2": Vector3(0, 0, 4), "Ring3": Vector3(0, 0, 56), "Pinky1": Vector3(0, 0, 50), "Pinky2": Vector3(0, 0, -2), "Pinky3": Vector3(0, 0, 31)},
	{"Thumb1": Vector3(-15, 39, 50), "Thumb2": Vector3(0, 2, -41), "Thumb3": Vector3(0, 1, 5), "Index1": Vector3(0, 0, 41), "Index2": Vector3(0, 0, 56), "Index3": Vector3(0, 0, 30), "Ring1": Vector3(0, 0, 34), "Ring2": Vector3(0, 0, 14), "Ring3": Vector3(0, 0, 53), "Pinky1": Vector3(0, 0, 10), "Pinky2": Vector3(0, 0, -4), "Pinky3": Vector3(0, 0, 33)},
]
var grip_fix: Dictionary = GRIP_FIX   # banc : remplaçable pour régler la pose
const THUMB_SIDE := 0.008   # m : le pouce se pose à côté de l'index, jamais sur lui
const GRIP_CLR := [0.0116, 0.0098, 0.0087, 0.0137, 0.0129, 0.0104]   # rayon des phalanges côté paume + 1 mm (doigts 1-3, pouce 1-3)
const GRIP_AMAX := [1.6, 1.9, 1.35, 0.9, 1.0, 1.2]                      # flexion maxi par articulation (rad)
const GRIP_TILT := 0.05                                # talon de la main relevé au-dessus du tube (rad) : la paume ne traverse plus le tube
const PALM_T := 0.018                                  # épaisseur paume (os -> peau côté paume)
const GLOVES_ON := false                               # gants de windsurf noirs sur les mains
const GLOVE_X := 0.640                                 # le gant remonte sur le bas de la manche (|x| au repos)
const GLOVE_T := 0.0032                                # épaisseur du gant (m)
const WRAP_AMAX := 1.55                               # flexion maxi d'une phalange autour du tube (rad)
const WRAP_MCP := 1.2
const BOOM_R := 0.0205                                 # rayon du tube, mousse comprise (= R_FOAM de boom_build.gd ; poignées de wing : pareil)
const WRIST_BACK := 0.08                               # poignet en retrait du tube, dans l'axe de l'avant-bras
const TACK_R := 0.40              # virement : distance du bassin à l'axe du mât pendant le tour (m)
const TACK_LEG := 0.93            # virement : extension des jambes pendant le tour
const TACK_RATE := 6.0            # 1/s : vitesse maxi du fondu navigation <-> tour du mât
const SUPPLE := 1.0              # souplesse globale (0 = rigide)
# remi 1er janv. (« le personnage tremblote, l'amorti doit être plus ample et plus doux ») : ressorts du
# bassin plus lents et bien amortis (avant 2,1 Hz amorti 0,28 et 1,3 Hz amorti 0,35 : ils oscillaient)
const SUS_FY := 1.25
const SUS_ZY := 0.55
const SUS_FX := 0.9
const SUS_ZX := 0.6
const SUS_GY := 0.36            # course pour 1 m/s² (avant 0,55 ; ressort plus souple : 1,8 fois plus de course)
const SUS_GX := 0.19            # (avant 0,30 : 1,3 fois plus de course)
const SUS_ACC := 6.0            # 1/s : lissage de l'accélération ressentie (avant 12)
const BOOM_MIN_CHEST := 0.2   # distance mini poitrine/épaules - tube du wishbone (m)
const FEET_MIN_GAP := 0.3      # écart mini pied avant / pied arrière le long de la planche (m)
const BOOM_MIN_HEAD := 0.18    # distance mini tête - tube
var boom_push := 0.0           # dernière correction appliquée (m), pour les tests
const WRIST_UP := 0.04                                 # poignet au-dessus de l'axe du tube (paume sur le tube)
const SOLE_GAP := 0.004                                # semelle posée sur le pad (m)
const SOLE_SNAP := 0.05                                # écart pied/pad rattrapé (au-delà : pied levé)
const Tuning := preload("res://scripts/core/tuning.gd")  # décalages réglés en jeu (mode réglage)

var _sk: Skeleton3D
var _rest: Array[Transform3D] = []
var _rest_local: Array[Transform3D] = []
var _par: PackedInt32Array
var _idx := {}
var _names: PackedStringArray
var _child: PackedInt32Array      # premier enfant de chaque os (-1 si aucun)
var _m_thigh := 0.386
var _m_shin := 0.386
var _m_uarm := 0.267
var _m_farm := 0.244
var _m_torso := 0.41
var _hook_rest := HOOK_REST
var _mlines: Array[MeshInstance3D] = []
var _g: Array[Transform3D] = []
var _ready_m := false
## écart entre la prise visée et le poignet (m), et entre la cheville visée et la cheville
var reach_error := 0.0
var _reach_fix: Array[float] = [0.0, 0.0]   # portée manquante apprise, par main (m)
var foot_error := 0.0


func _init() -> void:
	super._init()
	name = "MeshyRider"
	# on garde les calculs du Rider mais pas ses maillages
	for c in _body.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false
	if _hair_mi:
		_hair_mi.visible = false
	set_process(false)
	var sc: Node3D = (load(SCENE) as PackedScene).instantiate()
	add_child(sc)
	_sk = sc.find_children("*", "Skeleton3D", true, false)[0]
	_detail_materials(sc)
	if GLOVES_ON:
		_build_gloves(sc)
	_look_root = sc
	RiderLook.apply(sc, RiderLook.player_look(), _skin_shader)
	# joueur : suit CUSTOM > RIDER en direct (remi 14 déc. : gilet décoché mais toujours là en
	# jeu, le perso était construit avant le changement). Les IA ont leur look (set_look).
	if ResourceLoader.exists("res://scripts/core/custom.gd"):
		load("res://scripts/core/custom.gd").bus().changed.connect(_on_custom_changed)
	for i in _sk.get_bone_count():
		_idx[_sk.get_bone_name(i)] = i
		_names.append(_sk.get_bone_name(i))
		_par.append(_sk.get_bone_parent(i))
		_rest.append(_sk.get_bone_global_rest(i))
		_rest_local.append(_sk.get_bone_rest(i))
	_g.resize(_rest.size())
	_child.resize(_rest.size())
	_child.fill(-1)
	for i in _par.size():
		if _par[i] >= 0 and _child[_par[i]] < 0:
			_child[_par[i]] = i
	_m_thigh = _rp("LeftUpLeg").distance_to(_rp("LeftLeg"))
	_m_shin = _rp("LeftLeg").distance_to(_rp("LeftFoot"))
	_m_uarm = _rp("LeftArm").distance_to(_rp("LeftForeArm"))
	_m_farm = _rp("LeftForeArm").distance_to(_rp("LeftHand"))
	_m_torso = (_rp("LeftArm").y + _rp("RightArm").y) * 0.5 - _rp("Hips").y
	# harnais : fixé sur le bassin, réduit autour du centre du bassin
	var ba := BoneAttachment3D.new()
	ba.bone_name = "Hips"
	_sk.add_child(ba)
	var hn: Node3D = (load(HARNESS) as PackedScene).instantiate()
	ba.add_child(hn)
	var shrink := Transform3D(Basis.from_scale(HARNESS_SCALE), HARNESS_CENTER - HARNESS_SCALE * HARNESS_CENTER + HARNESS_SHIFT)
	_harness = hn
	_harness_shrink = shrink
	_apply_gear()
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.13, 0.13, 0.14)
	lm.roughness = 0.5
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0075
	cm.bottom_radius = 0.0075
	cm.height = 1.0
	cm.radial_segments = 8
	cm.rings = 1
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = lm
		mi.visible = false
		add_child(mi)
		_mlines.append(mi)
	_ready_m = true
	_drive()


## Gants de windsurf (remi 18 déc. : mains « effrayantes ») : copie des triangles de la main du
## corps (|x| > GLOVE_X au repos), poussés de 3,2 mm le long des normales, mêmes os et mêmes
## poids, matériau néoprène noir. Désactivable avec GLOVES_ON.
func _build_gloves(sc: Node) -> void:
	for n in sc.find_children("Body", "MeshInstance3D", true, false):
		var body := n as MeshInstance3D
		var ar := body.mesh.surface_get_arrays(0)
		var pv: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var nv: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = ar[Mesh.ARRAY_BONES]
		var wts: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
		var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
		@warning_ignore("integer_division")
		var per := bones.size() / maxi(pv.size(), 1)
		var remap := {}
		var gp := PackedVector3Array()
		var gn := PackedVector3Array()
		var gu := PackedVector2Array()
		var gb := PackedInt32Array()
		var gw := PackedFloat32Array()
		var gi := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			if absf(pv[ix[t]].x) < GLOVE_X or absf(pv[ix[t + 1]].x) < GLOVE_X or absf(pv[ix[t + 2]].x) < GLOVE_X:
				continue
			for k in 3:
				var v := ix[t + k]
				if not remap.has(v):
					remap[v] = gp.size()
					gp.append(pv[v] + nv[v] * GLOVE_T)
					gn.append(nv[v])
					gu.append(uv[v])
					for q in per:
						gb.append(bones[v * per + q])
						gw.append(wts[v * per + q])
				gi.append(remap[v])
		if gi.is_empty():
			continue
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = gp
		out[Mesh.ARRAY_NORMAL] = gn
		out[Mesh.ARRAY_TEX_UV] = gu
		out[Mesh.ARRAY_BONES] = gb
		out[Mesh.ARRAY_WEIGHTS] = gw
		out[Mesh.ARRAY_INDEX] = gi
		var am := ArrayMesh.new()
		var fl := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, fl)
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.07, 0.07, 0.08)
		gm.roughness = 0.62
		gm.metallic_specular = 0.35
		am.surface_set_material(0, gm)
		var mi := MeshInstance3D.new()
		mi.name = "Gloves"
		mi.mesh = am
		mi.skin = body.skin
		body.get_parent().add_child(mi)
		mi.skeleton = mi.get_path_to(_sk) if _sk != null else body.skeleton
		mi.extra_cull_margin = 2.0


var _look_root: Node = null
var _harness: Node3D = null
var _harness_shrink := Transform3D.IDENTITY
## Casque, harnais, gilet replacés en mode réglage (Tuning.gear) ; le crochet suit le harnais.
func _apply_gear() -> void:
	if _harness != null:
		var t := Tuning.gear_xform("harness", HARNESS_CENTER + HARNESS_SHIFT)
		var fit := RiderLook.RiderBuild.harness_fit(_look_cur if not _look_cur.is_empty() else RiderLook.player_look())
		t = t * Transform3D(Basis.from_scale(fit), HARNESS_CENTER - fit * HARNESS_CENTER)   # carrure
		_harness.transform = _rest[_idx["Hips"]].affine_inverse() * t * _harness_shrink
		_hook_rest = t * _harness_shrink * HOOK_REST
	RiderLook.apply_gear_tune(_look_root)


## Apparence (tête, couleurs, casque, gilet) : joueur = Custom, IA = tirée au hasard.
func _on_custom_changed(sec: String) -> void:
	if sec == RiderLook.SECTION and _look_cur.is_empty() and is_instance_valid(_look_root):
		RiderLook.apply(_look_root, _worn(RiderLook.player_look()), _skin_shader)
		_apply_gear()


var _gear_shown := ""
var _look_cur := {}
func set_look(look: Dictionary) -> void:
	_look_cur = look
	if _look_root:
		RiderLook.apply(_look_root, _worn(look), _skin_shader)
		_apply_gear()


## Course de foil (remi 1er janv. 2027) : casque pour tout le monde, prêté à ceux qui n'en portent pas.
var _race_helmet := false
func set_race_helmet(on: bool) -> void:
	if on == _race_helmet:
		return
	_race_helmet = on
	var lk := _look_cur if not _look_cur.is_empty() else RiderLook.player_look()
	if _look_root and not bool(lk.get("helmet", false)):
		RiderLook.apply(_look_root, _worn(lk), _skin_shader)
		_apply_gear()


func _worn(lk: Dictionary) -> Dictionary:
	if not _race_helmet or bool(lk.get("helmet", false)):
		return lk
	var o := lk.duplicate()
	o.helmet = true
	return o


## Matériau du perso : mêmes textures Meshy + grain, pores et humidité ajoutés en jeu.
static var _skin_shader: Shader
## Mouillé (16 déc.) : 1 juste après une chute, sèche vers 0 en WET_DRY secondes (uniform
## wet_x de rider_skin.gdshader, sur tous les matériaux de ce perso). Joueur et IA.
const WET_DRY := 110.0
var _wet := 0.0
var _wet_set := -1.0
var _mats: Array[ShaderMaterial] = []
func set_wet(w: float) -> void:
	_wet = maxf(_wet, clampf(w, 0.0, 1.0))

func _wet_tick(dt: float) -> void:
	if _wet > 0.0 and dt > 0.0:
		_wet = maxf(_wet - dt / WET_DRY, 0.0)
	if absf(_wet - _wet_set) > 0.01 or (_wet == 0.0 and _wet_set != 0.0):
		_wet_set = _wet
		for m in _mats:
			m.set_shader_parameter("wet_x", _wet)
		var co := find_child("RiderCollar", true, false) as MeshInstance3D   # col de la combi
		if co != null:
			(co.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter("wet_x", _wet)
		var hm := find_child("ProcHands", true, false) as MeshInstance3D   # mains procédurales
		if hm != null and hm.material_override is ShaderMaterial:
			(hm.material_override as ShaderMaterial).set_shader_parameter("wet_x", _wet)

func _detail_materials(sc: Node) -> void:
	if _skin_shader == null:
		_skin_shader = load("res://shaders/rider_skin.gdshader")
	_mats.clear()
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm == null or sm.albedo_texture == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = _skin_shader
			m.set_shader_parameter("albedo_tex", sm.albedo_texture)
			if sm.roughness_texture:
				m.set_shader_parameter("orm_tex", sm.roughness_texture)
			if sm.normal_texture:
				m.set_shader_parameter("normal_tex", sm.normal_texture)
			mi.set_surface_override_material(i, m)
			_mats.append(m)


var _pump := 0.0
var _cruise := 0.0   # navigation normale (pas de manœuvre) : pose bras tendus à basse vitesse
# lissage de la pose (ressorts amortis critiques, indépendants du framerate)
const SM_PARAM := 2.6      # assis/debout, accroupi, couché : transitions douces
const SM_PELVIS := 4.0    # bassin (12 déc. : 7 -> 5,5, remi trouvait le buste tremblotant)
const SM_TORSO := 3.5      # buste (12 déc. : 6 -> 4,5 ; le pompage est ajouté après le ressort, il reste sec)
var _sm := {}
var _iso_y := 0.0        # amorti_a : décalage vertical (monde) du gréement filtré, le corps le suit (jambes)
var _shake_y := 0.0      # secousse verticale de la planche, absorbée par les jambes
var hide_head := false:
	set(v):
		if v == hide_head:
			return
		hide_head = v
		# tout de suite, sans attendre la prochaine pose : en pause (F4) la tête restait absente
		# des autres vues après un passage par le POV
		if _sk != null and _idx.has("Head"):
			_scale_head()
			_sk.process_mode = Node.PROCESS_MODE_ALWAYS
var flail := 0.0          # chute en vol (0..1) : bras en moulinets, jambes qui battent
var _flail_k := 0.0
var _ep_s: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # pôles des coudes lissés
var _kn_s: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _kn_ok: Array[bool] = [false, false]
var _kp_s: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # pôles des genoux lissés (16 déc. : le genou se retournait d'un coup au waterstart)
var _flail_t := 0.0   # vue POV : tête masquée (échelle quasi nulle)
var _sm_us := 0
var _sm_dt := 0.0
var _sus_y := 0.0            # décalage vertical du bassin (m), ressort amorti
var _sus_yv := 0.0
var _sus_x := 0.0            # décalage latéral du bassin (m)
var _sus_xv := 0.0
var _sus_gp := Vector3.ZERO
var _sus_v := Vector3.ZERO
var _sus_ay := 0.0
var _sus_ax := 0.0
var _sus_init := false
var _life := 0.0         # intensité des micro-mouvements du corps (0 = figé), donnée par windsurfer
var _sm_pel := Vector3.ZERO
var _sm_pel_v := Vector3.ZERO
var _sm_tup := Vector3.UP
var _sm_tup_v := Vector3.ZERO
var _lean_side := 0.0
# fondu de pose (16 déc.) : au passage planche <-> chute/eau, la pose précédente se fond dans
# la nouvelle au lieu de sauter (le corps sautait de 1,8 m à l'entrée du waterstart)
const XF_DUR := 0.45
var _xf_from: Array[Transform3D] = []
var _xf_t := 0.0
var _xf_board := true
var _xf_skip := true
var _lean_s := Vector3.ZERO     # _lean_fix lissé, vitesse bornée (le buste partait d'un coup)
var _lean_fix := Vector3.ZERO   # décalage du haut du buste appris (bras trop pliés / trop tendus), repère coque
var _sm_init := false

static func _spring_f(x: float, v: float, target: float, w: float, dt: float) -> Vector2:
	var f := 1.0 + 2.0 * dt * w
	var hoo := dt * w * w
	var det := 1.0 / (f + dt * hoo)
	return Vector2((f * x + dt * v + dt * hoo * target) * det, (v + hoo * (target - x)) * det)

func _spring_v(x: Vector3, v: Vector3, target: Vector3, w: float, dt: float) -> Array:
	var f := 1.0 + 2.0 * dt * w
	var hoo := dt * w * w
	var det := 1.0 / (f + dt * hoo)
	return [(x * f + v * dt + target * (dt * hoo)) * det, (v + (target - x) * hoo) * det]

func _smooth_param(p: Dictionary, key: String, w: float) -> void:
	if not p.has(key):
		return
	var t := float(p[key])
	if not _sm.has(key) or _sm_dt <= 0.0:
		if not _sm.has(key):
			_sm[key] = Vector2(t, 0.0)
		p[key] = _sm[key].x
		return
	var st: Vector2 = _sm[key]
	st = _spring_f(st.x, st.y, t, w, _sm_dt)
	_sm[key] = st
	p[key] = st.x

## tangente du tube sous chaque main (0 avant, 1 arrière), repère du perso ; ZERO = inconnue
var _tan: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## tracé du vrai tube sous chaque main (points de la tête vers l'arrière, repère du perso)
var _tube_pts: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]


## Point du tube que la main k tiendra : la prise voulue, sinon le point à portée le plus proche
## d'elle, sinon (rien à portée) le point du tube le plus proche de l'épaule.
func _tube_reach(k: int, want: Vector3, sh: Vector3, reach: float, fallback: Vector3) -> Vector3:
	var ta := _tube_at(k, want)
	if ta.is_empty():
		return fallback
	if (ta[0] as Vector3).distance_to(sh) <= reach:
		return ta[0]
	var sl := _tube_slide(k, ta[0], sh, reach, Vector3.ZERO)
	return _slide_cap(k, ta[0], sl[0] if not sl.is_empty() else _tube_at(k, sh)[0])


## remi 1er janv. 2027 : « les mains se baladent trop sur le wishbone ». Une main ne glisse plus que de
## SLIDE_MAX autour de sa prise (avant : jusqu'à 35 cm, elle passait sur les attaches du bout de
## harnais) ; au-delà c'est le corps qui vient vers le wishbone, et la main ne quitte pas sa place.
## Pas pendant les manœuvres (virement, jibe, waterstart) ni en wing : elles sont réglées avec des mains
## qui glissent, le virement collait le corps au mât sans cela.
const SLIDE_MAX := 0.025
func _slide_cap(k: int, want: Vector3, slid: Vector3) -> Vector3:
	var d := want.distance_to(slid)
	var lim := lerpf(SLIDE_MAX, 1.0, smoothstep(0.0, 0.3, maxf(_hand_w, maxf(_tack_w, _tack_out))))
	if d <= lim:
		return slid
	var ta := _tube_at(k, want.lerp(slid, lim / d))
	return ta[0] if not ta.is_empty() else want.lerp(slid, lim / d)


## Point de l'axe du tube le plus proche de p sous la main k et tangente : [centre, tangente],
## ou [] si le tracé n'est pas connu (on retombe alors sur la tangente + courbure).
## Prise hors de portée : point du tube (décalé de off) le plus proche de la prise voulue qui
## reste à portée de l'épaule sh. La main glisse le long du wishbone au lieu de lâcher.
## Rend [centre, tangente] ou [] si aucun point du tube n'est à portée.
func _tube_slide(k: int, want: Vector3, sh: Vector3, reach: float, off: Vector3) -> Array:
	var pts := _tube_pts[k]
	var n := pts.size()
	if n < 2:
		return []
	const SUB := 10
	var best := INF
	var bj := -1
	var bt := 0.0
	for j in n - 1:
		var ab := pts[j + 1] - pts[j]
		if ab.length_squared() < 1e-10:
			continue
		for q in SUB + 1:
			var t := float(q) / float(SUB)
			var c := pts[j] + ab * t + off
			if c.distance_to(sh) <= reach:
				var d := c.distance_squared_to(want)
				if d < best:
					best = d
					bj = j
					bt = t
	if bj < 0:
		return []
	# affinage : entre le meilleur échantillon à portée et son voisin plus proche de la prise
	# voulue (hors de portée), jusqu'à la limite exacte (pas de marches d'escalier)
	var a0 := pts[bj]
	var ab0 := pts[bj + 1] - pts[bj]
	var stp := 1.0 / float(SUB)
	var best_c := a0 + ab0 * bt + off
	for sgn in [-1.0, 1.0]:
		var t2 := clampf(bt + sgn * stp, 0.0, 1.0)
		var c2: Vector3 = a0 + ab0 * t2 + off
		if c2.distance_squared_to(want) < best and c2.distance_to(sh) > reach:
			var lo := bt
			var hi := t2
			for _i in 7:
				var mid := (lo + hi) * 0.5
				if (a0 + ab0 * mid + off).distance_to(sh) <= reach:
					lo = mid
				else:
					hi = mid
			var c3: Vector3 = a0 + ab0 * lo + off
			if c3.distance_squared_to(want) < best_c.distance_squared_to(want):
				best_c = c3
	return [best_c, ab0.normalized()]


func _tube_at(k: int, p: Vector3) -> Array:
	var pts := _tube_pts[k]
	var n := pts.size()
	if n < 2:
		return []
	var best := INF
	var bc := Vector3.ZERO
	var bt := Vector3.ZERO
	for j in n - 1:
		var ab := pts[j + 1] - pts[j]
		var l2 := ab.length_squared()
		if l2 < 1e-10:
			continue
		var t := (p - pts[j]).dot(ab) / l2
		t = clampf(t, -1.0 if j == 0 else 0.0, 2.0 if j == n - 2 else 1.0)
		var c := pts[j] + ab * t
		var d := p.distance_squared_to(c)
		if d < best:
			best = d
			bc = c
			bt = ab
	if bt == Vector3.ZERO:
		return []
	return [bc, bt.normalized()]


var _crv: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # courbure du tube (1/m) : chaque doigt suit le cintre
## avant-bras lissé de chaque main : seule entrée de l'orientation de la paume. Constant pendant
## tout le calcul d'une image, sinon poignet, coude et bassin se renvoient l'écart et la main tremble.
var _fa_lp: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Rotation de la paume autour du tube (rad) : cible calculée à chaque appel de _grip_wrist,
## valeur appliquée lissée UNE fois par image (mains stables, 23 déc. : la main avant se retournait).
var _gr_ang: Array[float] = [0.0, 0.0]
var _gr_tgt: Array[float] = [0.0, 0.0]
var _tn_g: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # axe du tube vu par _grip_wrist
var _gr_init: Array[bool] = [false, false]
## côté « loin du rider » : ne change qu'après un vrai passage du buste de l'autre côté (0,35 s)
var _away_new: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _away_t: Array[float] = [0.0, 0.0]
## sens de la prise (0 ou PI autour de la normale de paume), tourne en ~0,5 s au lieu de basculer
var _sg_a: Array[float] = [0.0, 0.0]
var _sg_t: Array[float] = [0.0, 0.0]
func _fa_k(k: int, fa: Vector3) -> Vector3:
	return _fa_lp[k] if _fa_lp[k] != Vector3.ZERO else fa


## même lissage pour la position du buste vue de la prise, et côté opposé au rider mémorisé
var _ch_lp: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _away: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
func _ch_k(k: int, ch: Vector3) -> Vector3:
	return _ch_lp[k] if _ch_lp[k] != Vector3.ZERO else ch


func _tube_k(k: int, chord: Vector3) -> Vector3:
	var t: Vector3 = _tan[k]
	if t.length_squared() > 0.5:
		return t.normalized()
	return chord.normalized() if chord.length_squared() > 1e-6 else Vector3.ZERO


## Corps dans la courbe du jibe (mêmes clés que F4 > CORPS), remplace la posture de navigation.
const CARVE_POSE := {"arm_ext": 0.88, "leg_ext": 0.84, "hip_out": 0.05, "hip_back": 0.35,
	"torso_lean": 4.0, "seat_torso": 0.0, "seat_aft": 0.0, "seat_reach": 1.0, "body_line": 0.3}
const CARVE_ARM_MAX := 0.96     # bras le plus tendu dans la courbe avant que le corps suive la voile
const CARVE_LEG_MAX := 0.92     # jambe la plus tendue dans la courbe (1 = droite) : genou vers 135°
const PLANE_ARM := 0.975          # planing : extension visée du bras le plus plié (1 = tendu)
const PLANE_ARM_MAX := 0.32      # m : recul maxi
const PLANE_ARM_RATE := 8.0      # 1/s : douceur
var _arm_push := Vector3.ZERO
const LAY_LEG := 0.14           # racing, voile couchée : jambes encore plus fléchies (part de leur longueur)


## Virement : tour du mât donné par windsurfer (« tack » : from = bord de départ, k = phase 0..1,
## foot / top = deux points de l'axe du mât, repère de la planche). Le corps suit un arc par l'avant
## du mât et le regarde tout du long : flanc au vent, puis dos à l'étrave, puis l'autre flanc.
var _tack := {}
var _tack_on := false
var _tack_w := 0.0            # 0 = navigation, 1 = tour du mât
var _tack_side := 0.0
var _tack_out := 0.0          # 1 pendant le tour, puis retombe : sortie de virement en douceur
const TACK_OUT_RATE := 1.4    # 1/s
const TACK_SPEED := 1.6       # m/s : vitesse maxi du bassin pendant le tour et à sa sortie

## Angle parcouru autour du mât (0 = bord de départ, PI/2 = devant le mât, PI = nouveau bord).
static func tack_angle(k: float) -> float:
	return PI * smoothstep(0.08, 0.92, k)

## Part du tour du mât dans la pose, selon la phase.
static func tack_weight(k: float) -> float:
	return smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.8, 1.0, k))

## Jibe : le même demi-tour, mais par l'arrière du mât et face à l'étrave (« tack » avec jibe = true,
## k = avancement du passage de la voile). Le corps tourne pendant que les pieds changent, avant que
## la voile ne tire sur le nouveau bord.
const JIBE_AFT := 0.0            # au milieu du passage, le bassin avance d'autant vers le mât (m)
const JIBE_R := 0.25              # écart latéral du bassin au début et à la fin du demi-tour (m)
const JIBE_LEAN := -0.10            # buste penché vers le mât pendant le demi-tour (pente)
const JIBE_D := 0.46              # distance du bassin derrière le mât pendant le demi-tour (m)
const JIBE_LEG := 0.97            # extension des jambes pendant le changement de pieds (genoux fléchis)

const JIBE_ARM := 0.93            # bras presque tendus : part de leur longueur entre épaules et prises
const JIBE_HANG_MAX := 0.50       # rad : corps penché au plus à l'opposé du gréement, pendu aux prises
var _rig_lines := PackedVector3Array()   # jibe : segments du mât et du wishbone (repère de la planche)
const JIBE_CLEAR_HEAD := 0.32     # m : distance mini de la tête au mât et au wishbone pendant un jibe
const JIBE_CLEAR_BODY := 0.27     # m : distance mini du buste
var _jb_free := Vector3.BACK      # côté libre du corps pendant le passage (horizontal, repère de la planche)
var _jb_hang := 0.0               # 0..1 : corps pendu aux prises (passage de la voile, puis fondu)
const JIBE_FLIP_SPEED := 4.5      # m/s : vitesse maxi du bassin pendant le passage de la voile (planant, racing)
const JIBE_SPEED := 2.6           # m/s : vitesse maxi du bassin pendant un jibe
var _jb_soft := 0.0

## Caméra POV : 0..1 pendant le passage de la voile d'un jibe (le rider fait face au gréement)
func pov_jibe_weight() -> float:
	return _jb_hang
const JIBE_SMOOTH := 0.045         # s : temps de réponse du bassin pendant un jibe
var _jb_vel := Vector3.ZERO
var _jb_slow := false             # jibe lent (validé par remi le 26 déc. : son bassin garde l'ancien suivi)
const JIBE_CLEAR_FAST := 0.02     # m : marge en plus en jibe planant et racing (le suivi amorti a un peu de retard)
var _jb_pel := Vector3.ZERO
var _jb_pel_ok := false

static func jibe_angle(k: float) -> float:
	# face au gréement pendant tout le passage : un quart de tour au début, l'autre à la fin. En un seul
	# demi-tour régulier il se tenait de profil, mains devant lui : le bras du fond n'atteignait rien
	return 0.5 * PI * (smoothstep(0.0, 0.26, k) + smoothstep(0.64, 0.97, k))

static func jibe_weight(k: float) -> float:
	return smoothstep(0.0, 0.16, k) * (1.0 - smoothstep(0.76, 1.0, k))

## Waterstart (remi 26 déc. : refait de zéro, dans le style des jibes). Le rider pend à ses deux prises,
## bras tendus, jamais collé au wishbone : c'est la voile qui le sort de l'eau. Quatre temps, donnés
## par la phase k (0 = dans l'eau, 1 = debout) :
##   1) dans l'eau : épaules sous le wishbone, talon arrière posé sur la planche, jambe avant dans l'eau
##   2) il ramène la planche sous lui : le genou arrière se plie, le bassin vient contre le rail
##   3) la voile le soulève : le pied avant monte sur le pont, les jambes poussent
##   4) il se redresse au vent, en appui sur ses deux pieds, et part
const WS_ARM := 0.92             # bras tendus : part de leur longueur entre épaules et prises
const WS_LEG := [0.84, 0.60, 0.74, 0.90]      # jambe arrière : part de sa longueur aux quatre temps
const WS_LEAN := [-10.0, 34.0, 22.0, 32.0]    # ° : buste couché au vent (le premier s'ajoute au curseur F4 « Buste couché au vent »)
const WS_FWD := [0.0, 10.0, 16.0, -12.0]       # ° : buste penché vers le nez (il se ramasse avant de sortir)
const WS_TURN := [38.0, 32.0, 20.0, 8.0]      # ° : corps tourné vers le nez (0 = face à la voile)
const WS_HANDS := [Vector3(0.36, 0.93, -0.04), Vector3(0.40, 0.90, -0.10), Vector3(0.55, 0.80, -0.20), Vector3(0.72, 0.48, -0.48)]   # des épaules vers les mains (x = sous le vent)
const WS_CLEAR_HEAD := 0.36      # m : distance mini de la tête au tube du wishbone
const WS_CLEAR_BODY := 0.34      # m : idem pour les épaules
const WS_SPRING := 7.0           # raideur du ressort qui porte le corps
const WS_RATE_OUT := 0.6
const WS_HANG := Vector3(-0.14, -0.66, -0.30)   # cheville de la jambe dans l'eau, depuis le bassin (x = au vent)
const WS_KICK := 0.07            # m : battement de la jambe dans l'eau
const WS_STEP_LIFT := 0.20       # m : le pied passe au-dessus du rail pour monter sur le pont
var _ws_w := 0.0                 # 0 = navigation, 1 = waterstart
var _ws_ph := 0.0                # phase gardée pendant le fondu de sortie
var _ws_foot := 0.0              # 0 = pied avant dans l'eau, 1 = posé sur le pont
var _ws_ok := false
var _ws_pel := Vector3.ZERO
var _ws_pel_v := Vector3.ZERO
var _ws_tup := Vector3.UP
var _ws_tup_v := Vector3.ZERO
var _ws_t := 0.0
var _ws_push := 0.0              # m : écart au wishbone en cours
var _ws_ad := Vector3.UP         # des épaules vers les mains
var _ws_fix := 0.12              # m : portée des bras en plus, apprise (poignet sous le tube, épaules hautes)

static func _ws4(a: Array, pull: float, rise: float, up: float) -> float:
	return lerpf(lerpf(lerpf(float(a[0]), float(a[1]), pull), float(a[2]), rise), float(a[3]), up)

## Pose du waterstart : [bassin, axe du buste, axe gauche du corps] (repère de la planche).
## Chaîne prises - épaules - bassin - cheville arrière : les bras gardent leur longueur (mains sur le
## tube, corps à distance), le buste la sienne, et la jambe arrière suit sa flexion voulue.
func _ws_pose(s: float, ank: Array[Vector3], wt: Array[Vector3], legs: float, arm: float) -> Array:
	var k := _ws_ph
	var pull := smoothstep(0.02, 0.46, k)
	var rise := smoothstep(0.34, 0.88, k)
	var up := smoothstep(0.72, 1.0, k)
	var wm := (wt[0] + wt[1]) * 0.5
	var hh := (wt[0] - wt[1]).length() * 0.5
	var ext := clampf(WS_ARM + float(_kfd.get("arm_ext", 0.0)), 0.6, 0.985)
	var r := sqrt(maxf(pow(arm * ext, 2.0) - pow(maxf(hh - M_SHOULDER_HALF, 0.0), 2.0), 0.04))
	# pendu sous le tube, le poignet est sous la prise et l'épaule au-dessus de la ligne calculée : l'écart
	# est mesuré sur le squelette de l'image d'avant et rendu après le ressort (sinon les bras restent
	# pliés de moitié ; rendu avant le ressort, son retard faisait osciller les bras)
	if _sm_dt > 0.0 and _g.size() > 0 and _ws_w > 0.5:
		# le bras le plus tendu fait foi : à la moyenne, l'autre restait à bout de course, main à 5 cm du tube
		var e_now := maxf(_g[_idx["LeftArm"]].origin.distance_to(_g[_idx["LeftHand"]].origin), _g[_idx["RightArm"]].origin.distance_to(_g[_idx["RightHand"]].origin))
		_ws_fix = clampf(_ws_fix + (arm * ext - e_now) * (1.0 - exp(-12.0 * _sm_dt)), -0.05, 0.25)
	var ad := (WS_HANDS[0] as Vector3).lerp(WS_HANDS[1], pull).lerp(WS_HANDS[2], rise).lerp(WS_HANDS[3], up)
	ad = Vector3(-s * ad.x, ad.y, ad.z).normalized()
	var lean_a := [float(_bp.get("ws_lean", 62.0)) + float(WS_LEAN[0]), WS_LEAN[1], WS_LEAN[2], WS_LEAN[3]]
	var lean := deg_to_rad(_ws4(lean_a, pull, rise, up) + float(_kfd.get("torso_lean", 0.0)))
	var fwd := deg_to_rad(_ws4(WS_FWD, pull, rise, up)) + _kf_fwd
	var t0 := Vector3(s * sin(lean), cos(lean), -sin(fwd)).normalized()
	var sh := wm - ad * r
	var pel := sh - t0 * TORSO_LEN
	# curseurs F4 du waterstart : écarts par rapport à la pose de base, dans l'eau surtout
	var wet := 1.0 - rise
	pel += Vector3(s * ((float(_bp.get("ws_out", 0.75)) - 0.75) * wet + float(_kfd.get("hip_out", 0.0))), -(float(_bp.get("ws_depth", 0.45)) - 0.45) * wet, float(_kfd.get("hip_back", 0.0)) * 0.5)
	var l_back := legs * clampf(_ws4(WS_LEG, pull, rise, up) + float(_kfd.get("leg_ext", 0.0)), 0.45, 0.985)
	var hip_y := Vector3(0.0, HIP_JOINT.y, 0.0)
	for _i in 8:
		# jambe arrière : la hanche à la distance voulue du talon posé sur la planche
		var db := pel + hip_y - ank[1]
		var lb := db.length()
		if lb > 1e-4:
			pel += db / lb * (clampf(lb, l_back - 0.03, l_back + 0.03) - lb)
		# jambe avant, une fois le pied posé : ni écrasée ni étirée
		var w_f := smoothstep(0.35, 1.0, _ws_foot)
		if w_f > 0.0:
			var df := pel + hip_y - ank[0]
			var lf := df.length()
			if lf > 1e-4:
				pel += df / lf * (clampf(lf, legs * 0.46, legs * 0.97) - lf) * w_f
		# buste puis bras à leur longueur : les mains ne lâchent jamais, le corps ne se colle jamais
		sh = pel + (sh - pel).normalized() * TORSO_LEN
		sh = wm + (sh - wm).normalized() * r
		pel = sh + (pel - sh).normalized() * TORSO_LEN
	var tup := (sh - pel).normalized()
	_ws_ad = (wm - sh).normalized()
	var turn := deg_to_rad(_ws4(WS_TURN, pull, rise, up))
	var face := Vector3(-s * cos(turn), 0.0, -sin(turn))
	return [pel, tup, Vector3.UP.cross(face).normalized()]

func _turn_jibe() -> bool:
	return bool(_tack.get("jibe", false))

func _turn_angle() -> float:
	return jibe_angle(float(_tack["k"])) if _turn_jibe() else tack_angle(float(_tack["k"]))

## Axe gauche du corps pour l'angle a : face au mât au virement, face à l'étrave au jibe.
func _tack_left(a: float) -> Vector3:
	return Vector3((-1.0 if _turn_jibe() else 1.0) * sin(a), 0.0, float(_tack["from"]) * cos(a))

func _tack_mast(y: float) -> Vector3:
	var f: Vector3 = _tack["foot"]
	var t: Vector3 = _tack["top"]
	return f.lerp(t, (y - f.y) / maxf(t.y - f.y, 0.1))

func _tack_step(s: float) -> void:
	var w_t := 0.0
	if _fall_kind != "" or _tack.is_empty():
		_tack_w = 0.0
	else:
		if _tack_on:
			w_t = jibe_weight(float(_tack["k"])) if _turn_jibe() else tack_weight(float(_tack["k"]))
		_tack_w = move_toward(_tack_w, w_t, TACK_RATE * _sm_dt)
	var hang_on := _fall_kind == "" and not _tack.is_empty() and _tack_on and _turn_jibe()
	_jb_hang = move_toward(_jb_hang, 1.0 if hang_on else 0.0, (3.0 if hang_on else 2.2) * _sm_dt) if _fall_kind == "" else 0.0
	_tack_out = 1.0 if _tack_w > 0.0 else (move_toward(_tack_out, 0.0, TACK_OUT_RATE * _sm_dt) if _fall_kind == "" else 0.0)
	# changement de bord en plein tour : la main avant devient la main arrière (pieds pareil), mais
	# c'est le même membre ; les valeurs lissées suivent le membre et non le rang
	if _tack_w > 0.0 and _tack_side != 0.0 and s != _tack_side:
		for a: Array in [_away, _kp_s, _ep_s, _kn_s, _fa_lp, _ch_lp, _gr_ang, _reach_fix, _off_w, _open_w, _pn_prev, _wr_prev, _wg_prev]:
			a.reverse()
	elif _wb_w > 0.0 and _wb_side != 0.0 and s != _wb_side:
		for a: Array in [_away, _kp_s, _ep_s, _kn_s, _fa_lp, _ch_lp, _gr_ang, _reach_fix, _off_w, _pn_prev, _wr_prev, _wg_prev]:
			a.reverse()
	_wb_side = s
	_tack_side = s


func update_pose(p: Dictionary) -> void:
	_sheet_pose = float(p.get("sheet_pose", _sheet_pose))
	_man = String(p.get("man", ""))
	_man_k = float(p.get("man_k", 0.0))
	var tk: Dictionary = p.get("tack", {})
	_tack_on = not tk.is_empty()
	if _tack_on:
		_tack = tk   # gardé ensuite : le fondu de sortie s'en sert encore
	_plane = clampf(float(p.get("plane", 1.0)), 0.0, 1.0)
	_foil_t = clampf(float(p.get("foil", 0.0)), 0.0, 1.0)
	_stand_t = clampf(float(p.get("stand", 0.0)), 0.0, 1.0)
	_carve = clampf(float(p.get("carve", 0.0)), 0.0, 1.0) if _man == "jibe" else 0.0
	_rig_lines = p.get("rig_lines", PackedVector3Array())
	_lay = clampf(float(p.get("lay", 0.0)), 0.0, 1.0) if _man == "jibe" else 0.0
	if _man == "jibe":
		_jb_slow = bool(p.get("jibe_slow", false))
	_kf = String(p.get("kf", _man))
	_kf_k = float(p.get("kf_k", _man_k))
	_pump = float(p.get("pump", 0.0))
	_shake_y = float(p.get("shake_y", 0.0))
	_iso_y = float(p.get("iso_y", 0.0))
	_life = float(p.get("life", 0.0))
	_look_turn = float(p.get("look_turn", 0.0))
	_tan[0] = p.get("front_tan", Vector3.ZERO)
	_tan[1] = p.get("back_tan", Vector3.ZERO)
	_tube_pts[0] = p.get("front_tube", PackedVector3Array())
	_tube_pts[1] = p.get("back_tube", PackedVector3Array())
	_crv[0] = p.get("front_crv", Vector3.ZERO)
	_crv[1] = p.get("back_crv", Vector3.ZERO)
	_peer = p.get("peer", Vector3.INF)
	_pel_add = p.get("pelvis_add", Vector3.ZERO)
	_lean_add = float(p.get("torso_add", 0.0))
	_bh_free = clampf(float(p.get("back_free", 0.0)), 0.0, 1.0)
	_wbd = p.get("wing_body", {})
	_wb_w = clampf(float(_wbd.get("w", 0.0)), 0.0, 1.0)
	_hand_air[0] = clampf(float(p.get("front_air", 0.0)), 0.0, 1.0)
	_hand_air[1] = clampf(float(p.get("back_air", 0.0)), 0.0, 1.0)
	_air_twist = float(p.get("air_twist", 0.0))
	_air_ctr = p.get("ctr", Vector2.ZERO)
	_land_abs = float(p.get("land_abs", 0.0))
	_air_t = clampf(float(p.get("air", 0.0)), 0.0, 1.0)
	_air_tuck = clampf(float(p.get("air_tuck", 0.0)), 0.0, 1.0)
	_air_up = p.get("air_up", Vector3.UP)
	_air_hand = clampf(float(p.get("air_hand", 0.0)), 0.0, 1.0)
	_strap_g = p.get("strap_grab", _strap_g)
	_ws_foot = clampf(float(p.get("ws_foot", 1.0)), 0.0, 1.0)
	_tune_base = bool(p.get("tune_base", true))
	_tune_w = 1 if bool(p.get("tune_wing", false)) else 0
	var now := Time.get_ticks_usec()
	_sm_dt = clampf(float(now - _sm_us) / 1e6, 0.0, 0.1) if _sm_us > 0 else 0.0
	# 1er janv. : le pas du jeu quand il est donné (celui dont la planche vient d'avancer). L'horloge
	# réelle s'en écarte de quelques ms à chaque image : vitesses et accélérations du bassin faussées,
	# le corps tremblait alors que la planche bougeait régulièrement.
	var gdt := float(p.get("dt", 0.0))
	if gdt > 0.0 and _sm_us > 0:
		_sm_dt = minf(gdt, 0.1)
	_sm_us = now
	_wet_tick(_sm_dt)
	if _fall_kind == "":
		var q := p.duplicate()
		_smooth_param(q, "hip_out", SM_PARAM)
		_smooth_param(q, "hang", SM_PARAM)
		_smooth_param(q, "crouch", SM_PARAM * (3.4 if bool(p.get("fast_crouch", false)) else 1.6))
		q["crouch"] = maxf(float(q.get("crouch", 0.0)), _land_abs)
		_smooth_param(q, "back_lean", SM_PARAM * 1.4)
		_smooth_param(q, "cruise", SM_PARAM * 1.5)
		_cruise = float(q.get("cruise", 0.0))
		_pump = float(q.get("pump", 0.0))
		super.update_pose(q)
	else:
		_cruise = 0.0
		super.update_pose(p)
	PerfLog.b()
	_drive()
	PerfLog.e("r_drive")
	_sm_dt = 0.0


func set_fall(kind: String, t: float) -> void:
	var changed := kind != _fall_kind or not is_equal_approx(t, _fall_t)
	super.set_fall(kind, t)
	if kind != "":
		# à l'eau : trempé (le séchage commence à la remontée)
		_wet = 1.0
	if changed:
		if kind != "":
			# en chute, update_pose n'est plus appelé : sans ce pas de temps, la pose sautait d'un
			# coup de la planche à la chute, et les moulinets des bras ne démarraient jamais
			var now := Time.get_ticks_usec()
			_sm_dt = clampf(float(now - _sm_us) / 1e6, 0.0, 0.1) if _sm_us > 0 else 0.0
			_sm_us = now
		_drive()
		_sm_dt = 0.0


func fall_body() -> Array:
	return [_sm_pel, _sm_tup.normalized()] if _sm_init and _sm_tup.length() > 0.5 else super.fall_body()


func head_global() -> Vector3:
	if not _ready_m:
		return super.head_global()
	var p := _g[_idx["Head"]] * Vector3(0.0, 0.1, 0.02)
	return global_transform * p if is_inside_tree() else transform * p


func _scale_head() -> void:
	_sk.set_bone_pose_scale(_idx["Head"], Vector3.ONE * (0.001 if hide_head else 1.0))


## Sommet de la tête (POV, 22 déc.) : os Head + HEAD_TOP_UP le long de l'axe haut de l'os, donc il
## suit la tête qui penche (jibe, chute, saut). 0,235 m = sommet du crâne, 0,255 = casque, ~0,27 =
## casquette (mesuré dans windsurfer_custom.glb : os Head y 1,53, crâne 1,765, casque 1,785).
const HEAD_TOP_UP := 0.275
func head_top_global() -> Vector3:
	if not _ready_m:
		return head_global() + Vector3(0.0, 0.17, 0.0)
	var g: Transform3D = _g[_idx["Head"]]
	var p := g.origin + g.basis.orthonormalized() * Vector3(0.0, HEAD_TOP_UP, 0.02)
	return global_transform * p if is_inside_tree() else transform * p


func _rp(n: String) -> Vector3:
	return _rest[_idx[n]].origin


static func _frame(y: Vector3, z: Vector3) -> Basis:
	var yy := y.normalized()
	var zz := z - yy * z.dot(yy)
	if zz.length_squared() < 1e-8:
		zz = Vector3.FORWARD - yy * yy.z
		if zz.length_squared() < 1e-8:
			zz = Vector3.RIGHT
	zz = zz.normalized()
	return Basis(yy.cross(zz), yy, zz)


static func _aim_frame(d0: Vector3, p0: Vector3, d1: Vector3, p1: Vector3) -> Basis:
	return _frame(d1, p1) * _frame(d0, p0).inverse()


static func _pole_of(root: Vector3, mid: Vector3, tip: Vector3) -> Vector3:
	var d := tip - root
	if d.length_squared() < 1e-8:
		return mid - root
	d = d.normalized()
	return mid - (root + d * (mid - root).dot(d))


## Repère d'une pièce du Rider dans le repère du rider.
func _rx(mi: MeshInstance3D) -> Transform3D:
	return _body.transform * mi.transform


## Mode réglage : repère des décalages (X vers le vent, Y haut, Z vers le nez), qui suit le
## bord du rider. _tw = poids (0 si aucun décalage), _tk = part « planing ».
## Pose de vol en windfoil (remi 1er janv. 2027) : appliquée par-dessus la pose de navigation, quel
## que soit son calcul (assis au harnais ou « corps détaché ») : jambes et bras tendus, corps gainé qui pend en
## arrière de la voile (remi : « bras tendus, corps en arrière »), calculé par _ai_hang.
const FOIL_FLEX := -15.0       # deg entre les jambes et le buste (négatif = buste plus couché que les jambes : fesses rentrées)
const FOIL_FORE := -8.0        # deg : buste vers le nez (négatif = vers l'arrière)
const FOIL_PEL_FWD := 0.16     # m : bassin en avant du milieu des pieds, au plus
const FOIL_ARM_AFT := 0.08    # m : bras arrière plus plié que l'avant (les épaules reculent derrière les mains)
const FOIL_W_RATE := 2.5       # 1/s
var _foil_t := 0.0             # pose de vol demandée par la planche, 0..1
var _foil_w := 0.0             # lissée ; coupée pendant les manœuvres et le saut
var _pel_add := Vector3.ZERO   # wingfoil : décalage du bassin (repère rider)
var _lean_add := 0.0           # wingfoil : buste penché au vent en plus (rad)
var _tune_base := true
var _wbd := {}                 # wingfoil, figures : corps posé d'abord (bassin, buste, pieds), voir wing_mode._body_first
var _wb_w := 0.0               # sa part (0 = pose de navigation tirée par les mains)
var _wb_side := 0.0
const WB_SPEED := 2.6          # m/s : vitesse maxi du bassin en entrant et en sortant de cette pose
var _wb_soft := 0.0
var _wb_pel := Vector3.ZERO
var _wb_sg: Array[float] = [0.0, 0.0]
## Main qui change de bras au virement (remi 1er janv. 2027) : _hand_air = part « en l'air » donnée par
## windsurfer.gd (0 = sur le tube), la main n'est alors plus aimantée au tube. _open_w = doigts ouverts
## (0 = serrés sur le tube, 1 = main ouverte) : ils s'ouvrent dès que la main décolle et ne se referment
## qu'une fois la paume reposée, comme une pince.
var _hand_air: Array[float] = [0.0, 0.0]
var _open_w: Array[float] = [0.0, 0.0]
const OPEN_RATE := 9.0        # 1/s : ouverture des doigts au lâcher
const CLOSE_RATE := 5.5       # 1/s : fermeture sur le tube à la reprise
const OPEN_AT := 0.25         # part en l'air à partir de laquelle les doigts s'ouvrent
## Main ouverte : flexion de chaque articulation par rapport à la précédente (rad), doigts 1-3 puis pouce 1-3.
## Doigts presque tendus, pouce écarté : la main arrive au-dessus du tube prête à pincer.
const THUMB_OUT := 0.0         # rad : pouce écarté des doigts, main ouverte (signe réglé sur les images)
const OPEN_CURL := [0.22, 0.26, 0.16, -0.18, 0.05, 0.10]
var _bh_free := 0.0            # main arrière lâchée (wing en drapeau) : elle ne tire ni ne pousse plus le corps
var _tune_w := 0               # réglages F4 suivis : 0 windsurf, 1 wingfoil (séparés, remi 15 déc.)
var _tz_w := -1
var _tw := 0.0
var _tw_base := 0.0          # pose de base (debout sur la planche)
var _man := ""               # manœuvre en cours (ws, tack, jibe), donnée par windsurfer
var _kf := ""                # keyframes suivies (ws, tack, jibe, jibe_r, jump) et phase 0..1
var _kf_k := 0.0
var _kf_fwd := 0.0           # keyframe : buste penché vers le nez (rad)
var _kf_lean := 0.0          # keyframe : buste penché au vent (rad), pour le calcul v2
var _man_k := 0.0            # phase 0..1
var _carve := 0.0            # 0..1 : courbe du jibe planant, avant le passage de la voile
var _lay := 0.0              # 0..1 : racing jibe, voile couchée : corps bas, bras tendus
var _wr_prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # poignet - prise, image d'avant
var _mw := {}                # poids lissés des étapes de manœuvre
const MW_RATE := 4.0
var _tk := 0.0
## Part « planing » de la posture (0 arrêt, 1 planing), pilotée par le bordage et lissée dans
## le temps (~1 s d'une pose à l'autre).
var _plk := 0.0
var _pn_prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # normale de paume à l'image précédente
var _sheet_pose := 0.0   # bordage (0 = choqué, 1 = bordé), donné par windsurfer
var _plk_init := false
const PLK_RATE := 1.3
var _plane := 1.0        # pieds dans les straps (0..1) : hors straps, jamais la posture de planing
var _stand_t := 0.0      # posture debout demandée (0 en jibe, en saut, au waterstart, en wing)
var _tz := true
var _tz_rev := -1
func _tune_m() -> Basis:
	return Basis(Vector3(_side, 0.0, 0.0), Vector3.UP, Vector3(0.0, 0.0, -1.0))

## Décalage réglé du point : pose de base (arrêt -> planing selon le bordage, seulement debout sur
## la planche) + poses des étapes de manœuvre en cours (waterstart, virement, jibe).
## Rotations en quaternions (mélange par slerp, bornées), jamais d'angles d'Euler mélangés.
func _tb(pt: String) -> Dictionary:
	var t := Vector3.ZERO
	var q := Quaternion.IDENTITY
	var r := Vector3.ZERO
	# tour du mât : les retouches de la pose de navigation s'effacent (réglées pour un bord, elles
	# sauteraient de l'autre côté au changement de bord)
	var bw := _tw_base * (1.0 - _tack_w) * (1.0 - _air_w)   # en saut aussi : seules les étapes SAUT comptent
	if bw > 0.0:
		var b := Tuning.blended(pt, _tk, _tune_w)
		t = b["t"] * bw
		# courbe du jibe : le recul du corps réglé pour la navigation s'efface ; les retouches des
		# étapes du jibe (plus bas) restent entières
		if _carve > 0.0 and (pt == "bassin" or pt == "buste"):
			t *= 1.0 - _carve
		r = b["r"] * bw
		q = Quaternion.IDENTITY.slerp(Tuning.blended_q(pt, _tk, _tune_w), bw)
	for st in _mw:
		var w: float = _mw[st]
		if w > 0.001:
			var e: Dictionary = Tuning.pose_of(_tune_w)[st][pt]
			t += (e["t"] as Vector3) * w
			r += (e["r"] as Vector3) * w
			q = q * Quaternion.IDENTITY.slerp(Tuning.rot_q(e["r"]), w)
	return {"t": t, "r": r, "q": q}

func _tune_t(pt: String) -> Vector3:
	if _tw <= 0.0:
		return Vector3.ZERO
	# décalage borné (un réglage extrême ne peut pas arracher un membre)
	return _tune_m() * (_tb(pt)["t"] as Vector3).limit_length(1.0)

func _tune_r(pt: String) -> Basis:
	if _tw <= 0.0:
		return Basis.IDENTITY
	var q: Quaternion = _tb(pt)["q"]
	if q.is_equal_approx(Quaternion.IDENTITY):
		return Basis.IDENTITY
	var m := _tune_m()
	return m * Basis(q) * m.inverse()

## Os affiché pour chaque point réglable (repère du rider).
const TUNE_BONES := {
	"bassin": ["Hips"], "buste": ["neck"], "tete": ["Head"],
	"main_av": ["Hand", 0], "main_ar": ["Hand", 1], "coude_av": ["ForeArm", 0], "coude_ar": ["ForeArm", 1],
	"genou_av": ["Leg", 0], "genou_ar": ["Leg", 1], "pied_av": ["Foot", 0], "pied_ar": ["Foot", 1],
	"orteils_av": ["ToeBase", 0], "orteils_ar": ["ToeBase", 1],
	"doigts_av": ["HandMiddle2", 0], "doigts_ar": ["HandMiddle2", 1],
	"pouce_av": ["HandThumb2", 0], "pouce_ar": ["HandThumb2", 1],
}

## Suspension du corps : le bassin est un petit ressort amorti accroché à la planche. L'accélération
## verticale (vagues, clapot) le fait rebondir, l'accélération latérale (virage, roulis) le balance.
func _suspension(dt: float) -> void:
	if dt <= 0.0:
		return
	var gp := global_position
	if not _sus_init:
		_sus_gp = gp
		_sus_v = Vector3.ZERO
		_sus_init = true
		return
	var vel := (gp - _sus_gp) / dt
	var acc := (vel - _sus_v) / dt
	_sus_gp = gp
	_sus_v = vel
	var kf := 1.0 - exp(-SUS_ACC * dt)
	_sus_ay += (clampf(acc.y, -45.0, 45.0) - _sus_ay) * kf
	var rx := global_transform.basis.x.normalized()
	_sus_ax += (clampf(acc.dot(rx), -35.0, 35.0) - _sus_ax) * kf
	var wy: float = TAU * SUS_FY
	var wx: float = TAU * SUS_FX
	var sub := maxi(1, int(ceil(dt / 0.008)))
	var h := dt / float(sub)
	for _i in sub:
		_sus_yv += (-wy * wy * _sus_y - 2.0 * SUS_ZY * wy * _sus_yv - _sus_ay * SUS_GY) * h
		_sus_y += _sus_yv * h
		_sus_xv += (-wx * wx * _sus_x - 2.0 * SUS_ZX * wx * _sus_xv - _sus_ax * SUS_GX) * h
		_sus_x += _sus_xv * h
	_sus_y = clampf(_sus_y, -0.14, 0.09)
	_sus_x = clampf(_sus_x, -0.10, 0.10)


## Position (repère global) du point réglable, pour le gizmo du mode réglage.
func tune_point_global(pt: String) -> Vector3:
	if not _ready_m or not TUNE_BONES.has(pt):
		return global_position
	var e: Array = TUNE_BONES[pt]
	var bn: String = e[0]
	if e.size() > 1:
		var front := "Right" if _side > 0.0 else "Left"
		var back := "Left" if _side > 0.0 else "Right"
		bn = (front if int(e[1]) == 0 else back) + bn
	if not _idx.has(bn):
		return global_position
	return global_transform * _g[_idx[bn]].origin

## Axes X, Y, Z du réglage en repère global (colonnes de la base).
func tune_axes_global() -> Basis:
	return global_transform.basis.orthonormalized() * _tune_m()

## Part « planing » de la pose courante (0 lent, 1 planing) et poids des réglages.
func tune_state() -> Vector2:
	return Vector2(_tk, 1.0 if _fall_kind == "" else 0.0)

## Phalange enroulée autour du tube (axe ax passant par c). remi 18 déc. : doigts en charnière
## autour de l'axe du tube (la main est toujours dans un plan perpendiculaire au tube), angle
## choisi pour que le bout de la phalange touche le cercle (tube + épaisseur du doigt) avec le
## moins de flexion possible : les doigts épousent le tube, plus de doigt qui reste raide.
## Doigts : par-dessus puis côté opposé (même sens que la paume) ; pouce : sens inverse, il revient
## par-dessous.
func _wrap_phalanx(xf: Transform3D, i: int, c: Vector3, ax: Vector3, dh: Vector3, pn: Vector3, thumb: bool) -> Basis:
	# mains procédurales (21 déc.) : chaque phalange se ferme jusqu'au contact du tube (premier
	# contact, sans le traverser), dans le plan de la section du tube pour les doigts : les
	# doigts épousent le tube là où il est, quelle que soit son orientation dans la main.
	var cur := xf.basis * _rest_local[_child[i]].origin
	if cur.length_squared() < 1e-10:
		return xf.basis
	var seg := 1 if _names[i].ends_with("1") else (2 if _names[i].ends_with("2") else 3)
	var k: Vector3
	if thumb and seg == 1:
		# base du pouce : tournée vers le dessous du tube, côté rider (pouce sous le wishbone)
		var rel0 := xf.origin - c
		var under := c + ax * rel0.dot(ax) + (pn * 0.8 - dh * 0.6).normalized() * (BOOM_R + 0.012) + ax * signf(ax.dot(pn.cross(dh)) * (1.0 if _names[i].begins_with("Left") else -1.0)) * THUMB_SIDE - xf.origin
		k = cur.cross(under)
		if k.length_squared() < 1e-10:
			return xf.basis
		k = k.normalized()
	elif thumb:
		# phalanges du pouce : elles s'enroulent autour du tube, dans le sens qui s'en rapproche
		k = ax
		var r0 := _dist_line(xf.origin + cur - c, ax)
		if _dist_line(xf.origin + Basis(ax, 0.1) * cur - c, ax) > r0:
			k = -ax
	else:
		# sens de flexion : vers la paume (normale pn), quel que soit le signe de l'axe du tube
		k = ax * (1.0 if ax.cross(dh).dot(pn) >= 0.0 else -1.0)
	var clr: float = BOOM_R + GRIP_CLR[3 + seg - 1 if thumb else seg - 1]
	var amax: float = GRIP_AMAX[3 + seg - 1 if thumb else seg - 1]
	var ext := 1.0 + (0.3 if seg == 3 else 0.0)
	# remi 22 déc. (main avant ouverte sur l'arrondi) : la pose de repos des doigts est déjà
	# fléchie ; main de biais, une phalange pouvait partir DANS le tube, ne plus bouger et
	# laisser le doigt tendu. On part donc doigt ouvert (extension), on passe la zone qui
	# traverse le tube s'il y en a une, puis on ferme jusqu'au premier contact. Si aucune
	# position n'est libre, on garde celle qui s'écarte le plus du tube.
	# 22 déc. 22h (remi : « les doigts !! ») : la base d'un doigt est à 3 mm du contact. Selon le
	# millimètre, l'ancienne recherche donnait doigt ouvert à fond, posé, ou refermé de l'autre
	# côté du tube (poing à travers le tube), et ça changeait d'une image à l'autre et d'un doigt
	# à l'autre. Maintenant : on mesure la distance au tube pour chaque angle, le jeu demandé est
	# ramené à ce que la zone ouverte permet (jamais « bloqué »), et le doigt se ferme depuis
	# l'ouvert jusqu'au premier contact. Il ne traverse plus jamais le tube.
	# base des doigts : plus de doigt relevé au-dessus du tube (il se pose dessus)
	var a0 := (-0.06 if seg == 1 else -0.35) if not thumb else -0.3
	var n_a := int(floor((amax - a0) / 0.04)) + 1
	var dm := PackedFloat32Array()
	dm.resize(n_a)
	var m_open := -1.0
	for j in n_a:
		var aj := a0 + 0.04 * float(j)
		var d := Basis(k, aj) * cur
		var dmin := INF
		for t in [0.35, 0.7, 1.0, ext]:
			var q: Vector3 = xf.origin + d * float(t) - c
			dmin = minf(dmin, (q - ax * q.dot(ax)).length())
		dm[j] = dmin
		if aj <= 0.45:
			m_open = maxf(m_open, dmin)
	var clr_e := minf(clr, m_open - 0.0004)
	var best := a0
	var j0 := -1
	for j in n_a:
		if dm[j] >= clr_e:
			j0 = j
			break
	if j0 >= 0:
		var j1 := j0
		while j1 + 1 < n_a and dm[j1 + 1] >= clr_e:
			j1 += 1
		best = a0 + 0.04 * float(j1)
		# contact affiné entre deux pas (sinon le doigt avance par crans de 2 degrés)
		if j1 + 1 < n_a and dm[j1] > dm[j1 + 1]:
			best += 0.04 * clampf((dm[j1] - clr_e) / (dm[j1] - dm[j1 + 1]), 0.0, 1.0)
	return Basis(k, best) * xf.basis


static func _dist_line(q: Vector3, ax: Vector3) -> float:
	return (q - ax * q.dot(ax)).length()


## Une fois par image et par main : angle de la paume lissé, changement de côté avec délai.
func _grip_update(k: int) -> void:
	if not _gr_init[k]:
		_gr_init[k] = true
		_gr_ang[k] = _gr_tgt[k]
	else:
		var r := float(_bp.get("hg_smooth", 4.0))
		# la main ne bouge pas pour un petit écart : elle reste calée sur le tube
		var er := _gr_tgt[k] - _gr_ang[k]
		er -= clampf(er, -FOLLOW_DEAD, FOLLOW_DEAD)
		_gr_ang[k] += er * (1.0 - exp(-maxf(minf(r, FOLLOW_RATE), 12.0 * _wb_w) * _sm_dt))
	_sg_a[k] = move_toward(_sg_a[k], _sg_t[k], lerpf(6.0, 16.0, _wb_w) * _sm_dt)
	if _away_new[k] != Vector3.ZERO:
		_away_t[k] += _sm_dt
		if _away_t[k] > 0.35:
			_away[k] = _away_new[k]
			_away_t[k] = 0.0
	else:
		_away_t[k] = 0.0
		# navigation droite : le côté du rider suit le wishbone qui pivote. Figé, il finissait en travers du
		# tube et la main se retournait de 180° (poignet derrière le tube, bras trop court, main décollée)
		if _st_w > 0.0 and _tack_w <= 0.0 and _air_w <= 0.0 and _sm_dt > 0.0 and _ch_lp[k] != Vector3.ZERO:
			var ta := _tn_g[k]
			var ha := _ch_lp[k] - ta * _ch_lp[k].dot(ta)
			ha.y = 0.0
			if ha.length() > 0.2 and _away[k].dot(ha) < 0.0:
				_away[k] = _away[k].lerp(-ha.normalized(), 1.0 - exp(-8.0 * _sm_dt))


func nose_dir_fallback() -> Vector3:
	return Vector3(0.0, 0.0, -1.0)


## Prise de barre : poignet, direction de la main et normale de paume pour une prise sur le
## tube (axe tn passant par c). La paume est posée côté haut / rider, la base des doigts juste
## au-delà du tube ; fa = direction de l'avant-bras (le poignet suit au mieux).
func _grip_wrist(k: int, c: Vector3, tn: Vector3, fa: Vector3, chest: Vector3, m_len: float) -> Array:
	var up_p := Vector3.UP - tn * tn.y
	var h_p := chest - tn * chest.dot(tn)
	h_p.y = 0.0
	var pref := up_p.normalized() + h_p * (0.5 / (h_p.length() + 0.1))
	var f_p := fa - tn * fa.dot(tn)
	var wb_k := _wb_w if not _wbd.is_empty() else 0.0
	# pas de normalisation : un avant-bras presque parallèle au tube n'a plus de direction utile,
	# il ne doit alors plus orienter la paume
	# sens de prise fixe : dos de la main en haut, doigts vers l'extérieur du rider. Choisi par
	# rapport au buste et non à l'avant-bras, sinon la main bascule quand il est presque vertical.
	# Il ne change que si le buste passe franchement de l'autre côté du tube (8 cm).
	var over := tn.cross(up_p)
	if _away[k] == Vector3.ZERO or (_tack_w > 0.0 and h_p.length() > 0.12):
		_away[k] = -h_p.normalized() if h_p.length() > 1e-4 else -nose_dir_fallback()
		_away_new[k] = Vector3.ZERO
	elif h_p.length() > 0.12 and _away[k].dot(h_p) > 0.0 and _air_w <= 0.0 and _ws_w <= 0.0:   # en saut et au waterstart le corps pend sous le tube : la main ne se retourne pas
		_away_new[k] = -h_p.normalized()   # appliqué une fois par image, après 0,35 s (_grip_update)
	else:
		_away_new[k] = Vector3.ZERO
	if _wb_w > 0.5 and not _wbd.is_empty():
		# bras levés : doigts vers l'avant du rider ; près de l'axe, on garde le sens d'avant
		_away_new[k] = Vector3.ZERO
		var af: Vector3 = _wbd["chest"]
		if absf(over.normalized().dot(af)) > 0.35:
			_wb_sg[k] = 1.0 if over.dot(af) >= 0.0 else -1.0
		if _wb_sg[k] != 0.0:
			_away[k] = over.normalized() * _wb_sg[k]
	else:
		_wb_sg[k] = 0.0
	var sg := 1.0 if over.dot(_away[k]) >= 0.0 else -1.0
	# la paume part du dessus du tube et suit l'avant-bras d'un angle borné et continu : le
	# poignet dépend de l'avant-bras et l'inverse, un suivi trop fort fait osciller la main
	if wb_k > 0.0:
		# poignée au-dessus de la tête : on s'y suspend, paume côté rider et poignet dessous
		pref = pref.normalized().lerp(-_away[k] + up_p * 0.1, wb_k)
	var nn := (pref - tn * pref.dot(tn)).normalized()
	# remi 26 déc. : poignet aligné avec le bras. La paume tourne autour du tube jusqu'à ce que la main
	# prolonge l'avant-bras (vu dans la section du tube). Avant-bras presque parallèle au tube : plus de
	# direction utile, on revient à la paume dessus. L'angle est lissé une fois par image (_grip_update).
	var fl := f_p.length()
	var hf := float(_bp.get("hg_follow", 0.35))   # F4 « La main suit l'avant-bras » : 1 = poignet droit
	var suf := "_av" if k == 0 else "_ar"
	var base := deg_to_rad(float(_bp.get("hg_roll" + suf, 0.0)))
	var tgt := 0.0
	if fl > 1e-4:
		var ang := (tn.cross(nn) * sg).signed_angle_to(f_p, tn) - base
		ang = wrapf(ang, -PI, PI)
		# main presque à l'envers : la cible revient à 0 au lieu de sauter de +180 à -180 degrés
		tgt = signf(ang) * minf(absf(ang), (PI - absf(ang)) * FOLLOW_BACK) * hf * smoothstep(0.15, 0.4, fl)
		tgt = clampf(tgt, -FOLLOW_MAX - base, FOLLOW_MAX - base)   # jamais paume en dessous
	_gr_tgt[k] = tgt
	if not _gr_init[k]:
		_gr_ang[k] = tgt
	nn = nn.rotated(tn, base + _gr_ang[k])
	_sg_t[k] = 0.0 if sg > 0.0 else PI
	if not _gr_init[k] or _tack_w > 0.0:
		_sg_a[k] = _sg_t[k]
	var dh := tn.cross(nn).rotated(nn, _sg_a[k])
	# talon de la main relevé : le poignet remonte autour de la base des doigts
	var tilt := deg_to_rad(float(_bp.get("hg_tilt", 2.9)))
	var dh2 := dh * cos(tilt) - nn * sin(tilt)
	nn = nn * cos(tilt) + dh * sin(tilt)
	dh = dh2
	var knuckle := c + nn * (BOOM_R + GRIP_PALM + 0.001 * float(_bp.get("hg_lift" + suf, 0.0))) + dh * (KNUCKLE_PAST + 0.001 * float(_bp.get("hg_slide" + suf, 0.0)))
	# main en biais sur le tube, vers l'axe de l'avant-bras (_swivel). Les doigts gardent leur pose figée et
	# restent en travers du tube : ils pivotent d'autant à leur base.
	var yaw := deg_to_rad(float(_bp.get("hg_yaw" + suf, 0.0))) + _yaw_g[k]
	_tn_g[k] = tn
	dh = (dh * cos(yaw) + tn * sin(yaw)).normalized()
	return [knuckle - dh * m_len, dh, -nn]


## Position d'un os calculée comme dans _drive (bassin, rotations du buste, repos sinon).
## part (0..1) du déplacement mv du bassin que les jambes peuvent suivre (hanches à portée des chevilles)
func _leg_room(pelvis: Vector3, mv: Vector3, r_hips: Basis, ank: Array, legs: float, s: float) -> float:
	var ok := func(a: float) -> bool:
		for i in 2:
			var jt := pelvis + mv * a + r_hips * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0))
			if (jt - (ank[i] as Vector3)).length() > legs * 0.995:
				return false
		return true
	if ok.call(1.0):
		return 1.0
	var lo := 0.0
	var hi := 1.0
	for _i in 8:
		var m := (lo + hi) * 0.5
		if ok.call(m):
			lo = m
		else:
			hi = m
	return lo

func _fk_origin(idx: int, pelvis: Vector3, r_hips: Basis, rot: Dictionary) -> Vector3:
	var chain: Array[int] = []
	var i := idx
	while i >= 0:
		chain.push_front(i)
		i = _par[i]
	var xf := Transform3D()
	for j in chain:
		if _par[j] < 0:
			xf = Transform3D(r_hips * _rest[j].basis, pelvis)
		else:
			xf = xf * _rest_local[j]
			if rot.has(_names[j]):
				xf.basis = (rot[_names[j]] as Basis) * _rest[j].basis
	return xf.origin


## Recalcule la pose tout de suite (jeu en pause, mode réglage).
func tune_refresh() -> void:
	if _ready_m:
		var shown := RiderLook.tune_item if RiderLook.tune_show else ""
		if shown != _gear_shown:
			_gear_shown = shown
			if is_instance_valid(_look_root):
				RiderLook.apply(_look_root, _worn(_look_cur if not _look_cur.is_empty() else RiderLook.player_look()), _skin_shader)
		_apply_gear()
	_sm_dt = 0.0
	_drive()
	# jeu en pause (mode réglage F4) : le squelette doit quand même se remettre à jour, sinon
	# le corps reste figé à l'écran malgré les réglages (remi 14 déc.)
	if _sk != null and _sk.process_mode != Node.PROCESS_MODE_ALWAYS:
		_sk.process_mode = Node.PROCESS_MODE_ALWAYS


# ---------------------------------------------------------------------------------------------
# Corps : chaîne de contraintes (remi 13 déc. soir, refait de zéro)
#   1. pieds : chevilles posées dans les straps (fixes)
#   2. bassin : cible selon la pose (arrêt / planing), puis bout de harnais de longueur fixe X
#      quand on est crocheté (le crochet reste à X du wishbone), jambes jamais trop tendues
#   3. buste : il se penche juste assez pour que les épaules soient à bras tendus des mains
#      (les mains sont posées sur le wishbone, elles glissent le long du tube) ; il tourne avec
#      le wishbone (il suit la voile), sa torsion par rapport au bassin est bornée
#   4. jambes et bras : IK analytique à deux os, pôles fixes (genoux toujours vers l'avant du
#      bassin, coudes vers le bas et l'extérieur), aucun angle d'Euler
# ---------------------------------------------------------------------------------------------
const HIP_JOINT := Vector3(0.09, -0.097, -0.006)   # articulation de hanche / os Hips (repos)
const LEAN_SPEED := 0.45          # m/s : vitesse max du haut du buste qui s'écarte du wishbone
const BAND_SPEED := 0.9           # m/s : vitesse max de l'écart au wishbone (bras pliés / trop tendus)
const REACH_MAX := 0.97          # bras presque tendus au maximum (marge pour les poignets)
const TORSO_LEN := 0.415                           # os Hips -> ligne des épaules (repos)
const CHEST_MAX_TWIST := 65.0                      # torsion maxi buste / bassin (degrés)
const HEAD_MAX_TURN := 90.0                        # rotation maxi tête / épaules (degrés, remi)
const HEAD_SOFT := 1.45                            # cible du regard saturée à ~83° des épaules
const HEAD_W_MAX := 3.5                            # raideur maxi du ressort de la tête
const HEAD_V_MAX := 2.2                            # vitesse maxi de la tête (rad/s, ~125°/s)
var _gl_side := 0.0
## Posture debout à l'arrêt (26 déc., remi : « position arrêt naturelle, pieds hors des straps »).
const STAND_FRONT_DIR := Vector2(0.50, 0.87)       # pied avant plus tourné vers le nez
const STAND_BACK_DIR := Vector2(0.99, 0.10)
const STAND_RATE := 1.6        # 1/s : fondu avec les manœuvres
const STAND_SPRING := 7.0      # raideur du ressort qui porte le corps pendant les pas
const STAND_TURN := 0.9        # épaules face au wishbone (1) ou face au travers (0)
const STAND_AFT_MAX := 0.42    # m : épaules au plus en arrière du milieu des pieds
const STAND_HIP := 0.74        # part de ce recul prise par le bassin
const STAND_SAIL := 0.95       # buste face au wishbone
const STAND_SAIL_HIP := 0.45   # bassin, idem : il accompagne le buste au lieu de rester tordu
const STAND_OUT_MIN := -0.10   # m : recul au vent mini / maxi pour garder les bras détendus
const STAND_OUT_MAX := 0.55
var _st_w := 0.0               # poids de la posture debout, hors part « planing »
var _st_k := 0.0               # poids réel (0..1)
var _st_pel := Vector3.ZERO
var _st_pel_v := Vector3.ZERO
var _st_tup := Vector3.UP
var _st_tup_v := Vector3.ZERO
var _st_ok := false
var _st_r := 0.0               # m : ce qui manque aux bras pour être presque tendus (appris)
var _st_z := 0.0               # m : décalage le long de la planche pour deux bras pareils (appris)
const STAND_LEARN := 2.0       # 1/s
const STAND_LEAD := 0.30       # s : le corps part vers l'endroit où le wishbone sera, il recule avant la voile
const GAP_CHEST := 0.42        # m : de l'axe du tube à la colonne (navigation droite), jamais moins
const GAP_HEAD := 0.42         # m : idem pour la tête
const GAP_LAT := 0.03          # m : décalage toléré entre épaules et mains, le long du tube
const GAP_HIP := 0.6            # part de ce recul prise par le bassin
const GAP_SHEET := 0.07        # m : recul en plus dès qu'il borde, avant même que la voile vienne à lui
const GAP_SPRING := 16.0       # raideur du ressort qui tient cette distance
var _st_wm := Vector3.INF      # milieu des mains à l'image d'avant
var _st_ax := Vector3.ZERO     # écart entre les mains à l'image d'avant
var _st_av := Vector3.ZERO     # sa vitesse : la voile pivote, l'arrière du wishbone va plus vite
var _st_wv := Vector3.ZERO     # sa vitesse, lissée
var _gap := Vector3.ZERO       # recul ajouté aux épaules
var _gap_v := Vector3.ZERO
var _gap_free := 1.0
var _gap_lat := 0.0            # m : décalage vers la main avant, appris (bras pareils)
const GAP_LAT_RATE := 6.0      # 1/s
const FRONT_FOOT_DIR := Vector2(0.78, 0.62)        # pied avant : (sous le vent, vers le nez)
const BACK_FOOT_DIR := Vector2(0.97, 0.25)
## valeurs mesurées à chaque image (tests, F4)
var hook_on := false          # bout accroché visible : le gréement (sail_rig.set_hook) dessine le bout
var hook_global := Vector3.ZERO
var hook_len := 0.5
var line_error := 0.0        # écart entre le crochet et la longueur X du bout (m)
var knee_fwd := 1.0          # le moins bon « genou devant » des deux (cos, 1 = parfait)
var chest_twist := 0.0       # torsion buste / bassin (degrés)
var _bp := {}

## Regard (remi 13 déc.) : lacet / tangage de la tête par rapport au nez de la planche.
var _look_turn := 0.0
var _air_ctr := Vector2.ZERO   # sauts_b : contre-roulis / contre-tangage du buste (x roulis, y tangage)
var _land_abs := 0.0         # sauts_b : genoux qui encaissent la réception (contourne le lissage)
## Pose de saut (26 déc., remi : « bras tendus vers le haut, jambes pliées, fesses rentrées ») : le corps
## pend sous le wishbone. Elle remplace les règles et les retouches F4 de la navigation, seuls
## les réglages des étapes SAUT 1 / 2 / 3 s'y ajoutent.
const AIR_RATE := 4.0          # 1/s : entrée dans la pose
const AIR_RATE_OUT := 2.5      # 1/s : retour à la navigation après la réception
const AIR_LEG_OUT := 0.78      # jambes à l'appel et avant l'impact (1 = tendues)
const AIR_LEG_IN := 0.8        # jambes groupées (moyenne : l'avant plus tendue, l'arrière plus pliée)
const AIR_LEG_MIN := 0.36      # jambe jamais plus pliée : au-delà le pied sortirait du strap
const AIR_ARM := 0.985         # bras tendus
const AIR_BACK := 6.0          # ° : buste en arrière (au vent) sous les mains
const AIR_OUT := 0.12          # corps un peu au vent de l'aplomb des mains
const AIR_LOW := -0.3         # m : hanches jamais plus bas que ça par rapport aux chevilles (repère planche)
const AIR_SIDE := 0.2          # m : bassin au moins à cette distance au vent des pieds quand il est bas
const AIR_ARM_FWD := 0.9      # bras vers l'avant : 0 = à la verticale des épaules
const AIR_AFT := 42.0          # ° : buste en arrière de la vraie verticale
## Main au footstrap arrière (_air_hand) : le corps se replie jusqu'à ce que la main arrière tienne la sangle.
const AIR_GRAB_U := 0.045      # m : prise sur la sangle, vers l'arrière depuis son milieu
# bord tribord, x au vent : accroupi à côté du rail, épaule arrière basse vers la sangle, bras avant au wishbone
const AIR_GRAB_HIP := Vector3(0.51, 0.12, -0.12)    # m : bassin compté depuis la prise sur la sangle
const AIR_GRAB_UP := Vector3(-0.30, 0.85, 0.43)     # axe du buste
const AIR_GRAB_SHL := Vector3(0.40, 0.52, -0.76)    # de l'épaule arrière vers l'épaule avant
const AIR_GRAB_ARC := 0.06      # m : écart vers l'arrière à mi-chemin
const AIR_GRAB_CURL := 0.75    # doigts refermés sur la sangle (1 = poing)
const AIR_GRAB_PALM := Vector2(0.075, 0.028)   # m : du poignet au creux de la paume, le long de la main et dessous
const AIR_TAIL := 26.0         # ° : bassin basculé, fesses rentrées
var _air_t := 0.0              # demandée par windsurfer (0..1)
var _air_w := 0.0              # lissée
var _air_tuck := 0.0           # genoux groupés (0..1)
var _air_up := Vector3.UP      # vraie verticale, vue de la planche
var _air_hand := 0.0           # main arrière au footstrap (0..1)
var _strap_g := Transform3D.IDENTITY   # sangle à tenir (repère planche) : x le long, y vers l'extérieur
var strap_error := 0.0         # m : écart entre la paume et la sangle quand la main la tient
var _air_fix := 0.0            # m : ce qui manque aux bras pour être vraiment tendus (appris d'une image à l'autre)
var _air_sh := 0.0             # rad : épaules inclinées pour que les deux bras soient tendus (appris)
var _kfd := {}                 # écarts des keyframes F4 à cet instant
var _air_twist := 0.0   # -1..1 : le buste se tord dans le sens de la rotation en l'air (hélico)
var _peer := Vector3.INF
var _gz := Vector2.ZERO        # (lacet, tangage) lissés
var _gz_v := Vector2.ZERO
var _gz_t := 0.0               # horloge des petits mouvements
var _gl_t := 0.0               # coup d'œil en cours (s restantes)
var _gl_cd := 0.0              # attente avant le prochain coup d'œil
var _gl_was_near := false
func _gaze(s: float, nose: Vector3, head_p: Vector3, chest_f: Vector3) -> Vector3:
	var dt := maxf(_sm_dt, 0.0)
	_gz_t += dt
	# cible : nez + un peu vers la voile (lacet + = vers la gauche du nez, la voile est à -s X)
	var yaw_t := s * atan(float(_bp["head_sail"])) + _look_turn * float(_bp["head_turn"])
	var pitch_t := -0.12
	# petits mouvements : sommes de sinus lents (regarde un peu à droite, à gauche, devant)
	var a := deg_to_rad(float(_bp["head_var"]))
	yaw_t += a * (0.6 * sin(_gz_t * 0.37 + 1.3) + 0.3 * sin(_gz_t * 0.91 + 0.4) + 0.25 * sin(_gz_t * 0.13))
	# remi 20 déc. : la tête tourne plus souvent, avec de plus petits angles, parfois un peu plus fort
	# sans raison (battements de sinus : l'amplitude monte et redescend toute seule)
	var beat := 0.5 + 0.5 * sin(_gz_t * 0.21 + 0.6) * sin(_gz_t * 0.17 + 2.0)
	yaw_t += a * SUPPLE * (0.5 * sin(_gz_t * 1.9 + 0.2) + 0.4 * sin(_gz_t * 2.9 + 1.1)) * (0.4 + 1.1 * beat) * (1.0 - 0.8 * _nl_w)   # en navigation il regarde quelque chose (rider_face)
	pitch_t += a * 0.4 * SUPPLE * sin(_gz_t * 1.4 + 0.9) * (0.4 + beat)
	pitch_t += a * 0.35 * sin(_gz_t * 0.53 + 2.1)
	# planchiste frôlé : coup d'œil quand il entre dans le rayon, puis la tête revient
	_gl_cd = maxf(_gl_cd - dt, 0.0)
	_gl_t = maxf(_gl_t - dt, 0.0)
	var near := false
	if _peer != Vector3.INF and _fall_kind == "":
		var to := _peer - head_p
		near = to.length() < float(_bp["head_glance_dist"])
		if near and not _gl_was_near and _gl_cd <= 0.0 and float(_bp["head_glance"]) > 0.0:
			_gl_t = float(_bp["head_glance"])
			_gl_cd = _gl_t + 4.0
		if _gl_t > 0.0 and to.length_squared() > 1e-4:
			var yw := atan2(-to.x, -to.z)
			# planchiste derrière : on garde le côté où il était (pas de bascule gauche/droite)
			if absf(yw) > 2.4 and _gl_side != 0.0:
				yw = _gl_side * absf(yw)
			_gl_side = signf(yw)
			var pt := atan2(to.y, Vector2(to.x, to.z).length())
			var k := smoothstep(0.0, 0.25, _gl_t)
			yaw_t = lerpf(yaw_t, clampf(yw, -1.7, 1.7), k)
			pitch_t = lerpf(pitch_t, clampf(pt, -0.5, 0.4), k)
	_gl_was_near = near
	if _gl_t <= 0.0:
		_gl_side = 0.0
	if _ge_head > 0.0:
		if _ge == "derriere":
			# par-dessus l'épaule arrière, puis un petit balayage
			yaw_t = lerpf(yaw_t, s * (2.5 + 0.12 * sin(_ge_t * 2.6)), _ge_head)
			pitch_t = lerpf(pitch_t, -0.06, _ge_head)
		elif _ge == "voile":
			# le haut de sa voile, puis le long de la chute
			yaw_t = lerpf(yaw_t, s * (0.75 + 0.14 * sin(_ge_t * 1.7)), _ge_head)
			pitch_t = lerpf(pitch_t, 0.42 - 0.16 * smoothstep(1.3, 2.3, _ge_t / _ge_len), _ge_head)
		elif _ge == "etire":
			pitch_t = lerpf(pitch_t, -0.22, _ge_head)
		elif _ge == "visage":
			yaw_t = lerpf(yaw_t, s * 0.25, _ge_head)
			pitch_t = lerpf(pitch_t, -0.34, _ge_head)
		elif _ge == "signe":
			yaw_t = lerpf(yaw_t, -s * 0.55, _ge_head)
			pitch_t = lerpf(pitch_t, 0.0, _ge_head)
		elif _ge_look != Vector3.INF:
			var gd := _ge_look - head_p
			var gy := atan2(-gd.x, -gd.z)
			if _ge == "eau" and gy * s < -0.3:
				gy += TAU * s     # main derrière lui : toujours par l'épaule arrière, sans changer de côté
			yaw_t = lerpf(yaw_t, clampf(gy, -2.6, 2.6), _ge_head)
			pitch_t = lerpf(pitch_t, clampf(atan2(gd.y, Vector2(gd.x, gd.z).length()), -1.05, 0.3), _ge_head)
	# remi 14 déc. : tête limitée à 90° des épaules, sans butée sèche (saturation douce
	# autour de l'axe du buste)
	var cf := Vector3(chest_f.x, 0.0, chest_f.z)
	var cy := 0.0
	if cf.length_squared() > 1e-6:
		cy = clampf(nose.signed_angle_to(cf.normalized(), Vector3.UP), -1.2 - 0.6 * _ge_head, 1.2 + 0.6 * _ge_head)
	var rel := yaw_t - cy
	yaw_t = cy + HEAD_SOFT * tanh(rel / HEAD_SOFT)
	if dt <= 0.0 or _sm_us == 0:
		if _gz == Vector2.ZERO:
			_gz = Vector2(yaw_t, pitch_t)
	else:
		# ressort amorti lent + vitesse plafonnée : la tête tourne en douceur, jamais d'un coup
		var w := lerpf(minf(float(_bp["head_speed"]), HEAD_W_MAX), 8.0, _ge_head)
		var v_max := lerpf(HEAD_V_MAX, 4.0, _ge_head)
		var ry := _spring_f(_gz.x, _gz_v.x, yaw_t, w, dt)
		var rp := _spring_f(_gz.y, _gz_v.y, pitch_t, w, dt)
		var vy := clampf(ry.y, -v_max, v_max)
		var vp := clampf(rp.y, -v_max, v_max)
		_gz = Vector2(_gz.x + vy * dt, _gz.y + vp * dt)
		_gz_v = Vector2(vy, vp)
	if _tack_w > 0.0 and not _turn_jibe() and cf.length_squared() > 1e-6:
		# virement : le rider regarde le mât en le contournant, donc l'arrière de la planche quand il
		# passe devant. Angles comptés depuis le buste (depuis le nez ils sauteraient de 180 à -180).
		cf = cf.normalized()
		var dm := _tack_mast(1.15) - head_p
		var df := Vector3(dm.x, 0.0, dm.z)
		var y0 := cf.signed_angle_to(nose.rotated(Vector3.UP, _gz.x), Vector3.UP)
		var y1 := clampf(cf.signed_angle_to(df.normalized(), Vector3.UP), -1.2, 1.2) if df.length_squared() > 1e-4 else 0.0
		var pm := clampf(atan2(dm.y, maxf(df.length(), 0.3)), -0.6, 0.2)
		var hm := cf.rotated(Vector3.UP, lerpf(y0, y1, _tack_w))
		var pk := lerpf(_gz.y, pm, _tack_w)
		return (hm * cos(pk) + Vector3.UP * sin(pk)).normalized()
	var h := nose.rotated(Vector3.UP, _gz.x)
	return (h * cos(_gz.y) + Vector3.UP * sin(_gz.y)).normalized()

## Orientations lissées (bassin, buste) : rotation exponentielle par le plus court chemin, pour
## qu'un changement de bord (jibe, virement) tourne le corps au lieu de le faire sauter.
var _q_s: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _q_ok: Array[bool] = [false, false]
const Q_RATE := 9.0
func _smooth_q(i: int, q: Quaternion) -> Quaternion:
	if not _q_ok[i] or _sm_dt <= 0.0:
		_q_ok[i] = true
		_q_s[i] = q
		return q
	var a := _q_s[i]
	if a.dot(q) < 0.0:
		q = -q
	_q_s[i] = a.slerp(q, 1.0 - exp(-Q_RATE * (1.6 if _fall_kind != "" else 1.0) * _sm_dt)).normalized()
	return _q_s[i]

## Direction horizontale entre a et b, en tournant autour de la verticale (jamais par zéro).
static func _yaw_lerp(a: Vector3, b: Vector3, k: float) -> Vector3:
	var ah := _hflat(a, b)
	return ah.rotated(Vector3.UP, ah.signed_angle_to(b, Vector3.UP) * k)

## Direction « avant » de la jambe = vers le nez, dans le plan du pont.
static func _hflat(v: Vector3, fallback: Vector3) -> Vector3:
	var h := Vector3(v.x, 0.0, v.z)
	return h.normalized() if h.length_squared() > 1e-8 else fallback

## Repère du bassin : haut up_h, latéral « gauche du modèle » lft (perpendiculaire), face = lft x up.
static func _basis_lu(up_h: Vector3, lft: Vector3) -> Basis:
	var u := up_h.normalized()
	var l := lft - u * lft.dot(u)
	if l.length_squared() < 1e-8:
		l = Vector3.RIGHT - u * u.x
	l = l.normalized()
	return Basis(l, u, l.cross(u).normalized())

## q borné à `max_deg` autour de la référence ref (chemin le plus court).
static func _clamp_rel(ref: Quaternion, q: Quaternion, max_deg: float) -> Quaternion:
	var rel := ref.inverse() * q
	if rel.w < 0.0:
		rel = -rel
	var ang := rel.get_angle()
	var lim := deg_to_rad(max_deg)
	if ang > lim and ang > 1e-5:
		rel = Quaternion.IDENTITY.slerp(rel, lim / ang)
	return (ref * rel).normalized()


var _style_lean := 0.0   # rad : buste plus (+) ou moins (-) couché au vent. Ajouté à « torso_lean », il ne se voyait pas : réglage en butée
var _style := {}   # décalages de posture propres à une IA (set_style) ; vide pour le joueur

# --- 22 déc. : calcul de pose v2 (remi : « comme un planchiste assis dans le harnais ») ----------
# Ordre strict, sans retour en arrière : pieds dans les straps -> bassin (il pivote au-dessus
# des pieds jusqu'à ce que le crochet soit à la distance X du wishbone) -> buste (dans la ligne
# des jambes + réglage) -> bras -> jambes. Les mains ne déplacent plus jamais le corps : si une
# prise est hors de portée, la main lâche le wishbone (bras tendu vers elle, doigts relâchés).
var _hand_w := 1.0            # 1 = ancien calcul (les mains tirent le corps : manœuvres), 0 = v2
var _hk_s := 0.0              # accroché au harnais, lissé (0..1)
var _v2_init := false
var hand_off: Array[bool] = [false, false]   # main hors de portée (décrochée)
var _off_w: Array[float] = [0.0, 0.0]        # 0 = doigts enroulés sur le tube, 1 = poing fermé loin du tube (fondu)
const OFF_RATE := 4.0         # 1/s : fondu doigts serrés <-> relâchés
var seat_lean := 0.0          # inclinaison au vent de la ligne pieds -> bassin (deg), pour les tests
const SEAT_LEAN_MIN := -12.0  # bornes de cette inclinaison (deg, + = au vent)
const SEAT_LEAN_MAX := 78.0
const HAND_W_RATE := 2.5      # 1/s : passage ancien calcul <-> v2 (entrée / sortie de manœuvre)
const HOOK_RATE := 3.0        # 1/s : prise / lâcher du harnais
const SIDE_RATE := 2.2       # 1/s : retour de l'assise après un changement de bord
var _side_s := 1.0
const PUSH_SPEED := 0.5      # m/s : vitesse maxi de la poussée buste / wishbone
var _push_s := 0.0
const PALM_FWD := 0.03       # m : largeur de la main sur le tube, du majeur vers l'index
const PALM_AFT := 0.06       # m : du majeur vers l'auriculaire
const REACH_ITER := 12       # passes de « mains cramponnées » (seulement si une prise est hors de portée)
const REACH_FIX_RATE := 12.0  # 1/s : correction apprise de la portée des bras
const REACH_FIX_MAX := 0.10    # m
const REACH_SPEED := 5.0      # m/s : vitesse maxi du bassin tiré par les mains
var _reach_pel := Vector3.ZERO  # bassin à l'image d'avant (repère du rider)
var _reach_on := false
var _jibe_v2 := false          # jibe planant en cours avec « corps détaché »
const WG_RATE := 6.0           # 1/s : lissage du poignet réel repris à l'image suivante
var _wg_prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # poignet - centre du tube tenu, image d'avant
var _reach_need := 0.0         # corps détaché : ce qui manquerait aux bras si le corps ne bougeait pas (m)
const REACH_LEAN := 0.9      # rad : buste penché au plus vers la prise
const REACH_SPINE := {"Spine02": 0.35, "Spine01": 0.7, "Spine": 1.0, "neck": 0.5}
const ARM_GIVE_FREE := 0.08  # idem, « corps détaché » : le corps est réglé à la main, plus loin de la voile
const ARM_GIVE := 0.06       # étirement maxi du bras (fraction) pour que la main reste sur le tube
const SLIDE_PALM := 0.045    # m : du poignet au centre du tube tenu, compté dans la portée
const DETACH_GAP := 0.015     # m hors de portée au-delà duquel la main est « décrochée »


## Assise v2 : le bassin glisse le long du bout (ou des bras) jusqu'à ce que le point du corps
## pelvis + ho soit exactement à x_len du point d'attache c. C'est une projection sur une sphère :
## un seul résultat, sans itération, qui varie aussi peu que ses entrées (aucun saut possible).
## Le pivot à rayon de jambe fixe essayé d'abord amplifiait 15 fois le moindre mouvement du
## wishbone quand le bout était presque dans l'axe des jambes.
func _seat(pelvis: Vector3, ho: Vector3, c: Vector3, x_len: float, ank: Array[Vector3], s: float) -> Vector3:
	var dv := pelvis + ho - c
	# toujours du côté au vent du point d'attache
	var ax := _hflat(ank[0] - ank[1], Vector3.FORWARD)
	var wdir := Vector3(s, 0.0, 0.0) - ax * (ax.x * s)
	if wdir.length_squared() > 1e-6:
		wdir = wdir.normalized()
		var lack := 0.08 - dv.dot(wdir)
		if lack > 0.0:
			dv += wdir * lack
	var dl := dv.length()
	var out := pelvis
	if dl > 1e-4:
		out = pelvis + dv / dl * (x_len - dl)
	var ln := out - (ank[0] + ank[1]) * 0.5
	if wdir.length_squared() > 1e-6:
		seat_lean = rad_to_deg(atan2(ln.dot(wdir), ln.y))
	return out


## Direction du buste la plus proche de tup0 qui met le centre des épaules à r du point wm.
static func _torso_reach(dn: Vector3, dd: float, r: float, tup0: Vector3) -> Vector3:
	if dd >= TORSO_LEN + r:
		return dn
	if dd > absf(r - TORSO_LEN):
		var ca := clampf((TORSO_LEN * TORSO_LEN + dd * dd - r * r) / (2.0 * TORSO_LEN * dd), -1.0, 1.0)
		var pr := tup0 - dn * tup0.dot(dn)
		if pr.length_squared() < 1e-6:
			pr = Vector3.UP - dn * dn.y
		pr = pr.normalized()
		return (dn * ca + pr * sqrt(1.0 - ca * ca)).normalized()
	return tup0


## Bornes du buste : pas plus de t_max de la verticale, jamais franchement sous le vent.
static func _torso_clamp(t: Vector3, t_max: float, s: float) -> Vector3:
	var ang := t.angle_to(Vector3.UP)
	if ang > t_max:
		var ax := Vector3.UP.cross(t)
		if ax.length_squared() > 1e-8:
			t = Vector3.UP.rotated(ax.normalized(), t_max)
	if -t.x * s > 0.18:
		t.x = -s * 0.18
		t = t.normalized()
	return t


## Posture personnelle d'une IA : décalages ajoutés à la pose réglée (leg_ext, hip_out, hip_back,
## torso_lean, hip_open, arm_ext) et facteur de harnais (harness_k, 0..1).
func set_style(d: Dictionary) -> void:
	_style = d


## Adversaire au planing (1er janv. 2027, remi : « jambes trop pliées, harnais bien trop long, personne navigue
## comme ça » et « au planing les bras sont tendus »). Jambes et buste presque en ligne, pieds en bas, épaules à
## longueur de bras du wishbone : une seule inconnue, l'inclinaison au vent, cherchée par dichotomie. L'allure
## (set_style) ne joue que sur l'angle entre jambes et buste, un peu sur les genoux. Rend [bassin, axe du buste].
const AH_RATE := 2.0                     # 1/s : entrée et sortie de la posture
const AH_LEG := 0.985                    # jambe la plus tendue (part de sa longueur)
const AH_ARM := 0.97                     # bras (part de leur longueur)
const AH_FLEX := 3.0                    # degrés entre les jambes et le buste, buste plus droit
const AH_MAX := 62.0                     # inclinaison maxi des jambes, degrés
const AH_BACK := 0.12                     # m : bassin en arrière du milieu des pieds, au plus (jambe arrière pliée au-delà)
const AH_FORE := 0.04                     # m : bassin en avant, au plus (jambe avant pliée au-delà)
const AH_EAU := 38.0                     # degrés : buste couché en plus, main dans l'eau
const AH_FIX := 5.0                      # 1/s : vitesse de la correction des bras
var _ah_w := 0.0
var _ah_lat := 0.0
var _ah_out := 0.0
func _ai_hang(s: float, ank: Array[Vector3], grip: Array[Vector3], legs: float, arm: float, lft: Vector3, nose: Vector3, foil := 0.0) -> Array:
	var ax := _hflat(ank[0] - ank[1], nose)
	var wd := Vector3(s, 0.0, 0.0) - ax * (ax.x * s)
	wd = wd.normalized() if wd.length_squared() > 1e-6 else Vector3(s, 0.0, 0.0)
	var eau := _ge_body if _ge == "eau" else 0.0
	var e := clampf(AH_LEG + 0.2 * float(_style.get("leg_ext", 0.0)) - 0.05 * eau, 0.92, 0.99)
	var flex := clampf(deg_to_rad(lerpf(AH_FLEX, FOIL_FLEX, foil)) - 0.6 * _style_lean, deg_to_rad(lerpf(-8.0, -20.0, foil)), deg_to_rad(17.0)) - deg_to_rad(AH_EAU) * eau
	var fm := (ank[0] + ank[1]) * 0.5
	var wm := (grip[0] + grip[1]) * 0.5
	var hh := maxf((grip[0] - grip[1]).length() * 0.5 - M_SHOULDER_HALF, 0.0)
	var r := sqrt(maxf(pow(arm * AH_ARM, 2.0) - hh * hh, 0.04))
	# bras réels de l'image précédente : l'un plié, l'autre tendu = les épaules glissent le long du wishbone ;
	# le plus long des deux reste juste sous la butée (les épaules exactes dépendent de toute la torsion du buste)
	if _sm_dt > 0.0 and _ah_w > 0.3 and _ge_hand <= 0.0 and _g.size() > 0:
		var f := "Right" if s > 0.0 else "Left"
		var bk := "Left" if s > 0.0 else "Right"
		var lf := _g[_idx[f + "Arm"]].origin.distance_to(_g[_idx[f + "Hand"]].origin)
		var lb := _g[_idx[bk + "Arm"]].origin.distance_to(_g[_idx[bk + "Hand"]].origin)
		var q := 1.0 - exp(-AH_FIX * minf(_sm_dt, 0.1))
		_ah_lat = clampf(_ah_lat + (lf - lb - foil * FOIL_ARM_AFT) * 0.7 * q, -0.3, 0.3)
		_ah_out = clampf(_ah_out + (arm * AH_ARM - maxf(lf, lb)) * q * 2.0, -0.1, 0.25)
	r += _ah_out
	# main dans l'eau : il pend à la seule main avant, bras tendu, et le buste se couche vers l'eau
	wm = wm.lerp(grip[0], 0.6 * eau)
	r += 0.17 * eau
	# le long de la planche : bassin entre les pieds, épaules en face des mains
	var aw := (wm - fm).dot(ax) + _ah_lat
	# (et un peu en face des attaches du bout de harnais, sinon il part de travers et s'allonge)
	var ap := clampf(aw * 0.55 + 0.45 * clampf(((_ha + _hb) * 0.5 - wm).dot(ax), -0.2, 0.2), -AH_BACK, AH_FORE) - 0.25 * float(_style.get("hip_back", 0.0))
	ap = clampf(ap, -AH_BACK, AH_FORE)
	# windfoil : bassin en face des épaules, entre les pieds et vers l'avant, le buste ne pique pas vers le nez
	ap = lerpf(ap, clampf(aw - TORSO_LEN * sin(deg_to_rad(FOIL_FORE)), -AH_BACK, FOIL_PEL_FWD), foil)
	var tl := asin(clampf((aw - ap) / TORSO_LEN, -0.42, 0.42))
	var pel := fm
	var top := Vector3.UP
	var lo := deg_to_rad(4.0)
	var hi := deg_to_rad(AH_MAX + 18.0 * eau)
	for it in 12:
		var th := (lo + hi) * 0.5
		var dir := Vector3.UP * cos(th) + wd * sin(th)
		var tt := th - flex
		top = ((Vector3.UP * cos(tt) + wd * sin(tt)) * cos(tl) + ax * sin(tl)).normalized()
		var rh := _basis_lu(Vector3.UP.slerp(top, 0.5).normalized(), lft)
		# distance pieds - bassin : la jambe la plus longue arrive à e
		var d := INF
		for i in 2:
			var b := fm + ax * ap + rh * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
			var q := b.dot(dir)
			d = minf(d, -q + sqrt(maxf(q * q - b.length_squared() + e * e * legs * legs, 0.01)))
		pel = fm + ax * ap + dir * d
		if (pel + top * TORSO_LEN).distance_to(wm) < r:
			lo = th
		else:
			hi = th
	return [pel, top]


## Posture debout, voile tenue sans harnais : poids sur les deux pieds, genoux souples, bassin sous les
## épaules. Le corps recule au vent (bassin et buste ensemble) juste ce qu'il faut pour que les bras
## restent presque tendus : quand la voile tire et vient au vent, il se penche tout seul. Les règles
## F4 du profil ARRÊT et les retouches du bassin et du buste s'y ajoutent. Rend [bassin, axe du buste].
func _stand_pose(s: float, ank: Array[Vector3], wt: Array[Vector3], legs: float, arm: float) -> Array:
	var wm := (wt[0] + wt[1]) * 0.5 + _st_wv * STAND_LEAD
	var hh := (wt[0] - wt[1]).length() * 0.5
	var ext := arm * clampf(float(_bp["arm_ext"]), 0.5, 0.99)
	# épaules réelles du squelette : l'écart avec la ligne calculée est mesuré puis rendu
	if _sm_dt > 0.0 and _st_k > 0.5 and _g.size() > 0:
		var fr := "Right" if s > 0.0 else "Left"
		var bk := "Left" if s > 0.0 else "Right"
		var ef := _g[_idx[fr + "Arm"]].origin.distance_to(_g[_idx[fr + "Hand"]].origin)
		var eb := _g[_idx[bk + "Arm"]].origin.distance_to(_g[_idx[bk + "Hand"]].origin)
		var lk := 1.0 - exp(-STAND_LEARN * _sm_dt)
		_st_r = clampf(_st_r + (ext - (ef + eb) * 0.5) * lk, -0.05, 0.25)
		_st_z = clampf(_st_z + (eb - ef) * lk, -0.15, 0.25)
	var r := _st_r + sqrt(maxf(pow(ext, 2.0) - pow(hh - M_SHOULDER_HALF, 2.0), 0.04))
	var foot := ank[0].lerp(ank[1], float(_bp["hip_back"]))
	# épaules en face des mains : voile ouverte, le wishbone part sous le vent et le corps se place
	# plus en arrière, sinon le bras avant se replie contre le buste et l'autre se tend
	var ax := wt[1] - wt[0]
	var nz := clampf(-ax.x * s / maxf(Vector2(ax.x, ax.z).length(), 0.05), -0.5, 1.0)
	# décalage appris : le long du wishbone, donc presque rien voile ouverte (il partait en butée)
	var aft := clampf(wm.z + nz * r * STAND_TURN + _st_z * absf(ax.z) / maxf(Vector2(ax.x, ax.z).length(), 0.05) - foot.z, -0.10, STAND_AFT_MAX)
	var p := Vector3.ZERO
	var t := Vector3.UP
	var lo := STAND_OUT_MIN
	var hi := STAND_OUT_MAX
	for _i in 9:
		var u := (lo + hi) * 0.5
		p = foot
		p.x += s * (float(_bp["hip_out"]) - 0.06 + maxf(u, -0.04))
		p.z = foot.z + aft * STAND_HIP
		p.y = _stand_height(p, ank, legs * clampf(float(_bp["leg_ext"]) - 0.02 - 0.34 * _crouch, 0.42, 0.99))
		t = Vector3(s * (TORSO_LEN * sin(deg_to_rad(float(_bp["torso_lean"]))) + 0.30 * u), TORSO_LEN, foot.z + aft - p.z).normalized()
		if (p + t * TORSO_LEN).distance_to(wm) > r:
			hi = u
		else:
			lo = u
	if _tw > 0.0:
		# retouches du profil ARRÊT seul : celles du planing sont déjà dans l'autre posture du fondu
		var tm := _tune_m()
		p += tm * (Tuning.pose_of(0)["lent"]["bassin"]["t"] as Vector3)
		t = (t * TORSO_LEN + tm * (Tuning.pose_of(0)["lent"]["buste"]["t"] as Vector3)).normalized()
	return [p, t]

## Hauteur du bassin pour que la jambe la plus sollicitée ait la longueur demandée.
static func _stand_height(p: Vector3, ank: Array[Vector3], leg: float) -> float:
	var y := INF
	for a in ank:
		var d := Vector2(p.x - a.x, p.z - a.z).length() - HIP_JOINT.x * 0.7
		y = minf(y, a.y + sqrt(maxf(leg * leg - d * d, leg * leg * 0.2)) - HIP_JOINT.y)
	return y

func _drive() -> void:
	if not _ready_m:
		return
	Tuning.ensure()
	if Tuning.revision != _tz_rev or _tune_w != _tz_w:
		_tz_rev = Tuning.revision
		_tz_w = _tune_w
		_tz = Tuning.pose_is_zero(_tune_w)
	var on_board := _fall_kind == ""
	if on_board != _xf_board:
		_xf_board = on_board
		if not _xf_skip and _sm_dt > 0.0 and _g.size() > 0:
			_xf_from = _g.duplicate()
			_xf_t = XF_DUR * (1.0 if on_board else 0.55)
	_xf_skip = false
	if _air_w <= 0.0:
		_air_fix = 0.0
		_air_sh = 0.0
	if not on_board:
		_air_w = 0.0
	elif _sm_dt > 0.0:
		_air_w = move_toward(_air_w, _air_t, (AIR_RATE if _air_t > _air_w else AIR_RATE_OUT) * _sm_dt)
	var air_k := smoothstep(0.0, 1.0, _air_w)
	# F4 > NATUREL, « planing bas » (1er janv. 2027) : la pose du jeu à la place des retouches du
	# joueur (corps et points), sans les effacer ; remis à 0, ses réglages reviennent tels quels
	var nat_pose := _tune_w == 0 and float(Tuning.body_g_of().get("nat_pose", 0.0)) > 0.5
	_tw_base = 1.0 if on_board and _tune_base and not nat_pose else 0.0
	# étapes de manœuvre : poids cibles selon la phase, lissés
	PerfLog.b()
	var mw_t := Tuning.step_weights(_kf, _kf_k)
	var any_mw := false
	for m in Tuning.MAN_STEPS:
		for e in Tuning.MAN_STEPS[m]:
			var sn: String = e[0]
			var cur: float = _mw.get(sn, 0.0)
			var tgt: float = mw_t.get(sn, 0.0)
			cur = move_toward(cur, tgt, _sm_dt * MW_RATE) if _sm_dt > 0.0 else tgt
			_mw[sn] = cur
			if cur > 0.001:
				any_mw = true
	_tw = 1.0 if ((_tw_base > 0.0 or any_mw) and not _tz) else 0.0
	# état de la pose = à quel point la voile est bordée (choquée = ARRÊT, bordée = PLANING)
	var plk_t := smoothstep(0.15, 0.7, _sheet_pose) * _plane if on_board else 0.0
	# 16 déc. : dans l'eau et au waterstart, pose de planing tout du long (remi 12 déc.) ; avant,
	# elle repassait en ARRÊT dans l'eau puis revenait en PLANING au départ (le corps basculait)
	if on_board and _man == "ws":
		plk_t = 1.0
	if not _plk_init:
		_plk_init = true
		_plk = plk_t
	elif _sm_dt > 0.0:
		_plk = move_toward(_plk, plk_t, _sm_dt * PLK_RATE * (0.5 + absf(plk_t - _plk)))
	_tk = smoothstep(0.0, 1.0, _plk)
	_bp = Tuning.body_blend(_tk, _tune_w)
	if nat_pose:
		var mine := _bp
		_bp = Tuning.BODY_G_DEFAULTS.duplicate()
		var bl: Dictionary = Tuning.BODY_DEFAULTS["lent"]
		var bpl: Dictionary = Tuning.BODY_DEFAULTS["planing"]
		for bk in bl:
			_bp[bk] = lerpf(float(bl[bk]), float(bpl.get(bk, bl[bk])), clampf(_tk, 0.0, 1.0))
		# mains, tête, waterstart et curseurs NATUREL : ceux du joueur
		for mk in mine:
			var ms := String(mk)
			if ms.begins_with("hg_") or ms.begins_with("nat_") or ms.begins_with("head_") or ms.begins_with("ws_"):
				_bp[mk] = mine[mk]
	var st_t := _stand_t if on_board and _tune_w == 0 else 0.0
	if _sm_dt > 0.0 and _sm_init:
		_st_w = move_toward(_st_w, st_t, STAND_RATE * _sm_dt)
	else:
		_st_w = st_t
	_st_k = smoothstep(0.0, 1.0, _st_w) * (1.0 - _tk)
	PerfLog.e("r_tuning")
	# IA : chacune a sa posture (hauteur, buste, pieds, bras, harnais), tirée une fois
	_style_lean = 0.0
	for sk in _style:
		if sk == "harness_k":
			_bp[sk] = clampf(float(_bp.get(sk, 1.0)) * float(_style[sk]), 0.0, 1.0)
		elif sk == "torso_lean" and _tune_w == 0:
			_style_lean = deg_to_rad(float(_style[sk]))   # appliqué au buste lui-même, après les retouches F4
		else:
			_bp[sk] = float(_bp.get(sk, 0.0)) + float(_style[sk])
	_ge_step(on_board)
	_nav_life()
	if _ge_body > 0.0:
		match _ge:
			"voile":
				_style_lean -= deg_to_rad(3.0) * _ge_body
			"etire":
				_style_lean -= deg_to_rad(4.0) * _ge_body
			"visage", "signe":
				_style_lean -= deg_to_rad(3.0) * _ge_body
			"derriere", "montre":
				_style_lean -= deg_to_rad(5.0) * _ge_body     # il se redresse un peu
			"harnais":
				_style_lean -= deg_to_rad(7.0) * _ge_body
			"eau":
				_style_lean += deg_to_rad(GE_LEAN) * _ge_body
				_bp["hip_out"] = float(_bp.get("hip_out", 0.0)) + 0.1 * _ge_body
				_bp["leg_ext"] = float(_bp.get("leg_ext", 0.9)) - 0.06 * _ge_body
	# courbe du jibe planant avec « corps détaché » : la posture de courbe remplace la retouche, avec
	# le calcul qui suit la voile (sinon le corps reste au vent et les mains lâchent)
	# jusqu'à la fin du jibe : pendant le passage de la voile le corps doit rester près du mât
	_jibe_v2 = _man == "jibe" and (_jibe_v2 or _carve > 0.02)
	if _jibe_v2 and _tune_w == 0 and float(_bp.get("free_body", 0.0)) > 0.5:
		_bp["free_body"] = 0.0
		_bp["pose_v2"] = 1.0
	# courbe du jibe : le corps ne pend plus au vent, bras et jambes tendus, comme en navigation ;
	# il s'assied au-dessus de la planche, genoux et bras fléchis, buste presque droit
	if _carve > 0.001:
		for ck in CARVE_POSE:
			_bp[ck] = lerpf(float(_bp.get(ck, CARVE_POSE[ck])), float(CARVE_POSE[ck]), _carve)
		# racing : bas sur les jambes, bras tendus qui poussent la voile couchée
		_bp["leg_ext"] = float(_bp["leg_ext"]) - LAY_LEG * _lay * _carve
		_bp["arm_ext"] = lerpf(float(_bp["arm_ext"]), 0.97, _lay * _carve)
	# keyframes des manœuvres (F4 > KEYFRAMES) : écarts ajoutés aux règles du corps, mélangés
	# par les poids lissés des keyframes ; le calcul de pose fait le reste
	_kf_fwd = 0.0
	_kf_lean = 0.0
	_kfd = {}
	if any_mw and _tune_w == 0:
		var kd := Tuning.kf_blend(_mw)
		_kfd = kd
		for kk in kd:
			var dv := float(kd[kk])
			match kk:
				"torso_fwd":
					_kf_fwd = deg_to_rad(dv)
				"leg_ext":
					_bp[kk] = clampf(float(_bp[kk]) + dv, 0.45, 1.0)
				"arm_ext":
					_bp[kk] = clampf(float(_bp[kk]) + dv, 0.5, 1.0)
				"hip_back":
					_bp[kk] = clampf(float(_bp[kk]) + dv, -0.5, 1.5)
				"torso_lean":
					_bp[kk] = float(_bp[kk]) + dv
					_kf_lean = deg_to_rad(dv)
				_:
					if _bp.has(kk):
						_bp[kk] = float(_bp[kk]) + dv
	_line_a.visible = false
	_line_b.visible = false

	var s := _side
	_tack_step(s)
	var nose := Vector3(0.0, 0.0, -1.0)
	var legs := _m_thigh + _m_shin
	var arm := _m_uarm + _m_farm
	# waterstart : poids de la pose (elle remplace l'assise plus bas), phase gardée pendant la sortie
	var ws_on := _man == "ws" and on_board
	if ws_on:
		_ws_ph = _man_k
	if not on_board:
		_ws_w = 0.0
	elif ws_on and (_ws_w <= 0.0 or _sm_dt <= 0.0):
		_ws_w = 1.0      # on arrive dans l'eau à couvert du fondu au noir
		# sens de prise de la navigation, doigts sous le vent : choisi d'après le buste, qui pend ici sous le
		# tube, la main avant restait retournée, à 5 cm du tube pendant toute la sortie de l'eau
		_away = [Vector3(-s, 0.0, 0.0), Vector3(-s, 0.0, 0.0)]
		_away_new = [Vector3.ZERO, Vector3.ZERO]
		_gr_init = [false, false]
	else:
		_ws_w = move_toward(_ws_w, 1.0 if ws_on else 0.0, (4.0 if ws_on else WS_RATE_OUT) * _sm_dt)
	if _ws_w <= 0.0:
		_ws_ok = false
	var ws_k := smoothstep(0.0, 1.0, _ws_w)

	# --- 1. pieds -------------------------------------------------------------------------
	var ank: Array[Vector3] = []
	var fdirs: Array[Vector3] = []
	var fys: Array[Vector3] = []
	if on_board:
		# repère de la planche : elle peut être déplacée et inclinée sous le rider (wingfoil, F4 > PLANCHE)
		var deck_moved := _deck != Transform3D.IDENTITY
		var deck_inv := _deck.affine_inverse()
		for i in 2:
			var sole: Vector3 = _ff if i == 0 else _bf
			if deck_moved:
				sole = deck_inv * sole
			var fv := FRONT_FOOT_DIR if i == 0 else BACK_FOOT_DIR
			fv = fv.lerp(STAND_FRONT_DIR if i == 0 else STAND_BACK_DIR, _st_k)
			var fd := Vector3(-s * fv.x, 0.0, -fv.y).normalized()
			if _tack_w > 0.0:
				# les pieds tournent avec le corps, pointes vers le mât, un peu ouvertes
				var tl := _tack_left(_turn_angle())
				var td := (tl.cross(Vector3.UP) + tl * (0.3 if (i == 0) == (s < 0.0) else -0.3)).normalized()
				fd = _yaw_lerp(fd, td, _tack_w)
			if _wb_w > 0.0:
				fd = _yaw_lerp(fd, _wbd["dirs"][i], _wb_w)
			if _tuck_d < 0.05 and _wb_w <= 0.0:
				var gap := sole.y - (Gear.deck_y(sole.x, sole.z) + Gear.PAD_H + SOLE_GAP)
				if gap > 0.0:
					sole.y -= minf(gap, SOLE_SNAP)
			ank.append(sole + Vector3.UP * ANKLE_H - fd * ANKLE_BACK)
			fdirs.append(fd)
			fys.append(Vector3.UP)
		# pied avant toujours devant le pied arrière (sauf au virement, où ils passent devant le mât)
		if _man != "tack" and _tack_w <= 0.0 and _wb_w <= 0.0:
			var gap := ank[1].z - ank[0].z
			if gap < FEET_MIN_GAP:
				var fix := (FEET_MIN_GAP - gap) * 0.5
				ank[0].z -= fix
				ank[1].z += fix
		if deck_moved:
			for i in 2:
				ank[i] = _deck * ank[i]
				fdirs[i] = _deck.basis * fdirs[i]
				fys[i] = _deck.basis.y
		# waterstart : la jambe avant pend dans l'eau sous le corps, elle bat doucement, puis le pied
		# passe par-dessus le rail et se pose sur le pont
		if ws_k > 0.0 and _ws_ok and _ws_foot < 1.0:
			_ws_t += _sm_dt
			var u := _ws_foot
			var hang := _ws_pel + Vector3(s * WS_HANG.x, WS_HANG.y, WS_HANG.z)
			hang += Vector3(s * 0.4 * WS_KICK * sin(_ws_t * 2.3 + 1.0), 0.3 * WS_KICK * sin(_ws_t * 3.1), WS_KICK * sin(_ws_t * 2.7)) * (1.0 - u)
			var on_deck := ank[0]
			var a_w := Vector3(lerpf(hang.x, on_deck.x, smoothstep(0.3, 1.0, u)), lerpf(hang.y, on_deck.y, smoothstep(0.0, 0.8, u)), lerpf(hang.z, on_deck.z, smoothstep(0.1, 1.0, u)))
			a_w.y += WS_STEP_LIFT * sin(PI * u)
			ank[0] = ank[0].lerp(a_w, ws_k)
			# pied dans le prolongement du tibia tant qu'il est dans l'eau
			var w_f := ws_k * (1.0 - smoothstep(0.35, 0.95, u))
			fdirs[0] = fdirs[0].lerp(Vector3(-s * 0.2, -0.72, -0.66), w_f).normalized()
			fys[0] = fys[0].lerp(Vector3(-s * 0.1, 0.66, -0.74), w_f).normalized()
	else:
		for i in 2:
			var ft := _rx(_foot[i])
			var fy := ft.basis.y.normalized()
			var fd := -ft.basis.z.normalized()
			var sole := ft.origin - fy * FOOT_H + fd * FOOT_FWD
			ank.append(sole + fy * ANKLE_H - fd * ANKLE_BACK)
			fdirs.append(fd)
			fys.append(fy)
	if _tw > 0.0:
		for i in 2:
			var nm := "_av" if i == 0 else "_ar"
			ank[i] += _tune_t("pied" + nm)
			var rf := _tune_r("pied" + nm)
			fdirs[i] = (rf * fdirs[i]).normalized()
			fys[i] = (rf * fys[i]).normalized()

	# --- v2 (22 déc.) : en navigation le corps ne dépend plus des mains (hand_w = 0) ; en
	# manœuvre (waterstart, virement, jibe) et en wingfoil l'ancien calcul reste (hand_w = 1)
	var free_b0 := float(_bp.get("free_body", 0.0)) > 0.5
	var v2 := on_board and float(_bp.get("pose_v2", 1.0)) > 0.5 and _tune_w == 0
	var hw_t := 1.0
	# v2_man : les manœuvres (waterstart sorti de l'eau, virement, jibe) passent aussi par le
	# nouveau calcul ; dans l'eau (corps qui pend sous le wishbone) l'ancien reste
	var man_v2 := float(_bp.get("v2_man", 1.0)) > 0.5
	if free_b0 or (v2 and (_man == "" or man_v2)) or _air_w > 0.0:
		hw_t = 0.0
	if not _v2_init or _sm_dt <= 0.0:
		_v2_init = true
		_hand_w = hw_t
	else:
		_hand_w = move_toward(_hand_w, hw_t, _sm_dt * HAND_W_RATE)
	var hand_w := _hand_w if _wb_w < 1.0 else 0.0
	var x_len := float(_bp.get("seat_len", 0.5)) if v2 else float(_bp.get("harness_len", 0.5))
	var arms_on := not on_board or float(_bp.get("limb_arms", 1.0)) > 0.5
	var legs_on := not on_board or float(_bp.get("limb_legs", 1.0)) > 0.5
	var g_off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # v2 : retouche F4 de la main, ajoutée à la toute fin
	var g_snap: Array[float] = [0.0, 0.0]                      # 1 = main tenue sur le tube du wishbone
	var g_slid: Array[Vector3] = [Vector3.INF, Vector3.INF]    # v2 : prise glissée le long du tube (doigts)
	var foot_off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   # v2 : retouche F4 du pied, idem
	if v2 and _tw > 0.0:
		# le corps se calcule sur les pieds dans les straps ; la retouche du pied revient avant les jambes
		for i in 2:
			foot_off[i] = _tune_t("pied" + ("_av" if i == 0 else "_ar")) * (1.0 - hand_w)
			ank[i] -= foot_off[i]
	var lean_v := 0.0

	# --- mains : prises sur le wishbone (elles y glissent, données par le gréement) --------------
	var grip: Array[Vector3] = [_fh, _bh]
	var ragdoll := not on_board and not fall_limbs.is_empty()
	if ragdoll:
		grip = [fall_limbs["l"][0], fall_limbs["l"][1]]
	var boom_g: Array[Vector3] = [_fh, _bh]
	var boom_ax := _fh - _bh          # vers l'avant du wishbone (main avant)
	var boom_w := smoothstep(0.12, 0.3, boom_ax.length())   # mains trop proches (mât) : pas d'axe
	boom_ax = boom_ax.normalized() if boom_ax.length_squared() > 1e-6 else nose
	if _tw > 0.0:
		# remi : les mains restent SUR le wishbone ; le réglage les fait glisser le long du tube
		for i in 2:
			var nm := "_av" if i == 0 else "_ar"
			var off := _tune_t("main" + nm)
			# v2 / corps détaché : décalage libre dans les 3 axes (remi règle ses mains lui-même) ;
			# ancien calcul : la main glisse seulement le long du tube
			var off_s := boom_ax * off.dot(boom_ax) * boom_w + off * (1.0 - boom_w)
			grip[i] += off_s * hand_w
			g_off[i] = off * (1.0 - hand_w)

	# --- 2. bassin --------------------------------------------------------------------------
	var front_dir := _hflat(ank[0] - ank[1], nose)                  # pied arrière -> pied avant
	if not on_board:
		front_dir = _hflat(_rx(_thigh[0]).origin - _rx(_thigh[1]).origin, nose)
	var lft := (-s * front_dir).rotated(Vector3.UP, -s * deg_to_rad(float(_bp["hip_open"])))
	var pelvis: Vector3
	var tup: Vector3
	var t_max := deg_to_rad(float(_bp["torso_max"]))
	var hooked_k := float(_bp["harness_k"]) if (_hooked and on_board and _ha != _hb and not ws_on) else 0.0
	# 22 déc. : « corps détaché » (F4 > CORPS) : le bassin et le buste restent exactement où la
	# retouche les met ; seuls les pieds (jambes) les retiennent, les bras s'étirent vers les prises
	var free_b := float(_bp.get("free_body", 0.0)) > 0.5
	if free_b:
		hooked_k = 0.0
	var seat_k := hooked_k                                    # v2 : harnais résolu par _seat
	if v2 and hand_w < 0.5:
		hooked_k = 0.0                                        # plus de traction dans la boucle
	var line_mid := (_ha + _hb) * 0.5
	var hook_rel := _hook_rest - _rest[_idx["Hips"]].origin
	if on_board:
		# cible : entre les pieds, au vent ; hauteur par l'extension des jambes
		var e := maxf(float(_bp["leg_ext"]) - 0.34 * _crouch - _tuck_d / legs, 0.42)
		var pd := ank[0].lerp(ank[1], float(_bp["hip_back"]))
		pd.x += s * (float(_bp["hip_out"]) + 0.12 * _hang * _tk)
		var y_best := INF
		for i in 2:
			var joint_h := pd + (lft * (-s if i == 0 else s)) * HIP_JOINT.x
			var dh := Vector2(joint_h.x - ank[i].x, joint_h.z - ank[i].z).length()
			var r := e * legs
			y_best = minf(y_best, ank[i].y + sqrt(maxf(r * r - dh * dh, (0.4 * legs) * (0.4 * legs))) - HIP_JOINT.y)
		pd.y = y_best
		# retouche F4 du bassin : elle déplace la CIBLE ; jambes, harnais (qui ne fait que
		# tirer) et bras s'y adaptent (le buste se penche pour garder les mains au wishbone)
		pelvis = pd + _tune_t("bassin") * (hand_w if v2 else 1.0)
		# buste de base : penché au vent, en arrière en saut (bordé)
		var lean := deg_to_rad(float(_bp["torso_lean"]))
		lean_v = lean
		tup = Vector3.UP.rotated(Vector3.BACK, -s * lean)
		if _back > 0.0:
			tup = tup.rotated(Vector3.RIGHT, 0.55 * _back)
	else:
		# chute : pose du Rider procédural (vol, plongeon), membres résolus pareil ensuite
		pelvis = _rx(_pelvis_mi).origin
		tup = _rx(_torso_mi).basis.y.normalized()
		if ragdoll:
			pelvis = fall_limbs["pelvis"]
			tup = fall_limbs["up"]
	if on_board and _kf_fwd != 0.0:
		tup = tup.rotated(Vector3.RIGHT, -_kf_fwd).normalized()
	var tup0 := tup

	# boucle de contraintes (positions seulement, quelques passes)
	var wt: Array[Vector3] = [grip[0], grip[1]]
	line_error = 0.0
	if on_board:
		for _it in 6:
			var up_h := Vector3.UP.slerp(tup, 0.5).normalized()
			var rh := _basis_lu(up_h, lft)
			# a) bout de harnais : longueur fixe X entre le crochet et le milieu des attaches
			if hooked_k > 0.0:
				var hk := pelvis + rh * hook_rel
				var d := hk - line_mid
				# un bout tire, il ne pousse jamais : tendu à X quand le corps s'éloigne, sinon
				# rien (avant, il repoussait le bassin vers le bas : jambes pliées, accroupi)
				if d.length() > float(_bp["harness_len"]):
					var want := line_mid + d.normalized() * float(_bp["harness_len"])
					pelvis += (want - hk) * hooked_k
			# b) jambes : chaque hanche à portée de sa cheville, jamais écrasée
			for i in 2:
				var jt := pelvis + rh * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0))
				var dl := jt - ank[i]
				var ln := dl.length()
				if ln > legs * 0.995:
					pelvis -= dl / ln * (ln - legs * 0.995)
				elif ln < legs * 0.42 and ln > 1e-4:
					pelvis += dl / ln * (legs * 0.42 - ln)
			# c) buste : épaules à bras tendus des mains (cercle de solutions, on garde la plus
			#    proche du buste de base), inclinaison bornée
			for i in 2:
				wt[i] = grip[i] + Vector3.UP * WRIST_UP
			wt[1] = wt[1].lerp(wt[0], _bh_free)
			var wm := (wt[0] + wt[1]) * 0.5
			var half_h := (wt[0] - wt[1]).length() * 0.5
			var r_arm := sqrt(maxf(pow(arm * float(_bp["arm_ext"]), 2.0) - pow(half_h - M_SHOULDER_HALF, 2.0), 0.04))
			var dv := wm - pelvis
			var dd := dv.length()
			var t_arm := tup0
			var lack := 0.0
			if dd > 1e-4:
				var dn := dv / dd
				if dd >= TORSO_LEN + r_arm:
					t_arm = dn
					lack = dd - TORSO_LEN - r_arm
				elif dd > absf(r_arm - TORSO_LEN):
					var ca := clampf((TORSO_LEN * TORSO_LEN + dd * dd - r_arm * r_arm) / (2.0 * TORSO_LEN * dd), -1.0, 1.0)
					var pr := tup0 - dn * tup0.dot(dn)
					if pr.length_squared() < 1e-6:
						pr = Vector3.UP - dn * dn.y
					pr = pr.normalized()
					t_arm = (dn * ca + pr * sqrt(1.0 - ca * ca)).normalized()
			tup = tup0 if free_b else tup0.slerp(t_arm, hand_w).normalized()
			# bornes : pas plus de torso_max au vent, jamais penché sous le vent (vers la voile)
			var ang := tup.angle_to(Vector3.UP)
			if ang > t_max:
				var ax := Vector3.UP.cross(tup)
				if ax.length_squared() > 1e-8:
					tup = Vector3.UP.rotated(ax.normalized(), t_max)
			var lee := -tup.x * s
			if lee > 0.18:
				tup.x = -s * 0.18
				tup = tup.normalized()
			# mains hors de portée avec le buste borné : le corps avance vers le wishbone
			var sc := pelvis + tup * TORSO_LEN
			var miss := (wm - sc).length() - r_arm
			if (miss > 0.0 or lack > 0.0) and not free_b and hand_w > 0.0:
				pelvis += (wm - sc).normalized() * maxf(miss, 0.0) * (0.7 if hooked_k > 0.0 else 0.85) * hand_w
		if hooked_k > 0.0:
			var rh2 := _basis_lu(Vector3.UP.slerp(tup, 0.5), lft)
			line_error = absf((pelvis + rh2 * hook_rel).distance_to(line_mid) - float(_bp["harness_len"]))
		# retouche F4 du buste : appliquée après les contraintes (sinon la portée des bras l'annule)
		if _tw > 0.0:
			var bt := _tune_t("buste")
			if bt != Vector3.ZERO:
				tup = (tup * TORSO_LEN + bt).normalized()
		if _style_lean != 0.0:
			tup = tup.rotated(Vector3.BACK, -s * _style_lean).normalized()
		# wingfoil : bassin sorti au vent / reculé et buste penché, donnés par wing_mode
		# (repère du rider, x déjà signé par le bord) ; les jambes restent à portée des chevilles
		if _pel_add != Vector3.ZERO or _lean_add != 0.0:
			pelvis += _pel_add
			tup = tup.rotated(Vector3.BACK, -s * _lean_add).normalized()
			var rh3 := _basis_lu(Vector3.UP.slerp(tup, 0.5).normalized(), lft)
			# jambe trop courte : le bassin descend (il garde son écart au vent, genoux pliés)
			for i in 2:
				var jt3 := pelvis + rh3 * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0))
				var dh3 := Vector2(jt3.x - ank[i].x, jt3.z - ank[i].z).length()
				var lmax := legs * 0.995
				var y_ok := ank[i].y + sqrt(maxf(lmax * lmax - dh3 * dh3, (0.45 * legs) * (0.45 * legs)))
				if jt3.y > y_ok:
					pelvis.y -= jt3.y - y_ok
		# le bassin reste au-dessus de l'eau (sauf au waterstart) et du pont en saut
		var floor_y := (ank[0].y + ank[1].y) * 0.5 + legs * lerpf(0.5, 0.25, clampf(_tuck_d / 0.32, 0.0, 1.0))
		pelvis.y = maxf(pelvis.y, floor_y)

	# --- lissage (ressorts amortis critiques) ----------------------------------------------------
	# v2 : au changement de bord la cible du bassin saute d'un côté à l'autre (> 0,8 m) ; le
	# ressort doit porter le corps en douceur au lieu de se recaler d'un coup (téléportation)
	if not _sm_init or pelvis.distance_to(_sm_pel) > (2.2 if (v2 and hand_w < 1.0) else 0.8) or _sm_dt <= 0.0:
		_sm_init = true
		_sm_pel = pelvis
		_sm_pel_v = Vector3.ZERO
		_sm_tup = tup
		_sm_tup_v = Vector3.ZERO
	elif _sm_dt > 0.0:
		var wp := SM_PELVIS * (1.6 if not on_board else 1.0)
		var r1 := _spring_v(_sm_pel, _sm_pel_v, pelvis, wp, _sm_dt)
		_sm_pel = r1[0]
		_sm_pel_v = r1[1]
		var r2 := _spring_v(_sm_tup, _sm_tup_v, tup, 20.0 if ragdoll else SM_TORSO * (1.6 if not on_board else 1.0), _sm_dt)
		_sm_tup = r2[0]
		_sm_tup_v = r2[1]
	pelvis = _sm_pel - Vector3(0.0, _shake_y, 0.0)
	# remi 18 déc. : rider trop rigide -> le corps vit : balancement lent au vent / sous le vent,
	# jambes qui encaissent le clapot, buste qui suit la traction par à-coups
	if on_board and _life > 0.0 and _fall_kind == "":
		var lt := float(Time.get_ticks_msec()) * 0.001
		var lf := _life
		pelvis += Vector3(
			lf * (0.028 * sin(lt * 1.7) + 0.014 * sin(lt * 3.3 + 1.0)),
			lf * (0.02 * sin(lt * 1.9 + 0.5) - 0.022 * pow(sin(lt * 1.4), 2.0)),
			lf * 0.016 * sin(lt * 1.3 + 2.0))
	if on_board and _fall_kind == "" and SUPPLE > 0.0:
		_suspension(_sm_dt)
		var sw := SUPPLE * float(_bp.get("hg_supple", 1.0)) * clampf(0.35 + 0.65 * maxf(_life, 0.3), 0.0, 1.6)
		pelvis += Vector3(_sus_x, _sus_y, 0.0) * sw
		# les fesses vont aussi un peu en avant / arrière quand elles montent / descendent
		pelvis.z += _sus_yv * 0.03 * sw
		# amorti_a : le bassin suit le gréement filtré (il ne remonte pas avec la planche : les
		# jambes plient) ; vers le haut il est freiné, les jambes sont déjà tendues
		if absf(_iso_y) > 0.0005:
			var iy := _iso_y if _iso_y < 0.0 else _iso_y * 0.3
			pelvis += global_transform.basis.inverse() * Vector3(0.0, iy, 0.0)
	if _pump > 0.0 and on_board:
		pelvis += Vector3(s * 0.04, -0.035, 0.03) * _pump
	if _sm_tup.length_squared() > 1e-6:
		tup = _sm_tup.normalized()
	if on_board and _life > 0.0 and _fall_kind == "" and _sm_tup.length_squared() > 1e-6:
		var lt2 := float(Time.get_ticks_msec()) * 0.001
		tup = (_sm_tup + Vector3(_life * 0.07 * sin(lt2 * 1.1 + 0.3) + _life * 0.03 * sin(lt2 * 3.7), 0.0, _life * 0.06 * sin(lt2 * 1.9 + 1.0))).normalized()
	if on_board and _fall_kind == "" and SUPPLE > 0.0:
		# le buste suit le ressort : il monte / descend (tangage avant arrière) et balance à droite / gauche
		var sw2 := SUPPLE * float(_bp.get("hg_supple", 1.0)) * clampf(0.35 + 0.65 * maxf(_life, 0.3), 0.0, 1.6)
		var lt3 := float(Time.get_ticks_msec()) * 0.001
		tup = (tup + Vector3(_sus_x * 1.3 + 0.045 * sin(lt3 * 0.8 + 0.7) * _life, 0.0, _sus_yv * 0.16 + _sus_y * 0.7) * sw2).normalized()

	# wingfoil, figures : le corps est posé d'abord, les bras vont chercher les poignées (jamais l'inverse :
	# tiré par les mains, il passait à travers la wing). Les jambes gardent les pieds sur la planche.
	if _wb_w > 0.0 and on_board:
		pelvis = pelvis.lerp(_wbd["pelvis"], _wb_w)
		tup = tup.slerp(_wbd["up"], _wb_w).normalized()
		lft = _yaw_lerp(lft, Vector3.UP.cross(_wbd["face"]), _wb_w)
		var rh_w := _basis_lu(Vector3.UP.slerp(tup, 0.5).normalized(), lft)
		for _i in 3:
			for i in 2:
				var dl_w := pelvis + rh_w * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
				var ln_w := dl_w.length()
				if ln_w > legs * 0.985:
					pelvis -= dl_w / ln_w * (ln_w - legs * 0.985)

	var sway_p := pelvis - _sm_pel      # ce qui fait vivre le corps (houle, souplesse), rendu à la posture debout
	var sway_t := tup - _sm_tup.normalized() if _sm_tup.length_squared() > 1e-6 else Vector3.ZERO

	# --- v2 : assis dans le harnais (22 déc.) ------------------------------------------------------
	# Après le lissage : le bassin pivote au-dessus des pieds jusqu'à la distance X exacte du
	# wishbone (bout tendu : le corps se penche en arrière autant qu'il faut), le buste se met
	# dans la ligne des jambes. Rien ici ne dépend des mains.
	hand_off[0] = false
	hand_off[1] = false
	if v2 and not free_b and hand_w < 1.0:
		_hk_s = move_toward(_hk_s, seat_k, _sm_dt * HOOK_RATE) if _sm_dt > 0.0 else seat_k
		var sw := 1.0 - hand_w
		# changement de bord (jibe, virement) : l'assise s'efface le temps que le corps passe de
		# l'autre côté puis revient, au lieu de sauter d'un bord à l'autre en une image
		_side_s = move_toward(_side_s, s, _sm_dt * SIDE_RATE) if _sm_dt > 0.0 else s
		sw *= smoothstep(0.0, 0.7, absf(_side_s))
		var s_seat := 1.0 if _side_s >= 0.0 else -1.0     # l'assise reste de l'ancien côté jusqu'au passage
		var bl := clampf(float(_bp.get("body_line", 1.0)), 0.0, 1.0)
		var st_a := deg_to_rad(float(_bp.get("seat_torso", -12.0))) + _kf_lean
		var foot_m := (ank[0] + ank[1]) * 0.5
		var wm_s := (wt[0] + wt[1]) * 0.5
		var hh_s := (wt[0] - wt[1]).length() * 0.5
		var r_s := sqrt(maxf(pow(arm * clampf(float(_bp["arm_ext"]), 0.6, 0.99), 2.0) - pow(hh_s - M_SHOULDER_HALF, 2.0), 0.04))
		# bascule vers l'arrière de la planche (planing) : tout le corps pivote au-dessus des pieds
		var aft_a := deg_to_rad(float(_bp.get("seat_aft", 0.0))) * _tk
		var ax_s := _hflat(ank[0] - ank[1], Vector3.FORWARD)
		var lat_s := ax_s.cross(Vector3.UP)          # UP.rotated(lat_s, a > 0) part vers l'arrière
		if absf(aft_a) > 1e-4:
			pelvis = foot_m + (pelvis - foot_m).rotated(lat_s, aft_a)
		var t_cur := tup
		var p_cur := pelvis
		for _i in 3:
			var p_a := pelvis
			var p_h := pelvis
			# sans harnais : le corps pend au wishbone par les bras (épaules à bras tendus des mains)
			p_a = _seat(pelvis, t_cur * TORSO_LEN, wm_s, r_s, ank, s_seat)
			if _hk_s > 0.001:
				# accroché : crochet à la distance X du milieu des bouts
				p_h = _seat(pelvis, _basis_lu(Vector3.UP.slerp(t_cur, 0.5).normalized(), lft) * hook_rel, line_mid, x_len, ank, s_seat)
				# remi 22 déc. 22h29 : « quand je m'arrête depuis le planing je me soulève de 30 cm ».
				# À l'arrêt le gréement se redresse, le wishbone monte de 30 cm et le bout, de
				# longueur fixe, hissait le bassin avec lui (jambe tendue à fond) jusqu'au
				# décrochage, puis le corps retombait. Un bout ne soulève pas le rider : accroché,
				# le bassin ne monte jamais plus haut que pendu par les bras ou debout sur ses jambes.
				p_h.y = minf(p_h.y, maxf(pelvis.y, p_a.y) + SEAT_LIFT)
			p_cur = p_a.lerp(p_h, _hk_s)
			var ln := p_cur - foot_m
			var t_line := Vector3.UP
			if ln.length_squared() > 1e-6:
				t_line = Vector3.UP.slerp(ln.normalized(), bl).normalized()
			t_cur = _torso_clamp(t_line.rotated(Vector3.BACK, -s * st_a).rotated(lat_s, aft_a * (1.0 - bl)).rotated(Vector3.RIGHT, -_kf_fwd), t_max, s)
			# remi 22 déc. 21h53 : « pourquoi les bras sont pas tendus ? ». Accroché, le bout fixe le
			# bassin et rien ne tendait les bras (le curseur « Bras tendus » ne jouait que sans
			# harnais). Le buste se penche maintenant en arrière (ou revient) autour du bassin
			# jusqu'à ce que les épaules soient à « Bras tendus » des mains.
			var sa_k := clampf(float(_bp.get("seat_arms", 1.0)), 0.0, 1.0) * _hk_s
			if sa_k > 0.001:
				var to_a := wm_s - p_cur
				var dd_a := to_a.length()
				if dd_a > 1e-4:
					t_cur = t_cur.slerp(_torso_reach(to_a / dd_a, dd_a, r_s, t_cur), sa_k).normalized()
		# courbe du jibe : genoux toujours fléchis ; le bassin revient vers les pieds, le buste et les
		# bras prennent le reste de la distance (juste après)
		if _carve > 0.001:
			var rh_c := _basis_lu(Vector3.UP.slerp(t_cur, 0.5).normalized(), lft)
			var l_max := legs * lerpf(0.995, CARVE_LEG_MAX - LAY_LEG * _lay, _carve)
			for _i in 2:
				for i in 2:
					var dl_c := p_cur + rh_c * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
					var ln_c := dl_c.length()
					if ln_c > l_max:
						p_cur -= dl_c / ln_c * (ln_c - l_max)
		# retouche F4 du buste : après l'assise (elle ne déplace pas le bassin) et AVANT la portée
		# des bras : une retouche extrême ne peut plus arracher les mains du wishbone
		if _tw > 0.0:
			var bt2 := _tune_t("buste")
			if bt2 != Vector3.ZERO:
				t_cur = (t_cur * TORSO_LEN + bt2).normalized()
		if _style_lean != 0.0:
			t_cur = t_cur.rotated(Vector3.BACK, -s * _style_lean).normalized()
		# mains cramponnées : si une prise est hors de portée du bras, le BUSTE seul se penche
		# vers le wishbone, juste assez pour que l'épaule l'atteigne (le bassin et les jambes ne
		# bougent pas, et la retouche F4 des mains n'entre pas dans ce calcul). Une seule
		# inconnue (la part de rotation), cherchée par dichotomie : pas de saut.
		var gr_k := clampf(float(_bp.get("seat_reach", 1.0)), 0.0, 1.0)
		if gr_k > 0.0 and arms_on:
			var reach_s := arm * 0.93 + SLIDE_PALM
			var lat_c := lft - t_cur * lft.dot(t_cur)
			lat_c = lat_c.normalized() if lat_c.length_squared() > 1e-6 else lft
			var far := func(tq: Vector3) -> float:
				var worst := -INF
				for kk in 2:
					var shp := p_cur + tq * TORSO_LEN + lat_c * (M_SHOULDER_HALF * (-s if kk == 0 else s))
					worst = maxf(worst, shp.distance_to(grip[kk]) - reach_s - (_ge_hand if kk == 1 else 0.0))
				return worst
			if far.call(t_cur) > 0.0:
				var to_w := wm_s - p_cur
				if to_w.length_squared() > 1e-6:
					var t_goal := to_w.normalized()
					var lo_g := 0.0
					var hi_g := 1.0
					if far.call(t_goal) > 0.0:
						lo_g = 1.0
					else:
						for _i in 10:
							var mg := (lo_g + hi_g) * 0.5
							if far.call(t_cur.slerp(t_goal, mg).normalized()) > 0.0:
								lo_g = mg
							else:
								hi_g = mg
						lo_g = hi_g
					t_cur = t_cur.slerp(t_goal, lo_g * gr_k).normalized()
		pelvis = pelvis.lerp(p_cur, sw)
		tup = tup.slerp(t_cur, sw).normalized()
		if _tw > 0.0:
			pelvis += _tune_t("bassin") * sw
		# les pieds restent dans les straps : hanches à portée des chevilles
		var rh_s := _basis_lu(Vector3.UP.slerp(tup, 0.5).normalized(), lft)
		for _i in 2:
			for i in 2:
				var jt_s := pelvis + rh_s * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0))
				var dl_s := jt_s - ank[i]
				var ln_s := dl_s.length()
				if ln_s > legs * 0.995:
					pelvis -= dl_s / ln_s * (ln_s - legs * 0.995)
		if _hk_s > 0.5:
			line_error = absf((pelvis + rh_s * hook_rel).distance_to(line_mid) - x_len)
	else:
		_hk_s = 0.0

	# vitesse du wishbone (sans la hauteur) : le corps recule en même temps que la voile vient au vent
	var wm_now := (wt[0] + wt[1]) * 0.5
	if _sm_dt > 0.0 and _st_wm != Vector3.INF:
		var wv_n := ((wm_now - _st_wm) / _sm_dt * Vector3(1.0, 0.0, 1.0)).limit_length(1.0)
		_st_wv = _st_wv.lerp(wv_n, 1.0 - exp(-10.0 * _sm_dt))
		var av_n := ((wt[1] - wt[0] - _st_ax) / _sm_dt * Vector3(1.0, 0.0, 1.0)).limit_length(1.0)
		_st_av = _st_av.lerp(av_n, 1.0 - exp(-10.0 * _sm_dt))
	else:
		_st_wv = Vector3.ZERO
		_st_av = Vector3.ZERO
	_st_wm = wm_now
	_st_ax = wt[1] - wt[0]

	# --- debout à l'arrêt ---------------------------------------------------------------------------
	if _st_k > 0.0:
		lft = _yaw_lerp(lft, _hflat(-s * boom_ax, lft), STAND_SAIL_HIP * boom_w * _st_k)
		var st: Array = _stand_pose(s, ank, wt, legs, arm)
		if not _st_ok or _sm_dt <= 0.0:
			_st_ok = true
			_st_pel = st[0]
			_st_tup = st[1]
			_st_pel_v = Vector3.ZERO
			_st_tup_v = Vector3.ZERO
		else:
			var sp := _spring_v(_st_pel, _st_pel_v, st[0], STAND_SPRING, _sm_dt)
			_st_pel = sp[0]
			_st_pel_v = sp[1]
			var su := _spring_v(_st_tup, _st_tup_v, st[1], STAND_SPRING, _sm_dt)
			_st_tup = su[0]
			_st_tup_v = su[1]
		pelvis = pelvis.lerp(_st_pel + sway_p, _st_k)
		tup = tup.slerp((_st_tup.normalized() + sway_t).normalized(), _st_k).normalized()
		# jambes à portée pendant les pas
		var rh_t := _basis_lu(Vector3.UP.slerp(tup, 0.5).normalized(), lft)
		for _i in 2:
			for i in 2:
				var dl_t := pelvis + rh_t * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
				var ln_t := dl_t.length()
				if ln_t > legs * 0.995:
					pelvis -= dl_t / ln_t * (ln_t - legs * 0.995)
	else:
		_st_ok = false

	# --- windfoil en vol : debout sur la planche, vers l'avant ----------------------------------------
	var foil_t := _foil_t if (on_board and _man == "" and _tune_w == 0 and _air_t <= 0.0) else 0.0
	_foil_w = move_toward(_foil_w, foil_t, FOIL_W_RATE * _sm_dt) if _sm_dt > 0.0 else foil_t
	var foil_k := smoothstep(0.0, 1.0, _foil_w) * (1.0 - _tack_w) * (1.0 - _carve) * (1.0 - air_k) if on_board else 0.0
	# distance mini buste / tête - wishbone : le haut du corps ne traverse jamais le tube
	boom_push = 0.0
	if on_board and boom_w > 0.0:
		var ga: Vector3 = boom_g[0]
		var gb: Vector3 = boom_g[1]
		var ext_ab := (gb - ga) * 0.15
		ga -= ext_ab
		gb += ext_ab
		var pushv := Vector3.ZERO
		for j in 3:
			var hgt: float = [0.55, 1.0, 1.35][j]
			var dmin: float = [BOOM_MIN_CHEST, BOOM_MIN_CHEST, BOOM_MIN_HEAD][j]
			var pt := pelvis + pushv + tup * (TORSO_LEN * hgt)
			var ab := gb - ga
			var u := clampf((pt - ga).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			var dvb := pt - (ga + ab * u)
			var dl := dvb.length()
			if dl < dmin:
				pushv += (dvb / dl if dl > 1e-4 else Vector3(s, 0.0, 0.0)) * (dmin - dl)
		var side_k := 1.0 if v2 and hand_w < 1.0 else smoothstep(0.0, 0.03, _st_k)   # posture debout : idem
		if side_k > 0.0:
			# v2 : le corps sort du tube toujours du même côté (au vent, à l'horizontale) et la
			# poussée s'annule en douceur au bord : avant, sa direction suivait le point le plus
			# proche et basculait d'une image à l'autre (saut du bassin de plusieurs cm)
			var ab2 := gb - ga
			var abn := ab2.normalized()
			var wv := Vector3(s, 0.0, 0.0) - abn * (abn.x * s)
			var push2 := 0.0
			if wv.length_squared() > 1e-4:
				wv = wv.normalized()
				for j in 3:
					var hgt2: float = [0.55, 1.0, 1.35][j]
					var dmin2: float = [BOOM_MIN_CHEST, BOOM_MIN_CHEST, BOOM_MIN_HEAD][j]
					var pt2 := pelvis + wv * push2 + tup * (TORSO_LEN * hgt2)
					var u2 := clampf((pt2 - ga).dot(ab2) / maxf(ab2.length_squared(), 1e-6), 0.0, 1.0)
					var dv2 := pt2 - (ga + ab2 * u2)
					var along := dv2.dot(wv)
					var ql := (dv2 - wv * along).length()
					if ql < dmin2:
						var need := (sqrt(dmin2 * dmin2 - ql * ql) - along) * clampf((dmin2 - ql) / 0.05, 0.0, 1.0)
						if need > 0.0:
							push2 += need
			# poussée bornée en vitesse : elle n'apparaît ni ne disparaît d'un coup
			_push_s = move_toward(_push_s, push2, PUSH_SPEED * _sm_dt) if _sm_dt > 0.0 else push2
			pushv = pushv.lerp(pushv * hand_w + wv * _push_s * (1.0 - hand_w), side_k)
		if pushv != Vector3.ZERO:
			pelvis += pushv * boom_w
			boom_push = pushv.length()

	# remi 26 déc. : jamais le corps collé au wishbone. Distance mini tenue en permanence, à l'arrêt,
	# au planing et entre les deux : les épaules reculent, le bassin suit, les pieds ne bougent pas
	var gap_t := Vector3.ZERO
	if on_board and boom_w > 0.0 and _st_w > 0.0 and _tack_w < 1.0:
		var g_ax := boom_g[1] - boom_g[0]
		var g_a := boom_g[0] - g_ax * 0.5
		var g_l := g_ax * 2.0
		var g_n := Vector3(-g_ax.z, 0.0, g_ax.x)
		# côté du rider : au vent et vers l'arrière. Au vent seul ne suffit pas : voile grande ouverte, le
		# wishbone est en travers et le corps partait parfois devant lui
		if g_n.x * s + g_n.z < 0.0:
			g_n = -g_n
		if g_n.length_squared() > 1e-4:
			g_n = g_n.normalized()
			var g_need := 0.0
			# bras à bout de portée (wishbone haut sur une vague) : ce recul en plus s'efface
			_gap_free = move_toward(_gap_free, 1.0 - smoothstep(0.0, 0.04, _reach_need), 3.0 * _sm_dt)
			var g_sh := GAP_SHEET * smoothstep(0.05, 0.5, _sheet_pose) * _st_k * _gap_free
			for q: Vector2 in [Vector2(0.55, GAP_CHEST), Vector2(1.0, GAP_CHEST), Vector2(1.35, GAP_HEAD)]:
				var g_p := pelvis + tup * (TORSO_LEN * q.x)
				var g_u := clampf((g_p - g_a).dot(g_l) / maxf(g_l.length_squared(), 1e-6), 0.0, 1.0)
				var g_d := g_p - (g_a + g_l * g_u) - (_st_wv + _st_av * (g_u * 2.0 - 1.0)) * STAND_LEAD * 0.8
				var g_al := g_d.dot(g_n)
				var g_q := (g_d - g_n * g_al).length()
				var g_r := q.y + g_sh
				if g_q < g_r:
					g_need = maxf(g_need, (sqrt(g_r * g_r - g_q * g_q) - g_al) / lerpf(GAP_HIP, 1.0, q.x))
			# épaules en face des mains : décalées le long du tube, un bras se tend à fond et la prise
			# ramenait tout le corps contre le wishbone
			var g_h := Vector3(g_ax.x, 0.0, g_ax.z).normalized()
			var g_lat := (pelvis + tup * TORSO_LEN - (boom_g[0] + boom_g[1]) * 0.5 - (_st_wv * STAND_LEAD * 0.8)).dot(g_h)
			if _sm_dt > 0.0 and _g.size() > 0:
				# un bras tendu, l'autre plié : le corps glisse vers la main du bras tendu
				var g_f := "Right" if s > 0.0 else "Left"
				var g_b := "Left" if s > 0.0 else "Right"
				var g_df := _g[_idx[g_f + "Arm"]].origin.distance_to(_g[_idx[g_f + "Hand"]].origin) - _g[_idx[g_b + "Arm"]].origin.distance_to(_g[_idx[g_b + "Hand"]].origin)
				_gap_lat = clampf(_gap_lat + (g_df if _ge_hand <= 0.0 else 0.0) * (1.0 - exp(-GAP_LAT_RATE * _sm_dt)), -0.2, 0.2)
			g_lat += _gap_lat
			var g_sl := -g_h * clampf(g_lat - clampf(g_lat, -GAP_LAT, GAP_LAT), -0.3, 0.3) * smoothstep(0.0, 0.4, _st_k)
			gap_t = (g_n * minf(g_need, 0.6) + g_sl) * boom_w * smoothstep(0.0, 1.0, _st_w) * (1.0 - _tack_w)
	if _sm_dt > 0.0:
		var g_sp := _spring_v(_gap, _gap_v, gap_t, GAP_SPRING, _sm_dt)
		_gap = g_sp[0]
		_gap_v = g_sp[1]
	else:
		_gap = gap_t
		_gap_v = Vector3.ZERO
	if _gap.length_squared() > 1e-8:
		var g_top := pelvis + tup * TORSO_LEN + _gap
		pelvis += _gap * GAP_HIP
		tup = (g_top - pelvis).normalized()
		var g_rh := _basis_lu(Vector3.UP.slerp(tup, 0.5).normalized(), lft)
		for _i in 2:
			for i in 2:
				var g_dl := pelvis + g_rh * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
				var g_ln := g_dl.length()
				if g_ln > legs * 0.99:
					pelvis -= g_dl / g_ln * (g_ln - legs * 0.99)

	# remi 14 déc. : buste écarté du wishbone quand les bras sont trop pliés (appris d'une image
	# à l'autre par la boucle des épaules exactes plus bas), borné à torso_max + 15°
	if free_b or hand_w <= 0.0:
		_lean_fix = Vector3.ZERO
	if signf(s) != _lean_side:
		_lean_side = signf(s)
		_lean_fix = Vector3(-_lean_fix.x, _lean_fix.y, _lean_fix.z)
		_lean_s = Vector3(-_lean_s.x, _lean_s.y, _lean_s.z)
	if _sm_dt > 0.0:
		_lean_s = _lean_s.move_toward(_lean_fix, LEAN_SPEED * _sm_dt)
	else:
		_lean_s = _lean_fix
	if on_board and _lean_s != Vector3.ZERO:
		var tl := (tup * TORSO_LEN + _lean_s).normalized()
		var lim := t_max + deg_to_rad(15.0)
		if tl.angle_to(Vector3.UP) > lim:
			var axl := Vector3.UP.cross(tl)
			if axl.length_squared() > 1e-8:
				tl = Vector3.UP.rotated(axl.normalized(), lim)
		tup = tl
	elif not on_board:
		_lean_fix = Vector3.ZERO
		_lean_s = Vector3.ZERO

	# remi 13 déc. : les mains ne quittent JAMAIS le wishbone. Après le lissage et le harnais,
	# si les épaules sont hors de portée des prises, le corps avance vers elles (priorité aux
	# mains ; le bout de harnais reste alors un peu plus court que X, line_error le mesure).
	if on_board:
		var wm2 := (wt[0] + wt[1]) * 0.5
		var hh2 := (wt[0] - wt[1]).length() * 0.5
		var r_full := sqrt(maxf(pow(arm * REACH_MAX, 2.0) - pow(hh2 - M_SHOULDER_HALF, 2.0), 0.04))
		var sc2 := pelvis + tup * TORSO_LEN
		var miss2 := (wm2 - sc2).length() - r_full
		# 14 déc. : seulement si le buste n'est pas déjà penché par _lean_fix (le modèle approché
		# le croyait alors hors de portée et ramenait tout le corps vers la voile) ; la boucle des
		# épaules exactes plus bas garde de toute façon les mains sur le tube
		if miss2 > 0.0 and _lean_fix == Vector3.ZERO and not free_b and hand_w > 0.0:
			var mv := (wm2 - sc2).normalized() * miss2 * hand_w * (1.0 - _wb_w)
			pelvis += mv
			_sm_pel += mv
		if hooked_k > 0.0:
			var rh3 := _basis_lu(Vector3.UP.slerp(tup, 0.5), lft)
			line_error = absf((pelvis + rh3 * hook_rel).distance_to(line_mid) - float(_bp["harness_len"]))

	# --- adversaires au planing : pendus au harnais, jambes et bras tendus --------------------------
	var hang_t := _tk if (on_board and not _style.is_empty() and _man == "" and _tune_w == 0 and _air_t <= 0.0 and _foil_t <= 0.0 and _pel_add == Vector3.ZERO) else 0.0
	# windfoil en vol, joueur compris (remi 1er janv. : « bras tendus, corps en arrière ») : même posture gainée
	hang_t = maxf(hang_t, foil_t)
	_ah_w = move_toward(_ah_w, hang_t, AH_RATE * _sm_dt) if _sm_dt > 0.0 else hang_t
	var hang_k := smoothstep(0.0, 1.0, _ah_w) * (1.0 - _tack_w) * (1.0 - _carve) * (1.0 - air_k) * (1.0 - _jb_hang) * (1.0 - ws_k) if on_board else 0.0
	if hang_k > 0.001:
		var ho: Array = _ai_hang(s, ank, grip, legs, arm, lft, nose, foil_k)
		pelvis = pelvis.lerp(ho[0] + (sway_p * 0.35).limit_length(0.03), hang_k)
		tup = tup.slerp((ho[1] + sway_t * 0.5).normalized(), hang_k).normalized()
		var h_rh := _basis_lu(Vector3.UP.slerp(tup, 0.5).normalized(), lft)
		for _i in 2:
			for i in 2:
				var h_dl := pelvis + h_rh * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
				var h_ln := h_dl.length()
				if h_ln > legs * 0.99:
					pelvis -= h_dl / h_ln * (h_ln - legs * 0.99)

	# --- virement : tour du mât ------------------------------------------------------------------
	# Remplace l'assise de navigation : le bassin suit un arc autour du mât, par l'avant, debout,
	# face au mât. L'angle ne dépend que de la phase, pas du bord : rien ne saute quand il change.
	if _tack_w > 0.0:
		var ta := _turn_angle()
		var tl2 := _tack_left(ta)
		var tf := tl2.cross(Vector3.UP)
		var jb_turn := _turn_jibe()
		var tp := _tack_mast(0.95) - tf * TACK_R
		if jb_turn:
			# jibe : demi-tour derrière le mât, au-dessus des pieds qui changent, à portée du mât
			# à longueur de bras du mât, jamais collé à lui (remi 26 déc.) : le bassin suit le mât de côté
			# (la planche gîte, le mât penche dans son repère) et reste JIBE_D derrière lui
			var mm := _tack_mast(1.2)
			tp = Vector3(mm.x - tf.x * JIBE_R, tp.y, mm.z + JIBE_D - JIBE_AFT * sin(ta))
		var ty := INF
		for i in 2:
			var jh := tp + tl2 * (HIP_JOINT.x if (i == 0) == (s < 0.0) else -HIP_JOINT.x)
			var dh := Vector2(jh.x - ank[i].x, jh.z - ank[i].z).length()
			ty = minf(ty, ank[i].y + sqrt(maxf(pow((JIBE_LEG if jb_turn else TACK_LEG) * legs, 2.0) - dh * dh, pow(0.5 * legs, 2.0))) - HIP_JOINT.y)
		tp.y = ty
		pelvis = pelvis.lerp(tp, _tack_w)
		tup = tup.slerp((Vector3.UP + tf * (JIBE_LEAN if jb_turn else -0.06)).normalized(), _tack_w).normalized()
		lft = _yaw_lerp(lft, tl2, _tack_w)

	# --- jibe : jamais collé au gréement (remi 26 déc.) ---------------------------------------------
	# Pendant le passage de la voile et jusqu'à ce qu'elle soit bordée, le corps pend à ses deux
	# prises : épaules à longueur de bras, buste droit, du côté libre (derrière le mât tant que les
	# mains y sont, puis en travers du wishbone, au vent). Le corps recule donc en même temps que la
	# voile vient : avant, il visait une place fixe, les bras trop courts le ramenaient contre le mât
	# puis le wishbone lui passait au ras du visage.
	if _jb_hang > 0.0 and on_board and arms_on and not _tack.is_empty():
		var tfj := _tack_left(_turn_angle()).cross(Vector3.UP)
		var wmj := (wt[0] + wt[1]) * 0.5
		var mj := _tack_mast(wmj.y)
		# côté libre : derrière le mât quand le wishbone pointe vers l'avant, sinon en travers de lui,
		# du côté où sont les pieds (jamais le long du tube)
		var dj := Vector3(-tfj.x * JIBE_R, 0.0, JIBE_D).normalized()
		var bmj: Vector3 = _tack.get("boom", Vector3.ZERO)
		bmj.y = 0.0
		if bmj.length_squared() > 1e-4:
			bmj = bmj.normalized()
			var nj := Vector3(bmj.z, 0.0, -bmj.x)
			if (nj.x * -tfj.x if absf(tfj.x) > 0.05 else nj.z) < 0.0:
				nj = -nj
			dj = dj.lerp(nj, smoothstep(-0.2, 0.5, bmj.z)).normalized()
		var hhj := (wt[0] - wt[1]).length() * 0.5
		var rj := sqrt(maxf(pow(arm * JIBE_ARM, 2.0) - pow(maxf(hhj - M_SHOULDER_HALF, 0.0), 2.0), 0.04))
		# le corps est une ligne droite des pieds aux épaules, penchée à l'opposé du gréement juste
		# assez pour tendre les bras : il se pend au wishbone au lieu de se glisser dessous
		var fmj := (ank[0] + ank[1]) * 0.5
		var hpj := sqrt(maxf(pow(JIBE_LEG * legs, 2.0) - pow(Vector2(ank[0].x - ank[1].x, ank[0].z - ank[1].z).length() * 0.5, 2.0), pow(0.5 * legs, 2.0))) - HIP_JOINT.y
		# épaules à la fois au bout des jambes (sphère autour des pieds) et au bout des bras (sphère
		# autour des prises) : sur le cercle commun, le point le plus loin du côté libre
		var lj := hpj + TORSO_LEN
		var nfj := wmj - fmj
		var dfm := nfj.length()
		nfj /= maxf(dfm, 0.01)
		var upj := Vector3.UP
		if dfm >= lj + rj:
			upj = nfj                       # prises trop loin : penché droit vers elles
		elif dfm > absf(lj - rj):
			var aj := (lj * lj - rj * rj + dfm * dfm) / (2.0 * dfm)
			var ej := dj - nfj * dj.dot(nfj)
			if ej.length_squared() < 1e-6:
				ej = Vector3.BACK - nfj * nfj.z
			upj = (nfj * aj + ej.normalized() * sqrt(maxf(lj * lj - aj * aj, 0.0))).normalized()
		else:
			upj = (Vector3.UP + dj * tan(JIBE_HANG_MAX)).normalized()
		# jamais plus penché que JIBE_HANG_MAX par rapport au pont
		var tlj := upj.angle_to(Vector3.UP)
		if tlj > JIBE_HANG_MAX:
			upj = Vector3.UP.slerp(upj, JIBE_HANG_MAX / tlj).normalized()
		var pj := fmj + upj * hpj
		_jb_free = dj
		pelvis = pelvis.lerp(pj, _jb_hang)
		tup = tup.slerp(upj, _jb_hang).normalized()

	# --- waterstart : sorti de l'eau par la voile (remi 26 déc.) -------------------------------------
	# Remplace l'assise : le corps pend à ses deux prises, bras tendus, et la jambe arrière ramène la
	# planche sous lui avant de pousser. Une fois debout, fondu vers la posture de navigation.
	if ws_k > 0.0 and arms_on:
		var wp: Array = _ws_pose(s, ank, wt, legs, arm)
		if not _ws_ok or _sm_dt <= 0.0:
			_ws_ok = true
			_ws_pel = wp[0]
			_ws_tup = wp[1]
			_ws_pel_v = Vector3.ZERO
			_ws_tup_v = Vector3.ZERO
		else:
			var w_sp := _spring_v(_ws_pel, _ws_pel_v, wp[0], WS_SPRING, _sm_dt)
			_ws_pel = w_sp[0]
			_ws_pel_v = w_sp[1]
			var w_su := _spring_v(_ws_tup, _ws_tup_v, wp[1], WS_SPRING, _sm_dt)
			_ws_tup = w_su[0]
			_ws_tup_v = w_su[1]
		# dans l'eau le corps flotte : il monte et descend un peu avec le clapot
		var w_bob := Vector3(0.0, 0.025 * sin(_ws_t * 1.7), 0.0) * (1.0 - smoothstep(0.0, 0.3, _ws_ph))
		var w_pel := _ws_pel + w_bob - _ws_ad * _ws_fix
		var w_up := _ws_tup.normalized()
		# jamais collé au wishbone (remi 26 déc.) : tête et buste à distance du tube, le corps s'en écarte
		# au vent, à vitesse bornée
		var w_ab := boom_g[1] - boom_g[0]
		var w_a := boom_g[0] - w_ab * 0.5
		w_ab *= 2.0
		var w_dir := Vector3(s, -0.25, 0.0) - w_ab.normalized() * (w_ab.normalized().x * s)
		var w_need := 0.0
		if w_dir.length_squared() > 1e-4 and boom_w > 0.0:
			w_dir = w_dir.normalized()
			for q: Vector2 in [Vector2(1.0, WS_CLEAR_BODY), Vector2(1.5, WS_CLEAR_HEAD)]:
				var w_p := w_pel + w_up * (TORSO_LEN * q.x)
				if q.x > 1.2 and _g.size() > 0 and _sm_dt > 0.0:
					# la vraie tête (image d'avant, écart déjà appliqué compris) : le regard et le buste la déplacent
					w_p = _g[_idx["Head"]].origin + Vector3(0.0, 0.08, 0.0) - w_dir * _ws_push
				var w_d := w_p - (w_a + w_ab * clampf((w_p - w_a).dot(w_ab) / maxf(w_ab.length_squared(), 1e-6), 0.0, 1.0))
				var w_al := w_d.dot(w_dir)
				var w_q := (w_d - w_dir * w_al).length()
				if w_q < q.y:
					w_need = maxf(w_need, sqrt(q.y * q.y - w_q * w_q) - w_al)
		_ws_push = move_toward(_ws_push, clampf(w_need, 0.0, 0.3), 1.2 * _sm_dt) if _sm_dt > 0.0 else clampf(w_need, 0.0, 0.3)
		w_pel += w_dir * _ws_push
		pelvis = pelvis.lerp(w_pel, ws_k)
		tup = tup.slerp(w_up, ws_k).normalized()
		lft = _yaw_lerp(lft, wp[2], ws_k)

	var mir_s := Vector3(s, 1.0, 1.0)
	var grab_k := smoothstep(0.0, 1.0, _air_hand) * air_k   # corps replié vers le footstrap arrière
	# --- saut : pendu sous le wishbone -------------------------------------------------------------
	# Les mains tiennent le corps : épaules à bras tendus sous les prises, bassin sous les épaules,
	# à la longueur de jambes voulue des chevilles. Les curseurs F4 des étapes SAUT agissent ici.
	if on_board and air_k > 0.0:
		var a_wm := ((wt[0] + wt[1]) * 0.5).lerp(wt[0], 0.6 * _air_hand)
		var a_hh := (wt[0] - wt[1]).length() * 0.5
		var a_arm := arm * clampf(AIR_ARM + float(_kfd.get("arm_ext", 0.0)), 0.5, 0.99)
		var a_r := sqrt(maxf(a_arm * a_arm - pow(a_hh - M_SHOULDER_HALF, 2.0), 0.04))
		# les épaules du squelette ne tombent pas pile sur la ligne calculée : écart mesuré et rendu
		if _sm_dt > 0.0 and _air_w > 0.3 and _g.size() > 0:
			var a_el := _g[_idx["LeftArm"]].origin.distance_to(_g[_idx["LeftHand"]].origin)
			var a_er := _g[_idx["RightArm"]].origin.distance_to(_g[_idx["RightHand"]].origin)
			var a_ext := lerpf((a_el + a_er) * 0.5, a_er if s > 0.0 else a_el, _air_hand)
			# un bras plié, l'autre tendu : la ligne des épaules s'incline jusqu'à les tendre tous les deux
			_air_sh = clampf(_air_sh + (a_el - a_er) * (1.0 - _air_hand) / (2.0 * M_SHOULDER_HALF) * (1.0 - exp(-8.0 * _sm_dt)), -0.5, 0.5)
			_air_fix = clampf(_air_fix + (a_arm - a_ext) * (1.0 - exp(-12.0 * _sm_dt)), -0.05, 0.15)
		a_r += _air_fix
		var a_leg := legs * clampf(lerpf(AIR_LEG_OUT, AIR_LEG_IN, _air_tuck) + float(_kfd.get("leg_ext", 0.0)), 0.36, 0.98)
		var a_up := _air_up.rotated(Vector3.BACK, -s * deg_to_rad(AIR_BACK + float(_kfd.get("torso_lean", 0.0)))).rotated(Vector3.RIGHT, deg_to_rad(AIR_AFT) - _kf_fwd)
		var a_foot := (ank[0] + ank[1]) * 0.5
		# pendu aux mains : les épaules sous et derrière le wishbone, le bassin sous les épaules, selon la
		# VRAIE verticale (_air_up). Nez qui monte = corps qui pend vers l'arrière de la planche.
		var a_ad := (_air_up + Vector3(-s * AIR_OUT, 0.0, -AIR_ARM_FWD)).normalized()
		var a_p := a_wm - a_ad * a_r - a_up * TORSO_LEN
		var a_half := (ank[0] - ank[1]).length() * 0.5 - HIP_JOINT.x
		var a_l := sqrt(maxf(a_leg * a_leg - a_half * a_half, 0.01))
		var a_d := a_p + Vector3.UP * HIP_JOINT.y - a_foot
		a_d.y = maxf(a_d.y, AIR_LOW)
		# assis à côté du bord, jamais dans la planche : l'écart vient peu à peu quand le bassin descend
		var a_sd := AIR_SIDE * (1.0 - smoothstep(AIR_SIDE * 0.5, AIR_SIDE * 2.0, a_d.y))
		a_d.x = s * maxf(a_d.x * s, a_sd)
		# les jambes décident de la distance. Trop près des pieds, le bassin s'écarte toujours du même côté
		# (au vent, vers l'arrière) : en suivant sa propre direction, il passait d'un bout à l'autre en une image
		if a_d.length() < a_l * 0.9:
			var a_b := Vector3(s * 0.55, 0.35, 0.75).normalized()
			var a_bd := a_d.dot(a_b)
			a_d += a_b * (-a_bd + sqrt(maxf(a_bd * a_bd + pow(a_l * 0.9, 2.0) - a_d.length_squared(), 0.0)))
		else:
			a_d = a_d.limit_length(a_l * 1.1)
		a_p = a_foot + a_d - Vector3.UP * HIP_JOINT.y
		a_p += Vector3(s * float(_kfd.get("hip_out", 0.0)), 0.0, float(_kfd.get("hip_back", 0.0)) * (ank[1].z - ank[0].z))
		for _i in 4:
			for i in 2:
				var a_h := a_p + Vector3(HIP_JOINT.x * 0.5 * -s, HIP_JOINT.y, HIP_JOINT.x * (-1.0 if i == 0 else 1.0)) - ank[i]
				a_p += a_h.normalized() * (clampf(a_h.length(), legs * 0.4, legs * 0.95) - a_h.length())
		var a_to := a_wm - a_p
		var a_t := a_up
		if a_to.length() > 1e-4:
			a_t = _torso_reach(a_to.normalized(), a_to.length(), a_r, a_up)
		if _tw > 0.0:
			a_p += _tune_t("bassin")
			a_t = (a_t * TORSO_LEN + _tune_t("buste")).normalized()
		pelvis = pelvis.lerp(a_p, air_k)
		tup = tup.slerp(a_t, air_k).normalized()
		if grab_k > 0.0:
			pelvis = pelvis.lerp(_strap_g.origin + AIR_GRAB_HIP * mir_s, grab_k)
			tup = tup.slerp((AIR_GRAB_UP * mir_s).normalized(), grab_k).normalized()

	# --- orientations (quaternions, bornées) ----------------------------------------------------
	var r_hips: Basis
	if on_board:
		r_hips = _basis_lu(Vector3.UP.slerp(tup, 0.5), lft)
		if air_k > 0.0:
			r_hips = Basis(lft.normalized(), -deg_to_rad(AIR_TAIL) * air_k * (0.4 + 0.6 * _air_tuck)) * r_hips
	else:
		var pel := _rx(_pelvis_mi)
		r_hips = _frame(pel.basis.y.slerp(tup, 0.3), -pel.basis.z)
	if _tw > 0.0:
		r_hips = _tune_r("bassin") * r_hips
	var q_h := _smooth_q(0, Quaternion(r_hips.orthonormalized()))
	r_hips = Basis(q_h)
	# buste : axe des épaules le long du wishbone (il suit la voile), sinon celui des hanches
	var lft_c := r_hips.x
	if on_board:
		var lft_sail := -s * boom_ax
		lft_c = r_hips.x.slerp(lft_sail, lerpf(float(_bp["torso_sail"]), STAND_SAIL, _st_k) * boom_w * (1.0 - _tack_w)).normalized()
	else:
		var tor := _rx(_torso_mi)
		lft_c = tup.cross(-tor.basis.z)
		if lft_c.length_squared() < 1e-6:
			lft_c = r_hips.x
	if _wb_w > 0.0 and on_board:
		lft_c = _yaw_lerp(lft_c, Vector3.UP.cross(_wbd["chest"]), _wb_w)
	var tup_c := tup
	if on_board and air_k > 0.0:
		# saut : pendu par les deux mains, la ligne des épaules suit la pente du wishbone
		var a_ax := lft_c.normalized()
		tup_c = (tup - a_ax * (tup.dot(a_ax) * 0.8 * air_k)).normalized()
	var r_chest := _basis_lu(tup_c, lft_c)
	if on_board and air_k > 0.0:
		r_chest = Basis(r_chest.z.normalized(), _air_sh * air_k) * r_chest
		if grab_k > 0.0:
			var g_ch := _basis_lu(AIR_GRAB_UP * mir_s, AIR_GRAB_SHL * mir_s * -s)
			r_chest = Basis(Quaternion(r_chest.orthonormalized()).slerp(Quaternion(g_ch), grab_k))
	if absf(_air_twist) > 0.01:
		r_chest = Basis(Vector3.UP, 0.7 * _air_twist) * r_chest
	if _ge_body > 0.0:
		r_chest = Basis(Vector3.UP, s * {"derriere": 0.5, "montre": -0.1, "harnais": 0.06, "eau": 0.42, "etire": 0.10 * sin(_ge_t * 2.4), "signe": -0.12}.get(_ge, 0.0) * _ge_body) * r_chest
	if _nl_w > 0.0:
		r_chest = Basis(Vector3.UP, 0.18 * _nl_w * _nl_turn) * r_chest      # les épaules accompagnent un peu la tête
	if absf(_air_ctr.x) > 0.002 or absf(_air_ctr.y) > 0.002:
		r_chest = Basis(Vector3.BACK, _air_ctr.x) * Basis(Vector3.RIGHT, _air_ctr.y * (1.0 - air_k)) * r_chest
	if _tw > 0.0:
		r_chest = _tune_r("buste") * r_chest
	var q_c := _clamp_rel(q_h, _smooth_q(1, Quaternion(r_chest.orthonormalized())), CHEST_MAX_TWIST)
	chest_twist = rad_to_deg((q_h.inverse() * q_c).get_angle())
	r_chest = Basis(q_c)
	# tête : regarde où il va (anticipe le virage, sortie du jibe / virement), petits mouvements,
	# coup d'œil à un planchiste frôlé ; ressort amorti, bornée par rapport au buste
	var look := _gaze(s, nose, pelvis + tup * (TORSO_LEN + 0.15), r_chest.z)
	var hup := Vector3.UP.slerp(r_chest.y, 0.35).normalized()
	if not on_board:
		var hed := _rx(_head_mi)
		look = -hed.basis.z
		hup = hed.basis.y
	elif _ge_head > 0.0 and _ge == "etire":
		# la nuque s'étire d'une épaule à l'autre
		hup = hup.rotated(look.normalized(), 0.30 * sin(_ge_t / _ge_len * TAU / 3.2) * _ge_head)
	elif _ge_head > 0.0 and _ge != "derriere" and _ge != "voile":
		# geste : la nuque se penche vraiment vers ce qu'il regarde (d'habitude la tête reste droite et pivote)
		var hq := hup - look * hup.dot(look)
		if hq.length_squared() > 1e-4:
			hup = hup.slerp(hq.normalized(), 0.85 * _ge_head).normalized()
	var r_head := _frame(hup, look)
	if _tw > 0.0:
		r_head = _tune_r("tete") * r_head
	var q_hd := _clamp_rel(q_c, Quaternion(r_head.orthonormalized()), HEAD_MAX_TURN)
	head_dir = Basis(q_hd)
	head_rel = wrapf(atan2(head_dir.z.x, head_dir.z.z) - atan2(r_chest.z.x, r_chest.z.z), -PI, PI)
	var rot := {
		"Spine02": Basis(q_h.slerp(q_c, 0.35)),
		"Spine01": Basis(q_h.slerp(q_c, 0.7)),
		"Spine": Basis(q_c),
		"neck": Basis(q_c.slerp(q_hd, 0.5)),
		"Head": Basis(q_hd),
	}

	# v2, mains cramponnées : dernier garde-fou avec les épaules EXACTES (celles du squelette,
	# orientation lissée comprise). En navigation le buste penché suffit et ceci ne fait rien ;
	# quand tout bouge vite (saut, réception), si une prise reste hors de portée le bassin
	# s'approche d'elle du strict nécessaire, tant que les jambes suivent. Les retouches F4 des
	# mains n'entrent pas dans le calcul.
	var reach_now := false
	_reach_need = 0.0
	# 26 déc. : « corps détaché » aussi. Le corps reste où la retouche F4 le met tant que les bras
	# atteignent le tube (la main y glisse d'abord) ; sinon il s'approche juste de ce qui manque.
	# navigation droite : pareil, sinon le poignet estimé trop loin ramenait le corps contre le tube
	var free_s := (free_b or _st_w > 0.0) and _tune_w == 0
	var free_k := 1.0 if free_b else smoothstep(0.0, 1.0, _st_w)
	if on_board and ((v2 and not free_b) or free_s or air_k > 0.0) and hand_w < 1.0 and arms_on:
		var gk2 := lerpf(lerpf(clampf(float(_bp.get("seat_reach", 1.0)), 0.0, 1.0), 1.0, air_k), 1.0, free_k) * (1.0 - hand_w)
		# waterstart : la portée des bras est déjà tenue par sa pose (portée apprise sur le squelette) ;
		# les deux corrections ensemble se battaient et pliaient les bras
		gk2 *= 1.0 - ws_k
		if gk2 > 0.0:
			var fb2 := "Right" if s > 0.0 else "Left"
			var bb2 := "Left" if s > 0.0 else "Right"
			var reach2 := arm * lerpf(0.985, lerpf(CARVE_ARM_MAX, 0.985, _lay), _carve)
			var tn_g := (grip[0] - grip[1]).normalized()
			var ml_g := _rp("LeftHandMiddle1").distance_to(_rp("LeftHand"))
			# 25 déc. : l'ancienne boucle avançait le bassin seul et s'arrêtait dès qu'une jambe était
			# tendue, main à 10-20 cm du tube. Le bassin avance ET le buste se penche vers la prise ;
			# puis les hanches sont ramenées à portée des chevilles (elles glissent autour des pieds
			# au lieu de se bloquer). Rien ne bouge quand les deux prises sont à portée.
			var lean_q := Quaternion.IDENTITY
			var rot0 := rot.duplicate()
			var gain2 := 1.0
			var worst0 := INF
			var grip2: Array[Vector3] = [grip[0], grip[1]]
			for _p2 in REACH_ITER:
				var worst2 := 0.0
				var pull2 := Vector3.ZERO
				for k in 2:
					var bn2: String = (fb2 if k == 0 else bb2) + "Arm"
					if not _idx.has(bn2):
						continue
					# portée comptée au POIGNET réel de la prise (pas au centre du tube) : la main ferme le tube
					var sh2 := _fk_origin(_idx[bn2], pelvis, r_hips, rot)
					if free_s and _p2 == 0:   # choisi une fois par image : recalculé à chaque passe, il oscillait
						# main au mât (passage de la voile) : la prise reste au mât
						var on_tube := _tube_at(k, grip[k])
						var tw2 := 1.0 - smoothstep(0.25, 0.45, grip[k].distance_to(on_tube[0])) if not on_tube.is_empty() else 0.0
						grip2[k] = grip[k].lerp(_tube_reach(k, grip[k] + g_off[k], sh2, reach2 + SLIDE_PALM, grip[k]), tw2 * free_k)
					var gw2: Array = _grip_wrist(k, grip2[k], tn_g, _fa_k(k, (grip2[k] - sh2).normalized()), _ch_k(k, pelvis + tup * TORSO_LEN - grip2[k]), ml_g)
					# courbe du jibe : poignet de l'image d'avant. L'estimation ci-dessus suppose le bras
					# droit ; bras plié elle le voyait 10 cm trop loin et collait le corps au wishbone
					var wr2: Vector3 = (gw2[0] as Vector3).lerp(grip2[k] + _wr_prev[k], _carve if _wr_prev[k] != Vector3.ZERO else 0.0)
					if (free_s or air_k > 0.0 or ws_k > 0.0) and _wg_prev[k] != Vector3.ZERO:
						wr2 = wr2.lerp(grip2[k] + _wg_prev[k], maxf(maxf(free_k, air_k), ws_k))   # poignet réel : le corps ne bouge pas plus que nécessaire
					var d2 := wr2 - sh2
					var dl2 := d2.length()
					# debout ou au planing : poignet passé derrière le tube (main en train de tourner), l'écart
					# comptait 15 cm de trop et collait le corps au wishbone ; c'est le tube qu'il faut atteindre
					if free_s and air_k <= 0.0:
						dl2 = lerpf(dl2, minf(dl2, grip2[k].distance_to(sh2) - SLIDE_PALM * 0.5), smoothstep(0.0, 1.0, _st_w) * (1.0 - _tack_w))
					var over2 := dl2 + _reach_fix[k] - reach2
					if k == 1 and _air_hand > 0.0:
						# main au footstrap : c'est la sangle qui attire l'épaule, plus le wishbone. L'un se
						# relâche et l'autre se resserre peu à peu : d'un coup, le bassin sautait de 9 cm
						var gs2 := _strap_wrist(sh2)
						var ds2: Vector3 = (gs2[0] as Vector3) - sh2
						var gr2 := smoothstep(0.0, 1.0, _air_hand)
						over2 -= gr2
						var os2 := ds2.length() - reach2 - (1.0 - gr2)
						if os2 > over2:
							d2 = ds2
							dl2 = ds2.length()
							over2 = os2
					if k == 1:
						over2 -= _ge_hand     # main libre : elle ne retient plus l'épaule
					if over2 > 0.0:
						pull2 += d2 / dl2 * over2
						worst2 = maxf(worst2, over2)
				if free_s and _p2 == 0:
					_reach_need = worst2
				if worst2 <= 0.0005:
					break
				# jambes tendues : chaque passe ne gagne presque rien, on allonge le pas
				if worst2 > 0.7 * worst0:
					gain2 = minf(gain2 * 1.4, 3.0)
				worst0 = worst2
				pull2 = pull2.limit_length(worst2) * gk2 * gain2
				var ax2 := tup.cross(pull2)
				if ax2.length_squared() > 1e-10:
					var lq := Quaternion(ax2.normalized(), 0.5 * ax2.length() / TORSO_LEN) * lean_q
					if lq.get_angle() < REACH_LEAN:
						tup = (Quaternion(ax2.normalized(), 0.5 * ax2.length() / TORSO_LEN) * tup).normalized()
						lean_q = lq
						for part: String in REACH_SPINE:
							rot[part] = Basis(Quaternion.IDENTITY.slerp(lean_q, REACH_SPINE[part])) * (rot0[part] as Basis)
				# corps détaché : buste et bassin font chacun la moitié du chemin, pas plus que nécessaire
				pelvis += pull2 * lerpf(1.0, 0.5, free_k)
				for _l in 2:
					for i in 2:
						var jt2 := pelvis + r_hips * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
						var jl2 := jt2.length()
						if jl2 > legs * 0.995:
							pelvis -= jt2 / jl2 * (jl2 - legs * 0.995)
			# bassin borné en vitesse : la correction s'allumait et s'éteignait d'une image à l'autre, et le
			# corps sautait de 20 à 40 cm (réceptions de travers)
			if _reach_on and _sm_dt > 0.0:
				pelvis = _reach_pel.move_toward(pelvis, lerpf(REACH_SPEED, JIBE_SPEED if _jb_soft > 0.0 else TACK_SPEED, _tack_out) * _sm_dt)
			_reach_pel = pelvis
			reach_now = true

	_reach_on = reach_now

	# 1er janv. 2027, remi : « toujours en windsurf les bras sont tendus au planing ». Un bras restait plié
	# (0,83 ; 0,72 par moments avec ses retouches F4 en corps détaché). Le bassin s'écarte du wishbone,
	# au vent et un peu vers le bas, jusqu'à ce que le bras le plus plié soit tendu ; posé après la boucle
	# de portée (avant elle, le bassin n'est pas encore ramené vers les prises).
	var push_t := Vector3.ZERO
	if on_board and _tune_w == 0 and _man == "" and _tk > 0.01 and arms_on and air_k <= 0.0 and _foil_t <= 0.0:
		# bras tendu : de l'épaule au poignet réel de la prise (image d'avant), sinon au centre du tube
		var want_a: Array[float] = [arm * PLANE_ARM, arm * PLANE_ARM]
		var gr_a: Array[Vector3] = [grip[0], grip[1]]
		for ka in 2:
			if _wg_prev[ka] != Vector3.ZERO:
				gr_a[ka] += _wg_prev[ka]
			else:
				want_a[ka] += SLIDE_PALM * 0.7
		var sh_a: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		var ok_a := true
		for ka in 2:
			var bna: String = (("Right" if s > 0.0 else "Left") if ka == 0 else ("Left" if s > 0.0 else "Right")) + "Arm"
			if not _idx.has(bna):
				ok_a = false
				continue
			sh_a[ka] = _fk_origin(_idx[bna], pelvis, r_hips, rot)
		if ok_a:
			# le bras le plus plié se tend ; l'autre garde sa longueur : le bassin tourne autour de sa
			# prise au lieu de reculer tout droit. Déplacer le bassin déplace les épaules d'autant.
			var mv_a := Vector3.ZERO
			for _pa in 8:
				var l0 := (sh_a[0] + mv_a - gr_a[0]).length() - want_a[0]
				var l1 := (sh_a[1] + mv_a - gr_a[1]).length() - want_a[1]
				var kb := 0 if l0 < l1 else 1
				var db: Vector3 = sh_a[kb] + mv_a - gr_a[kb]
				var lack_a := want_a[kb] - db.length()
				if lack_a <= 0.002 or db.length() < 0.05:
					break
				mv_a += db / db.length() * lack_a
				var do: Vector3 = sh_a[1 - kb] + mv_a - gr_a[1 - kb]
				if do.length() > want_a[1 - kb]:
					mv_a -= do / do.length() * (do.length() - want_a[1 - kb])
			push_t = mv_a.limit_length(PLANE_ARM_MAX) * _tk * (1.0 - hang_k)   # adversaires : déjà réglé par _ai_hang
	_arm_push = _arm_push.lerp(push_t, 1.0 - exp(-PLANE_ARM_RATE * maxf(_sm_dt, 0.0))) if _sm_dt > 0.0 else push_t
	pelvis += _arm_push
	if _arm_push != Vector3.ZERO:
		for i in 2:
			var jt5 := pelvis + r_hips * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
			var jl5 := jt5.length()
			if jl5 > legs * 0.995:
				pelvis -= jt5 / jl5 * (jl5 - legs * 0.995)

	# jibe : jamais collé au gréement (remi 26 déc.). Dernier garde-fou, après tout le reste : si la
	# tête ou le buste sont à moins de la distance voulue du mât ou d'un bras du wishbone, le corps
	# entier s'en écarte (ou se baisse), tant que les jambes suivent.
	if _jb_soft > 0.0 and on_board and _rig_lines.size() >= 2 and _idx.has("Head"):
		var free_d := _jb_free if _jb_hang > 0.5 else Vector3(s * 0.8, 0.0, 0.6).slerp(_jb_free, _jb_hang * 2.0)
		for _c in 3:
			var push := Vector3.ZERO
			var hd := _fk_origin(_idx["Head"], pelvis, r_hips, rot)
			var pts: Array[Vector3] = [hd, pelvis.lerp(hd, 0.72), pelvis.lerp(hd, 0.4)]
			for n in 3:
				var cl := (JIBE_CLEAR_HEAD if n == 0 else JIBE_CLEAR_BODY) + (0.0 if _jb_slow else JIBE_CLEAR_FAST)
				var best := INF
				var bq := Vector3.ZERO
				for i in range(0, _rig_lines.size() - 1, 2):
					var q := Geometry3D.get_closest_point_to_segment(pts[n], _rig_lines[i], _rig_lines[i + 1])
					var dq := pts[n].distance_to(q)
					if dq < best:
						best = dq
						bq = q
				if best < cl:
					# toujours vers le côté libre : un tube qui passe au-dessus de lui ne le pousse jamais
					# de l'autre côté du gréement
					var dv := pts[n] - bq
					dv.y = minf(dv.y, 0.0)
					if dv.dot(free_d) <= 0.0 or dv.length_squared() < 1e-6:
						dv = free_d
					push += (dv.normalized() + free_d).normalized() * (cl - best)
			if push == Vector3.ZERO:
				break
			pelvis += push.limit_length(0.25) * _jb_soft
			for i in 2:
				var jt3 := pelvis + r_hips * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
				var jl3 := jt3.length()
				if jl3 > legs * 0.995:
					pelvis -= jt3 / jl3 * (jl3 - legs * 0.995)

	# jibe : de l'entrée à une seconde après la sortie, le bassin est borné en vitesse. Les règles du
	# corps changent d'un coup à l'entrée, au passage de la voile et à la sortie (posture de courbe,
	# corps détaché) : sans cela le bassin sautait de 10 à 30 cm en une à trois images.
	_jb_soft = 1.0 if _man == "jibe" and on_board else (move_toward(_jb_soft, 0.0, _sm_dt) if on_board and _air_w <= 0.0 else 0.0)
	if _jb_soft > 0.0 and _jb_pel_ok and _sm_dt > 0.0 and _jb_slow:
		pelvis = _jb_pel.move_toward(pelvis, lerpf(JIBE_SPEED * 3.0, JIBE_SPEED, _jb_soft) * _sm_dt)
		_jb_vel = Vector3.ZERO
	elif _jb_soft > 0.0 and _jb_pel_ok and _sm_dt > 0.0:
		# jibe planant et racing : suivi amorti (vitesse ET accélération bornées) : une simple borne de vitesse laissait le
		# bassin faire demi-tour d'une image à l'autre à pleine vitesse (à-coups de 10 à 15 cm).
		# Temps de réponse court : au-delà, les bras lâchent le tube et le corps se rapproche du gréement.
		var om := 2.0 / lerpf(JIBE_SMOOTH * 0.3, JIBE_SMOOTH, _jb_soft)
		var xx := om * _sm_dt
		var ex := 1.0 / (1.0 + xx + 0.48 * xx * xx + 0.235 * xx * xx * xx)
		# passage de la voile : le corps quitte sa place basse au vent pour se pendre derrière le mât,
		# 45 cm plus loin. À 2,6 m/s il arrivait 0,2 s après les prises et une main décrochait de 12 à 15 cm.
		var flip_k := 1.0 + (JIBE_FLIP_SPEED / JIBE_SPEED - 1.0) * sin(PI * clampf(_jb_hang, 0.0, 1.0)) if _man == "jibe" else 1.0
		var ch := (_jb_pel - pelvis).limit_length(lerpf(JIBE_SPEED * 3.0, JIBE_SPEED * flip_k, _jb_soft) * 2.0 / om)
		var tmp := (_jb_vel + om * ch) * _sm_dt
		_jb_vel = (_jb_vel - om * tmp) * ex
		pelvis = (_jb_pel - ch) + (ch + tmp) * ex
		for i in 2:
			var jt4 := pelvis + r_hips * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
			var jl4 := jt4.length()
			if jl4 > legs * 0.995:
				pelvis -= jt4 / jl4 * (jl4 - legs * 0.995)
	else:
		_jb_vel = Vector3.ZERO
	_jb_pel = pelvis
	_jb_pel_ok = on_board

	# remi 13 déc. : les mains ne quittent jamais le wishbone. Épaules exactes (même calcul que
	# le squelette) : si une prise est hors de portée, tout le corps avance vers elle.
	# remi 14 déc. : et l'inverse : bras plus pliés que « Bras tendus » (arm_ext) = le corps
	# s'écarte du wishbone (au vent) jusqu'à les tendre, tant que les jambes suivent. Avant,
	# rien ne repoussait le buste : il restait collé au wish, bras arrière plié à 50 %.
	if on_board and not free_b and hand_w > 0.0:
		var fb := "Right" if s > 0.0 else "Left"
		var bb := "Left" if s > 0.0 else "Right"
		var reach := (_m_uarm + _m_farm) * 0.995
		var want_ext := (_m_uarm + _m_farm) * clampf(float(_bp["arm_ext"]), 0.6, 0.99)
		var tn2 := (grip[0] - grip[1]).normalized()
		var m_len := _rp("LeftHandMiddle1").distance_to(_rp("LeftHand"))
		var lr := (1.0 - exp(-6.0 * _sm_dt)) if _sm_dt > 0.0 else 0.35
		var lean_res := Vector3.ZERO
		var band_sum := 0.0
		var wb_p0 := pelvis
		# passes 0-5 : chaque bras ramené dans sa bande [arm_ext ; portée] (le bras plié pousse,
		# le bras trop tendu tire : la somme fait aussi glisser le corps le long du wishbone) ;
		# passes 6-8 : seulement « hors de portée » (les mains ne quittent jamais le tube)
		for _p in 9:
			var only_pull := _p >= 6
			var mv := Vector3.ZERO
			var worst := 0.0
			var pull := Vector3.ZERO
			for k in 2:
				var bn_a: String = (fb if k == 0 else bb) + "Arm"
				if not _idx.has(bn_a):
					continue
				var sh := _fk_origin(_idx[bn_a], pelvis, r_hips, rot)
				var gw: Array = _grip_wrist(k, grip[k], tn2, _fa_k(k, (grip[k] - sh).normalized()), _ch_k(k, pelvis + tup * TORSO_LEN - grip[k]), m_len)
				var d: Vector3 = gw[0] - sh
				var dl := d.length()
				if dl < 1e-4:
					continue
				var dn := d / dl
				var wk_f := 1.0 - _bh_free if k == 1 else 1.0
				if dl > reach and (dl - reach) * wk_f > worst:
					worst = (dl - reach) * wk_f
					pull = dn * worst
				if not only_pull:
					if dl > reach:
						mv += dn * (dl - reach) * 0.5 * wk_f
					elif dl < want_ext:
						var away := -dn
						away.y = maxf(away.y, 0.0)
						mv += away * (want_ext - dl) * 0.5 * wk_f
			if only_pull:
				mv = pull if worst > 0.002 else Vector3.ZERO
			else:
				mv *= 1.0 - _st_k   # debout : la distance au wishbone est déjà réglée plus haut
				var room := _leg_room(pelvis, mv, r_hips, ank, legs, s)
				lean_res += mv * (1.0 - room)
				mv *= room
				# 16 déc. : écart / glissement limités en vitesse (le bassin sautait de 9 cm d'une
				# image à l'autre au waterstart) ; seul « hors de portée » reste immédiat
				if _sm_dt > 0.0:
					var cap := BAND_SPEED * _sm_dt - band_sum
					if mv.length() > cap:
						mv = mv.normalized() * maxf(cap, 0.0)
					band_sum += mv.length()
			if mv.length() <= 0.002:
				if only_pull:
					break
				continue
			mv *= hand_w
			pelvis += mv
			_sm_pel += mv * (1.0 - _wb_w)
		pelvis = pelvis.lerp(wb_p0, _wb_w)
		# ce que les jambes n'ont pas pu suivre : le buste se penche au vent (appris d'une image à
		# l'autre) ; sinon ce décalage se résorbe doucement
		lean_res.x = maxf(lean_res.x * s, 0.0) * s
		lean_res.z = 0.0
		if lean_res.length() > 0.003:
			_lean_fix = (_lean_fix + lean_res * lr).limit_length(0.6)
		else:
			_lean_fix = _lean_fix.move_toward(Vector3.ZERO, 0.02 * lr)
		if _lean_fix.x * s < 0.0:
			_lean_fix.x = 0.0
		if hooked_k > 0.0:
			line_error = absf((pelvis + r_hips * hook_rel).distance_to(line_mid) - float(_bp["harness_len"]))

	if on_board and _wb_w > 0.0:
		_wb_soft = 1.0
	else:
		_wb_soft = move_toward(_wb_soft, 0.0, _sm_dt * 1.6) if on_board else 0.0
	if _tune_w == 1 and on_board and _sm_dt > 0.0 and _wb_pel != Vector3.ZERO:
		pelvis = _wb_pel.move_toward(pelvis, lerpf(6.0, WB_SPEED, minf(_wb_soft * 2.0, 1.0)) * _sm_dt)
	_wb_pel = pelvis if on_board else Vector3.ZERO
	for i in 2:
		ank[i] += foot_off[i]
	if on_board and air_k > 0.0:
		for _i in 3:
			for i in 2:
				var a_j := pelvis + r_hips * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
				var a_l := a_j.length()
				if a_l < legs * AIR_LEG_MIN and a_l > 1e-4:
					pelvis += a_j / a_l * (legs * AIR_LEG_MIN - a_l) * air_k
	# planche écartée du rider (wingfoil, F4 > PLANCHE) : si une jambe est trop courte, c'est le
	# bassin qui vient, les pieds ne quittent pas le pont
	if on_board and _deck != Transform3D.IDENTITY:
		for _i in 6:
			for i in 2:
				var dl_d := pelvis + r_hips * (HIP_JOINT * Vector3(-s if i == 0 else s, 1.0, 1.0)) - ank[i]
				var ln_d := dl_d.length()
				if ln_d > legs * 0.995:
					pelvis -= dl_d / ln_d * (ln_d - legs * 0.995)
	# --- pôles fixes : genoux vers l'avant du bassin, coudes vers le bas et l'extérieur --------
	var face_h := r_hips.z
	var fr_h := _hflat(-s * r_hips.x, nose)          # côté de la hanche avant
	var kpole: Array[Vector3] = []
	var ko := float(_bp["knee_open"])
	for i in 2:
		var kp := face_h + Vector3.UP * 0.1 + fr_h * ko * (1.0 if i == 0 else -0.6)
		if _tw > 0.0:
			var kt := _tune_t("genou" + ("_av" if i == 0 else "_ar"))
			if kt != Vector3.ZERO:
				kp = kp.normalized() * 0.3 + kt
		# jamais vers l'arrière du bassin : le genou plie toujours devant
		if kp.dot(face_h) < 0.25:
			kp += face_h * (0.25 - kp.dot(face_h))
		kp = kp.normalized()
		if _kp_s[i] == Vector3.ZERO or _sm_dt <= 0.0:
			_kp_s[i] = kp
		else:
			_kp_s[i] = _kp_s[i].slerp(kp, 1.0 - exp(-10.0 * _sm_dt)).normalized()
		kpole.append(_kp_s[i])
	var epole: Array[Vector3] = []
	var fr_c := -s * r_chest.x                         # côté de l'épaule avant
	var eo := float(_bp["elbow_out"])
	for i in 2:
		var ep_t := (Vector3.DOWN + fr_c * eo * (1.0 if i == 0 else -1.0) - r_chest.z * 0.25).normalized()
		if _ep_s[i] == Vector3.ZERO or _sm_dt <= 0.0:
			_ep_s[i] = ep_t
		else:
			_ep_s[i] = _ep_s[i].slerp(ep_t, 1.0 - exp(-8.0 * _sm_dt)).normalized()
		var ep := _ep_s[i]
		if on_board and _fall_kind == "" and SUPPLE > 0.0:
			# coudes libres : ils partent avec le rebond (en bas quand les fesses descendent) et
			# flottent doucement (sinus lents propres à chaque bras)
			var le := float(Time.get_ticks_msec()) * 0.001 + float(i) * 2.3
			ep = (ep + Vector3(0.22 * sin(le * 1.3) + _sus_xv * 0.6, -_sus_yv * 0.5, 0.18 * sin(le * 0.9 + 1.0)) * SUPPLE).normalized()
		if _tw > 0.0:
			var et := _tune_t("coude" + ("_av" if i == 0 else "_ar"))
			if et != Vector3.ZERO:
				ep = (ep * 0.3 + et).normalized()
		epole.append(ep)

	# chute : bras en moulinets, jambes qui battent
	_flail_k = move_toward(_flail_k, flail, maxf(_sm_dt, 0.0) * 4.0)
	if _flail_k > 0.01 and not on_board:
		_flail_t += maxf(_sm_dt, 0.0)
		var up := tup
		var fw := _hflat(r_hips.z, nose)
		var lat := up.cross(fw).normalized()
		for i in 2:
			var sgn := 1.0 if i == 0 else -1.0
			var sh := pelvis + up * 0.45 + lat * sgn * 0.2
			var ph := _flail_t * (5.5 + 0.9 * float(i)) + float(i) * 2.1
			grip[i] = grip[i].lerp(sh + lat * sgn * 0.3 + (up * cos(ph) + fw * sin(ph)) * 0.32, _flail_k)
			var lp := _flail_t * (4.2 + 1.0 * float(i)) + float(i) * 1.4
			var leg_p := pelvis + lat * sgn * (0.16 + 0.12 * sin(lp * 0.7)) - up * (0.62 + 0.12 * cos(lp)) + fw * 0.35 * sin(lp)
			ank[i] = ank[i].lerp(leg_p, _flail_k * 0.85)
	else:
		_flail_t = 0.0

	# --- squelette : FK du tronc, IK des membres ------------------------------------------------
	var front_bone := "Right" if s > 0.0 else "Left"
	var tube := grip[0] - grip[1]
	tube = tube.normalized() if tube.length_squared() > 1e-6 else nose
	var hdir: Array[Vector3] = [nose, nose]
	var hpalm: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN]
	var lim := {}
	var curl := {}
	var fing := {}
	var arm_o := {}   # main sur le tube : positions imposées du coude et du poignet
	# corps détaché : la voile vient d'abord vers le rider (_reach_tilt), le corps ne fait que le reste
	reach_error = _reach_need
	foot_error = 0.0
	knee_fwd = 1.0
	var n := _rest.size()
	for i in n:
		var bn := _names[i]
		var pi := _par[i]
		var xf: Transform3D
		if pi < 0:
			xf = Transform3D(r_hips * _rest[i].basis, pelvis)
		else:
			xf = _g[pi] * _rest_local[i]
			if rot.has(bn):
				xf.basis = (rot[bn] as Basis) * _rest[i].basis
		var sd := "Left" if bn.begins_with("Left") else ("Right" if bn.begins_with("Right") else "")
		if sd != "":
			var k := 0 if sd == front_bone else 1
			var part := bn.substr(sd.length())
			# v2 : membres désactivables (F4 > CORPS) : ils gardent leur pose de repos sur le corps
			var is_leg := part == "UpLeg" or part == "Leg" or part == "Foot" or part == "ToeBase"
			if (is_leg and not legs_on) or (not is_leg and not arms_on):
				_g[i] = xf
				continue
			match part:
				"UpLeg":
					var hip := xf.origin
					var knee := _ik(hip, ank[k], _m_thigh, _m_shin, kpole[k])
					# jambe très repliée (waterstart, corps près des pieds) : le genou change de côté
					# d'une image à l'autre ; son déplacement est amorti dans ce cas seulement
					var fold := clampf((legs * 0.6 - hip.distance_to(ank[k])) / (legs * 0.25), 0.0, 1.0)
					var ws_k2 := 1.0 if _man == "ws" else 0.0
					var damp := maxf(fold, ws_k2)
					if damp > 0.0 and _sm_dt > 0.0 and _kn_ok[k]:
						# direction hanche -> genou amortie (à longueur d'os constante)
						var d_new := (knee - hip).normalized()
						var d_old := (_kn_s[k] - hip).normalized()
						if d_old.length_squared() > 0.5:
							var ang := d_old.angle_to(d_new)
							if ang > 0.03:
								var wk := 1.0 - exp(-lerpf(40.0, 7.0, damp) * _sm_dt)
								var d_s := d_old.slerp(d_new, wk) if ang < 3.0 else d_new
								knee = hip + d_s.normalized() * _m_thigh
								if air_k > 0.0:
									# saut : seul le côté du genou est amorti, la cheville reste dans le strap
									knee = _ik(hip, ank[k], _m_thigh, _m_shin, knee - hip)
					_kn_s[k] = knee
					_kn_ok[k] = true
					lim[sd + "Leg"] = _pole_of(hip, knee, ank[k])
					knee_fwd = minf(knee_fwd, (lim[sd + "Leg"] as Vector3).normalized().dot(face_h) if (lim[sd + "Leg"] as Vector3).length_squared() > 1e-8 else 1.0)
					xf.basis = _aim(i, _idx[sd + "Leg"], knee - hip, lim[sd + "Leg"], Vector3.BACK)
				"Leg":
					if lim.has(bn):
						xf.basis = _aim(i, _idx[sd + "Foot"], ank[k] - xf.origin, lim[bn], Vector3.BACK)
				"Foot":
					foot_error = maxf(foot_error, (xf.origin - ank[k]).length())
					var r0 := _rp(sd + "ToeBase") - _rp(sd + "Foot")
					var hz := Vector2(r0.x, r0.z).length()
					xf.basis = _aim(i, _idx[sd + "ToeBase"], fdirs[k] * hz + fys[k] * r0.y, fys[k], Vector3.UP)
				"ToeBase":
					# l'os Toe_end du modèle pointe sur le côté au repos (91°) : le viser vers l'avant
					# tordait les orteils. Ils suivent le pied sans pivoter, comme au repos (22 déc.)
					var r0 := _rp(sd + "ToeBase") - _rp(sd + "Foot")
					var hz := Vector2(r0.x, r0.z).length()
					xf.basis = _aim_frame(r0, Vector3.UP, fdirs[k] * hz + fys[k] * r0.y, fys[k]) * _rest[i].basis
					if _tw > 0.0:
						var tr_o: Vector3 = _tb("orteils_av" if k == 0 else "orteils_ar")["r"]
						var lat_o := fys[k].cross(fdirs[k])
						if tr_o.x != 0.0 and lat_o.length_squared() > 1e-6:
							xf.basis = Basis(lat_o.normalized(), deg_to_rad(clampf(tr_o.x, -75.0, 75.0))) * xf.basis
				"Arm":
					# prise par-dessus : paume posée sur le tube, poignet dans l'axe de l'avant-bras
					var sh := xf.origin
					var fa := (grip[k] - sh).normalized()
					var elbow := sh
					var tn := _tube_k(k, tube)
					# prise sur le vrai tube : centre et tangente du tracé au plus près de la prise
					var gck := grip[k]
					var ta_k := _tube_at(k, gck)
					if not ta_k.is_empty() and tn != Vector3.ZERO:
						# collage au tube en fondu : le seuil sec à 12 cm faisait sauter la main de 12 cm
						# d'une image à l'autre quand la prise passait de part et d'autre du seuil
						var snap_w := 1.0 - smoothstep(0.25, 0.45, gck.distance_to(ta_k[0]))
						snap_w *= 1.0 - smoothstep(0.0, 1.0, _hand_air[k])   # main lâchée (virement) : elle quitte le tube
						var tn_t := (ta_k[1] as Vector3) * (1.0 if (ta_k[1] as Vector3).dot(tn) >= 0.0 else -1.0)
						gck = gck.lerp(ta_k[0], snap_w)
						tn = tn.slerp(tn_t.normalized(), snap_w).normalized() if tn_t.length_squared() > 1e-8 else tn
						g_snap[k] = snap_w
					# retouche F4 « Main » : elle fait glisser la main LE LONG du tube (25 déc. : elle la
					# déplaçait librement, la main avant réglée à 9 cm flottait à côté du wishbone cintré)
					gck += g_off[k]
					var ta_o := _tube_at(k, gck) if g_snap[k] > 0.0 and g_off[k] != Vector3.ZERO else []
					if not ta_o.is_empty():
						gck = gck.lerp(ta_o[0], g_snap[k])
						var tn_o := (ta_o[1] as Vector3) * (1.0 if (ta_o[1] as Vector3).dot(tn) >= 0.0 else -1.0)
						tn = tn.slerp(tn_o, g_snap[k]).normalized()
					var off_free := g_off[k] * (1.0 - g_snap[k])
					# sa rotation tourne la main AUTOUR du tube (part de la rotation portée par l'axe du tube)
					var roll_o := 0.0
					if _tw > 0.0 and g_snap[k] > 0.0 and tn != Vector3.ZERO:
						var q_o := Quaternion(_tune_r("main" + ("_av" if k == 0 else "_ar")))
						roll_o = wrapf(2.0 * atan2(Vector3(q_o.x, q_o.y, q_o.z).dot(tn), q_o.w), -PI, PI) * g_snap[k] * (1.0 - clampf(float(_bp.get("hg_follow", 0.35)), 0.0, 1.0))   # poignet droit (hg_follow = 1) : il commande
					# prise hors de portée du bras : la main glisse le long du wishbone jusqu'au point
					# le plus proche qu'elle peut tenir (le corps ne bouge pas pour autant) ; elle ne
					# lâche que si aucun point du tube n'est à portée
					if on_board and hand_w < 1.0 and tn != Vector3.ZERO:
						var reach_g := (_m_uarm + _m_farm) * 0.985 + SLIDE_PALM
						if sh.distance_to(gck) > reach_g:
							var sl := _tube_slide(k, gck, sh, reach_g, off_free)
							if sl.is_empty() and free_s and g_snap[k] > 0.99:
								sl = _tube_at(k, sh)   # rien à portée : le point le plus proche, pas la prise voulue (la main sautait)
							if not sl.is_empty():
								sl[0] = _slide_cap(k, gck - off_free, (sl[0] as Vector3) - off_free) + off_free
								var sw_g := (1.0 - hand_w) * (1.0 - smoothstep(0.0, 1.0, _hand_air[k]))   # main lâchée : elle ne glisse pas, elle est en l'air
								gck = gck.lerp(sl[0], sw_g)
								var tn_s := (sl[1] as Vector3) * (1.0 if (sl[1] as Vector3).dot(tn) >= 0.0 else -1.0)
								tn = tn.slerp(tn_s, sw_g).normalized()
								g_slid[k] = (sl[0] as Vector3) - off_free
					# tube cintré sous la main : la prise suit la droite moyenne du tube sur la largeur de la
					# paume (index -> auriculaire), pas la tangente au majeur (5 mm d'écart à l'auriculaire)
					if g_snap[k] > 0.0 and tn != Vector3.ZERO:
						var sg_t := (1.0 if tn.dot(tube) >= 0.0 else -1.0) * (-1.0 if k == 0 else 1.0)   # paumes dessus : les pouces se font face
						var fwd := tn * sg_t
						var pa: Vector3 = _tube_at(k, gck + fwd * PALM_FWD)[0]
						var pb: Vector3 = _tube_at(k, gck - fwd * PALM_AFT)[0]
						var pm: Vector3 = _tube_at(k, gck + fwd * (PALM_FWD - PALM_AFT) * 0.5)[0]
						var mid := pa.lerp(pb, PALM_FWD / (PALM_FWD + PALM_AFT)) + (pm - (pa + pb) * 0.5) * 0.5
						var tn_m := (pa - pb).normalized() * sg_t
						gck = gck.lerp(mid, g_snap[k])
						tn = tn.slerp(tn_m, g_snap[k]).normalized()
					if on_board and tn != Vector3.ZERO:
						# remi 13 déc. : prise de barre. La paume est posée sur le tube, du côté
						# haut / rider ; la base des doigts touche le tube (doigts par-dessus,
						# pouce dessous). Le poignet plie un peu pour ça.
						var give := 1.0
						# coude tourné vers l'extérieur pour que la main n'ait pas à se vriller (voir _swivel)
						var ep_k := epole[k]
						if _swv[k] != 0.0 and sh.distance_squared_to(gck) > 1e-4:
							ep_k = ep_k.rotated((gck - sh).normalized(), _swv[k])
						for _r in 3:
							var gw := _grip_wrist(k, gck, tn, _fa_k(k, fa), _ch_k(k, pelvis + tup * TORSO_LEN - grip[k]), _rp(sd + "HandMiddle1").distance_to(_rp(sd + "Hand")))
							wt[k] = gck + ((gw[0] as Vector3) - gck).rotated(tn, roll_o)
							hdir[k] = (gw[1] as Vector3).rotated(tn, roll_o)
							hpalm[k] = (gw[2] as Vector3).rotated(tn, roll_o)
							# poignet dans ses limites : la main pivote autour de la prise (voir _wrist_bend)
							var wl := _wrist_w(_wrist_bend(fa, hdir[k], hpalm[k]))
							if not wl.is_equal_approx(Basis.IDENTITY):
								wt[k] = gck + wl * (wt[k] - gck)
								hdir[k] = (wl * hdir[k]).normalized()
								hpalm[k] = (wl * hpalm[k]).normalized()
							# bras un peu trop court (jusqu'à 3 cm) : il s'étire au lieu de décoller la main
							give = lerpf(1.0, clampf(sh.distance_to(wt[k]) / (_m_uarm + _m_farm - 0.001), 1.0, 1.0 + (ARM_GIVE_FREE if free_s else ARM_GIVE)), g_snap[k])
							elbow = _ik(sh, wt[k], _m_uarm * give, _m_farm * give, ep_k)
							var nf2 := wt[k] - elbow
							if nf2.length_squared() > 1e-6:
								fa = nf2.normalized()
						# ce qui manque encore au bras une fois la main posée : la boucle « mains cramponnées »
						# en tient compte à l'image suivante (son poignet estimé est jusqu'à 4 cm trop près)
						if _sm_dt > 0.0:
							var miss := sh.distance_to(wt[k]) - (_m_uarm + _m_farm)
							_reach_fix[k] = clampf(_reach_fix[k] + miss * (1.0 - exp(-REACH_FIX_RATE * _sm_dt)), 0.0, REACH_FIX_MAX) * g_snap[k]
						# coude et poignet imposés : les os du bras droit et du gauche n'ont pas la même
						# longueur dans le modèle (4 mm), la main droite tombait à côté de la prise
						if g_snap[k] > 0.0:
							arm_o[sd + "ForeArm"] = elbow
							arm_o[sd + "Hand"] = elbow + (wt[k] - elbow).limit_length(_m_farm * give)
						_pn_prev[k] = hpalm[k]
						_wr_prev[k] = wt[k] - grip[k]
						# lissé : le poignet suit le corps et le corps le poignet, sans cela les deux oscillent
						_wg_prev[k] = _wg_prev[k].lerp(wt[k] - gck, 1.0 - exp(-WG_RATE * _sm_dt)) if _wg_prev[k] != Vector3.ZERO else wt[k] - gck
						# v2 : prise hors de portée = main décrochée (le corps ne vient pas la chercher)
						# 22 déc. 21h51 (« les mains font que clignoter ») : seuil sec = main qui s'ouvre et
						# se referme à chaque image à la limite de portée. Plus d'état : poids continu selon
						# l'écart, lissé, et la main ne s'ouvre plus jamais (poing fermé si le tube est trop loin).
						var ex_k := sh.distance_to(wt[k]) - (_m_uarm + _m_farm)
						var ow_t := smoothstep(0.03, 0.10, ex_k)
						# main en l'air : ouverte, jamais en poing
						var op_t := 1.0 if _hand_air[k] > OPEN_AT else 0.0
						_open_w[k] = move_toward(_open_w[k], op_t, _sm_dt * (OPEN_RATE if op_t > _open_w[k] else CLOSE_RATE)) if _sm_dt > 0.0 else op_t
						ow_t *= 1.0 - _open_w[k]
						_off_w[k] = move_toward(_off_w[k], ow_t, _sm_dt * OFF_RATE) if _sm_dt > 0.0 else ow_t
						hand_off[k] = _off_w[k] > 0.5
						var lk := 1.0 - exp(-FA_RATE * _sm_dt)
						var ch := pelvis + tup * TORSO_LEN - grip[k]
						_fa_lp[k] = _fa_k(k, fa).lerp(fa, lk).normalized()
						_ch_lp[k] = _ch_k(k, ch).lerp(ch, lk)
						_grip_update(k)
						if k == 1 and _air_hand > 0.0:
							# main au footstrap : elle descend tout droit du wishbone à la sangle, derrière le genou
							var fr := smoothstep(0.0, 1.0, _air_hand)
							var gs := _strap_wrist(sh)
							var f1 := wt[k].lerp(gs[0], fr) + Vector3(0.0, 0.0, AIR_GRAB_ARC * sin(PI * fr)) - sh
							wt[k] = sh + f1.limit_length(_m_uarm + _m_farm - 0.001)
							elbow = _ik(sh, wt[k], _m_uarm, _m_farm, (epole[k] as Vector3).lerp(Vector3(s * 0.6, 0.0, 0.8), fr))
							arm_o[sd + "ForeArm"] = elbow
							arm_o[sd + "Hand"] = wt[k]
							hdir[k] = hdir[k].slerp((wt[k] - elbow).normalized(), minf(fr * 2.0, 1.0)).slerp(gs[1], maxf(fr * 2.0 - 1.0, 0.0)).normalized()   # paume : voir l'os « Hand »
							strap_error = wt[k].distance_to(gs[0])
							_off_w[k] = maxf(_off_w[k], fr)
						elif k == 1 and _ge_hand > 0.0:
							# geste : la main quitte le tube, passe par un point devant ou derrière le corps, arrive
							var fg := _ge_hand
							var gt := _ge_target(sh, pelvis + tup * TORSO_LEN, r_chest, s)
							var p0 := wt[k]
							var e0 := (elbow - sh).normalized()
							var p1 := p0.lerp(gt[4], fg).lerp((gt[4] as Vector3).lerp(gt[0], fg), fg)
							wt[k] = sh + (p1 - sh).limit_length(_m_uarm + _m_farm - 0.002)
							elbow = _ik(sh, wt[k], _m_uarm, _m_farm, _ge_elbow((wt[k] - sh).normalized(), e0, gt[3], fg))
							arm_o[sd + "ForeArm"] = elbow
							arm_o[sd + "Hand"] = wt[k]
							var qa := Quaternion(_aim_frame(Vector3.BACK, Vector3.UP, hdir[k], hpalm[k]).orthonormalized())
							var qb := Quaternion(_aim_frame(Vector3.BACK, Vector3.UP, gt[1], gt[2]).orthonormalized())
							var qh := Basis(qa.slerp(qb, smoothstep(0.1, 0.95, fg)))
							hdir[k] = qh.z
							hpalm[k] = qh.y
							_off_w[k] = maxf(_off_w[k], smoothstep(0.0, 0.18, fg))
							ge_tip = wt[k] + hdir[k] * 0.16
							ge_touch = _ge == "eau" and fg > 0.9 and ge_plane.distance_to(ge_tip) < 0.01
							_ge_look = gt[0]
					for _r in (0 if (on_board and tn != Vector3.ZERO) else 2):
						var pn := tube.cross(fa)
						pn = pn.normalized() if pn.length_squared() > 1e-6 else Vector3.DOWN
						# paume vers le bas ; près de la verticale on garde le sens précédent
						if pn.y > 0.2 or (pn.y > -0.2 and _pn_prev[k] != Vector3.ZERO and pn.dot(_pn_prev[k]) < 0.0) or (pn.y > 0.0 and _pn_prev[k] == Vector3.ZERO):
							pn = -pn
						if _r == 1:
							_pn_prev[k] = pn
						wt[k] = grip[k] - fa * WRIST_BACK - pn * WRIST_UP
						hpalm[k] = pn
						elbow = _ik(sh, wt[k], _m_uarm, _m_farm, epole[k])
						var nf := wt[k] - elbow
						if nf.length_squared() > 1e-6:
							fa = nf.normalized()
						hdir[k] = fa
					lim[sd + "ForeArm"] = _pole_of(sh, elbow, wt[k])
					xf.basis = _aim(i, _idx[sd + "ForeArm"], elbow - sh, lim[sd + "ForeArm"], Vector3.FORWARD)
				"ForeArm":
					xf.origin = xf.origin.lerp(arm_o.get(bn, xf.origin), g_snap[k])
					if lim.has(bn):
						xf.basis = _aim(i, _idx[sd + "Hand"], wt[k] - xf.origin, lim[bn], Vector3.FORWARD)
				"Hand":
					# écart SANS l'étirement : la voile continue de venir vers le rider (_reach_tilt)
					if not (k == 1 and (_air_hand > 0.0 or _ge_hand > 0.0) and on_board):   # main au footstrap : la voile n'a pas à venir
						reach_error = maxf(reach_error, (xf.origin - wt[k]).length() if not arm_o.has(bn) else _g[_idx[sd + "Arm"]].origin.distance_to(wt[k]) - (_m_uarm + _m_farm))
					xf.origin = xf.origin.lerp(arm_o.get(bn, xf.origin), g_snap[k])
					var dh := hdir[k]
					if k == 1 and _air_hand > 0.0 and on_board:
						# en chemin la main reste dans l'axe de l'avant-bras, sans torsion ; au bout, paume sur la sangle
						var i_fa := int(_idx[sd + "ForeArm"])
						var fb := (_g[i_fa].basis * _rest[i_fa].basis.inverse()).orthonormalized()
						var ah := smoothstep(0.0, 1.0, _air_hand)
						hpalm[k] = hpalm[k].slerp((fb * _palm(sd)).normalized(), minf(ah * 2.0, 1.0)).slerp(-_strap_g.basis.y, maxf(ah * 2.0 - 1.0, 0.0)).normalized()
					var pn := hpalm[k] - dh * hpalm[k].dot(dh)
					pn = pn.normalized() if pn.length_squared() > 1e-6 else Vector3.DOWN
					xf.basis = _aim_frame(_rp(sd + "HandMiddle1") - _rp(sd + "Hand"), _palm(sd), dh, pn) * _rest[i].basis
					# retouche F4 "Main" en rotation (anneaux) : tourne la main seule autour du poignet ;
					# les doigts suivent, rien d'autre ne bouge (remi 22 déc. : elle ne faisait rien)
					if _tw > 0.0:
						# main tenue sur le tube : déjà appliquée autour du tube (roll_o)
						var rh := Basis(Quaternion.IDENTITY.slerp(Quaternion(_tune_r("main" + ("_av" if k == 0 else "_ar"))), 1.0 - g_snap[k]))
						if not rh.is_equal_approx(Basis.IDENTITY):
							xf.basis = rh * xf.basis
							dh = (rh * dh).normalized()
							pn = (rh * pn).normalized()
					# poignet dans les limites d'un vrai poignet (remi 1er janv. 2027 : « le poignet est tordu au
					# jibe, pas réaliste »). La prise idéale (paume à plat sur le tube) pliait le poignet jusqu'à
					# 125° et le mettait de travers de 80° pendant le passage de la voile : au-delà des limites la
					# main se réaligne sur l'avant-bras, sans bouger de place. Rien ne change en navigation.
					# (ni pendant un geste d'adversaire : la main n'est plus sur le tube, sa pose est déjà naturelle)
					if on_board and _idx.has(sd + "ForeArm") and not (k == 1 and _ge_hand > 0.0):
						var wq := _wrist_w(_wrist_limit(sd, xf.origin - _g[_idx[sd + "ForeArm"]].origin, _g[_idx[sd + "ForeArm"]].basis, xf.basis, dh, pn))
						if not wq.is_equal_approx(Basis.IDENTITY):
							xf.basis = wq * xf.basis
							dh = (wq * dh).normalized()
							pn = (wq * pn).normalized()
					curl[sd] = dh.cross(pn).normalized()
					fing[sd] = [dh, pn, k]
				_:
					if part.begins_with("ForeArmTwist") and lim.has(sd + "ForeArm"):
						# avant-bras vrillé progressivement du coude à la main (RiderHands.TWIST_N)
						if part.ends_with("1"):
							_tw_arm[k] = _fore_twist(sd, _tw_arm[k])
							_swivel(k, on_board and hand_w < 1.0 and g_snap[k] > 0.5 and not (k == 1 and _ge_hand > 0.0), _g[_idx[sd + "Arm"]].origin, xf.origin, _g[_idx[sd + "Hand"]].origin, _tn_g[k])
						var ax_t := (_g[_idx[sd + "Hand"]].origin - xf.origin).normalized()
						xf.basis = Basis(ax_t, _tw_arm[k] * float(part.right(1).to_int()) / RiderHands.TWIST_N) * xf.basis
					# doigts enroulés autour du tube
					if curl.has(sd) and part.begins_with("Hand") and (bn.ends_with("1") or bn.ends_with("2") or bn.ends_with("3")):
						var thumb := bn.contains("Thumb")
						var b_in := xf.basis
						if on_board and tube.length_squared() > 1e-4 and _child[i] >= 0 and _off_w[int(fing[sd][2])] < 0.999:
							# remi 13 déc. : prise de barre. Chaque phalange est posée sur le tube :
							# doigts par-dessus qui s'enroulent côté opposé, pouce qui passe dessous.
							var hk := int(fing[sd][2])
							var b_rel := xf.basis
							# pose figée (23 déc.) : rotation fixe dans le repère de la main, aucun calcul de contact
							var gk: Vector3 = (grip_fix[sd] as Dictionary).get(bn.substr(sd.length() + 4), Vector3.ZERO) * GRIP_CLOSE
							var hb := Basis(fing[sd][0], fing[sd][1], (fing[sd][0] as Vector3).cross(fing[sd][1]))
							# main en biais : les doigts pivotent à leur base et restent en travers du tube
							var pn_f: Vector3 = fing[sd][1]
							var x_f := _tn_g[hk].cross(pn_f)
							if g_snap[hk] > 0.5 and x_f.length_squared() > 0.25:
								x_f = x_f.normalized() * (1.0 if x_f.dot(fing[sd][0]) >= 0.0 else -1.0)
								var th := clampf(x_f.signed_angle_to(fing[sd][0], pn_f), -YAW_MAX, YAW_MAX)
								hb = Basis(pn_f, -th) * hb
								if bn.ends_with("1"):
									xf.basis = Basis(pn_f, -th) * xf.basis
								var mir := 1.0 if sd == "Right" else -1.0
								var gy: Vector3 = (GRIP_YAW[1 if th * mir > 0.0 else 0] as Dictionary).get(bn.substr(sd.length() + 4), Vector3.INF)
								if gy != Vector3.INF:
									gk = gk.lerp(gy * Vector3(mir, mir, 1.0) * GRIP_CLOSE, absf(rad_to_deg(th)) / GRIP_YAW_DEG)
							var dl := Basis(Vector3(0, 0, 1), deg_to_rad(gk.z)) * Basis(Vector3(0, 1, 0), deg_to_rad(gk.y)) * Basis(Vector3(1, 0, 0), deg_to_rad(gk.x))
							xf.basis = (hb * dl * hb.inverse()) * xf.basis
							if _off_w[hk] > 0.001:
								# fondu vers les doigts relâchés (main hors de portée), jamais d'un coup
								var a_rel := (0.4 if thumb else (1.15 if bn.ends_with("1") else (1.25 if bn.ends_with("2") else 0.8))) * ((_ge_curl() if _ge_hand > 0.0 else lerpf(1.0, AIR_GRAB_CURL, _air_hand)) if hk == 1 else 1.0)
								b_rel = Basis(curl[sd], a_rel) * b_rel
								var sc_b := xf.basis.get_scale()
								xf.basis = Basis(Quaternion(xf.basis.orthonormalized()).slerp(Quaternion(b_rel.orthonormalized()), smoothstep(0.0, 1.0, _off_w[hk]))).scaled(sc_b)
						else:
							var ang := 0.4 if thumb else (1.15 if bn.ends_with("1") else (1.25 if bn.ends_with("2") else 0.8))
							if int(fing[sd][2]) == 1 and on_board:
								ang *= _ge_curl() if _ge_hand > 0.0 else lerpf(1.0, AIR_GRAB_CURL, _air_hand)   # doigts autour de la sangle, pas en poing
							if hand_off[int(fing[sd][2])]:
								pass             # 22 déc. : plus de main ouverte (remi : « quelle horreur »), le poing reste fermé
							xf.basis = Basis(curl[sd], ang) * xf.basis
						# main lâchée (virement) : doigts ouverts, fondus avec la prise
						var op_w := _open_w[int(fing[sd][2])]
						if op_w > 0.001 and on_board:
							var b_op := Basis(curl[sd], OPEN_CURL[(3 if thumb else 0) + bn.right(1).to_int() - 1]) * b_in
							if thumb and bn.ends_with("1"):
								b_op = Basis((fing[sd][1] as Vector3).normalized(), THUMB_OUT * (1.0 if sd == "Left" else -1.0)) * b_op
							var sc_o := xf.basis.get_scale()
							xf.basis = Basis(Quaternion(xf.basis.orthonormalized()).slerp(Quaternion(b_op.orthonormalized()), smoothstep(0.0, 1.0, op_w))).scaled(sc_o)
						# retouche F4 doigts / pouce (X = fermer +, ouvrir -), ajoutée après la prise du tube
						# (remi 19 déc. : les curseurs ne faisaient rien depuis la prise de barre)
						if _tw > 0.0:
							var tpt := ("pouce" if thumb else "doigts") + ("_av" if int(fing[sd][2]) == 0 else "_ar")
							# X ferme / ouvre, Y écarte, Z tourne autour du doigt (Y et Z ne faisaient rien)
							var rr: Vector3 = _tb(tpt)["r"]
							if absf(rr.x) > 0.01:
								xf.basis = Basis(curl[sd], deg_to_rad(rr.x)) * xf.basis
							if absf(rr.y) > 0.01:
								xf.basis = Basis((fing[sd][1] as Vector3).normalized(), deg_to_rad(rr.y)) * xf.basis
							if absf(rr.z) > 0.01:
								xf.basis = Basis((fing[sd][0] as Vector3).normalized(), deg_to_rad(rr.z)) * xf.basis
		_g[i] = xf
	if _xf_t > 0.0 and _xf_from.size() == n:
		var dur := XF_DUR * (1.0 if on_board else 0.55)
		var w := smoothstep(0.0, 1.0, 1.0 - _xf_t / dur)
		for i in n:
			var a := _xf_from[i]
			var b := _g[i]
			var q := Quaternion(a.basis.orthonormalized()).slerp(Quaternion(b.basis.orthonormalized()), w)
			_g[i] = Transform3D(Basis(q).scaled(b.basis.get_scale()), a.origin.lerp(b.origin, w))
		_xf_t -= _sm_dt
	for i in n:
		var pi := _par[i]
		var loc := _g[i] if pi < 0 else _g[pi].affine_inverse() * _g[i]
		_sk.set_bone_pose_position(i, loc.origin)
		var lq := Quaternion(loc.basis.orthonormalized())
		_sk.set_bone_pose_rotation(i, lq)
		if i == _idx.get("Head", -1):
			head_q = lq
		elif i == _idx.get("neck", -1):
			neck_q = lq
	pose_rev += 1
	_scale_head()
	# bout de harnais accroché : V du crochet aux deux attaches du wishbone
	var vis := _hooked and on_board and _flail_k < 0.05 and _ha != _hb
	var hook := _g[_idx["Hips"]] * (_rest[_idx["Hips"]].affine_inverse() * _hook_rest)
	# 21 déc. : le bout accroché est dessiné par le gréement (harness_line.gd), plus par ces 2 cylindres
	hook_on = vis
	hook_global = global_transform * hook if is_inside_tree() else hook
	hook_len = x_len
	for k in 2:
		_mlines[k].visible = false
		if false:
			var b: Vector3 = _ha if k == 0 else _hb
			var d := b - hook
			if d.length_squared() < 1e-6:
				_mlines[k].visible = false
				continue
			_mlines[k].transform = Transform3D(_frame(d, Vector3.FORWARD).scaled_local(Vector3(1.0, d.length(), 1.0)), (hook + b) * 0.5)



func _aim(i: int, c: int, dir: Vector3, pole: Vector3, rest_pole: Vector3) -> Basis:
	var r0 := _rest[c].origin - _rest[i].origin
	return _aim_frame(r0, rest_pole, dir, pole) * _rest[i].basis


var _tw_arm: Array[float] = [0.0, 0.0]   # torsion main / coude autour de l'avant-bras (rad), image d'avant

## Coude tourné autour de l'axe épaule - main (rad), lissé. Remi 26 déc. : « toujours trop tourné » : coude
## toujours vers le bas, la main sur le tube se vrillait de 70 à 125° par rapport à lui. Le coude prend la
## place où la main est la moins vrillée ET la moins de travers ; la main et le corps ne bougent pas.
const TWIST_OK := 0.6       # rad : torsion naturelle de l'avant-bras
const TWIST_MID := 0.9      # rad : milieu de la plage de torsion, main posée sur le tube
const SWIVEL_MAX := 1.3     # rad : rotation maxi du coude
const SWIVEL_RATE := 5.0    # 1/s
const SWIVEL_SPEED := 1.5   # rad/s : vitesse maxi du coude quand la meilleure place change d'un coup
const YAW_MAX := 0.28       # rad : biais maxi de la main sur le tube, vers l'axe de l'avant-bras
var _swv: Array[float] = [0.0, 0.0]
var _yaw_g: Array[float] = [0.0, 0.0]     # biais de la main (rad), lissé

## sh, el, wr : épaule, coude, poignet ; tn : axe du tube, orienté comme le biais de _grip_wrist.
func _swivel(k: int, held: bool, sh: Vector3, el: Vector3, wr: Vector3, tn: Vector3) -> void:
	var best := 0.0
	var yaw := 0.0
	var u := (wr - sh).normalized()
	var c := sh + u * (el - sh).dot(u)
	var p := (el - c).rotated(u, -_swv[k])       # rayon du coude sans rotation
	var q := u.cross(p)
	var fl := el.distance_to(wr)
	if held and tn != Vector3.ZERO and fl > 0.01:
		var free_t := _tw_arm[k] + _swv[k]       # torsion qu'aurait la main sans tourner le coude
		var k0 := (wr - c).dot(tn) / fl
		var kp := p.dot(tn) / fl
		var kq := q.dot(tn) / fl
		var cost := PackedFloat32Array()
		var n := 26
		var bi := 0
		for i in n + 1:
			var a := lerpf(-SWIVEL_MAX, SWIVEL_MAX, float(i) / n)
			var side := maxf(absf(asin(clampf(k0 - kp * cos(a) - kq * sin(a), -1.0, 1.0))) - YAW_MAX * 0.7, 0.0)
			var tw := maxf(absf(free_t - a) - TWIST_OK, 0.0)
			cost.append(side * side * 6.0 + tw * tw + a * a * 0.15)
			if cost[i] < cost[bi]:
				bi = i
		best = lerpf(-SWIVEL_MAX, SWIVEL_MAX, float(bi) / n)
		if bi > 0 and bi < n:   # creux entre deux essais : le coude ne saute pas d'un cran à l'autre
			var d2 := cost[bi - 1] - 2.0 * cost[bi] + cost[bi + 1]
			if d2 > 1e-9:
				best += 0.5 * (cost[bi - 1] - cost[bi + 1]) / d2 * 2.0 * SWIVEL_MAX / n
		yaw = clampf(asin(clampf((wr - el).dot(tn) / fl, -1.0, 1.0)), -YAW_MAX, YAW_MAX) * clampf(float(_bp.get("hg_follow", 0.35)), 0.0, 1.0)
	var r := 1.0 - exp(-SWIVEL_RATE * _sm_dt)
	# corps non détaché : bras avant replié contre le tube, le coude tourné ferait passer la main dessous
	best *= clampf(float(_bp.get("free_body", 0.0)), 0.0, 1.0)
	_swv[k] = move_toward(_swv[k], lerpf(_swv[k], best, r), SWIVEL_SPEED * _sm_dt)
	_yaw_g[k] += (yaw - _yaw_g[k]) * r


## Main au footstrap : [poignet, direction de la main] pour une épaule en `sh`. La main se pose en travers
## de la sangle, un peu en biais vers l'axe du bras.
func _strap_wrist(sh: Vector3) -> Array:
	var y := _strap_g.basis.y
	var x := _strap_g.basis.x
	var to := (_strap_g.origin - sh)
	to = (to - y * to.dot(y)).normalized()
	var z := _strap_g.basis.z * (1.0 if _strap_g.basis.z.dot(to) >= 0.0 else -1.0)
	var hd := (z + x * clampf(to.dot(x), -0.6, 0.6)).normalized()
	return [_strap_g.origin - hd * AIR_GRAB_PALM.x + y * AIR_GRAB_PALM.y, hd]


## Torsion de la main autour de l'avant-bras depuis le repos (rad), sans saut de +180 à -180 degrés.
func _fore_twist(sd: String, prev: float) -> float:
	var f := _idx[sd + "ForeArm"] as int
	var h := _idx[sd + "Hand"] as int
	var ax := (_g[h].origin - _g[f].origin).normalized()
	var q := Quaternion((_g[h].basis * _rest[h].basis.inverse()).orthonormalized()) * Quaternion((_g[f].basis * _rest[f].basis.inverse()).orthonormalized()).inverse()
	var a := prev + wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(ax), q.w) - prev, -PI, PI)
	# tour complet compté dans le sens naturel du bras (droit : négatif), sinon 156° devenait -204°
	var mid := TWIST_MID * (-1.0 if sd == "Right" else 1.0)
	return a if absf(a - mid) < PI * 1.2 else mid + wrapf(a - mid, -PI, PI)


## Normale de paume au repos : en A-pose la paume regarde la cuisse.
const WRIST_BEND_MAX := 62.0    # degrés : pli du poignet, vers la paume ou le dos de la main
const WRIST_SIDE_MAX := 30.0    # degrés : poignet de travers, vers le pouce ou l'auriculaire
const WRIST_TWIST_MID := 65.0   # degrés : vrille main / coude en navigation (gauche +, droite -)
const WRIST_TWIST_MAX := 80.0   # degrés : vrille permise de part et d'autre
const WRIST_SOFT := 12.0        # degrés : la limite s'installe en douceur sur cette marge

## Rotation à appliquer à la main (repère du perso) pour que le poignet reste dans ses limites.
## fa : coude -> poignet ; fb : base de l'os de l'avant-bras ; hb : base de la main ; dh : axe de la main
## (poignet -> base des doigts) ; pn : normale de la paume.
func _wrist_limit(sd: String, fa: Vector3, fb: Basis, hb: Basis, dh: Vector3, pn: Vector3) -> Basis:
	if fa.length_squared() < 1e-8 or dh.length_squared() < 1e-8:
		return Basis.IDENTITY
	fa = fa.normalized()
	dh = dh.normalized()
	var out := _wrist_bend(fa, dh, pn)
	# vrille autour de l'avant-bras, comparée à la pose de navigation
	var i_fa: int = _idx[sd + "ForeArm"]
	var i_h: int = _idx[sd + "Hand"]
	var f0 := fb.orthonormalized() * _rest[i_fa].basis.orthonormalized().inverse()
	var h0 := (out * hb).orthonormalized() * _rest[i_h].basis.orthonormalized().inverse()
	var q := Quaternion((f0.inverse() * h0).orthonormalized())
	var axl := (f0.inverse() * fa).normalized()
	var tw := rad_to_deg(wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axl), q.w), -PI, PI))
	var d := wrapf(tw - (WRIST_TWIST_MID if sd == "Left" else -WRIST_TWIST_MID), -180.0, 180.0)
	if absf(d) > WRIST_TWIST_MAX - WRIST_SOFT:
		var ex2 := absf(d) - (WRIST_TWIST_MAX - WRIST_SOFT)
		var to2 := WRIST_TWIST_MAX - WRIST_SOFT + WRIST_SOFT * (1.0 - exp(-ex2 / WRIST_SOFT))
		out = Basis(fa, deg_to_rad(-(absf(d) - to2) * signf(d))) * out
	return out


## Pas au virement de bord : son mouvement, validé par remi, a été réglé avec le poignet libre (la limite
## déplaçait le bassin de 2 cm). Fondu avec le poids du tour du mât.
func _wrist_w(b: Basis) -> Basis:
	if _tack_w <= 0.0 or _turn_jibe():
		return b
	return Basis(Quaternion.IDENTITY.slerp(Quaternion(b.orthonormalized()), 1.0 - _tack_w))


## Pli et travers seuls : l'axe de la main (dh) ne s'écarte de l'avant-bras (fa) que dans une ellipse.
## Appliquée autour de la prise pendant le calcul du bras : la paume reste sur le tube, la main le tient
## en biais au lieu de casser le poignet.
func _wrist_bend(fa: Vector3, dh: Vector3, pn: Vector3) -> Basis:
	if fa.length_squared() < 1e-8 or dh.length_squared() < 1e-8:
		return Basis.IDENTITY
	fa = fa.normalized()
	dh = dh.normalized()
	var out := Basis.IDENTITY
	var ang := dh.angle_to(fa)
	if ang > 0.02:
		var lat := dh.cross(pn)
		var b := -fa.dot(pn)
		var c := fa.dot(lat)
		var ph := atan2(c, b)
		var lim := deg_to_rad(1.0 / sqrt(pow(cos(ph) / WRIST_BEND_MAX, 2.0) + pow(sin(ph) / WRIST_SIDE_MAX, 2.0)))
		var soft := deg_to_rad(WRIST_SOFT)
		if ang > lim - soft:
			# au-delà de (lim - soft) l'angle tend vers lim sans jamais le dépasser, sans cassure
			var ex := ang - (lim - soft)
			var to := lim - soft + soft * (1.0 - exp(-ex / soft))
			var ax := dh.cross(fa)
			if ax.length_squared() > 1e-10:
				out = Basis(ax.normalized(), ang - to)
	return out


func _palm(sd: String) -> Vector3:
	var a := _rp(sd + "HandIndex1") - _rp(sd + "HandPinky1")
	var d := _rp(sd + "HandMiddle1") - _rp(sd + "Hand")
	var nrm := d.cross(a).normalized()
	# A-pose : la paume regarde la cuisse ; T-pose (bras à l'horizontale) : elle regarde le sol
	if absf(nrm.y) > absf(nrm.x):
		return nrm if nrm.y < 0.0 else -nrm
	var inward := Vector3(-1.0 if sd == "Left" else 1.0, 0.0, 0.0)
	return nrm if nrm.dot(inward) > 0.0 else -nrm


# --- Gestes des adversaires (1er janv. 2027, remi) --------------------------------------------------
## Regarder derrière, regarder sa montre, régler son harnais, effleurer l'eau. Une seule main lâche le
## wishbone, toujours l'arrière ; l'avant et le harnais tiennent la voile. La tête part la première, la main
## suit en arc autour du corps, le buste accompagne. Joueur : jamais lancé, tout reste à zéro.
const GEST_DUR := {"derriere": 2.9, "montre": 3.1, "harnais": 3.7, "eau": 6.1, "voile": 3.0, "etire": 3.6, "visage": 3.0, "signe": 3.2}
const GEST_HOLD := ["derriere", "voile", "etire"]     # gestes où les deux mains restent au wishbone
const GE_LEAN := 25.0          # ° : buste couché en plus, main dans l'eau
const GE_WATER_UP := 0.035     # m : poignet au-dessus de l'eau, doigts dedans
const GE_CUT := 1.5            # 1/s : retour de la main quand le geste est interrompu
var _ge := ""
var _ge_t := 0.0
var _ge_len := 1.0             # lenteur propre au rider
var _ge_cut := 1.0             # 1 = geste libre, descend à 0 quand il est interrompu
var _ge_stop := false
var _ge_hand := 0.0            # 0 = main au wishbone, 1 = arrivée
var _ge_head := 0.0
var _ge_body := 0.0
var _ge_look := Vector3.INF    # point regardé (repère de la planche), image d'avant
var _ge_side := 1.0
var _ge_ep := Vector3.ZERO     # côté du coude (perpendiculaire au bras), image d'avant
var _ge_eu := Vector3.ZERO
var _ge_fp := 0.0
var ge_plane := Plane()        # surface de l'eau dans le repère de la planche (geste « eau »)
var ge_touch := false          # doigts dans l'eau
var ge_tip := Vector3.ZERO     # bout des doigts (repère de la planche)
var watch_sd := ""             # poignet qui porte la montre

## Lance un geste. Refusé si un autre est en cours, ou si la montre n'est pas au bras arrière.
func gesture(kind: String, slow := 1.0) -> bool:
	if _ge != "" or not GEST_DUR.has(kind) or (kind == "montre" and watch_sd != _back_sd()):
		return false
	_ge = kind
	_ge_t = 0.0
	_ge_len = slow
	_ge_cut = 1.0
	_ge_stop = false
	_ge_side = _side
	_ge_look = Vector3.INF
	_ge_ep = Vector3.ZERO
	_ge_fp = 0.0
	return true

# --- Vie en navigation (remi 1er janv. 2027 : « plus les animations de corps ») ------------------------------
# Respiration et changements d'appui lents (toutes les 5 à 11 s), par-dessus la posture. Rien en première
# personne (nausée), en manoeuvre, en l'air ni pendant un geste. Amplitude : curseur F4 « head_life ».
const NL_LEAN := 2.6           # ° : buste, d'un appui à l'autre
const NL_AFT := 0.05           # bassin vers un pied ou l'autre (part de l'écart des pieds)
const NL_LEG := 0.035          # jambes un peu plus pliées
const NL_BREATH := 0.6         # ° : respiration
const NL_W := 1.7              # douceur du changement d'appui (environ 2 s)
const VIS_UP := 0.125          # m : main devant le front, depuis l'os de la tête
const VIS_OUT := 0.135
var head_q := Quaternion.IDENTITY     # pose de la tête et du cou avant les regards de rider_face.gd
var neck_q := Quaternion.IDENTITY
var head_dir := Basis.IDENTITY
var head_rel := 0.0            # rad : lacet de la tête par rapport aux épaules
var pose_rev := 0
var _nl_w := 0.0
var _nl_turn := 0.0            # rad : regard en cours (rider_face.gd)
var _nl_cd := 3.0
var _nl_to := Vector3.ZERO
var _nl := Vector3.ZERO
var _nl_v := Vector3.ZERO
var _nl_t := 0.0
var _nl_rng := RandomNumberGenerator.new()
static var _nl_n := 0

func head_life() -> float:
	return float(_bp.get("head_life", 1.0))

## Vrai quand il navigue sans rien faire de particulier : il peut regarder autour de lui.
func head_calm() -> bool:
	return _ge == "" and head_calm_base()

func head_calm_base() -> bool:
	return _fall_kind == "" and _man == "" and _tack_w <= 0.0 and _air_w <= 0.0 and absf(_look_turn) < 0.35 and not hide_head

func _nav_life() -> void:
	if _nl_n == 0 or _nl_t == 0.0:
		_nl_n += 1
		_nl_rng.seed = _nl_n * 7919
		_nl_t = _nl_rng.randf_range(1.0, 60.0)
	var dt := maxf(_sm_dt, 0.0)
	var on := _fall_kind == "" and _man == "" and _tack_w <= 0.0 and _air_w <= 0.0 and _tune_w == 0 and not hide_head
	_nl_w = move_toward(_nl_w, minf(head_life(), 1.0) if on else 0.0, dt * (0.5 if on else 2.5))
	if _nl_w <= 0.0:
		_nl_turn = 0.0
		return
	_nl_t += dt
	_nl_cd -= dt
	if _nl_cd <= 0.0:
		_nl_cd = _nl_rng.randf_range(5.0, 11.0)
		_nl_to = Vector3(_nl_rng.randf_range(-1.0, 1.0), _nl_rng.randf_range(-1.0, 1.0), _nl_rng.randf_range(0.0, 1.0))
	_nl_v += ((_nl_to - _nl) * NL_W * NL_W - _nl_v * 2.0 * NL_W) * minf(dt, 0.05)
	_nl += _nl_v * minf(dt, 0.05)
	var k := smoothstep(0.0, 1.0, _nl_w) * maxf(head_life(), 1.0)
	_style_lean += deg_to_rad(NL_LEAN * _nl.x + NL_BREATH * sin(_nl_t * 1.55)) * k
	_bp["hip_back"] = float(_bp.get("hip_back", 0.5)) + NL_AFT * _nl.y * k
	_bp["leg_ext"] = float(_bp.get("leg_ext", 0.9)) - NL_LEG * _nl.z * k
	var face := _sk.get_parent().get_node_or_null("RiderFace") if _nl_face == null else _nl_face
	_nl_face = face
	_nl_turn = float(face._hd.x) if face != null else 0.0

var _nl_face: Node

func gesture_name() -> String:
	return _ge

## La main revient au wishbone en douceur, d'où qu'elle soit.
func gesture_stop() -> void:
	_ge_stop = true

func _back_sd() -> String:
	return "Left" if _side > 0.0 else "Right"

## Monte de a à b, redescend de c à d, départ et arrivée sans à-coup (accélération nulle aux deux bouts).
func _ge_env(a: float, b: float, c: float, d: float) -> float:
	var t := _ge_t / _ge_len
	var x := clampf((t - a) / (b - a), 0.0, 1.0) if t < c else clampf((d - t) / (d - c), 0.0, 1.0)
	return x * x * x * (10.0 + x * (6.0 * x - 15.0))

func _ge_step(on_board: bool) -> void:
	_ge_hand = 0.0
	_ge_head = 0.0
	_ge_body = 0.0
	if _ge == "":
		return
	_ge_t += maxf(_sm_dt, 0.0)
	if not on_board or _side != _ge_side or _air_w > 0.3:
		_ge = ""
		ge_touch = false
		return
	if _man != "" or _ge_stop:
		_ge_cut -= GE_CUT * maxf(_sm_dt, 0.0)
	if _ge_cut <= 0.0 or _ge_t >= float(GEST_DUR[_ge]) * _ge_len:
		_ge = ""
		ge_touch = false
		return
	match _ge:
		"derriere":
			_ge_head = _ge_env(0.0, 0.8, 1.9, 2.8)
			_ge_body = _ge_env(0.12, 1.0, 1.8, 2.9)
		"montre":
			_ge_head = _ge_env(0.25, 0.8, 2.0, 2.6)
			_ge_hand = _ge_env(0.0, 0.85, 2.1, 3.0)
			_ge_body = _ge_env(0.0, 0.9, 2.0, 3.1)
		"harnais":
			_ge_head = _ge_env(0.0, 0.5, 2.5, 3.1)
			_ge_hand = _ge_env(0.15, 0.9, 2.75, 3.6)
			_ge_body = _ge_env(0.1, 1.0, 2.6, 3.7)
		"eau":
			_ge_body = _ge_env(0.0, 1.6, 4.3, 6.0)
			_ge_head = _ge_env(0.3, 1.3, 3.0, 4.0)
			_ge_hand = _ge_env(0.5, 1.8, 4.3, 5.8)
		"voile":
			_ge_head = _ge_env(0.0, 0.9, 2.0, 2.9)
			_ge_body = _ge_env(0.1, 1.1, 1.9, 3.0)
		"etire":
			_ge_head = _ge_env(0.0, 0.7, 2.7, 3.5)
			_ge_body = _ge_env(0.0, 0.9, 2.5, 3.6)
		"visage":
			_ge_hand = _ge_env(0.0, 0.95, 1.9, 2.9)
			_ge_head = _ge_env(0.25, 0.95, 1.8, 2.6)
			_ge_body = _ge_env(0.0, 0.9, 1.9, 3.0)
		"signe":
			_ge_head = _ge_env(0.0, 0.6, 2.2, 3.0)
			_ge_hand = _ge_env(0.1, 1.0, 2.1, 3.1)
			_ge_body = _ge_env(0.0, 0.9, 2.1, 3.2)
	var c := smoothstep(0.0, 1.0, _ge_cut)
	_ge_hand *= c
	_ge_head *= c
	_ge_body *= c

## Écart de voile demandé par le geste (degrés : au vent, vers l'arrière) : elle se couche avec le corps.
func ge_sail() -> Vector2:
	return Vector2(14.0, 3.0) * _ge_body if _ge == "eau" else Vector2.ZERO

## Main libre : [poignet, direction de la main, paume, côté du coude, passage entre le tube et l'arrivée].
func _ge_target(sh: Vector3, mid: Vector3, chest: Basis, s: float) -> Array:
	var out := (sh - mid)
	out = (out - chest.y * out.dot(chest.y)).normalized()     # du buste vers l'épaule de cette main
	var fw := chest.z.normalized()
	var up := chest.y.normalized()
	var t := _ge_t / _ge_len
	match _ge:
		"montre":
			var w := mid + fw * (0.27 + 0.004 * sin(t * 3.1)) + up * (-0.1 + 0.006 * sin(t * 2.3)) + out * 0.12
			var eye := _g[_idx["Head"]].origin
			return [w, (-out * 0.93 + fw * 0.2 + up * 0.22).normalized(), ((w - eye).normalized() - up * 1.3).normalized(), out * 0.75 - up * 0.65, (sh + w) * 0.5 + fw * 0.3]
		"harnais":
			var hk := _g[_idx["Hips"]] * (_rest[_idx["Hips"]].affine_inverse() * _hook_rest)
			# deux tractions sur la boucle, la seconde plus courte
			var tug := exp(-pow((t - 1.45) / 0.16, 2.0)) + 0.65 * exp(-pow((t - 2.1) / 0.14, 2.0))
			var w := hk + up * (0.055 + 0.04 * tug) + out * (0.085 + 0.012 * sin(t * 5.0)) + fw * (0.05 + 0.012 * tug)
			return [w, (-up * 0.72 - out * 0.62 - fw * 0.1).normalized(), -fw, out * 0.85 - fw * 0.35 - up * 0.1, (sh + w) * 0.5 + fw * 0.22 + out * 0.08]
		"visage":
			# le dos de la main essuie le front et les yeux, de l'extérieur vers le nez et retour
			var hx := _g[_idx["Head"]]
			var hb := (hx.basis * _rest[_idx["Head"]].basis.inverse()).orthonormalized()
			var sx := 1.0 if _back_sd() == "Left" else -1.0
			var wipe := smoothstep(0.9, 1.35, t) - 0.8 * smoothstep(1.4, 1.9, t)
			var w := hx.origin + hb * Vector3(sx * lerpf(0.165, 0.085, wipe), VIS_UP - 0.03 * wipe, VIS_OUT + 0.012 * wipe)
			return [w, (hb * Vector3(-sx * 0.97, 0.16, 0.06)).normalized(), (hb * Vector3(sx * 0.10, 0.10, 0.98)).normalized(), out * 0.8 - up * 0.55, (sh + w) * 0.5 + fw * 0.26 + out * 0.06]
		"signe":
			# main levée à hauteur de tête, deux petits balancements
			var wv := 0.045 * sin((t - 1.0) * 9.0) * smoothstep(0.9, 1.2, t) * (1.0 - smoothstep(1.9, 2.2, t))
			var w := sh + up * 0.33 + out * (0.17 + wv) + fw * 0.20
			return [w, (up * 0.95 + out * (0.15 + wv * 4.0)).normalized(), (fw * 0.9 + out * 0.3).normalized(), out * 0.9 - up * 0.3, (sh + w) * 0.5 + fw * 0.28 + out * 0.1]
		_:
			var n := ge_plane.normal if ge_plane.normal != Vector3.ZERO else Vector3.UP
			var w := sh + Vector3(s * 0.16, 0.0, 0.2)
			w -= n * (ge_plane.distance_to(w) - GE_WATER_UP - 0.008 * sin(t * 6.0))
			return [w, Vector3(s * 0.12, -0.5, 0.86).normalized(), Vector3(0.0, -0.86, -0.5), Vector3(s * 0.35, 0.25, 0.9), sh + Vector3(s * 0.14, -0.22, 0.46)]

## Côté du coude pendant le geste : il suit le bras et tourne autour de lui à vitesse bornée. Visé d'un coup, il
## passait d'un côté à l'autre en une image quand la main longe le corps. `e0` : coude qui tiendrait le tube.
func _ge_elbow(u: Vector3, e0: Vector3, goal: Vector3, f: float) -> Vector3:
	var home := (e0 - u * e0.dot(u))
	home = home.normalized() if home.length_squared() > 1e-6 else goal
	if _ge_ep == Vector3.ZERO:
		_ge_ep = home
	else:
		_ge_ep = Quaternion(_ge_eu, u) * _ge_ep if _ge_eu.dot(u) > -0.99 else _ge_ep
	_ge_eu = u
	var p := (_ge_ep - u * _ge_ep.dot(u)).normalized()
	var g := goal - u * goal.dot(u)
	g = g.normalized() if g.length_squared() > 1e-4 else p
	var back := f < _ge_fp     # main qui revient : le coude reprend sa place sur le wishbone
	_ge_fp = f
	var w := smoothstep(0.35, 0.95, f) if back else smoothstep(0.0, 0.5, f)
	var a := p.signed_angle_to(home, u) * (1.0 - w) + p.signed_angle_to(g, u) * w
	p = p.rotated(u, a * (1.0 - exp(-9.0 * _sm_dt)))
	_ge_ep = p
	return p.slerp(home, 1.0 - smoothstep(0.0, 0.12, f)) if p.dot(home) > -0.98 else p

## Doigts de la main libre : elle s'ouvre en lâchant le tube, puis prend la forme du geste (1 = poing).
func _ge_curl() -> float:
	return lerpf(0.45, {"montre": 0.75, "harnais": 0.8, "eau": 0.12, "visage": 0.14, "signe": 0.08}.get(_ge, 0.6), smoothstep(0.2, 0.9, _ge_hand))

## Petite montre de sport, au poignet demandé (adversaires).
func set_watch(sd: String) -> void:
	watch_sd = sd
	var bn := sd + "Hand"
	var wr := _rp(bn)
	var ax := (wr - _rp(sd + "ForeArm")).normalized()
	var nrm := -_palm(sd)
	nrm = (nrm - ax * nrm.dot(ax)).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var band := CylinderMesh.new()
	band.top_radius = 1.0
	band.bottom_radius = 1.0
	band.height = 0.02
	band.radial_segments = 14
	band.rings = 1
	band.cap_top = false
	band.cap_bottom = false
	st.append_from(band, 0, Transform3D(Basis.from_scale(Vector3(0.031, 1.0, 0.026)), Vector3.ZERO))
	var dial := CylinderMesh.new()
	dial.top_radius = 0.0165
	dial.bottom_radius = 0.0185
	dial.height = 0.01
	dial.radial_segments = 14
	dial.rings = 1
	st.append_from(dial, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, 0.029)))
	var mi := MeshInstance3D.new()
	mi.name = "Montre"
	mi.mesh = st.commit()
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.03, 0.03, 0.035)
	mt.roughness = 0.35
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mt
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 35.0
	var ba := BoneAttachment3D.new()
	ba.bone_name = bn
	_sk.add_child(ba)
	ba.add_child(mi)
	# axe du bracelet = avant-bras, cadran sur le dos du poignet
	mi.transform = _rest[_idx[bn]].affine_inverse() * Transform3D(Basis(ax.cross(nrm), ax, nrm), wr - ax * 0.03)

## Recalage instantané (téléport après une chute) : ressorts remis à zéro au prochain calcul.
func snap_pose() -> void:
	_xf_t = 0.0
	_xf_skip = true
	_ep_s = [Vector3.ZERO, Vector3.ZERO]
	_fa_lp = [Vector3.ZERO, Vector3.ZERO]
	_ch_lp = [Vector3.ZERO, Vector3.ZERO]
	_away = [Vector3.ZERO, Vector3.ZERO]
	_away_new = [Vector3.ZERO, Vector3.ZERO]
	_away_t = [0.0, 0.0]
	_gr_init = [false, false]
	_sg_a = [0.0, 0.0]
	_kp_s = [Vector3.ZERO, Vector3.ZERO]
	_kn_ok = [false, false]
	_lean_s = _lean_fix
	_sm_init = false
	_ws_ok = false
	_ws_w = 0.0
	_plk_init = false
	_pn_prev = [Vector3.ZERO, Vector3.ZERO]
	_sm.clear()
	_sm_us = 0
	_flail_k = 0.0
	_q_ok = [false, false]
