extends Control
## Page « DÉFIS ET RECORDS » du menu (accueil) : défis du jour, records et statistiques.
## Données : scripts/game/progress.gd (statique, user://progress.cfg) + records des modes.
## Même langage que les autres pages : pas de panneau, angles droits, tout en blanc,
## Barlow Condensed (thème du menu), retour par la flèche commune (back_arrow.gd).
## Construit par menu.gd (preload, pas de class_name) ; refresh() à chaque ouverture.

const Progress = preload("res://scripts/game/progress.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const Wallet = preload("res://scripts/core/wallet.gd")
const BadgesView = preload("res://scripts/ui/badges_view.gd")
const Achievements = preload("res://scripts/game/achievements.gd")
const BackArrow = preload("res://scripts/ui/back_arrow.gd")

signal back

var s := 1.0
var _content: Control
var _tab_btns: Array = []
var _tab := 0           # 0 DÉFIS, 1 RECORDS, 2 SUCCÈS, 3 STATS
var _ghost_btn: Button
var _timer_lbl: Label

const BLUE := Color(0.08, 0.47, 1.0)
const SPEED_STEPS := [20.0, 25.0, 30.0, 35.0, 40.0, 45.0, 50.0, 55.0, 60.0]

func _p(v: float) -> float:
	return v * s

func build(scl: float) -> void:
	s = scl
	_tab_btns.clear()
	for c in get_children():
		c.queue_free()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(BackArrow.MARGIN)
	v.offset_right = -_p(BackArrow.MARGIN)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(8)))
	add_child(v)
	# en-tête fixe en haut : flèche retour et titre à gauche, compte à rebours à droite
	var ttl := _label("DÉFIS", "HeaderLabel")
	BackArrow.place_title(ttl, s)
	add_child(ttl)
	BackArrow.attach(self, s, func() -> void: back.emit())
	var tr := VBoxContainer.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_left = -_p(BackArrow.MARGIN)
	tr.offset_right = -_p(BackArrow.MARGIN)
	tr.offset_top = _p(50)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var cap := _label("NOUVEAUX DÉFIS DANS", "AccentLabel")
	cap.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(cap)
	_timer_lbl = _label("", "HeaderLabel")
	_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(_timer_lbl)
	add_child(tr)
	# onglets
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", roundi(_p(34)))
	for i in 4:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_ALL
		b.set_meta("pad_rect", true)
		b.pressed.connect(func() -> void:
			_tab = i
			refresh())
		tabs.add_child(b)
		_tab_btns.append(b)
	PadUi.tab_row(tabs, _tab_btns, func() -> int: return _tab, func(i: int) -> void:
		_tab = i
		refresh())
	v.add_child(tabs)
	_content = Control.new()
	_content.custom_minimum_size = Vector2(0, _p(470))
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_content)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", roundi(_p(10)))
	_ghost_btn = _button("")
	_ghost_btn.pressed.connect(func() -> void:
		Progress.set_ghost_on(not Progress.ghost_on)
		_ghost_text())
	acts.add_child(_ghost_btn)
	v.add_child(acts)
	refresh()

func first_button() -> Control:
	return _tab_btns[_tab] if _tab_btns.size() > 0 else _ghost_btn

func _ghost_text() -> void:
	Progress._ensure()
	_ghost_btn.text = ("FANTÔME : ACTIVÉ" if Progress.ghost_on else "FANTÔME : DÉSACTIVÉ")

func _style_tab(b: Button, on: bool) -> void:
	var fs := roundi(_p(24))
	b.add_theme_font_override("font", UITheme.font_bold())
	b.add_theme_font_size_override("font_size", fs)
	var col := Color(1, 1, 1, 1.0 if on else 0.5)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, col if k != "font_hover_color" else Color.WHITE)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0, 0, 0, 0)
	st.content_margin_left = 0
	st.content_margin_right = 0
	st.content_margin_top = _p(4)
	st.content_margin_bottom = _p(8)
	st.border_width_bottom = roundi(_p(4))
	st.border_color = BLUE if on else Color(0, 0, 0, 0)
	for k in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(k, st)

