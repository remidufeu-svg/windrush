extends SceneTree
## Réduit la Bretagne précalculée de 15 % à l'horizontale (remi, 25 déc. 2026). Les ZONES bâties sont
## déplacées d'un bloc : bâtiments, quais et sol autour gardent leur taille ; hauteurs et fonds inchangés.
##   godot --path . -s tools/bretagne_echelle.gd      (pas en --headless, qui perd les instances des MultiMesh)
##   puis python3 tools/bretagne_echelle.py carte     (carte marine ; mêmes ZONES, à changer des deux côtés)
## À passer une seule fois : la marque « echelle » de bretagne_data.res empêche un second passage. Les positions
## écrites dans les scripts (bretagne.gd, hameaux.gd, bouchots_huitres.gd...) ont été converties avec la même
## formule (bretagne_echelle.py point X Z). tools/bretagne_retouche.gd date d'avant : ses positions sont les anciennes.
## Pour revenir en arrière : annuler le commit (git revert), cartes et scripts vont ensemble.

const DIR := "res://maps/bretagne/"
const Bouchots := preload("res://scripts/world/bretagne/bouchots_huitres.gd")
const K := 0.85
## [bloc rigide x0, z0, x1, z1, rayon, ancre x, z, raccord (m)]
const ZONES := [
	[-625.0, 850.0, -90.0, 1345.0, 0.0, -358.0, 1390.0, 300.0],       # bourg et port
	[380.0, 1186.0, 380.0, 1186.0, 55.0, 380.0, 1186.0, 90.0],        # maisons du parc à huîtres
	[1610.0, 330.0, 1880.0, 632.0, 0.0, 1746.0, 500.0, 140.0],        # île du Port et phare vert
	[-713.0, -160.0, -713.0, -160.0, 50.0, -713.0, -160.0, 80.0],     # château
	[-17.0, -62.0, -17.0, -62.0, 115.0, -17.0, -62.0, 110.0],         # sémaphore et épave
	[800.0, -14.0, 800.0, -14.0, 28.0, 800.0, -14.0, 60.0],           # chapelle
	[-1312.0, -354.0, -1312.0, -354.0, 35.0, -1312.0, -354.0, 70.0],  # manoir
	[-987.0, 42.0, -987.0, 42.0, 95.0, -987.0, 42.0, 90.0],           # menhirs
	[672.0, -1120.0, 672.0, -1120.0, 75.0, 672.0, -1120.0, 90.0],     # fort
	[128.0, -800.0, 128.0, -800.0, 25.0, 128.0, -800.0, 50.0],        # phares
	[-1160.0, -962.0, -1160.0, -962.0, 45.0, -1160.0, -962.0, 60.0],
	[-2000.0, -640.0, -2000.0, -640.0, 40.0, -2000.0, -640.0, 60.0],
	[2016.0, -704.0, 2016.0, -704.0, 35.0, 2016.0, -704.0, 60.0],
	[2055.0, 1008.0, 2055.0, 1008.0, 45.0, 2055.0, 1008.0, 70.0],     # hameau de l'est
	[-1590.0, 1035.0, -1590.0, 1035.0, 95.0, -1590.0, 1035.0, 130.0], # cimetière de bateaux
]

var libre := 0.0        # part de bloc rigide du dernier point passé à neuf_de()

func _touchees(r: Rect2) -> Array:
	return ZONES.filter(func(z: Array) -> bool:
		return Rect2(z[0], z[1], z[2] - z[0], z[3] - z[1]).grow(z[4] + z[7] + 2.0).intersects(r))

func neuf_de(p: Vector2, zones: Array) -> Vector2:
	var reste := 1.0
	var sv := 0.0
	var s := Vector2.ZERO
	var sud := 1.0 - smoothstep(1350.0, 1440.0, p.y)     # la bande sud se raccorde au paysage lointain
	for z: Array in zones:
		var dx := maxf(maxf(z[0] - p.x, p.x - z[2]), 0.0)
		var dz := maxf(maxf(z[1] - p.y, p.y - z[3]), 0.0)
		var w: float = (1.0 - smoothstep(0.0, z[7], sqrt(dx * dx + dz * dz) - float(z[4]))) * sud
		if w <= 0.0:
			continue
		reste *= 1.0 - w
		var v := w / (1.0 - w + 1e-6)
		sv += v
		s += Vector2(z[5], z[6]) * v
	libre = 1.0 - reste
	return p * K if sv <= 0.0 else p * K + (p - s / sv) * ((1.0 - K) * libre)

