class_name SailRig
extends Node3D
## Gréement de slalom 7,8 m² (esprit Warp : guindant 488 cm, wishbone 216 cm, 7 lattes,
## 4 cambers, mât 460 cm + rallonge). Origine = pied de mât, +Y le long du mât,
## corde vers +Z quand l'angle d'écoute vaut 0. `main` règle le transform (quête, inclinaison).
## La voile (13 × 29 sommets), le fourreau et les bouts de harnais sont reconstruits à chaque
## appel de `set_state` dans des tableaux réutilisés.

const G := preload("res://scripts/player/gear.gd")

const EXT_Y0 := 0.03          # bas de la rallonge (au-dessus du cardan)
const TACK_Y := 0.10          # point d'amure : la voile descend jusqu'au pont
const BOOM_H := 1.40          # hauteur du wishbone sur le mât (identique pour toutes les tailles)
## Référence Warp 7,8 m² ; les autres tailles suivent la racine de la surface.
const REF_AREA := 7.8
const REF_LUFF := 4.88
const REF_BOOM := 2.16
const REF_MAST := 4.60
const COLS := 13
const ROWS := 29
const BATTENS := [0.075, 0.2, 0.33, 0.47, 0.61, 0.75, 0.88]
const HAND_S_FRONT := 0.14    # position des mains le long du wishbone (0 = tête, 1 = arrière)
const HAND_S_BACK := 0.42
const HARNESS_S0 := 0.25      # attaches du bout de harnais
const HARNESS_S1 := 0.34
const SLEEVE_P := 8           # points par section du fourreau
const LINE_P := 9             # points par bout de harnais
const BATTEN_P := 4           # points par section de latte (voile course)
const BATTEN_R := COLS + 2    # sections par latte : came, fourreau, puis une par colonne
## Modèles : "slalom" (voile de base) et "race" (« Voile course » : haute et étroite,
## têtière coupée en biais, 7 lattes à fourreaux turquoise et cames visibles, plus raide).
const SAIL_MODELS := ["slalom", "race"]
const RACE_TURQ := Color(0.25, 0.82, 0.8)

var accent := Color(0.93, 0.3, 0.08)
var area_m2 := REF_AREA
var outhaul := 0.5            # 0 bordure molle (creux, chute fermée) .. 1 dure (plate, chute ouverte)
var model := "slalom"
var _race := false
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
var _mat_sail: StandardMaterial3D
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
var _bv := PackedVector3Array()
var _bn := PackedVector3Array()
var _bc := PackedColorArray()
var _bi := PackedInt32Array()
var _mat_batten: StandardMaterial3D
var _arr := []
var _hands := {"front": Vector3.ZERO, "back": Vector3.ZERO}
var _harness := [Vector3.ZERO, Vector3.ZERO]


func _init() -> void:
	name = "SailRig"
	_turn = Node3D.new()
	_turn.name = "Turn"
	add_child(_turn)
	_spars = MeshInstance3D.new()
	_spars.name = "Spars"
	_spars.mesh = _build_spars()
	_turn.add_child(_spars)
	_mesh = ArrayMesh.new()
	_sail_mi = MeshInstance3D.new()
	_sail_mi.name = "Sail"
	_sail_mi.mesh = _mesh
	_turn.add_child(_sail_mi)
	_make_materials()
	_alloc_buffers()
	_rebuild()


## Taille de voile (5,8 à 8,4 m²), tension de bordure (0 molle .. 1 dure) et modèle.
## Guindant, wishbone et mât suivent l'échelle Warp (488 / 216 / 460 cm pour 7,8 m²) ;
## la voile course a un guindant 4 % plus long et un point d'écoute 15 cm avant le bout du wish.
func configure(area: float, outhaul_tension: float, sail_model: String = "slalom") -> void:
	area_m2 = clampf(area, 3.0, 12.0)
	outhaul = clampf(outhaul_tension, 0.0, 1.0)
	var was_race := _race
	model = "race" if sail_model == "race" else "slalom"
	_race = model == "race"
	_clew_gap = 0.15 if _race else 0.05
	_k = sqrt(area_m2 / REF_AREA)
	_head_y = TACK_Y + REF_LUFF * _k * (1.04 if _race else 1.0)
	_mast_top_y = _head_y
	_mast_base_y = _head_y - REF_MAST * _k
	_boom_len = REF_BOOM * _k
	_spars.mesh = _build_spars()
	if was_race != _race:
		set_accent(accent)
	_rebuild()


