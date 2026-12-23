extends RefCounted
## Boite a outils de maconnerie : pose des pierres une par une (pas de texture de mur),
## ardoises, moulures balayees le long d'un arc, blocs chanfreines, fonderie de volumes tournes.
## Sert a chapelle_menhirs.gd et menhirs.gd, reutilisable par les autres lieux.
## q = niveau de detail : 0 pres, 1 moyen, 2 loin.

const K_GRANIT := 1.0
const K_MACONNE := 0.93
const K_ARDOISE := 0.75
const K_MORTIER := 0.5
const K_PEINT := 0.3
const K_VITRE := 0.1

const TEX_PACK := "res://assets/textures/bretagne/granit_pack.png"
const TEX_NRM := "res://assets/textures/bretagne/granit_n.png"
const SH_PIERRE := "res://shaders/bretagne_pierre.gdshader"
const SH_HERBE := "res://shaders/bretagne_herbe.gdshader"

static var _mat: ShaderMaterial
static var _mat_h: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load(SH_PIERRE)
		_mat.set_shader_parameter("tex_pack", load(TEX_PACK))
		_mat.set_shader_parameter("tex_nrm", load(TEX_NRM))
	return _mat

static func material_herbe() -> ShaderMaterial:
	if _mat_h == null:
		_mat_h = ShaderMaterial.new()
		_mat_h.shader = load(SH_HERBE)
	return _mat_h

static func s2l(r: float, g: float, b: float) -> Color:
	return Color(r, g, b).srgb_to_linear()

## Repere d'un pan de mur : o origine, x vers la droite, y vers le haut, z vers l'exterieur.
static func frame(o: Vector3, x: Vector3, z: Vector3) -> Transform3D:
	return Transform3D(Basis(x, Vector3.UP, z), o)


