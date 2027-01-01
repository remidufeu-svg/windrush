class_name UITheme
## Charte de l'interface : couleurs, police, thème Godot et petits outils de dessin.
## Base de mise en page : 1080p. Tout se multiplie par ui_scale().

# --- Couleurs ---------------------------------------------------------------
const NIGHT := Color(0.035, 0.07, 0.125, 0.74)        # panneau bleu nuit translucide
const NIGHT_DEEP := Color(0.025, 0.05, 0.095, 0.92)   # panneau plus opaque (menus)
const NIGHT_SOFT := Color(0.06, 0.11, 0.18, 0.55)     # fond de jauge
const LINE := Color(0.86, 0.91, 0.96, 0.16)           # filet fin
const LINE_STRONG := Color(0.86, 0.91, 0.96, 0.32)
const TEXT := Color(0.95, 0.94, 0.91)                 # blanc cassé
const TEXT_DIM := Color(0.95, 0.94, 0.91, 0.58)
const TEXT_FAINT := Color(0.95, 0.94, 0.91, 0.32)
# rouge désaturé (remi 10 déc. 16h20) et bleu électrique
const CORAL := Color(0.8, 0.36, 0.35)
const CORAL_DIM := Color(0.8, 0.36, 0.35, 0.35)
const TURQ := Color(0.08, 0.47, 1.0)
const TURQ_DIM := Color(0.08, 0.47, 1.0, 0.3)
const DANGER := Color(0.8, 0.32, 0.31)
const SHADOW := Color(0.0, 0.02, 0.05, 0.55)

const RADIUS := 0                     # angles droits partout dans l'interface (pas d'arrondis)
const BASE_H := 1080.0

static var _font: Font = null
static var _bold: Font = null
static var _num: Font = null
static var _title: Font = null
static var _titles: Dictionary = {}
const FONT_DIR := "res://assets/fonts/"
static var _caps: Dictionary = {}
static var _hud_fonts: Dictionary = {}
static var _game: Font = null
static var _game_fonts: Dictionary = {}

# --- Polices ----------------------------------------------------------------

## Police « sport » embarquée : Barlow Condensed (licence OFL, assets/fonts). Repli sur une
## police système si le fichier manque.
static func _sport(file: String, sys_names: Array, weight: int) -> Font:
	var path := FONT_DIR + file
	var ff: FontFile = null
	if ResourceLoader.exists(path):
		ff = load(path) as FontFile
	if ff == null and FileAccess.file_exists(path):
		ff = FontFile.new()
		if ff.load_dynamic_font(path) != OK:
			ff = null
	if ff != null:
		ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		ff.hinting = TextServer.HINTING_LIGHT
		ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		return ff
	var f := SystemFont.new()
	f.font_names = PackedStringArray(sys_names)
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f

## Police de base.
static func font() -> Font:
	if _font == null:
		_font = _sport("BarlowCondensed-Medium.ttf", ["Bahnschrift", "Segoe UI", "Arial"], 500)
	return _font

## Graisse forte pour les titres et valeurs.
static func font_bold() -> Font:
	if _bold == null:
		_bold = _sport("BarlowCondensed-SemiBold.ttf", ["Bahnschrift SemiBold", "Segoe UI Semibold", "Arial"], 600)
	return _bold

## Gros chiffres (vitesse, score) : gras italique, style chrono.
static func font_num() -> Font:
	if _num == null:
		_num = _sport("BarlowCondensed-BoldItalic.ttf", ["Bahnschrift SemiBold", "Segoe UI Semibold", "Arial"], 700)
	return _num

## Titres en jeu (HUD, menus, Matériel, carte, records, tutoriel) : Barlow Condensed
## ExtraBold Italic. spacing en pixels.
static func font_title(spacing: int = 0) -> Font:
	if _title == null:
		_title = _sport("BarlowCondensed-ExtraBoldItalic.ttf", ["Bahnschrift Bold", "Segoe UI Black", "Arial Black"], 800)
	spacing = maxi(spacing, 0)
	if spacing == 0:
		return _title
	if not _titles.has(spacing):
		var v := FontVariation.new()
		v.base_font = _title
		v.spacing_glyph = spacing
		_titles[spacing] = v
	return _titles[spacing]

