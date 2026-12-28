extends VBoxContainer
## Onglet BOUTIQUE de la page RUSHCUSTOM (custom_page.gd le charge s'il existe) :
## niveau du rider, solde de FINS, catalogue par catégorie (Planches, Voiles). Chaque objet est
## possédé (ÉQUIPER), achetable (ACHETER, deux clics), trop haut pour le niveau (cadenas, NIV. X)
## ou trop cher (il manque N FINS). Données : scripts/core/shop.gd. Pas de class_name.

const Shop := preload("res://scripts/core/shop.gd")
const RiderLevel := preload("res://scripts/core/rider_level.gd")
const Wallet := preload("res://scripts/core/wallet.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")

const BLUE := Color(0.08, 0.47, 1.0)
const RED := Color(1.0, 0.42, 0.38)

var _s := 1.0
var _cat := "board"
var _cat_btns: Array[Button] = []
var _list: VBoxContainer
var _head: _Head
var _armed := ""            # objet dont l'achat attend la confirmation (2e clic)
var _armed_t: SceneTreeTimer = null


func build(s: float) -> void:
	for c in get_children():
		c.queue_free()
	_s = s
	_cat_btns.clear()
	add_theme_constant_override("separation", roundi(_p(10)))
	_head = _Head.new()
	_head.sc = s
	_head.custom_minimum_size = Vector2(0, _p(74))
	add_child(_head)
	var subs := HBoxContainer.new()
	subs.add_theme_constant_override("separation", roundi(_p(6)))
	add_child(subs)
	var cats: Array = Shop.CATS
	for i in cats.size():
		var key: String = str(cats[i][0])
		var b := Button.new()
		b.text = str(cats[i][1])
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, _p(38))
		b.pressed.connect(func() -> void: _set_cat(key))
		subs.add_child(b)
		_cat_btns.append(b)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", roundi(_p(8)))
	scroll.add_child(_list)
	_set_cat(_cat)


func refresh() -> void:
	_armed = ""
	_fill()


func _p(v: float) -> float:
	return v * _s


func _set_cat(cat: String) -> void:
	_cat = cat
	_armed = ""
	for i in _cat_btns.size():
		_cat_btns[i].set_pressed_no_signal(str(Shop.CATS[i][0]) == cat)
	_fill()


func _fill() -> void:
	if _list == null:
		return
	for c in _list.get_children():
		c.queue_free()
	_head.queue_redraw()
	# possédés d'abord, puis achetables, puis le reste par niveau
	var arr: Array = Shop.items(_cat)
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := _rank(str(a.id))
		var rb := _rank(str(b.id))
		if ra != rb:
			return ra < rb
		return int(a.level) < int(b.level))
	for it in arr:
		_list.add_child(_card(it))


func _rank(id: String) -> int:
	match Shop.status(id):
		"owned":
			return 0
		"buyable":
			return 1
		"need_fins":
			return 2
	return 3


func _card(it: Dictionary) -> Control:
	var id := str(it.id)
	var st: String = Shop.status(id)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.07 if st != "need_level" else 0.035)
	sb.set_corner_radius_all(roundi(_p(10)))
	sb.set_content_margin_all(_p(12))
	if st == "owned" and Shop.equipped(id):
		sb.border_color = Color(1, 1, 1, 0.85)
		sb.set_border_width_all(maxi(1, roundi(_p(2))))
	panel.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(14)))
	panel.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", roundi(_p(4)))
	row.add_child(left)
	var name := Label.new()
	name.text = str(it.name)
	name.theme_type_variation = "ValueLabel"
	name.modulate.a = 1.0 if st != "need_level" else 0.55
	left.add_child(name)
	var fam := Label.new()
	fam.text = tr(str(it.family)).to_upper()
	fam.theme_type_variation = "CapsLabel"
	left.add_child(fam)
	var desc := Label.new()
	desc.text = tr(str(it.desc))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = _p(300)
	desc.modulate.a = 0.8 if st != "need_level" else 0.45
	left.add_child(desc)
	var bars := _Bars.new()
	bars.sc = _s
	bars.values = it.stats
	bars.dim = st == "need_level"
	bars.custom_minimum_size = Vector2(0, _p(46))
	left.add_child(bars)
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.custom_minimum_size.x = _p(170)
	right.add_theme_constant_override("separation", roundi(_p(4)))
	row.add_child(right)
	var b := Button.new()
	b.custom_minimum_size = Vector2(_p(170), _p(46))
	right.add_child(b)
	var note := Label.new()
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", UITheme.px(13, _s))
	right.add_child(note)
	match st:
		"owned":
			if Shop.equipped(id):
				b.text = tr("ÉQUIPÉ")
				b.disabled = true
			else:
				b.text = tr("ÉQUIPER")
				b.pressed.connect(func() -> void:
					UI_SFX.play("click")
					Shop.equip(id)
					_fill())
		"buyable", "need_fins":
			var armed := _armed == id
			b.text = tr("CONFIRMER") if armed else "%s  %s" % [tr("ACHETER"), Shop.fmt(int(it.price))]
			_blue(b, st == "buyable")
			if st == "buyable":
				b.pressed.connect(func() -> void: _on_buy(id))
			else:
				b.disabled = true
				note.text = tr("Il manque %s FINS") % Shop.fmt(int(it.price) - Wallet.get_balance())
				note.add_theme_color_override("font_color", RED)
		_:
			b.text = tr("NIVEAU %d") % int(it.level)
			b.disabled = true
			note.text = "%s  ·  %s FINS" % [tr("Verrouillé"), Shop.fmt(int(it.price))]
			note.modulate.a = 0.65
	return panel