func neuf(p: Vector2) -> Vector2:
	return neuf_de(p, ZONES)

func neuf3(v: Vector3) -> Vector3:
	var q := neuf(Vector2(v.x, v.z))
	return Vector3(q.x, v.y, q.y)

func ancien(q: Vector2) -> Vector2:
	var p := q / K
	for i in 80:
		var e := q - neuf(p)
		p += e * 0.9
		if e.length_squared() < 1e-6:
			break
	return p

# ================================================================== maillages

func maille(m: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	var ab := m.get_aabb()
	var zs := _touchees(Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z))
	for s in m.get_surface_count():
		var ar := m.surface_get_arrays(s)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
		for i in vs.size():
			var v := vs[i]
			var n := ns[i]
			if zs.is_empty():
				vs[i] = Vector3(v.x * K, v.y, v.z * K)
				ns[i] = Vector3(n.x / K, n.y, n.z / K).normalized()
				continue
			var p := Vector2(v.x, v.z)
			var q := neuf_de(p, zs)
			vs[i] = Vector3(q.x, v.y, q.y)
			if libre <= 0.0:
				ns[i] = Vector3(n.x / K, n.y, n.z / K).normalized()
			elif libre < 1.0:
				# normale : transposée inverse de la déformation
				var a := neuf_de(p + Vector2(0.5, 0), zs) - neuf_de(p - Vector2(0.5, 0), zs)
				var b := neuf_de(p + Vector2(0, 0.5), zs) - neuf_de(p - Vector2(0, 0.5), zs)
				var det := a.x * b.y - a.y * b.x
				ns[i] = Vector3((b.y * n.x - a.y * n.z) / det, n.y, (a.x * n.z - b.x * n.x) / det).normalized()
		ar[Mesh.ARRAY_VERTEX] = vs
		ar[Mesh.ARRAY_NORMAL] = ns
		var lods := {}
		var d: Dictionary = RenderingServer.mesh_get_surface(m.get_rid(), s)
		for l in d.get("lods", []):
			var raw: PackedByteArray = l.index_data
			var idx := PackedInt32Array()
			if vs.size() <= 65536:
				idx.resize(raw.size() / 2)
				for k in idx.size():
					idx[k] = raw.decode_u16(k * 2)
			else:
				idx = raw.to_int32_array()
			lods[l.edge_length] = idx
		out.add_surface_from_arrays(m.surface_get_primitive_type(s), ar, [], lods, m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		out.surface_set_material(s, m.surface_get_material(s))
		out.surface_set_name(s, m.surface_get_name(s))
	return out

func enregistre(r: Node, nom: String) -> void:
	for c in r.find_children("*", "", true, false):
		c.owner = r
	var ps := PackedScene.new()
	ps.pack(r)
	var e := ResourceSaver.save(ps, DIR + nom + ".scn", ResourceSaver.FLAG_COMPRESS)
	if e != OK:
		push_error("%s : %s" % [nom, error_string(e)])

func scene(nom: String) -> void:
	var r: Node = load(DIR + nom + ".scn").instantiate()
	var faits := {}
	var n := 0
	for c in r.find_children("*", "GeometryInstance3D", true, false):
		if c is MeshInstance3D and c.mesh is ArrayMesh:
			if not faits.has(c.mesh):
				faits[c.mesh] = maille(c.mesh)
			c.mesh = faits[c.mesh]
			n += 1
		elif c is MultiMeshInstance3D and c.multimesh != null and not faits.has(c.multimesh):
			var m: MultiMesh = c.multimesh
			faits[m] = m
			for i in (m.instance_count if m.visible_instance_count < 0 else m.visible_instance_count):
				var t := m.get_instance_transform(i)
				t.origin = neuf3(t.origin)
				m.set_instance_transform(i, t)
			n += 1
	print(nom, " : ", n, " morceaux")
	enregistre(r, nom)
	r.free()

# ================================================================== lieux

var tables: Array = []      # tables à huîtres gardées (positions nouvelles) : resserrées, certaines se toucheraient

func _garde(q: Vector2) -> bool:
	return tables.any(func(t: Vector2) -> bool: return t.distance_to(q) < 0.4)

func lieux() -> void:
	var r: Node3D = load(DIR + "lieux.scn").instantiate()
	var bouchots := neuf(Vector2(2056, 817)) - Vector2(2056, 817)
	for c: Node3D in r.get_children():
		if c.name == "Bouchots":
			for e: Node3D in c.get_children():
				e.position += Vector3(bouchots.x, 0, bouchots.y)
		elif c.name == "Huitres":
			for e: Node3D in c.get_children():
				e.position = neuf3(e.position)
				if String(e.name).begins_with("Tables") and not _garde(Vector2(e.position.x, e.position.z)):
					c.remove_child(e)
					e.free()
		else:
			var o := c.position
			c.position = neuf3(o)
			if c.name == "DiguePorts":      # deux ports et le pont détruit : chacun suit sa zone
				for e: Node3D in c.get_children():
					e.position = neuf3(o + e.position) - c.position
			print("  ", c.name, " ", c.position)
	enregistre(r, "lieux")
	r.free()

func obstacles(l: Array) -> Array:
	var out: Array = []
	var bouchots := neuf(Vector2(2056, 817)) - Vector2(2056, 817)
	for e in l:
		var m := ((e[0] as Vector2) + (e[1] as Vector2)) * 0.5
		var d := neuf(m) - m
		if e[4] == "Dans les bouchots !":
			d = bouchots
		elif e[4] == "Dans les tables à huîtres !" and not _garde(m + d):
			continue
		e = e.duplicate()
		e[0] += d
		e[1] += d
		out.append(e)
	return out

## Positions du plan, à toute profondeur ; les intervalles en mètres et les demi-axes ne sont pas des points.
func plan(v: Variant, cle := "") -> Variant:
	if v is Dictionary:
		for k in v:
			v[k] = plan(v[k], str(k))
	elif v is Array and not (cle.ends_with("_m") or cle == "demi_axes"):
		if v.size() == 2 and (v[0] is float or v[0] is int):
			var q := neuf(Vector2(v[0], v[1]))
			return [q.x, q.y]
		for i in v.size():
			v[i] = plan(v[i], cle)
	return v

# ================================================================== images

## Image réduite de 15 % sans perte (mêmes pixels, emprise réduite), sauf autour des zones, recalculées.
func image(im: Image, rect: Rect2) -> void:
	var src := im.duplicate() as Image
	var w := im.get_width()
	var h := im.get_height()
	var px := rect.size / Vector2(w, h)
	for j in h:
		for i in w:
			var s := rect.position + (Vector2(i, j) + Vector2(0.5, 0.5)) * px
			if _touchees(Rect2(s, Vector2.ZERO).grow(110.0)).is_empty():
				continue
			var p := ancien(s * K)
			if p.distance_squared_to(s) > 1e-4:
				im.set_pixel(i, j, _bil(src, (p - rect.position) / px - Vector2(0.5, 0.5), w, h))

func _bil(s: Image, u: Vector2, w: int, h: int) -> Color:
	u = u.clamp(Vector2.ZERO, Vector2(w - 1.001, h - 1.001))
	var i := int(u.x)
	var j := int(u.y)
	return s.get_pixel(i, j).lerp(s.get_pixel(i + 1, j), u.x - i).lerp(s.get_pixel(i, j + 1).lerp(s.get_pixel(i + 1, j + 1), u.x - i), u.y - j)

func texture(nom: String, rect: Rect2) -> void:
	var t: PortableCompressedTexture2D = load(DIR + "tex/%s.res" % nom)
	var si := t.get_image()
	si.clear_mipmaps()
	image(si, rect)
	si.generate_mipmaps()
	var nt := PortableCompressedTexture2D.new()
	nt.keep_compressed_buffer = true      # sans lui le fichier enregistré est vide
	nt.create_from_image(si, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	ResourceSaver.save(nt, DIR + "tex/%s.res" % nom, ResourceSaver.FLAG_COMPRESS)

# ================================================================== passe complète

func _init() -> void:
	var d: Resource = load(DIR + "bretagne_data.res")
	if d.has_meta("echelle") or DisplayServer.get_name() == "headless":
		push_error("Carte déjà réduite, ou lancement en --headless (la végétation serait perdue).")
		quit(1)
		return
	for i in range(0, Bouchots.MODS.size(), 3):
		tables.append(Vector2(Bouchots.MODS[i], Bouchots.MODS[i + 1]))
	var obj: Dictionary = d.get_meta("obj")
	var g: Dictionary = obj.grid
	var r4 := Rect2(g.x0 - 2.0, g.z0 - 2.0, g.w * 4.0, g.h * 4.0)
	var r8 := Rect2(g.x0 - 4.0, g.z0 - 4.0, g.cw * 8.0, g.ch * 8.0)
	# hauteurs
	var hi: Image = d.get_meta("hgt")
	image(hi, r4)
	d.set_meta("hgt", hi)
	# mer : fond, distance à la côte (m), bord, angle
	var de: Image = d.get_meta("depth")
	image(de, r8)
	for j in de.get_height():
		for i in de.get_width():
			var c := de.get_pixel(i, j)
			neuf(Vector2(g.x0 + i * 8.0, g.z0 + j * 8.0))
			c.r = hi.get_pixel(mini(i * 2, hi.get_width() - 1), mini(j * 2, hi.get_height() - 1)).r
			c.g *= lerpf(K, 1.0, libre)
			de.set_pixel(i, j, c)
	d.set_meta("depth", de)
	var mp: Image = d.get_meta("map")
	image(mp, r8)
	d.set_meta("map", mp)
	# rivage par colonne : le point le plus proche de la nouvelle abscisse
	var sh: PackedFloat32Array = d.get_meta("shore")
	var pts: Array = []
	for i in int(g.w):
		pts.append([neuf(Vector2(g.x0 + i * 4.0, sh[i * 2])), sh[i * 2 + 1]])
	var sh2 := sh.duplicate()
	for i in int(g.w):
		var x: float = (g.x0 + i * 4.0) * K
		var b := 1e9
		for e in pts:
			var dx := absf((e[0] as Vector2).x - x)
			if dx < b:
				b = dx
				sh2[i * 2] = e[0].y
				sh2[i * 2 + 1] = e[1]
	d.set_meta("shore", sh2)
	var ro: Array = []
	for v: Vector4 in d.get_meta("rocks4"):
		var q := neuf(Vector2(v.x, v.y))
		ro.append(Vector4(q.x, q.y, v.z, v.w))
	d.set_meta("rocks4", ro)
	d.set_meta("obstacles", obstacles(d.get_meta("obstacles")))
	obj.plan = plan(obj.plan)
	for k in ["x0", "z0", "step", "cstep"]:
		g[k] *= K
	for i in 4:
		obj.bounds[i] *= K
	d.set_meta("obj", obj)
	d.set_meta("echelle", K)
	texture("splat", r4)
	texture("biome", r4)
	print("grilles faites en ", Time.get_ticks_msec() / 1000, " s")
	for s in ["rochers", "pins", "feuillus", "masses", "ajoncs", "oyats", "branchages"]:
		scene(s)
	lieux()
	for s in ["relief", "falaises", "falaises2", "falaises3"]:
		scene(s)
		print("  ", Time.get_ticks_msec() / 1000, " s")
	ResourceSaver.save(d, DIR + "bretagne_data.res", ResourceSaver.FLAG_COMPRESS)
	quit()
