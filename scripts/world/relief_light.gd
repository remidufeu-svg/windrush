extends Node
## Ombres longues du relief : falaises, collines, arbres et maisons font de l'ombre à toute distance, sur la terre
## et sur la mer, et les creux reçoivent moins de ciel. Les ombres du moteur s'arrêtent à 60 m et le terrain n'en
## projette pas (trop cher) : au loin tout paraissait posé sur une lumière plate.
## Une carte (shaders/relief_bake.gdshader) est dessinée UNE fois par position du soleil ; les matériaux du décor la
## lisent une fois par pixel (relief_light.gdshaderinc). Aucun calcul pendant la partie. Réglage « relief_light ».
## Créé par SkyEnv.build() ; Terrain donne le relief (poser) une fois le décor construit.

const SH := preload("res://shaders/relief_bake.gdshader")
const PAS := 2.5              # m par texel
const H_MIN := 1.2            # objets plus bas ignorés (m)
const FORCE := 1.0
## Portée des ombres du moteur (m) : la carte prend le relais plus tôt, ce qui rembourse son coût et affine les ombres proches.
const PORTEE := 48.0
const PORTEE_SANS := 60.0     # réglage coupé ou autre map
## Plantes qui font de l'ombre (en dôme) ; les maisons sont ajoutées à part (en boîte).
const ARBRES := ["Pins", "Feuillus", "Masses", "Ajoncs", "Fourres"]

static var _sol: ImageTexture
static var _obj: ImageTexture
static var _rect := Rect2()
static var _max := 100.0
static var _rev := 0

var sky: Node
var _vp: SubViewport
var _mat: ShaderMaterial
var _fait := -1               # révision du relief déjà dessinée
var _dir := Vector3.ZERO      # soleil de la carte courante
var _etat := []

func _init(p_sky: Node) -> void:
	sky = p_sky
	name = "ReliefLight"

## Relief et décor de la map : hauteurs hgt (gw x gh, pas step, origine gx0, gz0) et scène des objets.
static func poser(pg: Object, scene: Node3D) -> void:
	var gw: int = pg.gw
	var gh: int = pg.gh
	if gw < 2 or gh < 2:
		return
	var im := Image.create_from_data(gw, gh, false, Image.FORMAT_RF, (pg.hgt as PackedFloat32Array).to_byte_array())
	_sol = ImageTexture.create_from_image(im)
	# un texel couvre un pas de la grille, centré sur son point
	_rect = Rect2(pg.gx0 - pg.step * 0.5, pg.gz0 - pg.step * 0.5, gw * pg.step, gh * pg.step)
	_max = 0.0
	for h: float in pg.hgt:
		_max = maxf(_max, h)
	_objets(pg, scene)
	_rev += 1

static func oublier() -> void:
	_sol = null
	_obj = null
	_rev += 1

static func _objets(pg: Object, scene: Node3D) -> void:
	var w := int(_rect.size.x / PAS)
	var h := int(_rect.size.y / PAS)
	var px := PackedFloat32Array()
	px.resize(w * h)
	px.fill(-100.0)
	for g: String in ARBRES:
		var root := scene.get_node_or_null(g)
		if root == null:
			continue
		for c in root.get_children():
			var m := c as MultiMeshInstance3D
			# un seul niveau de détail : les autres sont les mêmes arbres
			if m == null or m.multimesh == null or m.multimesh.mesh == null or not String(m.name).ends_with("_L0"):
				continue
			var bb := m.multimesh.mesh.get_aabb()
			for i in m.multimesh.instance_count:
				_tampon(px, w, h, m.transform * m.multimesh.get_instance_transform(i), bb, true)
	# maisons : toutes les variantes proches (les « _loin » sont les mêmes maisons simplifiées)
	for g in ["Maisons", "Hameaux"]:
		var root := scene.get_node_or_null(g)
		if root == null:
			continue
		for m: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
			if m.multimesh == null or m.multimesh.mesh == null or String(m.name).ends_with("_loin"):
				continue
			var bb := m.multimesh.mesh.get_aabb()
			if maxf(bb.size.x, bb.size.z) > 40.0:
				continue
			for i in m.multimesh.instance_count:
				_tampon(px, w, h, m.transform * m.multimesh.get_instance_transform(i), bb, false)
	_obj = ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RF, px.to_byte_array()))

