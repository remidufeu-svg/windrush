class_name Gear
extends RefCounted
## Matériel de slalom généré par code (aucun asset) : planche 238 × 75 cm (~100 L, esprit
## Falcon Slalom), aileron Tuttle de 44 cm, quatre straps, pied de mât à cardan, pad EVA.
## Repère planche : origine au centre de la planche, sous la coque. Avant = -Z, tribord = +X.
## Les utilitaires `loft` et `sweep` servent aussi à SailRig et à Rider.

const LENGTH := 2.38
const HALF_L := 1.19
## Le tableau reste à z = TAIL_Z (straps, aileron et pied de mât ne bougent pas) : la planche
## s'allonge vers le nez.
const TAIL_Z := 1.08
const HALF_W := 0.375
const TAIL_HALF_W := 0.135
const FIN_DEPTH := 0.44

## Pied de mât (dessus du pont, axe du cardan), à 1,30 m du tableau arrière.
const MAST_FOOT := Vector3(0.0, 0.141, -0.135)
## Rail de pied de mât (course de 24 cm) : MAST_FOOT est au milieu.
const MAST_TRACK_BACK := Vector3(0.0, 0.141, -0.015)
const MAST_TRACK_FRONT := Vector3(0.0, 0.141, -0.255)
## Centre des straps tribord, à la surface du pad (bâbord : x opposé).
## Avant à 80 cm du tableau, arrière à 30 cm, collé au rail.
const STRAP_FRONT := Vector3(0.19, 0.141, 0.34)
const STRAP_BACK := Vector3(0.095, 0.101, 0.86)
## Appuis hors straps (allure lente, tribord) : pied avant juste derrière le pied de mât.
const FOOT_FRONT_SLOW := Vector3(0.07, 0.146, 0.04)
const FOOT_BACK_SLOW := Vector3(0.06, 0.131, 0.58)

## Pad EVA (paramètre t de 0 au nez à 1 au tableau, u = |x| / demi-largeur).
const PAD_T0 := 0.50
const PAD_T1 := 0.975
const PAD_U := 0.80
const PAD_H := 0.011
const WING := 0.022     # décrochement de contour de la poupe
const WING_T := 0.885   # position (fraction de longueur) des wings / cut-outs

## Demi-profil de la coque (u = x / demi-largeur, v = hauteur / épaisseur),
## du milieu du pont jusqu'au milieu de la carène en passant par le rail.
## Section de coque : pont bombé qui tombe en courbe vers un rail rond (pas d'arête),
## rail plein et arrondi jusqu'à la carène.
const HULL_PROF := [
	Vector2(0.0, 1.0), Vector2(0.2, 0.995), Vector2(0.4, 0.975), Vector2(0.58, 0.945),
	Vector2(0.72, 0.905), Vector2(0.82, 0.86), Vector2(0.89, 0.80), Vector2(0.94, 0.72),
	Vector2(0.975, 0.62), Vector2(0.995, 0.5), Vector2(1.0, 0.4), Vector2(0.993, 0.29),
	Vector2(0.97, 0.18), Vector2(0.935, 0.09), Vector2(0.88, 0.03), Vector2(0.8, 0.004),
	Vector2(0.6, 0.0), Vector2(0.3, 0.0), Vector2(0.0, 0.0),
]
const DECK_K := 11  # quads 0..10 : pont + rail jusque sous son point le plus large
const EDGE_K := 99  # plus d'arête vive : tout est lissé

## Modèles de planche : "slalom" (238 × 75 cm, ~100 L) et "rocket" (« BABOU STARSHIPS »,
## 234 × 78 cm, ~100 L, nez arrondi, arrière carré à pans coupés, déjauge plus tôt).
const BOARD_MODELS := ["slalom", "rocket"]
const ROCKET_LENGTH := 2.34
const ROCKET_HALF_W := 0.39
const ROCKET_TAIL_HALF_W := 0.145

static var _carbon_tex: ImageTexture
@warning_ignore("unused_private_class_variable")
static var _pad_tex: ImageTexture

## Forme active (fixée par build_board ; deck_y & co. suivent la dernière planche construite).
static var _rocket := false
static var _len := LENGTH
static var _hl := HALF_L
static var _z0 := TAIL_Z - LENGTH


## Fiche du modèle, pour l'interface et la physique (multiplicateurs autour de 1).
## plane_on_mult : seuil de vent de déjauge ; speed_mult : vitesse de pointe ;
## drag_mult : traînée planante ; volume_l : flottabilité.
static func board_specs(model: String) -> Dictionary:
	if model == "rocket":
		return {"model": "rocket", "name": "BABOU STARSHIPS", "pro": true, "length_cm": 234,
				"width_cm": 78, "volume_l": 100.0, "plane_on_mult": 0.86, "speed_mult": 1.05,
				"drag_mult": 0.93}
	return {"model": "slalom", "name": "BABOU SLALOM", "pro": false, "length_cm": 238,
			"width_cm": 75, "volume_l": 100.0, "plane_on_mult": 1.0, "speed_mult": 1.0,
			"drag_mult": 1.0}


static func _set_model(model: String) -> void:
	_rocket = model == "rocket"
	_len = ROCKET_LENGTH if _rocket else LENGTH
	_hl = _len * 0.5
	_z0 = TAIL_Z - _len


# ---------------------------------------------------------------------------
# Forme de la planche
# ---------------------------------------------------------------------------

static func station_t(z: float) -> float:
	return clampf((z - _z0) / _len, 0.0, 1.0)


## Demi-largeur au paramètre t (0 = nez, 1 = tableau).
## Contour de windsurf moderne (pas de paddle) : nez large et rond, maître-bau un peu en avant
## du milieu, arrière qui s'affine en courbe régulière vers une poupe étroite à pans coupés.
static func half_width_t(t: float) -> float:
	var hw := ROCKET_HALF_W if _rocket else HALF_W
	var tw := ROCKET_TAIL_HALF_W if _rocket else TAIL_HALF_W
	var tm := 0.45
	var w: float
	if t < tm:
		# nez large et franchement arrondi (super-ellipse)
		var q := 1.0 - t / tm
		w = hw * pow(maxf(0.0, 1.0 - pow(q, 2.3)), 1.0 / 2.3)
	else:
		# rails presque parallèles au milieu, puis la poupe se resserre derrière les straps
		var f := clampf((t - 0.6) / 0.4, 0.0, 1.0)
		w = lerpf(hw, tw + WING, pow(f, 1.5))
		# décrochements (wings) sur les côtés de la poupe
		w -= WING * smoothstep(WING_T - 0.006, WING_T + 0.006, t)
	# pans coupés aux coins de la poupe
	if t > 0.982:
		w = minf(w, tw - (t - 0.982) / 0.018 * 0.04)
	return maxf(w, 0.003)


## Hauteur du dessous : rocker plat, un peu de scoop au nez.
static func bottom_t(t: float) -> float:
	var k := maxf(0.0, (0.27 - t) / 0.27)
	return 0.085 * k * k


## Épaisseur au centre : fine au nez, 10,8 cm au pied de mât, 6,6 cm au tableau (≈ 100 L).
static func thick_t(t: float) -> float:
	# planche plus courte et plus large : un peu plus fine pour garder ~100 L
	# planche plus longue : un peu plus fine pour rester vers 100 L
	# épaissie (aspect réel d'une 100 L : 11 cm sous les pieds avant, rails bien visibles)
	return 0.03 + 0.084 * smoothstep(0.0, 0.4, t) - 0.036 * smoothstep(0.64, 1.0, t)


## Hauteur du pont (sans pad) en un point du plan de la planche.
static func deck_y(x: float, z: float) -> float:
	var t := station_t(z)
	var u := clampf(absf(x) / half_width_t(t), 0.0, 0.82)
	return bottom_t(t) + thick_t(t) * (1.0 - 0.2 * u * u)


## Normale du pont (bombé) en un point.
static func deck_normal(x: float, z: float) -> Vector3:
	var e := 0.01
	var dx := (deck_y(x + e, z) - deck_y(x - e, z)) / (2.0 * e)
	var dz := (deck_y(x, z + e) - deck_y(x, z - e)) / (2.0 * e)
	return Vector3(-dx, 1.0, -dz).normalized()


# ---------------------------------------------------------------------------
# Planche complète
# ---------------------------------------------------------------------------

