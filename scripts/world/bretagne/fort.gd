extends RefCounted
## Fort en pleine mer (map Bretagne), d'après la photo 5_fort_en_mer : deux bastions très inclinés, courtine à porte
## rouge, logis à toit d'ardoise couvert de lichen, batterie arrondie à l'arrière, trois tourelles, roche déchiquetée.
## Repère : mètres, Y haut, porte vers -Z, y 0 = sol de la roche, soit 5 m au-dessus de la mer (mer à y = SEA).
## Travail en (u, v) : u = droite vue du large, v = profondeur ; x = -u, z = v.
## COLOR.rgb = teinte, COLOR.a = matière (constantes M_*). UV = mètres le long du mur et en hauteur.
## UV2.x = hauteur au-dessus de la roche (humidité), UV2.y = tirage propre à la pièce.

const FOOTPRINT := Vector2(84.0, 88.0)
const FOUNDATION := 14.0
const SEA := -5.0
const TOP := 10.0            # cordon et terre-plein
const LOD1_AT := 250.0
const LOD2_AT := 900.0

const M_WALL := 0.0
const M_STONE := 0.1
const M_SLATE := 0.2
const M_WOOD := 0.3
const M_PAINT := 0.4
const M_PAVE := 0.5
const M_IRON := 0.6
const M_ROCK := 0.7
const M_DARK := 0.9

const ARC_N := 14
const LG_U := 13.8           # demi-longueur du logis
const LG_F := -14.0          # façade (dans le plan de la courtine)
const LG_B := -2.6
const EAVE := 17.2
const DOOR_Y := 7.6

const W := Color(1, 1, 1)


class B:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var t := PackedVector2Array()
	var t2 := PackedVector2Array()
	var ix := PackedInt32Array()

	func vert(p: Vector3, nn: Vector3, col: Color, uv: Vector2, uv2: Vector2) -> int:
		v.append(p); n.append(nn); c.append(col); t.append(uv); t2.append(uv2)
		return v.size() - 1

	## triangle orienté vers l'extérieur selon les normales (faces avant en sens horaire)
	func tri(a: int, b: int, d: int) -> void:
		var g := (v[b] - v[a]).cross(v[d] - v[a])
		if g.length_squared() < 1e-10:
			return
		if g.dot(n[a] + n[b] + n[d]) > 0.0:
			ix.append_array([a, d, b])
		else:
			ix.append_array([a, b, d])

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3, col: Color, uv: Rect2, k: Vector2) -> void:
		var g := (d - a).cross(e - b)
		if g.length_squared() < 1e-9:
			return
		g = g.normalized()
		if g.dot(out) < 0.0:
			g = -g
		var i := v.size()
		vert(a, g, col, uv.position, k)
		vert(b, g, col, uv.position + Vector2(uv.size.x, 0), k)
		vert(d, g, col, uv.position + uv.size, k)
		vert(e, g, col, uv.position + Vector2(0, uv.size.y), k)
		tri(i, i + 1, i + 2)
		tri(i, i + 2, i + 3)

	## prisme : contour bas et haut (même nombre de points), dessus et dessous facultatifs
	func prism(lo: Array, hi: Array, col: Color, k: Vector2, cap := true, under := false) -> void:
		var m := Vector3.ZERO
		for p in lo: m += p
		for p in hi: m += p
		m /= float(lo.size() * 2)
		var s := 0.0
		for i in lo.size():
			var j := (i + 1) % lo.size()
			var l: float = (lo[j] - lo[i]).length()
			var f: Vector3 = (lo[i] + lo[j] + hi[i] + hi[j]) * 0.25 - m
			quad(lo[i], lo[j], hi[j], hi[i], f, col, Rect2(s, lo[i].y, l, hi[i].y - lo[i].y), k)
			s += l
		if lo.size() == 4:
			if cap:
				quad(hi[0], hi[1], hi[2], hi[3], Vector3.UP, col, Rect2(0, 0, (hi[1] - hi[0]).length(), (hi[2] - hi[1]).length()), k)
			if under:
				quad(lo[0], lo[1], lo[2], lo[3], Vector3.DOWN, col, Rect2(0, 0, 1, 1), k)

	## boîte orientée : centre, demi-axes ; ch = chanfrein des arêtes du dessus
	func box(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, col: Color, k: Vector2, ch := 0.0, under := true) -> void:
		var lo := [o - ax - ay - az, o + ax - ay - az, o + ax - ay + az, o - ax - ay + az]
		if ch <= 0.0:
			prism(lo, [lo[0] + ay * 2, lo[1] + ay * 2, lo[2] + ay * 2, lo[3] + ay * 2], col, k, true, under)
			return
		var up := ay.normalized() * ch
		var hi: Array = []
		for p in lo: hi.append(p + ay * 2.0 - up)
		prism(lo, hi, col, k, false, under)
		var ix2 := ax.normalized() * ch
		var iz2 := az.normalized() * ch
		var tp := [hi[0] + up + ix2 + iz2, hi[1] + up - ix2 + iz2, hi[2] + up - ix2 - iz2, hi[3] + up + ix2 - iz2]
		for i in 4:
			var j := (i + 1) % 4
			quad(hi[i], hi[j], tp[j], tp[i], (hi[i] + hi[j]) * 0.5 - o, col, Rect2(0, 0, 1, ch), k)
		quad(tp[0], tp[1], tp[2], tp[3], ay, col, Rect2(0, 0, ax.length() * 2, az.length() * 2), k)

	## solide de révolution : profil [rayon, abscisse], axe quelconque, normales lissées
	func lathe(o: Vector3, axis: Vector3, prof: Array, seg: int, col: Color, k: Vector2) -> void:
		var a := axis.normalized()
		var e1 := a.cross(Vector3.UP if absf(a.y) < 0.9 else Vector3.RIGHT).normalized()
		var e2 := a.cross(e1)
		for r in prof.size() - 1:
			var p0: Vector2 = prof[r]
			var p1: Vector2 = prof[r + 1]
			var d := p1 - p0
			if d.length() < 1e-5:
				continue
			var nr := Vector2(d.y, -d.x).normalized()
			var base := v.size()
			for s in seg + 1:
				var th := TAU * float(s) / float(seg)
				var rd := e1 * cos(th) + e2 * sin(th)
				var nn := (rd * nr.x + a * nr.y).normalized()
				vert(o + rd * p0.x + a * p0.y, nn, col, Vector2(th * maxf(p0.x, p1.x), (o + a * p0.y).y), k)
				vert(o + rd * p1.x + a * p1.y, nn, col, Vector2(th * maxf(p0.x, p1.x), (o + a * p1.y).y), k)
			for s in seg:
				var i := base + s * 2
				tri(i, i + 1, i + 3)
				tri(i, i + 3, i + 2)

	func mesh(mat: Material) -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = t
		arr[Mesh.ARRAY_TEX_UV2] = t2
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, mat)
		return m


# ---------------------------------------------------------------- outils

static func _p(u: float, y: float, v: float) -> Vector3:
	return Vector3(-u, y, v)

static func _q(p: Vector2, y: float) -> Vector3:
	return Vector3(-p.x, y, p.y)

static func _m(kind: float, col := W) -> Color:
	return Color(col.r, col.g, col.b, kind)

static func _h(a: float, b := 0.0) -> float:
	return fposmod(sin(a * 127.1 + b * 311.7) * 43758.5453, 1.0)

## Contour du rempart au niveau du cordon (u, v). Fruit (pente du mur) par arête.
static func _plan() -> Dictionary:
	var p: Array[Vector2] = [Vector2(-9, -14), Vector2(-10, -22), Vector2(-23, -25), Vector2(-27, -12), Vector2(-21, -6)]
	var b: Array[float] = [0.10, 0.20, 0.20, 0.17, 0.10]
	for i in ARC_N + 1:
		var a := PI - PI * float(i) / float(ARC_N)
		p.append(Vector2(cos(a) * 21.0, 10.0 + sin(a) * 19.0))
		b.append(0.10)
	p.append_array([Vector2(21, -6), Vector2(27, -12), Vector2(23, -25), Vector2(10, -22), Vector2(9, -14)])
	b.append_array([0.10, 0.17, 0.20, 0.20, 0.0])
	b[4 + ARC_N + 1] = 0.10
	return {"p": p, "b": b}

## Décale chaque arête i (p[i] vers p[i+1]) de off[i] vers l'extérieur, coins en onglet.
static func _offset(p: Array[Vector2], off: Array) -> Array[Vector2]:
	var n := p.size()
	var out: Array[Vector2] = []
	for i in n:
		var a := p[(i - 1 + n) % n]
		var b := p[i]
		var c := p[(i + 1) % n]
		var d0 := (b - a).normalized()
		var d1 := (c - b).normalized()
		var n0 := _nout(d0)
		var n1 := _nout(d1)
		var o0: float = off[(i - 1 + n) % n]
		var o1: float = off[i]
		var cr := d0.cross(d1)
		if absf(cr) < 0.02:
			out.append(b + (n0 * o0 + n1 * o1) * 0.5)
		else:
			var a0 := b + n0 * o0
			var a1 := b + n1 * o1
			out.append(a0 + d0 * ((a1 - a0).cross(d1) / cr))
	return out

## Normale extérieure : le contour part de la courtine vers la gauche puis l'arrière.
static func _nout(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)

