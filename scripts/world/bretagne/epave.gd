extends RefCounted
## Épave de la map Bretagne : caboteur en acier de 58 m brisé en deux, posé sur un haut-fond.
## La proue (vers -X) est cabrée et gîte, la poupe (vers +X) s'enfonce de l'autre côté ;
## entre les deux, un couloir de 15 m avec un pan de bordé couché qui sert de tremplin (vers -Z).
## Origine = milieu de la cassure, y 0 = niveau de la mer. Tout est en code, un seul matériau.
##   const Epave = preload("res://scripts/world/bretagne/epave.gd")
##   add_child(Epave.build())

const FOOTPRINT := Vector2(72.0, 34.0)   # x, z
const FOUNDATION := 7.0                  # la quille descend à -6,5 m
const RAMP_A := Vector3(0.0, -1.0, 16.0) # entrée du tremplin (sous l'eau)
const RAMP_B := Vector3(0.0, 2.35, 2.5)  # lèvre
const RAMP_HALF := 3.7
const LOD1 := 250.0
const LOD2 := 900.0

const MAT_SHADER := "res://shaders/wreck.gdshader"
const TEX := "res://assets/textures/wreck/"

const LEN := 58.0
const HALF_B := 4.9
const DEPTH := 6.4
const BOW_CUT := -2.0     # cassure côté proue (z navire)
const STERN_CUT := 6.5    # cassure côté poupe
# zones de peinture (COLOR.r)
const HULL := 0.0
const WHITE := 0.25
const OCHRE := 0.5
const DECK := 0.75
const BARE := 1.0
# matières (COLOR.a)
const STEEL := 0.0
const WEED := 0.5
const DARK := 1.0

static var _cache := {}


# ------------------------------------------------------------------ API

static func build(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Epave"
	var mat := material()
	for q in 3:
		var key := "%d_%d" % [seed, q]
		if not _cache.has(key):
			_cache[key] = mesh(q, seed)
		var mi := MeshInstance3D.new()
		mi.name = "LOD%d" % q
		mi.mesh = _cache[key]
		mi.material_override = mat
		mi.visibility_range_begin = [0.0, LOD1, LOD2][q]
		mi.visibility_range_end = [LOD1, LOD2, 0.0][q]
		mi.visibility_range_begin_margin = 0.0 if q == 0 else 8.0
		mi.visibility_range_end_margin = 0.0 if q == 2 else 8.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(MAT_SHADER)
	mat.set_shader_parameter("tex_rust", load(TEX + "wreck_rust_c.jpg"))
	mat.set_shader_parameter("nrm_rust", load(TEX + "wreck_rust_n.jpg"))
	mat.set_shader_parameter("nrm_paint", load(TEX + "wreck_paint_n.jpg"))
	mat.set_shader_parameter("tex_mask", load(TEX + "wreck_mask.png"))
	mat.set_shader_parameter("tex_name", load(TEX + "wreck_name.png"))
	return mat


## [Vector2 a, Vector2 b, demi_largeur, hauteur_du_dessus, message], repère local (x, z).
static func obstacles() -> Array:
	var b := bow_xf()
	var s := stern_xf()
	var out := []
	var seg := func(xf: Transform3D, z0: float, z1: float, y: float, hw: float) -> void:
		var p := xf * Vector3(0, 5.0, z0)
		var q := xf * Vector3(0, 5.0, z1)
		out.append([Vector2(p.x, p.z), Vector2(q.x, q.z), hw, y, "Dans l'épave !"])
	seg.call(b, -29.0, -22.0, 9.0, 2.2)
	seg.call(b, -22.0, -14.0, 7.5, 4.6)
	seg.call(b, -14.0, BOW_CUT, 4.0, 5.2)
	seg.call(s, STERN_CUT, 14.0, 3.4, 5.4)
	seg.call(s, 14.0, 24.5, 9.5, 5.4)
	seg.call(s, 24.5, 28.0, 4.5, 3.6)
	# moteur et grandes tôles arrachées, au ras de l'eau
	for r in [
		[Vector2(5.4, -3.8), Vector2(9.4, -5.4), 1.2, 1.5],
		[Vector2(-8.4, -7.6), Vector2(-6.6, -4.2), 1.7, 2.0],
		[Vector2(-8.0, 9.0), Vector2(-9.2, 4.4), 2.1, 2.2],
		[Vector2(7.0, 6.2), Vector2(10.0, 9.2), 1.9, 2.2],
		[Vector2(-15.0, 8.6), Vector2(-12.0, 8.6), 1.8, 1.2],
		[Vector2(14.0, 10.6), Vector2(16.0, 8.4), 1.8, 1.4],
		[Vector2(6.6, 2.6), Vector2(9.0, 2.0), 1.6, 2.2],
	]:
		out.append(r + ["Dans l'épave !"])
	for x in [-RAMP_HALF, RAMP_HALF]:
		out.append([Vector2(x, 2.5), Vector2(x, 5.0), 0.2, 1.3, "Dans l'épave !"])
		out.append([Vector2(x, 5.0), Vector2(x, 9.0), 0.2, 0.3, "Dans l'épave !"])
	# lèvre du tremplin prise à revers (en venant du large) et ses flancs
	out.append([Vector2(-RAMP_HALF, RAMP_B.z - 0.3), Vector2(RAMP_HALF, RAMP_B.z - 0.3), 0.4, 1.9, "Dans l'épave !"])
	return out


## Hauteur du tremplin sous le point local (x, z), -1000 hors du tremplin.
static func ramp_y(p: Vector2) -> float:
	if absf(p.x) > RAMP_HALF or p.y > RAMP_A.z or p.y < RAMP_B.z:
		return -1000.0
	var t := (RAMP_A.z - p.y) / (RAMP_A.z - RAMP_B.z)
	return _ramp_h(t)


static func _ramp_h(t: float) -> float:
	# le bouchain du bordé donne une courbe douce, plus raide vers la lèvre
	return lerpf(RAMP_A.y, RAMP_B.y, 0.62 * t + 0.38 * t * t)


static func bow_xf() -> Transform3D:
	# navire (-z = proue) -> local : gîte, assiette (nez en l'air), proue vers -X
	var r := Basis(Vector3.UP, PI * 0.5 + 0.07) * Basis(Vector3.RIGHT, 0.165) * Basis(Vector3.BACK, 0.23)
	return Transform3D(r, Vector3(-6.4, -5.9, 0.6))


static func stern_xf() -> Transform3D:
	var r := Basis(Vector3.UP, PI * 0.5 - 0.2) * Basis(Vector3.RIGHT, 0.05) * Basis(Vector3.BACK, -0.27)
	return Transform3D(r, Vector3(2.6, -4.6, 1.2))


# ------------------------------------------------------------------ maillage

class M:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var tris := 0
	var ymin := -3.2   # sous l'eau opaque : rien à dessiner

	func add(p: Vector3, nn: Vector3, u: Vector2, u2: Vector2, col: Color) -> int:
		v.append(p)
		n.append(nn)
		uv.append(u)
		uv2.append(u2)
		c.append(col)
		return v.size() - 1

	func tri(a: int, b: int, d: int) -> void:
		var pa := v[a]
		var pb := v[b]
		var pd := v[d]
		if maxf(pa.y, maxf(pb.y, pd.y)) < ymin:
			return
		var g := (pb - pa).cross(pd - pa)
		if g.length_squared() < 1e-12:
			return
		ix.append(a)
		if g.dot(n[a] + n[b] + n[d]) > 0.0:
			ix.append(d)
			ix.append(b)
		else:
			ix.append(b)
			ix.append(d)
		tris += 1

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, nn: Vector3, u0: Vector2, u1: Vector2, u2: Vector2, col: Color) -> void:
		var i0 := add(a, nn, u0, u2, col)
		var i1 := add(b, nn, Vector2(u1.x, u0.y), u2, col)
		var i2 := add(d, nn, u1, u2, col)
		var i3 := add(e, nn, Vector2(u0.x, u1.y), u2, col)
		tri(i0, i1, i2)
		tri(i0, i2, i3)

	func commit() -> ArrayMesh:
		var st := SurfaceTool.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = ix
		st.create_from_arrays(arr)
		st.generate_tangents()
		return st.commit()


