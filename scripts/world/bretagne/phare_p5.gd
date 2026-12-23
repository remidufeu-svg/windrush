extends RefCounted
## Phare P5, ile du Port : grande tour ronde blanche de 48 m, pied en granit, galerie a machicoulis,
## lanterne verte, dans un petit enclos de granit. Origine = axe de la tour au niveau du sol,
## face principale vers -Z. Tout est modele ici (pierres, corbeaux, menuiseries).
## Usage : add_child(preload("res://scripts/world/bretagne/phare_p5.gd").build())

const FOOTPRINT := Vector2(18.0, 18.0)
const FOUNDATION := 4.0
const HEIGHT := 48.6
const FEU := Vector3(0.0, 43.35, 0.0)     # centre de l'optique, pour un halo ou un faisceau

const LOD1_FROM := 250.0
const LOD2_FROM := 900.0
const SHADOW_END := 300.0

const TEX := "res://assets/textures/bretagne/p5_"

# matieres (voir phare_p5.gdshader)
const GRANIT := 0
const ARDOISE := 1
const PEINT := 2
const CHAUX := 3
const LAQUE := 4
const VITRE := 5
const APPAREIL := 6
const FEU_K := 7
const MORTIER := 8

const C_GRANIT := Color(0.63, 0.59, 0.53)
const C_GRANIT_S := Color(0.54, 0.50, 0.45)
const C_BLANC := Color(0.915, 0.91, 0.89)
const C_CHAUX := Color(0.905, 0.895, 0.86)
const C_VERT := Color(0.24, 0.68, 0.39)
const C_VERT_S := Color(0.075, 0.30, 0.19)
const C_ARDOISE := Color(0.33, 0.36, 0.40)
const C_ZINC := Color(0.50, 0.53, 0.55)
const C_FER := Color(0.30, 0.32, 0.32)
const C_BOIS_B := Color(0.92, 0.92, 0.90)
const C_JOINT := Color(0.55, 0.52, 0.46)



# --------------------------------------------------------------------------- reperes

## Repere plan : u a droite, v vers le haut, d vers l'exterieur (vus de dehors).
class Plan extends RefCounted:
	var o: Vector3
	var r: Vector3
	var up: Vector3
	var nn: Vector3
	func _init(o_: Vector3, r_: Vector3, up_ := Vector3.UP) -> void:
		o = o_
		r = r_.normalized()
		up = up_.normalized()
		nn = r.cross(up).normalized()
	func p(u: float, v: float, d := 0.0) -> Vector3:
		return o + r * u + up * v + nn * d
	func n(_u: float, _v: float) -> Vector3:
		return nn
	func t(_u: float) -> Vector3:
		return r


## Repere cylindrique : u = longueur d'arc a rref, v = hauteur, profil (y, rayon) lineaire par morceaux.
class Tour extends RefCounted:
	var rref: float
	var prof: PackedVector2Array
	func _init(rref_: float, prof_: PackedVector2Array) -> void:
		rref = rref_
		prof = prof_
	func rad(y: float) -> float:
		for i in prof.size() - 1:
			if y <= prof[i + 1].x or i == prof.size() - 2:
				var a := prof[i]
				var b := prof[i + 1]
				return lerpf(a.y, b.y, clampf((y - a.x) / (b.x - a.x), 0.0, 1.0))
		return prof[0].y
	func p(u: float, v: float, d := 0.0) -> Vector3:
		var a := u / rref
		var q := rad(v) + d
		return Vector3(-sin(a) * q, v, -cos(a) * q)
	func n(u: float, _v: float) -> Vector3:
		var a := u / rref
		return Vector3(-sin(a), 0.03, -cos(a)).normalized()
	func t(u: float) -> Vector3:
		var a := u / rref
		return Vector3(-cos(a), 0.0, sin(a))


# --------------------------------------------------------------------------- maillage

class Mail extends RefCounted:
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var tg := PackedFloat32Array()
	var uv := PackedVector2Array()
	var u2 := PackedVector2Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var col := Color.WHITE
	var occ := 1.0
	var rnd := 0.5
	var rng := RandomNumberGenerator.new()

	func mat(k: int, teinte: Color, occ_ := 1.0, rnd_ := 0.5) -> void:
		col = Color(teinte.r, teinte.g, teinte.b, (float(k) + 0.5) / 10.0)
		occ = occ_
		rnd = rnd_

	func vary(teinte: Color, k: int, amp: float) -> void:
		var f := 1.0 + rng.randf_range(-amp, amp)
		var h := rng.randf_range(-amp, amp) * 0.22
		mat(k, Color(clampf(teinte.r * f + h, 0.0, 1.0), clampf(teinte.g * f, 0.0, 1.0), clampf(teinte.b * f - h, 0.0, 1.0)), 1.0, rng.randf())

	func add(p: Vector3, n: Vector3, t: Vector3, w: Vector2, o := -9.0) -> int:
		v.append(p)
		nn.append(n)
		tg.append(t.x)
		tg.append(t.y)
		tg.append(t.z)
		tg.append(1.0)
		uv.append(w)
		u2.append(Vector2(occ if o < -5.0 else o, rnd))
		c.append(col)
		return v.size() - 1

	## indices d'un quad donne bas gauche, bas droite, haut droite, haut gauche (vu de dehors)
	func qi(a: int, b: int, d: int, e: int) -> void:
		ix.append_array([a, e, d, a, d, b])

	## quad plat, normale et tangente deduites
	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, w := Vector2.ZERO, ob := -9.0, ot := -9.0) -> void:
		var t := (b - a)
		if t.length_squared() < 1e-8:
			t = d - e
		var lu := t.length()
		t = t.normalized()
		var n := (d - a).cross(e - b).normalized()
		var bt := n.cross(t)
		var i := add(a, n, t, w, ob)
		add(b, n, t, w + Vector2(lu, (b - a).dot(bt)), ob)
		add(d, n, t, w + Vector2((d - a).dot(t), (d - a).dot(bt)), ot)
		add(e, n, t, w + Vector2((e - a).dot(t), (e - a).dot(bt)), ot)
		qi(i, i + 1, i + 2, i + 3)

	func tri(a: Vector3, b: Vector3, d: Vector3, w := Vector2.ZERO) -> void:
		var t := (b - a).normalized()
		var n := t.cross(d - a).normalized()
		var bt := n.cross(t)
		var i := add(a, n, t, w)
		add(b, n, t, w + Vector2((b - a).length(), 0.0))
		add(d, n, t, w + Vector2((d - a).dot(t), (d - a).dot(bt)))
		ix.append_array([i, i + 2, i + 1])

	## pierre taillee : face, chanfrein casse, flancs. b = chanfrein, jit = irregularite
	func pierre(f, u0: float, u1: float, v0: float, v1: float, d0: float, d1: float, b := 0.025, jit := 0.0) -> void:
		if u1 - u0 < 0.05 or v1 - v0 < 0.03:
			return
		b = minf(b, minf(u1 - u0, v1 - v0) * 0.3)
		var us := [u0, u1, u1, u0]
		var vs := [v0, v0, v1, v1]
		var su := [1.0, -1.0, -1.0, 1.0]
		var sv := [1.0, 1.0, -1.0, -1.0]
		var i0 := v.size()
		var tu: Vector3 = f.t((u0 + u1) * 0.5)
		for i in 4:
			var ju := rng.randf_range(0.0, jit)
			var jv := rng.randf_range(0.0, jit)
			var uu: float = us[i] + su[i] * (b + ju)
			var vv: float = vs[i] + sv[i] * (b + jv)
			var n: Vector3 = f.n(uu, vv)
			add(f.p(uu, vv, d1 + rng.randf_range(-jit, jit) * 0.5), n, tu, Vector2(uu, vv))
		var hs := maxf(d0, d1 - b)
		if hs - d0 < 0.036:
			hs = d0         # pierre peu saillante : le chanfrein descend jusqu'au fond, pas de flancs
		for i in 4:
			var n: Vector3 = f.n(us[i], vs[i])
			var bt := n.cross(tu)
			var out: Vector3 = (n * 0.55 - tu * su[i] * 0.6 - bt * sv[i] * 0.6).normalized()
			add(f.p(us[i], vs[i], hs), out, tu, Vector2(us[i], vs[i]), occ * 0.55 if hs - d0 < 0.02 else occ * 0.9)
		qi(i0, i0 + 1, i0 + 2, i0 + 3)
		for i in 4:
			var j := (i + 1) % 4
			qi(i0 + 4 + i, i0 + 4 + j, i0 + j, i0 + i)
		if hs - d0 > 0.02:
			flancs(f, u0, u1, v0, v1, d0, hs, 0.6)

	func flancs(f, u0: float, u1: float, v0: float, v1: float, d0: float, d1: float, ob := 1.0) -> void:
		var w := Vector2(u0 + d0, v0)
		quad(f.p(u0, v0, d0), f.p(u1, v0, d0), f.p(u1, v0, d1), f.p(u0, v0, d1), w, occ * ob * 0.7, occ * 0.8)
		quad(f.p(u1, v1, d0), f.p(u0, v1, d0), f.p(u0, v1, d1), f.p(u1, v1, d1), w, occ * ob, occ)
		quad(f.p(u1, v0, d0), f.p(u1, v1, d0), f.p(u1, v1, d1), f.p(u1, v0, d1), w, occ * ob, occ)
		quad(f.p(u0, v1, d0), f.p(u0, v0, d0), f.p(u0, v0, d1), f.p(u0, v1, d1), w, occ * ob, occ)

	## boite a aretes vives, sans dos
	func boite(f, u0: float, u1: float, v0: float, v1: float, d0: float, d1: float) -> void:
		quad(f.p(u0, v0, d1), f.p(u1, v0, d1), f.p(u1, v1, d1), f.p(u0, v1, d1), Vector2(u0, v0))
		flancs(f, u0, u1, v0, v1, d0, d1)

	## revolution autour de l'axe (cx, cz). prof = (rayon, y) de bas en haut ; facettes vives entre segments
	## sauf si lisse. a0..a1 en radians, 0 = -Z, + vers -X. dedans = face tournee vers l'axe.
	func tour(prof: PackedVector2Array, segs: int, a0 := 0.0, a1 := TAU, lisse := false, dedans := false, cx := 0.0, cz := 0.0, occs := PackedFloat32Array()) -> void:
		var cum := 0.0
		var np := prof.size()
		for s in np - 1:
			var p0 := prof[s]
			var p1 := prof[s + 1]
			var l := p0.distance_to(p1)
			if l < 1e-5:
				continue
			var n0 := _npr(prof, s, s, lisse)
			var n1 := _npr(prof, s, s + 1, lisse)
			var rr := maxf(p0.x, p1.x)
			var i0 := v.size()
			var sg := -1.0 if dedans else 1.0
			for k in segs + 1:
				var a := lerpf(a0, a1, float(k) / segs)
				var dir := Vector3(-sin(a), 0.0, -cos(a))
				var t := Vector3(-cos(a), 0.0, sin(a)) * sg
				var w := a * rr
				add(Vector3(cx, p0.y, cz) + dir * p0.x, (dir * n0.x + Vector3.UP * n0.y) * sg, t, Vector2(w * sg, cum), occs[s] if occs.size() > s else -9.0)
				add(Vector3(cx, p1.y, cz) + dir * p1.x, (dir * n1.x + Vector3.UP * n1.y) * sg, t, Vector2(w * sg, cum + l), occs[s + 1] if occs.size() > s + 1 else -9.0)
			for k in segs:
				var q := i0 + k * 2
				if dedans:
					qi(q + 2, q, q + 1, q + 3)
				else:
					qi(q, q + 2, q + 3, q + 1)
			cum += l

	func _npr(prof: PackedVector2Array, s: int, i: int, lisse: bool) -> Vector2:
		var d := prof[s + 1] - prof[s]
		var n := Vector2(d.y, -d.x).normalized()
		if lisse:
			if i == s and s > 0:
				var e := prof[s] - prof[s - 1]
				n = (n + Vector2(e.y, -e.x).normalized()).normalized()
			elif i == s + 1 and s + 2 < prof.size():
				var e := prof[s + 2] - prof[s + 1]
				n = (n + Vector2(e.y, -e.x).normalized()).normalized()
		return n

	func tube(a: Vector3, b: Vector3, r: float, cotes := 5) -> void:
		var ax := (b - a).normalized()
		var s := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
		var q := ax.cross(s)
		var i0 := v.size()
		var l := a.distance_to(b)
		for k in cotes + 1:
			var g := TAU * k / cotes
			var d := s * cos(g) + q * sin(g)
			var t := ax.cross(d)
			add(a + d * r, d, t, Vector2(g * r, 0.0))
			add(b + d * r, d, t, Vector2(g * r, l))
		for k in cotes:
			var i := i0 + k * 2
			qi(i, i + 2, i + 3, i + 1)

	func ligne(pts: PackedVector3Array, r: float, cotes := 5) -> void:
		for i in pts.size() - 1:
			tube(pts[i], pts[i + 1], r, cotes)

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = nn
		a[Mesh.ARRAY_TANGENT] = tg
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = u2
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = ix
		return a


