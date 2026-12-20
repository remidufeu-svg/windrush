extends Node3D
## Leashs du windfoil (remi 14 déc.) : leash de voile (tête du wishbone -> pont devant le pied
## de mât) et leash de planche spiralé (cheville arrière -> plug de poupe).
## Physique de corde légère : points de Verlet (16 par leash), contraintes de longueur,
## gravité, frein et flottaison dans l'eau, appui sur le pont. Rendu : un tube fin par leash
## (ArrayMesh réécrit chaque image, ~400 sommets en tout) ; la spirale du leash de planche est
## dessinée par shader (rainures et jours qui s'ouvrent quand il s'étire), pas en géométrie.
## Créé par Windsurfer.apply_gear pour le joueur en windfoil, avancé par step(dt) après les
## visuels (le rider et le gréement sont déjà posés).

const N := 16                    # points par leash
const ITER := 4                  # passes de contraintes
const SIDES := 6                 # côtés du tube

var ws: Node = null              # Windsurfer
var plug_local := Vector3.ZERO   # plug de poupe (repère planche)
var sail_local := Vector3.ZERO   # attache du leash de voile sur le pont (repère planche)
var deck_a := Vector3.ZERO       # deux points du pont (repère planche) : appui des cordes
var deck_b := Vector3.ZERO
var half_w := 0.36

var _cuff: MeshInstance3D       # manchon de cheville (néoprène)
var _plug: MeshInstance3D       # plug de leash sur la poupe
var _ropes: Array = []           # [{p, q, len, r, coil, mi, mesh, mat, idx, reset}]
var _sh: Shader = null

func _init() -> void:
	top_level = true
	name = "Leashs"


## Prépare les deux leashs. accent : couleur du leash de voile.
func setup(p_ws: Node, accent: Color) -> void:
	ws = p_ws
	_sh = load("res://shaders/leash.gdshader")
	# leash de voile : bout tressé de 6 mm, un peu de mou (pend sous le wishbone)
	_ropes.append(_make(2.25, 0.003, false, accent))
	# leash de planche : spirale de 12 mm de diamètre, 0,62 m au repos, s'étire jusqu'à 1,9 m
	_ropes.append(_make(0.62, 0.0065, true, Color(0.06, 0.065, 0.07)))
	var neo := StandardMaterial3D.new()
	neo.albedo_color = Color(0.08, 0.085, 0.09)
	neo.roughness = 0.85
	var cm := CylinderMesh.new()
	cm.top_radius = 0.056
	cm.bottom_radius = 0.058
	cm.height = 0.06
	cm.radial_segments = 14
	cm.rings = 1
	_cuff = MeshInstance3D.new()
	_cuff.mesh = cm
	_cuff.material_override = neo
	add_child(_cuff)
	var pm := CylinderMesh.new()
	pm.top_radius = 0.011
	pm.bottom_radius = 0.016
	pm.height = 0.016
	pm.radial_segments = 10
	pm.rings = 1
	_plug = MeshInstance3D.new()
	_plug.mesh = pm
	_plug.material_override = neo
	add_child(_plug)


## Points d'appui calculés avec la forme de planche courante (Gear.use_shape du joueur).
func set_board(p_plug: Vector3, p_sail: Vector3, p_da: Vector3, p_db: Vector3, p_hw: float) -> void:
	plug_local = p_plug
	sail_local = p_sail
	deck_a = p_da
	deck_b = p_db
	half_w = p_hw
	for r: Dictionary in _ropes:
		r["reset"] = true


func _make(length: float, radius: float, coil: bool, col: Color) -> Dictionary:
	var mesh := ArrayMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _sh
	mat.set_shader_parameter("col", col)
	mat.set_shader_parameter("coil", coil)
	mi.material_override = mat
	add_child(mi)
	# indices fixes (tube de N anneaux)
	var idx := PackedInt32Array()
	for i in N - 1:
		for s in SIDES:
			var a := i * (SIDES + 1) + s
			var b := a + SIDES + 1
			idx.append_array([a, b, a + 1, a + 1, b, b + 1])
	var p := PackedVector3Array()
	p.resize(N)
	return {"p": p, "q": p.duplicate(), "len": length, "r": radius, "coil": coil, "mi": mi,
		"mesh": mesh, "mat": mat, "idx": idx, "reset": true,
		"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array()}


func step(dt: float) -> void:
	if ws == null or not is_instance_valid(ws):
		return
	var board: Node3D = ws.get("board")
	var rig: Node3D = ws.get("rig")
	var rider: Node3D = ws.get("rider")
	if board == null or rig == null or rider == null or not board.is_inside_tree():
		return
	var bx := board.global_transform
	var sg := 1.0 if float(ws.get("side")) >= 0.0 else -1.0
	# leash de voile : tête du wishbone -> pont devant le pied de mât
	var boom_head: Vector3 = rig.call("_to_global_turn", rig.call("boom_point", 0.0, sg) + Vector3(0.0, -0.03, 0.02))
	_sim(_ropes[0], boom_head, bx * sail_local, bx, dt)
	# leash de planche : cheville arrière -> plug
	var ankle: Vector3 = rider.call("tune_point_global", "pied_ar") if rider.has_method("tune_point_global") else bx * Vector3(0.0, 0.2, 0.6)
	var knee: Vector3 = rider.call("tune_point_global", "genou_ar") if rider.has_method("tune_point_global") else ankle + Vector3.UP
	var leg := (knee - ankle).normalized() if knee.distance_squared_to(ankle) > 1e-6 else Vector3.UP
	var cuff := ankle + leg * 0.07
	_cuff.global_transform = Transform3D(_basis_y(leg), cuff + leg * 0.005)
	_plug.global_transform = Transform3D(bx.basis.orthonormalized(), bx * plug_local + bx.basis.y.normalized() * 0.004)
	# le leash part du côté extérieur du manchon
	cuff += (bx * plug_local - cuff).slide(leg).normalized() * 0.055
	_sim(_ropes[1], cuff, bx * plug_local, bx, dt)
	for r: Dictionary in _ropes:
		_draw(r)


static func _basis_y(y: Vector3) -> Basis:
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y))


