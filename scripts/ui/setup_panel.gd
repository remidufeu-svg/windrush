class_name SetupPanel
extends Control
## Réglage du matériel : voile, bordure, aileron, pied de mât.
## Occupe la moitié droite de l'écran ; la moitié gauche reste libre pour la vue 3D en gros plan.

signal focus_part(name: String)
signal done
signal back
## remi 18 déc. : lien « SURF SHOP » (menu uniquement, pas en pleine session)
signal shop
## remi 20 déc. : STUDIO PHOTO du matériel (photo_studio.gd), ouvert depuis MY RACK
signal studio
## remi 19 déc. : bouton CUSTOMISER d'un objet de l'atelier -> espace de personnalisation (id d'onglet de CustomPage, nom)
signal customize(tab: int, title: String)

# remi 20h57 : plus de tailles, petites voiles comprises (sur deux rangées de 7)
const SailSizes := preload("res://scripts/core/sail_sizes.gd")
const SAIL_SIZES := [3.3, 3.7, 4.0, 4.2, 4.5, 4.7, 5.0, 5.3, 5.8, 6.3, 6.8, 7.3, 7.8, 8.4]
const FIN_SIZES := [36.0, 40.0, 44.0, 48.0]
const ShopData := preload("res://scripts/core/shop.gd")   # BOUTIQUE
const RackWorkshop := preload("res://scripts/ui/rack_workshop.gd")
const HomeScreenScript := preload("res://scripts/ui/home_screen.gd")
## remi 17 déc. : plus de marque dans les noms, juste la famille
const BOARD_LABELS := {"slalom": "SLALOM", "bernard": "BERNARD", "rocket": "FREERIDE", "wave": "WAVE", "foil": "FOIL"}
## Ailes avant du foil (cm²), voir Gear.FOIL_SIZES.
const WING_SIZES := [1250.0, 1450.0, 1750.0, 2000.0]
## Une ligne par famille (remi 13 déc.) : ce qui change vraiment sur l'eau.
const BOARD_HINTS := {
	"slalom": "Slalom : la plus rapide, nez qui vole, décolle facilement du clapot. Large en virage et nerveuse.",
	"bernard": "Bernard : slalom de course, la plus rapide de toutes. Encore plus nerveuse et large en virage que la slalom.",
	"rocket": "Freeride : colle à l'eau, déjauge tôt, stable et tolérante. Moins rapide qu'une slalom.",
	"wave": "Vague : courte et vive, tourne serré, saute haut et file sur la face des vagues. Lente en ligne droite.",
	"foil": "Foil : vole au-dessus de l'eau dès 8 à 10 nœuds de vitesse, très rapide et silencieuse. Technique : {saut} cabre, il faut doser la hauteur.",
}
const SAIL_LABELS := {"slalom": "SHOTSAIL FREERIDE", "race": "SHOTSAIL RACE CAM", "rafale": "SHOTSAIL SLALOM CAM", "foil": "SHOTSAIL FOIL RACE", "wave": "SHOT WAVE"}

var _s := 1.0
var _built_h := -1.0
var _estimator: Callable
var _est: Dictionary = {}

var _sail_btns: Array = []
var _fin_btns: Array = []
var _wing_btns: Array = []
var _wing_box: VBoxContainer
var _board_btns: Dictionary = {}  # modèle -> Button
var _vol_btns: Array = []         # volumes de la planche choisie (textes posés par _sync)
var _rig_btns: Dictionary = {}    # modèle -> Button
var _outhaul: HSlider
var _mast: HSlider
var _boom: HSlider
## Réglages fins (bordure, aileron, pied de mât, wishbone) dépliés ou non, gardé entre deux ouvertures.
static var _fine_open := false
var _hints: Dictionary = {}       # part -> Label
var _values: Dictionary = {}      # part -> Label
var _wind_label: Label
var _power: _PowerGauge
var _stats: Dictionary = {}       # clé -> Label ou _Meter
var _refresh_queued := false
var _forecast_src: Callable
var _fc: _ForecastStrip
var _ctx_title := ""
var _sail_lock := 0.0
var _board_lock := ""   # Foil Race : planche imposée, les autres boutons sont grisés
var _ctx_label: Label
var _go_btn: Button
var _fins: Control
var _shop_btns: Array = []
var _show_shop := true
var _rack := false              # MY RACK (accueil) : atelier + CUSTOMISER ; sinon MY SETUP : tailles et réglages
const SetupBgScript := preload("res://scripts/ui/setup_bg.gd")
var _workshop: Control        # atelier 3D (rack_workshop.gd), null en wingfoil
var _slots: Array = []        # [_SlotRow]
# setup_maquette_e : sous-titre par défaut de MY SETUP (contexte vide = depuis l'accueil)
var _ctx_default := ""
var _thumbs := {}
var _groups: Array = []       # VBoxContainer par emplacement
var _slot := 0
var _sport := "windsurf"      # windsurf | windfoil | wingfoil : chaque sport a ses emplacements (remi 18 déc.)
var _holder: Control          # groupes d'options des autres sports (cachés)
var _card_perf: Control
var _w_m2_btns: Array = []
var _w_board_btns: Array = []
var _w_foil_btns: Array = []
## Wingfoil : 0 = réglage seul selon le vent (WingMode.gear_for).
const WING_M2 := [0.0, 3.0, 4.0, 5.0, 6.0, 7.0]
const WING_BOARD := [0.0, 85.0, 105.0, 125.0]
const WING_FOIL := [0.0, 1100.0, 1500.0, 1900.0, 2400.0]
var _perf_title: Label
const RIDER_KG := 70.0  # poids des IA (Windsurfer.RIDER_KG) ; le joueur : Settings.rider_kg

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	resized.connect(_on_resized)
	visibility_changed.connect(func() -> void:
		if visible:
			_sync()
			_refresh())
	var st := UITheme.settings()
	if st != null and st.has_signal("changed"):
		st.connect("changed", _on_setting_changed)
	_build()

# --- API (contrat) -------------------------------------------------------

## c.call() -> {plane_min_kts, top_speed_kts, control, power, power_label, upwind, early_planing}
func set_estimator(c: Callable) -> void:
	_estimator = c
	_refresh()

## c.call() -> {"rows": [{hour, wind, gust, dir, swell, temp}], "now": index}
func set_forecast_source(c: Callable) -> void:
	_forecast_src = c

## Contexte de lancement : nom du mode et de la map, voile imposée (0 = libre).
func set_context(title: String, sail_lock: float, board_lock: String = "") -> void:
	_ctx_title = title
	_sail_lock = sail_lock
	_board_lock = board_lock
	if _ctx_label != null:
		_ctx_label.text = title if title != "" else _ctx_default
		_ctx_label.visible = _ctx_label.text != ""
	_sync()
	_refresh_forecast()

## Texte du bouton principal (NAVIGUER, ou VALIDER quand on vient de l'accueil).
func set_go_label(t: String) -> void:
	if _go_btn != null:
		_go_btn.text = t.to_upper()

## Le lien SURF SHOP n'a de sens que depuis le menu.
func set_shop_visible(on: bool) -> void:
	_show_shop = on
	if _workshop != null:
		_workshop.call("set_shop_visible", on)
	for b in _shop_btns:
		(b as Control).visible = on

## Ouvre l'écran (raccourci : visible = true fait la même chose).
func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# --- Construction -----------------------------------------------------------

func _on_resized() -> void:
	if absf(size.y - _built_h) > 1.0 and is_inside_tree():
		_build()
		_sync()
		_refresh()

func _p(v: float) -> float:
	return v * _s

func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	return l

func _hint() -> Label:
	var l := _label("", "DimLabel")
	l.visible = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", UITheme.px(15, _s))
	l.custom_minimum_size = Vector2(_p(200), 0)
	return l

func _section(v: VBoxContainer, title: String, part: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := _label(title.to_upper(), "CapsLabel")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var val := _label("", "ValueLabel")
	h.add_child(val)
	_values[part] = val
	v.add_child(h)
	return h

func _segmented(v: VBoxContainer, values: Array, fmt: Callable, part: String, per_row: int = 99) -> Array:
	var h: HBoxContainer = null
	var grp := ButtonGroup.new()
	var out: Array = []
	for i in values.size():
		var x = values[i]
		if not _size_ok(part, float(x)):
			continue          # BOUTIQUE : seulement les tailles possédées
		if out.size() % per_row == 0:
			if h != null:
				v.add_child(h)
			h = HBoxContainer.new()
			h.add_theme_constant_override("separation", roundi(_p(6)))
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = fmt.call(x)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(34))
		b.pressed.connect(_on_choice.bind(part, float(x)))
		b.set_meta("v", float(x))
		h.add_child(b)
		out.append(b)
	if h != null:
		v.add_child(h)
	return out

