extends RefCounted
## Kit de maisons bretonnes : 13 variantes en code (granit, ardoise, chaux), murets, hortensias, puits.
## API (voir README) : build(), maison(), placer(), muret(), jardin(), gardien(), bourg(), village(), obstacles().
## Mètres, Y haut, façade vers -Z, origine au centre de la maison au niveau du sol.

const FOOTPRINT := Vector2(150, 95)  # emprise de build() (présentoir) ; par maison : EMPRISES
const FOUNDATION := 1.5
const LOD_PRES := 170.0
const LOD_LOIN := 2600.0
const CELLULE := 160.0

const VARIANTES := ["longere", "penty", "pecheur", "bourg", "bourg_etroite", "blanche", "corps_en_l",
	"armateur", "gardien_enduit", "gardien_pierre", "grange", "manoir", "abri"]
## longueur (x), profondeur (z), hauteur du faîtage : pour le placement et la collision
const EMPRISES := {
	"longere": Vector3(17.0, 6.4, 6.9), "penty": Vector3(12.6, 5.8, 6.0), "pecheur": Vector3(7.8, 6.2, 7.1),
	"bourg": Vector3(10.0, 7.2, 10.0), "bourg_etroite": Vector3(6.4, 7.4, 10.4), "blanche": Vector3(11.5, 6.8, 7.3),
	"corps_en_l": Vector3(13.0, 11.4, 7.4), "armateur": Vector3(13.5, 8.6, 11.8), "gardien_enduit": Vector3(11.0, 6.6, 7.3),
	"gardien_pierre": Vector3(12.0, 6.2, 6.8), "grange": Vector3(9.0, 6.6, 7.0), "manoir": Vector3(15.0, 9.4, 12.6),
	"abri": Vector3(4.4, 3.4, 3.9),
	# batiments_port.gd
	"criee": Vector3(34.0, 14.0, 6.6), "conserverie": Vector3(26.0, 17.0, 8.0), "hangar": Vector3(18.0, 12.0, 7.4),
	"immeuble": Vector3(18.0, 9.0, 13.0), "pavillon": Vector3(9.4, 7.8, 8.4), "cafe": Vector3(11.0, 8.0, 9.4),
	"garages": Vector3(9.6, 5.6, 2.9), "transfo": Vector3(2.6, 2.6, 7.4), "chateau_eau": Vector3(11.0, 11.0, 24.0),
	"poteau": Vector3(0.4, 0.4, 8.6), "fatras": Vector3(5.6, 2.8, 1.7)}
## couleurs de volets (indice)
const VOLETS := {"bleu": 0, "bleu_clair": 1, "bleu_gris": 2, "vert": 3, "rouge": 4, "blanc": 5, "gris_vert": 6, "ardoise": 7, "sauge": 8, "bois": 9}

const MUR := 0
const SEC := 1
const TAILLE := 2
const ARDOISE := 3
const PEINT := 4
const BLANC := 5
const VITRE := 6
const CUITE := 7
const ZINC := 8
const LIBRE := 9
const ENDUIT := 10
const TEX := "res://assets/textures/bretagne/maisons/"

static var _cache := {}


## ---------------------------------------------------------------- maillage
class Bati:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var xf := Transform3D.IDENTITY
	var r := RandomNumberGenerator.new()
	var loin := false
	var remap := {}      # matière demandée -> matière posée (bâtiments d'après-guerre)

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, mat: int, col := Color(0.5, 0.5, 0.5), ao := 1.0, coul := 0.0, uv := []) -> void:
		# sens trigonométrique vu de l'extérieur ; un triangle si c == d
		var nn := (b - a).cross(cc - a)
		if nn.length_squared() < 1e-12:
			nn = (cc - a).cross(d - a)
			if nn.length_squared() < 1e-12:
				return
		nn = nn.normalized()
		var t := Vector3.RIGHT if absf(nn.y) > 0.98 else Vector3.UP.cross(nn).normalized()
		var bb := nn.cross(t)
		var i0 := v.size()
		var kc := Color(col.r, col.g, col.b, int(remap.get(mat, mat)) / 15.0)
		var wn := (xf.basis * nn).normalized()
		var pts := [a, b, cc, d]
		for i in 4:
			v.append(xf * (pts[i] as Vector3))
			n.append(wn)
			c.append(kc)
			u.append(uv[i] if uv.size() == 4 else Vector2((pts[i] as Vector3).dot(t), (pts[i] as Vector3).dot(bb)))
			u2.append(Vector2(ao, coul))
		idx.append_array([i0, i0 + 2, i0 + 1])
		if not cc.is_equal_approx(d):
			idx.append_array([i0, i0 + 3, i0 + 2])

	## boîte ; faces : lettres parmi "nsewtb" (n = -z, s = +z, e = +x, w = -x)
	func boite(p0: Vector3, p1: Vector3, mat: int, col := Color(0.5, 0.5, 0.5), faces := "nsewt", ao := 1.0) -> void:
		var x0 := p0.x; var y0 := p0.y; var z0 := p0.z
		var x1 := p1.x; var y1 := p1.y; var z1 := p1.z
		for f in faces:
			match f:
				"s": quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), mat, col, ao)
				"n": quad(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), mat, col, ao)
				"e": quad(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), mat, col, ao)
				"w": quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), mat, col, ao)
				"t": quad(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), mat, col, ao)
				"b": quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), mat, col, ao * 0.6)

	## pierre de taille : boîte aux arêtes abattues (face avant +z), teinte propre
	func bloc(p0: Vector3, p1: Vector3, cotes := "ewt", ch := 0.014) -> void:
		var g := Color(r.randf(), 0, 0)
		if loin:
			boite(p0, p1, TAILLE, Color(0.5, 0, 0), "s")
			return
		var a := Vector3(p0.x + ch, p0.y + ch, p1.z); var b := Vector3(p1.x - ch, p0.y + ch, p1.z)
		var cc := Vector3(p1.x - ch, p1.y - ch, p1.z); var d := Vector3(p0.x + ch, p1.y - ch, p1.z)
		quad(a, b, cc, d, TAILLE, g)
		var z := p0.z
		var e := Vector3(p0.x, p0.y, z); var f := Vector3(p1.x, p0.y, z); var h := Vector3(p1.x, p1.y, z); var i := Vector3(p0.x, p1.y, z)
		if "e" in cotes: quad(b, f, h, cc, TAILLE, g)
		if "w" in cotes: quad(e, a, d, i, TAILLE, g)
		if "t" in cotes: quad(d, cc, h, i, TAILLE, g)
		if "b" in cotes: quad(e, f, b, a, TAILLE, g, 0.6)

	func avec(t: Transform3D, f: Callable) -> void:
		var s := xf
		xf = xf * t
		f.call()
		xf = s

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = u
		a[Mesh.ARRAY_TEX_UV2] = u2
		a[Mesh.ARRAY_INDEX] = idx
		return a

	func maillage(m: Material) -> ArrayMesh:
		var me := ArrayMesh.new()
		me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays())
		me.surface_set_material(0, m)
		return me


## repère de mur : x le long du mur (gauche à droite vu du dehors), y haut, +z vers le dehors
static func _mur(origine: Vector3, dehors: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP.cross(dehors), Vector3.UP, dehors), origine)


## mur plein ou percé. trous : [u0, u1, y0, y1]. bornes(y) -> [gauche, droite] pour les pignons.
static func _paroi(b: Bati, y0: float, ys: Array, bornes: Callable, trous: Array, mat := MUR, haut := 99.0) -> void:
	var yy := [y0]
	yy.append_array(ys)
	for t in trous:
		yy.append(t[2]); yy.append(t[3])
	yy.sort()
	var y_fin: float = ys.max()
	for i in yy.size() - 1:
		var a: float = yy[i]
		var c: float = yy[i + 1]
		if c - a < 0.001 or c > y_fin + 0.001:
			continue
		var ba: Array = bornes.call(a)
		var bc: Array = bornes.call(c)
		var cols := []
		for t in trous:
			if t[2] < c - 0.001 and t[3] > a + 0.001:
				cols.append([t[0], t[1]])
		cols.sort_custom(func(p, q): return p[0] < q[0])
		var ga: float = ba[0]; var gc: float = bc[0]
		cols.append([ba[1], ba[1], bc[1]])
		for k in cols:
			var da: float = k[0]
			var dc: float = k[2] if k.size() > 2 else k[0]
			var ao := 0.72 if c > haut - 0.05 and a > haut - 0.6 else 1.0
			b.quad(Vector3(ga, a, 0), Vector3(da, a, 0), Vector3(dc, c, 0), Vector3(gc, c, 0), mat, Color(0.5, 0.5, 0.5), ao, 0.35)
			ga = k[1]; gc = k[1]


