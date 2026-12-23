extends RefCounted
## Phare P3 : tour carrée en granit de l'îlot de l'ouest, d'après la photo de remi (tour massive,
## chaînes d'angle, encorbellement, balustrade de pierre, lanterne à dôme noir, face au large blanchie).
## Maison de gardien bretonne attenante, cour sur terrasse de pierre sèche, puits, soute, mât.
##   var lieu := preload("res://scripts/world/bretagne/phare_p3.gd").build(seed)
##   var cale := preload("res://scripts/world/bretagne/phare_p3.gd").build_cale(seed)   # à part, y 0 = mer
## Origine : centre de la terrasse, y 0 = sol de la cour ; -Z = le large, côté soleil du jeu : façade de la
## maison, cour, portail et porte de la tour. Face blanche de la tour à l'est (+X), maison à l'ouest.
## Les fonctions privées travaillent dans un repère de construction tourné d'un demi-tour (cour vers +Z) ;
## Geo.mesh() applique ce demi-tour. Les constantes publiques et obstacles() sont dans le repère final.

const FOOTPRINT := Vector2(33.0, 25.0)
const FOUNDATION := 5.0
const TOWER := Vector3(-7.2, 0.0, -2.0)      # axe de la tour, repère de construction
const FOCAL := Vector3(7.2, 16.75, 2.0)     ## foyer du feu
const HEIGHT := 21.4                         ## sommet du paratonnerre
const LOD_1 := 250.0
const LOD_2 := 900.0
const FAR := 9000.0

const FEU := preload("res://scripts/world/bretagne/phare_p3_feu.gd")
const TEX := "res://assets/textures/bretagne/phare_p3/"

enum { GRANIT, MOELLON, ARDOISE, CHAUX, METAL, BOIS, VERT, VITRE }

# teintes (sRGB)
const C_TOUR := [Color(0.47, 0.445, 0.41), Color(0.41, 0.395, 0.375), Color(0.51, 0.48, 0.44), Color(0.45, 0.375, 0.30),
	Color(0.35, 0.345, 0.345), Color(0.48, 0.41, 0.335), Color(0.55, 0.525, 0.49), Color(0.40, 0.35, 0.305), Color(0.44, 0.42, 0.40), Color(0.38, 0.365, 0.35)]
const C_CHAINE := Color(0.60, 0.555, 0.50)
const C_TAILLE := Color(0.60, 0.54, 0.45)     # pierre de taille du couronnement, plus ocre
const C_JOINT := Color(0.30, 0.285, 0.26)
const C_BLANC := Color(0.90, 0.89, 0.85)
const C_MUR := Color(0.55, 0.52, 0.47)
const C_ARDOISE := Color(0.40, 0.42, 0.46)
const C_BLEU := Color(0.27, 0.40, 0.49)
const C_PEINT := Color(0.88, 0.88, 0.85)
const C_NOIR := Color(0.07, 0.075, 0.08)
const C_HERBE := Color(0.36, 0.39, 0.19)

# tour : demi-largeurs et hauteurs
const T_H0 := 3.75
const T_H1 := 3.42
const T_TOP := 12.4
# maison : centre, demi-longueur, demi-profondeur, égout, faîtage
const HC := Vector3(6.6, 0.0, -2.0)
const HL := 5.9
const HD := 3.2
const EAVE := 3.35
const RIDGE := 6.95
const PLINTH := 0.34

# ------------------------------------------------------------------ constructeur de maillage

class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var q := 0                 # niveau de détail 0, 1, 2
	var rng := RandomNumberGenerator.new()
	var dirt := 0.0
	var rid := 0.0

	static func uv_of(p: Vector3, nn: Vector3) -> Vector2:
		if absf(nn.y) > 0.95:
			return Vector2(p.x, p.dot(nn.cross(Vector3.RIGHT)))
		var t := Vector3.UP.cross(nn).normalized()
		return Vector2(p.dot(t), p.dot(nn.cross(t)))

	func _add(p: Vector3, nn: Vector3, col: Color, uv: Vector2) -> void:
		v.append(p)
		n.append(nn)
		c.append(col)
		u.append(uv)
		u2.append(Vector2(rid, dirt))

	func tint(col: Color, k: int) -> Color:
		var l := col.srgb_to_linear()
		l.a = (k + 0.5) / 8.0
		return l

	## Quadrilatère a b c d (tour quelconque), normale voulue du côté de `out`.
	## ns : normales lissées par sommet ; uvs : UV imposées ; ks : teintes par sommet (facteur).
	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, out: Vector3, col: Color, k: int, ns := [], uvs := [], ks := []) -> void:
		var g := (cc - a).cross(d - b)
		if g.length_squared() < 1e-12:
			return
		g = g.normalized()
		if g.dot(out) < 0.0:
			g = -g
		var l := tint(col, k)
		var ps := [a, b, cc, d]
		var s := v.size()
		for i in 4:
			var cl := l
			if not ks.is_empty():
				cl = Color(l.r * ks[i], l.g * ks[i], l.b * ks[i], l.a)
			_add(ps[i], ns[i] if not ns.is_empty() else g, cl, uvs[i] if not uvs.is_empty() else uv_of(ps[i], g))
		# Godot : face avant = sens horaire
		var flip := (b - a).cross(cc - a).dot(g) + (cc - a).cross(d - a).dot(g) > 0.0
		idx.append_array([s, s + 2, s + 1, s, s + 3, s + 2] if flip else [s, s + 1, s + 2, s, s + 2, s + 3])

	func tri(a: Vector3, b: Vector3, cc: Vector3, out: Vector3, col: Color, k: int) -> void:
		var g := (b - a).cross(cc - a)
		if g.length_squared() < 1e-12:
			return
		g = g.normalized()
		var flip := g.dot(out) > 0.0
		if not flip:
			g = -g
		var l := tint(col, k)
		var s := v.size()
		for p in [a, b, cc]:
			_add(p, g, l, uv_of(p, g))
		idx.append_array([s, s + 2, s + 1] if flip else [s, s + 1, s + 2])

	## Boîte orientée, arêtes abattues si bev > 0 (niveau 0 seulement). skip_bottom : pas de dessous.
	## Posée au sol (bottom = false) : seulement les arêtes du dessus, deux fois moins de triangles.
	func box(b: Basis, o: Vector3, size: Vector3, col: Color, k: int, bev := 0.0, bottom := true) -> void:
		var h := size * 0.5
		if q > 0:
			bev = 0.0
		if not bottom:
			var X := b.x * h.x
			var Y := b.y * h.y
			var Z := b.z * h.z
			var bx := b.x * bev
			var bz := b.z * bev
			var yl := Y - b.y * bev
			quad(o - X + bx - Z + bz + Y, o + X - bx - Z + bz + Y, o + X - bx + Z - bz + Y, o - X + bx + Z - bz + Y, b.y, col, k)
			for s in [-1.0, 1.0]:
				quad(o + X * s - Z - Y, o + X * s + Z - Y, o + X * s + Z + yl, o + X * s - Z + yl, b.x * s, col, k)
				quad(o + Z * s - X - Y, o + Z * s + X - Y, o + Z * s + X + yl, o + Z * s - X + yl, b.z * s, col, k)
				if bev > 0.0:
					quad(o + X * s - Z + yl, o + X * s + Z + yl, o + (X - bx) * s + Z - bz + Y, o + (X - bx) * s - Z + bz + Y, b.x * s + b.y, col, k)
					quad(o + Z * s - X + yl, o + Z * s + X + yl, o + (Z - bz) * s + X - bx + Y, o + (Z - bz) * s - X + bx + Y, b.z * s + b.y, col, k)
			return
		var ax := [b.x, b.y, b.z]
		var hh := [h.x, h.y, h.z]
		for a in 3:
			var i1 := (a + 1) % 3
			var i2 := (a + 2) % 3
			for s in [-1.0, 1.0]:
				var nn: Vector3 = ax[a] * s
				var f: Vector3 = o + nn * hh[a]
				var e1: Vector3 = ax[i1] * (hh[i1] - bev)
				var e2: Vector3 = ax[i2] * (hh[i2] - bev)
				quad(f - e1 - e2, f + e1 - e2, f + e1 + e2, f - e1 + e2, nn, col, k)
		if bev <= 0.0:
			return
		for a in 3:
			var i1 := (a + 1) % 3
			var i2 := (a + 2) % 3
			for s1 in [-1.0, 1.0]:
				for s2 in [-1.0, 1.0]:
					var n1: Vector3 = ax[i1] * s1
					var n2: Vector3 = ax[i2] * s2
					var p1: Vector3 = o + n1 * hh[i1] + n2 * (hh[i2] - bev)
					var p2: Vector3 = o + n1 * (hh[i1] - bev) + n2 * hh[i2]
					var e: Vector3 = ax[a] * (hh[a] - bev)
					quad(p1 - e, p1 + e, p2 + e, p2 - e, n1 + n2, col, k)

	## Révolution d'un profil [Vector2(rayon, y)] autour de o ; smooth = normales lissées le long du profil.
	func lathe(o: Vector3, pr: Array, seg: int, col: Color, k: int, smooth := false, a0 := 0.0) -> void:
		var pn: Array = []
		for i in pr.size() - 1:
			var d: Vector2 = pr[i + 1] - pr[i]
			pn.append(Vector2(d.y, -d.x).normalized())
		var acc := 0.0
		for i in pr.size() - 1:
			var p0: Vector2 = pr[i]
			var p1: Vector2 = pr[i + 1]
			var n0: Vector2 = pn[i]
			var n1: Vector2 = pn[i]
			if smooth:
				if i > 0:
					n0 = (pn[i - 1] + pn[i]).normalized()
				if i < pn.size() - 1:
					n1 = (pn[i + 1] + pn[i]).normalized()
			var ln := p0.distance_to(p1)
			var rr := maxf(p0.x, p1.x)
			for s in seg:
				var t0 := a0 + TAU * s / seg
				var t1 := a0 + TAU * (s + 1) / seg
				var d0 := Vector3(cos(t0), 0, sin(t0))
				var d1 := Vector3(cos(t1), 0, sin(t1))
				var mid: Vector3 = (d0 + d1) * pn[i].x + Vector3.UP * pn[i].y * 2.0
				quad(o + d0 * p0.x + Vector3.UP * p0.y, o + d1 * p0.x + Vector3.UP * p0.y,
					o + d1 * p1.x + Vector3.UP * p1.y, o + d0 * p1.x + Vector3.UP * p1.y, mid, col, k,
					[d0 * n0.x + Vector3.UP * n0.y, d1 * n0.x + Vector3.UP * n0.y, d1 * n1.x + Vector3.UP * n1.y, d0 * n1.x + Vector3.UP * n1.y],
					[Vector2(t0 * rr, acc), Vector2(t1 * rr, acc), Vector2(t1 * rr, acc + ln), Vector2(t0 * rr, acc + ln)])
			acc += ln

	## Tige à 4 ou n pans entre deux points.
	func rod(a: Vector3, b: Vector3, r: float, col: Color, k: int, seg := 5, r2 := -1.0) -> void:
		if r2 < 0.0:
			r2 = r
		var y := (b - a).normalized()
		var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.UP).normalized()
		var z := x.cross(y)
		if q > 0:
			seg = 3
		for i in seg:
			var d0 := x * cos(TAU * i / seg) + z * sin(TAU * i / seg)
			var d1 := x * cos(TAU * (i + 1) / seg) + z * sin(TAU * (i + 1) / seg)
			quad(a + d0 * r, a + d1 * r, b + d1 * r2, b + d0 * r2, d0 + d1, col, k, [d0, d1, d1, d0])

	func mesh(mat: Material, turn := false) -> ArrayMesh:
		if turn:
			for i in v.size():
				v[i] = Vector3(-v[i].x, v[i].y, -v[i].z)
				if absf(n[i].y) > 0.95:
					u[i] = -u[i]
				n[i] = Vector3(-n[i].x, n[i].y, -n[i].z)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = u
		arr[Mesh.ARRAY_TEX_UV2] = u2
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, mat)
		return m

## Repère d'un mur : c centre du pied, u horizontale, n dehors ; le mur peut avoir du fruit.
class Wall:
	var c: Vector3
	var u: Vector3
	var n: Vector3
	var w0: float      # demi-largeur en y0 et y1
	var w1: float
	var o0: float      # éloignement du plan le long de n en y0 et y1
	var o1: float
	var y0: float
	var y1: float

	func _init(c_: Vector3, n_: Vector3, w0_: float, w1_: float, o0_: float, o1_: float, y0_: float, y1_: float) -> void:
		c = c_
		n = n_
		u = Vector3.UP.cross(n_)
		w0 = w0_
		w1 = w1_
		o0 = o0_
		o1 = o1_
		y0 = y0_
		y1 = y1_

	func hw(y: float) -> float:
		return lerpf(w0, w1, (y - y0) / (y1 - y0))

	func at(s: float, y: float, d := 0.0) -> Vector3:
		return c + u * s + Vector3.UP * y + n * (lerpf(o0, o1, (y - y0) / (y1 - y0)) + d)

# ------------------------------------------------------------------ pierres

