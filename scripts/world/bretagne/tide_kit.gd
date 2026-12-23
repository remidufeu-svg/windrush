extends RefCounted
## Pieces du parcours TIDE BULL (remi, 23 dec.) : anneaux gonflables tenus par des pylones en
## treillis d'acier, tremplins flottants en acier, murets, conteneur a la derive. Tout en code, sans
## class_name. Palette (remi : la premiere version etait trop enfantine) : bleu nuit, noir, argent,
## acier brut ; le rouge ne sert que de filet, le logo est imprime en une seule couleur.
## Reperes : metres, Y haut. Une piece se franchit vers -Z (cap 0 = nord), X = largeur.
## Objets flottants : y 0 = flottaison. Pylones : y 0 = niveau moyen de la mer, pieds a -7 m.
## Les maillages sont gardes en cache (un seul par modele), 2 materiaux pour tout le parcours.

const Deck := preload("res://scripts/world/bretagne/tide_deck.gd")

const RED := Color(0.66, 0.035, 0.05)       # filets seulement
const NIGHT := Color(0.095, 0.155, 0.33)
const BLACK := Color(0.105, 0.11, 0.125)
const SILVER := Color(0.80, 0.82, 0.85)
const STONE := Color(0.70, 0.715, 0.73)     # murets : clairs, pour etre vus dans la houle
const OXIDE := Color(0.42, 0.13, 0.095)     # conteneur
const DARK := Color(0.05, 0.055, 0.07)
const GALVA := Color(0.6, 0.6, 0.6, 0.0)
const WORD := 6.7                            # largeur / hauteur du mot TIDE BULL

const K_VINYL := 1.0
const K_SILVER := 0.88
const K_LOGO := 0.7
const K_DECK := 0.5
const K_STRAP := 0.2

const NEAR := 110.0          # au-dela : maillage simplifie
const FAR := 1500.0
const TOWER_HALF := 0.5      # demi-cote du treillis
const TEX := "res://assets/textures/tide_parcours/"

static var _cache := {}
static var _vinyl: ShaderMaterial
static var _steel: ShaderMaterial

# --- Materiaux -------------------------------------------------------------------------

static func _tex(path: String) -> Texture2D:
	var t := load(path) as Texture2D
	if t == null:
		return null
	var im := t.get_image()
	if im == null or im.has_mipmaps():
		return t
	if im.is_compressed():
		im.decompress()
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

static func vinyl() -> ShaderMaterial:
	if _vinyl == null:
		_vinyl = ShaderMaterial.new()
		_vinyl.shader = load("res://shaders/tide_inflatable.gdshader")
		_vinyl.set_shader_parameter("pvc_nr", _tex(TEX + "tide_pvc_nr.png"))
		_vinyl.set_shader_parameter("logo", _tex(TEX + "tide_logo_mono.png"))
	return _vinyl

static func steel() -> ShaderMaterial:
	if _steel == null:
		_steel = ShaderMaterial.new()
		_steel.shader = load("res://shaders/tide_steel.gdshader")
		_steel.set_shader_parameter("galva_a", _tex(TEX + "tide_galva_a.png"))
		_steel.set_shader_parameter("galva_nr", _tex(TEX + "tide_galva_nr.png"))
	return _steel

# --- Outils de maillage ------------------------------------------------------------------

static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	return st

static func _end(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	st.generate_tangents()
	st.index()
	return st.commit()

static func _k(c: Color, kind: float) -> Color:
	return Color(c.r, c.g, c.b, kind)

static func _v(st: SurfaceTool, p: Vector3, uv: Vector2, uv2: Vector2, c: Color) -> void:
	st.set_color(c)
	st.set_uv(uv)
	st.set_uv2(uv2)
	st.add_vertex(p)

## Grille de points P[i][j] (i le long, j en travers) ; quad = face visible quand
## (i+1) x (j+1) sort de la surface. cols[i] = teinte de la rangee i -> i+1.
static func _grid(st: SurfaceTool, P: Array, U: Array, U2: Array, cols: Array, flip := false) -> void:
	for i in P.size() - 1:
		var a: PackedVector3Array = P[i]
		var b: PackedVector3Array = P[i + 1]
		var ua: PackedVector2Array = U[i]
		var ub: PackedVector2Array = U[i + 1]
		var sa: Vector2 = U2[i]
		var sb: Vector2 = U2[i + 1]
		var c: Color = cols[i]
		for j in a.size() - 1:
			if flip:
				_v(st, a[j], ua[j], sa, c)
				_v(st, a[j + 1], ua[j + 1], sa, c)
				_v(st, b[j + 1], ub[j + 1], sb, c)
				_v(st, a[j], ua[j], sa, c)
				_v(st, b[j + 1], ub[j + 1], sb, c)
				_v(st, b[j], ub[j], sb, c)
			else:
				_v(st, a[j], ua[j], sa, c)
				_v(st, b[j + 1], ub[j + 1], sb, c)
				_v(st, a[j + 1], ua[j + 1], sa, c)
				_v(st, a[j], ua[j], sa, c)
				_v(st, b[j], ub[j], sb, c)
				_v(st, b[j + 1], ub[j + 1], sb, c)

## Fractions d'un panneau gonfle : serre pres des soudures (pincement), lache au milieu.
static func _steps(lod: int) -> Array:
	return [0.0, 0.035, 0.1, 0.25, 0.5, 0.75, 0.9, 0.965] if lod == 0 else [0.0, 0.5]

## Rayon relatif : pince a la soudure, bombe au milieu.
static func _pinch(f: float, gore: float) -> float:
	var d := minf(f, 1.0 - f) * gore
	return 1.0 - 0.03 * exp(-d / 0.05) + 0.010 * sin(PI * f)

## Boudin gonflable. path(s) -> [centre, axe a, axe b, rayon] pour s de 0 a n panneaux ;
## a x b = direction de marche. cols[i] = teinte du panneau i (alpha = matiere).
static func _boudin(st: SurfaceTool, path: Callable, n: int, gore: float, seg: int, cols: Array, lod: int) -> void:
	var P: Array = []
	var U: Array = []
	var U2: Array = []
	var C: Array = []
	var fr := _steps(lod)
	for g in n + 1:
		for f: float in fr:
			if g == n and f > 0.0:
				break
			var s := g + f
			var q: Array = path.call(s)
			var r: float = float(q[3]) * _pinch(f, gore)
			var row := PackedVector3Array()
			var uv := PackedVector2Array()
			for j in seg + 1:
				var th := TAU * float(j) / seg
				row.append((q[0] as Vector3) + ((q[1] as Vector3) * cos(th) + (q[2] as Vector3) * sin(th)) * r)
				uv.append(Vector2(s * gore, th * float(q[3])))
			P.append(row)
			U.append(uv)
			U2.append(Vector2(s, gore))
			C.append(cols[mini(g, n - 1) % cols.size()])
	_grid(st, P, U, U2, C)

## Tube simple (acier, sangle, cable), sans bouchon.
static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, sides: int, c: Color, node := 0.0, r1 := -1.0) -> void:
	var d := b - a
	var L := d.length()
	if L < 1e-4:
		return
	d /= L
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := d.cross(u)
	var rb := r if r1 < 0.0 else r1
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var e0 := u * cos(a0) + w * sin(a0)
		var e1 := u * cos(a1) + w * sin(a1)
		var n := Vector2(node, 0.0)
		var v0 := a0 * r
		var v1 := a1 * r
		_v(st, a + e0 * r, Vector2(0, v0), n, c)
		_v(st, b + e1 * rb, Vector2(L, v1), n, c)
		_v(st, a + e1 * r, Vector2(0, v1), n, c)
		_v(st, a + e0 * r, Vector2(0, v0), n, c)
		_v(st, b + e0 * rb, Vector2(L, v0), n, c)
		_v(st, b + e1 * rb, Vector2(L, v1), n, c)

