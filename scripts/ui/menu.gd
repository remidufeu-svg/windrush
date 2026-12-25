class_name GameMenu
extends Control
## Écran titre, menu pause et réglages. Les réglages passent par Settings.set_value.

@warning_ignore("unused_signal")
signal start_free
@warning_ignore("unused_signal")
signal start_race
@warning_ignore("unused_signal")
signal start_storm
signal start_wing
@warning_ignore("unused_signal")
signal open_forecast
@warning_ignore("unused_signal")
signal resume
@warning_ignore("unused_signal")
signal restart
@warning_ignore("unused_signal")
signal quit_to_menu
@warning_ignore("unused_signal")
signal open_setup
@warning_ignore("unused_signal")
signal open_photo

## sons d'interface (préchargé : ne dépend pas du cache des classes globales de l'éditeur)
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const CustomPage := preload("res://scripts/ui/custom_page.gd")
## SURF SHOP : page à part de CUSTOM (surf_shop.gd, style partagé shop_style.gd)
const SurfShop := preload("res://scripts/ui/surf_shop.gd")
## Défis du jour, records et statistiques (fil défis, 11 déc.) : preload, pas de class_name
const RecordsPage := preload("res://scripts/ui/records_page.gd")
## Page d'accueil (logo, FINS, défis du jour, JOUER) : scripts/ui/home_screen.gd
const HomeScreen := preload("res://scripts/ui/home_screen.gd")

enum Page { NONE, MAIN, PAUSE, SETTINGS, MODES, RACES, FREE, RECORDS, TUTO, MAPS, WEIGHT, CUSTOM, SPORT, SHOP, NET, PARTY }
## Page JEU EN RÉSEAU LOCAL (salon, rejoindre, lancer) : scripts/ui/net_page.gd
const NetPage := preload("res://scripts/ui/net_page.gd")
const TutorialScript := preload("res://scripts/game/tutorial.gd")

## Liste des commandes affichée à droite, selon le schéma choisi et la disposition du clavier.
func _controls_list() -> Array:
	# aide des touches de la pause : toutes les actions remappables (touches 1 et 2), selon l'InputMap
	var KB = preload("res://scripts/core/keybinds.gd")
	var out: Array = []
	for a in KB.ACTIONS:
		if str(a[0]).begins_with("bordure"):
			continue   # réglage du wishbone PRO : seulement dans Réglages > Commandes
		var t: String = KB.keys_text(a[0])
		if t != "":
			out.append([t, a[1]])
	return out

const SCHEMES := [
	["fleches", "Flèches", "Haut et bas : border et choquer. Gauche et droite : tourner la planche."],
	["classique", "Classique", "Haut et bas : abattre et lofer. Gauche et droite : choquer et border."],
]

# [clé, libellé, min, max, pas]
const SLIDERS := [
	["wind_kts", "Vent moyen", 6.0, 40.0, 1.0],
	["wind_from_deg", "Direction du vent", 0.0, 359.0, 1.0],
	["gust_pct", "Rafales", 0.0, 60.0, 1.0],
	["swell_m", "Houle", 0.0, 3.0, 0.1],
	["mouse_sens", "Sensibilité de la souris", 0.05, 1.0, 0.01],
]

var _page: int = Page.NONE
var _back_page: int = Page.MAIN
var _s := 1.0
var _built_h := -1.0

var _main_box: Control
var _pause_box: Control
var _settings_box: Control
var _controls_box: Control
var _modes_box: Control      # page MODES = choix du sport (planche à voile, windfoil, wingfoil)
var _sport_box: Control      # page SPORT = course, free et waves du sport choisi
var _party_box: Control      # page PARTY = SOLO / MULTI puis LOCAL / EN LIGNE (jouer_a, 20 déc.)
var _maps_box: Control
var _shop_box: Control     # page SURF SHOP (surf_shop.gd)
var _custom_box: Control   # page CUSTOM (custom_page.gd : voile, rider)
var _map_cards: Array = []
var _races_box: Control
var _free_box: Control
var _tuto_box: Control
var _weight_box: Control
var _records_box: Control      # page DÉFIS ET RECORDS (records_page.gd)
var _net_box: Control          # page RÉSEAU LOCAL (net_page.gd)
var _pause_daily: Control      # FINS et prévisions WindProphet à droite de la pause
var _pause_blur: ColorRect     # jeu flouté derrière la pause
## remi 20 déc. : texture légère (lignes de la carte marine en blanc) en fond des menus
const CHART_TEX := "res://assets/ui/chart_tex.png"
const CHART_ALPHA := 0.06
## setup_bg_a : fond du SURF SHOP (shop_bg) derrière les pages de setup. false = ancien fond (carte + flou).
const SETUP_BG_ON := false
## home_mosaic_a : la page CUSTOM montre la mer de l'accueil nette (ni flou ni carte), avec un léger voile. false = flou de la pause.
const CUSTOM_SEA := false
## home_blue_a : la page CUSTOM prend le fond bleu dégradé + texture carte comme l'accueil (rider et planche devant). false = flou de la pause.
const CUSTOM_BLUE := true
## home_blue_a : TOUTES les pages (menus, setup, pause, MY RACK) = fond bleu dégradé + texture carte, plus de scène 3D floue.
## Un seul réglage de retour : false = flou de la scène derrière (fond_flou_a). Le SURF SHOP garde son illustration par-dessus.
## Exception (remi 25 déc.) : la pause, et les Réglages ouverts depuis la pause, laissent voir le jeu flouté (_over_game).
const ALL_BLUE := true
const SetupBg := preload("res://scripts/ui/setup_bg.gd")
const BackArrow := preload("res://scripts/ui/back_arrow.gd")
## Pages qui prennent ce fond (SHOP le dessine lui-même, CUSTOM attend l'image de remi).
const SETUP_BG_PAGES := [Page.SETTINGS, Page.MODES, Page.RACES, Page.FREE, Page.RECORDS, Page.TUTO, Page.MAPS, Page.WEIGHT, Page.SPORT, Page.NET, Page.PARTY]
var _setup_bg: Control
var _home_blue: TextureRect
var _chart_bg: TextureRect
var _shop_back: Button         # RETOUR fixe en bas à gauche du SURF SHOP
var _pause_fins: Control
var _pause_fc: Control
var race_format := "downwind"
## Survit au rechargement de la scène (changement de map) : format et map de course choisis,
## page d'où l'on a lancé une session (RETOUR de Matériel y ramène).
static var race_fmt := "downwind"
static var sport := "windsurf"             # sport choisi : windsurf | windfoil | wingfoil (lu par main.gd)
static var race_map := Terrain.DEFAULT_MAP   # id de map ("shuffle" = au hasard parmi les maps jouables)
var launch_from: int = Page.SPORT
var _quit_btn: Button
var _cards: Array = []
var _sliders: Dictionary = {}       # clé -> HSlider
var _values: Dictionary = {}        # clé -> Label
var _chip: ColorRect
var _dragging: Dictionary = {}
var _meteo_ob: OptionButton
var _meteo_auto: CheckButton
var _fps_cb: CheckButton
var _music_cb: CheckButton
var _sound_cb: CheckButton

func _ready() -> void:
	race_format = race_fmt
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	resized.connect(_on_resized)
	get_viewport().size_changed.connect(_on_viewport_changed)
	var st := UITheme.settings()
	if st != null and st.has_signal("changed"):
		st.connect("changed", _on_setting_changed)
	# remi 22 déc. : au lancement main.gd construit le menu par étapes (await _build(step)) pour que
	# l'écran de chargement avance au lieu de rester figé 1 s+ ; sinon construction immédiate
	if not defer_build:
		_build()

## true : _ready ne construit pas, l'appelant attend _build(step) (voir main._build).
var defer_build := false
var _building := false

# --- API (contrat) -------------------------------------------------------

func show_main() -> void:
	_show(Page.MAIN)

func show_pause() -> void:
	UI_SFX.play("open")
	if _pause_tag != null:
		_pause_tag.text = _session_name().to_upper()
	_refresh_pause_daily()
	# pendant le tutoriel : la sortie s'appelle « Quitter le tutoriel » (retour à l'accueil)
	if _quit_btn != null:
		var m := _main()
		var tu: Object = m.get("tuto") if m != null else null
		_quit_btn.text = ("QUITTER LE TUTORIEL" if (tu != null and tu.get("active")) else "RETOUR AU MENU")
	_show(Page.PAUSE)

var _pause_tag: Label

## Nom de la session en cours, affiché au-dessus de PAUSE (format de course, discipline, défi).
func _session_name() -> String:
	var m := _main()
	if m == null:
		return Terrain.map_name().to_upper()
	if m.get("storm"):
		return "STORM CHALLENGE"
	var tu: Object = m.get("tuto")
	if tu != null and tu.get("active"):
		return "TUTORIEL"
	var d: Object = m.get("disc")
	if d != null and d.has_method("is_active") and d.call("is_active"):
		return str(Disciplines.TITLES.get(str(d.get("id")), "")).to_upper()
	if str(m.get("mode")) == "race":
		for r in RACES:
			if r[0] == race_format:
				return "RACE  ·  " + str(r[1])
		return "RACE"
	return Terrain.map_name().to_upper()

func hide_all() -> void:
	_page = Page.NONE
	visible = false

func is_open() -> bool:
	return visible

# --- Construction -----------------------------------------------------------

## L'échelle suit la taille réelle de la fenêtre (plein écran <-> fenêtre, ratio quelconque) :
## on reconstruit dès que le facteur calculé sur le viewport ne correspond plus à celui de la mise en page.
func _on_viewport_changed() -> void:
	if _building:
		return
	if is_inside_tree() and absf(UITheme.ui_scale(self) - _s) > 0.01:
		_build.call_deferred()
		_apply_page.call_deferred()


func _on_resized() -> void:
	if _building:
		return
	if (absf(size.y - _built_h) > 1.0 or absf(UITheme.ui_scale(self) - _s) > 0.01) and is_inside_tree():
		_build()
		_apply_page()

## step : Callable(progress, texte) coroutine optionnel, attendu entre les groupes de pages (chargement).
func _build(step: Callable = Callable()) -> void:
	_building = true
	_custom_built = false
	for c in get_children():
		c.queue_free()
	_sliders.clear()
	_values.clear()
	_s = UITheme.ui_scale(self)
	_built_h = size.y
	theme = UITheme.make(_s)
	# boutons sans bordure, dégradé léger, principal / focus en bleu électrique
	SetupPanel.style_buttons(theme, _s, ["BigButton", "AccentButton"])
	SetupPanel.style_sliders(theme, _s)

	_main_box = _make_main()
	if step.is_valid():
		await step.call(0.915, "Menus")
	_pause_box = _make_pause()
	_settings_box = _make_settings()
	if step.is_valid():
		await step.call(0.93, "Réglages")
	_controls_box = _make_controls()
	_modes_box = _make_modes()
	_sport_box = _make_sport()
	if step.is_valid():
		await step.call(0.94, "Sports et courses")
	_party_box = _make_party()
	_races_box = _make_races()
	if step.is_valid():
		await step.call(0.95, "Sports et courses")
	_free_box = _make_free()
	_maps_box = _make_maps()
	_tuto_box = _make_tuto()
	_weight_box = _make_weight()
	_records_box = RecordsPage.new()
	_records_box.back.connect(func() -> void: _show(Page.MAIN))
	_pause_daily = _make_pause_daily()
	_net_box = NetPage.new()
	_net_box.back.connect(func() -> void: _show(Page.MAIN))
	_custom_box = CustomPage.new()
	_custom_box.connect("back", _custom_back)
	_shop_box = SurfShop.new()
	_shop_box.connect("back", func() -> void: _show(Page.MAIN))
	_pause_blur = make_blur()
	add_child(_pause_blur)
	_pause_blur.visible = false
	# setup_bg_a : même fond que le SURF SHOP sur les pages de setup (CUSTOM garde son fond actuel)
	if SETUP_BG_ON:
		_setup_bg = SetupBg.new()
		_setup_bg.visible = false
		add_child(_setup_bg)
	# home_blue_a : fond bleu dégradé de l'accueil (sans scène 3D), sous la texture carte
	_home_blue = TextureRect.new()
	_home_blue.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_blue.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_home_blue.stretch_mode = TextureRect.STRETCH_SCALE
	_home_blue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0.2, 0.34, 0.54), Color(0.07, 0.16, 0.32), Color(0.03, 0.08, 0.19)])
	gr.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.4, 0.5)
	gt.fill_to = Vector2(1.0, 1.0)
	gt.width = 512
	gt.height = 288
	_home_blue.texture = gt
	_home_blue.visible = false
	add_child(_home_blue)
	_chart_bg = TextureRect.new()
	_chart_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chart_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_chart_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_chart_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chart_bg.modulate = Color(1, 1, 1, CHART_ALPHA)
	if ResourceLoader.exists(CHART_TEX):
		_chart_bg.texture = load(CHART_TEX)
	_chart_bg.visible = false
	add_child(_chart_bg)
	for b in [_main_box, _pause_box, _settings_box, _controls_box, _modes_box, _sport_box, _party_box, _races_box, _free_box, _records_box, _pause_daily, _tuto_box, _maps_box, _weight_box, _custom_box, _shop_box, _net_box]:
		add_child(b)
		b.visible = false
	_records_box.build(_s)
	_net_box.build(self, _s)
	# la page CUSTOM (aperçus 3D, ~0,5 s au conteneur, ~2 s sur le PC) se construit à la 1re ouverture
	# (_ensure_custom), sous la transition de page, et non au chargement
	_shop_box.call("build", _s)
	# les pages construites après add_child gardent une taille nulle si on ne recale pas les marges
	_shop_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# tous les boutons en MAJUSCULES, gras
	SetupPanel.upper_buttons(self)
	queue_redraw()
	_building = false
	if _page == Page.CUSTOM:
		_ensure_custom()

var _custom_built := false

func _ensure_custom() -> void:
	if _custom_built or _custom_box == null:
		return
	_custom_built = true
	_custom_box.call("build", _s)
	_custom_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SetupPanel.upper_buttons(_custom_box)

func _p(v: float) -> float:
	return v * _s

func _left_column(width: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.anchor_left = 0.0
	v.anchor_right = 0.0
	v.anchor_top = 0.5
	v.anchor_bottom = 0.5
	v.offset_left = _p(110)
	v.offset_right = _p(110) + width
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.offset_top = -_p(300)
	v.offset_bottom = _p(300)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(12)))
	return v

