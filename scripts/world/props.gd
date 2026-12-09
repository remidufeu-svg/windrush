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
	var lbl := Label3D.new()
	lbl.text = "CLUB DE VOILE"
	lbl.font_size = 96
	lbl.pixel_size = 0.012
	lbl.modulate = Color(0.1, 0.22, 0.4)
	lbl.position = base + Vector3(0, 5.4, -5.62)
	lbl.rotation.y = PI
	add_child(lbl)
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
	// pavillon breton stylisé : bandes noires et blanches
	float band = step(0.5, fract(UV.y * 4.5));
	vec3 c = mix(vec3(0.92), col, band * step(0.35, UV.x));
	c = mix(c, vec3(0.92), step(UV.x, 0.35) * step(UV.y, 0.45));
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
	var black := _mat(Color(0.05, 0.05, 0.055), 0.45)
	var red := _mat(Color(0.78, 0.07, 0.06), 0.5)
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
	for p: Vector2 in Terrain.REEF_BUOYS:
		var root := Node3D.new()
		root.name = "DangerBuoy"
		add_child(root)
		# flotteur et espar : origine = ligne de flottaison, sommet du voyant ~7,9 m
		_part(root, CylinderMesh, Vector3(0.0, -0.25, 0.0), 0.72, 0.8, 1.4, black)
		_part(root, CylinderMesh, Vector3(0.0, 0.55, 0.0), 0.36, 0.72, 0.3, black)
		_part(root, CylinderMesh, Vector3(0.0, 3.3, 0.0), 0.3, 0.36, 5.4, black)
		_part(root, CylinderMesh, Vector3(0.0, 2.0, 0.0), 0.355, 0.37, 1.3, red)
		_part(root, CylinderMesh, Vector3(0.0, 4.45, 0.0), 0.32, 0.335, 1.3, red)
		_part(root, CylinderMesh, Vector3(0.0, -1.8, 0.0), 0.1, 0.1, 1.8, black)
		_part(root, CylinderMesh, Vector3(0.0, 6.35, 0.0), 0.05, 0.05, 0.9, black)
		_part(root, SphereMesh, Vector3(0.0, 6.5, 0.0), 0.42, 0.42, 0.84, black)
		_part(root, SphereMesh, Vector3(0.0, 7.45, 0.0), 0.42, 0.42, 0.84, black)
		# feu : socle, lanterne émissive, halo en billboard (lisible de loin par temps gris)
		_part(root, CylinderMesh, Vector3(0.0, 7.97, 0.0), 0.12, 0.14, 0.2, black)
		var lamp := StandardMaterial3D.new()
		lamp.albedo_color = Color(0.85, 0.85, 0.8)
		lamp.emission_enabled = true
		lamp.emission = Color(1.0, 0.98, 0.9)
		lamp.emission_energy_multiplier = 0.0
		_part(root, CylinderMesh, Vector3(0.0, 8.2, 0.0), 0.11, 0.11, 0.26, lamp)
		_part(root, CylinderMesh, Vector3(0.0, 8.38, 0.0), 0.02, 0.13, 0.1, glass)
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
		halo.position = Vector3(0.0, 8.2, 0.0)
		root.add_child(halo)
		root.position = Vector3(p.x, 0.0, p.y)
		_danger.append({"node": root, "pos": p, "up": Vector3.UP, "spin": rng.randf() * TAU,
			"lamp": lamp, "halo": halo_mat, "halo_node": halo, "phase": float(i) * 1.7})
		i += 1

## Intensité du feu Fl(2) à l'instant t (0..1), éclats aux bords adoucis.
static func flash_level(t: float) -> float:
	var u := fposmod(t, FL_PERIOD)
	var l := 0.0
	for t0: float in [0.0, 0.95]:
		var d := u - t0
		if d >= 0.0 and d < FL_ON:
			l = maxf(l, minf(1.0, minf(d / 0.06, (FL_ON - d) / 0.1)))
	return l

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
	parent.add_child(mi)

func _process(delta: float) -> void:
	if _danger.is_empty() or not visible:
		return
	_clock += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for b in _danger:
		var lv := flash_level(_clock + float(b.phase))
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
	for b in _danger:
		var s: Vector4 = waves.sample(b.pos.x, b.pos.y, t)
		var up := Vector3(-s.y * 1.4, 1.0, -s.z * 1.4).normalized()
		var cur: Vector3 = (b.up as Vector3).lerp(up, k).normalized()
		b.up = cur
		var bs := Basis(Quaternion(Vector3.UP, cur)) * Basis(Vector3.UP, b.spin)
		(b.node as Node3D).transform = Transform3D(bs, Vector3(b.pos.x, s.x, b.pos.y))

func update_flag(wind_to: Vector2, speed: float) -> void:
	if flag == null:
		return
	# le pavillon flotte sous le vent : son bord libre part dans la direction du vent
	var yaw := atan2(-wind_to.y, wind_to.x)
	flag.rotation = Vector3(0, yaw, 0)
	var pole := flag.position
	flag.position = Vector3(-128.0 + wind_to.x * 0.9, pole.y, 30.0 + wind_to.y * 0.9)
	flag_mat.set_shader_parameter("wind", speed)
