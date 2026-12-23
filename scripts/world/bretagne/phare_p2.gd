extends RefCounted
## Phare P2 : tour de pierre sur sa roche, d'après la photo phare_2 de remi (tour carrée en granit
## taillé, bossages, chaînes d'angle, mâchicoulis, lanterne noire) avec la maison du gardien accolée
## sous le vent. Tout en code. Repère : origine au pied de la tour, Y haut, face principale vers -Z.
## La mer est à SEA_Y : poser le noeud à Y = +10 dans la map (mer à 0).

const FOOTPRINT := Vector2(58.0, 38.0)   # x, z ; centre décalé de +4 m en x (débarcadère à l'est)
const FOUNDATION := 17.0                  # la roche descend 7 m sous la mer
const SEA_Y := -10.0
const FEU_Y := 25.0                       # hauteur du foyer au-dessus de l'origine

const TEX := "res://assets/textures/bretagne/phare_p2/"
const SH := "res://shaders/bretagne/"
const FEU := "res://scripts/world/bretagne/phare_p2_feu.gd"

# matières (voir phare_p2.gdshader)
const ROCK := 0
const CUT := 1
const ASH := 2
const RUB := 3
const SLATE := 4
const PAINT := 5
const IRON := 6
const PANE := 7
const SOLAR := 8
const LENS := 9

const C_CUT := Color(0.36, 0.325, 0.28)
const C_ASH := Color(0.37, 0.325, 0.27)
const C_PALE := Color(0.45, 0.42, 0.37)
const C_RUB := Color(0.43, 0.385, 0.325)
const C_WHITE := Color(0.74, 0.74, 0.70)
const C_BLUE := Color(0.07, 0.165, 0.25)
const C_IRON := Color(0.035, 0.037, 0.04)

const T_SPLIT := 5.4      # étage de soubassement
const T_TOP := 19.2       # départ des mâchicoulis
const DECK := 21.35       # terrasse haute

# ------------------------------------------------------------------ accumulateur
class Kit:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	var q := 0                       # niveau : 0 près, 1 moyen, 2 loin

	func tri(a: Vector3, b: Vector3, d: Vector3, hint: Vector3, col: Color, k: int, seed := 0.5,
			ua := Vector2.ZERO, ub := Vector2.ZERO, ud := Vector2.ZERO) -> void:
		var nn := (b - a).cross(d - a)
		if nn.length_squared() < 1e-12:
			return
		nn = nn.normalized()
		var u := Vector2(k, seed)
		if nn.dot(hint) > 0.0:      # face avant de Godot = sens horaire
			v.append_array([a, d, b])
			uv.append_array([ua, ud, ub])
		else:
			nn = -nn
			v.append_array([a, b, d])
			uv.append_array([ua, ub, ud])
		n.append_array([nn, nn, nn])
		c.append_array([col, col, col])
		uv2.append_array([u, u, u])

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, hint: Vector3, col: Color, k: int, seed := 0.5,
			ua := Vector2.ZERO, ub := Vector2.ZERO, ud := Vector2.ZERO, ue := Vector2.ZERO) -> void:
		tri(a, b, d, hint, col, k, seed, ua, ub, ud)
		tri(a, d, e, hint, col, k, seed, ua, ud, ue)

	## Pavé dans la base bs (centre au milieu du dessous). skip : faces omises, "b" dessous, "t" dessus.
	func box(o: Vector3, sz: Vector3, col: Color, k: int, bs := Basis.IDENTITY, seed := -1.0, skip := "b", ch := 0.0) -> void:
		if seed < 0.0:
			seed = rng.randf()
		var hx := sz.x * 0.5
		var hz := sz.z * 0.5
		var p := func(x: float, y: float, z: float) -> Vector3: return o + bs * Vector3(x, y, z)
		var y1 := sz.y
		if ch > 0.0 and q == 0:
			# dessus chanfreiné (couronnements, appuis)
			y1 = sz.y - ch
			var ix := hx - ch
			var iz := hz - ch
			quad(p.call(-ix, sz.y, -iz), p.call(ix, sz.y, -iz), p.call(ix, sz.y, iz), p.call(-ix, sz.y, iz), bs.y, col, k, seed)
			quad(p.call(-hx, y1, -hz), p.call(hx, y1, -hz), p.call(ix, sz.y, -iz), p.call(-ix, sz.y, -iz), bs.y - bs.z, col, k, seed)
			quad(p.call(-hx, y1, hz), p.call(hx, y1, hz), p.call(ix, sz.y, iz), p.call(-ix, sz.y, iz), bs.y + bs.z, col, k, seed)
			quad(p.call(-hx, y1, -hz), p.call(-hx, y1, hz), p.call(-ix, sz.y, iz), p.call(-ix, sz.y, -iz), bs.y - bs.x, col, k, seed)
			quad(p.call(hx, y1, -hz), p.call(hx, y1, hz), p.call(ix, sz.y, iz), p.call(ix, sz.y, -iz), bs.y + bs.x, col, k, seed)
		elif not "t" in skip:
			quad(p.call(-hx, y1, -hz), p.call(hx, y1, -hz), p.call(hx, y1, hz), p.call(-hx, y1, hz), bs.y, col, k, seed)
		if not "b" in skip:
			quad(p.call(-hx, 0, -hz), p.call(hx, 0, -hz), p.call(hx, 0, hz), p.call(-hx, 0, hz), -bs.y, Color(col, col.a * 0.6), k, seed)
		quad(p.call(-hx, 0, -hz), p.call(hx, 0, -hz), p.call(hx, y1, -hz), p.call(-hx, y1, -hz), -bs.z, col, k, seed)
		quad(p.call(-hx, 0, hz), p.call(hx, 0, hz), p.call(hx, y1, hz), p.call(-hx, y1, hz), bs.z, col, k, seed)
		quad(p.call(-hx, 0, -hz), p.call(-hx, 0, hz), p.call(-hx, y1, hz), p.call(-hx, y1, -hz), -bs.x, col, k, seed)
		quad(p.call(hx, 0, -hz), p.call(hx, 0, hz), p.call(hx, y1, hz), p.call(hx, y1, -hz), bs.x, col, k, seed)

	## Barre à section carrée ou ronde de a à b.
	func bar(a: Vector3, b: Vector3, r: float, col: Color, k := IRON, seg := 4) -> void:
		var d := (b - a).normalized()
		var s := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var t := d.cross(s)
		for i in seg:
			var a0 := TAU * (i + 0.5) / seg
			var a1 := TAU * (i + 1.5) / seg
			var e0 := s * cos(a0) + t * sin(a0)
			var e1 := s * cos(a1) + t * sin(a1)
			var i0 := v.size()
			quad(a + e0 * r, a + e1 * r, b + e1 * r, b + e0 * r, e0 + e1, col, k, 0.5)
			if seg > 4:
				_smooth(i0, func(p: Vector3) -> Vector3: return ((p - a) - d * (p - a).dot(d)).normalized())

	func _smooth(i0: int, f: Callable) -> void:
		for i in range(i0, v.size()):
			var m: Vector3 = f.call(v[i])
			if m.length_squared() > 0.5:
				n[i] = m

	## Surface de révolution autour de l'axe vertical en o. prof = [Vector2(rayon, y), ...] de bas en haut.
	func lathe(o: Vector3, prof: Array, seg: int, col: Color, k: int, seed := 0.5, smooth := true, uvm := false) -> void:
		for j in prof.size() - 1:
			var p0: Vector2 = prof[j]
			var p1: Vector2 = prof[j + 1]
			var sl := Vector2(p1.y - p0.y, p0.x - p1.x).normalized()   # normale du profil (r, y)
			for i in seg:
				var a0 := TAU * i / seg
				var a1 := TAU * (i + 1) / seg
				var e0 := Vector3(cos(a0), 0, sin(a0))
				var e1 := Vector3(cos(a1), 0, sin(a1))
				var hint := (e0 + e1).normalized() * sl.x + Vector3.UP * sl.y
				var i0 := v.size()
				var r := maxf(p0.x, p1.x)
				quad(o + e0 * p0.x + Vector3.UP * p0.y, o + e1 * p0.x + Vector3.UP * p0.y,
					o + e1 * p1.x + Vector3.UP * p1.y, o + e0 * p1.x + Vector3.UP * p1.y, hint, col, k, seed,
					Vector2(a0 * r, p0.y) if uvm else Vector2.ZERO, Vector2(a1 * r, p0.y) if uvm else Vector2.ZERO,
					Vector2(a1 * r, p1.y) if uvm else Vector2.ZERO, Vector2(a0 * r, p1.y) if uvm else Vector2.ZERO)
				if smooth:
					for t in range(i0, v.size()):
						var h := Vector3(v[t].x - o.x, 0, v[t].z - o.z)
						h = h.normalized() if h.length_squared() > 1e-8 else (e0 + e1).normalized()
						n[t] = (h * sl.x + Vector3.UP * sl.y).normalized()

	## Pierre en bossage sur un mur. m(u, y, saillie) -> point ; coins (u0,y0)-(u1,y1), saillie d, chanfrein ch.
	func boss(m: Callable, u0: float, u1: float, y0: float, y1: float, d: float, ch: float, col: Color, k := CUT, base := -0.03) -> void:
		var seed := rng.randf()
		var j := 0.012
		u0 += j
		u1 -= j
		y0 += j
		y1 -= j
		var a: Vector3 = m.call(u0, y0, base)
		var b: Vector3 = m.call(u1, y0, base)
		var e: Vector3 = m.call(u1, y1, base)
		var f: Vector3 = m.call(u0, y1, base)
		var dd := d * rng.randf_range(0.75, 1.2)
		var a2: Vector3 = m.call(u0 + ch, y0 + ch, dd * rng.randf_range(0.8, 1.1))
		var b2: Vector3 = m.call(u1 - ch, y0 + ch, dd * rng.randf_range(0.8, 1.1))
		var e2: Vector3 = m.call(u1 - ch, y1 - ch, dd * rng.randf_range(0.8, 1.1))
		var f2: Vector3 = m.call(u0 + ch, y1 - ch, dd * rng.randf_range(0.8, 1.1))
		var nn: Vector3 = (m.call(u0, y0, 1.0) as Vector3) - (m.call(u0, y0, 0.0) as Vector3)
		var uu := (b - a).normalized()
		quad(a2, b2, e2, f2, nn, col, k, seed)
		var dk := Color(col, 0.75)
		quad(a, b, b2, a2, nn - Vector3.UP, dk, k, seed)
		quad(f, e, e2, f2, nn + Vector3.UP, col, k, seed)
		quad(a, f, f2, a2, nn - uu, dk, k, seed)
		quad(b, e, e2, b2, nn + uu, dk, k, seed)

	## Mur percé : holes = [Rect2(u, y, l, h)], retour d'embrasure de profondeur dep.
	func wall(m: Callable, u0: Callable, u1: Callable, ys: Array, holes: Array, col: Color, k: int, seed := 0.5, dep := 0.3) -> void:
		var yy := {}
		for y in ys:
			yy[snappedf(y, 0.001)] = true
		for h in holes:
			yy[snappedf(h.position.y, 0.001)] = true
			yy[snappedf(h.end.y, 0.001)] = true
		var yl := yy.keys()
		yl.sort()
		for i in yl.size() - 1:
			var y0: float = yl[i]
			var y1: float = yl[i + 1]
			var ym := (y0 + y1) * 0.5
			var row: Array = []
			for h in holes:
				if ym > h.position.y and ym < h.end.y:
					row.append(h)
			row.sort_custom(func(a, b): return a.position.x < b.position.x)
			var l0: float = u0.call(y0)
			var l1: float = u0.call(y1)
			for h in row:
				_wq(m, l0, l1, h.position.x, h.position.x, y0, y1, col, k, seed)
				l0 = h.end.x
				l1 = h.end.x
			_wq(m, l0, l1, u1.call(y0), u1.call(y1), y0, y1, col, k, seed)
		var nn: Vector3 = ((m.call(0.0, ys[0], 1.0) as Vector3) - (m.call(0.0, ys[0], 0.0) as Vector3))
		for h in holes:
			var a: Vector2 = h.position
			var b: Vector2 = h.end
			var uu := ((m.call(b.x, a.y, 0.0) as Vector3) - (m.call(a.x, a.y, 0.0) as Vector3)).normalized()
			var dk := Color(C_PALE, 0.7)
			quad(m.call(a.x, a.y, 0.0), m.call(a.x, b.y, 0.0), m.call(a.x, b.y, -dep), m.call(a.x, a.y, -dep), uu, dk, CUT, 0.4)
			quad(m.call(b.x, a.y, 0.0), m.call(b.x, b.y, 0.0), m.call(b.x, b.y, -dep), m.call(b.x, a.y, -dep), -uu, dk, CUT, 0.4)
			quad(m.call(a.x, a.y, 0.0), m.call(b.x, a.y, 0.0), m.call(b.x, a.y, -dep), m.call(a.x, a.y, -dep), Vector3.UP, dk, CUT, 0.6)
			quad(m.call(a.x, b.y, 0.0), m.call(b.x, b.y, 0.0), m.call(b.x, b.y, -dep), m.call(a.x, b.y, -dep), Vector3.DOWN, Color(C_PALE, 0.5), CUT, 0.4)
			nn = nn

	func _wq(m: Callable, a0: float, a1: float, b0: float, b1: float, y0: float, y1: float, col: Color, k: int, seed: float) -> void:
		var p: Vector3 = m.call(a0, y0, 0.0)
		var nn: Vector3 = (m.call(a0, y0, 1.0) as Vector3) - p
		quad(p, m.call(b0, y0, 0.0), m.call(b1, y1, 0.0), m.call(a1, y1, 0.0), nn, col, k, seed,
			Vector2(a0, y0), Vector2(b0, y0), Vector2(b1, y1), Vector2(a1, y1))

	## Fenêtre à petits bois au fond d'une embrasure (u centre, y bas).
	func window(m: Callable, uc: float, y: float, w: float, h: float, dep: float, rows: int, col: Color, lit := 0.0) -> void:
		var f := 0.07
		var z := -dep
		var nn: Vector3 = (m.call(uc, y, 1.0) as Vector3) - (m.call(uc, y, 0.0) as Vector3)
		quad(m.call(uc - w * 0.5, y, z), m.call(uc + w * 0.5, y, z), m.call(uc + w * 0.5, y + h, z), m.call(uc - w * 0.5, y + h, z), nn, Color(1, 1, 1), PANE, lit)
		if q >= 2:
			return
		var bars: Array = [[-w * 0.5, 0.0, f, h], [w * 0.5 - f, 0.0, f, h], [-w * 0.5, 0.0, w, f], [-w * 0.5, h - f, w, f]]
		if q == 0:
			bars.append([-f * 0.4, 0.0, f * 0.8, h])
			for r in range(1, rows):
				bars.append([-w * 0.5, h * r / rows - 0.02, w, 0.04])
		for b in bars:
			slab(m, uc + b[0], uc + b[0] + b[2], y + b[1], y + b[1] + b[3], z, z + 0.06, col, PAINT)

	## Planche plaquée sur un mur (face + 4 chants).
	func slab(m: Callable, u0: float, u1: float, y0: float, y1: float, z0: float, z1: float, col: Color, k: int, seed := 0.3) -> void:
		var a: Vector3 = m.call(u0, y0, z1)
		var b: Vector3 = m.call(u1, y0, z1)
		var e: Vector3 = m.call(u1, y1, z1)
		var g: Vector3 = m.call(u0, y1, z1)
		var nn: Vector3 = (m.call(u0, y0, 1.0) as Vector3) - (m.call(u0, y0, 0.0) as Vector3)
		var uu := (b - a).normalized()
		quad(a, b, e, g, nn, col, k, seed)
		if q > 0:
			return
		quad(a, b, m.call(u1, y0, z0), m.call(u0, y0, z0), Vector3.DOWN, Color(col, 0.6), k, seed)
		quad(g, e, m.call(u1, y1, z0), m.call(u0, y1, z0), Vector3.UP, col, k, seed)
		quad(a, g, m.call(u0, y1, z0), m.call(u0, y0, z0), -uu, col, k, seed)
		quad(b, e, m.call(u1, y1, z0), m.call(u1, y0, z0), uu, col, k, seed)

	func mesh(mat: Material) -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, mat)
		return m