## Une pierre de parement : face avancée de d, chanfrein vers le joint. s0/s1 en bas puis en haut.
static func _stone(g: Geo, w: Wall, b0: float, b1: float, t0: float, t1: float, y0: float, y1: float, d: float, col: Color, k: int, e0 := false, e1 := false, bev := 0.028) -> void:
	g.rid = g.rng.randf()
	if g.q > 0:
		g.quad(w.at(b0, y0), w.at(b1, y0), w.at(t1, y1), w.at(t0, y1), w.n, col, k)
		return
	var j := 0.011
	var r := func() -> float: return g.rng.randf_range(0.0, j)
	var back := -0.03
	# e0 / e1 : arête du mur, pas de joint de ce côté
	var ya: float = y0 + bev + r.call()
	var yb: float = y1 - bev - r.call()
	var a := w.at(-w.hw(ya), ya) if e0 else w.at(b0 + bev + r.call(), ya, d)
	var b := w.at(w.hw(ya), ya) if e1 else w.at(b1 - bev - r.call(), ya, d)
	var cc := w.at(w.hw(yb), yb) if e1 else w.at(t1 - bev - r.call(), yb, d)
	var dd := w.at(-w.hw(yb), yb) if e0 else w.at(t0 + bev + r.call(), yb, d)
	g.quad(a, b, cc, dd, w.n, col, k)
	var A := w.at(b0, y0, 0.0 if e0 else back)
	var B := w.at(b1, y0, 0.0 if e1 else back)
	var C := w.at(t1, y1, 0.0 if e1 else back)
	var D := w.at(t0, y1, 0.0 if e0 else back)
	var dk := [0.88, 0.88, 1.0, 1.0] if k == CHAUX else [0.5, 0.5, 0.95, 0.95]
	g.quad(A, B, b, a, w.n - Vector3.UP * 0.5, col, k, [], [], dk)
	g.quad(D, C, cc, dd, w.n + Vector3.UP * 0.5, col, k, [], [], dk)
	if not e0:
		g.quad(A, D, dd, a, w.n - w.u * 0.5, col, k, [], [], dk)
	if not e1:
		g.quad(B, C, cc, b, w.n + w.u * 0.5, col, k, [], [], dk)

## Assises : bornes imposées (haut et bas des ouvertures), hauteurs un peu irrégulières.
static func _rows(rng: RandomNumberGenerator, ch: float, breaks: Array) -> Array:
	var bk := breaks.duplicate()
	bk.sort()
	var out: Array = [bk[0]]
	for i in bk.size() - 1:
		var a: float = bk[i]
		var b: float = bk[i + 1]
		if b - a < 0.02:
			continue
		var m := maxi(1, roundi((b - a) / ch))
		var ws: Array = []
		var tot := 0.0
		for j in m:
			ws.append(rng.randf_range(0.82, 1.2))
			tot += ws[j]
		var y := a
		for j in m:
			y += (b - a) * ws[j] / tot
			out.append(y if j < m - 1 else b)
	return out

## Parement appareillé avec trous (Rect2 en s, y) et chaînes d'angle alternées.
static func _ashlar(g: Geo, w: Wall, rows: Array, holes: Array, pal: Array, qcol: Color, k: int, lmin: float, lmax: float, phase: int, out := 0.018) -> void:
	for i in rows.size() - 1:
		var y0: float = rows[i]
		var y1: float = rows[i + 1]
		var ym := (y0 + y1) * 0.5
		var h0 := w.hw(y0)
		var h1 := w.hw(y1)
		var spans: Array = [[-h0, h0]]
		for ho in holes:
			var r: Rect2 = ho
			if ym <= r.position.y or ym >= r.end.y:
				continue
			var ns: Array = []
			for sp in spans:
				if r.end.x <= sp[0] or r.position.x >= sp[1]:
					ns.append(sp)
					continue
				if r.position.x > sp[0] + 0.02:
					ns.append([sp[0], r.position.x])
				if r.end.x < sp[1] - 0.02:
					ns.append([r.end.x, sp[1]])
			spans = ns
		var ql := (0.98 if (i + phase) % 2 == 0 else 0.6)
		for sp in spans:
			var a: float = sp[0]
			var b: float = sp[1]
			var cuts: Array = [a]
			var left_q: bool = qcol.a > 0.0 and is_equal_approx(a, -h0) and b - a > 0.5
			var right_q: bool = qcol.a > 0.0 and is_equal_approx(b, h0) and b - a > 0.5
			var x := a
			if left_q:
				x = minf(a + (0.98 if (i + phase) % 2 == 0 else 0.6), b)
				cuts.append(x)
			var xe := b - ((0.98 if (i + phase) % 2 == 1 else 0.6) if right_q else 0.0)
			if xe - x < 0.25:
				xe = x if right_q else b
			while xe - x > 0.001:
				var ln := g.rng.randf_range(lmin, lmax)
				if xe - x - ln < lmin * 0.7:
					ln = xe - x
				x += ln
				cuts.append(minf(x, xe))
			if right_q and b - cuts[-1] > 0.02:
				cuts.append(b)
			for j in cuts.size() - 1:
				var c0: float = cuts[j]
				var c1: float = cuts[j + 1]
				var e0 := is_equal_approx(c0, -h0)
				var e1 := is_equal_approx(c1, h0)
				var isq: bool = (e0 and left_q) or (e1 and right_q)
				var col: Color = qcol if isq else pal[g.rng.randi() % pal.size()]
				col = col.lightened(g.rng.randf_range(0.0, 0.07)) if g.rng.randf() < 0.5 else col.darkened(g.rng.randf_range(0.0, 0.03 if k == CHAUX else 0.12))
				_stone(g, w, c0, c1, -h1 if e0 else c0, h1 if e1 else c1, y0, y1, 0.02 if isq else g.rng.randf_range(-0.006, out), col, k, e0, e1)

## Fenêtre à petits bois dans une ouverture r : tableau, châssis, croisillons, vitre.
static func _window(g: Geo, w: Wall, r: Rect2, cols: int, rows: int, depth := 0.26, lit := false, frame := C_PEINT, reveal := C_CHAINE, rk := GRANIT) -> void:
	var a := r.position.x
	var b := r.end.x
	var y0 := r.position.y
	var y1 := r.end.y
	if g.q == 2:
		g.rid = 1.0 if lit else 0.0
		g.quad(w.at(a, y0, 0.02), w.at(b, y0, 0.02), w.at(b, y1, 0.02), w.at(a, y1, 0.02), w.n, C_NOIR, VITRE)
		return
	g.rid = 0.3
	var o := -0.03 if g.q == 0 else 0.0
	g.quad(w.at(a, y0, o), w.at(a, y1, o), w.at(a, y1, -depth), w.at(a, y0, -depth), w.u, reveal, rk)
	g.quad(w.at(b, y0, o), w.at(b, y1, o), w.at(b, y1, -depth), w.at(b, y0, -depth), -w.u, reveal, rk)
	g.quad(w.at(a, y0, o), w.at(b, y0, o), w.at(b, y0, -depth), w.at(a, y0, -depth), Vector3.UP, reveal, rk)
	g.quad(w.at(a, y1, o), w.at(b, y1, o), w.at(b, y1, -depth), w.at(a, y1, -depth), Vector3.DOWN, reveal, rk)
	g.rid = 1.0 if lit else 0.0
	g.quad(w.at(a, y0, -depth), w.at(b, y0, -depth), w.at(b, y1, -depth), w.at(a, y1, -depth), w.n, C_NOIR, VITRE)
	g.rid = 0.6
	var f := 0.065
	var bs := Basis(w.u, Vector3.UP, w.n)
	var z := -depth + 0.035
	var ym := (y0 + y1) * 0.5
	var sm := (a + b) * 0.5
	g.box(bs, w.at(a + f * 0.5, ym, z), Vector3(f, y1 - y0, 0.07), frame, BOIS)
	g.box(bs, w.at(b - f * 0.5, ym, z), Vector3(f, y1 - y0, 0.07), frame, BOIS)
	g.box(bs, w.at(sm, y0 + f * 0.5, z), Vector3(b - a, f, 0.075), frame, BOIS)
	g.box(bs, w.at(sm, y1 - f * 0.5, z), Vector3(b - a, f, 0.07), frame, BOIS)
	if g.q > 0:
		return
	for i in range(1, cols):
		var mid := cols % 2 == 0 and i == cols / 2
		g.box(bs, w.at(lerpf(a, b, float(i) / cols), ym, z), Vector3(0.075 if mid else 0.03, y1 - y0 - f, 0.05 if mid else 0.035), frame, BOIS)
	for i in range(1, rows):
		g.box(bs, w.at(sm, lerpf(y0, y1, float(i) / rows), z), Vector3(b - a - f, 0.03, 0.035), frame, BOIS)

# ------------------------------------------------------------------ tour

static func _tower(g: Geo) -> void:
	var c := TOWER
	var dirs := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
	# ouvertures : baie centrale haute et deux jours latéraux par étage (photo)
	var big1 := Rect2(-0.42, 9.45, 0.84, 1.75)
	var big0 := Rect2(-0.42, 4.75, 0.84, 1.75)
	var opens: Array = []
	for f in 4:
		var l: Array = []
		if f == 3:
			l = [Rect2(-0.36, 9.45, 0.72, 1.75), Rect2(-0.36, 4.75, 0.72, 1.75), Rect2(-0.3, 1.1, 0.6, 1.2)]
		else:
			l = [big1, big0]
			for sx in [-2.05, 1.55]:
				l.append(Rect2(sx, 10.0, 0.5, 1.2))
				l.append(Rect2(sx, 5.3, 0.5, 1.2))
			if f == 2:
				l.append(Rect2(-0.55, 0.36, 1.1, 2.3))      # porte
			elif f == 0:
				l.append(Rect2(-0.25, 1.1, 0.5, 1.2))
		opens.append(l)
	var breaks: Array = [-0.0, T_TOP]
	for l in opens:
		for r in l:
			for y in [r.position.y, r.end.y, r.end.y + 0.36]:
				if not breaks.any(func(b): return absf(b - y) < 0.03):
					breaks.append(y)
	var rows: Array
	if g.q < 2:
		rows = _rows(g.rng, 0.43 if g.q == 0 else 0.95, breaks)
	for f in 4:
		var w := Wall.new(c, dirs[f], T_H0, T_H1, T_H0, T_H1, 0.0, T_TOP)
		var white: bool = f == 3
		var pal: Array = [C_BLANC, C_BLANC.darkened(0.04)] if white else C_TOUR
		var kk: int = CHAUX if white else GRANIT
		g.dirt = 0.15
		if g.q == 2:
			g.rid = 0.5
			g.quad(w.at(-T_H0, 0), w.at(T_H0, 0), w.at(T_H1, T_TOP), w.at(-T_H1, T_TOP), w.n, C_BLANC if white else Color(0.48, 0.445, 0.40), kk)
		else:
			var holes: Array = opens[f].duplicate()
			for r in opens[f]:
				holes.append(Rect2(r.position.x - 0.27, r.end.y, r.size.x + 0.54, 0.36))   # linteau
			if g.q == 0:
				# fond de mortier derrière les joints, sauf devant les ouvertures (les tableaux le masquent)
				_mortar(g, w, rows, opens[f], C_BLANC.darkened(0.1) if white else C_JOINT, kk)
			_ashlar(g, w, rows, holes, pal, Color(0, 0, 0, 0) if white else C_CHAINE, kk, 0.38, 1.15, f)
			for r in opens[f]:
				_stone(g, w, r.position.x - 0.27, r.end.x + 0.27, r.position.x - 0.27, r.end.x + 0.27, r.end.y, r.end.y + 0.36, 0.03, C_BLANC if white else C_CHAINE, kk)
		for r in opens[f]:
			var tall: bool = r.size.y > 1.5
			if f == 2 and r.position.y < 0.5:
				_door(g, w, r)
				continue
			_window(g, w, r, 2, 4 if tall else 2, 0.17, tall and f != 3 and r.position.y < 6.0, C_PEINT, C_PEINT, CHAUX)
			if g.q == 0:
				# liseré blanc autour de la baie et appui saillant
				var bs := Basis(w.u, Vector3.UP, w.n)
				g.box(bs, w.at(r.get_center().x, r.position.y - 0.05, 0.05), Vector3(r.size.x + 0.3, 0.12, 0.17), C_BLANC if white else C_CHAINE, kk, 0.015)
				if not white:
					for sx in [-1.0, 1.0]:
						g.box(bs, w.at(r.get_center().x + sx * (r.size.x * 0.5 + 0.035), r.get_center().y, 0.012), Vector3(0.09, r.size.y + 0.12, 0.05), C_PEINT, CHAUX)
					g.box(bs, w.at(r.get_center().x, r.end.y + 0.03, 0.02), Vector3(r.size.x + 0.16, 0.08, 0.05), C_PEINT, CHAUX)
	# soubassement et fondation, un peu plus larges
	g.dirt = 0.4
	for f in 4:
		var wf := Wall.new(c, dirs[f], T_H0 + 0.5, T_H0 + 0.12, T_H0 + 0.5, T_H0 + 0.12, -FOUNDATION, 0.42)
		if g.q == 0:
			var hs: Array = [Rect2(-0.95, -FOUNDATION, 1.9, FOUNDATION + 0.5)] if f == 2 else []
			_ashlar(g, wf, [-0.35, 0.0, 0.42], hs, C_TOUR, C_CHAINE, GRANIT, 0.6, 1.2, f)
			var yb := -0.35
			g.quad(wf.at(-wf.hw(-FOUNDATION), -FOUNDATION), wf.at(wf.hw(-FOUNDATION), -FOUNDATION), wf.at(wf.hw(yb), yb), wf.at(-wf.hw(yb), yb), wf.n, C_MUR, MOELLON)
			g.quad(wf.at(-wf.hw(yb), yb, -0.03), wf.at(wf.hw(yb), yb, -0.03), wf.at(wf.hw(0.4), 0.4, -0.03), wf.at(-wf.hw(0.4), 0.4, -0.03), wf.n, C_JOINT, GRANIT)
		else:
			g.quad(wf.at(-wf.hw(-FOUNDATION), -FOUNDATION), wf.at(wf.hw(-FOUNDATION), -FOUNDATION), wf.at(wf.hw(0.42), 0.42), wf.at(-wf.hw(0.42), 0.42), wf.n, C_MUR, GRANIT)
		var i0 := T_H0 - 0.05
		var i1 := T_H0 + 0.12
		var u: Vector3 = wf.u
		var o: Vector3 = c + Vector3.UP * 0.42
		g.quad(o + wf.n * i0 - u * i0, o + wf.n * i0 + u * i0, o + wf.n * i1 + u * i1, o + wf.n * i1 - u * i1, Vector3(wf.n) * 0.3 + Vector3.UP, C_CHAINE, GRANIT)
	_crown(g, dirs)
	_lantern(g)