# --------------------------------------------------------------------------- API

static func build(seed := 0, avec_enclos := true) -> Node3D:
	var root := Node3D.new()
	root.name = "PhareP5"
	var mat := material()
	var plante := ShaderMaterial.new()
	plante.shader = load("res://shaders/phare_p5_plante.gdshader")
	var verre := StandardMaterial3D.new()
	verre.albedo_color = Color(0.62, 0.78, 0.72, 0.16)
	verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	verre.roughness = 0.04
	verre.metallic_specular = 0.8
	for lod in 3:
		var tour := Mail.new()
		tour.rng.seed = 5005 + seed
		_tour(tour, lod)
		var enclos := Mail.new()
		enclos.rng.seed = 7007 + seed
		if avec_enclos and lod < 2:
			_enclos(enclos, lod)
		var a := 0.0 if lod == 0 else (LOD1_FROM if lod == 1 else LOD2_FROM)
		var b := LOD1_FROM if lod == 0 else (LOD2_FROM if lod == 1 else 0.0)
		if lod == 0:
			_mi(root, "Tour0", tour, mat, a, b)
			if avec_enclos:
				_mi(root, "Enclos0", enclos, mat, a, b)
			var g := Mail.new()
			_verre(g)
			_mi(root, "Verre0", g, verre, a, b).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var pl := Mail.new()
			pl.rng.seed = 909 + seed
			_plantes(pl, avec_enclos)
			_mi(root, "Plantes0", pl, plante, 0.0, 140.0)
		else:
			# un seul maillage par LOD : meme origine de distance pour tout le lieu
			_fusion(tour, enclos)
			var m := _mi(root, "Lieu%d" % lod, tour, mat, a, b)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod == 1:
				var s := MeshInstance3D.new()
				s.name = "Ombre1"
				s.mesh = m.mesh
				s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				_portee(s, LOD1_FROM, SHADOW_END)
				root.add_child(s)
	var feu := Marker3D.new()
	feu.name = "Feu"
	feu.position = FEU
	root.add_child(feu)
	return root


static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/phare_p5.gdshader")
	for k in ["granit", "pierre_n", "enduit_n", "taches"]:
		m.set_shader_parameter("p5_" + k, load(TEX + k + ".jpg"))
	return m


## [a, b, demi_largeur, dessus, message], repere local (x, z)
static func obstacles() -> Array:
	return [
		[Vector2(0, -0.1), Vector2(0, 0.1), 3.95, HEIGHT, "Touché le phare"],
		[Vector2(-8.0, -9.0), Vector2(-1.4, -9.0), 0.35, 1.3, "Touché le muret"],
		[Vector2(1.4, -9.0), Vector2(8.0, -9.0), 0.35, 1.3, "Touché le muret"],
		[Vector2(-8.0, -9.0), Vector2(-8.0, 7.0), 0.35, 1.3, "Touché le muret"],
		[Vector2(8.0, -9.0), Vector2(8.0, 7.0), 0.35, 1.3, "Touché le muret"],
		[Vector2(-8.0, 7.0), Vector2(8.0, 7.0), 0.35, 1.3, "Touché le muret"],
	]


static func _portee(m: GeometryInstance3D, a: float, b: float) -> void:
	m.visibility_range_begin = a
	m.visibility_range_end = b
	m.visibility_range_begin_margin = 0.0
	m.visibility_range_end_margin = 0.0


static func _mi(root: Node3D, nom: String, g: Mail, mat: Material, a: float, b: float) -> MeshInstance3D:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, g.arrays())
	am.surface_set_material(0, mat)
	# meme boite pour toutes les pieces : elles basculent de LOD ensemble
	am.custom_aabb = AABB(Vector3(-9.0, -FOUNDATION, -11.0), Vector3(18.0, HEIGHT + FOUNDATION + 1.0, 20.0))
	var m := MeshInstance3D.new()
	m.name = nom
	m.mesh = am
	_portee(m, a, b)
	root.add_child(m)
	return m


static func _fusion(a: Mail, b: Mail) -> void:
	var n := a.v.size()
	a.v.append_array(b.v)
	a.nn.append_array(b.nn)
	a.tg.append_array(b.tg)
	a.uv.append_array(b.uv)
	a.u2.append_array(b.u2)
	a.c.append_array(b.c)
	for i in b.ix:
		a.ix.append(i + n)


# --------------------------------------------------------------------------- tour

const Y_BASE := 11.1      # haut du pied en granit
const Y_FUT := 11.75      # debut du fut blanc
const Y_CORB := 38.75     # bas des corbeaux
const Y_SOL := 41.15      # sol de la galerie
const Y_VERT := 44.35     # haut du cylindre vert
const R_VERT := 1.72
const PORTE_A := 0.29     # demi angle du portail dans le pied
const VITRAGE := 1.25     # demi angle du vitrage cote large

