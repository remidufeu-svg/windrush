extends Node
## Session réseau (lot reseau_a). Même code pour l'hôte (serveur qui joue), le client et le serveur
## dédié (aucun jeu chargé : voir dedicated_server.gd). Nœud nommé "Net" sous la racine : les RPC
## exigent le même chemin chez tous.
## Pas de class_name : const NetSession = preload("res://scripts/net/net_session.gd").

const Proto := preload("res://scripts/net/net_proto.gd")
const Sim := preload("res://scripts/net/net_sim.gd")

signal lobby_changed
signal link_up                          # client : connecté et accepté ; hôte : serveur démarré
signal link_failed(reason: String)
signal link_lost(reason: String)
signal session_start(cfg: Dictionary, slot: int, count: int)   # il faut lancer la partie
signal session_stop                      # la partie est finie pour tout le monde
signal standings_changed
signal hubs_found(list: Array)

enum Role { NONE, HOST, CLIENT, DEDICATED }
var role := Role.NONE
var my_name := "Rider"
var gear := {}            # matériel envoyé aux autres (voir main.net_gear)
var look := {}            # tête et couleurs du rider
var peers := {}           # id -> {name, gear, look, in_game, slot}
var cfg := Proto.default_cfg()
var phase := "lobby"      # lobby | running
var leader_id := 1
var standings: Array = []  # [{id, name, prog, fin}] trié
var in_game := false       # ce poste joue
var my_slot := 0
var ping_ms := 0.0
var port := Proto.PORT
var t_game := 0.0          # temps serveur du début de la partie
var simulated := false     # partie simulée : lobby rempli de joueurs fictifs (net_sim.gd)
var bot_prog := {}         # joueur fictif -> Vector2(progression, temps d'arrivée ou -1), écrit par net_game

# --- horloge --------------------------------------------------------------------------------
var _t0 := 0
var _offset := 0.0         # client : temps serveur = temps local + _offset
var _best_rtt := 1e9
var _ping_acc := 0.0

# --- états des joueurs ----------------------------------------------------------------------
var latest := {}           # serveur : id -> dernier état reçu
var remote := {}           # id -> Array de [t, PackedFloat32Array] (tampon d'interpolation)
var _send_acc := 0.0
var _stand_acc := 0.0
var _slots_n := 0
var _conn_t := 0.0

# --- découverte LAN -------------------------------------------------------------------------
var _disc_srv: PacketPeerUDP = null
var _disc_cli: PacketPeerUDP = null
var _hubs := {}
var _disc_scan := 0.0

func _init() -> void:
	name = "Net"
	_t0 = Time.get_ticks_msec()

# --- horloge --------------------------------------------------------------------------------
func local_time() -> float:
	return float(Time.get_ticks_msec() - _t0) / 1000.0

## Temps serveur (le serveur est sa propre référence).
func server_time() -> float:
	return local_time() + (0.0 if is_server() else _offset)

func is_server() -> bool:
	return role == Role.HOST or role == Role.DEDICATED

func is_active() -> bool:
	return role != Role.NONE

func my_id() -> int:
	return multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null and role != Role.NONE else 0

# --- démarrage ------------------------------------------------------------------------------
func host(p_port: int = Proto.PORT, dedicated := false, p_cfg: Dictionary = {}) -> int:
	leave()
	port = p_port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, Proto.MAX_PLAYERS)
	if err != OK:
		link_failed.emit("port %d occupé ou refusé (%d)" % [port, err])
		return err
	multiplayer.multiplayer_peer = peer
	_bind_signals()
	role = Role.DEDICATED if dedicated else Role.HOST
	peers.clear()
	cfg = Proto.sanitize_cfg(p_cfg)
	if str(cfg.name) == "":
		cfg["name"] = ("Lobby de " + my_name) if not dedicated else "Serveur WINDCHASERS"
	phase = "lobby"
	standings = []
	if not dedicated:
		peers[1] = _entry(my_name, gear, look)
		leader_id = 1
	else:
		leader_id = 0
	_open_discovery_server()
	link_up.emit()
	lobby_changed.emit()
	return OK