# ------------------------------------------------------------------ roche
static var _nz: FastNoiseLite
static var _ny: FastNoiseLite
static var _jb: Basis            # repère des diaclases
static var _pal: Dictionary      # cellule -> [centre, saillie, teinte]

static func _rock_init(seed: int) -> void:
	_nz = FastNoiseLite.new()
	_nz.seed = 41 + seed
	_nz.frequency = 1.0
	_nz.fractal_octaves = 3
	_ny = FastNoiseLite.new()
	_ny.seed = 97 + seed
	_ny.frequency = 1.0
	_ny.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ny.fractal_octaves = 2
	_jb = Basis.from_euler(Vector3(0.20, 0.5, -0.16))
	_pal = {}

static func _cell(c: Vector3i) -> Array:
	var e = _pal.get(c)
	if e == null:
		var h := hash(c)
		var a := float(h & 1023) / 1023.0
		var b := float((h >> 10) & 1023) / 1023.0
		var d := float((h >> 20) & 1023) / 1023.0
		var h2 := hash(c + Vector3i(911, 77, 5))
		e = [Vector3(c) + Vector3(0.14 + 0.72 * a, 0.2 + 0.6 * b, 0.14 + 0.72 * d),
			float(h2 & 1023) / 1023.0, float((h2 >> 10) & 1023) / 1023.0]
		_pal[c] = e
	return e

## Blocs de granit découpés par les diaclases (Voronoi anisotrope) : x saillie 0..1, y bord 0..1, z teinte.
static func _joints(p: Vector3, sc: Vector3) -> Vector3:
	var g := (_jb * p) / sc
	var ip := Vector3i(floori(g.x), floori(g.y), floori(g.z))
	var f1 := 99.0
	var f2 := 99.0
	var best: Array = []
	for z in range(-1, 2):
		for y in range(-1, 2):
			for x in range(-1, 2):
				var e := _cell(ip + Vector3i(x, y, z))
				var d := ((e[0] as Vector3) - g)
				var m := d.length_squared()
				if m < f1:
					f2 = f1
					f1 = m
					best = e
				elif m < f2:
					f2 = m
	return Vector3(best[1], clampf((sqrt(f2) - sqrt(f1)) / 0.11, 0.0, 1.0), best[2])

## Surface de la roche : a = angle, t = 0 au bord du plateau, 1 au pied (-17 m).
static func _rock_base(a: float, t: float) -> Vector3:
	var ca := cos(a)
	var sa := sin(a)
	var se := pow(pow(absf(ca), 2.6) + pow(absf(sa), 2.6), -1.0 / 2.6)
	var w := _nz.get_noise_2d(ca * 1.3 + 5.0, sa * 1.3)
	var w2 := _nz.get_noise_2d(ca * 3.1, sa * 3.1 + 9.0)
	var top := Vector2(11.4, 7.6) * se
	var bot := Vector2(25.5, 19.5) * se * (1.0 + 0.24 * w + 0.12 * w2)
	# flanc : à pic au nord et à l'est, épaule douce à l'ouest (houle), ressauts
	var steep := 0.86 + 0.30 * ca * (-1.0) * 0.6 + 0.25 * w2
	var s := t + 0.045 * sin(t * 17.0 + w * 7.0 + a * 2.0) * (1.0 - t)
	var f := pow(clampf(s, 0.0, 1.0), clampf(steep, 0.6, 1.25))
	var r := top.lerp(bot, f)
	return Vector3(4.2 + ca * r.x, -0.35 - 16.65 * t, sa * r.y)

