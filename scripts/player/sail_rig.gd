class_name SailRig
extends Node3D
## Gréement de slalom 7,8 m² (esprit Warp : guindant 488 cm, wishbone 216 cm, 7 lattes,
## 4 cambers, mât 460 cm + rallonge). Origine = pied de mât, +Y le long du mât,
## corde vers +Z quand l'angle d'écoute vaut 0. `main` règle le transform (quête, inclinaison).
## La voile (13 × 29 sommets), le fourreau et les bouts de harnais sont reconstruits à chaque
## appel de `set_state` dans des tableaux réutilisés.

const G := preload("res://scripts/player/gear.gd")

const EXT_Y0 := 0.07          # bas de la rallonge (au-dessus du cardan)
const TACK_Y := 0.10          # point d'amure : la voile descend jusqu'au pont
const BOOM_H := 1.44          # hauteur du wishbone sur le mât (identique pour toutes les tailles)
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
const ROWS := 29
const BATTENS := [0.1, 0.26, 0.42, 0.57, 0.71, 0.85]
const SHORT_FROM := 4          # lattes du haut (index >= 4) : ne vont pas jusqu'au mât
const SHORT_C := 2             # colonne où elles commencent
const HAND_S_FRONT := 0.18    # position des mains le long du wishbone (0 = tête, 1 = arrière)
const HAND_S_BACK := 0.40
const HARNESS_S0 := 0.27      # attaches du bout de harnais (sangles autour du tube)
const HARNESS_S1 := 0.315
const SLEEVE_P := 8           # points par section du fourreau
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
const SAIL_MODELS := ["slalom", "race", "rafale"]
const RACE_TURQ := Color(0.25, 0.82, 0.8)
const RAFALE_TEAL := Color(0.015, 0.2, 0.23)
const RAFALE_ORANGE := Color(0.9, 0.3, 0.02)

var accent := Color(0.93, 0.3, 0.08)
var area_m2 := REF_AREA
var outhaul := 0.5            # 0 bordure molle (creux, chute fermée) .. 1 dure (plate, chute ouverte)
var model := "slalom"
var _race := false
var _rafale := false
var _clew_gap := 0.05         # recul du point d'écoute par rapport au bout du wishbone

var _k := 1.0                 # échelle linéaire = sqrt(surface / 7,8)
var _head_y := TACK_Y + REF_LUFF
var _mast_top_y := TACK_Y + REF_LUFF
var _mast_base_y := TACK_Y + REF_LUFF - REF_MAST
var _boom_len := REF_BOOM
var _spars: MeshInstance3D

var _turn: Node3D
var _sail_mi: MeshInstance3D
var _mesh: ArrayMesh
var _mat_sail: ShaderMaterial
const SH_SAIL := preload("res://shaders/sail.gdshader")
var _mat_sleeve: StandardMaterial3D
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
var _ki := PackedInt32Array()
var _lv := PackedVector3Array()
var _ln := PackedVector3Array()
var _li := PackedInt32Array()
var _lc := PackedColorArray()
var _bv := PackedVector3Array()
var _bn := PackedVector3Array()
var _bc := PackedColorArray()
var _bi := PackedInt32Array()
var _mat_batten: StandardMaterial3D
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
## perfs : valeurs par colonne de la grille de la voile (bordure, têtière, profil), une fois par image
var _c_fu := PackedVector3Array()
var _c_tu := PackedVector3Array()
var _c_prof := PackedFloat64Array()
var _c_hf := PackedFloat64Array()
var _c_lk := PackedFloat64Array()


func _init() -> void:
	name = "SailRig"
	_turn = Node3D.new()
	_turn.name = "Turn"
	add_child(_turn)
	_spars = MeshInstance3D.new()
	_spars.name = "Spars"
	_spars.mesh = _build_spars()
	_turn.add_child(_spars)
	var fj := MeshInstance3D.new()
	fj.name = "FootJoint"
	fj.mesh = G.build_foot_joint()
	_turn.add_child(fj)
	_mesh = ArrayMesh.new()
	_sail_mi = MeshInstance3D.new()
	_sail_mi.name = "Sail"
	_sail_mi.mesh = _mesh
	_turn.add_child(_sail_mi)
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
	_make_materials()
	_alloc_buffers()
	_rebuild()


## Taille de voile (5,8 à 8,4 m²), tension de bordure (0 molle .. 1 dure) et modèle.
## Guindant, wishbone et mât suivent l'échelle Warp (488 / 216 / 460 cm pour 7,8 m²) ;
## la voile course a un guindant 4 % plus long et un point d'écoute 15 cm avant le bout du wish.
func configure(area: float, outhaul_tension: float, sail_model: String = "slalom") -> void:
	area_m2 = clampf(area, 3.0, 12.0)
	outhaul = clampf(outhaul_tension, 0.0, 1.0)
	var was_model := model
	model = sail_model if SAIL_MODELS.has(sail_model) else "slalom"
	_rafale = model == "rafale"
	_race = model == "race" or _rafale
	# le bout du wishbone s'arrête dans l'encoche du point d'écoute
	_clew_gap = 0.04 if _rafale else (0.05 if _race else 0.03)
	_k = sqrt(area_m2 / REF_AREA)
	_head_y = TACK_Y + REF_LUFF * _k * (1.04 if model == "race" else 1.0)
	_mast_top_y = _head_y
	_mast_base_y = _head_y - REF_MAST * _k
	_boom_len = REF_BOOM * _k
	_spars.mesh = _build_spars()
	var st := "%.1f" % area_m2
	if was_model != model or st != size_text:
		size_text = st
		set_accent(accent)
		_color_battens()
	_rebuild()


## Fiche du modèle, pour l'interface et la physique (multiplicateurs autour de 1).
## power_mult : puissance à surface égale ; flutter_mult : faseyement ; top_speed_mult : vitesse de pointe.
static func sail_specs(sail_model: String) -> Dictionary:
	if sail_model == "rafale":
		return {"model": "rafale", "name": "SHOTSAIL SLALOM CAM", "pro": true, "battens": 6, "cams": 3,
				"power_mult": 1.08, "top_speed_mult": 1.02, "flutter_mult": 0.25, "weight_mult": 1.25}
	if sail_model == "race":
		return {"model": "race", "name": "SHOTSAIL RACE CAM", "pro": true, "battens": 6, "cams": 4,
				"power_mult": 1.06, "top_speed_mult": 1.03, "flutter_mult": 0.5, "weight_mult": 1.0}
	return {"model": "slalom", "name": "SHOTSAIL FREERIDE", "pro": false, "battens": 6, "cams": 4,
			"power_mult": 1.0, "top_speed_mult": 1.0, "flutter_mult": 1.0, "weight_mult": 1.0}


