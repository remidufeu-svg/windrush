extends SceneTree
## Serveur dédié WINDCHASERS : salon, relais d'états et classement, sans moteur de jeu ni fenêtre.
##   godot --headless --path <projet> -s res://scripts/net/dedicated_server.gd -- --port=24680
## Le premier joueur connecté est le chef du salon (réglages, lancement).

const NetSession := preload("res://scripts/net/net_session.gd")
const Proto := preload("res://scripts/net/net_proto.gd")

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var port := Proto.PORT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = int(a.substr(7))
	var net := NetSession.new()
	root.add_child(net)
	if net.host(port, true) != OK:
		push_error("Serveur : port %d indisponible" % port)
		quit(1)
		return
	net.lobby_changed.connect(func() -> void:
		print("[serveur] salon : %d joueur(s), phase %s" % [net.peers.size(), net.phase]))
	print("[serveur] WINDCHASERS en écoute sur le port %d (version %d)" % [port, Proto.VERSION])