static func _rock(k: Kit) -> void:
	var na: int = [210, 74, 26][k.q]
	var nt: int = [36, 13, 5][k.q]
	var cap: int = [5, 2, 1][k.q]
	var rows: Array = []
	for j in range(-cap, nt + 1):
		var pr := PackedVector3Array()
		var cr := PackedColorArray()
		var sr := PackedFloat32Array()
		for i in na:
			var a := TAU * i / na
			var p: Vector3
			var t := maxf(0.0, float(j) / nt)
			p = _rock_base(a, t)
			if j < 0:      # dessus du plateau, vers le centre
				var f := float(-j) / cap
				p = Vector3(lerpf(p.x, 4.2, f), p.y, lerpf(p.z, 0.0, f))
			var out := Vector3(cos(a), 0.45, sin(a) * 1.1).normalized()
			if j < 0:
				out = Vector3.UP
			var big := _joints(p, Vector3(5.2, 3.1, 4.4))
			var disp := (big.x - 0.42) * 3.0 + _nz.get_noise_3dv(p * 0.13) * 2.4
			var ao := 1.0
			var tint := big.z
			if k.q < 2:
				var sm := _joints(p + Vector3(50, 20, 9), Vector3(2.1, 1.15, 1.7))
				disp += (sm.x - 0.5) * 0.95 + _ny.get_noise_3dv(p * 0.55) * 0.30
				disp -= (1.0 - big.y) * 0.55 + (1.0 - sm.y) * 0.16
				ao = lerpf(0.45, 1.0, big.y) * lerpf(0.72, 1.0, sm.y)
				tint = big.z * 0.55 + sm.z * 0.45
			if j < 0:
				disp = clampf(disp * 0.3, -0.5, 0.25)
			elif j < cap:
				disp *= lerpf(0.45, 1.0, float(j) / cap)
			pr.append(p + out * disp)
			cr.append(Color(1, 1, 1, ao))
			sr.append(tint)
		rows.append([pr, cr, sr])
	# normales : moitié facette, moitié lissée (arêtes de granit cassé sans aspect low poly)
	var nm: Array = []
	for j in rows.size():
		var z := PackedVector3Array()
		z.resize(na)
		nm.append(z)
	var tris: Array = []
	for j in rows.size() - 1:
		for i in na:
			var i2 := (i + 1) % na
			for tr in [[j, i, j, i2, j + 1, i2], [j, i, j + 1, i2, j + 1, i]]:
				var a: Vector3 = rows[tr[0]][0][tr[1]]
				var b: Vector3 = rows[tr[2]][0][tr[3]]
				var d: Vector3 = rows[tr[4]][0][tr[5]]
				var nn := (b - a).cross(d - a)
				nm[tr[0]][tr[1]] += nn
				nm[tr[2]][tr[3]] += nn
				nm[tr[4]][tr[5]] += nn
				tris.append([tr, nn.normalized()])
	for e in tris:
		var tr: Array = e[0]
		var fn: Vector3 = e[1]
		if fn == Vector3.ZERO:
			continue
		for x in [0, 4, 2]:
			k.v.append(rows[tr[x]][0][tr[x + 1]])
			k.n.append(((nm[tr[x]][tr[x + 1]] as Vector3).normalized() * 0.8 + fn).normalized())
			k.c.append(rows[tr[x]][1][tr[x + 1]])
			k.uv.append(Vector2.ZERO)
			k.uv2.append(Vector2(ROCK, rows[tr[x]][2][tr[x + 1]]))

## Bloc de granit : polyèdre de diaclases aux arêtes usées.
static func _boulder(k: Kit, o: Vector3, r: Vector3, bs: Basis, ico: Array) -> void:
	var cuts: Array = []
	for ax in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		for s in [-1.0, 1.0]:
			var jn: Vector3 = (ax * s + Vector3(k.rng.randf_range(-0.28, 0.28), k.rng.randf_range(-0.2, 0.2), k.rng.randf_range(-0.28, 0.28))).normalized()
			cuts.append([jn, k.rng.randf_range(0.72, 0.95)])
	for i in 4:
		var jn := Vector3(k.rng.randf_range(-1, 1), k.rng.randf_range(-0.4, 1), k.rng.randf_range(-1, 1)).normalized()
		cuts.append([jn, k.rng.randf_range(0.86, 1.05)])
	var sd := k.rng.randf()
	var pv: Array = []
	for d in ico[0]:
		var rad := 9.0
		var acc := 0.0
		for c in cuts:
			var dt: float = (d as Vector3).dot(c[0])
			if dt > 0.05:
				acc += pow(dt / float(c[1]), 26.0)
		rad = pow(acc, -1.0 / 26.0)
		var p: Vector3 = (d as Vector3) * rad
		p *= 1.0 + _nz.get_noise_3dv(p * 1.4 + o) * 0.13
		pv.append(o + bs * (p * r))
	var nm: Array = []
	nm.resize(pv.size())
	nm.fill(Vector3.ZERO)
	for f in ico[1]:
		var nn: Vector3 = (pv[f[1]] - pv[f[0]]).cross(pv[f[2]] - pv[f[0]])
		for x in f:
			nm[x] += nn
	for f in ico[1]:
		var fn: Vector3 = (pv[f[1]] - pv[f[0]]).cross(pv[f[2]] - pv[f[0]]).normalized()
		if (pv[f[0]] as Vector3).y < o.y - r.y * 0.75 and (pv[f[1]] as Vector3).y < o.y - r.y * 0.75:
			continue
		for x in [f[0], f[2], f[1]]:
			k.v.append(pv[x])
			k.n.append((nm[x].normalized() * 0.8 + fn).normalized())
			k.c.append(Color(1, 1, 1, clampf(0.55 + 0.6 * (pv[x].y - o.y + r.y * 0.4) / r.y, 0.45, 1.0)))
			k.uv.append(Vector2.ZERO)
			k.uv2.append(Vector2(ROCK, sd))

