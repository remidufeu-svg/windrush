extends RefCounted
## Phare P4 de la map Bretagne : tour octogonale blanche à lanterne rouge, maison de gardien
## et enclos de pierre. Tout est construit en code (mètres, Y haut, sol à y = 0, face -Z au large).
##   var n := preload("res://scripts/world/bretagne/phare_p4.gd").build()
## Trois niveaux de détail (visibility_range), une matière opaque et une matière verre.

const FOOTPRINT := Vector2(31.0, 27.0)
const FOUNDATION := 5.0
const HEIGHT := 23.6          # pointe du paratonnerre
const LAMP_Y := 18.75         # plan focal du feu
const LOD1_AT := 250.0
const LOD2_AT := 900.0

const DIR := "res://assets/textures/phare_p4/"
const T8 := 0.41421356        # tan(22,5 deg)
const HOUSE_POS := Vector3(9.2, 0.0, 5.4)
const HOUSE_ROT := 0.16

# matières (COLOR.a * 10)
const GRANIT := 0
const CHAUX := 1
const PEINT := 2
const ARDOISE := 3
const VITRE := 4
const OPTIQUE := 5
const DALLE := 6
const MOELLON := 7
const ZINC := 8

const C_BLANC := Color(0.86, 0.85, 0.81)
const C_TRIM := Color(0.80, 0.80, 0.77)
const C_ROUGE := Color(0.36, 0.028, 0.034)
const C_ROUGE_B := Color(0.28, 0.024, 0.032)
const C_GR := Color(0.5, 0.5, 0.5)
const C_FER := Color(0.10, 0.10, 0.105)

# enclos : (x, z), ouverture entre le dernier et le premier point (portail sud)
const ENCLOS := [Vector2(1.7, 12.2), Vector2(-6.5, 11.6), Vector2(-11.8, 7.2), Vector2(-13.2, -1.0),
	Vector2(-9.6, -7.6), Vector2(-1.0, -9.8), Vector2(8.0, -8.6), Vector2(15.4, -4.2),
	Vector2(17.4, 3.6), Vector2(15.8, 10.6), Vector2(9.0, 13.2), Vector2(4.5, 12.6)]


static func build(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "PhareP4"
	var mo := _mat_opaque()
	var mv := _mat_verre()
	for q in 3:
		var b := Kit.new()
		b.q = q
		b.rng.seed = 4100 + seed
		_tour(b)
		_galerie(b)
		_lanterne(b)
		_maison(b)
		_enclos(b)
		var mi := MeshInstance3D.new()
		mi.name = "LOD%d" % q
		mi.mesh = b.commit(mo, mv)
		mi.visibility_range_begin = [0.0, LOD1_AT, LOD2_AT][q]
		mi.visibility_range_end = [LOD1_AT, LOD2_AT, 0.0][q]
		mi.visibility_range_begin_margin = 0.0 if q == 0 else 8.0
		mi.visibility_range_end_margin = 8.0 if q < 2 else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var m := Marker3D.new()
	m.name = "Feu"
	m.position = Vector3(0, LAMP_Y, 0)
	root.add_child(m)
	return root


## Intensité du feu : 1 le jour, 4 à 8 au crépuscule et la nuit.
static func set_lamp(root: Node3D, k: float) -> void:
	var mi := root.get_node("LOD0") as MeshInstance3D
	(mi.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("lamp", k)


static func obstacles() -> Array:
	var o := [[Vector2(-0.1, 0), Vector2(0.1, 0), 4.2, HEIGHT, "Touché le phare"]]
	var h := Transform3D(Basis(Vector3.UP, HOUSE_ROT), HOUSE_POS)
	var a := h * Vector3(-2.2, 0, 0)
	var c := h * Vector3(3.6, 0, 0)
	o.append([Vector2(a.x, a.z), Vector2(c.x, c.z), 3.3, 7.0, "Touché la maison du gardien"])
	for i in ENCLOS.size() - 1:
		o.append([ENCLOS[i], ENCLOS[i + 1], 0.35, 1.25, "Touché le muret"])
	return o


static func _mat_opaque() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/phare_p4.gdshader")
	m.set_shader_parameter("tex_enduit", load(DIR + "enduit_n.jpg"))
	var a := "res://maps/porz_gwenn/tex/rock_albedo.res"
	var n := "res://maps/porz_gwenn/tex/rock_normal.res"
	if ResourceLoader.exists(a) and ResourceLoader.exists(n):
		m.set_shader_parameter("use_granite", true)
		m.set_shader_parameter("tex_granite", load(a))
		m.set_shader_parameter("nrm_granite", load(n))
	m.set_shader_parameter("granite_uv", 0.42)
	m.set_shader_parameter("granite_nk", 0.9)
	return m


static func _mat_verre() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/phare_p4_verre.gdshader")
	return m


# ------------------------------------------------------------------ tour

## Repère d'une face de l'octogone : x le long de la face, y haut, z vers l'extérieur.
static func _face(k: float) -> Transform3D:
	var a := k * PI / 4.0
	var n := Vector3(sin(a), 0, -cos(a))
	return Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), Vector3.ZERO)


## Corps à huit pans : prof = [[y, apothème], ...], holes[k] = [Rect2(x, y, l, h), ...].
static func _octo(b: Kit, prof: Array, cham: float, kind: int, col: Color, ledge: float, holes := {}) -> void:
	for k in 8:
		var fr := _face(k)
		var p := []
		for r in prof:
			p.append([r[0], r[1], r[1] * T8 - cham])
		b.wall(fr, p, holes.get(k, []), kind, col, ledge)
		if cham > 0.0:
			var f2 := _face(k - 1)
			for i in prof.size() - 1:
				var y0: float = prof[i][0]
				var y1: float = prof[i + 1][0]
				var a0: float = prof[i][1]
				var a1: float = prof[i + 1][1]
				b.ledge(ledge - y0, ledge - y1)
				b.quad(fr * Vector3(a0 * T8 - cham, y0, a0), f2 * Vector3(-a0 * T8 + cham, y0, a0),
					f2 * Vector3(-a1 * T8 + cham, y1, a1), fr * Vector3(a1 * T8 - cham, y1, a1),
					fr.basis.z + f2.basis.z, kind, col)
	b.no_ledge()


static func _apo(y: float) -> float:       # apothème du fût
	return lerpf(2.88, 2.16, (y - 5.75) / 10.35)


static func _tour(b: Kit) -> void:
	var q := b.q
	# fondations et soubassement de granit
	_octo(b, [[-FOUNDATION, 4.55], [0.12, 4.32]], 0.0, MOELLON, C_GR, 99.0)
	_octo(b, [[0.12, 4.32], [0.18, 4.26], [0.18, 3.98]], 0.0, GRANIT, C_GR * 1.05, 99.0)
	if q == 0:
		_assise(b, 4.02, 0.18, 0.62, 5)
	_octo(b, [[0.18, 3.98], [0.60, 3.96], [0.66, 3.88], [0.665, 3.5]] if q < 2 else [[0.12, 4.0], [0.66, 3.88]], 0.03, GRANIT, C_GR, 99.0)
	# base à refends : évasée au pied comme sur la photo
	var hb := {}
	var hf := {}
	if q < 2:
		hb = {0: [Rect2(-0.42, 2.55, 0.84, 1.45)], 2: [Rect2(-0.38, 2.6, 0.76, 1.3)],
			6: [Rect2(-0.38, 2.6, 0.76, 1.3)], 4: [Rect2(-0.56, 0.66, 1.12, 2.3)]}
		hf = {0: [Rect2(-0.34, 13.35, 0.68, 1.3), Rect2(-0.3, 7.5, 0.6, 1.1)], 2: [Rect2(-0.3, 11.0, 0.6, 1.1)],
			4: [Rect2(-0.32, 8.6, 0.64, 1.15), Rect2(-0.32, 13.35, 0.64, 1.3)], 6: [Rect2(-0.3, 9.7, 0.6, 1.1)]}
	var base := func(y: float) -> float:
		var u := clampf((y - 0.66) / 4.74, 0.0, 1.0)
		return 3.42 + 0.24 * (1.0 - u) + 0.20 * pow(maxf(0.0, 1.0 - u * 3.6), 2.0)
	var pr := []
	if q == 0:
		var n := 11
		var h := 4.74 / n
		for i in n:
			var y: float = 0.66 + i * h
			pr.append([y, base.call(y) - 0.05])
			pr.append([y + 0.045, base.call(y + 0.045)])
			pr.append([y + h - 0.03, base.call(y + h - 0.03)])
		pr.append([5.4, base.call(5.4) - 0.05])
	else:
		for y in [0.66, 1.3, 2.1, 5.4]:
			pr.append([y, base.call(y)])
	_octo(b, pr, 0.035 if q == 0 else 0.0, CHAUX, C_BLANC, 5.4, hb)
	# bandeau entre base et fût, dessus en plomb sombre
	if q < 2:
		_octo(b, [[5.40, 3.25], [5.40, 3.46], [5.44, 3.52], [5.52, 3.56], [5.56, 3.70], [5.70, 3.72]], 0.02, CHAUX, C_BLANC, 99.0)
		_octo(b, [[5.70, 3.72], [5.70, 3.76], [5.745, 3.76], [5.90, 2.84]], 0.0, ZINC, Color(0.17, 0.18, 0.19), 99.0)
	else:
		_octo(b, [[5.40, 3.25], [5.42, 3.72], [5.72, 3.74], [5.90, 2.84]], 0.0, ZINC, Color(0.30, 0.30, 0.31), 99.0)
	# fût lisse
	pr = []
	var rows: int = [18, 3, 1][q]
	for i in rows + 1:
		var y := lerpf(5.75, 15.72, float(i) / rows)
		pr.append([y, _apo(y)])
	_octo(b, pr, 0.05 if q == 0 else 0.0, CHAUX, C_BLANC, 16.1, hf)
	# percements
	if q < 2:
		for k in hb:
			for r in hb[k]:
				var ym: float = r.position.y + r.size.y * 0.5
				var tilt := atan2(base.call(r.position.y) - base.call(r.end.y), r.size.y)
				var f := _face(k) * Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(0, ym, base.call(ym)))
				if k == 4:
					_porte(b, f, r.size)
				else:
					_fenetre(b, f, r.size, 1)
		for k in hf:
			for r in hf[k]:
				var ym: float = r.position.y + r.size.y * 0.5
				var f := _face(k) * Transform3D(Basis(Vector3.RIGHT, -0.0695), Vector3(0, ym, _apo(ym)))
				_fenetre(b, f, r.size, 2 if r.position.y > 13.0 else 0)
	else:
		for w in [[0, 14.0, 0.36, 0.7], [0, 8.05, 0.3, 0.55], [2, 11.55, 0.3, 0.55], [4, 9.2, 0.32, 0.6], [4, 14.0, 0.32, 0.65], [6, 10.25, 0.3, 0.55]]:
			b.flat(_face(w[0]) * Transform3D(Basis(), Vector3(0, w[1], _apo(w[1]) + 0.06)), w[2], w[3], VITRE, C_FER)
		for w in [[0, 3.3, 0.42], [2, 3.25, 0.38], [6, 3.25, 0.38]]:
			b.flat(_face(w[0]) * Transform3D(Basis(), Vector3(0, w[1], base.call(w[1]) + 0.08)), w[2], 0.7, VITRE, C_FER)
		b.flat(_face(4) * Transform3D(Basis(), Vector3(0, 1.8, 3.8)), 0.56, 1.15, PEINT, C_ROUGE)
	# descente de paratonnerre en cuivre, sur une arête
	if q == 0:
		var e := _face(2.5)
		var pts := PackedVector3Array()
		var s := 1.0 / cos(PI / 8.0)
		pts.append(e * Vector3(0, 17.05, 3.16 * s))
		pts.append(e * Vector3(0, 16.8, 3.0 * s))
		pts.append(e * Vector3(0, 16.0, 2.2 * s))
		for i in 9:
			var y := lerpf(15.4, 5.95, i / 8.0)
			pts.append(e * Vector3(0, y, _apo(y) * s + 0.0))
			b.box(e * Transform3D(Basis(), Vector3(0, y - 0.3, _apo(y - 0.3) * s)), Vector3(0.09, 0.05, 0.05), 0.0, ZINC, Color(0.25, 0.27, 0.24))
		pts.append(e * Vector3(0, 5.76, 3.80 * s))
		pts.append(e * Vector3(0, 5.35, 3.44 * s))
		pts.append(e * Vector3(0, 0.7, 3.88 * s))
		b.tube(pts, 0.018, 5, ZINC, Color(0.23, 0.30, 0.25))