static func _const(n: int, x: float) -> Array:
	var a := []
	a.resize(n)
	a.fill(x)
	return a

static func _scaled(b: Array, k: float) -> Array:
	var a := []
	for x in b: a.append(x * k)
	return a

## Distance signée au rempart (négatif dedans) et point le plus proche sur le contour.
static func _sd(p: Array[Vector2], q: Vector2) -> float:
	var d := 1e9
	for i in p.size():
		var c := Geometry2D.get_closest_point_to_segment(q, p[i], p[(i + 1) % p.size()])
		d = minf(d, c.distance_squared_to(q))
	d = sqrt(d)
	return -d if Geometry2D.is_point_in_polygon(q, PackedVector2Array(p)) else d


# ---------------------------------------------------------------- roche

static func _smax(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
	return lerpf(b, a, h) + k * h * (1.0 - h)

static var _nz: FastNoiseLite

static func _noise() -> FastNoiseLite:
	if _nz == null:
		_nz = FastNoiseLite.new()
		_nz.seed = 77
		_nz.frequency = 0.06
		_nz.fractal_octaves = 3
	return _nz

## Facettes de roche : cellules allongées dans le sens des diaclases, chacune à sa hauteur et sa pente.
static func _facet(q: Vector2, size: float, seed: float) -> Vector2:
	var r := q.rotated(0.45)
	var g := Vector2(r.x / size, r.y / (size * 0.55))
	var ip := g.floor()
	var d1 := 9.0
	var d2 := 9.0
	var best := Vector2.ZERO
	var bc := Vector2.ZERO
	for j in range(-1, 2):
		for i in range(-1, 2):
			var c := ip + Vector2(i, j)
			var o := c + Vector2(_h(c.x + seed, c.y), _h(c.y + seed, c.x + 7.0))
			var d := g.distance_to(o)
			if d < d1:
				d2 = d1
				d1 = d
				best = o
				bc = c
			elif d < d2:
				d2 = d
	var hh := _h(bc.x * 1.3 + seed, bc.y * 2.1) - 0.5
	var tl := Vector2(_h(bc.x, bc.y + seed) - 0.5, _h(bc.y, bc.x - seed) - 0.5)
	return Vector2(hh + (g - best).dot(tl) * 1.5, d2 - d1)     # hauteur, distance au joint

const REEFS := [[-34.0, -20.0, 5.0, 1.6], [-39.5, -9.0, 4.0, 0.9], [38.0, 4.0, 5.0, 1.5], [33.0, -26.0, 4.0, 1.2], [9.0, -37.0, 4.0, 0.7], [-29.0, 25.0, 5.0, 1.4], [18.0, 38.0, 5.0, 1.2]]

## Hauteur de la roche au point (u, v). d = distance au rempart. rough = amplitude des facettes.
static func _rock_h(q: Vector2, d: float, rough := 1.0, reefs := true) -> Vector2:
	var nz := _noise()
	var big := nz.get_noise_2d(q.x, q.y)
	var w := 8.5 + 5.0 * nz.get_noise_2d(q.x * 0.5 + 90.0, q.y * 0.5) + 2.5 * smoothstep(0.0, 25.0, q.y)
	w = maxf(w, 5.0)
	var foot := -1.4 + 1.4 * big + 1.2 * smoothstep(-10.0, 10.0, q.y) - 1.4 * smoothstep(16.0, 24.0, absf(q.x)) * smoothstep(-6.0, -20.0, q.y)
	var t := maxf(d, 0.0) / w
	var h := foot + (SEA - foot) * pow(t, 1.7)
	if t > 1.0:
		h = SEA - (t - 1.0) * w * 1.05 - 0.2
	# éperon devant la porte
	var e := Vector2((q.x - 1.0) / 13.0, (q.y + 15.0) / 17.5)
	var ed := e.length()
	h = _smax(h, 5.6 - 11.0 * pow(ed, 2.0), 1.6)
	for r in (REEFS if reefs else []):
		var rd := Vector2(q.x - r[0], (q.y - r[1]) * 1.4).length() / float(r[2])
		if rd < 1.6:
			h = _smax(h, SEA + float(r[3]) - (float(r[3]) + 1.5) * rd * rd, 0.6)
	var amp := rough * clampf(0.35 + d * 0.3, 0.35, 1.0) * (1.0 - 0.55 * smoothstep(SEA - 2.0, SEA - 8.0, h))
	var f1 := _facet(q, 5.2, 3.0)
	var f2 := _facet(q + Vector2(big, -big) * 2.0, 2.1, 11.0)
	h += clampf(f1.x * 2.4 + f2.x * 1.1, -1.5, 1.35) * amp
	# bancs inclinés : gradins francs dans le pendage
	var bed := h / 1.15 + q.dot(Vector2(0.21, 0.11)) + big * 0.8
	var fr := bed - floorf(bed)
	h += 1.15 * (smoothstep(0.3, 0.7, fr) - fr) * 0.85 * amp
	var crack := maxf(1.0 - smoothstep(0.0, 0.13, f1.y), 0.6 * (1.0 - smoothstep(0.0, 0.16, f2.y)))
	h -= crack * 0.55 * amp
	# replat dégagé au pied de l'escalier
	var pd := Vector2((q.x + 1.5) / 5.5, (q.y + 16.6) / 2.6).length()
	h = lerpf(h, 4.55 + 0.25 * f2.x, 1.0 - smoothstep(0.75, 1.25, pd))
	return Vector2(h, crack * minf(rough, 1.0))

static func _ground(pl: Array[Vector2], u: float, v: float) -> float:
	var q := Vector2(u, v)
	return _rock_h(q, _sd(pl, q)).x

static func _rock(b: B, pl: Array[Vector2], nt: int, nr: int, rough: float) -> void:
	var base := b.v.size()
	var cols := nt + 1
	# centre des rayons décalé vers l'avant ; départ sous les murs, arrivée au fond
	for i in cols:
		var a := TAU * float(i % nt) / float(nt)
		var dir := Vector2(cos(a), sin(a))
		var rf := 0.0
		for k in pl.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, dir * 90.0, pl[k], pl[(k + 1) % pl.size()])
			if hit != null:
				rf = maxf(rf, (hit as Vector2).length())
		# rentrant de la courtine : partir de la courtine et non des flancs
		var r1 := maxf(rf + 24.0, 40.0)
		if dir.y < 0.0:
			rf = lerpf(14.0 / absf(dir.y), rf, smoothstep(0.62, 1.1, absf(dir.x / dir.y)))
		var r0 := rf - 1.6
		for j in nr:
			var s := float(j) / float(nr - 1)
			var r := lerpf(r0, r1, pow(s, 1.15))
			var q := dir * r + Vector2(_h(float(i % nt), j) - 0.5, _h(j, float(i % nt)) - 0.5) * 0.24 * float(j > 0 and j < nr - 1)
			var d := _sd(pl, q)
			var h := _rock_h(q, d, rough)
			# surplombs légers : la paroi avance ou recule selon la hauteur
			var lat := _noise().get_noise_3d(q.x * 3.0, h.x * 6.0, q.y * 3.0) * 0.4 * rough * smoothstep(0.5, 3.0, d)
			b.vert(_q(q + dir * lat, h.x), Vector3.ZERO, _m(M_ROCK, Color(1.0 - 0.75 * h.y, h.y, 1)), Vector2(a * 32.0, h.x), Vector2(0, 0.5))
	for i in nt:
		for j in nr - 1:
			var p0 := base + i * nr + j
			var p1 := p0 + nr
			for tr in ([[p0, p1, p1 + 1], [p0, p1 + 1, p0 + 1]] if (i + j) % 2 == 0 else [[p0, p1, p0 + 1], [p1, p1 + 1, p0 + 1]]):
				var g: Vector3 = (b.v[tr[1]] - b.v[tr[0]]).cross(b.v[tr[2]] - b.v[tr[0]])
				if g.y < 0.0:
					g = -g
				for e in tr:
					b.n[e] += g
				b.ix.append_array([tr[0], tr[2], tr[1]] if (b.v[tr[1]] - b.v[tr[0]]).cross(b.v[tr[2]] - b.v[tr[0]]).y > 0.0 else tr)
	for j in nr:       # couture
		var s0: Vector3 = b.n[base + j] + b.n[base + nt * nr + j]
		b.n[base + j] = s0
		b.n[base + nt * nr + j] = s0
	for i in range(base, b.v.size()):
		b.n[i] = b.n[i].normalized()


# ---------------------------------------------------------------- remparts

