extends RefCounted
## Rider (le perso du jeu, windsurfer_custom.glb) debout ou assis aux commandes d'un zodiac qui plane.
## Pose figée calculée une fois : jambes et bras par IK à deux os, buste penché, regard devant. Le zodiac a la proue vers -Z
## et le perso regarde -Z (rotation PI autour de Y). Les cibles (pieds, mains, bassin) sont données dans le repère du parent.
## Apparence : celle des IA (RiderLook.ai_look) avec gilet, via le même matériau de peau que MeshyRider. Hors du jeu complet
## (banc sans RiderLook) le GLB garde ses matériaux d'origine.

const SCENE := "res://assets/characters/windsurfer_custom.glb"
const LOOK := "res://scripts/player/rider_look.gd"
const SKIN := "res://shaders/rider_skin.gdshader"

## kind : "console" (debout derrière une console) ou "assis" (assis sur le plancher, main sur la barre franche).
## Renvoie le noeud du pilote (ou null si le GLB manque).
static func build(parent: Node3D, spec: Dictionary, seed_v: int) -> Node3D:
	if not ResourceLoader.exists(SCENE):
		return null
	var ps := load(SCENE) as PackedScene
	if ps == null:
		return null
	var node := Node3D.new()
	node.name = "Pilote"
	var hips_p: Vector3 = spec.hips
	node.position = Vector3.ZERO
	node.rotation = Vector3(0.0, PI, 0.0)
	var sc: Node3D = ps.instantiate()
	node.add_child(sc)
	parent.add_child(node)
	var sks := sc.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		node.queue_free()
		return null
	var sk: Skeleton3D = sks[0]
	_look(sc, seed_v)
	_hide_extra(sc)
	# repère : parent -> noeud -> squelette
	var n2s := Transform3D()
	var n: Node = sk
	while n != null and n != node:
		n2s = (n as Node3D).transform * n2s
		n = n.get_parent()
	var p2s := n2s.affine_inverse() * node.transform.affine_inverse()   # point du parent -> repère squelette
	_pose(sk, p2s, spec)
	return node


static func _look(sc: Node3D, seed_v: int) -> void:
	if not ResourceLoader.exists(LOOK) or not ResourceLoader.exists(SKIN):
		return
	var RL = load(LOOK)
	var sh: Shader = load(SKIN)
	# même matériau de peau que MeshyRider._detail_materials
	for nn in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := nn as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm == null or sm.albedo_texture == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("albedo_tex", sm.albedo_texture)
			if sm.roughness_texture:
				m.set_shader_parameter("orm_tex", sm.roughness_texture)
			if sm.normal_texture:
				m.set_shader_parameter("normal_tex", sm.normal_texture)
			mi.set_surface_override_material(i, m)
	var lk: Dictionary = RL.ai_look(seed_v)
	lk["vest"] = true
	# combi unie : sans ça, les motifs des IA (épaules claires) font des bras blancs et crayeux sur le pilote
	lk["top_pat"] = 0
	lk["leg_pat"] = 0
	RL.apply(sc, lk, sh)


## Sans RiderLook, les 4 têtes, casques et gilet du GLB seraient tous visibles : on n'en garde qu'une tête.
static func _hide_extra(sc: Node3D) -> void:
	if ResourceLoader.exists(LOOK):
		return
	for nn in sc.find_children("*", "MeshInstance3D", true, false):
		var nm := str(nn.name)
		if nm.begins_with("Helmet") or (nm.begins_with("Head_") and nm != "Head_30"):
			(nn as MeshInstance3D).visible = false


# --- pose ----------------------------------------------------------------------------------------------------------------