static func _prof_pied() -> PackedVector2Array:
	return PackedVector2Array([Vector2(0.0, 3.78), Vector2(3.0, 3.56), Vector2(7.0, 3.33), Vector2(Y_BASE, 3.18)])

static func _prof_fut() -> PackedVector2Array:
	return PackedVector2Array([Vector2(Y_FUT, 2.94), Vector2(20.0, 2.68), Vector2(30.0, 2.44), Vector2(Y_CORB + 1.6, 2.28)])


static func _tour(g: Mail, lod: int) -> void:
	var rng := g.rng
	var segs: int = [52, 28, 12][lod]
	var pied := Tour.new(3.5, _prof_pied())
	var fut := Tour.new(2.6, _prof_fut())
	# fondation
	g.mat(APPAREIL, C_GRANIT_S)
	g.tour(PackedVector2Array([Vector2(4.15, -FOUNDATION), Vector2(4.05, 0.06)]), segs)
	g.tour(PackedVector2Array([Vector2(4.05, 0.06), Vector2(3.6, 0.1)]), segs)
	# pied en granit
	if lod == 0:
		g.mat(MORTIER, C_JOINT, 0.55)
		var pr := PackedVector2Array()
		for y in [3.2, 5.0, 7.0, 9.0, Y_BASE]:
			pr.append(Vector2(pied.rad(y) - 0.045, y))
		g.tour(pr, segs, 0.0, TAU, true)
		g.tour(PackedVector2Array([Vector2(pied.rad(0.0) - 0.045, 0.0), Vector2(pied.rad(3.2) - 0.045, 3.2)]), segs, PORTE_A * 0.8, TAU - PORTE_A * 0.8, true)
		var y := 0.0
		var row := 0
		var circ := TAU * 3.5
		while y < Y_BASE - 0.05:
			var h := 0.52 if row < 2 else 0.375 + 0.05 * float((row * 7) % 3) * 0.5
			if y + h > Y_BASE - 0.2:
				h = Y_BASE - y
			var saillie := 0.13 if row < 2 else 0.0
			var u := rng.randf() * 0.5
			var fin := u + circ
			while u < fin - 0.01:
				var l := rng.randf_range(0.62, 1.12)
				if fin - u - l < 0.45:
					l = fin - u
				var morceaux := [[u, u + l]]
				if y < 3.2:
					# coupe contre le portail
					var pa := PORTE_A * 3.5
					morceaux = []
					for c in [0.0, circ]:
						if u + l > c - pa and u < c + pa:
							if u < c - pa:
								morceaux.append([u, c - pa])
							if u + l > c + pa:
								morceaux.append([c + pa, u + l])
							break
					if morceaux.is_empty() and not _touche(u, u + l, pa, circ):
						morceaux = [[u, u + l]]
				for m in morceaux:
					g.vary(C_GRANIT, GRANIT, 0.17)
					g.pierre(pied, m[0] + 0.006, m[1] - 0.006, y + 0.007, y + h - 0.007, saillie - 0.042, saillie + rng.randf_range(-0.012, 0.022), 0.026, 0.014)
				u += l
			y += h
			row += 1
	else:
		g.mat(APPAREIL, C_GRANIT)
		var pr := PackedVector2Array([Vector2(3.9, 0.06), Vector2(3.88, 1.04), Vector2(3.72, 1.05)])
		for y in ([3.0, 7.0, Y_BASE] if lod == 1 else [Y_BASE]):
			pr.append(Vector2(pied.rad(y), y))
		g.tour(pr, segs)
	# tore et doucine
	g.mat(GRANIT, C_GRANIT_S, 0.95)
	if lod == 0:
		var tore := PackedVector2Array([Vector2(3.14, Y_BASE), Vector2(3.30, Y_BASE + 0.04), Vector2(3.30, Y_BASE + 0.12)])
		for i in 7:
			var a := -PI * 0.5 + PI * i / 6.0
			tore.append(Vector2(3.28 + cos(a) * 0.17, Y_BASE + 0.31 + sin(a) * 0.17))
		tore.append(Vector2(3.16, Y_BASE + 0.5))
		tore.append(Vector2(2.93, Y_FUT + 0.02))
		_anneau(g, tore, 20, 3, 0.012)
	else:
		g.tour(PackedVector2Array([Vector2(3.18, Y_BASE), Vector2(3.42, Y_BASE + 0.2), Vector2(3.4, Y_BASE + 0.45), Vector2(2.9, Y_FUT + 0.02)]), segs)
	_fut(g, fut, segs, lod)
	if lod == 0:
		_portail(g)
		# descente de paratonnerre et ses colliers
		g.mat(LAQUE, C_ZINC.darkened(0.25), 0.9)
		var ua := 0.9 * 2.6
		var prev := fut.p(ua, Y_FUT, 0.05)
		for i in range(1, 13):
			var yy := lerpf(Y_FUT, Y_CORB + 0.1, i / 12.0)
			var q := fut.p(ua, yy, 0.05)
			g.tube(prev, q, 0.018, 4)
			g.boite(Plan.new(fut.p(ua, yy - 0.5, 0.0), fut.t(ua)), -0.05, 0.05, -0.02, 0.02, 0.0, 0.08)
			prev = q
	_galerie(g, lod, segs)
	_lanterne(g, lod)


static func _touche(a: float, b: float, pa: float, circ: float) -> bool:
	for c in [0.0, circ]:
		if b > c - pa and a < c + pa:
			return true
	return false


## anneau mouluré en pierres separees par un joint fin
static func _anneau(g: Mail, prof: PackedVector2Array, pierres: int, sub: int, joint := 0.01) -> void:
	var c := g.col
	var o := g.occ
	for i in pierres:
		var a := TAU * i / pierres
		var b := TAU * (i + 1) / pierres
		var f := 1.0 + g.rng.randf_range(-0.12, 0.1)
		g.col = Color(c.r * f, c.g * f, c.b * f, c.a)
		g.rnd = g.rng.randf()
		var jj := joint / prof[0].x
		var dr := g.rng.randf_range(-0.006, 0.006)
		var q := prof.duplicate()
		for k in q.size():
			q[k].x += dr
		g.tour(q, sub, a + jj, b - jj)
		# fond du joint
		g.col = Color(0.40, 0.37, 0.33, (float(MORTIER) + 0.5) / 10.0)
		g.occ = 0.35
		for k in q.size():
			q[k].x -= 0.02
		g.tour(q, 1, b - jj * 4.0, b + jj * 4.0)
		g.occ = o
	g.col = c


