extends RefCounted
## Bouée de parcours gonflable usée (remi, 23 déc.) : gros bidon de PVC avachi, plis d'ensemble,
## cordage et pattes d'ancrage en bas. Alterne avec la bouée cube simple dans race.gd.
## Le décor (carrés, logo, vieillissement) est dans shaders/buoy_pvc.gdshader.
## Préchargé par race.gd, sans class_name. Origine au centre du volume, comme inflatable_mesh.

const SEG := 56
const RINGS := 30


## Position d'un point du bidon. th : angle autour (0..TAU), phi : -PI/2 (fond) .. PI/2 (dessus).
## Renvoie aussi, dans out[0], le creux de pli (0..1) en x, utile pour la salissure.
static func _pos(th: float, phi: float, hw: float, hh: float, sd: float, nz: FastNoiseLite, out: PackedFloat32Array) -> Vector3:
	var ct := cos(th)
	var s_t := sin(th)
	var cp := cos(phi)
	var sp := sin(phi)
	var m_prof := 5.2
	var pr := pow(absf(cp), 2.0 / m_prof)
	var u := signf(sp) * pow(absf(sp), 2.0 / m_prof)      # -1 fond .. +1 dessus
	var f := 1.0                                              # facteur de rayon
	var crease := 0.0
	# avachissement : bosses larges, ventre un peu plus gros en bas, haut qui s'affaisse
	f *= 1.0 + 0.1 * nz.get_noise_3d(ct * 0.9 + sd, s_t * 0.9, u * 0.8 + sd)
	f *= 1.0 + 0.035 * (1.0 - u * u) - 0.02 * smoothstep(0.3, 1.0, u)
	# bandes verticales de plis : fuseaux de soudure (6) qui pincent, surtout vers les bords
	for k in 6:
		var a0 := TAU * float(k) / 6.0 + sd * 2.0 + 0.35 * sin(float(k) * 5.3 + sd)
		var d := wrapf(th - a0 + PI, 0.0, TAU) - PI
		var depth := 0.012 + 0.014 * (0.5 + 0.5 * nz.get_noise_2d(u * 2.5 + sd, float(k) * 7.0))
		var pinch := depth * exp(-pow(d / 0.1, 2.0)) * (0.55 + 0.45 * absf(u))
		f -= pinch
		crease += pinch
	# plis marqués, positions et largeurs tirées de la graine
	for k in 5:
		var h1 := fposmod(sin((float(k) + 1.0) * 12.9898 + sd * 78.233) * 43758.5453, 1.0)
		var h2 := fposmod(sin((float(k) + 1.0) * 39.346 + sd * 11.135) * 24634.6345, 1.0)
		var h3 := fposmod(sin((float(k) + 1.0) * 73.156 + sd * 52.235) * 12345.678, 1.0)
		var a1 := TAU * h1
		var d1 := wrapf(th - a1 + PI, 0.0, TAU) - PI
		# le pli part d'un bord (haut ou bas) et s'éteint vers le milieu
		var side := 1.0 if h3 > 0.45 else -1.0
		var ext := smoothstep(0.1 - 0.0, 0.95, u * side)
		var pf := (0.05 + 0.04 * h2) * exp(-pow(d1 / (0.07 + 0.08 * h2), 2.0)) * ext
		f -= pf
		crease += pf * 1.4
	# pliure d'ensemble : un grand pli oblique qui traverse la bouée à mi-hauteur
	var yy := u * hh
	var p3 := Vector3(ct * hw, yy, s_t * hw)
	var cn := Vector3(sin(sd * 3.0) * 0.5, 1.0, cos(sd * 3.0) * 0.5).normalized()
	var cd := p3.dot(cn) - (0.12 + 0.2 * sin(sd * 5.0)) * hh
	var cr := 0.09 * exp(-pow(cd / (0.09 * hh), 2.0)) * (0.65 + 0.35 * nz.get_noise_3d(ct * 3.0, s_t * 3.0, u * 3.0 + sd))
	f -= cr
	crease += cr * 1.6
	# ondulations radiales près des soudures du haut et du bas
	var edge := smoothstep(0.6, 0.93, absf(u)) * (1.0 - smoothstep(0.97, 1.0, absf(u)))
	var wr := edge * (0.022 + 0.014 * sin(th * 23.0 + u * 4.0 + sd)) * (0.6 + 0.4 * sin(th * 7.0 + sd * 3.0))
	f -= wr
	crease += absf(wr) * 1.2
	var r := pr * hw * f
	var x := ct * r
	var z := s_t * r
	var y := u * hh
	# dessus : bombé vers le centre mais affaissé, léger creux
	y -= 0.05 * hh * smoothstep(0.7, 1.0, u) * (1.0 - pr) * 0.0
	y -= 0.06 * hh * smoothstep(0.85, 1.0, u) * (1.0 - clampf(pr * 1.6, 0.0, 1.0)) * (0.5 + 0.5 * nz.get_noise_2d(ct * 2.0 + sd, s_t * 2.0))
	# inclinaison du haut : la bouée est un peu avachie d'un côté
	var lean := 0.13 * hw
	var lk := (u + 1.0) * 0.5
	x += lean * lk * lk * cos(sd * 2.7)
	z += lean * lk * lk * sin(sd * 2.7)
	out[0] = clampf(crease * 10.0, 0.0, 1.0)
	return Vector3(x, y, z)