## Fiche du modèle, pour l'interface et la physique (multiplicateurs autour de 1).
## power_mult : puissance à surface égale ; flutter_mult : faseyement ; top_speed_mult : vitesse de pointe.
static func sail_specs(sail_model: String) -> Dictionary:
	if sail_model == "race":
		return {"model": "race", "name": "Voile course", "pro": true, "battens": 7, "cams": 4,
				"power_mult": 1.06, "top_speed_mult": 1.03, "flutter_mult": 0.5}
	return {"model": "slalom", "name": "Voile slalom", "pro": false, "battens": 7, "cams": 4,
			"power_mult": 1.0, "top_speed_mult": 1.0, "flutter_mult": 1.0}


## Change la couleur d'accent de la voile (régénère la texture). La voile course garde ses couleurs.
func set_accent(c: Color) -> void:
	accent = c
	if _race:
		_mat_sail.albedo_texture = _race_texture()
		_mat_sleeve.albedo_color = Color(0.2, 0.025, 0.04, 0.8)
	else:
		_mat_sail.albedo_texture = _sail_texture(accent)
		_mat_sleeve.albedo_color = Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 0.92)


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
		_rot = lerpf(_rot, target, 1.0 - exp(-dt * 14.0))
		_belly = move_toward(_belly, -_side, dt * 2.5)
		_clock += dt
	_turn.transform = Transform3D(Basis(Vector3.UP, _rot), Vector3.ZERO)
	_camber = clampf(camber, 0.0, 1.0)
	_twist = clampf(twist, 0.0, 1.0)
	_flutter = clampf(flutter, 0.0, 1.0)
	_rebuild()


## Poignées du bras au vent du wishbone, en coordonnées globales.
func hand_targets(side: float) -> Dictionary:
	var sg := 1.0 if side >= 0.0 else -1.0
	_hands["front"] = _to_global_turn(boom_point(HAND_S_FRONT, sg))
	_hands["back"] = _to_global_turn(boom_point(HAND_S_BACK, sg))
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

## Cintre du mât : le haut part vers l'arrière (~22 cm en tête).
func mast_z(y: float) -> float:
	var s := clampf(y / _mast_top_y, 0.0, 1.0)
	return 0.22 * s * s


func mast_r(y: float) -> float:
	if y < _mast_base_y:
		return 0.0215
	var s := clampf((y - _mast_base_y) / (_mast_top_y - _mast_base_y), 0.0, 1.0)
	return lerpf(0.0245, 0.0145, pow(s, 1.3))


## Point du bras de wishbone (sg = +1 bras +X, -1 bras -X), s de 0 (tête) à 1 (arrière).
func boom_point(s: float, sg: float) -> Vector3:
	var z0 := mast_z(BOOM_H) - 0.08
	var hw := 0.045 + 0.285 * sin(PI * pow(clampf(s, 0.0, 1.0), 0.85))
	return Vector3(sg * hw, BOOM_H + 0.08 * s, z0 + s * _boom_len)


## Corde du fourreau (large à 4 cambers sur la voile course).
func _sleeve_chord(s: float) -> float:
	if _race:
		return lerpf(0.235, 0.065, s)
	return lerpf(0.17, 0.05, s)