## Pave oriente : c centre, axes ax ay az (demi-longueurs incluses), aretes vives.
static func _box(st: SurfaceTool, c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, col: Color, node := 0.0) -> void:
	st.set_smooth_group(-1)
	for f: Array in [[ax, ay, az], [-ax, az, ay], [ay, az, ax], [-ay, ax, az], [az, ax, ay], [-az, ay, ax]]:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var w: Vector3 = f[2]
		var lu := u.length()
		var lw := w.length()
		var p := [c + n - u - w, c + n + u - w, c + n + u + w, c + n - u + w]
		var t := [Vector2(0, 0), Vector2(2 * lu, 0), Vector2(2 * lu, 2 * lw), Vector2(0, 2 * lw)]
		# sens horaire vu de l'exterieur
		var outw := (p[1] - p[0] as Vector3).cross(p[2] - p[0] as Vector3).dot(n) > 0.0
		for k: int in ([0, 2, 1, 0, 3, 2] if outw else [0, 1, 2, 0, 2, 3]):
			_v(st, p[k], t[k], Vector2(node, 0.0), col)
	st.set_smooth_group(0)

## Sangle plate avec cliquet.
static func _strap(st: SurfaceTool, a: Vector3, b: Vector3, side: Vector3, ratchet := true) -> void:
	var d := (b - a)
	var c := _k(DARK, K_STRAP)
	var n := d.normalized().cross(side).normalized()
	_box(st, (a + b) * 0.5, d * 0.5, n.cross(d.normalized()) * 0.045, n * 0.006, c)
	if ratchet:
		var m := a.lerp(b, 0.72)
		_box(st, m, d.normalized() * 0.13, n.cross(d.normalized()) * 0.06, n * 0.035, _k(DARK, K_STRAP))

## Impression sur une surface : quad subdivise dont chaque point est calcule par surf(x, y)
## (x, y de -0,5 a 0,5, y vers le haut). base = teinte du support, word = mot seul,
## mode : 0 vinyle, -1 toile, -2 pochoir (le fond n'est pas dessine, pour l'acier).
static func _logo_patch(st: SurfaceTool, surf: Callable, nx: int, ny: int, base: Color, word := false, mode := 0.0) -> void:
	var c := _k(base, K_LOGO)
	var P: Array = []
	var U: Array = []
	var U2: Array = []
	var C: Array = []
	for i in nx + 1:
		var row := PackedVector3Array()
		var uv := PackedVector2Array()
		for j in ny + 1:
			var x := float(i) / nx
			var y := float(j) / ny
			row.append(surf.call(x - 0.5, y - 0.5))
			uv.append(Vector2(x, 1.0 - y))
		P.append(row)
		U.append(uv)
		U2.append(Vector2(1.0 if word else 0.0, mode))
		C.append(c)
	# l'exterieur est a x cross y
	_grid(st, P, U, U2, C, true)

static func _mi(mesh: ArrayMesh, mat: Material, v0: float, v1: float, wl: float, shadow: bool) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.visibility_range_begin = v0
	m.visibility_range_end = v1
	m.set_instance_shader_parameter("water_y", wl)
	if not shadow:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

static func _lods(root: Node3D, key: String, mk: Callable, mat: Material, wl: float) -> void:
	for l in 2:
		var id := "%s/%d" % [key, l]
		if not _cache.has(id):
			_cache[id] = mk.call(l)
		root.add_child(_mi(_cache[id], mat, 0.0 if l == 0 else NEAR, NEAR if l == 0 else FAR, wl, l == 0))

# --- Anneau gonflable --------------------------------------------------------------------

