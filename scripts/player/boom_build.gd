extends RefCounted
## Wishbone détaillé (remi 21 déc., d'après ses photos) : construit dans le repère du gréement (SailRig)
## et ajouté comme surface au maillage des espars. Une seule matière (shaders/boom.gdshader) ; la
## matière de chaque pièce est l'alpha de la couleur de sommet (voir le shader).
## Pièces : mousse continue d'un bras à l'autre par la tête (marque imprimée sur l'arrondi, hachures),
## accroche de mât noire (mâchoire, patin caoutchouc, corde qui fait le tour du mât, levier asymétrique
## au-dessus), jonctions tube externe / tube interne (embout, collier nervuré, levier, bouton),
## tube interne d'extension qui coulisse dans les bras (graduations 0-30, trous) et forme l'arrière,
## embout arrière (corps moulé, réa, taquet, vis) et palan de bordure jusqu'au point d'écoute.
## Pas de class_name : const BoomBuild = preload("res://scripts/player/boom_build.gd").

const SH := preload("res://shaders/boom.gdshader")
const BRAND := "KORRIG"   # marque du wishbone (texture assets/textures/boom/boom_logo.png)

const M_EXT := 0.05
const M_FOAM := 0.15
const M_PLAS := 0.35
const M_METAL := 0.45
const M_ROPE := 0.55
const M_RUBBER := 0.65
const M_WEB := 0.75

const R_FOAM := 0.0205     # rayon de la mousse
const R_EXT := 0.0135      # rayon du tube interne
const FOAM_END := 0.03     # la mousse s'arrête S_CLIP - FOAM_END
const COLLAR_L := 0.05     # longueur embout + collier (jusqu'à la sortie du tube interne)

static var _tex := {}


## Tableaux en cours de construction.
class MB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func add(p: Vector3, nn: Vector3, tg: Vector3, col: Color, a: Vector2, b: Vector2) -> int:
		v.append(p)
		n.append(nn)
		t.append_array([tg.x, tg.y, tg.z, 1.0])
		c.append(col)
		uv.append(a)
		uv2.append(b)
		return v.size() - 1

	## Triangle tourné vers l'extérieur (Godot : faces avant dans le sens horaire).
	func tri(a: int, b: int, cc: int) -> void:
		var g := (v[b] - v[a]).cross(v[cc] - v[a])
		if g.dot(n[a] + n[b] + n[cc]) > 0.0:
			idx.append_array([a, cc, b])
		else:
			idx.append_array([a, b, cc])

	func arrays() -> Array:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TANGENT] = t
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_INDEX] = idx
		return arr


static func _spe(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), 2.0 / e)


## Tube le long de `path` : demi-axes rx (côté « dehors ») et ry (côté « haut »), section superellipse
## d'exposant ex (2 = ellipse, 6 = presque carrée). up_ref = haut de la section ; out_ref choisit
## le côté « dehors » (sinon : à gauche du chemin vu de dessus). u2x = abscisse d'impression par point.
static func tube(mb: MB, path: PackedVector3Array, rx: PackedFloat32Array, ry: PackedFloat32Array,
		col: Color, sides: int = 12, up_ref: Vector3 = Vector3.UP, ex: float = 2.0,
		u2x: PackedFloat32Array = PackedFloat32Array(), out_ref: Vector3 = Vector3.ZERO,
		cap0: bool = false, cap1: bool = false) -> void:
	var np := path.size()
	if np < 2:
		return
	var base := mb.v.size()
	var L := 0.0
	var rings: Array[PackedInt32Array] = []
	var frames: Array = []
	for i in np:
		var tg: Vector3
		if i == 0:
			tg = path[1] - path[0]
		elif i == np - 1:
			tg = path[i] - path[i - 1]
		else:
			tg = path[i + 1] - path[i - 1]
		tg = tg.normalized()
		if i > 0:
			L += path[i].distance_to(path[i - 1])
		var nu := up_ref - tg * up_ref.dot(tg)
		if nu.length_squared() < 1e-8:
			nu = Vector3.FORWARD - tg * Vector3.FORWARD.dot(tg)
		nu = nu.normalized()
		var o := nu.cross(tg)
		if out_ref != Vector3.ZERO and o.dot(out_ref) < 0.0:
			o = -o
		frames.append([tg, nu, o])
		var per := TAU * sqrt((rx[i] * rx[i] + ry[i] * ry[i]) * 0.5)
		var ring := PackedInt32Array()
		for j in sides + 1:
			var f := float(j) / sides
			var th := TAU * f
			var cy := cos(th)
			var sx := sin(th)
			var p := path[i] + nu * (ry[i] * _spe(cy, ex)) + o * (rx[i] * _spe(sx, ex))
			# normale : gradient de la superellipse
			var gy := signf(cy) * pow(absf(cy), maxf(2.0 - 2.0 / ex, 0.0)) / maxf(ry[i], 1e-5)
			var gx := signf(sx) * pow(absf(sx), maxf(2.0 - 2.0 / ex, 0.0)) / maxf(rx[i], 1e-5)
			var nn := (nu * gy + o * gx)
			if nn.length_squared() < 1e-10:
				nn = nu * cy + o * sx
			nn = nn.normalized()
			var x2 := u2x[i] if u2x.size() == np else L
			ring.append(mb.add(p, nn, tg, col, Vector2(L, f * per), Vector2(x2, f)))
		rings.append(ring)
	for i in np - 1:
		for j in sides:
			var a := rings[i][j]
			var b := rings[i][j + 1]
			var c := rings[i + 1][j]
			var d := rings[i + 1][j + 1]
			mb.tri(a, c, b)
			mb.tri(b, c, d)
	for k in 2:
		if (k == 0 and not cap0) or (k == 1 and not cap1):
			continue
		var i := 0 if k == 0 else np - 1
		var tg: Vector3 = frames[i][0] * (-1.0 if k == 0 else 1.0)
		var ctr := mb.add(path[i], tg, frames[i][2], col, Vector2(0, 0), Vector2(u2x[i] if u2x.size() == np else 0.0, 0.0))
		var ring2 := PackedInt32Array()
		for j in sides + 1:
			var q := rings[i][j]
			ring2.append(mb.add(mb.v[q], tg, frames[i][2], col, (mb.v[q] - path[i]).dot(frames[i][2]) * Vector2(1, 0) + (mb.v[q] - path[i]).dot(frames[i][1]) * Vector2(0, 1), mb.uv2[q]))
		for j in sides:
			mb.tri(ctr, ring2[j], ring2[j + 1])