## Taille de foil ou de wing possédée (SURF SHOP) ? AUTO (0) et les voiles de windsurf restent permis.
func _size_ok(part: String, x: float) -> bool:
	var key := str({"wing": "foil_cm2", "w_m2": "wing_m2", "w_board": "wing_board_l", "w_foil": "wing_foil_cm2"}.get(part, ""))
	return key == "" or ShopData.size_owned(key, x)


func _slider(v: VBoxContainer, _left: String, _right: String, part: String) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.custom_minimum_size = Vector2(0, _p(24))
	sl.value_changed.connect(_on_slide.bind(part))
	sl.drag_started.connect(func() -> void: focus_part.emit(part))
	v.add_child(sl)
	return sl

## MY RACK (true, depuis l'accueil) ou MY SETUP (false, avant la partie). À poser avant set_sport / open.
func set_rack(on: bool) -> void:
	if on == _rack:
		return
	_rack = on
	queue_redraw()
	if is_inside_tree() and _built_h > 0.0:
		_build()
		_sync()

## Sport dont on règle le matériel : les emplacements changent (windsurf : planche, voile, aileron ;
## windfoil : planche, foil, voile ; wingfoil : wing, planche, foil).
func set_sport(sp: String) -> void:
	if sp == _sport:
		return
	_sport = sp
	if is_inside_tree() and _built_h > 0.0:
		_build()
		_sync()

## Vue 3D de réglage (planche et voile montées, sans tréteaux) : tout sauf MY RACK de l'accueil.
func uses_stage() -> bool:
	return not (_rack and _sport != "wingfoil")

## Fond flou et assombri, le même que CUSTOM et la pause : lecture de l'écran en mip flou.
func _make_blur() -> ColorRect:
	return GameMenu.make_blur()

