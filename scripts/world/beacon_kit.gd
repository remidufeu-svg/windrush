extends RefCounted
## Balisage IALA A modélisé en code (remi, 16 déc.) : pour chaque marque (danger isolé,
## cardinales N/E/S/O, latérales bâbord/tribord) quatre variantes, plus eaux saines et marque
## spéciale en une seule variante. Un seul maillage par balise (une surface, un matériau), avec
## des UV dépliées sans chevauchement dans un atlas carré : remi peut peindre une texture
## (assets/textures/beacons/<variante>_<marque>.png) qui remplace les couleurs par pièce.
## Sans texture, la couleur vient de COLOR (par pièce) et l'usure du shader beacon.gdshader.
## CUSTOM0 = (rugosité, métal, feu, 0). Origine = ligne de flottaison (flotteurs) ou pied (perche,
## tourelle). Préchargé par props.gd (pas de class_name : cache global de Godot).

enum Mark { DANGER, NORD, EST, SUD, OUEST, BABORD, TRIBORD, EAUX_SAINES, SPECIALE }
enum Variant { PERCHE, PETITE, GROSSE, ROCHER }

const MARK_NAMES := ["danger", "nord", "est", "sud", "ouest", "babord", "tribord", "eaux_saines", "speciale"]
const VARIANT_NAMES := ["perche", "petite", "grosse", "rocher"]
const TEX_DIR := "res://assets/textures/beacons/"
const ATLAS := 2048
const ROCK_WL := -1.25   # niveau de la mer dans le repère de la balise sur rocher (nœud posé à +1,25 m)

# couleurs IALA
const Y := Color(0.98, 0.78, 0.04)
const K := Color(0.05, 0.05, 0.055)
const R := Color(0.72, 0.06, 0.05)
const G := Color(0.03, 0.42, 0.16)
const W := Color(0.92, 0.92, 0.9)
const METAL := Color(0.3, 0.31, 0.32)
const GALVA := Color(0.55, 0.57, 0.58)
const RUST := Color(0.3, 0.16, 0.09)
const RUBBER := Color(0.07, 0.07, 0.07)
const STONE := Color(0.36, 0.34, 0.31)
const SOLAR := Color(0.08, 0.1, 0.18)
const GLASS := Color(0.75, 0.8, 0.82)

# rugosité / métal des familles de pièces
const RM_PAINT := Vector2(0.5, 0.0)
const RM_METAL := Vector2(0.45, 0.8)
const RM_GALVA := Vector2(0.55, 0.6)
const RM_RUBBER := Vector2(0.9, 0.0)
const RM_STONE := Vector2(0.95, 0.0)
const RM_SOLAR := Vector2(0.15, 0.3)
const RM_GLASS := Vector2(0.08, 0.0)

## Bandes de peinture du corps, de bas en haut (proportions égales).
static func bands(mark: int) -> Array:
	match mark:
		Mark.NORD: return [Y, K]
		Mark.EST: return [K, Y, K]
		Mark.SUD: return [K, Y]
		Mark.OUEST: return [Y, K, Y]
		Mark.BABORD: return [R]
		Mark.TRIBORD: return [G]
		Mark.EAUX_SAINES: return [R, W]   # rayures verticales (traitées à part)
		Mark.SPECIALE: return [Y]
	return [K, R, K]

## Couleur du feu.
static func light_color(mark: int) -> Color:
	match mark:
		Mark.BABORD: return Color(1.0, 0.12, 0.08)
		Mark.TRIBORD: return Color(0.15, 1.0, 0.3)
		Mark.SPECIALE: return Color(1.0, 0.85, 0.2)
	return Color(1.0, 0.98, 0.9)

## Intensité du feu à l'instant t (rythmes IALA) : 0..1.
static func flash(t: float, mark: int) -> float:
	var q := 1.0 if fposmod(t, 1.0) < 0.35 else 0.0   # scintillant
	match mark:
		Mark.NORD:
			return q
		Mark.EST:
			return q if fposmod(t, 10.0) < 3.0 else 0.0
		Mark.SUD:
			var u3 := fposmod(t, 15.0)
			if u3 < 6.0:
				return q
			return 1.0 if u3 < 8.0 else 0.0
		Mark.OUEST:
			return q if fposmod(t, 15.0) < 9.0 else 0.0
		Mark.BABORD, Mark.TRIBORD:
			return _fl(t, 4.0, [0.0], 0.6)
		Mark.EAUX_SAINES:
			return _fl(t, 10.0, [0.0], 2.0)
		Mark.SPECIALE:
			return _fl(t, 5.0, [0.0], 0.5)
	return _fl(t, 5.0, [0.0, 0.95], 0.35)

static func _fl(t: float, period: float, starts: Array, on: float) -> float:
	var u := fposmod(t, period)
	var l := 0.0
	for t0: float in starts:
		var d := u - t0
		if d >= 0.0 and d < on:
			l = maxf(l, minf(1.0, minf(d / 0.06, (on - d) / 0.1)))
	return l

## Rayon de collision (m) et hauteur du dessus pour BuoyHit.
static func hit_radius(variant: int, mark: int) -> float:
	if mark == Mark.EAUX_SAINES:
		return 1.45
	if mark == Mark.SPECIALE:
		return 1.05
	match variant:
		Variant.PERCHE: return 0.45
		Variant.GROSSE: return 1.7
		Variant.ROCHER: return 2.4
	return 1.16

static func hit_top(variant: int, mark: int) -> float:
	if mark == Mark.EAUX_SAINES:
		return 4.6
	if mark == Mark.SPECIALE:
		return 4.6
	match variant:
		Variant.PERCHE: return 7.4
		Variant.GROSSE: return 8.9
		Variant.ROCHER: return 10.0
	return 7.3

static func floats(variant: int) -> bool:
	return variant == Variant.PETITE or variant == Variant.GROSSE

## Hauteur du feu dans le repère de la balise (pour le halo).
static func lamp_y(variant: int, mark: int) -> float:
	if mark == Mark.EAUX_SAINES:
		return 4.17
	if mark == Mark.SPECIALE:
		return 4.76
	match variant:
		Variant.PERCHE: return 5.69
		Variant.GROSSE: return 6.86
		Variant.ROCHER: return 8.62
	return 7.02

