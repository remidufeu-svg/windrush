extends RefCounted
## Château perché de la map Bretagne (d'après la photo de remi, refs/chateau_remi.png).
## Cinq tours rondes en pentagone, mâchicoulis, courtine nord effondrée, logis en ruine à deux cheminées.
## Repère : mètres, Y haut, sol = y 0, face principale vers -Z. Tout en code, un seul matériau.
## Usage : add_child(preload("res://scripts/world/bretagne/chateau.gd").build())

const FOOTPRINT := Vector2(64.0, 54.0)
const FOUNDATION := 6.0
const FOUNDATION_T1 := 12.0   # la maîtresse tour descend plus bas : elle est au bord du vide
const LOD1_M := 250.0
const LOD2_M := 900.0
const SHADOW_M := 320.0

const K_ASHLAR := 0.0
const K_MOELLON := 0.2
const K_BLOCK := 0.4
const K_RUBBLE := 0.6
const K_PLANT := 0.8
const K_VOID := 1.0

## centre x, z, rayon, haut du fût
const T1 := [-20.5, -14.5, 7.0, 17.0]     # maîtresse tour (nord-ouest), couronnement complet
const T2 := [9.5, -18.5, 6.1, 16.2]       # tour nord-est, parapet perdu, consoles nues
const T3 := [25.5, -3.0, 4.6, 13.2]       # petite tour est, haut octogonal
const T4 := [16.5, 18.5, 5.2, 14.5]       # tour sud-est éventrée
const T5 := [-19.0, 17.0, 5.0, 10.5]      # tour sud-ouest arasée
const TL := [-3.5, 10.5, 3.7, 17.0]       # tour du logis, deux cheminées

static var _mat: ShaderMaterial


