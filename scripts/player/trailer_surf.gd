extends RefCounted
## Plans de surf du mode trailer : pose la vague (scripts/world/surf_wave.gd) devant un décor de Port Gwen et calcule le
## tracé du rider sur elle. Script préchargé par trailer_mode.gd.
## Le tracé d'une action est donné dans le repère de la vague. x = m devant la crête (0,5 : en haut ; 8,5 : en bas de la face),
## q = m après le point de cassure (négatif : sur l'épaule). "surf": [[t, x, q], ...] = ses virages en haut, t en secondes de
## jeu (0 = "tk") ; entre deux, il redescend et fait un bottom turn. Ou bien "surf_x": [[t, x], ...] et "surf_q": [[t, q], ...].
## Le cap en découle : près de la crête l'eau avance avec la vague, la planche pointe donc vers le haut puis retombe.

const SurfWave := preload("res://scripts/world/surf_wave.gd")
const HZ := 60.0
const H := 4.0               # m, multiplié par le curseur « hauteur »
const BAS := 8.5             # m devant la crête : le bottom turn
const VENT := 50.0           # vent de terre, degrés en arrière du sens où la vague déroule

var tm: Node                 # trailer_mode.gd
var w: SurfWave = null       # nul : pas de vague
var _dur := [0.0, 1.0]
var _mer: PackedVector2Array  # place lissée du rider, pour la caméra, 30 par seconde depuis _m0
var _m0 := 0.0
var _rel: PackedFloat32Array  # vitesse par rapport à l'eau, comme le tracé
var _t0 := 0.0
var _eclats: MultiMeshInstance3D

func _init(t: Node) -> void:
	tm = t

func off() -> void:
	if w == null:
		return
	w.hide()
	w = null
	if _eclats != null:
		_eclats.queue_free()
		_eclats = null
	tm.main.waves.vague = null

## Choisit le sens de la vague et le point de cassure : décor derrière le rider, assez d'eau, et si possible la côte devant elle.
func on(act: Dictionary, lieu: Dictionary, c: Dictionary, cadre: float, base: float) -> void:
	if w == null:
		w = SurfWave.new()
		w.show(tm.main.ocean)
	w.H = H * float(c.get("kh", 1.0))
	w.t0 = base
	_dur = [float(tm.ev.deb) - tm.PRE, float(tm.ev.fin) + 0.5]
	var centre: Vector2 = lieu.get("l", lieu.get("p", Vector2.ZERO))
	var dist := float(lieu.get("dist", 110.0)) * 0.8      # plus près : la vague cache le bas du décor
	var r := deg_to_rad(cadre)
	var best := -INF
	var bo := [w.o, w.d, w.s]
	for m: float in [1.0, 1.3, 0.85, 1.7, 2.3]:
		for k in 24:
			var W := Vector2.from_angle(TAU * k / 24.0)
			for S: Vector2 in [W.orthogonal(), -W.orthogonal()]:
				var d := (W + S).normalized()
				var av := (W - S).normalized()         # au vent
				var u := d * cos(r) + av * sin(r)      # du rider vers la caméra
				var o := centre + u * dist * m
				var e := _eau(o, W, S)
				var note := e.x * 4.0 + e.y - absf(m - 1.0) * 0.4
				if note > best:
					best = note
					bo = [o, W, S]
		if best >= 4.3:
			break
	w.o = bo[0]
	w.d = bo[1]
	w.s = bo[2]
	w.push()
	tm.main.waves.vague = w

## x : part du trajet en eau assez profonde et libre ; y : 0 à 1 si la vague va vers la terre.
func _eau(o: Vector2, W: Vector2, S: Vector2) -> Vector2:
	var ok := 0.0
	var n := 0.0
	var tt: float = _dur[0]
	while tt <= float(_dur[1]):
		for q: float in [-70.0, -30.0, -8.0, 25.0, 60.0]:
			for x: float in [6.0, -40.0]:
				var p := o + W * (w.c * tt + x) + S * (w.vp * tt - q)
				var poids := 3.0 if q == -8.0 and x > 0.0 else 1.0
				n += poids
				if tm.main.terrain.height_fast(p.x, p.y) < -2.2 and (poids < 2.0 or tm.main.props.obstacles_near(p.x, p.y).is_empty()):
					ok += poids
		tt += 1.6
	var fin := o + W * (w.c * float(_dur[1]))
	var terre := 0.0
	for k in 5:
		var p := fin + W * (60.0 + 90.0 * k)
		terre = maxf(terre, smoothstep(-6.0, 1.0, tm.main.terrain.height_fast(p.x, p.y)) * (1.0 - 0.15 * k))
	return Vector2(ok / n, terre)

