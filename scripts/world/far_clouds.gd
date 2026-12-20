extends MeshInstance3D
## Bancs de nuages accrochés à la montagne lointaine de Hookoka (shaders/far_clouds.gdshader).
## Un seul maillage : chaque panneau = 4 sommets au même centre, le shader les tourne vers la
## caméra. Couleurs, couverture et vent recopiés du matériau du ciel toutes les 0,5 s, pour que
## ces nuages ressemblent à ceux du ciel derrière. Coupés avec le réglage "clouds".

var _sky_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _sun_wait := 0
var _far_mat: ShaderMaterial
var _t := 0.0

## Panneaux autour des sommets de la chaîne : centre (x, y, z) et taille (largeur, hauteur) en m.
## xf : placement de la montagne (2e montagne = même maillage tourné, voir terrain._add_far_twin).
func setup(far_c: Vector2, far_mat: ShaderMaterial, xf := Transform3D.IDENTITY) -> void:
	_far_mat = far_mat
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471 + int(absf(xf.origin.x))
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	# même axe que HK.far_height (chaîne tournée de 0,49 rad)
	var ax := Vector2(1.0, 0.0).rotated(-0.49)
	var ac := Vector2(0.0, 1.0).rotated(-0.49)
	for i in 16:
		var along := rng.randf_range(-0.85, 0.75) * 3900.0
		var across := rng.randf_range(-0.6, 0.6) * 1700.0
		var p := far_c + ax * along + ac * across
		var c := xf * Vector3(p.x, rng.randf_range(520.0, 760.0), p.y)
		var sz := Vector2(rng.randf_range(1300.0, 2600.0), rng.randf_range(380.0, 650.0))
		var b := verts.size()
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(c)
			uvs.append(k)
			uv2s.append(sz)
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/far_clouds.gdshader")
	m.surface_set_material(0, mat)
	mesh = m
	# tous les sommets sont aux centres : boîte élargie à la main
	var o := xf * Vector3(far_c.x, 0.0, far_c.y)
	custom_aabb = AABB(Vector3(o.x - 7000.0, 0.0, o.z - 7000.0), Vector3(14000.0, 1600.0, 14000.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sync()

func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		_sync()

func _find_sun() -> void:
	for n in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		var l := n as DirectionalLight3D
		if l.visible and l.sky_mode != DirectionalLight3D.SKY_MODE_SKY_ONLY:
			_sun = l
			return

func _find_sky() -> void:
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (we as WorldEnvironment).environment
		if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
			_sky_mat = env.sky.sky_material
			return

func _sync() -> void:
	if not is_inside_tree():
		return
	if _sky_mat == null:
		_find_sky()
	if _sun == null or not is_instance_valid(_sun):
		# recherche dans tout l'arbre : au plus toutes les 5 s
		_sun_wait -= 1
		if _sun_wait <= 0:
			_sun_wait = 10
			_find_sun()
	# direction du soleil pour les ombres portées de far_mountain.gdshader
	if _sun != null and _far_mat != null:
		_far_mat.set_shader_parameter("sun_dir", _sun.global_transform.basis.z)
	if mesh == null:
		return
	var mat := mesh.surface_get_material(0) as ShaderMaterial
	if mat == null:
		return
	var on := 1.0
	if _sky_mat != null:
		for k in ["cloud_lit", "cloud_shade", "cover", "clouds_on", "wind_dir"]:
			var v: Variant = _sky_mat.get_shader_parameter(k)
			if v != null:
				mat.set_shader_parameter(k, v)
				if _far_mat != null:
					_far_mat.set_shader_parameter(k, v)
		# brume des lointains = couleur de l'horizon du ciel
		var hzc: Variant = _sky_mat.get_shader_parameter("horizon")
		if hzc != null:
			mat.set_shader_parameter("haze_col", hzc)
			if _far_mat != null:
				_far_mat.set_shader_parameter("haze_col", hzc)
		var cs: Variant = _sky_mat.get_shader_parameter("cloud_speed")
		if cs != null:
			# le ciel reçoit 0,0004 * vent (m/s)
			mat.set_shader_parameter("wind_ms", float(cs) / 0.0004)
			if _far_mat != null:
				_far_mat.set_shader_parameter("wind_ms", float(cs) / 0.0004)
		var co: Variant = _sky_mat.get_shader_parameter("clouds_on")
		if co != null:
			on = float(co)
	visible = on > 0.5