## Change la couleur d'accent de la voile (régénère la texture). La voile course garde ses couleurs.
func set_accent(c: Color) -> void:
	accent = c
	if _rafale:
		_mat_sail.set_shader_parameter("albedo_tex", _cached_tex("rafale", accent))
		_mat_sleeve.albedo_color = Color(RAFALE_ORANGE.r * 0.75, RAFALE_ORANGE.g * 0.7, RAFALE_ORANGE.b, 0.93)
	elif _race:
		_mat_sail.set_shader_parameter("albedo_tex", _cached_tex("race", accent))
		_mat_sleeve.albedo_color = Color(0.06, 0.08, 0.32, 0.96)
	else:
		_mat_sail.set_shader_parameter("albedo_tex", _slalom_tex_cached(accent))
		_mat_sleeve.albedo_color = Color(accent.r, accent.g, accent.b, 0.96)
	if _sticker != null:
		_mat_sail.set_shader_parameter("albedo_tex", _with_sticker(_mat_sail.get_shader_parameter("albedo_tex"), _sticker))
	_color_battens()


## Sticker d'événement (STORM CHALLENGE) collé au milieu de la voile, null pour l'enlever.
var _sticker: Image = null

func set_sticker(img: Image) -> void:
	if img == _sticker:
		return
	_sticker = img
	set_accent(accent)


