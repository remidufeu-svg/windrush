class_name SailRig
extends Node3D
## Gréement de slalom 7,8 m² (esprit Warp : guindant 488 cm, wishbone 216 cm, 7 lattes,
## 4 cambers, mât 460 cm + rallonge). Origine = pied de mât, +Y le long du mât,
## corde vers +Z quand l'angle d'écoute vaut 0. `main` règle le transform (quête, inclinaison).
## La voile (13 × 29 sommets), le fourreau et les bouts de harnais sont reconstruits à chaque
## appel de `set_state` dans des tableaux réutilisés.

const G := preload("res://scripts/player/gear.gd")
## Décor procédural de la toile (remi 14 déc. : plus de voile texturée), page CUSTOM.
const SailDesign := preload("res://scripts/player/sail_design.gd")
const Custom := preload("res://scripts/core/custom.gd")
## Tire-veille (21 déc.) : élastique froncé, ruban SHOTSAIL, physique simplifiée (uphaul.gd).
const Uphaul := preload("res://scripts/player/uphaul.gd")
## Wishbone détaillé (remi 21 déc.) : tête, mousse, extension graduée, embout, palan de bordure.
const BoomBuild := preload("res://scripts/player/boom_build.gd")

const EXT_Y0 := G.FOOT_TOP    # bas de la rallonge (au-dessus du cardan)
## Point d'amure : la voile descend avec le pied de mât. remi, 1er janv. 2027 : pied de mât raccourci de
## 3,5 cm pour rapprocher la voile de la planche ; le wishbone (BOOM_H) et donc les mains ne bougent pas.
const TACK_Y := G.FOOT_TOP + 0.03
const FOOT_LOW := 0.10 - TACK_Y   # m : toute la bordure descend d'autant
## Hauteur du wishbone sur le mât (identique pour toutes les tailles) : réglable dans Matériel
## (Settings.boom_h 0..1 -> BOOM_LO..BOOM_HI), 1,44 m au milieu.
const BOOM_LO := 1.29
const BOOM_HI := 1.45
## Modèles de wishbone (design["boom_model"]) : 0 aluminium, 1 carbone, 2 carbone PRO (bordure réglable en nav).
const BM_ALU := 0
const BM_CARBON := 1
const BM_PRO := 2
var BOOM_H := 1.37
## Référence Warp 7,8 m² ; les autres tailles suivent la racine de la surface.
const REF_AREA := 7.8
const REF_LUFF := 4.88
const REF_BOOM := 2.12
const REF_MAST := 4.60
const COLS := 14
## Position des colonnes le long de la corde : resserrées au point d'écoute pour une encoche nette.
const COL_U := [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.78, 0.86, 0.885, 0.93, 0.965, 1.0]
## Coins de la bordure : bas de l'encoche (FOOT_U2) et haut de l'encoche (FOOT_U1).
const FOOT_U2 := 0.86
const FOOT_U1 := 0.93
## Creux de la bordure vers le pont, en m pour la voile de référence (0 = ligne droite).
## Le même sur toutes les voiles que sur la foil race : à 0,38 m, un rabat pendait et traversait la
## planche (remi, 1er janv. 2027).
const FOOT_SAG := 0.10
## Part du creux gardée (0..1) : la planche la réduit quand le mât se couche, pour que la bordure
## ne traverse pas le pont (racing jibe, sauts).
var foot_sag_k := 1.0
const ROWS := 29
const BATTENS := [0.1, 0.26, 0.42, 0.57, 0.71, 0.85]
const SHORT_FROM := 4          # lattes du haut (index >= 4) : ne vont pas jusqu'au mât
const SHORT_C := 2             # colonne où elles commencent
const HAND_FRONT_M := 0.16    # main avant : recul depuis la tête du wishbone (m), le même sur toutes les tailles
const HAND_FRONT_FOIL := 0.36  # la même en windfoil en vol : juste devant le bout de harnais (remi 1er janv. : « main trop devant »)
const HAND_S_FRONT_MAN := 0.18   # main avant pendant les jibes et le waterstart (part de la longueur) : prise sur laquelle ils ont été réglés
const HAND_S_BACK := 0.40     # main arrière pendant les jibes et le waterstart (0 = tête, 1 = arrière), elle y bouge avec l'écoute
const HAND_S_BACK_FIX := 0.42 # main arrière en navigation : place fixe
const HAND_LINE_CLEAR := 0.12 # m : du centre de la main arrière à l'attache arrière du bout de harnais, au moins
const HARNESS_S0 := 0.25      # attaches du bout de harnais (sangles autour du tube)
const HARNESS_S1 := 0.33
const TuningRig := preload("res://scripts/core/tuning.gd")
const SLEEVE_P := 8           # points par section du fourreau
const LINE_DROP := 0.24         # bout de harnais libre : profondeur du V sous le wishbone
const LINE_P := 23            # points par bout de harnais (boucle en goutte)
const LINE_S := 8             # côtés de la section du bout
const CORD_P := 12            # cordelette de réglage qui pend, avec son nœud
const CORD_S := 4
const LINE_PER := LINE_P * LINE_S + CORD_P * CORD_S
const BATTEN_P := 4           # points par section de latte (voile course)
const BATTEN_R := COLS + 2    # sections par latte : came, fourreau, puis une par colonne
## Modèles : "slalom" (voile de base) et "race" (« Voile course » : haute et étroite,
## têtière coupée en biais, 7 lattes à fourreaux turquoise et cames visibles, plus raide).
## "rafale" (« RafaleSail ») : voile de course 3 cambers, plus rigide, plus creuse devant et
## plus lourde ; guindant courbe, têtière large coupée à plat, chute presque droite.
## "foil" (« SHOTSAIL FOIL RACE ») : voile de windfoil sportive, wishbone court (la bordure ne touche pas
## l'eau en vol), guindant un peu plus court, creux plus faible, têtière large, 3 cams.
const SAIL_MODELS := ["slalom", "race", "rafale", "foil", "wave"]
## Voile WAVE (remi 18 déc.) : contour vectorisé sur la photo de référence (voile_wave_a), en pixels
## de la photo. y = hauteur (1455 pied de mât, 48 tête), z = distance au guindant (bord du mât).
const WAVE_AREA_PX := 554949.0   # surface du contour en px2 (= la taille nominale de la voile)
const WAVE_LUFF_PX := 1407.0     # guindant en px
const WV_YCLEW := 1102.0
const WV_YHEAD := 85.0           # coin haut de la chute
const WV_YTOP := 48.0
const WV_YTACK := 1455.0
const WAVE_ZCLEW := 578.0
const WAVE_LEECH := [578.0,570.1,562.2,554.5,546.8,539.0,531.1,522.9,514.5,505.6,496.3,486.5,476.1,465.3,453.8,441.8,429.2,416.0,402.2,387.9,373.2,358.0,342.4,326.5,310.3,294.0,277.6,261.2,245.0]   # chute : une valeur par rangée (point d'écoute -> têtière)
const WAVE_FOOT := [[1458.5, 0.0], [1420.0, 62.0], [1382.3, 119.0], [1348.3, 175.0], [1316.7, 230.0], [1286.1, 289.0], [1255.1, 347.0], [1222.4, 405.0], [1194.1, 451.4], [1163.2, 498.8], [1152.9, 513.0], [1133.4, 538.9], [1117.3, 558.5], [1105.1, 578.0]]   # bordure : une valeur [y, z] par colonne (amure -> écoute)
const BATTENS_WAVE := [0.375, 0.70, 0.975]   # lattes lues sur la photo (poches à y = 720, 390, 105)
const RACE_TURQ := Color(0.25, 0.82, 0.8)
const RAFALE_TEAL := Color(0.015, 0.2, 0.23)
const RAFALE_ORANGE := Color(0.9, 0.3, 0.02)

var accent := Color(0.93, 0.3, 0.08)
var area_m2 := REF_AREA
var outhaul := 0.5            # 0 bordure molle (creux, chute fermée) .. 1 dure (plate, chute ouverte)
var model := "slalom"
var _race := false
var _rafale := false
var _foil := false
var _wave := false
var _bat: Array = BATTENS
var _wv_clew := Vector3.ZERO
var _wv_sxz := 0.003
var _notch_k := 0.1           # recul du bout du wishbone devant le point d'écoute (fraction de _boom_len)
var _wave_font: FontVariation
var _size_now := ""
var _clew_gap := 0.05         # recul du point d'écoute par rapport au bout du wishbone

var _k := 1.0                 # échelle linéaire = sqrt(surface / 7,8)
var _head_y := TACK_Y + REF_LUFF
var _mast_top_y := TACK_Y + REF_LUFF
var _mast_base_y := TACK_Y + REF_LUFF - REF_MAST
var _boom_len := REF_BOOM
var _spars: MeshInstance3D
var boom_model := BM_CARBON
var _clew_mi: MeshInstance3D
var _boom_lbl: Array[Label3D] = []

var _turn: Node3D
var _sail_mi: MeshInstance3D
var _foot_mi: MeshInstance3D
## Écart entre le bas du gréement et le pied de mât (repère tourné) : voir set_foot_shift.
var _foot_d := Vector3.ZERO
var _mesh: ArrayMesh
var _mat_sail: ShaderMaterial
const SH_SAIL := preload("res://shaders/sail.gdshader")
const SH_SAIL_AI := preload("res://shaders/sail_ai.gdshader")
const SH_SAIL_BAKE := preload("res://shaders/sail_bake.gdshader")
## Décor de la voile (SailDesign) : celui du joueur pour ce modèle de voile par défaut, suivi en direct quand il change
## dans CUSTOM ; les IA posent le leur avec set_design (follow_player passe à false).
var design: Dictionary = {}
var follow_player := true
var _mat_spars: ShaderMaterial
var _mat_boom: ShaderMaterial
## petite image de la voile pour son reflet dans la mer (créée à la demande, joueur seulement)
var _bake_vp: SubViewport
var _bake_mat: ShaderMaterial
var _mat_sleeve: ShaderMaterial
var _mat_line: StandardMaterial3D

var _rot := 0.0
var _belly := -1.0
var _clock := 0.0
var _side := 1.0
var _hooked := false
var _camber := 0.6
var _twist := 0.3
var _flutter := 0.0

var _sv := PackedVector3Array()
var _sn := PackedVector3Array()
var _suv := PackedVector2Array()
var _si := PackedInt32Array()
var _kv := PackedVector3Array()
var _kn := PackedVector3Array()
var _ku := PackedVector2Array()    # UV du fourreau : (distance au milieu avant, hauteur y) en m
var _ku2 := PackedVector2Array()   # UV2 : (distance milieu avant -> bord de fuite, hauteur au-dessus du pied)
const SH_SLEEVE := preload("res://shaders/sleeve.gdshader")
const SH_BATTEN := preload("res://shaders/batten.gdshader")
var _ki := PackedInt32Array()
var _lv := PackedVector3Array()
var _ln := PackedVector3Array()
var _li := PackedInt32Array()
var _lc := PackedColorArray()
var _bv := PackedVector3Array()
var _bn := PackedVector3Array()
var _bc := PackedColorArray()
var _bi := PackedInt32Array()
var _mat_batten: ShaderMaterial
var _arr := []
var _brand_lbl: Array[Label3D] = []
var _size_lbl: Array[Label3D] = []   # taille de la voile en blanc, bas du fourreau
var _suv2 := PackedVector2Array()
## Agitation du haut de chute sans latte (0 = vent nul, ~1 = vent apparent 14 m/s).
var head_flick := 0.4
var _hands := {"front": Vector3.ZERO, "back": Vector3.ZERO}
## glissement des mains le long du wishbone (0 = prise de base, 1 = mains reculées, voile bordée
## et vitesse) ; la main arrière part d'abord, l'avant suit : petits pas de main, pas de glissade
var _hs_f := 0.0
var _hs_b := 0.0
var _harness := [Vector3.ZERO, Vector3.ZERO]
## perfs : fourreau, lettrage et bouts de harnais ne sont recalculés que quand ce dont ils
## dépendent change (creux, taille de voile ; gravité vue du gréement, harnais, amure)
var _kv_key := []
var _ln_down := Vector3.ZERO
var _ln_key := []
# remi 13 déc. : bout de harnais libre = même style que le V accroché (deux brins droits
# vers un point bas), et dynamique : le point bas est un pendule qui balance avec le gréement
var _lb: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]    # point bas de chaque boucle (repère tournant)
var _lbv: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _lb_built: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _ln_dt := 0.0
# tire-veille : tendu entre la tête du wishbone et le pied de mât
var _uphaul: Uphaul
var _uh_key := []
var _tb_key := Vector4.ZERO
var _tb_pts := PackedVector3Array()    # 41 points par bras (tube_near)
var _tb_a := PackedVector3Array()      # 24 segments par bras (tube_tangent_at)
var _tb_ab := PackedVector3Array()
var uh_near := true      # adversaires : faux au loin (ai_crowd.gd), le tire-veille n'est plus animé
var _uh_pos := Vector3.ZERO
var _uh_speed := 0.0
## perfs : valeurs par colonne de la grille de la voile (bordure, têtière, profil), une fois par image
var _c_fu := PackedVector3Array()
var _c_tu := PackedVector3Array()
var _c_prof := PackedFloat64Array()
var _c_hf := PackedFloat64Array()
var _c_lk := PackedFloat64Array()
var _c_trig := PackedFloat64Array()
# perfs (14 déc.) : deux maillages. Toile + lattes (changent à chaque image) ; fourreau + bouts
# de harnais (recréés seulement quand ils changent). Avant, les 4 surfaces étaient recréées à
# chaque image pour chaque planchiste.
var _mesh2: ArrayMesh
var _parts_mi: MeshInstance3D
var _surf_ok := false
const BAT_COS := [0.7071068, -0.7071068, -0.7071068, 0.7071068]   # cos(TAU*j/4 + PI/4)
const BAT_SIN := [0.7071068, 0.7071068, -0.7071068, -0.7071068]