## Empreinte d'un objet : sa boîte tournée, en dôme pour un arbre.
static func _tampon(px: PackedFloat32Array, w: int, h: int, xf: Transform3D, bb: AABB, dome: bool) -> void:
	var haut := bb.size.y * xf.basis.y.length()
	if haut < H_MIN:
		return
	var c := xf * bb.get_center()
	var top := c.y + haut * 0.5
	_max = maxf(_max, top)
	var ax := Vector2(xf.basis.x.x, xf.basis.x.z) * bb.size.x * 0.5
	var az := Vector2(xf.basis.z.x, xf.basis.z.z) * bb.size.z * 0.5
	var ex := absf(ax.x) + absf(az.x)
	var ez := absf(ax.y) + absf(az.y)
	var i0 := maxi(0, int(floorf((c.x - ex - _rect.position.x) / PAS)))
	var i1 := mini(w - 1, int((c.x + ex - _rect.position.x) / PAS))
	var j0 := maxi(0, int(floorf((c.z - ez - _rect.position.y) / PAS)))
	var j1 := mini(h - 1, int((c.z + ez - _rect.position.y) / PAS))
	var la := maxf(ax.length_squared(), 0.01)
	var lz := maxf(az.length_squared(), 0.01)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var p := Vector2(_rect.position.x + (i + 0.5) * PAS - c.x, _rect.position.y + (j + 0.5) * PAS - c.z)
			var u := p.dot(ax) / la
			var v := p.dot(az) / lz
			var y := top
			if dome:
				var r := u * u + v * v
				if r > 1.0:
					continue
				y = top - haut * 0.45 * r
			elif absf(u) > 1.0 or absf(v) > 1.0:
				continue
			var k := j * w + i
			if y > px[k]:
				px[k] = y

func _ready() -> void:
	RenderingServer.global_shader_parameter_set("relief_force", 0.0)

func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("relief_force", 0.0)

func _process(_dt: float) -> void:
	var sun: DirectionalLight3D = sky.sun
	var k := 0.0
	if _sol != null and sun != null and not sky.menu_mood and bool(Settings.qv("relief_light", true)):
		var d := sun.global_transform.basis.z   # vers le soleil
		# soleil rasant ou couché : l'ombre couvrirait tout, elle se fond dans la lumière du ciel
		if d.y > 0.02:
			k = FORCE
			if _fait != _rev or d.dot(_dir) < 0.99999:
				_dessiner(d)
			_lumiere(sun, d)
	if _etat.is_empty() or _etat[0] != k:
		_etat = [k]
		RenderingServer.global_shader_parameter_set("relief_force", k)
		# le mode photo règle sa propre portée : ne pas y toucher
		if sun != null and sun.directional_shadow_max_distance <= PORTEE_SANS:
			sun.directional_shadow_max_distance = PORTEE if k > 0.0 else PORTEE_SANS

func _dessiner(d: Vector3) -> void:
	if _vp == null:
		_vp = SubViewport.new()
		_vp.disable_3d = true
		_vp.use_hdr_2d = true      # hauteurs en mètres : il faut des flottants
		_vp.transparent_bg = true
		_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_vp)
		var r := ColorRect.new()
		_mat = ShaderMaterial.new()
		_mat.shader = SH
		r.material = _mat
		_vp.add_child(r)
	if _fait != _rev:
		_vp.size = Vector2i(_obj.get_size())
		(_vp.get_child(0) as ColorRect).size = _obj.get_size()
		_mat.set_shader_parameter("sol", _sol)
		_mat.set_shader_parameter("objets", _obj)
		_mat.set_shader_parameter("etendue", _rect.size)
		_mat.set_shader_parameter("haut_max", _max + 1.0)
		RenderingServer.global_shader_parameter_set("relief_map", _vp.get_texture())
		RenderingServer.global_shader_parameter_set("relief_rect",
			Vector4(_rect.position.x, _rect.position.y, _rect.size.x, _rect.size.y))
	_mat.set_shader_parameter("soleil", d)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_fait = _rev
	_dir = d
	RenderingServer.global_shader_parameter_set("relief_dir", d)

## Lumière directe et lumière du ciel du moment, pour le rapport ombre / soleil.
var _l := Vector3.ZERO
var _a := Vector3.ZERO
func _lumiere(sun: DirectionalLight3D, _d: Vector3) -> void:
	var c := sun.light_color.srgb_to_linear() * sun.light_energy * sun.shadow_opacity
	var l := Vector3(c.r, c.g, c.b)
	var env: Environment = sky.env
	var z: Color = (sky.sky_mat.get_shader_parameter("zenith") as Color).srgb_to_linear()
	var h: Color = (sky.sky_mat.get_shader_parameter("horizon") as Color).srgb_to_linear()
	var ciel := z.lerp(h, 0.45)
	var m := env.ambient_light_color.srgb_to_linear().lerp(ciel, env.ambient_light_sky_contribution) * env.ambient_light_energy
	var a := Vector3(maxf(m.r, 0.02), maxf(m.g, 0.02), maxf(m.b, 0.02))
	if l.is_equal_approx(_l) and a.is_equal_approx(_a):
		return
	_l = l
	_a = a
	RenderingServer.global_shader_parameter_set("relief_sun", l)
	RenderingServer.global_shader_parameter_set("relief_amb", a)
