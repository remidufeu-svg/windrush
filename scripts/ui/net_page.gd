extends Control
## Page MULTIJOUEUR du menu (lot reseau_b) : lobbies comme dans un jeu en ligne.
##  - accueil : pseudo, PARTIE RAPIDE (lobby aléatoire), CRÉER UN LOBBY, liste des lobbies trouvés ;
##  - création : nom, mode, parcours, météo, vent, places, public / privé, ou réglages aléatoires ;
##  - salle d'attente : les planchistes du lobby en 3D (lobby_stage.gd), PRÊT / LANCER, réglages du chef.
## L'adresse IP n'est plus qu'une option avancée (tests, lobby privé). Construite par menu.gd :
## const NetPage = preload(...), NetPage.new(), build(menu, scale).

signal back

const Proto := preload("res://scripts/net/net_proto.gd")
const Custom := preload("res://scripts/core/custom.gd")
const LobbyStage := preload("res://scripts/ui/lobby_stage.gd")
const BackArrow := preload("res://scripts/ui/back_arrow.gd")

## niveaux de Weather.LEVELS jouables à plusieurs : 3 (13 nds) à 6 (30 nds)
const LEVEL_FIRST := 3
const LEVEL_NAMES := ["Temps moyen · 13 nds", "Brise · 18 nds", "Forte brise · 24 nds", "Grand frais · 30 nds"]
const WINDS := [["N", 0.0], ["NE", 45.0], ["E", 90.0], ["SE", 135.0], ["S", 180.0], ["SO", 225.0], ["O", 270.0], ["NO", 315.0]]
const MODE_NAMES := {"free": "FREE", "race": "COURSE"}
const FORMAT_NAMES := {"classic": "Régate classique", "downwind": "Downwind Slalom", "fig8": "Figure 8 Slalom"}
const SEATS := [2, 4, 6, 8]
const QUICK_WAIT_S := 2.2      # durée de recherche de la partie rapide

func _lvl_name(l: int) -> String:
	return LEVEL_NAMES[clampi(l - LEVEL_FIRST, 0, LEVEL_NAMES.size() - 1)]

var menu: Control
var main: Node
var net: Node
var game: Node
var directory: Node
var _s := 1.0
var _box: VBoxContainer
var _scroll: ScrollContainer
var _title: Label
var _stage: Control
var _name_edit: LineEdit
var _ip_edit: LineEdit
var _lobby_edit: LineEdit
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
	# salle d'attente 3D : à droite de la colonne de réglages
	_stage = LobbyStage.new()
	_stage.anchor_left = 0.0
	_stage.anchor_right = 1.0
	_stage.anchor_top = 0.0
	_stage.anchor_bottom = 1.0
	_stage.offset_left = _p(700)
	_stage.offset_right = -_p(40)
	_stage.offset_top = _p(40)
	_stage.offset_bottom = -_p(60)
	_stage.visible = false
	add_child(_stage)
	# colonne à gauche, hauteur = écran moins les marges, défilement si le contenu est plus haut
	_scroll = ScrollContainer.new()
	_scroll.anchor_left = 0.0
	_scroll.anchor_right = 0.0
	_scroll.anchor_top = 0.0
	_scroll.anchor_bottom = 1.0
	_scroll.offset_left = _p(110)
	_scroll.offset_right = _p(110) + _p(560)
	_scroll.offset_top = _p(BackArrow.CONTENT_Y)
	_scroll.offset_bottom = -_p(60)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", roundi(_p(8)))
	_scroll.add_child(_box)
	_title = menu.call("_label", "", "HeaderLabel")
	BackArrow.place_title(_title, _s)
	add_child(_title)
	BackArrow.attach(self, _s, _back_step)
	refresh()

## Appelé à l'ouverture de la page.
func open() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # la page construite après add_child garde sinon une taille nulle
	_resolve()
	if net == null:
		return
	if not net.is_active():
		_view = "home"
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

func _identity() -> void:
	var nm := ""
	if _name_edit != null:
		nm = _name_edit.text.strip_edges()
	if nm == "":
		nm = str(Custom.get_v("net", "name", ""))
	if nm == "":
		nm = OS.get_environment("USERNAME").left(14)
	if nm == "":
		nm = "Rider"
	net.my_name = nm
	Custom.set_v("net", "name", nm)
	game.call("refresh_identity")

