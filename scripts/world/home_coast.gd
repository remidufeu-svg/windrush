extends Node3D
## Décor breton de l'accueil (remi 16 déc.) : une crique de la côte de granit rose, construite
## en code autour du planchiste. Sable clair, estran mouillé, laisse de mer, deux pointes de
## granit couvertes de lande (ajonc, bruyère, herbe rase), blocs arrondis et îlots dans l'eau,
## galets. Palette ternie (rien de saturé). Aucune dépendance à la map : le décor est posé au
## large sur l'eau profonde, la mer et l'horizon sont ceux du jeu.
##
## Repère local = celui de home_scene (le planchiste est à l'origine, la mer est vers -Z, la
## terre vers +Z). SEA = hauteur de la mer dans ce repère (le planchiste est 46 cm au-dessus).
## Pas de class_name : preload.

## remi 17 déc. : la mer recule de 3 m derrière le planchiste (la planche touchait l'eau) :
## le sol de la plage monte de 20 cm sur ces 3 m, la mer est donc 20 cm plus bas
const SEA := -0.66
const SHORE_BACK := 3.0
const X_HALF := 62.0
const Z_MIN := -62.0
const Z_MAX := 40.0
const N_X := 150
const N_Z := 120

const SH_GROUND := preload("res://shaders/home_ground.gdshader")
const SH_GRANITE := preload("res://shaders/porz_rock.gdshader")
const SH_TUFT := preload("res://shaders/home_tuft.gdshader")
const SH_SCAN := preload("res://shaders/rock_scan.gdshader")
const TG := preload("res://scripts/world/tree_gen.gd")

## Rochers scannés (Poly Haven CC0, lots rochers_scans_b) : 3 LOD en .glb, granit teinté rose.
const SCAN_IDS := ["namaqualand_boulder_04", "namaqualand_boulder_03", "namaqualand_boulder_05", "namaqualand_boulder_06", "namaqualand_boulders_01", "rock_07", "stone_01"]
## Granit rose breton : teinte, saturation, gain (rock_scan.gdshader)
const GRANITE_TINT := Color(1.0, 0.98, 0.95)
const GRANITE_SAT := 0.55
const GRANITE_GAIN := 1.02

## Saturation générale du décor (1 = couleurs d'origine) : réglée par home_scene.
var sat := 0.88

var _noise := FastNoiseLite.new()
var _noise2 := FastNoiseLite.new()
var _mat_ground: ShaderMaterial
var _mat_granite: ShaderMaterial
var _mat_tuft: ShaderMaterial
var _scan_mats: Array[ShaderMaterial] = []
var _scan := {}   # id -> {meshes, aabb, mat}
var _clear: Array[Rect2] = []   # zones à garder dégagées (planchiste, matériel) : xz locaux

func _init() -> void:
	_noise.seed = 4711
	_noise.frequency = 1.0
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 4
	_noise2.seed = 99
	_noise2.frequency = 1.0
	_noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH

# ----------------------------------------------------------------------------------------
# Relief
# ----------------------------------------------------------------------------------------

## Rivage de la plage (z de la ligne d'eau) selon x : la crique est abritée au milieu, les
## pointes de granit avancent vers la mer de part et d'autre.
static func shore_z(x: float) -> float:
	var ax := maxf(absf(x) - 5.5, 0.0)
	return -4.2 - SHORE_BACK - minf(0.085 * ax * ax, 44.0)

## Hauteur du sol au point (x, z) du repère local.
func ground_h(x: float, z: float) -> float:
	var zs := shore_z(x)
	var d := z - zs
	var ax := absf(x)
	var a := smoothstep(7.5, 14.0, ax)                       # poids des pointes rocheuses
	var taper := 1.0 - smoothstep(34.0, 50.0, ax)            # les pointes finissent dans l'eau
	# plage : pente douce, un peu plus raide sous l'eau
	var b: float
	if d < 0.0:
		b = SEA + maxf(0.14 * d, -8.0)
	else:
		b = SEA + 0.11 * minf(d, 5.0) + 0.05 * maxf(d - 5.0, 0.0)
	b += 2.2 * smoothstep(14.0, 32.0, d) * (0.6 + 0.4 * _noise.get_noise_2d(x * 0.05, z * 0.05))
	b += 0.03 * _noise2.get_noise_2d(x * 0.8, z * 0.8) * (1.0 - a)
	# pointe de granit : falaise basse au bord, plateau de lande qui monte vers l'intérieur
	var r: float
	if d < 0.0:
		r = SEA + maxf(0.4 * d, -9.0)
	else:
		r = SEA + minf(d * 0.55, 2.4) + 2.6 * smoothstep(3.0, 17.0, d)
	var rug := _noise.get_noise_2d(x * 0.11, z * 0.11) * 1.1 + _noise2.get_noise_2d(x * 0.45, z * 0.45) * 0.35
	r += rug * smoothstep(0.0, 4.0, d + 1.5)
	var h := lerpf(b, r, a)
	# les pointes s'effacent en s'éloignant (taper), sans jamais creuser la plage
	return lerpf(SEA - 3.5, h, taper) if ax > 34.0 else h