static func _mortar(g: Geo, w: Wall, rows: Array, opens: Array, col: Color, k: int) -> void:
	g.rid = 0.2
	for i in rows.size() - 1:
		var y0: float = rows[i]
		var y1: float = rows[i + 1]
		var ym := (y0 + y1) * 0.5
		var cut: Array = [-w.hw(y0) + 0.02]
		var l: Array = []
		for r in opens:
			if ym > r.position.y and ym < r.end.y:
				l.append(r)
		l.sort_custom(func(p, s): return p.position.x < s.position.x)
		for r in l:
			cut.append(r.position.x)
			cut.append(r.end.x)
		cut.append(w.hw(y0) - 0.02)
		for j in range(0, cut.size(), 2):
			g.quad(w.at(cut[j], y0, -0.028), w.at(cut[j + 1], y0, -0.028), w.at(cut[j + 1], y1, -0.028), w.at(cut[j], y1, -0.028), w.n, col, k)

static func _door(g: Geo, w: Wall, r: Rect2) -> void:
	var bs := Basis(w.u, Vector3.UP, w.n)
	var s := r.get_center().x
	if g.q == 2:
		g.quad(w.at(r.position.x, r.position.y, 0.02), w.at(r.end.x, r.position.y, 0.02), w.at(r.end.x, r.end.y, 0.02), w.at(r.position.x, r.end.y, 0.02), w.n, C_BLEU, BOIS)
		return
	for sd in [-1.0, 1.0]:
		var x: float = s + sd * r.size.x * 0.5
		g.quad(w.at(x, r.position.y, 0.0), w.at(x, r.end.y, 0.0), w.at(x, r.end.y, -0.35), w.at(x, r.position.y, -0.35), -w.u * sd, C_CHAINE, GRANIT)
	g.quad(w.at(r.position.x, r.end.y, 0.0), w.at(r.end.x, r.end.y, 0.0), w.at(r.end.x, r.end.y, -0.35), w.at(r.position.x, r.end.y, -0.35), Vector3.DOWN, C_CHAINE, GRANIT)
	# planches verticales, imposte vitrée, traverses, quincaillerie
	var ph := r.size.y - 0.42
	var np := 7 if g.q == 0 else 1
	for i in np:
		g.rid = g.rng.randf()
		var pw := r.size.x / np
		g.box(bs, w.at(r.position.x + pw * (i + 0.5), r.position.y + ph * 0.5, -0.27), Vector3(pw - 0.008, ph, 0.05), C_BLEU, BOIS, 0.008)
	g.rid = 0.4
	g.box(bs, w.at(s, r.end.y - 0.385, -0.24), Vector3(r.size.x, 0.07, 0.12), C_PEINT, BOIS)
	g.rid = 1.0
	g.quad(w.at(r.position.x, r.end.y - 0.35, -0.28), w.at(r.end.x, r.end.y - 0.35, -0.28), w.at(r.end.x, r.end.y, -0.28), w.at(r.position.x, r.end.y, -0.28), w.n, C_NOIR, VITRE)
	g.rid = 0.4
	if g.q == 0:
		for i in 3:
			g.box(bs, w.at(r.position.x + r.size.x * i / 2.0, r.end.y - 0.17, -0.25), Vector3(0.05, 0.36, 0.05), C_PEINT, BOIS)
		for y in [0.3, ph - 0.3]:
			g.box(bs, w.at(s - 0.12, r.position.y + y, -0.237), Vector3(r.size.x - 0.3, 0.05, 0.015), C_NOIR, METAL)
		g.box(bs, w.at(s + r.size.x * 0.36, r.position.y + 1.0, -0.22), Vector3(0.04, 0.14, 0.05), C_NOIR, METAL)
	# marches
	var n := maxi(1, roundi(r.position.y / 0.17))
	for i in n:
		var hh := r.position.y * (n - i) / n
		g.box(bs, w.at(s, hh * 0.5 - 0.15, 0.2 + 0.33 * i), Vector3(r.size.x + 0.5 + 0.25 * i, hh + 0.3, 0.9), C_CHAINE.darkened(0.06 * i), GRANIT, 0.025, false)

## Encorbellement, corniche, balustrade de pierre.
static func _crown(g: Geo, dirs: Array) -> void:
	var c := TOWER
	var y0 := T_TOP
	var yc := 13.62          # sous la corniche
	var h := T_H1
	var ov := 0.86           # saillie des consoles
	# profil de console (saillie, y) : doucine de la photo
	var prof := [Vector2(0.0, y0 - 0.12), Vector2(0.17, y0 - 0.12), Vector2(0.17, y0 + 0.14), Vector2(0.22, y0 + 0.34), Vector2(0.36, y0 + 0.62), Vector2(0.58, y0 + 0.86), Vector2(ov, yc - 0.12), Vector2(ov, yc)]
	if g.q == 1:
		prof = [Vector2(0.0, y0), Vector2(0.17, y0), Vector2(0.36, y0 + 0.62), Vector2(ov, yc)]
	for f in 4:
		var n: Vector3 = dirs[f]
		var u := Vector3.UP.cross(n)
		g.dirt = 0.7
		# mur en retrait entre les consoles
		g.rid = 0.3
		g.quad(c + n * h - u * h + Vector3.UP * y0, c + n * h + u * h + Vector3.UP * y0, c + n * h + u * h + Vector3.UP * yc, c + n * h - u * h + Vector3.UP * yc, n, C_TOUR[4], GRANIT)
		if g.q < 2:
			var nb := 10
			for i in nb:
				var s := lerpf(-h + 0.17, h - 0.17, float(i) / (nb - 1))
				g.rid = g.rng.randf()
				_extrude(g, c + n * (h - 0.01) + u * s, n, u, 0.34, prof, C_TAILLE.darkened(g.rng.randf_range(0.0, 0.14)))
			# console d'angle, en diagonale
			var dg := (n + u).normalized()
			var du := Vector3.UP.cross(dg)
			var pd: Array = []
			for p in prof:
				pd.append(Vector2(p.x * 1.38, p.y))
			_extrude(g, c + (n + u) * (h - 0.06), dg, du, 0.36, pd, C_TAILLE)
		else:
			g.quad(c + (n - u) * (h + 0.1) + Vector3.UP * y0, c + (n + u) * (h + 0.1) + Vector3.UP * y0, c + (n + u) * (h + ov) + Vector3.UP * yc, c + (n - u) * (h + ov) + Vector3.UP * yc, n - Vector3.UP * 0.4, C_TAILLE.darkened(0.45), GRANIT)
		# corniche moulurée : profil (éloignement, y), pierres de 0,9 m
		var cp := [Vector2(h, yc), Vector2(h + ov + 0.02, yc), Vector2(h + ov + 0.06, yc + 0.1), Vector2(h + ov + 0.2, yc + 0.2), Vector2(h + ov + 0.22, yc + 0.3), Vector2(h + ov + 0.02, yc + 0.42), Vector2(h, yc + 0.42)]
		if g.q == 2:
			cp = [Vector2(h, yc), Vector2(h + ov + 0.1, yc), Vector2(h + ov + 0.1, yc + 0.42), Vector2(h, yc + 0.42)]
		var ns := 10 if g.q == 0 else 1
		for i in ns:
			g.rid = g.rng.randf()
			var col := C_TAILLE.darkened(g.rng.randf_range(0.0, 0.12))
			for j in cp.size() - 1:
				var a: Vector2 = cp[j]
				var b: Vector2 = cp[j + 1]
				var t0 := -1.0 + 2.0 * i / ns
				var t1 := -1.0 + 2.0 * (i + 1) / ns
				var dn: Vector3 = n * (b.y - a.y) + Vector3.UP * (a.x - b.x)
				g.dirt = 0.75 if j < 2 else 0.35
				g.quad(c + n * a.x + u * a.x * t0 + Vector3.UP * a.y, c + n * a.x + u * a.x * t1 + Vector3.UP * a.y,
					c + n * b.x + u * b.x * t1 + Vector3.UP * b.y, c + n * b.x + u * b.x * t0 + Vector3.UP * b.y, dn, col, GRANIT)
				# joint creusé : filet sombre
				if g.q == 0 and i > 0 and j >= 1 and j <= 4:
					var e := dn.normalized() * 0.004
					var pa := c + n * a.x + u * a.x * t0 + Vector3.UP * a.y + e
					var pb := c + n * b.x + u * b.x * t0 + Vector3.UP * b.y + e
					g.quad(pa - u * 0.009, pa + u * 0.009, pb + u * 0.009, pb - u * 0.009, dn, C_JOINT.darkened(0.3), GRANIT)
		# balustrade : socle, balustres carrés, main courante, piles d'angle
		var r := h + ov - 0.16
		var yb := yc + 0.42
		var bs := Basis(u, Vector3.UP, n)
		g.dirt = 0.55
		if g.q == 2:
			g.box(bs, c + n * r + Vector3.UP * (yb + 0.62), Vector3(r * 2.0, 1.24, 0.26), C_TAILLE, GRANIT)
			continue
		var pit := 0.31         # demi-côté des piles d'angle
		var len2 := r - pit
		var nbal := 9
		var step := len2 * 2.0 / nbal
		for i in nbal:
			var s := -len2 + step * (i + 0.5)
			g.rid = g.rng.randf()
			var col := C_TAILLE.darkened(g.rng.randf_range(0.0, 0.12))
			# socle percé d'une barbacane, appui bas, main courante par pierre
			g.box(bs, c + n * r + u * (s - step * 0.5) + Vector3.UP * (yb + 0.07), Vector3(step - 0.24, 0.14, 0.24), col, GRANIT)
			g.box(bs, c + n * r + u * s + Vector3.UP * (yb + 0.25), Vector3(step - 0.008, 0.22, 0.25), col, GRANIT, 0.014, false)
			g.box(bs, c + n * r + u * (s - step * 0.5) + Vector3.UP * (yb + 0.63), Vector3(step - 0.27, 0.54, 0.2), col, GRANIT)
			g.box(bs, c + n * r + u * s + Vector3.UP * (yb + 1.04), Vector3(step - 0.008, 0.28, 0.27), col, GRANIT, 0.02)
		g.box(bs, c + n * r + u * (len2 - 0.06) + Vector3.UP * (yb + 0.63), Vector3(0.14, 0.54, 0.2), C_TAILLE, GRANIT)
		var pc := c + (n + u) * r
		g.box(bs, pc + Vector3.UP * (yb + 0.63), Vector3(pit * 2.0, 1.26, pit * 2.0), C_TAILLE, GRANIT, 0.03)
		g.box(bs, pc + Vector3.UP * (yb + 1.31), Vector3(pit * 2.0 + 0.1, 0.12, pit * 2.0 + 0.1), C_TAILLE, GRANIT, 0.03)
		var pk := pc + Vector3.UP * (yb + 1.57)
		for s in 4:
			var a := Basis(Vector3.UP, s * PI * 0.5)
			var e0 := pc + a * Vector3(-pit - 0.03, 0, pit + 0.03) + Vector3.UP * (yb + 1.365)
			var e1 := pc + a * Vector3(pit + 0.03, 0, pit + 0.03) + Vector3.UP * (yb + 1.365)
			g.tri(e0, e1, pk, a * Vector3(0, 0.5, 1), C_TAILLE, GRANIT)
	# dalle de la terrasse
	g.dirt = 0.5
	var t := h + 0.72
	g.quad(c + Vector3(-t, yc + 0.44, -t), c + Vector3(t, yc + 0.44, -t), c + Vector3(t, yc + 0.44, t), c + Vector3(-t, yc + 0.44, t), Vector3.UP, C_TAILLE.darkened(0.2), GRANIT)

## Profil extrudé (console) : p = pied contre le mur, n saillie, u largeur.
static func _extrude(g: Geo, p: Vector3, n: Vector3, u: Vector3, wd: float, prof: Array, col: Color) -> void:
	var h := wd * 0.5
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		var pa := p + n * a.x + Vector3.UP * a.y
		var pb := p + n * b.x + Vector3.UP * b.y
		var dn := n * (b.y - a.y) + Vector3.UP * (a.x - b.x)
		var bv := 0.022 if g.q == 0 else 0.0
		g.quad(pa - u * (h - bv), pa + u * (h - bv), pb + u * (h - bv), pb - u * (h - bv), dn, col, GRANIT)
		if b.y - a.y < 0.001:
			continue
		for s in [-1.0, 1.0]:
			var wa := p + Vector3.UP * a.y
			var wb := p + Vector3.UP * b.y
			g.quad(wa + u * h * s, pa + u * h * s - n * bv, pb + u * h * s - n * bv, wb + u * h * s, u * s, col, GRANIT)
			if bv > 0.0:
				g.quad(pa + u * (h - bv) * s, pa + u * h * s - n * bv, pb + u * h * s - n * bv, pb + u * (h - bv) * s, u * s + dn.normalized(), col.lightened(0.08), GRANIT)

