extends Control
## Page MULTIJOUEUR du menu (refaite le 25 déc.) :
##  - accueil : les maps, PARTIE RAPIDE, CRÉER UN LOBBY, ÉCRAN PARTAGÉ, et la liste des lobbies en deux onglets
##    (réseau local, serveurs en ligne) ;
##  - création : réglages en tuiles (lobby_settings.gd), nom, réglages au hasard ;
##  - salle d'attente : les planchistes du lobby en 3D (lobby_stage.gd), PRÊT / LANCER, réglages du chef.
## Chaque vue est construite une fois puis mise à jour (_sync) : la saisie, le focus et les survols ne sautent pas.
## Construite par menu.gd : const NetPage = preload(...), NetPage.new(), build(menu, scale).

signal back

const Proto := preload("res://scripts/net/net_proto.gd")
const Custom := preload("res://scripts/core/custom.gd")
const LobbyStage := preload("res://scripts/ui/lobby_stage.gd")
const LobbySettings := preload("res://scripts/ui/lobby_settings.gd")
const BackArrow := preload("res://scripts/ui/back_arrow.gd")
const HomeScreen := preload("res://scripts/ui/home_screen.gd")
const Play := preload("res://scripts/ui/play_widgets.gd")
const DarkCard := preload("res://scripts/ui/dark_card.gd")

const QUICK_WAIT_S := 2.2      # durée de recherche de la partie rapide
## Mise en page, en pixels à 1080p.
const SIDE := BackArrow.MARGIN
const TOP := 190.0
const COL_W := 620.0           # colonne de gauche
const RIGHT_X := SIDE + COL_W + 60.0
const ROW_H := 96.0

var menu: Control
var main: Node
var net: Node
var game: Node
var directory: Node
var _s := 1.0
var _box: Control              # contenu de la vue en cours
var _title: Label
var _stage: Control
var _status_lbl: Label
var _ip_edit: LineEdit
var _lobby_edit: LineEdit
var _panel: LobbySettings
var _tabs := {}                # "lan" | "online" -> Play.Tab
var _list: VBoxContainer
var _empty: Play.EmptySea
var _list_key := ""
var _quick: Button
var _go: Button
var _hint: Label
var _sim_btn: Button           # remplit le lobby de joueurs fictifs (hôte seul dans son lobby)
var _info: Label
var _built := ""               # vue construite
var _tab := "lan"
var _name := ""                # pseudo, gardé d'une vue à l'autre
var _status := ""
var _view := "home"            # home | create (la salle d'attente s'affiche dès que la session est active)
var _cc := Proto.default_cfg() # réglages du lobby en cours de création
var _quick_t := -1.0           # >= 0 : partie rapide en cours (secondes)
var _wired := false

func _p(v: float) -> float:
	return v * _s

func _resolve() -> void:
	if net != null:
		return
	main = menu.call("_main")
	game = main.get("netgame") if main != null else null
	net = game.get("net") if game != null else null
	directory = game.get("directory") if game != null else null
	if net != null and not _wired:
		_wired = true
		net.lobby_changed.connect(_on_change)
		net.link_up.connect(_on_change)
		net.link_failed.connect(_on_failed)
		net.link_lost.connect(_on_failed)
		if directory != null:
			directory.changed.connect(_on_hubs)

func build(p_menu: Control, s: float) -> void:
	menu = p_menu
	_s = s
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resolve()
	_stage = LobbyStage.new()
	_stage.visible = false
	add_child(_stage)
	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = menu.call("_label", "", "HeaderLabel")
	BackArrow.place_title(_title, _s)
	add_child(_title)
	_status_lbl = menu.call("_label", "")
	_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.5))
	_status_lbl.add_theme_font_size_override("font_size", UITheme.px(21, _s))
	add_child(_status_lbl)
	BackArrow.attach(self, _s, back_step)
	resized.connect(func() -> void:
		_built = ""
		refresh())
	refresh()

## Appelé à l'ouverture de la page.
func open() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # la page construite après add_child garde sinon une taille nulle
	_resolve()
	if net == null:
		return
	if not net.is_active():
		_view = "home"
		_built = ""
		if directory != null:
			directory.start()
	refresh()

