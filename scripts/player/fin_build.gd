extends RefCounted
## Ailerons du jeu, refaits de zéro (remi 1er janv. 2027) : lame longue et fine, bord d'attaque en arc, pointe
## arrondie, et talon noir à deux trous où l'on voit les écrous laiton. Trois modèles, choisis par la taille :
##   36 cm       BRISE      carbone, fibres fines dans la longueur
##   40 et 44 cm BABOU      fibre de verre G10 verte, bords clairs
##   48 cm       PUISSANCE  carbone tressé à l'avant, hachures orange
## Repère : celui de la planche (avant = -Z), pied de lame à y = 0, pointe vers -Y. Pas de class_name (preload).
##   add(mesh, cm, échelle) : lame dans la planche ; alone(cm) : lame et talon (SURF SHOP, MY RACK)
## Décors : assets/textures/fins/<modèle>.png, peints par tools/fin_decals.py (mêmes cotes que SHAPES).

## Profils, en parts de la profondeur : Vector3(s du pied à la pointe, bord d'attaque, bord de fuite), vers l'arrière.
const SHAPES := {
	"babou": [Vector3(0, 0, 0.305), Vector3(0.1, 0.009, 0.299), Vector3(0.2, 0.021, 0.293), Vector3(0.3, 0.035, 0.289),
		Vector3(0.4, 0.051, 0.288), Vector3(0.5, 0.069, 0.290), Vector3(0.6, 0.090, 0.295), Vector3(0.7, 0.115, 0.304),
		Vector3(0.8, 0.146, 0.317), Vector3(0.9, 0.190, 0.334), Vector3(0.95, 0.222, 0.343), Vector3(0.98, 0.255, 0.348),
		Vector3(1, 0.312, 0.336)],
	"brise": [Vector3(0, 0, 0.345), Vector3(0.1, 0.022, 0.354), Vector3(0.2, 0.047, 0.364), Vector3(0.3, 0.073, 0.374),
		Vector3(0.4, 0.101, 0.385), Vector3(0.5, 0.131, 0.396), Vector3(0.6, 0.163, 0.407), Vector3(0.7, 0.197, 0.417),
		Vector3(0.8, 0.233, 0.427), Vector3(0.9, 0.275, 0.436), Vector3(0.95, 0.304, 0.441), Vector3(0.98, 0.335, 0.440),
		Vector3(1, 0.392, 0.414)],
	"puissance": [Vector3(0, 0, 0.272), Vector3(0.1, 0.009, 0.264), Vector3(0.2, 0.018, 0.258), Vector3(0.3, 0.029, 0.255),
		Vector3(0.4, 0.042, 0.254), Vector3(0.5, 0.057, 0.255), Vector3(0.6, 0.074, 0.258), Vector3(0.7, 0.093, 0.262),
		Vector3(0.8, 0.114, 0.267), Vector3(0.9, 0.146, 0.274), Vector3(0.95, 0.172, 0.277), Vector3(0.98, 0.197, 0.277),
		Vector3(1, 0.245, 0.262)],
	# planche de vague (wave_board.gd) : plus court et large
	"vague": [Vector3(0, 0, 0.575), Vector3(0.25, 0.063, 0.566), Vector3(0.5, 0.150, 0.581), Vector3(0.75, 0.252, 0.608),
		Vector3(0.9, 0.335, 0.630), Vector3(0.97, 0.400, 0.636), Vector3(1, 0.530, 0.585)],
}
const KINDS := {"babou": 0, "brise": 1, "puissance": 2, "vague": 3}
## Points du profil le long de la corde, serrés au bord d'attaque.
const FX := [0.0, 0.004, 0.015, 0.04, 0.08, 0.14, 0.22, 0.32, 0.44, 0.57, 0.7, 0.82, 0.92, 1.0]
const RINGS := 30
const ROOT_Z := 1.01      # bord de fuite au pied, dans la planche
const HEEL_W := 0.0095    # demi-épaisseur du talon
const HOLE_R := 0.0076
const HOLE_DEEP := 0.0026

static var _mats := {}


static func model_of(fin_cm: float) -> String:
	return "brise" if fin_cm < 38.0 else ("babou" if fin_cm < 46.0 else "puissance")


static func material(model: String) -> ShaderMaterial:
	if _mats.has(model):
		return _mats[model]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fin.gdshader")
	m.set_shader_parameter("kind", int(KINDS[model]))
	m.set_shader_parameter("tex_color", Gear._carbon_texture("color"))
	m.set_shader_parameter("tex_normal", Gear._carbon_texture("normalgl"))
	var path := "res://assets/textures/fins/%s.png" % model
	if ResourceLoader.exists(path):
		m.set_shader_parameter("decal", load(path))
	_mats[model] = m
	return m