## fenêtre ou porte dans un repère de mur. o : {u, y, w, h, type, volets, entour, id}
static func _baie(b: Bati, o: Dictionary) -> void:
	var u: float = o.u; var y: float = o.y; var w: float = o.w; var h: float = o.h
	var u0 := u - w / 2; var u1 := u + w / 2; var y1 := y + h
	var porte: bool = o.get("type", "f") in ["porte", "arc", "grange"]
	var arc: bool = o.get("type", "f") == "arc"
	var entour: String = o.get("entour", "granit")
	var id := Color(b.r.randf(), 0.5, 0.5)
	if b.loin:
		var e := 0.13
		var me := TAILLE if entour == "granit" else ENDUIT
		b.quad(Vector3(u0 - e, y - 0.1, 0.03), Vector3(u1 + e, y - 0.1, 0.03), Vector3(u1 + e, y1 + 0.2, 0.03), Vector3(u0 - e, y1 + 0.2, 0.03), me)
		b.quad(Vector3(u0, y, 0.05), Vector3(u1, y, 0.05), Vector3(u1, y1, 0.05), Vector3(u0, y1, 0.05), PEINT if porte else VITRE, Color(id.r, 1, 0) if not porte else Color(0.8, 0, 0), 0.7, 0, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)] if not porte else [])
		if o.get("volets", false):
			for s in [[u0 - w / 2 - 0.02, u0 - 0.02], [u1 + 0.02, u1 + w / 2 + 0.02]]:
				b.quad(Vector3(s[0], y, 0.07), Vector3(s[1], y, 0.07), Vector3(s[1], y1, 0.07), Vector3(s[0], y1, 0.07), PEINT, Color(1, 0, 0))
		return
	var p := -0.20  # retrait de la menuiserie
	var m := TAILLE if entour == "granit" else ENDUIT
	var g := Color(0.45, 0, 0)
	var ys := y1 - w / 2 if arc else y1  # naissance de l'arc
	# tableaux (ébrasements)
	b.quad(Vector3(u0, y, 0), Vector3(u0, y, p), Vector3(u0, ys, p), Vector3(u0, ys, 0), m, g, 0.62)
	b.quad(Vector3(u1, y, p), Vector3(u1, y, 0), Vector3(u1, ys, 0), Vector3(u1, ys, p), m, g, 0.62)
	b.quad(Vector3(u0, y, 0), Vector3(u1, y, 0), Vector3(u1, y, p), Vector3(u0, y, p), m, g, 0.75)
	if arc:
		var N := 8
		var R := w / 2
		var c0 := Vector3(u, ys, 0)
		for i in N:
			var a0 := PI - PI * i / N; var a1 := PI - PI * (i + 1) / N
			var d0 := Vector3(cos(a0), sin(a0), 0); var d1 := Vector3(cos(a1), sin(a1), 0)
			var i0 := c0 + d0 * R; var i1 := c0 + d1 * R
			b.quad(i0, i0 + Vector3(0, 0, p), i1 + Vector3(0, 0, p), i1, m, g, 0.5)
			# écoinçon jusqu'au rectangle percé
			var coin := Vector3(u0 if i < N / 2 else u1, y1, 0)
			b.quad(i1, coin, i0, i0, TAILLE, g)
			# claveaux en saillie, joints creux
			var e := 0.30
			var j := 0.012
			var q0 := Vector3(cos(a0 - j), sin(a0 - j), 0); var q1 := Vector3(cos(a1 + j), sin(a1 + j), 0)
			var zz := Vector3(0, 0, 0.028)
			var gg := Color(b.r.randf(), 0, 0)
			b.quad(c0 + q1 * R + zz, c0 + q1 * (R + e) + zz, c0 + q0 * (R + e) + zz, c0 + q0 * R + zz, TAILLE, gg)
			b.quad(c0 + q1 * (R + e) + zz, c0 + q1 * (R + e + 0.012), c0 + q0 * (R + e + 0.012), c0 + q0 * (R + e) + zz, TAILLE, gg)
	else:
		b.quad(Vector3(u0, y1, p), Vector3(u1, y1, p), Vector3(u1, y1, 0), Vector3(u0, y1, 0), m, g, 0.45)
	# encadrement : jambages en harpe, linteau, appui
	var S := 0.026
	if entour == "granit":
		var nb := maxi(3, roundi((ys - y) / 0.33))
		var hh := (ys - y) / nb
		for i in nb:
			var lg := (0.30 if i % 2 == 0 else 0.17) + b.r.randf_range(-0.02, 0.03)
			var ld := (0.30 if i % 2 == 0 else 0.17) + b.r.randf_range(-0.02, 0.03)
			b.bloc(Vector3(u0 - lg, y + i * hh + 0.006, 0), Vector3(u0, y + (i + 1) * hh - 0.006, S), "ew")
			b.bloc(Vector3(u1, y + i * hh + 0.006, 0), Vector3(u1 + ld, y + (i + 1) * hh - 0.006, S), "ew")
		if not arc:
			b.bloc(Vector3(u0 - 0.24, y1, 0), Vector3(u1 + 0.24, y1 + b.r.randf_range(0.26, 0.32), S + 0.008), "ewtb", 0.02)
	elif entour == "bande":
		for q in [[u0 - 0.15, u0, y, y1 + 0.15], [u1, u1 + 0.15, y, y1 + 0.15], [u0, u1, y1, y1 + 0.15]]:
			b.boite(Vector3(q[0], q[2], 0), Vector3(q[1], q[3], 0.02), PEINT if o.get("bande_couleur", false) else ENDUIT, Color(1, 0, 0), "sewt")
	if not porte:
		b.bloc(Vector3(u0 - 0.12, y - 0.15, 0), Vector3(u1 + 0.12, y, 0.075), "ewtb", 0.02)
		# menuiserie : dormant, deux vantaux, petits bois
		var f := 0.055
		var q0 := p; var q1 := p + 0.045
		b.boite(Vector3(u0, y, q0), Vector3(u0 + f, y1, q1), BLANC, id, "se", 0.8)
		b.boite(Vector3(u1 - f, y, q0), Vector3(u1, y1, q1), BLANC, id, "sw", 0.8)
		b.boite(Vector3(u0 + f, y, q0), Vector3(u1 - f, y + f * 1.3, q1), BLANC, id, "st", 0.8)
		b.boite(Vector3(u0 + f, y1 - f, q0), Vector3(u1 - f, y1, q1), BLANC, id, "sb", 0.7)
		if w > 0.6:
			b.boite(Vector3(u - 0.045, y + f, q0), Vector3(u + 0.045, y1 - f, q1 + 0.012), BLANC, id, "sew", 0.85)
		var nr := 2 if h < 1.25 else 3
		if w > 0.6:
			for i in range(1, nr):
				var yb := y + h * i / nr
				b.boite(Vector3(u0 + f, yb - 0.014, q0), Vector3(u1 - f, yb + 0.014, q0 + 0.025), BLANC, id, "st", 0.85)
		b.quad(Vector3(u0, y, p + 0.006), Vector3(u1, y, p + 0.006), Vector3(u1, y1, p + 0.006), Vector3(u0, y1, p + 0.006), VITRE, id, 0.8, 0, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		if o.get("volets", false):
			var lw := w / 2
			for s in [-1.0, 1.0]:
				var ang := deg_to_rad(b.r.randf_range(3, 10))
				var piv := Vector3(u0 - 0.01 if s < 0 else u1 + 0.01, y, 0.045)
				b.avec(Transform3D(Basis(Vector3.UP, ang * s), piv), func():
					var xa := -lw if s < 0 else 0.0
					var xb := 0.0 if s < 0 else lw
					b.boite(Vector3(xa, 0.01, 0), Vector3(xb, h - 0.01, 0.032), PEINT, Color(1, 0, 0), "sewt")
					for yy in [0.16, h - 0.26]:
						b.boite(Vector3(xa + 0.02, yy, 0.032), Vector3(xb - 0.02, yy + 0.1, 0.055), PEINT, Color(0.92, 0, 0), "stb")
						var x0 := -0.02 if s > 0 else -lw * 0.7
						b.boite(Vector3(x0, yy + 0.035, 0.055), Vector3(x0 + lw * 0.7, yy + 0.065, 0.061), ZINC, Color(0.03, 0.03, 0.035), "st"))
	else:
		var grange: bool = o.type == "grange"
		b.bloc(Vector3(u0 - 0.15, y - 0.17, 0), Vector3(u1 + 0.15, y, 0.34), "ewt", 0.02)
		if arc:
			# imposte vitrée cintrée puis porte
			for i in 8:
				var a0 := PI * i / 8; var a1 := PI * (i + 1) / 8
				b.quad(Vector3(u, ys, p), Vector3(u + cos(a0) * w / 2, ys + sin(a0) * w / 2, p), Vector3(u + cos(a1) * w / 2, ys + sin(a1) * w / 2, p), Vector3(u + cos(a1) * w / 2, ys + sin(a1) * w / 2, p), VITRE, id, 0.6)
			b.boite(Vector3(u0, ys - 0.05, p), Vector3(u1, ys + 0.03, p + 0.05), PEINT, Color(0.9, 0, 0), "stb", 0.8)
			b.boite(Vector3(u - 0.02, ys, p), Vector3(u + 0.02, y1, p + 0.03), PEINT, Color(0.9, 0, 0), "sew", 0.8)
		var yt := ys - (0.05 if arc else 0.0)
		b.quad(Vector3(u0, y, p), Vector3(u1, y, p), Vector3(u1, yt, p), Vector3(u0, yt, p), PEINT, Color(0.85, 0, 0), 0.75)
		for q in [[u0, u0 + 0.09, y, yt], [u1 - 0.09, u1, y, yt]]:
			b.boite(Vector3(q[0], q[2], p), Vector3(q[1], q[3], p + 0.03), PEINT, Color(1, 0, 0), "sew", 0.8)
		if grange:
			b.boite(Vector3(u - 0.012, y, p), Vector3(u + 0.012, yt, p + 0.01), LIBRE, Color(0.02, 0.02, 0.02), "s")
			for yy in [y + 0.35, yt - 0.45]:
				b.boite(Vector3(u0 + 0.04, yy, p), Vector3(u1 - 0.04, yy + 0.07, p + 0.02), ZINC, Color(0.05, 0.05, 0.055), "st")
		else:
			# haut vitré à petits bois, soubassement mouluré, poignée
			var v0 := y + 1.08; var v1 := yt - 0.16
			b.quad(Vector3(u0 + 0.2, v0, p + 0.012), Vector3(u1 - 0.2, v0, p + 0.012), Vector3(u1 - 0.2, v1, p + 0.012), Vector3(u0 + 0.2, v1, p + 0.012), VITRE, id, 0.8, 0, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
			b.boite(Vector3(u - 0.018, v0, p), Vector3(u + 0.018, v1, p + 0.035), PEINT, Color(1, 0, 0), "sew")
			b.boite(Vector3(u0 + 0.2, (v0 + v1) / 2 - 0.018, p), Vector3(u1 - 0.2, (v0 + v1) / 2 + 0.018, p + 0.035), PEINT, Color(1, 0, 0), "stb")
			b.boite(Vector3(u0 + 0.2, y + 0.2, p), Vector3(u1 - 0.2, y + 0.85, p + 0.03), PEINT, Color(1.05, 0, 0), "sewtb")
			b.boite(Vector3(u1 - 0.16, y + 0.98, p), Vector3(u1 - 0.12, y + 1.1, p + 0.07), ZINC, Color(0.35, 0.3, 0.16), "sewt")


## souche de cheminée centrée en (0, 0), base y0, sommet y1
static func _cheminee(b: Bati, x: float, z: float, y0: float, y1: float, w: float, d: float, mitres := 2) -> void:
	b.avec(Transform3D(Basis.IDENTITY, Vector3(x, 0, z)), func():
		b.boite(Vector3(-d / 2, y0, -w / 2), Vector3(d / 2, y1 - 0.28, w / 2), MUR, Color(0.5, 0.5, 0.5), "nsew")
		if b.loin:
			b.boite(Vector3(-d / 2 - 0.06, y1 - 0.28, -w / 2 - 0.06), Vector3(d / 2 + 0.06, y1, w / 2 + 0.06), TAILLE)
			return
		# solin de zinc, bandeau d'ardoise, couronnement en deux assises
		for q in [[y1 - 0.62, y1 - 0.56, 0.05], [y1 - 0.28, y1 - 0.12, 0.05], [y1 - 0.12, y1, 0.10]]:
			b.boite(Vector3(-d / 2 - q[2], q[0], -w / 2 - q[2]), Vector3(d / 2 + q[2], q[1], w / 2 + q[2]), TAILLE, Color(b.r.randf(), 0, 0), "nsewtb")
		for i in mitres:
			var zz := (i - (mitres - 1) / 2.0) * w * 0.42
			var R := 0.115
			var hp := b.r.randf_range(0.28, 0.42)
			for k in 7:
				var a0 := TAU * k / 7; var a1 := TAU * (k + 1) / 7
				var p0 := Vector3(cos(a0), 0, -sin(a0)); var p1 := Vector3(cos(a1), 0, -sin(a1))
				var o := Vector3(0, y1, zz)
				var top := Vector3.UP * hp
				b.quad(o + p0 * R * 1.15, o + p1 * R * 1.15, o + p1 * R * 0.9 + top, o + p0 * R * 0.9 + top, CUITE, Color(0.42, 0.19, 0.11))
				b.quad(o + p0 * R * 0.9 + top, o + p1 * R * 0.9 + top, o + top - Vector3.UP * 0.02, o + top - Vector3.UP * 0.02, LIBRE, Color(0.02, 0.02, 0.02)))


## profil du toit : hauteur au-dessus de l'égout à la distance t de la façade (coyau en bas)
static func _profil(t: float, D: float, p: float) -> float:
	var br := 0.75
	var tq := tan(p - deg_to_rad(11.0))
	var tt := minf(t, D - t)
	return tt * tq if tt < br else br * tq + (tt - br) * tan(p)

static func _inv(h: float, p: float) -> float:
	var br := 0.75
	var tq := tan(p - deg_to_rad(11.0))
	return h / tq if h < br * tq else br + (h - br * tq) / tan(p)


## corps de bâtiment complet. s : dictionnaire de description (voir _fiche)
static func _corps(b: Bati, s: Dictionary) -> void:
	var L: float = s.L; var D: float = s.D; var H: float = s.H
	var p := deg_to_rad(s.get("pente", 47.0))
	var bas := -FOUNDATION
	var fait := H + _profil(D / 2, D, p)
	var x0 := -L / 2; var x1 := L / 2; var z0 := -D / 2
	var ent: String = s.get("entour", "granit")
	var murs := [
		[_mur(Vector3(0, 0, -D / 2), Vector3(0, 0, -1)), s.get("av", []), L, false],
		[_mur(Vector3(0, 0, D / 2), Vector3(0, 0, 1)), s.get("ar", []), L, false],
		[_mur(Vector3(x1, 0, 0), Vector3(1, 0, 0)), s.get("pe", []), D, true],
		[_mur(Vector3(x0, 0, 0), Vector3(-1, 0, 0)), s.get("po", []), D, true]]
	for m in murs:
		var trous := []
		var baies := []
		for o in m[1]:
			var q: Dictionary = (o as Dictionary).duplicate()
			if not q.has("entour"):
				q["entour"] = ent
			baies.append(q)
			if not b.loin:
				trous.append([q.u - q.w / 2, q.u + q.w / 2, q.y, q.y + q.h])
		var W: float = m[2]
		b.avec(m[0], func():
			if m[3]:
				_paroi(b, bas, [H, H + _profil(0.75, D, p), fait], func(y):
					var k := _inv(maxf(y - H, 0.0), p)
					return [-W / 2 + k, W / 2 - k], trous)
			else:
				_paroi(b, bas, [H], func(_y): return [-W / 2, W / 2], trous, MUR, H)
			for q in baies:
				_baie(b, q)
			if s.get("bandeau", 0.0) > 0.0 and not m[3]:
				b.boite(Vector3(-W / 2, s.bandeau, 0), Vector3(W / 2, s.bandeau + 0.16, 0.05), TAILLE, Color(0.55, 0, 0), "stb")
			if s.get("corniche", false) and not m[3]:
				b.boite(Vector3(-W / 2, H - 0.24, 0), Vector3(W / 2, H - 0.1, 0.07), TAILLE, Color(0.6, 0, 0), "sewb")
				b.boite(Vector3(-W / 2, H - 0.1, 0), Vector3(W / 2, H + 0.02, 0.14), TAILLE, Color(0.45, 0, 0), "sewb"))
	# chaînes d'angle en harpe
	if s.get("chaines", true) and not b.loin:
		for m in murs:
			var W: float = m[2]
			b.avec(m[0], func():
				var y := -0.3
				var i := 0 if not m[3] else 1
				while y < H - 0.12:
					var hh := minf(b.r.randf_range(0.27, 0.36), H - y)
					var lo := (0.52 if i % 2 == 0 else 0.27) + b.r.randf_range(-0.03, 0.05)
					b.bloc(Vector3(-W / 2 - 0.024, y + 0.006, 0), Vector3(-W / 2 + lo, y + hh - 0.006, 0.024), "e")
					b.bloc(Vector3(W / 2 - lo, y + 0.006, 0), Vector3(W / 2 + 0.024, y + hh - 0.006, 0.024), "w")
					y += hh
					i += 1)
	_toit(b, s, L, D, H, p, fait)
	# cheminées dans l'axe du faîtage : [x, largeur, hauteur au-dessus du faîtage]
	for c in s.get("chem", []):
		var xc: float = c[0]
		_cheminee(b, xc, 0, fait - (0.9 if absf(xc) < L / 2 - 1.2 else 1.3), fait + c[2], c[1], 0.62, c[3] if c.size() > 3 else 2)


static func _toit(b: Bati, s: Dictionary, L: float, D: float, H: float, p: float, fait: float) -> void:
	var rampant: bool = s.get("rampants", false)  # pignons débordants à chevronnières de granit
	var ep := 0.075
	var deb := 0.24     # débord d'égout
	var dx := -0.26 if rampant else 0.07
	var fle: float = s.get("fleche", 0.05)
	var lucs: Array = s.get("luc", [])
	for cote in [-1.0, 1.0]:
		var ls := lucs.filter(func(l): return l.get("cote", -1.0) == cote)
		# découpe en x : bouts, lucarnes, flèche du faîtage
		var xs := [-L / 2 - dx, L / 2 + dx]
		var n := 1 if b.loin else 5
		for i in range(1, n):
			xs.append(lerpf(-L / 2, L / 2, float(i) / n))
		if not b.loin:
			for l in ls:
				xs.append(l.x - l.w / 2 - 0.2); xs.append(l.x + l.w / 2 + 0.2)
		xs.sort()
		for i in xs.size() - 1:
			var xa: float = xs[i]; var xb: float = xs[i + 1]
			if xb - xa < 0.01:
				continue
			var xm := (xa + xb) / 2
			var sous := false
			if not b.loin:
				for l in ls:
					if absf(xm - l.x) < l.w / 2 + 0.19:
						sous = true
			var ts := [-deb, 0.75, D / 2]
			if sous:
				ts = [0.42, 0.75, D / 2]
			var P := func(x: float, t: float) -> Vector3:
				var y := H + (_profil(t, D, p) if t > 0.0 else t * tan(p - deg_to_rad(11.0))) + ep
				var k := 1.0 - pow(2.0 * x / L, 2.0)
				y -= fle * maxf(k, 0.0) * clampf(t / (D / 2), 0, 1)
				return Vector3(x, y, cote * (D / 2 - t))
			for j in 2:
				var a: Vector3 = P.call(xa, ts[j]); var c: Vector3 = P.call(xb, ts[j])
				var d: Vector3 = P.call(xb, ts[j + 1]); var e: Vector3 = P.call(xa, ts[j + 1])
				if cote > 0: b.quad(a, c, d, e, ARDOISE)
				else: b.quad(c, a, e, d, ARDOISE)
			if not sous and not b.loin:
				# doublis, tranche de l'égout, sous-face, gouttière de zinc
				var a: Vector3 = P.call(xa, -deb); var c: Vector3 = P.call(xb, -deb)
				var dn := Vector3(0, -0.055, 0); var ou := Vector3(0, 0, cote)
				var wa := Vector3(xa, H - 0.02, cote * D / 2); var wb := Vector3(xb, H - 0.02, cote * D / 2)
				# joue de l'égout coupé par une lucarne
				for l in ls:
					for sx in [-1.0, 1.0]:
						var xl: float = l.x + sx * (l.w / 2 + 0.2)
						if absf(xl - (xa if sx > 0 else xb)) < 0.001:
							var e0: Vector3 = P.call(xl, -deb); var m0 := Vector3(xl, H - 0.02, cote * (D / 2 - 0.02)); var t0: Vector3 = P.call(xl, 0.42); var bz := Vector3(xl, H - 0.02, t0.z)
							b.quad(e0, e0 + dn, m0, t0, ARDOISE, Color.GRAY, 0.7); b.quad(t0, m0, e0 + dn, e0, ARDOISE, Color.GRAY, 0.7)
							b.quad(t0, m0, bz, bz, ARDOISE, Color.GRAY, 0.7); b.quad(bz, m0, t0, t0, ARDOISE, Color.GRAY, 0.7)
				var q := func(m0: Vector3, m1: Vector3, m2: Vector3, m3: Vector3, mat: int, col: Color, ao: float):
					if cote > 0: b.quad(m0, m1, m2, m3, mat, col, ao)
					else: b.quad(m1, m0, m3, m2, mat, col, ao)
				q.call(a + dn, c + dn, c, a, ARDOISE, Color.GRAY, 0.8)
				q.call(wa, wb, c + dn, a + dn, LIBRE, Color(0.16, 0.13, 0.10), 0.45)
				if s.get("gouttiere", true):
					var z := Color(0.36, 0.38, 0.40)
					var g0 := ou * 0.015 + Vector3(0, -0.04, 0)
					var pr := [Vector2(0.0, -0.035), Vector2(0.03, -0.085), Vector2(0.085, -0.085), Vector2(0.115, -0.02)]
					for k in 3:
						var o0: Vector3 = g0 + ou * pr[k].x + Vector3(0, pr[k].y, 0)
						var o1: Vector3 = g0 + ou * pr[k + 1].x + Vector3(0, pr[k + 1].y, 0)
						q.call(a + o1, c + o1, c + o0, a + o0, ZINC, z, 0.8) if false else q.call(a + o0, c + o0, c + o1, a + o1, ZINC, z, 0.9)
		# rives de pignon (tranche du toit)
		if not rampant and not b.loin:
			for sx in [-1.0, 1.0]:
				var x: float = sx * (L / 2 + dx)
				var ts := [-deb, 0.75, D / 2]
				for j in 2:
					var y0: float = H + (_profil(ts[j], D, p) if ts[j] > 0.0 else ts[j] * tan(p - deg_to_rad(11.0)))
					var y1 := H + _profil(ts[j + 1], D, p)
					var a := Vector3(x, y0 - 0.05, cote * (D / 2 - ts[j])); var c := Vector3(x, y1 - 0.05, cote * (D / 2 - ts[j + 1]))
					var up := Vector3(0, ep + 0.05, 0)
					if sx * cote > 0: b.quad(a, c, c + up, a + up, ARDOISE, Color.GRAY, 0.8)
					else: b.quad(c, a, a + up, c + up, ARDOISE, Color.GRAY, 0.8)
		if rampant:
			for sx in [-1.0, 1.0]:
				_rampant(b, sx, cote, L, D, H, p)
		for l in ls:
			_lucarne(b, l, cote, D, H, p, s)
		# descente d'eau pluviale
		if s.get("gouttiere", true) and not b.loin:
			var sx := -1.0 if cote < 0 else 1.0
			var xd := sx * (L / 2 - 0.42)
			var zf: float = cote * (D / 2 + 0.05)
			b.boite(Vector3(xd - 0.04, 0.0, minf(zf, zf + cote * 0.08)), Vector3(xd + 0.04, H - 0.05, maxf(zf, zf + cote * 0.08)), ZINC, Color(0.36, 0.38, 0.40), "nsew")
	# faîtage : tuiles demi-rondes scellées
	var yr := fait + ep
	if b.loin:
		return
	var lx := L + 2 * dx
	var nt := maxi(4, roundi(lx / 0.42))
	var terre: bool = s.get("faitage", "terre") == "terre"
	for i in nt:
		var xa := -lx / 2 + lx * i / nt; var xb := -lx / 2 + lx * (i + 1) / nt
		var k := fle * maxf(1.0 - pow(2.0 * (xa + xb) / 2 / L, 2.0), 0.0)
		var col := Color(0.40, 0.20, 0.13) * b.r.randf_range(0.8, 1.15) if terre else Color(0.17, 0.18, 0.2) * b.r.randf_range(0.85, 1.1)
		var pr := [Vector2(0.17, -0.15), Vector2(0.09, 0.035), Vector2(-0.09, 0.035), Vector2(-0.17, -0.15)]
		for j in 3:
			var o0: Vector2 = pr[j]; var o1: Vector2 = pr[j + 1]
			var g := 1.0; var g2 := 1.13
			var y := yr - k
			b.quad(Vector3(xa, y + o0.y * g2 + 0.012, o0.x * g2), Vector3(xb, y + o0.y * g, o0.x * g), Vector3(xb, y + o1.y * g, o1.x * g), Vector3(xa, y + o1.y * g2 + 0.012, o1.x * g2), CUITE, col)


## chevronnière de granit sur un versant de pignon, avec crossette au pied
static func _rampant(b: Bati, sx: float, cote: float, L: float, D: float, H: float, p: float) -> void:
	var xa := sx * (L / 2 + 0.05); var xb := sx * (L / 2 - 0.30)
	var ts := [-0.10, 0.75, D / 2]
	if not b.loin:
		ts = [-0.10, 0.75]
		var n := maxi(2, roundi((D / 2 - 0.75) / 0.6))
		for i in range(1, n + 1):
			ts.append(0.75 + (D / 2 - 0.75) * i / n)
	for j in ts.size() - 1:
		var y0: float = H + (_profil(ts[j], D, p) if ts[j] > 0 else ts[j] * 0.8) + 0.24
		var y1: float = H + _profil(ts[j + 1], D, p) + 0.24
		var za: float = cote * (D / 2 - ts[j]); var zb: float = cote * (D / 2 - ts[j + 1])
		var g := Color(b.r.randf(), 0, 0)
		var a := Vector3(xa, y0, za); var c := Vector3(xb, y0, za); var d := Vector3(xb, y1, zb); var e := Vector3(xa, y1, zb)
		var dn := Vector3(0, -0.30, 0)
		var f := sx * cote > 0
		if f: b.quad(c, a, e, d, TAILLE, g)
		else: b.quad(a, c, d, e, TAILLE, g)
		if f: b.quad(a, a + dn, e + dn, e, TAILLE, g) if false else b.quad(a + dn, e + dn, e, a, TAILLE, g)
		else: b.quad(e + dn, a + dn, a, e, TAILLE, g)
		if f: b.quad(d + dn, c + dn, c, d, TAILLE, g, 0.7)
		else: b.quad(c + dn, d + dn, d, c, TAILLE, g, 0.7)
	if not b.loin:
		var z := cote * (D / 2)
		b.boite(Vector3(minf(xa, xb), H - 0.30, minf(z - cote * 0.05, z + cote * 0.26)), Vector3(maxf(xa, xb), H + 0.22, maxf(z - cote * 0.05, z + cote * 0.26)), TAILLE, Color(b.r.randf(), 0, 0), "nsewtb")


## lucarne à la capucine / à fronton de granit, à l'aplomb de la façade
static func _lucarne(b: Bati, l: Dictionary, cote: float, D: float, H: float, p: float, s: Dictionary) -> void:
	var w: float = l.w + 0.44     # largeur hors tout
	var hf: float = l.get("h", 1.15)
	var yb := H - 0.02
	var ye := yb + hf + 0.38      # égout de la lucarne
	var pl := deg_to_rad(l.get("pente", 48.0))
	var yp := ye + w / 2 * tan(pl)
	var pierre: bool = l.get("pierre", true)
	var te := _inv(ye - H, p); var tp := minf(_inv(yp - H, p), D / 2)
	b.avec(_mur(Vector3(l.x, 0, cote * D / 2), Vector3(0, 0, cote)), func():
		var o := {"u": 0.0, "y": yb + 0.18, "w": l.w, "h": hf, "type": "f", "entour": "granit" if pierre else "bande"}
		var mat := MUR
		_paroi(b, yb - 0.3, [ye, yp], func(y):
			var k := maxf(y - ye, 0.0) / tan(pl)
			return [-w / 2 + k, w / 2 - k], [] if b.loin else [[-l.w / 2, l.w / 2, o.y, o.y + hf]], mat)
		_baie(b, o)
		# joues en ardoise (triangles) et petit toit
		for sx in [-1.0, 1.0]:
			var x: float = sx * w / 2
			var A := Vector3(x, H, 0.0); var B := Vector3(x, ye, 0); var C := Vector3(x, ye, -te)
			if sx > 0: b.quad(A, C, B, B, ARDOISE, Color.GRAY, 0.85)
			else: b.quad(A, B, C, C, ARDOISE, Color.GRAY, 0.85)
			var ov := 0.10
			var ex: float = sx * (w / 2 + ov); var ey := ye - ov * tan(pl) + 0.05
			var f0 := 0.04
			var a := Vector3(ex, ey, f0); var c := Vector3(ex, ey, -te + 0.1); var d := Vector3(0, yp + 0.05, -tp); var e := Vector3(0, yp + 0.05, f0)
			if sx > 0: b.quad(a, c, d, e, ARDOISE)
			else: b.quad(c, a, e, d, ARDOISE)
			if b.loin:
				continue
			# rampant du fronton
			var dn := Vector3(0, -0.17, 0)
			if pierre:
				var i0 := Vector3(ex, ey + 0.05, f0 + 0.03); var i1 := Vector3(0, yp + 0.12, f0 + 0.03)
				var bk := Vector3(0, 0, -0.26)
				var g := Color(b.r.randf(), 0, 0)
				if sx > 0: b.quad(i0 + dn + bk, i0 + dn, i1 + dn, i1 + dn + bk, TAILLE, g, 0.5)
				else: b.quad(i0 + dn, i0 + dn + bk, i1 + dn + bk, i1 + dn, TAILLE, g, 0.5)
				# crossette au pied du rampant
				b.boite(Vector3(minf(ex, sx * (w / 2 - 0.12)), ey - 0.22, -0.2), Vector3(maxf(ex, sx * (w / 2 - 0.12)) , ey + 0.07, f0 + 0.045), TAILLE, Color(b.r.randf(), 0, 0), "nsewtb")
				if sx > 0:
					b.quad(i0 + dn, i0, i1, i1 + dn, TAILLE, g)
					b.quad(i0, i0 + bk, i1 + bk, i1, TAILLE, g)
					b.quad(i0 + dn, i0 + dn + bk, i0 + bk, i0, TAILLE, g)
				else:
					b.quad(i0, i0 + dn, i1 + dn, i1, TAILLE, g)
					b.quad(i0 + bk, i0, i1, i1 + bk, TAILLE, g)
					b.quad(i0 + dn + bk, i0 + dn, i0, i0 + bk, TAILLE, g)
			else:
				if sx > 0: b.quad(a + dn, a, e, e + dn, BLANC)
				else: b.quad(a, a + dn, e + dn, e, BLANC)
		if pierre and not b.loin:
			b.boite(Vector3(-0.10, yp + 0.05, -0.12), Vector3(0.10, yp + 0.34, 0.10), TAILLE, Color(0.7, 0, 0), "nsewt"))


## appentis en repère de mur : largeur w (x), avancée d (+z), hauteur haute hi contre le mur, basse lo
static func _appentis(b: Bati, w: float, d: float, hi: float, lo: float, baies := [], entour := "granit") -> void:
	var trous := []
	if not b.loin:
		for o in baies:
			trous.append([o.u - o.w / 2, o.u + o.w / 2, o.y, o.y + o.h])
	b.avec(Transform3D(Basis.IDENTITY, Vector3(0, 0, d)), func():
		_paroi(b, -FOUNDATION, [lo], func(_y): return [-w / 2, w / 2], trous, MUR, lo)
		for o in baies:
			var q: Dictionary = (o as Dictionary).duplicate()
			q["entour"] = entour
			_baie(b, q))
	for sx in [-1.0, 1.0]:
		var x: float = sx * w / 2
		var f0 := Vector3(x, -FOUNDATION, d); var k0 := Vector3(x, -FOUNDATION, 0); var k1 := Vector3(x, hi, 0); var f1 := Vector3(x, lo, d)
		if sx > 0: b.quad(f0, k0, k1, f1, MUR)
		else: b.quad(k0, f0, f1, k1, MUR)
	var pe := (hi - lo) / d
	var e := 0.09
	var o := 0.2
	var xw := w / 2 + 0.08
	var a := Vector3(-xw, lo - o * pe + e, d + o); var c := Vector3(xw, lo - o * pe + e, d + o)
	var h1 := Vector3(xw, hi + e, 0); var h0 := Vector3(-xw, hi + e, 0)
	b.quad(a, c, h1, h0, ARDOISE)
	if b.loin:
		return
	var dn := Vector3(0, -0.1, 0)
	b.quad(a + dn, c + dn, c, a, ARDOISE, Color.GRAY, 0.8)
	b.quad(c + dn, h1 + dn, h1, c, ARDOISE, Color.GRAY, 0.8)
	b.quad(h0 + dn, a + dn, a, h0, ARDOISE, Color.GRAY, 0.8)
	b.quad(Vector3(-xw, lo - 0.05, d), Vector3(xw, lo - 0.05, d), c + dn, a + dn, LIBRE, Color(0.16, 0.13, 0.1), 0.45)
	b.boite(Vector3(-xw, hi + 0.06, 0), Vector3(xw, hi + 0.2, 0.035), ZINC, Color(0.36, 0.38, 0.4), "st")


## tour d'escalier ronde à toit conique
static func _tourelle(b: Bati, c: Vector3, R: float, H: float, ht: float) -> void:
	var N := 7 if b.loin else 18
	for i in N:
		var a0 := TAU * i / N; var a1 := TAU * (i + 1) / N
		var d0 := Vector3(cos(a0), 0, -sin(a0)); var d1 := Vector3(cos(a1), 0, -sin(a1))
		var l0 := R * a0; var l1 := R * a1
		var y0 := -FOUNDATION
		b.quad(c + d0 * R + Vector3.UP * y0, c + d1 * R + Vector3.UP * y0, c + d1 * R + Vector3.UP * H, c + d0 * R + Vector3.UP * H, MUR, Color.GRAY, 1.0, 0.4,
			[Vector2(l0, y0), Vector2(l1, y0), Vector2(l1, H), Vector2(l0, H)])
		var Re := R + 0.28
		var ye := H - 0.12
		var ym := H + 0.45; var Rm := R - 0.12
		var lp := Vector2(Re, ye).distance_to(Vector2(Rm, ym))
		var lt := lp + Vector2(Rm, ym).distance_to(Vector2(0, H + ht))
		b.quad(c + d0 * Re + Vector3.UP * ye, c + d1 * Re + Vector3.UP * ye, c + d1 * Rm + Vector3.UP * ym, c + d0 * Rm + Vector3.UP * ym, ARDOISE, Color.GRAY, 1.0, 0.0,
			[Vector2(Re * a0, 0), Vector2(Re * a1, 0), Vector2(Re * a1, lp), Vector2(Re * a0, lp)])
		var mid := H + ht * 0.55; var Rq := Rm * (1.0 - (mid - ym) / (H + ht - ym)); var lq := lerpf(lp, lt, (mid - ym) / (H + ht - ym))
		b.quad(c + d0 * Rm + Vector3.UP * ym, c + d1 * Rm + Vector3.UP * ym, c + d1 * Rq + Vector3.UP * mid, c + d0 * Rq + Vector3.UP * mid, ARDOISE, Color.GRAY, 1.0, 0.0,
			[Vector2(Rm * a0, lp), Vector2(Rm * a1, lp), Vector2(Rm * a1, lq), Vector2(Rm * a0, lq)])
		b.quad(c + d0 * Rq + Vector3.UP * mid, c + d1 * Rq + Vector3.UP * mid, c + Vector3.UP * (H + ht), c + Vector3.UP * (H + ht), ARDOISE, Color.GRAY, 1.0, 0.0,
			[Vector2(Rq * a0, lq), Vector2(Rq * a1, lq), Vector2(0, lt), Vector2(0, lt)])
		if not b.loin:
			b.quad(c + d0 * R + Vector3.UP * (H - 0.3), c + d1 * R + Vector3.UP * (H - 0.3), c + d1 * (R + 0.14) + Vector3.UP * (H - 0.18), c + d0 * (R + 0.14) + Vector3.UP * (H - 0.18), TAILLE, Color(b.r.randf(), 0, 0), 0.8)
			b.quad(c + d0 * (R + 0.14) + Vector3.UP * (H - 0.18), c + d1 * (R + 0.14) + Vector3.UP * (H - 0.18), c + d1 * (R + 0.14) + Vector3.UP * (H), c + d0 * (R + 0.14) + Vector3.UP * (H), TAILLE, Color(b.r.randf(), 0, 0), 0.8)
	b.boite(c + Vector3(-0.05, H + ht - 0.25, -0.05), c + Vector3(0.05, H + ht + 0.55, 0.05), ZINC, Color(0.3, 0.31, 0.33), "nsew")


## ---------------------------------------------------------------- fiches
static func _f(u: float, y: float, w := 0.95, h := 1.25, volets := true) -> Dictionary:
	return {"u": u, "y": y, "w": w, "h": h, "volets": volets}

static func _p(u: float, type := "porte", w := 0.98, h := 2.12) -> Dictionary:
	return {"u": u, "y": 0.08, "w": w, "h": h, "type": type}


## NB : sur la façade avant (-Z), u positif = x négatif (gauche à droite vu du dehors)
static func _dessiner(b: Bati, nom: String) -> void:
	match nom:
		"criee", "conserverie", "hangar", "immeuble", "pavillon", "cafe", "garages", "transfo", "chateau_eau", "poteau", "fatras":
			load("res://scripts/world/bretagne/batiments_port.gd").dessiner(b, nom)
		"longere":
			_corps(b, {"L": 17.0, "D": 6.4, "H": 2.75, "pente": 47.0, "fleche": 0.12,
				"av": [_f(-6.9, 0.95), _p(-4.6, "arc", 1.06, 2.3), _f(-2.3, 0.95), _f(1.3, 1.0, 0.8, 1.1), _p(3.6), _f(6.4, 0.95)],
				"ar": [_f(-5.0, 1.1, 0.75, 0.95, false), _f(0.5, 1.1, 0.75, 0.95, false), _f(5.2, 1.1, 0.75, 0.95, false)],
				"pe": [_f(0, 3.35, 0.65, 0.85, false)], "po": [],
				"luc": [{"x": 4.6, "w": 0.9}, {"x": -1.3, "w": 0.9}],
				"chem": [[8.15, 1.15, 0.85], [-8.15, 1.15, 0.85], [1.9, 0.95, 0.75]]})
		"penty":
			b.avec(Transform3D(Basis.IDENTITY, Vector3(1.4, 0, 0)), func():
				_corps(b, {"L": 9.6, "D": 5.8, "H": 2.4, "pente": 46.0, "fleche": 0.10, "chaines": false,
					"av": [_f(-2.9, 0.95, 0.85, 1.05), _p(0.0, "porte", 0.95, 2.0), _f(2.9, 0.95, 0.85, 1.05)],
					"ar": [_f(-2.2, 1.1, 0.6, 0.7, false), _f(2.2, 1.1, 0.6, 0.7, false)],
					"pe": [_f(0.0, 3.0, 0.55, 0.7, false)],
					"chem": [[4.45, 1.1, 0.8, 1], [-4.45, 1.1, 0.8, 2]]})
				b.avec(_mur(Vector3(-4.8, 0, 0.35), Vector3(-1, 0, 0)), func():
					_appentis(b, 4.4, 2.8, 2.95, 1.85, [_p(0.9, "porte", 0.85, 1.68), _f(-1.1, 0.9, 0.5, 0.6, false)])))
		"pecheur":
			_corps(b, {"L": 7.8, "D": 6.2, "H": 3.0, "pente": 48.0,
				"av": [_f(-2.35, 0.95), _p(0.0), _f(2.35, 0.95)],
				"ar": [_f(-1.8, 1.0, 0.85, 1.0, false), _p(1.5, "porte", 0.9, 2.05)],
				"pe": [_f(0.9, 1.1, 0.7, 0.9, false), _f(0, 3.75, 0.7, 0.9, false)],
				"luc": [{"x": 0.0, "w": 0.95}, {"x": 0.0, "w": 0.85, "cote": 1.0, "pierre": false}],
				"chem": [[3.55, 1.1, 0.85], [-3.55, 1.1, 0.85, 1]]})
		"bourg":
			_corps(b, {"L": 10.0, "D": 7.2, "H": 5.75, "pente": 47.0, "rampants": true, "bandeau": 2.95, "corniche": true, "gouttiere": false,
				"av": [_f(-3.4, 0.9, 1.0, 1.55), _p(0.0, "porte", 1.1, 2.4), _f(3.4, 0.9, 1.0, 1.55), _f(-3.4, 3.65, 1.0, 1.45), _f(0, 3.65, 1.0, 1.45), _f(3.4, 3.65, 1.0, 1.45)],
				"ar": [_f(-2.6, 1.0, 0.9, 1.3, false), _p(0.6, "porte", 0.95, 2.1), _f(-2.6, 3.7, 0.9, 1.2, false), _f(2.8, 3.7, 0.9, 1.2, false)],
				"pe": [_f(0.0, 6.7, 0.6, 0.8, false)],
				"luc": [{"x": 2.1, "w": 0.95, "h": 1.2}, {"x": -2.1, "w": 0.95, "h": 1.2}],
				"chem": [[4.55, 1.5, 1.0, 3], [-4.55, 1.5, 1.0, 3]]})
		"bourg_etroite":
			_corps(b, {"L": 6.4, "D": 7.4, "H": 6.0, "pente": 48.0,
				"av": [_f(-1.45, 0.55, 1.5, 1.75, false), _p(1.75, "porte", 1.0, 2.3), _f(-1.45, 3.6, 0.95, 1.4), _f(1.6, 3.6, 0.95, 1.4)],
				"ar": [_f(-1.4, 1.0, 0.9, 1.2, false), _f(1.4, 3.6, 0.9, 1.2, false)],
				"po": [_f(1.2, 3.7, 0.7, 1.0, false)],
				"luc": [{"x": 0.0, "w": 1.0, "h": 1.2}],
				"chem": [[2.85, 1.4, 0.95, 3]]})
		"blanche":
			_corps(b, {"L": 11.5, "D": 6.8, "H": 3.0, "pente": 48.0,
				"av": [_f(-4.2, 0.95, 1.0, 1.25), _f(-1.6, 0.95, 1.0, 1.25), _p(0.75), _f(3.7, 0.95, 1.0, 1.25)],
				"ar": [_f(-3.5, 0.95, 1.2, 1.2), _p(0, "porte", 1.4, 2.15), _f(3.5, 0.95, 1.0, 1.2)],
				"pe": [_f(-1.0, 0.95, 0.9, 1.2, false), _f(0, 3.7, 0.85, 1.1, false)], "po": [_f(0, 3.7, 0.85, 1.1, false)],
				"luc": [{"x": 3.7, "w": 0.95}, {"x": 0.0, "w": 0.95}, {"x": -3.7, "w": 0.95}, {"x": 2.0, "w": 0.95, "cote": 1.0, "pierre": false}, {"x": -2.0, "w": 0.95, "cote": 1.0, "pierre": false}],
				"chem": [[5.4, 1.15, 0.9], [-5.4, 1.15, 0.9]]})
		"corps_en_l":
			b.avec(Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.4)), func():
				_corps(b, {"L": 13.0, "D": 6.6, "H": 3.0, "pente": 47.0, "fleche": 0.08,
					"av": [_f(-5.0, 0.95), _p(-2.9, "arc", 1.04, 2.3), _f(-0.7, 0.95)],
					"ar": [_f(-4.4, 1.0, 0.9, 1.1, false), _f(0, 1.0, 0.9, 1.1, false), _p(3.6, "porte", 0.9, 2.05)],
					"pe": [_f(0.0, 3.6, 0.7, 0.9, false)],
					"luc": [{"x": 5.0, "w": 0.95}, {"x": 1.4, "w": 0.95}],
					"chem": [[6.15, 1.2, 0.85], [-6.15, 1.2, 0.85]]}))
			b.avec(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-3.7, 0, -1.6)), func():
				_corps(b, {"L": 8.0, "D": 5.4, "H": 2.85, "pente": 47.0, "gouttiere": false,
					"pe": [_f(0.0, 0.9, 1.05, 1.3), _f(0.0, 3.35, 0.75, 1.0, false)],
					"av": [_f(2.4, 0.95, 0.85, 1.1)], "ar": [_f(-2.2, 0.95, 0.85, 1.1, false)], "po": [],
					"chem": []}))
		"armateur":
			_corps(b, {"L": 13.5, "D": 8.6, "H": 6.3, "pente": 49.0, "bandeau": 3.2, "corniche": true, "gouttiere": false, "faitage": "zinc",
				"av": [_f(-5.0, 0.95, 1.05, 1.75), _f(-2.6, 0.95, 1.05, 1.75), _p(0.0, "arc", 1.25, 2.65), _f(2.6, 0.95, 1.05, 1.75), _f(5.0, 0.95, 1.05, 1.75),
					_f(-5.0, 3.95, 1.05, 1.6), _f(-2.6, 3.95, 1.05, 1.6), _f(0, 3.95, 1.05, 1.6), _f(2.6, 3.95, 1.05, 1.6), _f(5.0, 3.95, 1.05, 1.6)],
				"ar": [_f(-4.4, 0.95, 1.0, 1.5, false), _p(0, "porte", 1.1, 2.3), _f(4.4, 0.95, 1.0, 1.5, false), _f(-4.4, 3.95, 1.0, 1.5, false), _f(4.4, 3.95, 1.0, 1.5, false)],
				"luc": [{"x": 2.6, "w": 1.0, "h": 1.25}, {"x": 0.0, "w": 1.0, "h": 1.25}, {"x": -2.6, "w": 1.0, "h": 1.25}],
				"chem": [[6.3, 1.9, 1.5, 4], [-6.3, 1.9, 1.5, 4]]})
		"gardien_enduit":
			# maison des phares : enduit blanc, chaînes de granit, symétrie, pignons à chevronnières
			_corps(b, {"L": 11.0, "D": 6.6, "H": 3.3, "pente": 44.0, "rampants": true, "corniche": true, "gouttiere": false, "faitage": "zinc",
				"av": [_f(-3.9, 0.95, 1.0, 1.45), _f(-1.75, 0.95, 1.0, 1.45), _p(0.0, "porte", 1.05, 2.35), _f(1.75, 0.95, 1.0, 1.45), _f(3.9, 0.95, 1.0, 1.45)],
				"ar": [_f(-3.6, 1.0, 0.9, 1.2, false), _p(0, "porte", 0.95, 2.1), _f(3.6, 1.0, 0.9, 1.2, false)],
				"pe": [_f(0, 3.8, 0.8, 1.0, false)], "po": [_f(0, 3.8, 0.8, 1.0, false)],
				"chem": [[5.1, 1.35, 0.95, 3], [-5.1, 1.35, 0.95, 3]]})
		"gardien_pierre":
			b.avec(Transform3D(Basis.IDENTITY, Vector3(-1.3, 0, 0)), func():
				_corps(b, {"L": 9.4, "D": 6.2, "H": 3.0, "pente": 44.0, "rampants": true,
					"av": [_f(-3.0, 1.0, 0.95, 1.3), _p(-1.0, "porte", 1.0, 2.2), _p(1.0, "porte", 1.0, 2.2), _f(3.0, 1.0, 0.95, 1.3)],
					"ar": [_f(-2.4, 1.05, 0.8, 1.05, false), _f(2.4, 1.05, 0.8, 1.05, false)],
					"po": [_f(0, 3.5, 0.7, 0.9, false)],
					"chem": [[4.3, 1.2, 0.9], [-4.3, 1.2, 0.9], [0.0, 1.1, 0.8]]})
				b.avec(_mur(Vector3(4.7, 0, 0.3), Vector3(1, 0, 0)), func():
					_appentis(b, 4.6, 2.6, 3.0, 2.1, [_p(-1.0, "porte", 0.9, 1.85), _f(1.1, 1.1, 0.5, 0.6, false)])))
		"grange":
			_corps(b, {"L": 9.0, "D": 6.6, "H": 3.1, "pente": 46.0, "fleche": 0.16, "gouttiere": false,
				"av": [{"u": -1.2, "y": 0.05, "w": 2.7, "h": 2.6, "type": "grange"}, _p(2.7, "porte", 0.95, 2.0)],
				"ar": [_f(0.0, 1.6, 0.5, 0.5, false)],
				"pe": [{"u": 0.0, "y": 3.3, "w": 0.95, "h": 1.3, "type": "grange"}],
				"chem": []})
		"manoir":
			b.avec(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.8)), func():
				_corps(b, {"L": 15.0, "D": 7.8, "H": 6.4, "pente": 53.0, "rampants": true, "corniche": true, "gouttiere": false, "fleche": 0.08,
					"av": [_f(-5.9, 1.0, 1.05, 1.6, false), _f(-3.4, 1.0, 1.05, 1.6, false), _f(-5.9, 3.95, 1.05, 1.5, false), _f(-3.4, 3.95, 1.05, 1.5, false), _p(-0.9, "arc", 1.3, 2.6), _f(-0.9, 3.95, 1.05, 1.5, false), _f(5.6, 1.0, 1.05, 1.6, false), _f(5.6, 3.95, 1.05, 1.5, false)],
					"ar": [_f(-4.6, 1.0, 1.0, 1.4, false), _p(-1.0, "arc", 1.1, 2.3), _f(3.4, 1.0, 1.0, 1.4, false), _f(-4.6, 4.0, 1.0, 1.3, false), _f(3.4, 4.0, 1.0, 1.3, false)],
					"pe": [_f(-1.8, 3.95, 0.8, 1.2, false)],
					"luc": [{"x": 4.6, "w": 1.05, "h": 1.35, "pente": 58.0}, {"x": 1.0, "w": 1.05, "h": 1.35, "pente": 58.0}, {"x": -5.6, "w": 1.05, "h": 1.35, "pente": 58.0}],
					"chem": [[7.0, 1.7, 1.4, 0], [-7.0, 1.7, 1.4, 0]]}))
			_tourelle(b, Vector3(-2.5, 0, -3.2), 1.55, 8.3, 4.2)
			b.avec(_mur(Vector3(-2.5, 0, -4.76), Vector3(0, 0, -1)), func():
				if not b.loin:
					for y in [2.2, 4.6, 6.9]:
						b.bloc(Vector3(-0.32, y - 0.12, -0.12), Vector3(0.32, y + 0.95, 0.03), "ewtb", 0.02)
						b.boite(Vector3(-0.14, y, 0), Vector3(0.14, y + 0.72, 0.034), VITRE, Color(0.1, 0, 0), "s", 0.7))
		"abri":
			_corps(b, {"L": 4.4, "D": 3.4, "H": 2.05, "pente": 40.0, "rampants": true, "gouttiere": false, "faitage": "ardoise",
				"av": [_p(0.0, "porte", 0.85, 1.75)], "pe": [_f(0.0, 1.0, 0.4, 0.5, false)], "po": [_f(0.0, 1.0, 0.4, 0.5, false)],
				"chem": [[1.85, 0.75, 0.55, 1]]})