## Copie de la texture de voile avec le sticker dans le panneau du milieu (au-dessus du
## monofilm). La texture est étirée (u = corde, v = guindant) : le sticker est écrasé en
## pixels pour garder ses proportions sur la toile, et retourné comme SHOTSAIL pour se lire
## du même côté.
static func _with_sticker(tex: Texture2D, sticker: Image) -> Texture2D:
	if tex == null or sticker == null:
		return tex
	var img := tex.get_image()
	if img == null:
		return tex
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	# ~1,3 m de large sur une corde de ~2,2 m, guindant ~4,8 m
	var sw := roundi(w * 0.6)
	var aspect := float(sticker.get_width()) / float(sticker.get_height())
	var sh := roundi(float(sw) * (2.2 / 4.8) * float(h) / float(w) / aspect)
	var st := sticker.duplicate()
	if st.is_compressed():
		st.decompress()
	st.clear_mipmaps()
	st.convert(Image.FORMAT_RGBA8)
	st.resize(sw, sh, Image.INTERPOLATE_LANCZOS)
	st.flip_x()
	var x0 := roundi(w * 0.2)
	var y0 := roundi(h * (1.0 - 0.56))
	img.blend_rect(st, Rect2i(0, 0, sw, sh), Vector2i(x0, y0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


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
	_camber = clampf(camber, 0.0, 1.0)
	_twist = clampf(twist, 0.0, 1.0)
	_flutter = clampf(flutter, 0.0, 1.0)
	_rebuild()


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
	_hands["front"] = _to_global_turn(boom_point(HAND_S_FRONT - 0.05 + 0.04 * (_hs_f - 0.25), sg))   # main avant plus près du mât (remi)
	_hands["back"] = _to_global_turn(boom_point(HAND_S_BACK + 0.15 * (_hs_b - 0.25), sg))
	return _hands


## Deux points globaux d'attache du bout de harnais sur le bras au vent.
func harness_points(side: float) -> Array:
	var sg := 1.0 if side >= 0.0 else -1.0
	_harness[0] = _to_global_turn(boom_point(HARNESS_S0, sg))
	_harness[1] = _to_global_turn(boom_point(HARNESS_S1, sg))
	return _harness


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
	return 1.05 * _k * pow(s, 2.9)


func mast_r(y: float) -> float:
	if y < _mast_base_y:
		return 0.0215
	var s := clampf((y - _mast_base_y) / (_mast_top_y - _mast_base_y), 0.0, 1.0)
	return lerpf(0.0245, 0.0145, pow(s, 1.3))


## Point du bras de wishbone (sg = +1 bras +X, -1 bras -X), s de 0 (tête) à 1 (arrière).
func boom_point(s: float, sg: float) -> Vector3:
	var z0 := mast_z(BOOM_H) - 0.08
	# forme en goutte (wishbone de slalom) : tête ronde, plus large vers 22 % (≈ 50 cm),
	# puis bras presque droits qui se resserrent jusqu'à un arrière étroit (≈ 11 cm)
	# s reste en fraction de _boom_len (mains, harnais) ; la forme suit le bras raccourci
	var sc := clampf(s / boom_end_s(), 0.0, 1.0)
	var hw: float
	if sc < 0.22:
		hw = 0.285 * pow(sin(PI * 0.5 * sc / 0.22), 0.6)
	else:
		hw = lerpf(0.285, 0.065, pow((sc - 0.22) / 0.78, 0.9))
	return Vector3(sg * hw, BOOM_H + 0.035 * sc, z0 + s * _boom_len)


## Fin du wishbone (fraction de _boom_len) : il s'arrête au coin de l'encoche du point d'écoute.
func boom_end_s() -> float:
	return 1.0 - (_clew_gap + 0.1 * _boom_len - 0.012 * _k) / _boom_len


## Coin de l'encoche, où le point d'écoute est frappé sur le bout du wishbone.
func _clew_attach() -> Vector3:
	return _clew_point() + Vector3(0.0, -0.02 * _k, -0.1 * _boom_len)


## Corde du fourreau (large à 4 cambers sur la voile course).
## Fourreau large (cambers), qui s'élargit encore dans le haut comme sur les voiles de slalom
## et de course actuelles, puis se referme sous la têtière.
## Largeur du fourreau : maximale à hauteur de wishbone, plus fine en bas, puis se réduit
## progressivement jusqu'à la tête.
func _sleeve_chord(s: float) -> float:
	var peak := 0.3 if not _race else (0.35 if not _rafale else 0.38)
	var sb := clampf((BOOM_H - TACK_Y) / (_head_y - TACK_Y), 0.05, 0.6)
	var f: float
	if s < sb:
		f = lerpf(0.55, 1.0, smoothstep(0.0, 1.0, s / sb))
	else:
		f = lerpf(1.0, 0.32, pow((s - sb) / (1.0 - sb), 0.85))
	return peak * f * (1.0 - 0.3 * smoothstep(0.95, 1.0, s)) * _k


func _sleeve_half(y: float, s: float) -> float:
	var sb := clampf((BOOM_H - TACK_Y) / (_head_y - TACK_Y), 0.05, 0.6)
	var bulge := exp(-pow((s - sb) / 0.22, 2.0))
	return mast_r(y) + lerpf(0.022, 0.014, s) + 0.026 * bulge


## Petite découpe en creux dans la bordure, aux 2/3 depuis le pied de mât (bas de voile seulement).
func _foot_notch(u: float) -> float:
	var deep := 0.17 if _rafale else (0.14 if _race else 0.09)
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


## Couleurs des lattes : voile course = fourreaux turquoise et 4 cames ; RafaleSail = lattes
## orange et 3 cames (sur les 3 lattes basses seulement).
func _color_battens() -> void:
	if _bc.is_empty():
		return
	var cam := Color(0.03, 0.03, 0.035)
	for b in BATTENS.size():
		for r in BATTEN_R:
			var col := RAFALE_ORANGE if _rafale else (RACE_TURQ if _race else accent)
			if r < 2:
				if _rafale and b >= 3:
					col = RAFALE_TEAL.darkened(0.3) if r == 0 else RAFALE_ORANGE
				else:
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


func _rebuild() -> void:
	var belly := _belly
	var head_s := 1.0
	# Contour : guindant (le long du fourreau), bordure, chute à rond, têtière.
	var tack := _luff_point(0.0, belly)
	var clew := _clew_point()
	var head_l := _luff_point(head_s, belly)
	var span := _head_y - BOOM_H
	# Voiles modernes (slalom / course) : têtière large coupée à plat, chute droite et
	# tendue (à peine un rond), bordure découpée qui plonge vers le pied de mât.
	# remi (11 déc.) : le haut paraissait coupé à plat -> têtière plus étroite et bombée
	var head_w := 0.4 if not _race else (0.48 if not _rafale else 0.58)
	# chute presque verticale : la têtière revient au-dessus du point d'écoute (voile large en haut)
	var head_r := Vector3(0.0, _head_y - 0.14 * _k, maxf(mast_z(_head_y) + head_w * _k, clew.z - 0.48 * _k))
	var l1 := clew.lerp(head_r, 0.33) + Vector3(0.0, 0.0, 0.045 * _k)
	var l2 := clew.lerp(head_r, 0.67) + Vector3(0.0, 0.0, 0.045 * _k)
	# bordure abaissée : elle plonge sous le point d'écoute puis file plus à plat vers le pied de mât
	var f1 := tack.lerp(clew, 0.33) + Vector3(0.0, -0.17 * _k, 0.0)
	var f2 := tack.lerp(clew, 0.7) + Vector3(0.0, -0.3 * _k, 0.0)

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
	var twist_max := (0.07 + 0.62 * _twist + lerpf(-0.05, 0.16, outhaul) + 0.1 * fl) * (0.75 if _rafale else 1.0)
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
	for c in COLS:
		var u: float = COL_U[c]
		_c_fu[c] = _foot(u, tack, clew)
		_c_tu[c] = head_l.lerp(head_r, u) + Vector3(0.0, sin(u * PI) * 0.07 * _k, 0.0)
		_c_prof[c] = pow(u, 0.5) * (1.0 - u) / 0.385 if _rafale else pow(u, 0.75) * (1.0 - u) / 0.3027
		_c_hf[c] = smoothstep(0.62, 0.96, u)
		_c_lk[c] = clampf((u - 0.8) / 0.2, 0.0, 1.0)
	for r in ROWS:
		var v := float(r) / (ROWS - 1)
		var rp := _bez3(clew, l1, l2, head_r, v)
		var lp := _luff_point(_luff_v(v, rp.y), belly)
		var ytop := lerpf(head_l.y, head_r.y, 0.5)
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
		for bv: float in BATTENS:
			if v <= bv:
				w_panel = sin(PI * (v - b_lo) / (bv - b_lo))
				if b_lo == 0.0:
					w_foot = 1.0 - v / bv
				break
			b_lo = bv
		if v > BATTENS[BATTENS.size() - 1]:
			w_panel = sin(PI * (v - b_lo) / (1.0 - b_lo)) * 0.6
		var block := a_block * sin(tt * 2.3 + v * 5.0)
		var ws := smoothstep(0.03, 0.08, v) * (1.0 - smoothstep(0.9, 0.97, v))
		var hv := smoothstep(0.52, 0.82, v)
		for c in COLS:
			var u: float = COL_U[c]
			# Carreau de Coons sur le contour.
			var fu := _c_fu[c]
			var tu := _c_tu[c]
			var p := fu * (1.0 - v) + tu * v + lp * (1.0 - u) + rp * u \
				- (tack * ((1.0 - u) * (1.0 - v)) + clew * (u * (1.0 - v)) + head_l * ((1.0 - u) * v) + head_r * (u * v))
			# retrait au point d'écoute : petit décrochement rentrant sous le bout du wishbone,
			# puis la bordure repart en diagonale vers le pied de mât
			# lattes droites : hors bordure et têtière, chaque rangée est une ligne droite
			# entre guindant et chute (vue de côté)
			if ws > 0.0:
				var pl := lp.lerp(rp, u)
				p.y = lerpf(p.y, pl.y, ws)
				p.z = lerpf(p.z, pl.z, ws)
			var prof := _c_prof[c]
			var dz := p.z - lp.z
			var x := belly * (depth * prof + dz * sb)
			x += lp.x * (1.0 - u)
			var zf := 0.0
			if fl > 0.0:
				var fm := 1.0
				if _rafale:
					fm = smoothstep(0.68, 0.9, v) * smoothstep(0.45, 0.85, u)
				x += block * u * fm
				var dist := u * chord
				x += a_panel * w_panel * sin(PI * u) * sin(dist * 9.0 - tt * 11.0 + v * 13.0) * fm
				var lk := _c_lk[c]
				var free := maxf(lk * lk, w_foot * w_foot * sin(PI * u))
				if _rafale:
					free = fm * 1.6
				# vibration du monofilm : ondes courtes et rapides qui courent vers la chute
				var slap := sin(tt * 12.0 + v * 23.0 - u * 9.0) + 0.45 * sin(tt * 18.0 + v * 37.0 - u * 14.0)
				x += a_leech * free * slap
				zf = -0.15 * a_leech * lk * absf(slap)
			# haut de chute au-dessus de la dernière latte : jamais tenu, il faseye toujours un
			# peu en mouvement (plus fort avec le vent apparent)
			# chute haute qui faseye : dès le tiers haut, surtout sur le bord de fuite
			var hf := hv * _c_hf[c]
			if hf > 0.0:
				# remi : faseyement petit et rapide (vibration de monofilm, pas une toile qui ondule)
				var ah := (0.005 + 0.011 * head_flick) * _k * (1.0 - smoothstep(0.95, 1.0, v))
				x += ah * hf * (sin(tt * 14.0 - u * 15.0 + v * 27.0) + 0.5 * sin(tt * 19.0 - u * 22.0 + v * 9.0))
				zf -= 0.2 * ah * hf * absf(sin(tt * 14.0 - u * 11.0))
			_sv[r * COLS + c] = Vector3(x, p.y, lp.z + dz * cb + zf)
	_accum_normals(_sv, _si, _sn)

	# Fourreau et lettrage : seulement quand le creux ou la voile changent
	var kv_key := [belly, _head_y, _k, _mast_base_y, _race, _rafale, area_m2]
	if kv_key != _kv_key:
		_kv_key = kv_key
		_build_sleeve(belly)
		_ln_key = []

	# Bouts de harnais : boucles pendantes (gravité dans le repère tournant).
	var down := Vector3.DOWN
	if is_inside_tree():
		down = (_turn.global_transform.basis.inverse() * Vector3.DOWN).normalized()
	# perfs : recalculés quand la gravité vue du gréement a tourné de plus de ~1,5°
	var ln_key := [_hooked, _side]
	if ln_key != _ln_key or down.dot(_ln_down) < 0.99966:
		_ln_key = ln_key
		_ln_down = down
		_build_lines(down)
	_upload(belly)


## Fourreau : section en goutte autour du mât, plus gonflée sous le vent (cambers), et lettrage.
func _build_sleeve(belly: float) -> void:
	var kr := ROWS + 2
	for r in kr:
		var y: float
		var scale := 1.0
		if r == 0:
			y = TACK_Y - 0.03
			scale = 0.55
		elif r == kr - 1:
			y = _head_y + 0.03
			scale = 0.12
		else:
			y = lerpf(TACK_Y, _head_y, float(r - 1) / (ROWS - 1))
		var s := clampf((y - TACK_Y) / (_head_y - TACK_Y), 0.0, 1.0)
		var h := _sleeve_half(y, s) * scale
		var c := _sleeve_chord(s) * scale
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
	_place_brand(belly)


## Bouts de harnais : boucles pendantes (down = gravité dans le repère tournant).
func _build_lines(down: Vector3) -> void:
	for li in 2:
		var sg := 1.0 if li == 0 else -1.0
		var a := boom_point(HARNESS_S0, sg)
		var b := boom_point(HARNESS_S1, sg)
		var hidden := _hooked and sg == _side
		# boucle en goutte : attaches proches en haut, s'élargit et s'arrondit largement en bas
		var tan := (b - a).normalized()
		var hw := a.distance_to(b) * 0.5
		var mid := (a + b) * 0.5
		var L := 0.34
		var W := 0.13
		var side := tan.cross(down).normalized()
		var pts := PackedVector3Array()
		for k in LINE_P:
			var t := TAU * float(k) / (LINE_P - 1)
			var lat := -W * sin(t) * sin(t * 0.5) - hw * cos(t * 0.5)
			var dep := L * (1.0 - cos(t)) * 0.5
			# brins un peu souples : légère courbure hors du plan
			pts.append(mid + tan * lat + down * dep + side * (0.012 * sin(t * 0.5)))
		var base_i := li * LINE_PER
		for k in LINE_P:
			var q := pts[k]
			if hidden:
				q = a
			var tk := (pts[mini(k + 1, LINE_P - 1)] - pts[maxi(k - 1, 0)]).normalized()
			var n1 := tk.cross(side).normalized()
			if n1.length_squared() < 0.5:
				n1 = tan
			var n2 := tk.cross(n1).normalized()
			var f := float(k) / (LINE_P - 1)
			var rr := 0.0 if hidden else (0.0175 if (f < 0.12 or f > 0.88) else 0.0135)
			for j in LINE_S:
				var ang := TAU * j / float(LINE_S)
				_lv[base_i + k * LINE_S + j] = q + (n1 * cos(ang) + n2 * sin(ang)) * rr
		# cordelette de réglage : part du haut de la gaine arrière, pend le long du brin, nœud au bout
		var c0 := pts[LINE_P - 3] + side * 0.02
		var cb := base_i + LINE_P * LINE_S
		for k in CORD_P:
			var f := float(k) / (CORD_P - 1)
			var q := c0 + down * (0.2 * f) + tan * (0.02 * f)
			if hidden:
				q = a
			var knot := k >= CORD_P - 2
			var rr := 0.0 if hidden else (0.0075 if knot else 0.003)
			for j in CORD_S:
				var ang := TAU * j / float(CORD_S)
				_lv[cb + k * CORD_S + j] = q + (tan * cos(ang) + side * sin(ang)) * rr
	_accum_normals(_lv, _li, _ln)


func _upload(belly: float) -> void:
	_mesh.clear_surfaces()
	_arr[Mesh.ARRAY_VERTEX] = _sv
	_arr[Mesh.ARRAY_NORMAL] = _sn
	_arr[Mesh.ARRAY_TEX_UV] = _suv
	_arr[Mesh.ARRAY_TEX_UV2] = _suv2
	_arr[Mesh.ARRAY_INDEX] = _si
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	_arr[Mesh.ARRAY_TEX_UV] = null
	_arr[Mesh.ARRAY_TEX_UV2] = null
	_arr[Mesh.ARRAY_VERTEX] = _kv
	_arr[Mesh.ARRAY_NORMAL] = _kn
	_arr[Mesh.ARRAY_INDEX] = _ki
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	_arr[Mesh.ARRAY_VERTEX] = _lv
	_arr[Mesh.ARRAY_NORMAL] = _ln
	_arr[Mesh.ARRAY_COLOR] = _lc
	_arr[Mesh.ARRAY_INDEX] = _li
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	_arr[Mesh.ARRAY_COLOR] = null
	if true:
		_build_battens(belly)
		_arr[Mesh.ARRAY_VERTEX] = _bv
		_arr[Mesh.ARRAY_NORMAL] = _bn
		_arr[Mesh.ARRAY_COLOR] = _bc
		_arr[Mesh.ARRAY_INDEX] = _bi
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
		_arr[Mesh.ARRAY_COLOR] = null
	# Libère les références pour que les tableaux restent modifiables sans copie.
	_arr[Mesh.ARRAY_VERTEX] = null
	_arr[Mesh.ARRAY_NORMAL] = null
	_arr[Mesh.ARRAY_INDEX] = null
	_mesh.surface_set_material(0, _mat_sail)
	_mesh.surface_set_material(1, _mat_sleeve)
	_mesh.surface_set_material(2, _mat_line)
	_mesh.surface_set_material(3, _mat_batten)


## Points de la voile en coordonnées globales : grille régulière du triangle
## amure / tête / point d'écoute (sert à savoir quelle part de la voile touche l'eau).
## Triangle de la voile en global : point d'amure, tête, point d'écoute.
## Texture de la toile en cours (reflet dans la mer).
func sail_texture() -> Texture2D:
	return _mat_sail.get_shader_parameter("albedo_tex") if _mat_sail else null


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
	var z := mast_z(BOOM_H) - 0.08 + _boom_len - _clew_gap + 0.06 - 0.04 * (1.0 - outhaul) * _k
	return Vector3(0.0, BOOM_H + 0.045, z)


## Lattes de la voile course : chaque latte suit la membrane à son iso-v, traverse le fourreau
## et finit en came sombre plaquée sous le vent du mât.
func _build_battens(belly: float) -> void:
	var nb := BATTENS.size()
	for b in nb:
		var bv: float = BATTENS[b]
		var rf := bv * (ROWS - 1)
		var r0 := mini(int(rf), ROWS - 2)
		var f := rf - r0
		var base := b * BATTEN_R * BATTEN_P
		var first := _sv[r0 * COLS].lerp(_sv[(r0 + 1) * COLS], f)
		var y := first.y
		var mz := mast_z(y)
		var mr := mast_r(y)
		var rr := 0.0105 if bv < 0.8 else 0.008
		var short := b >= SHORT_FROM
		var cs0 := _sv[r0 * COLS + SHORT_C].lerp(_sv[(r0 + 1) * COLS + SHORT_C], f)
		for r in BATTEN_R:
			if short and r < SHORT_C + 2:
				for j in BATTEN_P:
					_bv[base + r * BATTEN_P + j] = cs0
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
			var tan := pb - pa
			if tan.length_squared() < 1e-8:
				tan = Vector3(0.0, 0.0, 1.0)
			tan = tan.normalized()
			var n1 := tan.cross(Vector3.UP).normalized()
			var n2 := n1.cross(tan)
			for j in BATTEN_P:
				var ang := TAU * j / BATTEN_P + PI * 0.25
				_bv[base + r * BATTEN_P + j] = p + n1 * (cos(ang) * rad * 0.55) + n2 * (sin(ang) * rad)
	_accum_normals(_bv, _bi, _bn)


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
		lb.font_size = 64
		lb.pixel_size = 0.0026 * _k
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


## Paramètre du guindant pour la rangée v : au-dessus du wishbone, la rangée part du mât à
## peine plus bas que la chute (lattes presque horizontales, qui montent un peu vers la chute).
func _luff_v(v: float, leech_y: float) -> float:
	# les lattes du haut montent de plus en plus vers la chute (bout côté mât plus bas)
	var rise := 0.42 * _k * smoothstep(0.45, 0.9, v)
	var s_match := clampf((leech_y - 0.07 * _k - rise - TACK_Y) / (_head_y - TACK_Y), 0.0, 1.0)
	var w := smoothstep(0.0, 0.22, v) * (1.0 - smoothstep(0.9, 1.0, v))
	return lerpf(v, maxf(s_match, v), w)


## Bordure en ligne brisée (tracé de remi) : amure -> bas de l'encoche en diagonale droite,
## flanc d'encoche presque vertical (0,6 m), puis court palier le long du wishbone jusqu'au
## point d'écoute.
func _foot(u: float, tack: Vector3, clew: Vector3) -> Vector3:
	var p1 := clew + Vector3(0.0, -0.02 * _k, -0.1 * _boom_len)
	var p2 := p1 + Vector3(0.0, -0.62 * _k, -0.07 * _k)
	if u <= FOOT_U2:
		return tack.lerp(p2, u / FOOT_U2)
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

func _build_spars() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var carbon := Color(0.04, 0.04, 0.045, 0.0)   # alpha 0 : zone carbone tissé (shader)
	var grip := Color(0.13, 0.13, 0.14)
	var alu := Color(0.62, 0.64, 0.67)
	var plastic := Color(0.07, 0.07, 0.075)
	var ref_x := Vector3(1.0, 0.0, 0.0)
	var id := Transform3D.IDENTITY

	# Rallonge carbone avec collier et poulie de point d'amure.
	G.loft(st, [Vector4(EXT_Y0, 0.02, 0.02, 0.0), Vector4(_mast_base_y + 0.02, 0.0215, 0.0215, 0.0)],
			12, id, func(y: float, _a: float) -> Color: return alu if y > _mast_base_y - 0.06 else carbon,
			Callable(), true)
	# collier de pied de mât en carbone, chanfreiné, avec un jonc alu fin en haut
	G.loft(st, [Vector4(0.088, 0.0235, 0.0235, 0.0), Vector4(0.094, 0.029, 0.029, 0.0),
			Vector4(0.124, 0.029, 0.029, 0.0), Vector4(0.13, 0.0235, 0.0235, 0.0)], 24, id,
			func(y: float, _a: float) -> Color: return alu if y > 0.127 else carbon, Callable(), true)

	# Mât cintré.
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var n := 24
	for i in n + 1:
		var y := lerpf(_mast_base_y, _mast_top_y, float(i) / n)
		path.append(Vector3(0.0, y, mast_z(y)))
		var r := mast_r(y)
		radii.append(Vector2(r, r))
	G.sweep(st, path, radii, ref_x, 10, id, func(_i: int, _a: float) -> Color: return carbon, true)

	# Wishbone : deux bras carbone, grips, tête et arrière.
	var se := boom_end_s()
	var ze := mast_z(BOOM_H) - 0.08 + se * _boom_len
	for sg: float in [1.0, -1.0]:
		var ap := PackedVector3Array()
		var ar := PackedVector2Array()
		var m := 30
		for i in m + 1:
			var s := 0.035 + (se - 0.035) * float(i) / m
			ap.append(boom_point(s, sg))
			var g := s > 0.06 and s < 0.6
			var rr := 0.019 if g else 0.0145
			ar.append(Vector2(rr, rr))
		var colf := func(i: int, _a: float) -> Color:
			var s2 := 0.035 + (se - 0.035) * float(i) / m
			return grip if (s2 > 0.06 and s2 < 0.6) else carbon
		G.sweep(st, ap, ar, Vector3.UP, 8, id, colf, false)
	# sangles des bouts de harnais enroulées autour des bras
	for sg: float in [1.0, -1.0]:
		for hs: float in [HARNESS_S0, HARNESS_S1]:
			var c0 := boom_point(hs - 0.006, sg)
			var c1 := boom_point(hs + 0.006, sg)
			var ax := (c1 - c0).normalized()
			var bxx := ax.cross(Vector3.UP).normalized()
			var bx := Basis(bxx, ax, bxx.cross(ax))
			var xw := Transform3D(bx, (c0 + c1) * 0.5)
			G.loft(st, [Vector4(-0.022, 0.026, 0.026, 0.0), Vector4(0.022, 0.026, 0.026, 0.0)], 10, xw,
					func(y: float, _a: float) -> Color: return Color(0.86, 0.78, 0.1) if absf(y) < 0.009 else Color(0.05, 0.05, 0.055),
					Callable(), true)
	var z0 := mast_z(BOOM_H) - 0.08
	# tête : courbe lisse (Bézier) d'un bras à l'autre devant le mât, plus épaisse au milieu
	var hl := boom_point(0.05, -1.0)
	var hrr := boom_point(0.05, 1.0)
	var hc := Vector3(0.0, BOOM_H, z0 - 0.05)
	var hp := PackedVector3Array()
	var hr := PackedVector2Array()
	for i in 17:
		var t := float(i) / 16.0
		hp.append(hl.lerp(hc, t).lerp(hc.lerp(hrr, t), t))
		var m := sin(PI * t)
		hr.append(Vector2(lerpf(0.02, 0.03, m), lerpf(0.02, 0.034, m)))
	var shell := Color(0.8, 0.81, 0.82)
	G.sweep(st, hp, hr, Vector3.UP, 16, id, func(_i: int, _a: float) -> Color: return shell, true)
	# Tête moulée claire : col qui rejoint le mât, mâchoire noire articulée serrée par une vis.
	var zm := mast_z(BOOM_H)
	var rm := mast_r(BOOM_H)
	var neck := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, BOOM_H + 0.004, 0.0))
	G.loft(st, [Vector4(z0 - 0.02, 0.03, 0.036, 0.0), Vector4(z0 + 0.02, 0.028, 0.034, 0.0),
			Vector4(zm - rm - 0.004, 0.022, 0.03, 0.0), Vector4(zm, 0.021, 0.029, 0.0)], 20, neck,
			func(_y: float, _a: float) -> Color: return shell, Callable(), true)
	var rc := rm + 0.011
	var jaw := Color(0.05, 0.05, 0.055)
	G.loft(st, [Vector4(BOOM_H - 0.03, rc, rc, zm), Vector4(BOOM_H + 0.035, rc, rc, zm),
			Vector4(BOOM_H + 0.042, rc - 0.004, rc - 0.004, zm)], 20, id,
			func(_y: float, a: float) -> Color: return jaw if sin(a) > -0.05 else shell,
			func(_y: float, a: float) -> float: return 1.0 + 0.09 * smoothstep(-0.05, 0.5, sin(a)), true)
	# levier de la mâchoire, couché à l'arrière du mât
	G.loft(st, [Vector4(-0.035, 0.012, 0.007, 0.0), Vector4(0.035, 0.012, 0.007, 0.0)], 8,
			Transform3D(Basis(), Vector3(0.0, BOOM_H + 0.003, zm + rc + 0.006)),
			func(_y: float, _a: float) -> Color: return jaw, Callable(), true)
	# vis de serrage inox sur le flanc
	for sgx: float in [1.0, -1.0]:
		var bx := Basis(Vector3.FORWARD, -PI * 0.5 * sgx)
		G.loft(st, [Vector4(0.0, 0.006, 0.006, 0.0), Vector4(0.004, 0.006, 0.006, 0.0),
				Vector4(0.005, 0.0035, 0.0035, 0.0)], 10,
				Transform3D(bx, Vector3(sgx * (rc - 0.002), BOOM_H + 0.004, zm + 0.006)),
				func(_y: float, _a: float) -> Color: return alu, Callable(), true)
	# bout d'étarquage/hale-bas qui sort sous la tête
	var dp := PackedVector3Array([Vector3(0.0, BOOM_H - 0.02, z0 + 0.0), Vector3(0.006, BOOM_H - 0.07, z0 - 0.01),
			Vector3(0.0, BOOM_H - 0.16, z0 + 0.01)])
	G.sweep(st, dp, PackedVector2Array([Vector2(0.004, 0.004), Vector2(0.004, 0.004), Vector2(0.004, 0.004)]),
			Vector3.RIGHT, 6, id, func(_i: int, _a: float) -> Color: return Color(0.07, 0.07, 0.08), true)
	var tp := PackedVector3Array([boom_point(se - 0.03, -1.0), Vector3(-0.02, BOOM_H + 0.035, ze + 0.015),
			Vector3(0.02, BOOM_H + 0.035, ze + 0.015), boom_point(se - 0.03, 1.0)])
	var tr := PackedVector2Array([Vector2(0.016, 0.016), Vector2(0.02, 0.02), Vector2(0.02, 0.02),
			Vector2(0.016, 0.016)])
	G.sweep(st, tp, tr, Vector3.UP, 8, id, func(_i: int, _a: float) -> Color: return alu, true)

	if _race:
		# Palan d'étarqueur visible : deux brins entre point d'écoute et poulie arrière,
		# puis le bout revient le long du bras tribord jusqu'au taquet.
		var rope := Color(0.82, 0.92, 0.92)
		var cl := _clew_attach()
		var tail := Vector3(0.0, BOOM_H + 0.035, ze + 0.01)
		var rcol := func(_i: int, _a: float) -> Color: return rope
		for dy: float in [-0.012, 0.012]:
			var rp := PackedVector3Array([cl + Vector3(0.0, dy, 0.0), tail + Vector3(0.0, dy * 0.5, -0.01)])
			G.sweep(st, rp, PackedVector2Array([Vector2(0.0035, 0.0035), Vector2(0.0035, 0.0035)]),
					Vector3.UP, 5, id, rcol, false)
		var up := Vector3(0.0, 0.024, 0.0)
		var back := PackedVector3Array([tail + Vector3(0.012, 0.0, 0.0), boom_point(se - 0.05, 1.0) + up,
				boom_point(se - 0.15, 1.0) + up, boom_point(0.72, 1.0) + up])
		var br := PackedVector2Array()
		for _i in back.size():
			br.append(Vector2(0.0035, 0.0035))
		G.sweep(st, back, br, Vector3.UP, 5, id, rcol, true)
		# Poulie et anneau de point d'écoute, taquet.
		G.loft(st, [Vector4(-0.012, 0.016, 0.016, 0.0), Vector4(0.012, 0.016, 0.016, 0.0)], 8,
				Transform3D(Basis(Vector3.RIGHT, PI * 0.5), cl), func(_y: float, _a: float) -> Color: return plastic,
				Callable(), true)
		G.loft(st, [Vector4(-0.015, 0.012, 0.022, 0.0), Vector4(0.015, 0.012, 0.022, 0.0)], 8,
				Transform3D(Basis(Vector3.FORWARD, PI * 0.5), boom_point(0.72, 1.0) + up * 0.6),
				func(_y: float, _a: float) -> Color: return plastic, Callable(), true)

	st.generate_normals()
	st.index()
	# carbone tissé verni sur mât, rallonge et bras de wishbone ; le reste garde sa couleur
	st.set_material(G.carbon_material(6.8, false))
	return st.commit()


