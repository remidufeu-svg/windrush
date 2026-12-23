extends RefCounted
## Planche de vague TRIOTONE TRIDENT (marque inventée, remi 14 déc.).
## Forme : Gear (_wave_half_width, thick_t, bottom_t, WAVE_PROF = rails ronds sur toute la
## hauteur). Ici : coque peinte (pont fibre citron, carène carbone anthracite), pad avant
## d'une pièce sous les deux straps avant, pad arrière dans l'axe avec kick, trois straps
## (deux devant, un derrière au centre), inserts de toutes les positions, thruster (aileron
## central + deux latéraux carrossés), rail de pied de mât, vis de dégazage, plug de leash.
## Pas de class_name (cache global de l'éditeur) : Gear le charge par load().

const TEX_DIR := "res://assets/textures/boards/"
const SH_PAINT := "res://shaders/wave_paint.gdshader"
const Custom := preload("res://scripts/core/custom.gd")

## Couleurs réglables dans l'atelier (Custom, section "board", clés "wave_<nom>"), en hexa de
## la palette des voiles (SailDesign.PALETTE). Valeurs d'origine : pont citron, accent cyan,
## lettrage noir, nom blanc, carène noire à liserés citron, pads noirs liserés cyan.
const COLOR_KEYS := ["deck", "accent", "ink", "name", "bottom", "bottom_acc", "bottom_name", "pad", "piping", "strap"]
const DEFAULTS := {
	"deck": "dfe03a", "accent": "23a9e1", "ink": "141619", "name": "f2f4f5",
	"bottom": "141619", "bottom_acc": "dfe03a", "bottom_name": "b9c0c5",
	"pad": "141619", "piping": "23a9e1", "strap": "dfe03a",
}
## Styles prêts à l'emploi pour l'atelier : [nom, {clé: couleur}].
const PRESETS := [
	["Citron", {}],
	["Lagon", {"deck": "1fb5b0", "accent": "f2f4f5", "ink": "13204a", "name": "f2f4f5", "bottom": "13204a",
			"bottom_acc": "1fb5b0", "bottom_name": "5ab3f0", "pad": "13204a", "piping": "f2f4f5", "strap": "1fb5b0"}],
	["Lave", {"deck": "f26a1b", "accent": "141619", "ink": "141619", "name": "ff9a1e", "bottom": "3a3f45",
			"bottom_acc": "f26a1b", "bottom_name": "b9c0c5", "pad": "3a3f45", "piping": "f26a1b", "strap": "f26a1b"}],
	["Neige", {"deck": "f2f4f5", "accent": "c8202a", "ink": "141619", "name": "c8202a", "bottom": "b9c0c5",
			"bottom_acc": "c8202a", "bottom_name": "141619", "pad": "f2f4f5", "piping": "c8202a", "strap": "141619"}],
	["Nuit", {"deck": "13204a", "accent": "dfe03a", "ink": "f2f4f5", "name": "dfe03a", "bottom": "141619",
			"bottom_acc": "23a9e1", "bottom_name": "3a3f45", "pad": "141619", "piping": "dfe03a", "strap": "23a9e1"}],
	["Corail", {"deck": "f2665a", "accent": "0e5e66", "ink": "0e5e66", "name": "f2f4f5", "bottom": "0e5e66",
			"bottom_acc": "f2665a", "bottom_name": "f2f4f5", "pad": "0e5e66", "piping": "f2665a", "strap": "f2f4f5"}],
]


## Couleur choisie (ou d'origine) pour une clé de COLOR_KEYS.
static func color(key: String) -> Color:
	var v := str(Custom.get_v("board", "wave_" + key, DEFAULTS.get(key, "ffffff")))
	if v == "" or not Color.html_is_valid(v):
		v = str(DEFAULTS.get(key, "ffffff"))
	return Color.html(v)


## Empreinte des couleurs (clé de cache des planches construites).
static func signature() -> String:
	var out := ""
	for k: String in COLOR_KEYS:
		out += color(k).to_html(false)
	return out.md5_text().substr(0, 8)

static var _mats := {}