func refresh() -> void:
	if _content == null:
		return
	for c in _content.get_children():
		c.queue_free()
	_ghost_text()
	var names := ["DÉFIS", "RECORDS", "SUCCÈS  %d / %d" % [Achievements.count_done(), Achievements.defs().size()], "STATS"]
	for i in 4:
		var b: Button = _tab_btns[i]
		b.text = names[i]
		_style_tab(b, i == _tab)
	var left := Progress.seconds_to_reset()
	@warning_ignore("integer_division")
	_timer_lbl.text = "%d h %02d" % [left / 3600, (left % 3600) / 60]
	match _tab:
		0:
			_build_defis()
		1:
			_build_records()
		2:
			var bv := BadgesView.make(s, _p(1320), _p(470))
			_content.add_child(bv)
		_:
			_build_stats()

# --- Onglet DÉFIS ----------------------------------------------------------------------

func _build_defis() -> void:
	var list := Progress.daily()
	var gap := _p(24)
	var cw := (_p(1320) - gap * 2.0) / 3.0
	var n := 0
	var i := 0
	for c in list:
		var card := _DefiCard.new()
		card.c = c
		card.sc = s
		card.position = Vector2(float(i) * (cw + gap), 0)
		card.size = Vector2(cw, _p(340))
		_content.add_child(card)
		if bool(c.done):
			n += 1
		i += 1
	var bl := _BonusLine.new()
	bl.sc = s
	bl.n = n
	bl.done = Progress.daily_bonus_done()
	bl.position = Vector2(0, _p(364))
	bl.size = Vector2(_p(1320), _p(84))
	_content.add_child(bl)

class _DefiCard extends Control:
	const BLUE := Color(0.08, 0.47, 1.0)
	var c: Dictionary = {}
	var sc := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var done := bool(c.get("done", false))
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(1, 1, 1, 0.06 if done else 0.09))
		if not done:
			draw_rect(Rect2(0, 0, w, h), BLUE, false, maxf(2.0, 3.0 * sc))
		var a := 0.5 if done else 1.0
		var pad := 32.0 * sc
		var txt := TranslationServer.translate(str(c.get("text", "")))
		var tf := UITheme.font_bold()
		var ts := int(32.0 * sc)
		var tw := tf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		var room := w - pad * 2.0
		if tw > room:
			# deux lignes au besoin
			draw_multiline_string(tf, Vector2(pad, pad + ts * 0.8), txt, HORIZONTAL_ALIGNMENT_LEFT, room, ts, 2, Color(1, 1, 1, a))
		else:
			draw_string(tf, Vector2(pad, pad + ts * 0.8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(1, 1, 1, a))
		# gros chiffre de progression
		var goal := float(c.get("goal", 1.0))
		var ratio := 1.0 if done else clampf(float(c.get("prog", 0.0)) / maxf(goal, 0.0001), 0.0, 1.0)
		var c2 := c.duplicate()
		if done:
			c2["done"] = false
			c2["prog"] = goal
		var big := Progress.progress_text(c2)
		var sep := big.find("/")
		var cur := big.strip_edges() if sep < 0 else big.left(sep).strip_edges()
		var rest := "" if sep < 0 else "/ " + big.substr(sep + 1).strip_edges()
		var by := h * 0.56
		var bw := UITheme.text(self, UITheme.font_title(), Vector2(pad, by), cur, int(72.0 * sc), Color(1, 1, 1, a), -1)
		if rest != "":
			UITheme.text(self, UITheme.font_bold(), Vector2(pad + bw + 10.0 * sc, by), rest, int(24.0 * sc), Color(1, 1, 1, 0.55 * a), -1)
		# barre fine
		var yb := h * 0.66
		var bh := maxf(4.0, 6.0 * sc)
		draw_rect(Rect2(pad, yb, room, bh), Color(1, 1, 1, 0.2))
		draw_rect(Rect2(pad, yb, room * ratio, bh), Color(1, 1, 1, a))
		# gain / réussi
		var fy := h - pad
		UITheme.text(self, UITheme.font_title(), Vector2(pad, fy), "+%d" % int(c.get("fins", 0)), int(40.0 * sc), Color(BLUE, 0.55 if done else 1.0), -1)
		if done:
			UITheme.text(self, UITheme.font_caps(2), Vector2(w - pad, fy), "RÉUSSI", int(16.0 * sc), Color(1, 1, 1, 0.6), 1)

class _BonusLine extends Control:
	const BLUE := Color(0.08, 0.47, 1.0)
	var sc := 1.0
	var n := 0
	var done := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.09))
		var pad := 32.0 * sc
		var y := size.y * 0.5
		var w1 := UITheme.text_mid(self, UITheme.font_title(), Vector2(pad, y), "%d / 3" % n, int(44.0 * sc), Color.WHITE)
		UITheme.text_mid(self, UITheme.font_caps(2), Vector2(pad + w1 + 24.0 * sc, y), ("BONUS RÉCLAMÉ" if done else "RÉUSSIS LES 3 DÉFIS POUR LE BONUS"), int(16.0 * sc), Color(1, 1, 1, 0.7))
		UITheme.text_mid(self, UITheme.font_title(), Vector2(size.x - pad, y), "+%d FINS" % Progress.BONUS_ALL, int(42.0 * sc), Color(BLUE, 0.55 if done else 1.0), 1)

