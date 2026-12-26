extends SceneTree
## Range dans maps/bretagne ce que sculpte.py a calculé (voir sa notice). Dans l'ordre :
##   godot --headless --path . -s tools/falaises_volume/applique.gd -- lire DOSSIER
##   python3 tools/falaises_volume/sculpte.py DOSSIER
##   godot --path . -s tools/falaises_volume/applique.gd -- ecrire DOSSIER     (pas en --headless : végétation perdue)
##   python3 tools/bretagne_carte.py DOSSIER/hgt.bin DOSSIER/hgt1.bin          (carte marine)
## Pour régler : restaurer d'abord maps/bretagne et assets/ui depuis git, la marque « volume » empêche un second passage.

const DIR := "res://maps/bretagne/"
const COUPE := Rect2(-1240.0, 392.0, 237.0, 245.0)       # BOITE_B de sculpte.py, 1 m par case
const GRILLES := {"depth": Image.FORMAT_RGBAF, "map": Image.FORMAT_RGBAF}

var dos := ""
var h0 := PackedFloat32Array()
var h1 := PackedFloat32Array()
var rel := PackedFloat32Array()
var vide := PackedFloat32Array()      # m de roche autour de la colonne (99 : inchangé)
var zone := PackedByteArray()
var ile := PackedByteArray()
var coupe := PackedByteArray()
var gw := 0
var gx0 := 0.0
var gz0 := 0.0
var step := 3.4
var g := RandomNumberGenerator.new()

func _oct(nom: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(dos.path_join(nom + ".bin"))

func _garde(nom: String, o: PackedByteArray) -> void:
	FileAccess.open(dos.path_join(nom + ".bin"), FileAccess.WRITE).store_buffer(o)

func _tex(nom: String) -> Image:
	var im: Image = (load(DIR + "tex/%s.res" % nom) as Texture2D).get_image()
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGBA8)
	return im

