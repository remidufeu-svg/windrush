extends RefCounted
## Petit assembleur de maillage pour l'équipement procédural (casque et gilet IMPACT) : grilles,
## rubans, tubes et boîtiers arrondis, avec normales, tangentes, UV (mètres) et UV2.x = type de
## matière lu par shaders/gear_soft.gdshader. Pas de class_name : preload.

const T_MESH := 0.0      # mousse 3D ajourée (intérieur du casque, oreillettes)
const T_WEB := 1.0       # sangle tissée
const T_TRIM := 2.0      # néoprène / galon
const T_HARD := 3.0      # plastique dur (boucles, rivets)

var v := PackedVector3Array()
var n := PackedVector3Array()
var t := PackedFloat32Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var idx := PackedInt32Array()


## Grille rows x cols. pos / uvs / uv2s : rows*cols éléments, ligne par ligne. nrm : normales
## données (même taille) ou vide = calculées par différences, orientées à l'opposé de `away`.
## Les triangles sont tournés pour que la face avant regarde le long de la normale.
func grid(rows: int, cols: int, pos: PackedVector3Array, uvs: PackedVector2Array, uv2s: PackedVector2Array,
		nrm: PackedVector3Array, away: Vector3) -> void:
	var base := v.size()
	for r in rows:
		for c in cols:
			var i := r * cols + c
			var p := pos[i]
			var du := pos[r * cols + mini(c + 1, cols - 1)] - pos[r * cols + maxi(c - 1, 0)]
			var dv := pos[mini(r + 1, rows - 1) * cols + c] - pos[maxi(r - 1, 0) * cols + c]
			var nn: Vector3
			if nrm.size() == pos.size():
				nn = nrm[i]
			else:
				nn = du.cross(dv)
				if nn.length_squared() < 1e-16:
					nn = p - away
				nn = nn.normalized()
				if nn.dot(p - away) < 0.0:
					nn = -nn
			var tg := du - nn * du.dot(nn)
			if tg.length_squared() < 1e-14:
				tg = nn.cross(Vector3.UP)
				if tg.length_squared() < 1e-8:
					tg = Vector3.RIGHT
			tg = tg.normalized()
			# binormale du moteur = cross(n, t) * w : on la veut dans le sens des lignes (dv)
			var w := 1.0 if nn.cross(tg).dot(dv) >= 0.0 else -1.0
			v.append(p)
			n.append(nn)
			t.append(tg.x)
			t.append(tg.y)
			t.append(tg.z)
			t.append(w)
			uv.append(uvs[i])
			uv2.append(uv2s[i])
	for r in rows - 1:
		for c in cols - 1:
			var a := base + r * cols + c
			var b := a + 1
			var d := a + cols
			var e := d + 1
			var fn := (v[b] - v[a]).cross(v[d] - v[a])
			if fn.length_squared() < 1e-18:
				fn = (v[e] - v[b]).cross(v[d] - v[b])
			var nav := n[a] + n[b] + n[d] + n[e]
			# face avant = sens horaire : la normale géométrique (anti-horaire) est à l'opposé
			if fn.dot(nav) < 0.0:
				idx.append_array(PackedInt32Array([a, b, d, b, e, d]))
			else:
				idx.append_array(PackedInt32Array([a, d, b, b, d, e]))


## Ruban plat le long d'un chemin. out[i] = direction « vers l'extérieur » en chaque point.
func ribbon(path: PackedVector3Array, out: PackedVector3Array, width: float, type: float, lift := 0.0) -> void:
	var cnt := path.size()
	if cnt < 2:
		return
	var pos := PackedVector3Array()
	var uvs := PackedVector2Array()
	var u2 := PackedVector2Array()
	var nr := PackedVector3Array()
	var along := 0.0
	for i in cnt:
		var tg := (path[mini(i + 1, cnt - 1)] - path[maxi(i - 1, 0)]).normalized()
		var o := (out[i] - tg * out[i].dot(tg)).normalized()
		var side := tg.cross(o).normalized()
		if i > 0:
			along += path[i].distance_to(path[i - 1])
		for k in 3:
			var f := float(k) * 0.5 - 0.5
			# léger bombé : le milieu ressort d'un demi-millimètre
			pos.append(path[i] + side * (f * width) + o * (lift + (0.0006 if k == 1 else 0.0)))
			uvs.append(Vector2(f * width, along))
			u2.append(Vector2(type, f * 2.0))
			nr.append((o + side * f * 0.5).normalized())
	grid(cnt, 3, pos, uvs, u2, nr, Vector3.ZERO)


## Tube (galon, jonc) le long d'un chemin ouvert.
func tube(path: PackedVector3Array, radius: float, type: float, seg := 6) -> void:
	var cnt := path.size()
	if cnt < 2:
		return
	var pos := PackedVector3Array()
	var uvs := PackedVector2Array()
	var u2 := PackedVector2Array()
	var nr := PackedVector3Array()
	var along := 0.0
	var ref := Vector3.UP
	for i in cnt:
		var tg := (path[mini(i + 1, cnt - 1)] - path[maxi(i - 1, 0)]).normalized()
		var a := tg.cross(ref)
		if a.length_squared() < 1e-6:
			a = tg.cross(Vector3.RIGHT)
		a = a.normalized()
		var b := tg.cross(a).normalized()
		ref = b.cross(tg)   # repère transporté : pas de vrille le long du chemin
		if i > 0:
			along += path[i].distance_to(path[i - 1])
		for k in seg + 1:
			var ang := TAU * float(k) / float(seg)
			var d := a * cos(ang) + b * sin(ang)
			pos.append(path[i] + d * radius)
			uvs.append(Vector2(radius * ang, along))
			u2.append(Vector2(type, 0.0))
			nr.append(d)
	grid(cnt, seg + 1, pos, uvs, u2, nr, Vector3.ZERO)


## Boîtier arrondi (boucle, rivet aplati) : demi-axes ax, ay, az (vecteurs), e = dureté des angles.
func pebble(c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, type: float, e := 4.0, rows := 7, cols := 12) -> void:
	var pos := PackedVector3Array()
	var uvs := PackedVector2Array()
	var u2 := PackedVector2Array()
	var nr := PackedVector3Array()
	var ex := 2.0 / e
	for r in rows:
		var ph := PI * float(r) / float(rows - 1)
		for k in cols + 1:
			var th := TAU * float(k) / float(cols)
			var sx := _sp(sin(ph), ex) * _sp(cos(th), ex)
			var sy := _sp(sin(ph), ex) * _sp(sin(th), ex)
			var sz := _sp(cos(ph), ex)
			pos.append(c + ax * sx + ay * sy + az * sz)
			var g := ax.normalized() * _sp(sin(ph) * cos(th), 2.0 - ex) / maxf(ax.length(), 1e-5) \
					+ ay.normalized() * _sp(sin(ph) * sin(th), 2.0 - ex) / maxf(ay.length(), 1e-5) \
					+ az.normalized() * _sp(cos(ph), 2.0 - ex) / maxf(az.length(), 1e-5)
			nr.append(g.normalized() if g.length_squared() > 1e-12 else az.normalized())
			uvs.append(Vector2(th * 0.01, ph * 0.01))
			u2.append(Vector2(type, 0.0))
	grid(rows, cols + 1, pos, uvs, u2, nr, c)


static func _sp(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), e)


func commit(mesh: ArrayMesh) -> int:
	if v.is_empty():
		return -1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TANGENT] = t
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh.get_surface_count() - 1