func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	return l

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, _p(h))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _rule(w: float, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(_p(w), maxf(1.0, _p(2)))
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _button(text: String, cb: Callable, variation: String = "BigButton") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(_p(340), _p(54))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(cb)
	return b

func _make_main() -> Control:
	# Accueil (remi 12 déc.) : planchiste au centre (scène 3D main._menu_scene), logo en haut à
	# gauche, FINS en haut à droite, défis du jour, JOUER en bas à droite. Voir home_screen.gd.
	return HomeScreen.new().build(self, _s)

## Les sports (remi 16 déc.) : Jouer -> sport (planche à voile, windfoil, wingfoil) -> course, free
## ou waves de ce sport. Plus de STORM CHALLENGE dans le menu (le code du mode reste dans main.gd).
## [id, titre, description, aperçu]
const SPORTS := [
	["windsurf", "WINDSURF", "Voile et wishbone, planche à dérive : course, balade libre ou vagues.", "res://assets/ui/preview_sport_windsurf.jpg"],
	["windfoil", "WINDFOIL", "Voile sur une planche de foil BABOU SKYFISH : décollez et volez au-dessus de l'eau.", "res://assets/ui/preview_foil.jpg"],
	["wingfoil", "WINGFOIL", "Wing à main SHOTSAIL et planche de foil BABOU SKYWING : mêmes commandes que le windfoil, plus les figures à la wing.", "res://assets/ui/preview_sport_wing.jpg"],
]
## Les trois modes de chaque sport : [action, titre, description, aperçu, sous-titre].
## action : "races" (page des courses), "free" (map puis météo), "disc:wave" (manche de vagues).
const MODE_TEXT := {
	"races": "Des bouées, un chrono et des adversaires : visez le podium et les FINS.",
	"free": "Aucune bouée, aucun chrono : une météo à choisir et la mer pour vous.",
	"disc:wave": "Cinq minutes dans les vagues : sauts, figures et meilleure vague notés.",
	"disc:tidebull": "Tempête et grosses bouées : sauts et figures dans la zone, médailles à la clé.",
}
const SPORT_MODES := {
	"windsurf": [
		["races", "RACE", "Downwind Slalom, Figure 8 Slalom ou Speed en ligne droite, contre les autres planchistes.", "res://assets/ui/preview_race.jpg", "Bretagne"],
		["free", "FREE", "Balade libre, sans chrono ni bouées. Choisissez la météo.", "res://assets/ui/preview_free.jpg", "Bretagne"],
		["disc:wave", "WAVES", "Manche de 5 min dans les vagues : meilleures vagues, meilleur saut et meilleure figure.", "res://assets/ui/preview_wave.jpg", "Bretagne"],
		["disc:tidebull", "TIDE BULL", "TIDE BULL CHALLENGE : 4 min de tempête dans la zone des bouées géantes, sauts, figures et BULL PASS.", "res://assets/ui/preview_tidebull.jpg", "Bretagne"],
	],
	"windfoil": [
		["races", "RACE", "Foil Race : longs bords au travers, plus serrés au vent, un jibe en vol à chaque bouée.", "res://assets/ui/preview_race_foil.jpg", "Bretagne"],
		["free", "FREE", "Balade libre en windfoil, sans chrono ni bouées. Choisissez la météo.", "res://assets/ui/preview_free_foil.jpg", "Bretagne"],
		["disc:wave", "WAVES", "Manche de 5 min dans les vagues, en foil : meilleures vagues, meilleur saut et meilleure figure.", "res://assets/ui/preview_wave_foil.jpg", "Bretagne"],
	],
	"wingfoil": [
		["races", "RACE", "Foil Race en wing, contre les planchistes en windfoil : longs bords et un jibe en vol à chaque bouée.", "res://assets/ui/preview_vide.jpg", "Bretagne"],
		["free", "FREE", "Balade libre en wing, sans chrono ni bouées. Choisissez la météo.", "res://assets/ui/preview_wing.jpg", "Bretagne"],
		["disc:wave", "WAVES", "Manche de 5 min dans les vagues, en wing : meilleures vagues, meilleur saut et meilleure figure.", "res://assets/ui/preview_wave_wing.jpg", "Bretagne"],
	],
}
## Map imposée des modes sans choix de map.
## Espace entre vignettes (remi 17 déc. : resserré), identique sur les pages sport et mode.
const CARD_GAP := 6.0
const FIXED_MAP := Terrain.DEFAULT_MAP
## Formats de course : [format, titre, schéma, description].
## remi 12 déc. : régate classique retirée du menu (le code du format reste dans race.gd).
const RACES := [
	["downwind", "DOWNWIND SLALOM", "downwind", "Bouées en zigzag qui descendent sous le vent : un jibe à chaque bouée, au planing."],
	["fig8", "FIGURE 8 SLALOM", "fig8", "Deux bouées en travers du vent : deux tours en huit, un jibe autour de chacune."],
	["foil", "FOIL RACE", "foil", "Tout le monde en windfoil : longs bords au travers, plus serrés au vent, un jibe en vol à chaque bouée."],
	["speed", "SPEED", "speed", "Ligne droite de 500 m sur eau plate, au largue : vitesse moyenne, pointe et records."],
]

## Choix du format de course : mêmes vignettes, schéma du parcours dessiné sur l'aperçu.
## remi 13 déc. : page refaite, plus soignée. Vignettes moins hautes, réglages de la course
## rangés dans une grille 2 x 2 de la largeur des vignettes (joueurs, type, adversaires, map),
## chaque réglage = une rangée de cases parallélogrammes de même largeur.
func _make_races() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.offset_top = _p(48)
	v.offset_bottom = -_p(48)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(8)))
	root.add_child(v)
	_race_tag = _page_head(root, "Race", "CHOISIR UN FORMAT")
	_race_head = (_race_tag.get_parent() as VBoxContainer).get_child(1) as Label
	_race_sub = _label("")
	_race_sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	_race_sub.visible = false
	v.add_child(_race_sub)
	v.add_child(_spacer(10))
	# deux étapes (remi 13 déc.) : 1) choix du format (vignettes), 2) les vignettes se
	# masquent et on règle la course (joueurs, type, IA, niveau, map) avant de lancer.
	_race_step1 = VBoxContainer.new()
	_race_step1.add_theme_constant_override("separation", roundi(_p(8)))
	v.add_child(_race_step1)
	_race_step2 = VBoxContainer.new()
	_race_step2.add_theme_constant_override("separation", roundi(_p(8)))
	_race_step2.visible = false
	v.add_child(_race_step2)
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var gap := _p(18)
	var ch := minf(_p(520), vp.y * 0.5)
	var cw := minf(ch * 1.0, (vp.x - _p(220) - gap * float(RACES.size() - 1)) / float(RACES.size()))
	var width := cw * float(RACES.size()) + gap * float(RACES.size() - 1)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(gap))
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_race_step1.add_child(row)
	_race_cards.clear()
	_race_card_ids.clear()
	for r in RACES:
		var c := ModeCard.new()
		c.title = r[1]
		c.subtitle = "Race"
		c.detail = r[3]
		c.diagram = r[2]
		var pv := "res://assets/ui/preview_speed.jpg" if r[0] == "speed" else "res://assets/ui/preview_race.jpg"
		if r[0] == "foil" and ResourceLoader.exists("res://assets/ui/preview_race_foil.jpg"):
			pv = "res://assets/ui/preview_race_foil.jpg"
		if ResourceLoader.exists(pv):
			c.preview = load(pv)
		c.custom_minimum_size = Vector2(cw, ch)
		c.chosen.connect(_race_pick_format.bind(str(r[0])))
		row.add_child(c)
		_race_cards.append(c)
		_race_card_ids.append(str(r[0]))
	var w2 := VBoxContainer.new()
	w2.add_theme_constant_override("separation", roundi(_p(8)))
	w2.custom_minimum_size = Vector2(width, 0)
	w2.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_race_step2.add_child(w2)
	# réglages de la course (remi 13 déc.) : tuiles dessinées plutôt que des boutons identiques.
	# Rangée 1 : joueurs (silhouettes, écran coupé), type (drapeau / fantôme), nombre d'IA
	# (petites voiles). Rangée 2 : niveau (jauge en escalier), map (vignettes de la map).
	var sp = preload("res://scripts/game/split_screen.gd")
	var gp = preload("res://scripts/game/progress.gd")
	gp._ensure()
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", roundi(gap * 1.6))
	r1.custom_minimum_size = Vector2(width, 0)
	r1.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	w2.add_child(r1)
	var th1 := _p(100)
	# etapes_b : joueurs choisis dans TYPE DE PARTIE (SOLO / MULTI LOCAL)
	_tile_group(r1, "Type de course", "type", [[false, "Normale", "Contre les IA"], [true, "Fantôme", "Votre meilleur temps"]],
		bool(gp.ghost_on), func(x) -> void: gp.set_ghost_on(bool(x)), 2.0, th1)
	_tile_group(r1, "Nombre d'adversaires", "count", [[5, "5", ""], [7, "7", ""], [9, "9", ""]],
		int(UITheme.qget("ai_n", 5)), func(x) -> void: UITheme.sset("ai_n", int(x)), 2.6, th1)
	w2.add_child(_spacer(10))
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", roundi(gap * 1.6))
	r2.custom_minimum_size = Vector2(width, 0)
	r2.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	w2.add_child(r2)
	var lv_opts: Array = []
	for o in OPPONENTS:
		lv_opts.append([o[0], o[1], ""])
	_tile_group(r2, "Niveau des adversaires", "level", lv_opts,
		int(UITheme.qget("ai_race", 2)), func(x) -> void: UITheme.sset("ai_race", int(x)), 4.0, _p(100))
	# remi 16 déc. : une seule map jouable (Port Gwen) -> plus de Shuffle ; Hookoka et Dakala
	# restent affichées, grisées avec un cadenas (futures extensions)
	if not Terrain.is_playable(race_map):
		race_map = Terrain.DEFAULT_MAP
	# remi 17 déc. : une seule map jouable -> plus de choix de map, Port Gwen par défaut
	var n_play := 0
	for m in MAPS:
		if Terrain.is_playable(str(m[0])):
			n_play += 1
	if n_play > 1:
		var map_opts: Array = []
		map_opts.append(["shuffle", "Shuffle", "Map au hasard"])
		for m in MAPS:
			map_opts.append([str(m[0]), str(m[1]), "Prochaine extension" if Terrain.is_locked(str(m[0])) else ""])
		var mg := _tile_group(r2, "Map", "map", map_opts, race_map, func(x) -> void: race_map = str(x), 6.0, _p(100))
		for t in mg:
			var id := str((t as _OptTile).val)
			if Terrain.is_locked(id):
				(t as _OptTile).locked = true
				(t as _OptTile).disabled = true
				(t as _OptTile).focus_mode = Control.FOCUS_NONE
				(t as _OptTile).mouse_default_cursor_shape = Control.CURSOR_ARROW
			var paths: Array = []
			for m in MAPS:
				if id == "shuffle" or id == str(m[0]):
					paths.append(str(m[3]))
			for pth in paths:
				if ResourceLoader.exists(pth):
					(t as _OptTile).texs.append(load(pth))
	w2.add_child(_spacer(24))
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", roundi(_p(14)))
	acts.alignment = BoxContainer.ALIGNMENT_END
	w2.add_child(acts)
	_race_go = _button("Lancer", func() -> void: _start_race_format(_race_fmt_pick), "AccentButton")
	_race_go.custom_minimum_size.x = _p(320)
	acts.add_child(_race_go)
	BackArrow.attach(root, _s, _race_back)
	return root

var _race_head: Label
var _race_tag: Label
var _race_sub: Label
var _race_step1: VBoxContainer
var _race_step2: VBoxContainer
var _race_go: Button
var _race_fmt_pick := ""

## Vignette de format choisie : passe à l'étape des réglages.
func _race_pick_format(fmt: String) -> void:
	ScreenTransition.run(_race_set_step.bind(fmt), {"light": true})

## RETOUR. Étape 1 : page du sport. Étape 2 : planche à voile = retour au choix du format ; windfoil et wingfoil n'ont
## qu'une course (Foil Race), retour à la page du sport.
func _race_back() -> void:
	if sport == "windsurf" and _race_fmt_pick != "":
		_race_set_step("")
	else:
		_show(Page.SPORT)

## Planche à voile : Downwind, Figure 8 et Speed (le Foil Race est celui du windfoil et du wingfoil).
func _race_apply_sport() -> void:
	for i in _race_cards.size():
		(_race_cards[i] as Control).visible = sport == "windsurf" and str(_race_card_ids[i]) != "foil"

## "" = étape 1 (choix du format), sinon étape 2 (réglages du format fmt).
func _race_set_step(fmt: String) -> void:
	if _race_step1 == null:
		return
	_race_fmt_pick = fmt
	if _race_tag != null:
		_race_tag.text = _flow_tag("Race")
	_race_step1.visible = fmt == ""
	_race_step2.visible = fmt != ""
	_race_sub.visible = fmt != ""
	if fmt == "":
		_race_head.text = "CHOISIR UN FORMAT"
		ScreenTransition.stagger(_race_step1.get_children())
		return
	for r in RACES:
		if str(r[0]) == fmt:
			_race_head.text = str(r[1]).to_upper()
			_race_sub.text = str(r[3])
	ScreenTransition.stagger(_race_step2.get_children())
	if _race_go != null:
		_race_go.grab_focus()

var _race_cards: Array = []
var _race_card_ids: Array = []

## Thème blanc des Réglages (cases, curseurs), pour les options posées sur les pages du menu.
func _opt_theme() -> Theme:
	var th := UITheme.make(_s)
	SetupPanel._whiten(th, _s)
	_whiten_menu(th, _s)
	return th

## Un réglage de course : titre en petites capitales + rangée de cases à bascule de même
## largeur. opts = [[valeur, libellé], ...] ; pick reçoit la valeur choisie.
func _seg_row(parent: Container, title: String, opts: Array, cur, pick: Callable, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(_p(6)))
	box.custom_minimum_size = Vector2(width, 0)
	box.add_child(_label(title.to_upper(), "CapsLabel"))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	for o in opts:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = str(o[1]).to_upper()
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(46))
		b.set_pressed_no_signal(cur == o[0])
		var val = o[0]
		b.pressed.connect(func() -> void: pick.call(val))
		_white_toggle(b)
		sh.add_child(b)
	box.add_child(sh)
	parent.add_child(box)
	return box

## Un groupe de tuiles dessinées (page des courses) : titre en petites capitales + rangée de
## _OptTile à bascule. opts = [[valeur, libellé, sous-titre], ...]. Renvoie les tuiles.
func _tile_group(row: HBoxContainer, title: String, kind: String, opts: Array, cur, pick: Callable, ratio: float, h: float) -> Array:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(_p(6)))
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = ratio
	box.add_child(_label(title.to_upper(), "CapsLabel"))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", roundi(_p(8)))
	box.add_child(sh)
	var grp := ButtonGroup.new()
	var out: Array = []
	for o in opts:
		var t := _OptTile.new()
		t.kind = kind
		t.val = o[0]
		t.label = str(o[1])
		t.sub = str(o[2]) if o.size() > 2 else ""
		t.sc = _s
		t.toggle_mode = true
		t.button_group = grp
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.custom_minimum_size = Vector2(0, h)
		t.set_pressed_no_signal(cur == o[0])
		var val = o[0]
		t.pressed.connect(func() -> void: pick.call(val))
		sh.add_child(t)
		out.append(t)
	row.add_child(box)
	return out

const OPPONENTS := [[0, "Aucun"], [1, "Facile"], [2, "Moyen"], [3, "Difficile"]]

## Nombre de joueurs (FREE) : 1, ou 2 en écran partagé coupé verticalement
## (scripts/game/split_screen.gd, choix gardé pour la session dans SplitScreen.want).
func _players_row(v: VBoxContainer, width: float) -> void:
	var sp = preload("res://scripts/game/split_screen.gd")
	var holder := HBoxContainer.new()
	holder.theme = _opt_theme()
	v.add_child(holder)
	# duo (remi 13 déc.) : J1 en ZQSD, J2 aux flèches sur le même clavier ; une manette
	# branchée seule va au joueur choisi ici (avec deux manettes, une chacun)
	var pads := HBoxContainer.new()
	pads.theme = _opt_theme()
	pads.visible = bool(sp.want)
	_seg_row(holder, "Joueurs", [[false, "1 joueur"], [true, "2 joueurs · écran partagé"]], bool(sp.want),
		func(x) -> void:
			sp.want = bool(x)
			pads.visible = bool(x), minf(width, _p(760)))
	v.add_child(pads)
	_seg_row(pads, "Manette", [[1, "J1 (ZQSD)"], [2, "J2 (Flèches)"]], int(sp.pad_to),
		func(x) -> void: sp.pad_to = int(x), minf(width, _p(760)))