static func build(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Chateau"
	var m := material()
	var names := ["Lod0", "Lod1", "Lod2"]
	var a := [0.0, LOD1_M, LOD2_M]
	var b := [LOD1_M, LOD2_M, 0.0]
	for l in 3:
		var mi := MeshInstance3D.new()
		mi.name = names[l]
		mi.mesh = build_mesh(l, seed)
		mi.material_override = m
		mi.visibility_range_begin = a[l]
		mi.visibility_range_end = b[l]
		mi.visibility_range_begin_margin = 8.0 if l > 0 else 0.0
		mi.visibility_range_end_margin = 8.0 if l < 2 else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		if l == 1:
			var sh := MeshInstance3D.new()   # ombre seule jusqu'à 320 m
			sh.name = "Ombre"
			sh.mesh = mi.mesh
			sh.material_override = m
			sh.visibility_range_begin = LOD1_M
			sh.visibility_range_end = SHADOW_M
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			root.add_child(sh)
	return root


## [a, b, demi-largeur, hauteur du dessus, message], repère local (x, z)
static func obstacles() -> Array:
	var o := []
	var msg := "Touché le château"
	for t in [T1, T2, T3, T4, T5, TL]:
		var c := Vector2(t[0], t[1])
		o.append([c, c + Vector2(0.01, 0.0), t[2] + 0.4, t[3] + 5.0, msg])
	for w in _curtains():
		o.append([w.a, w.b, 1.4, 9.0, msg])
	return o


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/chateau.gdshader")
		_mat.set_shader_parameter("tex_granite", load("res://maps/porz_gwenn/tex/rock_albedo.res"))
		_mat.set_shader_parameter("nrm_granite", load("res://maps/porz_gwenn/tex/rock_normal.res"))
	return _mat


# ------------------------------------------------------------------ hasard

static func _h(a: float, b := 0.0) -> float:
	return fposmod(sin(a * 127.1 + b * 311.7) * 43758.5453, 1.0)


static func _vn(x: float, k := 0.0) -> float:
	var i := floorf(x)
	var f := x - i
	f = f * f * (3.0 - 2.0 * f)
	return lerpf(_h(i, k), _h(i + 1.0, k), f)


static func _curve(pts: Array, x: float) -> float:
	if x <= pts[0].x:
		return pts[0].y
	for i in range(1, pts.size()):
		if x < pts[i].x:
			return lerpf(pts[i - 1].y, pts[i].y, (x - pts[i - 1].x) / (pts[i].x - pts[i - 1].x))
	return pts[-1].y


# ------------------------------------------------------------------ maillage

class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	var lod := 0

	func tri(a: Vector3, b: Vector3, d: Vector3, na: Vector3, nb: Vector3, nd: Vector3, ua: Vector2, ub: Vector2, ud: Vector2, ca: Color, cb: Color, cd: Color) -> void:
		var g := (b - a).cross(d - a)
		if g.length_squared() < 1e-10:
			return
		if g.dot(na + nb + nd) > 0.0:   # sens horaire = face avant
			v.append_array([a, d, b]); n.append_array([na, nd, nb]); u.append_array([ua, ud, ub]); c.append_array([ca, cd, cb])
		else:
			v.append_array([a, b, d]); n.append_array([na, nb, nd]); u.append_array([ua, ub, ud]); c.append_array([ca, cb, cd])

	## a b c d dans l'ordre du tour
	func quad(p: Array, nn: Array, uu: Array, cc: Array) -> void:
		tri(p[0], p[1], p[2], nn[0], nn[1], nn[2], uu[0], uu[1], uu[2], cc[0], cc[1], cc[2])
		tri(p[0], p[2], p[3], nn[0], nn[2], nn[3], uu[0], uu[2], uu[3], cc[0], cc[2], cc[3])

	## quad plat, UV en mètres projetés, normale orientée vers out
	func flat(a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3, col: Color, uo := Vector2.ZERO) -> void:
		var g := (d - a).cross(e - b).normalized()
		if g.dot(out) < 0.0:
			g = -g
		var uv := func(p: Vector3) -> Vector2:
			if absf(g.y) > 0.7:
				return Vector2(p.x, p.z) + uo
			var t := Vector3(-g.z, 0.0, g.x).normalized()
			return Vector2(p.dot(t), p.y) + uo
		quad([a, b, d, e], [g, g, g, g], [uv.call(a), uv.call(b), uv.call(d), uv.call(e)], [col, col, col, col])

	func mesh() -> ArrayMesh:
		var st := SurfaceTool.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = u
		arr[Mesh.ARRAY_COLOR] = c
		st.create_from_arrays(arr)
		st.index()
		st.optimize_indices_for_cache()
		return st.commit()


## Chemin d'un mur : cercle {c, r, a0, bat} ou droite {a, dir, n, bat}. s en mètres.
static func _p(w: Dictionary, s: float, d: float, y: float) -> Vector3:
	var bat: float = w.bat
	var e := bat * pow(clampf(1.0 - y / 5.5, 0.0, 1.0), 1.6) + (0.10 * -y if y < 0.0 and bat > 0.0 else 0.0)
	if w.has("c"):
		var an: float = w.a0 + s / w.r
		var rr: float = w.r + e - d
		if w.get("facets", 0) > 0:
			var st: float = TAU / w.facets
			rr *= cos(st * 0.5) / cos(fposmod(an - w.a0, st) - st * 0.5)
		return Vector3(w.c.x + cos(an) * rr, y, w.c.y + sin(an) * rr)
	var q: Vector2 = w.a + w.dir * s + w.n * (e - d)
	return Vector3(q.x, y, q.y)


static func _n(w: Dictionary, s: float, mid: float) -> Vector3:
	if w.has("c"):
		var an: float = w.a0 + s / w.r
		if w.get("facets", 0) > 0:
			var st: float = TAU / w.facets
			an = w.a0 + (floorf(mid / w.r / st) + 0.5) * st
		return Vector3(cos(an), 0.0, sin(an))
	return Vector3(w.n.x, 0.0, w.n.y)


## Mur épais. w : len, y0, y1, thick, layers, step (m), kind, ocre, id, top: Callable(s, layer) -> hauteur,
## open: [{s, y, w, h, arch, through, frame}], ao_y (haut du fût sous les consoles), inner, closed.
static func _wall(g: Geo, w: Dictionary) -> void:
	var length: float = w.len
	var closed: bool = w.get("closed", false)
	var id: float = w.id
	var step: float = w.step
	var ops: Array = w.get("open", [])
	var layers: int = w.get("layers", 1)
	var ruin: bool = w.has("top")
	var th: float = w.thick
	var y0: float = w.get("y0", -FOUNDATION)
	var inner: bool = w.get("inner", ruin)
	var kind: float = w.kind
	var ocre: float = w.get("ocre", 0.0)
	var uo := Vector2(id * 37.0, id * 3.0)
	# découpe en longueur : pas irrégulier + bords des ouvertures
	var ss: Array[float] = []
	var cnt := maxi(int(round(length / step)), 3)
	if w.get("facets", 0) > 0:
		cnt = int(ceil(float(cnt) / w.facets)) * int(w.facets)
	for i in cnt + 1:
		var s := length * i / cnt
		if ruin and i > 0 and i < cnt and not w.has("facets"):
			s += (_h(i, id) - 0.5) * 0.55 * length / cnt
		ss.append(s)
	for o in ops:
		for e in [o.s - o.w * 0.5, o.s + o.w * 0.5]:
			for i in range(ss.size() - 2, 0, -1):
				if absf(ss[i] - e) < 0.22 and not o.get("_k%d" % i, false):
					var keep := false
					for o2 in ops:
						if absf(ss[i] - o2.s) <= o2.w * 0.5 + 0.001 and absf(absf(ss[i] - o2.s) - o2.w * 0.5) < 0.001:
							keep = true
					if not keep:
						ss.remove_at(i)
			ss.append(e)
			ss.sort()
	var ys: Array[float] = [y0]
	if y0 < 0.0:
		ys.append(0.0)
	for y in w.get("rows", []):
		ys.append(y)
	for o in ops:
		ys.append(o.y)
		ys.append(o.y + o.h)
	var ymax: float = w.y1
	ys.append(ymax)
	ys.sort()
	var ns := ss.size() - 1
	# hauteurs du haut du mur par colonne et par couche
	var tops := []
	for i in ns:
		var mid := (ss[i] + ss[i + 1]) * 0.5
		var row := []
		for j in layers:
			row.append(minf(w.top.call(mid, j), ymax) if ruin else ymax)
		tops.append(row)
	var aoy: float = w.get("ao_y", -99.0) if g.lod < 2 else -99.0
	var occ := func(y: float) -> float:
		var k := 1.0
		if aoy > -90.0:
			k = lerpf(0.35, 1.0, smoothstep(0.0, 1.9, aoy - y))
		return k * lerpf(0.72, 1.0, smoothstep(-0.5, 1.6, y))
	var inside := func(s: float, y: float) -> bool:
		for o in ops:
			if absf(s - o.s) < o.w * 0.5 and y > o.y and y < o.y + o.h:
				return true
		return false
	var through := func(s: float, y: float) -> bool:
		for o in ops:
			if o.get("through", false) and absf(s - o.s) < o.w * 0.5 and y > o.y and y < o.y + o.h:
				return true
		return false
	# hauteur d'un coin de sommet : colonne i, bord e (0/1), rang de profondeur jj ; pierres cassées en biais
	var ch := func(i: int, j: int, e: int, l: int) -> float:
		var own: float = tops[i][j]
		if not ruin or g.lod > 1:
			return own
		var o2 := i + (1 if e == 1 else -1)
		if o2 < 0 or o2 >= ns:
			if not closed:
				return own
			o2 = posmod(o2, ns)
		var df: float = tops[o2][j] - own
		var key := _h(i * 2.0 + e, id + j * 5.0 + l * 2.0)
		return own + clampf(df, -0.55, 0.55) * (0.15 + 0.4 * _h(minf(i, o2) * 3.0, id)) + (key - 0.5) * 0.16
	var all_y := ys
	for i in ns:
		var s0 := ss[i]
		var s1 := ss[i + 1]
		var mid := (s0 + s1) * 0.5
		if g.lod > 0:   # au loin, chaque colonne ne garde que les rangs utiles
			ys = [y0, ymax]
			if y0 < 0.0:
				ys.append(0.0)
			ys.append_array(w.get("rows", []))
			for o in ops:
				if absf(mid - o.s) < o.w * 0.5:
					ys.append(o.y)
					ys.append(o.y + o.h)
			ys.sort()
		else:
			ys = all_y
		var n0 := _n(w, s0, mid)
		var n1 := _n(w, s1, mid)
		for f in (2 if inner else 1):
			var d := 0.0 if f == 0 else th
			var lj := 0 if f == 0 else layers - 1
			if f == 1 and g.lod == 2 and w.has("c"):
				continue
			var h0: float = ch.call(i, lj, 0, 0 if f == 0 else 1)
			var h1: float = ch.call(i, lj, 1, 0 if f == 0 else 1)
			var hh := maxf(h0, h1)
			var hlo := minf(h0, h1)
			var sg := 1.0 if f == 0 else -1.0
			for k in ys.size() - 1:
				var a := ys[k]
				var b := minf(ys[k + 1], hh)
				if b - a < 0.01:
					continue
				if f == 1 and b <= 0.0:
					continue
				var last: bool = b >= hlo - 0.001
				var b0 := maxf(minf(b, h0), a) if last else b
				var b1 := maxf(minf(b, h1), a) if last else b
				var my := (a + b) * 0.5
				if (inside.call(mid, my) if f == 0 else through.call(mid, my)):
					continue
				var ca := Color(occ.call(a), 0.5, ocre, kind if f == 0 else K_MOELLON)
				var cb := Color(occ.call(b), 0.5, ocre, ca.a)
				if f == 1:
					ca.r *= 0.7
					cb.r *= 0.85
				g.quad([_p(w, s0, d, a), _p(w, s1, d, a), _p(w, s1, d, b1), _p(w, s0, d, b0)],
					[n0 * sg, n1 * sg, n1 * sg, n0 * sg],
					[Vector2(s0, a) + uo, Vector2(s1, a) + uo, Vector2(s1, b1) + uo, Vector2(s0, b0) + uo], [ca, ca, cb, cb])
		# dessus et décrochements
		var jt := func(ii: int, jj: int, y: float) -> Vector3:
			var dd := th * jj / layers
			var sx := ss[ii]
			var q := _p(w, sx, dd, y)
			if ruin and g.lod == 0:
				if jj > 0 and jj < layers:
					q += Vector3(_h(ii, jj + id) - 0.5, 0.0, _h(ii + 7.0, jj + id) - 0.5) * 0.28
			return q
		for j in layers:
			var t: float = tops[i][j]
			var cr := Color(0.95, 0.5, ocre, K_RUBBLE if ruin else K_BLOCK)
			cr.g = _h(i, id + j)
			var pa: Vector3 = jt.call(i, j, ch.call(i, j, 0, 0))
			var pb: Vector3 = jt.call(i + 1, j, ch.call(i, j, 1, 0))
			var pc: Vector3 = jt.call(i + 1, j + 1, ch.call(i, j, 1, 1))
			var pd: Vector3 = jt.call(i, j + 1, ch.call(i, j, 0, 1))
			if t > y0 + 0.1:
				g.flat(pa, pb, pc, pd, Vector3.UP, cr)
				if ruin and g.lod == 0 and _h(i * 5.0 + j, id + 9.0) > 0.87:
					_tuft(g, (pa + pb + pc + pd) * 0.25, i * 7.0 + j + id * 31.0)
			if j < layers - 1:
				var t2: float = tops[i][j + 1]
				var pe: Vector3 = jt.call(i, j + 1, ch.call(i, j + 1, 0, 0))
				var pf: Vector3 = jt.call(i + 1, j + 1, ch.call(i, j + 1, 1, 0))
				if absf(pe.y - pd.y) + absf(pf.y - pc.y) > 0.01:
					g.flat(pd, pc, pf, pe, n0 if t2 > t else -n0, Color(0.8, cr.g, ocre, K_RUBBLE))
			var ni := i + 1
			if ni >= ns:
				if not closed:
					continue
				ni = 0
			var t3: float = tops[ni][j]
			if absf(t3 - t) > 0.01 or (ruin and g.lod == 0):
				var tg := (_p(w, s1, 0.0, 0.0) - _p(w, s0, 0.0, 0.0)).normalized()
				var z0: Vector3 = jt.call(i + 1, j, ch.call(ni, j, 0, 0))
				var z1: Vector3 = jt.call(i + 1, j + 1, ch.call(ni, j, 0, 1))
				g.flat(pb, pc, z1, z0, tg if t > t3 else -tg, Color(0.85, cr.g, ocre, kind if j == 0 else K_RUBBLE))
	for o in ops:
		_opening(g, w, o, uo)


static func _opening(g: Geo, w: Dictionary, o: Dictionary, uo: Vector2) -> void:
	var s0: float = o.s - o.w * 0.5
	var s1: float = o.s + o.w * 0.5
	var y0: float = o.y
	var y1: float = o.y + o.h
	var thr: bool = o.get("through", false)
	var dep: float = w.thick if thr else minf(o.get("depth", 1.3), w.thick)
	if g.lod == 2 and thr == false:
		dep = 0.25
	var out := _n(w, o.s, o.s)
	var tg := Vector3(-out.z, 0.0, out.x)
	var a := [_p(w, s0, 0.0, y0), _p(w, s1, 0.0, y0), _p(w, s1, 0.0, y1), _p(w, s0, 0.0, y1)]
	var b := [_p(w, s0, dep, y0), _p(w, s1, dep, y0), _p(w, s1, dep, y1), _p(w, s0, dep, y1)]
	var fo := Color(0.85, _h(s0, w.id), 0.0, K_BLOCK)
	var fi := Color(0.85 if thr else 0.12, fo.g, 0.1, K_BLOCK)
	var ctr: Vector3 = (a[0] + a[2] + b[0] + b[2]) * 0.25
	for k in 4:
		var k2 := (k + 1) % 4
		var m: Vector3 = (a[k] + a[k2]) * 0.5
		var nn := (ctr - m)
		nn -= out * nn.dot(out)
		nn = nn.normalized()
		var ur := Vector2(_h(s0, k) * 60.0, _h(s1, k) * 60.0)
		var uu := [ur, ur + Vector2((a[k2] - a[k]).length(), 0), ur + Vector2((a[k2] - a[k]).length(), dep), ur + Vector2(0, dep)]
		g.quad([a[k], a[k2], b[k2], b[k]], [nn, nn, nn, nn], uu, [fo, fo, fi, fi])
	if not thr:
		var cv := Color(0, 0, 0, K_VOID)
		g.quad([b[0], b[1], b[2], b[3]], [out, out, out, out], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], [cv, cv, cv, cv])
	# arc : deux écoinçons au ras du mur
	if o.get("arch", false) and g.lod < 2:
		var seg := 6 if g.lod == 0 else 3
		var rise: float = minf(o.w * 0.5, o.h * 0.5)
		var ck := Color(0.95, 0.5, w.get("ocre", 0.0), w.kind)
		for side in [-1.0, 1.0]:
			var corner := _p(w, o.s + side * o.w * 0.5, -0.005, y1)
			var prev := _p(w, o.s + side * o.w * 0.5, -0.005, y1 - rise)
			var pu := Vector2(o.s + side * o.w * 0.5, y1 - rise) + uo
			for k in range(1, seg + 1):
				var an := PI * 0.5 * k / seg
				var sx: float = o.s + side * o.w * 0.5 * cos(an)
				var yy := y1 - rise + rise * sin(an)
				var cur := _p(w, sx, -0.005, yy)
				var cu := Vector2(sx, yy) + uo
				g.tri(corner, prev, cur, out, out, out, Vector2(o.s + side * o.w * 0.5, y1) + uo, pu, cu, ck, ck, ck)
				# intrados
				var pi2 := prev - out * dep
				var ci2 := cur - out * dep
				g.flat(prev, cur, ci2, pi2, ctr - (prev + cur) * 0.5 - out * out.dot(ctr - prev), fo)
				prev = cur
				pu = cu
	if g.lod > 0 or not o.get("frame", true):
		return
	# encadrement en pierres de taille : jambages en harpe, linteau ou claveaux, appui
	var mid := _p(w, o.s, 0.0, (y0 + y1) * 0.5)
	var hw: float = o.w * 0.5
	var jamb_top := y1 - (minf(o.w * 0.5, o.h * 0.5) if o.get("arch", false) else 0.0)
	var ny := maxi(int(round((jamb_top - y0) / 0.36)), 1)
	var bh := (jamb_top - y0) / ny
	for side in [-1.0, 1.0]:
		for k in ny:
			var bw := (0.23 if (k + (0 if side < 0 else 1)) % 2 == 0 else 0.36) + 0.05 * _h(k, o.s + side)
			var pc: Vector3 = _p(w, o.s + side * (hw + bw * 0.5), -0.0, y0 + bh * (k + 0.5))
			_block(g, pc, tg, out, bw * 0.5 - 0.006, bh * 0.5 - 0.006, 0.035 + 0.02 * _h(k, side), _h(k + side * 9.0, o.s))
	if o.get("arch", false):
		var rise: float = minf(hw, o.h * 0.5)
		var nv := 7
		for k in nv:
			var an := PI * (k + 0.5) / nv
			var rad := Vector3.UP * sin(an) * 1.0 + tg * -cos(an)
			var pc := _p(w, o.s - cos(an) * (hw + 0.17), 0.0, y1 - rise + sin(an) * (rise + 0.17))
			var tt := (Vector3.UP * cos(an) + tg * sin(an)).normalized()
			_block(g, pc, tt, out, PI * (hw + 0.1) / nv * 0.5, 0.17, 0.05, _h(k, o.s), rad.normalized())
	else:
		_block(g, _p(w, o.s, 0.0, y1 + 0.17), tg, out, hw + 0.26, 0.165, 0.05, _h(o.s, 4.0))
	_block(g, _p(w, o.s, 0.0, y0 - 0.09), tg, out, hw + 0.16, 0.085, 0.10, _h(o.s, 5.0))
	if o.get("cross", false):   # croisée de pierre
		var q := mid - out * 0.35
		_block(g, q, tg, out, 0.08, o.h * 0.5, 0.09, 0.4)
		_block(g, q + Vector3.UP * o.h * 0.14, tg, out, hw, 0.08, 0.09, 0.6)


