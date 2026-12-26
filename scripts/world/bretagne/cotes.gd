extends RefCounted
## Côtes de la Bretagne vues du large (remi, 26 déc. : « ce type de côte n'est pas assez beau et détaillé vu du board »).
## Les buissons cuits s'arrêtent à 500 m et le sol n'avait plus de détail au-delà de 240 m : une colline devenait une
## pelouse unie. Ici, au chargement : fourrés d'ajonc et de ronce, haies sur les talus, chênes dans les haies, rochers au
## bord de l'eau et affleurements. Tout est posé d'après Bretagne.height et les textures de tools/bretagne_cotes_tex.py,
## les mêmes que lit le sol (terrain_bretagne.gdshader) : rien à refaire quand le relief change.
## Coût : près, les buissons à feuilles de la map ; dès 110 m, des dômes opaques de 104 puis 40 triangles, sans ombre.

const Bretagne := preload("res://scripts/world/bretagne.gd")
const Hameaux := preload("res://scripts/world/bretagne/hameaux.gd")
const Bunkers := preload("res://scripts/world/bretagne/bunkers.gd")
const CARTE := preload("res://assets/textures/bretagne/cotes/cote_carte.png")
const DETAIL := preload("res://assets/textures/bretagne/cotes/cote_detail.png")
const FOURRE := preload("res://shaders/fourre.gdshader")

const PAS := 7.0             # m entre deux buissons possibles
const CELLULE := 240.0       # m, côté d'un lot de dessin
const MAILLE := 6.0          # m, grille des emplacements interdits
const PORTEES := [110.0, 320.0, 2600.0]     # fin des niveaux 0 (feuilles), 1 et 2 (dômes)
const PRES_ROCHERS := 90.0
const PORTEE_ROCHERS := 1500.0
## Endroits laissés nus : page matériel, grande plage, ports et leurs quais (x, z, demi-largeurs).
const PAS_DUNE := 2.2        # m entre deux touffes d'oyats possibles
const CELLULE_DUNE := 80.0
const NUS := [Rect2(780.0, 780.0, 560.0, 175.0), Rect2(-556.3, 640.0, 440.0, 260.0), Rect2(1385.0, 380.0, 200.0, 130.0)]

static var _carte := PackedByteArray()
static var _det := PackedByteArray()
static var _rect := Rect2()
static var _interdit := {}

static func appliquer(scene: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	for nm: String in ["bretagne_terrain", "bretagne_falaises"]:
		var m: ShaderMaterial = load(Bretagne.DIR + nm + ".tres")
		m.set_shader_parameter("cote_carte", CARTE)
		m.set_shader_parameter("cote_detail", DETAIL)
		var r: Vector4 = m.get_shader_parameter("splat_rect")
		_rect = Rect2(r.x, r.y, r.z, r.w)
	_carte = _octets(CARTE)
	_det = _octets(DETAIL)
	_interdits()
	_vegetation(scene)
	_rochers(scene)
	_dunes(scene)
	_carte = PackedByteArray()
	_det = PackedByteArray()
	_interdit = {}
	print("Côtes : ", Time.get_ticks_msec() - t0, " ms")

static func _octets(t: Texture2D) -> PackedByteArray:
	var im := t.get_image()
	if im.is_compressed():
		im.decompress()
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGBA8)
	return im.get_data()

## Tout ce qui doit rester dégagé : bâti, phares, menhirs, murs, chemins.
static func _interdits() -> void:
	_interdit = {}
	for o: Array in Bretagne.obstacles():
		var a: Vector2 = o[0]
		var b: Vector2 = o[1]
		if String(o[4]) != "Dans les rochers !" and maxf(Bretagne.height(a.x, a.y), Bretagne.height(b.x, b.y)) > 1.0:
			_bloque(a, b, float(o[2]) + 5.0)
	for q: Array in Bunkers.PLAGE + Bunkers.MER:
		_bloque(q[1], q[1], 9.0)
	for nom: String in Hameaux.CHEMINS:
		var l: PackedVector2Array = PackedVector2Array(Hameaux.ligne(nom))
		for i in range(0, l.size() - 1):
			_bloque(l[i], l[i + 1], float(Hameaux.CHEMINS[nom][0]) + 3.0)

