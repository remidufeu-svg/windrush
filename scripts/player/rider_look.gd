extends RefCounted
## Apparence du planchiste (remi 14 déc., CUSTOM > onglet RIDER) : tête (4 âges), couleurs de
## peau / cheveux / barbe, combinaison (marque + couleur du haut et du bas), casque et gilet
## d'impact avec leur couleur. Tout est dans un seul GLB (windsurfer_custom.glb) : corps sans
## tête + 4 têtes + casque + gilet, tous skinnés sur le même squelette ; on montre / cache et on
## règle les uniformes du shader rider_skin (masques R peau, G haut/cheveux, B bas/barbe).
## Sauvegarde : section "rider" de Custom (user://custom.cfg). Pas de class_name (voir
## windsurf-fins) : const RiderLook = preload("res://scripts/player/rider_look.gd").

const SCENE := "res://assets/characters/windsurfer_custom.glb"
const DIR := "res://assets/characters/custom/"
const SECTION := "rider"
const Tuning := preload("res://scripts/core/tuning.gd")  # casque / gilet replacés en jeu (F4)
## Mode réglage (F4, onglet ÉQUIPEMENT) : casque et gilet affichés même s'ils sont désactivés.
static var tune_show := false
## remi 15 déc. : gilets d'impact retirés pour l'instant (joueur, IA et CUSTOM). true = ils reviennent.
const VEST_ON := false

## Têtes : id = nom du maillage "Head_<id>" dans le GLB.
const HEADS := [
	{"id": "50", "label": "50 ANS"},
	{"id": "21", "label": "21 ANS"},
	{"id": "30", "label": "30 ANS"},
	{"id": "40", "label": "40 ANS"},
]
## Marques de combinaison inventées (logo poitrine + cuisse gauche).
const BRANDS := [
	{"id": "neokai", "label": "NEOKAI"},
	{"id": "saltline", "label": "SALTLINE"},
	{"id": "driftcore", "label": "DRIFTCORE"},
	{"id": "orkan", "label": "ORKAN"},
]
## Motifs de combi (index 0 = uni ; 1-3 = canaux R/G/B de pattern_top.png / pattern_leg.png).
const TOP_PATTERNS := ["UNI", "BANDE", "ÉPAULES", "FLANCS"]
const LEG_PATTERNS := ["UNI", "BANDE", "MOLLETS", "RAYURES"]
## Teintes : "" = couleur d'origine de la texture.
const SKINS := ["", "#e8b896", "#d4a07a", "#bf875f", "#a87250", "#956244", "#84573a"]
const HAIRS := ["", "#141110", "#3b2417", "#6b4428", "#a8743f", "#d9b878", "#a2471f", "#8d8a86", "#e6e2dc"]
const SUITS := ["", "#101114", "#f1f1ee", "#3c4047", "#0f2a63", "#1c6fd8", "#27a6c9", "#0f6e5c",
		"#79b83a", "#f2c21b", "#f07a1a", "#d42a2a", "#c2266f", "#6a3cc0"]
const GEAR := ["#f1f1ee", "#101114", "#3c4047", "#1c6fd8", "#27a6c9", "#79b83a", "#f2c21b",
		"#f07a1a", "#d42a2a", "#c2266f", "#6a3cc0"]

const DEFAULTS := {
	"head": "50", "skin": "", "hair": "", "beard": "",
	"brand": "neokai", "top": "", "bottom": "",
	"top_pat": 0, "top_pat_col": "#f1f1ee", "leg_pat": 0, "leg_pat_col": "#1c6fd8",
	"helmet": false, "helmet_col": "#f1f1ee",
	"vest": false, "vest_col": "#101114",
}

## Logo de marque en position de repos (m, perso de face, +X = sa gauche) : centre et taille.
const LOGO_CHEST := Rect2(0.085, 1.37, 0.115, 0.032)
const LOGO_THIGH := Rect2(0.135, 0.80, 0.10, 0.026)

static var _refs := {}
static var _parts := {}


