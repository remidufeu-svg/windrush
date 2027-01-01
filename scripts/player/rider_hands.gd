class_name RiderHands
extends RefCounted
## Mains des riders (joueur et IA). Les mains du GLB avaient les doigts soudés et des os de
## doigts mal placés. On les remplace par une main sculptée (modèle FBX choisi par remi le
## 21 déc., allégé à 6 000 triangles, relief cuit en normale), pesée sur les mêmes os, et on
## replace les os des doigts aux vraies articulations. Main droite = miroir de la gauche.
## Les triangles de main du corps (|x| > CUT_X au repos) ne sont plus dessinés.
const DIR := "res://assets/characters/hands/"
const NODE := "ProcHands"
const CUT_X := 0.680
## Poids avant-bras / main le long du poignet : les mêmes pour la manche et pour la main, sinon
## la main ressort de la manche quand le poignet plie.
const CUFF_X := [0.63, 0.65, 0.67, 0.68, 0.69, 0.70, 0.712]
const CUFF_W := [0.95, 0.85, 0.70, 0.52, 0.32, 0.18, 0.0]
## Torsion de l'avant-bras (remi 26 déc. : « poignets affinés, pas réaliste »). La paume tourne de 60 à
## 120° par rapport au coude ; portée par les 8 cm du poignet, elle l'étranglait de moitié (34 mm au lieu
## de 60). Os ajoutés dans l'axe de l'avant-bras : chacun prend une part de plus de cette torsion, le
## dernier la porte en entier et le poignet ne fait plus que plier.
const TWIST_N := 3
const TWIST_X0 := 0.47      # |x| au repos : sous le coude, sans torsion
const TWIST_X1 := 0.63      # |x| au repos : début du poignet, torsion entière
const ON := true
static var _mesh: ArrayMesh
static var _shader: Shader
static var _cut := {}     # id du maillage du corps -> maillage sans les mains


static func ensure(body: MeshInstance3D) -> MeshInstance3D:
	if not ON or body == null or body.get_parent() == null:
		return null
	var ex := body.get_parent().get_node_or_null(NODE) as MeshInstance3D
	if ex != null:
		return ex
	var sk := body.get_node_or_null(body.skeleton) as Skeleton3D
	if sk == null or not ResourceLoader.exists(DIR + "hands_proc.res"):
		return null
	if _mesh == null:
		_mesh = load(DIR + "hands_proc.res")
		_shader = load("res://shaders/rider_hand.gdshader")
	# os des doigts replacés aux articulations de la nouvelle main (parents d'abord)
	var rest: Dictionary = _mesh.get_meta("rest", {})
	var ids: Array[int] = []
	for k in rest:
		var i := sk.find_bone(str(k))
		if i >= 0:
			ids.append(i)
	ids.sort()
	for i in ids:
		var p := sk.get_bone_parent(i)
		var r := sk.get_bone_rest(i)
		r.origin = sk.get_bone_global_rest(p).affine_inverse() * (rest[sk.get_bone_name(i)] as Vector3)
		sk.set_bone_rest(i, r)
		sk.reset_bone_pose(i)
	_add_twist(body, sk)
	var skin := Skin.new()
	for n in (_mesh.get_meta("bone_names") as PackedStringArray):
		if n.ends_with("ForeArm") and sk.find_bone(twist_bone(n, TWIST_N)) >= 0:
			n = twist_bone(n, TWIST_N)   # la main suit la torsion entière, comme le bord de la manche
		var bi := sk.find_bone(n)
		skin.add_named_bind(n, sk.get_bone_global_rest(maxi(bi, 0)).affine_inverse())
	body.mesh = _cut_body(body.mesh, _finger_binds(body, sk))
	var mi := MeshInstance3D.new()
	mi.name = NODE
	mi.mesh = _mesh
	mi.skin = skin
	body.get_parent().add_child(mi)
	mi.skeleton = mi.get_path_to(sk)
	mi.extra_cull_margin = 2.0
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo_tex", load(DIR + "hand_albedo.png"))
	m.set_shader_parameter("orm_tex", load(DIR + "hand_orm.png"))
	m.set_shader_parameter("normal_tex", load(DIR + "hand_normal.png"))
	mi.material_override = m
	return mi


static func twist_bone(fore_arm: String, i: int) -> String:
	return "%sTwist%d" % [fore_arm, i]


