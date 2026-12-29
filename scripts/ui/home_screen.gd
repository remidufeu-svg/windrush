extends Control
## Page d'accueil (remi 12 déc., refaite le 16 déc.) : le planchiste au centre (scène 3D
## home_scene.gd), le logo en haut à gauche, les FINS en haut à droite, à gauche la carte DÉFIS DU
## JOUR puis la tuile RUSHCUSTOM (boutique, image de preview fournie par remi), QUITTER /
## TUTORIEL / RÉGLAGES en bas à gauche (QUITTER tout à gauche) et le gros bouton JOUER en bas à
## droite.
## Construit par GameMenu._make_main() (menu.gd) : les boutons appellent les fonctions du menu.
## Pas de class_name (preload), comme les autres scripts ajoutés hors éditeur.

const Wallet := preload("res://scripts/core/wallet.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const Progress := preload("res://scripts/game/progress.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const BLUE := ShopStyle.BLUE
const INK := Color(0.0, 0.03, 0.08)
## Épaisseur du chevron des boutons, en part de sa demi-hauteur : proche des fûts du titre (remi 26 déc.).
const CHEVRON_W := 0.6

var menu: Control
var _s := 1.0
var play: Button
var cont: Button
var _row_w := 0.0
var _last: Control = null   # carte REPRENDRE (accueil_btn_a)
var daily: Button
var shop: Button
var _fins: Control
var _sport_cards: Array = []   # [id, ModeCard]


## jouer_a (20 déc.) : accueil épuré, JOUER (+ CONTINUER) seul en bas à droite ; le sport et le
## multi se choisissent dans le parcours JOUER. true = ancien accueil (cartes sport, Multiplayer).
const HOME_V1 := false

## home_mosaic_a (22 déc., remi) : accueil en mosaïque penchée d'un bloc (SURF SHOP en grande tuile,
## CUSTOM, RÉGLAGES, JOUER). false = accueil précédent (menu de gauche + JOUER).
const HOME_MOSAIC := true
## home_hero_a : rider + planche wave à gauche de la mosaïque (home_hero.gd). false = pas de rider.
const HOME_HERO := true
## home_blue_a (remi 22 déc.) : accueil = fond bleu à texture (comme les autres pages), pas de personnage ni de scène 3D,
## juste le logo en gros sur deux lignes à gauche de la mosaïque. false = accueil précédent (rider + petit logo).
const HOME_BLUE := true
const HomeHero := preload("res://scripts/ui/home_hero.gd")

func build(p_menu: Control, s: float) -> Control:
	menu = p_menu
	_s = s
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if HOME_MOSAIC:
		_build_mosaic(s)
		return self
	# remi 18 déc. : accueil refait. FINS en haut à droite, menu texte sans fond à gauche
	# (BOUTIQUE, MATÉRIEL, CUSTOM, RÉGLAGES), le rider au centre, en bas à droite les trois sports
	# en cartes penchées puis JOUER dessous.
	var cw := _p(250)
	var ch := _p(168)
	var gap := _p(GameMenu.CARD_GAP)
	var row_w := cw * 3.0 + gap * 2.0
	var right := _p(64)
	var play_h := _p(76)
	var bottom := _p(56)
	# JOUER en premier enfant : c'est lui qui prend le focus à l'ouverture de l'accueil
	play = _PlayButton.new()
	play.sc = s
	play.anchor_left = 1.0
	play.anchor_right = 1.0
	play.anchor_top = 1.0
	play.anchor_bottom = 1.0
	play.offset_right = -right
	play.offset_left = -right - row_w
	play.offset_bottom = -bottom
	play.offset_top = -bottom - play_h
	play.pressed.connect(Callable(menu, "_open_solo"))
	add_child(play)
	# CONTINUER : relance la dernière session (sport, mode, map) ; caché tant qu'il n'y en a pas
	cont = _PlayButton.new()
	cont.sc = s
	cont.label = "Continuer"
	cont.light = true
	cont.anchor_left = 1.0
	cont.anchor_right = 1.0
	cont.anchor_top = 1.0
	cont.anchor_bottom = 1.0
	cont.offset_right = -right
	cont.offset_bottom = -bottom
	cont.offset_top = -bottom - play_h
	cont.pressed.connect(Callable(menu, "_continue_last"))
	if not HOME_V1:
		_last = _LastCard.new()
		_last.sc = s
		_last.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_last)
	add_child(cont)
	_row_w = row_w
	_layout_play()
	# FINS en haut à droite
	_fins = _FinsChip.new()
	_fins.sc = s
	_fins.anchor_left = 1.0
	_fins.anchor_right = 1.0
	_fins.offset_right = -_p(64)
	_fins.offset_left = _fins.offset_right - _p(640)
	_fins.offset_top = _p(50)
	_fins.offset_bottom = _p(50) + _p(70)
	add_child(_fins)
	# MULTIPLAYER (remi 19 déc.) : bouton en haut, entre le logo et les FINS ; ouvre la page des lobbies
	var multi_btn := _PlayButton.new()
	multi_btn.sc = s
	multi_btn.label = "Multiplayer"
	multi_btn.anchor_left = 0.5
	multi_btn.anchor_right = 0.5
	multi_btn.offset_left = -_p(170)
	multi_btn.offset_right = _p(170)
	multi_btn.offset_top = _p(58)
	multi_btn.offset_bottom = _p(58) + _p(62)
	multi_btn.pressed.connect(Callable(menu, "_open_net"))
	if HOME_V1:
		add_child(multi_btn)
	else:
		multi_btn.queue_free()
	# logo WINDRUSH en haut à gauche
	var logo := TextureRect.new()
	var ltex: Texture2D = load("res://assets/ui/logo_windrush.png")
	logo.texture = ltex
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	var lh := _p(56)   # logo sur une ligne (remi 20 déc.)
	var lw := lh * float(ltex.get_width()) / float(ltex.get_height())
	logo.position = Vector2(_p(64), _p(44))
	logo.size = Vector2(lw, lh)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)
	# les trois sports : cartes penchées, celle du sport en cours est allumée
	_sport_cards.clear()
	var cards := HBoxContainer.new()
	cards.anchor_left = 1.0
	cards.anchor_right = 1.0
	cards.anchor_top = 1.0
	cards.anchor_bottom = 1.0
	cards.offset_right = -right
	cards.offset_left = -right - row_w
	cards.offset_bottom = -bottom - play_h - _p(26)
	cards.offset_top = cards.offset_bottom - ch
	cards.add_theme_constant_override("separation", roundi(gap))
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for sp in GameMenu.SPORTS:
		var c := ModeCard.new()
		c.title = str(sp[1])
		c.detail = ""
		c.title_pad = 12.0
		c.flat_select = true
		var pv := str(sp[3])
		if not ResourceLoader.exists(pv):
			pv = "res://assets/ui/cards/race.jpg"
		if ResourceLoader.exists(pv):
			c.preview = load(pv)
			c.show_image = true
		c.custom_minimum_size = Vector2(cw, ch)
		c.chosen.connect(Callable(menu, "_select_sport").bind(str(sp[0])))
		cards.add_child(c)
		_sport_cards.append([str(sp[0]), c])
	if HOME_V1:
		add_child(cards)
	else:
		_sport_cards.clear()
		cards.queue_free()
	_refresh_sport_cards()
	# menu texte à gauche, sans fond
	var col := VBoxContainer.new()
	col.anchor_top = 0.0
	col.offset_left = _p(64) - _p(24)   # le texte des entrées s'aligne sur le bord gauche du logo
	col.offset_right = _p(64) + _p(520)
	# fond_flou_a (remi) : bloc centré verticalement, entrées plus grosses et resserrées
	col.anchor_top = 0.5
	col.anchor_bottom = 0.5
	col.offset_top = -_p(4.0 * 70.0) * 0.5
	col.offset_bottom = _p(4.0 * 70.0) * 0.5
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for d in [["Surf Shop", "_open_shop"], ["Custom", "_open_home_setup"], ["Réglages", "_open_settings"]]:
		var it := _HomeItem.new()
		it.sc = s
		it.text = str(d[0]).to_upper()
		it.custom_minimum_size = Vector2(_p(520), _p(70))
		it.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		it.pressed.connect(Callable(menu, str(d[1])))
		col.add_child(it)
	add_child(col)
	# petits boutons en bas à gauche : défis et records, tutoriel, quitter
	var row := HBoxContainer.new()
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = _p(64)
	row.offset_right = _p(64) + _p(700)
	row.offset_bottom = -_p(70)
	row.offset_top = row.offset_bottom - _p(44)
	row.add_theme_constant_override("separation", roundi(_p(34)))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for d in [["Défis", "_open_records"], ["Tutoriel", "_start_tuto"], ["Quitter", "_quit"]]:
		var b := _TextButton.new()
		b.sc = s
		b.label = d[0]
		b.pressed.connect(Callable(menu, d[1]))
		row.add_child(b)
	add_child(row)
	return self