## Anneau : centre a l'origine, plan XY, on passe selon Z. r_in = rayon libre, tube = rayon du boudin.
static func ring_mesh(r_in: float, tube: float, scheme: String, lod: int) -> ArrayMesh:
	var st := _begin()
	var R := r_in + tube
	var n := 24
	var gore := TAU * R / n
	var main := {"bleu": _k(NIGHT, K_VINYL), "noir": _k(BLACK, K_VINYL), "argent": _k(SILVER, K_SILVER)}[scheme] as Color
	var cols: Array = [main]
	var logos := [0.25, 0.0, 0.5] if scheme != "argent" else [0.25]
	var path := func(s: float) -> Array:
		var a := TAU * s / n
		var e := Vector3(cos(a), sin(a), 0.0)
		return [e * R, Vector3(0, 0, 1), e, tube]
	_boudin(st, path, n, gore, 22 if lod == 0 else 10, cols, lod)
	# logos des deux cotes, lisibles a l'approche : toujours droits (haut du monde)
	var sz := tube * 1.75
	for q: float in logos:
		var a: float = TAU * q
		var c := Vector3(cos(a), sin(a), 0.0) * R
		for s: float in [1.0, -1.0]:
			var surf := func(x: float, y: float) -> Vector3:
				var p := c + Vector3(x * s, y, 0.0) * sz
				var rr := Vector2(p.x, p.y).length()
				var dr := rr - R
				var z := sqrt(maxf(pow(tube * 1.022, 2.0) - dr * dr, 0.0004))
				return Vector3(p.x, p.y, s * z)
			_logo_patch(st, surf, 10 if lod == 0 else 4, 10 if lod == 0 else 4, main, false, -2.0 if scheme == "argent" else 0.0)
	# deux filets rouges de part et d'autre du logo du haut
	for a: float in [PI * 0.5 - 0.21, PI * 0.5 + 0.21]:
		_band(st, a, R, tube, RED if scheme != "argent" else BLACK, 0.045)
	if lod == 0:
		# colliers de sangle sur le boudin, au droit des attaches, et valves
		for a: float in [0.42, -0.42, PI - 0.42, PI + 0.42]:
			_band(st, a, R, tube, DARK, 0.07)
		for a: float in [1.2, 4.0]:
			var e := Vector3(cos(a), sin(a), 0.0)
			_rod(st, e * (R + tube * 0.97), e * (R + tube * 1.08), 0.09, 12, _k(DARK, K_STRAP), 0.0, 0.07)
			_rod(st, e * (R + tube * 1.08), e * (R + tube * 1.081), 0.07, 12, _k(DARK, K_STRAP), 0.0, 0.0)
	return _end(st)

## Collier (sangle ou filet) autour du boudin d'un anneau.
static func _band(st: SurfaceTool, a: float, R: float, tube: float, col: Color, half: float) -> void:
	var e := Vector3(cos(a), sin(a), 0.0)
	var t := Vector3(-sin(a), cos(a), 0.0)
	var P: Array = []
	var U: Array = []
	var U2: Array = []
	for k: float in [-half, half]:
		var row := PackedVector3Array()
		var uv := PackedVector2Array()
		for j in 21:
			var th := TAU * j / 20.0
			row.append(e * R + t * k + (Vector3(0, 0, 1) * cos(th) + e * sin(th)) * (tube * 1.028))
			uv.append(Vector2(k, th * tube))
		P.append(row)
		U.append(uv)
		U2.append(Vector2.ZERO)
	_grid(st, P, U, U2, [_k(col, K_STRAP)])

# --- Pylone en treillis ------------------------------------------------------------------

