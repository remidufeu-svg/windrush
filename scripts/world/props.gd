class_name Props
extends Node3D
## Décor simple et cohérent : phare sur l'îlot, club de voile (murs blancs, ardoise, volets bleus),
## cale de mise à l'eau, ponton sur pieux, blocs de granit, mât à pavillon qui indique le vent.

const PONTON_X := -110.0
const PONTON_Z0 := 14.0
const PONTON_Z1 := -72.0
const CLUB := Vector3(-165.0, 0.0, 72.0)

var terrain: Terrain
var flag: MeshInstance3D
var flag_mat: ShaderMaterial
## Obstacles pour la planche : segments (a, b, demi-largeur, hauteur du dessus)
var obstacles: Array = []

func _mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

## Matériau PBR d'un emplacement (assets/textures/<slot>), teinté ; couleur unie si absent.
## Triplanaire en coordonnées monde : pas de déformation sur les blocs mis à l'échelle.
func _pbr(slot: String, tint: Color, rough := 0.85, uv := 0.5) -> StandardMaterial3D:
	var m := _mat(tint, rough)
	var p := Terrain.load_pbr(slot)
	if p.has("albedo"):
		m.albedo_texture = p["albedo"]
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_triplanar_sharpness = 4.0
		m.uv1_scale = Vector3(uv, uv, uv)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if p.has("normal"):
		m.normal_enabled = true
		m.normal_texture = p["normal"]
		m.normal_scale = 0.9
	if p.has("rough"):
		m.roughness_texture = p["rough"]
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
		m.roughness = 1.0
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	add_child(mi)
	return mi