## ---------------------------------------------------------------- matériaux et maillages (en cache)
static func materiau() -> ShaderMaterial:
	if not _cache.has("mat"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/maison_bretonne.gdshader")
		for k in [["moellon", "moellon"], ["sec", "pierre_seche"], ["ardoise", "ardoise"]]:
			m.set_shader_parameter(k[0] + "_a", load(TEX + k[1] + "_a.png"))
			m.set_shader_parameter(k[0] + "_n", load(TEX + k[1] + "_n.png"))
		_cache["mat"] = m
	return _cache["mat"]

static func materiau_jardin() -> ShaderMaterial:
	if not _cache.has("matj"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/maison_jardin.gdshader")
		m.set_shader_parameter("atlas", load(TEX + "jardin_a.png"))
		_cache["matj"] = m
	return _cache["matj"]

## maillage d'une variante ; loin = true : version lointaine
static func maillage(nom: String, loin := false) -> ArrayMesh:
	var k := nom + ("_loin" if loin else "")
	if not _cache.has(k):
		var b := Bati.new()
		b.r.seed = hash(nom)
		b.loin = loin
		_dessiner(b, nom)
		_cache[k] = b.maillage(materiau())
	return _cache[k]

## réglages d'instance : granit 0 gris / 0,5 rose / 1 ocre ; chaux 0 pierre / 0,5 badigeon / 1 enduit
static func style(granit := 0.3, chaux := 0.0, volets := "bleu", graine := 0.0) -> Color:
	return Color(granit, chaux, VOLETS[volets] / 10.0, graine)


## ---------------------------------------------------------------- placement
## liste : [{nom, pos: Vector3 ou Vector2, rot: radians, style: Color, ech (facultatif)}]
## sol : Callable (x, z) -> y en repère local de l'ensemble ; vide = plat.
static func placer(liste: Array, sol := Callable()) -> Node3D:
	var racine := Node3D.new()
	racine.name = "Maisons"
	var lots := {}
	for e in liste:
		var p := _pos(e.pos, sol)
		if sol.is_valid() and EMPRISES.has(e.nom):
			p.y = _assise(e, sol)
		var ech: float = e.get("ech", 1.0)
		var t := Transform3D(Basis(Vector3.UP, e.get("rot", 0.0)).scaled(Vector3.ONE * ech), p)
		var cell := Vector2i(floori(p.x / CELLULE), floori(p.z / CELLULE))
		var k := [e.nom, cell]
		if not lots.has(k):
			lots[k] = []
		lots[k].append([t, e.get("style", style())])
	for k in lots:
		for loin in [false, true]:
			var mi := _multi(maillage(k[0], loin), lots[k])
			mi.name = "%s_%d_%d%s" % [k[0], k[1].x, k[1].y, "_loin" if loin else ""]
			if loin:
				mi.visibility_range_begin = LOD_PRES
				mi.visibility_range_end = LOD_LOIN
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.visibility_range_end = LOD_PRES
			racine.add_child(mi)
	return racine

static func _multi(m: Mesh, l: Array) -> MultiMeshInstance3D:
	# recentré sur le lot : visibility_range se mesure depuis l'origine du nœud
	var c := Vector3.ZERO
	for q in l:
		c += (q[0] as Transform3D).origin / l.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = l.size()
	for i in l.size():
		var t: Transform3D = l[i][0]
		t.origin -= c
		mm.set_instance_transform(i, t)
		mm.set_instance_custom_data(i, l[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = c
	return mi

static func _pos(p: Variant, sol: Callable) -> Vector3:
	var v: Vector3 = p if p is Vector3 else Vector3(p.x, 0, p.y)
	if sol.is_valid():
		v.y = sol.call(v.x, v.z)
	return v

## assise : assez haut pour que le sol n'entre pas par les portes, sans dépasser les fondations
static func _assise(e: Dictionary, sol: Callable) -> float:
	var d: Vector3 = EMPRISES[e.nom]
	var c := _pos(e.pos, Callable())
	var bs := Basis(Vector3.UP, e.get("rot", 0.0))
	var mn := 1e9; var mx := -1e9
	for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2.ZERO, Vector2(0, -1)]:
		var w := c + bs * Vector3(q.x * d.x / 2, 0, q.y * d.y / 2)
		var y: float = sol.call(w.x, w.z)
		mn = minf(mn, y); mx = maxf(mx, y)
	return minf(mx - 0.05, mn + FOUNDATION - 0.15)


## muret de pierre sèche le long d'une ligne brisée (Vector2 x, z), chaperon de pierres posées
static func muret(points: Array, sol := Callable(), h := 0.95, granit := 0.3, graine := 1) -> Node3D:
	var b := Bati.new()
	b.r.seed = graine * 7919 + 3
	var lo := Bati.new()
	lo.loin = true
	var e := 0.24
	var o3 := _pos(points[0], sol)
	for i in points.size() - 1:
		var a: Vector2 = points[i]; var c: Vector2 = points[i + 1]
		var n := maxi(1, roundi(a.distance_to(c) / 1.5))
		var dir := (c - a).normalized()
		if i > 0: a -= dir * e
		if i < points.size() - 2: c += dir * e
		var nr := Vector2(-dir.y, dir.x)
		var cum := 0.0
		for j in n:
			var p := a.lerp(c, float(j) / n); var q := a.lerp(c, float(j + 1) / n)
			var yp := _pos(p, sol).y - o3.y; var yq := _pos(q, sol).y - o3.y
			var P := Vector3(p.x - o3.x, yp, p.y - o3.z); var Q := Vector3(q.x - o3.x, yq, q.y - o3.z)
			var N3 := Vector3(nr.x, 0, nr.y)
			var ha := h + 0.05 * sin(j * 2.3 + i); var hb := h + 0.05 * sin((j + 1) * 2.3 + i)
			var l := P.distance_to(Q)
			for bb in ([b, lo] if j % 4 == 0 or true else [b]):
				for s in [1.0, -1.0]:
					var A: Vector3 = P + N3 * e * s; var B: Vector3 = Q + N3 * e * s
					var tA: Vector3 = P + N3 * e * 0.82 * s + Vector3.UP * ha; var tB: Vector3 = Q + N3 * e * 0.82 * s + Vector3.UP * hb
					var dn := Vector3.DOWN * 1.0
					var uv := [Vector2(cum, -1), Vector2(cum + l, -1), Vector2(cum + l, hb), Vector2(cum, ha)]
					if s > 0: bb.quad(A + dn, B + dn, tB, tA, SEC, Color.GRAY, 1.0, 0.3, uv)
					else: bb.quad(B + dn, A + dn, tA, tB, SEC, Color.GRAY, 1.0, 0.3, [uv[1], uv[0], uv[3], uv[2]])
				bb.quad(P + N3 * e * 0.82 + Vector3.UP * ha, Q + N3 * e * 0.82 + Vector3.UP * hb, Q - N3 * e * 0.82 + Vector3.UP * hb, P - N3 * e * 0.82 + Vector3.UP * ha, SEC)
				for sg: float in [-1.0, 1.0]:
					if j != (0 if sg < 0 else n - 1):
						continue
					var E := P if sg < 0 else Q
					var A := E + N3 * e * sg; var B := E - N3 * e * sg
					bb.quad(A + Vector3.DOWN, B + Vector3.DOWN, B + Vector3.UP * h, A + Vector3.UP * h, SEC)
			# chaperon : pierres irrégulières
			var x := 0.0
			while x < l - 0.12:
				var w := minf(b.r.randf_range(0.26, 0.55), l - x)
				var t0 := P.lerp(Q, x / l); var hh := lerpf(ha, hb, x / l)
				var bas := Basis(Vector3(dir.x, (Q.y - P.y) / l, dir.y).normalized(), Vector3.UP, N3).rotated(Vector3.UP, b.r.randf_range(-0.07, 0.07)).rotated(N3, b.r.randf_range(-0.05, 0.05))
				b.xf = Transform3D(bas, t0 + Vector3.UP * (hh - 0.03))
				_caillou(b, Vector3(0.008, 0, -e - 0.03), Vector3(w - 0.008, b.r.randf_range(0.10, 0.155), e + 0.03))
				b.xf = Transform3D.IDENTITY
				x += w
			cum += l
	var r := Node3D.new()
	r.name = "Muret"
	r.position = o3
	for q in [[b, false], [lo, true]]:
		var mi := _multi((q[0] as Bati).maillage(materiau()), [[Transform3D.IDENTITY, Color(granit, 0, 0, fmod(graine * 0.137, 1.0))]])
		if q[1]:
			mi.visibility_range_begin = 90.0
			mi.visibility_range_end = 700.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.visibility_range_end = 90.0
		r.add_child(mi)
	return r

## pierre au dessus bombé et coins irréguliers
static func _caillou(b: Bati, p0: Vector3, p1: Vector3) -> void:
	var g := Color(b.r.randf() * 0.7, 0, 0)
	var j := func(m: float) -> float: return b.r.randf_range(0.0, m)
	var a := Vector3(p0.x, p0.y, p1.z - j.call(0.05)); var c := Vector3(p1.x, p0.y, p1.z - j.call(0.05))
	var d := Vector3(p1.x, p0.y, p0.z + j.call(0.05)); var e := Vector3(p0.x, p0.y, p0.z + j.call(0.05))
	var i := 0.035
	var A := Vector3(a.x + i, p1.y - j.call(0.05), a.z - i); var C := Vector3(c.x - i, p1.y - j.call(0.05), c.z - i)
	var D := Vector3(d.x - i, p1.y - j.call(0.05), d.z + i); var E := Vector3(e.x + i, p1.y - j.call(0.05), e.z + i)
	b.quad(a, c, C, A, TAILLE, g, 0.9); b.quad(d, e, E, D, TAILLE, g, 0.9)
	b.quad(c, d, D, C, TAILLE, g, 0.8); b.quad(e, a, A, E, TAILLE, g, 0.8)
	b.quad(A, C, D, E, TAILLE, g)


## ---------------------------------------------------------------- jardin
## kind 0..2 massifs d'hortensias, 3 touffe d'herbe
static func _plante(kind: int, loin := false) -> ArrayMesh:
	var k := "plante%d%s" % [kind, "l" if loin else ""]
	if _cache.has(k):
		return _cache[k]
	var r := RandomNumberGenerator.new()
	r.seed = 50 + kind
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var u := PackedVector2Array(); var u2 := PackedVector2Array(); var ix := PackedInt32Array()
	var carte := func(p: Vector3, nn: Vector3, s: float, tuile: Vector2, col: Color, rot: float, nl: Vector3):
		var t := nn.cross(Vector3.UP if absf(nn.y) < 0.9 else Vector3.RIGHT).normalized().rotated(nn, rot)
		var bt := nn.cross(t)
		var i0 := v.size()
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(p if col.g > 0.5 else p + (t * q.x + bt * q.y) * s)
			u2.append(Vector2(s, 0))
			n.append(nl)
			c.append(col)
			u.append((tuile + Vector2(q.x * 0.49 + 0.5, 0.5 - q.y * 0.49)) * 0.5)
		ix.append_array([i0, i0 + 2, i0 + 1, i0, i0 + 3, i0 + 2])
	if kind == 3:
		for i in 3:
			var a := PI * i / 3 + 0.3
			var nn := Vector3(cos(a), 0, sin(a))
			var t := Vector3(-nn.z, 0, nn.x)
			var i0 := v.size()
			for q in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
				v.append(t * q.x * 0.32 + Vector3.UP * (q.y * 0.5 - 0.03))
				n.append((Vector3.UP + nn * 0.3).normalized())
				c.append(Color(0.65 + 0.4 * q.y, 0, 0.5))
				u2.append(Vector2.ZERO)
				u.append(Vector2(q.x * 0.49 + 0.5, 1.99 - q.y * 0.97) * 0.5)
			ix.append_array([i0, i0 + 2, i0 + 1, i0, i0 + 3, i0 + 2])
	else:
		var R: Vector3 = [Vector3(0.95, 1.0, 0.8), Vector3(1.25, 1.2, 0.85), Vector3(0.75, 0.85, 0.7)][kind]
		var nf: int = [44, 56, 34][kind]
		var nb: int = [62, 84, 42][kind]
		if loin:
			nf = 8; nb = 14
		for i in nf:
			var y := (i + 0.5) / nf
			var a := i * 2.39996
			var d := Vector3(cos(a) * sqrt(1 - y * y), y, sin(a) * sqrt(1 - y * y))
			var ec := r.randf_range(0.66, 0.92)
			carte.call(d * R * ec, (d + Vector3(r.randf_range(-0.5, 0.5), 0.35, r.randf_range(-0.5, 0.5))).normalized(), r.randf_range(0.26, 0.36) * (1.9 if loin else 1.0), Vector2(0 if i % 2 else 1, 0 if i % 2 else 1), Color(lerpf(0.35, 1.0, ec * ec * (0.45 + 0.55 * y)), 0, r.randf()), r.randf() * TAU, d)
		for i in nb:
			var y := 0.12 + 0.88 * (i + 0.5) / nb
			var a := i * 2.39996 + 1.0
			var d := Vector3(cos(a) * sqrt(1 - y * y), y, sin(a) * sqrt(1 - y * y))
			var s := r.randf_range(0.075, 0.135) * (1.8 if loin else 1.0)
			var p := d * R * r.randf_range(0.86, 1.03)
			carte.call(p, (d + Vector3(0, 0.25, 0)).normalized(), s, Vector2(1, 0), Color(r.randf_range(0.8, 1.0), 1, r.randf()), r.randf() * TAU, d)
	var ar := []
	ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX] = v; ar[Mesh.ARRAY_NORMAL] = n; ar[Mesh.ARRAY_COLOR] = c; ar[Mesh.ARRAY_TEX_UV] = u; ar[Mesh.ARRAY_TEX_UV2] = u2; ar[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	m.surface_set_material(0, materiau_jardin())
	_cache[k] = m
	return m

## massifs et herbes au pied des maisons d'une liste (même format que placer)
## fleurs = false : herbes seules, sans hortensias
static func jardin(liste: Array, sol := Callable(), graine := 1, densite := 1.0, fleurs := true) -> Node3D:
	var r := RandomNumberGenerator.new()
	r.seed = graine * 131 + 7
	var lots := {}
	for e in liste:
		if not EMPRISES.has(e.nom) or e.nom == "grange":
			continue
		var d: Vector3 = EMPRISES[e.nom]
		var bs := Basis(Vector3.UP, e.get("rot", 0.0))
		var c := _pos(e.pos, Callable())
		var fz := -d.y / 2
		var cell := Vector2i(floori(c.x / CELLULE), floori(c.z / CELLULE))
		var teinte := r.randf()
		for x in (_massifs(e.nom) if fleurs else []):
			if r.randf() > 0.8 * densite:
				continue
			var w := c + bs * Vector3(x, 0, fz - 0.62)
			var k := [r.randi() % 3, cell]
			if not lots.has(k): lots[k] = []
			lots[k].append([Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.55, 0.85)), _pos(w, sol)), Color(clampf(teinte + r.randf_range(-0.2, 0.2), 0, 1), 1.0 if r.randf() < 0.12 else 0.0, 0, r.randf())])
		var nh := 0 if e.nom in ["corps_en_l", "manoir", "penty"] else int((d.x + d.y) * 2.2 * densite)
		for i in nh:
			var t := r.randf() * 2 * (d.x + d.y)
			var q := Vector3.ZERO
			if t < d.x: q = Vector3(t - d.x / 2, 0, -d.y / 2 - 0.12)
			elif t < 2 * d.x: q = Vector3(t - 1.5 * d.x, 0, d.y / 2 + 0.12)
			elif t < 2 * d.x + d.y: q = Vector3(d.x / 2 + 0.12, 0, t - 2 * d.x - d.y / 2)
			else: q = Vector3(-d.x / 2 - 0.12, 0, t - 2 * d.x - 1.5 * d.y)
			if q.z < -d.y / 2 and _devant_porte(e.nom, q.x):
				continue
			var k := [3, cell]
			if not lots.has(k): lots[k] = []
			lots[k].append([Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.45, 1.05)), _pos(c + bs * q, sol)), Color(0, 0, 0, r.randf())])
	var racine := Node3D.new()
	racine.name = "Jardins"
	for k in lots:
		var mi := _multi(_plante(k[0]), lots[k])
		mi.visibility_range_end = 60.0 if k[0] == 3 else 110.0
		if k[0] == 3:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		racine.add_child(mi)
		if k[0] < 3:
			var ml := _multi(_plante(k[0], true), lots[k])
			ml.visibility_range_begin = 110.0
			ml.visibility_range_end = 450.0
			ml.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			racine.add_child(ml)
	return racine

