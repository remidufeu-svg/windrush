class_name Ocean
extends MeshInstance3D
## Mer : maillage polaire centré sur la caméra (dense près de la planche, lâche à l'horizon),
## déplacé par shaders/ocean.gdshader. Les paramètres des vagues viennent de WaveField.

var mat: ShaderMaterial
var waves: WaveField
var terrain: Terrain
var wind: Wind
var _detail := -1
var _dof := false   # flou de profondeur actif : le fond doit rester dans le tampon de profondeur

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
	# Dakala : lagon sans houle, eau claire ; Atlantique plus bleu que la Manche
	if terrain.lagoon_tex != null:
		mat.set_shader_parameter("lagoon_tex", terrain.lagoon_tex)
		mat.set_shader_parameter("lagoon_on", 1.0)
		mat.set_shader_parameter("deep_col", Color(0.006, 0.04, 0.085))
		mat.set_shader_parameter("mid_col", Color(0.012, 0.1, 0.15))
		mat.set_shader_parameter("shallow_col", Color(0.07, 0.45, 0.47))
		mat.set_shader_parameter("inscatter", Color(0.02, 0.22, 0.34))
		mat.set_shader_parameter("sss_col", Color(0.05, 0.32, 0.32))
	# Hookoka : Pacifique bleu profond et éclatant, turquoise sur le récif ; la houle casse
	# sur toute la barrière (écume selon la profondeur, uniforme reef_line_on)
	if Terrain.is_hookoka():
		mat.set_shader_parameter("deep_col", Color(0.004, 0.03, 0.12))
		mat.set_shader_parameter("mid_col", Color(0.01, 0.08, 0.2))
		mat.set_shader_parameter("shallow_col", Color(0.05, 0.36, 0.46))
		mat.set_shader_parameter("inscatter", Color(0.02, 0.17, 0.36))
		mat.set_shader_parameter("sss_col", Color(0.04, 0.34, 0.42))
		mat.set_shader_parameter("reef_line_on", 1.0)
		if terrain.reef_tex != null:
			mat.set_shader_parameter("reef_tex", terrain.reef_tex)
	if Terrain.is_porz():
		# Manche bretonne : bleu profond et sombre au large, transparent sur les petits fonds
		mat.set_shader_parameter("deep_col", Color(0.005, 0.022, 0.052))
		mat.set_shader_parameter("mid_col", Color(0.009, 0.04, 0.085))
		mat.set_shader_parameter("shallow_col", Color(0.04, 0.15, 0.22))
		mat.set_shader_parameter("inscatter", Color(0.02, 0.085, 0.16))
		mat.set_shader_parameter("sss_col", Color(0.03, 0.12, 0.18))
		mat.set_shader_parameter("absorb", Vector3(0.7, 0.24, 0.17))
		mat.set_shader_parameter("shore_rough", 1.0)
		mat.set_shader_parameter("scum_k", 1.0)   # écume jaunâtre sous le vent, au fond des criques
		_set_boat_shadows(Terrain.PG.boat_shadows())
	if Terrain.is_bretagne():
		var bassins: Array[Vector4] = Terrain.PG_BRETAGNE.port_basins()
		mat.set_shader_parameter("port_a", bassins[0])
		mat.set_shader_parameter("port_b", bassins[1])
		mat.set_shader_parameter("port_p", Vector3(WaveField.PORT_FADE, WaveField.PORT_SWELL, WaveField.PORT_CHOP))
	mat.set_shader_parameter("gust_tex", wind.tex)
	mat.set_shader_parameter("gust_tile", Wind.TILE)
	# 16 déc. (photoréalisme) : rides et vagues de vent issues d'un spectre de mer (FFT,
	# assets/textures/ocean, générées par tools/gen_ocean_tex.py) ; repli : bruit simplex
	mat.set_shader_parameter("micro_a", _wave_tex("wave_n_a", 1, 0.02))
	mat.set_shader_parameter("micro_b", _wave_tex("wave_n_b", 2, 0.05))
	if Terrain.is_bretagne():
		Terrain.PG_BRETAGNE.BaseSousMarine.ombre_mer(mat)
	mat.set_shader_parameter("foam_mat", load("res://assets/textures/ocean/ecume.png"))
	mat.set_shader_parameter("foam_tex", _foam_noise())
	mat.set_shader_parameter("lace_tex", _lace_noise())
	mat.set_shader_parameter("smooth_tex", _smooth_noise())
	# récifs : la houle y déferle (écume calculée dans le shader)
	var rf := PackedVector4Array()
	for reef: Vector4 in Terrain.reefs():
		rf.append(reef)
	while rf.size() < 4:
		rf.append(Vector4(0, 0, 0, 0))
	mat.set_shader_parameter("reefs", rf)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	build_mesh(int(Settings.get_q("ocean_detail")))
	apply_settings()
	update_waves()