## JOUER prend toute la largeur ; avec une dernière session, CONTINUER se met à sa droite.
func _layout_play() -> void:
	if play == null or cont == null:
		return
	if not HOME_V1:
		_layout_play_v2()
		return
	var right := _p(64)
	var gap := _p(GameMenu.CARD_GAP)
	var lbl := GameMenu.last_label()
	cont.visible = lbl != ""
	cont.sub = lbl
	if lbl == "":
		play.offset_right = -right
		play.offset_left = -right - _row_w
	else:
		var cw := _row_w * 0.4
		cont.offset_left = -right - cw
		play.offset_right = -right - cw - gap
		play.offset_left = -right - _row_w
	cont.queue_redraw()
	play.queue_redraw()

## accueil_btn_a (maquette 01 ACCUEIL) : JOUER 560 x 110 en bas à droite ; au-dessus, la carte
## REPRENDRE (vignette penchée, sport · mode, map) avec le bouton blanc CONTINUER dedans.
func _layout_play_v2() -> void:
	var right := _p(64)
	var bottom := _p(64)
	var w := _p(560)
	for c in [play, cont, _last]:
		if c == null:
			continue
		(c as Control).anchor_left = 1.0
		(c as Control).anchor_right = 1.0
		(c as Control).anchor_top = 1.0
		(c as Control).anchor_bottom = 1.0
	play.fs_k = 0.51
	play.offset_right = -right
	play.offset_left = -right - w
	play.offset_bottom = -bottom
	play.offset_top = -bottom - _p(110)
	var d := GameMenu.last_session()
	var on := not d.is_empty()
	cont.visible = on
	if _last != null:
		_last.visible = on
	if not on:
		play.queue_redraw()
		return
	var cb := bottom + _p(110) + _p(48)     # bas de la carte
	var ct := cb + _p(172)                  # haut de la carte
	if _last != null:
		_last.offset_right = -right
		_last.offset_left = -right - w
		_last.offset_bottom = -cb
		_last.offset_top = -ct
		_last.call("set_session", d)
	cont.label = "Continuer"
	cont.sub = ""
	cont.fs_k = 0.58
	cont.offset_left = -right - w + _p(219)
	cont.offset_right = cont.offset_left + _p(300)
	cont.offset_top = -ct + _p(120)
	cont.offset_bottom = cont.offset_top + _p(52)
	cont.queue_redraw()
	play.queue_redraw()

## Sports : allume la carte du sport en cours (GameMenu.sport).
func _refresh_sport_cards() -> void:
	for e in _sport_cards:
		(e[1] as ModeCard).selected = str(e[0]) == GameMenu.sport
		(e[1] as ModeCard).queue_redraw()

func _p(v: float) -> float:
	return v * _s

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and HOME_BLUE:
		_layout_left()
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		if _fins != null:
			_fins.call("refresh")
		_refresh_sport_cards()
		_layout_play()
		if HOME_MOSAIC:
			_mosaic_refresh()

## Bandes sombres légères en haut et en bas (lisibilité du logo et des boutons), la scène
## reste libre au centre.
func _draw() -> void:
	var vp := size
	var top := _p(230)
	var c0 := Color(INK, 0.38)
	var c1 := Color(INK, 0.0)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), Vector2(vp.x, top), Vector2(0, top)]), PackedColorArray([c0, c0, c1, c1]))
	var bot := _p(260)
	draw_polygon(PackedVector2Array([Vector2(0, vp.y - bot), Vector2(vp.x, vp.y - bot), vp, Vector2(0, vp.y)]), PackedColorArray([c1, c1, Color(INK, 0.45), Color(INK, 0.45)]))
	# voile sombre à gauche derrière les défis, la tuile et les boutons (remi 16 déc. : "illisible") :
	# dégradé doux sans bord net, qui s'éteint avant le planchiste
	if HOME_MOSAIC:
		return
	var lw := _p(780)
	var m := lw * 0.4
	var a0 := Color(INK, 0.66)
	var a1 := Color(INK, 0.34)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(m, 0), Vector2(m, vp.y), Vector2(0, vp.y)]), PackedColorArray([a0, a1, a1, a0]))
	draw_polygon(PackedVector2Array([Vector2(m, 0), Vector2(lw, 0), Vector2(lw, vp.y), Vector2(m, vp.y)]), PackedColorArray([a1, c1, c1, a1]))


# ----------------------------------------------------------------------------------------
# Accueil mosaïque (home_mosaic_a, 22 déc.)
# ----------------------------------------------------------------------------------------

const MOS_W := 930.0          # largeur de la grille (px à 1080 de haut)
const MOS_H := 680.0
const MOS_GAP := 26.0
const MOS_SKEW := 0.1051      # tan(6 degrés) : la mosaïque entière est penchée d'un bloc, les séparations se prolongent
const MOS_RIGHT := 150.0      # bord droit de la grille non penchée, depuis le bord droit de l'écran