## x des portes de façade : ni herbe ni massif devant
static func _devant_porte(nom: String, x: float) -> bool:
	var p := {"longere": [4.6, -3.6], "blanche": [-0.75], "bourg_etroite": [-1.75], "gardien_pierre": [-0.3, -2.3]}
	for u in p.get(nom, [0.0]):
		if absf(x - u) < 0.85:
			return true
	return false

## x libres devant la façade (entre les portes et les fenêtres basses)
static func _massifs(nom: String) -> Array:
	match nom:
		"longere": return [8.0, 5.9, 3.5, 0.6, -2.4, -5.0, -7.9]
		"penty": return [5.6, 3.1, -0.3, -2.7]
		"pecheur": return [3.3, 1.2, -1.2, -3.3]
		"bourg": return [4.6, 1.7, -1.7, -4.6]
		"blanche": return [5.3, 2.9, 0.75, -2.2, -5.2]
		"armateur": return [6.2, 3.8, -3.8, -6.2]
		"gardien_enduit": return [5.0, 2.8, -2.8, -5.0]
		"gardien_pierre": return [3.1, 1.2, -3.7]
	return []


## puits de granit à margelle et potence
static func puits(granit := 0.3) -> Node3D:
	if not _cache.has("puits"):
		var b := Bati.new()
		b.r.seed = 77
		var N := 12
		for i in N:
			var a0 := TAU * i / N; var a1 := TAU * (i + 1) / N
			var d0 := Vector3(cos(a0), 0, -sin(a0)); var d1 := Vector3(cos(a1), 0, -sin(a1))
			var U := Vector3.UP
			b.quad(d0 * 0.72 - U, d1 * 0.72 - U, d1 * 0.7 + U * 0.78, d0 * 0.7 + U * 0.78, SEC, Color.GRAY, 1.0, 0.3, [Vector2(a0, -1), Vector2(a1, -1), Vector2(a1, 0.8), Vector2(a0, 0.8)])
			var g := Color(b.r.randf(), 0, 0)
			b.quad(d0 * 0.8 + U * 0.78, d1 * 0.8 + U * 0.78, d1 * 0.78 + U * 0.94, d0 * 0.78 + U * 0.94, TAILLE, g)
			b.quad(d0 * 0.78 + U * 0.94, d1 * 0.78 + U * 0.94, d1 * 0.45 + U * 0.94, d0 * 0.45 + U * 0.94, TAILLE, g)
			b.quad(d1 * 0.45, d0 * 0.45, d0 * 0.45 + U * 0.94, d1 * 0.45 + U * 0.94, TAILLE, g, 0.3)
			b.quad(d0 * 0.45 + U * 0.1, d1 * 0.45 + U * 0.1, U * 0.1, U * 0.1, LIBRE, Color(0.01, 0.01, 0.01))
		for s in [-1.0, 1.0]:
			b.boite(Vector3(s * 0.62 - 0.11, 0.9, -0.12), Vector3(s * 0.62 + 0.11, 2.05, 0.12), TAILLE, Color(b.r.randf(), 0, 0), "nsew")
		b.boite(Vector3(-0.86, 2.05, -0.15), Vector3(0.86, 2.3, 0.15), TAILLE, Color(0.6, 0, 0), "nsewtb")
		b.boite(Vector3(-0.5, 1.6, -0.05), Vector3(0.5, 1.7, 0.05), LIBRE, Color(0.2, 0.14, 0.09), "nstb")
		_cache["puits"] = b.maillage(materiau())
	var mi := _multi(_cache["puits"], [[Transform3D.IDENTITY, Color(granit, 0, 0, 0.4)]])
	mi.visibility_range_end = 260.0
	mi.name = "Puits"
	return mi