# ----------------------------------------------------------------------------------------
# Construction
# ----------------------------------------------------------------------------------------

func build(clear_zones: Array[Rect2]) -> void:
	_clear = clear_zones
	_mat_ground = ShaderMaterial.new()
	_mat_ground.shader = SH_GROUND
	_mat_ground.set_shader_parameter("tex_sand", load("res://assets/textures/sand/Ground080_Color.jpg"))
	_mat_ground.set_shader_parameter("nrm_sand", load("res://assets/textures/sand/Ground080_NormalGL.jpg"))
	_mat_ground.set_shader_parameter("tex_soil", load("res://assets/textures/soil/Ground110_Color.jpg"))
	_mat_ground.set_shader_parameter("tex_weed", load("res://assets/textures/weed/Rock031_Color.jpg"))
	_mat_ground.set_shader_parameter("nrm_soil", load("res://assets/textures/soil/Ground110_NormalGL.jpg"))
	_mat_granite = ShaderMaterial.new()
	_mat_granite.shader = SH_GRANITE   # shaders/porz_rock.gdshader : le granit du jeu (lichens, pied mouillé, goémon)
	_mat_granite.set_shader_parameter("use_granite", true)
	_mat_granite.set_shader_parameter("tex_granite", load("res://assets/textures/rock/Rock030_Color.jpg"))
	_mat_granite.set_shader_parameter("nrm_granite", load("res://assets/textures/rock/Rock030_NormalGL.jpg"))
	_mat_tuft = ShaderMaterial.new()
	_mat_tuft.shader = SH_TUFT
	_mat_ground.set_shader_parameter("sand_col", Color(0.82, 0.74, 0.62))
	set_saturation(sat)
	_build_ground()
	_build_rocks()
	_build_trees()
	_build_tufts()
	_build_pebbles()
	_build_wrack()
	_build_driftwood()
	_build_foreground()

func set_saturation(s: float) -> void:
	sat = s
	for m: ShaderMaterial in [_mat_ground, _mat_tuft]:
		if m != null:
			m.set_shader_parameter("sat", s)

## Hauteur de la mer dans le monde (les matériaux dessinent mousse et estran à ce niveau).
func set_sea(world_y: float) -> void:
	if _mat_ground != null:
		_mat_ground.set_shader_parameter("sea_y", world_y)
	for m in _scan_mats:
		m.set_shader_parameter("sea_level", world_y)

func _axis(t: float, half: float, mid: float) -> float:
	return half * (mid * t + (1.0 - mid) * t * t * t)

func _build_ground() -> void:
	var nx := N_X + 1
	var nz := N_Z + 1
	var pos := PackedVector3Array()
	var col := PackedColorArray()
	var nor := PackedVector3Array()
	var idx := PackedInt32Array()
	pos.resize(nx * nz)
	col.resize(nx * nz)
	nor.resize(nx * nz)
	for j in nz:
		var tz := float(j) / N_Z * 2.0 - 1.0
		# z dense près de la ligne d'eau et du planchiste, large vers le fond
		var z := lerpf(Z_MIN, Z_MAX, 0.5 + 0.5 * (0.42 * tz + 0.58 * tz * tz * tz))
		for i in nx:
			var tx := float(i) / N_X * 2.0 - 1.0
			var x := _axis(tx, X_HALF, 0.32)
			var h := ground_h(x, z)
			var k := j * nx + i
			pos[k] = Vector3(x, h, z)
			# normale par différences finies
			var e := 0.25
			var nvec := Vector3(ground_h(x - e, z) - ground_h(x + e, z), 2.0 * e, ground_h(x, z - e) - ground_h(x, z + e)).normalized()
			nor[k] = nvec
			# poids : sable (plage basse), lande (hauts de pointes et arrière-plage), granit (falaise et bord de pointe)
			var d := z - shore_z(x)
			var a := smoothstep(7.5, 14.0, absf(x))
			var hs := h - SEA
			var sand := (1.0 - a) * (1.0 - smoothstep(6.0, 15.0, d))
			var rock := a * (1.0 - smoothstep(0.5, 1.7, hs)) + a * smoothstep(0.35, 0.7, 1.0 - nvec.y)
			var heath := 1.0 - clampf(sand, 0.0, 1.0)
			heath *= smoothstep(0.1, 1.0, hs + 0.2)
			var s2 := clampf(sand, 0.0, 1.0)
			var r2 := clampf(rock, 0.0, 1.0)
			col[k] = Color(s2 * (1.0 - r2), clampf(heath, 0.0, 1.0) * (1.0 - r2), r2 + 0.02 * (1.0 - s2))
	for j in N_Z:
		for i in N_X:
			var a0 := j * nx + i
			idx.append_array([a0, a0 + 1, a0 + nx, a0 + 1, a0 + nx + 1, a0 + nx])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Sol"
	mi.mesh = mesh
	mi.material_override = _mat_ground
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 80.0
	add_child(mi)