func close() -> void:
	_quick_t = -1.0
	if directory != null:
		directory.stop()

func _on_change() -> void:
	if net != null and net.is_active() and not net.peers.is_empty():
		_status = ""
		_quick_t = -1.0
	if visible:
		refresh()

func _on_failed(reason: String) -> void:
	_quick_t = -1.0
	if _status == "" or _status.begins_with("Connexion"):
		_status = reason
	if visible:
		if net != null and not net.is_active() and directory != null:
			directory.start()
		refresh()

func _on_hubs() -> void:
	if visible and net != null and not net.is_active() and _view == "home" and _quick_t < 0.0:
		refresh()

func _process(dt: float) -> void:
	if _quick_t < 0.0:
		return
	_quick_t += dt
	if _quick_t >= QUICK_WAIT_S:
		_quick_t = -1.0
		_quick_finish()

## Pseudo enregistré, sinon le nom de session de l'ordinateur.
func _saved_name() -> String:
	return str(Custom.get_v("net", "name", OS.get_environment("USERNAME").left(14)))

func _identity() -> void:
	var nm := _name.strip_edges()
	if nm == "":
		nm = _saved_name().strip_edges()
	if nm == "":
		nm = "Rider"
	net.my_name = nm
	Custom.set_v("net", "name", nm)
	game.call("refresh_identity")

# --- construction -------------------------------------------------------------------------------
## Dans un lobby : connecté et accepté (un client qui se connecte encore reste sur la liste).
func _in_lobby() -> bool:
	return net.is_active() and not net.peers.is_empty()

func _is_leader() -> bool:
	return int(net.leader_id) == int(net.my_id())

func refresh() -> void:
	if _box == null or size.x <= 0.0:
		return
	_resolve()
	if net == null:
		return
	var v := _view
	if _in_lobby():
		v = "lobby_chief" if _is_leader() and str(net.phase) == "lobby" else "lobby"
	if v != _built:
		_rebuild(v)
	_sync()

func _rebuild(v: String) -> void:
	# les champs de saisie gardent leur texte d'une vue à l'autre
	if _name == "":
		_name = _saved_name()
	var keep_ip := _ip_edit.text if _ip_edit != null else str(Custom.get_v("net", "last_ip", ""))
	_built = v
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_ip_edit = null
	_lobby_edit = null
	_sim_btn = null
	_list = null
	_panel = null
	_stage.visible = v.begins_with("lobby")
	if v == "home":
		_build_home(keep_ip)
	elif v == "create":
		_build_create()
	else:
		_build_lobby()
	SetupPanel.upper_buttons(_box)
	ScreenTransition.stagger(_box.get_children(), {"step": 0.02})

## Met à jour la vue construite : liste, réglages, bouton principal, message.
func _sync() -> void:
	_status_lbl.text = _status
	_status_lbl.position = Vector2(RIGHT_X if _built == "home" else SIDE, 1020.0) * _s
	if _built == "home":
		_quick.set("label", "Recherche..." if _quick_t >= 0.0 else "Partie rapide")
		_quick.queue_redraw()
		_sync_list()
	elif _built == "create":
		_panel.set_cfg(_cc)
	else:
		_sync_lobby()

## Largeur utile de la page et bord droit, en pixels à 1080p.
func _right() -> float:
	return size.x / _s - SIDE

func _place(c: Control, x: float, y: float, w: float, h: float) -> Control:
	_box.add_child(c)
	c.position = Vector2(x, y) * _s
	c.size = Vector2(w, h) * _s
	return c

func _text(t: String, px: float, x: float, y: float, w: float, dim := true) -> Label:
	var l: Label = menu.call("_label", t)
	l.add_theme_font_size_override("font_size", UITheme.px(px, _s))
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.75 if dim else 1.0))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(l, x, y, w, px * 1.4)
	return l

func _play_button(label: String, cb: Callable, x: float, y: float, w: float, h: float) -> Button:
	var b := HomeScreen._PlayButton.new()
	b.sc = _s
	b.label = label
	b.fs_k = 0.46
	b.pressed.connect(cb)
	_place(b, x, y, w, h)
	return b