## Os de torsion, enfants de l'avant-bras et confondus avec lui au repos : une scène qui ne les pose
## pas garde l'ancien rendu. Ajoutés aussi à la peau du corps, avec l'attache de l'avant-bras.
static func _add_twist(body: MeshInstance3D, sk: Skeleton3D) -> void:
	if body.skin == null:
		return
	body.skin = body.skin.duplicate()
	for sd in ["Left", "Right"]:
		var fa := sk.find_bone(sd + "ForeArm")
		var bind := -1
		for b in body.skin.get_bind_count():
			if str(body.skin.get_bind_name(b)) == sd + "ForeArm" or body.skin.get_bind_bone(b) == fa:
				bind = b
				break
		if fa < 0 or bind < 0:
			continue
		for i in range(1, TWIST_N + 1):
			var nm := twist_bone(sd + "ForeArm", i)
			if sk.find_bone(nm) < 0:
				sk.add_bone(nm)
				sk.set_bone_parent(sk.find_bone(nm), fa)
				sk.set_bone_rest(sk.find_bone(nm), Transform3D.IDENTITY)
				sk.reset_bone_pose(sk.find_bone(nm))
			body.skin.add_named_bind(nm, body.skin.get_bind_pose(bind))


## Teinte de peau et mouillé repris du corps (CUSTOM > RIDER, IA).
static func sync(body: MeshInstance3D) -> void:
	if body == null or body.get_parent() == null:
		return
	var mi := body.get_parent().get_node_or_null(NODE) as MeshInstance3D
	var bm := body.get_surface_override_material(0) as ShaderMaterial
	if mi == null or bm == null:
		return
	var m := mi.material_override as ShaderMaterial
	for k in ["skin_mul", "skin_lum", "wet_x"]:
		var v = bm.get_shader_parameter(k)
		if v != null:
			m.set_shader_parameter(k, v)


static func hand_material(body: MeshInstance3D) -> ShaderMaterial:
	if body == null or body.get_parent() == null:
		return null
	var mi := body.get_parent().get_node_or_null(NODE) as MeshInstance3D
	return mi.material_override as ShaderMaterial if mi != null else null


## Os de doigts dans les poids du corps -> os de la main du même côté : les rests des doigts
## bougent, un sommet de manche qui en dépend encore partirait en lambeaux.
static func _finger_binds(body: MeshInstance3D, sk: Skeleton3D) -> Dictionary:
	var out := {}
	var names: Array[String] = []
	if body.skin != null:
		for b in body.skin.get_bind_count():
			var nm := str(body.skin.get_bind_name(b))
			if nm == "" and body.skin.get_bind_bone(b) >= 0:
				nm = sk.get_bone_name(body.skin.get_bind_bone(b))
			names.append(nm)
	else:
		for b in sk.get_bone_count():
			names.append(sk.get_bone_name(b))
	var rx := RegEx.create_from_string("Thumb|Index|Middle|Ring|Pinky")
	for b in names.size():
		if rx.search(names[b]) != null:
			var h := names.find("LeftHand" if names[b].contains("Left") else "RightHand")   # -1 : pas de main
			if h >= 0:
				out[b] = h
	for sd in ["Left", "Right"]:
		out[sd] = [names.find(sd + "ForeArm"), names.find(sd + "Hand")]
		out[sd + "Twist"] = names.find(twist_bone(sd + "ForeArm", 1))   # les suivants sont à la suite
	return out


static func _cuff_w(x: float) -> float:
	for i in range(1, CUFF_X.size()):
		if x < CUFF_X[i]:
			return lerpf(CUFF_W[i - 1], CUFF_W[i], (x - CUFF_X[i - 1]) / (CUFF_X[i] - CUFF_X[i - 1]))
	return 0.0


## Part de l'avant-bras (os fa) d'un sommet partagée entre les deux os de torsion voisins.
## u : 0 au coude, 1 au poignet. tw0 : premier os de torsion.
static func _twist_w(bo: PackedInt32Array, we: PackedFloat32Array, o: int, nb: int, fa: int, tw0: int, u: float) -> void:
	var at := -1
	var low := -1      # emplacement le moins lourd, pour le deuxième os
	for q in nb:
		if bo[o + q] == fa and we[o + q] > 0.0:
			if at < 0:
				at = q
			else:      # deux emplacements sur le même os : réunis
				we[o + at] += we[o + q]
				we[o + q] = 0.0
	if at < 0:
		return
	for q in nb:
		if q != at and (low < 0 or we[o + q] < we[o + low]):
			low = q
	var w := we[o + at] + (we[o + low] if low >= 0 else 0.0)
	var f := clampf(u, 0.0, 1.0) * TWIST_N
	var i := mini(int(f), TWIST_N - 1)
	bo[o + at] = fa if i == 0 else tw0 + i - 1
	we[o + at] = w * (1.0 - (f - i))
	if low >= 0:
		bo[o + low] = tw0 + i
		we[o + low] = w * (f - i)


