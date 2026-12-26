class_name ZodiacSound
extends Node3D
## Sons d'un zodiac : hors-bord 4 temps en trois régimes fondus l'un dans l'autre, eau brassée par la coque, claquements.
##
## - Fichiers : assets/sounds/zodiac/, synthétisés par tools/gen_zodiac_sons.py.
## - Bus « Effets » : volume des Réglages, coupure du son et passe-bas (tempête, fin de course) s'appliquent.
## - Placement : le nœud suit le bateau sans tanguer avec lui. L'atténuation est celle d'une source ponctuelle (-6 dB par
##   doublement de distance), l'air mange les aigus au loin, et le panoramique se resserre de près pour qu'un passage le long
##   de la caméra glisse d'une oreille à l'autre au lieu de sauter.
## - Doppler calculé ici et pas par Godot : celui du moteur ignore la vitesse de l'auditeur, et la dériver de la caméra ferait
##   chanter le moteur à chaque coup de souris ou changement de vue. L'auditeur a la vitesse du planchiste.

const DIR := "res://assets/sounds/zodiac/"
const BUS := &"Effets"
## [fichier, régime (tr/min) auquel il a été synthétisé]
const RPM_LAYERS := [["moteur_bas", 1100.0], ["moteur_moyen", 2500.0], ["moteur_haut", 4400.0]]
const RPM_IDLE := 900.0
const RPM_MAX := 5000.0
const ENGINE_DB := 4.0          # moteur à fond, à UNIT_ENGINE mètres
const HULL_DB := -2.0
const SLAP_DB := 0.0
const UNIT_ENGINE := 14.0       # m : distance de référence du moteur
const UNIT_HULL := 8.0
const MAX_DIST := 600.0
const SOUND_SPEED := 343.0
const NEAR := 6.0               # m : adoucit la direction quand le bateau frôle la caméra
const FADE_IN_S := 1.5
const FADE_PAUSE_S := 0.12

static var _streams := {}

var _engine: Array[AudioStreamPlayer3D] = []
var _hull: AudioStreamPlayer3D
var _slaps: Array[AudioStreamPlayer3D] = []
var _slap_i := 0
var _dop := 1.0
var _started := false
var _born := 0.0        # fondu d'arrivée
var _open := 1.0        # 0 : en pause
var _rpm := 0.6
var _t := 0.0
var _seed := 0.0        # deux bateaux ne tournent jamais exactement au même régime


static func stream(nm: String, loop := false) -> AudioStreamWAV:
	if not _streams.has(nm):
		var w := load(DIR + nm + ".wav") as AudioStreamWAV
		if w != null and loop:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(round(w.get_length() * w.mix_rate))
		_streams[nm] = w
	return _streams[nm]


## Charge tous les fichiers d'avance (appelé pendant le chargement du jeu).
static func preload_all() -> void:
	for l in RPM_LAYERS:
		stream(l[0], true)
	stream("coque", true)
	for k in 6:
		stream("claque_%d" % (k + 1))


## Bateau rangé : silence, prêt à refaire une arrivée en fondu.
func rearm() -> void:
	for p: AudioStreamPlayer3D in get_children():
		p.stop()
		p.stream_paused = false
		p.volume_db = -80.0
	_started = false
	_born = 0.0
	_open = 1.0
	_dop = 1.0
	_rpm = 0.6


func _ready() -> void:
	top_level = true
	_seed = randf() * 100.0
	for l in RPM_LAYERS:
		var p := _player(stream(l[0], true), UNIT_ENGINE)
		SoundTune.attach(p, "zodiac_engine")
		_engine.append(p)
	_hull = _player(stream("coque", true), UNIT_HULL)
	SoundTune.attach(_hull, "zodiac_hull")
	for k in 3:
		_slaps.append(_player(null, UNIT_ENGINE))
		SoundTune.attach(_slaps[k], "zodiac_slap")


