extends Control
## Page « DÉFIS ET RECORDS » du menu (accueil) : défis du jour, records et statistiques.
## Données : scripts/game/progress.gd (statique, user://progress.cfg) + records des modes.
## Même langage que les autres pages : pas de panneau, angles droits, tout en blanc,
## Barlow Condensed (thème du menu), un seul bouton bleu (Retour reste gris ici).
## Construit par menu.gd (preload, pas de class_name) ; refresh() à chaque ouverture.

const Progress = preload("res://scripts/game/progress.gd")
const Wallet = preload("res://scripts/core/wallet.gd")

signal back

var s := 1.0
var _body: HBoxContainer
var _ghost_btn: Button

func _p(v: float) -> float:
	return v * s

func build(scl: float) -> void:
	s = scl
	for c in get_children():
		c.queue_free()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = _p(110)
	v.offset_right = -_p(110)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", roundi(_p(10)))
	add_child(v)
	var tag := _label("WINDRUSH", "AccentLabel")
	tag.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	v.add_child(tag)
	v.add_child(_label("DÉFIS ET RECORDS", "HeaderLabel"))
	v.add_child(_spacer(18))
	_body = HBoxContainer.new()
	_body.add_theme_constant_override("separation", roundi(_p(64)))
	v.add_child(_body)
	v.add_child(_spacer(22))
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", roundi(_p(10)))
	var rb := _button("Retour")
	rb.pressed.connect(func() -> void: back.emit())
	acts.add_child(rb)
	_ghost_btn = _button("")
	_ghost_btn.pressed.connect(func() -> void:
		Progress.set_ghost_on(not Progress.ghost_on)
		_ghost_text())
	acts.add_child(_ghost_btn)
	v.add_child(acts)
	refresh()

func first_button() -> Control:
	return _ghost_btn

func _ghost_text() -> void:
	Progress._ensure()
	_ghost_btn.text = ("FANTÔME : ACTIVÉ" if Progress.ghost_on else "FANTÔME : DÉSACTIVÉ")

func refresh() -> void:
	if _body == null:
		return
	for c in _body.get_children():
		c.queue_free()
	_ghost_text()
	var col_w := _p(420)
	# défis du jour
	var d := make_daily(s, false)
	d.custom_minimum_size.x = col_w
	_body.add_child(d)
	# records
	var r := _column("RECORDS", col_w)
	var mr := Progress.mode_records()
	_row(r, "Vitesse de pointe", _kts(Progress.record("top_kts"), 1))
	_row(r, "500 m (moyenne)", _kts(float(mr.get("speed_avg", 0.0)), 2))
	_row(r, "Plus haut saut", _unit(Progress.record("jump_m"), 1, "m"))
	_row(r, "Plus long vol", _unit(Progress.record("air_s"), 1, "s"))
	_row(r, "Meilleur combo", "×%d" % int(Progress.record("combo")) if Progress.record("combo") >= 2.0 else "-")
	_row(r, "Plus longue session", _unit(Progress.record("session_km"), 1, "km"))
	_row(r, "Régate classique", _time(float(mr.get("race_banane", 0.0))))
	_row(r, "Downwind Slalom", _time(float(mr.get("race_slalom", 0.0))))
	_row(r, "Figure 8 Slalom", _time(float(mr.get("race_fig8", 0.0))))
	_row(r, "Storm Challenge", _pts(int(mr.get("storm", 0))))
	_body.add_child(r)
	# statistiques
	var t := _column("STATISTIQUES", col_w)
	_row(t, "Distance parcourue", _unit(Progress.stat("dist_m") / 1000.0, 1, "km"))
	_row(t, "Temps sur l'eau", _hm(Progress.stat("time_s")))
	_row(t, "Temps au planing", _hm(Progress.stat("plane_s")))
	_row(t, "Sauts", _n(Progress.stat("jumps")))
	_row(t, "Figures", _n(Progress.stat("tricks")))
	_row(t, "Backflips et frontflips", _n(Progress.stat("flips")))
	_row(t, "Hélicos", _n(Progress.stat("helicos")))
	_row(t, "Jibes", _n(Progress.stat("jibes")))
	_row(t, "Virements", _n(Progress.stat("tacks")))
	_row(t, "Chutes", _n(Progress.stat("falls")))
	_row(t, "Courses terminées", _n(Progress.stat("races")))
	_row(t, "Victoires", _n(Progress.stat("wins")))
	_row(t, "Runs de vitesse", _n(Progress.stat("speed_runs")))
	_row(t, "Défis réussis", _n(Progress.stat("daily_done")))
	_row(t, "FINS gagnés", _n(float(_fins_total())))
	_body.add_child(t)

static func _fins_total() -> int:
	Wallet.get_balance()
	return Wallet.total

## Liste des défis du jour (page Défis et records, et pause en version compacte).
static func make_daily(scl: float, compact: bool) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi((6.0 if compact else 10.0) * scl))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := Label.new()
	h.text = "DÉFIS DU JOUR"
	h.theme_type_variation = "CapsLabel" if compact else "AccentLabel"
	h.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	v.add_child(h)
	for c in Progress.daily():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", roundi(12.0 * scl))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var done := bool(c.done)
		var tl := Label.new()
		tl.text = str(c.text)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.modulate = Color(1, 1, 1, 0.5 if done else 1.0)
		if compact:
			tl.add_theme_font_size_override("font_size", roundi(17.0 * scl))
		row.add_child(tl)
		var pl := Label.new()
		pl.text = Progress.progress_text(c)
		pl.theme_type_variation = "ValueLabel" if not compact else ""
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if compact:
			pl.add_theme_font_size_override("font_size", roundi(17.0 * scl))
		row.add_child(pl)
		v.add_child(row)
		if not compact:
			var fl := Label.new()
			fl.text = "Défi réussi" if done else "+%d FINS" % int(c.fins)
			fl.theme_type_variation = "DimLabel"
			v.add_child(fl)
	if not compact:
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(0, 8.0 * scl)
		v.add_child(sp)
		var b := Label.new()
		b.text = "Bonus des trois défis : réussi" if Progress.daily_bonus_done() else "Bonus des trois défis : +%d FINS" % Progress.BONUS_ALL
		b.theme_type_variation = "DimLabel"
		v.add_child(b)
	var left := Progress.seconds_to_reset()
	var nl := Label.new()
	@warning_ignore("integer_division")
	nl.text = "Nouveaux défis dans %d h %02d" % [left / 3600, (left % 3600) / 60]
	nl.theme_type_variation = "DimLabel"
	if compact:
		nl.add_theme_font_size_override("font_size", roundi(14.0 * scl))
	v.add_child(nl)
	return v

# --- Briques ---------------------------------------------------------------------------

func _column(title: String, w: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = w
	v.add_theme_constant_override("separation", roundi(_p(6)))
	var h := _label(title, "AccentLabel")
	h.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	v.add_child(h)
	return v

func _row(v: VBoxContainer, nm: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var a := _label(nm, "DimLabel")
	a.add_theme_font_size_override("font_size", roundi(_p(19)))
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(a)
	var b := _label(value, "ValueLabel")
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