## Police du HUD : celle du titre (Barlow Condensed gras italique), espacement en pixels.
static func font_hud(spacing: int = 0) -> Font:
	spacing = maxi(spacing, 0)
	if not _hud_fonts.has(spacing):
		if spacing == 0:
			_hud_fonts[0] = font_num()
		else:
			var v := FontVariation.new()
			v.base_font = font_num()
			v.spacing_glyph = spacing
			_hud_fonts[spacing] = v
	return _hud_fonts[spacing]

## Police de tous les textes affichés en jeu : Barlow Condensed Black Italic (remi, 1er janv. :
## « augmente le weight »). spacing en pixels.
static func font_game(spacing: int = 0) -> Font:
	if _game == null:
		_game = _sport("BarlowCondensed-BlackItalic.ttf", ["Bahnschrift Bold", "Segoe UI Black", "Arial Black"], 900)
	spacing = maxi(spacing, 0) + 1   # lettres très grasses : un peu d'air entre elles
	if not _game_fonts.has(spacing):
		var v := FontVariation.new()
		v.base_font = _game
		v.spacing_glyph = spacing
		_game_fonts[spacing] = v
	return _game_fonts[spacing]

## Seul tracé des textes en jeu : liseré fin et net, et une ombre portée qui s'éteint vers le bas.
## Épaisseurs proportionnelles au corps, donc même rendu à toutes les tailles. L'ombre reprend
## le liseré décalé : une seule épaisseur à calculer par taille de texte.
const GAME_INK := Color(0.01, 0.045, 0.11)
const GAME_SHADOW := [[0.085, 0.12], [0.06, 0.18], [0.035, 0.28]]   # décalage (part du corps), opacité
static func game_text(ci: CanvasItem, f: Font, pos: Vector2, text: String, fs: int, color: Color) -> void:
	var k := float(fs)
	var w := maxi(2, roundi(pow(k, 0.75) * 0.24))
	for sh in GAME_SHADOW:
		ci.draw_string_outline(f, pos + Vector2(k * sh[0] * 0.25, k * sh[0]), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, w, Color(GAME_INK, sh[1] * color.a))
	ci.draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, w, Color(GAME_INK, 0.9 * pow(color.a, 1.4)))
	ci.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)

## Police des petits libellés en capitales espacées. spacing en pixels.
static func font_caps(spacing: int = 2) -> Font:
	spacing = maxi(spacing, 0)
	if not _caps.has(spacing):
		var v := FontVariation.new()
		v.base_font = font()
		v.spacing_glyph = spacing
		_caps[spacing] = v
	return _caps[spacing]

# --- Accès aux réglages -------------------------------------------------------
# L'autoload est lu par le chemin /root/Settings plutôt que par son identifiant global :
# les scripts restent ainsi compilables seuls (vérification --check-only).

static func settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("Settings")

## Valeur d'un réglage de jeu (wind_kts, wind_from_deg...).
static func sget(key: String, def: Variant = null) -> Variant:
	var st := settings()
	if st == null:
		return def
	var v: Variant = st.get(key)
	return def if v == null else v

## Valeur d'une clé de qualité Settings.q.
static func qget(key: String, def: Variant = null) -> Variant:
	var st := settings()
	if st == null:
		return def
	var q: Dictionary = st.get("q")
	return q.get(key, def)

## Dictionnaire Settings.q complet (vide si l'autoload manque).
static func qget_all() -> Dictionary:
	var st := settings()
	if st == null:
		return {}
	var q: Variant = st.get("q")
	return q if q is Dictionary else {}

static func sset(key: String, v: Variant) -> void:
	var st := settings()
	if st != null:
		st.call("set_value", key, v)

# --- Classes des autres modules (sans dépendance dure) -------------------------

## Script d'une class_name globale (Gear, SailRig, Weather...) ou null.
static func global_script(cls: String) -> Script:
	for c in ProjectSettings.get_global_class_list():
		if str(c.get("class", "")) == cls:
			var sc = load(str(c.get("path", "")))
			if sc is Script:
				return sc
	return null

## Appel d'une fonction statique d'une classe globale ; def si indisponible.
static func static_call(cls: String, fn: String, args: Array = [], def: Variant = null) -> Variant:
	var sc := global_script(cls)
	if sc == null:
		return def
	return sc.callv(fn, args)

## Constante d'une classe globale ; def si absente.
static func class_const(cls: String, name: String, def: Variant = null) -> Variant:
	var sc := global_script(cls)
	if sc == null:
		return def
	return sc.get_script_constant_map().get(name, def)