static func tex_name(variant: int, mark: int) -> String:
	if mark >= Mark.EAUX_SAINES:
		return MARK_NAMES[mark]
	return "%s_%s" % [VARIANT_NAMES[variant], MARK_NAMES[mark]]

# ---------------------------------------------------------------------------------------------
# Atlas UV : rangées (shelf packing) dans un carré ATLAS x ATLAS, marge de 4 px.
class Atlas:
	var density := 100.0     # px par mètre
	var pad := 4
	var x := 0
	var y := 0
	var row_h := 0
	var overflow := false
	var regions: Array = []   # [{name, rect (px), color}]
	func _init(d: float) -> void:
		density = d
	## Réserve une zone de w x h mètres ; renvoie le Rect2 en UV (0..1).
	func alloc(w_m: float, h_m: float, nm: String, col: Color) -> Rect2:
		var w := clampi(int(ceil(w_m * density)), 6, ATLAS - 2 * pad)
		var h := clampi(int(ceil(h_m * density)), 6, ATLAS - 2 * pad)
		if x + w + pad > ATLAS:
			x = 0
			y += row_h + pad
			row_h = 0
		if y + h + pad > ATLAS:
			overflow = true
		var r := Rect2(x + pad, y + pad, w, h)
		x += w + pad
		row_h = maxi(row_h, h)
		regions.append({"name": nm, "rect": r, "color": col})
		return Rect2(r.position / float(ATLAS), r.size / float(ATLAS))