## ---------------------------------------------------------------- ensembles prêts à poser
## maison isolée avec jardin, façade vers -Z
static func maison(nom: String, st := Color(0.3, 0, 0, 0), avec_jardin := true, graine := 1) -> Node3D:
	var l := [{"nom": nom, "pos": Vector2.ZERO, "style": st}]
	var r := placer(l)
	r.name = nom
	if avec_jardin:
		r.add_child(jardin(l, Callable(), graine))
	return r

## enclos du gardien de chaque phare : "p2" abri sur la roche, "p3" granit, "p4" blanc à volets rouges,
## "p5" blanc à volets verts. "p1" (tourelle en pleine eau) n'a pas de maison : renvoie un nœud vide.
static func gardien(phare: String, sol := Callable()) -> Node3D:
	var l := []
	var murs := []
	var g := 0.3
	match phare:
		"p2":
			g = 0.75
			l = [{"nom": "abri", "pos": Vector2.ZERO, "style": style(g, 0.0, "rouge", 0.2)}]
		"p3":
			g = 0.15
			l = [{"nom": "gardien_pierre", "pos": Vector2.ZERO, "style": style(g, 0.0, "gris_vert", 0.31)},
				{"nom": "abri", "pos": Vector2(9.5, 7.0), "rot": -PI / 2, "style": style(g, 0.0, "gris_vert", 0.7)}]
			murs = [[Vector2(-2.2, -8), Vector2(-12, -8), Vector2(-12, 9.5), Vector2(12.5, 9.5), Vector2(12.5, -8), Vector2(0.4, -8)]]
		"p4":
			g = 0.5
			l = [{"nom": "gardien_enduit", "pos": Vector2.ZERO, "style": style(g, 1.0, "rouge", 0.52)},
				{"nom": "grange", "pos": Vector2(12.5, 4.0), "rot": PI / 2, "style": style(g, 0.5, "rouge", 0.15)}]
			murs = [[Vector2(-1.4, -8.5), Vector2(-9.5, -8.5), Vector2(-9.5, 9.5), Vector2(8.4, 9.5)], [Vector2(1.4, -8.5), Vector2(8.6, -8.5), Vector2(8.6, -1.2)]]
		"p5":
			g = 0.3
			l = [{"nom": "gardien_enduit", "pos": Vector2.ZERO, "style": style(g, 1.0, "vert", 0.83)},
				{"nom": "penty", "pos": Vector2(-15.5, 5.0), "rot": 0.25, "style": style(g, 0.5, "vert", 0.44)}]
			murs = [[Vector2(-1.4, -9), Vector2(-22, -9), Vector2(-23.5, 10), Vector2(10.5, 10), Vector2(10.5, -9), Vector2(1.4, -9)]]
	if l.is_empty():
		return Node3D.new()
	return ensemble(l, murs, sol, g, hash(phare) % 1000)

