extends RefCounted
## Ile aux Menhirs : cinq rangs serres de pierres qui grandissent vers le cromlech, comme a Carnac.
## Granit gris a lichen, tailles de 0,8 a 4,5 m, pieds enterres ; un grand menhir de 6,5 m garde l'entree du cercle.
## Chaque pierre est taillee a part : plans de clivage, cannelures d'erosion depuis le sommet, cupules.

const Kit := preload("res://scripts/world/bretagne/pierre_kit.gd")

const FOUNDATION := 1.6          # partie enterree
const AXE := 0.55                # l'alignement suit le grand axe de la lande de l'ile (rad)
const DEPART := Vector2(-33.0, -5.0)     # tete du rang central, cote cromlech
const RANGS := 5
const PAR_RANG := 11
const PAS := Vector2(6.6, 5.6)
const CROM_R := 10.5
const CROM := DEPART - Vector2(cos(AXE), sin(AXE)) * 18.0

static var _mat_pierre: ShaderMaterial

## Meme pierre que les autres lieux, lichen plus sombre et moins etale : du granit gris, pas de la craie.
static func matiere() -> ShaderMaterial:
	if _mat_pierre == null:
		_mat_pierre = Kit.material().duplicate()
		_mat_pierre.set_shader_parameter("lichen_k", 0.85)
		_mat_pierre.set_shader_parameter("lichen_gris", Color(0.56, 0.57, 0.52))
		_mat_pierre.set_shader_parameter("lichen_vert", Color(0.40, 0.44, 0.32))
		_mat_pierre.set_shader_parameter("lichen_or", Color(0.66, 0.47, 0.15))
	return _mat_pierre

## [position, hauteur, largeur, epaisseur, cap, penche, couche]
static func pierres(sd := 0) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = 1901 + sd
	var o := []
	var ax := Vector2(cos(AXE), sin(AXE))
	var ay := Vector2(-ax.y, ax.x)
	for i in PAR_RANG:
		for j in RANGS:
			var u := float(i) / (PAR_RANG - 1)
			# les rangs s'ouvrent un peu vers le cromlech ; quelques pierres manquent en queue
			var e := g.randf_range(-0.5, 0.5)
			var f := g.randf_range(-0.35, 0.35)
			var h := lerpf(4.4, 1.2, pow(u, 0.8)) * g.randf_range(0.80, 1.16)
			var l := g.randf_range(0.48, 0.74)
			var ep := g.randf_range(0.32, 0.46)
			var cap := AXE + g.randf_range(-0.30, 0.30)
			var pe := g.randf_range(-0.09, 0.09)
			if (i == 8 and j == 0) or (i == 10 and j == 3) or (i == 6 and j == 4):
				continue
			var couche := (i == 5 and j == 0) or (i == 3 and j == 4)
			var p := DEPART + ax * (i * PAS.x + e) + ay * ((j - (RANGS - 1) * 0.5) * PAS.y * lerpf(1.08, 0.88, u) + f)
			o.append([p, h, h * l + 0.35, h * ep + 0.3, cap, pe, couche])
	# cromlech : pierres trapues presque jointives, ouvert vers les rangs
	for i in 20:
		var a := AXE + TAU * i / 20.0
		var h := g.randf_range(1.5, 2.3)
		var l := g.randf_range(0.85, 1.15)
		var pe := g.randf_range(-0.05, 0.05)
		if i == 0 or i == 1 or i == 19:
			continue     # l'entree du cercle
		if i == 10:
			h = 3.4      # la pierre du fond, face a l'entree
			l = 0.75
		o.append([CROM + Vector2.from_angle(a) * CROM_R, h, h * l, h * 0.22 + 0.4, a + PI * 0.5, pe, false])
	# le grand menhir, devant l'entree, decale pour laisser le passage
	o.append([DEPART - ax * 5.0 - ay * 10.5, 6.5, 2.5, 1.8, AXE + 0.2, 0.04, false])
	return o

