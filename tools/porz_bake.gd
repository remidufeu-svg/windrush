extends SceneTree
## Bake de la map Porz Gwenn (inspirée de Port-Blanc, plan v5 validé par remi le 14 déc.).
## Lit maps/porz_gwenn/src (écrit par bake_porz.py depuis le plan) et écrit :
##   maps/porz_gwenn/porz_gwenn.tscn  la map entière, ouvrable dans l'éditeur (nœud
##                                    « Apercu_editeur » : ciel, soleil, eau ; retiré en jeu)
##   maps/porz_gwenn/porz_data.res    hauteurs (4 m), image de la mer (8 m), carte, objets
##   maps/porz_gwenn/meshes, tex, *.tres  maillages, textures PBR compressées, matériaux
## Lancement (rendu réel obligatoire : avec --headless, les MultiMesh perdent leurs instances) :
##   godot --path . --script res://tools/porz_bake.gd   (sous Linux sans écran : xvfb-run)

const SRC := "res://maps/porz_gwenn/src/"
const DST := "res://maps/porz_gwenn/"
const CHUNK := 640.0
const RING_STEP := 64.0

var obj: Dictionary
var gx0: float
var gz0: float
var step: float
var gw: int
var gh: int
var hgt: PackedFloat32Array
var scene_root: Node3D
var mat_terrain: ShaderMaterial
var mat_rock: ShaderMaterial
var mat_build: ShaderMaterial
var mat_veg: ShaderMaterial
var mat_glow: StandardMaterial3D
var obstacles: Array = []      # [Vector2 a, Vector2 b, demi-largeur, hauteur du dessus, message]
var boat_sh: Array = []        # [Vector4(x, z, axe x, axe z), Vector4(long, larg, mât, 0)] ombres sur l'eau
var rocks4: Array = []         # Vector4(x, z, rayon à fleur d'eau, sommet) pour l'écume
var tris := 0
var _chaos_node: Node3D
const TG := preload("res://scripts/world/tree_gen.gd")

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	# sans ça, la texture compressée n'est gardée que sur la carte graphique (fichier vide)
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	_load_src()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DST + "meshes"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DST + "tex"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DST + "mats"))
	_materials()
	scene_root = Node3D.new()
	scene_root.name = "PorzGwenn"
	_terrain()
	_rocks()
	_buildings()
	_amenities()
	_boats()
	_vegetation()
	_preview()
	_save_data()
	var ps := PackedScene.new()
	var err := ps.pack(scene_root)
	if err != OK:
		push_error("pack %d" % err)
	err = ResourceSaver.save(ps, DST + "porz_gwenn.tscn")
	print("porz_gwenn.tscn ", err, "  triangles ~", tris, "  ", Time.get_ticks_msec() - t0, " ms")
	scene_root.free()
	quit()

# --- Données -----------------------------------------------------------------------------

func _load_src() -> void:
	obj = JSON.parse_string(FileAccess.get_file_as_string(SRC + "objects.json"))
	var g: Dictionary = obj["grid"]
	gx0 = g["x0"]
	gz0 = g["z0"]
	step = g["step"]
	gw = int(g["w"])
	gh = int(g["h"])
	hgt = FileAccess.get_file_as_bytes(SRC + "hgt.bin").to_float32_array()

func h(x: float, z: float) -> float:
	var u := clampf((x - gx0) / step, 0.0, gw - 1.001)
	var v := clampf((z - gz0) / step, 0.0, gh - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var k := j * gw + i
	return lerpf(lerpf(hgt[k], hgt[k + 1], fu), lerpf(hgt[k + gw], hgt[k + gw + 1], fu), fv)

func v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))

func _save_data() -> void:
	var c := Resource.new()
	var himg := Image.create_from_data(gw, gh, false, Image.FORMAT_RF, hgt.to_byte_array())
	var g: Dictionary = obj["grid"]
	var cw := int(g["cw"])
	var ch := int(g["ch"])
	var co := FileAccess.get_file_as_bytes(SRC + "coast.bin").to_float32_array()
	var dd := PackedFloat32Array()
	dd.resize(cw * ch * 4)
	for j in ch:
		for i in cw:
			var k := j * cw + i
			dd[k * 4] = hgt[mini(j * 2, gh - 1) * gw + mini(i * 2, gw - 1)]
			dd[k * 4 + 1] = co[k * 3]
			dd[k * 4 + 2] = co[k * 3 + 2]
			dd[k * 4 + 3] = co[k * 3 + 1]
	var dimg := Image.create_from_data(cw, ch, false, Image.FORMAT_RGBAF, dd.to_byte_array())
	var mimg := Image.create_from_data(cw, ch, false, Image.FORMAT_RGB8, FileAccess.get_file_as_bytes(SRC + "map.bin"))
	c.set_meta("hgt", himg)
	c.set_meta("depth", dimg)
	c.set_meta("map", mimg)
	c.set_meta("shore", FileAccess.get_file_as_bytes(SRC + "shore.bin").to_float32_array())
	c.set_meta("obj", obj)
	c.set_meta("obstacles", obstacles)
	c.set_meta("rocks4", rocks4)
	c.set_meta("boats", boat_sh)
	var err := ResourceSaver.save(c, DST + "porz_data.res", ResourceSaver.FLAG_COMPRESS)
	print("porz_data.res ", err, " obstacles ", obstacles.size(), " rochers écume ", rocks4.size())

# --- Matériaux ----------------------------------------------------------------------------

## Photo PBR du projet (assets/textures/<slot>) réduite à 1024 px, mipmaps, compressée (WebP).
func _tex(slot: String, kind: String) -> Texture2D:
	var dir := "res://assets/textures/" + slot
	var keys := {"albedo": "_Color", "normal": "_NormalGL", "rough": "_Roughness"}
	var f := ""
	for n in DirAccess.get_files_at(dir):
		if n.contains(keys[kind]) and not n.ends_with(".import"):
			f = dir.path_join(n)
	if f == "":
		return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(f))
	if img.get_width() > 1024:
		img.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()
	var t := PortableCompressedTexture2D.new()
	t.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.82)
	var path := DST + "tex/%s_%s.res" % [slot, kind]
	_persist(t, path)
	return t

## Texture de sol du dossier assets/textures/ground (1024 px max, mipmaps, compressée).
func _gtex(name: String) -> Texture2D:
	var f := "res://assets/textures/ground/%s.jpg" % name
	if not FileAccess.file_exists(f):
		return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(f))
	if img.get_width() > 1024:
		img.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()
	var tx := PortableCompressedTexture2D.new()
	tx.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.82)
	_persist(tx, DST + "tex/ground_%s.res" % name)
	return tx

func _materials() -> void:
	var gran_a := _tex("rock", "albedo")
	var gran_n := _tex("rock", "normal")
	var sh_common := func(m: ShaderMaterial) -> void:
		m.set_shader_parameter("use_granite", gran_a != null)
		m.set_shader_parameter("tex_granite", gran_a)
		m.set_shader_parameter("nrm_granite", gran_n)
	mat_terrain = ShaderMaterial.new()
	mat_terrain.shader = load("res://shaders/terrain_porz.gdshader")
	sh_common.call(mat_terrain)
	for e in [["sand", "sand"], ["gal", "soil"], ["wet", "wet"]]:
		var a := _tex(e[1], "albedo")
		mat_terrain.set_shader_parameter("use_" + e[0], a != null)
		mat_terrain.set_shader_parameter("tex_" + e[0], a)
		if e[0] != "wet":
			mat_terrain.set_shader_parameter("nrm_" + e[0], _tex(e[1], "normal"))
	# sol : base d'origine de Port Gwen (remi 17 déc. : « garde la base du terrain »)
	var sp := Image.create_from_data(gw, gh, false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(SRC + "splat.bin"))
	sp.generate_mipmaps()
	var st := PortableCompressedTexture2D.new()
	st.create_from_image(sp, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	_persist(st, DST + "tex/splat.res")
	mat_terrain.set_shader_parameter("splat_tex", st)
	mat_terrain.set_shader_parameter("splat_rect", Vector4(gx0 - step * 0.5, gz0 - step * 0.5, gw * step, gh * step))
	_persist(mat_terrain, DST + "porz_terrain.tres")
	mat_rock = ShaderMaterial.new()
	mat_rock.shader = load("res://shaders/porz_rock.gdshader")
	sh_common.call(mat_rock)
	_persist(mat_rock, DST + "porz_rock.tres")
	mat_build = ShaderMaterial.new()
	mat_build.shader = load("res://shaders/porz_build.gdshader")
	sh_common.call(mat_build)
	_persist(mat_build, DST + "porz_build.tres")
	mat_veg = ShaderMaterial.new()
	mat_veg.shader = load("res://shaders/porz_veg.gdshader")
	_persist(mat_veg, DST + "porz_veg.tres")
	mat_glow = StandardMaterial3D.new()
	mat_glow.albedo_color = Color(1.0, 0.92, 0.7)
	mat_glow.emission_enabled = true
	mat_glow.emission = Color(1.0, 0.88, 0.6)
	mat_glow.emission_energy_multiplier = 1.4
	mat_glow.roughness = 0.1
	_persist(mat_glow, DST + "porz_feux.tres")

## Maillage enregistré à part (binaire) puis référencé par la scène.
func _save_mesh(m: Resource, nm: String) -> Resource:
	return _persist(m, DST + "meshes/" + nm + ".res", ResourceSaver.FLAG_COMPRESS)

## Enregistre une ressource dans son fichier et la rattache à ce chemin (la scène la référence).
func _persist(r: Resource, path: String, flags := 0) -> Resource:
	var err := ResourceSaver.save(r, path, flags)
	if err != OK:
		push_error("%s : %d" % [path, err])
	r.take_over_path(path)
	return r

func _add(n: Node, parent: Node = null) -> void:
	(parent if parent != null else scene_root).add_child(n)
	n.owner = scene_root

## Niveaux de détail automatiques (simplification de maillage).
func _lod(arr: Array, m: Material) -> ArrayMesh:
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, m)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

# --- Relief -------------------------------------------------------------------------------

func _chunk_top(x0: float, z0: float, x1: float, z1: float) -> float:
	var hmax := -100.0
	var z := z0
	while z <= z1:
		var x := x0
		while x <= x1:
			hmax = maxf(hmax, h(x, z))
			x += 16.0
		z += 16.0
	return hmax

func _chunk_step(x0: float, z0: float, x1: float, z1: float) -> float:
	var hmax := -100.0
	var hmin := 100.0
	var z := z0
	while z <= z1:
		var x := x0
		while x <= x1:
			var v := h(x, z)
			hmax = maxf(hmax, v)
			hmin = minf(hmin, v)
			x += 16.0
		z += 16.0
	if z0 > 1300.0:
		return 16.0
	if z0 > 800.0:
		return 8.0
	if hmax > -7.0:
		return 4.0
	if hmax > -16.0:
		return 8.0
	return 16.0

## Falaises : la grille régulière donne des faces lisses. On pousse les sommets des pentes raides
## dans le sens de la pente (dehors/dedans) avec du bruit 3D, des strates horizontales et des
## contreforts verticaux : arêtes cassées, surplombs légers, vraies ombres portées.
var _cn: FastNoiseLite
func _cliff_disp(x: float, y: float, z: float, dx: float, dz: float, st: float) -> Vector3:
	var g := sqrt(dx * dx + dz * dz)
	var ck := smoothstep(0.55, 1.4, g) * smoothstep(-0.5, 2.0, y)
	if ck <= 0.0 or st > 8.0:
		return Vector3.ZERO
	if _cn == null:
		_cn = FastNoiseLite.new()
		_cn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_cn.frequency = 0.045
		_cn.fractal_octaves = 3
		_cn.seed = 7
	var out := Vector3(-dx, 0.0, -dz) / g
	var tang := Vector3(-out.z, 0.0, out.x)
	var u := x * tang.x + z * tang.z
	# caractère de la falaise, très lent le long de la côte : massive/lisse, en contreforts,
	# en dalles stratifiées ou ébouleuse. Chaque tronçon de 100-300 m a sa propre allure.
	var c1 := _cn.get_noise_2d(x * 0.19 + 100.0, z * 0.19) * 0.5 + 0.5
	var c2 := _cn.get_noise_2d(x * 0.27 - 60.0, z * 0.27 + 33.0) * 0.5 + 0.5
	var nb := _cn.get_noise_3d(x, y * 1.6, z)
	var bfreq := lerpf(0.06, 0.17, c1)
	var buttress := sin(u * bfreq + _cn.get_noise_2d(x * 0.5, z * 0.5) * 4.0) * 0.5 + 0.5
	buttress = lerpf(buttress, pow(buttress, 3.0), smoothstep(0.55, 0.85, c1))   # piliers étroits
	var sfreq := lerpf(0.3, 0.8, c2)
	var strata := absf(sin(y * sfreq + nb * 1.5))
	# dalles : assises qui avancent et reculent en gradins (marches de 1 à 3 m)
	var lk := y / lerpf(1.2, 3.2, c2) + nb * 0.8
	var ledge := (floorf(lk) + smoothstep(0.35, 0.65, lk - floorf(lk)))   # marches adoucies, sans saut
	var amp_n := lerpf(1.2, 4.2, smoothstep(0.2, 0.9, c2))
	var amp_b := lerpf(0.8, 4.5, smoothstep(0.2, 0.8, c1))
	var amt := (nb * amp_n + (buttress - 0.5) * amp_b + (strata - 0.5) * lerpf(0.5, 2.2, c2) + sin(ledge * 2.1) * 0.5 * smoothstep(0.55, 0.9, c2)) * ck
	amt *= minf(1.0, st / 4.0 + 0.3)
	var lift := _cn.get_noise_3d(x * 1.7 + 40.0, y, z * 1.7) * 1.2 * ck
	return out * amt + Vector3(0.0, lift, 0.0)