func _small_button(label: String, cb: Callable, x: float, y: float, w: float, h := 56.0) -> Button:
	var b: Button = menu.call("_button", label, cb)
	b.custom_minimum_size = Vector2.ZERO
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(b, x, y, w, h)
	return b

func _card(title: String, detail: String, img: String, fs: float, cb: Callable, x: float, y: float, w: float, h: float) -> ModeCard:
	var c := ModeCard.new()
	c.title = title
	c.detail = detail
	c.title_size = fs
	c.preview = load(img)
	c.show_image = true
	c.selected = true          # pleine lumière au repos
	c.flat_select = true
	c.plain = true
	if cb.is_valid():
		c.chosen.connect(cb)
	_place(c, x, y, w, h)
	return c

func _field(text: String, hint: String, max_len: int, x: float, y: float, w: float, h := 56.0) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.max_length = max_len
	e.add_theme_font_override("font", UITheme.font_bold())
	e.add_theme_font_size_override("font_size", UITheme.px(23, _s))
	for st in ["normal", "focus"]:
		var b: StyleBox
		if st == "normal":
			b = DarkCard.new()
			b.slant = UITheme.BUTTON_SKEW
		else:
			var line := StyleBoxFlat.new()
			line.bg_color = Color(0, 0, 0, 0)
			line.skew = Vector2(UITheme.BUTTON_SKEW, 0.0)
			line.border_width_bottom = UITheme.px(3, _s)
			line.border_color = UITheme.TURQ
			b = line
		b.content_margin_left = 24.0 * _s
		b.content_margin_right = 24.0 * _s
		e.add_theme_stylebox_override(st, b)
	_place(e, x, y, w, h)
	return e

func _map() -> Array:
	for m in GameMenu.MAPS:
		if str(m[0]) == Terrain.map_id:
			return m
	return GameMenu.MAPS[0]

# --- accueil multijoueur --------------------------------------------------------------------------
func _build_home(keep_ip: String) -> void:
	_title.text = "MULTIJOUEUR"
	var right := _right()
	var pl := _text("Pseudo", 21, right - 440.0, 94.0, 110.0)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var name_edit := _field(_name, "Rider", 16, right - 310.0, 80.0, 310.0)
	name_edit.text_changed.connect(func(t: String) -> void: _name = t)
	# à gauche : les maps (un clic crée un lobby dessus), puis les trois façons de jouer
	var n := GameMenu.MAPS.size()
	var mw := (COL_W - GameMenu.CARD_GAP * float(n - 1)) / float(n)
	for i in n:
		var m: Array = GameMenu.MAPS[i]
		var c := _card(str(m[1]), str(m[2]), str(m[3]), 66.0, _open_create, SIDE + float(i) * (mw + GameMenu.CARD_GAP), TOP, mw, 418.0)
		c.set_locked(Terrain.is_locked(str(m[0])))
	_quick = _play_button("Partie rapide", _quick_start, SIDE, 632.0, COL_W, 100.0)
	var hw := (COL_W - GameMenu.CARD_GAP) * 0.5
	_card("CRÉER UN LOBBY", "", "res://assets/ui/cards/lobby.jpg", 40.0, _open_create, SIDE, 756.0, hw, 244.0)
	_card("ÉCRAN PARTAGÉ", "", "res://assets/ui/cards/split.jpg", 40.0, func() -> void: menu.call("_open_split"), SIDE + hw + GameMenu.CARD_GAP, 756.0, hw, 244.0)
	# à droite : les lobbies trouvés
	var w := right - RIGHT_X
	_tabs.clear()
	var tw := minf(270.0, (w - 70.0) * 0.5)
	for t in [["lan", "RÉSEAU LOCAL"], ["online", "EN LIGNE"]]:
		var b := Play.Tab.new()
		b.sc = _s
		b.label = t[1]
		b.pressed.connect(_pick_tab.bind(t[0]))
		_place(b, RIGHT_X + float(_tabs.size()) * (tw + 2.0), TOP, tw, 58.0)
		_tabs[t[0]] = b
	var rf := Play.Refresh.new()
	rf.sc = _s
	rf.pressed.connect(_refresh_list)
	_place(rf, right - 58.0, TOP, 58.0, 58.0)
	var sc := ScrollContainer.new()
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(sc, RIGHT_X, TOP + 76.0, w, 656.0)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", roundi(_p(10)))
	sc.add_child(_list)
	_empty = Play.EmptySea.new()
	_empty.sc = _s
	_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_empty, RIGHT_X, TOP + 76.0, w, 656.0)
	_ip_edit = _field(keep_ip, "Adresse d'un serveur", 64, RIGHT_X, 944.0, w - 230.0)
	_ip_edit.text_submitted.connect(func(_t: String) -> void: _join_ip())
	_small_button("Rejoindre", _join_ip, right - 218.0, 944.0, 218.0)
	_list_key = ""