## Bloc taillé chanfreiné, face avant vers out, dos dans le mur
static func _block(g: Geo, c: Vector3, t: Vector3, out: Vector3, hw: float, hh: float, pro: float, rnd: float, up := Vector3.UP) -> void:
	var col := Color(1.0, rnd, 0.12, K_BLOCK)
	var ch := minf(0.025, minf(hw, hh) * 0.4)
	var bk := []
	var fr := []
	for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		bk.append(c + t * hw * q[0] + up * hh * q[1] - out * 0.12)
		fr.append(c + t * hw * q[0] + up * hh * q[1] + out * (pro - ch))
	var tp := []
	for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		tp.append(c + t * (hw - ch) * q[0] + up * (hh - ch) * q[1] + out * pro)
	var uo := Vector2(rnd * 13.0, rnd * 29.0)
	g.flat(tp[0], tp[1], tp[2], tp[3], out, col, uo)
	for k in 4:
		var k2 := (k + 1) % 4
		var o2: Vector3 = ((fr[k] + fr[k2]) * 0.5 - c)
		o2 = (o2 - out * o2.dot(out)).normalized()
		g.flat(fr[k], fr[k2], tp[k2], tp[k], o2 + out, col, uo)
		g.flat(bk[k], bk[k2], fr[k2], fr[k], o2, col, uo)