func _build() -> void:
	for c in get_children():
		c.queue_free()
	_sail_btns.clear()
	_fin_btns.clear()
	_hints.clear()
	_values.clear()
	_stats.clear()
	_slots.clear()
	_groups.clear()
	_wing_box = null
	_wing_btns.clear()
	_w_m2_btns.clear()
	_w_board_btns.clear()
	_w_foil_btns.clear()
	_vol_btns.clear()
	_board_btns.clear()
	_rig_btns.clear()
	_slot = 0
	_workshop = null
	_shop_btns.clear()
	_s = UITheme.ui_scale(self)
	_built_h = size.y
	theme = UITheme.make(_s)
	_whiten(theme, _s)
	queue_redraw()
	if not uses_stage() and not (_rack and GameMenu.ALL_BLUE):
		add_child(_make_blur())

	# remi 18 déc. : écran MY RACK refait. Liste des emplacements à gauche (planche, voile,
	# aileron, réglages fins) avec les choix de l'emplacement sélectionné dessous, performances et
	# prévisions à droite, le rider au centre. Boutons penchés à fond dégradé comme partout.
	var lc := VBoxContainer.new()
	lc.anchor_left = 0.0
	lc.anchor_top = 0.0
	lc.anchor_bottom = 1.0
	lc.offset_left = _p(64)
	# atelier 3D (remi 19 déc.) : la colonne de gauche prend toute la place jusqu'aux performances
	var ws_on := _sport != "wingfoil" and _rack   # atelier : MY RACK seulement ; MY SETUP = vue 3D de réglage
	var rack_on := _rack and ws_on
	if ws_on:
		lc.anchor_right = 1.0
		lc.offset_right = -_p(64) if rack_on else -(_p(64) + _p(470) + _p(48))
	else:
		lc.offset_right = _p(64) + _p(540)
	lc.offset_top = _p(48)
	lc.offset_bottom = -_p(40)
	if not rack_on:   # setup_maquette_e : colonne de la maquette 06 (x 110, 560 px), RETOUR en bas à gauche
		lc.offset_left = _p(80)
		lc.offset_right = _p(80) + _p(430)   # rack_centre_a : colonne plus étroite, on voit plus la planche
		lc.offset_top = _p(58)
		lc.offset_bottom = -_p(64) - _p(54) - _p(28)
	lc.add_theme_constant_override("separation", roundi(_p(7)))
	lc.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(lc)

	_ctx_default = "" if rack_on else "MY SETUP"
	_ctx_label = _label(_ctx_title if _ctx_title != "" else _ctx_default, "CapsLabel")
	_ctx_label.visible = _ctx_label.text != ""
	lc.add_child(_ctx_label)
	var ttl := _label("MY RACK" if rack_on else "TON MATÉRIEL", "HeaderLabel")
	ttl.add_theme_font_size_override("font_size", UITheme.px(68 if rack_on else 44, _s))
	lc.add_child(ttl)
	var sub := _label("Ton matériel, à personnaliser" if rack_on else "Ton équipement pour la prochaine session", "DimLabel")
	lc.add_child(sub)
	if not rack_on:   # setup_maquette_e : petit en-tête des pages JOUER (sous-titre bleu 20 px, titre 44 px)
		_ctx_label.add_theme_font_override("font", UITheme.font_caps(roundi(_p(3))))
		_ctx_label.add_theme_font_size_override("font_size", roundi(_p(20)))
		_ctx_label.add_theme_color_override("font_color", UITheme.TURQ)
		ttl.add_theme_font_override("font", UITheme.font_title(roundi(_p(1))))
		ttl.add_theme_font_size_override("font_size", roundi(_p(38)))
		sub.visible = false
	_wind_label = _label("", "DimLabel")
	_wind_label.visible = false
	lc.add_child(_wind_label)
	lc.add_child(_gap(10))

	ShopData.fix_selection()   # BOUTIQUE : un modèle non possédé repasse sur un modèle possédé
	# [titre, partie recadrée par la caméra, type de groupe d'options]
	var defs: Array
	match _sport:
		"windfoil":
			defs = [["PLANCHE", "board", "board"], ["FOIL", "wing", "foil"], ["VOILE", "sail", "sail"], ["RÉGLAGES FINS", "mastfoot", "fine"]]
		"wingfoil":
			defs = [["WING", "sail", "w_wing"], ["PLANCHE", "board", "w_board"], ["FOIL", "wing", "w_foil"]]
		_:
			defs = [["PLANCHE", "board", "board"], ["VOILE", "sail", "sail"], ["AILERON", "fin", "fin"], ["RÉGLAGES FINS", "mastfoot", "fine"]]
	var strip: Control = lc
	if ws_on:
		_workshop = RackWorkshop.new()
		_workshop.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_workshop.custom_minimum_size = Vector2(0, _p(380))
		_workshop.call("build", _s, _sport)
		_workshop.call("set_customizable", rack_on)
		_workshop.connect("picked", _on_workshop_pick)
		_workshop.connect("customize", func(tab: int, title: String) -> void: customize.emit(tab, title))
		_workshop.connect("shop", func() -> void: shop.emit())
		_workshop.connect("studio", func() -> void: studio.emit())
		lc.add_child(_workshop)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", roundi(_p(8)))
		lc.add_child(hb)
		strip = hb
		hb.visible = not rack_on
	for i in defs.size():
		var sr := _SlotRow.new()
		sr.sc = _s
		sr.title = str(defs[i][0])
		sr.part = str(defs[i][1])
		sr.set_meta("kind", str(defs[i][2]))
		sr.custom_minimum_size = Vector2(0, _p(66 if rack_on else 58))
		sr.thumb_on = not rack_on   # setup_maquette_e
		sr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sr.pressed.connect(_select_slot.bind(i))
		strip.add_child(sr)
		_slots.append(sr)
	lc.add_child(_gap(8))

	var opts := VBoxContainer.new()
	opts.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if ws_on else Control.SIZE_EXPAND_FILL
	if ws_on:
		opts.custom_minimum_size = Vector2(0, _p(200))
	opts.visible = not rack_on
	lc.add_child(opts)
	# tous les groupes sont construits ; ceux du sport choisi vont dans la colonne, les autres sont cachés
	_holder = Control.new()
	_holder.visible = false
	add_child(_holder)
	var gk := {}
	for kind in ["board", "sail", "fin", "fine", "foil", "w_wing", "w_board", "w_foil"]:
		var g := VBoxContainer.new()
		g.add_theme_constant_override("separation", roundi(_p(7)))
		gk[kind] = g
		_holder.add_child(g)
	for i in defs.size():
		var g: VBoxContainer = gk[str(defs[i][2])]
		_holder.remove_child(g)
		g.visible = i == 0
		opts.add_child(g)
		_groups.append(g)

	# --- PLANCHE : modèles possédés, volume, aile de foil
	var gb: VBoxContainer = gk["board"]
	# atelier : le choix du modèle se fait dans la vue 3D, ses boutons restent cachés (ils portent la logique)
	var dump := VBoxContainer.new()
	dump.visible = false
	_holder.add_child(dump)
	var gbm: VBoxContainer = dump if ws_on else gb
	_section(gbm, "Planches possédées", "board_model")
	if _sport == "windfoil":
		# planche de foil imposée par le sport : seul le volume se choisit
		var fl := _label("BABOU SKYFISH", "ValueLabel")
		gbm.add_child(fl)
		_add_shop_chip(gbm)
	else:
		var models: Array = []
		for mdl in UITheme.class_const("Gear", "BOARD_MODELS", ["slalom", "rocket", "wave"]):
			if str(mdl) != "foil" and str(mdl) != "wingfoil":
				models.append(mdl)
		_board_btns = _model_picker(gbm, "board_model", models, BOARD_LABELS, "board")
		_add_shop_chip(gbm)
	_hints["board_model"] = _hint()
	gbm.add_child(_hints["board_model"])
	gb.add_child(_gap(6))
	_section(gb, "Volume", "board_l")
	_vol_btns = _vol_row(gb)
	_hints["board_l"] = _hint()
	gb.add_child(_hints["board_l"])
	_wing_box = VBoxContainer.new()
	_wing_box.add_theme_constant_override("separation", roundi(_p(7)))
	(gk["foil"] as VBoxContainer).add_child(_wing_box)
	_section(_wing_box, "Aile de foil", "wing")
	_wing_btns = _segmented(_wing_box, WING_SIZES, func(x: float) -> String: return "%d cm²" % roundi(x), "wing")
	_hints["wing"] = _hint()
	_wing_box.add_child(_hints["wing"])

	# --- VOILE : modèles possédés, taille
	var gs: VBoxContainer = gk["sail"]
	var gsm: VBoxContainer = dump if ws_on else gs
	_section(gsm, "Voiles possédées", "sail_model")
	_rig_btns = _model_picker(gsm, "sail_model", UITheme.class_const("SailRig", "SAIL_MODELS", ["slalom", "race", "rafale"]), SAIL_LABELS, "sail")
	_add_shop_chip(gsm)
	_hints["sail_model"] = _hint()
	gsm.add_child(_hints["sail_model"])
	gs.add_child(_gap(6))
	_section(gs, "Taille de voile", "sail")
	_sail_btns = _segmented(gs, SAIL_SIZES, func(x: float) -> String: return UITheme.fr(x), "sail", 7)
	_hints["sail"] = _hint()
	gs.add_child(_hints["sail"])

	# --- AILERON
	var gf: VBoxContainer = gk["fin"]
	_section(gf, "Aileron", "fin")
	_fin_btns = _segmented(gf, FIN_SIZES, func(x: float) -> String: return "%d cm" % roundi(x), "fin")
	_hints["fin"] = _hint()
	gf.add_child(_hints["fin"])

	# --- RÉGLAGES FINS : bordure, pied de mât, wishbone
	var gx: VBoxContainer = gk["fine"]
	_section(gx, "Bordure", "outhaul")
	_outhaul = _slider(gx, "Molle", "Dure", "outhaul")
	_hints["outhaul"] = _hint()
	gx.add_child(_hints["outhaul"])
	gx.add_child(_gap(6))
	_section(gx, "Pied de mât", "mastfoot")
	_mast = _slider(gx, "Arrière", "Avant", "mastfoot")
	_hints["mastfoot"] = _hint()
	gx.add_child(_hints["mastfoot"])
	gx.add_child(_gap(6))
	_section(gx, "Hauteur du wishbone", "boom")
	_boom = _slider(gx, "Bas", "Haut", "boom")
	_hints["boom"] = _hint()
	gx.add_child(_hints["boom"])
	# --- WINGFOIL : wing, planche, foil (0 = réglé seul selon le vent)
	var gw: VBoxContainer = gk["w_wing"]
	_section(gw, "Surface de la wing", "w_m2")
	_w_m2_btns = _segmented(gw, WING_M2, func(x: float) -> String: return "AUTO" if x <= 0.0 else "%s m²" % UITheme.fr(x, 0), "w_m2")
	_hints["w_m2"] = _hint()
	gw.add_child(_hints["w_m2"])
	var gwb: VBoxContainer = gk["w_board"]
	_section(gwb, "Planche BABOU SKYWING", "w_board")
	_w_board_btns = _segmented(gwb, WING_BOARD, func(x: float) -> String: return "AUTO" if x <= 0.0 else "%d L" % roundi(x), "w_board")
	_hints["w_board"] = _hint()
	gwb.add_child(_hints["w_board"])
	var gwf: VBoxContainer = gk["w_foil"]
	_section(gwf, "Aile avant du foil", "w_foil")
	_w_foil_btns = _segmented(gwf, WING_FOIL, func(x: float) -> String: return "AUTO" if x <= 0.0 else "%d cm²" % roundi(x), "w_foil", 3)
	_hints["w_foil"] = _hint()
	gwf.add_child(_hints["w_foil"])
	_slots[0].selected = true

	# --- colonne de droite : FINS, performances, prévisions, actions
	_fins = HomeScreenScript._FinsChip.new()
	_fins.sc = _s
	_fins.anchor_left = 1.0
	_fins.anchor_right = 1.0
	_fins.offset_right = -_p(64)
	_fins.offset_left = _fins.offset_right - _p(640)
	_fins.offset_top = _p(44)
	_fins.offset_bottom = _p(44) + _p(70)
	add_child(_fins)

	var rc := VBoxContainer.new()
	rc.anchor_left = 1.0
	rc.anchor_right = 1.0
	rc.anchor_top = 0.0
	rc.anchor_bottom = 1.0
	rc.offset_right = -_p(64)
	rc.offset_left = -_p(64) - _p(470)
	rc.offset_top = _p(130)
	rc.offset_bottom = -_p(40) if rack_on else -_p(64)
	rc.add_theme_constant_override("separation", roundi(_p(8)))
	rc.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(rc)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = preload("res://scripts/ui/shop_style.gd").PANEL_DARK
	sb.set_content_margin_all(_p(18))
	card.add_theme_stylebox_override("panel", sb)
	rc.add_child(card)
	_card_perf = card
	if rack_on:
		card.visible = false
	card.visible = _sport != "wingfoil" and not rack_on
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", roundi(_p(6)))
	card.add_child(cv)
	cv.add_child(_label("PERFORMANCES", "CapsLabel"))
	_perf_title = _label("", "SubHeader")
	cv.add_child(_perf_title)
	_power = _PowerGauge.new()
	_power.s = _s
	_power.custom_minimum_size = Vector2(0, _p(70))
	cv.add_child(_power)
	_stat_number(cv, "plane_min_kts", "Vent mini pour planer")
	_stat_number(cv, "top_speed_kts", "Vitesse max")
	_stat_number(cv, "advised_sail", "Voile conseillée")
	cv.add_child(_gap(2))
	_stat_meter(cv, "turn", "Maniabilité")
	_stat_meter(cv, "jump", "Saut")
	_fc = _ForecastStrip.new()
	_fc.s = _s
	_fc.custom_minimum_size = Vector2(0, _p(230))
	rc.add_child(_fc)
	_fc.visible = not rack_on
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rc.add_child(spacer)
	# actions en bas à droite : RETOUR (gris) puis NAVIGUER (bleu) tout à droite
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", roundi(_p(12)))
	rc.add_child(foot)
	var bk := Button.new()
	bk.text = "RETOUR"
	bk.theme_type_variation = "BigButton"
	bk.custom_minimum_size = Vector2(_p(180), _p(54))
	bk.pressed.connect(func() -> void: back.emit())
	if rack_on:
		foot.add_child(bk)
	else:   # setup_maquette_e : RETOUR épinglé en bas à gauche comme sur les pages JOUER
		bk.anchor_left = 0.0
		bk.anchor_right = 0.0
		bk.anchor_top = 1.0
		bk.anchor_bottom = 1.0
		bk.offset_left = _p(110)
		bk.offset_right = _p(110) + _p(180)
		bk.offset_bottom = -_p(64)
		bk.offset_top = -_p(64) - _p(54)
		add_child(bk)
	_go_btn = Button.new()
	_go_btn.text = "NAVIGUER"
	_go_btn.theme_type_variation = "AccentButton"
	_go_btn.custom_minimum_size = Vector2(_p(260), _p(54)) if rack_on else Vector2(_p(380), _p(78))
	_go_btn.pressed.connect(func() -> void: done.emit())
	foot.add_child(_go_btn)
	_go_btn.visible = not rack_on
	upper_buttons(self)
	for b in _shop_btns:
		(b as Control).visible = _show_shop and _workshop == null
	if _workshop != null:
		_workshop.call("set_shop_visible", _show_shop)

## Choix de l'emplacement : affiche ses réglages dessous et recadre la vue 3D dessus.
func _select_slot(i: int) -> void:
	_slot = i
	for k in _slots.size():
		(_slots[k] as _SlotRow).selected = k == i
		(_slots[k] as _SlotRow).queue_redraw()
		(_groups[k] as Control).visible = k == i
	focus_part.emit((_slots[i] as _SlotRow).part)

