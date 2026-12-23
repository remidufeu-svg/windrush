extends RefCounted
## Map Bretagne : digue et port principal, port de l'ile, pont de pierre detruit.
## Metres, y 0 = niveau de la mer, -Z = nord. Origine de build() = centre du port principal,
## a poser en (-400, 0, 1000). Pierres du premier plan en vraie geometrie, murs simples au loin.

const FOOTPRINT := Vector2(384, 260)     # port principal seul
const FOUNDATION := 14.0                 # la digue descend jusqu'au fond (12,9 m au musoir)
const PORT1 := Vector2(-400, 1000)
const PORT2 := Vector2(1740, 540)
const PONT := Vector2(-102, 963)
const DECK1 := 3.4                       # dessus des quais : caler le terrain derriere a 3,3
const DECK2 := 2.7
const R_NEAR := 60.0                    # pierres une a une en deca
const R_FAR := 900.0                     # au-dela : volumes simples
const CELL := 40.0

const DIGUE1 := [Vector2(-192, -72), Vector2(-80, -128), Vector2(32, -128), Vector2(56, -116)]
const QUAI1 := [Vector2(-180, -72), Vector2(-160, -56), Vector2(-160, 80), Vector2(-32, 108), Vector2(104, 108)]
const FEU_ROUGE1 := Vector2(186, -30)    # pile isolee, cote est de l'entree
const DIGUE2 := [Vector2(-76, -68), Vector2(-100, -12), Vector2(-72, 40)]
const QUAI2 := [Vector2(88, 32), Vector2(84, -36), Vector2(12, -68), Vector2(-76, -68)]
const PONT_AXE := [Vector2(-58, 54.6), Vector2(58, -55)]
# ouvertures du pont [debut, fin] le long de l'axe
const ARCHES := [[-70.4, -60.4], [-56.8, -45.3], [-41.7, -28.7], [-25.1, -11.1], [-7.5, 7.5], [11.1, 25.1], [28.7, 41.7], [45.3, 56.8], [60.4, 70.4]]
const SPRING := 0.6                      # naissance des arcs
# profil de la ruine : hauteur restante le long de l'axe (99 = tablier entier, -9 = rien)
const RUINE := [-90, 99, -38.6, 99, -38.3, 8.5, -36.8, 7.6, -35.3, 6.7, -34.9, -9, -31.2, -9, -30.9, 3.0, -28.6, 5.1, -26.6, 4.4, -23.9, 3.0, -23.6, -9,
	-12.0, -9, -11.7, 1.1, -9.6, 2.5, -7.1, 1.5, -6.8, -9, 6.6, -9, 7.0, 0.9, 9.0, 1.7, 11.5, 0.8, 11.8, -9, 22.6, -9, 22.9, 5.2, 24.6, 7.0, 27.3, 6.5, 31.0, 4.9, 31.3, -9,
	38.8, -9, 39.1, 5.6, 41.5, 7.7, 44.8, 7.9, 46.5, 7.3, 56.0, 7.3, 57.6, 7.6, 59.0, 8.0, 59.8, 99, 90, 99]
const LARG := 3.0                        # demi-largeur du pont

const GRIS := Color(0.5, 0.49, 0.47)

# ---------------------------------------------------------------- tampon de maillage
class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var i := PackedInt32Array()
	func add(p: Vector3, nn: Vector3, col: Color, uv: Vector2, k: float, k2 := 0.0) -> int:
		v.append(p); n.append(nn); c.append(col); u.append(uv); u2.append(Vector2(k, k2))
		return v.size() - 1
	func tri(a: int, b: int, d: int, nn: Vector3) -> void:
		var x := (v[b] - v[a]).cross(v[d] - v[a])
		if x.length_squared() < 1e-10:
			return
		i.append(a)
		if x.dot(nn) > 0.0:
			i.append(d); i.append(b)
		else:
			i.append(b); i.append(d)
	func quad(p: Array, nn: Vector3, col: Color, uv: Array, k: float, k2 := 0.0) -> void:
		var o := v.size()
		for q in 4:
			add(p[q], nn, col, uv[q], k, k2)
		tri(o, o + 1, o + 2, nn)
		tri(o, o + 2, o + 3, nn)
	func mesh(mat: Material) -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_TEX_UV2] = u2; a[Mesh.ARRAY_INDEX] = i
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, mat)
		return m

# ---------------------------------------------------------------- un site = des cellules de 40 m
class Site:
	var near := {}
	var far := {}
	var all := {}
	var low := Buf.new()
	var rng := RandomNumberGenerator.new()
	func key(p: Vector3) -> Vector2i:
		return Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	func b(d: Dictionary, p: Vector3) -> Buf:
		var k := key(p)
		if not d.has(k):
			d[k] = Buf.new()
		return d[k]
	func r(a: float, z: float) -> float:
		return rng.randf_range(a, z)
	func stone_tint(k := 1.0) -> Color:
		var g := r(0.4, 0.6) * k
		var t := rng.randf()
		if t < 0.14:
			return Color(g * 1.12, g * 1.0, g * 0.84)      # ocre
		if t < 0.26:
			return Color(g * 1.1, g * 0.96, g * 0.93)      # rose
		if t < 0.36:
			return Color(g * 0.72, g * 0.74, g * 0.77)     # sombre
		return Color(g, g * 0.99, g * 0.96)

	## Une pierre de parement : 4 coins sur la face, joint creux, faces bombees (10 triangles)
	func cell(p: Array, nn: Vector3, tint: Color, k := 0.0, rel := 1.0, buf: Buf = null, plein := 0) -> void:
		var ce: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25
		var bf := buf if buf else b(near, ce)
		var o := bf.v.size()
		var mort := tint * 0.6
		var tu := Vector2(rng.randf(), rng.randf()) * 40.0
		var out := r(-0.012, 0.05) * rel
		var tilt := Vector3(r(-1, 1), r(-1, 1), r(-1, 1)) * 0.05
		for q in 4:
			var a: Vector3 = p[q]
			var e1: Vector3 = p[(q + 1) % 4] - a
			var e2: Vector3 = p[(q + 3) % 4] - a
			var l1 := e1.length()
			var l2 := e2.length()
			var d1 := e1 / maxf(l1, 0.001)
			var d2 := e2 / maxf(l2, 0.001)
			bf.add(a - nn * (0.0 if plein & (1 << q) else 0.05), (nn - (d1 + d2) * 0.75).normalized(), mort, tu, k)
			bf.add(a + d1 * minf(r(0.04, 0.1), l1 * 0.3) + d2 * minf(r(0.035, 0.085), l2 * 0.3) + nn * (out + r(-0.012, 0.012)), (nn + tilt).normalized(), tint, tu, k)
		for q in 4:
			var q2 := (q + 1) % 4
			bf.tri(o + q * 2, o + q2 * 2, o + q2 * 2 + 1, nn)
			bf.tri(o + q * 2, o + q2 * 2 + 1, o + q * 2 + 1, nn)
		bf.tri(o + 1, o + 3, o + 5, nn)
		bf.tri(o + 1, o + 5, o + 7, nn)

	## Trou laisse par une pierre partie
	func hole(p: Array, nn: Vector3) -> void:
		var ce: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25
		var bf := b(near, ce)
		var d := nn * r(0.3, 0.5)
		var u0 := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		bf.quad([p[0] - d, p[1] - d, p[2] - d, p[3] - d], nn, Color(0.2, 0.19, 0.17), u0, 3)
		for q in 4:
			var a: Vector3 = p[q]
			var z: Vector3 = p[(q + 1) % 4]
			bf.quad([a - nn * 0.05, z - nn * 0.05, z - d, a - d], (ce - (a + z) * 0.5).normalized(), Color(0.27, 0.26, 0.24), u0, 3)

	## Bloc a 8 coins (bits x y z), aretes chanfreinees. mask : bit = face a ne pas faire (x- x+ y- y+ z- z+)
	func block(c: Array, e: float, tint: Color, k := 0.0, mask := 0, d: Dictionary = near) -> void:
		var ce := Vector3.ZERO
		for q in 8:
			ce += c[q]
		ce /= 8.0
		var bf := b(d, ce)
		var ax := []
		for q in 8:
			var t := []
			for j in 3:
				var w: Vector3 = c[q ^ (1 << j)] - c[q]
				var l := w.length()
				t.append(w / maxf(l, 0.001) * minf(e, l * 0.22))
			ax.append(t)
		var edge := Color(tint.r * 0.86, tint.g * 0.86, tint.b * 0.86)
		var tu := Vector2(rng.randf(), rng.randf()) * 40.0
		for f in 6:
			if mask & (1 << f):
				continue
			var j := f >> 1
			var side := (f & 1) << j
			var a := 1 << ((j + 1) % 3)
			var z := 1 << ((j + 2) % 3)
			var idx := [side, side | a, side | a | z, side | z]
			var nn: Vector3 = (c[idx[1]] - c[idx[0]]).cross(c[idx[3]] - c[idx[0]]).normalized()
			if nn.dot((c[idx[0]] + c[idx[2]]) * 0.5 - ce) < 0.0:
				nn = -nn
			var o := bf.v.size()
			for q in idx:
				var rim: Vector3 = c[q]
				var nr := nn
				for m in 3:
					# face voisine absente : le chanfrein ne rentre pas (evite le jour entre deux blocs)
					var gone: bool = (mask & (1 << (m * 2 + ((q >> m) & 1)))) != 0
					if not gone:
						rim += ax[q][m]
					if m != j and not gone:
						nr -= ax[q][m].normalized() * 0.8
				bf.add(rim, nr.normalized(), edge, tu if k == 0.0 else _uv(rim, nn), k)
				var inn: Vector3 = c[q] + ax[q][(j + 1) % 3] * 2.0 + ax[q][(j + 2) % 3] * 2.0
				bf.add(inn, nn, tint, tu if k == 0.0 else _uv(inn, nn), k)
			for q in 4:
				var q2 := (q + 1) % 4
				bf.tri(o + q * 2, o + q2 * 2, o + q2 * 2 + 1, nn)
				bf.tri(o + q * 2, o + q2 * 2 + 1, o + q * 2 + 1, nn)
			bf.tri(o + 1, o + 3, o + 5, nn)
			bf.tri(o + 1, o + 5, o + 7, nn)

	func _uv(p: Vector3, nn: Vector3) -> Vector2:
		if absf(nn.y) > 0.7:
			return Vector2(p.x, p.z)
		return Vector2(p.x * absf(nn.z) + p.z * absf(nn.x), p.y)

	## Boite simple orientee : centre, demi-tailles, base
	func box(ce: Vector3, h: Vector3, ba: Basis, tint: Color, k: float, e := 0.02, d: Dictionary = near, mask := 0) -> void:
		var c := []
		for q in 8:
			c.append(ce + ba * Vector3(h.x if q & 1 else -h.x, h.y if q & 2 else -h.y, h.z if q & 4 else -h.z))
		block(c, e, tint, k, mask, d)

	## Planche ou petit objet : boite nue, 12 triangles
	func slab(ce: Vector3, h: Vector3, ba: Basis, tint: Color, k: float) -> void:
		var bf := b(near, ce)
		for j in 3:
			for sg in [-1.0, 1.0]:
				var nn := Vector3.ZERO
				nn[j] = sg
				var u := Vector3.ZERO
				u[(j + 1) % 3] = h[(j + 1) % 3]
				var w := Vector3.ZERO
				w[(j + 2) % 3] = h[(j + 2) % 3]
				var o := nn * h[j]
				bf.quad([ce + ba * (o - u - w), ce + ba * (o + u - w), ce + ba * (o + u + w), ce + ba * (o - u + w)], ba * nn, tint, [Vector2(0, 0), Vector2(0.1, 0), Vector2(0.1, 0.5), Vector2(0, 0.5)], k)

	## Rocher ou bloc tombe : boite aux coins tordus
	func boulder(ce: Vector3, h: Vector3, jit: float, tint: Color, d: Dictionary = near) -> void:
		var ba := Basis(Vector3(r(-1, 1), r(-0.6, 0.6), r(-1, 1)).normalized(), r(-0.6, 0.6)) * Basis(Vector3.UP, r(0, TAU))
		var c := []
		for q in 8:
			c.append(ce + ba * (Vector3(h.x if q & 1 else -h.x, h.y if q & 2 else -h.y, h.z if q & 4 else -h.z) * Vector3(r(1 - jit, 1 + jit * 0.3), r(1 - jit, 1 + jit * 0.3), r(1 - jit, 1 + jit * 0.3))))
		block(c, minf(h.x, h.y) * 0.16, tint, 0.0, 0, d)
		raw(c, tint)

	## Version lointaine d'un bloc : 6 faces nues
	func raw(c: Array, tint: Color) -> void:
		var ce := Vector3.ZERO
		for q in 8:
			ce += c[q]
		ce /= 8.0
		var bf := b(far, ce)
		var tu := Vector2(rng.randf(), rng.randf()) * 40.0
		for f in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
			var nn: Vector3 = (c[f[1]] - c[f[0]]).cross(c[f[3]] - c[f[0]]).normalized()
			if nn.dot((c[f[0]] + c[f[2]]) * 0.5 - ce) < 0.0:
				nn = -nn
			bf.quad([c[f[0]], c[f[1]], c[f[2]], c[f[3]]], nn, tint, [tu, tu, tu, tu], 0)

	## Revolution autour d'un axe vertical : profil [r, y, r, y...]
	func lathe(ce: Vector3, prof: Array, seg: int, tint: Color, k: float, d: Dictionary = near, k2 := 0.0, smooth := true) -> void:
		var bf := b(d, ce)
		for j in range(0, prof.size() - 2, 2):
			var r0: float = prof[j]
			var y0: float = prof[j + 1]
			var r1: float = prof[j + 2]
			var y1: float = prof[j + 3]
			var sl := Vector2(y1 - y0, r0 - r1).normalized()
			if sl == Vector2.ZERO:
				continue
			for s in seg:
				var a0 := TAU * s / seg
				var a1 := TAU * (s + 1) / seg
				var am := (a0 + a1) * 0.5
				var p := [ce + Vector3(cos(a0) * r0, y0, sin(a0) * r0), ce + Vector3(cos(a1) * r0, y0, sin(a1) * r0), ce + Vector3(cos(a1) * r1, y1, sin(a1) * r1), ce + Vector3(cos(a0) * r1, y1, sin(a0) * r1)]
				var o := bf.v.size()
				for q in 4:
					var aa: float = am if not smooth else (a0 if q == 0 or q == 3 else a1)
					bf.add(p[q], Vector3(cos(aa) * sl.x, sl.y, sin(aa) * sl.x), tint, Vector2(aa * maxf(r0, r1), y0 if q < 2 else y1), k, k2)
				var nn := Vector3(cos(am) * sl.x, sl.y, sin(am) * sl.x)
				bf.tri(o, o + 1, o + 2, nn)
				bf.tri(o, o + 2, o + 3, nn)

	## Tube entre deux points
	func tube(a: Vector3, z: Vector3, rad: float, seg: int, tint: Color, k: float, d: Dictionary = near) -> void:
		var bf := b(d, (a + z) * 0.5)
		var ax := (z - a).normalized()
		var s1 := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
		var s2 := ax.cross(s1)
		var l := (z - a).length()
		for s in seg:
			var d0 := s1 * cos(TAU * s / seg) + s2 * sin(TAU * s / seg)
			var d1 := s1 * cos(TAU * (s + 1) / seg) + s2 * sin(TAU * (s + 1) / seg)
			var o := bf.v.size()
			bf.add(a + d0 * rad, d0, tint, Vector2(0, 0), k)
			bf.add(a + d1 * rad, d1, tint, Vector2(0.1, 0), k)
			bf.add(z + d1 * rad, d1, tint, Vector2(0.1, l), k)
			bf.add(z + d0 * rad, d0, tint, Vector2(0, l), k)
			bf.tri(o, o + 1, o + 2, d0 + d1)
			bf.tri(o, o + 2, o + 3, d0 + d1)

	## Tore (pneu, anneau) d'axe nn
	func torus(ce: Vector3, nn: Vector3, ra: float, rb: float, sa: int, sb: int, tint: Color, k: float) -> void:
		var bf := b(near, ce)
		var s1 := nn.cross(Vector3.UP if absf(nn.y) < 0.9 else Vector3.RIGHT).normalized()
		var s2 := nn.cross(s1)
		var o := bf.v.size()
		for i in sa:
			var d := s1 * cos(TAU * i / sa) + s2 * sin(TAU * i / sa)
			for j in sb:
				var m := d * cos(TAU * j / sb) + nn * sin(TAU * j / sb)
				bf.add(ce + d * ra + m * rb, m, tint, Vector2.ZERO, k)
		for i in sa:
			for j in sb:
				var a := o + i * sb + j
				var z := o + ((i + 1) % sa) * sb + j
				var a2 := o + i * sb + (j + 1) % sb
				var z2 := o + ((i + 1) % sa) * sb + (j + 1) % sb
				var m := bf.n[a] + bf.n[z2]
				bf.tri(a, z, z2, m)
				bf.tri(a, z2, a2, m)

	func node(nm: String, mat: Material) -> Node3D:
		var root := Node3D.new()
		root.name = nm
		var keys := {}
		for d in [near, far, all]:
			for k in d:
				keys[k] = true
		for k in keys:
			var bb := AABB(Vector3(k.x * CELL - 6, -FOUNDATION, k.y * CELL - 6), Vector3(CELL + 12, FOUNDATION + 13, CELL + 12))
			for q in [["pres", near, 0.0, R_NEAR], ["loin", far, R_NEAR, R_FAR + 180.0], ["sol", all, 0.0, R_FAR + 180.0]]:
				if not q[1].has(k) or q[1][k].i.is_empty():
					continue
				var mi := _mi(q[1][k], mat, "%s_%d_%d" % [q[0], k.x, k.y])
				mi.custom_aabb = bb
				mi.visibility_range_begin = q[2]
				mi.visibility_range_end = q[3]
				# marges a 0 : avec une marge, un saut de camera dans la zone n'affiche aucun des deux niveaux
				root.add_child(mi)
		if not low.i.is_empty():
			# un seul volume par site : les cellules tiennent 180 m de plus, donc jamais de trou au passage
			var ml := _mi(low, mat, "tres_loin")
			ml.visibility_range_begin = R_FAR
			ml.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(ml)
		return root

	func _mi(bf: Buf, mat: Material, nm: String) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = bf.mesh(mat)
		return mi