## Planches déjà construites (prototypes hors scène) : on rend une copie, qui partage
## maillages et matériaux. Changer d'aileron ou de modèle devient quasi instantané.
static var _board_protos := {}
static func build_board(accent: Color, fin_cm: float = 44.0, model: String = "slalom") -> Node3D:
	var key := "%s|%s|%s" % [accent.to_html(), fin_cm, model]
	if not _board_protos.has(key):
		_board_protos[key] = _build_board_raw(accent, fin_cm, model)
	var b: Node3D = (_board_protos[key] as Node3D).duplicate()
	_set_model(model)
	return b


static func _build_board_raw(accent: Color, fin_cm: float = 44.0, model: String = "slalom") -> Node3D:
	_set_model(model)
	var root := Node3D.new()
	root.name = "Board"
	var mesh := ArrayMesh.new()
	if _rocket:
		accent = ROCKET_TURQ

	var st_deck := SurfaceTool.new()
	var st_bot := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bot.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hull(st_deck, st_bot)
	_commit(st_deck, mesh, _mat_cached("rocket_deck", Color.WHITE) if _rocket else _mat_cached("deck", accent))
	_commit(st_bot, mesh, _mat_cached("bottom", Color.WHITE))

	# Pads EVA découpés en pans coupés : deux pads avant séparés (un par strap avant),
	# un pad arrière d'une seule pièce qui épouse la poupe. Texture en losanges.
	var front_col := PAD_FRONT_ROCKET if _rocket else PAD_FRONT_SLALOM
	var back_col := PAD_BACK_ROCKET
	var st_pad := SurfaceTool.new()
	st_pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_edge := SurfaceTool.new()
	st_edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sgn: float in [1.0, -1.0]:
		var fp := PackedVector2Array()
		for q: Vector2 in [Vector2(0.075, 0.16), Vector2(0.2, 0.1), Vector2(0.295, 0.16),
				Vector2(0.285, 0.44), Vector2(0.2, 0.53), Vector2(0.085, 0.47)]:
			fp.append(Vector2(q.x * sgn, q.y))
		# bourrelet d'appui côté rail (talon) et cale de voûte plantaire au centre
		var sg := sgn
		var bump := func(q: Vector2) -> float:
			var rail := smoothstep(0.24, 0.285, q.x * sg) * smoothstep(0.17, 0.26, q.y) * (1.0 - smoothstep(0.38, 0.46, q.y))
			var arch := exp(-pow((q.x * sg - 0.16) / 0.05, 2.0) - pow((q.y - 0.31) / 0.07, 2.0))
			return 0.009 * rail + 0.006 * arch
		_build_pad_poly(st_pad, fp, st_edge, front_col, bump)
	_commit(st_pad, mesh, _mat_cached("pad", front_col))
	var st_pad2 := SurfaceTool.new()
	st_pad2.begin(Mesh.PRIMITIVE_TRIANGLES)
	# kick de poupe : bourrelet relevé sur l'arrière du pad arrière
	var kick := func(q: Vector2) -> float:
		return 0.016 * smoothstep(0.95, 1.01, q.y) + 0.005 * smoothstep(0.17, 0.23, absf(q.x)) * smoothstep(0.66, 0.74, q.y) * (1.0 - smoothstep(0.86, 0.95, q.y))
	# pad arrière d'une pièce, bord avant en V
	_build_pad_poly(st_pad2, PackedVector2Array([Vector2(-0.2, 0.655), Vector2(-0.07, 0.625),
			Vector2(0.0, 0.69), Vector2(0.07, 0.625), Vector2(0.2, 0.655), Vector2(0.215, 0.76),
			Vector2(0.135, 0.975), Vector2(0.075, 1.03), Vector2(-0.075, 1.03), Vector2(-0.135, 0.975),
			Vector2(-0.215, 0.76)]),
			st_edge, back_col, kick)
	_commit(st_pad2, mesh, _mat_cached("pad", back_col))
	_commit(st_edge, mesh, _mat_cached("pad_edge", front_col))

	var st_fin := SurfaceTool.new()
	st_fin.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_fin(st_fin, fin_cm)
	_commit(st_fin, mesh, carbon_material(5.2, true))
	# nommé : Windsurfer le masque quand il est sous l'eau (sinon trait fin vu à travers la mer)
	mesh.surface_set_name(mesh.get_surface_count() - 1, "fin")

	var st_hw := SurfaceTool.new()
	st_hw.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hardware(st_hw, accent)
	var hw_mat := StandardMaterial3D.new()
	hw_mat.vertex_color_use_as_albedo = true
	hw_mat.roughness = 0.6
	add_micro_tri(hw_mat, "grain", 3.0, 30.0, 0.2)
	_commit(st_hw, mesh, hw_mat)

	var mi := MeshInstance3D.new()
	mi.name = "Hull"
	mi.mesh = mesh
	root.add_child(mi)

	# Pied de mât : pièce à part, qui coulisse dans le rail avec le réglage.
	var st_mf := SurfaceTool.new()
	st_mf.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_mast_foot(st_mf)
	var mf_mesh := ArrayMesh.new()
	var mf_mat := StandardMaterial3D.new()
	mf_mat.vertex_color_use_as_albedo = true
	mf_mat.roughness = 0.85
	add_micro_tri(mf_mat, "grain", 3.0, 60.0, 0.25)
	_commit(st_mf, mf_mesh, mf_mat)
	var mf := MeshInstance3D.new()
	mf.name = "MastFoot"
	mf.mesh = mf_mesh
	mf.position = MAST_FOOT
	root.add_child(mf)
	return root


## Place le pied de mât dans le rail (0 = tout en arrière, 1 = tout en avant).
static func set_mast_foot(board: Node3D, t: float) -> void:
	if board == null:
		return
	var mf := board.get_node_or_null("MastFoot") as Node3D
	if mf:
		mf.position = MAST_TRACK_BACK.lerp(MAST_TRACK_FRONT, clampf(t, 0.0, 1.0))