static func _fut(g: Mail, fut: Tour, segs: int, lod: int) -> void:
	var fen := []        # [segment central, bas, haut]
	var da := TAU / segs
	if lod == 0:
		for y in [15.2, 21.4, 27.6, 33.8]:
			fen.append([0, y, y + 1.25])
		for y in [18.3, 24.5, 30.7, 36.0]:
			fen.append([segs / 2, y, y + 1.25])
		for y in [16.6, 29.2]:
			fen.append([segs * 3 / 4, y, y + 1.25])
	var ys := PackedFloat32Array()
	var haut := Y_CORB + 1.6
	var n: int = [7, 5, 2][lod]
	for i in n + 1:
		ys.append(lerpf(Y_FUT, haut, float(i) / n))
	for f in fen:
		ys.append(f[1])
		ys.append(f[2])
		ys.append(f[1] - 1.6)
	ys.sort()
	g.mat(PEINT, C_BLANC)
	var cum := PackedInt32Array()
	for y in ys:
		cum.append(g.v.size())
		for k in segs + 1:
			var a := da * k
			var u := a * 2.6
			var occ := 1.0 - 0.35 * smoothstep(Y_CORB - 1.4, Y_CORB + 0.3, y)
			for f in fen:
				var dk := mini(absi(k - f[0]), absi(k - segs - f[0]))
				if dk <= 1 and y <= f[1] + 0.01 and y > f[1] - 1.5:
					occ = minf(occ, 0.72)
			g.add(fut.p(u, y), fut.n(u, y), fut.t(u), Vector2(u, y), occ)
	for i in ys.size() - 1:
		if ys[i + 1] - ys[i] < 0.001:
			continue
		var ym := (ys[i] + ys[i + 1]) * 0.5
		for k in segs:
			var trou := false
			for f in fen:
				if ym > f[1] and ym < f[2] and (posmod(k - f[0], segs) == 0 or posmod(k + 1 - f[0], segs) == 0):
					trou = true
			if not trou:
				g.qi(cum[i] + k, cum[i] + k + 1, cum[i + 1] + k + 1, cum[i + 1] + k)
	# fenetres du fut : ebrasement, encadrement de granit, chassis
	for f in fen:
		var a: float = da * f[0]
		var ym: float = (f[1] + f[2]) * 0.5
		var r := fut.rad(ym)
		var w := r * sin(da)
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var pl := Plan.new(dir * r * cos(da) + Vector3(0, f[1], 0), Vector3(-cos(a), 0, sin(a)))
		var h: float = f[2] - f[1]
		g.mat(PEINT, C_BLANC.darkened(0.08), 0.6)
		_ebrasement(g, pl, -w, w, 0.0, h, 0.38, 0.06)
		for j in 4:
			var s := j * h / 4.0
			var ext := 0.2 if j % 2 == 0 else 0.13
			for sg in [-1.0, 1.0]:
				g.vary(C_GRANIT, GRANIT, 0.12)
				var u0: float = -w - ext if sg < 0.0 else w
				g.pierre(pl, u0, u0 + ext, s + 0.004, s + h / 4.0 - 0.004, -0.1, 0.075, 0.02, 0.006)
		g.vary(C_GRANIT, GRANIT, 0.1)
		g.pierre(pl, -w - 0.24, w + 0.24, h, h + 0.27, -0.1, 0.09, 0.022, 0.006)
		g.vary(C_GRANIT, GRANIT, 0.1)
		g.pierre(pl, -w - 0.26, w + 0.26, -0.19, 0.0, -0.12, 0.17, 0.022, 0.006)
		_chassis(g, pl, -w, w, 0.0, h, 0.3, 1, 3, C_BOIS_B)
	if lod == 1:
		# portail simplifie
		var pp := Plan.new(Vector3(0, 0, -3.72), Vector3(-1, 0, 0))
		g.mat(GRANIT, C_GRANIT)
		g.boite(pp, -1.2, 1.2, 0.0, 3.5, -0.5, 0.24)
		g.boite(pp, -1.7, 1.7, -0.3, 0.45, -0.3, 1.0)
		g.tri(pp.p(-1.38, 3.5, 0.4), pp.p(1.38, 3.5, 0.4), pp.p(0, 4.2, 0.4))
		g.mat(LAQUE, C_VERT_S, 0.8)
		g.quad(pp.p(-0.72, 0.5, 0.26), pp.p(0.72, 0.5, 0.26), pp.p(0.72, 2.9, 0.26), pp.p(-0.72, 2.9, 0.26))
		for y in [15.2, 21.4, 27.6, 33.8]:
			for s in 2:
				var pl := Plan.new(Vector3(0, y, (-1.0 if s == 0 else 1.0) * (fut.rad(y + 0.6) + 0.01)), Vector3(-1 if s == 0 else 1, 0, 0))
				g.mat(GRANIT, C_GRANIT)
				g.quad(pl.p(-0.5, -0.19, 0.03), pl.p(0.5, -0.19, 0.03), pl.p(0.5, 1.5, 0.05), pl.p(-0.5, 1.5, 0.05))
				g.mat(VITRE, Color.BLACK, 1.0, 0.1)
				g.quad(pl.p(-0.27, 0, 0.06), pl.p(0.27, 0, 0.06), pl.p(0.27, 1.25, 0.08), pl.p(-0.27, 1.25, 0.08))


static func _ebrasement(g: Mail, pl, u0: float, u1: float, v0: float, v1: float, prof: float, av := 0.0) -> void:
	g.quad(pl.p(u0, v0, av), pl.p(u1, v0, av), pl.p(u1, v0, -prof), pl.p(u0, v0, -prof), Vector2.ZERO, 0.9, 0.5)
	g.quad(pl.p(u0, v1, -prof), pl.p(u1, v1, -prof), pl.p(u1, v1, av), pl.p(u0, v1, av), Vector2.ZERO, 0.4, 0.7)
	g.quad(pl.p(u0, v0, av), pl.p(u0, v0, -prof), pl.p(u0, v1, -prof), pl.p(u0, v1, av), Vector2.ZERO, 0.7, 0.6)
	g.quad(pl.p(u1, v0, -prof), pl.p(u1, v0, av), pl.p(u1, v1, av), pl.p(u1, v1, -prof), Vector2.ZERO, 0.7, 0.6)


## menuiserie : dormant, vitrage, petits bois
static func _chassis(g: Mail, pl, u0: float, u1: float, v0: float, v1: float, prof: float, cols: int, rows: int, teinte: Color) -> void:
	var z := -prof
	g.mat(VITRE, Color.BLACK, 0.9, g.rng.randf())
	g.quad(pl.p(u0, v0, z), pl.p(u1, v0, z), pl.p(u1, v1, z), pl.p(u0, v1, z))
	g.mat(LAQUE, teinte, 0.9, g.rng.randf())
	var e := 0.065
	g.boite(pl, u0, u1, v0, v0 + e + 0.02, z, z + 0.06)
	g.boite(pl, u0, u1, v1 - e, v1, z, z + 0.06)
	g.boite(pl, u0, u0 + e, v0, v1, z, z + 0.058)
	g.boite(pl, u1 - e, u1, v0, v1, z, z + 0.058)
	for i in range(1, cols):
		var u := lerpf(u0, u1, float(i) / cols)
		var l := 0.05 if cols == 2 else 0.018
		g.boite(pl, u - l, u + l, v0, v1, z, z + 0.05)
	for j in range(1, rows):
		var vv := lerpf(v0, v1, float(j) / rows)
		g.boite(pl, u0, u1, vv - 0.014, vv + 0.014, z, z + 0.035)


static func _portail(g: Mail) -> void:
	var pl := Plan.new(Vector3(0, 0, -3.72), Vector3(-1, 0, 0))
	var y0 := 0.51
	# marches
	for i in 3:
		var q := 1.75 - i * 0.18
		var pr := 1.42 - i * 0.37
		for s in 3:
			var a := lerpf(-q, q, s / 3.0)
			var b := lerpf(-q, q, (s + 1) / 3.0)
			g.vary(C_GRANIT, GRANIT, 0.1)
			g.pierre(pl, a + 0.004, b - 0.004, i * 0.17 - (0.4 if i == 0 else 0.0), (i + 1) * 0.17, -0.3, pr, 0.02, 0.008)
	# pilastres : assises alternees, base et chapiteau
	for sg in [-1.0, 1.0]:
		var u0 := -1.18 if sg < 0.0 else 0.72
		for j in 6:
			var h := 2.35 / 6.0
			g.vary(C_GRANIT, GRANIT, 0.12)
			var ex := 0.05 if j == 0 else 0.0
			g.pierre(pl, u0 - ex, u0 + 0.46 + ex, y0 + j * h + 0.004, y0 + (j + 1) * h - 0.004, -0.55, 0.24 + ex, 0.022, 0.006)
		g.vary(C_GRANIT, GRANIT, 0.08)
		g.pierre(pl, u0 - 0.06, u0 + 0.52, y0 + 2.35, y0 + 2.5, -0.55, 0.32, 0.03, 0.004)
	# entablement en trois claveaux, corniche, fronton
	for t in [[-1.18, -0.36], [-0.36, 0.36], [0.36, 1.18]]:
		g.vary(C_GRANIT, GRANIT, 0.09)
		var cle := 0.05 if t[0] == -0.36 else 0.0
		g.pierre(pl, t[0] + 0.004, t[1] - 0.004, y0 + 2.5 - cle, y0 + 2.92, -0.55, 0.24 + cle, 0.022, 0.005)
	g.vary(C_GRANIT_S, GRANIT, 0.05)
	g.pierre(pl, -1.36, 1.36, y0 + 2.92, y0 + 3.05, -0.55, 0.42, 0.035, 0.004)
	g.vary(C_GRANIT, GRANIT, 0.05)
	var b := y0 + 3.05
	var s := b + 0.62
	g.tri(pl.p(-1.2, b, 0.22), pl.p(1.2, b, 0.22), pl.p(0, s - 0.06, 0.22))
	for sg in [-1.0, 1.0]:
		# rampants du fronton
		var a: Vector3 = pl.p(1.38 * sg, b, 0.0)
		var c: Vector3 = pl.p(0.0, s, 0.0)
		var rr := (c - a) if sg < 0.0 else (a - c)
		var rp := Plan.new(a if sg < 0.0 else c, rr, pl.nn.cross(rr.normalized()))
		g.vary(C_GRANIT_S, GRANIT, 0.06)
		g.pierre(rp, 0.0, rr.length(), 0.0, 0.14, -0.55, 0.42, 0.03, 0.004)
	# porte a panneaux, imposte vitree
	g.mat(GRANIT, C_GRANIT_S, 0.55)
	_ebrasement(g, pl, -0.72, 0.72, y0, y0 + 2.5, 0.5)
	g.mat(LAQUE, C_VERT_S, 0.85, 0.3)
	g.quad(pl.p(-0.72, y0, -0.45), pl.p(0.72, y0, -0.45), pl.p(0.72, y0 + 2.0, -0.45), pl.p(-0.72, y0 + 2.0, -0.45))
	for sg in [-1.0, 1.0]:
		var u0 := -0.68 if sg < 0.0 else 0.03
		for p in [[0.1, 0.72], [0.82, 1.18], [1.28, 1.92]]:
			g.mat(LAQUE, C_VERT_S.lightened(0.05), 0.9, 0.6)
			g.pierre(pl, u0 + 0.09, u0 + 0.56, y0 + p[0], y0 + p[1], -0.45, -0.40, 0.03)
	g.boite(pl, -0.03, 0.03, y0, y0 + 2.0, -0.45, -0.385)
	g.mat(LAQUE, C_BOIS_B, 0.85)
	g.boite(pl, -0.72, 0.72, y0 + 2.0, y0 + 2.08, -0.47, -0.36)
	_chassis(g, pl, -0.72, 0.72, y0 + 2.08, y0 + 2.5, 0.45, 4, 1, C_BOIS_B)
	g.mat(LAQUE, Color(0.62, 0.5, 0.24), 1.0)
	g.tube(pl.p(0.12, y0 + 1.02, -0.45), pl.p(0.12, y0 + 1.02, -0.34), 0.035, 6)
	g.tube(pl.p(0.12, y0 + 1.02, -0.34), pl.p(0.24, y0 + 1.0, -0.34), 0.016, 5)