static func mesh(q: int, seed := 0) -> ArrayMesh:
	var m := M.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711 + seed
	var nz := FastNoiseLite.new()
	nz.seed = 77 + seed
	nz.frequency = 1.0
	nz.fractal_octaves = 3
	var b := bow_xf()
	var s := stern_xf()
	_hull(m, q, b, true, nz)
	_hull(m, q, s, false, nz)
	_bow_top(m, q, b, nz, rng)
	_stern_top(m, q, s, nz, rng)
	_ramp(m, q, nz, rng)
	if q < 2:
		_ribs(m, q, b, true, rng)
		_ribs(m, q, s, false, rng)
		_debris(m, q, nz, rng)
	if q == 0:
		_weed(m, rng)
	return m.commit()


# ------------------------------------------------------------------ formes du navire
# repère navire : x tribord (+), y depuis la quille, z arrière (proue en -29)

static func _sheer(z: float) -> float:
	var f := clampf((-6.0 - z) / 23.0, 0.0, 1.0)
	var a := clampf((z - 12.0) / 17.0, 0.0, 1.0)
	return 1.5 * f * f + 0.6 * a * a


static func _deck_y(z: float) -> float:
	return DEPTH + _sheer(z)


static func _top_y(z: float) -> float:
	var up := maxf(1.0 - smoothstep(-19.4, -18.2, z), smoothstep(13.2, 14.4, z))
	return _deck_y(z) + lerpf(1.0, 2.45, up)


static func _z_at(u: float, hh: float) -> float:
	var zs := -29.0 + 4.6 * pow(1.0 - minf(hh, 1.35) / 1.35, 1.7)
	var ze := 29.0 - 5.0 * (1.0 - smoothstep(0.45, 0.75, hh))
	return lerpf(zs, ze, u)


static func _half_w(z: float, y: float) -> float:
	var hh := clampf(y / _deck_y(z), 0.0, 1.35)
	var zs := _z_at(0.0, hh)
	var ze := _z_at(1.0, hh)
	var x := clampf(z - zs, 0.0, 60.0)
	var le := lerpf(20.0, 10.5, minf(hh, 1.2) / 1.2)
	var g := 1.0
	if x < le:
		var k := 1.0 - x / le
		g = pow(maxf(1.0 - k * k, 0.0), lerpf(1.05, 0.66, minf(hh, 1.0)))
	var xr := clampf(ze - z, 0.0, 60.0)
	var lr := lerpf(19.0, 7.0, smoothstep(0.3, 0.85, hh))
	if xr < lr:
		var k2 := 1.0 - xr / lr
		g *= pow(maxf(1.0 - k2 * k2, 0.0), lerpf(0.95, 0.5, smoothstep(0.3, 0.9, hh)))
	var w := HALF_B * g
	if y < 1.6:
		w *= pow(maxf(1.0 - pow(1.0 - clampf(y / 1.6, 0.0, 1.0), 3.0), 0.0), 0.36)
	return w


static func _hull_pt(z: float, y: float, side: float) -> Vector3:
	return Vector3(side * _half_w(z, y), y, z)


static func _hull_n(z: float, y: float, side: float) -> Vector3:
	var e := 0.12
	var dz := _hull_pt(z + e, y, side) - _hull_pt(z - e, y, side)
	var dy := _hull_pt(z, y + e, side) - _hull_pt(z, maxf(y - e, 0.0), side)
	var n := dz.cross(dy).normalized()
	return n if n.x * side >= 0.0 else -n


## trous rouillés du bordé : [z, y, demi-largeur z, demi-hauteur y, bord (+1 tribord, -1 bâbord)]
const HOLES := [
	[-12.5, 5.0, 3.4, 1.7, 1.0], [-22.6, 4.2, 1.2, 0.8, 1.0], [-7.2, 6.9, 1.5, 0.8, 1.0],
	[-14.0, 5.6, 2.2, 1.1, -1.0], [-6.0, 4.4, 1.6, 1.0, -1.0],
	[11.6, 5.6, 2.1, 1.3, 1.0], [19.0, 7.4, 1.1, 0.7, 1.0],
	[12.0, 6.0, 2.6, 1.2, -1.0], [22.5, 6.2, 1.5, 0.9, -1.0], [17.0, 5.6, 0.9, 0.6, -1.0],
]

## distance signée à la tôle manquante (> 0 : tôle présente), en mètres environ
static func _tear(z: float, y: float, side: float, bow: bool, nz: FastNoiseLite) -> float:
	var big := nz.get_noise_3d(y * 0.22, side * 9.0, 3.0 if bow else 40.0)
	var small := nz.get_noise_3d(z * 0.7, y * 0.7, side * 20.0) + 0.45 * nz.get_noise_3d(z * 2.3, y * 2.3, side * 90.0)
	var lean := (y - 4.5) * (0.55 if side > 0.0 else -0.35)
	var d := 0.0
	if bow:
		d = (BOW_CUT - z) + big * 4.2 + small * 1.3 - 1.6 + lean
	else:
		d = (z - STERN_CUT) + big * 4.2 + small * 1.3 - 1.4 - lean
	# le couloir du saut reste libre
	d = minf(d, (BOW_CUT + 1.9 - z) if bow else (z - STERN_CUT + 1.9))
	for h in HOLES:
		if h[4] != side:
			continue
		var e := Vector2((z - h[0]) / h[2], (y - h[1]) / h[3]).length() - 1.0
		d = minf(d, (e + small * 0.55) * minf(h[2], h[3]))
	return d


# ------------------------------------------------------------------ briques de maillage

## Grille nu x nv ; d > 0 = matière. Découpe nette au bord, chant de tôle si th > 0.
static func _grid(m: M, p: PackedVector3Array, uv: PackedVector2Array, d: PackedFloat32Array, h: PackedFloat32Array, nu: int, nv: int, outv: Vector3, center: Vector3, col: Color, rnd: float, th: float) -> void:
	var nn := PackedVector3Array()
	nn.resize(nu * nv)
	for j in nv:
		for i in nu:
			var k := j * nu + i
			var a := p[j * nu + mini(i + 1, nu - 1)] - p[j * nu + maxi(i - 1, 0)]
			var e := p[mini(j + 1, nv - 1) * nu + i] - p[maxi(j - 1, 0) * nu + i]
			var g := a.cross(e)
			g = g.normalized() if g.length_squared() > 1e-10 else outv
			var ref := outv if outv != Vector3.ZERO else p[k] - center
			nn[k] = g if g.dot(ref) >= 0.0 else -g
	var base := m.v.size()
	for k in nu * nv:
		var cc := col
		cc.g = clampf(d[k] / 1.2, 0.0, 1.0)
		m.add(p[k], nn[k], uv[k], Vector2(h[k], rnd), cc)
	var quad := [0, 0, 0, 0]
	for j in nv - 1:
		for i in nu - 1:
			quad[0] = j * nu + i
			quad[1] = quad[0] + 1
			quad[2] = quad[1] + nu
			quad[3] = quad[0] + nu
			var np := 0
			for k in quad:
				if d[k] > 0.0:
					np += 1
			if np == 0:
				continue
			if np == 4:
				if (i + j) % 2 == 0:
					m.tri(base + quad[0], base + quad[1], base + quad[2])
					m.tri(base + quad[0], base + quad[2], base + quad[3])
				else:
					m.tri(base + quad[0], base + quad[1], base + quad[3])
					m.tri(base + quad[1], base + quad[2], base + quad[3])
				continue
			_clip(m, base, quad[0], quad[1], quad[2], d, th)
			_clip(m, base, quad[0], quad[2], quad[3], d, th)