# --- Onglet RECORDS ---------------------------------------------------------------------

func _build_records() -> void:
	var hero := _Hero.new()
	hero.sc = s
	var top := Progress.record("top_kts")
	hero.value = _fr(top, 1) if top > 0.0 else "-"
	var prev := 0.0
	var nxt := float(SPEED_STEPS[SPEED_STEPS.size() - 1])
	for st in SPEED_STEPS:
		if top < float(st):
			nxt = float(st)
			break
		prev = float(st)
	hero.next_txt = "PROCHAIN PALIER : %d NDS" % int(nxt)
	hero.ratio = clampf((top - prev) / maxf(nxt - prev, 0.1), 0.0, 1.0)
	hero.size = Vector2(_p(520), _p(440))
	_content.add_child(hero)
	var r := VBoxContainer.new()
	r.position = Vector2(_p(560), 0)
	r.custom_minimum_size.x = _p(760)
	r.size = Vector2(_p(760), _p(440))
	r.add_theme_constant_override("separation", roundi(_p(18)))
	var mr := Progress.mode_records()
	_row(r, "Plus haut saut", _unit(Progress.record("jump_m"), 1, "m"))
	_row(r, "Plus long vol", _unit(Progress.record("air_s"), 1, "s"))
	_row(r, "500 m (moyenne)", _kts(float(mr.get("speed_avg", 0.0)), 2))
	_row(r, "Meilleur combo", "×%d" % int(Progress.record("combo")) if Progress.record("combo") >= 2.0 else "-")
	_row(r, "Downwind Slalom", _time(float(mr.get("race_slalom", 0.0))))
	_row(r, "Foil Race", _time(float(mr.get("race_foil", 0.0))))
	_row(r, "Storm Challenge", _pts(int(mr.get("storm", 0))))
	_content.add_child(r)

class _Hero extends Control:
	const BLUE := Color(0.08, 0.47, 1.0)
	var sc := 1.0
	var value := "-"
	var next_txt := ""
	var ratio := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.09))
		var pad := 36.0 * sc
		UITheme.text(self, UITheme.font_caps(2), Vector2(pad, pad + 14.0 * sc), "VITESSE DE POINTE", int(16.0 * sc), Color(1, 1, 1, 0.75), -1)
		var none := value == "-"
		var w := UITheme.text(self, UITheme.font_bold() if none else UITheme.font_title(), Vector2(pad, size.y * 0.56), "-" if none else value, int(110.0 * sc if none else 170.0 * sc), Color(1, 1, 1, 0.6 if none else 1.0), -1)
		UITheme.text(self, UITheme.font_bold(), Vector2(pad + w + 12.0 * sc, size.y * 0.56), "NDS", int(34.0 * sc), Color(1, 1, 1, 0.8), -1)
		UITheme.text(self, UITheme.font_caps(2), Vector2(pad, size.y * 0.72), next_txt, int(16.0 * sc), Color(1, 1, 1, 0.75), -1)
		var yb := size.y * 0.78
		var bh := maxf(4.0, 6.0 * sc)
		draw_rect(Rect2(pad, yb, size.x - pad * 2.0, bh), Color(1, 1, 1, 0.2))
		draw_rect(Rect2(pad, yb, (size.x - pad * 2.0) * ratio, bh), Color.WHITE)