## Corps du bidon. seg x rings pour le maillage fin ; seed varie la forme des plis.
static func body(hw: float, hh: float, sd: float, seg := SEG, rings := RINGS) -> ArrayMesh:
	var nz := FastNoiseLite.new()
	nz.seed = int(sd * 100.0) + 7
	nz.frequency = 1.0
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tmp := PackedFloat32Array([0.0])
	var e := 0.004
	for j in rings + 1:
		var phi := lerpf(-PI * 0.5, PI * 0.5, float(j) / rings)
		for i in seg + 1:
			var th := TAU * float(i) / seg
			var p := _pos(th, phi, hw, hh, sd, nz, tmp)
			var cr: float = tmp[0]
			# normale par différences finies (pas de couture à la jonction, pas de dépendance au maillage)
			var pc := clampf(phi, -PI * 0.5 + 0.02, PI * 0.5 - 0.02)
			var a := _pos(th + e, pc, hw, hh, sd, nz, tmp)
			var b := _pos(th - e, pc, hw, hh, sd, nz, tmp)
			var c := _pos(th, pc + e, hw, hh, sd, nz, tmp)
			var d := _pos(th, pc - e, hw, hh, sd, nz, tmp)
			var nrm := (c - d).cross(a - b)
			if nrm.length() < 1e-9:
				nrm = Vector3.UP * signf(phi)
			nrm = nrm.normalized()
			if nrm.dot(p) < 0.0 and absf(phi) < PI * 0.5 - 0.03:
				nrm = -nrm
			st.set_normal(nrm)
			st.set_color(Color(cr, 0.0, 0.0, 1.0))
			st.set_uv(Vector2(float(i) / seg, float(j) / rings))
			st.add_vertex(p)
	for j in rings:
		for i in seg:
			var a2 := j * (seg + 1) + i
			var b2 := a2 + seg + 1
			st.add_index(a2)
			st.add_index(a2 + 1)
			st.add_index(b2)
			st.add_index(a2 + 1)
			st.add_index(b2 + 1)
			st.add_index(b2)
	return st.commit()