static func _ico(sub: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array = []
	for p in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		v.append(p.normalized())
	var f: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for _s in sub:
		var mid := {}
		var nf: Array = []
		for tr in f:
			var m3: Array = []
			for e in 3:
				var a: int = tr[e]
				var b: int = tr[(e + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not mid.has(key):
					v.append((v[a] + v[b]).normalized())
					mid[key] = v.size() - 1
				m3.append(mid[key])
			nf.append([tr[0], m3[0], m3[2]])
			nf.append([tr[1], m3[1], m3[0]])
			nf.append([tr[2], m3[2], m3[1]])
			nf.append([m3[0], m3[1], m3[2]])
		f = nf
	return [v, f]

static func _boulders(k: Kit) -> void:
	var ico := _ico([2, 1, 0][k.q])
	var ico_s := _ico([1, 0, 0][k.q])
	var n := 46
	for i in n:
		var a := TAU * (i * 0.618034) + k.rng.randf_range(-0.15, 0.15)
		var hi := i % 5 < 3        # la plupart en haut, autour du pied de la tour
		var t := k.rng.randf_range(0.02, 0.22) if hi else k.rng.randf_range(0.3, 0.66)
		var p := _rock_base(a, t)
		var r := k.rng.randf_range(0.8, 1.7) if hi else k.rng.randf_range(1.0, 2.6)
		var rr := Vector3(r * k.rng.randf_range(1.0, 1.55), r * k.rng.randf_range(0.6, 0.85), r * k.rng.randf_range(0.8, 1.15))
		var bs := Basis.from_euler(Vector3(k.rng.randf_range(-0.3, 0.3), -a + k.rng.randf_range(-0.5, 0.5), k.rng.randf_range(-0.45, 0.1)))
		# rien sur la terrasse, l'escalier de mer ni le quai
		if p.x > 13.0 and absf(p.z - 3.6) < 4.2:
			continue
		if p.y > -2.2 and p.x > -3.5 and p.x < 16.0 and p.z > -9.5 and p.z < 6.8:
			p += Vector3(cos(a), 0, sin(a)) * 1.7
			p.y -= 0.9
		if r < [0.0, 1.2, 1.5][k.q]:
			continue
		_boulder(k, p + Vector3(cos(a), 0.2, sin(a)) * 0.2, rr, bs, ico if r > 1.05 else ico_s)
	# assise de la tour côté ouest et sud : blocs clairs qui montent contre le pied
	for e in [[-5.2, -0.7, -2.6, 1.7], [-5.6, -0.9, 1.0, 1.9], [-4.6, -0.8, 4.4, 1.6], [-1.6, -1.1, 6.6, 1.5], [-4.4, -0.9, -5.4, 1.7], [-2.9, -1.0, -8.2, 1.4], [2.4, -1.3, 7.2, 1.5]]:
		if k.q == 2:
			break
		_boulder(k, Vector3(e[0], e[1], e[2]), Vector3(e[3] * 1.2, e[3] * 0.65, e[3]), Basis(Vector3.UP, k.rng.randf() * TAU), ico)

# ------------------------------------------------------------------ tour
static func _hw(y: float) -> float:       # demi-largeur
	if y < T_SPLIT:
		return lerpf(4.10, 3.52, clampf(y / T_SPLIT, -0.6, 1.0))
	return lerpf(3.36, 2.84, (y - T_SPLIT) / (T_TOP - T_SPLIT))

## Repère d'une face de la tour : 0 nord (-Z), 1 est, 2 sud, 3 ouest. u vers la droite vu de dehors.
static func _face(i: int) -> Callable:
	var bs := Basis(Vector3.UP, -PI * 0.5 * i)
	return func(u: float, y: float, o: float) -> Vector3: return bs * Vector3(-u, y, -(_hw(y) + o))

static func _tower(k: Kit) -> void:
	for f in 4:
		var m := _face(f)
		var lo := func(y: float) -> float: return -_hw(y)
		var hi := func(y: float) -> float: return _hw(y)
		# --- soubassement à bossages
		var door: Array = [Rect2(-0.62, 1.6, 1.24, 2.55)] if f == 0 else []
		if k.q == 0:
			k.wall(m, lo, hi, [-1.8, 0.0, T_SPLIT], door, Color(C_CUT * 0.55, 0.6), CUT, 0.4, 0.45)
			var nr := 17
			for r in nr:
				var y0 := -1.6 + r * 0.41
				var y1 := y0 + 0.41
				var w := _hw((y0 + y1) * 0.5)
				var u := -w + (0.62 if (r + f) % 2 == 0 else 1.0)
				var cuts: Array = [-w - 0.05, u]
				while u < w - 1.5:
					u += k.rng.randf_range(0.72, 1.15)
					cuts.append(u)
				cuts.append(w - (1.0 if (r + f) % 2 == 0 else 0.62) if cuts[-1] < w - 1.1 else w + 0.05)
				if cuts[-1] < w:
					cuts.append(w + 0.05)
				for c in cuts.size() - 1:
					var a0: float = cuts[c]
					var a1: float = cuts[c + 1]
					if a1 - a0 < 0.12:
						continue
					if f == 0 and y1 > 1.5 and y0 < 4.6:
						if a0 > -0.98 and a1 < 0.98:
							continue
						if a0 < 0.98 and a1 > 0.98:
							a0 = 0.98
						elif a0 < -0.98 and a1 > -0.98:
							if a1 > 0.98:
								k.boss(m, 0.98, a1, y0, y1, 0.10, 0.05, C_CUT)
							a1 = -0.98
					if f == 1 and a0 > -3.4 and a1 < 2.0 and y1 < 3.2:
						continue            # caché par la maison
					k.boss(m, a0, a1, y0, y1, 0.10, 0.055, C_CUT)
		else:
			k.wall(m, lo, hi, [-1.8, 0.0, T_SPLIT], door if k.q == 1 else [], C_CUT, ASH, 0.0, 0.45)
			if f == 0:
				k.slab(m, -0.62, 0.62, 1.6, 4.15, 0.0, -0.3 if k.q == 1 else 0.02, C_WHITE, PAINT)
		# --- fût appareillé
		var wy: Array = [7.3, 10.4, 13.5, 16.9] if f % 2 == 0 else ([10.6, 14.6] if f == 1 else [8.6, 12.6, 16.6])
		var holes: Array = []
		for y in wy:
			holes.append(Rect2(-0.36, y, 0.72, 1.35))
		var pat: float = [1.0, 0.30, 0.72, 0.16][f]
		k.wall(m, lo, hi, [T_SPLIT, T_TOP, 20.7], holes if k.q < 2 else [], C_ASH, ASH, pat, 0.30)
		for y in wy:
			if k.q == 2:
				k.slab(m, -0.36, 0.36, y, y + 1.35, 0.0, 0.02, Color.WHITE, PANE, 0.7 if y < 11.0 else 0.2)
				continue
			k.window(m, 0.0, y, 0.72, 1.35, 0.22, 3, C_WHITE, 0.7 if y < 11.0 else 0.2)
			if k.q == 0:
				# encadrement : jambages en besace, linteau, appui saillant
				for s in [-1.0, 1.0]:
					for j in 3:
						var wd := 0.26 if j % 2 == 0 else 0.40
						var u0: float = 0.37 if s > 0 else -0.37 - wd
						k.boss(m, u0, u0 + wd, y + j * 0.45, y + (j + 1) * 0.45, 0.035, 0.02, C_CUT)
				k.boss(m, -0.72, 0.72, y + 1.35, y + 1.72, 0.045, 0.025, C_CUT)
				k.boss(m, -0.56, 0.56, y - 0.18, y, 0.10, 0.03, C_PALE)
			else:
				k.slab(m, -0.6, 0.6, y - 0.16, y, 0.0, 0.08, C_PALE, CUT)
		# --- chaînes d'angle
		if k.q == 0:
			var nq := 33
			for r in nq:
				var y0 := T_SPLIT + 0.12 + r * 0.415
				var y1 := y0 + 0.415
				var w := _hw((y0 + y1) * 0.5)
				var l := 0.78 if (r + f) % 2 == 0 else 0.46
				var l2 := 0.46 if (r + f) % 2 == 0 else 0.78
				k.boss(m, -w - 0.07, -w + l, y0, y1, 0.08, 0.04, C_CUT)
				k.boss(m, w - l2, w + 0.07, y0, y1, 0.08, 0.04, C_CUT)
		elif k.q == 1:
			for s in [-1.0, 1.0]:
				for r in 11:
					var y0 := T_SPLIT + 0.12 + r * 1.245
					var w := _hw(y0 + 0.6)
					var u0: float = -w - 0.07 if s < 0 else w - 0.6
					k.slab(m, u0, u0 + 0.67, y0, y0 + 1.2, 0.0, 0.08, C_CUT, CUT, k.rng.randf())
		# --- scellements blanchis sous la dernière fenêtre
		if f == 0 and k.q == 0:
			for i in 6:
				k.boss(m, -2.3 + i * 0.86, -2.14 + i * 0.86, 16.42, 16.62, 0.12, 0.04, C_WHITE)
		# --- mâchicoulis
		var prof: Array = [Vector2(0.0, 18.95), Vector2(0.10, 19.0), Vector2(0.17, 19.18), Vector2(0.18, 19.38), Vector2(0.30, 19.46), Vector2(0.38, 19.62),
			Vector2(0.39, 19.88), Vector2(0.52, 19.96), Vector2(0.60, 20.14), Vector2(0.61, 20.62)]
		if k.q == 1:
			prof = [Vector2(0.0, 18.95), Vector2(0.18, 19.3), Vector2(0.39, 19.8), Vector2(0.61, 20.1), Vector2(0.61, 20.62)]
		if k.q < 2:
			for i in 5:
				var uc := (i - 2) * 0.98
				_corbel(k, m, uc - 0.21, uc + 0.21, prof)
			var w := _hw(19.8)
			_corbel(k, m, -w - 0.02, -w + 0.42, prof)
			_corbel(k, m, w - 0.42, w + 0.02, prof)
	# console d'angle en biais
	if k.q == 0:
		for f in 4:
			var bs := Basis(Vector3.UP, PI * 0.25 + PI * 0.5 * f)
			var m2 := func(u: float, y: float, o: float) -> Vector3: return bs * Vector3(-u, y, -(_hw(y) * 1.4142 - 0.08 + o * 1.32))
			_corbel(k, m2, -0.24, 0.24, [Vector2(0.0, 18.95), Vector2(0.17, 19.18), Vector2(0.18, 19.38), Vector2(0.38, 19.62), Vector2(0.39, 19.88), Vector2(0.60, 20.14), Vector2(0.61, 20.62)])
	# bandeau du premier étage, corniche, terrasse
	_ring(k, 5.28, 5.52, 3.68, 0.05, C_CUT)
	_ring(k, 20.60, 20.92, 3.46, 0.04, C_CUT)
	_ring(k, 20.92, 21.10, 3.62, 0.05, C_PALE)
	_ring(k, 21.10, DECK, 3.54, 0.08, C_CUT)
	if k.q == 0:
		k.quad(Vector3(-3.46, 20.6, -3.46), Vector3(3.46, 20.6, -3.46), Vector3(3.46, 20.6, 3.46), Vector3(-3.46, 20.6, 3.46), Vector3.DOWN, Color(C_CUT, 0.35), CUT, 0.3)
		# porte, linteau cintré, piédroits
		var m := _face(0)
		for s in [-1.0, 1.0]:
			for j in 5:
				var u0: float = 0.63 if s > 0 else -0.98
				k.boss(m, u0, u0 + 0.35, 1.6 + j * 0.51, 1.6 + (j + 1) * 0.51, 0.13, 0.03, C_CUT)
		for i in 5:
			var u0 := -0.98 + i * 0.392
			k.boss(m, u0, u0 + 0.392, 4.13, 4.62 + (0.12 if i == 2 else 0.0), 0.15 if i == 2 else 0.12, 0.03, C_CUT)
		k.slab(m, -0.62, 0.62, 1.6, 4.15, -0.42, -0.30, C_WHITE, PAINT, 0.2)
		for y in [1.85, 2.85, 3.6]:
			k.slab(m, -0.5, 0.5, y, y + (0.85 if y < 2.0 else (0.6 if y < 3.0 else 0.4)), -0.31, -0.27, C_WHITE * 0.93, PAINT, 0.5)
		k.box(m.call(0.42, 2.7, -0.24), Vector3(0.05, 0.22, 0.05), C_IRON, IRON)

static func _corbel(k: Kit, m: Callable, u0: float, u1: float, prof: Array) -> void:
	var sd := k.rng.randf()
	var col := C_CUT
	var nn: Vector3 = (m.call(u0, 19.8, 1.0) as Vector3) - (m.call(u0, 19.8, 0.0) as Vector3)
	var uu: Vector3 = ((m.call(u1, 19.8, 0.0) as Vector3) - (m.call(u0, 19.8, 0.0) as Vector3)).normalized()
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		var c := Color(col, lerpf(0.55, 0.95, clampf((b.y - a.y) / 0.25, 0.0, 1.0)))
		k.quad(m.call(u0, a.y, a.x), m.call(u1, a.y, a.x), m.call(u1, b.y, b.x), m.call(u0, b.y, b.x), nn - Vector3.UP * 0.6, c, CUT, sd)
		k.quad(m.call(u0, a.y, -0.02), m.call(u0, a.y, a.x), m.call(u0, b.y, b.x), m.call(u0, b.y, -0.02), -uu, Color(col, 0.6), CUT, sd)
		k.quad(m.call(u1, a.y, -0.02), m.call(u1, a.y, a.x), m.call(u1, b.y, b.x), m.call(u1, b.y, -0.02), uu, Color(col, 0.6), CUT, sd)

## Assise carrée en saillie (bandeau, corniche), pierres longues de teinte variable.
static func _ring(k: Kit, y0: float, y1: float, h: float, ch: float, col: Color) -> void:
	for f in 4:
		var bs := Basis(Vector3.UP, -PI * 0.5 * f)
		var n := 6 if k.q == 0 else 1
		for i in n:
			var a := -h + 2.0 * h * i / n
			var b := -h + 2.0 * h * (i + 1) / n
			var sd := k.rng.randf()
			var ia := a + (ch if i == 0 else 0.0)
			var ib := b - (ch if i == n - 1 else 0.0)
			k.quad(bs * Vector3(a, y0, -h), bs * Vector3(b, y0, -h), bs * Vector3(b, y1 - ch, -h), bs * Vector3(a, y1 - ch, -h), -bs.z, col, CUT, sd)
			k.quad(bs * Vector3(a, y1 - ch, -h), bs * Vector3(b, y1 - ch, -h), bs * Vector3(ib, y1, -h + ch), bs * Vector3(ia, y1, -h + ch), Vector3.UP - bs.z, col, CUT, sd)
			k.quad(bs * Vector3(a, y0, -h), bs * Vector3(b, y0, -h), bs * Vector3(b * 0.75, y0, -h * 0.75), bs * Vector3(a * 0.75, y0, -h * 0.75), Vector3.DOWN, Color(col, 0.4), CUT, sd)
	var r := h - ch
	k.quad(Vector3(-r, y1, -r), Vector3(r, y1, -r), Vector3(r, y1, r), Vector3(-r, y1, r), Vector3.UP, col, CUT, 0.4)

static func _rail(k: Kit, pts: Array, h: float, step: float, closed := false) -> void:
	if k.q > 0:
		return
	var n := pts.size() if closed else pts.size() - 1
	for i in n:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % pts.size()]
		var up := Vector3.UP
		k.bar(a + up * h, b + up * h, 0.026, C_IRON)
		if k.q == 0:
			k.bar(a + up * h * 0.52, b + up * h * 0.52, 0.018, C_IRON)
			var c := maxi(1, roundi(a.distance_to(b) / step))
			for j in c + (0 if closed else 1):
				var p := a.lerp(b, float(j) / c)
				k.bar(p - up * 0.05, p + up * h, 0.024, C_IRON)

static func _lantern(k: Kit) -> void:
	var seg: int = [24, 14, 8][k.q]
	var d := DECK
	# parapet : murets, dés d'angle, couronnement
	for f in 4:
		var bs := Basis(Vector3.UP, -PI * 0.5 * f)
		k.box(bs * Vector3(0, d, -3.22), Vector3(5.2, 0.92, 0.34), C_ASH, CUT, bs, 0.55)
		k.box(bs * Vector3(0, d + 0.92, -3.22), Vector3(5.2, 0.14, 0.46), C_PALE, CUT, bs, 0.6, "", 0.03)
		var cn := bs * Vector3(-2.98, d, -2.98)
		k.box(cn, Vector3(0.98, 1.32, 0.98), C_CUT, CUT, bs, 0.35 + 0.1 * f, "b")
		k.box(cn + Vector3.UP * 1.32, Vector3(1.10, 0.18, 1.10), C_PALE, CUT, bs, 0.5, "", 0.07)
	# tourelle de la lanterne
	k.lathe(Vector3.ZERO, [Vector2(1.98, d), Vector2(1.98, d + 0.25), Vector2(1.86, d + 0.32), Vector2(1.86, 23.05)], seg, C_ASH, ASH, 0.12, true, true)
	k.lathe(Vector3.ZERO, [Vector2(1.86, 23.02), Vector2(2.12, 23.12), Vector2(2.12, 23.30), Vector2(2.06, 23.36), Vector2(1.2, 23.36)], seg, C_PALE, CUT, 0.6, false)
	# lanterne : allège, montants, corniche, coupole côtelée, boule, girouette
	var rl := 1.42
	k.lathe(Vector3.ZERO, [Vector2(rl + 0.05, 23.36), Vector2(rl + 0.05, 23.95), Vector2(rl + 0.10, 23.98), Vector2(rl + 0.10, 24.04), Vector2(rl - 0.1, 24.04)], 12 if k.q < 2 else 8, C_IRON * 1.6, IRON, 0.5, false)
	var np := 12
	if k.q < 2:
		for i in np:
			var a := TAU * i / np
			var e := Vector3(cos(a), 0, sin(a)) * rl
			k.bar(e + Vector3.UP * 24.0, e + Vector3.UP * 26.05, 0.035, C_IRON)
			if k.q == 0:
				var e2 := Vector3(cos(a + TAU / np), 0, sin(a + TAU / np)) * rl
				for y in [24.68, 25.36]:
					k.bar(e + Vector3.UP * y, e2 + Vector3.UP * y, 0.018, C_IRON)
	k.lathe(Vector3.ZERO, [Vector2(rl - 0.05, 26.0), Vector2(rl + 0.22, 26.04), Vector2(rl + 0.24, 26.16), Vector2(rl + 0.12, 26.22)], seg, C_IRON, IRON, 0.5, false)
	var dome: Array = []
	var nd: int = [8, 5, 3][k.q]
	for i in nd + 1:
		var t := float(i) / nd
		dome.append(Vector2(maxf(0.17, (rl + 0.12) * cos(t * PI * 0.5 * 0.96)), 26.22 + 1.42 * sin(t * PI * 0.5)))
	k.lathe(Vector3.ZERO, dome, seg, C_IRON, IRON)
	if k.q == 0:
		for i in 12:
			var a := TAU * (i + 0.5) / 12
			for j in nd:
				var p0: Vector2 = dome[j]
				var p1: Vector2 = dome[j + 1]
				k.bar(Vector3(cos(a) * p0.x, p0.y, sin(a) * p0.x), Vector3(cos(a) * p1.x, p1.y, sin(a) * p1.x), 0.03, C_IRON)
	var ball: Array = [Vector2(0.17, 27.6), Vector2(0.13, 27.78), Vector2(0.20, 27.82), Vector2(0.14, 27.88)]
	for i in 7:
		var t := PI * (0.12 + 0.88 * i / 6.0)
		ball.append(Vector2(0.33 * sin(t), 28.18 - 0.33 * cos(t)))
	k.lathe(Vector3.ZERO, ball, [14, 8, 5][k.q], C_IRON, IRON)
	k.bar(Vector3(0, 28.4, 0), Vector3(0, 30.3, 0), 0.03, C_IRON)
	if k.q == 0:
		for i in 4:
			var e := Vector3(cos(PI * 0.5 * i), 0, sin(PI * 0.5 * i)) * 0.55
			k.bar(Vector3(0, 29.35, 0), Vector3(0, 29.35, 0) + e, 0.016, C_IRON)
			k.box(Vector3(0, 29.28, 0) + e * 1.12, Vector3(0.12, 0.15, 0.12) if i % 2 == 0 else Vector3(0.12, 0.15, 0.03), C_IRON, IRON, Basis.IDENTITY, 0.5, "")
		k.bar(Vector3(-0.5, 29.8, 0.25), Vector3(0.55, 29.8, -0.28), 0.018, C_IRON)
		k.box(Vector3(0.45, 29.68, -0.23), Vector3(0.34, 0.24, 0.02), C_IRON, IRON, Basis(Vector3.UP, 0.47), 0.5, "")
	# optique de Fresnel : anneaux de verre
	var op: Array = [Vector2(0.30, 23.6), Vector2(0.34, 24.15)]
	var no: int = 11 if k.q == 0 else 3
	for i in no:
		var t := (float(i) + 0.5) / no
		var y := 24.18 + 1.55 * t
		var r := 0.40 + 0.22 * sin(t * PI)
		var hs := 1.55 / no
		op.append(Vector2(r - 0.05, y - hs * 0.5))
		op.append(Vector2(r + 0.04, y))
		op.append(Vector2(r - 0.05, y + hs * 0.45))
	op.append(Vector2(0.1, 25.85))
	if k.q < 2:
		k.lathe(Vector3.ZERO, op, 16 if k.q == 0 else 8, Color.WHITE, LENS, 0.5, false)
	else:
		k.lathe(Vector3.ZERO, [Vector2(rl, 24.0), Vector2(rl, 26.05)], 8, Color.WHITE, PANE, 0.2)
	if k.q == 2:
		return
	# galerie de la lanterne
	var pts: Array = []
	for i in 16:
		pts.append(Vector3(cos(TAU * i / 16), 0, sin(TAU * i / 16)) * 2.03 + Vector3.UP * 23.36)
	_rail(k, pts, 0.95, 1.6, true)
	# panneaux solaires sur le parapet nord
	for s in [-1.0, 1.0]:
		var bs := Basis(Vector3.RIGHT, 0.16)
		var o := Vector3(s * 0.98, d + 0.20, -3.50)
		k.box(o, Vector3(1.84, 0.95, 0.05), C_WHITE, PAINT, bs, 0.1, "")
		var h := func(x: float, y: float) -> Vector3: return o + bs * Vector3(x, y, -0.032)
		k.quad(h.call(-0.87, 0.05), h.call(0.87, 0.05), h.call(0.87, 0.90), h.call(-0.87, 0.90), -bs.z, Color.WHITE, SOLAR, 0.5,
			Vector2(0, 0), Vector2(1.33, 0), Vector2(1.33, 0.67), Vector2(0, 0.67))
	if k.q == 1:
		return
	# édicule technique, mât d'éolienne, potence, antenne, échelle
	k.box(Vector3(2.0, d, 1.9), Vector3(1.35, 1.75, 1.35), C_PALE, CUT, Basis.IDENTITY, 0.5)
	k.box(Vector3(2.0, d + 1.75, 1.9), Vector3(1.5, 0.12, 1.5), C_PALE, CUT, Basis.IDENTITY, 0.3, "", 0.03)
	k.box(Vector3(2.0, d + 0.05, 1.215), Vector3(0.75, 1.5, 0.05), C_WHITE, PAINT)
	k.bar(Vector3(2.6, d, -2.5), Vector3(2.6, d + 4.0, -2.5), 0.045, C_WHITE * 0.8, PAINT, 6)
	var hub := Vector3(2.45, d + 4.05, -2.6)
	k.bar(hub, hub + Vector3(0.65, 0.05, 0.4), 0.05, C_WHITE, PAINT, 6)
	k.box(hub + Vector3(0.72, -0.1, 0.44), Vector3(0.36, 0.34, 0.02), C_WHITE, PAINT, Basis(Vector3.UP, -0.55), 0.2, "")
	for i in 3:
		var a := 0.5 + TAU * i / 3
		var e := Vector3(-0.52 * cos(a), sin(a), 0.85 * cos(a)) * 0.68
		k.bar(hub, hub + e, 0.03, C_WHITE, PAINT, 3)
	k.bar(Vector3(-3.0, d + 1.3, -2.9), Vector3(-3.0, d + 3.0, -2.9), 0.05, C_IRON)
	k.bar(Vector3(-3.0, d + 2.95, -2.9), Vector3(-4.6, d + 3.15, -3.7), 0.045, C_IRON)
	k.bar(Vector3(-3.0, d + 2.2, -2.9), Vector3(-3.9, d + 3.05, -3.35), 0.03, C_IRON)
	k.bar(Vector3(-4.5, d + 3.13, -3.65), Vector3(-4.5, d + 2.2, -3.65), 0.012, C_IRON)
	k.bar(Vector3(-2.7, d + 1.2, 2.9), Vector3(-2.7, d + 5.2, 2.9), 0.018, C_WHITE, PAINT)
	for s in [-0.2, 0.2]:
		k.bar(Vector3(s, d, 2.05), Vector3(s, 23.9, 2.12), 0.02, C_IRON)
	for i in 8:
		k.bar(Vector3(-0.2, d + 0.25 + i * 0.28, 2.07), Vector3(0.2, d + 0.25 + i * 0.28, 2.07), 0.014, C_IRON)

# ------------------------------------------------------------------ terrasse, escaliers, débarcadère
static func _terrace(k: Kit) -> void:
	var x0 := -2.6
	var x1 := 15.4
	var z0 := -8.4
	var z1 := 5.6
	var h := 0.06
	# sol dallé : grandes dalles de teinte inégale
	if k.q == 0:
		var x := x0
		while x < x1 - 0.1:
			var w := minf(1.5, x1 - x)
			var z := z0
			while z < z1 - 0.1:
				var l := minf(k.rng.randf_range(1.1, 2.1), z1 - z)
				if z1 - z - l < 0.5:
					l = z1 - z
				var hid := x > -3.0 and x + w < 3.4 and z > -3.6 and z + l < 3.6
				hid = hid or (x > 4.0 and x + w < 13.0 and z > -2.1 and z + l < 3.6)
				if not hid:
					k.box(Vector3(x + w * 0.5, -0.25, z + l * 0.5), Vector3(w - 0.02, 0.25 + h + k.rng.randf_range(-0.02, 0.02), l - 0.02), C_CUT * 1.05, CUT, Basis.IDENTITY, -1.0, "b", 0.02)
				z += l
			x += w
	k.quad(Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z0), Vector3(x1, 0.0, z1), Vector3(x0, 0.0, z1), Vector3.UP, C_CUT * 0.6, CUT, 0.3)
	# murs de soutènement en moellons, légèrement talutés
	var b := 0.7
	var dn := -6.5
	var P := [Vector3(x0, h, z0), Vector3(x1, h, z0), Vector3(x1, h, z1), Vector3(x0, h, z1)]
	var B := [Vector3(x0 - b, dn, z0 - b), Vector3(x1 + b, dn, z0 - b), Vector3(x1 + b, dn, z1 + b), Vector3(x0 - b, dn, z1 + b)]
	var N := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	for i in 4:
		k.quad(B[i], B[(i + 1) % 4], P[(i + 1) % 4], P[i], N[i], C_RUB, RUB, 0.13 * i)
	# couronnement et garde-corps
	if k.q < 2:
		_coping(k, P[0], P[1], h)
		_coping(k, Vector3(x1, h, z0), Vector3(x1, h, 2.6), h)
		_coping(k, Vector3(x1, h, 4.8), P[2], h)
		_coping(k, Vector3(4.0, h, z1), P[2], h)
		var y := h + 0.16
		_rail(k, [Vector3(x0, y, -4.6), Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, 2.7)], 1.0, 1.6)
		_rail(k, [Vector3(x1, y, 4.7), Vector3(x1, y, z1), Vector3(4.2, y, z1)], 1.0, 1.6)
	# perron de la porte (nord) entre deux limons galbés
	var zt := -_hw(1.6)
	k.box(Vector3(0, 0, zt - 0.55), Vector3(2.0, 1.58, 1.5), C_CUT, CUT, Basis.IDENTITY, 0.5, "b", 0.03)
	if k.q < 2:
		for i in 7:
			k.box(Vector3(0, 0, zt - 1.3 - 0.15 - i * 0.30), Vector3(2.0, 1.58 - (i + 1) * 0.2, 0.30), C_CUT, CUT, Basis.IDENTITY, -1.0, "b", 0.025)
		for s in [-1.0, 1.0]:
			var pr := [Vector2(zt + 0.1, 2.35), Vector2(zt - 0.7, 2.30), Vector2(zt - 1.15, 1.95), Vector2(zt - 1.8, 1.35), Vector2(zt - 2.7, 0.72), Vector2(zt - 3.4, 0.55), Vector2(zt - 3.75, 0.55)]
			var a: float = s * 1.0
			var c: float = s * 1.36
			for i in pr.size() - 1:
				var p: Vector2 = pr[i]
				var r: Vector2 = pr[i + 1]
				k.quad(Vector3(a, p.y, p.x), Vector3(c, p.y, p.x), Vector3(c, r.y, r.x), Vector3(a, r.y, r.x), Vector3(0, 1, -0.4), C_PALE, CUT, 0.6)
				k.quad(Vector3(c, 0, p.x), Vector3(c, p.y, p.x), Vector3(c, r.y, r.x), Vector3(c, 0, r.x), Vector3(s, 0, 0), C_PALE, CUT, 0.45)
				k.quad(Vector3(a, 0, p.x), Vector3(a, p.y, p.x), Vector3(a, r.y, r.x), Vector3(a, 0, r.x), Vector3(-s, 0, 0), C_PALE, CUT, 0.45)
			var e: Vector2 = pr[-1]
			k.quad(Vector3(a, 0, e.x), Vector3(c, 0, e.x), Vector3(c, e.y, e.x), Vector3(a, e.y, e.x), Vector3.FORWARD, C_PALE, CUT, 0.45)
	# escalier de mer, à l'est (sous le vent), avec un palier
	var sx := x1 + 0.1
	var sy := h
	var zc := 3.7
	var ns := 38
	if k.q == 0:
		for i in ns:
			var tr := 0.29 if i != 19 else 1.8
			k.box(Vector3(sx + tr * 0.5, sy - 0.22 - 3.4, zc), Vector3(tr, 3.4, 1.7), C_CUT, CUT, Basis.IDENTITY, -1.0, "b")
			sx += tr
			sy -= 0.222
	else:
		var ex := sx + 37 * 0.29 + 1.8
		var ey := sy - ns * 0.222
		for s in [-0.85, 0.85]:
			k.quad(Vector3(sx, sy, zc + s), Vector3(ex, ey, zc + s), Vector3(ex, ey - 3.4, zc + s), Vector3(sx, sy - 3.4, zc + s), Vector3(0, 0, s), C_CUT, CUT)
		k.quad(Vector3(sx, sy, zc - 0.85), Vector3(ex, ey, zc - 0.85), Vector3(ex, ey, zc + 0.85), Vector3(sx, sy, zc + 0.85), Vector3.UP, C_CUT, CUT)
		sx = ex
		sy = ey
	_rail(k, [Vector3(x1 + 0.2, h, zc - 0.78), Vector3(x1 + 5.7, -4.3, zc - 0.78), Vector3(x1 + 7.3, -4.4, zc - 0.78), Vector3(sx, sy, zc - 0.78)], 0.95, 1.5)
	# quai du débarcadère : gros blocs, bollard, potence, échelle
	var qx := sx + 2.2
	k.box(Vector3(qx, -17.0, zc - 0.6), Vector3(4.6, 17.0 + sy, 5.6), C_RUB, RUB, Basis.IDENTITY, 0.3, "bt")
	k.box(Vector3(qx, sy - 0.32, zc - 0.6), Vector3(4.9, 0.34, 5.9), C_CUT, CUT, Basis.IDENTITY, 0.45, "", 0.06)
	if k.q == 0:
		for s in [-1.0, 1.0]:
			k.lathe(Vector3(qx + 1.9, sy, zc - 0.6 + s * 1.9), [Vector2(0.17, 0), Vector2(0.13, 0.12), Vector2(0.12, 0.34), Vector2(0.21, 0.42), Vector2(0.19, 0.52), Vector2(0.0, 0.56)], 10, C_IRON, IRON)
		var g := Vector3(qx + 1.2, sy, zc + 1.6)
		k.bar(g, g + Vector3.UP * 2.9, 0.09, C_IRON, IRON, 6)
		k.bar(g + Vector3.UP * 2.8, g + Vector3(2.6, 3.5, 0.3), 0.06, C_IRON)
		k.bar(g + Vector3.UP * 1.5, g + Vector3(1.4, 3.17, 0.16), 0.045, C_IRON)
		k.bar(g + Vector3(2.5, 3.47, 0.29), g + Vector3(2.5, 1.7, 0.29), 0.015, C_IRON)
		k.box(g + Vector3(2.5, 1.5, 0.29), Vector3(0.12, 0.2, 0.06), C_IRON, IRON, Basis.IDENTITY, 0.5, "")
		for s in [-0.24, 0.24]:
			k.bar(Vector3(qx + 2.5, sy + 0.9, zc - 0.6 + s), Vector3(qx + 2.5, sy - 3.6, zc - 0.6 + s), 0.028, C_IRON)
		for i in 13:
			k.bar(Vector3(qx + 2.5, sy - 0.1 - i * 0.28, zc - 0.84), Vector3(qx + 2.5, sy - 0.1 - i * 0.28, zc - 0.36), 0.018, C_IRON)

