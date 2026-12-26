extends RefCounted
## Ferry à passagers (25 déc., remi : « je ne vois jamais de ferry en mer ») : 46 m, tout en code, deux livrées.
## Proue vers -Z, centré en x/z, flottaison à y = 0 (comme boat_fleet.gd). Un appel de dessin par matériau ;
## garde-corps, bancs et petites pièces disparaissent au loin.

const Batch := preload("res://scripts/world/boat_batch.gd")
const PAINT := "res://shaders/ferry_paint.gdshader"
const NOISE := "res://assets/fx/spray_noise.png"
const FONT := "res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf"

const L := 46.0
const B := 10.4
const TOP := 7.2                 # m : dessus du pont supérieur (collision)
const FAR := 3600.0              # portée de visibilité
const DETAIL := 420.0            # portée des petites pièces
const LIVERIES := [
	{"name": "KORRIGAN", "hull": Color(0.025, 0.085, 0.19), "band": Color(0.86, 0.3, 0.16)},
	{"name": "MORGANE", "hull": Color(0.36, 0.035, 0.035), "band": Color(0.05, 0.13, 0.24)},
]
## Coque par couples : z, demi-largeur au pont, demi-largeur à la flottaison, hauteur du pavois.
const SECTIONS := [
	[-23.0, 0.12, 0.05, 5.0], [-21.6, 1.35, 0.45, 4.85], [-19.5, 2.75, 1.25, 4.6], [-16.5, 4.05, 2.55, 4.25],
	[-13.0, 4.85, 3.85, 3.95], [-8.5, 5.2, 4.75, 3.75], [-2.0, 5.2, 5.0, 3.65], [8.0, 5.2, 5.0, 3.65],
	[16.0, 5.1, 4.8, 3.65], [21.0, 4.85, 4.4, 3.65], [23.0, 4.7, 4.1, 3.65],
]
const DECK_Y := 2.75