static func build(sd := 0, sol := Callable()) -> Node3D:
	var root := Node3D.new()
	root.name = "menhirs"
	var ps := pierres(sd)
	var g := RandomNumberGenerator.new()
	g.seed = 77 + sd
	var touffes := []
	var cale := Kit.Maille.new(0, 5 + sd)
	cale.sol = sol
	cale.teintes = [Kit.s2l(0.46, 0.45, 0.43), Kit.s2l(0.40, 0.40, 0.38), Kit.s2l(0.49, 0.45, 0.40)]
	for i in ps.size():
		var p: Array = ps[i]
		var c: Vector2 = p[0]
		var y: float = sol.call(c.x, c.y) if sol.is_valid() else 0.0
		var mi := MeshInstance3D.new()
		mi.name = "menhir_%02d" % i
		var b := Basis(Vector3.UP, -p[4])
		var t := Transform3D(b * Basis(Vector3(0, 0, 1), p[5]) * Basis(Vector3(1, 0, 0), p[5] * 0.7), Vector3(c.x, y, c.y))
		if p[6]:
			t = Transform3D(b * Basis(Vector3(1, 0, 0), PI * 0.5 - 0.07), Vector3(c.x, y + p[3] * 0.26, c.y)).translated_local(Vector3(0, -p[1] * 0.5, 0))
		mi.mesh = _taille(100 + i * 17 + sd, p[1], p[2], p[3], t, y, p[6])
		mi.transform = t
		mi.lod_bias = 0.6
		mi.visibility_range_end = 2600.0
		root.add_child(mi)
		# pierres de calage et herbe
		for k in g.randi_range(2, 5):
			var a := g.randf() * TAU
			var s := g.randf_range(0.10, 0.26)
			var q := c + Vector2(cos(a), sin(a)).rotated(p[4]) * Vector2(p[2], p[3]) * 0.62
			if p[6]:
				q = c + Vector2(cos(a), sin(a)) * p[1] * 0.4
			cale.bloc(Transform3D(Basis.from_euler(Vector3(g.randf_range(-0.4, 0.4), a, g.randf_range(-0.4, 0.4))), Vector3(q.x, (sol.call(q.x, q.y) if sol.is_valid() else 0.0) + s * 0.15, q.y)), Vector3(s * 1.3, s * 0.7, s), s * 0.3, cale.teinte(), 1.0, 0.8, s * 0.16)
		for k in 17:
			var a := TAU * (k + g.randf()) / 17.0
			var rr := g.randf_range(0.52, 0.72)
			var q := Vector2(cos(a) * p[2] * rr, sin(a) * p[3] * rr)
			if p[6]:
				q = Vector2(cos(a) * p[2] * rr, sin(a) * p[1] * rr)
			q = c + q.rotated(p[4])
			touffes.append(Vector3(q.x, (sol.call(q.x, q.y) if sol.is_valid() else 0.0) - 0.02, q.y))
	var ca := MeshInstance3D.new()
	ca.name = "calage"
	ca.mesh = cale.mesh(matiere())
	ca.visibility_range_end = 220.0
	root.add_child(ca)
	root.add_child(Kit.herbes(touffes, 9 + sd))
	return root

static func obstacles(sol := Callable()) -> Array:
	var o := []
	for p in pierres():
		var c: Vector2 = p[0]
		var y: float = sol.call(c.x, c.y) if sol.is_valid() else 0.0
		o.append([c, c, maxf(p[2], p[3]) * 0.5, y + (p[1] if not p[6] else p[3]), "un menhir"])
	return o

