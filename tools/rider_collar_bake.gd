extends SceneTree
## Précalcule le col de la combi pour chaque tête (assets/characters/custom/collar_<id>.res) : une nappe
## continue qui part de la surface des épaules et monte jusqu'au cou de la tête. À relancer si le corps, une
## tête du GLB ou une cote de rider_collar.gd change :
##   godot --headless --path . -s res://tools/rider_collar_bake.gd
const Col := preload("res://scripts/player/rider_collar.gd")
const N := 72
const UP := 9            # anneaux entre les épaules et le haut du col
const NEAREST := 10      # sommets moyennés pour les poids

var _bone := {}          # nom d'os -> attache du corps


func _init() -> void:
	var look := load("res://scripts/player/rider_look.gd")
	var sc := (load(look.SCENE) as PackedScene).instantiate()
	var body := sc.find_child("Body", true, false) as MeshInstance3D
	var sk := sc.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for i in body.skin.get_bind_count():
		_bone[_bind_name(body.skin, i, sk)] = i
	var b := _soup(body, Transform3D.IDENTITY, sk, Vector2(1.38, 1.56))
	var base := []
	for j in 3:
		base.append(_heights(b.tri, 0.015 - 0.005 * j))
	for h in look.HEADS:
		var mi := sc.find_child("Head_" + str(h.id), true, false) as MeshInstance3D
		var hs := _soup(mi, look.head_xform(mi), sk, Vector2(1.46, 1.60))
		var o := Vector3(0.0, Col.top_y(Col.O.z, h.id), Col.O.z)
		var top := _rays(hs.tri, o, func(c: float, s: float) -> Vector3: return Vector3(s, -Col.SLOPE * c, c))
		var m := _loft(base, top, o, b, hs)
		print(h.id, " cou (cm) av/cote/ar : ", top[0] * 100.0, " ", top[N / 4] * 100.0, " ", top[N / 2] * 100.0,
				" -> ", ResourceSaver.save(m, Col.DIR + "collar_%s.res" % h.id, ResourceSaver.FLAG_COMPRESS))
	sc.free()
	quit()


func _bind_name(s: Skin, i: int, sk: Skeleton3D) -> String:
	var n := str(s.get_bind_name(i))
	return n if n != "" else sk.get_bone_name(s.get_bind_bone(i))


## Triangles et sommets (poids par nom d'os) dans une tranche de hauteur autour du cou.
func _soup(mi: MeshInstance3D, xf: Transform3D, sk: Skeleton3D, yr: Vector2) -> Dictionary:
	var a := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var per := bo.size() / v.size()
	var tri := PackedVector3Array()
	var pts := []
	for i in v.size():
		v[i] = xf * v[i]
		if v[i].y > yr.x and v[i].y < yr.y and absf(v[i].x) < 0.16:
			var w := {}
			for q in per:
				if we[i * per + q] > 0.0:
					var n := _bind_name(mi.skin, bo[i * per + q], sk)
					w[n] = w.get(n, 0.0) + we[i * per + q]
			pts.append([v[i], w])
	for t in range(0, ix.size(), 3):
		var p := v[ix[t]]
		if p.y > yr.x and p.y < yr.y and absf(p.x) < 0.16:
			tri.append(p); tri.append(v[ix[t + 1]]); tri.append(v[ix[t + 2]])
	return {"tri": tri, "pts": pts}