static func _galerie(g: Mail, lod: int, segs: int) -> void:
	var nb := 16
	var yb := Y_CORB
	var rf := 2.31
	if lod < 2:
		# tambour de granit derriere les corbeaux
		g.mat(APPAREIL, C_GRANIT_S, 0.6)
		g.tour(PackedVector2Array([Vector2(rf + 0.05, yb + 0.62), Vector2(rf + 0.05, yb + 1.45)]), segs)
	for i in (nb if lod < 2 else 0):
		var a := TAU * (i + 0.5) / nb
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var pl := Plan.new(dir * rf + Vector3(0, yb, 0), Vector3(-cos(a), 0, sin(a)))
		# corbeau : trois assises en encorbellement a nez arrondi
		var et := [[0.0, 0.42, 0.20], [0.42, 0.84, 0.42], [0.84, 1.30, 0.66]]
		if lod == 1:
			g.mat(GRANIT, C_GRANIT)
			g.quad(pl.p(-0.17, 0, 0.1), pl.p(0.17, 0, 0.1), pl.p(0.17, 1.3, 0.66), pl.p(-0.17, 1.3, 0.66))
			for sg in [-1.0, 1.0]:
				var aa: Vector3 = pl.p(0.17 * sg, 0, 0)
				var bb: Vector3 = pl.p(0.17 * sg, 1.3, 0.66)
				var cc: Vector3 = pl.p(0.17 * sg, 1.3, 0)
				if sg > 0.0:
					g.tri(aa, cc, bb)
				else:
					g.tri(aa, bb, cc)
			continue
		for e in et:
			g.vary(C_GRANIT, GRANIT, 0.13)
			_nez(g, pl, 0.175, e[0] + 0.004, e[1] - 0.004, e[2])
		# petit linteau entre deux corbeaux
		var a2 := TAU * (i + 1.0) / nb
		var pm := Plan.new(Vector3(-sin(a2), 0, -cos(a2)) * rf * cos(PI / nb) + Vector3(0, yb, 0), Vector3(-cos(a2), 0, sin(a2)))
		g.vary(C_GRANIT_S, GRANIT, 0.1)
		g.pierre(pm, -0.42, 0.42, 1.02, 1.3, -0.1, 0.5, 0.03, 0.006)
	var y := yb + 1.3
	g.mat(GRANIT, C_GRANIT, 1.0)
	var corn := PackedVector2Array([Vector2(2.5, y), Vector2(3.02, y), Vector2(3.02, y + 0.24), Vector2(3.08, y + 0.28), Vector2(3.12, y + 0.36), Vector2(3.20, y + 0.44),
		Vector2(3.34, y + 0.50), Vector2(3.36, y + 0.70), Vector2(3.28, y + 0.76), Vector2(3.02, y + 0.80), Vector2(2.98, y + 0.9)])
	if lod == 0:
		_anneau(g, corn, 16, 3, 0.01)
	elif lod == 1:
		g.tour(PackedVector2Array([Vector2(2.4, y), Vector2(3.02, y), Vector2(3.05, y + 0.3), Vector2(3.35, y + 0.5), Vector2(3.35, y + 0.72), Vector2(3.0, y + 0.8)]), segs)
	else:
		g.tour(PackedVector2Array([Vector2(2.3, yb), Vector2(3.0, y), Vector2(3.35, y + 0.6), Vector2(3.0, y + 0.8), Vector2(3.0, y + 2.0), Vector2(1.7, y + 2.0)]), segs)
		return
	# parapet : dalles et pilastres qui depassent
	var yp := y + 0.8
	var hp := 1.18
	if lod == 1:
		g.tour(PackedVector2Array([Vector2(2.92, yp), Vector2(2.92, yp + hp), Vector2(2.68, yp + hp)]), segs)
		g.tour(PackedVector2Array([Vector2(2.68, yp), Vector2(2.68, yp + hp)]), segs, 0.0, TAU, false, true)
	else:
		for i in nb:
			var a := TAU * i / nb
			var b := TAU * (i + 1) / nb
			var j := 0.066
			g.vary(C_GRANIT, GRANIT, 0.12)
			g.tour(PackedVector2Array([Vector2(2.93, yp), Vector2(2.93, yp + 0.16), Vector2(2.87, yp + 0.18), Vector2(2.87, yp + hp - 0.16), Vector2(2.94, yp + hp - 0.13), Vector2(2.94, yp + hp - 0.02), Vector2(2.92, yp + hp), Vector2(2.67, yp + hp)]), 3, a + j * 0.5, b - j * 0.5, false, false, 0, 0, PackedFloat32Array([0.7, 0.8, 0.75, 0.9]))
			g.tour(PackedVector2Array([Vector2(2.67, yp), Vector2(2.67, yp + hp)]), 3, a, b, false, true)
			var pl := Plan.new(Vector3(-sin(a), 0, -cos(a)) * 2.67 + Vector3(0, yp, 0), Vector3(-cos(a), 0, sin(a)))
			g.vary(C_GRANIT, GRANIT, 0.14)
			g.pierre(pl, -0.13, 0.13, 0.0, hp + 0.09, -0.05, 0.36, 0.025, 0.006)
	g.mat(APPAREIL, C_GRANIT_S, 0.8)
	g.tour(PackedVector2Array([Vector2(2.7, Y_SOL), Vector2(1.6, Y_SOL + 0.04)]), segs)


## assise de corbeau : profil a nez arrondi extrude sur la largeur
static func _nez(g: Mail, pl, l: float, v0: float, v1: float, d: float) -> void:
	var pr := PackedVector2Array()       # (d, v)
	var r := minf(v1 - v0, d) * 0.6
	for i in 5:
		var a := -PI * 0.5 + PI * 0.5 * i / 4.0
		pr.append(Vector2(d - r + cos(a) * r, v0 + r + sin(a) * r))
	pr.append(Vector2(d, v1))
	var i0 := g.v.size()
	for i in pr.size():
		var a := -PI * 0.5 + PI * 0.5 * minf(i, 4) / 4.0
		var n: Vector3 = (pl.nn * cos(a) + pl.up * sin(a)).normalized()
		for s in [-l, l]:
			g.add(pl.p(s, pr[i].y, pr[i].x), n, pl.r, Vector2(s, pr[i].y + pr[i].x), 0.6 if i < 2 else 1.0)
	for i in pr.size() - 1:
		g.qi(i0 + i * 2, i0 + i * 2 + 1, i0 + i * 2 + 3, i0 + i * 2 + 2)
	g.quad(pl.p(-l, v0, -0.1), pl.p(l, v0, -0.1), pl.p(l, v0, d - r), pl.p(-l, v0, d - r), Vector2.ZERO, 0.3, 0.5)
	for s in [-1.0, 1.0]:
		var c := g.add(pl.p(l * s, v1, -0.1), pl.r * s, -pl.nn * s, Vector2(0, v1), 0.6)
		var k0 := g.add(pl.p(l * s, v0, -0.1), pl.r * s, -pl.nn * s, Vector2(0, v0), 0.5)
		var pv := k0
		for i in pr.size():
			var q := g.add(pl.p(l * s, pr[i].y, pr[i].x), pl.r * s, -pl.nn * s, Vector2(-pr[i].x * s, pr[i].y), 0.9)
			if s > 0.0:
				g.ix.append_array([c, q, pv])
			else:
				g.ix.append_array([c, pv, q])
			pv = q


