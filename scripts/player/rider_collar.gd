extends RefCounted
## Col de combinaison (remi 22 déc. : « la transition tête / cou est toujours buguée, ça se
## mélange »). Le haut du col du corps Meshy est déchiqueté (triangles en dents de scie, restes
## de peau) et laisse un vide autour du cou de la tête. Un vrai col en néoprène lisse est posé
## par-dessus : bande qui part de la combi, monte un peu plus haut que le bord déchiqueté et se
## referme contre le cou par un bourrelet. Même squelette et mêmes poids que le corps.

const NODE := "RiderCollar"
const N := 56
# profil du col : (hauteur par rapport au haut du col COLLAR_Y, rayon autour de l'axe du cou).
# Évasé en bas pour se fondre dans les épaules, serré en haut, bourrelet roulé vers le cou.
const PROF: Array[Vector2] = [Vector2(-0.020, 0.099), Vector2(-0.008, 0.092), Vector2(0.007, 0.082),
	Vector2(0.022, 0.0770), Vector2(0.036, 0.0755), Vector2(0.042, 0.0735), Vector2(0.0435, 0.0690),
	Vector2(0.039, 0.0630), Vector2(0.028, 0.0580)]
static var _cache := {}


static func build(body: Mesh, cy: float) -> ArrayMesh:
	var key := body.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	var src := body.surface_get_arrays(0)
	var pv: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var sb: PackedInt32Array = src[Mesh.ARRAY_BONES]
	var sw: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
	var per := sb.size() / pv.size()
	# axe du cou : moignon de cou du corps, juste au-dessus du col
	var ids := PackedInt32Array()
	var c := Vector3.ZERO
	var cn := 0
	for v in pv.size():
		var p := pv[v]
		if p.y > cy - 0.04 and p.y < cy + 0.07 and absf(p.x) < 0.12:
			ids.append(v)
			if p.y > cy + 0.012 and p.y < cy + 0.052 and absf(p.x) < 0.1:
				c += p
				cn += 1
	if cn < 8:
		_cache[key] = null
		return null
	c /= float(cn)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if per == 8:
		st.set_skin_weight_count(SurfaceTool.SKIN_8_WEIGHTS)
	for j in PROF.size():
		for k in N + 1:
			var a := float(k % N) / N * TAU
			var rad: float = PROF[j].y
			var p := Vector3(c.x + cos(a) * rad, cy + PROF[j].x, c.z + sin(a) * rad)
			# poids : sommet du corps le plus proche (le col suit le cou comme la combi)
			var best := -1
			var bd := INF
			for v in ids:
				var d := pv[v].distance_squared_to(p)
				if d < bd:
					bd = d
					best = v
			st.set_bones(sb.slice(best * per, best * per + per))
			st.set_weights(sw.slice(best * per, best * per + per))
			st.set_uv(Vector2(float(k) / N, float(j) / (PROF.size() - 1)))
			st.add_vertex(p)
	for j in PROF.size() - 1:
		for k in N:
			var i0 := j * (N + 1) + k
			var i1 := i0 + N + 1
			st.add_index(i0); st.add_index(i1); st.add_index(i0 + 1)
			st.add_index(i0 + 1); st.add_index(i1); st.add_index(i1 + 1)
	st.generate_normals()
	var m := st.commit()
	_cache[key] = m
	return m


## Pose le col à côté du corps, sur le même squelette ; col = couleur du haut de la combi.
static func ensure(body: MeshInstance3D, cy: float, col: Color) -> void:
	if body == null or body.mesh == null:
		return
	var par := body.get_parent()
	var mi := par.get_node_or_null(NODE) as MeshInstance3D
	if mi == null:
		var mesh := build(body.mesh, cy)
		if mesh == null:
			return
		mi = MeshInstance3D.new()
		mi.name = NODE
		par.add_child(mi)
		mi.transform = body.transform
		mi.mesh = mesh
		mi.skin = body.skin
		mi.skeleton = body.skeleton
		mi.extra_cull_margin = 1.0
		var m := StandardMaterial3D.new()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		# maille mate (1er janv. 2027) : à 0,5 de rugosité le col brillait comme un tube en plastique
		m.roughness = 0.8
		m.metallic_specular = 0.28
		m.normal_enabled = true
		m.normal_texture = load("res://assets/textures/gear/knit_n.jpg")
		m.normal_scale = 0.5
		m.uv1_scale = Vector3(14.0, 3.0, 1.0)
		mi.material_override = m
	# néoprène lisse (glideskin), un ton plus sombre que le tissu de la combi
	(mi.material_override as StandardMaterial3D).albedo_color = col.darkened(0.45)