## Fût de granit, lanterne vitrée blanche, dôme noir à boule, équipements de la terrasse.
static func _lantern(g: Geo) -> void:
	var c := TOWER
	var y0 := 14.05
	var seg := 28 if g.q == 0 else (10 if g.q == 1 else 8)
	var R := 1.5
	g.dirt = 0.2
	if g.q == 0:
		g.lathe(c, [Vector2(R - 0.03, y0), Vector2(R - 0.03, y0 + 1.75)], seg, C_JOINT.lightened(0.2), GRANIT)
		for row in 4:
			var a := y0 + row * 0.435
			for i in 9:
				g.rid = g.rng.randf()
				var col := C_TAILLE.lightened(0.05).darkened(g.rng.randf_range(0.0, 0.14))
				var t0 := TAU * (i + 0.5 * (row % 2)) / 9.0 + 0.007
				var t1 := TAU * (i + 1 + 0.5 * (row % 2)) / 9.0 - 0.007
				for s in 3:
					var p0 := lerpf(t0, t1, s / 3.0)
					var p1 := lerpf(t0, t1, (s + 1) / 3.0)
					var d0 := Vector3(cos(p0), 0, sin(p0))
					var d1 := Vector3(cos(p1), 0, sin(p1))
					var lo := Vector3.UP * (a + 0.012)
					var hi := Vector3.UP * (a + 0.425)
					g.quad(c + d0 * R + lo, c + d1 * R + lo, c + d1 * R + hi, c + d0 * R + hi, d0 + d1, col, GRANIT, [d0, d1, d1, d0], [Vector2(p0 * R, a), Vector2(p1 * R, a), Vector2(p1 * R, a + 0.42), Vector2(p0 * R, a + 0.42)])
		# porte de la galerie
		var wd := Wall.new(c, Vector3(0, 0, 1), 1.0, 1.0, R - 0.03, R - 0.03, 0.0, 20.0)
		g.box(Basis(wd.u, Vector3.UP, wd.n), wd.at(0, y0 + 0.75, -0.02), Vector3(0.8, 1.5, 0.16), C_CHAINE, GRANIT, 0.02)
		g.box(Basis(wd.u, Vector3.UP, wd.n), wd.at(0, y0 + 0.72, 0.03), Vector3(0.6, 1.36, 0.1), C_BLEU.darkened(0.2), METAL, 0.01)
	else:
		g.lathe(c, [Vector2(R, y0), Vector2(R, y0 + 1.75)], seg, C_TAILLE, GRANIT)
	g.rid = 0.5
	g.lathe(c, [Vector2(R, y0 + 1.72), Vector2(R + 0.07, y0 + 1.76), Vector2(R + 0.09, y0 + 1.84), Vector2(R + 0.22, y0 + 1.92), Vector2(R + 0.22, y0 + 2.0), Vector2(1.25, y0 + 2.08)] if g.q < 2 else [Vector2(R + 0.2, y0 + 1.75), Vector2(R + 0.2, y0 + 2.0), Vector2(1.2, y0 + 2.08)], seg, C_TAILLE.lightened(0.05), GRANIT)
	# montants et cercles de la verrière (12 pans)
	var gy0 := y0 + 2.06
	var gy1 := gy0 + 1.62
	g.dirt = 0.35
	var gr := 1.27
	g.lathe(c, [Vector2(gr + 0.05, gy0), Vector2(gr + 0.05, gy0 + 0.1), Vector2(gr - 0.05, gy0 + 0.12)], 12, C_PEINT, METAL)
	g.lathe(c, [Vector2(gr - 0.05, gy1 - 0.1), Vector2(gr + 0.04, gy1 - 0.1), Vector2(gr + 0.05, gy1), Vector2(gr + 0.2, gy1 + 0.05)], 12, C_PEINT, METAL)
	var nm := 12 if g.q == 0 else (6 if g.q == 1 else 4)
	for i in nm:
		var t := TAU * i / nm
		var d := Vector3(cos(t), 0, sin(t))
		g.box(Basis(Vector3.UP.cross(d), Vector3.UP, d), c + d * gr + Vector3.UP * (gy0 + gy1) * 0.5, Vector3(0.055 if i % 2 == 0 else 0.04, gy1 - gy0, 0.07), C_PEINT, METAL)
	# dôme : jupe évasée, coupole, col mouluré, boule de ventilation, paratonnerre
	var dy := gy1 + 0.05
	var dome: Array = [Vector2(gr + 0.24, dy), Vector2(gr + 0.24, dy + 0.045), Vector2(gr + 0.08, dy + 0.1)]
	var nd := 9 if g.q == 0 else 4
	for i in range(1, nd + 1):
		var a := i * PI * 0.5 / nd * 0.92
		dome.append(Vector2(cos(a) * (gr + 0.05), dy + 0.1 + sin(a) * 0.98))
	g.lathe(c, dome, seg, C_NOIR, METAL, true)
	var ty := dy + 1.05
	g.lathe(c, [Vector2(0.24, ty), Vector2(0.24, ty + 0.06), Vector2(0.14, ty + 0.12), Vector2(0.13, ty + 0.2), Vector2(0.19, ty + 0.24), Vector2(0.13, ty + 0.29), Vector2(0.15, ty + 0.4)], 12 if g.q == 0 else 6, C_NOIR, METAL)
	var ball: Array = []
	var nb := 9 if g.q == 0 else 5
	for i in nb + 1:
		var a := -PI * 0.42 + PI * 0.92 * i / nb
		ball.append(Vector2(maxf(cos(a) * 0.37, 0.004), ty + 0.72 + sin(a) * 0.37))
	g.lathe(c, ball, 18 if g.q == 0 else 8, C_NOIR, METAL, true)
	g.rod(c + Vector3.UP * (ty + 1.05), c + Vector3.UP * HEIGHT, 0.03, C_NOIR, METAL, 5, 0.008)
	if g.q == 2:
		return
	# cuve et pied de l'optique
	g.lathe(c, [Vector2(0.3, gy0), Vector2(0.16, gy0 + 0.08), Vector2(0.14, gy0 + 0.22), Vector2(0.34, gy0 + 0.26), Vector2(0.34, gy0 + 0.32), Vector2(0.02, gy0 + 0.33)], 10 if g.q == 0 else 5, Color(0.42, 0.33, 0.17), METAL)
	# barre d'essuyage autour de la verrière, échelle du dôme
	if g.q == 0:
		for i in 24:
			var t0 := TAU * i / 24.0
			var t1 := TAU * (i + 1) / 24.0
			g.rod(c + Vector3(cos(t0) * 1.52, gy0 + 0.75, sin(t0) * 1.52), c + Vector3(cos(t1) * 1.52, gy0 + 0.75, sin(t1) * 1.52), 0.014, C_NOIR, METAL, 4)
			if i % 4 == 0:
				g.rod(c + Vector3(cos(t0) * 1.52, gy0 + 0.75, sin(t0) * 1.52), c + Vector3(cos(t0) * 1.52, gy0 - 0.05, sin(t0) * 1.52), 0.014, C_NOIR, METAL, 4)
		# nervures du dôme
		for i in 12:
			var t := TAU * i / 12.0
			var d := Vector3(cos(t), 0, sin(t))
			for j in range(2, dome.size() - 1):
				var a: Vector2 = dome[j]
				var b: Vector2 = dome[j + 1]
				g.rod(c + d * (a.x + 0.006) + Vector3.UP * a.y, c + d * (b.x + 0.006) + Vector3.UP * b.y, 0.014, C_NOIR.lightened(0.04), METAL, 3)
	# corne de brume sur la terrasse et antenne (photo)
	var br := c + Vector3(-2.6, y0, -2.6)
	g.lathe(br, [Vector2(0.17, 0.0), Vector2(0.17, 0.5), Vector2(0.21, 0.52), Vector2(0.21, 0.66), Vector2(0.17, 0.68), Vector2(0.17, 2.0), Vector2(0.23, 2.02), Vector2(0.23, 2.1), Vector2(0.01, 2.12)], 9 if g.q == 0 else 5, Color(0.17, 0.11, 0.08), METAL)
	var an := c + Vector3(3.0, y0, -2.9)
	g.rod(an, an + Vector3.UP * 2.6, 0.035, C_NOIR, METAL)
	g.rod(an + Vector3.UP * 2.6, an + Vector3.UP * 5.2, 0.022, C_PEINT, METAL, 4, 0.01)

# ------------------------------------------------------------------ maison du gardien

static func _house(g: Geo) -> void:
	var c := HC
	var ws := Wall.new(c, Vector3(0, 0, 1), HL, HL, HD, HD, 0.0, EAVE)
	var wn := Wall.new(c, Vector3(0, 0, -1), HL, HL, HD, HD, 0.0, EAVE)
	var s_op := [Rect2(-4.65, 1.12, 1.0, 1.45), Rect2(-2.45, 1.12, 1.0, 1.45), Rect2(-0.55, PLINTH, 1.1, 2.3), Rect2(1.45, 1.12, 1.0, 1.45), Rect2(3.65, 1.12, 1.0, 1.45)]
	var n_op := [Rect2(-3.6, 1.35, 0.75, 1.05), Rect2(-0.4, 1.35, 0.75, 1.05), Rect2(2.8, 1.35, 0.75, 1.05)]
	_facade(g, ws, s_op, true)
	_facade(g, wn, n_op, false)
	_gable(g, c, 1.0)
	_gable(g, c, -1.0)
	_plinth(g, c, HL, HD)
	_roof(g, c)
	for sx in [-3.55, 0.0, 3.55]:
		_dormer(g, c + Vector3(sx, 0, 0))
	for sx in [-1.0, 1.0]:
		_chimney(g, c + Vector3(sx * (HL - 0.45), 0, 0))
	# corniche de granit sous l'égout, gouttière et descentes de zinc
	for f in [1.0, -1.0]:
		g.dirt = 0.5
		var ns := 12 if g.q == 0 else 1
		for i in ns:
			g.rid = g.rng.randf()
			var lw := HL * 2.0 / ns
			g.box(Basis.IDENTITY, c + Vector3(-HL + lw * (i + 0.5), EAVE - 0.09, f * (HD + 0.06)), Vector3(lw - 0.008, 0.2, 0.2), C_CHAINE.darkened(g.rng.randf_range(0, 0.1)), GRANIT, 0.025)
		if g.q == 0:
			var gz: float = f * (HD + 0.3)
			var zinc := Color(0.45, 0.48, 0.5)
			g.dirt = 0.0
			for i in 6:
				var a0 := PI + PI * i / 6.0
				var a1 := PI + PI * (i + 1) / 6.0
				var p0 := Vector3(0, sin(a0) * 0.075, cos(a0) * 0.075)
				var p1 := Vector3(0, sin(a1) * 0.075, cos(a1) * 0.075)
				var o := c + Vector3(0, EAVE + 0.02, gz)
				var ex := Vector3(HL + 0.05, 0, 0)
				g.quad(o - ex + p0, o + ex + p0, o + ex + p1, o - ex + p1, p0 + p1, zinc, METAL)
				g.quad(o - ex + p0 * 0.93, o + ex + p0 * 0.93, o + ex + p1 * 0.93, o - ex + p1 * 0.93, -p0 - p1, zinc.darkened(0.3), METAL)
			for sx in [-1.0, 1.0]:
				var x: float = sx * (HL - 0.22)
				g.rod(c + Vector3(x, EAVE - 0.02, gz), c + Vector3(x, EAVE - 0.4, f * (HD + 0.09)), 0.045, zinc, METAL, 6)
				g.rod(c + Vector3(x, EAVE - 0.4, f * (HD + 0.09)), c + Vector3(x, 0.1, f * (HD + 0.09)), 0.045, zinc, METAL, 6)

## Façade à la chaux, baies encadrées de granit, chaînes d'angle ; volets au sud.
static func _facade(g: Geo, w: Wall, ops: Array, shutters: bool) -> void:
	_white_wall(g, w, ops, 0.0, EAVE)
	for r in ops:
		var door: bool = r.position.y < 0.6
		if door:
			_door(g, w, r)
		else:
			_window(g, w, r, 2, 3, 0.22, true, C_PEINT, C_CHAINE, GRANIT)
		if g.q == 0:
			_surround(g, w, r, not door)
		if shutters and not door and g.q < 2:
			for s in [-1.0, 1.0]:
				_shutter(g, w, r, s)
	if g.q == 0:
		_quoins(g, w, 0.4, EAVE - 0.19)

static func _white_wall(g: Geo, w: Wall, ops: Array, y0: float, y1: float) -> void:
	g.dirt = 0.25
	g.rid = 0.5
	var ys: Array = [y0, y1]
	var xs: Array = [-w.w0, w.w0]
	if g.q < 2:
		for r in ops:
			for y in [r.position.y, r.end.y]:
				if not ys.has(y):
					ys.append(y)
			xs.append(r.position.x)
			xs.append(r.end.x)
	ys.sort()
	xs.sort()
	for i in ys.size() - 1:
		for j in xs.size() - 1:
			var m := Vector2((xs[j] + xs[j + 1]) * 0.5, (ys[i] + ys[i + 1]) * 0.5)
			if g.q < 2 and ops.any(func(r): return r.has_point(m)):
				continue
			g.quad(w.at(xs[j], ys[i]), w.at(xs[j + 1], ys[i]), w.at(xs[j + 1], ys[i + 1]), w.at(xs[j], ys[i + 1]), w.n, C_BLANC, CHAUX)