static func build(livery: int) -> Node3D:
	var lv: Dictionary = LIVERIES[livery % LIVERIES.size()]
	var root := Node3D.new()
	root.name = "Ferry_%s" % lv.name
	var white := _paint(Color(0.84, 0.85, 0.84), 0.38, false)
	var hull := _paint(lv.hull, 0.34, true)
	var band := _paint(lv.band, 0.4, false)
	var deck := _paint(Color(0.2, 0.27, 0.27), 0.85, false)
	var grey := _paint(Color(0.45, 0.47, 0.48), 0.5, false)
	var orange := _paint(Color(0.8, 0.22, 0.04), 0.45, false)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.02, 0.035, 0.045)
	glass.metallic_specular = 0.9
	glass.roughness = 0.08
	var big := Batch.new()
	var small := Batch.new()
	big.add(_hull_mesh(), Transform3D.IDENTITY, hull)
	big.add(_deck_mesh(DECK_Y), Transform3D.IDENTITY, deck)
	# bourrelet de défense le long de la coque
	for s in [-1.0, 1.0]:
		for i in range(3, SECTIONS.size() - 1):
			big.tube(Vector3(s * SECTIONS[i][1], 2.72, SECTIONS[i][0]), Vector3(s * SECTIONS[i + 1][1], 2.72, SECTIONS[i + 1][0]), 0.13, 0.13, grey, 6)
	# salon principal, pont supérieur, passerelle : façades avant inclinées, angles abattus
	_house(big, 4.55, -13.2, 17.0, DECK_Y - 0.1, 5.75, 1.5, 0.9, white)
	_house(big, 4.95, -13.0, 20.4, 5.75, 5.95, 0.0, 0.9, white)          # débord du pont supérieur
	_house(big, 4.88, -12.9, 20.3, 5.95, 5.98, 0.0, 0.9, deck)
	_house(big, 3.55, -11.3, 3.6, 5.95, 8.35, 0.9, 0.8, white)
	_house(big, 3.95, -11.6, 4.2, 8.35, 8.52, 0.0, 0.8, white)
	_house(big, 2.9, -9.9, -3.6, 8.52, 10.75, 0.75, 0.7, white)
	_house(big, 3.35, -10.2, -3.1, 10.75, 10.92, 0.0, 0.7, white)
	# ailerons de passerelle
	big.box(Vector3(0.0, 8.62, -7.4), Vector3(9.6, 0.16, 1.7), white)
	for s in [-1.0, 1.0]:
		big.box(Vector3(s * 4.75, 9.15, -7.4), Vector3(0.1, 1.0, 1.7), white)
		big.box(Vector3(s * 3.85, 9.15, -8.2), Vector3(1.9, 1.0, 0.1), white)
	# vitres : grandes baies du salon, hublots de coque, étage, passerelle panoramique
	for s in [-1.0, 1.0]:
		var z := -10.6
		while z < 15.8:
			big.box(Vector3(s * 4.55, 4.45, z), Vector3(0.09, 1.05, 1.5), glass)
			small.box(Vector3(s * 4.545, 4.45, z), Vector3(0.07, 1.2, 1.65), grey)
			z += 2.05
		z = -9.2
		while z < 2.8:
			big.box(Vector3(s * 3.55, 7.35, z), Vector3(0.09, 0.95, 1.35), glass)
			z += 1.85
		big.box(Vector3(s * 2.9, 9.85, -6.4), Vector3(0.09, 0.95, 4.3), glass)
		for k in 4:
			small.box(Vector3(s * 2.92, 9.85, -8.0 + 1.1 * k), Vector3(0.1, 1.0, 0.09), white)
		z = -9.0
		while z < 17.0:
			small.add(_disc(0.24), Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(s * 5.14, 1.85, z)), glass)
			z += 2.6
		small.box(Vector3(s * 4.57, 3.85, 16.35), Vector3(0.08, 2.0, 0.95), grey)     # porte
	_front_glass(big, 3.6, -13.2, 1.5, DECK_Y - 0.1, 5.75, 4.45, 1.0, 0.9, 5, glass)
	_front_glass(big, 2.7, -11.3, 0.9, 5.95, 8.35, 7.35, 0.95, 0.0, 4, glass)
	_front_glass(big, 2.15, -9.9, 0.75, 8.52, 10.75, 9.85, 0.95, 0.0, 5, glass)
	# cheminées jumelles à bande de couleur
	for s in [-1.0, 1.0]:
		big.add(_taper(1.5, 3.4, 1.25, 2.6, 3.4), Transform3D(Basis.IDENTITY, Vector3(s * 2.6, 5.95, 8.4)), hull)
		big.add(_taper(1.5, 3.12, 1.44, 2.96, 0.75), Transform3D(Basis.IDENTITY, Vector3(s * 2.6, 7.35, 8.44)), band)
		small.tube(Vector3(s * 2.6, 9.3, 8.7), Vector3(s * 2.6, 9.95, 8.95), 0.2, 0.2, grey, 8)
	# canots de sauvetage et bossoirs
	for s in [-1.0, 1.0]:
		big.ball(Vector3(s * 4.35, 7.35, 0.4), 1.0, orange, 12, Vector3(0.85, 0.72, 2.7))
		small.box(Vector3(s * 4.35, 7.42, 0.4), Vector3(1.74, 0.1, 5.0), white)
		for dz in [-1.7, 2.5]:
			small.tube(Vector3(s * 3.6, 5.95, dz), Vector3(s * 3.75, 8.5, dz), 0.09, 0.08, white, 6)
			small.tube(Vector3(s * 3.75, 8.5, dz), Vector3(s * 4.5, 8.65, dz), 0.08, 0.06, white, 6)
			small.tube(Vector3(s * 4.4, 8.63, dz), Vector3(s * 4.4, 7.9, dz), 0.02, 0.02, grey, 4)
		for k in 3:                                                                     # radeaux
			var rz := 11.6 + 1.7 * k
			small.tube(Vector3(s * 4.3, 6.35, rz), Vector3(s * 4.3, 6.35, rz + 1.2), 0.33, 0.33, white, 10)
	# mât radar
	big.tube(Vector3(0.0, 10.9, -5.0), Vector3(0.0, 15.2, -4.6), 0.17, 0.09, white, 8)
	small.tube(Vector3(-1.3, 13.3, -4.75), Vector3(1.3, 13.3, -4.75), 0.05, 0.05, white, 6)
	small.box(Vector3(0.0, 12.35, -5.35), Vector3(2.3, 0.16, 0.24), white)
	small.box(Vector3(0.0, 12.15, -5.2), Vector3(0.5, 0.3, 0.6), grey)
	small.ball(Vector3(-1.7, 11.45, -4.2), 0.45, white, 10)
	small.ball(Vector3(1.7, 11.3, -4.2), 0.32, white, 10)
	# bancs du pont supérieur et équipement de pont
	for r in 5:
		for s in [-1.0, 1.0]:
			small.box(Vector3(s * 1.5, 6.4, 11.4 + 1.6 * r), Vector3(2.3, 0.08, 0.5), band)
			small.box(Vector3(s * 1.5, 6.72, 11.67 + 1.6 * r), Vector3(2.3, 0.5, 0.06), band)
			small.box(Vector3(s * 1.5, 6.17, 11.4 + 1.6 * r), Vector3(1.9, 0.42, 0.08), grey)
	small.box(Vector3(0.0, 3.1, -16.6), Vector3(1.5, 0.75, 1.0), grey)                # guindeau
	for s in [-1.0, 1.0]:
		small.tube(Vector3(s * 0.95, 3.2, -16.6), Vector3(s * 1.45, 3.2, -16.6), 0.42, 0.42, grey, 10)
		for bz in [-18.3, -14.8, 18.6, 21.4]:
			small.tube(Vector3(s * 2.0, 2.75, bz), Vector3(s * 2.0, 3.3, bz), 0.15, 0.15, grey, 8)
	small.box(Vector3(0.0, 3.25, 23.02), Vector3(5.6, 1.1, 0.14), grey)                # porte arrière
	# garde-corps du pont supérieur, de la plage arrière et du toit de l'étage
	_rail(small, [Vector2(-3.3, -12.7), Vector2(-4.75, -11.4), Vector2(-4.75, 20.2), Vector2(4.75, 20.2), Vector2(4.75, -11.4), Vector2(3.3, -12.7), Vector2(-3.3, -12.7)], 5.96, white)
	_rail(small, [Vector2(-3.7, -2.8), Vector2(-3.7, 4.0), Vector2(3.7, 4.0), Vector2(3.7, -2.8)], 8.5, white)
	# feux de route : rouge à bâbord, vert à tribord, blanc au mât
	_lamp(small, Vector3(-4.82, 9.75, -8.0), Color(1.0, 0.05, 0.03))
	_lamp(small, Vector3(4.82, 9.75, -8.0), Color(0.03, 0.9, 0.3))
	_lamp(small, Vector3(0.0, 15.3, -4.6), Color(1.0, 0.96, 0.85))
	big.commit(root, FAR, true)
	small.commit(root, DETAIL)
	_names(root, lv.name)
	return root