## Blocs de granit d'une assise, légèrement inégaux.
static func _assise(b: Kit, apo: float, y0: float, y1: float, n: int) -> void:
	for k in 8:
		if k == 4:
			continue
		var f := _face(k)
		var half := apo * T8 - 0.03
		var x := -half
		for i in n:
			var w := (2.0 * half) / n * b.rng.randf_range(0.85, 1.15)
			if i == n - 1 or x + w > half:
				w = half - x
			if w < 0.05:
				break
			b.stone(f * Transform3D(Basis(), Vector3(x + w * 0.5, (y0 + y1) * 0.5, apo - 0.12 + b.rng.randf_range(0.0, 0.03))),
				Vector3(w - 0.02, y1 - y0 - 0.02, 0.3), 0.025, b.gris(0.12))
			x += w


## Fenêtre à petits bois dans une baie. style 0 simple, 1 clé et claveaux, 2 fronton.
static func _fenetre(b: Kit, f: Transform3D, s: Vector2, style: int) -> void:
	var w := s.x * 0.5
	var h := s.y * 0.5
	var dp := 0.30
	b.baie(f, w, h, dp, CHAUX, C_BLANC)
	b.flat(f * Transform3D(Basis(), Vector3(0, 0, -dp + 0.03)), w, h, VITRE, C_FER)
	if b.q > 0:
		b.flat(f * Transform3D(Basis(), Vector3(0, 0, -dp + 0.07)), 0.03, h, PEINT, C_TRIM)
		b.flat(f * Transform3D(Basis(), Vector3(0, 0, -dp + 0.07)), w, 0.04, PEINT, C_TRIM)
		b.box(f * Transform3D(Basis(), Vector3(0, h + 0.1, 0.03)), Vector3(s.x + 0.32, 0.2, 0.14), 0.0, CHAUX, C_BLANC)
		b.box(f * Transform3D(Basis(), Vector3(0, -h - 0.06, 0.05)), Vector3(s.x + 0.46, 0.12, 0.24), 0.0, CHAUX, C_BLANC)
		return
	# dormant et croisillons
	var z := -dp + 0.06
	for sx in [-1.0, 1.0]:
		b.box(f * Transform3D(Basis(), Vector3(sx * (w - 0.03), 0, z)), Vector3(0.06, s.y, 0.08), 0.008, PEINT, C_TRIM)
	for yy in [-h + 0.04, 0.0, h - 0.03]:
		b.box(f * Transform3D(Basis(), Vector3(0, yy, z + (0.012 if yy == 0.0 else 0.0))), Vector3(s.x - 0.1, 0.07, 0.08), 0.008, PEINT, C_TRIM)
	b.box(f * Transform3D(Basis(), Vector3(0, 0, z - 0.01)), Vector3(0.03, s.y - 0.08, 0.04), 0.0, PEINT, C_TRIM)
	for yy in [-h * 0.5, h * 0.5]:
		b.box(f * Transform3D(Basis(), Vector3(0, yy, z - 0.01)), Vector3(s.x - 0.1, 0.028, 0.04), 0.0, PEINT, C_TRIM)
	# encadrement et appui
	for sx in [-1.0, 1.0]:
		b.box(f * Transform3D(Basis(), Vector3(sx * (w + 0.08), 0.02, 0.02)), Vector3(0.16, s.y + 0.04, 0.12), 0.018, CHAUX, C_BLANC)
	b.box(f * Transform3D(Basis(), Vector3(0, -h - 0.06, 0.05)), Vector3(s.x + 0.46, 0.12, 0.24), 0.02, CHAUX, C_BLANC)
	if style == 1:
		# plate-bande appareillée : cinq claveaux, clé saillante
		for i in 5:
			var x0 := -w - 0.16 + (s.x + 0.32) * i / 5.0
			var x1 := x0 + (s.x + 0.32) / 5.0
			var hh := 0.44 if i == 2 else 0.34
			b.extrude(f, [Vector2(x0 + 0.006, h - 0.0), Vector2(x1 - 0.006, h - 0.0), Vector2(x1 * 1.28 - 0.006, h + hh), Vector2(x0 * 1.28 + 0.006, h + hh)],
				-0.05, 0.13 if i == 2 else 0.085, CHAUX, C_BLANC)
	else:
		b.box(f * Transform3D(Basis(), Vector3(0, h + 0.10, 0.02)), Vector3(s.x + 0.32, 0.18, 0.13), 0.018, CHAUX, C_BLANC)
	if style == 2:
		b.box(f * Transform3D(Basis(), Vector3(0, h + 0.225, 0.06)), Vector3(s.x + 0.52, 0.07, 0.24), 0.015, CHAUX, C_BLANC)
		b.extrude(f, [Vector2(-w - 0.24, h + 0.26), Vector2(w + 0.24, h + 0.26), Vector2(0, h + 0.52)], 0.0, 0.10, CHAUX, C_BLANC)
		for sx in [-1.0, 1.0]:
			var ang := atan2(0.26, w + 0.24)
			b.box(f * Transform3D(Basis(Vector3.BACK, -sx * ang), Vector3(sx * (w + 0.24) * 0.5, h + 0.42, 0.07)),
				Vector3((w + 0.32) / cos(ang), 0.07, 0.24), 0.012, CHAUX, C_BLANC)


static func _porte(b: Kit, f: Transform3D, s: Vector2) -> void:
	var w := s.x * 0.5
	var h := s.y * 0.5
	b.baie(f, w, h, 0.42, CHAUX, C_BLANC)
	b.flat(f * Transform3D(Basis(), Vector3(0, 0, -0.40)), w, h, PEINT, C_ROUGE)
	if b.q > 0:
		return
	_vantail(b, f * Transform3D(Basis(), Vector3(0, -0.13, -0.36)), Vector2(s.x - 0.12, s.y - 0.30))
	b.flat(f * Transform3D(Basis(), Vector3(0, h - 0.13, -0.33)), w - 0.05, 0.09, VITRE, C_FER)
	# jambages de granit, linteau, fronton
	for sx in [-1.0, 1.0]:
		for i in 5:
			var ww := 0.30 if i % 2 == 0 else 0.22
			b.stone(f * Transform3D(Basis(), Vector3(sx * (w + ww * 0.5), -h + s.y * (i + 0.5) / 5.0, 0.03)), Vector3(ww, s.y / 5.0 - 0.012, 0.2), 0.02, b.gris(0.1))
	b.stone(f * Transform3D(Basis(), Vector3(0, h + 0.17, 0.05)), Vector3(s.x + 0.62, 0.34, 0.24), 0.025, b.gris(0.06))
	b.box(f * Transform3D(Basis(), Vector3(0, h + 0.38, 0.14)), Vector3(s.x + 0.86, 0.08, 0.42), 0.02, GRANIT, C_GR)
	b.extrude(f, [Vector2(-w - 0.4, h + 0.42), Vector2(w + 0.4, h + 0.42), Vector2(0, h + 0.80)], 0.0, 0.2, GRANIT, C_GR)
	# applique en fonte
	var lp := f * Transform3D(Basis(), Vector3(w + 0.55, 0.62, 0.0))
	b.tube(PackedVector3Array([lp * Vector3(0, 0, 0), lp * Vector3(0, 0.12, 0.12), lp * Vector3(0, 0.12, 0.26)]), 0.016, 5, PEINT, C_FER)
	b.lathe(lp * Transform3D(Basis(), Vector3(0, -0.12, 0.26)), [[0.0, 0.0], [0.07, 0.0], [0.09, 0.16], [0.14, 0.17], [0.04, 0.25], [0.0, 0.25]], 10, PEINT, C_FER)
	# perron : trois marches de granit qui descendent vers le sud
	for i in 3:
		var y := 0.66 - 0.2 * i
		var a := _face(4) * Transform3D(Basis(), Vector3(0, y - 0.11 - (0.5 if i == 2 else 0.0) * 0.0, 3.95 + 0.36 * i))
		b.stone(a, Vector3(2.1 + 0.3 * i, 0.22, 0.75), 0.03, b.gris(0.08))