# --- Onglet STATS -----------------------------------------------------------------------

func _build_stats() -> void:
	var cw := _p(620)
	var a := VBoxContainer.new()
	a.size = Vector2(cw, _p(440))
	a.add_theme_constant_override("separation", roundi(_p(18)))
	_row(a, "Distance parcourue", _unit(Progress.stat("dist_m") / 1000.0, 1, "km"))
	_row(a, "Temps sur l'eau", _hm(Progress.stat("time_s")))
	_row(a, "Temps au planing", _hm(Progress.stat("plane_s")))
	_row(a, "Sauts", _n(Progress.stat("jumps")))
	_row(a, "Figures", _n(Progress.stat("tricks")))
	_row(a, "Backflips et frontflips", _n(Progress.stat("flips")))
	_row(a, "Hélicos", _n(Progress.stat("helicos")))
	_content.add_child(a)
	var b := VBoxContainer.new()
	b.position = Vector2(cw + _p(80), 0)
	b.size = Vector2(cw, _p(440))
	b.add_theme_constant_override("separation", roundi(_p(18)))
	_row(b, "Jibes", _n(Progress.stat("jibes")))
	_row(b, "Virements", _n(Progress.stat("tacks")))
	_row(b, "Chutes", _n(Progress.stat("falls")))
	_row(b, "Courses terminées", _n(Progress.stat("races")))
	_row(b, "Victoires", _n(Progress.stat("wins")))
	_row(b, "Défis réussis", _n(Progress.stat("daily_done")))
	_row(b, "FINS gagnés", _n(float(_fins_total())))
	_content.add_child(b)

static func _fins_total() -> int:
	Wallet.get_balance()
	return Wallet.total

## Défis du jour (page Défis et records, et pause en version compacte). remi 12 déc. : moins
## de texte, plus visuel : une tuile par défi (pictogramme, objectif court, jauge de
## progression, gain en FINS), puis le bonus des trois défis en trois crans.
static func make_daily(scl: float, compact: bool) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi((8.0 if compact else 12.0) * scl))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := Label.new()
	h.text = "DÉFIS DU JOUR"
	h.theme_type_variation = "CapsLabel" if compact else "AccentLabel"
	h.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	v.add_child(h)
	var list := Progress.daily()
	for c in list:
		var t := _DailyTile.new()
		t.c = c
		t.sc = scl
		t.compact = compact
		t.custom_minimum_size = Vector2(0, (62.0 if compact else 96.0) * scl)
		v.add_child(t)
	var b := _BonusRow.new()
	b.sc = scl
	var n := 0
	for c in list:
		if bool(c.done):
			n += 1
	b.n = n
	b.done = Progress.daily_bonus_done()
	b.left = Progress.seconds_to_reset()
	b.custom_minimum_size = Vector2(0, 30.0 * scl)
	v.add_child(b)
	return v