## Pièces présentes dans le GLB (têtes générées, casque, gilet) : l'onglet RIDER n'affiche que
## celles-là. Le GLB est déjà en cache (joueur, accueil).
static func has_part(name: String) -> bool:
	if _parts.is_empty():
		_parts["_"] = true
		if ResourceLoader.exists(SCENE):
			var st := (load(SCENE) as PackedScene).get_state()
			for i in st.get_node_count():
				_parts[str(st.get_node_name(i))] = true
	if name == "Vest" and not VEST_ON:
		return false
	return _parts.has(name)
static var _tex := {}


## Apparence du joueur (Custom), complétée par les valeurs par défaut.
static func player_look() -> Dictionary:
	var out := DEFAULTS.duplicate()
	if ResourceLoader.exists("res://scripts/core/custom.gd"):
		var c = load("res://scripts/core/custom.gd")
		var s: Dictionary = c.section(SECTION)
		for k in s:
			out[k] = s[k]
	return out


## Apparence tirée au hasard (planchistes IA), stable pour une même graine.
static func random_look(seed_v: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var o := DEFAULTS.duplicate()
	o.head = HEADS[r.randi() % HEADS.size()].id
	o.skin = SKINS[r.randi() % SKINS.size()]
	o.hair = HAIRS[r.randi() % HAIRS.size()]
	o.beard = o.hair if r.randf() < 0.7 else HAIRS[r.randi() % HAIRS.size()]
	o.brand = BRANDS[r.randi() % BRANDS.size()].id
	o.top = SUITS[r.randi() % SUITS.size()]
	o.bottom = SUITS[r.randi() % SUITS.size()] if r.randf() < 0.6 else o.top
	o.top_pat = r.randi() % TOP_PATTERNS.size() if r.randf() < 0.6 else 0
	o.top_pat_col = SUITS[1 + r.randi() % (SUITS.size() - 1)]
	o.leg_pat = r.randi() % LEG_PATTERNS.size() if r.randf() < 0.5 else 0
	o.leg_pat_col = SUITS[1 + r.randi() % (SUITS.size() - 1)]
	o.helmet = r.randf() < 0.25
	o.helmet_col = GEAR[r.randi() % GEAR.size()]
	o.vest = r.randf() < 0.3
	o.vest_col = GEAR[r.randi() % GEAR.size()]
	return o


## Tenues des planchistes IA (remi 15 déc. : moins flashy). Noir et gris presque partout, une
## seule couleur par planchiste, en petite touche (motif de la combi, parfois casque ou gilet).
const AI_DARKS := ["#101114", "#101114", "#101114", "#1b1e22", "#1b1e22", "#2b2f35", "#3c4047", "#10192c"]
const AI_ACCENTS := ["#a82a2c", "#1f58a8", "#c8601f", "#1f7f8a", "#cfa52a", "#4c8238", "#d8d9d6", "#d8d9d6"]
const AI_TOUCH := 0.45        # part des IA qui ont une touche de couleur sur la combi

static func ai_look(seed_v: int) -> Dictionary:
	var o := random_look(seed_v)   # tête, peau, cheveux et marque : même tirage qu'avant
	var r := RandomNumberGenerator.new()
	r.seed = seed_v + 7919
	var acc: String = AI_ACCENTS[r.randi() % AI_ACCENTS.size()]
	o.top = AI_DARKS[r.randi() % AI_DARKS.size()]
	o.bottom = AI_DARKS[r.randi() % AI_DARKS.size()] if r.randf() < 0.5 else o.top
	o.top_pat = 0
	o.leg_pat = 0
	if r.randf() < AI_TOUCH:
		o.top_pat = 1 + r.randi() % (TOP_PATTERNS.size() - 1)
		if r.randf() < 0.35:
			o.leg_pat = 1 + r.randi() % 2   # bande ou mollets, pas les rayures
	elif r.randf() < 0.35:
		# ton sur ton : motif gris
		o.top_pat = 1 + r.randi() % (TOP_PATTERNS.size() - 1)
		acc = "#5a6068"
	o.top_pat_col = acc
	o.leg_pat_col = acc
	o.helmet_col = acc if r.randf() < 0.2 else ["#101114", "#3c4047", "#e4e4e0"][r.randi() % 3]
	o.vest_col = acc if r.randf() < 0.15 else ["#101114", "#101114", "#2b2f35", "#3c4047"][r.randi() % 4]
	return o


static func _ref(part: String) -> Dictionary:
	if _refs.is_empty():
		var f := FileAccess.open(DIR + "refs.json", FileAccess.READ)
		if f:
			_refs = JSON.parse_string(f.get_as_text())
	return _refs.get(part, {})


static func _t(file: String) -> Texture2D:
	if not _tex.has(file):
		_tex[file] = load(DIR + file) if ResourceLoader.exists(DIR + file) else null
	return _tex[file]


static func _lin(html: String) -> Color:
	return Color.html(html).srgb_to_linear()


## Applique l'apparence au GLB instancié (sc). skin_shader : shader rider_skin déjà chargé.
static func apply(sc: Node, look: Dictionary, skin_shader: Shader) -> void:
	var lk := DEFAULTS.duplicate()
	lk.merge(look, true)
	var head_ok := false
	for n in sc.find_children("Head_*", "MeshInstance3D", true, false):
		if n.name == "Head_" + str(lk.head):
			head_ok = true
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := str(mi.name)
		if nm.begins_with("Head_"):
			mi.visible = nm == "Head_" + str(lk.head) or (not head_ok and nm == "Head_50")
		elif nm.begins_with("Helmet"):
			# casque ajusté à la tête choisie (Helmet_21...) ; "Helmet" = tête d'origine
			var own := "Helmet_" + str(lk.head)
			var want := own if has_part(own) else "Helmet"
			mi.visible = (bool(lk.helmet) or tune_show) and nm == want
		elif nm == "Vest":
			mi.visible = VEST_ON and (bool(lk.vest) or tune_show)
		if not mi.visible:
			continue
		var ref := _ref(nm)
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i) as ShaderMaterial
			if m == null:
				m = _make_mat(mi.mesh.surface_get_material(i), skin_shader)
				if m == null:
					continue
				mi.set_surface_override_material(i, m)
			_set_colors(m, nm, ref, lk)