func _grid_mesh(x0: float, z0: float, x1: float, z1: float, st: float, fn: Callable, skirt: float) -> Array:
	var xs := PackedFloat32Array()
	var x := x0
	while x < x1 - 0.01:
		xs.append(x)
		x += st
	xs.append(x1)
	var zs := PackedFloat32Array()
	var z := z0
	while z < z1 - 0.01:
		zs.append(z)
		z += st
	zs.append(z1)
	var nx := xs.size()
	var nz := zs.size()
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = fn.call(xs[i], zs[j])
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var e := 2.0
			var dx: float = (fn.call(xs[i] + e, zs[j]) - fn.call(xs[i] - e, zs[j])) / (2.0 * e)
			var dz: float = (fn.call(xs[i], zs[j] + e) - fn.call(xs[i], zs[j] - e)) / (2.0 * e)
			verts[k] = Vector3(xs[i], hs[k], zs[j]) + _cliff_disp(xs[i], hs[k], zs[j], dx, dz, st)
	# normales recalculées sur la géométrie déformée (falaises)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var c: Vector3 = verts[k]
			var l: Vector3 = verts[k - 1] if i > 0 else c
			var r: Vector3 = verts[k + 1] if i < nx - 1 else c
			var u: Vector3 = verts[k - nx] if j > 0 else c
			var d: Vector3 = verts[k + nx] if j < nz - 1 else c
			var nn := (d - u).cross(r - l)
			norms[k] = nn.normalized() if nn.length_squared() > 1e-8 else Vector3.UP
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			# ordre horaire vu de dessus (face avant pour Godot) ; diagonale qui suit la pente
			if absf(hs[a] - hs[d]) < absf(hs[b] - hs[c]):
				idx.append_array([a, b, d, a, d, c])
			else:
				idx.append_array([a, b, c, b, d, c])
	# jupe : bord abaissé qui cache les fentes entre morceaux de pas différents
	if skirt > 0.0:
		var border: Array = []
		for i in nx:
			border.append(i)
		for j in range(1, nz):
			border.append(j * nx + nx - 1)
		for i in range(nx - 2, -1, -1):
			border.append((nz - 1) * nx + i)
		for j in range(nz - 2, -1, -1):
			border.append(j * nx)
		var base := verts.size()
		for k in border.size():
			var v: Vector3 = verts[border[k]]
			verts.append(v - Vector3(0.0, skirt, 0.0))
			norms.append(norms[border[k]])
		for k in border.size():
			var k2 := (k + 1) % border.size()
			var a: int = border[k]
			var b: int = border[k2]
			# jupe visible des deux côtés
			idx.append_array([a, b, base + k, b, base + k2, base + k])
			idx.append_array([a, base + k, b, b, base + k, base + k2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	tris += idx.size() / 3
	return arr

func _terrain() -> void:
	var node := Node3D.new()
	node.name = "Relief"
	_add(node)
	var x1 := gx0 + (gw - 1) * step
	var z1 := gz0 + (gh - 1) * step
	var hf := Callable(self, "h")
	var n := 0
	var z := gz0
	while z < z1 - 1.0:
		var x := gx0
		var ze := minf(z + CHUNK, z1)
		while x < x1 - 1.0:
			var xe := minf(x + CHUNK, x1)
			var st := _chunk_step(x, z, xe, ze)
			var arr := _grid_mesh(x, z, xe, ze, st, hf, 3.0)
			var m := _save_mesh(_lod(arr, mat_terrain), "relief_%02d" % n)
			var mi := MeshInstance3D.new()
			mi.name = "Relief_%02d" % n
			mi.mesh = m
			# les morceaux avec des terres hautes portent leur ombre (falaises, îles)
			var top: bool = _chunk_top(x, z, xe, ze) > 4.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if top else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add(mi, node)
			n += 1
			x = xe
		z = ze
	# lointain : terres et fonds autour du plan, pas de 64 m
	var far := Callable(self, "_far_h")
	var parts := [[-9000.0, gz0, gx0, 9000.0], [x1, gz0, 9000.0, 9000.0], [gx0, z1, x1, 9000.0]]
	for k in parts.size():
		var p: Array = parts[k]
		var arr := _grid_mesh(p[0], p[1], p[2], p[3], RING_STEP, far, 6.0)
		var mi := MeshInstance3D.new()
		mi.name = "Lointain_%d" % k
		mi.mesh = _save_mesh(_lod(arr, mat_terrain), "lointain_%d" % k)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(mi, node)
	print("relief : ", n, " morceaux")

## Au-delà du plan : la côte continue (bords répétés), collines qui montent dans les terres.
func _far_h(x: float, z: float) -> float:
	var x1 := gx0 + (gw - 1) * step
	var z1 := gz0 + (gh - 1) * step
	var b := h(clampf(x, gx0, x1), clampf(z, gz0, z1))
	var out := maxf(gx0 - x, x - x1)
	out = maxf(out, z - z1)
	var hill := sin(x * 0.0013 + z * 0.0007) * 0.5 + sin(x * 0.0031 - z * 0.0022) * 0.35 + 0.6
	if b > 0.0:
		return b + hill * clampf(out / 1500.0, 0.0, 1.0) * 60.0 + clampf(out / 3000.0, 0.0, 1.0) * 40.0
	return b

# --- Rochers ------------------------------------------------------------------------------

## Bloc de granit arrondi : sphère géodésique bosselée, aplatie dessous (4 variantes).
func _rock_base(kind: int, subdiv := 3) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + kind
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in v.size():
		v[i] = (v[i] as Vector3).normalized()
	var f: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for _s in subdiv:
		var mid := {}
		var nf: Array = []
		for tri in f:
			var m3: Array = []
			for e in 3:
				var a: int = tri[e]
				var b: int = tri[(e + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not mid.has(key):
					v.append(((v[a] as Vector3) + (v[b] as Vector3)).normalized())
					mid[key] = v.size() - 1
				m3.append(mid[key])
			nf.append([tri[0], m3[0], m3[2]])
			nf.append([tri[1], m3[1], m3[0]])
			nf.append([tri[2], m3[2], m3[1]])
			nf.append([m3[0], m3[1], m3[2]])
		f = nf
	var ns := FastNoiseLite.new()
	ns.seed = kind * 13 + 5
	ns.frequency = 1.1
	ns.fractal_octaves = 3
	# formes : 0 boule, 1 dalle, 2 dôme fendu, 3 bloc allongé
	var sc: Vector3 = [Vector3(1.0, 0.8, 0.95), Vector3(1.3, 0.42, 1.0), Vector3(1.0, 0.95, 0.9), Vector3(1.45, 0.7, 0.8)][kind]
	var pv := PackedVector3Array()
	for p: Vector3 in v:
		var d := 1.0 + ns.get_noise_3dv(p * 1.3) * 0.22
		if kind == 2:
			d *= 1.0 - 0.12 * exp(-pow(p.x * 9.0, 2.0))   # fente
		var q := p * d
		# pied évasé : le bloc s'élargit en entrant dans l'eau (enraciné, pas une boule posée)
		var fl := clampf((0.15 - q.y) / 0.5, 0.0, 1.0)
		q.x *= 1.0 + 0.32 * fl
		q.z *= 1.0 + 0.32 * fl
		if q.y < -0.35:
			q.y = -0.35 + (q.y + 0.35) * 0.3     # assise plate
		pv.append(q * sc)
	var nrm := PackedVector3Array()
	nrm.resize(pv.size())
	var idx := PackedInt32Array()
	for tri in f:
		idx.append_array([tri[0], tri[2], tri[1]])
		var nn := (pv[tri[1]] - pv[tri[0]]).cross(pv[tri[2]] - pv[tri[0]])
		for e in 3:
			nrm[tri[e]] += nn
	for i in nrm.size():
		nrm[i] = nrm[i].normalized()
		if nrm[i].dot(pv[i]) < 0.0:
			nrm[i] = -nrm[i]
	# ordre des sommets cohérent avec les normales
	for k in range(0, idx.size(), 3):
		var a := pv[idx[k]]
		var nn := (pv[idx[k + 1]] - a).cross(pv[idx[k + 2]] - a)
		if nn.dot(nrm[idx[k]] + nrm[idx[k + 1]] + nrm[idx[k + 2]]) > 0.0:
			var tmp := idx[k + 1]
			idx[k + 1] = idx[k + 2]
			idx[k + 2] = tmp
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pv
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

func _rocks() -> void:
	var node := Node3D.new()
	node.name = "Rochers"
	_add(node)
	var meshes: Array = []
	for k in 4:
		meshes.append(_save_mesh(_lod(_rock_base(k, 2), mat_rock), "rocher_%d" % k))
	var rng := RandomNumberGenerator.new()
	var add_inst := func(pos: Vector3, sc: Vector3, rot: float, kind: int, tint: float) -> void:
		_rk.append([pos, sc, rot, tint, kind, false])
		_rock_obstacle(pos, sc)
	var i := 0
	for r in obj["rocks"]:
		i += 1
		rng.seed = 7000 + i
		var x: float = r[0]
		var z: float = r[1]
		var rad: float = r[2]
		var sub: bool = r[3]
		var big: bool = r[5]
		var g := h(x, z)
		var top: float
		var main_r: float
		if big:
			main_r = rad * 0.62
			top = maxf(g, 0.0) + main_r * rng.randf_range(0.5, 0.75)
		elif sub:
			main_r = rad * 0.35
			top = rng.randf_range(-0.1, 0.5)
		else:
			main_r = rad * 0.4
			top = maxf(g, 0.0) + clampf(main_r * rng.randf_range(0.45, 0.8), 1.2, 6.0)
		var kind := rng.randi() % 4
		var sy := maxf((top - g + 0.4) / 0.95 + 0.6, 0.8)
		add_inst.call(Vector3(x, g - 0.9, z), Vector3(main_r, sy, main_r * rng.randf_range(0.75, 1.1)), rng.randf() * TAU, kind, rng.randf())
		# satellites : blocs plus petits autour, certains noyés
		var ns := 3 + rng.randi() % 4 if not sub else 2 + rng.randi() % 3
		for s in ns:
			var a := rng.randf() * TAU
			var d := rad * rng.randf_range(0.45, 0.95)
			var px := x + cos(a) * d
			var pz := z + sin(a) * d
			var gg := h(px, pz)
			var rr := main_r * rng.randf_range(0.25, 0.6)
			var tt := minf(top - rng.randf_range(0.3, 1.5), gg + rr * 1.1)
			if tt < -1.2 and gg < -2.5:
				continue
			add_inst.call(Vector3(px, gg - 0.4, pz), Vector3(rr, maxf((tt - gg) / 0.95 + 0.4, 0.6), rr * rng.randf_range(0.7, 1.2)), rng.randf() * TAU, rng.randi() % 4, rng.randf())
		# tablier de blocs à fleur d'eau autour du rocher : il sort de l'eau au lieu d'y flotter
		if g < 0.8:
			for s2 in 4 + rng.randi() % 4:
				var a2 := rng.randf() * TAU
				var d2 := main_r * rng.randf_range(0.8, 1.5)
				var qx := x + cos(a2) * d2
				var qz := z + sin(a2) * d2
				var g2 := h(qx, qz)
				var r2 := main_r * rng.randf_range(0.22, 0.45)
				var t2 := rng.randf_range(-0.35, 0.45)
				add_inst.call(Vector3(qx, g2 - 0.4, qz), Vector3(r2 * 1.3, maxf((t2 - g2 + 0.4) / 0.95 + 0.3, 0.5), r2), rng.randf() * TAU, 1, rng.randf())
		# obstacle (planche) et écume (vagues qui percutent)
		if top > -0.6 and g < 0.6:
			rocks4.append(Vector4(x, z, maxf(main_r * 1.15, rad * 0.7), top))
	# têtes de granit au sommet des bosses rocheuses (tors de bake_porz.py)
	var ntor := 0
	for t in obj.get("tors", []):
		ntor += 1
		rng.seed = 51000 + ntor
		var tx: float = t[0]
		var tz: float = t[1]
		var tr: float = t[2]
		for b in 2 + rng.randi() % 3:
			var a := rng.randf() * TAU
			var d := tr * rng.randf_range(0.0, 0.22)
			var px := tx + cos(a) * d
			var pz := tz + sin(a) * d
			var rr := rng.randf_range(2.6, 5.5) * (1.0 if b == 0 else 0.7)
			add_inst.call(Vector3(px, h(px, pz) - rr * 0.35, pz), Vector3(rr, rr * rng.randf_range(0.6, 1.0), rr * rng.randf_range(0.7, 1.1)), rng.randf() * TAU, [0, 2, 3][rng.randi() % 3], rng.randf())
		for b in 3 + rng.randi() % 4:
			var a := rng.randf() * TAU
			var d := tr * rng.randf_range(0.2, 0.45)
			var px := tx + cos(a) * d
			var pz := tz + sin(a) * d
			var rr := rng.randf_range(1.0, 2.4)
			add_inst.call(Vector3(px, h(px, pz) - rr * 0.4, pz), Vector3(rr * 1.2, rr * 0.6, rr), rng.randf() * TAU, 1, rng.randf())
	_chaos(rng)
	# chapelle sur son rocher (Notre-Dame de Port-Blanc)
	var ch := v2(obj["chapel"])
	add_inst.call(Vector3(ch.x + 9.0, h(ch.x + 9.0, ch.y) - 0.8, ch.y - 2.0), Vector3(8.0, 7.5, 7.0), 0.4, 0, 0.6)
	_emit_rocks(node, meshes, false)
	_emit_rocks(_chaos_node, meshes, true)
	print("rochers : ", _rk.size(), " blocs au total (avant : 3693 + 4561), têtes de granit sur ", ntor, " bosses")

# --- Rochers scannés en 3 niveaux de détail (17 déc.) -------------------------------------------
# Scans CC0 Poly Haven (rocks/<id>/lod0-2.glb, lot rochers_scans_b), granit rose, lichen par instance.
# Les blocs low poly d'avant restent en couche lointaine. Les obstacles de la planche ne changent pas.
const SCAN_BIG := ["namaqualand_boulder_04", "namaqualand_boulder_03"]
const SCAN_MID := ["namaqualand_boulder_05", "namaqualand_boulder_06", "namaqualand_boulders_01"]
const SCAN_SMALL := ["rock_07", "stone_01"]
## Portées par taille : [lod0 jusqu'à, lod1 jusqu'à, lod2 jusqu'à, blocs lointains jusqu'à] (0 = pas de couche)
const ROCK_RANGES := {
	"gros": [0.0, 0.0, 0.0, 0.0],      # gros blocs : blocs low poly d'hier (couche 'ancienne'), pas de scan
	"moyen": [0.0, 0.0, 0.0, 0.0],
	"petit": [0.0, 90.0, 220.0, 220.0],   # petits cailloux proches : scans lod1 puis lod2, blocs low poly au-dela
}
var _rk: Array = []                 # [pos, sc, rot, tint, kind, chaos]
var rock_stats: Dictionary = {}
var _scan := {}                     # id -> {meshes, mat, size, aabb}

func _scan_load(id: String) -> Dictionary:
	if _scan.has(id):
		return _scan[id]
	var ms: Array = []
	for l in 3:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		doc.append_from_file(ProjectSettings.globalize_path("res://rocks/%s/lod%d.glb" % [id, l]), st)
		var n := doc.generate_scene(st)
		var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
		var m := (mi.mesh as ArrayMesh).duplicate() as ArrayMesh
		n.free()
		ms.append(m)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/rock_scan.gdshader")
	sm.set_shader_parameter("tex_albedo", load("res://rocks/%s/diff.jpg" % id))
	sm.set_shader_parameter("tex_normal", load("res://rocks/%s/nor.jpg" % id))
	sm.set_shader_parameter("tex_arm", load("res://rocks/%s/arm.jpg" % id))
	sm.set_shader_parameter("granite_tint", Color(1.0, 1.0, 1.0))   # plus de rouge : gris du granit des falaises
	sm.set_shader_parameter("sat", 0.8)
	sm.set_shader_parameter("gain", 0.9)
	sm.set_shader_parameter("alg_albedo", load("res://assets/textures/algae/Moss001_Color.jpg"))
	sm.set_shader_parameter("alg_normal", load("res://assets/textures/algae/Moss001_NormalGL.jpg"))
	_persist(sm, DST + "mats/scan_%s.tres" % id)
	var aabb: AABB = (ms[0] as ArrayMesh).get_aabb()
	for l in 3:
		(ms[l] as ArrayMesh).surface_set_material(0, sm)
		ms[l] = _save_mesh(ms[l], "scan_%s_%d" % [id, l])
	_scan[id] = {"meshes": ms, "aabb": aabb}
	return _scan[id]

func _rock_class(r: float) -> String:
	return "gros" if r >= 4.5 else ("moyen" if r >= 1.6 else "petit")

func _emit_rocks(node: Node3D, old_meshes: Array, chaos: bool) -> void:
	# 1) chaque instance reçoit un scan (selon sa taille) et sa transformation
	var layers := {}     # clé (cellule, id, lod) -> [Transform3D, Color]
	var far := {}        # cellule de 640 m, genre -> [Transform3D, tint]
	var oldl := {}       # blocs low poly d'hier (gros et moyens), cellules de 384 m
	var rng := RandomNumberGenerator.new()
	rng.seed = 6061
	var total := {"gros": 0, "moyen": 0, "petit": 0}
	for e in _rk:
		if bool(e[5]) != chaos:
			continue
		var pos: Vector3 = e[0]
		var sc: Vector3 = e[1]
		var rot: float = e[2]
		var tint: float = e[3]
		var kind: int = e[4]
		var r := maxf(sc.x, sc.z)
		var cls := _rock_class(r)
		total[cls] += 1
		if cls != "petit":
			var ok := Vector3i(floori(pos.x / 384.0), floori(pos.z / 384.0), kind)
			if not oldl.has(ok):
				oldl[ok] = []
			oldl[ok].append([Transform3D(Basis(Vector3.UP, rot).scaled(sc), pos), tint])
			continue
		var pool: Array = SCAN_BIG if cls == "gros" else (SCAN_MID if cls == "moyen" else SCAN_SMALL)
		var id: String = pool[(kind + int(tint * 7.0)) % pool.size()]
		var sd := _scan_load(id)
		var ab: AABB = sd["aabb"]
		var wmax := maxf(ab.size.x, ab.size.z)
		var sx := 2.0 * sc.x / wmax
		var sz := 2.0 * sc.z / wmax
		var mean := (sx + sz) * 0.5
		var sy := clampf(sc.y * 1.25 / maxf(ab.size.y, 0.01), mean * 0.7, mean * 1.35)
		var bs := Basis(Vector3.UP, rot).scaled(Vector3(sx, sy, sz))
		var cen := Vector3(ab.position.x + ab.size.x * 0.5, ab.position.y, ab.position.z + ab.size.z * 0.5)
		var org := pos + Vector3(0.0, -0.3 * sc.y, 0.0) - bs * cen
		var xf := Transform3D(bs, org)
		var cu := Color(0.95 + 0.1 * tint, 0.95 + 0.1 * fmod(tint * 3.7, 1.0), 0.95 + 0.1 * fmod(tint * 5.3, 1.0), rng.randf())
		var rg: Array = ROCK_RANGES[cls]
		for l in 3:
			if rg[l] <= 0.0:
				continue
			var cs: float = [128.0, 256.0, 512.0][l]
			var lk := "%d_%d|%s|%d" % [floori(pos.x / cs) + 20, floori(pos.z / cs) + 20, id, l]
			if not layers.has(lk):
				layers[lk] = []
			layers[lk].append([xf, cu])
		if rg[3] > 0.0:
			var kf := Vector3i(floori(pos.x / 768.0), floori(pos.z / 768.0), kind)
			if not far.has(kf):
				far[kf] = []
			far[kf].append([Transform3D(Basis(Vector3.UP, rot).scaled(sc), pos), tint, cls])
	# 2) couches scannées
	var tri := [0, 0, 0, 0]
	var ninst := [0, 0, 0, 0]
	for lk: String in layers:
		var parts := lk.split("|")
		var id := parts[1]
		var l := int(parts[2])
		var lst: Array = layers[lk]
		var cls := _rock_class_of_id(id)
		var rg: Array = ROCK_RANGES[cls]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = (_scan[id]["meshes"] as Array)[l]
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i][0])
			mm.set_instance_custom_data(i, lst[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Scan_%s_%s_L%d" % [parts[0], id.replace("namaqualand_", "n_"), l]
		mmi.multimesh = mm
		var b0: float = 0.0 if l == 0 or (l == 1 and rg[0] <= 0.0) else rg[l - 1]
		mmi.visibility_range_begin = b0
		mmi.visibility_range_end = rg[l]
		mmi.visibility_range_begin_margin = 0.0 if b0 == 0.0 else 25.0
		mmi.visibility_range_end_margin = 25.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (l < 2 and cls == "gros") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(mmi, node)
		var tc := TG.tri_count((_scan[id]["meshes"] as Array)[l])
		tri[l] += lst.size() * tc
		ninst[l] += lst.size()
	# 2b) gros blocs et moyens = methode d'hier : blocs low poly (materiau du granit des falaises), jamais retires
	var n_old := 0
	for ok: Vector3i in oldl:
		var lst: Array = oldl[ok]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = old_meshes[ok.z]
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i][0])
			mm.set_instance_custom_data(i, Color(lst[i][1], 0.0, 0.0, 0.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Ancien_%d_%d_%d" % [ok.x + 10, ok.y + 10, ok.z]
		mmi.multimesh = mm
		if chaos:
			mmi.visibility_range_end = 1300.0
			mmi.visibility_range_end_margin = 150.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if chaos else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_add(mmi, node)
		n_old += lst.size()
	print(node.name, " blocs d'hier : ", n_old)
	# 3) blocs low poly d'avant, en couche lointaine (au-delà du dernier LOD scanné)
	for kf: Vector3i in far:
		var lst: Array = far[kf]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = old_meshes[kf.z]
		mm.instance_count = lst.size()
		var begin := 5000.0
		for i in lst.size():
			mm.set_instance_transform(i, lst[i][0])
			mm.set_instance_custom_data(i, Color(lst[i][1], 0.0, 0.0, 0.0))
			begin = minf(begin, (ROCK_RANGES[lst[i][2]] as Array)[2])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Loin_%d_%d_%d" % [kf.x + 10, kf.y + 10, kf.z]
		mmi.multimesh = mm
		mmi.visibility_range_begin = begin
		mmi.visibility_range_begin_margin = 40.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(mmi, node)
		tri[3] += lst.size() * 320
		ninst[3] += lst.size()
	rock_stats[node.name] = {"classes": total, "instances": ninst, "tris": tri, "couches": layers.size() + far.size()}
	print(node.name, " scannés : ", total["gros"] + total["moyen"] + total["petit"], " blocs (gros ", total["gros"], ", moyens ", total["moyen"], ", petits ", total["petit"], ") ; couches ", layers.size(), " + ", far.size(), " lointaines ; tris si tout en portée lod0/1/2/loin : ", tri)

func _rock_class_of_id(id: String) -> String:
	if id in SCAN_BIG:
		return "gros"
	return "moyen" if id in SCAN_MID else "petit"


## Collision d'un bloc de granit (remi 14 déc. : « les rochers n'ont pas de collision ») :
## tout bloc qui sort de l'eau ou affleure là où la planche peut passer devient un obstacle
## (cercle au niveau de l'eau, sommet du bloc). Les blocs à terre sont ignorés (la planche
## s'échoue avant).
func _rock_obstacle(pos: Vector3, sc: Vector3) -> void:
	var top := pos.y + sc.y * 1.05
	if top < -0.35:
		return
	var g := h(pos.x, pos.z)
	if g > 1.2:
		return
	# rayon au niveau de l'eau : le bloc est une boule aplatie de rayon sc.x/sc.z
	var ry := clampf((0.0 - pos.y) / maxf(sc.y, 0.01), -0.9, 0.9)
	var rr := maxf(sc.x, sc.z) * sqrt(maxf(1.0 - ry * ry, 0.15)) * 0.9
	if rr < 0.45:
		return
	obstacles.append([Vector2(pos.x, pos.z), Vector2(pos.x + 0.01, pos.z), rr, top, "Dans les rochers !"])
	# ressac : tout bloc qui sort de l'eau, posé sur un fond où arrivent les vagues
	if rr >= 0.9 and top > -0.3 and g > -4.0:
		rocks4.append(Vector4(pos.x, pos.z, rr * 1.05, top))

## Chaos de blocs au pied des côtes rocheuses (granit rose, goémon à la laisse) : blocs plus
## légers (320 triangles), rangés par cellules de 320 m qui disparaissent au-delà de 900 m.
func _chaos(rng: RandomNumberGenerator) -> void:
	var node := Node3D.new()
	node.name = "Chaos"
	_add(node)
	_chaos_node = node
	var splat := FileAccess.get_file_as_bytes(SRC + "splat.bin")
	var avoid: Array = []
	for c in obj["cales"]:
		avoid.append([v2(c[1]), 50.0])
		avoid.append([v2(c[2]), 50.0])
	for p in obj["ponton"]:
		avoid.append([v2(p), 45.0])
	for j in obj["jumps"]:
		avoid.append([v2(j[2]), 45.0])
	for hs in obj["houses"]:
		avoid.append([v2(hs), 22.0])
	var n := 0
	rng.seed = 4242
	for j in range(1, gh - 2, 2):
		for i in range(1, gw - 2, 2):
			var g := hgt[j * gw + i]
			if g < -1.3 or g > 2.3:
				continue
			var k := j * gw + i
			var gx := hgt[k + 2] - hgt[k - 1]
			var gz := hgt[k + gw * 2] - hgt[k - gw]
			if Vector2(gx, gz).length() < 0.8:       # pente < ~0,07 : plage ou estran, pas de chaos
				continue
			if int(splat[k * 4 + 1]) + int(splat[k * 4 + 3]) > 90:
				continue
			var x := gx0 + i * step
			var z := gz0 + j * step
			var bad := false
			for av in avoid:
				if Vector2(x, z).distance_to(av[0]) < av[1]:
					bad = true
					break
			if bad:
				continue
			for b in 2 + rng.randi() % 3:
				var px := x + rng.randf_range(-4.5, 4.5)
				var pz := z + rng.randf_range(-4.5, 4.5)
				var gg := h(px, pz)
				if gg < -1.6:
					continue
				var rr := rng.randf_range(1.0, 2.6) if rng.randf() > 0.12 else rng.randf_range(3.0, 4.6)
				var kind := rng.randi() % 4
				var pos := Vector3(px, gg - rr * 0.3, pz)
				var csc := Vector3(rr, rr * rng.randf_range(0.55, 0.95), rr * rng.randf_range(0.7, 1.1))
				_rk.append([pos, csc, rng.randf() * TAU, rng.randf(), kind, true])
				_rock_obstacle(pos, csc)
				n += 1
	print("chaos : ", n, " blocs")

# --- Bâti (formes simples, une seule passe de dessin) --------------------------------------

const GRANITE := 0.0
const SLATE := 0.33
const LEAF := 0.66
const PAINT := 1.0

var _st: SurfaceTool
## Pivot des objets flottants (bateaux, bouées) : (centre x, z, axe de roulis x, z) écrit en UV2 /
## UV ; porz_build.gdshader les fait rouler avec boat_roll. INF = pas de pivot.
var _piv := Vector4.INF

## Triangle a, b, c donné dans le sens horaire vu de l'extérieur (face avant pour Godot).
func _tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var nn := (c - a).cross(b - a).normalized()
	_st.set_color(col)
	for v: Vector3 in [a, b, c]:
		_st.set_normal(nn)
		if _piv.x != INF:
			_st.set_uv(Vector2(_piv.z, _piv.w))
			_st.set_uv2(Vector2(_piv.x, _piv.y))
		_st.add_vertex(v)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(a, b, c, col)
	_tri(a, c, d, col)

## Boîte orientée : centre du bas, taille (x longueur, y hauteur, z largeur), angle (rad).
func _box(base: Vector3, sz: Vector3, ang: float, col: Color) -> void:
	var bs := Basis(Vector3.UP, ang)
	var p := func(x: float, y: float, z: float) -> Vector3:
		return base + bs * Vector3(x * sz.x * 0.5, y * sz.y, z * sz.z * 0.5)
	var c := [p.call(-1, 0, -1), p.call(1, 0, -1), p.call(1, 0, 1), p.call(-1, 0, 1), p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1)]
	_quad(c[4], c[5], c[6], c[7], col)
	_quad(c[0], c[1], c[5], c[4], col)
	_quad(c[1], c[2], c[6], c[5], col)
	_quad(c[2], c[3], c[7], c[6], col)
	_quad(c[3], c[0], c[4], c[7], col)

## Toit à deux pans (faîtage selon x), débord, pignons du même enduit que les murs.
func _gable(base: Vector3, ln: float, wd: float, rise: float, ang: float, roof: Color, wall: Color) -> void:
	var bs := Basis(Vector3.UP, ang)
	var o := 0.4
	var p := func(x: float, y: float, z: float) -> Vector3:
		return base + bs * Vector3(x, y, z)
	var a0: Vector3 = p.call(-ln * 0.5 - o, -0.25, -wd * 0.5 - o)
	var a1: Vector3 = p.call(ln * 0.5 + o, -0.25, -wd * 0.5 - o)
	var r0: Vector3 = p.call(-ln * 0.5 - o, rise, 0.0)
	var r1: Vector3 = p.call(ln * 0.5 + o, rise, 0.0)
	var b0: Vector3 = p.call(-ln * 0.5 - o, -0.25, wd * 0.5 + o)
	var b1: Vector3 = p.call(ln * 0.5 + o, -0.25, wd * 0.5 + o)
	_quad(a0, a1, r1, r0, roof)
	_quad(b1, b0, r0, r1, roof)
	# dessous du débord
	_quad(a1, a0, b0, b1, Color(0.3, 0.29, 0.28, PAINT))
	# pignons
	_tri(p.call(-ln * 0.5, 0.0, -wd * 0.5), p.call(-ln * 0.5, rise - 0.3, 0.0), p.call(-ln * 0.5, 0.0, wd * 0.5), wall)
	_tri(p.call(ln * 0.5, 0.0, wd * 0.5), p.call(ln * 0.5, rise - 0.3, 0.0), p.call(ln * 0.5, 0.0, -wd * 0.5), wall)

func _cyl(base: Vector3, r0: float, r1: float, hh: float, segs: int, col: Color, cap := true) -> void:
	for k in segs:
		var a := TAU * k / segs
		var b := TAU * (k + 1) / segs
		var p0 := base + Vector3(cos(a) * r0, 0.0, sin(a) * r0)
		var p1 := base + Vector3(cos(b) * r0, 0.0, sin(b) * r0)
		var q0 := base + Vector3(cos(a) * r1, hh, sin(a) * r1)
		var q1 := base + Vector3(cos(b) * r1, hh, sin(b) * r1)
		_quad(p0, p1, q1, q0, col)
		if cap and r1 > 0.01:
			_tri(base + Vector3(0.0, hh, 0.0), q0, q1, col)

## Fenêtres sombres à encadrement clair sur un mur (face +z locale décalée de d).
func _windows(base: Vector3, ln: float, wd: float, ang: float, n: int, y0: float, shutter: Color) -> void:
	var bs := Basis(Vector3.UP, ang)
	for side in [-1.0, 1.0]:
		for k in n:
			var x := (k + 0.5) / n * ln - ln * 0.5
			var c := base + bs * Vector3(x, y0, side * (wd * 0.5 + 0.03))
			var ax := bs * Vector3(1, 0, 0)
			var hw := 0.55
			var hh := 0.7
			var fr := Color(0.86, 0.85, 0.82, PAINT)
			var gl := Color(0.08, 0.09, 0.1, PAINT)
			var q := func(cx: Vector3, w: float, hgt2: float, col: Color, out: float) -> void:
				var nrm := bs * Vector3(0, 0, side) * out
				var a := cx - ax * w + Vector3(0, -hgt2, 0) + nrm
				var b := cx + ax * w + Vector3(0, -hgt2, 0) + nrm
				var cc := cx + ax * w + Vector3(0, hgt2, 0) + nrm
				var d := cx - ax * w + Vector3(0, hgt2, 0) + nrm
				if side > 0.0:
					_quad(b, a, d, cc, col)
				else:
					_quad(a, b, cc, d, col)
			q.call(c, hw + 0.08, hh + 0.08, fr, 0.0)
			q.call(c, hw, hh, gl, 0.02)
			if shutter.a > 0.5:
				q.call(c - ax * (hw + 0.4), 0.38, hh, Color(shutter.r, shutter.g, shutter.b, PAINT), 0.04)
				q.call(c + ax * (hw + 0.4), 0.38, hh, Color(shutter.r, shutter.g, shutter.b, PAINT), 0.04)

const RENDER := Color(0.88, 0.87, 0.83, PAINT)
const ROOF := Color(0.24, 0.26, 0.29, SLATE)
const STONE := Color(0.5, 0.5, 0.5, GRANITE)

## Ruines du château (photo de remi -> Meshy image-to-3d -> maps/porz_gwenn/src/castle.glb) :
## maillages et textures repris du GLB, textures réduites à 1024 et compressées, posé sur le
## sommet de l'île du Château, 55 m dans sa plus grande longueur. Rend false sans GLB.
func _castle_glb(cs: Vector2) -> bool:
	if not FileAccess.file_exists(SRC + "castle.glb"):
		return false
	var doc := GLTFDocument.new()
	var gst := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(SRC + "castle.glb"), gst) != OK:
		push_error("castle.glb illisible")
		return false
	var root := doc.generate_scene(gst)
	var parts: Array = []   # [Mesh, Transform3D]
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var nd: Node = e[0]
		var tf: Transform3D = e[1]
		if nd is Node3D:
			tf = tf * (nd as Node3D).transform
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null:
			parts.append([(nd as MeshInstance3D).mesh, tf])
		for ch in nd.get_children():
			stack.append([ch, tf])
	var box := AABB()
	var first := true
	for pt in parts:
		var bb: AABB = (pt[1] as Transform3D) * (pt[0] as Mesh).get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var k := 55.0 / maxf(box.size.x, box.size.z)
	var gmin := _ground_min(cs.x, cs.y, 22.0)
	var place := Transform3D(Basis(Vector3.UP, 0.5).scaled(Vector3(k, k, k)), Vector3.ZERO)
	var ctr := place * (box.position + box.size * 0.5)
	place.origin = Vector3(cs.x, gmin - 1.5, cs.y) - Vector3(ctr.x, (place * box.position).y, ctr.z)
	var n := 0
	for pt in parts:
		var src: Mesh = pt[0]
		var am := ArrayMesh.new()
		for si in src.get_surface_count():
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(si))
			var m := src.surface_get_material(si)
			if m is BaseMaterial3D:
				var bm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				for slot in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL, BaseMaterial3D.TEXTURE_ORM, BaseMaterial3D.TEXTURE_ROUGHNESS, BaseMaterial3D.TEXTURE_METALLIC]:
					var tx := bm.get_texture(slot)
					if tx == null:
						continue
					var img := tx.get_image()
					if img == null:
						continue
					if img.is_compressed():
						img.decompress()
					if img.get_width() > 1024:
						img.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
					var ct := PortableCompressedTexture2D.new()
					ct.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, slot == BaseMaterial3D.TEXTURE_NORMAL, 0.85)
					bm.set_texture(slot, _persist(ct, DST + "tex/castle_%d_%d.res" % [n, slot]))
				bm.metallic = 0.0
				am.surface_set_material(si, _persist(bm, DST + "castle_mat_%d.tres" % n))
			tris += src.surface_get_array_len(si) / 3 if src.surface_get_array_index_len(si) == 0 else src.surface_get_array_index_len(si) / 3
		var mi := MeshInstance3D.new()
		mi.name = "Chateau_ruines_%d" % n
		mi.mesh = _save_mesh(am, "chateau_ruines_%d" % n)
		mi.transform = place * (pt[1] as Transform3D)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_add(mi)
		n += 1
	root.free()
	print("château en ruine (Meshy) : ", n, " maillage(s), échelle ", k)
	return true