static func _clip(m: M, base: int, a: int, b: int, c: int, d: PackedFloat32Array, th: float) -> void:
	var poly: Array[int] = []
	var cut: Array[int] = []
	var t := [a, b, c]
	for k in 3:
		var i: int = t[k]
		var j: int = t[(k + 1) % 3]
		if d[i] > 0.0:
			poly.append(base + i)
		if (d[i] > 0.0) != (d[j] > 0.0):
			var f := d[i] / (d[i] - d[j])
			var ia := base + i
			var ib := base + j
			var cc := m.c[ia]
			cc.g = 0.0
			var nv := m.add(m.v[ia].lerp(m.v[ib], f), m.n[ia].lerp(m.n[ib], f).normalized(), m.uv[ia].lerp(m.uv[ib], f), m.uv2[ia].lerp(m.uv2[ib], f), cc)
			poly.append(nv)
			cut.append(nv)
	for k in range(1, poly.size() - 1):
		m.tri(poly[0], poly[k], poly[k + 1])
	if th > 0.0 and cut.size() == 2:
		var p0 := m.v[cut[0]]
		var p1 := m.v[cut[1]]
		var n0 := m.n[cut[0]]
		var inside := m.v[poly[0]] if poly[0] != cut[0] and poly[0] != cut[1] else m.v[poly[poly.size() - 1]]
		var out := (p1 - p0).cross(n0).normalized()
		if out.dot(inside - p0) > 0.0:
			out = -out
		var cc := m.c[cut[0]]
		m.quad(p0, p1, p1 - n0 * th, p0 - n0 * th, out, m.uv[cut[0]], m.uv[cut[0]] + Vector2(p0.distance_to(p1), th), m.uv2[cut[0]], cc)


## Tube le long d'une polyligne.
static func _tube(m: M, pts: PackedVector3Array, r0: float, r1: float, sides: int, col: Color, rnd := 0.5, cap := false) -> void:
	if pts.size() < 2:
		return
	var prev := -1
	var up := Vector3.UP
	var len := 0.0
	for i in pts.size():
		var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if absf(t.dot(up)) > 0.95:
			up = Vector3.RIGHT if absf(t.x) < 0.8 else Vector3.BACK
		var a := t.cross(up).normalized()
		var bb := a.cross(t)
		up = bb
		if i > 0:
			len += pts[i].distance_to(pts[i - 1])
		var r := lerpf(r0, r1, float(i) / (pts.size() - 1))
		var first := m.v.size()
		for k in sides + 1:
			var an := TAU * k / sides
			var nn := a * cos(an) + bb * sin(an)
			m.add(pts[i] + nn * r, nn, Vector2(len, an * r), Vector2(9.0, rnd), col)
		if prev >= 0:
			for k in sides:
				m.tri(prev + k, prev + k + 1, first + k + 1)
				m.tri(prev + k, first + k + 1, first + k)
		prev = first
		if cap and (i == 0 or i == pts.size() - 1):
			var nc := -t if i == 0 else t
			var ce := m.add(pts[i], nc, Vector2.ZERO, Vector2(9.0, rnd), col)
			var f2 := m.v.size()
			for k in sides + 1:
				var an := TAU * k / sides
				m.add(pts[i] + (a * cos(an) + bb * sin(an)) * r, nc, Vector2(cos(an), sin(an)) * r, Vector2(9.0, rnd), col)
			for k in sides:
				m.tri(ce, f2 + k, f2 + k + 1)


static func _seg(m: M, a: Vector3, b: Vector3, r: float, sides: int, col: Color, rnd := 0.5, cap := false) -> void:
	_tube(m, PackedVector3Array([a, b]), r, r, sides, col, rnd, cap)


## Câble qui pend entre deux points.
static func _cable(m: M, a: Vector3, b: Vector3, sag: float, r: float, col: Color, n := 9) -> void:
	var pts := PackedVector3Array()
	for i in n:
		var t := float(i) / (n - 1)
		pts.append(a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t))
	_tube(m, pts, r, r, 4, col)


## Boîte orientée ; xf place son centre.
static func _box(m: M, xf: Transform3D, size: Vector3, col: Color, rnd := 0.5) -> void:
	var h := size * 0.5
	for ax in 3:
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			# v vertical autant que possible pour que les coulures descendent
			if ax == 1:
				u.x = h.x
				v.z = h.z
			else:
				u[2 - ax] = h[2 - ax]
				v.y = h.y
			var c: Vector3 = n * h[ax]
			var o := Vector2(rnd * 7.0, ax * 1.7)
			m.quad(xf * (c - u - v), xf * (c + u - v), xf * (c + u + v), xf * (c - u + v), (xf.basis * n).normalized(), o, o + Vector2(u.length(), v.length()) * 2.0, Vector2(9.0, rnd), col)


## Cloison avec fenêtres (rects en mètres, repère du panneau) et trous de rouille.
static func _wall(m: M, q: int, o: Vector3, u: Vector3, v: Vector3, w: float, h: float, wins: Array, col: Color, nz: FastNoiseLite, rot: float, rnd: float) -> void:
	var xs := [0.0, w]
	var ys := [0.0, h]
	for r in wins:
		xs.append_array([r.position.x, r.end.x])
		ys.append_array([r.position.y, r.end.y])
	var step: float = [0.45, 1.6, 9.0][q]
	xs = _refine(xs, step)
	ys = _refine(ys, step)
	var n := u.cross(v).normalized()
	var nu := xs.size()
	var nv := ys.size()
	var base := m.v.size()
	var d := PackedFloat32Array()
	for y in ys:
		for x in xs:
			var p: Vector3 = o + u * x + v * y
			# tôle cabossée
			var edge := minf(minf(x, w - x), minf(y, h - y))
			var dent := nz.get_noise_3d(p.x * 0.45, p.y * 0.45, p.z * 0.45) * 0.16 * clampf(edge, 0.0, 1.0)
			var k := 1.0
			if q < 2:
				k = nz.get_noise_3d(p.x * 0.42 + 50.0, p.y * 0.42, p.z * 0.42) + 0.62 - rot + 0.25 * y / h
				k *= 2.0
			d.append(k)
			var cc := col
			cc.g = clampf(k / 1.2, 0.0, 1.0)
			m.add(p + n * dent, n, Vector2(x + rnd * 13.0, y), Vector2(9.0, rnd), cc)
	for j in nv - 1:
		for i in nu - 1:
			var mid := Vector2((xs[i] + xs[i + 1]) * 0.5, (ys[j] + ys[j + 1]) * 0.5)
			var hole := false
			for r in wins:
				if r.has_point(mid):
					hole = true
			if hole:
				continue
			var a := j * nu + i
			_clip(m, base, a, a + 1, a + 1 + nu, d, 0.04 if q == 0 else 0.0)
			_clip(m, base, a, a + 1 + nu, a + nu, d, 0.04 if q == 0 else 0.0)
	if q > 0:
		return
	# encadrements en saillie
	for r in wins:
		var c0: Vector3 = o + u * r.position.x + v * r.position.y
		var c1: Vector3 = c0 + u * r.size.x
		var c2: Vector3 = c1 + v * r.size.y
		var c3: Vector3 = c0 + v * r.size.y
		var k := 0.05
		for e in [[c0, c1], [c1, c2], [c2, c3], [c3, c0]]:
			var a3: Vector3 = e[0]
			var b3: Vector3 = e[1]
			var dir := (b3 - a3).normalized()
			var xf := Transform3D(Basis(dir, n, dir.cross(n)), (a3 + b3) * 0.5 + n * 0.02)
			_box(m, xf, Vector3(a3.distance_to(b3) + k, 0.12, k), col, rnd)


static func _refine(a: Array, step: float) -> Array:
	a.sort()
	var out := [a[0]]
	for i in range(1, a.size()):
		var g: float = a[i] - a[i - 1]
		if g < 0.001:
			continue
		var n := maxi(1, int(ceil(g / step)))
		for k in range(1, n + 1):
			out.append(a[i - 1] + g * k / n)
	return out


# ------------------------------------------------------------------ coque

