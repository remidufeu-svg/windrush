extends RefCounted
## Semaphore de la map Bretagne : longere blanche des guetteurs, tour carree a chambre de veille,
## mat de signaux, antennes, radar. Tout est construit en code (voir README.md du lot).
## Reperes : metres, Y haut, le large vers -Z, origine = centre de l'enclos au niveau du sol.

const FOOTPRINT := Vector2(34.0, 25.0)   # enclos compris
const FOUNDATION := 4.0                  # profondeur des murs sous l'origine
const HEIGHT := 27.6                     # paratonnerre
const LOD1_AT := 250.0
const LOD2_AT := 900.0
const FINE_AT := 140.0                   # petits elements (fleurs, haubans fins, ferrures)
const TEX := "res://assets/textures/bretagne/semaphore/"

const DRESSED := 0
const RUBBLE := 1
const LIME := 2
const SLATE := 3
const PAINT := 4
const GLASS := 5
const CLAY := 6
const ZINC := 7
const LEAF := 8
const FLAG := 9
const PAVE := 10
const RADAR := 11
const LIGHT := 12
const ROPE := 13

const C_STONE := Color(0.76, 0.75, 0.74)
const C_RUB := Color(0.78, 0.77, 0.75)
const C_WHITE := Color(0.93, 0.925, 0.90)
const C_BLUE := Color(0.19, 0.36, 0.48)
const C_WOOD := Color(0.90, 0.90, 0.87)
const C_DARK := Color(0.13, 0.14, 0.15)
const C_RED := Color(0.68, 0.13, 0.09)
const C_CLAY := Color(0.52, 0.35, 0.28)
const C_ZINC := Color(0.62, 0.64, 0.66)

# plan (avant decalage OFF, qui ramene l'origine au centre de l'enclos)
const OFF := Vector3(2.0, 0.0, 1.0)
const HX0 := -12.0
const HX1 := 6.1
const HD := 3.6            # demi-profondeur de la longere
const EAVE := 3.5
const RISE := 3.9
const TC := Vector3(8.7, 0.0, -0.4)
const TW := 2.7            # demi-largeur de la tour au sol
const TH := 14.4
const TK := 0.0347         # fruit
const MAST := Vector3(-15.0, 0.12, -8.4)
const YARD := [-18.6, 14.6, -13.2, 11.0]   # x0 x1 z0 z1

static var _cache := {}

## Tampon de geometrie ; quads donnes dans le sens a->b = U, a->d = V, face vers U x V.
class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()

	func vert(p: Vector3, nn: Vector3, tt: Vector3, u: Vector2, u2: Vector2, col: Color) -> void:
		v.push_back(p)
		n.push_back(nn)
		t.push_back(tt.x)
		t.push_back(tt.y)
		t.push_back(tt.z)
		t.push_back(1.0)
		uv.push_back(u)
		uv2.push_back(u2)
		c.push_back(col)

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, col: Color, kind: int, uo := Vector2.ZERO, ao0 := 1.0, ao1 := 1.0) -> void:
		var nn := (cc - a).cross(d - b)
		if nn.length_squared() < 1e-12:
			return
		nn = nn.normalized()
		var tt := b - a
		if tt.length_squared() < 1e-10:
			tt = cc - d
		tt = (tt - nn * tt.dot(nn)).normalized()
		var bb := nn.cross(tt)
		var k := Color(col.r, col.g, col.b, (kind + 0.5) / 16.0)
		var i := v.size()
		for e in 4:
			var p: Vector3 = [a, b, cc, d][e]
			var r := p - a
			vert(p, nn, tt, uo + Vector2(r.dot(tt), r.dot(bb)), Vector2(ao0 if e < 2 else ao1, 0.0), k)
		ix.append_array([i, i + 2, i + 1, i, i + 3, i + 2])

	func mesh(m: Material) -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TANGENT] = t
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = ix
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		am.surface_set_material(0, m)
		return am

var L := 0                     # niveau de detail en cours
var B: Buf                     # gros oeuvre
var F: Buf                     # petits elements (LOD0 seulement)
var rng := RandomNumberGenerator.new()

# ---------------------------------------------------------------- API