## Vantail à planches peint en rouge, traverses et pentures.
static func _vantail(b: Kit, f: Transform3D, s: Vector2) -> void:
	var n := 6
	for i in n:
		var pw := s.x / n
		b.box(f * Transform3D(Basis(), Vector3(-s.x * 0.5 + pw * (i + 0.5), 0, b.rng.randf_range(0.0, 0.006))), Vector3(pw - 0.008, s.y, 0.04), 0.006, PEINT, C_ROUGE)
	for yy in [-s.y * 0.32, s.y * 0.32]:
		b.box(f * Transform3D(Basis(), Vector3(-0.06, yy, 0.03)), Vector3(s.x * 0.84, 0.05, 0.015), 0.0, PEINT, C_FER)
	b.lathe(f * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(s.x * 0.36, 0, 0.02)), [[0.0, 0.07], [0.03, 0.06], [0.03, 0.03], [0.012, 0.0]], 8, ZINC, Color(0.45, 0.33, 0.14))


# ------------------------------------------------------------------ galerie

static func _galerie(b: Kit) -> void:
	var q := b.q
	if q < 2:
		_octo(b, [[15.72, 2.17], [15.76, 2.24], [15.86, 2.25], [15.90, 2.18]], 0.0, CHAUX, C_BLANC, 99.0)
		b.ao = 0.7
		_octo(b, [[15.90, 2.15], [16.62, 2.13], [16.72, 2.20], [16.80, 2.34], [16.84, 2.36], [16.84, 2.86]], 0.0, CHAUX, C_BLANC, 99.0)
		b.ao = 1.0
		_octo(b, [[16.84, 2.86], [16.90, 2.95], [16.98, 2.98], [17.0, 3.1], [17.16, 3.12], [17.18, 3.08]], 0.0, CHAUX, C_BLANC, 99.0)
	else:
		b.ao = 0.6
		_octo(b, [[15.72, 2.16], [16.84, 2.3], [16.84, 2.9]], 0.0, CHAUX, C_BLANC, 99.0)
		b.ao = 1.0
		_octo(b, [[16.84, 2.9], [17.18, 3.1]], 0.0, CHAUX, C_BLANC, 99.0)
	_octo(b, [[17.18, 3.1], [17.20, 1.6]], 0.0, DALLE, C_GR * 0.95, 99.0)
	# consoles : une grande par arête (volute et goutte pendante), deux modillons par face
	if q < 2:
		for k in 8:
			var f := _face(k + 0.5) * Transform3D(Basis(), Vector3(0, 0, 2.2 / cos(PI / 8.0)))
			var pf := [Vector2(-0.12, 15.35), Vector2(0.05, 15.35), Vector2(0.10, 15.52), Vector2(0.09, 15.75)]
			if q == 0:
				for i in 7:
					var a := i / 6.0 * PI * 0.5
					pf.append(Vector2(0.09 + 0.62 * (1.0 - cos(a)), 15.9 + 0.72 * sin(a)))
				pf.append(Vector2(0.86, 16.62))
			else:
				pf.append(Vector2(0.3, 16.4))
				pf.append(Vector2(0.80, 16.62))
			pf.append(Vector2(0.86, 16.84))
			pf.append(Vector2(-0.12, 16.84))
			b.extrude_side(f, pf, 0.24, CHAUX, C_BLANC)
			if q == 0:
				b.lathe(f * Transform3D(Basis(), Vector3(0.0, 15.02, 0.0)), [[0.0, 0.0], [0.05, 0.02], [0.085, 0.09], [0.06, 0.17], [0.04, 0.2], [0.10, 0.25], [0.11, 0.34]], 8, CHAUX, C_BLANC)
				for sx in [-1.0, 1.0]:
					b.lathe(f * Transform3D(Basis(Vector3.BACK, -sx * PI * 0.5), Vector3(sx * 0.115, 16.68, 0.66)), [[0.13, 0.0], [0.13, 0.025], [0.085, 0.03], [0.07, 0.05], [0.0, 0.055]], 12, CHAUX, C_BLANC)
				var g := _face(k)
				for sx in [-0.42, 0.42]:
					b.extrude_side(g * Transform3D(Basis(), Vector3(sx, 0, 2.2)), [Vector2(-0.05, 16.42), Vector2(0.03, 16.42), Vector2(0.12, 16.58), Vector2(0.36, 16.68), Vector2(0.52, 16.72), Vector2(0.52, 16.84), Vector2(-0.05, 16.84)], 0.16, CHAUX, C_BLANC)
	# garde-corps
	var ap := 2.96
	var seg: int = [8, 4, 3][q]
	for k in 8:
		var f := _face(k)
		var half := ap * T8
		for j in ([0.45, 0.8, 1.14] if q < 2 else [1.1]):
			var r := (0.028 if j > 1.0 else 0.019) if q < 2 else 0.05
			b.tube(PackedVector3Array([f * Vector3(-half, 17.18 + j, ap), f * Vector3(half, 17.18 + j, ap)]), r, seg, PEINT, C_TRIM)
		var c := _face(k + 0.5) * Transform3D(Basis(), Vector3(0, 17.18, ap / cos(PI / 8.0)))
		if q == 0:
			b.lathe(c, [[0.10, 0.0], [0.10, 0.03], [0.05, 0.05], [0.045, 0.42], [0.06, 0.45], [0.045, 0.48], [0.042, 1.10], [0.065, 1.13], [0.065, 1.17], [0.03, 1.19], [0.055, 1.24], [0.05, 1.29], [0.0, 1.32]], 8, PEINT, C_TRIM)
			for sx in [-half / 3.0, half / 3.0]:
				b.tube(PackedVector3Array([f * Vector3(sx, 17.18, ap), f * Vector3(sx, 18.31, ap)]), 0.016, 6, PEINT, C_TRIM)
		else:
			b.tube(PackedVector3Array([c * Vector3.ZERO, c * Vector3(0, 1.3, 0)]), 0.05, 4, PEINT, C_TRIM)
	if q == 0:
		# corne de brume et antenne sur la rambarde
		var h := _face(0.5) * Transform3D(Basis(), Vector3(0, 17.5, 2.85))
		b.box(h, Vector3(0.34, 0.6, 0.26), 0.02, PEINT, Color(0.55, 0.56, 0.55))
		b.lathe(h * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.12, 0.13)), [[0.04, 0.0], [0.05, 0.12], [0.09, 0.22], [0.17, 0.30], [0.16, 0.30], [0.05, 0.16], [0.0, 0.16]], 14, PEINT, C_ROUGE)
		var a := _face(5.5) * Vector3(0, 17.2, 3.1)
		b.tube(PackedVector3Array([a, a + Vector3(0, 1.5, 0), a + Vector3(0.02, 4.2, 0)]), 0.014, 5, PEINT, C_TRIM)


# ------------------------------------------------------------------ lanterne

