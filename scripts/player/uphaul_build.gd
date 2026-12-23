extends RefCounted
## Construction du maillage du tire-veille (extraite d'uphaul.gd le 22 déc. pour tourner dans un fil
## de travail : 46 ms par reconstruction sur le thread principal faisaient tomber le jeu à 13 FPS).
## Une instance = une construction : on remplit p / lod / ruffle / bottom_anchor, on appelle run(),
## puis on lit `arrays` (4 surfaces, une par matière), tape_mid et tape_t. N'utilise aucun nœud.
## Tangentes calculées ici (au lieu de SurfaceTool.generate_tangents, 20 ms de mikktspace).

const N := 16
const SHEATH_R := 0.0135
const CORD_R := 0.0038
const TAPE_LEN := 0.19
const STOP_LEN := 0.040
const STOP_TOP_S := 0.075
const STOP_BOT_S := 0.085
const FOOT_MAST_R := 0.0245

var p := PackedVector3Array()      # noeuds de la corde
var lod := 0
var ruffle := 1.0
var bottom_anchor := Vector3.ZERO
var arrays: Array = []              # 4 x Array (tableaux de surface), vide si rien
var tape_mid := Transform3D.IDENTITY
var tape_t := Vector3.DOWN
var _vcd := {}
const TW := 1.0                    # signe de la binormale (réglé par comparaison avec mikktspace)

## Spline de Catmull-Rom à travers les noeuds : points et abscisse curviligne.
func _sample(count: int) -> Array:
	var pts := PackedVector3Array()
	var segs := N - 1
	for k in count:
		var f := float(k) / float(count - 1) * segs
		var i := mini(int(f), segs - 1)
		var u := f - float(i)
		var p0 := p[maxi(i - 1, 0)]
		var p1 := p[i]
		var p2 := p[i + 1]
		var p3 := p[mini(i + 2, N - 1)]
		pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u))
	var s := PackedFloat32Array()
	s.append(0.0)
	for k in range(1, count):
		s.append(s[k - 1] + pts[k].distance_to(pts[k - 1]))
	return [pts, s]


func _at(pts: PackedVector3Array, s: PackedFloat32Array, d: float) -> Vector3:
	d = clampf(d, 0.0, s[s.size() - 1])
	var lo := 0
	var hi := s.size() - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if s[m] <= d:
			lo = m
		else:
			hi = m
	var u := 0.0 if s[hi] == s[lo] else (d - s[lo]) / (s[hi] - s[lo])
	return pts[lo].lerp(pts[hi], u)


func _tan(pts: PackedVector3Array, s: PackedFloat32Array, d: float) -> Vector3:
	return (_at(pts, s, d + 0.004) - _at(pts, s, d - 0.004)).normalized()


## Tube le long de [d0, d1] (abscisses sur la corde). rfn(d) -> Vector2(rx, ry) ; cfn(d, a) -> Color.
## Repère transporté parallèlement ; (rx, ry) : demi-axes dans (side, nrm).
func _take(st: SurfaceTool, n: int) -> int:
	var b: int = _vcd.get(st, 0)
	_vcd[st] = b + n
	return b


func _tube(st: SurfaceTool, pts: PackedVector3Array, s: PackedFloat32Array, d0: float, d1: float,
		step: float, sides: int, rfn: Callable, cfn: Callable, side_hint: Vector3,
		uv_u := 1.0, uv_v := 20.0, swap := false) -> void:
	var rings := maxi(int(ceil((d1 - d0) / step)), 2)
	var t0 := _tan(pts, s, d0)
	var side := (side_hint - t0 * side_hint.dot(t0)).normalized()
	var prev_t := t0
	var base := _take(st, (rings + 1) * (sides + 1))
	var ring_pos: Array = []
	for r in rings + 1:
		var d := lerpf(d0, d1, float(r) / float(rings))
		var t := _tan(pts, s, d)
		var axis := prev_t.cross(t)
		if axis.length() > 1e-6:
			side = side.rotated(axis.normalized(), prev_t.angle_to(t))
		prev_t = t
		var nrm := t.cross(side).normalized()
		side = nrm.cross(t).normalized()
		var c := _at(pts, s, d)
		ring_pos.append([c, side, nrm, Vector2.ZERO, d, t])
	for r in rings + 1:
		var e: Array = ring_pos[r]
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			var rr: Vector2 = rfn.call(e[4], a)
			var ca := cos(a)
			var sa := sin(a)
			var off: Vector3 = e[1] * (ca * rr.x) + e[2] * (sa * rr.y)
			st.set_color(cfn.call(e[4], a))
			var uvp := Vector2(absf(a / PI - 1.0) * uv_u, (e[4] as float) * uv_v)
			st.set_uv(Vector2(uvp.y, uvp.x) if swap else uvp)
			st.set_normal((e[1] * (ca * rr.y) + e[2] * (sa * rr.x)).normalized())
			# tangente = sens des u croissants : le long de d si swap, sinon autour de la section
			var tg: Vector3
			var tw := TW
			if swap:
				tg = e[5]
				if a < PI:
					tw = -TW
			else:
				tw = -TW
				tg = (e[1] * (-sa * rr.x) + e[2] * (ca * rr.y)).normalized()
				if a < PI:
					tg = -tg
					tw = TW
			st.set_tangent(Plane(tg, tw))
			st.add_vertex((e[0] as Vector3) + off)
	for r in rings:
		for j in sides:
			var i0 := base + r * (sides + 1) + j
			var i1 := i0 + 1
			var i2 := i0 + sides + 1
			var i3 := i2 + 1
			st.add_index(i0)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i3)


