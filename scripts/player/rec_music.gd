extends Node
## Musique pendant une prise verrouillée (video_rec.gd). Quand le PC ne suit pas, la prise ralentit le jeu
## et tous les sons (AudioServer.playback_speed_scale) : la musique devenait lente et grave dans les
## haut-parleurs (remi 26 déc. : « la musique est pitchée »). Ici on la joue deux fois :
## - les lecteurs du jeu, dans les haut-parleurs, compensent le ralenti : vitesse et hauteur normales ;
## - un double de chacun, inaudible, suit le ralenti et part dans la vidéo, où il retrouve sa vitesse
##   normale avec le reste du son.
## Pour que la musique entendue n'entre pas dans la vidéo, les bus sont rebranchés pendant la prise :
##   sons du jeu -> RecJeu (mastering, capturé) -> Master
##   musique du jeu -> RecEcoute (mastering) -> Master
##   doubles -> « Rec <bus> » -> RecMusique (mastering, capturé, muet)
## Les effets sont les mêmes ressources que ceux du jeu : un réglage qui bouge agit des deux côtés.

const GAME_BUS := &"RecJeu"
const EAR_BUS := &"RecEcoute"
const FILM_BUS := &"RecMusique"
const MUSIC_BUS := &"Musique"

var _pairs: Array = []        # un dictionnaire par lecteur : live, film, stream, was, ended, queue
var _sends := {}              # bus -> envoi d'origine
var _master_on: Array = []    # état d'origine des effets de Master
var _limiter: AudioEffectHardLimiter
var _mirrors := {}            # bus du jeu -> son double


## players : lecteurs de musique du jeu (AudioStreamPlayer), sur le bus Musique ou un bus qui y mène.
func begin(players: Array) -> void:
	AudioServer.lock()
	# un bus n'envoie que vers un bus placé avant lui : ces deux-là passent juste après Master
	for nm: StringName in [EAR_BUS, GAME_BUS]:
		if AudioServer.get_bus_index(nm) == -1:
			AudioServer.add_bus(1)
			AudioServer.set_bus_name(1, nm)
			AudioServer.set_bus_send(1, &"Master")
	if AudioServer.get_bus_index(FILM_BUS) == -1:
		_add_bus(FILM_BUS, &"Master")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(FILM_BUS), true)
	for nm: StringName in [EAR_BUS, GAME_BUS, FILM_BUS]:
		_copy_effects(0, AudioServer.get_bus_index(nm))
	_master_on.clear()
	for k in AudioServer.get_bus_effect_count(0):
		_master_on.append(AudioServer.is_bus_effect_enabled(0, k))
		AudioServer.set_bus_effect_enabled(0, k, false)
	# la musique et les sons sont masterisés à part : leur somme ne doit pas saturer
	_limiter = AudioEffectHardLimiter.new()
	_limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, _limiter)
	_sends.clear()
	for i in range(1, AudioServer.bus_count):
		var nm := StringName(AudioServer.get_bus_name(i))
		if AudioServer.get_bus_send(i) != &"Master" or nm in [EAR_BUS, GAME_BUS, FILM_BUS]:
			continue
		_sends[nm] = &"Master"
		AudioServer.set_bus_send(i, EAR_BUS if nm == MUSIC_BUS else GAME_BUS)
	for p: AudioStreamPlayer in players:
		var film := AudioStreamPlayer.new()
		film.bus = _mirror(p.bus)
		add_child(film)
		var d := {"live": p, "film": film, "stream": null, "was": false, "ended": false, "queue": []}
		p.finished.connect(_on_live_end.bind(d))
		film.finished.connect(_on_film_end.bind(d))
		_pairs.append(d)
	AudioServer.unlock()
	_follow()


## À chaque image : pace = allure du jeu (1 = temps réel).
func tick(pace: float) -> void:
	AudioServer.lock()   # les deux réglages changent ensemble, sinon la musique saute un instant
	AudioServer.playback_speed_scale = pace
	for d: Dictionary in _pairs:
		if is_instance_valid(d["live"]):
			d["live"].pitch_scale = 1.0 / pace
	AudioServer.unlock()
	_follow()


