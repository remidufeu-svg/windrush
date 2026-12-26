class_name FinSound
extends Node3D
## Aileron « Carbone raide », simulé en direct (choix de remi, 26 déc. 2026). Aucune boucle enregistrée.
##
## L'aileron est une lame encastrée dans la planche : l'eau qui file le long excite ses modes de vibration.
## - Le sillage bat à f = 0,2 x vitesse / épaisseur (Strouhal). Quand cette fréquence passe près d'un mode, elle
##   s'accroche à lui : le ton change par paliers, il ne glisse pas comme un sifflet.
## - L'incidence suit l'appui de la voile et le clapot : plus l'aileron force, plus il vibre.
## - Trop d'incidence et l'écoulement décroche (spin out) : la vibration disparaît, il reste un gargouillis.
##
## Chaque filtre est une petite boucle de bruit déjà filtré (fin_*.ogg, fabriquées par sons/fabrique.py) : huit lecteurs,
## aucun calcul par échantillon. Leur hauteur est fixe (remi : un son qui se « pitche », c'est horrible) : quand on
## accélère, on passe d'une boucle à l'autre par le volume, et seul un tremblement de quelques pour cent reste.

const DIR := "res://assets/sounds/"
const MODES := [58.0, 141.0, 232.0, 368.0]   # Hz, vibration de la lame (flexion puis torsion)
const THICK := 0.010                         # m, épaisseur du profil
const HUM := 0.62                            # part de la vibration
const LOOSE := 0.45                          # souplesse : ce que le clapot fait bouger
const MODE_Q := 12.0
## Niveau de chaque bruit filtré avant sa mise à niveau commune (aileron.json, écrit par fabrique.py).
const LEVEL := {"fin_mode1": 0.0886, "fin_mode2": 0.1381, "fin_mode3": 0.1869, "fin_mode4": 0.2346,
	"fin_wake": 1.2664, "fin_wake_hi": 1.2664, "fin_edge": 1.3367, "fin_stall": 0.7728}
## Hauteur de lecture fixe des bruits d'eau : sillage grave à petite vitesse, clair à grande vitesse.
const PITCH := {"fin_wake": 0.9, "fin_wake_hi": 2.1, "fin_edge": 1.1, "fin_stall": 1.0}
const TREMBLE := 0.03                        # la hauteur ne bouge jamais plus que ça

## Niveau général (dB).
var gain_db := 0.0
## 0..1 : décroché (lecture seule).
var stall := 0.0

var _p := {}
var _g := {}
var _ph := 0.0
var _wl := 3.0
var _ka := 1.0
var _inc := 0.0
var _wob := 0.0
var _wob_t := 0.0
var _wob_to := 0.0
var _on := false


func _ready() -> void:
	for n: String in LEVEL:
		var st := load(DIR + n.trim_suffix("_hi") + ".ogg") as AudioStreamOggVorbis
		if st == null:
			continue
		st.loop = true
		var p := AudioStreamPlayer3D.new()
		p.stream = st
		p.bus = &"Ambiance"
		p.unit_size = 6.0
		p.max_db = 6.0   # plafond de Godot tout près du son : à 3 dB les pointes étaient rabotées
		p.max_distance = 200.0
		p.panning_strength = 0.9
		p.attenuation_filter_cutoff_hz = 6000.0
		p.volume_db = -80.0
		add_child(p)
		SoundTune.attach(p, "fin")
		_p[n] = p
		_g[n] = 0.0