func _on_buy(id: String) -> void:
	if _armed != id:
		_armed = id
		UI_SFX.play("click")
		var t := get_tree().create_timer(3.0)
		_armed_t = t
		t.timeout.connect(func() -> void:
			if _armed_t == t and _armed == id:
				_armed = ""
				_fill())
		_fill()
		return
	_armed = ""
	if Shop.buy(id):
		UI_SFX.play("click")
		Shop.equip(id)
	_fill()


func _blue(b: Button, active: bool) -> void:
	for sname in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		var c := BLUE
		if sname == "hover" or sname == "hover_pressed":
			c = BLUE.lightened(0.15)
		elif sname == "disabled" or not active:
			c = Color(BLUE.r, BLUE.g, BLUE.b, 0.3)
		sb.bg_color = c
		sb.set_corner_radius_all(roundi(_p(8)))
		b.add_theme_stylebox_override(sname, sb)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.6))


# =====================================================================================
## Bandeau du haut : niveau, barre d'XP, solde de FINS.
class _Head extends Control:
	var sc := 1.0

	func _draw() -> void:
		var pr := RiderLevel.progress()
		var f := UITheme.font_num()
		var fs := UITheme.px(26, sc)
		var lv := "%s %d" % [tr("NIVEAU"), int(pr.level)]
		draw_string(f, Vector2(0, fs), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		var fins := Shop.fmt(Wallet.get_balance()) + " FINS"
		var fw := f.get_string_size(fins, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(size.x - fw, fs), fins, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, BLUE)
		var bar := Rect2(0, fs + 14.0 * sc, size.x, 12.0 * sc)
		draw_rect(bar, Color(1, 1, 1, 0.14))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(pr.frac), bar.size.y)), BLUE)
		var fs2 := UITheme.px(14, sc)
		var t := tr("NIVEAU MAXIMUM") if bool(pr.max) else "%d / %d XP" % [int(pr.into), int(pr.need)]
		draw_string(f, Vector2(0, bar.end.y + fs2 + 4.0 * sc), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1, 1, 1, 0.7))



# =====================================================================================
## Quatre barres de caractéristiques (vitesse, planing, maniabilité, saut).
class _Bars extends Control:
	var sc := 1.0
	var values: Array = []
	var dim := false
	const NAMES := ["VITESSE", "PLANING", "VIRAGE", "SAUT"]

	func _draw() -> void:
		var f := UITheme.font_num()
		var fs := UITheme.px(12, sc)
		var cw := size.x / 4.0
		for i in mini(4, values.size()):
			var x := cw * i
			var w := cw - 10.0 * sc
			draw_string(f, Vector2(x, fs), tr(NAMES[i]), HORIZONTAL_ALIGNMENT_LEFT, w + 8.0 * sc, fs, Color(1, 1, 1, 0.5 if dim else 0.7))
			var r := Rect2(x, fs + 7.0 * sc, w, 7.0 * sc)
			draw_rect(r, Color(1, 1, 1, 0.12))
			draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(float(values[i]) / 10.0, 0.0, 1.0), r.size.y)), Color(1, 1, 1, 0.4 if dim else 0.9))
