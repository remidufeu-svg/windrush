extends RefCounted
## Rider "debout avec sa planche wave" de l'accueil et de CUSTOM > RIDER (remi 22 déc.) :
## le rider du CUSTOM (GLB windsurfer_custom) pose une main sur le rail d'une planche wave
## TRIOTONE dressée à côté de lui ; idle bon marché (respiration, appui d'une jambe sur l'autre,
## tête, balancement de la planche) : une dizaine de poses d'os par tick, rien d'autre.
## Pas de class_name (voir windsurf-fins) : const HeroRig := preload("res://scripts/ui/hero_rig.gd").
## ON = false : retour à l'ancienne présentation (accueil sans rider, CUSTOM bras le long du corps).

const ON := true

const BOARD_MODEL := "wave"
const BOARD_VOL := 90.0        # le plus proche de 92 L dans la gamme vague (60 à 100 L par 10)
const CARRY_X := -0.27         # planche sous le bras DROIT du rider (x local, le corps est en 0)
const CARRY_Y := 0.74          # hauteur du centre de la planche, posée sur sa tranche
const CARRY_Z := 0.30          # nez vers l'avant : le centre est devant la hanche
const CARRY_PITCH := 0.24      # nez relevé (rad)
const SWAY := 0.02             # balancement de la planche (rad)

var _sk: Skeleton3D
var _root: Node3D              # parent (pivot) : repère de la scène
var _pivot: Node3D             # pied de la planche, balancé
var _side := -1.0              # -1 : planche à gauche de l'écran
var _hand := "Right"
var _free := "Left"
var _ids := {}
var _rest := {}
var _l1 := 0.3
var _l2 := 0.3
var _face_z := 0.05
var _rail_x := 0.0
var _t := 0.0
var _yaw := 0.0


## char = le GLB du rider (enfant de root), root = le Node3D qui porte rider et planche.
func attach(root: Node3D, ch: Node3D, side: float = -1.0, yaw: float = 0.0) -> void:
	_root = root
	_side = side
	_yaw = yaw
	var sks := ch.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	_sk = sks[0] as Skeleton3D
	for n in ["Hips", "Spine", "Spine01", "Spine02", "neck", "Head", "LeftShoulder", "RightShoulder",
			"LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand"]:
		var i := _sk.find_bone(n)
		_ids[n] = i
		if i >= 0:
			_rest[n] = _sk.get_bone_rest(i)
	_build_board()
	# côté du bras porteur : la main de repos la plus à -x (CARRY_X est négatif)
	var lx := _sk.global_transform * _sk.get_bone_global_rest(_ids["LeftHand"]).origin
	var rx := _sk.global_transform * _sk.get_bone_global_rest(_ids["RightHand"]).origin
	if lx.x < rx.x:
		_hand = "Left"
		_free = "Right"
	else:
		_hand = "Right"
		_free = "Left"
	var up_r: Transform3D = _sk.get_bone_global_rest(_ids[_hand + "Arm"])
	var fo_r: Transform3D = _sk.get_bone_global_rest(_ids[_hand + "ForeArm"])
	var ha_r: Transform3D = _sk.get_bone_global_rest(_ids[_hand + "Hand"])
	_l1 = (fo_r.origin - up_r.origin).length()
	_l2 = (ha_r.origin - fo_r.origin).length()
	tick(0.0)


func _build_board() -> void:
	_pivot = Node3D.new()
	_pivot.name = "HeroBoardPivot"
	_root.add_child(_pivot)
	var b: Node3D = Gear.build_board(Color(1.0, 0.45, 0.05), 44.0, BOARD_MODEL, BOARD_VOL)
	# sur sa tranche, pont vers l'extérieur (-x), carène contre le corps, nez vers l'avant (+z) : sous le bras comme un surf
	b.basis = Basis(Vector3.UP, PI) * Basis(Vector3(0, 0, 1), -PI * 0.5)
	_pivot.add_child(b)
	var box := _aabb(b, Transform3D(b.basis, Vector3.ZERO))
	var c := box.get_center()
	b.position = -c
	_face_z = box.end.x - c.x          # (x) face du pont, côté corps
	_rail_x = box.size.y * 0.5         # (y) demi-largeur : le rail du haut
	_pivot.position = Vector3(CARRY_X, CARRY_Y, CARRY_Z)
	_pivot.rotation.x = -CARRY_PITCH