static func build(fin_cm: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Board"
	var mesh := ArrayMesh.new()

	var st_deck := SurfaceTool.new()
	var st_bot := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bot.begin(Mesh.PRIMITIVE_TRIANGLES)
	Gear._build_hull(st_deck, st_bot)
	Gear._commit(st_deck, mesh, _board_mat(false))
	Gear._commit(st_bot, mesh, _board_mat(true))

	# --- pads ---
	var st_pad := SurfaceTool.new()
	st_pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_edge := SurfaceTool.new()
	st_edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pad_col := color("pad")
	Gear._build_pad_poly(st_pad, _front_pad_poly(), st_edge, pad_col, _front_bump)
	Gear._build_pad_poly(st_pad, _back_pad_poly(), st_edge, pad_col, _back_bump)
	Gear._commit(st_pad, mesh, Gear._mat_cached("pad", pad_col))
	Gear._commit(st_edge, mesh, _edge_mat(pad_col.lerp(color("piping"), 0.75)))

	# --- thruster ---
	var st_fin := SurfaceTool.new()
	st_fin.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_fins(st_fin, fin_cm)
	Gear._commit(st_fin, mesh, Gear.carbon_material(5.2, true))
	# nommé : Windsurfer le masque quand il est sous l'eau
	mesh.surface_set_name(mesh.get_surface_count() - 1, "fin")

	# --- quincaillerie : rail de mât, inserts, straps, vis de dégazage, plug de leash ---
	var st_hw := SurfaceTool.new()
	st_hw.begin(Mesh.PRIMITIVE_TRIANGLES)
	Gear.begin_straps()
	_build_hardware(st_hw)
	var hw_mat := StandardMaterial3D.new()
	hw_mat.vertex_color_use_as_albedo = true
	hw_mat.roughness = 0.6
	Gear.add_micro_tri(hw_mat, "grain", 3.0, 30.0, 0.2)
	Gear._commit(st_hw, mesh, hw_mat)
	Gear.commit_straps(mesh)

	var mi := MeshInstance3D.new()
	mi.name = "Hull"
	mi.mesh = mesh
	root.add_child(mi)

	var st_mf := SurfaceTool.new()
	st_mf.begin(Mesh.PRIMITIVE_TRIANGLES)
	Gear._build_mast_foot(st_mf)
	var mf_mesh := ArrayMesh.new()
	var mf_mat := StandardMaterial3D.new()
	mf_mat.vertex_color_use_as_albedo = true
	mf_mat.roughness = 0.85
	Gear.add_micro_tri(mf_mat, "grain", 3.0, 60.0, 0.25)
	Gear._commit(st_mf, mf_mesh, mf_mat)
	var mf := MeshInstance3D.new()
	mf.name = "MastFoot"
	mf.mesh = mf_mesh
	mf.position = Gear.MAST_FOOT
	root.add_child(mf)
	return root


# ---------------------------------------------------------------------------
# Pads
# ---------------------------------------------------------------------------

## Point (u = fraction de la demi-largeur locale, z) -> plan de la planche.
static func _uz(u: float, z: float) -> Vector2:
	return Vector2(u * Gear.half_width_t(Gear.station_t(z)), z)


## Pad avant d'une pièce sous les deux straps : deux ailes vers les rails, taille resserrée
## au centre (nœud papillon), pans coupés. Couvre tous les crans des straps avant.
static func _front_pad_poly() -> PackedVector2Array:
	var half := [Vector2(0.0, 0.215), Vector2(0.2, 0.19), Vector2(0.52, 0.2), Vector2(0.74, 0.25),
			Vector2(0.8, 0.33), Vector2(0.8, 0.45), Vector2(0.72, 0.54), Vector2(0.48, 0.575),
			Vector2(0.24, 0.54), Vector2(0.0, 0.51)]
	var out := PackedVector2Array()
	for q: Vector2 in half:
		out.append(_uz(q.x, q.y))
	for i in range(half.size() - 2, 0, -1):
		var q: Vector2 = half[i]
		out.append(_uz(-q.x, q.y))
	# sens horaire vu de dessus -> Gear le gère (aire signée)
	return out


static func _front_bump(q: Vector2) -> float:
	var w := Gear.half_width_t(Gear.station_t(q.y))
	var u := absf(q.x) / w
	var sf := Gear.strap_front()
	# bourrelet côté rail sous le talon, voûte plantaire sous chaque strap, gorge centrale
	var rail := smoothstep(0.6, 0.76, u) * smoothstep(0.26, 0.34, q.y) * (1.0 - smoothstep(0.46, 0.53, q.y))
	var arch := exp(-pow((absf(q.x) - sf.x + 0.01) / 0.045, 2.0) - pow((q.y - sf.z - 0.04) / 0.06, 2.0))
	var gut := exp(-pow(q.x / 0.025, 2.0)) * smoothstep(0.24, 0.3, q.y) * (1.0 - smoothstep(0.46, 0.5, q.y))
	return 0.008 * rail + 0.005 * arch - 0.003 * gut


## Pad arrière dans l'axe, bord avant en V, arrière arrondi qui suit la poupe.
static func _back_pad_poly() -> PackedVector2Array:
	var half := [Vector2(0.0, 0.69), Vector2(0.3, 0.655), Vector2(0.68, 0.67), Vector2(0.78, 0.74),
			Vector2(0.78, 0.86), Vector2(0.72, 0.94), Vector2(0.55, 0.99), Vector2(0.28, 1.01),
			Vector2(0.0, 1.015)]
	var out := PackedVector2Array()
	for q: Vector2 in half:
		out.append(_uz(q.x, q.y))
	for i in range(half.size() - 2, 0, -1):
		var q: Vector2 = half[i]
		out.append(_uz(-q.x, q.y))
	return out


static func _back_bump(q: Vector2) -> float:
	var w := Gear.half_width_t(Gear.station_t(q.y))
	var u := absf(q.x) / w
	# kick de poupe relevé, petits bourrelets latéraux, rainures transversales légères
	var kick := 0.017 * smoothstep(0.93, 1.005, q.y)
	var side := 0.006 * smoothstep(0.5, 0.7, u) * smoothstep(0.7, 0.76, q.y) * (1.0 - smoothstep(0.9, 0.96, q.y))
	return kick + side


static func _edge_mat(col: Color) -> StandardMaterial3D:
	var key := "edge|" + col.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.8
	m.metallic_specular = 0.2
	_mats[key] = m
	return m


# ---------------------------------------------------------------------------
# Thruster
# ---------------------------------------------------------------------------

## Aileron central (moitié de la taille choisie, 16-24 cm) à 10 cm du tableau, latéraux de
## ~55 % de sa profondeur à 33 cm, près des rails : carrossés vers l'extérieur (7°), pincés
## vers l'avant (toe-in 3°), profil plat côté intérieur.
static func _build_fins(st: SurfaceTool, fin_cm: float) -> void:
	var tail := Gear.TAIL_Z
	var dc := clampf(fin_cm * 0.45, 16.0, 24.0) / 100.0
	_fin(st, Vector3(0.0, 0.0, tail - 0.25), dc, 0.115, 0.0, 0.0, 0)
	var ds := dc * 0.55
	var zs := tail - 0.42
	var ts := Gear.station_t(zs)
	var xs := Gear.half_width_t(ts) - 0.04
	for sgn: float in [1.0, -1.0]:
		_fin(st, Vector3(xs * sgn, 0.0, zs), ds, 0.1, deg_to_rad(7.0) * sgn, deg_to_rad(3.0) * sgn, int(sgn))


## Aileron de vague : bord d'attaque en arc, saumon arrondi, flèche marquée.
## base = point du pied (x, -, z du bord d'attaque), depth profondeur, c0 corde en pied,
## cant inclinaison autour de l'axe de la planche, toe pince, side 0 symétrique / ±1 latéral
## (face plate côté axe).
static func _fin(st: SurfaceTool, base: Vector3, depth: float, c0: float, cant: float, toe: float, side: int) -> void:
	var fx := [0.0, 0.015, 0.05, 0.12, 0.25, 0.42, 0.6, 0.78, 0.92, 1.0]
	var n := 14
	var y0 := _bottom_y(base.x, base.z + c0 * 0.5) + 0.004
	var xf := Transform3D(Basis(Vector3(0, 1, 0), toe) * Basis(Vector3(0, 0, 1), cant), Vector3(base.x, y0, base.z))
	var rings: Array[PackedVector3Array] = []
	for si in n + 1:
		var s := float(si) / n
		var y := -depth * s
		var chord := maxf(c0 * (1.0 - 0.5 * s) * sqrt(maxf(0.0, 1.0 - pow(s, 5.0))), 0.003)
		# flèche : le bord d'attaque recule en arc, le bord de fuite remonte
		var le := 0.62 * c0 * pow(s, 1.25) + (c0 * (1.0 - 0.5 * s) - chord) * 0.6
		var tc := lerpf(0.1, 0.075, s)
		# épaisseur relative des faces +x et -x (latéral : face côté axe presque plate)
		var kp := 1.0 if side == 0 else (1.7 if side > 0 else 0.25)
		var km := 1.0 if side == 0 else (0.25 if side > 0 else 1.7)
		var ring := PackedVector3Array()
		for x: float in fx:
			ring.append(Vector3(Gear._naca(x, tc) * chord * kp, y, le + x * chord))
		for j in range(fx.size() - 2, 0, -1):
			var x: float = fx[j]
			ring.append(Vector3(-Gear._naca(x, tc) * chord * km, y, le + x * chord))
		for k in ring.size():
			ring[k] = xf * ring[k]
		rings.append(ring)
	st.set_smooth_group(0)
	Gear.ring_strip(st, rings, true, true)
	# boîtier : plaque noire affleurant la carène autour du pied
	st.set_smooth_group(-1)


## Hauteur du dessous de la coque (V compris) en x, z.
static func _bottom_y(x: float, z: float) -> float:
	var t := Gear.station_t(z)
	var u := clampf(absf(x) / Gear.half_width_t(t), 0.0, 1.0)
	return Gear.bottom_t(t) - 0.006 * smoothstep(0.45, 0.85, t) * (1.0 - u)


# ---------------------------------------------------------------------------
# Quincaillerie
# ---------------------------------------------------------------------------

static func _build_hardware(st: SurfaceTool) -> void:
	# rail de pied de mât encastré (plus court qu'en slalom) et graduations
	st.set_smooth_group(-1)
	st.set_color(Color(0.03, 0.03, 0.035))
	var z_f := Gear.MAST_TRACK_FRONT.z - 0.02
	var z_b := Gear.MAST_TRACK_BACK.z + 0.02
	var y0 := Gear.deck_y(0.0, Gear.MAST_FOOT.z) + 0.0015
	var p00 := Vector3(-0.012, Gear.deck_y(0.0, z_f) + 0.0015, z_f)
	var p01 := Vector3(0.012, Gear.deck_y(0.0, z_f) + 0.0015, z_f)
	var p10 := Vector3(-0.012, Gear.deck_y(0.0, z_b) + 0.0015, z_b)
	var p11 := Vector3(0.012, Gear.deck_y(0.0, z_b) + 0.0015, z_b)
	st.add_vertex(p00); st.add_vertex(p01); st.add_vertex(p11)
	st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p10)
	# fente centrale du rail (plus sombre) et bords alu
	for sx: float in [-1.0, 1.0]:
		st.set_color(Color(0.42, 0.43, 0.46))
		var a := Vector3(0.012 * sx, y0 + 0.0003, z_f)
		var b := Vector3(0.009 * sx, y0 + 0.0003, z_f)
		var c := Vector3(0.009 * sx, y0 + 0.0003, z_b)
		var d := Vector3(0.012 * sx, y0 + 0.0003, z_b)
		if sx > 0.0:
			Gear._tri(st, a, c, b); Gear._tri(st, a, d, c)
		else:
			Gear._tri(st, a, b, c); Gear._tri(st, a, c, d)

	# vis de dégazage (devant le rail) et plug de leash (devant le pad arrière... sur la poupe)
	_plug(st, Vector3(0.0, 0.0, z_f - 0.05), 0.011, Color(0.62, 0.63, 0.66), Color(0.05, 0.05, 0.06))
	_plug(st, Vector3(0.0, 0.0, Gear.TAIL_Z - 0.045), 0.013, Color(0.05, 0.05, 0.055), Color(0.6, 0.61, 0.64))

	# inserts de toutes les positions (deux vis par strap) : petits disques sombres
	# (écartement : seulement la rangée du milieu et celle du strap posé, sinon trop de points)
	var off := Gear.wave_strap_offsets()
	for fz in range(-Gear.WAVE_STRAP_RANGE, Gear.WAVE_STRAP_RANGE + 1):
		for fw in ([0] if off.y == 0 else [0, off.y]):
			var c := Gear.WAVE_STRAP_FRONT + Vector3(fw * Gear.WAVE_STRAP_STEP_X, 0.0, fz * Gear.WAVE_STRAP_STEP)
			for sgn: float in [1.0, -1.0]:
				var span := _front_span(sgn)
				for e: float in [-0.092, 0.092]:
					var p := Gear._mx(c, sgn) + span * e
					_insert(st, p)
	for bz in range(-Gear.WAVE_STRAP_RANGE, Gear.WAVE_STRAP_RANGE + 1):
		var c := Gear.WAVE_STRAP_BACK + Vector3(0.0, 0.0, bz * Gear.WAVE_STRAP_STEP)
		for e: float in [-0.092, 0.092]:
			_insert(st, c + Vector3(0.0, 0.0, e))

	# trois straps : deux devant en V, un derrière dans l'axe (vis avant/arrière, pied en travers)
	for sgn: float in [1.0, -1.0]:
		Gear._strap(st, Gear._mx(Gear.strap_front(), sgn), _front_span(sgn), color("strap"))
	Gear._strap(st, Gear.strap_back(), Vector3(0.0, 0.0, 1.0), color("strap"))


