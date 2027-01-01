extends RefCounted
## Décor de voile 100 % procédural (remi 14 déc. : plus de voile texturée, couleurs au choix
## dans CUSTOM). Un « design » est un Dictionary (voir DEFAULT) : motif, couleurs, monofilm,
## marquages, numéro de voile, couleur du fourreau, du wishbone et du mât.
## Le dessin est fait par shaders/sail_design.gdshaderinc ; ici : palette, motifs, lecture /
## écriture dans Custom (une section par voile, "sail_slalom", "sail_foil"...), tirage pour les IA et masque des textes.
## Pas de class_name : const SailDesign = preload("res://scripts/player/sail_design.gd").

const G := preload("res://scripts/player/gear.gd")
const Custom := preload("res://scripts/core/custom.gd")

## 25 couleurs de voilerie (tons réels des voiles : pas de fluo pur, pas de pastel).
const PALETTE := [
	["Blanc", "f2f4f5"], ["Gris perle", "b9c0c5"], ["Anthracite", "3a3f45"], ["Noir", "141619"],
	["Rouge", "c8202a"], ["Corail", "f2665a"], ["Orange", "f26a1b"], ["Mandarine", "ff9a1e"],
	["Jaune", "f5c518"], ["Citron", "dfe03a"], ["Lime", "8ccb2c"], ["Vert", "2e9e4f"],
	["Émeraude", "0f7a5c"], ["Turquoise", "1fb5b0"], ["Bleu pétrole", "0e5e66"], ["Cyan", "23a9e1"],
	["Bleu ciel", "5ab3f0"], ["Bleu", "1f5fd1"], ["Bleu roi", "2a3fae"], ["Marine", "13204a"],
	["Violet", "5b2fa0"], ["Magenta", "c42a87"], ["Rose", "f06fa8"], ["Bordeaux", "6e1a2e"],
	["Sable", "b89b6a"],
]

## Motifs de panneaux (index = d_pattern du shader).
const PATTERNS := ["Classique", "Diagonale", "Bandes", "Vague", "Anneaux", "Dégradé", "Blocs", "Uni", "Chevron", "Têtière"]
const FILMS := ["Aucun", "Fenêtre", "Panneau", "Grand"]
const FILM_TINTS := ["Clair", "Fumé", "Teinté"]
const INKS := ["Auto", "Blanc", "Noir", "Accent"]
const FINISHES := ["Mat", "Satiné", "Brillant"]
## Modèles de wishbone : aluminium, carbone, carbone PRO (bordure réglable en navigation).
const BOOM_MODELS := ["ALU", "CARBONE", "PRO"]
## Le wishbone est un objet à part de la voile (remi 25 déc.) : modèle équipé dans Settings.boom_model,
## couleurs propres à chaque modèle dans Custom, section "boom_<id>".
const BOOM_IDS := ["alu", "carbon", "pro"]     # même ordre que BOOM_MODELS
const BOOM_KEYS := ["boom", "boom_grip", "boom_print"]
const FINISH_ROUGH := [0.5, 0.32, 0.17]
## Codes pays du numéro de voile.
const COUNTRIES := ["FRA", "ESP", "ITA", "POR", "GBR", "GER", "NED", "BEL", "SUI", "DEN", "SWE", "NOR",
	"POL", "GRE", "TUR", "USA", "CAN", "BRA", "ARG", "AUS", "NZL", "JPN", "CHN", "RSA", "ARU", "MRI"]
## "carbon" = carbone d'origine pour le wishbone et le mât.
const CARBON := "carbon"

## Voile de départ : uniquement les 4 coloris libres (anthracite, blanc, gris perle), sans monofilm. Le reste se débloque par niveau (rareté, remi 21 déc.).
const DEFAULT := {
	"pattern": 0,
	"main": "3a3f45",
	"sec": "f2f4f5",
	"acc": "b9c0c5",
	"sleeve": "3a3f45",
	"boom": CARBON,
	"boom_model": 1,
	"boom_grip": "141619",    # mousse des poignées (boom_build.gd)
	"boom_print": "f2f4f5",   # marque et hachures imprimées sur la mousse
	"mast": CARBON,
	"film": 0,
	"film_tint": 0,
	"ink": 0,
	"finish": 1,
	"num_on": true,
	"country": "FRA",
	"number": 77,
}

