extends Node3D
## Pont entre la session réseau (net_session.gd) et le jeu : lance FREE / RACE synchronisés, envoie
## l'état du joueur local, affiche les planchistes distants (vrais Windsurfer en visuel seul) et le
## classement. Créé par main.gd (var netgame). Pas de class_name : preload.
##
## Chaque poste simule SON planchiste ; les autres sont des copies visuelles pilotées par les états
## interpolés (aucune physique, aucune entrée). Leurs traînées passent par rider_trails.gd, comme
## celles des IA (absentes en ligne). Pas de collisions entre joueurs dans cette première version.

const NetSession := preload("res://scripts/net/net_session.gd")
const NetDirectory := preload("res://scripts/net/net_directory.gd")
const Proto := preload("res://scripts/net/net_proto.gd")
const SailDesign := preload("res://scripts/player/sail_design.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")
const Custom := preload("res://scripts/core/custom.gd")

const Sim := preload("res://scripts/net/net_sim.gd")
const NameTags := preload("res://scripts/ui/name_tags.gd")

const Trails := preload("res://scripts/world/rider_trails.gd")

const SPACING := 14.0         # m entre deux planchistes au départ

var main: Node
var net: Node
var directory: Node             # liste des lobbies (LAN aujourd'hui, serveur maître plus tard)
var active := false            # une partie réseau tourne sur ce poste
var cfg := {}
var _avatars := {}             # id -> Windsurfer
var _trails := Trails.new()
var _trail_ids: Array = []     # id du joueur suivi par chaque traînée
var _acc := 0.0
var _hud: Control
var _fin_sent := -1.0
var _name_arg := false

func setup(p_main: Node) -> void:
	main = p_main
	name = "NetGame"
	net = NetSession.new()
	# les RPC exigent le même chemin chez tous : /root/Net (comme le serveur dédié)
	main.get_tree().root.add_child.call_deferred(net)
	directory = NetDirectory.new()
	directory.setup(net)
	directory.master_url = str(Custom.get_v("net", "master", ""))
	add_child(directory)
	net.session_start.connect(_on_start)
	net.session_stop.connect(_on_stop)
	net.link_lost.connect(_on_lost)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_hud = _NetHud.new()
	_hud.game = self
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.visible = false
	layer.add_child(_hud)
	var tag_layer := CanvasLayer.new()
	tag_layer.layer = 1            # au-dessus du post-traitement, sous les menus
	add_child(tag_layer)
	var tags := NameTags.new()
	tags.terrain = main.terrain
	tags.riders = named_riders
	tag_layer.add_child(tags)
	tags.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_args()

## Joueurs à nommer à l'écran : [[Windsurfer, pseudo], ...] (vide hors d'une partie réseau).
func named_riders() -> Array:
	var out: Array = []
	if not active:
		return out
	for id in _avatars:
		if is_instance_valid(_avatars[id]):
			out.append([_avatars[id], str(net.peers.get(id, {}).get("name", "?"))])
	for i in mini(main.crowd.cast.size(), main.crowd._active):
		out.append([main.crowd.riders[i], main.crowd.pilots[i].nick])
	return out

## Raccourcis pour tester à deux instances : godot ... -- net-host   /   -- net-join=127.0.0.1
## (+ net-name=Remi). Le salon s'ouvre tout seul sur l'accueil.
## Partie simulée, lancée directement : godot ... -- net-sim   /   -- net-sim=race
func _args() -> void:
	var host := false
	var ip := ""
	var sim := ""
	for a in OS.get_cmdline_user_args():
		if a == "net-host":
			host = true
		elif a == "net-sim" or a.begins_with("net-sim="):
			host = true
			sim = "race" if a.ends_with("=race") else "free"
		elif a.begins_with("net-join="):
			ip = a.substr(9)
		elif a.begins_with("net-name="):
			net.my_name = a.substr(9)
			_name_arg = true
	if host or ip != "":
		_auto.call_deferred(host, ip, sim)

func _auto(host: bool, ip: String, sim: String) -> void:
	while not main.built:
		await main.get_tree().process_frame
	await main.get_tree().create_timer(1.5).timeout
	refresh_identity()
	main.menu._show_now(GameMenu.Page.NET)
	if host:
		net.host(Proto.PORT, false, {"mode": sim} if sim != "" else {})
		if sim != "":
			net.set_simulated(true)
			net.req_start()
		return
	# le client peut démarrer avant l'hôte : on réessaie pendant ~40 s
	for i in 14:
		net.join(ip)
		var t := 0.0
		while t < 7.0 and net.is_active() and net.peers.is_empty():
			await main.get_tree().create_timer(0.25).timeout
			t += 0.25
		if not net.is_active():
			continue
		if not net.peers.is_empty():
			return

