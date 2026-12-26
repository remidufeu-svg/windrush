extends Node3D
## Bouées géantes gonflables TIDE BULL (remi, 22 déc.) : cubes de PVC blanc de 5 m aux arêtes
## très arrondies, logo sur les quatre faces, mouillées autour de la zone TIDE BULL de Port Gwen.
## Elles suivent la houle, prennent du gîte sous le vent, encaissent les chocs (la planche
## rebondit ou glisse le long, chute seulement plein pot de face) et reviennent sur leur mouillage.
## Créées et mises à jour par Props (préchargé, sans class_name).

const HALF_W := 2.5
const HALF_H := 2.6
const DRAFT := 0.75                 # enfoncement (m)
const COURSE_CLEAR := 45.0          # distance mini aux bords d'un parcours de course (m)
const FAR := 170.0                  # au-delà : maillage simplifié
const LOGO := "res://assets/decals/tide_bull_bouee.png"

## ZONE TIDE BULL (remi, 23 déc.) : les bouées ne sont plus semées sur toute la carte, elles
## entourent une zone ronde dans les eaux profondes de l'ouest de Port Gwen (entre deux récifs,
## 7 m de fond mini, rochers à plus de 190 m). Un anneau de bouées au bord, un petit carré au centre.
## Le TIDE BULL CHALLENGE (tide_bull.gd) se joue dans cette zone ; la carte la dessine (forecast.gd).
const ZONE_C := Vector2(-1355.0, -1195.0)
const ZONE_R := 130.0                 # rayon de l'anneau (m)
const RING_N := 12                    # bouées de l'anneau
const CORE_N := 4                     # bouées du centre
const CORE_R := 46.0

## x, z, orientation (rad) : anneau (face au centre) puis carré central.
static func zone_spots() -> Array:
	var out: Array = []
	for i in RING_N:
		var a := TAU * float(i) / RING_N
		out.append(Vector3(ZONE_C.x + cos(a) * ZONE_R, ZONE_C.y + sin(a) * ZONE_R, a + PI * 0.5))
	for i in CORE_N:
		var a := TAU * (float(i) + 0.5) / CORE_N
		out.append(Vector3(ZONE_C.x + cos(a) * CORE_R, ZONE_C.y + sin(a) * CORE_R, a + PI * 0.25))
	return out

static var spots_override: Array = []   # map Bretagne : TideBullParcours.buoy_spots(), a poser avant build()
static var _near_mesh: ArrayMesh
static var _far_mesh: ArrayMesh
static var _gear_mesh: ArrayMesh
static var _mat: ShaderMaterial
static var _gear_mat: StandardMaterial3D

var list: Array = []                # [{node, home, pos, spin, up, h, off, vel, seed, acc}]
var _hit := BuoyHit.new()
var _frame := 0
var _clk := 0.0        # temps écoulé, pour les bouées recalées une image sur N
var _course_key := ""

func build() -> void:
	_assets()
	var spots := spots_override if not spots_override.is_empty() else zone_spots()
	for i in spots.size():
		var s: Vector3 = spots[i]
		var n := make(float(i) * 3.7 + 1.0)
		n.name = "TideBull%d" % (i + 1)
		add_child(n)
		n.position = Vector3(s.x, -DRAFT, s.y)
		list.append({"node": n, "home": Vector2(s.x, s.y), "pos": Vector2(s.x, s.y), "spin": s.z, "up": Vector3.UP,
			"h": 0.0, "off": Vector2.ZERO, "vel": Vector2.ZERO, "seed": float(i) * 2.3, "acc": 0.0, "init": false})

## Une bouée seule (origine = bas du volume).
static func make(sd: float) -> Node3D:
	_assets()
	var root := Node3D.new()
	for k in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = _near_mesh if k == 0 else _far_mesh
		mi.material_override = _mat
		mi.position.y = HALF_H
		mi.set_instance_shader_parameter("seed", sd)
		if k == 0:
			mi.visibility_range_end = FAR
		else:
			mi.visibility_range_begin = FAR
			mi.visibility_range_end = 2600.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var g := MeshInstance3D.new()
	g.mesh = _gear_mesh
	g.material_override = _gear_mat
	g.position.y = HALF_H
	g.visibility_range_end = FAR
	root.add_child(g)
	return root

