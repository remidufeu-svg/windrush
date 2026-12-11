class_name Ocean
extends MeshInstance3D
## Mer : maillage polaire centré sur la caméra (dense près de la planche, lâche à l'horizon),
## déplacé par shaders/ocean.gdshader. Les paramètres des vagues viennent de WaveField.

var mat: ShaderMaterial
var waves: WaveField
var terrain: Terrain
var wind: Wind
var _detail := -1

func setup(p_waves: WaveField, p_terrain: Terrain, p_wind: Wind) -> void:
	waves = p_waves
	terrain = p_terrain
	wind = p_wind
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/ocean.gdshader")
	# la mer passe en premier parmi les transparents : voile monofilm, sillage et gerbes par-dessus
	mat.render_priority = -100
	mat.set_shader_parameter("depth_tex", terrain.depth_tex)
	var r := terrain.depth_rect()
	mat.set_shader_parameter("depth_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	mat.set_shader_parameter("gust_tex", wind.tex)
	mat.set_shader_parameter("gust_tile", Wind.TILE)
	mat.set_shader_parameter("micro_a", _normal_noise(1, 0.02, 256))
	mat.set_shader_parameter("micro_b", _normal_noise(2, 0.05, 256))
	mat.set_shader_parameter("foam_tex", _foam_noise())
	mat.set_shader_parameter("lace_tex", _lace_noise())
	mat.set_shader_parameter("smooth_tex", _smooth_noise())
	# récifs : la houle y déferle (écume calculée dans le shader)
	var rf := PackedVector4Array()
	for reef: Vector4 in Terrain.REEFS:
		rf.append(reef)
	while rf.size() < 4:
		rf.append(Vector4(0, 0, 0, 0))
	mat.set_shader_parameter("reefs", rf)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	build_mesh(int(Settings.get_q("ocean_detail")))
	apply_settings()
	update_waves()

func _normal_noise(seed: int, freq: float, size: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = freq
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = 6.0
	t.generate_mipmaps = true
	t.noise = n
	return t

func _foam_noise() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = 9
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = 0.035
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.normalize = true
	t.noise = n
	return t

## Réseau de bulles fin : cellules dont les bords forment la dentelle de l'écume.
func _lace_noise() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = 31
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = 0.07
	n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.cellular_jitter = 1.0
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.normalize = true
	t.noise = n
	return t

## Bruit doux (sans cellules) : déformation des motifs et traits de vent.
func _smooth_noise() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = 77
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 4
	n.fractal_gain = 0.5
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.normalize = true
	t.noise = n
	return t

## Chute du rider : l'écume apparaît dans la mer elle-même (pas de gerbe en particules).
var _splashes := PackedVector4Array([Vector4(0, 0, -100, 0), Vector4(0, 0, -100, 0)])
var _splash_i := 0
var _t := 0.0

func add_splash(x: float, z: float, force: float) -> void:
	_splashes[_splash_i] = Vector4(x, z, _t, clampf(force, 0.0, 1.0))
	_splash_i = (_splash_i + 1) % _splashes.size()
	mat.set_shader_parameter("splashes", _splashes)

## Sillage de la planche : points de la trace (x, z, âge, force), le plus récent en premier.
func set_wake(pts: PackedVector4Array) -> void:
	var a := pts.duplicate()
	var n := a.size()
	while a.size() < 24:
		a.append(Vector4(0, 0, 100, 0))
	mat.set_shader_parameter("wake_pts", a)
	mat.set_shader_parameter("wake_n", n)

## Traînées d'écume des IA : pts = 5 x 10 Vector4 (x, z, âge, force), box = 5 Vector4 (cx, cz, rayon, nb).
func set_ai_trails(pts: PackedVector4Array, box: PackedVector4Array) -> void:
	mat.set_shader_parameter("ai_tr", pts)
	mat.set_shader_parameter("ai_tr_box", box)

func build_mesh(detail: int) -> void:
	detail = clampi(detail, 0, 2)
	if detail == _detail:
		return
	_detail = detail
	var segs: int = [72, 120, 180][detail]
	var step0: float = [0.9, 0.55, 0.35][detail]
	var growth: float = [0.085, 0.062, 0.048][detail]
	var radii := PackedFloat32Array([0.0])
	var r := 0.0
	while r < 4500.0:
		r += maxf(step0, r * growth)
		radii.append(r)
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	for ri in range(1, radii.size()):
		for s in segs:
			var a := TAU * float(s) / float(segs)
			verts.append(Vector3(cos(a) * radii[ri], 0.0, sin(a) * radii[ri]))
	for s in segs:
		# sens horaire vu du dessus = face avant pour Godot
		idx.append_array([0, 1 + s, 1 + (s + 1) % segs])
	for ri in range(1, radii.size() - 1):
		var base0 := 1 + (ri - 1) * segs
		var base1 := 1 + ri * segs
		for s in segs:
			var s1 := (s + 1) % segs
			idx.append_array([base0 + s, base1 + s, base0 + s1, base0 + s1, base1 + s, base1 + s1])
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	norms.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat)
	m.custom_aabb = AABB(Vector3(-4600, -20, -4600), Vector3(9200, 40, 9200))
	mesh = m

func update_waves() -> void:
	mat.set_shader_parameter("wave_a", waves.a_list)
	mat.set_shader_parameter("wave_b", waves.b_list)
	mat.set_shader_parameter("sea_dir", waves.sea_dir)
	mat.set_shader_parameter("giga", waves.giga)
	mat.set_shader_parameter("wind_dir", Settings.wind_to_dir())
	mat.set_shader_parameter("wind_ms", Settings.wind_ms())
	mat.set_shader_parameter("gust_amount", Settings.gust_pct / 100.0)

func apply_settings() -> void:
	build_mesh(int(Settings.get_q("ocean_detail")))
	mat.set_shader_parameter("foam_on", 1.0 if Settings.get_q("ocean_foam") else 0.0)
	mat.set_shader_parameter("sss_on", 1.0 if Settings.get_q("ocean_sss") else 0.0)
	mat.set_shader_parameter("micro_on", 1.0 if Settings.get_q("ocean_micro") else 0.0)
	mat.set_shader_parameter("refr_on", 1.0 if Settings.get_q("ocean_refraction") else 0.0)
	mat.set_shader_parameter("gust_on", 1.0 if Settings.get_q("gust_patches") else 0.0)
	mat.set_shader_parameter("shore_on", 1.0 if Settings.get_q("shore_waves") else 0.0)
	mat.set_shader_parameter("ssr_on", 1.0 if Settings.q.get("ocean_ssr", false) else 0.0)
	mat.set_shader_parameter("curl_on", 1.0 if Settings.q.get("breakers_3d", true) else 0.0)

func tick(cam_pos: Vector3, t: float, sun_dir: Vector3) -> void:
	# pas d'accrochage à une grille : le maillage radial ne tombe jamais sur les mêmes points
	# des vagues, chaque saut de 2 m faisait sauter toute la mer (impression de mer à 2 fps)
	global_position = Vector3(cam_pos.x, 0.0, cam_pos.z)
	_t = t
	mat.set_shader_parameter("time_s", t)
	mat.set_shader_parameter("cam_center", cam_pos)
	mat.set_shader_parameter("gust_offset", wind.offset())
	mat.set_shader_parameter("sun_dir", sun_dir)

## Reflet de la voile et du rider du joueur (rayon réfléchi analytique dans ocean.gdshader)
## et force du soleil pour les pointes des vaguelettes. Appelé chaque image par main.
func update_rig_reflect(pl: Node3D, sky: SkyEnv) -> void:
	if sky != null and sky.sun != null:
		var e := clampf((sky.sun.light_energy - 0.95) / 0.6, 0.0, 1.0)
		var sk := clampf(1.0 - sky.dark * 1.3, 0.0, 1.0) * (0.35 + 0.65 * e)
		if not sky.sun.visible:
			sk = 0.0
		mat.set_shader_parameter("sun_k", sk)
	var rig = pl.get("rig") if pl != null else null
	var on: bool = pl != null and pl.is_visible_in_tree() and rig != null and rig.is_visible_in_tree() \
		and Settings.q.get("rig_reflect", true) and Settings.get_q("ocean_refraction")
	mat.set_shader_parameter("rf_on", 1.0 if on else 0.0)
	if not on:
		return
	mat.set_shader_parameter("rf_tri", rig.sail_tri())
	mat.set_shader_parameter("rf_tex", rig.sail_texture())
	var rd = pl.get("rider")
	var feet := pl.global_position + Vector3(0, 0.15, 0)
	if rd != null and rd.is_visible_in_tree() and rd.has_method("head_global"):
		mat.set_shader_parameter("rf_feet", feet)
		mat.set_shader_parameter("rf_head", rd.head_global())
	else:
		# pas de corps : capsule envoyée loin sous l'eau
		mat.set_shader_parameter("rf_feet", feet - Vector3(0, 100, 0))
		mat.set_shader_parameter("rf_head", feet - Vector3(0, 99, 0))
	if sky != null and sky.sun != null and sky.env != null:
		var amb := Color(0.5, 0.55, 0.6) * sky.env.ambient_light_energy
		var sun_c := sky.sun.light_color * (sky.sun.light_energy * 0.35 if sky.sun.visible else 0.0)
		mat.set_shader_parameter("rf_lit", Color(amb.r + sun_c.r, amb.g + sun_c.g, amb.b + sun_c.b))