## Gaine froncée : rayon qui ondule, plis irréguliers, vallées plus sombres.
func _ruffle_phase(d: float) -> float:
	return TAU * (d / 0.026 + 0.45 * sin(d * 3.9) + 0.22 * sin(d * 11.3) + 0.15 * sin(d * 27.0 + 1.0))



func run() -> void:
	if p.size() != N:
		return
	var smp := _sample(120)
	var pts: PackedVector3Array = smp[0]
	var s: PackedFloat32Array = smp[1]
	var L: float = s[s.size() - 1]
	# 4 surfaces, une par matière PBR : 0 gaine (Fabric085), 1 ruban (Fabric079), 2 cordelette (Rope002), 3 caoutchouc (Rubber004)
	var sts: Array[SurfaceTool] = []
	for _i in 4:
		var t := SurfaceTool.new()
		t.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts.append(t)
	var st_sh := sts[0]
	var st_rb := sts[1]
	var st_cd := sts[2]
	var st_ru := sts[3]
	_vcd.clear()
	var side_hint := Vector3.RIGHT
	var d_top := STOP_TOP_S
	var d_bot := L - STOP_BOT_S
	var amp := 0.27 * ruffle
	var qs := 1.0 if lod == 0 else 2.0       # LOD : anneaux deux fois plus espacés, moins de côtés
	var lsd := 1 if lod == 0 else 2
	var white := func(_d: float, _a: float) -> Color: return Color(1, 1, 1)
	var cord_r := func(_d: float, _a: float) -> Vector2: return Vector2(CORD_R, CORD_R)

	# 1. cordelette haute (jusqu'à la butée)
	_tube(st_cd, pts, s, 0.0, d_top + 0.004, 0.006, 6, cord_r, white, side_hint, 0.5, 41.0)
	# 2. butée haute : bloc moulé aplati
	var stop := func(d0: float) -> Callable:
		return func(d: float, _a: float) -> Vector2:
			var u := clampf((d - d0) / STOP_LEN, 0.0, 1.0)
			var e := pow(sin(PI * u), 0.3)
			return Vector2(lerpf(CORD_R, 0.0205, e), lerpf(CORD_R, 0.0145, e))
	var stop_col := func(_d: float, a: float) -> Color:
		return Color(0.7, 0.7, 0.7) if absf(sin(a * 2.0)) > 0.96 else Color(1, 1, 1)
	_tube(st_ru, pts, s, d_top, d_top + STOP_LEN, 0.003, 12, stop.call(d_top), stop_col, side_hint, 0.3, 8.0)

	# 3. ruban en ligne avec logo, collet, gaine froncée entre les deux butées
	var d_r0 := d_top + STOP_LEN - 0.002
	var d_r1 := d_r0 + TAPE_LEN
	var d_a := d_r1 + 0.012
	var d_b := d_bot - 0.002
	var rfn := func(d: float, a: float) -> Vector2:
		var ph := _ruffle_phase(d) + 0.5 * cos(a + d * 6.0)
		var f := pow(absf(fposmod(ph / TAU, 1.0) * 2.0 - 1.0), 1.15)
		var edge := smoothstep(d_a, d_a + 0.03, d) * smoothstep(d_b, d_b - 0.03, d)
		var irr := 0.55 + 0.45 * sin(d * 71.0) + 0.35 * sin(d * 37.0 + 2.0 + a)   # amplitude de chaque pli irrégulière
		var r := SHEATH_R * (0.78 + amp * 1.25 * f * clampf(irr, 0.25, 1.5) * (0.5 + 0.5 * edge))
		r *= 1.0 + 0.1 * sin(a * 2.0 + d * 17.0 + sin(d * 23.0))
		return Vector2(r, r)
	var cfn := func(d: float, a: float) -> Color:
		# fonds de plis un peu plus sombres : multiplie la texture de tissu
		var f := pow(absf(fposmod((_ruffle_phase(d) + 0.5 * cos(a + d * 6.0)) / TAU, 1.0) * 2.0 - 1.0), 1.15)
		var m := 0.62 + 0.38 * f
		return Color(m, m, m)
	var tape_r := func(d: float, _a: float) -> Vector2:
		var e := smoothstep(d_r0, d_r0 + 0.012, d) * smoothstep(d_r1, d_r1 - 0.012, d)
		return Vector2(lerpf(0.0100, 0.0225, e), lerpf(0.0065, 0.0033, e))
	var tape_c := func(_d: float, a: float) -> Color:
		return Color(1, 1, 1) if absf(cos(a)) < 0.8 else Color(0.55, 0.55, 0.55)   # ourlet plus sombre
	# trame du ruban dans le sens de la longueur : u = abscisse, v = tour
	_tube(st_rb, pts, s, d_r0, d_r1, 0.004, 14, tape_r, tape_c, side_hint, 0.35, 4.0, true)
	# repère du logo : x le long du ruban (vers le bas), z vers l'extérieur (face visible), suit l'inclinaison du brin
	var tm := _at(pts, s, (d_r0 + d_r1) * 0.5)
	var tt := _tan(pts, s, (d_r0 + d_r1) * 0.5)
	var sd := (side_hint - tt * side_hint.dot(tt)).normalized()
	var zz := -tt.cross(sd)
	tape_mid = Transform3D(Basis(tt, zz.cross(tt), zz), tm)
	tape_t = _tan(pts, s, (d_r0 + d_r1) * 0.5)
	_tube(st_ru, pts, s, d_r1 - 0.004, d_a + 0.006, 0.003, 10, func(_d: float, _a: float) -> Vector2: return Vector2(0.0225, 0.0150), white, side_hint, 0.3, 8.0)
	_tube(st_sh, pts, s, d_a, d_b, 0.004 * qs, 18 / lsd, rfn, cfn, side_hint, 0.25, 3.75)
	# 4. butée basse
	_tube(st_ru, pts, s, d_bot, d_bot + STOP_LEN, 0.003, 12, stop.call(d_bot), stop_col, side_hint, 0.3, 8.0)
	# 5. cordelette basse (un seul trait jusqu'au pied de mât)
	_tube(st_cd, pts, s, d_bot + STOP_LEN - 0.004, L, 0.006, 6, cord_r, white, side_hint, 0.5, 41.0)
	# 6. plus de boucle haute : la cordelette part d'un espace entre le wishbone et le mât
	# 7. boucle basse : la cordelette fait le tour du mât à la zone réduite du pied
	_foot_loop(st_cd, bottom_anchor)

	for i in 4:
		arrays.append(sts[i].commit_to_arrays())