func lit(a: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf((x - gx0) / step, 0.0, gw - 1.001)
	var v := clampf((z - gz0) / step, 0.0, a.size() / gw - 1.001)
	var i := int(u)
	var j := int(v)
	var k := j * gw + i
	return lerpf(lerpf(a[k], a[k + 1], u - i), lerpf(a[k + gw], a[k + gw + 1], u - i), v - j)

func _case(x: float, z: float) -> int:
	return clampi(roundi((z - gz0) / step), 0, h0.size() / gw - 1) * gw + clampi(roundi((x - gx0) / step), 0, gw - 1)

func _coupe(x: float, z: float) -> bool:
	if not COUPE.has_point(Vector2(x, z)):
		return false
	return coupe[int(z - COUPE.position.y) * int(COUPE.size.x) + int(x - COUPE.position.x)] > 0

func enregistre(r: Node, nom: String) -> void:
	for c in r.find_children("*", "", true, false):
		c.owner = r
	var ps := PackedScene.new()
	ps.pack(r)
	var e := ResourceSaver.save(ps, DIR + nom + ".scn", ResourceSaver.FLAG_COMPRESS)
	if e != OK:
		push_error("%s : %s" % [nom, error_string(e)])

# ================================================================== maillages

## Reprend une surface avec ses niveaux de détail ; filtre(a, b, c) dit si un triangle reste.
func reprend(m: ArrayMesh, ar: Array, filtre := Callable()) -> ArrayMesh:
	var trie := func(idx: PackedInt32Array) -> PackedInt32Array:
		if not filtre.is_valid():
			return idx
		var o := PackedInt32Array()
		for k in range(0, idx.size(), 3):
			if filtre.call(ar[Mesh.ARRAY_VERTEX][idx[k]], ar[Mesh.ARRAY_VERTEX][idx[k + 1]], ar[Mesh.ARRAY_VERTEX][idx[k + 2]]):
				o.append_array(idx.slice(k, k + 3))
		return o
	ar[Mesh.ARRAY_INDEX] = trie.call(ar[Mesh.ARRAY_INDEX])
	if ar[Mesh.ARRAY_INDEX].is_empty():
		return null
	var lods := {}
	for l in RenderingServer.mesh_get_surface(m.get_rid(), 0).get("lods", []):
		var raw: PackedByteArray = l.index_data
		var idx := PackedInt32Array()
		if ar[Mesh.ARRAY_VERTEX].size() <= 65536:
			idx.resize(raw.size() / 2)
			for k in idx.size():
				idx[k] = raw.decode_u16(k * 2)
		else:
			idx = raw.to_int32_array()
		idx = trie.call(idx)
		if not idx.is_empty():
			lods[l.edge_length] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar, [], lods, m.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	out.surface_set_material(0, m.surface_get_material(0))
	out.surface_set_name(0, m.surface_get_name(0))
	return out

## Maillage aux niveaux de détail recalculés : ceux d'origine ignorent les nouvelles parois et feraient des trous.
func neuf(ar: Array, mat: Material) -> ArrayMesh:
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, ar, [], {}, mat, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

func relief() -> void:
	var r: Node = load(DIR + "relief.scn").instantiate()
	var n := 0
	for c in r.get_children():
		if not c is MeshInstance3D or String(c.name).begins_with("Lointain"):
			continue
		var ar: Array = c.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
		var change := false
		for i in vs.size():
			var v := vs[i]
			if zone[_case(v.x, v.z)] == 0:
				continue
			change = true
			# le relief d'origine diffère un peu de la grille : on garde cet écart là où le sol n'a pas bougé
			var y := lit(rel, v.x, v.z)
			vs[i].y = v.y if absf(y - lit(h0, v.x, v.z)) < 0.01 else y
			if vs[i].y != v.y:
				ns[i] = Vector3(lit(rel, v.x - step, v.z) - lit(rel, v.x + step, v.z), step * 2.0, lit(rel, v.x, v.z - step) - lit(rel, v.x, v.z + step)).normalized()
		if change:
			ar[Mesh.ARRAY_VERTEX] = vs
			ar[Mesh.ARRAY_NORMAL] = ns
			# la compression code normale et tangente ensemble : une tangente périmée noircit le sol
			var tg := PackedFloat32Array()
			for v in ns:
				var t := (Vector3.RIGHT - v * v.x).normalized()
				tg.append_array([t.x, t.y, t.z, 1.0])
			ar[Mesh.ARRAY_TANGENT] = tg
			c.mesh = neuf(ar, c.mesh.surface_get_material(0))
			n += 1
	print("relief : ", n)
	enregistre(r, "relief")
	r.free()

func _ancienne(nom: String) -> bool:
	var p := nom.split("_")
	if p[0] != "Falaise":
		return false
	var a := int(p[1])
	var b := int(p[2])
	return (a >= 39 and b >= 9 and b <= 14) or (a == 38 and b >= 11 and b <= 14) or (a == 37 and b >= 11 and b <= 13)

func falaises(nom: String, lot: String) -> void:
	var r: Node = load(DIR + nom + ".scn").instantiate()
	var modele: MeshInstance3D = r.get_child(0)
	var ote := 0
	for c in r.get_children():
		if _ancienne(c.name):
			ote += 1
			if c != modele:
				r.remove_child(c)
				c.free()
			continue
		var ab: AABB = c.mesh.get_aabb()
		if Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z).intersects(COUPE):
			var ar: Array = c.mesh.surface_get_arrays(0)
			var m := reprend(c.mesh, ar, func(a: Vector3, b: Vector3, d: Vector3) -> bool:
				var q := (a + b + d) / 3.0
				return not _coupe(q.x, q.z))
			if m == null:
				r.remove_child(c)
				c.free()
			else:
				c.mesh = m
	var mat: Material = modele.mesh.surface_get_material(0)
	var k := 0
	while FileAccess.file_exists(dos.path_join("m_%s_%02d.bin" % [lot, k])):
		var o := _oct("m_%s_%02d" % [lot, k])
		var nv := o.decode_s32(0)
		var ni := o.decode_s32(4)
		var p := 8
		var ar := []
		ar.resize(Mesh.ARRAY_MAX)
		ar[Mesh.ARRAY_VERTEX] = _vec3(o.slice(p, p + nv * 12))
		ar[Mesh.ARRAY_NORMAL] = _vec3(o.slice(p + nv * 12, p + nv * 24))
		var cf := o.slice(p + nv * 24, p + nv * 40).to_float32_array()
		var cl := PackedColorArray()
		cl.resize(nv)
		for i in nv:
			cl[i] = Color(cf[i * 4], cf[i * 4 + 1], cf[i * 4 + 2])
		ar[Mesh.ARRAY_COLOR] = cl
		ar[Mesh.ARRAY_INDEX] = o.slice(p + nv * 40, p + nv * 40 + ni * 4).to_int32_array()
		var mi := modele.duplicate() as MeshInstance3D
		mi.mesh = neuf(ar, mat)
		mi.name = "Volume_%s_%02d" % [lot, k]
		r.add_child(mi)
		k += 1
	if _ancienne(modele.name):
		r.remove_child(modele)
		modele.free()
	print(nom, " : ", ote, " anciens morceaux ôtés, ", k, " ajoutés")
	enregistre(r, nom)
	r.free()