static func _lanterne(g: Mail, lod: int) -> void:
	var y0 := Y_SOL
	var segs: int = [40, 20, 10][lod]
	var yv := 42.35        # allege du vitrage
	var yh := 44.05
	g.mat(LAQUE, C_VERT, 1.0, 0.4)
	if lod == 2:
		g.tour(PackedVector2Array([Vector2(R_VERT, y0), Vector2(R_VERT, Y_VERT)]), segs)
	else:
		var occs := PackedFloat32Array([0.55, 0.95, 1.0, 1.0])
		g.tour(PackedVector2Array([Vector2(R_VERT, y0), Vector2(R_VERT, yv)]), segs, 0.0, TAU, false, false, 0, 0, occs)
		g.tour(PackedVector2Array([Vector2(R_VERT, yh), Vector2(R_VERT, Y_VERT)]), segs, 0.0, TAU, false, false, 0, 0, PackedFloat32Array([1.0, 0.7]))
		var sg: int = [24, 12, 0][lod]
		g.tour(PackedVector2Array([Vector2(R_VERT, yv), Vector2(R_VERT, yh)]), sg, VITRAGE, TAU - VITRAGE)
		# dedans : paroi, plancher, plafond
		g.mat(LAQUE, C_VERT_S.lightened(0.25), 0.6)
		g.tour(PackedVector2Array([Vector2(R_VERT - 0.12, yv), Vector2(R_VERT - 0.12, yh)]), 12, VITRAGE, TAU - VITRAGE, false, true)
		g.tour(PackedVector2Array([Vector2(R_VERT, yv), Vector2(0.05, yv + 0.01)]), 16)
		g.mat(LAQUE, C_BOIS_B, 0.5)
		g.tour(PackedVector2Array([Vector2(0.05, yh), Vector2(R_VERT, yh - 0.01)]), 16)
		# optique de Fresnel : anneaux prismatiques
		var n := 17 if lod == 0 else 5
		var pr := PackedVector2Array()
		for i in n:
			var t := float(i) / (n - 1)
			var r := 0.30 + 0.24 * sin(PI * t)
			pr.append(Vector2(r + (0.05 if i % 2 == 0 and lod == 0 else 0.0), 42.55 + 1.3 * t))
		g.mat(FEU_K, Color.WHITE, 1.0, 1.0)
		g.tour(pr, 16 if lod == 0 else 8)
	if lod == 0:
		# bandeaux, meneaux du vitrage, nervures, rivets
		g.mat(LAQUE, C_VERT.darkened(0.12), 1.0, 0.6)
		for y in [y0 + 0.02, yv - 0.07, yh]:
			g.tour(PackedVector2Array([Vector2(R_VERT, y), Vector2(R_VERT + 0.045, y + 0.01), Vector2(R_VERT + 0.045, y + 0.07), Vector2(R_VERT, y + 0.08)]), segs)
		for i in 7:
			var a := lerpf(-VITRAGE, VITRAGE, i / 6.0)
			var d := Vector3(-sin(a), 0, -cos(a))
			var pl := Plan.new(d * (R_VERT - 0.06) + Vector3(0, yv, 0), Vector3(-cos(a), 0, sin(a)))
			g.boite(pl, -0.03, 0.03, 0.0, yh - yv, -0.03, 0.09)
			g.boite(Plan.new(d * (R_VERT - 0.1), Vector3(cos(a), 0, -sin(a))), -0.03, 0.03, yv, yh, -0.01, 0.02)
		var pt := PackedVector3Array()
		for i in 13:
			var a := lerpf(-VITRAGE, VITRAGE, i / 12.0)
			pt.append(Vector3(-sin(a) * R_VERT, (yv + yh) * 0.5, -cos(a) * R_VERT))
		g.ligne(pt, 0.018, 4)
		# porte de service cote terre
		var ps := Plan.new(Vector3(0, y0, R_VERT * cos(0.24)), Vector3(1, 0, 0))
		g.mat(LAQUE, C_VERT_S, 0.9)
		g.boite(ps, -0.42, 0.42, 0.06, 1.95, -0.1, 0.1)
		g.mat(LAQUE, C_VERT_S.lightened(0.06), 1.0)
		g.pierre(ps, -0.32, 0.32, 0.18, 0.95, 0.1, 0.125, 0.02)
		g.pierre(ps, -0.32, 0.32, 1.08, 1.82, 0.1, 0.125, 0.02)
	# coupole de pierre en assises
	g.mat(GRANIT, C_GRANIT_S.lerp(Color(0.5, 0.44, 0.38), 0.5), 1.0)
	if lod == 0:
		var rs := [2.02, 1.78, 1.46, 1.06, 0.62]
		var hs := [0.34, 0.36, 0.38, 0.42, 0.46]
		var y := Y_VERT
		for i in 5:
			var r: float = rs[i]
			var rn: float = rs[i + 1] if i < 4 else 0.24
			var h: float = hs[i]
			g.mat(GRANIT, C_GRANIT_S.lerp(Color(0.5, 0.44, 0.38), 0.5), 1.0)
			_anneau(g, PackedVector2Array([Vector2(r - 0.34, y), Vector2(r - 0.03, y), Vector2(r, y + 0.03), Vector2(r, y + 0.12), Vector2(r - 0.03, y + 0.15), Vector2(lerpf(r, rn, 0.55), y + h * 0.72), Vector2(rn - 0.02, y + h)]), 12 - i * 2, 3 if i < 2 else 4, 0.007)
			y += h
		# bague et epi
		g.mat(LAQUE, C_ZINC.darkened(0.2), 1.0)
		g.tour(PackedVector2Array([Vector2(0.24, y - 0.04), Vector2(0.27, y + 0.04), Vector2(0.17, y + 0.16), Vector2(0.13, y + 0.42), Vector2(0.19, y + 0.5), Vector2(0.19, y + 0.58), Vector2(0.09, y + 0.68), Vector2(0.03, y + 1.0)]), 12, 0.0, TAU, true)
		g.tube(Vector3(0, y + 0.95, 0), Vector3(0, HEIGHT, 0), 0.018, 5)
		_accessoires(g)
	else:
		g.tour(PackedVector2Array([Vector2(1.7, Y_VERT), Vector2(2.02, Y_VERT), Vector2(2.0, Y_VERT + 0.15), Vector2(1.5, Y_VERT + 0.7), Vector2(0.8, Y_VERT + 1.4), Vector2(0.24, Y_VERT + 1.96)]), segs)
		g.mat(LAQUE, C_ZINC.darkened(0.2), 1.0)
		g.tour(PackedVector2Array([Vector2(0.24, Y_VERT + 1.96), Vector2(0.03, Y_VERT + 3.0)]), 5)


## echelle a crinoline, antennes, garde-corps : cote maison comme sur la photo
static func _accessoires(g: Mail) -> void:
	g.mat(LAQUE, C_FER, 0.95, 0.5)
	var a := 1.75
	var d := Vector3(-sin(a), 0, -cos(a))
	var t := Vector3(-cos(a), 0, sin(a))
	var y0 := Y_SOL
	var y1 := 45.6
	for s in [-0.23, 0.23]:
		g.tube(d * 2.12 + t * s + Vector3(0, y0, 0), d * 2.12 + t * s + Vector3(0, y1, 0), 0.026, 5)
	for i in 14:
		var y := y0 + 0.3 + i * 0.3
		g.tube(d * 2.12 - t * 0.23 + Vector3(0, y, 0), d * 2.12 + t * 0.23 + Vector3(0, y, 0), 0.014, 4)
	for i in 4:
		var y := y0 + 1.75 + i * 0.87
		var pt := PackedVector3Array()
		for k in 9:
			var b := -PI * 0.5 + PI * k / 8.0
			pt.append(d * (2.12 + cos(b) * 0.62) + t * sin(b) * (0.23 + 0.12 * cos(b)) + Vector3(0, y, 0))
		g.ligne(pt, 0.013, 4)
	for k in [2, 4, 6]:
		var b: float = -PI * 0.5 + PI * k / 8.0
		var q: Vector3 = d * (2.12 + cos(b) * 0.62) + t * sin(b) * (0.23 + 0.12 * cos(b))
		g.tube(q + Vector3(0, y0 + 1.75, 0), q + Vector3(0, y0 + 4.36, 0), 0.012, 4)
	for y in [42.0, 43.6]:
		for s in [-0.23, 0.23]:
			g.tube(d * 1.7 + t * s + Vector3(0, y, 0), d * 2.12 + t * s + Vector3(0, y, 0), 0.016, 4)
	# antenne fouet inclinee et mat anemometre
	var b2 := -1.35
	var e := Vector3(-sin(b2), 0, -cos(b2))
	g.tube(e * 2.75 + Vector3(0, 41.6, 0), e * 3.35 + Vector3(0, 44.1, 0), 0.016, 4)
	var b3 := 2.5
	var f := Vector3(-sin(b3), 0, -cos(b3))
	var m := f * 2.55
	g.tube(m + Vector3(0, 41.2, 0), m + Vector3(0, 45.0, 0), 0.028, 6)
	g.tube(m + Vector3(-0.35, 44.7, 0), m + Vector3(0.35, 44.7, 0), 0.014, 4)
	g.tour(PackedVector2Array([Vector2(0.02, 44.72), Vector2(0.09, 44.76), Vector2(0.09, 44.84), Vector2(0.02, 44.9)]), 8, 0, TAU, false, false, m.x + 0.35, m.z)
	g.tour(PackedVector2Array([Vector2(0.02, 44.72), Vector2(0.05, 44.8), Vector2(0.02, 45.05)]), 6, 0, TAU, false, false, m.x - 0.35, m.z)