static func _hull(m: M, q: int, xf: Transform3D, bow: bool, nz: FastNoiseLite) -> void:
	var dz: float = [0.40, 0.95, 3.4][q]
	var nv: int = [28, 14, 5][q]
	var u0 := 0.0 if bow else 0.55
	var u1 := 0.56 if bow else 1.0
	var nu := int((u1 - u0) * LEN / dz) + 1
	for side in [-1.0, 1.0]:
		var p := PackedVector3Array()
		var uv := PackedVector2Array()
		var d := PackedFloat32Array()
		var h := PackedFloat32Array()
		for j in nv:
			var fv := float(j) / (nv - 1)
			for i in nu:
				var fu := float(i) / (nu - 1)
				# plus serré à l'étrave et à la poupe
				fu = pow(fu, 1.35) if bow else 1.0 - pow(1.0 - fu, 1.35)
				var u := lerpf(u0, u1, fu)
				var z := lerpf(-29.0, 29.0, u)
				var top := _top_y(z)
				var y := lerpf(0.35, top, fv)
				z = _z_at(u, y / _deck_y(z))
				var pt := _hull_pt(z, y, side)
				var n := _hull_n(z, y, side)
				var t := _tear(z, y, side, bow, nz) if q < 2 else _tear(z, y, side, bow, nz) + 0.6
				# tôle qui s'ouvre près des déchirures, creux entre les membrures, chocs
				var curl := pow(clampf(1.0 - t / 2.0, 0.0, 1.3), 2.0)
				var cn := nz.get_noise_3d(z * 0.35, y * 0.5, side * 31.0)
				pt += n * curl * (cn * 1.7 + 0.12)
				if q == 0:
					pt -= n * 0.035 * (0.5 - 0.5 * cos(TAU * z / 0.84))
				pt -= n * 0.55 * smoothstep(0.12, 0.6, nz.get_noise_3d(z * 0.13, y * 0.2, side * 57.0)) * smoothstep(0.0, 3.0, _half_w(z, y))
				p.append(xf * pt)
				uv.append(Vector2(z, -y) if side > 0.0 else Vector2(60.0 - z, -y))
				d.append(t)
				h.append(y)
		_grid(m, p, uv, d, h, nu, nv, Vector3.ZERO, xf * Vector3(0, 3.0, -10.0 if bow else 16.0), Color(HULL, 1, 1, STEEL), 0.0 if side > 0.0 else 1.0, 0.05 if q == 0 else 0.0)
		# liston et lisse de pavois
		if q == 0:
			for it in [[-0.12, 0.09], [99.0, 0.075]]:
				var run := PackedVector3Array()
				for i in 90:
					var z := lerpf(-28.6, BOW_CUT, i / 89.0) if bow else lerpf(STERN_CUT, 28.3, i / 89.0)
					var y: float = _top_y(z) if it[0] > 9.0 else _deck_y(z) + it[0]
					if _tear(z, y, side, bow, nz) < 0.35:
						_tube(m, run, it[1], it[1], 6, Color(HULL, 0.6, 1, STEEL))
						run = PackedVector3Array()
						continue
					run.append(xf * (_hull_pt(z, y, side) + Vector3(side * 0.03, 0, 0)))
				_tube(m, run, it[1], it[1], 6, Color(HULL, 0.6, 1, STEEL))
	if bow and q == 0:
		var stem := PackedVector3Array()
		for i in 14:
			var y := lerpf(0.3, _top_y(-28.9), i / 13.0)
			stem.append(xf * Vector3(0, y, _z_at(0.0, y / _deck_y(-28.0)) + 0.03))
		_tube(m, stem, 0.13, 0.13, 6, Color(HULL, 0.5, 1, STEEL), 0.5, true)


## Membrures : visibles par la cassure et les trous, elles dépassent de la tôle arrachée.
static func _ribs(m: M, q: int, xf: Transform3D, bow: bool, rng: RandomNumberGenerator) -> void:
	var step := 0.84 if q == 0 else 1.68
	var z := (BOW_CUT + 3.6) if bow else (STERN_CUT - 3.6)
	var n := 28 if q == 0 else 10
	var col := Color(BARE, 0.25, 0.75, STEEL)
	for i in n:
		for side in [-1.0, 1.0]:
			var top: float = _deck_y(z) - 0.1
			var free := (z > BOW_CUT - 2.0) if bow else (z < STERN_CUT + 2.0)
			var bend := 0.0
			if free:
				top = lerpf(3.8, 7.0, rng.randf())
				bend = rng.randf_range(-0.5, 0.9)
			var a := PackedVector3Array()
			var b := PackedVector3Array()
			var segs := 9 if q == 0 else 4
			for k in segs + 1:
				var y := lerpf(0.8, top, float(k) / segs)
				var w := _half_w(z, y)
				var t := clampf((y - 3.0) / 4.0, 0.0, 1.0)
				var off := Vector3(side * bend * t * t * 1.4, -absf(bend) * t * t * 0.4, bend * t * t * 0.9)
				a.append(xf * (Vector3(side * (w - 0.05), y, z) + off))
				b.append(xf * (Vector3(side * maxf(w - 0.27, 0.0), y, z) + off))
			var nz1 := xf.basis * Vector3(0, 0, 1)
			var nx1 := xf.basis * Vector3(-side, 0, 0)
			for k in segs:
				var y0 := lerpf(0.8, top, float(k) / segs)
				var y1 := lerpf(0.8, top, float(k + 1) / segs)
				m.quad(a[k], b[k], b[k + 1], a[k + 1], nz1, Vector2(z, -y0), Vector2(z + 0.22, -y1), Vector2(9, 0.3), col)
				if q == 0:
					var f := nz1 * 0.11
					m.quad(b[k], b[k] + f, b[k + 1] + f, b[k + 1], nx1, Vector2(z, -y0), Vector2(z + 0.11, -y1), Vector2(9, 0.3), col)
		z += -step if bow else step


# ------------------------------------------------------------------ ponts et superstructures

## Pont entre z0 et z1 à la hauteur de dy au-dessus du pont principal ; hatch = Rect2(x, z) ouvert.
static func _deck(m: M, q: int, xf: Transform3D, z0: float, z1: float, dy: float, hatch: Rect2, bow: bool, nz: FastNoiseLite, zone: float) -> void:
	var dzs: float = [0.5, 1.5, 4.0][q]
	var nu: int = [15, 7, 3][q]
	var nv := maxi(2, int((z1 - z0) / dzs) + 1)
	var p := PackedVector3Array()
	var uv := PackedVector2Array()
	var d := PackedFloat32Array()
	var h := PackedFloat32Array()
	for j in nv:
		var z := lerpf(z0, z1, float(j) / (nv - 1))
		var y := _deck_y(z) + dy
		var w := maxf(_half_w(z, y) - 0.04, 0.02)
		for i in nu:
			var fx := lerpf(-1.0, 1.0, float(i) / (nu - 1))
			var x := fx * w
			var sm := nz.get_noise_3d(x * 0.6, 200.0, z * 0.6)
			var t := 3.0
			if z0 < BOW_CUT and z1 >= BOW_CUT - 0.1:
				t = BOW_CUT - 0.6 - z + sm * 3.0 + x * 0.25
			elif not bow and z0 <= STERN_CUT:
				t = z - STERN_CUT - 0.4 + sm * 3.0 + x * 0.3
			if hatch.size.x > 0.0:
				var c := hatch.get_center()
				var e := Vector2(absf(x - c.x), absf(z - c.y)) - hatch.size * 0.5
				t = minf(t, maxf(e.x, e.y))
			t = minf(t, (nz.get_noise_3d(x * 0.33, 90.0 + dy, z * 0.33) + 0.42) * 3.0)
			var curl := pow(clampf(1.0 - t / 1.8, 0.0, 1.2), 2.0) if t < 1.8 and (z > BOW_CUT - 3.0 and z < STERN_CUT + 3.0) else 0.0
			p.append(xf * Vector3(x, y + 0.14 * (1.0 - fx * fx) - curl * (0.25 + sm * 0.7), z))
			uv.append(Vector2(x, z))
			d.append(t)
			h.append(9.0)
	_grid(m, p, uv, d, h, nu, nv, xf.basis.y, Vector3.ZERO, Color(zone, 1, 0.95, STEEL), 0.4, 0.05 if q == 0 else 0.0)


static func _hatch(m: M, xf: Transform3D, r: Rect2, dy: float) -> void:
	var y := _deck_y(r.get_center().y) + dy
	var col := Color(DECK, 0.7, 0.9, STEEL)
	var c := r.get_center()
	for s in [-1.0, 1.0]:
		_box(m, xf * Transform3D(Basis(), Vector3(c.x + s * r.size.x * 0.5, y + 0.4, c.y)), Vector3(0.08, 1.15, r.size.y), col, 0.2)
		_box(m, xf * Transform3D(Basis(), Vector3(c.x + s * (r.size.x * 0.5 + 0.09), y + 0.9, c.y)), Vector3(0.16, 0.08, r.size.y), col, 0.2)
		_box(m, xf * Transform3D(Basis(), Vector3(c.x, y + 0.4, c.y + s * r.size.y * 0.5)), Vector3(r.size.x, 1.15, 0.08), col, 0.3)
		var k := -r.size.y * 0.5 + 0.6
		while k < r.size.y * 0.5:
			_box(m, xf * Transform3D(Basis(), Vector3(c.x + s * (r.size.x * 0.5 + 0.12), y + 0.45, c.y + k)), Vector3(0.2, 0.85, 0.04), col, 0.6)
			k += 1.2


