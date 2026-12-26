extends SceneTree
## Date d'avant la réduction de 15 % (tools/bretagne_echelle.gd) : ses positions sont les anciennes, ne plus la lancer telle quelle.
## Retouche de la Bretagne déjà précalculée (le script de génération d'origine n'existe plus).
## Déforme ensemble le relief, les falaises, les rochers, la végétation, la grille de hauteur, la mer,
## les obstacles, la carte marine, puis repose les lieux déplacés. Demandes de remi du 25 déc. 2026.
##   godot --path . -s tools/bretagne_retouche.gd                          (écrit les fichiers ; pas en --headless,
##                                                                          qui perd les instances des MultiMesh)
##   godot --headless --path . -s tools/bretagne_retouche.gd -- --essai    (hauteurs seules, avant et après, dans user://)
## La carte marine se met à jour ensuite, à partir de ces deux grilles, avec tools/bretagne_carte.py.
## À passer une seule fois sur la carte d'origine : la marque « retouche » dans bretagne_data.res
## empêche un second passage. Pour régler, restaurer d'abord maps/bretagne et assets/ui depuis git.

const DIR := "res://maps/bretagne/"
const Maisons := preload("res://scripts/world/bretagne/maisons.gd")
const Chapelle := preload("res://scripts/world/bretagne/chapelle_menhirs.gd")
const LieuSemaphore := preload("res://scripts/world/bretagne/semaphore.gd")
const Chateau := preload("res://scripts/world/bretagne/chateau.gd")
const PierresLevees := preload("res://scripts/world/bretagne/menhirs.gd")
const Epave := preload("res://scripts/world/bretagne/epave.gd")
const VERSION := 1

# --- Île du château : plus petite, contour et dessus irréguliers -------------------------
const CH_C := Vector2(-690.0, -158.0)
const CH_R0 := 175.0
const CH_R1 := 300.0
const CH_POS := Vector2(-713.0, -160.0)          # château (nouveau)
# --- Île du sémaphore : plus basse, dessus en falaises cassées ---------------------------
const SE_C := Vector2(-5.0, -125.0)
const SE_R0 := 165.0
const SE_R1 := 235.0
const SE_POS := Vector2(-14.0, -128.0)
# --- Île des Arches et de la Grotte (et îlots voisins) : nettement plus basse -------------
const AR_R := Rect2(1200.0, -612.0, 842.0, 652.0)
const AR_BAS := 9.0              # sous cette hauteur rien ne bouge : passages des arches et de la grotte
const AR_CHENAUX := [[Vector2(1935, -285), Vector2(1938, -215)], [Vector2(1938, -215), Vector2(1962, -100)],
	[Vector2(1385, -318), Vector2(1440, -278)], [Vector2(1580, -352), Vector2(1645, -330)], [Vector2(1750, -405), Vector2(1835, -405)]]
const AR_SENTIERS := [
	[Vector2(1690, -52), Vector2(1682, -88), Vector2(1660, -118), Vector2(1668, -150), Vector2(1640, -182), Vector2(1600, -190), Vector2(1560, -168), Vector2(1510, -172), Vector2(1462, -152), Vector2(1410, -172), Vector2(1365, -158)],
	[Vector2(1668, -150), Vector2(1715, -172), Vector2(1760, -205), Vector2(1805, -212), Vector2(1845, -190), Vector2(1880, -205), Vector2(1908, -190)],
	[Vector2(1805, -212), Vector2(1815, -260), Vector2(1800, -305), Vector2(1822, -345)],
	[Vector2(1640, -182), Vector2(1648, -225), Vector2(1636, -262)]]
# --- Île aux Menhirs : lande vallonnée, rivage découpé, deux criques -----------------------
const ME_C := Vector2(-985.0, 42.0)
const ME_R0 := 118.0
const ME_R1 := 175.0
const ME_POS := Vector3(-992.0, 0.0, 40.0)       # origine des pierres (menhirs.gd), au niveau 0
const ME_CRIQUES := [[0.95, 0.52], [-0.85, 0.30]]  # [cap, demi-ouverture] vu du centre (rad)
const ME_SENTIER := [Vector2(-925, 112), Vector2(-944, 92), Vector2(-962, 74), Vector2(-986, 56), Vector2(-1012, 36), Vector2(-1036, 20)]
# --- Grande plage : [x où commence le raccord, x du bout, recul du rivage au bout (m)] ----
const PLAGE := [[1690.0, 1842.0, 25.0], [820.0, 673.0, 36.0]]
# --- Lieux déplacés ----------------------------------------------------------------------
const CHAPELLE_POS := Vector2(800.0, -14.0)
const CHAPELLE_ROT := 0.0
# épave échouée sur le haut-fond au sud du sémaphore, étrave vers l'île ; tremplin d'ouest en est
const EPAVE_POS := Vector2(-20.0, 5.0)       # mêmes valeurs que EPAVE dans bretagne.gd
const EPAVE_CAP := -95.0
const MANOIR_POS := Vector2(-1312.0, -354.0)
const MANOIR_ROT := 0.35 + PI

var n1 := FastNoiseLite.new()
var n2 := FastNoiseLite.new()
var n3 := FastNoiseLite.new()
var hgt0 := PackedFloat32Array()     # grille d'origine
var hgt1 := PackedFloat32Array()     # grille retouchée
var moy := PackedFloat32Array()      # hauteur moyenne du sol autour (île des Arches), sans les bras de mer
var gw := 0
var gh := 0
var gx0 := 0.0
var gz0 := 0.0
var step := 4.0

func _bruit(n: FastNoiseLite, sd: int, longueur: float, oct := 1) -> void:
	n.seed = sd
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 1.0 / longueur
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if oct > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = oct

