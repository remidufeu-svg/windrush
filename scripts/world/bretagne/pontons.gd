extends RefCounted
## Map Bretagne : pontons en bois sur pieux des deux ports (bourg et ile), avec leurs bateaux a quai.
## Remplace les pontons flottants plats de digue_ports.gd. Construit au chargement par props.gd, repere
## de digue_ports.build() : poser en Terrain.PG_BRETAGNE.PORT. Metres, y 0 = mer, -Z = nord.
## Pres : planches une a une (MultiMesh) ; loin : un plancher simple avec la meme texture et les memes teintes.

const BoatFleet := preload("res://scripts/world/boat_fleet.gd")
const Bretagne := preload("res://scripts/world/bretagne.gd")
const PORT2 := Bretagne.PORT_ILE - Bretagne.PORT      # centre du port de l'ile, vu du port du bourg

const DECK := 1.6                 # dessus du platelage : au-dessus des vagues du bassin (WaveField.port_k)
const PITCH := 0.155              # pas des planches
const PLANK := Vector2(0.145, 0.075)   # largeur, epaisseur
const HW := 1.9                   # demi-largeur d'un ponton
const FW := 0.85                  # demi-largeur d'un appontement (entre deux bateaux)
const FL := 11.0                  # longueur d'un appontement
const STEP := 14.0                # ecart entre deux appontements
const RAMP := 10.0                # passerelle du quai au ponton
const BED := -6.4                 # pied des pieux (fond a 4 m, 5,8 m au bout du port de l'ile)
const CHUNK := 24.0               # longueur d'un troncon
const R_PLANK := 92.0             # les planches une a une disparaissent au-dela (centre du troncon)
const R_NEAR := 150.0             # charpente detaillee en deca, pieux simples au-dela
const R_FAR := 1500.0
const MSG := "Touché le ponton"

## [pied au bord du quai, direction, longueur (passerelle comprise), hauteur du quai, longueur du T au bout, yacht au T]
static func piers() -> Array:
	var s := Vector2(0, -1)
	var t := Vector2(0, 1)
	return [
		[Vector2(-74, 98.6), s, 88.0, 3.4, 16.0, false],
		[Vector2(-20, 107.8), s, 98.0, 3.4, 30.0, true],
		[Vector2(34, 107.8), s, 98.0, 3.4, 16.0, false],
		[PORT2 + Vector2(-45, -67.8), t, 86.0, 2.7, 16.0, false],
		[PORT2 + Vector2(38, -56.2), t, 78.0, 2.7, 16.0, false],
	]

## Appontements d'un ponton : distances le long de l'axe
static func _fingers(L: float) -> Array:
	var out := []
	var x := RAMP + 7.0
	while x < L - 9.0:
		out.append(x)
		x += STEP
	return out

static func _left(d: Vector2) -> Vector2:
	return Vector2(d.y, -d.x)

static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