static func _lanterne(b: Kit) -> void:
	var q := b.q
	var ap := 1.62
	var y0 := 17.18
	var y1 := 18.42     # haut de la murette
	var y2 := 20.12     # haut du vitrage
	if q == 2:
		_octo(b, [[y0, ap + 0.05], [y1, ap + 0.05]], 0.0, PEINT, C_ROUGE, 99.0)
		_octo(b, [[y1, ap + 0.05], [y1 + 0.02, 0.0]], 0.0, PEINT, C_ROUGE_B, 99.0)
		for k in 8:
			var c := _face(k + 0.5) * Vector3(0, 0, ap / cos(PI / 8.0))
			b.tube(PackedVector3Array([c + Vector3(0, y1, 0), c + Vector3(0, y2, 0)]), 0.09, 3, PEINT, C_ROUGE)
		b.lathe(Transform3D(), [[0.44, 18.4], [0.50, 18.9], [0.30, 19.6]], 6, OPTIQUE, Color(0.5, 0.6, 0.55))
		_octo(b, [[y2 - 0.05, 1.5], [y2, 1.98], [20.30, 1.98], [21.45, 0.24], [21.95, 0.24], [22.1, 0.0]], 0.0, PEINT, C_ROUGE, 99.0)
		b.tube(PackedVector3Array([Vector3(0, 22, 0), Vector3(0, HEIGHT, 0)]), 0.05, 3, PEINT, C_FER)
		return
	# murette en tôle rivetée
	_octo(b, [[y0, ap + 0.10], [y0 + 0.14, ap + 0.10], [y0 + 0.17, ap + 0.03], [y1 - 0.12, ap + 0.03], [y1 - 0.08, ap + 0.10], [y1, ap + 0.12], [y1 + 0.02, ap - 0.12]], 0.0, PEINT, C_ROUGE, 99.0)
	b.ao = 0.55
	_octo(b, [[y1 + 0.02, ap - 0.12], [y1 - 0.25, ap - 0.12], [y1 - 0.25, 0.0]], 0.0, PEINT, Color(0.5, 0.5, 0.46), 99.0)
	b.ao = 1.0
	var half := ap * T8
	for k in 8:
		var f := _face(k)
		# montants d'angle
		var c := _face(k + 0.5)
		var s := ap / cos(PI / 8.0)
		b.box(c * Transform3D(Basis(), Vector3(0, (y1 + y2) * 0.5, s - 0.02)), Vector3(0.13, y2 - y1, 0.12), 0.02 if q == 0 else 0.0, PEINT, C_ROUGE_B)
		# vitrage
		for r in ([[y1, 19.27], [19.27, y2]] if q == 0 else [[y1, y2]]):
			b.verre(f * Vector3(-half, r[0], ap - 0.02), f * Vector3(half, r[0], ap - 0.02), f * Vector3(half, r[1], ap - 0.02), f * Vector3(-half, r[1], ap - 0.02), f.basis.z)
		if q == 0:
			b.box(f * Transform3D(Basis(), Vector3(0, 19.27, ap - 0.02)), Vector3(half * 2.0 - 0.1, 0.045, 0.06), 0.008, PEINT, C_ROUGE_B)
			for yy in [y1 + 0.04, y2 - 0.04]:
				b.box(f * Transform3D(Basis(), Vector3(0, yy, ap - 0.02)), Vector3(half * 2.0 - 0.1, 0.07, 0.08), 0.01, PEINT, C_ROUGE_B)
			# cadre et rivets du panneau, bouche d'aération ou porte
			var zz := ap + 0.035
			if k == 4:
				b.box(f * Transform3D(Basis(), Vector3(0, y0 + 0.62, zz)), Vector3(0.72, 1.0, 0.05), 0.012, PEINT, C_ROUGE_B)
				b.tube(PackedVector3Array([f * Vector3(0.24, y0 + 0.55, zz + 0.02), f * Vector3(0.24, y0 + 0.57, zz + 0.08), f * Vector3(0.24, y0 + 0.75, zz + 0.08), f * Vector3(0.24, y0 + 0.77, zz + 0.02)]), 0.012, 5, PEINT, C_FER)
			else:
				for sx in [-1.0, 1.0]:
					b.box(f * Transform3D(Basis(), Vector3(sx * 0.55, y0 + 0.64, zz - 0.005)), Vector3(0.07, 0.94, 0.025), 0.005, PEINT, C_ROUGE)
				if k % 2 == 0:
					b.lathe(f * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, y0 + 0.62, zz - 0.01)), [[0.15, 0.0], [0.15, 0.03], [0.115, 0.035], [0.11, 0.015], [0.0, 0.015]], 14, PEINT, C_ROUGE_B)
				for sx in [-1.0, 1.0]:
					for i in 5:
						b.box(f * Transform3D(Basis(), Vector3(sx * 0.55, y0 + 0.26 + 0.19 * i, zz + 0.01)), Vector3(0.026, 0.026, 0.014), 0.0, PEINT, C_ROUGE)
	# optique de Fresnel sur son socle
	b.lathe(Transform3D(), [[0.42, y1 - 0.25], [0.42, y1 - 0.18], [0.22, y1 - 0.12], [0.20, 18.2], [0.36, 18.24], [0.36, 18.30], [0.0, 18.30]], 14 if q == 0 else 6, PEINT, Color(0.16, 0.20, 0.17))
	var lp := []
	if q == 0:
		for i in 6:            # prismes du bas, tambour central, prismes du haut
			var y := 18.32 + 0.07 * i
			lp.append([0.385 + 0.012 * i, y])
			lp.append([0.435 + 0.012 * i, y + 0.055])
		lp.append_array([[0.475, 18.75], [0.52, 18.83], [0.535, 18.90], [0.52, 18.97], [0.475, 19.05]])
		for i in 8:
			var y := 19.07 + 0.07 * i
			var rr := 0.50 - 0.0042 * i * i
			lp.append([rr, y + 0.012])
			lp.append([rr - 0.055 - 0.004 * i, y + 0.066])
	else:
		lp = [[0.42, 18.32], [0.53, 18.9], [0.24, 19.62]]
	b.flat_lathe = true
	b.lathe(Transform3D(), lp, 16 if q == 0 else 8, OPTIQUE, Color(0.42, 0.55, 0.49))
	b.flat_lathe = false
	b.lathe(Transform3D(), [[0.27, 19.60], [0.27, 19.66], [0.10, 19.74], [0.10, y2 + 0.2]], 12 if q == 0 else 6, ZINC, Color(0.55, 0.42, 0.18))
	if q == 0:
		for k in 8:
			var c := _face(k + 0.5)
			b.tube(PackedVector3Array([c * Vector3(0, 18.3, 0.33), c * Vector3(0, 18.75, 0.50), c * Vector3(0, 19.1, 0.52), c * Vector3(0, 19.4, 0.42), c * Vector3(0, 19.62, 0.27)]), 0.012, 4, ZINC, Color(0.55, 0.42, 0.18))
	# coupole à huit pans, larmier, côtes, boule de ventilation
	b.ao = 0.6
	_octo(b, [[y2 + 0.22, 0.0], [y2 + 0.02, ap - 0.08]], 0.0, PEINT, Color(0.62, 0.61, 0.57), 99.0)
	b.ao = 1.0
	_octo(b, [[y2 - 0.02, ap - 0.1], [y2 - 0.02, ap + 0.07], [y2 + 0.10, ap + 0.09], [y2 + 0.13, 1.92], [y2 + 0.20, 1.98], [y2 + 0.25, 1.96]], 0.0, PEINT, C_ROUGE_B, 99.0)
	var toit := [[y2 + 0.25, 1.96], [20.62, 1.50], [20.95, 1.00], [21.25, 0.58], [21.48, 0.30]] if q == 0 else [[y2 + 0.25, 1.96], [20.95, 1.0], [21.48, 0.30]]
	_octo(b, toit, 0.0, PEINT, C_ROUGE, 99.0)
	if q == 0:
		for k in 8:
			var c := _face(k + 0.5)
			var pts := PackedVector3Array()
			for r in toit:
				pts.append(c * Vector3(0, r[0] + 0.012, r[1] / cos(PI / 8.0)))
			b.tube(pts, 0.032, 6, PEINT, C_ROUGE_B)
			var f := _face(k)
			var pj := PackedVector3Array()
			for r in toit:
				pj.append(f * Vector3(0, r[0] + 0.004, r[1]))
			b.tube(pj, 0.013, 4, PEINT, C_ROUGE)
	var sg := 14 if q == 0 else 6
	b.lathe(Transform3D(), [[0.36, 21.40], [0.36, 21.46], [0.22, 21.50], [0.20, 21.86], [0.30, 21.90], [0.33, 21.96], [0.30, 22.04], [0.16, 22.14], [0.05, 22.20], [0.03, 22.30]], sg, PEINT, C_ROUGE)
	b.tube(PackedVector3Array([Vector3(0, 22.2, 0), Vector3(0, HEIGHT, 0)]), 0.018, 5, ZINC, Color(0.23, 0.26, 0.24))
	if q == 0:
		# girouette
		b.lathe(Transform3D(), [[0.0, 22.62], [0.045, 22.66], [0.0, 22.71]], 8, ZINC, Color(0.55, 0.42, 0.18))
		var g := Transform3D(Basis(Vector3.UP, 0.6), Vector3(0, 22.95, 0))
		b.tube(PackedVector3Array([g * Vector3(-0.42, 0, 0), g * Vector3(0.4, 0, 0)]), 0.012, 5, PEINT, C_FER)
		b.extrude(g * Transform3D(Basis(), Vector3(0, 0, -0.006)), [Vector2(0.2, -0.12), Vector2(0.48, -0.16), Vector2(0.42, 0.0), Vector2(0.48, 0.16), Vector2(0.2, 0.12)], 0.0, 0.012, PEINT, C_FER)
		b.extrude(g * Transform3D(Basis(), Vector3(0, 0, -0.006)), [Vector2(-0.56, 0.0), Vector2(-0.38, -0.08), Vector2(-0.38, 0.08)], 0.0, 0.012, PEINT, C_FER)


# ------------------------------------------------------------------ maison de gardien