## Murs inclinés, du cordon jusqu'aux fondations. La courtine (dernière arête) est faite avec la façade.
static func _walls(b: B, pl: Array[Vector2], bat: Array, step: float, bot: float) -> void:
	var n := pl.size()
	var ny := maxi(1, int(round((TOP - bot) / step)))
	var rings: Array = []
	for r in ny + 1:
		var y := TOP - (TOP - bot) * float(r) / float(ny)
		# le fruit se creuse légèrement vers le pied
		var k := (TOP - y) + 0.012 * (TOP - y) * (TOP - y)
		rings.append([y, _offset(pl, _scaled(bat, k))])
	var s := 0.0
	for i in n - 1:
		var j := i + 1
		var len := (pl[j] - pl[i]).length()
		var nx := maxi(1, int(round(len / step)))
		var nn2 := _nout((pl[j] - pl[i]).normalized())
		var smooth_arc := i >= 5 and i < 5 + ARC_N
		var nb: float = bat[i]
		# au loin plus d'ombre portée : flancs de la courtine assombris d'office
		var sh := Color(0.5, 0.52, 0.56) if step > 2.0 and i == 0 else W
		var nm := Vector3(-nn2.x, nb, nn2.y).normalized()
		var base := b.v.size()
		for r in ny + 1:
			var y: float = rings[r][0]
			var a: Vector2 = rings[r][1][i]
			var c: Vector2 = rings[r][1][j]
			for x in nx + 1:
				var f := float(x) / float(nx)
				var q := a.lerp(c, f)
				var nv := nm
				if smooth_arc:
					var rad := Vector2(q.x / 21.0, (q.y - 10.0) / 19.0).normalized()
					nv = Vector3(-rad.x, nb, rad.y).normalized()
				# murs anciens : ventres et creux de quelques centimètres
				var edge := float(x > 0 and x < nx and r > 0)
				q += nn2 * _noise().get_noise_3d(q.x * 4.0, y * 5.0, q.y * 4.0) * 0.16 * edge
				var g := y - _ground_cheap(q)
				b.vert(_q(q, y), nv, _m(M_WALL, sh), Vector2(s + f * len, y), Vector2(g, 0.5))
		for r in ny:
			for x in nx:
				var p := base + r * (nx + 1) + x
				b.tri(p, p + 1, p + nx + 2)
				b.tri(p, p + nx + 2, p + nx + 1)
		s += len

## Pied du mur sans les facettes (assez juste pour la bande humide).
static func _ground_cheap(q: Vector2) -> float:
	var foot := -1.4 + 1.2 * smoothstep(-10.0, 10.0, q.y) - 1.4 * smoothstep(16.0, 24.0, absf(q.x)) * smoothstep(-6.0, -20.0, q.y)
	var e := Vector2((q.x - 1.0) / 13.0, (q.y + 15.0) / 17.5).length()
	return _smax(foot, 5.6 - 11.0 * e * e, 1.6)

## Chaînes d'angle : gros blocs taillés, longs et courts en alternance, à fleur du parement.
static func _quoins(b: B, pl: Array[Vector2], bat: Array) -> void:
	var n := pl.size()
	for i in [1, 2, 3, 4, 5 + ARC_N, 6 + ARC_N, 7 + ARC_N, 8 + ARC_N]:
		var dp := (pl[i] - pl[i - 1]).normalized()
		var dn := (pl[(i + 1) % n] - pl[i]).normalized()
		if dp.cross(dn) * _nout(dp).cross(dp) > 0.0 and i in [4, 5 + ARC_N]:
			continue      # angle rentrant
		var y := TOP - 0.18
		var k := 0
		while y > _ground_cheap(pl[i]) - 2.2:
			var hh := 0.5 + 0.16 * _h(i, k)
			var y0 := y - hh
			var la := 0.95 + 0.25 * _h(k, i)
			var lb := 0.52 + 0.15 * _h(k, i + 9)
			if k % 2 == 1:
				var tmp := la
				la = lb
				lb = tmp
			var out := 0.03 + 0.035 * _h(k * 3.1, i)
			var gap := 0.018
			var rows: Array = []
			for yy in [y0 + gap, y - gap]:
				var dd: float = TOP - yy
				var kk: float = dd + 0.012 * dd * dd
				var o := _scaled(bat, kk)
				rows.append(_offset(pl, _add(o, out))[i])
			var lo: Vector2 = rows[0]
			var hi: Vector2 = rows[1]
			var tint := 0.9 + 0.2 * _h(k, i * 5.0)
			var col := _m(M_STONE, Color(tint, tint * 0.985, tint * 0.95))
			var kk2 := Vector2(y0 - _ground_cheap(lo), _h(i, k + 3))
			var ins := -(dn - dp).normalized() * 0.0
			# plan : coin, le long de l'arête suivante, vers l'intérieur, le long de la précédente
			var inn := (_nout(dp) + _nout(dn)).normalized() * -0.3
			var lp := [_q(lo - dp * la, y0 + gap), _q(lo + ins, y0 + gap), _q(lo + dn * lb, y0 + gap), _q(lo + dn * lb + inn, y0 + gap), _q(lo - dp * la + inn, y0 + gap)]
			var hp := [_q(hi - dp * la, y - gap), _q(hi + ins, y - gap), _q(hi + dn * lb, y - gap), _q(hi + dn * lb + inn, y - gap), _q(hi - dp * la + inn, y - gap)]
			# deux faces vues, retours et dessus
			for e in [0, 1]:
				var nn := _nout(dp if e == 0 else dn)
				var bev := 0.035
				var a0: Vector3 = lp[e]
				var a1: Vector3 = lp[e + 1]
				var a2: Vector3 = hp[e + 1]
				var a3: Vector3 = hp[e]
				var o3 := Vector3(-nn.x, 0.1, nn.y)
				var dr := (a1 - a0).normalized() * bev
				var ur := Vector3.UP * bev
				var off := -o3 * bev
				var c0 := a0 + dr + ur
				var c1 := a1 + ur - (dr if e == 1 else Vector3.ZERO)
				var c2 := a2 - ur - (dr if e == 1 else Vector3.ZERO)
				var c3 := a3 + dr - ur
				if e == 1:
					c0 = a0 + ur
					c3 = a3 - ur
				else:
					c1 = a1 + ur
					c2 = a2 - ur
				b.quad(c0, c1, c2, c3, o3, col, Rect2(0, 0, 1, 1), kk2)
				b.quad(a3 + off, a2 + off, c2, c3, Vector3.UP + o3, col, Rect2(0, 0, 1, 1), kk2)
				b.quad(a0 + off, a1 + off, c1, c0, Vector3.DOWN + o3, col, Rect2(0, 0, 1, 1), kk2)
				if e == 0:
					b.quad(a0 + off * 2.0, a3 + off * 2.0, c3, c0, o3 - dr, col, Rect2(0, 0, 1, 1), kk2)
				else:
					b.quad(a1 + off * 2.0, a2 + off * 2.0, c2, c1, o3 + dr, col, Rect2(0, 0, 1, 1), kk2)
			y = y0
			k += 1

static func _add(a: Array, x: float) -> Array:
	var o := []
	for e in a: o.append(e + x)
	return o

## Moulure filée le long du contour : profil [saillie, hauteur].
static func _mould(b: B, pl: Array[Vector2], prof: Array, col: Color, seg: float, skip_u := -1.0) -> void:
	var n := pl.size()
	for r in prof.size() - 1:
		var p0: Vector2 = prof[r]
		var p1: Vector2 = prof[r + 1]
		var o0 := _offset(pl, _const(n, p0.x))
		var o1 := _offset(pl, _const(n, p1.x))
		var s := 0.0
		for i in n:
			var j := (i + 1) % n
			var a0 := o0[i]
			var b0 := o0[j]
			var len := (b0 - a0).length()
			var nx := maxi(1, int(round(len / seg)))
			var nn := _nout((pl[j] - pl[i]).normalized())
			for x in nx:
				var f0 := float(x) / nx
				var f1 := float(x + 1) / nx
				var qa := a0.lerp(b0, f0)
				var qb := a0.lerp(b0, f1)
				if skip_u > 0.0 and i == n - 1 and absf((qa.x + qb.x) * 0.5) < skip_u:
					continue
				var tint := 0.9 + 0.18 * _h(x + i * 17.0, 3.0)
				var cc := Color(col.r * tint, col.g * tint, col.b * tint, col.a)
				var d := p1 - p0
				var out := Vector3(-nn.x * d.y, -d.x, nn.y * d.y)
				b.quad(_q(qa, p0.y), _q(qb, p0.y), _q(o1[i].lerp(o1[j], f1), p1.y), _q(o1[i].lerp(o1[j], f0), p1.y), out, cc, Rect2(s + f0 * len, p0.y, len / nx, 0.2), Vector2(9, _h(x, i)))
			s += len

const PAR_Y := 11.55       # dessus du parapet côté cour
const SILL := 10.62