## Pylone fixe : treillis carre, platines boulonnees, echelle cote exterieur (+X), pied evase
## plante au fond, tete noire avec projecteurs et feu. h = hauteur au-dessus de l'eau.
static func tower_mesh(h: float, lod: int) -> ArrayMesh:
	var st := _begin()
	var galva := Color(0.6, 0.6, 0.6, 0.0)
	var foot := _k(BLACK, 1.0)
	var mod := 1.2
	var y0 := 1.8                       # le treillis droit commence au-dessus du pied evase
	var nm := int(round((h - y0) / mod))
	var H := TOWER_HALF
	var cs := [Vector3(H, 0, H), Vector3(-H, 0, H), Vector3(-H, 0, -H), Vector3(H, 0, -H)]
	var s_ch := 10 if lod == 0 else 4
	var s_br := 6 if lod == 0 else 3
	for m in nm:
		var ya := y0 + m * mod
		var yb := ya + mod
		var top := nm - m
		var col := galva
		if top <= 2:
			col = _k(BLACK, 1.0)
		for i in 4:
			var a: Vector3 = cs[i]
			var b: Vector3 = cs[(i + 1) % 4]
			_rod(st, a + Vector3.UP * ya, a + Vector3.UP * yb, 0.062, s_ch, col, 0.25)
			_rod(st, a + Vector3.UP * yb, b + Vector3.UP * yb, 0.03, s_br, col, 0.45)
			# croix de Saint-Andre
			_rod(st, a + Vector3.UP * ya, b + Vector3.UP * yb, 0.024, s_br, col, 0.35)
			if lod == 0 or m % 2 == 0:
				_rod(st, b + Vector3.UP * ya, a + Vector3.UP * yb, 0.024, s_br, col, 0.35)
		if lod == 0:
			# goussets aux noeuds, platines boulonnees toutes les 3 mailles
			for i in 4:
				var a: Vector3 = cs[i]
				for ax: Vector3 in [Vector3(-signf(a.x), 0, 0), Vector3(0, 0, -signf(a.z))]:
					var nz := ax.cross(Vector3.UP)
					_box(st, a + Vector3.UP * yb + ax * 0.12, ax * 0.10, Vector3.UP * 0.09, nz * 0.006, col, 0.7)
				if m % 3 == 2:
					var c := a + Vector3.UP * yb
					for k: float in [-0.016, 0.016]:
						_box(st, c + Vector3.UP * k, Vector3.RIGHT * 0.125, Vector3.UP * 0.013, Vector3.BACK * 0.125, galva, 0.8)
					for q in 4:
						var o := Vector3(0.092 * (1 if q % 2 == 0 else -1), 0, 0.092 * (1 if q < 2 else -1))
						_rod(st, c + o - Vector3.UP * 0.055, c + o + Vector3.UP * 0.055, 0.015, 6, galva, 1.0)
	# pied evase : quatre jambes epaisses noires (zone de marnage) jusque sous l'eau
	for i in 4:
		var a: Vector3 = cs[i] + Vector3.UP * y0
		var f: Vector3 = cs[i] * 3.6 + Vector3.DOWN * 7.0
		_rod(st, f, a, 0.17, 14 if lod == 0 else 5, foot, 0.3, 0.10)
		var b: Vector3 = cs[(i + 1) % 4] + Vector3.UP * y0
		var g: Vector3 = cs[(i + 1) % 4] * 3.6 + Vector3.DOWN * 7.0
		_rod(st, a, b, 0.05, s_br, foot, 0.4)
		_rod(st, a.lerp(f, 0.30), b.lerp(g, 0.30), 0.055, s_br, foot, 0.5)
		_rod(st, a, b.lerp(g, 0.30), 0.04, s_br, foot, 0.4)
	var yt := y0 + nm * mod
	if lod == 0:
		# plateforme de tete : cadre, caillebotis, garde-corps, feu
		_box(st, Vector3(0, yt + 0.03, 0), Vector3.RIGHT * (H + 0.16), Vector3.UP * 0.03, Vector3.BACK * (H + 0.16), galva, 0.5)
		for i in 4:
			var a: Vector3 = cs[i] * 1.25 + Vector3.UP * yt
			var b: Vector3 = cs[(i + 1) % 4] * 1.25 + Vector3.UP * yt
			_rod(st, a, a + Vector3.UP * 0.95, 0.022, 6, galva, 0.2)
			for k: float in [0.5, 0.95]:
				_rod(st, a + Vector3.UP * k, b + Vector3.UP * k, 0.018, 6, galva, 0.1)
		# deux projecteurs de scene par face, sur etrier
		for z: float in [-1.0, 1.0]:
			for x: float in [-0.36, 0.36]:
				var c := Vector3(x, yt + 0.42, z * (H + 0.34))
				var f := Vector3(0, -0.45, z).normalized()
				var up := Vector3(0, 1, z * 0.45).normalized()
				_box(st, c, Vector3.RIGHT * 0.25, up * 0.19, f * 0.075, _k(BLACK, 1.0), 0.0)
				_box(st, c + f * 0.08, Vector3.RIGHT * 0.22, up * 0.16, f * 0.006, _k(STONE, 1.0), 0.0)
				_rod(st, c - f * 0.07, Vector3(x, yt + 0.06, z * (H + 0.1)), 0.025, 6, _k(BLACK, 1.0), 0.2)
		# echelle a crinoline simple
		for z: float in [-0.2, 0.2]:
			_rod(st, Vector3(H + 0.16, y0, z), Vector3(H + 0.16, yt + 0.9, z), 0.02, 6, galva, 0.1)
		for k in int((yt - y0) / 0.3):
			_rod(st, Vector3(H + 0.16, y0 + 0.3 * k + 0.15, -0.2), Vector3(H + 0.16, y0 + 0.3 * k + 0.15, 0.2), 0.013, 5, galva, 0.1)
	_rod(st, Vector3(0, yt, 0), Vector3(0, yt + 1.9, 0), 0.03, s_br, galva, 0.1)
	_rod(st, Vector3(0, yt + 1.9, 0), Vector3(0, yt + 2.14, 0), 0.085, 10 if lod == 0 else 5, _k(RED, 1.0))
	# haubans vers l'exterieur (+X), ridoirs, qui plongent vers les corps-morts
	for z: float in [-1.0, 1.0]:
		var a := Vector3(H, y0 + 0.72 * (yt - y0), z * H)
		var b := Vector3(9.5, -4.0, z * 5.5)
		_rod(st, a, b, 0.026 if lod == 0 else 0.045, 5 if lod == 0 else 3, galva)
		if lod == 0:
			var d := (b - a).normalized()
			_rod(st, a + d * 1.2, a + d * 1.75, 0.034, 8, galva, 0.6)
	return _end(st)

## Chariot coulissant : cadre a galets autour du pylone (qui suit la houle avec l'anneau) et bras
## vers l'anneau. Repere de l'anneau ; dx = distance de l'axe du pylone au centre.
static func carriage_steel(r_in: float, tube: float, dx: float, lod: int) -> ArrayMesh:
	var st := _begin()
	var galva := Color(0.6, 0.6, 0.6, 0.0)
	var h := TOWER_HALF + 0.17
	var out := r_in + 2.0 * tube
	for s: float in [-1.0, 1.0]:
		for y: float in [-1.5, 1.5]:
			var c := Vector3(s * dx, y, 0)
			var q := [Vector3(h, 0, h), Vector3(-h, 0, h), Vector3(-h, 0, -h), Vector3(h, 0, -h)]
			for i in 4:
				_rod(st, c + q[i], c + q[(i + 1) % 4], 0.05, 8 if lod == 0 else 4, _k(BLACK, 1.0), 0.3)
				if lod == 0:
					# galets
					var g: Vector3 = c + (q[i] as Vector3) * 0.93
					_rod(st, g - Vector3(0.0, 0.09, 0.0), g + Vector3(0.0, 0.09, 0.0), 0.075, 10, _k(DARK, 1.0))
		for z: float in [-h, h]:
			_rod(st, Vector3(s * (dx - h), -1.5, z), Vector3(s * (dx - h), 1.5, z), 0.045, 8 if lod == 0 else 4, _k(BLACK, 1.0), 0.2)
			_rod(st, Vector3(s * (dx + h), -1.5, z), Vector3(s * (dx + h), 1.5, z), 0.045, 8 if lod == 0 else 4, _k(BLACK, 1.0), 0.2)
			# bras triangule vers la selle de l'anneau
			var tip := Vector3(s * (out + 0.1), 0, 0)
			for y: float in [-1.5, 1.5]:
				_rod(st, Vector3(s * (dx - h), y, z), tip, 0.036, 8 if lod == 0 else 4, galva, 0.3)
		# selle : plaque cintree contre le boudin
		var R := r_in + tube
		for k in 4:
			var a := (k - 1.5) * 0.09
			var e := Vector3(s * cos(a), sin(a), 0.0)
			_box(st, e * (R + tube * 1.05), e * 0.02, Vector3(-e.y, e.x, 0) * 0.24, Vector3.BACK * 0.24, galva, 0.5)
	return _end(st)