func _cyl(top: float, bottom: float, h: float, pos: Vector3, mat: Material, segs := 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

func build(p_terrain: Terrain) -> void:
	terrain = p_terrain
	_lighthouse()
	_club()
	_slipway()
	_boulders()
	_flag()
	_danger_buoys()
	_swim_buoys()
	_barges()

func _lighthouse() -> void:
	var p := Terrain.LIGHTHOUSE
	var g := terrain.height(p.x, p.y)
	var white := _mat(Color(0.93, 0.93, 0.9), 0.7)
	var red := _mat(Color(0.72, 0.12, 0.1), 0.6)
	var black := _mat(Color(0.08, 0.08, 0.09), 0.5)
	var granite := _pbr("boulder", Color(0.95, 0.88, 0.85), 0.9, 0.35)
	_cyl(4.6, 5.2, 4.0, Vector3(p.x, g + 1.0, p.y), granite)
	_cyl(2.5, 3.4, 22.0, Vector3(p.x, g + 14.0, p.y), white)
	_cyl(2.55, 2.55, 3.0, Vector3(p.x, g + 20.5, p.y), red)
	_cyl(3.3, 3.3, 0.35, Vector3(p.x, g + 25.2, p.y), black)
	var lantern := _cyl(1.7, 1.7, 2.6, Vector3(p.x, g + 26.7, p.y), _mat(Color(0.85, 0.8, 0.55), 0.1))
	var lm := lantern.material_override as StandardMaterial3D
	lm.emission_enabled = true
	lm.emission = Color(1.0, 0.9, 0.6)
	lm.emission_energy_multiplier = 0.6
	_cyl(0.3, 2.0, 1.4, Vector3(p.x, g + 28.7, p.y), red)
	# petite maison de gardien
	_box(Vector3(7, 3.5, 5), Vector3(p.x - 9.0, g + 1.2, p.y + 4.0), white)
	_roof(Vector3(p.x - 9.0, g + 3.0, p.y + 4.0), Vector3(7.6, 2.2, 5.6))

func _roof(pos: Vector3, size: Vector3, rot_y := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = _mat(Color(0.2, 0.22, 0.26), 0.55)
	mi.position = pos + Vector3(0, size.y * 0.5, 0)
	mi.rotation.y = rot_y
	add_child(mi)

func _club() -> void:
	var g := terrain.height(CLUB.x, CLUB.z)
	var base := Vector3(CLUB.x, g, CLUB.z)
	var white := _mat(Color(0.92, 0.91, 0.87), 0.8)
	var blue := _mat(Color(0.12, 0.3, 0.52), 0.6)
	var granite := _pbr("brick", Color(0.9, 0.86, 0.82), 0.9, 0.45)
	_box(Vector3(20.5, 1.6, 11.5), base + Vector3(0, -0.2, 0), granite)
	_box(Vector3(20, 5.5, 11), base + Vector3(0, 3.3, 0), white)
	_roof(base + Vector3(0, 6.05, 0), Vector3(21.0, 3.6, 12.0), PI * 0.5 * 0.0)
	# volets et portes bleus côté mer (nord = -Z)
	for i in 5:
		var x := -8.0 + i * 4.0
		_box(Vector3(1.4, 1.6, 0.15), base + Vector3(x, 4.2, -5.55), blue)
	_box(Vector3(5.0, 3.0, 0.15), base + Vector3(0, 2.0, -5.55), blue)
	# terrasse en bois
	_box(Vector3(20, 0.3, 6), base + Vector3(0, 0.6, -8.5), _pbr("wood", Color(0.85, 0.8, 0.75), 0.8, 0.4))
	# râtelier de planches devant le club
	var rack := _mat(Color(0.35, 0.36, 0.38), 0.6, 0.6)
	_box(Vector3(8, 0.08, 0.08), base + Vector3(9, 1.6, -12.5), rack)
	_box(Vector3(8, 0.08, 0.08), base + Vector3(9, 1.6, -14.3), rack)
	var cols := [Color(0.95, 0.45, 0.2), Color(0.15, 0.5, 0.7), Color(0.9, 0.9, 0.9), Color(0.2, 0.2, 0.22)]
	for i in 4:
		_box(Vector3(0.62, 0.1, 2.3), base + Vector3(6.0 + i * 1.8, 1.72, -13.4), _mat(cols[i], 0.4))

func _ponton() -> void:
	var wood := _mat(Color(0.42, 0.33, 0.25), 0.85)
	var post := _mat(Color(0.25, 0.2, 0.16), 0.9)
	var deck_y := 1.9
	var length := PONTON_Z0 - PONTON_Z1
	var planks := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var pb := BoxMesh.new()
	pb.size = Vector3(3.0, 0.08, 0.26)
	mm.mesh = pb
	var n := int(length / 0.3)
	mm.instance_count = n
	for i in n:
		var z := PONTON_Z0 - i * 0.3
		var gy := maxf(terrain.height(PONTON_X, z) + 0.3, deck_y)
		mm.set_instance_transform(i, Transform3D(Basis().rotated(Vector3.UP, randf_range(-0.01, 0.01)), Vector3(PONTON_X, gy, z)))
	planks.multimesh = mm
	planks.material_override = wood
	add_child(planks)
	var posts := MultiMeshInstance3D.new()
	var pm := MultiMesh.new()
	pm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.top_radius = 0.13
	cm.bottom_radius = 0.15
	cm.height = 1.0
	cm.radial_segments = 8
	pm.mesh = cm
	var np := int(length / 4.0) * 2
	pm.instance_count = np
	for i in np / 2:
		var z := PONTON_Z0 - i * 4.0
		var gy := terrain.height(PONTON_X, z)
		var h := deck_y + 0.6 - gy
		for s in 2:
			var x := PONTON_X + (1.35 if s == 0 else -1.35)
			var b := Basis().scaled(Vector3(1, h, 1))
			pm.set_instance_transform(i * 2 + s, Transform3D(b, Vector3(x, gy + h * 0.5, z)))
	posts.multimesh = pm
	posts.material_override = post
	add_child(posts)
	obstacles.append([Vector2(PONTON_X, PONTON_Z0), Vector2(PONTON_X, PONTON_Z1), 1.8, deck_y + 0.6])

func _slipway() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := CLUB.x + 16.0
	var steps := 40
	for i in steps:
		var z0 := lerpf(CLUB.z - 14.0, -18.0, float(i) / steps)
		var z1 := lerpf(CLUB.z - 14.0, -18.0, float(i + 1) / steps)
		var y0 := terrain.height(x0, z0) + 0.06
		var y1 := terrain.height(x0, z1) + 0.06
		var a := Vector3(x0 - 2.5, y0, z0)
		var b := Vector3(x0 + 2.5, y0, z0)
		var c := Vector3(x0 - 2.5, y1, z1)
		var d := Vector3(x0 + 2.5, y1, z1)
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
		st.add_vertex(b); st.add_vertex(c); st.add_vertex(d)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _pbr("gravel", Color(0.9, 0.9, 0.88), 0.9, 0.5)
	add_child(mi)

func _rock_mesh() -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radial_segments = 10
	sm.rings = 6
	var arr := sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.frequency = 1.6
	for i in v.size():
		var p := v[i]
		v[i] = p * (1.0 + n.get_noise_3dv(p * 1.3) * 0.35) * Vector3(1.2, 0.75, 1.0)
	arr[Mesh.ARRAY_VERTEX] = v
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_normals()
	return st.commit()

func _boulders() -> void:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _rock_mesh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var list := []
	var tries := 0
	# chaos de granit : amas de blocs arrondis empilés le long des côtes rocheuses
	while list.size() < 520 and tries < 9000:
		tries += 1
		var x := rng.randf_range(-1000.0, 1000.0)
		if absf(x) < 235.0:
			continue
		var z := terrain.shore_z(x) + rng.randf_range(-40.0, 10.0)
		var h := terrain.height(x, z)
		if h < -2.0 or h > 6.0:
			continue
		var n := rng.randi_range(2, 6)
		for k in n:
			var s := rng.randf_range(0.6, 4.2) * (1.0 if k == 0 else 0.7)
			var off := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * s * 1.6
			var hh := terrain.height(x + off.x, z + off.z)
			var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.25, 0.25)).scaled(Vector3(s, s * rng.randf_range(0.7, 1.1), s))
			list.append(Transform3D(b, Vector3(x + off.x, hh - s * 0.25 + (s * 0.5 if k > 2 else 0.0), z + off.z)))
	# galets en haut de plage, aux deux extrémités
	for i in 160:
		var x := rng.randf_range(-245.0, 245.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		if absf(x) < 150.0:
			continue
		var z := terrain.shore_z(x) + rng.randf_range(18.0, 40.0)
		var s := rng.randf_range(0.12, 0.35)
		list.append(Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, terrain.height(x, z) - s * 0.2, z)))
	# éboulis au pied des parois : gros blocs tombés et pierrailles, plus denses sous les ravines
	for fp: Vector3 in terrain.cliff_foot:
		var n_sc := rng.randi_range(3, 7)
		for k in n_sc:
			var big := k == 0 and rng.randf() < 0.45
			var s := rng.randf_range(2.2, 4.5) if big else rng.randf_range(0.35, 1.6)
			var x := fp.x + rng.randf_range(-3.5, 3.5)
			var z := fp.z + rng.randf_range(-7.0, 1.0)
			var hh := maxf(terrain.height(x, z), fp.y - 2.0)
			var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.4, 0.4)) \
				.scaled(Vector3(s * rng.randf_range(0.8, 1.3), s * rng.randf_range(0.55, 0.9), s))
			list.append(Transform3D(b, Vector3(x, hh - s * 0.2, z)))
	# têtes de roche des récifs : amas serrés qui découvrent, posés sur les têtes solides
	for rf in Terrain.REEF_HEADS:
		for k in 14:
			var a := rng.randf() * TAU
			var rr: float = rf.z * sqrt(rng.randf()) * 0.6
			var x: float = rf.x + cos(a) * rr
			var z: float = rf.y + sin(a) * rr
			var h := terrain.height(x, z)
			var s := rng.randf_range(0.8, 2.6)
			list.append(Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.8, s)), Vector3(x, h - s * 0.15, z)))
	for r in Terrain.ROCKS:
		for k in 8:
			var a := rng.randf() * TAU
			var rr: float = r.z * rng.randf_range(0.6, 1.05)
			var x: float = r.x + cos(a) * rr
			var z: float = r.y + sin(a) * rr
			var h := terrain.height(x, z)
			var s := rng.randf_range(1.0, 3.0)
			list.append(Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, h - s * 0.3, z)))
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	mmi.multimesh = mm
	mmi.material_override = _pbr("boulder", Color(1.0, 0.9, 0.86), 0.9, 0.4)
	add_child(mmi)