## Parapet : merlons à embrasures ébrasées, dalles de couronnement, banquette.
static func _parapet(b: B, pl: Array[Vector2], detail: int) -> void:
	var n := pl.size()
	var th := 1.15
	var out_l := _offset(pl, _const(n, 0.02))
	var in_l := _offset(pl, _const(n, -th))
	var wall := _m(M_WALL)
	for i in n - 1:
		var j := i + 1
		var o0 := out_l[i]
		var o1 := out_l[j]
		var i0 := in_l[i]
		var i1 := in_l[j]
		if i == 0:        # contre le logis
			i0 = i0 + Vector2(0, 0)
		var len := (pl[j] - pl[i]).length()
		var cuts: Array = []
		var small := i in [1, 7 + ARC_N]
		if i >= 5 and i < 5 + ARC_N:
			if (i - 5) % 2 == 0 or detail == 0:
				cuts.append(0.5)
			if (i - 5) % 2 == 1:
				cuts.clear()
		elif small:
			cuts = [0.16, 0.33, 0.5, 0.67, 0.84]      # créneaux de fusillade, face au large
		elif i in [2, 6 + ARC_N]:
			cuts = [0.3, 0.7]
		elif len > 9.0:
			cuts = [0.2, 0.5, 0.8]
		elif len > 7.0:
			cuts = [0.55]
		if detail == 2:
			cuts = []
		var wo := (0.34 if small else 0.8) / len
		var wi := (0.24 if small else 0.36) / len
		var fo := [0.0]
		var fi := [0.0]
		for c in cuts:
			fo.append_array([c - wo, c + wo])
			fi.append_array([c - wi, c + wi])
		fo.append(1.0)
		fi.append(1.0)
		var s0 := float(i) * 13.0
		for m in range(0, fo.size(), 2):
			var a := o0.lerp(o1, fo[m])
			var c := o0.lerp(o1, fo[m + 1])
			var d := i0.lerp(i1, fi[m + 1])
			var e := i0.lerp(i1, fi[m])
			b.prism([_q(a, TOP), _q(c, TOP), _q(d, TOP), _q(e, TOP)], [_q(a, PAR_Y - 0.22), _q(c, PAR_Y - 0.22), _q(d, PAR_Y), _q(e, PAR_Y)], wall, Vector2(9, _h(i, m)), detail > 0)
			if detail == 0:
				_coping(b, a, c, d, e, i * 7 + m)
		# appuis des embrasures
		for m in range(1, fo.size() - 1, 2):
			var a := o0.lerp(o1, fo[m])
			var c := o0.lerp(o1, fo[m + 1])
			var d := i0.lerp(i1, fi[m + 1])
			var e := i0.lerp(i1, fi[m])
			var sl := 10.95 if small else SILL
			b.prism([_q(a, TOP), _q(c, TOP), _q(d, TOP), _q(e, TOP)], [_q(a, sl - 0.16), _q(c, sl - 0.16), _q(d, sl), _q(e, sl)], _m(M_STONE, Color(0.93, 0.92, 0.88)), Vector2(9, _h(m, i)))
	if detail == 0:
		var bk := _offset(pl, _const(n, -th - 0.75))
		for i in range(1, n - 2):
			b.prism([_q(in_l[i], TOP - 0.1), _q(in_l[i + 1], TOP - 0.1), _q(bk[i + 1], TOP - 0.1), _q(bk[i], TOP - 0.1)],
				[_q(in_l[i], TOP + 0.35), _q(in_l[i + 1], TOP + 0.35), _q(bk[i + 1], TOP + 0.35), _q(bk[i], TOP + 0.35)], _m(M_PAVE, Color(0.95, 0.95, 0.92)), Vector2(9, 0.5))

## Dalles de couronnement irrégulières sur un merlon a-c (dehors) d-e (dedans).
static func _coping(b: B, a: Vector2, c: Vector2, d: Vector2, e: Vector2, sd: int) -> void:
	var len := (c - a).length()
	var nx := maxi(1, int(round(len / 1.15)))
	var nn := ((a + c) - (d + e)).normalized() * 0.07
	var f := 0.0
	for x in nx:
		var f1 := 1.0 if x == nx - 1 else (float(x + 1) + 0.3 * (_h(x, sd) - 0.5)) / nx
		var g := 0.008 / len * 2.0
		var hh := 0.17 + 0.05 * _h(sd, x)
		var dz := 0.03 * (_h(x + 5, sd) - 0.5)
		var pa := a.lerp(c, f + g) + nn
		var pc := a.lerp(c, f1 - g) + nn
		var pd := e.lerp(d, f1 - g) - nn
		var pe := e.lerp(d, f + g) - nn
		var y0 := PAR_Y - 0.24
		var lo := [_q(pa, y0), _q(pc, y0), _q(pd, PAR_Y - 0.02), _q(pe, PAR_Y - 0.02)]
		var bev := 0.04
		var hi: Array = []
		var tp: Array = []
		var ctr := (pa + pc + pd + pe) * 0.25
		for k in 4:
			hi.append(lo[k] + Vector3(0, hh - bev + dz, 0))
			var q2: Vector2 = [pa, pc, pd, pe][k]
			q2 += (ctr - q2).normalized() * bev * 1.4
			tp.append(_q(q2, lo[k].y + hh + dz))
		var tint := 0.86 + 0.24 * _h(x * 3.0, sd)
		var col := _m(M_STONE, Color(tint, tint * 0.99, tint * 0.95))
		var k2 := Vector2(9, _h(sd, x + 2))
		b.prism(lo, hi, col, k2, false)
		for k in 4:
			var k1 := (k + 1) % 4
			b.quad(hi[k], hi[k1], tp[k1], tp[k], (hi[k] + hi[k1]) * 0.5 - _q(ctr, PAR_Y - 0.4), col, Rect2(0, 0, 1, 1), k2)
		b.quad(tp[0], tp[1], tp[2], tp[3], Vector3.UP, col, Rect2(0, 0, 1, 1), k2)
		f = f1

static func _deck(b: B, pl: Array[Vector2]) -> void:
	var p := _offset(pl, _const(pl.size(), -0.6))
	var idx := Geometry2D.triangulate_polygon(PackedVector2Array(p))
	var base := b.v.size()
	for q in p:
		b.vert(_q(q, TOP), Vector3.UP, _m(M_PAVE), q, Vector2(9, 0.5))
	for k in range(0, idx.size(), 3):
		b.tri(base + idx[k], base + idx[k + 1], base + idx[k + 2])


# ---------------------------------------------------------------- tourelles

static func _turret(b: B, c: Vector2, seg: int, detail: int) -> void:
	var o := _q(c, 0.0)
	var st := _m(M_STONE, Color(0.97, 0.95, 0.9))
	var k := Vector2(9, _h(c.x, c.y))
	# encorbellement en tores superposés, sur un culot
	var prof: Array = [Vector2(0.05, 7.5), Vector2(0.3, 7.6), Vector2(0.42, 7.85)]
	if detail == 0:
		for i in 4:
			var r := 0.5 + 0.23 * i
			var y := 8.0 + 0.47 * i
			prof.append_array([Vector2(r, y), Vector2(r + 0.17, y + 0.1), Vector2(r + 0.2, y + 0.24), Vector2(r + 0.12, y + 0.38)])
		prof.append(Vector2(1.38, 9.92))
	else:
		prof.append(Vector2(1.38, 9.9))
	b.lathe(o, Vector3.UP, prof, seg, st, k)
	b.lathe(o, Vector3.UP, [Vector2(1.38, 9.9), Vector2(1.44, 10.0), Vector2(1.38, 10.12), Vector2(1.24, 10.16)] if detail == 0 else [Vector2(1.38, 9.9), Vector2(1.24, 10.16)], seg, st, k)
	var wl := _m(M_WALL, Color(1.03, 1.02, 0.98))
	if detail > 0:
		b.lathe(o, Vector3.UP, [Vector2(1.24, 10.1), Vector2(1.24, 12.75)], seg, wl, k)
	else:
		# fût percé de meurtrières profondes
		var rr := 1.24
		for s in seg:
			var a0 := TAU * float(s) / seg
			var a1 := TAU * float(s + 1) / seg
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var dm := (d0 + d1).normalized()
			var slit := s % 4 == 1
			for y in ([[10.1, 11.25], [12.05, 12.75]] if slit else [[10.1, 12.75]]):
				b.quad(o + d0 * rr + Vector3.UP * y[0], o + d1 * rr + Vector3.UP * y[0], o + d1 * rr + Vector3.UP * y[1], o + d0 * rr + Vector3.UP * y[1], dm, wl, Rect2(a0 * rr, y[0], (a1 - a0) * rr, y[1] - y[0]), k)
			if slit:
				var w := (d1 - d0) * rr
				var tn := w.normalized()
				var p0 := o + d0 * rr + Vector3.UP * 11.25
				for side in 2:
					var a := p0 + w * (0.0 if side == 0 else 0.7)
					b.quad(a, a + w * 0.3, a + w * 0.3 + Vector3.UP * 0.8, a + Vector3.UP * 0.8, dm, st, Rect2(0, 0, 0.3, 0.8), k)
					var e := p0 + w * (0.3 if side == 0 else 0.7)
					b.quad(e, e - dm * 0.35, e - dm * 0.35 + Vector3.UP * 0.8, e + Vector3.UP * 0.8, tn if side == 0 else -tn, st, Rect2(0, 0, 0.3, 0.8), k)
				var f := p0 + w * 0.3
				b.quad(f, f + w * 0.4, f + w * 0.4 - dm * 0.35, f - dm * 0.35, Vector3.UP, st, Rect2(0, 0, 0.3, 0.3), k)
				var g := f - dm * 0.35
				b.quad(g, g + w * 0.4, g + w * 0.4 + Vector3.UP * 0.8, g + Vector3.UP * 0.8, dm, _m(M_DARK), Rect2(0, 0, 1, 1), k)
	# corniche, coupole de pierre, boule
	var dome: Array = [Vector2(1.24, 12.7), Vector2(1.45, 12.82), Vector2(1.47, 12.98), Vector2(1.36, 13.05)]
	var nd := 5 if detail == 0 else 2
	for i in range(1, nd + 1):
		var a := PI * 0.5 * float(i) / nd
		dome.append(Vector2(maxf(1.3 * cos(a), 0.12), 13.05 + 1.05 * sin(a)))
	b.lathe(o, Vector3.UP, dome, seg, st, k)
	if detail == 0:
		b.lathe(o, Vector3.UP, [Vector2(0.12, 14.05), Vector2(0.1, 14.2), Vector2(0.2, 14.3), Vector2(0.24, 14.44), Vector2(0.17, 14.6), Vector2(0.01, 14.68)], 8, st, k)