# ---------------------------------------------------------------- outils de trace
static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

static func _left(d: Vector2) -> Vector2:
	return Vector2(d.y, -d.x)

## vecteurs d'onglet (vers la gauche du trace), longueur 1/cos
static func _miters(pts: Array) -> Array:
	var out := []
	for i in pts.size():
		var a: Vector2 = (pts[i] - pts[i - 1]).normalized() if i > 0 else Vector2.ZERO
		var b: Vector2 = (pts[i + 1] - pts[i]).normalized() if i < pts.size() - 1 else a
		if i == 0:
			a = b
		var m := (_left(a) + _left(b)).normalized()
		out.append(m / maxf(m.dot(_left(b)), 0.35))
	return out

static func _offset(pts: Array, d: float) -> Array:
	var m := _miters(pts)
	var out := []
	for i in pts.size():
		out.append(pts[i] + m[i] * d)
	return out

## Distances ou le segment change de cellule (0 et L compris) : pres et loin se coupent au meme endroit
static func _cuts(a: Vector2, z: Vector2) -> Array:
	var L := a.distance_to(z)
	var out := [0.0]
	for k in 2:
		var lo := minf(a[k], z[k])
		var hi := maxf(a[k], z[k])
		for q in range(ceili(lo / CELL), floori(hi / CELL) + 1):
			var t := (q * CELL - a[k]) / (z[k] - a[k]) if absf(z[k] - a[k]) > 0.01 else 0.0
			if t * L > 0.05 and t * L < L - 0.05:
				out.append(t * L)
	out.append(L)
	out.sort()
	return out

## Mur en pierres le long d'une ligne ; dehors = gauche du trace. y1 : hauteur, ou tableau (une par point)
static func _wall(S: Site, pts: Array, y1, opt := {}) -> void:
	var y_vis: float = opt.get("vis", -0.9)
	var y0: float = opt.get("bas", -FOUNDATION)
	var bat: float = opt.get("fruit", 0.08)
	var k: float = opt.get("k", 0.0)
	var col = opt.get("col", null)
	var trous: float = opt.get("trous", 0.012)
	var tops := []
	var ymax := -99.0
	for i in pts.size():
		var y: float = y1[i] if y1 is Array else y1
		tops.append(y)
		ymax = maxf(ymax, y)
	var mt := _miters(pts)
	var ys := [ymax]
	while ys[-1] > y_vis:
		ys.append(ys[-1] - S.r(0.4, 0.62))
	var run := 0.0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var z: Vector2 = pts[i + 1]
		var L := a.distance_to(z)
		if L < 0.05:
			continue
		var n2 := _left((z - a) / L)
		var nn := Vector3(n2.x, bat, n2.y).normalized()
		var P := func(x: float, y: float) -> Vector3:
			var t := x / L
			return _v3(a.lerp(z, t) + mt[i].lerp(mt[i + 1], t) * bat * (ymax - y), y)
		var T := func(x: float) -> float:
			return lerpf(tops[i], tops[i + 1], x / L)
		for j in ys.size() - 1:
			var yh: float = ys[j]
			var yl: float = ys[j + 1]
			var x := 0.0
			while x < L - 0.001:
				var w := S.r(0.62, 1.55)
				if x + w > L - 0.5:
					w = L - x
				var ta: float = minf(yh, T.call(x))
				var tb: float = minf(yh, T.call(x + w))
				if maxf(ta, tb) > yl + 0.06:
					ta = maxf(ta, yl)
					tb = maxf(tb, yl)
					var p := [P.call(x, yl), P.call(x + w, yl), P.call(x + w, tb), P.call(x, ta)]
					var pl := (9 if x < 0.001 else 0) | (6 if x + w > L - 0.001 else 0)
					if S.rng.randf() < trous and pl == 0 and j > 0 and yl > 0.3 and ta == tb:
						S.hole(p, nn)
					elif k == 0.0:
						S.cell(p, nn, S.stone_tint(), 0.0, 1.0, null, pl)
					else:
						S.cell(p, nn, col * S.r(0.93, 1.03), k, 0.5, null, pl)
				x += w
		# sous l'eau, version lointaine, version tres lointaine
		var ylow: float = ys[-1]
		var cuts := _cuts(a, z)
		for s in cuts.size() - 1:
			# 80 cm de recouvrement, 7 cm en retrait : pas de jour entre deux cellules
			var x0 := maxf(cuts[s] - 0.8, 0.0)
			var x1 := minf(cuts[s + 1] + 0.8, L)
			var ret := nn * 0.07
			var uv := func(x: float, y: float) -> Vector2: return Vector2(run + x, y)
			var ta: float = T.call(x0)
			var tb: float = T.call(x1)
			var mid: Vector3 = _v3(a.lerp(z, (cuts[s] + cuts[s + 1]) * 0.5 / L), 0.0)
			if ylow > y0:
				S.b(S.near, mid).quad([P.call(x0, y0), P.call(x1, y0), P.call(x1, minf(ylow, tb)), P.call(x0, minf(ylow, ta))], nn, GRIS, [uv.call(x0, y0), uv.call(x1, y0), uv.call(x1, ylow), uv.call(x0, ylow)], 1)
			S.b(S.far, mid).quad([P.call(x0, y0) - ret, P.call(x1, y0) - ret, P.call(x1, tb) - ret, P.call(x0, ta) - ret], nn, col if k > 0.0 else GRIS, [uv.call(x0, y0), uv.call(x1, y0), uv.call(x1, tb), uv.call(x0, ta)], k if k > 0.0 else 1.0)
		S.low.quad([P.call(0.0, -3.0), P.call(L, -3.0), P.call(L, T.call(L)), P.call(0.0, T.call(0.0))], nn, col if k > 0.0 else GRIS, [Vector2(run, -3), Vector2(run + L, -3), Vector2(run + L, tops[i + 1]), Vector2(run, tops[i])], k if k > 0.0 else 1.0)
		run += L