## Bloc brut (éboulis)
static func _rock(g: Geo, c: Vector3, sz: Vector3, sd: float) -> void:
	var b := Basis.from_euler(Vector3(_h(sd, 1.0) * 0.9 - 0.45, _h(sd, 2.0) * TAU, _h(sd, 3.0) * 0.9 - 0.45))
	var p := []
	for i in 8:
		var q := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		q *= Vector3(0.5 + 0.6 * _h(sd, 10.0 + i), 0.45 + 0.6 * _h(sd, 20.0 + i), 0.5 + 0.6 * _h(sd, 30.0 + i))
		p.append(c + b * (q * sz * 0.5))
	var col := Color(0.55 + 0.25 * _h(sd, 6.0), _h(sd, 5.0), 0.05, K_RUBBLE)
	for f in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
		var m: Vector3 = (p[f[0]] + p[f[1]] + p[f[2]] + p[f[3]]) * 0.25
		g.flat(p[f[0]], p[f[1]], p[f[2]], p[f[3]], m - c, col, Vector2(sd * 3.0, sd))


# ------------------------------------------------------------------ couronnement

## Consoles à trois ressauts arrondis, et parapet sur petits arcs
static func _corbels(g: Geo, t: Array, y: float, proj: float, count: int, parapet: float, missing: float, id: float) -> void:
	var c := Vector2(t[0], t[1])
	var r: float = t[2]
	if g.lod == 2:
		count = 0
	elif g.lod == 1:
		count = int(count * 0.8)
	var hc := 1.05
	var hw := 0.17 if g.lod == 0 else 0.2
	var lost := func(k: int) -> bool:
		return _h(k, id) < missing
	for k in count:
		if lost.call(k):
			continue
		var an := TAU * k / count
		var out := Vector3(cos(an), 0.0, sin(an))
		var tg := Vector3(-out.z, 0.0, out.x)
		var org := Vector3(c.x, y, c.y) + out * (r - 0.05)
		var pr := []   # profil (saillie, hauteur) de bas en haut
		if g.lod == 0:
			for s in 3:
				var x0 := proj * s / 3.0
				var yy := hc * s / 3.0
				pr.append(Vector2(x0 + 0.03, yy))
				pr.append(Vector2(x0 + proj * 0.29, yy + hc * 0.14))
				pr.append(Vector2(x0 + proj / 3.0, yy + hc / 3.0))
		else:
			pr = [Vector2(0.0, 0.0), Vector2(proj, hc * 0.8), Vector2(proj, hc)]
		var col := Color(0.8, _h(k, id + 2.0), 0.15, K_BLOCK)
		var cb := Color(0.45, col.g, 0.15, K_BLOCK)
		for m in range(1, pr.size()):
			var a: Vector2 = pr[m - 1]
			var b: Vector2 = pr[m]
			var pa := org + out * a.x + Vector3.UP * a.y
			var pb := org + out * b.x + Vector3.UP * b.y
			var sd := (b - a)
			var nn := (out * sd.y - Vector3.UP * sd.x).normalized()
			g.flat(pa - tg * hw, pa + tg * hw, pb + tg * hw, pb - tg * hw, nn, col, Vector2(k * 1.3, id))
			for sg in [-1.0, 1.0]:
				var q0: Vector3 = org + tg * hw * sg
				g.flat(q0 + Vector3.UP * a.y, q0 + out * a.x + Vector3.UP * a.y, q0 + out * b.x + Vector3.UP * b.y, q0 + Vector3.UP * b.y, tg * sg, cb, Vector2(k * 1.3, id))
		if parapet <= 0.0:
			# tablette restée en place sur une partie des consoles
			g.flat(org + Vector3.UP * hc - tg * hw, org + Vector3.UP * hc + tg * hw, org + Vector3.UP * hc + tg * hw + out * proj, org + Vector3.UP * hc - tg * hw + out * proj, Vector3.UP, col)
			if g.lod == 0 and _h(k, id + 5.0) < 0.42 and not lost.call((k + 1) % count):
				var a2 := an + TAU / count * 0.5
				var o2 := Vector3(cos(a2), 0.0, sin(a2))
				_slab(g, Vector3(c.x, y + hc + 0.12, c.y) + o2 * (r + proj * 0.5), o2, TAU * (r + proj) / count * 0.5 + 0.12, 0.12, proj * 0.55, col)
	# chemin de ronde
	var ns := [60, 18, 8][g.lod] as int
	var yt := y + hc
	var ro := r + proj
	if parapet <= 0.0:
		_annulus(g, c, r - 2.2, r + 0.02, yt, ns, 1.0, K_RUBBLE)
		if g.lod == 2:
			_ring_wall(g, c, ro - 0.15, ro - 0.5, y + 0.3, yt, 14, 0.55, id)
		return
	var ph := parapet
	_annulus(g, c, r - 2.2, ro - 0.42, yt, ns, 1.0, K_RUBBLE)
	# parapet extérieur : bas découpé en petits arcs entre consoles
	var bays := count if count > 0 else 14
	var seg := [4, 1, 1][g.lod] as int
	var co := Color(1.0, 0.5, 0.55, K_ASHLAR)
	var lift := 0.24 if g.lod == 0 else 0.0
	var yb := yt - 0.02 if g.lod < 2 else y + 0.35
	for k in bays * seg:
		var a0 := TAU * k / (bays * seg)
		var a1 := TAU * (k + 1) / (bays * seg)
		var f0 := fposmod(float(k) / seg, 1.0)
		var f1 := f0 + 1.0 / seg
		var l0 := lift * sin(PI * f0)
		var l1 := lift * sin(PI * f1)
		var n0 := Vector3(cos(a0), 0, sin(a0))
		var n1 := Vector3(cos(a1), 0, sin(a1))
		var base := Vector3(c.x, 0, c.y)
		var s0 := a0 * ro
		var s1 := a1 * ro
		var h0 := yt + ph
		var h1 := yt + ph
		var uo := Vector2(id * 11.0, 4.0)
		# face, bandeau haut en saillie, dos, dessous sombre
		g.quad([base + n0 * ro + Vector3.UP * (yb + l0), base + n1 * ro + Vector3.UP * (yb + l1), base + n1 * ro + Vector3.UP * h1, base + n0 * ro + Vector3.UP * h0],
			[n0, n1, n1, n0], [Vector2(s0, yb + l0) + uo, Vector2(s1, yb + l1) + uo, Vector2(s1, h1) + uo, Vector2(s0, h0) + uo], [co, co, co, co])
		var ri := ro - 0.42
		var ci := Color(0.75, 0.5, 0.2, K_MOELLON)
		if g.lod < 2:
			g.quad([base + n0 * ri + Vector3.UP * yt, base + n1 * ri + Vector3.UP * yt, base + n1 * ri + Vector3.UP * h1, base + n0 * ri + Vector3.UP * h0],
				[-n0, -n1, -n1, -n0], [Vector2(s0, yt), Vector2(s1, yt), Vector2(s1, h1), Vector2(s0, h0)], [ci, ci, ci, ci])
			var cd := Color(0.3, 0.5, 0.2, K_BLOCK)
			g.flat(base + n0 * ro + Vector3.UP * (yb + l0), base + n1 * ro + Vector3.UP * (yb + l1), base + n1 * (r - 0.1) + Vector3.UP * (yb + l1), base + n0 * (r - 0.1) + Vector3.UP * (yb + l0), Vector3.DOWN, cd)
		# chaperon : dalles débordantes, chacune un peu décalée
		if g.lod == 0 and k % 3 == 0:
			var am := TAU * (k + 1.5) / (bays * seg)
			var om := Vector3(cos(am), 0, sin(am))
			_slab(g, base + om * (ro - 0.2) + Vector3.UP * (h0 + 0.09 + 0.03 * _h(k, id)), om, TAU * ro * 1.5 / (bays * seg) - 0.012, 0.09, 0.29, Color(1.0, _h(k, id + 1.0), 0.6, K_BLOCK))
		elif g.lod > 0:
			g.flat(base + n0 * ro + Vector3.UP * h0, base + n1 * ro + Vector3.UP * h1, base + n1 * ri + Vector3.UP * h1, base + n0 * ri + Vector3.UP * h0, Vector3.UP, Color(1, 0.5, 0.6, K_BLOCK))


