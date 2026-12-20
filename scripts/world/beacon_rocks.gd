extends RefCounted
## Rochers scannés (Poly Haven, CC0) sous la tourelle sur rocher : amas de blocs posés dans le
## repère de la balise (origine = sommet du rocher d'origine, mer à ROCK_WL = -1,25).
## Matériau : shaders/beacon_rock.gdshader (granit rose, pied mouillé, balanes, algues séchées).

const DIR := "res://rocks/%s/lod1.glb"   # rochers_scans_b (décimés)
const TEXD := "res://rocks/%s/%s.jpg"
const ALG := "res://assets/textures/algae/Moss001_%s.jpg"
# [scan, x, z, hauteur m, rotation y, bas y]
const SPEC := [
	["namaqualand_boulder_04", 0.0, 0.0, 5.4, 0.4, -2.2],
	["namaqualand_boulder_03", 2.9, 0.9, 2.3, 2.6, -2.0],
	["namaqualand_boulder_06", -2.7, 1.3, 2.0, 1.1, -2.0],
	["namaqualand_boulder_05", 0.9, 3.0, 1.7, 0.2, -2.0],
	["namaqualand_boulder_03", -1.4, -2.8, 1.8, 4.0, -2.0],
	["namaqualand_boulder_05", 2.2, -2.3, 1.3, 5.0, -2.0],
]
static var _protos := {}
static var _alg: Array = []

static func _tex(p: String) -> Texture2D:
	if ResourceLoader.exists(p):
		return load(p)
	return null

static func _proto(id: String) -> Dictionary:
	if _protos.has(id):
		return _protos[id]
	var scene: Node = (load(DIR % id) as PackedScene).instantiate()
	var mat: ShaderMaterial = null
	var aabb := AABB()
	var first := true
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var ab: AABB = m.transform * m.get_aabb()
		aabb = ab if first else aabb.merge(ab)
		first = false
		if mat == null:
			mat = ShaderMaterial.new()
			mat.shader = load("res://shaders/beacon_rock.gdshader")
			if _alg.is_empty():
				_alg = [_tex(ALG % "Color"), _tex(ALG % "NormalGL")]
			mat.set_shader_parameter("alg_albedo", _alg[0])
			mat.set_shader_parameter("alg_normal", _alg[1])
			mat.set_shader_parameter("use_alg", _alg[0] != null)
			mat.set_shader_parameter("tex_albedo", load(TEXD % [id, "diff"]))
			mat.set_shader_parameter("tex_normal", load(TEXD % [id, "nor"]))
			mat.set_shader_parameter("tex_arm", load(TEXD % [id, "arm"]))
		m.material_override = mat
	_protos[id] = {"scene": scene, "aabb": aabb}
	return _protos[id]

## Ajoute l'amas sous `parent` (repère de la balise). sea = altitude de la mer dans ce repère.
static func add_to(parent: Node3D, sea := -1.25) -> void:
	for s in SPEC:
		var p := _proto(s[0])
		var ab: AABB = p.aabb
		var sc := float(s[3]) / maxf(ab.size.y, 0.01)
		var n: Node3D = (p.scene as Node).duplicate()
		var holder := Node3D.new()
		holder.name = "Rocher_" + str(s[0])
		holder.position = Vector3(s[1], float(s[5]) - ab.position.y * sc, s[2])
		holder.rotation.y = s[4]
		holder.scale = Vector3.ONE * sc
		# centre le bloc sur sa position
		n.position = Vector3(-(ab.position.x + ab.size.x * 0.5), 0.0, -(ab.position.z + ab.size.z * 0.5))
		holder.add_child(n)
		parent.add_child(holder)
		for mi in holder.find_children("*", "MeshInstance3D", true, false):
			(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