## Remet les bus et les lecteurs du jeu comme avant. À libérer ensuite.
func end() -> void:
	AudioServer.lock()
	AudioServer.playback_speed_scale = 1.0
	for d: Dictionary in _pairs:
		if is_instance_valid(d["live"]):
			d["live"].pitch_scale = 1.0
		d["film"].stop()
	_pairs.clear()
	for nm: StringName in _sends:
		var i := AudioServer.get_bus_index(nm)
		if i != -1:
			AudioServer.set_bus_send(i, _sends[nm])
	_sends.clear()
	for k in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		if AudioServer.get_bus_effect(0, k) == _limiter:
			AudioServer.remove_bus_effect(0, k)
	for k in _master_on.size():
		AudioServer.set_bus_effect_enabled(0, k, _master_on[k])
	# les bus restent (les enlever décalerait les autres), vidés de leurs effets
	for nm: StringName in [EAR_BUS, GAME_BUS, FILM_BUS] + _mirrors.values():
		_clear_effects(AudioServer.get_bus_index(nm))
	_mirrors.clear()
	AudioServer.unlock()


# --- Doubles --------------------------------------------------------------------

func _on_live_end(d: Dictionary) -> void:
	d["ended"] = true


## Le jeu joue la musique plus vite que la vidéo : le morceau suivant attend la fin du double.
func _on_film_end(d: Dictionary) -> void:
	if not d["queue"].is_empty():
		d["film"].stream = d["queue"].pop_front()
		d["film"].play()


func _follow() -> void:
	for d: Dictionary in _pairs:
		if not is_instance_valid(d["live"]):
			d["film"].stop()
			continue
		var p: AudioStreamPlayer = d["live"]
		var f: AudioStreamPlayer = d["film"]
		f.volume_db = p.volume_db
		f.stream_paused = p.stream_paused or not p.can_process()
		if p.playing and (p.stream != d["stream"] or not d["was"] or d["ended"]):
			if d["ended"] and f.playing:
				d["queue"].append(p.stream)
			else:
				d["queue"].clear()
				f.stream = p.stream
				f.play(p.get_playback_position())
		elif d["was"] and not p.playing and not d["ended"]:
			d["queue"].clear()
			f.stop()
		d["stream"] = p.stream
		d["was"] = p.playing
		d["ended"] = false
	for nm: StringName in _mirrors:
		var i := AudioServer.get_bus_index(nm)
		var j := AudioServer.get_bus_index(_mirrors[nm])
		if i != -1 and j != -1:
			AudioServer.set_bus_volume_db(j, AudioServer.get_bus_volume_db(i))
			AudioServer.set_bus_mute(j, AudioServer.is_bus_mute(i))


# --- Bus ------------------------------------------------------------------------

func _add_bus(nm: StringName, send: StringName) -> void:
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, nm)
	AudioServer.set_bus_send(AudioServer.bus_count - 1, send)


## Double d'un bus de musique (et de ceux qu'il traverse), jusqu'à RecMusique.
func _mirror(nm: StringName) -> StringName:
	var i := AudioServer.get_bus_index(nm)
	if i <= 0 or nm == EAR_BUS:
		return FILM_BUS
	if _mirrors.has(nm):
		return _mirrors[nm]
	var send := _mirror(AudioServer.get_bus_send(i))
	var twin := StringName("Rec " + nm)
	if AudioServer.get_bus_index(twin) == -1:
		_add_bus(twin, send)
	_copy_effects(AudioServer.get_bus_index(nm), AudioServer.get_bus_index(twin))
	_mirrors[nm] = twin
	return twin


func _copy_effects(from: int, to: int) -> void:
	for k in AudioServer.get_bus_effect_count(from):
		AudioServer.add_bus_effect(to, AudioServer.get_bus_effect(from, k))
		AudioServer.set_bus_effect_enabled(to, k, AudioServer.is_bus_effect_enabled(from, k))


func _clear_effects(i: int) -> void:
	for k in range(AudioServer.get_bus_effect_count(i) - 1, -1, -1):
		AudioServer.remove_bus_effect(i, k)