## Clic sur un objet de l'atelier : même chemin que les anciens boutons de modèle (volume, Settings).
func _on_workshop_pick(kind: String, model: String) -> void:
	if kind == "board" and _board_lock != "" and model != _board_lock:
		return
	var d: Dictionary = _board_btns if kind == "board" else _rig_btns
	if d.has(model):
		(d[model] as Button).pressed.emit()
	for i in _slots.size():
		if str((_slots[i] as _SlotRow).get_meta("kind")) == kind:
			_select_slot(i)
			break
	_sync()

## Petit bouton « + SURF SHOP » à la suite d'une rangée de modèles possédés.
func _add_shop_chip(v: VBoxContainer) -> void:
	var b := Button.new()
	b.text = "+ SURF SHOP"
	b.theme_type_variation = "BigButton"
	b.custom_minimum_size = Vector2(0, _p(34))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void: shop.emit())
	_shop_btns.append(b)
	v.add_child(b)

## Texte des emplacements (nom et réglage en cours) et titre des performances.
func _refresh_slots() -> void:
	if _slots.is_empty():
		return
	var bm := str(UITheme.sget("board_model", "slalom"))
	var sm := str(UITheme.sget("sail_model", "slalom"))
	var vol := int(roundf(float(UITheme.static_call("Gear", "snap_volume", [bm, float(UITheme.sget("board_l", 0.0))], 0.0))))
	var sail := float(UITheme.sget("sail_m2", 7.8))
	if _sail_lock > 0.0:
		sail = _sail_lock
	for sr in _slots:
		var row := sr as _SlotRow
		if row.thumb_on:
			row.thumb = _slot_thumb(str(row.get_meta("kind", "")), bm, sm)
		match str(row.get_meta("kind", "")):
			"board":
				row.value = "%s  %d L" % [str(BOARD_LABELS.get(bm, bm)).to_upper(), vol]
			"sail":
				row.value = "%s  %s m²" % [str(SAIL_LABELS.get(sm, sm)), UITheme.fr(sail)]
			"fin":
				row.value = "%d cm" % roundi(float(UITheme.sget("fin_cm", 44.0)))
			"fine":
				row.value = "BORDURE  ·  PIED DE MÂT  ·  WISHBONE"
			"foil":
				row.value = "%d cm²" % roundi(float(UITheme.sget("foil_cm2", 1750.0)))
			"w_wing":
				var wm := float(UITheme.sget("wing_m2", 0.0))
				row.value = "AUTO" if wm <= 0.0 else "%s m²" % UITheme.fr(wm, 0)
			"w_board":
				var wl := float(UITheme.sget("wing_board_l", 0.0))
				row.value = "SKYWING  " + ("AUTO" if wl <= 0.0 else "%d L" % roundi(wl))
			"w_foil":
				var wf := float(UITheme.sget("wing_foil_cm2", 0.0))
				row.value = "AUTO" if wf <= 0.0 else "%d cm²" % roundi(wf)
	for sr in _slots:
		(sr as _SlotRow).queue_redraw()
	if _perf_title != null:
		_perf_title.text = "%s / %s m²" % [str(BOARD_LABELS.get(bm, bm)).to_upper(), UITheme.fr(sail)] if _sport != "windfoil" else "FOIL %d cm² / %s m²" % [roundi(float(UITheme.sget("foil_cm2", 1750.0))), UITheme.fr(sail)]

# setup_maquette_e : miniature d'un emplacement (images du SURF SHOP, assets/ui/shop). null = rien à montrer.
const THUMB_BOARD := {"rocket": "board_rocket", "slalom": "board_slalom", "bernard": "board_bernard", "wave": "board_wave", "foil": "board_foil"}
const THUMB_SAIL := {"slalom": "sail_freeride", "rafale": "sail_slalom", "race": "sail_race", "foil": "sail_foil", "wave": "sail_wave"}

static func _nearest(v: float, opts: Array) -> int:
	var best := int(opts[0])
	for o in opts:
		if absf(float(o) - v) < absf(float(best) - v):
			best = int(o)
	return best

func _slot_thumb(kind: String, bm: String, sm: String) -> Texture2D:
	var key := ""
	match kind:
		"board":
			key = str(THUMB_BOARD.get(bm, ""))
		"sail":
			key = str(THUMB_SAIL.get(sm, ""))
		"foil":
			key = "foil_%d" % _nearest(float(UITheme.sget("foil_cm2", 1750.0)), [1250, 1450, 1750, 2000])
		"w_wing":
			var wm := float(UITheme.sget("wing_m2", 0.0))
			key = "wing_%d" % _nearest(wm if wm > 0.0 else 5.0, [3, 4, 5, 6, 7])
		"w_board":
			var wl := float(UITheme.sget("wing_board_l", 0.0))
			key = "board_skywing_%d" % _nearest(wl if wl > 0.0 else 105.0, [85, 105, 125])
		"w_foil":
			var wf := float(UITheme.sget("wing_foil_cm2", 0.0))
			key = "wfoil_%d" % _nearest(wf if wf > 0.0 else 1900.0, [1100, 1500, 1900, 2400])
	if key == "":
		return null
	var path := "res://assets/ui/shop/" + key + ".png"
	if _thumbs.has(path):
		return _thumbs[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	_thumbs[path] = t
	return t

## Écran Matériel : tout en blanc (boutons, textes, curseurs) et police du titre
## (Barlow Condensed gras italique) pour les titres et les boutons. Angles vifs, penchés.
static func _whiten(t: Theme, s: float) -> void:
	var title := UITheme.font_num()
	t.set_font("font", "HeaderLabel", UITheme.font_title())
	t.set_font_size("font_size", "HeaderLabel", UITheme.px(48, s))
	t.set_color("font_color", "HeaderLabel", Color.WHITE)
	t.set_color("font_color", "AccentLabel", Color.WHITE)
	t.set_color("font_color", "CapsLabel", Color(1, 1, 1, 0.72))
	t.set_color("font_color", "ValueLabel", Color.WHITE)
	t.set_color("font_color", "DimLabel", Color(1, 1, 1, 0.66))
	t.set_color("font_color", "Label", Color.WHITE)
	# titres de colonne (CHOIX, ESTIMATION) : police du titre, blanc
	t.set_type_variation("SubHeader", "Label")
	t.set_font("font", "SubHeader", UITheme.font_title())
	t.set_font_size("font_size", "SubHeader", UITheme.px(28, s))
	t.set_color("font_color", "SubHeader", Color.WHITE)
	style_buttons(t, s, ["Button", "BigButton", "AccentButton"])
	for typ in ["Button", "BigButton", "AccentButton"]:
		t.set_font("font", typ, title)
		t.set_font_size("font_size", typ, UITheme.px(22 if typ != "Button" else 19, s))
	var fill := UITheme._flat(Color(1, 1, 1, 0.9), Color(0, 0, 0, 0), s, 0.0, 0.0, 0.0, 2.0)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_stylebox("separator", "HSeparator", UITheme._line_box(Color(1, 1, 1, 0.22), 1.0, s))
	style_sliders(t, s)

const BLUE := preload("res://scripts/ui/shop_style.gd").BLUE

## Boutons sans bordure : fond en dégradé léger (blanc translucide vers transparent),
## principal / sélectionné / focus en bleu électrique, texte blanc. Parallélogrammes penchés.
## compact < 1 : marges des boutons réduites (panneaux denses comme le Ciné Studio).
static func style_buttons(t: Theme, s: float, typs: Array, compact: float = 1.0) -> void:
	for typ in typs:
		var big: bool = typ != "Button"
		var mh: float = (26.0 if big else 16.0) * compact
		var mv: float = (13.0 if big else 8.0) * compact
		var accent: bool = typ == "AccentButton"
		var n := _GradBox.make(Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.03), s, mh, mv)
		var h := _GradBox.make(Color(1, 1, 1, 0.26), Color(1, 1, 1, 0.08), s, mh, mv)
		var on := _GradBox.make(BLUE, Color(BLUE.r, BLUE.g, BLUE.b, 0.78), s, mh, mv)
		var on_h := _GradBox.make(BLUE.lightened(0.15), Color(BLUE.r, BLUE.g, BLUE.b, 0.9), s, mh, mv)
		# choix sélectionné (bascule) : blanc, texte sombre ; seul le bouton principal est bleu
		var sel := _GradBox.make(Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.78), s, mh, mv)
		t.set_stylebox("normal", typ, on if accent else n)
		t.set_stylebox("hover", typ, on_h if accent else h)
		t.set_stylebox("pressed", typ, on if accent else sel)
		t.set_stylebox("hover_pressed", typ, on_h if accent else sel)
		t.set_stylebox("focus", typ, on if accent else _GradBox.make(Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.04), s, mh, mv))
		t.set_stylebox("disabled", typ, _GradBox.make(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.0), s, mh, mv))
		for c in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(c, typ, Color.WHITE)
		if not accent:
			t.set_color("font_pressed_color", typ, Color(0.04, 0.06, 0.1))
			t.set_color("font_hover_pressed_color", typ, Color(0.04, 0.06, 0.1))
		# texte des boutons : police du titre, gras
		t.set_font("font", typ, UITheme.font_num())
		t.set_color("font_disabled_color", typ, Color(1, 1, 1, 0.35))