# --- construction -------------------------------------------------------------------------------
func refresh() -> void:
	if _box == null:
		return
	if net == null:
		_resolve()
	if net == null:
		return
	# les champs de saisie gardent leur texte d'un affichage à l'autre
	var keep_name := _name_edit.text if _name_edit != null else str(Custom.get_v("net", "name", OS.get_environment("USERNAME").left(14)))
	var keep_ip := _ip_edit.text if _ip_edit != null else "127.0.0.1"
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_name_edit = null
	_ip_edit = null
	_lobby_edit = null
	var in_lobby: bool = net.is_active()
	_stage.visible = in_lobby
	if in_lobby:
		_build_lobby()
	elif _view == "create":
		_build_create(keep_name)
	else:
		_build_home(keep_name, keep_ip)
	if _status != "":
		var st: Label = menu.call("_label", _status)
		st.modulate = Color(1.0, 0.7, 0.5)
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st.custom_minimum_size = Vector2(_p(520), 0)
		_box.add_child(st)
	if is_inside_tree() and get_viewport().gui_get_focus_owner() == null:
		for c in _box.get_children():
			if c is Button and not (c as Button).disabled:
				_focus.call_deferred(c)
				break

func _focus(b: Control) -> void:
	if is_instance_valid(b) and b.is_inside_tree() and not b.is_queued_for_deletion():
		b.grab_focus()

func _line(text: String, dim := false, w := 520.0) -> Label:
	var l: Label = menu.call("_label", text)
	if dim:
		l.modulate = Color(1, 1, 1, 0.7)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(_p(w), 0)
	return l

func _btn(text: String, cb: Callable, variation := "BigButton") -> Button:
	return menu.call("_button", text, cb, variation)

func _name_row(keep_name: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(10)))
	row.add_child(_line("Pseudo", false, 110.0))
	_name_edit = LineEdit.new()
	_name_edit.text = keep_name
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(_p(320), _p(44))
	row.add_child(_name_edit)
	_box.add_child(row)

# --- accueil multijoueur --------------------------------------------------------------------------
func _build_home(keep_name: String, keep_ip: String) -> void:
	_title.text = "MULTIJOUEUR"
	_name_row(keep_name)
	if _quick_t >= 0.0:
		_box.add_child(_line("Recherche d'un lobby...", true))
	else:
		_box.add_child(_btn("Partie rapide", _quick_start, "AccentButton"))
		_box.add_child(_btn("Créer un lobby", _open_create))
	_box.add_child(menu.call("_label", "LOBBIES", "AccentLabel"))
	var list: Array = directory.lobbies if directory != null else []
	if list.is_empty():
		_box.add_child(_line("Aucun lobby trouvé pour le moment. Créez-en un ou lancez une partie rapide.", true))
	var shown := 0
	for h in list:
		if shown >= 8:
			break
		shown += 1
		_box.add_child(_lobby_row(h))
	_box.add_child(_btn("Actualiser", _refresh_list))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", roundi(_p(10)))
	row2.add_child(_line("Adresse (avancé)", false, 140.0))
	_ip_edit = LineEdit.new()
	_ip_edit.text = keep_ip
	_ip_edit.placeholder_text = "192.168.1.20"
	_ip_edit.custom_minimum_size = Vector2(_p(180), _p(44))
	_ip_edit.text_submitted.connect(func(_t: String) -> void: _join_ip())
	row2.add_child(_ip_edit)
	row2.add_child(_btn("Rejoindre", _join_ip))
	_box.add_child(row2)

func _lobby_row(d: Dictionary) -> Control:
	var open: bool = directory.joinable(d)
	var title := str(d.get("name", ""))
	if title == "":
		title = str(d.get("host", "?"))
	var racing := str(d.get("mode", "free")) == "race"
	var info := "%s  ·  %d/%d" % [str(MODE_NAMES.get(str(d.get("mode", "free")), "FREE")), int(d.get("players", 1)), int(d.get("max", 8))]
	if racing:
		info += "  ·  " + str(FORMAT_NAMES.get(str(d.get("format", "downwind")), ""))
	if str(d.get("phase", "lobby")) == "running":
		info += "  ·  " + tr("en jeu")
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", roundi(_p(2)))
	var t: Label = menu.call("_label", title.to_upper(), "AccentLabel")
	t.clip_text = true
	t.custom_minimum_size = Vector2(_p(520), 0)
	col.add_child(t)
	var l := _line(info, true)
	col.add_child(l)
	var b := _btn("Rejoindre", _join.bind(str(d.get("ip", "127.0.0.1")), int(d.get("port", Proto.PORT))))
	b.disabled = not open
	col.add_child(b)
	col.add_child(menu.call("_spacer", 4))
	return col