## Une pierre dressee : hauteur h hors sol, largeur a, epaisseur b. LOD automatiques (ImporterMesh).
static func _taille(sd: int, h: float, a: float, b: float, t: Transform3D, ysol: float, couche: bool) -> ArrayMesh:
	var g := RandomNumberGenerator.new()
	g.seed = sd
	var n1 := FastNoiseLite.new()      # bosses
	n1.seed = sd
	n1.frequency = 0.55
	n1.fractal_octaves = 3
	var n2 := FastNoiseLite.new()      # cassures
	n2.seed = sd + 1
	n2.frequency = 0.9
	n2.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n2.fractal_octaves = 3
	var M := 32 if h > 2.2 else 22
	var N := 30 if h > 2.2 else 20
	var bas := -FOUNDATION if not couche else 0.0
	var H := h - bas
	# plans de clivage : la pierre est debitee, pas tournee
	var plans := []
	for k in 9:
		var an := g.randf() * TAU
		var n := Vector3(cos(an), g.randf_range(-0.05, 0.42), sin(an)).normalized()
		var ell := sqrt(pow(n.x * a * 0.5, 2) + pow(n.z * b * 0.5, 2))
		plans.append([n, ell * g.randf_range(0.72, 0.98) + n.y * (bas + H * g.randf_range(0.45, 0.8))])
	for k in 2:
		var an := g.randf() * TAU
		var n := Vector3(cos(an) * 0.8, 1.0, sin(an) * 0.5).normalized()
		plans.append([n, n.y * h * g.randf_range(0.86, 0.95)])
	var ph := g.randf() * TAU
	var vent := g.randf_range(-0.12, 0.12)
	var bombe := g.randf_range(0.0, 0.22)
	var ex := g.randf_range(2.4, 3.6)
	var pt := g.randf_range(5.0, 11.0)       # sommet plus ou moins carre
	var eff := g.randf_range(0.10, 0.42)     # effilement
	var pv := PackedVector3Array()
	var cav := PackedFloat32Array()
	for k in N + 1:
		var s := float(k) / N
		# plus d'anneaux vers le sommet
		var v := 1.0 - pow(1.0 - s, 1.35)
		var y := bas + H * v
		var prof := pow(maxf(1.0 - pow(v, pt), 0.0), 0.5) * (1.0 - eff * v * v + bombe * sin(PI * v))
		for i in M:
			var an := TAU * i / M
			var c := cos(an)
			var ss := sin(an)
			var sup := pow(pow(absf(c), ex) + pow(absf(ss), ex), -1.0 / ex)
			var p := Vector3(c * sup * a * 0.5 * prof, y, ss * sup * b * 0.5 * prof)
			p.x += vent * h * v * v * 0.5
			for pl in plans:
				var d: float = p.dot(pl[0]) - pl[1]
				if d > 0.0:
					p -= pl[0] * d * 0.88
			var dir := Vector3(c / a, 0.0, ss / b).normalized()
			if k == N:
				dir = Vector3.UP
			var e := n1.get_noise_3dv(p * 1.0) * 0.16 * minf(a, 1.6)
			var cr := maxf(0.0, n2.get_noise_3dv(p * Vector3(1.0, 0.55, 1.0)) - 0.35)
			# cannelures : gouttieres d'erosion qui descendent du sommet
			var ca := pow(maxf(0.0, sin(an * 5.0 + ph + n1.get_noise_1d(y * 2.0) * 1.6)), 5.0) * smoothstep(0.35, 0.95, v) * (0.4 + 0.6 * absf(sin(an * 2.0 + ph)))
			var fond := smoothstep(0.06, 0.44, Vector2(p.x, p.z).length() / b) * (1.0 - smoothstep(0.86, 0.98, v))     # s'efface pres de l'axe
			e *= fond
			var creux := cr * 0.22 + ca * 0.13 * minf(a, 1.8)
			creux *= fond
			p += dir * (e - creux)
			if couche and absf(v - 0.55) < 0.03:
				p -= dir * 0.05
			pv.append(p)
			cav.append(clampf(1.0 - creux * 5.5 + e * 0.7, 0.35, 1.0))
	var pn := PackedVector3Array()
	pn.resize(pv.size())
	var ix := PackedInt32Array()
	for k in N:
		for i in M:
			var j := (i + 1) % M
			var q := [k * M + i, k * M + j, (k + 1) * M + j, (k + 1) * M + i]
			for tr in [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]:
				var nn := (pv[tr[1]] - pv[tr[0]]).cross(pv[tr[2]] - pv[tr[0]])
				# anneaux dans le sens +angle : la normale sortante est -cross, donc ordre direct = horaire vu de l'exterieur
				for w in tr:
					pn[w] -= nn
				ix.append_array(tr)
	var teintes := [Color(0.47, 0.46, 0.44), Color(0.41, 0.41, 0.40), Color(0.50, 0.47, 0.42), Color(0.44, 0.43, 0.40)]
	var col: Color = teintes[g.randi() % 4].srgb_to_linear() * g.randf_range(0.82, 1.12)
	col.a = Kit.K_GRANIT
	var pc := PackedColorArray()
	var pu := PackedVector2Array()
	var pu2 := PackedVector2Array()
	var gr := Vector2(g.randf() * 9.0, g.randf() * 9.0)
	for i in pv.size():
		pn[i] = pn[i].normalized() if pn[i].length_squared() > 0.0 else Vector3.UP
		var hs := maxf((t * pv[i]).y - ysol, 0.0)
		pc.append(col)
		pu.append(Vector2(cav[i] * lerpf(0.55, 1.0, smoothstep(0.0, 0.5, hs)), hs))
		pu2.append(gr)
	var ar := []
	ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX] = pv
	ar[Mesh.ARRAY_NORMAL] = pn
	ar[Mesh.ARRAY_COLOR] = pc
	ar[Mesh.ARRAY_TEX_UV] = pu
	ar[Mesh.ARRAY_TEX_UV2] = pu2
	ar[Mesh.ARRAY_INDEX] = ix
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, ar, [], {}, matiere())
	im.generate_lods(60.0, 60.0, [])
	return im.get_mesh()
