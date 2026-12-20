extends RefCounted
## Arbres procéduraux réalistes (cartes alpha texturées + troncs lisses) : pin maritime, chêne, cyprès de Lambert.
## API : TreeGen.make(species, seed, lod) -> ArrayMesh à 2 surfaces (0 écorce, 1 feuillage), matériaux déjà posés.
## Chaque graine donne un arbre différent : hauteur, inclinaison (vent), branches, couronne, teinte.
## species : 0 pin maritime, 1 chêne, 2 cyprès de Lambert ; lod : 0 près, 1 moyen, 2 loin. Origine = pied.

const SAPIN := 0
const CHENE := 1
const CYPRES := 2
const PINMAR := 3
const AJONC := 4
const RONCE := 5
const BUISSON := 6
const OYAT := 7
const MASSE := 8
const NAMES := ["sapin", "chene", "cypres_lambert", "pin_maritime", "ajonc", "ronce", "buisson", "oyat", "masse"]
const TEX := ["conifer_spray", "oak_leaves", "conifer_spray", "pine_needles", "gorse", "bramble", "shrub_leaves", "oyat", "mass_leaves"]
const BARK := ["bark_oak", "bark_oak", "bark_cypress", "bark_oak", "bark_oak", "bark_oak", "bark_oak", "bark_oak", "bark_oak"]  # PBR (_c, _n, _r, _ao)
const BARK_TINT := [Color(0.5, 0.42, 0.37), Color(0.72, 0.66, 0.58), Color(1.0, 0.72, 0.56), Color(0.6, 0.5, 0.44), Color(0.45, 0.4, 0.3), Color(0.62, 0.34, 0.3), Color(0.5, 0.42, 0.35), Color(0.5, 0.45, 0.35), Color(0.5, 0.45, 0.4)]
const FOL_TONE := [Vector3(0.5, 0.66, 0.5), Vector3(0.5, 0.58, 0.42), Vector3(0.45, 0.6, 0.46), Vector3(0.9, 0.95, 0.95), Vector3(0.95, 0.95, 0.85), Vector3(0.85, 0.95, 0.8), Vector3(0.8, 0.9, 0.75), Vector3(0.95, 0.98, 0.9), Vector3(0.4, 0.5, 0.34)]
const BARK_TILE := 1.7  # mètres par répétition de texture (zoom)
static var _lean_override := Vector3.ZERO

static var _mats := {}

class Buf:
	var v := PackedVector3Array(); var n := PackedVector3Array()
	var c := PackedColorArray(); var uv := PackedVector2Array()
	var tg := PackedFloat32Array()
	func add(p: Vector3, nn: Vector3, col: Color, u: Vector2, t: Plane = Plane(0, 0, 0, 0)) -> void:
		v.append(p); n.append(nn); c.append(col); uv.append(u)
		tg.append(t.normal.x); tg.append(t.normal.y); tg.append(t.normal.z); tg.append(t.d)
	func tri_out(a: Array, b: Array, d: Array) -> void:
		# a,b,d = [pos, normal, color, uv] ; ordre horaire vu de l'extérieur (normale moyenne)
		var cr: Vector3 = ((b[0] as Vector3) - (a[0] as Vector3)).cross((d[0] as Vector3) - (a[0] as Vector3))
		var nn: Vector3 = (a[1] as Vector3) + (b[1] as Vector3) + (d[1] as Vector3)
		if cr.dot(nn) > 0.0:
			var t := b; b = d; d = t
		for q in [a, b, d]: add(q[0], q[1], q[2], q[3], q[4] if q.size() > 4 else Plane(0, 0, 0, 0))

static func _mat(sp: int) -> Array:
	if _mats.has(sp): return _mats[sp]
	var bm := StandardMaterial3D.new()
	var bn: String = BARK[sp]
	bm.albedo_texture = load("res://assets/trees/%s_c.jpg" % bn)
	bm.albedo_color = BARK_TINT[sp]
	bm.normal_enabled = true
	bm.normal_texture = load("res://assets/trees/%s_n.jpg" % bn)
	bm.normal_scale = 1.4
	bm.roughness_texture = load("res://assets/trees/%s_r.jpg" % bn)
	bm.roughness = 1.0
	if ResourceLoader.exists("res://assets/trees/%s_ao.jpg" % bn):
		bm.ao_enabled = true
		bm.ao_texture = load("res://assets/trees/%s_ao.jpg" % bn)
	bm.vertex_color_use_as_albedo = true
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/tree_foliage.gdshader")
	fm.set_shader_parameter("tex", load("res://assets/trees/%s.png" % TEX[sp]))
	fm.set_shader_parameter("tone", FOL_TONE[sp])
	if sp == CYPRES: fm.set_shader_parameter("sss", 0.12)
	var im := ShaderMaterial.new()
	im.shader = fm.shader
	im.set_shader_parameter("tex", load("res://assets/trees/ivy_leaves.png"))
	im.set_shader_parameter("tone", Vector3(0.8, 0.88, 0.8))
	im.set_shader_parameter("wind_amp", 0.02)
	_mats[sp] = [bm, fm, im]
	return _mats[sp]