static func _commit(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
	st.generate_normals()
	st.index()
	st.set_material(mat)
	st.commit(mesh)


static func _stations() -> PackedFloat32Array:
	var ts := PackedFloat32Array()
	var n := 64
	for i in n + 1:
		ts.append(float(i) / float(n))
	for extra: float in [0.004, 0.011, 0.024, 0.975, 0.986, 0.988, 0.995]:
		ts.append(extra)
	ts.sort()
	return ts


static func _mx(v: Vector3, sgn: float) -> Vector3:
	return Vector3(v.x * sgn, v.y, v.z)


static func _hv(st: SurfaceTool, v: Vector3, t: float, w: float) -> void:
	st.set_uv(Vector2(0.5 + 0.5 * v.x / w, t))
	st.set_uv2(Vector2(v.x, v.z) * 5.0)
	st.add_vertex(v)


static func _build_hull(st_deck: SurfaceTool, st_bot: SurfaceTool) -> void:
	var ts := _stations()
	var np := HULL_PROF.size()
	var rings: Array[PackedVector3Array] = []
	for t in ts:
		var w := half_width_t(t)
		var b := bottom_t(t)
		var th := thick_t(t)
		var z := _z0 + t * _len
		var ring := PackedVector3Array()
		# cut-outs : marche creusée dans la carène, côté rail, derrière les wings
		var cut := 0.014 * smoothstep(WING_T - 0.01, WING_T + 0.004, t)
		for pv: Vector2 in HULL_PROF:
			var lift := 0.0
			if pv.y < 0.1 and pv.x >= 0.7:
				lift = cut * smoothstep(0.62, 0.72, pv.x)
			ring.append(Vector3(pv.x * w, b + pv.y * th + lift, z))
		rings.append(ring)

	for i in ts.size() - 1:
		var t0 := ts[i]
		var t1 := ts[i + 1]
		var w0 := half_width_t(t0)
		var w1 := half_width_t(t1)
		var _step := absf(w1 - w0) > 0.01
		var ra := rings[i]
		var rb := rings[i + 1]
		for k in np - 1:
			var st := st_deck if k < DECK_K else st_bot
			if k >= EDGE_K:
				st.set_smooth_group(1)
			else:
				st.set_smooth_group(0)
			for sgn: float in [1.0, -1.0]:
				var a := _mx(ra[k], sgn)
				var b := _mx(ra[k + 1], sgn)
				var c := _mx(rb[k], sgn)
				var d := _mx(rb[k + 1], sgn)
				if sgn > 0.0:
					_hv(st, a, t0, w0); _hv(st, b, t0, w0); _hv(st, d, t1, w1)
					_hv(st, a, t0, w0); _hv(st, d, t1, w1); _hv(st, c, t1, w1)
				else:
					_hv(st, a, t0, w0); _hv(st, d, t1, w1); _hv(st, b, t0, w0)
					_hv(st, a, t0, w0); _hv(st, c, t1, w1); _hv(st, d, t1, w1)

	# Tableau arrière (plat) et pointe du nez.
	st_deck.set_smooth_group(-1)
	var last := ts.size() - 1
	var tail := rings[last]
	var wt := half_width_t(1.0)
	var ct := Vector3(0.0, bottom_t(1.0) + thick_t(1.0) * 0.5, _z0 + _len)
	var nose := rings[0]
	var wn := half_width_t(0.0)
	var cn := Vector3(0.0, bottom_t(0.0) + thick_t(0.0) * 0.5, _z0)
	for k in np - 1:
		for sgn: float in [1.0, -1.0]:
			var p0 := _mx(tail[k], sgn)
			var p1 := _mx(tail[k + 1], sgn)
			if sgn > 0.0:
				_hv(st_deck, ct, 1.0, wt); _hv(st_deck, p0, 1.0, wt); _hv(st_deck, p1, 1.0, wt)
			else:
				_hv(st_deck, ct, 1.0, wt); _hv(st_deck, p1, 1.0, wt); _hv(st_deck, p0, 1.0, wt)
			var q0 := _mx(nose[k], sgn)
			var q1 := _mx(nose[k + 1], sgn)
			if sgn > 0.0:
				_hv(st_deck, cn, 0.0, wn); _hv(st_deck, q1, 0.0, wn); _hv(st_deck, q0, 0.0, wn)
			else:
				_hv(st_deck, cn, 0.0, wn); _hv(st_deck, q0, 0.0, wn); _hv(st_deck, q1, 0.0, wn)


## Pad EVA entre les stations t0..t1 et les fractions de demi-largeur u0..u1 (signées).
static func _build_pad(st: SurfaceTool, t0: float, t1: float, u0: float, u1: float) -> void:
	var ua := minf(u0, u1)
	var ub := maxf(u0, u1)
	var ni := maxi(8, int(round((t1 - t0) * 60.0)))
	var nk := maxi(4, int(round((ub - ua) * 9.0)))
	var grid := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in ni + 1:
		var t := lerpf(t0, t1, float(i) / ni)
		var z := _z0 + t * _len
		var w := half_width_t(t)
		for k in nk + 1:
			var x := lerpf(ua, ub, float(k) / nk) * w
			grid.append(Vector3(x, deck_y(x, z) + PAD_H, z))
			uvs.append(Vector2(float(k) / nk, float(i) / ni))
	var row := nk + 1
	st.set_smooth_group(0)
	for i in ni:
		for k in nk:
			var a := i * row + k
			var b := a + 1
			var c := a + row
			var d := c + 1
			for id in [a, b, d, a, d, c]:
				st.set_uv(uvs[id])
				st.add_vertex(grid[id])
	# Bords du pad (6 mm).
	st.set_smooth_group(-1)
	var drop := Vector3(0.0, PAD_H + 0.003, 0.0)
	for i in ni:
		var t_r0 := grid[i * row + nk]
		var t_r1 := grid[(i + 1) * row + nk]
		_wall(st, t_r1, t_r0, drop)
		var t_l0 := grid[i * row]
		var t_l1 := grid[(i + 1) * row]
		_wall(st, t_l0, t_l1, drop)
	for k in nk:
		var f0 := grid[k]
		var f1 := grid[k + 1]
		_wall(st, f1, f0, drop)
		var b0 := grid[ni * row + k]
		var b1 := grid[ni * row + k + 1]
		_wall(st, b0, b1, drop)


## Pad EVA de contour quelconque (polygone en mètres, plan x/z du pont), subdivisé pour
## suivre le bombé du pont : dessus en losanges (bump = relief en plus : bourrelets, kick),
## chanfrein de 9 mm sur tout le tour et chant vertical, sur la surface st_edge (EVA brut).
static func _build_pad_poly(st: SurfaceTool, poly: PackedVector2Array, st_edge: SurfaceTool = null,
		_col: Color = Color.WHITE, bump: Callable = Callable()) -> void:
	var m := poly.size()
	var area := 0.0
	for i in m:
		area += poly[i].cross(poly[(i + 1) % m])
	# contour intérieur (dessus) : décalage de chaque arête vers l'intérieur
	var bev := 0.009
	var inner := PackedVector2Array()
	for i in m:
		var p_prev := poly[(i - 1 + m) % m]
		var p := poly[i]
		var p_next := poly[(i + 1) % m]
		var d0 := (p - p_prev).normalized()
		var d1 := (p_next - p).normalized()
		var n0 := Vector2(-d0.y, d0.x) * signf(area)
		var n1 := Vector2(-d1.y, d1.x) * signf(area)
		var bis := (n0 + n1).normalized()
		inner.append(p + bis * bev / maxf(bis.dot(n0), 0.3))
	var top_h := func(q: Vector2) -> float:
		return PAD_H + (float(bump.call(q)) if bump.is_valid() else 0.0)
	var lift := func(q: Vector2) -> Vector3:
		return Vector3(q.x, deck_y(q.x, q.y) + float(top_h.call(q)), q.y)
	var idx := Geometry2D.triangulate_polygon(inner)
	st.set_smooth_group(0)
	for i in range(0, idx.size(), 3):
		var a := inner[idx[i]]
		var b := inner[idx[i + 1]]
		var c := inner[idx[i + 2]]
		# triangles orientés vers le haut
		if (b - a).cross(c - a) < 0.0:
			var tmp := b
			b = c
			c = tmp
		var n := 9
		for r in n:
			for k in n - r:
				_pad_tri(st, lift, a, b, c, n, [[r, k], [r + 1, k], [r, k + 1]])
				if k < n - r - 1:
					_pad_tri(st, lift, a, b, c, n, [[r + 1, k], [r + 1, k + 1], [r, k + 1]])
	st.set_smooth_group(-1)
	var es := st_edge if st_edge != null else st
	if st_edge != null:
		es.set_smooth_group(-1)
	for i in m:
		var o0 := poly[i]
		var o1 := poly[(i + 1) % m]
		var i0 := inner[i]
		var i1 := inner[(i + 1) % m]
		var segs := 8
		for j in segs:
			var f0 := float(j) / segs
			var f1 := float(j + 1) / segs
			var ti0: Vector3 = lift.call(i0.lerp(i1, f0))
			var ti1: Vector3 = lift.call(i0.lerp(i1, f1))
			var qo0 := o0.lerp(o1, f0)
			var qo1 := o0.lerp(o1, f1)
			var to0 := Vector3(qo0.x, deck_y(qo0.x, qo0.y) + 0.4 * float(top_h.call(qo0)), qo0.y)
			var to1 := Vector3(qo1.x, deck_y(qo1.x, qo1.y) + 0.4 * float(top_h.call(qo1)), qo1.y)
			var b0 := Vector3(to0.x, deck_y(qo0.x, qo0.y) - 0.003, to0.z)
			var b1 := Vector3(to1.x, deck_y(qo1.x, qo1.y) - 0.003, to1.z)
			# chanfrein (incliné) puis chant vertical
			es.set_uv(Vector2(0.0, 0.0))
			if area > 0.0:
				_quad(es, ti0, ti1, to1, to0)
				_quad(es, to0, to1, b1, b0)
			else:
				_quad(es, ti1, ti0, to0, to1)
				_quad(es, to1, to0, b0, b1)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


static func _pad_tri(st: SurfaceTool, lift: Callable, a: Vector2, b: Vector2, c: Vector2, n: int, tri: Array) -> void:
	for rk in tri:
		var u := float(rk[0]) / n
		var v := float(rk[1]) / n
		var q := a + (b - a) * u + (c - a) * v
		# UV en mètres (losanges réguliers sur tous les pads)
		st.set_uv(Vector2(q.x * 5.5, q.y * 6.3))
		st.add_vertex(lift.call(q))


## Mur vertical sous l'arête p (gauche vue de l'extérieur) -> q (droite).
static func _wall(st: SurfaceTool, p: Vector3, q: Vector3, drop: Vector3) -> void:
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p)
	st.add_vertex(q)
	st.add_vertex(q - drop)
	st.add_vertex(p)
	st.add_vertex(q - drop)
	st.add_vertex(p - drop)


