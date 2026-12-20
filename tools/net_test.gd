extends SceneTree
## Banc réseau sans le jeu : 3 processus (serveur dédié + 2 clients), états fictifs.
##   godot --headless -s res://tools/net_test.gd -- role=a|b ip=127.0.0.1 secs=6
## a = chef du salon (règle, lance), b = joue. Affiche la dernière position vue de l'autre et le classement.

const NetSession := preload("res://scripts/net/net_session.gd")
const Proto := preload("res://scripts/net/net_proto.gd")

class Dummy:
	extends Node
	var pos := Vector3.ZERO
	var vh := Vector3.ZERO
	var yaw := 0.0
	var state := 0
	var side := 1.0

var net
var role := "a"
var secs := 6.0
var ip := "127.0.0.1"
var d := Dummy.new()
var t := 0.0
var sent := 0.0
var started := false
var seen := 0
var last_other := Vector3.ZERO
var max_gap := 0.0
var _prev_x := NAN
var _stop_at := 0.0
var _fired := false
var _hubs: Array = []
var _ready_sent := false
var _cfg_done := false

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("role="): role = a.substr(5)
		if a.begins_with("ip="): ip = a.substr(3)
		if a.begins_with("secs="): secs = float(a.substr(5))
	net = NetSession.new()
	net.my_name = "Test_" + role
	root.add_child(net)
	net.link_failed.connect(func(m): print("[%s] ECHEC %s" % [role, m]); quit(2))
	net.lobby_changed.connect(_lobby)
	net.session_start.connect(func(cfg, slot, count):
		started = true
		print("[%s] START cfg=%s slot=%d/%d" % [role, cfg, slot, count]))
	if role == "s":
		# scanner : liste les lobbies trouvés pendant 4 s
		net.hubs_found.connect(func(l): _hubs = l)
		net.scan_hubs(true)
		await create_timer(4.0).timeout
		print("[s] LOBBIES %s" % [_hubs])
		quit(0)
		return
	if role == "h":
		net.host(24680, false, {"name": "Lobby test", "max": 3, "private": "private" in OS.get_cmdline_user_args()})
	else:
		net.join(ip)

func _lobby() -> void:
	print("[%s] lobby: %d joueurs, chef %d, phase %s, cfg %s" % [role, net.peers.size(), net.leader_id, net.phase, net.cfg.mode])
	if role == "b" and net.peers.has(net.my_id()) and not _ready_sent:
		_ready_sent = true
		net.req_ready(true)
	if (role == "a" or role == "h") and net.peers.size() >= 2 and net.phase == "lobby" and net.my_id() == net.leader_id:
		if _fired:
			return
		if not _cfg_done:
			_cfg_done = true
			net.req_set_cfg({"name": "Renomme", "max": 4, "mode": "race", "format": "fig8", "level": 4, "from_deg": 200.0})
			net.req_start()      # refusé : personne n'est prêt
			print("[%s] start sans pret : phase=%s" % [role, net.phase])
			return
		if net.all_ready():
			_fired = true
			print("[%s] tous prets, cfg=%s" % [role, net.cfg])
			net.req_start()

func _process(dt: float) -> bool:
	t += dt
	if not started:
		if t > 15.0:
			print("[%s] TIMEOUT sans départ" % role)
			quit(3)
		return false
	if _stop_at == 0.0:
		_stop_at = t + secs
	# mouvement fictif : a va vers +x à 5 m/s, b vers -x
	var dir := 1.0 if role != "b" else -1.0
	d.pos.x += dir * 5.0 * dt
	d.vh = Vector3(dir * 5.0, 0, 0)
	d.yaw += dt
	sent += dt
	if sent >= 0.05:
		sent = 0.0
		net.send_state(Proto.capture(d, net.server_time(), t * 0.1, -1.0))
	for id in net.active_remote_ids():
		var s: PackedFloat32Array = net.sample(id)
		if s.size() > 0:
			seen += 1
			last_other = Vector3(s[Proto.HEAD_N], s[Proto.HEAD_N + 1], s[Proto.HEAD_N + 2])
			if not is_nan(_prev_x):
				max_gap = maxf(max_gap, absf(last_other.x - _prev_x))
			_prev_x = last_other.x
	if t >= _stop_at:
		print("[%s] FIN vu=%d autre=%s ecart_max_img=%.3f ping=%.1f ms classement=%s offset=%.4f" % [role, seen, last_other, max_gap, net.ping_ms, net.standings.map(func(e): return e.name), net._offset])
		quit(0)
	return false