# ---------------------------------------------------------------------------------------------
# Constructeur de maillage : une surface, sommets + normales + UV + COLOR + CUSTOM0.
class MB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var cus := PackedFloat32Array()
	var idx := PackedInt32Array()
	var atlas: Atlas
	var rm := Vector2(0.5, 0.0)
	var emit := 0.0
	var parts: Array = []     # [{name, from, to}] plages de triangles (indices) par pièce
	func _init(a: Atlas) -> void:
		atlas = a

	func _alloc(w_m: float, h_m: float, nm: String, c: Color) -> Rect2:
		if not parts.is_empty():
			parts[parts.size() - 1]["to"] = idx.size()
		parts.append({"name": nm, "from": idx.size(), "to": idx.size()})
		return atlas.alloc(w_m, h_m, nm, c)

	func close_parts() -> void:
		if not parts.is_empty():
			parts[parts.size() - 1]["to"] = idx.size()

	func _vtx(p: Vector3, nn: Vector3, t: Vector2, c: Color) -> int:
		v.append(p)
		n.append(nn)
		uv.append(t)
		col.append(c)
		cus.append_array([rm.x, rm.y, emit, 0.0])
		return v.size() - 1

	func _tri(a: int, b: int, c: int) -> void:
		# Godot : face avant = sens horaire vu de l'extérieur
		idx.append(a)
		idx.append(c)
		idx.append(b)

	func _quad(a: int, b: int, c: int, d: int) -> void:
		_tri(a, b, c)
		_tri(a, c, d)

	## Surface de révolution autour de l'axe Y local, centrée en `at`. prof = [(rayon, y), ...]
	## de bas en haut. UV : u = angle, v = abscisse le long du profil. `cols` = une couleur par
	## segment de profil (ou une seule), `stripes` > 0 : alternance des couleurs par secteur.
	## `facet` : normales plates par secteur (tôle à pans). Chaque segment a ses deux anneaux
	## (bandes de couleur nettes, arêtes vives entre segments à plus de 40 degrés).
	func lathe(at: Vector3, prof: Array, segs: int, cols: Array, nm: String, facet := false, stripes := 0, rot := 0.0, tilt := Basis.IDENTITY) -> void:
		var len := 0.0
		var rmax := 0.0
		for i in prof.size():
			rmax = maxf(rmax, (prof[i] as Vector2).x)
			if i > 0:
				len += (prof[i] as Vector2).distance_to(prof[i - 1])
		var rect := _alloc(maxf(TAU * rmax, 0.05), maxf(len, 0.05), nm, cols[0])
		var np := prof.size()
		# normale 2D de chaque segment (vers l'extérieur)
		var sn: Array = []
		for i in np - 1:
			var tg: Vector2 = (prof[i + 1] as Vector2) - (prof[i] as Vector2)
			if tg.length() < 1e-6:
				tg = Vector2(0, 1)
			tg = tg.normalized()
			sn.append(Vector2(tg.y, -tg.x))
		var acc := 0.0
		for i in np - 1:
			var p0: Vector2 = prof[i]
			var p1: Vector2 = prof[i + 1]
			var seg_len := p0.distance_to(p1)
			var v0 := rect.position.y + rect.size.y * (1.0 - acc / maxf(len, 1e-5))
			var v1 := rect.position.y + rect.size.y * (1.0 - (acc + seg_len) / maxf(len, 1e-5))
			acc += seg_len
			# normales lissées avec le segment voisin si l'angle est doux
			var n0: Vector2 = sn[i]
			var n1: Vector2 = sn[i]
			if i > 0 and (sn[i - 1] as Vector2).dot(sn[i]) > 0.77:
				n0 = ((sn[i - 1] as Vector2) + sn[i]).normalized()
			if i < np - 2 and (sn[i + 1] as Vector2).dot(sn[i]) > 0.77:
				n1 = ((sn[i + 1] as Vector2) + sn[i]).normalized()
			var c_i: Color = cols[mini(i, cols.size() - 1)]
			var r0: Array = []
			var r1: Array = []
			for j in segs + 1:
				var a := TAU * float(j % segs) / float(segs) + rot
				var ca := cos(a)
				var sa := sin(a)
				var c := c_i
				if stripes > 0:
					c = cols[int(floor(float(j % segs) * stripes / float(segs))) % cols.size()]
				var uu := rect.position.x + rect.size.x * float(j) / float(segs)
				r0.append(_vtx(at + tilt * Vector3(ca * p0.x, p0.y, sa * p0.x), (tilt * Vector3(ca * n0.x, n0.y, sa * n0.x)).normalized(), Vector2(uu, v0), c))
				r1.append(_vtx(at + tilt * Vector3(ca * p1.x, p1.y, sa * p1.x), (tilt * Vector3(ca * n1.x, n1.y, sa * n1.x)).normalized(), Vector2(uu, v1), c))
			for j in segs:
				var a: int = r0[j]
				var b: int = r0[j + 1]
				var c2: int = r1[j + 1]
				var d: int = r1[j]
				if facet:
					var fn := (v[c2] - v[a]).cross(v[b] - v[a])
					if fn.length() < 1e-9:
						fn = (v[d] - v[a]).cross(v[c2] - v[a])
					fn = fn.normalized()
					var ia := _vtx(v[a], fn, uv[a], col[a])
					var ib := _vtx(v[b], fn, uv[b], col[b])
					var ic := _vtx(v[c2], fn, uv[c2], col[c2])
					var id := _vtx(v[d], fn, uv[d], col[d])
					_quad(ia, id, ic, ib)
				else:
					_quad(a, d, c2, b)

	## Cylindre / cône vertical fermé.
	func cyl(at: Vector3, r_bot: float, r_top: float, h: float, segs: int, c: Color, nm: String, facet := false, caps := true) -> void:
		var prof: Array = []
		if caps:
			prof.append(Vector2(0.0, 0.0))
		prof.append(Vector2(r_bot, 0.0))
		prof.append(Vector2(r_top, h))
		if caps:
			prof.append(Vector2(0.0, h))
		lathe(at, prof, segs, [c], nm, facet)

	## Sphère (ou ellipsoïde en y).
	func sphere(at: Vector3, r: float, segs: int, rings: int, c: Color, nm: String, sy := 1.0) -> void:
		var prof: Array = []
		for i in rings + 1:
			var a := -PI * 0.5 + PI * float(i) / float(rings)
			prof.append(Vector2(cos(a) * r, sin(a) * r * sy))
		lathe(at, prof, segs, [c], nm)

	## Barre cylindrique entre deux points (treillis, garde-corps, échelons).
	func rod(a: Vector3, b: Vector3, r: float, c: Color, nm: String, segs := 6) -> void:
		var d := b - a
		var l := d.length()
		if l < 1e-5:
			return
		var up := d / l
		var basis := Basis(Quaternion(Vector3.UP, up)) if up.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)
		lathe(a, [Vector2(0.0, 0.0), Vector2(r, 0.0), Vector2(r, l), Vector2(0.0, l)], segs, [c], nm, false, 0, 0.0, basis)

	## Tore d'axe Y (défense, lisse de garde-corps) ou d'axe donné.
	func torus(at: Vector3, big_r: float, small_r: float, segs: int, rings: int, c: Color, nm: String, tilt := Basis.IDENTITY) -> void:
		var rect := _alloc(TAU * big_r, TAU * small_r, nm, c)
		var rows: Array = []
		for i in rings + 1:
			var b := TAU * float(i % rings) / float(rings)
			var rr := big_r + cos(b) * small_r
			var yy := sin(b) * small_r
			var ring: Array = []
			for j in segs + 1:
				var a := TAU * float(j % segs) / float(segs)
				var pos := at + tilt * Vector3(cos(a) * rr, yy, sin(a) * rr)
				var nn := tilt * Vector3(cos(a) * cos(b), sin(b), sin(a) * cos(b))
				ring.append(_vtx(pos, nn, rect.position + rect.size * Vector2(float(j) / segs, float(i) / rings), c))
			rows.append(ring)
		for i in rings:
			for j in segs:
				_quad(rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1])

	## Boîte orientée (rot_y en radians, tilt_x = inclinaison autour de X local). UV : 6 faces
	## rangées dans une seule zone (3 x 2).
	func box(at: Vector3, size: Vector3, c: Color, nm: String, rot_y := 0.0, tilt_x := 0.0) -> void:
		var bs := Basis(Vector3.UP, rot_y) * Basis(Vector3.RIGHT, tilt_x)
		var hx := size.x * 0.5
		var hy := size.y * 0.5
		var hz := size.z * 0.5
		var fw := maxf(size.x, size.z)
		var fh := maxf(size.y, size.z)
		var rect := _alloc(3.0 * fw, 2.0 * fh, nm, c)
		var faces := [
			[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
			[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
			[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
			[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
			[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
			[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		]
		var ext := Vector3(hx, hy, hz)
		for f in 6:
			var nrm: Vector3 = faces[f][0]
			var ax: Vector3 = faces[f][1]
			var ay: Vector3 = faces[f][2]
			var cell := Vector2(rect.position.x + rect.size.x * float(f % 3) / 3.0, rect.position.y + rect.size.y * float(f / 3) / 2.0)
			var cw := rect.size.x / 3.0
			var ch := rect.size.y / 2.0
			var ids: Array = []
			for k in 4:
				var sx := -1.0 if (k == 0 or k == 3) else 1.0
				var sy := -1.0 if k < 2 else 1.0
				var lp := (nrm * ext.dot(nrm.abs()) + ax * sx * ext.dot(ax.abs()) + ay * sy * ext.dot(ay.abs()))
				var pos := at + bs * lp
				var tex := cell + Vector2(cw * (0.5 + 0.5 * sx), ch * (0.5 - 0.5 * sy))
				ids.append(_vtx(pos, bs * nrm, tex, c))
			_quad(ids[0], ids[1], ids[2], ids[3])

	## Bloc rocheux (demi-ellipsoïde bosselé) : r = rayon, sy = aplatissement, sommet à at.y + r*sy.
	func blob(at: Vector3, r: float, sy: float, sd: float, c: Color, nm: String) -> void:
		var lon := 22
		var lat := 8
		var rect := _alloc(TAU * r * 0.8, r * 1.6, nm, c)
		var rows: Array = []
		for i in lat + 1:
			var th := PI * 0.5 * float(i) / float(lat)     # 0 = équateur, PI/2 = sommet
			var ring: Array = []
			for j in lon + 1:
				var ph := TAU * float(j % lon) / float(lon)
				var d := Vector3(cos(ph) * cos(th), sin(th), sin(ph) * cos(th))
				var k := 1.0 + 0.22 * (_hash3(d * 2.1 + Vector3(sd, sd * 0.7, 0.0)) - 0.5) * 2.0 + 0.1 * (_hash3(d * 5.3 + Vector3(0.0, sd, sd)) - 0.5) * 2.0
				var pos := at + Vector3(d.x * r * k, d.y * r * sy * k, d.z * r * k)
				var nn := Vector3(d.x, d.y / maxf(sy, 0.1) * 0.8, d.z).normalized()
				ring.append(_vtx(pos, nn, rect.position + rect.size * Vector2(float(j) / lon, 1.0 - float(i) / lat), c))
			rows.append(ring)
		for i in lat:
			for j in lon:
				_quad(rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1])

	static func _hash3(p: Vector3) -> float:
		# bruit de valeur 3D lissé
		var i := p.floor()
		var f := p - i
		f = f * f * (Vector3.ONE * 3.0 - 2.0 * f)
		var s := 0.0
		for dx in 2:
			for dy in 2:
				for dz in 2:
					var q := i + Vector3(dx, dy, dz)
					var h := fposmod(sin(q.dot(Vector3(127.1, 311.7, 74.7))) * 43758.5453, 1.0)
					var w := (f.x if dx == 1 else 1.0 - f.x) * (f.y if dy == 1 else 1.0 - f.y) * (f.z if dz == 1 else 1.0 - f.z)
					s += h * w
		return s

	## Panneau plat à deux faces (voyant de marée, panneau de jour) donné par 4 coins.
	func panel(p: Array, c: Color, nm: String) -> void:
		var w := (p[1] as Vector3).distance_to(p[0])
		var h := (p[3] as Vector3).distance_to(p[0])
		var rect := _alloc(w, h, nm, c)
		var nrm: Vector3 = ((p[1] as Vector3) - (p[0] as Vector3)).cross((p[3] as Vector3) - (p[0] as Vector3)).normalized()
		var t := [rect.position + Vector2(0, rect.size.y), rect.end, rect.position + Vector2(rect.size.x, 0), rect.position]
		var a := []
		var b := []
		for k in 4:
			a.append(_vtx(p[k], nrm, t[k], c))
			b.append(_vtx(p[k], -nrm, t[k], c))
		_quad(a[0], a[1], a[2], a[3])
		_quad(b[3], b[2], b[1], b[0])

	func commit(mat: Material, lods := true) -> ArrayMesh:
		close_parts()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_CUSTOM0] = cus
		arr[Mesh.ARRAY_INDEX] = idx
		var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if lods:
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mat, "beacon", flags)
			im.generate_lods(25.0, 60.0, [])
			var m := im.get_mesh()
			return m
		var m2 := ArrayMesh.new()
		m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		m2.surface_set_material(0, mat)
		return m2

# ---------------------------------------------------------------------------------------------
# Pièces communes

## Voyant au sommet d'un mât : base_y = pied du voyant. `s` = échelle.
static func _topmark(mb: MB, mark: int, at: Vector3, s := 1.0) -> void:
	mb.rm = RM_PAINT
	var base_y := at.y
	var ox := Vector3(at.x, 0.0, at.z)
	var tm := "voyant"
	match mark:
		Mark.DANGER:
			mb.sphere(ox + Vector3(0, base_y + 0.36 * s, 0), 0.36 * s, 14, 8, K, tm)
			mb.rod(ox + Vector3(0, base_y + 0.7 * s, 0), ox + Vector3(0, base_y + 0.9 * s, 0), 0.03 * s, METAL, "mat")
			mb.sphere(ox + Vector3(0, base_y + 1.22 * s, 0), 0.36 * s, 14, 8, K, tm)
		Mark.BABORD:
			mb.cyl(ox + Vector3(0, base_y, 0), 0.38 * s, 0.38 * s, 0.8 * s, 16, R, tm)
		Mark.TRIBORD:
			mb.cyl(ox + Vector3(0, base_y, 0), 0.45 * s, 0.0, 0.85 * s, 16, G, tm)
		Mark.EAUX_SAINES:
			mb.sphere(ox + Vector3(0, base_y + 0.4 * s, 0), 0.4 * s, 16, 10, R, tm)
		Mark.SPECIALE:
			# croix de Saint-André jaune : deux barres croisées dans un plan vertical
			for sg in [-1.0, 1.0]:
				var a := ox + Vector3(-0.45 * s * sg, base_y + 0.05 * s, 0)
				var b := ox + Vector3(0.45 * s * sg, base_y + 0.95 * s, 0)
				mb.rod(a, b, 0.07 * s, Y, tm, 8)
		_:
			# cardinales : deux cônes noirs
			var lower_up := mark == Mark.NORD or mark == Mark.OUEST
			var upper_up := mark == Mark.NORD or mark == Mark.EST
			var h := 0.62 * s
			var rc := 0.4 * s
			if lower_up:
				mb.cyl(ox + Vector3(0, base_y, 0), rc, 0.0, h, 14, K, tm)
			else:
				mb.cyl(ox + Vector3(0, base_y, 0), 0.0, rc, h, 14, K, tm)
			var y2 := base_y + h + 0.14 * s
			mb.rod(ox + Vector3(0, base_y + h - 0.02, 0), ox + Vector3(0, y2 + 0.02, 0), 0.03 * s, METAL, "mat")
			if upper_up:
				mb.cyl(ox + Vector3(0, y2, 0), rc, 0.0, h, 14, K, tm)
			else:
				mb.cyl(ox + Vector3(0, y2, 0), 0.0, rc, h, 14, K, tm)

## Lanterne : fût, lentille (pièce émissive), cage de protection optionnelle.
static func _lantern(mb: MB, mark: int, at: Vector3, s := 1.0, cage := false) -> void:
	mb.rm = RM_PAINT
	mb.cyl(at, 0.13 * s, 0.11 * s, 0.14 * s, 12, K, "lanterne")
	mb.rm = RM_GLASS
	mb.emit = 1.0
	mb.cyl(at + Vector3(0, 0.14 * s, 0), 0.11 * s, 0.11 * s, 0.26 * s, 12, light_color(mark), "feu")
	mb.emit = 0.0
	mb.rm = RM_PAINT
	mb.cyl(at + Vector3(0, 0.4 * s, 0), 0.13 * s, 0.02 * s, 0.1 * s, 12, K, "lanterne")
	if cage:
		mb.rm = RM_GALVA
		for k in 4:
			var a := TAU * (float(k) + 0.5) / 4.0
			var p := Vector3(cos(a) * 0.2 * s, 0, sin(a) * 0.2 * s)
			mb.rod(at + p - Vector3(0, 0.02, 0), at + p + Vector3(0, 0.55 * s, 0), 0.012 * s, GALVA, "cage", 5)
		mb.torus(at + Vector3(0, 0.55 * s, 0), 0.2 * s, 0.012 * s, 12, 5, GALVA, "cage")

## Réflecteur radar : trois plaques croisées (octaèdre de tôle).
static func _radar(mb: MB, at: Vector3, s := 0.6) -> void:
	mb.rm = RM_GALVA
	mb.box(at, Vector3(s, s, 0.015), GALVA, "radar", PI * 0.25, 0.0)
	mb.box(at, Vector3(s, s, 0.015), GALVA, "radar", -PI * 0.25, 0.0)
	mb.box(at, Vector3(s, 0.015, s), GALVA, "radar", PI * 0.25, 0.0)

## Panneau solaire incliné (face vitrée + cadre).
static func _solar(mb: MB, at: Vector3, w: float, h: float, rot_y: float, tilt := 0.45) -> void:
	mb.rm = RM_GALVA
	mb.box(at, Vector3(w, h, 0.05), GALVA, "cadre_solaire", rot_y, tilt)
	mb.rm = RM_SOLAR
	var bs := Basis(Vector3.UP, rot_y) * Basis(Vector3.RIGHT, tilt)
	mb.box(at + bs * Vector3(0, 0, 0.03), Vector3(w * 0.92, h * 0.9, 0.012), SOLAR, "solaire", rot_y, tilt)

## Garde-corps : lisse haute, lisse basse, montants.
static func _rail(mb: MB, y: float, r: float, h: float, posts: int, c: Color) -> void:
	mb.rm = RM_GALVA
	mb.torus(Vector3(0, y + h, 0), r, 0.018, 24, 5, c, "lisse")
	mb.torus(Vector3(0, y + h * 0.5, 0), r, 0.012, 24, 5, c, "lisse")
	for k in posts:
		var a := TAU * float(k) / float(posts)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		mb.rod(Vector3(p.x, y, p.z), Vector3(p.x, y + h, p.z), 0.016, c, "montant", 6)

## Échelons sur une face (côté -z).
static func _ladder(mb: MB, y0: float, y1: float, n: int, r_at: float, c: Color) -> void:
	mb.rm = RM_GALVA
	for k in n:
		var y := lerpf(y0, y1, float(k) / maxf(n - 1, 1))
		mb.rod(Vector3(-0.17, y, -r_at), Vector3(0.17, y, -r_at), 0.016, c, "echelon", 5)
	mb.rod(Vector3(-0.17, y0 - 0.05, -r_at), Vector3(-0.17, y1 + 0.05, -r_at), 0.014, c, "echelle", 5)
	mb.rod(Vector3(0.17, y0 - 0.05, -r_at), Vector3(0.17, y1 + 0.05, -r_at), 0.014, c, "echelle", 5)

## Anneaux de levage sur le pont.
static func _eyes(mb: MB, y: float, r: float, n: int) -> void:
	mb.rm = RM_METAL
	for k in n:
		var a := TAU * (float(k) + 0.5) / float(n)
		var tilt := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, PI * 0.5)
		mb.torus(Vector3(cos(a) * r, y + 0.14, sin(a) * r), 0.12, 0.028, 12, 6, GALVA, "anneau", tilt)

## Corps peint en bandes : profil de révolution découpé en autant de segments que de bandes.
static func _banded(mb: MB, mark: int, at: Vector3, r_bot: float, r_top: float, y0: float, y1: float, segs: int, nm: String, facet := false) -> void:
	mb.rm = RM_PAINT
	var bs := bands(mark)
	if mark == Mark.EAUX_SAINES:
		mb.lathe(at, [Vector2(r_bot, y0), Vector2(r_top, y1)], segs, [R, W], nm, facet, 8)
		return
	var prof: Array = []
	var nb := bs.size()
	for i in nb + 1:
		var t := float(i) / float(nb)
		prof.append(Vector2(lerpf(r_bot, r_top, t), lerpf(y0, y1, t)))
	mb.lathe(at, prof, segs, bs, nm, facet)

# ---------------------------------------------------------------------------------------------
# Variantes

## Perche : pieu d'acier planté, collerettes anti-affouillement, tête avec coffret, panneaux
## solaires, lanterne, voyant. depth = profondeur d'eau (le pieu descend jusqu'au fond).
static func _perche(mb: MB, mark: int, depth: float) -> void:
	var d := clampf(depth, 1.0, 9.0) + 0.6
	var rp := 0.17
	mb.rm = RM_METAL
	# partie immergée rouillée + concrétions, puis corps peint en bandes
	mb.lathe(Vector3.ZERO, [Vector2(0.0, -d), Vector2(rp, -d), Vector2(rp, 0.6)], 14, [RUST], "pieu_bas")
	_banded(mb, mark, Vector3.ZERO, rp, rp, 0.6, 4.3, 14, "pieu")
	mb.rm = RM_METAL
	mb.cyl(Vector3(0, 4.3, 0), rp, rp, 0.3, 14, K, "pieu_haut")
	# collerettes coniques anti-affouillement (trois, comme sur les perches de passe)
	mb.rm = RM_METAL
	for k in 3:
		var y := 0.35 + 0.55 * k
		mb.lathe(Vector3.ZERO, [Vector2(rp, y - 0.02), Vector2(0.42, y - 0.02), Vector2(rp + 0.01, y + 0.26)], 14, [RUST if k == 0 else K], "collerette")
	_ladder(mb, 1.9, 4.2, 6, rp + 0.08, GALVA)
	# plate-forme et cage
	mb.rm = RM_GALVA
	mb.cyl(Vector3(0, 4.6, 0), 0.56, 0.56, 0.06, 12, K, "plateforme")
	_rail(mb, 4.66, 0.5, 1.0, 6, GALVA)
	# coffret batterie / électronique avec deux panneaux solaires sur ses faces
	mb.rm = RM_PAINT
	mb.box(Vector3(0, 4.95, 0), Vector3(0.5, 0.5, 0.5), K, "coffret")
	_solar(mb, Vector3(0.0, 5.0, 0.3), 0.46, 0.4, 0.0, 0.5)
	_solar(mb, Vector3(0.0, 5.0, -0.3), 0.46, 0.4, PI, 0.5)
	# lanterne sur potence latérale, mât de voyant au centre
	mb.rm = RM_GALVA
	mb.rod(Vector3(0.3, 5.2, 0), Vector3(0.3, 5.46, 0), 0.03, GALVA, "potence")
	_lantern(mb, mark, Vector3(0.3, 5.46, 0), 0.85, true)
	mb.rod(Vector3(0, 5.2, 0), Vector3(0, 6.55, 0), 0.035, GALVA, "mat")
	_topmark(mb, mark, Vector3(0, 6.55, 0), 0.72)

## Petite bouée flottante (la bouée charpente actuelle) : flotteur à défense, tour conique à
## bandes, échelle, réflecteur radar, plate-forme à garde-corps, mât, voyant, feu.
static func _petite(mb: MB, mark: int) -> void:
	var bs := bands(mark)
	var fc: Color = bs[0]
	mb.rm = RM_PAINT
	mb.lathe(Vector3.ZERO, [Vector2(0.0, -0.95), Vector2(1.0, -0.95), Vector2(1.15, 0.35), Vector2(0.0, 0.35)], 24, [fc], "flotteur")
	mb.rm = RM_RUBBER
	mb.torus(Vector3(0, 0.18, 0), 1.21, 0.11, 24, 8, RUBBER, "defense")
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 0.35, 0), 1.18, 1.18, 0.12, 24, fc, "pont")
	_eyes(mb, 0.47, 0.95, 3)
	_banded(mb, mark, Vector3.ZERO, 0.72, 0.4, 0.45, 3.95, 16, "tour")
	_ladder(mb, 0.7, 3.4, 7, 0.78, GALVA)
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 3.95, 0), 0.62, 0.62, 0.06, 16, K, "plateforme")
	_rail(mb, 4.01, 0.59, 0.55, 6, GALVA)
	_radar(mb, Vector3(0.0, 4.4, -0.3), 0.5)
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 4.0, 0), 0.06, 0.05, 2.8, 10, K, "mat")
	_topmark(mb, mark, Vector3(0, 5.0, 0), 1.0)
	_lantern(mb, mark, Vector3(0, 6.75, 0), 1.0, false)