## dalle : centre, direction de sortie, demi-longueur, demi-épaisseur, demi-profondeur
static func _slab(g: Geo, c: Vector3, out: Vector3, hl: float, hh: float, hd: float, col: Color) -> void:
	var t := Vector3(-out.z, 0.0, out.x)
	var uo := Vector2(col.g * 7.0, col.g * 3.0)
	var q := func(a: float, b: float, d: float) -> Vector3:
		return c + t * hl * a + Vector3.UP * hh * b + out * hd * d
	g.flat(q.call(-1, -1, 1), q.call(1, -1, 1), q.call(1, 1, 1), q.call(-1, 1, 1), out, col, uo)
	g.flat(q.call(-1, 1, -1), q.call(1, 1, -1), q.call(1, 1, 1), q.call(-1, 1, 1), Vector3.UP, col, uo)
	var dk := Color(0.5, col.g, col.b, col.a)
	g.flat(q.call(-1, -1, -1), q.call(1, -1, -1), q.call(1, -1, 1), q.call(-1, -1, 1), Vector3.DOWN, dk, uo)
	g.flat(q.call(-1, -1, -1), q.call(-1, -1, 1), q.call(-1, 1, 1), q.call(-1, 1, -1), -t, dk, uo)
	g.flat(q.call(1, -1, -1), q.call(1, -1, 1), q.call(1, 1, 1), q.call(1, 1, -1), t, dk, uo)


static func _annulus(g: Geo, c: Vector2, r0: float, r1: float, y: float, ns: int, occ: float, kind: float) -> void:
	var col := Color(occ, 0.5, 0.1, kind)
	for k in ns:
		var a0 := TAU * k / ns
		var a1 := TAU * (k + 1) / ns
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b := Vector3(c.x, y, c.y)
		g.flat(b + d0 * r0, b + d1 * r0, b + d1 * r1, b + d0 * r1, Vector3.UP, col)


static func _ring_wall(g: Geo, c: Vector2, r1: float, _r0: float, ya: float, yb: float, ns: int, occ: float, id: float) -> void:
	_wall(g, {c = c, r = r1, a0 = PI * 0.5, bat = 0.0, len = TAU * r1, closed = true, id = id, step = TAU * r1 / ns, thick = 0.4, kind = K_BLOCK, y0 = ya, y1 = yb, ao_y = yb + occ})


# ------------------------------------------------------------------ le château

static func _curtains() -> Array:
	var out := []
	for e in [[T1, T2], [T2, T3], [T3, T4], [T4, T5], [T5, T1]]:
		var a := Vector2(e[0][0], e[0][1])
		var b := Vector2(e[1][0], e[1][1])
		var d := (b - a).normalized()
		out.append({a = a + d * (e[0][2] - 0.9), b = b - d * (e[1][2] - 0.9), dir = d, n = Vector2(d.y, -d.x)})
	return out


static func _deg(w: Dictionary, deg: float) -> float:
	return fposmod(deg_to_rad(deg) - w.a0, TAU) * w.r


## fût de tour : openings = [azimut en degrés (0 = est, -90 = nord), y, larg, haut, arc]
static func _tower(g: Geo, t: Array, id: float, ops: Array, extra := {}) -> void:
	var st: float = [0.78, 2.6, 5.2][g.lod]
	var w := {c = Vector2(t[0], t[1]), r = t[2], a0 = PI * 0.5, bat = 0.55, len = TAU * t[2], closed = true, id = id,
		step = st, thick = 2.0, kind = K_ASHLAR, y1 = t[3], rows = [1.4, 3.0, 5.5] if g.lod == 0 else ([3.0] if g.lod == 1 else [])}
	w.merge(extra, true)
	var list := []
	for o in ops:
		if g.lod == 2 and o[2] * o[3] < 1.4:
			continue
		list.append({s = _deg(w, o[0]), y = o[1], w = o[2], h = o[3], arch = o.size() > 4 and o[4], through = w.get("thr", false)})
	w.open = list
	_wall(g, w)


static func _round(v: float, q: float) -> float:
	return roundf(v / q) * q