## Couronnement : longues pierres posees au bord, dessus a y1, debord 7 cm
static func _caps(S: Site, pts: Array, y1, opt := {}) -> void:
	var w: float = opt.get("larg", 0.8)
	var h: float = opt.get("haut", 0.36)
	var over: float = opt.get("debord", 0.07)
	var o := _offset(pts, over)
	var inn := _offset(pts, over - w)
	for i in pts.size() - 1:
		var L: float = o[i].distance_to(o[i + 1])
		var Li: float = maxf(L, 0.01)
		var ya: float = y1[i] if y1 is Array else y1
		var yb: float = y1[i + 1] if y1 is Array else y1
		var x := 0.0
		while x < L - 0.001:
			var s := S.r(1.0, 1.9)
			if x + s > L - 0.7:
				s = L - x
			var t0 := x / Li
			var t1 := (x + s) / Li
			var dy := S.r(-0.025, 0.02)
			var dq := S.r(-0.03, 0.03)
			var y0a := lerpf(ya, yb, t0) + dy
			var y0b := lerpf(ya, yb, t1) + dy + S.r(-0.012, 0.012)
			var oa: Vector2 = o[i].lerp(o[i + 1], t0)
			var ob: Vector2 = o[i].lerp(o[i + 1], t1)
			var ia: Vector2 = inn[i].lerp(inn[i + 1], t0)
			var ib: Vector2 = inn[i].lerp(inn[i + 1], t1)
			var m := (oa - ia).normalized() * dq
			oa += m
			ob += m
			S.block([_v3(ia, y0a - h), _v3(ib, y0b - h), _v3(ia, y0a), _v3(ib, y0b), _v3(oa, y0a - h), _v3(ob, y0b - h), _v3(oa, y0a), _v3(ob, y0b)], S.r(0.03, 0.055), S.stone_tint(1.08), 0.0, 1 | 2 | 16)
			x += s
		var bo := _offset(pts, over - 0.1)
		var bn := _v3(_left((o[i + 1] - o[i]).normalized()), 0)
		var cuts := _cuts(o[i], o[i + 1])
		for q in cuts.size() - 1:
			var ka := maxf(cuts[q] - 1.0, 0.0) / Li
			var kb := minf(cuts[q + 1] + 1.0, L) / Li
			var mid := _v3(o[i].lerp(o[i + 1], (cuts[q] + cuts[q + 1]) * 0.5 / Li), 0)
			var h0 := lerpf(ya, yb, ka)
			var h1 := lerpf(ya, yb, kb)
			for e in [[S.near, bo, 0.09, 0.05, GRIS * 0.5], [S.far, o, 0.03, 0.0, GRIS * 1.08]]:
				var ln: Array = e[1]
				var fa: Vector2 = ln[i].lerp(ln[i + 1], ka)
				var fb: Vector2 = ln[i].lerp(ln[i + 1], kb)
				var bf: Buf = S.b(e[0], mid)
				var dn: float = e[2]
				var uv := [Vector2(ka * L, 0), Vector2(kb * L, 0), Vector2(kb * L, 0.3), Vector2(ka * L, 0.3)]
				bf.quad([_v3(fa, h0 - h - e[3]), _v3(fb, h1 - h - e[3]), _v3(fb, h1 - dn), _v3(fa, h0 - dn)], bn, e[4], uv, 0)
				bf.quad([_v3(inn[i].lerp(inn[i + 1], ka), h0 - dn), _v3(inn[i].lerp(inn[i + 1], kb), h1 - dn), _v3(fb, h1 - dn), _v3(fa, h0 - dn)], Vector3.UP, e[4], uv, 0)

## Dallage entre deux lignes de meme nombre de points
static func _deck(S: Site, A: Array, B: Array, y: float, y2 := -99.0, bombe := 0.05) -> void:
	var yb := y if y2 < -90.0 else y2
	var run := 0.0
	for i in A.size() - 1:
		var L: float = maxf(A[i].distance_to(A[i + 1]), B[i].distance_to(B[i + 1]))
		var nx := maxi(1, roundi(L / 5.0))
		for s in nx:
			for w in 4:
				var p := []
				var uv := []
				for q in [[s, w], [s + 1, w], [s + 1, w + 1], [s, w + 1]]:
					var t: float = float(q[0]) / nx
					var f: float = q[1] / 4.0
					var c: Vector2 = A[i].lerp(A[i + 1], t).lerp(B[i].lerp(B[i + 1], t), f)
					p.append(_v3(c, lerpf(y, yb, f) + sin(f * PI) * bombe + 0.025 * sin(c.x * 0.9) * sin(c.y * 0.8) * sin(f * PI)))
					uv.append(Vector2(run + L * t, f * A[i].distance_to(B[i])))
				S.b(S.all, (p[0] + p[2]) * 0.5).quad(p, Vector3.UP, GRIS, uv, 2)
		S.low.quad([_v3(A[i], y), _v3(A[i + 1], y), _v3(B[i + 1], yb), _v3(B[i], yb)], Vector3.UP, GRIS, [Vector2(run, 0), Vector2(run + L, 0), Vector2(run + L, 8), Vector2(run, 8)], 2)
		run += L

## Muret de protection cote large : parements, chaperon arrondi, quelques breches
static func _parapet(S: Site, pts: Array, y: float, h: float, th: float, breches: float) -> void:
	var inn := _offset(pts, -th)
	for i in pts.size() - 1:
		var L: float = pts[i].distance_to(pts[i + 1])
		var n := maxi(1, roundi(L / 1.35))
		var out := _v3(_left((pts[i + 1] - pts[i]).normalized()), 0)
		var hs := []
		var st := 0
		for s in n:
			if st <= 0 and S.rng.randf() < breches and n > 6:
				st = S.rng.randi_range(2, 4)
			hs.append((0.0 if st == 2 else h * 0.5) if st > 0 else h)
			st -= 1
		for s in n:
			var hh: float = hs[s]
			var t0 := float(s) / n
			var t1 := float(s + 1) / n
			var oa: Vector2 = pts[i].lerp(pts[i + 1], t0)
			var ob: Vector2 = pts[i].lerp(pts[i + 1], t1)
			var ia: Vector2 = inn[i].lerp(inn[i + 1], t0)
			var ib: Vector2 = inn[i].lerp(inn[i + 1], t1)
			var fb: Buf = S.b(S.far, _v3((oa + ob) * 0.5, 0))
			if hh <= 0.0:
				if S.rng.randf() < 0.8:
					S.boulder(_v3(ia.lerp(ib, 0.5) - Vector2(out.x, out.z) * S.r(0.4, 1.3), y + 0.2), Vector3(0.5, 0.26, 0.32), 0.25, S.stone_tint())
				continue
			var j0 := 0.0
			while j0 < hh - 0.01:
				var j1 := minf(j0 + h * 0.5, hh)
				var mid := S.r(0.35, 0.65)
				var om := oa.lerp(ob, mid)
				var im := ia.lerp(ib, mid)
				S.cell([_v3(oa, y + j0), _v3(om, y + j0), _v3(om, y + j1), _v3(oa, y + j1)], out, S.stone_tint())
				S.cell([_v3(om, y + j0), _v3(ob, y + j0), _v3(ob, y + j1), _v3(om, y + j1)], out, S.stone_tint())
				S.cell([_v3(ia, y + j0), _v3(im, y + j0), _v3(im, y + j1), _v3(ia, y + j1)], -out, S.stone_tint())
				S.cell([_v3(im, y + j0), _v3(ib, y + j0), _v3(ib, y + j1), _v3(im, y + j1)], -out, S.stone_tint())
				j0 = j1
			var u0 := [Vector2(s, 0), Vector2(s + 1.3, 0), Vector2(s + 1.3, 1), Vector2(s, 1)]
			# joues des breches
			for e in [[s - 1, oa, ia, -1.0], [s + 1, ob, ib, 1.0]]:
				var on: float = hs[e[0]] if e[0] >= 0 and e[0] < n else hh
				if on < hh:
					var dd := _v3((ob - oa).normalized(), 0) * float(e[3])
					S.cell([_v3(e[1], y + on), _v3(e[2], y + on), _v3(e[2], y + hh), _v3(e[1], y + hh)], dd, S.stone_tint(0.9))
			var ov := Vector2(out.x, out.z) * 0.07
			if hh >= h - 0.01:
				var c0 := y + h
				S.block([_v3(ia - ov, c0), _v3(ib - ov, c0), _v3(ia + ov * 1.6, c0 + 0.27), _v3(ib + ov * 1.6, c0 + 0.27), _v3(oa + ov, c0), _v3(ob + ov, c0), _v3(oa - ov * 1.6, c0 + 0.27), _v3(ob - ov * 1.6, c0 + 0.27)], S.r(0.05, 0.08), S.stone_tint(1.06))
			else:
				S.cell([_v3(ia, y + hh), _v3(ib, y + hh), _v3(ob, y + hh), _v3(oa, y + hh)], Vector3.UP, S.stone_tint(0.8), 3.0)
			var top := y + hh + (0.27 if hh >= h - 0.01 else 0.0)
			# recouvrement de 40 cm sur les voisins de meme hauteur, 5 cm en retrait
			var ga := 0.4 * L / n * (1.0 if s > 0 and hs[s - 1] >= hh else 0.0)
			var gb := 0.4 * L / n * (1.0 if s < n - 1 and hs[s + 1] >= hh else 0.0)
			var dv := (ob - oa).normalized()
			var rt := Vector2(out.x, out.z) * 0.05
			var fo0 := oa - dv * ga - rt
			var fo1 := ob + dv * gb - rt
			var fi0 := ia - dv * ga + rt
			var fi1 := ib + dv * gb + rt
			var us := s * 1.35
			var fuv := [Vector2(us - ga, y), Vector2(us + 1.35 + gb, y), Vector2(us + 1.35 + gb, top), Vector2(us - ga, top)]
			fb.quad([_v3(fo0, y), _v3(fo1, y), _v3(fo1, top), _v3(fo0, top)], out, GRIS, fuv, 1)
			fb.quad([_v3(fi0, y), _v3(fi1, y), _v3(fi1, top), _v3(fi0, top)], -out, GRIS, fuv, 1)
			fb.quad([_v3(fi0, top), _v3(fi1, top), _v3(fo1, top), _v3(fo0, top)], Vector3.UP, GRIS, u0, 0)
		var ty := y + h + 0.25
		S.low.quad([_v3(pts[i], y), _v3(pts[i + 1], y), _v3(pts[i + 1], ty), _v3(pts[i], ty)], out, GRIS, [Vector2(0, y), Vector2(L, y), Vector2(L, ty), Vector2(0, ty)], 1)
		S.low.quad([_v3(inn[i], y), _v3(inn[i + 1], y), _v3(inn[i + 1], ty), _v3(inn[i], ty)], -out, GRIS, [Vector2(0, y), Vector2(L, y), Vector2(L, ty), Vector2(0, ty)], 1)

