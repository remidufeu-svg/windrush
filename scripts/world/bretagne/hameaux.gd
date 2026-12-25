extends RefCounted
## Villages de la Bretagne (remi 25 déc. : trop de maisons, alignées sur le quai, trop blanches, fleurs au pied).
## Trois hameaux au bourg, trois sur l'île du Port, deux écarts sur la côte : longères de granit gris le long de
## chemins qui longent l'eau puis montent dans les terres. Remplace au chargement les nœuds cuits RETIRER de
## lieux.scn. Tout se cale sur Bretagne.height : seules les constantes ci-dessous sont à la main (mètres monde).

const Bretagne := preload("res://scripts/world/bretagne.gd")
const Maisons := preload("res://scripts/world/bretagne/maisons.gd")

const RETIRER := ["Bourg", "Village", "Hameau1", "Hameau4"]
## Zones dont les obstacles « Maison » cuits sont remplacés (mêmes maisons que RETIRER).
const ZONES := [Rect2(-760, 900, 660, 280), Rect2(1640, 430, 230, 170), Rect2(340, 1130, 90, 70), Rect2(2010, 950, 140, 70)]

## Chemins : demi-largeur (m) et ligne lissée.
const CHEMINS := {
	# bourg : la route du port longe le quai et l'anse, trois ruelles montent dans les terres
	"port": [2.3, [Vector2(-584, 938), Vector2(-576, 965), Vector2(-575, 1076), Vector2(-564, 1097), Vector2(-505, 1112), Vector2(-440, 1123), Vector2(-370, 1123), Vector2(-296, 1122), Vector2(-256, 1106), Vector2(-216, 1086), Vector2(-190, 1056), Vector2(-160, 1046), Vector2(-120, 1052)]],
	"arriere": [1.5, [Vector2(-575, 1052), Vector2(-597, 1040), Vector2(-604, 1010), Vector2(-600, 976), Vector2(-577, 960)]],
	"haute": [1.7, [Vector2(-520, 1110), Vector2(-512, 1138), Vector2(-478, 1152), Vector2(-430, 1158), Vector2(-385, 1155), Vector2(-352, 1144), Vector2(-338, 1123)]],
	"montee": [1.7, [Vector2(-446, 1122), Vector2(-440, 1140), Vector2(-436, 1158), Vector2(-430, 1184), Vector2(-438, 1212), Vector2(-428, 1250), Vector2(-436, 1290), Vector2(-420, 1334)]],
	"bois": [1.6, [Vector2(-207, 1080), Vector2(-203, 1102), Vector2(-208, 1128), Vector2(-203, 1152), Vector2(-190, 1172), Vector2(-196, 1210), Vector2(-214, 1250)]],
	"bois_bas": [1.4, [Vector2(-206, 1112), Vector2(-190, 1104), Vector2(-178, 1086), Vector2(-178, 1050)]],
	# île : quai, puis montée à flanc de coteau jusqu'au plateau
	"quai": [2.0, [Vector2(1668, 459), Vector2(1748, 459), Vector2(1772, 468), Vector2(1814, 487), Vector2(1833, 502), Vector2(1835, 530), Vector2(1837, 562), Vector2(1848, 565), Vector2(1857, 555), Vector2(1864, 538), Vector2(1868, 516), Vector2(1869, 492), Vector2(1875, 473), Vector2(1878, 458), Vector2(1870, 443), Vector2(1852, 436), Vector2(1830, 432), Vector2(1812, 420), Vector2(1806, 400)]],
	"plateau": [1.5, [Vector2(1850, 436), Vector2(1846, 420), Vector2(1852, 404)]],
}
## Hameaux : [chemin, distance depuis son départ (m), côté (1 droite, -1 gauche), recul, maison, angle (deg), murs]
## murs : g granit gris, o granit plus chaud, b badigeon passé (rares).
const HAMEAUX := [
	# bourg, hameau de la digue
	["port", 38, 1, 2.0, "pecheur", 0, "g"], ["port", 52, 1, 2.4, "penty", 3, "b"], ["port", 73, 1, 3.0, "longere", -2, "g"], ["port", 92, 1, 2.2, "bourg_etroite", 0, "g"], ["port", 101, 1, 2.0, "pecheur", 0, "o"],
	["arriere", 42, -1, 2.5, "penty", 5, "g"], ["arriere", 62, -1, 3.5, "grange", 90, "g"], ["arriere", 34, 1, 3.0, "abri", 4, "g"], ["arriere", 80, -1, 2.5, "pecheur", -8, "g"],
	# bourg, hameau du port
	["port", 248, 1, 2.0, "pecheur", 0, "g"], ["port", 260, 1, 2.0, "bourg", 0, "g"], ["port", 275, 1, 2.2, "penty", 2, "g"], ["port", 311, 1, 2.6, "longere", -3, "o"], ["port", 330, 1, 2.0, "pecheur", 0, "b"], ["port", 340, 1, 2.0, "bourg_etroite", 0, "g"],
	["haute", 74, -1, 3.0, "corps_en_l", 0, "g"], ["haute", 66, 1, 3.0, "penty", 6, "g"], ["haute", 127, 1, 3.5, "longere", -4, "g"], ["haute", 148, 1, 3.0, "grange", 90, "g"], ["haute", 128, -1, 3.0, "pecheur", 5, "o"],
	["montee", 53, 1, 3.0, "penty", 4, "b"], ["montee", 66, -1, 4.0, "gardien_pierre", -5, "g"],
	# bourg, hameau du bois
	["bois", 14, 1, 3.0, "pecheur", 0, "g"], ["bois", 31, 1, 3.5, "penty", 6, "g"], ["bois", 50, 1, 3.0, "longere", -5, "g"], ["bois", 50, -1, 3.5, "corps_en_l", 4, "o"], ["bois", 72, -1, 4.0, "grange", 90, "g"], ["bois_bas", 28, -1, 3.0, "penty", 0, "b"], ["bois_bas", 47, -1, 3.0, "pecheur", 4, "g"],
	# île, hameau du quai
	["quai", 22, -1, 1.6, "pecheur", 0, "g"], ["quai", 33, -1, 1.8, "penty", 0, "g"], ["quai", 50, -1, 1.6, "bourg", 0, "g"], ["quai", 60, -1, 1.5, "bourg_etroite", 0, "b"], ["quai", 73, -1, 1.8, "blanche", 0, "g"],
	# île, hameau de la cale
	["quai", 191, -1, 1.8, "pecheur", 0, "g"], ["quai", 209, -1, 2.0, "longere", 0, "o"], ["quai", 227, -1, 1.6, "penty", 0, "g"],
	# île, hameau du haut
	["quai", 384, 1, 3.0, "penty", 5, "g"], ["quai", 404, -1, 3.0, "longere", -4, "g"], ["quai", 424, -1, 3.0, "pecheur", 6, "g"], ["quai", 420, 1, 3.5, "grange", 90, "g"], ["plateau", 24, 1, 3.0, "corps_en_l", -6, "o"], ["plateau", 30, -1, 3.0, "pecheur", 3, "b"],
]
## Écarts sans chemin : [x, z, maison, cap de la façade (deg, 0 = vers le nord), murs]
const ECARTS := [
	[396, 1182, "longere", 27, "g"], [375, 1190, "pecheur", 14, "g"], [413, 1176, "abri", 32, "g"],
	[2030, 994, "penty", -9, "g"], [2050, 1003, "longere", -20, "g"], [2071, 1006, "pecheur", -4, "b"], [2053, 1022, "grange", 62, "g"],
]
## Arbres et fourrés plantés : [x, z, rayon, chênes, fourrés]
const BOSQUETS := [
	[-616, 1024, 16, 2, 6], [-612, 962, 14, 1, 6], [-586, 1066, 12, 1, 3],
	[-470, 1180, 24, 5, 9], [-398, 1178, 22, 5, 8], [-365, 1164, 16, 2, 6], [-462, 1138, 12, 2, 4], [-405, 1138, 12, 2, 4], [-505, 1165, 16, 3, 5], [-440, 1235, 16, 3, 6],
	[-226, 1140, 16, 3, 7], [-180, 1140, 16, 4, 7], [-192, 1190, 18, 3, 6],
	[1695, 438, 14, 0, 7], [1735, 440, 14, 0, 7], [1853, 530, 9, 0, 5], [1838, 410, 18, 3, 7], [1868, 428, 14, 2, 5], [1822, 445, 10, 1, 4],
	[390, 1199, 16, 3, 5], [2064, 1024, 18, 3, 6],
]
## Murets de pierre sèche, courts, le long des enclos.
const MURETS := [
	[Vector2(-500, 1149), Vector2(-482, 1158), Vector2(-478, 1176)], [Vector2(-424, 1166), Vector2(-421, 1188), Vector2(-398, 1190)],
	[Vector2(-612, 1050), Vector2(-616, 1034), Vector2(-613, 1020)], [Vector2(-213, 1140), Vector2(-216, 1158), Vector2(-206, 1174)],
	[Vector2(1838, 440), Vector2(1822, 437), Vector2(1810, 428)],
]
const PUITS := [Vector2(-444.5, 1163.5), Vector2(-197, 1131), Vector2(1840, 429)]