static func _assets() -> void:
	if _mat != null:
		return
	_near_mesh = body_mesh(112, 56)
	_far_mesh = body_mesh(36, 16)
	_gear_mesh = _gear()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/tide_buoy.gdshader")
	_mat.set_shader_parameter("logo", _logo_tex())
	_mat.set_shader_parameter("half_size", Vector2(HALF_W, HALF_H))
	_mat.set_shader_parameter("waterline", DRAFT - HALF_H)
	_gear_mat = StandardMaterial3D.new()
	_gear_mat.vertex_color_use_as_albedo = true
	_gear_mat.vertex_color_is_srgb = true
	_gear_mat.roughness = 0.62

## Texture du logo avec mipmaps, quels que soient les réglages d'import.
static func _logo_tex() -> Texture2D:
	var t := load(LOGO) as Texture2D
	if t == null:
		return null
	var im := t.get_image()
	if im == null or im.has_mipmaps():
		return t
	if im.is_compressed():
		im.decompress()
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

## Point de l'enveloppe : th angle en plan, py hauteur (-1..1), pr rayon du profil (0..1).
static func _env(th: float, py: float, pr: float) -> Vector3:
	var ct := cos(th)
	var s := sin(th)
	var rp := 1.0 / pow(pow(absf(ct), 4.4) + pow(absf(s), 4.4), 1.0 / 4.4)
	var r := rp * pr
	# fronces de la bâche au droit des soudures du haut et du bas
	var k := smoothstep(0.7, 0.93, absf(py)) * (1.0 - smoothstep(0.985, 1.0, absf(py)))
	r *= 1.0 - k * (0.012 + 0.007 * sin(th * 44.0 + py * 2.0) + 0.005 * sin(th * 19.0 + 1.3))
	# faces bombées par la pression
	r *= 1.0 + 0.035 * (1.0 - py * py) * pow(absf(cos(th * 2.0)), 1.5)
	return Vector3(ct * r * HALF_W, py * HALF_H, s * r * HALF_W)