## Aileron Tuttle de slalom : 44 cm, corde 15,5 cm en pied, flèche marquée, profil fin.
## La taille (36 à 48 cm) met à l'échelle profondeur, cordes et flèche ; le pied reste dans le boîtier.
static func _build_fin(st: SurfaceTool, fin_cm: float) -> void:
	var depth := clampf(fin_cm, 20.0, 70.0) / 100.0
	var k := depth / FIN_DEPTH
	var kc := pow(k, 0.75)
	var fx := [0.0, 0.015, 0.05, 0.12, 0.25, 0.42, 0.6, 0.78, 0.92, 1.0]
	var rings: Array[PackedVector3Array] = []
	var n := 16
	for si in n + 1:
		var s := float(si) / n
		var y := 0.004 - depth * s
		var base_c := (0.155 - 0.09 * s) * kc
		var chord := maxf(base_c * sqrt(maxf(0.0, 1.0 - pow(s, 6.0))), 0.003)
		var le := 1.01 - 0.155 * kc + 0.215 * k * pow(s, 1.15) + (base_c - chord) * 0.35
		var tc := lerpf(0.095, 0.07, s)
		var ring := PackedVector3Array()
		for x: float in fx:
			ring.append(Vector3(_naca(x, tc) * chord, y, le + x * chord))
		for j in range(fx.size() - 2, 0, -1):
			var x: float = fx[j]
			ring.append(Vector3(-_naca(x, tc) * chord, y, le + x * chord))
		rings.append(ring)
	st.set_smooth_group(0)
	ring_strip(st, rings, true, true)


static func _naca(x: float, tc: float) -> float:
	return 5.0 * tc * (0.2969 * sqrt(x) - 0.126 * x - 0.3516 * x * x + 0.2843 * x * x * x - 0.1036 * x * x * x * x)


## Pied de mât : embase, cardan caoutchouc, tête (repère local, origine = centre de l'embase).
static func _build_mast_foot(st: SurfaceTool) -> void:
	# Base caoutchouc noire ovale vissée dans le rail : dessus bombé avec 4 nervures en croix,
	# lèvre fine en bas, puits central d'où sort la partie basse du joint.
	var rubber := Color(0.055, 0.055, 0.06)
	var lip := Color(0.018, 0.018, 0.02)
	var RX := 0.066
	var RZ := 0.074
	var NA := 72
	var NR := 20
	st.set_smooth_group(0)
	var grid: Array[PackedVector3Array] = []
	for i in NR + 1:
		var r := lerpf(0.26, 1.0, float(i) / float(NR))
		var row := PackedVector3Array()
		for j in NA + 1:
			var a := TAU * float(j % NA) / float(NA)
			row.append(Vector3(cos(a) * RX * r, _mf_h(r, a), sin(a) * RZ * r))
		grid.append(row)
	for i in NR:
		for j in NA:
			var c: Color = rubber
			st.set_color(c)
			_tri(st, grid[i + 1][j], grid[i + 1][j + 1], grid[i][j])
			_tri(st, grid[i][j], grid[i + 1][j + 1], grid[i][j + 1])
	# flanc, lèvre et dessous
	var rim := grid[NR]
	var walls: Array[PackedVector3Array] = [rim]
	for yk: float in [0.0045, 0.0035, 0.0]:
		var row := PackedVector3Array()
		var g := 1.0 if yk > 0.004 else 1.015
		for j in NA + 1:
			var a := TAU * float(j % NA) / float(NA)
			row.append(Vector3(cos(a) * RX * g, yk, sin(a) * RZ * g))
		walls.append(row)
	for k in walls.size() - 1:
		st.set_color(rubber if k == 0 else lip)
		for j in NA:
			_tri(st, walls[k + 1][j], walls[k + 1][j + 1], walls[k][j])
			_tri(st, walls[k][j], walls[k + 1][j + 1], walls[k][j + 1])
	var bot := walls[walls.size() - 1]
	for j in NA:
		_tri(st, Vector3.ZERO, bot[j + 1], bot[j])
	# puits : collerette intérieure qui descend autour du joint
	var inner := grid[0]
	var well := PackedVector3Array()
	for j in NA + 1:
		var a := TAU * float(j % NA) / float(NA)
		well.append(Vector3(cos(a) * 0.0195, 0.009, sin(a) * 0.0195))
	st.set_color(Color(0.02, 0.02, 0.022))
	for j in NA:
		_tri(st, inner[j + 1], inner[j], well[j])
		_tri(st, inner[j + 1], well[j], well[j + 1])
	# partie basse du joint (fixe sur la base) avec sa vis inox
	var xf := Transform3D()
	var joint := Color(0.045, 0.045, 0.05)
	loft(st, [Vector4(0.008, 0.0175, 0.0175, 0.0), Vector4(0.03, 0.0175, 0.0175, 0.0),
			Vector4(0.034, 0.0165, 0.0165, 0.0), Vector4(0.036, 0.013, 0.013, 0.0)], 24, xf,
			func(_y: float, _a: float) -> Color: return joint, Callable(), true)
	_mf_screw(st, Vector3(0.0, 0.021, 0.0), 0.0175, PI * 0.25)


## Hauteur du dessus de la base (r normalisé 0.26..1, angle a).
static func _mf_h(r: float, a: float) -> float:
	var dome := lerpf(0.019, 0.0068, pow(smoothstep(0.26, 1.0, r), 0.8))
	dome -= 0.0035 * exp(-pow((r - 0.64) / 0.14, 2.0))       # creux entre les nervures
	var arm := pow(0.5 + 0.5 * cos(4.0 * (a - PI * 0.25)), 7.0)
	var reach := smoothstep(0.3, 0.42, r) * (1.0 - smoothstep(0.82, 0.95, r))
	var rimb := 0.0014 * smoothstep(0.9, 0.97, r) * (1.0 - smoothstep(0.985, 1.0, r))
	return dome + 0.011 * arm * reach + rimb


## Vis inox à six pans creux, posée sur le flanc d'un cylindre de rayon rad, à l'angle a.
static func _mf_screw(st: SurfaceTool, c: Vector3, rad: float, a: float) -> void:
	var out := Vector3(cos(a), 0.0, sin(a))
	var bz := out.cross(Vector3.UP).normalized()
	var xf := Transform3D(Basis(bz, out, Vector3.UP), c + out * (rad - 0.001))
	var steel := Color(0.62, 0.63, 0.66)
	loft(st, [Vector4(0.0, 0.0042, 0.0042, 0.0), Vector4(0.0016, 0.0042, 0.0042, 0.0),
			Vector4(0.0022, 0.0034, 0.0034, 0.0)], 14, xf,
			func(_y: float, _ang: float) -> Color: return steel, Callable(), false)
	loft(st, [Vector4(0.0022, 0.0034, 0.0034, 0.0), Vector4(0.0022, 0.0019, 0.0019, 0.0),
			Vector4(0.0008, 0.0019, 0.0019, 0.0)], 6, xf,
			func(_y: float, _ang: float) -> Color: return Color(0.05, 0.05, 0.055), Callable(), true)