## Axe des straps avant (bout extérieur vers le nez).
static func _front_span(sgn: float) -> Vector3:
	return Vector3(0.6 * sgn, 0.0, -0.8).normalized()


## Insert de strap vu à travers le pad : rondelle noire et vis inox, posés sur le pad.
static func _insert(st: SurfaceTool, p: Vector3) -> void:
	var y := Gear.deck_y(p.x, p.z) + Gear.PAD_H + 0.0006
	var xf := Transform3D(Basis(), Vector3(p.x, y, p.z))
	Gear.loft(st, [Vector4(0.0, 0.0065, 0.0065, 0.0), Vector4(0.0008, 0.0065, 0.0065, 0.0)], 12, xf,
			func(_y: float, _a: float) -> Color: return Color(0.02, 0.02, 0.022), Callable(), true)
	Gear.loft(st, [Vector4(0.0008, 0.0028, 0.0028, 0.0), Vector4(0.0013, 0.0024, 0.0024, 0.0)], 8, xf,
			func(_y: float, _a: float) -> Color: return Color(0.2, 0.21, 0.22), Callable(), true)


## Bouchon rond affleurant le pont : collerette col_a, centre col_b.
static func _plug(st: SurfaceTool, p: Vector3, r: float, col_a: Color, col_b: Color) -> void:
	var xf := Transform3D(Basis(), Vector3(p.x, Gear.deck_y(p.x, p.z) - 0.0005, p.z))
	Gear.loft(st, [Vector4(0.0, r, r, 0.0), Vector4(0.0016, r, r, 0.0), Vector4(0.0022, r * 0.8, r * 0.8, 0.0)], 18, xf,
			func(_y: float, _a: float) -> Color: return col_a, Callable(), false)
	Gear.loft(st, [Vector4(0.0022, r * 0.8, r * 0.8, 0.0), Vector4(0.0024, r * 0.45, r * 0.45, 0.0)], 14, xf,
			func(_y: float, _a: float) -> Color: return col_b, Callable(), true)