## Lame seule sous la planche ; scale : taille affichée (Gear.FIN_VIS).
static func add(mesh: ArrayMesh, fin_cm: float, scale: float) -> void:
	var model := model_of(fin_cm)
	var b := _Buf.new()
	var depth := clampf(fin_cm * scale, 20.0, 70.0) / 100.0
	var shape: Array = SHAPES[model]
	blade(b, shape, depth, 0.1, Transform3D(Basis(), Vector3(0.0, 0.004, ROOT_Z - depth * (shape[0] as Vector3).z)))
	b.commit(mesh, material(model))


## Aileron complet à sa vraie taille : lame, talon et ses deux trous.
static func alone(fin_cm: float) -> ArrayMesh:
	var model := model_of(fin_cm)
	var b := _Buf.new()
	var depth := fin_cm / 100.0
	var shape: Array = SHAPES[model]
	blade(b, shape, depth, 0.1, Transform3D(Basis(), Vector3(0.0, 0.002, 0.0)))
	_heel(b, depth * (shape[0] as Vector3).z)
	var mesh := ArrayMesh.new()
	b.commit(mesh, material(model))
	return mesh


## Lame : sections NACA empilées du pied à la pointe. kp, km : épaisseur des faces +X et -X (aileron latéral).
static func blade(b: _Buf, shape: Array, depth: float, tc: float, xf: Transform3D, kp: float = 1.0, km: float = 1.0) -> void:
	var nb := xf.basis.inverse().transposed()
	for sgn: float in [1.0, -1.0]:
		var ke := kp if sgn > 0.0 else km
		var base := b.v.size()
		var m := FX.size()
		for i in RINGS + 1:
			var t := float(i) / RINGS
			var s := 1.0 - pow(1.0 - t, 2.0)      # anneaux serrés vers la pointe, pour son arrondi
			for j in m:
				var p := _pt(shape, depth, tc, s, FX[j], sgn * ke)
				# normale par différences : le long de la corde et de la lame (pas dans l'arrondi de la pointe)
				var sn := minf(s, 0.97)
				var fa := maxf(FX[j] - 0.01, 0.0)
				var fb := minf(FX[j] + 0.01, 1.0)
				var dc := _pt(shape, depth, tc, sn, fb, sgn * ke) - _pt(shape, depth, tc, sn, fa, sgn * ke)
				var sa := maxf(sn - 0.01, 0.0)
				var sb := sn + 0.01
				var ds := _pt(shape, depth, tc, sb, FX[j], sgn * ke) - _pt(shape, depth, tc, sa, FX[j], sgn * ke)
				var n := Vector3(0, 0, -1)
				if j > 0:
					n = dc.cross(ds).normalized() * sgn
					if n.x * sgn < 0.0:
						n = -n
				var a := p.z / depth
				b.put(xf * p, (nb * n).normalized(), Vector2(0.5 - sgn * a, s), Vector2(FX[j], 0.0))
		for i in RINGS:
			for j in m - 1:
				var q := base + i * m + j
				b.quad(q, q + 1, q + m + 1, q + m, sgn < 0.0)


static func _pt(shape: Array, depth: float, tc: float, s: float, x: float, side: float) -> Vector3:
	var e := _edges(shape, s)
	var chord := maxf(e.y - e.x, 0.002)
	var th := lerpf(tc, tc * 0.72, s) * chord * depth
	var half := Gear._naca(x, 1.0) * th if x < 1.0 else 0.0003
	return Vector3(half * side, -depth * s, depth * (e.x + x * chord))


## Bords d'attaque et de fuite à la hauteur s : courbe douce entre les points, en racine de (1 - s) pour que la
## pointe soit ronde.
static func _edges(shape: Array, s: float) -> Vector2:
	var n := shape.size()
	var i := 0
	while i < n - 2 and s > (shape[i + 1] as Vector3).x:
		i += 1
	var q := func(k: int) -> float: return -sqrt(maxf(1.0 - (shape[k] as Vector3).x, 0.0))
	var p1: Vector3 = shape[i]
	var p2: Vector3 = shape[i + 1]
	var q1: float = q.call(i)
	var q2: float = q.call(i + 1)
	var h := q2 - q1
	var t := clampf((-sqrt(maxf(1.0 - s, 0.0)) - q1) / h, 0.0, 1.0)
	var d1 := (p2 - p1) / h
	var d2 := d1
	if i > 0:
		d1 = (p2 - (shape[i - 1] as Vector3)) / (q2 - float(q.call(i - 1)))
	if i < n - 2:
		d2 = ((shape[i + 2] as Vector3) - p1) / (float(q.call(i + 2)) - q1)
	var t2 := t * t
	var t3 := t2 * t
	var r := p1 * (2.0 * t3 - 3.0 * t2 + 1.0) + d1 * h * (t3 - 2.0 * t2 + t) + p2 * (3.0 * t2 - 2.0 * t3) + d2 * h * (t3 - t2)
	return Vector2(r.y, r.z)