## Points repartis sur une ligne : [point, direction, normale vers la gauche]
static func _along(pts: Array, d0: float, step: float) -> Array:
	var out := []
	var want := d0
	var run := 0.0
	for i in pts.size() - 1:
		var L: float = pts[i].distance_to(pts[i + 1])
		var d: Vector2 = (pts[i + 1] - pts[i]) / maxf(L, 0.001)
		while want < run + L:
			if want - run > 1.2 and run + L - want > 1.2:
				out.append([pts[i] + d * (want - run), d, _left(d)])
			want += step
		run += L
	return out

# ---------------------------------------------------------------- mobilier de port
static func _bollard(S: Site, p: Vector2, y: float) -> void:
	S.lathe(_v3(p, y), [0.3, 0.0, 0.3, 0.05, 0.17, 0.1, 0.15, 0.34, 0.25, 0.42, 0.27, 0.5, 0.2, 0.57, 0.0, 0.6], 10, Color(0.07, 0.075, 0.08), 4)

static func _ladder(S: Site, p: Vector2, d: Vector2, n: Vector2, y: float) -> void:
	var col := Color(0.2, 0.15, 0.11)
	for s in [-0.22, 0.22]:
		var q: Vector2 = p + d * s
		S.tube(_v3(q + n * 0.62, -1.4), _v3(q + n * 0.2, y + 0.02), 0.028, 5, col, 4)
		S.tube(_v3(q + n * 0.2, y), _v3(q - n * 0.3, y + 0.75), 0.028, 5, col, 4)
	var yy := y - 0.2
	while yy > -1.3:
		var t := (y - yy) / (y + 1.4)
		var o := n * lerpf(0.2, 0.62, t)
		S.tube(_v3(p - d * 0.22 + o, yy), _v3(p + d * 0.22 + o, yy), 0.017, 4, col, 4)
		yy -= 0.3

static func _ring(S: Site, p: Vector2, n: Vector2, y: float) -> void:
	var c := _v3(p + n * 0.24, y)
	S.torus(c, _v3(n, 0.35).normalized(), 0.17, 0.022, 10, 4, Color(0.17, 0.11, 0.08), 4)
	S.box(c + Vector3(0, 0.18, 0) - _v3(n, 0) * 0.08, Vector3(0.05, 0.05, 0.1), Basis.looking_at(_v3(n, 0)), Color(0.17, 0.11, 0.08), 4)

static func _tyre(S: Site, p: Vector2, n: Vector2, y: float, y1: float) -> void:
	var c := _v3(p + n * (0.24 + 0.08 * (y1 - y)), y)
	S.torus(c, _v3(n, 0.0), 0.31, 0.125, 14, 6, Color(0.035, 0.035, 0.038), 8)
	var d := _v3(Vector2(-n.y, n.x), 0) * 0.18
	S.tube(c + d + Vector3(0, 0.3, 0), _v3(p + n * 0.1, y1) + d, 0.014, 4, Color(0.3, 0.27, 0.2), 8)
	S.tube(c - d + Vector3(0, 0.3, 0), _v3(p + n * 0.1, y1) - d, 0.014, 4, Color(0.3, 0.27, 0.2), 8)

static func _fender(S: Site, p: Vector2, d: Vector2, n: Vector2, y: float) -> void:
	var up := (Vector3.UP * (y + 1.6) - _v3(n, 0) * 0.08 * (y + 1.6)).normalized()
	var z := _v3(n, 0)
	var ba := Basis(_v3(d, 0), up, z)
	S.box(_v3(p + n * (0.16 + 0.08 * (y + 1.6) * 0.5), (y - 1.6) * 0.5 - 0.1), Vector3(0.14, (y + 1.6) * 0.5, 0.13), ba, Color(0.2, 0.17, 0.14), 5, 0.03)

static func _lamp(S: Site, p: Vector2, n: Vector2, y: float) -> void:
	var c := _v3(p, y)
	var g := Color(0.09, 0.13, 0.12)
	S.lathe(c, [0.2, 0.0, 0.2, 0.25, 0.1, 0.5, 0.075, 0.6, 0.055, 4.6, 0.0, 4.65], 8, g, 4, S.all)
	var h := c + Vector3(0, 4.45, 0)
	S.tube(h, h + _v3(n, 0) * 0.75 + Vector3(0, 0.3, 0), 0.03, 5, g, 4)
	S.lathe(h + _v3(n, 0) * 0.75 + Vector3(0, -0.05, 0), [0.05, 0.36, 0.09, 0.25, 0.27, 0.08, 0.28, 0.0, 0.0, 0.0], 10, g, 4)
	S.lathe(h + _v3(n, 0) * 0.75 + Vector3(0, -0.1, 0), [0.0, 0.0, 0.1, 0.03, 0.12, 0.06], 8, Color(0.8, 0.78, 0.68), 8)

static func _pots(S: Site, p: Vector2, d: Vector2, y: float) -> void:
	# casiers a homard empiles : lattes et arceaux
	var ba := Basis(Vector3.UP, -d.angle() + S.r(-0.1, 0.1))
	for lay in S.rng.randi_range(1, 3):
		for s in [-0.42, 0.42]:
			var c := _v3(p, y + 0.02 + lay * 0.42) + ba * Vector3(S.r(-0.05, 0.05), 0, s)
			var w := Color(0.27, 0.23, 0.18) * S.r(0.8, 1.2)
			S.slab(c + Vector3(0, 0.02, 0), Vector3(0.45, 0.02, 0.27), ba, w, 5)
			for a in 5:
				var an := PI * a / 4.0
				var o := Vector3(0, 0.03 + sin(an) * 0.34, cos(an) * 0.26)
				S.slab(c + ba * o, Vector3(0.45, 0.012, 0.025), ba * Basis(Vector3.RIGHT, -an + PI * 0.5), w, 5)
			# filet sombre dessous les lattes
			for a in 4:
				var a0 := PI * a / 4.0
				var a1 := PI * (a + 1) / 4.0
				var q0 := Vector3(0, 0.03 + sin(a0) * 0.32, cos(a0) * 0.245)
				var q1 := Vector3(0, 0.03 + sin(a1) * 0.32, cos(a1) * 0.245)
				var X := Vector3(0.43, 0, 0)
				S.b(S.near, c).quad([c + ba * (q0 - X), c + ba * (q0 + X), c + ba * (q1 + X), c + ba * (q1 - X)], ba * Vector3(0, sin((a0 + a1) * 0.5), cos((a0 + a1) * 0.5)), Color(0.05, 0.11, 0.1), [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 8)

static func _crates(S: Site, p: Vector2, d: Vector2, y: float) -> void:
	var pal := [Color(0.05, 0.2, 0.42), Color(0.62, 0.22, 0.05), Color(0.55, 0.55, 0.5), Color(0.06, 0.28, 0.2)]
	var ba := Basis(Vector3.UP, -d.angle())
	for q in 3:
		var col: Color = pal[S.rng.randi() % 4]
		for lay in S.rng.randi_range(1, 4):
			var c := _v3(p, y + 0.13 + lay * 0.27 - 0.27) + ba * Vector3(q * 0.86 - 0.86, 0, S.r(-0.04, 0.04))
			S.box(c, Vector3(0.39, 0.125, 0.28), ba * Basis(Vector3.UP, S.r(-0.05, 0.05)), col, 8, 0.02)

static func _net_heap(S: Site, p: Vector2, y: float) -> void:
	var col := Color(0.05, 0.22, 0.2) if S.rng.randf() < 0.6 else Color(0.35, 0.16, 0.05)
	for q in 5:
		S.lathe(_v3(p + Vector2(S.r(-0.7, 0.7), S.r(-0.5, 0.5)), y), [S.r(0.55, 0.85), 0.0, S.r(0.45, 0.6), S.r(0.16, 0.28), S.r(0.15, 0.3), S.r(0.3, 0.45), 0.0, 0.46], 9, col * S.r(0.8, 1.2), 8)
	for q in 4:
		var c := _v3(p + Vector2(S.r(-0.9, 0.9), S.r(-0.7, 0.7)), y + S.r(0.2, 0.42))
		S.lathe(c, [0.0, -0.12, 0.09, -0.08, 0.12, 0.0, 0.09, 0.08, 0.0, 0.12], 8, Color(0.75, 0.3, 0.05) if q % 2 else Color(0.75, 0.72, 0.62), 8)

## Escalier de quai plaque contre le mur, descend dans le sens d ; p au bord du quai
static func _stairs(S: Site, p: Vector2, d: Vector2, n: Vector2, y: float) -> void:
	var w := 1.5
	var cnt := int((y + 1.0) / 0.2)
	var tread := 0.31
	var o := p + n * 0.02
	for s in cnt:
		var yt := y - 0.2 * s
		var x := tread * s
		var ln := tread + (1.1 if s == 0 else 0.05)
		var a := o + d * (x - (1.1 if s == 0 else 0.0))
		var c := []
		for q in 8:
			c.append(_v3(a + d * (ln if q & 1 else 0.0) + n * ((w + 0.06) if q & 4 else 0.0), yt if q & 2 else yt - 0.21))
		S.block(c, 0.02, S.stone_tint(1.02), 0.0, 1 | 4 | 16)
	var L := tread * cnt
	var a2 := o - d * 1.1 + n * w
	var fr := {"fruit": 0.0, "trous": 0.0}
	_wall(S, [o - d * 1.1, a2, o + n * w, o + d * L + n * w], [y - 0.2, y - 0.2, y - 0.2, y - 0.2 - 0.2 * cnt], fr)
	S.b(S.far, _v3(o, 0)).quad([_v3(o, y), _v3(o + n * w, y), _v3(o + n * w + d * L, y - 0.2 * cnt), _v3(o + d * L, y - 0.2 * cnt)], Vector3.UP, GRIS, [Vector2(0, 0), Vector2(w, 0), Vector2(w, L), Vector2(0, L)], 2)

## Cale : rampe pavee le long du quai, large w, du dessus y jusqu'a -1,4 m
static func _slip(S: Site, p: Vector2, d: Vector2, n: Vector2, y: float, w: float, L: float) -> void:
	var y1 := -1.4
	var plat := 5.0
	var a := p
	var A := [a, a + d * plat, a + d * (plat + L)]
	var hs := [y, y, y1]
	var O := []
	for q in A:
		O.append(q + n * w)
	_wall(S, [A[0], O[0], O[1], O[2], A[2]], [y - 0.3, y - 0.3, y - 0.3, y1 - 0.3, y1 - 0.3], {"fruit": 0.04, "trous": 0.0})
	_caps(S, [A[0], O[0], O[1], O[2]], [y, y, y, y1], {"larg": 0.6, "haut": 0.34, "debord": 0.05})
	for i in 2:
		var ln: float = A[i].distance_to(A[i + 1])
		var nx := maxi(1, roundi(ln / 3.0))
		for s in nx:
			for q in 2:
				var P := []
				var uv := []
				for e in [[s, q], [s + 1, q], [s + 1, q + 1], [s, q + 1]]:
					var t := float(e[0]) / nx
					var f: float = e[1] * 0.5
					P.append(_v3(A[i].lerp(A[i + 1], t) + n * (w - 0.5) * f, lerpf(hs[i], hs[i + 1], t) - 0.01))
					uv.append(Vector2(t * ln, f * w) + Vector2(i * 50.0, 0))
				S.b(S.all, P[0]).quad(P, Vector3(d.x * (hs[i] - hs[i + 1]) / ln, 1, d.y * (hs[i] - hs[i + 1]) / ln).normalized(), GRIS, uv, 2)
		S.low.quad([_v3(A[i], hs[i]), _v3(A[i + 1], hs[i + 1]), _v3(O[i + 1], hs[i + 1]), _v3(O[i], hs[i])], Vector3.UP, GRIS, [Vector2.ZERO, Vector2(ln, 0), Vector2(ln, w), Vector2(0, w)], 2)

## Ponton flottant : a = pied cote quai, d = direction, passerelle depuis q (bord du quai, hauteur yq)
static func _pontoon(S: Site, a: Vector2, d: Vector2, L: float, q: Vector2, yq: float, doigts: int) -> void:
	var n := _left(d)
	var yb := 0.55
	var bois := Color(0.36, 0.33, 0.29)
	var plate := func(o: Vector2, u: Vector2, ln: float, w: float) -> void:
		var v := _left(u)
		var cnt := maxi(1, roundi(ln / 10.0))
		for s in cnt:
			var x0 := ln * s / cnt + 0.03
			var x1 := ln * (s + 1) / cnt - 0.03
			var c := _v3(o + u * (x0 + x1) * 0.5, yb)
			var ba := Basis(_v3(u, 0), Vector3.UP, _v3(-v, 0))
			var hl := (x1 - x0) * 0.5
			S.box(c + Vector3(0, -0.09, 0), Vector3(hl, 0.09, w * 0.5), ba, Color(0.3, 0.27, 0.23), 5, 0.015, S.all, 8)
			var e0 := o + u * x0
			var e1 := o + u * x1
			S.b(S.all, c).quad([_v3(e0 - v * w * 0.5, yb), _v3(e1 - v * w * 0.5, yb), _v3(e1 + v * w * 0.5, yb), _v3(e0 + v * w * 0.5, yb)], Vector3.UP, bois, [Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, w), Vector2(x0, w)], 5)
			for f in [0.18, 0.82]:
				S.box(_v3(o + u * lerpf(x0, x1, f), 0.1), Vector3(minf(1.1, hl * 0.5), 0.28, w * 0.42), ba, Color(0.16, 0.17, 0.18), 8, 0.06)
	plate.call(a, d, L, 2.4)
	S.low.quad([_v3(a - n * 1.2, yb), _v3(a + d * L - n * 1.2, yb), _v3(a + d * L + n * 1.2, yb), _v3(a + n * 1.2, yb)], Vector3.UP, bois, [Vector2.ZERO, Vector2(L, 0), Vector2(L, 2.4), Vector2(0, 2.4)], 5)
	var acier := Color(0.3, 0.31, 0.32)
	for s in doigts:
		var x := L * (s + 0.6) / doigts
		for sd in [-1.0, 1.0]:
			var o: Vector2 = a + d * x + n * sd * 1.2
			plate.call(o, n * sd, 7.5, 0.85)
			_pile(S, o + n * sd * 7.9, acier)
			for f in [0.6, 6.6]:
				_cleat(S, o + n * sd * f, d, yb)
	for s in 3:
		_pile(S, a + d * L * (0.04 + 0.47 * s) + n * 1.45, acier)
	_cleat(S, a + d * (L - 0.4), n, yb)
	# passerelle en alu avec garde-corps
	var p0 := _v3(q, yq + 0.05)
	var p1 := _v3(a + d * 1.0, yb + 0.1)
	var ax := (p1 - p0).normalized()
	var sd3 := ax.cross(Vector3.UP).normalized()
	var ln := p0.distance_to(p1)
	var ba2 := Basis(ax, sd3.cross(ax), sd3)
	var alu := Color(0.55, 0.56, 0.57)
	S.box((p0 + p1) * 0.5, Vector3(ln * 0.5, 0.05, 0.55), ba2, Color(0.42, 0.42, 0.4), 5, 0.01, S.all)
	for s in [-0.55, 0.55]:
		for h in [0.5, 1.0]:
			S.tube(p0 + sd3 * s + Vector3(0, h, 0), p1 + sd3 * s + Vector3(0, h, 0), 0.025, 5, alu, 4)
		var c := ceili(ln / 1.6)
		for j in c + 1:
			var g: Vector3 = p0.lerp(p1, float(j) / c) + sd3 * s
			S.tube(g, g + Vector3(0, 1.0, 0), 0.022, 5, alu, 4)