var _cont_link: Control

## Grille 6 colonnes x 4 rangées : SURF SHOP (4 x 3), CUSTOM (2 x 2) et RÉGLAGES (2 x 1)
## à droite, SOLO (2 x 1) et MULTIJOUEUR (4 x 1). Rider à gauche (home_hero, phase suivante).
func _build_mosaic(s: float) -> void:
	# home_hero_a : le rider du CUSTOM debout à gauche, une main sur sa planche wave, idle animé
	if HOME_BLUE:
		_build_big_logo(s)
	elif HOME_HERO and ResourceLoader.exists(HomeHero.RL.SCENE):
		var hero := HomeHero.new()
		hero.anchor_top = 0.5
		hero.anchor_bottom = 0.5
		hero.offset_left = _p(40)
		hero.offset_right = _p(40) + _p(740)
		hero.offset_top = -_p(450)
		hero.offset_bottom = _p(430)
		hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(hero)
	var cw := (MOS_W - MOS_GAP * 5.0) / 6.0
	var fr := [1.1, 1.1, 1.0, 0.8]
	var avail := MOS_H - MOS_GAP * 3.0
	var tot := 0.0
	for f in fr:
		tot += f
	var rh: Array = []
	var ry: Array = []
	var yy := 0.0
	for f in fr:
		var hh: float = avail * float(f) / tot
		rh.append(hh)
		ry.append(yy)
		yy += hh + MOS_GAP
	var pad := MOS_H * 0.5 * MOS_SKEW
	var defs := [
		# [kind, titre, sous-titre, c0, c1, r0, r1, image]
		# colonnes fractionnaires : SOLO prend 2,5 colonnes et MULTI, le bouton principal, 3,5 (remi 26 déc.)
		["play", "Solo", "", 0.0, 1.5, 3, 3, ""],
		["play", "Multi", "", 2.5, 5.0, 3, 3, ""],
		["art", "Surf Shop", "", 0, 3, 0, 2, "home_tile_shop"],
		["art", "Custom", "", 4, 5, 0, 1, "home_tile_custom"],
		["settings", "Réglages", "", 4, 5, 2, 2, ""],
	]
	var calls := {"Solo": "_open_solo", "Multi": "_open_net", "Surf Shop": "_open_shop", "Custom": "_open_home_setup", "Réglages": "_open_settings"}
	for d in defs:
		var c0 := float(d[3])
		var c1 := float(d[4])
		var r0: int = d[5]
		var r1: int = d[6]
		var x := c0 * (cw + MOS_GAP)
		var w := (c1 - c0 + 1.0) * cw + (c1 - c0) * MOS_GAP
		var y: float = ry[r0]
		var h: float = float(ry[r1]) + float(rh[r1]) - y
		var t := _MosaicTile.new()
		t.sc = s
		t.kind = str(d[0])
		t.label = str(d[1])
		t.kicker = str(d[2])
		t.body = Vector2(_p(w), _p(h))
		t.pad = _p(pad)
		t.k = MOS_SKEW
		t.cy = _p(MOS_H * 0.5 - y)
		if str(d[7]) != "":
			if str(d[1]) == "Surf Shop":
				t.tex = _MosaicTile.load_tex("res://assets/ui/shop_bg")   # image de remi (22 déc.)
			if t.tex == null:
				t.tex = _MosaicTile.load_tex("res://assets/ui/" + str(d[7]))
			if str(d[1]) == "Custom":
				t.focus_y = 0.65   # voile en 6 coloris de remi (26 déc.) : SHOTSAIL reste au-dessus du titre
		t.anchor_left = 1.0
		t.anchor_right = 1.0
		t.anchor_top = 0.5
		t.anchor_bottom = 0.5
		t.offset_left = -_p(MOS_RIGHT) - _p(MOS_W - x) - t.pad
		t.offset_right = t.offset_left + _p(w) + 2.0 * t.pad
		t.offset_top = _p(y - MOS_H * 0.5)
		t.offset_bottom = t.offset_top + _p(h)
		t.pressed.connect(Callable(menu, str(calls[str(d[1])])))
		add_child(t)
		var pk: int = {"Surf Shop": JOY_BUTTON_Y, "Custom": JOY_BUTTON_X, "Réglages": JOY_BUTTON_START}.get(str(d[1]), -1)
		if pk >= 0:
			PadUi.key(t, pk)
		if str(d[1]) == "Multi":   # bouton principal : il prend le focus à l'ouverture
			play = t
	# FINS en haut à droite
	_fins = _FinsChip.new()
	_fins.sc = s
	_fins.anchor_left = 1.0
	_fins.anchor_right = 1.0
	_fins.offset_right = -_p(64)
	_fins.offset_left = _fins.offset_right - _p(640)
	_fins.offset_top = _p(50)
	_fins.offset_bottom = _p(50) + _p(70)
	add_child(_fins)
	if not HOME_BLUE:
		# logo WINDRUSH en haut à gauche
		var logo := TextureRect.new()
		var ltex: Texture2D = load("res://assets/ui/logo_windrush.png")
		logo.texture = ltex
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		var lh := _p(56)
		var lw := lh * float(ltex.get_width()) / float(ltex.get_height())
		logo.position = Vector2(_p(64), _p(66))   # même haut que le chiffre des FINS (remi 22 déc.)
		logo.size = Vector2(lw, lh)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(logo)
	# petits boutons en bas à gauche : continuer (si une session existe), défis et records, tutoriel, quitter
	var row := HBoxContainer.new()
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = _p(64)
	row.offset_right = _p(64) + _p(800)
	row.offset_bottom = -_p(70)
	row.offset_top = row.offset_bottom - _p(44)
	row.add_theme_constant_override("separation", roundi(_p(34)))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for d in [["Continuer", "_continue_last"], ["Défis", "_open_records"], ["Tutoriel", "_start_tuto"], ["Quitter", "_quit"]]:
		var b := _TextButton.new()
		b.sc = s
		b.label = d[0]
		b.pressed.connect(Callable(menu, d[1]))
		row.add_child(b)
		if d[0] == "Continuer":
			_cont_link = b
	add_child(row)
	_links_row = row if HOME_BLUE else null
	if HOME_BLUE:
		_layout_left()
	_mosaic_refresh()

## Logo WINDRUSH sur deux lignes (WIND / RUSH), grand, à gauche de la mosaïque. Les nœuds sont créés ici, la
## géométrie est calculée dans _layout_left() (dépend de la largeur réelle : 16:9, 16:10, ...).
const LOGO_MARGIN := 80.0      # marge gauche commune au logo et aux liens du bas (px de conception)
const LOGO_H := 190.0          # hauteur d'une ligne du logo en 16:9
const LOGO_CLEAR := 70.0       # espace net entre le logo et le bord (penché) de la mosaïque
const LINKS_GAP := 64.0        # espace entre le logo et les liens
const LINKS_INK := 29.4        # du haut de la rangée de liens au bas visible des lettres (_TextButton)
var _lg1: TextureRect
var _lg2: TextureRect
var _lg_box: Control
var _links_row: Control