func vent_de() -> float:
	var a := deg_to_rad(VENT)
	var v := w.s * cos(a) - w.d * sin(a)
	return fposmod(rad_to_deg(atan2(-v.x, v.y)), 360.0)

## Cap moyen : la caméra s'y repère, sans tourner avec les virages.
func cap() -> Vector2:
	return (w.d * w.c + w.s * w.vp).normalized()

## Virages en haut -> courbes x(t) et q(t) : remontée vive, virage serré sur la lèvre, bottom turn rond.
static func _virages(v: Array) -> Array:
	var x: Array = []
	var q: Array = []
	for i in v.size():
		var t := float(v[i][0])
		var haut := float(v[i][1])
		var av := clampf((t - float(v[i - 1][0])) / 3.6, 0.5, 1.5) if i > 0 else 1.0
		var ap := clampf((float(v[i + 1][0]) - t) / 3.6, 0.5, 1.5) if i < v.size() - 1 else 1.0
		if i == 0:
			x.append([t - 3.2, BAS - 2.0])
			q.append([t - 3.2, float(v[i][2]) - 7.0])
		x.append_array([[t - 1.7 * av, BAS], [t - 1.1 * av, lerpf(haut, BAS, 0.72)], [t - 0.62 * av, lerpf(haut, BAS, 0.30)], [t - 0.2 * av, lerpf(haut, BAS, 0.04)], [t, haut],
				[t + 0.16 * ap, lerpf(haut, BAS, 0.04)], [t + 0.66 * ap, lerpf(haut, BAS, 0.4)], [t + 1.3 * ap, lerpf(haut, BAS, 0.84)]])
		q.append_array([[t - 1.75 * av, minf(float(v[i][2]), float(v[maxi(i - 1, 0)][2])) - 4.5], [t + 0.25 * ap, float(v[i][2])]])
	x.append([float(v[-1][0]) + 2.2, BAS])
	q.append([float(v[-1][0]) + 2.2, float(v[-1][2]) - 7.0])
	return [x, q]

static func _courbe(k: Array, t: float) -> float:
	var n := k.size()
	if t <= float(k[0][0]):
		return k[0][1]
	if t >= float(k[-1][0]):
		return k[-1][1]
	var i := 0
	while t > float(k[i + 1][0]):
		i += 1
	var a: Array = k[maxi(i - 1, 0)]
	var b: Array = k[i]
	var c: Array = k[i + 1]
	var d: Array = k[mini(i + 2, n - 1)]
	var h := float(c[0]) - float(b[0])
	var m0 := 0.0
	var m1 := 0.0
	# haut et bas de la face : la planche y est un instant parallèle à la vague
	if (float(b[1]) - float(a[1])) * (float(c[1]) - float(b[1])) > 0.0:
		m0 = (float(c[1]) - float(a[1])) / (float(c[0]) - float(a[0])) * h
	if (float(c[1]) - float(b[1])) * (float(d[1]) - float(c[1])) > 0.0:
		m1 = (float(d[1]) - float(b[1])) / (float(d[0]) - float(b[0])) * h
	return cubic_interpolate_in(float(b[1]), m0, float(c[1]), m1, (t - float(b[0])) / h)