static func carriage_straps(r_in: float, tube: float, dx: float, lod: int) -> ArrayMesh:
	var st := _begin()
	var R := r_in + tube
	var h := TOWER_HALF + 0.17
	for s: float in [-1.0, 1.0]:
		for q: float in [-1.0, 1.0]:
			var e := Vector3(s * cos(0.42), q * sin(0.42), 0.0) * (R + tube * 0.9)
			for z: float in [-1.0, 1.0]:
				_strap(st, Vector3(s * (dx - h), q * 1.5, z * h), e + Vector3(0, 0, z * tube * 0.4), Vector3.BACK, lod == 0)
	return _end(st)

## Anneau complet entre deux pylones : enfants "Fixe" (pylones) et "Mobile" (anneau + chariots).
## Le parcours deplace "Mobile" en hauteur ; origine de Mobile = centre de l'anneau.
static func ring(r_in: float, tube: float, scheme: String, h_tower: float, banner := false) -> Node3D:
	var root := Node3D.new()
	var dx := tower_dx(r_in, tube)
	var fix := Node3D.new()
	fix.name = "Fixe"
	root.add_child(fix)
	for s in 2:
		var t := Node3D.new()
		t.position.x = dx * (1.0 if s == 0 else -1.0)
		t.rotation.y = 0.0 if s == 0 else PI
		fix.add_child(t)
		_lods(t, "tower%.1f" % h_tower, func(l: int) -> ArrayMesh: return tower_mesh(h_tower, l), steel(), 0.0)
	if banner:
		_beam(fix, dx, h_tower)
	var mob := Node3D.new()
	mob.name = "Mobile"
	root.add_child(mob)
	var id := "%.1f_%.2f" % [r_in, tube]
	_lods(mob, "ring%s%s" % [scheme, id], func(l: int) -> ArrayMesh: return ring_mesh(r_in, tube, scheme, l), vinyl(), -100.0)
	_lods(mob, "car" + id, func(l: int) -> ArrayMesh: return carriage_steel(r_in, tube, dx, l), steel(), -100.0)
	_lods(mob, "str" + id, func(l: int) -> ArrayMesh: return carriage_straps(r_in, tube, dx, l), vinyl(), -100.0)
	return root

static func tower_dx(r_in: float, tube: float) -> float:
	return r_in + 2.0 * tube + 2.1

# --- Portique : poutre en treillis et banderole --------------------------------------------

static func beam_mesh(dx: float, lod: int) -> ArrayMesh:
	var st := _begin()
	var galva := Color(0.6, 0.6, 0.6, 0.0)
	var q := 0.36
	var cs := [Vector3(0, q, q), Vector3(0, -q, q), Vector3(0, -q, -q), Vector3(0, q, -q)]
	var L := 2.0 * dx
	var n := int(round(L / 1.0))
	var s_br := 6 if lod == 0 else 3
	for i in 4:
		_rod(st, cs[i] + Vector3.LEFT * dx, cs[i] + Vector3.RIGHT * dx, 0.05, 8 if lod == 0 else 4, galva, 0.2)
	for m in n:
		var xa := -dx + L * m / n
		var xb := -dx + L * (m + 1) / n
		for i in 4:
			var a: Vector3 = cs[i]
			var b: Vector3 = cs[(i + 1) % 4]
			if m % 2 == 0:
				_rod(st, a + Vector3.RIGHT * xa, b + Vector3.RIGHT * xb, 0.022, s_br, galva, 0.35)
			else:
				_rod(st, b + Vector3.RIGHT * xa, a + Vector3.RIGHT * xb, 0.022, s_br, galva, 0.35)
			if lod == 0:
				_rod(st, a + Vector3.RIGHT * xb, b + Vector3.RIGHT * xb, 0.022, s_br, galva, 0.35)
	return _end(st)

## Banderole tendue sous la poutre : bleu nuit, TIDE BULL en blanc, filet rouge en bas ; deux faces.
static func banner_mesh(w: float, h: float, lod: int) -> ArrayMesh:
	var st := _begin()
	var fold := func(x: float, y: float, s: float) -> float: return s * (0.012 + 0.03 * sin(x * 2.1) * (0.5 - y / h))
	for s: float in [1.0, -1.0]:
		for part: Array in [[-0.5, 0.5, NIGHT, 0.0], [-0.5, -0.45, RED, 0.004]]:
			var P: Array = []
			var U: Array = []
			var U2: Array = []
			var C: Array = []
			var nx := 24 if lod == 0 else 4
			for i in nx + 1:
				var x := lerpf(-w * 0.5, w * 0.5, float(i) / nx)
				var row := PackedVector3Array()
				var uv := PackedVector2Array()
				for j in 5:
					var y := lerpf(part[0], part[1], j / 4.0) * h
					row.append(Vector3(x * s, y, fold.call(x, y, s) + s * float(part[3])))
					uv.append(Vector2(x, y))
				P.append(row)
				U.append(uv)
				U2.append(Vector2(0.0, -1.0))
				C.append(_k(part[2], K_VINYL))
			_grid(st, P, U, U2, C, true)
		var hw := minf(h * 0.62, w * 0.82 / WORD)
		var surf := func(x: float, y: float) -> Vector3:
			var px := x * hw * WORD
			var py := y * hw + h * 0.03
			return Vector3(px * s, py, fold.call(px, py, s) + 0.006 * s)
		_logo_patch(st, surf, 16 if lod == 0 else 4, 4, NIGHT, true, -1.0)
	# ourlets et sandows
	for y: float in [-0.5, 0.5]:
		_rod(st, Vector3(-w * 0.5, y * h, 0), Vector3(w * 0.5, y * h, 0), 0.03, 6, _k(DARK, K_STRAP))
	for i in 9:
		var x := lerpf(-w * 0.48, w * 0.48, i / 8.0)
		_rod(st, Vector3(x, h * 0.5, 0), Vector3(x, h * 0.5 + 0.34, 0), 0.014, 4, _k(DARK, K_STRAP))
	return _end(st)