static func _make_mat(src: Material, sh: Shader) -> ShaderMaterial:
	var sm := src as StandardMaterial3D
	if sm == null or sm.albedo_texture == null or sh == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", sm.albedo_texture)
	if sm.roughness_texture:
		m.set_shader_parameter("orm_tex", sm.roughness_texture)
	if sm.normal_texture:
		m.set_shader_parameter("normal_tex", sm.normal_texture)
	return m


static func _set_colors(m: ShaderMaterial, part: String, ref: Dictionary, lk: Dictionary) -> void:
	if ref.is_empty():
		return
	m.set_shader_parameter("mask_tex", _t(str(ref.get("mask", ""))))
	var g := ""
	var b := ""
	var skin := ""
	match part:
		"Body":
			g = str(lk.top)
			b = str(lk.bottom)
			skin = str(lk.skin)
		"Helmet", "Helmet_21", "Helmet_30", "Helmet_40":
			g = str(lk.helmet_col)
		"Vest":
			g = str(lk.vest_col)
		_:   # têtes
			g = str(lk.hair)
			b = str(lk.beard)
			skin = str(lk.skin)
	var sk: Array = ref.get("skin", [])
	if skin != "" and sk.size() == 3:
		var c := _lin(skin)
		m.set_shader_parameter("skin_mul", Vector3(c.r / maxf(sk[0], 0.01), c.g / maxf(sk[1], 0.01), c.b / maxf(sk[2], 0.01)))
		m.set_shader_parameter("skin_lum", maxf(0.2126 * sk[0] + 0.7152 * sk[1] + 0.0722 * sk[2], 0.01))
	else:
		m.set_shader_parameter("skin_mul", Vector3.ONE)
		m.set_shader_parameter("skin_lum", 0.0)
	if part.begins_with("Head_") and ref.has("eye"):
		var ec := Color.html(eye_color(lk))
		ec.a = 1.0
		m.set_shader_parameter("eye_col", ec)
		m.set_shader_parameter("eye_lum", maxf(float(ref.eye), 0.004))
	else:
		m.set_shader_parameter("eye_col", Color(0, 0, 0, 0))
	_set_ch(m, "g", g, float(ref.get("g", 0.1)))
	_set_ch(m, "b", b, float(ref.get("b", 0.1)))
	if part == "Body":
		var bi := 0
		for i in BRANDS.size():
			if BRANDS[i].id == str(lk.brand):
				bi = i
		_set_pat(m, "top", int(lk.top_pat), str(lk.top_pat_col), float(ref.get("g", 0.1)))
		_set_pat(m, "leg", int(lk.leg_pat), str(lk.leg_pat_col), float(ref.get("b", 0.1)))
		m.set_shader_parameter("logo_tex", _t("brand_%s.png" % BRANDS[bi].id))
		m.set_shader_parameter("logo_rect", _uv2_rect(LOGO_CHEST))
		m.set_shader_parameter("logo2_rect", _uv2_rect(LOGO_THIGH))
		m.set_shader_parameter("logo_col", Color(0.95, 0.95, 0.93, 1.0))
		# cuisse : logo noir sur un bas clair, blanc sur un bas foncé (bas d'origine gris clair)
		var bl := 0.44 if b == "" else Color.html(b).get_luminance()
		m.set_shader_parameter("logo2_col", Color(0.06, 0.06, 0.07, 0.9) if bl > 0.5 or b == "" else Color(0.95, 0.95, 0.93, 0.95))


