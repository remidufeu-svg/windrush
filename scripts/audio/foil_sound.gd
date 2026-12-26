class_name FoilSound
extends Node3D
## Foil en vol, windfoil et wingfoil (remi, 26 déc. 2026 : l'ancien chant était « trop strident, trop fort, trop
## régulier »). Plus aucune note pure : quatre bruits d'eau filtrés, dont tout bouge en permanence.
##
## - Mât : l'eau qui file de chaque côté. Plus on vole bas, plus il y a de mât dans l'eau, plus c'est plein et grave.
## - Aile : grondement sourd qui grossit quand elle force (virage, pompage, rafale).
## - Surface : là où le mât perce l'eau, chaque ride rencontrée fait un petit chuintement, jamais au même rythme.
## - Air aspiré : trop haut, l'aile avale de l'air ; le grondement disparaît, il reste un gargouillis.
##
## Mêmes boucles que l'aileron (fin_*.ogg). Leur hauteur ne bouge jamais (remi : un son qui se « pitche », c'est
## horrible) : c'est le dosage entre boucles graves et claires qui change le timbre.

const DIR := "res://assets/sounds/"
## Boucle, mise à niveau commune (voir FinSound.LEVEL) et hauteur de lecture, fixe.
const SRC := {
	"mast_lo": ["fin_wake", 1.2664, 0.42],
	"mast_hi": ["fin_wake", 1.2664, 0.76],
	"wing_lo": ["fin_mode2", 0.1381, 0.85],
	"wing_hi": ["fin_mode3", 0.1869, 0.95],
	"spray": ["fin_edge", 1.3367, 0.45],
	"vent": ["fin_stall", 0.7728, 1.0],
}
## Dosage [mât, aile, surface] des versions présentées à remi.
const MIXES := {
	"souffle": [1.0, 0.45, 0.45],
	"grave": [0.6, 1.5, 0.25],
	"rides": [0.7, 0.5, 1.25],
}

var mix := "souffle"
## Niveau général (dB).
var gain_db := 0.0

var _p := {}
var _g := {}
var _on := false
var _ph := 0.0        # ride en cours, 0..1
var _wl := 1.2        # longueur de cette ride (m)
var _ka := 1.0        # sa force
var _fast := 0.0      # turbulence : change plusieurs fois par seconde
var _fast_to := 0.0
var _fast_t := 0.0
var _slow := 0.0      # plan d'eau : change toutes les quelques secondes
var _slow_to := 0.0
var _slow_t := 0.0
var _load := 1.0
var _rise := 0.5
var _wash := 0.0      # remous juste après le décollage ou une ventilation


func _ready() -> void:
	for n: String in SRC:
		var st := load(DIR + str(SRC[n][0]) + ".ogg") as AudioStreamOggVorbis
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
		p.pitch_scale = SRC[n][2]
		add_child(p)
		SoundTune.attach(p, "foil")
		_p[n] = p
		_g[n] = 0.0