## Partie haute du joint (suit le gréement) : cône noir, vis, petite drisse blanche,
## rondelle inox sous la rallonge. Surface 0 caoutchouc/plastique, surface 1 inox.
static func build_foot_joint() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var xf := Transform3D()
	var joint := Color(0.045, 0.045, 0.05)
	# col souple entre les deux parties
	loft(st, [Vector4(0.033, 0.0125, 0.0125, 0.0), Vector4(0.038, 0.0128, 0.0128, 0.0)], 20, xf,
			func(_y: float, _a: float) -> Color: return Color(0.02, 0.02, 0.022), Callable(), false)
	# cône qui s'évase jusqu'à la rondelle
	var rings := []
	for i in 9:
		var t := float(i) / 8.0
		var y := lerpf(0.037, 0.064, t)
		var r := lerpf(0.0155, 0.0235, pow(t, 1.3))
		if i == 0:
			r = 0.014
		rings.append(Vector4(y, r, r, 0.0))
	loft(st, rings, 24, xf, func(_y: float, _a: float) -> Color: return joint, Callable(), true)
	# drisse blanche : petite boucle passée entre les deux parties
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var a0 := -PI * 0.35
	for i in 17:
		var t := float(i) / 16.0
		var ang := a0 + 0.9 * (t - 0.5)
		var bulge := sin(t * PI)
		var rr := 0.0165 + 0.009 * bulge
		path.append(Vector3(cos(ang) * rr, 0.036 - 0.012 * bulge + 0.006 * (t - 0.5), sin(ang) * rr))
		radii.append(Vector2(0.0016, 0.0016))
	sweep(st, path, radii, Vector3.UP, 6, xf, func(_i: int, _a: float) -> Color: return Color(0.86, 0.86, 0.82), true)
	_mf_screw(st, Vector3(0.0, 0.049, 0.0), 0.019, PI * 0.25)
	st.generate_normals()
	st.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.55
	st.set_material(mat)
	st.commit(mesh)
	# rondelle inox (le pin est caché dans la rallonge)
	var sm := SurfaceTool.new()
	sm.begin(Mesh.PRIMITIVE_TRIANGLES)
	sm.set_smooth_group(0)
	loft(sm, [Vector4(0.0636, 0.0238, 0.0238, 0.0), Vector4(0.0686, 0.0242, 0.0242, 0.0),
			Vector4(0.0702, 0.0232, 0.0232, 0.0)], 32, xf,
			func(_y: float, _a: float) -> Color: return Color(0.78, 0.79, 0.8), Callable(), true)
	sm.generate_normals()
	sm.index()
	sm.set_material(metal_material())
	sm.commit(mesh)
	return mesh


static var _metal_mat: StandardMaterial3D


static func metal_material() -> StandardMaterial3D:
	if _metal_mat == null:
		_metal_mat = StandardMaterial3D.new()
		_metal_mat.vertex_color_use_as_albedo = true
		_metal_mat.metallic = 1.0
		_metal_mat.roughness = 0.3
	return _metal_mat


static func _build_hardware(st: SurfaceTool, accent: Color) -> void:
	var _black := Color(0.035, 0.035, 0.04)
	var _grey := Color(0.5, 0.52, 0.55)
	# Rail de pied de mât (encastré).
	st.set_smooth_group(-1)
	st.set_color(Color(0.03, 0.03, 0.035))
	var y0 := deck_y(0.0, -0.16) + 0.0015
	var z_f := MAST_TRACK_FRONT.z - 0.03
	var z_b := MAST_TRACK_BACK.z + 0.03
	var p00 := Vector3(-0.011, y0, z_f)
	var p01 := Vector3(0.011, y0, z_f)
	var p10 := Vector3(-0.011, y0, z_b)
	var p11 := Vector3(0.011, y0, z_b)
	st.add_vertex(p00); st.add_vertex(p01); st.add_vertex(p11)
	st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p10)


	# Straps : deux devant, deux derrière près des rails.
	for sgn: float in [1.0, -1.0]:
		var fpos := _mx(STRAP_FRONT, sgn)
		# straps orientés vers l'extérieur : avant en V de part et d'autre de l'axe
		# (bout extérieur vers le nez), arrière presque dans l'axe, pied tourné vers le rail
		_strap(st, fpos, Vector3(0.62 * sgn, 0.0, -0.78), accent)
		var bpos := _mx(STRAP_BACK, sgn)
		_strap(st, bpos, Vector3(-0.22 * sgn, 0.0, 1.0), accent)




static func _strap(st: SurfaceTool, center: Vector3, span: Vector3, accent: Color) -> void:
	var n := deck_normal(center.x, center.z)
	var x := (span - n * span.dot(n)).normalized()
	var z := x.cross(n)
	var xf := Transform3D(Basis(x, n, z), Vector3(center.x, deck_y(center.x, center.z) + PAD_H - 0.002, center.z))
	st.set_smooth_group(0)
	var neo := Color(0.045, 0.045, 0.05)
	var velcro := Color(0.028, 0.028, 0.032)
	var seam := Color(0.26, 0.26, 0.28)
	# Sangle large (5,6 cm) : embouts plats vissés sur le pad, arche basse où passe le pied,
	# rembourrage néoprène bombé, bande velcro cousue par-dessus, patch de marque au sommet.
	var body := func(u: float) -> Array:   # [y, demi-largeur, épaisseur dessus, dessous]
		var au := absf(u)
		var pad := smoothstep(0.075, 0.045, au)
		return [_strap_h(u), 0.028 - 0.002 * (1.0 - pad), 0.004 + 0.012 * pad, 0.0025]
	_strap_layer(st, xf, -0.105, 0.105, 30, body, func(_u: float, _a: float) -> Color: return neo)
	var vel := func(u: float) -> Array:
		var b: Array = body.call(u)
		return [float(b[0]) + float(b[2]) - 0.0015, 0.019, 0.0028, 0.001]
	_strap_layer(st, xf, -0.098, 0.112, 30, vel, func(_u: float, a: float) -> Color:
		var sa := absf(sin(a))
		return seam if sa > 0.78 and sa < 0.9 and cos(a) > 0.0 else velcro)
	var pat := func(u: float) -> Array:
		var b: Array = vel.call(u)
		return [float(b[0]) + float(b[2]) - 0.001, 0.0125, 0.0022, 0.0008]
	var acc := accent
	_strap_layer(st, xf, -0.03, 0.03, 8, pat, func(u: float, a: float) -> Color:
		if absf(sin(a)) > 0.8 or absf(u) > 0.026:
			return Color(0.9, 0.9, 0.92)
		# chevrons stylisés de la marque (inventée) en relief clair sur fond d'accent
		var k := fposmod((u + absf(sin(a)) * 0.012) * 90.0, 1.0)
		return Color(0.92, 0.92, 0.94) if k < 0.35 else acc)
	st.set_smooth_group(-1)


## Hauteur de l'arche du strap (repère local, x le long de la sangle).
static func _strap_h(u: float) -> float:
	var a := 0.072
	if absf(u) >= a:
		return 0.0
	return 0.078 * pow(1.0 - pow(u / a, 2.0), 0.55)   # arche haute : le pied entre jusqu'au cou-de-pied


## Couche de strap : tube aplati (superellipse) suivant l'arche de x0 à x1.
## prof.call(u) -> [y, demi-largeur, épaisseur au-dessus, au-dessous] ; col.call(u, angle).
static func _strap_layer(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, m: int,
		prof: Callable, col: Callable) -> void:
	var segs := 16
	var us := PackedFloat32Array()
	for i in m + 1:
		# stations resserrées là où l'arche se plie (près de |u| = 0,072)
		var t := float(i) / m
		us.append(lerpf(x0, x1, t))
	var cs: Array[Vector3] = []
	for u in us:
		var pr: Array = prof.call(u)
		cs.append(Vector3(u, float(pr[0]), 0.0))
	var rings: Array[PackedVector3Array] = []
	for i in us.size():
		var pr: Array = prof.call(us[i])
		var t3: Vector3 = (cs[mini(i + 1, us.size() - 1)] - cs[maxi(i - 1, 0)]).normalized()
		var nn := Vector3(-t3.y, t3.x, 0.0)
		var ring := PackedVector3Array()
		ring.resize(segs + 1)
		for j in segs + 1:
			var a := TAU * float(j % segs) / float(segs)
			var ca := cos(a)
			var sa := sin(a)
			var ey := signf(ca) * pow(absf(ca), 0.55) * (float(pr[2]) if ca > 0.0 else float(pr[3]))
			var ez := signf(sa) * pow(absf(sa), 0.35) * float(pr[1])
			ring[j] = xf * (cs[i] + nn * ey + Vector3(0.0, 0.0, ez))
		rings.append(ring)
	for i in rings.size() - 1:
		var ra := rings[i]
		var rb := rings[i + 1]
		var um := (us[i] + us[i + 1]) * 0.5
		for j in segs:
			st.set_color(col.call(um, TAU * (float(j) + 0.5) / float(segs)))
			_tri(st, rb[j + 1], ra[j], rb[j])
			_tri(st, rb[j + 1], ra[j + 1], ra[j])
	var c0: Vector3 = xf * cs[0]
	var c1: Vector3 = xf * cs[cs.size() - 1]
	var r0 := rings[0]
	var r1 := rings[rings.size() - 1]
	for j in segs:
		st.set_color(col.call(us[0], TAU * (float(j) + 0.5) / float(segs)))
		_tri(st, c0, r0[j], r0[j + 1])
		st.set_color(col.call(us[us.size() - 1], TAU * (float(j) + 0.5) / float(segs)))
		_tri(st, c1, r1[j + 1], r1[j])