## Tuile d'un défi : parallélogramme en dégradé léger, pictogramme du groupe à gauche,
## objectif, jauge en crans, gain (bleu) ou coche si réussi.
class _DailyTile extends Control:
	const BLUE := Color(0.08, 0.47, 1.0)
	var c: Dictionary = {}
	var sc := 1.0
	var compact := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ratio() -> float:
		if bool(c.get("done", false)):
			return 1.0
		return clampf(float(c.get("prog", 0.0)) / maxf(float(c.get("goal", 1.0)), 0.0001), 0.0, 1.0)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var k := h * UITheme.BUTTON_SKEW * 0.5
		var done := bool(c.get("done", false))
		var a0 := Color(1, 1, 1, 0.16 if not done else 0.08)
		var a1 := Color(1, 1, 1, 0.03)
		draw_polygon(PackedVector2Array([Vector2(k, 0), Vector2(w, 0), Vector2(w - k, h), Vector2(0, h)]), PackedColorArray([a0, a1, a1, a0]))
		# pictogramme
		var ic := Vector2(k * 0.5 + h * 0.42, h * 0.5)
		var r := h * (0.26 if compact else 0.24)
		_icon(ic, r, Color(1, 1, 1, 0.5 if done else 0.95))
		var x := ic.x + r + 16.0 * sc
		var right := w - k - 14.0 * sc
		# gain ou coche à droite
		var big := UITheme.font_title()
		var fsz := int((18.0 if compact else 24.0) * sc)
		var gw := 0.0
		if done:
			var cc := Vector2(right - 12.0 * sc, h * 0.42)
			draw_polyline(PackedVector2Array([cc + Vector2(-10, 0) * sc, cc + Vector2(-3, 7) * sc, cc + Vector2(11, -9) * sc]), Color.WHITE, maxf(2.0, 3.0 * sc), true)
			gw = 30.0 * sc
		else:
			gw = UITheme.text(self, big, Vector2(right, h * 0.48), "+%d" % int(c.get("fins", 0)), fsz, BLUE, 1)
			UITheme.text(self, UITheme.font_caps(2), Vector2(right, h * 0.48 + 15.0 * sc), "FINS", int(11 * sc), Color(BLUE, 0.9), 1)
		# objectif (une ligne, réduite si trop longue)
		var txt := TranslationServer.translate(str(c.get("text", "")))
		var tf := UITheme.font_bold()
		var ts := int((16.0 if compact else 20.0) * sc)
		var room := right - gw - 18.0 * sc - x
		var tw := tf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		if tw > room and tw > 0.0:
			ts = maxi(9, int(float(ts) * room / tw))
		draw_string(tf, Vector2(x, h * 0.42), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(1, 1, 1, 0.55 if done else 1.0))
		# jauge en crans penchés + progression chiffrée
		var segs := 10
		var bh := (7.0 if compact else 9.0) * sc
		var by := h * 0.62
		var bw := room
		var g := 3.0 * sc
		var sw := (bw - g * float(segs - 1) - bh * 0.5) / float(segs)
		var f := _ratio() * float(segs)
		for i in segs:
			var sx := x + float(i) * (sw + g)
			var fill := clampf(f - float(i), 0.0, 1.0)
			var col := Color(1, 1, 1, lerpf(0.15, 1.0, fill)) if not done else Color(1, 1, 1, 0.45)
			draw_colored_polygon(PackedVector2Array([Vector2(sx + bh * 0.5, by), Vector2(sx + bh * 0.5 + sw, by), Vector2(sx + sw, by + bh), Vector2(sx, by + bh)]), col)
		if not compact:
			UITheme.text(self, UITheme.font(), Vector2(x, by + bh + 16.0 * sc), Progress.progress_text(c), int(14 * sc), Color(1, 1, 1, 0.65))

	## Pictogramme selon le défi : vitesse (flèches de vent), saut (arc), mode (drapeau).
	func _icon(ic: Vector2, r: float, col: Color) -> void:
		var lw := maxf(1.5, 2.5 * sc)
		var id := str(c.get("id", ""))
		var grp := 0
		for p in Progress.POOL:
			if str(p[0]) == id:
				grp = int(p[1])
		draw_arc(ic, r * 1.25, 0.0, TAU, 40, Color(col, col.a * 0.35), maxf(1.0, 1.5 * sc), true)
		match grp:
			0:
				for j in 3:
					var y := ic.y - r * 0.5 + r * 0.5 * j
					var x0 := ic.x - r * (0.8 - 0.15 * j)
					draw_line(Vector2(x0, y), Vector2(ic.x + r * 0.7, y), col, lw, true)
				draw_colored_polygon(PackedVector2Array([ic + Vector2(r * 0.95, 0), ic + Vector2(r * 0.55, -r * 0.3), ic + Vector2(r * 0.55, r * 0.3)]), col)
			1:
				var pts := PackedVector2Array()
				for j in 17:
					var u := float(j) / 16.0
					pts.append(ic + Vector2(lerpf(-r * 0.9, r * 0.9, u), r * 0.55 - sin(u * PI) * r * 1.2))
				draw_polyline(pts, col, lw, true)
				draw_line(ic + Vector2(-r, r * 0.6), ic + Vector2(r, r * 0.6), Color(col, col.a * 0.6), lw, true)
			_:
				draw_line(ic + Vector2(-r * 0.45, r * 0.85), ic + Vector2(-r * 0.45, -r * 0.85), col, lw, true)
				var fl := PackedVector2Array([ic + Vector2(-r * 0.45, -r * 0.85), ic + Vector2(r * 0.75, -r * 0.6), ic + Vector2(-r * 0.45, -r * 0.2)])
				draw_colored_polygon(fl, col)

