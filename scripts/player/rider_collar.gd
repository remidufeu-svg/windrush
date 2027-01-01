extends RefCounted
## Col de combinaison. remi 22 déc. : « la transition tête / cou est toujours buguée » ; 1er janv. 2027 :
## « rafistolage du cou horrible ». L'ancien col était un tube rond posé par-dessus : il coupait les épaules
## en dents de scie et laissait dépasser les vieux cols du corps et des têtes. Maintenant :
## - les restes de col et de cou du corps et des têtes ne sont plus dessinés (rider_skin : neck_cut) ;
## - une nappe continue, précalculée par tête (tools/rider_collar_bake.gd), part de la surface des épaules
##   et épouse le cou de la tête. Bas pesé comme la combi, haut comme le cou : elle suit la tête.
## Les cotes ci-dessous servent au précalcul ET au shader : si l'une change, relancer le précalcul.

const NODE := "RiderCollar"
const DIR := "res://assets/characters/custom/"
const O := Vector3(0.0, 1.530, -0.040)    # centre du cou (repos)
const BASE := Vector3(0.070, 0.090, 0.071) # rayon du bas du col : devant, côtés, dos
const SLOPE := 0.47                       # le haut du col descend vers l'avant, sous le menton
const TOP_FRONT := Vector2(1.510, 0.032)  # haut du col devant (y, z)
const LIFT := {"50": 0.003}               # cou de cette tête effiloché plus haut que les autres
static var _mesh := {}


## Rayon du bas du col ; c = cosinus de l'angle (1 = devant).
static func base_r(c: float) -> float:
	return lerpf(BASE.y, BASE.x if c > 0.0 else BASE.z, c * c)


static func top_y(z: float, id: String) -> float:
	return TOP_FRONT.x + SLOPE * (TOP_FRONT.y - z) + float(LIFT.get(id, 0.0))


## Coupe du vieux col dans rider_skin : 1 = corps, 2 = tête (mise à l'échelle z de la tête comprise).
static func set_cut(m: ShaderMaterial, part: int, id: String = "", xf: Transform3D = Transform3D.IDENTITY) -> void:
	m.set_shader_parameter("neck_cut", part)
	m.set_shader_parameter("neck_o", O)
	m.set_shader_parameter("neck_base", BASE)
	m.set_shader_parameter("neck_top", Vector2(top_y(0.0, id) - SLOPE * xf.origin.z, SLOPE * xf.basis.z.z))


## Pose le col à côté du corps, sur le même squelette ; col = couleur du haut de la combi.
static func ensure(body: MeshInstance3D, head: String, col: Color) -> void:
	if body == null or body.mesh == null:
		return
	var id := head.trim_prefix("Head_")
	if not _mesh.has(id):
		_mesh[id] = load(DIR + "collar_%s.res" % id)
	var par := body.get_parent()
	var mi := par.get_node_or_null(NODE) as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = NODE
		par.add_child(mi)
		mi.transform = body.transform
		mi.skin = body.skin
		mi.skeleton = body.skeleton
		mi.extra_cull_margin = 1.0
		var m := StandardMaterial3D.new()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.vertex_color_use_as_albedo = true   # couture du bas et ourlet plus sombres
		m.roughness = 0.8
		m.metallic_specular = 0.28
		m.normal_enabled = true
		m.normal_texture = load("res://assets/textures/gear/knit_n.jpg")
		m.normal_scale = 0.35
		m.uv1_scale = Vector3(16.0, 3.0, 1.0)
		mi.material_override = m
	mi.mesh = _mesh[id]
	# même ton que le haut de la combi (désaturé et assombri comme dans rider_skin)
	var l := col.get_luminance()
	(mi.material_override as StandardMaterial3D).albedo_color = Color(l, l, l).lerp(col, 0.85).darkened(0.1)