# ================================================================== champs de déformation

func dans(p: Vector2) -> int:
	if p.distance_squared_to(CH_C) < CH_R1 * CH_R1:
		return 1
	if p.distance_squared_to(SE_C) < SE_R1 * SE_R1:
		return 2
	if AR_R.has_point(p) and not (p.x < 1290.0 and p.y > -110.0):
		return 3
	if p.distance_squared_to(ME_C) < ME_R1 * ME_R1:
		return 4
	return 0

## Emprises des zones déformées.
func zones() -> Array:
	var o: Array = [AR_R]
	for e in [[CH_C, CH_R1], [SE_C, SE_R1], [ME_C, ME_R1]]:
		o.append(Rect2(e[0] - Vector2.ONE * float(e[1]), Vector2.ONE * 2.0 * float(e[1])))
	return o

## Déplacement horizontal d'un point de la carte.
func plan(p: Vector2) -> Vector2:
	match dans(p):
		1:
			var d := p - CH_C
			var r := d.length()
			var t := d.angle()
			var s := 0.70 + 0.09 * sin(2.0 * t + 0.4) + 0.07 * sin(3.0 * t + 2.3) + 0.045 * sin(5.0 * t + 0.7)
			var w := 1.0 - smoothstep(CH_R0, CH_R1, r)
			return CH_C + d * lerpf(1.0, s, w) + Vector2(n1.get_noise_2dv(p), n1.get_noise_2dv(p + Vector2(900, 0))) * 9.0 * w
		2:
			var d := p - SE_C
			var r := d.length()
			var t := d.angle()
			var s := 0.98 + 0.08 * sin(3.0 * t + 1.1) + 0.06 * sin(5.0 * t + 2.0)
			var w := 1.0 - smoothstep(SE_R0, SE_R1, r)
			return SE_C + d * lerpf(1.0, s, w) + Vector2(n1.get_noise_2dv(p), n1.get_noise_2dv(p + Vector2(900, 0))) * 9.0 * w
		4:
			var d := p - ME_C
			var t := d.angle()
			var s := 0.98 + 0.08 * sin(3.0 * t + 0.5) + 0.05 * sin(5.0 * t + 2.6)
			var w := 1.0 - smoothstep(ME_R0, ME_R1, d.length())
			return ME_C + d * lerpf(1.0, s, w) + Vector2(n1.get_noise_2dv(p), n1.get_noise_2dv(p + Vector2(900, 0))) * 12.0 * w
	return p

## Paliers adoucis : gradins de falaise plutôt qu'une bosse ronde.
func _gradins(v: float, n: float) -> float:
	var a := v * n
	var i := floorf(a)
	return (i + smoothstep(0.62, 0.98, a - i)) / n

## Facteur de hauteur au point déjà déplacé q.
func haut(q: Vector2, zone: int) -> float:
	if zone == 1:
		var d := q - CH_C
		var w := 1.0 - smoothstep(CH_R0 * 0.8, CH_R1, d.length())
		var pad := 1.0 - smoothstep(37.0, 54.0, q.distance_to(CH_POS))
		var pente := smoothstep(-10.0, 95.0, d.dot(Vector2(0.86, 0.51)))
		var b := 0.5 + 0.5 * n2.get_noise_2dv(q) / 0.6
		var k := lerpf(0.74, 0.40, pente) - 0.20 * _gradins(clampf(b, 0.0, 1.0), 3.0) + 0.05 + 0.07 * n3.get_noise_2dv(q)
		return lerpf(1.0, lerpf(k, 0.74, pad), w)
	if zone == 2:
		var d := q - SE_C
		var w := 1.0 - smoothstep(SE_R0 * 0.85, SE_R1, d.length())
		var pad := 1.0 - smoothstep(17.0, 30.0, q.distance_to(SE_POS))
		var b := clampf(0.5 + 0.5 * n2.get_noise_2dv(q + Vector2(3000, 0)) / 0.55, 0.0, 1.0)
		var k := 0.27 + 0.36 * _gradins(b, 3.0) + 0.10 * n3.get_noise_2dv(q)
		return lerpf(1.0, lerpf(k, 0.60, pad), w)
	return 1.0

func _segments(q: Vector2, l: Array) -> float:
	var m := 1e9
	for i in l.size() - 1:
		m = minf(m, q.distance_to(Geometry2D.get_closest_point_to_segment(q, l[i], l[i + 1])))
	return m

## Part de crique (sable) autour de l'île aux Menhirs : 0 rocher, 1 plage.
func crique(q: Vector2) -> float:
	var a := (q - ME_C).angle() + n1.get_noise_2dv(q) * 0.25
	var k := 0.0
	for c in ME_CRIQUES:
		k = maxf(k, 1.0 - smoothstep(float(c[1]) * 0.75, float(c[1]) * 1.25, absf(angle_difference(a, c[0]))))
	return k