static func _maison(b: Kit) -> void:
	var q := b.q
	var m := Transform3D(Basis(Vector3.UP, HOUSE_ROT), HOUSE_POS)
	var L := 4.7          # demi-longueur
	var W := 2.95         # demi-largeur
	var E := 2.95         # égout
	var R := 6.35         # faîte
	# façades : nord (-Z) et sud (+Z)
	var fn := m * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var fs := m
	var on := [Rect2(-3.45, 0.95, 0.95, 1.35), Rect2(-0.52, 0.12, 1.04, 2.2), Rect2(2.5, 0.95, 0.95, 1.35)]
	var os := [Rect2(-3.3, 0.95, 0.9, 1.3), Rect2(-0.5, 0.12, 1.0, 2.15), Rect2(2.3, 0.95, 0.9, 1.3)]
	for side in 2:
		var f: Transform3D = [fn, fs][side]
		var hl: Array = [on, os][side] if q < 2 else []
		var mur := [[-1.5, W + 0.10, L + 0.1], [0.12, W + 0.10, L + 0.1]]
		b.wall(f, mur, [], MOELLON, C_GR, 99.0)
		b.wall(f, [[0.12, W + 0.10, L + 0.1], [0.16, W, L]], [], GRANIT, C_GR, 99.0)
		b.wall(f, [[0.12, W, L], [1.2, W, L], [2.2, W, L], [E, W, L]] if q < 2 else [[0.12, W, L], [E, W, L]], hl, CHAUX, C_BLANC, E)
		for r in [on, os][side]:
			var c := f * Transform3D(Basis(), Vector3(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5, W))
			if q == 2:
				b.flat(c * Transform3D(Basis(), Vector3(0, 0, 0.03)), r.size.x * 0.5, r.size.y * 0.5, PEINT if r.size.y > 2.0 else VITRE, C_ROUGE if r.size.y > 2.0 else C_FER)
			else:
				_ouverture(b, c, r.size, r.size.y > 2.0)
		# corniche de granit et gouttière en zinc
		if q == 0:
			b.box(f * Transform3D(Basis(), Vector3(0, E - 0.04, W + 0.08)), Vector3(L * 2.0, 0.16, 0.2), 0.03, GRANIT, C_GR)
			var gp := []
			for i in 7:
				var a := PI + PI * i / 6.0
				gp.append(Vector2(0.09 * cos(a), 0.09 * sin(a)))
			b.gouttiere(f * Transform3D(Basis(), Vector3(0, E + 0.06, W + 0.33)), gp, L + 0.05)
			var dx := L - 0.22
			b.tube(PackedVector3Array([f * Vector3(dx, E - 0.02, W + 0.33), f * Vector3(dx, E - 0.2, W + 0.22), f * Vector3(dx, E - 0.4, W + 0.07), f * Vector3(dx, 0.3, W + 0.07), f * Vector3(dx, 0.2, W + 0.2)]), 0.045, 7, ZINC, Color(0.42, 0.44, 0.45))
		# chaînes d'angle en granit
		if q == 0:
			for sx in [-1.0, 1.0]:
				for i in 8:
					var hh := (E - 0.28) / 8.0
					var ww := 0.52 if i % 2 == 0 else 0.32
					b.stone(f * Transform3D(Basis(), Vector3(sx * (L + 0.02 - ww * 0.5), 0.16 + hh * (i + 0.5), W - 0.08)), Vector3(ww, hh - 0.012, 0.22), 0.022, b.gris(0.12))
	# pignons
	for sx in [1.0, -1.0]:
		var f := m * Transform3D(Basis(Vector3.UP, sx * PI * 0.5), Vector3.ZERO)
		b.wall(f, [[-1.5, L + 0.10, W + 0.1], [0.12, L + 0.10, W + 0.1]], [], MOELLON, C_GR, 99.0)
		b.wall(f, [[0.12, L + 0.10, W + 0.1], [0.16, L, W]], [], GRANIT, C_GR, 99.0)
		var hp := [Rect2(-0.36, 3.5, 0.72, 1.0)] if q < 2 else []
		var pp := [[0.12, L, W], [E, L, W], [R, L, 0.42]]
		b.wall(f, pp, hp, CHAUX, C_BLANC, 6.0)
		if q < 2:
			_ouverture(b, f * Transform3D(Basis(), Vector3(0, 4.0, L)), Vector2(0.72, 1.0), false, false)
		if q == 0:
			for s2 in [-1.0, 1.0]:
				for i in 8:
					var hh := (E - 0.28) / 8.0
					var ww := 0.32 if i % 2 == 0 else 0.52
					b.stone(f * Transform3D(Basis(), Vector3(s2 * (W + 0.02 - ww * 0.5), 0.16 + hh * (i + 0.5), L - 0.08)), Vector3(ww, hh - 0.012, 0.22), 0.022, b.gris(0.12))
		# rampants de granit et souche de cheminée
		var ang := atan2(R - E, W)
		if q < 2:
			for s2 in [-1.0, 1.0]:
				var n := 7 if q == 0 else 1
				var ln := Vector2(W + 0.1, R - E).length() + 0.12
				for i in n:
					var t := (i + 0.5) / n
					var p := Vector3(s2 * (W + 0.18) * (1.0 - t), lerpf(E + 0.02, R + 0.22, t), L - 0.12)
					b.stone(f * Transform3D(Basis(Vector3.BACK, -s2 * ang), p), Vector3(ln / n - 0.01, 0.17, 0.36), 0.025, b.gris(0.1))
				b.stone(f * Transform3D(Basis(), Vector3(s2 * (W + 0.14), E - 0.02, L - 0.1)), Vector3(0.42, 0.34, 0.4), 0.03, b.gris(0.06))
		var ch := f * Transform3D(Basis(), Vector3(0, 0, L - 0.42))
		b.box(ch * Transform3D(Basis(), Vector3(0, 6.75, 0)), Vector3(1.35, 1.9, 0.78), 0.02 if q == 0 else 0.0, CHAUX, C_BLANC * 0.96)
		b.box(ch * Transform3D(Basis(), Vector3(0, 7.72, 0)), Vector3(1.55, 0.16, 0.98), 0.03 if q == 0 else 0.0, GRANIT, C_GR)
		if q == 0:
			b.box(ch * Transform3D(Basis(), Vector3(0, 7.86, 0)), Vector3(1.32, 0.12, 0.76), 0.03, GRANIT, C_GR * 0.9)
			for sx2 in [-0.3, 0.3]:
				b.lathe(ch * Transform3D(Basis(), Vector3(sx2, 7.92, 0)), [[0.15, 0.0], [0.13, 0.05], [0.115, 0.42], [0.14, 0.45], [0.14, 0.50], [0.10, 0.50], [0.09, 0.2], [0.0, 0.2]], 8, PEINT, Color(0.50, 0.23, 0.13))
	# toit d'ardoise à deux pans, rangs en relief
	var over := 0.30
	var sl := (R - E) / W
	for side in 2:
		var f: Transform3D = [fn, fs][side]
		var rows: int = [17, 1, 1][q]
		var xe := L - 0.3
		for i in rows:
			var t0 := float(i) / rows
			var t1 := float(i + 1) / rows
			var z0 := lerpf(W + over, 0.0, t0)
			var z1 := lerpf(W + over, 0.0, t1)
			var h0 := R + 0.14 - z0 * sl
			var h1 := R + 0.14 - z1 * sl
			var up := 0.025 if q == 0 else 0.0
			b.quad(f * Vector3(-xe, h0 + up, z0), f * Vector3(xe, h0 + up, z0), f * Vector3(xe, h1, z1), f * Vector3(-xe, h1, z1), f.basis * Vector3(0, 1, sl), ARDOISE, C_GR)
			if q == 0:
				b.quad(f * Vector3(-xe, h0 - 0.012, z0), f * Vector3(xe, h0 - 0.012, z0), f * Vector3(xe, h0 + up, z0), f * Vector3(-xe, h0 + up, z0), f.basis * Vector3(0, 0, 1), ARDOISE, C_GR)
		b.ao = 0.5
		var he := R + 0.12 - (W + over) * sl
		b.quad(f * Vector3(-xe, he, W + over), f * Vector3(xe, he, W + over), f * Vector3(xe, E, W), f * Vector3(-xe, E, W), Vector3.DOWN, PEINT, C_TRIM)
		b.ao = 1.0
		if q < 2:
			_lucarne(b, f, 0.0, W, E, R, sl)
	if q == 0:
		# faîtières de terre cuite, une par une
		var n := 22
		for i in n:
			var x := lerpf(-L + 0.45, L - 0.45, (i + 0.5) / n)
			b.faitiere(m * Transform3D(Basis(Vector3.BACK, b.rng.randf_range(-0.015, 0.015)), Vector3(x, R + 0.09, 0)), (L * 2.0 - 0.9) / n + 0.03, Color(0.46, 0.20, 0.12) * b.rng.randf_range(0.8, 1.1))
	else:
		b.box(m * Transform3D(Basis(), Vector3(0, R + 0.16, 0)), Vector3(L * 2.0 - 0.8, 0.14, 0.3), 0.0, PEINT, Color(0.44, 0.20, 0.12))
	# appentis à l'est (réserve à huile), en moellons
	var ax := L + 1.15
	var ap := m * Transform3D(Basis(), Vector3(ax, 0, 0.35))
	b.box(ap * Transform3D(Basis(), Vector3(0, 0.3, 0)), Vector3(2.3, 3.6, 3.9), 0.0, MOELLON, C_GR * 1.05)
	b.extrude_side(ap * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), [Vector2(-1.15, 2.05), Vector2(1.15, 2.05), Vector2(-1.15, 2.9)], 3.9, MOELLON, C_GR * 1.05)
	var ar := atan2(0.85, 2.3)
	b.box(ap * Transform3D(Basis(Vector3.BACK, -ar), Vector3(0.06, 2.55, 0)), Vector3(2.72, 0.09, 4.3), 0.012 if q == 0 else 0.0, ARDOISE, C_GR)
	if q == 0:
		var pf := ap * Transform3D(Basis(Vector3.UP, PI), Vector3(-0.1, 1.05, -1.95))
		b.box(pf * Transform3D(Basis(), Vector3(0, 0, -0.02)), Vector3(1.0, 1.95, 0.08), 0.0, PEINT, C_FER)
		_vantail(b, pf * Transform3D(Basis(), Vector3(0, 0, 0.03)), Vector2(0.84, 1.8))
		b.stone(pf * Transform3D(Basis(), Vector3(0, 1.08, 0.02)), Vector3(1.35, 0.26, 0.24), 0.03, b.gris(0.1))
		for sx in [-1.0, 1.0]:
			for i in 4:
				b.stone(pf * Transform3D(Basis(), Vector3(sx * (0.5 + (0.13 if i % 2 == 0 else 0.09)), -0.72 + 0.48 * i, 0.01)), Vector3(0.26 if i % 2 == 0 else 0.18, 0.46, 0.2), 0.025, b.gris(0.14))
		# banc de granit devant la façade sud
		var bc := fs * Transform3D(Basis(), Vector3(-1.75, 0, W + 0.55))
		b.stone(bc * Transform3D(Basis(), Vector3(0, 0.46, 0)), Vector3(1.5, 0.13, 0.42), 0.03, b.gris(0.1))
		for sx in [-0.55, 0.55]:
			b.stone(bc * Transform3D(Basis(), Vector3(sx, 0.18, 0)), Vector3(0.24, 0.44, 0.36), 0.03, b.gris(0.1))