# ----------------------------------------------------------------------------------------
# Blocs de granit
# ----------------------------------------------------------------------------------------

## Bloc arrondi : sphère UV déformée par du bruit (grandes bosses douces + méplats), aplatie
## en dessous. Les normales viennent de la surface analytique (pas de couture).
## Bloc de granit arrondi, le même que celui des rochers du jeu (Porz Gwenn, tools/porz_bake.gd) :
## sphère géodésique bosselée, pied évasé, assise plate. 4 formes : boule, dalle, dôme fendu, bloc long.
func _rock_mesh(kind: int) -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in v.size():
		v[i] = (v[i] as Vector3).normalized()
	var f: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for _s in 4:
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
	var ns2 := FastNoiseLite.new()
	ns2.seed = kind * 29 + 3
	ns2.frequency = 4.0
	var sc: Vector3 = [Vector3(1.0, 0.8, 0.95), Vector3(1.3, 0.42, 1.0), Vector3(1.0, 0.95, 0.9), Vector3(1.45, 0.7, 0.8)][kind]
	var pv := PackedVector3Array()
	for p: Vector3 in v:
		var d := 1.0 + ns.get_noise_3dv(p * 1.3) * 0.22 + ns2.get_noise_3dv(p) * 0.035
		if kind == 2:
			d *= 1.0 - 0.12 * exp(-pow(p.x * 9.0, 2.0))   # fente
		var q := p * d
		var fl := clampf((0.15 - q.y) / 0.5, 0.0, 1.0)
		q.x *= 1.0 + 0.32 * fl
		q.z *= 1.0 + 0.32 * fl
		if q.y < -0.35:
			q.y = -0.35 + (q.y + 0.35) * 0.3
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
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Un scan : 3 maillages (lod0-2), boîte englobante, matériau granit rose.
func _scan_load(id: String) -> Dictionary:
	if _scan.has(id):
		return _scan[id]
	var ms: Array = []
	for l in 3:
		var n: Node = (load("res://rocks/%s/lod%d.glb" % [id, l]) as PackedScene).instantiate()
		var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
		ms.append(mi.mesh)
		n.free()
	var sm := ShaderMaterial.new()
	sm.shader = SH_SCAN
	sm.set_shader_parameter("tex_albedo", load("res://rocks/%s/diff.jpg" % id))
	sm.set_shader_parameter("tex_normal", load("res://rocks/%s/nor.jpg" % id))
	sm.set_shader_parameter("tex_arm", load("res://rocks/%s/arm.jpg" % id))
	sm.set_shader_parameter("alg_albedo", load("res://assets/textures/algae/Moss001_Color.jpg"))
	sm.set_shader_parameter("alg_normal", load("res://assets/textures/algae/Moss001_NormalGL.jpg"))
	sm.set_shader_parameter("granite_tint", Vector3(GRANITE_TINT.r, GRANITE_TINT.g, GRANITE_TINT.b))
	sm.set_shader_parameter("sat", GRANITE_SAT)
	sm.set_shader_parameter("gain", GRANITE_GAIN)
	sm.set_shader_parameter("alg_cover", 0.55)
	sm.set_shader_parameter("lichen_k", 0.4)
	_scan_mats.append(sm)
	var d := {"meshes": ms, "aabb": (ms[0] as ArrayMesh).get_aabb(), "mat": sm}
	_scan[id] = d
	return d