static func _coping(k: Kit, a: Vector3, b: Vector3, _h: float) -> void:
	var n := maxi(1, roundi(a.distance_to(b) / 1.05)) if k.q == 0 else 1
	var d := (b - a) / n
	var bs := Basis(Vector3.UP, atan2(-d.z, d.x))
	for i in n:
		k.box(a + d * (i + 0.5) - Vector3.UP * 0.06, Vector3(d.length() - (0.02 if k.q == 0 else 0.0), 0.24, 0.52), C_PALE, CUT, bs, -1.0, "", 0.04)

# ------------------------------------------------------------------ maison du gardien
const HX0 := 3.2       # le pignon ouest est pris dans la tour
const HX1 := 13.3
const HZ0 := -2.3
const HZ1 := 3.8
const EAVE := 3.35
const RIDGE := 6.75

static func _house(k: Kit) -> void:
	var zc := (HZ0 + HZ1) * 0.5
	var hz := (HZ1 - HZ0) * 0.5
	var xc := (HX0 + HX1) * 0.5
	var hx := (HX1 - HX0) * 0.5
	# repères des façades : u vers la droite vu de dehors
	var mn := func(u: float, y: float, o: float) -> Vector3: return Vector3(xc - u, y, HZ0 - o)
	var ms := func(u: float, y: float, o: float) -> Vector3: return Vector3(xc + u, y, HZ1 + o)
	var me := func(u: float, y: float, o: float) -> Vector3: return Vector3(HX1 + o, y, zc - u)
	var L := func(_y: float) -> float: return -hx
	var R := func(_y: float) -> float: return hx
	# u de la façade nord : porte au centre, une fenêtre de chaque côté
	var fn := [Rect2(-3.35, 1.05, 1.0, 1.4), Rect2(-0.5, 0.1, 1.05, 2.25), Rect2(1.9, 1.05, 1.0, 1.4)]
	var fs := [Rect2(-2.2, 1.05, 1.0, 1.4), Rect2(1.9, 1.05, 1.0, 1.4)]
	var far := k.q == 2
	k.wall(mn, L, R, [-0.8, EAVE], [] if far else fn, C_RUB, RUB, 0.1, 0.32)
	k.wall(ms, L, R, [-0.8, EAVE], [] if far else fs, C_RUB, RUB, 0.35, 0.32)
	# pignon est avec petite fenêtre de comble
	var gl := func(y: float) -> float: return -hz if y <= EAVE else -hz * (RIDGE - y) / (RIDGE - EAVE)
	var gr := func(y: float) -> float: return hz if y <= EAVE else hz * (RIDGE - y) / (RIDGE - EAVE)
	k.wall(me, gl, gr, [-0.8, EAVE, RIDGE], [] if far else [Rect2(-0.36, 3.75, 0.72, 0.95), Rect2(0.9, 1.05, 0.8, 1.3)], C_RUB, RUB, 0.6, 0.32)
	for f in fn:
		_opening(k, mn, f, f.size.y > 2.0, true)
	for f in fs:
		_opening(k, ms, f, false, true)
	_opening(k, me, Rect2(-0.36, 3.75, 0.72, 0.95), false, false)
	_opening(k, me, Rect2(0.9, 1.05, 0.8, 1.3), false, false)
	# chaînes d'angle
	if k.q == 0:
		for i in 9:
			var y := -0.2 + i * 0.39
			var a := 0.62 if i % 2 == 0 else 0.36
			var b := 0.36 if i % 2 == 0 else 0.62
			k.boss(mn, -hx - 0.05, -hx + a, y, y + 0.39, 0.05, 0.025, C_PALE)
			k.boss(me, hz - b, hz + 0.05, y, y + 0.39, 0.05, 0.025, C_PALE)
			k.boss(me, -hz - 0.05, -hz + a, y, y + 0.39, 0.05, 0.025, C_PALE)
			k.boss(ms, hx - b, hx + 0.05, y, y + 0.39, 0.05, 0.025, C_PALE)
	# toit d'ardoise : deux pans légèrement cassés au coyau, ondulation de faîtage
	var ov := 0.28
	var n := 8 if k.q == 0 else 1
	var tk := 0.09
	for s in [-1.0, 1.0]:
		var prev: Array = []
		for i in n + 1:
			var x := lerpf(HX0, HX1 + 0.02, float(i) / n)
			var sag := -0.05 * sin(PI * i / n) if k.q == 0 else 0.0
			var e := Vector3(x, EAVE - 0.16, zc + s * (hz + ov))
			var m := Vector3(x, EAVE + 0.42 + sag * 0.5, zc + s * (hz - 0.36))
			var t := Vector3(x, RIDGE + tk + sag, zc)
			var row := [e, m, t]
			if i > 0:
				var hint := Vector3(0, 0.7, s)
				var l0: float = e.distance_to(m)
				var l1: float = l0 + m.distance_to(t)
				k.quad(prev[0], row[0], row[1], prev[1], hint, Color(1, 1, 1, 0.95), SLATE, 0.5, Vector2(prev[0].x, l1), Vector2(x, l1), Vector2(x, l1 - l0), Vector2(prev[0].x, l1 - l0))
				k.quad(prev[1], row[1], row[2], prev[2], hint, Color.WHITE, SLATE, 0.5, Vector2(prev[0].x, l1 - l0), Vector2(x, l1 - l0), Vector2(x, 0), Vector2(prev[0].x, 0))
				if k.q == 0:
					k.quad(prev[0], row[0], row[0] + Vector3(0, -tk, -s * 0.02), prev[0] + Vector3(0, -tk, -s * 0.02), Vector3(0, 0, s), Color(0.08, 0.085, 0.095), IRON)
					k.quad(prev[0] + Vector3(0, -tk, 0), row[0] + Vector3(0, -tk, 0), Vector3(x, EAVE - 0.05, zc + s * hz), Vector3(prev[0].x, EAVE - 0.05, zc + s * hz), Vector3.DOWN, Color(C_WHITE * 0.7, 0.45), PAINT)
			prev = row
		if k.q == 0:
			# gouttière et descente en zinc
			var gz: float = zc + s * (hz + ov + 0.04)
			k.bar(Vector3(HX0 + 0.9, EAVE - 0.24, gz), Vector3(HX1 + 0.05, EAVE - 0.24, gz), 0.065, Color(0.22, 0.235, 0.25), IRON, 6)
			k.bar(Vector3(HX1 - 0.25, EAVE - 0.26, gz), Vector3(HX1 - 0.25, 2.7, zc + s * (hz + 0.07)), 0.045, Color(0.22, 0.235, 0.25), IRON, 6)
			k.bar(Vector3(HX1 - 0.25, 2.7, zc + s * (hz + 0.07)), Vector3(HX1 - 0.25, 0.05, zc + s * (hz + 0.07)), 0.045, Color(0.22, 0.235, 0.25), IRON, 6)
			# rampant du pignon : pierres plates débordantes
			for i in 7:
				var p0 := Vector3(HX1 + 0.0, lerpf(EAVE - 0.05, RIDGE + 0.10, i / 7.0), zc + s * hz * (1.0 - i / 7.0) + s * 0.12 * (1.0 - i / 7.0))
				var p1 := Vector3(HX1 + 0.0, lerpf(EAVE - 0.05, RIDGE + 0.10, (i + 1) / 7.0), zc + s * hz * (1.0 - (i + 1) / 7.0) + s * 0.12 * (1.0 - (i + 1) / 7.0))
				var up := (p1 - p0).normalized()
				var bs := Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up))
				k.box(p0 + up * 0.01, Vector3(0.44, (p1 - p0).length() - 0.02, 0.17), C_PALE, CUT, bs, -1.0, "")
	if k.q == 0:
		for i in 24:         # tuiles de faîtage embarrées
			var x := HX0 + 0.75 + i * 0.385
			if x > HX1 - 0.9:
				break
			var sag := -0.05 * sin(PI * (x - HX0) / (HX1 - HX0))
			k.box(Vector3(x + 0.19, RIDGE + 0.05 + sag, zc), Vector3(0.36, 0.13, 0.26), Color(0.30, 0.14, 0.085), PAINT, Basis(Vector3.BACK, k.rng.randf_range(-0.03, 0.03)), -1.0, "b", 0.05)
	# souches de cheminée sur les deux pignons
	for c in [[HX1 - 0.50, 1.35, 1.0], [HX0 + 1.65, 1.1, 0.8]]:
		var x: float = c[0]
		var w: float = c[1]
		k.box(Vector3(x, RIDGE - 1.2, zc), Vector3(0.82, 2.35, w), C_RUB, RUB, Basis.IDENTITY, 0.7)
		if far:
			continue
		k.box(Vector3(x, RIDGE + 1.05, zc), Vector3(1.0, 0.15, w + 0.18), C_PALE, CUT, Basis.IDENTITY, 0.6, "", 0.03)
		k.box(Vector3(x, RIDGE + 0.12, zc), Vector3(0.95, 0.10, w + 0.13), C_PALE, CUT, Basis.IDENTITY, 0.4, "", 0.02)
		if k.q == 0:
			for s in [-0.3, 0.3]:
				k.lathe(Vector3(x, RIDGE + 1.2, zc + s), [Vector2(0.14, 0), Vector2(0.115, 0.1), Vector2(0.105, 0.42), Vector2(0.135, 0.46), Vector2(0.135, 0.52), Vector2(0.08, 0.52)], 10, Color(0.36, 0.15, 0.08), PAINT, 0.3, false)
	# lucarnes de pierre
	if not far:
		_dormer(k, xc + 2.85, -1.0, zc, hz)
		_dormer(k, xc - 2.40, -1.0, zc, hz)
		_dormer(k, xc + 0.15, 1.0, zc, hz)
	if k.q == 0:
		# seuil, banc, bouée couronne, citerne, casier de bois
		k.box(Vector3(xc - 0.02, 0.0, HZ0 - 0.28), Vector3(1.5, 0.12, 0.6), C_PALE, CUT, Basis.IDENTITY, 0.5, "b", 0.03)
		var bx := xc - 1.75
		for s in [-0.65, 0.65]:
			k.box(Vector3(bx + s, 0.05, HZ0 - 0.38), Vector3(0.22, 0.38, 0.36), C_CUT, CUT)
		k.box(Vector3(bx, 0.43, HZ0 - 0.38), Vector3(1.75, 0.10, 0.42), C_PALE, CUT, Basis.IDENTITY, 0.5, "", 0.02)
		var ro := Vector3(xc + 1.13, 1.75, HZ0 - 0.09)
		for i in 16:
			var a0 := TAU * i / 16
			var a1 := TAU * (i + 1) / 16
			var col := Color(0.62, 0.07, 0.04) if (i / 2) % 2 == 0 else C_WHITE
			k.bar(ro + Vector3(cos(a0), sin(a0), 0) * 0.3, ro + Vector3(cos(a1), sin(a1), 0) * 0.3, 0.075, col, PAINT, 6)
		k.lathe(Vector3(HX1 + 0.9, 0, HZ1 - 0.6), [Vector2(0.55, 0.05), Vector2(0.62, 0.4), Vector2(0.62, 1.0), Vector2(0.55, 1.35), Vector2(0.58, 1.38), Vector2(0.0, 1.46)], 14, Color(0.20, 0.13, 0.08), PAINT, 0.4)
		for y in [0.3, 1.1]:
			k.lathe(Vector3(HX1 + 0.9, y, HZ1 - 0.6), [Vector2(0.635, 0), Vector2(0.635, 0.07)], 14, C_IRON, IRON)