## Porte ou fenêtre de la maison : encadrement de granit, petits bois, volets rouges.
static func _ouverture(b: Kit, f: Transform3D, s: Vector2, porte: bool, volets := true) -> void:
	var w := s.x * 0.5
	var h := s.y * 0.5
	b.baie(f, w, h, 0.26, CHAUX, C_BLANC)
	if porte:
		b.flat(f * Transform3D(Basis(), Vector3(0, 0, -0.24)), w, h, PEINT, C_ROUGE)
	else:
		b.flat(f * Transform3D(Basis(), Vector3(0, 0, -0.23)), w, h, VITRE, C_FER)
	if volets and not porte:
		for sx in [-1.0, 1.0]:
			var vf := f * Transform3D(Basis(Vector3.UP, -sx * 0.05), Vector3(sx * (w + 0.20 + w * 0.5), 0, 0.09))
			b.box(vf, Vector3(w - 0.02, s.y, 0.04), 0.0, PEINT, C_ROUGE)
			if b.q == 0:
				for i in 3:
					b.box(vf * Transform3D(Basis(), Vector3((i - 1) * (w - 0.02) / 3.0, 0, 0.024)), Vector3((w - 0.02) / 3.0 - 0.01, s.y, 0.014), 0.004, PEINT, C_ROUGE)
				for yy in [-h * 0.62, h * 0.62]:
					b.box(vf * Transform3D(Basis(), Vector3(0, yy, 0.04)), Vector3(w - 0.05, 0.09, 0.025), 0.005, PEINT, C_ROUGE_B)
	if b.q > 0:
		b.box(f * Transform3D(Basis(), Vector3(0, h + 0.13, 0.0)), Vector3(s.x + 0.4, 0.26, 0.1), 0.0, GRANIT, C_GR)
		return
	if porte:
		_vantail(b, f * Transform3D(Basis(), Vector3(0, -0.17, -0.20)), Vector2(s.x - 0.1, s.y - 0.36))
		b.flat(f * Transform3D(Basis(), Vector3(0, h - 0.16, -0.17)), w - 0.06, 0.11, VITRE, C_FER)
		b.box(f * Transform3D(Basis(), Vector3(0, h - 0.31, -0.17)), Vector3(s.x, 0.07, 0.08), 0.008, PEINT, C_TRIM)
		b.stone(f * Transform3D(Basis(), Vector3(0, -h - 0.02, 0.22)), Vector3(s.x + 0.5, 0.16, 0.7), 0.03, b.gris(0.08))
	else:
		var z := -0.20
		for x in [-w + 0.03, 0.0, w - 0.03]:
			b.box(f * Transform3D(Basis(), Vector3(x, 0, z)), Vector3(0.065, s.y, 0.07), 0.008, PEINT, C_TRIM)
		for yy in [-h + 0.04, h - 0.03]:
			b.box(f * Transform3D(Basis(), Vector3(0, yy, z)), Vector3(s.x, 0.07, 0.07), 0.008, PEINT, C_TRIM)
		for yy in [-h / 3.0, h / 3.0]:
			b.box(f * Transform3D(Basis(), Vector3(0, yy, z - 0.012)), Vector3(s.x - 0.1, 0.028, 0.03), 0.0, PEINT, C_TRIM)
		b.stone(f * Transform3D(Basis(), Vector3(0, -h - 0.07, 0.04)), Vector3(s.x + 0.44, 0.14, 0.26), 0.025, b.gris(0.08))
	var n := 5 if porte else 3
	for sx in [-1.0, 1.0]:
		for i in n:
			var ww := 0.2 if i % 2 == 0 else 0.15
			b.stone(f * Transform3D(Basis(), Vector3(sx * (w + ww * 0.5), -h + s.y * (i + 0.5) / n, -0.03)), Vector3(ww, s.y / n - 0.01, 0.16), 0.018, b.gris(0.12))
	b.stone(f * Transform3D(Basis(), Vector3(0, h + 0.13, -0.02)), Vector3(s.x + 0.42, 0.26, 0.18), 0.022, b.gris(0.08))


## Lucarne à fronton de pierre, à l'aplomb de la façade.
static func _lucarne(b: Kit, f: Transform3D, x: float, W: float, E: float, R: float, sl: float) -> void:
	var w := 0.78
	var top := 4.55
	var pk := 5.35
	var g := f * Transform3D(Basis(), Vector3(x, 0, 0))
	b.wall(g, [[E - 0.1, W + 0.02, w], [top, W + 0.02, w]], [Rect2(-0.4, 3.2, 0.8, 1.15)], GRANIT, C_GR * 1.06, 99.0)
	b.extrude(g, [Vector2(-w, top), Vector2(w, top), Vector2(0, pk)], W - 0.3, W + 0.02, GRANIT, C_GR * 1.06)
	_ouverture(b, g * Transform3D(Basis(), Vector3(0, 3.775, W + 0.02)), Vector2(0.8, 1.15), false, false)
	# jouées et petit toit
	var zt := (R + 0.14 - top) / sl
	var zp := (R + 0.14 - pk) / sl
	var zb := (R + 0.14 - E) / sl
	for sx in [-1.0, 1.0]:
		b.tri(g * Vector3(sx * w, E, minf(zb, W)), g * Vector3(sx * w, top, W), g * Vector3(sx * w, top, zt), g.basis * Vector3(sx, 0, 0), ARDOISE, C_GR)
		var o := 0.14
		var y2 := top - o * (pk - top) / w
		var z2 := (R + 0.14 - y2) / sl
		b.quad(g * Vector3(sx * (w + o), y2 + 0.06, W + 0.12), g * Vector3(0, pk + 0.06, W + 0.12), g * Vector3(0, pk + 0.06, zp - 0.05), g * Vector3(sx * (w + o), y2 + 0.06, z2 - 0.05), g.basis * Vector3(sx * (pk - top), w, 0), ARDOISE, C_GR)
		if b.q == 0:
			var an := atan2(pk - top, w)
			b.stone(g * Transform3D(Basis(Vector3.BACK, -sx * an), Vector3(sx * (w + o) * 0.5, (y2 + pk) * 0.5 + 0.03, W + 0.05)), Vector3(Vector2(w + o, pk - y2).length() + 0.05, 0.13, 0.26), 0.02, b.gris(0.06))
	if b.q == 0:
		b.lathe(g * Transform3D(Basis(), Vector3(0, pk + 0.05, W + 0.03)), [[0.09, 0.0], [0.09, 0.08], [0.05, 0.12], [0.10, 0.22], [0.08, 0.32], [0.0, 0.40]], 10, GRANIT, C_GR)


# ------------------------------------------------------------------ enclos

static func _enclos(b: Kit) -> void:
	var q := b.q
	var mp := Vector3(-8.6, 0, -2.6)       # mât de pavillon
	if q > 0:
		var ep := 0.07 if q == 1 else 0.11
		b.tube(PackedVector3Array([mp, mp + Vector3(0, 8.3, 0)]), ep, 5 if q == 1 else 3, PEINT, C_TRIM)
		b.tube(PackedVector3Array([mp + Vector3(-1.1, 6.2, 0), mp + Vector3(1.1, 6.2, 0)]), ep * 0.6, 3, PEINT, C_TRIM)
	var top := 1.0
	for i in ENCLOS.size() - 1:
		var p0: Vector2 = ENCLOS[i]
		var p1: Vector2 = ENCLOS[i + 1]
		var ln := p0.distance_to(p1)
		var dir := (p1 - p0) / ln
		var z := Vector3(dir.y, 0, -dir.x)
		var f := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3((p0.x + p1.x) * 0.5, 0, (p0.y + p1.y) * 0.5))
		var ov := 0.12
		var inset := 0.05 if q == 0 else 0.0
		b.ao = 0.75 if q == 0 else 1.0
		b.box(f * Transform3D(Basis(), Vector3(0, (top - FOUNDATION) * 0.5 - inset, 0)), Vector3(ln + ov, top + FOUNDATION, 0.52 - inset * 2.0), 0.0, MOELLON, C_GR * 0.95)
		b.ao = 1.0
		if q > 0:
			continue
		# assises de pierres sèches, posées une à une
		var y := -0.18
		while y < top - 0.16:
			var h := b.rng.randf_range(0.24, 0.40)
			h = minf(h, top - y)
			var x := -ln * 0.5 - 0.08
			while x < ln * 0.5:
				var w := b.rng.randf_range(0.36, 1.0)
				w = minf(w, ln * 0.5 + 0.12 - x)
				if w > 0.1:
					b.moellon(f * Transform3D(Basis(Vector3.BACK, b.rng.randf_range(-0.03, 0.03)), Vector3(x + w * 0.5, y + h * 0.5, b.rng.randf_range(-0.025, 0.025))),
						Vector3(w - 0.025, h - 0.022, 0.55 + b.rng.randf_range(-0.03, 0.05)), 0.035, b.gris(0.28))
				x += w
			y += h
		# couronnement de pierres posées de chant
		var xc := -ln * 0.5 - 0.05
		while xc < ln * 0.5:
			var w := b.rng.randf_range(0.34, 0.68)
			b.stone(f * Transform3D(Basis(Vector3.BACK, b.rng.randf_range(-0.08, 0.08)), Vector3(xc + w * 0.5, top + 0.09, b.rng.randf_range(-0.03, 0.03))),
				Vector3(w - 0.02, b.rng.randf_range(0.17, 0.27), 0.62), 0.05, b.gris(0.28))
			xc += w
	# piliers du portail
	for p in [ENCLOS[0], ENCLOS[ENCLOS.size() - 1]]:
		var c := Transform3D(Basis(Vector3.UP, 0.05), Vector3(p.x, 0, p.y))
		b.box(c * Transform3D(Basis(), Vector3(0, -1.6, 0)), Vector3(0.8, 3.2, 0.8), 0.0, MOELLON, C_GR)
		if q == 2:
			b.box(c * Transform3D(Basis(), Vector3(0, 0.95, 0)), Vector3(0.7, 1.9, 0.7), 0.0, GRANIT, C_GR)
			continue
		for i in 4:
			b.stone(c * Transform3D(Basis(Vector3.UP, b.rng.randf_range(-0.03, 0.03)), Vector3(0, 0.22 + 0.42 * i, 0)), Vector3(0.7, 0.41, 0.7), 0.035, b.gris(0.12))
		b.stone(c * Transform3D(Basis(), Vector3(0, 1.75, 0)), Vector3(0.92, 0.16, 0.92), 0.04, b.gris(0.06))
		b.lathe(c * Transform3D(Basis(), Vector3(0, 1.83, 0)), [[0.2, 0.0], [0.14, 0.06], [0.25, 0.2], [0.27, 0.3], [0.22, 0.44], [0.1, 0.53], [0.0, 0.55]], 14 if q == 0 else 6, GRANIT, C_GR * 1.05)
	if q == 2:
		return
	# allée de dalles : portail, porte de la tour, porte de la maison
	_allee(b, Vector2(3.1, 13.2), Vector2(0.4, 5.4))
	_allee(b, Vector2(1.6, 8.9), Vector2(7.6, 10.0))
	if q > 0:
		return
	# terrasse dallée autour de la tour
	for r in [[4.75, 18], [5.45, 21]]:
		for i in r[1]:
			var a: float = TAU * (i + b.rng.randf_range(-0.1, 0.1)) / r[1]
			var t := Transform3D(Basis(Vector3.UP, -a + b.rng.randf_range(-0.05, 0.05)), Vector3(sin(a) * r[0], 0.0, -cos(a) * r[0]))
			b.stone(t, Vector3(TAU * r[0] / r[1] - 0.05, 0.14 + b.rng.randf_range(0.0, 0.03), 0.66), 0.03, b.gris(0.2), DALLE)
	# citerne voûtée et sa pompe
	var ct := Transform3D(Basis(Vector3.UP, -0.35), Vector3(-7.4, 0, 4.4))
	var vp := [Vector2(-1.1, -0.8), Vector2(1.1, -0.8), Vector2(1.1, 0.45)]
	for i in 15:
		var a := PI * i / 14.0
		vp.append(Vector2(1.1 * cos(a), 0.45 + 0.62 * sin(a)))
	vp.append(Vector2(-1.1, 0.45))
	b.extrude(ct, vp, -1.6, 1.6, CHAUX, C_BLANC * 0.93)
	b.stone(ct * Transform3D(Basis(), Vector3(0, 1.1, 0.3)), Vector3(0.8, 0.14, 0.8), 0.03, b.gris(0.08))
	b.box(ct * Transform3D(Basis(), Vector3(0, 0.45, 1.62)), Vector3(0.62, 0.72, 0.06), 0.01, PEINT, C_ROUGE)
	var pm := ct * Transform3D(Basis(), Vector3(1.75, 0.0, 1.1))
	b.lathe(pm, [[0.16, 0.0], [0.16, 0.06], [0.07, 0.1], [0.07, 0.75], [0.10, 0.78], [0.10, 1.05], [0.05, 1.12], [0.0, 1.16]], 12, PEINT, Color(0.09, 0.15, 0.11))
	b.tube(PackedVector3Array([pm * Vector3(0, 0.85, 0.08), pm * Vector3(0, 0.86, 0.25), pm * Vector3(0, 0.76, 0.33)]), 0.03, 6, PEINT, Color(0.09, 0.15, 0.11))
	b.tube(PackedVector3Array([pm * Vector3(0, 1.1, 0), pm * Vector3(0, 1.25, -0.15), pm * Vector3(0, 0.6, -0.42)]), 0.015, 5, PEINT, C_FER)
	# mât de pavillon haubané
	b.lathe(Transform3D(Basis(), mp), [[0.10, -0.5], [0.09, 0.0], [0.05, 8.2], [0.09, 8.22], [0.09, 8.30], [0.0, 8.36]], 10, PEINT, C_TRIM)
	b.tube(PackedVector3Array([mp + Vector3(-1.1, 6.2, 0), mp + Vector3(1.1, 6.2, 0)]), 0.03, 6, PEINT, C_TRIM)
	for i in 3:
		var a := TAU * i / 3.0 + 0.3
		b.tube(PackedVector3Array([mp + Vector3(0, 6.3, 0), mp + Vector3(cos(a) * 2.1, 0.0, sin(a) * 2.1)]), 0.008, 3, ZINC, Color(0.3, 0.31, 0.32))