## Toit à quatre pans (croupes), ardoise.
func _hip(base: Vector3, ln: float, wd: float, rise: float, ang: float, roof: Color) -> void:
	var bs := Basis(Vector3.UP, ang)
	var o := 0.45
	var p := func(x: float, y: float, z: float) -> Vector3:
		return base + bs * Vector3(x, y, z)
	var hl := ln * 0.5 + o
	var hw := wd * 0.5 + o
	var rl := maxf(hl - hw, 0.3)
	var c0: Vector3 = p.call(-hl, -0.25, -hw)
	var c1: Vector3 = p.call(hl, -0.25, -hw)
	var c2: Vector3 = p.call(hl, -0.25, hw)
	var c3: Vector3 = p.call(-hl, -0.25, hw)
	var r0: Vector3 = p.call(-rl, rise, 0.0)
	var r1: Vector3 = p.call(rl, rise, 0.0)
	var ctr: Vector3 = p.call(0.0, 0.0, 0.0)
	_tri_out(c0, c1, r1, ctr, roof)
	_tri_out(c0, r1, r0, ctr, roof)
	_tri_out(c2, c3, r0, ctr, roof)
	_tri_out(c2, r0, r1, ctr, roof)
	_tri_out(c1, c2, r1, ctr, roof)
	_tri_out(c3, c0, r0, ctr, roof)
	_quad(c1, c0, c3, c2, Color(0.3, 0.29, 0.28, PAINT))