# --- identité envoyée aux autres ---------------------------------------------------------------
func gear_dict() -> Dictionary:
	var g := {}
	for k in ["sail_m2", "outhaul", "fin_cm", "mast_foot", "board_model", "board_l", "sail_model", "rider_kg", "boom_h"] + Windsurfer.JibeTune.KEYS:
		g[k] = Settings.get(k)
	var fc = Settings.get("foil_cm2")
	g["foil_cm2"] = fc if fc != null else 1750.0
	g["sail_design"] = SailDesign.player()
	return g

func refresh_identity() -> void:
	if not _name_arg:
		var saved := str(Custom.get_v("net", "name", "")).strip_edges()
		if saved != "":
			net.my_name = saved
	net.gear = gear_dict()
	net.look = RiderLook.player_look()

## Planchistes distants pour la carte en jeu (forecast.gd) : pseudo, position, cap, place.
func map_marks() -> Array:
	var out: Array = []
	if not active:
		return out
	for id in _avatars:
		var w = _avatars[id]
		if is_instance_valid(w) and w.visible:
			var inf: Dictionary = net.peers.get(id, {})
			out.append({"name": str(inf.get("name", "?")), "x": w.pos.x, "z": w.pos.z, "yaw": w.yaw, "slot": int(inf.get("slot", 0))})
	# joueurs fictifs présents sur l'eau (une IA hors écran est cachée mais navigue toujours)
	for i in mini(_bots().size(), main.crowd._active):
		var b: Windsurfer = main.crowd.riders[i]
		out.append({"name": main.crowd.pilots[i].nick, "x": b.pos.x, "z": b.pos.z, "yaw": b.yaw, "slot": i + 1})
	return out

## Test sur un seul PC : ouvre une 2e fenêtre du jeu qui rejoint ce salon (127.0.0.1).
func spawn_test_instance() -> void:
	var args := PackedStringArray()
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--windowed", "--resolution", "1280x720", "--", "net-join=127.0.0.1", "net-name=Joueur2"])
	OS.create_process(OS.get_executable_path(), args)

## Fiches des joueurs fictifs, dans l'ordre des IA qui les jouent ; vide dans une vraie partie.
func _bots() -> Array:
	var out: Array = []
	if net != null and net.simulated:
		while net.peers.has(Sim.id_of(out.size())):
			out.append(net.peers[Sim.id_of(out.size())])
	return out

func in_session() -> bool:
	return net != null and net.is_active() and net.in_game

# --- départ de partie ---------------------------------------------------------------------------
func _on_start(c: Dictionary, slot: int, count: int) -> void:
	cfg = c
	ScreenTransition.run(_begin.bind(c, slot, count))

func _begin(c: Dictionary, slot: int, count: int) -> void:
	_clear_avatars()
	main.split.stop()
	GameMenu.sport = "windsurf"
	Settings.set_value("meteo_custom", false)
	Settings.set_value("meteo", int(c.level))
	Settings.set_value("wind_from_deg", float(c.from_deg))
	var racing := str(c.mode) == "race"
	var bots := _bots()
	main.crowd.set_cast(bots)
	if racing:
		main.menu.race_format = str(c.format)
		# lieu de course au hasard, mais le même pour tous : l'heure de départ donnée par le serveur
		main.race.spot_seed = int(net.t_game * 1000.0)
		# vent du lobby ; ciel et heure tirés, les mêmes pour tous
		main.race_sky = main.RaceSky.draw(int(c.level), -1, main.race.spot_seed)
		main.start_race()
	else:
		main.start_free(int(c.level))
	if bots.is_empty():
		main.crowd.stop()          # pas d'IA : chaque poste aurait les siennes (non synchronisées)
	main.weather._next_drift = 1e9   # même météo partout : pas de dérive aléatoire
	main.weather.min_level = 0
	main.time_s = net.server_time()  # mêmes vagues et rafales sur tous les postes
	main.wind.t = main.time_s
	# départ côte à côte, dans l'ordre des places du salon
	var sp: Dictionary = main.race.get_spawn() if racing else main.free_spawn()
	var yaw := float(sp.get("yaw", 0.0))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	# (partie simulée : les IA se placent elles-mêmes autour du joueur)
	var off := (float(slot) - float(count - 1) * 0.5) * SPACING if bots.is_empty() else 0.0
	sp["pos"] = Vector3(sp["pos"]) + right * off
	main.player.respawn(sp)
	main._beach_walk = false
	main.camera.reset()
	active = true
	_fin_sent = -1.0
	_acc = 0.0
	_hud.visible = true
	_hud.queue_redraw()