# ---------------------------------------------------------------------------
# Matériaux : masques peints hors jeu (Python, assets/textures/boards/trident_*_a/_b.png),
# couleurs posées par shaders/wave_paint.gdshader ; cotes du volume incrustées au chargement.
# ---------------------------------------------------------------------------

static var _tex := {}

static func _load_image(path: String) -> Image:
	var img: Image = null
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			img = tex.get_image()
	if img == null and FileAccess.file_exists(path):
		img = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img != null and img.is_compressed():
		img = img.duplicate()
		img.decompress()
	if img != null and img.is_empty():
		img = null
	if img != null:
		img = img.duplicate()
		img.clear_mipmaps()
		if img.get_format() != Image.FORMAT_RGB8:
			img.convert(Image.FORMAT_RGB8)
	return img


## Masque en texture (mipmaps), avec les cotes incrustées pour le masque A du pont.
static func _mask(name: String, vol: int) -> Texture2D:
	var key := "%s|%d" % [name, vol if name == "deck_a" else 0]
	if _tex.has(key):
		return _tex[key]
	var img := _load_image(TEX_DIR + "trident_%s.png" % name)
	var t: Texture2D = null
	if img != null:
		if name == "deck_a":
			_stamp_spec(img, vol)
		img.generate_mipmaps()
		t = ImageTexture.create_from_image(img)
	_tex[key] = t
	return t