## Encadrement : linteau d'une pièce, jambages alternés, appui.
static func _surround(g: Geo, w: Wall, r: Rect2, sill: bool) -> void:
	g.dirt = 0.25
	var a := r.position.x
	var b := r.end.x
	_block(g, w, a - 0.26, b + 0.26, r.end.y, r.end.y + 0.3, 0.045)
	if sill:
		_block(g, w, a - 0.2, b + 0.2, r.position.y - 0.16, r.position.y, 0.1)
	var n := maxi(3, roundi(r.size.y / 0.34))
	for i in n:
		var y0 := lerpf(r.position.y, r.end.y, float(i) / n)
		var y1 := lerpf(r.position.y, r.end.y, float(i + 1) / n)
		var l := 0.32 if i % 2 == 0 else 0.19
		_block(g, w, a - l, a, y0, y1, 0.035)
		_block(g, w, b, b + l, y0, y1, 0.035)

static func _block(g: Geo, w: Wall, s0: float, s1: float, y0: float, y1: float, d: float) -> void:
	g.rid = g.rng.randf()
	g.box(Basis(w.u, w.n, Vector3.UP), w.at((s0 + s1) * 0.5, (y0 + y1) * 0.5, d * 0.5 - 0.02), Vector3(s1 - s0 - 0.01, d + 0.04, y1 - y0 - 0.01), C_CHAINE.darkened(g.rng.randf_range(0.0, 0.15)), GRANIT, 0.014, false)

static func _quoins(g: Geo, w: Wall, y0: float, y1: float) -> void:
	var n := roundi((y1 - y0) / 0.36)
	for i in n:
		for s in [-1.0, 1.0]:
			# alternance opposée sur les deux faces de l'angle
			var odd: bool = (i + int(s > 0.0)) % 2 == 0
			var l := 0.62 if odd else 0.36
			var a: float = w.w0 * s
			var y := y0 + (y1 - y0) * i / n
			_block(g, w, minf(a, a - l * s) - (0.022 if s < 0.0 else 0.0), maxf(a, a - l * s) + (0.022 if s > 0.0 else 0.0), y, y + (y1 - y0) / n, 0.024)

static func _shutter(g: Geo, w: Wall, r: Rect2, s: float) -> void:
	var bs := Basis(w.u, Vector3.UP, w.n)
	var wd := r.size.x * 0.5
	var x := (r.position.x if s < 0.0 else r.end.x) + s * (wd * 0.5 + 0.04)
	var y := r.get_center().y
	g.dirt = 0.3
	if g.q > 0:
		g.box(bs, w.at(x, y, 0.07), Vector3(wd, r.size.y, 0.05), C_BLEU, BOIS)
		return
	for i in 4:
		g.rid = g.rng.randf()
		g.box(bs, w.at(x + (i - 1.5) * wd / 4.0, y, 0.08), Vector3(wd / 4.0 - 0.006, r.size.y, 0.03), C_BLEU.lightened(g.rng.randf_range(0, 0.06)), BOIS, 0.006)
	for dy in [-0.5, 0.5]:
		g.box(bs, w.at(x, y + dy, 0.105), Vector3(wd - 0.04, 0.1, 0.025), C_BLEU, BOIS, 0.006)
	g.box(bs * Basis(Vector3(0, 0, 1), s * 0.42), w.at(x, y, 0.102), Vector3(0.08, 0.98, 0.02), C_BLEU, BOIS)

## Pignon : mur, triangle, rampants de granit, crossettes.
static func _gable(g: Geo, c: Vector3, s: float) -> void:
	var w := Wall.new(c, Vector3(s, 0, 0), HD, HD, HL, HL, 0.0, EAVE)
	var ops := [Rect2(-0.35, 4.3, 0.7, 1.0)]
	_white_wall(g, w, [], 0.0, EAVE)
	g.dirt = 0.3
	var top := w.at(0, RIDGE - 0.05)
	g.tri(w.at(-HD, EAVE), w.at(HD, EAVE), top, w.n, C_BLANC, CHAUX)
	if g.q < 2 and s > 0.0:
		var r: Rect2 = ops[0]
		var we := Wall.new(c, w.n, HD, HD, HL + 0.23, HL + 0.23, 0.0, EAVE)
		_window(g, Wall.new(c, w.n, HD, HD, HL + 0.05, HL + 0.05, 0.0, EAVE), r, 2, 2, 0.03, true)
		if g.q == 0:
			_surround(g, w, r, true)
	if g.q == 0:
		_quoins(g, w, 0.4, EAVE - 0.05)
	# rampants
	var n := 9 if g.q == 0 else 1
	for f in [-1.0, 1.0]:
		var p0 := Vector3(s * (HL - 0.13), EAVE - 0.05, f * (HD + 0.22))
		var p1 := Vector3(s * (HL - 0.13), RIDGE + 0.12, 0.0)
		var dir := (p1 - p0).normalized()
		var nn: Vector3 = Vector3(1, 0, 0).cross(dir) * -f
		if nn.y < 0.0:
			nn = -nn
		var bs := Basis(Vector3(1, 0, 0), nn, Vector3(1, 0, 0).cross(nn))
		var ln := p0.distance_to(p1) / n
		for i in n:
			g.rid = g.rng.randf()
			g.box(bs, c + p0 + dir * ln * (i + 0.5) + nn * 0.02, Vector3(0.36, 0.2, ln - 0.01), C_CHAINE.darkened(g.rng.randf_range(0, 0.14)), GRANIT, 0.022)
		if g.q == 0:
			g.box(Basis.IDENTITY, c + Vector3(s * (HL - 0.13), EAVE - 0.12, f * (HD + 0.16)), Vector3(0.4, 0.34, 0.42), C_CHAINE, GRANIT, 0.03)

static func _plinth(g: Geo, c: Vector3, l: float, d: float) -> void:
	g.dirt = 0.6
	for f in 4:
		var n: Vector3 = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)][f]
		var hw := (l if f % 2 == 0 else d) + 0.07
		var o := (d if f % 2 == 0 else l) + 0.07
		var w := Wall.new(c, n, hw, hw, o, o, -1.0, 1.0)
		if g.q == 0:
			var hs: Array = [Rect2(-0.8, -1, 1.6, 2)] if f == 0 else []
			_ashlar(g, w, [0.0, 0.38], hs, C_TOUR, C_CHAINE, GRANIT, 0.5, 1.0, f)
			g.quad(w.at(-hw, 0, -0.03), w.at(hw, 0, -0.03), w.at(hw, 0.38, -0.03), w.at(-hw, 0.38, -0.03), n, C_JOINT, GRANIT)
			g.quad(w.at(-hw, 0.38), w.at(hw, 0.38), w.at(hw, 0.41, -0.09), w.at(-hw, 0.41, -0.09), Vector3.UP + n * 0.2, C_CHAINE, GRANIT)
			g.quad(w.at(-hw, 0.0), w.at(hw, 0.0), w.at(hw, -FOUNDATION), w.at(-hw, -FOUNDATION), n, C_MUR, MOELLON)
		else:
			g.quad(w.at(-hw, -FOUNDATION), w.at(hw, -FOUNDATION), w.at(hw, 0.38), w.at(-hw, 0.38), n, C_MUR, GRANIT)

## Un versant d'ardoises : rangs en relief (lèvre basse), flèche légère du faîtage.
static func _slates(g: Geo, a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, out: Vector3, sag := 0.0) -> void:
	# a0-a1 bas du versant, b0-b1 haut
	var ln := a0.distance_to(b0)
	var nr := maxi(1, roundi(ln / 0.262)) if g.q == 0 else (3 if g.q == 1 and sag > 0.0 else 1)
	var ns := maxi(1, roundi(a0.distance_to(a1) / 0.62)) if g.q == 0 else (6 if g.q == 1 and sag > 0.0 else 1)
	var nn := (a1 - a0).cross(b0 - a0).normalized()
	if nn.dot(out) < 0.0:
		nn = -nn
	var lip := 0.012 if g.q == 0 else 0.0
	if g.q < 2:
		var dn := -nn * 0.045 - Vector3.UP * sag
		g.quad(a0 + dn, a1 + dn, b1 + dn, b0 + dn, -nn, C_ARDOISE.darkened(0.5), BOIS)
		if g.q == 0:
			for e in [[a0, b0, a0 - a1], [a1, b1, a1 - a0]]:      # rives
				g.quad(e[0] + nn * lip, e[1] + nn * lip, e[1] + dn, e[0] + dn, e[2], C_ARDOISE.darkened(0.3), ARDOISE)
	for i in nr:
		var t0 := float(i) / nr
		var t1 := float(i + 1) / nr
		for j in ns:
			var s0 := float(j) / ns
			var s1 := float(j + 1) / ns
			var f := func(s: float, t: float, d: float) -> Vector3:
				var p := a0.lerp(a1, s).lerp(b0.lerp(b1, s), t)
				var wob := sin(s * 9.0 + t * 4.0) * 0.4 + sin(s * 23.0 - t * 7.0) * 0.2
				return p + nn * d - Vector3.UP * sag * (sin(s * PI) * (0.35 + 0.65 * t) + wob * 0.35)
			g.rid = g.rng.randf()
			var up := lip + (g.rng.randf_range(0.0, 0.007) if g.q == 0 else 0.0)
			var col := C_ARDOISE.darkened(g.rng.randf_range(0.0, 0.16)) if g.q == 0 else C_ARDOISE.darkened(0.07)
			var p0: Vector3 = f.call(s0, t0, up)
			var p1: Vector3 = f.call(s1, t0, up)
			g.quad(p0, p1, f.call(s1, t1, 0.0), f.call(s0, t1, 0.0), nn, col, ARDOISE)
			if g.q == 0:
				g.quad(p0, p1, f.call(s1, t0, -0.004), f.call(s0, t0, -0.004), -out - Vector3.UP, col.darkened(0.35), ARDOISE)

static func _roof(g: Geo, c: Vector3) -> void:
	g.dirt = 0.3
	var x := HL - 0.28
	var eo := 0.3
	var sl := (RIDGE - EAVE) / HD
	for f in [1.0, -1.0]:
		var ye := EAVE - eo * sl + 0.32
		_slates(g, c + Vector3(-x, ye, f * (HD + eo)), c + Vector3(x, ye, f * (HD + eo)), c + Vector3(-x, RIDGE, 0), c + Vector3(x, RIDGE, 0), Vector3(0, 1, f), 0.05)
		# sous-face de l'égout
		if g.q < 2:
			g.quad(c + Vector3(-x, ye - 0.03, f * (HD + eo)), c + Vector3(x, ye - 0.03, f * (HD + eo)), c + Vector3(x, EAVE, f * HD), c + Vector3(-x, EAVE, f * HD), Vector3.DOWN, C_PEINT.darkened(0.3), BOIS)
	# faîtage : tuiles demi-rondes scellées au mortier blanc
	var nt := 27 if g.q == 0 else 1
	var lx := x * 2.0 / nt
	for i in nt:
		g.rid = g.rng.randf()
		var col := Color(0.52, 0.30, 0.21).darkened(g.rng.randf_range(0.0, 0.25))
		var s := (i + 0.5) / nt
		var y := RIDGE - 0.02 - (0.05 * sin(s * PI) if g.q == 0 else 0.02)
		var sg := 5 if g.q == 0 else 2
		for j in sg:
			var a0 := -0.25 + (PI + 0.5) * j / sg
			var a1 := -0.25 + (PI + 0.5) * (j + 1) / sg
			var r0 := 0.14
			var r1 := 0.125 if g.q == 0 else 0.14
			var xa := -x + lx * i - (0.03 if g.q == 0 else 0.0)
			var xb := -x + lx * (i + 1)
			var d0 := Vector3(0, sin(a0), cos(a0))
			var d1 := Vector3(0, sin(a1), cos(a1))
			g.quad(c + Vector3(xa, y, 0) + d0 * r0, c + Vector3(xa, y, 0) + d1 * r0, c + Vector3(xb, y, 0) + d1 * r1, c + Vector3(xb, y, 0) + d0 * r1, d0 + d1, col, GRANIT, [d0, d1, d1, d0])
		if g.q == 0:
			g.box(Basis.IDENTITY, c + Vector3(-x + lx * i, y - 0.03, 0), Vector3(0.05, 0.2, 0.3), Color(0.8, 0.78, 0.72), CHAUX)