func _build_rocks() -> void:
	# [x, z, taille (x, y, z), cap, variante, enfoncement]
	var list := [
		# chaos de droite, derrière le matériel
		[7.2, -6.0, Vector3(1.9, 1.5, 1.7), 0.4, 0, 0.30],
		[9.4, -7.8, Vector3(1.4, 1.1, 1.3), 1.9, 1, 0.25],
		[6.0, -8.6, Vector3(2.6, 2.0, 2.3), 2.7, 2, 0.35],
		[8.6, -10.2, Vector3(3.1, 2.5, 2.7), 0.9, 3, 0.40],
		[11.8, -8.2, Vector3(1.7, 1.2, 1.6), 5.0, 1, 0.30],
		[5.0, -5.0, Vector3(0.8, 0.6, 0.75), 1.0, 0, 0.20],
		[10.2, -4.6, Vector3(1.1, 0.85, 1.0), 3.0, 2, 0.25],
		[13.5, -11.0, Vector3(2.6, 1.9, 2.3), 4.2, 3, 0.35],
		# chaos de gauche
		[-8.4, -6.4, Vector3(2.2, 1.7, 2.0), 0.2, 2, 0.30],
		[-10.8, -8.2, Vector3(3.2, 2.4, 2.8), 2.1, 3, 0.40],
		[-6.6, -5.4, Vector3(0.95, 0.75, 0.9), 4.0, 0, 0.20],
		[-13.4, -6.4, Vector3(2.0, 1.5, 1.8), 1.0, 1, 0.30],
		[-7.6, -9.4, Vector3(1.5, 1.2, 1.4), 3.4, 1, 0.30],
		# îlots et têtes de roche dans l'eau
		[-3.0, -17.0, Vector3(2.2, 1.5, 2.0), 0.5, 2, 0.55],
		[4.5, -24.0, Vector3(3.4, 2.4, 3.0), 2.2, 3, 0.60],
		[-14.0, -30.0, Vector3(4.6, 3.2, 4.0), 1.1, 0, 0.60],
		[19.0, -33.0, Vector3(5.2, 3.4, 4.5), 0.4, 1, 0.60],
		[-1.0, -46.0, Vector3(6.5, 3.8, 5.4), 2.9, 2, 0.65],
		[-26.0, -22.0, Vector3(2.8, 1.8, 2.5), 3.6, 3, 0.50],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	# éboulis le long des deux pointes : blocs de toutes tailles posés au pied et sur le bord
	for side in [-1.0, 1.0]:
		for k in 12:
			var x: float = side * rng.randf_range(13.0, 30.0)
			var z := shore_z(x) + rng.randf_range(-1.0, 3.5)
			var s := rng.randf_range(0.8, 2.6)
			list.append([x, z, Vector3(s * rng.randf_range(0.9, 1.4), s * rng.randf_range(0.7, 1.1), s * rng.randf_range(0.9, 1.4)), rng.randf() * TAU, rng.randi() % 4, rng.randf_range(0.25, 0.5)])
	# (id, proche ?) -> [transformations, couleurs]
	var groups := {}
	var variants: Array[ArrayMesh] = [_rock_mesh(0), _rock_mesh(1), _rock_mesh(2), _rock_mesh(3)]
	var root := Node3D.new()
	root.name = "Blocs"
	add_child(root)
	for e in list:
		var p := Vector2(e[0], e[1])
		if _in_clear(p):
			continue
		var sz: Vector3 = e[2]
		var big := maxf(sz.x, sz.z) >= 1.6
		if big:
			_old_block(root, variants[int(e[4])], p, sz, e)
			continue
		var pool: Array = [5, 6, 2, 3]
		var id: String = SCAN_IDS[pool[(int(e[4]) + int(absf(p.x) * 3.0)) % pool.size()]]
		var sd := _scan_load(id)
		var ab: AABB = sd["aabb"]
		var wmax := maxf(ab.size.x, ab.size.z)
		var y := ground_h(p.x, p.y)
		# sur une pente, le bloc s'assoit sur le point le plus bas de son emprise
		var rr := maxf(sz.x, sz.z) * 0.7
		for o in [Vector2(rr, 0), Vector2(-rr, 0), Vector2(0, rr), Vector2(0, -rr)]:
			y = minf(y, ground_h(p.x + o.x, p.y + o.y))
		var in_sea := p.y < shore_z(p.x) - 0.5
		y = maxf(y, SEA - 0.2 * sz.y) if in_sea else y
		if in_sea:
			sz.y *= 1.5
		var sx := 2.0 * sz.x / wmax
		var szz := 2.0 * sz.z / wmax
		var mean := (sx + szz) * 0.5
		var sy := clampf(sz.y * 1.25 / maxf(ab.size.y, 0.01), mean * 0.7, mean * 1.35)
		var bs := Basis(Vector3.UP, float(e[3])).scaled(Vector3(sx, sy, szz))
		var cen := Vector3(ab.position.x + ab.size.x * 0.5, ab.position.y, ab.position.z + ab.size.z * 0.5)
		var sink := float(e[5]) * sz.y * 1.3
		var org := Vector3(p.x, y - sink, p.y) - bs * cen
		var tint := rng.randf()
		var cu := Color(0.9 + 0.2 * tint, 0.92 + 0.12 * fmod(tint * 3.7, 1.0), 0.9 + 0.2 * fmod(tint * 5.3, 1.0), rng.randf())
		var near := Vector2(p.x, p.y).length() < 16.0
		var key := "%s|%d" % [id, 1 if near else 0]
		if not groups.has(key):
			groups[key] = []
		groups[key].append([Transform3D(bs, org), cu])
	for key: String in groups:
		var parts := key.split("|")
		var near := parts[1] == "1"
		var lst: Array = groups[key]
		var sd: Dictionary = _scan[parts[0]]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = (sd["meshes"] as Array)[0 if near else 1]
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i][0])
			mm.set_instance_custom_data(i, lst[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Scan_%s_%s" % [str(parts[0]).replace("namaqualand_", "n_"), "proche" if near else "loin"]
		mmi.multimesh = mm
		mmi.material_override = sd["mat"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 10.0
		root.add_child(mmi)

## Gros bloc : le même qu'hier (sphère bosselée, matériau granit du jeu, remi 17 déc. : "remets les rochers d'hier").
func _old_block(root: Node3D, mesh: ArrayMesh, p: Vector2, sz: Vector3, e: Array) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var bb := mesh.get_aabb()
	mi.material_override = _mat_granite
	var y := ground_h(p.x, p.y)
	var rr := maxf(sz.x, sz.z) * 0.7
	for o in [Vector2(rr, 0), Vector2(-rr, 0), Vector2(0, rr), Vector2(0, -rr)]:
		y = minf(y, ground_h(p.x + o.x, p.y + o.y))
	var in_sea := p.y < shore_z(p.x) - 0.5
	y = maxf(y, SEA - 0.2 * sz.y) if in_sea else y
	if in_sea:
		sz.y *= 1.5
	mi.transform = Transform3D(Basis(Vector3.UP, float(e[3])).scaled(sz), Vector3(p.x, y + sz.y * (-bb.position.y - float(e[5]) * bb.size.y - 0.1), p.y))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

# ----------------------------------------------------------------------------------------
# Végétation (arbres procéduraux tree_gen.gd) : pins, feuillus massifs, chênes, ajoncs, oyats
# ----------------------------------------------------------------------------------------

## Harmonie bretonne de l'île test (verts pâles, peu saturés), version accueil : un peu plus chaude.
func _tree_palette() -> void:
	var des := [0.08, 0.08, 0.08, 0.05, 0.40, 0.15, 0.20, 0.30, 0.08]
	for sp in 9:
		var ms: Array = TG._mat(sp)
		var fm: ShaderMaterial = ms[1]
		fm.set_shader_parameter("desat", 1.0 - (1.0 - des[sp]) * 0.93)
		var tn: Vector3 = fm.get_shader_parameter("tone")
		if sp < 4:
			fm.set_shader_parameter("tone", tn * Vector3(0.7, 0.8, 0.74))
		elif sp == 7:
			fm.set_shader_parameter("tone", Vector3(0.46, 0.55, 0.28))
		else:
			fm.set_shader_parameter("tone", tn * 0.85)

## Plante `n` individus de l'espèce sp : points tirés dans la zone, espacés de min_d, qui passent ok(x, z, h, a).
func _plant(tag: String, sp: int, seeds: Array, n: int, min_d: float, sc: Vector2, sink: float, ok: Callable, tries: int = 4000, area: Rect2 = Rect2(-56.0, -44.0, 112.0, 74.0)) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + sp * 31 + int(area.position.x * 7.0) + int(area.position.y * 3.0)
	var taken := {}
	var pts: Array[Vector3] = []
	var cs := min_d
	for _t in tries:
		if pts.size() >= n:
			break
		var x := rng.randf_range(area.position.x, area.end.x)
		var z := rng.randf_range(area.position.y, area.end.y)
		var h := ground_h(x, z)
		var a := smoothstep(7.5, 14.0, absf(x))
		if not ok.call(x, z, h, a):
			continue
		if _in_clear(Vector2(x, z)):
			continue
		var cx := floori(x / cs)
		var cz := floori(z / cs)
		var clash := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var k := Vector2i(cx + dx, cz + dz)
				if taken.has(k) and (taken[k] as Vector2).distance_to(Vector2(x, z)) < min_d:
					clash = true
		if clash:
			continue
		taken[Vector2i(cx, cz)] = Vector2(x, z)
		pts.append(Vector3(x, h - sink, z))
	if pts.is_empty():
		return 0
	var root := get_node_or_null("Vegetation") as Node3D
	if root == null:
		root = Node3D.new()
		root.name = "Vegetation"
		add_child(root)
	for v in seeds.size():
		var lst: Array[Transform3D] = []
		for i in pts.size():
			if i % seeds.size() == v:
				var s := rng.randf_range(sc.x, sc.y)
				lst.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s)), pts[i]))
		if lst.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = TG.make(sp, int(seeds[v]), 0)
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [tag, v]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 20.0
		root.add_child(mmi)
	return pts.size()