func _build_big_logo(_s2: float) -> void:
	var t1: Texture2D = load("res://assets/ui/logo_windrush_l1.png")
	var t2: Texture2D = load("res://assets/ui/logo_windrush_l2.png")
	if t1 == null or t2 == null:
		return
	_lg_box = Control.new()
	_lg_box.anchor_top = 0.5
	_lg_box.anchor_bottom = 0.5
	_lg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lg_box)
	var out: Array = []
	for t in [t1, t2]:
		var tr_ := TextureRect.new()
		tr_.texture = t
		tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_.stretch_mode = TextureRect.STRETCH_SCALE
		tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lg_box.add_child(tr_)
		out.append(tr_)
	_lg1 = out[0]
	_lg2 = out[1]
	_layout_left()


## Logo + liens du bas sur une grille commune : même marge gauche, liens juste sous le logo, l'ensemble logo + liens
## centré en hauteur avec le bloc tuiles + JOUER, logo jamais sous la mosaïque quelle que soit la largeur d'écran.
func _layout_left() -> void:
	if _lg_box == null or _lg1 == null or size.x <= 0.0 or _s <= 0.0:
		return
	var t1: Texture2D = _lg1.texture
	var t2: Texture2D = _lg2.texture
	var m := _p(LOGO_MARGIN)
	var leftmost := size.x - _p(MOS_RIGHT + MOS_W) - _p(MOS_H * 0.5 * MOS_SKEW) - _p(LOGO_CLEAR)
	var aw := maxf(leftmost - m, _p(200.0))
	var k := minf(_p(LOGO_H) / float(t2.get_height()), aw / float(t2.get_width()))
	var w1 := float(t1.get_width()) * k
	var h1 := float(t1.get_height()) * k
	var w2 := float(t2.get_width()) * k
	var h2 := float(t2.get_height()) * k
	var gap := _p(20.0) * (k * float(t2.get_height()) / _p(LOGO_H))
	var tot := h1 + gap + h2
	var top := -(tot + _p(LINKS_GAP + LINKS_INK)) * 0.5
	_lg_box.offset_left = m
	_lg_box.offset_right = m + maxf(w1, w2)
	_lg_box.offset_top = top
	_lg_box.offset_bottom = top + tot
	_lg1.position = Vector2.ZERO
	_lg1.size = Vector2(w1, h1)
	_lg2.position = Vector2(0.0, h1 + gap)
	_lg2.size = Vector2(w2, h2)
	if _links_row != null:
		_links_row.anchor_top = 0.5
		_links_row.anchor_bottom = 0.5
		_links_row.offset_left = m
		_links_row.offset_right = m + _p(760.0)
		_links_row.offset_top = top + tot + _p(LINKS_GAP)
		_links_row.offset_bottom = _links_row.offset_top + _p(44.0)


func _mosaic_refresh() -> void:
	if _cont_link != null:
		_cont_link.visible = not GameMenu.last_session().is_empty()