# ---------------------------------------------------------------- logis

## Façade percée. o = coin bas gauche, du = direction, nn = normale. holes : [s0, y0, s1, y1, profondeur, fond, teinte]
static func _facade(b: B, o: Vector3, du: Vector3, nn: Vector3, len: float, y0: float, y1: float, holes: Array, s_uv: float) -> void:
	var xs := [0.0, len]
	var ys := [y0, TOP, y1]
	for h in holes:
		xs.append_array([h[0], h[2]])
		ys.append_array([h[1], h[3]])
	xs.sort()
	ys.sort()
	var wall := _m(M_WALL)
	var at := func(s: float, y: float) -> Vector3: return Vector3(o.x, y, o.z) + du * s
	for i in xs.size() - 1:
		if xs[i + 1] - xs[i] < 0.01:
			continue
		for j in ys.size() - 1:
			if ys[j + 1] - ys[j] < 0.01:
				continue
			var mx: float = (xs[i] + xs[i + 1]) * 0.5
			var my: float = (ys[j] + ys[j + 1]) * 0.5
			var hole := false
			for h in holes:
				if mx > h[0] and mx < h[2] and my > h[1] and my < h[3]:
					hole = true
					break
			if hole:
				continue
			var a: Vector3 = at.call(xs[i], ys[j])
			var c: Vector3 = at.call(xs[i + 1], ys[j])
			var up: Vector3 = Vector3.UP * (ys[j + 1] - ys[j])
			var g := y0 if y0 > 5.0 else 4.0
			var base := b.v.size()
			b.quad(a, c, c + up, a + up, nn, wall, Rect2(s_uv + xs[i], ys[j], xs[i + 1] - xs[i], up.y), Vector2(9, 0.5))
			for e in range(base, b.v.size()):
				b.t2[e] = Vector2(b.v[e].y - g, 0.5)
	var st := _m(M_STONE, Color(0.98, 0.96, 0.9))
	for h in holes:
		var a: Vector3 = at.call(h[0], h[1])
		var c: Vector3 = at.call(h[2], h[1])
		var up: Vector3 = Vector3.UP * (h[3] - h[1])
		var dp: Vector3 = -nn * h[4]
		var k := Vector2(9, _h(h[0], h[1]))
		b.quad(a, a + dp, a + dp + up, a + up, du, st, Rect2(0, 0, h[4], up.y), k)
		b.quad(c, c + dp, c + dp + up, c + up, -du, st, Rect2(0, 0, h[4], up.y), k)
		b.quad(a, c, c + dp, a + dp, Vector3.UP, st, Rect2(0, 0, 1, 1), k)
		b.quad(a + up, c + up, c + dp + up, a + dp + up, Vector3.DOWN, st, Rect2(0, 0, 1, 1), k)
		b.quad(a + dp, c + dp, c + dp + up, a + dp + up, nn, h[5], Rect2(0, h[1], h[2] - h[0], up.y), k)
		_frame(b, a, c, up.y, du, nn, k)

## Encadrement en pierre taillée : linteau, appui, piédroits en blocs.
static func _frame(b: B, a: Vector3, c: Vector3, h: float, du: Vector3, nn: Vector3, k: Vector2) -> void:
	var w := (c - a).length()
	var big := w > 0.6
	var jw := 0.13 if big else 0.1
	var pr := 0.045
	var t0 := 0.92 + 0.16 * k.y
	var st := _m(M_STONE, Color(t0, t0 * 0.985, t0 * 0.94))
	var mid := (a + c) * 0.5
	var lh := 0.19 if big else 0.12
	b.box(mid + Vector3.UP * (h + lh) + nn * (pr - 0.05), du * (w * 0.5 + jw * 2 + 0.1), Vector3.UP * lh, nn * 0.05, st, k)
	b.box(mid + Vector3.DOWN * 0.09 + nn * (pr - 0.02), du * (w * 0.5 + jw * 1.6), Vector3.UP * 0.09, nn * 0.08, st, k)
	var nb := maxi(1, int(round(h / 0.5)))
	for s in 2:
		var x := a if s == 0 else c
		var sg := -1.0 if s == 0 else 1.0
		for i in nb:
			var ww := jw * (1.5 if (i + s) % 2 == 0 else 0.95)
			var hh := h / nb * 0.5
			var t1 := 0.9 + 0.2 * _h(i + s * 7.0, k.y)
			b.box(x + du * sg * ww + Vector3.UP * (hh * (2 * i + 1)) + nn * (pr - 0.06), du * ww, Vector3.UP * (hh - 0.012), nn * 0.05, _m(M_STONE, Color(t1, t1 * 0.985, t1 * 0.94)), k, 0.0, false)

static func _lodging(b: B, detail: int) -> void:
	var gl := _m(M_DARK)
	var red := _m(M_PAINT, Color(0.36, 0.02, 0.014))
	var shut := _m(M_WOOD, Color(0.62, 0.6, 0.56))
	var L := LG_U * 2.0
	var D := LG_B - LG_F
	var hf: Array = []
	var hb: Array = []
	var hs: Array = []
	if detail == 0:
		# façade du large : s croît avec u
		for i in 11:
			var s := 1.7 + i * 2.44
			if i in [5]:
				continue
			if i == 8 or i == 2:
				hf.append([s - 0.45, 13.9, s + 0.45, 15.3, 0.35, gl if i == 8 else shut])
			else:
				hf.append([s - 0.12, 14.1, s + 0.12, 15.2, 0.45, gl])
		for s in [3.0, 6.2, 9.4, 18.2, 21.4, 24.6]:
			hf.append([s - 0.12, 11.5, s + 0.12, 12.7, 0.45, gl])
		for s in [7.2, 9.6, 18.0, 20.4]:
			hf.append([s - 0.11, 7.3, s + 0.11, 8.4, 0.45, gl])
		hf.append([LG_U - 0.95, DOOR_Y, LG_U + 0.95, DOOR_Y + 3.0, 0.45, red])
		for s in [4.2, 13.8, 23.4]:
			hb.append([s - 0.65, TOP + 0.02, s + 0.65, TOP + 2.5, 0.35, _m(M_WOOD, Color(0.5, 0.4, 0.32))])
		for s in [1.6, 7.2, 10.4, 17.2, 20.4, 26.0]:
			hb.append([s - 0.45, 11.3, s + 0.45, 12.7, 0.3, gl])
		for i in 8:
			var s := 2.2 + i * 3.35
			hb.append([s - 0.42, 14.2, s + 0.42, 15.5, 0.3, shut if i in [1, 4, 6] else gl])
		for s in [2.6, 5.7, 8.8]:
			hs.append([s - 0.12, 14.1, s + 0.12, 15.2, 0.45, gl])
		hs.append([5.2, 11.4, 6.2, 12.8, 0.3, gl])
	_facade(b, _p(-LG_U, 0, LG_F), Vector3(-1, 0, 0), Vector3(0, 0, -1), L, -4.0 if detail < 2 else 2.0, EAVE, hf, 0.0)
	_facade(b, _p(-LG_U, 0, LG_B), Vector3(-1, 0, 0), Vector3(0, 0, 1), L, TOP, EAVE, hb, 40.0)
	_facade(b, _p(-LG_U, 0, LG_F), Vector3(0, 0, 1), Vector3(1, 0, 0), D, TOP, EAVE, hs, 80.0)
	_facade(b, _p(LG_U, 0, LG_F), Vector3(0, 0, 1), Vector3(-1, 0, 0), D, TOP, EAVE, hs, 100.0)
	if detail == 1:
		# au loin : ouvertures en aplats sombres, porte rouge
		var dk := _m(M_DARK)
		for i in 11:
			var u := -LG_U + 1.7 + i * 2.44
			b.box(_p(u, 14.6, LG_F), Vector3(0.4 if i == 8 else 0.1, 0, 0), Vector3.UP * 0.5, Vector3(0, 0, 0.02), dk, Vector2(9, 0), 0.0, false)
			if i % 2 == 0:
				b.box(_p(u, 12.1, LG_F), Vector3(0.1, 0, 0), Vector3.UP * 0.5, Vector3(0, 0, 0.02), dk, Vector2(9, 0), 0.0, false)
		for i in 8:
			b.box(_p(-LG_U + 2.2 + i * 3.35, 14.8, LG_B), Vector3(0.45, 0, 0), Vector3.UP * 0.65, Vector3(0, 0, 0.02), dk, Vector2(9, 0), 0.0, false)
	if detail >= 1:
		b.box(_p(0, DOOR_Y + 1.5, LG_F), Vector3(0.95, 0, 0), Vector3.UP * 1.5, Vector3(0, 0, 0.06), red, Vector2(9, 0), 0.0, false)
	var st := _m(M_STONE, Color(0.98, 0.96, 0.9))
	var box: Array[Vector2] = [Vector2(LG_U, LG_F), Vector2(-LG_U, LG_F), Vector2(-LG_U, LG_B), Vector2(LG_U, LG_B)]
	if detail == 0:
		_mould(b, box, [Vector2(0, EAVE - 0.5), Vector2(0.07, EAVE - 0.47), Vector2(0.1, EAVE - 0.36), Vector2(0.24, EAVE - 0.2), Vector2(0.34, EAVE - 0.16), Vector2(0.36, EAVE + 0.02), Vector2(0.0, EAVE + 0.06)], st, 1.4)
		_mould(b, box, [Vector2(0, 13.2), Vector2(0.06, 13.22), Vector2(0.06, 13.36), Vector2(0, 13.42)], st, 1.4)
		# chaînes d'angle du logis
		for c in 4:
			var q := box[c]
			var su := signf(q.x)
			var sv := 1.0 if q.y > -8.0 else -1.0
			for i in 13:
				var y := TOP + 0.28 + i * 0.52
				var lu := 0.42 if i % 2 == 0 else 0.24
				var lv := 0.24 if i % 2 == 0 else 0.42
				var t := 0.9 + 0.2 * _h(i, c)
				b.box(_p(q.x - su * (lu - 0.04), y, q.y - sv * (lv - 0.04)), Vector3(lu, 0, 0), Vector3.UP * 0.248, Vector3(0, 0, lv), _m(M_STONE, Color(t, t * 0.985, t * 0.94)), Vector2(9, _h(c, i)), 0.0, false)
		_door(b)
	_roof(b, detail)