static func build_mesh(lod := 0, seed := 0) -> ArrayMesh:
	var g := Geo.new()
	g.lod = lod
	var sd := float(seed % 1000)
	var fine := lod == 0

	# --- maîtresse tour
	var t := T1
	_tower(g, t, 1.0 + sd, [[-108, 13.4, 1.0, 2.1], [-62, 14.0, 0.75, 1.3], [-101, 9.9, 1.05, 1.9, true], [-88, 5.9, 0.85, 1.7],
		[-76, 1.2, 0.36, 1.9], [-126, 5.4, 0.45, 0.8], [-150, 10.6, 0.8, 1.6], [170, 6.0, 0.4, 1.7], [-30, 12.6, 0.8, 1.5], [130, 11.0, 0.9, 1.8], [-168, 13.6, 0.7, 1.2]],
		{y0 = -FOUNDATION_T1, ao_y = t[3], rows = [1.4, 3.0, 5.5, t[3] - 2.0, t[3] - 0.9] if fine else ([t[3] - 2.0] if g.lod == 1 else [])})
	_corbels(g, t, t[3] - 0.75, 0.95, 46, 1.75, 0.0, 3.0)
	_drum(g, t, 0.95, t[3] + 0.3, 5.6, 11.0 + sd, [[-80, 2.1, 0.55, 0.6], [-120, 2.0, 0.5, 0.6], [20, 1.6, 0.9, 1.8], [140, 1.6, 0.9, 1.8]], 0.35, 0)

	# --- tour nord-est : consoles nues
	t = T2
	_tower(g, t, 2.0 + sd, [[-52, 11.2, 0.6, 1.1], [-100, 6.6, 1.25, 2.0], [-70, 11.4, 0.7, 1.7], [-128, 2.3, 0.8, 0.9], [-20, 7.2, 0.8, 1.5], [-140, 11.6, 0.6, 1.1], [60, 8.0, 0.9, 1.7]],
		{ao_y = t[3], rows = [1.4, 3.0, 5.5, t[3] - 2.0, t[3] - 0.9] if fine else ([t[3] - 2.0] if g.lod == 1 else [])})
	_corbels(g, t, t[3] - 0.75, 0.85, 40, 0.0, 0.07, 4.0)
	_drum(g, t, 1.0, t[3] + 0.3, 3.9, 12.0 + sd, [[-75, 1.7, 0.6, 0.7], [-30, 1.4, 0.8, 1.5], [100, 1.4, 0.9, 1.7]], 0.9, 0)

	# --- petite tour est, haut octogonal
	t = T3
	_tower(g, t, 3.0 + sd, [[-85, 9.3, 0.8, 1.1], [-88, 5.2, 0.8, 1.1], [-100, 1.4, 0.4, 1.4], [-20, 8.0, 0.8, 1.3], [30, 4.0, 0.4, 1.4], [-50, 6.4, 0.5, 0.9]],
		{ao_y = t[3], rows = [1.4, 3.0, 5.5, t[3] - 1.8, t[3] - 0.8] if fine else ([t[3] - 2.0] if g.lod == 1 else [])})
	_corbels(g, t, t[3] - 0.75, 0.6, 32, 0.0, 0.12, 5.0)
	_drum(g, t, 0.5, t[3] + 0.3, 3.3, 13.0 + sd, [[-112.5, 1.2, 0.7, 1.0], [-67.5, 1.2, 0.7, 1.0], [0, 1.2, 0.7, 1.0]], 0.8, 8)

	# --- tour sud-est éventrée : la brèche regarde la cour et le nord
	t = T4
	var c4 := [Vector2(0.0, 13.8), Vector2(0.16, 14.4), Vector2(0.24, 11.0), Vector2(0.33, 5.5), Vector2(0.42, 2.8), Vector2(0.52, 2.2), Vector2(0.6, 5.0), Vector2(0.66, 9.5), Vector2(0.78, 13.0), Vector2(1.0, 13.8)]
	_tower(g, t, 4.0 + sd, [[60, 8.5, 0.9, 1.7], [20, 4.5, 0.45, 1.6], [100, 4.2, 0.45, 1.6], [5, 9.0, 0.8, 1.4]],
		{thr = true, thick = 1.8, layers = 3 if fine else 1, top = _ruin_top(c4, TAU * t[2], 1.6, 4.0 + sd), y1 = 16.0})

	# --- tour sud-ouest arasée
	t = T5
	var c5 := [Vector2(0.0, 9.6), Vector2(0.2, 8.2), Vector2(0.45, 10.4), Vector2(0.62, 9.0), Vector2(0.75, 6.0), Vector2(0.88, 7.5), Vector2(1.0, 9.6)]
	_tower(g, t, 5.0 + sd, [[170, 5.0, 0.45, 1.6], [120, 5.6, 0.8, 1.4], [-150, 2.4, 0.4, 1.4]],
		{thr = true, thick = 1.8, layers = 3 if fine else 1, top = _ruin_top(c5, TAU * t[2], 1.1, 5.0 + sd), y1 = 11.5})

	_build_curtains(g, sd)
	_build_logis(g, sd)
	if lod < 2:
		_dressing(g, sd)
	return g.mesh()


## haut de mur ruiné : courbe + cassures, arrondi à la hauteur d'une assise
static func _ruin_top(pts: Array, length: float, amp: float, id: float) -> Callable:
	return func(s: float, layer: int) -> float:
		var y := _curve(pts, s / length)
		y += (_vn(s * 0.45, id) - 0.5) * amp * 1.3 + (_vn(s * 1.7, id + 3.0) - 0.5) * amp * 0.8
		if layer > 0:
			y += (_vn(s * 0.9, id + layer * 7.0) - 0.42) * amp * 0.8
		return _round(y, 0.18)


## étage de couronnement en retrait, creux et à ciel ouvert
static func _drum(g: Geo, t: Array, inset: float, y: float, h: float, id: float, ops: Array, wear: float, facets: int) -> void:
	var r: float = t[2] - inset
	var top := y + h
	var len := TAU * r
	var cb := func(s: float, layer: int) -> float:
		var v := top - wear * (0.25 + 0.9 * _vn(s * 0.35, id)) - 0.16 * _vn(s * 2.1, id + 2.0)
		# parapet : le haut du mur intérieur est un peu plus bas
		v -= 0.18 * layer * _vn(s * 0.8, id + 5.0)
		# raccord du début et de la fin du cercle
		var e := minf(s, len - s)
		v = lerpf(top - wear * 0.6, v, smoothstep(0.0, 1.5, e))
		return _round(v, 0.12)
	var w := {c = Vector2(t[0], t[1]), r = r, a0 = PI * 0.5, bat = 0.0, len = len, closed = true, id = id,
		step = [0.7, 2.6, 5.2][g.lod], thick = 0.85, layers = 2 if g.lod == 0 else 1, kind = K_ASHLAR, y0 = y, y1 = top + 0.3, top = cb, ocre = 0.15, inner = g.lod < 2}
	if facets > 0:
		w.facets = facets
		w.a0 = 0.0
	var list := []
	if g.lod < 2:
		for o in ops:
			list.append({s = _deg(w, o[0]), y = y + o[1], w = o[2], h = o[3], through = true})
	w.open = list
	_wall(g, w)
	# plancher de l'étage
	var ns := [28, 10, 6][g.lod] as int
	_annulus(g, w.c, 0.0, r, y + 0.35, ns, 0.6, K_RUBBLE)