func _init() -> void:
	name = "SailRig"
	_turn = Node3D.new()
	_turn.name = "Turn"
	add_child(_turn)
	_spars = MeshInstance3D.new()
	_spars.name = "Spars"
	_spars.mesh = _build_spars()
	_turn.add_child(_spars)
	_foot_mi = MeshInstance3D.new()
	_foot_mi.name = "FootJoint"
	_foot_mi.mesh = G.build_foot_joint()
	_turn.add_child(_foot_mi)
	_clew_mi = MeshInstance3D.new()
	_clew_mi.name = "ClewPiece"
	var cm := StandardMaterial3D.new()
	cm.vertex_color_use_as_albedo = true
	cm.roughness = 0.5
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_clew_mi.material_override = cm
	_turn.add_child(_clew_mi)
	_mesh = ArrayMesh.new()
	_sail_mi = MeshInstance3D.new()
	_sail_mi.name = "Sail"
	_sail_mi.mesh = _mesh
	_turn.add_child(_sail_mi)
	_mesh2 = ArrayMesh.new()
	_parts_mi = MeshInstance3D.new()
	_parts_mi.name = "SailParts"
	_parts_mi.mesh = _mesh2
	# 19 déc. : triangles d'ombre en dents de scie le long du fourreau = acné d'ombre (le fourreau,
	# tube à faible nombre de sections, se projette et se reçoit lui-même). Il ne projette plus d'ombre
	# et n'en reçoit plus (voir aussi _mat_sleeve.disable_receive_shadows).
	_parts_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_turn.add_child(_parts_mi)
	_uphaul = Uphaul.new()
	_uphaul.mast_fn = func(y: float) -> Vector2: return Vector2(mast_z(y), _uh_front(y))
	_turn.add_child(_uphaul)
	# marque SHOTSAIL imprimée le long du fourreau, des deux côtés
	var font := UITheme._sport("Designer.otf", ["Bahnschrift", "Arial"], 700)
	for i in 2:
		var lb := Label3D.new()
		lb.name = "Brand%d" % i
		lb.text = "SHOTSAIL"
		lb.font = font
		lb.font_size = 64
		lb.pixel_size = 0.0042
		lb.outline_size = 0
		lb.shaded = true
		lb.double_sided = false
		lb.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lb.modulate = Color(1, 1, 1)
		_turn.add_child(lb)
		_brand_lbl.append(lb)
		var sz := lb.duplicate() as Label3D
		sz.name = "Size%d" % i
		sz.visible = false   # la taille est écrite en petit au point d'écoute (texture)
		_turn.add_child(sz)
		_size_lbl.append(sz)
	# marque imprimée sur la tranche extérieure de chaque bras de wishbone
	for i in 2:
		var bl := Label3D.new()
		bl.name = "BoomBrand%d" % i
		bl.text = "SHOTSAIL"
		bl.font = font
		bl.font_size = 40
		bl.pixel_size = 0.0013
		bl.outline_size = 0
		bl.shaded = true
		bl.double_sided = false
		bl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		bl.modulate = Color(0.92, 0.93, 0.95)
		_turn.add_child(bl)
		_boom_lbl.append(bl)
	design = SailDesign.player(model)
	_make_materials()
	_alloc_buffers()
	_apply_design()
	_rebuild()
	_refresh_boom_extras()
	Custom.bus().changed.connect(_on_custom_changed)
	Settings.changed.connect(func(key: String) -> void:
		if key == "boom_model":
			_on_custom_changed("boom_"))


func _on_custom_changed(section: String) -> void:
	if follow_player and is_instance_valid(self) and (section == SailDesign.section(model) or section.begins_with("boom_")):
		set_design(SailDesign.player(model))


## Change le décor de la voile (couleurs, motif, monofilm, numéro, fourreau, wishbone, mât).
func set_design(d: Dictionary, follow: bool = follow_player) -> void:
	follow_player = follow
	design = d.duplicate()
	_apply_design()


## Voile légère des IA : shader sans copie d'écran (sail_ai.gdshader), même décor.
func use_lite_shader() -> void:
	if _mat_sail != null and _mat_sail.shader != SH_SAIL_AI:
		_mat_sail.shader = SH_SAIL_AI
		_apply_design()


func _apply_design() -> void:
	if design.is_empty():
		design = SailDesign.player(model)
	accent = SailDesign.color_of(design.get("acc"))
	SailDesign.apply(_mat_sail, design, "%.1f" % area_m2)
	var sl := SailDesign.color_of(design.get("sleeve"))
	if _mat_sleeve != null:
		_mat_sleeve.set_shader_parameter("albedo", Color(sl.r, sl.g, sl.b, 1.0))
		if _wave:
			_mat_sleeve.set_shader_parameter("albedo", Color(0.03, 0.032, 0.04, 1.0))   # fourreau noir de la SHOT WAVE
	_sync_boom_model()
	_paint_spars()
	_color_battens()
	if _bake_mat != null:
		SailDesign.apply(_bake_mat, design, "%.1f" % area_m2)
		_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Le modèle de wishbone a changé : on refait les pièces fixes, le point d'écoute et la marque.
func _sync_boom_model() -> void:
	var m := clampi(int(design.get("boom_model", BM_CARBON)), 0, 2)
	if m == boom_model and _spars.mesh != null and _spars.mesh.get_surface_count() > 0:
		return
	boom_model = m
	_spars.mesh = _build_spars()
	_refresh_boom_extras()


## Pièce du point d'écoute (anneau, boucle de sangle, bout court) et marque : suivent la taille et la bordure.
func _refresh_boom_extras() -> void:
	if _clew_mi == null:
		return
	_clew_mi.mesh = _build_clew()
	_clew_mi.visible = not _wave   # SHOT WAVE : pas d'anneaux au point d'écoute (remi 19 déc.)
	_place_boom_labels()


## Bordure réglée en navigation (wishbone PRO) : la voile et le bout suivent.
func set_outhaul(o: float) -> void:
	outhaul = clampf(o, 0.0, 1.0)
	if _clew_mi != null:
		_clew_mi.mesh = _build_clew()


## Wishbone et mât : carbone d'origine ou laqués à la couleur choisie (shaders/carbon.gdshader).
func _paint_spars() -> void:
	if _mat_spars == null:
		return
	var b = design.get("boom", SailDesign.CARBON)
	var m = design.get("mast", SailDesign.CARBON)
	_mat_spars.set_shader_parameter("paint_boom", SailDesign.color_of(b))
	_mat_spars.set_shader_parameter("paint_boom_k", 0.0 if str(b) == SailDesign.CARBON else 1.0)
	_mat_spars.set_shader_parameter("paint_mast", SailDesign.color_of(m))
	_mat_spars.set_shader_parameter("boom_alu", 1.0 if boom_model == BM_ALU else 0.0)
	_mat_spars.set_shader_parameter("paint_mast_k", 0.0 if str(m) == SailDesign.CARBON else 1.0)
	BoomBuild.paint(_mat_boom, design, boom_model, Callable(SailDesign, "color_of"), SailDesign.CARBON)


## Taille de voile (5,8 à 8,4 m²), tension de bordure (0 molle .. 1 dure) et modèle.
## Guindant, wishbone et mât suivent l'échelle Warp (488 / 216 / 460 cm pour 7,8 m²) ;
## la voile course a un guindant 4 % plus long et un point d'écoute 15 cm avant le bout du wish.
func configure(area: float, outhaul_tension: float, sail_model: String = "slalom", boom_k: float = -1.0) -> void:
	# boom_k < 0 : garde la hauteur actuelle
	if boom_k >= 0.0:
		BOOM_H = lerpf(BOOM_LO, BOOM_HI, clampf(boom_k, 0.0, 1.0))
	area_m2 = clampf(area, 3.0, 12.0)
	outhaul = clampf(outhaul_tension, 0.0, 1.0)
	var was_model := model
	model = sail_model if SAIL_MODELS.has(sail_model) else "slalom"
	if model != was_model and follow_player:
		design = SailDesign.player(model)   # chaque voile du joueur a son décor
	_rafale = model == "rafale"
	_foil = model == "foil"
	_wave = model == "wave"
	if was_model == "wave" and not _wave:
		_reset_uv()
	_bat = BATTENS_WAVE if _wave else BATTENS
	# WAVE : pas d'encoche dans la bordure, donc le wishbone dépasse le point d'écoute (~10 cm)
	# au lieu de s'arrêter devant : son arrière ne traverse plus la toile
	_notch_k = 0.032 if _wave else 0.1   # wave : le bout dépasse la chute de ~5 cm (remi 19 déc.)
	_race = model == "race" or _rafale or _foil
	# le bout du wishbone s'arrête dans l'encoche du point d'écoute
	_clew_gap = 0.04 if _rafale else (0.045 if _foil else (0.05 if _race else 0.03))
	_k = sqrt(area_m2 / REF_AREA)
	_head_y = TACK_Y + REF_LUFF * _k * (1.04 if model == "race" else (0.97 if _foil else 1.0))
	if _wave:
		# guindant tiré de la surface (contour de la photo) : 4,5 m pour 5,6 m2
		_head_y = TACK_Y + WAVE_LUFF_PX * sqrt(area_m2 / WAVE_AREA_PX)
	_mast_top_y = _head_y
	_mast_base_y = _head_y - REF_MAST * _k
	if _wave:
		_mast_base_y = _head_y - (REF_MAST / REF_LUFF) * (_head_y - TACK_Y)
	_boom_len = REF_BOOM * _k * (0.84 if _foil else 1.0)
	if _wave:
		# wishbone court : sa longueur place le point d'écoute à la largeur de la photo (1,8 m pour 5,6 m2)
		var wt := WAVE_ZCLEW * sqrt(area_m2 / WAVE_AREA_PX)
		_boom_len = wt + mast_z(BOOM_H + 0.045) - (mast_z(BOOM_H) - HEAD_OFF) + _clew_gap - 0.06 + 0.04 * (1.0 - outhaul) * _k
	_apply_wave_window()
	_spars.mesh = _build_spars()
	_refresh_boom_extras()
	_surf_ok = false
	var st := "%.1f" % area_m2
	if was_model != model or st != _size_now:
		_size_now = st
		size_text = st
	_apply_design()
	_rebuild()


## Fiche du modèle, pour l'interface et la physique (multiplicateurs autour de 1).
## power_mult : puissance à surface égale ; flutter_mult : faseyement ; top_speed_mult : vitesse de pointe.
static func sail_specs(sail_model: String) -> Dictionary:
	if sail_model == "wave":
		# vague : 3 lattes, sans cambers, chute ouverte ; légère, peu de puissance brute
		return {"model": "wave", "name": "SHOT WAVE", "pro": false, "battens": 3, "cams": 0,
				"power_mult": 0.96, "top_speed_mult": 0.94, "flutter_mult": 1.15, "weight_mult": 0.85}
	if sail_model == "rafale":
		return {"model": "rafale", "name": "SHOTSAIL SLALOM CAM", "pro": true, "battens": 6, "cams": 3,
				"power_mult": 1.08, "top_speed_mult": 1.02, "flutter_mult": 0.25, "weight_mult": 1.25}
	if sail_model == "foil":
		# windfoil : décolle plus tôt, pompage plus efficace, aile qui ventile moins ; petit malus au planing
		return {"model": "foil", "name": "SHOTSAIL FOIL RACE", "pro": true, "battens": 6, "cams": 3,
				"power_mult": 0.95, "top_speed_mult": 0.98, "flutter_mult": 0.4, "weight_mult": 0.9,
				"foil_power_mult": 1.12, "foil_pump_mult": 1.3, "foil_stab": 1.0}
	if sail_model == "race":
		return {"model": "race", "name": "SHOTSAIL RACE CAM", "pro": true, "battens": 6, "cams": 4,
				"power_mult": 1.06, "top_speed_mult": 1.03, "flutter_mult": 0.5, "weight_mult": 1.0}
	return {"model": "slalom", "name": "SHOTSAIL FREERIDE", "pro": false, "battens": 6, "cams": 4,
			"power_mult": 1.0, "top_speed_mult": 1.0, "flutter_mult": 1.0, "weight_mult": 1.0}


## Ancienne API : couleur d'accent (lattes, liserés). Le décor complet passe par set_design.
func set_accent(c: Color) -> void:
	design["acc"] = c.to_html(false)
	_apply_design()


## Ancien sticker d'événement (STORM CHALLENGE) : retiré, gardé pour les appels existants.
func set_sticker(_img: Image) -> void:
	pass


## Masque le bout de harnais au vent quand il est accroché (le Rider dessine alors le V).
func set_hooked(on: bool) -> void:
	_hooked = on


func set_state(side: float, sheet_angle: float, camber: float, twist: float, flutter: float, dt: float) -> void:
	_side = 1.0 if side >= 0.0 else -1.0
	var target := -_side * sheet_angle
	if dt <= 0.0:
		_rot = target
		_belly = -_side
	else:
		# chemin le plus court (l'empannage fait passer le wishbone par-dessus le nez : ±PI)
		_rot = wrapf(_rot + wrapf(target - _rot, -PI, PI) * (1.0 - exp(-dt * 14.0)), -PI, PI)
		# voiles à cambers : profil figé, il bascule d'un coup au changement d'amure
		_belly = move_toward(_belly, -_side, dt * (12.0 if _race else 2.5))
		_clock += dt
	_turn.transform = Transform3D(Basis(Vector3.UP, _rot), Vector3.ZERO)
	_ln_dt = maxf(dt, 0.0)
	_camber = clampf(camber, 0.0, 1.0)
	_twist = clampf(twist, 0.0, 1.0)
	_flutter = clampf(flutter, 0.0, 1.0)
	_rebuild()


## 0 = navigation, 1 = jibe ou waterstart : la main avant glisse vers leur prise (réglé par windsurfer.gd).
var man_hands := 0.0
## 1 = windfoil en vol : main avant plus reculée (réglé par windsurfer.gd).
var foil_hands := 0.0


## Poignées du bras au vent du wishbone, en coordonnées globales.
func update_hands(target: float, dt: float) -> void:
	target = clampf(target, 0.0, 1.0)
	# main arrière d'abord, puis la main avant quand l'arrière est en place
	if absf(_hs_b - target) > 0.12 or absf(_hs_f - _hs_b) < 0.05:
		_hs_b = move_toward(_hs_b, target, dt * 1.6)
	if absf(_hs_b - target) < 0.05:
		_hs_f = move_toward(_hs_f, _hs_b, dt * 1.6)


func hand_targets(side: float) -> Dictionary:
	var sg := 1.0 if side >= 0.0 else -1.0
	# voile ouverte (choquée) : mains vers l'avant du wishbone ; bordée : vers l'arrière
	var hs := hand_s()
	_hands["front"] = _to_global_turn(boom_point(hs.x, sg))
	_hands["back"] = _to_global_turn(boom_point(hs.y, sg))
	return _hands