## Bonus des trois défis (trois crans) et temps avant les nouveaux défis.
class _BonusRow extends Control:
	const BLUE := Color(0.08, 0.47, 1.0)
	var sc := 1.0
	var n := 0
	var done := false
	var left := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := size.y * 0.5
		var x := 0.0
		var bh := 12.0 * sc
		for i in 3:
			var on := i < n
			draw_colored_polygon(PackedVector2Array([Vector2(x + bh * 0.5, y - bh * 0.5), Vector2(x + bh * 1.9, y - bh * 0.5), Vector2(x + bh * 1.4, y + bh * 0.5), Vector2(x, y + bh * 0.5)]), Color(1, 1, 1, 1.0 if on else 0.2))
			x += bh * 2.2
		x += 6.0 * sc
		var caps := UITheme.font_caps(2)
		var bw := UITheme.text_mid(self, caps, Vector2(x, y), "BONUS", int(12 * sc), Color(1, 1, 1, 0.7))
		x += bw + 8.0 * sc
		if done:
			UITheme.text_mid(self, UITheme.font_bold(), Vector2(x, y), "RÉUSSI", int(15 * sc), Color.WHITE)
		else:
			UITheme.text_mid(self, UITheme.font_title(), Vector2(x, y), "+%d FINS" % Progress.BONUS_ALL, int(17 * sc), BLUE)
		@warning_ignore("integer_division")
		var tt := "%d h %02d" % [left / 3600, (left % 3600) / 60]
		var tw := UITheme.text_mid(self, UITheme.font_bold(), Vector2(size.x, y), tt, int(15 * sc), Color.WHITE, 1)
		UITheme.text_mid(self, caps, Vector2(size.x - tw - 8.0 * sc, y), "NOUVEAUX DÉFIS DANS", int(11 * sc), Color(1, 1, 1, 0.6), 1)

# --- Briques ---------------------------------------------------------------------------

func _row(v: VBoxContainer, nm: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var a := _label(nm, "DimLabel")
	a.add_theme_font_size_override("font_size", roundi(_p(24)))
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(a)
	var b := _label(value, "ValueLabel")
	b.add_theme_font_size_override("font_size", roundi(_p(30)))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(b)
	v.add_child(row)

func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, _p(h))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "BigButton"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(_p(340), _p(54))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b

static func _fr(v: float, dec: int) -> String:
	return (("%." + str(dec) + "f") % v).replace(".", ",")

static func _kts(v: float, dec: int) -> String:
	return "-" if v <= 0.0 else "%s nds" % _fr(v, dec)

static func _unit(v: float, dec: int, u: String) -> String:
	return "-" if v <= 0.0 else "%s %s" % [_fr(v, dec), u]

static func _time(t: float) -> String:
	return "-" if t <= 0.0 else Progress.fmt_race(t)

static func _pts(n: int) -> String:
	return "-" if n <= 0 else "%s pts" % _thousands(n)

static func _n(v: float) -> String:
	return _thousands(int(v))

static func _hm(sec: float) -> String:
	var m := int(sec / 60.0)
	if m < 60:
		return "%d min" % m
	@warning_ignore("integer_division")
	return "%d h %02d" % [m / 60, m % 60]

static func _thousands(n: int) -> String:
	var t := str(absi(n))
	var out := ""
	while t.length() > 3:
		out = " " + t.right(3) + out
		t = t.left(t.length() - 3)
	return ("-" if n < 0 else "") + t + out
