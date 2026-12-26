extends RefCounted
## Villages de la Bretagne (remi 25 déc. : trop de maisons, alignées sur le quai, trop blanches, fleurs au pied).
## Puis (même jour) : « pas que des vieilles maisons clichés, plus port breton, bâtiments moins beaux, année 50 » :
## le hameau du port devient un vrai port de travail (batiments_port.gd), les autres gardent plus de granit.
## Trois hameaux au bourg, trois sur l'île du Port, deux écarts sur la côte : longères de granit gris le long de
## chemins qui longent l'eau puis montent dans les terres. Remplace au chargement les nœuds cuits RETIRER de
## lieux.scn. Tout se cale sur Bretagne.height : seules les constantes ci-dessous sont à la main (mètres monde).

const Bretagne := preload("res://scripts/world/bretagne.gd")
const Maisons := preload("res://scripts/world/bretagne/maisons.gd")

const RETIRER := ["Bourg", "Village", "Hameau1", "Hameau4"]
## Zones dont les obstacles « Maison » cuits sont remplacés (mêmes maisons que RETIRER).
const ZONES := [Rect2(-706.3, 691.5, 660.0, 280.0), Rect2(1378.1, 355.0, 230.0, 170.0), Rect2(283.0, 952.1, 90.0, 70.0), Rect2(1701.75, 798.8, 140.0, 70.0)]