static func _beam(root: Node3D, dx: float, h_tower: float) -> void:
	var y := beam_y(h_tower)
	var b := Node3D.new()
	b.position.y = y
	root.add_child(b)
	_lods(b, "beam%.1f" % dx, func(l: int) -> ArrayMesh: return beam_mesh(dx, l), steel(), -100.0)
	var t := Node3D.new()
	t.position.y = y - 0.36 - 0.34 - 1.2
	root.add_child(t)
	var w := 2.0 * dx - 2.4
	_lods(t, "ban%.1f" % w, func(l: int) -> ArrayMesh: return banner_mesh(w, 2.4, l), vinyl(), -100.0)

## Altitude de l'axe de la poutre (dans la tete du pylone).
static func beam_y(h_tower: float) -> float:
	return 1.8 + round((h_tower - 1.8) / 1.2) * 1.2 - 0.9

## Portique seul (sans anneau) : deux pylones, poutre, banderole.
static func gantry(half: float, h_tower: float) -> Node3D:
	var root := Node3D.new()
	for s in 2:
		var t := Node3D.new()
		t.position.x = half * (1.0 if s == 0 else -1.0)
		t.rotation.y = 0.0 if s == 0 else PI
		root.add_child(t)
		_lods(t, "tower%.1f" % h_tower, func(l: int) -> ArrayMesh: return tower_mesh(h_tower, l), steel(), 0.0)
	_beam(root, half, h_tower)
	return root

# --- Tremplins ------------------------------------------------------------------------------

## Tremplin flottant : pont antiderapant sur une charpente en treillis portee par des flotteurs.
## Origine = milieu de la LEVRE a la flottaison, on monte vers -Z, pied a z = +L.
## ramp_mesh = pont et toile du dos ; ramp_steel = charpente.
static func ramp_mesh(L: float, W: float, H: float, lod: int) -> ArrayMesh:
	var st := _begin()
	var nu := 26 if lod == 0 else 8
	for side in 2:                          # dessus, puis dessous (on voit a travers la charpente)
		var P: Array = []
		var U: Array = []
		var U2: Array = []
		var C: Array = []
		for i in nu + 1:
			var u := L * float(i) / nu
			var row := PackedVector3Array()
			var uv := PackedVector2Array()
			for j in 5:
				var x := lerpf(-W * 0.5, W * 0.5, j / 4.0)
				row.append(Vector3(x, Deck.prof(u, L, H) - 0.09 * side, L - u))
				# bords du pont a |v| = 1 ; au-dessous, pas de marquage
				uv.append(Vector2(u, x))
			P.append(row)
			U.append(uv)
			U2.append(Vector2((L - u) if side == 0 else 99.0, -W * 0.5))
			C.append(_k(BLACK, K_DECK))
		_grid(st, P, U, U2, C, side == 1)
	# toile tendue sous la levre
	var y0 := 0.32
	var y1 := H - 0.16
	var hb := y1 - y0
	for s: float in [-1.0, 1.0]:
		var P: Array = []
		var U: Array = []
		var U2: Array = []
		var C: Array = []
		for i in 9:
			var x := lerpf(-W * 0.5 + 0.12, W * 0.5 - 0.12, i / 8.0)
			var row := PackedVector3Array()
			var uv := PackedVector2Array()
			for j in 3:
				row.append(Vector3(x, y0 + hb * j * 0.5, -0.10 + s * 0.004))
				uv.append(Vector2(x, y0 + hb * j * 0.5))
			P.append(row)
			U.append(uv)
			U2.append(Vector2(0.0, -1.0))
			C.append(_k(NIGHT, K_VINYL))
		_grid(st, P, U, U2, C, s > 0.0)
	var hw := minf(hb * 0.62, (W - 0.8) / WORD)
	var surf := func(x: float, y: float) -> Vector3: return Vector3(-x * hw * WORD, y0 + hb * 0.5 + y * hw, -0.112)
	_logo_patch(st, surf, 2, 2, NIGHT, true, -1.0)
	return _end(st)

