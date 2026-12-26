extends RefCounted
## Végétation précalculée (Bretagne, Port Gwen) : passage net et opaque d'un niveau de détail à l'autre.
## Les cartes ont été enregistrées avec le fondu transparent du moteur, par cellule de 128 à 256 m. Pendant ce
## fondu les arbres n'écrivent plus la profondeur : troncs visibles à travers les buissons, feuilles du fond
## dessinées devant, teintes et ombres qui sautent, et un trou entre les niveaux 0 et 1.
## Ici chaque arbre change de niveau à SA distance, par tramage (shaders/veg_lod.gdshaderinc), et les deux
## niveaux partagent la même bande : il y en a toujours un, et un seul, par pixel.
## À appeler avant porz_stream.setup (qui lit les plages de visibilité). Sans class_name.

const GROUPS := ["Pins", "Feuillus", "Masses", "Ajoncs", "Oyats", "Fourres"]
const HALF := 6.0         # demi-bande du passage entre deux niveaux (m) : court, le tramage ne se voit qu'un instant
const HALF_FAR := 80.0    # demi-bande de la disparition au loin (m)
const SLACK := 10.0       # marge de la plage de la cellule (m)
const SH_BARK := preload("res://shaders/tree_bark.gdshader")

static func apply(scene: Node) -> void:
	var barks := {}     # StandardMaterial3D -> ShaderMaterial
	for g: String in GROUPS:
		var root := scene.get_node_or_null(g)
		if root == null:
			continue
		var layers: Array = []
		var ends := {}   # préfixe de la couche (Pins, Chenes...) -> {niveau : fin de portée}
		for c in root.get_children():
			var m := c as MultiMeshInstance3D
			if m == null or m.multimesh == null or m.multimesh.mesh == null:
				continue
			var nm := String(m.name)
			var at := nm.rfind("_L")
			if at < 0:
				continue
			var lod := int(nm.substr(at + 2, 1))
			var tag := nm.get_slice("_", 0)
			layers.append([m, tag, lod])
			if not ends.has(tag):
				ends[tag] = {}
			ends[tag][lod] = m.visibility_range_end
		for l: Array in layers:
			var e: Dictionary = ends[l[1]]
			var lod: int = l[2]
			var r := Vector4(0.0, HALF, float(e[lod]), HALF if e.has(lod + 1) else HALF_FAR)
			if lod > 0 and e.has(lod - 1):
				r.x = float(e[lod - 1])
			_layer(l[0], r, barks)

static func _layer(m: MultiMeshInstance3D, r: Vector4, barks: Dictionary) -> void:
	var mm := m.multimesh
	var mesh := mm.mesh as ArrayMesh
	for i in mesh.get_surface_count():
		var old := mesh.surface_get_material(i) as StandardMaterial3D
		if old != null:
			if not barks.has(old):
				barks[old] = _bark(old)
			mesh.surface_set_material(i, barks[old])
	# plage de chaque arbre, dans les données propres à l'instance
	var n := mm.instance_count
	var xf: Array[Transform3D] = []
	var box := AABB()
	var mb := mesh.get_aabb()
	for i in n:
		xf.append(mm.get_instance_transform(i))
		box = xf[i] * mb if i == 0 else box.merge(xf[i] * mb)
	mm.instance_count = 0
	mm.use_custom_data = true
	mm.instance_count = n
	var custom := Color(r.x, r.y, r.z, r.w)
	var far := 0.0       # arbre le plus éloigné du centre de la cellule (point de mesure du moteur)
	for i in n:
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_custom_data(i, custom)
		far = maxf(far, xf[i].origin.distance_to(box.get_center()))
	# la cellule reste affichée tant qu'un de ses arbres peut l'être
	m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	m.visibility_range_begin = maxf(0.0, r.x - r.y - far - SLACK) if r.x > 0.0 else 0.0
	m.visibility_range_end = r.z + r.w + far + SLACK
	m.visibility_range_begin_margin = 0.0
	m.visibility_range_end_margin = 0.0

static func _bark(old: StandardMaterial3D) -> ShaderMaterial:
	var s := ShaderMaterial.new()
	s.shader = SH_BARK
	s.set_shader_parameter("albedo_color", old.albedo_color)
	s.set_shader_parameter("roughness", old.roughness)
	s.set_shader_parameter("metallic_specular", old.metallic_specular)
	s.set_shader_parameter("normal_scale", old.normal_scale)
	s.set_shader_parameter("tex_c", old.albedo_texture)
	s.set_shader_parameter("tex_n", old.normal_texture)
	s.set_shader_parameter("tex_r", old.roughness_texture)
	return s