## Places actuelles des mains le long du wishbone (x = avant, y = arrière), comme hand_targets.
func hand_s() -> Vector2:
	var mk := smoothstep(0.0, 1.0, man_hands)
	var bl := maxf(_boom_len, 0.5)
	# remi 1er janv. 2027 : « les mains se baladent trop sur le wishbone, elles traversent le harnais ».
	# En navigation chaque main a UNE place, la même quelle que soit l'écoute ou la vitesse (avant, la
	# main arrière voyageait de 30 cm avec l'écoute et passait sur les attaches du bout de harnais) ;
	# la main arrière reste derrière l'attache arrière, même si le bout est déplacé dans F4.
	# Jibes et waterstart gardent leurs prises mobiles, sur lesquelles ils ont été réglés (man_hands).
	var back_fix := maxf(HAND_S_BACK_FIX, _line_s(1) + HAND_LINE_CLEAR / bl)
	var front := lerpf(lerpf(HAND_FRONT_M, HAND_FRONT_FOIL, foil_hands) / bl, HAND_S_FRONT_MAN + 0.04 * (_hs_f - 0.25), mk)
	return Vector2(front, lerpf(back_fix, HAND_S_BACK + 0.15 * (_hs_b - 0.25), mk))


## Point global du wishbone à l'abscisse signée u (0 = tête, + = bras tribord, - = bras bâbord).
func boom_grip(u: float) -> Vector3:
	return _to_global_turn(boom_point(absf(u), 1.0 if u >= 0.0 else -1.0))


## Tronçon du vrai tube de wishbone autour du point p (global) : n points globaux, de la tête
## vers l'arrière, sur +/- half mètres. Les mains s'enroulent sur ce tracé (remi 22 déc. : la
## main avant, posée sur l'arrondi, suivait une droite tangente et restait ouverte / tordue).
func tube_near(p: Vector3, half := 0.22, n := 19) -> PackedVector3Array:
	var best := INF
	var bs := 0.0
	var bsg := 1.0
	var se := boom_end_s()
	var inv := _turn.global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var pl := inv * p
	_tube_tables()
	for k in 82:
		var d := pl.distance_squared_to(_tb_pts[k])
		if d < best:
			best = d
			bs = se * float(k % 41) / 40.0
			bsg = -1.0 if k < 41 else 1.0
	# affinage autour du meilleur échantillon
	var st := se / 40.0
	for _r in 4:
		st *= 0.5
		for ds in [-st, st]:
			var s2 := clampf(bs + ds, 0.0, se)
			var d2 := pl.distance_squared_to(boom_point(s2, bsg))
			if d2 < best:
				best = d2
				bs = s2
	var out := PackedVector3Array()
	var dsm := half / maxf(_boom_len, 0.5)
	var gt := _turn.global_transform if is_inside_tree() else transform * _turn.transform
	for k in n:
		var s3 := bs + dsm * (2.0 * float(k) / (n - 1) - 1.0)
		var q := boom_point(clampf(s3, 0.0, se), bsg)
		if s3 < 0.0:
			# avant la tête : prolonge sur l'autre bras (la tête est continue)
			q = boom_point(clampf(-s3, 0.0, se), -bsg)
		out.append(gt * q)
	return out


## perfs (26 déc.) : points du tube relus dans une table (repère tournant), refaite quand la voile ou le
## wishbone changent. tube_near et tube_tangent_at recalculaient 560 points par planchiste et par image.
func _tube_tables() -> void:
	var se := boom_end_s()
	var key := Vector4(BOOM_H, _boom_len, se, mast_z(BOOM_H))
	if key == _tb_key and _tb_pts.size() == 82:
		return
	_tb_key = key
	_tb_pts.resize(82)
	_tb_a.resize(48)
	_tb_ab.resize(48)
	for i in 2:
		var sg := -1.0 if i == 0 else 1.0
		for k in 41:
			_tb_pts[i * 41 + k] = boom_point(se * float(k) / 40.0, sg)
		var prev := boom_point(0.0, sg)
		for k in range(1, 25):
			var q := boom_point(se * float(k) / 24.0, sg)
			_tb_a[i * 24 + k - 1] = prev
			_tb_ab[i * 24 + k - 1] = q - prev
			prev = q


## Tangente globale du tube tenu au point p (bras du wishbone le plus proche, ou mât) : les
## mains procédurales (21 déc.) s'orientent et referment les doigts sur le vrai tube, pas sur
## la corde entre les deux mains (fausse à l'avant, où le wishbone tourne).
func tube_tangent_at(p: Vector3) -> Vector3:
	var best := INF
	var tg := Vector3.ZERO
	_tube_tables()
	var gt := _turn.global_transform if is_inside_tree() else transform * _turn.transform
	var pl := gt.affine_inverse() * p
	for k in 48:
		var ab := _tb_ab[k]
		var ap := pl - _tb_a[k]
		var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d := (ap - ab * t).length_squared()
		if d < best:
			best = d
			tg = ab
	best = sqrt(best)
	tg = gt.basis * tg
	var m0 := to_global(Vector3(0.0, BOOM_H - 0.7, mast_z(BOOM_H - 0.7)))
	var m1 := to_global(Vector3(0.0, BOOM_H + 0.5, mast_z(BOOM_H + 0.5)))
	var mm := m1 - m0
	var tm := clampf((p - m0).dot(mm) / mm.length_squared(), 0.0, 1.0)
	if (p - m0 - mm * tm).length() < best:
		tg = mm
	return tg.normalized() if tg.length_squared() > 1e-10 else Vector3.ZERO


## Courbure globale du tube au point p (dérivée de la tangente, 1/m) : les doigts du bord de la
## main suivent le cintre du wishbone.
func tube_curve_at(p: Vector3) -> Vector3:
	var t := tube_tangent_at(p)
	if t == Vector3.ZERO:
		return t
	var a := tube_tangent_at(p + t * 0.05)
	var b := tube_tangent_at(p - t * 0.05)
	if a.dot(t) < 0.5 or b.dot(t) < 0.5:
		return Vector3.ZERO
	return (a - b) / 0.1


## Deux points globaux d'attache du bout de harnais sur le bras au vent.
## remi 22 déc. 23h21 : départ des bouts de harnais réglable dans F4 > PERSONNAGE > CORPS.
## line_pos = décalage du milieu des deux attaches le long du tube (cm, + vers l'arrière),
## line_gap = écartement en plus ou en moins (cm). 0 / 0 = positions d'origine.
func _line_s(i: int) -> float:
	var g: Dictionary = TuningRig.body_g_of(0)
	var bl := maxf(_boom_len, 0.5)
	var half := maxf((HARNESS_S1 - HARNESS_S0) * 0.5 + float(g.get("line_gap", 0.0)) * 0.005 / bl, 0.012)
	var mid := (HARNESS_S0 + HARNESS_S1) * 0.5 + float(g.get("line_pos", 0.0)) * 0.01 / bl
	mid = clampf(mid, 0.04 + half, maxf(boom_end_s() - 0.03 - half, 0.05 + half))
	return mid - half if i == 0 else mid + half


func harness_points(side: float) -> Array:
	var sg := 1.0 if side >= 0.0 else -1.0
	_harness[0] = _to_global_turn(boom_point(_line_s(0), sg))
	_harness[1] = _to_global_turn(boom_point(_line_s(1), sg))
	return _harness


## Le gréement est amorti par rapport à la planche (clapot) : il descend ou monte de quelques cm, et la voile
## s'enfonçait dans le pont. Le bas (mât, fourreau, toile sous le wishbone) se décale donc pour que le pied
## reste posé sur la planche ; le wishbone, les mains et le haut de la voile ne bougent pas.
## to_foot : position voulue du pied dans le repère du gréement (Vector3.ZERO = rien à rattraper).
func set_foot_shift(to_foot: Vector3) -> void:
	var d := _turn.transform.basis.inverse() * to_foot
	if d.distance_squared_to(_foot_d) < 1e-7:
		return
	_foot_d = d
	_foot_mi.position = d
	var v := Vector4(d.x, d.y, d.z, BOOM_H - 0.06)
	for mi: MeshInstance3D in [_sail_mi, _parts_mi, _spars]:
		mi.set_instance_shader_parameter("foot_shift", v)


## Même décalage que shaders/foot_shift.gdshaderinc.
func _foot_shifted(p: Vector3) -> Vector3:
	return p + _foot_d * clampf(1.0 - p.y / (BOOM_H - 0.06), 0.0, 1.0)


## Point de la bordure (u : 0 amure .. 1 point d'écoute) dans le monde, pour les bancs de mesure.
func foot_world(u: float) -> Vector3:
	var tack := _luff_point(0.0, _belly)
	var clew := _clew_point()
	return _to_global_turn(_foot_shifted(_wave_foot(int(round(u * (WAVE_FOOT.size() - 1))), tack, clew) if _wave else _foot(u, tack, clew)))


func _to_global_turn(p: Vector3) -> Vector3:
	if is_inside_tree():
		return _turn.global_transform * p
	return transform * (_turn.transform * p)


# ---------------------------------------------------------------------------
# Géométrie de référence (repère tournant : corde vers +Z)
# ---------------------------------------------------------------------------

## Cintre du mât : mât prébendé par la tension de guindant, le haut part nettement
## vers l'arrière (~1 m en tête sur une 7,8 m²), cintre concentré dans le haut.
func mast_z(y: float) -> float:
	var s := clampf(y / _mast_top_y, 0.0, 1.0)
	if _wave:
		# cintre du mât relevé sur le guindant de la photo : ~0,65 m en tête pour 5,6 m2
		return 205.0 * sqrt(area_m2 / WAVE_AREA_PX) * pow(s, 2.9)
	return 1.05 * _k * pow(s, 2.9)


func mast_r(y: float) -> float:
	if y < _mast_base_y:
		return 0.0215
	var s := clampf((y - _mast_base_y) / (_mast_top_y - _mast_base_y), 0.0, 1.0)
	return lerpf(0.0245, 0.0145, pow(s, 1.3))


## Point du bras de wishbone (sg = +1 bras +X, -1 bras -X), s de 0 (tête) à 1 (arrière).
## Forme relevée sur la photo de référence : tête ronde et pleine, maxi vers 22 % de la longueur
## (~58 cm hors tout), puis bras DROITS qui se resserrent régulièrement jusqu'à ~21 cm à l'arrière.
func boom_point(s: float, sg: float) -> Vector3:
	var z0 := mast_z(BOOM_H) - HEAD_OFF
	# s reste en fraction de _boom_len (mains, harnais) ; la forme suit le bras raccourci
	var sc := clampf(s / boom_end_s(), 0.0, 1.0)
	var hw: float
	if sc < 0.22:
		hw = 0.292 * pow(sin(PI * 0.5 * sc / 0.22), 0.62)
	else:
		hw = lerpf(0.292, 0.105, (sc - 0.22) / 0.78)
	return Vector3(sg * hw, BOOM_H + 0.035 * sc, z0 + s * _boom_len)


## Fin du wishbone (fraction de _boom_len) : il s'arrête au coin de l'encoche du point d'écoute.
func boom_end_s() -> float:
	return 1.0 - (_clew_gap + _notch_k * _boom_len - 0.012 * _k) / _boom_len


## Coin de l'encoche, où le point d'écoute est frappé sur le bout du wishbone.
func _clew_attach() -> Vector3:
	return _clew_point() + Vector3(0.0, -0.02 * _k, -_notch_k * _boom_len)


## Les petites voiles ont un fourreau bien plus fin que l'échelle seule (remi 25 déc.) :
## moitié moins large à 4,5 m² et en dessous, pleine largeur à partir de 7,3 m².
func _sleeve_k() -> float:
	return remap(clampf(area_m2, 4.5, 7.3), 4.5, 7.3, 0.5, 1.0)


## Corde du fourreau (large à 4 cambers sur la voile course).
## Fourreau large (cambers), qui s'élargit encore dans le haut comme sur les voiles de slalom
## et de course actuelles, puis se referme sous la têtière.
## Largeur du fourreau : maximale à hauteur de wishbone, plus fine en bas, puis se réduit
## progressivement jusqu'à la tête.
func _sleeve_chord(s: float) -> float:
	if _wave:
		# fourreau très fin, avec un surplus large au pied de mât (protège-pied) comme sur la photo
		# (remi 18 déc. : le pied se resserre vers le bas, renflement modéré au-dessus)
		var bump := 0.05 * exp(-pow((s - 0.085) / 0.04, 2.0))
		return (0.115 + bump) * lerpf(0.7, 1.0, smoothstep(0.0, 0.05, s)) * (1.0 - 0.3 * smoothstep(0.95, 1.0, s)) * _k
	var peak := 0.3 if not _race else (0.38 if _rafale else (0.33 if _foil else 0.35))
	var sb := clampf((BOOM_H - TACK_Y) / (_head_y - TACK_Y), 0.05, 0.6)
	var f: float
	if s < sb:
		f = lerpf(0.55, 1.0, smoothstep(0.0, 1.0, s / sb))
	else:
		f = lerpf(1.0, 0.32, pow((s - sb) / (1.0 - sb), 0.85))
	return maxf(peak * f * (1.0 - 0.3 * smoothstep(0.95, 1.0, s)) * _k * _sleeve_k(), 0.045)


func _sleeve_half(y: float, s: float) -> float:
	if _wave:
		return mast_r(y) + 0.005   # fourreau très fin des voiles de vague
	var sb := clampf((BOOM_H - TACK_Y) / (_head_y - TACK_Y), 0.05, 0.6)
	var bulge := exp(-pow((s - sb) / 0.22, 2.0))
	# épaisseur gardée tout en bas : la rallonge et son taquet ne percent pas le tissu
	var k := lerpf(1.0, _sleeve_k(), smoothstep(0.03, 0.12, s))
	return mast_r(y) + (lerpf(0.022, 0.014, s) + 0.026 * bulge) * k


## Petite découpe en creux dans la bordure, aux 2/3 depuis le pied de mât (bas de voile seulement).
func _foot_notch(u: float) -> float:
	var deep := 0.17 if _rafale else (0.11 if _foil else (0.14 if _race else 0.09))
	var d := (u - 0.67) / (0.075 if _race else 0.06)
	return deep * _k * exp(-pow(absf(d), 2.6))