func _build_trees() -> void:
	_tree_palette()
	var inland := func(x: float, z: float, h: float, a: float, hmin: float, amin: float, dmin: float) -> bool:
		return a > amin and (h - SEA) > hmin and (z - shore_z(x)) > dmin
	# feuillus massifs : le gros du couvert sur les plateaux des pointes
	_plant("masse", TG.MASSE, [1, 2, 3, 4], 46, 6.5, Vector2(0.5, 1.0), 0.15,
		func(x, z, h, a): return inland.call(x, z, h, a, 1.5, 0.7, 5.0) and absf(x) > 15.0)
	# pins maritimes en lisière, penchés
	_plant("pin", TG.PINMAR, [1, 3, 5], 14, 8.0, Vector2(0.75, 1.05), 0.1,
		func(x, z, h, a): return inland.call(x, z, h, a, 1.7, 0.7, 7.0) and absf(x) > 18.0)
	_plant("chene", TG.CHENE, [2, 4], 8, 9.0, Vector2(0.7, 0.95), 0.1,
		func(x, z, h, a): return inland.call(x, z, h, a, 1.4, 0.7, 6.0) and absf(x) > 16.0)
	# ajoncs en fleur et buissons sur le bord des pointes
	_plant("ajonc", TG.AJONC, [1, 2], 90, 1.8, Vector2(0.8, 1.3), 0.05,
		func(x, z, h, a): return inland.call(x, z, h, a, 0.7, 0.45, 1.5))
	_plant("buisson", TG.BUISSON, [1, 2], 30, 2.5, Vector2(0.8, 1.2), 0.05,
		func(x, z, h, a): return inland.call(x, z, h, a, 0.9, 0.45, 2.0))
	# oyats : haut de plage et dunes
	_plant("oyat", TG.OYAT, [1, 2, 3], 80, 1.0, Vector2(0.8, 1.2), 0.05,
		func(x, z, h, a): return (z - shore_z(x)) > 5.5 and absf(x) > 3.5 and absf(x) < 40.0 and (h - SEA) < 2.4, 6000)