func join(ip: String, p_port: int = Proto.PORT) -> int:
	leave()
	port = p_port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		link_failed.emit("adresse refusée (%d)" % err)
		return err
	multiplayer.multiplayer_peer = peer
	_bind_signals()
	role = Role.CLIENT
	_conn_t = 0.0
	peers.clear()
	_best_rtt = 1e9
	return OK

func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_unbind_signals()
	role = Role.NONE
	simulated = false
	bot_prog.clear()
	peers.clear()
	latest.clear()
	remote.clear()
	standings = []
	phase = "lobby"
	in_game = false
	if _disc_srv != null:
		_disc_srv.close()
		_disc_srv = null

var _bound := false
func _bind_signals() -> void:
	if _bound:
		return
	_bound = true
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_conn_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)

func _unbind_signals() -> void:
	if not _bound:
		return
	_bound = false
	multiplayer.peer_connected.disconnect(_on_peer_connected)
	multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	multiplayer.connected_to_server.disconnect(_on_connected)
	multiplayer.connection_failed.disconnect(_on_conn_failed)
	multiplayer.server_disconnected.disconnect(_on_server_gone)

func _entry(n: String, g: Dictionary, l: Dictionary) -> Dictionary:
	return {"name": n, "gear": g, "look": l, "in_game": false, "slot": 0, "ready": false}

# --- partie simulée -------------------------------------------------------------------------
## Remplit le lobby de joueurs fictifs jusqu'au nombre de places, ou les retire. Hôte seul dans son lobby.
func set_simulated(on: bool) -> void:
	if role != Role.HOST or phase != "lobby" or (on and not can_simulate()):
		return
	simulated = on
	_fill_bots()
	_after_change()

## Aucun vrai joueur n'est là à part l'hôte.
func can_simulate() -> bool:
	return role == Role.HOST and _real_count() == 1

func _real_count() -> int:
	return peers.keys().filter(func(id: int) -> bool: return not Sim.is_bot(id)).size()

## Ajoute ou retire juste ce qu'il faut : les joueurs déjà là gardent leur pseudo.
func _fill_bots() -> void:
	var want := int(cfg.get("max", Proto.MAX_PLAYERS)) - _real_count() if simulated else 0
	for id in peers.keys():
		if Sim.is_bot(id) and -int(id) > want:
			peers.erase(id)
	var fresh: Dictionary = Sim.make(want, peers.values().map(func(p: Dictionary) -> String: return str(p.name)))
	for id in fresh:
		if not peers.has(id):
			peers[id] = fresh[id]

## Postes à prévenir : ni l'hôte lui-même, ni les joueurs fictifs.
func _far_ids() -> Array:
	return peers.keys().filter(func(id: int) -> bool: return not Sim.is_bot(id) and (id != 1 or role != Role.HOST))

# --- événements de connexion ----------------------------------------------------------------
func _on_connected() -> void:
	_best_rtt = 1e9
	_send_ping()
	rpc_id(1, "_c_hello", my_name, gear, look, Proto.VERSION)

func _on_conn_failed() -> void:
	leave()
	link_failed.emit("serveur introuvable")

func _on_server_gone() -> void:
	var was := in_game
	leave()
	link_lost.emit("le serveur s'est arrêté" + (" en pleine partie" if was else ""))

func _on_peer_connected(_id: int) -> void:
	pass   # le client se présente lui-même (_c_hello)

func _on_peer_disconnected(id: int) -> void:
	if not is_server():
		return
	peers.erase(id)
	latest.erase(id)
	if role == Role.DEDICATED and id == leader_id:
		leader_id = _first_peer()
	_check_all_out()
	_after_change()

func _first_peer() -> int:
	var ids := peers.keys()
	ids.sort()
	return int(ids[0]) if not ids.is_empty() else 0

# --- côté serveur : salon -------------------------------------------------------------------
@rpc("any_peer", "call_remote", "reliable")
func _c_hello(pname: String, g: Dictionary, l: Dictionary, ver: int) -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if ver != Proto.VERSION:
		rpc_id(id, "_s_reject", "version du jeu différente (%d / %d)" % [ver, Proto.VERSION])
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	if simulated and phase == "lobby":
		simulated = false      # un vrai joueur arrive : les fictifs lui laissent la place
		_fill_bots()
	elif simulated:
		rpc_id(id, "_s_reject", "partie simulée en cours")
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	if peers.size() >= int(cfg.get("max", Proto.MAX_PLAYERS)):
		rpc_id(id, "_s_reject", "lobby plein")
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	peers[id] = _entry(_unique_name(pname.left(16), id), g, l)
	if role == Role.DEDICATED and leader_id == 0:
		leader_id = id
	_after_change()