func _pick_tab(t: String) -> void:
	_tab = t
	_sync()

## Refait les lignes seulement si la liste a changé (les lobbies répondent toutes les 1,5 s).
func _sync_list() -> void:
	var all: Array = directory.lobbies if directory != null else []
	var rows: Array = all.filter(func(d: Dictionary) -> bool: return str(d.get("source", "lan")) == _tab)
	for t in _tabs:
		_tabs[t].selected = t == _tab
		_tabs[t].count = all.filter(func(d: Dictionary) -> bool: return str(d.get("source", "lan")) == t).size()
		_tabs[t].queue_redraw()
	_empty.visible = rows.is_empty()
	if _tab == "lan":
		_empty.title = "PERSONNE SUR L'EAU"
		_empty.text = "Crée un lobby : tes potes sur le même réseau le verront ici."
	elif directory == null or directory.master_url == "":
		_empty.title = "PAS ENCORE DE SERVEUR EN LIGNE"
		_empty.text = "Si un pote héberge un serveur, entre son adresse juste en dessous."
	else:
		_empty.title = "AUCUN LOBBY EN LIGNE"
		_empty.text = "Crée le tien, ou reviens un peu plus tard."
	var key := _tab
	for d in rows:
		var e: Dictionary = d.duplicate()
		e.erase("seen")
		key += str(e)
	if key == _list_key:
		return
	_list_key = key
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for d in rows:
		_list.add_child(_lobby_row(d))

func _lobby_row(d: Dictionary) -> Control:
	var r := Play.LobbyRow.new()
	r.sc = _s
	r.title = str(d.get("name", ""))
	if r.title == "":
		r.title = str(d.get("host", "?"))
	r.players = int(d.get("players", 1))
	r.seats = clampi(int(d.get("max", 8)), 1, Proto.MAX_PLAYERS)
	r.info = _cfg_line(d)
	r.thumb = load(str(_map()[3]))
	r.disabled = not directory.joinable(d)
	r.action = "REJOINDRE"
	if r.disabled:
		r.action = "COMPLET" if r.players >= r.seats else "EN COURSE"
	r.custom_minimum_size = Vector2(0, _p(ROW_H))
	r.pressed.connect(_join.bind(str(d.get("ip", "127.0.0.1")), int(d.get("port", Proto.PORT))))
	return r

## « Downwind Slalom · 18 nds », « FREE RIDE · 24 nds » (réglages d'un lobby en une ligne).
func _cfg_line(c: Dictionary) -> String:
	var what := "FREE RIDE"
	if str(c.get("mode", "free")) == "race":
		what = str(LobbySettings.FORMATS.get(str(c.get("format", "")), "RACE"))
	return "%s  ·  %s nds" % [tr(what), LobbySettings.LEVELS[clampi(int(c.get("level", 4)), 3, 6)][0]]