# ---------------------------------------------------------------- maillage
class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var g := PackedFloat32Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var i := PackedInt32Array()

	func add(p: Vector3, nn: Vector3, t: Vector3, w: float, col: Color, uv: Vector2, k: Vector2) -> void:
		v.append(p); n.append(nn); c.append(col); u.append(uv); u2.append(k)
		g.append(t.x); g.append(t.y); g.append(t.z); g.append(w)

	## Face : centre, demi-axe le long du fil, demi-axe en travers, normale
	func face(ce: Vector3, a: Vector3, b: Vector3, nn: Vector3, col: Color, uv0: Vector2, uv1: Vector2, k: Vector2) -> void:
		var o := v.size()
		var t := a.normalized()
		var w := -1.0 if nn.cross(t).dot(b) > 0.0 else 1.0
		add(ce - a - b, nn, t, w, col, uv0, k)
		add(ce + a - b, nn, t, w, col, Vector2(uv1.x, uv0.y), k)
		add(ce + a + b, nn, t, w, col, uv1, k)
		add(ce - a + b, nn, t, w, col, Vector2(uv0.x, uv1.y), k)
		if a.cross(b).dot(nn) > 0.0:
			i.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
		else:
			i.append_array([o, o + 1, o + 2, o, o + 2, o + 3])

	## Poutre : fil selon x de la base. cap = faces de bout
	func beam(ce: Vector3, h: Vector3, ba: Basis, col: Color, kind: float, row: float, cap := true) -> void:
		var x := ba.x * h.x
		var k := Vector2(kind, row)
		var u0 := fposmod(row * 0.37 + ce.x * 0.13 + ce.z * 0.17, 1.0)
		for e in [[ba.y * h.y, ba.z * h.z, h.z], [ba.z * h.z, ba.y * h.y, h.y]]:
			var off: Vector3 = e[0]
			var side: Vector3 = e[1]
			var l: float = h.x * 2.0 / 1.8 * minf(0.1385 / (float(e[2]) * 2.0), 1.6)
			for s in [-1.0, 1.0]:
				face(ce + off * s, x, side, off.normalized() * s, col, Vector2(u0, 0.0), Vector2(u0 + l, 1.0), k)
		if cap:
			for s in [-1.0, 1.0]:
				face(ce + x * s, ba.y * h.y, ba.z * h.z, ba.x * s, col * 0.8, Vector2(0.0, 0.0), Vector2(h.y, 1.0), k)

	## Revolution verticale : profil [r, y, r, y...]
	func lathe(ce: Vector3, prof: Array, seg: int, col: Color, kind: float, row := 0.0) -> void:
		for j in range(0, prof.size() - 2, 2):
			var r0: float = prof[j]
			var y0: float = prof[j + 1]
			var r1: float = prof[j + 2]
			var y1: float = prof[j + 3]
			var sl := Vector2(y1 - y0, r0 - r1).normalized()
			for s in seg:
				var o := v.size()
				for q in 4:
					var a := TAU * float(s + (1 if q == 1 or q == 2 else 0)) / seg
					var rr := r0 if q < 2 else r1
					var yy := y0 if q < 2 else y1
					# le tour complet lit deux largeurs de planche, en aller et retour (pas de couture)
					var f := absf(fposmod(a / TAU * 2.0 + 0.5, 2.0) - 1.0)
					add(ce + Vector3(cos(a) * rr, yy, sin(a) * rr), Vector3(cos(a) * sl.x, sl.y, sin(a) * sl.x), Vector3.UP, 1.0, col,
						Vector2(yy / 1.8 * 0.4 + row * 0.31, f), Vector2(kind, row))
				i.append_array([o, o + 1, o + 2, o, o + 2, o + 3])

	## Tube droit. w0, w1 : attache au sol (1) ou au bateau (0) de chaque bout
	func tube(a: Vector3, z: Vector3, rad: float, seg: int, col: Color, kind: float, w0 := 1.0, w1 := 1.0) -> void:
		var ax := (z - a).normalized()
		var s1 := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
		var s2 := ax.cross(s1)
		var l := a.distance_to(z)
		for s in seg:
			var o := v.size()
			var d0 := s1 * cos(TAU * s / seg) + s2 * sin(TAU * s / seg)
			var d1 := s1 * cos(TAU * (s + 1) / seg) + s2 * sin(TAU * (s + 1) / seg)
			var c0 := Color(col, w0)
			var c1 := Color(col, w1)
			var f := float(s) / seg
			add(a + d0 * rad, d0, ax, 1.0, c0, Vector2(0, f), Vector2(kind, 0))
			add(a + d1 * rad, d1, ax, 1.0, c0, Vector2(0, f + 1.0 / seg), Vector2(kind, 0))
			add(z + d1 * rad, d1, ax, 1.0, c1, Vector2(l, f + 1.0 / seg), Vector2(kind, 0))
			add(z + d0 * rad, d0, ax, 1.0, c1, Vector2(l, f), Vector2(kind, 0))
			i.append_array([o, o + 1, o + 2, o, o + 2, o + 3])

	func mesh(mat: Material) -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TANGENT] = g; a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_TEX_UV2] = u2; a[Mesh.ARRAY_INDEX] = i
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, mat)
		return m

# ---------------------------------------------------------------- pieces
const BOIS := Color(1.0, 1.0, 1.0)
const POUTRE := Color(0.72, 0.68, 0.64)
const PIEU := Color(0.62, 0.57, 0.52)
const FER := Color(0.16, 0.165, 0.17)

static func _mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/pontons.gdshader")
	m.set_shader_parameter("tex_c", load("res://assets/textures/ponton/planches_c.jpg"))
	m.set_shader_parameter("tex_n", load("res://assets/textures/ponton/planches_n.jpg"))
	return m

static func _basis(d: Vector2) -> Basis:
	return Basis(_v3(d, 0), Vector3.UP, _v3(-_left(d), 0))

## Planche unite : fil selon x (longueur 1, mise a l'echelle par l'instance), dessus a y 0, sans dessous
static func _plank_mesh(mat: Material) -> ArrayMesh:
	var b := Buf.new()
	var w := PLANK.x * 0.5
	var h := PLANK.y
	var e := 0.008       # arete adoucie
	var k := Vector2(6, 0)
	b.face(Vector3.ZERO, Vector3(0.5, 0, 0), Vector3(0, 0, w - e), Vector3.UP, Color.WHITE, Vector2(-0.5, 0.06), Vector2(0.5, 0.94), k)
	for s in [-1.0, 1.0]:
		var va := 0.0 if s < 0.0 else 0.94
		b.face(Vector3(0, -e * 0.5, (w - e * 0.5) * s), Vector3(0.5, 0, 0), Vector3(0, -e * 0.5 * s, e * 0.5), Vector3(0, 0.7071, 0.7071 * s), Color.WHITE, Vector2(-0.5, va), Vector2(0.5, va + 0.06), k)
		b.face(Vector3(0, -(h + e) * 0.5, w * s), Vector3(0.5, 0, 0), Vector3(0, (h - e) * 0.5, 0), Vector3(0, 0, s), Color(0.7, 0.7, 0.7), Vector2(-0.5, 0.0), Vector2(0.5, 1.0), k)
		b.face(Vector3(0.5 * s, -h * 0.5, 0), Vector3(0, h * 0.5, 0), Vector3(0, 0, w), Vector3(s, 0, 0), Color(0.75, 0.75, 0.75), Vector2(0.0, 0.0), Vector2(0.02, 1.0), k)
	return b.mesh(mat)

