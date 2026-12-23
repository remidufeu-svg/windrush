extends RefCounted
## Portique de signaux du bateau comité (d'après la photo d'une vraie régate de planche à voile) : deux jambes en tube alu
## sur le pont arrière, traverse horizontale qui dépasse de chaque bord, mâts de pavillons qui prolongent les jambes,
## mât central sur le toit avec panneau, haubans et drisses en cordage, bouée ronde noire, deux bouées de sauvetage
## sur la cabine, antenne. Les pavillons sont des tissus animés au shader (cloth_flag.gdshader).
## Repère du bateau : proue -Z, y = 0 à la flottaison (modèle deux_moteurs, toit à y = 3,28, cabine z -2,0 à 1,9).
## build(root) pose tout sous root et renvoie les pivots de pavillons (race.gd les oriente sous le vent).

const Batch := preload("res://scripts/world/boat_batch.gd")
const ORANGE := Color(0.95, 0.40, 0.03)
const YELLOW := Color(0.98, 0.78, 0.04)

const LEG_X := 1.5
const LEG_Z := 2.55
const DECK_Y := 1.12        # haut du plat-bord arrière
const BAR_Y := 5.1          # axe de la traverse
const BAR_HALF := 2.2
const MAST_TOP_L := 7.35
const MAST_TOP_R := 6.85

static var _alu: StandardMaterial3D
static var _rope: StandardMaterial3D
static var _rope_dark: StandardMaterial3D
static var _plastic: StandardMaterial3D
static var _orange: StandardMaterial3D
static var _ring_tex: ImageTexture


static func _tex(nm: String) -> Texture2D:
	var p := "res://assets/textures/boat/%s.jpg" % nm
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	return null


static func _mats() -> void:
	if _alu != null:
		return
	_alu = StandardMaterial3D.new()
	_alu.albedo_color = Color(0.80, 0.82, 0.83)
	_alu.metallic = 0.92
	_alu.roughness = 0.38
	_alu.roughness_texture = _tex("alu_r")
	_alu.normal_enabled = _tex("alu_n") != null
	_alu.normal_texture = _tex("alu_n")
	_alu.normal_scale = 0.5
	_alu.uv1_scale = Vector3(1.0, 3.0, 1.0)
	_rope = StandardMaterial3D.new()
	_rope.albedo_color = Color(0.86, 0.84, 0.76)
	_rope.roughness = 0.95
	_rope_dark = StandardMaterial3D.new()
	_rope_dark.albedo_color = Color(0.10, 0.10, 0.11)
	_rope_dark.roughness = 0.85
	_plastic = StandardMaterial3D.new()
	_plastic.albedo_color = Color(0.06, 0.06, 0.07)
	_plastic.roughness = 0.45
	# bouée de sauvetage : orange avec quatre bandes blanches, texture sur le sens de l'anneau
	var im := Image.create(128, 4, false, Image.FORMAT_RGB8)
	for x in 128:
		var band := (x % 32) < 8
		im.fill_rect(Rect2i(x, 0, 1, 4), Color(0.93, 0.93, 0.9) if band else Color(0.95, 0.33, 0.04))
	_ring_tex = ImageTexture.create_from_image(im)
	_orange = StandardMaterial3D.new()
	_orange.albedo_texture = _ring_tex
	_orange.roughness = 0.55
	_orange.texture_repeat = true


