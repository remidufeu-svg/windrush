extends VBoxContainer
## Page RÉGLAGES > COMMANDES : liste des actions avec deux touches clavier et une commande manette,
## clic sur une case puis appui sur la nouvelle touche. Conflits signalés (2e appui = échange),
## Suppr efface la case, Échap annule. Sauvegarde dans user://controls.cfg (keybinds.gd).

const Keybinds := preload("res://scripts/core/keybinds.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const Glyph := preload("res://scripts/ui/pad_glyph.gd")
const SplitInput := preload("res://scripts/game/split_input.gd")

var m: Node                      # menu (briques : _sec, _note, _label, _white_toggle, _p)
var _rows: Dictionary = {}       # action -> {"k0": Button, "k1": Button, "pad": Button, "rst": Button}
var _status: Label
var _msgs: Dictionary = {}       # action -> Label sous la ligne (message visible même en bas de page)
var _cap := {}                   # {"action", "slot" (0, 1 ou 2 = manette)}
var _last := ""                  # dernière action ouverte
var _pending := {}               # {"s", "other"} : conflit en attente de confirmation
var _t0 := 0.0
var _combos: Array = []          # [Label, modèle] : combinaisons à réécrire après un remappage

func build(menu: Node) -> void:
	m = menu
	add_theme_constant_override("separation", roundi(m._p(8)))
	_status = m._label("", "DimLabel")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, m._p(44))
	add_child(_status)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", roundi(m._p(12)))
	var rb := Button.new()
	rb.text = "Réinitialiser"
	rb.custom_minimum_size = Vector2(m._p(260), m._p(46))
	m._white_toggle(rb)
	rb.pressed.connect(func() -> void:
		_cancel()
		Keybinds.reset_all()
		_refresh()
		_say("Commandes remises par défaut."))
	top.add_child(rb)
	add_child(top)
	var grp := ""
	for a in Keybinds.ACTIONS:
		if a[2] != grp:
			grp = a[2]
			var h: Label = m._label(str(grp).to_upper(), "SubHeader")
			add_child(m._spacer(16))
			add_child(h)
			add_child(_head_row())
		add_child(_row(a[0], a[1]))
	_section("Manette, en plus des boutons")
	for f in Keybinds.PAD_FIXED:
		_fixed_row(str(f[1]), [_tr_stick(str(f[0]))])
	for i in Keybinds.COMBOS.size():
		var c: Array = Keybinds.COMBOS[i]
		_section(str(c[0]))
		m._note(self, str(c[1]))
		_fixed_row("", ["Clavier", "Manette"], 330)
		for j in c[2].size():
			var t: Array = c[2][j]
			var kl := _fixed_row(str(t[1]), ["", ""], 330)
			_combos.append([kl, str(t[0]), "clavier"])
			_combos.append([kl.get_parent().get_child(2), str(Keybinds.PAD_COMBOS[i][j]), "manette"])
	_section("2 joueurs")
	_fixed_row("", ["Joueur 1", "Joueur 2"])
	for id in Keybinds.DUO:
		_fixed_row(Keybinds.label_of(id), [_duo_key("zqsd", id), _duo_key("fleches", id)])
	_section("Raccourcis fixes")
	for f in Keybinds.FIXED:
		_fixed_row(str(f[1]), [str(f[0])])
	_refresh()
	_say("Clique sur une case, puis appuie sur la nouvelle touche ou le bouton de la manette.")

func _section(title: String) -> void:
	add_child(m._spacer(18))
	add_child(m._label(title.to_upper(), "SubHeader"))

## Ligne non modifiable, alignée sur les lignes du haut : libellé à gauche, touches à droite.
## Rend le premier Label de touche.
func _fixed_row(text: String, keys: Array, w := 170) -> Label:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", roundi(m._p(10)))
	var l: Label = m._label(text, "DimLabel")
	l.custom_minimum_size = Vector2(m._p(400), 0)
	r.add_child(l)
	var first: Label = null
	for k in keys:
		var kl: Label = m._label(str(k), "ValueLabel")
		kl.custom_minimum_size = Vector2(m._p(w), 0)
		r.add_child(kl)
		if first == null:
			first = kl
	add_child(r)
	return first

func _tr_stick(t: String) -> String:
	return t.replace("Stick G ", tr("Stick G") + " ")