# ---------- primitives ----------
## Tube lisse (tronc, branche) : normales radiales, silhouette irrégulière, UV + tangentes pour l'écorce PBR
static func tube(b: Buf, pts: Array, radii: Array, sides: int, tint: Color, rng: RandomNumberGenerator, vscale := 0.5) -> void:
	var rings: Array = []
	var run := 0.0
	var reps := maxf(1.0, roundf(TAU * float(radii[0]) / BARK_TILE))
	var vk := reps / (TAU * float(radii[0]))  # même échelle en v qu'en u
	var ph := rng.randf() * 6.0
	var amp := 0.09 if float(radii[0]) > 0.15 else 0.04
	for i in pts.size():
		var p: Vector3 = pts[i]
		var tg: Vector3
		if i == 0: tg = pts[1] - pts[0]
		elif i == pts.size() - 1: tg = pts[i] - pts[i - 1]
		else: tg = pts[i + 1] - pts[i - 1]
		tg = tg.normalized()
		var side := tg.cross(Vector3.UP)
		if side.length() < 0.05: side = tg.cross(Vector3.RIGHT)
		side = side.normalized()
		var up2 := side.cross(tg).normalized()
		if i > 0: run += (pts[i] as Vector3).distance_to(pts[i - 1])
		var ring: Array = []
		var rn := 1.0 + rng.randf_range(-0.05, 0.05)
		for k in sides + 1:
			var a := TAU * k / sides
			var dir := side * cos(a) + up2 * sin(a)
			var kk := k % sides
			var rr := float(radii[i]) * rn * (1.0 + amp * sin(kk * 1.9 + i * 2.1 + ph) + amp * 0.6 * sin(kk * 4.3 + i * 0.9 + ph * 2.0))
			var tan := (-side * sin(a) + up2 * cos(a)).normalized()
			var wv := 1.0 if dir.cross(tan).dot(tg) > 0.0 else -1.0
			ring.append([p + dir * rr, dir, tint, Vector2(float(k) / sides * reps, run * vk), Plane(tan, wv)])
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var a: Array = rings[i][k]; var bb: Array = rings[i][k + 1]
			var c: Array = rings[i + 1][k]; var d: Array = rings[i + 1][k + 1]
			b.tri_out(a, bb, c); b.tri_out(bb, d, c)

static func _taper(steps: int, r0: float, r1: float, flare := 0.0) -> Array:
	var r: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		r.append(lerpf(r0, r1, t) + flare * pow(1.0 - t, 5.0))
	return r

## Carte de feuillage : quad (2 tris). anchored = pied au centre bas, sinon centrée.
static func card(f: Buf, p: Vector3, u: Vector3, v: Vector3, w: float, h: float, anchored: bool,
		ncenter: Vector3, tint: Color, wind: float) -> void:
	var y0 := 0.0 if anchored else -0.5
	var cs := [Vector3(-0.5, y0 + 1.0, 0), Vector3(0.5, y0 + 1.0, 0), Vector3(-0.5, y0, 0), Vector3(0.5, y0, 0)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]
	if anchored: uvs = [Vector2(0, 0.0), Vector2(1, 0.0), Vector2(0, 0.96), Vector2(1, 0.96)]
	var q: Array = []
	for i in 4:
		var pos: Vector3 = p + u * (cs[i].x * w) + v * (cs[i].y * h)
		var dn := (pos - ncenter) * Vector3(1, 0.8, 1)
		var nn := (dn.normalized() + Vector3.UP * 0.25).normalized()
		var wv := wind * (0.25 if (anchored and i >= 2) else 1.0)
		q.append([pos, nn, Color(tint.r, tint.g, tint.b, wv), uvs[i]])
	for t in [[0, 1, 2], [1, 3, 2]]:
		for i in t: f.add(q[i][0], q[i][1], q[i][2], q[i][3])

static func _basis_from(v: Vector3, rng: RandomNumberGenerator) -> Array:
	v = v.normalized()
	var r := v.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)))
	if r.length() < 0.05: r = v.cross(Vector3.RIGHT)
	return [r.normalized(), v]

static func _tint(rng: RandomNumberGenerator, hue: float, shade: float) -> Color:
	var j := rng.randf_range(0.88, 1.1)
	return Color((1.0 + hue * 0.35) * j * shade, (1.0 + hue * 0.05) * j * shade, (1.0 - hue * 0.45) * j * shade)