## Une image. speed : m/s ; load 0..1,3 : appui latéral ; gust -1..1 ; slip 0..1 : dérapage ; k : part d'aileron
## (0 en foil, hors de l'eau ou à l'arrêt du jeu).
func tick(dt: float, pos: Vector3, speed: float, side: float, gust: float, slip: float, k: float) -> void:
	position = pos
	if k <= 0.0 or speed < 3.5:
		if _on:
			_fade(dt)
		return
	if not _on:
		_on = true
		for p: AudioStreamPlayer3D in _p.values():
			p.play(randf() * p.stream.get_length() * 0.9)
	# clapot rencontré : une bosse après l'autre, jamais la même longueur
	_ph += dt * (speed * 0.8 + 2.0) / _wl
	if _ph > 1.0:
		_ph = fmod(_ph, 1.0)
		_wl = randf_range(2.2, 4.8)
		_ka = randf_range(0.5, 1.5)
	var chop := sin(_ph * TAU) * _ka
	_wob_t -= dt
	if _wob_t < 0.0:
		_wob_t = randf_range(0.03, 0.12)
		_wob_to = randf_range(-1.0, 1.0)
	_wob += (_wob_to - _wob) * minf(1.0, dt * 22.0)
	# incidence : l'appui demande d'autant plus d'angle qu'on va lentement
	var l := side * (1.0 + 0.35 * gust)
	var want := l * (0.55 + 0.45 * minf(1.0, 14.0 / maxf(speed, 4.0))) + 0.16 * chop + 0.08 * _wob + 1.3 * slip
	_inc += (want - _inc) * minf(1.0, dt * 14.0)
	var st := 1.0 if _inc > 0.98 else 0.0
	stall += (st - stall) * minf(1.0, dt * (16.0 if st > 0.0 else 3.5))
	var at := 1.0 - stall
	var u := speed / 18.5
	var on := smoothstep(4.0, 9.0, speed) * k
	var fs := 0.2 * speed / THICK * (1.0 + 0.10 * _inc)
	var pw := pow(u, 1.7) * on
	for i in MODES.size():
		var f: float = MODES[i]
		var lock := exp(-pow((fs - f) / (0.24 * f), 2.0))
		var amp := (0.10 / (1.0 + 0.5 * i) + lock) * (0.45 + 0.9 * _inc) * (1.0 + LOOSE * (0.55 * chop + 0.6 * _wob))
		_level("fin_mode%d" % (i + 1), maxf(0.0, amp) * pw * at * HUM * sqrt(MODE_Q) * 2.9 / sqrt(f / 140.0),
			1.0 + clampf(0.015 * _wob + 0.012 * chop, -TREMBLE, TREMBLE), dt)
	# eau arrachée derrière la lame, bord de fuite, et gargouillis du décrochage
	var wake := 0.30 * u * u * on * (0.7 + 0.5 * _inc + 0.25 * _wob + 0.2 * chop) * (1.0 - 0.5 * stall)
	var hi := smoothstep(0.15, 0.95, u) * PI * 0.5
	_level("fin_wake", wake * cos(hi), PITCH["fin_wake"], dt)
	_level("fin_wake_hi", wake * sin(hi), PITCH["fin_wake_hi"], dt)
	_level("fin_edge", 0.10 * pow(u, 2.4) * on * at * (1.0 + 0.3 * _wob), PITCH["fin_edge"], dt)
	_level("fin_stall", stall * (0.35 + 1.04 * absf(_wob)) * (0.3 + 0.9 * u) * on, PITCH["fin_stall"], dt)


func _level(n: String, target: float, pitch: float, dt: float) -> void:
	var p: AudioStreamPlayer3D = _p.get(n)
	if p == null:
		return
	_g[n] = lerpf(_g[n], maxf(target, 0.0), 1.0 - exp(-dt / 0.02))
	p.volume_db = maxf(gain_db + linear_to_db(maxf(_g[n] * LEVEL[n], 0.0001)), -80.0)
	p.pitch_scale = clampf(pitch, 0.2, 4.0)


func _fade(dt: float) -> void:
	var top := 0.0
	for n: String in _p:
		_level(n, 0.0, (_p[n] as AudioStreamPlayer3D).pitch_scale, dt)
		top = maxf(top, _g[n])
	stall = 0.0
	if top < 0.0005:
		_on = false
		for p: AudioStreamPlayer3D in _p.values():
			p.stop()