static func _pile(S: Site, p: Vector2, col: Color) -> void:
	S.lathe(_v3(p, 0), [0.2, -7.0, 0.2, 3.3], 10, col, 4, S.all)
	S.lathe(_v3(p, 3.3), [0.23, -0.05, 0.23, 0.05, 0.0, 0.32], 10, Color(0.75, 0.75, 0.72), 8, S.all)

static func _cleat(S: Site, p: Vector2, d: Vector2, y: float) -> void:
	S.slab(_v3(p, y + 0.1), Vector3(0.15, 0.022, 0.025), Basis(Vector3.UP, -d.angle()), Color(0.4, 0.41, 0.42), 4)
	S.slab(_v3(p, y + 0.045), Vector3(0.05, 0.045, 0.025), Basis(Vector3.UP, -d.angle()), Color(0.4, 0.41, 0.42), 4)

## Grue de quai ancienne, fut en acier et fleche treillis
static func _crane(S: Site, p: Vector2, n: Vector2, y: float) -> void:
	var c := _v3(p, y)
	var col := Color(0.12, 0.27, 0.33)
	S.lathe(c, [0.95, 0.0, 0.95, 0.42, 0.85, 0.5, 0.0, 0.5], 12, GRIS, 0, S.all)
	S.lathe(c, [0.42, 0.5, 0.42, 0.65, 0.27, 0.8, 0.2, 4.4, 0.26, 4.45, 0.26, 4.65, 0.0, 4.7], 10, col, 4, S.all)
	var out := _v3(n, 0)
	var sd := _v3(Vector2(-n.y, n.x), 0)
	var tip := c + out * 4.6 + Vector3(0, 6.3, 0)
	for s in [-1.0, 1.0]:
		var f0: Vector3 = c + sd * 0.26 * s + Vector3(0, 1.5, 0) + out * 0.2
		var g0: Vector3 = c + sd * 0.26 * s + Vector3(0, 4.5, 0)
		S.tube(f0, tip + sd * 0.07 * s, 0.05, 6, col, 4, S.all)
		S.tube(g0, tip + sd * 0.07 * s, 0.028, 5, col, 4, S.all)
		for j in 6:
			S.tube(f0.lerp(tip, j / 6.0), g0.lerp(tip, (j + 0.5) / 6.0), 0.018, 4, col, 4)
			S.tube(g0.lerp(tip, (j + 0.5) / 6.0), f0.lerp(tip, (j + 1) / 6.0), 0.018, 4, col, 4)
	S.torus(tip, sd, 0.2, 0.04, 12, 5, col, 4)
	S.tube(tip + out * 0.2, tip + out * 0.2 + Vector3(0, -3.4, 0), 0.012, 4, Color(0.1, 0.1, 0.1), 8)
	S.torus(tip + out * 0.2 + Vector3(0, -3.55, 0), sd, 0.1, 0.03, 8, 4, Color(0.2, 0.12, 0.08), 4)
	S.lathe(c - out * 0.55 + Vector3(0, 1.3, 0), [0.0, -0.28, 0.24, -0.28, 0.24, 0.28, 0.0, 0.28], 10, Color(0.15, 0.13, 0.12), 4)
	S.torus(c + sd * 0.45 + Vector3(0, 1.35, 0), sd, 0.36, 0.022, 14, 4, Color(0.17, 0.11, 0.08), 4)

## Feu d'entree : tour de pierre peinte en blanc, haut de couleur, galerie, lanterne. rouge = babord
static func _light(S: Site, p: Vector2, y: float, rouge: bool, h := 7.2) -> void:
	var c := _v3(p, 0)
	var col := Color(0.62, 0.055, 0.04) if rouge else Color(0.02, 0.33, 0.16)
	var blanc := Color(0.8, 0.79, 0.74)
	var ring := func(rad: float) -> Array:
		var o := []
		for s in 15:
			var a := TAU * s / 14.0
			o.append(p + Vector2(cos(a), sin(a)) * rad)
		return o
	var rt := 1.12
	# le trace tourne pour garder l'exterieur a gauche
	_wall(S, ring.call(rt + 0.45), y + 0.75, {"vis": y - 0.1, "bas": y - 0.3, "fruit": 0.12, "trous": 0.0})
	S.lathe(c, [rt + 0.5, y + 0.72, rt + 0.3, y + 0.86, rt, y + 0.86], 14, GRIS, 0, S.all, 0.0, false)
	_wall(S, ring.call(rt), y + h * 0.72, {"vis": y + 0.7, "bas": y + 0.6, "fruit": 0.055, "k": 7.0, "col": blanc, "trous": 0.0})
	_wall(S, ring.call(rt - 0.02), y + h, {"vis": y + h * 0.72 - 0.01, "bas": y + h * 0.72 - 0.1, "fruit": 0.05, "k": 7.0, "col": col, "trous": 0.0})
	S.lathe(c, [rt, y + h - 0.25, rt + 0.42, y + h, rt + 0.45, y + h + 0.16, 0.6, y + h + 0.18], 20, blanc, 7, S.all)
	var yg := y + h + 0.16
	for s in 12:
		var a := TAU * s / 12.0
		var d := Vector3(cos(a), 0, sin(a)) * (rt + 0.36)
		S.tube(c + d + Vector3(0, yg, 0), c + d + Vector3(0, yg + 0.95, 0), 0.02, 4, col, 4)
	for hh in [0.5, 0.95]:
		S.torus(c + Vector3(0, yg + hh, 0), Vector3.UP, rt + 0.36, 0.022, 24, 4, col, 4)
	S.lathe(c, [0.62, yg, 0.62, yg + 0.55, 0.68, yg + 0.6], 12, col, 4, S.all)
	S.lathe(c, [0.5, yg + 0.58, 0.5, yg + 1.45], 12, col, 6, S.all, 2.0 if rouge else 1.0)
	for s in 6:
		var a := TAU * s / 6.0
		var d := Vector3(cos(a), 0, sin(a)) * 0.58
		S.tube(c + d + Vector3(0, yg + 0.55, 0), c + d + Vector3(0, yg + 1.5, 0), 0.025, 4, col, 4)
	S.lathe(c, [0.74, yg + 1.45, 0.74, yg + 1.52, 0.5, yg + 1.8, 0.14, yg + 1.98, 0.12, yg + 2.12, 0.0, yg + 2.2], 12, col, 4, S.all)
	S.tube(c + Vector3(0, yg + 2.1, 0), c + Vector3(0, yg + 3.0, 0), 0.015, 4, Color(0.2, 0.2, 0.2), 4)
	# porte et marches
	var dd := Vector2(0, 1)
	var ba := Basis.IDENTITY
	S.box(_v3(p + dd * (rt + 0.08), y + 1.85), Vector3(0.44, 1.0, 0.2), ba, col * 0.75, 5, 0.02)
	for sx in [-0.55, 0.55]:
		S.box(_v3(p + dd * (rt - 0.05) + Vector2(sx, 0), y + 1.85), Vector3(0.13, 1.02, 0.45), ba, S.stone_tint(1.1), 0, 0.03)
	S.box(_v3(p + dd * (rt - 0.03), y + 3.02), Vector3(0.78, 0.16, 0.49), ba, S.stone_tint(1.1), 0, 0.03)
	for s in 4:
		S.box(_v3(p + dd * (rt + 1.55 - 0.3 * s), y + 0.1 + 0.2 * s), Vector3(0.6, 0.11, 0.2), ba, S.stone_tint(), 0, 0.02)
	S.low.quad([c + Vector3(-rt, y, 0), c + Vector3(rt, y, 0), c + Vector3(rt, yg + 2, 0), c + Vector3(-rt, yg + 2, 0)], Vector3.BACK, blanc, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 7)
	S.low.quad([c + Vector3(-rt, y, -0.1), c + Vector3(rt, y, -0.1), c + Vector3(rt, yg + 2, -0.1), c + Vector3(-rt, yg + 2, -0.1)], Vector3.FORWARD, blanc, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 7)
	for z in [-1.0, 1.0]:
		S.low.quad([c + Vector3(0.05 * z, y, -rt), c + Vector3(0.05 * z, y, rt), c + Vector3(0.05 * z, yg + 2, rt), c + Vector3(0.05 * z, yg + 2, -rt)], Vector3(z, 0, 0), blanc, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 7)