## Couleur des yeux déduite du look (remi) : peau foncée -> marron ; blond -> bleu ;
## châtain / brun clair / roux -> vert ; sinon marron.
const EYE_BROWN := "#4a2e1a"
const EYE_GREEN := "#4f6236"
const EYE_BLUE := "#4a73a3"
static func eye_color(lk: Dictionary) -> String:
	var skin := str(lk.get("skin", ""))
	if skin != "" and SKINS.find(skin) >= SKINS.size() - 2:
		return EYE_BROWN
	match str(lk.get("hair", "")):
		"#d9b878":
			return EYE_BLUE
		"#6b4428", "#a8743f", "#a2471f":
			return EYE_GREEN
	return EYE_BROWN


static func _set_pat(m: ShaderMaterial, which: String, idx: int, html: String, lum_ref: float) -> void:
	m.set_shader_parameter("pat_%s_tex" % which, _t("pattern_%s.png" % which))
	var sel := Vector3.ZERO
	if idx >= 1 and idx <= 3:
		sel[idx - 1] = 1.0
	m.set_shader_parameter("pat_%s_sel" % which, sel)
	var c := Color.html(html if html != "" else "#f1f1ee")
	c.a = 1.0
	m.set_shader_parameter("pat_%s_col" % which, c)
	m.set_shader_parameter("pat_%s_lum" % which, maxf(lum_ref, 0.002))


static func _set_ch(m: ShaderMaterial, ch: String, html: String, lum_ref: float) -> void:
	if html == "":
		m.set_shader_parameter("col_" + ch, Color(0, 0, 0, 0))
		return
	var c := Color.html(html)
	c.a = 1.0
	m.set_shader_parameter("col_" + ch, c)
	m.set_shader_parameter("lum_" + ch, maxf(lum_ref, 0.002))


## Rectangle en mètres (centre x, y ; taille) -> rectangle en UV2 (u = 0,5 + x, v = 1 - y/2).
static func _uv2_rect(r: Rect2) -> Vector4:
	return Vector4(0.5 + r.position.x - r.size.x * 0.5, 1.0 - (r.position.y + r.size.y * 0.5) * 0.5, r.size.x, r.size.y * 0.5)


## Casque et gilet replacés en mode réglage (F4 > PERSONNAGE > ÉQUIPEMENT) : la transformation
## est appliquée dans le repère de repos via les bind poses du Skin (copié par pièce), donc la pièce
## suit toujours ses os. À rappeler après un changement (tune_refresh).
static func apply_gear_tune(sc: Node) -> void:
	if sc == null:
		return
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := str(mi.name)
		var item := "helmet" if nm.begins_with("Helmet") else ("vest" if nm == "Vest" else "")
		if item == "" or mi.skin == null:
			continue
		if not mi.has_meta("bind0"):
			mi.skin = mi.skin.duplicate()
			var b0 := []
			for i in mi.skin.get_bind_count():
				b0.append(mi.skin.get_bind_pose(i))
			mi.set_meta("bind0", b0)
		var t := Tuning.gear_xform(item, mi.mesh.get_aabb().get_center())
		var b0: Array = mi.get_meta("bind0")
		for i in b0.size():
			mi.skin.set_bind_pose(i, (b0[i] as Transform3D) * t)