static func _allee(b: Kit, p0: Vector2, p1: Vector2) -> void:
	var ln := p0.distance_to(p1)
	var d := (p1 - p0) / ln
	var s := Vector2(-d.y, d.x)
	if b.q > 0:
		var a := p0 + s * 0.7
		var c := p0 - s * 0.7
		var e := p1 - s * 0.7
		var g := p1 + s * 0.7
		b.quad(Vector3(a.x, 0.07, a.y), Vector3(c.x, 0.07, c.y), Vector3(e.x, 0.07, e.y), Vector3(g.x, 0.07, g.y), Vector3.UP, DALLE, C_GR)
		return
	var x := 0.0
	while x < ln:
		var w := b.rng.randf_range(0.55, 0.95)
		var cut := b.rng.randf_range(-0.25, 0.25)
		for k in 2:
			var lo := -0.75 if k == 0 else cut + 0.025
			var hi := cut - 0.025 if k == 0 else 0.75
			var p := p0 + d * (x + w * 0.5) + s * (lo + hi) * 0.5
			b.stone(Transform3D(Basis(Vector3.UP, atan2(d.x, d.y) + b.rng.randf_range(-0.04, 0.04)), Vector3(p.x, 0.0, p.y)),
				Vector3(hi - lo, 0.14 + b.rng.randf_range(0.0, 0.03), w - 0.05), 0.03, b.gris(0.2), DALLE)
		x += w


# ================================================================== atelier de maillage