## Hauteur d'arrivée au point déjà déplacé q, pour une hauteur d'origine y.
func niveau(y: float, q: Vector2, zone: int) -> float:
	if zone == 3:
		if y <= AR_BAS:
			return y
		# mamelons et ravins à la place du plateau : la pente générale descend vers l'ouest et le sud
		var b := clampf(0.5 + 0.5 * n2.get_noise_2dv(q + Vector2(500, 7000)) / 0.5, 0.0, 1.0)
		var ravin := 1.0 - smoothstep(0.0, 0.16, absf(n1.get_noise_2dv(q * 0.62 + Vector2(0, 4000))))
		var k := 0.09 + 0.33 * _gradins(b, 3.0) + 0.10 * n3.get_noise_2dv(q)
		k += 0.08 * smoothstep(1600.0, 1900.0, q.x) - 0.05 * smoothstep(-160.0, -90.0, q.y)
		k = maxf(k * (1.0 - 0.6 * ravin), 0.05)
		var c := 1e9
		for e in AR_CHENAUX:
			c = minf(c, _segments(q, e))
		k = lerpf(maxf(k, 0.36), k, smoothstep(24.0, 60.0, c))     # voûtes : garder leur épaisseur
		var r := AR_BAS + (y - AR_BAS) * k
		if not moy.is_empty():
			# lames et surplombs de l'ancien plateau : une fois tassés ils feraient des éclats
			var m := lit(moy, q.x, q.y) + 2.0
			if m > AR_BAS and r > m:
				r = lerpf(r, m + (r - m) * 0.15, smoothstep(20.0, 45.0, c))
		return r
	if zone == 4:
		if y <= 0.2:
			return y
		var d := (q - ME_C).length()
		var w := 1.0 - smoothstep(ME_R0, ME_R1, d)
		var p := crique(q)
		var talus := (1.9 + 1.5 * n2.get_noise_2dv(q)) * smoothstep(0.35, 1.5, y) * (1.0 - p)
		var dos := 0.8 * smoothstep(1.4, 3.2, y) * (1.0 - smoothstep(20.0, 85.0, d))
		var bosses := (1.1 * n2.get_noise_2dv(q * 1.5 + Vector2(800, 0)) + 0.55 * n3.get_noise_2dv(q)) * smoothstep(1.2, 2.6, y)
		return y + (0.3 * smoothstep(0.2, 0.5, y) + maxf(talus + dos + bosses, -0.45 * y)) * w
	return hauteur(y, haut(q, zone))

func hauteur(y: float, k: float) -> float:
	return y if y <= 0.0 else y * lerpf(1.0, k, smoothstep(0.0, 6.0, y))

func deforme(v: Vector3) -> Vector3:
	var p := Vector2(v.x, v.z)
	var z := dans(p)
	if z == 0:
		return v
	var q := plan(p)
	return Vector3(q.x, niveau(v.y, q, z), q.y)

## Point d'origine qui arrive en q (point fixe : les déplacements sont contractants).
func inverse(q: Vector2) -> Vector2:
	if dans(q) == 0 or dans(q) == 3:
		return q
	var p := q
	for i in 40:
		var e := q - plan(p)
		p += e * 0.8
		if e.length_squared() < 0.0004:
			break
	return p

# ================================================================== grille de hauteur

func lit(g: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf((x - gx0) / step, 0.0, gw - 1.001)
	var v := clampf((z - gz0) / step, 0.0, gh - 1.001)
	var i := int(u)
	var j := int(v)
	var k := j * gw + i
	return lerpf(lerpf(g[k], g[k + 1], u - i), lerpf(g[k + gw], g[k + gw + 1], u - i), v - j)

func recul(x: float) -> float:
	for e in PLAGE:
		var t := (x - float(e[0])) / (float(e[1]) - float(e[0]))
		if t > 0.0 and t <= 1.0:
			return float(e[2]) * t * t * (3.0 - 2.0 * t)
	return 0.0

func _plage(x: float, z: float) -> float:
	var s := recul(x)
	if s <= 0.0:
		return lit(hgt0, x, z)
	# tout le profil de plage recule vers la terre ; l'effet s'éteint dans la dune
	return lit(hgt0, x, z - s * (1.0 - smoothstep(1035.0, 1120.0, z)) )

func fait_grille() -> void:
	hgt1 = hgt0.duplicate()
	for r: Rect2 in zones():
		for j in range(int((r.position.y - gz0) / step), int((r.end.y - gz0) / step) + 2):
			for i in range(int((r.position.x - gx0) / step), int((r.end.x - gx0) / step) + 2):
				var q := Vector2(gx0 + i * step, gz0 + j * step)
				var zo := dans(q)
				if zo > 0:
					var p := inverse(q)
					hgt1[j * gw + i] = niveau(lit(hgt0, p.x, p.y), q, zo)
	var mo := hgt1.duplicate()
	for j in range(int((AR_R.position.y - gz0) / step), int((AR_R.end.y - gz0) / step)):
		for i in range(int((AR_R.position.x - gx0) / step), int((AR_R.end.x - gx0) / step)):
			var s := 0.0
			var m := 0
			for b in range(-2, 3):
				for a in range(-2, 3):
					var v := hgt1[(j + b) * gw + i + a]
					if v > 6.0:
						s += v
						m += 1
			if m > 0:
				mo[j * gw + i] = s / m
	moy = mo
	for j in range(int((AR_R.position.y - gz0) / step), int((AR_R.end.y - gz0) / step)):
		for i in range(int((AR_R.position.x - gx0) / step), int((AR_R.end.x - gx0) / step)):
			var q := Vector2(gx0 + i * step, gz0 + j * step)
			if dans(q) == 3:
				hgt1[j * gw + i] = niveau(hgt0[j * gw + i], q, 3)
	for e in PLAGE:
		var xa := minf(e[0], e[1])
		var xb := maxf(e[0], e[1])
		var i0 := int((xa - 40.0 - gx0) / step)
		var i1 := int((xb + 40.0 - gx0) / step)
		var j0 := int((930.0 - gz0) / step)
		var j1 := int((1130.0 - gz0) / step)
		for j in range(j0, j1):
			for i in range(i0, i1):
				hgt1[j * gw + i] = _plage(gx0 + i * step, gz0 + j * step)
		# fondu de la marche sous l'eau et au bout du sable, sans toucher aux roches
		for n in 10:
			var src := hgt1.duplicate()
			for j in range(j0, j1):
				var z := gz0 + j * step
				var lim := 3.2 if z < 1024.0 else 12.0
				for i in range(i0, i1):
					var x := gx0 + i * step
					var w := 1.0 - smoothstep(16.0, 40.0, absf(x - float(e[1])))
					w *= 1.0 - smoothstep(1095.0, 1125.0, z)
					var k := j * gw + i
					if w <= 0.0 or hgt0[k] > lim:
						continue
					var s := 0.0
					var m := 0.0
					for a in range(-4, 5):
						if src[k + a] < lim:
							s += src[k + a]
							m += 1.0
					hgt1[k] = lerpf(src[k], s / m, w)

# ================================================================== maillages

func _touche(ab: AABB) -> bool:
	for r: Rect2 in zones():
		if Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z).grow(1.0).intersects(r):
			return true
	return false