static func ramp_steel(L: float, W: float, H: float, lod: int) -> ArrayMesh:
	var st := _begin()
	var near := lod == 0
	var blk := _k(BLACK, 1.0)
	var sd := 10 if near else 4
	var sb := 6 if near else 3
	var ub := L * sqrt((0.55 - Deck.TOE) / (H - Deck.TOE))    # la ou le pont passe a 0,55 m
	var yb := 0.22
	var nf := 3 if W < 6.0 else 4
	var n := maxi(3, int(round((L - ub) / 1.35)))
	var top := func(x: float, u: float) -> Vector3: return Vector3(x, Deck.prof(u, L, H) - 0.16, L - u)
	for k in nf:
		var x := lerpf(-W * 0.5 + 0.1, W * 0.5 - 0.1, float(k) / (nf - 1))
		var edge := k == 0 or k == nf - 1
		# membrure basse, membrure haute qui suit le pont, montants et diagonales
		_rod(st, Vector3(x, yb, 0.05), Vector3(x, yb, L - ub), 0.055, sd, GALVA, 0.2)
		for i in n:
			var ua := lerpf(ub, L - 0.05, float(i) / n)
			var uc := lerpf(ub, L - 0.05, float(i + 1) / n)
			var a: Vector3 = top.call(x, ua)
			var b: Vector3 = top.call(x, uc)
			_rod(st, a, b, 0.055, sd, GALVA, 0.2)
			_rod(st, Vector3(x, yb, L - uc), b, 0.04, sb, GALVA, 0.4)
			if near or edge:
				_rod(st, Vector3(x, yb, L - ua), b, 0.032, sb, GALVA, 0.4)
			if near and edge:
				_box(st, b + Vector3(0, -0.02, 0), Vector3(0.008, 0, 0), Vector3(0, 0.12, 0), Vector3(0, 0, 0.14), GALVA, 0.7)
			if k == 0:
				# traverses sous le pont et entre les flotteurs
				_rod(st, b, top.call(-x, uc), 0.045, sb, GALVA, 0.3)
				_rod(st, Vector3(x, yb, L - uc), Vector3(-x, yb, L - uc), 0.04, sb, GALVA, 0.3)
		# flotteurs noirs
		var fl := Vector3(x, -0.12, 0.35)
		var fe := Vector3(x, -0.12, L - ub * 0.75)
		_rod(st, fl, fe, 0.34, 18 if near else 7, blk, 0.1)
		_cap(st, fl, Vector3.FORWARD, 0.34, blk, near)
		_cap(st, fe, Vector3.BACK, 0.34, blk, near)
		if near:
			for z: float in [0.9, (L - ub) * 0.5, L - ub - 0.3]:
				_box(st, Vector3(x, 0.02, z), Vector3(0.37, 0, 0), Vector3(0, 0.36, 0), Vector3(0, 0, 0.035), GALVA, 0.6)
	# contreventement du dos
	for k in nf - 1:
		var xa := lerpf(-W * 0.5 + 0.1, W * 0.5 - 0.1, float(k) / (nf - 1))
		var xb := lerpf(-W * 0.5 + 0.1, W * 0.5 - 0.1, float(k + 1) / (nf - 1))
		_rod(st, Vector3(xa, yb, 0.05), Vector3(xb, H - 0.16, 0.05), 0.03, sb, GALVA, 0.4)
	# rives du pont et nez de levre, en tube clair
	var ne := 20 if near else 7
	for s: float in [-1.0, 1.0]:
		for i in ne:
			var ua := L * i / ne
			var uc := L * (i + 1) / ne
			_rod(st, Vector3(s * W * 0.5, Deck.prof(ua, L, H) - 0.045, L - ua), Vector3(s * W * 0.5, Deck.prof(uc, L, H) - 0.045, L - uc), 0.075, sd, GALVA, 0.0)
	_rod(st, Vector3(-W * 0.5 - 0.07, H - 0.045, 0), Vector3(W * 0.5 + 0.07, H - 0.045, 0), 0.08, sd, GALVA, 0.0)
	if near:
		for s: float in [-1.0, 1.0]:
			for z: float in [0.6, L * 0.55]:
				_rod(st, Vector3(s * W * 0.5, 0.15, z), Vector3(s * (W * 0.5 + 2.2), -2.6, z), 0.026, 6, blk)
	return _end(st)

## Demi-sphere aplatie au bout d'un boudin.
static func _cap(st: SurfaceTool, c: Vector3, d: Vector3, r: float, col: Color, near: bool, flat := 0.6) -> void:
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := d.cross(u)
	var n := 6 if near else 2
	var seg := 18 if near else 8
	var P: Array = []
	var U: Array = []
	var U2: Array = []
	var C: Array = []
	for i in n + 1:
		var a := PI * 0.5 * i / n
		var row := PackedVector3Array()
		var uv := PackedVector2Array()
		for j in seg + 1:
			var th := TAU * j / seg
			row.append(c + d * (sin(a) * r * flat) + (u * cos(th) + w * sin(th)) * maxf(cos(a), 0.002) * r)
			uv.append(Vector2(a * r, th * r))
		P.append(row)
		U.append(uv)
		U2.append(Vector2.ZERO)
		C.append(col)
	_grid(st, P, U, U2, C)





static func ramp(L: float, W: float, H: float) -> Node3D:
	var root := Node3D.new()
	var id := "ramp%.1f_%.1f_%.1f" % [L, W, H]
	_lods(root, id, func(l: int) -> ArrayMesh: return ramp_mesh(L, W, H, l), vinyl(), -100.0)
	_lods(root, id + "s", func(l: int) -> ArrayMesh: return ramp_steel(L, W, H, l), steel(), 0.0)
	return root

# --- Muret, balise d'entree, conteneur ------------------------------------------------------

## Muret : boudin gris clair couche en travers (selon X), TIDE BULL en noir, une perche a chaque bout.
## Origine a la flottaison, dessus a wall_top(r).
static func wall_mesh(W: float, r: float, lod: int) -> ArrayMesh:
	var st := _begin()
	var near := lod == 0
	var n := int(round(W / 1.6))
	var gore := W / n
	var y := wall_top(r) - r
	var col := _k(STONE, K_VINYL)
	var path := func(s: float) -> Array:
		return [Vector3(-W * 0.5 + s * gore, y, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), r]
	_boudin(st, path, n, gore, 20 if near else 8, [col], lod)
	for s: float in [-1.0, 1.0]:
		_cap(st, Vector3(s * W * 0.5, y, 0), Vector3(s, 0, 0), r, col, near, 0.8)
		var tx := s * (W * 0.5 + 0.55)
		_pole(st, Vector3(tx, -0.45, 0), near)
		if near:
			_rod(st, Vector3(tx, 0.0, 0), Vector3(tx + s * 1.8, -2.4, 0), 0.024, 6, _k(DARK, K_STRAP))
	# le mot sur les deux faces
	for s: float in [1.0, -1.0]:
		var sz := r * 0.62
		var surf := func(a: float, b: float) -> Vector3:
			var th := b * sz / r + 0.42
			return Vector3(a * sz * WORD * s, y + sin(th) * r * 1.03, s * cos(th) * r * 1.03)
		_logo_patch(st, surf, 6 if near else 2, 6 if near else 3, STONE, true)
	return _end(st)

static func wall_top(r: float) -> float:
	return 2.0 * r - 0.30

## Perche de balisage : mat noir fin, bande rouge, petit flotteur (bouts des murets, entree des rampes).
static func _pole(st: SurfaceTool, base: Vector3, near: bool) -> void:
	var sd := 12 if near else 5
	var blk := _k(BLACK, K_STRAP)
	_rod(st, base, base + Vector3.UP * 0.75, 0.26, sd + 4, blk, 0.0, 0.2)
	_cap(st, base + Vector3.UP * 0.75, Vector3.UP, 0.2, blk, near, 0.35)
	_rod(st, base + Vector3.UP * 0.75, base + Vector3.UP * 3.0, 0.055, sd, blk)
	_rod(st, base + Vector3.UP * 2.45, base + Vector3.UP * 2.8, 0.075, sd, _k(RED, K_STRAP))
	_cap(st, base + Vector3.UP * 3.0, Vector3.UP, 0.055, blk, near)

