extends Control
## Page d'accueil (remi 12 déc., refaite le 16 déc.) : le planchiste au centre (scène 3D
## home_scene.gd), le logo en haut à gauche, les FINS en haut à droite, à gauche la carte DÉFIS DU
## JOUR puis la tuile RUSHCUSTOM (boutique, image de preview fournie par remi), QUITTER /
## TUTORIEL / RÉGLAGES en bas à gauche (QUITTER tout à gauche) et le gros bouton JOUER en bas à
## droite.
## Construit par GameMenu._make_main() (menu.gd) : les boutons appellent les fonctions du menu.
## Pas de class_name (preload), comme les autres scripts ajoutés hors éditeur.

const Wallet := preload("res://scripts/core/wallet.gd")
const Progress := preload("res://scripts/game/progress.gd")
const BLUE := Color(0.08, 0.47, 1.0)
const INK := Color(0.0, 0.03, 0.08)

var menu: Control
var _s := 1.0
var play: Button
var daily: Button
var shop: Button
var _fins: Control


func build(p_menu: Control, s: float) -> Control:
	menu = p_menu
	_s = s
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# JOUER en premier enfant : c'est lui qui prend le focus à l'ouverture de l'accueil
	play = _PlayButton.new()
	play.sc = s
	play.anchor_left = 1.0
	play.anchor_right = 1.0
	play.anchor_top = 1.0
	play.anchor_bottom = 1.0
	play.offset_right = -_p(64)
	play.offset_left = play.offset_right - _p(360)
	play.offset_bottom = -_p(64)
	play.offset_top = play.offset_bottom - _p(84)
	play.pressed.connect(Callable(menu, "_open_modes"))
	add_child(play)
	# logo (WIND / RUSH) en haut à gauche
	var logo := TextureRect.new()
	var ltex: Texture2D = load("res://assets/ui/logo_windrush.png")
	logo.texture = ltex
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	var lh := _p(178)
	var lw := lh * float(ltex.get_width()) / float(ltex.get_height())
	logo.position = Vector2(_p(64), _p(44))
	logo.size = Vector2(lw, lh)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)
	# FINS en haut à droite
	_fins = _FinsChip.new()
	_fins.sc = s
	_fins.anchor_left = 1.0
	_fins.anchor_right = 1.0
	_fins.offset_right = -_p(64)
	_fins.offset_left = _fins.offset_right - _p(360)
	_fins.offset_top = _p(50)
	_fins.offset_bottom = _p(50) + _p(70)
	add_child(_fins)
	# carte des défis du jour, à gauche
	daily = _DailyCard.new()
	daily.sc = s
	daily.anchor_top = 1.0
	daily.anchor_bottom = 1.0
	daily.offset_left = _p(64)
	daily.offset_right = _p(64) + _p(400)
	daily.offset_bottom = -_p(344)
	daily.offset_top = daily.offset_bottom - _p(300)
	daily.pressed.connect(func() -> void: menu.call("_show", GameMenu.Page.RECORDS))
	add_child(daily)
	# tuile RUSHCUSTOM (boutique) sous les défis : image de preview, titre, sous-titre
	shop = _ShopTile.new()
	shop.sc = s
	shop.anchor_top = 1.0
	shop.anchor_bottom = 1.0
	shop.offset_left = _p(64)
	shop.offset_right = _p(64) + _p(400)
	shop.offset_bottom = -_p(150)
	shop.offset_top = shop.offset_bottom - _p(150)
	shop.pressed.connect(Callable(menu, "_open_custom"))
	add_child(shop)
	# boutons secondaires en bas à gauche
	var row := HBoxContainer.new()
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = _p(64)
	row.offset_right = _p(64) + _p(700)
	row.offset_bottom = -_p(70)
	row.offset_top = row.offset_bottom - _p(44)
	row.add_theme_constant_override("separation", roundi(_p(34)))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for d in [["Quitter", "_quit"], ["Tutoriel", "_start_tuto"], ["Réglages", "_open_settings"]]:
		var b := _TextButton.new()
		b.sc = s
		b.label = d[0]
		b.pressed.connect(Callable(menu, d[1]))
		row.add_child(b)
	add_child(row)
	# navigation à la manette / au clavier entre les blocs
	play.focus_neighbor_left = play.get_path_to(row.get_child(row.get_child_count() - 1))
	play.focus_neighbor_top = play.get_path_to(daily)
	daily.focus_neighbor_bottom = daily.get_path_to(shop)
	daily.focus_neighbor_right = daily.get_path_to(play)
	shop.focus_neighbor_top = shop.get_path_to(daily)
	shop.focus_neighbor_bottom = shop.get_path_to(row.get_child(0))
	shop.focus_neighbor_right = shop.get_path_to(play)
	return self

