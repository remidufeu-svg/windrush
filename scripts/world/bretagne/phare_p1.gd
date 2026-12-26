extends RefCounted
## Phare P1 : tourelle à damier en pleine eau (d'après la photo de remi, map_bretagne_refs/phares/phare_1.png).
## Origine = axe de la tour au niveau moyen de la mer (y 0). Mètres. Porte et échelle au sud (+Z), à l'abri.
## Usage : var n := PhareP1.build(); n.position = Vector3(108.8, 0, -680.0); add_child(n)

const FOOTPRINT := Vector2(9.4, 9.4)
const FOUNDATION := 6.0
const LAMP_Y := 16.42            # hauteur du feu
const TOP_Y := 21.2              # pointe du paratonnerre
const LOD1_AT := 250.0
const LOD2_AT := 900.0
const TURN_S := 12.0             # un tour d'optique ; deux faisceaux = un éclat toutes les 6 s

const DIR := "res://assets/bretagne/phare_p1/"
const Feu := preload("res://scripts/world/bretagne/phare_p1_feu.gd")

const HS := 0.41421356           # demi-côté / apothème d'un octogone
# matières (COLOR.a x 10)
const DAMIER := 0
const ENDUIT := 1
const BETON := 2
const FER_PEINT := 3
const CUIVRE := 4
const BOIS := 5
const LENTILLE := 6
const INTERIEUR := 7

const WHITE := Color(0.80, 0.80, 0.77)
const BLACK := Color(0.045, 0.043, 0.042)
const RED := Color(0.27, 0.028, 0.032)
const GREY := Color(0.36, 0.36, 0.34)
const IRON := Color(0.035, 0.037, 0.04)
const STONE := Color(0.42, 0.38, 0.31)

# profil des murs : [y, apothème]
const Y_PAINT := 1.31            # le béton nu s'arrête ici
const Y_LEDGE := 5.28            # dessus du soubassement
const Y_NECK := 13.8
const Y_FLOOR := 14.66           # sol de la galerie
const Y_GLASS := 16.06
const Y_EAVE := 17.66
const R_LAN := 1.07

static var _mats := {}