static func _board_mat(bottom: bool) -> Material:
	var vol := roundi(_vol_now())
	var cols := [color("bottom"), color("bottom_acc"), color("accent"), color("bottom_name")] if bottom \
			else [color("deck"), color("accent"), color("ink"), color("name")]
	var key := "%s|%d|%s" % ["bottom" if bottom else "deck", vol, str(cols)]
	if _mats.has(key):
		return _mats[key]
	var ma := _mask("bottom_a" if bottom else "deck_a", vol)
	var m: Material
	if ma == null or not ResourceLoader.exists(SH_PAINT):
		var sm := StandardMaterial3D.new()
		sm.albedo_color = cols[0]
		sm.roughness = 0.3
		m = sm
	else:
		var shm := ShaderMaterial.new()
		shm.shader = load(SH_PAINT)
		shm.set_shader_parameter("mask_a", ma)
		shm.set_shader_parameter("mask_b", _mask("bottom_b" if bottom else "deck_b", vol))
		shm.set_shader_parameter("detail_normal", Gear.micro_normal("peel", 0.4))
		shm.set_shader_parameter("c_base", cols[0])
		shm.set_shader_parameter("c_acc1", cols[1])
		shm.set_shader_parameter("c_acc2", cols[2])
		shm.set_shader_parameter("c_name", cols[3])
		shm.set_shader_parameter("roughness", 0.32 if bottom else 0.26)
		m = shm
	_mats[key] = m
	return m