# ---------------------------------------------------------------------------
# Talon
# ---------------------------------------------------------------------------

## Talon en trapèze, plus haut devant, arêtes adoucies ; deux trous traversants avec écrou laiton fendu.
static func _heel(b: _Buf, root: float) -> void:
	# contour (z, y), sens horaire vu de +X : bas avant, bas arrière, haut arrière, haut avant
	var corners := [Vector2(-0.022, 0.0), Vector2(root + 0.018, 0.0), Vector2(root + 0.014, 0.036), Vector2(-0.014, 0.054)]
	var radii := [0.0025, 0.0025, 0.007, 0.007]
	var holes := [Vector2(0.006, 0.0335), Vector2(root - 0.008, 0.0235)]
	var bev := 0.0028
	var steps := 5
	var rows: Array[PackedVector2Array] = []
	for k in steps + 1:
		rows.append(_outline(corners, radii, bev * (1.0 - sin(PI * 0.5 * k / steps))))
	var m := rows[0].size()
	for sgn: float in [1.0, -1.0]:
		# flanc puis congé jusqu'à la face
		var base := b.v.size()
		for k in steps + 2:
			var kk := maxi(k - 1, 0)
			var ang := PI * 0.5 * kk / steps
			var ring := rows[steps - kk]
			for j in m:
				var q := ring[j]
				var x := 0.0 if k == 0 else HEEL_W - bev + bev * sin(ang)
				var tg := ring[(j + 1) % m] - ring[(j + m - 1) % m]
				var out := Vector2(tg.y, -tg.x).normalized()
				var n := Vector3(sin(ang) * sgn, out.y * cos(ang), out.x * cos(ang))
				b.put(Vector3(x * _draft(q.y) * sgn, q.y, q.x), n, q, Vector2(0.0, 1.0))
		for k in steps + 1:
			for j in m:
				var j1 := (j + 1) % m
				b.quad(base + k * m + j, base + k * m + j1, base + (k + 1) * m + j1, base + (k + 1) * m + j, sgn > 0.0)
		# face, coupée en deux entre les trous : chaque moitié est cousue autour du sien
		var face := rows[0]
		var zm: float = ((holes[0] as Vector2).x + (holes[1] as Vector2).x) * 0.5
		for hi in 2:
			var poly := _half(face, zm, hi == 0)
			_face(b, poly, holes[hi], sgn)
			_hole(b, holes[hi], sgn)


## Le talon s'affine un peu vers le haut (boîtier Tuttle).
static func _draft(y: float) -> float:
	return 1.0 - 2.2 * y