# ---------------------------------------------------------------------------
# Utilitaires de maillage partagés
# ---------------------------------------------------------------------------

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Tube d'ellipses le long de +Y local. Chaque anneau : Vector4(y, rayon x, rayon z, décalage z).
## col.call(y, angle) -> Color ; rsc (optionnel) .call(y, angle) -> facteur de rayon.
## L'angle 0 est +X, PI/2 est +Z (arrière), -PI/2 est -Z (avant).
static func loft(st: SurfaceTool, rings: Array, segs: int, xf: Transform3D, col: Callable,
		rsc: Callable, caps: bool) -> void:
	var n := rings.size()
	var pts: Array[PackedVector3Array] = []
	for i in n:
		var r: Vector4 = rings[i]
		var ring := PackedVector3Array()
		ring.resize(segs + 1)
		for j in segs + 1:
			var a := TAU * float(j % segs) / float(segs)
			var k := 1.0
			if rsc.is_valid():
				k = float(rsc.call(r.x, a))
			ring[j] = xf * Vector3(cos(a) * r.y * k, r.x, sin(a) * r.z * k + r.w)
		pts.append(ring)
	for i in n - 1:
		var r0: Vector4 = rings[i]
		var r1: Vector4 = rings[i + 1]
		var ym := (r0.x + r1.x) * 0.5
		var ra := pts[i]
		var rb := pts[i + 1]
		for j in segs:
			var c: Color = col.call(ym, TAU * (float(j) + 0.5) / float(segs))
			st.set_color(c)
			_tri(st, rb[j + 1], rb[j], ra[j])
			_tri(st, rb[j + 1], ra[j], ra[j + 1])
	if caps and n > 1:
		var f: Vector4 = rings[0]
		var l: Vector4 = rings[n - 1]
		var c0 := xf * Vector3(0.0, f.x, f.w)
		var c1 := xf * Vector3(0.0, l.x, l.w)
		var ra := pts[0]
		var rb := pts[n - 1]
		for j in segs:
			var a := TAU * (float(j) + 0.5) / float(segs)
			var cf: Color = col.call(f.x, a)
			st.set_color(cf)
			_tri(st, c0, ra[j + 1], ra[j])
			var cl: Color = col.call(l.x, a)
			st.set_color(cl)
			_tri(st, c1, rb[j], rb[j + 1])


## Tube le long d'une courbe. radii[i] = (rayon selon N, rayon selon B), N = ref × T.
## col.call(index du point, angle) -> Color.
static func sweep(st: SurfaceTool, path: PackedVector3Array, radii: PackedVector2Array, ref: Vector3,
		segs: int, xf: Transform3D, col: Callable, caps: bool) -> void:
	var n := path.size()
	var pts: Array[PackedVector3Array] = []
	for i in n:
		var t := path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]
		t = t.normalized()
		var nn := ref.cross(t)
		if nn.length_squared() < 1e-8:
			nn = Vector3(0.0, 1.0, 0.0).cross(t)
			if nn.length_squared() < 1e-8:
				nn = Vector3(1.0, 0.0, 0.0)
		nn = nn.normalized()
		var bb := t.cross(nn)
		var r := radii[i]
		var ring := PackedVector3Array()
		ring.resize(segs + 1)
		for j in segs + 1:
			var a := TAU * float(j % segs) / float(segs)
			ring[j] = xf * (path[i] + nn * (cos(a) * r.x) + bb * (sin(a) * r.y))
		pts.append(ring)
	for i in n - 1:
		var ra := pts[i]
		var rb := pts[i + 1]
		for j in segs:
			var c: Color = col.call(i, TAU * (float(j) + 0.5) / float(segs))
			st.set_color(c)
			_tri(st, rb[j + 1], ra[j], rb[j])
			_tri(st, rb[j + 1], ra[j + 1], ra[j])
	if caps and n > 1:
		var c0 := xf * path[0]
		var c1 := xf * path[n - 1]
		var ra := pts[0]
		var rb := pts[n - 1]
		for j in segs:
			var cf: Color = col.call(0, 0.0)
			st.set_color(cf)
			_tri(st, c0, ra[j], ra[j + 1])
			var cl: Color = col.call(n - 1, 0.0)
			st.set_color(cl)
			_tri(st, c1, rb[j + 1], rb[j])


## Bande entre anneaux successifs de même taille (couleur courante du SurfaceTool).
## Même sens que `loft` quand les anneaux tournent de +X vers +Z et se suivent vers +Y ;
## `flip` inverse les faces.
static func ring_strip(st: SurfaceTool, rings: Array[PackedVector3Array], closed: bool, flip: bool) -> void:
	var m := rings[0].size()
	var cols := m if closed else m - 1
	for i in rings.size() - 1:
		var ra := rings[i]
		var rb := rings[i + 1]
		for j in cols:
			var j1 := (j + 1) % m
			if flip:
				_tri(st, rb[j1], ra[j], rb[j])
				_tri(st, rb[j1], ra[j1], ra[j])
			else:
				_tri(st, rb[j1], rb[j], ra[j])
				_tri(st, rb[j1], ra[j], ra[j1])


# ---------------------------------------------------------------------------
# Matériaux et textures procédurales
# ---------------------------------------------------------------------------

## Sergé de carbone 2/2 en niveaux de gris clairs (sert de détail multiplié).
static func carbon_texture() -> ImageTexture:
	if _carbon_tex != null:
		return _carbon_tex
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var tow := 8
	for y in s:
		for x in s:
			@warning_ignore("integer_division")
			var cx := x / tow
			@warning_ignore("integer_division")
			var cy := y / tow
			var horiz := posmod(cx - cy, 4) < 2
			var f := float(y % tow) + 0.5 if horiz else float(x % tow) + 0.5
			var shade := sin(PI * f / tow)
			var v := (0.6 + 0.32 * shade) if horiz else (0.52 + 0.3 * shade)
			img.set_pixel(x, y, Color(v, v, v * 1.02, 1.0))
	img.generate_mipmaps()
	_carbon_tex = ImageTexture.create_from_image(img)
	return _carbon_tex


static func _deck_material(accent: Color) -> StandardMaterial3D:
	# Grands aplats diagonaux : nez rouge brique, bande prune en travers, arrière bleu nuit,
	# un coin rouge qui revient sur la poupe. Pas de logo.
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var red := Color(0.5, 0.13, 0.13)
	var plum := Color(0.33, 0.12, 0.22)
	var navy := Color(0.19, 0.19, 0.32)
	var line := accent.lightened(0.2)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(sx)
			var d := t + 0.16 * sx
			var c := red.lerp(Color(0.72, 0.2, 0.16), clampf(0.5 - absf(t - 0.25) * 2.0, 0.0, 1.0) * 0.4)
			if d > 0.42:
				c = plum
			if d > 0.62:
				c = navy
			if d > 0.418 and d < 0.424:
				c = line
			var d2 := t - 0.2 * sx
			if d2 > 0.86 and t > 0.7:
				c = red.darkened(0.15)
			c = _deck_decals(c, sx, t, "SLALOM", Color(0.95, 0.93, 0.9), accent.lightened(0.15), Color(0.85, 0.3, 0.2), "100L 238X75")
			if a > 0.93:
				c = c.darkened(0.3)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	add_micro_uv2(m, "peel", 0.45)
	m.roughness = 0.28
	m.metallic_specular = 0.55
	m.clearcoat_enabled = true
	m.clearcoat = 0.6
	m.clearcoat_roughness = 0.15
	return m


## Police bitmap 5 × 7 pour le nom peint sur le pont (seulement les glyphes utiles).
const _GLYPHS := {
	"B": ["1111.", "1...1", "1...1", "1111.", "1...1", "1...1", "1111."],
	"A": [".111.", "1...1", "1...1", "11111", "1...1", "1...1", "1...1"],
	"o": [".....", ".....", ".111.", "1...1", "1...1", "1...1", ".111."],
	"u": [".....", ".....", "1...1", "1...1", "1...1", "1..11", ".11.1"],
	"r": [".....", ".....", "1.11.", "11..1", "1....", "1....", "1...."],
	"c": [".....", ".....", ".1111", "1....", "1....", "1....", ".1111"],
	"k": ["1....", "1....", "1..1.", "1.1..", "11...", "1.1..", "1..1."],
	"e": [".....", ".....", ".111.", "1...1", "11111", "1....", ".1111"],
	"t": [".1...", ".1...", "1111.", ".1...", ".1...", ".1..1", "..11."],
}
const ROCKET_TURQ := Color(0.38, 0.86, 0.84)
const ROCKET_NAME := "BABOU STARSHIPS"