func _in_clear(p: Vector2) -> bool:
	for r in _clear:
		if r.has_point(p):
			return true
	return false

# ----------------------------------------------------------------------------------------
# Herbes de lande
# ----------------------------------------------------------------------------------------

func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var c_base := Color(0.16, 0.19, 0.10, 0.0)
	for b in 11:
		var ang := rng.randf() * TAU
		var dirv := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dirv.z, 0.0, dirv.x)
		var off := dirv * rng.randf_range(0.0, 0.07)
		var h := rng.randf_range(0.16, 0.38)
		var lean := rng.randf_range(0.04, 0.16)
		var w := rng.randf_range(0.016, 0.03)
		var tone := rng.randf_range(0.85, 1.15)
		var c_tip := Color(0.40 * tone, 0.43 * tone, 0.24 * tone, 1.0)
		var mid := Color(0.27 * tone, 0.30 * tone, 0.16 * tone, 0.5)
		var p0 := off - side * w
		var p1 := off + side * w
		var pm0 := off + dirv * lean * 0.3 + Vector3(0, h * 0.5, 0) - side * w * 0.7
		var pm1 := off + dirv * lean * 0.3 + Vector3(0, h * 0.5, 0) + side * w * 0.7
		var pt := off + dirv * lean + Vector3(0, h, 0)
		for tri in [[p0, c_base, p1, c_base, pm0, mid], [p1, c_base, pm1, mid, pm0, mid], [pm0, mid, pm1, mid, pt, c_tip]]:
			for q in 3:
				st.set_color(tri[q * 2 + 1])
				st.set_normal(Vector3.UP)
				st.add_vertex(tri[q * 2])
	return st.commit()

func _build_tufts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var xforms: Array[Transform3D] = []
	var tries := 0
	while xforms.size() < 4200 and tries < 60000:
		tries += 1
		# plus dense près de la caméra et sur les pointes ; un peu d'oyat sur le haut de plage
		var x := rng.randf_range(-48.0, 48.0)
		var z := rng.randf_range(-40.0, 12.0)
		var d := z - shore_z(x)
		var h := ground_h(x, z)
		var a := smoothstep(7.5, 14.0, absf(x))
		var hs := h - SEA
		var ok := false
		if a > 0.35 and hs > 0.9 and d > 1.2:
			ok = true
		elif d > 5.5 and absf(x) > 4.0:
			ok = rng.randf() < 0.4   # haut de plage : touffes d'oyat éparses
		if not ok:
			continue
		if _in_clear(Vector2(x, z)):
			continue
		# bruit de lande : des plages de sol nu, pas un tapis uniforme
		if _noise2.get_noise_2d(x * 0.3 + 40.0, z * 0.3) < -0.35:
			continue
		var s := rng.randf_range(0.8, 1.7) * (1.0 if a > 0.35 else 1.1)
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s)), Vector3(x, h - 0.02, z))
		xforms.append(t)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft_mesh()
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Lande"
	mmi.multimesh = mm
	mmi.material_override = _mat_tuft
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 60.0
	add_child(mmi)