## Garde-corps le long de points navire ; des montants manquent ou sont tordus.
static func _rail(m: M, xf: Transform3D, pts: PackedVector3Array, rng: RandomNumberGenerator, miss := 0.18) -> void:
	var col := Color(WHITE, 0.35, 1, STEEL)
	var tops := []
	for p in pts:
		if rng.randf() < miss:
			tops.append(null)
			continue
		var lean := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
		if rng.randf() < 0.15:
			lean *= 4.0
		var t := p + Vector3(0, 1.0, 0) + lean
		_seg(m, xf * (p - Vector3(0, 0.05, 0)), xf * t, 0.028, 4, col)
		tops.append(t)
	for i in pts.size() - 1:
		if tops[i] == null or tops[i + 1] == null:
			continue
		for f in [1.0, 0.66, 0.33]:
			if rng.randf() < 0.14:
				continue
			_seg(m, xf * pts[i].lerp(tops[i], f), xf * pts[i + 1].lerp(tops[i + 1], f), 0.022, 4, col)


static func _porthole(m: M, p: Vector3, n: Vector3, r: float) -> void:
	var a := n.cross(Vector3.UP).normalized()
	var b := a.cross(n)
	var ring := PackedVector3Array()
	for i in 13:
		var t := TAU * i / 12.0
		ring.append(p + (a * cos(t) + b * sin(t)) * r + n * 0.03)
	_tube(m, ring, 0.035, 0.035, 4, Color(BARE, 0.6, 1, STEEL))
	var c := m.add(p + n * 0.02, n, Vector2.ZERO, Vector2(9, 0), Color(0, 1, 0.4, DARK))
	var f := m.v.size()
	for i in 13:
		m.add(ring[i] - n * 0.01, n, Vector2.ZERO, Vector2(9, 0), Color(0, 1, 0.4, DARK))
	for i in 12:
		m.tri(c, f + i, f + i + 1)