# ---------- espèces ----------
static func make(species: int, seed_: int, lod: int = 0) -> ArrayMesh:
	var bufs := [Buf.new(), Buf.new(), Buf.new()]
	var rng := RandomNumberGenerator.new(); rng.seed = seed_ * 7919 + species * 104729 + 13
	match species:
		SAPIN: _sapin(bufs[0], bufs[1], rng, lod, bufs[2])
		CHENE: _chene(bufs[0], bufs[1], rng, lod, bufs[2])
		CYPRES: _cypres(bufs[0], bufs[1], rng, lod)
		PINMAR: _pinmar(bufs[0], bufs[1], rng, lod, bufs[2])
		AJONC: _ajonc(bufs[1], rng, lod)
		RONCE: _ronce(bufs[0], bufs[1], rng, lod)
		OYAT: _oyat(bufs[1], rng, lod)
		MASSE: _masse(bufs[1], rng, lod)
		_: _buisson(bufs[0], bufs[1], rng, lod)
	return _finish(species, bufs)

static func _finish(species: int, bufs: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	var mats := _mat(species)
	for i in 3:
		var bf: Buf = bufs[i]
		if bf.v.is_empty(): continue
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = bf.v; arr[Mesh.ARRAY_NORMAL] = bf.n
		arr[Mesh.ARRAY_COLOR] = bf.c; arr[Mesh.ARRAY_TEX_UV] = bf.uv
		if i == 0: arr[Mesh.ARRAY_TANGENT] = bf.tg
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(m.get_surface_count() - 1, mats[i])
	return m

## Bosquet / groupe : n individus fusionnés en un seul mesh (pins qui divergent, touffes d'ajonc, ronciers...)
static func make_patch(species: int, seed_: int, lod: int, n: int, radius: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new(); rng.seed = seed_ * 31 + 7
	var bufs := [Buf.new(), Buf.new(), Buf.new()]
	var mats := _mat(species)
	for i in n:
		var ang := TAU * i / n + rng.randf_range(-0.5, 0.5)
		var dirv := Vector3(cos(ang), 0, sin(ang))
		var pos := dirv * radius * rng.randf_range(0.25, 1.0)
		var yaw := 0.0
		if species == OYAT: _lean_override = Vector3(cos(seed_ * 0.7), 0, sin(seed_ * 0.7)) + Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		elif species == PINMAR: _lean_override = dirv * rng.randf_range(1.5, 4.5)
		else: yaw = rng.randf() * TAU
		var m := make(species, seed_ * 17 + i, lod)
		_lean_override = Vector3.ZERO
		var bs := Basis(Vector3.UP, yaw) * (1.0 if species != PINMAR else 1.0)
		var sc := rng.randf_range(0.85, 1.15)
		bs = bs.scaled(Vector3.ONE * sc)
		for si in m.get_surface_count():
			var k := mats.find(m.surface_get_material(si))
			var arr := m.surface_get_arrays(si)
			var dst: Buf = bufs[k]
			var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var cc: PackedColorArray = arr[Mesh.ARRAY_COLOR]; var uu: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var tgs = arr[Mesh.ARRAY_TANGENT]
			for j in vv.size():
				var tg := Plane(0, 0, 0, 0)
				if k == 0 and tgs != null:
					tg = Plane(bs.orthonormalized() * Vector3(tgs[j * 4], tgs[j * 4 + 1], tgs[j * 4 + 2]), tgs[j * 4 + 3])
				dst.add(bs * vv[j] + pos, (bs.orthonormalized() * nn[j]), cc[j], uu[j], tg)
	return _finish(species, bufs)

## Lierre : tiges qui montent le long d'un tronc, tirage selon la graine (pas sur tous les arbres)
static func _ivy(iv: Buf, rng: RandomNumberGenerator, pts: Array, radii: Array, prob: float, lod: int) -> void:
	if lod > 0 or rng.randf() > prob: return
	var nv := rng.randi_range(1, 3)
	for v in nv:
		var a := rng.randf() * TAU
		var tmax := rng.randf_range(0.25, 0.85)
		var n := int(rng.randf_range(10, 24))
		var seg := pts.size() - 1
		for i in n:
			var t := tmax * float(i) / n + rng.randf_range(-0.02, 0.02)
			t = clampf(t, 0.0, 1.0)
			var fi := t * seg
			var i0 := mini(int(fi), seg - 1)
			var f := fi - i0
			var p: Vector3 = (pts[i0] as Vector3).lerp(pts[i0 + 1], f)
			var r := lerpf(float(radii[i0]), float(radii[i0 + 1]), f)
			var tg: Vector3 = ((pts[i0 + 1] as Vector3) - (pts[i0] as Vector3)).normalized()
			var side := tg.cross(Vector3.UP)
			if side.length() < 0.05: side = tg.cross(Vector3.RIGHT)
			side = side.normalized()
			var up2 := side.cross(tg).normalized()
			a += rng.randf_range(-0.25, 0.25)
			var out := side * cos(a) + up2 * sin(a)
			var pos := p + out * (r * 1.1 + 0.03)
			var sz := rng.randf_range(0.5, 0.9) * clampf(r * 3.0, 0.5, 1.0) * (1.0 - 0.4 * t / maxf(tmax, 0.1))
			# à plat sur l'écorce : la carte est tangente au tronc, orientée vers le haut avec un roulis aléatoire
			var vv := tg.rotated(out, rng.randf_range(-0.8, 0.8)).normalized()
			var u2 := vv.cross(out).normalized()
			card(iv, pos, u2, vv, sz, sz, true, p - out * 0.5, _tint(rng, 0.0, rng.randf_range(0.75, 1.05)), 0.0)

static func _roots(bk: Buf, rng: RandomNumberGenerator, r0: float, n: int) -> void:
	var a0 := rng.randf() * TAU
	for i in n:
		var a := a0 + TAU * i / n + rng.randf_range(-0.4, 0.4)
		var d := Vector3(cos(a), 0, sin(a))
		var L := r0 * rng.randf_range(2.4, 3.6)
		tube(bk, [d * L - Vector3(0, 0.25, 0), d * L * 0.55 + Vector3(0, r0 * 0.25, 0), d * r0 * 0.5 + Vector3(0, r0 * 1.4, 0)],
			[r0 * 0.22, r0 * 0.4, r0 * 0.75], 6, Color(1, 1, 1), rng, 1.0)

static func _wind_dir(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()

## Sapin / conifère à rameaux étagés (LeafSet019) : cône irrégulier, branches qui retombent
static func _sapin(bk: Buf, fo: Buf, rng: RandomNumberGenerator, lod: int, iv: Buf) -> void:
	var h := rng.randf_range(4.5, 8.5)
	var lean := _wind_dir(rng) * rng.randf_range(0.0, 0.4)
	var hue := rng.randf_range(-1.0, 1.0)
	var wmax := rng.randf_range(1.7, 2.3) * h / 7.0
	var steps := 5 if lod == 0 else 3
	var pts: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		pts.append(Vector3(0, h * t, 0) + lean * t * t)
	tube(bk, pts, _taper(steps, 0.14 * h / 7.0, 0.025, 0.08), 8 if lod == 0 else 5, Color(1, 1, 1), rng, 0.5)
	var nt := int(h * 2.2) if lod == 0 else (int(h * 0.9) if lod == 1 else 4)
	var csz := 1.0 if lod == 0 else (1.35 if lod == 1 else 2.0)
	var cen := Vector3(0, h * 0.5, 0)
	for i in nt:
		var t := lerpf(0.12, 0.99, float(i) / maxf(nt - 1, 1))
		var y := h * t
		var R := wmax * pow(1.0 - t, 0.85) + 0.18
		var nb := rng.randi_range(8, 10) if lod == 0 else (5 if lod == 1 else 3)
		var a0 := rng.randf() * TAU
		var base := Vector3(0, y, 0) + lean * t * t
		for j in nb:
			var a := a0 + TAU * j / nb + rng.randf_range(-0.35, 0.35)
			var dir := Vector3(cos(a), 0, sin(a))
			var len := R * rng.randf_range(0.8, 1.15)
			var droop := rng.randf_range(0.0, 0.5)
			var v := (dir * cos(droop) - Vector3.UP * sin(droop)).normalized()
			var u := v.cross(Vector3.UP).normalized()
			var tint := _tint(rng, hue, lerpf(0.6, 1.0, t) * rng.randf_range(0.88, 1.02))
			var wf := clampf(0.2 + 0.7 * len / 2.0, 0.0, 1.0)
			card(fo, base, u, v, len * 1.0 * csz, len * 1.05 * csz, true, cen, tint, wf)
			if lod < 2:
				var v2 := (v * cos(0.35) + Vector3.UP * sin(0.35)).normalized()
				card(fo, base, u, v2, len * 0.7 * csz, len * 0.9 * csz, true, cen, tint, wf)
	var yaw := rng.randf() * TAU
	card(fo, Vector3(0, h * 0.95, 0) + lean, Vector3(cos(yaw), 0, sin(yaw)), Vector3.UP, 0.4 * csz, 0.7 * csz, true, cen, _tint(rng, hue, 0.7), 0.4)

## Pin maritime / pin des Landes (photos de remi) : tronc très haut, nu et fin, penché, houppier en plateaux aérés
static func _pinmar(bk: Buf, fo: Buf, rng: RandomNumberGenerator, lod: int, iv: Buf) -> void:
	var h := rng.randf_range(14.0, 23.0)
	var wind := _wind_dir(rng)
	var lean := wind * rng.randf_range(0.6, 3.8)
	if _lean_override != Vector3.ZERO: lean = _lean_override
	var sway := _wind_dir(rng)
	var hue := rng.randf_range(-1.0, 1.0)
	var r0 := rng.randf_range(0.2, 0.34) * (h / 18.0)
	var steps := 10 if lod == 0 else (6 if lod == 1 else 3)
	var sides := 10 if lod == 0 else (6 if lod == 1 else 4)
	var wob := rng.randf() * 6.0; var wamp := rng.randf_range(0.2, 0.9)
	var pts: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		pts.append(Vector3(0, h * t, 0) + lean * pow(t, 1.6) + sway * wamp * sin(t * PI * 1.3 + wob) * t)
	var radii := _taper(steps, r0, 0.1, r0 * 0.5)
	tube(bk, pts, radii, sides, Color(1, 1, 1), rng, 0.45)
	if lod == 0:
		_roots(bk, rng, r0, 3)
		for k in 7:   # moignons de branches mortes le long du tronc
			var t := rng.randf_range(0.25, 0.7)
			var i0 := mini(int(t * steps), steps - 1)
			var sp: Vector3 = (pts[i0] as Vector3).lerp(pts[i0 + 1], t * steps - i0)
			var a := rng.randf() * TAU
			var e := sp + Vector3(cos(a), rng.randf_range(0.1, 0.5), sin(a)) * rng.randf_range(0.35, 0.9)
			tube(bk, [sp, e], [0.035, 0.015], 4, Color(1, 1, 1), rng, 1.0)
		_ivy(iv, rng, pts, radii, 0.25, lod)
	var top: Vector3 = pts[steps]
	var cs := rng.randf_range(0.7, 0.82)
	var crown_c := Vector3(0, h * (cs + 1.0) * 0.5, 0) + lean * 0.9
	var nb := rng.randi_range(7, 10) if lod == 0 else (5 if lod == 1 else 3)
	var nt := 7 if lod == 0 else (3 if lod == 1 else 2)
	var tsz := 1.0 if lod == 0 else (1.5 if lod == 1 else 2.2)
	var a0 := rng.randf() * TAU
	for i in nb:
		var t := lerpf(cs, 0.97, (float(i) + rng.randf()) / nb)
		var fi := t * steps; var i0 := mini(int(fi), steps - 1)
		var s: Vector3 = (pts[i0] as Vector3).lerp(pts[i0 + 1], fi - i0)
		var a := a0 + i * 2.4 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0, sin(a))
		var len := rng.randf_range(3.2, 6.5) * (1.0 - (t - cs) * 0.8) * (1.0 + 0.5 * dir.dot(wind))
		var e := s + dir * len + Vector3(0, len * rng.randf_range(0.02, 0.3), 0)
		var mid := (s + e) * 0.5 + Vector3(0, len * 0.1, 0)
		if lod < 2: tube(bk, [s, mid, e], [0.11, 0.07, 0.035], 5, Color(1, 1, 1), rng, 1.0)
		for k in nt:
			var f := 0.3 + 0.7 * (float(k) + rng.randf()) / nt
			var q: Vector3 = (s.lerp(mid, minf(f * 2.0, 1.0)) if f < 0.5 else mid.lerp(e, (f - 0.5) * 2.0))
			q += Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.0, 0.3), rng.randf_range(-0.3, 0.3))
			var sz := rng.randf_range(2.8, 4.0) * tsz * (0.85 + 0.3 * f)
			var tint := _tint(rng, hue, rng.randf_range(0.85, 1.08))
			var wf := clampf(0.3 + 0.6 * (q - Vector3(0, q.y, 0)).length() / 4.0, 0.0, 1.0)
			var yaw := rng.randf() * TAU
			var u1 := Vector3(cos(yaw), 0, sin(yaw)); var u2 := Vector3(-sin(yaw), 0, cos(yaw))
			card(fo, q, u1, u2, sz, sz, false, crown_c, tint, wf)          # plateau presque horizontal
			if lod < 2: card(fo, q, u1, (Vector3.UP + u2 * 0.3).normalized(), sz * 0.9, sz * 0.7, false, crown_c, tint, wf)
	for k in (2 if lod < 2 else 1):
		var yaw := rng.randf() * TAU
		var u1 := Vector3(cos(yaw), 0, sin(yaw)); var u2 := Vector3(-sin(yaw), 0, cos(yaw))
		card(fo, top + Vector3(0, 0.25, 0), u1, u2, 2.4 * tsz, 2.4 * tsz, false, crown_c, _tint(rng, hue, 1.05), 0.6)