static func _bez3(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * (u * u * u) + b * (3.0 * u * u * t) + c * (3.0 * u * t * t) + d * (t * t * t)


# ---------------------------------------------------------------------------
# Reconstruction par image
# ---------------------------------------------------------------------------

func _alloc_buffers() -> void:
	_sv.resize(COLS * ROWS)
	_sn.resize(COLS * ROWS)
	_suv.resize(COLS * ROWS)
	_suv2.resize(COLS * ROWS)
	for r in ROWS:
		for c in COLS:
			_suv[r * COLS + c] = Vector2(float(COL_U[c]), 1.0 - float(r) / (ROWS - 1))
			_suv2[r * COLS + c] = Vector2(float(COL_U[c]) * 12.0, float(r) / (ROWS - 1) * 25.0)
	for r in ROWS - 1:
		for c in COLS - 1:
			var a := r * COLS + c
			var b := a + 1
			var d := a + COLS + 1
			var e := a + COLS
			_si.append_array(PackedInt32Array([a, b, d, a, d, e]))
	var kr := ROWS + 2
	_kv.resize(kr * SLEEVE_P)
	_kn.resize(kr * SLEEVE_P)
	_ku.resize(kr * SLEEVE_P)
	_ku2.resize(kr * SLEEVE_P)
	_tube_indices(_ki, kr, SLEEVE_P, 0)
	_lv.resize(2 * LINE_PER)
	_ln.resize(2 * LINE_PER)
	_lc.resize(2 * LINE_PER)
	for li in 2:
		var b0 := li * LINE_PER
		_tube_indices(_li, LINE_P, LINE_S, b0)
		_tube_indices(_li, CORD_P, CORD_S, b0 + LINE_P * LINE_S)
		# couleurs : gaine carbone aux deux bouts, tube souple, cordelette noire
		for k in LINE_P:
			var tk := float(k) / (LINE_P - 1)
			var sleeve := tk < 0.12 or tk > 0.88
			for j in LINE_S:
				_lc[b0 + k * LINE_S + j] = Color(0.05, 0.05, 0.055) if sleeve else Color(0.13, 0.13, 0.14)
		for k in CORD_P * CORD_S:
			_lc[b0 + LINE_P * LINE_S + k] = Color(0.02, 0.02, 0.022)
	# Lattes de la voile course : 7 tubes, couleurs fixes (came sombre, fourreau turquoise,
	# embout de chute sombre).
	var nb := BATTENS.size()
	_bv.resize(nb * BATTEN_R * BATTEN_P)
	_bn.resize(_bv.size())
	_bc.resize(_bv.size())
	for b in nb:
		_tube_indices(_bi, BATTEN_R, BATTEN_P, b * BATTEN_R * BATTEN_P)
	_color_battens()
	_arr.resize(Mesh.ARRAY_MAX)


## Couleurs des lattes : couleur d'accent du décor (CUSTOM), cames et embouts noirs.
func _color_battens() -> void:
	if _bc.is_empty():
		return
	_surf_ok = false     # couleurs = attributs : surfaces à recréer
	var cam := Color(0.03, 0.03, 0.035)
	for b in BATTENS.size():
		for r in BATTEN_R:
			var col := Color(0.07, 0.07, 0.08) if _wave else accent
			if r < 2:
				col = cam
			elif r == BATTEN_R - 1:
				col = Color(0.08, 0.08, 0.09)
			for j in BATTEN_P:
				_bc[(b * BATTEN_R + r) * BATTEN_P + j] = col


static func _tube_indices(idx: PackedInt32Array, rings: int, pts: int, base: int) -> void:
	for r in rings - 1:
		for j in pts:
			var a := base + r * pts + j
			var b := base + r * pts + (j + 1) % pts
			idx.append_array(PackedInt32Array([a, b, b + pts, a, b + pts, a + pts]))


static func _accum_normals(v: PackedVector3Array, idx: PackedInt32Array, n: PackedVector3Array) -> void:
	n.fill(Vector3.ZERO)
	var i := 0
	var cnt := idx.size()
	while i < cnt:
		var a := idx[i]
		var b := idx[i + 1]
		var c := idx[i + 2]
		var fnrm := (v[c] - v[a]).cross(v[b] - v[a])
		n[a] += fnrm
		n[b] += fnrm
		n[c] += fnrm
		i += 3
	for k in n.size():
		n[k] = n[k].normalized()


## Normales de la toile (grille ROWS x COLS) par différences entre voisins : même orientation
## que _accum_normals sur les triangles (a, b, d), environ deux fois moins de calcul.
func _grid_normals() -> void:
	for r in ROWS:
		var r0 := maxi(r - 1, 0) * COLS
		var r1 := mini(r + 1, ROWS - 1) * COLS
		var rc := r * COLS
		for c in COLS:
			var c0 := maxi(c - 1, 0)
			var c1 := mini(c + 1, COLS - 1)
			var tu := _sv[rc + c1] - _sv[rc + c0]
			var tv := _sv[r1 + c] - _sv[r0 + c]
			_sn[rc + c] = tv.cross(tu).normalized()


func _rebuild() -> void:
	PerfLog.b()
	var belly := _belly
	var head_s := 1.0
	# Contour : guindant (le long du fourreau), bordure, chute à rond, têtière.
	var tack := _luff_point(0.0, belly)
	var clew := _clew_point()
	var head_l := _luff_point(head_s, belly)
	var _span := _head_y - BOOM_H
	# Voiles modernes (slalom / course) : têtière large coupée à plat, chute droite et
	# tendue (à peine un rond), bordure découpée qui plonge vers le pied de mât.
	# remi (11 déc.) : le haut paraissait coupé à plat -> têtière plus étroite et bombée
	var head_w := 0.4 if not _race else (0.58 if _rafale else (0.54 if _foil else 0.48))
	# chute presque verticale : la têtière revient au-dessus du point d'écoute (voile large en haut)
	var head_r := Vector3(0.0, _head_y - 0.14 * _k, maxf(mast_z(_head_y) + head_w * _k, clew.z - 0.48 * _k))
	var l1 := clew.lerp(head_r, 0.33) + Vector3(0.0, 0.0, 0.045 * _k)
	var l2 := clew.lerp(head_r, 0.67) + Vector3(0.0, 0.0, 0.045 * _k)
	# bordure abaissée : elle plonge sous le point d'écoute puis file plus à plat vers le pied de mât
	if _wave:
		_wave_prep(clew)
		head_r = _wave_leech(ROWS - 1)
	var _f1 := tack.lerp(clew, 0.33) + Vector3(0.0, -0.17 * _k, 0.0)
	var _f2 := tack.lerp(clew, 0.7) + Vector3(0.0, -0.3 * _k, 0.0)

	# Bordure molle : creux profond et chute qui ferme ; dure : voile plate, chute qui ouvre.
	# Faseyement : les lattes tiennent le profil (chaque latte reste une courbe rigide qui ne
	# bouge qu'en bloc), les panneaux entre lattes frémissent de quelques centimètres à 8-14 Hz,
	# seules la chute et la bordure claquent vraiment. Le creux se perd en partie.
	# RafaleSail : 3 cambers, rigide ; seul le haut de la chute (coin haut arrière) faseye.
	var fl := _flutter * (0.5 if model == "race" else 1.0)
	var depth_frac := (0.035 + 0.1 * _camber) * lerpf(1.3, 0.72, outhaul) * (1.0 - (0.0 if _race else 0.45) * fl)
	if _race:
		# cambers : creux et position du creux tenus, quel que soit le réglage
		depth_frac = (0.075 + 0.035 * _camber) * (1.0 - 0.1 * fl)
	if _rafale:
		depth_frac *= 1.12
	# creux global un peu réduit (le wishbone doit rester à l'extérieur de la toile)
	depth_frac *= 0.88
	# vrillage accentué : bas bien creux et bordé, haut qui s'ouvre franchement
	var twist_max := (0.07 + 0.62 * _twist + lerpf(-0.05, 0.16, outhaul) + 0.1 * fl + (0.1 if _wave else 0.0)) * (0.75 if _rafale else 1.0)
	# vent apparent fort (vitesse) : le bas reste bordé, le haut s'ouvre et s'efface sous le vent ;
	# beaucoup plus marqué sans cambers (profil libre) qu'avec (profil figé)
	var gust_open := smoothstep(0.55, 1.4, head_flick)
	twist_max += gust_open * (0.18 if _race else 0.32)
	var tt := _clock * TAU
	var a_block := 0.025 * fl * _k     # déplacement d'ensemble d'une latte
	var a_panel := 0.035 * fl          # frémissement entre lattes
	var a_leech := 0.045 * fl * _k     # claquement de chute et de bordure (petit et rapide)

	if _c_fu.size() != COLS:
		_c_fu.resize(COLS)
		_c_tu.resize(COLS)
		_c_prof.resize(COLS)
		_c_hf.resize(COLS)
		_c_lk.resize(COLS)
		# constantes par colonne (u fixe) : sinus des ondes de faseyement en u, une fois pour toutes
		_c_trig.resize(COLS * 12)
		for c in COLS:
			var u: float = COL_U[c]
			var o := c * 12
			_c_trig[o] = sin(PI * u)
			_c_trig[o + 1] = sin(u * 9.0)
			_c_trig[o + 2] = cos(u * 9.0)
			_c_trig[o + 3] = sin(u * 14.0)
			_c_trig[o + 4] = cos(u * 14.0)
			_c_trig[o + 5] = sin(u * 15.0)
			_c_trig[o + 6] = cos(u * 15.0)
			_c_trig[o + 7] = sin(u * 22.0)
			_c_trig[o + 8] = cos(u * 22.0)
			_c_trig[o + 9] = sin(u * 11.0)
			_c_trig[o + 10] = cos(u * 11.0)
			_c_trig[o + 11] = smoothstep(0.45, 0.85, u)
	for c in COLS:
		var u: float = COL_U[c]
		var fu := _wave_foot(c, tack, clew) if _wave else _foot(u, tack, clew)
		_c_fu[c] = fu
		# stocké en écart tête - bordure (carreau de Coons réarrangé, voir plus bas)
		_c_tu[c] = head_l.lerp(head_r, u) + Vector3(0.0, 0.0 if _wave else sin(u * PI) * 0.07 * _k, 0.0) - fu
		_c_prof[c] = pow(u, 0.5) * (1.0 - u) / 0.385 if _rafale else pow(u, 0.75) * (1.0 - u) / 0.3027
		_c_hf[c] = smoothstep(0.62, 0.96, u)
		_c_lk[c] = clampf((u - 0.8) / 0.2, 0.0, 1.0)
	var ytop := lerpf(head_l.y, head_r.y, 0.5)
	# remi 16 déc. : tremblement de tête de voile réduit de moitié (faseyement réel inchangé)
	# remi 22 déc. : haut de voile moins faseyant (sauf wave) : tremblement x0,5, balancement x0,35 ;
	# le terme fl (voile choquée) garde 70 % pour qu'une voile lâchée faseye encore franchement
	var ah0 := (0.005 + 0.011 * head_flick) * _k * (1.0 if _wave else 0.5)
	# remi 18 déc. : le haut de voile balance franchement d'un bord à l'autre (vent / sous le vent)
	# et claque par à-coups, comme une vraie voile de windsurf : houle lente + bascule sèche
	var sw_amp := (0.04 + 0.11 * minf(head_flick, 1.4) + 0.10 * fl) * _k
	if not _wave:
		sw_amp = (0.014 + 0.04 * minf(head_flick, 1.4) + 0.07 * fl) * _k
	var sw_t2 := sin(tt * 1.35 + 1.1)
	var h3s := sin(tt * 14.0)
	var h3c := cos(tt * 14.0)
	PerfLog.e("sr_contour")
	PerfLog.b()
	for r in ROWS:
		var v := float(r) / (ROWS - 1)
		var rp := _wave_leech(r) if _wave else _bez3(clew, l1, l2, head_r, v)
		var lp := _luff_point(_luff_v(v, rp.y), belly)
		var row_y := (lp.y + rp.y) * 0.5
		var hb := clampf((row_y - BOOM_H) / (ytop - BOOM_H), 0.0, 1.0)
		var beta := twist_max * pow(hb, 1.3 + 0.5 * gust_open) + 0.02 * _twist * (1.0 - gust_open)
		var sb := sin(beta)
		var cb := cos(beta)
		var chord := lp.distance_to(rp)
		# creux surtout en bas, profil qui s'aplatit vers le haut
		var env := (0.95 + 0.2 * sin(PI * clampf(v * 1.05, 0.0, 1.0))) * (1.0 - 0.62 * v * v)
		var depth := chord * depth_frac * env
		# à hauteur du wishbone la toile reste à l'intérieur des bras : creux réduit autour du wish
		depth *= 1.0 - 0.32 * exp(-pow((row_y - BOOM_H - 0.04) / 0.55, 2.0))
		# Poids « panneau » : 0 sur une latte, 1 au milieu de deux lattes ; bordure libre sous la 1re.
		var w_panel := 0.0
		var w_foot := 0.0
		var b_lo := 0.0
		for bv: float in _bat:
			if v <= bv:
				w_panel = sin(PI * (v - b_lo) / (bv - b_lo))
				if b_lo == 0.0:
					w_foot = 1.0 - v / bv
				break
			b_lo = bv
		if v > float(_bat[_bat.size() - 1]):
			w_panel = sin(PI * (v - b_lo) / (1.0 - b_lo)) * 0.6
		var block := a_block * sin(tt * 2.3 + v * 5.0)
		var ws := smoothstep(0.03, 0.08, v) * (1.0 - smoothstep(0.9, 0.97, v))
		var hv := smoothstep(0.52, 0.82, v)
		# Carreau de Coons sur le contour, réarrangé : p = bordure(u) + (tête(u) - bordure(u)) * v
		# + d0 + (d1 - d0) * u, avec d0/d1 = guindant/chute moins les coins (mêmes valeurs qu'avant)
		var d0 := lp - (tack * (1.0 - v) + head_l * v)
		var dd := rp - (clew * (1.0 - v) + head_r * v) - d0
		# ondes de faseyement : sin(A(v, t) - B(u)) = sin A cos B - cos A sin B
		var fm_v := smoothstep(0.68, 0.9, v)
		var s1 := sin(tt * 12.0 + v * 23.0)
		var c1 := cos(tt * 12.0 + v * 23.0)
		var s2 := sin(tt * 18.0 + v * 37.0)
		var c2 := cos(tt * 18.0 + v * 37.0)
		var ah := ah0 * (1.0 - smoothstep(0.95, 1.0, v))
		var g1s := 0.0
		var g1c := 0.0
		var g2s := 0.0
		var g2c := 0.0
		if hv > 0.0:
			g1s = sin(tt * 14.0 + v * 27.0)
			g1c = cos(tt * 14.0 + v * 27.0)
			g2s = sin(tt * 19.0 + v * 9.0)
			g2c = cos(tt * 19.0 + v * 9.0)
		var pan_k := a_panel * w_panel
		# balancement du haut : phase décalée avec la hauteur (l'onde monte), bascule sèche = claquement
		var sw_w := pow(smoothstep(0.3, 1.0, v), 1.7)
		var sw_ph := v * 2.2
		var sw_a := sin(tt * 0.75 - sw_ph)
		var sw_b := sin(tt * 2.6 + 0.4 - sw_ph * 1.6)
		var sw_snap := sw_b / sqrt(sw_b * sw_b + 0.06)
		var sw_x := sw_amp * sw_w * (0.55 * sw_a + 0.35 * sw_snap + 0.25 * sw_t2) if sw_w > 0.0 else 0.0
		var pan_ph := v * 13.0 - tt * 11.0
		var lpx := lp.x
		var lpz := lp.z
		for c in COLS:
			var u: float = COL_U[c]
			var o := c * 12
			var p := _c_fu[c] + _c_tu[c] * v + d0 + dd * u
			# retrait au point d'écoute : petit décrochement rentrant sous le bout du wishbone,
			# puis la bordure repart en diagonale vers le pied de mât
			# lattes droites : hors bordure et têtière, chaque rangée est une ligne droite
			# entre guindant et chute (vue de côté)
			if ws > 0.0:
				var pl := lp.lerp(rp, u)
				p.y = lerpf(p.y, pl.y, ws)
				p.z = lerpf(p.z, pl.z, ws)
			if _wave:
				_suv[r * COLS + c] = _wave_col(p)
			var dz := p.z - lpz
			var x := belly * (depth * _c_prof[c] + dz * sb) + lpx * (1.0 - u)
			var zf := 0.0
			if sw_x != 0.0:
				x += sw_x * pow(u, 0.8)
				zf += 0.25 * sw_x * u * sw_snap
			if fl > 0.0:
				var spu: float = _c_trig[o]
				var fm := 1.0
				if _rafale:
					fm = fm_v * _c_trig[o + 11]
				x += block * u * fm
				x += pan_k * spu * sin(u * chord * 9.0 + pan_ph) * fm
				var lk := _c_lk[c]
				var free := maxf(lk * lk, w_foot * w_foot * spu)
				if _rafale:
					free = fm * 1.6
				# vibration du monofilm : ondes courtes et rapides qui courent vers la chute
				var slap: float = (s1 * _c_trig[o + 2] - c1 * _c_trig[o + 1]) + 0.45 * (s2 * _c_trig[o + 4] - c2 * _c_trig[o + 3])
				x += a_leech * free * slap
				zf = -0.15 * a_leech * lk * absf(slap)
			# haut de chute au-dessus de la dernière latte : jamais tenu, il faseye toujours un
			# peu en mouvement (plus fort avec le vent apparent)
			# chute haute qui faseye : dès le tiers haut, surtout sur le bord de fuite
			var hf := hv * _c_hf[c]
			if hf > 0.0:
				# remi : faseyement petit et rapide (vibration de monofilm, pas une toile qui ondule)
				x += ah * hf * ((g1s * _c_trig[o + 6] - g1c * _c_trig[o + 5]) + 0.5 * (g2s * _c_trig[o + 8] - g2c * _c_trig[o + 7]))
				zf -= 0.2 * ah * hf * absf(h3s * _c_trig[o + 10] - h3c * _c_trig[o + 9])
			_sv[r * COLS + c] = Vector3(x, p.y, lpz + dz * cb + zf)
	PerfLog.e("sr_grille")
	PerfLog.b()
	_grid_normals()
	PerfLog.e("sr_normales")
	PerfLog.b()

	# Fourreau et lettrage : seulement quand le creux ou la voile changent
	var kv_key := [belly, _head_y, _k, _mast_base_y, _race, _rafale, _foil, _wave, area_m2, BOOM_H]
	var sleeve_new := false
	if kv_key != _kv_key:
		_kv_key = kv_key
		_build_sleeve(belly)
		_ln_key = []
		sleeve_new = true

	# Bouts de harnais : boucles pendantes (gravité dans le repère tournant).
	var down := Vector3.DOWN
	if is_inside_tree():
		down = (_turn.global_transform.basis.inverse() * Vector3.DOWN).normalized()
	# perfs : recalculés quand la gravité vue du gréement a tourné de plus de ~1,5°
	# 21 déc. : bouts photoréalistes (harness_line.gd) ; l'ancien V en tubes (_build_lines) n'est plus dessiné
	_step_lines(down)
	_ln_down = down
	_harness_place(_ln_dt)
	var lines_new := false
	_step_uphaul(down)
	PerfLog.e("sr_fourreau")
	PerfLog.b()
	_build_battens(belly)
	PerfLog.e("sr_lattes")
	PerfLog.b()
	_upload(not _surf_ok or sleeve_new or lines_new)
	PerfLog.e("sr_upload")
	_surf_ok = true


## Fourreau : section en goutte autour du mât, plus gonflée sous le vent (cambers), et lettrage.
func _build_sleeve(belly: float) -> void:
	var kr := ROWS + 2
	for r in kr:
		var y: float
		var scl := 1.0
		if r == 0:
			y = TACK_Y - 0.03
			scl = 0.55
		elif r == kr - 1:
			y = _head_y + 0.03
			scl = 0.12
		else:
			y = lerpf(TACK_Y, _head_y, float(r - 1) / (ROWS - 1))
		var s := clampf((y - TACK_Y) / (_head_y - TACK_Y), 0.0, 1.0)
		var h := _sleeve_half(y, s) * scl
		var c := _sleeve_chord(s) * scl
		var mz := mast_z(y)
		var kp := 1.0 + 0.22 * belly * (1.0 - s)
		var km := 1.0 - 0.22 * belly * (1.0 - s)
		var te := belly * 0.02 * (1.0 - s)
		var base := r * SLEEVE_P
		_kv[base + 0] = Vector3(te, y, mz + c)
		_kv[base + 1] = Vector3(h * 0.8 * kp, y, mz + c * 0.55)
		_kv[base + 2] = Vector3(h * kp, y, mz + c * 0.12)
		_kv[base + 3] = Vector3(h * 0.82, y, mz - h * 0.55)
		_kv[base + 4] = Vector3(0.0, y, mz - h)
		_kv[base + 5] = Vector3(-h * 0.82, y, mz - h * 0.55)
		_kv[base + 6] = Vector3(-h * km, y, mz + c * 0.12)
		_kv[base + 7] = Vector3(-h * 0.8 * km, y, mz + c * 0.55)
	_accum_normals(_kv, _ki, _kn)
	_smooth_sleeve_normals()
	_sleeve_uvs()
	_mat_sleeve.set_shader_parameter("head_len", _head_y - TACK_Y)
	_mat_sleeve.set_shader_parameter("boom_v", BOOM_H - TACK_Y)
	_place_brand(belly)


## 23 déc. : UV du fourreau en mètres. u = distance au milieu avant le long de la section (symétrique :
## le motif est le même des deux côtés, le bord de fuite est le point 0), v = hauteur. UV2 = (distance
## totale milieu avant -> bord de fuite, hauteur au-dessus du pied).
func _sleeve_uvs() -> void:
	var kr := _kv.size() / SLEEVE_P
	for r in kr:
		var b := r * SLEEVE_P
		var arc_a := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # côté +x : 4 -> 3 -> 2 -> 1 -> 0
		var arc_b := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # côté -x : 4 -> 5 -> 6 -> 7 -> 0
		var acc := 0.0
		for j in [3, 2, 1, 0]:
			acc += _kv[b + j].distance_to(_kv[b + j + 1])
			arc_a[j] = acc
		var total_a: float = arc_a[0]
		acc = 0.0
		for j in [5, 6, 7]:
			acc += _kv[b + j].distance_to(_kv[b + j - 1])
			arc_b[j] = acc
		acc += _kv[b + 7].distance_to(_kv[b + 0])
		var total_b := acc
		var um := 0.5 * (total_a + total_b)
		var y := _kv[b + 4].y
		for j in SLEEVE_P:
			var u := 0.0
			if j >= 1 and j <= 3:
				u = arc_a[j] * um / maxf(total_a, 1e-5)
			elif j >= 5:
				u = arc_b[j] * um / maxf(total_b, 1e-5)
			elif j == 0:
				u = um
			_ku[b + j] = Vector2(u, y)
			_ku2[b + j] = Vector2(um, y - TACK_Y)


## 22 déc. : normales du fourreau = normale de la section (plan XZ) lissée entre voisins, sans
## composante verticale : plus de facettes ni de normales qui sautent d'un triangle à l'autre.
func _smooth_sleeve_normals() -> void:
	var kr := _kv.size() / SLEEVE_P
	for r in kr:
		var b := r * SLEEVE_P
		for j in SLEEVE_P:
			var p0 := _kv[b + maxi(j - 1, 0)]
			var p1 := _kv[b + mini(j + 1, SLEEVE_P - 1)]
			var tx := p1.x - p0.x
			var tz := p1.z - p0.z
			var n := Vector3(-tz, 0.0, tx)
			if n.length_squared() < 1e-10:
				n = Vector3(0.0, 0.0, -1.0)
			_kn[b + j] = n.normalized()


# ---------------------------------------------------------------- bouts de harnais photoréalistes
# (21 déc.) Modèle : harness_line.gd. Les maillages sont en cache et partagés entre tous les gréements ;
# ici on ne fait que placer un nœud par bout (base = échelle + cisaillement vers le point bas ou le crochet)
# et donner au shader la direction où flotte la queue de sangle. Aucun maillage refait par image.
const HarnessLine := preload("res://scripts/player/harness_line.gd")
const HL_HOOK_IN := 0.12        # s : fondu du bout qui vient se tendre sur le crochet
const HL_HOOK_PAST := 0.02      # m : l'axe de la gaine passe sous le crochet
var harness_look := {}          # couleurs du bout (col, tube, web, pull, logo), voir HarnessLine.DEFAULTS
var _hl_depth := 0.34           # profondeur du bout libre sous le wishbone (m)
var _hl_len := 0.5              # longueur X du bout accroché (crochet -> milieu des attaches)
var _hl_node: Array[Node3D] = [null, null]
var _hl_mi: Array[Dictionary] = [{}, {}]
var _hl_set: Array[Dictionary] = [{}, {}]
var _hl_k: Array[float] = [0.0, 0.0]
var _hl_sway: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
var _hook_on := false
var _hook_l := Vector3.ZERO     # crochet du harnais, repère tournant
var _hl_wind := Vector3.ZERO    # vent apparent, repère tournant (m/s)


## Crochet du rider (global), longueur du bout et vent apparent (global, m/s) : appelé par le planchiste
## après la pose du rider. Le bout au vent se tend alors vers le crochet.
func set_hook(on: bool, hook_global: Vector3, line_len: float, wind_global: Vector3) -> void:
	var inside := is_inside_tree()
	_hook_on = on and inside
	if inside:
		var inv := _turn.global_transform.affine_inverse()
		if on:
			_hook_l = inv * hook_global
		_hl_wind = inv.basis * wind_global
	if line_len > 0.05:
		_hl_len = line_len
		# remi 22 déc. : bout trop long -> boucle libre de 30 cm environ
		_hl_depth = clampf(line_len * 0.6, 0.24, 0.34)
	_harness_place(-1.0)


## Change les couleurs des bouts (clés de HarnessLine.DEFAULTS).
func set_harness_look(look: Dictionary) -> void:
	harness_look = look
	for li in 2:
		for mi: MeshInstance3D in _hl_mi[li].values():
			mi.queue_free()
		_hl_mi[li] = {}
		_hl_set[li] = {}


func _harness_place(dt: float) -> void:
	var down := _ln_down if _ln_down != Vector3.ZERO else Vector3.DOWN
	var br := _grip_r(0.5)
	for li in 2:
		var sg := 1.0 if li == 0 else -1.0
		var a := boom_point(_line_s(0), sg)
		var ab := boom_point(_line_s(1), sg) - a
		var sp := ab.length()
		if sp < 1e-4:
			continue
		var tg := ab / sp
		var mid := a + ab * 0.5
		var hooked := _hook_on and _hooked and sg == _side
		if dt >= 0.0:
			var kt := 1.0 if hooked else 0.0
			_hl_k[li] = move_toward(_hl_k[li], kt, dt / HL_HOOK_IN) if (dt > 0.0 and dt <= 0.2) else kt
		var k := _hl_k[li]
		var p: Vector3 = _lb[li] if _lb[li] != Vector3.ZERO else mid + down * _hl_depth
		var taut := 0.0
		if k > 0.0:
			var hv := _hook_l - mid
			var hd := maxf(hv.length(), 1e-4)
			taut = smoothstep(0.80, 0.97, hd / _hl_len) * k
			p = p.lerp(_hook_l + hv / hd * HL_HOOK_PAST, k)
		var v := p - mid
		var perp := v - tg * v.dot(tg)
		var d := perp.length()
		if d < 0.05:
			continue
		var side := -sg     # Z local du bout = tg x haut : vers la voile sur le bras +x, d'où le miroir
		var opts := harness_look.duplicate()
		opts["depth"] = d
		opts["taut"] = taut
		opts["spread"] = sp
		opts["side"] = side
		opts["boom_r"] = br
		var ms: Dictionary = HarnessLine.meshes_ready(opts)
		if ms.is_empty():
			ms = _hl_set[li]
			if ms.is_empty():
				ms = HarnessLine.meshes(opts)
		if not is_same(ms, _hl_set[li]):
			_harness_apply(li, ms, side)
		var meta: Dictionary = ms["_meta"]
		var yu := -perp / d
		var bs := Basis(tg, -v / float(meta["depth"]), tg.cross(yu))
		_hl_node[li].transform = Transform3D(bs, mid)
		# queue de sangle : pend selon la gravité, poussée par le vent apparent ; elle ne traverse pas le bout
		var wl := _hl_wind.length()
		var loc := bs.inverse() * (down + _hl_wind * (0.0045 * wl))
		var ll := loc.length()
		if ll < 1e-4:
			continue
		loc /= ll
		if loc.z * side < 0.03:
			loc.z = 0.03 * side
			loc = loc.normalized()
		var sw := Vector4(loc.x, loc.y, loc.z, 0.006 + 0.05 * clampf(wl / 14.0, 0.0, 1.2))
		if sw.distance_squared_to(_hl_sway[li]) > 2e-5:
			_hl_sway[li] = sw
			for nm: String in ["tail", "tailtab"]:
				if _hl_mi[li].has(nm):
					(_hl_mi[li][nm] as MeshInstance3D).set_instance_shader_parameter("sway_dir", sw)


func _harness_apply(li: int, ms: Dictionary, side: float) -> void:
	_hl_set[li] = ms
	if _hl_node[li] == null:
		var n := Node3D.new()
		n.name = "HarnessLine%d" % li
		_turn.add_child(n)
		_hl_node[li] = n
	var mats: Dictionary = {}
	var piv: Vector3 = ms["_meta"]["pivot"]
	for nm: String in HarnessLine.MAT_NAMES:
		var mi: MeshInstance3D = _hl_mi[li].get(nm)
		if mi == null:
			if not ms.has(nm):
				continue
			if mats.is_empty():
				var mo := harness_look.duplicate()
				mo["side"] = side
				mats = HarnessLine.materials(mo)
			mi = MeshInstance3D.new()
			mi.name = nm
			mi.material_override = mats[nm]
			HarnessLine.setup_instance(mi, nm)
			if nm.begins_with("tail"):
				mi.extra_cull_margin = 0.45
				mi.set_instance_shader_parameter("sway_dir", _hl_sway[li] if _hl_sway[li] != Vector4.ZERO else Vector4(0.0, -1.0, 0.0, 0.0))
			_hl_node[li].add_child(mi)
			_hl_mi[li][nm] = mi
		mi.mesh = ms.get(nm)
		if nm.begins_with("tail"):
			mi.set_instance_shader_parameter("tail_pivot", Vector4(piv.x, piv.y, piv.z, 2.1 * li + fmod(float(get_instance_id() % 997), TAU)))


## Pendule du point bas des bouts de harnais libres ; vrai si l'un a bougé de plus de 2 mm
## depuis le dernier maillage (perfs : on ne reconstruit pas une boucle immobile).
func _step_uphaul(down: Vector3) -> void:
	if _uphaul == null or not is_inside_tree() or not is_visible_in_tree():
		return
	var fy := EXT_Y0 + 0.008
	var top := Vector3(0.0, BOOM_H - 0.012, mast_z(BOOM_H) - HEAD_OFF + 0.014)
	var bot := _foot_shifted(Vector3(0.0, fy, mast_z(fy) - Uphaul.FOOT_MAST_R - Uphaul.CORD_R))
	_uphaul.lod = 0 if follow_player else 1
	_uphaul.rebuild_period = (1.0 / 30.0) if follow_player else 0.1
	var dt := _ln_dt
	if _uphaul.nodes().size() != Uphaul.N or top.distance_to(_uphaul.top_anchor) > 0.25 or bot.distance_to(_uphaul.bottom_anchor) > 0.25:
		_uphaul.reset(top, bot)
	else:
		_uphaul.set_anchors(top, bot)
	var gp := _turn.global_position
	if dt > 0.0 and dt < 0.2:
		_uh_speed = lerpf(_uh_speed, minf(gp.distance_to(_uh_pos) / dt, 30.0), 1.0 - exp(-dt * 6.0))
	_uh_pos = gp
	_uphaul.speed = _uh_speed
	_uphaul.down = down
	var mk := [_head_y, _k, _mast_base_y, _mast_top_y, _race, _rafale, _foil, _wave, area_m2, model]
	if mk != _uh_key:
		_uh_key = mk
		_uphaul.mast_changed()
	# perfs (26 déc.) : au loin le brin d'un adversaire reste posé le long du mât (il bouge de quelques mm)
	if dt > 0.0 and (follow_player or uh_near):
		_uphaul.step(dt)


## Demi-largeur avant du fourreau (collision du tire-veille) : zone réduite au pied, puis fourreau.
func _uh_front(y: float) -> float:
	if y < EXT_Y0:
		return 0.0275
	var s := clampf((y - TACK_Y) / (_head_y - TACK_Y), 0.0, 1.0)
	var h := _sleeve_half(maxf(y, TACK_Y), s)
	if y < TACK_Y:
		return lerpf(0.0275, h, (y - EXT_Y0) / (TACK_Y - EXT_Y0))
	return h


func _step_lines(down: Vector3) -> bool:
	var moved := false
	for li in 2:
		var sg := 1.0 if li == 0 else -1.0
		var a := boom_point(_line_s(0), sg)
		var b := boom_point(_line_s(1), sg)
		# remi 22 déc. : le bout est tenu par ses attaches rigides, il part dans l'axe du wishbone
		# (perpendiculaire au plan du wishbone, un peu vers l'extérieur) et ne suit la gravité
		# que très peu ; il ne passe jamais du côté de la voile.
		var out := Vector3(sg, 0.0, 0.0)
		var rest := (Vector3.DOWN + out * (0.10 if sg == _side else 0.16) + down * 0.14).normalized()
		var tgt := (a + b) * 0.5 + rest * _hl_depth
		if _lb[li] == Vector3.ZERO or _ln_dt <= 0.0 or _ln_dt > 0.2:
			_lb[li] = tgt
			_lbv[li] = Vector3.ZERO
		else:
			# ressort peu amorti : le bout balance un peu quand le gréement bouge, puis se calme
			var w := 12.0
			_lbv[li] += ((tgt - _lb[li]) * w * w - _lbv[li] * (2.0 * 0.45 * w)) * _ln_dt
			_lb[li] += _lbv[li] * _ln_dt
			# longueur de bout fixe : le point bas reste à LINE_DROP sous le milieu des attaches
			var m := (a + b) * 0.5
			var off := _lb[li] - m
			if off.length() > 1e-4:
				off = off.normalized()
				# oscillation bornée autour de l'axe de repos (12°), jamais vers la voile
				var dev := off - rest
				if dev.length() > 0.21:
					off = (rest + dev.normalized() * 0.21).normalized()
				if off.x * sg < 0.06:
					off.x = 0.06 * sg
					off = off.normalized()
					_lbv[li].x = 0.0
				_lb[li] = m + off * _hl_depth
		if _lb[li].distance_squared_to(_lb_built[li]) > 4e-6:
			moved = true
	return moved

## Bouts de harnais : V libre (deux brins droits vers le point bas, comme le V accroché).
func _build_lines(down: Vector3) -> void:
	for li in 2:
		var sg := 1.0 if li == 0 else -1.0
		var a := boom_point(_line_s(0), sg)
		var b := boom_point(_line_s(1), sg)
		var hidden := _hooked and sg == _side
		# boucle en goutte : attaches proches en haut, s'élargit et s'arrondit largement en bas
		var tg := (b - a).normalized()
		var mid := (a + b) * 0.5
		var side := tg.cross(down).normalized()
		var pts := PackedVector3Array()
		var lo: Vector3 = _lb[li] if _lb[li] != Vector3.ZERO else mid + down * LINE_DROP
		_lb_built[li] = lo
		var half := (LINE_P - 1) / 2
		for k in LINE_P:
			# brin avant a -> point bas, puis point bas -> b : droits comme le V accroché
			if k <= half:
				pts.append(a.lerp(lo, float(k) / half))
			else:
				pts.append(lo.lerp(b, float(k - half) / (LINE_P - 1 - half)))
		var base_i := li * LINE_PER
		for k in LINE_P:
			var q := pts[k]
			if hidden:
				q = a
			var tk := (pts[mini(k + 1, LINE_P - 1)] - pts[maxi(k - 1, 0)]).normalized()
			var n1 := tk.cross(side).normalized()
			if n1.length_squared() < 0.5:
				n1 = tg
			var n2 := tk.cross(n1).normalized()
			var f := float(k) / (LINE_P - 1)
			var rr := 0.0 if hidden else (0.0085 if (f < 0.12 or f > 0.88) else 0.0065)
			for j in LINE_S:
				var ang := TAU * j / float(LINE_S)
				_lv[base_i + k * LINE_S + j] = q + (n1 * cos(ang) + n2 * sin(ang)) * rr
		# cordelette de réglage : part du haut de la gaine arrière, pend le long du brin, nœud au bout
		var c0 := pts[LINE_P - 3] + side * 0.02
		var cb := base_i + LINE_P * LINE_S
		for k in CORD_P:
			var f := float(k) / (CORD_P - 1)
			var q := c0 + down * (0.2 * f) + tg * (0.02 * f)
			if hidden:
				q = a
			var knot := k >= CORD_P - 2
			var rr := 0.0
			for j in CORD_S:
				var ang := TAU * j / float(CORD_S)
				_lv[cb + k * CORD_S + j] = q + (tg * cos(ang) + side * sin(ang)) * rr
	_accum_normals(_lv, _li, _ln)


func _upload(parts: bool) -> void:
	_mesh.clear_surfaces()
	_arr[Mesh.ARRAY_VERTEX] = _sv
	_arr[Mesh.ARRAY_NORMAL] = _sn
	_arr[Mesh.ARRAY_TEX_UV] = _suv
	_arr[Mesh.ARRAY_TEX_UV2] = _suv2
	_arr[Mesh.ARRAY_INDEX] = _si
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	_arr[Mesh.ARRAY_COLOR] = null
	_arr[Mesh.ARRAY_TEX_UV] = null
	_arr[Mesh.ARRAY_TEX_UV2] = null
	_arr[Mesh.ARRAY_VERTEX] = _bv
	_arr[Mesh.ARRAY_NORMAL] = _bn
	_arr[Mesh.ARRAY_COLOR] = _bc
	_arr[Mesh.ARRAY_INDEX] = _bi
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	_arr[Mesh.ARRAY_COLOR] = null
	_mesh.surface_set_material(0, _mat_sail)
	_mesh.surface_set_material(1, _mat_batten)
	if parts:
		_mesh2.clear_surfaces()
		_arr[Mesh.ARRAY_VERTEX] = _kv
		_arr[Mesh.ARRAY_NORMAL] = _kn
		_arr[Mesh.ARRAY_INDEX] = _ki
		_arr[Mesh.ARRAY_TEX_UV] = _ku
		_arr[Mesh.ARRAY_TEX_UV2] = _ku2
		_mesh2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
		_arr[Mesh.ARRAY_TEX_UV] = null
		_arr[Mesh.ARRAY_TEX_UV2] = null
		_arr[Mesh.ARRAY_VERTEX] = _lv
		_arr[Mesh.ARRAY_NORMAL] = _ln
		_arr[Mesh.ARRAY_COLOR] = _lc
		_arr[Mesh.ARRAY_INDEX] = _li
		_mesh2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
		_arr[Mesh.ARRAY_COLOR] = null
		_mesh2.surface_set_material(0, _mat_sleeve)
		_mesh2.surface_set_material(1, _mat_line)
	# Libère les références pour que les tableaux restent modifiables sans copie.
	_arr[Mesh.ARRAY_VERTEX] = null
	_arr[Mesh.ARRAY_NORMAL] = null
	_arr[Mesh.ARRAY_INDEX] = null


## Points de la voile en coordonnées globales : grille régulière du triangle
## amure / tête / point d'écoute (sert à savoir quelle part de la voile touche l'eau).
## Triangle de la voile en global : point d'amure, tête, point d'écoute.
## Texture de la toile en cours (reflet dans la mer).
func sail_texture() -> Texture2D:
	if _bake_vp == null:
		if not is_inside_tree():
			return null
		_bake_vp = SubViewport.new()
		_bake_vp.name = "SailBake"
		_bake_vp.size = Vector2i(128, 256)
		_bake_vp.transparent_bg = true
		_bake_vp.disable_3d = true
		_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var cr := ColorRect.new()
		cr.size = Vector2(128, 256)
		_bake_mat = ShaderMaterial.new()
		_bake_mat.shader = SH_SAIL_BAKE
		cr.material = _bake_mat
		_bake_vp.add_child(cr)
		add_child(_bake_vp)
		SailDesign.apply(_bake_mat, design, "%.1f" % area_m2)
	return _bake_vp.get_texture()


func sail_tri() -> PackedVector3Array:
	return PackedVector3Array([_to_global_turn(Vector3(0.0, TACK_Y, mast_z(TACK_Y))),
		_to_global_turn(Vector3(0.0, _head_y, mast_z(_head_y))), _to_global_turn(_clew_point())])


func sail_points(n: int = 6) -> PackedVector3Array:
	var a := Vector3(0.0, TACK_Y, mast_z(TACK_Y))
	var h := Vector3(0.0, _head_y, mast_z(_head_y))
	var c := _clew_point()
	var out := PackedVector3Array()
	for i in n + 1:
		for j in n + 1 - i:
			var u := float(i) / n
			var v := float(j) / n
			out.append(_to_global_turn(a + (h - a) * u + (c - a) * v))
	return out


## Point d'écoute (repère tournant), reculé quand la bordure est molle.
func _clew_point() -> Vector3:
	# point d'écoute un peu plus bas et plus en arrière : le bout du wishbone arrive juste
	# au coin de l'encoche, sans traverser la toile
	var z := mast_z(BOOM_H) - HEAD_OFF + _boom_len - _clew_gap + 0.06 - 0.04 * (1.0 - outhaul) * _k
	return Vector3(0.0, BOOM_H + 0.045, z)


## Lattes de la voile course : chaque latte suit la membrane à son iso-v, traverse le fourreau
## et finit en came sombre plaquée sous le vent du mât.
var _bat_ns := PackedFloat32Array()   # 1 / |n1*cj/0,55 + n2*sj| par j (n1, n2 orthonormés : constante)

func _build_battens(belly: float) -> void:
	var nb := BATTENS.size()
	if _bat_ns.size() != BATTEN_P:
		_bat_ns.resize(BATTEN_P)
		for j in BATTEN_P:
			var cj0: float = BAT_COS[j]
			var sj0: float = BAT_SIN[j]
			_bat_ns[j] = 1.0 / sqrt((cj0 / 0.55) * (cj0 / 0.55) + sj0 * sj0)
	for b in nb:
		if b >= _bat.size():
			# voile à moins de lattes (WAVE) : tubes inutilisés repliés sur un point (triangles nuls)
			var b0 := b * BATTEN_R * BATTEN_P
			for k in BATTEN_R * BATTEN_P:
				_bv[b0 + k] = Vector3.ZERO
				_bn[b0 + k] = Vector3.UP
			continue
		var bv: float = _bat[b]
		var rf := bv * (ROWS - 1)
		var r0 := mini(int(rf), ROWS - 2)
		var f := rf - r0
		var base := b * BATTEN_R * BATTEN_P
		var first := _sv[r0 * COLS].lerp(_sv[(r0 + 1) * COLS], f)
		var y := first.y
		var mz := mast_z(y)
		var mr := mast_r(y)
		var rr := (0.0075 if _wave else 0.0105) if bv < 0.8 else 0.008
		var short := b >= SHORT_FROM
		var cs0 := _sv[r0 * COLS + SHORT_C].lerp(_sv[(r0 + 1) * COLS + SHORT_C], f)
		for r in BATTEN_R:
			if short and r < SHORT_C + 2:
				for j in BATTEN_P:
					_bv[base + r * BATTEN_P + j] = cs0
					_bn[base + r * BATTEN_P + j] = Vector3.UP
				continue
			var p: Vector3
			var rad := rr
			if r == 0:
				p = Vector3(belly * (mr + 0.006), first.y, mz + 0.012)
				rad = 0.017
			elif r == 1:
				p = Vector3(belly * (mr + 0.012) * 0.9, first.y, mz + _sleeve_chord(bv) * 0.4)
				rad = 0.014
			else:
				var c := r - 2
				p = _sv[r0 * COLS + c].lerp(_sv[(r0 + 1) * COLS + c], f)
			var pa: Vector3
			var pb: Vector3
			if r == 0:
				pa = p
			elif r == 1:
				pa = Vector3(belly * (mr + 0.006), first.y, mz + 0.012)
			else:
				var c2 := r - 3
				pa = first if c2 < 0 else _sv[r0 * COLS + c2].lerp(_sv[(r0 + 1) * COLS + c2], f)
			if r == BATTEN_R - 1:
				pb = p
			elif r == 0:
				pb = Vector3(belly * (mr + 0.012) * 0.9, first.y, mz + _sleeve_chord(bv) * 0.4)
			elif r == 1:
				pb = first
			else:
				var c3 := r - 1
				pb = _sv[r0 * COLS + c3].lerp(_sv[(r0 + 1) * COLS + c3], f)
			var tg := pb - pa
			if tg.length_squared() < 1e-8:
				tg = Vector3(0.0, 0.0, 1.0)
			tg = tg.normalized()
			var n1 := tg.cross(Vector3.UP).normalized()
			var n2 := n1.cross(tg)
			var a1 := n1 * (rad * 0.55)
			var a2 := n2 * rad
			for j in BATTEN_P:
				var cj: float = BAT_COS[j]
				var sj: float = BAT_SIN[j]
				var k := base + r * BATTEN_P + j
				_bv[k] = p + a1 * cj + a2 * sj
				# normale de la section elliptique (sortante), sans passer par les triangles
				_bn[k] = (n1 * (cj / 0.55) + n2 * sj) * _bat_ns[j]


## Bord d'attaque de la membrane = bord de fuite du fourreau.
## Lettrage du fourreau : à plat sur chaque flanc, lu de la tête vers le pied, centré vers
## le milieu du guindant (là où le mât est presque droit).
func _place_brand(belly: float) -> void:
	var s := 0.56
	var y := lerpf(TACK_Y, _head_y, s)
	var mz := mast_z(y)
	var dir := Vector3(0.0, -0.1, -(mast_z(y + 0.05) - mast_z(y - 0.05))).normalized()
	# le fourreau est plus épais vers le bas du mot : on se cale sur l'épaisseur maxi du tronçon
	var h := maxf(_sleeve_half(y, s), _sleeve_half(y - 0.5 * _k, s - 0.1))
	var c := _sleeve_chord(s)
	for i in _brand_lbl.size():
		var sg := 1.0 if i == 0 else -1.0
		var kp := 1.0 + 0.22 * belly * (1.1 - s) * sg
		var nrm := Vector3(sg, 0.0, 0.0)
		var up := nrm.cross(dir)
		var lb := _brand_lbl[i]
		lb.transform = Transform3D(Basis(dir, up, nrm), Vector3(sg * (h * kp + 0.004), y, mz + c * 0.36))
		lb.text = "SHOT WAVE" if _wave else "SHOTSAIL"
		lb.modulate = Color(0.93, 0.94, 0.97) if _wave else Color(1, 1, 1)
		lb.font_size = 64
		lb.pixel_size = 0.0026 * _k * _sleeve_k()   # le mot tient dans la largeur du fourreau
		if _wave:
			# lettrage moderne : penché, lettres espacées, plus petit (fourreau fin)
			if _wave_font == null and lb.font != null:
				_wave_font = FontVariation.new()
				_wave_font.base_font = lb.font
				_wave_font.spacing_glyph = 10
				_wave_font.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.22, 1.0), Vector2.ZERO)
				set_meta("brand_font", lb.font)
			if _wave_font != null:
				lb.font = _wave_font
			lb.pixel_size = 0.0019 * _k
		elif has_meta("brand_font"):
			lb.font = get_meta("brand_font")
	# taille (ex. 7.8) en grand, blanc, en bas du fourreau sous le wishbone
	var s2 := 0.15
	var y2 := lerpf(TACK_Y, _head_y, s2)
	var dir2 := Vector3(0.0, -0.1, -(mast_z(y2 + 0.05) - mast_z(y2 - 0.05))).normalized()
	var h2 := maxf(_sleeve_half(y2, s2), _sleeve_half(y2 - 0.25 * _k, s2 - 0.05))
	var c2 := _sleeve_chord(s2)
	for i in _size_lbl.size():
		var sg := 1.0 if i == 0 else -1.0
		var kp := 1.0 + 0.22 * belly * (1.1 - s2) * sg
		var nrm := Vector3(sg, 0.0, 0.0)
		var lb := _size_lbl[i]
		lb.text = ("%.1f" % area_m2)
		lb.transform = Transform3D(Basis(dir2, nrm.cross(dir2), nrm), Vector3(sg * (h2 * kp + 0.004), y2, mast_z(y2) + c2 * 0.36))
		lb.font_size = 64
		lb.pixel_size = 0.0045 * _k


