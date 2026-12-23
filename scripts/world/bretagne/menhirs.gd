extends RefCounted
## Ile aux Menhirs : alignement de 3 rangs de 7 (pas 16 m), cromlech, deux menhirs couches et un grand menhir de 7,8 m.
## Chaque pierre est taillee a part : plans de clivage, cannelures d'erosion depuis le sommet, cupules.

const Kit := preload("res://scripts/world/bretagne/pierre_kit.gd")

const FOOTPRINT := Vector2(134.0, 88.0)     # centree sur l'origine
const FOUNDATION := 1.2          # partie enterree
const AXE := 0.34                # l'alignement suit le grand axe de la lande de l'ile (rad)
const CENTRE := Vector2(-20.0, -6.0)
const PAS := Vector2(16.0, 13.0)
const CROM := Vector2(16.0, 33.0)
const CROM_R := 10.5

## [position, hauteur, largeur, epaisseur, cap, penche, couche]
static func pierres(sd := 0) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = 1901 + sd
	var o := []
	var ax := Vector2(cos(AXE), sin(AXE))
	var ay := Vector2(-ax.y, ax.x)
	for i in 7:
		for j in 3:
			var p := CENTRE + ax * ((i - 3) * PAS.x + g.randf_range(-1.3, 1.3)) + ay * ((j - 1) * PAS.y + g.randf_range(-0.9, 0.9))
			# les pierres grandissent vers l'ouest, comme a Carnac
			var h := lerpf(5.6, 2.7, i / 6.0) * g.randf_range(0.78, 1.18)
			var couche := (i == 4 and j == 0) or (i == 2 and j == 2)
			o.append([p, h, h * g.randf_range(0.42, 0.60) + 0.4, h * g.randf_range(0.26, 0.36) + 0.3, AXE + g.randf_range(-0.5, 0.5), g.randf_range(-0.10, 0.10), couche])
	for i in 21:
		if i == 4 or i == 5:
			continue     # l'entree du cercle
		var a := TAU * i / 21.0
		var h := g.randf_range(1.9, 3.2) if i != 14 else 4.6
		o.append([CROM + Vector2(cos(a) * CROM_R * 1.12, sin(a) * CROM_R * 0.92) + Vector2(g.randf_range(-0.3, 0.3), g.randf_range(-0.3, 0.3)), h, h * g.randf_range(0.45, 0.62) + 0.5, h * 0.2 + 0.4, -a + PI * 0.5, g.randf_range(-0.08, 0.08), i == 9])
	# le grand menhir, en tete du rang central (ouest)
	o[1] = [o[1][0], 7.8, 3.1, 2.1, 0.7, 0.05, false]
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
	cale.teintes = [Kit.s2l(0.60, 0.58, 0.54), Kit.s2l(0.53, 0.51, 0.48), Kit.s2l(0.63, 0.57, 0.50)]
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
	ca.mesh = cale.mesh(Kit.material())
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
	var M := 32
	var N := 30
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
	var teintes := [Color(0.63, 0.60, 0.55), Color(0.57, 0.55, 0.52), Color(0.66, 0.60, 0.52), Color(0.60, 0.54, 0.50)]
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
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, ar, [], {}, Kit.material())
	im.generate_lods(60.0, 60.0, [])
	return im.get_mesh()