## LIBRE (remi 22h05) : choix de la météo avant de partir. « Aléatoire » = tirage 18-30 nds.
func _make_free() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(10)))
	root.add_child(v)
	_free_tag = _page_head(root, "Free", "CONDITIONS")
	v.add_child(_spacer(18))
	# remi 12 déc. : tuiles visuelles (gros chiffre du vent, couleur du vent, mer et rafales)
	# au lieu d'étiquettes de texte
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var cols := 5
	var gap := _p(14)
	var tw := minf(_p(270), (vp.x - _p(220) - gap * float(cols - 1)) / float(cols))
	var grid := GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", roundi(gap))
	grid.add_theme_constant_override("v_separation", roundi(gap))
	grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(grid)
	var grp := ButtonGroup.new()
	var custom := bool(UITheme.sget("meteo_custom", false))
	var cur := int(UITheme.sget("meteo", 4))
	var levels := UITheme.weather_levels()
	for i in range(-1, levels.size()):
		var t := _MeteoTile.new()
		t.lv = {} if i < 0 else levels[i]
		t.sc = _s
		t.toggle_mode = true
		t.button_group = grp
		t.custom_minimum_size = Vector2(tw, tw * 0.6)
		t.set_pressed_no_signal((i < 0 and not custom) or (custom and i == cur))
		var lv := i
		t.pressed.connect(func() -> void:
			if lv < 0:
				UITheme.sset("meteo_custom", false)
			else:
				UITheme.sset("meteo_custom", true)
				UITheme.sset("meteo", lv))
		grid.add_child(t)
	if Terrain.is_bretagne():
		var dep := HBoxContainer.new()
		dep.custom_minimum_size.x = _p(760)
		dep.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(_spacer(14))
		v.add_child(dep)
		var dopts: Array = []
		for d in Terrain.PG_BRETAGNE.DEPARTS:
			dopts.append([d[0], d[1], ""])
		_tile_group(dep, "Départ", "depart", dopts, Terrain.PG_BRETAGNE.depart, func(x) -> void: Terrain.PG_BRETAGNE.depart = str(x), 1.0, _p(70))
	v.add_child(_spacer(28))   # etapes_b : joueurs choisis dans TYPE DE PARTIE
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", roundi(_p(10)))
	acts.add_child(_button("Suivant : matériel", _emit.bind("start_free"), "AccentButton"))
	v.add_child(acts)
	BackArrow.attach(root, _s, func() -> void: _show(Page.SPORT))
	return root

func _start_race_format(fmt: String) -> void:
	race_format = fmt
	race_fmt = fmt
	var id := race_map
	if id == "shuffle" or not Terrain.is_playable(id):
		var ids: Array = []
		for m in MAPS:
			if Terrain.is_playable(str(m[0])):
				ids.append(str(m[0]))
		id = str(ids[randi() % ids.size()]) if not ids.is_empty() else Terrain.DEFAULT_MAP
	_launch_on("disc:speed" if fmt == "speed" else "start_race", id)

## Dernière session lancée (CONTINUER sur l'accueil) : signal, map, sport, format de course.
const LAST_FILE := "user://last_session.cfg"

static func last_session() -> Dictionary:
	var cf := ConfigFile.new()
	if cf.load(LAST_FILE) != OK:
		return {}
	var sig := str(cf.get_value("last", "sig", ""))
	if sig == "":
		return {}
	var lm := str(cf.get_value("last", "map", Terrain.DEFAULT_MAP))
	if not Terrain.is_playable(lm):   # dernière session sur une map retirée
		lm = Terrain.DEFAULT_MAP
	return {"sig": sig, "map": lm,
		"sport": str(cf.get_value("last", "sport", "windsurf")), "fmt": str(cf.get_value("last", "fmt", "downwind"))}

func _remember(sig: String, map_id: String) -> void:
	var cf := ConfigFile.new()
	cf.set_value("last", "sig", sig)
	cf.set_value("last", "map", map_id)
	cf.set_value("last", "sport", sport)
	cf.set_value("last", "fmt", race_fmt)
	cf.save(LAST_FILE)

## Texte sous CONTINUER : sport · map de la dernière session.
static func last_label() -> String:
	var d := last_session()
	if d.is_empty():
		return ""
	var sp := str(d.sport).to_upper()
	for e in SPORTS:
		if str(e[0]) == str(d.sport):
			sp = str(e[1])
	var mp := str(d.map).to_upper()
	for e in MAPS:
		if str(e[0]) == str(d.map):
			mp = str(e[1])
	return sp + " · " + mp

## CONTINUER : relance la dernière session (même sport, mode et map) en un clic.
func _continue_last() -> void:
	var d := last_session()
	if d.is_empty():
		_open_modes()
		return
	sport = str(d.sport)
	race_fmt = str(d.fmt)
	race_format = race_fmt
	_launch_on(str(d.sig), str(d.map))

## PRÉVISION : la carte météo du spot (vent, nœuds, prévisions WindProphet).
func _open_forecast_home() -> void:
	_emit("open_forecast")

## Lance une session sur une map : tout de suite si c'est la map chargée, sinon la map est
## rechargée puis la session part (Terrain.pending_page = "launch:<signal>").
func _launch_on(sig: String, map_id: String) -> void:
	if not Terrain.is_playable(map_id):
		map_id = Terrain.DEFAULT_MAP
	_remember(sig, map_id)
	launch_from = Page.RACES if (sig == "start_race" or sig == "disc:speed") else Page.SPORT
	var m := _main()
	if map_id == Terrain.map_id or m == null or not m.has_method("switch_map"):
		_emit(sig)
		return
	m.call("switch_map", map_id, "launch:" + sig)

## Choix du sport : trois grandes vignettes en parallélogrammes penchés, planche à voile,
## windfoil puis wingfoil (remi 16 déc.). Le sport choisi est gardé dans GameMenu.sport.
func _make_modes() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(8)))
	root.add_child(v)
	_page_head(root, "Jouer", "CHOISIR UN SPORT")
	v.add_child(_spacer(8))
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var ch := minf(_p(440), vp.y * 0.4)
	var cw := minf(ch * 1.05, (vp.x - _p(220) - _p(CARD_GAP) * float(SPORTS.size() - 1)) / float(SPORTS.size()))
	_cards.clear()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(CARD_GAP)))
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	for sp in SPORTS:
		var c := ModeCard.new()
		c.title = sp[1]
		c.detail = ""      # remi 17 déc. : plus de description sous les sports
		c.title_pad = 16.0
		var pv := str(sp[3])
		if not ResourceLoader.exists(pv):
			pv = "res://assets/ui/preview_race.jpg"
		if ResourceLoader.exists(pv):
			c.preview = load(pv)
		c.custom_minimum_size = Vector2(cw, ch)
		c.chosen.connect(_pick_sport.bind(str(sp[0])))
		row.add_child(c)
		_cards.append(c)
	BackArrow.attach(root, _s, func() -> void: _show(Page.MAIN))
	return root

## Accueil : choisit le sport sans quitter la page (la carte s'allume), JOUER ouvre ses modes.
func _select_sport(id: String) -> void:
	sport = id
	_sport_refresh()
	if _main_box != null and _main_box.has_method("_refresh_sport_cards"):
		_main_box.call("_refresh_sport_cards")

## Accueil et MY RACK : SURF SHOP (page à part de CUSTOM).
func _open_shop() -> void:
	_show(Page.SHOP)

## Accueil : MATÉRIEL (équipement du joueur), on revient sur l'accueil en validant.
func _open_home_setup() -> void:
	var hm := _main()
	if hm != null:
		hm.set("_setup_home", true)
	_emit("open_setup")

## Accueil : RÉSEAU = jeu en réseau local (salon).
func _open_net() -> void:
	_show(Page.NET)

## Accueil : DÉFIS = défis du jour et records.
func _open_records() -> void:
	_show(Page.RECORDS)

func _pick_sport(id: String) -> void:
	sport = id
	_sport_refresh()
	_party_step = ""
	_party_refresh()
	_show(Page.PARTY)

## Page d'un sport : RACE, FREE et WAVES (les mêmes trois modes pour chaque sport).
func _make_sport() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(8)))
	root.add_child(v)
	_sport_tag = _page_head(root, "", "CHOISIR UN MODE")
	v.add_child(_spacer(8))
	_sport_row = HBoxContainer.new()
	_sport_row.add_theme_constant_override("separation", roundi(_p(CARD_GAP)))
	_sport_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_sport_row)
	BackArrow.attach(root, _s, func() -> void: _show(Page.PARTY))
	_sport_refresh()
	return root

var _sport_tag: Label
var _sport_row: HBoxContainer

## Reconstruit les trois vignettes pour le sport en cours.
func _sport_refresh() -> void:
	if _sport_row == null:
		return
	for c in _sport_row.get_children():
		_sport_row.remove_child(c)
		c.queue_free()
	var title := "WINDSURF"
	for sp in SPORTS:
		if str(sp[0]) == sport:
			title = str(sp[1])
	_sport_tag.text = title + ("  /  MULTI LOCAL" if preload("res://scripts/game/split_screen.gd").want else "  /  SOLO")
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var ch := minf(_p(440), vp.y * 0.4)
	var modes: Array = SPORT_MODES.get(sport, SPORT_MODES["windsurf"])
	# remi 17 déc. : trois vignettes de la même largeur que la page des sports (quatre avec TIDE BULL)
	var ncards := maxi(SPORTS.size(), modes.size())
	var cw := minf(ch * 1.05, (vp.x - _p(220) - _p(CARD_GAP) * float(ncards - 1)) / float(ncards))
	_map_sport_cards.clear()
	for m in modes:
		var c := ModeCard.new()
		c.title = m[1]
		c.detail = MODE_TEXT.get(str(m[0]), m[2])    # plus de ligne « map », textes de même longueur
		var pv := str(m[3])
		if not ResourceLoader.exists(pv):
			pv = "res://assets/ui/preview_race.jpg"
		if ResourceLoader.exists(pv):
			c.preview = load(pv)
		c.custom_minimum_size = Vector2(cw, ch)
		match str(m[0]):
			"races":
				c.chosen.connect(func() -> void: _show(Page.RACES))
			"free":
				# 23 déc. (remi) : une seule map, on passe directement à la météo
				c.chosen.connect(_pick_map.bind(Terrain.DEFAULT_MAP))
			_:
				c.chosen.connect(_launch_on.bind(str(m[0]), "bretagne" if str(m[0]) == "disc:tidebull" else FIXED_MAP))
		_sport_row.add_child(c)
		_map_sport_cards.append(c)

var _map_sport_cards: Array = []

## jouer_a (20 déc., maquettes validées) : petit en-tête en haut à gauche des pages du parcours
## JOUER (sous-titre bleu 20 px + titre 44 px), le contenu reste centré. Rend le sous-titre.
## La flèche RETOUR (BackArrow.attach) se place à gauche du titre.
func _page_head(root: Control, sub: String, title: String) -> Label:
	var h := VBoxContainer.new()
	h.position = Vector2(_p(BackArrow.TITLE_X), _p(50))
	h.add_theme_constant_override("separation", roundi(_p(2)))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := _label(sub.to_upper())
	s.add_theme_font_override("font", UITheme.font_caps(roundi(_p(3))))
	s.add_theme_font_size_override("font_size", roundi(_p(20)))
	s.add_theme_color_override("font_color", UITheme.TURQ)
	h.add_child(s)
	var l := _label(title)
	l.add_theme_font_override("font", UITheme.font_title(roundi(_p(1))))
	l.add_theme_font_size_override("font_size", roundi(_p(44)))
	h.add_child(l)
	root.add_child(h)
	return s

## Type de partie : SOLO / MULTI, puis en MULTI : LOCAL (écran partagé) / EN LIGNE (salons).
var _party_step := ""        # "" = SOLO/MULTI, "multi" = LOCAL/EN LIGNE
var _party_row: HBoxContainer
var _party_cards: Array = []
var _party_tag: Label
var _party_title: Label

const PARTY_CARDS := {
	"": [["solo", "SOLO", "Seul sur l'eau, contre les IA ou ton record.", "res://assets/ui/loading_solo.jpg"],
		["multi", "MULTI", "À deux sur le même écran, ou en ligne avec tes potes.", "res://assets/ui/loading_flotte.jpg"]],
	"multi": [["local", "LOCAL", "Deux joueurs, écran partagé, clavier ou manettes.", "res://assets/ui/loading_duel.jpg"],
		["online", "EN LIGNE", "Rejoins un salon ou crée le tien.", "res://assets/ui/loading_regate.jpg"]],
}

func _make_party() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(8)))
	root.add_child(v)
	_party_tag = _page_head(root, "", "TYPE DE PARTIE")
	_party_title = (_party_tag.get_parent() as VBoxContainer).get_child(1) as Label
	_party_row = HBoxContainer.new()
	_party_row.add_theme_constant_override("separation", roundi(_p(CARD_GAP)))
	_party_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_party_row)
	BackArrow.attach(root, _s, _party_back)
	_party_refresh()
	return root

func _party_refresh() -> void:
	if _party_row == null:
		return
	for c in _party_row.get_children():
		_party_row.remove_child(c)
		c.queue_free()
	var title := "WINDSURF"
	for sp in SPORTS:
		if str(sp[0]) == sport:
			title = str(sp[1])
	_party_tag.text = title if _party_step == "" else title + "  /  MULTI"
	_party_title.text = "TYPE DE PARTIE" if _party_step == "" else "MULTI"
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var ch := minf(_p(440), vp.y * 0.4)
	var cw := minf(ch * 1.05, (vp.x - _p(220) - _p(CARD_GAP) * float(SPORTS.size() - 1)) / float(SPORTS.size()))
	_party_cards.clear()
	for m in PARTY_CARDS[_party_step]:
		var c := ModeCard.new()
		c.title = str(m[1])
		c.detail = str(m[2])
		var pv := str(m[3])
		if not ResourceLoader.exists(pv):
			pv = "res://assets/ui/preview_race.jpg"
		if ResourceLoader.exists(pv):
			c.preview = load(pv)
		c.custom_minimum_size = Vector2(cw, ch)
		c.chosen.connect(_party_pick.bind(str(m[0])))
		_party_row.add_child(c)
		_party_cards.append(c)

func _party_pick(id: String) -> void:
	var sp = preload("res://scripts/game/split_screen.gd")
	match id:
		"solo":
			sp.want = false
			_sport_refresh()
			_show(Page.SPORT)
		"multi":
			_party_step = "multi"
			_party_refresh()
			ScreenTransition.stagger(_party_row.get_children())
		"local":
			sp.want = true
			_sport_refresh()
			_show(Page.SPORT)
		"online":
			_show(Page.NET)

func _party_back() -> void:
	if _party_step != "":
		_party_step = ""
		_party_refresh()
		ScreenTransition.stagger(_party_row.get_children())
	else:
		_show(Page.MODES)

var _free_tag: Label

## Sous-titre des étapes : SPORT / SOLO|MULTI LOCAL / MODE (/ MAP).
func _flow_tag(mode: String, map_name: String = "") -> String:
	var s := "WINDSURF"
	for sp in SPORTS:
		if str(sp[0]) == sport:
			s = str(sp[1])
	var duo: bool = preload("res://scripts/game/split_screen.gd").want
	var out := s + "  /  " + ("MULTI LOCAL" if duo else "SOLO") + "  /  " + mode.to_upper()
	if map_name != "":
		out += "  /  " + map_name.to_upper()
	return out