func _sim(r: Dictionary, a: Vector3, b: Vector3, bx: Transform3D, dt: float) -> void:
	var p: PackedVector3Array = r["p"]
	var q: PackedVector3Array = r["q"]
	var L: float = r["len"]
	var coil: bool = r["coil"]
	# première image ou téléportation (respawn, changement de matériel) : corde remise en ligne
	if bool(r["reset"]) or p[0].distance_squared_to(a) > 9.0 or p[N - 1].distance_squared_to(b) > 9.0:
		var sag := Vector3(0.0, -0.25 * L, 0.0)
		for i in N:
			var u := float(i) / (N - 1)
			p[i] = a.lerp(b, u) + sag * 4.0 * u * (1.0 - u)
			q[i] = p[i]
		r["reset"] = false
	var h := clampf(dt, 0.001, 1.0 / 30.0)
	var wy: float = float(ws.get("water_h"))
	var inv := bx.affine_inverse()
	var g := Vector3(0.0, -9.81 * h * h, 0.0)
	for i in range(1, N - 1):
		var cur := p[i]
		var under := cur.y < wy
		var damp := 0.86 if under else 0.985
		var acc := g * (-0.15 if under else 1.0)
		p[i] = cur + (cur - q[i]) * damp + acc
		q[i] = cur
	p[0] = a
	p[N - 1] = b
	q[0] = a
	q[N - 1] = b
	var seg := L / (N - 1)
	var span := a.distance_to(b)
	# spirale étirée : longueur des segments suit la tension (ressort), corde : longueur fixe
	if coil:
		seg = maxf(seg, span / (N - 1) * 0.98)
	for _k in ITER:
		for i in N - 1:
			var d := p[i + 1] - p[i]
			var l := d.length()
			if l < 1e-6:
				continue
			# corde : ne s'allonge pas, peut se détendre ; spirale : ressort dans les deux sens
			var diff := (l - seg) / l
			if not coil and diff < 0.0:
				continue
			var k := 0.5 if coil else 1.0
			var c := d * diff * 0.5 * k
			if i > 0:
				p[i] += c
			if i + 1 < N - 1:
				p[i + 1] -= c
		# spirale : un peu de raideur en flexion (pas de plis en zigzag quand elle se détend)
		if coil:
			for i in N - 2:
				var d2 := p[i + 2] - p[i]
				var l2 := d2.length()
				var mn := seg * 1.7
				if l2 < mn and l2 > 1e-6:
					var c2 := d2 * ((l2 - mn) / l2) * 0.25
					if i > 0:
						p[i] += c2
					if i + 2 < N - 1:
						p[i + 2] -= c2
	# appui sur le pont (plan entre deck_a et deck_b, repère planche), une fois par image
	for i in range(1, N - 1):
		var lp := inv * p[i]
		if absf(lp.x) < half_w and lp.z > deck_a.z - 0.4 and lp.z < plug_local.z + 0.08:
			var u := clampf((lp.z - deck_a.z) / maxf(deck_b.z - deck_a.z, 0.01), 0.0, 1.2)
			var dy := lerpf(deck_a.y, deck_b.y, u) + 0.008
			if lp.y < dy and lp.y > dy - 0.12:
				lp.y = dy
				p[i] = bx * lp
				q[i] = q[i].lerp(p[i], 0.5)   # frottement sur le pad
	r["p"] = p
	r["q"] = q


func _draw(r: Dictionary) -> void:
	var p: PackedVector3Array = r["p"]
	var rad: float = r["r"]
	var v: PackedVector3Array = r["v"]
	var nn: PackedVector3Array = r["n"]
	var uv: PackedVector2Array = r["uv"]
	var cnt := N * (SIDES + 1)
	if v.size() != cnt:
		v.resize(cnt)
		nn.resize(cnt)
		uv.resize(cnt)
	var total := 0.0
	var ref := Vector3.UP
	for i in N:
		var t: Vector3
		if i == 0:
			t = p[1] - p[0]
		elif i == N - 1:
			t = p[N - 1] - p[N - 2]
		else:
			t = p[i + 1] - p[i - 1]
		t = t.normalized() if t.length_squared() > 1e-10 else Vector3.FORWARD
		if i > 0:
			total += p[i].distance_to(p[i - 1])
		# repère transporté le long de la corde (pas de torsion brusque)
		var nx := ref - t * ref.dot(t)
		if nx.length_squared() < 1e-6:
			nx = t.cross(Vector3.RIGHT)
		nx = nx.normalized()
		ref = nx
		var ny := t.cross(nx)
		for s in SIDES + 1:
			var ang := TAU * float(s) / SIDES
			var dir := nx * cos(ang) + ny * sin(ang)
			var k := i * (SIDES + 1) + s
			v[k] = p[i] + dir * rad
			nn[k] = dir
			uv[k] = Vector2(float(s) / SIDES, total)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = r["idx"]
	var mesh: ArrayMesh = r["mesh"]
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	r["mat"].set_shader_parameter("stretch", clampf(total / float(r["len"]), 0.0, 4.0))
	r["v"] = v
	r["n"] = nn
	r["uv"] = uv
