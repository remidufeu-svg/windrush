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
## remi 21 déc. : casque et gilet IMPACT refaits en code (plus les maillages Meshy du GLB).
const ImpactHelmet := preload("res://scripts/player/impact_helmet.gd")
const ImpactVest := preload("res://scripts/player/impact_vest.gd")
const RiderCollar := preload("res://scripts/player/rider_collar.gd")
## remi 21 déc. : casquette collector WINDCHASERS lovers et lunettes PAOLO, en code.
const RiderAcc := preload("res://scripts/player/rider_acc.gd")
## remi 1er janv. 2027 : visage vivant (yeux, paupières, expressions) et carrures différentes.
const RiderFace := preload("res://scripts/player/rider_face.gd")
const RiderBuild := preload("res://scripts/player/rider_build.gd")
## Mode réglage (F4, onglet ÉQUIPEMENT) : casque et gilet affichés même s'ils sont désactivés.
static var tune_show := false
## Pièce en cours de réglage : lunettes et casquette sont montrées à la place du casque.
static var tune_item := "helmet"
## remi 15 déc. : gilets d'impact retirés (le modèle Meshy était raté). 21 déc. : gilet refait en
## code (impact_vest.gd), ils reviennent. false = retirés partout (joueur, IA et CUSTOM).
const VEST_ON := true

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
	"build": "normal", "build_k": 1.0, "f_jaw": 0.0, "f_nose": 0.0, "f_cheek": 0.0,
	"head": "50", "skin": "", "hair": "", "beard": "",
	"brand": "neokai", "top": "", "bottom": "",
	"top_pat": 0, "top_pat_col": "#f1f1ee", "leg_pat": 0, "leg_pat_col": "#1c6fd8",
	"helmet": false, "helmet_col": "#f1f1ee",
	"helmet_finish": "gloss", "helmet_pat": 0, "helmet_col2": "#101114",
	"helmet_ears": true, "helmet_strap": "#4a4b4f", "helmet_logo": true,
	"vest": false, "vest_col": "#101114",
	"vest_pat": 0, "vest_col2": "#101114", "vest_straps": true, "vest_logo": true,
	"cap": false, "cap_col": "#16405a", "cap_mesh": "#efe9dc",
	"glasses": false, "glasses_frame": "crystal", "glasses_lens": "green",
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
	_ai_person(o, seed_v)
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
	# casque procédural : finition et motif variés, touche de couleur en seconde teinte
	o.helmet_finish = ["gloss", "gloss", "satin", "matte", "matte", "carbon"][r.randi() % 6]
	o.helmet_pat = [0, 0, 0, 1, 2, 3][r.randi() % 6]
	o.helmet_col2 = acc
	o.helmet_ears = r.randf() < 0.7
	o.vest_pat = [0, 0, 1, 2, 3][r.randi() % 5]
	o.vest_col2 = acc if r.randf() < 0.4 else "#101114"
	o.vest_col = acc if r.randf() < 0.15 else ["#101114", "#101114", "#2b2f35", "#3c4047"][r.randi() % 4]
	# casquette (si pas de casque) et lunettes PAOLO
	o.cap = r.randf() < 0.3
	o.cap_col = ["#16405a", "#101114", "#1d2c5e", "#3f4a2c", "#5b6066"][r.randi() % 5]
	o.cap_mesh = ["#efe9dc", "#101114", "#d8d9d6"][r.randi() % 3]
	o.glasses = r.randf() < 0.4
	o.glasses_frame = ["black", "black", "crystal", "tortoise", "white"][r.randi() % 5]
	o.glasses_lens = ["smoke", "smoke", "green", "blue", "gold", "silver"][r.randi() % 6]
	return o