func _touche_plage(ab: AABB) -> bool:
	for e in PLAGE:
		var xa := minf(e[0], e[1]) - 40.0
		if Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z).intersects(Rect2(xa, 930.0, absf(e[1] - e[0]) + 80.0, 200.0)):
			return true
	return false

func maille(m: ArrayMesh, plage: bool) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in m.get_surface_count():
		var ar := m.surface_get_arrays(s)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
		for i in vs.size():
			var v := vs[i]
			if dans(Vector2(v.x, v.z)) > 0:
				var a := deforme(v)
				var n := ns[i]
				# normale : deux tangentes déformées par différences finies
				var t := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
				var b := n.cross(t)
				var nn := (deforme(v + t * 0.6) - deforme(v - t * 0.6)).cross(deforme(v + b * 0.6) - deforme(v - b * 0.6))
				vs[i] = a
				if nn.length_squared() > 1e-8:
					nn = nn.normalized()
					ns[i] = nn if nn.dot(n) > -0.2 else -nn
			elif plage and v.z > 930.0 and v.z < 1130.0 and v.x > 630.0 and v.x < 1890.0:
				var dh := lit(hgt1, v.x, v.z) - lit(hgt0, v.x, v.z)
				if absf(dh) > 0.001:
					vs[i] = v + Vector3(0, dh, 0)
					ns[i] = Vector3(lit(hgt1, v.x - 2, v.z) - lit(hgt1, v.x + 2, v.z), 4.0, lit(hgt1, v.x, v.z - 2) - lit(hgt1, v.x, v.z + 2)).normalized()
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

func decor(m: MultiMesh, chasse: bool) -> MultiMesh:
	## Suit la déformation ; la végétation posée sur l'emprise d'un lieu est retirée.
	var tr: Array = []
	var change := false
	for i in (m.instance_count if m.visible_instance_count < 0 else m.visible_instance_count):
		var t := m.get_instance_transform(i)
		var p := Vector2(t.origin.x, t.origin.z)
		var garde := true
		if dans(p) > 0:
			t.origin = deforme(t.origin)
			change = true
		elif recul(p.x) > 0.0 and p.y > 930.0 and p.y < 1130.0:
			t.origin.y += lit(hgt1, p.x, p.y) - lit(hgt0, p.x, p.y)
			change = true
		if chasse:
			for l in [[CH_POS, 38.0], [SE_POS, 21.0], [CHAPELLE_POS, 16.0], [MANOIR_POS, 19.0]]:
				if Vector2(t.origin.x, t.origin.z).distance_to(l[0]) < l[1]:
					garde = false
					change = true
		if garde:
			tr.append([t, m.get_instance_color(i) if m.use_colors else Color.WHITE, m.get_instance_custom_data(i) if m.use_custom_data else Color.BLACK])
	if not change:
		return null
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

func scene(nom: String) -> void:
	var r: Node = load(DIR + nom + ".scn").instantiate()
	var n := 0
	for c in r.find_children("*", "GeometryInstance3D", true, false):
		if c is MeshInstance3D and c.mesh is ArrayMesh:
			var ab: AABB = c.mesh.get_aabb()
			var pl: bool = nom == "relief" and _touche_plage(ab)
			if not String(c.name).begins_with("Lointain") and (_touche(ab) or pl):
				c.mesh = maille(c.mesh, pl)
				n += 1
		elif c is MultiMeshInstance3D and c.multimesh != null and not String(c.name).begins_with("Seme"):
			var o := decor(c.multimesh, nom != "rochers")
			if o != null:
				n += 1
				if o.instance_count == 0:
					c.get_parent().remove_child(c)
					c.free()
				else:
					c.multimesh = o
	var plus := semis(r, nom)
	n += plus
	print(nom, " : ", n, " morceaux, dont ", plus, " ajoutés")
	if n > 0:
		enregistre(r, nom)
	r.free()

# ================================================================== semis (rochers, ajoncs, oyats)

func _pente(q: Vector2) -> float:
	return Vector2(sol(q + Vector2(3, 0)) - sol(q - Vector2(3, 0)), sol(q + Vector2(0, 3)) - sol(q - Vector2(0, 3))).length() / 6.0

func _pierre_a(q: Vector2, marge: float) -> bool:
	for p in PierresLevees.pierres():
		if (p[0] as Vector2 + Vector2(ME_POS.x, ME_POS.z)).distance_to(q) < float(p[2]) * 0.6 + marge:
			return true
	return false

func _sentier(q: Vector2) -> float:
	var m := _segments(q, ME_SENTIER)
	for l in AR_SENTIERS:
		m = minf(m, _segments(q, l))
	return m