func _p(v: float) -> float:
	return v * _s

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		if _fins != null:
			_fins.call("refresh")
		if daily != null:
			daily.call("refresh")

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
	var lw := _p(780)
	var m := lw * 0.4
	var a0 := Color(INK, 0.66)
	var a1 := Color(INK, 0.34)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(m, 0), Vector2(m, vp.y), Vector2(0, vp.y)]), PackedColorArray([a0, a1, a1, a0]))
	draw_polygon(PackedVector2Array([Vector2(m, 0), Vector2(lw, 0), Vector2(lw, vp.y), Vector2(m, vp.y)]), PackedColorArray([a1, c1, c1, a1]))


## Bouton JOUER (remi 13 déc. : plus sobre) : aplat bleu penché sans liseré, texte blanc,
## chevron fin à droite ; au survol il s'éclaircit, un reflet le traverse, le chevron avance.
class _PlayButton extends Button:
	var sc := 1.0
	var _hot := 0.0
	var _sweep := 0.0

	func _ready() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_ALL
		set_meta("ui_sfx_kind", "play")   # son de validation JOUER (ui_sfx.gd)
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())

	func _process(dt: float) -> void:
		var on := is_hovered() or has_focus()
		var nv := move_toward(_hot, 1.0 if on else 0.0, dt * 5.0)
		if on and _sweep < 1.0:
			_sweep = minf(1.0, _sweep + dt * 1.6)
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
		draw_polygon(pts, PackedColorArray([c0, c0, c1, c1]))
		# survol / focus : reflet qui traverse le bouton une fois, sans trait dessous
		if _hot > 0.01:
			var u := _sweep
			var band := 46.0 * sc
			var x0 := lerpf(-band - k, w + k, u)
			var sh := PackedVector2Array([Vector2(x0 + k, 0), Vector2(x0 + k + band, 0), Vector2(x0 + band - k, h), Vector2(x0 - k, h)])
			for poly in Geometry2D.intersect_polygons(sh, pts):
				draw_colored_polygon(poly, Color(1, 1, 1, 0.16 * _hot))
		var label := tr("Jouer").to_upper()
		var fs := int(h * 0.5)
		UITheme.text_mid(self, UITheme.font_title(3), Vector2(k + 30.0 * sc, h * 0.5), label, fs, Color.WHITE)
		# chevron fin
		var ax := w - k - 40.0 * sc + 6.0 * sc * _hot
		var ay := h * 0.5
		var a := 11.0 * sc
		draw_polyline(PackedVector2Array([Vector2(ax - a * 0.55, ay - a), Vector2(ax + a * 0.45, ay), Vector2(ax - a * 0.55, ay + a)]), Color.WHITE, 3.0 * sc, true)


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


## Solde de FINS : pièce 3D blanc bleuté qui tourne lentement (fin_coin_3d.gd, même
## silhouette que le jeton du HUD) et compteur, sans fond.
class _FinsChip extends Control:
	const Wallet := preload("res://scripts/core/wallet.gd")
	const Coin3D := preload("res://scripts/ui/fin_coin_3d.gd")
	var sc := 1.0
	var _val := 0
	var _coin: Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_coin = Coin3D.new()
		add_child(_coin)
		refresh()

	func refresh() -> void:
		_val = Wallet.get_balance()
		queue_redraw()

	func _draw() -> void:
		var h := size.y
		var num := _fmt(_val)
		var fs := int(h * 0.66)
		var f := UITheme.font_title(1)
		var tw := f.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var lab := "FINS"
		var lf := UITheme.font_caps(2)
		var ls := int(15 * sc)
		var lw := lf.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x
		var r := h * 0.5
		var w := r * 2.0 + 18.0 * sc + tw + 10.0 * sc + lw + 34.0 * sc
		var x0 := size.x - w
		# sans fond (remi 13 déc.) : une ombre douce sous le texte suffit à le lire
		x0 += 34.0 * sc
		var cx := x0 + r
		_coin.position = Vector2(cx - r, h * 0.5 - r)
		_coin.size = Vector2(r * 2.0, r * 2.0)
		var tx := cx + r * 0.84 + 10.0 * sc   # la pièce occupe ~84 % de sa vignette 3D
		var sh := Vector2(2.0, 2.0) * sc
		UITheme.text(self, f, Vector2(tx, h * 0.72) + sh, num, fs, Color(0, 0, 0, 0.35))
		UITheme.text(self, f, Vector2(tx, h * 0.72), num, fs, Color.WHITE)
		UITheme.text(self, lf, Vector2(tx + tw + 8.0 * sc, h * 0.72) + sh, lab, ls, Color(0, 0, 0, 0.3))
		UITheme.text(self, lf, Vector2(tx + tw + 8.0 * sc, h * 0.72), lab, ls, Color(1, 1, 1, 0.8))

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