## Tuile de la mosaïque : parallélogramme dont la pente est partagée par toute la grille (le
## conteneur virtuel est penché d'un bloc : bord gauche en x = pad + (cy - y) * k). Le texte reste
## droit. Genres : "art" (image plein cadre + titre), "settings" (aplat bleu + roue crantée),
## "play" (aplat bleu JOUER + chevron). Survol / focus : l'image s'éclaircit, un reflet traverse JOUER.
class _MosaicTile extends Button:
	const PREVIEW_EXTS := ["png", "jpg", "jpeg", "webp"]
	## text_mid centre la ligne entière (jambages compris) : des capitales y tombent trop bas de 5 % du corps.
	const CAPS_UP := 0.05
	var sc := 1.0
	var kind := "art"
	var label := ""
	var kicker := ""
	var tex: Texture2D = null
	var focus_y := 0.5              # hauteur de l'image placée au centre de la tuile (0 haut, 1 bas)
	var body := Vector2(100, 100)   # largeur / hauteur de la tuile (sans le débord de la pente)
	var pad := 0.0
	var k := 0.1051
	var cy := 0.0
	var _hot := 0.0
	var _sweep := 0.0

	func _ready() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_ALL
		if kind == "play":
			set_meta("ui_sfx_kind", "play")
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # grandes images réduites : pas de crénelage
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(func() -> void:
			if not has_focus():
				grab_focus())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	## Image posée par remi ou par nous : ressource importée, sinon fichier brut du dossier du projet.
	static func load_tex(base: String) -> Texture2D:
		for e in PREVIEW_EXTS:
			var path := "%s.%s" % [base, e]
			if ResourceLoader.exists(path):
				var t = load(path)
				if t is Texture2D:
					return t
		for e in PREVIEW_EXTS:
			var gp := ProjectSettings.globalize_path("%s.%s" % [base, e])
			if FileAccess.file_exists(gp):
				var img := Image.load_from_file(gp)
				if img != null and not img.is_empty():
					return ImageTexture.create_from_image(img)
		return null

	func _edge(y: float) -> float:
		return pad + (cy - y) * k

	func _poly() -> PackedVector2Array:
		var h := body.y
		var w := body.x
		return PackedVector2Array([Vector2(_edge(0.0), 0.0), Vector2(_edge(0.0) + w, 0.0), Vector2(_edge(h) + w, h), Vector2(_edge(h), h)])

	func _has_point(pos: Vector2) -> bool:
		return Geometry2D.is_point_in_polygon(pos, _poly())

	func _process(dt: float) -> void:
		var on := is_hovered() or has_focus()
		var nv := move_toward(_hot, 1.0 if on else 0.0, dt * (11.0 if kind == "play" else 6.0))
		if on and kind == "play" and _sweep < 1.0:
			_sweep = minf(1.0, _sweep + dt / ShopStyle.SHEEN_S)
			queue_redraw()
		elif not on:
			_sweep = 0.0
		if nv != _hot:
			_hot = nv
			queue_redraw()

	func _draw() -> void:
		var w := body.x
		var h := body.y
		var pts := _poly()
		if kind == "play":
			# MULTI en bleu vif (principal), SOLO en bleu profond (secondaire)
			var solo := label == "Solo"
			var c0 := BLUE.darkened(0.46 - 0.16 * _hot) if solo else BLUE.lightened(0.06 + 0.08 * _hot)
			var c1 := BLUE.darkened(0.6 - 0.16 * _hot) if solo else BLUE.darkened(0.12 - 0.06 * _hot)
			draw_polygon(pts, PackedColorArray([c0, c0, c1, c1]))
			if _sweep > 0.0:
				ShopStyle.draw_sheen(self, pts, _sweep, sc)
			var fs := int(h * 0.5)
			UITheme.text_mid(self, UITheme.font_title(3), Vector2(_edge(h * 0.5) + 34.0 * sc, h * 0.5 - float(fs) * CAPS_UP), tr(label).to_upper(), fs, Color.WHITE)
			var ax := _edge(h * 0.5) + w - 44.0 * sc + 8.0 * sc * _hot
			var ay := h * 0.5
			var a := 14.0 * sc
			draw_polyline(PackedVector2Array([Vector2(ax - a * 0.55, ay - a), Vector2(ax + a * 0.45, ay), Vector2(ax - a * 0.55, ay + a)]), Color.WHITE, a * CHEVRON_W, true)
			return
		if kind == "settings":
			preload("res://scripts/ui/dark_card.gd").paint(self, pts, _hot)
			var gc := Vector2(_edge(h * 0.5) + 52.0 * sc, h * 0.5)
			var gr := minf(h * 0.2, 20.0 * sc)
			for i in 8:
				var ang := TAU * float(i) / 8.0
				var dv := Vector2(cos(ang), sin(ang))
				draw_line(gc + dv * gr * 0.82, gc + dv * gr * 1.18, Color.WHITE, 3.2 * sc, true)
			draw_arc(gc, gr, 0.0, TAU, 28, Color.WHITE, 2.4 * sc, true)
			draw_arc(gc, gr * 0.5, 0.0, TAU, 20, Color.WHITE, 2.4 * sc, true)
			var fs1 := int(minf(h * 0.38, 34.0 * sc))
			UITheme.text_mid(self, UITheme.font_title(2), Vector2(gc.x + gr + 22.0 * sc, h * 0.5 - float(fs1) * CAPS_UP), tr(label).to_upper(), fs1, Color.WHITE)
			return
		# genre "art" : image plein cadre (couvre le parallélogramme), voile sombre en bas, titre
		if tex != null:
			var bx0 := minf(_edge(0.0), _edge(h))
			var bx1 := maxf(_edge(0.0), _edge(h)) + w
			var bw := bx1 - bx0
			var ts := tex.get_size()
			var cs := maxf(bw / ts.x, h / ts.y) * (1.0 + 0.04 * _hot)
			var ctr := Vector2((bx0 + bx1) * 0.5, h * 0.5)
			var uvs := PackedVector2Array()
			for p in pts:
				uvs.append(((p - ctr) / cs + ts * Vector2(0.5, focus_y)) / ts)
			var b := 0.88 + 0.12 * _hot
			var col := Color(b, b, b, 1.0)
			draw_polygon(pts, PackedColorArray([col, col, col, col]), uvs, tex)
		else:
			var f0 := Color(0.20, 0.34, 0.52)
			var f1 := Color(0.08, 0.16, 0.28)
			draw_polygon(pts, PackedColorArray([f0, f0, f1, f1]))
		var y0 := h * 0.5
		var sh0 := Color(0.02, 0.06, 0.12, 0.0)
		var sh1 := Color(0.02, 0.06, 0.12, 0.78)
		draw_polygon(PackedVector2Array([Vector2(_edge(y0), y0), Vector2(_edge(y0) + w, y0), Vector2(_edge(h) + w, h), Vector2(_edge(h), h)]), PackedColorArray([sh0, sh0, sh1, sh1]))
		var big := h > body.x * 0.6
		var fs2 := int(64.0 * sc) if big else int(minf(h * 0.2, 32.0 * sc))
		# même marge sous le titre que sur le côté (remi 26 déc.)
		var side := (44.0 if big else 30.0) * sc
		var base_y := h - side
		var tx := _edge(base_y) + side
		if kicker != "":
			UITheme.text(self, UITheme.font_caps(2), Vector2(tx, base_y - float(fs2) - 10.0 * sc), tr(kicker).to_upper(), int(17.0 * sc), Color(0.61, 0.77, 1.0))
		UITheme.text(self, UITheme.font_title(2), Vector2(tx, base_y), tr(label).to_upper(), fs2, Color.WHITE)


## Bouton JOUER (remi 13 déc. : plus sobre) : aplat bleu penché sans liseré, texte blanc,
## chevron épais à droite (remi 26 déc.) ; au survol il s'éclaircit, un reflet le traverse, le chevron avance.
class _PlayButton extends Button:
	var sc := 1.0
	var label := "Jouer"
	var light := false      # CONTINUER : blanc, texte sombre (style onglet choisi de SURF SHOP)
	var sub := ""
	var fs_k := 0.0          # accueil_btn_a : taille du texte / hauteur (0 = défaut)
	var _hot := 0.0
	var _sweep := 0.0

	func _ready() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_ALL
		set_meta("ui_sfx_kind", "play")   # son de validation JOUER (ui_sfx.gd)
		PadUi.key(self, JOY_BUTTON_X)     # manette : bouton principal de la page
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())

	func _poly() -> PackedVector2Array:
		var k := size.y * UITheme.BUTTON_SKEW * 0.5
		return PackedVector2Array([Vector2(k, 0), Vector2(size.x, 0), Vector2(size.x - k, size.y), Vector2(0, size.y)])

	func _process(dt: float) -> void:
		var on := is_hovered() or has_focus()
		var nv := move_toward(_hot, 1.0 if on else 0.0, dt * 5.0)
		if on and _sweep < 1.0:
			_sweep = minf(1.0, _sweep + dt / ShopStyle.SHEEN_S)
			queue_redraw()
		elif not on:
			_sweep = 0.0
		if nv != _hot:
			_hot = nv
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := h * UITheme.BUTTON_SKEW * 0.5
		var pts := PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)])
		var c0 := BLUE.lightened(0.06 + 0.08 * _hot)
		var c1 := BLUE.darkened(0.12 - 0.06 * _hot)
		if light:
			c0 = Color.WHITE.darkened(0.06 - 0.06 * _hot)
			c1 = c0
		draw_polygon(pts, PackedColorArray([c0, c0, c1, c1]))
		# survol / focus : reflet qui traverse le bouton une fois, sans trait dessous
		if _sweep > 0.0:
			ShopStyle.draw_sheen(self, pts, _sweep, sc)
		var txt := tr(label).to_upper()
		var fs := int(h * (fs_k if fs_k > 0.0 else (0.36 if light else 0.5)))
		var ink := Color(0.04, 0.07, 0.12) if light else Color.WHITE
		var cy := h * (0.40 if (light and sub != "") else 0.5)
		UITheme.text_mid(self, UITheme.font_title(3), Vector2(k + 30.0 * sc, cy), txt, fs, ink)
		if light and sub != "":
			UITheme.text_mid(self, UITheme.font(), Vector2(k + 30.0 * sc, h * 0.74), tr(sub), maxi(int(h * 0.19), 6), Color(0.04, 0.07, 0.12, 0.7))
		# chevron
		var ax := w - k - 40.0 * sc + 6.0 * sc * _hot
		var ay := h * 0.5
		var a := 11.0 * sc
		draw_polyline(PackedVector2Array([Vector2(ax - a * 0.55, ay - a), Vector2(ax + a * 0.45, ay), Vector2(ax - a * 0.55, ay + a)]), ink, a * CHEVRON_W, true)