static func _pose(sk: Skeleton3D, p2s: Transform3D, spec: Dictionary) -> void:
	var nb := sk.get_bone_count()
	var idx := {}
	for i in nb:
		idx[sk.get_bone_name(i)] = i
	var rl: Array[Transform3D] = []
	for i in nb:
		rl.append(sk.get_bone_rest(i))
	var g: Array[Transform3D] = []
	g.resize(nb)
	var lean := float(spec.get("lean", 0.12))
	var sit := str(spec.get("kind", "console")) == "assis"
	var hips_t: Vector3 = p2s * (spec.hips as Vector3)
	# longueurs d'os (repos)
	var gr: Array[Transform3D] = []
	for i in nb:
		gr.append(sk.get_bone_global_rest(i))
	var thigh := gr[idx["LeftUpLeg"]].origin.distance_to(gr[idx["LeftLeg"]].origin)
	var shin := gr[idx["LeftLeg"]].origin.distance_to(gr[idx["LeftFoot"]].origin)
	var uarm := gr[idx["LeftArm"]].origin.distance_to(gr[idx["LeftForeArm"]].origin)
	var farm := gr[idx["LeftForeArm"]].origin.distance_to(gr[idx["LeftHand"]].origin)
	# cibles dans le repère du squelette ; "L" = côté gauche du perso (+X au repos)
	var foot := {"Left": p2s * (spec.foot_l as Vector3), "Right": p2s * (spec.foot_r as Vector3)}
	var hand := {}
	for sd in ["Left", "Right"]:
		var key := "hand_l" if sd == "Left" else "hand_r"
		if spec.has(key):
			hand[sd] = p2s * (spec[key] as Vector3)
	# Côtés : le perso regarde -Z, sa gauche est en -X du parent. Les cibles "_l" / "_r" des specs ne disent pas toujours
	# le bon côté (bras et jambes croisés le 23 déc.) : une paire de cibles va au membre le plus proche, côté par côté.
	var l_sign := signf(_x_off(sk, idx, "LeftUpLeg"))
	if not _left_is_larger(foot["Left"], foot["Right"], l_sign):
		var tmp: Vector3 = foot["Left"]
		foot["Left"] = foot["Right"]
		foot["Right"] = tmp
	if hand.has("Left") and hand.has("Right"):
		if not _left_is_larger(hand["Left"], hand["Right"], l_sign):
			var tmh: Vector3 = hand["Left"]
			hand["Left"] = hand["Right"]
			hand["Right"] = tmh
	var fwd_s := (p2s.basis * Vector3(0, 0, -1)).normalized()      # avant du zodiac, en repère squelette
	var up_s := (p2s.basis * Vector3.UP).normalized()
	var lean_dir := (up_s * cos(lean) + fwd_s * sin(lean)).normalized()
	# Atteindre les mains : si l'épaule est trop loin d'une cible (bras tendu, main qui flotte au-dessus de la console),
	# on penche le buste puis on abaisse le bassin (jambes un peu fléchies) jusqu'à ce que les deux bras arrivent.
	if not hand.is_empty() and not sit:
		var reach := (uarm + farm) * 0.93
		var leg_len := thigh + shin
		var foot_mid := ((foot["Left"] as Vector3) + (foot["Right"] as Vector3)) * 0.5
		var lean_max := float(spec.get("lean_max", 0.62))
		for _it in 40:
			var rot := Basis(_arc(up_s, lean_dir))
			var worst := 0.0
			for sd0 in hand:
				var so: Vector3 = gr[idx[sd0 + "Arm"]].origin - gr[0].origin
				worst = maxf(worst, (hips_t + rot * so).distance_to(hand[sd0] as Vector3) - reach)
			if worst <= 0.0:
				break
			if lean < lean_max:
				lean += 0.03
				lean_dir = (up_s * cos(lean) + fwd_s * sin(lean)).normalized()
			elif hips_t.distance_to(foot_mid) > leg_len * float(spec.get("crouch_min", 0.74)):
				hips_t -= up_s * 0.02
			else:
				break
	var spine_aims := {"Spine02": lean_dir, "Spine01": lean_dir, "Spine": lean_dir,
			"neck": (up_s * cos(lean * 0.3) + fwd_s * sin(lean * 0.3)).normalized(),
			"Head": (up_s * 0.99 + fwd_s * 0.06).normalized()}
	var child_of := {"Spine02": "Spine01", "Spine01": "Spine", "Spine": "neck", "neck": "Head", "Head": "head_end"}
	for i in nb:
		var par := sk.get_bone_parent(i)
		var gp: Transform3D = g[par] if par >= 0 else Transform3D.IDENTITY
		var gi := gp * rl[i]
		if i == 0:
			gi = Transform3D(rl[0].basis, hips_t)
		var nm := sk.get_bone_name(i)
		var aim := Vector3.ZERO
		var ch := -1
		if spine_aims.has(nm):
			aim = spine_aims[nm]
			ch = idx[child_of[nm]]
		elif nm.ends_with("UpLeg"):
			var sd := "Left" if nm.begins_with("Left") else "Right"
			var knee := _two_bone(gi.origin, foot[sd], thigh, shin, fwd_s * 1.0 + (up_s * 0.0), sit)
			aim = (knee - gi.origin).normalized()
			ch = idx[sd + "Leg"]
		elif nm.ends_with("Leg") and not nm.ends_with("UpLeg"):
			var sd2 := "Left" if nm.begins_with("Left") else "Right"
			aim = ((foot[sd2] as Vector3) - gi.origin).normalized()
			ch = idx[sd2 + "Foot"]
		elif nm.ends_with("Foot"):
			var sd3 := "Left" if nm.begins_with("Left") else "Right"
			aim = (fwd_s * 0.95 - up_s * 0.12).normalized()
			ch = idx[sd3 + "ToeBase"]
		elif nm.ends_with("Arm") and not nm.ends_with("ForeArm"):
			var sd4 := "Left" if nm.begins_with("Left") else "Right"
			var out_s := Vector3(1.0 if sd4 == "Left" else -1.0, 0.0, 0.0)   # côté du bras, en repère squelette (bras gauche en +X)
			if hand.has(sd4):
				var el := _two_bone(gi.origin, hand[sd4], uarm, farm, (-up_s * 1.0 + out_s * 0.7).normalized(), false)
				aim = (el - gi.origin).normalized()
			else:
				aim = (-up_s * 0.97 + out_s * 0.18 + fwd_s * 0.12).normalized()
			ch = idx[sd4 + "ForeArm"]
		elif nm.ends_with("ForeArm"):
			var sd5 := "Left" if nm.begins_with("Left") else "Right"
			if hand.has(sd5):
				aim = ((hand[sd5] as Vector3) - gi.origin).normalized()
			else:
				aim = (-up_s * 0.8 + fwd_s * 0.55).normalized()
			ch = idx[sd5 + "Hand"]
		if ch >= 0 and aim != Vector3.ZERO:
			var cur := (gi.basis * rl[ch].origin).normalized()
			var q := _arc(cur, aim)
			gi.basis = Basis(q) * gi.basis
			if nm.ends_with("ForeArm") and hand.has(nm.substr(0, nm.length() - 7)):
				# vrille de l'avant-bras : la paume (au repos -Y, bras en T) regarde vers le bas (ou spec.palm)
				var pd: Vector3 = (p2s.basis * (spec.get("palm", Vector3.DOWN) as Vector3)).normalized()
				var delta := gi.basis * gr[i].basis.inverse()
				gi.basis = _twist_to(gi.basis, aim, delta * Vector3(0, -1, 0), pd)
		g[i] = gi
		var loc := gp.affine_inverse() * gi
		if i == 0:
			sk.set_bone_pose_position(0, hips_t)
			sk.set_bone_pose_rotation(0, rl[0].basis.get_rotation_quaternion())
		else:
			sk.set_bone_pose_rotation(i, loc.basis.orthonormalized().get_rotation_quaternion())
	sk.force_update_all_bone_transforms()