## Pièce droite : de a à b, section constante ou profil (liste de Vector3(f, rx, ry), f de 0 à 1).
static func piece(mb: MB, a: Vector3, b: Vector3, prof: Array, col: Color, sides: int = 12,
		up_ref: Vector3 = Vector3.UP, ex: float = 2.0, out_ref: Vector3 = Vector3.ZERO, caps: bool = true) -> void:
	var p := PackedVector3Array()
	var rx := PackedFloat32Array()
	var ry := PackedFloat32Array()
	for q: Vector3 in prof:
		p.append(a.lerp(b, q.x))
		rx.append(q.y)
		ry.append(q.z)
	tube(mb, p, rx, ry, col, sides, up_ref, ex, PackedFloat32Array(), out_ref, caps, caps)


static func _bez(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t


static func _col(c: Color, m: float) -> Color:
	return Color(c.r, c.g, c.b, m)


# ---------------------------------------------------------------------------
# Géométrie
# ---------------------------------------------------------------------------

## Ajoute le wishbone au maillage `mesh` (surface en plus) et renvoie sa matière.
static func add_surface(mesh: ArrayMesh, made: Array) -> ShaderMaterial:
	var info: Dictionary = made[1]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0])
	var mat := material()
	mat.set_shader_parameter("hatch_x0", info.foam_len - 0.2)
	mat.set_shader_parameter("hatch_x1", info.foam_len - 0.025)
	mat.set_shader_parameter("logo_x0", info.logo_x0)
	mat.set_shader_parameter("logo_len", info.logo_len)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mat


## Tableaux du wishbone et cotes pour le shader : ne dépendent que de la forme du gréement, donc partageables.
static func make(rig) -> Array:
	var mb := MB.new()
	var info := _build(mb, rig)
	return [mb.arrays(), info]