const PAS := 0.5                        # m par pixel du masque des chemins
const VUES := [Rect2(-640, 910, 540, 430), Rect2(1650, 390, 240, 190)]   # zones couvertes par le masque

static var _lignes := {}


## Retire les villages cuits et pose les hameaux dans la scène de la map (avant PorzStream.setup).
static func appliquer(scene: Node3D) -> void:
	var lieux := scene.get_node_or_null("Lieux")
	if lieux != null:
		for n: String in RETIRER:
			var v := lieux.get_node_or_null(n)
			if v != null:
				lieux.remove_child(v)
				v.free()
	var l := liste()
	var racine := Maisons.placer(l, Bretagne.height)
	racine.name = "Hameaux"
	racine.add_child(_herbes(l))
	for i in MURETS.size():
		racine.add_child(Maisons.muret(MURETS[i], Bretagne.height, 0.85, 0.12, 40 + i))
	for p: Vector2 in PUITS:
		var w := Maisons.puits(0.1)
		w.position = Vector3(p.x, Bretagne.height(p.x, p.y), p.y)
		racine.add_child(w)
	for nom: String in CHEMINS:
		var s := _soutenement(nom)
		if s != null:
			racine.add_child(s)
	scene.add_child(racine)
	_degager(scene, l)
	_planter(scene, l)
	_masque()