## Texte de tous les boutons en MAJUSCULES (sauf les valeurs chiffrées : "5,8 m²", "44 cm").
static func upper_buttons(n: Node) -> void:
	if n is OptionButton:
		var ob := n as OptionButton
		for i in ob.item_count:
			ob.set_item_text(i, ob.get_item_text(i).to_upper())
		if ob.selected >= 0:
			ob.text = ob.get_item_text(ob.selected)
	elif n is Button:
		var b := n as Button
		if b.text != "" and not b.text.substr(0, 1).is_valid_int():
			b.text = b.text.to_upper()
	for c in n.get_children():
		upper_buttons(c)

## Curseurs : poignée en parallélogramme penché, piste fine ; interrupteurs penchés.
static func style_sliders(t: Theme, s: float) -> void:
	var g := _para_icon(UITheme.px(13, s), UITheme.px(24, s), Color.WHITE)
	var gh := _para_icon(UITheme.px(13, s), UITheme.px(24, s), BLUE.lightened(0.2))
	for typ in ["HSlider"]:
		t.set_icon("grabber", typ, g)
		t.set_icon("grabber_highlight", typ, gh)
		t.set_icon("grabber_disabled", typ, g)
	t.set_icon("checked", "CheckButton", switch_icon(true, s))
	t.set_icon("unchecked", "CheckButton", switch_icon(false, s))

## Parallélogramme plein penché vers la droite (même pente que les boutons).
static func _para_icon(w: int, h: int, col: Color) -> ImageTexture:
	var k := UITheme.BUTTON_SKEW * h * 0.5
	var W := w + ceili(k * 2.0)
	var img := Image.create(W, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var sh := k * (1.0 - 2.0 * (y + 0.5) / h) + k
		for x in W:
			var a := clampf(minf(x + 0.5 - sh, sh + w - (x + 0.5)) + 0.5, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(col.r, col.g, col.b, col.a * a))
	return ImageTexture.create_from_image(img)

## Interrupteur penché : piste en parallélogramme, curseur penché blanc (bleu quand actif).
static func switch_icon(on: bool, s: float) -> ImageTexture:
	var w := UITheme.px(40, s)
	var h := UITheme.px(18, s)
	var k := UITheme.BUTTON_SKEW * h * 0.5
	var W := w + ceili(k * 2.0)
	var img := Image.create(W, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var m := maxf(2.0, 2.0 * s)
	var kw := (h - 2.0 * m) * 1.1
	var x0 := (w - m - kw) if on else m
	var track := Color(BLUE.r, BLUE.g, BLUE.b, 0.9) if on else Color(1, 1, 1, 0.16)
	var knob := Color.WHITE if on else Color(1, 1, 1, 0.6)
	for y in h:
		var sh := k * (1.0 - 2.0 * (y + 0.5) / h) + k
		for x in W:
			var xx := x + 0.5 - sh
			if xx < 0.0 or xx > w:
				continue
			var c := track
			if y >= m and y < h - m and xx >= x0 and xx <= x0 + kw:
				c = knob
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

## Dégradé sombre léger qui fonce vers la droite, sous les réglages.
func _draw() -> void:
	var w := size.x
	var h := size.y
	if _rack and GameMenu.ALL_BLUE:   # home_blue_a : MY RACK = fond bleu dégradé + texture carte (l'atelier est dans sa SubViewport)
		draw_texture_rect(SetupBgScript.blue_tex(), Rect2(Vector2.ZERO, size), false)
		if ResourceLoader.exists("res://assets/ui/chart_tex.png"):
			var ct: Texture2D = load("res://assets/ui/chart_tex.png")
			var cc := maxf(w / ct.get_size().x, h / ct.get_size().y)
			var cr := ct.get_size() * cc
			draw_texture_rect(ct, Rect2((size - cr) * 0.5, cr), false, Color(1, 1, 1, 0.10))
	elif _rack and SetupBgScript.ON:   # setup_bg_a : MY RACK = fond du SURF SHOP (l'atelier est dans sa propre SubViewport)
		var bt: Texture2D = SetupBgScript.texture()
		if bt != null:
			var cs := maxf(w / bt.get_size().x, h / bt.get_size().y)
			var rs := bt.get_size() * cs
			draw_texture_rect(bt, Rect2((size - rs) * 0.5, rs), false, SetupBgScript.TINT)
			draw_rect(Rect2(Vector2.ZERO, size), SetupBgScript.VEIL)
	var c0 := Color(0.0, 0.02, 0.05, 0.0)
	var c1 := Color(0.0, 0.02, 0.05, 0.72)
	var xl := w * 0.34
	var xr := w * 0.68
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(xl, 0), Vector2(xl, h), Vector2(0, h)]),
		PackedColorArray([c1, c0, c0, c1]))
	draw_polygon(PackedVector2Array([Vector2(xr, 0), Vector2(w, 0), Vector2(w, h), Vector2(xr, h)]),
		PackedColorArray([c0, c1, c1, c0]))

## Deux boutons ou plus pour choisir un modèle (planche ou voile).
func _model_picker(v: VBoxContainer, key: String, models: Array, labels: Dictionary, part: String) -> Dictionary:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var out := {}
	if key == "board_model" or key == "sail_model":
		var owned: Array = []
		for m in models:
			if ShopData.model_owned(key, str(m)):
				owned.append(m)
		models = owned
	for mdl in models:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.text = str(labels.get(mdl, str(mdl).capitalize()))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(34))
		b.pressed.connect(func() -> void:
			focus_part.emit(part)
			if str(UITheme.sget(key, "")) != str(mdl):
				if key == "board_model":
					_fit_volume(str(mdl))
				UITheme.sset(key, str(mdl))
			_update_texts()
			_queue_refresh())
		h.add_child(b)
		out[str(mdl)] = b
	v.add_child(h)
	return out

## Garde le volume s'il existe dans la gamme du modèle, sinon prend son volume habituel.
func _fit_volume(mdl: String) -> void:
	var vols: Array = _volumes(mdl)
	var cur := float(UITheme.sget("board_l", 0.0))
	for v in vols:
		if absf(float(v) - cur) < 0.5:
			return
	UITheme.sset("board_l", float(UITheme.static_call("Gear", "default_volume", [mdl], 100.0)))

func _volumes(mdl: String) -> Array:
	var all = UITheme.class_const("Gear", "BOARD_VOLUMES", {})
	if all is Dictionary and all.has(mdl):
		return all[mdl]
	return []

func _vol_row(v: VBoxContainer) -> Array:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(_p(6)))
	var grp := ButtonGroup.new()
	var out: Array = []
	for i in 6:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _p(34))
		b.pressed.connect(func() -> void:
			var vols := _volumes(str(UITheme.sget("board_model", "slalom")))
			if i < vols.size():
				focus_part.emit("board")
				UITheme.sset("board_l", float(vols[i]))
				_update_texts()
				_queue_refresh())
		h.add_child(b)
		out.append(b)
	v.add_child(h)
	return out

func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, _p(h))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _stat_number(v: VBoxContainer, key: String, title: String) -> void:
	var h := HBoxContainer.new()
	var l := _label(title)
	l.add_theme_font_size_override("font_size", UITheme.px(15, _s))
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.66))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var val := _label("—", "ValueLabel")
	val.add_theme_font_size_override("font_size", UITheme.px(22, _s))
	h.add_child(val)
	v.add_child(h)
	_stats[key] = val

func _stat_meter(v: VBoxContainer, key: String, title: String) -> void:
	var l := _label(title.to_upper(), "CapsLabel")
	v.add_child(l)
	var mt := _Meter.new()
	mt.s = _s
	mt.custom_minimum_size = Vector2(0, _p(10))
	v.add_child(mt)
	_stats[key] = mt

# --- Synchronisation ----------------------------------------------------------