## Distance horizontale de la surface dans chaque direction, trous comblés et bosses lissées.
func _rays(tri: PackedVector3Array, o: Vector3, dir: Callable) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(N)
	for k in N:
		var a := float(k) / N * TAU
		var d: Vector3 = dir.call(cos(a), sin(a))
		var best := -1.0
		for t in range(0, tri.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(o, d, tri[t], tri[t + 1], tri[t + 2])
			if hit != null:
				var h := Vector2(hit.x - o.x, hit.z - o.z).length()
				if h < 0.13:
					best = maxf(best, h)
		r[k] = best
	if OS.get_cmdline_user_args().has("trace"):
		print(Array(r).map(func(x): return snappedf(x * 100.0, 0.1)))
	var miss := 0
	var f := r.duplicate()
	for k in N:
		if r[k] >= 0.0:
			continue
		miss += 1
		var i := 1
		while r[(k - i + N) % N] < 0.0 and i < N: i += 1
		var j := 1
		while r[(k + j) % N] < 0.0 and j < N: j += 1
		f[k] = lerpf(r[(k - i + N) % N], r[(k + j) % N], float(i) / (i + j))
	if miss > 0:
		print("  directions sans surface : ", miss)
	# enveloppe des bosses, puis symétrie et lissage
	var s := _smooth(f, 3)
	for k in N:
		s[k] = maxf(s[k], f[k])
	s = _smooth(s, 3)
	var out := s.duplicate()
	for k in N:
		out[k] = maxf(s[k], lerpf(s[k], s[(N - k) % N], 0.5))
	return _smooth(out, 1)


## Hauteur de la combi sous l'anneau du bas du col, lissée et symétrisée.
func _heights(tri: PackedVector3Array, out: float) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	for k in N:
		var a := float(k) / N * TAU
		var r := Col.base_r(cos(a)) + out
		var y0 := lerpf(1.515, 1.462, maxf(cos(a), 0.0))   # devant : sous le vieux col
		var best := 0.0
		for t in range(0, tri.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(Vector3(Col.O.x + sin(a) * r, y0, Col.O.z + cos(a) * r), Vector3.DOWN, tri[t], tri[t + 1], tri[t + 2])
			if hit != null:
				best = maxf(best, hit.y)
		y.append(best)
	print("hauteurs : ", Array(y).map(func(x): return snappedf(x * 100.0, 0.1)))
	var s := _smooth(y, 2)
	for k in N:
		s[k] = lerpf(maxf(s[k], y[k]), maxf(s[(N - k) % N], y[(N - k) % N]), 0.5)
	return _smooth(s, 2)


func _smooth(r: PackedFloat32Array, w: int) -> PackedFloat32Array:
	var o := r.duplicate()
	for k in N:
		var s := 0.0
		var t := 0.0
		for i in range(-w * 2, w * 2 + 1):
			var g := exp(-float(i * i) / (w * w))
			s += r[(k + i + N * 2) % N] * g
			t += g
		o[k] = s / t
	return o


func _loft(base: Array, top: PackedFloat32Array, o: Vector3, b: Dictionary, hs: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 0
	# tour du bas en longueur, pour des points de couture réguliers
	var turn := [0.0]
	for k in range(1, N + 1):
		var q := []
		for i in [k - 1, k % N]:
			var a := float(i) / N * TAU
			var r := Col.base_r(cos(a)) + 0.010
			q.append(Vector3(sin(a) * r, base[1][i], cos(a) * r))
		turn.append(turn[-1] + (q[0] as Vector3).distance_to(q[1]))
	for k in N + 1:
		var a := float(k % N) / N * TAU
		var c := cos(a)
		var s := sin(a)
		var ring := []            # [point, avancement 0 épaules .. 1 cou, teinte]
		for j in 3:
			var r := Col.base_r(c) + 0.015 - 0.005 * j
			var p := Vector3(Col.O.x + s * r, base[j][k % N], Col.O.z + c * r)
			# bord inférieur rentré dans la combi (couture creuse), puis posé dessus
			var n := Vector3(s * 0.5, 0.85, c * 0.5).normalized()
			if j == 0:
				ring.append([p - n * 0.0045, 0.0, 0.45])
				ring.append([p + n * 0.0002, 0.0, 0.75])
			p += n * (0.0022 + 0.0006 * j)
			ring.append([p, 0.04 * j, 1.0])
		var p0: Vector3 = ring[-1][0]
		var rt: float = top[k % N]
		var at := func(r: float, dy: float) -> Vector3: return o + Vector3(s, -Col.SLOPE * c, c) * r + Vector3(0.0, dy, 0.0)
		var p2: Vector3 = at.call(rt + 0.0042, -0.004)
		var p1: Vector3 = at.call(rt + 0.0060, 0.0)
		p1.y = lerpf(p0.y, p2.y, 0.30)
		for i in range(1, UP + 1):
			var t := float(i) / UP
			ring.append([p0.lerp(p1, t).lerp(p1.lerp(p2, t), t), lerpf(0.1, 1.0, t), 1.0])
		# ourlet arrondi, refermé contre la peau
		ring.append([at.call(rt + 0.0040, -0.0018), 1.0, 0.85])
		ring.append([at.call(rt + 0.0028, -0.0004), 1.0, 0.8])
		ring.append([at.call(rt + 0.0012, -0.0004), 1.0, 0.7])
		ring.append([at.call(rt - 0.0010, -0.0020), 1.0, 0.45])
		ring.append([at.call(rt - 0.0030, -0.0060), 1.0, 0.3])
		rows = ring.size()
		# distances le long du profil (m) depuis le bas, et jusqu'à l'ourlet du haut
		var along := [-0.0044, 0.0003]   # le 0 tombe là où le col sort de la combi
		for j in range(2, rows):
			along.append(along[-1] + (ring[j][0] as Vector3).distance_to(ring[j - 1][0]))
		var hem: float = along[rows - 4]
		for j in rows:
			var p: Vector3 = ring[j][0]
			var t := smoothstep(0.0, 1.0, float(ring[j][1]))
			var w := {}
			_add_w(w, b.pts, p, 1.0 - t)
			_add_w(w, hs.pts, p, t)
			var names := w.keys()
			names.sort_custom(func(x, y): return w[x] > w[y])
			var bi := PackedInt32Array([0, 0, 0, 0])
			var bw := PackedFloat32Array([0, 0, 0, 0])
			var sum := 0.0
			for q in mini(4, names.size()):
				bi[q] = _bone[names[q]]
				bw[q] = w[names[q]]
				sum += bw[q]
			for q in 4:
				bw[q] /= sum
			st.set_bones(bi)
			st.set_weights(bw)
			# UV2 et COLOR r, b : position de repos, comme le corps ; g : ombre ; UV.y et a : distances aux bords
			var z8 := clampf(0.5 + 2.0 * p.z, 0.0, 1.0) * 255.0
			st.set_color(Color(floorf(z8) / 255.0, ring[j][2], z8 - floorf(z8), clampf((hem - along[j]) * 20.0, 0.0, 1.0)))
			st.set_uv(Vector2(turn[k] / turn[N], along[j]))
			st.set_uv2(Vector2(0.5 + p.x, 1.0 - p.y * 0.5))
			st.set_smooth_group(0)
			st.add_vertex(p)
	for k in N:
		for j in rows - 1:
			var i0 := k * rows + j
			var i1 := i0 + rows
			for q in [i0, i0 + 1, i1, i1, i0 + 1, i1 + 1]:
				st.add_index(q)
	st.generate_normals()
	st.generate_tangents()
	var m := st.commit()
	# couture du raccord (k = 0 et N) : même normale des deux côtés
	var ar := m.surface_get_arrays(0)
	var nv: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
	var vv: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var sum_n := {}            # par position : generate_normals change l'ordre des sommets
	for i in vv.size():
		sum_n[vv[i]] = sum_n.get(vv[i], Vector3.ZERO) + nv[i]
	for i in vv.size():
		nv[i] = (sum_n[vv[i]] as Vector3).normalized()
	ar[Mesh.ARRAY_NORMAL] = nv
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	return out


func _add_w(w: Dictionary, pts: Array, p: Vector3, k: float) -> void:
	if k <= 0.0:
		return
	var near := []
	for q in pts:
		var d := (q[0] as Vector3).distance_squared_to(p)
		if near.size() < NEAREST or d < near[-1][0]:
			near.append([d, q[1]])
			near.sort_custom(func(x, y): return x[0] < y[0])
			if near.size() > NEAREST:
				near.pop_back()
	var tot := 0.0
	for e in near:
		tot += 1.0 / (e[0] + 1e-5)
	for e in near:
		for n in e[1]:
			w[n] = w.get(n, 0.0) + e[1][n] * k / (e[0] + 1e-5) / tot