## Obstacles cuits de la map, maisons des villages remplacées par celles des hameaux.
static func obstacles(cuits: Array) -> Array:
	var out := cuits.filter(func(o: Array) -> bool:
		if String(o[4]) != "Maison":
			return true
		for z: Rect2 in ZONES:
			if z.has_point(o[0]):
				return false
		return true)
	for e: Dictionary in liste():
		var o: Array = Maisons.obstacles_liste([e])[0]
		o[3] = float(o[3]) + Maisons._assise(e, Bretagne.height)
		out.append(o)
	return out


## Ligne lissée d'un chemin, un point tous les 2 m environ.
static func ligne(nom: String) -> PackedVector2Array:
	if not _lignes.has(nom):
		var c := Curve2D.new()
		var p: Array = CHEMINS[nom][1]
		for i in p.size():
			var t: Vector2 = (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
			var a := (p[i] as Vector2).distance_to(p[maxi(i - 1, 0)]) / 3.0
			var b := (p[i] as Vector2).distance_to(p[mini(i + 1, p.size() - 1)]) / 3.0
			c.add_point(p[i], -t * a, t * b)
		c.bake_interval = 2.0
		_lignes[nom] = c.get_baked_points()
	return _lignes[nom]

## Point et direction à s mètres du départ.
static func _a(nom: String, s: float) -> Array:
	var l := ligne(nom)
	for i in l.size() - 1:
		var d := l[i].distance_to(l[i + 1])
		if s <= d or i == l.size() - 2:
			return [l[i].lerp(l[i + 1], minf(s / d, 1.0)), (l[i + 1] - l[i]).normalized()]
		s -= d
	return [l[0], Vector2.RIGHT]

static func _style(murs: String, r: RandomNumberGenerator) -> Color:
	# le granit gris domine, volets passés ; badigeon à moitié parti, jamais d'enduit neuf
	var volets: Array = ["bleu_gris", "gris_vert", "ardoise", "bois", "sauge", "bleu"]
	var v: String = volets[r.randi() % volets.size()]
	match murs:
		"b": return Maisons.style(0.15, 0.5, v, r.randf())
		"o": return Maisons.style(r.randf_range(0.28, 0.42), 0.0, v, r.randf())
	return Maisons.style(r.randf_range(0.0, 0.14), 0.0, v, r.randf())

## Maisons au format de Maisons.placer.
static func liste() -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = 2512
	var out := []
	for h: Array in HAMEAUX:
		var q := _a(h[0], h[1])
		var n := Vector2(-q[1].y, q[1].x) * float(h[2])       # du chemin vers la maison
		var e: Vector3 = Maisons.EMPRISES[h[4]]
		var pignon: bool = absf(h[5]) > 45
		var p: Vector2 = q[0] + n * (float(CHEMINS[h[0]][0]) + float(h[3]) + (e.x if pignon else e.y) * 0.5)
		out.append({"nom": h[4], "pos": p, "rot": atan2(n.x, n.y) + deg_to_rad(h[5]), "style": _style(h[6], r)})
	for h: Array in ECARTS:
		out.append({"nom": h[2], "pos": Vector2(h[0], h[1]), "rot": deg_to_rad(h[3]), "style": _style(h[4], r)})
	return out


## Herbes folles au pied des murs, sans massif fleuri.
static func _herbes(l: Array) -> Node3D:
	var j := Maisons.jardin(l, Bretagne.height, 9, 1.0, false)
	j.name = "Herbes"
	return j


## Mur de soutènement et plate-forme là où un chemin coupe une pente (le relief n'est pas terrassé).
static func _soutenement(nom: String) -> Node3D:
	var l := ligne(nom)
	var dl: float = CHEMINS[nom][0] + 0.35
	var h := PackedFloat32Array()
	var dev := PackedFloat32Array()
	for i in l.size():
		var t := (l[mini(i + 1, l.size() - 1)] - l[maxi(i - 1, 0)]).normalized()
		var n := Vector2(-t.y, t.x) * dl
		var a: float = Bretagne.height(l[i].x + n.x, l[i].y + n.y)
		var b: float = Bretagne.height(l[i].x - n.x, l[i].y - n.y)
		h.append(maxf(maxf(a, b), Bretagne.height(l[i].x, l[i].y)))
		dev.append(absf(a - b))
	# profil en long adouci, jamais sous le sol
	var y := h.duplicate()
	for k in 8:
		var y2 := y.duplicate()
		for i in range(1, l.size() - 1):
			y2[i] = maxf((y[i - 1] + 2.0 * y[i] + y[i + 1]) * 0.25, h[i])
		y = y2
	# tronçons raides, prolongés de 8 m et soudés s'ils sont à moins de 50 m
	var i0 := -1
	var i1 := -1
	for i in l.size():
		if dev[i] > 0.85:
			if i0 >= 0 and i - i1 > 25:
				push_warning("Hameaux : deux tronçons raides sur le chemin " + nom)
			i0 = i if i0 < 0 else i0
			i1 = i
	if i0 < 0:
		return null
	i0 = maxi(i0 - 4, 0)
	i1 = mini(i1 + 4, l.size() - 1)
	for k in 5:      # bouts en pente douce jusqu'au sol, sans marche
		for i: int in [i0 + k, i1 - k]:
			y[i] = lerpf(Bretagne.height(l[i].x, l[i].y) - 0.08, y[i], k / 5.0)
	var b := Maisons.Bati.new()      # murs
	var sol := Maisons.Bati.new()    # dessus : matériau du relief, le masque y dessine le chemin
	var o := Vector3.INF
	var cum := 0.0
	for i in range(i0, i1):
		if o == Vector3.INF:
			o = Vector3(l[i].x, y[i], l[i].y)
		var t0 := (l[mini(i + 1, l.size() - 1)] - l[maxi(i - 1, 0)]).normalized()
		var t1 := (l[mini(i + 2, l.size() - 1)] - l[i]).normalized()
		var n0 := Vector3(-t0.y, 0, t0.x) * dl
		var n1 := Vector3(-t1.y, 0, t1.x) * dl
		var P := Vector3(l[i].x, y[i] + 0.06, l[i].y) - o
		var Q := Vector3(l[i + 1].x, y[i + 1] + 0.06, l[i + 1].y) - o
		var d := P.distance_to(Q)
		var bas := Vector3.DOWN * 4.5
		sol.quad(P + n0, Q + n1, Q - n1, P - n0, Maisons.LIBRE)
		var uv := [Vector2(cum, -4.5), Vector2(cum + d, -4.5), Vector2(cum + d, 0), Vector2(cum, 0)]
		b.quad(P + n0 + bas, Q + n1 + bas, Q + n1, P + n0, Maisons.SEC, Color.GRAY, 1.0, 0.3, uv)
		b.quad(Q - n1 + bas, P - n0 + bas, P - n0, Q - n1, Maisons.SEC, Color.GRAY, 1.0, 0.3, [uv[1], uv[0], uv[3], uv[2]])
		cum += d
	var r := Node3D.new()
	r.name = "Soutenement_" + nom
	r.position = o
	var mi := Maisons._multi(b.maillage(Maisons.materiau()), [[Transform3D.IDENTITY, Maisons.style(0.12, 0.0, "bois", 0.4)]])
	mi.visibility_range_end = Maisons.LOD_LOIN
	r.add_child(mi)
	var ms := MeshInstance3D.new()
	ms.mesh = sol.maillage(load(Bretagne.DIR + "bretagne_terrain.tres"))
	r.add_child(ms)
	return r


## Végétation cuite à l'emprise des maisons et des chemins : instances mises à l'échelle nulle.
static func _degager(scene: Node3D, l: Array) -> void:
	for g: Array in [["Pins", 2.0], ["Feuillus", 2.5], ["Masses", 6.0], ["Ajoncs", 2.5]]:
		var parent := scene.get_node_or_null(g[0])
		if parent == null:
			continue
		for c in parent.get_children():
			if not (c is MultiMeshInstance3D):
				continue
			var m := c as MultiMeshInstance3D
			for i in m.multimesh.instance_count:
				var t := m.multimesh.get_instance_transform(i)
				var p := m.transform * t.origin
				if not _pres(Vector2(p.x, p.z), l, g[1]):
					continue
				m.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), t.origin))