## Modèles prêts à l'emploi (boutons de la page CUSTOM).
const PRESETS := [
	["Origine", {}],
	["Course", {"pattern": 4, "main": "5b2fa0", "sec": "c8202a", "acc": "1fb5b0", "sleeve": "13204a", "film": 2, "boom": "141619"}],
	["Soleil", {"pattern": 3, "main": "f26a1b", "sec": "f5c518", "acc": "c8202a", "sleeve": "f26a1b", "film": 1}],
	["Lagon", {"pattern": 1, "main": "1fb5b0", "sec": "f2f4f5", "acc": "13204a", "sleeve": "13204a", "film": 2}],
	["Nuit", {"pattern": 6, "main": "141619", "sec": "3a3f45", "acc": "dfe03a", "sleeve": "141619", "film": 3, "film_tint": 1, "boom": "141619", "mast": "141619"}],
	["Fluo", {"pattern": 5, "main": "c42a87", "sec": "8ccb2c", "acc": "f2f4f5", "sleeve": "c42a87", "film": 1}],
]


## Décor d'origine de chaque voile (index de PRESETS) : celui de ses photos du SURF SHOP (ShopPopup).
## SHOT WAVE : son tissu est peint, ces couleurs n'y paraissent pas, elle ne compte pas dans les coloris.
const ORIGIN := {"slalom": 0, "rafale": 2, "foil": 1, "race": 4}
## Voiles comparées, dans l'ordre où elles gardent leurs couleurs.
const COLORED := ["slalom", "rafale", "foil", "race"]


static func color_of(v: Variant) -> Color:
	if v is Color:
		return v
	var s := str(v)
	if s == CARBON or s == "":
		return Color(0.05, 0.05, 0.055)
	return Color.html(s)


static func palette_colors() -> Array[Color]:
	var out: Array[Color] = []
	for p in PALETTE:
		out.append(Color.html(p[1]))
	return out


## Chaque voile a son propre décor (remi 25 déc. : « quand je customise une voile ça change tout »).
## model = modèle de SailRig.SAIL_MODELS, "" = voile équipée.
static func section(model: String = "") -> String:
	return "sail_" + (model if model != "" else str(UITheme.sget("sail_model", "slalom")))


static var _split_done := false

## Avant, un seul décor (section "sail") servait à toutes les voiles : il est recopié une fois dans
## chaque voile possédée, pour garder les couleurs du joueur. L'ancienne section n'est pas effacée.
static func _split_old_design() -> void:
	if _split_done:
		return
	_split_done = true
	var old := Custom.section("sail")
	if old.is_empty() or bool(old.get("split", false)):
		return
	Custom.set_v("sail", "split", true)
	old.erase("split")
	# load et non preload : la boutique charge déjà ce script
	var models: Array = load("res://scripts/core/shop.gd").owned_models("sail_model")
	var worn := str(UITheme.sget("sail_model", "slalom"))
	if not models.has(worn):
		models.append(worn)
	for m in models:
		if Custom.section(section(str(m))).is_empty():
			Custom.set_many(section(str(m)), old)


## Deux voiles ne portent jamais le même coloris (remi 26 déc.) : même principale et même secondaire, quel que
## soit le motif. En uni, seule la principale se voit.
static func same_colors(a: Dictionary, b: Dictionary) -> bool:
	if color_of(a.get("main")) != color_of(b.get("main")):
		return false
	return color_of(a.get("sec")) == color_of(b.get("sec")) or (int(a.get("pattern", 0)) == 7 and int(b.get("pattern", 0)) == 7)


## Autre voile possédée qui porte déjà le coloris de d, "" = libre.
static func clash(d: Dictionary, model: String) -> String:
	if COLORED.has(model):
		for m in _owned_colored():
			if m != model and same_colors(d, _saved(m)):
				return m
	return ""