func _open_modes() -> void:
	# premier lancement : on demande d'abord le poids (une seule fois, ensuite Réglages > Jeu)
	if not Settings.rider_kg_set:
		_show(Page.WEIGHT)
		return
	# puis on propose le tutoriel (une seule fois)
	if not TutorialScript.seen():
		_show(Page.TUTO)
		return
	_show(Page.MODES)   # jouer_a 20 déc. : JOUER > SPORT > SOLO/MULTI > MODE > MAP

## Les maps : [id, titre, description, aperçu].
## remi 16 déc. : Frénétrat (côte normande) retirée du jeu ; Hookoka et Dakala affichées mais
## verrouillées avec un cadenas (Terrain.LOCKED_MAPS, futures extensions) ; Port Gwen en premier.
const MAPS := [
	["bretagne", "BRETAGNE", "Quatre kilomètres et demi de côte : falaises et arches, fort en mer, cinq phares, épave, parc à huîtres, bancs de sable et parcours TIDE BULL.", "res://assets/ui/preview_bretagne.jpg"],
]

func _open_maps() -> void:
	_pick_map(Terrain.DEFAULT_MAP)

## Choix de la map : une grande vignette par map. Changer de map recharge la scène (relief, mer, carte).
func _make_maps() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(8)))
	root.add_child(v)
	var ftag := _label("FREE", "AccentLabel")
	ftag.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	v.add_child(ftag)
	_page_head(root, "Jouer", "CHOISIR UNE MAP")
	v.add_child(_spacer(8))
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var ch := minf(_p(440), vp.y * 0.4)
	var cw := minf(ch * 1.15, (vp.x - _p(220) - _p(18) * (MAPS.size() - 1)) / float(MAPS.size()))
	_map_cards.clear()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(18)))
	v.add_child(row)
	for m in MAPS:
		var c := ModeCard.new()
		c.title = m[1]
		c.subtitle = ""   # remi 12 déc. : plus de texte « map actuelle »
		c.detail = m[2]
		if ResourceLoader.exists(m[3]):
			c.preview = load(m[3])
		c.custom_minimum_size = Vector2(cw, ch)
		if Terrain.is_locked(str(m[0])):
			# cadenas : visible mais pas choisissable (future extension)
			c.locked = true
			c.subtitle = "Prochaine extension"
		else:
			c.chosen.connect(_pick_map.bind(str(m[0])))
		row.add_child(c)
		_map_cards.append(c)
	BackArrow.attach(root, _s, func() -> void: _show(Page.SPORT))
	return root

## FREE : map choisie -> choix de la météo (après rechargement si la map change).
func _pick_map(id: String) -> void:
	if not Terrain.is_playable(id):
		return
	var m := _main()
	launch_from = Page.FREE
	if id == Terrain.map_id or m == null or not m.has_method("switch_map"):
		_show(Page.FREE)
		return
	m.call("switch_map", id, "free")

## Proposition du tutoriel au premier « Jouer » : même colonne sobre que l'accueil.
func _make_tuto() -> Control:
	var v := _left_column(_p(620))
	v.add_child(_label("PREMIÈRE SORTIE ?", "HeaderLabel"))
	v.add_child(_spacer(6))
	var l := _label("Un tutoriel de quelques minutes pour apprendre les bases : waterstart, planing, harnais, jibe, virement et saut. Vous pourrez le relancer depuis l'accueil.")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(_p(560), 0)
	l.modulate = Color(1, 1, 1, 0.85)
	v.add_child(l)
	v.add_child(_spacer(18))
	v.add_child(_button("Lancer le tutoriel", _start_tuto, "AccentButton"))
	v.add_child(_button("Plus tard", func() -> void:
		TutorialScript.mark("declined")
		_pick_sport(sport)))
	return v

## Premier lancement : poids du planchiste (remi 12 déc.). Il compte dans la physique ;
## ensuite il ne se change que dans Réglages > Jeu, section Profil.
func _make_weight() -> Control:
	var v := _left_column(_p(620))
	var th := UITheme.make(_s)
	SetupPanel._whiten(th, _s)
	_whiten_menu(th, _s)
	v.theme = th
	v.add_child(_label("VOTRE POIDS", "HeaderLabel"))
	v.add_child(_spacer(4))
	var l := _label("Il compte comme en vrai : plus lourd, vous tenez plus de puissance mais vous déjaugez plus tard. Vous pourrez le changer ensuite dans Réglages > Jeu.")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(_p(560), 0)
	l.modulate = Color(1, 1, 1, 0.85)
	v.add_child(l)
	v.add_child(_spacer(10))
	_slider(v, "Poids", "rider_kg", 40.0, 120.0, 1.0, func(x: float) -> String: return "%d kg" % roundi(x))
	v.add_child(_spacer(10))
	v.add_child(_button("Valider", func() -> void:
		UITheme.sset("rider_kg_set", true)
		_open_modes(), "AccentButton"))
	return v

## Mode réglage (caméra et personnage), aussi sur F4 en jeu.
func _open_tune() -> void:
	var m := _main()
	if m != null and m.has_method("open_tune"):
		m.call("open_tune", true)

## Mode photo, aussi sur P ou Ctrl+P en jeu (ouvert depuis la pause : on y revient en le fermant).
func _open_photo_mode() -> void:
	_emit("open_photo")

## Ciné Studio (caméra TikTok), aussi sur F6 ou Ctrl+K en jeu.
func _open_studio() -> void:
	var m := _main()
	print("[studio] bouton pause : main=%s open_studio_mode=%s" % [m != null, m != null and m.has_method("open_studio_mode")])
	if m != null and m.has_method("open_studio_mode"):
		m.call("open_studio_mode", true, "video")

## Debug de l'accueil (caméra, ciel, mer, bord de l'eau, planchiste, matériel), aussi sur Ctrl+H.
func _open_home_debug() -> void:
	var m := _main()
	if m != null and m.has_method("open_home_debug"):
		m.call("open_home_debug")

## Réglage des matériaux de la map (sable, rochers, arbres, plantes...), aussi sur Ctrl+M en jeu.
func _open_map_tune() -> void:
	var m := _main()
	if m != null and m.has_method("open_map_tune"):
		m.call("open_map_tune", true)

## Caméra libre de debug, aussi sur Ctrl+T ou F7 en jeu.
func _open_free_cam() -> void:
	var m := _main()
	if m != null and m.has_method("open_free_cam"):
		m.call("open_free_cam", true)

func _start_tuto() -> void:
	var m := _main()
	if m == null or not m.has_method("start_tutorial"):
		return
	ScreenTransition.run(func() -> void:
		hide_all()
		m.call("start_tutorial"))


func _make_pause() -> Control:
	# remi 18 déc. : pause refaite sur sa maquette. PAUSE en grand, nom de la session dessous, six
	# entrées en texte penché (barre orange sur la sélectionnée), FINS et prévisions WindProphet à
	# droite, jeu flouté derrière. Mode photo, Ciné Studio et Mode réglage : Ctrl+P / Ctrl+K / Ctrl+J (P / F6 / F4)
	# et Réglages > En jeu.
	var v := _left_column(_p(560))
	v.add_theme_constant_override("separation", roundi(_p(4)))
	v.add_child(_spacer(34))
	_quit_btn = _pause_item("Retour au menu", _emit.bind("quit_to_menu"))
	for b in [_pause_item("Reprendre", _emit.bind("resume")), _pause_item("Recommencer", _restart),
			_pause_item("Matériel", _emit.bind("open_setup")), _pause_item("Studio mode", _open_studio),
			_pause_item("Réglages", _open_settings),
			_quit_btn]:
		v.add_child(b)
	return v

func _pause_item(text: String, cb: Callable) -> Button:
	var b := _PauseItem.new()
	b.text = text.to_upper()
	b.sc = _s
	b.custom_minimum_size = Vector2(_p(520), _p(64))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(cb)
	return b

## Entrée de la pause : texte penché sans fond, gris au repos, blanc quand elle est sélectionnée
## (clavier, manette ou survol), avec une barre orange à gauche.
class _PauseItem extends Button:
	var sc := 1.0
	var _hot := 0.0

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		for cn in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
			add_theme_color_override(cn, Color(0, 0, 0, 0))
		mouse_entered.connect(func() -> void:
			if not has_focus():
				grab_focus())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _process(dt: float) -> void:
		var n := move_toward(_hot, 1.0 if has_focus() else 0.0, dt * 9.0)
		if n != _hot:
			_hot = n
			queue_redraw()

	func _draw() -> void:
		var h := size.y
		var col := Color(0.86, 0.89, 0.93, 1.0).lerp(Color.WHITE, _hot)
		# barre orange penchée comme les boutons, plus épaisse (remi 19 déc.)
		var bh := h * 0.72 * _hot
		if _hot > 0.01:
			var y0 := (h - bh) * 0.5
			var k := bh * UITheme.BUTTON_SKEW * 0.5
			var bw := 11.0 * sc
			draw_colored_polygon(PackedVector2Array([Vector2(k, y0), Vector2(k + bw, y0), Vector2(bw, y0 + bh), Vector2(0, y0 + bh)]), Color(1.0, 0.45, 0.08, _hot))
		var x := 24.0 * sc + 8.0 * sc * _hot
		UITheme.text(self, UITheme.font_title(), Vector2(x, h * 0.8), text, int(h * 0.82), col)