# --- création d'un lobby --------------------------------------------------------------------------
func _build_create() -> void:
	_title.text = "CRÉER UN LOBBY"
	_add_panel(false, func(k: String, v: Variant) -> void:
		_cc[k] = v
		_sync())
	var w := _right() - RIGHT_X
	var m := _map()
	var c := _card(str(m[1]), str(m[2]), str(m[3]), 84.0, Callable(), RIGHT_X, TOP, w, 552.0)
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_edit = _field(str(_cc.name), tr("Lobby de %s") % (_name if _name.strip_edges() != "" else "Rider"), 24, RIGHT_X, 770.0, w, 64.0)
	_lobby_edit.text_changed.connect(func(t: String) -> void: _cc["name"] = t)
	var dice := Play.Dice.new()
	dice.sc = _s
	dice.pressed.connect(_shuffle)
	_place(dice, RIGHT_X, 868.0, 230.0, 100.0)
	_play_button("Créer le lobby", _create, RIGHT_X + 236.0, 868.0, w - 236.0, 100.0)

func _shuffle() -> void:
	var r := Proto.random_cfg()
	for k in ["mode", "format", "level", "from_deg"]:
		_cc[k] = r[k]
	_sync()

func _add_panel(read_only: bool, on_edit: Callable) -> void:
	_panel = LobbySettings.new()
	_panel.build(_s, COL_W, read_only)
	_panel.edited.connect(on_edit)
	_place(_panel, SIDE, TOP - 8.0, COL_W, LobbySettings.HEIGHT)

# --- salle d'attente ------------------------------------------------------------------------------
func _build_lobby() -> void:
	_add_panel(_built != "lobby_chief", _cfg_edit)
	_go = _play_button("", _go_pressed, SIDE, 882.0, COL_W, 92.0)
	_hint = _text("", 20, SIDE, 984.0, COL_W)
	var right := _right()
	_info = _text("", 21, RIGHT_X, 94.0, right - RIGHT_X)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_small_button("Quitter le lobby", _leave, right - 280.0, 944.0, 280.0)
	if int(net.role) == 1:
		_small_button("2e fenêtre (test)", func() -> void: game.call("spawn_test_instance"), right - 566.0, 944.0, 280.0)
		_sim_btn = _small_button("Partie simulée", func() -> void: net.set_simulated(not net.simulated), right - 852.0, 944.0, 280.0)
	_stage.position = Vector2(RIGHT_X, 150.0) * _s
	_stage.size = Vector2(right - RIGHT_X, 770.0) * _s

func _sync_lobby() -> void:
	var c: Dictionary = net.cfg
	_title.text = str(c.get("name", "")).to_upper() if str(c.get("name", "")) != "" else "LOBBY"
	_panel.set_cfg(c)
	var info := "%d / %d" % [net.peers.size(), int(c.get("max", 8))]
	if int(net.role) == 1:
		info = "%s : %s  ·  %s" % [tr("Adresse"), _local_ip(), info]
	_info.text = info
	if _sim_btn != null:
		_sim_btn.visible = str(net.phase) == "lobby" and bool(net.can_simulate())
		_sim_btn.text = ("Retirer les fictifs" if net.simulated else "Partie simulée").to_upper()
	# bouton principal : LANCER (chef), PRÊT, ou REJOINDRE LA PARTIE
	var racing := str(c.get("mode", "free")) == "race"
	var hint := ""
	_go.visible = true
	_go.disabled = false
	if str(net.phase) == "lobby":
		if _is_leader():
			var waiting := 0
			for id in net.peers:
				if int(id) != int(net.leader_id) and not bool(net.peers[id].get("ready", false)):
					waiting += 1
			_go.set("label", "Lancer la partie")
			_go.disabled = not net.all_ready()
			if waiting > 0:
				hint = tr("En attente de %d joueur(s) prêt(s)") % waiting
			elif net.peers.size() <= 1:
				hint = "Tu es seul : lance quand tu veux, ou attends du monde."
		else:
			_go.set("label", "Pas prêt" if _am_ready() else "Prêt")
			hint = "Le chef du lobby lance la partie quand tout le monde est prêt."
	elif not bool(net.in_game) and not racing:
		_go.set("label", "Rejoindre la partie")
	else:
		_go.visible = false
		if not bool(net.in_game):
			hint = "Course en cours : attendez la fin."
	_go.self_modulate.a = 0.45 if _go.disabled else 1.0
	_go.queue_redraw()
	_hint.text = hint if _status == "" else ""
	# les planchistes en attente
	var list: Array = []
	for id in net.peers:
		var e: Dictionary = net.peers[id]
		list.append({"id": int(id), "name": str(e.get("name", "?")), "look": e.get("look", {}), "leader": int(id) == int(net.leader_id),
			"ready": bool(e.get("ready", false)), "me": int(id) == int(net.my_id())})
	list.sort_custom(func(a, b) -> bool:
		if a.leader != b.leader:
			return a.leader
		return int(a.id) < int(b.id))
	_stage.set_players(list)