func _sync() -> void:
	if _outhaul == null:
		return
	var sail := float(UITheme.sget("sail_m2", 7.8))
	var fin := float(UITheme.sget("fin_cm", 44.0))
	var bm := str(UITheme.sget("board_model", "slalom"))
	for k in _board_btns:
		(_board_btns[k] as Button).set_pressed_no_signal(k == bm)
		(_board_btns[k] as Button).disabled = _board_lock != "" and k != _board_lock
	var vols := _volumes(bm)
	var bl := float(UITheme.static_call("Gear", "snap_volume", [bm, float(UITheme.sget("board_l", 0.0))], 0.0))
	for i in _vol_btns.size():
		var vb := _vol_btns[i] as Button
		vb.visible = i < vols.size()
		if i < vols.size():
			vb.text = "%d L" % roundi(float(vols[i]))
			vb.set_pressed_no_signal(absf(float(vols[i]) - bl) < 0.5)
	var sm := str(UITheme.sget("sail_model", "slalom"))
	for k in _rig_btns:
		(_rig_btns[k] as Button).set_pressed_no_signal(k == sm)
	if _sail_lock > 0.0:
		sail = _sail_lock
	for i in _sail_btns.size():
		var b := _sail_btns[i] as Button
		b.set_pressed_no_signal(absf(SAIL_SIZES[i] - sail) < 0.05)
		b.disabled = _sail_lock > 0.0
		b.visible = _sail_lock <= 0.0 and SailSizes.fits(sm, SAIL_SIZES[i])
	for b2 in _sail_btns:
		var line := (b2 as Button).get_parent() as Control
		line.visible = line.get_children().any(func(c: Node) -> bool: return (c as Control).visible)
	for i in _fin_btns.size():
		(_fin_btns[i] as Button).set_pressed_no_signal(absf(FIN_SIZES[i] - fin) < 0.5)
	var wg := float(UITheme.sget("foil_cm2", 1750.0))
	for i in _wing_btns.size():
		(_wing_btns[i] as Button).set_pressed_no_signal(absf(float((_wing_btns[i] as Button).get_meta("v")) - wg) < 1.0)
	for i in _w_m2_btns.size():
		(_w_m2_btns[i] as Button).set_pressed_no_signal(absf(float((_w_m2_btns[i] as Button).get_meta("v")) - float(UITheme.sget("wing_m2", 0.0))) < 0.05)
	for i in _w_board_btns.size():
		(_w_board_btns[i] as Button).set_pressed_no_signal(absf(float((_w_board_btns[i] as Button).get_meta("v")) - float(UITheme.sget("wing_board_l", 0.0))) < 0.5)
	for i in _w_foil_btns.size():
		(_w_foil_btns[i] as Button).set_pressed_no_signal(absf(float((_w_foil_btns[i] as Button).get_meta("v")) - float(UITheme.sget("wing_foil_cm2", 0.0))) < 1.0)
	if _fins != null:
		_fins.call("refresh")
	_outhaul.set_value_no_signal(float(UITheme.sget("outhaul", 0.5)))
	_mast.set_value_no_signal(float(UITheme.sget("mast_foot", 0.5)))
	_boom.set_value_no_signal(float(UITheme.sget("boom_h", 0.5)))
	if _workshop != null:
		_workshop.call("refresh")
	_update_texts()

func _on_setting_changed(key: String) -> void:
	if not visible:
		return
	if key in ["sail_m2", "outhaul", "fin_cm", "mast_foot", "wind_kts", "wind_from_deg", "gust_pct", "board_model", "board_l", "sail_model", "rider_kg", "boom_h", "foil_cm2", "wing_m2", "wing_board_l", "wing_foil_cm2"]:
		_sync()
		_queue_refresh()

func _on_choice(part: String, x: float) -> void:
	focus_part.emit({"w_m2": "sail", "w_board": "board", "w_foil": "wing"}.get(part, part))
	UITheme.sset({"sail": "sail_m2", "wing": "foil_cm2", "w_m2": "wing_m2", "w_board": "wing_board_l", "w_foil": "wing_foil_cm2"}.get(part, "fin_cm"), x)
	_update_texts()
	_queue_refresh()

func _on_slide(x: float, part: String) -> void:
	focus_part.emit(part)
	UITheme.sset({"outhaul": "outhaul", "boom": "boom_h"}.get(part, "mast_foot"), x)
	_update_texts()
	_queue_refresh()

func _queue_refresh() -> void:
	# main reconstruit le matériel sur Settings.changed : on lit l'estimation juste après.
	if not _refresh_queued:
		_refresh_queued = true
		call_deferred("_refresh")

func _refresh() -> void:
	_refresh_queued = false
	_est = {}
	if _estimator.is_valid():
		var r = _estimator.call()
		if r is Dictionary:
			_est = r
	_update_texts()
	_refresh_forecast()
	if _power == null:
		return
	_power.value = float(_est.get("power", 0.0))
	_power.label = str(_est.get("power_label", ""))
	_power.has_value = _est.has("power")
	_power.queue_redraw()
	var pm: Label = _stats.get("plane_min_kts")
	if pm != null:
		pm.text = ("%d nds" % roundi(float(_est.plane_min_kts))) if _est.has("plane_min_kts") else "—"
	var ts: Label = _stats.get("top_speed_kts")
	if ts != null:
		ts.text = ("%d nds" % roundi(float(_est.top_speed_kts))) if _est.has("top_speed_kts") else "—"
	for k in ["early_planing", "upwind", "control", "turn", "jump"]:
		var mt: _Meter = _stats.get(k)
		if mt != null:
			mt.value = clampf(float(_est.get(k, 0.0)), 0.0, 1.0)
			mt.queue_redraw()

# --- Textes d'explication -------------------------------------------------------