## Chemins : demi-largeur (m) et ligne lissée.
const CHEMINS := {
	# bourg : la route du port longe le quai et l'anse, trois ruelles montent dans les terres
	"port": [2.3, [Vector2(-530.3, 729.5), Vector2(-522.3, 756.5), Vector2(-521.3, 867.5), Vector2(-510.3, 888.5), Vector2(-451.3, 903.5), Vector2(-386.3, 914.5), Vector2(-316.3, 914.5), Vector2(-242.3, 913.5), Vector2(-202.3, 897.5), Vector2(-162.3, 877.5), Vector2(-136.3, 847.5), Vector2(-106.3, 837.5), Vector2(-66.3, 843.5)]],
	"arriere": [1.5, [Vector2(-521.3, 843.5), Vector2(-543.3, 831.5), Vector2(-550.3, 801.5), Vector2(-546.3, 767.5), Vector2(-523.3, 751.5)]],
	"haute": [1.7, [Vector2(-466.3, 901.5), Vector2(-458.3, 929.5), Vector2(-424.3, 943.5), Vector2(-376.3, 949.5), Vector2(-331.3, 946.5), Vector2(-298.3, 935.5), Vector2(-284.3, 914.5)]],
	"montee": [1.7, [Vector2(-392.3, 913.5), Vector2(-386.3, 931.5), Vector2(-382.3, 949.5), Vector2(-376.3, 975.5), Vector2(-384.3, 1003.5), Vector2(-374.3, 1041.5), Vector2(-382.3, 1081.5), Vector2(-366.3, 1125.5)]],
	"bois": [1.6, [Vector2(-153.3, 871.5), Vector2(-149.3, 893.5), Vector2(-154.3, 919.5), Vector2(-149.3, 943.5), Vector2(-136.3, 963.5), Vector2(-142.3, 1001.5), Vector2(-160.3, 1041.5)]],
	"bois_bas": [1.4, [Vector2(-152.3, 903.5), Vector2(-136.3, 895.5), Vector2(-124.3, 877.5), Vector2(-124.3, 841.5)]],
	# île : quai, puis montée à flanc de coteau jusqu'au plateau
	"quai": [2.0, [Vector2(1406.1, 384.0), Vector2(1486.1, 384.0), Vector2(1510.1, 393.0), Vector2(1552.1, 412.0), Vector2(1571.1, 427.0), Vector2(1573.1, 455.0), Vector2(1575.1, 487.0), Vector2(1586.1, 490.0), Vector2(1595.1, 480.0), Vector2(1602.1, 463.0), Vector2(1606.1, 441.0), Vector2(1607.1, 417.0), Vector2(1613.1, 398.0), Vector2(1616.1, 383.0), Vector2(1608.1, 368.0), Vector2(1590.1, 361.0), Vector2(1568.1, 357.0), Vector2(1550.1, 345.0), Vector2(1544.1, 325.0)]],
	"plateau": [1.5, [Vector2(1588.1, 361.0), Vector2(1584.1, 345.0), Vector2(1590.1, 329.0)]],
}
## Hameaux : [chemin, distance depuis son départ (m), côté (1 droite, -1 gauche), recul, maison, angle (deg), murs]
## murs : g granit gris, o granit plus chaud, b badigeon passé (rares) ; crépis : c crème, e ciment, r rose passé.
const HAMEAUX := [
	# bourg, hameau de la digue
	["port", 38, 1, 2.0, "pecheur", 0, "g"], ["port", 52, 1, 3.4, "pavillon", 0, "e"], ["port", 73, 1, 3.0, "longere", -2, "g"], ["port", 92, 1, 2.2, "bourg_etroite", 0, "g"], ["port", 104, 1, 3.0, "garages", 0, "c"],
	["arriere", 42, -1, 2.5, "penty", 5, "g"], ["arriere", 64, -1, 3.5, "hangar", 0, "e"], ["arriere", 34, 1, 3.0, "abri", 4, "g"],
	# bourg, le port : criée et café sur le quai, conserverie derrière, logements d'après-guerre
	["port", 234, 1, 1.4, "criee", 0, "e"], ["port", 258, 1, 1.8, "cafe", 0, "c"], ["port", 268, 1, 2.0, "pecheur", 0, "g"],
	["port", 303, 1, 3.0, "immeuble", 0, "c"], ["port", 316, 1, 2.0, "bourg_etroite", 0, "g"], ["port", 326, 1, 3.6, "pavillon", 0, "r"], ["port", 348, 1, 4.5, "hangar", 0, "e"],
	["port", 365, 1, 3.5, "fatras", 6, "e"],
	["haute", 58, 1, 3.5, "conserverie", 0, "e"], ["haute", 80, 1, 3.0, "transfo", 0, "c"], ["haute", 84, -1, 3.0, "garages", 0, "e"], ["haute", 69, -1, 2.5, "fatras", -5, "e"],
	["haute", 122, 1, 4.0, "pavillon", 0, "c"], ["haute", 138, 1, 4.0, "pavillon", 3, "e"], ["haute", 128, -1, 3.0, "pecheur", 5, "o"],
	["montee", 53, 1, 3.0, "penty", 4, "g"], ["montee", 70, -1, 4.0, "pavillon", -4, "r"],
	# bourg, hameau du bois
	["bois", 14, 1, 3.0, "pecheur", 0, "g"], ["bois", 31, 1, 3.5, "penty", 6, "g"], ["bois", 50, 1, 3.0, "longere", -5, "g"], ["bois", 50, -1, 3.5, "corps_en_l", 4, "o"], ["bois", 72, -1, 4.0, "grange", 90, "g"], ["bois_bas", 28, -1, 3.5, "pavillon", 0, "e"], ["bois_bas", 47, -1, 3.0, "pecheur", 4, "g"],
	# île, hameau du quai
	["quai", 22, -1, 1.6, "pecheur", 0, "g"], ["quai", 33, -1, 1.8, "penty", 0, "g"], ["quai", 50, -1, 1.6, "cafe", 0, "c"], ["quai", 61, -1, 1.5, "bourg_etroite", 0, "g"], ["quai", 74, -1, 1.8, "pavillon", 0, "e"],
	# île, hameau de la cale
	["quai", 191, -1, 1.8, "pecheur", 0, "g"], ["quai", 209, -1, 2.0, "longere", 0, "o"], ["quai", 226, -1, 2.0, "garages", 0, "e"], ["quai", 236, -1, 2.0, "fatras", 4, "e"],
	# île, hameau du haut
	["quai", 384, 1, 3.0, "penty", 5, "g"], ["quai", 404, -1, 3.0, "longere", -4, "g"], ["quai", 424, -1, 3.5, "pavillon", 4, "c"], ["quai", 420, 1, 3.5, "grange", 90, "g"], ["plateau", 24, 1, 3.0, "corps_en_l", -6, "o"], ["plateau", 30, -1, 3.0, "pecheur", 3, "b"],
]
## Écarts sans chemin : [x, z, maison, cap de la façade (deg, 0 = vers le nord), murs]
const ECARTS := [
	[339.0, 1004.1, "longere", 27, "g"], [318.0, 1012.1, "pecheur", 14, "g"], [356.0, 998.1, "abri", 32, "g"],
	[1721.75, 842.8, "penty", -9, "g"], [1741.75, 851.8, "longere", -20, "g"], [1762.75, 854.8, "pecheur", -4, "b"], [1744.75, 870.8, "grange", 62, "g"],
	[-350.3, 1027.5, "chateau_eau", 40, "e"],
]
## Arbres et fourrés plantés : [x, z, rayon, chênes, fourrés]
const BOSQUETS := [
	[-562.3, 815.5, 16, 2, 6], [-558.3, 753.5, 14, 1, 6], [-532.3, 857.5, 12, 1, 3],
	[-416.3, 971.5, 24, 5, 9], [-344.3, 969.5, 22, 5, 8], [-311.3, 955.5, 16, 2, 6], [-408.3, 929.5, 12, 2, 4], [-351.3, 929.5, 12, 2, 4], [-451.3, 956.5, 16, 3, 5], [-386.3, 1026.5, 16, 3, 6],
	[-172.3, 931.5, 16, 3, 7], [-126.3, 931.5, 16, 4, 7], [-138.3, 981.5, 18, 3, 6],
	[1433.1, 363.0, 14, 0, 7], [1473.1, 365.0, 14, 0, 7], [1591.1, 455.0, 9, 0, 5], [1576.1, 335.0, 18, 3, 7], [1606.1, 353.0, 14, 2, 5], [1560.1, 370.0, 10, 1, 4],
	[333.0, 1021.1, 16, 3, 5], [1755.75, 872.8, 18, 3, 6],
]
## Murets de pierre sèche, courts, le long des enclos.
const MURETS := [
	[Vector2(-370.3, 957.5), Vector2(-367.3, 979.5), Vector2(-344.3, 981.5)],
	[Vector2(-558.3, 841.5), Vector2(-562.3, 825.5), Vector2(-559.3, 811.5)], [Vector2(-159.3, 931.5), Vector2(-162.3, 949.5), Vector2(-152.3, 965.5)],
	[Vector2(1576.1, 365.0), Vector2(1560.1, 362.0), Vector2(1548.1, 353.0)],
]
const PUITS := [Vector2(-143.3, 922.5), Vector2(1578.1, 354.0)]