## Pont de la « BABOU STARSHIPS » : nez lie-de-vin, bande diagonale bleu-violet au milieu,
## carbone à l'arrière, petit hexagone au nez et nom peint le long des deux rails avant.
static func _rocket_deck_material() -> StandardMaterial3D:
	var m := _rocket_deck_material_proc()
	# pont peint fourni par remi (même mise en page UV que la texture générée)
	var path := "res://assets/textures/custom/planche_starships_pont.jpg"
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	if t == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
	if t != null:
		m.albedo_texture = t
	return m


static func _rocket_deck_material_proc() -> StandardMaterial3D:
	# Nez turquoise, bandes bleues diagonales superposées sur l'arrière, filets clairs,
	# lettrage STARSHIPS le long du rail, hexagones rouge et bleu au nez.
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var turq := Color(0.36, 0.8, 0.76)
	var blue := Color(0.16, 0.45, 0.78)
	var deep := Color(0.1, 0.3, 0.62)
	var red := Color(0.86, 0.24, 0.2)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(sx)
			var d := t + 0.3 * sx
			var c := turq.lerp(turq.lightened(0.12), clampf(1.0 - t * 2.0, 0.0, 1.0) * 0.4)
			if d > 0.42:
				c = blue
			if d > 0.55 and d < 0.7:
				c = deep
			if d > 0.82:
				c = deep.darkened(0.12)
			if absf(d - 0.42) < 0.004 or absf(d - 0.7) < 0.003:
				c = Color(0.9, 0.97, 0.97)
			# pointe turquoise qui remonte vers le rail de mât
			if absf(sx) < 0.05 and t > 0.4 and t < 0.47:
				c = turq
			c = _deck_decals(c, sx, t, "STARSHIPS", Color(0.78, 0.95, 0.95), red, blue, "100L 234X78")
			if a > 0.93:
				c = c.darkened(0.25)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	add_micro_uv2(m, "peel", 0.45)
	m.roughness = 0.26
	m.metallic_specular = 0.55
	m.clearcoat_enabled = true
	m.clearcoat = 0.7
	m.clearcoat_roughness = 0.12
	return m


## Carène : teinte unie, grand lettrage dans l'axe, hexagones vers le nez, cut-outs rouges
## de chaque côté de la poupe (creusés dans la coque, voir _build_hull).
static func _bottom_material() -> StandardMaterial3D:
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base := Color(0.36, 0.8, 0.76) if _rocket else Color(0.2, 0.2, 0.32)
	var ink := Color(0.16, 0.45, 0.78) if _rocket else Color(0.85, 0.86, 0.9)
	var red := Color(0.86, 0.2, 0.17)
	var L := ROCKET_LENGTH if _rocket else LENGTH
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(sx)
			var c := base
			# lettrage dans l'axe, lu de la poupe vers le nez
			if a < 0.3 and t > 0.22 and t < 0.6:
				if block_text("BABOU", 1.0 - (t - 0.22) / 0.38, (sx + 0.3) / 0.6):
					c = ink
			var p := Vector2(sx * half_width_t(t), t * L)
			if _hex_line(p, Vector2(-0.12, 0.3), 0.055, 0.004) or _hex_line(p, Vector2(-0.12, 0.41), 0.055, 0.004):
				c = ink
			# cut-outs (côté rail, derrière les wings)
			if t > WING_T - 0.004 and a > 0.68:
				c = red
			if a > 0.96:
				c = c.darkened(0.15)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.34
	m.metallic_specular = 0.5
	add_micro_uv2(m, "peel", 0.4)
	return m


const PAD_FRONT_SLALOM := Color(0.2, 0.23, 0.34)
const PAD_FRONT_ROCKET := Color(0.12, 0.4, 0.44)
const PAD_BACK_ROCKET := Color(0.78, 0.2, 0.2)

## Pad EVA à losanges (texture répétée, UV en mètres x 5,5) : losanges bombés à rainures
## profondes (normal map), petits picots dans chaque losange, grain de mousse.
static func _pad_material(col: Color) -> StandardMaterial3D:
	var w := 128
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var groove := col.darkened(0.45)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in w:
		var v := (float(y) + 0.5) / w
		for x in w:
			var u := (float(x) + 0.5) / w
			# losanges : deux familles de rainures à ±60°
			var g1 := fposmod(u * 4.0 + v * 2.0, 1.0)
			var g2 := fposmod(u * 4.0 - v * 2.0, 1.0)
			var e := minf(minf(g1, 1.0 - g1), minf(g2, 1.0 - g2))
			var h := smoothstep(0.03, 0.16, e)
			# picot central de chaque losange
			var cu := g1 - 0.5
			var cv := g2 - 0.5
			var dot := 1.0 - smoothstep(0.06, 0.12, sqrt(cu * cu + cv * cv))
			h = h * 0.8 + 0.2 * dot * h
			var grain := rng.randf_range(-0.04, 0.04)
			var c := groove.lerp(col.lightened(0.06), h)
			c = c.lightened(0.1 * dot).darkened(maxf(0.0, -grain))
			img.set_pixel(x, y, c)
			var hv := clampf(h + grain * 0.5, 0.0, 1.0)
			hgt.set_pixel(x, y, Color(hv, hv, hv))
	img.generate_mipmaps()
	hgt.bump_map_to_normal_map(6.0)
	hgt.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(hgt)
	m.normal_scale = 1.4
	m.texture_repeat = true
	m.roughness = 0.93
	m.metallic_specular = 0.25
	return m


## Chant et chanfrein des pads : EVA brut, plus sombre, mat.
static func _pad_edge_material(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.3)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.97
	m.metallic_specular = 0.15
	return m