func _unique_name(n: String, id: int) -> String:
	var base := n.strip_edges() if n.strip_edges() != "" else "Rider"
	var out := base
	var k := 2
	while true:
		var clash := false
		for pid in peers:
			if pid != id and str(peers[pid].name) == out:
				clash = true
		if not clash:
			break
		out = "%s %d" % [base, k]
		k += 1
	return out

func req_set_cfg(c: Dictionary) -> void:
	if is_server():
		_srv_set_cfg(my_id() if role == Role.HOST else 0, c)
	else:
		rpc_id(1, "_c_set_cfg", c)

@rpc("any_peer", "call_remote", "reliable")
func _c_set_cfg(c: Dictionary) -> void:
	if is_server():
		_srv_set_cfg(multiplayer.get_remote_sender_id(), c)

func _srv_set_cfg(sender: int, c: Dictionary) -> void:
	if sender != leader_id or phase != "lobby":
		return
	var n := Proto.sanitize_cfg(c)
	if str(n.name) == "":
		n["name"] = str(cfg.get("name", ""))
	n["max"] = maxi(int(n.max), _real_count())      # on ne met personne dehors en réduisant les places
	cfg = n
	_fill_bots()
	_after_change()

## « Prêt » : le chef lance quand tous les autres le sont.
func req_ready(v: bool) -> void:
	if is_server():
		_srv_ready(my_id() if role == Role.HOST else 0, v)
	else:
		rpc_id(1, "_c_ready", v)

@rpc("any_peer", "call_remote", "reliable")
func _c_ready(v: bool) -> void:
	if is_server():
		_srv_ready(multiplayer.get_remote_sender_id(), v)

func _srv_ready(sender: int, v: bool) -> void:
	if not peers.has(sender) or phase != "lobby":
		return
	peers[sender].ready = v
	_after_change()

## Tous les joueurs (sauf le chef) sont prêts : la partie peut être lancée.
func all_ready() -> bool:
	for id in peers:
		if int(id) != leader_id and not bool(peers[id].get("ready", false)):
			return false
	return not peers.is_empty()

func req_start() -> void:
	if is_server():
		_srv_start(my_id() if role == Role.HOST else 0)
	else:
		rpc_id(1, "_c_start")

@rpc("any_peer", "call_remote", "reliable")
func _c_start() -> void:
	if is_server():
		_srv_start(multiplayer.get_remote_sender_id())

func _srv_start(sender: int) -> void:
	if sender != leader_id or phase != "lobby" or peers.is_empty() or not all_ready():
		return
	phase = "running"
	t_game = server_time()
	standings = []
	latest.clear()
	bot_prog.clear()
	var ids := peers.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return a < b if Sim.is_bot(a) == Sim.is_bot(b) else Sim.is_bot(b))
	_slots_n = ids.size()
	var k := 0
	for id in ids:
		peers[id].slot = k
		peers[id].in_game = true
		k += 1
	for id in ids:
		if id == 1 and role == Role.HOST:
			_begin_local(int(peers[id].slot))
		elif not Sim.is_bot(id):
			rpc_id(id, "_s_start", cfg, int(peers[id].slot), _slots_n, t_game)
	_after_change()

## Un joueur arrivé dans le salon pendant une partie FREE la rejoint en cours de route.
func req_join_running() -> void:
	if is_server():
		_srv_join_running(my_id() if role == Role.HOST else 0)
	else:
		rpc_id(1, "_c_join_running")

@rpc("any_peer", "call_remote", "reliable")
func _c_join_running() -> void:
	if is_server():
		_srv_join_running(multiplayer.get_remote_sender_id())

func _srv_join_running(sender: int) -> void:
	if phase != "running" or not peers.has(sender):
		return
	if str(cfg.mode) != "free":
		if sender != 0:
			rpc_id(sender, "_s_reject", "course en cours : attendez la fin")
		return
	_slots_n += 1
	peers[sender].slot = _slots_n - 1
	peers[sender].in_game = true
	if sender == 1 and role == Role.HOST:
		_begin_local(_slots_n - 1)
	else:
		rpc_id(sender, "_s_start", cfg, _slots_n - 1, _slots_n, t_game)
	_after_change()