static func _pres(p: Vector2, l: Array, marge: float) -> bool:
	var dedans := false
	for z: Rect2 in VUES + ZONES:
		dedans = dedans or z.has_point(p)
	if not dedans:
		return false
	for e: Dictionary in l:
		var d: Vector3 = Maisons.EMPRISES[e.nom]
		var q := (p - (e.pos as Vector2)).rotated(float(e.rot))
		if absf(q.x) < d.x * 0.5 + marge and absf(q.y) < d.y * 0.5 + marge:
			return true
	for nom: String in CHEMINS:
		for q: Vector2 in ligne(nom):
			if q.distance_squared_to(p) < pow(float(CHEMINS[nom][0]) + marge * 0.6, 2.0):
				return true
	return false


## Chênes et fourrés repris des maillages de la map (mêmes distances de rendu, mêmes réglages de décor).
static func _planter(scene: Node3D, l: Array) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for g: Array in [["Feuillus", "Chenes", 3, 0.5, 0.85, 3.5], ["Ajoncs", "Ronces", 4, 0.6, 1.15, 1.6]]:
		var parent := scene.get_node_or_null(g[0])
		if parent == null:
			continue
		# un modèle par variante et par niveau de détail : préfixe_x_z_variante_Ln
		var modeles := {}
		for c in parent.get_children():
			var s := String(c.name).split("_")
			if c is MultiMeshInstance3D and s[0] == g[1] and s.size() == 5:
				if not modeles.has(s[3]):
					modeles[s[3]] = {}
				if not modeles[s[3]].has(s[4]):
					modeles[s[3]][s[4]] = c
		if modeles.is_empty():
			continue
		var cles := modeles.keys()
		for bq in BOSQUETS.size():
			var b: Array = BOSQUETS[bq]
			var lots := {}
			for i in int(b[g[2]]):
				var p := Vector2.ZERO
				var ok := false
				for essai in 12:
					p = Vector2(b[0], b[1]) + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * float(b[2])
					if Bretagne.height(p.x, p.y) > 2.8 and not _pres(p, l, g[5]):
						ok = true
						break
				if not ok:
					continue
				var k: String = cles[r.randi() % cles.size()]
				if not lots.has(k):
					lots[k] = []
				lots[k].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(g[3], g[4])), Vector3(p.x, Bretagne.height(p.x, p.y) - 0.15, p.y)))
			for k: String in lots:
				var centre := Vector3.ZERO
				for t: Transform3D in lots[k]:
					centre += t.origin / lots[k].size()
				for niv: String in modeles[k]:
					var src: MultiMeshInstance3D = modeles[k][niv]
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = src.multimesh.mesh
					mm.instance_count = lots[k].size()
					for i in lots[k].size():
						var t: Transform3D = lots[k][i]
						t.origin -= centre
						mm.set_instance_transform(i, t)
					var mi := src.duplicate(0) as MultiMeshInstance3D
					mi.multimesh = mm
					mi.position = centre
					mi.name = "Hameau%d_%s_%s_%s" % [bq, g[1], k, niv]
					parent.add_child(mi)