static func cubic_interpolate_in(p0: float, m0: float, p1: float, m1: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * p0 + (u3 - 2.0 * u2 + u) * m0 + (3.0 * u2 - 2.0 * u3) * p1 + (u3 - u2) * m1

static func _adoucir(v: PackedFloat32Array, k: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(v.size())
	for i in v.size():
		var s := 0.0
		var p := 0.0
		for j in range(-k, k + 1):
			var g := exp(-3.0 * float(j * j) / float(k * k))
			s += v[clampi(i + j, 0, v.size() - 1)] * g
			p += g
		o[i] = s / p
	return o

## Remplit un tracé (trailer_mode.Track) : place, cap, vitesse.
func tracer(tk: RefCounted, act: Dictionary, base: float) -> void:
	var n: int = tk.p.size()
	var c: Array = [act.surf_x, act.surf_q] if act.has("surf_x") else _virages(act.surf)
	var xs := PackedFloat32Array()
	var qs := PackedFloat32Array()
	for i in n:
		xs.append(_courbe(c[0], tk.t0 + i / HZ))
		qs.append(_courbe(c[1], tk.t0 + i / HZ))
	xs = _adoucir(xs, 9)
	qs = _adoucir(qs, 20)
	for i in n:
		tk.p[i] = w.at(xs[i], qs[i], base + tk.t0 + i / HZ)
	var moyen := cap().angle()
	var prev := moyen
	var sg := signf(wrapf(w.d.angle() - w.s.angle(), -PI, PI))       # + = vers le bas de la face
	var an := PackedFloat32Array()
	_rel = PackedFloat32Array()
	_t0 = tk.t0
	for i in n:
		var v: Vector2 = (tk.p[mini(i + 1, n - 1)] - tk.p[maxi(i - 1, 0)]) * HZ / float(mini(i + 1, n - 1) - maxi(i - 1, 0))
		var porte := 0.92 * SurfWave.shape(xs[i], qs[i], 1.0) * smoothstep(-60.0, -15.0, qs[i])
		var cap_eau := v - w.d * w.c * porte
		prev += wrapf(cap_eau.angle() - prev, -PI, PI)
		# virages un peu forcés par rapport à la trajectoire : la planche dérape et pointe mieux la lèvre
		an.append(moyen + clampf((prev - moyen) * sg * 1.35 + 0.15, -1.55, 0.6) * sg)
		_rel.append(cap_eau.length())
		tk.v[i] = v.length()
		tk.c[i] = moyen
	tk.a = _adoucir(an, 20)

## Repères de la caméra : elle suit la vague, et le rider de loin.
func reperes(tr: RefCounted, r0: float, n: int) -> void:
	_m0 = r0
	var x := PackedFloat32Array()
	var y := PackedFloat32Array()
	for i in n:
		var p: Vector2 = tr.pos(r0 + i / 30.0)
		x.append(p.x)
		y.append(p.y)
	x = _adoucir(x, 40)
	y = _adoucir(y, 40)
	_mer = PackedVector2Array()
	for i in n:
		_mer.append(Vector2(x[i], y[i]))

func place(t: float) -> Vector2:
	var k := clampf((t - _m0) * 30.0, 0.0, _mer.size() - 1.001)
	return _mer[int(k)].lerp(_mer[int(k) + 1], k - floorf(k))

func allure(t: float) -> float:
	return _rel[clampi(int((t - _t0) * HZ), 0, _rel.size() - 1)]

## Gerbes des virages : l'eau que le rail arrache part vers l'extérieur de la courbe. Tout est calculé d'avance, donc
## identique à chaque prise et juste au ralenti. tk, ld : pendant un saut, rien.
func gerbes(tr: RefCounted, tk: float, ld: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tf: Array[Transform3D] = []
	var cu := PackedColorArray()
	var n: int = tr.p.size()
	var base := w.t0
	for i in range(1, n - 1):
		var t := _t0 + i / HZ
		if t > tk - 0.03 and t < ld:
			continue
		var om: float = tr.rate(t)
		var v := _rel[i]
		var f := clampf((absf(om) * v - 4.0) / 11.0, 0.0, 1.0)      # accélération du virage
		if t >= ld and t < ld + 0.25:
			f = 1.0                 # réception
		if f <= 0.02:
			continue
		var p: Vector2 = tr.p[i]
		var d: Vector2 = tr.dir(t)
		var ext := d.orthogonal() * signf(d.orthogonal().dot(Vector2.from_angle(d.angle() - signf(om) * 0.1) - d))
		var l := w.loc(p.x, p.y, base + t)
		var haut := clampf(SurfWave.shape(l.x, l.y, 1.0), 0.0, 1.0)
		var eau := w.d * w.c * haut * 0.9
		for j in int(f * 70.0) + 10:
			var brume := j < 10
			var q: Vector2 = p - d * rng.randf_range(0.0, 0.9) + ext * rng.randf_range(0.0, 0.25) - (tr.p[i] - tr.p[i - 1]) * rng.randf()
			var k := rng.randf()
			var ho := ext * (1.5 + 6.5 * k) * sqrt(f) + d * v * rng.randf_range(0.15, 0.5) + eau
			var up := (1.0 + 5.5 * rng.randf() * (0.35 + 0.65 * k)) * sqrt(f) * (1.0 + 0.45 * haut) * (0.55 if brume else 1.0)
			var b := Basis(Vector3(ho.x, up, ho.y), Vector3(base + t - rng.randf() / HZ, 1.5 if brume else rng.randf_range(0.7, 1.5), 0.0), Vector3.ZERO)
			tf.append(Transform3D(b, Vector3(q.x, w.height(q.x, q.y, base + t) + 0.05, q.y)))
			cu.append(Color(rng.randf(), rng.randf(), rng.randf(), 1.25 if brume else 1.0))
	if _eclats == null:
		_eclats = MultiMeshInstance3D.new()
		_eclats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_eclats.material_override = w.embruns()
		_eclats.custom_aabb = AABB(Vector3(-20000, -20, -20000), Vector3(40000, 60, 40000))
		tm.main.add_child(_eclats)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = tf.size()
	for i in tf.size():
		mm.set_instance_transform(i, tf[i])
		mm.set_instance_custom_data(i, cu[i])
	_eclats.multimesh = mm