static func _door(b: B) -> void:
	var st := _m(M_STONE, Color(1.04, 1.02, 0.96))
	var f := LG_F
	var k := Vector2(9, 0.4)
	var N := Vector3(0, 0, -1)
	# pilastres en bossages, entablement, fronton triangulaire
	for s in [-1.0, 1.0]:
		for i in 6:
			var t := 0.95 + 0.14 * _h(i, s + 4.0)
			b.box(_p(s * 1.42, DOOR_Y + 0.27 + i * 0.54, f - 0.13), Vector3(0.34, 0, 0), Vector3.UP * 0.25, N * 0.13, _m(M_STONE, Color(t, t * 0.98, t * 0.93)), k, 0.03, false)
		b.box(_p(s * 1.42, DOOR_Y + 3.34, f - 0.17), Vector3(0.42, 0, 0), Vector3.UP * 0.1, N * 0.17, st, k)
	b.box(_p(0, DOOR_Y + 3.62, f - 0.14), Vector3(1.86, 0, 0), Vector3.UP * 0.18, N * 0.14, st, k)
	b.box(_p(0, DOOR_Y + 3.88, f - 0.2), Vector3(2.06, 0, 0), Vector3.UP * 0.08, N * 0.2, st, k)
	var y := DOOR_Y + 3.96
	for d in [[2.06, 1.02, 0.12], [1.7, 0.84, 0.2]]:
		pass
	var fr := f - 0.12
	b.quad(_p(-1.95, y, fr), _p(1.95, y, fr), _p(0, y + 0.95, fr), _p(0, y + 0.95, fr), N, st, Rect2(0, 0, 4, 1), k)
	for s in [-1.0, 1.0]:
		var a := _p(s * 2.1, y, f)
		var c := _p(0, y + 1.02, f)
		var d := (c - a)
		var up := Vector3(-d.y, d.x, 0).normalized()
		if up.y < 0: up = -up
		b.box((a + c) * 0.5 + up * 0.07 + N * 0.2, d * 0.5, up * 0.08, N * 0.2, st, k)
	b.box(_p(0, y + 0.42, fr - 0.03), Vector3(0.28, 0, 0), Vector3.UP * 0.24, N * 0.04, _m(M_STONE, Color(0.8, 0.79, 0.75)), k)
	# vantaux : planches, traverses, pentures
	var red := _m(M_PAINT, Color(0.36, 0.02, 0.014))
	var iron := _m(M_IRON)
	for s in [-1.0, 1.0]:
		for i in 5:
			b.box(_p(s * (0.1 + i * 0.185), DOOR_Y + 1.5, f + 0.42), Vector3(0.086, 0, 0), Vector3.UP * 1.49, N * 0.03, red, Vector2(9, _h(i, s)), 0.0, false)
		for yy in [0.45, 1.55, 2.6]:
			b.box(_p(s * 0.52, DOOR_Y + yy, f + 0.38), Vector3(0.38, 0, 0), Vector3.UP * 0.045, N * 0.02, iron, k, 0.0, false)
	b.lathe(_p(0.16, DOOR_Y + 1.35, f + 0.36), N, [Vector2(0.05, 0), Vector2(0.06, 0.03), Vector2(0.02, 0.06)], 6, iron, k)
	b.box(_p(0, DOOR_Y - 0.1, f - 0.2), Vector3(1.8, 0, 0), Vector3.UP * 0.1, N * 0.3, st, k)

static func _roof(b: B, detail: int) -> void:
	var ov := 0.5
	var y0 := EAVE + 0.04
	var y1 := 20.5
	var u1 := LG_U + ov
	var f := LG_F - ov
	var r := LG_B + ov
	var vm := (f + r) * 0.5
	var hd := (r - f) * 0.5
	var ru := u1 - hd * 0.92         # demi-faîtage
	var cor := [Vector2(-u1, f), Vector2(u1, f), Vector2(u1, r), Vector2(-u1, r)]
	var rid := [Vector2(-ru, vm), Vector2(ru, vm), Vector2(ru, vm), Vector2(-ru, vm)]
	var rows := [26, 1, 1][detail] as int
	var col := _m(M_SLATE)
	for e in 4:
		var a: Vector2 = cor[e]
		var c: Vector2 = cor[(e + 1) % 4]
		var ra: Vector2 = rid[e]
		var rc: Vector2 = rid[(e + 1) % 4]
		var nn := Vector3(0, 1, -1) if e == 0 else (Vector3(-1, 1, 0) if e == 1 else (Vector3(0, 1, 1) if e == 2 else Vector3(1, 1, 0)))
		var slope := ((a + c) * 0.5 - (ra + rc) * 0.5).length()
		var sl := sqrt(slope * slope + (y1 - y0) * (y1 - y0))
		var along := (c - a).length()
		for i in rows:
			var f0 := float(i) / rows
			var f1 := float(i + 1) / rows
			var lift := 0.035 if detail == 0 else 0.0
			var nx := (10 if e % 2 == 0 else 4) if detail == 0 else 1
			for x in nx:
				var g0 := float(x) / nx
				var g1 := float(x + 1) / nx
				var q := func(g: float, ff: float, l: float) -> Vector3:
					var pp: Vector2 = a.lerp(c, g).lerp(ra.lerp(rc, g), ff)
					# charpente fatiguée : le toit ondule
					var sag := -0.12 * sin(PI * ff) * (0.6 + 0.4 * sin(pp.x * 0.7 + e)) if detail == 0 else 0.0
					return _q(pp, lerpf(y0, y1, ff) + l + sag)
				var p0: Vector3 = q.call(g0, f0, lift)
				var p1: Vector3 = q.call(g1, f0, lift)
				var p2: Vector3 = q.call(g1, f1, 0.0)
				var p3: Vector3 = q.call(g0, f1, 0.0)
				var base := b.v.size()
				b.quad(p0, p1, p2, p3, nn, col, Rect2(0, 0, 1, 1), Vector2(9, float(e) / 4.0))
				for w in range(base, b.v.size()):
					var pv := b.v[w]
					var ff := f0 if w - base < 2 else f1
					b.t[w] = Vector2((pv.x if e % 2 == 0 else pv.z) + e * 50.0, ff * sl)
				if detail == 0:
					var dn := Vector3.DOWN * lift
					b.quad(p0, p1, p1 + dn, p0 + dn, Vector3(nn.x, 0, nn.z), _m(M_SLATE, Color(0.45, 0.45, 0.45)), Rect2(0, 0.1, 1, 0.02), Vector2(9, float(e) / 4.0))
		if detail == 0:       # sous-face de l'égout
			b.quad(_q(a, y0), _q(c, y0), _q(c * Vector2(0.96, 1) + Vector2(0, 0.45 * signf(vm - c.y)), y0), _q(a * Vector2(0.96, 1) + Vector2(0, 0.45 * signf(vm - a.y)), y0), Vector3.DOWN, _m(M_WOOD, Color(0.35, 0.33, 0.3)), Rect2(0, 0, 1, 1), Vector2(9, 0))
	if detail == 0:
		# faîtage et arêtiers en tuiles demi-rondes scellées
		var lines := [[_q(rid[0], y1), _q(rid[1], y1)]]
		for e in 4:
			lines.append([_q(cor[e], y0 + 0.05), _q(rid[e], y1)])
		for l in lines:
			var d: Vector3 = l[1] - l[0]
			var m := int(d.length() / 0.42)
			var ax := d.normalized()
			var sd := ax.cross(Vector3.UP).normalized()
			var up := sd.cross(ax).normalized()
			for i in m:
				var p: Vector3 = l[0] + d * (float(i) / m) - Vector3.UP * 0.07 * sin(PI * float(i) / m)
				var e2 := ax * (d.length() / m * 1.08)
				var tl := up * 0.02
				var t := 0.75 + 0.3 * _h(i, d.x)
				var cc := _m(M_STONE, Color(t * 0.8, t * 0.76, t * 0.7))
				var pts := [sd * 0.17 - up * 0.03, sd * 0.11 + up * 0.1, up * 0.15, -sd * 0.11 + up * 0.1, -sd * 0.17 - up * 0.03]
				for z in 4:
					b.quad(p + pts[z] + tl, p + pts[z + 1] + tl, p + e2 + pts[z + 1], p + e2 + pts[z], pts[z] + pts[z + 1] + up * 0.05, cc, Rect2(0, 0, 1, 1), Vector2(9, _h(i, 5)))
	# souches de cheminée
	for h in [[-12.0, -8.3, 0.75, 0.5], [-3.6, -8.3, 0.7, 0.55], [12.0, -8.3, 0.75, 0.5]]:
		var o := _p(h[0], 0, h[1])
		var yb := 18.0
		var yt := 21.7
		var wall := _m(M_WALL, Color(0.97, 0.95, 0.9))
		b.box(o + Vector3.UP * (yb + yt) * 0.5, Vector3(h[2], 0, 0), Vector3.UP * (yt - yb) * 0.5, Vector3(0, 0, h[3]), wall, Vector2(9, 0.3), 0.0, false)
		var st := _m(M_STONE, Color(0.92, 0.9, 0.85))
		if detail < 2:
			b.box(o + Vector3.UP * (yt + 0.1), Vector3(h[2] + 0.12, 0, 0), Vector3.UP * 0.11, Vector3(0, 0, h[3] + 0.12), st, Vector2(9, 0.6), 0.04)
		if detail == 0:
			b.box(o + Vector3.UP * (yt - 0.45), Vector3(h[2] + 0.06, 0, 0), Vector3.UP * 0.06, Vector3(0, 0, h[3] + 0.06), st, Vector2(9, 0.2), 0.02)
			for s in [-0.33, 0.33]:
				b.lathe(o + Vector3(s, yt + 0.2, 0), Vector3.UP, [Vector2(0.17, 0), Vector2(0.14, 0.4), Vector2(0.17, 0.42), Vector2(0.17, 0.48), Vector2(0.11, 0.48), Vector2(0.1, 0.1)], 9, _m(M_STONE, Color(0.85, 0.52, 0.38)), Vector2(9, 0.1))


