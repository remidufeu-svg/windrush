extends Node
## Radio en navigation : des morceaux qu'on fait défiler en jeu (actions radio_suiv / radio_prec,
## scripts/ui/radio_vinyls.gd). Un morceau fini, le suivant de la roue s'enchaîne. Dans les menus, la
## musique des menus garde la main.
## Créée et mise à jour par sfx.gd (_music_update). Le choix est dans Settings.radio : un fichier de
## WHEEL, "off" (aucune musique) ou "auto" (musique du mode, tant qu'on n'a pas touché à la roue).
## Sans class_name : const Radio := preload("res://scripts/audio/radio.gd").

## Ordre sur la roue. Ajouter un morceau : son fichier (assets/music) ici, son titre dans
## MusicList.TITLES et son vinyle dans assets/ui/radio/<même nom>.png.
const WHEEL := ["feel_better.ogg", "race_music.ogg", "wave_music.ogg", "long_line.ogg", "storm_music.ogg", "alright.ogg",
	"get_down.ogg", "obsessed.ogg", "late_night_pie.ogg", "dont_call_me.ogg", "tide_music.ogg", "off"]
const DB := -6.0          # comme la musique des courses
const STATIC_DB := -22.0  # souffle entre deux morceaux
const RATE := 22050

var gain := 0.0           # niveau en cours (0 à 1) : sfx.gd baisse un peu la mer et le vent d'autant

var _p: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _on_air := ""         # morceau que joue le lecteur, "" si aucun


func _ready() -> void:
	_p = AudioStreamPlayer.new()
	_p.bus = "Musique"
	_p.volume_db = -80.0
	_p.finished.connect(_on_finished)
	add_child(_p)
	SoundTune.attach(_p, "music_radio")
	_fx = AudioStreamPlayer.new()
	_fx.bus = "Musique"
	_fx.volume_db = STATIC_DB
	_fx.stream = _static_noise()
	add_child(_fx)


func players() -> Array:
	return [_p, _fx]


## Place sur la roue, -1 en « auto ».
static func index() -> int:
	return WHEEL.find(Settings.radio)


static func auto() -> bool:
	return index() == -1


## Vrai si un morceau est choisi (ni « auto », ni « off »).
static func tuned() -> bool:
	return not auto() and Settings.radio != "off"


## Titre seul : la roue n'affiche pas l'artiste.
static func title(file: String) -> String:
	return MusicList.title(file).get_slice(" - ", 1) if file != "off" else ""


## Tourne la roue d'un cran (1 ou -1). Depuis « auto », on part du premier ou du dernier morceau.
static func step(dir: int) -> void:
	var i := index() + dir
	if auto():
		i = 0 if dir > 0 else WHEEL.size() - 2
	# sans set_value : il écrit le fichier de réglages à chaque cran, en pleine partie. radio_vinyls.gd
	# l'écrit une seule fois, quand les vinyles se rangent.
	Settings.radio = WHEEL[posmod(i, WHEEL.size())]


## À chaque image. on = on navigue, rien d'autre ne prend la musique.
func update(on: bool, dt: float) -> void:
	var want: String = Settings.radio if on and tuned() else ""
	if want != "" and want != _on_air:
		if _on_air != "":
			_fx.play()
		_on_air = want
		gain = 0.0
		_p.stream = MusicList.stream(want, false)
		_p.play()
	gain = move_toward(gain, 1.0 if want != "" else 0.0, dt / (0.35 if want != "" else 1.2))
	_p.volume_db = DB + linear_to_db(maxf(gain, 0.0001))
	if want == "" and gain <= 0.001 and _on_air != "":
		_on_air = ""
		_p.stop()


## Morceau fini : le suivant de la roue, sans passer par « off ».
func _on_finished() -> void:
	if _on_air != Settings.radio:
		return
	_on_air = WHEEL[(index() + 1) % (WHEEL.size() - 1)]
	Settings.radio = _on_air
	_p.stream = MusicList.stream(_on_air, false)
	_p.play()


## Souffle de radio entre deux morceaux (0,3 s), avec un sifflement qui glisse.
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