func end() -> void:
	## Ce poste quitte la partie (menu) : on reste connecté au salon.
	if not active:
		return
	active = false
	_clear_avatars()
	_hud.visible = false
	main.crowd.stop()
	main.crowd.set_cast([])
	net.req_leave_game()

func _on_stop() -> void:
	active = false
	_clear_avatars()
	_hud.visible = false

func _on_lost(reason: String) -> void:
	var was := active
	active = false
	_clear_avatars()
	_hud.visible = false
	if was:
		main.hud.notify("Réseau : " + reason, "bad")
		main.to_menu()

func _clear_avatars() -> void:
	for id in _avatars:
		if is_instance_valid(_avatars[id]):
			_avatars[id].queue_free()
	_avatars.clear()
	_trail_ids.clear()
	_trails.clear(main.ocean)

## Traînées des joueurs distants : même dessin et même cadence (chaque image) que celles des IA.
func _send_trails() -> void:
	var ids: Array = _avatars.keys()
	var list: Array = []
	for i in ids.size():
		if i >= _trail_ids.size() or _trail_ids[i] != ids[i]:
			_trails.reset(i)      # un joueur est arrivé ou parti : la trace n'est pas reprise par un autre
		var w: Windsurfer = _avatars[ids[i]]
		if w.visible:
			_trails.track(i, w, main.time_s)
		list.append(w)
	_trail_ids = ids
	_trails.send(list, list.size(), main.camera.global_position, main.time_s, main.ocean)

# --- boucle (appelée par main._process après la physique du joueur) ------------------------------
func frame(dt: float) -> void:
	if not active or not net.in_game:
		return
	_acc += dt
	if _acc >= 1.0 / Proto.SEND_HZ:
		_acc = 0.0
		var prog := _progress()
		var fin := -1.0
		if main.mode == "race" and main.race.phase == "finished":
			fin = float(main.race.elapsed)
		net.send_state(Proto.capture(main.player, net.server_time(), prog, fin))
		for i in _bots().size():
			net.bot_prog[Sim.id_of(i)] = main.crowd.net_progress(i)
	_sync_avatars()
	for id in _avatars:
		_pose(id, _avatars[id], dt)
	_send_trails()
	_hud.queue_redraw()

## Progression de course : bord en cours + part parcourue, pour classer ceux qui ne sont pas arrivés.
func _progress() -> float:
	if main.mode != "race" or not main.race.active:
		return 0.0
	var r = main.race
	var n: int = r.headings.size()
	if r.phase == "finished":
		return float(n + 1)
	var leg: int = r.leg
	if leg <= 0:
		return 0.0
	var tgt: Vector2 = r._target_point()
	var pp := Vector2(main.player.pos.x, main.player.pos.z)
	var ln := 250.0
	if leg - 1 < r.leg_lens.size():
		ln = maxf(float(r.leg_lens[leg - 1]), 50.0)
	return float(leg) + clampf(1.0 - pp.distance_to(tgt) / ln, 0.0, 0.99)

func _sync_avatars() -> void:
	var ids: Array = net.active_remote_ids()
	for id in ids:
		if not _avatars.has(id):
			_avatars[id] = _make_avatar(int(id))
	for id in _avatars.keys():
		if not ids.has(id) and not net.remote.has(id):
			if is_instance_valid(_avatars[id]):
				_avatars[id].queue_free()
			_avatars.erase(id)

func _make_avatar(id: int) -> Windsurfer:
	var info: Dictionary = net.peers.get(id, {})
	var w := Windsurfer.new()
	w.ai = preload("res://scripts/ai/ai_pilot.gd").new()
	w.name = "Net_%d" % id
	w.gear_over = _gear_for(info.get("gear", {}))
	add_child(w)
	w.setup(main)
	(w.ai as Object).call("setup", w, main, id)
	var lk: Dictionary = info.get("look", {})
	if not lk.is_empty() and w.rider.has_method("set_look"):
		w.rider.set_look(lk)
	if w.rider.has_method("set_race_helmet"):
		w.rider.set_race_helmet(main.mode == "race" and main.race.format == "foil")
	var d = info.get("gear", {}).get("sail_design")
	if w.rig != null and w.rig._mat_sail != null:
		w.rig.use_lite_shader()
		if d is Dictionary:
			w.rig.set_design(d, false)
		else:
			w.rig.follow_player = false
	return w