## Petit élément plaqué sur un fût rond de rayon r à l'angle a (fenêtre, meurtrière, hublot).
func _on_ring(c: Vector3, r: float, a: float, y: float, sz: Vector3, col: Color) -> void:
	_box(c + Vector3(cos(a) * r, y, sin(a) * r), sz, PI * 0.5 - a, col)

## Couronne de consoles (mâchicoulis) et créneaux autour d'un fût rond.
func _crown(c: Vector3, y: float, r: float, n: int, col: Color, merlons := true) -> void:
	_cyl(c + Vector3(0, y - 0.9, 0), r - 0.5, r + 0.45, 0.9, n, col, false)    # encorbellement
	for k in n:
		var a := TAU * (k + 0.5) / n
		_on_ring(c, r - 0.15, a, y - 1.7, Vector3(0.5, 0.8, 0.6), col)       # consoles
	_cyl(c + Vector3(0, y, 0), r + 0.45, r + 0.45, 0.35, n, col)             # plateforme
	if merlons:
		for k in n:
			if k % 2 == 0:
				var a := TAU * k / n
				_on_ring(c, r + 0.3, a, y + 0.35, Vector3(TAU * (r + 0.3) / n * 0.95, 1.0, 0.45), col)

## Garde-corps métallique sombre (lisse + montants) autour d'un cercle.
func _rail(c: Vector3, y: float, r: float, n: int) -> void:
	var col := Color(0.14, 0.15, 0.16, PAINT)
	_cyl(c + Vector3(0, y + 1.0, 0), r, r, 0.07, n, col, false)
	for k in n:
		var a := TAU * k / n
		_on_ring(c, r, a, y, Vector3(0.06, 1.05, 0.06), col)

## Phare en mer (granit, façon phare du Four) : soubassement, fût conique en pierre de taille,
## petites fenêtres alignées, couronne à mâchicoulis et créneaux, lanterne vitrée à dôme.
## Rend la hauteur du foyer.
func _phare_mer(c: Vector3) -> float:
	var g := c.y
	var col := STONE
	_cyl(c + Vector3(0, -3.0, 0), 7.5, 6.6, 3.8, 24, col)                    # empattement
	_cyl(c + Vector3(0, 0.8, 0), 4.6, 3.4, 25.0, 24, col)                    # fût
	for k in 5:
		_on_ring(c, 4.4 - k * 0.24, -0.6, 3.5 + k * 4.6, Vector3(0.55, 1.1, 0.25), Color(0.07, 0.08, 0.09, PAINT))
		_on_ring(c, 4.4 - k * 0.24, -0.6, 3.5 + k * 4.6 - 0.65, Vector3(0.75, 0.15, 0.3), Color(0.8, 0.79, 0.76, PAINT))
	_on_ring(c, 4.6, -0.6, 0.8, Vector3(1.0, 2.0, 0.3), Color(0.1, 0.1, 0.1, PAINT))   # porte
	_crown(c, 26.6, 3.4, 16, col)
	_cyl(c + Vector3(0, 27.0, 0), 1.9, 1.9, 1.2, 16, col)                    # soubassement de lanterne
	_cyl(c + Vector3(0, 28.2, 0), 1.6, 1.6, 2.6, 16, Color(0.2, 0.22, 0.22, PAINT), false)   # montants
	_cyl(c + Vector3(0, 30.8, 0), 1.75, 0.25, 1.4, 16, Color(0.16, 0.17, 0.17, PAINT))     # dôme
	_cyl(c + Vector3(0, 32.2, 0), 0.08, 0.02, 1.2, 4, Color(0.16, 0.17, 0.17, PAINT))
	_rail(c, 27.0, 3.7, 24)
	obstacles.append([Vector2(c.x, c.z), Vector2(c.x, c.z), 7.2, g + 20.0, "Dans le phare !"])
	return g + 28.3