## Volume affiché : déduit de la largeur active (Gear._dims, volumes 60-100 L).
static func _vol_now() -> float:
	var best := 80.0
	var bd := INF
	for v: float in Gear.BOARD_VOLUMES["wave"]:
		var d := absf(float(Gear._dims("wave", v).hw) - Gear._hw)
		if d < bd:
			bd = d
			best = v
	return best


## Cotes (« 80L 225X56 ») au lettrage (canal B du masque A) entre les deux pads.
## Le cadre du texte est en coordonnées UV (u = 0,5 + 0,5 x / demi-largeur, v = t).
static func _stamp_spec(img: Image, vol: int) -> void:
	var dec := Gear._decal("%dL" % vol)
	if dec == null:
		return
	var W := img.get_width()
	var H := img.get_height()
	# boîte : u 0,2..0,8 ; t 0,789..0,797 (lu de bâbord vers tribord, haut des lettres vers le nez)
	var x0 := int(0.2 * W)
	var x1 := int(0.8 * W)
	var y0 := int(0.789 * H)
	var y1 := int(0.797 * H)
	for y in range(y0, y1):
		var b := 1.0 - float(y - y0) / float(y1 - y0)
		for x in range(x0, x1):
			var a := float(x - x0) / float(x1 - x0)
			var px := clampi(int(a * dec.get_width()), 0, dec.get_width() - 1)
			var py := clampi(int((1.0 - b) * dec.get_height()), 0, dec.get_height() - 1)
			var k := dec.get_pixel(px, py).r
			if k > 0.02:
				var c := img.get_pixel(x, y)
				c.b = maxf(c.b, k * 0.9)
				c.g = minf(c.g, 1.0 - k)
				img.set_pixel(x, y, c)