func _sleeve_half(y: float, s: float) -> float:
	return mast_r(y) + lerpf(0.02, 0.01, s)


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
	for r in ROWS:
		for c in COLS:
			_suv[r * COLS + c] = Vector2(float(c) / (COLS - 1), 1.0 - float(r) / (ROWS - 1))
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
	_lv.resize(2 * LINE_P * 3)
	_ln.resize(2 * LINE_P * 3)
	_tube_indices(_li, LINE_P, 3, 0)
	_tube_indices(_li, LINE_P, 3, LINE_P * 3)
	# Lattes de la voile course : 7 tubes, couleurs fixes (came sombre, fourreau turquoise,
	# embout de chute sombre).
	var nb := BATTENS.size()
	_bv.resize(nb * BATTEN_R * BATTEN_P)
	_bn.resize(_bv.size())
	_bc.resize(_bv.size())
	var cam := Color(0.03, 0.03, 0.035)
	for b in nb:
		_tube_indices(_bi, BATTEN_R, BATTEN_P, b * BATTEN_R * BATTEN_P)
		for r in BATTEN_R:
			var col := RACE_TURQ
			if r < 2:
				col = cam
			elif r == BATTEN_R - 1:
				col = Color(0.08, 0.08, 0.09)
			for j in BATTEN_P:
				_bc[(b * BATTEN_R + r) * BATTEN_P + j] = col
	_arr.resize(Mesh.ARRAY_MAX)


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
	var head_r := Vector3(0.0, _head_y - 0.12 * _k, mast_z(_head_y) + 0.17 * _k)
	var f1 := Vector3(0.0, -0.05, tack.z + 0.6 * _k)
	var f2 := Vector3(0.0, 0.25, clew.z - 0.6 * _k)
	var l1 := Vector3(0.0, BOOM_H + 0.28 * span, clew.z - 0.03 * _k)
	var l2 := Vector3(0.0, BOOM_H + 0.70 * span, mast_z(BOOM_H + 0.7 * span) + 1.0 * _k)
	if _race:
		# Têtière coupée en biais, chute très arrondie (rond fort), bordure au ras du pont.
		head_r = Vector3(0.0, _head_y - 0.42 * _k, mast_z(_head_y) + 0.36 * _k)
		f1 = Vector3(0.0, -0.07, tack.z + 0.6 * _k)
		f2 = Vector3(0.0, 0.1, clew.z - 0.55 * _k)
		l1 = Vector3(0.0, BOOM_H + 0.3 * span, clew.z + 0.06 * _k)
		l2 = Vector3(0.0, BOOM_H + 0.72 * span, mast_z(BOOM_H + 0.72 * span) + 1.2 * _k)

	# Bordure molle : creux profond et chute qui ferme ; dure : voile plate, chute qui ouvre.
	# Faseyement : les lattes tiennent le profil (chaque latte reste une courbe rigide qui ne
	# bouge qu'en bloc), les panneaux entre lattes frémissent de quelques centimètres à 8-14 Hz,
	# seules la chute et la bordure claquent vraiment. Le creux se perd en partie.
	var fl := _flutter * (0.5 if _race else 1.0)
	var depth_frac := (0.035 + 0.1 * _camber) * lerpf(1.3, 0.72, outhaul) * (1.0 - 0.45 * fl)
	var twist_max := 0.04 + 0.42 * _twist + lerpf(-0.05, 0.12, outhaul) + 0.1 * fl
	var tt := _clock * TAU
	var a_block := 0.025 * fl * _k     # déplacement d'ensemble d'une latte
	var a_panel := 0.035 * fl          # frémissement entre lattes
	var a_leech := 0.07 * fl * _k      # claquement de chute et de bordure

	for r in ROWS:
		var v := float(r) / (ROWS - 1)
		var lp := _luff_point(v, belly)
		var rp := _bez3(clew, l1, l2, head_r, v)
		var ytop := lerpf(head_l.y, head_r.y, 0.5)
		var row_y := (lp.y + rp.y) * 0.5
		var hb := clampf((row_y - BOOM_H) / (ytop - BOOM_H), 0.0, 1.0)
		var beta := twist_max * pow(hb, 1.3) + 0.02 * _twist
		var sb := sin(beta)
		var cb := cos(beta)
		var chord := lp.distance_to(rp)
		var env := (0.6 + 0.4 * sin(PI * clampf(v * 1.05, 0.0, 1.0))) * (1.0 - 0.55 * v * v * v)
		var depth := chord * depth_frac * env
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
		for c in COLS:
			var u := float(c) / (COLS - 1)
			# Carreau de Coons sur le contour.
			var fu := _bez3(tack, f1, f2, clew, u)
			var tu := head_l.lerp(head_r, u)
			var p := fu * (1.0 - v) + tu * v + lp * (1.0 - u) + rp * u \
				- (tack * ((1.0 - u) * (1.0 - v)) + clew * (u * (1.0 - v)) + head_l * ((1.0 - u) * v) + head_r * (u * v))
			var prof := pow(u, 0.75) * (1.0 - u) / 0.3027
			var dz := p.z - lp.z
			var x := belly * (depth * prof + dz * sb)
			x += lp.x * (1.0 - u)
			var zf := 0.0
			if fl > 0.0:
				x += block * u
				var dist := u * chord
				x += a_panel * w_panel * sin(PI * u) * sin(dist * 9.0 - tt * 11.0 + v * 13.0)
				var lk := clampf((u - 0.8) / 0.2, 0.0, 1.0)
				var free := maxf(lk * lk, w_foot * w_foot * sin(PI * u))
				var slap := sin(tt * 9.0 + v * 17.0 + u * 4.0) + 0.4 * sin(tt * 13.5 + v * 29.0)
				x += a_leech * free * slap
				zf = -0.15 * a_leech * lk * absf(slap)
			_sv[r * COLS + c] = Vector3(x, p.y, lp.z + dz * cb + zf)
	_accum_normals(_sv, _si, _sn)

	# Fourreau : section en goutte autour du mât, plus gonflée sous le vent (cambers).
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

	# Bouts de harnais : boucles pendantes (gravité dans le repère tournant).
	var down := Vector3.DOWN
	if is_inside_tree():
		down = (_turn.global_transform.basis.inverse() * Vector3.DOWN).normalized()
	for li in 2:
		var sg := 1.0 if li == 0 else -1.0
		var a := boom_point(HARNESS_S0, sg)
		var b := boom_point(HARNESS_S1, sg)
		var hidden := _hooked and sg == _side
		var mid := (a + b) * 0.5
		var ctrl := mid + down * 0.52
		var base_i := li * LINE_P * 3
		for k in LINE_P:
			var t := float(k) / (LINE_P - 1)
			var q := a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t)
			if hidden:
				q = a
			var tan := (b - a).normalized()
			var n1 := tan.cross(down).normalized()
			if n1.length_squared() < 0.5:
				n1 = Vector3.RIGHT
			var n2 := tan.cross(n1)
			var rr := 0.0 if hidden else 0.005
			for j in 3:
				var ang := TAU * j / 3.0
				_lv[base_i + k * 3 + j] = q + (n1 * cos(ang) + n2 * sin(ang)) * rr
	_accum_normals(_lv, _li, _ln)

	_mesh.clear_surfaces()
	_arr[Mesh.ARRAY_VERTEX] = _sv
	_arr[Mesh.ARRAY_NORMAL] = _sn
	_arr[Mesh.ARRAY_TEX_UV] = _suv
	_arr[Mesh.ARRAY_INDEX] = _si
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	_arr[Mesh.ARRAY_TEX_UV] = null
	_arr[Mesh.ARRAY_VERTEX] = _kv
	_arr[Mesh.ARRAY_NORMAL] = _kn
	_arr[Mesh.ARRAY_INDEX] = _ki
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	_arr[Mesh.ARRAY_VERTEX] = _lv
	_arr[Mesh.ARRAY_NORMAL] = _ln
	_arr[Mesh.ARRAY_INDEX] = _li
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arr)
	if _race:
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
	if _race:
		_mesh.surface_set_material(3, _mat_batten)