func _vec3(o: PackedByteArray) -> PackedVector3Array:
	return o.to_vector3_array()

# ================================================================== végétation et rochers

## Bande sans arbres autour de la base sous-marine (m).
const BASE := Vector2(-1122.0, 512.0)
const DEGAGE := {"pins": 45.0, "feuillus": 45.0, "masses": 22.0}

func decor(nom: String) -> void:
	var r: Node = load(DIR + nom + ".scn").instantiate()
	var modeles := {}
	var ote := 0
	for c in r.find_children("*", "MultiMeshInstance3D", true, false):
		var p := String(c.name).trim_prefix("Seme").split("_")
		var cle := "%s_%s_%s" % [p[0], p[3], p[4]] if p.size() == 5 else ""
		var m: MultiMesh = c.multimesh
		if not String(c.name).begins_with("Seme") and not modeles.has(cle):
			modeles[cle] = c.duplicate()
		var tr: Array = []
		var change := false
		for i in (m.instance_count if m.visible_instance_count < 0 else m.visible_instance_count):
			var t := m.get_instance_transform(i)
			var k := _case(t.origin.x, t.origin.z)
			var reste := true
			if zone[k] > 0:
				var dh := lit(h1, t.origin.x, t.origin.z) - lit(h0, t.origin.x, t.origin.z)
				# rien de haut contre la base : le béton reste dégagé
				var pb := (Vector2(t.origin.x, t.origin.z) - BASE).abs() - Vector2(41.5, 52.0)
				if ile[k] > 0 or maxf(pb.x, pb.y) < DEGAGE.get(nom, 0.0) or absf(dh) > 0.02 and (h1[k] < 0.3 or vide[k] < 4.0):
					reste = false
					change = true
					ote += 1
				elif absf(dh) > 0.02:
					t.origin.y += dh
					change = true
			if reste:
				tr.append([t, m.get_instance_color(i) if m.use_colors else Color.WHITE, m.get_instance_custom_data(i) if m.use_custom_data else Color.BLACK])
		if change:
			if tr.is_empty():
				c.get_parent().remove_child(c)
				c.free()
			else:
				c.multimesh = _lot(m, tr)
	var n := semis(r, nom, modeles)
	print(nom, " : ", ote, " ôtés, ", n, " lots semés")
	for c in modeles.values():
		c.free()
	enregistre(r, nom)
	r.free()

func _lot(m: MultiMesh, tr: Array) -> MultiMesh:
	var o := MultiMesh.new()
	o.transform_format = MultiMesh.TRANSFORM_3D
	o.use_colors = m.use_colors
	o.use_custom_data = m.use_custom_data
	o.mesh = m.mesh
	o.instance_count = tr.size()
	for i in tr.size():
		o.set_instance_transform(i, tr[i][0])
		if m.use_colors:
			o.set_instance_color(i, tr[i][1])
		if m.use_custom_data:
			o.set_instance_custom_data(i, tr[i][2])
	return o

var ecume: Array = []        # gros rochers au ras de l'eau : gerbes (rock_surf.gd)

