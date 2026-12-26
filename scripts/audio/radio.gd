extends Node
## Radio en navigation : des stations qu'on fait défiler en jeu (actions radio_suiv / radio_prec).
## Comme une vraie radio, chaque station continue d'émettre quand on ne l'écoute pas : en y revenant,
## on tombe au milieu d'un morceau. Dans les menus, la musique des menus garde la main.
## Créée et mise à jour par sfx.gd (_music_update). La station choisie est dans Settings.radio.
## Sans class_name : const Radio := preload("res://scripts/audio/radio.gd").

## Ajouter un morceau : son fichier (assets/music) dans une station, et son titre dans MusicList.TITLES.
## « auto » et « off » n'ont pas de morceaux.
const STATIONS := [
	{"id": "auto", "name": "Musique du mode", "note": "Suit la discipline en cours"},
	{"id": "gwen", "name": "Radio Port Gwen", "files": ["feel_better.ogg", "race_music.ogg", "get_down.ogg", "long_line.ogg",
		"obsessed.ogg", "alright.ogg", "late_night_pie.ogg", "dont_call_me.ogg", "wave_music.ogg", "tide_music.ogg", "storm_music.ogg"]},
	{"id": "large", "name": "Large FM", "files": ["feel_better.ogg", "long_line.ogg", "alright.ogg", "tide_music.ogg"]},
	{"id": "clapot", "name": "Clapot FM", "files": ["wave_music.ogg", "late_night_pie.ogg", "race_music.ogg", "get_down.ogg"]},
	{"id": "tempete", "name": "Avis de tempête", "files": ["storm_music.ogg", "obsessed.ogg", "dont_call_me.ogg"]},
	{"id": "off", "name": "Radio coupée", "note": "Le vent, la mer et rien d'autre"},
]
const DB := -6.0          # comme la musique des courses
const STATIC_DB := -20.0  # souffle entre deux stations
const RATE := 22050

var gain := 0.0           # niveau en cours (0 à 1) : sfx.gd baisse un peu la mer et le vent d'autant

var _p: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _on_air := ""         # station que joue le lecteur, "" si aucune
var _i := 0               # morceau en cours dans la station
var _offset := {}         # id -> décalage de départ de l'antenne (s), tiré au lancement du jeu


func _ready() -> void:
	_p = AudioStreamPlayer.new()
	_p.bus = "Musique"
	_p.volume_db = -80.0
	_p.finished.connect(_next_track)
	add_child(_p)
	SoundTune.attach(_p, "music_radio")
	_fx = AudioStreamPlayer.new()
	_fx.bus = "Musique"
	_fx.volume_db = STATIC_DB
	_fx.stream = _static_noise()
	add_child(_fx)
	for s: Dictionary in STATIONS:
		_offset[s.id] = randf() * 1000.0


## Rang de la station choisie (0 = « auto » si le réglage est inconnu).
static func index() -> int:
	for i in STATIONS.size():
		if STATIONS[i].id == Settings.radio:
			return i
	return 0


static func id() -> String:
	return STATIONS[index()].id


## Vrai si une station est choisie (ni « auto », ni « off »).
static func tuned() -> bool:
	return STATIONS[index()].has("files")


## Station suivante (1) ou précédente (-1), en boucle.
static func step(dir: int) -> void:
	Settings.set_value("radio", STATIONS[posmod(index() + dir, STATIONS.size())].id)
	Settings.save_cfg()


## Sous-titre de la station choisie : le morceau à l'antenne, ou la note de « auto » et « off ».
func line() -> String:
	var s: Dictionary = STATIONS[index()]
	if not s.has("files"):
		return tr(s.note)
	if Settings.music_on == false:
		return tr("Musique coupée dans les réglages")
	return MusicList.title(s.files[_i]) if _on_air == s.id else ""


## À chaque image. on = on navigue, rien d'autre ne prend la musique.
func update(on: bool, dt: float) -> void:
	var want := id() if on and tuned() else ""
	if want != "" and want != _on_air:
		if _on_air != "":
			_fx.play()   # on tourne le bouton d'une station à l'autre
		_tune(want)
	gain = move_toward(gain, 1.0 if want != "" else 0.0, dt / (0.35 if want != "" else 1.2))
	_p.volume_db = DB + linear_to_db(maxf(gain, 0.0001))
	if want == "" and gain <= 0.001 and _on_air != "":
		_on_air = ""
		_p.stop()


## Prend la station là où en est son antenne.
func _tune(sid: String) -> void:
	_on_air = sid
	gain = 0.0
	var files: Array = STATIONS[index()].files
	var total := 0.0
	for f: String in files:
		total += MusicList.stream(f, false).get_length()
	var t := fposmod(Time.get_ticks_msec() / 1000.0 + float(_offset[sid]), total)
	for i in files.size():
		var st := MusicList.stream(files[i], false)
		if t < st.get_length() or i == files.size() - 1:
			_i = i
			_p.stream = st
			_p.play(minf(t, st.get_length() - 0.5))
			return
		t -= st.get_length()


func _next_track() -> void:
	if _on_air == "" or _on_air != id():
		return
	var files: Array = STATIONS[index()].files
	_i = (_i + 1) % files.size()
	_p.stream = MusicList.stream(files[_i], false)
	_p.play()


## Souffle de radio entre deux stations (0,3 s), avec un sifflement qui glisse.
func _static_noise() -> AudioStreamWAV:
	var n := int(RATE * 0.3)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		ph += TAU * lerpf(1800.0, 500.0, k) / RATE
		var v := (randf_range(-1.0, 1.0) * 0.7 + sin(ph) * 0.2) * sin(PI * k)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w