## Point d'écoute (repère tournant), reculé quand la bordure est molle.
func _clew_point() -> Vector3:
	var z := mast_z(BOOM_H) - 0.08 + _boom_len - _clew_gap - 0.04 * (1.0 - outhaul) * _k
	return Vector3(0.0, BOOM_H + 0.07, z)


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
		var y := lerpf(TACK_Y, _head_y, bv)
		var mz := mast_z(y)
		var mr := mast_r(y)
		var first := _sv[r0 * COLS].lerp(_sv[(r0 + 1) * COLS], f)
		var rr := 0.0105 if bv < 0.8 else 0.008
		for r in BATTEN_R:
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
	var carbon := Color(0.04, 0.04, 0.045)
	var grip := Color(0.13, 0.13, 0.14)
	var alu := Color(0.62, 0.64, 0.67)
	var plastic := Color(0.07, 0.07, 0.075)
	var ref_x := Vector3(1.0, 0.0, 0.0)
	var id := Transform3D.IDENTITY

	# Rallonge carbone avec collier et poulie de point d'amure.
	G.loft(st, [Vector4(EXT_Y0, 0.02, 0.02, 0.0), Vector4(_mast_base_y + 0.02, 0.0215, 0.0215, 0.0)],
			12, id, func(y: float, _a: float) -> Color: return alu if y > _mast_base_y - 0.06 else carbon,
			Callable(), true)
	G.loft(st, [Vector4(0.09, 0.03, 0.03, 0.0), Vector4(0.13, 0.03, 0.03, 0.0)], 10, id,
			func(_y: float, _a: float) -> Color: return plastic, Callable(), true)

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
	for sg: float in [1.0, -1.0]:
		var ap := PackedVector3Array()
		var ar := PackedVector2Array()
		var m := 30
		for i in m + 1:
			var s := 0.035 + 0.965 * float(i) / m
			ap.append(boom_point(s, sg))
			var g := s > 0.06 and s < 0.6
			var rr := 0.019 if g else 0.0145
			ar.append(Vector2(rr, rr))
		var colf := func(i: int, _a: float) -> Color:
			var s2 := 0.035 + 0.965 * float(i) / m
			return grip if (s2 > 0.06 and s2 < 0.6) else carbon
		G.sweep(st, ap, ar, Vector3.UP, 8, id, colf, false)
	var z0 := mast_z(BOOM_H) - 0.08
	var hp := PackedVector3Array([boom_point(0.05, -1.0), Vector3(-0.045, BOOM_H, z0 + 0.02),
			Vector3(0.0, BOOM_H, z0 - 0.015), Vector3(0.045, BOOM_H, z0 + 0.02), boom_point(0.05, 1.0)])
	var hr := PackedVector2Array([Vector2(0.02, 0.02), Vector2(0.028, 0.03), Vector2(0.03, 0.032),
			Vector2(0.028, 0.03), Vector2(0.02, 0.02)])
	G.sweep(st, hp, hr, Vector3.UP, 10, id, func(_i: int, _a: float) -> Color: return plastic, true)
	var tp := PackedVector3Array([boom_point(0.97, -1.0), Vector3(-0.02, BOOM_H + 0.08, z0 + _boom_len + 0.015),
			Vector3(0.02, BOOM_H + 0.08, z0 + _boom_len + 0.015), boom_point(0.97, 1.0)])
	var tr := PackedVector2Array([Vector2(0.016, 0.016), Vector2(0.02, 0.02), Vector2(0.02, 0.02),
			Vector2(0.016, 0.016)])
	G.sweep(st, tp, tr, Vector3.UP, 8, id, func(_i: int, _a: float) -> Color: return alu, true)

	if _race:
		# Palan d'étarqueur visible : deux brins entre point d'écoute et poulie arrière,
		# puis le bout revient le long du bras tribord jusqu'au taquet.
		var rope := Color(0.82, 0.92, 0.92)
		var cl := _clew_point()
		var tail := Vector3(0.0, BOOM_H + 0.08, z0 + _boom_len + 0.01)
		var rcol := func(_i: int, _a: float) -> Color: return rope
		for dy: float in [-0.012, 0.012]:
			var rp := PackedVector3Array([cl + Vector3(0.0, dy, 0.0), tail + Vector3(0.0, dy * 0.5, -0.01)])
			G.sweep(st, rp, PackedVector2Array([Vector2(0.0035, 0.0035), Vector2(0.0035, 0.0035)]),
					Vector3.UP, 5, id, rcol, false)
		var up := Vector3(0.0, 0.024, 0.0)
		var back := PackedVector3Array([tail + Vector3(0.012, 0.0, 0.0), boom_point(0.93, 1.0) + up,
				boom_point(0.82, 1.0) + up, boom_point(0.72, 1.0) + up])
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
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.35
	mat.metallic_specular = 0.6
	st.set_material(mat)
	return st.commit()