## maisons au pied du château : manoir à tourelle, longère et grange autour d'une cour, puits
static func hameau_chateau(sol := Callable()) -> Node3D:
	var g := 0.9
	var l := [{"nom": "manoir", "pos": Vector2.ZERO, "style": style(g, 0.0, "bois", 0.12)},
		{"nom": "longere", "pos": Vector2(-18.5, -10.0), "rot": -PI / 2, "style": style(g, 0.0, "bleu_gris", 0.62)},
		{"nom": "grange", "pos": Vector2(16.0, -9.0), "rot": PI / 2, "style": style(g, 0.0, "bois", 0.35)}]
	var r := ensemble(l, [[Vector2(-2.2, -21), Vector2(-14.5, -21)], [Vector2(2.2, -21), Vector2(18.5, -21), Vector2(18.5, -14.5)]], sol, g, 5)
	var p := puits(g)
	p.position = _pos(Vector2(5.5, -11.5), sol)
	r.add_child(p)
	return r

## manoir seul avec son puits, sans muret ni massif de fleurs (île verte de l'ouest, remi 25 déc.)
static func manoir_isole(sol := Callable()) -> Node3D:
	var r := placer([{"nom": "manoir", "pos": Vector2.ZERO, "style": style(0.9, 0.0, "bois", 0.12)}], sol)
	var p := puits(0.9)
	p.position = _pos(Vector2(5.5, -11.5), sol)
	r.add_child(p)
	return r