# ----------------------------------------------------------------------------------------
# Galets
# ----------------------------------------------------------------------------------------

func _build_pebbles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 313
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 10
	sph.rings = 6
	var xforms: Array[Transform3D] = []
	var tries := 0
	while xforms.size() < 150 and tries < 6000:
		tries += 1
		var x := rng.randf_range(-16.0, 16.0)
		var zs := shore_z(x)
		var z := zs + rng.randf_range(0.3, 3.4)
		if _in_clear(Vector2(x, z)):
			continue
		var s := rng.randf_range(0.04, 0.16)
		var h := ground_h(x, z)
		xforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(1.0, 1.5), s * 0.6, s)), Vector3(x, h + s * 0.15, z)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sph
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Galets"
	mmi.multimesh = mm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.46, 0.43, 0.39)
	pm.roughness = 0.82
	mmi.material_override = pm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

# ----------------------------------------------------------------------------------------
# Laisse de mer : algues et bois flotté sur le sable (remi 17 déc.)
# ----------------------------------------------------------------------------------------

## Touffe d'algue échouée : quelques lanières plates, ondulées, couchées sur le sable, de
## l'olive sombre au brun roux (couleurs de sommets, matériau mouillé brillant).
func _weed_mesh(seed_i: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12 + rng.randi() % 7
	for b in n:
		var ang := rng.randf() * TAU
		var dv := Vector3(cos(ang), 0.0, sin(ang))
		var sd := Vector3(-dv.z, 0.0, dv.x)
		var ln := rng.randf_range(0.25, 0.7)
		var wd := rng.randf_range(0.03, 0.08)
		var wob := rng.randf_range(0.04, 0.12)
		var ph := rng.randf() * TAU
		var tone := rng.randf()
		var c_base := Color(0.10, 0.12, 0.035).lerp(Color(0.17, 0.10, 0.035), tone * 0.85)
		var c_tip := c_base.lightened(0.25)
		var seg := 6
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		for i in seg + 1:
			var t := float(i) / seg
			var c := dv * ln * t + sd * sin(t * 5.0 + ph) * wob + Vector3(0.0, 0.012 + 0.04 * sin(t * 3.1 + ph) * sin(t * 3.1 + ph), 0.0)
			var w := wd * (1.0 - 0.7 * t) * (1.0 + 0.4 * sin(t * 9.0 + ph))
			var l := c - sd * w
			var r := c + sd * w
			if i > 0:
				var col := c_base.lerp(c_tip, t)
				for q in [prev_l, l, prev_r, prev_r, l, r]:
					st.set_color(col)
					st.set_normal(Vector3.UP)
					st.add_vertex(q)
			prev_l = l
			prev_r = r
	return st.commit()

func _build_wrack() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var meshes: Array[ArrayMesh] = [_weed_mesh(11), _weed_mesh(23), _weed_mesh(37)]
	var lists: Array = [[], [], []]
	var tries := 0
	var want := 520
	var got := 0
	while got < want and tries < 20000:
		tries += 1
		var x := rng.randf_range(-30.0, 30.0)
		var zs := shore_z(x)
		# bande de laisse : dans le jet de rive et jusqu'à ~4 m au-dessus, plus dense près de l'eau
		var d := pow(rng.randf(), 1.7) * 6.5 - 0.6
		var z := zs + d
		if _in_clear(Vector2(x, z)):
			continue
		# quelques grandes plaques denses (bruit) plutôt qu'un semis uniforme
		if _noise2.get_noise_2d(x * 0.22 + 7.0, z * 0.5) < -0.1:
			continue
		var h := ground_h(x, z)
		var sc := rng.randf_range(0.6, 1.2)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, rng.randf_range(0.8, 1.3), sc))
		lists[got % 3].append(Transform3D(b, Vector3(x, h + 0.035, z)))
		got += 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic_specular = 0.15
	var root := Node3D.new()
	root.name = "Algues"
	add_child(root)
	for k in 3:
		var lst: Array = lists[k]
		if lst.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 10.0
		root.add_child(mmi)