## Rend { variante : [transforms] } pour une famille.
func _lots(nom: String) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = hash(nom) & 0xffff
	var o := {}
	var pose := func(fam: String, nv: int, q: Vector2, s: float, enfonce: float, incline: float) -> void:
		var b := Basis(Vector3.UP, g.randf() * TAU)
		if incline > 0.0:
			b = Basis.from_euler(Vector3(g.randf_range(-incline, incline), 0, g.randf_range(-incline, incline))) * b
			b = b.scaled_local(Vector3(g.randf_range(0.8, 1.2), g.randf_range(0.85, 1.35), g.randf_range(0.8, 1.2)))
		var cle := [fam, g.randi() % nv]
		if not o.has(cle):
			o[cle] = []
		o[cle].append(Transform3D(b.scaled_local(Vector3.ONE * s), Vector3(q.x, sol(q) - enfonce * s, q.y)))
	if nom == "rochers":
		# chaos rocheux au pied du talus des Menhirs, en paquets
		for i in 5200:
			var q := ME_C + Vector2.from_angle(g.randf() * TAU) * g.randf_range(60.0, 150.0)
			var y := sol(q)
			if dans(q) != 4 or crique(q) > 0.25 or y < -1.6 or y > 3.0:
				continue
			var paquet := smoothstep(-0.05, 0.35, n3.get_noise_2dv(q * 0.7) + 0.35 * n2.get_noise_2dv(q))
			if g.randf() > paquet * 0.55 + 0.03:
				continue
			pose.call("Pres", 4, q, g.randf_range(0.7, 1.5) if g.randf() < 0.6 else g.randf_range(1.6, 3.6), 0.35, 0.25)
		# affleurements dans la lande
		for i in 26:
			var c := ME_C + Vector2.from_angle(g.randf() * TAU) * 85.0 * sqrt(g.randf())
			if sol(c) < 2.6 or crique(c) > 0.4 and c.distance_to(ME_C) > 55.0:
				continue
			for k in g.randi_range(2, 6):
				var q := c + Vector2(g.randfn(0, 2.6), g.randfn(0, 2.0))
				if not _pierre_a(q, 2.5) and _sentier(q) > 3.5:
					pose.call("Pres", 4, q, g.randf_range(0.4, 1.3), 0.45, 0.2)
		# tors et éboulis sur l'île des Arches
		for i in 900:
			var c := Vector2(g.randf_range(1215, 2035), g.randf_range(-600, -30))
			var y := sol(c)
			if dans(c) != 3 or y < 10.5:
				continue
			var pe := _pente(c)
			if g.randf() > 0.10 + 1.3 * smoothstep(0.22, 0.7, pe) + 0.5 * smoothstep(0.1, 0.4, n3.get_noise_2dv(c)):
				continue
			var gros := g.randf() < 0.3
			for k in g.randi_range(2, 7):
				var q := c + Vector2(g.randfn(0, 4.0), g.randfn(0, 4.0))
				if sol(q) > 9.5 and _sentier(q) > 4.0:
					pose.call("Pres", 4, q, g.randf_range(1.6, 3.4) if gros and k < 2 else g.randf_range(0.5, 1.6), 0.4, 0.25)
	elif nom == "ajoncs":
		for i in 3600:
			var q := ME_C + Vector2.from_angle(g.randf() * TAU) * 105.0 * sqrt(g.randf())
			var y := sol(q)
			if y < 2.0 or g.randf() > smoothstep(-0.05, 0.25, n3.get_noise_2dv(q + Vector2(70, 0)) + 0.008 * (q.distance_to(ME_C) - 45.0)):
				continue
			if crique(q) > 0.4 and y < 2.8 or _pierre_a(q, 3.2) or _sentier(q) < 4.5:
				continue
			pose.call("Ajonc", 3, q, g.randf_range(0.30, 0.72), 0.12, 0.0)
		for i in 26000:
			var q := Vector2(g.randf_range(1215, 2035), g.randf_range(-600, -30))
			if dans(q) != 3 or sol(q) < 10.0 or _pente(q) > 0.6 or _sentier(q) < 5.0:
				continue
			if g.randf() > smoothstep(-0.10, 0.22, n3.get_noise_2dv(q * 0.7 + Vector2(70, 0)) + 0.5 * n2.get_noise_2dv(q)):
				continue
			var f: Array = [["Ajonc", 3], ["Ajonc", 3], ["Ajonc", 3], ["Buissons", 3], ["Ronces", 2]][g.randi() % 5]
			pose.call(f[0], f[1], q, g.randf_range(0.45, 1.05), 0.15, 0.0)
	elif nom == "oyats":
		for i in 5000:
			var q := ME_C + Vector2.from_angle(g.randf() * TAU) * g.randf_range(40.0, 125.0)
			var y := sol(q)
			if crique(q) < 0.2 or y < 1.1 or y > 3.0 or _sentier(q) < 3.5 or _pierre_a(q, 2.5) or g.randf() > 0.4:
				continue
			pose.call("Oyats", 3, q, g.randf_range(0.6, 1.1), 0.05, 0.0)
	return o