# --- Météo -------------------------------------------------------------------

static var _weather_levels: Array = []

## Weather.LEVELS (lu par la liste des classes globales, sans dépendance dure). Vide si absent.
static func weather_levels() -> Array:
	if _weather_levels.is_empty():
		for c in ProjectSettings.get_global_class_list():
			if str(c.get("class", "")) == "Weather":
				var sc = load(str(c.get("path", "")))
				if sc is Script:
					var v = (sc as Script).get_script_constant_map().get("LEVELS")
					if v is Array:
						_weather_levels = v
	return _weather_levels

## « Brise · force 5 · 18 nds »
static func weather_line(lv: Dictionary) -> String:
	return "%s · force %s · %d nds" % [str(lv.get("name", "")), str(lv.get("bf", "")), roundi(float(lv.get("kts", 0.0)))]

# --- Commandes ----------------------------------------------------------------

## Schéma de commandes choisi : "fleches" ou "classique".
static func controls_scheme() -> String:
	return str(sget("controls", "fleches"))

## Nom de la première touche clavier d'une action, hors flèches, selon la disposition réelle
## (Z/Q en AZERTY pour les touches physiques W/A). Vide si l'action n'a pas de touche.
static func key_label(action: String) -> String:
	# (remappage) : la touche vient de l'InputMap, nom selon la disposition réelle du clavier
	return preload("res://scripts/core/keybinds.gd").first_name(action)

## Touches de plusieurs actions jointes par « / » (ex. « Z/S »).
static func keys_label(actions: Array) -> String:
	var out: Array = []
	for a in actions:
		var k := key_label(a)
		if k != "":
			out.append(k)
	return "/".join(out)

# --- Échelle ----------------------------------------------------------------

## Facteur d'échelle de l'interface (1 en 1080p).
static func ui_scale(ci: CanvasItem) -> float:
	if ci == null or not ci.is_inside_tree():
		return 1.0
	var h := ci.get_viewport_rect().size.y
	return clampf(h / BASE_H, 0.5, 3.0)

static func px(v: float, s: float) -> int:
	return maxi(1, roundi(v * s))

# --- Styles -----------------------------------------------------------------

static func panel_box(s: float = 1.0, bg: Color = NIGHT, border: Color = LINE, _radius: float = RADIUS) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(maxi(1, roundi(s)))
	b.set_corner_radius_all(0)
	b.anti_aliasing = true
	b.set_content_margin_all(14.0 * s)
	return b