## Grosse bouée : flotteur large bicolore, anneaux de levage, tour en treillis, cabine à
## panneaux de jour, panneaux solaires, coffret, lanterne en cage, réflecteur, mât, voyant.
static func _grosse(mb: MB, mark: int) -> void:
	var bs := bands(mark)
	var fc: Color = bs[0]
	var top_c: Color = bs[bs.size() - 1]
	mb.rm = RM_PAINT
	# flotteur : sous la flottaison sombre, au-dessus couleur de la marque
	mb.lathe(Vector3.ZERO, [Vector2(0.0, -1.5), Vector2(1.45, -1.5), Vector2(1.6, -0.3)], 28, [K], "flotteur_bas")
	mb.lathe(Vector3.ZERO, [Vector2(1.6, -0.3), Vector2(1.6, 0.6), Vector2(0.0, 0.6)], 28, [fc], "flotteur")
	mb.rm = RM_RUBBER
	mb.torus(Vector3(0, 0.1, 0), 1.66, 0.13, 28, 8, RUBBER, "defense")
	_eyes(mb, 0.6, 1.3, 4)
	# fût central, cheminée de la chaîne
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 0.6, 0), 0.38, 0.34, 0.7, 16, fc, "fut")
	mb.rm = RM_METAL
	mb.torus(Vector3(0, 1.3, 0), 0.3, 0.05, 14, 6, METAL, "manille")
	# treillis : 4 pieds inclinés, cadres horizontaux, croix de Saint-André sur chaque face
	var lv := [0.6, 1.45, 2.3, 3.15, 3.7]
	var rad := [1.0, 0.86, 0.72, 0.6, 0.55]
	mb.rm = RM_PAINT
	var legs: Array = []
	for k in 4:
		var a := TAU * (float(k) + 0.5) / 4.0
		var pts: Array = []
		for i in lv.size():
			pts.append(Vector3(cos(a) * rad[i], lv[i], sin(a) * rad[i]))
		legs.append(pts)
		mb.rod(pts[0], pts[pts.size() - 1], 0.045, top_c, "pied", 7)
	for i in range(1, lv.size()):
		for k in 4:
			var p0: Vector3 = legs[k][i]
			var p1: Vector3 = legs[(k + 1) % 4][i]
			mb.rod(p0, p1, 0.028, top_c, "traverse", 6)
			if i < lv.size() - 1:
				# croix entre le niveau i et i+1
				mb.rod(legs[k][i], legs[(k + 1) % 4][i + 1], 0.02, top_c, "diagonale", 5)
				mb.rod(legs[(k + 1) % 4][i], legs[k][i + 1], 0.02, top_c, "diagonale", 5)
	# cabine : plancher octogonal, 4 panneaux de jour trapézoïdaux peints aux bandes, rambarde
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 3.7, 0), 0.95, 0.95, 0.08, 8, K, "plancher", true)
	var nb := bs.size()
	for k in 4:
		var a := TAU * float(k) / 4.0
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		for b in nb:
			var t0 := float(b) / nb
			var t1 := float(b + 1) / nb
			var y0 := lerpf(3.8, 5.55, t0)
			var y1 := lerpf(3.8, 5.55, t1)
			var w0 := lerpf(0.64, 0.5, t0)
			var w1 := lerpf(0.64, 0.5, t1)
			var r0 := lerpf(0.82, 0.74, t0)
			var r1 := lerpf(0.82, 0.74, t1)
			var p := [dir * r0 - side * w0 + Vector3(0, y0, 0), dir * r0 + side * w0 + Vector3(0, y0, 0),
				dir * r1 + side * w1 + Vector3(0, y1, 0), dir * r1 - side * w1 + Vector3(0, y1, 0)]
			mb.panel(p, bs[b], "panneau_jour")
		# montants des panneaux
		mb.rm = RM_GALVA
		for sg in [-1.0, 1.0]:
			mb.rod(dir * 0.83 + side * 0.66 * sg + Vector3(0, 3.78, 0), dir * 0.75 + side * 0.52 * sg + Vector3(0, 5.6, 0), 0.02, GALVA, "montant_panneau", 5)
		mb.rm = RM_PAINT
	_rail(mb, 3.78, 0.92, 0.9, 8, GALVA)
	# toit : coffret, deux panneaux solaires, potence de lanterne, réflecteur
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 5.55, 0), 0.78, 0.78, 0.06, 8, K, "toit", true)
	mb.box(Vector3(0, 5.85, 0), Vector3(0.62, 0.48, 0.52), K, "coffret")
	_solar(mb, Vector3(0.0, 6.0, 0.55), 0.7, 0.5, 0.0, 0.55)
	_solar(mb, Vector3(0.0, 6.0, -0.55), 0.7, 0.5, PI, 0.55)
	_radar(mb, Vector3(0.55, 6.25, 0.0), 0.55)
	mb.rm = RM_GALVA
	mb.rod(Vector3(0, 6.1, 0), Vector3(0, 6.55, 0), 0.05, GALVA, "potence")
	_lantern(mb, mark, Vector3(0, 6.55, 0), 1.15, true)
	mb.rm = RM_GALVA
	mb.rod(Vector3(-0.45, 6.1, 0), Vector3(-0.45, 7.65, 0), 0.04, GALVA, "mat")
	mb.rod(Vector3(-0.45, 6.6, 0), Vector3(0.0, 6.6, 0), 0.025, GALVA, "jambe", 5)
	_topmark(mb, mark, Vector3(-0.45, 7.65, 0), 1.0)