func _make_materials() -> void:
	# toile : shader dédié (shaders/sail.gdshader) pour le contre-jour : soleil diffusé à
	# travers le monofilm (plus de disque cramé), translucidité douce du tissu, même
	# réfraction légère qu'avant (une seule copie d'écran, coût faible)
	_mat_sail = ShaderMaterial.new()
	_mat_sail.shader = SH_SAIL
	_mat_sail.set_shader_parameter("albedo_tex", _slalom_tex_cached(accent))
	# trame fine du monofilm / dacron (UV2 en ~20 cm)
	_mat_sail.set_shader_parameter("weave_n", G.micro_normal("weave", 1.2))

	_mat_sleeve = StandardMaterial3D.new()
	_mat_sleeve.albedo_color = Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 0.92)
	_mat_sleeve.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_sleeve.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_sleeve.backlight_enabled = true
	_mat_sleeve.backlight = Color(0.5, 0.45, 0.4)
	_mat_sleeve.roughness = 0.45
	G.add_micro_tri(_mat_sleeve, "weave", 1.6, 14.0, 0.15)

	_mat_line = StandardMaterial3D.new()
	_mat_line.albedo_color = Color(1, 1, 1)
	_mat_line.vertex_color_use_as_albedo = true
	_mat_line.roughness = 0.8
	_mat_line.cull_mode = BaseMaterial3D.CULL_DISABLED
	G.add_micro_tri(_mat_line, "weave", 2.5, 60.0, 0.1)

	_mat_batten = StandardMaterial3D.new()
	_mat_batten.vertex_color_use_as_albedo = true
	_mat_batten.roughness = 0.45
	_mat_batten.metallic_specular = 0.5
	G.add_micro_tri(_mat_batten, "weave", 1.4, 20.0, 0.12)