## Masque des chemins lu par terrain_bretagne : r = 1 sur l'axe, 0 à deux demi-largeurs ; g = sol foulé des cours.
static func _masque() -> void:
	var w := 0
	var h := 0
	for v: Rect2 in VUES:
		w = maxi(w, int(v.size.x / PAS))
		h += int(v.size.y / PAS)
	var px := PackedByteArray()
	px.resize(w * h * 2)
	var l := liste()
	var y0 := 0
	var mat: ShaderMaterial = load(Bretagne.DIR + "bretagne_terrain.tres")
	for k in VUES.size():
		var v: Rect2 = VUES[k]
		var vw := int(v.size.x / PAS)
		var vh := int(v.size.y / PAS)
		for nom: String in CHEMINS:
			var pts := ligne(nom)
			var por := float(CHEMINS[nom][0]) * 2.0
			for i in pts.size() - 1:
				var a := (pts[i] - v.position) / PAS
				var b := (pts[i + 1] - v.position) / PAS
				var m := por / PAS
				for y in range(maxi(int(minf(a.y, b.y) - m), 1), mini(int(maxf(a.y, b.y) + m) + 1, vh - 1)):
					for x in range(maxi(int(minf(a.x, b.x) - m), 1), mini(int(maxf(a.x, b.x) + m) + 1, vw - 1)):
						var p := Vector2(x + 0.5, y + 0.5)
						var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) / m
						if d < 1.0:
							var o := ((y0 + y) * w + x) * 2
							px[o] = maxi(px[o], int((1.0 - d) * 255.0))
		for e: Dictionary in l:
			var c: Vector2 = ((e.pos as Vector2) - v.position) / PAS
			var ray: float = (Maisons.EMPRISES[e.nom].x * 0.5 + 5.0) / PAS
			for y in range(maxi(int(c.y - ray), 1), mini(int(c.y + ray), vh - 1)):
				for x in range(maxi(int(c.x - ray), 1), mini(int(c.x + ray), vw - 1)):
					var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / ray
					if d < 1.0:
						var o := ((y0 + y) * w + x) * 2 + 1
						px[o] = maxi(px[o], int((1.0 - d) * 255.0))
		mat.set_shader_parameter("chem_vue%d" % k, Vector4(v.position.x, v.position.y, v.size.x, v.size.y))
		mat.set_shader_parameter("chem_uv%d" % k, Vector4(0.0, float(y0) / h, float(vw) / w, float(vh) / h))
		y0 += vh
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RG8, px)
	img.generate_mipmaps()
	mat.set_shader_parameter("chem_tex", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("chem_on", true)