# --- création d'un lobby --------------------------------------------------------------------------
func _build_create(keep_name: String) -> void:
	_title.text = "CRÉER UN LOBBY"
	_box.add_child(_line("Choisissez les réglages, ou laissez le hasard faire.", true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(10)))
	row.add_child(_line("Nom", false, 110.0))
	_lobby_edit = LineEdit.new()
	_lobby_edit.text = str(_cc.name)
	_lobby_edit.placeholder_text = "Lobby de %s" % keep_name
	_lobby_edit.max_length = 24
	_lobby_edit.custom_minimum_size = Vector2(_p(320), _p(44))
	_lobby_edit.text_changed.connect(func(t: String) -> void: _cc["name"] = t)
	row.add_child(_lobby_edit)
	_box.add_child(row)
	var racing := str(_cc.mode) == "race"
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", roundi(_p(10)))
	grid.add_theme_constant_override("v_separation", roundi(_p(6)))
	grid.add_child(_btn("Mode : " + tr(str(MODE_NAMES.get(str(_cc.mode), "FREE"))), func() -> void:
		_cc["mode"] = "race" if str(_cc.mode) == "free" else "free"
		refresh()))
	if racing:
		grid.add_child(_btn("Parcours : " + tr(str(FORMAT_NAMES.get(str(_cc.format), "?"))), func() -> void:
			_cc["format"] = Proto.FORMATS[(Proto.FORMATS.find(str(_cc.format)) + 1) % Proto.FORMATS.size()]
			refresh()))
	grid.add_child(_btn("Météo : " + tr(_lvl_name(int(_cc.level))), func() -> void:
		_cc["level"] = LEVEL_FIRST + (int(_cc.level) - LEVEL_FIRST + 1) % LEVEL_NAMES.size()
		refresh()))
	grid.add_child(_btn("Vent de : " + tr(_wind_name(float(_cc.from_deg))), func() -> void:
		_cc["from_deg"] = _next_wind(float(_cc.from_deg))
		refresh()))
	grid.add_child(_btn("Places : %d" % int(_cc.max), func() -> void:
		_cc["max"] = SEATS[(SEATS.find(int(_cc.max)) + 1) % SEATS.size()]
		refresh()))
	grid.add_child(_btn("Privé" if bool(_cc.private) else "Public", func() -> void:
		_cc["private"] = not bool(_cc.private)
		refresh()))
	_box.add_child(grid)
	_box.add_child(_btn("Réglages aléatoires", func() -> void:
		var r := Proto.random_cfg()
		for k in ["mode", "format", "level", "from_deg"]:
			_cc[k] = r[k]
		refresh()))
	_box.add_child(_btn("Créer le lobby", _create, "AccentButton"))

# --- salle d'attente ------------------------------------------------------------------------------
func _is_leader() -> bool:
	return int(net.leader_id) == int(net.my_id())

func _wind_name(deg: float) -> String:
	var best := 0
	for i in WINDS.size():
		if absf(wrapf(float(WINDS[i][1]) - deg, -180.0, 180.0)) < absf(wrapf(float(WINDS[best][1]) - deg, -180.0, 180.0)):
			best = i
	return str(WINDS[best][0])

func _next_wind(deg: float) -> float:
	var best := 0
	for i in WINDS.size():
		if absf(wrapf(float(WINDS[i][1]) - deg, -180.0, 180.0)) < absf(wrapf(float(WINDS[best][1]) - deg, -180.0, 180.0)):
			best = i
	return float(WINDS[(best + 1) % WINDS.size()][1])