static func _bow_top(m: M, q: int, xf: Transform3D, nz: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var hatch := Rect2(-2.7, -14.5, 5.4, 9.5) if q < 2 else Rect2()
	_deck(m, q, xf, -18.6, BOW_CUT + 0.6, 0.0, hatch, true, nz, DECK)
	_deck(m, q, xf, -28.7, -18.4, 2.3, Rect2(), true, nz, DECK)
	# cloison du gaillard avec deux portes
	var y := _deck_y(-18.5)
	var w := _half_w(-18.5, y + 1.0) * 2.0 - 0.1
	var doors := [Rect2(1.0, 0.25, 0.8, 1.75), Rect2(w - 1.8, 0.25, 0.8, 1.75)] if q < 2 else []
	_wall(m, q, xf * Vector3(-w * 0.5, y, -18.5), xf.basis.x, xf.basis.y, w, 2.35, doors, Color(WHITE, 1, 0.9, STEEL), nz, 0.2, 0.7)
	var mast_c := Color(OCHRE, 0.55, 1, STEEL)
	# mât de charge cassé, corne tombée en travers vers la cassure
	var my := _deck_y(-16.6)
	var foot := Vector3(0, my, -16.6)
	var head := foot + Vector3(0.1, 9.4, 0.5)
	var sd: int = [10, 6, 4][q]
	_tube(m, PackedVector3Array([xf * foot, xf * (foot + Vector3(0, 5, 0.1)), xf * head]), 0.27, 0.17, sd, mast_c, 0.4, true)
	if q == 2:
		return
	var stub := head + Vector3(1.6, -1.9, 1.5)
	_tube(m, PackedVector3Array([xf * head, xf * (head + Vector3(0.35, 0.15, 0.3)), xf * stub]), 0.15, 0.1, 6, mast_c, 0.4, true)
	_seg(m, xf * (foot + Vector3(-1.6, 7.0, 0.3)), xf * (foot + Vector3(1.6, 7.1, 0.3)), 0.1, 6, mast_c, 0.4, true)
	_tube(m, PackedVector3Array([xf * (foot + Vector3(0.5, 1.2, 0.5)), xf * Vector3(3.2, _deck_y(-9) + 1.75, -9.5), xf * Vector3(6.3, _deck_y(-4) + 1.0, -3.4)]), 0.15, 0.11, 7, mast_c, 0.6, true)
	if q > 0:
		return
	_hatch(m, xf, hatch, 0.0)
	var cab := Color(BARE, 0.5, 0.8, STEEL)
	# haubans, dont deux rompus qui pendent
	var top := xf * (foot + Vector3(0, 8.8, 0.4))
	_cable(m, top, xf * Vector3(0, _deck_y(-27.5) + 2.5, -27.5), 0.7, 0.022, cab, 12)
	_cable(m, top, xf * Vector3(-3.9, _deck_y(-15) + 1.0, -14.2), 0.25, 0.022, cab)
	_cable(m, top, xf * Vector3(4.0, _deck_y(-15) + 1.0, -14.2), 0.9, 0.022, cab)
	_cable(m, xf * (foot + Vector3(1.6, 7.1, 0.3)), xf * Vector3(6.0, _deck_y(-4) + 1.1, -3.8), 1.6, 0.02, cab, 12)
	_cable(m, xf * (foot + Vector3(-1.5, 7.0, 0.3)), xf * (foot + Vector3(-1.9, 1.6, 1.3)), 0.0, 0.02, cab, 4)
	# taquets d'échelle du mât
	for i in 14:
		var yy := 1.0 + i * 0.5
		_seg(m, xf * (foot + Vector3(-0.2, yy, -0.34)), xf * (foot + Vector3(0.2, yy, -0.34)), 0.018, 4, cab)
	# guindeau
	var g := Vector3(0, _deck_y(-23.6) + 2.4, -23.6)
	var dk := Color(DECK, 0.45, 0.85, STEEL)
	_box(m, xf * Transform3D(Basis(), g + Vector3(0, 0.12, 0)), Vector3(2.9, 0.22, 1.2), dk)
	_seg(m, xf * (g + Vector3(-1.75, 0.7, 0)), xf * (g + Vector3(1.75, 0.7, 0)), 0.11, 8, dk, 0.3, true)
	for x in [-1.45, -0.6, 0.6, 1.45]:
		_seg(m, xf * (g + Vector3(x - 0.17, 0.7, 0)), xf * (g + Vector3(x + 0.17, 0.7, 0)), 0.42 if absf(x) > 1.0 else 0.34, 14, dk, 0.4, true)
		_seg(m, xf * (g + Vector3(x - 0.2, 0.7, 0)), xf * (g + Vector3(x - 0.16, 0.7, 0)), 0.5, 14, dk, 0.4, true)
	_box(m, xf * Transform3D(Basis(), g + Vector3(0, 0.55, 0.1)), Vector3(0.6, 0.8, 0.9), dk)
	# bittes, manches à air
	for b in [[-2.3, -21.0, 2.3], [2.3, -21.0, 2.3], [-3.9, -6.2, 0.0], [3.9, -12.5, 0.0]]:
		for k in [-0.28, 0.28]:
			var bp := Vector3(b[0], _deck_y(b[1]) + b[2], b[1] + k)
			_seg(m, xf * bp, xf * (bp + Vector3(0, 0.55, 0)), 0.13, 9, dk, 0.4, true)
	_cowl(m, xf, Vector3(-1.7, _deck_y(-20) + 2.35, -19.8), 1.3, 0.6)
	_cowl(m, xf, Vector3(1.9, _deck_y(-20) + 2.35, -19.6), 1.1, -1.9)
	# garde-corps du gaillard
	for s in [-1.0, 1.0]:
		var r := PackedVector3Array()
		var z := -28.2
		while z < -18.6:
			var yy := _top_y(z)
			r.append(Vector3(s * maxf(_half_w(z, yy) - 0.12, 0.05), yy, z))
			z += 1.35
		_rail(m, xf, r, rng, 0.22)
	# écubier, chaîne, ancre bâbord encore à poste, chaîne tribord filée à l'eau
	for s in [-1.0, 1.0]:
		var hy := _deck_y(-25.6) + 0.55
		var hp := _hull_pt(-25.6, hy, s)
		var hn := _hull_n(-25.6, hy, s)
		_porthole(m, xf * (hp + hn * 0.03), (xf.basis * hn).normalized(), 0.3)
		var start := xf * (hp + hn * 0.18)
		if s > 0.0:
			_chain(m, start, Vector3(start.x - 1.4, -1.5, start.z + 0.9 * signf(start.z)), 0.4)
		else:
			_anchor(m, start, (xf.basis * hn).normalized())


static func _cowl(m: M, xf: Transform3D, p: Vector3, h: float, yaw: float) -> void:
	var d := Vector3(sin(yaw), 0, cos(yaw))
	var col := Color(WHITE, 0.4, 0.9, STEEL)
	var a := PackedVector3Array([xf * p, xf * (p + Vector3(0, h * 0.7, 0)), xf * (p + Vector3(0, h, 0) + d * 0.08), xf * (p + Vector3(0, h + 0.2, 0) + d * 0.3)])
	_tube(m, a, 0.17, 0.2, 10, col)
	_tube(m, PackedVector3Array([a[3], xf * (p + Vector3(0, h + 0.24, 0) + d * 0.52)]), 0.2, 0.36, 10, col)


static func _chain(m: M, a: Vector3, b: Vector3, sag: float) -> void:
	var n := int(a.distance_to(b) / 0.27)
	var col := Color(BARE, 0.5, 0.85, STEEL)
	for i in n:
		var t := (i + 0.5) / n
		var c := a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		var dir := ((b - a).normalized() - Vector3.UP * sag * (4.0 - 8.0 * t) / a.distance_to(b)).normalized()
		var sd := dir.cross(Vector3.UP).normalized()
		if i % 2 == 0:
			sd = dir.cross(sd)
		var l := PackedVector3Array()
		for k in 9:
			var an := TAU * k / 8.0
			l.append(c + dir * cos(an) * 0.2 + sd * sin(an) * 0.11)
		_tube(m, l, 0.035, 0.035, 4, col)


static func _anchor(m: M, p: Vector3, n: Vector3) -> void:
	var col := Color(BARE, 0.55, 0.9, STEEL)
	var dn := (Vector3.DOWN - n * n.dot(Vector3.DOWN)).normalized()
	var sd := dn.cross(n).normalized()
	_tube(m, PackedVector3Array([p, p + dn * 1.3 + n * 0.12]), 0.1, 0.13, 8, col, 0.3, true)
	var c := p + dn * 1.35 + n * 0.14
	_box(m, Transform3D(Basis(sd, dn, sd.cross(dn)), c), Vector3(0.95, 0.3, 0.34), col)
	for s in [-1.0, 1.0]:
		_tube(m, PackedVector3Array([c + sd * s * 0.42, c + sd * s * 0.5 - dn * 0.5 + n * 0.12, c + sd * s * 0.46 - dn * 0.95 + n * 0.2]), 0.14, 0.03, 6, col, 0.3, true)


static func _stern_top(m: M, q: int, xf: Transform3D, nz: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	_deck(m, q, xf, STERN_CUT - 0.6, 13.9, 0.0, Rect2(-2.7, 4.0, 5.4, 7.0) if q < 2 else Rect2(), false, nz, DECK)
	_deck(m, q, xf, 13.8, 28.6, 2.3, Rect2(), false, nz, DECK)
	var bx := xf.basis.x
	var by := xf.basis.y
	var bz := xf.basis.z
	var white := Color(WHITE, 1, 0.95, STEEL)
	# façade de dunette
	var y := _deck_y(13.8)
	var w := _half_w(13.8, y + 1.0) * 2.0 - 0.1
	var front := [Rect2(0.9, 0.25, 0.8, 1.75), Rect2(2.9, 1.1, 0.5, 0.5), Rect2(4.5, 1.1, 0.5, 0.5), Rect2(w - 1.7, 0.25, 0.8, 1.75)]
	_wall(m, q, xf * Vector3(w * 0.5, y, 13.8), -bx, by, w, 2.35, front if q < 2 else [], white, nz, 0.2, 0.1)
	var y1 := _deck_y(20.0) + 2.36
	# premier étage
	var sq := [Rect2(0.8, 1.0, 0.6, 0.6), Rect2(2.4, 1.0, 0.6, 0.6), Rect2(4.0, 1.0, 0.6, 0.6), Rect2(6.0, 0.2, 0.8, 1.75), Rect2(7.6, 1.0, 0.6, 0.6)]
	_house(m, q, xf, Vector3(0, y1, 15.4), 3.35, 9.2, 2.35, [Rect2(0.8, 1.0, 0.6, 0.6), Rect2(2.3, 1.0, 0.6, 0.6), Rect2(3.8, 1.0, 0.6, 0.6), Rect2(5.3, 1.0, 0.6, 0.6)], sq, 0.12, nz)
	_roof(m, q, xf, Vector3(0, y1 + 2.35, 15.0), 3.75, 10.0, nz, 0.1)
	# passerelle : grandes baies, ailerons
	var y2 := y1 + 2.43
	var bays := []
	for i in 5:
		bays.append(Rect2(0.35 + i * 0.98, 1.05, 0.76, 0.85))
	_house(m, q, xf, Vector3(0, y2, 15.7), 2.6, 4.4, 2.35, bays, [Rect2(0.3, 1.05, 0.8, 0.85), Rect2(1.5, 1.05, 0.8, 0.85), Rect2(3.0, 0.15, 0.8, 1.8)], 0.1, nz)
	_roof(m, q, xf, Vector3(0, y2 + 2.35, 15.2), 3.0, 5.3, nz, 0.16)
	for s in [-1.0, 1.0]:
		_box(m, xf * Transform3D(Basis(), Vector3(s * 3.7, y2, 16.9)), Vector3(2.2, 0.1, 2.3), white, 0.3)
		if q < 2:
			_box(m, xf * Transform3D(Basis(), Vector3(s * 3.7, y2 + 0.5, 15.78)), Vector3(2.2, 1.0, 0.05), white, 0.35)
			_box(m, xf * Transform3D(Basis(), Vector3(s * 4.78, y2 + 0.5, 16.9)), Vector3(0.05, 1.0, 2.3), white, 0.4)
			_seg(m, xf * Vector3(s * 4.6, y2, 17.9), xf * Vector3(s * 3.45, y1, 17.9), 0.05, 5, white)
			_seg(m, xf * Vector3(s * 4.6, y2, 15.9), xf * Vector3(s * 3.45, y1, 15.9), 0.05, 5, white)
	# cheminée : ovale, bandeau, coiffe
	var fs: int = [22, 12, 6][q]
	var fp := PackedVector3Array()
	var fuv := PackedVector2Array()
	var fd := PackedFloat32Array()
	var fh := PackedFloat32Array()
	var rows: int = [8, 4, 2][q]
	for j in rows:
		var fy := 3.5 * j / (rows - 1)
		for i in fs + 1:
			var an := TAU * i / fs
			var pt := Vector3(cos(an) * 1.05, y1 + 2.4 + fy, 22.3 + sin(an) * 1.5 + fy * 0.16)
			var dn := nz.get_noise_3d(cos(an) * 0.8, fy * 0.5, sin(an) * 0.8 + 70.0)
			pt += Vector3(cos(an), 0, sin(an)) * dn * 0.3
			fp.append(xf * pt)
			fuv.append(Vector2(an * 1.27, -fy))
			fd.append((dn + 0.5) * 3.0 if q == 0 else 1.0)
			fh.append(20.0 + fy)
	_grid(m, fp, fuv, fd, fh, fs + 1, rows, Vector3.ZERO, xf * Vector3(0, y1 + 4.0, 22.5), Color(OCHRE, 1, 1, STEEL), 0.8, 0.05 if q == 0 else 0.0)
	# mâtereau radar
	var mb := Vector3(0, y2 + 2.4, 18.6)
	_tube(m, PackedVector3Array([xf * mb, xf * (mb + Vector3(0.15, 2.6, 0.2)), xf * (mb + Vector3(0.6, 4.6, 0.5))]), 0.1, 0.05, 6, white, 0.5, true)
	if q == 2:
		return
	_seg(m, xf * (mb + Vector3(-1.0, 2.3, 0.2)), xf * (mb + Vector3(1.2, 2.6, 0.2)), 0.045, 5, white, 0.5, true)
	# mât arrière et porte-manteaux des canots
	_tube(m, PackedVector3Array([xf * Vector3(0, y1, 26.4), xf * Vector3(0.1, y1 + 5.6, 26.8)]), 0.14, 0.08, 7, Color(OCHRE, 0.5, 1, STEEL), 0.5, true)
	for s in [-1.0, 1.0]:
		for z in [20.4, 23.8]:
			var dv := PackedVector3Array()
			var out: float = 1.0 if (s > 0.0 or z < 21.0) else 0.3
			for k in 7:
				var t := k / 6.0
				dv.append(xf * Vector3(s * (3.9 + out * 1.1 * t * t), y1 + 2.9 * sin(t * PI * 0.55), z))
			_tube(m, dv, 0.09, 0.06, 6, white, 0.5, true)
	if q > 0:
		return
	var cab := Color(BARE, 0.5, 0.8, STEEL)
	_cable(m, xf * Vector3(5.0, y1 + 2.9, 20.4), xf * Vector3(5.2, y1 - 1.8, 20.9), 0.0, 0.02, cab, 4)
	_cable(m, xf * Vector3(5.0, y1 + 2.9, 23.8), xf * Vector3(5.0, y1 + 2.9, 20.4), 0.8, 0.02, cab)
	_cable(m, xf * Vector3(0.1, y1 + 5.4, 26.8), xf * Vector3(0.2, y1 + 5.7, 23.0), 0.5, 0.02, cab)
	_cable(m, xf * (mb + Vector3(0.1, 2.4, 0.2)), xf * Vector3(-1.0, y1 + 5.8, 22.6), 0.6, 0.02, cab)
	# coiffe de cheminée, tuyaux
	var ring := PackedVector3Array()
	for i in 23:
		var an := TAU * i / 22.0
		ring.append(xf * Vector3(cos(an) * 1.1, y1 + 5.85, 22.86 + sin(an) * 1.55))
	_tube(m, ring, 0.07, 0.07, 5, Color(OCHRE, 0.4, 1, STEEL))
	_seg(m, xf * Vector3(1.0, y1 + 2.4, 21.0), xf * Vector3(1.0, y1 + 6.4, 21.5), 0.06, 6, cab)
	_cowl(m, xf, Vector3(-2.3, y1 + 2.4, 21.2), 1.2, 2.9)
	_cowl(m, xf, Vector3(2.3, y1 + 2.4, 24.0), 0.9, 0.7)
	_hatch(m, xf, Rect2(-2.7, 7.6, 5.4, 3.4), 0.0)
	# garde-corps de dunette, du toit et des échelles
	for s in [-1.0, 1.0]:
		var r := PackedVector3Array()
		var z := 14.6
		while z < 28.4:
			var yy := _top_y(z)
			r.append(Vector3(s * maxf(_half_w(z, yy) - 0.12, 0.05), yy, z))
			z += 1.35
		_rail(m, xf, r, rng, 0.2)
		var r2 := PackedVector3Array()
		for i in 5:
			r2.append(Vector3(s * 3.65, y1 + 2.42, 19.6 + i * 1.3))
		_rail(m, xf, r2, rng, 0.25)
		# échelle inclinée dunette -> pont supérieur
		var la := Vector3(s * 3.75, y1, 24.9)
		var lb := Vector3(s * 3.75, y1 + 2.4, 23.7)
		for o in [0.0, 0.6]:
			_box(m, xf * _along(la + Vector3(s * o, 0, 0), lb + Vector3(s * o, 0, 0)), Vector3(0.04, 0.16, la.distance_to(lb)), white)
		for i in 8:
			var st := la.lerp(lb, (i + 0.5) / 8.0) + Vector3(s * 0.3, 0, 0)
			_box(m, xf * Transform3D(Basis(), st), Vector3(0.58, 0.03, 0.2), white)
		for z2 in [15.5, 17.2, 20.6, 22.6, 24.6]:
			var hy := _deck_y(z2) + 1.2
			var hn := _hull_n(z2, hy, s)
			_porthole(m, xf * (_hull_pt(z2, hy, s) + hn * 0.03), (xf.basis * hn).normalized(), 0.19)
	for x in [-3.0, 3.0]:
		for k in [-0.28, 0.28]:
			var bp := Vector3(x, _deck_y(26.2) + 2.3, 25.9 + k)
			_seg(m, xf * bp, xf * (bp + Vector3(0, 0.55, 0)), 0.13, 9, Color(DECK, 0.45, 0.85, STEEL), 0.4, true)


static func _along(a: Vector3, b: Vector3) -> Transform3D:
	var z := (b - a).normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5)


## Rouf : quatre cloisons, p = milieu bas de la façade avant.
static func _house(m: M, q: int, xf: Transform3D, p: Vector3, hw: float, l: float, h: float, fw: Array, sw: Array, rot: float, nz: FastNoiseLite) -> void:
	var bx := xf.basis.x
	var by := xf.basis.y
	var bz := xf.basis.z
	var col := Color(WHITE, 1, 0.95, STEEL)
	var none := []
	_wall(m, q, xf * (p + Vector3(hw, 0, 0)), -bx, by, hw * 2.0, h, fw if q < 2 else none, col, nz, rot, 0.15)
	_wall(m, q, xf * (p + Vector3(-hw, 0, l)), bx, by, hw * 2.0, h, [Rect2(hw - 0.4, 0.2, 0.8, 1.75)] if q < 2 else none, col, nz, rot, 0.35)
	_wall(m, q, xf * (p + Vector3(-hw, 0, 0)), bz, by, l, h, sw if q < 2 else none, col, nz, rot, 0.55)
	var ms := []
	for r in sw:
		ms.append(Rect2(l - r.end.x, r.position.y, r.size.x, r.size.y))
	_wall(m, q, xf * (p + Vector3(hw, 0, l)), -bz, by, l, h, ms if q < 2 else none, col, nz, rot, 0.75)


static func _roof(m: M, q: int, xf: Transform3D, p: Vector3, hw: float, l: float, nz: FastNoiseLite, rot: float) -> void:
	_wall(m, q, xf * (p + Vector3(-hw, 0.0, l)), xf.basis.x, -xf.basis.z, hw * 2.0, l, [], Color(DECK, 1, 0.95, STEEL), nz, rot, 0.45)
	if q == 2:
		return
	for s in [-1.0, 1.0]:
		_box(m, xf * Transform3D(Basis(), p + Vector3(s * hw, 0.0, l * 0.5)), Vector3(0.06, 0.2, l), Color(WHITE, 0.6, 0.95, STEEL), 0.2)
		_box(m, xf * Transform3D(Basis(), p + Vector3(0, 0.0, l * 0.5 + s * l * 0.5)), Vector3(hw * 2.0, 0.2, 0.06), Color(WHITE, 0.6, 0.95, STEEL), 0.3)


# ------------------------------------------------------------------ tremplin et débris

static func _ramp(m: M, q: int, nz: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var nu: int = [23, 9, 3][q]
	var nv: int = [36, 12, 4][q]
	var p := PackedVector3Array()
	var uv := PackedVector2Array()
	var d := PackedFloat32Array()
	var h := PackedFloat32Array()
	for j in nv:
		var t := lerpf(-0.06, 1.05, float(j) / (nv - 1))
		var z := lerpf(RAMP_A.z, RAMP_B.z, t)
		for i in nu:
			var x := lerpf(-1.14, 1.14, float(i) / (nu - 1)) * RAMP_HALF
			var sm := nz.get_noise_3d(x * 0.7, z * 0.7, 300.0)
			# surface de glisse propre au milieu ; seuls les bords sont déchirés et relevés
			var e := minf(RAMP_HALF * 1.12 - absf(x), (z - RAMP_B.z + 0.5) * 1.2)
			var k := e + minf(sm, 0.25) * 0.9
			var y := _ramp_h(t) - 0.05
			var out := maxf(absf(x) - RAMP_HALF * 0.86, 0.0)
			y -= out * out * 0.7 + sm * out * 0.5
			p.append(Vector3(x, y - 0.03 * (0.5 - 0.5 * cos(TAU * z / 0.84)), z))
			uv.append(Vector2(z * 1.0 + 100.0, x + 3.0))
			d.append(k)
			h.append(lerpf(3.0, 7.0, float(i) / (nu - 1)))
	_grid(m, p, uv, d, h, nu, nv, Vector3.UP, Vector3.ZERO, Color(HULL, 1, 1, STEEL), 0.5, 0.06 if q == 0 else 0.0)
	if q == 2:
		return
	# membrures et serres dessous, visibles depuis le large
	var col := Color(BARE, 0.25, 0.6, STEEL)
	var n := 16 if q == 0 else 6
	for i in n:
		var t := lerpf(0.25, 0.995, float(i) / (n - 1))
		var z := lerpf(RAMP_A.z, RAMP_B.z, t)
		var y := _ramp_h(t) - 0.2
		var hw := RAMP_HALF * rng.randf_range(0.84, 0.95)
		_box(m, Transform3D(Basis(), Vector3(rng.randf_range(-0.1, 0.1), y - 0.04, z)), Vector3(hw * 2.0, 0.22, 0.05), col, 0.3)
	for x in [-2.6, -0.9, 0.9, 2.6]:
		var pts := PackedVector3Array()
		for i in 7:
			var t := lerpf(0.2, 0.99, i / 6.0)
			pts.append(Vector3(x, _ramp_h(t) - 0.36, lerpf(RAMP_A.z, RAMP_B.z, t)))
		_tube(m, pts, 0.09, 0.09, 4, col)
	# béquilles : varangues tordues qui portent la lèvre
	for x in [-3.1, -1.5, 0.4, 1.9, 3.2]:
		var b := Vector3(x + rng.randf_range(-0.7, 0.7), -2.5, RAMP_B.z + rng.randf_range(0.6, 2.2))
		_tube(m, PackedVector3Array([b, b.lerp(Vector3(x, 1.9, RAMP_B.z + 0.5), 0.55) + Vector3(0.2, 0, -0.25), Vector3(x, 2.0, RAMP_B.z + 0.5)]), 0.16, 0.11, 6, col, 0.3)


static func _debris(m: M, q: int, nz: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var col := Color(BARE, 0.25, 0.8, STEEL)
	# moteur diesel resté sur sa carlingue, contre la poupe (hors du couloir)
	var e := Transform3D(Basis(Vector3.UP, 0.35) * Basis(Vector3.BACK, 0.16), Vector3(7.4, 0.15, -4.6))
	_box(m, e, Vector3(4.4, 1.5, 1.7), col, 0.2)
	if q == 0:
		for i in 5:
			var c := Vector3(-1.7 + i * 0.85, 1.05, 0)
			_seg(m, e * (c - Vector3(0, 0.35, 0)), e * (c + Vector3(0, 0.3, 0)), 0.32, 12, col, 0.3, true)
			_seg(m, e * (c + Vector3(0, 0.3, 0)), e * (c + Vector3(0, 0.48, 0)), 0.12, 6, col, 0.3, true)
			_tube(m, PackedVector3Array([e * (c + Vector3(0, 0.15, 0.3)), e * (c + Vector3(0, 0.2, 0.75)), e * (c + Vector3(0, -0.15, 0.85))]), 0.09, 0.09, 6, col)
		_seg(m, e * Vector3(-2.2, 0.9, 0.86), e * Vector3(2.4, 0.9, 0.86), 0.15, 8, col, 0.3, true)
		_seg(m, e * Vector3(2.2, 0.1, 0), e * Vector3(2.45, 0.1, 0), 1.0, 20, col, 0.3, true)
	# tôles arrachées à demi noyées au pied des deux cassures
	var spots := [[Vector3(-8.6, 0.1, 6.6), 0.5, 0.5, 2.6, 3.4], [Vector3(-7.0, -0.1, -5.8), 2.2, -0.6, 2.2, 2.8], [Vector3(8.4, 0.0, 7.6), 1.1, 0.7, 2.4, 3.0], [Vector3(-13.5, -0.2, 8.6), 0.2, 0.35, 3.0, 2.0], [Vector3(15.0, -0.1, 9.4), 2.7, 0.45, 2.0, 2.6]]
	for sp in spots:
		var bs := Basis(Vector3.UP, sp[1]) * Basis(Vector3.RIGHT, sp[2])
		var nu := 11 if q == 0 else 4
		var p := PackedVector3Array()
		var uv := PackedVector2Array()
		var d := PackedFloat32Array()
		var h := PackedFloat32Array()
		for j in nu:
			for i in nu:
				var fx := lerpf(-1.0, 1.0, float(i) / (nu - 1))
				var fz := lerpf(-1.0, 1.0, float(j) / (nu - 1))
				var x: float = fx * sp[3]
				var z: float = fz * sp[4]
				var sm := nz.get_noise_3d(x * 0.6 + sp[0].x, 500.0, z * 0.6)
				p.append(sp[0] + bs * Vector3(x, sm * 0.7 + 0.14 * x * x, z))
				uv.append(Vector2(z + sp[1] * 9.0, x))
				d.append((1.0 - maxf(absf(fx), absf(fz))) * 1.6 - 0.12 + sm * 1.1)
				h.append(4.0 + x)
		_grid(m, p, uv, d, h, nu, nu, bs.y, Vector3.ZERO, Color(HULL, 1, 0.9, STEEL), sp[1], 0.05 if q == 0 else 0.0)
	if q > 0:
		return
	# profilés tordus au bord du couloir, bas (moins de 1,6 m)
	for i in 12:
		var s := -1.0 if i % 2 == 0 else 1.0
		var a := Vector3(s * rng.randf_range(6.0, 8.4), -1.8, rng.randf_range(-7.0, 8.0))
		var b := a + Vector3(-s * rng.randf_range(-0.6, 0.7), rng.randf_range(2.3, 3.4), rng.randf_range(-1.2, 1.2))
		_tube(m, PackedVector3Array([a, a.lerp(b, 0.6) + Vector3(rng.randf_range(-0.3, 0.3), 0, 0.2), b]), 0.08, 0.06, 5, col, 0.3, true)


## Goémon accroché : touffes de rubans qui pendent des tôles autour de la ligne d'eau.
static func _weed(m: M, rng: RandomNumberGenerator) -> void:
	var cand := PackedInt32Array()
	# seulement les sommets réellement dessinés (la découpe en laisse d'inutilisés)
	var used := PackedByteArray()
	used.resize(m.v.size())
	for i in m.ix:
		used[i] = 1
	for i in m.v.size():
		if used[i] == 0:
			continue
		var y := m.v[i].y
		if y > -0.15 and y < 1.0 and m.c[i].a < 0.1:
			var p := m.v[i]
			# le tremplin reste glissant et propre au milieu
			if absf(p.x) < RAMP_HALF * 0.8 and p.z > RAMP_B.z:
				continue
			if rng.randf() < 1.15 - y:
				cand.append(i)
	if cand.is_empty():
		return
	for k in 270:
		var i := cand[rng.randi() % cand.size()]
		var p := m.v[i]
		var n := m.n[i]
		if m.c[i].r < 0.9 and rng.randf() < 0.3:
			n = -n
		var tint := rng.randf()
		for b in 9:
			var a := rng.randf() * TAU
			var side := Vector3(cos(a), 0, sin(a))
			var l := rng.randf_range(0.18, 0.62)
			var w := rng.randf_range(0.03, 0.075)
			var c := p + (side - n * side.dot(n)) * rng.randf() * 0.32
			var dir := (n * 0.6 + side * 0.6).normalized()
			var prev := -1
			for s in 4:
				var t := s / 3.0
				var pt := c + dir * 0.13 * sqrt(t) + Vector3.DOWN * l * pow(t, 1.4) + side * 0.06 * sin(t * 6.0 + a)
				var ww := w * (1.0 - 0.75 * t * t) * (0.6 + t)
				var ac := side.cross(Vector3.UP).normalized() * ww
				var nn := (n + Vector3.UP * (0.8 - t)).normalized()
				var col := Color(tint, t, 0.6 + 0.4 * t, WEED)
				var i0 := m.add(pt - ac, nn, Vector2(0, t), Vector2(9, tint), col)
				m.add(pt + ac, nn, Vector2(1, t), Vector2(9, tint), col)
				if prev >= 0:
					m.tri(prev, prev + 1, i0 + 1)
					m.tri(prev, i0 + 1, i0)
				prev = i0