func _flag() -> void:
	var base := Vector3(-128.0, 0.0, 30.0)
	base.y = terrain.height(base.x, base.z)
	_cyl(0.06, 0.08, 9.0, base + Vector3(0, 4.5, 0), _mat(Color(0.9, 0.9, 0.9), 0.4, 0.5), 8)
	flag = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.8, 1.1)
	q.subdivide_width = 12
	q.subdivide_depth = 4
	flag.mesh = q
	flag_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform float wind = 8.0;
uniform vec3 col : source_color = vec3(0.1, 0.1, 0.12);
void vertex() {
	float u = UV.x;
	float w = sin(TIME * (3.0 + wind * 0.4) - u * 7.0) * 0.12 * u * (0.4 + wind * 0.06);
	VERTEX.z += w;
}
void fragment() {
	// pavillon de club inspiré de la voile fédérale : fond blanc, deux voiles stylisées
	// bleue et rouge qui montent en courbe depuis le bas du guindant, liseré bleu au bas.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec3 white = vec3(0.95, 0.95, 0.93);
	vec3 blue = vec3(0.05, 0.17, 0.48);
	vec3 red = vec3(0.84, 0.1, 0.14);
	vec3 c = white;
	// voile bleue : triangle à chute courbe
	float x0 = 0.18, x1 = 0.58;
	float lb = mix(x0, x1, uv.y * uv.y * 0.15);
	float chute_b = x0 + (x1 - x0) * (1.0 - uv.y) + 0.12 * sin(3.1416 * uv.y);
	if (uv.y > 0.18 && uv.y < 0.92 && uv.x > lb && uv.x < chute_b) c = blue;
	// voile rouge, décalée derrière
	float lr = chute_b + 0.04;
	float chute_r = 0.42 + 0.46 * (1.0 - uv.y) + 0.1 * sin(3.1416 * uv.y);
	if (uv.y > 0.18 && uv.y < 0.78 && uv.x > lr && uv.x < chute_r) c = red;
	// vague bleue en bas
	float wave = 0.1 + 0.03 * sin(uv.x * 12.0);
	if (uv.y < wave) c = blue;
	ALBEDO = c;
	ROUGHNESS = 0.8;
}
"""
	flag_mat.shader = sh
	flag.material_override = flag_mat
	flag.position = base + Vector3(0, 8.3, 0)
	add_child(flag)

## Bouées de danger isolé (balisage IALA) : espar noir à larges bandes rouges horizontales,
## voyant de deux sphères noires superposées, feu blanc Fl(2) 5 s. Elles suivent la houle (main.waves).
var _danger: Array = []   # [{node, pos: Vector2, up: Vector3, spin, lamp, halo, phase}]
var _clock := 0.0
const FL_PERIOD := 5.0     # Fl(2) 5 s : deux éclats de 0,35 s séparés de 0,6 s
const FL_ON := 0.35

func _danger_buoys() -> void:
	var black := _paint(Color(0.05, 0.05, 0.055), 0.45, 0.8, 0.0)
	var red := _paint(Color(0.72, 0.06, 0.05), 0.5, 1.0, 1.0)
	var rubber := _paint(Color(0.07, 0.07, 0.07), 0.85, 0.6, 2.0)
	var metal := _mat(Color(0.32, 0.33, 0.34), 0.45, 0.7)
	var glass := _mat(Color(0.2, 0.2, 0.2), 0.2)
	var himg := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a := clampf(1.0 - r, 0.0, 1.0)
			himg.set_pixel(x, y, Color(1.0, 0.98, 0.9, a * a * (0.35 + 0.65 * a * a)))
	var halo_tex := ImageTexture.create_from_image(himg)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var i := 0
	var yellow := _paint(Color(0.98, 0.78, 0.04), 0.45, 0.9, 5.0)
	for bc: Vector3 in Terrain.BEACONS:
		var p := Vector2(bc.x, bc.y)
		var kind := int(bc.z)
		# couleurs : [flotteur, bas de tour, bande du milieu, haut de tour]
		var cols: Array
		match kind:
			1: cols = [yellow, yellow, yellow, black]     # nord : noir dessus, jaune dessous
			2: cols = [black, black, yellow, black]       # est : noir / jaune / noir
			3: cols = [black, black, black, yellow]       # sud : jaune dessus, noir dessous
			4: cols = [yellow, yellow, black, yellow]     # ouest : jaune / noir / jaune
			_: cols = [black, black, red, black]          # danger isolé : noir à bande rouge
		var root := Node3D.new()
		root.name = "DangerBuoy" if kind == 0 else "CardinalBuoy"
		add_child(root)
		# Bouée charpente (IALA danger isolé) : flotteur large avec défense caoutchouc, tour
		# conique noire à large bande rouge, réflecteur radar, plateforme à garde-corps,
		# voyant de deux sphères noires, feu blanc Fl(2). Origine = ligne de flottaison.
		_part(root, CylinderMesh, Vector3(0.0, -0.3, 0.0), 1.15, 1.0, 1.3, cols[0])
		var fender := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 1.1
		tor.outer_radius = 1.32
		tor.rings = 24
		tor.ring_segments = 8
		fender.mesh = tor
		fender.material_override = rubber
		fender.position = Vector3(0.0, 0.18, 0.0)
		fender.set_instance_shader_parameter("y_off", 0.18)
		root.add_child(fender)
		_part(root, CylinderMesh, Vector3(0.0, 0.41, 0.0), 1.18, 1.18, 0.12, cols[0])
		# tour : bas, bande du milieu, haut (couleurs du type de balise)
		_part(root, CylinderMesh, Vector3(0.0, 1.05, 0.0), 0.62, 0.72, 1.2, cols[1])
		_part(root, CylinderMesh, Vector3(0.0, 2.3, 0.0), 0.5, 0.62, 1.3, cols[2])
		_part(root, CylinderMesh, Vector3(0.0, 3.45, 0.0), 0.4, 0.5, 1.0, cols[3])
		# échelle et anneaux de levage
		for k in 7:
			_part(root, CylinderMesh, Vector3(0.0, 0.7 + 0.42 * k, -0.75 + 0.06 * k), 0.018, 0.018, 0.02, metal)
			var rung := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(0.36, 0.035, 0.035)
			rung.mesh = bx
			rung.material_override = metal
			rung.position = Vector3(0.0, 0.7 + 0.42 * k, -0.74 + 0.055 * float(k))
			root.add_child(rung)
		# réflecteur radar (deux plaques croisées) et plateforme à garde-corps
		for r2: float in [0.0, PI * 0.5]:
			var pl := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(0.62, 0.62, 0.02)
			pl.mesh = pb
			pl.material_override = metal
			pl.position = Vector3(0.0, 4.35, 0.0)
			pl.rotation = Vector3(0.0, r2 + PI * 0.25, PI * 0.25)
			root.add_child(pl)
		_part(root, CylinderMesh, Vector3(0.0, 3.98, 0.0), 0.62, 0.62, 0.06, black)
		var rail2 := MeshInstance3D.new()
		var rt := TorusMesh.new()
		rt.inner_radius = 0.57
		rt.outer_radius = 0.61
		rt.rings = 20
		rt.ring_segments = 6
		rail2.mesh = rt
		rail2.material_override = metal
		rail2.position = Vector3(0.0, 4.55, 0.0)
		root.add_child(rail2)
		for k in 6:
			var a := TAU * float(k) / 6.0
			_part(root, CylinderMesh, Vector3(cos(a) * 0.59, 4.28, sin(a) * 0.59), 0.015, 0.015, 0.55, metal)
		_part(root, CylinderMesh, Vector3(0.0, 5.2, 0.0), 0.05, 0.06, 2.4, black)
		# voyant : deux sphères (danger isolé) ou deux cônes noirs orientés selon la cardinale
		# (nord : pointes en haut ; sud : en bas ; est : base contre base ; ouest : pointe contre pointe)
		if kind == 0:
			_part(root, SphereMesh, Vector3(0.0, 5.55, 0.0), 0.36, 0.36, 0.72, black)
			_part(root, SphereMesh, Vector3(0.0, 6.35, 0.0), 0.36, 0.36, 0.72, black)
		else:
			var lower_up := kind == 1 or kind == 4
			var upper_up := kind == 1 or kind == 2
			_part(root, CylinderMesh, Vector3(0.0, 5.6, 0.0), 0.0 if lower_up else 0.4, 0.4 if lower_up else 0.0, 0.62, black)
			_part(root, CylinderMesh, Vector3(0.0, 6.35, 0.0), 0.0 if upper_up else 0.4, 0.4 if upper_up else 0.0, 0.62, black)
		_part(root, CylinderMesh, Vector3(0.0, 6.83, 0.0), 0.12, 0.14, 0.2, black)
		var lamp := StandardMaterial3D.new()
		lamp.albedo_color = Color(0.85, 0.85, 0.8)
		lamp.emission_enabled = true
		lamp.emission = Color(1.0, 0.98, 0.9)
		lamp.emission_energy_multiplier = 0.0
		_part(root, CylinderMesh, Vector3(0.0, 7.06, 0.0), 0.11, 0.11, 0.26, lamp)
		_part(root, CylinderMesh, Vector3(0.0, 7.24, 0.0), 0.02, 0.13, 0.1, glass)
		var halo_mat := StandardMaterial3D.new()
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		halo_mat.albedo_texture = halo_tex
		halo_mat.albedo_color = Color(1, 1, 1, 0)
		halo_mat.disable_fog = true
		halo_mat.no_depth_test = false
		var halo := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(3.2, 3.2)
		halo.mesh = q
		halo.material_override = halo_mat
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = Vector3(0.0, 7.06, 0.0)
		root.add_child(halo)
		root.position = Vector3(p.x, 0.0, p.y)
		_danger.append({"node": root, "pos": p, "up": Vector3.UP, "spin": rng.randf() * TAU,
			"lamp": lamp, "halo": halo_mat, "halo_node": halo, "phase": float(i) * 1.7, "kind": kind})
		i += 1

## Peinture de bouée usée (shaders/buoy_paint.gdshader).
static var _paint_shader: Shader = null
static func _paint(c: Color, rough: float, wear: float, seed: float, waterline := 0.0) -> ShaderMaterial:
	if _paint_shader == null:
		_paint_shader = load("res://shaders/buoy_paint.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _paint_shader
	m.set_shader_parameter("base", c)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("seed", seed)
	m.set_shader_parameter("waterline", waterline)
	return m

## Bouées jaunes en poire (dôme arrondi, cône facetté, anneau d'amarrage) qui délimitent la
## zone de baignade devant la plage : une ligne au large à ~110 m et deux lignes perpendiculaires.
var _swim: Array = []   # [{node, pos, up, spin}]

static func _pear_mesh() -> ArrayMesh:
	# profil (rayon, hauteur) de bas en haut ; origine = ligne de flottaison (couture)
	var prof: Array = [Vector2(0.0, -0.5), Vector2(0.05, -0.49), Vector2(0.09, -0.44)]
	for k in 7:
		var t := float(k + 1) / 7.0
		prof.append(Vector2(lerpf(0.09, 0.29, t), lerpf(-0.44, -0.02, t)))
	prof.append(Vector2(0.305, 0.0))
	prof.append(Vector2(0.305, 0.04))
	for k in 9:
		var a := float(k + 1) / 9.0 * PI * 0.5
		prof.append(Vector2(0.3 * cos(a), 0.04 + 0.12 + 0.3 * sin(a) - 0.12 * (1.0 - sin(a)) * 0.0))
	prof.append(Vector2(0.0, 0.46))
	var seg := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in prof.size() - 1:
		var a0: Vector2 = prof[i]
		var a1: Vector2 = prof[i + 1]
		# cône facetté (panneaux plats), dôme lisse
		st.set_smooth_group(-1 if a1.y <= 0.0 else 1)
		for j in seg:
			var t0 := TAU * float(j) / seg
			var t1 := TAU * float(j + 1) / seg
			var p00 := Vector3(cos(t0) * a0.x, a0.y, sin(t0) * a0.x)
			var p01 := Vector3(cos(t1) * a0.x, a0.y, sin(t1) * a0.x)
			var p10 := Vector3(cos(t0) * a1.x, a1.y, sin(t0) * a1.x)
			var p11 := Vector3(cos(t1) * a1.x, a1.y, sin(t1) * a1.x)
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)
	st.generate_normals()
	return st.commit()

func _swim_buoys() -> void:
	var yellow := _paint(Color(1.0, 0.76, 0.02), 0.42, 0.7, 3.0)
	var ring := _paint(Color(0.95, 0.72, 0.03), 0.5, 0.5, 4.0)
	var mesh := _pear_mesh()
	var pts: Array = []
	var x0 := 30.0
	var x1 := 190.0
	var off := 110.0
	var n := 9
	for k in n:
		var x := lerpf(x0, x1, float(k) / (n - 1))
		pts.append(Vector2(x, terrain.shore_smooth_z(x) - off))
	for x: float in [x0, x1]:
		for d: float in [30.0, 55.0, 80.0]:
			pts.append(Vector2(x, terrain.shore_smooth_z(x) - d))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for p: Vector2 in pts:
		if terrain.depth_at(p.x, p.y) < 0.6:
			continue
		var root := Node3D.new()
		root.name = "SwimBuoy"
		add_child(root)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = yellow
		# flotte haut : le dôme et le haut du cône sortent de l'eau
		mi.position.y = 0.22
		mi.set_instance_shader_parameter("y_off", 0.22)
		root.add_child(mi)
		var eye := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.035
		tor.outer_radius = 0.075
		tor.rings = 12
		tor.ring_segments = 6
		eye.mesh = tor
		eye.material_override = ring
		eye.position = Vector3(0.0, -0.34, 0.0)
		eye.rotation.x = PI * 0.5
		eye.set_instance_shader_parameter("y_off", -0.34)
		root.add_child(eye)
		root.position = Vector3(p.x, 0.0, p.y)
		_swim.append({"node": root, "pos": p, "up": Vector3.UP, "spin": rng.randf() * TAU})

## Intensité du feu Fl(2) à l'instant t (0..1), éclats aux bords adoucis.
static func flash_level(t: float) -> float:
	var u := fposmod(t, FL_PERIOD)
	var l := 0.0
	for t0: float in [0.0, 0.95]:
		var d := u - t0
		if d >= 0.0 and d < FL_ON:
			l = maxf(l, minf(1.0, minf(d / 0.06, (FL_ON - d) / 0.1)))
	return l

## Feux des cardinales (blanc scintillant rapide) : nord continu, est 3 éclats / 10 s,
## sud 6 éclats + un long / 15 s, ouest 9 éclats / 15 s.
static func cardinal_flash(t: float, kind: int) -> float:
	var q := 1.0 if fposmod(t, 1.0) < 0.35 else 0.0
	match kind:
		1:
			return q
		2:
			var u := fposmod(t, 10.0)
			return q if u < 3.0 else 0.0
		3:
			var u3 := fposmod(t, 15.0)
			if u3 < 6.0:
				return q
			return 1.0 if u3 < 8.0 else 0.0
		4:
			var u4 := fposmod(t, 15.0)
			return q if u4 < 9.0 else 0.0
	return 0.0

func _part(parent: Node3D, kind, pos: Vector3, r_top: float, r_bot: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	if kind == SphereMesh:
		var s := SphereMesh.new()
		s.radius = r_top
		s.height = h
		s.radial_segments = 12
		s.rings = 6
		mi.mesh = s
	else:
		var c := CylinderMesh.new()
		c.top_radius = r_top
		c.bottom_radius = r_bot
		c.height = h
		c.radial_segments = 12
		c.rings = 1
		mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	if mat is ShaderMaterial:
		mi.set_instance_shader_parameter("y_off", pos.y)
	parent.add_child(mi)

func _process(delta: float) -> void:
	if (_danger.is_empty() and _swim.is_empty() and _barge.is_empty()) or not visible:
		return
	_clock += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for b in _danger:
		var lv := flash_level(_clock + float(b.phase)) if int(b.get("kind", 0)) == 0 else cardinal_flash(_clock + float(b.phase), int(b.kind))
		# le halo garde une taille apparente minimale au loin (feu lisible à 500 m)
		if cam != null:
			var dist := cam.global_position.distance_to((b.halo_node as Node3D).global_position)
			(b.halo_node as Node3D).scale = Vector3.ONE * clampf(dist / 120.0, 1.0, 6.0)
		(b.lamp as StandardMaterial3D).emission_energy_multiplier = lv * 9.0
		(b.halo as StandardMaterial3D).albedo_color = Color(1, 1, 1, lv * 0.9)
	var main := get_parent()
	var waves = main.get("waves") if main != null else null
	var t = main.get("time_s") if main != null else null
	if waves == null or t == null:
		return
	var k := clampf(delta * 3.0, 0.0, 1.0)
	for b in _swim:
		var s2: Vector4 = waves.sample(b.pos.x, b.pos.y, t)
		var up2 := Vector3(-s2.y * 2.2, 1.0, -s2.z * 2.2).normalized()
		var cur2: Vector3 = (b.up as Vector3).lerp(up2, clampf(delta * 5.0, 0.0, 1.0)).normalized()
		b.up = cur2
		var bs2 := Basis(Quaternion(Vector3.UP, cur2)) * Basis(Vector3.UP, b.spin)
		(b.node as Node3D).transform = Transform3D(bs2, Vector3(b.pos.x, s2.x, b.pos.y))
	_update_barges(delta, waves, t, main)
	for b in _danger:
		var s: Vector4 = waves.sample(b.pos.x, b.pos.y, t)
		var up := Vector3(-s.y * 1.4, 1.0, -s.z * 1.4).normalized()
		var cur: Vector3 = (b.up as Vector3).lerp(up, k).normalized()
		b.up = cur
		var bs := Basis(Quaternion(Vector3.UP, cur)) * Basis(Vector3.UP, b.spin)
		(b.node as Node3D).transform = Transform3D(bs, Vector3(b.pos.x, s.x, b.pos.y))

## Barges flottantes (pontons d'acier) qui roulent et tanguent avec la houle.
## Franc-bord bas : au saut, on passe par-dessus ; à la surface, on les percute.
const BARGE_HALF := Vector2(3.6, 1.6)   # demi-longueur (x local), demi-largeur (z local)
const BARGE_TOP := 0.62                 # pont au-dessus de la flottaison
var _barge: Array = []   # [{node, pos, yaw, up, h}]
var _barge_cd := 0.0

func _barges() -> void:
	var hull_m := _paint(Color(0.28, 0.31, 0.33), 0.7, 1.0, 11.0, 0.0)
	var deck_m := _mat(Color(0.42, 0.43, 0.42), 0.85)
	var stripe := _paint(Color(1.0, 0.74, 0.05), 0.55, 0.9, 13.0, 0.0)
	var rubber := _mat(Color(0.06, 0.06, 0.06), 0.9)
	var spots := [Vector3(-40.0, -175.0, 0.4), Vector3(70.0, -235.0, -0.3), Vector3(-160.0, -265.0, 1.1)]
	for sp: Vector3 in spots:
		var p := Vector2(sp.x, sp.y)
		# assez de fond pour flotter : on recule vers le large si besoin
		for _i in 20:
			if terrain == null or terrain.height(p.x, p.y) < -2.5:
				break
			p.y -= 15.0
		var root := Node3D.new()
		root.name = "Barge"
		add_child(root)
		var L := BARGE_HALF.x * 2.0
		var W := BARGE_HALF.y * 2.0
		# coque : caisson, flancs légèrement rentrés sous l'eau
		_bbox(root, Vector3(L, 1.25, W), Vector3(0.0, BARGE_TOP - 0.62, 0.0), hull_m)
		_bbox(root, Vector3(L - 0.1, 0.06, W - 0.1), Vector3(0.0, BARGE_TOP + 0.03, 0.0), deck_m)
		# liston jaune tout autour
		for sd: float in [-1.0, 1.0]:
			_bbox(root, Vector3(L + 0.04, 0.14, 0.06), Vector3(0.0, BARGE_TOP - 0.08, sd * (W * 0.5 + 0.01)), stripe)
			_bbox(root, Vector3(0.06, 0.14, W + 0.04), Vector3(sd * (L * 0.5 + 0.01), BARGE_TOP - 0.08, 0.0), stripe)
		# pneus de défense le long des flancs
		for k in 5:
			for sd: float in [-1.0, 1.0]:
				var tyre := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 0.2
				tm.outer_radius = 0.36
				tm.rings = 14
				tm.ring_segments = 8
				tyre.mesh = tm
				tyre.material_override = rubber
				tyre.position = Vector3(-L * 0.4 + k * L * 0.2, BARGE_TOP - 0.3, sd * (W * 0.5 + 0.1))
				tyre.rotation = Vector3(PI * 0.5, 0.0, 0.0)
				root.add_child(tyre)
		# bittes d'amarrage aux coins
		for cx: float in [-1.0, 1.0]:
			for cz: float in [-1.0, 1.0]:
				var bt := _cyl(0.09, 0.11, 0.28, Vector3(cx * (L * 0.5 - 0.35), BARGE_TOP + 0.17, cz * (W * 0.5 - 0.3)), deck_m, 10)
				remove_child(bt)
				root.add_child(bt)
		_barge.append({"node": root, "pos": p, "yaw": sp.z, "up": Vector3.UP, "h": 0.0})

func _bbox(parent: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	if m is ShaderMaterial:
		mi.set_instance_shader_parameter("y_off", at.y)
	parent.add_child(mi)
	return mi

func _update_barges(delta: float, waves, t: float, main: Node) -> void:
	_barge_cd -= delta
	var pl = main.get("player") if main != null else null
	for b in _barge:
		var p: Vector2 = b.pos
		# hauteur et pente moyennées sur la longueur : une barge lourde filtre le clapot
		var s0: Vector4 = waves.sample(p.x, p.y, t)
		var fx := Vector2(cos(b.yaw), -sin(b.yaw)) * BARGE_HALF.x
		var sa: Vector4 = waves.sample(p.x + fx.x, p.y + fx.y, t)
		var sb: Vector4 = waves.sample(p.x - fx.x, p.y - fx.y, t)
		var h := (s0.x * 2.0 + sa.x + sb.x) * 0.25
		var up := Vector3(-s0.y * 0.8, 1.0, -s0.z * 0.8).normalized()
		b.up = (b.up as Vector3).lerp(up, clampf(delta * 1.6, 0.0, 1.0)).normalized()
		b.h = lerpf(float(b.h), h, clampf(delta * 2.5, 0.0, 1.0))
		var bs := Basis(Quaternion(Vector3.UP, b.up)) * Basis(Vector3.UP, b.yaw)
		var xf := Transform3D(bs, Vector3(p.x, float(b.h) - 0.05, p.y))
		(b.node as Node3D).transform = xf
		# collision : en surface on la percute ; en l'air au-dessus du pont, on passe
		if pl == null or _barge_cd > 0.0:
			continue
		var lp: Vector3 = xf.affine_inverse() * (pl.pos as Vector3)
		if absf(lp.x) < BARGE_HALF.x + 0.4 and absf(lp.z) < BARGE_HALF.y + 0.4 and lp.y < BARGE_TOP + 0.1:
			_barge_cd = 2.0
			if pl.has_method("hit_obstacle"):
				pl.hit_obstacle("Percuté une barge !")

func update_flag(wind_to: Vector2, speed: float) -> void:
	if flag == null:
		return
	# le pavillon flotte sous le vent : son bord libre part dans la direction du vent
	var yaw := atan2(-wind_to.y, wind_to.x)
	flag.rotation = Vector3(0, yaw, 0)
	var pole := flag.position
	flag.position = Vector3(-128.0 + wind_to.x * 0.9, pole.y, 30.0 + wind_to.y * 0.9)
	flag_mat.set_shader_parameter("wind", speed)