## Sémaphore à tour ronde (photo 1) : longère blanche basse à toit d'ardoise à croupes,
## encadrements de granit, tour cylindrique blanche plus haute, terrasse sombre, feu rouge.
## Rend la hauteur du feu.
func _sema_round(c: Vector3, ang: float) -> float:
	var bs := Basis(Vector3.UP, ang)
	var gmin := _ground_min(c.x, c.z, 9.0)
	var top := c.y
	var white := Color(0.93, 0.93, 0.91, PAINT)
	_box(Vector3(c.x, gmin - 0.5, c.z), Vector3(17.0, top - gmin + 4.3, 8.0), ang, white)
	_box(Vector3(c.x, gmin - 0.5, c.z), Vector3(17.2, top - gmin + 0.9, 8.2), ang, STONE)   # soubassement
	_hip(Vector3(c.x, top + 3.8, c.z), 17.0, 8.0, 3.4, ang, ROOF)
	_windows(Vector3(c.x, top, c.z), 17.0, 8.0, ang, 5, 1.9, Color(0.55, 0.47, 0.32, PAINT))
	var tw := c + bs * Vector3(9.5, 0.0, 0.5)
	var tg := _ground_min(tw.x, tw.z, 3.0)
	_cyl(Vector3(tw.x, tg - 0.6, tw.z), 2.6, 2.6, top - tg + 11.6, 20, white)
	_cyl(Vector3(tw.x, top + 9.0, tw.z), 2.62, 2.62, 1.1, 20, Color(0.3, 0.31, 0.32, PAINT), false)   # grilles
	_cyl(Vector3(tw.x, top + 11.0, tw.z), 2.75, 2.75, 0.3, 20, Color(0.2, 0.21, 0.22, PAINT))
	for k in 4:
		_on_ring(Vector3(tw.x, top, tw.z), 2.62, 2.6 + ang, 2.0 + k * 1.9, Vector3(0.35, 1.1, 0.12), Color(0.62, 0.16, 0.13, PAINT))
	_on_ring(Vector3(tw.x, top, tw.z), 2.62, 2.6 + ang + 0.5, 7.6, Vector3(0.8, 0.9, 0.12), Color(0.5, 0.42, 0.3, PAINT))
	_cyl(Vector3(tw.x, top + 11.3, tw.z), 0.6, 0.6, 0.5, 10, Color(0.2, 0.21, 0.22, PAINT))
	_cyl(Vector3(tw.x, top + 12.7, tw.z), 0.6, 0.0, 0.5, 10, Color(0.62, 0.16, 0.13, PAINT))
	_cyl(Vector3(tw.x, top + 11.3, tw.z) + Vector3(1.2, 0, 0), 0.04, 0.04, 3.0, 4, Color(0.2, 0.21, 0.22, PAINT))
	return top + 11.8

## Sémaphore à tour carrée (photo 2) : tour blanche à chaînes d'angle et bandeaux de granit,
## hublot rond, balcons, corniche et garde-corps en terrasse, ailes basses à toit d'ardoise.
func _sema_square(c: Vector3, ang: float) -> void:
	var bs := Basis(Vector3.UP, ang)
	var top := c.y
	var gmin := _ground_min(c.x, c.z, 6.0)
	var white := Color(0.92, 0.92, 0.9, PAINT)
	var hh := 17.0
	var w := 5.6
	_box(Vector3(c.x, gmin - 0.6, c.z), Vector3(w, top - gmin + hh, w), ang, white)
	# chaînes d'angle en granit (blocs alternés)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			for k in 16:
				var long := k % 2 == 0
				var q := c + bs * Vector3(sx * (w * 0.5 - 0.25), 0.0, sz * (w * 0.5 - 0.25))
				_box(Vector3(q.x, top + k * 1.06 - 0.3, q.z), Vector3(0.9 if long else 0.62, 1.0, 0.62 if long else 0.9), ang, STONE)
	# bandeaux et corniche
	_box(Vector3(c.x, top + 6.0, c.z), Vector3(w + 0.3, 0.4, w + 0.3), ang, STONE)
	_box(Vector3(c.x, top + 10.8, c.z), Vector3(w + 0.9, 0.5, w + 0.9), ang, STONE)
	_box(Vector3(c.x, top + hh - 0.6, c.z), Vector3(w + 1.3, 0.8, w + 1.3), ang, STONE)
	# garde-corps de la terrasse
	var dark := Color(0.14, 0.15, 0.16, PAINT)
	for side in 4:
		var bb := Basis(Vector3.UP, ang + side * PI * 0.5)
		var e := c + bb * Vector3(0.0, 0.0, w * 0.5 + 0.5)
		_box(Vector3(e.x, top + hh + 1.0, e.z), Vector3(w + 1.1, 0.07, 0.07), ang + side * PI * 0.5, dark)
		for k in 7:
			var q := c + bb * Vector3(-w * 0.5 - 0.5 + k * (w + 1.0) / 6.0, 0.0, w * 0.5 + 0.5)
			_box(Vector3(q.x, top + hh + 0.2, q.z), Vector3(0.06, 0.85, 0.06), ang, dark)
		# fenêtres, balcon à mi-hauteur, hublot en bas
		var f := c + bb * Vector3(0.0, 0.0, w * 0.5 + 0.03)
		_box(Vector3(f.x, top + 7.2, f.z), Vector3(1.2, 2.3, 0.1), ang + side * PI * 0.5, Color(0.08, 0.09, 0.1, PAINT))
		_box(Vector3(f.x, top + 12.0, f.z), Vector3(1.2, 2.3, 0.1), ang + side * PI * 0.5, Color(0.08, 0.09, 0.1, PAINT))
		if side % 2 == 0:
			var bal := c + bb * Vector3(0.0, 0.0, w * 0.5 + 0.5)
			_box(Vector3(bal.x, top + 10.9, bal.z), Vector3(2.4, 0.2, 1.0), ang + side * PI * 0.5, STONE)
			_box(Vector3(bal.x, top + 11.9, bal.z), Vector3(2.4, 0.07, 1.0), ang + side * PI * 0.5, dark)
		# oculus : cadre de granit et vitre sombre
		var fo := c + bb * Vector3(0.0, 0.0, w * 0.5 + 0.06)
		_box(Vector3(fo.x, top + 2.4, fo.z), Vector3(1.8, 1.8, 0.1), ang + side * PI * 0.5, STONE)
		_box(Vector3(fo.x, top + 2.65, fo.z) + bb * Vector3(0, 0, 0.04), Vector3(1.15, 1.3, 0.1), ang + side * PI * 0.5, Color(0.08, 0.09, 0.1, PAINT))
	_box(Vector3(c.x, top + hh + 0.2, c.z) + bs * Vector3(0.0, 0.0, 0.0), Vector3(0.12, 3.0, 0.12), ang, dark)   # mât
	# ailes basses
	for sx in [-1.0, 1.0]:
		var wc := c + bs * Vector3(sx * 8.5, 0.0, 0.8)
		var wg := _ground_min(wc.x, wc.z, 5.0)
		var wt := h(wc.x, wc.z)
		_box(Vector3(wc.x, wg - 0.5, wc.z), Vector3(10.0, wt - wg + 3.9, 6.5), ang, white)
		_gable(Vector3(wc.x, wt + 3.5, wc.z), 10.0, 6.5, 2.6, ang, ROOF, white)
		_windows(Vector3(wc.x, wt, wc.z), 10.0, 6.5, ang, 2, 1.7, Color(0.3, 0.32, 0.36, PAINT))
	# muret de granit devant
	var mw := c + bs * Vector3(0.0, 0.0, 9.0)
	_box(Vector3(mw.x, h(mw.x, mw.z) - 0.4, mw.z), Vector3(26.0, 1.4, 0.7), ang, STONE)

## Phare blanc élancé (photo 4) : base de granit appareillé, fût blanc, couronne de consoles,
## lanterne verte à toit pointu. Rend la hauteur du foyer.
func _phare_vert(c: Vector3) -> float:
	var g := _ground_min(c.x, c.z, 4.0)
	var top := c.y
	_cyl(Vector3(c.x, g - 0.8, c.z), 3.2, 2.9, top - g + 7.8, 24, STONE)
	_cyl(Vector3(c.x, top + 7.0, c.z), 2.9, 2.3, 23.0, 24, Color(0.92, 0.92, 0.9, PAINT))
	for k in 3:
		_on_ring(Vector3(c.x, top, c.z), 2.75 - k * 0.18, 0.9, 11.0 + k * 6.5, Vector3(0.4, 0.9, 0.2), Color(0.08, 0.09, 0.1, PAINT))
	_on_ring(Vector3(c.x, top, c.z), 3.2, 0.9, 0.0, Vector3(1.0, 2.2, 0.3), Color(0.12, 0.12, 0.12, PAINT))
	_crown(Vector3(c.x, top, c.z), 31.0, 2.3, 14, STONE, false)
	_cyl(Vector3(c.x, top + 31.35, c.z), 2.75, 2.75, 0.8, 14, STONE, false)    # parapet
	_cyl(Vector3(c.x, top + 31.35, c.z), 1.2, 1.2, 0.6, 14, STONE)
	_cyl(Vector3(c.x, top + 31.95, c.z), 1.15, 1.15, 2.0, 14, Color(0.18, 0.42, 0.26, PAINT), false)
	_cyl(Vector3(c.x, top + 33.95, c.z), 1.3, 0.15, 1.3, 14, Color(0.4, 0.38, 0.35, PAINT))
	_cyl(Vector3(c.x, top + 35.25, c.z), 0.12, 0.03, 0.6, 4, Color(0.2, 0.2, 0.2, PAINT))
	return top + 32.1

## Boîte orientée par une base quelconque (centre du bas).
func _obox(base: Vector3, sz: Vector3, bs: Basis, col: Color) -> void:
	var p := func(x: float, y: float, z: float) -> Vector3:
		return base + bs * Vector3(x * sz.x * 0.5, y * sz.y, z * sz.z * 0.5)
	var c := [p.call(-1, 0, -1), p.call(1, 0, -1), p.call(1, 0, 1), p.call(-1, 0, 1), p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1)]
	_quad(c[4], c[5], c[6], c[7], col)
	_quad(c[3], c[2], c[1], c[0], col)
	_quad(c[0], c[1], c[5], c[4], col)
	_quad(c[1], c[2], c[6], c[5], col)
	_quad(c[2], c[3], c[7], c[6], col)
	_quad(c[3], c[0], c[4], c[7], col)

func _ground_min(x: float, z: float, r: float) -> float:
	var m := h(x, z)
	for a in 8:
		var an := TAU * a / 8.0
		m = minf(m, h(x + cos(an) * r, z + sin(an) * r))
	return m

## Maison bretonne : longère enduite ou en granit, toit d'ardoise, deux cheminées de pignon.
func _house(x: float, z: float, ang: float, ln: float, wd: float, rng: RandomNumberGenerator) -> void:
	var g := _ground_min(x, z, ln * 0.5)
	var base := Vector3(x, g - 0.6, z)
	var walls := rng.randf_range(4.6, 6.2)
	var stone := rng.randf() < 0.62   # moitié granit apparent, moitié crépi blanc
	var wall := STONE if stone else Color(0.86 + rng.randf() * 0.05, 0.85 + rng.randf() * 0.04, 0.81 + rng.randf() * 0.03, PAINT)
	var top := h(x, z) + walls - (h(x, z) - g)
	_box(base, Vector3(ln, top - base.y, wd), ang, wall)
	var rbase := Vector3(x, top, z)
	_gable(rbase, ln, wd, wd * 0.55, ang, ROOF, wall)
	var bs := Basis(Vector3.UP, ang)
	for sx in [-0.5, 0.5]:
		var cp := rbase + bs * Vector3(ln * sx - signf(sx) * 0.5, 0.0, 0.0)
		_box(cp, Vector3(0.9, wd * 0.55 + 1.3, 1.4), ang, STONE)
	var shut: Color = [Color(0.36, 0.45, 0.52, 1.0), Color(0.42, 0.5, 0.44, 1.0), Color(0.88, 0.87, 0.83, 1.0), Color(0, 0, 0, 0)][rng.randi() % 4]
	_windows(Vector3(x, h(x, z), z), ln * 0.8, wd, ang, maxi(2, int(ln / 4.5)), 1.4, shut)
	if walls > 5.4:
		_windows(Vector3(x, h(x, z), z), ln * 0.6, wd, ang, maxi(1, int(ln / 6.0)), 3.9, Color(0, 0, 0, 0))
	# pignons : une fenêtre en bas, une lucarne sous le faîtage
	_windows(Vector3(x, h(x, z), z), wd * 0.6, ln, ang + PI * 0.5, 1, 1.4, shut)
	_windows(Vector3(x, h(x, z), z), wd * 0.6, ln, ang + PI * 0.5, 1, walls + 1.0, Color(0, 0, 0, 0))