func _update_texts() -> void:
	if _wind_label == null:
		return
	_refresh_slots()
	var w := float(UITheme.sget("wind_kts", 18.0))
	var dir := float(UITheme.sget("wind_from_deg", 250.0))
	var g := float(UITheme.sget("gust_pct", 25.0))
	_wind_label.text = "Vent actuel : %d nds de %s, rafales à %d nds." % [roundi(w), UITheme.cardinal(dir), roundi(w * (1.0 + g / 100.0))]

	var sail := float(UITheme.sget("sail_m2", 7.8))
	if _sail_lock > 0.0:
		sail = _sail_lock
	var kg := float(UITheme.sget("rider_kg", 75.0))
	_set_value("weight", "%d kg" % roundi(kg))
	var bk := float(UITheme.sget("boom_h", 0.5))
	_set_value("boom", "%d cm" % roundi(lerpf(SailRig.BOOM_LO, SailRig.BOOM_HI, bk) * 100.0))
	var oh := float(UITheme.sget("outhaul", 0.5))
	var fin := float(UITheme.sget("fin_cm", 44.0))
	var mf := float(UITheme.sget("mast_foot", 0.5))
	_set_value("sail", UITheme.fr(sail) + " m²" + ("  ·  IMPOSÉE" if _sail_lock > 0.0 else ""))
	var adv: Label = _stats.get("advised_sail")
	if adv != null:
		adv.text = UITheme.fr(SailSizes.clamp_to(str(UITheme.sget("sail_model", "slalom")), advised_sail(kg, w))) + " m²"
	_set_value("outhaul", "%d %%" % roundi(oh * 100.0))
	_set_value("fin", "%d cm" % roundi(fin))
	_set_value("mastfoot", "%d %%" % roundi(mf * 100.0))

	# Modèles : fiches lues dans Gear.board_specs / SailRig.sail_specs
	var bm := str(UITheme.sget("board_model", "slalom"))
	var bs = UITheme.static_call("Gear", "board_specs", [bm, float(UITheme.sget("board_l", 0.0))], {})
	if bs is Dictionary and not bs.is_empty():
		var bl := float(bs.get("volume_l", 0.0))
		_set_value("board_model", str(bs.get("family", "")).to_upper())
		_set_hint("board_model", preload("res://scripts/core/keybinds.gd").subst(tr(str(BOARD_HINTS.get(bm, "")))))
		_set_value("board_l", "%d L  ·  %d × %d cm" % [roundi(bl), int(bs.get("length_cm", 0)), int(bs.get("width_cm", 0))])
		var dv := float(UITheme.static_call("Gear", "default_volume", [bm], bl))
		if bl + 0.5 < kg + 10.0:
			_set_hint("board_l", "Planche qui coule à l'arrêt : waterstart obligatoire, très vive au planing.")
		elif bl > dv + 5.0:
			_set_hint("board_l", "Plus de volume : déjauge plus tôt et plus stable, mais moins rapide et moins vive.")
		elif bl < dv - 5.0:
			_set_hint("board_l", "Moins de volume : plus vive et plus facile à tenir dans le vent fort, déjauge plus tard.")
		else:
			_set_hint("board_l", "Volume habituel de cette planche.")
	else:
		_set_value("board_model", "")
		_set_hint("board_model", "")
	var sm := str(UITheme.sget("sail_model", "slalom"))
	var ss = UITheme.static_call("SailRig", "sail_specs", [sm], {})
	if ss is Dictionary and not ss.is_empty():
		var spw := float(ss.get("power_mult", 1.0))
		_set_value("sail_model", ("+%d %% puissance" % roundi((spw - 1.0) * 100.0)) if spw > 1.005 else "")
		var sp: Array = []
		if spw > 1.005:
			sp.append("plus de puissance")
		if float(ss.get("top_speed_mult", 1.0)) > 1.005:
			sp.append("plus de vitesse")
		if float(ss.get("flutter_mult", 1.0)) < 0.95:
			sp.append("plus rigide, faseye moins")
		if sm == "wave":
			_set_hint("sail_model", "Voile de vague : 3 lattes, sans cambers, chute ouverte. Légère et maniable, moins de vitesse de pointe.")
		elif sp.is_empty():
			_set_hint("sail_model", "SHOTSAIL FREERIDE : tolérante et facile à régler.")
		else:
			_set_hint("sail_model", "Voile de course : %s." % ", ".join(sp))
	else:
		_set_value("sail_model", "")
		_set_hint("sail_model", "")

	var sail_t: String
	if sail <= 6.0:
		sail_t = "Petite voile : maniable et facile à tenir dans la brise, mais il faut du vent pour planer."
	elif sail <= 7.0:
		sail_t = "Voile polyvalente : bon compromis entre puissance et contrôle."
	elif sail <= 8.0:
		sail_t = "Grande voile : déjauge tôt dans le petit temps, plus physique quand ça rentre."
	else:
		sail_t = "Très grande voile : plane dans peu de vent, mais lourde à tenir dans les rafales."
	var pw := float(_est.get("power", 0.0))
	if _est.has("power"):
		if pw > 0.45:
			sail_t += " Ici, vous êtes surtoilé : prenez plus petit."
		elif pw < -0.45:
			sail_t += " Ici, vous êtes sous-toilé : prenez plus grand."
	_set_hint("sail", sail_t)

	if oh < 0.35:
		_set_hint("outhaul", "Bordure molle : plus de puissance pour déjauger, moins de vitesse de pointe.")
	elif oh > 0.65:
		_set_hint("outhaul", "Bordure dure : voile plate, rapide et contrôlable, mais moins de reprise.")
	else:
		_set_hint("outhaul", "Bordure moyenne : creux équilibré, bon réglage pour commencer.")

	var wg := float(UITheme.sget("foil_cm2", 1750.0))
	_set_value("wing", "%d cm²" % roundi(wg))
	var wm := float(UITheme.sget("wing_m2", 0.0))
	_set_value("w_m2", "AUTO" if wm <= 0.0 else "%s m²" % UITheme.fr(wm, 0))
	_set_hint("w_m2", "AUTO : la wing se choisit seule selon le vent (grande dans le petit temps, petite dans la brise).")
	var wl := float(UITheme.sget("wing_board_l", 0.0))
	_set_value("w_board", "AUTO" if wl <= 0.0 else "%d L" % roundi(wl))
	_set_hint("w_board", "Petit volume : plus vif et plus rapide. Grand volume : décolle tôt et pardonne.")
	var wf := float(UITheme.sget("wing_foil_cm2", 0.0))
	_set_value("w_foil", "AUTO" if wf <= 0.0 else "%d cm²" % roundi(wf))
	_set_hint("w_foil", "Grande aile : décolle tôt, stable mais lente. Petite aile : plus rapide, demande du vent.")
	if wg >= 1900.0:
		_set_hint("wing", "Grande aile : décolle très tôt et porte beaucoup, stable mais lente et freinée au large.")
	elif wg >= 1600.0:
		_set_hint("wing", "Aile polyvalente : décollage facile vers 9 nœuds de vitesse, bonne vitesse en vol.")
	elif wg >= 1400.0:
		_set_hint("wing", "Aile rapide : décolle plus tard, plus vive et plus rapide, demande du vent.")
	else:
		_set_hint("wing", "Petite aile de vitesse : décollage tardif, très rapide et nerveuse, pour la brise.")
	if fin >= 46.0:
		_set_hint("fin", "Grand aileron : déjauge plus tôt et remonte mieux, mais décroche moins vite au large et soulève la planche dans le clapot.")
	elif fin >= 42.0:
		_set_hint("fin", "Aileron moyen-grand : bonne remontée, appuis fermes. À réduire si la planche s'envole.")
	elif fin >= 38.0:
		_set_hint("fin", "Aileron moyen : planche plus libre et vive, un peu moins de cap au près.")
	else:
		_set_hint("fin", "Petit aileron : contrôle dans la brise et le clapot, mais spin-out plus fréquent et moins de remontée.")

	if mf > 0.65:
		_set_hint("mastfoot", "Pied de mât en avant : planche collée, contrôle dans le surtoilé.")
	elif mf < 0.35:
		_set_hint("mastfoot", "Pied de mât en arrière : nez libre et planche qui décolle, idéal dans le petit temps.")
	else:
		_set_hint("mastfoot", "Pied de mât au milieu : compromis entre vitesse et contrôle.")

	if bk > 0.65:
		_set_hint("boom", "Wishbone haut : la voile soulage la planche, déjauge plus tôt et un peu plus de vitesse, mais plus dur à tenir surtoilé et dans le clapot.")
	elif bk < 0.35:
		_set_hint("boom", "Wishbone bas : poids sur la planche, plus de contrôle dans la brise et le clapot, déjauge un peu plus tard.")
	else:
		_set_hint("boom", "Wishbone à hauteur d'épaules : compromis entre puissance et contrôle.")

## Taille de voile conseillée : poids du rider et vent moyen.
## Calée sur la physique du jeu (windsurfer.estimate) : la voile conseillée donne « bien toilé »
## (indice de toilage ~0) au travers. 18 nds -> 7,4 ; 22 -> 5,6 ; 26 -> 4,4 ; 30 -> 3,6 (remi 20h53).
static func advised_sail(kg: float, wind_kts: float) -> float:
	return clampf(kg / 70.0 * 451.0 / pow(maxf(wind_kts, 6.0), 1.42), 3.3, 9.0)

func _refresh_forecast() -> void:
	if _fc == null:
		return
	_fc.rows = []
	if _forecast_src.is_valid():
		var r = _forecast_src.call()
		if r is Dictionary:
			_fc.rows = r.get("rows", [])
			_fc.now = int(r.get("now", 0))
	_fc.queue_redraw()

func _set_hint(part: String, t: String) -> void:
	var l: Label = _hints.get(part)
	if l != null:
		l.text = t

func _set_value(part: String, t: String) -> void:
	var l: Label = _values.get(part)
	if l != null:
		l.text = t

func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_pressed("ui_cancel") and not e.is_echo():
		back.emit()
		get_viewport().set_input_as_handled()

# --- Petits widgets dessinés -----------------------------------------------------

class _Meter extends Control:
	var value := 0.0
	var s := 1.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(1, 1, 1, 0.12))
		var col := Color(1, 1, 1, 0.9)
		draw_rect(Rect2(r.position, Vector2(r.size.x * value, r.size.y)), col)
		for k in range(1, 5):
			var x := r.size.x * k / 5.0
			draw_line(Vector2(x, 0), Vector2(x, r.size.y), Color(0, 0, 0, 0.4), 1.0)

class _PowerGauge extends Control:
	var value := 0.0
	var label := ""
	var has_value := false
	var s := 1.0

	func _draw() -> void:
		var w := size.x
		var y := 34.0 * s
		var h := 12.0 * s
		var third := w / 3.0
		draw_rect(Rect2(Vector2(0, y), Vector2(third, h)), Color(1, 1, 1, 0.18))
		draw_rect(Rect2(Vector2(third, y), Vector2(third, h)), Color(1, 1, 1, 0.4))
		draw_rect(Rect2(Vector2(third * 2.0, y), Vector2(third, h)), Color(1, 1, 1, 0.18))
		var caps := UITheme.font_caps(UITheme.px(2, s))
		var fs := UITheme.px(10, s)
		var dim := Color(1, 1, 1, 0.66)
		UITheme.text(self, caps, Vector2(third * 0.5, y + h + 16.0 * s), "SOUS-TOILÉ", fs, dim, 0)
		UITheme.text(self, caps, Vector2(third * 1.5, y + h + 16.0 * s), "BIEN TOILÉ", fs, dim, 0)
		UITheme.text(self, caps, Vector2(third * 2.5, y + h + 16.0 * s), "SURTOILÉ", fs, dim, 0)
		if not has_value:
			UITheme.text(self, UITheme.font(), Vector2(0, 22.0 * s), "Estimation indisponible.", UITheme.px(15, s), UITheme.TEXT_FAINT)
			return
		var x := w * (0.5 + 0.5 * clampf(value, -1.0, 1.0))
		draw_rect(Rect2(Vector2(x - 2.5 * s, y - 6.0 * s), Vector2(5.0 * s, h + 12.0 * s)), UITheme.TEXT)
		var col := Color.WHITE
		UITheme.text(self, UITheme.font_num(), Vector2(0, 22.0 * s), label, UITheme.px(22, s), col)