## Lucarne à fronton de granit, joues d'ardoise.
static func _dormer(g: Geo, c: Vector3) -> void:
	var w := Wall.new(c, Vector3(0, 0, 1), 0.72, 0.72, HD + 0.02, HD + 0.02, 0.0, 1.0)
	var y0 := EAVE
	var ye := 5.0
	var yt := 5.78
	var r := Rect2(-0.38, 3.72, 0.76, 1.05)
	g.dirt = 0.35
	if g.q < 2:
		_window(g, w, r, 2, 3, 0.18, true)
	if g.q == 0:
		var rows := [y0 - 0.02, r.position.y, 4.08, 4.43, r.end.y, ye]
		for i in rows.size() - 1:
			var ya: float = rows[i]
			var yb: float = rows[i + 1]
			if i == 0 or i == rows.size() - 2:
				_block(g, w, -0.76, 0.76, ya, yb, 0.06)
			else:
				_block(g, w, -0.74, r.position.x, ya, yb, 0.03)
				_block(g, w, r.end.x, 0.74, ya, yb, 0.03)
	else:
		for q in [[-0.72, 0.72, y0, r.position.y], [-0.72, r.position.x, r.position.y, r.end.y], [r.end.x, 0.72, r.position.y, r.end.y], [-0.72, 0.72, r.end.y, ye]]:
			g.quad(w.at(q[0], q[2]), w.at(q[1], q[2]), w.at(q[1], q[3]), w.at(q[0], q[3]), w.n, C_CHAINE, GRANIT)
	g.tri(w.at(-0.72, ye, 0.0), w.at(0.72, ye, 0.0), w.at(0, yt, 0.0), w.n, C_CHAINE, GRANIT)
	var sl := (RIDGE - EAVE) / HD
	for s in [-1.0, 1.0]:
		# joues
		var zb := HD - (ye - EAVE) / sl
		g.tri(c + Vector3(s * 0.7, EAVE - 0.05, HD + 0.02), c + Vector3(s * 0.7, ye, HD + 0.02), c + Vector3(s * 0.7, ye, zb - 0.3), Vector3(s, 0, 0), C_ARDOISE, ARDOISE)
		# versants, filent dans le toit
		var zt := HD - (yt - EAVE) / sl - 0.25
		var e := c + Vector3(s * 0.88, ye - 0.14, 0)
		var t := c + Vector3(0, yt + 0.06, 0)
		_slates(g, e + Vector3(0, 0, zb - 0.1), e + Vector3(0, 0, HD + 0.02), t + Vector3(0, 0, zt), t + Vector3(0, 0, HD + 0.02), Vector3(s, 1, 0))
		if g.q == 0:
			# rampants du fronton
			var p0 := w.at(s * 0.86, ye - 0.08, 0.02)
			var p1 := w.at(0, yt + 0.09, 0.02)
			var d := (p1 - p0).normalized()
			var nn := Vector3(0, 0, 1).cross(d)
			if nn.y < 0.0:
				nn = -nn
			for i in 2:
				g.rid = g.rng.randf()
				g.box(Basis(d, nn, d.cross(nn)), p0.lerp(p1, 0.25 + 0.5 * i), Vector3(p0.distance_to(p1) * 0.5 - 0.006, 0.17, 0.26), C_CHAINE.darkened(g.rng.randf_range(0, 0.1)), GRANIT, 0.018)
	if g.q == 0:
		var top := w.at(0, yt + 0.24, 0.02)
		g.box(Basis(Vector3.UP, PI * 0.25), top, Vector3(0.2, 0.22, 0.2), C_CHAINE, GRANIT, 0.03)

static func _chimney(g: Geo, c: Vector3) -> void:
	g.dirt = 0.6
	var y0 := RIDGE - 1.1
	var y1 := RIDGE + 1.25
	var sz := Vector3(0.82, 0, 1.45)
	if g.q == 0:
		for f in 4:
			var n: Vector3 = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)][f]
			var hw := (sz.x if f % 2 == 0 else sz.z) * 0.5
			var o := (sz.z if f % 2 == 0 else sz.x) * 0.5
			var w := Wall.new(c, n, hw, hw, o, o, 0.0, 1.0)
			var rows: Array = []
			for i in 9:
				rows.append(lerpf(y0, y1, i / 8.0))
			_ashlar(g, w, rows, [], C_TOUR, C_CHAINE if f % 2 == 1 else Color(0, 0, 0, 0), GRANIT, 0.32, 0.5, f / 2)
			g.quad(w.at(-hw, y0, -0.03), w.at(hw, y0, -0.03), w.at(hw, y1, -0.03), w.at(-hw, y1, -0.03), n, C_JOINT, GRANIT)
	else:
		g.box(Basis.IDENTITY, c + Vector3.UP * (y0 + y1) * 0.5, Vector3(sz.x, y1 - y0, sz.z), C_TOUR[0], GRANIT)
	g.box(Basis.IDENTITY, c + Vector3.UP * (RIDGE + 0.2), Vector3(sz.x + 0.14, 0.1, sz.z + 0.14), C_CHAINE, GRANIT, 0.02)
	g.box(Basis.IDENTITY, c + Vector3.UP * (y1 + 0.07), Vector3(sz.x + 0.2, 0.16, sz.z + 0.2), C_CHAINE, GRANIT, 0.03)
	if g.q == 2:
		return
	for z in [-0.36, 0.36]:
		g.rid = g.rng.randf()
		g.lathe(c + Vector3(0, y1 + 0.14, z), [Vector2(0.17, 0), Vector2(0.14, 0.08), Vector2(0.12, 0.4), Vector2(0.15, 0.42), Vector2(0.15, 0.48), Vector2(0.1, 0.48), Vector2(0.09, 0.2)], 10 if g.q == 0 else 5, Color(0.56, 0.32, 0.22), GRANIT)

# ------------------------------------------------------------------ passage tour-maison, soute

static func _annexes(g: Geo) -> void:
	# passage couvert entre la tour et la maison
	var xa := TOWER.x + T_H0 - 0.15
	var xb := HC.x - HL + 0.05
	var lc := Vector3((xa + xb) * 0.5, 0, -2.3)
	var lw := (xb - xa) * 0.5
	for f in [1.0, -1.0]:
		var w := Wall.new(lc, Vector3(0, 0, f), lw, lw, 1.3, 1.3, 0.0, 2.6)
		var op := [Rect2(-0.42, 0.95, 0.84, 1.15)] if f < 0.0 else [Rect2(-0.45, 0.18, 0.9, 2.05)]
		_white_wall(g, w, op, -FOUNDATION, 2.6)
		if f < 0.0:
			_window(g, w, op[0], 2, 2, 0.2)
		else:
			_door(g, w, op[0])
		if g.q == 0:
			_surround(g, w, op[0], f < 0.0)
		g.dirt = 0.3
		_slates(g, lc + Vector3(-lw, 2.5, f * 1.52), lc + Vector3(lw, 2.5, f * 1.52), lc + Vector3(-lw, 3.75, 0), lc + Vector3(lw, 3.75, 0), Vector3(0, 1, f))
	g.box(Basis.IDENTITY, lc + Vector3.UP * 3.78, Vector3(lw * 2.0, 0.12, 0.26), Color(0.52, 0.32, 0.24), GRANIT, 0.03)
	# soute à huile : petit bâtiment de moellons, toit d'une pente, contre le pignon est
	var sc := Vector3(HC.x + HL + 1.35, 0, HC.z - 0.7)
	for f in 3:
		var n: Vector3 = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1)][f]
		var w := Wall.new(sc, n, 1.3 if f % 2 == 0 else 1.7, 1.3 if f % 2 == 0 else 1.7, 1.7 if f % 2 == 0 else 1.3, 1.7 if f % 2 == 0 else 1.3, 0.0, 1.0)
		g.dirt = 0.3
		g.rid = 0.4
		var hi := 2.75
		var lo := 2.0
		var a := w.w0
		var ya := lo if f != 0 else hi     # côté -u
		var yb := hi if f == 2 else lo
		if f == 0:
			ya = hi
			yb = lo
		var dr := Rect2(-0.4, 0.0, 0.8, 1.75)
		if f == 0 and g.q < 2:
			g.quad(w.at(-a, -FOUNDATION), w.at(a, -FOUNDATION), w.at(a, 0), w.at(-a, 0), n, C_MUR, MOELLON)
			g.quad(w.at(-a, 0), w.at(dr.position.x, 0), w.at(dr.position.x, 1.75), w.at(-a, 1.75), n, C_MUR, MOELLON)
			g.quad(w.at(dr.end.x, 0), w.at(a, 0), w.at(a, 1.75), w.at(dr.end.x, 1.75), n, C_MUR, MOELLON)
			g.quad(w.at(-a, 1.75), w.at(a, 1.75), w.at(a, yb), w.at(-a, ya), n, C_MUR, MOELLON)
			_door(g, w, Rect2(-0.4, 0.05, 0.8, 1.7))
			if g.q == 0:
				_block(g, w, -0.65, 0.65, 1.75, 2.0, 0.05)
		else:
			g.quad(w.at(-a, -FOUNDATION), w.at(a, -FOUNDATION), w.at(a, yb), w.at(-a, ya), n, C_MUR, MOELLON)
		if g.q == 0:
			_quoins(g, w, 0.0, 2.0)
	g.dirt = 0.4
	_slates(g, sc + Vector3(1.5, 1.95, -1.9), sc + Vector3(1.5, 1.95, 1.9), sc + Vector3(-1.36, 2.86, -1.9), sc + Vector3(-1.36, 2.86, 1.9), Vector3(0.3, 1, 0))

# ------------------------------------------------------------------ terrasse, cour, murets

## Contour de la terrasse (x, z), sens horaire vu de dessus, bastion arrondi au nord-ouest.
static func _outline() -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 7:                                  # arrondi autour de la tour
		var a := PI + PI * 0.5 * i / 6.0
		p.append(Vector2(-8.4, -4.4) + Vector2(cos(a) * 7.0, sin(a) * 7.0))
	p.append_array([Vector2(-2.0, -11.0), Vector2(5.0, -10.4), Vector2(12.0, -10.7), Vector2(15.0, -8.8), Vector2(16.1, -4.5),
		Vector2(16.0, 2.0), Vector2(15.4, 8.0), Vector2(13.0, 10.7), Vector2(7.0, 11.4), Vector2(1.3, 11.6), Vector2(-1.1, 11.6), Vector2(-7.0, 11.2), Vector2(-12.5, 9.6), Vector2(-15.2, 5.5)])
	return p

const GATE := Vector2(0.1, 11.6)    ## portail de la cour (x, z), marches vers le sud

static func _terrace(g: Geo) -> void:
	var pl := _outline()
	var m := pl.size()
	# sol : herbe rase, éventail subdivisé
	g.dirt = 0.0
	g.rid = 0.5
	var ctr := Vector3(0, 0, 0)
	for i in m:
		var a := Vector3(pl[i].x, 0, pl[i].y)
		var b := Vector3(pl[(i + 1) % m].x, 0, pl[(i + 1) % m].y)
		g.tri(ctr, a, b, Vector3.UP, C_HERBE, VERT)
	# soutènement de pierre sèche avec fruit, bosselé, et muret au-dessus
	for i in m:
		var a2 := pl[i]
		var b2 := pl[(i + 1) % m]
		var ln := a2.distance_to(b2)
		var gate := i == 16
		var ns := maxi(1, roundi(ln / 0.8)) if g.q == 0 else 1
		var ys: Array = [-FOUNDATION, -3.4, -2.2, -1.2, -0.4, 0.45, 1.0] if g.q == 0 else [-FOUNDATION, 1.0]
		if gate:
			ys = [-FOUNDATION, -2.2, -0.6, 0.0] if g.q == 0 else [-FOUNDATION, 0.0]
		var f := func(t: float, y: float) -> Vector3:
			var p := a2.lerp(b2, t)
			var na := _onorm(pl, i)
			var nb := _onorm(pl, (i + 1) % m)
			var nn: Vector2 = na.lerp(nb, t)
			var d := 0.28 - minf(y, 0.0) * 0.14
			if g.q == 0 and y < 0.9:
				d += 0.09 * sin(p.x * 2.3 + y * 3.1) * sin(p.y * 1.9 - y * 2.2) + 0.03 * sin(p.x * 6.0 + p.y * 5.0 + y * 7.0)
			return Vector3(p.x + nn.x * d, y, p.y + nn.y * d)
		var o2 := _onorm(pl, i) + _onorm(pl, (i + 1) % m)
		var od := Vector3(o2.x, 0, o2.y)
		g.dirt = 0.25
		for s in ns:
			var t0 := float(s) / ns
			var t1 := float(s + 1) / ns
			for j in ys.size() - 1:
				var p := [f.call(t0, ys[j]), f.call(t1, ys[j]), f.call(t1, ys[j + 1]), f.call(t0, ys[j + 1])]
				var tl := a2.x * 0.0 + i * 7.7
				g.quad(p[0], p[1], p[2], p[3], od, C_MUR, MOELLON, [], [Vector2(tl - t0 * ln, ys[j]), Vector2(tl - t1 * ln, ys[j]), Vector2(tl - t1 * ln, ys[j + 1]), Vector2(tl - t0 * ln, ys[j + 1])])
			if gate:
				continue
			# face intérieure du muret
			var na := _onorm(pl, i)
			var nb := _onorm(pl, (i + 1) % m)
			var q0 := a2.lerp(b2, t0) - na.lerp(nb, t0) * 0.22
			var q1 := a2.lerp(b2, t1) - na.lerp(nb, t1) * 0.22
			g.quad(Vector3(q0.x, -0.1, q0.y), Vector3(q1.x, -0.1, q1.y), Vector3(q1.x, 1.0, q1.y), Vector3(q0.x, 1.0, q0.y), -od, C_MUR, MOELLON)
			if g.q > 0:
				g.quad(f.call(t0, 1.0), f.call(t1, 1.0), Vector3(q1.x, 1.0, q1.y), Vector3(q0.x, 1.0, q0.y), Vector3.UP, C_MUR, GRANIT)
		if gate:
			continue
		if g.q == 0:
			# couronnement : pierres posées de chant, hauteurs et inclinaisons variées
			var x := 0.0
			while x < ln - 0.1:
				var wd := minf(g.rng.randf_range(0.24, 0.62), ln - x)
				var t := (x + wd * 0.5) / ln
				var nn2 := _onorm(pl, i).lerp(_onorm(pl, (i + 1) % m), t).normalized()
				var p := a2.lerp(b2, t) + nn2 * 0.03
				var z := Vector3(nn2.x, 0, nn2.y)
				var hh := g.rng.randf_range(0.2, 0.34)
				var bs := Basis(Vector3.UP.cross(z), Vector3.UP, z) * Basis.from_euler(Vector3(g.rng.randf_range(-0.06, 0.06), g.rng.randf_range(-0.08, 0.08), g.rng.randf_range(-0.08, 0.08)))
				g.rid = g.rng.randf()
				g.box(bs, Vector3(p.x, 0.96 + hh * 0.5, p.y), Vector3(wd - 0.015, hh, g.rng.randf_range(0.5, 0.62)), C_TOUR[g.rng.randi() % 10], GRANIT, 0.045, false)
				x += wd
	if g.q == 2:
		return
	# piliers du portail et marches vers le sentier
	for s in [-1.0, 1.0]:
		var p := Vector3(GATE.x + s * 1.35, 0, GATE.y + 0.05)
		for i in 4:
			g.rid = g.rng.randf()
			g.box(Basis.IDENTITY, p + Vector3.UP * (0.22 + i * 0.44), Vector3(0.56, 0.43, 0.56), C_CHAINE.darkened(g.rng.randf_range(0, 0.12)), GRANIT, 0.03)
		g.box(Basis.IDENTITY, p + Vector3.UP * 1.83, Vector3(0.7, 0.14, 0.7), C_CHAINE, GRANIT, 0.03)
		g.lathe(p + Vector3.UP * 1.88, [Vector2(0.16, 0), Vector2(0.12, 0.06), Vector2(0.2, 0.16), Vector2(0.23, 0.27), Vector2(0.19, 0.4), Vector2(0.01, 0.48)], 10 if g.q == 0 else 5, C_CHAINE, GRANIT, true)
	var steps := 24 if g.q == 0 else 5
	for i in steps:
		var hh := 4.4 / steps
		g.rid = g.rng.randf()
		g.box(Basis(Vector3.UP, g.rng.randf_range(-0.012, 0.012)), Vector3(GATE.x, -hh * (i + 1) - 0.6, GATE.y + 0.55 + i * 7.2 / steps), Vector3(2.0, 1.2 + hh, 7.2 / steps + 0.12), C_CHAINE.darkened(g.rng.randf_range(0.0, 0.18)), GRANIT, 0.03, false)
	# allée dallée du portail aux portes
	if g.q == 0:
		var path := [[Vector2(GATE.x, 11.3), Vector2(0.1, 3.2)], [Vector2(-7.2, 3.0), Vector2(13.0, 3.0)], [Vector2(-1.4, 2.2), Vector2(-1.4, -0.6)]]
		for ln2: Array in path:
			var a: Vector2 = ln2[0]
			var b: Vector2 = ln2[1]
			var d := (b - a).normalized()
			var side := Vector2(-d.y, d.x)
			var x := 0.0
			while x < a.distance_to(b):
				var st := g.rng.randf_range(0.6, 0.95)
				var y := -0.8
				while y < 0.75:
					var wd := g.rng.randf_range(0.5, 0.95)
					var p := a + d * (x + st * 0.5) + side * (y + wd * 0.5)
					g.rid = g.rng.randf()
					g.box(Basis(Vector3.UP, atan2(-d.y, d.x) + g.rng.randf_range(-0.05, 0.05)), Vector3(p.x, g.rng.randf_range(-0.05, -0.025), p.y), Vector3(st - 0.05, 0.16, wd - 0.05), C_TOUR[[0, 2, 6][g.rng.randi() % 3]], GRANIT, 0.03, false)
					y += wd
				x += st
	else:
		g.quad(Vector3(-0.7, 0.03, 11.4), Vector3(0.9, 0.03, 11.4), Vector3(0.9, 0.03, 3.8), Vector3(-0.7, 0.03, 3.8), Vector3.UP, C_TOUR[0], GRANIT)
		g.quad(Vector3(-7.2, 0.03, 3.8), Vector3(13.0, 0.03, 3.8), Vector3(13.0, 0.03, 2.2), Vector3(-7.2, 0.03, 2.2), Vector3.UP, C_TOUR[0], GRANIT)
	_yard(g)