## Détails communs à toutes les voiles (u = 0 guindant, 1 chute ; v = 0 bordure, 1 têtière) :
## fourreaux des grandes lattes, lattes intermédiaires courtes côté chute, ruban de chute,
## renforts d'écoute, d'amure et de têtière, coutures fines.
const BRAND := "SHOTSAIL"


static func _brand_text(a: float, b: float) -> bool:
	return G.block_text(BRAND, a, b)


## Logo géométrique inventé : deux chevrons emboîtés qui pointent vers le guindant (vent),
## barrés d'une lame en biais.
static func _brand_logo(a: float, b: float) -> bool:
	if a < 0.0 or a > 1.0 or b < 0.0 or b > 1.0:
		return false
	var y := absf(b - 0.5) * 2.0
	var x := 1.0 - a
	var ch1 := x > y * 0.55 and x < y * 0.55 + 0.26
	var ch2 := x > y * 0.55 + 0.42 and x < y * 0.55 + 0.62 and y < 0.8
	var blade := absf((b - 0.5) - (x - 0.5) * 0.9) < 0.05 and x > 0.15 and x < 0.95
	return (ch1 or ch2) and not blade


## Marquage : SHOTSAIL en bas de voile (dans le monofilm), logo dans le panneau haut.
## u croît du guindant vers la chute : on écrit à rebours pour que le mot se lise côté vue.
static var size_text := "7.8"   # taille écrite en petit au point d'écoute (texture)