static func _t(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var path := "res://assets/textures/" + name
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	else:
		push_warning("BoomBuild: texture absente " + path)
	_tex[name] = t
	return t


static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("carbon_c", _t("carbon/carbon_color.jpg"))
	m.set_shader_parameter("carbon_n", _t("carbon/carbon_normalgl.jpg"))
	for k in ["neo", "plastic", "steel"]:
		m.set_shader_parameter(k + "_c", _t("harness/%s_c.jpg" % k))
		m.set_shader_parameter(k + "_n", _t("harness/%s_n.jpg" % k))
	m.set_shader_parameter("rope_c", _t("boom/rope_c.jpg"))
	m.set_shader_parameter("rope_n", _t("boom/rope_n.jpg"))
	m.set_shader_parameter("logo_tex", _t("boom/boom_logo.png"))
	m.set_shader_parameter("digits_tex", _t("boom/boom_digits.png"))
	m.set_shader_parameter("foam_circ", TAU * R_FOAM)
	m.set_shader_parameter("ext_circ", TAU * R_EXT)
	return m


## Couleurs CUSTOM : mousse (boom_grip), impressions (boom_print), laque du tube interne (boom), modèle.
static func paint(m: ShaderMaterial, design: Dictionary, model: int, color_of: Callable, carbon_key: String) -> void:
	if m == null:
		return
	m.set_shader_parameter("grip_col", color_of.call(design.get("boom_grip", "141619")))
	m.set_shader_parameter("print_col", color_of.call(design.get("boom_print", "e9e9e4")))
	var b = design.get("boom", carbon_key)
	m.set_shader_parameter("ext_paint", color_of.call(b))
	m.set_shader_parameter("ext_paint_k", 0.0 if str(b) == carbon_key else 1.0)
	m.set_shader_parameter("ext_alu", 1.0 if model == 0 else 0.0)


static func _build(mb: MB, rig) -> Dictionary:
	var se: float = rig.boom_end_s()
	var bh: float = rig.BOOM_H
	var zm: float = rig.mast_z(bh)
	var rm: float = rig.mast_r(bh)
	var s_clip: float = rig.S_CLIP
	var colors: Dictionary = rig._boom_colors()
	var black := Color(0.035, 0.035, 0.04)
	var steel := Color(0.78, 0.79, 0.8)

	# ---- mousse : bras -1 (de la jonction vers la tête), tête arrondie, bras +1
	var sf := s_clip - FOAM_END
	var fp := PackedVector3Array()
	var fr := PackedFloat32Array()
	var n_arm := 44
	for i in n_arm + 1:
		var s := lerpf(sf, 0.05, float(i) / n_arm)
		fp.append(rig.boom_point(s, -1.0))
	var hl: Vector3 = rig.boom_point(0.05, -1.0)
	var hr: Vector3 = rig.boom_point(0.05, 1.0)
	var dl: Vector3 = (hl - rig.boom_point(0.07, -1.0)).normalized()
	var dr: Vector3 = (hr - rig.boom_point(0.07, 1.0)).normalized()
	var hw := hr.x - hl.x
	var c1 := hl + dl * hw * 0.62
	var c2 := hr + dr * hw * 0.62
	var n_head := 28
	var mid_i := fp.size() - 1 + n_head / 2
	for i in range(1, n_head):
		fp.append(_bez(hl, c1, c2, hr, float(i) / n_head))
	for i in n_arm + 1:
		fp.append(rig.boom_point(lerpf(0.05, sf, float(i) / n_arm), 1.0))
	var cum := PackedFloat32Array([0.0])
	for i in range(1, fp.size()):
		cum.append(cum[i - 1] + fp[i].distance_to(fp[i - 1]))
	var u2 := PackedFloat32Array()
	for i in fp.size():
		u2.append(cum[i] - cum[mid_i])
		# petit renflement à l'entrée des poignées, mousse un peu plus épaisse dans la tête
		var e := 1.0 - smoothstep(0.0, 0.02, (cum[fp.size() - 1] - cum[mid_i]) - absf(u2[i]))
		fr.append(R_FOAM - 0.0012 * e)
	var head_front := fp[mid_i]
	tube(mb, fp, fr, fr, _col(black, M_FOAM), 18, Vector3.UP, 2.0, u2)
	var foam_len := cum[fp.size() - 1] - cum[mid_i]

	# ---- tube interne d'extension : rentre dans la mousse, ressort au collier, fait l'arrière
	# (parcouru du bras +1 vers le bras -1 : la face « extérieure » du tube est alors bien dehors)
	var s_in := s_clip - 0.06
	var s_out: float = s_clip - FOAM_END + COLLAR_L / rig._boom_len
	var ep := PackedVector3Array()
	var n_e := 22
	for i in n_e + 1:
		ep.append(rig.boom_point(lerpf(s_in, se, float(i) / n_e), 1.0))
	var pl: Vector3 = rig.boom_point(se, -1.0)
	var pr: Vector3 = rig.boom_point(se, 1.0)
	var bulge := Vector3(0.0, 0.0, rig.TAIL_BULGE)
	var n_t := 24
	for i in range(1, n_t):
		ep.append(_bez(pr, pr + bulge, pl + bulge, pl, float(i) / n_t))
	for i in n_e + 1:
		ep.append(rig.boom_point(lerpf(se, s_in, float(i) / n_e), -1.0))
	var ec := PackedFloat32Array([0.0])
	for i in range(1, ep.size()):
		ec.append(ec[i - 1] + ep[i].distance_to(ep[i - 1]))
	var etot := ec[ep.size() - 1]
	var d_out: float = (s_out - s_in) * rig._boom_len
	var eu := PackedFloat32Array()
	var er := PackedFloat32Array()
	for i in ep.size():
		var d := ec[i] - d_out if ec[i] < etot * 0.5 else (etot - ec[i]) - d_out
		# côté dans le signe, décalé de 1 m pour que d < 0 (dans le collier) garde son signe
		eu.append((d + 1.0) * (1.0 if ec[i] < etot * 0.5 else -1.0))
		er.append(R_EXT)
	var ext_c := _col(Color(0.04, 0.04, 0.045), M_EXT)
	tube(mb, ep, er, er, ext_c, 16, Vector3.UP, 2.0, eu)
	var tail_mid := ep[n_e + n_t / 2]

	# ---- jonctions tube externe / interne
	for sg: float in [1.0, -1.0]:
		_junction(mb, rig, sg, s_clip, colors, black, steel)

	# ---- accroche de mât
	_head(mb, rig, fp, cum, mid_i, zm, rm, bh, black, steel)

	# ---- embout arrière
	_tail_fitting(mb, rig, ep.slice(n_e - 3, n_e + n_t + 4), tail_mid, colors, black, steel)

	return {"foam_len": foam_len, "logo_x0": 0.175, "logo_len": 0.15}


## Transition tube externe / tube interne (remi 22 déc., photo) : gros collier moulé simple,
## sans levier ni bouton ; une fenêtre de clip sur l'extérieur, un liseré à la couleur du modèle.
static func _junction(mb: MB, rig, sg: float, s_clip: float, colors: Dictionary, black: Color, _steel: Color) -> void:
	var L: float = rig._boom_len
	var p0: Vector3 = rig.boom_point(s_clip - FOAM_END, sg)
	var p1: Vector3 = rig.boom_point(s_clip - FOAM_END + COLLAR_L / L, sg)
	var ax := (p1 - p0).normalized()
	var out := Vector3(sg, 0.0, 0.0)
	var at := func(d: float) -> Vector3: return p0 + ax * d
	var collar: Color = colors.collar
	var plas := _col(black, M_PLAS)
	piece(mb, at.call(-0.008), at.call(0.05), [Vector3(0.0, 0.0212, 0.0212), Vector3(0.1, 0.0235, 0.0235),
			Vector3(0.24, 0.0305, 0.0305), Vector3(0.74, 0.0315, 0.0315), Vector3(0.86, 0.029, 0.029),
			Vector3(0.95, 0.021, 0.021), Vector3(1.0, R_EXT + 0.0016, R_EXT + 0.0016)], plas, 24, Vector3.UP, 2.3, out, false)
	# liseré couleur du modèle, à la sortie du tube interne
	piece(mb, at.call(0.0385), at.call(0.0415), [Vector3(0.0, 0.0312, 0.0312), Vector3(1.0, 0.0305, 0.0305)],
			_col(Color(collar.r, collar.g, collar.b), M_PLAS), 24, Vector3.UP, 2.3, out, false)
	# fenêtre du clip (creux sombre) sur l'extérieur
	piece(mb, at.call(0.012) + out * 0.0292, at.call(0.032) + out * 0.0297, [Vector3(0.0, 0.0022, 0.0045), Vector3(0.15, 0.0028, 0.0065),
			Vector3(0.85, 0.0028, 0.0065), Vector3(1.0, 0.0022, 0.0045)], _col(Color(0.012, 0.012, 0.014), M_RUBBER), 10, Vector3.UP, 4.0, out, true)


## Accroche de mât (remi 22 déc., photos Gunsails) : le wishbone s'épaissit vers le milieu (manchons
## moulés), tronçon central épais plaqué contre le mât, levier asymétrique en C posé par-dessus,
## côté extérieur (devant), nez rond côté -X, ouvert vers +X ; coquille + patin autour du mât, corde derrière le mât.
static func _head(mb: MB, rig, fp: PackedVector3Array, cum: PackedFloat32Array, mid_i: int, zm: float, rm: float,
		bh: float, black: Color, steel: Color) -> void:
	var plas := _col(black, M_PLAS)
	var F := Vector3(0.0, 0.0, -1.0)   # vers l'avant (extérieur du wishbone)
	var at := func(u: float) -> Vector3:
		var t := cum[mid_i] + u
		var i := mid_i
		if u >= 0.0:
			while i < fp.size() - 2 and cum[i + 1] < t:
				i += 1
		else:
			while i > 0 and cum[i] > t:
				i -= 1
		var f := clampf((t - cum[i]) / maxf(cum[i + 1] - cum[i], 1e-6), 0.0, 1.0)
		return fp[i].lerp(fp[i + 1], f)
	# manchons + tronçon central : un seul tube moulé le long de la tête
	var BW := 0.056
	var sp := PackedVector3Array()
	var srx := PackedFloat32Array()
	var sry := PackedFloat32Array()
	var n := 72
	for i in n + 1:
		var u := lerpf(-0.17, 0.17, float(i) / n)
		var a := absf(u)
		var q: Vector3 = at.call(u)
		sp.append(q)
		var tap := smoothstep(0.17, BW + 0.012, a)
		var rx := lerpf(R_FOAM + 0.0012, 0.0268, pow(tap, 0.8))
		var ry := lerpf(R_FOAM + 0.0012, 0.0275, pow(tap, 0.8))
		var blk := 1.0 - smoothstep(BW - 0.002, BW + 0.006, a)
		srx.append(lerpf(rx, 0.0295, blk))
		sry.append(lerpf(ry, 0.036, blk))
	tube(mb, sp, srx, sry, plas, 22, Vector3.UP, 3.0, PackedFloat32Array(), F, true, true)
	var c0: Vector3 = at.call(0.0)
	# levier en C : bras haut, nez rond côté -X, bras bas ; articulé sur deux axes inox côté -X
	var LY := 0.041
	var u_l := -0.03
	var u_r := 0.058
	var lp := PackedVector3Array()
	var lrx := PackedFloat32Array()
	var lry := PackedFloat32Array()
	var add_l := func(u: float, y: float, k: float) -> void:
		var q: Vector3 = at.call(-u)
		lp.append(q + Vector3(0, y, 0) + F * 0.013)
		lrx.append(0.0085 * k)
		lry.append(0.023 * lerpf(0.75, 1.0, k))
	for i in 9:
		var f := float(i) / 8.0
		add_l.call(lerpf(u_l, u_r, f), LY, lerpf(0.7, 1.0, smoothstep(0.0, 0.3, f)))
	for i in range(1, 16):
		var a := PI * float(i) / 16.0
		add_l.call(u_r + sin(a) * LY, cos(a) * LY, 1.0)
	for i in 9:
		var f := float(i) / 8.0
		add_l.call(lerpf(u_r, u_l, f), -LY, lerpf(1.0, 0.7, smoothstep(0.7, 1.0, f)))
	tube(mb, lp, lrx, lry, plas, 14, F, 3.2, PackedFloat32Array(), Vector3.ZERO, true, true)
	# nez plein du levier (recouvre le bout du tronçon) + nervure de prise
	var nc: Vector3 = at.call(-(u_r + 0.004))
	piece(mb, nc + F * 0.012, nc + F * 0.037, [Vector3(0.0, LY, LY), Vector3(0.75, LY - 0.001, LY - 0.001),
			Vector3(1.0, LY - 0.008, LY - 0.008)], plas, 28, Vector3.UP, 2.3, Vector3.RIGHT, true)
	var tipc: Vector3 = at.call(-(u_r + LY - 0.004))
	piece(mb, tipc + Vector3(0, -0.024, 0) + F * 0.03, tipc + Vector3(0, 0.024, 0) + F * 0.03,
			[Vector3(0.0, 0.004, 0.005), Vector3(0.2, 0.006, 0.008), Vector3(0.8, 0.006, 0.008), Vector3(1.0, 0.004, 0.005)],
			plas, 10, F, 3.0, Vector3.RIGHT, true)
	# chapes des deux bras (axes inox retirés, remi 22 déc.)
	for sy: float in [1.0, -1.0]:
		var pv: Vector3 = at.call(-(u_l + 0.008))
		pv += Vector3(0, sy * LY, 0)
		piece(mb, pv + Vector3(0, -sy * 0.012, 0) + F * 0.004, pv + Vector3(0, sy * 0.004, 0) + F * 0.004,
				[Vector3(0, 0.013, 0.012), Vector3(1, 0.011, 0.01)], plas, 12, F, 3.0, Vector3.ZERO, true)
	# coquille en C autour du mât (ouverte vers l'arrière) et patin de couleur qui dépasse dessus/dessous.
	# Le mât est incliné/cintré à cette hauteur : la coquille est empilée en tranches qui suivent
	# mast_z(y) et mast_r(y) (pas de jeu d'un côté, pas de mât qui perce de l'autre).
	var jaw_k: float = (rig.mast_z(c0.y + 0.06) - rig.mast_z(c0.y - 0.06)) / 0.12
	var jaw := func(g0: float, g1: float, h: float, a0: float, a1: float, col: Color) -> void:
		var yc: float = c0.y + 0.001
		var zk: float = rig.mast_z(yc)
		var rk: float = rig.mast_r(yc)
		var p := PackedVector3Array()
		var rx := PackedFloat32Array()
		var ry := PackedFloat32Array()
		for i in 25:
			var a := lerpf(a0, a1, float(i) / 24.0)
			var r := rk + (g0 + g1) * 0.5
			p.append(Vector3(sin(a) * r, yc, zk - cos(a) * r))
			rx.append((g1 - g0) * 0.5)
			ry.append(h)
		var i0 := mb.v.size()
		tube(mb, p, rx, ry, col, 12, Vector3.UP, 5.0, PackedFloat32Array(), Vector3.ZERO, true, true)
		# cisaillement : la coquille suit l'inclinaison du mât (z = z + pente * (y - yc))
		for i in range(i0, mb.v.size()):
			var q := mb.v[i]
			mb.v[i] = Vector3(q.x, q.y, q.z + jaw_k * (q.y - yc))
			var nn := mb.n[i]
			mb.n[i] = Vector3(nn.x, nn.y - jaw_k * nn.z, nn.z).normalized()
	jaw.call(0.0035, 0.0125, 0.047, -2.05, 2.05, plas)
	jaw.call(0.0000, 0.0036, 0.06, -1.95, 1.95, _col(Color(0.72, 0.07, 0.05), M_RUBBER))
	# pontet moulé : relie le tronçon central de la tête à la coquille (plus de jour entre les deux)
	var zf: float = zm - rm - 0.006
	piece(mb, c0, Vector3(c0.x, c0.y, zf), [Vector3(0.0, 0.027, 0.034), Vector3(0.55, 0.0255, 0.038),
			Vector3(1.0, 0.0235, 0.047)], plas, 20, Vector3.UP, 3.0, Vector3.ZERO, true)
	# corde : deux tours derrière le mât, queue avec nœud
	var rope := _col(Color(0.88, 0.88, 0.85), M_ROPE)
	for k in 2:
		var yy := c0.y - 0.012 + 0.024 * k
		var p := PackedVector3Array()
		for i in 25:
			var a := lerpf(2.0, TAU - 2.0, float(i) / 24.0)
			p.append(Vector3(sin(a) * (rm + 0.0045), yy, zm - cos(a) * (rm + 0.0045)))
		var rr := PackedFloat32Array()
		rr.resize(p.size())
		rr.fill(0.0026)
		tube(mb, p, rr, rr, rope, 7, Vector3.UP, 2.0, PackedFloat32Array(), Vector3.ZERO, false, false)
	var a0 := 2.0
	var r0 := Vector3(sin(a0) * (rm + 0.0045), c0.y - 0.012, zm - cos(a0) * (rm + 0.0045))
	var kn := r0 + Vector3(0.005, -0.04, 0.0)
	var tp := PackedVector3Array([r0, r0 + Vector3(0.004, -0.015, 0.0), kn, kn + Vector3(0.003, -0.035, 0.002)])
	var tr := PackedFloat32Array([0.0026, 0.0026, 0.0026, 0.0024])
	tube(mb, tp, tr, tr, rope, 7, Vector3.FORWARD, 2.0, PackedFloat32Array(), Vector3.ZERO, false, true)
	piece(mb, kn + Vector3(0, 0.005, 0), kn - Vector3(0, 0.005, 0), [Vector3(0, 0.0035, 0.0035), Vector3(0.5, 0.0052, 0.0052),
			Vector3(1, 0.0034, 0.0034)], rope, 8, Vector3.FORWARD, 2.0, Vector3.ZERO, true)


## Arrière (remi 22 déc., photo) : pièce moulée qui emmanche les deux tubes et fait toute la courbe,
## nez central avec deux réas côte à côte, taquet à palette sur le dessus, boulon inox, semelle dessous.
static func _tail_fitting(mb: MB, rig, tp: PackedVector3Array, c: Vector3, colors: Dictionary, black: Color, steel: Color) -> void:
	var plas := _col(black, M_PLAS)
	var met := _col(steel, M_METAL)
	# coque moulée sur toute la courbe : lèvre aux deux entrées de tube, plus épaisse au centre
	var n := tp.size()
	var rx := PackedFloat32Array()
	var ry := PackedFloat32Array()
	for i in n:
		var f := float(i) / (n - 1)
		var e := minf(smoothstep(0.0, 0.07, f), smoothstep(1.0, 0.93, f))
		var mid := 1.0 - smoothstep(0.0, 0.3, absf(f - 0.5))
		rx.append(lerpf(R_EXT + 0.0035, 0.0205, e) + 0.0035 * mid)
		ry.append(lerpf(R_EXT + 0.0035, 0.0195, e) + 0.004 * mid)
	tube(mb, tp, rx, ry, plas, 20, Vector3.UP, 2.6, PackedFloat32Array(), Vector3.ZERO, true, true)
	for q: Vector3 in [tp[0], tp[n - 1]]:
		var d := (tp[1] - tp[0]).normalized() if q == tp[0] else (tp[n - 1] - tp[n - 2]).normalized()
		piece(mb, q - d * 0.004, q + d * 0.006, [Vector3(0, R_EXT + 0.006, R_EXT + 0.006), Vector3(1, R_EXT + 0.0062, R_EXT + 0.0062)],
				plas, 18, Vector3.UP, 2.0, Vector3.ZERO, false)
	var ctr := c + Vector3(0, 0.0, 0.002)
	# creux ovales moulés sur les flancs (comme la photo)
	for sx: float in [1.0, -1.0]:
		var fc := c + Vector3(sx * 0.062, 0.0, -0.014 + 0.0)
		piece(mb, fc + Vector3(-sx * 0.014, 0, 0.0245), fc + Vector3(sx * 0.014, 0, 0.0185), [Vector3(0, 0.002, 0.004),
				Vector3(0.2, 0.0026, 0.007), Vector3(0.8, 0.0026, 0.007), Vector3(1, 0.002, 0.004)],
				_col(Color(0.012, 0.012, 0.014), M_RUBBER), 10, Vector3.UP, 3.0, Vector3.BACK, true)
	# nez vers la voile : trois joues, deux réas, axe inox traversant
	var rc := c + Vector3(0, 0.0, -0.036)
	for x: float in [-0.0175, 0.0, 0.0175]:
		var jc := rc + Vector3(x, 0.0, 0.004)
		var w := 0.0028 if x != 0.0 else 0.002
		piece(mb, jc - Vector3(w, 0, 0), jc + Vector3(w, 0, 0), [Vector3(0, 0.024, 0.0185), Vector3(1, 0.024, 0.0185)],
				plas, 18, Vector3.UP, 2.5, Vector3.ZERO, true)
	for sx: float in [1.0, -1.0]:
		var sc := rc + Vector3(sx * 0.0087, 0, 0)
		piece(mb, sc - Vector3(0.0055, 0, 0), sc + Vector3(0.0055, 0, 0), [Vector3(0, 0.013, 0.013), Vector3(0.3, 0.0108, 0.0108),
				Vector3(0.7, 0.0108, 0.0108), Vector3(1, 0.013, 0.013)], _col(Color(0.62, 0.63, 0.65), M_METAL), 20, Vector3.UP, 2.0, Vector3.ZERO, true)
	piece(mb, rc - Vector3(0.0225, 0, 0), rc + Vector3(0.0225, 0, 0), [Vector3(0, 0.0045, 0.0045), Vector3(0.06, 0.0032, 0.0032),
			Vector3(0.94, 0.0032, 0.0032), Vector3(1, 0.0045, 0.0045)], met, 12, Vector3.UP, 2.0, Vector3.ZERO, true)
	# taquet : socle, deux mâchoires inox striées, palette plate par-dessus (vers la voile)
	var tq := ctr + Vector3(0.0, 0.0235, 0.0)
	piece(mb, tq - Vector3(0, 0.004, 0), tq + Vector3(0, 0.004, 0), [Vector3(0, 0.016, 0.02), Vector3(1, 0.014, 0.018)],
			plas, 14, Vector3.FORWARD, 4.0, Vector3.ZERO, true)
	for sx: float in [1.0, -1.0]:
		var jb := tq + Vector3(sx * 0.0058, 0.004, -0.004)
		piece(mb, jb, jb + Vector3(0, 0.008, 0), [Vector3(0, 0.0048, 0.0085), Vector3(1, 0.004, 0.0075)], met, 10, Vector3.FORWARD, 2.6, Vector3.ZERO, true)
	var pv := tq + Vector3(0, 0.0155, 0.012)
	piece(mb, pv + Vector3(0, -0.012, 0), pv, [Vector3(0, 0.006, 0.006), Vector3(1, 0.005, 0.005)], plas, 10, Vector3.FORWARD, 2.0, Vector3.ZERO, true)
	piece(mb, pv + Vector3(0, 0.0, 0.012), pv + Vector3(0, 0.004, -0.058), [Vector3(0, 0.011, 0.0035), Vector3(0.25, 0.019, 0.0038),
			Vector3(0.8, 0.0215, 0.0032), Vector3(1, 0.015, 0.002)], plas, 16, Vector3.UP, 3.2, Vector3.RIGHT, true)
	# semelle dessous avec trois passages de bout
	var bp := ctr + Vector3(0, -0.0255, -0.006)
	piece(mb, bp, bp - Vector3(0, 0.0045, 0), [Vector3(0, 0.03, 0.021), Vector3(1, 0.032, 0.023)], plas, 20, Vector3.FORWARD, 2.6, Vector3.ZERO, true)
	for x: float in [-0.016, 0.0, 0.016]:
		var hp := bp + Vector3(x, -0.0046, -0.004)
		piece(mb, hp, hp - Vector3(0, 0.0006, 0), [Vector3(0, 0.0042, 0.0042), Vector3(1, 0.0042, 0.0042)],
				_col(Color(0.01, 0.01, 0.012), M_RUBBER), 12, Vector3.FORWARD, 2.0, Vector3.ZERO, true)
	# PRO : palette rouge
	if rig.boom_model == 2:
		var lc: Color = colors.lever
		piece(mb, pv + Vector3(0, 0.0035, 0.004), pv + Vector3(0, 0.0072, -0.05), [Vector3(0, 0.008, 0.0012), Vector3(0.3, 0.015, 0.0012),
				Vector3(1, 0.012, 0.001)], _col(Color(lc.r, lc.g, lc.b), M_PLAS), 12, Vector3.UP, 3.0, Vector3.RIGHT, true)


## Point d'écoute (remi 22 déc.) : plus de poulie, le bout passe DANS l'œillet de la voile. Palan 2 brins :
## réa droit -> œillet (boucle à travers la toile) -> réa gauche, puis brin de réglage dans le taquet
## sous la palette, queue qui pend avec un nœud. Repère du gréement moins `org` (nœud ClewPiece).
static func clew(rig, org: Vector3) -> ArrayMesh:
	var mb := MB.new()
	var rope := _col(Color(0.9, 0.9, 0.86), M_ROPE)
	var cp: Vector3 = rig._clew_point()
	var tail_c: Vector3 = Vector3(0.0, rig.BOOM_H + 0.035, rig._tail_center_z())
	var rc := tail_c + Vector3(0, 0.0, -0.036)
	# œillet : dans la toile, 3 cm en avant du coin de l'encoche du point d'écoute
	var eye: Vector3 = rig._clew_attach() + Vector3(0.0, 0.004, -0.03)
	eye.z = minf(eye.z, rc.z - 0.06)
	var o := func(p: Vector3) -> Vector3: return p - org
	# œillet inox serti (anneau de chaque côté de la toile) + renfort de sangle cousu
	var met := _col(Color(0.78, 0.79, 0.8), M_METAL)
	for sx: float in [1.0, -1.0]:
		var gp := PackedVector3Array()
		for i in 25:
			var a := TAU * float(i) / 24.0
			gp.append(o.call(eye + Vector3(sx * 0.0016, sin(a) * 0.0105, cos(a) * 0.0105)))
		var gr := PackedFloat32Array()
		gr.resize(gp.size())
		gr.fill(0.0032)
		var gf := PackedFloat32Array()
		gf.resize(gp.size())
		gf.fill(0.0016)
		tube(mb, gp, gr, gf, met, 8, Vector3.RIGHT, 2.0, PackedFloat32Array(), Vector3.ZERO, false, false)
	var r := 0.0028
	var pts := PackedVector3Array()
	var sr := rc + Vector3(0.0087, 0.0, -0.011)
	var sl := rc + Vector3(-0.0087, 0.0, -0.011)
	var ea := eye + Vector3(0.0052, 0.0, 0.012)
	var eb := eye + Vector3(-0.0052, 0.0, 0.012)
	for i in 8:
		var f := float(i) / 8.0
		pts.append(o.call(sr.lerp(ea, f) + Vector3(0, -sin(PI * f) * 0.003, 0)))
	for i in 13:
		var f := float(i) / 12.0
		pts.append(o.call(_bez(ea, eye + Vector3(0.008, 0, -0.012), eye + Vector3(-0.008, 0, -0.012), eb, f)))
	for i in range(1, 9):
		var f := float(i) / 8.0
		pts.append(o.call(eb.lerp(sl, f) + Vector3(0, -sin(PI * f) * 0.003, 0)))
	var rr := PackedFloat32Array()
	rr.resize(pts.size())
	rr.fill(r)
	tube(mb, pts, rr, rr, rope, 8, Vector3.UP, 2.0, PackedFloat32Array(), Vector3.ZERO, true, false)
	# nœud d'arrêt du dormant contre le réa droit
	piece(mb, o.call(sr + Vector3(0, 0, 0.004)), o.call(sr + Vector3(0, 0.0, 0.016)), [Vector3(0, 0.003, 0.003), Vector3(0.5, 0.0058, 0.0058),
			Vector3(1, 0.0035, 0.0035)], rope, 8, Vector3.UP, 2.0, Vector3.ZERO, true)
	# brin de réglage : autour du réa gauche, monte au taquet, queue qui pend
	var tq := tail_c + Vector3(-0.001, 0.0305, -0.004)
	var q0 := rc + Vector3(-0.0087, 0.011, 0.0)
	var pts2 := PackedVector3Array()
	for i in 5:
		var a := PI * 0.5 * float(i) / 4.0
		pts2.append(o.call(rc + Vector3(-0.0087, sin(a) * 0.011, -cos(a) * 0.011)))
	for i in range(1, 7):
		pts2.append(o.call(_bez(q0, q0 + Vector3(0, 0.004, 0.012), tq + Vector3(0, 0.0, -0.012), tq, float(i) / 6.0)))
	var tail_end := tq + Vector3(-0.06, -0.17, 0.07)
	for i in range(1, 11):
		var f := float(i) / 10.0
		pts2.append(o.call(_bez(tq, tq + Vector3(0, 0.0, 0.04), tq + Vector3(-0.04, -0.02, 0.08), tail_end, f)))
	var rr2 := PackedFloat32Array()
	rr2.resize(pts2.size())
	rr2.fill(r)
	tube(mb, pts2, rr2, rr2, rope, 8, Vector3.UP, 2.0, PackedFloat32Array(), Vector3.ZERO, false, true)
	var kd := (tail_end - _bez(tq, tq + Vector3(0, 0.0, 0.04), tq + Vector3(-0.04, -0.02, 0.08), tail_end, 0.9)).normalized()
	piece(mb, o.call(tail_end - kd * 0.006), o.call(tail_end + kd * 0.006), [Vector3(0, 0.003, 0.003), Vector3(0.5, 0.0055, 0.0055),
			Vector3(1, 0.0035, 0.0035)], rope, 8, Vector3.UP, 2.0, Vector3.ZERO, true)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mb.arrays())
	return m