## Bois flotté : branches blanchies, usées par la mer, échouées à la laisse de haute mer.
func _driftwood_mesh(seed_i: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := 7
	# tronc principal le long de +X, légèrement tordu, puis 1-2 départs de branche
	var parts: Array = [[Vector3.ZERO, Vector3(1, 0, 0), rng.randf_range(1.0, 1.7), rng.randf_range(0.05, 0.09)]]
	for bi in rng.randi_range(1, 3):
		var at := rng.randf_range(0.2, 0.7) * float(parts[0][2])
		var dv := Vector3(rng.randf_range(0.5, 1.0), rng.randf_range(0.0, 0.5), rng.randf_range(-1.0, 1.0)).normalized()
		parts.append([Vector3(at, 0.0, 0.0), dv, rng.randf_range(0.3, 0.7), rng.randf_range(0.025, 0.045)])
	for pt in parts:
		var btone := 0.85 + 0.3 * rng.randf()
		var o: Vector3 = pt[0]
		var dv: Vector3 = (pt[1] as Vector3).normalized()
		var ln: float = pt[2]
		var r0: float = pt[3]
		var up := Vector3.UP if absf(dv.y) < 0.9 else Vector3.RIGHT
		var sd := dv.cross(up).normalized()
		var uu := sd.cross(dv).normalized()
		var segs := 5
		for i in segs:
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var c0 := o + dv * ln * t0 + uu * sin(t0 * 3.0 + seed_i) * 0.03
			var c1 := o + dv * ln * t1 + uu * sin(t1 * 3.0 + seed_i) * 0.03
			var rr0 := r0 * (1.0 - 0.55 * t0)
			var rr1 := r0 * (1.0 - 0.55 * t1)
			for k in ring:
				var a0 := TAU * float(k) / ring
				var a1 := TAU * float(k + 1) / ring
				var p00 := c0 + (sd * cos(a0) + uu * sin(a0)) * rr0
				var p01 := c0 + (sd * cos(a1) + uu * sin(a1)) * rr0
				var p10 := c1 + (sd * cos(a0) + uu * sin(a0)) * rr1
				var p11 := c1 + (sd * cos(a1) + uu * sin(a1)) * rr1
				var col := Color(0.17, 0.14, 0.105) * btone
				col.a = 1.0
				for q in [p00, p01, p10, p01, p11, p10]:
					st.set_color(col)
					st.set_normal(((q - c0).normalized() + Vector3.UP * 0.3).normalized())
					st.add_vertex(q)
	return st.commit()

func _build_driftwood() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var meshes: Array[ArrayMesh] = [_driftwood_mesh(3), _driftwood_mesh(8), _driftwood_mesh(15), _driftwood_mesh(21)]
	var lists: Array = [[], [], [], []]
	var got := 0
	var tries := 0
	while got < 22 and tries < 4000:
		tries += 1
		var x := rng.randf_range(-14.0, 14.0)
		var z := shore_z(x) + rng.randf_range(0.8, 6.0)
		if _in_clear(Vector2(x, z)):
			continue
		var s := rng.randf_range(0.8, 1.5)
		# couché sur le sable, un bout un peu enfoncé, à peu près parallèle à la plage
		var yaw := rng.randf_range(-0.6, 0.6) + (PI if rng.randf() < 0.5 else 0.0)
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, rng.randf_range(-0.08, 0.08)) * Basis.from_scale(Vector3(s, s, s))
		lists[got % 4].append(Transform3D(b, Vector3(x, ground_h(x, z) + 0.05, z)))
		got += 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	var root := Node3D.new()
	root.name = "BoisFlotte"
	add_child(root)
	for k in 4:
		var lst: Array = lists[k]
		if lst.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.extra_cull_margin = 10.0
		root.add_child(mmi)

# ----------------------------------------------------------------------------------------
# Premier plan : arbustes et herbes de plage entre la caméra et le planchiste (remi 17 déc.)
# ----------------------------------------------------------------------------------------

func _build_foreground() -> void:
	var any := func(_x: float, _z: float, _h: float, _a: float) -> bool: return true
	# deux massifs sur les bords du cadre : le centre reste dégagé pour voir le planchiste
	for zone in [Rect2(-8.0, 3.4, 5.4, 2.8), Rect2(4.8, 3.2, 5.6, 3.0)]:
		_plant("fg_oyat", TG.OYAT, [1, 2, 3], 16, 0.9, Vector2(0.9, 1.5), 0.04, any, 3000, zone)
		_plant("fg_buisson", TG.BUISSON, [1, 2], 4, 2.0, Vector2(0.3, 0.5), 0.04, any, 3000, zone)
		_plant("fg_ajonc", TG.AJONC, [1, 2], 3, 2.0, Vector2(0.4, 0.6), 0.04, any, 3000, zone)
