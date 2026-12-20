extends SubViewportContainer
## Pièce FINS en 3D pour l'accueil (remi 13 déc.) : jeton hexagonal blanc bleuté en léger
## dégradé, rebord et aileron en relief sur les deux faces, qui tourne lentement sur
## lui-même. Petit SubViewport à fond transparent avec son propre monde 3D (aucun effet
## sur la scène de l'accueil). Même silhouette que Hud.fin_coin (hexagone pointe en haut,
## aileron). Pas de class_name (preload), comme les autres scripts ajoutés hors éditeur.

const SPIN := 0.62          # rad/s : un tour en ~10 s
const THICK := 0.13         # demi-épaisseur du jeton (rayon 1)
const RIM_IN := 0.84        # bord intérieur du rebord en relief
const RELIEF := 0.045       # hauteur du rebord et de l'aileron au-dessus du champ
const BEVEL := 0.06         # chanfrein du bord extérieur

var _vp: SubViewport
var _pivot: Node3D
var _t := 0.0

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_8X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.86, 1.0)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 22.0
	cam.position = Vector3(0, 0, 6.2)
	_vp.add_child(cam)
	# clé chaude-blanche en haut à gauche, contre-jour bleu à droite
	var key := DirectionalLight3D.new()
	key.light_energy = 1.15
	key.light_color = Color(1.0, 0.99, 0.96)
	key.rotation = Vector3(-0.55, -0.6, 0.0)
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.7
	rim.light_color = Color(0.55, 0.75, 1.0)
	rim.rotation = Vector3(0.25, 2.3, 0.0)
	_vp.add_child(rim)
	_pivot = Node3D.new()
	_pivot.rotation.x = -0.12
	_vp.add_child(_pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = build_mesh()
	mi.material_override = _material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(mi)

func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_t += dt
	# rotation lente, avec une respiration de vitesse pour que la face reste plus longtemps
	# visible que la tranche
	var a := _t * SPIN
	_pivot.rotation.y = a - 0.32 * sin(2.0 * a)
	_pivot.rotation.z = 0.04 * sin(_t * 0.7)

func _material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
varying vec3 lp;
varying vec3 ln;
void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}
void fragment() {
	// dégradé diagonal blanc (haut gauche) -> bleu clair (bas droite)
	float g = clamp(0.5 - 0.42 * lp.y + 0.22 * lp.x, 0.0, 1.0);
	vec3 white = vec3(0.30, 0.60, 1.0);   // remi 16 déc. : FINS = bleu du bouton JOUER (0.08, 0.47, 1.0)
	vec3 blue = vec3(0.04, 0.34, 0.86);
	vec3 col = mix(white, blue, g * g * 0.9 + g * 0.1);
	// champ (creux) un peu plus bleu, reliefs (rebord, aileron) plus blancs, tranche bleutée
	float face = abs(ln.z);
	float raised = smoothstep(0.135, 0.17, abs(lp.z)) * face;
	col = mix(col * vec3(0.80, 0.88, 1.0), mix(col, white, 0.6), raised);
	col = mix(col, col * vec3(0.78, 0.88, 1.0), 1.0 - face);
	ALBEDO = col;
	METALLIC = 0.35;
	ROUGHNESS = 0.22;
	SPECULAR = 0.6;
	// liseré lumineux bleu-blanc sur les bords vus de biais
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = vec3(0.55, 0.75, 1.0) * fr * 0.55;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

# --- maillage ------------------------------------------------------------------------

static func _hex(r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 6:
		var ang := PI * 0.5 + TAU * float(i) / 6.0   # pointe en haut, comme le HUD
		p.append(Vector2(cos(ang), sin(ang)) * r)
	return p

## Aileron (repris de Hud.fin_coin, y vers le haut ici).
static func _fin() -> PackedVector2Array:
	var fin := PackedVector2Array()
	var b0 := Vector2(-0.42, 0.42)
	var b1 := Vector2(0.18, 0.42)
	var tip := Vector2(0.40, -0.52)
	var c1 := Vector2(-0.30, -0.36)
	var c2 := Vector2(0.10, -0.05)
	var n := 10
	for i in n + 1:
		var k := float(i) / n
		fin.append(b0.lerp(c1, k).lerp(c1.lerp(tip, k), k))
	for i in range(1, n):
		var k := float(i) / n
		fin.append(tip.lerp(c2, k).lerp(c2.lerp(b1, k), k))
	fin.append(b1)
	var out := PackedVector2Array()
	for p in fin:
		out.append(Vector2(p.x * 0.80, -p.y * 0.80 + 0.03))
	return out

## Triangle avec normale plate imposée ; l'ordre des sommets est corrigé pour que la face
## avant (sens horaire vu de devant, convention Godot) regarde du côté de n.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var cr := (b - a).cross(c - a)
	if cr.length_squared() < 1e-12:
		return
	if cr.dot(n) > 0.0:
		var t := b
		b = c
		c = t
	var nn := cr.normalized()
	if nn.dot(n) < 0.0:
		nn = -nn
	st.set_normal(nn)
	st.add_vertex(a)
	st.set_normal(nn)
	st.add_vertex(b)
	st.set_normal(nn)
	st.add_vertex(c)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	_tri(st, a, b, c, out)
	_tri(st, a, c, d, out)

static func _v(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)

## Paroi verticale d'un contour fermé, de z0 à z1, normales vers l'extérieur du contour
## (ou vers l'intérieur si inward).
static func _wall(st: SurfaceTool, poly: PackedVector2Array, z0: float, z1: float, inward: bool) -> void:
	var n := poly.size()
	var ctr := Vector2.ZERO
	for p in poly:
		ctr += p
	ctr /= float(n)
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var e := b - a
		var nrm := Vector2(e.y, -e.x).normalized()
		if nrm.dot((a + b) * 0.5 - ctr) < 0.0:
			nrm = -nrm
		if inward:
			nrm = -nrm
		_quad(st, _v(a, z0), _v(b, z0), _v(b, z1), _v(a, z1), Vector3(nrm.x, nrm.y, 0.0))

static func build_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer := _hex(1.0)
	var outer_in := _hex(1.0 - BEVEL)
	var inner := _hex(RIM_IN)
	var fin := _fin()
	var fin_idx := Geometry2D.triangulate_polygon(fin)
	var top := THICK + RELIEF
	# tranche
	_wall(st, outer, -THICK + BEVEL * 0.5, THICK - BEVEL * 0.5, false)
	for sgn in [1.0, -1.0]:
		var s: float = sgn
		var fwd := Vector3(0, 0, s)
		# chanfrein : de la tranche jusqu'au dessus du rebord
		for i in 6:
			var j := (i + 1) % 6
			var mid := (outer[i] + outer[j]) * 0.5
			var o := Vector3(mid.x, mid.y, s).normalized()
			_quad(st, _v(outer[i], s * (THICK - BEVEL * 0.5)), _v(outer[j], s * (THICK - BEVEL * 0.5)),
				_v(outer_in[j], s * top), _v(outer_in[i], s * top), o)
		# dessus du rebord en relief
		for i in 6:
			var j := (i + 1) % 6
			_quad(st, _v(outer_in[i], s * top), _v(outer_in[j], s * top),
				_v(inner[j], s * top), _v(inner[i], s * top), fwd)
		# paroi intérieure du rebord (descend vers le champ)
		_wall(st, inner, s * THICK, s * top, true)
		# champ : hexagone intérieur moins l'aileron, triangulé par Geometry2D
		_field(st, inner, fin, s * THICK, fwd)
		# aileron en relief : dessus + paroi
		for k in range(0, fin_idx.size(), 3):
			_tri(st, _v(fin[fin_idx[k]], s * top), _v(fin[fin_idx[k + 1]], s * top),
				_v(fin[fin_idx[k + 2]], s * top), fwd)
		_wall(st, fin, s * THICK, s * top, false)
	return st.commit()

## Anneau entre l'hexagone intérieur et l'aileron : on fusionne les deux contours par un
## pont (polygone simple avec une couture) puis on triangule.
static func _field(st: SurfaceTool, hexa: PackedVector2Array, hole: PackedVector2Array, z: float, n: Vector3) -> void:
	# point de l'aileron le plus à droite et sommet d'hexagone le plus proche
	var hi := 0
	for i in hole.size():
		if hole[i].x > hole[hi].x:
			hi = i
	var oi := 0
	var best := INF
	for i in hexa.size():
		var d := hexa[i].distance_squared_to(hole[hi])
		if d < best:
			best = d
			oi = i
	# le trou doit tourner en sens inverse du contour extérieur
	var outer_cw := Geometry2D.is_polygon_clockwise(hexa)
	var h := hole.duplicate()
	if Geometry2D.is_polygon_clockwise(h) == outer_cw:
		h.reverse()
		hi = h.size() - 1 - hi
	var poly := PackedVector2Array()
	for k in hexa.size() + 1:
		poly.append(hexa[(oi + k) % hexa.size()])
	for k in h.size() + 1:
		poly.append(h[(hi + k) % h.size()])
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		_tri(st, _v(poly[idx[k]], z), _v(poly[idx[k + 1]], z), _v(poly[idx[k + 2]], z), n)