## Accueil (remi 17 déc. : "de la couleur, mer BLEUE") : eau plus claire et plus bleue le temps du
## menu ; les couleurs du jeu sont mémorisées puis rendues en quittant l'accueil.
const MENU_SEA := {
	"deep_col": Color(0.015, 0.1, 0.2), "mid_col": Color(0.04, 0.2, 0.32), "shallow_col": Color(0.12, 0.4, 0.46),
	"inscatter": Color(0.06, 0.26, 0.4), "sss_col": Color(0.07, 0.3, 0.4),
}
var _menu_saved := {}

func set_menu_tint(on: bool) -> void:
	if mat == null:
		return
	if on:
		if _menu_saved.is_empty():
			for k: String in MENU_SEA:
				_menu_saved[k] = mat.get_shader_parameter(k)
		for k: String in MENU_SEA:
			mat.set_shader_parameter(k, MENU_SEA[k])
	elif not _menu_saved.is_empty():
		for k: String in _menu_saved:
			mat.set_shader_parameter(k, _menu_saved[k])
		_menu_saved = {}

## Texture de mer sur disque (normales de vagues ou écume à bulles) ; sinon bruit équivalent.
func _wave_tex(nm: String, sd: int, freq: float) -> Texture2D:
	var p := "res://assets/textures/ocean/%s.png" % nm
	if ResourceLoader.exists(p):
		return load(p)
	return _normal_noise(sd, freq, 256) if sd >= 0 else null