## Tourelle sur rocher : socle maçonné à assises, corniche, tour conique peinte, échelle, porte,
## chambre de lanterne, mât, voyant. Origine = sommet du rocher.
static func _rocher(mb: MB, mark: int) -> void:
	mb.rm = RM_STONE
	# socle = amas de rochers scannés (beacon_rocks.gd), ajoutés comme enfants par props.gd
	# tour conique peinte
	_banded(mb, mark, Vector3.ZERO, 1.3, 0.88, 1.2, 7.2, 20, "tour")
	_ladder(mb, 3.1, 7.0, 10, 1.15, GALVA)
	mb.rm = RM_STONE
	mb.lathe(Vector3.ZERO, [Vector2(0.9, 7.2), Vector2(1.05, 7.2), Vector2(1.05, 7.36), Vector2(0.0, 7.36)], 20, [STONE], "corniche")
	_rail(mb, 7.36, 0.98, 0.9, 8, GALVA)
	# chambre de lanterne noire avec fenêtres
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 7.36, 0), 0.5, 0.5, 0.95, 12, K, "chambre")
	for k in 4:
		var a := TAU * float(k) / 4.0
		mb.rm = RM_GLASS
		mb.box(Vector3(cos(a) * 0.5, 7.85, sin(a) * 0.5), Vector3(0.22, 0.3, 0.03), GLASS, "fenetre", -a)
	mb.rm = RM_PAINT
	mb.lathe(Vector3.ZERO, [Vector2(0.58, 8.31), Vector2(0.0, 8.55)], 12, [K], "toit")
	_lantern(mb, mark, Vector3(0.0, 8.35, -0.75), 1.0, true)
	mb.rm = RM_GALVA
	mb.rod(Vector3(0, 8.3, -0.75), Vector3(0, 7.36, -0.75), 0.035, GALVA, "potence")
	mb.rod(Vector3(0, 8.5, 0), Vector3(0, 9.1, 0), 0.04, GALVA, "mat")
	_topmark(mb, mark, Vector3(0, 9.1, 0), 1.0)