func _poly_tube(st: SurfaceTool, line: PackedVector3Array, r: float, col: Color) -> void:
	var n := line.size()
	var side := Vector3.UP
	var prev_t := (line[1] - line[0]).normalized()
	side = (side - prev_t * side.dot(prev_t)).normalized()
	var sides := 6
	var base := _take(st, n * (sides + 1))
	var verts: Array = []
	for i in n:
		var t := (line[mini(i + 1, n - 1)] - line[maxi(i - 1, 0)]).normalized()
		var ax := prev_t.cross(t)
		if ax.length() > 1e-6:
			side = side.rotated(ax.normalized(), prev_t.angle_to(t))
		prev_t = t
		var nrm := t.cross(side).normalized()
		side = nrm.cross(t).normalized()
		verts.append([line[i], side, nrm])
	for i in n:
		var e: Array = verts[i]
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			var k := 0.5 + 0.5 * sin(a * 3.0 + float(i) * 1.9)
			st.set_color(Color(1.0, 1.0, 1.0).lerp(Color(0.7, 0.7, 0.7), k * 0.0))
			st.set_uv(Vector2(float(j) / float(sides), float(i) * 0.4))
			st.set_normal((e[1] * cos(a) + e[2] * sin(a)).normalized())
			var tg2: Vector3 = (e[1] * -sin(a) + e[2] * cos(a)).normalized()
			st.set_tangent(Plane(tg2, -TW))
			st.add_vertex((e[0] as Vector3) + (e[1] * cos(a) + e[2] * sin(a)) * r)
	for i in n - 1:
		for j in sides:
			var i0 := base + i * (sides + 1) + j
			var i2 := i0 + sides + 1
			st.add_index(i0)
			st.add_index(i2)
			st.add_index(i0 + 1)
			st.add_index(i0 + 1)
			st.add_index(i2)
			st.add_index(i2 + 1)






## Boucle de cordelette serrée autour du mât (zone réduite du pied, rayon 21,5 mm) : le point d'attache

## Boucle de cordelette serrée autour du mât.
func _foot_loop(st: SurfaceTool, at: Vector3) -> void:
	var rr := FOOT_MAST_R + CORD_R
	var c := at + Vector3(0.0, 0.0, rr)
	var ring := PackedVector3Array()
	var n := 24
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		ring.append(c + Vector3(sin(a), 0.0, -cos(a)) * rr + Vector3(0.0, 0.004 * sin(a), 0.0))
	_poly_tube(st, ring, CORD_R * 1.05, Color(1, 1, 1))