static func _verre(g: Mail) -> void:
	g.mat(VITRE, Color.WHITE)
	g.tour(PackedVector2Array([Vector2(R_VERT - 0.03, 42.35), Vector2(R_VERT - 0.03, 44.05)]), 12, -VITRAGE, VITRAGE)


# --------------------------------------------------------------------------- maison

## mur plan troue. top(u) = hauteur (egout constant ou pignon), ouvertures = [u0, u1, v0, v1]
static func _pan(g: Mail, pl, a: float, b: float, v0: float, va: float, vb: float) -> void:
	if maxf(va, vb) - v0 < 0.002:
		return
	var n: Vector3 = pl.nn
	var i := g.add(pl.p(a, v0), n, pl.r, Vector2(a, v0))
	g.add(pl.p(b, v0), n, pl.r, Vector2(b, v0))
	g.add(pl.p(b, vb), n, pl.r, Vector2(b, vb))
	g.add(pl.p(a, va), n, pl.r, Vector2(a, va))
	g.qi(i, i + 1, i + 2, i + 3)


## fenetre de maison : encadrement de granit en harpe, linteau, appui, chassis, volets
## harpe d'angle : f1 finit a l'angle en u = ua (vers +u si s1 > 0)
## pan d'ardoises. pl : u le long de l'egout, v dans la pente. gauche/droite(v) = bornes. saut(u, v) = ardoise cachee
## dessous horizontal d'une dalle en saillie (centre c, demi cotes)
static func _dessous(g: Mail, c: Vector3, lx: float, lz: float) -> void:
	g.mat(GRANIT, C_GRANIT_S, 0.4)
	g.quad(c + Vector3(-lx, 0, -lz), c + Vector3(lx, 0, -lz), c + Vector3(lx, 0, lz), c + Vector3(-lx, 0, lz))


## lucarne a fronton : c = milieu de l'egout sur le nu du mur
## tourelle d'angle carree a fleche d'ardoise, cote phare
## mur de moellons modeles ; haut(u) borne la hauteur
static func _moellons(g: Mail, pl, u0: float, u1: float, haut: Callable, lod: int, hs := 0.27, ls := 0.5, ouv := [], base := 0.0) -> void:
	if lod > 0:
		g.mat(APPAREIL, C_GRANIT)
		_pan(g, pl, u0, u1, base, haut.call(u0), haut.call(u1))
		return
	g.mat(MORTIER, C_JOINT, 0.6)
	_pan(g, pl, u0, u1, base, haut.call(u0), haut.call(u1))
	var v := base
	while v < 20.0:
		var h := hs * g.rng.randf_range(0.8, 1.2)
		var u := u0
		var pose := false
		while u < u1 - 0.02:
			var l := ls * g.rng.randf_range(0.55, 1.45)
			if u1 - u - l < ls * 0.4:
				l = u1 - u
			var t := minf(haut.call(u), haut.call(u + l))
			var t1 := minf(v + h, t)
			var libre := t1 - v > 0.07
			for o in ouv:
				if u + l > o[0] - 0.2 and u < o[1] + 0.2 and v + h > o[2] - 0.1 and v < o[3] + 0.25:
					libre = false
			if v < maxf(haut.call(u), haut.call(u + l)):
				pose = true
			if libre:
				g.vary(C_GRANIT, GRANIT, 0.22)
				g.pierre(pl, u + 0.01, u + l - 0.01, v + 0.01, t1 - 0.01, 0.0, g.rng.randf_range(0.03, 0.065), 0.035, 0.022)
			u += l
		v += h
		if not pose:
			break


# --------------------------------------------------------------------------- enclos

static func _enclos(g: Mail, lod: int) -> void:
	var h := 0.95
	var ep := 0.24
	var murs := [
		[Vector3(-1.4, 0, -9), Vector3(-8.24, 0, -9)], [Vector3(8.24, 0, -9), Vector3(1.4, 0, -9)],
		[Vector3(-8, 0, -8.76), Vector3(-8, 0, 6.76)], [Vector3(8, 0, 6.76), Vector3(8, 0, -8.76)],
		[Vector3(-8.24, 0, 7.0), Vector3(8.24, 0, 7.0)]]
	for m in murs:
		var a: Vector3 = m[0]
		var b: Vector3 = m[1]
		var r := (b - a).normalized()
		var l := a.distance_to(b)
		var deh := r.cross(Vector3.UP)
		var plat := func(_u: float) -> float: return h
		var f1 := Plan.new(a + deh * ep, r)
		var f2 := Plan.new(b - deh * ep, -r)
		for f in [f1, f2]:
			_moellons(g, f, 0.0, l, plat, lod if f == f1 else 1, 0.32, 0.72, [], 0.0)
			g.mat(APPAREIL, C_GRANIT_S)
			g.quad(f.p(0, -1.5), f.p(l, -1.5), f.p(l, 0), f.p(0, 0), Vector2(0, -1.5))
		_dessous(g, (a + b) * 0.5 + Vector3(0, h, 0), absf(r.x) * l * 0.5 + absf(deh.x) * (ep + 0.06), absf(r.z) * l * 0.5 + absf(deh.z) * (ep + 0.06))
		# chaperon
		var ch := Plan.new(a + deh * (ep + 0.06) + Vector3(0, h, 0), r, Vector3.UP.cross(r))
		if lod > 0:
			g.mat(GRANIT, C_GRANIT)
			g.boite(ch, 0.0, l, 0.0, 2 * ep + 0.12, 0.0, 0.13)
		else:
			var u := 0.0
			while u < l - 0.02:
				var w := g.rng.randf_range(0.6, 1.05)
				if l - u - w < 0.4:
					w = l - u
				g.vary(C_GRANIT, GRANIT, 0.18)
				g.pierre(ch, u + 0.006, u + w - 0.006, 0.0, 2 * ep + 0.12, -0.02, 0.13 + g.rng.randf_range(-0.02, 0.03), 0.045, 0.02)
				u += w
		# about de mur
		g.mat(APPAREIL, C_GRANIT)
		g.quad(a - deh * ep, a + deh * ep, a + deh * ep + Vector3(0, h, 0), a - deh * ep + Vector3(0, h, 0))
		g.quad(b + deh * ep, b - deh * ep, b - deh * ep + Vector3(0, h, 0), b + deh * ep + Vector3(0, h, 0))
	# piliers du portail
	for x in [-1.4, 1.4]:
		var c := Vector3(x, 0, -9)
		var q := 0.31
		var f := [Plan.new(c + Vector3(q, 0, -q), Vector3(-1, 0, 0)), Plan.new(c + Vector3(-q, 0, -q), Vector3(0, 0, 1)), Plan.new(c + Vector3(-q, 0, q), Vector3(1, 0, 0)), Plan.new(c + Vector3(q, 0, q), Vector3(0, 0, -1))]
		for i in 4:
			if lod > 0:
				g.mat(GRANIT, C_GRANIT)
				g.quad(f[i].p(0, -1.5), f[i].p(2 * q, -1.5), f[i].p(2 * q, 1.9), f[i].p(0, 1.9))
				continue
			for j in 5:
				g.vary(C_GRANIT, GRANIT, 0.1)
				g.pierre(f[i], 0.0, 2 * q, j * 0.38 - (1.5 if j == 0 else 0.0) + 0.004, (j + 1) * 0.38 - 0.004, -0.05, 0.0, 0.022, 0.006)
		if lod > 0:
			g.tour(PackedVector2Array([Vector2(0.52, 1.9), Vector2(0.52, 2.05), Vector2(0.05, 2.4)]), 6, 0, TAU, false, false, c.x, c.z)
			continue
		g.vary(C_GRANIT_S, GRANIT, 0.05)
		var up := Plan.new(c + Vector3(-q - 0.08, 1.9, -q - 0.08), Vector3(0, 0, 1), Vector3(1, 0, 0))
		g.pierre(up, 0.0, 2 * q + 0.16, 0.0, 2 * q + 0.16, 0.0, 0.15, 0.03, 0.005)
		_dessous(g, c + Vector3(0, 1.9, 0), q + 0.08, q + 0.08)
		var bo := PackedVector2Array([Vector2(0.12, 2.04), Vector2(0.10, 2.10)])
		for i in 9:
			var a := lerpf(-1.2, PI * 0.5, i / 8.0)
			bo.append(Vector2(maxf(cos(a) * 0.22, 0.002), 2.30 + sin(a) * 0.22))
		g.tour(bo, 14, 0, TAU, true, false, c.x, c.z)
	if lod > 0:
		return
	# portail blanc entrouvert : deux vantaux a claire-voie
	for s in [-1.0, 1.0]:
		var gond := Vector3(s * 1.08, 0.12, -9.0)
		var ouv := 1.15 if s < 0.0 else 0.25
		var r := Vector3(-s * cos(ouv), 0, sin(ouv))
		var pl := Plan.new(gond, r)
		var dos := Plan.new(gond, r)
		dos.nn = -dos.nn
		g.mat(LAQUE, C_BOIS_B, 0.95, 0.3)
		for vv in [0.12, 0.92]:
			g.tube(pl.p(0, vv, 0), pl.p(1.02, vv, 0), 0.034, 4)
		for k in 8:
			var u := 0.05 + k * 0.133
			var t := 1.06 + 0.14 * sin(PI * k / 7.0)
			g.tube(pl.p(u, 0.02, 0.0), pl.p(u, t, 0.0), 0.026, 4)
	# allees de dalles : portail vers phare et vers maison, parvis de la tour
	var haut := func(p: Vector3, r: float, lu: float, lv: float) -> void:
		var pl := Plan.new(p + Vector3(0, 0, 0), Vector3(cos(r), 0, sin(r)), Vector3(sin(r), 0, -cos(r)))
		g.vary(C_GRANIT, GRANIT, 0.16)
		g.pierre(pl, -lu, lu, -lv, lv, -0.25, 0.035 + g.rng.randf_range(0.0, 0.03), 0.03, 0.03)
	for ch in [[Vector3(0, 0, -9.0), Vector3(0, 0, -5.3)]]:
		var a: Vector3 = ch[0]
		var b: Vector3 = ch[1]
		var n := int(a.distance_to(b) / 0.72)
		var di := (b - a).normalized()
		var co := Vector3(-di.z, 0, di.x)
		for i in n:
			var e := g.rng.randf_range(-0.12, 0.12)
			for s in [-0.36, 0.36]:
				haut.call(a + di * (i + 0.5) * 0.72 + co * (s + e * 0.4), atan2(di.z, di.x) + g.rng.randf_range(-0.05, 0.05), 0.33, 0.33)
	for i in 28:
		var a := TAU * (i + 0.5) / 28
		if absf(wrapf(a, -PI, PI)) < 0.42:
			continue
		haut.call(Vector3(-sin(a), 0, -cos(a)) * 4.55, a + PI, 0.48, 0.38)
	# banc de granit contre la tour, cote maison
	var bp := Vector3(-3.9, 0, -3.3)
	for s in [-0.6, 0.6]:
		var pp := Plan.new(bp + Vector3(s - 0.12, 0, -0.2), Vector3(0, 0, 1), Vector3(1, 0, 0))
		g.vary(C_GRANIT, GRANIT, 0.1)
		g.pierre(pp, 0.0, 0.4, 0.0, 0.24, -0.2, 0.42, 0.02, 0.01)
	_dessous(g, bp + Vector3(0, 0.42, 0), 0.95, 0.26)
	g.vary(C_GRANIT, GRANIT, 0.08)
	g.pierre(Plan.new(bp + Vector3(-0.95, 0.42, -0.26), Vector3(0, 0, 1), Vector3(1, 0, 0)), 0.0, 0.52, 0.0, 1.9, 0.0, 0.14, 0.025, 0.012)