func _make_materials() -> void:
	_mat_sail = StandardMaterial3D.new()
	_mat_sail.albedo_texture = _sail_texture(accent)
	_mat_sail.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_sail.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_sail.backlight_enabled = true
	_mat_sail.backlight = Color(0.75, 0.73, 0.68)
	_mat_sail.roughness = 0.32
	_mat_sail.metallic_specular = 0.65
	_mat_sail.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_mat_sleeve = StandardMaterial3D.new()
	_mat_sleeve.albedo_color = Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 0.92)
	_mat_sleeve.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_sleeve.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_sleeve.backlight_enabled = true
	_mat_sleeve.backlight = Color(0.5, 0.45, 0.4)
	_mat_sleeve.roughness = 0.4

	_mat_line = StandardMaterial3D.new()
	_mat_line.albedo_color = Color(0.1, 0.1, 0.11)
	_mat_line.roughness = 0.8
	_mat_line.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_batten = StandardMaterial3D.new()
	_mat_batten.vertex_color_use_as_albedo = true
	_mat_batten.roughness = 0.45
	_mat_batten.metallic_specular = 0.5


## Texture de la voile : monofilm translucide, panneaux colorés, x-ply, coutures, lattes.
## u = 0 au guindant, 1 à la chute ; ligne 0 de l'image = têtière.
static func _sail_texture(acc: Color) -> ImageTexture:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var film := Color(0.84, 0.87, 0.9, 0.5)
	var clear := Color(0.93, 0.95, 0.97, 0.1)
	var tape := Color(0.25, 0.26, 0.28, 0.85)
	var xply := Color(0.16, 0.17, 0.19, 0.82)
	var white := Color(0.95, 0.95, 0.95, 0.85)
	var dark := Color(0.06, 0.06, 0.07, 0.95)
	var acc_a := Color(acc.r, acc.g, acc.b, 0.8)
	var acc_t := Color(acc.r, acc.g, acc.b, 0.55)
	for y in h:
		var v := 1.0 - (float(y) + 0.5) / h
		for x in w:
			var u := (float(x) + 0.5) / w
			var c := film
			# Panneau bas (bordure) à l'accent.
			if v < 0.06 + 0.05 * u:
				c = acc_a
			# Bande x-ply diagonale avec quadrillage.
			var dg := v - 0.40 + 0.22 * (u - 0.5)
			if dg > 0.0 and dg < 0.1:
				c = xply
				if fposmod(u * 40.0, 1.0) < 0.12 or fposmod(v * 80.0, 1.0) < 0.12:
					c = Color(0.3, 0.31, 0.33, 0.85)
			elif dg > 0.1 and dg < 0.115:
				c = acc_a
			# Fenêtres en monofilm clair (visibilité sous le vent), bordées d'un ruban.
			var win := _window(u, v, 0.07, 0.5, 0.085, 0.19)
			if win == 0:
				win = _window(u, v, 0.1, 0.45, 0.215, 0.315)
			if win == 0 and v > 0.5:
				win = _window(u, v, 0.12, 0.42, 0.625, 0.725)
			if win == 1:
				c = clear
			elif win == 2:
				c = tape
			# Panneau blanc vers la chute, sous la latte 6.
			if u > 0.62 and v > 0.62 and v < 0.73 + 0.06 * (u - 0.62):
				c = white
			# Têtière accent translucide.
			if v > 0.86 - 0.05 * u:
				c = acc_t
			if v > 0.955:
				c = acc_a
			# Coutures entre panneaux (légèrement plus opaques).
			if fposmod(v * 14.0 + u * 1.5, 1.0) < 0.03:
				c = Color(c.r * 0.85, c.g * 0.85, c.b * 0.85, maxf(c.a, 0.55))
			# Lattes (fourreaux sombres) : 7 lignes d'iso-v.
			for b: float in BATTENS:
				if absf(v - b) < 0.0045 and u < 0.985:
					c = dark
			# Renforts : chute, bordure, point d'écoute.
			if u > 0.985 or v < 0.008:
				c = dark
			if u > 0.9 and v < 0.06:
				c = Color(0.1, 0.1, 0.11, 0.9)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Texture de la voile course : panneaux rouge profond, panneau central blanc/rose,