## Décor d'origine d'une voile ; si une autre voile a pris ces couleurs, un coloris encore libre.
static func origin(model: String) -> Dictionary:
	var d := preset(int(ORIGIN.get(model, 0)))
	if clash(d, model) == "":
		return d
	for i in [3, 5]:
		d = preset(i)
		if clash(d, model) == "":
			return d
	d = DEFAULT.duplicate()
	for i in 4:   # les quatre couleurs libres
		for j in 4:
			d["main"] = PALETTE[i][1]
			d["sec"] = PALETTE[j][1]
			if i != j and clash(d, model) == "":
				return d
	return d


static func _owned_colored() -> Array:
	var own: Array = load("res://scripts/core/shop.gd").owned_models("sail_model")
	return COLORED.filter(func(m: String) -> bool: return own.has(m))


static func _saved(model: String) -> Dictionary:
	var d := preset(int(ORIGIN.get(model, 0)))
	d.merge(Custom.section(section(model)), true)
	return d


static var _checked: Array = []   # voiles possédées au dernier contrôle

## Sépare les voiles qui portent déjà le même coloris (ancien décor commun recopié partout, ou voile achetée
## aux couleurs d'une autre). Une voile personnalisée passe avant une neuve, une voile à ses couleurs d'origine
## avant une copie ; le décor remplacé reste dans la section "sail_<modèle>_avant".
static func _split_colors() -> void:
	var own := _owned_colored()
	if own == _checked:
		return
	_checked = own
	var worn := str(UITheme.sget("sail_model", "slalom"))
	var rank := func(m: String) -> int:
		if Custom.section(section(m)).is_empty():
			return 3
		if same_colors(_saved(m), preset(ORIGIN[m])):
			return 0
		return 1 if m == worn else 2
	var kept: Array = []
	for r in 4:
		for m: String in own.filter(func(x: String) -> bool: return rank.call(x) == r):
			var d := _saved(m)
			if kept.any(func(k: String) -> bool: return same_colors(d, _saved(k))):
				var old := Custom.section(section(m))
				if not old.is_empty():
					Custom.set_many(section(m) + "_avant", old)
				var fresh := origin(m)
				for k in ["num_on", "country", "number"]:
					fresh[k] = d[k]
				_write(fresh, m)
			kept.append(m)


## Design du joueur pour une voile : son décor d'origine complété par la sauvegarde de cette voile, avec
## son wishbone équipé.
static func player(model: String = "") -> Dictionary:
	_split_old_design()
	_split_colors()
	var d := preset(int(ORIGIN.get(model if model != "" else str(UITheme.sget("sail_model", "slalom")), 0)))
	var saved := Custom.section(section(model))
	for k in saved:
		if d.has(k):
			d[k] = saved[k]
	d.merge(boom(boom_id()), true)
	return d


## Wishbone équipé par le joueur.
static var boom_over := ""     # mode trailer : wishbone du style, à la place de celui du joueur

static func boom_id() -> String:
	if boom_over in BOOM_IDS:
		return boom_over
	var ml := Engine.get_main_loop()
	var st: Node = (ml as SceneTree).root.get_node_or_null("Settings") if ml is SceneTree else null
	var id := str(st.get("boom_model")) if st != null else ""
	return id if id in BOOM_IDS else str(BOOM_IDS[0])


## Modèle et couleurs d'un wishbone du joueur (clés "boom_model" et BOOM_KEYS du design). Pas encore
## personnalisé : les couleurs qu'il avait quand le wishbone faisait partie de la voile (section "sail").
static func boom(id: String) -> Dictionary:
	var out := {"boom_model": maxi(BOOM_IDS.find(id), 0)}
	for k in BOOM_KEYS:
		out[k] = Custom.get_v("boom_" + id, k, Custom.get_v("sail", k, DEFAULT[k]))
	return out


static func save_boom(id: String, d: Dictionary) -> void:
	var out := {}
	for k in BOOM_KEYS:
		out[k] = d.get(k, DEFAULT[k])
	Custom.set_many("boom_" + id, out)


## Décor de la voile seule : le wishbone a sa propre sauvegarde (save_boom).
static func save_player(d: Dictionary, model: String = "") -> void:
	_split_old_design()
	_write(d, model)


static func _write(d: Dictionary, model: String) -> void:
	var out := {}
	for k in DEFAULT:
		if k != "boom_model" and not BOOM_KEYS.has(k):
			out[k] = d.get(k, DEFAULT[k])
	Custom.set_many(section(model), out)