# ---------------------------------------------------------------- maillage
class Acc:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var col := Color.WHITE
	var xf := Transform3D.IDENTITY

	func mat(kind: int, tint: Color) -> void:
		col = Color(tint.r, tint.g, tint.b, kind / 10.0)

	func _p(p: Vector3, nn: Vector3, uv: Vector2, uv2: Vector2) -> void:
		v.append(xf * p); n.append((xf.basis * nn).normalized()); c.append(col); u.append(uv); u2.append(uv2)

	## Triangle orienté tout seul d'après ses normales.
	func tri(p: Array, nn: Array, uv: Array, uv2: Array) -> void:
		var g: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
		if g.length_squared() < 1e-12:
			return
		var o := [0, 1, 2] if g.dot(nn[0] + nn[1] + nn[2]) < 0.0 else [0, 2, 1]
		for i in o:
			_p(p[i], nn[i], uv[i], uv2[i])

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, na: Vector3, nb: Vector3, nd: Vector3, ne: Vector3,
			ua := Vector2.ZERO, ub := Vector2.ZERO, ud := Vector2.ZERO, ue := Vector2.ZERO,
			wa := Vector2.ZERO, wb := Vector2.ZERO, wd := Vector2.ZERO, we := Vector2.ZERO) -> void:
		tri([a, b, d], [na, nb, nd], [ua, ub, ud], [wa, wb, wd])
		tri([a, d, e], [na, nd, ne], [ua, ud, ue], [wa, wd, we])

	func flat(a: Vector3, b: Vector3, d: Vector3, e: Vector3, nn: Vector3) -> void:
		var tx := (b - a).normalized()
		var ty := nn.cross(tx)
		var f := func(p: Vector3) -> Vector2: return Vector2(p.dot(tx), p.dot(ty))
		quad(a, b, d, e, nn, nn, nn, nn, f.call(a), f.call(b), f.call(d), f.call(e))

	## Boîte centrée, axes x y z, chanfrein ch (0 = arêtes vives).
	func box(ce: Vector3, x: Vector3, y: Vector3, z: Vector3, s: Vector3, ch := 0.0) -> void:
		var ax := [x, y, z]
		var h := s * 0.5
		for i in 3:
			for sg in [-1.0, 1.0]:
				var j := (i + 1) % 3
				var k := (i + 2) % 3
				var nn: Vector3 = ax[i] * sg
				var q := []
				for w in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
					q.append(ce + nn * h[i] + ax[j] * float(w[0]) * (h[j] - ch) + ax[k] * float(w[1]) * (h[k] - ch))
				flat(q[0], q[1], q[2], q[3], nn)
				if ch > 0.0:
					# un chanfrein par arête (compté une fois : sens j positif et négatif du même i)
					for sj in [-1.0, 1.0]:
						var nj: Vector3 = ax[j] * sj
						var a0: Vector3 = ce + nn * h[i] + nj * (h[j] - ch)
						var b0: Vector3 = ce + nn * (h[i] - ch) + nj * h[j]
						var kk: Vector3 = ax[k] * (h[k] - ch)
						flat(a0 - kk, a0 + kk, b0 + kk, b0 - kk, (nn + nj).normalized())

	func tube(a: Vector3, b: Vector3, r: float, sides := 6, r1 := -1.0, caps := false) -> void:
		if r1 < 0.0:
			r1 = r
		var d := (b - a).normalized()
		var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var y := d.cross(x)
		var ln := a.distance_to(b)
		for i in sides:
			var t0 := TAU * i / sides
			var t1 := TAU * (i + 1) / sides
			var n0 := x * cos(t0) + y * sin(t0)
			var n1 := x * cos(t1) + y * sin(t1)
			quad(a + n0 * r, a + n1 * r, b + n1 * r1, b + n0 * r1, n0, n1, n1, n0,
				Vector2(t0 * r, 0), Vector2(t1 * r, 0), Vector2(t1 * r, ln), Vector2(t0 * r, ln))
			if caps:
				tri([a, a + n0 * r, a + n1 * r], [-d, -d, -d], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
				tri([b, b + n0 * r1, b + n1 * r1], [d, d, d], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

	func path(p: Array, r: float, sides := 6) -> void:
		for i in p.size() - 1:
			tube(p[i], p[i + 1], r, sides, -1.0, false)

	func ring(ce: Vector3, ax: Vector3, r: float, th: float, seg := 12, sides := 5) -> void:
		var x := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
		var y := ax.cross(x)
		for i in seg:
			var a := TAU * i / seg
			var b := TAU * (i + 1) / seg
			tube(ce + (x * cos(a) + y * sin(a)) * r, ce + (x * cos(b) + y * sin(b)) * r, th, sides)

	## Révolution autour de Y ; prof = [Vector2(r, y)...] ; hard = arêtes vives entre anneaux.
	func lathe(ce: Vector3, prof: Array, seg := 16, hard := false) -> void:
		var m := prof.size()
		var ns := []
		for i in m - 1:
			var d: Vector2 = (prof[i + 1] - prof[i]).normalized()
			ns.append(Vector2(d.y, -d.x))
		for i in m - 1:
			var na: Vector2 = ns[i] if hard or i == 0 else (ns[i - 1] + ns[i]).normalized()
			var nb: Vector2 = ns[i] if hard or i == m - 2 else (ns[i] + ns[i + 1]).normalized()
			for k in seg:
				var a := TAU * k / seg
				var b := TAU * (k + 1) / seg
				var da := Vector3(sin(a), 0, cos(a))
				var db := Vector3(sin(b), 0, cos(b))
				var p: Vector2 = prof[i]
				var q: Vector2 = prof[i + 1]
				var up := Vector3.UP
				quad(ce + da * p.x + up * p.y, ce + db * p.x + up * p.y, ce + db * q.x + up * q.y, ce + da * q.x + up * q.y,
					da * na.x + up * na.y, db * na.x + up * na.y, db * nb.x + up * nb.y, da * nb.x + up * nb.y,
					Vector2(a * p.x, p.y), Vector2(b * p.x, p.y), Vector2(b * q.x, q.y), Vector2(a * q.x, q.y))

	func commit(m: Material) -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = u
		arr[Mesh.ARRAY_TEX_UV2] = u2
		var src := ArrayMesh.new()
		src.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var st := SurfaceTool.new()
		st.create_from(src, 0)
		st.index()
		st.set_material(m)
		return st.commit()

static func _fn(k: int) -> Vector3:      # normale de la face k (0 = nord, -Z)
	var a := k * PI / 4.0
	return Vector3(sin(a), 0, -cos(a))

static func _ft(k: int) -> Vector3:      # tangente horizontale de la face k
	var a := k * PI / 4.0
	return Vector3(cos(a), 0, sin(a))

static func _cn(k: int) -> Vector3:      # direction du coin entre k et k + 1
	var a := (k + 0.5) * PI / 4.0
	return Vector3(sin(a), 0, -cos(a))

static func _lerp_prof(prof: Array, y: float) -> float:
	for i in prof.size() - 1:
		if y <= prof[i + 1][0]:
			return lerpf(prof[i][1], prof[i + 1][1], clampf(inverse_lerp(prof[i][0], prof[i + 1][0], y), 0.0, 1.0))
	return prof[-1][1]

## Mur octogonal à fruit : faces, arêtes ébréchées, ouvertures. rows = [y -> rang du damier].
## holes = [[face, f0, f1, y0, y1, profondeur]] (f = -1..1 en travers de la face).
static func _wall(m: Acc, prof: Array, step: float, seg: int, cham: float, amp: float, rows: Vector2, holes: Array, nz: FastNoiseLite) -> void:
	var y0: float = prof[0][0]
	var y1: float = prof[-1][0]
	var ys := [y0, y1]
	var cnt := maxi(1, roundi((y1 - y0) / step))
	for i in range(1, cnt):
		ys.append(lerpf(y0, y1, float(i) / cnt))
	for h in holes:
		ys.append(h[3]); ys.append(h[4])
	ys.sort()
	for k in 8:
		var nn := _fn(k)
		var tt := _ft(k)
		var fs := []
		for i in range(1, seg):
			fs.append(lerpf(-1.0, 1.0, float(i) / seg))
		for h in holes:
			if h[0] == k:
				fs = fs.filter(func(f): return absf(f - h[1]) > 0.06 and absf(f - h[2]) > 0.06)
				fs.append(h[1]); fs.append(h[2])
		fs.sort()
		fs.push_front(-1.0)
		fs.push_back(1.0)
		# grille de points de la face : bords rentrés du chanfrein (irrégulier)
		var g := []
		for y in ys:
			var r := _lerp_prof(prof, y)
			var hs := r * HS
			var line := []
			for f: float in fs:
				var ff := f
				var corner := k if f > 0.0 else (k + 7) % 8
				if absf(f) == 1.0:
					ff = signf(f) * (1.0 - _cham(cham, corner, y, nz) / hs)
				var p: Vector3 = nn * r + tt * (ff * hs) + Vector3.UP * y
				var inner := absf(f) < 1.0
				for h in holes:
					if h[0] == k and f >= h[1] - 0.01 and f <= h[2] + 0.01 and y >= h[3] - 0.01 and y <= h[4] + 0.01:
						inner = false
				if inner:
					p += nn * nz.get_noise_3dv(p * 1.4) * amp
				line.append([p, Vector2(ff * hs + k * 7.3, y), Vector2(k + 0.5 + ff * 0.5, (y - rows.x) / rows.y)])
			g.append(line)
		var slope: float = (prof[-1][1] - prof[0][1]) / (y1 - y0)
		var nf := (nn - Vector3.UP * slope).normalized()
		for j in ys.size() - 1:
			if ys[j + 1] - ys[j] < 0.001:
				continue
			for i in fs.size() - 1:
				var cy: float = (ys[j] + ys[j + 1]) * 0.5
				var cf: float = (fs[i] + fs[i + 1]) * 0.5
				var skip := false
				for h in holes:
					if h[0] == k and cf > h[1] and cf < h[2] and cy > h[3] and cy < h[4]:
						skip = true
				if skip:
					continue
				var a = g[j][i]; var b = g[j][i + 1]; var d = g[j + 1][i + 1]; var e = g[j + 1][i]
				m.quad(a[0], b[0], d[0], e[0], nf, nf, nf, nf, a[1], b[1], d[1], e[1], a[2], b[2], d[2], e[2])
			# chanfrein vers la face suivante
			var n2 := (_fn(k + 1) - Vector3.UP * slope).normalized()
			var t2 := _ft(k + 1)
			var q := []
			for jj in [j, j + 1]:
				var r2 := _lerp_prof(prof, ys[jj])
				q.append(_fn(k + 1) * r2 - t2 * (r2 * HS - _cham(cham, k, ys[jj], nz)) + Vector3.UP * ys[jj])
			var a1 = g[j][-1]; var e1 = g[j + 1][-1]
			var na := nf.lerp(n2, 0.25).normalized()
			var nb := nf.lerp(n2, 0.75).normalized()
			m.quad(a1[0], q[0], q[1], e1[0], na, nb, nb, na, a1[1], a1[1] + Vector2(0.05, 0), e1[1] + Vector2(0.05, 0), e1[1],
				a1[2], Vector2(k + 1.0, a1[2].y), Vector2(k + 1.0, e1[2].y), e1[2])
		# tableaux et fond des ouvertures
		var keep := m.col
		for h in holes:
			if h[0] != k:
				continue
			var c := []
			for w in [[1, 3], [2, 3], [2, 4], [1, 4]]:
				var r3 := _lerp_prof(prof, h[w[1]])
				c.append(nn * r3 + tt * (h[w[0]] * r3 * HS) + Vector3.UP * h[w[1]])
			var ce: Vector3 = (c[0] + c[1] + c[2] + c[3]) / 4.0
			m.mat(ENDUIT, WHITE * 0.8)
			for i in 4:
				var p0: Vector3 = c[i]
				var p1: Vector3 = c[(i + 1) % 4]
				var inn: Vector3 = -nn * h[5]
				var nrm := (ce - (p0 + p1) * 0.5)
				nrm = (nrm - nn * nrm.dot(nn)).normalized()
				m.flat(p0, p1, p1 + inn, p0 + inn, nrm)
		m.col = keep

static func _cham(cham: float, corner: int, y: float, nz: FastNoiseLite) -> float:
	if cham <= 0.0:
		return 0.0
	var e := nz.get_noise_2d(y * 3.1, corner * 31.0)
	var chip := maxf(0.0, nz.get_noise_2d(y * 9.0 + 50.0, corner * 17.0) - 0.25) * 2.2
	return cham * (1.0 + 0.5 * e + chip)

## Couronnes octogonales empilées (corniche, dalle, auvent, toit) ; sub = divisions par face.
static func _rings(m: Acc, prof: Array, sub := 1, smooth := false) -> void:
	for i in prof.size() - 1:
		var p: Vector2 = prof[i]
		var q: Vector2 = prof[i + 1]
		var d := (q - p).normalized()
		var fl := Vector2(d.y, -d.x)
		var na := fl
		var nb := fl
		if smooth:
			if i > 0:
				var d0: Vector2 = (p - prof[i - 1]).normalized()
				na = (fl + Vector2(d0.y, -d0.x)).normalized()
			if i < prof.size() - 2:
				var d1: Vector2 = (prof[i + 2] - q).normalized()
				nb = (fl + Vector2(d1.y, -d1.x)).normalized()
		for k in 8:
			var nn := _fn(k)
			var tt := _ft(k)
			for s in sub:
				var f0 := lerpf(-1.0, 1.0, float(s) / sub)
				var f1 := lerpf(-1.0, 1.0, float(s + 1) / sub)
				var up := Vector3.UP
				var va := nn * na.x + up * na.y
				var vb := nn * nb.x + up * nb.y
				m.quad(nn * p.x + tt * f0 * p.x * HS + up * p.y, nn * p.x + tt * f1 * p.x * HS + up * p.y,
					nn * q.x + tt * f1 * q.x * HS + up * q.y, nn * q.x + tt * f0 * q.x * HS + up * q.y,
					va, va, vb, vb,
					Vector2(f0 * p.x * HS + k * 7.3, p.y - p.x), Vector2(f1 * p.x * HS + k * 7.3, p.y - p.x),
					Vector2(f1 * q.x * HS + k * 7.3, q.y - q.x), Vector2(f0 * q.x * HS + k * 7.3, q.y - q.x),
					Vector2(k + 0.5 + f0 * 0.5, 0), Vector2(k + 0.5 + f1 * 0.5, 0), Vector2(k + 0.5 + f1 * 0.5, 1), Vector2(k + 0.5 + f0 * 0.5, 1))

# ---------------------------------------------------------------- parties
static func _body(m: Acc, lod: int, nz: FastNoiseLite) -> void:
	var seg: int = [6, 1, 1][lod]
	var ch: float = [0.035, 0.0, 0.0][lod]
	var am: float = [0.016, 0.0, 0.0][lod]
	var st: float = [0.22, 4.0, 20.0][lod]
	# semelle immergée, visible dans les creux de houle
	m.mat(BETON, STONE * 0.8)
	_rings(m, [Vector2(4.6, -FOUNDATION), Vector2(4.5, -1.75), Vector2(4.38, -1.6), Vector2(3.42, -1.45)], 4 if lod == 0 else 1)
	m.mat(DAMIER, WHITE)
	# soubassement : 2 rangs de damier au-dessus du béton nu
	_wall(m, [[-1.5, 3.4], [Y_LEDGE - 0.05, 3.08]], st, seg, ch * 1.3, am, Vector2(Y_PAINT, (Y_LEDGE - Y_PAINT) / 2.0), [], nz)
	m.mat(BETON, STONE)
	_rings(m, [Vector2(3.08, Y_LEDGE - 0.05), Vector2(3.04, Y_LEDGE), Vector2(2.2, Y_LEDGE + 0.05)], 3 if lod == 0 else 1)
	# fût : 6 rangs
	var holes := []
	if lod == 0:
		holes = [[4, -0.42, 0.42, Y_LEDGE + 0.12, Y_LEDGE + 2.12, 0.28]]
		for w in [[0, 7.6], [4, 9.7], [2, 11.2], [6, 11.2], [0, 12.2]]:
			holes.append([w[0], -0.2, 0.2, w[1], w[1] + 0.72, 0.24])
	m.mat(DAMIER, WHITE)
	var rh := (Y_NECK - Y_LEDGE) / 6.0
	_wall(m, [[Y_LEDGE, 2.22], [Y_NECK, 1.83]], st, seg, ch, am, Vector2(Y_LEDGE - rh * 2.0, rh), holes, nz)
	if lod == 0:
		for h in holes:
			_opening(m, h)
	# corniche moulurée, dalle noire de la galerie
	m.mat(ENDUIT, WHITE)
	if lod == 2:
		_rings(m, [Vector2(1.83, Y_NECK), Vector2(2.18, 14.2), Vector2(2.18, 14.36)])
		m.mat(ENDUIT, BLACK)
		_rings(m, [Vector2(2.18, 14.36), Vector2(2.46, 14.38), Vector2(2.46, Y_FLOOR), Vector2(1.0, Y_FLOOR)])
	else:
		_rings(m, [Vector2(1.83, Y_NECK), Vector2(1.90, Y_NECK + 0.015), Vector2(1.90, 13.90), Vector2(1.925, 13.93), Vector2(1.96, 14.0), Vector2(2.03, 14.08),
			Vector2(2.13, 14.14), Vector2(2.17, 14.16), Vector2(2.17, 14.36)], 3 if lod == 0 else 1)
		m.mat(ENDUIT, BLACK)
		_rings(m, [Vector2(2.17, 14.36), Vector2(2.36, 14.37), Vector2(2.36, 14.40), Vector2(2.39, 14.40), Vector2(2.39, 14.36), Vector2(2.45, 14.38),
			Vector2(2.47, 14.41), Vector2(2.47, 14.62), Vector2(2.44, Y_FLOOR)], 4 if lod == 0 else 1)
		m.mat(BETON, STONE * 0.85)
		_rings(m, [Vector2(2.44, Y_FLOOR), Vector2(1.0, Y_FLOOR + 0.03)], 3 if lod == 0 else 1)

static func _opening(m: Acc, h: Array) -> void:
	var nn := _fn(h[0])
	var tt := _ft(h[0])
	var up := Vector3.UP
	var yc: float = (h[3] + h[4]) * 0.5
	var r := lerpf(2.22, 1.83, (yc - Y_LEDGE) / (Y_NECK - Y_LEDGE))
	var w: float = h[2] * r * HS * 2.0
	var ht: float = h[4] - h[3]
	var ce: Vector3 = nn * (r - h[5]) + up * yc
	if ht > 1.5:
		# porte de fer : tôle, cadre, paumelles, barres, poignée, hublot, seuil et linteau
		m.mat(FER_PEINT, RED)
		m.box(ce + nn * 0.02, tt, up, nn, Vector3(w, ht, 0.05))
		for sx in [-1.0, 1.0]:
			m.box(ce + tt * sx * (w * 0.5 - 0.05) + nn * 0.05, tt, up, nn, Vector3(0.1, ht, 0.08), 0.01)
		for y in [-ht * 0.5 + 0.05, -0.18, ht * 0.5 - 0.05]:
			m.box(ce + up * y + nn * 0.05, tt, up, nn, Vector3(w - 0.16, 0.1, 0.07), 0.01)
		m.mat(FER_PEINT, IRON)
		for y in [-0.68, 0.0, 0.68]:
			m.tube(ce + tt * (-w * 0.5 + 0.09) + nn * 0.11 + up * (y - 0.08), ce + tt * (-w * 0.5 + 0.09) + nn * 0.11 + up * (y + 0.08), 0.022, 8, -1.0, true)
			m.box(ce + tt * (-w * 0.5 + 0.24) + nn * 0.095 + up * y, tt, up, nn, Vector3(0.3, 0.05, 0.015), 0.004)
		m.tube(ce + tt * (w * 0.5 - 0.12) + nn * 0.13 + up * -0.12, ce + tt * (w * 0.5 - 0.12) + nn * 0.13 + up * 0.1, 0.013, 6, -1.0, true)
		m.ring(ce + up * 0.42 + nn * 0.05, nn, 0.13, 0.022, 14, 6)
		m.mat(INTERIEUR, Color(0.02, 0.025, 0.03))
		m.box(ce + up * 0.42 + nn * 0.046, tt, up, nn, Vector3(0.17, 0.17, 0.01))
		m.mat(BETON, STONE)
		m.box(nn * (r + 0.02) + up * (h[3] - 0.05), tt, up, nn, Vector3(w + 0.3, 0.12, 0.3), 0.015)
		m.box(nn * (r - 0.0) + up * (h[4] + 0.1), tt, up, nn, Vector3(w + 0.36, 0.2, 0.18), 0.02)
	else:
		# meurtrière vitrée : châssis rouge, traverse, vitre sombre, appui de pierre
		m.mat(INTERIEUR, Color(0.02, 0.026, 0.032))
		m.flat(ce - tt * w * 0.5 - up * ht * 0.5, ce + tt * w * 0.5 - up * ht * 0.5, ce + tt * w * 0.5 + up * ht * 0.5, ce - tt * w * 0.5 + up * ht * 0.5, nn)
		m.mat(FER_PEINT, WHITE * 0.9)
		for sx in [-1.0, 1.0]:
			m.box(ce + tt * sx * (w * 0.5 - 0.022) + nn * 0.02, tt, up, nn, Vector3(0.045, ht, 0.05))
			m.box(ce + up * sx * (ht * 0.5 - 0.022) + nn * 0.02, tt, up, nn, Vector3(w - 0.09, 0.045, 0.05))
		m.box(ce + up * 0.06 + nn * 0.018, tt, up, nn, Vector3(w - 0.09, 0.026, 0.035))
		m.mat(BETON, STONE)
		m.box(nn * (r + 0.02) + up * (h[3] - 0.045), tt, up, nn, Vector3(w + 0.16, 0.09, 0.2), 0.012)

static func _gallery(m: Acc, lod: int, rng: RandomNumberGenerator) -> void:
	var up := Vector3.UP
	var ra := 2.26
	var rc := ra / cos(PI / 8.0)
	var sd: int = [8, 4, 3][lod]
	m.mat(FER_PEINT, IRON)
	for k in 8:
		var c0 := _cn((k + 7) % 8) * rc + up * Y_FLOOR
		var c1 := _cn(k) * rc + up * Y_FLOOR
		var mid := (c0 + c1) * 0.5
		var posts := [c1, mid]
		for p: Vector3 in posts:
			var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.008
			m.tube(p, p + up * 1.14 + lean, 0.024, sd)
			if lod == 0:
				var o := Vector3(p.x, 0, p.z).normalized()
				var s := up.cross(o)
				m.lathe(p + up * 1.14 + lean, [Vector2(0.012, 0.0), Vector2(0.036, 0.018), Vector2(0.042, 0.042), Vector2(0.03, 0.068), Vector2(0.001, 0.08)], 8)
				m.box(p + up * 0.012, o, up, s, Vector3(0.16, 0.024, 0.16), 0.004)
				for bx in [-1, 1]:
					for bz in [-1, 1]:
						m.tube(p + (o * bx + s * bz) * 0.055 + up * 0.02, p + (o * bx + s * bz) * 0.055 + up * 0.045, 0.012, 6, -1.0, true)
				for y in [0.62, 1.1]:
					m.lathe(p + up * (y - 0.03), [Vector2(0.024, 0.0), Vector2(0.036, 0.008), Vector2(0.036, 0.052), Vector2(0.024, 0.06)], 8)
				# jambe de force vers l'intérieur
				m.path([p + up * 0.5, p + up * 0.3 - o * 0.06, p + up * 0.03 - o * 0.2], 0.013, 6)
		for y in [0.62, 1.1]:
			var r: float = 0.02 if y < 1.0 else 0.025
			var sag: Vector3 = up * (y - (0.012 if lod == 0 else 0.0))
			m.path([c0 + up * y, (c0 + mid) * 0.5 + sag, mid + up * y, (c1 + mid) * 0.5 + sag, c1 + up * y] if lod == 0 else [c0 + up * y, c1 + up * y], r, sd)
		if lod == 0:
			# plinthe garde-pied
			var nn := _fn(k)
			m.box(mid + up * 0.09 , _ft(k), up, nn, Vector3(ra * HS * 2.0 - 0.06, 0.1, 0.008))

static func _lantern(m: Acc, lod: int) -> void:
	var up := Vector3.UP
	var rc := R_LAN / cos(PI / 8.0)
	var side := R_LAN * HS * 2.0
	# noyau : allège pleine
	m.mat(FER_PEINT, GREY)
	_rings(m, [Vector2(R_LAN - 0.03, Y_FLOOR), Vector2(R_LAN - 0.03, Y_GLASS)])
	m.mat(INTERIEUR, WHITE * 0.55)
	_rings(m, [Vector2(R_LAN - 0.05, Y_GLASS - 0.02), Vector2(0.01, Y_GLASS - 0.03)])      # plancher intérieur
	_rings(m, [Vector2(0.01, Y_EAVE + 0.16), Vector2(R_LAN, Y_EAVE - 0.02)])                # plafond
	m.mat(FER_PEINT, RED)
	if lod == 2:
		for k in 8:
			m.box(_cn(k) * rc * 0.985 + up * (Y_FLOOR + Y_EAVE) * 0.5, _cn(k), up, up.cross(_cn(k)), Vector3(0.09, Y_EAVE - Y_FLOOR, 0.12))
	else:
		for k in 8:
			var cn := _cn(k)
			var s := up.cross(cn)
			var ch := 0.012 if lod == 0 else 0.0
			m.box(cn * (rc - 0.03) + up * (Y_FLOOR + Y_EAVE) * 0.5, cn, up, s, Vector3(0.1, Y_EAVE - Y_FLOOR, 0.085), ch)
			var nn := _fn(k)
			var tt := _ft(k)
			for b in [[Y_FLOOR + 0.07, 0.14], [Y_GLASS - 0.01, 0.11], [Y_GLASS + 0.79, 0.055], [Y_EAVE - 0.06, 0.12]]:
				m.box(nn * (R_LAN - 0.01) + up * b[0], tt, up, nn, Vector3(side - 0.07, b[1], 0.07), ch)
			if lod > 0:
				continue
			# rejets d'eau sous les vitres, boulons
			m.box(nn * (R_LAN + 0.035) + up * (Y_GLASS + 0.04), tt, (up - nn * 0.4).normalized(), (nn + up * 0.4).normalized(), Vector3(side - 0.05, 0.05, 0.014))
			for y in [Y_FLOOR + 0.1, Y_FLOOR + 0.55, Y_FLOOR + 1.0, Y_GLASS, Y_GLASS + 0.4, Y_GLASS + 0.79, Y_GLASS + 1.2, Y_EAVE - 0.07]:
				m.tube(cn * (rc + 0.015) + up * y, cn * (rc + 0.034) + up * y, 0.014, 6, 0.01, true)
			# panneau d'allège à cadre mouluré ; grille d'aération une face sur deux
			if k != 4:
				m.mat(FER_PEINT, GREY * 1.08)
				m.box(nn * (R_LAN - 0.022) + up * (Y_FLOOR + 0.72), tt, up, nn, Vector3(side - 0.26, 0.86, 0.03), 0.012)
				if k % 2 == 0:
					for i in 6:
						m.box(nn * (R_LAN + 0.004) + up * (Y_FLOOR + 0.5 + i * 0.045), tt, (up + nn * 0.7).normalized(), (nn - up * 0.7).normalized(), Vector3(0.3, 0.042, 0.007))
			else:
				# portillon de la galerie
				m.mat(FER_PEINT, RED * 0.95)
				m.box(nn * (R_LAN + 0.012) + up * (Y_FLOOR + 0.7), tt, up, nn, Vector3(side - 0.2, 1.24, 0.04), 0.01)
				m.mat(FER_PEINT, GREY)
				m.box(nn * (R_LAN + 0.022) + up * (Y_FLOOR + 0.7), tt, up, nn, Vector3(side - 0.38, 1.0, 0.04), 0.01)
				m.mat(FER_PEINT, IRON)
				m.tube(nn * (R_LAN + 0.08) + tt * 0.27 + up * (Y_FLOOR + 0.66), nn * (R_LAN + 0.08) + tt * 0.27 + up * (Y_FLOOR + 0.84), 0.012, 6, -1.0, true)
			m.mat(FER_PEINT, RED)
			# main courante de lavage des vitres
			m.path([_cn((k + 7) % 8) * (rc + 0.1) + up * (Y_EAVE - 0.16), cn * (rc + 0.1) + up * (Y_EAVE - 0.16)], 0.011, 6)
			m.tube(cn * rc + up * (Y_EAVE - 0.16), cn * (rc + 0.1) + up * (Y_EAVE - 0.16), 0.01, 5)
	# auvent et coupole de cuivre à huit pans, nervures
	m.mat(FER_PEINT, IRON * 1.3)
	_rings(m, [Vector2(R_LAN - 0.05, Y_EAVE - 0.01), Vector2(1.27, Y_EAVE + 0.0), Vector2(1.29, Y_EAVE + 0.015), Vector2(1.29, Y_EAVE + 0.06)])
	m.mat(CUIVRE, Color(0.30, 0.25, 0.19))
	var dome := [Vector2(1.29, 17.72), Vector2(1.15, 17.76), Vector2(1.03, 17.82), Vector2(0.95, 17.90), Vector2(0.88, 18.02), Vector2(0.78, 18.17),
		Vector2(0.64, 18.32), Vector2(0.47, 18.45), Vector2(0.29, 18.54), Vector2(0.15, 18.59)]
	if lod == 2:
		dome = [dome[0], dome[2], dome[5], dome[7], dome[9]]
	_rings(m, dome, [4, 1, 1][lod], true)
	if lod < 2:
		for k in 8:
			var p := []
			for d in dome:
				p.append(_cn(k) * (d.x / cos(PI / 8.0)) + up * (d.y + 0.004))
			m.path(p, 0.022 if lod == 0 else 0.03, 6 if lod == 0 else 3)
	m.lathe(Vector3.ZERO, [Vector2(0.17, 18.57), Vector2(0.17, 18.62), Vector2(0.11, 18.66), Vector2(0.09, 18.74), Vector2(0.1, 18.78), Vector2(0.155, 18.83), Vector2(0.178, 18.92),
		Vector2(0.155, 19.01), Vector2(0.09, 19.075), Vector2(0.04, 19.1), Vector2(0.03, 19.2)] if lod < 2 else [Vector2(0.12, 18.57), Vector2(0.17, 18.9), Vector2(0.03, 19.1)], [16, 8, 5][lod])
	# optique : fût blanc, lentille de Fresnel à échelons
	m.mat(FER_PEINT, WHITE * 0.9)
	m.lathe(Vector3.ZERO, [Vector2(0.3, Y_GLASS - 0.03), Vector2(0.3, Y_GLASS + 0.03), Vector2(0.17, Y_GLASS + 0.06), Vector2(0.17, 15.98 + 0.2), Vector2(0.34, 16.2)] if lod == 0 else [Vector2(0.2, Y_GLASS - 0.03), Vector2(0.34, 16.2)], [20, 8, 5][lod])
	m.mat(LENTILLE, Color(0.55, 0.68, 0.62))
	var pr := []
	var N := 9 if lod == 0 else 0
	if N > 0:
		for i in N:
			var t := (i + 0.5) / N * 2.0 - 1.0
			var y := LAMP_Y + 0.1 + t * 0.42
			var r := 0.37 - 0.13 * t * t
			var hh := 0.42 / N
			if t < -0.12:
				pr.append(Vector2(r, y - hh)); pr.append(Vector2(r + 0.06, y + hh * 0.9))
			elif t > 0.12:
				pr.append(Vector2(r + 0.06, y - hh * 0.9)); pr.append(Vector2(r, y + hh))
			else:
				pr.append(Vector2(r + 0.02, y - hh)); pr.append(Vector2(r + 0.07, y)); pr.append(Vector2(r + 0.02, y + hh))
	else:
		pr = [Vector2(0.25, 16.2), Vector2(0.4, 16.52), Vector2(0.25, 16.95)]
	m.lathe(Vector3.ZERO, pr, [28, 8, 5][lod], true)
	if lod == 0:
		m.mat(FER_PEINT, Color(0.42, 0.3, 0.1))
		for i in 4:
			var a := TAU * (i + 0.5) / 4.0
			var o := Vector3(sin(a), 0, cos(a)) * 0.41
			m.tube(o + up * 16.06, o + up * 17.0, 0.011, 6)
		m.ring(up * 17.0, up, 0.41, 0.014, 24, 6)
		m.ring(up * 16.08, up, 0.41, 0.014, 24, 6)
		m.lathe(Vector3.ZERO, [Vector2(0.3, 16.95), Vector2(0.2, 17.04), Vector2(0.06, 17.1), Vector2(0.05, 17.8)], 16)

static func _vane(lod: int) -> Array:
	var up := Vector3.UP
	var fixed := Acc.new()
	fixed.mat(FER_PEINT, IRON)
	fixed.tube(up * 19.1, up * 20.3, 0.022, [8, 4, 3][lod], 0.014)
	fixed.tube(up * 20.3, up * TOP_Y, 0.012, [6, 3, 3][lod], 0.003)
	var mob := Acc.new()
	mob.mat(FER_PEINT, IRON)
	if lod < 2:
		var y := 19.42
		var dirs := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
		for i in 4:
			fixed.tube(up * y, up * y + dirs[i] * 0.33, 0.009, 5 if lod == 0 else 3)
			if lod == 0:
				_letter(fixed, "NESO"[i], up * y + dirs[i] * 0.42)
		if lod == 0:
			fixed.lathe(up * y, [Vector2(0.02, -0.05), Vector2(0.05, -0.02), Vector2(0.05, 0.02), Vector2(0.02, 0.05)], 10)
			fixed.lathe(up * 19.93, [Vector2(0.014, -0.06), Vector2(0.035, -0.04), Vector2(0.035, -0.02), Vector2(0.014, 0.0)], 10)
	# flèche : la pointe (-Z local) regarde d'où vient le vent
	mob.tube(Vector3(0, 0, -0.5), Vector3(0, 0, 0.5), 0.011, 6 if lod == 0 else 3)
	mob.tube(Vector3(0, 0, -0.5), Vector3(0, 0, -0.68), 0.05, 8 if lod == 0 else 3, 0.002, true)
	var x := Vector3.RIGHT
	for s in [-1.0, 1.0]:
		var o: Vector3 = x * 0.006 * s
		mob.flat(Vector3(0, -0.11, 0.62) + o, Vector3(0, 0.0, 0.52) + o, Vector3(0, 0.0, 0.40) + o, Vector3(0, -0.11, 0.42) + o, x * s)
		mob.flat(Vector3(0, 0.11, 0.62) + o, Vector3(0, 0.0, 0.52) + o, Vector3(0, 0.0, 0.40) + o, Vector3(0, 0.11, 0.42) + o, x * s)
	mob.lathe(Vector3.ZERO, [Vector2(0.018, -0.05), Vector2(0.034, 0.0), Vector2(0.018, 0.05)], 8 if lod == 0 else 4)
	if lod == 0:
		for s in [-1.0, 1.0]:
			mob.path([Vector3(0, 0.0, 0.3 * s), Vector3(0, 0.1, 0.16 * s), Vector3(0, 0.12, 0.0)], 0.007, 5)
	return [fixed, mob]

static func _letter(m: Acc, l: String, p: Vector3) -> void:
	var o := Vector3(p.x, 0, p.z).normalized()
	var P := {
		"N": [[-1, -1], [-1, 1], [1, -1], [1, 1]], "E": [[1, 1], [-1, 1], [-1, 0], [0.6, 0], [-1, 0], [-1, -1], [1, -1]],
		"S": [[1, 0.8], [0, 1], [-1, 0.6], [-0.6, 0.1], [0.7, -0.15], [1, -0.6], [0, -1], [-1, -0.8]],
		"O": [[0, 1], [0.8, 0.6], [1, 0], [0.8, -0.6], [0, -1], [-0.8, -0.6], [-1, 0], [-0.8, 0.6], [0, 1]]}
	var pts := []
	for q in P[l]:
		pts.append(p + o * q[0] * 0.055 + Vector3.UP * q[1] * 0.085)
	m.path(pts, 0.01, 4)

## Accès et équipements : échelle, défenses, organeaux, main courante, câble, panneau solaire, corne.
static func _gear(m: Acc, lod: int, rng: RandomNumberGenerator) -> void:
	var up := Vector3.UP
	var nn := _fn(4)
	var tt := _ft(4)
	var rw := func(y: float) -> float: return lerpf(3.4, 3.08, (y + 1.5) / (Y_LEDGE + 1.45))
	var w := func(x: float, y: float, off: float) -> Vector3: return nn * (rw.call(y) + off) + tt * x + up * y
	var sd := 8 if lod == 0 else 3
	# défenses en bois goudronné de part et d'autre de l'échelle
	m.mat(BOIS, Color(0.075, 0.06, 0.048))
	for sx in [-0.62, 0.62]:
		var a: Vector3 = w.call(sx, -1.4, 0.13)
		var b: Vector3 = w.call(sx, 3.55, 0.13)
		var d := (b - a).normalized()
		m.box((a + b) * 0.5, tt, d, tt.cross(d), Vector3(0.24, a.distance_to(b), 0.24), 0.025 if lod == 0 else 0.0)
	m.mat(FER_PEINT, IRON)
	if lod == 0:
		for sx in [-0.62, 0.62]:
			for y in [-0.7, 0.5, 1.7, 2.9]:
				m.box(w.call(sx, y, 0.135), tt, up, nn, Vector3(0.27, 0.07, 0.27), 0.006)
				for s2 in [-0.06, 0.06]:
					m.tube(w.call(sx + s2, y, 0.265), w.call(sx + s2, y, 0.295), 0.018, 6, -1.0, true)
	# échelle de fer et crosses
	for sx in [-0.23, 0.23]:
		m.tube(w.call(sx, -1.3, 0.19), w.call(sx, Y_LEDGE, 0.19), 0.024, sd)
		var top := []
		for i in (7 if lod == 0 else 3):
			var a2 := PI * i / (6.0 if lod == 0 else 2.0)
			top.append(nn * (3.27 - 0.32 + 0.32 * cos(a2)) + tt * sx + up * (Y_LEDGE + 0.75 + 0.3 * sin(a2)))
		top.push_front(w.call(sx, Y_LEDGE, 0.19))
		top.append(nn * 2.63 + tt * sx + up * (Y_LEDGE + 0.04))
		m.path(top, 0.022, sd)
		if lod == 0:
			for y in [-0.4, 0.9, 2.2, 3.5, 4.8]:
				m.tube(w.call(sx, y, -0.01), w.call(sx, y, 0.19), 0.016, 6)
				m.box(w.call(sx, y, 0.008), tt, up, nn, Vector3(0.12, 0.12, 0.016), 0.003)
	var y := -1.1
	while y < Y_LEDGE:
		m.tube(w.call(-0.23, y, 0.19), w.call(0.23, y, 0.19), 0.014, 6 if lod == 0 else 3)
		y += 0.29 if lod == 0 else 0.58
	if lod > 0:
		return
	# organeaux
	for k in [2, 3, 5, 6]:
		var n2 := _fn(k)
		var p: Vector3 = n2 * (rw.call(2.05) + 0.0) + up * 2.05
		m.box(p + n2 * 0.01, _ft(k), up, n2, Vector3(0.2, 0.2, 0.02), 0.004)
		m.ring(p + n2 * 0.05, _ft(k), 0.05, 0.018, 10, 6)
		m.ring(p + n2 * 0.1 - up * 0.14, (n2 + _ft(k) * rng.randf_range(-0.3, 0.3)).normalized(), 0.13, 0.018, 18, 6)
	# main courante du soubassement, scellée dans le fût, faces du sud
	for k in [2, 3, 5, 6]:
		var n3 := _fn(k)
		var t3 := _ft(k)
		var h3 := up * (Y_LEDGE + 1.05)
		m.path([n3 * 2.19 - t3 * 0.7 + h3, n3 * 2.27 - t3 * 0.7 + h3, n3 * 2.27 + t3 * 0.7 + h3, n3 * 2.19 + t3 * 0.7 + h3], 0.016, 6)
		m.tube(n3 * 2.17 + h3, n3 * 2.27 + h3, 0.013, 6)
	# échelle de marée : règle émaillée graduée tous les 10 cm
	var n7 := _fn(5)
	var t7 := _ft(5)
	for i in 34:
		var y7 := -0.4 + i * 0.1
		m.mat(ENDUIT, WHITE if i % 2 == 0 else BLACK)
		var wd := 0.26 if (i / 2) % 5 == 0 else 0.17
		m.box(n7 * (rw.call(y7) + 0.012) + t7 * (-0.75 + wd * 0.5) + up * (y7 + 0.05), t7, up, n7, Vector3(wd, 0.1, 0.02))
	# descente de paratonnerre : méplat de cuivre sur l'arête, colliers
	m.mat(FER_PEINT, Color(0.13, 0.105, 0.075))
	var cn := _cn(6)
	var sc := 1.0 / cos(PI / 8.0)
	var pts := [cn * 1.2 * sc + up * 17.7, cn * 1.2 * sc + up * 17.45, cn * 1.12 * sc + up * 17.3, cn * 1.12 * sc + up * 14.7, cn * 2.462 * sc + up * 14.7, cn * 2.462 * sc + up * 14.36, cn * 1.86 * sc + up * 13.7,
		cn * 2.235 * sc + up * 5.36, cn * 3.1 * sc + up * 5.32, cn * 3.41 * sc - up * 1.4]
	m.path(pts, 0.014, 6)
	m.mat(FER_PEINT, IRON)
	for i in 12:
		var t := (i + 0.5) / 12.0
		m.box((pts[6] as Vector3).lerp(pts[7], t), cn, up, up.cross(cn), Vector3(0.05, 0.03, 0.08), 0.004)
	# panneau solaire sur la rambarde (sud-est), coffret, corne de brume, antenne
	var ns := _fn(3)
	var ts := _ft(3)
	var pc := ns * 2.42 + up * (Y_FLOOR + 1.0)
	var ny := (ns * 0.6 + up * 0.8).normalized()
	var ux := ts
	var vy := ny.cross(ux)
	m.mat(FER_PEINT, Color(0.5, 0.52, 0.53))
	m.box(pc, ux, vy, ny, Vector3(1.24, 0.62, 0.035), 0.006)
	m.mat(INTERIEUR, Color(0.012, 0.018, 0.045))
	for i in 6:
		for j in 3:
			m.box(pc + ny * 0.018 + ux * (i - 2.5) * 0.196 + vy * (j - 1) * 0.188, ux, vy, ny, Vector3(0.186, 0.178, 0.004))
	m.mat(FER_PEINT, IRON)
	for s in [-0.45, 0.45]:
		m.tube(ns * 2.26 + ts * s + up * (Y_FLOOR + 0.62), pc + ts * s - vy * 0.2, 0.015, 6)
		m.tube(ns * 2.26 + ts * s + up * (Y_FLOOR + 1.1), pc + ts * s, 0.015, 6)
	m.mat(FER_PEINT, Color(0.13, 0.17, 0.15))
	m.box(_fn(5) * 1.2 + up * (Y_FLOOR + 0.42), _ft(5), up, _fn(5), Vector3(0.42, 0.56, 0.22), 0.012)
	m.mat(FER_PEINT, WHITE * 0.95)
	var hc := _fn(7) * 1.95 + up * (Y_FLOOR + 0.55)
	var hx := Transform3D(Basis(Quaternion(up, _fn(7))), hc)
	m.xf = hx
	m.lathe(Vector3.ZERO, [Vector2(0.001, -0.3), Vector2(0.09, -0.29), Vector2(0.1, -0.16), Vector2(0.045, -0.12), Vector2(0.05, 0.02), Vector2(0.09, 0.14), Vector2(0.19, 0.24), Vector2(0.2, 0.25), Vector2(0.17, 0.235), Vector2(0.04, 0.05)], 18)
	m.xf = Transform3D.IDENTITY
	m.mat(FER_PEINT, IRON)
	m.tube(hc - up * 0.55 - _fn(7) * 0.2, hc - up * 0.06 - _fn(7) * 0.2, 0.03, 8)
	m.mat(FER_PEINT, WHITE)
	var an := _cn(1) * 2.42 + up * (Y_FLOOR + 0.9)
	m.tube(an, an + up * 1.7, 0.013, 6, 0.006)
	m.tube(an, an + up * 0.25, 0.024, 8, -1.0, true)

static func _glass() -> Acc:
	var g := Acc.new()
	g.col = Color(1, 1, 1, 1)
	for k in 8:
		var nn := _fn(k)
		var tt := _ft(k)
		var hs := R_LAN * HS - 0.03
		for p in [[Y_GLASS + 0.04, Y_GLASS + 0.765], [Y_GLASS + 0.815, Y_EAVE - 0.12]]:
			var o := nn * (R_LAN - 0.015)
			g.quad(o - tt * hs + Vector3.UP * p[0], o + tt * hs + Vector3.UP * p[0], o + tt * hs + Vector3.UP * p[1], o - tt * hs + Vector3.UP * p[1],
				nn, nn, nn, nn, Vector2(k, 0), Vector2(k + 1, 0), Vector2(k + 1, 1), Vector2(k, 1))
	return g

# ---------------------------------------------------------------- matériaux
static func _mat(id: String) -> ShaderMaterial:
	if _mats.has(id) and is_instance_valid(_mats[id]):
		return _mats[id]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % id)
	if id == "phare_p1":
		m.set_shader_parameter("tex_enduit", load(DIR + "enduit_nl.jpg"))
		m.set_shader_parameter("tex_beton", load(DIR + "beton_nl.jpg"))
	if id == "phare_p1_faisceau" or id == "phare_p1_eclat":
		m.set_shader_parameter("turn_s", TURN_S)
	_mats[id] = m
	return m

static func _mi(name: String, mesh: Mesh, a: float, b: float) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.name = name
	i.mesh = mesh
	i.visibility_range_begin = a
	i.visibility_range_end = b
	# même boîte pour tous les niveaux : même distance mesurée, donc ni trou ni doublon au passage
	i.custom_aabb = AABB(Vector3(-4.7, -FOUNDATION, -4.7), Vector3(9.4, TOP_Y + FOUNDATION, 9.4))
	return i

# ---------------------------------------------------------------- API
static func build(p_seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "PhareP1"
	var nz := FastNoiseLite.new()
	nz.seed = 11 + p_seed
	nz.frequency = 1.0
	nz.fractal_octaves = 2
	var ranges := [[0.0, LOD1_AT], [LOD1_AT, LOD2_AT], [LOD2_AT, 0.0]]
	var tris := []
	for lod in 3:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5 + p_seed
		var m := Acc.new()
		_body(m, lod, nz)
		if lod < 2:
			_gallery(m, lod, rng)
			_gear(m, lod, rng)
		_lantern(m, lod)
		var vn := _vane(lod)
		var f: Acc = vn[0]
		m.v.append_array(f.v); m.n.append_array(f.n); m.c.append_array(f.c); m.u.append_array(f.u); m.u2.append_array(f.u2)
		var mi := _mi("LOD%d" % lod, m.commit(_mat("phare_p1")), ranges[lod][0], ranges[lod][1])
		if lod > 0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		tris.append(m.v.size() / 3)
		if lod == 0:
			var g := _mi("Girouette", (vn[1] as Acc).commit(_mat("phare_p1")), 0.0, LOD2_AT)
			g.position.y = 19.88
			g.custom_aabb = AABB(Vector3(-4.7, -FOUNDATION - 19.88, -4.7), Vector3(9.4, TOP_Y + FOUNDATION, 9.4))
			g.rotation.y = deg_to_rad(-300.0)
			root.add_child(g)
			var gl := _mi("Vitres", _glass().commit(_mat("phare_p1_vitre")), 0.0, LOD2_AT)
			gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(gl)
	root.set_meta("tris", tris)
	_light(root)
	return root

static func _light(root: Node3D) -> void:
	var b := Acc.new()
	# deux pinceaux opposés, 220 m ; UV.x = distance 0..1
	for s in [0, 1]:
		var ax := Vector3.FORWARD if s == 0 else Vector3.BACK
		for i in 14:
			var a0 := TAU * i / 14.0
			var a1 := TAU * (i + 1) / 14.0
			var n0 := Vector3(cos(a0), sin(a0), 0)
			var n1 := Vector3(cos(a1), sin(a1), 0)
			for j in 6:
				var t0 := pow(j / 6.0, 1.6)
				var t1 := pow((j + 1) / 6.0, 1.6)
				b.quad(ax * (0.3 + t0 * 220.0) + n0 * (0.3 + t0 * 7.0), ax * (0.3 + t0 * 220.0) + n1 * (0.3 + t0 * 7.0),
					ax * (0.3 + t1 * 220.0) + n1 * (0.3 + t1 * 7.0), ax * (0.3 + t1 * 220.0) + n0 * (0.3 + t1 * 7.0),
					n0, n1, n1, n0, Vector2(t0, 0), Vector2(t0, 0), Vector2(t1, 0), Vector2(t1, 0))
	var beam := _mi("Faisceau", b.commit(_mat("phare_p1_faisceau")), 0.0, 0.0)
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.material = _mat("phare_p1_eclat")
	var fl := _mi("Eclat", q, 0.0, 0.0)
	for n in [beam, fl]:
		n.position.y = LAMP_Y + 0.1
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		root.add_child(n)
	fl.custom_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	beam.custom_aabb = AABB(Vector3(-222, -8, -222), Vector3(444, 16, 444))
	var f := Feu.new()
	f.name = "Feu"
	root.add_child(f)

## Force du feu, 0 (jour) à 1 (nuit). Appelé tout seul par le noeud Feu selon le soleil.
static func set_night(root: Node3D, k: float) -> void:
	_mat("phare_p1").set_shader_parameter("night", k)
	_mat("phare_p1_faisceau").set_shader_parameter("night", k)
	_mat("phare_p1_eclat").set_shader_parameter("night", k)
	for n in ["Faisceau", "Eclat"]:
		(root.get_node(n) as Node3D).visible = k > 0.01

## Direction d'où vient le vent, en degrés compas (300 = ONO).
static func set_wind(root: Node3D, from_deg: float) -> void:
	(root.get_node("Girouette") as Node3D).rotation.y = deg_to_rad(-from_deg)

## Pour props.obstacles : [a, b, demi-largeur, dessus, message], repère local (x, z).
static func obstacles() -> Array:
	return [[Vector2.ZERO, Vector2.ZERO, 3.55, 15.0, "Dans le phare !"]]