## Bouée d'eaux saines : sphère à rayures verticales rouges et blanches, lisse, petite
## superstructure, voyant sphère rouge, feu blanc.
static func _eaux_saines(mb: MB) -> void:
	mb.rm = RM_PAINT
	var prof: Array = []
	var rings := 14
	for i in rings + 1:
		var a := -PI * 0.5 + PI * float(i) / float(rings)
		prof.append(Vector2(cos(a) * 1.35, 0.25 + sin(a) * 1.3))
	mb.lathe(Vector3.ZERO, prof, 32, [R, W], "sphere", false, 8)
	mb.rm = RM_RUBBER
	mb.torus(Vector3(0, 0.25, 0), 1.38, 0.1, 28, 8, RUBBER, "defense")
	_eyes(mb, 1.42, 0.55, 3)
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 1.5, 0), 0.34, 0.3, 0.95, 16, R, "fut")
	mb.cyl(Vector3(0, 2.45, 0), 0.6, 0.6, 0.06, 12, K, "plateforme")
	_rail(mb, 2.51, 0.56, 0.6, 6, GALVA)
	_solar(mb, Vector3(0.0, 2.75, 0.3), 0.4, 0.3, 0.0, 0.6)
	mb.rm = RM_GALVA
	mb.rod(Vector3(0, 2.5, 0), Vector3(0, 3.7, 0), 0.04, GALVA, "mat")
	_topmark(mb, Mark.EAUX_SAINES, Vector3(0, 3.7, 0), 1.0)
	mb.rod(Vector3(0.38, 2.5, 0), Vector3(0.38, 3.92, 0), 0.028, GALVA, "potence")
	_lantern(mb, Mark.EAUX_SAINES, Vector3(0.38, 3.92, 0), 0.9, true)