## Ajoute un preset par-dessus DEFAULT (les clés absentes reprennent l'origine).
static func preset(i: int) -> Dictionary:
	var d := DEFAULT.duplicate()
	var p: Dictionary = PRESETS[clampi(i, 0, PRESETS.size() - 1)][1]
	for k in p:
		d[k] = p[k]
	return d


## Design tiré au hasard, cohérent (couleurs qui vont ensemble) : IA et bouton ALÉATOIRE.
static func random(rng: RandomNumberGenerator) -> Dictionary:
	var d := DEFAULT.duplicate()
	var n := PALETTE.size()
	var mi := rng.randi_range(0, n - 1)
	var si := rng.randi_range(0, n - 1)
	for _t in 8:
		if si != mi and absf(_lum(si) - _lum(mi)) > 0.18:
			break
		si = rng.randi_range(0, n - 1)
	var ai := rng.randi_range(0, n - 1)
	for _t in 8:
		if ai != mi and ai != si:
			break
		ai = rng.randi_range(0, n - 1)
	d["pattern"] = rng.randi_range(0, PATTERNS.size() - 1)
	d["main"] = PALETTE[mi][1]
	d["sec"] = PALETTE[si][1]
	d["acc"] = PALETTE[ai][1]
	d["sleeve"] = PALETTE[[mi, ai, 19, 3][rng.randi_range(0, 3)]][1]
	d["film"] = [1, 2, 2, 3, 0][rng.randi_range(0, 4)]
	d["film_tint"] = 0 if rng.randf() < 0.7 else rng.randi_range(1, 2)
	d["boom"] = CARBON if rng.randf() < 0.7 else PALETTE[[3, 0, ai][rng.randi_range(0, 2)]][1]
	d["mast"] = CARBON
	d["boom_model"] = 0 if rng.randf() < 0.2 else 1
	d["boom_grip"] = "141619" if rng.randf() < 0.75 else PALETTE[[mi, ai][rng.randi_range(0, 1)]][1]
	d["country"] = COUNTRIES[rng.randi_range(0, COUNTRIES.size() - 1)]
	d["number"] = rng.randi_range(1, 999)
	d["num_on"] = rng.randf() < 0.8
	return d


## Voiles des IA (remi 15 déc. : colorées mais moins de variété et rien de flashy). Quelques
## harmonies de voilerie : [principale, secondaire, accent, fourreau], une seule couleur franche.
const AI_SCHEMES := [
	["e9ebea", "2b3036", "b02a2e", "141619"],   # blanc, anthracite, rouge
	["e9ebea", "1d4f9c", "141619", "13204a"],   # blanc, bleu, noir
	["1d4f9c", "e9ebea", "141619", "141619"],   # bleu, blanc
	["13204a", "e9ebea", "b02a2e", "13204a"],   # marine, blanc, rouge
	["a3262b", "e9ebea", "141619", "141619"],   # rouge, blanc
	["2b3036", "b9c0c5", "cf6a22", "141619"],   # anthracite, gris, orange
	["cf6a22", "2b3036", "e9ebea", "141619"],   # orange, anthracite
	["0e5e66", "e9ebea", "cf6a22", "141619"],   # pétrole, blanc, orange
	["b9c0c5", "141619", "1f8a92", "141619"],   # gris perle, noir, turquoise
	["2b3036", "e9ebea", "d0a52c", "141619"],   # anthracite, blanc, jaune sourd
]
const AI_PATTERNS := [0, 0, 1, 2, 7, 9]   # classique, diagonale, bandes, uni, têtière

static func random_ai(rng: RandomNumberGenerator) -> Dictionary:
	var d := DEFAULT.duplicate()
	var c: Array = AI_SCHEMES[rng.randi_range(0, AI_SCHEMES.size() - 1)]
	d["pattern"] = AI_PATTERNS[rng.randi_range(0, AI_PATTERNS.size() - 1)]
	d["main"] = c[0]
	d["sec"] = c[1]
	d["acc"] = c[2]
	d["sleeve"] = c[3]
	d["film"] = [1, 2, 2, 3][rng.randi_range(0, 3)]
	d["film_tint"] = 0 if rng.randf() < 0.75 else 1
	d["boom"] = CARBON if rng.randf() < 0.85 else "141619"
	d["country"] = COUNTRIES[rng.randi_range(0, COUNTRIES.size() - 1)]
	d["number"] = rng.randi_range(1, 999)
	d["num_on"] = rng.randf() < 0.8
	return d