# ---------------------------------------------------------------- digue complete
## large_gauche : le large est a gauche du trace (racine vers musoir)
static func _digue(S: Site, line: Array, hw: float, y: float, large_gauche: bool, enroch: Array, rouge: bool) -> void:
	var rm := hw + 1.6
	var tip: Vector2 = line[-1]
	var d: Vector2 = (line[-1] - line[-2]).normalized()
	var back := sqrt(rm * rm - hw * hw)
	var cut := line.duplicate()
	cut[-1] = tip - d * back
	var G := _offset(cut, hw)
	var D := _offset(cut, -hw)
	var arc := []
	var a0: float = (G[-1] - tip).angle()
	var a1: float = (D[-1] - tip).angle()
	# de gauche a droite en passant par l'avant
	var sweep := fposmod(a1 - a0, TAU)
	if absf(angle_difference(a0 + sweep * 0.5, d.angle())) > 1.6:
		sweep -= TAU
	for s in 17:
		var a := a0 + sweep * s / 16.0
		arc.append(tip + Vector2(cos(a), sin(a)) * rm)
	var R := D.duplicate()
	R.reverse()
	var tour := G + arc.slice(1, 16) + R
	_wall(S, tour, y - 0.3, {"fruit": 0.1})
	_caps(S, tour, y, {"larg": 0.95})
	_deck(S, G, D, y - 0.02)
	# musoir : disque dalle
	for s in 16:
		for q in [[0.0, 0.5], [0.5, 1.0]]:
			var pp := []
			var uv := []
			for e in [[s, q[0]], [s + 1, q[0]], [s + 1, q[1]], [s, q[1]]]:
				var v: Vector2 = tip.lerp(arc[e[0]], e[1])
				pp.append(_v3(v, y - 0.02 + 0.03 * (1.0 - e[1])))
				uv.append(v)
			S.b(S.all, _v3(tip, 0)).quad(pp, Vector3.UP, GRIS, uv, 2)
	_deck(S, [G[-1], tip], [D[-1], tip], y - 0.02)
	for s in 16:
		S.low.quad([_v3(tip, y), _v3(arc[s], y), _v3(arc[s + 1], y), _v3(tip, y)], Vector3.UP, GRIS, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 2)
	# parapet cote large, il tourne un peu autour du musoir
	var large: Array = G if large_gauche else D
	var par := large.duplicate()
	if large_gauche:
		par += arc.slice(1, 7)
	else:
		var ra := arc.duplicate()
		ra.reverse()
		par += ra.slice(1, 7)
		par.reverse()
	_parapet(S, _offset(par, -0.3), y, 1.15, 0.7, 0.018)
	_light(S, tip, y, rouge)
	# amarrage cote bassin
	var bas: Array = R if large_gauche else G
	for e in _along(bas, 6.0, 14.0):
		_bollard(S, e[0] - e[2] * 0.75, y)
	for e in _along(bas, 13.0, 34.0):
		_ladder(S, e[0], e[1], e[2], y)
	for e in _along(bas, 9.5, 14.0):
		_ring(S, e[0] + e[2] * 0.16, e[2], y - 1.6)
	# enrochement au pied, cote large
	var run := 0.0
	var lm := _offset(line, hw if large_gauche else -hw)
	for i in lm.size() - 1:
		var L: float = lm[i].distance_to(lm[i + 1])
		var u: Vector2 = (lm[i + 1] - lm[i]) / L
		var n := _left(u) * (1.0 if large_gauche else -1.0)
		var x := 0.0
		while x < L:
			if run + x >= enroch[0] and run + x <= enroch[1]:
				var fade := clampf(minf(run + x - enroch[0], enroch[1] - run - x) / 9.0, 0.0, 1.0)
				for q in 3:
					var sz := S.r(0.75, 1.35)
					var o := S.r(0.6, 1.4) + q * 1.75
					S.boulder(_v3(lm[i] + u * (x + S.r(-0.6, 0.6)) + n * o, lerpf(-1.8, 1.05 - q * 0.78 + S.r(-0.25, 0.3), fade)), Vector3(sz, sz * S.r(0.6, 0.85), sz * S.r(0.7, 1.0)), 0.42, S.stone_tint(0.95))
			x += 1.7
		run += L

static func _quai(S: Site, line: Array, y: float, prof: float) -> Array:
	_wall(S, line, y - 0.3)
	_caps(S, line, y)
	var back := _offset(line, -prof)
	_deck(S, line, back, y - 0.02)
	# jupe arriere, sous le terrain
	for i in line.size() - 1:
		var nn := -_v3(_left((back[i + 1] - back[i]).normalized()), 0)
		var L: float = back[i].distance_to(back[i + 1])
		S.b(S.all, _v3(back[i], 0)).quad([_v3(back[i], -1.5), _v3(back[i + 1], -1.5), _v3(back[i + 1], y - 0.02), _v3(back[i], y - 0.02)], nn, GRIS, [Vector2(0, -1.5), Vector2(L, -1.5), Vector2(L, y), Vector2(0, y)], 1)
	for e in [0, -1]:
		var a: Vector2 = line[e]
		var b: Vector2 = back[e]
		var o: Vector2 = (line[0] - line[1]).normalized() if e == 0 else (line[-1] - line[-2]).normalized()
		S.b(S.all, _v3(a, 0)).quad([_v3(a, -6), _v3(b, -6), _v3(b, y - 0.02), _v3(a, y - 0.02)], _v3(o, 0), GRIS, [Vector2(0, -6), Vector2(prof, -6), Vector2(prof, y), Vector2(0, y)], 1)
	return back

static func _mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/digue_ports.gdshader")
	m.set_shader_parameter("use_granite", true)
	m.set_shader_parameter("tex_granite", load("res://maps/porz_gwenn/tex/rock_albedo.res"))
	m.set_shader_parameter("nrm_granite", load("res://maps/porz_gwenn/tex/rock_normal.res"))
	m.set_shader_parameter("granite_uv", 0.3)
	m.set_shader_parameter("granite_nk", 1.5)
	m.set_shader_parameter("granite_tex_k", 1.25)
	m.set_shader_parameter("granite_col", Color(0.60, 0.565, 0.52))
	m.set_shader_parameter("granite_dark", Color(0.40, 0.385, 0.37))
	m.set_shader_parameter("tex_wood", load("res://assets/textures/bretagne/planches_c.jpg"))
	m.set_shader_parameter("nrm_wood", load("res://assets/textures/bretagne/planches_n.jpg"))
	m.set_shader_parameter("tex_rust", load("res://assets/textures/bretagne/rouille_c.jpg"))
	return m

# ---------------------------------------------------------------- les trois sites
static func build_port1(seed := 0) -> Node3D:
	var S := Site.new()
	S.rng.seed = 1201 + seed
	_digue(S, DIGUE1, 5.0, DECK1 + 0.2, true, [14.0, 92.0], false)
	_quai(S, QUAI1, DECK1, 9.0)
	var y := DECK1
	# cale le long du quai ouest, escaliers, pontons
	_slip(S, Vector2(-160, -44), Vector2(0, 1), Vector2(1, 0), y, 6.5, 30.0)
	_stairs(S, Vector2(-160, 40), Vector2(0, 1), Vector2(1, 0), y)
	var q3: Vector2 = (QUAI1[3] - QUAI1[2]).normalized()
	_stairs(S, QUAI1[2] + q3 * 60.0, q3, _left(q3), y)
	_stairs(S, Vector2(60, 108), Vector2(1, 0), Vector2(0, -1), y)
	_pontoon(S, Vector2(-14, 92), Vector2(0, -1), 48.0, Vector2(-14, 107.6), y, 4)
	_pontoon(S, Vector2(32, 92), Vector2(0, -1), 48.0, Vector2(32, 107.6), y, 4)
	var bord := [Vector2(-160, -8), QUAI1[2], QUAI1[3], QUAI1[4]]
	_mobilier(S, bord, y)
	_crane(S, Vector2(-162.2, 62), Vector2(1, 0), y)
	# pile du feu rouge : tour basse en pleine eau, musoir isole
	var pile := []
	for s in 17:
		var a := TAU * s / 16.0
		pile.append(FEU_ROUGE1 + Vector2(cos(a), sin(a)) * 4.2)
	_wall(S, pile, 2.6, {"fruit": 0.14})
	_caps(S, pile, 2.9, {"larg": 0.8, "debord": 0.12})
	for s in 16:
		var pp := [_v3(FEU_ROUGE1, 2.9), _v3(pile[s], 2.88), _v3(pile[s + 1], 2.88), _v3(FEU_ROUGE1, 2.9)]
		var uv := [FEU_ROUGE1, pile[s], pile[s + 1], FEU_ROUGE1]
		S.b(S.all, _v3(FEU_ROUGE1, 0)).quad(pp, Vector3.UP, GRIS, uv, 2)
		S.low.quad(pp, Vector3.UP, GRIS, uv, 2)
	_light(S, FEU_ROUGE1, 2.9, true, 5.6)
	_ladder(S, FEU_ROUGE1 + Vector2(-4.2, 0), Vector2(0, 1), Vector2(-1, 0), 2.9)
	for s in 22:
		var a := S.r(0, TAU)
		var o := S.r(5.2, 8.2)
		var sz := S.r(0.7, 1.3)
		S.boulder(_v3(FEU_ROUGE1 + Vector2(cos(a), sin(a)) * o, 0.5 - (o - 5.2) * 0.55), Vector3(sz, sz * 0.7, sz * 0.85), 0.42, S.stone_tint(0.95))
	return S.node("Port1", _mat())

static func build_port2(seed := 0) -> Node3D:
	var S := Site.new()
	S.rng.seed = 2207 + seed
	_digue(S, DIGUE2, 4.0, DECK2 + 0.2, false, [8.0, 80.0], true)
	_quai(S, QUAI2, DECK2, 6.0)
	_slip(S, Vector2(4, -68), Vector2(-1, 0), Vector2(0, 1), DECK2, 5.0, 22.0)
	_stairs(S, Vector2(84.7, -24), Vector2(QUAI2[0] - QUAI2[1]).normalized(), Vector2(-1, 0.06).normalized(), DECK2)
	_pontoon(S, Vector2(46, -39), Vector2(-0.41, 0.91).normalized(), 34.0, Vector2(51, -50.3), DECK2, 3)
	_mobilier(S, [Vector2(88, 32), QUAI2[1], QUAI2[2]], DECK2)
	_light(S, Vector2(90.8, 28.5), DECK2, false, 4.6)
	return S.node("Port2", _mat())

static func _mobilier(S: Site, bord: Array, y: float) -> void:
	for e in _along(bord, 5.0, 11.0):
		_bollard(S, e[0] - e[2] * 0.75, y)
	for e in _along(bord, 10.0, 26.0):
		_ladder(S, e[0], e[1], e[2], y)
	for e in _along(bord, 7.6, 11.0):
		if S.rng.randf() < 0.6:
			_tyre(S, e[0], e[2], y - S.r(1.0, 1.7), y - 0.1)
		else:
			_fender(S, e[0], e[1], e[2], y - 0.35)
	for e in _along(bord, 3.0, 11.0):
		_ring(S, e[0] + e[2] * 0.12, e[2], y - 1.3)
	for e in _along(bord, 14.0, 32.0):
		_lamp(S, e[0] - e[2] * 5.4, e[2], y)
	for e in _along(bord, 9.0, 15.0):
		var o: Vector2 = e[0] - e[2] * S.r(2.6, 4.2)
		match S.rng.randi() % 4:
			0:
				_crates(S, o, e[1], y)
			1:
				_net_heap(S, o, y)
			_:
				for j in 3:
					_pots(S, o + e[1] * (j * 1.15 - 1.1), e[1], y)

# ---------------------------------------------------------------- pont detruit
static func _tablier(s: float) -> float:
	return 9.4 - 2.5 * pow(s / 64.0, 2.0)