# ---------------------------------------------------------------- détails

static func _beam(b: B, p0: Vector3, p1: Vector3, w: float, h: float, col: Color, k := 0.5) -> void:
	var d := p1 - p0
	var a := d.normalized()
	var s := a.cross(Vector3.UP if absf(a.y) < 0.95 else Vector3.RIGHT).normalized()
	b.box((p0 + p1) * 0.5, s * w * 0.5, a.cross(s).normalized() * h * 0.5, d * 0.5, col, Vector2(9, k))

## Perron de bois devant la porte et volée vers la roche, comme sur la photo.
static func _stairs(b: B, pl: Array[Vector2]) -> void:
	var wd := _m(M_WOOD, Color(0.74, 0.71, 0.66))
	var y := DOOR_Y - 0.1
	var v0 := LG_F - 0.5
	var v1 := v0 - 2.3
	for i in 14:
		b.box(_p(-1.95 + i * 0.3, y - 0.03, (v0 + v1) * 0.5), Vector3(0.138, 0, 0), Vector3.UP * 0.03, Vector3(0, 0, 1.18), wd, Vector2(9, _h(i, 1)))
	for v in [v0 - 0.15, v1 + 0.15]:
		_beam(b, _p(-2.1, y - 0.17, v), _p(2.1, y - 0.17, v), 0.12, 0.2, wd, 0.3)
	for u in [-1.95, 0.0, 1.95]:
		for v in [v0 - 0.15, v1 + 0.15]:
			_beam(b, _p(u, _ground(pl, u, v) - 0.4, v), _p(u, y - 0.08, v), 0.16, 0.16, wd, _h(u, v))
	_beam(b, _p(-1.95, 5.0, v1 + 0.15), _p(0, y - 0.3, v1 + 0.15), 0.07, 0.12, wd)
	_beam(b, _p(1.95, 5.0, v1 + 0.15), _p(0, y - 0.3, v1 + 0.15), 0.07, 0.12, wd)
	# volée le long de la courtine, vers la gauche
	var n := 14
	var du := -0.29
	var yb := y
	var ue := -2.1 + n * du
	var ye := y - n * 0.2
	for v in [v0 - 0.25, v0 - 1.45]:
		_beam(b, _p(-2.1, yb - 0.12, v), _p(ue, ye - 0.12, v), 0.07, 0.26, wd, 0.7)
	for i in n:
		b.box(_p(-2.1 + (i + 0.5) * du, y - (i + 1) * 0.2 + 0.06, v0 - 0.85), Vector3(0.15, 0, 0), Vector3.UP * 0.025, Vector3(0, 0, 0.62), wd, Vector2(9, _h(i, 9)))
	_beam(b, _p(ue + 0.3, _ground(pl, ue + 0.3, v0 - 1.45) - 0.4, v0 - 1.45), _p(ue + 0.3, ye, v0 - 1.45), 0.14, 0.14, wd)
	# garde-corps
	var rail := [[_p(-2.1, y, v1 + 0.05), _p(2.1, y, v1 + 0.05)], [_p(2.1, y, v1 + 0.05), _p(2.1, y, v0)], [_p(-2.1, y, v0 - 1.5), _p(-2.1, y, v1 + 0.05)], [_p(-2.1, y, v0 - 1.5), _p(ue, ye, v0 - 1.5)]]
	for r in rail:
		var m := maxi(1, int(((r[1] - r[0]) as Vector3).length() / 1.05))
		for i in m + 1:
			var p: Vector3 = (r[0] as Vector3).lerp(r[1], float(i) / m)
			_beam(b, p - Vector3.UP * 0.25, p + Vector3.UP * 1.06, 0.08, 0.08, wd, _h(i, p.x))
		for hh in [0.38, 0.72, 1.06]:
			_beam(b, r[0] + Vector3.UP * hh, r[1] + Vector3.UP * hh, 0.05, 0.1, wd, _h(hh, 2))

static func _cannon(b: B, q: Vector2, dir: Vector2) -> void:
	var ir := _m(M_IRON)
	var wd := _m(M_WOOD, Color(0.55, 0.42, 0.32))
	var f := _q(dir, 0.0).normalized()
	var s := f.cross(Vector3.UP)
	var o := _q(q, TOP + 0.35)
	var k := Vector2(9, 0.4)
	b.lathe(o + Vector3.UP * 0.62 - f * 1.1, f + Vector3.UP * 0.02, [Vector2(0.02, -0.28), Vector2(0.09, -0.24), Vector2(0.1, -0.14), Vector2(0.05, -0.08), Vector2(0.24, -0.02), Vector2(0.27, 0.06), Vector2(0.24, 0.14), Vector2(0.22, 0.75), Vector2(0.24, 0.78), Vector2(0.2, 0.84), Vector2(0.15, 2.0), Vector2(0.2, 2.14), Vector2(0.18, 2.22), Vector2(0.09, 2.22), Vector2(0.08, 1.8)], 10, ir, k)
	b.lathe(o + Vector3.UP * 0.6 - s * 0.38, s, [Vector2(0.01, 0), Vector2(0.07, 0), Vector2(0.07, 0.76), Vector2(0.01, 0.76)], 7, ir, k)
	for e in [-1.0, 1.0]:
		var p: Vector3 = o + s * 0.29 * e
		b.box(p + Vector3.UP * 0.36 - f * 0.1, f * 0.62, Vector3.UP * 0.2, s * 0.06, wd, k)
		b.box(p + Vector3.UP * 0.24 - f * 0.75, f * 0.28, Vector3.UP * 0.11, s * 0.06, wd, k)
		for w in [0.3, -0.75]:
			b.lathe(p + s * 0.07 * e + f * w + Vector3.UP * 0.17, s * e, [Vector2(0.17, 0), Vector2(0.17, 0.1), Vector2(0.01, 0.1)], 9, wd, k)
	b.box(o + Vector3.UP * 0.2 - f * 0.2, f * 0.8, Vector3.UP * 0.04, s * 0.26, wd, k)