# ---------------------------------------------------------------------------
# Voile WAVE : contour de la photo de référence (tables WAVE_*)
# ---------------------------------------------------------------------------

## Hauteur de la photo (px) -> hauteur du gréement : tête et amure aux vraies hauteurs, point
## d'écoute au point d'écoute du gréement (le contour se déforme à peine, quelques cm).
func _wave_y(yp: float) -> float:
	if yp >= WV_YCLEW:
		return lerpf(_wv_clew.y, TACK_Y, (yp - WV_YCLEW) / (WV_YTACK - WV_YCLEW))
	return lerpf(_wv_clew.y, _head_y, (WV_YCLEW - yp) / (WV_YCLEW - WV_YTOP))


func _wave_yp(yg: float) -> float:
	if yg <= _wv_clew.y:
		return WV_YCLEW + (_wv_clew.y - yg) / maxf(_wv_clew.y - TACK_Y, 0.01) * (WV_YTACK - WV_YCLEW)
	return WV_YCLEW - (yg - _wv_clew.y) / maxf(_head_y - _wv_clew.y, 0.01) * (WV_YCLEW - WV_YTOP)


func _wave_prep(clew: Vector3) -> void:
	_wv_clew = clew
	_wv_sxz = sqrt(area_m2 / WAVE_AREA_PX)   # m par px de la photo, même échelle partout