func _buildings() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var nh := 0
	for hs in obj["houses"]:
		# le plan dessine les toits un peu gros : longères de 11-16 m sur 6-8 m
		_house(hs[0], hs[1], deg_to_rad(float(hs[2])), float(hs[3]) * 0.7, float(hs[4]) * 0.68, rng)
		nh += 1
	# (Grand Hôtel retiré à la demande de remi)
	# chapelle : nef en granit, clocher-mur, ardoise
	var ch := v2(obj["chapel"])
	var cg := _ground_min(ch.x, ch.y, 7.0)
	_box(Vector3(ch.x, cg - 0.5, ch.y), Vector3(14.0, h(ch.x, ch.y) - cg + 5.5, 7.0), 0.3, STONE)
	_gable(Vector3(ch.x, h(ch.x, ch.y) + 5.0, ch.y), 14.0, 7.0, 4.2, 0.3, ROOF, STONE)
	var bs := Basis(Vector3.UP, 0.3)
	var cw := Vector3(ch.x, h(ch.x, ch.y), ch.y) + bs * Vector3(-7.2, 0.0, 0.0)
	_box(cw, Vector3(1.0, 11.5, 4.2), 0.3, STONE)
	_cyl(cw + Vector3(0, 11.5, 0), 0.9, 0.0, 1.4, 4, STONE)
	# château de l'île du Château : ruines générées par Meshy (src/castle.glb) si présentes,
	# sinon château simplifié (corps de logis, deux tours rondes, enceinte basse)
	var cs := v2(obj["castle"])
	if _castle_glb(cs):
		cs = Vector2(1e6, 1e6)
	if cs.x < 1e5:
		var cs_g := _ground_min(cs.x, cs.y, 14.0)
		var ctop := h(cs.x, cs.y)
		_box(Vector3(cs.x, cs_g - 1.0, cs.y), Vector3(20.0, ctop - cs_g + 11.0, 12.0), 0.5, STONE)
		_gable(Vector3(cs.x, ctop + 10.0, cs.y), 20.0, 12.0, 6.5, 0.5, ROOF, STONE)
		var bc := Basis(Vector3.UP, 0.5)
		for sx in [-1.0, 1.0]:
			var tp := Vector3(cs.x, 0.0, cs.y) + bc * Vector3(sx * 11.0, 0.0, 6.5)
			var tg := h(tp.x, tp.z)
			_cyl(Vector3(tp.x, tg - 1.5, tp.z), 3.8, 3.6, 16.0, 14, STONE)
			_cyl(Vector3(tp.x, tg + 14.5, tp.z), 4.3, 0.0, 6.0, 14, ROOF)
		for k in 24:
			var a := TAU * k / 24.0
			var wp := Vector3(cs.x, 0.0, cs.y) + bc * Vector3(cos(a) * 26.0, 0.0, sin(a) * 19.0)
			var wg := h(wp.x, wp.z)
			if wg > 0.5:
				_box(Vector3(wp.x, wg - 1.0, wp.z), Vector3(7.0, 4.2, 1.2), -a + 0.5 + PI * 0.5, STONE)
	# phare de l'entrée : tour de granit en mer (façon phare du Four), sémaphores et phare vert
	var lh := v2(obj["lighthouse"])
	var lg := maxf(h(lh.x, lh.y), 0.5)
	var lamp_y := _phare_mer(Vector3(lh.x, lg, lh.y))
	var sm := v2(obj["semaphore"])
	var sema_y := _sema_round(Vector3(sm.x, h(sm.x, sm.y), sm.y), 0.25)
	var s2 := v2(obj["sema2"])
	_sema_square(Vector3(s2.x, h(s2.x, s2.y), s2.y), 0.6)
	var pv := v2(obj["phare_vert"])
	var green_y := _phare_vert(Vector3(pv.x, h(pv.x, pv.y), pv.y))
	# maison de garde du sentier des douaniers
	var gd := v2(obj["garde"])
	var gg := _ground_min(gd.x, gd.y, 5.0)
	_box(Vector3(gd.x, gg - 0.4, gd.y), Vector3(7.0, h(gd.x, gd.y) - gg + 4.0, 5.0), 0.1, STONE)
	_gable(Vector3(gd.x, h(gd.x, gd.y) + 3.6, gd.y), 7.0, 5.0, 2.6, 0.1, ROOF, STONE)
	# (arches de granit supprimées le 17 déc. à la demande de remi)
	var m := _st.commit()
	tris += m.surface_get_array_len(0) / 3
	m.surface_set_material(0, mat_build)
	var mi := MeshInstance3D.new()
	mi.name = "Bati"
	mi.mesh = _save_mesh(m, "bati")
	_add(mi)
	# feux : lanterne du phare et vigie du sémaphore
	var glow := SurfaceTool.new()
	_st = glow
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cyl(Vector3(lh.x, lamp_y, lh.y), 1.5, 1.5, 2.4, 16, Color(1, 1, 1, 1))
	_cyl(Vector3(sm.x, sema_y, sm.y) + Basis(Vector3.UP, 0.25) * Vector3(9.0, 0.0, 0.0), 0.55, 0.55, 0.9, 10, Color(1, 1, 1, 1))
	_cyl(Vector3(pv.x, green_y, pv.y), 1.05, 1.05, 1.6, 12, Color(1, 1, 1, 1))
	var gm := _st.commit()
	gm.surface_set_material(0, mat_glow)
	var gmi := MeshInstance3D.new()
	gmi.name = "Feux"
	gmi.mesh = _save_mesh(gm, "feux")
	_add(gmi)
	print("bâti : ", nh, " maisons + chapelle, château, 2 phares, 2 sémaphores, maison de garde")

# --- Aménagements : route, parapet, sentier, cales, ponton, pêcheries, parc à huîtres -------

func _ribbon(pts: Array, w: float, y_of: Callable, col: Color, wall_h := 0.0, wall_side := 0.0) -> void:
	# rééchantillonne la polyligne tous les 4 m (suit le relief)
	var dense: Array = []
	for k in pts.size() - 1:
		var a := v2(pts[k])
		var b := v2(pts[k + 1])
		var n := maxi(1, int(a.distance_to(b) / 4.0))
		for i in n:
			dense.append(a.lerp(b, float(i) / n))
	dense.append(v2(pts[-1]))
	for k in dense.size() - 1:
		var a: Vector2 = dense[k]
		var b: Vector2 = dense[k + 1]
		var d := (b - a).normalized()
		var nn := Vector2(-d.y, d.x) * w * 0.5
		var ya: float = y_of.call(a)
		var yb: float = y_of.call(b)
		var p0 := Vector3(a.x - nn.x, ya, a.y - nn.y)
		var p1 := Vector3(a.x + nn.x, ya, a.y + nn.y)
		var p2 := Vector3(b.x + nn.x, yb, b.y + nn.y)
		var p3 := Vector3(b.x - nn.x, yb, b.y - nn.y)
		_quad(p0, p3, p2, p1, col)
		if wall_h > 0.0:
			var s := nn.normalized() * wall_side * (w * 0.5 + 0.35)
			var c := Vector3((a.x + b.x) * 0.5 + s.x, minf(ya, yb) - 0.6, (a.y + b.y) * 0.5 + s.y)
			_box(c, Vector3(a.distance_to(b) + 0.05, wall_h + 0.6, 0.6), -atan2(d.y, d.x), STONE)

func _amenities() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# boulevard de la mer (seule route), parapet de granit côté mer
	var road_y := func(p: Vector2) -> float:
		return maxf(h(p.x, p.y), 0.9) + 0.12
	_ribbon(obj["road"], 6.0, road_y, Color(0.27, 0.27, 0.28, PAINT), 0.75, -1.0)
	# (sentier des douaniers retiré à la demande de remi)
	# cales de granit : de la terre jusqu'à 1,6 m d'eau
	for c in obj["cales"]:
		var a := v2(c[1])
		var b := v2(c[2])
		var d := (b - a).normalized()
		var a2 := a - d * 10.0
		var ya := maxf(h(a2.x, a2.y), 0.8) + 0.2
		var n := maxi(2, int(a2.distance_to(b) / 3.0))
		for i in n:
			var p := a2.lerp(b, (i + 0.5) / n)
			var y := lerpf(ya, -1.6, (i + 0.5) / n)
			_box(Vector3(p.x, minf(h(p.x, p.y), y) - 1.0, p.y), Vector3(a2.distance_to(b) / n + 0.1, y - minf(h(p.x, p.y), y) + 1.0, 6.5), -atan2(d.y, d.x), STONE)
	# ponton flottant du mouillage + catways
	var wood := Color(0.42, 0.37, 0.3, PAINT)
	var pts: Array = obj["ponton"]
	for k in pts.size() - 1:
		var a := v2(pts[k])
		var b := v2(pts[k + 1])
		var d := (b - a).normalized()
		var m := (a + b) * 0.5
		_box(Vector3(m.x, 0.05, m.y), Vector3(a.distance_to(b), 0.4, 2.6), -atan2(d.y, d.x), wood)
		var nn := int(a.distance_to(b) / 12.0)
		for i in nn + 1:
			var p := a.lerp(b, float(i) / maxf(nn, 1))
			_cyl(Vector3(p.x + d.y * 1.6, h(p.x, p.y), p.y - d.x * 1.6), 0.22, 0.22, 4.5 - h(p.x, p.y), 8, Color(0.3, 0.3, 0.3, PAINT))
		obstacles.append([a, b, 1.6, 0.6, "Dans le ponton !"])
	for e in obj["doigts"]:
		var a := v2(e[0])
		var b := v2(e[1])
		var d := (b - a).normalized()
		var m := (a + b) * 0.5
		_box(Vector3(m.x, 0.05, m.y), Vector3(a.distance_to(b), 0.35, 1.1), -atan2(d.y, d.x), wood)
		obstacles.append([a, b, 0.9, 0.5, "Dans le ponton !"])
	# pêcheries : murets de pierre en arc, à fleur d'eau
	for pl in obj["pecheries"]:
		var dense: Array = []
		for k in pl.size() - 1:
			var a := v2(pl[k])
			var b := v2(pl[k + 1])
			for i in 8:
				dense.append(a.lerp(b, i / 8.0))
		dense.append(v2(pl[-1]))
		for k in dense.size() - 1:
			var a: Vector2 = dense[k]
			var b: Vector2 = dense[k + 1]
			var d := (b - a).normalized()
			var m := (a + b) * 0.5
			var gy := h(m.x, m.y)
			_box(Vector3(m.x, gy - 0.3, m.y), Vector3(a.distance_to(b) + 0.4, 0.25 - gy + 0.3, 2.2), -atan2(d.y, d.x), STONE)
		obstacles.append([v2(pl[0]), v2(pl[1]), 1.4, 0.25, "Dans la pêcherie !"])
		obstacles.append([v2(pl[1]), v2(pl[2]), 1.4, 0.25, "Dans la pêcherie !"])
	# parc à huîtres : tables sur pieds, poches sombres
	for p in obj["huitres"]:
		var gy := h(p[0], p[1])
		_box(Vector3(p[0], gy, p[1]), Vector3(9.0, 0.75, 1.0), 0.05, Color(0.33, 0.31, 0.27, PAINT))
		_box(Vector3(p[0], gy + 0.75, p[1]), Vector3(8.6, 0.25, 0.9), 0.05, Color(0.14, 0.16, 0.12, PAINT))
	var m := _st.commit()
	m.surface_set_material(0, mat_build)
	var mi := MeshInstance3D.new()
	mi.name = "Amenagements"
	mi.mesh = _save_mesh(m, "amenagements")
	_add(mi)

# --- Bateaux au mouillage, bouées, casiers --------------------------------------------------

func _hull(pos: Vector3, yaw: float, ln: float, beam: float, col: Color, sail: bool) -> void:
	var bs := Basis(Vector3.UP, yaw)
	var st := 7
	var deck_y := 0.75
	var prev: Array = []
	for k in st + 1:
		var t := float(k) / st
		var x := (t - 0.5) * ln
		# largeur : pleine à l'arrière (tableau), pointue à l'étrave
		var hb := beam * 0.5 * pow(sin(PI * (0.12 + t * 0.88) * 0.5 + 0.2), 1.4) if t < 0.99 else 0.02
		var keel := -0.5 * sin(PI * t) - 0.1
		var ring := [bs * Vector3(x, deck_y, -hb), bs * Vector3(x, keel * 0.4, -hb * 0.8), bs * Vector3(x, keel, 0.0), bs * Vector3(x, keel * 0.4, hb * 0.8), bs * Vector3(x, deck_y, hb)]
		if not prev.is_empty():
			for i in 4:
				_quad(pos + prev[i + 1], pos + ring[i + 1], pos + ring[i], pos + prev[i], col)
			_quad(pos + prev[0], pos + ring[0], pos + ring[4], pos + prev[4], Color(0.72, 0.68, 0.6, PAINT))
		prev = ring
	if sail:
		_cyl(pos + bs * Vector3(ln * 0.1, deck_y, 0.0), 0.08, 0.05, ln * 1.35, 6, Color(0.8, 0.8, 0.8, PAINT))
		_box(pos + bs * Vector3(-ln * 0.12, deck_y + 1.3, 0.0), Vector3(ln * 0.42, 0.28, 0.3), yaw, Color(0.24, 0.3, 0.42, PAINT))
	else:
		_box(pos + bs * Vector3(-ln * 0.08, deck_y, 0.0), Vector3(ln * 0.35, 1.3, beam * 0.62), yaw, Color(0.86, 0.85, 0.82, PAINT))