class Kit:
	var q := 0
	var ao := 1.0
	var flat_lathe := false
	var rng := RandomNumberGenerator.new()
	var _l0 := -1.0
	var _l1 := -1.0
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var gv := PackedVector3Array()
	var gn := PackedVector3Array()
	var guv := PackedVector2Array()

	func gris(k: float) -> Color:
		var g := 0.5 * (1.0 + rng.randf_range(-k, k))
		var h := rng.randf_range(-0.02, 0.03)
		return Color(g + h, g, g - h * 0.8)

	func ledge(d0: float, d1: float) -> void:
		_l0 = d0
		_l1 = d1

	func no_ledge() -> void:
		_l0 = -1.0
		_l1 = -1.0

	func _uv(p: Vector3, m: Vector3) -> Vector2:
		if absf(m.y) > 0.85:
			return Vector2(p.x, p.z)
		var t := Vector3.UP.cross(m).normalized()
		if absf(m.y) > 0.25:
			return Vector2(p.dot(t), p.dot(m.cross(t)))
		return Vector2(p.dot(t), p.y)

	func _put(p: Vector3, m: Vector3, kind: int, col: Color, d: float, m_uv: Vector3) -> void:
		v.append(p)
		n.append(m)
		c.append(Color(col.r, col.g, col.b, kind / 10.0))
		uv.append(_uv(p, m_uv))
		uv2.append(Vector2(ao, d))

	## Triangle orienté selon hint ; nm = normales par sommet (sinon à plat).
	func tri(p0: Vector3, p1: Vector3, p2: Vector3, hint: Vector3, kind: int, col: Color, nm := [], dd := []) -> void:
		var g := (p1 - p0).cross(p2 - p0)
		if g.length_squared() < 1e-12:
			return
		g = g.normalized()
		var flip := g.dot(hint) > 0.0       # Godot : face avant = sens horaire
		if not flip:
			g = -g
		var m := g
		var ns := nm if nm.size() == 3 else [m, m, m]
		var ds := dd if dd.size() == 3 else [-1.0, -1.0, -1.0]
		var h := m
		_put(p0, ns[0], kind, col, ds[0], h)
		if flip:
			_put(p2, ns[2], kind, col, ds[2], h)
			_put(p1, ns[1], kind, col, ds[1], h)
		else:
			_put(p1, ns[1], kind, col, ds[1], h)
			_put(p2, ns[2], kind, col, ds[2], h)

	## a, b en bas, c, d en haut (la corniche court de _l0 en bas à _l1 en haut).
	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, hint: Vector3, kind: int, col: Color) -> void:
		tri(a, b, cc, hint, kind, col, [], [_l0, _l0, _l1])
		tri(a, cc, d, hint, kind, col, [], [_l0, _l1, _l1])

	func flat(f: Transform3D, w: float, h: float, kind: int, col: Color) -> void:
		quad(f * Vector3(-w, -h, 0), f * Vector3(w, -h, 0), f * Vector3(w, h, 0), f * Vector3(-w, h, 0), f.basis.z, kind, col)

	func verre(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, m: Vector3) -> void:
		for i in [[a, Vector2(0, 0)], [cc, Vector2(1, 1)], [b, Vector2(1, 0)], [a, Vector2(0, 0)], [d, Vector2(0, 1)], [cc, Vector2(1, 1)]]:
			gv.append(i[0])
			gn.append(m)
			guv.append(i[1])

	## Mur dans le repère f : prof = [[y, saillie, demi-largeur], ...], percé de rectangles.
	func wall(f: Transform3D, prof: Array, holes: Array, kind: int, col: Color, top: float) -> void:
		var pr := prof.duplicate()
		for r in holes:
			for y in [r.position.y, r.end.y]:
				for i in pr.size() - 1:
					if pr[i][0] < y - 1e-4 and pr[i + 1][0] > y + 1e-4:
						var t: float = (y - pr[i][0]) / (pr[i + 1][0] - pr[i][0])
						pr.insert(i + 1, [y, lerpf(pr[i][1], pr[i + 1][1], t), lerpf(pr[i][2], pr[i + 1][2], t)])
						break
		var xs := []
		for r in holes:
			for x in [r.position.x, r.end.x]:
				if not xs.has(x):
					xs.append(x)
		xs.sort()
		for i in pr.size() - 1:
			var lo: Array = pr[i]
			var hi: Array = pr[i + 1]
			var ym: float = (lo[0] + hi[0]) * 0.5
			var x0 := [-lo[2]] + xs + [lo[2]]
			var x1 := [-hi[2]] + xs + [hi[2]]
			var hint := f.basis * Vector3(0, -(hi[1] - lo[1]), hi[0] - lo[0])
			if absf(hi[0] - lo[0]) < 1e-5:
				hint = f.basis * Vector3(0, -signf(hi[1] - lo[1]), 0)
			for j in x0.size() - 1:
				var xm: float = (x0[j] + x0[j + 1]) * 0.5
				var led := top
				var skip := false
				for r in holes:
					if xm > r.position.x and xm < r.end.x:
						if ym > r.position.y and ym < r.end.y:
							skip = true
						elif r.position.y > ym:
							led = minf(led, r.position.y - 0.12)
				if skip:
					continue
				if top < 90.0:
					ledge(maxf(led - lo[0], 0.0), maxf(led - hi[0], 0.0))
				quad(f * Vector3(clampf(x0[j], -lo[2], lo[2]), lo[0], lo[1]), f * Vector3(clampf(x0[j + 1], -lo[2], lo[2]), lo[0], lo[1]),
					f * Vector3(clampf(x1[j + 1], -hi[2], hi[2]), hi[0], hi[1]), f * Vector3(clampf(x1[j], -hi[2], hi[2]), hi[0], hi[1]), hint, kind, col)
		no_ledge()

	## Tableaux d'une baie (ébrasement).
	func baie(f: Transform3D, w: float, h: float, dp: float, kind: int, col: Color) -> void:
		var p := [Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h)]
		var keep := ao
		ao = 0.6
		for i in 4:
			var a: Vector2 = p[i]
			var b: Vector2 = p[(i + 1) % 4]
			quad(f * Vector3(a.x, a.y, 0.06), f * Vector3(b.x, b.y, 0.06), f * Vector3(b.x, b.y, -dp), f * Vector3(a.x, a.y, -dp),
				f.basis * Vector3(-(a.x + b.x), -(a.y + b.y), 0), kind, col)
		ao = keep

	func box(f: Transform3D, s: Vector3, bev: float, kind: int, col: Color, jit := 0.0) -> void:
		var h := s * 0.5
		bev = minf(bev, minf(h.x, minf(h.y, h.z)) * 0.6)
		# 8 coins, chacun décliné sur trois faces
		var co := []
		for i in 8:
			var sg := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
			var o := Vector3.ZERO
			if jit > 0.0:
				o = Vector3(rng.randf_range(-jit, jit), rng.randf_range(-jit, jit), rng.randf_range(-jit, jit))
			var bb := bev * (rng.randf_range(0.6, 1.7) if jit > 0.0 else 1.0)
			bb = minf(bb, minf(h.x, minf(h.y, h.z)) * 0.8)
			co.append([f * (sg * (h - Vector3(0, bb, bb)) + o), f * (sg * (h - Vector3(bb, 0, bb)) + o), f * (sg * (h - Vector3(bb, bb, 0)) + o)])
		var fb := f.basis
		for ax in 3:
			var u := (ax + 1) % 3
			var w := (ax + 2) % 3
			for sgn in 2:
				var i0 := sgn << ax
				var hint := Vector3.ZERO
				hint[ax] = 1.0 if sgn else -1.0
				quad(co[i0][ax], co[i0 | (1 << u)][ax], co[i0 | (1 << u) | (1 << w)][ax], co[i0 | (1 << w)][ax], fb * hint, kind, col)
			if bev <= 0.0:
				continue
			# arêtes parallèles à ax
			for su in 2:
				for sw in 2:
					var i0 := (su << u) | (sw << w)
					var i1 := i0 | (1 << ax)
					var hint := Vector3.ZERO
					hint[u] = 1.0 if su else -1.0
					hint[w] = 1.0 if sw else -1.0
					quad(co[i0][u], co[i1][u], co[i1][w], co[i0][w], fb * hint, kind, col)
		if bev > 0.0:
			for i in 8:
				tri(co[i][0], co[i][1], co[i][2], fb * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1), kind, col)

	## Pierre taillée : boîte aux arêtes cassées irrégulières.
	func stone(f: Transform3D, s: Vector3, bev: float, col: Color, kind := 0) -> void:
		if q > 0:
			box(f, s, 0.0, kind, col)
		else:
			box(f, s, bev, kind, col, minf(bev * 0.45, 0.018))

	## Pierre de muret : deux parements chanfreinés seulement (dessus et côtés cachés).
	func moellon(f: Transform3D, s: Vector3, bev: float, col: Color) -> void:
		var h := s * 0.5
		for sz in [-1.0, 1.0]:
			var a := []
			var b := []
			for p in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var j := Vector2(rng.randf_range(0.7, 2.0), rng.randf_range(0.7, 1.8)) * bev
				a.append(f * Vector3(p.x * h.x, p.y * h.y, sz * (h.z - bev * 1.6)))
				b.append(f * Vector3(p.x * (h.x - j.x), p.y * (h.y - j.y), sz * (h.z + rng.randf_range(-0.015, 0.02))))
			quad(b[0], b[1], b[2], b[3], f.basis.z * sz, 0, col)
			for i in 4:
				var k := (i + 1) % 4
				var m: Vector3 = (a[i] + a[k]) * 0.5 - f.origin
				quad(a[i], a[k], b[k], b[i], m.normalized() + f.basis.z * sz * 0.5, 0, col)

	## Solide de révolution autour de Y : prof = [[rayon, y], ...].
	func lathe(f: Transform3D, prof: Array, seg: int, kind: int, col: Color) -> void:
		var nr := []
		for i in prof.size() - 1:
			nr.append(Vector2(prof[i + 1][1] - prof[i][1], -(prof[i + 1][0] - prof[i][0])).normalized())
		for i in prof.size() - 1:
			var m0: Vector2 = nr[i]
			var m1: Vector2 = nr[i]
			if not flat_lathe:
				if i > 0 and nr[i].dot(nr[i - 1]) > 0.6:
					m0 = (nr[i] + nr[i - 1]).normalized()
				if i < nr.size() - 1 and nr[i].dot(nr[i + 1]) > 0.6:
					m1 = (nr[i] + nr[i + 1]).normalized()
			for j in seg:
				var a := TAU * j / seg
				var b := TAU * (j + 1) / seg
				var da := Vector3(cos(a), 0, sin(a))
				var db := Vector3(cos(b), 0, sin(b))
				var r0: float = prof[i][0]
				var r1: float = prof[i + 1][0]
				var y0 := Vector3(0, prof[i][1], 0)
				var y1 := Vector3(0, prof[i + 1][1], 0)
				var na0 := f.basis * (da * m0.x + Vector3.UP * m0.y)
				var nb0 := f.basis * (db * m0.x + Vector3.UP * m0.y)
				var na1 := f.basis * (da * m1.x + Vector3.UP * m1.y)
				var nb1 := f.basis * (db * m1.x + Vector3.UP * m1.y)
				var h: Vector3 = f.basis * ((da + db) * 0.5 * nr[i].x + Vector3.UP * nr[i].y)
				var pa0 := f * (da * r0 + y0)
				var pb0 := f * (db * r0 + y0)
				var pa1 := f * (da * r1 + y1)
				var pb1 := f * (db * r1 + y1)
				tri(pa0, pb0, pb1, h, kind, col, [na0, nb0, nb1])
				tri(pa0, pb1, pa1, h, kind, col, [na0, nb1, na1])

	func tube(pts: PackedVector3Array, r: float, seg: int, kind: int, col: Color) -> void:
		var rings := []
		for i in pts.size():
			var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
			var w := d.cross(u)
			var ring := []
			for j in seg:
				var a := TAU * j / seg
				ring.append(u * cos(a) + w * sin(a))
			rings.append(ring)
		for i in pts.size() - 1:
			for j in seg:
				var k := (j + 1) % seg
				var a0: Vector3 = rings[i][j]
				var b0: Vector3 = rings[i][k]
				var a1: Vector3 = rings[i + 1][j]
				var b1: Vector3 = rings[i + 1][k]
				tri(pts[i] + a0 * r, pts[i] + b0 * r, pts[i + 1] + b1 * r, a0 + b0, kind, col, [a0, b0, b1])
				tri(pts[i] + a0 * r, pts[i + 1] + b1 * r, pts[i + 1] + a1 * r, a0 + b0, kind, col, [a0, b1, a1])

	## Polygone (x, y) extrudé de z0 à z1.
	func extrude(f: Transform3D, poly: Array, z0: float, z1: float, kind: int, col: Color) -> void:
		var pk := PackedVector2Array(poly)
		var ix := Geometry2D.triangulate_polygon(pk)
		var area := 0.0
		for i in pk.size():
			area += pk[i].cross(pk[(i + 1) % pk.size()])
		for i in range(0, ix.size(), 3):
			for z in [z0, z1]:
				tri(f * Vector3(pk[ix[i]].x, pk[ix[i]].y, z), f * Vector3(pk[ix[i + 1]].x, pk[ix[i + 1]].y, z), f * Vector3(pk[ix[i + 2]].x, pk[ix[i + 2]].y, z),
					f.basis.z * (1.0 if z == z1 else -1.0), kind, col)
		for i in pk.size():
			var a := pk[i]
			var b := pk[(i + 1) % pk.size()]
			var o := Vector2(b.y - a.y, a.x - b.x) * signf(area)
			quad(f * Vector3(a.x, a.y, z0), f * Vector3(b.x, b.y, z0), f * Vector3(b.x, b.y, z1), f * Vector3(a.x, a.y, z1), f.basis * Vector3(o.x, o.y, 0), kind, col)

	## Profil (saillie z, hauteur y) extrudé sur la largeur w (axe x).
	func extrude_side(f: Transform3D, poly: Array, w: float, kind: int, col: Color) -> void:
		extrude(f * Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3.ZERO), poly, -w * 0.5, w * 0.5, kind, col)

	func gouttiere(f: Transform3D, pf: Array, half: float) -> void:
		for i in pf.size() - 1:
			var a: Vector2 = pf[i]
			var b: Vector2 = pf[i + 1]
			for s in [1.0, -1.0]:
				var hint := f.basis * Vector3(0, (a.y + b.y) * s, (a.x + b.x) * s)
				quad(f * Vector3(-half, a.y, a.x), f * Vector3(half, a.y, a.x), f * Vector3(half, b.y, b.x), f * Vector3(-half, b.y, b.x), hint, 8, Color(0.42, 0.44, 0.45))

	func faitiere(f: Transform3D, ln: float, col: Color) -> void:
		var h := ln * 0.5
		var sg := 6
		for i in sg:
			var a := PI * i / sg
			var b := PI * (i + 1) / sg
			for e in [[-h, h, 0.17, 0.155]]:
				var pa := Vector3(0, sin(a), cos(a))
				var pb := Vector3(0, sin(b), cos(b))
				quad(f * (pa * e[2] + Vector3(e[0], 0, 0)), f * (pb * e[2] + Vector3(e[0], 0, 0)), f * (pb * e[3] + Vector3(e[1], 0, 0)), f * (pa * e[3] + Vector3(e[1], 0, 0)), f.basis * (pa + pb), 2, col)
				quad(f * (pa * e[2] + Vector3(e[0], 0, 0)), f * (pb * e[2] + Vector3(e[0], 0, 0)), f * (pb * 0.13 + Vector3(e[0], 0, 0)), f * (pa * 0.13 + Vector3(e[0], 0, 0)), f.basis * Vector3(-1, 0, 0), 2, col)

	func commit(mo: Material, mv: Material) -> ArrayMesh:
		var m := ArrayMesh.new()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _index(a))
		m.surface_set_material(0, mo)
		if gv.size() > 0:
			var g := []
			g.resize(Mesh.ARRAY_MAX)
			g[Mesh.ARRAY_VERTEX] = gv
			g[Mesh.ARRAY_NORMAL] = gn
			g[Mesh.ARRAY_TEX_UV2] = guv
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, g)
			m.surface_set_material(1, mv)
		return m

	func _index(a: Array) -> Array:
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		st.index()
		return st.commit_to_arrays()