## Grosse masse de feuillus posée au sol, sans tronc : dôme à lobes (5 à 15 m), pour faire la masse d'une forêt/fourré à bas coût
static func _masse(fo: Buf, rng: RandomNumberGenerator, lod: int) -> void:
	var W := rng.randf_range(5.0, 14.0)
	var H := rng.randf_range(3.5, 8.0) * (0.6 + W / 25.0)
	var hue := rng.randf_range(-1.0, 1.0)
	var nl := rng.randi_range(2, 5)
	var lobes: Array = []
	for k in nl:
		var a := rng.randf() * TAU
		var d := W * rng.randf_range(0.0, 0.3)
		lobes.append([Vector3(cos(a) * d, 0, sin(a) * d), Vector3(W * rng.randf_range(0.3, 0.5), H * rng.randf_range(0.5, 0.9), W * rng.randf_range(0.3, 0.5))])
	var n := rng.randi_range(130, 170) if lod == 0 else (55 if lod == 1 else 22)
	var csz := 1.0 if lod == 0 else (1.4 if lod == 1 else 2.0)
	var cen := Vector3(0, H * 0.2, 0)
	for i in n:
		var lb: Array = lobes[i % nl]
		var c: Vector3 = lb[0]; var r: Vector3 = lb[1]
		var u := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.1, 1.0), rng.randf_range(-1, 1)).normalized()
		var p: Vector3 = c + u * r * (0.55 + 0.45 * sqrt(rng.randf()))
		p.y = maxf(p.y, 0.25)
		var hf := clampf(p.y / H, 0.0, 1.0)
		var outward := ((p - c) / r).normalized()
		var vv := (outward * 0.8 + Vector3.UP * 0.45 + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))).normalized()
		var bu := _basis_from(vv, rng)
		var sz := rng.randf_range(4.0, 6.0) * csz
		var shade := lerpf(0.4, 1.05, hf * 0.8 + (1.0 - (p - c).length() / maxf(r.x, 0.1)) * 0.0 + 0.2)
		card(fo, p, bu[0], bu[1], sz, sz, true, cen + c, _tint(rng, hue * 0.5 + (i % nl) * 0.4 - 0.4, shade), clampf(0.2 + 0.8 * hf, 0.0, 1.0))