static func _brand(c: Color, u: float, v: float, ink: Color, logo: Color) -> Color:
	# la taille (size_text) est tamponnée après coup par _cached_tex
	if v > 0.115 and v < 0.17 and u > 0.18 and u < 0.78:
		if _brand_text(1.0 - (u - 0.18) / 0.6, (v - 0.115) / 0.055):
			return ink
	if v > 0.6 and v < 0.76 and u > 0.16 and u < 0.66:
		if _brand_logo(1.0 - (u - 0.16) / 0.5, (v - 0.6) / 0.16):
			return logo
	return c


static func _sail_details(c: Color, u: float, v: float, batten: Color, trim: Color) -> Color:
	# coutures horizontales fines entre panneaux (légèrement plus opaques)
	if fposmod(v * 22.0 - u * 1.2, 1.0) < 0.018 and c.a > 0.2:
		c = Color(c.r * 0.88, c.g * 0.88, c.b * 0.88, maxf(c.a, 0.6))
	# lignes transverses : coutures et renforts verticaux qui croisent les lattes
	for tu: float in [0.3, 0.52, 0.72]:
		if absf(u - tu - 0.04 * v) < 0.0045 and v > 0.04 and v < 0.93:
			c = Color(c.r * 0.72, c.g * 0.74, c.b * 0.76, maxf(c.a, 0.75))
	# grandes lattes : fourreau sur toute la corde
	for bi in BATTENS.size():
		var b: float = BATTENS[bi]
		var d := absf(v - b)
		if bi >= SHORT_FROM and u < float(COL_U[SHORT_C]) - 0.02:
			continue
		if d < 0.0095 and u < 1.0:
			c = batten if d < 0.0075 else batten.darkened(0.3)
		elif d < 0.012 and u < 0.988:
			c = Color(c.r * 0.7, c.g * 0.7, c.b * 0.7, maxf(c.a, 0.85))
	# tendeurs de lattes qui dépassent à la chute
	for b: float in BATTENS:
		if absf(v - b) < 0.006 and u > 0.975:
			c = Color(0.05, 0.05, 0.06, 1.0)
	# ruban de chute et de bordure
	if u > 0.986 or v < 0.008:
		c = trim
	# renforts : point d'écoute, amure, têtière (dacron superposé)
	var clew_d := Vector2(1.0 - u, v * 0.5).length()
	if clew_d < 0.11:
		c = c.lerp(trim, 0.7 if clew_d < 0.07 else 0.35)
	if u < 0.07 and v < 0.06:
		c = c.lerp(trim, 0.8)
	if v > 0.975:
		c = trim
	return c