static func _onorm(pl: PackedVector2Array, i: int) -> Vector2:
	var m := pl.size()
	var d := (pl[(i + 1) % m] - pl[(i + m - 1) % m]).normalized()
	return Vector2(d.y, -d.x)

## Puits, mât de signaux, banc, hortensias, touffes d'herbe.
static func _yard(g: Geo) -> void:
	var w := Vector3(-6.2, 0, 6.6)
	g.dirt = 0.5
	var wr := 10 if g.q == 0 else 0
	for row in 3:
		for i in wr:
			g.rid = g.rng.randf()
			var t := TAU * (i + 0.5 * (row % 2)) / wr
			var d := Vector3(cos(t), 0, sin(t))
			g.box(Basis(Vector3.UP.cross(d), Vector3.UP, d), w + d * 0.68 + Vector3.UP * (0.14 + row * 0.27), Vector3(0.47, 0.265, 0.26), C_TOUR[g.rng.randi() % 10], GRANIT, 0.03, false)
	if g.q > 0:
		g.lathe(w, [Vector2(0.8, 0), Vector2(0.8, 0.85), Vector2(0.5, 0.95)], 8, C_CHAINE, GRANIT)
	else:
		for i in 6:
			var t := TAU * i / 6.0
			var d := Vector3(cos(t), 0, sin(t))
			g.box(Basis(Vector3.UP.cross(d), Vector3.UP, d), w + d * 0.68 + Vector3.UP * 0.89, Vector3(0.86, 0.15, 0.4), C_CHAINE, GRANIT, 0.035)
		g.lathe(w, [Vector2(0.55, 0.3), Vector2(0.01, 0.3)], 10, C_NOIR, METAL)
		# potence de fer forgé, poulie et seau
		var pa := w + Vector3(-0.66, 0.95, 0)
		var pb := w + Vector3(0.66, 0.95, 0)
		var last := pa
		for i in range(1, 9):
			var a := PI - PI * i / 8.0
			var p := w + Vector3(cos(a) * 0.66, 1.75 + sin(a) * 0.45, 0) if i < 8 else pb
			if i == 1:
				g.rod(pa, w + Vector3(-0.66, 1.75, 0), 0.022, C_NOIR, METAL)
				last = w + Vector3(-0.66, 1.75, 0)
			g.rod(last, p, 0.022, C_NOIR, METAL)
			last = p
		g.rod(w + Vector3(0, 2.2, 0), w + Vector3(0, 1.45, 0), 0.01, Color(0.4, 0.34, 0.24), BOIS, 3)
		g.lathe(w + Vector3(0, 1.12, 0), [Vector2(0.11, 0), Vector2(0.15, 0.3), Vector2(0.13, 0.3), Vector2(0.1, 0.03)], 10, Color(0.42, 0.44, 0.45), METAL)
	# mât de signaux haubané
	var mt := Vector3(-11.8, 0, 3.6)
	g.dirt = 0.1
	g.rod(mt, mt + Vector3.UP * 8.6, 0.085, C_PEINT, BOIS, 8, 0.045)
	g.rod(mt + Vector3(-1.5, 6.3, 0), mt + Vector3(1.5, 6.3, 0), 0.045, C_PEINT, BOIS, 6)
	if g.q > 0:
		return
	for a in 3:
		var t := TAU * a / 3.0 + 0.5
		g.rod(mt + Vector3.UP * 6.4, mt + Vector3(cos(t) * 2.2, 0.0, sin(t) * 2.2), 0.008, C_NOIR, METAL, 3)
	for s in [-1.4, 1.4]:
		g.rod(mt + Vector3(s, 6.3, 0), mt + Vector3(s * 0.12, 1.0, 0.1), 0.006, C_PEINT, BOIS, 3)
	# banc de pierre contre la façade
	var bc := HC + Vector3(2.95, 0, HD + 0.62)
	for s in [-0.55, 0.55]:
		g.box(Basis.IDENTITY, bc + Vector3(s, 0.19, 0), Vector3(0.24, 0.4, 0.34), C_CHAINE, GRANIT, 0.025)
	g.box(Basis.IDENTITY, bc + Vector3(0, 0.45, 0), Vector3(1.6, 0.13, 0.42), C_CHAINE, GRANIT, 0.03)
	# hortensias au pied de la façade abritée
	for p in [Vector3(-3.1, 0, 0.75), Vector3(-5.35, 0, 0.7), Vector3(5.2, 0, 0.75)]:
		_hydrangea(g, HC + Vector3(p.x, 0, HD + p.z), g.rng.randf_range(0.62, 0.8), p.x > 0.0)
	# touffes d'herbe et armérie au pied des murs
	for i in 190:
		var pl := _outline()
		var e := g.rng.randi() % pl.size()
		var a := pl[e].lerp(pl[(e + 1) % pl.size()], g.rng.randf())
		a -= _onorm(pl, e) * g.rng.randf_range(0.5, 1.7)
		if e == 16 or absf(a.x - 0.1) < 1.2 and a.y > 3.0:
			continue
		_tuft(g, Vector3(a.x, 0, a.y), g.rng.randf_range(0.12, 0.34), g.rng.randf() < 0.18)

static func _tuft(g: Geo, p: Vector3, h: float, pink: bool) -> void:
	g.dirt = 0.0
	for i in 5:
		var t := g.rng.randf() * TAU
		var d := Vector3(cos(t), 0, sin(t))
		var s := Vector3.UP.cross(d) * 0.028
		var b := p + d * 0.05
		var col := C_HERBE.lightened(g.rng.randf_range(0.0, 0.2)).lerp(Color(0.6, 0.53, 0.3), g.rng.randf() * 0.5)
		g.tri(b - s, b + s, b + d * h * 0.45 + Vector3.UP * h, d + Vector3.UP * 0.6, col, VERT)
		if pink and i < 3:
			g.box(Basis(Vector3.UP, t), b + d * 0.06 + Vector3.UP * h * 0.9, Vector3(0.05, 0.035, 0.05), Color(0.8, 0.5, 0.64), VERT)

static func _hydrangea(g: Geo, o: Vector3, r: float, pink: bool) -> void:
	g.dirt = 0.0
	# masse intérieure sombre, cachée par les feuilles
	var pr: Array = []
	for i in 5:
		var a := -0.9 + (PI * 0.5 + 0.9) * i / 4.0
		pr.append(Vector2(maxf(cos(a) * r * 0.82, 0.01), r * 0.7 + sin(a) * r * 0.6))
	g.lathe(o, pr, 8, Color(0.17, 0.24, 0.10), VERT, true)
	for i in 300:
		var t := g.rng.randf() * TAU
		var e := asin(g.rng.randf_range(-0.8, 1.0))
		var d := Vector3(cos(t) * cos(e), sin(e) * 0.85, sin(t) * cos(e))
		var p := o + Vector3.UP * r * 0.72 + d * r * g.rng.randf_range(0.82, 1.0)
		if p.y < 0.03:
			continue
		var nn := (d + Vector3(g.rng.randf_range(-0.4, 0.4), g.rng.randf_range(0.0, 0.7), g.rng.randf_range(-0.4, 0.4))).normalized()
		var x := nn.cross(Vector3(g.rng.randf_range(-1, 1), 0.3, g.rng.randf_range(-1, 1))).normalized()
		var y := nn.cross(x)
		var l := g.rng.randf_range(0.075, 0.11)
		g.quad(p - x * l, p + y * l * 0.6, p + x * l, p - y * l * 0.6, nn, Color(0.29, 0.40, 0.17).lightened(g.rng.randf_range(0, 0.14)), VERT)
	for i in 17:
		var t := i * 2.399
		var e := asin(g.rng.randf_range(0.0, 1.0))
		var d := Vector3(cos(t) * cos(e), sin(e) * 0.85, sin(t) * cos(e))
		var p := o + Vector3.UP * r * 0.74 + d * r * 1.0
		var col := (Color(0.78, 0.50, 0.62) if pink else Color(0.50, 0.55, 0.78)).lerp(Color(0.74, 0.67, 0.76), g.rng.randf() * 0.4)
		var fl: Array = []
		for k in 5:
			var a := -PI * 0.4 + PI * 0.9 * k / 4.0
			fl.append(Vector2(maxf(cos(a) * 0.095, 0.004), sin(a) * 0.075))
		g.lathe(p, fl, 7, col, VERT)

# ------------------------------------------------------------------ matériaux, assemblage

static func _tex(name: String) -> Texture2D:
	return load(TEX + name) as Texture2D

static func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/phare_p3.gdshader")
	for p in [["gr_a", "granit_a.jpg"], ["gr_n", "granit_n.jpg"], ["mo_a", "moellon_a.jpg"], ["mo_n", "moellon_n.jpg"], ["ar_a", "ardoise_a.jpg"], ["ar_n", "ardoise_n.jpg"]]:
		m.set_shader_parameter(p[0], _tex(p[1]))
	return m

static func _lod(root: Node3D, m: Mesh, lod: int, prefix := "") -> void:
	var mi := MeshInstance3D.new()
	mi.name = "%sLOD%d" % [prefix, lod]
	mi.mesh = m
	mi.visibility_range_begin = [0.0, LOD_1, LOD_2][lod]
	mi.visibility_range_end = [LOD_1, LOD_2, FAR][lod]
	mi.visibility_range_begin_margin = 8.0 if lod > 0 else 0.0
	mi.visibility_range_end_margin = 8.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

static func geo(seed: int, lod: int) -> Geo:
	var g := Geo.new()
	g.q = lod
	g.rng.seed = seed * 7919 + 303
	for f in [_tower, _house, _annexes, _terrace]:
		var n0 := g.idx.size()
		f.call(g)
		if OS.has_environment("P3_STATS"):
			print("    q", lod, " ", f.get_method(), " ", (g.idx.size() - n0) / 3)
	return g