const PAS := 0.5                        # m par pixel du masque des chemins
const VUES := [Rect2(-586.3, 701.5, 540.0, 430.0), Rect2(1388.1, 315.0, 240.0, 190.0)]   # zones couvertes par le masque

## Lignes électriques : poteaux de béton tous les 30 m environ. [chemin, départ, fin (m), décalage]
const LIGNES := [["port", 20.0, 122.0, -3.6], ["port", 205.0, 385.0, -3.7], ["montee", 45.0, 190.0, -3.4], ["quai", 15.0, 245.0, -3.0]]
## Enseignes peintes : maison -> [texte, position locale, taille (m), couleur]
const ENSEIGNES := {"criee": ["CRIÉE", Vector3(0, 6.02, -4.34), 1.0, Color(0.66, 0.62, 0.50, 0.9)],
	"cafe": ["CAFÉ DU PORT", Vector3(-0.6, 2.91, -4.12), 0.5, Color(0.62, 0.58, 0.46, 0.9)]}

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
	racine.add_child(_enseignes(l))
	racine.add_child(_cables())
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
	var crepis := {"e": [0.0, 0.14], "c": [0.36, 0.55], "r": [0.78, 0.95]}
	if crepis.has(murs):
		v = ["blanc", "vert", "gris_vert", "bleu_clair", "rouge"][r.randi() % 5]
		return Maisons.style(r.randf_range(crepis[murs][0], crepis[murs][1]), 0.0, v, r.randf())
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
	for q: Array in _poteaux():
		out.append({"nom": "poteau", "pos": q[0], "rot": q[1], "style": Maisons.style(0.0, 0.0, "bois", r.randf())})
	for h: Array in ECARTS:
		out.append({"nom": h[2], "pos": Vector2(h[0], h[1]), "rot": deg_to_rad(h[3]), "style": _style(h[4], r)})
	return out