static func _ruine(s: float) -> float:
	for i in range(0, RUINE.size() - 2, 2):
		if s <= RUINE[i + 2]:
			return minf(lerpf(RUINE[i + 1], RUINE[i + 3], inverse_lerp(RUINE[i], RUINE[i + 2], s)), _tablier(s))
	return _tablier(s)

static func _intrados(s: float) -> float:
	for a in ARCHES:
		if s > a[0] and s < a[1]:
			var rr: float = (a[1] - a[0]) * 0.5
			var x: float = s - (a[0] + a[1]) * 0.5
			return SPRING + sqrt(maxf(rr * rr - x * x, 0.0))
	return -FOUNDATION * 0.5

static func build_pont(seed := 0) -> Node3D:
	var S := Site.new()
	S.rng.seed = 3301 + seed
	var ax: Vector2 = (PONT_AXE[1] - PONT_AXE[0]).normalized()
	var ox := _left(ax)
	var W := func(s: float, w: float, y: float) -> Vector3: return _v3(ax * s + ox * w, y)
	var nz := FastNoiseLite.new()
	nz.seed = 77 + seed
	nz.frequency = 0.55
	var L := 80.0
	# hauteur de la ruine en tout point, bruitee la ou c'est casse
	var top := func(s: float, w: float) -> float:
		var b := _ruine(s)
		if b >= _tablier(s) - 0.01:
			return _tablier(s)
		var h := b + nz.get_noise_2d(s, w * 1.6) * 1.1 - 0.1
		if s > ARCHES[7][0] and s < ARCHES[7][1]:
			h = maxf(h, _intrados(s) + 0.9)      # l'arc nu garde son epaisseur
		return minf(h, _tablier(s) - 0.15)
	# --- parements
	var ys := [9.6]
	while ys[-1] > -1.2:
		ys.append(ys[-1] - S.r(0.4, 0.56))
	for sd in [1.0, -1.0]:
		var nn: Vector3 = _v3(ox * sd, 0)
		for j in ys.size() - 1:
			var yh: float = ys[j]
			var yl: float = ys[j + 1]
			var s := -L
			while s < L:
				var w := S.r(0.65, 1.35)
				var sm := s + w * 0.5
				var ym := (yh + yl) * 0.5
				var tp: float = top.call(sm, sd * LARG)
				var whole := tp >= _tablier(sm) - 0.01
				if (yl < tp - 0.1 if whole else yh < tp + 0.12):
					var p := []
					var keep: bool = whole or top.call(sm, sd * (LARG - 0.6)) > maxf(_intrados(sm), -1.5) + 0.5
					for q in [[s, yl], [s + w, yl], [s + w, yh], [s, yh]]:
						var ps: float = q[0]
						var py: float = q[1]
						if whole:
							py = minf(py, _tablier(ps))
						for a in ARCHES:
							var ce := Vector2((a[0] + a[1]) * 0.5, SPRING)
							var rr: float = (a[1] - a[0]) * 0.5
							if py >= SPRING:
								var dv := Vector2(ps, py) - ce
								if dv.length() < rr + 0.12:
									if Vector2(sm, ym).distance_to(ce) < rr + 0.2:
										keep = false
									var v := dv.normalized() * (rr + 0.12)
									ps = ce.x + v.x
									py = ce.y + v.y
							elif ps > a[0] and ps < a[1]:
								if sm > a[0] and sm < a[1]:
									keep = false
								ps = a[0] if ps - a[0] < a[1] - ps else a[1]
						p.append(W.call(ps, sd * LARG, py))
					if keep:
						if S.rng.randf() < 0.015 and whole:
							S.hole(p, nn)
						else:
							S.cell(p, nn, S.stone_tint(), 0.0, 1.0 if whole else 2.2)
				s += w
		# --- voussoirs
		for a in ARCHES:
			var c: float = (a[0] + a[1]) * 0.5
			var rr: float = (a[1] - a[0]) * 0.5
			var nv := roundi(PI * rr / 0.62) | 1
			# un voussoir ne tient que si tous ceux d'en dessous tiennent
			var tient := []
			for v in nv:
				var am := PI - PI * (v + 0.5) / nv
				tient.append(SPRING + sin(am) * (rr + 0.45) <= top.call(c + cos(am) * (rr + 0.4), sd * LARG) + 0.1)
			var g0: int = tient.find(false)
			var g1: int = tient.rfind(false)
			for v in nv:
				if g0 >= 0 and v >= g0 and v <= g1:
					continue
				var a0 := PI - PI * v / nv
				var a1 := PI - PI * (v + 1) / nv
				var am := (a0 + a1) * 0.5
				var th := 0.8 if v != nv / 2 else 0.98
				var cc := []
				var dz := S.r(-0.02, 0.03)
				for q in 8:
					var an := a1 if q & 1 else a0
					var ra := rr + th if q & 2 else rr
					cc.append(W.call(c + cos(an) * ra, sd * ((LARG + 0.1 + dz) if q & 4 else (LARG - 0.75)), SPRING + sin(an) * ra))
				S.block(cc, 0.03, S.stone_tint(1.1), 0.0, 16)
	# --- coeur : voute, blocage, tablier
	var strips := 6
	var cuts := []
	var bounds := [-L]
	for a in ARCHES:
		bounds.append_array(a)
	bounds.append(L)
	for i in bounds.size() - 1:
		var m := roundi((bounds[i + 1] - bounds[i]) / 0.5)
		for q in m:
			# plus serre aux naissances, ou la voute est raide
			var f := float(q) / m
			var g := float(q + 1) / m
			if i % 2 == 1:
				f = 0.5 - 0.5 * cos(f * PI)
				g = 0.5 - 0.5 * cos(g * PI)
			cuts.append([lerpf(bounds[i], bounds[i + 1], f), lerpf(bounds[i], bounds[i + 1], g), i])
	for i in cuts.size():
		var s0: float = cuts[i][0]
		var s1: float = cuts[i][1]
		var seg: int = cuts[i][2]
		var arch := seg % 2 == 1
		var sm := (s0 + s1) * 0.5
		var ce := 0.0
		var rr := 0.0
		if arch:
			ce = (bounds[seg] + bounds[seg + 1]) * 0.5
			rr = (bounds[seg + 1] - bounds[seg]) * 0.5
		var i0 := SPRING + sqrt(maxf(rr * rr - (s0 - ce) * (s0 - ce), 0.0)) if arch else -7.0
		var i1 := SPRING + sqrt(maxf(rr * rr - (s1 - ce) * (s1 - ce), 0.0)) if arch else -7.0
		var im := _intrados(sm)
		for w in strips:
			var w0 := lerpf(-LARG + 0.1, LARG - 0.1, float(w) / strips)
			var w1 := lerpf(-LARG + 0.1, LARG - 0.1, float(w + 1) / strips)
			var wm := (w0 + w1) * 0.5
			var th := func(s: float, q: float) -> float:
				return top.call(s, q)
			var solid := func(s: float) -> bool:
				return absf(s) < L and top.call(s, wm) > maxf(_intrados(s), -1.5) + 0.45
			if not solid.call(sm):
				continue
			var whole := _ruine(sm) >= _tablier(sm) - 0.01
			var bf: Buf = S.b(S.all, W.call(sm, 0.0, 0.0))
			var t := [th.call(s0, w0), th.call(s1, w0), th.call(s1, w1), th.call(s0, w1)]
			if not whole:
				for q in 4:
					t[q] = maxf(t[q], (i0 if q == 0 or q == 3 else i1) + 0.25) if arch else maxf(t[q], -1.4)
			var P := [W.call(s0, w0, t[0]), W.call(s1, w0, t[1]), W.call(s1, w1, t[2]), W.call(s0, w1, t[3])]
			var nn: Vector3 = (P[2] - P[0]).cross(P[1] - P[3]).normalized()
			if nn.y < 0.0:
				nn = -nn
			bf.quad(P, nn, GRIS if whole else GRIS * 0.95, [Vector2(s0, w0), Vector2(s1, w0), Vector2(s1, w1), Vector2(s0, w1)], 2 if whole else 3)
			if arch:
				var um := Vector3(0, -1, 0)
				for a in ARCHES:
					if sm > a[0] and sm < a[1]:
						um = (W.call((a[0] + a[1]) * 0.5, wm, SPRING) - W.call(sm, wm, im)).normalized()
				bf.quad([W.call(s0, w0, i0), W.call(s1, w0, i1), W.call(s1, w1, i1), W.call(s0, w1, i0)], um, GRIS * 0.85, [Vector2(w0, s0 + i0), Vector2(w0, s1 + i1), Vector2(w1, s1 + i1), Vector2(w1, s0 + i0)], 1)
			# joues : la ou la colonne voisine manque, ou au nu des piles
			for e in [[s0, -1.0, 0, 3], [s1, 1.0, 1, 2]]:
				var nx: int = i + int(e[1])
				var sn: float = (cuts[nx][0] + cuts[nx][1]) * 0.5 if nx >= 0 and nx < cuts.size() else 999.0
				var gone: bool = not solid.call(sn)
				var sidei := _intrados(sn)
				var lo := -FOUNDATION * 0.5 if not arch else (i0 if e[1] < 0.0 else i1)
				if gone or (not arch and sidei > 0.0):
					var hi0: float = t[e[2]] if gone else SPRING + 0.02
					var hi1: float = t[e[3]] if gone else SPRING + 0.02
					var dn := _v3(ax * float(e[1]), 0)
					bf.quad([W.call(e[0], w0, lo), W.call(e[0], w1, lo), W.call(e[0], w1, hi1), W.call(e[0], w0, hi0)], dn, GRIS, [Vector2(w0, lo), Vector2(w1, lo), Vector2(w1, hi1), Vector2(w0, hi0)], 3 if gone and hi0 > 1.5 else 1)
			for sd in ([-1.0] if w == 0 else ([1.0] if w == strips - 1 else [])):
				var wq: float = sd * (LARG - 0.1)
				var lo0 := i0 if arch else -7.0
				var lo1 := i1 if arch else -7.0
				var h0: float = th.call(s0, wq)
				var h1: float = th.call(s1, wq)
				var pq := [W.call(s0, wq, lo0), W.call(s1, wq, lo1), W.call(s1, wq, maxf(h1, lo1 + 0.05)), W.call(s0, wq, maxf(h0, lo0 + 0.05))]
				bf.quad(pq, _v3(ox * sd, 0), GRIS * 0.7, [Vector2(s0, lo0), Vector2(s1, lo1), Vector2(s1, h1), Vector2(s0, h0)], 3)
				var pf := []
				for v in pq:
					pf.append(v + _v3(ox * sd, 0) * 0.1)
				S.b(S.far, pq[0]).quad(pf, _v3(ox * sd, 0), GRIS, [Vector2(s0, lo0), Vector2(s1, lo1), Vector2(s1, h1), Vector2(s0, h0)], 1)
				if i % 4 == 0 and i + 3 < cuts.size():
					var s4: float = cuts[i + 3][1]
					var hh: float = minf(h0, th.call(s4, wq))
					if solid.call(s4 - 0.1):
						S.low.quad([W.call(s0, sd * LARG, maxf(lo0, -1.5)), W.call(s4, sd * LARG, maxf(_intrados(s4), -1.5)), W.call(s4, sd * LARG, hh), W.call(s0, sd * LARG, hh)], _v3(ox * sd, 0), GRIS, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 1)
	# --- avant-becs des piles
	for k in ARCHES.size() - 1:
		var s0: float = ARCHES[k][1]
		var s1: float = ARCHES[k + 1][0]
		var sm := (s0 + s1) * 0.5
		for sd in [1.0, -1.0]:
			var h: float = minf(3.3, _ruine(sm) - 0.35)
			if h < 0.5:
				continue
			var A: Vector2 = ax * s0 + ox * sd * LARG
			var Z: Vector2 = ax * s1 + ox * sd * LARG
			var T: Vector2 = ax * sm + ox * sd * (LARG + 2.3)
			var pl := [A, T, Z] if sd > 0.0 else [Z, T, A]
			_wall(S, pl, h, {"bas": -7.0, "fruit": 0.0, "trous": 0.02})
			# chaperon pyramidal
			var pk := _v3(ax * sm + ox * sd * (LARG + 0.02), minf(h + 1.5, maxf(_ruine(sm) - 0.1, h + 0.1)))
			for q in 2:
				var a := _v3(pl[q], h)
				var z := _v3(pl[q + 1], h)
				var nn := (z - a).cross(pk - a).normalized()
				if nn.y < 0.0:
					nn = -nn
				for e in 3:
					var f0 := e / 3.0
					var f1 := (e + 1) / 3.0
					S.cell([a.lerp(pk, f0), z.lerp(pk, f0), z.lerp(pk, f1), a.lerp(pk, f1)], nn, S.stone_tint(), 0.0, 1.0)
				S.b(S.far, pk).quad([a, z, pk, pk], nn, GRIS, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 0)
	# --- parapets sur les parties entieres
	for seg in [[-L, -39.6], [60.6, L]]:
		var m := maxi(2, roundi((seg[1] - seg[0]) / 6.0))
		for sd in [1.0, -1.0]:
			for q in m:
				var a := lerpf(seg[0], seg[1], float(q) / m)
				var z := lerpf(seg[0], seg[1], float(q + 1) / m)
				_para_pente(S, W, a, z, sd)
	# --- boulis dans l'eau, au pied des piles et sous les arches tombees
	for g in [[-33.0, 26, 4.2, 0.75], [-20.0, 14, 4.0, -0.2], [-9.3, 16, 4.2, 0.7], [9.3, 18, 4.4, 0.5], [20.5, 12, 3.6, -0.2], [27.0, 10, 4.0, 0.3], [35.5, 30, 4.0, 0.95]]:
		for q in g[1]:
			var o := Vector2(clampf(S.rng.randfn(0.0, g[2] * 0.55), -3.4, 3.4), clampf(S.rng.randfn(0.0, 2.3), -3.8, 3.8))
			var fall := clampf(o.length() / 5.5, 0.0, 1.3)
			var sz := S.r(0.4, 0.85)
			S.boulder(W.call(g[0] + o.x, o.y, float(g[3]) + 0.25 - fall * 1.6), Vector3(sz, sz * S.r(0.5, 0.7), sz * S.r(0.55, 0.85)), 0.16, S.stone_tint())
	var bx := Basis(_v3(ax, 0), Vector3.UP, _v3(-ox, 0))
	_pan(S, W.call(34.4, -0.6, 0.75), bx * Basis(Vector3(0.3, 0.5, 1).normalized(), 0.5), 6.5, 1.1, 6)
	_pan(S, W.call(-33.2, 0.8, 0.55), bx * Basis(Vector3(-0.5, 0.4, 1).normalized(), -0.42), 6.5, 1.35, 5)
	return S.node("PontDetruit", _mat())