## Marque spéciale : bouée pilier jaune, voyant en croix, feu jaune.
static func _speciale(mb: MB) -> void:
	mb.rm = RM_PAINT
	mb.lathe(Vector3.ZERO, [Vector2(0.0, -0.85), Vector2(0.9, -0.85), Vector2(1.0, 0.35), Vector2(0.0, 0.35)], 24, [Y], "flotteur")
	mb.rm = RM_RUBBER
	mb.torus(Vector3(0, 0.15, 0), 1.05, 0.1, 24, 8, RUBBER, "defense")
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 0.35, 0), 1.02, 1.02, 0.1, 24, Y, "pont")
	_eyes(mb, 0.45, 0.8, 3)
	mb.cyl(Vector3(0, 0.45, 0), 0.5, 0.4, 1.55, 16, Y, "tour")
	_ladder(mb, 0.7, 1.8, 4, 0.52, GALVA)
	mb.rm = RM_PAINT
	mb.cyl(Vector3(0, 2.0, 0), 0.55, 0.55, 0.06, 12, Y, "plateforme")
	_rail(mb, 2.06, 0.52, 0.55, 6, GALVA)
	_solar(mb, Vector3(0.0, 2.3, 0.28), 0.4, 0.3, 0.0, 0.6)
	mb.rm = RM_GALVA
	mb.rod(Vector3(0, 2.05, 0), Vector3(0, 3.75, 0), 0.04, GALVA, "mat")
	_topmark(mb, Mark.SPECIALE, Vector3(0, 3.75, 0), 1.0)
	mb.rod(Vector3(0.32, 2.05, 0), Vector3(0.32, 4.5, 0), 0.028, GALVA, "potence")
	_lantern(mb, Mark.SPECIALE, Vector3(0.32, 4.5, 0), 0.9, false)

