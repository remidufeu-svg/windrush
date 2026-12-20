extends Node
## Annuaire des lobbies (lot reseau_b). Une seule interface pour la page MULTIJOUEUR :
##   refresh()            relance la recherche
##   lobbies : Array      fiches {name, host, ip, port, players, max, phase, mode, format, level, source}
##   signal changed
## Source "lan" : découverte UDP sur le réseau local (NetSession.scan_hubs), la seule active aujourd'hui.
## Source "online" : un serveur maître HTTP renvoie la même liste en JSON (GET <url>/lobbies) et reçoit
## les annonces des lobbies (POST <url>/lobbies). Activée seulement si une adresse est réglée
## (Custom "net"/"master"). NON TESTÉE : aucun serveur n'existe encore ; le format des fiches est celui
## de NetSession.lobby_info(), plus "ip".
## Pas de class_name : preload.

signal changed

const Proto := preload("res://scripts/net/net_proto.gd")

var net: Node
var lobbies: Array = []
var master_url := ""
var _lan: Array = []
var _online: Array = []
var _http: HTTPRequest = null
var _acc := 0.0
var _on := false

func setup(p_net: Node) -> void:
	net = p_net
	net.hubs_found.connect(_on_lan)

func start() -> void:
	_on = true
	if net != null and not net.is_active():
		net.scan_hubs(true)
	_acc = 99.0

func stop() -> void:
	_on = false
	if net != null:
		net.scan_hubs(false)

func refresh() -> void:
	if net != null and not net.is_active():
		net.scan_hubs(false)
		net.scan_hubs(true)
	_lan = []
	_merge()
	_acc = 99.0

func _process(dt: float) -> void:
	if not _on or master_url == "":
		return
	_acc += dt
	if _acc >= 4.0:
		_acc = 0.0
		_fetch_online()

func _on_lan(list: Array) -> void:
	_lan = []
	for h in list:
		var d: Dictionary = (h as Dictionary).duplicate()
		d["source"] = "lan"
		_lan.append(d)
	_merge()

func _fetch_online() -> void:
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 4.0
		add_child(_http)
		_http.request_completed.connect(_on_http)
	if _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_http.request(master_url.trim_suffix("/") + "/lobbies")

func _on_http(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_online = []
	if code == 200:
		var arr = JSON.parse_string(body.get_string_from_utf8())
		if arr is Array:
			for h in arr:
				if h is Dictionary and int(h.get("ver", 0)) == Proto.VERSION and h.has("ip"):
					h["source"] = "online"
					_online.append(h)
	_merge()

func _merge() -> void:
	lobbies = _lan + _online
	# ouverts d'abord (pas de course en cours), puis les plus remplis
	lobbies.sort_custom(func(a, b) -> bool:
		var ao := _joinable(a)
		var bo := _joinable(b)
		if ao != bo:
			return ao
		return int(a.get("players", 0)) > int(b.get("players", 0)))
	changed.emit()

## Peut-on entrer ? Il reste de la place, et pas de course déjà lancée.
static func _joinable(d: Dictionary) -> bool:
	if int(d.get("players", 0)) >= int(d.get("max", Proto.MAX_PLAYERS)):
		return false
	return not (str(d.get("phase", "lobby")) == "running" and str(d.get("mode", "free")) == "race")

func joinable(d: Dictionary) -> bool:
	return _joinable(d)

## Un lobby ouvert au hasard (partie rapide), ou {} s'il n'y en a pas.
func random_open() -> Dictionary:
	var ok: Array = []
	for d in lobbies:
		if _joinable(d):
			ok.append(d)
	return ok[randi() % ok.size()] if not ok.is_empty() else {}