class Yard:
	var root: Node3D
	var mat: ShaderMaterial
	var plank: ArrayMesh
	var rng := RandomNumberGenerator.new()
	var num := 0            # numero de planche, suivi d'un troncon a l'autre

static func _mi(Y: Yard, m: Mesh, nm: String, r0: float, r1: float, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.visibility_range_begin = r0
	mi.visibility_range_end = r1
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Y.root.add_child(mi)
	return mi

## Platelage de a (hauteur ya) vers d sur L metres (hauteur yb), demi-largeur w : planches, plancher lointain, longerons
static func _deck(Y: Yard, near: Buf, sol: Buf, a: Vector2, d: Vector2, L: float, w: float, ya: float, yb: float) -> void:
	var p0 := _v3(a, ya)
	var p1 := _v3(a + d * L, yb)
	var ln := p0.distance_to(p1)
	var ax := (p1 - p0) / ln
	var side := _v3(_left(d), 0)
	var up := side.cross(ax).normalized()
	if up.y < 0.0:
		up = -up
	var cnt := maxi(1, roundi(ln / PITCH))
	var pas := ln / cnt
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Y.plank
	mm.instance_count = cnt
	var buf := PackedFloat32Array()
	buf.resize(cnt * 16)
	var ce := (p0 + p1) * 0.5
	var ez := side.cross(up)        # x = travers du ponton, y = haut, z = le long
	for j in cnt:
		var len2 := (w + 0.09) * 2.0 + Y.rng.randf_range(-0.035, 0.035)
		var yaw := Y.rng.randf_range(-0.006, 0.006)
		var o := p0 + ax * (pas * (j + 0.5)) - ce + up * Y.rng.randf_range(-0.006, 0.004) + side * Y.rng.randf_range(-0.02, 0.02)
		var bx := (side + ez * yaw) * len2
		var bz := ez - side * yaw
		var q := j * 16
		buf[q] = bx.x; buf[q + 1] = up.x; buf[q + 2] = bz.x; buf[q + 3] = o.x
		buf[q + 4] = bx.y; buf[q + 5] = up.y; buf[q + 6] = bz.y; buf[q + 7] = o.y
		buf[q + 8] = bx.z; buf[q + 9] = up.z; buf[q + 10] = bz.z; buf[q + 11] = o.z
		buf[q + 12] = float(Y.num + j); buf[q + 13] = len2; buf[q + 14] = 0.0; buf[q + 15] = 0.0
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.name = "planches"
	mi.multimesh = mm
	mi.position = ce
	mi.visibility_range_end = R_PLANK
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Y.root.add_child(mi)
	# plancher simple, 3 cm sous le dessus des planches
	var o := sol.v.size()
	var t := side
	var c := ce - up * 0.03
	var hx := side * (w + 0.09)
	var hz := ax * ln * 0.5
	var wt := -1.0 if up.cross(t).dot(ax) > 0.0 else 1.0
	for e in [[-1.0, 0.0], [1.0, 0.0], [1.0, 1.0], [-1.0, 1.0]]:
		sol.add(c + hx * e[0] + hz * (e[1] * 2.0 - 1.0), up, t, wt, BOIS, Vector2((w + 0.09) * e[0], Y.num + cnt * e[1]), Vector2(0, 0))
	if hx.cross(hz).dot(up) > 0.0:
		sol.i.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
	else:
		sol.i.append_array([o, o + 1, o + 2, o, o + 2, o + 3])
	Y.num += cnt
	# longerons de rive (visibles de loin : c'est l'epaisseur du ponton) et longeron central
	var ba := Basis(ax, up, ax.cross(up))
	for s in [-1.0, 1.0]:
		sol.beam(ce + side * (w - 0.1) * s - up * (PLANK.y + 0.21), Vector3(ln * 0.5, 0.21, 0.11), ba, POUTRE, 1, Y.rng.randi() % 13)
	near.beam(ce - up * (PLANK.y + 0.15), Vector3(ln * 0.5, 0.15, 0.09), ba, POUTRE, 1, Y.rng.randi() % 13)

static func _pile(Y: Yard, near: Buf, far: Buf, p: Vector2, top: float, r := 0.19) -> void:
	var row := Y.rng.randi() % 13
	var j := Vector2(Y.rng.randf_range(-0.03, 0.03), Y.rng.randf_range(-0.03, 0.03))
	near.lathe(_v3(p + j, 0), [r * 1.06, BED, r, top - 0.03, r - 0.03, top], 10, PIEU, 2, row)
	# chapeau de zinc et cerclage
	near.lathe(_v3(p + j, top), [r + 0.018, -0.09, r + 0.018, 0.012, 0.0, 0.085], 10, Color(0.42, 0.44, 0.45), 3)
	far.lathe(_v3(p + j, 0), [r, -1.0, r, top], 5, PIEU, 2, row)

## Moise (traverse double) sous le platelage, avec ses contrefiches
static func _bent(near: Buf, p: Vector2, d: Vector2, w: float, row: int, brace: bool) -> void:
	var n := _left(d)
	var ba := _basis(n)
	var y := DECK - PLANK.y - 0.42 - 0.13
	for s in [-1.0, 1.0]:
		near.beam(_v3(p + d * 0.25 * s, y), Vector3(w + 0.28, 0.13, 0.07), ba, POUTRE, 1, row)
	if brace:
		for s in [-1.0, 1.0]:
			var a := _v3(p + n * (w - 0.05) * s, y - 0.1)
			var z := _v3(p - n * (w - 0.05) * s, -0.9)
			var x := (z - a).normalized()
			var zz := _v3(d, 0)
			near.beam((a + z) * 0.5 + zz * 0.22 * s, Vector3(a.distance_to(z) * 0.5, 0.09, 0.045), Basis(x, zz.cross(x), zz), POUTRE, 1, (row + 4) % 13)

static func _cleat(near: Buf, p: Vector2, d: Vector2) -> void:
	var ba := _basis(d)
	var c := _v3(p, DECK)
	near.beam(c + Vector3(0, 0.12, 0), Vector3(0.17, 0.022, 0.026), ba, FER, 3, 0)
	for s in [-0.06, 0.06]:
		near.beam(c + ba.x * s + Vector3(0, 0.05, 0), Vector3(0.022, 0.055, 0.022), ba, FER, 3, 0, false)

## Chasse-roue : longue piece de bois sur cales, au bord du platelage
static func _curb(Y: Yard, near: Buf, a: Vector2, d: Vector2, L: float) -> void:
	if L < 0.8:
		return
	var ba := _basis(d)
	var m := maxi(1, roundi(L / 5.0))
	for j in m:
		var l := L / m
		var c := a + d * (l * (j + 0.5))
		near.beam(_v3(c, DECK + 0.15), Vector3(l * 0.5 - 0.03, 0.075, 0.08), ba, POUTRE * 1.15, 1, Y.rng.randi() % 13)
		for s in [-0.38, 0.0, 0.38]:
			near.beam(_v3(c + d * l * s, DECK + 0.035), Vector3(0.14, 0.04, 0.075), ba, POUTRE, 1, 3, false)

static func _ladder(near: Buf, p: Vector2, n: Vector2) -> void:
	var d := _left(n)
	for s in [-0.21, 0.21]:
		near.tube(_v3(p + d * s + n * 0.12, -1.3), _v3(p + d * s + n * 0.12, DECK + 0.75), 0.024, 6, FER * 2.0, 3)
		near.tube(_v3(p + d * s + n * 0.12, DECK + 0.75), _v3(p + d * s - n * 0.3, DECK + 0.02), 0.024, 6, FER * 2.0, 3)
	var y := DECK - 0.2
	while y > -1.2:
		near.tube(_v3(p - d * 0.21 + n * 0.12, y), _v3(p + d * 0.21 + n * 0.12, y), 0.016, 5, FER * 2.0, 3)
		y -= 0.3

## Lampadaire de bois : poteau, potence, lanterne
static func _lamp(Y: Yard, near: Buf, far: Buf, p: Vector2, n: Vector2) -> void:
	var up := Basis(Vector3.UP, _v3(n, 0), Vector3.UP.cross(_v3(n, 0)))
	near.beam(_v3(p, DECK + 1.7), Vector3(1.75, 0.07, 0.07), up, POUTRE, 1, Y.rng.randi() % 13)
	far.beam(_v3(p, DECK + 1.7), Vector3(1.75, 0.07, 0.07), up, POUTRE, 1, 2)
	var ba := _basis(n)
	near.beam(_v3(p + n * 0.32, DECK + 3.22), Vector3(0.42, 0.045, 0.045), ba, POUTRE, 1, 6)
	var x := (_v3(n, 1.0)).normalized()
	var z := _v3(_left(n), 0)
	near.beam(_v3(p + n * 0.24, DECK + 2.98), Vector3(0.25, 0.03, 0.03), Basis(x, z.cross(x), z), POUTRE, 1, 6)
	var c := _v3(p + n * 0.62, DECK + 2.8)
	near.lathe(c, [0.0, -0.02, 0.1, 0.0, 0.1, 0.03], 8, FER, 3)
	near.lathe(c, [0.085, 0.03, 0.1, 0.24], 8, Color(0.85, 0.78, 0.6), 5)
	near.lathe(c, [0.16, 0.23, 0.13, 0.28, 0.03, 0.36, 0.02, 0.42], 8, FER, 3)

static func _coil(Y: Yard, near: Buf, p: Vector2) -> void:
	var col := Color(0.42, 0.36, 0.25) if Y.rng.randf() < 0.6 else Color(0.1, 0.2, 0.32)
	for j in 4:
		var r := 0.27 - 0.022 * j
		for s in 14:
			var a := TAU * s / 14.0
			var b := TAU * (s + 1.12) / 14.0
			near.tube(_v3(p + Vector2(cos(a), sin(a)) * r, DECK + 0.025 + 0.036 * j), _v3(p + Vector2(cos(b), sin(b)) * r, DECK + 0.025 + 0.036 * j), 0.02, 5, col, 4)

## Bouee couronne sur son poteau
static func _ring(near: Buf, p: Vector2, n: Vector2) -> void:
	var up := Basis(Vector3.UP, _v3(n, 0), Vector3.UP.cross(_v3(n, 0)))
	near.beam(_v3(p, DECK + 0.65), Vector3(0.65, 0.05, 0.05), up, POUTRE, 1, 4)
	var d := _v3(_left(n), 0)
	var c := _v3(p + n * 0.12, DECK + 1.0)
	for s in 16:
		var a := TAU * s / 16.0
		var b := TAU * (s + 1) / 16.0
		var col := Color(0.8, 0.79, 0.75) if s % 4 == 0 else Color(0.72, 0.13, 0.05)
		near.tube(c + (d * cos(a) + Vector3.UP * sin(a)) * 0.29, c + (d * cos(b) + Vector3.UP * sin(b)) * 0.29, 0.06, 7, col, 4)

static func _crates(Y: Yard, near: Buf, p: Vector2, d: Vector2) -> void:
	for j in Y.rng.randi_range(2, 3):
		var ba := _basis(d.rotated(Y.rng.randf_range(-0.12, 0.12)))
		var row := Y.rng.randi() % 13
		var c := _v3(p, DECK + 0.03 + j * 0.33)
		near.beam(c, Vector3(0.36, 0.015, 0.24), ba, BOIS, 1, row)
		for s in [-1.0, 1.0]:
			for h in [0.08, 0.2]:
				near.beam(c + ba.z * 0.24 * s + Vector3(0, h + 0.02, 0), Vector3(0.37, 0.05, 0.011), ba, BOIS, 1, (row + 3) % 13)
				near.beam(c + ba.x * 0.36 * s + Vector3(0, h + 0.02, 0), Vector3(0.24, 0.05, 0.011), Basis(ba.z, ba.y, -ba.x), BOIS, 1, (row + 5) % 13)

# ---------------------------------------------------------------- un ponton
static func _pier(Y: Yard, e: Array) -> void:
	var a: Vector2 = e[0]
	var d: Vector2 = e[1]
	var L: float = e[2]
	var yq: float = e[3]
	var tl: float = e[4]
	var n := _left(d)
	var fing := _fingers(L)
	# passerelle : deux longerons, platelage, garde-corps de bois
	var near := Buf.new()
	var sol := Buf.new()
	var far := Buf.new()
	var p0 := a - d * 0.9
	_deck(Y, near, sol, p0, d, RAMP + 0.9, 1.15, yq + 0.09, DECK + 0.03)
	var pts := []
	for s in 6:
		var t := s / 5.0
		pts.append([p0 + d * (RAMP + 0.6) * t + d * 0.15, lerpf(yq + 0.09, DECK + 0.03, t)])
	for sd in [-1.0, 1.0]:
		for s in 6:
			var q: Vector2 = pts[s][0] + n * 1.1 * sd
			var y: float = pts[s][1]
			near.beam(_v3(q, y + 0.42), Vector3(0.62, 0.05, 0.05), Basis(Vector3.UP, _v3(n, 0), Vector3.UP.cross(_v3(n, 0))), POUTRE, 1, (s * 3) % 13)
		var r0 := _v3(pts[0][0] + n * 1.1 * sd, pts[0][1])
		var r1 := _v3(pts[5][0] + n * 1.1 * sd, pts[5][1])
		var x := (r1 - r0).normalized()
		var z := _v3(n, 0)
		for h in [[1.06, 0.035, 0.075], [0.62, 0.05, 0.022]]:
			near.beam((r0 + r1) * 0.5 + Vector3(0, h[0], 0), Vector3(r0.distance_to(r1) * 0.5 + 0.1, h[1], h[2]), Basis(x, z.cross(x), z), BOIS * 0.9, 1, 8)
	for sd in [-1.0, 1.0]:
		_pile(Y, near, far, a + d * 5.0 + n * 1.38 * sd, 2.0 + (yq - DECK) * 0.5)
	_flush(Y, near, sol, far)
	# corps du ponton, par troncons
	var x0 := RAMP - 0.6
	var parts := maxi(1, roundi((L - x0) / CHUNK))
	for s in parts:
		near = Buf.new()
		sol = Buf.new()
		far = Buf.new()
		var u0 := lerpf(x0, L, float(s) / parts)
		var u1 := lerpf(x0, L, float(s + 1) / parts)
		_deck(Y, near, sol, a + d * u0, d, u1 - u0, HW, DECK, DECK)
		for x in fing:
			if x >= u0 and x < u1:
				for sd in [-1.0, 1.0]:
					_finger(Y, near, sol, far, a + d * x + n * (HW + 0.09) * sd, n * sd)
				_lamp(Y, near, far, a + d * (x + 1.6) + n * (HW - 0.25), -n)
				if Y.rng.randf() < 0.5:
					_crates(Y, near, a + d * (x + 3.4) - n * (HW - 0.55), d)
				if Y.rng.randf() < 0.6:
					_coil(Y, near, a + d * (x - 2.2) + n * (HW - 0.6))
		# pieux tous les 4 m environ, hauts aux deux rives
		var m := roundi((u1 - u0) / 4.0)
		for j in m:
			var x := lerpf(u0, u1, (j + 0.5) / m)
			_bent(near, a + d * x, d, HW, Y.rng.randi() % 13, j % 2 == 0)
			for sd in [-1.0, 1.0]:
				_pile(Y, near, far, a + d * x + n * (HW + 0.3) * sd, DECK + (0.95 if j % 2 == 0 else -0.6))
		# chasse-roue interrompu aux appontements
		for sd in [-1.0, 1.0]:
			var c0 := u0
			for x in fing + [u1 + FW + 0.2]:
				var c1: float = minf(x - FW - 0.2, u1)
				if c1 > c0:
					_curb(Y, near, a + d * c0 + n * (HW - 0.06) * sd, d, c1 - c0)
				if x + FW + 0.2 > c0:
					c0 = x + FW + 0.2
		if s == parts - 1:
			_ring(near, a + d * (L - 3.0) + n * (HW - 0.3), -n)
		_flush(Y, near, sol, far)
	# tete en T
	near = Buf.new()
	sol = Buf.new()
	far = Buf.new()
	var c := a + d * (L + HW)
	_deck(Y, near, sol, c - n * tl * 0.5, n, tl, HW, DECK, DECK)
	var m2 := roundi(tl / 4.0)
	for j in m2 + 1:
		var x := lerpf(-tl * 0.5 + 0.4, tl * 0.5 - 0.4, float(j) / m2)
		_bent(near, c + n * x, n, HW, Y.rng.randi() % 13, j % 2 == 0)
		for sd in [-1.0, 1.0]:
			if sd > 0.0 or absf(x) > HW + 0.6:
				_pile(Y, near, far, c + n * x + d * (HW + 0.3) * sd, DECK + 0.95)
	_curb(Y, near, c - n * tl * 0.5 + d * (HW - 0.06), n, tl)
	for sd in [-1.0, 1.0]:
		_curb(Y, near, c + n * sd * (HW + 0.3) - d * (HW - 0.06), n * sd, tl * 0.5 - HW - 0.4)
		_ladder(near, c + n * sd * (tl * 0.5 - 2.6) + d * (HW + 0.09), d)
		_lamp(Y, near, far, c + n * sd * (tl * 0.5 - 0.4), -n * sd)
		_cleat(near, c + n * sd * (tl * 0.5 - 1.6) + d * (HW - 0.35), n)
		_cleat(near, c + n * sd * 3.0 + d * (HW - 0.35), n)
	_coil(Y, near, c + n * 1.2 + d * 0.9)
	_crates(Y, near, c - n * (tl * 0.5 - 1.4) - d * 0.9, n)
	_flush(Y, near, sol, far)

static func _finger(Y: Yard, near: Buf, sol: Buf, far: Buf, a: Vector2, d: Vector2) -> void:
	var n := _left(d)
	_deck(Y, near, sol, a, d, FL, FW, DECK, DECK)
	for x in [3.6, 7.2, FL - 0.45]:
		_bent(near, a + d * x, d, FW, Y.rng.randi() % 13, x > 4.0)
		for sd in [-1.0, 1.0]:
			_pile(Y, near, far, a + d * x + n * (FW + 0.26) * sd, DECK + (0.9 if x > 9.0 else -0.6), 0.16)
	for sd in [-1.0, 1.0]:
		for x in [0.9, 5.4, FL - 1.2]:
			_cleat(near, a + d * x + n * (FW - 0.13) * sd, d)
	_ladder(near, a + d * (FL + 0.02), d)

static func _flush(Y: Yard, near: Buf, sol: Buf, far: Buf) -> void:
	_mi(Y, sol.mesh(Y.mat), "sol", 0.0, R_FAR, true)
	_mi(Y, near.mesh(Y.mat), "pres", 0.0, R_NEAR, true)
	_mi(Y, far.mesh(Y.mat), "loin", R_NEAR, 700.0, false)

# ---------------------------------------------------------------- bateaux
## Bateaux a quai : [modele, coloris, position, cap (rad autour de Y), amarres [[point du ponton, point du bateau]...]]
static func berths() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5113
	var out := []
	var deckn := ["voilier", "voilier", "deux_moteurs", "voilier", "zodiac_a", "deux_moteurs", "voilier", "catamaran", "zodiac_b", "voilier"]
	var k := 0
	for e in piers():
		var a: Vector2 = e[0]
		var d: Vector2 = e[1]
		var L: float = e[2]
		var n := _left(d)
		var fing := _fingers(L)
		for x in fing:
			for sd in [-1.0, 1.0]:
				var used := 0.0       # largeur prise dans la case, entre cet appontement et le suivant
				for s in [1.0, -1.0]:
					if rng.randf() > 0.62:
						continue
					var nm: String = deckn[k % deckn.size()]
					k += 1
					var md: Dictionary = BoatFleet.MODELS[nm]
					var B: float = md.B
					# un multicoque prend presque toute la case : seulement cote terre du premier, sans voisin en face
					if B > 5.0 and (s < 0.0 or x + STEP < L - 9.0):
						nm = "voilier"
						md = BoatFleet.MODELS[nm]
						B = md.B
					used += B
					var gap := 0.42
					var off := FW + 0.26 + 0.17 + gap + B * 0.5
					var lat := HW + 1.1 + float(md.L) * 0.5
					var p: Vector2 = a + d * (x + off * s) + n * sd * lat
					var bow := 1.0 if rng.randf() < 0.75 else -1.0    # 1 : etrave vers le ponton
					var f: Vector2 = -n * sd * bow
					var yaw := atan2(-f.x, -f.y)
					var lines := []
					var edge: Vector2 = a + d * (x + (FW - 0.13) * s)
					var hull: Vector2 = a + d * (x + (off - B * 0.36) * s)
					var base := HW + 0.09
					for q in [[0.9, -0.42], [FL - 1.2, 0.36], [5.4, -0.12]]:
						lines.append([edge + n * sd * (base + float(q[0])), hull + n * sd * (lat + float(md.L) * float(q[1]))])
					out.append([nm, rng.randi() % int(BoatFleet.VARIANTS[nm]), p, yaw, lines])
		if e[5]:
			# yacht en tete de ponton
			var md: Dictionary = BoatFleet.MODELS["yacht"]
			var c := a + d * (L + HW)
			var off := HW + 0.3 + 0.19 + 0.6 + float(md.B) * 0.5
			var lines := []
			for sd in [-1.0, 1.0]:
				lines.append([c + n * sd * (float(e[4]) * 0.5 - 1.6) + d * (HW - 0.35), c + n * sd * 16.0 + d * (off - float(md.B) * 0.4)])
				lines.append([c + n * sd * 3.0 + d * (HW - 0.35), c + n * sd * 9.0 + d * (off - float(md.B) * 0.46)])
			out.append(["yacht", 0, c + d * off, atan2(-n.x, -n.y), lines])
	return out

static func _freeboard(nm: String) -> float:
	return {"yacht": 2.0, "zodiac_a": 0.55, "zodiac_b": 0.4, "catamaran": 1.25}.get(nm, 0.95)

## Amarres (avec leur mou) et pare-battages d'un bateau : un maillage, le bout cote bateau suit la houle
static func _lines(mat: Material, b: Array, ce: Vector3) -> ArrayMesh:
	var bf := Buf.new()
	var fb := _freeboard(b[0])
	for q in b[4]:
		var a := _v3(q[0], DECK + 0.1) - ce
		var z := _v3(q[1], fb) - ce
		var sag := 0.06 * a.distance_to(z)
		var prev := a
		for s in 6:
			var t := (s + 1) / 6.0
			var p := a.lerp(z, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
			bf.tube(prev, p, 0.016, 5, Color(0.62, 0.58, 0.48), 4, 1.0 - s / 6.0, 1.0 - t)
			prev = p
	# pare-battages entre la coque et le ponton
	var md: Dictionary = BoatFleet.MODELS[b[0]]
	var f := Vector2(-sin(b[3]), -cos(b[3]))
	var sd := _left(f)
	var c: Vector2 = b[2]
	if sd.dot((b[4][0][0] as Vector2) - c) < 0.0:
		sd = -sd
	if b[0] != "yacht" and not String(b[0]).begins_with("zodiac"):
		for x in [-0.2, 0.05, 0.27]:
			var p := _v3(c + f * float(md.L) * x + sd * (float(md.B) * 0.5 + 0.1), 0.0) - ce
			bf.tube(p + Vector3(0, 0.15, 0), p + Vector3(0, 0.72, 0), 0.11, 8, Color(0.75, 0.75, 0.72), 4, 0.0, 0.0)
			bf.tube(p + Vector3(0, 0.72, 0), p + Vector3(0, 1.05, 0) - _v3(sd, 0) * 0.12, 0.01, 4, Color(0.62, 0.58, 0.48), 4, 0.0, 0.0)
	return bf.mesh(mat)

## Port complet : pontons et bateaux
static func build() -> Pontons:
	var r := Pontons.new()
	r.name = "Pontons"
	var Y := Yard.new()
	Y.root = r
	Y.mat = _mat()
	Y.plank = _plank_mesh(Y.mat)
	Y.rng.seed = 4021
	for e in piers():
		_pier(Y, e)
	var i := 0
	for b in berths():
		var nm: String = b[0]
		var md: Dictionary = BoatFleet.MODELS[nm]
		var p := _v3(b[2], 0.0)
		var hull := BoatFleet.instance(nm, 900.0, b[1])
		hull.position = p + Vector3(0, float(BoatFleet.LIFT.get(nm, 0.0)), 0)
		hull.rotation.y = b[3]
		r.add_child(hull)
		var ln := _mi(Y, _lines(Y.mat, b, p), "amarres", 0.0, 110.0, false)
		ln.position = p
		r.boats.append({"hull": hull, "lines": ln, "pos": b[2], "yaw": b[3], "amp": float(md.amp) * 0.35, "w": md.w, "phase": i * 1.93, "lift": float(BoatFleet.LIFT.get(nm, 0.0)), "h": 0.0, "to": 0.0})
		i += 1
	return r

## La carte precalculee (lieux.scn) porte encore les anciens pontons plats, fondus dans les maillages des quais :
## on pose a leur place les memes maillages sans ponton. Rien a faire si un noeud manque.
static func clean_map(map: Node) -> void:
	var port := map.find_child("DiguePorts", true, false) if map != null else null
	var r: Resource = load("res://maps/bretagne/ports_sans_ponton.res")
	if port == null or r == null:
		return
	var meshes: Dictionary = r.get_meta("meshes")
	for k: String in meshes:
		var mi := port.get_node_or_null(NodePath(k)) as MeshInstance3D
		if mi == null:
			continue
		if meshes[k] == null:
			mi.queue_free()
			continue
		var m: ArrayMesh = meshes[k]
		m.surface_set_material(0, mi.mesh.surface_get_material(0))
		mi.mesh = m

## [a, b, demi_largeur, hauteur_du_dessus, message], repere de build()
static func obstacles() -> Array:
	var out := []
	for e in piers():
		var a: Vector2 = e[0]
		var d: Vector2 = e[1]
		var L: float = e[2]
		var n := _left(d)
		out.append([a, a + d * RAMP, 1.6, float(e[3]) + 1.0, MSG])
		out.append([a + d * RAMP, a + d * (L + HW), HW + 0.45, DECK, MSG])
		var c := a + d * (L + HW)
		var t: float = float(e[4]) * 0.5 - HW
		out.append([c - n * t, c + n * t, HW + 0.45, DECK, MSG])
		for x in _fingers(L):
			var q: Vector2 = a + d * x
			var f := HW + FL - FW
			out.append([q - n * f, q + n * f, FW + 0.4, DECK, MSG])
	for b in berths():
		var md: Dictionary = BoatFleet.MODELS[b[0]]
		var hb := float(md.B) * 0.5
		var f := Vector2(-sin(b[3]), -cos(b[3])) * maxf(float(md.L) * 0.5 - hb, 0.05)
		out.append([b[2] - f, b[2] + f, hb, 0.8 + float(md.B) * 0.2, "Dans un bateau !"])
	return out

## Bateaux a quai : ils montent avec l'eau du bassin et roulent un peu. Quatre mesures de la mer par image, pas plus.
class Pontons extends Node3D:
	const NEAR2 := 300.0 * 300.0
	const PER_FRAME := 4
	var boats: Array = []
	var _i := 0
	var _t := 0.0

	func update(dt: float, waves, t: float, cam: Vector3) -> void:
		if boats.is_empty():
			return
		_t += dt
		var o := global_position
		var c := Vector2(cam.x - o.x, cam.z - o.z)
		var left := PER_FRAME
		var k := 1.0 - exp(-6.0 * dt)
		for j in boats.size():
			var b: Dictionary = boats[_i]
			_i = (_i + 1) % boats.size()
			if c.distance_squared_to(b.pos) > NEAR2:
				continue
			b.to = waves.height(o.x + b.pos.x, o.z + b.pos.y, t)
			left -= 1
			if left == 0:
				break
		for b in boats:
			if c.distance_squared_to(b.pos) > NEAR2:
				continue
			b.h = lerpf(b.h, b.to, k)
			var hull: Node3D = b.hull
			hull.position.y = b.h + b.lift
			hull.rotation = Vector3(sin(_t * b.w * 0.63 + b.phase * 1.7) * b.amp * 0.3, b.yaw, sin(_t * b.w + b.phase) * b.amp)
			(b.lines as GeometryInstance3D).set_instance_shader_parameter("heave", b.h)