static func _build_curtains(g: Geo, sd: float) -> void:
	var cur := _curtains()
	var tops := [
		# courtine nord : arrachement haut contre la grande tour, brèche, moignon haut contre la tour nord-est
		[Vector2(0.0, 12.4), Vector2(0.04, 11.2), Vector2(0.08, 8.6), Vector2(0.13, 7.4), Vector2(0.22, 6.2), Vector2(0.34, 5.2), Vector2(0.52, 4.9), Vector2(0.64, 5.6), Vector2(0.72, 6.9), Vector2(0.78, 9.4), Vector2(0.82, 11.0), Vector2(0.94, 11.6), Vector2(1.0, 11.4)],
		[Vector2(0.0, 9.8), Vector2(0.3, 8.8), Vector2(0.6, 9.2), Vector2(1.0, 10.0)],
		[Vector2(0.0, 9.6), Vector2(0.25, 7.2), Vector2(0.5, 4.4), Vector2(0.75, 3.6), Vector2(1.0, 6.4)],
		[Vector2(0.0, 7.2), Vector2(0.2, 7.8), Vector2(0.4, 9.2), Vector2(0.62, 9.4), Vector2(0.8, 7.4), Vector2(1.0, 8.4)],
		[Vector2(0.0, 8.0), Vector2(0.3, 7.0), Vector2(0.6, 8.6), Vector2(0.85, 9.2), Vector2(1.0, 11.5)],
	]
	var opens := [
		[[0.09, 5.0, 0.4, 0.9], [0.2, 3.0, 0.32, 0.8], [0.8, 7.6, 0.35, 0.4], [0.9, 3.0, 0.5, 0.6]],
		[[0.35, 4.6, 0.35, 1.5], [0.7, 4.6, 0.35, 1.5]],
		[[0.2, 3.4, 0.35, 1.4]],
		[[0.5, -0.05, 2.8, 3.9, true], [0.3, 4.0, 0.4, 1.5], [0.68, 4.6, 0.9, 1.6]],
		[[0.3, 3.2, 0.35, 1.5], [0.55, 5.0, 0.8, 1.5], [0.75, 3.2, 0.35, 1.5]],
	]
	for i in 5:
		var c: Dictionary = cur[i]
		var L: float = (c.b - c.a).length()
		var w := {a = c.a, dir = c.dir, n = c.n, bat = 0.45, len = L, id = 20.0 + i + sd, step = [0.6, 2.4, 6.0][g.lod],
			thick = 2.1, layers = [3, 1, 1][g.lod], kind = K_MOELLON, y1 = 14.0, inner = true,
			rows = [2.0, 5.5] if g.lod == 0 else [], top = _ruin_top(tops[i], L, [1.0, 0.7, 1.3, 0.7, 1.0][i], 20.0 + i + sd)}
		var list := []
		for o in opens[i]:
			if g.lod == 2 and o[2] < 2.0:
				continue
			list.append({s = o[0] * L, y = o[1], w = o[2], h = o[3], arch = o.size() > 4, through = o[2] > 0.7})
		w.open = list
		# décalage : l'axe des tours passe au milieu du mur
		w.a = c.a + c.n * 1.05
		_wall(g, w)
	# ponceau de pierre devant la porte sud
	var s: Dictionary = cur[3]
	var pm: Vector2 = s.a.lerp(s.b, 0.5) + s.n * 1.1
	var o3 := Vector3(s.n.x, 0, s.n.y)
	var tx := Vector3(-o3.z, 0, o3.x)
	var col := Color(0.9, 0.4, 0.1, K_MOELLON)
	for k in 3:
		_slab(g, Vector3(pm.x, -0.14, pm.y) + o3 * (0.9 + k * 1.75), o3, 1.75, 0.13, 0.87, Color(0.95, 0.2 + 0.2 * k, 0.1, K_BLOCK))
		_slab(g, Vector3(pm.x, -3.2, pm.y) + o3 * (1.7 + k * 1.75), o3, 1.5, 2.9, 0.35, col)
	if g.lod == 0:
		for sg in [-1.0, 1.0]:
			for k in 5:
				_slab(g, Vector3(pm.x, 0.28, pm.y) + o3 * (0.55 + k * 1.05) + tx * 1.62 * sg, o3, 0.15, 0.3 + 0.08 * _h(k, sg), 0.5, Color(1, _h(k, sg + 3.0), 0.1, K_BLOCK))


static func _build_logis(g: Geo, sd: float) -> void:
	# tour du logis : fendue vers le nord, étage à baie en arc, deux cheminées
	var t := TL
	var L := TAU * float(t[2])
	# s/L : 0 = sud, 0,5 = nord
	var pts := [Vector2(0.0, 15.2), Vector2(0.18, 15.0), Vector2(0.3, 14.2), Vector2(0.40, 13.2), Vector2(0.455, 11.8), Vector2(0.475, 3.6), Vector2(0.53, 3.0), Vector2(0.55, 10.8), Vector2(0.62, 13.6), Vector2(0.8, 15.0), Vector2(1.0, 15.2)]
	_tower(g, t, 6.0 + sd, [[-125, 9.0, 0.8, 1.4], [-60, 9.8, 0.75, 1.5], [-55, 5.2, 0.5, 1.2], [-140, 4.4, 0.45, 1.3], [180, 10.0, 0.8, 1.6], [0, 7.0, 0.8, 1.5]],
		{thr = true, bat = 0.25, thick = 1.0, layers = 3 if g.lod == 0 else 1, step = [0.5, 2.2, 4.4][g.lod], top = _ruin_top(pts, L, 0.7, 6.0 + sd), y1 = 16.5})
	# étage haut : tambour plus étroit, baie en plein cintre
	var r := 3.0
	var w := {c = Vector2(t[0] - 0.2, t[1] + 0.3), r = r, a0 = PI * 0.5, bat = 0.0, len = TAU * r, closed = true, id = 16.0 + sd, step = [0.5, 2.2, 4.4][g.lod],
		thick = 0.7, layers = 2 if g.lod == 0 else 1, kind = K_ASHLAR, y0 = 0.0, y1 = 19.4, ocre = 0.1, inner = true}
	w.top = _ruin_top([Vector2(0, 18.4), Vector2(0.35, 18.7), Vector2(0.6, 18.2), Vector2(0.7, 16.2), Vector2(0.8, 17.4), Vector2(1, 18.4)], TAU * r, 0.35, 16.0 + sd)
	w.open = [{s = _deg(w, -62.0), y = 15.2, w = 1.1, h = 2.2, arch = true, through = true}, {s = _deg(w, -150.0), y = 15.4, w = 0.7, h = 1.3, through = true}, {s = _deg(w, 100.0), y = 15.2, w = 1.0, h = 1.9, through = true}] if g.lod < 2 else []
	_wall(g, w)
	_annulus(g, w.c, 0.0, r, 13.9, 16 if g.lod == 0 else 8, 0.7, K_RUBBLE)
	# cheminées rondes à couronne
	for e in [[-1.1, 0.4, 22.6, 0.52], [0.75, 0.9, 23.7, 0.46]]:
		var c := Vector2(w.c.x + e[0], w.c.y + e[1])
		var ns := [14, 6, 4][g.lod] as int
		var rr: float = e[3]
		var bands := [[rr, 14.0, e[2] - 0.75], [rr + 0.13, e[2] - 0.75, e[2] - 0.5], [rr, e[2] - 0.5, e[2]]] if g.lod < 2 else [[rr, 14.0, e[2]]]
		for b in bands:
			_wall(g, {c = c, r = b[0], a0 = 0.0, bat = 0.0, len = TAU * b[0], closed = true, id = 40.0 + e[2], step = TAU * b[0] / ns, thick = 0.2, kind = K_MOELLON if b[0] == rr else K_BLOCK, y0 = b[1], y1 = b[2], ocre = 0.35})
		if g.lod == 0:   # dessous de la couronne
			for k in ns:
				var d0 := Vector3(cos(TAU * k / ns), 0, sin(TAU * k / ns))
				var d1 := Vector3(cos(TAU * (k + 1) / ns), 0, sin(TAU * (k + 1) / ns))
				var o := Vector3(c.x, e[2] - 0.75, c.y)
				g.flat(o + d0 * (rr - 0.02), o + d1 * (rr - 0.02), o + d1 * (rr + 0.13), o + d0 * (rr + 0.13), Vector3.DOWN, Color(0.5, 0.5, 0.3, K_BLOCK))
		var cv := Color(0, 0, 0, K_VOID)
		_annulus_col(g, c, rr - 0.2, e[2] - 0.05, ns, cv)
	# façade du logis vers l'ouest : trois niveaux de croisées, pignon à demi tombé
	var a := Vector2(t[0], t[1]) + Vector2(-3.0, 0.6)
	var b2 := Vector2(-15.6, 13.6)
	var d := (b2 - a).normalized()
	var L2 := (b2 - a).length()
	var n := Vector2(d.y, -d.x)
	if n.y > 0.0:
		n = -n
	var ww := {a = a, dir = d, n = n, bat = 0.0, len = L2, id = 30.0 + sd, step = [0.5, 2.0, 4.0][g.lod], thick = 1.0, layers = 2 if g.lod == 0 else 1, kind = K_MOELLON, y1 = 14.0, inner = true,
		top = _ruin_top([Vector2(0, 13.0), Vector2(0.2, 11.8), Vector2(0.45, 11.4), Vector2(0.6, 9.4), Vector2(0.8, 8.8), Vector2(1, 6.0)], L2, 0.9, 30.0 + sd)}
	ww.open = [
		{s = L2 * 0.27, y = 1.2, w = 1.4, h = 2.0, through = true, cross = true}, {s = L2 * 0.27, y = 5.0, w = 1.5, h = 2.3, through = true, cross = true}, {s = L2 * 0.27, y = 8.7, w = 1.2, h = 1.6, through = true},
		{s = L2 * 0.62, y = 0.0, w = 1.3, h = 2.5, through = true, arch = true}, {s = L2 * 0.62, y = 5.0, w = 1.5, h = 2.3, through = true, cross = true}] if g.lod < 2 else []
	_wall(g, ww)