func _gear_for(g: Dictionary) -> Dictionary:
	var o := g.duplicate()
	o.erase("sail_design")
	for k in ["sail_m2", "outhaul", "fin_cm", "mast_foot", "board_l", "rider_kg", "boom_h", "foil_cm2"] + Windsurfer.JibeTune.KEYS:
		if o.has(k):
			o[k] = float(o[k])
	return o

## Pose d'un planchiste distant : état interpolé -> champs du Windsurfer -> rendu seul.
func _pose(id: int, w: Windsurfer, dt: float) -> void:
	var s: PackedFloat32Array = net.sample(id)
	if s.is_empty():
		w.visible = false
		return
	w.visible = true
	Proto.apply(w, s)
	var above: float = w.pos.y - w.water_h
	var ws: Vector4 = main.waves.sample(w.pos.x, w.pos.z, main.time_s)
	w.water_h = ws.x
	w._last_ws = ws
	w.pos.y = ws.x + above
	var wv: Vector2 = main.wind.at(w.pos.x, w.pos.z)
	w.true_wind = Vector3(wv.x, 0.0, wv.y)
	w.app_wind = w.true_wind - w.vh
	var fwd := Vector3(-sin(w.yaw), 0, -cos(w.yaw))
	var right := Vector3(cos(w.yaw), 0, -sin(w.yaw))
	var from_t := -w.true_wind.normalized() if w.true_wind.length() > 0.01 else -fwd
	w.twa = atan2(from_t.dot(right), from_t.dot(fwd))
	var va := w.app_wind.length()
	var from_a := -w.app_wind / va if va > 0.01 else from_t
	w.awa = atan2(from_a.dot(right), from_a.dot(fwd))
	w.vf = w.vh.dot(fwd)
	w.on_water = w.state != Windsurfer.S.AIR
	var d: float = (w.pos - main.camera.global_position).length()
	w.lod = 0 if d < 70.0 else 1
	w.vis_every = 1 if d < 25.0 else (2 if d < 70.0 else 3)
	w._update_visuals(dt)

# --- affichage : classement et liste -------------------------------------------------------------
class _NetHud:
	extends Control
	var game: Node

	func _draw() -> void:
		var net: Node = game.net
		if net == null or not game.active:
			return
		var f: Font = UITheme.font_game()
		var sc := clampf(size.y / 1080.0, 0.6, 1.6)
		var x := 28.0 * sc
		var y := 330.0 * sc
		var fs := int(22.0 * sc)
		var racing: bool = str(game.cfg.get("mode", "free")) == "race"
		if not racing:       # balade libre : les pseudos sont sur l'eau, pas de liste en double
			_ping(f, Vector2(x, y), sc)
			return
		draw_string(f, Vector2(x, y), tr("COURSE") + "  ·  " + tr("%d joueur(s)") % net.peers.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.65))
		y += 30.0 * sc
		var list: Array = net.standings.duplicate()
		if list.is_empty():
			for id in net.peers:
				if net.peers[id].in_game:
					list.append({"id": id, "name": net.peers[id].name, "prog": 0.0, "fin": -1.0})
		var n_legs := 0
		if game.main.race != null:
			n_legs = game.main.race.headings.size()
		var rank := 1
		for e in list:
			var me: bool = int(e.id) == net.my_id()
			var txt := "%d  %s" % [rank, str(e.name).to_upper()]
			var right := ""
			if racing:
				if float(e.fin) >= 0.0:
					right = _fmt(float(e.fin))
				elif n_legs > 0 and float(e.prog) >= 1.0:
					right = tr("bord %d/%d") % [mini(int(float(e.prog)), n_legs), n_legs]
			draw_string(f, Vector2(x + 2, y + 2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6))
			draw_string(f, Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.35, 0.65, 1.0) if me else Color.WHITE)
			if right != "":
				draw_string(f, Vector2(x + 190.0 * sc, y), right, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.75))
			y += 26.0 * sc
			rank += 1
		_ping(f, Vector2(x, y + 10.0 * sc), sc)

	func _ping(f: Font, at: Vector2, sc: float) -> void:
		if int(game.net.role) == 2:
			draw_string(f, at, "%d ms" % int(game.net.ping_ms), HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * sc), Color(1, 1, 1, 0.45))

	static func _fmt(t: float) -> String:
		var m := int(t / 60.0)
		return ("%d:%04.1f" % [m, t - m * 60.0]).replace(".", ",")