## Une image. speed : m/s ; rise 0..1 : part du mât sortie de l'eau ; load : portance / poids (1 = vol tranquille) ;
## vent 0..1 : aile ventilée ; gust -1..1 ; k 0..1 : en vol (0 sur la coque, en l'air ou à l'arrêt du jeu).
func tick(dt: float, pos: Vector3, speed: float, rise: float, load_k: float, vent: float, gust: float, k: float) -> void:
	position = pos
	if k <= 0.0 or speed < 2.0:
		if _on:
			_fade(dt)
		return
	if not _on:
		_on = true
		_wash = 1.0
		for p: AudioStreamPlayer3D in _p.values():
			p.play(randf() * p.stream.get_length() * 0.9)
	# rides rencontrées : une après l'autre, ni la même longueur ni la même force
	_ph += dt * (speed * 0.75 + 1.0) / _wl
	if _ph >= 1.0:
		_ph = fmod(_ph, 1.0)
		_wl = randf_range(1.2, 5.5)
		_ka = randf_range(0.15, 1.0) if randf() < 0.8 else randf_range(1.0, 1.7)
	var ripple := pow(sin(_ph * PI), 3.0) * _ka
	_fast_t -= dt
	if _fast_t < 0.0:
		_fast_t = randf_range(0.05, 0.22)
		_fast_to = randf_range(-1.0, 1.0)
	_fast += (_fast_to - _fast) * minf(1.0, dt * 14.0)
	_slow_t -= dt
	if _slow_t < 0.0:
		_slow_t = randf_range(0.8, 3.0)
		_slow_to = randf_range(-1.0, 1.0)
	_slow += (_slow_to - _slow) * minf(1.0, dt * 1.6)
	_load += (clampf(load_k, 0.0, 2.2) - _load) * minf(1.0, dt * 9.0)
	# en vol, la planche se promène entre un quart et trois quarts du mât : toute l'échelle sert
	_rise += (clampf((rise - 0.25) / 0.5, 0.0, 1.0) - _rise) * minf(1.0, dt * 10.0)
	_wash = maxf(_wash * exp(-dt * 2.2), vent * 0.8)

	var u := clampf(speed / 13.0, 0.0, 1.5)
	var on := smoothstep(2.5, 6.5, speed) * k
	var deep := 1.0 - _rise
	var push := clampf(_load - 1.0, -0.6, 1.0) + 0.25 * gust   # l'aile force plus ou moins qu'en vol tranquille
	var air := 1.0 - 0.9 * vent
	var m: Array = MIXES[mix]
	var mast: float = m[0] * 0.30 * pow(u, 1.1) * on * (0.55 + 0.75 * deep) \
		* maxf(0.15, 0.75 + 0.55 * _fast + 0.6 * _slow + 0.8 * ripple + 0.4 * push)
	# plus vite, plus haut ou sur une ride : la boucle claire prend le pas sur la grave
	var hi := clampf(0.1 + 0.45 * u + 0.2 * _rise + 0.25 * _slow + 0.2 * _fast + 0.2 * ripple, 0.0, 1.0) * PI * 0.5
	_level("mast_lo", mast * cos(hi), dt)
	_level("mast_hi", mast * sin(hi), dt)
	# mât sorti de l'eau ou aile qui force : la deuxième vibration monte sur la première
	var w: float = m[1] * 0.42 * pow(u, 1.1) * on * air * maxf(0.12, 0.7 + 1.2 * push + 0.6 * _slow + 0.6 * _fast)
	var up := clampf(0.2 + 0.4 * _rise + 0.7 * push + 0.3 * _slow, 0.0, 1.0)
	_level("wing_lo", w * (1.0 - 0.5 * up), dt)
	_level("wing_hi", w * 0.8 * up, dt)
	_level("spray", m[2] * 0.16 * pow(u, 1.4) * on * (0.18 + 1.1 * ripple) * (0.7 + 0.5 * _rise), dt)
	_level("vent", (0.55 * _wash + 0.12 * smoothstep(0.85, 1.0, _rise)) * (0.5 + 0.9 * absf(_fast)) * on * (0.4 + 0.6 * u), dt)


func _level(n: String, target: float, dt: float) -> void:
	var p: AudioStreamPlayer3D = _p.get(n)
	if p == null:
		return
	_g[n] = lerpf(_g[n], maxf(target, 0.0), 1.0 - exp(-dt / 0.035))
	p.volume_db = maxf(gain_db + linear_to_db(maxf(_g[n] * float(SRC[n][1]), 0.0001)), -80.0)


func _fade(dt: float) -> void:
	var top := 0.0
	for n: String in _p:
		_level(n, 0.0, dt)
		top = maxf(top, _g[n])
	if top < 0.0005:
		_on = false
		for p: AudioStreamPlayer3D in _p.values():
			p.stop()