## Oyat des dunes : touffe de lames couchées dans le sens du vent (le vent est commun à tout un bosquet via make_patch)
static func _oyat(fo: Buf, rng: RandomNumberGenerator, lod: int) -> void:
	var wd := _lean_override.normalized() if _lean_override != Vector3.ZERO else _wind_dir(rng)
	var n := rng.randi_range(12, 18) if lod == 0 else (6 if lod == 1 else 3)
	var csz := 1.0 if lod == 0 else (1.4 if lod == 1 else 2.0)
	var cen := Vector3(0, -0.3, 0)
	for i in n:
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.4)
		var b := rng.randf_range(0.5, 1.25)
		var dd := (wd + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))).normalized()
		var v := (Vector3.UP * cos(b) + dd * sin(b)).normalized()
		var u := v.cross(Vector3.UP).normalized()
		var sz := rng.randf_range(0.8, 1.35) * csz
		var tint := _tint(rng, rng.randf_range(-0.6, 0.6), rng.randf_range(0.8, 1.08))
		card(fo, p, u, v, sz * 0.9, sz, true, cen, tint, 1.0)
		if lod == 0:
			var u2 := (u * cos(1.2) + dd * sin(1.2)).normalized()
			card(fo, p, u2, v, sz * 0.8, sz * 0.9, true, cen, tint, 1.0)