static func flag_material(c: Color, size: Vector2, emblem := 0, c2 := Color(0.02, 0.02, 0.02)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/cloth_flag.gdshader")
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("col2", c2)
	m.set_shader_parameter("emblem", emblem)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("phase", randf() * TAU)
	m.set_shader_parameter("wave_amp", 0.05 + 0.07 * size.x)
	var n := _tex("flag_cloth_n")
	if n != null:
		m.set_shader_parameter("cloth_n", n)
		m.set_shader_parameter("cloth_r", _tex("flag_cloth_r"))
	return m


## Pavillon : pivot à la drisse, tissu vers +X (race.gd tourne le pivot sous le vent).
static func make_flag(parent: Node3D, pos: Vector3, w: float, h: float, mat: Material) -> Node3D:
	var piv := Node3D.new()
	piv.name = "Pavillon"
	piv.position = pos
	var q := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = Vector2(w, h)
	pm.subdivide_width = 28
	pm.subdivide_depth = 8
	q.mesh = pm
	q.material_override = mat
	q.position = Vector3(w * 0.5, -h * 0.5, 0.0)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.extra_cull_margin = 0.5
	q.visibility_range_end = 600.0
	piv.add_child(q)
	parent.add_child(piv)
	return piv


static func build(root: Node3D) -> Array:
	_mats()
	var b := Batch.new()
	var flags: Array = []
	var Lx := Vector3(-LEG_X, 0, LEG_Z)
	var Rx := Vector3(LEG_X, 0, LEG_Z)
	# jambes : tube de 60 mm du plat-bord jusqu'à la traverse, mât de pavillon de 40 mm au-dessus
	for s in [-1.0, 1.0]:
		var x: float = s * LEG_X
		var top: float = MAST_TOP_L if s < 0.0 else MAST_TOP_R
		b.tube(Vector3(x, DECK_Y, LEG_Z), Vector3(x, BAR_Y, LEG_Z), 0.032, 0.032, _alu, 10)
		b.tube(Vector3(x, BAR_Y, LEG_Z), Vector3(x, top, LEG_Z), 0.022, 0.018, _alu, 8)
		b.ball(Vector3(x, top + 0.02, LEG_Z), 0.03, _alu, 8)
		# platine de pied et collier de jonction
		b.tube(Vector3(x, DECK_Y, LEG_Z), Vector3(x, DECK_Y + 0.025, LEG_Z), 0.075, 0.075, _alu, 12)
		b.tube(Vector3(x, DECK_Y + 0.025, LEG_Z), Vector3(x, DECK_Y + 0.12, LEG_Z), 0.045, 0.036, _plastic, 10)
		# rotule de traverse : manchon croisé aux jambes
		b.box(Vector3(x, BAR_Y, LEG_Z), Vector3(0.10, 0.10, 0.10), _alu)
		b.tube(Vector3(x, BAR_Y - 0.08, LEG_Z), Vector3(x, BAR_Y + 0.12, LEG_Z), 0.034, 0.034, _plastic, 8)
		# deuxième collier à mi-hauteur de la jambe (hauban d'angle)
		b.tube(Vector3(x, 3.2, LEG_Z - 0.04), Vector3(x, 3.26, LEG_Z - 0.04), 0.042, 0.042, _plastic, 8)
		# drisse : cordage le long du mât, cale-drisse au pied
		var hx := Vector3(x, 0, LEG_Z + 0.045)
		b.tube(Vector3(hx.x, BAR_Y + 0.15, hx.z), Vector3(hx.x, top - 0.05, hx.z), 0.0045, 0.0045, _rope, 4)
		b.tube(Vector3(hx.x, 2.5, hx.z), Vector3(hx.x, BAR_Y + 0.15, hx.z), 0.0045, 0.0045, _rope, 4)
		b.box(Vector3(x, 2.4, LEG_Z + 0.06), Vector3(0.05, 0.08, 0.035), _plastic)
		b.tube(Vector3(x, 2.4, LEG_Z + 0.06), Vector3(x + s * 0.05, 2.2, LEG_Z + 0.10), 0.004, 0.004, _rope, 4)
	# traverse horizontale, bouchons aux deux bouts
	b.tube(Vector3(-BAR_HALF, BAR_Y, LEG_Z), Vector3(BAR_HALF, BAR_Y, LEG_Z), 0.028, 0.028, _alu, 10)
	for s in [-1.0, 1.0]:
		b.ball(Vector3(s * BAR_HALF, BAR_Y, LEG_Z), 0.034, _plastic, 8)
		# jonction de la traverse (manchon central plus gros)
		b.tube(Vector3(s * (LEG_X + 0.12), BAR_Y, LEG_Z), Vector3(s * (LEG_X + 0.20), BAR_Y, LEG_Z), 0.04, 0.04, _alu, 8)
	# contre-fiches en diagonale vers le toit de la cabine, à l'avant
	for s in [-1.0, 1.0]:
		b.tube(Vector3(s * 0.55, BAR_Y - 0.03, LEG_Z), Vector3(s * 0.95, 3.30, 1.55), 0.017, 0.017, _alu, 6)
		b.tube(Vector3(s * 0.95, 3.30, 1.55), Vector3(s * 0.95, 3.34, 1.55), 0.045, 0.045, _alu, 8)
	# hauban central avant de la traverse vers le toit (triangulation)
	b.tube(Vector3(0.0, BAR_Y + 0.02, LEG_Z), Vector3(0.0, 3.30, 0.9), 0.014, 0.014, _alu, 6)
	# mât central sur le toit avec panneau de signaux
	var mx := 0.0
	b.tube(Vector3(mx, 3.28, 0.55), Vector3(mx, 6.0, 0.55), 0.026, 0.02, _alu, 8)
	b.tube(Vector3(mx, 3.28, 0.55), Vector3(mx, 3.36, 0.55), 0.07, 0.07, _alu, 10)
	b.tube(Vector3(mx, 4.2, 0.55), Vector3(mx, 4.26, 0.55), 0.04, 0.04, _plastic, 8)
	b.tube(Vector3(mx, 5.0, 0.55), Vector3(mx, 5.06, 0.55), 0.04, 0.04, _plastic, 8)
	# panneau : plaque bleue cadre alu, bandes blanche et rouge
	var pc := Vector3(mx, 4.62, 0.60)
	var pm_blue := _flat(Color(0.05, 0.22, 0.62), 0.55)
	var pm_white := _flat(Color(0.93, 0.93, 0.9), 0.6)
	var pm_red := _flat(Color(0.85, 0.12, 0.10), 0.55)
	b.box(pc, Vector3(0.82, 0.58, 0.015), pm_blue)
	b.box(pc + Vector3(0.0, 0.0, 0.009), Vector3(0.74, 0.06, 0.004), pm_white)
	b.box(pc + Vector3(-0.14, 0.0, 0.012), Vector3(0.16, 0.30, 0.004), pm_red)
	b.box(pc + Vector3(0.14, 0.0, 0.012), Vector3(0.16, 0.30, 0.004), pm_white)
	for e in [Vector3(-0.42, 0.0, 0.0), Vector3(0.42, 0.0, 0.0)]:
		b.box(pc + e, Vector3(0.02, 0.60, 0.022), _alu)
	b.box(pc + Vector3(0.0, 0.30, 0.0), Vector3(0.86, 0.02, 0.022), _alu)
	b.box(pc + Vector3(0.0, -0.30, 0.0), Vector3(0.86, 0.02, 0.022), _alu)
	# bouée ronde noire (marque de signal) sous le bout gauche de la traverse
	b.tube(Vector3(-BAR_HALF + 0.12, BAR_Y, LEG_Z), Vector3(-BAR_HALF + 0.12, BAR_Y - 0.95, LEG_Z), 0.004, 0.004, _rope_dark, 4)
	b.ball(Vector3(-BAR_HALF + 0.12, BAR_Y - 1.18, LEG_Z), 0.22, _plastic, 14)
	# trois bouts qui pendent de la traverse, avec nœud en bas
	for x in [-1.1, 0.7, 1.25]:
		b.tube(Vector3(x, BAR_Y - 0.02, LEG_Z), Vector3(x, BAR_Y - 1.4, LEG_Z + 0.02), 0.005, 0.005, _rope, 4)
		b.ball(Vector3(x, BAR_Y - 1.42, LEG_Z + 0.02), 0.014, _rope, 6)
	# haubans : du haut de chaque mât vers l'étrave et l'arrière du pont (cordage fin)
	b.tube(Vector3(-LEG_X, BAR_Y + 0.35, LEG_Z), Vector3(-0.35, 1.25, -4.2), 0.006, 0.006, _rope_dark, 4)
	b.tube(Vector3(LEG_X, BAR_Y + 0.35, LEG_Z), Vector3(0.35, 1.25, -4.2), 0.006, 0.006, _rope_dark, 4)
	b.tube(Vector3(-LEG_X, BAR_Y + 0.5, LEG_Z), Vector3(-1.2, 1.0, 5.0), 0.005, 0.005, _rope_dark, 4)
	b.tube(Vector3(LEG_X, BAR_Y + 0.5, LEG_Z), Vector3(1.2, 1.0, 5.0), 0.005, 0.005, _rope_dark, 4)
	# antenne VHF au bout droit de la traverse
	b.tube(Vector3(BAR_HALF - 0.05, BAR_Y, LEG_Z), Vector3(BAR_HALF - 0.05, BAR_Y + 1.1, LEG_Z), 0.007, 0.003, _alu, 6)
	# bouées de sauvetage fixées sur la paroi arrière de la cabine
	for s in [-1.0, 1.0]:
		b.torus(Vector3(s * 0.62, 2.35, 2.02), Vector3(0, 0, 1), 0.28, 0.075, _orange, 22, 8)
		b.tube(Vector3(s * 0.62, 2.62, 2.0), Vector3(s * 0.62, 2.75, 2.0), 0.01, 0.01, _rope, 4)
		b.box(Vector3(s * 0.62, 2.76, 1.98), Vector3(0.05, 0.03, 0.04), _alu)
	var meshes := b.commit(root, 450.0, true)
	for m in meshes:
		(m as GeometryInstance3D).extra_cull_margin = 2.0
	# pavillons : orange à gauche, jaune à emblème noir à droite (photo), orange plus petit en haut du mât central
	var fo := Vector2(1.45, 0.95)
	flags.append(make_flag(root, Vector3(-LEG_X + 0.045, MAST_TOP_L - 0.12, LEG_Z + 0.02), fo.x, fo.y, flag_material(ORANGE, fo)))
	var fy := Vector2(1.15, 0.78)
	flags.append(make_flag(root, Vector3(LEG_X + 0.045, MAST_TOP_R - 0.12, LEG_Z + 0.02), fy.x, fy.y, flag_material(YELLOW, fy, 1)))
	var fc := Vector2(0.78, 0.52)
	flags.append(make_flag(root, Vector3(mx + 0.03, 5.98, 0.58), fc.x, fc.y, flag_material(Color(0.95, 0.95, 0.93), fc, 3, Color(0.05, 0.22, 0.62))))
	return flags


static var _flat_cache := {}

static func _flat(c: Color, rough: float) -> StandardMaterial3D:
	var k := "%s_%s" % [c, rough]
	if not _flat_cache.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_flat_cache[k] = m
	return _flat_cache[k]
