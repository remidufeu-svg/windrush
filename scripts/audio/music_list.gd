class_name MusicList
extends RefCounted
## Morceaux par mode (licence Artlist). À chaque démarrage, un morceau du mode est tiré au
## hasard, jamais deux fois le même de suite. Un fichier absent est ignoré. Les fichiers sont
## coupés sur la mesure : ils partent sur un temps fort et bouclent sans trou.
## start = position de départ (s) pour les morceaux gardés avec leur intro ; db = correction de
## niveau (fichiers calés à -12 LUFS, un peu relevés dans les menus).

const DIR := "res://assets/music/"
const TRACKS := {
	"menu": [
		{"file": "long_line.ogg", "db": 2.0},        # sero - Long Line
		{"file": "feel_better.ogg", "db": 2.0},      # kawauso feat. Whales - feel better
		{"file": "alright.ogg", "db": 2.0},          # kawauso - alright
	],
	"race": [
		{"file": "race_music.ogg"},                  # Ben Fox - Midnight Espresso
		{"file": "feel_better.ogg"},
		{"file": "alright.ogg"},
	],
	"wave": [
		{"file": "wave_music.ogg"},                  # Ziskoe - Shake It
		{"file": "get_down.ogg"},                    # Ziskoe - Get Down
		{"file": "late_night_pie.ogg"},              # Ziskoe - Late Night Pie
		{"file": "long_line.ogg"},
	],
	"storm": [
		{"file": "storm_music.ogg"},                 # OLLiGAN - High End Narcissism
		{"file": "obsessed.ogg"},                    # OLLiGAN - Obsessed
		{"file": "dont_call_me.ogg"},                # Flint - Don't Call Me
	],
	"tide": [
		{"file": "tide_music.ogg"},                  # kawauso - control
	],
}

## Artiste et titre affichés par la radio (scripts/audio/radio.gd).
const TITLES := {
	"long_line.ogg": "sero - Long Line",
	"feel_better.ogg": "kawauso feat. Whales - feel better",
	"alright.ogg": "kawauso - alright",
	"race_music.ogg": "Ben Fox - Midnight Espresso",
	"wave_music.ogg": "Ziskoe - Shake It",
	"get_down.ogg": "Ziskoe - Get Down",
	"late_night_pie.ogg": "Ziskoe - Late Night Pie",
	"storm_music.ogg": "OLLiGAN - High End Narcissism",
	"obsessed.ogg": "OLLiGAN - Obsessed",
	"dont_call_me.ogg": "Flint - Don't Call Me",
	"tide_music.ogg": "kawauso - control",
}

static var _last := {}      # mode -> fichier joué en dernier
static var _cache := {}     # "fichier|boucle" -> AudioStream


## Tire le prochain morceau du mode : {"stream", "start", "db", "file"}, vide si aucun fichier.
static func next(mode: String, loop: bool) -> Dictionary:
	var ok := []
	for tr in TRACKS.get(mode, []):
		if ResourceLoader.exists(DIR + tr["file"]):
			ok.append(tr)
	if ok.size() > 1:
		ok = ok.filter(func(tr: Dictionary) -> bool: return tr["file"] != _last.get(mode, ""))
	if ok.is_empty():
		return {}
	var tr: Dictionary = ok[randi() % ok.size()]
	var st := stream(tr["file"], loop)
	if st == null:
		return {}
	_last[mode] = tr["file"]
	return {"stream": st, "start": float(tr.get("start", 0.0)),
		"db": float(tr.get("db", 0.0)), "file": tr["file"]}


static func title(file: String) -> String:
	return TITLES.get(file, "")


## Une copie par usage : le même fichier boucle dans un mode et s'enchaîne dans les menus.
static func stream(file: String, loop: bool) -> AudioStream:
	var key := "%s|%s" % [file, loop]
	if not _cache.has(key):
		var st := load(DIR + file) as AudioStreamOggVorbis
		if st == null:
			return null
		st = st.duplicate()
		st.loop = loop
		st.loop_offset = 0.0
		_cache[key] = st
	return _cache[key]


## Charge d'avance les morceaux, pour ne pas saccader au départ d'une manche.
static func warm() -> void:
	for mode in TRACKS:
		for tr in TRACKS[mode]:
			if ResourceLoader.exists(DIR + tr["file"]):
				stream(tr["file"], mode != "menu")
				stream(tr["file"], false)   # radio