## Tube de section ronde le long d'une ligne brisée (cordage).
static func _tube(st: SurfaceTool, pts: Array, rad: float, sides := 6) -> void:
	var rings: Array = []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var tan: Vector3
		if i == 0:
			tan = (pts[1] as Vector3) - p
		elif i == pts.size() - 1:
			tan = p - (pts[i - 1] as Vector3)
		else:
			tan = (pts[i + 1] as Vector3) - (pts[i - 1] as Vector3)
		tan = tan.normalized()
		var ref := Vector3.UP if absf(tan.y) < 0.9 else Vector3.RIGHT
		var s1 := tan.cross(ref).normalized()
		var s2 := tan.cross(s1).normalized()
		var ring: Array = []
		for k in sides:
			var a := TAU * float(k) / sides
			ring.append([p + (s1 * cos(a) + s2 * sin(a)) * rad, (s1 * cos(a) + s2 * sin(a))])
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var a0: Array = (rings[i] as Array)[k]
			var a1: Array = (rings[i] as Array)[k2]
			var b0: Array = (rings[i + 1] as Array)[k]
			var b1: Array = (rings[i + 1] as Array)[k2]
			for v: Array in [a0, b0, a1, a1, b0, b1]:
				st.set_normal(v[1])
				st.add_vertex(v[0])


## Pattes d'ancrage (languettes de toile avec anneau) et cordage au bas du bidon.
## Surface 0 : languettes et anneaux, surface 1 : cordes. Matériaux posés par l'appelant.
static func gear(hw: float, hh: float, sd: float) -> ArrayMesh:
	var tabs := SurfaceTool.new()
	tabs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rope := SurfaceTool.new()
	rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y0 := -hh * 0.12        # hauteur des pattes (épaule basse)
	var ang0 := sd * 2.3
	for k in 3:
		var a := ang0 + float(k) * 2.4 + 0.3 * sin(sd * 5.0 + float(k))
		var dir := Vector3(cos(a), 0.0, sin(a))
		var tg := Vector3(-dir.z, 0.0, dir.x)
		var rr := hw * 0.93
		# languette : losange plat collé sur la paroi, légèrement décollé
		var c := dir * rr + Vector3(0.0, y0, 0.0)
		var w := 0.16 * hw
		var h := 0.17 * hh
		var n := dir
		var pts := [c + tg * w, c + Vector3(0.0, h, 0.0), c - tg * w, c - Vector3(0.0, h * 0.8, 0.0)]
		for v: int in [0, 1, 2, 0, 2, 3]:
			tabs.set_normal(n)
			tabs.add_vertex((pts[v] as Vector3) + n * 0.018)
		# anneau (D-ring) : petit tore vertical sorti de la languette
		var ring_c := c + n * 0.045 - Vector3(0.0, h * 0.15, 0.0)
		var rad := 0.05 * hw + 0.025
		for s in 12:
			var s0 := TAU * float(s) / 12.0
			var s1 := TAU * float(s + 1) / 12.0
			var p0 := ring_c + (n * cos(s0) + Vector3.UP * sin(s0)) * rad
			var p1 := ring_c + (n * cos(s1) + Vector3.UP * sin(s1)) * rad
			var q0 := p0 + tg * 0.02
			var q1 := p1 + tg * 0.02
			var r0 := p0 - tg * 0.02
			var r1 := p1 - tg * 0.02
			for v: Vector3 in [r0, r1, q0, q0, r1, q1]:
				tabs.set_normal((v - ring_c).normalized())
				tabs.add_vertex(v)
		# corde qui part de l'anneau et plonge vers l'eau (longueur variable)
		var drop := 0.7 + 0.5 * fposmod(sin(sd * 9.1 + float(k) * 3.3) * 4375.5, 1.0)
		var sway := tg * (0.12 * sin(sd * 4.0 + float(k) * 2.0)) + dir * 0.18
		var line: Array = []
		for s in 9:
			var t := float(s) / 8.0
			line.append(ring_c - Vector3(0.0, rad, 0.0) + sway * t * t + Vector3(0.0, -drop * t, 0.0) + dir * 0.05 * t)
		_tube(rope, line, 0.022 + 0.005 * float(k % 2), 6)
	var m := ArrayMesh.new()
	tabs.commit(m)
	rope.commit(m)
	return m
