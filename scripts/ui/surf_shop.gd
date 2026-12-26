extends Control
## SURF SHOP : page boutique plein écran (maquette de remi, 18 déc.). Une page à part de CUSTOM.
## SÉLECTION (4 cartes jamais verrouillées), onglets de catégories, grille de cartes qui défile.
## Chaque carte : objet détouré qui peut dépasser en haut, stats à gauche, nom et prix sur un dégradé
## (pas de plaque). ÉQUIPER pour ce qu'on possède, ACHETER en deux clics (CONFIRMER), cadenas + NIV. X
## quand le niveau manque, message quand les FINS manquent. Niveau et FINS : bloc de l'accueil.
## Données : scripts/core/shop.gd. Style : scripts/ui/shop_style.gd. Pas de class_name.

signal back

const Shop := preload("res://scripts/core/shop.gd")
const Wallet := preload("res://scripts/core/wallet.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const DarkCard := preload("res://scripts/ui/dark_card.gd")
const HomeScreen := preload("res://scripts/ui/home_screen.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const ShopPopup := preload("res://scripts/ui/shop_popup.gd")
const ShopArt := preload("res://scripts/ui/shop_art.gd")
const ShopModels := preload("res://scripts/ui/shop_models.gd")
const BackArrow := preload("res://scripts/ui/back_arrow.gd")

const IMG_DIR := "res://assets/ui/shop/"
## Image détourée d'un objet (les modèles sans rendu propre empruntent celui d'un autre).
const IMAGES := {
	"board_rocket": "board_rocket", "board_slalom": "board_slalom", "board_bernard": "board_bernard", "board_wave": "board_wave",
	"board_foil": "board_foil", "sail_freeride": "sail_freeride", "sail_slalom": "sail_slalom",
	"sail_race": "sail_race", "sail_foil": "sail_foil", "sail_wave": "sail_wave",
		"wboard_skywing": "board_skywing_105", "foil_babou": "foil_1750", "foil_speed": "foil_1250",
		"wfoil_skywing": "wfoil_1900", "wfoil_speed": "wfoil_1100", "wing_shotsail": "wing_5", "wing_pro": "wing_7",
		"acc_helmet": "acc_helmet", "acc_vest": "acc_vest", "acc_cap": "acc_cap", "acc_glasses": "acc_glasses",
		"boom_alu": "boom_alu", "boom_carbon": "boom_carbon", "boom_pro": "boom_pro",
		"fin_babou": "fin_babou", "fin_brise": "fin_brise", "fin_large": "fin_large",
}
## Onglets de catégories : clé, texte. Les catégories sans objet affichent BIENTÔT.
const TABS := [["all", "Tout"], ["board", "Planches"], ["fin", "Ailerons"], ["sail", "Voiles"], ["boom", "Wishbones"], ["foil", "Foils"], ["wing", "Wings"],
	["acc", "Accessoires"], ["sticker", "Stickers"]]

# Mise en page en pixels de conception (1920 x 1080), mise à l'échelle au dessin.
const DW := 1920.0
const DH := 1080.0
## Colonnes de la grille : du bord gauche commun aux pages (sous la flèche retour) à la marge droite, largeur selon l'écran.
const COL_GAP := 40.0
const COL_MAX := 520.0
## Marge autour : tout le contenu est réduit de ce facteur et centré (remi 18 déc. : "aucune marge").
const K := 0.88
const VIS := DH / K              # hauteur visible en pixels de conception
const HEAD_H := 190.0
## Flèche RETOUR à gauche du titre (remi 21 déc.)
const BACK_Y := 82.0
const FEAT_TOP := 225.0
const FEAT_ART := 330.0
const FEAT_PLATE := 76.0
## SÉLECTION : une grande carte (2 colonnes de la grille) + 2 cartes normales, sur la même rangée de 4 colonnes
const TAB_GAP := 69.0
const TAB_H := 42.0
const CAT_GAP := 36.0
const CAT_ART := 214.0
const CAT_PLATE := 68.0
const CAT_ROW_GAP := 84.0

var _s := 1.0
var _sc := 1.0
var _off := Vector2.ZERO
var _x0 := 100.0               # bord gauche du contenu (pixels de conception)
var _x1 := 1820.0              # bord droit
var _cw := 400.0               # largeur d'une colonne
var _yo := 0.0                 # défilement appliqué au dessin du contenu (pixels de conception)
var _scroll := 0.0
var _scroll_t := 0.0
var _max_scroll := 0.0
var _cat := "all"
var _cards: Array = []          # {id, r (Rect2 de conception, contenu), kind}
var _tabs: Array = []           # {key, label, r}
var _focus := 0
var _hover := -1
var _armed := ""
var _msg := ""
var _msg_t := 0.0
var _empty_cat := false
var _tex: Dictionary = {}
var _fins: Control
var _pop: Control
var _back: Button
var _idle_t := 0.0
var _warm_n := 0
var _warm_done := false


func build(s: float) -> void:
	_s = s
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fins = HomeScreen._FinsChip.new()
	_fins.set("sc", s)
	_fins.anchor_left = 1.0
	_fins.anchor_right = 1.0
	_fins.offset_right = -_p(BackArrow.MARGIN)
	_fins.offset_left = _fins.offset_right - _p(640)
	_fins.offset_top = _p(50)
	_fins.offset_bottom = _p(50) + _p(70)
	add_child(_fins)
	_back = BackArrow.new()
	_back.focus_mode = Control.FOCUS_NONE   # clavier et manette : la page gère son propre focus, Échap pour sortir
	_back.pressed.connect(func() -> void: back.emit())
	add_child(_back)
	_pop = ShopPopup.new()
	_pop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pop.visible = false
	_pop.connect("closed", _on_pop_closed)
	add_child(_pop)
	var sb := Shop.bus()
	if not sb.changed.is_connected(_on_changed):
		sb.changed.connect(_on_changed)
	set_process(false)


func _on_pop_closed() -> void:
	if is_inside_tree() and visible:
		grab_focus()
	queue_redraw()


func _p(v: float) -> float:
	return v * _s


func _on_changed() -> void:
	if _fins != null:
		_fins.call("refresh")
	queue_redraw()


## Appelé à chaque ouverture de la page.
func refresh() -> void:
	_cat = "all"             # on rouvre toujours sur TOUT
	_scroll = 0.0
	_scroll_t = 0.0
	_armed = ""
	_msg = ""
	_hover = -1
	_layout()
	_focus = 0
	if _fins != null:
		_fins.call("refresh")
	set_process(true)
	if is_inside_tree() and visible:
		grab_focus()
	# préchauffage par étapes dans _process (inactif seulement), jamais d'un coup à l'ouverture.
	# Le modèle se construit à l'ouverture de la fiche ; seul le GLB du rider se charge en tâche de fond.
	ShopModels.warm()
	queue_redraw()


# --- Données -------------------------------------------------------------------

## Les 4 objets de la SÉLECTION : jamais verrouillés par le niveau, de préférence pas encore possédés,
## tournent chaque jour.
func _featured() -> Array:
	var open: Array = []
	var mine: Array = []
	for it in Shop.ITEMS:
		var id := str(it.id)
		if not Shop.level_ok(id):
			continue
		if Shop.owned(id):
			mine.append(id)
		else:
			open.append(id)
	var day := int(Time.get_unix_time_from_system() / 86400.0)
	if not open.is_empty():
		var r := day % open.size()
		open = open.slice(r) + open.slice(0, r)
	open = _flagship_first(open)
	var out: Array = []
	for id in open:
		if out.size() < 3:
			out.append(id)
	for id in mine:
		if out.size() < 3:
			out.append(id)
	# remi 22 déc. : jamais un accessoire (lunettes...) en première carte : le matériel phare d'abord
	var big: Array = []
	var small: Array = []
	for id in out:
		if str(Shop.item(id).cat) in ["acc", "sticker", "boom", "fin"]:
			small.append(id)
		else:
			big.append(id)
	return big + small


## Matériel phare (planche, voile, foil, wing) avant les wishbones, ailerons, accessoires et stickers, ordre du jour conservé.
func _flagship_first(ids: Array) -> Array:
	var big: Array = []
	var small: Array = []
	for id in ids:
		if str(Shop.item(id).cat) in ["acc", "sticker", "boom", "fin"]:
			small.append(id)
		else:
			big.append(id)
	return big + small


## Échelle, décalage et colonnes selon la taille de la page. Rend vrai si les colonnes ont bougé.
func _metrics() -> bool:
	if size.y < 50.0:
		return false
	_sc = size.y / DH * K
	_off = Vector2((size.x - DW * _sc) * 0.5, size.y * (1.0 - K) * 0.5)
	var m := BackArrow.MARGIN * size.y / DH
	var x0 := (m - _off.x) / _sc
	var cw := minf(((size.x - 2.0 * m) / _sc - 3.0 * COL_GAP) / 4.0, COL_MAX)
	var moved := absf(x0 - _x0) > 0.1 or absf(cw - _cw) > 0.1
	_x0 = x0
	_cw = cw
	_x1 = x0 + 4.0 * cw + 3.0 * COL_GAP
	return moved


func _col_x(i: int) -> float:
	return _x0 + float(i) * (_cw + COL_GAP)


func _layout() -> void:
	_metrics()
	_cards.clear()
	_tabs.clear()
	# TOUT : sélection puis tous les articles restants. Une catégorie = simple filtre : on ne montre que
	# ses articles (la sélection disparaît, pour ne jamais afficher deux fois le même article).
	var feat: Array = _featured() if _cat == "all" else []
	var y := FEAT_TOP
	for i in feat.size():
		var r := Rect2(_col_x(0 if i == 0 else i + 1), FEAT_TOP, _cw * 2.0 + COL_GAP if i == 0 else _cw, FEAT_ART + FEAT_PLATE)
		_cards.append({"id": feat[i], "r": r, "kind": "feat", "first": i == 0})
	if not feat.is_empty():
		y = FEAT_TOP + FEAT_ART + FEAT_PLATE + TAB_GAP
	# onglets
	var f := UITheme.font_num()
	var x := _x0
	for t in TABS:
		var label := tr(str(t[1])).to_upper()
		var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 68.0
		_tabs.append({"key": str(t[0]), "label": label, "r": Rect2(x, y, w, TAB_H)})
		x += w + 12.0
	var cy := y + TAB_H + CAT_GAP + 32.0
	var ids: Array = []
	for t in TABS:
		var key := str(t[0])
		if key == "all" or (_cat != "all" and key != _cat):
			continue
		for it in Shop.items(key):
			var iid := str(it.id)
			if not feat.has(iid) and not ids.has(iid):
				ids.append(iid)
	var order: Array = []
	for t in TABS:
		order.append(str(t[0]))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var ca := order.find(str(Shop.item(a).cat))
		var cb := order.find(str(Shop.item(b).cat))
		if ca != cb:
			return ca < cb
		var fa := str(Shop.item(a).family)
		var fb := str(Shop.item(b).family)
		if str(Shop.item(a).cat) in ["foil", "wing"] and fa != fb:
			return fa < fb
		var ra := _rank(a)
		var rb := _rank(b)
		if ra != rb:
			return ra < rb
		return int(Shop.item(a).level) < int(Shop.item(b).level))
	_empty_cat = ids.is_empty() and feat.is_empty()
	var rows := 0
	for i in ids.size():
		var col := i % 4
		var row := floori(float(i) / 4.0)
		rows = row + 1
		var r2 := Rect2(_col_x(col), cy + float(row) * (CAT_ART + CAT_PLATE + CAT_ROW_GAP), _cw, CAT_ART + CAT_PLATE)
		_cards.append({"id": ids[i], "r": r2, "kind": "cat", "first": false})
	var bottom := cy + (float(rows) * (CAT_ART + CAT_PLATE + CAT_ROW_GAP) if rows > 0 else 200.0)
	_max_scroll = maxf(0.0, bottom - VIS + 90.0)
	_focus = clampi(_focus, 0, maxi(_cards.size() - 1, 0))


## Tag de sport d'une carte : WINDSURF, WINDFOIL, WINGFOIL (accessoires : TOUS SPORTS).
func _sport_tag(id: String) -> String:
	if id.begins_with("wfoil_") or id.begins_with("wing_") or id.begins_with("wboard_"):
		return "WINGFOIL"
	if id.begins_with("foil_") or id == "board_foil" or id == "sail_foil":
		return "WINDFOIL"
	if id.begins_with("acc_"):
		return "TOUS SPORTS"
	return "WINDSURF"


## Pictos de sport d'une carte (dessins de remi) : un seul, ou les trois pour les accessoires.
func _sport_icons(id: String) -> Array:
	var t := _sport_tag(id)
	var out: Array = []
	for n in (["WINDSURF", "WINDFOIL", "WINGFOIL"] if t == "TOUS SPORTS" else [t]):
		var path: String = "res://assets/ui/sports/" + str(n).to_lower() + ".png"
		if not _tex.has(path):
			_tex[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if _tex[path] != null:
			out.append(_tex[path])
	return out


func _rank(id: String) -> int:
	match Shop.status(id):
		"owned":
			return 0
		"buyable":
			return 1
		"need_fins":
			return 2
	return 3


func _set_cat(key: String) -> void:
	if key == _cat:
		return
	_cat = key
	_armed = ""
	_scroll = minf(_scroll, 0.0)
	_layout()
	queue_redraw()


# --- Entrées -------------------------------------------------------------------

func _process(dt: float) -> void:
	if not visible:
		return
	# préchauffage des modèles 3D des fiches, un par une trentaine d'images, seulement quand le joueur ne fait rien
	_idle_t += dt
	if _idle_t > 2.0 and not _pop.visible and not _warm_done:
		_warm_n += 1
		if _warm_n >= 30:
			_warm_n = 0
			_warm_done = bool(_pop.call("prewarm_step", self))
	var moved := false
	if absf(_scroll_t - _scroll) > 0.4:
		_scroll = lerpf(_scroll, _scroll_t, minf(1.0, dt * 14.0))
		moved = true
	elif _scroll != _scroll_t:
		_scroll = _scroll_t
		moved = true
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0:
			_msg = ""
		moved = true
	if moved:
		queue_redraw()


func _gui_input(e: InputEvent) -> void:
	_idle_t = 0.0
	if e is InputEventMouseMotion:
		var h := _card_at((e as InputEventMouseMotion).position)
		if h != _hover:
			_hover = h
			if h >= 0:
				_focus = h
			queue_redraw()
	elif e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll_by(110.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scroll_by(-110.0)
		elif mb.button_index == MOUSE_BUTTON_XBUTTON1 or mb.button_index == MOUSE_BUTTON_RIGHT:
			back.emit()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			var tab := _tab_at(mb.position)
			if tab >= 0:
				UI_SFX.play("click")
				_set_cat(str(_tabs[tab].key))
				return
			var i := _card_at(mb.position)
			if i >= 0:
				_focus = i
				_activate(i)
	elif e.is_action_pressed("ui_accept"):
		if not _cards.is_empty():
			_activate(_focus)
		accept_event()
	elif e.is_action_pressed("ui_right"):
		_move_focus(1)
	elif e.is_action_pressed("ui_left"):
		_move_focus(-1)
	elif e.is_action_pressed("ui_down"):
		_move_focus(4)
	elif e.is_action_pressed("ui_up"):
		_move_focus(-4)
	elif e.is_action_pressed("ui_focus_next") or e.is_action_pressed("ui_page_down"):
		_step_tab(1)
	elif e.is_action_pressed("ui_focus_prev") or e.is_action_pressed("ui_page_up"):
		_step_tab(-1)


func _scroll_by(d: float) -> void:
	_scroll_t = clampf(_scroll_t + d, 0.0, _max_scroll)
	set_process(true)


func _step_tab(d: int) -> void:
	var k := 0
	for i in _tabs.size():
		if str(_tabs[i].key) == _cat:
			k = i
	k = clampi(k + d, 0, _tabs.size() - 1)
	UI_SFX.play("click")
	_set_cat(str(_tabs[k].key))
	accept_event()


func _move_focus(d: int) -> void:
	if _cards.is_empty():
		return
	var n := _cards.size()
	var nf := _focus
	var feat_n := 0
	for c in _cards:
		if str(c.kind) == "feat":
			feat_n += 1
	if absi(d) == 4:
		# haut / bas : de la sélection à la grille et inversement, sinon une rangée
		var in_feat := _focus < feat_n
		if d > 0:
			nf = (feat_n + mini(_focus, 3)) if in_feat else _focus + 4
		else:
			nf = _focus - 4 if not in_feat else _focus
			if not in_feat and nf < feat_n:
				nf = mini(maxi(_focus - feat_n, 0), maxi(feat_n - 1, 0)) if feat_n > 0 else _focus
	else:
		nf = _focus + d
	if nf >= 0 and nf < n:
		_focus = nf
		_reveal(nf)
	queue_redraw()
	accept_event()


func _reveal(i: int) -> void:
	var r: Rect2 = _cards[i].r
	if r.end.y - _scroll_t > VIS - 80.0:
		_scroll_t = clampf(r.end.y - VIS + 120.0, 0.0, _max_scroll)
	elif r.position.y - _scroll_t < HEAD_H + 20.0:
		_scroll_t = clampf(r.position.y - HEAD_H - 40.0, 0.0, _max_scroll)
	set_process(true)


func _to_design(p: Vector2) -> Vector2:
	return Vector2((p.x - _off.x) / _sc, (p.y - _off.y) / _sc)


func _card_at(p: Vector2) -> int:
	var d := _to_design(p)
	if d.y < HEAD_H - 30.0:
		return -1
	d.y += _scroll
	for i in _cards.size():
		if (_cards[i].r as Rect2).has_point(d):
			return i
	return -1


func _tab_at(p: Vector2) -> int:
	var d := _to_design(p)
	d.y += _scroll
	for i in _tabs.size():
		if (_tabs[i].r as Rect2).has_point(d):
			return i
	return -1


func _activate(i: int) -> void:
	_armed = ""
	UI_SFX.play("click")
	_pop.set("tex", _tex_of(str(_cards[i].id), false))
	_pop.call("open", str(_cards[i].id))


func _toast(t: String) -> void:
	_msg = t
	_msg_t = 2.4
	set_process(true)


# --- Dessin --------------------------------------------------------------------

func _pt(v: Vector2) -> Vector2:
	return _off + Vector2(v.x, v.y - _yo) * _sc


func _pr(r: Rect2) -> Rect2:
	return Rect2(_pt(r.position), r.size * _sc)


func _txt(f: Font, pos: Vector2, s: String, size: float, color: Color, align: int = -1) -> float:
	return UITheme.text_mid(self, f, _pt(pos), s, maxi(int(round(size * _sc)), 6), color, align)


## Objets rendus en image large (pas des planches ni des voiles verticales).
func _flat(id: String) -> bool:
	return id.begins_with("boom_") or id.begins_with("fin_") or id.begins_with("foil_") or id.begins_with("wfoil_") or id.begins_with("wing_") or id.begins_with("acc_")


func _tex_of(id: String, locked: bool) -> Texture2D:
	var key := str(IMAGES.get(id, ""))
	if key == "":
		return null
	var path := IMG_DIR + key + ("_lock" if locked else "") + ".png"
	if _tex.has(path):
		return _tex[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var im := Image.load_from_file(path)
		if im != null:
			t = ImageTexture.create_from_image(im)
	_tex[path] = t
	return t


## Fond de la page (remi 22 déc. : illustration shop.png, planches vues de dessus) : assets/ui/shop_bg.*,
## plein cadre en "cover", assombri et bleuté pour que les cartes restent lisibles. Sans l'image : rien.
const SHOP_BG_BASE := "res://assets/ui/shop_bg"
var _bg_tex: Texture2D = null
var _bg_tried := false

func _draw_bg() -> void:
	if not _bg_tried:
		_bg_tried = true
		for e in ["png", "jpg", "jpeg", "webp"]:
			var path := "%s.%s" % [SHOP_BG_BASE, e]
			if ResourceLoader.exists(path):
				var t = load(path)
				if t is Texture2D:
					_bg_tex = t
					break
		if _bg_tex == null:
			for e in ["png", "jpg", "jpeg", "webp"]:
				var gp := ProjectSettings.globalize_path("%s.%s" % [SHOP_BG_BASE, e])
				if FileAccess.file_exists(gp):
					var img := Image.load_from_file(gp)
					if img != null and not img.is_empty():
						_bg_tex = ImageTexture.create_from_image(img)
						break
	if _bg_tex == null:
		return
	var ts := _bg_tex.get_size()
	var cs := maxf(size.x / ts.x, size.y / ts.y)
	var rs := ts * cs
	draw_texture_rect(_bg_tex, Rect2((size - rs) * 0.5, rs), false, Color(0.55, 0.62, 0.78, 0.5))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.12, 0.42))


func _draw() -> void:
	if size.y < 50.0:
		return
	_draw_bg()
	if _metrics():
		_layout()
	_place_fins()
	_place_back()
	# contenu défilant
	_yo = _scroll
	for i in _cards.size():
		var r: Rect2 = _cards[i].r
		if r.end.y - _scroll < HEAD_H - 140.0 or r.position.y - _scroll > VIS + 60.0:
			continue
		_draw_card(i)
	for i in _tabs.size():
		_draw_tab(i)
	if _empty_cat:
		_txt(UITheme.font_num(), Vector2(_x0, _tabs[0].r.end.y + CAT_GAP + 120.0), "BIENTÔT", 56.0, Color(1, 1, 1, 0.35))
	# en-tête fixe : fondu sombre sous le titre, le contenu passe dessous
	_yo = 0.0
	# voile bleu foncé derrière le titre et le bloc FINS : opaque jusqu'au bas du titre, puis fondu très progressif
	# (courbe douce, 28 bandes) vers la scène floutée ; le contenu qui défile passe dessous
	var vc := Color(0.03, 0.07, 0.17)
	var hy0 := 96.0 * _sc + _off.y
	var hy1 := (HEAD_H + 190.0) * _sc + _off.y
	draw_rect(Rect2(0, 0, size.x, hy0), Color(vc.r, vc.g, vc.b, 0.92))
	var nst := 28
	for i in nst:
		var ta := float(i) / float(nst)
		var tb := float(i + 1) / float(nst)
		var aa := 0.92 * pow(1.0 - smoothstep(0.0, 1.0, ta), 1.35)
		var ab := 0.92 * pow(1.0 - smoothstep(0.0, 1.0, tb), 1.35)
		var ya := lerpf(hy0, hy1, ta)
		var yb := lerpf(hy0, hy1, tb)
		var ca := Color(vc.r, vc.g, vc.b, aa)
		var cb := Color(vc.r, vc.g, vc.b, ab)
		draw_polygon(PackedVector2Array([Vector2(0, ya), Vector2(size.x, ya), Vector2(size.x, yb), Vector2(0, yb)]),
			PackedColorArray([ca, ca, cb, cb]))
	var tx := _x0 + (BackArrow.TITLE_X - BackArrow.MARGIN) / K
	UITheme.text(self, UITheme.font_title(1), _pt(Vector2(tx, 108.0)), "SURF SHOP", int(84.0 * _sc), Color.WHITE)
	ShopStyle.draw_slant(self, _pr(Rect2(tx + 4.0, 124.0, 150.0, 8.0)), Color.WHITE)
	# barre de défilement
	if _max_scroll > 1.0:
		var tr_y := 230.0
		var tr_h := 700.0
		var th := maxf(60.0, tr_h * VIS / (VIS + _max_scroll))
		var ty := tr_y + (tr_h - th) * (_scroll / _max_scroll)
		var x := _x1 + 26.0
		draw_rect(_pr(Rect2(x, tr_y, 6.0, tr_h)), Color(1, 1, 1, 0.14))
		draw_rect(_pr(Rect2(x, ty, 6.0, th)), Color.WHITE)
	# message
	if _msg != "":
		var f := UITheme.font_num()
		var a := clampf(_msg_t / 0.4, 0.0, 1.0)
		var w := f.get_string_size(_msg, HORIZONTAL_ALIGNMENT_LEFT, -1, int(30.0 * _sc)).x / _sc + 80.0
		var r := Rect2(DW * 0.5 - w * 0.5, VIS - 100.0, w, 56.0)
		ShopStyle.draw_slant(self, _pr(r), Color(0.04, 0.07, 0.12, 0.92 * a), Color(1, 1, 1, 0.8 * a))
		UITheme.text_mid(self, f, _pt(Vector2(DW * 0.5, VIS - 72.0)), _msg, int(30.0 * _sc), Color(1, 1, 1, a), 0)


func _draw_tab(i: int) -> void:
	var t: Dictionary = _tabs[i]
	var on := str(t.key) == _cat
	var r := _pr(t.r)
	if on:
		ShopStyle.draw_slant(self, r, Color.WHITE)
	else:
		DarkCard.paint(self, ShopStyle.para(r, r.size.y * ShopStyle.SKEW), 0.0, 1.5)   # fond photo : plus dense
	var col := Color(0.04, 0.07, 0.12) if on else Color.WHITE
	UITheme.text_mid(self, UITheme.font_num(), r.get_center(), str(t.label), maxi(int(23.0 * _sc), 6), col, 0)


func _draw_card(i: int) -> void:
	var c: Dictionary = _cards[i]
	var id := str(c.id)
	var it: Dictionary = Shop.item(id)
	var feat := str(c.kind) == "feat"
	var st: String = Shop.status(id)
	var locked := st == "need_level"
	var r: Rect2 = c.r
	var art := FEAT_ART if feat else CAT_ART
	var plate := FEAT_PLATE if feat else CAT_PLATE
	var k := (22.0 if feat else 12.0)
	var cols: Array = ShopStyle.card_colors(id)
	var c1: Color = cols[0]
	var c2: Color = cols[1]
	if locked:
		c1 = ShopStyle.LOCK_FILL
		c2 = Color(0.03, 0.06, 0.11)
	var pr := _pr(r)
	ShopStyle.draw_card(self, pr, k * _sc, c1, c2, 0.0, false)
	# SÉLECTION : mise en scène dans la carte (bandes de lumière penchées derrière l'objet, famille et description)
	if feat:
		var bx := r.position.x + r.size.x * (0.72 if bool(c.first) else 0.66)
		var wide := bool(c.first)
		for bnd in ([[-170.0, 150.0, 0.07], [-20.0, 60.0, 0.05]] if wide else [[-120.0, 110.0, 0.07]]):
			var x0: float = bx + float(bnd[0])
			var x1: float = x0 + float(bnd[1])
			var ty := r.position.y + 28.0
			var by2 := r.position.y + art + 20.0
			var sh := 70.0
			draw_colored_polygon(PackedVector2Array([_pt(Vector2(x0 + sh, ty)), _pt(Vector2(x1 + sh, ty)), _pt(Vector2(x1 - sh, by2)), _pt(Vector2(x0 - sh, by2))]),
				Color(1, 1, 1, float(bnd[2]) * (0.5 if locked else 1.0)))
		var ff := UITheme.font_num()
		var fam := tr(str(it.family)).to_upper()
		var fw := ff.get_string_size(fam, HORIZONTAL_ALIGNMENT_LEFT, -1, int(20.0 * _sc)).x / _sc + 34.0
		var fr := Rect2(r.position.x + 34.0 + k, r.position.y + 18.0 + (46.0 if (not Shop.owned(id) and wide) else 0.0), fw, 32.0)
		ShopStyle.draw_slant(self, _pr(fr), Color(1, 1, 1, 0.16))
		UITheme.text_mid(self, ff, _pr(fr).get_center(), fam, maxi(int(20.0 * _sc), 6), Color.WHITE, 0)
		if wide:
			var df := UITheme.font_num()
			var dtxt := tr(str(it.desc))
			var lines := df.get_multiline_string_size(dtxt, HORIZONTAL_ALIGNMENT_LEFT, 330.0, 21, -1).y
			df.draw_multiline_string(get_canvas_item(), _pt(Vector2(r.position.x + 36.0, r.position.y + 96.0 + (46.0 if not Shop.owned(id) else 0.0))),
				dtxt, HORIZONTAL_ALIGNMENT_LEFT, 330.0 * _sc, maxi(int(21.0 * _sc), 6), -1, Color(1, 1, 1, 0.78))
	# objet détouré : peut dépasser en haut, le bas est coupé sous le dégradé du nom
	var is_sail := id.begins_with("sail")
	var tex := _tex_of(id, locked)
	if tex != null and _flat(id):
		# ailes de foil, wings, casque, gilet : rendu large, entier dans la carte, légèrement penché
		var ftw := float(tex.get_width())
		var fth := float(tex.get_height())
		var fmaxw := r.size.x * (0.55 if (feat and bool(c.first)) else 0.84)
		var fmaxh := (r.size.y - 70.0) if feat else art - 4.0
		var fs := minf(fmaxw / ftw, fmaxh / fth)
		var fcx := r.position.x + r.size.x * ((0.72 if bool(c.first) else 0.58) if feat else 0.56)
		var fcy := r.position.y + (r.size.y * 0.46 if feat else art * 0.5 + 4.0)
		var frot := -6.0
		if id.begins_with("boom_"):   # long : penché vers le bas à droite, sous le picto du sport
			fs *= 0.9
			fcx = r.position.x + r.size.x * (0.7 if (feat and bool(c.first)) else 0.5)
			frot = 9.0
		elif id.begins_with("fin_") and feat and not bool(c.first):
			fcx = r.position.x + r.size.x * 0.66   # à droite de l'étiquette de famille
		var fbase := Transform2D(0.0, Vector2(_sc, _sc), 0.0, _off + Vector2(0.0, -_yo * _sc))
		draw_set_transform_matrix(fbase * Transform2D(deg_to_rad(frot), Vector2(fcx, fcy)))
		draw_texture_rect(tex, Rect2(-ftw * fs * 0.5, -fth * fs * 0.5, ftw * fs, fth * fs), false)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	elif tex != null:
		var cb := r.end.y                              # bas de la carte
		var cx := r.position.x + r.size.x * ((0.72 if bool(c.first) else 0.66) if feat else 0.69)
		# SÉLECTION : l'objet reste entièrement dans la carte (image de fond, rien ne dépasse en haut)
		var p_h := (r.size.y - 34.0) if feat else CAT_ART * (1.42 if is_sail else 1.4)
		var f := 0.84 if is_sail else 0.62
		var by := (cb - 18.0) if is_sail else (cb if feat else r.position.y + art + 36.0)
		var rot := deg_to_rad(-7.0 if (feat or is_sail) else -9.0)
		var full_h := p_h / f
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		var full_w := full_h * tw / th
		var top := by - p_h
		var lift := 0.5 * full_w * absf(sin(rot))       # le coin bas du côté qui descend reste dans la carte
		var hv := cb - lift - top
		var q := minf(1.0, hv / full_h)
		var base := Transform2D(0.0, Vector2(_sc, _sc), 0.0, _off + Vector2(0.0, -_yo * _sc))
		var xf := base * Transform2D(rot, Vector2(cx, cb - lift))
		draw_set_transform_matrix(xf)
		draw_texture_rect_region(tex, Rect2(-full_w * 0.5, -hv, full_w, hv), Rect2(0.0, 0.0, tw, th * q))
		draw_set_transform_matrix(Transform2D.IDENTITY)
	elif ShopArt.has_art(it):
		# objets sans rendu 3D : visuel dessiné, entièrement dans la carte
		var ah := (r.size.y - 60.0) if feat else art * 0.95
		var ac := Vector2(r.position.x + r.size.x * (0.72 if (feat and bool(c.first)) else 0.68), r.position.y + (r.size.y * 0.46 if feat else art * 0.5 + 6.0))
		ShopArt.draw(self, it, ac, ah, Transform2D(0.0, Vector2(_sc, _sc), 0.0, _off + Vector2(0.0, -_yo * _sc)), locked)
	ShopStyle.draw_card_fade(self, pr, k * _sc, 0.42 if feat else 0.34)
	# pictos du sport : carré opaque en haut à droite de la carte (lisible par-dessus l'objet)
	var icos := _sport_icons(id)
	if not icos.is_empty():
		# accessoires de la grille : colonne de petits pictos, pour ne pas cacher l'objet
		var col := icos.size() > 1 and not feat
		var qs := 78.0 if feat else (50.0 if col else 66.0)
		var stp := Vector2(0.0, qs) if col else Vector2(qs, 0.0)
		var qsz := Vector2(qs, qs) + stp * float(icos.size() - 1)
		var qr := Rect2(Vector2(r.end.x - 18.0 - qsz.x, r.position.y + 16.0), qsz)
		# remi 22 déc. : pas de fond noir derrière les pictos, une ombre portée légère à la place
		for n in icos.size():
			var ip := qs * 0.07
			draw_texture_rect(icos[n], _pr(Rect2(qr.position + stp * float(n) + Vector2(ip, ip) + Vector2(2.5, 3.0), Vector2(qs - ip * 2.0, qs - ip * 2.0))), false,
				Color(0.0, 0.02, 0.06, 0.55))
			draw_texture_rect(icos[n], _pr(Rect2(qr.position + stp * float(n) + Vector2(ip, ip), Vector2(qs - ip * 2.0, qs - ip * 2.0))), false,
				ShopStyle.TEXT_LOCKED if locked else Color.WHITE)
	# stats à gauche
	var stats: Array = it.stats
	var labels := ["VIT", "PLAN", "VIR", "SAUT"]
	var sx := r.position.x + (30.0 if feat else 26.0)
	var sy := r.position.y + art - 96.0
	var dim := locked
	var has_stats := int(stats[0]) + int(stats[1]) + int(stats[2]) + int(stats[3]) > 0
	for j in (4 if has_stats else 0):
		var yy := sy + float(j) * 18.0 + 6.0
		_txt(UITheme.font_bold(), Vector2(sx, yy), labels[j], 13.0, Color(0.55, 0.6, 0.68) if dim else Color(0.78, 0.82, 0.88))
		draw_rect(_pr(Rect2(sx + 40.0, yy - 2.0, 80.0, 4.0)), Color(1, 1, 1, 0.16))
		draw_rect(_pr(Rect2(sx + 40.0, yy - 2.0, 80.0 * float(stats[j]) / 10.0, 4.0)), Color(0.56, 0.6, 0.65) if dim else Color.WHITE)
	if locked:
		var cc := Vector2(r.position.x + r.size.x * 0.5, r.position.y + art * 0.5)
		ShopStyle.draw_lock(self, _pt(cc), (1.15 if feat else 0.8) * _sc)
	# étiquette NOUVEAU sur la première carte de la sélection
	if feat and bool(c.first) and not Shop.owned(id):
		var tf := UITheme.font_num()
		var label := tr("NOUVEAU")
		var w := tf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * _sc)).x / _sc + 34.0
		var tr_ := Rect2(r.position.x + 30.0 + k, r.position.y + 16.0, w, 34.0)
		ShopStyle.draw_slant(self, _pr(tr_), Color.WHITE)
		UITheme.text_mid(self, tf, _pr(tr_).get_center(), label, int(22.0 * _sc), Color(0.04, 0.07, 0.12), 0)
	# nom et prix sur le dégradé
	var ym := r.position.y + art + plate * 0.5 + 1.0
	var nf := UITheme.font_num()
	var nsz := 34.0 if feat else 27.0
	var name_col := Color.WHITE if not locked else ShopStyle.TEXT_LOCKED
	var nm := tr(str(it.name))
	var room := r.size.x - 30.0 - 36.0 - 150.0      # place pour le prix ou l'état à droite
	if st == "buyable" or st == "need_fins":
		room -= 20.0
	while nsz > 18.0 and nf.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, int(nsz)).x > room:
		nsz -= 1.0
	_txt(nf, Vector2(r.position.x + 30.0, ym), nm, nsz, name_col)
	var rx := r.end.x - 36.0
	match st:
		"owned":
			if Shop.equipped(id):
				_txt(nf, Vector2(rx, ym), Shop.equipped_text(id), 26.0, ShopStyle.OWNED_GREEN, 1)
			else:
				_txt(nf, Vector2(rx, ym), "ÉQUIPER", 26.0, Color.WHITE, 1)
		"need_level":
			_txt(nf, Vector2(rx, ym), tr("NIV. %d") % int(it.level), 26.0, ShopStyle.TEXT_LOCKED, 1)
		_:
			if _armed == id:
				_txt(nf, Vector2(rx, ym), "CONFIRMER", 30.0, Color(0.45, 0.72, 1.0), 1)
			else:
				var pc := Color.WHITE if st == "buyable" else Color(1.0, 0.42, 0.38)
				_txt(nf, Vector2(rx - 32.0, ym), ShopStyle.fmt(int(it.price)), 38.0, pc, 1)
				ShopStyle.draw_coin(self, _pt(Vector2(rx - 12.0, ym)), 13.0 * _sc, pc)
	# survol / focus
	if (i == _focus and has_focus()) or i == _hover:
		ShopStyle.draw_outline(self, pr, k * _sc, Color(1, 1, 1, 0.9), 2.0)


## Bloc FINS et niveau : calé sur le bord droit du contenu et sur la ligne du titre.
func _place_back() -> void:
	var s := _sc / K
	if not is_equal_approx(_back.sc, s):
		_back.sc = s
	_back.size = BackArrow.BOX * s
	_back.position = Vector2(BackArrow.MARGIN * s, _off.y + BACK_Y * _sc - _back.size.y * 0.5)


func _place_fins() -> void:
	if _fins == null:
		return
	_fins.set("sc", _sc)
	_fins.offset_right = -(size.x - (_off.x + _x1 * _sc))
	_fins.offset_left = _fins.offset_right - 640.0 * _sc
	_fins.offset_top = _off.y + 50.0 * _sc
	_fins.offset_bottom = _fins.offset_top + 70.0 * _sc