# ---------------------------------------------------------------------------
# Lettrage des décos (police bloc 5 x 7, marques inventées)
# ---------------------------------------------------------------------------
const GLYPHS := {
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
	"0": ["01110", "10011", "10101", "10101", "10101", "11001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}


## Vrai si (a, b) dans [0,1]² tombe sur un pixel plein du texte (a le long du texte, b = 1 en
## haut des lettres), en italique.
const DECAL_FILES := {"SHOTSAIL": "shotsail", "STARSHIPS": "starships", "SLALOM": "slalom",
		"BABOU": "babou", "100L 238X75": "spec_slalom", "100L 234X78": "spec_rocket",
		"5.8": "size_58", "6.8": "size_68", "7.8": "size_78", "8.4": "size_84"}
static var _decal_img := {}


## Masque du texte rendu dans la police Designer (assets/decals/*.png, générés depuis
## assets/fonts/Designer.otf), ou null si absent.
static func _decal(text: String) -> Image:
	if _decal_img.has(text):
		return _decal_img[text]
	var img: Image = null
	if DECAL_FILES.has(text):
		var path := "res://assets/decals/%s.png" % DECAL_FILES[text]
		# ressource importée (marche aussi à l'export) ; fichier brut seulement en secours
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				img = tex.get_image()
		if img == null and FileAccess.file_exists(path):
			img = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and img.is_compressed():
			img = img.duplicate()
			img.decompress()
		if img != null and img.is_empty():
			img = null
	_decal_img[text] = img
	return img


static func block_text(text: String, a: float, b: float) -> bool:
	var dimg := _decal(text)
	if dimg != null:
		if a < 0.0 or a >= 1.0 or b < 0.0 or b >= 1.0:
			return false
		var px := clampi(int(a * dimg.get_width()), 0, dimg.get_width() - 1)
		var py := clampi(int((1.0 - b) * dimg.get_height()), 0, dimg.get_height() - 1)
		return dimg.get_pixel(px, py).r > 0.5
	var n := text.length()
	var cols := n * 6 - 1
	a += (b - 0.5) * 0.06
	if a < 0.0 or a >= 1.0 or b < 0.0 or b >= 1.0:
		return false
	var cx := int(a * cols)
	@warning_ignore("integer_division")
	var gi := cx / 6
	var gx := cx % 6
	if gx == 5:
		return false
	var gy := clampi(int((1.0 - b) * 7.0), 0, 6)
	var g: Array = GLYPHS.get(text[gi], GLYPHS[" "])
	return String(g[gy])[gx] == "1"


## Contour d'hexagone (centre c, rayon r, épaisseur e), coordonnées en mètres.
static func _hex_line(p: Vector2, c: Vector2, r: float, e: float) -> bool:
	var q := (p - c).abs()
	var d := maxf(q.x * 0.866 + q.y * 0.5, q.y) - r
	return absf(d) < e


static func _hex_fill(p: Vector2, c: Vector2, r: float) -> bool:
	var q := (p - c).abs()
	return maxf(q.x * 0.866 + q.y * 0.5, q.y) < r


## Décos communes au pont : motif d'hexagones au nez, lettrage le long du rail tribord,
## marquages techniques, filet le long du rail. sx = -1..1 (largeur), t = 0 nez .. 1 poupe.
static func _deck_decals(c: Color, sx: float, t: float, name: String, ink: Color, hexa: Color, hexb: Color, spec: String) -> Color:
	var _hw := ROCKET_HALF_W if _rocket else HALF_W
	var L := ROCKET_LENGTH if _rocket else LENGTH
	var p := Vector2(sx * half_width_t(t), t * L)
	# motif du nez : trois hexagones (un plein, deux en contour), côté bâbord
	var hc := Vector2(-0.11, 0.3)
	if _hex_fill(p, hc + Vector2(-0.07, 0.0), 0.06):
		c = hexb
	if _hex_line(p, hc, 0.06, 0.005) or _hex_line(p, hc + Vector2(0.035, 0.104), 0.06, 0.005):
		c = hexa
	if _hex_fill(p, hc + Vector2(0.035, 0.104), 0.035):
		c = hexa
	# grand lettrage le long du rail tribord, lu de la poupe vers le nez
	if sx > 0.46 and sx < 0.8 and t > 0.17 and t < 0.52:
		if block_text(name, 1.0 - (t - 0.17) / 0.35, (0.8 - sx) / 0.34):
			c = ink
	# marquages techniques (volume, dimensions) devant le pad arrière, côté tribord
	if sx > 0.18 and sx < 0.62 and t > 0.775 and t < 0.795:
		if block_text(spec, (sx - 0.18) / 0.44, 1.0 - (t - 0.775) / 0.02):
			c = ink
	# marque BABOU en travers, à bâbord du rail de mât
	if sx > -0.62 and sx < -0.14 and t > 0.5 and t < 0.525:
		if block_text("BABOU", (sx + 0.62) / 0.48, 1.0 - (t - 0.5) / 0.025):
			c = ink
	# filet le long du rail
	var a := absf(sx)
	if a > 0.86 and a < 0.875:
		c = hexa
	return c

# ---------------------------------------------------------------------------
# Micro-relief PBR (normal maps et rugosité très légères, procédurales)
# ---------------------------------------------------------------------------
static var _micro_cache := {}
static var _white_tex: ImageTexture


## kind : "peel" (peau d'orange du vernis), "weave" (trame monofilm / dacron),
## "carbon" (sergé de carbone), "grain" (grain fin : caoutchouc, néoprène, plastique).
static func micro_height(kind: String) -> Image:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var fn := FastNoiseLite.new()
	fn.seed = kind.hash() & 0xffff
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.09 if kind == "peel" else 0.25
	for y in n:
		for x in n:
			var h := 0.5
			# bruit périodique (tuile sans couture) : mélange de 4 échantillons décalés
			var fx := float(x) / n
			var fy := float(y) / n
			var nz := fn.get_noise_2d(x, y) * (1.0 - fx) * (1.0 - fy) + fn.get_noise_2d(x - n, y) * fx * (1.0 - fy) \
					+ fn.get_noise_2d(x, y - n) * (1.0 - fx) * fy + fn.get_noise_2d(x - n, y - n) * fx * fy
			match kind:
				"peel":
					h = 0.5 + 0.5 * nz
				"weave":
					var wx := absf(sin(PI * x / 4.0))
					var wy := absf(sin(PI * y / 4.0))
					@warning_ignore("integer_division")
					var chk := 1.0 if (int(x / 4) + int(y / 4)) % 2 == 0 else -1.0
					h = 0.5 + 0.22 * (wx - wy) * chk + 0.12 * nz
				"carbon":
					var tw := fposmod(float(x + y) / 8.0, 1.0)
					@warning_ignore("integer_division")
					var dir := (int(x / 8) + int(y / 8)) % 2
					h = 0.5 + 0.3 * (sin(TAU * tw) if dir == 0 else cos(TAU * tw)) + 0.08 * nz
				_:
					h = 0.5 + 0.45 * nz
			h = clampf(h, 0.0, 1.0)
			img.set_pixel(x, y, Color(h, h, h))
	return img


static func micro_normal(kind: String, strength: float) -> ImageTexture:
	var key := "%s_%.2f" % [kind, strength]
	if _micro_cache.has(key):
		return _micro_cache[key]
	var img := micro_height(kind)
	img.bump_map_to_normal_map(strength)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_micro_cache[key] = t
	return t


static func micro_rough(kind: String, base: float, amp: float) -> ImageTexture:
	var key := "r_%s_%.2f_%.2f" % [kind, base, amp]
	if _micro_cache.has(key):
		return _micro_cache[key]
	var img := micro_height(kind)
	for y in img.get_height():
		for x in img.get_width():
			var v := clampf(base + (img.get_pixel(x, y).r - 0.5) * amp, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_micro_cache[key] = t
	return t


## Micro-relief en couche de détail sur l'UV2 (garde l'albedo de l'UV1 intact).
static func add_micro_uv2(m: StandardMaterial3D, kind: String, strength: float) -> void:
	if _white_tex == null:
		var w := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		w.fill(Color(1, 1, 1))
		_white_tex = ImageTexture.create_from_image(w)
	m.detail_enabled = true
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = _white_tex
	m.detail_normal = micro_normal(kind, strength)
	m.texture_repeat = true


## Micro-relief triplanaire (matériaux sans texture d'albedo : couleur unie ou de sommet).
static func add_micro_tri(m: StandardMaterial3D, kind: String, strength: float, scale: float, rough_amp: float = 0.12) -> void:
	m.normal_enabled = true
	m.normal_texture = micro_normal(kind, strength)
	m.normal_scale = 0.6
	m.roughness_texture = micro_rough(kind, m.roughness, rough_amp)
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(scale, scale, scale)
	m.texture_repeat = true

# ---------------------------------------------------------------------------
# Carbone tissé (Fabric004, ambientCG, CC0) : assets/textures/carbon
# ---------------------------------------------------------------------------

static var _carbon_cache := {}

static func _carbon_texture(name: String) -> Texture2D:
	if _carbon_cache.has(name):
		return _carbon_cache[name]
	var path := "res://assets/textures/carbon/carbon_%s.jpg" % name
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	if t == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
	_carbon_cache[name] = t
	return t

## Matériau carbone verni, triplanaire. force : tout le maillage en carbone ; sinon seuls
## les sommets à alpha < 0,5 le sont. scale : répétitions de la trame par mètre.
static func carbon_material(scale: float, force: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/carbon.gdshader")
	m.set_shader_parameter("tex_color", _carbon_texture("color"))
	m.set_shader_parameter("tex_normal", _carbon_texture("normalgl"))
	m.set_shader_parameter("tex_rough", _carbon_texture("roughness"))
	m.set_shader_parameter("uv_scale", scale)
	m.set_shader_parameter("force_carbon", 1.0 if force else 0.0)
	return m


## Cache des matériaux peints pixel par pixel (pont, carène) : changer d'aileron ou de
## planche dans l'écran Matériel ne repeint plus ~1 Mpixel à chaque clic.
static var _mat_cache := {}
static func _mat_cached(kind: String, col: Color) -> StandardMaterial3D:
	var key := kind + "|" + col.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m: StandardMaterial3D
	if kind == "rocket_deck":
		m = _rocket_deck_material()
	elif kind == "bottom":
		m = _bottom_material()
	elif kind == "pad":
		m = _pad_material(col)
	elif kind == "pad_edge":
		m = _pad_edge_material(col)
	else:
		m = _deck_material(col)
	_mat_cache[key] = m
	return m