# ---------------------------------------------------------------------------------------------
# Assemblage, matériaux, cache

static var _shader: Shader = null
static var _cache := {}     # clé "variant/mark/depth" -> {mesh, atlas}

## Matériau d'une balise : texture peinte par remi si présente (use_tex), sinon couleurs par pièce.
static func material(variant: int, mark: int, sd: float) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://shaders/beacon.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("seed", sd)
	m.set_shader_parameter("wear", 1.0)
	m.set_shader_parameter("waterline", ROCK_WL if variant == Variant.ROCHER and mark < Mark.EAUX_SAINES else 0.0)
	var path := TEX_DIR + tex_name(variant, mark) + ".png"
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	if tex != null:
		m.set_shader_parameter("tex", tex)
		m.set_shader_parameter("use_tex", 1.0)
	_pbr(m)
	return m

## PBR tuilables ambientCG optionnels : assets/textures/beacons/pbr/{rust_color,rust_normal,rust_rough,paint_normal,paint_rough}.jpg|png
static var _pbr_tex: Dictionary = {}
static func _pbr(m: ShaderMaterial) -> void:
	if _pbr_tex.is_empty():
		for k in ["rust_color", "rust_normal", "rust_rough", "paint_normal", "paint_rough", "mid_color"]:
			_pbr_tex[k] = null
			for ext in ["jpg", "png"]:
				var path := TEX_DIR + "pbr/%s.%s" % [k, ext]
				if ResourceLoader.exists(path):
					_pbr_tex[k] = load(path)
					break
	if _pbr_tex["rust_color"] == null:
		return
	m.set_shader_parameter("use_pbr", true)
	m.set_shader_parameter("rust_c", _pbr_tex["rust_color"])
	m.set_shader_parameter("rust_n", _pbr_tex["rust_normal"])
	m.set_shader_parameter("rust_r", _pbr_tex["rust_rough"])
	m.set_shader_parameter("paint_n", _pbr_tex["paint_normal"])
	m.set_shader_parameter("paint_r", _pbr_tex["paint_rough"])
	m.set_shader_parameter("mid_c", _pbr_tex["mid_color"])

## Construit (ou reprend du cache) le maillage d'une balise. depth sert à la perche.
## Renvoie {mesh: ArrayMesh, atlas: Atlas}.
static func build(variant: int, mark: int, depth := 4.0, lods := true) -> Dictionary:
	var dq := snappedf(clampf(depth, 1.0, 9.0), 0.5)
	var key := "%d/%d/%s" % [variant, mark, str(dq) if variant == Variant.PERCHE else ""]
	if _cache.has(key):
		return _cache[key]
	var density := 150.0
	var mb: MB
	var atlas: Atlas
	for _try in 12:
		atlas = Atlas.new(density)
		mb = MB.new(atlas)
		if mark == Mark.EAUX_SAINES:
			_eaux_saines(mb)
		elif mark == Mark.SPECIALE:
			_speciale(mb)
		else:
			match variant:
				Variant.PERCHE: _perche(mb, mark, dq)
				Variant.GROSSE: _grosse(mb, mark)
				Variant.ROCHER: _rocher(mb, mark)
				_: _petite(mb, mark)
		if not atlas.overflow:
			break
		density *= 0.85
	var out := {"mesh": mb.commit(null, lods), "atlas": atlas, "tris": mb.idx.size() / 3, "density": density, "mb": mb}
	_cache[key] = out
	return out

## Image de l'atlas : couleurs par pièce (base pour peindre) ; wire = contour des triangles.
static func atlas_image(variant: int, mark: int, wire: bool, depth := 4.0) -> Image:
	var b := build(variant, mark, depth, false)
	var atlas: Atlas = b.atlas
	var img := Image.create(ATLAS, ATLAS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.18, 0.18, 0.18, 1.0))
	for rg in atlas.regions:
		var r: Rect2 = rg.rect
		var c: Color = rg.color
		img.fill_rect(Rect2i(int(r.position.x) - 2, int(r.position.y) - 2, int(r.size.x) + 4, int(r.size.y) + 4), c.darkened(0.35))
		img.fill_rect(Rect2i(int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y)), c)
	if wire:
		var mesh: ArrayMesh = b.mesh
		var arr := mesh.surface_get_arrays(0)
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var lc := Color(1, 1, 1, 0.75)
		for t in range(0, idx.size(), 3):
			for e in 3:
				var a := uv[idx[t + e]] * ATLAS
				var c2 := uv[idx[t + (e + 1) % 3]] * ATLAS
				_line(img, a, c2, lc)
	return img

static func _line(img: Image, a: Vector2, b: Vector2, c: Color) -> void:
	var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y))) + 1
	for i in n + 1:
		var p := a.lerp(b, float(i) / float(n))
		var x := clampi(int(p.x), 0, ATLAS - 1)
		var y := clampi(int(p.y), 0, ATLAS - 1)
		img.set_pixel(x, y, img.get_pixel(x, y).lerp(c, c.a))