## Jeu flouté derrière la pause : lecture de l'écran en mip flou, assombrie vers un bleu nuit.
const BLUR_LOD := 2.4     # flou commun (pause, réglages, SURF SHOP, CUSTOM, MY RACK) : plus petit = plus net
const BLUR_TINT := 0.55
const PAUSE_TINT := 0.32      # voile de la pause : plus petit = plus transparent
const PAUSE_SET_TINT := 0.62  # Réglages ouverts depuis la pause : plus sombre, il y a du texte partout
const BLUR_ON := true    # remi 20 déc. 16h27 : le jeu tourne flouté derrière toutes les interfaces
static func make_blur() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not BLUR_ON:
		r.color = Color(0.0, 0.02, 0.05, 0.6)
		return r
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float veil = 0.55;
void fragment() {
	// 3 x 3 lectures pondérées dans le mip : sans elles, les carrés du mip se voient
	vec2 px = SCREEN_PIXEL_SIZE * exp2(%s);
	vec3 c = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			float w = (x == 0 ? 0.5 : 0.25) * (y == 0 ? 0.5 : 0.25);
			c += textureLod(scr, SCREEN_UV + vec2(float(x), float(y)) * px, %s).rgb * w;
		}
	}
	vec3 tint = vec3(0.03, 0.07, 0.17);
	COLOR = vec4(mix(c, tint, veil), 1.0);
}
""" % [str(BLUR_LOD), str(BLUR_LOD)]
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("veil", BLUR_TINT)
	r.material = mat
	return r

## Bouton secondaire : plus bas et en plus petit que les boutons principaux.
func _small_button(text: String, cb: Callable) -> Button:
	var b := _button(text, cb)
	b.custom_minimum_size = Vector2(_p(300), _p(40))
	b.add_theme_font_size_override("font_size", UITheme.px(17, _s))
	return b

## Partie droite de la pause : solde de FINS (comme l'accueil) en haut, prévisions WindProphet
## (même tableau que l'écran Matériel) au milieu.
func _make_pause_daily() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_fins = HomeScreen._FinsChip.new()
	_pause_fins.sc = _s
	_pause_fins.anchor_left = 1.0
	_pause_fins.anchor_right = 1.0
	_pause_fins.offset_right = -_p(64)
	_pause_fins.offset_left = _pause_fins.offset_right - _p(640)
	_pause_fins.offset_top = _p(50)
	_pause_fins.offset_bottom = _p(50) + _p(70)
	root.add_child(_pause_fins)
	return root

func _refresh_pause_daily() -> void:
	if _pause_fins != null:
		_pause_fins.call("refresh")
	if _pause_fc != null:
		_pause_fc.rows = []
		var m := _main()
		if m != null and m.has_method("_forecast_rows"):
			var r = m.call("_forecast_rows")
			if r is Dictionary:
				_pause_fc.rows = r.get("rows", [])
				_pause_fc.now = int(r.get("now", 0))
		_pause_fc.queue_redraw()

## Sous-menus des Réglages (remi 12 déc.) : réglages généraux et réglages en jeu réunis.
const SET_TABS := [
	["jeu", "Game"], ["debug", "Debug"], ["conditions", "Conditions"],
	["commandes", "Commandes"], ["graphismes", "Graphismes"], ["son", "Son"],
]
static var _set_tab := 0
var _tab_pages: Array = []
var _tab_btns: Array = []
var _syncers: Array = []       # Callable : resynchronise un contrôle avec Settings
var _fmts: Dictionary = {}      # clé -> Callable(float) -> String (valeur affichée des curseurs)
var _tune_btn: Button
var _preset_lbl: Label

## Libellés des réglages graphiques qui n'ont pas d'entrée dans le menu debug.
const GFX_EXTRA := {"render_auto": "Résolution dynamique", "cloud_shadows": "Ombres des nuages", "photo_fx": "Effets photoréalistes", "look": "Style d'image", "motion_blur": "Flou de mouvement",
	"speed_feel": "Sensation de vitesse", "speed_fov": "Champ de vision", "speed_shake": "Vibrations", "speed_zoom": "Rapprochement", "speed_wind": "Traits de vent",
	"img_brightness": "Luminosité", "img_contrast": "Contraste", "img_saturation": "Saturation"}
const GFX_GROUPS := [
	["Mer", ["ocean_detail", "ocean_foam", "ocean_sss", "ocean_micro", "ocean_refraction", "ocean_caustics", "gust_patches", "breakers_3d", "ocean_ssr", "rig_reflect"]],
	["Ciel et lumière", ["shadows", "ssao", "glow", "auto_exposure", "sun_rays", "clouds", "clouds_hq", "cloud_shadows", "fog", "volumetric_fog", "volfog_dist"]],
	["Image", ["photo_fx", "look", "img_brightness", "img_contrast", "img_saturation", "img_reset", "render_scale", "render_auto", "msaa", "fxaa", "taa", "grading", "vignette", "grain", "chromatic", "motion_blur", "vsync", "fullscreen"]],
	["Vitesse", ["speed_feel", "speed_fov", "speed_shake", "speed_zoom", "speed_wind"]],
	["Décor", ["props", "rocks_detail", "veg_trees", "veg_mass", "veg_bush", "veg_oyat", "veg_debris", "rocks_coast", "shore_blocks"]],
]

func _make_settings() -> Control:
	# Même langage que l'écran Matériel : pas de panneau ni de contour, dégradé léger (dans _draw),
	# tout en blanc, police du titre. Onglets à gauche, contenu défilant à droite.
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := UITheme.make(_s)
	SetupPanel._whiten(th, _s)
	_whiten_menu(th, _s)
	root.theme = th
	_syncers.clear()
	_fmts.clear()
	_tab_pages.clear()
	_tab_btns.clear()
	var vpw := get_viewport_rect().size.x if is_inside_tree() else 1920.0
	var v := VBoxContainer.new()
	v.anchor_right = 0.0
	v.anchor_bottom = 1.0
	v.offset_left = _p(110)
	v.offset_right = _p(110) + minf(_p(1560), vpw - _p(220))
	v.offset_top = _p(BackArrow.CONTENT_Y)
	v.offset_bottom = -_p(64)
	v.add_theme_constant_override("separation", roundi(_p(12)))
	root.add_child(v)
	var ttl := _label("RÉGLAGES", "HeaderLabel")
	BackArrow.place_title(ttl, _s)
	root.add_child(ttl)
	BackArrow.attach(root, _s, _close_settings)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", roundi(_p(80)))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	# onglets : colonne de boutons, sélection en blanc
	var tabs := VBoxContainer.new()
	tabs.custom_minimum_size = Vector2(_p(260), 0)
	tabs.add_theme_constant_override("separation", roundi(_p(12)))
	body.add_child(tabs)
	var grp := ButtonGroup.new()
	_set_tab = clampi(_set_tab, 0, SET_TABS.size() - 1)
	for i in SET_TABS.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = SET_TABS[i][1]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, _p(58))
		b.set_pressed_no_signal(i == _set_tab)
		b.pressed.connect(_set_tab_show.bind(i))
		_white_toggle(b)
		tabs.add_child(b)
		_tab_btns.append(b)
	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# hauteur sûre même si le parent n'a pas encore sa taille : le contenu défile dedans
	var vph := get_viewport_rect().size.y if is_inside_tree() else 1080.0
	stack.custom_minimum_size = Vector2(0, maxf(_p(300), vph - _p(BackArrow.CONTENT_Y) - _p(64)))
	body.add_child(stack)
	for t in SET_TABS:
		var sc := ScrollContainer.new()
		sc.set_anchors_preset(Control.PRESET_FULL_RECT)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", roundi(_p(14)))
		var mc := MarginContainer.new()
		mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mc.add_theme_constant_override("margin_right", roundi(_p(40)))
		mc.add_child(col)
		sc.add_child(mc)
		stack.add_child(sc)
		_tab_pages.append(sc)
		match str(t[0]):
			"jeu": _tab_jeu(col)
			"debug": _tab_debug(col)
			"conditions": _tab_conditions(col)
			"commandes": _tab_commandes(col)
			"graphismes": _tab_graphismes(col)
			"son": _tab_son(col)
		col.add_child(_spacer(12))
	_set_tab_show(_set_tab)
	return root

func _set_tab_show(i: int) -> void:
	_set_tab = i
	for k in _tab_pages.size():
		(_tab_pages[k] as Control).visible = k == i
		(_tab_btns[k] as Button).set_pressed_no_signal(k == i)

# --- Briques des réglages -------------------------------------------------------

func _is_q(key: String) -> bool:
	return UITheme.qget_all().has(key)

func _getv(key: String, def: Variant) -> Variant:
	var v: Variant = UITheme.qget(key, def) if _is_q(key) else UITheme.sget(key, def)
	return def if v == null else v

func _sec(parent: VBoxContainer, text: String) -> void:
	if parent.get_child_count() > 0:
		parent.add_child(_spacer(26))
	parent.add_child(_label(text.to_upper(), "SubHeader"))
	parent.add_child(_spacer(8))

## Interrupteur lié à une clé de Settings (get/set personnalisés possibles).
func _check(parent: VBoxContainer, text: String, key: String, getter := Callable(), setter := Callable()) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = text
	cb.custom_minimum_size = Vector2(0, _p(46))
	var g := getter if getter.is_valid() else func() -> bool: return bool(_getv(key, false))
	cb.button_pressed = bool(g.call())
	if setter.is_valid():
		cb.toggled.connect(setter)
	else:
		cb.toggled.connect(func(on: bool) -> void: UITheme.sset(key, on))
	parent.add_child(cb)
	_syncers.append(func() -> void:
		if is_instance_valid(cb):
			cb.set_pressed_no_signal(bool(g.call())))
	return cb

## Curseur lié à une clé : libellé et valeur au-dessus. fmt(v) donne le texte de la valeur ;
## to_store / from_store convertissent si la valeur gardée diffère de la position du curseur.
func _slider(parent: VBoxContainer, text: String, key: String, mn: float, mx: float, step: float, fmt: Callable, to_store := Callable(), from_store := Callable()) -> HSlider:
	var head := HBoxContainer.new()
	var lab := _label(text.to_upper(), "CapsLabel")
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(lab)
	var val := _label("", "ValueLabel")
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.custom_minimum_size = Vector2(_p(130), 0)
	head.add_child(val)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = step
	sl.custom_minimum_size = Vector2(0, _p(30))
	sl.focus_mode = Control.FOCUS_ALL
	var rd := func() -> float:
		var raw := float(_getv(key, mn))
		return float(from_store.call(raw)) if from_store.is_valid() else raw
	sl.set_value_no_signal(rd.call())
	val.text = str(fmt.call(sl.value))
	var store := func(x: float) -> void:
		UITheme.sset(key, to_store.call(x) if to_store.is_valid() else (int(x) if step >= 1.0 and _getv(key, 0) is int else x))
	var drag := {"on": false}
	sl.value_changed.connect(func(x: float) -> void:
		val.text = str(fmt.call(x))
		if not drag.on:
			store.call(x))
	sl.drag_started.connect(func() -> void: drag.on = true)
	sl.drag_ended.connect(func(changed: bool) -> void:
		drag.on = false
		if changed:
			store.call(sl.value))
	parent.add_child(head)
	parent.add_child(sl)
	parent.add_child(_spacer(14))
	_syncers.append(func() -> void:
		if is_instance_valid(sl) and not drag.on:
			sl.set_value_no_signal(rd.call())
			val.text = str(fmt.call(sl.value)))
	return sl

## Choix exclusif en boutons blancs (valeurs = valeurs gardées dans Settings).
func _choice(parent: VBoxContainer, text: String, key: String, names: Array, values: Array, on_pick := Callable()) -> void:
	if text != "":
		parent.add_child(_label(text.to_upper(), "CapsLabel"))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var btns: Array = []
	for i in names.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = str(names[i])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		var val: Variant = values[i]
		b.pressed.connect(func() -> void:
			if on_pick.is_valid():
				on_pick.call(val)
			else:
				UITheme.sset(key, val))
		_white_toggle(b)
		sh.add_child(b)
		btns.append(b)
	parent.add_child(sh)
	var sync := func() -> void:
		var cur: Variant = _getv(key, values[0])
		for i in btns.size():
			if is_instance_valid(btns[i]):
				(btns[i] as Button).set_pressed_no_signal(str(cur) == str(values[i]))
	sync.call()
	_syncers.append(sync)
	parent.add_child(_spacer(10))

func _note(parent: VBoxContainer, text: String) -> void:
	var l := _label(text, "DimLabel")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.7)
	parent.add_child(l)

static func _pct(x: float) -> String:
	return "%d %%" % roundi(x * 100.0)

# --- Onglets ------------------------------------------------------------------

func _tab_jeu(c: VBoxContainer) -> void:
	_sec(c, "Studio Mode")
	_note(c, "Vidéo TikTok / YouTube en un clic, ou mode photo : Ctrl+K (vidéo), Ctrl+P ou P (photo) en jeu. Disponible une fois la session lancée.")
	var studio_btn := _button("Ouvrir le Studio Mode (vidéo)", _open_studio)
	studio_btn.custom_minimum_size.x = _p(380)
	c.add_child(studio_btn)
	var photo_btn := _button("Ouvrir le mode photo", _open_photo_mode)
	photo_btn.custom_minimum_size.x = _p(380)
	c.add_child(photo_btn)
	_syncers.append(func() -> void:
		var m := _main()
		var off: bool = m == null or not (str(m.get("mode")) in ["free", "race"])
		if is_instance_valid(studio_btn):
			studio_btn.disabled = m == null or str(m.get("mode")) in ["menu", "setup"]
		if is_instance_valid(photo_btn):
			photo_btn.disabled = off)
	_sec(c, "Interface")
	_seg_row(c, "Interface en jeu", [[0, "Complète"], [1, "Épurée"], [2, "Masquée"]], int(_getv("hud_mode", 0)),
			func(v) -> void: UITheme.sset("hud_mode", int(v)), _p(520))
	_note(c, "Épurée : vitesse et infos de manche seulement. Masquée : aucun élément à l'écran. La touche I change de mode en jeu.")
	_sec(c, "Affichage")
	_check(c, "Afficher les FPS", "show_fps")
	_check(c, "Filmer en 30 FPS fixes (le jeu ralentit si besoin, sans son)", "rec_lock")
	_check(c, "Fenêtre de contrôle pendant la prise (FPS hors vidéo)", "rec_monitor")
	_check(c, "Lignes de vitesse", "speed_lines")
	_check(c, "Tremblement de caméra", "camera_shake")
	_sec(c, "Effets autour du planchiste")
	_check(c, "Pluie, embruns et gouttes", "weather_fx")
	_check(c, "Gouttelettes", "droplets")
	_check(c, "Sillage", "wake")
	_check(c, "Gerbes de la planche", "spray")
	_sec(c, "Planchiste")
	# 61 = tout à droite = illimitée (gardée à 0)
	_slider(c, "Vitesse maximum", "max_speed_kts", 20.0, 61.0, 1.0,
		func(x: float) -> String: return tr("Illimitée") if x >= 61.0 else "%d nds" % roundi(x),
		func(x: float) -> float: return 0.0 if x >= 61.0 else x,
		func(v: float) -> float: return 61.0 if v <= 0.0 else v)
	_check(c, "Énergie illimitée", "energy_inf")
	_check(c, "Pas de chute (gameplay simplifié)", "", func() -> bool: return Windsurfer.dbg_easy,
		func(on: bool) -> void: Windsurfer.dbg_easy = on)
	_check(c, "Relevé direct après une chute", "", func() -> bool: return Windsurfer.dbg_autoup,
		func(on: bool) -> void: Windsurfer.dbg_autoup = on)
	_sec(c, "Autres planchistes")
	_choice(c, "Adversaires en course", "ai_race", ["Aucun", "Facile", "Moyen", "Difficile"], [0, 1, 2, 3])
	c.add_child(_spacer(4))
	_check(c, "Planchistes IA en balade libre", "ai_free")
	_slider(c, "Nombre de planchistes IA", "ai_n", 0.0, 12.0, 1.0, func(x: float) -> String: return str(roundi(x)))
	_sec(c, "Saut windsurf")
	_slider(c, "Angle du table top", "tt_deg", 20.0, 130.0, 5.0, func(x: float) -> String: return "%d°" % roundi(x))
	_note(c, "Maintiens la touche table top en l'air. 90° = planche à la verticale, au-delà le dessus regarde le sol.")
	c.add_child(_spacer(6))
	_sec(c, "Wingfoil")
	_slider(c, "Gîte de la planche", "wing_heel", 0.0, 2.0, 0.05, _pct)
	_note(c, "La planche se couche au vent avec la vitesse et la puissance. 100 % = réglage normal.")
	c.add_child(_spacer(6))
	_lang_row(c)
	# en bas de l'onglet, peu en avant (remi : saisi une fois, pas trop facile d'accès)
	_sec(c, "Profil")
	_slider(c, "Poids du planchiste", "rider_kg", 40.0, 120.0, 1.0, func(x: float) -> String: return "%d kg" % roundi(x))
	_slider(c, "Hauteur du wishbone", "boom_h", 0.0, 1.0, 0.05,
		func(x: float) -> String: return "%d cm" % roundi(lerpf(SailRig.BOOM_LO, SailRig.BOOM_HI, x) * 100.0))
	_note(c, "Wishbone haut : plus de puissance et déjauge plus tôt. Bas : plus de contrôle dans la brise et le clapot.")

func _tab_debug(c: VBoxContainer) -> void:
	_sec(c, "Mode réglage")
	_note(c, "Caméras, position du planchiste et de la voile, en direct (F4 ou Ctrl+J en jeu).")
	_tune_btn = _button("Ouvrir le mode réglage", _open_tune)
	_tune_btn.custom_minimum_size.x = _p(380)
	c.add_child(_tune_btn)
	_syncers.append(func() -> void:
		if is_instance_valid(_tune_btn):
			var m := _main()
			_tune_btn.disabled = m == null or str(m.get("mode")) in ["menu", "setup"])
	_sec(c, "Caméra libre")
	_note(c, "Se balader dans toute la map, jeu en pause ou en marche (Ctrl+T ou F7 en jeu).")
	var fc_btn := _button("Ouvrir la caméra libre", _open_free_cam)
	fc_btn.custom_minimum_size.x = _p(380)
	c.add_child(fc_btn)
	_syncers.append(func() -> void:
		if is_instance_valid(fc_btn):
			var m := _main()
			fc_btn.disabled = m == null or str(m.get("mode")) in ["menu", "setup"])
	_sec(c, "Réglage des matériaux de la map")
	_note(c, "Couleur, luminosité, rugosité et reflets du sable, des rochers, de chaque arbre et de chaque plante, avec une caméra libre (Ctrl+M en jeu).")
	var mt_btn := _button("Ouvrir le réglage des matériaux", _open_map_tune)
	mt_btn.custom_minimum_size.x = _p(380)
	c.add_child(mt_btn)
	_syncers.append(func() -> void:
		if is_instance_valid(mt_btn):
			var m4 := _main()
			mt_btn.disabled = m4 == null or str(m4.get("mode")) in ["menu", "setup"])
	_sec(c, "Debug de l'accueil")
	_note(c, "Règle en direct la scène de l'accueil : caméra, ciel, mer, bord de l'eau, planchiste, planche et voile (Ctrl+H sur l'accueil).")
	var hd_btn := _button("Ouvrir le debug de l'accueil", _open_home_debug)
	hd_btn.custom_minimum_size.x = _p(380)
	c.add_child(hd_btn)
	_syncers.append(func() -> void:
		if is_instance_valid(hd_btn):
			var m3 := _main()
			hd_btn.disabled = m3 == null or str(m3.get("mode")) != "menu")

func _tab_conditions(c: VBoxContainer) -> void:
	_sec(c, "Ciel et météo")
	_make_weather(c)
	_sec(c, "Vent et mer")
	for sd in SLIDERS:
		var key: String = sd[0]
		if key == "mouse_sens":
			continue
		var sl := _slider(c, str(sd[1]), key, sd[2], sd[3], sd[4], _cond_fmt.bind(key))
		_sliders[key] = sl
	_check(c, "Vagues de bord", "shore_waves")

func _cond_fmt(v: float, key: String) -> String:
	match key:
		"wind_kts":
			return "%d nds" % roundi(v)
		"wind_from_deg":
			return "%d° %s" % [roundi(v), UITheme.cardinal(v)]
		"gust_pct":
			return "%d %%" % roundi(v)
		"swell_m":
			return UITheme.fr(v) + " m"
	return str(v)

func _tab_commandes(c: VBoxContainer) -> void:
	_sec(c, "Clavier et manette")
	_note(c, "Touches physiques : elles gardent leur place sur ton clavier, le nom affiché suit sa disposition (Z en AZERTY, W en QWERTY).")
	c.add_child(_spacer(6))
	_slider(c, "Sensibilité de la souris", "mouse_sens", 0.05, 1.0, 0.01, func(x: float) -> String: return UITheme.fr(x, 2))
	_sec(c, "Touches")
	var cp = preload("res://scripts/ui/controls_page.gd").new()
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_child(cp)
	cp.build(self)

func _tab_graphismes(c: VBoxContainer) -> void:
	_sec(c, "Qualité")
	_choice(c, "", "gfx_preset", Settings.PRESET_NAMES, [0, 1, 2, 3], func(i: Variant) -> void: Settings.apply_preset(int(i)))
	_preset_lbl = _label("", "DimLabel")
	_preset_lbl.modulate = Color(1, 1, 1, 0.7)
	_preset_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.add_child(_preset_lbl)
	_syncers.append(func() -> void:
		if is_instance_valid(_preset_lbl):
			var pi := int(_getv("gfx_preset", 2))
			_preset_lbl.text = tr(["Bas : pour les petites machines. Ombres, reflets et rayons coupés, rendu à 60 %.",
				"Moyen : ombres et transparence gardées, rendu à 70 %.",
				"Haut : réglages d'origine du jeu.",
				"Élevé : rendu plein écran à 100 %, mer détaillée, reflets nets et SSAO. Grosse carte graphique."][pi]) if pi >= 0 else tr("Personnalisé : un réglage a été changé à la main."))
	for grp in GFX_GROUPS:
		_sec(c, str(grp[0]))
		for k in grp[1]:
			var lbl := str(GFX_EXTRA.get(k, DebugMenu.LABELS.get(k, k)))
			match str(k):
				"ocean_detail":
					_choice(c, lbl, k, ["Bas", "Moyen", "Haut"], [0, 1, 2])
				"msaa":
					_choice(c, lbl, k, ["Non", "2x", "4x"], [0, 1, 2])
				"render_scale":
					_slider(c, lbl, k, 0.5, 1.0, 0.05, _pct)
				"look":
					_choice(c, lbl, k, Looks.NAMES, [0, 1, 2, 3, 4])
					var dl := _label("", "DimLabel")
					dl.modulate = Color(1, 1, 1, 0.7)
					dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					c.add_child(dl)
					_syncers.append(func() -> void:
						if is_instance_valid(dl):
							dl.text = tr(Looks.DESCS[clampi(int(_getv("look", 0)), 0, Looks.DESCS.size() - 1)]))
				"volfog_dist":
					var fs := _slider(c, lbl, k, 20.0, 220.0, 10.0, func(x: float) -> String: return "%d m" % roundi(x))
					# grisé tant que le brouillard volumétrique est coupé
					var gray := func() -> void:
						if is_instance_valid(fs):
							var on := bool(_getv("volumetric_fog", false))
							fs.editable = on
							fs.modulate.a = 1.0 if on else 0.35
					gray.call()
					_syncers.append(gray)
				"img_brightness":
					_slider(c, lbl, k, 0.7, 1.4, 0.05, _pct)
				"img_contrast":
					_slider(c, lbl, k, 0.7, 1.4, 0.05, _pct)
				"img_saturation":
					_slider(c, lbl, k, 0.0, 1.5, 0.05, _pct)
				"img_reset":
					_img_reset_row(c)
				"speed_fov", "speed_shake", "speed_zoom", "speed_wind":
					_slider(c, lbl, k, 0.0, 2.0, 0.1, _pct)
				_:
					_check(c, lbl, k)

## Remet luminosité, contraste et saturation à 100 %.
func _img_reset_row(c: VBoxContainer) -> void:
	var reset := func() -> void:
		for k in ["img_brightness", "img_contrast", "img_saturation"]:
			UITheme.sset(k, 1.0)
		for sy in _syncers:
			sy.call()
	var b := _button("Réinitialiser l'image", reset)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	c.add_child(b)

func _tab_son(c: VBoxContainer) -> void:
	_sec(c, "Son")
	_check(c, "Musique", "music_on")
	_check(c, "Sons du jeu", "sound_on")
	_check(c, "Sifflement de l'aileron", "fin_whistle")
	_sec(c, "Volumes")
	_slider(c, "Volume général", "vol_master", 0.0, 1.0, 0.05, _pct)
	_slider(c, "Musique", "vol_music", 0.0, 1.0, 0.05, _pct)
	_slider(c, "Effets et ambiance", "vol_sfx", 0.0, 1.0, 0.05, _pct)

## Choix de la langue (Français / English), sauvegardé dans les réglages (clé "lang").
func _lang_row(v: VBoxContainer) -> void:
	v.add_child(_spacer(8))
	v.add_child(_label("LANGUE", "CapsLabel"))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var cur := str(UITheme.sget("lang", "fr"))
	for lg in [["fr", "Français"], ["en", "English"]]:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = lg[1]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		b.set_pressed_no_signal(cur == lg[0])
		b.pressed.connect(func() -> void:
			if str(UITheme.sget("lang", "fr")) != lg[0]:
				UITheme.sset("lang", lg[0]))
		_white_toggle(b)
		sh.add_child(b)
	v.add_child(sh)

## Choix du schéma de commandes (deux boutons, sans texte d'aide).
func _scheme_row(v: VBoxContainer) -> void:
	v.add_child(_label("SCHÉMA DE TOUCHES", "CapsLabel"))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var cur := UITheme.controls_scheme()
	for sc in SCHEMES:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = sc[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(42))
		b.set_pressed_no_signal(cur == sc[0])
		b.pressed.connect(func() -> void:
			if UITheme.controls_scheme() != sc[0]:
				UITheme.sset("controls", sc[0]))
		_white_toggle(b)
		sh.add_child(b)
	v.add_child(sh)

## Bouton à bascule (choix exclusif) : sélection en blanc, comme le reste de l'UI, sans rouge.
func _white_toggle(b: Button) -> void:
	var sc := _s
	var n := SetupPanel._GradBox.make(Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.02), sc, 16.0, 8.0)
	var h := SetupPanel._GradBox.make(Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.06), sc, 16.0, 8.0)
	var on := SetupPanel._GradBox.make(Color(1, 1, 1, 0.4), Color(1, 1, 1, 0.14), sc, 16.0, 8.0)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE)

## Listes déroulantes et interrupteurs en blanc, angles vifs (en plus de SetupPanel._whiten).
static func _whiten_menu(t: Theme, s: float) -> void:
	var title := UITheme.font_num()
	# sans bordure : dégradé léger, un peu plus clair au survol et au focus
	var n := SetupPanel._GradBox.make(Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.03), s, 16.0, 8.0)
	var h := SetupPanel._GradBox.make(Color(1, 1, 1, 0.26), Color(1, 1, 1, 0.08), s, 16.0, 8.0)
	var f := SetupPanel._GradBox.make(Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), s, 16.0, 8.0)
	for typ in ["OptionButton", "CheckButton"]:
		t.set_stylebox("normal", typ, n)
		t.set_stylebox("disabled", typ, n)
		t.set_stylebox("hover", typ, h)
		t.set_stylebox("pressed", typ, h)
		t.set_stylebox("hover_pressed", typ, h)
		t.set_stylebox("focus", typ, f)
		t.set_font("font", typ, title)
		t.set_font_size("font_size", typ, UITheme.px(20, s))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(c, typ, Color.WHITE)
	var pm := StyleBoxFlat.new()
	pm.bg_color = Color(0.03, 0.04, 0.06, 0.96)
	pm.set_content_margin_all(6.0 * s)
	t.set_stylebox("panel", "PopupMenu", pm)
	var ph := StyleBoxFlat.new()
	ph.bg_color = Color(1, 1, 1, 0.16)
	t.set_stylebox("hover", "PopupMenu", ph)
	t.set_font("font", "PopupMenu", title)
	t.set_color("font_color", "PopupMenu", Color.WHITE)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	SetupPanel.style_sliders(t, s)

## Quantité de nuages (%) donnée par le ciel choisi, calée sur le pas du curseur.
func _nuages_auto() -> float:
	var m := _main()
	var w: Weather = m.get("weather") if m != null else null
	return snappedf(w.nuages_pct(), 5.0) if w != null else 0.0

func _nuages_fmt(x: float) -> String:
	if float(UITheme.sget("nuages", -1.0)) < 0.0 and is_equal_approx(x, _nuages_auto()):
		return "Auto · %d %%" % roundi(x)
	return "%d %%" % roundi(x)

## Section météo : niveau de 0 à 8 et option « évolutive ».
func _make_weather(v: VBoxContainer) -> void:
	var levels := UITheme.weather_levels()
	if levels.is_empty():
		return
	v.add_child(_label("CIEL", "CapsLabel"))
	var ciel_ob := OptionButton.new()
	for i in 4:
		ciel_ob.add_item(["Selon le vent", "Beau temps", "Temps moyen", "Mauvais temps"][i], i)
	ciel_ob.custom_minimum_size = Vector2(0, _p(40))
	ciel_ob.select(clampi(int(UITheme.sget("ciel", 0)), 0, 3))
	ciel_ob.item_selected.connect(func(i: int) -> void:
		UITheme.sset("ciel", i)
		_sync_sliders())
	v.add_child(ciel_ob)
	v.add_child(_spacer(4))
	# couche de nuages (cumulus, cirrus, voile...) : en changer remet la quantité sur « Auto »
	v.add_child(_label("COUCHE DE NUAGES", "CapsLabel"))
	var co_ob := OptionButton.new()
	for i in Weather.COUCHES.size():
		co_ob.add_item(str(Weather.COUCHES[i].name), i)
	co_ob.custom_minimum_size = Vector2(0, _p(40))
	co_ob.select(clampi(int(UITheme.sget("couche", 0)), 0, co_ob.item_count - 1))
	co_ob.item_selected.connect(func(i: int) -> void:
		UITheme.sset("couche", i)
		_sync_sliders())
	_syncers.append(func() -> void:
		if is_instance_valid(co_ob):
			co_ob.select(clampi(int(UITheme.sget("couche", 0)), 0, co_ob.item_count - 1)))
	v.add_child(co_ob)
	v.add_child(_spacer(4))
	# quantité de nuages : suit le ciel (« Auto ») tant qu'on n'y touche pas
	_slider(v, "Quantité de nuages", "nuages", 0.0, 100.0, 5.0, _nuages_fmt, Callable(),
		func(raw: float) -> float: return raw if raw >= 0.0 else _nuages_auto())
	# moment de la journée (lever, coucher...) : soleil, couleurs du ciel et des nuages
	v.add_child(_label("MOMENT DE LA JOURNÉE", "CapsLabel"))
	var mom_ob := OptionButton.new()
	var moms := ["Après-midi", "Lever du soleil", "Matin", "Midi", "Coucher du soleil", "Heure bleue"]
	for i in moms.size():
		mom_ob.add_item(moms[i], i)
	mom_ob.custom_minimum_size = Vector2(0, _p(40))
	mom_ob.select(clampi(int(UITheme.sget("moment", 0)), 0, moms.size() - 1))
	mom_ob.item_selected.connect(func(i: int) -> void: UITheme.sset("moment", i))
	v.add_child(mom_ob)
	v.add_child(_spacer(4))
	v.add_child(_label("MÉTÉO", "CapsLabel"))
	_meteo_ob = OptionButton.new()
	for i in levels.size():
		_meteo_ob.add_item(UITheme.weather_line(levels[i]), i)
	_meteo_ob.custom_minimum_size = Vector2(0, _p(40))
	_meteo_ob.select(clampi(int(UITheme.sget("meteo", 4)), 0, levels.size() - 1))
	_meteo_ob.item_selected.connect(func(i: int) -> void:
		UITheme.sset("meteo_custom", true)
		UITheme.sset("meteo", i)
		_sync_sliders())
	v.add_child(_meteo_ob)
	_meteo_auto = CheckButton.new()
	_meteo_auto.text = "Évolutive"
	_meteo_auto.button_pressed = bool(UITheme.sget("meteo_auto", true))
	_meteo_auto.toggled.connect(func(on: bool) -> void: UITheme.sset("meteo_auto", on))
	v.add_child(_meteo_auto)

## Duo en écran partagé (remi 13 déc.) : touches des deux joueurs côte à côte dans la pause.
func _duo_controls() -> Array:
	var sp = preload("res://scripts/game/split_screen.gd")
	var sc = sp.live
	if sc == null or sc.in1 == null or sc.in2 == null:
		return []
	var out: Array = [["", str(sc.in1.label()), str(sc.in2.label())]]
	for r in [["border", "Border"], ["deborder", "Choquer"], ["gauche", "Tourner à gauche"], ["droite", "Tourner à droite"],
			["saut", "Saut (maintenir)"], ["manoeuvre", "Virement / jibe"], ["pomper", "Pomper"], ["harnais", "Harnais"],
			["recommencer", "Recommencer (maintenir)"], ["vue", "Vue"], ["derriere", "Vue arrière"]]:
		out.append([r[1], str(sc.in1.key_label(r[0])), str(sc.in2.key_label(r[0]))])
	return out

func _make_controls() -> Control:
	# Commandes de la pause (remi 17h27) : même dessin que l'aide des touches en jeu (hud.gd,
	# _draw_hints) : touche dans un parallélogramme blanc, libellé en capitales à gauche,
	# en bas à droite.
	var c := _KeyHints.new()
	c.rows = _controls_list()
	c.s = _s
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

## Aide des touches dessinée comme dans le HUD (parallélogrammes, Barlow, capitales).
class _KeyHints extends Control:
	const SHADE := Color(0.0, 0.03, 0.08, 0.62)
	var rows: Array = []
	var duo: Array = []   # [libellé, touche J1, touche J2], 1re ligne = en-têtes
	var s := 1.0

	func _p(v: float) -> float:
		return v * s

	func _fs(v: float) -> int:
		return maxi(9, roundi(v * s * 1.2))

	func _txt(pos: Vector2, text: String, sz: float, col: Color, align: int) -> void:
		var f: Font = UITheme.font_hud()
		text = tr(text).to_upper()
		var fs := _fs(sz)
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := pos.x - (w * 0.5 if align == 0 else (w if align > 0 else 0.0))
		draw_string_outline(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, roundi(_p(3))), Color(SHADE, SHADE.a * col.a))
		draw_string(f, Vector2(x, pos.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func _key_box(cx: float, y: float, key: String, a: float) -> void:
		var sk := _p(4)
		var kw := UITheme.font_hud().get_string_size(tr(key).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(12)).x + _p(14)
		var x0 := cx - kw * 0.5
		var x1 := cx + kw * 0.5
		var y0 := y - _p(14)
		var y1 := y + _p(5)
		var box := PackedVector2Array([Vector2(x0 + sk, y0), Vector2(x1 + sk, y0), Vector2(x1 - sk, y1), Vector2(x0 - sk, y1), Vector2(x0 + sk, y0)])
		draw_polyline(box, Color(1, 1, 1, 0.5 * a), maxf(1.0, _p(1.5)), true)
		_txt(Vector2(cx, y), key, 12, Color(1, 1, 1, 0.9 * a), 0)

	func _draw_duo() -> void:
		var a := 0.8
		var c2 := size.x - _p(110) - _p(70)   # remi 17 déc. : même marge droite que la carte des défis
		var c1 := c2 - _p(170)
		var lx := c1 - _p(85)
		var row := _p(24)
		var y := size.y - _p(56) - row * float(duo.size() - 1)
		_txt(Vector2(lx, y - row * 1.3), "Commandes · 2 joueurs", 11, Color(1, 1, 1, 0.6 * a), 1)
		var hd: Array = duo[0]
		_txt(Vector2(c1, y), "J1  " + str(hd[1]), 12, Color(1, 1, 1, 0.75 * a), 0)
		_txt(Vector2(c2, y), "J2  " + str(hd[2]), 12, Color(1, 1, 1, 0.75 * a), 0)
		y += row * 1.2
		for i in range(1, duo.size()):
			var h: Array = duo[i]
			_txt(Vector2(lx, y), str(h[0]), 13, Color(1, 1, 1, 0.75 * a), 1)
			if str(h[1]) != "":
				_key_box(c1, y, str(h[1]), a)
			if str(h[2]) != "":
				_key_box(c2, y, str(h[2]), a)
			y += row

	func _draw() -> void:
		if not duo.is_empty():
			_draw_duo()
			return
		var a := 0.8
		# remi 17 déc. : marge droite = celle de la carte des défis (110), touches toutes de la
		# même largeur (colonne bien droite), libellés alignés sur la colonne
		var x := size.x - _p(110)
		var row := _p(24)
		var y := size.y - _p(56) - row * float(rows.size() - 1)
		var sk := _p(4)
		var kmax := _p(40)
		for h in rows:
			kmax = maxf(kmax, UITheme.font_hud().get_string_size(tr(str(h[0])).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(12)).x + _p(14))
		_txt(Vector2(x, y - row * 1.3), "Commandes", 11, Color(1, 1, 1, 0.6 * a), 1)
		for h in rows:
			var key := str(h[0])
			var kw := kmax
			var x1 := x
			var x0 := x - kw
			var y0 := y - _p(14)
			var y1 := y + _p(5)
			var box := PackedVector2Array([Vector2(x0 + sk, y0), Vector2(x1 + sk, y0), Vector2(x1 - sk, y1), Vector2(x0 - sk, y1), Vector2(x0 + sk, y0)])
			draw_polyline(box, Color(1, 1, 1, 0.5 * a), maxf(1.0, _p(1.5)), true)
			_txt(Vector2((x0 + x1) * 0.5, y), key, 12, Color(1, 1, 1, 0.9 * a), 0)
			_txt(Vector2(x0 - _p(10), y), str(h[1]), 13, Color(1, 1, 1, 0.75 * a), 1)
			y += row

func _on_setting_changed(key: String) -> void:
	# remappage : l'aide des touches de la pause se redessine, sans reconstruire le menu
	if key == "keys":
		if _controls_box != null and _controls_box.get("rows") != null:
			_controls_box.set("rows", _controls_list())
			_controls_box.queue_redraw()
		return
	# Le schéma de commandes change les touches affichées : on reconstruit.
	if key == "controls" and is_inside_tree():
		_build()
		_apply_page()
		return
	if not visible or _page != Page.SETTINGS:
		return
	# La météo change le vent, les rafales et la houle, un préréglage change tout le reste :
	# on resynchronise l'affichage.
	_sync_sliders()

# --- Pages -------------------------------------------------------------------

func _show(p: int) -> void:
	# changement de page : transition commune (légère), puis les éléments glissent en décalé
	ScreenTransition.run(_show_now.bind(p), {"light": true})

func _show_now(p: int) -> void:
	if _page == Page.NET and p != Page.NET and _net_box != null:
		_net_box.close()
	_page = p
	if p != Page.SETTINGS:
		_back_page = p
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_page()
	if p == Page.RECORDS:
		_records_box.refresh()
	if p == Page.NET:
		_net_box.open()
	if p == Page.CUSTOM:
		_ensure_custom()
		_custom_box.call("refresh")
	if p == Page.SHOP:
		_shop_box.call("refresh")
	if p == Page.MAIN:
		sport = "windsurf"
	if p == Page.FREE and _free_tag != null:
		_free_tag.text = _flow_tag("Free", Terrain.map_name())
	if p == Page.RACES:
		_race_apply_sport()
		# windfoil et wingfoil : une seule course (Foil Race), on va directement aux réglages
		_race_set_step("" if sport == "windsurf" else "foil")
	var box: Control = {Page.MAIN: _main_box, Page.PAUSE: _pause_box, Page.SETTINGS: _settings_box, Page.MODES: _modes_box, Page.SPORT: _sport_box, Page.PARTY: _party_box, Page.TUTO: _tuto_box, Page.MAPS: _maps_box, Page.WEIGHT: _weight_box}.get(p, null)
	if box != null:
		ScreenTransition.stagger(box.get_children())

## Pages affichées par-dessus une session en cours : le jeu se voit, flouté, derrière.
func _over_game() -> bool:
	return _page == Page.PAUSE or (_page == Page.SETTINGS and _back_page == Page.PAUSE)

func _apply_page() -> void:
	if _main_box == null:
		return
	_main_box.visible = _page == Page.MAIN
	_pause_box.visible = _page == Page.PAUSE
	_settings_box.visible = _page == Page.SETTINGS
	_modes_box.visible = _page == Page.MODES
	_sport_box.visible = _page == Page.SPORT
	_party_box.visible = _page == Page.PARTY
	_races_box.visible = _page == Page.RACES
	_free_box.visible = _page == Page.FREE
	_maps_box.visible = _page == Page.MAPS
	_tuto_box.visible = _page == Page.TUTO
	_weight_box.visible = _page == Page.WEIGHT
	_custom_box.visible = _page == Page.CUSTOM
	_shop_box.visible = _page == Page.SHOP
	# liste des touches : gardée seulement en écran partagé (deux joueurs), sinon la pause reste épurée
	var duo_keys := _duo_controls() if _page == Page.PAUSE else []
	_controls_box.visible = _page == Page.PAUSE and not duo_keys.is_empty()
	if _page == Page.PAUSE:
		_controls_box.set("duo", duo_keys)
		_controls_box.queue_redraw()
	# SURF SHOP et CUSTOM : la scène d'accueil floutée et assombrie derrière, comme la pause
	var over_game := _over_game()
	_pause_blur.visible = _page != Page.NONE and _page != Page.MAIN and not (CUSTOM_SEA and _page == Page.CUSTOM) and not (CUSTOM_BLUE and _page == Page.CUSTOM) and (not ALL_BLUE or over_game)   # fond_flou_a : jeu flouté derrière chaque interface
	if over_game and _pause_blur.material is ShaderMaterial:
		(_pause_blur.material as ShaderMaterial).set_shader_parameter("veil", PAUSE_TINT if _page == Page.PAUSE else PAUSE_SET_TINT)
	_records_box.visible = _page == Page.RECORDS
	_net_box.visible = _page == Page.NET
	_pause_daily.visible = _page == Page.PAUSE
	# home_mosaic_a : la texture carte marine aussi sur l'accueil en mosaïque (un peu plus marquée sur la 3D)
	var mos_home := _page == Page.MAIN and HomeScreen.HOME_MOSAIC
	var custom_blue := (CUSTOM_BLUE and _page == Page.CUSTOM) or (ALL_BLUE and _page != Page.NONE and _page != Page.MAIN and not over_game)
	_chart_bg.visible = (_page != Page.NONE and _page != Page.MAIN and not over_game and not (CUSTOM_SEA and _page == Page.CUSTOM)) or mos_home
	if _setup_bg != null:
		_setup_bg.visible = _page in SETUP_BG_PAGES
	_chart_bg.modulate = Color(1, 1, 1, 0.10 if (mos_home or custom_blue) else CHART_ALPHA)
	if _home_blue != null:
		_home_blue.visible = (mos_home and HomeScreen.HOME_BLUE) or custom_blue
	_shop_back_show(false)   # RETOUR du SURF SHOP = flèche à gauche du titre (surf_shop.gd), remi 21 déc.
	queue_redraw()
	var first: Control = null
	match _page:
		Page.MAIN:
			first = _first_button(_main_box)
		Page.TUTO:
			first = _first_button(_tuto_box)
		Page.WEIGHT:
			first = _first_button(_weight_box)
		Page.PAUSE:
			first = _first_button(_pause_box)
		Page.FREE:
			pass
		Page.RECORDS:
			first = _records_box.first_button()
		Page.MODES, Page.SPORT, Page.RACES, Page.MAPS:
			# aucune vignette sélectionnée par défaut : le focus part seulement au clavier
			var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
			if fo != null:
				fo.release_focus()
		Page.SETTINGS:
			_sync_sliders()
			first = _tab_btns[_set_tab] if _set_tab < _tab_btns.size() else null
	if first != null:
		first.call_deferred("grab_focus")

## RETOUR du SURF SHOP (remi 20 déc.) : bouton secondaire penché, fixe en bas à gauche.
func _shop_back_show(on: bool) -> void:
	if _shop_back == null:
		if not on:
			return
		_shop_back = HomeScreen._PlayButton.new()
		_shop_back.set("sc", _s)
		_shop_back.set("label", "Retour")
		_shop_back.set("light", true)
		_shop_back.anchor_top = 1.0
		_shop_back.anchor_bottom = 1.0
		_shop_back.offset_left = _p(100)
		_shop_back.offset_right = _p(400)
		_shop_back.offset_bottom = -_p(60)
		_shop_back.offset_top = -_p(120)
		_shop_back.pressed.connect(func() -> void: _show(Page.MAIN))
		add_child(_shop_back)
	_shop_back.visible = on
	if on:
		move_child(_shop_back, get_child_count() - 1)

func _first_button(box: Control) -> Control:
	for c in box.get_children():
		if c is Button:
			return c
	return null

func _open_settings() -> void:
	_show(Page.SETTINGS)

## Page CUSTOM (bouton de l'accueil) : voile et planchiste du joueur.
func _open_custom() -> void:
	_rack_return = false
	_ensure_custom()
	_custom_box.call("set_space", -1)
	_show(Page.CUSTOM)

## Espace de personnalisation d'un objet de MY RACK : RETOUR revient dans MY RACK (remi 19 déc.).
var _rack_return := false

func _open_custom_space(tab: int, title: String) -> void:
	_rack_return = true
	_ensure_custom()
	_custom_box.call("set_space", tab, title)
	_show(Page.CUSTOM)

func _custom_back() -> void:
	if _rack_return:
		_rack_return = false
		_open_home_setup()
	else:
		_show(Page.MAIN)

func _close_settings() -> void:
	_show(_back_page)

func _emit(sig: String) -> void:
	if sig in ["start_free", "start_race", "start_storm", "start_wing"] or sig.begins_with("disc:"):
		_remember(sig, Terrain.map_id)
	# lancer une map : on passe d'abord par l'écran Matériel (prévisions, poids, voile)
	if sig in ["start_free", "start_race", "start_storm"] or sig.begins_with("disc:"):
		if _page == Page.FREE:
			launch_from = Page.FREE
		var lm := _main()
		if lm != null and lm.has_method("open_launch"):
			ScreenTransition.run(_launch_now.bind(lm, sig))
			return
	# disciplines (vitesse, vague, freestyle) : lancées directement sur main
	if sig.begins_with("disc:"):
		var m := _main()
		if m != null and m.has_method("start_discipline"):
			ScreenTransition.run(_start_disc_now.bind(m, sig.substr(5)))
		return
	# Les prévisions et le lancement de session prennent la main : le menu s'efface.
	if sig == "resume":
		UI_SFX.play("close")
	if sig == "open_forecast":
		# la carte a sa propre ouverture (même balayage)
		_emit_now(sig)
		return
	ScreenTransition.run(_emit_now.bind(sig), {"light": sig == "resume"})

func _emit_now(sig: String) -> void:
	if sig in ["start_free", "start_race", "start_storm", "start_wing", "resume", "restart", "open_forecast", "open_setup"]:
		hide_all()
	emit_signal(sig)

func _launch_now(m: Node, sig: String) -> void:
	hide_all()
	m.call("open_launch", sig)

func _start_disc_now(m: Node, id: String) -> void:
	hide_all()
	if "paused" in m:
		m.set("paused", false)
	m.call("start_discipline", id)

## Nœud principal (main.gd), trouvé en remontant les parents : on n'en dépend pas en dur.
func _main() -> Node:
	var n := get_parent()
	while n != null:
		if n.has_method("start_nazare") or n.has_method("start_free"):
			return n
		n = n.get_parent()
	return null

func _main_has(method: String) -> bool:
	var m := _main()
	return m != null and m.has_method(method)

## Mode Nazaré : lancé directement sur main (pas de signal dans le contrat).
func _start_nazare() -> void:
	var m := _main()
	if m == null or not m.has_method("start_nazare"):
		return
	ScreenTransition.run(_start_nazare_now.bind(m))

func _start_nazare_now(m: Node) -> void:
	hide_all()
	if "paused" in m:
		m.set("paused", false)
	m.call("start_nazare")

## Recommencer : relance la houle géante si la session en cours est en mode Nazaré.
func _restart() -> void:
	var m := _main()
	if m != null and m.get("nazare") == true and m.has_method("start_nazare"):
		_start_nazare()
	else:
		_emit("restart")

func _quit() -> void:
	get_tree().quit()

func _input(e: InputEvent) -> void:
	if not visible:
		return
	# pages de vignettes sans sélection par défaut : la première flèche sélectionne la première
	if (_page == Page.MODES or _page == Page.SPORT or _page == Page.PARTY or (_page == Page.RACES and _race_fmt_pick == "") or _page == Page.MAPS) and get_viewport().gui_get_focus_owner() == null:
		for a in ["ui_left", "ui_right", "ui_up", "ui_down", "ui_accept"]:
			if e.is_action_pressed(a):
				var list: Array = _party_cards if _page == Page.PARTY else _cards if _page == Page.MODES else (_map_sport_cards if _page == Page.SPORT else (_map_cards if _page == Page.MAPS else _race_cards))
				if not list.is_empty():
					(list[0] as Control).grab_focus()
					get_viewport().set_input_as_handled()
				return
	var esc := e.is_action_pressed("ui_cancel") or (InputMap.has_action("pause") and e.is_action_pressed("pause"))
	if not esc or e.is_echo():
		return
	if _page in [Page.SETTINGS, Page.MODES, Page.SPORT, Page.PARTY, Page.RACES, Page.FREE, Page.RECORDS, Page.TUTO, Page.MAPS, Page.WEIGHT, Page.CUSTOM, Page.SHOP, Page.NET]:
		UI_SFX.play("back")
	if _page == Page.SETTINGS:
		_close_settings()
		get_viewport().set_input_as_handled()
	elif _page == Page.CUSTOM:
		_custom_back()
		get_viewport().set_input_as_handled()
	elif _page == Page.MODES or _page == Page.RECORDS or _page == Page.TUTO or _page == Page.WEIGHT or _page == Page.SHOP or _page == Page.NET:
		_show(Page.MAIN)
		get_viewport().set_input_as_handled()
	elif _page == Page.RACES and _race_fmt_pick != "":
		_race_back()
		get_viewport().set_input_as_handled()
	elif _page == Page.MAPS or _page == Page.RACES:
		_show(Page.SPORT)
		get_viewport().set_input_as_handled()
	elif _page == Page.SPORT:
		_show(Page.PARTY)
		get_viewport().set_input_as_handled()
	elif _page == Page.PARTY:
		_party_back()
		get_viewport().set_input_as_handled()
	elif _page == Page.FREE:
		_show(Page.SPORT)
		get_viewport().set_input_as_handled()
	elif _page == Page.PAUSE:
		_emit("resume")
		get_viewport().set_input_as_handled()

# --- Curseurs ----------------------------------------------------------------

func _sync_sliders() -> void:
	for f in _syncers:
		(f as Callable).call()
	if _meteo_ob != null and is_instance_valid(_meteo_ob):
		_meteo_ob.select(clampi(int(UITheme.sget("meteo", 4)), 0, _meteo_ob.item_count - 1))
	if _meteo_auto != null and is_instance_valid(_meteo_auto):
		_meteo_auto.set_pressed_no_signal(bool(UITheme.sget("meteo_auto", true)))
	if _fps_cb != null and is_instance_valid(_fps_cb):
		_fps_cb.set_pressed_no_signal(bool(UITheme.qget("show_fps", true)))
	if _music_cb != null and is_instance_valid(_music_cb):
		_music_cb.set_pressed_no_signal(bool(UITheme.sget("music_on", true)))
	if _sound_cb != null and is_instance_valid(_sound_cb):
		_sound_cb.set_pressed_no_signal(bool(UITheme.sget("sound_on", true)))
	for key in _sliders:
		var sl: HSlider = _sliders[key]
		sl.set_value_no_signal(float(UITheme.sget(key, sl.min_value)))
		_update_value_label(key, sl.value)

func _on_slider(v: float, key: String) -> void:
	_update_value_label(key, v)
	if not _dragging.get(key, false):
		UITheme.sset(key, v)

func _on_drag_end(changed: bool, key: String) -> void:
	_dragging[key] = false
	if changed:
		UITheme.sset(key, (_sliders[key] as HSlider).value)

func _update_value_label(key: String, v: float) -> void:
	var l: Label = _values.get(key)
	if l == null:
		return
	match key:
		"wind_kts":
			l.text = "%d nds" % roundi(v)
			if _chip != null:
				_chip.color = UITheme.wind_color(v)
		"wind_from_deg":
			l.text = "%d° %s" % [roundi(v), UITheme.cardinal(v)]
		"gust_pct":
			l.text = "%d %%" % roundi(v)
		"swell_m":
			l.text = UITheme.fr(v) + " m"
		"mouse_sens":
			l.text = UITheme.fr(v, 2)

# --- Fond --------------------------------------------------------------------

func _draw() -> void:
	var vp := size
	if _page == Page.SETTINGS:
		# dégradé sombre léger depuis la gauche, comme l'écran Matériel (vers la droite)
		var c0 := Color(0.0, 0.02, 0.05, 0.55 if BLUR_ON else 0.3)
		var c1 := Color(0.0, 0.02, 0.05, 0.2 if BLUR_ON else 0.0)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
			PackedColorArray([c0, c1, c1, c0]))
	elif _page == Page.CUSTOM and CUSTOM_SEA:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.02, 0.05, 0.22))   # léger voile : la mer reste nette
	elif _page == Page.MAIN or _page == Page.CUSTOM or _page == Page.SHOP:
		pass   # MAIN : dégradés de home_screen.gd ; CUSTOM et SHOP : flou de la pause (_pause_blur)
	elif _page == Page.PAUSE:
		var q0 := Color(0.0, 0.02, 0.05, 0.62)
		var q1 := Color(0.0, 0.02, 0.05, 0.0)
		var qx := vp.x * 0.5
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(qx, 0), Vector2(qx, vp.y), Vector2(0, vp.y)]),
			PackedColorArray([q0, q1, q1, q0]))
	elif _page != Page.NONE and not BLUR_ON:   # avec le flou, pas de voile en plus
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.01, 0.025, 0.05, 0.6))


## Tuile de météo (page FREE) : parallélogramme penché comme les vignettes, bande de la
## couleur du vent à gauche, gros chiffre en nœuds, nom du temps, force, mer et rafales.
## lv vide = tirage au hasard (18 à 30 nds).
class _MeteoTile extends Button:
	var lv: Dictionary = {}
	var sc := 1.0
	var _hot := 0.0

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		toggled.connect(func(_on: bool) -> void: queue_redraw())

	func _process(dt: float) -> void:
		var target := 1.0 if (is_hovered() or has_focus()) else 0.0
		var n := move_toward(_hot, target, dt * 6.0)
		if n != _hot:
			_hot = n
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := h * UITheme.BUTTON_SKEW * 0.5
		var on := button_pressed
		var pts := PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)])
		var a0 := 0.34 if on else 0.1 + 0.1 * _hot
		var a1 := 0.12 if on else 0.02 + 0.04 * _hot
		var c0 := Color(1, 1, 1, a0)
		var c1 := Color(1, 1, 1, a1)
		draw_polygon(pts, PackedColorArray([c0, c1, c1, c0]))
		var kts := float(lv.get("kts", 24.0))
		# tout en blanc (remi 13 déc. : les couleurs par force de vent font "IA") ; la bande
		# de gauche et la jauge s'allument quand la tuile est choisie ou survolée
		var wc := Color(1, 1, 1, 0.95 if on else 0.3 + 0.35 * _hot)
		# bande de gauche (même pente)
		var bw := 7.0 * sc
		draw_colored_polygon(PackedVector2Array([Vector2(k, 0), Vector2(k + bw, 0), Vector2(bw, h), Vector2(0, h)]), wc)
		var x := k * 0.6 + 22.0 * sc
		var big := UITheme.font_title()
		var white := Color(1, 1, 1, 1.0 if on else 0.92)
		if lv.is_empty():
			UITheme.text(self, big, Vector2(x, h * 0.52), "?", int(h * 0.42), white)
			UITheme.text(self, UITheme.font_caps(2), Vector2(x, h * 0.72), "ALÉATOIRE", int(15 * sc), white)
			UITheme.text(self, UITheme.font(), Vector2(x - k * 0.25, h * 0.88), "18 à 30 nds", int(14 * sc), Color(1, 1, 1, 0.7))
		else:
			var num := str(roundi(kts))
			var fs := int(h * 0.42)
			var nw := UITheme.text(self, big, Vector2(x, h * 0.52), num, fs, white)
			UITheme.text(self, UITheme.font_caps(2), Vector2(x + nw + 6.0 * sc, h * 0.52), "NDS", int(13 * sc), Color(1, 1, 1, 0.75))
			UITheme.text(self, UITheme.font_caps(2), Vector2(x, h * 0.72), str(lv.get("name", "")).to_upper(), int(15 * sc), white)
			var info := "Force %s · houle %s m" % [str(lv.get("bf", "")), UITheme.fr(float(lv.get("swell", 0.0)))]
			UITheme.text(self, UITheme.font(), Vector2(x - k * 0.25, h * 0.88), info, int(14 * sc), Color(1, 1, 1, 0.7))
			# force du vent (remi 13 déc.) : vraie jauge horizontale, remplie selon le vent (0 à 50 nds),
			# posée à droite du chiffre, dans la pente de la tuile
			var gx0 := x + nw + 46.0 * sc
			var gx1 := w - k * 0.5 - 18.0 * sc
			var gy := h * 0.52 - 10.0 * sc
			var gh := 6.0 * sc
			if gx1 - gx0 > 30.0 * sc:
				var fr := clampf(kts / 50.0, 0.04, 1.0)
				var gsk := gh * 0.5
				draw_colored_polygon(PackedVector2Array([Vector2(gx0 + gsk, gy), Vector2(gx1 + gsk, gy), Vector2(gx1, gy + gh), Vector2(gx0, gy + gh)]), Color(1, 1, 1, 0.14))
				var gxf := lerpf(gx0, gx1, fr)
				draw_colored_polygon(PackedVector2Array([Vector2(gx0 + gsk, gy), Vector2(gxf + gsk, gy), Vector2(gxf, gy + gh), Vector2(gx0, gy + gh)]), Color(1, 1, 1, 0.9 if on else 0.6 + 0.25 * _hot))
		if on:
			var ub := 4.0 * sc
			draw_colored_polygon(PackedVector2Array([Vector2(k * 0.1, h - ub), Vector2(w - k * 0.9, h - ub), Vector2(w - k, h), Vector2(0, h)]), Color.WHITE)


## Tuile de réglage de la page des courses : parallélogramme comme les tuiles météo, avec un
## petit dessin selon le réglage (silhouettes de planchistes, écran coupé, fantôme, jauge de
## niveau, rangée de voiles, vignette de la map). Sélection : plus claire + liseré blanc en bas.
class _OptTile extends Button:
	var kind := ""
	var val = null
	var locked := false   # map verrouillée : grisée, cadenas, pas cliquable
	var label := ""
	var sub := ""
	var sc := 1.0
	var texs: Array = []
	var _hot := 0.0

	func _ready() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		toggled.connect(func(_on: bool) -> void: queue_redraw())

	func _process(dt: float) -> void:
		var target := 1.0 if ((is_hovered() or has_focus()) and not locked) else 0.0
		var n := move_toward(_hot, target, dt * 6.0)
		if n != _hot:
			_hot = n
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := h * UITheme.BUTTON_SKEW * 0.5
		var on := button_pressed
		var pts := PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)])
		var white := Color(1, 1, 1, 1.0 if on else 0.9)
		if kind == "map" and not texs.is_empty():
			_draw_map(pts, w, h, k, on)
		else:
			var a0 := 0.34 if on else 0.1 + 0.1 * _hot
			var a1 := 0.12 if on else 0.02 + 0.04 * _hot
			draw_polygon(pts, PackedColorArray([Color(1, 1, 1, a0), Color(1, 1, 1, a1), Color(1, 1, 1, a1), Color(1, 1, 1, a0)]))
		var icon_c := Vector2(w * 0.5, h * 0.33)
		var ink := Color(1, 1, 1, 0.95 if on else 0.72 + 0.2 * _hot)
		var ss := h * 0.4
		match kind:
			"players":
				if val:
					# deux planchistes, l'écran coupé en deux par un trait
					_sail(icon_c + Vector2(-0.42, 0) * ss, ss, ink)
					_sail(icon_c + Vector2(0.42, 0) * ss, ss, ink)
					draw_line(icon_c + Vector2(0, -0.6) * ss, icon_c + Vector2(0, 0.6) * ss, Color(ink, 0.5), 1.5 * sc)
				else:
					_sail(icon_c, ss, ink)
			"type":
				if val:
					# fantôme : silhouette translucide décalée derrière le planchiste
					_sail(icon_c + Vector2(-0.4, 0) * ss, ss, Color(ink, 0.28))
					_sail(icon_c + Vector2(0.2, 0) * ss, ss, ink)
				else:
					_sail(icon_c + Vector2(-0.25, 0) * ss, ss, ink)
					_flag(icon_c + Vector2(0.45, -0.55) * ss, 0.3 * ss, ink)
			"count":
				# gros chiffre + jauge de 9 cases (les cases pleines = nombre d'IA)
				var n := int(val)
				var x0 := k * 0.7 + 16.0 * sc
				UITheme.text(self, UITheme.font_title(), Vector2(x0, h * 0.5), str(n), int(h * 0.42), white)
				_gauge(Vector2(x0, h * 0.62), w - x0 - k - 16.0 * sc, 7.0 * sc, 9, n, ink)
			"level":
				UITheme.text(self, UITheme.font_title(), Vector2(w * 0.5, h * 0.5), label.to_upper(), int(19 * sc), white, 0)
				var gw := minf(w * 0.62, 120.0 * sc)
				_gauge(Vector2(w * 0.5 - gw * 0.5, h * 0.64), gw, 7.0 * sc, 3, int(val), ink)
		# libellé (et sous-titre) en bas
		if kind == "map":
			UITheme.text(self, UITheme.font_title(), Vector2(k * 0.35 + 14.0 * sc, h - 14.0 * sc - (16.0 * sc if sub != "" else 0.0)), label.to_upper(), int(20 * sc), white)
			if sub != "":
				UITheme.text(self, UITheme.font(), Vector2(k * 0.2 + 14.0 * sc, h - 12.0 * sc), sub, int(13 * sc), Color(1, 1, 1, 0.75))
		elif kind == "count":
			UITheme.text(self, UITheme.font_caps(2), Vector2(k * 0.3 + 16.0 * sc, h * 0.86), "PLANCHISTES IA", int(12 * sc), Color(1, 1, 1, 0.7))
		elif kind != "level":
			UITheme.text(self, UITheme.font_title(), Vector2(w * 0.5, h * 0.74), label.to_upper(), int(17 * sc), white, 0)
			if sub != "":
				UITheme.text(self, UITheme.font(), Vector2(w * 0.5, h * 0.9), sub, int(13 * sc), Color(1, 1, 1, 0.7), 0)
		if on:
			var ub := 4.0 * sc
			draw_colored_polygon(PackedVector2Array([Vector2(k * 0.1, h - ub), Vector2(w - k * 0.9, h - ub), Vector2(w - k, h), Vector2(0, h)]), Color.WHITE)

	## Vignette(s) de la map dans le parallélogramme ; Shuffle = les maps en bandes + « ? ».
	func _draw_map(pts: PackedVector2Array, w: float, h: float, k: float, on: bool) -> void:
		var n := texs.size()
		for i in n:
			var x0 := w * float(i) / float(n)
			var x1 := w * float(i + 1) / float(n)
			# bande i du parallélogramme
			var poly := PackedVector2Array([
				Vector2(maxf(x0, 0.0) + k * (1.0 - 0.0) * (1.0 if i == 0 else 1.0), 0), Vector2(x1 + (k if i < n - 1 else 0.0), 0),
				Vector2(x1 - (0.0 if i < n - 1 else k), h), Vector2(x0, h)])
			if i > 0:
				poly[0] = Vector2(x0 + k, 0)
			var tex: Texture2D = texs[i]
			var ts := tex.get_size()
			var bw := x1 - x0 + k
			var span_u := clampf((bw / h) / (ts.x / ts.y), 0.05, 1.0)
			var uvs := PackedVector2Array()
			for p in poly:
				var u := 0.5 + ((p.x - x0) / maxf(bw, 1.0) - 0.5) * span_u
				var vv := 0.5 + (p.y / h - 0.5) * minf(1.0, (ts.x / ts.y) / maxf(bw / h, 0.01))
				uvs.append(Vector2(u, vv))
			var dim := 1.0 if on else 0.62 + 0.25 * _hot
			if locked:
				dim = 0.32
			draw_colored_polygon(poly, Color(dim, dim, dim), uvs, tex)
		# ombre en bas pour lire le nom
		var c0 := Color(0, 0, 0, 0.0)
		var c1 := Color(0, 0, 0, 0.7)
		var y0 := h * 0.35
		draw_polygon(PackedVector2Array([Vector2(k * 0.65, y0), Vector2(w - k * 0.35, y0), Vector2(w - k, h), Vector2(0, h)]),
			PackedColorArray([c0, c0, c1, c1]))
		if on:
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(1, 1, 1, 0.9), 2.0)
		if locked:
			ModeCard.draw_lock(self, Vector2(w * 0.5, h * 0.36), h * 0.26, Color(1, 1, 1, 0.85))

	## Planchiste vu de côté : planche, mât, voile triangulaire. s = hauteur.
	func _sail(c: Vector2, s: float, col: Color) -> void:
		var top := c + Vector2(-0.06, -0.55) * s
		var foot := c + Vector2(0.0, 0.42) * s
		var clew := c + Vector2(0.36, 0.3) * s
		draw_colored_polygon(PackedVector2Array([top, clew, foot]), col)
		draw_line(c + Vector2(-0.34, 0.52) * s, c + Vector2(0.42, 0.52) * s, col, maxf(1.5, 0.07 * s))

	## Jauge horizontale en cases parallélogrammes : n cases, les « filled » premières pleines.
	func _gauge(p: Vector2, wid: float, hh: float, n: int, filled: int, col: Color) -> void:
		var gap := 3.0 * sc
		var cw := (wid - gap * float(n - 1)) / float(n)
		var sk := hh * 0.5
		for i in n:
			var x := p.x + float(i) * (cw + gap)
			var poly := PackedVector2Array([Vector2(x + sk, p.y), Vector2(x + cw + sk, p.y), Vector2(x + cw, p.y + hh), Vector2(x, p.y + hh)])
			draw_colored_polygon(poly, col if i < filled else Color(1, 1, 1, 0.16))

	## Petit drapeau à damier (course normale).
	func _flag(c: Vector2, s: float, col: Color) -> void:
		draw_line(c + Vector2(0, 0), c + Vector2(0, s * 2.2), col, maxf(1.2, 0.1 * s))
		var q := s * 0.5
		for i in 3:
			for j in 2:
				var r := Rect2(c + Vector2(float(i) * q, float(j) * q), Vector2(q, q))
				if (i + j) % 2 == 0:
					draw_rect(r, col)
				else:
					draw_rect(r, col, false, 1.0)