func _wave_pt(yp: float, zr: float) -> Vector3:
	var yg := _wave_y(yp)
	return Vector3(0.0, yg, mast_z(yg) + zr * _wv_sxz)


## Point de la chute pour la rangée r (0 = point d'écoute, ROWS-1 = coin de la têtière).
func _wave_leech(r: int) -> Vector3:
	if r <= 0:
		return _wv_clew
	return _wave_pt(lerpf(WV_YCLEW, WV_YHEAD, float(r) / (ROWS - 1)), float(WAVE_LEECH[r]))


## Point de la bordure pour la colonne c (amure -> point d'écoute) ; reste hors du fourreau.
func _wave_foot(c: int, tack: Vector3, clew: Vector3) -> Vector3:
	if c <= 0:
		return tack
	if c >= COLS - 1:
		return clew
	var p := _wave_pt(float(WAVE_FOOT[c][0]), float(WAVE_FOOT[c][1]))
	p.z = maxf(p.z, tack.z + 0.02)
	return p


## Coordonnées « photo » d'un sommet (z du guindant / 1000, y / 1500), rangées dans les UV (flottants
## 32 bits, sans déformation) : le shader découpe la fenêtre et peint les panneaux dans ce repère.
func _wave_col(p: Vector3) -> Vector2:
	var zr := (p.z - mast_z(p.y)) / _wv_sxz
	return Vector2(zr / 1000.0, _wave_yp(p.y) / 1500.0)


