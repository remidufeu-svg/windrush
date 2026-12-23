extends RefCounted
## Zodiac de sécurité du comité de course (semi-rigide) : deux boudins d'un seul tenant (balayage d'un cercle le long d'un contour
## en U, rayon variable, bouts arrière arrondis), plancher, tableau arrière, moteur hors-bord avec hélice, console avec pare-brise
## et volant, banquette, jerrican, bout de lèvres le long des boudins, valves, anneau d'étrave, pilote en gilet orange, drapeau
## orange à l'arrière. 4,6 m x 2 m, proue vers -Z, y = 0 à la flottaison. build(root) renvoie les pivots de pavillons.

const Batch := preload("res://scripts/world/boat_batch.gd")
const CR := preload("res://scripts/world/committee_rig.gd")

const L := 4.6
const Z_STERN := 2.15       # arrière des boudins
const Z_BOW := -2.45        # pointe de l'étrave
const W := 0.74             # axe des boudins, demi-largeur au maître-bau
const R_TUBE := 0.27
const TUBE_Y := 0.17
const FLOOR_Y := 0.10

static var _tube: StandardMaterial3D
static var _tube_dark: StandardMaterial3D
static var _floor: StandardMaterial3D
static var _white: StandardMaterial3D
static var _eng: StandardMaterial3D
static var _eng_dark: StandardMaterial3D
static var _metal: StandardMaterial3D
static var _rope: StandardMaterial3D
static var _glass: StandardMaterial3D
static var _vest: StandardMaterial3D
static var _jacket: StandardMaterial3D
static var _skin: StandardMaterial3D
static var _tank: StandardMaterial3D
static var _seat: StandardMaterial3D


static func _tex(nm: String) -> Texture2D:
	var p := "res://assets/textures/boat/%s.jpg" % nm
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	return null