## Ajonc en fleurs : dôme épineux dense, jaune
static func _ajonc(fo: Buf, rng: RandomNumberGenerator, lod: int) -> void:
	var R := rng.randf_range(0.7, 1.5)
	var H := rng.randf_range(0.6, 1.3) * sqrt(R)
	var hue := rng.randf_range(-0.5, 0.5)
	var n := rng.randi_range(100, 140) if lod == 0 else (40 if lod == 1 else 14)
	var csz := 1.0 if lod == 0 else (1.5 if lod == 1 else 2.3)
	var cen := Vector3(0, H * 0.3, 0)
	for i in n:
		var u := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.05, 1.0), rng.randf_range(-1, 1)).normalized()
		var p := Vector3(u.x * R, u.y * H, u.z * R) * (0.45 + 0.55 * sqrt(rng.randf()))
		var vv := (u * 0.8 + Vector3.UP * 0.5 + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))).normalized()
		var bu := _basis_from(vv, rng)
		var sz := rng.randf_range(0.6, 0.95) * csz
		var shade := lerpf(0.6, 1.1, clampf(p.y / H, 0.0, 1.0))
		card(fo, p * 0.85, bu[0], bu[1], sz, sz, true, cen, _tint(rng, hue, shade), clampf(0.3 + 0.7 * p.y / H, 0.0, 1.0))

## Ronce : cannes arquées au sol avec feuilles, fleurs et mûres
static func _ronce(bk: Buf, fo: Buf, rng: RandomNumberGenerator, lod: int) -> void:
	var nc := rng.randi_range(4, 7) if lod == 0 else (4 if lod == 1 else 3)
	var csz := 1.0 if lod == 0 else (1.5 if lod == 1 else 2.2)
	var cen := Vector3(0, 0.3, 0)
	for c in nc:
		var a := TAU * c / nc + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(a), 0, sin(a)); var side := Vector3(-sin(a), 0, cos(a))
		var L := rng.randf_range(1.4, 2.9); var Hc := rng.randf_range(0.5, 1.3)
		var wob := rng.randf_range(-0.5, 0.5)
		var pts: Array = []
		var seg := 6
		for i in seg + 1:
			var t := float(i) / seg
			pts.append(dir * L * t + Vector3(0, Hc * sin(t * PI * 0.95) + 0.05, 0) + side * wob * sin(t * 4.0))
		if lod < 2: tube(bk, pts, [0.03, 0.026, 0.022, 0.018, 0.015, 0.012, 0.01], 4, Color(1, 1, 1), rng, 1.0)
		var nl := 10 if lod == 0 else (4 if lod == 1 else 2)
		for k in nl:
			var t := rng.randf_range(0.15, 1.0)
			var fi := t * seg; var i0 := mini(int(fi), seg - 1)
			var q: Vector3 = (pts[i0] as Vector3).lerp(pts[i0 + 1], fi - i0)
			var vv := (Vector3(rng.randf_range(-1, 1), rng.randf_range(0.3, 1.2), rng.randf_range(-1, 1)) + dir * 0.3).normalized()
			var bu := _basis_from(vv, rng)
			var sz := rng.randf_range(0.7, 1.15) * csz
			card(fo, q, bu[0], bu[1], sz, sz, true, cen, _tint(rng, rng.randf_range(-0.5, 0.5), rng.randf_range(0.7, 1.05)), clampf(0.3 + 0.7 * t, 0.0, 1.0))