static func _annulus_col(g: Geo, c: Vector2, r: float, y: float, ns: int, col: Color) -> void:
	for k in ns:
		var a0 := TAU * k / ns
		var a1 := TAU * (k + 1) / ns
		g.tri(Vector3(c.x, y, c.y), Vector3(c.x + cos(a0) * r, y, c.y + sin(a0) * r), Vector3(c.x + cos(a1) * r, y, c.y + sin(a1) * r), Vector3.UP, Vector3.UP, Vector3.UP, Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, col, col, col)


## éboulis, lierre, touffes d'herbe sur les crêtes
static func _dressing(g: Geo, sd: float) -> void:
	var cur := _curtains()
	var fine := g.lod == 0
	# éboulis au pied des brèches
	var piles := [[Vector2(-6, -13.5), 6.0, 60], [Vector2(-5, -20.5), 5.0, 26], [Vector2(13, 13), 4.0, 46], [Vector2(19.5, 6.5), 4.0, 34], [Vector2(-3.5, 6.0), 2.4, 26], [Vector2(-14, 11.5), 3.0, 20]]
	for pi in piles.size():
		var p: Array = piles[pi]
		for k in (p[2] if fine else p[2] / 6):
			var q := float(k) + pi * 100.0 + sd
			var rr: float = p[1] * sqrt(_h(q, 1.0))
			var an := _h(q, 2.0) * TAU
			var up: float = maxf(0.0, 1.0 - rr / p[1]) * 1.3 * _h(q, 6.0)
			var k2 := 0.26 + 0.55 * pow(_h(q, 3.0), 2.0)
			if not fine:
				k2 = 1.1
			_rock(g, Vector3(p[0].x + cos(an) * rr, up + k2 * 0.05, p[0].y + sin(an) * rr), Vector3(k2 * 1.4, k2 * 0.8, k2), q)
	# lierre : [courtine ou tour, s, largeur, hauteur, feuilles]
	var t2 := {c = Vector2(T2[0], T2[1]), r = T2[2], a0 = PI * 0.5, bat = 0.55}
	var t5 := {c = Vector2(T5[0], T5[1]), r = T5[2], a0 = PI * 0.5, bat = 0.55}
	var t4 := {c = Vector2(T4[0], T4[1]), r = T4[2], a0 = PI * 0.5, bat = 0.55}
	var c0 := {a = cur[0].a + cur[0].n * 1.05, dir = cur[0].dir, n = cur[0].n, bat = 0.45}
	var c1 := {a = cur[1].a + cur[1].n * 1.05, dir = cur[1].dir, n = cur[1].n, bat = 0.45}
	for e in [[c0, 13.5, 2.6, 4.2, 540], [t2, _deg(t2, -128.0), 1.7, 7.5, 480], [c1, 6.0, 2.4, 7.0, 400], [t5, _deg(t5, -165.0), 2.0, 6.5, 340], [t4, _deg(t4, 30.0), 2.2, 9.0, 360]]:
		_ivy(g, e[0], e[1], e[2], e[3], e[4] if fine else e[4] / 9, sd)


## touffe d'herbe et de valériane sur une crête
static func _tuft(g: Geo, c: Vector3, q: float) -> void:
	var big := 0.55 + 0.7 * _h(q, 1.0)
	for k in 5:
		var an := TAU * (k + _h(q, 2.0 + k)) / 5.0
		var d := Vector3(cos(an), 0.0, sin(an))
		var t := Vector3(-d.z, 0.0, d.x) * 0.035 * big
		var b := c + d * 0.07 * big - Vector3.UP * 0.04
		var tip := c + d * (0.12 + 0.2 * _h(q, 9.0 + k)) * big + Vector3.UP * (0.22 + 0.25 * _h(q, 20.0 + k)) * big
		var c0 := Color(0.45, 0.35, 0.0, K_PLANT)
		var c1 := Color(1.0, 0.55 + 0.45 * _h(q, 5.0), 0.0, K_PLANT)
		var nn := (Vector3.UP + d * 0.5).normalized()
		for sg in [1.0, -1.0]:   # deux faces
			g.v.append_array([b - t * sg, tip, b + t * sg])
			g.n.append_array([nn, nn, nn])
			g.u.append_array([Vector2.ZERO, Vector2.ONE, Vector2.RIGHT])
			g.c.append_array([c0, c1, c0])


static func _ivy(g: Geo, w: Dictionary, s: float, wid: float, hei: float, cnt: int, sd: float) -> void:
	var big := 1.0 if g.lod == 0 else 2.7
	for k in cnt:
		var q := k + s * 13.0 + sd
		var v := pow(_h(q, 1.0), 1.25)
		# le lierre monte en doigts
		var x := (_h(q, 2.0) - 0.5) * 2.0
		var reach := hei * (0.35 + 0.65 * _vn(x * 3.2 + 10.0, s))
		var y := v * reach - 0.2
		var ss := s + x * wid * (1.0 - 0.45 * v) + sin(y * 1.1 + s) * 0.35
		var out := _n(w, ss, ss)
		var c := _p(w, ss, -0.05 - 0.22 * _h(q, 3.0) * (1.0 - v * 0.6), y)
		var tg := Vector3(-out.z, 0, out.x)
		var nn := (out + tg * (_h(q, 4.0) - 0.5) * 1.3 + Vector3.UP * (_h(q, 5.0) * 0.9 - 0.1)).normalized()
		var a := nn.cross(Vector3.UP).normalized()
		var dn := nn.cross(a).normalized()
		if dn.y > 0.0:
			dn = -dn
		var ro := (_h(q, 6.0) - 0.5) * 1.6
		var ax := a * cos(ro) + dn * sin(ro)
		var ay := dn * cos(ro) - a * sin(ro)
		var z := (0.11 + 0.10 * _h(q, 7.0)) * big
		var col := Color(0.35 + 0.65 * _h(q, 3.0), pow(_h(q, 8.0), 2.0), 0.0, K_PLANT)
		g.quad([c - ay * z * 0.7, c + ax * z, c + ay * z * 1.25, c - ax * z], [nn, nn, nn, nn], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], [col, col, col, col])