## Décalage en X (repère squelette) d'un os par rapport à la racine, au repos : dit de quel côté est "Left".
static func _x_off(sk: Skeleton3D, idx: Dictionary, bone: String) -> float:
	return sk.get_bone_global_rest(idx[bone]).origin.x - sk.get_bone_global_rest(0).origin.x


## true si a est plus du côté "Left" (signe l_sign en X) que b.
static func _left_is_larger(a: Vector3, b: Vector3, l_sign: float) -> bool:
	return (a.x - b.x) * l_sign >= 0.0


## Genou ou coude d'un bras à deux os : racine, cible, longueurs, direction du pôle (vers où plie l'articulation).
static func _two_bone(root: Vector3, tgt: Vector3, l1: float, l2: float, pole: Vector3, sit: bool) -> Vector3:
	var d := root.distance_to(tgt)
	var dn := (tgt - root).normalized()
	d = clampf(d, absf(l1 - l2) + 0.01, (l1 + l2) * 0.999)
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pp := pole - dn * pole.dot(dn)
	if pp.length() < 0.001:
		pp = Vector3.UP.cross(dn)
	return root + dn * a + pp.normalized() * h


## Tourne b autour de l'axe pour que la direction pc (projetée perpendiculairement) rejoigne pd.
static func _twist_to(b: Basis, axis: Vector3, pc: Vector3, pd: Vector3) -> Basis:
	var a := axis.normalized()
	var u := pc - a * pc.dot(a)
	var w := pd - a * pd.dot(a)
	if u.length() < 0.05 or w.length() < 0.05:
		return b
	u = u.normalized()
	w = w.normalized()
	var ang := atan2(a.dot(u.cross(w)), u.dot(w))
	return Basis(Quaternion(a, ang)) * b


static func _arc(a: Vector3, b: Vector3) -> Quaternion:
	var d := a.dot(b)
	if d > 0.9999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		var ax := a.cross(Vector3.UP)
		if ax.length() < 0.01:
			ax = a.cross(Vector3.RIGHT)
		return Quaternion(ax.normalized(), PI)
	return Quaternion(a.cross(b).normalized(), acos(clampf(d, -1.0, 1.0)))