static func ensemble(l: Array, murs: Array, sol := Callable(), g := 0.3, graine := 1) -> Node3D:
	var r := placer(l, sol)
	r.add_child(jardin(l, sol, graine))
	for i in murs.size():
		r.add_child(muret(murs[i], sol, 0.95, g, graine + i))
	return r

## bourg du port : 34 maisons sur 320 x 54 m, façades vers le port (-Z)
static func bourg_liste() -> Array:
	return _rue(34, Vector2(160, 27), 11, 0.35)

## village de l'île du Port : 26 maisons sur 192 x 120 m, surtout blanches
static func village_liste() -> Array:
	return _rue(26, Vector2(96, 60), 23, 0.75)

static func bourg(sol := Callable()) -> Node3D:
	var l := bourg_liste()
	var r := placer(l, sol)
	r.add_child(jardin(l, sol, 3))
	return r

static func village(sol := Callable()) -> Node3D:
	var l := village_liste()
	var r := placer(l, sol)
	r.add_child(jardin(l, sol, 4))
	return r

## rangs serrés, jamais deux voisines identiques, blanc = part de façades à la chaux
static func _rue(nb: int, demi: Vector2, graine: int, blanc: float) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = graine
	var rangs := 2 if demi.y < 35 else 4
	var choix := [["bourg", "bourg_etroite", "pecheur", "armateur", "bourg_etroite", "blanche", "pecheur", "bourg"], ["penty", "pecheur", "longere", "blanche", "corps_en_l", "pecheur", "penty", "grange"]]
	if demi.y >= 35:
		choix = [["pecheur", "blanche", "penty", "bourg_etroite", "pecheur", "penty"], ["blanche", "longere", "penty", "corps_en_l", "pecheur", "grange"]]
	var vol := ["bleu", "bleu_clair", "bleu_gris", "vert", "rouge", "blanc", "gris_vert", "ardoise", "sauge"]
	var out := []
	var par := ceili(float(nb) / rangs)
	for q in rangs:
		var z := lerpf(-demi.y + 7, demi.y - 7, float(q) / (rangs - 1))
		var noms := []
		var tot := 0.0
		var dern := ""
		for i in mini(par, nb - out.size()):
			var liste: Array = choix[0 if q == 0 else 1]
			var nm: String = liste[r.randi() % liste.size()]
			while nm == dern:
				nm = liste[r.randi() % liste.size()]
			dern = nm
			noms.append(nm)
			tot += EMPRISES[nm].x
		# premier rang : façades mitoyennes par groupes de 2 à 4, venelles entre les groupes ; ailleurs, jardins
		var ecarts := []
		var reste := 0
		for i in noms.size():
			if q == 0 and reste > 0:
				ecarts.append(0.0)
				reste -= 1
			else:
				ecarts.append(1.0 + r.randf_range(-0.3, 0.3))
				reste = r.randi_range(1, 3) if q == 0 else 0
		var parts := 0.0
		for k in ecarts:
			parts += k
		var jeu := clampf((2 * demi.x - tot - 0.12 * noms.size()) / parts, 0.5, 14.0)
		var x := -(tot + 0.12 * noms.size() + jeu * parts) / 2
		var zg := z
		for i in noms.size():
			var nm: String = noms[i]
			var w: float = EMPRISES[nm].x
			if ecarts[i] > 0.0:
				zg = z + r.randf_range(-1.2, 1.2) * (1.0 if q == 0 else 1.8)
			x += ecarts[i] * jeu + 0.12
			var ch := 0.0
			if nm != "grange" and r.randf() < blanc:
				ch = 1.0 if r.randf() < 0.55 else 0.5
			var zz: float = zg if q > 0 else zg - 3.6 + EMPRISES[nm].y / 2  # façades alignées dans un groupe
			out.append({"nom": nm, "pos": Vector2(x + w / 2, zz), "rot": r.randf_range(-0.07, 0.07) if q > 0 else 0.0,
				"style": style(clampf(r.randfn(0.3, 0.22), 0, 1), ch, vol[r.randi() % vol.size()], r.randf())})
			x += w
	return out