func _am_ready() -> bool:
	return bool(net.peers.get(net.my_id(), {}).get("ready", false))

func _go_pressed() -> void:
	_status = ""
	if str(net.phase) != "lobby":
		net.req_join_running()
	elif _is_leader():
		net.req_start()
	else:
		net.req_ready(not _am_ready())

## Adresse à donner aux autres : celle du réseau privé d'abord.
func _local_ip() -> String:
	var first := ""
	for a in IP.get_local_addresses():
		var sa := str(a)
		if sa.count(".") != 3 or sa.begins_with("127.") or sa.begins_with("169.254."):
			continue
		if sa.begins_with("192.168.") or sa.begins_with("10."):
			return sa
		if first == "":
			first = sa
	return first if first != "" else "127.0.0.1"

# --- actions ------------------------------------------------------------------------------------
func _cfg_edit(key: String, v) -> void:
	var c: Dictionary = net.cfg.duplicate()
	c[key] = v
	net.req_set_cfg(c)

func _open_create() -> void:
	_status = ""
	_cc = Proto.default_cfg()
	_view = "create"
	refresh()

func _create() -> void:
	_status = ""
	_identity()
	if directory != null:
		directory.stop()
	var c := Proto.sanitize_cfg(_cc)
	if str(c.name) == "":
		c["name"] = "Lobby de %s" % net.my_name
	if net.host(Proto.PORT, false, c) != OK:
		return
	refresh()

func _refresh_list() -> void:
	if directory != null:
		directory.refresh()
	refresh()

## Partie rapide : on cherche un lobby ouvert pendant un instant, sinon on en crée un aux réglages aléatoires.
func _quick_start() -> void:
	if _quick_t >= 0.0:
		return
	_status = ""
	_identity()
	if directory != null:
		directory.refresh()
	_quick_t = 0.0
	refresh()

func _quick_finish() -> void:
	var d: Dictionary = directory.random_open() if directory != null else {}
	if not d.is_empty():
		_join(str(d.get("ip", "127.0.0.1")), int(d.get("port", Proto.PORT)))
		return
	if directory != null:
		directory.stop()
	var c := Proto.random_cfg()
	c["name"] = "Lobby de %s" % net.my_name
	if net.host(Proto.PORT, false, c) != OK:
		_status = "Impossible de créer un lobby (port occupé)."
	refresh()

func _join(ip: String, port: int) -> void:
	_status = "Connexion à %s..." % ip
	_identity()
	if directory != null:
		directory.stop()
	net.join(ip, port)
	refresh()

## « adresse » ou « adresse:port » ; la dernière adresse est gardée.
func _join_ip() -> void:
	var ip := _ip_edit.text.strip_edges()
	if ip == "":
		_ip_edit.grab_focus()
		return
	Custom.set_v("net", "last_ip", ip)
	var port := Proto.PORT
	if ip.count(":") == 1:
		port = int(ip.get_slice(":", 1))
		ip = ip.get_slice(":", 0)
	_join(ip, port)

func _leave() -> void:
	_status = ""
	if game != null and game.get("active"):
		game.call("end")
	net.leave()
	_view = "home"
	if directory != null:
		directory.start()
	refresh()

## Flèche retour : la création d'un lobby et une connexion en cours reviennent à la liste, le reste à l'accueil.
func back_step() -> void:
	var connecting: bool = net != null and net.is_active() and not _in_lobby()
	if connecting:
		net.leave()
	if connecting or (_view == "create" and net != null and not net.is_active()):
		_view = "home"
		_status = ""
		if directory != null:
			directory.start()
		refresh()
	else:
		close()
		_status = ""
		back.emit()