## Entrée du menu de gauche : grand texte penché sans fond, gris au repos, blanc quand elle est
## sélectionnée (clavier, manette ou survol), elle glisse un peu. Pas de trait coloré (style SURF SHOP).
class _HomeItem extends Button:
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
		# fond_flou_a (remi) : sans ombre ni glissement. accueil_btn_a : survol = blanc + barre penchée
		# orange à gauche (maquette 01), repos = gris clair
		var fs := int(h * 0.96)
		var col := Color(0.85, 0.87, 0.91).lerp(Color.WHITE, _hot)
		if _hot > 0.01:
			var bh := h * 0.72
			var by := (h - bh) * 0.5 + h * 0.04
			var bk := bh * 0.12
			var bw := 12.0 * sc
			draw_colored_polygon(PackedVector2Array([Vector2(bk, by), Vector2(bk + bw, by), Vector2(bw, by + bh), Vector2(0, by + bh)]), Color(1.0, 0.45, 0.08, _hot))
		UITheme.text(self, UITheme.font_title(), Vector2(30.0 * sc, h * 0.86), text, fs, col)


## Bouton secondaire de l'accueil : texte seul en capitales, sans fond ; au survol / focus
## il s'éclaircit et glisse un peu (pas de trait dessous, remi 13 déc.).
class _TextButton extends Button:
	var sc := 1.0
	var label := ""
	var _hot := 0.0

	func _ready() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var f := UITheme.font_title(2)
		custom_minimum_size = Vector2(f.get_string_size(tr(label).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(24 * sc)).x + 4.0 * sc, 44.0 * sc)

	func _process(dt: float) -> void:
		var target := 1.0 if (is_hovered() or has_focus()) else 0.0
		var nv := move_toward(_hot, target, dt * 6.0)
		if nv != _hot:
			_hot = nv
			queue_redraw()

	func _draw() -> void:
		var h := size.y
		var tx := tr(label).to_upper()
		var f := UITheme.font_title(2)
		var fs := int(24 * sc)
		# survol discret : le texte s'éclaircit et glisse un peu à droite
		var x := 5.0 * sc * _hot
		UITheme.text_mid(self, f, Vector2(x + 1.5 * sc, h * 0.45 + 1.5 * sc), tx, fs, Color(0, 0, 0, 0.35))
		UITheme.text_mid(self, f, Vector2(x, h * 0.45), tx, fs, Color(1, 1, 1, 0.72 + 0.28 * _hot))