func semis(r: Node, nom: String, modeles: Dictionary) -> int:
	if not nom in ["rochers", "ajoncs", "oyats"]:
		return 0
	g.seed = hash(nom) & 0xffff
	var lots := {}
	for i in {"rochers": 15000, "ajoncs": 2000, "oyats": 7000}[nom]:
		var q := Vector2(g.randf_range(1139, 1726), g.randf_range(-459, -25))
		var k := _case(q.x, q.y)
		if ile[k] == 0:
			continue
		var y := lit(h1, q.x, q.y)
		var fam := ""
		var s := 1.0
		var enfonce := 0.15
		if nom == "rochers":
			# éboulis au pied des parois, en paquets ; jamais devant les passages
			if h1[k] > -0.5 or y < -3.4 or y > 3.0 or sin(q.x * 0.11) + sin(q.y * 0.13 + 1.0) + g.randf_range(-0.6, 0.6) < 0.5 or _passage(q) < 17.0:
				continue
			fam = "Pres"
			s = g.randf_range(1.0, 2.0) if g.randf() < 0.6 else g.randf_range(2.0, 4.2)
			enfonce = 0.3
			y = maxf(y, -1.4)
			if s > 2.4:
				ecume.append(Vector4(q.x, q.y, s, y + s * 0.6))
		elif nom == "ajoncs":
			# prairie : quelques touffes seulement, vers les bords
			if y < 7.0 or vide[k] < 5.0 or vide[k] > 26.0 or g.randf() > 0.35:
				continue
			fam = ["Ajonc", "Ajonc", "Buissons"][g.randi() % 3]
			s = g.randf_range(0.35, 0.75)
		else:
			if y < 1.0 or y > 2.9 or vide[k] > 0.0 and vide[k] < 90.0:
				continue
			# en touffes, pas en couronne
			if sin(q.x * 0.23 + 1.3) + sin(q.y * 0.31 - q.x * 0.09) + g.randf_range(-0.5, 0.5) < 0.7:
				continue
			fam = "Oyats"
			s = g.randf_range(0.6, 1.1)
			enfonce = 0.05
		var b := Basis(Vector3.UP, g.randf() * TAU)
		if fam == "Pres":
			b = Basis.from_euler(Vector3(g.randf_range(-0.3, 0.3), 0, g.randf_range(-0.3, 0.3))) * b
			b = b.scaled_local(Vector3(g.randf_range(0.8, 1.2), g.randf_range(0.8, 1.3), g.randf_range(0.8, 1.2)))
		var t := Transform3D(b.scaled_local(Vector3.ONE * s), Vector3(q.x, y - enfonce * s, q.y))
		var va := g.randi() % (4 if fam == "Pres" else 3)
		var cles: Array = ["%s_%d_L0" % [fam, va], "%s_%d_L1" % [fam, va], "%s_%d_L2" % [fam, va]]
		if fam == "Pres":
			cles = ["Pres_%d_%d" % [va, int(s > 2.4)], "Loin_%d_%d" % [va, int(s > 2.4)]]
		for c: String in cles:
			lots.get_or_add([c, floori(q.x / 160.0), floori(q.y / 160.0)], []).append([t, Color.WHITE, Color(fposmod(q.x * 7.31 + q.y * 3.17, 1.0), 0, 0, 0)])
	for l: Array in lots:
		var mo: MultiMeshInstance3D = modeles.get(l[0])
		if mo == null:
			push_error("modèle absent : " + l[0])
			continue
		var mi := mo.duplicate() as MultiMeshInstance3D
		mi.multimesh = _lot(mo.multimesh, lots[l])
		mi.name = "Seme%s_%d_%d_v" % l
		r.add_child(mi)
	return lots.size()