## Baie de la maison : menuiserie, encadrement de granit, volets bleus.
static func _opening(k: Kit, m: Callable, r: Rect2, door: bool, shut: bool) -> void:
	var uc := r.position.x + r.size.x * 0.5
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	if k.q == 2:
		k.slab(m, r.position.x, r.end.x, y, y + h, 0.0, 0.02, C_BLUE, PAINT if door else PANE, 0.8)
		return
	if door:
		k.slab(m, uc - w * 0.5, uc + w * 0.5, y, y + h, -0.30, -0.20, C_BLUE, PAINT)
		if k.q == 0:
			for i in 5:
				k.slab(m, uc - w * 0.5 + 0.03 + i * w / 5.0, uc - w * 0.5 - 0.0 + (i + 1) * w / 5.0, y + 0.05, y + h - 0.62, -0.20, -0.175, C_BLUE * 1.1, PAINT, 0.2 + i * 0.1)
			k.window(m, uc, y + h - 0.55, w - 0.2, 0.42, 0.18, 1, C_BLUE, 0.9)
			k.box(m.call(uc + 0.38, y + 1.0, -0.13), Vector3(0.05, 0.05, 0.05), C_IRON, IRON)
	else:
		k.window(m, uc, y, w, h, 0.22, 3 if h > 1.2 else 2, C_WHITE, 0.8)
	if k.q > 0:
		if shut:
			for s in [-1.0, 1.0]:
				if not door:
					var a: float = uc + s * (w * 0.5 + 0.30)
					k.slab(m, a - 0.25, a + 0.25, y, y + h, 0.0, 0.08, C_BLUE, PAINT)
		return
	var nj := 5 if door else 3
	for s in [-1.0, 1.0]:
		for j in nj:
			var wd := 0.24 if j % 2 == 0 else 0.40
			var u0: float = uc + w * 0.5 if s > 0 else uc - w * 0.5 - wd
			k.boss(m, u0, u0 + wd, y + j * h / nj, y + (j + 1) * h / nj, 0.05, 0.02, C_PALE)
	k.boss(m, uc - w * 0.5 - 0.34, uc + w * 0.5 + 0.34, y + h, y + h + 0.36, 0.06, 0.03, C_PALE)
	if not door:
		k.boss(m, uc - w * 0.5 - 0.16, uc + w * 0.5 + 0.16, y - 0.17, y, 0.13, 0.03, C_PALE)
	if shut and not door:
		for s in [-1.0, 1.0]:
			var a: float = uc + s * (w * 0.5 + 0.30)
			k.slab(m, a - 0.25, a + 0.25, y, y + h, 0.06, 0.10, C_BLUE, PAINT, k.rng.randf())
			for yy in [0.22, h - 0.32]:
				k.slab(m, a - 0.25, a + 0.25, y + yy, y + yy + 0.10, 0.10, 0.125, C_BLUE * 0.85, PAINT, 0.5)