static func wall(W := 8.0, r := 0.58) -> Node3D:
	var root := Node3D.new()
	_lods(root, "wall%.1f_%.2f" % [W, r], func(l: int) -> ArrayMesh: return wall_mesh(W, r, l), vinyl(), 0.0)
	return root

static func pole() -> Node3D:
	var root := Node3D.new()
	_lods(root, "pole", func(l: int) -> ArrayMesh:
		var st := _begin()
		_pole(st, Vector3(0, -0.45, 0), l == 0)
		return _end(st), vinyl(), 0.0)
	return root

## Conteneur maritime 20 pieds a demi coule (axe X) : tole ondulee, montants, coins ISO, portes a
## cremones d'un cote, TIDE BULL au pochoir. Origine a la flottaison, dessus a box_top().
const BOX_L := 6.06
const BOX_W := 2.44
const BOX_H := 2.59
static func box_mesh(lod: int) -> ArrayMesh:
	var st := _begin()
	var near := lod == 0
	var c := _k(OXIDE, 1.0)
	var y1 := box_top()
	var y0 := y1 - BOX_H
	var hx := BOX_L * 0.5
	var hz := BOX_W * 0.5
	# toles ondulees : flancs, toit, fond avant ; profil trapezoidal au pas de 0,28 m
	var wave := func(k: int) -> float: return 0.0 if (k % 4) < 2 else -0.04
	for f in 4:
		var lenf := 2.0 * (hz if f == 3 else hx) - 0.24
		var nk := int(round(lenf / 0.07)) if near else 1
		var P: Array = []
		var U: Array = []
		var U2: Array = []
		var C: Array = []
		for k in nk + 1:
			var a := -lenf * 0.5 + lenf * k / nk
			var w: float = wave.call(k) if near else -0.02
			var row := PackedVector3Array()
			var uv := PackedVector2Array()
			for j in 4:
				var v := j / 3.0
				match f:
					0: row.append(Vector3(a, lerpf(y0, y1, v), hz - 0.02 + w))
					1: row.append(Vector3(-a, lerpf(y0, y1, v), -hz + 0.02 - w))
					2: row.append(Vector3(a, y1 - 0.02 + w * 0.6, lerpf(hz, -hz, v)))
					3: row.append(Vector3(-hx + 0.02 - w, lerpf(y0, y1, v), a))
				uv.append(Vector2(a, v * BOX_H))
			P.append(row)
			U.append(uv)
			U2.append(Vector2(0.25, 0.0))
			C.append(c)
		st.set_smooth_group(-1)
		_grid(st, P, U, U2, C, true)
		st.set_smooth_group(0)
	# ossature et coins
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(st, Vector3(sx * (hx - 0.07), (y0 + y1) * 0.5, sz * (hz - 0.07)), Vector3(0.08, 0, 0), Vector3(0, BOX_H * 0.5, 0), Vector3(0, 0, 0.08), c, 0.5)
			if near:
				_box(st, Vector3(sx * (hx - 0.08), y1 - 0.05, sz * (hz - 0.08)), Vector3(0.1, 0, 0), Vector3(0, 0.07, 0), Vector3(0, 0, 0.1), c, 0.9)
	for sz: float in [-1.0, 1.0]:
		_box(st, Vector3(0, y1 - 0.04, sz * (hz - 0.04)), Vector3(hx, 0, 0), Vector3(0, 0.05, 0), Vector3(0, 0, 0.05), c, 0.5)
	for sx: float in [-1.0, 1.0]:
		_box(st, Vector3(sx * (hx - 0.05), y1 - 0.05, 0), Vector3(0.06, 0, 0), Vector3(0, 0.06, 0), Vector3(0, 0, hz), c, 0.5)
	# portes (+X) : deux vantaux, joint, quatre cremones
	for sz: float in [-1.0, 1.0]:
		_box(st, Vector3(hx - 0.06, (y0 + y1) * 0.5, sz * hz * 0.46), Vector3(0.03, 0, 0), Vector3(0, BOX_H * 0.5 - 0.1, 0), Vector3(0, 0, hz * 0.44), c, 0.3)
		if near:
			for z: float in [0.3, 0.75]:
				_rod(st, Vector3(hx + 0.01, y0 + 0.1, sz * z), Vector3(hx + 0.01, y1 - 0.1, sz * z), 0.022, 8, GALVA, 0.5)
				_box(st, Vector3(hx + 0.03, y1 - 0.95, sz * z), Vector3(0.015, 0, 0), Vector3(0, 0.03, 0), Vector3(0, 0, 0.16), GALVA, 0.6)
	return _end(st)

## Marquage au pochoir des deux flancs.
static func box_print(_lod: int) -> ArrayMesh:
	var st := _begin()
	var h := 0.62
	for s: float in [1.0, -1.0]:
		var surf := func(a: float, b: float) -> Vector3: return Vector3(a * h * WORD * s, box_top() - 0.72 + b * h, s * (BOX_W * 0.5 - 0.014))
		_logo_patch(st, surf, 1, 1, OXIDE, true, -2.0)
	return _end(st)

static func box_top() -> float:
	return 1.5

static func box() -> Node3D:
	var root := Node3D.new()
	_lods(root, "box", box_mesh, steel(), 0.0)
	_lods(root, "boxp", box_print, vinyl(), -100.0)
	return root

## Triangles d'un noeud, par niveau de detail (controle du budget).
static func tris(root: Node) -> Vector2i:
	var out := Vector2i.ZERO
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var c := 0
		for s in m.mesh.get_surface_count():
			c += (m.mesh as ArrayMesh).surface_get_array_index_len(s) / 3
		if m.visibility_range_begin < 1.0:
			out.x += c
		else:
			out.y += c
	return out