static func _details(b: B, pl: Array[Vector2]) -> void:
	# canons : une embrasure sur deux de la batterie arrondie, un par bastion
	for i in range(0, ARC_N, 2):
		var m := (pl[5 + i] + pl[6 + i]) * 0.5
		var nn := _nout((pl[6 + i] - pl[5 + i]).normalized())
		_cannon(b, m - nn * 1.75, nn)
	for e in [2, 6 + ARC_N]:
		var a := pl[e]
		var c := pl[e + 1]
		var nn := _nout((c - a).normalized())
		_cannon(b, a.lerp(c, 0.3) - nn * 1.75, nn)
	# gargouilles sous le cordon
	for i in range(1, pl.size() - 2):
		if (i >= 5 and i < 5 + ARC_N) and i % 3 != 0:
			continue
		var a := pl[i].lerp(pl[i + 1], 0.42)
		var nn := _nout((pl[i + 1] - pl[i]).normalized())
		var f := _q(nn, 0.0)
		var s := f.cross(Vector3.UP)
		var o := _q(a, TOP - 0.32) + f * 0.35
		b.box(o - Vector3.UP * 0.06, s * 0.17, Vector3.UP * 0.05, f * 0.42, _m(M_STONE), Vector2(9, 0.2))
		for e in [-1.0, 1.0]:
			b.box(o + s * 0.13 * e + Vector3.UP * 0.05, s * 0.04, Vector3.UP * 0.07, f * 0.42, _m(M_STONE), Vector2(9, 0.2))
	# mât de pavillon sur le bastion gauche
	var mp := _p(-21.5, TOP, -10.5)
	b.box(mp + Vector3.UP * 0.2, Vector3(0.45, 0, 0), Vector3.UP * 0.25, Vector3(0, 0, 0.45), _m(M_STONE), Vector2(9, 0.1), 0.05)
	b.lathe(mp, Vector3.UP, [Vector2(0.12, 0.3), Vector2(0.11, 5.0), Vector2(0.06, 11.0), Vector2(0.11, 11.02), Vector2(0.11, 11.14), Vector2(0.01, 11.2)], 7, _m(M_WOOD, Color(0.7, 0.67, 0.62)), Vector2(9, 0.2))
	# petite poudrière voûtée sur la batterie
	var c := Vector2(-6.0, 9.5)
	var wl := _m(M_WALL, Color(0.98, 0.96, 0.92))
	b.box(_q(c, TOP + 1.15), Vector3(2.4, 0, 0), Vector3.UP * 1.2, Vector3(0, 0, 1.7), wl, Vector2(9, 0.4), 0.0, false)
	var st := _m(M_STONE, Color(0.93, 0.92, 0.87))
	for r in 5:
		var w := 1.95 - r * 0.4
		b.box(_q(c, TOP + 2.45 + r * 0.24), Vector3(2.62, 0, 0), Vector3.UP * 0.13, Vector3(0, 0, w), st, Vector2(9, _h(r, 3)), 0.05)
	b.box(_q(c + Vector2(0, -1.72), TOP + 0.95), Vector3(0.45, 0, 0), Vector3.UP * 0.95, Vector3(0, 0, 0.04), _m(M_WOOD, Color(0.45, 0.36, 0.3)), Vector2(9, 0.4), 0.0, false)
	b.box(_q(c + Vector2(0, -1.74), TOP + 2.03), Vector3(0.7, 0, 0), Vector3.UP * 0.14, Vector3(0, 0, 0.1), st, Vector2(9, 0.4))
	# puits de citerne
	b.lathe(_p(7.0, TOP, 8.0), Vector3.UP, [Vector2(1.0, 0), Vector2(1.0, 0.75), Vector2(1.08, 0.78), Vector2(1.08, 0.95), Vector2(0.72, 0.95), Vector2(0.7, 0.05)], 14, st, Vector2(9, 0.7))
	b.lathe(_p(7.0, TOP, 8.0), Vector3.UP, [Vector2(0.72, 0.3), Vector2(0.01, 0.31)], 14, _m(M_DARK), Vector2(9, 0.7))
	# échelons de fer sur le flanc est, piles de boulets
	for i in 26:
		var y := TOP - 0.7 - i * 0.42
		var k := TOP - y
		var u := 21.0 + 0.10 * (k + 0.012 * k * k) + 0.1
		b.box(_p(u, y, 2.0), Vector3(0.02, 0, 0), Vector3.UP * 0.02, Vector3(0, 0, 0.24), _m(M_IRON), Vector2(9, 0.5))
	for p in [Vector2(-12, 17), Vector2(9, 21)]:
		for l in 3:
			for x in 3 - l:
				for z in 3 - l:
					b.lathe(_q(p + Vector2((x + l * 0.5) * 0.25, (z + l * 0.5) * 0.25), TOP + 0.02 + l * 0.18), Vector3.UP, [Vector2(0.01, 0), Vector2(0.11, 0.055), Vector2(0.11, 0.165), Vector2(0.01, 0.23)], 6, _m(M_IRON), Vector2(9, 0.5))


# ---------------------------------------------------------------- assemblage

static func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/bretagne_fort.gdshader")
	for t in [["tex_granite", "rock_albedo"], ["nrm_granite", "rock_normal"]]:
		m.set_shader_parameter(t[0], load("res://maps/porz_gwenn/tex/%s.res" % t[1]))
	m.set_shader_parameter("tex_rock", load("res://assets/textures/bretagne/fort_rock_a.jpg"))
	m.set_shader_parameter("nrm_rock", load("res://assets/textures/bretagne/fort_rock_n.jpg"))
	m.set_shader_parameter("use_granite", true)
	return m

static func _level(detail: int, mat: Material, rock: bool) -> ArrayMesh:
	var d := _plan()
	var pl: Array[Vector2] = d.p
	var bat: Array = d.b
	var b := B.new()
	if rock:
		_rock(b, pl, [270, 96, 36][detail], [48, 18, 7][detail], [1.0, 0.95, 0.7][detail])
	_walls(b, pl, bat, [1.5, 5.0, 20.0][detail], -7.0)
	_deck(b, pl)
	_parapet(b, pl, detail)
	_lodging(b, detail)
	for c in [Vector2(-27.1, -12.2), Vector2(27.1, -12.2), Vector2(17.0, 21.2)]:
		if detail < 2:
			_turret(b, c, 16 if detail == 0 else 8, detail)
		else:
			b.lathe(_q(c, 0), Vector3.UP, [Vector2(0.2, 7.6), Vector2(1.35, 9.9), Vector2(1.35, 13.0), Vector2(0.05, 14.2)], 5, _m(M_STONE), Vector2(9, 0.5))
	var st := _m(M_STONE, Color(0.98, 0.96, 0.91))
	if detail == 0:
		_mould(b, pl, [Vector2(0.0, TOP - 0.2), Vector2(0.1, TOP - 0.17), Vector2(0.17, TOP - 0.08), Vector2(0.17, TOP + 0.03), Vector2(0.1, TOP + 0.12), Vector2(0.0, TOP + 0.15)], st, 1.3, 1.9)
		_quoins(b, pl, bat)
		_stairs(b, pl)
		_details(b, pl)
	elif detail == 1:
		_mould(b, pl, [Vector2(0.0, TOP - 0.2), Vector2(0.18, TOP), Vector2(0.0, TOP + 0.15)], st, 20.0)
		b.box(_p(0, DOOR_Y - 0.1, LG_F - 1.6), Vector3(2.1, 0, 0), Vector3.UP * 0.1, Vector3(0, 0, 1.2), _m(M_WOOD, Color(0.74, 0.71, 0.66)), Vector2(9, 0))
		b.box(_p(-0.8, 6.2, LG_F - 0.9), Vector3(2.4, 0, 0), Vector3.UP * 1.1, Vector3(0, 0, 0.6), _m(M_WOOD, Color(0.14, 0.14, 0.15)), Vector2(9, 0))
		_mould(b, [Vector2(LG_U, LG_F), Vector2(-LG_U, LG_F), Vector2(-LG_U, LG_B), Vector2(LG_U, LG_B)] as Array[Vector2], [Vector2(0, EAVE - 0.5), Vector2(0.36, EAVE - 0.1), Vector2(0.36, EAVE + 0.04)], st, 40.0)
		b.lathe(_p(-21.5, TOP, -10.5), Vector3.UP, [Vector2(0.12, 0), Vector2(0.07, 11.1)], 4, _m(M_WOOD, Color(0.7, 0.67, 0.62)), Vector2(9, 0.2))
	return b.mesh(mat)

## Lieu complet. rock = false : sans la roche (si le relief de la carte la fait déjà).
static func build(_seed := 0, rock := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Fort"
	var mat := _material()
	var rg := [[0.0, LOD1_AT], [LOD1_AT, LOD2_AT], [LOD2_AT, 0.0]]
	for l in 3:
		var mi := MeshInstance3D.new()
		mi.name = "LOD%d" % l
		mi.mesh = _level(l, mat, rock)
		mi.visibility_range_begin = rg[l][0]
		mi.visibility_range_end = rg[l][1]
		mi.visibility_range_begin_margin = 8.0 if l > 0 else 0.0
		mi.visibility_range_end_margin = 8.0 if l < 2 else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root

## Ce que la planche peut toucher : [a, b, demi-largeur, hauteur du dessus (repère local), message], a et b en (x, z).
static func obstacles() -> Array:
	var pl: Array[Vector2] = _plan().p
	var pts: Array[Vector2] = []
	var n := 24
	for i in n:
		var a := TAU * float(i) / n
		var dir := Vector2(cos(a), sin(a))
		var rm := 13.0
		for k in range(-2, 3):       # ligne d'eau la plus au large du secteur
			var dk := dir.rotated(TAU / n * 0.25 * k)
			var r := 48.0
			while r > rm:
				var q := dk * r
				if _rock_h(q, _sd(pl, q), 1.0, false).x > SEA - 0.15:
					break
				r -= 0.4
			rm = maxf(rm, r)
		pts.append(dir * (rm - 2.6))
	var out: Array = []
	for i in n:
		var a := pts[i]
		var c := pts[(i + 1) % n]
		var m := (a + c) * 0.5
		var top := maxf(_rock_h(m, _sd(pl, m), 0.0).x, SEA + 0.8)
		if _sd(pl, m) < 2.0:
			top = PAR_Y
		out.append([Vector2(-a.x, a.y), Vector2(-c.x, c.y), 3.0, top, "Rochers du fort"])
	for r in REEFS:
		var c := Vector2(-float(r[0]), float(r[1]))
		out.append([c - Vector2(0.4, 0), c + Vector2(0.4, 0), float(r[2]) * 0.72, SEA + float(r[3]), "Rochers du fort"])
	return out