static func build(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Semaphore"
	var ms: Array = _meshes(seed)
	var rg := [[0.0, LOD1_AT], [0.0, FINE_AT], [0.0, LOD1_AT], [LOD1_AT, LOD2_AT], [LOD2_AT, 0.0]]
	var nm := ["LOD0", "LOD0_fin", "LOD0_vitres", "LOD1", "LOD2"]
	for i in ms.size():
		var mi := MeshInstance3D.new()
		mi.name = nm[i]
		mi.mesh = ms[i]
		mi.position = OFF
		mi.visibility_range_begin = rg[i][0]
		mi.visibility_range_end = rg[i][1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root

## Le lieu est a 28 m au-dessus de l'eau : emprises donnees pour la carte et les tests.
static func obstacles() -> Array:
	var o := Vector2(OFF.x, OFF.z)
	return [
		[Vector2(HX0, 0.0) + o, Vector2(HX1, 0.0) + o, HD + 0.3, EAVE + RISE, "Touché le sémaphore"],
		[Vector2(TC.x, TC.z - 0.1) + o, Vector2(TC.x, TC.z + 0.1) + o, TW + 0.3, 18.6, "Touché le sémaphore"],
	]

static func material() -> ShaderMaterial:
	if _cache.has("mat"):
		return _cache["mat"]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/bretagne/semaphore.gdshader")
	for e in ["tex_rubble", "nrm_rubble", "tex_grain", "nrm_grain", "tex_paving", "nrm_plaster"]:
		var p: String = TEX + e + ".jpg"
		if ResourceLoader.exists(p):
			m.set_shader_parameter(e, load(p))
	_cache["mat"] = m
	return m

static func _meshes(seed: int) -> Array:
	if _cache.has(seed):
		return _cache[seed]
	var out := []
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.16, 0.24, 0.25, 0.30)
	glass.roughness = 0.04
	glass.metallic_specular = 0.8
	glass.cull_mode = BaseMaterial3D.CULL_BACK
	for lod in 3:
		var s = load("res://scripts/world/bretagne/semaphore.gd").new()
		s.L = lod
		s.rng.seed = 7411 + seed
		s.B = Buf.new()
		s.F = Buf.new()
		var g := Buf.new()
		s._all(g)
		out.append(s.B.mesh(material()))
		if lod == 0:
			out.append(s.F.mesh(material()))
			out.append(g.mesh(glass))
	_cache[seed] = out
	return out

func _all(g: Buf) -> void:
	_longere()
	_bay()
	_tower()
	_watch_room(g)
	_roof_gear()
	_signal_mast()
	_yard()
	if L < 2:
		_shed()
	if L == 0:
		_garden()

# ---------------------------------------------------------------- formes de base

func rr(a: float, b: float) -> float:
	return rng.randf_range(a, b)

func tone(c: Color, k := 0.12) -> Color:
	var f := 1.0 + rr(-k, k)
	var w := rr(-0.025, 0.025)
	return Color(clampf(c.r * f + w, 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f - w, 0, 1))

func q(b: Buf, a0: Vector3, a1: Vector3, a2: Vector3, a3: Vector3, out: Vector3, col: Color, kind: int, uo := Vector2.ZERO, ao := 1.0) -> void:
	if (a2 - a0).cross(a3 - a1).dot(out) >= 0.0:
		b.quad(a0, a1, a2, a3, col, kind, uo, ao, ao)
	else:
		b.quad(a1, a0, a3, a2, col, kind, uo, ao, ao)

## hide : faces cachees (bits 0-2 : -X -Y -Z, bits 3-5 : +X +Y +Z), non construites.
## Boite centree sur x.origin ; bev > 0 : aretes cassees ; jit : coins irreguliers.
func box(b: Buf, x: Transform3D, s: Vector3, col: Color, kind := PAINT, bev := 0.0, jit := 0.0, ao := 1.0, hide := 0) -> void:
	if L > 0:
		bev = 0.0
		jit = 0.0
	var h := s * 0.5
	var uo := Vector2(rr(0, 9), rr(0, 9)) if kind != PAINT else Vector2(x.origin.x, x.origin.y)
	var cor := []
	for i in 8:
		var sg := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		var j := Vector3(rr(-jit, jit), rr(-jit, jit), rr(-jit, jit)) if jit > 0.0 else Vector3.ZERO
		cor.append([sg, h * sg + j])
	var pt := func(i: int, ax: int) -> Vector3:
		var p: Vector3 = cor[i][1]
		if bev > 0.0:
			var sg: Vector3 = cor[i][0]
			for a in 3:
				if a != ax:
					p[a] -= sg[a] * bev
		return x * p
	for ax in 3:
		var a1 := (ax + 1) % 3
		var a2 := (ax + 2) % 3
		var u := a1 if a1 != 1 else a2       # U horizontal, V vertical si possible
		var w := a2 if u == a1 else a1
		for s0 in [0, 1]:
			if hide >> (ax + 3 * s0) & 1:
				continue
			var base: int = s0 << ax
			var o := x.basis[ax] * (1.0 if s0 else -1.0)
			q(b, pt.call(base, ax), pt.call(base | 1 << u, ax), pt.call(base | 1 << u | 1 << w, ax), pt.call(base | 1 << w, ax), o, col, kind, uo, ao)
	if bev <= 0.0:
		return
	for ax in 3:                              # chanfreins le long de l'axe ax
		var a1 := (ax + 1) % 3
		var a2 := (ax + 2) % 3
		for m in 4:
			if (hide >> (a1 + 3 * (m & 1)) & 1) or (hide >> (a2 + 3 * (m >> 1)) & 1):
				continue
			var base := ((m & 1) << a1) | ((m >> 1) << a2)
			var o := x.basis[a1] * (1.0 if m & 1 else -1.0) + x.basis[a2] * (1.0 if m & 2 else -1.0)
			q(b, pt.call(base, a1), pt.call(base | 1 << ax, a1), pt.call(base | 1 << ax, a2), pt.call(base, a2), o, col, kind, uo, ao)
	for i in 8:
		if (hide >> (0 if not i & 1 else 3) & 1) or (hide >> (1 if not i & 2 else 4) & 1) or (hide >> (2 if not i & 4 else 5) & 1):
			continue
		var sg: Vector3 = cor[i][0]
		var p0: Vector3 = pt.call(i, 0)
		var p1: Vector3 = pt.call(i, 1)
		var p2: Vector3 = pt.call(i, 2)
		q(b, p0, p1, p2, p2, x.basis * sg, col, kind, uo, ao)

func bx(b: Buf, c: Vector3, s: Vector3, col: Color, kind := PAINT, yaw := 0.0, bev := 0.0, jit := 0.0) -> void:
	box(b, Transform3D(Basis(Vector3.UP, yaw), c), s, col, kind, bev, jit)

## Bloc de granit taille : aretes cassees, teinte propre.
func stone(b: Buf, x: Transform3D, s: Vector3, k := 0.12, hide := 0) -> void:
	box(b, x, s, tone(C_STONE, k), DRESSED, minf(0.022, s[s.min_axis_index()] * 0.2), 0.007, 1.0, hide)

func axis_basis(d: Vector3) -> Basis:
	var y := d.normalized()
	var r := Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD
	var z := r.cross(y).normalized()
	return Basis(y.cross(z).normalized(), y, z)

func tube(b: Buf, a: Vector3, e: Vector3, r0: float, r1: float, segs: int, col: Color, kind := PAINT, cap := false) -> void:
	lathe(b, Transform3D(axis_basis(e - a), a), [Vector2(r0, 0), Vector2(r1, (e - a).length())], segs, col, kind)
	if cap:
		lathe(b, Transform3D(axis_basis(e - a), e), [Vector2(r1, 0), Vector2(0.0, 0.0)], segs, col, kind)

## Revolution autour de Y : profil de bas en haut (Vector2 rayon, hauteur).
func lathe(b: Buf, x: Transform3D, prof: Array, segs: int, col: Color, kind := PAINT, uv2 := Vector2(1, 0), smooth := false) -> void:
	var k := Color(col.r, col.g, col.b, (kind + 0.5) / 16.0)
	var vv := 0.0
	var nr := []
	for i in prof.size() - 1:
		var d: Vector2 = prof[i + 1] - prof[i]
		nr.append(Vector2(d.y, -d.x).normalized())
	for i in prof.size() - 1:
		var p0: Vector2 = prof[i]
		var p1: Vector2 = prof[i + 1]
		var dl := p0.distance_to(p1)
		var n0: Vector2 = nr[i]
		var n1: Vector2 = nr[i]
		if smooth:
			if i > 0:
				n0 = (nr[i] + nr[i - 1]).normalized()
			if i < nr.size() - 1:
				n1 = (nr[i] + nr[i + 1]).normalized()
		var st := b.v.size()
		for s in segs + 1:
			var a := TAU * s / segs
			var d := Vector3(cos(a), 0, -sin(a))
			var tt := (x.basis * Vector3(-sin(a), 0, -cos(a))).normalized()
			var uu := a * maxf(p0.x, p1.x)
			b.vert(x * (d * p0.x + Vector3.UP * p0.y), (x.basis * (d * n0.x + Vector3.UP * n0.y)).normalized(), tt, Vector2(uu, vv), uv2, k)
			b.vert(x * (d * p1.x + Vector3.UP * p1.y), (x.basis * (d * n1.x + Vector3.UP * n1.y)).normalized(), tt, Vector2(uu, vv + dl), uv2, k)
		for s in segs:
			var i0 := st + s * 2
			b.ix.append_array([i0, i0 + 1, i0 + 2, i0 + 2, i0 + 1, i0 + 3])
		vv += dl

## Cable pesant entre deux points.
func cable(b: Buf, a: Vector3, e: Vector3, r: float, sag: float, col: Color, kind := ROPE) -> void:
	var nseg := 1 if sag <= 0.0 else 6
	var p := a
	for i in nseg:
		var f := float(i + 1) / nseg
		var w := a.lerp(e, f) - Vector3.UP * sag * 4.0 * f * (1.0 - f)
		tube(b, p, w, r, r, 3, col, kind)
		p = w

## Garde-corps : lisses et montants entre deux points.
func rail(a: Vector3, e: Vector3, hh: float, col: Color, step := 1.1, lisses := 3) -> void:
	var nn := maxi(1, roundi(a.distance_to(e) / step))
	if L < 2:
		for i in nn + 1:
			var p := a.lerp(e, float(i) / nn)
			tube(B, p, p + Vector3.UP * hh, 0.024, 0.024, 5 if L == 0 else 3, col)
	for j in (lisses if L == 0 else 1):
		var y := Vector3.UP * (hh * (1.0 - float(j) / lisses))
		tube(B, a + y, e + y, 0.024 if j == 0 else 0.014, 0.024 if j == 0 else 0.014, 6 if L == 0 else 3, col)

## Repere de mur : origine en bas au centre, x = U, y = V, z = N (vers l'exterieur).
static func wx(o: Vector3, nrm: Vector3, tilt := 0.0) -> Transform3D:
	var up := (Vector3.UP - nrm * tilt).normalized()
	var u := Vector3.UP.cross(nrm).normalized()
	return Transform3D(Basis(u, up, u.cross(up)), o)

## Mur perce. hw : demi-largeur selon v ; ops : [u0, u1, v0, v1] ; d : profondeur des tableaux.
func wall(x: Transform3D, hw: Callable, v0: float, v1: float, ops: Array, col: Color, kind: int, cuts := [], d := 0.24, shade := true) -> void:
	var vs := [v0, v1]
	vs.append_array(cuts)
	if L > 1:
		ops = []
	for o in ops:
		vs.append(o[2])
		vs.append(o[3])
	if shade and L == 0:
		vs.append(v1 - 0.6)
		vs.append(v0 + 0.5)
	vs.sort()
	for i in vs.size() - 1:
		var a: float = maxf(vs[i], v0)
		var b: float = minf(vs[i + 1], v1)
		if b - a < 0.002:
			continue
		var m := (a + b) * 0.5
		var act := []
		for o in ops:
			if o[2] < m and o[3] > m:
				act.append(o)
		act.sort_custom(func(p, r): return p[0] < r[0])
		var ao0 := 0.6 + 0.4 * smoothstep(v1, v1 - 0.6, a) if shade else 1.0
		var ao1 := 0.6 + 0.4 * smoothstep(v1, v1 - 0.6, b) if shade else 1.0
		var l0: float = -hw.call(a)
		var l1: float = -hw.call(b)
		for j in act.size() + 1:
			var r0: float = hw.call(a) if j == act.size() else act[j][0]
			var r1: float = hw.call(b) if j == act.size() else act[j][0]
			B.quad(x * Vector3(l0, a, 0), x * Vector3(r0, a, 0), x * Vector3(r1, b, 0), x * Vector3(l1, b, 0), col, kind, Vector2(l0 + x.origin.x + x.origin.z, a), ao0, ao1)
			if j < act.size():
				l0 = act[j][1]
				l1 = l0
	for o in ops:
		var p := func(u: float, v: float, w: float) -> Vector3: return x * Vector3(u, v, w)
		var nx := x.basis.x
		var ny := x.basis.y
		q(B, p.call(o[0], o[2], 0), p.call(o[0], o[2], -d), p.call(o[0], o[3], -d), p.call(o[0], o[3], 0), nx, col, kind, Vector2.ZERO, 0.8)
		q(B, p.call(o[1], o[2], 0), p.call(o[1], o[2], -d), p.call(o[1], o[3], -d), p.call(o[1], o[3], 0), -nx, col, kind, Vector2.ZERO, 0.8)
		q(B, p.call(o[0], o[2], 0), p.call(o[1], o[2], 0), p.call(o[1], o[2], -d), p.call(o[0], o[2], -d), ny, col, DRESSED, Vector2.ZERO, 0.9)
		q(B, p.call(o[0], o[3], 0), p.call(o[1], o[3], 0), p.call(o[1], o[3], -d), p.call(o[0], o[3], -d), -ny, col, kind, Vector2.ZERO, 0.6)

func at(x: Transform3D, u: float, v: float, w := 0.0) -> Transform3D:
	return Transform3D(x.basis, x * Vector3(u, v, w))

func glass(x: Transform3D, u0: float, u1: float, v0: float, v1: float, w: float, curtain := 1.0) -> void:
	var i := B.v.size()
	B.quad(x * Vector3(u0, v0, w), x * Vector3(u1, v0, w), x * Vector3(u1, v1, w), x * Vector3(u0, v1, w), Color(rng.randf(), curtain, 1.0), GLASS)
	B.uv2[i] = Vector2(0, 0)
	B.uv2[i + 1] = Vector2(1, 0)
	B.uv2[i + 2] = Vector2(1, 1)
	B.uv2[i + 3] = Vector2(0, 1)

## Fenetre complete : encadrement de granit, chassis, petits bois, vitre, volets de planches.
func window(x: Transform3D, u: float, v: float, w: float, h: float, shut := C_BLUE, rows := 3, curtain := 1.0, surround := true) -> void:
	var hw := w * 0.5
	if L > 1:
		glass(x, u - hw, u + hw, v, v + h, 0.03, 0.0)
		return
	var d := -0.17
	glass(x, u - hw, u + hw, v, v + h, d, curtain)
	if surround:
		var jw := 0.2
		stone(B, at(x, u, v + h + 0.13, -0.05), Vector3(w + jw * 2 + 0.16, 0.27, 0.17), 0.12, 4)
		stone(B, at(x, u, v - 0.075, -0.02), Vector3(w + 0.34, 0.15, 0.3), 0.12, 4)
		var nn := 4 if L == 0 else 1
		for s in [-1.0, 1.0]:
			for i in nn:
				var ww := jw if L > 0 else (0.3 if i % 2 == 0 else 0.19)
				stone(B, at(x, u + s * (hw + ww * 0.5), v + h * (i + 0.5) / nn, -0.05), Vector3(ww, h / nn - 0.012, 0.15), 0.12, 4)
	var fw := 0.055
	for s in [-1.0, 1.0]:
		box(B, at(x, u + s * (hw - fw * 0.5), v + h * 0.5, d + 0.03), Vector3(fw, h, 0.07), C_WOOD, PAINT, 0.0, 0.0, 1.0, 4)
	box(B, at(x, u, v + h - fw * 0.5, d + 0.03), Vector3(w, fw, 0.07), C_WOOD, PAINT, 0.0, 0.0, 1.0, 4)
	box(B, at(x, u, v + fw * 0.6, d + 0.035), Vector3(w, fw * 1.2, 0.08), C_WOOD, PAINT, 0.0, 0.0, 1.0, 4)
	if L == 0:
		box(B, at(x, u, v + h * 0.5, d + 0.03), Vector3(0.075, h, 0.06), C_WOOD, PAINT, 0.0, 0.0, 1.0, 4)
		for i in range(1, rows):
			box(B, at(x, u, v + h * i / rows, d + 0.012), Vector3(w, 0.026, 0.03), C_WOOD, PAINT, 0.0, 0.0, 1.0, 4)
	if shut.a > 0.5:
		for s in [-1.0, 1.0]:
			_shutter(x, u + s * (hw + 0.06), v, hw - 0.01, h, s, shut)

func _shutter(x: Transform3D, u: float, v: float, w: float, h: float, s: float, col: Color) -> void:
	var a := rr(0.03, 0.1)
	var bs := x.basis * Basis(Vector3.UP, -s * a)
	var o := Transform3D(bs, x * Vector3(u, v, 0.055))
	if L > 0:
		box(B, Transform3D(bs, o * Vector3(s * w * 0.5, h * 0.5, 0)), Vector3(w, h, 0.04), col)
		return
	var pw := w / 4.0
	for i in 4:
		box(B, Transform3D(bs, o * Vector3(s * pw * (i + 0.5), h * 0.5 + 0.01, 0)), Vector3(pw - 0.007, h - 0.03, 0.03), tone(col, 0.07))
	for y in [0.18, 0.82]:
		box(B, Transform3D(bs, o * Vector3(s * w * 0.5, h * y, 0.026)), Vector3(w - 0.05, 0.09, 0.024), tone(col, 0.05))
		box(F, Transform3D(bs, o * Vector3(s * w * 0.4, h * y, 0.042)), Vector3(w * 0.8, 0.028, 0.008), C_DARK)
	box(F, at(x, u + s * (w + 0.03), v - 0.02, 0.06), Vector3(0.03, 0.1, 0.03), C_DARK)

func door(x: Transform3D, u: float, w: float, h: float, col := C_BLUE, transom := true) -> void:
	var d := -0.18
	if L > 1:
		return
	var dh := h - 0.42 if transom else h
	if L == 0:
		var nn := 6
		for i in nn:
			box(B, at(x, u + w * ((i + 0.5) / nn - 0.5), dh * 0.5, d + 0.02), Vector3(w / nn - 0.006, dh, 0.045), tone(col, 0.06))
		for y in [0.25, 1.0, dh - 0.25]:
			box(B, at(x, u, y, d + 0.05), Vector3(w - 0.12, 0.12, 0.025), tone(col, 0.05))
		tube(F, x * Vector3(u + w * 0.36, 1.02, d + 0.06), x * Vector3(u + w * 0.36, 1.02, d + 0.13), 0.028, 0.034, 8, Color(0.6, 0.48, 0.2), ZINC, true)
	else:
		box(B, at(x, u, dh * 0.5, d + 0.02), Vector3(w, dh, 0.05), col)
	if transom:
		glass(x, u - w * 0.5, u + w * 0.5, dh + 0.05, h, d, 0.0)
		box(B, at(x, u, dh + 0.03, d + 0.03), Vector3(w, 0.07, 0.08), C_WOOD, PAINT, 0.0, 0.0, 1.0, 4)
	stone(B, at(x, u, h + 0.16, -0.04), Vector3(w + 0.62, 0.32, 0.2), 0.12, 4)
	var nj := 5 if L == 0 else 1
	for s in [-1.0, 1.0]:
		for i in nj:
			var ww := 0.34 if i % 2 == 0 else 0.21
			stone(B, at(x, u + s * (w * 0.5 + ww * 0.5), h * (i + 0.5) / nj, -0.04), Vector3(ww, h / nj - 0.012, 0.18), 0.12, 4)
	stone(B, at(x, u, 0.0, 0.16), Vector3(w + 0.5, 0.2, 0.5), 0.12, 4)
	stone(B, at(x, u, -0.12, 0.42), Vector3(w + 1.0, 0.2, 0.6), 0.12, 4)

## Pan d'ardoises : a, b = egout ; c, d = haut (confondus pour un triangle). Rangs en relief.
func slates(a: Vector3, b: Vector3, c: Vector3, d: Vector3, sag := 0.0, uo := 0.0) -> void:
	var u := (b - a).normalized()
	var nrm := (b - a).cross((c + d) * 0.5 - a).normalized()
	var up := nrm.cross(u)
	var s := (d - a).dot(up)
	var col := Color(0.9, 0.9, 0.9)
	var rows := 1 if L > 0 else maxi(1, roundi(s / 0.2))
	var seg := 1 if L > 0 else clampi(roundi((b - a).length() / 1.6), 1, 14)
	var pt := func(f: float, t: float, lift: float) -> Vector3:
		var l := a.lerp(d, t)
		var r := b.lerp(c, t)
		var p := l.lerp(r, f) + nrm * lift
		p.y -= sag * sin(PI * f) * t
		return p
	for i in rows:
		var t0 := float(i) / rows
		var t1 := float(i + 1) / rows
		for j in seg:
			var f0 := float(j) / seg
			var f1 := float(j + 1) / seg
			var l0 := 0.028 if L == 0 else 0.015
			var p0: Vector3 = pt.call(f0, t0, l0)
			var p1: Vector3 = pt.call(f1, t0, l0)
			var p2: Vector3 = pt.call(f1, t1, 0.006)
			var p3: Vector3 = pt.call(f0, t1, 0.006)
			var k := B.v.size()
			B.quad(p0, p1, p2, p3, col, SLATE)
			if B.v.size() > k:
				var pp := [p0, p1, p2, p3]
				for e in 4:
					B.uv[k + e] = Vector2((pp[e] - a).dot(u) + uo, (t0 if e < 2 else t1 - 0.0005) * rows * 0.2 if L == 0 else (t0 if e < 2 else t1) * s)
			if L == 0:
				B.quad(pt.call(f0, t0, -0.01), pt.call(f1, t0, -0.01), p1, p0, Color(0.45, 0.45, 0.45), SLATE)

## Faitage en tuiles rondes scellees.
func ridge(a: Vector3, b: Vector3, sag := 0.0, r := 0.13) -> void:
	var ln := a.distance_to(b)
	var nn := maxi(1, roundi(ln / 0.42)) if L == 0 else 1
	for i in nn:
		var f0 := float(i) / nn
		var f1 := float(i + 1) / nn
		var p := a.lerp(b, f0) - Vector3.UP * sag * sin(PI * f0)
		var e := a.lerp(b, f1) - Vector3.UP * sag * sin(PI * f1)
		var j := Vector3.UP * rr(-0.008, 0.008)
		tube(B, p + j, e + j, r + (0.012 if i % 2 else 0.0), r + 0.004, 8 if L == 0 else 4, tone(C_CLAY, 0.16), CLAY)

## Chaine d'angle verticale : blocs alternes. o : pied de l'arete, dx / dz : cotes rentrants.
func quoins(o: Vector3, dx: Vector3, dz: Vector3, h: float, lean := Vector3.ZERO, bh := 0.4) -> void:
	if L > 1:
		return
	if L == 1:
		bh *= 2.0
	var nn := roundi(h / bh)
	bh = h / nn
	for i in nn:
		var a := (0.72 if i % 2 == 0 else 0.42) + rr(-0.05, 0.05)
		var b := (0.42 if i % 2 == 0 else 0.72) + rr(-0.05, 0.05)
		var pr := 0.028 + rr(-0.006, 0.006)
		var c := o + lean * (i + 0.5) * bh + Vector3.UP * (i + 0.5) * bh
		c += dx * (a * 0.5 - pr) + dz * (b * 0.5 - pr)
		var s := Vector3(a, bh - 0.012, b)
		stone(B, Transform3D(Basis(), c), s, 0.16, (8 if dx.x > 0 else 1) | (32 if dz.z > 0 else 4))

# ---------------------------------------------------------------- longere

func _longere() -> void:
	var cx := (HX0 + HX1) * 0.5
	var hl := (HX1 - HX0) * 0.5
	var full := func(_v: float) -> float: return hl
	# soubassement de moellons jusqu'aux fondations
	bx(B, Vector3(cx, (0.55 - FOUNDATION) * 0.5, 0), Vector3(hl * 2 + 0.14, 0.55 + FOUNDATION, HD * 2 + 0.14), C_RUB, RUBBLE)
	var ww := 1.05
	var wh := 1.45
	var sill := 1.0
	for side in [1.0, -1.0]:          # 1 = sud (cour), -1 = nord (mer)
		var x := wx(Vector3(cx, 0, HD * side), Vector3(0, 0, side))
		var us: Array = [-9.8, -6.6, 0.2, 3.5] if side > 0 else [-10.1, -7.5, 1.2, 3.9]
		var ops := []
		for wxp: float in us:
			var u: float = (wxp - cx) * side
			ops.append([u - ww * 0.5, u + ww * 0.5, sill, sill + wh])
			window(x, u, sill, ww, wh)
		if side > 0:
			var du := -3.2 - cx
			ops.append([du - 0.55, du + 0.55, 0.0, 2.45])
			door(x, du, 1.1, 2.45)
		wall(x, full, 0.0, EAVE, ops, C_WHITE, LIME)
	# pignons
	var gw := func(v: float) -> float: return HD if v <= EAVE else maxf(0.0, HD * (1.0 - (v - EAVE) / RISE))
	for s in [-1.0, 1.0]:
		var x := wx(Vector3(HX0 if s < 0 else HX1, 0, 0), Vector3(s, 0, 0))
		var ops := []
		if s < 0:
			ops = [[-0.4, 0.4, 4.35, 5.3], [-2.2, -1.2, 1.0, 2.45], [1.2, 2.2, 1.0, 2.45]]
			window(x, 0.0, 4.35, 0.8, 0.95, C_BLUE, 2)
			window(x, -1.7, 1.0, 1.0, 1.45)
			window(x, 1.7, 1.0, 1.0, 1.45)
		wall(x, gw, 0.0, EAVE + RISE, ops, C_WHITE, LIME, [EAVE], 0.24, false)
		_coping(s)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			if sx > 0:
				continue
			quoins(Vector3(HX0, 0.0, HD * sz), Vector3(1, 0, 0), Vector3(0, 0, -sz), EAVE)
	# toiture
	var ov := 0.22
	var k := RISE / HD
	var ez := HD + ov
	var ey := EAVE - ov * k + 0.06
	var ry := EAVE + RISE + 0.06
	var a := HX0 + 0.05
	var b := HX1 - 0.05
	slates(Vector3(a, ey, ez), Vector3(b, ey, ez), Vector3(b, ry, 0), Vector3(a, ry, 0), 0.07)
	slates(Vector3(b, ey, -ez), Vector3(a, ey, -ez), Vector3(a, ry, 0), Vector3(b, ry, 0), 0.07, 40.0)
	ridge(Vector3(a, ry + 0.0, 0), Vector3(b, ry + 0.0, 0), 0.07, 0.15)
	# corniche de granit et gouttieres
	for s in [-1.0, 1.0]:
		if L == 0:
			var n := 18
			for i in n:
				var px := lerpf(a, b, (i + 0.5) / n)
				if s < 0 and absf(px + 3.2) < 2.9:
					continue
				stone(B, Transform3D(Basis(), Vector3(px, EAVE - 0.2, s * (HD + 0.05))), Vector3((b - a) / n - 0.01, 0.17, 0.24), 0.12, (4 if s > 0 else 32) | 16)
		var parts: Array = [[a, b]] if s > 0 else [[a, -6.4], [0.0, b]]
		for p in parts:
			if L < 2:
				tube(B, Vector3(p[0], ey - 0.03, s * (ez + 0.05)), Vector3(p[1], ey - 0.03, s * (ez + 0.05)), 0.075, 0.075, 8 if L == 0 else 4, C_ZINC, ZINC, true)
		if L == 0:
			for px in ([a + 0.75, b - 0.35] if s > 0 else [a + 0.75, b - 0.35]):
				tube(B, Vector3(px, ey - 0.05, s * (ez + 0.05)), Vector3(px, ey - 0.45, s * (HD + 0.09)), 0.045, 0.045, 8, C_ZINC, ZINC)
				tube(B, Vector3(px, ey - 0.45, s * (HD + 0.09)), Vector3(px, 0.1, s * (HD + 0.13)), 0.045, 0.045, 8, C_ZINC, ZINC)
	# cheminees
	_chimney(Vector3(HX0 + 0.5, EAVE + RISE - 0.95, 0), 1.75)
	_chimney(Vector3(1.0, EAVE + RISE - 0.8, 0), 1.7)
	# lucarnes
	for px in [-8.2, -3.2, 1.85 + 0.55]:
		_dormer(px, 1.0)
	for px in [-8.8, 3.0]:
		_dormer(px, -1.0)
	if L == 0:                       # chassis de toit
		for e in [[-5.7, 1.0], [5.0, 1.0]]:
			var t := 0.55
			var c := Vector3(e[0], lerpf(ey, ry, t) + 0.05, lerpf(ez, 0, t) + 0.05)
			var bs := Basis(Vector3.RIGHT, -atan2(HD, RISE))
			box(B, Transform3D(bs, c), Vector3(0.62, 0.8, 0.09), C_ZINC, ZINC)
			glass(Transform3D(bs, c), -0.25, 0.25, -0.34, 0.34, 0.05, 0.0)

## Rampants de pignon : dalles de granit, crossette en pied, boule au faite.
func _coping(s: float) -> void:
	if L > 1:
		return
	var px := (HX0 + 0.12) if s < 0 else (HX1 - 0.12)
	var ln := Vector2(HD, RISE).length()
	var an := atan2(RISE, HD)
	for sz in [-1.0, 1.0]:
		var d := Vector3(0, RISE, -sz * HD).normalized()
		var nn := Vector3(0, HD, sz * RISE).normalized()
		var bs := Basis(Vector3.RIGHT, d, Vector3.RIGHT.cross(d))
		var n := 7 if L == 0 else 1
		var foot := Vector3(px, EAVE, sz * HD)
		for i in n:
			var t := (i + 0.5) / n
			stone(B, Transform3D(bs, foot + d * ln * t + nn * 0.13), Vector3(0.36, ln / n - 0.012, 0.2), 0.12, 0)
		stone(B, Transform3D(Basis(), foot + Vector3(0, -0.12, sz * 0.12)), Vector3(0.38, 0.34, 0.5))

func _chimney(c: Vector3, h: float) -> void:
	var w := Vector3(0.8, 0, 1.5)
	if L > 0:
		bx(B, c + Vector3.UP * h * 0.5, Vector3(w.x, h, w.z), C_STONE, DRESSED)
		return
	var rows := 6
	for i in rows:
		var y := h * (i + 0.5) / rows
		var cut := 0.55 if i % 2 == 0 else 0.42
		stone(B, Transform3D(Basis(), c + Vector3(0, y, -w.z * 0.5 * (1.0 - cut))), Vector3(w.x, h / rows - 0.008, w.z * cut - 0.008))
		stone(B, Transform3D(Basis(), c + Vector3(0, y, w.z * 0.5 * cut)), Vector3(w.x, h / rows - 0.008, w.z * (1.0 - cut) - 0.008))
	stone(B, Transform3D(Basis(), c + Vector3(0, h * 0.62, 0)), Vector3(w.x + 0.16, 0.12, w.z + 0.16))
	stone(B, Transform3D(Basis(), c + Vector3(0, h + 0.07, 0)), Vector3(w.x + 0.24, 0.16, w.z + 0.24))
	for z in [-0.4, 0.0, 0.4]:
		lathe(B, Transform3D(Basis(), c + Vector3(0, h + 0.14, z)), [Vector2(0.16, 0), Vector2(0.12, 0.35), Vector2(0.145, 0.38), Vector2(0.145, 0.44), Vector2(0.09, 0.44), Vector2(0.08, 0.2)], 10, tone(C_CLAY), CLAY)

## Lucarne a fronton de granit, a cheval sur l'egout.
func _dormer(px: float, s: float) -> void:
	var zf := s * (HD - 0.12)
	var x := wx(Vector3(px, 0, zf), Vector3(0, 0, s))
	var y0 := EAVE - 0.05
	var wh := 1.25
	var hw := 0.86
	var top := y0 + 0.35 + wh + 0.32
	var rise := 0.95
	var back := HD - (top + rise - EAVE) * HD / RISE - 0.15      # le faitage rejoint le toit
	var gw := func(v: float) -> float: return hw if v <= top else maxf(0.0, hw * (1.0 - (v - top) / rise))
	wall(x, gw, y0 - 0.25, top + rise, [[-0.46, 0.46, y0 + 0.35, y0 + 0.35 + wh]], Color(0.8, 0.785, 0.77), DRESSED, [top], 0.2, false)
	window(x, 0.0, y0 + 0.35, 0.92, wh, Color(0, 0, 0, 0), 3)
	var bz := s * back
	for e in [-1.0, 1.0]:            # joues et toit
		var X: float = px + e * hw
		q(B, Vector3(X, y0 - 0.2, zf), Vector3(X, y0 - 0.2, bz), Vector3(X, top, bz), Vector3(X, top, zf), Vector3(e, 0, 0), Color(0.8, 0.8, 0.8), SLATE)
		var ed: float = px + e * (hw + 0.14)
		var ty := top - 0.14 * rise / hw + 0.04
		var zo := zf + s * 0.14
		var p := [Vector3(ed, ty, zo), Vector3(ed, ty, bz), Vector3(px, top + rise + 0.04, bz), Vector3(px, top + rise + 0.04, zo)]
		if e * s > 0:
			slates(p[0], p[1], p[2], p[3], 0.0, rr(0, 9))
		else:
			slates(p[1], p[0], p[3], p[2], 0.0, rr(0, 9))
		if L == 0:                   # rampants
			var d := Vector3(-e * hw, rise, 0)
			var n := 3
			var bs := Basis(d.normalized().cross(Vector3(0, 0, 1)), d.normalized(), Vector3(0, 0, 1))
			for i in n:
				stone(B, Transform3D(bs, Vector3(px + e * hw, top, zf + s * 0.04) + d * ((i + 0.5) / n) + Vector3(e * rise, hw, 0).normalized() * 0.03), Vector3(0.17, d.length() / n - 0.01, 0.26))
			stone(B, Transform3D(Basis(), Vector3(px + e * (hw - 0.02), top - 0.08, zf + s * 0.05)), Vector3(0.34, 0.24, 0.3))
	ridge(Vector3(px, top + rise + 0.06, zf + s * 0.1), Vector3(px, top + rise + 0.06, bz), 0.0, 0.09)
	if L == 0:
		lathe(B, Transform3D(Basis(), Vector3(px, top + rise + 0.06, zf + s * 0.06)), [Vector2(0.1, 0), Vector2(0.06, 0.08), Vector2(0.05, 0.14), Vector2(0.11, 0.22), Vector2(0.13, 0.3), Vector2(0.1, 0.39), Vector2(0.0, 0.44)], 10, C_STONE, DRESSED, Vector2(1, 0), true)

# ---------------------------------------------------------------- ancienne chambre de veille (plan en T de 1862)

func _bay() -> void:
	var o := Vector3(-3.2, 0, -HD)
	var h := 3.55
	var P := [Vector2(2.9, 0.1), Vector2(2.9, -1.6), Vector2(1.5, -3.0), Vector2(-1.5, -3.0), Vector2(-2.9, -1.6), Vector2(-2.9, 0.1)]
	var ap := o + Vector3(0, 6.0, -0.9)
	var bk := o + Vector3(0, 6.0, HD - 1.2)
	var ed := []                      # egout, debord 0,25
	for i in 5:
		var a: Vector2 = P[i]
		var b: Vector2 = P[i + 1]
		var m := (a + b) * 0.5
		var nn := Vector2(b.y - a.y, a.x - b.x).normalized()
		if nn.dot(m - Vector2(0, -0.8)) < 0:
			nn = -nn
		var ln := a.distance_to(b)
		var x := wx(o + Vector3(m.x, 0, m.y), Vector3(nn.x, 0, nn.y))
		var full := func(_v: float) -> float: return ln * 0.5
		var w := 1.0 if i != 2 else 1.15
		var us := [0.0] if i != 2 else [-0.72, 0.72]
		var ops := []
		for u in us:
			ops.append([u - w * 0.5, u + w * 0.5, 0.95, 2.85])
			window(x, u, 0.95, w, 1.9, Color(0, 0, 0, 0), 4, 0.0, false)
			if L < 2:
				stone(B, at(x, u, 0.875, -0.02), Vector3(w + 0.2, 0.15, 0.32), 0.12, 4)
		wall(x, full, 0.0, h, ops, C_WHITE, LIME)
		box(B, at(x, 0, (0.55 - FOUNDATION) * 0.5, -0.1), Vector3(ln + 0.06, 0.55 + FOUNDATION, 0.34), C_RUB, RUBBLE)
		if L == 0:
			var n := maxi(2, roundi(ln / 0.8))
			for k in n:
				stone(B, at(x, ln * ((k + 0.5) / n - 0.5), h - 0.12, 0.03), Vector3(ln / n - 0.01, 0.2, 0.26), 0.12, 4)
	# poteaux d'angle en granit
	if L < 2:
		for i in range(1, 5):
			var p: Vector2 = P[i]
			var yaw := atan2(p.x, p.y + 0.8)
			var n := 8 if L == 0 else 1
			for k in n:
				stone(B, Transform3D(Basis(Vector3.UP, yaw), o + Vector3(p.x, h * (k + 0.5) / n, p.y)), Vector3(0.4 if k % 2 else 0.3, h / n - 0.012, 0.22))
	var ey := h - 0.02
	for e in [[2.9, 0.1], [2.9, -1.6], [1.5, -3.0], [-1.5, -3.0], [-2.9, -1.6], [-2.9, 0.1]]:
		var g := Vector2(e[0], e[1])
		var out := Vector2(signf(g.x) * (0.25 if absf(g.x) > 2 else 0.12), 0.0 if g.y > 0 else (-0.12 if g.y > -2 else -0.25))
		ed.append(o + Vector3(g.x + out.x, ey, g.y + out.y))
	slates(ed[1], ed[0] + Vector3(0, 0, 2.0), bk, ap, 0.0, 3.0)
	slates(ed[2], ed[1], ap, ap, 0.0, 11.0)
	slates(ed[3], ed[2], ap, ap, 0.0, 17.0)
	slates(ed[4], ed[3], ap, ap, 0.0, 23.0)
	slates(ed[5] + Vector3(0, 0, 2.0), ed[4], ap, bk, 0.0, 29.0)
	ridge(ap + Vector3.UP * 0.03, bk + Vector3.UP * 0.03, 0.0, 0.11)
	if L == 0:
		for i in range(1, 5):
			tube(B, ed[i] + Vector3.UP * 0.03, ap + Vector3.UP * 0.02, 0.045, 0.045, 6, Color(0.36, 0.38, 0.4), ZINC)
		for i in 5:
			tube(B, ed[i] - Vector3.UP * 0.03, ed[i + 1] - Vector3.UP * 0.03, 0.065, 0.065, 7, C_ZINC, ZINC)
		lathe(B, Transform3D(Basis(), ap), [Vector2(0.14, 0), Vector2(0.05, 0.25), Vector2(0.09, 0.36), Vector2(0.05, 0.46), Vector2(0.015, 0.6), Vector2(0.01, 1.2), Vector2(0, 1.21)], 8, C_ZINC, ZINC)

# ---------------------------------------------------------------- tour

func _face(k: int) -> Vector3:
	return [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][k]

func _tower() -> void:
	var hw := func(v: float) -> float: return TW - TK * v
	var fl := [3.75, 7.35, 10.95]
	bx(B, TC + Vector3(0, (0.9 - FOUNDATION) * 0.5, 0), Vector3(TW * 2 + 0.3, 0.9 + FOUNDATION, TW * 2 + 0.3), C_RUB, RUBBLE)
	if L < 2:                        # assise taillee du soubassement
		for k in 4:
			var nn := _face(k)
			var x := wx(TC + nn * (TW + 0.07), nn)
			var n := 5 if L == 0 else 1
			for i in n:
				stone(B, at(x, (TW * 2 + 0.2) * ((i + 0.5) / n - 0.5), 0.98, 0.0), Vector3((TW * 2 + 0.2) / n - 0.01, 0.2, 0.26), 0.12, 4)
	for k in 4:
		var nn := _face(k)
		var x := wx(TC + nn * TW, nn, TK)
		var ops := []
		for i in 3:
			var v: float = fl[i] + 0.95
			if k == 3 and i == 0:
				continue             # cote longere : pris dans le toit
			var w := 1.0 if k % 2 == 0 else 0.7
			ops.append([-w * 0.5, w * 0.5, v, v + 1.7])
			window(x, 0.0, v, w, 1.7, Color(0, 0, 0, 0), 4, 0.0 if i == 2 else 1.0)
		if k == 2:
			ops.append([-0.55, 0.55, 0.12, 2.6])
			door(at(x, 0, 0.12), 0.0, 1.1, 2.48)
		if k < 2:
			ops.append([-0.5, 0.5, 1.45, 2.9])
			window(x, 0.0, 1.45, 1.0, 1.45, Color(0, 0, 0, 0))
		wall(x, hw, 0.0, TH, ops, C_WHITE, LIME, [], 0.24, true)
		for y: float in fl:              # bandeaux d'etage
			if L < 2:
				var ww: float = hw.call(y) * 2.0 + 0.12
				var n := 5 if L == 0 else 1
				for i in n:
					stone(B, at(x, ww * ((i + 0.5) / n - 0.5), y, 0.02), Vector3(ww / n - 0.01, 0.22, 0.18), 0.12, 4)
		# ancre de fonte de la Marine sur la face mer
		if k == 0 and L == 0:
			_anchor(Transform3D(x.basis.scaled(Vector3.ONE * 0.8), x * Vector3(0.0, 4.2, 0.02)), 0.0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			quoins(TC + Vector3(sx * (TW - TK), 1.08, sz * (TW - TK)), Vector3(-sx, 0, 0), Vector3(0, 0, -sz), TH - 1.08, Vector3(-sx * TK, 0, -sz * TK))
	# encorbellement : consoles a deux ressauts et dalle de galerie
	var tw := TW - TK * TH
	for k in 4:
		var nn := _face(k)
		var x := wx(TC + nn * tw + Vector3.UP * TH, nn)
		var n := 7
		if L < 2:
			for i in n:
				var u := (tw * 2 - 0.3) * (float(i) / (n - 1) - 0.5)
				stone(B, at(x, u, -0.42, 0.13), Vector3(0.28, 0.3, 0.34), 0.12, 4)
				stone(B, at(x, u, -0.13, 0.3), Vector3(0.28, 0.27, 0.68), 0.12, 4)
		else:
			box(B, at(x, 0, -0.2, 0.2), Vector3(tw * 2 + 0.8, 0.4, 0.4), C_STONE, DRESSED)
		var g := tw + 1.0
		var m := 6 if L == 0 else 1
		for i in m:
			stone(B, at(x, g * 2 * ((i + 0.5) / m - 0.5), 0.13, 0.45), Vector3(g * 2 / m - 0.008, 0.25, 1.12), 0.12, 4)
		var y := TC + Vector3.UP * (TH + 0.25)
		var r := g - 0.1
		var u := Vector3.UP.cross(nn)
		rail(y + nn * r - u * r, y + nn * r + u * r, 1.05, C_WOOD)
	q(B, TC + Vector3(-tw, TH + 0.24, -tw), TC + Vector3(tw, TH + 0.24, -tw), TC + Vector3(tw, TH + 0.24, tw), TC + Vector3(-tw, TH + 0.24, tw), Vector3.UP, C_STONE, DRESSED)
	# descente d'eau et cable le long de la tour
	if L == 0:
		var a := TC + Vector3(TW - 0.65, 0.3, TW + 0.1)
		tube(B, a, a + Vector3(-0.0, TH - 0.6, -TK * TH), 0.05, 0.05, 8, C_ZINC, ZINC)
		tube(F, a + Vector3(-0.18, 0, 0), a + Vector3(-0.18, TH - 0.6, -TK * TH), 0.018, 0.018, 4, C_DARK)

func _anchor(x: Transform3D, y: float) -> void:
	var c := Color(0.1, 0.12, 0.15)
	var p := func(u: float, v: float) -> Vector3: return x * Vector3(u, y + v, 0.03)
	tube(B, p.call(0, -0.32), p.call(0, 0.26), 0.03, 0.025, 6, c)
	tube(B, p.call(-0.17, 0.17), p.call(0.17, 0.17), 0.02, 0.02, 6, c)
	var last: Vector3 = p.call(-0.3, -0.12)
	for i in range(1, 9):
		var a := lerpf(-1.15, 1.15, i / 8.0)
		var e: Vector3 = p.call(sin(a) * 0.32, 0.02 - cos(a) * 0.34)
		tube(B, last, e, 0.028, 0.028, 6, c)
		last = e
	for i in 8:
		var a := TAU * i / 8
		var b := TAU * (i + 1) / 8
		tube(F, p.call(cos(a) * 0.055, 0.31 + sin(a) * 0.055), p.call(cos(b) * 0.055, 0.31 + sin(b) * 0.055), 0.014, 0.014, 4, c)

func _oct(r: float, ch: float, y: float) -> Array:
	var o := []
	for p in [[r, -(r - ch)], [r - ch, -r], [-(r - ch), -r], [-r, -(r - ch)], [-r, r - ch], [-(r - ch), r], [r - ch, r], [r, r - ch]]:
		o.append(TC + Vector3(p[0], y, p[1]))
	return o

func _ring(a: Array, b: Array, col: Color, kind: int, inward := false) -> void:
	for i in 8:
		var j := (i + 1) % 8
		var m: Vector3 = (a[i] + a[j]) * 0.5 - TC
		m.y = 0
		var flat := absf(a[i].y - b[i].y) < 0.001
		q(B, a[i], a[j], b[j], b[i], (Vector3.UP if not inward else Vector3.DOWN) if flat else (m if not inward else -m), col, kind, Vector2(i * 2.0, a[i].y))

func _cap(a: Array, up: float, col: Color, kind: int) -> void:
	q(B, a[0], a[1], a[2], a[3], Vector3.UP * up, col, kind)
	q(B, a[0], a[3], a[4], a[7], Vector3.UP * up, col, kind)
	q(B, a[4], a[5], a[6], a[7], Vector3.UP * up, col, kind)

## Chambre de veille : octogone vitre a glaces inclinees, table de veille, ecrans, toit-terrasse.
func _watch_room(g: Buf) -> void:
	var y0 := TH + 0.24
	var y1 := y0 + 0.95
	var y2 := y1 + 1.55
	var r := 2.0
	var a := _oct(r, 0.75, y0)
	var b := _oct(r, 0.75, y1)
	var c := _oct(r + 0.3, 0.85, y2)
	_ring(a, b, C_WHITE, PAINT)
	if L == 0:
		_ring(_oct(r + 0.05, 0.76, y1 - 0.08), _oct(r + 0.09, 0.77, y1), C_RED, PAINT)
		_ring(_oct(r - 0.12, 0.72, y1), _oct(r + 0.09, 0.77, y1), C_WOOD, PAINT)
		_ring(_oct(r - 0.12, 0.72, y0), _oct(r - 0.12, 0.72, y1), Color(0.55, 0.56, 0.55), PAINT, true)
	for i in 8:
		var j := (i + 1) % 8
		if L > 0:
			# de loin on voit au travers : teinte du ciel plutot que vitre noire
			q(B, b[i], b[j], c[j], c[i], (b[i] + b[j]) * 0.5 - TC - Vector3.UP * y1, Color(0.4, 0.47, 0.51), PAINT)
		else:
			q(g, b[i], b[j], c[j], c[i], (b[i] + b[j]) * 0.5 - TC - Vector3.UP * y1, Color.WHITE, 0)
		if L < 2:
			tube(B, b[i], c[i], 0.05, 0.05, 6 if L == 0 else 4, C_WOOD)
			var n := 2 if a[i].distance_to(a[j]) > 1.5 else 1
			if L == 0:
				for m in range(1, n + 1):
					var f := float(m) / (n + 1)
					if n > 1:
						tube(B, b[i].lerp(b[j], f), c[i].lerp(c[j], f), 0.028, 0.028, 5, C_WOOD)
	# toit : dalle blanche debordante, bandeau rouge
	var o0 := _oct(r + 0.62, 1.0, y2)
	var o1 := _oct(r + 0.62, 1.0, y2 + 0.16)
	var o2 := _oct(r + 0.66, 1.0, y2 + 0.16)
	var o3 := _oct(r + 0.66, 1.0, y2 + 0.42)
	_cap(o0, -1.0, C_WHITE, PAINT)
	_ring(o0, o1, C_WHITE, PAINT)
	_ring(o2, o3, C_RED, PAINT)
	_cap(o3, 1.0, Color(0.5, 0.51, 0.5), PAINT)
	if L > 0:
		return
	# interieur
	_cap(_oct(r - 0.05, 0.75, y0 + 0.02), 1.0, Color(0.3, 0.24, 0.18), PAINT)
	for i in [0, 1, 2]:              # table de veille cote mer
		var p: Vector3 = b[i].lerp(b[i + 1], 0.5)
		var d := (p - TC)
		d.y = 0
		var yw := atan2(d.x, d.z)
		var ln: float = b[i].distance_to(b[i + 1])
		bx(B, p - d.normalized() * 0.42 - Vector3.UP * 0.14, Vector3(ln * 0.92, 0.06, 0.55), Color(0.42, 0.3, 0.2), PAINT, yw)
		for e in ([-0.7, 0.0, 0.7] if i == 1 else [0.0]):
			var sc: Vector3 = p - d.normalized() * 0.32 + Vector3.UP.cross(d.normalized()) * e + Vector3.UP * 0.06
			bx(B, sc, Vector3(0.44, 0.3, 0.05), C_DARK, PAINT, yw)
			var ob: Vector3 = sc - d.normalized() * 0.03
			bx(B, ob, Vector3(0.39, 0.25, 0.012), Color(0.1, 0.42, 0.36), LIGHT, yw)
	bx(B, TC + Vector3(0.0, y0 + 0.45, 0.7), Vector3(0.5, 0.08, 0.5), C_DARK)
	bx(B, TC + Vector3(0.0, y0 + 0.8, 0.95), Vector3(0.48, 0.7, 0.08), C_DARK)
	tube(B, TC + Vector3(0, y0, 0.7), TC + Vector3(0, y0 + 0.45, 0.7), 0.05, 0.05, 6, C_DARK)
	# jumelles sur pied dans la galerie, cote large
	var tp := TC + Vector3(-1.4, y0, -2.7)
	for i in 3:
		var an := TAU * i / 3
		tube(F, tp + Vector3(cos(an) * 0.3, 0, sin(an) * 0.3), tp + Vector3.UP * 1.25, 0.018, 0.018, 5, C_DARK)
	for e in [-0.06, 0.06]:
		tube(F, tp + Vector3(e, 1.36, 0.2), tp + Vector3(e, 1.3, -0.28), 0.045, 0.075, 8, C_DARK, PAINT, true)
	# porte de la galerie cote terre
	bx(B, TC + Vector3(0.55, y0 + 1.15, r + 0.06), Vector3(0.85, 2.2, 0.08), C_BLUE)
	bx(B, TC + Vector3(0.55, y0 + 1.6, r + 0.1), Vector3(0.5, 0.8, 0.03), Color(0.2, 0.25, 0.27))

func _roof_gear() -> void:
	var y := TH + 0.24 + 0.95 + 1.55 + 0.42
	var c := TC + Vector3.UP * y
	var pts := _oct(2.45, 0.95, y)
	for i in 8:
		rail(pts[i], pts[(i + 1) % 8], 0.95, C_WOOD, 1.0, 2)
	# pylone treillis rouge et blanc
	var ph := 6.6
	var bays := 13 if L == 0 else 4
	var pc := c + Vector3(0.75, 0, 0.75)
	var cn := func(k: int, t: float) -> Vector3:
		var w := lerpf(0.3, 0.13, t)
		return pc + Vector3(w if k % 4 in [0, 3] else -w, t * ph, w if k % 4 < 2 else -w)
	if L < 2:
		for i in bays:
			var t0 := float(i) / bays
			var t1 := float(i + 1) / bays
			var col := C_RED if (int(t0 * 5.0) % 2 == 0) else C_WOOD
			for k in 4:
				tube(B, cn.call(k, t0), cn.call(k, t1), 0.026, 0.026, 4 if L == 0 else 3, col)
				if L == 0:
					tube(B, cn.call(k, t1), cn.call(k + 1, t1), 0.012, 0.012, 3, col)
				tube(B, cn.call(k + i % 2, t0), cn.call(k + 1 - i % 2, t1), 0.012 if L == 0 else 0.03, 0.012 if L == 0 else 0.03, 3, col)
	else:
		tube(B, pc, pc + Vector3.UP * ph, 0.22, 0.12, 4, C_RED)
	var top := pc + Vector3.UP * ph
	tube(B, top, top + Vector3.UP * 3.0, 0.03 + 0.02 * L, 0.012 + 0.02 * L, 5, C_ZINC, ZINC)
	bx(B, top + Vector3(0.0, 0.12, 0), Vector3(0.2, 0.14, 0.2), C_RED, LIGHT)
	if L > 1:
		return
	# vergues d'antennes et dipoles VHF
	for e in [[0.55, 1.5, 0.3], [0.8, 1.1, 1.9]]:
		var p: Vector3 = pc + Vector3.UP * ph * e[0]
		var d := Vector3(cos(e[2]), 0, sin(e[2]))
		tube(B, p - d * e[1], p + d * e[1], 0.025, 0.025, 4, C_ZINC, ZINC)
		for s in [-1.0, 1.0]:
			var tpt: Vector3 = p + d * e[1] * s
			tube(B, tpt - Vector3.UP * 0.55, tpt + Vector3.UP * 0.9, 0.022, 0.022, 5, C_WOOD, PAINT, true)
	for e in [[-2.2, -1.2, 3.4], [2.25, -1.2, 2.7], [-2.2, 1.3, 4.1]]:       # fouets
		var p := c + Vector3(e[0], 0, e[1])
		tube(B, p, p + Vector3.UP * e[2], 0.02, 0.008, 4, C_WOOD)
	# radar : pied, boitier, aerien tournant
	var rp := c + Vector3(-0.55, 0, -0.75)
	lathe(B, Transform3D(Basis(), rp), [Vector2(0.34, 0), Vector2(0.2, 0.12), Vector2(0.16, 1.25), Vector2(0.27, 1.32), Vector2(0.27, 1.7), Vector2(0.1, 1.76), Vector2(0.06, 1.9)], 12 if L == 0 else 6, C_WOOD)
	var i0 := B.v.size()
	bx(B, rp + Vector3(0, 1.98, 0), Vector3(2.7, 0.2, 0.16), C_WHITE, RADAR)
	bx(B, rp + Vector3(0, 1.98, -0.09), Vector3(2.6, 0.12, 0.05), C_RED, RADAR)
	for i in range(i0, B.v.size()):
		B.uv2[i] = Vector2(rp.x, rp.z)
	# dome satellite
	var sp := c + Vector3(-1.3, 0, 0.95)
	var pr := [Vector2(0.12, 0), Vector2(0.12, 0.45), Vector2(0.36, 0.5)]
	for i in 7:
		var an := lerpf(-0.35, PI * 0.5, i / 6.0)
		pr.append(Vector2(cos(an) * 0.42, 0.72 + sin(an) * 0.42))
	lathe(B, Transform3D(Basis(), sp), pr, 14 if L == 0 else 7, C_WHITE, PAINT, Vector2(1, 0), true)
	if L == 0:
		bx(B, c + Vector3(1.3, 0.35, -0.9), Vector3(0.8, 0.7, 0.5), Color(0.66, 0.68, 0.67), PAINT, 0.0, 0.02)
		# girouette et anemometre
		var vp := top + Vector3.UP * 1.5
		tube(F, vp - Vector3(0.5, 0, 0), vp + Vector3(0.5, 0, 0), 0.012, 0.012, 4, C_DARK)
		bx(F, vp + Vector3(0.5, 0.18, 0), Vector3(0.24, 0.16, 0.01), C_DARK)
		for i in 3:
			var an := TAU * i / 3
			var e := vp + Vector3(-0.5 + cos(an) * 0.14, 0.2, sin(an) * 0.14)
			tube(F, vp + Vector3(-0.5, 0.2, 0), e, 0.006, 0.006, 3, C_DARK)
			lathe(F, Transform3D(Basis(), e - Vector3.UP * 0.03), [Vector2(0.0, 0), Vector2(0.035, 0.02), Vector2(0.04, 0.06)], 6, C_DARK)
		tube(F, vp - Vector3(0.5, 0, 0), vp + Vector3(-0.5, 0.22, 0), 0.012, 0.012, 4, C_DARK)
		# haubans du pylone
		for p in [pts[0], pts[3], pts[4]]:
			cable(F, pc + Vector3.UP * ph * 0.8, p, 0.008, 0.0, C_DARK)

# ---------------------------------------------------------------- mat de signaux

func _signal_mast() -> void:
	var m := MAST
	var s := 12 if L == 0 else (6 if L == 1 else 4)
	var dark := Color(0.1, 0.1, 0.11)
	if L == 0:
		stone(B, Transform3D(Basis(), m + Vector3(0, 0.15, 0)), Vector3(1.6, 0.35, 1.6))
		for e in [-0.27, 0.27]:
			box(B, Transform3D(Basis(), m + Vector3(e, 0.95, 0)), Vector3(0.12, 1.5, 0.34), dark, PAINT, 0.02)
	var y0 := m + Vector3.UP * 0.3
	tube(B, y0, m + Vector3.UP * 2.2, 0.19, 0.185, s, dark)
	tube(B, m + Vector3.UP * 2.2, m + Vector3.UP * 10.6, 0.185, 0.135, s, C_WOOD)
	var off := Vector3(0, 0, -0.26)
	tube(B, m + off + Vector3.UP * 9.2, m + off + Vector3.UP * 16.6, 0.1, 0.055, s, C_WOOD)
	tube(B, m + off + Vector3.UP * 16.6, m + off + Vector3.UP * 17.6, 0.055, 0.04, s, dark, PAINT, true)
	# vergue et corne
	var yd := Vector3(0.94, 0, 0.34).normalized()
	var yc := m + off + Vector3(0, 12.2, -0.12)
	for e in [-1.0, 1.0]:
		tube(B, yc, yc + yd * 3.6 * e, 0.075, 0.035, s, C_WOOD, PAINT, true)
	var wd := Vector3(0.87, 0, 0.5).normalized()          # sous le vent (ONO)
	var gf := m + Vector3.UP * 6.1
	var ge := gf + wd * 2.7 + Vector3.UP * 1.9
	tube(B, gf, ge, 0.06, 0.035, s, C_WOOD, PAINT, true)
	if L > 1:
		return
	# hune : barres, capelage, chouque
	bx(B, m + Vector3(0, 9.35, -0.13), Vector3(1.5, 0.08, 0.1), dark, PAINT, 0.35)
	bx(B, m + Vector3(0, 9.27, -0.13), Vector3(0.14, 0.12, 0.8), dark, PAINT, 0.35)
	bx(B, m + Vector3(0, 10.55, -0.13), Vector3(0.36, 0.16, 0.62), dark)
	lathe(B, Transform3D(Basis(), m + off + Vector3.UP * 17.6), [Vector2(0.03, 0), Vector2(0.11, 0.05), Vector2(0.11, 0.09), Vector2(0, 0.13)], 10, C_RED)
	var ga := []
	for i in 4:
		var a := PI * 0.25 + TAU * i / 4
		ga.append(m + Vector3(cos(a) * 3.3, 0.0, sin(a) * 3.3))
	var hr := 0.012 if L == 0 else 0.02
	for p: Vector3 in ga:
		tube(B, p + Vector3.UP * 0.4, m + Vector3.UP * 9.2, hr, hr, 3, dark, ROPE)
		tube(B, p + Vector3.UP * 0.4, m + off + Vector3.UP * 15.6, hr, hr, 3, dark, ROPE)
		if L == 0:
			stone(B, Transform3D(Basis(Vector3.UP, rr(0, 1)), p + Vector3(0, 0.15, 0)), Vector3(0.55, 0.55, 0.55))
			tube(F, p + Vector3.UP * 0.4, p.lerp(m, 0.05) + Vector3.UP * 0.95, 0.03, 0.03, 5, C_ZINC, ZINC)
	# cones de tempete sous la vergue
	for e in [[-3.1, 0.0], [-3.1, 1.15]]:
		var p: Vector3 = yc + yd * e[0] - Vector3.UP * (1.7 + e[1])
		lathe(B, Transform3D(Basis(), p), [Vector2(0.0, 0), Vector2(0.36, 0.01), Vector2(0.0, 0.8)], 12 if L == 0 else 6, dark)
	tube(B, yc - yd * 3.1, yc - yd * 3.1 - Vector3.UP * 2.8, hr, hr, 3, dark, ROPE)
	# pavillons : tricolore a la corne, signaux a la vergue
	_flag(ge - Vector3.UP * 0.1, wd, 2.1, 1.4, 0)
	var hz := yc + yd * 3.2
	for i in 4:
		_flag(hz - Vector3.UP * (0.25 + i * 0.92), wd, 0.95, 0.78, i + 1)
	if L > 0:
		return
	var foot := m + Vector3(0.0, 1.0, 0.24)
	cable(F, hz, foot + Vector3(0.1, 0, 0), 0.007, 0.0, C_WOOD)
	cable(F, yc - yd * 3.1, foot - Vector3(0.1, 0, 0), 0.007, 0.0, C_WOOD)
	cable(F, ge, foot, 0.007, 0.15, C_WOOD)
	for e in [-1.0, 1.0]:
		cable(F, yc + yd * 3.5 * e, m + off + Vector3.UP * 16.2, 0.008, 0.0, dark)
	# echelons
	for i in 22:
		var y := 1.3 + i * 0.36
		tube(F, m + Vector3(-0.3, y, 0.02), m + Vector3(0.3, y, 0.02), 0.014, 0.014, 4, dark)

## Pavillon anime : grille de quads recto verso, motif par cellule.
func _flag(o: Vector3, d: Vector3, w: float, h: float, kind: int) -> void:
	var nx := 12 if L == 0 else 6
	var ny := 6 if L == 0 else 3
	if kind == 3:
		ny = 6
	var nn := d.cross(Vector3.UP)
	var ph := rr(0, 6)
	var blue := Color(0.07, 0.15, 0.42)
	var yel := Color(0.88, 0.7, 0.1)
	for i in nx:
		for j in ny:
			var u := (i + 0.5) / nx
			var v := (j + 0.5) / ny
			var c := C_WHITE
			match kind:
				0: c = blue if u < 0.333 else (C_WHITE if u < 0.667 else Color(0.74, 0.08, 0.1))
				1: c = yel if u < 0.5 else blue                                   # K
				2: c = C_WHITE if absf(u - 0.5) < 0.17 and absf(v - 0.5) < 0.17 else blue   # P ou S
				3: c = C_RED if v < 0.34 or v > 0.66 else C_WHITE
				4: c = C_RED if (u < 0.5) == (v < 0.5) else yel                    # damier
			for s in [1.0, -1.0]:
				var k := B.v.size()
				var p := func(a: float, b: float) -> Vector3: return o + d * w * a - Vector3.UP * h * (1.0 - b)
				var a0 := float(i) / nx
				var a1 := float(i + 1) / nx
				var b0 := float(j) / ny
				var b1 := float(j + 1) / ny
				q(B, p.call(a0, b0), p.call(a1, b0), p.call(a1, b1), p.call(a0, b1), nn * s, c, FLAG)
				for e in 4:
					var dd := (B.v[k + e] - o).dot(d)
					B.uv2[k + e] = Vector2(dd, ph + (100.0 if s < 0 else 0.0))
					# meme sens de deformation sur les deux faces : normale commune, voir shader
					B.n[k + e] = nn
					B.t[(k + e) * 4] = d.x
					B.t[(k + e) * 4 + 1] = d.y
					B.t[(k + e) * 4 + 2] = d.z

# ---------------------------------------------------------------- enclos, cour, abri

func _wall_run(a: Vector3, b: Vector3, h: float, th: float, e0 := 0.13, e1 := 0.13) -> void:
	var d := (b - a)
	var ln := d.length()
	d /= ln
	a -= d * e0
	b += d * e1
	ln += e0 + e1
	var nn := d.cross(Vector3.UP)
	var n := maxi(1, roundi(ln / 1.3)) if L == 0 else 1
	var prev := []
	for i in n + 1:
		var c := a + d * ln * i / n
		var e := rr(-0.05, 0.05) if i > 0 and i < n and L == 0 else 0.0
		var hh := h + (rr(-0.05, 0.05) if L == 0 else 0.0)
		var cur := [c + nn * (th * 0.5 + e), c - nn * (th * 0.5 - e), hh]
		if i > 0:
			var u := ln * (i - 1) / n
			for s in 2:
				var o := nn if s == 0 else -nn
				q(B, prev[s] + Vector3.UP * -FOUNDATION, cur[s] + Vector3.UP * -FOUNDATION, cur[s] + Vector3.UP * cur[2], prev[s] + Vector3.UP * prev[2], o, C_RUB, RUBBLE, Vector2(u if s == 0 else -u, -FOUNDATION))
			q(B, prev[0] + Vector3.UP * prev[2], cur[0] + Vector3.UP * cur[2], cur[1] + Vector3.UP * cur[2], prev[1] + Vector3.UP * prev[2], Vector3.UP, C_RUB, RUBBLE)
		prev = cur
	for e in [[a, -d], [b, d]]:
		var p: Vector3 = e[0]
		q(B, p + nn * th * 0.5 - Vector3.UP * FOUNDATION, p - nn * th * 0.5 - Vector3.UP * FOUNDATION, p - nn * th * 0.5 + Vector3.UP * h, p + nn * th * 0.5 + Vector3.UP * h, e[1], C_RUB, RUBBLE)
	if L == 0:                       # couronnement de pierres brutes
		var u := 0.0
		while u < ln - 0.15:
			var w := minf(rr(0.5, 1.05), ln - u)
			var bs := Basis(d, Vector3.UP, d.cross(Vector3.UP)).rotated(d, rr(-0.05, 0.05)).rotated(Vector3.UP, rr(-0.04, 0.04))
			box(B, Transform3D(bs, a + d * (u + w * 0.5) + Vector3.UP * (h + rr(0.05, 0.09))), Vector3(w - 0.03, rr(0.15, 0.22), th + rr(0.02, 0.12)), tone(C_STONE, 0.2), DRESSED, 0.045, 0.03, 1.0, 2)
			u += w

func _yard() -> void:
	var x0: float = YARD[0]
	var x1: float = YARD[1]
	var z0: float = YARD[2]
	var z1: float = YARD[3]
	if L > 1:
		return
	var th := 0.6
	var h := 0.9
	var ch := 3.5                    # angles coupes cote mer
	_wall_run(Vector3(x0, 0, z0 + ch), Vector3(x0 + ch, 0, z0), h, th)
	_wall_run(Vector3(x0 + ch, 0, z0), Vector3(x1 - ch, 0, z0), h, th)
	_wall_run(Vector3(x1 - ch, 0, z0), Vector3(x1, 0, z0 + ch), h, th)
	_wall_run(Vector3(x1, 0, z0 + ch), Vector3(x1, 0, z1), h, th, 0.13, 0.3)
	_wall_run(Vector3(x1, 0, z1), Vector3(-1.7, 0, z1), h, th, -0.3, 0.0)
	_wall_run(Vector3(-4.7, 0, z1), Vector3(x0, 0, z1), h, th, 0.0, -0.3)
	_wall_run(Vector3(x0, 0, z1), Vector3(x0, 0, z0 + ch), h, th, 0.3, 0.13)
	# terrasse dallee cote mer
	var y := 0.12
	var zz := -HD
	B.quad(Vector3(x0, y, zz), Vector3(x1, y, zz), Vector3(x1, y, z0 + ch), Vector3(x0, y, z0 + ch), C_STONE, PAVE)
	B.quad(Vector3(x0, y, z0 + ch), Vector3(x1, y, z0 + ch), Vector3(x1 - ch, y, z0), Vector3(x0 + ch, y, z0), C_STONE, PAVE, Vector2(0, ch - 13.2 + HD + 9.6))
	B.quad(Vector3(x0, y - 0.6, zz), Vector3(x1, y - 0.6, zz), Vector3(x1, y, zz), Vector3(x0, y, zz), C_STONE, DRESSED)
	if L > 0:
		return
	# allee de dalles, de la porte au portail
	for i in 9:
		for s in [-1.0, 1.0]:
			stone(B, Transform3D(Basis(Vector3.UP, rr(-0.03, 0.03)), Vector3(-3.2 + s * 0.46 + rr(-0.03, 0.03), 0.0, HD + 1.1 + i * 0.72)), Vector3(0.86, 0.2, 0.66), 0.12, 2)
	# trottoir le long de la facade sud
	for i in 15:
		if absf(HX0 + 0.6 + i * 1.2 + 3.2) > 1.1:
			stone(B, Transform3D(Basis(), Vector3(HX0 + 0.6 + i * 1.2, -0.02, HD + 0.42)), Vector3(1.18, 0.2, 0.7), 0.12, 2)
	# portail : piliers de granit et barriere blanche
	for s in [-1.0, 1.0]:
		var p := Vector3(-3.2 + s * 1.65, 0, z1)
		for i in 4:
			stone(B, Transform3D(Basis(Vector3.UP, rr(-0.02, 0.02)), p + Vector3(0, 0.2 + i * 0.42, 0)), Vector3(0.62, 0.41, 0.62), 0.16)
		stone(B, Transform3D(Basis(), p + Vector3(0, 1.74, 0)), Vector3(0.8, 0.16, 0.8))
		lathe(B, Transform3D(Basis(), p + Vector3(0, 1.8, 0)), [Vector2(0.2, 0), Vector2(0.12, 0.06), Vector2(0.24, 0.2), Vector2(0.26, 0.32), Vector2(0.2, 0.46), Vector2(0, 0.54)], 12, C_STONE, DRESSED, Vector2(1, 0), true)
		var hinge := p - Vector3(s * 0.34, 0, 0)
		var bs := Basis(Vector3.UP, s * 1.25)
		for i in 7:                   # vantaux ouverts vers la cour
			var u: float = -s * (0.1 + i * 0.17)
			box(B, Transform3D(bs, hinge + bs * Vector3(u, 0.62, 0)), Vector3(0.085, 1.0 + 0.12 * sin(i * PI / 6), 0.024), C_WOOD)
		for yy in [0.35, 0.92]:
			box(B, Transform3D(bs, hinge + bs * Vector3(-s * 0.61, yy, 0.025)), Vector3(1.16, 0.08, 0.03), C_WOOD)
	# borne de la Marine : granit et ancre
	var bp := Vector3(0.4, 0, z1 + 1.0)
	stone(B, Transform3D(Basis(), bp + Vector3(0, 0.1, 0)), Vector3(0.44, 1.7, 0.34))
	_anchor(Transform3D(Basis().scaled(Vector3.ONE * 0.7), bp + Vector3(0, 0.55, 0.17)), 0.0)
	# bancs de granit cote mer et contre la maison
	for e in [[-11.0, -HD - 0.55], [2.6, -HD - 0.55], [-8.2, HD + 0.62]]:
		stone(B, Transform3D(Basis(), Vector3(e[0], 0.55, e[1])), Vector3(1.7, 0.14, 0.42))
		for s in [-0.6, 0.6]:
			stone(B, Transform3D(Basis(), Vector3(e[0] + s, 0.27, e[1])), Vector3(0.2, 0.42, 0.36))
	_cannon(Vector3(3.6, 0.12, -11.4))

## Petit canon d'alarme sur affut, pointe vers le large.
func _cannon(p: Vector3) -> void:
	var iron := Color(0.12, 0.125, 0.13)
	var wood := Color(0.36, 0.25, 0.16)
	var bs := Basis(Vector3.RIGHT, -PI * 0.5 + 0.12)
	lathe(B, Transform3D(bs, p + Vector3(0, 0.78, 0.55)), [Vector2(0, -0.2), Vector2(0.06, -0.17), Vector2(0.04, -0.08), Vector2(0.15, 0), Vector2(0.18, 0.08), Vector2(0.17, 0.5), Vector2(0.185, 0.52), Vector2(0.185, 0.58), Vector2(0.14, 0.62), Vector2(0.11, 1.45), Vector2(0.15, 1.58), Vector2(0.14, 1.64), Vector2(0.07, 1.64), Vector2(0.06, 1.3)], 14, iron, PAINT)
	for s in [-1.0, 1.0]:
		box(B, Transform3D(Basis(), p + Vector3(s * 0.24, 0.5, 0.15)), Vector3(0.09, 0.42, 0.95), wood, PAINT, 0.015)
		box(B, Transform3D(Basis(), p + Vector3(s * 0.24, 0.3, 0.55)), Vector3(0.09, 0.3, 0.5), wood, PAINT, 0.015)
		for z in [-0.18, 0.55]:
			tube(B, p + Vector3(s * 0.28, 0.17, z), p + Vector3(s * 0.4, 0.17, z), 0.17, 0.17, 12, wood, PAINT, true)
	for z in [-0.18, 0.55]:
		box(B, Transform3D(Basis(), p + Vector3(0, 0.2, z)), Vector3(0.7, 0.09, 0.12), wood)

## Abri de pierre (ancienne soute a charbon), au sud-ouest de la cour.
func _shed() -> void:
	var c := Vector3(-15.6, 0, 7.4)
	var hl := 2.0
	var hd := 1.6
	var e := 2.1
	var ri := 1.55
	for s in [-1.0, 1.0]:
		var x := wx(c + Vector3(s * hl, 0, 0), Vector3(s, 0, 0))
		var gw := func(v: float) -> float: return hd if v <= e else maxf(0.0, hd * (1.0 - (v - e) / ri))
		var ops := [[-0.5, 0.5, 0.0, 1.95]] if s > 0 else []
		wall(x, gw, 0.0, e + ri, ops, C_RUB, RUBBLE, [e], 0.24, false)
		if s > 0:
			door(x, 0.0, 1.0, 1.95, C_BLUE, false)
		var z := wx(c + Vector3(0, 0, s * hd), Vector3(0, 0, s))
		wall(z, func(_v: float) -> float: return hl, 0.0, e, [], C_RUB, RUBBLE)
	bx(B, c - Vector3.UP * FOUNDATION * 0.5, Vector3(hl * 2, FOUNDATION, hd * 2), C_RUB, RUBBLE)
	var o := 0.16
	var ey := e - o * ri / hd + 0.05
	var ry := e + ri + 0.05
	slates(c + Vector3(-hl - o, ey, hd + o), c + Vector3(hl + o, ey, hd + o), c + Vector3(hl + o, ry, 0), c + Vector3(-hl - o, ry, 0), 0.05, 50.0)
	slates(c + Vector3(hl + o, ey, -hd - o), c + Vector3(-hl - o, ey, -hd - o), c + Vector3(-hl - o, ry, 0), c + Vector3(hl + o, ry, 0), 0.05, 60.0)
	ridge(c + Vector3(-hl - o, ry, 0), c + Vector3(hl + o, ry, 0), 0.05, 0.1)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			quoins(c + Vector3(sx * hl, 0, sz * hd), Vector3(-sx, 0, 0), Vector3(0, 0, -sz), e)

# ---------------------------------------------------------------- hortensias

func _garden() -> void:
	var cols := [Color(0.36, 0.46, 0.78), Color(0.47, 0.42, 0.76), Color(0.74, 0.46, 0.62), Color(0.42, 0.55, 0.82)]
	for e in [[-11.3, 4.75, 0.75], [-4.9, 4.75, 0.7], [-1.5, 4.75, 0.72], [1.85, 4.75, 0.8], [5.1, 4.7, 0.7], [-13.0, 2.0, 0.8], [-13.0, 0.0, 0.85], [-6.2, 10.1, 0.7], [-0.3, 10.1, 0.72]]:
		_hydrangea(Vector3(e[0], 0, e[1]), e[2], cols[rng.randi() % 4])

func _hydrangea(p: Vector3, r: float, col: Color) -> void:
	for i in 210:                      # feuilles
		var a := rr(0, TAU)
		var el := asin(rr(0.0, 1.0))
		var d := Vector3(cos(a) * cos(el), sin(el) * 1.05, sin(a) * cos(el))
		var c := p + d * r * rr(0.72, 1.0) + Vector3.UP * 0.08
		var t := d.cross(Vector3(rr(-1, 1), rr(-1, 1), rr(-1, 1))).normalized()
		var b := d.cross(t).normalized()
		var s := rr(0.06, 0.1)
		var g := tone(Color(0.23, 0.33, 0.15), 0.3)
		var dn := -d * s * 0.35
		F.quad(c - t * s * 1.3 + dn, c - b * s * 0.75, c + t * s * 1.3 + dn, c + b * s * 0.75, g, LEAF)
	for i in 24:                      # boules de fleurs
		var a := rr(0, TAU)
		var el := asin(rr(0.15, 0.98))
		var d := Vector3(cos(a) * cos(el), sin(el) * 1.05, sin(a) * cos(el))
		var s := rr(0.065, 0.105)
		lathe(F, Transform3D(axis_basis(d), p + d * r * rr(0.95, 1.06) + Vector3.UP * 0.08), [Vector2(s * 0.9, -s * 0.4), Vector2(s, 0.0), Vector2(s * 0.7, s * 0.6), Vector2(0.0, s * 0.85)], 7, tone(col, 0.18), LEAF, Vector2(1, 0), true)
	# coeur sombre du massif
	lathe(F, Transform3D(Basis(), p), [Vector2(r * 0.7, 0), Vector2(r * 0.78, r * 0.4), Vector2(r * 0.5, r * 0.8), Vector2(0, r * 0.9)], 9, Color(0.1, 0.16, 0.07), LEAF, Vector2(0.6, 0), true)
