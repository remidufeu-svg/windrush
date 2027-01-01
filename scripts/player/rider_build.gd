extends RefCounted
## Carrure du planchiste (remi 1er janv. 2027 : « même allure pour tout le monde »). Les os sont épaissis ou
## affinés en travers seulement, par les bind poses du Skin : aucune longueur ne change, donc ni la pose, ni
## les pieds, ni les mains sur le wishbone. Ne coûte rien à l'affichage. Poignets, mains, chevilles, pieds et
## cou gardent leur taille (raccords avec les mains, le col et les têtes).
## Pas de class_name : const RiderBuild = preload("res://scripts/player/rider_build.gd").

const BUILDS := [
	{"id": "normal", "label": "NORMALE"},
	{"id": "sec", "label": "FINE"},
	{"id": "costaud", "label": "MUSCLÉE"},
	{"id": "solide", "label": "RONDE"},
]
## Écarts à 1 : bras, jambes, poitrine (largeur, épaisseur), taille, ventre (vers l'avant), bassin.
const K := {
	"normal": {},
	"sec": {"arm": -0.16, "leg": -0.13, "cx": -0.08, "cz": -0.10, "waist": -0.08, "belly": -0.08, "hip": -0.05},
	"costaud": {"arm": 0.24, "leg": 0.14, "cx": 0.10, "cz": 0.16, "waist": 0.01, "belly": 0.0, "hip": 0.03},
	"solide": {"arm": 0.13, "leg": 0.13, "cx": 0.07, "cz": 0.10, "waist": 0.15, "belly": 0.34, "hip": 0.08},
}
const BACK_Z := -0.10       # le ventre pousse vers l'avant, le dos ne bouge pas


static func _k(lk: Dictionary, key: String) -> float:
	var d: Dictionary = K.get(str(lk.get("build", "normal")), {})
	return float(d.get(key, 0.0)) * clampf(float(lk.get("build_k", 1.0)), 0.0, 1.3)


## Échelle du harnais pour qu'il reste par-dessus la combi (autour du centre du bassin).
static func harness_fit(lk: Dictionary) -> Vector3:
	return Vector3(1.0 + maxf(_k(lk, "hip"), _k(lk, "waist") * 0.8), 1.0, 1.0 + maxf(_k(lk, "belly") * 0.4, _k(lk, "hip")))


static func _scale_at(c: Vector3, s: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(s), c - s * c)


static func _bone_xf(nm: String, o: Vector3, lk: Dictionary) -> Transform3D:
	var b := nm.trim_prefix("Left").trim_prefix("Right")
	var a := _k(lk, "arm")
	var l := _k(lk, "leg")
	match b:
		"Arm":
			return _scale_at(o, Vector3(1.0, 1.0 + a, 1.0 + a))
		"ForeArm":
			return _scale_at(o, Vector3(1.0, 1.0 + a * 0.8, 1.0 + a * 0.8))
		"ForeArmTwist1":
			return _scale_at(o, Vector3(1.0, 1.0 + a * 0.55, 1.0 + a * 0.55))
		"ForeArmTwist2":
			return _scale_at(o, Vector3(1.0, 1.0 + a * 0.25, 1.0 + a * 0.25))
		"UpLeg":
			return _scale_at(o, Vector3(1.0 + l, 1.0, 1.0 + l))
		"Leg":
			return _scale_at(o, Vector3(1.0 + l * 0.7, 1.0, 1.0 + l * 0.7))
		"Shoulder":
			return _scale_at(o, Vector3(1.0, 1.0 + a * 0.4, 1.0 + _k(lk, "cz") * 0.7))
		"Spine":
			return _scale_at(Vector3(0.0, 0.0, o.z), Vector3(1.0 + _k(lk, "cx"), 1.0, 1.0 + _k(lk, "cz")))
		"Spine01":
			return _scale_at(Vector3(0.0, 0.0, BACK_Z), Vector3(1.0 + (_k(lk, "cx") + _k(lk, "waist")) * 0.5, 1.0, 1.0 + maxf(_k(lk, "belly") * 0.8, _k(lk, "cz") * 0.5) + minf(_k(lk, "belly"), 0.0)))
		"Spine02":
			return _scale_at(Vector3(0.0, 0.0, BACK_Z), Vector3(1.0 + _k(lk, "waist"), 1.0, 1.0 + _k(lk, "belly")))
		"Hips":
			return _scale_at(Vector3(0.0, 0.0, o.z), Vector3(1.0 + _k(lk, "hip"), 1.0, 1.0 + _k(lk, "hip")))
	return Transform3D.IDENTITY


## Applique la carrure au corps, au col et au gilet (mêmes os).
static func apply(body: MeshInstance3D, sk: Skeleton3D, lk: Dictionary) -> void:
	if body == null or body.skin == null or sk == null:
		return
	if not body.has_meta("skin0"):
		if str(lk.get("build", "normal")) == "normal":
			return
		body.set_meta("skin0", body.skin)
	var s0 := body.get_meta("skin0") as Skin
	var s := s0.duplicate() as Skin
	for i in s.get_bind_count():
		var nm := str(s.get_bind_name(i))
		if nm == "":
			nm = sk.get_bone_name(s.get_bind_bone(i))
		# l'attache est l'inverse de la pose de repos : son inverse donne l'articulation
		s.set_bind_pose(i, s0.get_bind_pose(i) * _bone_xf(nm, s0.get_bind_pose(i).affine_inverse().origin, lk))
	body.skin = s
	for n in ["RiderCollar", "ImpactVest"]:
		var mi := body.get_parent().get_node_or_null(n) as MeshInstance3D
		if mi != null:
			mi.skin = s