## Ajoute les semis à la scène, par carrés de 160 m, avec les mêmes maillages et distances de vue que l'existant.
func semis(r: Node, nom: String) -> int:
	if not nom in ["rochers", "ajoncs", "oyats"]:
		return 0
	var modeles := {}
	for c in r.find_children("*", "MultiMeshInstance3D", true, false):
		var m := String(c.name).split("_")       # Famille_cx_cz_variante_niveau
		var cle := "%s_%s_%s" % [m[0], m[3], m[4]]
		if not modeles.has(cle):
			modeles[cle] = c
	var n := 0
	var g := RandomNumberGenerator.new()
	g.seed = 5
	var lots := _lots(nom)
	for l in lots:
		var carres := {}
		for t: Transform3D in lots[l]:
			var k := Vector2i(floori(t.origin.x / 160.0), floori(t.origin.z / 160.0))
			if l[0] == "Pres":       # les gros rochers portent une ombre et se voient de loin
				var gros := t.basis.get_scale().x > 2.4
				for cle in ["Pres_%d_%d" % [l[1], int(gros)], "Loin_%d_%d" % [l[1], int(gros)]]:
					carres.get_or_add([k, cle], []).append(t)
			else:
				for lv in 3:
					carres.get_or_add([k, "%s_%d_L%d" % [l[0], l[1], lv]], []).append(t)
		for ck in carres:
			var mo: MultiMeshInstance3D = modeles.get(ck[1])
			if mo == null:
				push_error("modèle absent : " + ck[1])
				continue
			var ts: Array = carres[ck]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = mo.multimesh.use_colors
			mm.use_custom_data = mo.multimesh.use_custom_data
			mm.mesh = mo.multimesh.mesh
			mm.instance_count = ts.size()
			for i in ts.size():
				mm.set_instance_transform(i, ts[i])
				if mm.use_custom_data:
					mm.set_instance_custom_data(i, Color(fposmod(ts[i].origin.x * 7.31 + ts[i].origin.z * 3.17, 1.0), 0, 0, 0))
				if mm.use_colors:
					mm.set_instance_color(i, Color.WHITE)
			var mi := mo.duplicate() as MultiMeshInstance3D
			mi.multimesh = mm
			mi.name = "Seme%s_%d_%d" % [ck[1], ck[0].x, ck[0].y]
			r.add_child(mi)
			n += 1
	print("  semis ", nom, " : ", lots.keys().map(func(k): return "%s%d %d" % [k[0], k[1], lots[k].size()]))
	return n

## Matières du sol des deux îles refaites : r granit, g galets, b lande, a sable.
func peint(si: Image) -> void:
	for z: Rect2 in [AR_R, Rect2(ME_C - Vector2.ONE * ME_R1, Vector2.ONE * 2.0 * ME_R1)]:
		for j in range(int((z.position.y - gz0) / step), int((z.end.y - gz0) / step)):
			for i in range(int((z.position.x - gx0) / step), int((z.end.x - gx0) / step)):
				var q := Vector2(gx0 + i * step, gz0 + j * step)
				var zo := dans(q)
				var y := hgt1[j * gw + i]
				if zo == 3 and y > 0.9 and y <= AR_BAS:
					var ro := smoothstep(0.14, 0.26, _pente(q))        # pied de falaise en roche, pas en sable
					if ro > 0.0:
						si.set_pixel(i, j, si.get_pixel(i, j).lerp(Color(1, 0, 0, 0), ro))
				elif zo == 3 and y > AR_BAS:
					var gr := smoothstep(0.42, 0.85, _pente(q)) + 0.7 * smoothstep(0.20, 0.42, n3.get_noise_2dv(q))
					var se := (1.0 - smoothstep(1.2, 4.2, _sentier(q))) * 0.9
					gr = clampf(gr, 0.0, 1.0) * (1.0 - se)
					si.set_pixel(i, j, Color(gr, 0.0, (1.0 - gr) * (1.0 - se), se))
				elif zo == 4 and y > 0.0:
					var p := crique(q)
					var la := smoothstep(lerpf(0.5, 1.0, p), lerpf(1.1, 1.7, p), y + 0.8 * n3.get_noise_2dv(q))
					var se := (1.0 - smoothstep(1.0, 4.0, _sentier(q))) * 0.75
					var gr := clampf(smoothstep(0.30, 0.55, _pente(q)) + 0.7 * smoothstep(0.2, 0.42, n3.get_noise_2dv(q + Vector2(0, 400))), 0.0, 1.0) * (1.0 - p) * (1.0 - se)
					# hors des criques, le bas du talus est rocheux, pas sableux
					gr = maxf(gr, (1.0 - la) * (1.0 - p) * (0.15 + 0.7 * smoothstep(-0.1, 0.2, n3.get_noise_2dv(q * 0.6))))
					la *= 1.0 - se
					var ga := (1.0 - la) * (1.0 - p) * 0.85
					si.set_pixel(i, j, Color(gr, ga * (1.0 - gr), la * (1.0 - gr), maxf(1.0 - la - ga, 0.0) * (1.0 - gr)))

func enregistre(r: Node, nom: String) -> void:
	for c in r.find_children("*", "", true, false):
		c.owner = r
	var ps := PackedScene.new()
	ps.pack(r)
	var e := ResourceSaver.save(ps, DIR + nom + ".scn", ResourceSaver.FLAG_COMPRESS)
	if e != OK:
		push_error("%s : %s" % [nom, error_string(e)])

# ================================================================== images

## Recalcule une image dans les zones déformées. rect : emprise monde de l'image (bords des pixels).
func image(im: Image, rect: Rect2) -> void:
	var src := im.duplicate() as Image
	var w := im.get_width()
	var h := im.get_height()
	var px := rect.size / Vector2(w, h)
	for z: Rect2 in zones():
		var a: Vector2 = (z.position - rect.position) / px
		var b: Vector2 = (z.end - rect.position) / px
		for j in range(maxi(int(a.y), 0), mini(int(b.y) + 1, h)):
			for i in range(maxi(int(a.x), 0), mini(int(b.x) + 1, w)):
				var q := rect.position + (Vector2(i, j) + Vector2(0.5, 0.5)) * px
				if dans(q) > 0 and dans(q) != 3:
					im.set_pixel(i, j, _bil(src, (inverse(q) - rect.position) / px - Vector2(0.5, 0.5), w, h))

