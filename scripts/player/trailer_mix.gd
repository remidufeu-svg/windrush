extends RefCounted
## Bande-son du film (page Trailer) : musique coupée sur la mesure, bruitages et sons du jeu, mélangés hors temps réel.
## L'aperçu joue le même fichier que la vidéo finale. Se calcule dans un fil à part : environ 5 s pour une minute.

const MUS := "res://assets/music/feel_better.ogg"
const DIRS := ["res://assets/sounds/", "res://assets/sfx/", "res://assets/audio/"]

static func sr() -> int:
	return int(AudioServer.get_mix_rate())

static func son(nom: String) -> AudioStream:
	if nom.begins_with("user://") or nom.contains(":/") or nom.begins_with("/"):
		return AudioStreamWAV.load_from_file(nom) if FileAccess.file_exists(nom) else null
	for d in DIRS:
		if ResourceLoader.exists(d + nom):
			return load(d + nom)
	return null

static func rend(s: AudioStream, de: float, n: int) -> PackedVector2Array:
	var pb := s.instantiate_playback()
	pb.start(de)
	return pb.mix_audio(1.0, n)

static func _ajoute(out: PackedVector2Array, a: PackedVector2Array, i0: int, g: float, fondu: int, pb_hz := 0.0) -> void:
	var n := a.size()
	var k := 1.0 - exp(-TAU * pb_hz / sr()) if pb_hz > 0.0 else 1.0
	var l1 := Vector2.ZERO
	var l2 := Vector2.ZERO
	var j0 := maxi(0, -i0)
	var j1 := mini(n, out.size() - i0)
	for j in range(j0, j1):
		var x := a[j]
		if k < 1.0:      # passe-bas, comme entendu de loin
			l1 += (x - l1) * k
			l2 += (l1 - l2) * k
			x = l2
		if j < fondu:
			x *= float(j) / fondu
		if j > n - fondu:
			x *= float(n - j) / fondu
		out[i0 + j] += x * g

## d : {duree (s), bps (s par temps), musique : [{t, n, de, db, pb}], sons : [{t, f, db}], scenes : [{t (s), d (s), wav, db}], mix : {musique, sons, jeu, punch}}
## Renvoie le son du film en 16 bits stéréo.
static func film(d: Dictionary) -> AudioStreamWAV:
	var hz := sr()
	var n := int(float(d.duree) * hz)
	var out := PackedVector2Array()
	out.resize(n)
	var bps := float(d.bps)
	var xf := int(0.008 * hz)
	var mx: Dictionary = d.mix
	var mus: AudioStream = d.stream
	for s: Dictionary in d.musique:
		var i0 := int(float(s.t) * bps * hz)
		var m := int(float(s.n) * bps * hz) + xf
		_ajoute(out, rend(mus, float(s.de), m), i0, db_to_linear(float(s.get("db", 0.0)) + float(mx.musique)), xf, float(s.get("pb", 0.0)))
	_punch(out, float(mx.punch), hz)
	for s: Dictionary in d.sons:
		var st: AudioStream = d.fichiers.get(str(s.f))
		if st != null:
			_ajoute(out, rend(st, 0.0, int(maxf(st.get_length(), 0.1) * hz)), int(float(s.t) * bps * hz), db_to_linear(float(s.get("db", 0.0)) + float(mx.sons)), 64)
	for s: Dictionary in d.get("scenes", []):
		var st := son(str(s.wav))
		if st != null:
			_ajoute(out, rend(st, 0.0, int(float(s.d) * hz) + xf), int(float(s.t) * hz), db_to_linear(float(s.get("db", 0.0)) + float(mx.jeu)), xf)
	# plafond doux à -1 dB
	var pcm := PackedByteArray()
	pcm.resize(n * 4)
	for i in n:
		var v := out[i]
		var p := maxf(absf(v.x), absf(v.y))
		if p > 0.7:
			v *= (0.7 + 0.19 * (1.0 - exp(-(p - 0.7) / 0.19))) / p
		pcm.encode_s16(i * 4, int(v.x * 32767.0))
		pcm.encode_s16(i * 4 + 2, int(v.y * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = hz
	w.data = pcm
	return w

## Compression de la musique : p = 0 rien, 1 très serré. Gain calculé par blocs de 64, interpolé.
static func _punch(a: PackedVector2Array, p: float, hz: int) -> void:
	if p <= 0.01:
		return
	var seuil := lerpf(-10.0, -22.0, p)
	var k := lerpf(0.3, 0.75, p)          # part du dépassement retirée
	var plus := -seuil * k * 0.42         # volume rendu
	var at := 1.0 - exp(-64.0 / (0.006 * hz))
	var re := 1.0 - exp(-64.0 / (0.11 * hz))
	var env := 0.0
	var g := 1.0
	@warning_ignore("integer_division")
	for b in a.size() / 64:
		var i0 := b * 64
		var m := 0.0
		for j in range(i0, i0 + 64, 4):
			m = maxf(m, a[j].length_squared())
		m = sqrt(m * 0.5)
		env += (m - env) * (at if m > env else re)
		# un passage presque muet reste muet : rien n'est remonté sous -24 dB
		var e := linear_to_db(maxf(env, 1e-5))
		var g1 := db_to_linear(plus * smoothstep(-30.0, -18.0, e) - maxf(e - seuil, 0.0) * k)
		var dg := (g1 - g) / 64.0
		for j in range(i0, i0 + 64):
			g += dg
			a[j] *= g