# --------------------------------------------------------------------------- plantes

static func _feuille(g: Mail, p: Vector3, dir: Vector3, cote: Vector3, l: float, w: float, teinte: Color, omb: float, souple: float) -> void:
	g.col = Color(teinte.r, teinte.g, teinte.b, 1.0)
	g.rnd = omb
	g.occ = souple
	var n := cote.cross(dir).normalized()
	if n.y < 0.0:
		n = -n
	n = (n + Vector3.UP * 0.4).normalized()
	var i := g.add(p, n, cote, Vector2.ZERO)
	g.add(p + dir * l * 0.5 + cote * w, n, cote, Vector2.ZERO)
	g.add(p + dir * l - Vector3(0, l * 0.12, 0), n, cote, Vector2.ZERO)
	g.add(p + dir * l * 0.5 - cote * w, n, cote, Vector2.ZERO)
	g.qi(i, i + 1, i + 2, i + 3)


static func _hortensia(g: Mail, c: Vector3, r: float, fleur: Color) -> void:
	var rng := g.rng
	for i in int(230 * r):
		var a := rng.randf() * TAU
		var e := acos(rng.randf_range(0.0, 1.0)) * 0.98
		var d := Vector3(cos(a) * sin(e), cos(e), sin(a) * sin(e))
		var k := rng.randf_range(0.72, 1.0)
		var p := c + Vector3(d.x * r, d.y * r * 1.05 + 0.08, d.z * r) * k
		var t := d.cross(Vector3.UP).normalized().rotated(d, rng.randf_range(-0.9, 0.9))
		var dir := (t.cross(d) * -0.6 + d * 0.55 + t * rng.randf_range(-0.5, 0.5)).normalized()
		var v := Color(0.20, 0.34, 0.13).lerp(Color(0.36, 0.46, 0.19), rng.randf())
		_feuille(g, p, dir, dir.cross(d).normalized(), rng.randf_range(0.15, 0.24), 0.055, v, lerpf(0.25, 1.0, (k - 0.72) / 0.28) * (0.55 + 0.45 * d.y), 0.5)
	# boules : bouquets serres de petits fleurons
	for i in int(20 * r):
		var a := rng.randf() * TAU
		var e := acos(rng.randf_range(0.15, 1.0))
		var d := Vector3(cos(a) * sin(e), cos(e), sin(a) * sin(e))
		var p := c + Vector3(d.x * r, d.y * r * 1.05 + 0.1, d.z * r)
		var f := fleur.lerp(Color(0.80, 0.72, 0.86), rng.randf() * 0.35)
		var rb := rng.randf_range(0.075, 0.115)
		for k in 24:
			var y := 1.0 - 1.7 * (k + 0.5) / 24.0
			var q := sqrt(1.0 - y * y)
			var b := k * 2.39996
			var n := Vector3(cos(b) * q, y, sin(b) * q)
			var t := n.cross(Vector3(0.3, 0.2, 0.9)).normalized()
			g.col = f.darkened(rng.randf() * 0.18)
			g.occ = 0.5
			g.rnd = 0.55 + 0.45 * maxf(n.y, 0.0)
			var u := t.rotated(n, rng.randf() * TAU) * rb * 0.5
			var w := n.cross(u)
			var o := p + n * rb
			var s := g.add(o - u, n, t, Vector2.ZERO)
			g.add(o - w, n, t, Vector2.ZERO)
			g.add(o + u, n, t, Vector2.ZERO)
			g.add(o + w, n, t, Vector2.ZERO)
			g.qi(s, s + 1, s + 2, s + 3)


static func _touffe(g: Mail, c: Vector3, h: float, n: int) -> void:
	var rng := g.rng
	for i in n:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var cote := d.cross(Vector3.UP)
		var v := Color(0.34, 0.41, 0.17).lerp(Color(0.62, 0.57, 0.33), rng.randf() * 0.7)
		_feuille(g, c + d * rng.randf() * 0.12 - Vector3(0, 0.03, 0), (Vector3.UP + d * rng.randf_range(0.15, 0.7)).normalized(), cote, h * rng.randf_range(0.6, 1.2), 0.012, v, 0.75, 1.0)


static func _plantes(g: Mail, enclos: bool) -> void:
	var bleu := Color(0.36, 0.45, 0.80)
	var rose := Color(0.80, 0.42, 0.58)
	for t in [[-6.9, -7.7, 0.75, 0], [-5.7, -8.0, 0.6, 1], [-6.9, 5.8, 0.8, 0], [-5.6, 6.0, 0.6, 0], [6.9, 5.7, 0.75, 1]]:
		_hortensia(g, Vector3(t[0], 0, t[1]), t[2], rose if t[3] == 1 else bleu)
	_hortensia(g, Vector3(3.6, 0, -3.6), 0.65, bleu)
	# herbes au pied des murs
	for i in 46:
		var a := g.rng.randf() * TAU
		if absf(wrapf(a, -PI, PI)) < 0.5:
			continue
		_touffe(g, Vector3(-sin(a), 0, -cos(a)) * g.rng.randf_range(5.0, 5.35), 0.28, 7)
	if not enclos:
		return
	for i in 90:
		var s := g.rng.randf()
		var p := Vector3(lerpf(-8.0, 8.0, s), 0, -9.0 + (0.42 if i % 2 == 0 else -0.42))
		if absf(p.x) < 1.75:
			continue
		if i % 3 == 0:
			p = Vector3((-8.0 + 0.42) if i % 2 == 0 else (8.0 - 0.42), 0, lerpf(-8.4, 6.4, s))
		_touffe(g, p, 0.34, 7)