static func _lum(i: int) -> float:
	var c := Color.html(PALETTE[i][1])
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


static func sail_number(d: Dictionary) -> String:
	if not bool(d.get("num_on", true)):
		return ""
	return "%s %d" % [str(d.get("country", "FRA")), int(d.get("number", 7))]


## Pose les uniformes du décor sur un matériau de voile (sail, sail_ai ou sail_bake).
static func apply(m: ShaderMaterial, d: Dictionary, size_text: String) -> void:
	if m == null:
		return
	m.set_shader_parameter("d_pattern", int(d.get("pattern", 0)))
	m.set_shader_parameter("d_main", color_of(d.get("main")))
	m.set_shader_parameter("d_sec", color_of(d.get("sec")))
	m.set_shader_parameter("d_acc", color_of(d.get("acc")))
	m.set_shader_parameter("d_film", int(d.get("film", 2)))
	m.set_shader_parameter("d_film_tint", int(d.get("film_tint", 0)))
	m.set_shader_parameter("d_ink", int(d.get("ink", 0)))
	m.set_shader_parameter("d_marks", marks(size_text, sail_number(d)))
	if m.shader != null and str(m.shader.resource_path).ends_with("sail.gdshader"):
		m.set_shader_parameter("rough", FINISH_ROUGH[clampi(int(d.get("finish", 1)), 0, 2)])


# ---------------------------------------------------------------------------
# Masque des textes : R = SHOTSAIL (bas de voile), G = logo (panneau haut), B = taille de
# voile (point d'écoute), A = numéro de voile (au-dessus du wishbone). Même mise en page UV
# que l'ancienne texture (u = corde, v = guindant), textes écrits à rebours pour se lire
# côté vue. Base (SHOTSAIL + logo) peinte une fois et gardée dans le cache disque.
# ---------------------------------------------------------------------------
const MW := 512
const MH := 1024
const NUM_FONT := "res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf"
static var _marks_cache := {}
static var _base_img: Image = null


static func marks(size_text: String, number: String) -> Texture2D:
	var key := size_text + "|" + number
	if _marks_cache.has(key):
		return _marks_cache[key]
	if _base_img == null:
		_base_img = G.paint_cached("sail_marks_base_v1", _paint_base)
	var img := _base_img.duplicate() as Image
	# taille au point d'écoute (petit, à rebours)
	_stamp(img, size_text, Rect2(0.7, 0.028, 0.1, 0.026), 2)
	# numéro de voile, grand, au-dessus du wishbone
	if number != "":
		_stamp(img, number, Rect2(0.18, 0.43, 0.62, 0.12), 3)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	if _marks_cache.size() > 48:
		_marks_cache.clear()
	_marks_cache[key] = t
	return t