## Retour aux UV normales (u, v) de la grille quand on quitte la voile WAVE.
func _reset_uv() -> void:
	for r in ROWS:
		for c in COLS:
			_suv[r * COLS + c] = Vector2(float(COL_U[c]), 1.0 - float(r) / (ROWS - 1))


## Textures de la toile SHOT WAVE (peintes par tools/paint_wave.py), chargées une fois.
static var _wave_tex := {}
static func _wave_texture(file: String) -> Texture2D:
	if _wave_tex.has(file):
		return _wave_tex[file]
	var path := "res://assets/textures/" + file
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	else:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
	_wave_tex[file] = t
	return t


## Toile de la voile WAVE : textures et taille transmises aux shaders (w_on = false ailleurs).
func _apply_wave_window() -> void:
	if _mat_sail == null:
		return
	_mat_sail.set_shader_parameter("w_on", _wave)
	if not _wave:
		return
	_mat_sail.set_shader_parameter("w_alb", _wave_texture("sail_wave_albedo.png"))
	_mat_sail.set_shader_parameter("w_nr", _wave_texture("sail_wave_nr.png"))
	_mat_sail.set_shader_parameter("w_digits", _wave_texture("sail_wave_digits.png"))
	var tenths := clampi(roundi(area_m2 * 10.0), 10, 99)
	_mat_sail.set_shader_parameter("w_size", Vector2i(tenths / 10, tenths % 10))

## Paramètre du guindant pour la rangée v : au-dessus du wishbone, la rangée part du mât à
## peine plus bas que la chute (lattes presque horizontales, qui montent un peu vers la chute).
func _luff_v(v: float, leech_y: float) -> float:
	# les lattes du haut montent de plus en plus vers la chute (bout côté mât plus bas)
	var rise := 0.42 * _k * smoothstep(0.45, 0.9, v)
	var s_match := clampf((leech_y - 0.07 * _k - rise - TACK_Y) / (_head_y - TACK_Y), 0.0, 1.0)
	if _wave:
		# lattes horizontales : les fourreaux peints sur la toile tombent pile sur les lattes
		s_match = clampf((leech_y - TACK_Y) / (_head_y - TACK_Y), 0.0, 1.0)
	var w := smoothstep(0.0, 0.22, v) * (1.0 - smoothstep(0.9, 1.0, v))
	return lerpf(v, maxf(s_match, v), w)


## Bordure en ligne brisée (tracé de remi) : amure -> bas de l'encoche en diagonale droite,
## flanc d'encoche presque vertical (0,6 m), puis court palier le long du wishbone jusqu'au
## point d'écoute.
func _foot(u: float, tack: Vector3, clew: Vector3) -> Vector3:
	var p1 := clew + Vector3(0.0, -0.02 * _k, -0.1 * _boom_len)
	var p2 := p1 + Vector3(0.0, -0.62 * _k - FOOT_LOW, -0.07 * _k)
	if u <= FOOT_U2:
		# 1er janv. 2027, remi : « trop d'espace entre la voile et la planche ». La bordure ne monte plus
		# tout à fait en ligne droite de l'amure à l'encoche : elle est à peine creusée vers le pont.
		var t := u / FOOT_U2
		var sag := FOOT_SAG * foot_sag_k
		return tack.lerp(p2, t) + Vector3(0.0, -sag * _k * pow(sin(PI * pow(t, 0.62)), 1.15), 0.0)
	if u <= FOOT_U1:
		return p2.lerp(p1, (u - FOOT_U2) / (FOOT_U1 - FOOT_U2))
	return p1.lerp(clew, (u - FOOT_U1) / (1.0 - FOOT_U1))


func _luff_point(v: float, belly: float) -> Vector3:
	var y := lerpf(TACK_Y, _head_y, v)
	var s := v
	return Vector3(belly * 0.02 * (1.0 - s), y, mast_z(y) + _sleeve_chord(s) * 0.97)


# ---------------------------------------------------------------------------
# Pièces fixes : rallonge, mât, wishbone
# ---------------------------------------------------------------------------

## Tableaux du mât et du wishbone déjà calculés, par forme de gréement (~30 ms chacun) : partagés entre
## les voiles, chacune garde ses matériaux. Vidé quand il grossit (curseurs de réglage).
const SPARS_KEEP := 40
static var _spars_made := {}

func _build_spars() -> ArrayMesh:
	var key := [model, boom_model, area_m2, _k, BOOM_H, _mast_base_y, _mast_top_y, _boom_len, _clew_gap, _notch_k, _wave, _head_y, outhaul]
	if not _spars_made.has(key):
		if _spars_made.size() >= SPARS_KEEP:
			_spars_made.clear()
		_spars_made[key] = [_spars_arrays(), BoomBuild.make(self)]
	var made: Array = _spars_made[key]
	var sm := ArrayMesh.new()
	sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0])
	# carbone tissé verni sur mât, rallonge et bras de wishbone ; le reste garde sa couleur
	_mat_spars = G.carbon_material(6.8, false)
	sm.surface_set_material(0, _mat_spars)
	# wishbone : boom_build.gd (surface à part)
	_mat_boom = BoomBuild.add_surface(sm, made[1])
	_paint_spars()
	return sm