## Une personne crédible : carnations variées, cheveux et barbe accordés à l'âge et à la peau (le tirage
## au hasard donnait des cheveux orange une fois sur neuf), carrure et traits propres à chacun.
static func _ai_person(o: Dictionary, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v + 104729   # tirage à part : les tenues ne changent pas
	o.skin = ["", "#e8b896", "#e8b896", "#d4a07a", "#d4a07a", "#bf875f", "#a87250", "#956244", "#84573a"][r.randi() % 9]
	var dark := SKINS.find(str(o.skin)) >= 4
	var pool := ["#141110", "#141110", "#3b2417"]
	if not dark:
		pool = ["#141110", "#3b2417", "#3b2417", "#6b4428", "#6b4428", "#a8743f", "#d9b878", "#7a3a1e"]
	o.hair = pool[r.randi() % pool.size()]
	o.beard = o.hair
	if str(o.head) == "50":
		o.hair = ["#3b2417", "#8d8a86", "#8d8a86", "#e6e2dc"][r.randi() % 4]
		o.beard = ["#8d8a86", "#e6e2dc"][r.randi() % 2] if o.hair != "#e6e2dc" else "#e6e2dc"
	elif str(o.head) == "40" and r.randf() < 0.35:
		o.hair = "#8d8a86"
		o.beard = "#8d8a86"
	var x := r.randf()
	o.build = "sec" if x < 0.32 else ("costaud" if x < 0.62 else ("solide" if x < 0.82 else "normal"))
	if str(o.head) == "21" and o.build == "solide":
		o.build = "sec"
	o.build_k = r.randf_range(0.6, 1.2)
	o.f_jaw = r.randf_range(-1.0, 1.0)
	o.f_nose = r.randf_range(-0.8, 1.0)
	o.f_cheek = r.randf_range(-0.7, 1.0) if o.build != "solide" else r.randf_range(0.5, 1.0)
	# casque rare en windsurf (remi 1er janv. 2027) : environ 1 sur 13 au lieu de 1 sur 4 ; en course de
	# foil tout le monde en porte un (meshy_rider.set_race_helmet)
	o.helmet = bool(o.helmet) and r.randf() < 0.3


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
	var head_mi: MeshInstance3D = null
	var body_mi: MeshInstance3D = null
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := str(mi.name)
		if nm.begins_with("Head_"):
			mi.visible = nm == "Head_" + str(lk.head) or (not head_ok and nm == "Head_50")
			if mi.visible:
				head_mi = mi
				_norm_head(mi)
		elif nm.begins_with("Helmet"):
			# anciens casques Meshy du GLB : remplacés par le casque procédural (plus bas)
			mi.visible = false
		elif nm == "Vest":
			mi.visible = false   # ancien gilet Meshy : remplacé par le gilet procédural
		elif nm == "Body":
			body_mi = mi
		elif nm == ImpactVest.NODE or nm == ImpactHelmet.NODE or nm == RiderCollar.NODE:
			continue   # matériaux propres, réglés par leur script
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
			if nm == "Body":
				RiderCollar.set_cut(m, 1)
			elif nm.begins_with("Head_"):
				RiderCollar.set_cut(m, 2, nm.trim_prefix("Head_"), head_xform(mi))
	# casque IMPACT procédural, ajusté à la tête affichée et accroché à l'os de la tête
	var sks := sc.find_children("*", "Skeleton3D", true, false)
	var bi := 0
	for i in BRANDS.size():
		if BRANDS[i].id == str(lk.brand):
			bi = i
	# mains procédurales (21 déc.) : avant le gilet (il lit la surface du corps)
	RiderHands.ensure(body_mi)
	RiderHands.sync(body_mi)
	# col de combi moulé entre les épaules et le cou de la tête affichée (remi 1er janv. 2027)
	RiderCollar.ensure(body_mi, str(head_mi.name) if head_mi != null else "Head_50", Color.html(str(lk.top) if str(lk.top) != "" else COLLAR_DEFAULT))
	ImpactVest.ensure(body_mi, lk, VEST_ON and (bool(lk.vest) or tune_show), _t("brand_%s.png" % BRANDS[bi].id))
	if not sks.is_empty():
		RiderBuild.apply(body_mi, sks[0] as Skeleton3D, lk)
		RiderFace.ensure(sc, head_mi, lk)
		if ImpactHelmet._shared.is_empty() and head_mi != null and head_mi.get_parent() != null:
			var hs := []
			for n in head_mi.get_parent().get_children():
				var hm := n as MeshInstance3D
				if hm != null and hm.mesh != null and str(hm.name).begins_with("Head_"):
					var xf := head_xform(hm)
					var vs: PackedVector3Array = hm.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
					var v2 := PackedVector3Array()
					v2.resize(vs.size())
					for i in vs.size():
						v2[i] = xf * vs[i]
					hs.append({"key": str(hm.name), "verts": v2})
			ImpactHelmet.set_heads(hs)
			RiderAcc.set_heads(hs)
		var helmet_on := bool(lk.helmet)
		if tune_show:
			helmet_on = false if tune_item == "cap" else (helmet_on if tune_item == "glasses" else true)
		ImpactHelmet.ensure(sks[0] as Skeleton3D, head_mi, head_xform(head_mi), lk,
				helmet_on, _t("brand_%s.png" % BRANDS[bi].id))
		# casquette et lunettes : la casquette ne se porte pas sous le casque
		RiderAcc.ensure(sks[0] as Skeleton3D, head_mi, head_xform(head_mi), lk,
				(bool(lk.get("cap", false)) or (tune_show and tune_item == "cap")) and not helmet_on,
				bool(lk.get("glasses", false)) or (tune_show and tune_item == "glasses"))


## Têtes de tailles différentes (remi 21 déc.) : les 4 têtes sont alignées en hauteur (menton,
## nez, sommet) mais pas en largeur ni en profondeur de crâne (16 à 18 cm de large, 19 à 21,5 cm
## de long). On ramène chaque tête aux mêmes cotes de crâne, mesurées dans la bande du front, par
## une mise à l'échelle X / Z autour de l'axe du cou (bind poses du Skin, comme apply_gear_tune).
const COLLAR_Y := 1.488       # haut du col : restes de peau repeints couleur combi (rider_skin)
const COLLAR_DEFAULT := "#08153a"   # haut de combi d'origine (texture Meshy)
const HEAD_W := 0.172
const HEAD_D := 0.212
const HEAD_ZBAND := 0.125
const HEAD_PIVOT_Z := -0.049
static var _head_xf := {}

static func head_xform(mi: MeshInstance3D) -> Transform3D:
	if mi == null or mi.mesh == null:
		return Transform3D.IDENTITY
	var key := str(mi.name)
	if _head_xf.has(key):
		return _head_xf[key]
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var top := -1e9
	for p in verts:
		top = maxf(top, p.y)
	var lo := Vector3(1e9, 0.0, 1e9)
	var hi := Vector3(-1e9, 0.0, -1e9)
	for p in verts:
		if p.y > top - 0.10 and p.y < top - 0.06:
			lo.x = minf(lo.x, p.x)
			hi.x = maxf(hi.x, p.x)
		# profondeur sur toute la zone couverte par le casque (les crânes n'ont pas la même
		# inclinaison : mesurée sur la seule bande du front, la tête 50 débordait de 3 cm derrière)
		if p.y > top - HEAD_ZBAND and p.y < top - 0.02:
			lo.z = minf(lo.z, p.z)
			hi.z = maxf(hi.z, p.z)
	var xf := Transform3D.IDENTITY
	if hi.x > lo.x and hi.z > lo.z:
		var sc := Vector3(clampf(HEAD_W / (hi.x - lo.x), 0.92, 1.10), 1.0, clampf(HEAD_D / (hi.z - lo.z), 0.92, 1.10))
		var piv := Vector3((lo.x + hi.x) * 0.5, 0.0, HEAD_PIVOT_Z)
		xf = Transform3D(Basis.IDENTITY, piv) * Transform3D(Basis.from_scale(sc), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -piv)
	_head_xf[key] = xf
	return xf


static func _norm_head(mi: MeshInstance3D) -> void:
	if mi.skin == null or mi.has_meta("bind0h"):
		return
	var xf := head_xform(mi)
	mi.skin = mi.skin.duplicate()
	mi.set_meta("bind0h", true)
	for i in mi.skin.get_bind_count():
		mi.skin.set_bind_pose(i, mi.skin.get_bind_pose(i) * xf)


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
		m.set_shader_parameter("collar_y", COLLAR_Y)
		var cc := Color.html(g if g != "" else COLLAR_DEFAULT)
		cc.a = 1.0
		m.set_shader_parameter("collar_col", cc)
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
		if nm == RiderAcc.CAP_NODE or nm == RiderAcc.GLASSES_NODE:
			RiderAcc.apply_tune(mi)
			continue
		var item := "helmet" if (nm.begins_with("Helmet") or nm == ImpactHelmet.NODE) else ("vest" if nm == "Vest" else "")
		# gilet procédural : épouse le corps par construction, pas de réglage F4 (celui du gilet
		# Meshy, échelle 0,72 en largeur, l'écraserait)
		if item == "":
			continue
		if nm == ImpactHelmet.NODE:
			# casque procédural : rigide, accroché à l'os de la tête -> transformation du nœud
			if not mi.has_meta("xf0"):
				mi.set_meta("xf0", mi.transform)
			mi.transform = (mi.get_meta("xf0") as Transform3D) * Tuning.gear_xform(item, mi.mesh.get_aabb().get_center())
			continue
		if mi.skin == null:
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