## Le lieu complet : 3 niveaux de détail, lanterne, feu automatique la nuit.
static func build(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "PhareP3"
	var mat := _material()
	for l in 3:
		_lod(root, geo(seed, l).mesh(mat, true), l)
	_light(root, mat)
	return root

static func _light(root: Node3D, mat: ShaderMaterial) -> void:
	var opt := ShaderMaterial.new()
	opt.shader = load("res://shaders/phare_p3_optique.gdshader")
	# vitrage fixe
	var g := Geo.new()
	for i in 12:
		var t0 := TAU * i / 12.0
		var t1 := TAU * (i + 1) / 12.0
		var a := Vector3(cos(t0), 0, sin(t0)) * 1.25 + TOWER
		var b := Vector3(cos(t1), 0, sin(t1)) * 1.25 + TOWER
		g.quad(a + Vector3.UP * 16.2, b + Vector3.UP * 16.2, b + Vector3.UP * 17.65, a + Vector3.UP * 17.65, a + b - TOWER * 2.0, Color.BLACK, GRANIT)
	var glass := MeshInstance3D.new()
	glass.name = "Verriere"
	glass.mesh = g.mesh(opt, true)
	glass.visibility_range_end = 700.0
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glass)
	# optique tournante : deux panneaux de Fresnel à anneaux
	var feu: Node3D = FEU.new()
	feu.name = "Feu"
	feu.position = FOCAL
	feu.rotation.y = 0.6
	root.add_child(feu)
	var o := Geo.new()
	for s in [-1.0, 1.0]:
		var bs := Basis(Vector3(1, 0, 0) * s, PI * 0.5)
		var rr := [0.0, 0.13, 0.13, 0.21, 0.21, 0.29, 0.29, 0.37, 0.37, 0.44]
		var zz := [0.36, 0.31, 0.35, 0.28, 0.32, 0.24, 0.28, 0.19, 0.23, 0.12]
		var tmp := Geo.new()
		var pr: Array = []
		for i in range(rr.size() - 1, -1, -1):
			pr.append(Vector2(rr[i], zz[i]))
		tmp.lathe(Vector3.ZERO, pr, 16, Color(0.6, 0.6, 0.6), VITRE)
		var n0 := o.v.size()
		for i in tmp.v.size():
			var p := bs * tmp.v[i]
			o.v.append(Vector3(p.x, p.y * 1.25, p.z))
			o.n.append(bs * tmp.n[i])
			o.c.append(tmp.c[i])
			o.u.append(tmp.u[i])
			o.u2.append(tmp.u2[i])
		for i in tmp.idx:
			o.idx.append(i + n0)
	var drum: Array = []
	for i in 13:
		var y := -0.52 + 1.04 * i / 12.0
		drum.append(Vector2((0.27 if i % 2 == 0 else 0.235) - 0.22 * pow(absf(y), 2.0), y))
	o.lathe(Vector3.ZERO, drum, 14, Color(0.45, 0.45, 0.45), VITRE)
	var lens := MeshInstance3D.new()
	lens.name = "Optique"
	lens.mesh = o.mesh(opt)
	lens.visibility_range_end = 700.0
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	feu.add_child(lens)
	# faisceau : deux cônes opposés
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/phare_p3_faisceau.gdshader")
	var b := Geo.new()
	for s in [-1.0, 1.0]:
		for i in 14:
			var a0 := TAU * i / 14.0
			var a1 := TAU * (i + 1) / 14.0
			var d0 := Vector3(cos(a0), sin(a0), 0)
			var d1 := Vector3(cos(a1), sin(a1), 0)
			for j in 6:
				var t0 := pow(j / 6.0, 1.6)
				var t1 := pow((j + 1) / 6.0, 1.6)
				var z := Vector3(0, 0, s * 260.0)
				b.quad(d0 * lerpf(0.4, 7.0, t0) + z * t0, d1 * lerpf(0.4, 7.0, t0) + z * t0, d1 * lerpf(0.4, 7.0, t1) + z * t1, d0 * lerpf(0.4, 7.0, t1) + z * t1, d0 + d1, Color.WHITE, GRANIT, [d0, d1, d1, d0], [Vector2(0, t0), Vector2(0, t0), Vector2(0, t1), Vector2(0, t1)])
	var beam := MeshInstance3D.new()
	beam.name = "Faisceau"
	beam.mesh = b.mesh(bm)
	beam.visibility_range_end = 5000.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.visible = false
	feu.add_child(beam)
	var hm := ShaderMaterial.new()
	hm.shader = load("res://shaders/phare_p3_halo.gdshader")
	hm.render_priority = 1
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	qm.material = hm
	var halo := MeshInstance3D.new()
	halo.name = "Eclat"
	halo.mesh = qm
	halo.custom_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.visible = false
	feu.add_child(halo)
	feu.mats = [mat, opt, bm, hm] as Array[ShaderMaterial]
	feu.beams = [beam, halo] as Array[Node3D]

## Ce que la planche peut toucher, repère local (x, z) : [a, b, demi_largeur, hauteur_du_dessus, message].
static func obstacles() -> Array:
	var msg := "Touché le phare"
	var l := [
		[Vector2(TOWER.x, TOWER.z), Vector2(TOWER.x + 0.01, TOWER.z), 4.6, HEIGHT, msg],
		[Vector2(HC.x - HL + 1.5, HC.z), Vector2(HC.x + HL + 1.0, HC.z), 3.5, RIDGE + 0.3, "Touché la maison du gardien"],
		[Vector2(-8.4, -4.4), Vector2(-8.4, 3.0), 7.3, 1.2, msg],
		[Vector2(-4.0, -4.0), Vector2(8.6, -4.0), 7.2, 1.2, msg],
		[Vector2(-6.0, 4.5), Vector2(8.6, 4.5), 7.2, 1.2, msg],
	]
	for e in l:
		e[0] = -e[0]
		e[1] = -e[1]
	return l

# ------------------------------------------------------------------ cale d'accostage (option, posée au rivage)

## Cale et petit quai de granit. Origine : haut de la cale, au bord de l'eau ; y 0 = niveau de la mer ;
## la cale descend vers -Z, le quai longe son côté +X, l'escalier part vers +Z.
static func build_cale(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "PhareP3Cale"
	var mat := _material()
	for l in 3:
		var g := Geo.new()
		g.q = l
		g.rng.seed = seed * 7919 + 77
		_cale(g)
		_lod(root, g.mesh(mat), l, "Cale")
	return root

static func obstacles_cale() -> Array:
	return [
		[Vector2(0, 2.0), Vector2(0, -9.0), 2.3, 1.0, "Touché la cale"],
		[Vector2(3.55, 4.0), Vector2(3.55, -11.4), 1.4, 2.2, "Touché le quai"],
	]

static func _cale(g: Geo) -> void:
	g.dirt = 0.4
	var yq := 2.0       # dessus du quai
	var z0 := 4.0
	var z1 := -12.6
	# plan incliné pavé : de +1,9 m à -2,2 m sur 18 m
	var ln := 18.0
	var y_at := func(z: float) -> float: return 1.9 - (z0 - z) / ln * 4.1
	var bs := Basis(Vector3.RIGHT, -atan(4.1 / ln))
	if g.q == 0:
		var nr := 30
		for i in nr:
			var z := z0 - ln * (i + 0.5) / nr
			var x := -2.2
			while x < 2.15:
				var wd := minf(g.rng.randf_range(0.6, 1.2), 2.2 - x)
				if 2.2 - x - wd < 0.35:
					wd = 2.2 - x
				g.rid = g.rng.randf()
				g.box(bs, Vector3(x + wd * 0.5, y_at.call(z) - 0.2 + g.rng.randf_range(-0.012, 0.012), z), Vector3(wd - 0.03, 0.4, ln / nr - 0.03), C_TOUR[g.rng.randi() % 10], GRANIT, 0.03, false)
				x += wd
	g.quad(Vector3(-2.2, y_at.call(z0) - 0.04, z0), Vector3(2.2, y_at.call(z0) - 0.04, z0), Vector3(2.2, y_at.call(z0 - ln) - 0.04, z0 - ln), Vector3(-2.2, y_at.call(z0 - ln) - 0.04, z0 - ln), Vector3.UP, C_JOINT if g.q == 0 else C_TOUR[0], GRANIT)
	g.quad(Vector3(-2.2, y_at.call(z0) - 0.04, z0), Vector3(-2.2, y_at.call(z0 - ln) - 0.04, z0 - ln), Vector3(-2.5, -5, z0 - ln), Vector3(-2.5, -5, z0), Vector3.LEFT, C_MUR, MOELLON)
	g.quad(Vector3(-2.2, y_at.call(z0 - ln) - 0.04, z0 - ln), Vector3(2.2, y_at.call(z0 - ln) - 0.04, z0 - ln), Vector3(2.2, -5, z0 - ln), Vector3(-2.2, -5, z0 - ln), Vector3.FORWARD, C_MUR, MOELLON)
	# quai : parements appareillés, couronnement de grosses dalles
	var qx := 3.55
	var hl := (z0 - z1) * 0.5
	var cz := (z0 + z1) * 0.5
	for f in 4:
		var n: Vector3 = [Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 0, 1)][f]
		var hw := hl if f % 2 == 0 else 1.35
		var of := 1.35 if f % 2 == 0 else hl
		var w := Wall.new(Vector3(qx, 0, cz), n, hw + 0.25, hw, of + 0.25, of, -5.0, yq - 0.3)
		if g.q == 0:
			_ashlar(g, w, [-1.2, -0.7, -0.2, 0.28, 0.75, 1.22, yq - 0.3], [], C_TOUR, C_CHAINE, GRANIT, 0.6, 1.3, f)
			g.quad(w.at(-w.hw(-1.2), -1.2, -0.03), w.at(w.hw(-1.2), -1.2, -0.03), w.at(hw, yq - 0.3, -0.03), w.at(-hw, yq - 0.3, -0.03), n, C_JOINT, GRANIT)
			g.quad(w.at(-w.hw(-5), -5), w.at(w.hw(-5), -5), w.at(w.hw(-1.2), -1.2), w.at(-w.hw(-1.2), -1.2), n, C_MUR, MOELLON)
		else:
			g.quad(w.at(-w.hw(-5), -5), w.at(w.hw(-5), -5), w.at(hw, yq - 0.3), w.at(-hw, yq - 0.3), n, C_TOUR[0], GRANIT)
	if g.q == 0:
		for i in 17:
			for s in [-0.72, 0.72]:
				g.rid = g.rng.randf()
				g.box(Basis.IDENTITY, Vector3(qx + s, yq - 0.15 + g.rng.randf_range(-0.01, 0.01), z1 + (i + 0.5) * (z0 - z1) / 17.0), Vector3(1.41, 0.32, (z0 - z1) / 17.0 - 0.02), C_CHAINE.darkened(g.rng.randf_range(0, 0.18)), GRANIT, 0.035)
	else:
		g.box(Basis.IDENTITY, Vector3(qx, yq - 0.15, cz), Vector3(2.9, 0.32, hl * 2.0), C_CHAINE, GRANIT)
	if g.q == 2:
		return
	# bollards de fonte, échelle, anneaux, potence de levage
	for z in [-11.2, -5.0, 1.2]:
		g.lathe(Vector3(qx + 0.95, yq, z), [Vector2(0.17, 0), Vector2(0.13, 0.08), Vector2(0.11, 0.3), Vector2(0.18, 0.38), Vector2(0.18, 0.44), Vector2(0.01, 0.5)], 12 if g.q == 0 else 5, Color(0.12, 0.1, 0.09), METAL, true)
	if g.q == 0:
		for s in [-0.2, 0.2]:
			g.rod(Vector3(qx + 1.62, yq + 0.1, -8.0 + s), Vector3(qx + 1.72, -1.8, -8.0 + s), 0.028, Color(0.3, 0.16, 0.1), METAL, 6)
		for i in 7:
			g.rod(Vector3(qx + 1.63, yq - 0.15 - i * 0.28, -8.2), Vector3(qx + 1.63, yq - 0.15 - i * 0.28, -7.8), 0.018, Color(0.3, 0.16, 0.1), METAL, 5)
	var dv := Vector3(qx - 0.2, yq, -9.6)
	g.rod(dv, dv + Vector3.UP * 2.7, 0.085, Color(0.2, 0.2, 0.2), METAL, 8)
	g.rod(dv + Vector3.UP * 2.55, dv + Vector3(2.3, 3.15, 0), 0.06, Color(0.2, 0.2, 0.2), METAL, 6)
	g.rod(dv + Vector3.UP * 1.2, dv + Vector3(1.35, 2.85, 0), 0.04, Color(0.2, 0.2, 0.2), METAL, 6)
	g.rod(dv + Vector3(2.25, 3.1, 0), dv + Vector3(2.25, 1.5, 0), 0.012, C_NOIR, METAL, 3)
	# escalier vers la terre
	for i in (14 if g.q == 0 else 4):
		var k := 14.0 if g.q == 0 else 4.0
		var hh := 2.6 / k
		g.rid = g.rng.randf()
		g.box(Basis(Vector3.UP, g.rng.randf_range(-0.012, 0.012)), Vector3(qx, yq + hh * (i + 1) - 2.75, z0 + 0.1 + (i + 0.5) * 4.6 / k), Vector3(1.8, 5.5, 4.6 / k + 0.08), C_CHAINE.darkened(g.rng.randf_range(0, 0.18)), GRANIT, 0.03, false)