static func _bloque(a: Vector2, b: Vector2, r: float) -> void:
	var lo := Vector2i(((a.min(b) - Vector2(r, r)) / MAILLE).floor())
	var hi := Vector2i(((a.max(b) + Vector2(r, r)) / MAILLE).floor())
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var c := Vector2(x + 0.5, y + 0.5) * MAILLE
			if c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b)) < r + MAILLE * 0.4:
				_interdit[Vector2i(x, y)] = true

static func _libre(x: float, z: float) -> bool:
	if _interdit.has(Vector2i(floori(x / MAILLE), floori(z / MAILLE))):
		return false
	for r: Rect2 in NUS:
		if r.has_point(Vector2(x, z)):
			return false
	return true

## Taches larges du motif de détail (canal a) au point (x, z), à l'échelle ech, 0..1.
static func _tache(u: float, v: float, ech: float) -> float:
	return _det[((int(fposmod(v / ech, 1.0) * 512.0) & 511) * 512 + (int(fposmod(u / ech, 1.0) * 512.0) & 511)) * 4 + 3] / 255.0

static func _vegetation(scene: Node3D) -> void:
	var src := scene.get_node_or_null("Ajoncs")
	var bois := scene.get_node_or_null("Feuillus")
	if src == null:
		return
	# essences : maillage à feuilles repris de la map, dômes à ses dimensions
	var essences := []
	for e: Array in [["Ajonc", "L1", 0.0], ["Buissons", "L0", 1.0]]:
		var m := _modele(src, e[0], e[1])
		if m != null:
			var mat := ShaderMaterial.new()
			mat.shader = FOURRE
			mat.set_shader_parameter("cote_detail", DETAIL)
			mat.set_shader_parameter("genre", e[2])
			var d := m.get_aabb().size * Vector3(0.44, 0.92, 0.44)
			essences.append([m, _dome(d, 13, 4, 3 + essences.size(), mat), _dome(d, 8, 2, 3 + essences.size(), mat)])
	if essences.size() < 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 2612
	var lots := {}          # [cellule x, cellule z, essence] -> transformations
	var arbres := {}
	var cw := CARTE.get_width()
	var ch := CARTE.get_height()
	var nx := int(_rect.size.x / PAS)
	var nz := int(_rect.size.y / PAS)
	# d'abord par carrés de 4 pas : la mer et l'estran sont sautés sans rien calculer
	for bz in range(0, nz, 4):
		for bx in range(0, nx, 4):
			var haut := -99.0
			for k in 5:
				haut = maxf(haut, Bretagne.height(_rect.position.x + (bx + [0, 4, 0, 4, 2][k]) * PAS, _rect.position.y + (bz + [0, 0, 4, 4, 2][k]) * PAS))
			if haut < 2.0:
				continue
			for j in range(bz, mini(bz + 4, nz)):
				for i in range(bx, mini(bx + 4, nx)):
					var x := _rect.position.x + (i + rng.randf()) * PAS
					var z := _rect.position.y + (j + rng.randf()) * PAS
					var o := (int((z - _rect.position.y) / _rect.size.y * ch) * cw + int((x - _rect.position.x) / _rect.size.x * cw)) * 4
					if o < 0 or o + 3 >= _carte.size():
						continue
					var champ := _carte[o + 3] > 110
					var haie := champ and _carte[o + 1] < 70
					var four := _carte[o + 2] / 255.0 + (_tache(x, z, 48.0) - 0.5) * 0.12
					var h := Bretagne.height(x, z)
					var pente := maxf(absf(Bretagne.height(x + 4.0, z) - h), absf(Bretagne.height(x, z + 4.0) - h)) / 4.0
					four += 0.20 * smoothstep(0.10, 0.30, pente)      # les pentes, jamais fauchées, s'embroussaillent
					# buissons isolés entre les fourrés, rares dans les parcelles
					var seul := rng.randf() < (0.015 if champ else 0.05)
					if not (haie or seul or (four > 0.51 and (not champ or pente > 0.18))):
						continue
					if h < 3.4 or (haie and h < 7.0 and four < 0.51):
						continue
					if pente > 0.75 or not _libre(x, z):
						continue
					# le vent rase les bords : bas près de l'eau, plus haut à l'abri et dans les haies
					var t := (0.6 + 0.95 * pow(rng.randf(), 1.6)) * lerpf(0.55, 1.15, smoothstep(3.0, 14.0, h))
					var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(t * rng.randf_range(1.1, 1.7), t * (1.35 if haie else rng.randf_range(0.8, 1.1)), t * rng.randf_range(1.0, 1.4)))
					var ess := 1 if haie or _tache(z, x, 230.0) > 0.55 else 0
					var cle := Vector3i(floori(x / CELLULE), floori(z / CELLULE), ess)
					if not lots.has(cle):
						lots[cle] = []
					lots[cle].append(Transform3D(b, Vector3(x, h - 0.3 - pente * 1.6, z)))
					if haie:      # haie fournie : un second buisson contre le premier
						var q := Vector2(x, z) + Vector2.from_angle(rng.randf() * TAU) * 3.2
						if _libre(q.x, q.y):
							lots[cle].append(Transform3D(b.rotated(Vector3.UP, 1.7).scaled(Vector3.ONE * 0.85), Vector3(q.x, Bretagne.height(q.x, q.y) - 0.3 - pente, q.y)))
					if haie and h > 9.0 and rng.randf() < 0.10:
						var ca := Vector3i(floori(x / CELLULE), floori(z / CELLULE), rng.randi() % 3)
						if not arbres.has(ca):
							arbres[ca] = []
						arbres[ca].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.45, 0.75)), Vector3(x, h - 0.2, z)))
	var racine := Node3D.new()
	racine.name = "Fourres"
	scene.add_child(racine)
	var n := 0
	for cle: Vector3i in lots:
		n += lots[cle].size()
		for niv in 3:
			_lot(racine, "Fourre%d_%d_%d_L%d" % [cle.z, cle.x, cle.y, niv], essences[cle.z][niv], lots[cle],
				0.0 if niv == 0 else PORTEES[niv - 1], PORTEES[niv], niv == 0)
	if bois != null:
		for cle: Vector3i in arbres:
			n += arbres[cle].size()
			for niv in 3:
				var s := _source(bois, "Chenes", str(cle.z), "L%d" % niv)
				if s != null:
					_lot(bois, "Haie%d_%d_%d_L%d" % [cle.z, cle.x, cle.y, niv], s.multimesh.mesh, arbres[cle], s.visibility_range_begin, s.visibility_range_end, niv < 2)
	print("Côtes : ", n, " plants, ", lots.size(), " lots")