static func _paint(c: Color, rough: float, is_hull: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(PAINT)
	m.set_shader_parameter("base", c)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("hull", 1.0 if is_hull else 0.0)
	m.set_shader_parameter("noise_tex", load(NOISE))
	return m

static func _lamp(b: Batch, p: Vector3, c: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 2.5
	b.ball(p, 0.13, m, 8)

static func _disc(r: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = 0.1
	c.radial_segments = 12
	c.rings = 1
	return c

## Garde-corps : trois lisses et un montant tous les 1,6 m environ.
static func _rail(b: Batch, pts: Array, y: float, mat: Material) -> void:
	for i in pts.size() - 1:
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[i + 1]
		for h in [0.4, 0.75, 1.1]:
			b.tube(Vector3(p.x, y + h, p.y), Vector3(q.x, y + h, q.y), 0.025, 0.025, mat, 4)
		var n := maxi(1, roundi(p.distance_to(q) / 1.6))
		for k in n:
			var r := p.lerp(q, float(k) / float(n))
			b.tube(Vector3(r.x, y, r.y), Vector3(r.x, y + 1.12, r.y), 0.03, 0.03, mat, 4)

static func _names(root: Node3D, text: String) -> void:
	var tm := TextMesh.new()
	tm.text = text
	var fv := FontVariation.new()
	fv.base_font = load(FONT)
	fv.spacing_glyph = 5
	tm.font = fv
	tm.font_size = 64
	tm.pixel_size = 0.018
	tm.depth = 0.03
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.88, 0.89, 0.88)
	m.roughness = 0.5
	tm.material = m
	# flancs avant (suivent la coque entre deux couples) et tableau arrière
	var a: Array = SECTIONS[4]
	var c: Array = SECTIONS[5]
	for s in [-1.0, 1.0]:
		var p := Vector3(s * (float(a[1]) + float(c[1])) * 0.5, 3.2, (float(a[0]) + float(c[0])) * 0.5)
		var out := Vector3(s * (float(c[0]) - float(a[0])), 0.0, -(float(c[1]) - float(a[1]))).normalized()
		_text(root, tm, p + out * 0.05, out, 0.62)
	_text(root, tm, Vector3(0.0, 1.5, 23.06), Vector3(0, 0, 1), 0.7)

static func _text(root: Node3D, tm: TextMesh, p: Vector3, out: Vector3, k: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.transform = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out).scaled(Vector3.ONE * k), p)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = DETAIL
	root.add_child(mi)

# --- maillages ----------------------------------------------------------------------------------

## Face à quatre sommets dont la normale regarde du côté de `out`.
static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length() < 1.0e-5:
		n = (c - a).cross(d - a)
	n = n.normalized()
	var v := [a, b, c, d]
	if n.dot(out) < 0.0:
		n = -n
		v = [d, c, b, a]
	for i in [0, 2, 1, 0, 3, 2]:   # Godot : face avant en sens horaire
		s.set_normal(n)
		s.add_vertex(v[i])

static func _ring(i: int, side: float) -> Array:
	var q: Array = SECTIONS[i]
	var z: float = q[0]
	var hd: float = q[1]
	var hw: float = q[2]
	var top: float = q[3]
	var rake := 1.6 if i == 0 else (0.7 if i == 1 else 0.0)   # étrave élancée
	return [Vector3(side * hw * 0.55, -2.2, z + rake * 1.7), Vector3(side * hw * 0.92, -1.0, z + rake * 1.3), Vector3(side * hw, 0.0, z + rake),
		Vector3(side * lerpf(hw, hd, 0.55), 1.4, z + rake * 0.55), Vector3(side * hd, 2.7, z + rake * 0.2), Vector3(side * hd * 1.01, top, z)]

static func _hull_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		for i in SECTIONS.size() - 1:
			var r0 := _ring(i, side)
			var r1 := _ring(i + 1, side)
			for k in r0.size() - 1:
				_quad(s, r0[k], r1[k], r1[k + 1], r0[k + 1], Vector3(side, 0.0, -0.05))
			# face intérieure du pavois
			var ins := Vector3(-side * 0.12, 0.0, 0.0)
			_quad(s, r0[4] + ins, r1[4] + ins, r1[5] + ins, r0[5] + ins, Vector3(-side, 0.0, 0.0))
			_quad(s, r0[5] + ins, r1[5] + ins, r1[5], r0[5], Vector3.UP)
	# étrave et tableau
	var a := _ring(0, -1.0)
	var b := _ring(0, 1.0)
	var c := _ring(SECTIONS.size() - 1, -1.0)
	var d := _ring(SECTIONS.size() - 1, 1.0)
	for k in a.size() - 1:
		_quad(s, a[k], b[k], b[k + 1], a[k + 1], Vector3(0, 0, -1))
		_quad(s, c[k], d[k], d[k + 1], c[k + 1], Vector3(0, 0, 1))
	s.index()   # comme les primitives de BoatBatch : un lot ne mélange pas maillages indexés ou non
	return s.commit()

static func _deck_mesh(y: float) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SECTIONS.size() - 1:
		var p: Array = SECTIONS[i]
		var q: Array = SECTIONS[i + 1]
		_quad(s, Vector3(-p[1], y, p[0]), Vector3(p[1], y, p[0]), Vector3(q[1], y, q[0]), Vector3(-q[1], y, q[0]), Vector3.UP)
	s.index()   # comme les primitives de BoatBatch : un lot ne mélange pas maillages indexés ou non
	return s.commit()

## Roof à façade avant inclinée (rake = recul du haut, m) et angles avant abattus (cut, m).
static func _house(b: Batch, hw: float, z0: float, z1: float, y0: float, y1: float, rake: float, cut: float, mat: Material) -> void:
	var low := _outline(hw, z0, z1, cut)
	var high := _outline(hw, z0 + rake, z1, cut)
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid := Vector2(0.0, (z0 + z1) * 0.5)
	var n := low.size()
	for i in n:
		var j := (i + 1) % n
		var m2: Vector2 = (low[i] + low[j]) * 0.5 - mid
		var e: Vector2 = (low[j] - low[i]).orthogonal()
		if e.dot(m2) < 0.0:
			e = -e
		_quad(s, _v3(low[i], y0), _v3(low[j], y0), _v3(high[j], y1), _v3(high[i], y1), Vector3(e.x, 0.0, e.y))
	for i in range(1, n - 1):
		_quad(s, _v3(high[0], y1), _v3(high[i], y1), _v3(high[i + 1], y1), _v3(high[i + 1], y1), Vector3.UP)
		_quad(s, _v3(low[0], y0), _v3(low[i], y0), _v3(low[i + 1], y0), _v3(low[i + 1], y0), Vector3.DOWN)
	s.index()
	b.add(s.commit(), Transform3D.IDENTITY, mat)

static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

static func _outline(hw: float, z0: float, z1: float, cut: float) -> Array:
	return [Vector2(-hw + cut, z0), Vector2(hw - cut, z0), Vector2(hw, z0 + cut), Vector2(hw, z1), Vector2(-hw, z1), Vector2(-hw, z0 + cut)]

## Vitres de la façade avant d'un roof, dans le plan incliné.
static func _front_glass(b: Batch, hw: float, z0: float, rake: float, y0: float, y1: float, y: float, h: float, gap: float, n: int, mat: Material) -> void:
	var ang := atan2(rake, y1 - y0)
	var w := 2.0 * hw / float(n)
	for i in n:
		var x := -hw + w * (float(i) + 0.5)
		var z := z0 + rake * (y - y0) / (y1 - y0)
		b.box(Vector3(x, y, z), Vector3(w - 0.12 - gap * 0.1, h, 0.09), mat, Basis(Vector3.RIGHT, ang))

## Tronc de pyramide posé sur y = 0 (base w0 x l0, sommet w1 x l1, hauteur h).
static func _taper(w0: float, l0: float, w1: float, l1: float, h: float) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := [Vector3(-w0, 0, -l0) * 0.5, Vector3(w0, 0, -l0) * 0.5, Vector3(w0, 0, l0) * 0.5, Vector3(-w0, 0, l0) * 0.5]
	var hi: Array = []
	for p: Vector3 in [Vector3(-w1, 0, -l1), Vector3(w1, 0, -l1), Vector3(w1, 0, l1), Vector3(-w1, 0, l1)]:
		hi.append(p * 0.5 + Vector3(0.0, h, 0.0))
	for i in 4:
		var j := (i + 1) % 4
		_quad(s, lo[i], lo[j], hi[j], hi[i], lo[i] + lo[j])
	_quad(s, hi[0], hi[1], hi[2], hi[3], Vector3.UP)
	s.index()   # comme les primitives de BoatBatch : un lot ne mélange pas maillages indexés ou non
	return s.commit()