func _boats() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	var hulls := [Color(0.9, 0.9, 0.88, PAINT), Color(0.9, 0.9, 0.88, PAINT), Color(0.2, 0.26, 0.36, PAINT), Color(0.55, 0.2, 0.16, PAINT), Color(0.3, 0.38, 0.32, PAINT)]
	for p in obj["boats"]:
		var yaw := deg_to_rad(30.0 + rng.randf_range(-25.0, 25.0))
		var sail := rng.randf() < 0.65
		var ln := rng.randf_range(7.0, 10.5) if sail else rng.randf_range(5.0, 7.0)
		_piv = Vector4(p[0], p[1], cos(yaw), -sin(yaw))
		_hull(Vector3(p[0], 0.0, p[1]), yaw, ln, ln * 0.33, hulls[rng.randi() % hulls.size()], sail)
		boat_sh.append([Vector4(p[0], p[1], cos(yaw), -sin(yaw)), Vector4(ln, ln * 0.33, ln * 1.35 + 0.75 if sail else 0.0, 0.0)])
		var bp := Vector2(p[0], p[1]) + Vector2(cos(-yaw), sin(-yaw)) * (ln * 0.5 + 4.0)
		_piv = Vector4(bp.x, bp.y, 1.0, 0.0)
		_cyl(Vector3(bp.x, -0.2, bp.y), 0.45, 0.45, 0.65, 8, Color(0.85, 0.85, 0.82, PAINT))
		obstacles.append([Vector2(p[0], p[1]) - Vector2(cos(-yaw), sin(-yaw)) * ln * 0.45, Vector2(p[0], p[1]) + Vector2(cos(-yaw), sin(-yaw)) * ln * 0.45, ln * 0.18 + 0.4, 0.9, "Dans un bateau !"])
	# casiers : bouées orange à fanion
	for p in obj["casiers"]:
		_piv = Vector4(p[0], p[1], 0.6, 0.8)
		_cyl(Vector3(p[0], -0.15, p[1]), 0.3, 0.3, 0.45, 8, Color(0.85, 0.36, 0.1, PAINT))
		_cyl(Vector3(p[0], 0.3, p[1]), 0.025, 0.025, 1.6, 4, Color(0.2, 0.2, 0.2, PAINT))
		_box(Vector3(p[0] + 0.25, 1.45, p[1]), Vector3(0.5, 0.35, 0.02), 0.0, Color(0.12, 0.12, 0.12, PAINT))
	# bouées jaunes de la zone de baignade, bouée météo du large
	for p in obj["swim"]:
		_piv = Vector4(p[0], p[1], 0.8, -0.6)
		_cyl(Vector3(p[0], -0.2, p[1]), 0.45, 0.45, 0.6, 10, Color(0.88, 0.72, 0.12, PAINT))
	var mt := v2(obj["meteo"])
	_piv = Vector4(mt.x, mt.y, 1.0, 0.0)
	_cyl(Vector3(mt.x, -0.8, mt.y), 3.0, 2.8, 1.8, 16, Color(0.86, 0.7, 0.1, PAINT))
	_cyl(Vector3(mt.x, 1.0, mt.y), 0.5, 0.3, 5.0, 8, Color(0.86, 0.7, 0.1, PAINT))
	_box(Vector3(mt.x, 4.2, mt.y), Vector3(1.6, 0.1, 0.1), 0.0, Color(0.2, 0.2, 0.2, PAINT))
	obstacles.append([mt, mt, 3.0, 1.0, "Dans la bouée !"])
	_piv = Vector4.INF
	var m := _st.commit()
	# remi 14 déc. : les bateaux au mouillage roulent de droite à gauche (dans le shader, gratuit)
	var mb := mat_build.duplicate() as ShaderMaterial
	mb.set_shader_parameter("boat_roll", 0.07)
	_persist(mb, DST + "porz_boat.tres")
	m.surface_set_material(0, mb)
	var mi := MeshInstance3D.new()
	mi.name = "Bateaux"
	mi.mesh = _save_mesh(m, "bateaux")
	_add(mi)

# --- Végétation : pins de Monterey près du village, touffes d'ajonc sur la lande -----------

## Triangle tourné vers l'extérieur (loin de ctr), quel que soit l'ordre donné.
func _tri_out(a: Vector3, b: Vector3, c: Vector3, ctr: Vector3, col: Color) -> void:
	if (c - a).cross(b - a).dot((a + b + c) / 3.0 - ctr) < 0.0:
		_tri(a, c, b, col)
	else:
		_tri(a, b, c, col)

# --- Végétation (17 déc., remi : style de l'île test, beaucoup moins d'arbres, LOD, zones sans arbres) ---
# Arbres procéduraux (scripts/world/tree_gen.gd, cartes alpha) en 3 niveaux de détail, chacun dans son
# MultiMesh à portée de visibilité. Le feuillu massif (espèce 8, sans tronc) fait le gros du couvert :
# 1 instance de 44 à 284 triangles à la place de 10 arbres. Rangement par cellules de 320 m.

## Distances (m) des 3 niveaux : [lod0 fin, lod1 début, lod1 fin, lod2 début, fin de portée]
const COAST_BAND := 230.0
const TREE_RANGES := {
	"masse": [0.0, 220.0, 620.0, 2200.0],
	"pin": [0.0, 180.0, 520.0, 1500.0],
	"chene": [0.0, 200.0, 520.0, 1100.0],
	"cypres": [0.0, 200.0, 520.0, 1000.0],
	"ajonc": [0.0, 130.0, 340.0, 560.0],
	"buisson": [0.0, 120.0, 320.0, 500.0],
	"oyat": [0.0, 100.0, 260.0, 420.0],
}
var tree_stats: Dictionary = {}     # nom de couche -> [instances, triangles lod0, triangles lod1, triangles lod2]
var _tree_pos := {}                 # nom de couche -> Array de Vector3 (pour l'estimation des coûts)

## Harmonie bretonne (île test) : verts pâles, peu saturés, écorce moins vive.
func _palette() -> void:
	var des := [0.08, 0.08, 0.08, 0.05, 0.40, 0.15, 0.20, 0.30, 0.08]
	var lift := [0.0, 0.0, 0.0, 0.0, 0.1, 0.0, 0.0, 0.0, 0.0]
	for sp in 9:
		var ms: Array = TG._mat(sp)
		var fm: ShaderMaterial = ms[1]
		fm.set_shader_parameter("desat", 1.0 - (1.0 - des[sp]) * 0.93)
		fm.set_shader_parameter("lift", lift[sp])
		var tn: Vector3 = fm.get_shader_parameter("tone")
		if sp < 4:
			fm.set_shader_parameter("tone", tn * Vector3(0.62, 0.74, 0.74))
			fm.set_shader_parameter("lift", 0.0)
		elif sp == 7:
			fm.set_shader_parameter("tone", Vector3(0.40, 0.50, 0.27))
		else:
			fm.set_shader_parameter("tone", tn * 0.78)
		var bm: StandardMaterial3D = ms[0]
		var c := bm.albedo_color
		var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
		bm.albedo_color = Color(lerpf(c.r, l, 0.4), lerpf(c.g, l, 0.4), lerpf(c.b, l, 0.4)) * 1.12
		# matériaux enregistrés une fois : les maillages les référencent au lieu de les recopier
		var names := ["ecorce", "feuillage", "lierre"]
		for k in 3:
			ms[k] = _persist(ms[k], DST + "mats/arbre_%d_%s.tres" % [sp, names[k]])
		TG._mats[sp] = ms

## Maillages d'une variante aux 3 niveaux de détail.
func _tree_variant(species: int, seed_: int, patch_n: int, patch_r: float) -> Array:
	var out: Array = []
	for lod in 3:
		var m: ArrayMesh
		if patch_n > 0:
			m = TG.make_patch(species, seed_, lod, patch_n, patch_r)
		else:
			m = TG.make(species, seed_, lod)
		out.append(_save_mesh(m, "arbre_%d_%d_%d" % [species, seed_, lod]))
	return out

## Points tirés au hasard, espacés d'au moins min_d, qui passent le test `ok(p, g, slope)`.
func _scatter(rng: RandomNumberGenerator, tries: int, max_n: int, min_d: float, ok: Callable, taken: Dictionary) -> Array:
	var out: Array = []
	var cs := min_d
	for k in tries:
		if out.size() >= max_n:
			break
		var p := Vector2(rng.randf_range(-1667.0, 1667.0), rng.randf_range(-1933.0, 1133.0))
		var g := h(p.x, p.y)
		var sl := Vector2(h(p.x + 4.0, p.y) - g, h(p.x, p.y + 4.0) - g).length()
		if not ok.call(p, g, sl):
			continue
		var cx := floori(p.x / cs)
		var cz := floori(p.y / cs)
		var clash := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var key := Vector2i(cx + dx, cz + dz)
				if taken.has(key) and (taken[key] as Vector2).distance_to(p) < min_d:
					clash = true
		if clash:
			continue
		taken[Vector2i(cx, cz)] = p
		out.append(p)
	return out