## Lucarne à fronton de pierre, posée au nu du mur. s = -1 nord, 1 sud.
static func _dormer(k: Kit, x: float, s: float, zc: float, hz: float) -> void:
	var z := zc + s * (hz + 0.02)
	var w := 0.78
	var y0 := EAVE - 0.35
	var y1 := EAVE + 1.25
	var yr := y1 + 0.85
	var m := func(u: float, y: float, o: float) -> Vector3: return Vector3(x + s * u, y, z + s * o)
	var l := func(y: float) -> float: return -w if y <= y1 else -w * (yr - y) / (yr - y1)
	var r := func(y: float) -> float: return w if y <= y1 else w * (yr - y) / (yr - y1)
	var hole := Rect2(-0.40, y0 + 0.42, 0.80, 1.12)
	k.wall(m, l, r, [y0, y1, yr], [hole], C_PALE, CUT, 0.5, 0.25)
	_opening(k, m, hole, false, false)
	# profondeur jusqu'au pan du toit
	var slope := (RIDGE - EAVE) / hz
	var dep := func(y: float) -> float: return maxf(0.1, (y - EAVE) / slope + 0.3)
	for t in [-1.0, 1.0]:
		k.quad(m.call(t * w, y0, 0.0), m.call(t * w, y1, 0.0), m.call(t * w, y1, -dep.call(y1)), m.call(t * w, y0, -0.1), Vector3(s * t, 0, 0), Color(C_RUB, 0.8), RUB, 0.2)
		var e := w + 0.14
		var ye: float = y1 - 0.13
		var a: Vector3 = m.call(t * e, ye, 0.12)
		var b: Vector3 = m.call(0.0, yr + 0.07, 0.12)
		var c: Vector3 = m.call(0.0, yr + 0.07, -dep.call(yr) - 0.1)
		var d: Vector3 = m.call(t * e, ye, -dep.call(ye) - 0.1)
		var sl := a.distance_to(b)
		k.quad(a, b, c, d, Vector3(s * t, 1, 0), Color.WHITE, SLATE, 0.5, Vector2(0, sl), Vector2(0, 0), Vector2(a.distance_to(d) + 0.6, 0), Vector2(a.distance_to(d), sl))
		if k.q == 0:
			var up := (b - a).normalized()
			var ou := Vector3(0, 0, s)
			k.box(a - Vector3.UP * 0.09 - ou * 0.04, Vector3(0.14, sl, 0.20), C_PALE, CUT, Basis(up.cross(ou).normalized(), up, ou), 0.6, "")
	if k.q == 0:
		k.lathe(m.call(0.0, yr + 0.10, 0.04), [Vector2(0.10, 0), Vector2(0.06, 0.10), Vector2(0.12, 0.22), Vector2(0.09, 0.34), Vector2(0.0, 0.42)], 8, C_PALE, CUT)