## Touches d'un joueur en écran partagé (« Ctrl droit  ·  Pavé 0 »).
func _duo_key(side: String, id: String) -> String:
	var out: Array = []
	for k in SplitInput.KEYS[side][id]:
		if k == KEY_CTRL:
			out.append(tr("Ctrl droit"))
		elif k == KEY_SHIFT:
			out.append(tr("Maj droite"))
		else:
			# pavé numérique : nom direct, sinon il s'affiche sous ses fonctions sans Verr Num (INSERT, END)
			var kp: bool = k >= KEY_KP_PERIOD and k <= KEY_KP_9
			out.append(Keybinds.key_name(("l:%d" if kp else "p:%d") % k))
	return "  ·  ".join(out)

func _head_row() -> Control:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", roundi(m._p(10)))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(m._p(400), 0)
	r.add_child(sp)
	for t in ["Touche", "Touche 2", "Manette"]:
		var l: Label = m._label(t, "CapsLabel")
		l.custom_minimum_size = Vector2(m._p(170), 0)
		l.modulate = Color(1, 1, 1, 0.55)
		r.add_child(l)
	return r

func _row(action: String, text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(m._p(4)))
	var r := HBoxContainer.new()
	box.add_child(r)
	var ml: Label = m._label("", "DimLabel")
	ml.visible = false
	ml.modulate = Color(1, 1, 1, 0.85)
	ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ml.custom_minimum_size = Vector2(m._p(900), 0)
	box.add_child(ml)
	_msgs[action] = ml
	r.add_theme_constant_override("separation", roundi(m._p(10)))
	var l: Label = m._label(text, "ValueLabel")
	l.custom_minimum_size = Vector2(m._p(400), 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(l)
	var d := {}
	for i in 3:
		var b := Button.new()
		b.custom_minimum_size = Vector2(m._p(170), m._p(42))
		b.clip_text = true
		m._white_toggle(b)
		b.pressed.connect(_begin.bind(action, i))
		r.add_child(b)
		d["k0" if i == 0 else ("k1" if i == 1 else "pad")] = b
		if i == 2:   # touche Xbox dessinée au milieu de la case
			b.draw.connect(func() -> void:
				if str(b.get_meta("code", "")) != "":
					Glyph.draw(b, b.get_meta("code"), b.size * 0.5, b.size.y * 0.78))
	var rst := Button.new()
	rst.text = "Défaut"
	rst.custom_minimum_size = Vector2(m._p(110), m._p(42))
	m._white_toggle(rst)
	rst.pressed.connect(func() -> void:
		_cancel()
		Keybinds.reset_action(action)
		_refresh()
		_say(tr("« %s » remis par défaut.") % tr(text), action))
	r.add_child(rst)
	d["rst"] = rst
	_rows[action] = d
	return box

func _refresh() -> void:
	for c in _combos:
		(c[0] as Label).text = Keybinds.subst(_tr_stick(c[1]), c[2])
	for id in _rows:
		var d: Dictionary = _rows[id]
		var ks := Keybinds.keys_of(id)
		for i in 2:
			var b: Button = d["k%d" % i]
			b.text = Keybinds.key_name(ks[i]) if i < ks.size() else "—"
			b.set_pressed_no_signal(false)
		var pb: Button = d["pad"]
		var pn := Keybinds.pad_name(Keybinds.pad_of(id))
		var code := Keybinds.pad_of(id)
		pb.set_meta("code", code if Glyph.known(code) else "")
		pb.text = "" if Glyph.known(code) else (pn if pn != "" else "—")
		pb.queue_redraw()
		(d["rst"] as Button).visible = Keybinds.is_modified(id)
		# au bout de la ligne, « droite » reste sur la ligne : Godot remontait sinon tout en haut de la page
		var last: Button = d["rst"] if (d["rst"] as Button).visible else pb
		pb.focus_neighbor_right = pb.get_path_to(last)
		last.focus_neighbor_right = NodePath(".")

## Message : sous la ligne de l'action concernée (visible où que l'on soit dans la page), sinon en haut.
func _say(t: String, action := "") -> void:
	for id in _msgs:
		(_msgs[id] as Label).visible = false
	if action != "" and _msgs.has(action):
		var l: Label = _msgs[action]
		l.text = t
		l.visible = t != ""
		_reveal.call_deferred(l)
		if _status != null:
			_status.text = ""
	elif _status != null:
		_status.text = t

## Le message sous la dernière ligne visible tombait sous le bord de la page.
func _reveal(l: Control) -> void:
	await get_tree().process_frame
	var p := get_parent()
	while p != null and not p is ScrollContainer:
		p = p.get_parent()
	if p != null and is_instance_valid(l) and l.is_visible_in_tree():
		(p as ScrollContainer).ensure_control_visible(l)

# --- Capture -----------------------------------------------------------------------

func _begin(action: String, slot: int) -> void:
	_cancel(false)
	_cap = {"action": action, "slot": slot}
	_last = action
	_pending = {}
	_t0 = Time.get_ticks_msec() / 1000.0
	var d: Dictionary = _rows[action]
	var b: Button = d["k0"] if slot == 0 else (d["k1"] if slot == 1 else d["pad"])
	b.text = "…"
	b.set_meta("code", "")
	PadUi.capture = true
	_say(tr("Appuie sur la nouvelle commande pour « %s ». Échap : annuler. Suppr : effacer.") % tr(Keybinds.label_of(action)), action)

func _cancel(refresh := true) -> void:
	_cap = {}
	_pending = {}
	if refresh:
		_refresh()

func _process(_dt: float) -> void:
	if _cap.is_empty() and PadUi.capture:
		PadUi.capture = false

func _input(e: InputEvent) -> void:
	if _cap.is_empty() or not is_visible_in_tree():
		return
	var slot: int = _cap["slot"]
	if e is InputEventAction:
		get_viewport().set_input_as_handled()   # la croix qu'on est en train d'attribuer ne déplace pas la sélection
		return
	var s := ""
	if e is InputEventKey:
		var k := e as InputEventKey
		if not k.pressed or k.echo:
			return
		get_viewport().set_input_as_handled()
		var code: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
		if code == KEY_ESCAPE:
			var ca: String = _cap["action"]
			_cancel()
			_say(tr("Annulé."), ca)
			return
		if code == KEY_DELETE or (code == KEY_BACKSPACE and slot != 2):
			_commit("")
			return
		if slot == 2:
			return   # case manette : le clavier ne sert qu'à annuler / effacer
		s = "p:%d" % code
	elif e is InputEventJoypadButton:
		var jb := e as InputEventJoypadButton
		if not jb.pressed:
			return
		get_viewport().set_input_as_handled()
		if slot != 2:   # case clavier ouverte à la manette : sans clavier sous la main, on resterait coincé
			_cancel()
			_say("Cette case est pour le clavier. Case de droite : manette.", _last)
			return
		s = "b:%d" % jb.button_index
	elif e is InputEventJoypadMotion:
		var jm := e as InputEventJoypadMotion
		if slot != 2 or Time.get_ticks_msec() / 1000.0 - _t0 < 0.3:
			return
		var trig := jm.axis == JOY_AXIS_TRIGGER_LEFT or jm.axis == JOY_AXIS_TRIGGER_RIGHT
		if (trig and jm.axis_value < 0.7) or (not trig and absf(jm.axis_value) < 0.7):
			return
		get_viewport().set_input_as_handled()
		s = "a:%d:%d" % [jm.axis, 1 if jm.axis_value > 0.0 else -1]
	else:
		return
	_commit(s)

func _commit(s: String) -> void:
	var action: String = _cap["action"]
	var slot: int = _cap["slot"]
	if s != "":
		var other := Keybinds.conflict(action, s)
		if other != "" and _pending.get("s", "") != s:
			_pending = {"s": s, "other": other}
			var nm := Keybinds.key_name(s) if slot < 2 else Keybinds.pad_name(s)
			_say(tr("« %s » sert déjà à « %s ». Appuie à nouveau pour échanger, Échap pour annuler.") % [nm, tr(Keybinds.label_of(other))], action)
			return
		if other != "":
			var old := ""
			if slot < 2:
				var ks := Keybinds.keys_of(action)
				old = ks[slot] if slot < ks.size() else ""
			else:
				old = Keybinds.pad_of(action)
			Keybinds.strip(other, s)
			_apply(action, slot, s)
			# l'autre action récupère l'ancienne commande de celle-ci (échange)
			if old != "":
				if slot < 2 and Keybinds.keys_of(other).size() < 2:
					Keybinds.set_key(other, Keybinds.keys_of(other).size(), old)
				elif slot == 2 and Keybinds.pad_of(other) == "":
					Keybinds.set_pad(other, old)
			_cap = {}
			_pending = {}
			_refresh()
			_say(tr("Échangé avec « %s ».") % tr(Keybinds.label_of(other)), action)
			return
	_apply(action, slot, s)
	_cap = {}
	_pending = {}
	_refresh()
	_say(tr("« %s » : enregistré.") % tr(Keybinds.label_of(action)) if s != "" else tr("Case effacée."), action)

func _apply(action: String, slot: int, s: String) -> void:
	if slot < 2:
		Keybinds.set_key(action, slot, s)
	else:
		Keybinds.set_pad(action, s)

func _exit_tree() -> void:
	_cap = {}
	PadUi.capture = false