func _normal_noise(sd: int, freq: float, size: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = sd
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

## Impact d'un dauphin : cratère, ronds dans l'eau (relief) et tache d'écume. 8 à la fois, à part des
## deux taches du rider ; ring_box évite tout calcul dans le shader loin des impacts ou sans impact.
const RING_LIFE := 9.0
var _rings: Array[Vector4] = []

func add_ring_splash(x: float, z: float, force: float) -> void:
	_rings.append(Vector4(x, z, _t, clampf(force, 0.0, 1.0)))
	if _rings.size() > 8:
		_rings.pop_front()
	_write_rings()

func _write_rings() -> void:
	var c := Vector2.ZERO
	var a := PackedVector4Array()
	for r in _rings:
		c += Vector2(r.x, r.y) / float(_rings.size())
		a.append(r)
	var rad := 0.0
	for r in _rings:
		rad = maxf(rad, c.distance_to(Vector2(r.x, r.y)) + 22.0)   # 22 m : portée du train de vagues
	while a.size() < 8:
		a.append(Vector4.ZERO)
	mat.set_shader_parameter("ring_sp", a)
	mat.set_shader_parameter("ring_box", Vector4(c.x, c.y, rad, _rings.size()))

## Chute du rider : l'écume apparaît dans la mer elle-même (pas de gerbe en particules).
var _splashes := PackedVector4Array([Vector4(0, 0, -100, 0), Vector4(0, 0, -100, 0)])
var _splash_i := 0
var _t := 0.0

func add_splash(x: float, z: float, force: float) -> void:
	_splashes[_splash_i] = Vector4(x, z, _t, clampf(force, 0.0, 1.0))
	_splash_i = (_splash_i + 1) % _splashes.size()
	mat.set_shader_parameter("splashes", _splashes)

## Sillage de la planche : points de la trace (x, z monde, âge, force) et distance parcourue à chaque
## point (m), le plus récent en premier.
func set_wake(pts: PackedVector4Array, s: PackedFloat32Array) -> void:
	var a := pts.duplicate()
	var sa := s.duplicate()
	var n := a.size()
	while a.size() < 24:
		a.append(Vector4(0, 0, 100, 0))
	sa.resize(24)
	mat.set_shader_parameter("wake_pts", a)
	mat.set_shader_parameter("wake_s", sa)
	mat.set_shader_parameter("wake_n", n)

## Traînées des autres planchistes (rider_trails.gd) : 12 x 20 points (x, z monde, âge, force), distance
## parcourue à chaque point, boîtes (cx, cz, rayon, nombre de points).
func set_ai_trails(pts: PackedVector4Array, s: PackedFloat32Array, box: PackedVector4Array) -> void:
	mat.set_shader_parameter("ai_tr", pts)
	mat.set_shader_parameter("ai_tr_s", s)
	mat.set_shader_parameter("ai_tr_box", box)

func build_mesh(detail: int) -> void:
	detail = clampi(detail, 0, 2)
	if detail == _detail:
		return
	_detail = detail
	var segs: int = [72, 120, 180][detail]
	var step0: float = [0.9, 0.55, 0.35][detail]
	var growth: float = [0.085, 0.062, 0.048][detail]
	# écart entre sommets, pour que le shader efface les vagues trop courtes pour le maillage
	mat.set_shader_parameter("mesh_k", maxf(growth, TAU / float(segs)))
	mat.set_shader_parameter("mesh_s0", step0)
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
	mat.set_shader_parameter("sz_a", waves.sz_a)
	mat.set_shader_parameter("sz_t0", waves.sz_t0)
	mat.set_shader_parameter("sz_t1", waves.sz_t1)
	mat.set_shader_parameter("sz_p", waves.sz_p)
	mat.set_shader_parameter("sea_dir", waves.sea_dir)
	mat.set_shader_parameter("giga", waves.giga)
	mat.set_shader_parameter("rage", waves.rage)
	mat.set_shader_parameter("wind_dir", Settings.wind_to_dir())
	mat.set_shader_parameter("wind_ms", Settings.wind_ms())
	mat.set_shader_parameter("gust_amount", Settings.gust_pct / 100.0)
	# perfs : fond invisible sous l'eau -> rendu simplifié du terrain (marge : groupes de vagues et
	# vagues de bord peuvent dépasser la somme des amplitudes de 60 %)
	if terrain and terrain.material:
		var amp := 0.0
		for a: Vector4 in waves.a_list:
			amp += maxf(a.w, 0.0)
		amp += waves.sz_t0.w + waves.sz_t1.w
		terrain.material.set_shader_parameter("deep_cut", -1000.0 if waves.giga > 0.0 else -(amp * 1.6 + 2.5))
		# 22 déc. (remi : le fond marin ne se voit jamais) : Port Gwen, sous cette hauteur l'eau est opaque
		# (transparence < 0,2 %, voir ocean.gdshader) : le fond n'est plus dessiné du tout (discard dans
		# terrain_porz.gdshader). Coupé en houle géante et quand un flou de profondeur est actif.
		if Terrain.is_porz():
			terrain.material.set_shader_parameter("deep_drop", -1000.0 if (waves.giga > 0.0 or _dof) else -(amp * 1.6 + 5.0))
			if Terrain.is_bretagne():   # falaises en volume : second matériau du relief
				var mf: ShaderMaterial = load("res://maps/bretagne/bretagne_falaises.tres")
				for k in ["deep_cut", "deep_drop"]:
					mf.set_shader_parameter(k, terrain.material.get_shader_parameter(k))

## Flou de profondeur (accueil, Ciné Studio) : il lit le tampon de profondeur, le fond y reste alors.
func _dof_active() -> bool:
	if not is_inside_tree():
		return false
	var cam := get_viewport().get_camera_3d()
	var at: CameraAttributes = cam.attributes if cam != null else null
	if at == null:
		at = get_world_3d().camera_attributes
	var pr := at as CameraAttributesPractical
	return pr != null and (pr.dof_blur_far_enabled or pr.dof_blur_near_enabled)

func apply_settings() -> void:
	build_mesh(int(Settings.get_q("ocean_detail")))
	mat.set_shader_parameter("foam_on", 1.0 if Settings.get_q("ocean_foam") else 0.0)
	mat.set_shader_parameter("wake_chaos", clampf(float(Settings.q.get("wake_chaos", 1.0)), 0.0, 2.0))
	mat.set_shader_parameter("sss_on", 1.0 if Settings.get_q("ocean_sss") else 0.0)
	mat.set_shader_parameter("micro_on", 1.0 if Settings.get_q("ocean_micro") else 0.0)
	mat.set_shader_parameter("refr_on", 1.0 if Settings.get_q("ocean_refraction") else 0.0)
	mat.set_shader_parameter("gust_on", 1.0 if Settings.get_q("gust_patches") else 0.0)
	mat.set_shader_parameter("ssr_on", 1.0 if Settings.qv("ocean_ssr", false) else 0.0)
	mat.set_shader_parameter("ssr_dist", 300.0)
	if Terrain.is_porz() and Settings.get_q("ocean_refraction"):
		# Porz Gwenn : les îles se reflètent dans l'eau jusqu'à 1,8 km
		mat.set_shader_parameter("ssr_on", 1.0)
		mat.set_shader_parameter("ssr_dist", 1800.0)
	mat.set_shader_parameter("curl_on", 1.0 if Settings.qv("breakers_3d", true) else 0.0)
	mat.set_shader_parameter("fx_on", 1.0 if Settings.fx() else 0.0)

func tick(cam_pos: Vector3, t: float, sun_dir: Vector3) -> void:
	var dof := _dof_active()
	if dof != _dof:
		_dof = dof
		update_waves()
	# pas d'accrochage à une grille : le maillage radial ne tombe jamais sur les mêmes points
	# des vagues, chaque saut de 2 m faisait sauter toute la mer (impression de mer à 2 fps)
	global_position = Vector3(cam_pos.x, 0.0, cam_pos.z)
	_t = t
	if not _rings.is_empty() and (t - _rings[0].z > RING_LIFE or t < _rings[0].z):
		_rings.pop_front()
		_write_rings()
	mat.set_shader_parameter("time_s", t)
	# lus en direct par WaveField : envoyés à chaque image, sinon la mer affichée quitte la mer physique (STORM force
	# les vagues de bord, la météo change les rafales)
	mat.set_shader_parameter("shore_on", 1.0 if waves.shore_on else 0.0)
	mat.set_shader_parameter("gust_amount", Settings.gust_pct / 100.0)
	mat.set_shader_parameter("cam_center", cam_pos)
	mat.set_shader_parameter("gust_offset", wind.offset())
	# rafales visibles : même état que Wind.patch01 (vent et poussée en jeu)
	wind.tick_patches(t, Vector2(cam_pos.x, cam_pos.z))
	mat.set_shader_parameter("gp_a", wind.gp_a)
	mat.set_shader_parameter("gp_b", wind.gp_b)
	mat.set_shader_parameter("sun_dir", sun_dir)

var _cl_set := false

## Reflet de la voile et du rider du joueur (rayon réfléchi analytique dans ocean.gdshader)
## et force du soleil pour les pointes des vaguelettes. Appelé chaque image par main.
func update_rig_reflect(pl: Node3D, sky: SkyEnv) -> void:
	if sky != null and sky.sun != null:
		var e := clampf((sky.sun.light_energy - 0.25) / 1.0, 0.0, 1.0)
		var sk := clampf(1.0 - sky.dark * 1.3, 0.0, 1.0) * (0.35 + 0.65 * e)
		if not sky.sun.visible:
			sk = 0.0
		mat.set_shader_parameter("sun_k", sk)
		# reflet du soleil sur l'eau à la couleur de la lumière (orangé au coucher)
		var lc := sky.sun.light_color
		mat.set_shader_parameter("sun_col", Color(lc.r, lc.g * 0.97, lc.b * 0.92))
	# ombres des nuages sur la mer : mêmes cartes, couverture et dérive que le ciel
	if sky != null and sky.sky_mat != null:
		var sm := sky.sky_mat
		if not _cl_set:
			_cl_set = true
			mat.set_shader_parameter("cl_noise", sm.get_shader_parameter("cloud_noise"))
			mat.set_shader_parameter("cl_shape", sm.get_shader_parameter("cloud_shape"))
		var con = sm.get_shader_parameter("clouds_on")
		var cov = sm.get_shader_parameter("cover")
		var on_k := 1.0 if con == null else float(con)
		mat.set_shader_parameter("cl_cover", (0.0 if cov == null else float(cov)) * on_k * (1.0 if Settings.qv("cloud_shadows", true) else 0.0))
		var csp = sm.get_shader_parameter("cloud_speed")
		if csp != null:
			mat.set_shader_parameter("cl_speed", float(csp))
	var rig = pl.get("rig") if pl != null else null
	var on: bool = pl != null and pl.is_visible_in_tree() and rig != null and rig.is_visible_in_tree() \
		and Settings.qv("rig_reflect", true) and Settings.get_q("ocean_refraction")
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

## Ombres des bateaux au mouillage (Porz Gwenn) : calculées dans ocean.gdshader (boat_shadow),
## la mer ne reçoit pas les ombres du moteur.
func _set_boat_shadows(bl: Array) -> void:
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	a.resize(32)
	b.resize(32)
	var n := mini(bl.size(), 32)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in n:
		var e: Array = bl[i]
		a[i] = e[0]
		b[i] = e[1]
		var c := Vector2(a[i].x, a[i].y)
		lo = lo.min(c)
		hi = hi.max(c)
	mat.set_shader_parameter("boat_a", a)
	mat.set_shader_parameter("boat_b", b)
	mat.set_shader_parameter("boat_n", n)
	if n > 0:
		mat.set_shader_parameter("boat_box", Vector4(lo.x - 40.0, lo.y - 40.0, hi.x + 40.0, hi.y + 40.0))