# ------------------------------------------------------------------ assemblage
static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SH + "phare_p2.gdshader")
	for e in [["rock", "rock_face_03"], ["rub", "medieval_blocks_05"], ["slate", "roof_slates_03"]]:
		mat.set_shader_parameter(e[0] + "_d", load(TEX + e[1] + "_diff.jpg"))
		mat.set_shader_parameter(e[0] + "_n", load(TEX + e[1] + "_nor_gl.jpg"))
	return mat

## Un niveau de détail complet (0 près, 1 moyen, 2 loin). rock = false : sans la roche.
static func lod_mesh(q: int, mat: Material, seed := 0, rock := true) -> ArrayMesh:
	var k := Kit.new()
	k.q = q
	_rock_init(seed)
	k.rng.seed = 5200 + seed
	if rock:
		_rock(k)
		k.rng.seed = 77 + seed
		_boulders(k)
	k.rng.seed = 310 + seed
	_tower(k)
	_lantern(k)
	_terrace(k)
	_house(k)
	return k.mesh(mat)

static func _glass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var e0 := Vector3(cos(a0), 0, sin(a0)) * 1.40
		var e1 := Vector3(cos(a1), 0, sin(a1)) * 1.40
		# secteurs colorés vers le nord : vert, rouge
		var col := Color(0.55, 0.65, 0.68, 0.10)
		if i == 7:
			col = Color(0.01, 0.30, 0.13, 0.42)
		elif i == 8:
			col = Color(0.50, 0.015, 0.01, 0.42)
		st.set_normal((e0 + e1).normalized())
		st.set_color(col)
		for p in [e0 + Vector3.UP * 24.04, e1 + Vector3.UP * 24.04, e1 + Vector3.UP * 26.02, e0 + Vector3.UP * 24.04, e1 + Vector3.UP * 26.02, e0 + Vector3.UP * 26.02]:
			st.add_vertex(p)
	var m := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load(SH + "phare_p2_verre.gdshader")
	m.surface_set_material(0, mat)
	return m

static func build(seed := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "PhareP2"
	var mat := material()
	var rng := [[0.0, 250.0], [250.0, 900.0], [900.0, 0.0]]
	for q in 3:
		var mi := MeshInstance3D.new()
		mi.name = "Lod%d" % q
		mi.mesh = lod_mesh(q, mat, seed)
		mi.visibility_range_begin = rng[q][0]
		mi.visibility_range_end = rng[q][1]
		mi.visibility_range_begin_margin = 12.0 if q > 0 else 0.0
		mi.visibility_range_end_margin = 12.0 if q < 2 else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var gl := MeshInstance3D.new()
	gl.name = "Vitrage"
	gl.mesh = _glass_mesh()
	gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gl.visibility_range_end = 250.0
	root.add_child(gl)
	var feu := Node3D.new()
	feu.set_script(load(FEU))
	feu.name = "Feu"
	feu.position = Vector3(0, FEU_Y, 0)
	feu.set("mat", mat)
	root.add_child(feu)
	return root

## Repère local : [a (x, z), b (x, z), demi-largeur, hauteur du dessus au-dessus de l'origine, message].
## Hauteur du dessus dans le monde = position.y du noeud + valeur (la mer est à SEA_Y).
static func obstacles() -> Array:
	return [
		[Vector2(-2.0, -0.6), Vector2(9.5, -0.6), 17.4, 0.5, "Dans la roche du phare !"],
		[Vector2(0.0, 0.0), Vector2(0.0, 0.0), 5.0, 30.0, "Dans le phare !"],
		[Vector2(4.0, 0.7), Vector2(11.0, 0.7), 3.5, 7.0, "Dans la maison du gardien !"],
		[Vector2(20.0, 12.6), Vector2(20.8, 13.2), 3.0, -7.5, "Dans la roche du phare !"],
		[Vector2(26.0, 3.1), Vector2(30.0, 3.1), 3.4, -8.3, "Dans le quai du phare !"],
	]