## Distance aux entrées et à l'axe des passages (mêmes tracés que sculpte.py).
func _passage(q: Vector2) -> float:
	var d := 1e9
	for l in [[Vector2(1625, -290), Vector2(1628, -262), Vector2(1633, -228), Vector2(1654, -189), Vector2(1641, -137), Vector2(1664, -88), Vector2(1672, -35)],
			[Vector2(1652, -126), Vector2(1692, -129), Vector2(1735, -138)],
			[Vector2(1148, -300), Vector2(1200, -255), Vector2(1250, -204)], [Vector2(1300, -322), Vector2(1368, -294), Vector2(1445, -260)],
			[Vector2(1510, -408), Vector2(1527, -344), Vector2(1518, -268)]]:
		for i in l.size() - 1:
			d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, l[i], l[i + 1])))
	return d

# ================================================================== passe

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	dos = a[1]
	var d: Resource = load(DIR + "bretagne_data.res")
	var gr: Dictionary = d.get_meta("obj").grid
	gx0 = gr.x0
	gz0 = gr.z0
	step = gr.step
	gw = gr.w
	if a[0] == "lire":
		DirAccess.make_dir_recursive_absolute(dos)
		_garde("hgt", (d.get_meta("hgt") as Image).get_data())
		for k: String in GRILLES:
			var im := (d.get_meta(k) as Image).duplicate() as Image
			im.convert(Image.FORMAT_RGBAF)
			_garde(k, im.get_data())
		_garde("splat", _tex("splat").get_data())
		quit()
		return
	if d.has_meta("volume") or DisplayServer.get_name() == "headless":
		push_error("Déjà appliqué, ou lancement en --headless (la végétation serait perdue).")
		quit(1)
		return
	h0 = _oct("hgt").to_float32_array()
	h1 = _oct("hgt1").to_float32_array()
	rel = _oct("rel1").to_float32_array()
	vide = _oct("vide").to_float32_array()
	zone = _oct("zone")
	ile = _oct("zone_ile")
	coupe = _oct("coupe")
	relief()
	falaises("falaises", "base")
	falaises("falaises3", "grotte")
	for s in ["rochers", "pins", "feuillus", "masses", "ajoncs", "oyats", "branchages"]:
		decor(s)
	d.set_meta("hgt", Image.create_from_data(gw, h1.size() / gw, false, Image.FORMAT_RF, h1.to_byte_array()))
	for k: String in GRILLES:
		var o: Image = d.get_meta(k)
		var im := Image.create_from_data(o.get_width(), o.get_height(), false, Image.FORMAT_RGBAF, _oct(k + "1"))
		im.convert(o.get_format())
		d.set_meta(k, im)
	var change := func(p: Vector2) -> bool:
		var k := _case(p.x, p.y)
		return ile[k] > 0 or zone[k] > 0 and absf(h1[k] - h0[k]) > 0.3
	var ob: Array = []
	for e in d.get_meta("obstacles"):
		if not change.call(((e[0] as Vector2) + (e[1] as Vector2)) * 0.5):
			ob.append(e)
	var ro: Array = []
	for v: Vector4 in d.get_meta("rocks4"):
		if not change.call(Vector2(v.x, v.y)):
			ro.append(v)
	for v: Vector4 in ecume:
		ro.append(v)
		if v.w > 0.2:
			ob.append([Vector2(v.x, v.y), Vector2(v.x + 0.01, v.y), v.z * 0.8, v.w, "Dans les rochers !"])
	print("obstacles ", (d.get_meta("obstacles") as Array).size(), " -> ", ob.size(), "  rochers à gerbes ", (d.get_meta("rocks4") as Array).size(), " -> ", ro.size())
	d.set_meta("obstacles", ob)
	d.set_meta("rocks4", ro)
	d.set_meta("volume", 1)
	ResourceSaver.save(d, DIR + "bretagne_data.res", ResourceSaver.FLAG_COMPRESS)
	var o := _tex("splat")
	var si := Image.create_from_data(o.get_width(), o.get_height(), false, Image.FORMAT_RGBA8, _oct("splat1"))
	si.generate_mipmaps()
	var nt := PortableCompressedTexture2D.new()
	nt.keep_compressed_buffer = true      # sans lui le fichier enregistré est vide
	nt.create_from_image(si, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	ResourceSaver.save(nt, DIR + "tex/splat.res", ResourceSaver.FLAG_COMPRESS)
	quit()