func _bil(s: Image, u: Vector2, w: int, h: int) -> Color:
	u = u.clamp(Vector2.ZERO, Vector2(w - 1.001, h - 1.001))
	var i := int(u.x)
	var j := int(u.y)
	return s.get_pixel(i, j).lerp(s.get_pixel(i + 1, j), u.x - i).lerp(s.get_pixel(i, j + 1).lerp(s.get_pixel(i + 1, j + 1), u.x - i), u.y - j)

# ================================================================== lieux

func sol(p: Vector2) -> float:
	return lit(hgt1, p.x, p.y)

func _sol_local(o: Vector3, rot: float) -> Callable:
	return func(x: float, z: float) -> float:
		var q := Vector2(x, z).rotated(-rot) + Vector2(o.x, o.z)
		return sol(q) - o.y

func _obst(l: Array, o: Vector3, rot: float) -> Array:
	var out: Array = []
	for e in l:
		out.append([(e[0] as Vector2).rotated(-rot) + Vector2(o.x, o.z), (e[1] as Vector2).rotated(-rot) + Vector2(o.x, o.z), e[2], float(e[3]) + o.y, e[4]])
	return out

func _pose(p: Vector2, rayon: float) -> Vector3:
	var y := 1e9
	for i in 24:
		y = minf(y, sol(p + Vector2.from_angle(TAU * i / 24.0) * rayon))
	return Vector3(p.x, minf(y, sol(p)), p.y)

func lieux() -> Array:
	var r: Node3D = load(DIR + "lieux.scn").instantiate()
	for n in ["Semaphore", "Chapelle", "MaisonHameauChateau", "Hameau2", "Hameau3", "Menhirs"]:
		var c := r.get_node(n)
		r.remove_child(c)
		c.free()
	var ob: Array = []
	# château : même bâti, posé au milieu du plateau pour que toutes les tours portent sur la roche
	var ch := r.get_node("Chateau") as Node3D
	var pc := _pose(CH_POS, 24.0)
	ch.position = pc
	ob.append_array(_obst(Chateau.obstacles(), pc, 0.0))
	# fort : demi-tour sur place
	var fo := r.get_node("Fort") as Node3D
	fo.rotation.y = PI
	# sémaphore sans muret, au centre de l'île
	var se := LieuSemaphore.build(0)
	se.position = _pose(SE_POS, 9.0)
	r.add_child(se)
	ob.append_array(_obst(LieuSemaphore.obstacles(), se.position, 0.0))
	# chapelle sans enclos, sur l'île verte au centre du jeu
	var pch := _pose(CHAPELLE_POS, 6.0)
	var cha := Chapelle.build(0, _sol_local(pch, CHAPELLE_ROT))
	cha.name = "Chapelle"
	cha.position = pch
	cha.rotation.y = CHAPELLE_ROT
	r.add_child(cha)
	ob.append_array(_obst(Chapelle.obstacles(), pch, CHAPELLE_ROT))
	# manoir seul sur la grande île verte de l'ouest, avec son puits
	var pm := _pose(MANOIR_POS, 8.0)
	var ma := Maisons.manoir_isole(_sol_local(pm, MANOIR_ROT))
	ma.name = "Manoir"
	ma.position = pm
	ma.rotation.y = MANOIR_ROT
	r.add_child(ma)
	ob.append_array(_obst(Maisons.obstacles_liste([{"nom": "manoir", "pos": Vector2.ZERO}]), pm, MANOIR_ROT))
	var ep := r.get_node("Epave") as Node3D
	ep.position = Vector3(EPAVE_POS.x, 0.0, EPAVE_POS.y)
	ep.rotation.y = deg_to_rad(EPAVE_CAP)
	ob.append_array(_obst(Epave.obstacles(), ep.position, ep.rotation.y))
	# menhirs retaillés, plantés dans la lande
	var sm := func(x: float, z: float) -> float: return sol(Vector2(x + ME_POS.x, z + ME_POS.z))
	var me := PierresLevees.build(0, sm)
	me.name = "Menhirs"
	me.position = ME_POS
	r.add_child(me)
	ob.append_array(_obst(PierresLevees.obstacles(sm), ME_POS, 0.0))
	# un lieu qui apparaît pile entre deux niveaux de détail restait invisible (marges de 8 m des deux côtés)
	for g in r.find_children("*", "GeometryInstance3D", true, false):
		if g.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED:
			g.visibility_range_begin_margin = 0.0
			if g.visibility_range_end > 0.0:
				g.visibility_range_end_margin = 0.0
	print("château ", pc, "  sémaphore ", se.position, "  chapelle ", pch, "  manoir ", pm)
	enregistre(r, "lieux")
	r.free()
	return ob

func _pres(e: Array, c: Vector2, r: float) -> bool:
	return ((e[0] as Vector2) + (e[1] as Vector2)).distance_to(c * 2.0) < r * 2.0

func obstacles(l: Array, ajout: Array) -> Array:
	var out: Array = []
	for e in l:
		var m: String = e[4]
		var a: Vector2 = e[0]
		if m in ["Touché le château", "Touché le sémaphore", "la chapelle", "le clocher", "le calvaire", "un menhir", "Dans l'épave !"]:
			continue
		if m in ["Maison", "Touché le muret"] and (_pres(e, Vector2(-759.8, -150.6), 60.0) or _pres(e, Vector2(900, 1080), 90.0) or _pres(e, Vector2(1450, 1080), 90.0)):
			continue
		e = e.duplicate()
		if m == "Rochers du fort":
			var f := Vector2(672.0, -1120.0)
			e[0] = f * 2.0 - a
			e[1] = f * 2.0 - (e[1] as Vector2)
		elif dans(a) > 0 or dans(e[1]) > 0:
			var b: Vector2 = e[1]
			e[0] = plan(a)
			e[1] = plan(b)
			e[3] = niveau(e[3], e[0], dans(a) if dans(a) > 0 else dans(b))
		out.append(e)
	out.append_array(ajout)
	return out