## contours des maisons d'une liste au format des lieux : [a, b, demi_largeur, hauteur, message]
static func obstacles_liste(l: Array) -> Array:
	var out := []
	for e in l:
		var d: Vector3 = EMPRISES[e.nom]
		var c := _pos(e.pos, Callable())
		var bs := Basis(Vector3.UP, e.get("rot", 0.0))
		var k := maxf(d.x / 2 - d.y / 2, 0.0)
		var a := c + bs * Vector3(-k, 0, 0); var q := c + bs * Vector3(k, 0, 0)
		out.append([Vector2(a.x, a.z), Vector2(q.x, q.z), d.y / 2, d.z, "Maison"])
	return out

static func obstacles() -> Array:
	return obstacles_liste(_presentoir())

static func _presentoir() -> Array:
	var l := []
	var st := [style(0.35, 0, "bleu", 0.1), style(0.3, 0.5, "bleu_clair", 0.2), style(0.5, 0, "vert", 0.3), style(0.2, 0, "blanc", 0.4), style(0.6, 0, "bleu_gris", 0.5),
		style(0.3, 1.0, "bleu", 0.6), style(0.8, 0, "rouge", 0.7), style(0.3, 1.0, "gris_vert", 0.8), style(0.5, 1.0, "rouge", 0.9), style(0.15, 0, "gris_vert", 0.15), style(0.4, 0, "bois", 0.25), style(0.9, 0, "bois", 0.35), style(0.75, 0, "rouge", 0.45)]
	for i in VARIANTES.size():
		l.append({"nom": VARIANTES[i], "pos": Vector2(((i % 5) - 2) * 26.0, (i / 5 - 1) * 30.0), "style": st[i]})
	return l

## contrat commun des lieux : ici un présentoir des 13 variantes (le vrai placement passe par placer())
static func build(_graine := 0) -> Node3D:
	var l := _presentoir()
	var r := placer(l)
	r.add_child(jardin(l))
	return r