static func _outline(c: Array, r: Array, inset: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := c.size()
	for i in n:
		var p: Vector2 = c[i]
		var a := ((c[(i + n - 1) % n] as Vector2) - p).normalized()
		var d := ((c[(i + 1) % n] as Vector2) - p).normalized()
		var half := a.angle_to(d) * 0.5
		var rad := float(r[i])
		var ctr := p + (a + d).normalized() * (rad / absf(sin(half)))
		var n0 := -d.orthogonal() if (-d.orthogonal()).dot(ctr - p) < 0.0 else d.orthogonal()
		var n1 := -a.orthogonal() if (-a.orthogonal()).dot(ctr - p) < 0.0 else a.orthogonal()
		for k in 7:
			# rayon plus petit que le retrait : le coin rentre quand même, sans se retourner
			var dir := n1.slerp(n0, k / 6.0)
			var rr := maxf(rad - inset, 0.0004)
			out.append(ctr + (a + d).normalized() * (maxf(inset + 0.0004 - rad, 0.0) / absf(sin(half))) + dir * rr)
	return out


static func _half(poly: PackedVector2Array, zm: float, front: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		var pin := (p.x < zm) == front
		if pin:
			out.append(p)
		if pin != ((q.x < zm) == front):
			out.append(p.lerp(q, (zm - p.x) / (q.x - p.x)))
	return out


static func _face(b: _Buf, poly: PackedVector2Array, c: Vector2, sgn: float) -> void:
	# chaque point du contour relié au cercle, par angles communs
	var angs: Array[float] = []
	for k in 32:
		angs.append(TAU * k / 32.0 - PI)
	for p in poly:
		angs.append((p - c).angle())
	angs.sort()
	var base := b.v.size()
	for an in angs:
		var dir := Vector2.from_angle(an)
		var far := 0.0
		for i in poly.size():
			var hit = Geometry2D.segment_intersects_segment(c * 1000.0, (c + dir) * 1000.0, poly[i] * 1000.0, poly[(i + 1) % poly.size()] * 1000.0)
			if hit != null:
				far = maxf(far, ((hit as Vector2) / 1000.0 - c).length())
		if far <= 0.0:   # pile sur un sommet
			for p in poly:
				if absf(angle_difference((p - c).angle(), an)) < 0.001:
					far = maxf(far, (p - c).length())
		for q: Vector2 in [c + dir * (HOLE_R + 0.0009), c + dir * far]:
			b.put(Vector3(HEEL_W * _draft(q.y) * sgn, q.y, q.x), Vector3(sgn, 0, 0), q, Vector2(0.0, 1.0))
	var n := angs.size()
	for i in n:
		var j := (i + 1) % n
		b.quad(base + i * 2, base + i * 2 + 1, base + j * 2 + 1, base + j * 2, sgn > 0.0)


## Trou : chanfrein, paroi, fond, puis l'écrou laiton en retrait (fente dessinée par le shader, UV de -1 à 1).
static func _hole(b: _Buf, c: Vector2, sgn: float) -> void:
	var x0 := HEEL_W * _draft(c.y)
	var prof := [[HOLE_R + 0.0009, 0.0, 0.6], [HOLE_R, 0.0009, 0.6], [HOLE_R, 0.0009, 0.0], [HOLE_R, HOLE_DEEP, 0.0],
		[HOLE_R * 0.7, HOLE_DEEP, 1.0]]
	var base := b.v.size()
	var n := 32
	for pr: Array in prof:
		for k in n:
			var dir := Vector2.from_angle(TAU * k / n - PI)
			var q := c + dir * float(pr[0])
			# le chanfrein part de la face, qui suit la dépouille
			var x := (HEEL_W * _draft(q.y) if float(pr[1]) == 0.0 else x0 - float(pr[1]))
			b.put(Vector3(x * sgn, q.y, q.x), Vector3(float(pr[2]) * sgn, -dir.y, -dir.x).normalized(), q, Vector2(float(pr[1]) / HOLE_DEEP, 1.0))
	for r in prof.size() - 1:
		for k in n:
			var k1 := (k + 1) % n
			b.quad(base + r * n + k, base + r * n + k1, base + (r + 1) * n + k1, base + (r + 1) * n + k, sgn > 0.0)
	# écrou : bord arrondi puis dessus
	base = b.v.size()
	var nut := [[0.0, 0.0, 1.0], [0.76, 0.0, 1.0], [0.84, 0.0004, 0.5], [0.85, 0.0016, 0.0]]
	for pr: Array in nut:
		for k in n:
			var dir := Vector2.from_angle(TAU * k / n - PI)
			var q := c + dir * HOLE_R * float(pr[0])
			var ny := 1.0 - float(pr[2])
			b.put(Vector3((x0 - HOLE_DEEP + 0.0014 - float(pr[1])) * sgn, q.y, q.x), Vector3(float(pr[2]) * sgn + 0.01 * sgn, dir.y * ny, dir.x * ny).normalized(),
				dir * float(pr[0]), Vector2(0.0, 2.0))
	for r in nut.size() - 1:
		for k in n:
			var k1 := (k + 1) % n
			b.quad(base + r * n + k, base + r * n + k1, base + (r + 1) * n + k1, base + (r + 1) * n + k, sgn < 0.0)


## Sommets en cours : position, normale, UV (décor), UV2 (part de la corde ; pièce : 0 lame, 1 talon, 2 laiton).
class _Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func put(p: Vector3, nn: Vector3, u: Vector2, u2: Vector2) -> void:
		v.append(p)
		n.append(nn)
		uv.append(u)
		uv2.append(u2)

	func quad(a: int, b: int, c: int, d: int, flip: bool) -> void:
		if not flip:   # Godot : face visible dans le sens horaire
			idx.append_array([a, c, b, a, d, c])
		else:
			idx.append_array([a, b, c, a, c, d])

	func commit(mesh: ArrayMesh, mat: Material) -> void:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_INDEX] = idx
		Gear._add_surface(mesh, arr, mat)