## Prévisions compactes (WindProphet) : vent, rafales, direction, houle, puis barres heure par heure.
class _ForecastStrip extends Control:
	## Tableau WindProphet de l'écran Matériel : mêmes lignes, couleurs et logo que celui de la
	## carte (forecast.gd) : heures, vent, rafales, direction, vagues, température ; colonne de
	## l'heure de départ éclairée.
	var rows: Array = []
	var now := 0
	var s := 1.0
	var _logo: Texture2D
	const FC := preload("res://scripts/ui/forecast.gd")

	func _fs(v: float) -> int:
		return UITheme.px(v, s)

	func _draw() -> void:
		var w := size.x
		var dim := Color(1, 1, 1, 0.6)
		# fond : dégradé sombre léger, angles vifs
		var c0 := Color(0.02, 0.03, 0.05, 0.55)
		var c1 := Color(0.02, 0.03, 0.05, 0.25)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), size, Vector2(0, size.y)]), PackedColorArray([c0, c1, c1, c0]))
		var pad := 12.0 * s
		var ly := pad + 24.0 * s
		if _logo == null and ResourceLoader.exists(FC.LOGO_PATH):
			_logo = load(FC.LOGO_PATH)
		if _logo != null:
			var lh := 24.0 * s
			var lw := lh * float(_logo.get_width()) / maxf(1.0, float(_logo.get_height()))
			draw_texture_rect(_logo, Rect2(Vector2(pad, ly - 20.0 * s), Vector2(lw, lh)), false)
		else:
			UITheme.text(self, UITheme.font_title(), Vector2(pad, ly), "WindProphet", _fs(22), Color.WHITE)
		UITheme.text(self, UITheme.font(), Vector2(w - pad, ly - 2.0 * s), "Prévisions du jour", _fs(15), Color(1, 1, 1, 0.8), 1)
		if rows.is_empty():
			UITheme.text(self, UITheme.font(), Vector2(pad, ly + 40.0 * s), "Prévisions indisponibles.", _fs(15), dim)
			return
		var top := ly + 14.0 * s
		var label_w := 110.0 * s
		var head_h := 30.0 * s
		var row_h := (size.y - top - head_h - pad) / float(FC.ROWS.size())
		var x0 := pad + label_w
		var cw := (w - pad * 2.0 - label_w) / float(rows.size())
		var gap := maxf(1.0, 1.5 * s)
		var fb := UITheme.font_bold()
		# remi 13 déc. : tableau agrandi, chiffres à l'échelle des cases (lisibles d'un coup d'œil)
		var ts := clampf(minf(cw / (36.0 * s), row_h / (30.0 * s)), 0.85, 1.7)
		# colonne de l'heure de départ
		var ni := clampi(now, 0, rows.size() - 1)
		draw_rect(Rect2(Vector2(x0 + cw * ni, top), Vector2(cw, head_h + row_h * FC.ROWS.size())).grow(gap), Color(1, 1, 1, 0.14))
		for i in rows.size():
			var hc := Color.WHITE if i == ni else Color(1, 1, 1, 0.7)
			UITheme.text_mid(self, fb, Vector2(x0 + cw * (i + 0.5), top + head_h * 0.5), "%dh" % int(rows[i].get("hour", 0)), _fs(15 * ts), hc, 0)
		for r in FC.ROWS.size():
			var key: String = FC.ROWS[r]
			var yc := top + head_h + row_h * (r + 0.5)
			var lab: Array = FC.ROW_LABELS[key]
			var lt := str(lab[0]).capitalize() + ((" (" + str(lab[1]) + ")") if lab[1] != "" else "")
			UITheme.text_mid(self, UITheme.font(), Vector2(pad, yc), lt, _fs(14 * minf(ts, 1.25)), Color(1, 1, 1, 0.9))
			for i in rows.size():
				var d: Dictionary = rows[i]
				var cr := Rect2(Vector2(x0 + cw * i, top + head_h + row_h * r), Vector2(cw, row_h)).grow(-gap * 0.5)
				var c := cr.get_center()
				match key:
					"wind", "gust":
						var v := float(d.get(key, 0.0))
						var bg: Color = FC._windy(v)
						draw_rect(cr, bg)
						UITheme.text_mid(self, fb, c, str(roundi(v)), _fs((17.0 if key == "wind" else 15.0) * ts), UITheme.ink_on(bg), 0)
					"dir":
						var b := deg_to_rad(float(d.get("dir", 0.0)) + 180.0)
						UITheme.arrow(self, c, Vector2(sin(b), -cos(b)), minf(18.0 * s * ts, row_h * 0.7), 5.0 * s * ts, UITheme.TEXT)
					"swell":
						UITheme.text_mid(self, fb, c, UITheme.fr(float(d.get("swell", 0.0))), _fs(15 * ts), Color.WHITE, 0)
					"temp":
						UITheme.text_mid(self, fb, c, str(roundi(float(d.get("temp", 0.0)))) + "°", _fs(15 * ts), Color.WHITE, 0)
		draw_rect(Rect2(Vector2(x0 + cw * ni, top), Vector2(cw, head_h + row_h * FC.ROWS.size())).grow(gap), Color(1, 1, 1, 0.9), false, maxf(1.0, 2.0 * s))

## Emplacement de matériel (liste de gauche) : parallélogramme penché à fond dégradé, petit titre
## en capitales, nom et réglage en grand, chevron. Sélectionné : blanc, texte sombre.
class _SlotRow extends Button:
	var sc := 1.0
	var title := ""
	var part := ""
	var value := ""
	var selected := false
	var _hot := 0.0
	var thumb_on := false   # setup_maquette_e
	var thumb: Texture2D

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _process(dt: float) -> void:
		var n := move_toward(_hot, 1.0 if (is_hovered() or has_focus()) else 0.0, dt * 8.0)
		if n != _hot:
			_hot = n
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := h * UITheme.BUTTON_SKEW * 0.5
		var pts := PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)])
		# style SURF SHOP : fond sombre uni, sélection blanche à texte sombre
		var c0 := Color(1, 1, 1, 0.95) if selected else Color(0.06, 0.09, 0.14, 0.74 + 0.14 * _hot).lightened(0.1 * _hot)
		var c1 := Color(1, 1, 1, 0.85) if selected else c0
		draw_polygon(pts, PackedColorArray([c0, c0, c1, c1]))
		var ink := Color(0.04, 0.06, 0.1) if selected else Color.WHITE
		var dim := Color(0.04, 0.06, 0.1, 0.7) if selected else Color(1, 1, 1, 0.62)
		var x := k * 0.5 + 20.0 * sc
		if not selected and _hot > 0.01:   # setup_maquette_e : contour 2 px au survol
			var ol := pts.duplicate()
			ol.append(pts[0])
			draw_polyline(ol, Color(1, 1, 1, _hot), 2.0 * sc, true)
		if thumb_on:
			var tb := Rect2(Vector2(k * 0.5 + 16.0 * sc, h * 0.12), Vector2(h * 1.05, h * 0.76))
			if thumb != null:
				draw_rect(tb, Color(0, 0, 0, 0.18) if selected else Color(1, 1, 1, 0.06))
				var ts := thumb.get_size()
				var lie := ts.y > ts.x * 1.8 and part == "board"   # planche couchée dans la vignette
				var box := Vector2(tb.size.y, tb.size.x) if lie else tb.size
				var ds := ts * minf(box.x / ts.x, box.y / ts.y) * 0.94
				if lie:
					draw_set_transform(tb.get_center(), -PI * 0.5, Vector2.ONE)
					draw_texture_rect(thumb, Rect2(-ds * 0.5, ds), false)
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				else:
					draw_texture_rect(thumb, Rect2(tb.get_center() - ds * 0.5, ds), false)
			x = tb.end.x + 20.0 * sc
		UITheme.text(self, UITheme.font_caps(2), Vector2(x, h * 0.34), tr(title), int(13 * sc), dim)
		var vs := int(h * 0.34)
		var vf := UITheme.font_num()
		var room := w - k - 26.0 * sc - 34.0 * sc - x
		while vs > 10 and vf.get_string_size(tr(value), HORIZONTAL_ALIGNMENT_LEFT, -1, vs).x > room:
			vs -= 1
		UITheme.text(self, vf, Vector2(x, h * 0.78), value, vs, ink)
		var ax := w - k - 26.0 * sc
		var ay := h * 0.5
		var a := 7.0 * sc
		draw_polyline(PackedVector2Array([Vector2(ax - a * 0.5, ay - a), Vector2(ax + a * 0.5, ay), Vector2(ax - a * 0.5, ay + a)]), ink, 2.5 * sc, true)


## Fond de bouton en parallélogramme penché, dégradé horizontal (gauche -> droite), sans bordure.
class _GradBox extends StyleBox:
	var c0 := Color.WHITE
	var c1 := Color.WHITE

	static func make(a: Color, b: Color, s: float, mh: float, mv: float) -> _GradBox:
		var g := _GradBox.new()
		g.c0 = a
		g.c1 = b
		g.content_margin_left = (mh + 8.0) * s
		g.content_margin_right = (mh + 8.0) * s
		g.content_margin_top = mv * s
		g.content_margin_bottom = mv * s
		return g

	func _draw(to_canvas_item: RID, rect: Rect2) -> void:
		# parallélogramme dessiné DANS le rectangle du bouton (rien ne dépasse à gauche ni à droite)
		var k := UITheme.BUTTON_SKEW * rect.size.y
		var p := rect.position
		var sz := rect.size
		var pts := PackedVector2Array([p + Vector2(k, 0), p + Vector2(sz.x, 0), p + Vector2(sz.x - k, sz.y), p + Vector2(0, sz.y)])
		RenderingServer.canvas_item_add_polygon(to_canvas_item, pts, PackedColorArray([c0, c1, c1, c0]))