func _build_lobby() -> void:
	var c: Dictionary = net.cfg
	var title := str(c.get("name", ""))
	_title.text = title.to_upper() if title != "" else tr("LOBBY")
	var vis := tr("Privé") if bool(c.get("private", false)) else tr("Public")
	_box.add_child(_line("%s  ·  %d/%d" % [vis, net.peers.size(), int(c.get("max", 8))], true))
	if int(net.role) == 1:
		var ips: Array = []
		for a in IP.get_local_addresses():
			var sa := str(a)
			if sa.count(".") == 3 and not sa.begins_with("127.") and not sa.begins_with("169.254."):
				ips.append(sa)
		_box.add_child(_line("Adresse du lobby : %s  (port %d)" % [", ".join(ips) if not ips.is_empty() else "127.0.0.1", net.port], true))
		_box.add_child(_btn("Ouvrir une 2e fenêtre (test sur ce PC)", func() -> void: game.call("spawn_test_instance")))
	elif int(net.role) == 3:
		_box.add_child(_line("Serveur dédié", true))
	var racing := str(c.get("mode", "free")) == "race"
	var lobby_phase: bool = str(net.phase) == "lobby"
	_box.add_child(menu.call("_label", "PARTIE", "AccentLabel"))
	if _is_leader() and lobby_phase:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", roundi(_p(10)))
		grid.add_theme_constant_override("v_separation", roundi(_p(6)))
		grid.add_child(_btn("Mode : " + tr(str(MODE_NAMES.get(str(c.mode), "FREE"))), func() -> void:
			_cfg_edit("mode", "race" if str(net.cfg.mode) == "free" else "free")))
		if racing:
			grid.add_child(_btn("Parcours : " + tr(str(FORMAT_NAMES.get(str(c.format), "?"))), func() -> void:
				_cfg_edit("format", Proto.FORMATS[(Proto.FORMATS.find(str(net.cfg.format)) + 1) % Proto.FORMATS.size()])))
		grid.add_child(_btn("Météo : " + tr(_lvl_name(int(c.level))), func() -> void:
			_cfg_edit("level", LEVEL_FIRST + (int(net.cfg.level) - LEVEL_FIRST + 1) % LEVEL_NAMES.size())))
		grid.add_child(_btn("Vent de : " + tr(_wind_name(float(c.from_deg))), func() -> void:
			_cfg_edit("from_deg", _next_wind(float(net.cfg.from_deg)))))
		grid.add_child(_btn("Places : %d" % int(c.get("max", 8)), func() -> void:
			_cfg_edit("max", SEATS[(SEATS.find(int(net.cfg.max)) + 1) % SEATS.size()])))
		grid.add_child(_btn("Privé" if bool(c.get("private", false)) else "Public", func() -> void:
			_cfg_edit("private", not bool(net.cfg.private))))
		_box.add_child(grid)
	else:
		var txt := "%s  ·  %s  ·  %s" % [tr(str(MODE_NAMES.get(str(c.mode), "FREE"))), tr(_lvl_name(int(c.level))), tr("vent de %s") % tr(_wind_name(float(c.from_deg)))]
		if racing:
			txt += "  ·  " + tr(str(FORMAT_NAMES.get(str(c.format), "?")))
		_box.add_child(_line(txt))
	# prêt / lancement
	if lobby_phase:
		var me: Dictionary = net.peers.get(net.my_id(), {})
		if _is_leader():
			var waiting := 0
			for id in net.peers:
				if int(id) != int(net.leader_id) and not bool(net.peers[id].get("ready", false)):
					waiting += 1
			var go := _btn("Lancer la partie", func() -> void:
				_status = ""
				net.req_start(), "AccentButton")
			go.disabled = not net.all_ready()
			_box.add_child(go)
			if waiting > 0:
				_box.add_child(_line(tr("En attente de %d joueur(s) prêt(s)") % waiting, true))
			elif net.peers.size() <= 1:
				_box.add_child(_line("Vous êtes seul : lancez quand vous voulez, ou attendez des joueurs.", true))
		else:
			var rdy := bool(me.get("ready", false))
			_box.add_child(_btn("Pas prêt" if rdy else "Prêt", func() -> void: net.req_ready(not rdy), "AccentButton"))
			_box.add_child(_line("Le chef du lobby lance la partie quand tout le monde est prêt.", true))
	elif not bool(net.in_game):
		if not racing:
			_box.add_child(_btn("Rejoindre la partie", func() -> void:
				_status = ""
				net.req_join_running(), "AccentButton"))
		else:
			_box.add_child(_line("Course en cours : attendez la fin.", true))
	_box.add_child(menu.call("_spacer", 6))
	_box.add_child(_btn("Quitter le lobby", _leave))
	# les planchistes en attente
	var ids: Array = net.peers.keys()
	ids.sort()
	var list: Array = []
	for id in ids:
		var e: Dictionary = net.peers[id]
		list.append({"id": int(id), "name": str(e.get("name", "?")), "look": e.get("look", {}), "leader": int(id) == int(net.leader_id),
			"ready": bool(e.get("ready", false)), "me": int(id) == int(net.my_id())})
	list.sort_custom(func(a, b) -> bool:
		if a.leader != b.leader:
			return a.leader
		return int(a.id) < int(b.id))
	_stage.set_players(list)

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

func _join_ip() -> void:
	var ip := _ip_edit.text.strip_edges() if _ip_edit != null else "127.0.0.1"
	_join(ip if ip != "" else "127.0.0.1", Proto.PORT)

func _leave() -> void:
	_status = ""
	if game != null and game.get("active"):
		game.call("end")
	net.leave()
	_view = "home"
	if directory != null:
		directory.start()
	refresh()

## Flèche retour : la création d'un lobby revient à la liste, le reste à l'accueil.
func _back_step() -> void:
	if _view == "create" and net != null and not net.is_active():
		_view = "home"
		_status = ""
		if directory != null:
			directory.start()
		refresh()
	else:
		_back()

func _back() -> void:
	close()
	_status = ""
	back.emit()