## Corps sans les mains. Bord de manche net : les sommets qui dépassent sont ramenés sur le
## plan de coupe (sinon le bord suit les triangles, en dents de scie).
static func _cut_body(src: Mesh, fb: Dictionary = {}) -> Mesh:
	var key := src.get_instance_id()
	if _cut.has(key):
		return _cut[key]
	var am := ArrayMesh.new()
	for s in src.get_surface_count():
		var ar := src.surface_get_arrays(s)
		var pv: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
		var out := PackedInt32Array()
		out.resize(ix.size())
		var n := 0
		for t in range(0, ix.size(), 3):
			if absf(pv[ix[t]].x) > CUT_X and absf(pv[ix[t + 1]].x) > CUT_X and absf(pv[ix[t + 2]].x) > CUT_X:
				continue
			out[n] = ix[t]; out[n + 1] = ix[t + 1]; out[n + 2] = ix[t + 2]
			n += 3
		out.resize(n)
		# UV2 = position de repos (u = 0,5 + x, v = 1 - y/2), lue par rider_skin (col, logos). Le GLB
		# ne la donne que pour une partie des sommets, les autres sont à (0, 0) : le shader les
		# croyait au-dessus du col et effaçait leur peau (pieds troués, col en dents de scie,
		# remi 22 déc.). Recalculée ici pour tous les sommets.
		var u2 := PackedVector2Array()
		u2.resize(pv.size())
		for v in pv.size():
			u2[v] = Vector2(0.5 + pv[v].x, 1.0 - pv[v].y * 0.5)
		ar[Mesh.ARRAY_TEX_UV2] = u2
		# COLOR = profondeur de repos (0,5 + 2 z, sur r puis b : 8 bits seuls traçaient des courbes de niveau dans les plis) et sens de la normale (g < 0,5 : dos), pour les
		# plis de la combi et le logo du dos dans rider_skin
		var nr: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
		var rc := PackedColorArray()
		rc.resize(pv.size())
		for v in pv.size():
			var z8 := clampf(0.5 + 2.0 * pv[v].z, 0.0, 1.0) * 255.0
			rc[v] = Color(floorf(z8) / 255.0, clampf(0.5 + 0.5 * nr[v].z, 0.0, 1.0), z8 - floorf(z8))
		ar[Mesh.ARRAY_COLOR] = rc
		for v in pv.size():
			if absf(pv[v].x) > CUT_X:
				pv[v].x = signf(pv[v].x) * CUT_X
		ar[Mesh.ARRAY_VERTEX] = pv
		if ar[Mesh.ARRAY_BONES] != null and not fb.is_empty():
			var bo: PackedInt32Array = ar[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
			var nb := bo.size() / pv.size()
			for q in bo.size():
				if fb.has(bo[q]):
					bo[q] = fb[bo[q]]
			for v in pv.size():
				if absf(pv[v].x) <= TWIST_X0:
					continue
				var sd := "Left" if pv[v].x > 0.0 else "Right"
				var pr: Array = (fb[sd] as Array).duplicate()
				var tw0: int = fb[sd + "Twist"]
				if absf(pv[v].x) <= CUFF_X[0]:
					if tw0 >= 0:
						_twist_w(bo, we, v * nb, nb, pr[0], tw0, (absf(pv[v].x) - TWIST_X0) / (TWIST_X1 - TWIST_X0))
					continue
				if pr[0] < 0 or pr[1] < 0:
					continue
				if tw0 >= 0:
					pr[0] = tw0 + TWIST_N - 1
				var w := _cuff_w(absf(pv[v].x))
				for q in nb:
					bo[v * nb + q] = pr[mini(q, 1)]
					we[v * nb + q] = w if q == 0 else (1.0 - w if q == 1 else 0.0)
			ar[Mesh.ARRAY_BONES] = bo
			ar[Mesh.ARRAY_WEIGHTS] = we
		ar[Mesh.ARRAY_INDEX] = out
		var fl: int = src.surface_get_format(s) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar, [], {}, fl)
		am.surface_set_material(s, src.surface_get_material(s))
		am.surface_set_name(s, src.surface_get_name(s))
	_cut[key] = am
	return am