## grandes fenêtres claires dans la moitié basse, liseré turquoise en bordure et au point
## d'écoute, coutures radiales depuis l'écoute, têtière sombre.
static func _race_texture() -> ImageTexture:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var red := Color(0.6, 0.035, 0.07, 0.86)
	var red_dk := Color(0.38, 0.02, 0.05, 0.9)
	var white := Color(0.97, 0.93, 0.94, 0.84)
	var pink := Color(0.98, 0.62, 0.72, 0.82)
	var clear := Color(0.93, 0.95, 0.97, 0.1)
	var tape := Color(0.12, 0.12, 0.13, 0.88)
	var turq := Color(RACE_TURQ.r, RACE_TURQ.g, RACE_TURQ.b, 0.92)
	var dark := Color(0.05, 0.05, 0.06, 0.95)
	for y in h:
		var v := 1.0 - (float(y) + 0.5) / h
		for x in w:
			var u := (float(x) + 0.5) / w
			var c := red
			# Panneau central blanc qui vire au rose vers la chute, bords en biais.
			var mid_lo := 0.43 + 0.1 * (u - 0.5)
			var mid_hi := 0.6 + 0.06 * (u - 0.5)
			if v > mid_lo and v < mid_hi:
				c = white.lerp(pink, smoothstep(0.35, 0.95, u))
			elif absf(v - mid_lo) < 0.012 or absf(v - mid_hi) < 0.012:
				c = red_dk
			# Haut plus sombre et têtière noire.
			if v > 0.8:
				c = red.lerp(red_dk, clampf((v - 0.8) / 0.12, 0.0, 1.0))
			if v > 0.955:
				c = dark
			# Grandes fenêtres claires dans la moitié basse.
			var win := _window(u, v, 0.06, 0.56, 0.075, 0.2)
			if win == 0:
				win = _window(u, v, 0.08, 0.52, 0.235, 0.37)
			if win == 1:
				c = clear
			elif win == 2:
				c = tape
			# Coutures radiales depuis le point d'écoute (u = 1, v = 0).
			var ang := atan2(v, 1.0 - u)
			if u < 0.97 and fposmod(ang * 9.0, 1.0) < 0.035 and c.a > 0.5:
				c = Color(c.r * 0.8, c.g * 0.8, c.b * 0.8, c.a)
			# Liseré turquoise en bordure et renfort turquoise au point d'écoute.
			if v < 0.03 + 0.012 * u:
				c = turq
			if u > 0.84 and v < 0.035 + 0.5 * (u - 0.84):
				c = turq
			# Ruban de chute sombre et renfort de point d'amure.
			if u > 0.985 or v < 0.006:
				c = dark
			if u < 0.06 and v < 0.05:
				c = dark
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## 0 hors fenêtre, 1 dedans, 2 sur le ruban de bord. Bords inclinés comme les coupes de panneaux.
static func _window(u: float, v: float, u0: float, u1: float, v0: float, v1: float) -> int:
	var lo := v0 + 0.04 * (u - u0)
	var hi := v1 + 0.03 * (u - u0)
	var b := 0.007
	if u < u0 - b or u > u1 + b or v < lo - b or v > hi + b:
		return 0
	if u < u0 or u > u1 or v < lo or v > hi:
		return 2
	return 1