static func _std(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _mats() -> void:
	if _tube != null:
		return
	_tube = _std(Color(0.44, 0.46, 0.48), 0.62)
	var n := _tex("rib_rubber_n")
	if n != null:
		_tube.normal_enabled = true
		_tube.normal_texture = n
		_tube.normal_scale = 0.7
		_tube.roughness_texture = _tex("rib_rubber_r")
		_tube.uv1_scale = Vector3(2.0, 1.0, 1.0)
	_tube_dark = _std(Color(0.12, 0.12, 0.13), 0.7)
	_floor = _std(Color(0.70, 0.72, 0.72), 0.75)
	if n != null:
		_floor.normal_enabled = true
		_floor.normal_texture = n
		_floor.normal_scale = 1.0
		_floor.uv1_triplanar = true
		_floor.uv1_scale = Vector3(1.5, 1.5, 1.5)
	_white = _std(Color(0.90, 0.91, 0.90), 0.35)
	_eng = _std(Color(0.80, 0.82, 0.84), 0.32)
	_eng_dark = _std(Color(0.10, 0.10, 0.11), 0.5)
	_metal = _std(Color(0.78, 0.80, 0.81), 0.3, 0.9)
	_rope = _std(Color(0.88, 0.86, 0.78), 0.95)
	_glass = _std(Color(0.35, 0.45, 0.5, 0.35), 0.08)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vest = _std(Color(0.95, 0.36, 0.04), 0.7)
	_jacket = _std(Color(0.08, 0.12, 0.22), 0.7)
	_skin = _std(Color(0.78, 0.58, 0.45), 0.6)
	_tank = _std(Color(0.78, 0.10, 0.08), 0.55)
	_seat = _std(Color(0.14, 0.14, 0.15), 0.65)


## Demi-largeur de l'axe des boudins à l'abscisse z (1 = pleine largeur).
static func _f(z: float) -> float:
	var z0 := -0.15
	if z >= z0:
		return 1.0
	var s := clampf((z0 - z) / (z0 - Z_BOW), 0.0, 1.0)
	return pow(maxf(1.0 - s * s, 0.0), 0.62)


static func _lift(z: float) -> float:
	var z0 := -0.9
	if z >= z0:
		return 0.0
	var s := clampf((z0 - z) / (z0 - Z_BOW), 0.0, 1.0)
	return 0.17 * s * s


## Contour en U des boudins : de l'arrière bâbord à l'arrière tribord en passant par l'étrave. Points {p, t(angente), r}.
static func _path() -> Array:
	var pts: Array = []
	var n := 56
	# bâbord (x < 0) : de l'arrière vers l'avant
	var zs: Array = []
	for i in n + 1:
		var u := float(i) / n
		# plus dense vers l'étrave où la courbe tourne
		var z := lerpf(Z_STERN, Z_BOW, pow(u, 0.85))
		zs.append(z)
	for z in zs:
		pts.append(Vector3(-W * _f(z), TUBE_Y + _lift(z), z))
	for i in range(zs.size() - 2, -1, -1):
		var z: float = zs[i]
		pts.append(Vector3(W * _f(z), TUBE_Y + _lift(z), z))
	return pts


static func _radius(i: int, count: int, z: float) -> float:
	# rayon : plein sur la longueur, s'affine aux bouts arrière (cône), un peu plus gros vers l'étrave
	var base := R_TUBE
	var tail := clampf((Z_STERN - z) / 0.55, 0.0, 1.0)     # 0 à l'arrière, 1 après 55 cm
	var r := base * lerpf(0.78, 1.0, smoothstep(0.0, 1.0, tail))
	var bow := clampf((-0.6 - z) / 1.2, 0.0, 1.0)
	r *= 1.0 + 0.05 * bow
	return r


static func _tube_mesh(pts: Array) -> ArrayMesh:
	var seg := 14
	var cnt := pts.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []   # chaque anneau : Array de [pos, normal, uv]
	var acc := 0.0
	var all: Array = []
	# prolongement arrondi aux deux bouts : trois anneaux de rayon décroissant le long de la tangente
	var seq: Array = []     # {p, t, r, v}
	var tan_first: Vector3 = (pts[1] - pts[0]).normalized()
	var tan_last: Vector3 = (pts[cnt - 1] - pts[cnt - 2]).normalized()
	var r0 := _radius(0, cnt, (pts[0] as Vector3).z)
	for k in range(4, 0, -1):
		var a := float(k) / 4.0
		var rr := r0 * sqrt(maxf(1.0 - a * a, 0.0))
		seq.append({"p": pts[0] - tan_first * r0 * a * 0.9, "t": tan_first, "r": maxf(rr, 0.004)})
	for i in cnt:
		var t: Vector3
		if i == 0:
			t = pts[1] - pts[0]
		elif i == cnt - 1:
			t = pts[i] - pts[i - 1]
		else:
			t = pts[i + 1] - pts[i - 1]
		seq.append({"p": pts[i], "t": t.normalized(), "r": _radius(i, cnt, (pts[i] as Vector3).z)})
	var r1 := _radius(cnt - 1, cnt, (pts[cnt - 1] as Vector3).z)
	for k in range(1, 5):
		var a := float(k) / 4.0
		var rr := r1 * sqrt(maxf(1.0 - a * a, 0.0))
		seq.append({"p": pts[cnt - 1] + tan_last * r1 * a * 0.9, "t": tan_last, "r": maxf(rr, 0.004)})
	var vs: Array = []
	for i in seq.size():
		if i > 0:
			acc += ((seq[i].p as Vector3) - (seq[i - 1].p as Vector3)).length()
		vs.append(acc)
	for i in seq.size():
		var t: Vector3 = seq[i].t
		var nrm := Vector3.UP.cross(t).normalized()      # horizontal, vers bâbord/tribord selon le sens
		if nrm.length() < 0.01:
			nrm = Vector3.RIGHT
		var ring: Array = []
		for j in seg + 1:
			var th := TAU * float(j) / seg
			var d := nrm * cos(th) + Vector3.UP * sin(th)
			ring.append([(seq[i].p as Vector3) + d * float(seq[i].r), d, Vector2(float(j) / seg, float(vs[i]) / 1.4)])
		rings.append(ring)
	for i in rings.size() - 1:
		for j in seg:
			var a: Array = rings[i][j]
			var b: Array = rings[i][j + 1]
			var c: Array = rings[i + 1][j + 1]
			var d: Array = rings[i + 1][j]
			for q in [a, d, b, b, d, c]:
				st.set_normal(q[1])
				st.set_uv(q[2])
				st.add_vertex(q[0])
	st.generate_tangents()
	return st.commit()


## Prisme à partir d'une bande (z, demi-largeur) : dessus, dessous, flancs.
static func _prism(zs: Array, hw: Array, y_top: float, y_bot: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := zs.size()
	for i in n - 1:
		var z0: float = zs[i]
		var z1: float = zs[i + 1]
		var a0: float = hw[i]
		var a1: float = hw[i + 1]
		# dessus (normale +Y)
		_quad(st, Vector3(-a0, y_top, z0), Vector3(a0, y_top, z0), Vector3(a1, y_top, z1), Vector3(-a1, y_top, z1), Vector3.UP)
		# dessous
		_quad(st, Vector3(a0, y_bot, z0), Vector3(-a0, y_bot, z0), Vector3(-a1, y_bot, z1), Vector3(a1, y_bot, z1), Vector3.DOWN)
		# flancs
		var nl := Vector3(-1.0, 0.0, 0.0)
		_quad(st, Vector3(-a0, y_bot, z0), Vector3(-a0, y_top, z0), Vector3(-a1, y_top, z1), Vector3(-a1, y_bot, z1), nl)
		_quad(st, Vector3(a0, y_top, z0), Vector3(a0, y_bot, z0), Vector3(a1, y_bot, z1), Vector3(a1, y_top, z1), -nl)
	# arrière
	var ha: float = hw[0]
	_quad(st, Vector3(ha, y_bot, zs[0]), Vector3(-ha, y_bot, zs[0]), Vector3(-ha, y_top, zs[0]), Vector3(ha, y_top, zs[0]), Vector3(0, 0, 1))
	st.generate_tangents()
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var uvs := [Vector2(a.x + a.z * 0.0, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), Vector2(d.x, d.z)]
	for q in [[a, 0], [c, 2], [b, 1], [a, 0], [d, 3], [c, 2]]:
		st.set_normal(n)
		st.set_uv(uvs[q[1]])
		st.add_vertex(q[0])


static func build(root: Node3D) -> Array:
	_mats()
	var flags: Array = []
	var b := Batch.new()
	var pts := _path()
	var tube_mi := MeshInstance3D.new()
	tube_mi.name = "Boudins"
	tube_mi.mesh = _tube_mesh(pts)
	tube_mi.material_override = _tube
	tube_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tube_mi.visibility_range_end = 450.0
	root.add_child(tube_mi)
	# plancher et coque sous les boudins
	var zs: Array = []
	var hw: Array = []
	for i in 21:
		var z := lerpf(Z_STERN - 0.05, Z_BOW + 0.25, float(i) / 20.0)
		zs.append(z)
		hw.append(maxf(W * _f(z) - R_TUBE * 0.55, 0.05))
	var fl := MeshInstance3D.new()
	fl.name = "Plancher"
	fl.mesh = _prism(zs, hw, FLOOR_Y + 0.02, -0.12)
	fl.material_override = _floor
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fl.visibility_range_end = 450.0
	root.add_child(fl)
	# tableau arrière : planche blanche entre les boudins
	b.box(Vector3(0.0, 0.34, Z_STERN - 0.04), Vector3(2.0 * W * 0.93, 0.50, 0.09), _white)
	b.box(Vector3(0.0, 0.60, Z_STERN - 0.04), Vector3(2.0 * W * 0.93, 0.03, 0.12), _eng_dark)
	# fond d'étrave : écran et banc avant
	b.box(Vector3(0.0, FLOOR_Y + 0.22, -1.0), Vector3(1.0, 0.26, 0.34), _seat)
	# cordage de vie : ligne qui court le long des deux boudins, oeillets tous les 80 cm
	_grab_line(b, pts)
	# valves et anneau d'étrave
	for s in [-1.0, 1.0]:
		b.tube(Vector3(s * (W - 0.05), TUBE_Y + R_TUBE - 0.03, 1.45), Vector3(s * (W - 0.05), TUBE_Y + R_TUBE + 0.04, 1.45), 0.02, 0.014, _metal, 8)
		b.tube(Vector3(s * (W - 0.05), TUBE_Y + R_TUBE + 0.04, 1.45), Vector3(s * (W - 0.05), TUBE_Y + R_TUBE + 0.07, 1.45), 0.012, 0.012, _eng_dark, 8)
	b.torus(Vector3(0.0, TUBE_Y + 0.05, Z_BOW - 0.04), Vector3(0, 0, 1), 0.06, 0.012, _metal, 14, 6)
	# bande de couleur sur les boudins (peinture de sécurité orange) : plaque d'étrave
	b.box(Vector3(0.0, TUBE_Y + 0.32, Z_BOW + 0.22), Vector3(0.40, 0.012, 0.50), _vest, Basis.from_euler(Vector3(-0.42, 0, 0)))
	# banquette de pilotage derrière la console
	b.box(Vector3(0.0, 0.42, 0.95), Vector3(0.78, 0.16, 0.42), _seat)
	b.box(Vector3(0.0, 0.25, 0.95), Vector3(0.62, 0.22, 0.34), _white)
	# console centrale : coffre, pare-brise, volant
	b.box(Vector3(0.0, 0.50, 0.12), Vector3(0.62, 0.56, 0.50), _white)
	b.box(Vector3(0.0, 0.80, 0.02), Vector3(0.56, 0.10, 0.22), _eng_dark, Basis.from_euler(Vector3(-0.35, 0, 0)))
	b.box(Vector3(0.0, 0.98, -0.05), Vector3(0.62, 0.30, 0.012), _glass, Basis.from_euler(Vector3(-0.38, 0, 0)))
	b.tube(Vector3(-0.31, 0.78, -0.04), Vector3(-0.31, 1.12, -0.12), 0.011, 0.011, _metal, 6)
	b.tube(Vector3(0.31, 0.78, -0.04), Vector3(0.31, 1.12, -0.12), 0.011, 0.011, _metal, 6)
	b.tube(Vector3(-0.31, 1.12, -0.12), Vector3(0.31, 1.12, -0.12), 0.010, 0.010, _metal, 6)
	b.torus(Vector3(0.0, 0.87, 0.07), Vector3(0.0, 0.62, 0.78).normalized(), 0.11, 0.011, _eng_dark, 18, 6)
	b.tube(Vector3(0.0, 0.84, 0.10), Vector3(0.0, 0.80, 0.18), 0.012, 0.012, _eng_dark, 6)
	b.box(Vector3(0.22, 0.75, 0.30), Vector3(0.05, 0.04, 0.12), _eng_dark)       # manette
	b.tube(Vector3(0.22, 0.77, 0.30), Vector3(0.24, 0.90, 0.26), 0.008, 0.008, _eng_dark, 5)
	b.ball(Vector3(0.24, 0.91, 0.26), 0.018, _vest, 6)
	# jerrican rouge et aussière lovée à l'avant
	b.box(Vector3(-0.38, 0.30, 1.50), Vector3(0.24, 0.30, 0.40), _tank)
	b.box(Vector3(-0.38, 0.48, 1.58), Vector3(0.08, 0.06, 0.08), _eng_dark)
	b.torus(Vector3(0.0, FLOOR_Y + 0.06, -1.65), Vector3.UP, 0.15, 0.02, _rope, 18, 6)
	b.torus(Vector3(0.0, FLOOR_Y + 0.10, -1.65), Vector3.UP, 0.13, 0.02, _rope, 18, 6)
	# moteur hors-bord sur le tableau arrière
	var ez := Z_STERN + 0.20
	b.box(Vector3(0.0, 0.62, Z_STERN + 0.08), Vector3(0.46, 0.20, 0.16), _eng_dark)                 # support
	b.box(Vector3(0.0, 0.88, ez + 0.02), Vector3(0.40, 0.46, 0.62), _eng)                          # capot
	b.ball(Vector3(0.0, 1.10, ez - 0.04), 0.21, _eng, 12, Vector3(1.0, 0.58, 1.35))
	b.box(Vector3(0.0, 0.88, ez + 0.02), Vector3(0.405, 0.06, 0.625), _eng_dark)                    # joint de capot
	b.box(Vector3(0.0, 0.95, ez - 0.31), Vector3(0.20, 0.06, 0.02), _eng_dark)                      # prise d'air
	b.box(Vector3(0.0, 0.45, ez + 0.04), Vector3(0.20, 0.52, 0.30), _eng)                          # jambe
	b.box(Vector3(0.0, 0.03, ez + 0.10), Vector3(0.18, 0.12, 0.50), _eng, Basis.IDENTITY)           # carter d'hélice (torpille)
	b.ball(Vector3(0.0, 0.03, ez + 0.37), 0.075, _eng, 10, Vector3(1.0, 1.0, 1.6))
	b.ball(Vector3(0.0, 0.03, ez - 0.14), 0.095, _eng, 10, Vector3(0.95, 1.0, 1.6))
	b.box(Vector3(0.0, 0.18, ez - 0.02), Vector3(0.012, 0.20, 0.22), _eng)                         # dérive
	# hélice à trois pales
	for k in 3:
		var a := TAU * float(k) / 3.0
		b.box(Vector3(0.0, 0.03, ez + 0.49) + Vector3(sin(a), cos(a), 0.0) * 0.08, Vector3(0.04, 0.16, 0.012), _metal, Basis.from_euler(Vector3(0.4, 0.0, -a)))
	b.tube(Vector3(0.0, 0.03, ez + 0.44), Vector3(0.0, 0.03, ez + 0.52), 0.02, 0.02, _metal, 8)
	# arrivée d'essence reliant le jerrican au moteur
	b.tube(Vector3(-0.38, 0.40, 1.74), Vector3(-0.15, 0.62, Z_STERN + 0.05), 0.011, 0.011, _eng_dark, 6)
	# pilote debout derrière le volant
	_helm(b, Vector3(0.0, FLOOR_Y + 0.02, 0.78))
	b.commit(root, 380.0)
	# drapeau orange sur une hampe à l'arrière tribord
	var px := W - 0.05
	var bb := Batch.new()
	bb.tube(Vector3(px, TUBE_Y + 0.15, Z_STERN - 0.35), Vector3(px, 2.05, Z_STERN - 0.35), 0.014, 0.009, _metal, 6)
	bb.ball(Vector3(px, 2.06, Z_STERN - 0.35), 0.016, _metal, 6)
	bb.tube(Vector3(px, TUBE_Y + 0.15, Z_STERN - 0.35), Vector3(px, TUBE_Y + 0.21, Z_STERN - 0.35), 0.05, 0.05, _eng_dark, 8)
	bb.commit(root, 300.0)
	var fs := Vector2(0.55, 0.38)
	flags.append(CR.make_flag(root, Vector3(px + 0.02, 2.0, Z_STERN - 0.35), fs.x, fs.y, CR.flag_material(CR.ORANGE, fs)))
	return flags


static func _grab_line(b: Batch, pts: Array) -> void:
	var cnt := pts.size()
	var prev := Vector3.ZERO
	var have := false
	var acc := 0.0
	var last_eye := -1.0
	for i in cnt:
		var p: Vector3 = pts[i]
		var t: Vector3 = ((pts[mini(i + 1, cnt - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var nrm := Vector3.UP.cross(t).normalized()
		var side := 1.0 if p.x > 0.0 else -1.0
		# normale sortante (vers l'extérieur de la coque)
		var out := nrm if nrm.x * side > 0.0 else -nrm
		var r := _radius(i, cnt, p.z)
		var q := p + out * (r * 0.97) + Vector3.UP * (r * 0.28)
		if p.z > Z_STERN - 0.25:
			have = false
			continue
		if have:
			var sag := Vector3.DOWN * 0.01
			b.tube(prev, q + sag * 0.0, 0.0065, 0.0065, _rope, 4)
			acc += prev.distance_to(q)
			if acc - last_eye > 0.8:
				b.ball(q, 0.016, _metal, 6)
				last_eye = acc
		prev = q
		have = true


static func _helm(b: Batch, f: Vector3) -> void:
	# jambes, buste penché légèrement en avant, bras tendus vers le volant, tête, casquette
	b.tube(f + Vector3(-0.10, 0.02, 0.0), f + Vector3(-0.11, 0.50, 0.04), 0.062, 0.075, _jacket, 8)
	b.tube(f + Vector3(0.10, 0.02, 0.0), f + Vector3(0.11, 0.50, 0.04), 0.062, 0.075, _jacket, 8)
	b.tube(f + Vector3(-0.11, 0.50, 0.04), f + Vector3(-0.10, 0.92, -0.02), 0.075, 0.07, _jacket, 8)
	b.tube(f + Vector3(0.11, 0.50, 0.04), f + Vector3(0.10, 0.92, -0.02), 0.075, 0.07, _jacket, 8)
	b.ball(f + Vector3(0.0, 0.93, -0.02), 0.14, _jacket, 10, Vector3(1.25, 0.65, 0.9))
	b.tube(f + Vector3(0.0, 0.95, 0.0), f + Vector3(0.0, 1.38, -0.07), 0.17, 0.155, _vest, 10)
	b.ball(f + Vector3(0.0, 1.40, -0.07), 0.16, _vest, 10, Vector3(1.0, 0.45, 0.8))
	b.tube(f + Vector3(0.0, 1.42, -0.07), f + Vector3(0.0, 1.52, -0.08), 0.045, 0.045, _skin, 8)
	b.ball(f + Vector3(0.0, 1.64, -0.09), 0.105, _skin, 12, Vector3(0.95, 1.1, 1.0))
	b.ball(f + Vector3(0.0, 1.71, -0.085), 0.108, _jacket, 12, Vector3(1.0, 0.55, 1.0))
	b.box(f + Vector3(0.0, 1.68, -0.21), Vector3(0.18, 0.015, 0.12), _jacket, Basis.from_euler(Vector3(0.1, 0, 0)))
	for s in [-1.0, 1.0]:
		var sh := f + Vector3(s * 0.19, 1.34, -0.07)
		var el := f + Vector3(s * 0.26, 1.12, -0.24)
		var hd := f + Vector3(s * 0.16, 0.99, -0.62)
		b.tube(sh, el, 0.052, 0.045, _jacket, 8)
		b.tube(el, hd, 0.045, 0.038, _jacket, 8)
		b.ball(hd, 0.045, _skin, 8)