static func _paint_base() -> Image:
	var img := Image.create(MW, MH, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# SHOTSAIL : v 0,115..0,17, u 0,18..0,78
	for y in range(int(MH * (1.0 - 0.17)) - 1, int(MH * (1.0 - 0.115)) + 1):
		var v := 1.0 - (float(y) + 0.5) / MH
		if v <= 0.115 or v >= 0.17:
			continue
		for x in range(int(MW * 0.18) - 1, int(MW * 0.78) + 1):
			var u := (float(x) + 0.5) / MW
			if u <= 0.18 or u >= 0.78:
				continue
			if G.block_text("SHOTSAIL", 1.0 - (u - 0.18) / 0.6, (v - 0.115) / 0.055):
				var c := img.get_pixel(x, y)
				c.r = 1.0
				img.set_pixel(x, y, c)
	# logo : v 0,6..0,76, u 0,16..0,66
	for y in range(int(MH * (1.0 - 0.76)) - 1, int(MH * (1.0 - 0.6)) + 1):
		var v := 1.0 - (float(y) + 0.5) / MH
		if v <= 0.6 or v >= 0.76:
			continue
		for x in range(int(MW * 0.16) - 1, int(MW * 0.66) + 1):
			var u := (float(x) + 0.5) / MW
			if u <= 0.16 or u >= 0.66:
				continue
			if _logo(1.0 - (u - 0.16) / 0.5, (v - 0.6) / 0.16):
				var c := img.get_pixel(x, y)
				c.g = 1.0
				img.set_pixel(x, y, c)
	return img


## Logo inventé : deux chevrons emboîtés vers le guindant, barrés d'une lame en biais.
static func _logo(a: float, b: float) -> bool:
	if a < 0.0 or a > 1.0 or b < 0.0 or b > 1.0:
		return false
	var y := absf(b - 0.5) * 2.0
	var x := 1.0 - a
	var ch1 := x > y * 0.55 and x < y * 0.55 + 0.26
	var ch2 := x > y * 0.55 + 0.42 and x < y * 0.55 + 0.62 and y < 0.8
	var blade := absf((b - 0.5) - (x - 0.5) * 0.9) < 0.05 and x > 0.15 and x < 0.95
	return (ch1 or ch2) and not blade


## Texte rendu avec la vraie police (glyphes de TextServer), retourné (à rebours), centré dans
## rect (en u, v), écrit dans le canal ch (0 R .. 3 A) en gardant les autres.
static func _stamp(img: Image, text: String, rect: Rect2, ch: int) -> void:
	var line := _text_image(text, 128)
	if line == null:
		return
	line.flip_x()
	var rw := rect.size.x * MW
	var rh := rect.size.y * MH
	var k := minf(rw / line.get_width(), rh / line.get_height())
	var w := maxi(1, roundi(line.get_width() * k))
	var h := maxi(1, roundi(line.get_height() * k))
	line.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var x0 := roundi(rect.position.x * MW + (rw - w) * 0.5)
	# v vers le haut, pixels vers le bas
	var y0 := roundi((1.0 - rect.position.y - rect.size.y) * MH + (rh - h) * 0.5)
	for y in h:
		var py := y0 + y
		if py < 0 or py >= MH:
			continue
		for x in w:
			var px := x0 + x
			if px < 0 or px >= MW:
				continue
			var cov := line.get_pixel(x, y).a
			if cov <= 0.0:
				continue
			var c := img.get_pixel(px, py)
			c[ch] = maxf(c[ch], cov)
			img.set_pixel(px, py, c)


static var _font: FontFile = null

## Ligne de texte en blanc (alpha = couverture), hauteur ~px, ou null.
static func _text_image(text: String, px: int) -> Image:
	if _font == null:
		_font = load(NUM_FONT) as FontFile
	if _font == null or text == "":
		return null
	var ts := TextServerManager.get_primary_interface()
	var rid: RID = _font.get_rids()[0]
	var sz := Vector2i(px, 0)
	var asc := ts.font_get_ascent(rid, px)
	var desc := ts.font_get_descent(rid, px)
	var glyphs := []
	var x := 0.0
	for i in text.length():
		var gi := ts.font_get_glyph_index(rid, px, text.unicode_at(i), 0)
		ts.font_render_glyph(rid, sz, gi)
		glyphs.append([gi, x])
		x += ts.font_get_glyph_advance(rid, px, gi).x
	var w := maxi(1, ceili(x + px * 0.2))
	var h := maxi(1, ceili(asc + desc))
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(1, 1, 1, 0))
	for g in glyphs:
		var gi: int = g[0]
		var ti := ts.font_get_glyph_texture_idx(rid, sz, gi)
		if ti < 0:
			continue
		var uv := ts.font_get_glyph_uv_rect(rid, sz, gi)
		if uv.size.x < 1.0 or uv.size.y < 1.0:
			continue
		var off := ts.font_get_glyph_offset(rid, sz, gi)
		var atlas := ts.font_get_texture_image(rid, sz, ti)
		var sub := atlas.get_region(Rect2i(uv.position, uv.size))
		sub.convert(Image.FORMAT_RGBA8)
		out.blend_rect(sub, Rect2i(Vector2i.ZERO, sub.get_size()), Vector2i(roundi(float(g[1]) + off.x + px * 0.1), roundi(asc + off.y)))
	return out