## Tuile RUSHCUSTOM (remi 16 déc. : la boutique doit donner envie). L'image de preview est à
## poser par remi dans assets/ui/preview_custom.png (ou .jpg / .webp), 1200 x 450 conseillé
## (rapport 400:150) : image de preview plein
## cadre dans un parallélogramme (comme JOUER), titre en grand, sous-titre en capitales. Au
## survol l'image zoome doucement et s'éclaircit, un trait blanc s'allonge sous le titre et la
## flèche avance. Sans image : fond sobre qui indique où poser le fichier.
class _ShopTile extends Button:
	const PREVIEW_BASE := "res://assets/ui/preview_custom"
	const PREVIEW_EXTS := ["png", "jpg", "jpeg", "webp"]
	var sc := 1.0
	var _tex: Texture2D
	var _hot := 0.0

	func _ready() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_ALL
		set_meta("ui_sfx_kind", "play")
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_tex = _load_preview()

	## Charge l'image de remi : ressource importée si elle existe, sinon le fichier brut
	## (posé dans le dossier du projet sans passer par l'éditeur).
	static func _load_preview() -> Texture2D:
		for e in PREVIEW_EXTS:
			var path := "%s.%s" % [PREVIEW_BASE, e]
			if ResourceLoader.exists(path):
				var t = load(path)
				if t is Texture2D:
					return t
		for e in PREVIEW_EXTS:
			var path := "%s.%s" % [PREVIEW_BASE, e]
			if FileAccess.file_exists(path) or FileAccess.file_exists(ProjectSettings.globalize_path(path)):
				var img := Image.load_from_file(ProjectSettings.globalize_path(path))
				if img != null and not img.is_empty():
					return ImageTexture.create_from_image(img)
		return null

	func _process(dt: float) -> void:
		var target := 1.0 if (is_hovered() or has_focus()) else 0.0
		var nv := move_toward(_hot, target, dt * 5.0)
		if nv != _hot:
			_hot = nv
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := 0.0   # tuile droite (pas penchée), alignée sur la carte des défis
		var pts := PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)])
		if _tex != null:
			# image en "cover" dans le cadre, zoom léger au survol, un peu assombrie au repos
			var tw := float(_tex.get_width())
			var th := float(_tex.get_height())
			var zoom := 1.0 + 0.07 * _hot
			var rw := w
			var rh := rw * th / tw
			if rh < h:
				rh = h
				rw = rh * tw / th
			rw *= zoom
			rh *= zoom
			var ox := (w - rw) * 0.5
			var oy := (h - rh) * 0.5
			var uvs := PackedVector2Array()
			for p in pts:
				uvs.append(Vector2((p.x - ox) / rw, (p.y - oy) / rh))
			var b := 0.84 + 0.16 * _hot
			var c := Color(b, b, b, 1.0)
			draw_polygon(pts, PackedColorArray([c, c, c, c]), uvs, _tex)
		else:
			# placeholder sobre : dégradé bleu-gris, bandes de lumière penchées, consigne discrète
			var c0 := Color(0.17, 0.22, 0.29).lightened(0.05 * _hot)
			var c1 := Color(0.07, 0.10, 0.14)
			draw_polygon(pts, PackedColorArray([c0, c0, c1, c1]))
			for i in 4:
				var x0 := w * (0.18 + 0.2 * i)
				var band := PackedVector2Array([Vector2(x0 + k, 0), Vector2(x0 + k + 26.0 * sc, 0), Vector2(x0 + 26.0 * sc - k, h), Vector2(x0 - k, h)])
				for poly in Geometry2D.intersect_polygons(band, pts):
					draw_colored_polygon(poly, Color(1, 1, 1, 0.035))
			var cf := UITheme.font_caps(2)
			UITheme.text(self, cf, Vector2(w * 0.52, h * 0.28), tr("IMAGE DE PREVIEW"), int(15 * sc), Color(1, 1, 1, 0.55), 1)
			UITheme.text(self, cf, Vector2(w * 0.52, h * 0.28 + 21.0 * sc), "preview_custom.png", int(13 * sc), Color(1, 1, 1, 0.38), 1)
		# remi 17 déc. : étiquette refaite (l'ancienne, ombre + trait + flèche, était moche) :
		# plaque sombre penchée, angles vifs, posée en bas à gauche, titre blanc seul
		var fs := int(30 * sc)
		var tf := UITheme.font_title(2)
		var tw := tf.get_string_size("RUSHCUSTOM", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var ph := 52.0 * sc
		var pk := ph * UITheme.BUTTON_SKEW * 0.5
		var px := 0.0
		var py := h - ph
		var pw := tw + 44.0 * sc + pk
		var pa := 0.62 + 0.18 * _hot
		var plate := PackedVector2Array([Vector2(px + pk, py), Vector2(px + pw, py), Vector2(px + pw - pk, h), Vector2(px, h)])
		draw_colored_polygon(plate, Color(0.02, 0.04, 0.08, pa))
		UITheme.text(self, tf, Vector2(px + 22.0 * sc + pk * 0.5, py + ph * 0.7), "RUSHCUSTOM", fs, Color.WHITE)


## Niveau du rider : « NIVEAU 7 » au corps des titres, puis l'XP du niveau et sa barre, dans la hauteur des capitales.
class _LevelChip extends Control:
	const RiderLevel := preload("res://scripts/core/rider_level.gd")
	const BackArrow := preload("res://scripts/ui/back_arrow.gd")
	const GAP := 18.0
	const BAR_W := 150.0
	const XP_PX := 20.0
	var sc := 1.0
	var _p: Dictionary = {}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		refresh()

	func refresh() -> void:
		_p = RiderLevel.progress()
		queue_redraw()

	func _label() -> String:
		return TranslationServer.translate("NIVEAU %d" % int(_p.get("level", 1)))

	func _label_w() -> float:
		return UITheme.font_title(1).get_string_size(_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.px(BackArrow.TITLE_PX, sc)).x

	func width() -> float:
		return _label_w() + (GAP + BAR_W) * sc

	func _draw() -> void:
		if _p.is_empty():
			return
		var fs := UITheme.px(BackArrow.TITLE_PX, sc)
		var base := size.y * 0.5 + fs * BackArrow.CAP_BASE
		UITheme.text(self, UITheme.font_title(1), Vector2(0, base), _label(), fs, Color.WHITE)
		var x := _label_w() + GAP * sc
		var w := BAR_W * sc
		var xp_txt := "%d / %d XP" % [int(_p.get("into", 0)), int(_p.get("need", 1))]
		if bool(_p.get("max", false)):
			xp_txt = "NIVEAU MAX"
		var xs := UITheme.px(XP_PX, sc)
		UITheme.text(self, UITheme.font(), Vector2(x, base - (fs - xs) * BackArrow.CAP_H), xp_txt, xs, Color(1, 1, 1, 0.75))
		var bh := maxf(4.0, 7.0 * sc)
		draw_rect(Rect2(x, base - bh, w, bh), Color(1, 1, 1, 0.22))
		draw_rect(Rect2(x, base - bh, w * clampf(float(_p.get("frac", 0.0)), 0.0, 1.0), bh), BLUE)


## Solde de FINS : pièce 3D blanc bleuté qui tourne lentement (fin_coin_3d.gd, même
## silhouette que le jeton du HUD) et compteur, sans fond. Tout est au corps des titres de page et centré
## sur le milieu du bloc : même taille et même ligne que la flèche et le titre (remi 26 déc.).
class _FinsChip extends Control:
	const BackArrow := preload("res://scripts/ui/back_arrow.gd")
	const Wallet := preload("res://scripts/core/wallet.gd")
	const Coin3D := preload("res://scripts/ui/fin_coin_3d.gd")
	const COIN_PX := 50.0
	var sc := 1.0
	var _val := 0
	var _coin: Control
	var _lvl: Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_coin = Coin3D.new()
		add_child(_coin)
		_lvl = _LevelChip.new()
		_lvl.sc = sc
		add_child(_lvl)
		refresh()

	func refresh() -> void:
		_val = Wallet.get_balance()
		if _lvl != null:
			_lvl.call("refresh")
		queue_redraw()

	func _draw() -> void:
		var num := _fmt(_val)
		var fs := UITheme.px(BackArrow.TITLE_PX, sc)
		var f := UITheme.font_title(1)
		var tw := f.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var mid := size.y * 0.5
		var base := mid + fs * BackArrow.CAP_BASE
		# de droite à gauche : pièce, montant, bloc niveau (remi 18 déc.)
		var d := COIN_PX * sc
		var coin_x := size.x - d * 0.92   # la pièce n'occupe que ~84 % de sa vignette
		_coin.position = Vector2(coin_x, base - fs * BackArrow.CAP_H * 0.5 - d * 0.5)
		_coin.size = Vector2(d, d)
		var tx := coin_x - 6.0 * sc - tw
		var sh := Vector2(2.0, 2.0) * sc
		UITheme.text(self, f, Vector2(tx, base) + sh, num, fs, Color(0, 0, 0, 0.35))
		UITheme.text(self, f, Vector2(tx, base), num, fs, Color.WHITE)
		_lvl.set("sc", sc)
		var lw := float(_lvl.call("width"))
		_lvl.position = Vector2(tx - 40.0 * sc - lw, 0.0)
		_lvl.size = Vector2(lw, size.y)
		_lvl.queue_redraw()

	static func _fmt(v: int) -> String:
		var s := str(v)
		var out := ""
		var n := s.length()
		for i in n:
			out += s[i]
			var left := n - 1 - i
			if left > 0 and left % 3 == 0:
				out += " "
		return out


## Carte DÉFIS DU JOUR : les trois défis, leur progression et leur gain, temps avant les
## nouveaux défis. Cliquer ouvre la page DÉFIS ET RECORDS.
class _DailyCard extends Button:
	const Progress := preload("res://scripts/game/progress.gd")
	var sc := 1.0
	var _list: Array = []
	var _bonus := false
	var _hot := 0.0
	var _clock := 0.0

	func _ready() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		refresh()

	func refresh() -> void:
		_list = Progress.daily()
		_bonus = Progress.daily_bonus_done()
		queue_redraw()

	func _process(dt: float) -> void:
		var target := 1.0 if (is_hovered() or has_focus()) else 0.0
		var nv := move_toward(_hot, target, dt * 6.0)
		_clock += dt
		if nv != _hot or _clock > 1.0:
			_hot = nv
			_clock = 0.0
			queue_redraw()

	## texte avec ombre douce (plus de fond sous la carte : il faut qu'il reste lisible sur le sable)
	func _sh(f: Font, pos: Vector2, t: String, fs: int, col: Color, al: int = -1) -> void:
		UITheme.text(self, f, pos + Vector2(1.5, 1.5) * sc, t, fs, Color(0.0, 0.02, 0.06, 0.5 * col.a), al)
		UITheme.text(self, f, pos, t, fs, col, al)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var head := 46.0 * sc
		# en-tête penché
		var k := head * UITheme.BUTTON_SKEW * 0.5
		var hp := PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, head), Vector2(0, head)])
		var hc := Color(1, 1, 1, 0.1 + 0.1 * _hot)
		draw_polygon(hp, PackedColorArray([hc, Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), hc]))
		var tf := UITheme.font_title(2)
		_sh(tf, Vector2(k + 16.0 * sc, head * 0.72), tr("DÉFIS DU JOUR"), int(26 * sc), Color.WHITE)
		var sec := Progress.seconds_to_reset()
		@warning_ignore("integer_division")
		var left := "%d h %02d" % [sec / 3600, (sec % 3600) / 60]
		_sh(UITheme.font_caps(1), Vector2(w - k - 14.0 * sc, head * 0.68), left, int(16 * sc), Color(1, 1, 1, 0.8), 1)
		# corps : plus de fond (remi 16 déc. : pas de carré sombre sur le sable), textes ombrés
		var body_top := head + 6.0 * sc
		var row_h := (h - body_top - 44.0 * sc) / 3.0
		var y := body_top + 12.0 * sc
		var f := UITheme.font_hud()
		for c: Dictionary in _list:
			var done := bool(c.get("done", false))
			var col := Color(1, 1, 1, 0.55) if done else Color.WHITE
			_sh(f, Vector2(16.0 * sc, y + 20.0 * sc), tr(str(c.get("text", ""))), int(19 * sc), col)
			# gain en FINS à droite
			var g := "+%d" % int(c.get("fins", 0))
			Hud.fin_coin(self, Vector2(w - 16.0 * sc - 8.0 * sc, y + 13.0 * sc), 8.0 * sc)
			_sh(UITheme.font_num(), Vector2(w - 36.0 * sc, y + 20.0 * sc), g, int(17 * sc), col, 1)
			# barre de progression (parallélogrammes fins)
			var bw := w - 32.0 * sc
			var by := y + 32.0 * sc
			var bh := 5.0 * sc
			var p := 1.0 if done else clampf(float(c.get("prog", 0.0)) / maxf(float(c.get("goal", 1.0)), 0.001), 0.0, 1.0)
			_bar(Vector2(16.0 * sc, by), bw, bh, 1.0, Color(1, 1, 1, 0.16))
			if p > 0.004:
				_bar(Vector2(16.0 * sc, by), bw, bh, p, Color(1, 1, 1, 0.5) if done else Color(1, 1, 1, 0.92))
			var pt := tr(Progress.progress_text(c))
			_sh(UITheme.font_caps(1), Vector2(16.0 * sc, by + 21.0 * sc), pt, int(13 * sc), Color(1, 1, 1, 0.55) if done else Color(1, 1, 1, 0.7))
			y += row_h
		var foot := tr("Bonus des trois défis gagné") if _bonus else tr("Les trois défis : +%d FINS de bonus") % Progress.BONUS_ALL
		_sh(UITheme.font_caps(1), Vector2(16.0 * sc, h - 14.0 * sc), foot.to_upper(), int(13 * sc), Color(1, 1, 1, 0.65 + 0.3 * _hot))

	func _bar(p: Vector2, w: float, h: float, k: float, col: Color) -> void:
		var s := h * 0.8
		var ww := maxf(w * k, s * 1.5)
		draw_colored_polygon(PackedVector2Array([p + Vector2(s, 0), p + Vector2(ww, 0), p + Vector2(ww - s, h), p + Vector2(0, h)]), col)