func _player(st: AudioStream, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.bus = BUS
	p.unit_size = unit
	p.max_distance = MAX_DIST
	p.max_db = 3.0
	p.volume_db = -80.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.attenuation_filter_cutoff_hz = 2800.0
	p.attenuation_filter_db = -13.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(p)
	return p


## Boucle lancée à un endroit au hasard : deux bateaux ne se répètent pas ensemble.
func _start(p: AudioStreamPlayer3D) -> void:
	if p.stream != null:
		p.play(randf() * p.stream.get_length() * 0.95)


## Une image de jeu. pos : poupe ; vel, listener_vel : m/s ; cam : caméra ; rpm 0..1 ; wet 0 (en l'air)..1.
func tick(dt: float, pos: Vector3, vel: Vector3, fwd: Vector3, cam: Vector3, listener_vel: Vector3,
		rpm: float, spd: float, wet: float) -> void:
	global_position = pos
	_t += dt
	_born = move_toward(_born, 1.0, dt / FADE_IN_S)
	_set_open(move_toward(_open, 1.0, dt / FADE_PAUSE_S))
	var to_cam := cam - pos
	var dist := to_cam.length()
	var dir := to_cam / sqrt(dist * dist + NEAR * NEAR)
	# vitesse de rapprochement, bornée : un changement de caméra ne fait jamais sauter la hauteur
	var closing := clampf((vel - listener_vel).dot(dir), -45.0, 45.0)
	_dop = lerpf(_dop, SOUND_SPEED / (SOUND_SPEED - closing), 1.0 - exp(-dt / 0.09))

	# le moteur ne tient jamais un régime parfaitement fixe
	var hunt := 0.012 * sin(_t * 1.7 + _seed) + 0.008 * sin(_t * 4.3 + _seed * 2.0)
	_rpm = lerpf(_rpm, clampf(rpm, 0.0, 1.1) + hunt, 1.0 - exp(-dt / 0.08))
	var tr := lerpf(RPM_IDLE, RPM_MAX, _rpm)
	# de l'arrière on entend l'échappement et l'hélice, de l'avant la coque les masque un peu
	var rear := -1.5 * fwd.dot(dir)
	var load_db := lerpf(-9.0, 0.0, smoothstep(0.1, 0.85, _rpm)) + rear
	var fade := linear_to_db(maxf(_born * _open, 0.0001))
	var pan := lerpf(0.35, 1.1, smoothstep(3.0, 30.0, dist))
	for i in _engine.size():
		var p := _engine[i]
		p.pitch_scale = clampf(tr / float(RPM_LAYERS[i][1]) * _dop, 0.1, 6.0)
		p.volume_db = maxf(ENGINE_DB + load_db + fade + linear_to_db(maxf(layer_gain(i, tr), 0.0001)), -80.0)
		p.panning_strength = pan * SoundTune.pan("zodiac_engine")
	var k := clampf((spd - 2.0) / 12.0, 0.0, 1.0) * lerpf(0.25, 1.0, wet)
	_hull.volume_db = maxf(HULL_DB + fade + linear_to_db(maxf(pow(k, 1.3), 0.0001)), -80.0)
	_hull.pitch_scale = lerpf(0.82, 1.08, k) * _dop
	_hull.panning_strength = pan * SoundTune.pan("zodiac_hull")
	for s in _slaps:
		s.panning_strength = pan * SoundTune.pan("zodiac_slap")
	# lecture lancée seulement une fois la place et le volume connus : pas d'éclat de moteur à l'apparition
	if not _started:
		_started = true
		for p in _engine:
			_start(p)
		_start(_hull)


## Poids d'un régime enregistré au régime tr : fondu à puissance constante entre les deux voisins.
static func layer_gain(i: int, tr: float) -> float:
	var x := log(tr)
	var c := log(float(RPM_LAYERS[i][1]))
	if x < c:
		if i == 0:
			return 1.0
		var lo := log(float(RPM_LAYERS[i - 1][1]))
		return sin(clampf((x - lo) / (c - lo), 0.0, 1.0) * PI * 0.5)
	if i == RPM_LAYERS.size() - 1:
		return 1.0
	var hi := log(float(RPM_LAYERS[i + 1][1]))
	return cos(clampf((x - c) / (hi - c), 0.0, 1.0) * PI * 0.5)


## Choc de la coque sur l'eau, force 0..1.
func slap(force: float, big: bool) -> void:
	if _open < 1.0:
		return
	var s := _slaps[_slap_i % _slaps.size()]
	_slap_i += 1
	s.stream = stream("claque_%d" % (randi_range(4, 6) if big else randi_range(1, 3)))
	s.volume_db = SLAP_DB + lerpf(-13.0, 0.0, clampf(force, 0.0, 1.0))
	s.pitch_scale = randf_range(0.9, 1.1) * _dop
	s.play()


## Pause, carte, écran figé : fondu très court, puis tout s'arrête (à appeler à chaque image tant que ça dure).
func hold(dt: float) -> void:
	if _open <= 0.0:
		return
	var before := _open
	_set_open(move_toward(_open, 0.0, dt / FADE_PAUSE_S))
	var d := linear_to_db(maxf(_open, 0.0001)) - linear_to_db(maxf(before, 0.0001))
	for p: AudioStreamPlayer3D in get_children():
		p.volume_db = maxf(p.volume_db + d, -80.0)


func _set_open(v: float) -> void:
	if (v <= 0.0) != (_open <= 0.0):
		for p: AudioStreamPlayer3D in get_children():
			p.stream_paused = v <= 0.0
	_open = v