func _spars_arrays() -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var carbon := Color(0.04, 0.04, 0.045, 0.0)   # alpha 0 : zone carbone tissé (shader)
	var grip := Color(0.13, 0.13, 0.14)
	var alu := Color(0.62, 0.64, 0.67)
	var plastic := Color(0.07, 0.07, 0.075, 0.97)   # alpha 0,97 : plastique texturé (grain)
	var ref_x := Vector3(1.0, 0.0, 0.0)
	var id := Transform3D.IDENTITY

	# Rallonge carbone avec collier et poulie de point d'amure.
	G.loft(st, [Vector4(EXT_Y0, 0.02, 0.02, 0.0), Vector4(_mast_base_y + 0.02, 0.0215, 0.0215, 0.0)],
			12, id, func(y: float, _a: float) -> Color: return alu if y > _mast_base_y - 0.06 else carbon,
			Callable(), true)
	# collier de pied de mât en carbone, chanfreiné, avec un jonc alu fin en haut
	G.loft(st, [Vector4(EXT_Y0 + 0.018, 0.0235, 0.0235, 0.0), Vector4(EXT_Y0 + 0.024, 0.029, 0.029, 0.0),
			Vector4(EXT_Y0 + 0.054, 0.029, 0.029, 0.0), Vector4(EXT_Y0 + 0.06, 0.0235, 0.0235, 0.0)], 24, id,
			func(y: float, _a: float) -> Color: return alu if y > EXT_Y0 + 0.057 else carbon, Callable(), true)

	# Mât cintré.
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var n := 24
	for i in n + 1:
		var y := lerpf(_mast_base_y, _mast_top_y, float(i) / n)
		path.append(Vector3(0.0, y, mast_z(y)))
		var r := mast_r(y)
		radii.append(Vector2(r, r))
	# alpha 0,15 : zone « mât » que CUSTOM peut laquer (shaders/carbon.gdshader)
	var mast_c := Color(carbon.r, carbon.g, carbon.b, 0.15)
	G.sweep(st, path, radii, ref_x, 10, id, func(_i: int, _a: float) -> Color: return mast_c, true)

	st.generate_normals()
	st.index()
	return st.commit_to_arrays()


# ---------------------------------------------------------------------------
# Wishbone refait d'après les photos : bras, poignées mousse, zone d'extension à collier,
# arrière arrondi avec poulie, point d'écoute à anneau et bout court
# ---------------------------------------------------------------------------

## Repère local dont l'axe Y est `axis` (pour poser des pièces le long d'un bras).
static func _frame_y(axis: Vector3) -> Basis:
	var bx := axis.cross(Vector3.UP)
	if bx.length_squared() < 1e-6:
		bx = Vector3.RIGHT
	bx = bx.normalized()
	return Basis(bx, axis, bx.cross(axis))


## Tronçon de bras entre s0 et s1 ; rfun(f) donne le rayon (f de 0 à 1 sur le tronçon).
func _arm_seg(st: SurfaceTool, s0: float, s1: float, sg: float, rfun: Callable, c: Color, n: int = 8) -> void:
	var ap := PackedVector3Array()
	var ar := PackedVector2Array()
	for i in n + 1:
		var f := float(i) / n
		ap.append(boom_point(lerpf(s0, s1, f), sg))
		var r := float(rfun.call(f))
		ar.append(Vector2(r, r))
	G.sweep(st, ap, ar, Vector3.UP, 10, Transform3D.IDENTITY, func(_i: int, _a: float) -> Color: return c, true)


## Collier de serrage autour d'un bras (mâchoire moulée + petit levier vers l'extérieur).
func _arm_collar(st: SurfaceTool, s: float, sg: float, r: float, ln: float, body: Color, lever: Color) -> void:
	var c0 := boom_point(s - ln * 0.5 / _boom_len, sg)
	var c1 := boom_point(s + ln * 0.5 / _boom_len, sg)
	var ax := (c1 - c0).normalized()
	var bs := _frame_y(ax)
	var ctr := (c0 + c1) * 0.5
	var xw := Transform3D(bs, ctr)
	G.loft(st, [Vector4(-ln * 0.5, r * 0.9, r * 0.9, 0.0), Vector4(-ln * 0.5 + 0.005, r, r, 0.0),
			Vector4(ln * 0.5 - 0.005, r, r, 0.0), Vector4(ln * 0.5, r * 0.9, r * 0.9, 0.0)], 14, xw,
			func(_y: float, _a: float) -> Color: return body, Callable(), true)
	# levier : petite palette couchée vers l'arrière et vers l'extérieur
	var out := Vector3(sg, 0.0, 0.0)
	var la := (out + ax * 0.35).normalized()
	var lb := _frame_y(la)
	G.loft(st, [Vector4(0.0, 0.008, 0.012, 0.0), Vector4(0.026, 0.005, 0.011, 0.0), Vector4(0.032, 0.0, 0.008, 0.0)], 8,
			Transform3D(lb, ctr + out * (r * 0.8)),
			func(_y: float, _a: float) -> Color: return lever, Callable(), true)


func _boom_colors() -> Dictionary:
	if boom_model == BM_ALU:
		return {"collar": Color(0.1, 0.1, 0.11, 0.97), "lever": Color(0.5, 0.52, 0.55, 0.97), "r": 0.0178}
	if boom_model == BM_PRO:
		return {"collar": Color(0.8, 0.07, 0.05, 0.97), "lever": Color(0.95, 0.12, 0.07, 0.97), "r": 0.0165}
	return {"collar": Color(0.62, 0.64, 0.67, 0.97), "lever": Color(0.12, 0.12, 0.13, 0.97), "r": 0.0165}


## Position de l'arrière : le centre de la courbe qui relie les deux bras (z).
const HEAD_OFF := 0.058         # axe du tube de tête -> axe du mât (0,08 avant le 22 déc.)
const TAIL_BULGE := 0.13        # décalage des points de contrôle (profondeur de la courbe ~ 0,75 x)
const S_CLIP := 0.58            # fin de la partie avant (mousse) : collier d'extension, puis carbone nu

func _tail_center_z() -> float:
	return mast_z(BOOM_H) - HEAD_OFF + boom_end_s() * _boom_len + 0.75 * TAIL_BULGE


func _grip_r(f: float) -> float:
	var e := minf(smoothstep(0.0, 0.04, f), smoothstep(1.0, 0.96, f))
	return lerpf(float(_boom_colors().r), 0.0205, e)


## Sangle de harnais (néoprène noir, panneau jaune au-dessus) enroulée autour de la poignée.
func _harness_strap(st: SurfaceTool, s: float, sg: float, ln: float, adj: bool) -> void:
	var c0 := boom_point(s - ln * 0.5 / _boom_len, sg)
	var c1 := boom_point(s + ln * 0.5 / _boom_len, sg)
	var ax := (c1 - c0).normalized()
	var xw := Transform3D(_frame_y(ax), (c0 + c1) * 0.5)
	var blk := Color(0.04, 0.04, 0.045, 0.92)
	var yel := Color(0.95, 0.72, 0.05, 0.92)
	var hl := ln * 0.5
	G.loft(st, [Vector4(-hl, 0.0215, 0.0215, 0.0), Vector4(-hl + 0.004, 0.0262, 0.0262, 0.0),
			Vector4(hl - 0.004, 0.0262, 0.0262, 0.0), Vector4(hl, 0.0215, 0.0215, 0.0)], 14, xw,
			func(y: float, a: float) -> Color:
				return yel if (sin(a) < -0.35 and absf(y) < hl - 0.012 and not adj) else blk,
			Callable(), true)
	if adj:
		# sangle réglable : languette qui pend avec son anneau, comme sur les bouts de harnais réels
		var hang := (c0 + c1) * 0.5 + Vector3(sg * 0.012, -0.024, 0.0)
		G.loft(st, [Vector4(0.0, 0.0075, 0.0015, 0.0), Vector4(-0.08, 0.0075, 0.0015, 0.0)], 4,
				Transform3D(Basis(), hang),
				func(_y: float, _a: float) -> Color: return blk, Callable(), true)
		var rp := PackedVector3Array()
		var rr2 := PackedVector2Array()
		for i in 17:
			var a := TAU * float(i) / 16.0
			rp.append(hang + Vector3(0.0, -0.094 + cos(a) * 0.014, sin(a) * 0.014))
			rr2.append(Vector2(0.0022, 0.0022))
		G.sweep(st, rp, rr2, Vector3.RIGHT, 5, Transform3D.IDENTITY,
				func(_i: int, _a: float) -> Color: return Color(0.6, 0.62, 0.66), false)


func _boom_arms(st: SurfaceTool, carbon: Color, _grip: Color, alu: Color, plastic: Color) -> void:
	var se := boom_end_s()
	var col := _boom_colors()
	var rr: float = col.r
	var arm_c := Color(carbon.r, carbon.g, carbon.b, 0.25)   # alpha 0,25 : carbone nu laquable (alu brossé en modèle ALU)
	var foam := Color(0.075, 0.075, 0.08, 0.92)              # alpha 0,92 : mousse texturée
	for sg: float in [1.0, -1.0]:
		# partie avant : mousse texturée de la tête au collier ; ensuite carbone nu jusqu'à l'arrière
		_arm_seg(st, 0.035, S_CLIP, sg, _grip_r, foam, 40)
		_arm_seg(st, S_CLIP, se, sg, func(_f: float) -> float: return rr, arm_c, 10)
		_arm_collar(st, S_CLIP + 0.012, sg, rr + 0.0085, 0.06, col.collar, col.lever)
		# (21 déc.) sangles remplacées par les attaches de harness_line.gd
	# arrière : courbe en carbone nu d'un bras à l'autre
	var pl := boom_point(se, -1.0)
	var pr := boom_point(se, 1.0)
	var up := Vector3(0.0, 0.0, TAIL_BULGE)
	var tp := PackedVector3Array()
	var tr := PackedVector2Array()
	for i in 21:
		var u := float(i) / 20.0
		var a := pl.lerp(pl + up, u)
		var b := (pl + up).lerp(pr + up, u)
		var c := (pr + up).lerp(pr, u)
		tp.append(a.lerp(b, u).lerp(b.lerp(c, u), u))
		tr.append(Vector2(rr, rr))
	G.sweep(st, tp, tr, Vector3.UP, 10, Transform3D.IDENTITY, func(_i: int, _a: float) -> Color: return arm_c, true)
	# bloc moulé au milieu de la courbe : poulie du bout d'écoute ; en PRO, levier rouge de réglage de bordure
	var zb := _tail_center_z()
	var yb := BOOM_H + 0.035
	var xb := Basis(Vector3.BACK, PI * 0.5)
	G.loft(st, [Vector4(-0.034, 0.019, 0.022, 0.0), Vector4(-0.03, 0.022, 0.026, 0.0), Vector4(0.03, 0.022, 0.026, 0.0),
			Vector4(0.034, 0.019, 0.022, 0.0)], 14, Transform3D(xb, Vector3(0.0, yb, zb)),
			func(_y: float, _a: float) -> Color: return plastic, Callable(), true)
	G.loft(st, [Vector4(-0.012, 0.0165, 0.0165, 0.0), Vector4(0.012, 0.0165, 0.0165, 0.0)], 14,
			Transform3D(xb, Vector3(0.0, yb + 0.002, zb - 0.026)),
			func(_y: float, _a: float) -> Color: return alu, Callable(), true)
	if boom_model == BM_PRO:
		var lv := Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0.0, yb + 0.02, zb + 0.004))
		G.loft(st, [Vector4(0.0, 0.012, 0.016, 0.0), Vector4(0.034, 0.009, 0.014, 0.0), Vector4(0.046, 0.003, 0.01, 0.0)], 10, lv,
				func(_y: float, _a: float) -> Color: return col.lever, Callable(), true)
		G.loft(st, [Vector4(-0.008, 0.014, 0.014, 0.0), Vector4(0.008, 0.014, 0.014, 0.0)], 12,
				Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.026, yb, zb + 0.006)),
				func(_y: float, _a: float) -> Color: return col.lever, Callable(), true)


## Point d'écoute : anneau alu cousu dans la voile, boucle de sangle, bout court et simple jusqu'à la poulie.
## Repère local : l'origine est le coin de l'encoche (point d'attache), le mesh suit la bordure.
func _build_clew() -> ArrayMesh:
	# (21 déc.) palan de bordure détaillé, plus d'anneau : boom_build.gd
	var org := _clew_point() + Vector3(0.0, 0.028, -0.07)
	_clew_mi.position = org
	if _mat_boom != null:
		_clew_mi.material_override = _mat_boom
	return BoomBuild.clew(self, org)

## Marque sur la tranche extérieure des poignées, lisible de l'extérieur de chaque bras.
func _place_boom_labels() -> void:
	for i in _boom_lbl.size():
		var sg := 1.0 if i == 0 else -1.0
		var s := 0.41
		var p := boom_point(s, sg)
		var d := (boom_point(s + 0.02, sg) - boom_point(s - 0.02, sg)).normalized()
		var xdir := -sg * d
		var n := Vector3(sg, 0.0, 0.0)
		n = (n - xdir * n.dot(xdir)).normalized()
		var y := n.cross(xdir)
		var lb := _boom_lbl[i]
		lb.transform = Transform3D(Basis(xdir, y, n), p + n * 0.0212)
		lb.visible = false   # marque imprimée sur la mousse (boom.gdshader)



func _make_materials() -> void:
	# toile : shader dédié (shaders/sail.gdshader) pour le contre-jour : soleil diffusé à
	# travers le monofilm (plus de disque cramé), translucidité douce du tissu, même
	# réfraction légère qu'avant (une seule copie d'écran, coût faible)
	_mat_sail = ShaderMaterial.new()
	_mat_sail.shader = SH_SAIL
	# trame fine du monofilm / dacron (UV2 en ~20 cm)
	_mat_sail.set_shader_parameter("weave_n", G.micro_normal("weave", 1.2))

	# 23 déc. (remi : « plus de détails ») : shader dédié shaders/sleeve.gdshader, tissu tissé, coutures
	# plates surpiquées, renforts, usure, en UV (m) et non plus en triplanar : pas de dents de scie.
	# Reste opaque, sans ombres reçues, normales lissées du maillage conservées.
	_mat_sleeve = ShaderMaterial.new()
	_mat_sleeve.shader = SH_SLEEVE
	_mat_sleeve.set_shader_parameter("albedo", Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 1.0))

	_mat_line = StandardMaterial3D.new()
	_mat_line.albedo_color = Color(1, 1, 1)
	_mat_line.vertex_color_use_as_albedo = true
	_mat_line.roughness = 0.8
	_mat_line.cull_mode = BaseMaterial3D.CULL_DISABLED
	G.add_micro_tri(_mat_line, "weave", 2.5, 60.0, 0.1)

	_mat_batten = ShaderMaterial.new()
	_mat_batten.shader = SH_BATTEN


## Taille de voile écrite en petit au point d'écoute (masque des marquages, SailDesign.marks).
static var size_text := "7.8"


## Prépare le masque des marquages du joueur (pendant l'écran de chargement).
static var _prewarmed := false
static func prewarm(_acc: Color = Color.WHITE) -> void:
	if _prewarmed:
		return
	_prewarmed = true
	var d := SailDesign.player()
	SailDesign.marks(size_text, SailDesign.sail_number(d))