# ================================================================== passe complète

func _init() -> void:
	_bruit(n1, 41, 85.0)
	_bruit(n2, 77, 62.0, 2)
	_bruit(n3, 12, 17.0, 2)
	var d: Resource = load(DIR + "bretagne_data.res")
	if d.has_meta("retouche"):
		push_error("Carte déjà retouchée : restaurer maps/bretagne et assets/ui depuis git avant de relancer.")
		quit(1)
		return
	var hi: Image = d.get_meta("hgt")
	gw = hi.get_width()
	gh = hi.get_height()
	hgt0 = hi.get_data().to_float32_array()
	var obj: Dictionary = d.get_meta("obj")
	gx0 = obj.grid.x0
	gz0 = obj.grid.z0
	step = obj.grid.step
	fait_grille()
	if "--essai" in OS.get_cmdline_user_args():
		for e in [["avant", hgt0], ["apres", hgt1]]:
			var f := FileAccess.open("user://bretagne_%s.bin" % e[0], FileAccess.WRITE)
			f.store_buffer((e[1] as PackedFloat32Array).to_byte_array())
			f.close()
			print(ProjectSettings.globalize_path("user://bretagne_%s.bin" % e[0]))
		quit()
		return
	if DisplayServer.get_name() == "headless":
		push_error("À lancer avec un vrai rendu (sans --headless) : sinon la végétation est perdue.")
		quit(1)
		return
	for s in ["relief", "falaises", "falaises2", "falaises3", "rochers", "pins", "feuillus", "masses", "ajoncs", "oyats", "branchages"]:
		scene(s)
	var ajout := lieux()
	# données lues par le jeu
	d.set_meta("hgt", Image.create_from_data(gw, gh, false, Image.FORMAT_RF, hgt1.to_byte_array()))
	var de: Image = d.get_meta("depth")
	var mp: Image = d.get_meta("map")
	var cs: float = obj.grid.cstep
	var rc := Rect2(gx0 - cs * 0.5, gz0 - cs * 0.5, de.get_width() * cs, de.get_height() * cs)
	image(de, rc)
	image(mp, rc)
	for j in de.get_height():
		for i in de.get_width():
			var c := de.get_pixel(i, j)
			c.r = lit(hgt1, gx0 + i * cs, gz0 + j * cs)
			de.set_pixel(i, j, c)
	d.set_meta("depth", de)
	d.set_meta("map", mp)
	var sh: PackedFloat32Array = d.get_meta("shore")
	for i in gw:
		sh[i * 2] += recul(gx0 + i * step)
	d.set_meta("shore", sh)
	var ro: Array = []
	for v: Vector4 in d.get_meta("rocks4"):
		if dans(Vector2(v.x, v.y)) > 0:
			var q := plan(Vector2(v.x, v.y))
			v = Vector4(q.x, q.y, v.z, niveau(v.w, q, dans(Vector2(v.x, v.y))))
		ro.append(v)
	d.set_meta("rocks4", ro)
	d.set_meta("obstacles", obstacles(d.get_meta("obstacles"), ajout))
	var rp: Dictionary = obj.plan.reperes
	rp.semaphore = [SE_POS.x, SE_POS.y]
	rp.chateau = {"pos": [CH_POS.x, CH_POS.y]}
	rp.chapelle = {"pos": [CHAPELLE_POS.x, CHAPELLE_POS.y]}
	rp.manoir = {"pos": [MANOIR_POS.x, MANOIR_POS.y]}
	rp.epave = [EPAVE_POS.x, EPAVE_POS.y]
	rp.menhirs = {"centre": [ME_POS.x, ME_POS.z]}
	d.set_meta("obj", obj)
	d.set_meta("retouche", VERSION)
	ResourceSaver.save(d, DIR + "bretagne_data.res", ResourceSaver.FLAG_COMPRESS)
	# matières du sol
	var t: PortableCompressedTexture2D = load(DIR + "tex/splat.res")
	var si := t.get_image()
	si.clear_mipmaps()
	image(si, Rect2(gx0 - 2.0, gz0 - 2.0, gw * step, gh * step))
	peint(si)
	si.generate_mipmaps()
	var nt := PortableCompressedTexture2D.new()
	nt.keep_compressed_buffer = true      # sans lui le fichier enregistré est vide
	nt.create_from_image(si, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	ResourceSaver.save(nt, DIR + "tex/splat.res", ResourceSaver.FLAG_COMPRESS)
	# paysage de l'île aux Menhirs : granit gris et lande verte plutôt que tout rose
	var tb: PortableCompressedTexture2D = load(DIR + "tex/biome.res")
	var bi := tb.get_image()
	bi.clear_mipmaps()
	for j in bi.get_height():
		for i in bi.get_width():
			var q := Vector2(gx0 + i * step, gz0 + j * step)
			if dans(q) == 4:
				var w := 1.0 - smoothstep(ME_R0 + 20.0, ME_R1, q.distance_to(ME_C))
				bi.set_pixel(i, j, bi.get_pixel(i, j).lerp(Color(0.22, 0.12, 0.0, 0.42), w))
	bi.generate_mipmaps()
	var nb := PortableCompressedTexture2D.new()
	nb.keep_compressed_buffer = true
	nb.create_from_image(bi, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	ResourceSaver.save(nb, DIR + "tex/biome.res", ResourceSaver.FLAG_COMPRESS)
	quit()