## Buisson ordinaire (feuillus type hêtre/charme, LeafSet024) : dôme feuillu
static func _buisson(bk: Buf, fo: Buf, rng: RandomNumberGenerator, lod: int) -> void:
	var R := rng.randf_range(0.9, 1.8)
	var H := rng.randf_range(0.9, 1.7)
	var hue := rng.randf_range(-1.0, 1.0)
	var n := rng.randi_range(110, 160) if lod == 0 else (45 if lod == 1 else 16)
	var csz := 1.0 if lod == 0 else (1.5 if lod == 1 else 2.3)
	var cen := Vector3(0, H * 0.4, 0)
	if lod == 0:
		for k in rng.randi_range(4, 7):
			var a := rng.randf() * TAU
			var e := Vector3(cos(a) * R * 0.5, H * rng.randf_range(0.5, 0.9), sin(a) * R * 0.5)
			tube(bk, [Vector3(0, 0, 0), e * 0.5 + Vector3(0, 0.2, 0), e], [0.035, 0.028, 0.015], 4, Color(1, 1, 1), rng, 1.0)
	for i in n:
		var u := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.0, 1.0), rng.randf_range(-1, 1)).normalized()
		var p := Vector3(u.x * R, u.y * H, u.z * R) * (0.4 + 0.6 * sqrt(rng.randf()))
		p.y = maxf(p.y, 0.15)
		var vv := (u * 0.7 + Vector3.UP * 0.4 + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))).normalized()
		var bu := _basis_from(vv, rng)
		var sz := rng.randf_range(0.8, 1.3) * csz
		var shade := lerpf(0.55, 1.05, clampf(p.y / H, 0.0, 1.0) * 0.7 + u.length() * 0.3)
		card(fo, p, bu[0], bu[1], sz, sz, true, cen, _tint(rng, hue, shade), clampf(0.3 + 0.7 * p.y / H, 0.0, 1.0))

static func _chene(bk: Buf, fo: Buf, rng: RandomNumberGenerator, lod: int, iv: Buf) -> void:
	var th := rng.randf_range(1.8, 3.6)
	var spread := rng.randf_range(0.8, 1.25)
	var hue := rng.randf_range(-1.0, 1.0)
	var wind := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var lean := wind * rng.randf_range(0.0, 1.2)
	var r0 := rng.randf_range(0.34, 0.6)
	var sides := 14 if lod == 0 else (7 if lod == 1 else 5)
	var steps := 4 if lod == 0 else 2
	var tp: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		tp.append(Vector3(0, th * t, 0) + lean * t * t + Vector3(sin(t * 3 + th), 0, cos(t * 3)) * 0.15 * t)
	tube(bk, tp, _taper(steps, r0, r0 * 0.62, r0 * 0.9), sides, Color(1, 1, 1), rng, 0.4)
	if lod < 2: _roots(bk, rng, r0, 5)
	_ivy(iv, rng, tp, _taper(steps, r0, r0 * 0.62, r0 * 0.9), 0.5, lod)
	var topt: Vector3 = tp[steps]
	var nl := rng.randi_range(3, 6) if lod < 2 else 3
	var a0 := rng.randf() * TAU
	var tips: Array = []
	for i in nl:
		var a := a0 + TAU * i / nl + rng.randf_range(-0.4, 0.4)
		var len := rng.randf_range(2.4, 4.6) * spread * (1.0 + 0.25 * Vector3(cos(a), 0, sin(a)).dot(wind))
		var dir := Vector3(cos(a), 0, sin(a))
		var e := topt + dir * len + Vector3(0, rng.randf_range(1.4, 3.0), 0)
		var m1 := topt + dir * len * 0.4 + Vector3(0, 0.9, 0)
		if lod < 2: tube(bk, [topt, m1, e], [r0 * 0.5, r0 * 0.36, r0 * 0.2], 6, Color(1, 1, 1), rng, 0.5)
		tips.append(e)
		if lod == 0 and rng.randf() < 0.8:
			var a2 := a + rng.randf_range(-0.9, 0.9)
			var e2 := m1 + Vector3(cos(a2), 0.5, sin(a2)) * rng.randf_range(1.5, 2.6)
			tube(bk, [m1, (m1 + e2) * 0.5 + Vector3(0, 0.2, 0), e2], [r0 * 0.28, r0 * 0.2, r0 * 0.1], 5, Color(1, 1, 1), rng, 0.6)
			tips.append(e2)
	var rx := rng.randf_range(3.3, 5.2) * spread; var ry := rng.randf_range(2.3, 3.6)
	var cc := topt + Vector3(0, ry * 0.75 + 0.6, 0) + lean * 0.5
	var ncards := rng.randi_range(440, 540) if lod == 0 else (120 if lod == 1 else 40)
	var csz := 1.0 if lod == 0 else (1.5 if lod == 1 else 2.4)
	# houppier en lobes : un amas par bout de branche, vides entre eux (silhouette découpée)
	var lobes: Array = tips.duplicate()
	var lobe_h: Array = []
	for k in rng.randi_range(1, 3): lobes.append(cc + Vector3(rng.randf_range(-1, 1) * rx * 0.3, ry * rng.randf_range(-0.4, 0.3), rng.randf_range(-1, 1) * rx * 0.3))
	for l in lobes.size(): lobe_h.append(rng.randf_range(-1.0, 1.0))
	for i in ncards:
		var c: Vector3 = lobes[i % lobes.size()]
		var lr := Vector3(2.2, 1.5, 2.2) * rng.randf_range(0.8, 1.2)
		var u := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1.0), rng.randf_range(-1, 1)).normalized()
		var p := c + Vector3(0, 0.3, 0) + u * lr * (0.3 + 0.7 * sqrt(rng.randf()))
		p.y = maxf(p.y, th + 0.3)
		var rel := (p - c) / lr
		var depth := clampf(rel.length(), 0.0, 1.2)
		var shade := lerpf(0.5, 1.05, clampf(depth * 0.6 + (rel.y * 0.5 + 0.5) * 0.4, 0.0, 1.0))
		var zh: float = lobe_h[i % lobes.size()]
		var tint := _tint(rng, hue * 0.5 + zh * 0.7, shade * (1.0 + 0.1 * zh))
		var outward := (p - cc).normalized()
		var vv := (Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1.0), rng.randf_range(-1, 1)) * 0.6 + outward * 0.8 + Vector3.UP * 0.25).normalized()
		var bu := _basis_from(vv, rng)
		var sz := rng.randf_range(1.3, 2.0) * csz
		card(fo, p, bu[0], bu[1], sz, sz, true, cc, tint, clampf(0.25 + 0.75 * depth, 0.0, 1.0))