## Poteaux : [position, cap (traverse en travers de la ligne), numéro de ligne].
static func _poteaux() -> Array:
	var out := []
	for k in LIGNES.size():
		var g: Array = LIGNES[k]
		var n := maxi(roundi((float(g[2]) - float(g[1])) / 30.0), 1)
		for i in n + 1:
			var q := _a(g[0], lerpf(g[1], g[2], float(i) / n))
			var t: Vector2 = q[1]
			out.append([q[0] + Vector2(-t.y, t.x) * float(g[3]), atan2(t.x, t.y), k])
	return out

## Trois fils tendus d'un poteau à l'autre, un peu détendus.
static func _cables() -> Node3D:
	var b := Maisons.Bati.new()
	var p := _poteaux()
	var o := Vector3(p[0][0].x, 0, p[0][0].y)
	for i in p.size() - 1:
		if p[i][2] != p[i + 1][2]:
			continue
		var bout := []
		for q: Array in [p[i], p[i + 1]]:
			var y := Maisons._assise({"nom": "poteau", "pos": q[0], "rot": q[1]}, Bretagne.height) + 8.1
			bout.append(Transform3D(Basis(Vector3.UP, q[1]), Vector3(q[0].x, y, q[0].y) - o))
		for u: float in [-0.75, 0.0, 0.75]:
			var a: Vector3 = bout[0] * Vector3(u, 0, 0)
			var c: Vector3 = bout[1] * Vector3(u, 0, 0)
			for j in 6:
				var t0 := j / 6.0
				var t1 := (j + 1) / 6.0
				var P := a.lerp(c, t0) - Vector3(0, 2.8 * t0 * (1.0 - t0), 0)
				var Q := a.lerp(c, t1) - Vector3(0, 2.8 * t1 * (1.0 - t1), 0)
				var h := Vector3(0, 0.014, 0)
				b.quad(P - h, Q - h, Q + h, P + h, Maisons.LIBRE, Color(0.03, 0.03, 0.03))
				b.quad(Q - h, P - h, P + h, Q + h, Maisons.LIBRE, Color(0.03, 0.03, 0.03))
	var mi := Maisons._multi(b.maillage(Maisons.materiau()), [[Transform3D(Basis.IDENTITY, o), Maisons.style()]])
	mi.name = "Fils"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _enseignes(l: Array) -> Node3D:
	var r := Node3D.new()
	r.name = "Enseignes"
	for e: Dictionary in l:
		if not ENSEIGNES.has(e.nom):
			continue
		var d: Array = ENSEIGNES[e.nom]
		var t := Label3D.new()
		t.text = d[0]
		t.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
		t.font_size = 96
		t.outline_size = 0
		t.pixel_size = float(d[2]) / 70.0
		t.modulate = d[3]
		t.shaded = true
		t.double_sided = false
		t.visibility_range_end = 400.0
		var p: Vector2 = e.pos
		t.transform = Transform3D(Basis(Vector3.UP, e.rot), Vector3(p.x, Maisons._assise(e, Bretagne.height), p.y)) * Transform3D(Basis(Vector3.UP, PI), d[1])
		r.add_child(t)
	return r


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