static func body_mesh(seg: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rings + 1:
		var phi := lerpf(-PI * 0.5, PI * 0.5, float(j) / rings)
		var pr := pow(absf(cos(phi)), 2.0 / 4.6)
		var py := signf(sin(phi)) * pow(absf(sin(phi)), 2.0 / 4.6)
		for i in seg:
			st.add_vertex(_env(TAU * float(i) / seg, py, pr))
	for j in rings:
		for i in seg:
			var a := j * seg + i
			var a1 := j * seg + (i + 1) % seg
			for v: int in [a, a1, a + seg, a1, a1 + seg, a + seg]:
				st.add_index(v)
	st.generate_normals()
	return st.commit()

## Accastillage en un seul maillage : renforts et anneaux aux coins, poignées, cordages de
## mouillage qui partent sous l'eau, valve et sangle de levage sur le dessus.
static func _gear() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(0.09, 0.1, 0.13)
	var steel := Color(0.55, 0.57, 0.6)
	var rope := Color(0.1, 0.22, 0.62)
	var y0 := (DRAFT - HALF_H + 0.55) / HALF_H
	for c in 4:
		var th := PI * 0.25 + PI * 0.5 * c
		var out := Vector3(cos(th), 0.0, sin(th))
		var p := _env(th, y0, 1.0)
		_disc(st, p + out * 0.012, out, 0.15, 0.03, dark)
		_torus(st, p + out * 0.09 + Vector3(0.0, -0.04, 0.0), out.cross(Vector3.UP), 0.085, 0.014, steel)
		var a := p + out * 0.1 + Vector3(0.0, -0.12, 0.0)
		_tube(st, a, a + out * 1.3 + Vector3(0.0, -1.5, 0.0), 0.022, rope)
	# poignées en sangle, deux par face, sous le logo
	for f in 4:
		var fa := PI * 0.5 * f
		var n := Vector3(cos(fa), 0.0, sin(fa))
		for sd: float in [-0.13, 0.13]:
			var q := _env(fa + sd * 2.0, y0 - 0.1, 1.0)
			var t := n.cross(Vector3.UP)
			var pts := [q - t * 0.2, q - t * 0.12 + n * 0.09, q + t * 0.12 + n * 0.09, q + t * 0.2]
			for i in 3:
				_tube(st, pts[i], pts[i + 1], 0.02, dark)
			for e: float in [-0.2, 0.2]:
				_disc(st, q + t * e + n * 0.01, n, 0.075, 0.02, dark)
	# dessus : valve et boucle de levage
	_disc(st, Vector3(0.7, HALF_H * 0.999, 0.5), Vector3.UP, 0.13, 0.05, dark)
	_disc(st, Vector3(0.0, HALF_H * 1.0, 0.0), Vector3.UP, 0.24, 0.03, dark)
	_torus(st, Vector3(0.0, HALF_H + 0.1, 0.0), Vector3.RIGHT, 0.1, 0.018, steel)
	st.generate_normals()
	return st.commit()

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(v)

static func _frame_of(n: Vector3) -> Array:
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	return [u, n.cross(u)]

static func _disc(st: SurfaceTool, p: Vector3, n: Vector3, r: float, h: float, col: Color) -> void:
	var f := _frame_of(n)
	var top := p + n * h
	st.set_smooth_group(-1)
	for i in 18:
		var a0 := TAU * i / 18.0
		var a1 := TAU * (i + 1) / 18.0
		var d0: Vector3 = (f[0] * cos(a0) + f[1] * sin(a0)) * r
		var d1: Vector3 = (f[0] * cos(a1) + f[1] * sin(a1)) * r
		_quad(st, p + d1 - n * 0.06, p + d0 - n * 0.06, top + d0 * 0.9, top + d1 * 0.9, col)
		for v: Vector3 in [top, top + d1 * 0.9, top + d0 * 0.9]:
			st.set_color(col)
			st.add_vertex(v)

static func _tube(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var f := _frame_of((b - a).normalized())
	st.set_smooth_group(1)
	for i in 8:
		var a0 := TAU * i / 8.0
		var a1 := TAU * (i + 1) / 8.0
		var d0: Vector3 = (f[0] * cos(a0) + f[1] * sin(a0)) * r
		var d1: Vector3 = (f[0] * cos(a1) + f[1] * sin(a1)) * r
		_quad(st, a + d1, a + d0, b + d0, b + d1, col)

static func _torus(st: SurfaceTool, p: Vector3, n: Vector3, big: float, r: float, col: Color) -> void:
	var f := _frame_of(n)
	for i in 16:
		var a0 := TAU * i / 16.0
		var a1 := TAU * (i + 1) / 16.0
		_tube(st, p + (f[0] * cos(a0) + f[1] * sin(a0)) * big, p + (f[0] * cos(a1) + f[1] * sin(a1)) * big, r, col)

# --- Jeu --------------------------------------------------------------------------------

## À appeler à chaque image par Props.
func update(delta: float, main: Node, waves, t: float, cam_p: Vector3, cam_f := Vector2.ZERO) -> void:
	if list.is_empty() or not is_visible_in_tree():
		return
	if _frame % 8 == 0:
		_clear_course(main)
	_frame += 1
	_clk += delta
	var wind: Vector2 = Settings.wind_to_dir()
	var gust := clampf(Settings.wind_ms() / 15.0, 0.0, 1.6)
	for i in list.size():
		var b: Dictionary = list[i]
		if b.init and _frame < int(b.get("next", 0)):
			continue
		var p: Vector2 = b.pos
		var every := Props.lod_every(p, cam_p, cam_f, 40000.0, 250000.0)
		b["next"] = _frame + every - (_frame + i) % every
		var dt := minf(_clk - float(b.acc), 0.2)
		b.acc = _clk
		# mouillage : ressort amorti
		var vel: Vector2 = b.vel
		var off: Vector2 = b.off
		vel = (vel + (-off * 1.6 - vel * 1.3) * dt).limit_length(1.6)
		off = (off + vel * dt).limit_length(2.0)
		b.vel = vel
		b.off = off
		var c := p + off
		# grosse carène : la houle est moyennée sur la largeur, le clapot est filtré
		var h := 0.0
		var g := Vector2.ZERO
		for o: Vector2 in [Vector2(2, 2), Vector2(-2, 2), Vector2(2, -2), Vector2(-2, -2)]:
			var s: Vector4 = waves.sample(c.x + o.x, c.y + o.y, t)
			h += s.x * 0.25
			g += Vector2(s.y, s.z) * 0.25
		var sway := 0.05 * gust * (1.0 + 0.45 * sin(t * 0.9 + float(b.seed)))
		var up := Vector3(-g.x + wind.x * sway, 1.0, -g.y + wind.y * sway)
		up += Vector3(vel.x, 0.0, vel.y) * 0.05
		var k := 1.0 if not b.init else clampf(dt * 2.6, 0.0, 1.0)
		b.up = (b.up as Vector3).lerp(up.normalized(), k).normalized()
		b.h = lerpf(float(b.h), h, 1.0 if not b.init else clampf(dt * 5.0, 0.0, 1.0))
		b.init = true
		var yaw: float = float(b.spin) + 0.09 * sin(t * 0.23 + float(b.seed) * 1.7)
		b.yaw = yaw
		var bs := Basis(Quaternion(Vector3.UP, b.up)) * Basis(Vector3.UP, yaw)
		(b.node as Node3D).transform = Transform3D(bs, Vector3(c.x, float(b.h), c.y) - bs.y * DRAFT)
	_collide(delta, main)

## Course en cours : les bouées trop proches du parcours sont écartées sur le côté (ou retirées
## si le fond manque) ; sinon elles reviennent à leur place.
func _clear_course(main: Node) -> void:
	var race = main.get("race")
	var on: bool = race != null and race.get("active") == true
	var pts: Array = []
	if on:
		pts.append(race.start_c)
		pts.append_array(race.gybe_marks)
		pts.append(race.finish_c)
	var key := str(pts)
	if key == _course_key:
		return
	_course_key = key
	var ter = main.get("terrain")
	for b in list:
		var ok := true
		var p: Vector2 = b.home
		if _course_dist(p, pts) < COURSE_CLEAR:
			ok = false
			for r in range(1, 9):
				for a in 16:
					var q: Vector2 = b.home + Vector2.from_angle(TAU * a / 16.0) * 15.0 * r
					if _course_dist(q, pts) >= COURSE_CLEAR and _free(q, ter, main):
						p = q
						ok = true
						break
				if ok:
					break
		b.pos = p
		b.off = Vector2.ZERO
		b.vel = Vector2.ZERO
		b.init = false
		b["out"] = not ok
		(b.node as Node3D).visible = ok

static func _course_dist(p: Vector2, pts: Array) -> float:
	var d := INF
	for i in range(1, pts.size()):
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i])))
	return d