static func _cypres(bk: Buf, fo: Buf, rng: RandomNumberGenerator, lod: int) -> void:
	var h := rng.randf_range(8.5, 16.0)
	var wmax := rng.randf_range(0.85, 1.7) * (0.8 + h / 40.0)
	var hue := rng.randf_range(-1.0, 1.0)
	var wind := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var lean := wind * rng.randf_range(0.0, 1.4)
	var ph := rng.randf() * 6.0
	var wavy := rng.randf_range(0.08, 0.35)
	var base_r := rng.randf_range(0.14, 0.22)
	var sides := 10 if lod == 0 else 5
	var tp: Array = []
	var steps := 5 if lod == 0 else 3
	for i in steps + 1:
		var t := float(i) / steps
		tp.append(Vector3(0, h * 0.95 * t, 0) + lean * t * t)
	tube(bk, tp, _taper(steps, base_r, 0.03, 0.12), sides, Color(1, 1, 1), rng, 0.6)
	var n := rng.randi_range(330, 430) if lod == 0 else (130 if lod == 1 else 46)
	var csz := 1.0 if lod == 0 else (1.5 if lod == 1 else 2.4)
	for i in n:
		var y := lerpf(0.9, h, pow(rng.randf(), 0.85))
		var fr := y / h
		var R := wmax * pow(1.0 - fr, 0.72) * (0.5 + 0.5 * minf(1.0, fr * 5.0))
		var r := R * (0.3 + 0.7 * sqrt(rng.randf()))
		if rng.randf() < 0.08: r *= 1.35
		var a := rng.randf() * TAU
		var c := Vector3(0, y, 0) + lean * fr * fr + Vector3(sin(fr * 4 + ph), 0, cos(fr * 3 + ph)) * wavy * fr
		var p := c + Vector3(cos(a), 0, sin(a)) * r
		var outward := Vector3(cos(a), 0, sin(a))
		var vv := (Vector3.UP * 1.0 + outward * rng.randf_range(0.25, 0.8)).normalized()
		var bu := _basis_from(vv, rng)
		var sz := rng.randf_range(1.2, 1.8) * csz * lerpf(1.0, 0.7, fr)
		var depth := clampf(r / maxf(R, 0.01), 0.0, 1.0)
		var shade := lerpf(0.55, 1.05, depth * 0.7 + fr * 0.3)
		card(fo, p, bu[0], bu[1], sz, sz, true, c, _tint(rng, hue, shade), clampf(0.1 + 0.9 * fr * depth, 0.0, 1.0))

static func tri_count(m: ArrayMesh) -> int:
	var t := 0
	for i in m.get_surface_count():
		t += (m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return t