func _aabb(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[n, xf]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var node: Node = it[0]
		var t: Transform3D = it[1]
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var bb: AABB = t * (node as MeshInstance3D).get_aabb()
			out = bb if first else out.merge(bb)
			first = false
		for ch in node.get_children():
			if ch is Node3D:
				stack.push_back([ch, t * (ch as Node3D).transform])
	return out


func tick(dt: float) -> void:
	if _sk == null:
		return
	_t += dt
	var t := _t
	var br := sin(t * 1.5)                        # respiration (~4 s)
	var sh := sin(t * 0.55)                       # appui d'une jambe sur l'autre (~11 s)
	_pivot.rotation.x = -CARRY_PITCH + sin(t * 0.37) * SWAY
	_pivot.rotation.z = sin(t * 0.55 + 0.8) * SWAY * 0.5
	_pose("Hips", Quaternion(Vector3(0, 0, 1), sh * 0.018), Vector3(sh * 0.012, 0.0, 0.0))
	_pose("Spine", Quaternion(Vector3(0, 0, 1), -sh * 0.012))
	_pose("Spine01", Quaternion(Vector3(1, 0, 0), br * 0.006))
	_pose("Spine02", Quaternion(Vector3(1, 0, 0), br * 0.012) * Quaternion(Vector3(0, 0, 1), -sh * 0.01))
	_pose("LeftShoulder", Quaternion(Vector3(0, 0, 1), br * 0.012))
	_pose("RightShoulder", Quaternion(Vector3(0, 0, 1), -br * 0.012))
	_pose("neck", Quaternion(Vector3(1, 0, 0), -br * 0.005))
	_pose("Head", Quaternion(Vector3(0, 1, 0), sin(t * 0.43) * 0.06) * Quaternion(Vector3(0, 0, 1), sh * 0.015))
	# bras libre le long du corps, qui suit un peu le mouvement du torse
	var fs := 1.0 if _free == "Right" else -1.0
	_pose(_free + "Arm", Quaternion(Vector3(0, 0, 1), fs * (1.32 + br * 0.01)))
	_pose(_free + "ForeArm", Quaternion(Vector3(0, 0, 1), fs * 0.12))
	# bras posé sur la planche (IK à deux os, la main suit la planche qui balance)
	_pose(_hand + "Arm", Quaternion.IDENTITY)
	_pose(_hand + "ForeArm", Quaternion.IDENTITY)
	_pose(_hand + "Hand", Quaternion.IDENTITY)
	# la main passe par-dessus le rail du haut, doigts sur le pont
	var tgt_local := Vector3(_face_z - 0.03, _rail_x - 0.015, 0.16)
	var tgt_w := _pivot.global_transform * tgt_local
	var pole_w := _root.global_transform.basis * Vector3(-0.5, -0.3, -0.8)
	_reach(tgt_w, pole_w)


func _pose(n: String, q: Quaternion, pos: Vector3 = Vector3.ZERO) -> void:
	var i: int = _ids.get(n, -1)
	if i < 0:
		return
	var r: Transform3D = _rest[n]
	_sk.set_bone_pose_rotation(i, r.basis.get_rotation_quaternion() * q)
	if pos != Vector3.ZERO:
		_sk.set_bone_pose_position(i, r.origin + pos)


func _reach(tgt_w: Vector3, pole_w: Vector3) -> void:
	var inv := _sk.global_transform.affine_inverse()
	var tg := inv * tgt_w
	var pole := inv.basis * pole_w
	var up: int = _ids[_hand + "Arm"]
	var fo: int = _ids[_hand + "ForeArm"]
	var ha: int = _ids[_hand + "Hand"]
	var s := _sk.get_bone_global_pose(up).origin
	var v := tg - s
	var d := clampf(v.length(), 0.08, _l1 + _l2 - 0.002)
	var dir := v.normalized()
	var a := (_l1 * _l1 - _l2 * _l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(_l1 * _l1 - a * a, 0.0))
	var perp := pole - dir * pole.dot(dir)
	perp = perp.normalized() if perp.length() > 0.001 else Vector3.UP
	var elbow := s + dir * a + perp * h
	_aim(up, fo, elbow)
	_aim(fo, ha, s + dir * d)


## Tourne l'os `bone` pour que (origine de child - origine de bone) pointe vers `want` (repère squelette).
func _aim(bone: int, child: int, want: Vector3) -> void:
	var g := _sk.get_bone_global_pose(bone)
	var c := _sk.get_bone_global_pose(child)
	var cur := (c.origin - g.origin).normalized()
	var wd := (want - g.origin).normalized()
	if cur.length() < 0.5 or wd.length() < 0.5:
		return
	var q := Quaternion(cur, wd)
	var nb := Basis(q) * g.basis.orthonormalized()
	var par := _sk.get_bone_parent(bone)
	var pb := _sk.get_bone_global_pose(par).basis.orthonormalized() if par >= 0 else Basis.IDENTITY
	_sk.set_bone_pose_rotation(bone, (pb.inverse() * nb).get_rotation_quaternion())