## Ce poste quitte la partie et revient au salon (reste connecté).
func req_leave_game() -> void:
	in_game = false
	remote.clear()
	if is_server():
		_srv_in_game(my_id() if role == Role.HOST else 0, false)
	else:
		rpc_id(1, "_c_in_game", false)

@rpc("any_peer", "call_remote", "reliable")
func _c_in_game(v: bool) -> void:
	if is_server():
		_srv_in_game(multiplayer.get_remote_sender_id(), v)

func _srv_in_game(sender: int, v: bool) -> void:
	if not peers.has(sender):
		return
	peers[sender].in_game = v
	if simulated and not v:       # les joueurs fictifs partent avec l'hôte
		for id in peers:
			if Sim.is_bot(id):
				peers[id].in_game = false
	if not v:
		latest.erase(sender)
	_check_all_out()
	_after_change()

## Plus personne en jeu : la partie est finie, le salon redevient modifiable.
func _check_all_out() -> void:
	if phase != "running":
		return
	for id in peers:
		if peers[id].in_game:
			return
	phase = "lobby"
	standings = []
	for id in peers:
		peers[id].ready = Sim.is_bot(id)
	for id in _far_ids():
		rpc_id(id, "_s_stopped")
	session_stop.emit()

func _after_change() -> void:
	var st := _lobby_state()
	for id in _far_ids():
		rpc_id(id, "_s_lobby", st)
	lobby_changed.emit()

func _lobby_state() -> Dictionary:
	return {"phase": phase, "cfg": cfg, "leader": leader_id, "peers": peers, "t_game": t_game}

# --- côté client : réception du salon -------------------------------------------------------
@rpc("authority", "call_remote", "reliable")
func _s_lobby(st: Dictionary) -> void:
	phase = str(st.get("phase", "lobby"))
	cfg = st.get("cfg", cfg)
	leader_id = int(st.get("leader", 1))
	peers = st.get("peers", {})
	t_game = float(st.get("t_game", 0.0))
	lobby_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _s_reject(msg: String) -> void:
	link_failed.emit(msg)

@rpc("authority", "call_remote", "reliable")
func _s_start(c: Dictionary, slot: int, count: int, t0: float) -> void:
	cfg = c
	t_game = t0
	_begin_local_with(slot, count)

@rpc("authority", "call_remote", "reliable")
func _s_stopped() -> void:
	phase = "lobby"
	in_game = false
	standings = []
	session_stop.emit()

func _begin_local(slot: int) -> void:
	_begin_local_with(slot, _slots_n)

func _begin_local_with(slot: int, count: int) -> void:
	in_game = true
	my_slot = slot
	remote.clear()
	session_start.emit(cfg, slot, count)

# --- états de jeu ---------------------------------------------------------------------------
## Envoi de l'état local (appelé 20 fois/s par le jeu).
func send_state(a: PackedFloat32Array) -> void:
	if role == Role.NONE or not in_game:
		return
	if is_server():
		if role == Role.HOST:
			latest[1] = a
	else:
		rpc_id(1, "_c_state", a)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _c_state(a: PackedFloat32Array) -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not peers.has(id) or not peers[id].in_game:
		return
	if a.size() != Proto.snap_len():
		return
	latest[id] = a

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _s_world(ids: PackedInt32Array, flat: PackedFloat32Array) -> void:
	_ingest(ids, flat)

func _ingest(ids: PackedInt32Array, flat: PackedFloat32Array) -> void:
	var n := Proto.snap_len()
	var me := my_id()
	for k in ids.size():
		var id := ids[k]
		if id == me:
			continue
		var s := flat.slice(k * n, (k + 1) * n)
		if s.size() != n:
			continue
		var buf: Array = remote.get(id, [])
		if not buf.is_empty() and absf(float(buf[-1][0]) - s[0]) < 0.0005:
			continue    # doublon (dernier état redonné tel quel)
		buf.append([s[0], s])
		while buf.size() > 2 and float(buf[-1][0]) - float(buf[0][0]) > Proto.BUFFER_S:
			buf.pop_front()
		remote[id] = buf