class Maille:
	var q := 0
	var rng := RandomNumberGenerator.new()
	var sol := Callable()       # sol(x, z) -> y du terrain, repere local ; vide = plat a 0
	var dessous := true         # face inferieure des blocs (inutile pour ce qui est pose au sol)
	var warp := 0.0             # deformation douce (m) : les vieux murs ne sont pas au laser
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pc := PackedColorArray()
	var pu := PackedVector2Array()
	var pu2 := PackedVector2Array()
	var ix := PackedInt32Array()
	var teintes: Array[Color] = []
	var taille_col := Color(0.38, 0.34, 0.28)
	var mortier := Color(0.20, 0.17, 0.13)
	var graine := Vector2.ZERO
	var _nz := FastNoiseLite.new()

	func _init(lod: int, sd: int) -> void:
		q = lod
		rng.seed = sd
		_nz.seed = sd
		_nz.frequency = 0.35

	func r(a: float, b: float) -> float:
		return rng.randf_range(a, b)

	func teinte() -> Color:
		var c: Color = teintes[rng.randi() % teintes.size()]
		var k := r(0.78, 1.2)
		return Color(c.r * k, c.g * k, c.b * k)

	func taille() -> Color:
		var k := r(0.82, 1.14)
		return Color(taille_col.r * k, taille_col.g * k * r(0.97, 1.02), taille_col.b * k * r(0.93, 1.05))

	func nouvelle_pierre() -> void:
		graine = Vector2(rng.randf() * 9.0, rng.randf() * 9.0)

	func vert(p: Vector3, n: Vector3, c: Color, kind: float, ao: float) -> int:
		pv.append(p)
		pn.append(n)
		pc.append(Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), kind))
		pu.append(Vector2(ao, 0.0))
		pu2.append(graine)
		return pv.size() - 1

	## triangle oriente par la normale moyenne de ses sommets (Godot : face avant horaire)
	func tri(a: int, b: int, c: int) -> void:
		var g := (pv[b] - pv[a]).cross(pv[c] - pv[a])
		if g.dot(pn[a] + pn[b] + pn[c]) > 0.0:
			ix.append_array([a, c, b])
		else:
			ix.append_array([a, b, c])

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, col: Color, kind: float, ao0 := 1.0, ao1 := 1.0) -> void:
		var n := (c - a).cross(d - b)
		if n.length_squared() < 1e-12:
			return
		n = n.normalized()
		if n.dot(hint) < 0.0:
			n = -n
		var i := vert(a, n, col, kind, ao0)
		vert(b, n, col, kind, ao0)
		vert(c, n, col, kind, ao1)
		vert(d, n, col, kind, ao1)
		tri(i, i + 1, i + 2)
		tri(i, i + 2, i + 3)

	## Une pierre de parement. p = 4 coins (x, y) dans le repere f, sens trigo.
	func pierre(f: Transform3D, p: PackedVector2Array, saillie: float, biseau: float, col: Color, kind := 1.0) -> void:
		nouvelle_pierre()
		var nz := f.basis.z
		if q > 0 or (f.origin.y + p[2].y < -0.55 and f.origin.y < 0.3):
			var i0 := pv.size()
			if q > 0 and kind > 0.99:
				kind = K_MACONNE
			for k in 4:
				vert(f * Vector3(p[k].x, p[k].y, saillie * 0.6), nz, col, kind, 0.85)
			tri(i0, i0 + 1, i0 + 2)
			tri(i0, i0 + 2, i0 + 3)
			return
		var ce := (p[0] + p[1] + p[2] + p[3]) * 0.25
		var i := pv.size()
		var js := minf(0.012, biseau * 0.4)
		for k in 4:
			var d := ce - p[k]
			var u := p[k] + Vector2(signf(d.x), signf(d.y)) * 0.006
			var no := (nz + (f.basis.x * -signf(d.x) + f.basis.y * -signf(d.y)) * 0.75).normalized()
			vert(f * Vector3(u.x, u.y, -0.012), no, col, kind, 0.35)
		for k in 4:
			var d := ce - p[k]
			var bx := minf(biseau, absf(d.x) * 0.7) + r(-js, js)
			var by := minf(biseau, absf(d.y) * 0.7) + r(-js, js)
			var u := p[k] + Vector2(signf(d.x) * bx, signf(d.y) * by)
			var no := (nz + (f.basis.x * -signf(d.x) + f.basis.y * -signf(d.y)) * 0.28).normalized()
			vert(f * Vector3(u.x, u.y, saillie * r(0.6, 1.1)), no, col, kind, 0.95)
		for k in 4:
			var k2 := (k + 1) % 4
			tri(i + k, i + k2, i + 4 + k2)
			tri(i + k, i + 4 + k2, i + 4 + k)
		if rng.randf() < 0.5:
			tri(i + 4, i + 5, i + 6)
			tri(i + 4, i + 6, i + 7)
		else:
			tri(i + 5, i + 6, i + 7)
			tri(i + 5, i + 7, i + 4)

	## Hauteurs d'assises communes a tout le batiment : les chainages d'angle tombent en face.
	func assises(y0: float, y1: float, h: float) -> PackedFloat32Array:
		var o := PackedFloat32Array()
		var g := RandomNumberGenerator.new()
		g.seed = 77
		var y := y0
		while y < y1 - h * 0.45:
			o.append(y)
			y += h * g.randf_range(0.78, 1.25)
		o.append(y1)
		return o

	## Pan de mur en pierres. gauche/droite : Callable(v) -> x du bord. trous : [{u, hw: Callable(v) -> demi-largeur ou -1}]
	## opt : h (assise), l (longueur), ch (chainages gauche, droite), s (saillie)
	func mur(f: Transform3D, ass: PackedFloat32Array, v0: float, v1: float, gauche: Callable, droite: Callable, trous := [], opt := {}) -> void:
		var lm: float = opt.get("l", 0.70) * [1.0, 1.7, 40.0][q]
		var ch: Array = opt.get("ch", [false, false])
		var sail: float = opt.get("s", 0.035)
		if q == 2 and not opt.get("jour", false):
			trous = []        # de loin, les baies sont peintes sur le mur
		var nu: bool = opt.get("nu", false)      # mortier seul (faces cachees)
		var pas: int = 1 if q == 0 else 2
		if q == 2 and trous.is_empty():
			pas = 5
		if not trous.is_empty():
			ass = _recoupe(ass, trous, pas)
			pas = 1
		var nr := ass.size() - 1
		var ri := 0
		while ri < nr:
			var a := maxf(ass[ri], v0)
			var b := minf(ass[mini(ri + pas, nr)], v1)
			ri += pas
			if b - a < 0.012:
				continue
			var la: float = gauche.call(a)
			var lb: float = gauche.call(b)
			var ra: float = droite.call(a)
			var rb: float = droite.call(b)
			if ra - la < 0.05 and rb - lb < 0.05:
				continue
			var bords := [[la, lb]]
			for t in trous:
				var ha: float = t.hw.call(a)
				var hb: float = t.hw.call(b)
				var hm: float = t.hw.call((a + b) * 0.5)
				if ha < 0.0 and hb < 0.0 and hm < 0.0:
					continue
				if hm < 0.0:
					continue
				hb = maxf(hb, 0.0)
				ha = maxf(ha, 0.0)
				bords.append([t.u - ha, t.u - hb])
				bords.append([t.u + ha, t.u + hb])
			bords.append([ra, rb])
			var k := 0
			while k < bords.size() - 1:
				var g: Array = bords[k]
				var d: Array = bords[k + 1]
				_rang(f, a, b, g, d, lm, sail, nu, ch[0] and k == 0, ch[1] and k == bords.size() - 2, ri)
				k += 2

	## assises recoupees au ras des ouvertures : aucun jour entre l'arc et le mur
	func _recoupe(ass: PackedFloat32Array, trous: Array, pas: int) -> PackedFloat32Array:
		var o := PackedFloat32Array()
		for i in range(0, ass.size(), pas):
			o.append(ass[i])
		if o[o.size() - 1] < ass[ass.size() - 1]:
			o.append(ass[ass.size() - 1])
		for t in trous:
			for y: float in [t.v0, t.v1]:
				var k := 0
				for i in o.size():
					if absf(o[i] - y) < absf(o[k] - y):
						k = i
				if absf(o[k] - y) < 0.07 and k > 0 and k < o.size() - 1:
					o[k] = y
				else:
					o.append(y)
					o.sort()
			# la courbe de l'arc demande une coupe de plus pres du sommet
			if q == 0:
				o.append(t.v1 - 0.10)
				o.sort()
		return o

	func _rang(f: Transform3D, a: float, b: float, g: Array, d: Array, lm: float, sail: float, nu: bool, cg: bool, cd: bool, ri: int) -> void:
		var w: float = maxf(d[0] - g[0], d[1] - g[1])
		if w < 0.03:
			return
		graine = Vector2.ZERO
		if q == 0 or nu:
			quad(f * Vector3(g[0], a, 0), f * Vector3(d[0], a, 0), f * Vector3(d[1], b, 0), f * Vector3(g[1], b, 0), f.basis.z, mortier, K_MORTIER, 0.6, 0.6)
		if nu:
			return
		var cuts := PackedFloat32Array([0.0])
		var x := 0.0
		if cg:
			x = 0.62 if ri % 2 == 0 else 0.36
			if x < w * 0.8:
				cuts.append(x)
			else:
				x = 0.0
		var fin := w
		var finch := 0.0
		if cd:
			finch = 0.62 if ri % 2 == 0 else 0.36
			if w - finch - x > 0.15:
				fin = w - finch
			else:
				finch = 0.0
		while true:
			x += lm * r(0.55, 1.5)
			if x > fin - lm * 0.42:
				break
			cuts.append(x)
		if finch > 0.0:
			cuts.append(fin)
		cuts.append(w)
		var n := cuts.size() - 1
		var ja := 0.0
		var jb := 0.0
		for i in n:
			var na := r(-0.03, 0.03) if i < n - 1 else 0.0
			var nb := r(-0.03, 0.03) if i < n - 1 else 0.0
			var u0 := cuts[i] / w
			var u1 := cuts[i + 1] / w
			var p0 := Vector2(lerpf(g[0], d[0], u0) + ja, a)
			var p1 := Vector2(lerpf(g[0], d[0], u1) + na, a)
			var p2 := Vector2(lerpf(g[1], d[1], u1) + nb, b)
			var p3 := Vector2(lerpf(g[1], d[1], u0) + jb, b)
			ja = na
			jb = nb
			var dressee := (i == 0 and cg) or (i == n - 1 and cd)
			if dressee:
				pierre(f, PackedVector2Array([p0, p1, p2, p3]), sail * 1.15, 0.022, taille())
			elif q == 0 and b - a > 0.24 and rng.randf() < 0.10:
				var t := r(0.38, 0.62)
				var m0 := p0.lerp(p3, t)
				var m1 := p1.lerp(p2, t)
				pierre(f, PackedVector2Array([p0, p1, m1, m0]), sail * r(0.7, 1.3), 0.035, teinte())
				pierre(f, PackedVector2Array([m0, m1, p2, p3]), sail * r(0.7, 1.3), 0.035, teinte())
			else:
				pierre(f, PackedVector2Array([p0, p1, p2, p3]), sail * r(0.6, 1.6), 0.042, teinte())

	## Bloc chanfreine. t : centre et axes (orthonormes), hs demi-tailles.
	func bloc(t: Transform3D, hs: Vector3, bis: float, col: Color, kind := 1.0, haut := 1.0, jit := 0.0) -> void:
		nouvelle_pierre()
		if q >= 1:
			bis = 0.0
		# haut : retrecissement du dessus (glacis, pinacles)
		var cs := []
		for i in 8:
			var s := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
			var k := haut if s.y > 0.0 else 1.0
			cs.append([Vector3(s.x * hs.x * k, s.y * hs.y, s.z * hs.z * k) + Vector3(r(-jit, jit), r(-jit, jit), r(-jit, jit)), s])
		var faces := [[0, 2, 6, 4, Vector3.LEFT], [1, 3, 7, 5, Vector3.RIGHT], [2, 3, 7, 6, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN], [0, 1, 3, 2, Vector3.FORWARD], [4, 5, 7, 6, Vector3.BACK]]
		var vi := {}
		for fi in 6:
			var F: Array = faces[fi]
			if fi == 3 and (q >= 1 or not dessous):
				continue
			var n: Vector3 = F[4]
			var ids := []
			for k in 4:
				var c: Array = cs[F[k]]
				var s: Vector3 = c[1]
				var pb: Vector3 = c[0] - (s - n * s.dot(n)) * bis
				var nn := (t.basis * (n + (s - n * s.dot(n)) * (0.22 if bis > 0.0 else 0.0))).normalized()
				ids.append(vert(t * pb, nn, col, kind, 1.0 if s.y > 0.0 else 0.72))
				vi[F[k] * 8 + fi] = ids[k]
			tri(ids[0], ids[1], ids[2])
			tri(ids[0], ids[2], ids[3])
		if bis <= 0.0:
			return
		# aretes
		for i in 8:
			for ax in 3:
				var j := i ^ (1 << ax)
				if j < i:
					continue
				var fa := []
				for fi in 6:
					if vi.has(i * 8 + fi) and vi.has(j * 8 + fi):
						fa.append(fi)
				if fa.size() == 2:
					tri(vi[i * 8 + fa[0]], vi[j * 8 + fa[0]], vi[j * 8 + fa[1]])
					tri(vi[i * 8 + fa[0]], vi[j * 8 + fa[1]], vi[i * 8 + fa[1]])
			var co := []
			for fi in 6:
				if vi.has(i * 8 + fi):
					co.append(vi[i * 8 + fi])
			if co.size() == 3:
				tri(co[0], co[1], co[2])

	## Moulure : profil [(ecart, profondeur)] balaye le long d'un trace 2D dans le repere f.
	## joint : longueur moyenne d'un claveau (0 = d'une piece)
	func moulure(f: Transform3D, tr: PackedVector2Array, prof: PackedVector2Array, joint: float, col := Color(-1, 0, 0), kind := 1.0) -> void:
		if q == 2:
			return
		var n := tr.size()
		var nor := PackedVector2Array()
		for i in n:
			var d0 := (tr[i] - tr[maxi(i - 1, 0)]).normalized()
			var d1 := (tr[mini(i + 1, n - 1)] - tr[i]).normalized()
			var d := (d0 + d1).normalized()
			if d.length() < 0.1:
				d = d0 if d0.length() > 0.1 else d1
			var o := Vector2(-d.y, d.x)
			var ref := d0 if d0.length() > 0.1 else d1
			nor.append(o / maxf(0.55, o.dot(Vector2(-ref.y, ref.x))))
		var acc := 0.0
		var c := col if col.r >= 0.0 else taille()
		nouvelle_pierre()
		for i in n - 1:
			var ln := tr[i].distance_to(tr[i + 1])
			var parts := 1
			if joint > 0.0 and q == 0:
				parts = maxi(1, roundi(ln / joint))
			for s in parts:
				var a := float(s) / parts
				var b := float(s + 1) / parts
				if joint > 0.0:
					if acc >= joint * 0.8 or parts > 1:
						c = col if col.r >= 0.0 else taille()
						nouvelle_pierre()
						acc = 0.0
				acc += ln / parts
				var A := tr[i].lerp(tr[i + 1], a)
				var B := tr[i].lerp(tr[i + 1], b)
				var NA := nor[i].lerp(nor[i + 1], a)
				var NB := nor[i].lerp(nor[i + 1], b)
				for k in prof.size() - 1:
					var P := prof[k]
					var Q := prof[k + 1]
					var dd := (Q - P).normalized()
					# normale : (ecart, profondeur) tourne de 90 deg
					var hn := f.basis * Vector3(NA.x * -dd.y, NA.y * -dd.y, dd.x)
					var a0 := A + NA * P.x 
					var a1 := A + NA * Q.x 
					var b0 := B + NB * P.x
					var b1 := B + NB * Q.x
					var ao := 0.62 if P.y < -0.02 or Q.y < -0.02 else 0.95
					quad(f * Vector3(a0.x, a0.y, P.y), f * Vector3(b0.x, b0.y, P.y), f * Vector3(b1.x, b1.y, Q.y), f * Vector3(a1.x, a1.y, Q.y), hn, c, kind, ao, ao)

	## Volume a anneaux (tous de meme nombre de points), ferme en haut. lisse = normales douces.
	func anneaux(t: Transform3D, rs: Array, col: Color, kind := 1.0, lisse := true, ferme := true, ao0 := 0.7) -> void:
		var m: int = rs[0].size()
		var nr := rs.size()
		if not lisse:
			for k in nr - 1:
				var ce := Vector3.ZERO
				for p in rs[k]:
					ce += p / m
				for i in m:
					var j := (i + 1) % m
					var mid: Vector3 = (rs[k][i] + rs[k][j]) * 0.5 - ce
					quad(t * rs[k][i], t * rs[k][j], t * rs[k + 1][j], t * rs[k + 1][i], t.basis * mid, col, kind, lerpf(ao0, 1.0, float(k) / nr), lerpf(ao0, 1.0, float(k + 1) / nr))
		else:
			var i0 := pv.size()
			for k in nr:
				var ce := Vector3.ZERO
				for p in rs[k]:
					ce += p / m
				for i in m:
					var du: Vector3 = rs[k][(i + 1) % m] - rs[k][(i + m - 1) % m]
					var dv: Vector3 = rs[mini(k + 1, nr - 1)][i] - rs[maxi(k - 1, 0)][i]
					var nn := du.cross(dv)
					var out: Vector3 = rs[k][i] - ce
					if nn.length_squared() < 1e-14:
						nn = out
					if nn.dot(out) < 0.0:
						nn = -nn
					vert(t * rs[k][i], (t.basis * nn).normalized(), col, kind, lerpf(ao0, 1.0, float(k) / nr))
			for k in nr - 1:
				for i in m:
					var j := (i + 1) % m
					tri(i0 + k * m + i, i0 + k * m + j, i0 + (k + 1) * m + j)
					tri(i0 + k * m + i, i0 + (k + 1) * m + j, i0 + (k + 1) * m + i)
		if ferme:
			var last: Array = rs[nr - 1]
			var ce := Vector3.ZERO
			for p in last:
				ce += p / m
			var prev := Vector3.ZERO
			for p in rs[nr - 2]:
				prev += p / m
			var up := (t.basis * (ce - prev)).normalized()
			var c := vert(t * ce, up, col, kind, 1.0)
			var b := pv.size()
			for p in last:
				vert(t * p, up, col, kind, 1.0)
			for i in m:
				tri(c, b + i, b + (i + 1) % m)

	## Cercle/ellipse/octogone horizontal
	func cercle(y: float, rx: float, rz: float, m: int, ph := 0.0, dx := 0.0, dz := 0.0, pli := 0.0, npli := 7) -> Array:
		var o := []
		for i in m:
			var a := TAU * i / m + ph
			var k := 1.0 + pli * cos(a * npli)
			o.append(Vector3(cos(a) * rx * k + dx, y, sin(a) * rz * k + dz))
		return o

	## Membre : tube entre des points
	func tube(t: Transform3D, pts: Array, rad: Array, m: int, col: Color, kind := 1.0) -> void:
		var rs := []
		for k in pts.size():
			var d: Vector3 = (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
			var x := d.cross(Vector3(0.13, 0.31, 0.94)).normalized()
			var z := x.cross(d)
			var ring := []
			for i in m:
				var a := TAU * i / m
				ring.append(pts[k] + (x * cos(a) + z * sin(a)) * rad[k])
			rs.append(ring)
		anneaux(t, rs, col, kind)

	## Pan d'ardoises posees une a une. o = coin bas gauche, u et v unitaires, n normale.
	func ardoises(o: Vector3, u: Vector3, v: Vector3, n: Vector3, larg: float, haut: float, visible: Callable, col: Color, creux := 0.0) -> void:
		var pu_ := 0.25 if q == 0 else (0.75 if q == 1 else haut)
		var nr := maxi(1, roundi(haut / pu_))
		var h := haut / nr
		var lw := 0.34 if q == 0 else (1.6 if q == 1 else larg)
		graine = Vector2.ZERO
		if q == 0:
			var nb := 10
			for i in nb:
				var a := o + u * larg * i / nb
				var b := o + u * larg * (i + 1) / nb
				var sa := -creux * sin(PI * i / nb)
				var sb := -creux * sin(PI * (i + 1) / nb)
				quad(a - n * 0.05, b - n * 0.05, b + v * haut - n * 0.05 + Vector3.UP * sb, a + v * haut - n * 0.05 + Vector3.UP * sa, n, Color(0.02, 0.02, 0.02), K_MORTIER, 0.3, 0.3)
		for k in nr:
			var x := -r(0.0, 0.5) * lw
			while x < larg:
				var w := lw * r(0.75, 1.3)
				var x0 := maxf(x, 0.0)
				var x1 := minf(x + w, larg)
				x += w
				if x1 - x0 < 0.04:
					continue
				var y0 := k * h
				if not visible.call((x0 + x1) * 0.5, y0 + h * 0.5):
					continue
				if q == 0 and rng.randf() < 0.0015:
					continue     # ardoise partie dans une tempete
				var g := r(0.72, 1.3)
				var c := Color(col.r * g * r(0.94, 1.1), col.g * g, col.b * g * r(0.92, 1.08))
				var glisse := 0.0
				if q == 0 and rng.randf() < 0.03:
					glisse = r(0.02, 0.07)
				nouvelle_pierre()
				var s0 := -creux * sin(PI * x0 / larg)
				var s1 := -creux * sin(PI * x1 / larg)
				var jo := 0.003 if q == 0 else 0.0
				var fy := (y0 + h * 0.5) / haut
				var U := Vector3.UP * fy
				var e := 0.016 if q == 0 else 0.0
				var l0 := e * r(0.8, 1.7)
				var l1 := e * r(0.8, 1.7)
				var bas := y0 - glisse - (0.012 if q == 0 else 0.0)
				var p0 := o + u * (x0 + jo) + v * (bas + e * r(-0.4, 0.4)) + n * l0 + U * s0
				var p1 := o + u * (x1 - jo) + v * (bas + e * r(-0.4, 0.4)) + n * l1 + U * s1
				var p2 := o + u * (x1 - jo) + v * (y0 + h) + n * (0.002 if q == 0 else 0.0) + U * s1
				var p3 := o + u * (x0 + jo) + v * (y0 + h) + n * (0.002 if q == 0 else 0.0) + U * s0
				quad(p0, p1, p2, p3, n, c, K_ARDOISE, 1.0 if q == 0 else 0.9, 0.62 if q == 0 else 0.9)
				if q == 0:
					quad(p0 - n * 0.02, p1 - n * 0.02, p1, p0, -v, c * 0.6, K_ARDOISE, 0.3, 0.6)

	func mesh(mat: Material) -> ArrayMesh:
		var am := ArrayMesh.new()
		if ix.is_empty():
			return am
		for i in pv.size():
			var p := pv[i]
			var g: float = sol.call(p.x, p.z) if sol.is_valid() else 0.0
			pu[i] = Vector2(pu[i].x, maxf(p.y - g, 0.0))
			if warp > 0.0:
				pv[i] = p + Vector3(_nz.get_noise_3dv(p), 0.35 * _nz.get_noise_3dv(p + Vector3(50, 0, 0)), _nz.get_noise_3dv(p + Vector3(0, 0, 90))) * warp
		var ar := []
		ar.resize(Mesh.ARRAY_MAX)
		ar[Mesh.ARRAY_VERTEX] = pv
		ar[Mesh.ARRAY_NORMAL] = pn
		ar[Mesh.ARRAY_COLOR] = pc
		ar[Mesh.ARRAY_TEX_UV] = pu
		ar[Mesh.ARRAY_TEX_UV2] = pu2
		ar[Mesh.ARRAY_INDEX] = ix
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
		am.surface_set_material(0, mat)
		return am


## Arc brise ou plein cintre : demi-ouverture hw(v), et trace 2D. w demi-largeur, bas, naissance, fleche
static func arc_hw(w: float, bas: float, nais: float, fl: float, ec := 0.0) -> Callable:
	var R := (w * w + fl * fl) / (2.0 * w)
	return func(v: float) -> float:
		if v < bas - 0.001:
			return -1.0
		if v <= nais:
			return w + ec
		var y := v - nais
		var d := (R + ec) * (R + ec) - y * y
		if d <= 0.0:
			return -1.0
		var x := (w - R) + sqrt(d)
		return x if x > 0.001 else -1.0

static func trou(u: float, w: float, bas: float, nais: float, fl: float, ec: float) -> Dictionary:
	var R := (w * w + fl * fl) / (2.0 * w)
	var haut := nais + sqrt(maxf(0.0, (R + ec) * (R + ec) - (R - w) * (R - w)))
	return {"u": u, "v0": bas, "v1": haut, "hw": arc_hw(w, bas, nais, fl, ec)}

static func arc_trace(u: float, w: float, bas: float, nais: float, fl: float, n: int) -> PackedVector2Array:
	var R := (w * w + fl * fl) / (2.0 * w)
	var amax := asin(clampf(fl / R, -1.0, 1.0))
	if fl < w * 0.999:
		amax = asin(fl / R)
	var o := PackedVector2Array()
	if bas < nais - 0.001:
		o.append(Vector2(u - w, bas))
	for i in n + 1:
		var a := amax * i / n
		o.append(Vector2(u - ((w - R) + R * cos(a)), nais + R * sin(a)))
	for i in range(n - 1, -1, -1):
		var a := amax * i / n
		o.append(Vector2(u + ((w - R) + R * cos(a)), nais + R * sin(a)))
	if bas < nais - 0.001:
		o.append(Vector2(u + w, bas))
	return o

## Touffe d'herbe : quelques brins courbes
static func touffe() -> ArrayMesh:
	var g := RandomNumberGenerator.new()
	g.seed = 5
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	for i in 9:
		var a := g.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-d.z, 0, d.x)
		var b := d * g.randf_range(0.0, 0.12)
		var h := g.randf_range(0.16, 0.42)
		var l := g.randf_range(0.05, 0.24)
		var w := g.randf_range(0.007, 0.013)
		var p := [b, b + d * l * 0.3 + Vector3.UP * h * 0.6, b + d * l + Vector3.UP * h]
		for t in [[p[0] - s * w, p[0] + s * w, p[1] + s * w * 0.8, 0.0, 0.0, 0.6], [p[0] - s * w, p[1] + s * w * 0.8, p[1] - s * w * 0.8, 0.0, 0.6, 0.6], [p[1] - s * w * 0.8, p[1] + s * w * 0.8, p[2], 0.6, 0.6, 1.0]]:
			for k in 3:
				v.append(t[k])
				n.append((s.cross(Vector3.UP) + Vector3.UP).normalized())
				u.append(Vector2(0.5, t[3 + k]))
	var ar := []
	ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX] = v
	ar[Mesh.ARRAY_NORMAL] = n
	ar[Mesh.ARRAY_TEX_UV] = u
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	return am

static func herbes(pts: Array, sd: int, fin := 85.0) -> MultiMeshInstance3D:
	var g := RandomNumberGenerator.new()
	g.seed = sd
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = touffe()
	mm.instance_count = pts.size()
	for i in pts.size():
		var s := g.randf_range(0.6, 1.35)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, g.randf() * TAU).scaled(Vector3(s, s * g.randf_range(0.7, 1.2), s)), pts[i]))
		mm.set_instance_custom_data(i, Color(g.randf(), 0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.name = "herbes"
	mi.multimesh = mm
	mi.material_override = material_herbe()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = fin
	mi.visibility_range_end_margin = 10.0
	return mi