## Morceau d'arc tombe d'un seul tenant : voussoirs restes colles
static func _pan(S: Site, c: Vector3, ba: Basis, rr: float, a0: float, cnt: int) -> void:
	for v in cnt:
		for w in 3:
			var cc := []
			var an0 := a0 + v * 0.62 / rr
			var dj := S.r(-0.05, 0.05)
			for q in 8:
				var an := an0 + (0.62 / rr if q & 1 else 0.0)
				var ra := rr + (0.8 if q & 2 else 0.0) + dj
				cc.append(c + ba * Vector3(cos(an) * ra, sin(an) * ra - rr, w * 1.1 - 1.65 + (1.1 if q & 4 else 0.0)))
			var tt := S.stone_tint()
			S.block(cc, 0.045, tt)
			S.raw(cc, tt)

static func _para_pente(S: Site, W: Callable, a: float, z: float, sd: float) -> void:
	var cnt := roundi((z - a) / 1.3)
	for q in cnt:
		var s0 := lerpf(a, z, float(q) / cnt)
		var s1 := lerpf(a, z, float(q + 1) / cnt)
		var h := 0.75
		if S.rng.randf() < 0.07:
			continue
		var c := []
		var cc := []
		for e in 8:
			var s := s1 if e & 1 else s0
			var y := _tablier(s)
			var o := sd * ((LARG + 0.03) if e & 4 else (LARG - 0.42))
			c.append(W.call(s, o, y + (h if e & 2 else -0.12)))
			var o2 := sd * ((LARG + 0.12) if e & 4 else (LARG - 0.5))
			cc.append(W.call(s, o2, y + h + (0.2 if e & 2 else 0.0)))
		S.block(c, 0.035, S.stone_tint(), 0.0, 4 | 8)
		S.block(cc, 0.04, S.stone_tint(1.07))
		var n := (W.call(0.0, sd, 0.0) as Vector3)
		var fb: Buf = S.b(S.far, c[0])
		for f in [[4, 5, 7, 6, n], [0, 1, 3, 2, -n], [2, 3, 7, 6, Vector3.UP]]:
			fb.quad([c[f[0]], c[f[1]], c[f[2]] + Vector3(0, 0.2, 0), c[f[3]] + Vector3(0, 0.2, 0)], f[4], GRIS, [Vector2(s0, 0), Vector2(s1, 0), Vector2(s1, h), Vector2(s0, h)], 1)

# ---------------------------------------------------------------- API
## Tout, origine au centre du port principal : poser le noeud en (-400, 0, 1000), sans rotation ni echelle.
static func build(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "DiguePorts"
	for e in [[build_port1(seed), PORT1], [build_port2(seed), PORT2], [build_pont(seed), PONT]]:
		var n: Node3D = e[0]
		n.position = _v3(e[1] - PORT1, 0)
		root.add_child(n)
	return root

## talus de blocs au pied, cote large (hw > 0 : a gauche du trace), entre les distances d0 et d1
static func _obs_enroch(out: Array, line: Array, hw: float, d0: float, d1: float, off: Vector2) -> void:
	var lm := _offset(line, hw)
	var run := 0.0
	for i in lm.size() - 1:
		var L: float = lm[i].distance_to(lm[i + 1])
		var u: Vector2 = (lm[i + 1] - lm[i]) / L
		var n := _left(u) * signf(hw) * 2.4
		var a := clampf(d0 - run, 0.0, L)
		var z := clampf(d1 - run, 0.0, L)
		if z > a:
			out.append([lm[i] + u * a + n + off, lm[i] + u * z + n + off, 3.0, 1.6, "Touché les rochers"])
		run += L

static func _obs_line(out: Array, line: Array, hw: float, h: float, msg: String, off: Vector2) -> void:
	for i in line.size() - 1:
		out.append([line[i] + off, line[i + 1] + off, hw, h, msg])

## [a, b, demi_largeur, hauteur_du_dessus, message], repere de build()
static func obstacles() -> Array:
	var out := []
	var o2 := PORT2 - PORT1
	var op := PONT - PORT1
	_obs_line(out, DIGUE1, 5.4, DECK1 + 1.6, "Touché la digue", Vector2.ZERO)
	out.append([DIGUE1[-1], DIGUE1[-1], 7.0, DECK1 + 8.0, "Touché la digue"])
	_obs_enroch(out, DIGUE1, 5.0, 14.0, 92.0, Vector2.ZERO)
	_obs_line(out, _offset(QUAI1, -4.5), 4.9, DECK1, "Touché le quai", Vector2.ZERO)
	out.append([Vector2(-156.75, -44), Vector2(-156.75, -24), 3.5, DECK1, "Touché la cale"])
	out.append([Vector2(-156.75, -24), Vector2(-156.75, -13), 3.5, 1.2, "Touché la cale"])
	var q3: Vector2 = (QUAI1[3] - QUAI1[2]).normalized()
	for e in [[Vector2(-160, 40), Vector2(0, 1), Vector2(1, 0), DECK1], [QUAI1[2] + q3 * 60.0, q3, _left(q3), DECK1], [Vector2(60, 108), Vector2(1, 0), Vector2(0, -1), DECK1], [Vector2(84.7, -24) + o2, (QUAI2[0] - QUAI2[1]).normalized(), Vector2(-1, 0.06).normalized(), DECK2]]:
		out.append([e[0] - e[1] * 0.5 + e[2] * 0.8, e[0] + e[1] * (0.31 * int((e[3] + 1.0) / 0.2) - 0.6) + e[2] * 0.8, 0.9, e[3] * 0.5, "Touché l'escalier"])
	out.append([FEU_ROUGE1, FEU_ROUGE1, 8.4, 1.2, "Touché les rochers"])
	out.append([FEU_ROUGE1, FEU_ROUGE1, 5.0, 11.0, "Touché le feu"])
	for x in [-14.0, 32.0]:
		out.append([Vector2(x, 92), Vector2(x, 44), 1.4, 0.8, "Touché le ponton"])
		for s in 4:
			var yy: float = 92.0 - 48.0 * (s + 0.6) / 4.0
			out.append([Vector2(x - 9.2, yy), Vector2(x + 9.2, yy), 0.7, 0.8, "Touché le ponton"])
	_obs_line(out, DIGUE2, 4.4, DECK2 + 1.6, "Touché la digue", o2)
	out.append([DIGUE2[-1] + o2, DIGUE2[-1] + o2, 6.0, DECK2 + 8.0, "Touché la digue"])
	_obs_enroch(out, DIGUE2, -4.0, 8.0, 80.0, o2)
	_obs_line(out, _offset(QUAI2, -3.0), 3.4, DECK2, "Touché le quai", o2)
	out.append([Vector2(4, -65.5) + o2, Vector2(-18, -65.5) + o2, 2.8, DECK2, "Touché la cale"])
	var pd := Vector2(-0.41, 0.91).normalized()
	out.append([Vector2(46, -39) + o2, Vector2(46, -39) + pd * 34.0 + o2, 1.4, 0.8, "Touché le ponton"])
	for s in 3:
		var c := Vector2(46, -39) + pd * 34.0 * (s + 0.6) / 3.0 + o2
		out.append([c - _left(pd) * 9.2, c + _left(pd) * 9.2, 0.7, 0.8, "Touché le ponton"])
	# pont : culees, piles (les arches entieres se passent dessous), eboulis
	var ax: Vector2 = (PONT_AXE[1] - PONT_AXE[0]).normalized()
	var ox := _left(ax)
	for e in [[-80.0, -70.4], [70.4, 80.0]]:
		out.append([ax * e[0] + op, ax * e[1] + op, LARG + 0.2, 8.0, "Touché le pont"])
	for k in ARCHES.size() - 1:
		var sm: float = (ARCHES[k][1] + ARCHES[k + 1][0]) * 0.5
		out.append([ax * sm - ox * (LARG + 0.9) + op, ax * sm + ox * (LARG + 0.9) + op, 2.0, maxf(_ruine(sm), 0.8), "Touché la pile du pont"])
	for s in [-33.0, -20.0, -9.3, 9.3, 20.5, 27.0, 35.5]:
		out.append([ax * s - ox * 1.4 + op, ax * s + ox * 1.4 + op, 3.7, 1.6 if absf(s) > 30.0 else 0.8, "Touché les ruines"])
	return out

## Places a quai pour des bateaux : [position, cap en radians autour de Y], repere de build()
static func moorings() -> Array:
	var out := []
	for x in [-14.0, 32.0]:
		for s in 4:
			for sd in [-1.0, 1.0]:
				out.append([Vector2(x + sd * 5.2, 92.0 - 48.0 * (s + 0.6) / 4.0 + 2.6), PI * 0.5])
	out.append([Vector2(-156.6, 58), 0.0])
	out.append([Vector2(84, 105.6), PI * 0.5])
	out.append([Vector2(-24, -121.0), PI * 0.5])
	return out