## État d'un joueur distant à l'instant de rendu (temps serveur - INTERP_DELAY). Vide : pas de donnée.
func sample(id: int) -> PackedFloat32Array:
	var buf: Array = remote.get(id, [])
	if buf.is_empty():
		return PackedFloat32Array()
	var rt := server_time() - Proto.INTERP_DELAY
	if rt <= float(buf[0][0]):
		return buf[0][1]
	for i in range(buf.size() - 1):
		var t0 := float(buf[i][0])
		var t1 := float(buf[i + 1][0])
		if rt >= t0 and rt <= t1:
			return Proto.blend(buf[i][1], buf[i + 1][1], (rt - t0) / maxf(t1 - t0, 1e-4))
	# au-delà du dernier état : on le garde tel quel (pas d'extrapolation)
	return buf[-1][1]

func active_remote_ids() -> Array:
	var out: Array = []
	for id in remote:
		if peers.has(id) and peers[id].in_game:
			out.append(id)
	return out

# --- classement -----------------------------------------------------------------------------
@rpc("authority", "call_remote", "unreliable")
func _s_standings(list: Array) -> void:
	standings = list
	standings_changed.emit()

func _compute_standings() -> void:
	var list: Array = []
	for id in peers:
		if not peers[id].in_game:
			continue
		var s: PackedFloat32Array = latest.get(id, PackedFloat32Array())
		var prog := float(s[1]) if s.size() > 2 else 0.0
		var fin := float(s[2]) if s.size() > 2 else -1.0
		if bot_prog.has(id):
			prog = bot_prog[id].x
			fin = bot_prog[id].y
		list.append({"id": id, "name": peers[id].name, "prog": prog, "fin": fin})
	list.sort_custom(func(a, b) -> bool:
		var af: bool = float(a.fin) >= 0.0
		var bf: bool = float(b.fin) >= 0.0
		if af != bf:
			return af
		if af:
			return float(a.fin) < float(b.fin)
		return float(a.prog) > float(b.prog))
	standings = list

# --- boucle ---------------------------------------------------------------------------------
func _process(dt: float) -> void:
	if role == Role.NONE:
		_poll_discovery(dt)
		return
	if is_server():
		_poll_discovery_server()
		_send_acc += dt
		if _send_acc >= 1.0 / Proto.SEND_HZ:
			_send_acc = 0.0
			_broadcast_world()
		_stand_acc += dt
		if _stand_acc >= 0.5 and phase == "running":
			_stand_acc = 0.0
			_compute_standings()
			for id in _far_ids():
				rpc_id(id, "_s_standings", standings)
			standings_changed.emit()
	else:
		# pas de serveur au bout de 6 s : on abandonne proprement (sinon le client reste « connecté à rien »)
		if not _connected():
			_conn_t += dt
			if _conn_t > 6.0:
				leave()
				link_failed.emit("aucun salon à cette adresse (l'hôte doit d'abord créer le salon)")
			return
		_ping_acc += dt
		if _ping_acc >= (0.25 if _best_rtt > 1e8 else 3.0):
			_ping_acc = 0.0
			_send_ping()

func _broadcast_world() -> void:
	if latest.is_empty():
		return
	var ids := PackedInt32Array()
	var flat := PackedFloat32Array()
	for id in latest:
		ids.append(id)
		flat.append_array(latest[id])
	if role == Role.HOST:
		_ingest(ids, flat)
	for pid in _far_ids():
		if peers[pid].in_game:
			rpc_id(pid, "_s_world", ids, flat)

# --- horloge : ping / pong ------------------------------------------------------------------
func _connected() -> bool:
	var mp := multiplayer.multiplayer_peer
	return mp != null and mp.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _send_ping() -> void:
	if role == Role.CLIENT and _connected():
		rpc_id(1, "_c_ping", local_time())

@rpc("any_peer", "call_remote", "unreliable")
func _c_ping(t_client: float) -> void:
	if is_server():
		rpc_id(multiplayer.get_remote_sender_id(), "_s_pong", t_client, local_time())