## Voile slalom (esprit des voiles freerace/slalom actuelles) : haut et chute en panneaux
## bleu-vert soutenus, grand panneau blanc au milieu, fenêtre de monofilm clair en bas,
## panneau de bordure foncé, fourreau et lattes à la couleur d'accent.
## Voile slalom : texture peinte fournie par remi (assets/textures/custom/voile_slalom.png,
## même mise en page UV que la texture générée, transparence reprise de celle-ci).
## Elle porte « 7.8 » : pour une autre taille on garde la texture générée.
static func _slalom_texture(acc: Color) -> Texture2D:
	var path := "res://assets/textures/custom/voile_slalom.png"
	if size_text == "7.8":
		var t: Texture2D = null
		if ResourceLoader.exists(path):
			t = load(path)
		if t == null:
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				t = ImageTexture.create_from_image(img)
		if t != null:
			return t
	return _cached_tex("slalom", acc)


static func _sail_image(acc: Color) -> Image:
	var w := 512
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var teal := Color(0.03, 0.3, 0.33, 0.92)
	var teal_dk := Color(0.02, 0.18, 0.21, 0.94)
	var white := Color(0.95, 0.97, 0.98, 0.28)
	var clear := Color(0.92, 0.95, 0.97, 0.06)
	var trim := Color(0.06, 0.08, 0.09, 0.96)
	var bat := Color(acc.r, acc.g, acc.b, 0.97)
	for y in h:
		var v := 1.0 - (float(y) + 0.5) / h
		for x in w:
			var u := (float(x) + 0.5) / w
			var c := teal
			# grand monofilm blanc translucide dans le bas, limite haute en biais (monte vers
			# le guindant), dégradé pointillé vers la couleur du haut
			var hi := 0.5 - 0.1 * u
			var lo := 0.1 - 0.04 * u
			if v > lo and v < hi:
				c = white
				# coutures verticales du monofilm
				if fposmod(u * 5.0, 1.0) < 0.025:
					c = Color(0.55, 0.62, 0.64, 0.5)
				var fade := smoothstep(hi - 0.08, hi, v)
				var dot := fposmod(u * 90.0, 1.0) < 0.5 and fposmod(v * 180.0, 1.0) < 0.5
				if fade > 0.0 and (dot or fade > 0.8):
					c = c.lerp(teal, fade)
			# fin liseré clair courbe dans le panneau du haut
			if absf(u - (0.12 + 0.25 * (v - 0.55))) < 0.006 and v > 0.58 and v < 0.95:
				c = Color(0.9, 0.95, 0.96, 0.9)
			if v > 0.8:
				c = c.lerp(teal_dk, clampf((v - 0.8) / 0.12, 0.0, 1.0))
			if v < 0.07 - 0.03 * u:
				c = teal_dk
			c = _fps_window(c, u, v)
			img.set_pixel(x, y, _brand(_sail_details(c, u, v, bat, trim), u, v, Color(0.03, 0.2, 0.23, 0.95), Color(1, 1, 1, 0.97)))
	return img