## Carte REPRENDRE de l'accueil (maquette 01) : vignette penchée du mode, « REPRENDRE », sport · mode,
## map. Le bouton CONTINUER est posé par-dessus (home_screen._layout_play_v2).
class _LastCard extends Control:
	var sc := 1.0
	var _tex: Texture2D = null
	var _l1 := ""
	var _l2 := ""

	func set_session(d: Dictionary) -> void:
		var sig := str(d.get("sig", ""))
		var mode_id := "free"
		if sig == "start_race" or sig == "disc:speed":
			mode_id = "races"
		elif sig.begins_with("disc:"):
			mode_id = sig
		var sp := str(d.get("sport", "windsurf"))
		var sp_name := sp.to_upper()
		for e in GameMenu.SPORTS:
			if str(e[0]) == sp:
				sp_name = str(e[1])
		var mp := str(d.get("map", "")).to_upper()
		for e in GameMenu.MAPS:
			if str(e[0]) == str(d.get("map", "")):
				mp = str(e[1])
		var mode_name := "FREE RIDE"
		_l2 = mp
		_tex = null
		for m in GameMenu.SPORT_MODES.get(sp, []):   # nom et image du mode, les mêmes que sur la page SOLO
			if str(m[0]) == mode_id:
				mode_name = str(m[1])
				if ResourceLoader.exists(str(m[3])):
					_tex = load(str(m[3]))
		if mode_id == "races" and int(d.get("tour", 0)) > 0:
			mode_name = "TOURNOI"
			_tex = load("res://assets/ui/cards/tournament.jpg")
		_l1 = sp_name + " · " + mode_name
		queue_redraw()

	func _draw() -> void:
		var h := size.y
		var tw := 241.0 * sc
		var x0 := -31.0 * sc
		var k := 23.0 * sc
		var pts := PackedVector2Array([Vector2(x0 + k, 0), Vector2(x0 + tw, 0), Vector2(x0 + tw - k, h), Vector2(x0, h)])
		if _tex != null:
			# vignette recadrée au centre (couvre le parallélogramme)
			var ts := _tex.get_size()
			var box := Vector2(tw, h)
			var s := maxf(box.x / ts.x, box.y / ts.y)
			var uv0 := (ts - box / s) * 0.5
			var uvs := PackedVector2Array()
			for p in pts:
				uvs.append((uv0 + (p - Vector2(x0, 0)) / s) / ts)
			draw_colored_polygon(pts, Color.WHITE, uvs, _tex)
		else:
			draw_colored_polygon(pts, Color(0.1, 0.14, 0.2, 0.9))
		var tx := 236.0 * sc
		UITheme.text(self, UITheme.font_caps(2), Vector2(tx, 28.0 * sc), "REPRENDRE", int(18.0 * sc), Color(0.6, 0.65, 0.72))
		UITheme.text(self, UITheme.font_title(), Vector2(tx - 2.0 * sc, 70.0 * sc), _l1, int(34.0 * sc), Color.WHITE)
		UITheme.text(self, UITheme.font(), Vector2(tx, 100.0 * sc), _l2, int(22.0 * sc), Color(0.79, 0.82, 0.88))