@rpc("authority", "call_remote", "unreliable")
func _s_pong(t_client: float, t_server: float) -> void:
	var rtt := local_time() - t_client
	ping_ms = lerpf(ping_ms, rtt * 1000.0, 0.3) if ping_ms > 0.0 else rtt * 1000.0
	# on garde l'échange le plus court (le moins de gigue) comme référence, puis on suit doucement
	var off := t_server + rtt * 0.5 - local_time()
	if rtt < _best_rtt * 1.5:
		_best_rtt = minf(_best_rtt, rtt) if _best_rtt < 1e8 else rtt
		_offset = off if _offset == 0.0 else lerpf(_offset, off, 0.3)

# --- découverte sur le réseau local ---------------------------------------------------------
func _open_discovery_server() -> void:
	_disc_srv = PacketPeerUDP.new()
	if _disc_srv.bind(Proto.DISCOVERY_PORT) != OK:
		_disc_srv = null      # un autre salon tourne sur ce poste : pas grave, le port de jeu reste joignable

func _poll_discovery_server() -> void:
	if _disc_srv == null:
		return
	while _disc_srv.get_available_packet_count() > 0:
		var pkt := _disc_srv.get_packet()
		var from_ip := _disc_srv.get_packet_ip()
		var from_port := _disc_srv.get_packet_port()
		if pkt.get_string_from_utf8() == "WINDRUSH?":
			if bool(cfg.get("private", false)) or simulated:
				continue      # lobby privé (ou simulé) : absent de la liste, on le rejoint par son adresse
			_disc_srv.set_dest_address(from_ip, from_port)
			_disc_srv.put_packet(("WINDRUSH!" + JSON.stringify(lobby_info())).to_utf8_buffer())

## Fiche publique du lobby (liste des lobbies, LAN aujourd'hui ; même format pour un futur annuaire en ligne).
func lobby_info() -> Dictionary:
	var lead := ""
	if peers.has(leader_id):
		lead = str(peers[leader_id].name)
	return {"name": str(cfg.get("name", "")), "host": lead, "port": port, "players": peers.size(),
		"max": int(cfg.get("max", Proto.MAX_PLAYERS)), "phase": phase, "mode": str(cfg.mode),
		"format": str(cfg.format), "level": int(cfg.level), "ver": Proto.VERSION}

## Recherche des salons : appelée par la page réseau (scan = true) ; résultat dans hubs_found.
func scan_hubs(on: bool) -> void:
	if on and _disc_cli == null:
		_disc_cli = PacketPeerUDP.new()
		_disc_cli.set_broadcast_enabled(true)
		_hubs.clear()
		_disc_scan = 99.0
	elif not on and _disc_cli != null:
		_disc_cli.close()
		_disc_cli = null

func _poll_discovery(dt: float) -> void:
	if _disc_cli == null:
		return
	_disc_scan += dt
	if _disc_scan >= 1.5:
		_disc_scan = 0.0
		var q := "WINDRUSH?".to_utf8_buffer()
		_disc_cli.set_dest_address("127.0.0.1", Proto.DISCOVERY_PORT)
		_disc_cli.put_packet(q)
		_disc_cli.set_dest_address("255.255.255.255", Proto.DISCOVERY_PORT)
		_disc_cli.put_packet(q)
	var changed := false
	while _disc_cli.get_available_packet_count() > 0:
		var s := _disc_cli.get_packet().get_string_from_utf8()
		var ip := _disc_cli.get_packet_ip()
		if s.begins_with("WINDRUSH!"):
			var info = JSON.parse_string(s.substr(9))
			if info is Dictionary and int(info.get("ver", 0)) == Proto.VERSION:
				info["ip"] = ip
				# un salon de ce poste répond deux fois (127.0.0.1 et l'adresse du réseau) : une seule entrée
				var key := "%s:%d" % [str(info.get("name", "")), int(info.get("port", Proto.PORT))]
				if _hubs.has(key) and str(_hubs[key].get("ip", "")) == "127.0.0.1":
					info["ip"] = "127.0.0.1"
				info["seen"] = local_time()
				_hubs[key] = info
				changed = true
	# un lobby qui ne répond plus (fermé) disparaît de la liste après 5 s
	for k in _hubs.keys():
		if local_time() - float(_hubs[k].get("seen", 0.0)) > 5.0:
			_hubs.erase(k)
			changed = true
	if changed:
		hubs_found.emit(_hubs.values())