## Pose d'un type d'arbre : variantes tournantes, cellules de 320 m, 3 couches (une par LOD).
func _plant(parent: Node3D, tag: String, rng: RandomNumberGenerator, variants: Array, pts: Array, rng_key: String,
		scale_fn: Callable, sink: float, shadow_lods: int, lean := 0.0) -> void:
	var rg: Array = TREE_RANGES[rng_key]
	# instances (variante, transformation) ; la distance de visibilité est mesurée jusqu'à la boîte
	# englobante de la cellule : de grandes cellules ne créent pas de trous, seulement un peu de détail en trop
	var inst: Array = []
	for k in pts.size():
		var p: Vector2 = pts[k]
		var sc: Vector3 = scale_fn.call()
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		if lean != 0.0:
			b = b * Basis(Vector3(0, 0, 1), lean)
		b = b.scaled(sc)
		inst.append([k % variants.size(), Transform3D(b, Vector3(p.x, h(p.x, p.y) - sink, p.y))])
	# lod0 et lod1 : memes cellules (meme boite englobante donc jamais de trou), lod2 en cellules plus grandes
	var cell_sz := [128.0, 128.0, 256.0]
	var tri := [0, 0, 0]
	var positions: Array = []
	for lod in 3:
		var nv := variants.size() if lod < 2 else mini(variants.size(), 3)
		var cells := {}
		for e in inst:
			var v: int = int(e[0]) % nv
			var o: Vector3 = (e[1] as Transform3D).origin
			var key := Vector3i(floori(o.x / cell_sz[lod]), floori(o.z / cell_sz[lod]), v)
			if not cells.has(key):
				cells[key] = []
			cells[key].append(e[1])
		for key: Vector3i in cells:
			var lst: Array = cells[key]
			var mesh: ArrayMesh = variants[key.z][lod]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = lst.size()
			for i in lst.size():
				mm.set_instance_transform(i, lst[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d_%d_L%d" % [tag, key.x + 10, key.y + 10, key.z, lod]
			mmi.multimesh = mm
			# fondu croise entre niveaux : lod1 commence a la fin de lod0 (+40 m), lod2 recouvre largement lod1
			var b0 := 0.0
			if lod == 1:
				b0 = rg[1] + 40.0
			elif lod == 2:
				b0 = maxf(rg[1] + 80.0, rg[2] - 180.0)
			mmi.visibility_range_begin = b0
			mmi.visibility_range_end = rg[lod + 1]
			mmi.visibility_range_begin_margin = 0.0 if lod == 0 else (40.0 if lod == 1 else 80.0)
			mmi.visibility_range_end_margin = 40.0 if lod < 2 else 150.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod < shadow_lods else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add(mmi, parent)
			tri[lod] += lst.size() * TG.tri_count(mesh)
	for e in inst:
		positions.append((e[1] as Transform3D).origin)
	tree_stats[tag] = [inst.size(), tri[0], tri[1], tri[2], rg]
	_tree_pos[tag] = positions

func _vegetation() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DST + "mats"))
	_palette()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var splat := FileAccess.get_file_as_bytes(SRC + "splat.bin")
	var sp := func(p: Vector2, ch: int) -> int:
		var i := clampi(roundi((p.x - gx0) / step), 0, gw - 1)
		var j := clampi(roundi((p.y - gz0) / step), 0, gh - 1)
		return splat[(j * gw + i) * 4 + ch]
	# --- zones sans arbres : bâti, repères, cales, pontons, sauts, départs, plages, falaises, clairières
	var avoid: Array = []     # [centre, rayon]
	for hs in obj["houses"]:
		avoid.append([v2(hs), 42.0])
	for lm in [v2(obj["lighthouse"]), v2(obj["semaphore"]), v2(obj["sema2"]), v2(obj["phare_vert"]), v2(obj["castle"]), v2(obj["stage"]), v2(obj["chapel"]), v2(obj["garde"])]:
		avoid.append([lm, 75.0])
	for c in obj["cales"]:
		avoid.append([v2(c[1]), 60.0])
		avoid.append([v2(c[2]), 60.0])
	for p in obj["ponton"]:
		avoid.append([v2(p), 55.0])
	for j in obj["jumps"]:
		avoid.append([v2(j[2]), 60.0])
	avoid.append([v2(obj["free_spawn"]), 50.0])
	var free_of := func(p: Vector2, r_extra: float) -> bool:
		for av in avoid:
			if p.distance_squared_to(av[0]) < pow(av[1] + r_extra, 2.0):
				return false
		return true
	var wood := FastNoiseLite.new()        # grandes masses boisées / lande ouverte
	wood.seed = 31
	wood.frequency = 0.0042
	wood.fractal_octaves = 2
	var clear_n := FastNoiseLite.new()     # clairières : ~30 % de la terre sans aucun arbre
	clear_n.seed = 57
	clear_n.frequency = 0.0075
	var houses_v: Array = []
	for hs in obj["houses"]:
		houses_v.append(v2(hs))
	# bande côtière : pas d'arbre dans les terres (de la mer à moins de COAST_BAND m, sondes en étoile)
	var near_sea := func(p: Vector2) -> bool:
		for k in 12:
			var d := Vector2.from_angle(k * TAU / 12.0)
			for r in [60.0, 130.0, COAST_BAND]:
				if h(p.x + d.x * r, p.y + d.y * r) < -0.5:
					return true
		return false
	var tree_zone := func(p: Vector2, g: float, sl: float, gmin: float, slmax: float) -> bool:
		if g < gmin or sl > slmax:
			return false
		if not near_sea.call(p):
			return false
		if sp.call(p, 1) + sp.call(p, 3) > 70:      # galets et sable : plage
			return false
		if clear_n.get_noise_2dv(p) < -0.22:
			return false
		return free_of.call(p, 0.0)
	var taken := {}
	var root_p := Node3D.new(); root_p.name = "Pins"; _add(root_p)
	var root_f := Node3D.new(); root_f.name = "Feuillus"; _add(root_f)
	var root_m := Node3D.new(); root_m.name = "Masses"; _add(root_m)
	var root_a := Node3D.new(); root_a.name = "Ajoncs"; _add(root_a)
	var root_o := Node3D.new(); root_o.name = "Oyats"; _add(root_o)
	var sn := 1
	# feuillus massifs : le couvert boisé (gros dômes sans tronc, 5-14 m)
	var mass_v: Array = []
	for i in 3:
		mass_v.append(_tree_variant(TG.MASSE, 100 + i, 0, 0.0))
	for i in 2:
		mass_v.append(_tree_variant(TG.MASSE, 200 + i, 3, 6.0))     # lisière : 3 dômes fondus
	# amas : centres de bosquets dans la bande côtière, puis remplissage dense (dômes serrés, pins et chênes dedans)
	var centers := _scatter(rng, 200000, 75, 85.0, func(p: Vector2, g: float, sl: float) -> bool:
		return wood.get_noise_2dv(p) > -0.2 and tree_zone.call(p, g, sl, 3.6, 1.6), {})
	var taken_m := {}
	var masses: Array = []
	var pines: Array = []
	var oaks: Array = []
	var pin_taken := {}
	var oak_taken := {}
	for c: Vector2 in centers:
		var R := rng.randf_range(26.0, 58.0)
		var el := rng.randf_range(0.6, 1.0)
		var ang := rng.randf() * TAU
		var n_try := int(R * R * 0.9)
		var cnt := 0
		for k in n_try:
			if cnt >= 70:
				break
			# densité décroissante vers le bord de l'amas, forme allongée irrégulière
			var rr := R * sqrt(rng.randf())
			var th := rng.randf() * TAU
			var q := Vector2(cos(th) * rr, sin(th) * rr * el).rotated(ang)
			var p := c + q
			if rng.randf() > 1.0 - 0.55 * (rr / R):
				continue
			var g := h(p.x, p.y)
			var sl := Vector2(h(p.x + 4.0, p.y) - g, h(p.x, p.y + 4.0) - g).length()
			if not tree_zone.call(p, g, sl, 3.4, 1.8):
				continue
			var edge: bool = rr > R * 0.6
			var kind := 0     # 0 masse, 1 pin (lisière), 2 chêne (coeur)
			if edge and rng.randf() < 0.04 and g > 3.8 and sl < 1.9:
				kind = 1
			elif not edge and rng.randf() < 0.1 and g > 3.6 and sl < 1.5:
				kind = 2
			var md := 8.5 if kind == 0 else (20.0 if kind == 1 else 13.0)
			var tk: Dictionary = taken_m if kind == 0 else (pin_taken if kind == 1 else oak_taken)
			var cx := floori(p.x / md)
			var cz := floori(p.y / md)
			var clash := false
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					var key := Vector2i(cx + dx, cz + dz)
					if tk.has(key) and (tk[key] as Vector2).distance_to(p) < md:
						clash = true
			if clash:
				continue
			tk[Vector2i(cx, cz)] = p
			cnt += 1
			if kind == 0:
				masses.append(p)
			elif kind == 1:
				pines.append(p)
			else:
				oaks.append(p)
	print("amas : ", centers.size(), " masses ", masses.size(), " pins ", pines.size(), " chenes ", oaks.size())
	_plant(root_m, "Masse", rng, mass_v, masses, "masse", func() -> Vector3:
		var s := rng.randf_range(0.8, 1.25)
		return Vector3(s, s * rng.randf_range(0.8, 1.05), s), 0.35, 2)
	# pins maritimes en groupes, penchés par le vent d'ouest, houppiers aplatis
	var pin_v: Array = []
	for i in 5:
		pin_v.append(_tree_variant(TG.PINMAR, 300 + i, 5 + i % 3, 2.2))
	_plant(root_p, "Pins", rng, pin_v, pines, "pin", func() -> Vector3:
		var s := rng.randf_range(0.85, 1.1)
		return Vector3(s, s * rng.randf_range(0.62, 0.78), s), 0.15, 2, -0.13)
	# pins isolés tordus sur la lande exposée
	var piso_v: Array = []
	for i in 2:
		piso_v.append(_tree_variant(TG.PINMAR, 400 + i, 0, 0.0))
	var pisos := _scatter(rng, 60000, 45, 45.0, func(p: Vector2, g: float, sl: float) -> bool:
		var w := wood.get_noise_2dv(p)
		return w > -0.35 and w < 0.15 and tree_zone.call(p, g, sl, 6.0, 1.6), taken)
	_plant(root_p, "PinsIsoles", rng, piso_v, pisos, "pin", func() -> Vector3:
		var s := rng.randf_range(0.7, 0.9)
		return Vector3(s, s, s), 0.1, 2)
	# chênes (creux abrités)
	var oak_v: Array = []
	for i in 4:
		oak_v.append(_tree_variant(TG.CHENE, 500 + i, 0, 0.0))
	_plant(root_f, "Chenes", rng, oak_v, oaks, "chene", func() -> Vector3:
		var s := rng.randf_range(0.85, 1.2)
		return Vector3(s, s, s), 0.1, 2)
	# cyprès de Lambert et sapins : seulement aux abords des maisons (jardins), à l'écart des repères
	var gard: Array = []
	for hs in houses_v:
		for k in 2:
			var p: Vector2 = hs + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(48.0, 90.0)
			var g := h(p.x, p.y)
			if g > 3.5 and free_of.call(p, 0.0) and sp.call(p, 1) + sp.call(p, 3) < 70 and Vector2(h(p.x + 4.0, p.y) - g, h(p.x, p.y + 4.0) - g).length() < 1.5:
				gard.append(p)
	var cyp_v: Array = []
	for i in 2:
		cyp_v.append(_tree_variant(TG.CYPRES, 600 + i, 0, 0.0))
	var sap_v: Array = []
	for i in 2:
		sap_v.append(_tree_variant(TG.SAPIN, 700 + i, 0, 0.0))
	var half := gard.size() / 2
	_plant(root_f, "Cypres", rng, cyp_v, gard.slice(0, half), "cypres", func() -> Vector3:
		var s := rng.randf_range(0.8, 1.1)
		return Vector3(s, s, s), 0.1, 2)
	_plant(root_f, "Sapins", rng, sap_v, gard.slice(half), "cypres", func() -> Vector3:
		var s := rng.randf_range(0.8, 1.0)
		return Vector3(s, s, s), 0.1, 2)
	# lande : ajoncs en touffes, ronces, buissons
	var gor_v: Array = []
	for i in 3:
		gor_v.append(_tree_variant(TG.AJONC, 800 + i, 4 + i, 1.8))
	var gorse := _scatter(rng, 140000, 650, 9.0, func(p: Vector2, g: float, sl: float) -> bool:
		var w := wood.get_noise_2dv(p)
		return w < 0.2 and g > 2.8 and sl < 2.2 and sp.call(p, 1) + sp.call(p, 3) < 70 and free_of.call(p, -25.0) \
			and sin(p.x * 0.021 + sin(p.y * 0.013) * 2.0) * cos(p.y * 0.017 - p.x * 0.004) > 0.0, taken)
	_plant(root_a, "Ajonc", rng, gor_v, gorse, "ajonc", func() -> Vector3:
		var s := rng.randf_range(0.9, 1.4)
		return Vector3(s, s, s), 0.05, 1)
	var ron_v: Array = []
	for i in 2:
		ron_v.append(_tree_variant(TG.RONCE, 850 + i, 3, 1.6))
	var brambles := _scatter(rng, 60000, 110, 15.0, func(p: Vector2, g: float, sl: float) -> bool:
		var w := wood.get_noise_2dv(p)
		return w > -0.15 and w < 0.35 and tree_zone.call(p, g, sl, 3.0, 1.8), taken)
	_plant(root_a, "Ronces", rng, ron_v, brambles, "buisson", func() -> Vector3:
		var s := rng.randf_range(0.9, 1.2)
		return Vector3(s, s, s), 0.05, 1)
	var bu_v: Array = []
	for i in 3:
		bu_v.append(_tree_variant(TG.BUISSON, 900 + i, 0, 0.0))
	var bushes := _scatter(rng, 60000, 190, 12.0, func(p: Vector2, g: float, sl: float) -> bool:
		var w := wood.get_noise_2dv(p)
		return w > -0.3 and w < 0.4 and tree_zone.call(p, g, sl, 3.0, 1.9), taken)
	_plant(root_a, "Buissons", rng, bu_v, bushes, "buisson", func() -> Vector3:
		var s := rng.randf_range(0.8, 1.3)
		return Vector3(s, s, s), 0.05, 1)
	# oyats : dunes et haut de plage, enfoncés dans le sable, pas sur les pentes
	var oy_v: Array = []
	for i in 3:
		oy_v.append(_tree_variant(TG.OYAT, 950 + i, 6, 1.4))
	var oyats := _scatter(rng, 200000, 520, 6.0, func(p: Vector2, g: float, sl: float) -> bool:
		return g > 1.0 and g < 4.5 and sl < 0.9 and sp.call(p, 3) > 110 and sp.call(p, 0) < 60 and free_of.call(p, -20.0), taken)
	_plant(root_o, "Oyats", rng, oy_v, oyats, "oyat", func() -> Vector3:
		var s := rng.randf_range(0.9, 1.3)
		return Vector3(s, s, s), 0.22, 0)
	_branchages(rng, sp)
	var tot := 0
	for t in tree_stats:
		tot += int(tree_stats[t][0])
		print("  %-11s %5d instances  lod0 %8d  lod1 %7d  lod2 %7d tris (tous en portée)" % [t, tree_stats[t][0], tree_stats[t][1], tree_stats[t][2], tree_stats[t][3]])
	print("végétation : ", tot, " instances (avant : maquis 3359 + arbres 1058 + pins 195 + ajoncs 412 = 5024)")

## Branchages secs et petits troncs échoués en haut de plage (portée courte, ombres coupées).
func _branchages(rng: RandomNumberGenerator, sp: Callable) -> void:
	var node := Node3D.new()
	node.name = "Branchages"
	_add(node)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.4
	cm.bottom_radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 5
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/trees/bark_oak_c.jpg")
	mat.albedo_color = Color(0.62, 0.56, 0.50)
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/trees/bark_oak_n.jpg")
	mat.normal_scale = 1.4
	mat.roughness_texture = load("res://assets/trees/bark_oak_r.jpg")
	mat.roughness = 1.0
	mat.uv1_scale = Vector3(2.0, 1.5, 1.0)
	_persist(mat, DST + "mats/branchage.tres")
	cm.material = mat
	var cells := {}
	var n := 0
	for k in 60000:
		if n >= 700:
			break
		var p := Vector2(rng.randf_range(-1667.0, 1667.0), rng.randf_range(-1933.0, 1133.0))
		var g := h(p.x, p.y)
		if g < 0.5 or g > 2.2 or sp.call(p, 1) + sp.call(p, 3) < 150 or sp.call(p, 0) > 50:
			continue
		var big := rng.randf() < 0.14
		var r := rng.randf_range(0.10, 0.18) if big else rng.randf_range(0.02, 0.06)
		var ln := rng.randf_range(1.8, 3.6) if big else rng.randf_range(0.5, 2.0)
		var yaw := rng.randf() * TAU
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), PI * 0.5 + rng.randf_range(-0.12, 0.12)) * Basis.from_scale(Vector3(r * 2.0, ln, r * 2.0))
		var key := Vector2i(floori(p.x / 256.0), floori(p.y / 256.0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(Transform3D(b, Vector3(p.x, g + r * 0.4, p.y)))
		n += 1
	for key: Vector2i in cells:
		var lst: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cm
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Branchages_%d_%d" % [key.x + 10, key.y + 10]
		mmi.multimesh = mm
		mmi.visibility_range_end = 150.0
		mmi.visibility_range_end_margin = 30.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(mmi, node)
	print("branchages : ", n)


# --- Aperçu dans l'éditeur (retiré en jeu) --------------------------------------------------

func _preview() -> void:
	var pv := Node3D.new()
	pv.name = "Apercu_editeur"
	_add(pv)
	var env := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.42, 0.56, 0.72)
	ps.sky_horizon_color = Color(0.74, 0.79, 0.82)
	ps.ground_horizon_color = Color(0.6, 0.64, 0.66)
	sky.sky_material = ps
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.77, 0.8)
	env.fog_density = 0.00003
	var we := WorldEnvironment.new()
	we.name = "Ciel"
	we.environment = env
	_add(we, pv)
	var sun := DirectionalLight3D.new()
	sun.name = "Soleil"
	sun.rotation_degrees = Vector3(-38.0, 150.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 600.0
	_add(sun, pv)
	var water := MeshInstance3D.new()
	water.name = "Eau"
	var pm := PlaneMesh.new()
	pm.size = Vector2(18000.0, 18000.0)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.04, 0.13, 0.21, 0.8)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.08
	wm.metallic_specular = 0.6
	water.material_override = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(water, pv)
	var cam := Camera3D.new()
	cam.name = "Camera_apercu"
	cam.position = Vector3(-200.0, 90.0, -733.0)
	cam.far = 12000.0
	_add(cam, pv)
	cam.look_at_from_position(cam.position, Vector3(100.0, 5.0, 100.0))