static func _lot(parent: Node, nom: String, mesh: Mesh, xf: Array, debut: float, fin: float, ombre: bool) -> MultiMeshInstance3D:
	var c := Vector3.ZERO
	for t: Transform3D in xf:
		c += t.origin / xf.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, Transform3D((xf[i] as Transform3D).basis, (xf[i] as Transform3D).origin - c))
		mm.set_instance_custom_data(i, Color(fposmod(xf[i].origin.x * 0.731, 1.0), 0.0, 0.0, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.name = nom
	mi.multimesh = mm
	mi.position = c
	mi.visibility_range_begin = debut
	mi.visibility_range_end = fin
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ombre else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Modèle déjà présent dans la map : préfixe_x_z_variante_niveau (variante vide = la première).
static func _source(parent: Node, prefixe: String, variante: String, niveau: String) -> MultiMeshInstance3D:
	for c in parent.get_children():
		var s := String(c.name).split("_")
		if c is MultiMeshInstance3D and s.size() == 5 and s[0] == prefixe and s[4] == niveau and (variante == "" or s[3] == variante):
			return c
	return null

static func _modele(parent: Node, prefixe: String, niveau: String) -> Mesh:
	var s := _source(parent, prefixe, "", niveau)
	return s.multimesh.mesh if s != null else null

## Dôme bosselé de demi-dimensions d (d.y = hauteur), n côtés, m anneaux ; COLOR.r = hauteur dans le dôme.
static func _dome(d: Vector3, n: int, m: int, graine: int, mat: Material) -> ArrayMesh:
	var bosses := FastNoiseLite.new()
	bosses.seed = graine
	bosses.frequency = 1.1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in m + 1:
		var a := PI * 0.5 * j / (m + 0.35)
		for i in n:
			var u := Vector3(cos(TAU * i / n) * cos(a), sin(a), sin(TAU * i / n) * cos(a))
			st.set_color(Color(u.y, 0, 0))
			st.add_vertex(u * d * (1.0 + 0.75 * bosses.get_noise_3dv(u * 1.9)))
	st.set_color(Color(1, 0, 0))
	st.add_vertex(Vector3(0, d.y * (1.0 + 0.3 * bosses.get_noise_1d(9.0)), 0))
	for j in m:
		for i in n:
			var a := j * n + i
			var b := j * n + (i + 1) % n
			for k: int in [a, b, a + n, b, b + n, a + n]:     # sens horaire vu du dehors
				st.add_index(k)
	for i in n:
		for k: int in [m * n + i, m * n + (i + 1) % n, (m + 1) * n]:
			st.add_index(k)
	st.generate_normals()
	st.set_material(mat)
	return st.commit()

## Rochers : chaos au bord de l'eau (jamais dans l'eau, la planche ne les touche pas) et affleurements dans la lande.
static func _rochers(scene: Node3D) -> void:
	var parent := scene.get_node_or_null("Rochers")
	if parent == null:
		return
	var modeles := {}       # variante -> [près, loin]
	for c in parent.get_children():
		var s := String(c.name).split("_")
		if c is MultiMeshInstance3D and s.size() == 5 and s[0] in ["Pres", "Loin"] and s[4] == "0":
			if not modeles.has(s[3]):
				modeles[s[3]] = [null, null]
			modeles[s[3]][0 if s[0] == "Pres" else 1] = (c as MultiMeshInstance3D).multimesh.mesh
	var cles := modeles.keys()
	if cles.is_empty():
		return
	var splat: Image = (load(Bretagne.DIR + "tex/splat.res") as Texture2D).get_image()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1789
	var lots := {}
	var hg := Bretagne.hgt
	var w := Bretagne.gw
	for j in range(1, Bretagne.gh - 1):
		for i in range(1, w - 1):
			var h := hg[j * w + i]
			if h < 0.35 or h > 26.0:
				continue
			var bord := h < 2.7
			if rng.randf() > (0.34 if bord else 0.05):
				continue
			var x := Bretagne.gx0 + i * Bretagne.step + rng.randf_range(-1.5, 1.5)
			var z := Bretagne.gz0 + j * Bretagne.step + rng.randf_range(-1.5, 1.5)
			var amas := _tache(z, x, 230.0) * 0.55 + _tache(x, z, 48.0) * 0.45
			var sable := splat.get_pixel(clampi(int((x - _rect.position.x) / _rect.size.x * splat.get_width()), 0, splat.get_width() - 1),
				clampi(int((z - _rect.position.y) / _rect.size.y * splat.get_height()), 0, splat.get_height() - 1)).a
			if sable > 0.55 or amas < (lerpf(0.42, 0.70, sable) if bord else 0.70) or not _libre(x, z):
				continue
			if not bord and absf(hg[j * w + i + 1] - h) + absf(hg[(j + 1) * w + i] - h) < 0.45:
				continue      # affleurements : sur les pentes et les ressauts, pas au milieu d'un pré
			var t := rng.randf_range(0.35, 1.0) * (1.0 + 1.1 * pow(rng.randf(), 4.0)) * (1.0 if bord else 1.25)
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25))).scaled(Vector3(t, t * rng.randf_range(0.7, 1.15), t))
			var cle := Vector3i(floori(x / CELLULE), floori(z / CELLULE), rng.randi() % mini(cles.size(), 2))
			if not lots.has(cle):
				lots[cle] = []
			lots[cle].append(Transform3D(b, Vector3(x, h - 0.12 * t, z)))
	var n := 0
	for cle: Vector3i in lots:
		n += lots[cle].size()
		var m: Array = modeles[cles[cle.z]]
		if m[0] != null and m[1] != null:
			_lot(parent, "CotePres%d_%d_%d" % [cle.z, cle.x, cle.y], m[0], lots[cle], 0.0, PRES_ROCHERS, false)
			_lot(parent, "CoteLoin%d_%d_%d" % [cle.z, cle.x, cle.y], m[1], lots[cle], PRES_ROCHERS, PORTEE_ROCHERS, false)
	print("Côtes : ", n, " rochers")