## Voile course (esprit des voiles de course à cambers) : haut bleu violet qui vire au
## rouge, motif d'anneaux concentriques, grand panneau blanc en bas, panneaux rouges en
## bordure, liserés turquoise.
static func _race_image() -> Image:
	var w := 512
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var violet := Color(0.24, 0.12, 0.62, 0.9)
	var red := Color(0.86, 0.16, 0.16, 0.88)
	var white := Color(0.96, 0.96, 0.97, 0.38)
	var navy := Color(0.06, 0.08, 0.32, 0.96)
	var turq := Color(RACE_TURQ.r, RACE_TURQ.g, RACE_TURQ.b, 0.95)
	var clear := Color(0.92, 0.95, 0.97, 0.12)
	for y in h:
		var v := 1.0 - (float(y) + 0.5) / h
		for x in w:
			var u := (float(x) + 0.5) / w
			var c := violet.lerp(red, smoothstep(0.75, 0.38, v))
			# anneaux concentriques autour d'un point au milieu de la voile
			var rr := Vector2((u - 0.35) * 1.0, (v - 0.42) * 1.9).length()
			if rr < 0.55 and v > 0.32 and fposmod(rr * 38.0, 1.0) < 0.22:
				c = Color(c.r * 0.82, c.g * 0.78, c.b * 0.85, c.a)
			# grand panneau blanc dans le bas
			if v < 0.33 - 0.04 * u and v > 0.12:
				c = white
				if u > 0.55:
					c = white.lerp(clear, smoothstep(0.55, 0.9, u) * 0.8)
			# panneaux rouges en bordure (coupe en biais) et liseré turquoise
			if v < 0.12 - 0.06 * u:
				c = red
			if absf(v - (0.12 - 0.06 * u)) < 0.005:
				c = turq
			# bande turquoise le long du guindant (derrière le fourreau)
			if u < 0.035:
				c = turq
			c = _fps_window(c, u, v)
			img.set_pixel(x, y, _brand(_sail_details(c, u, v, navy, navy), u, v, navy, Color(1, 1, 1, 0.97)))
	return img


## Texture RafaleSail (d'après la photo, sans logo) : panneaux bleu-vert foncé en haut et en
## bas, grand panneau central blanc qui fond vers le bleu-vert côté chute, fin liseré blanc
## courbe, coutures de panneaux, ruban de chute sombre.
static func _rafale_image() -> Image:
	var w := 512
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var teal := Color(RAFALE_TEAL.r, RAFALE_TEAL.g, RAFALE_TEAL.b, 0.9)
	var teal_dk := Color(0.01, 0.1, 0.12, 0.93)
	var white := Color(0.96, 0.97, 0.97, 0.42)
	var dark := Color(0.04, 0.05, 0.06, 0.95)
	var orange := Color(RAFALE_ORANGE.r, RAFALE_ORANGE.g, RAFALE_ORANGE.b, 0.92)
	for y in h:
		var v := 1.0 - (float(y) + 0.5) / h
		for x in w:
			var u := (float(x) + 0.5) / w
			var c := teal
			# Panneau central blanc, bords courbes, qui vire au bleu-vert vers la chute.
			var lo := 0.3 + 0.12 * u + 0.05 * sin(PI * u)
			var hi := 0.68 - 0.1 * u + 0.04 * sin(PI * u)
			if v > lo and v < hi:
				c = white.lerp(teal, smoothstep(0.55, 0.98, u) * 0.85)
			# Liseré blanc fin et courbe sous le panneau du haut.
			var arc := hi + 0.035 + 0.03 * sin(PI * u * 0.9)
			if absf(v - arc) < 0.006 and u < 0.9:
				c = white
			# Haut plus sombre.
			if v > 0.82:
				c = c.lerp(teal_dk, clampf((v - 0.82) / 0.1, 0.0, 1.0))
			# Coutures entre panneaux.
			if fposmod(v * 12.0 - u * 0.8, 1.0) < 0.025 and c.a > 0.5:
				c = Color(c.r * 0.82, c.g * 0.82, c.b * 0.82, c.a)
			if u > 0.88 and v < 0.03 + 0.4 * (u - 0.88):
				c = orange
			c = _fps_window(c, u, v)
			img.set_pixel(x, y, _brand(_sail_details(c, u, v, orange, dark), u, v, dark, Color(1, 1, 1, 0.97)))
	return img


## 0 hors fenêtre, 1 dedans, 2 sur le ruban de bord. Bords inclinés comme les coupes de panneaux.
## Fenêtre de monofilm clair près du mât, à hauteur des yeux (sous et au niveau du
## wishbone) : on voit à travers en vue FPS (flou et déformation via la réfraction).
static func _fps_window(c: Color, u: float, v: float) -> Color:
	var k := _window(u, v, 0.06, 0.36, 0.035, 0.105)
	if k == 1:
		return Color(0.9, 0.94, 0.96, 0.04)
	if k == 2:
		return Color(0.12, 0.14, 0.15, 0.95)
	return c


static func _window(u: float, v: float, u0: float, u1: float, v0: float, v1: float) -> int:
	var lo := v0 + 0.04 * (u - u0)
	var hi := v1 + 0.03 * (u - u0)
	var b := 0.007
	if u < u0 - b or u > u1 + b or v < lo - b or v > hi + b:
		return 0
	if u < u0 or u > u1 or v < lo or v > hi:
		return 2
	return 1


## Cache des textures de voile : l'image de base (sans la taille) est peinte une fois par
## modèle et couleur, puis la taille est tamponnée dans un petit rectangle. Changer de taille
## ou de modèle dans l'écran Matériel devient instantané (avant : ~1 s de peinture par clic).
static var _base_imgs := {}
static var _tex_cache := {}

static func _base_image(kind: String, acc: Color) -> Image:
	var bkey := kind + "|" + acc.to_html()
	var img: Image = _base_imgs.get(bkey)
	if img != null:
		return img
	if kind == "race":
		img = _race_image()
	elif kind == "rafale":
		img = _rafale_image()
	else:
		img = _sail_image(acc)
	_base_imgs[bkey] = img
	return img

static func _cached_tex(kind: String, acc: Color) -> Texture2D:
	var key := "%s|%s|%s" % [kind, acc.to_html(), size_text]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var img := _base_image(kind, acc).duplicate() as Image
	# tampon de la taille au point d'écoute (même zone que _brand)
	var w := img.get_width()
	var h := img.get_height()
	for y in range(int(h * (1.0 - 0.052)) - 1, int(h * (1.0 - 0.03)) + 1):
		var v := 1.0 - (float(y) + 0.5) / h
		if v <= 0.03 or v >= 0.052:
			continue
		for x in range(int(w * 0.7) - 1, int(w * 0.8) + 1):
			var u := (float(x) + 0.5) / w
			if u <= 0.7 or u >= 0.8:
				continue
			if G.block_text(size_text, 1.0 - (u - 0.7) / 0.1, (v - 0.03) / 0.022):
				img.set_pixel(x, y, Color(1, 1, 1, 0.98))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex_cache[key] = t
	return t

static func _slalom_tex_cached(acc: Color) -> Texture2D:
	var key := "custom|" + size_text
	if size_text == "7.8" and _tex_cache.has(key):
		return _tex_cache[key]
	var t := _slalom_texture(acc)
	if size_text == "7.8":
		_tex_cache[key] = t
	return t

## Peint les images de base des trois modèles (pendant l'écran de chargement).
static var _prewarmed := false
static func prewarm(acc: Color) -> void:
	if _prewarmed:
		return
	_prewarmed = true
	for kind in ["slalom", "race", "rafale"]:
		_base_image(kind, acc)