static func _flat(bg: Color, border: Color, s: float, bw: float = 1.0, _radius: float = 6.0, margin_h: float = 16.0, margin_v: float = 8.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(maxi(1, roundi(bw * s)) if bw > 0.0 else 0)
	b.set_corner_radius_all(0)
	b.anti_aliasing = true
	b.content_margin_left = margin_h * s
	b.content_margin_right = margin_h * s
	b.content_margin_top = margin_v * s
	b.content_margin_bottom = margin_v * s
	return b

## Boutons en parallélogramme penché (style course) : ~13,5°. Le texte reste droit.
const BUTTON_SKEW := 0.24

## Penche un style de bouton : coins presque vifs, marges latérales élargies pour que
## le texte ne touche pas les bords obliques.
static func _slant(b: StyleBox, s: float) -> void:
	if not (b is StyleBoxFlat):
		return
	var f := b as StyleBoxFlat
	f.skew = Vector2(BUTTON_SKEW, 0.0)
	f.set_corner_radius_all(0)
	f.content_margin_left += 8.0 * s
	f.content_margin_right += 8.0 * s

static func _line_box(color: Color, thick: float, s: float) -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = color
	l.thickness = maxi(1, roundi(thick * s))
	return l

## Thème Godot complet. s = facteur d'échelle (1 = 1080p).
static func make(s: float = 1.0) -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = px(18, s)
	t.default_base_scale = s

	# Libellés
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))

	_variation(t, "TitleLabel", "Label")
	t.set_font("font", "TitleLabel", font_title(px(2, s)))
	t.set_font_size("font_size", "TitleLabel", px(72, s))
	t.set_color("font_color", "TitleLabel", TEXT)

	_variation(t, "HeaderLabel", "Label")
	t.set_font("font", "HeaderLabel", font_title(px(1, s)))
	t.set_font_size("font_size", "HeaderLabel", px(26, s))

	_variation(t, "CapsLabel", "Label")
	t.set_font("font", "CapsLabel", font_caps(px(2, s)))
	t.set_font_size("font_size", "CapsLabel", px(13, s))
	t.set_color("font_color", "CapsLabel", TEXT_DIM)

	_variation(t, "AccentLabel", "Label")
	t.set_font("font", "AccentLabel", font_caps(px(3, s)))
	t.set_font_size("font_size", "AccentLabel", px(15, s))
	t.set_color("font_color", "AccentLabel", CORAL)

	_variation(t, "ValueLabel", "Label")
	t.set_font("font", "ValueLabel", font_bold())
	t.set_font_size("font_size", "ValueLabel", px(20, s))
	t.set_color("font_color", "ValueLabel", TEXT)

	_variation(t, "DimLabel", "Label")
	t.set_font_size("font_size", "DimLabel", px(16, s))
	t.set_color("font_color", "DimLabel", TEXT_DIM)

	_variation(t, "KeyLabel", "Label")
	t.set_font("font", "KeyLabel", font_bold())
	t.set_font_size("font_size", "KeyLabel", px(15, s))
	t.set_color("font_color", "KeyLabel", TEXT)

	# Panneaux
	t.set_stylebox("panel", "Panel", panel_box(s))
	t.set_stylebox("panel", "PanelContainer", panel_box(s))
	_variation(t, "DeepPanel", "PanelContainer")
	t.set_stylebox("panel", "DeepPanel", panel_box(s, NIGHT_DEEP, LINE, RADIUS))
	_variation(t, "KeyCap", "PanelContainer")
	t.set_stylebox("panel", "KeyCap", _flat(Color(1, 1, 1, 0.06), LINE_STRONG, s, 1.0, 5.0, 8.0, 2.0))

	# Boutons
	var bn := _flat(Color(1, 1, 1, 0.035), LINE, s)
	var bh := _flat(Color(0.8, 0.36, 0.35, 0.14), CORAL, s, 2.0 / s)   # contour 2 px quand surligné (remi 20 déc.)
	var bp := _flat(Color(0.8, 0.36, 0.35, 0.32), CORAL, s, 2.0 / s)
	var bd := _flat(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.06), s)
	var bf := _flat(Color(0, 0, 0, 0), TURQ, s, 2.0 / s)
	bf.draw_center = false
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("hover_pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", bf)
	t.set_font("font", "Button", font_caps(px(3, s)))
	t.set_font_size("font_size", "Button", px(17, s))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", TEXT_FAINT)
	t.set_constant("h_separation", "Button", px(10, s))

	_variation(t, "BigButton", "Button")
	t.set_font_size("font_size", "BigButton", px(21, s))
	var bbn := _flat(Color(1, 1, 1, 0.03), LINE, s, 1.0, 8.0, 26.0, 13.0)
	var bbh := _flat(Color(0.8, 0.36, 0.35, 0.16), CORAL, s, 2.0 / s, 8.0, 26.0, 13.0)
	var bbp := _flat(Color(0.8, 0.36, 0.35, 0.34), CORAL, s, 2.0 / s, 8.0, 26.0, 13.0)
	var bbf := _flat(Color(0, 0, 0, 0), TURQ, s, 2.0 / s, 8.0, 26.0, 13.0)
	bbf.draw_center = false
	t.set_stylebox("normal", "BigButton", bbn)
	t.set_stylebox("hover", "BigButton", bbh)
	t.set_stylebox("pressed", "BigButton", bbp)
	t.set_stylebox("hover_pressed", "BigButton", bbp)
	t.set_stylebox("focus", "BigButton", bbf)

	_variation(t, "AccentButton", "Button")
	var an := _flat(Color(0.8, 0.36, 0.35, 0.85), CORAL, s, 1.0, 8.0, 26.0, 13.0)
	var ah := _flat(Color(1.0, 0.52, 0.46, 0.95), Color(1, 0.7, 0.66), s, 1.0, 8.0, 26.0, 13.0)
	t.set_stylebox("normal", "AccentButton", an)
	t.set_stylebox("hover", "AccentButton", ah)
	t.set_stylebox("pressed", "AccentButton", an)
	t.set_stylebox("hover_pressed", "AccentButton", an)
	t.set_stylebox("focus", "AccentButton", bbf)
	t.set_font_size("font_size", "AccentButton", px(21, s))
	t.set_color("font_color", "AccentButton", Color(0.04, 0.06, 0.1))
	t.set_color("font_hover_color", "AccentButton", Color(0.04, 0.06, 0.1))
	t.set_color("font_pressed_color", "AccentButton", Color(0.04, 0.06, 0.1))
	t.set_color("font_focus_color", "AccentButton", Color(0.04, 0.06, 0.1))

	# Cases à cocher
	for typ in ["CheckBox", "CheckButton"]:
		var cn := _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), s, 0.0, 4.0, 4.0, 4.0)
		var ch := _flat(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), s, 0.0, 4.0, 4.0, 4.0)
		t.set_stylebox("normal", typ, cn)
		t.set_stylebox("pressed", typ, cn)
		t.set_stylebox("hover", typ, ch)
		t.set_stylebox("hover_pressed", typ, ch)
		t.set_stylebox("focus", typ, StyleBoxEmpty.new())
		t.set_font("font", typ, font())
		t.set_font_size("font_size", typ, px(16, s))
		t.set_color("font_color", typ, TEXT)
		t.set_color("font_hover_color", typ, Color.WHITE)
		t.set_color("font_pressed_color", typ, TEXT)
		t.set_color("font_hover_pressed_color", typ, Color.WHITE)
		t.set_color("font_focus_color", typ, TEXT)
	t.set_icon("checked", "CheckBox", _check_icon(true, s))
	t.set_icon("unchecked", "CheckBox", _check_icon(false, s))
	t.set_icon("checked", "CheckButton", _switch_icon(true, s))
	t.set_icon("unchecked", "CheckButton", _switch_icon(false, s))

	# Curseurs
	var track := _flat(Color(1, 1, 1, 0.1), Color(0, 0, 0, 0), s, 0.0, 3.0, 0.0, 2.0)
	var fill := _flat(CORAL, Color(0, 0, 0, 0), s, 0.0, 3.0, 0.0, 2.0)
	var fill_h := _flat(Color(1.0, 0.55, 0.5), Color(0, 0, 0, 0), s, 0.0, 3.0, 0.0, 2.0)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_h)
	t.set_icon("grabber", "HSlider", _dot_icon(TEXT, 9.0, s))
	t.set_icon("grabber_highlight", "HSlider", _dot_icon(Color.WHITE, 10.0, s))
	t.set_icon("grabber_disabled", "HSlider", _dot_icon(TEXT_FAINT, 9.0, s))
	t.set_constant("center_grabber", "HSlider", 0)
	t.set_constant("grabber_offset", "HSlider", 0)

	# Liste déroulante et menus
	t.set_stylebox("normal", "OptionButton", bn)
	t.set_stylebox("hover", "OptionButton", bh)
	t.set_stylebox("pressed", "OptionButton", bp)
	t.set_stylebox("focus", "OptionButton", bf)
	t.set_font("font", "OptionButton", font())
	t.set_font_size("font_size", "OptionButton", px(16, s))
	t.set_color("font_color", "OptionButton", TEXT)
	t.set_color("font_hover_color", "OptionButton", Color.WHITE)
	t.set_stylebox("panel", "PopupMenu", panel_box(s, NIGHT_DEEP, LINE_STRONG, 6.0))
	t.set_stylebox("hover", "PopupMenu", _flat(Color(0.8, 0.36, 0.35, 0.25), Color(0, 0, 0, 0), s, 0.0, 4.0))
	t.set_font("font", "PopupMenu", font())
	t.set_font_size("font_size", "PopupMenu", px(16, s))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	# Défilement
	var sb := _flat(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), s, 0.0, 3.0, 3.0, 3.0)
	var gr := _flat(Color(1, 1, 1, 0.22), Color(0, 0, 0, 0), s, 0.0, 3.0, 3.0, 3.0)
	var grh := _flat(CORAL_DIM, Color(0, 0, 0, 0), s, 0.0, 3.0, 3.0, 3.0)
	t.set_stylebox("scroll", "VScrollBar", sb)
	t.set_stylebox("grabber", "VScrollBar", gr)
	t.set_stylebox("grabber_highlight", "VScrollBar", grh)
	t.set_stylebox("grabber_pressed", "VScrollBar", grh)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())

	# Séparateurs et conteneurs
	t.set_stylebox("separator", "HSeparator", _line_box(LINE, 1.0, s))
	t.set_constant("separation", "HSeparator", px(14, s))
	t.set_stylebox("separator", "VSeparator", _line_box(LINE, 1.0, s))
	t.set_constant("separation", "VBoxContainer", px(10, s))
	t.set_constant("separation", "HBoxContainer", px(12, s))
	t.set_constant("h_separation", "GridContainer", px(14, s))
	t.set_constant("v_separation", "GridContainer", px(8, s))
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		t.set_constant(side, "MarginContainer", 0)

	# Infobulles
	t.set_stylebox("panel", "TooltipPanel", panel_box(s, NIGHT_DEEP, LINE_STRONG, 6.0))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", px(15, s))

	# Tous les boutons en parallélogramme penché (chaque style une seule fois : ils sont partagés)
	var done := {}
	for typ in ["Button", "BigButton", "AccentButton", "OptionButton", "CheckBox", "CheckButton"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			if t.has_stylebox(st, typ):
				var b := t.get_stylebox(st, typ)
				if not done.has(b):
					done[b] = true
					_slant(b, s)
	return t

static func _variation(t: Theme, name: String, base: String) -> void:
	t.set_type_variation(name, base)

static func _check_icon(on: bool, s: float) -> ImageTexture:
	var n := px(18, s)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var bw := maxi(1, roundi(1.5 * s))
	var border := TURQ if on else LINE_STRONG
	for y in n:
		for x in n:
			var edge := x < bw or y < bw or x >= n - bw or y >= n - bw
			if edge:
				img.set_pixel(x, y, border)
			elif on:
				var m := bw + maxi(1, roundi(2.5 * s))
				if x >= m and y >= m and x < n - m and y < n - m:
					img.set_pixel(x, y, TURQ)
	return ImageTexture.create_from_image(img)

static func _switch_icon(on: bool, s: float) -> ImageTexture:
	var w := px(36, s)
	var h := px(18, s)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := h * 0.5
	var track := Color(0.2, 0.86, 0.83, 0.45) if on else Color(1, 1, 1, 0.14)
	var knob := TURQ if on else Color(0.8, 0.82, 0.85)
	var kx := (w - r) if on else r
	var m := maxi(1, roundi(2.0 * s))
	for y in h:
		for x in w:
			img.set_pixel(x, y, track)
			if absf(x + 0.5 - kx) <= r - m and y >= m and y < h - m:
				img.set_pixel(x, y, knob)
	return ImageTexture.create_from_image(img)

static func _dot_icon(c: Color, radius: float, s: float) -> ImageTexture:
	var r := radius * s
	var n := maxi(4, ceili(r * 2.0) + 2)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ctr := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var q := (Vector2(x + 0.5, y + 0.5) - ctr).abs()
			if maxf(q.x, q.y) <= r:
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

# --- Échelle de vent façon Windguru -------------------------------------------

const _WIND_STOPS := [
	[0.0, Color8(255, 255, 255)],
	[5.0, Color8(196, 240, 255)],
	[8.0, Color8(122, 232, 255)],
	[11.0, Color8(92, 255, 158)],
	[14.0, Color8(198, 255, 64)],
	[17.0, Color8(255, 240, 40)],
	[20.0, Color8(255, 176, 34)],
	[23.0, Color8(255, 96, 52)],
	[27.0, Color8(255, 40, 92)],
	[31.0, Color8(255, 40, 196)],
	[36.0, Color8(196, 40, 255)],
	[42.0, Color8(120, 40, 220)],
	[50.0, Color8(70, 30, 160)],
]

## Couleur de cellule pour un vent en nœuds (échelle classique type Windguru).
static func wind_color(kts: float) -> Color:
	if kts <= 0.0:
		return _WIND_STOPS[0][1]
	for i in range(1, _WIND_STOPS.size()):
		var k1: float = _WIND_STOPS[i][0]
		if kts <= k1:
			var k0: float = _WIND_STOPS[i - 1][0]
			var c0: Color = _WIND_STOPS[i - 1][1]
			var c1: Color = _WIND_STOPS[i][1]
			return c0.lerp(c1, (kts - k0) / (k1 - k0))
	return _WIND_STOPS[_WIND_STOPS.size() - 1][1]

## Texte lisible (sombre ou clair) sur une couleur de fond.
static func ink_on(bg: Color) -> Color:
	var lum := 0.299 * bg.r + 0.587 * bg.g + 0.114 * bg.b
	return Color(0.05, 0.07, 0.11) if lum > 0.55 else Color(0.97, 0.97, 0.97)

# --- Textes utiles ----------------------------------------------------------

const _CARD := ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSO", "SO", "OSO", "O", "ONO", "NO", "NNO"]

## Point cardinal français (16 secteurs) d'un cap en degrés.
static func cardinal(deg: float) -> String:
	var i := posmod(roundi(fposmod(deg, 360.0) / 22.5), 16)
	return _CARD[i]

## Allure en clair d'après l'angle au vent réel (valeur absolue en degrés).
static func point_of_sail(twa_abs: float) -> String:
	var a := absf(twa_abs)
	if a < 28.0:
		return "vent debout"
	if a < 70.0:
		return "près"
	if a < 105.0:
		return "travers"
	if a < 135.0:
		return "largue"
	if a < 165.0:
		return "grand largue"
	return "vent arrière"

## Chrono m:ss,d
static func fmt_time(t: float, decimals: int = 1) -> String:
	var neg := t < 0.0
	t = absf(t)
	var m := int(t / 60.0)
	var sec := t - m * 60.0
	var s: String
	if decimals <= 0:
		s = "%d:%02d" % [m, int(sec)]
	else:
		var w := 3 + decimals
		s = ("%d:%0" + str(w) + "." + str(decimals) + "f") % [m, sec]
	s = s.replace(".", ",")
	return ("-" + s) if neg else s

## Nombre décimal à la française.
static func fr(v: float, decimals: int = 1) -> String:
	return (("%." + str(decimals) + "f") % v).replace(".", ",")

# --- Dessin -----------------------------------------------------------------

## Écrit un texte. align : -1 gauche, 0 centre, 1 droite. pos.y = ligne de base.
static func text(ci: CanvasItem, f: Font, pos: Vector2, s: String, size: int, color: Color, align: int = -1) -> float:
	if size <= 0:
		return 0.0   # contrôle encore à taille nulle (mise en page pas faite) : rien à dessiner
	s = TranslationServer.translate(s)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x
	if align == 0:
		x -= w * 0.5
	elif align > 0:
		x -= w
	ci.draw_string(f, Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return w

## Texte centré verticalement sur pos.y.
static func text_mid(ci: CanvasItem, f: Font, pos: Vector2, s: String, size: int, color: Color, align: int = -1) -> float:
	var asc := f.get_ascent(size)
	var desc := f.get_descent(size)
	return text(ci, f, Vector2(pos.x, pos.y + (asc - desc) * 0.5), s, size, color, align)

## Repère « prochain objectif » (bouées, portes, lignes), le même partout : pointe jaune cernée de sombre,
## lisible sur l'eau, l'écume et le ciel. tip = bout de la pointe, dir = sens visé, r = demi-largeur.
const MARK := Color(1.0, 0.8, 0.1)
static func mark_pointer(ci: CanvasItem, tip: Vector2, dir: Vector2, r: float, a: float = 1.0) -> void:
	if r < 1.0 or dir.length_squared() < 1e-6:
		return
	dir = dir.normalized()
	var n := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([tip, tip - dir * r * 1.7 + n * r, tip - dir * r * 1.25, tip - dir * r * 1.7 - n * r])
	var edge := pts.duplicate()
	edge.append(tip)
	edge.append(pts[1])   # repasse sur le premier côté : coin de la pointe fermé
	ci.draw_polyline(edge, Color(0.0, 0.03, 0.08, 0.75 * a), maxf(2.5, r * 0.25), true)
	ci.draw_colored_polygon(pts, Color(MARK, a))

## Flèche pleine dessinée le long de dir (vecteur unitaire) depuis le centre c.
static func arrow(ci: CanvasItem, c: Vector2, dir: Vector2, length: float, width: float, color: Color) -> void:
	if dir.length_squared() < 1e-6:
		return
	dir = dir.normalized()
	var n := Vector2(-dir.y, dir.x)
	var tail := c - dir * length * 0.5
	var tip := c + dir * length * 0.5
	var head := length * 0.38
	var base := tip - dir * head
	ci.draw_line(tail, base, color, maxf(1.0, width * 0.42), true)
	ci.draw_colored_polygon(PackedVector2Array([tip, base + n * width, base - n * width]), color)