func _free(q: Vector2, ter, main: Node) -> bool:
	if ter != null:
		for o: Vector2 in [Vector2.ZERO, Vector2(8, 0), Vector2(-8, 0), Vector2(0, 8), Vector2(0, -8)]:
			if ter.depth_at(q.x + o.x, q.y + o.y) < 3.5:
				return false
	for b in list:
		if (b.pos as Vector2).distance_to(q) < 20.0:
			return false
	var props = main.get("props")
	if props != null:
		for o: Array in props.obstacles_near(q.x, q.y):
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, o[0], o[1])) < float(o[2]) + 10.0:
				return false
	return true

func _collide(delta: float, main: Node) -> void:
	var pl = main.get("player")
	_hit.begin(pl, delta)
	var crowd = main.get("crowd")
	var riders: Array = []
	if crowd != null and crowd.get("riders") is Array:
		riders = crowd.riders
	for b in list:
		if b.get("out", false):
			continue
		var c: Vector2 = b.pos + b.off
		var top: float = (b.node as Node3D).position.y + 2.0 * HALF_H
		if pl != null and c.distance_squared_to(Vector2(pl.pos.x, pl.pos.z)) < 900.0:
			var n := _hit.check(c, HALF_W, float(b.get("yaw", b.spin)), true, top, "Bouée percutée !")
			if n != Vector2.ZERO:
				b.vel = (b.vel as Vector2) - n * clampf(_hit.last_speed() * 0.12, 0.1, 1.4)
		for w in riders:
			if w == null or not is_instance_valid(w) or w == pl:
				continue
			var q := Vector2(w.pos.x, w.pos.z)
			var r := HALF_W + 0.6
			var d := c.distance_to(q)
			if d >= r or w.pos.y > top:
				continue
			# planchiste IA : repoussé, il glisse le long
			var m := (q - c) / d if d > 0.01 else Vector2.RIGHT
			w.pos.x += m.x * (r - d)
			w.pos.z += m.y * (r - d)
			var v := Vector2(w.vh.x, w.vh.z)
			var into := v.dot(m)
			if into < 0.0:
				b.vel = (b.vel as Vector2) + m * into * 0.08
				v = (v - m * into * 1.1) * 0.9
				w.vh = Vector3(v.x, w.vh.y, v.y)
				if v.length() > 1.0:
					w.yaw = lerp_angle(float(w.yaw), atan2(-v.x, -v.y), 0.3)