## Dunes (remi, 26 déc.) : oyats en touffes serrées puis clairsemées sur le haut des plages, taches nues entre elles.
## Même règle de hauteur que le sable herbeux du sol (variable dune de terrain_bretagne.gdshader).
static func _dunes(scene: Node3D) -> void:
	var src := scene.get_node_or_null("Oyats")
	if src == null:
		return
	var splat: Image = (load(Bretagne.DIR + "tex/splat.res") as Texture2D).get_image()
	if splat.is_compressed():
		splat.decompress()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2712
	var lots := {}
	for bz in int(_rect.size.y / (PAS_DUNE * 4.0)):
		for bx in int(_rect.size.x / (PAS_DUNE * 4.0)):
			var cx := _rect.position.x + (bx + 0.5) * PAS_DUNE * 4.0
			var cz := _rect.position.y + (bz + 0.5) * PAS_DUNE * 4.0
			var hc := Bretagne.height(cx, cz)
			if hc < 1.6 or hc > 13.0 or _sable(splat, cx, cz) < 0.05:
				continue
			for k in 16:
				var x := cx + (k % 4 - 2 + rng.randf()) * PAS_DUNE
				var z := cz + (k / 4 - 2 + rng.randf()) * PAS_DUNE
				var h := Bretagne.height(x, z)
				var amas := _tache(x, z, 48.0) * 0.6 + _tache(z, x, 230.0) * 0.4
				var d := smoothstep(2.0, 4.2, h + (amas - 0.5) * 3.0) * smoothstep(0.28, 0.50, amas) * smoothstep(0.06, 0.25, _sable(splat, x, z))
				if rng.randf() > d * 0.9 + 0.04 * smoothstep(1.8, 2.6, h) or not _libre(x, z):
					continue
				var t := rng.randf_range(0.5, 0.8) + 0.4 * d * rng.randf()
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(t, t * rng.randf_range(1.1, 1.7), t))
				var cle := Vector3i(floori(x / CELLULE_DUNE), floori(z / CELLULE_DUNE), rng.randi() % 3)
				if not lots.has(cle):
					lots[cle] = []
				lots[cle].append(Transform3D(b, Vector3(x, h - 0.05, z)))
	var n := 0
	for cle: Vector3i in lots:
		n += lots[cle].size()
		for niv in 3:
			var s := _source(src, "Oyats", str(cle.z), "L%d" % niv)
			if s != null:
				_lot(src, "Dune%d_%d_%d_L%d" % [cle.z, cle.x, cle.y, niv], s.multimesh.mesh, lots[cle], s.visibility_range_begin, s.visibility_range_end, false)
	print("Côtes : ", n, " oyats de dune, ", lots.size(), " lots")

static func _sable(splat: Image, x: float, z: float) -> float:
	return splat.get_pixel(clampi(int((x - _rect.position.x) / _rect.size.x * splat.get_width()), 0, splat.get_width() - 1),
		clampi(int((z - _rect.position.y) / _rect.size.y * splat.get_height()), 0, splat.get_height() - 1)).a
