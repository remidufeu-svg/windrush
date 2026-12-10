class_name Sfx
extends Node
## Sons du jeu, générés par code (AudioStreamWAV 22 050 Hz, mono, 16 bits).
##
## Inspiré de la synthèse procédurale d'A. Farnell (« Designing Sound ») :
## - vent : bruit blanc filtré passe-bas (grondement < 200 Hz) + bande médium dont la
##   coupure suit les rafales ; vent fort = résonateur étroit qui siffle (700-1400 Hz) ;
## - eau : bruit filtré enveloppé par impulsions (clapot), bruit aigu pour le planing ;
## - éclaboussures : impact grave + bruit dont la coupure descend + gouttelettes
##   (petits « pings » sinusoïdaux qui montent, comme des bulles qui se referment) ;
## - ressac : grondement qui monte, déferlement large bande, puis nappe d'écume aiguë ;
## - goéland : son tonal saturé à contour de hauteur montant puis descendant (« kii-ow ») ;
## - corne : deux anches légèrement désaccordées, saturées, vers 415 Hz.
## Les boucles sont rendues sans couture par fondu enchaîné à puissance constante.
##
## Si res://assets/sounds/<nom>.ogg|.wav|.mp3 existe, il remplace le son généré.

const RATE := 22050
const SOUND_DIR := "res://assets/sounds/"
const LOOPS := ["wind_loop", "wind_strong_loop", "water_slow_loop", "planing_loop",
	"shore_waves_loop", "sail_flutter_loop", "board_whistle_loop"]
const ONESHOTS := ["sail_flap", "splash_small", "splash_big", "wave_break", "gulls", "horn",
	"beep", "land", "catapult", "flip", "planing_on"]
const SHORE_X := [-240.0, -120.0, 0.0, 120.0, 240.0]
const POOL_SIZE := 6

## Génération sur plusieurs cœurs (WorkerThreadPool). Désactivable en cas de souci.
var use_threads := true
## Durée de la dernière génération, en millisecondes (diagnostic).
var gen_ms := 0.0

var main = null
var streams := {}

var _mutex := Mutex.new()
var _gen_names: Array = []
var _amb := {}        # nom -> AudioStreamPlayer (boucles 2D du planchiste)
var _amb_gain := {}   # nom -> gain linéaire lissé
var _amb_base := {"wind_loop": -5.0, "wind_strong_loop": -7.0, "water_slow_loop": -4.0,
	"planing_loop": -8.0, "sail_flutter_loop": -6.0, "board_whistle_loop": -11.0}
var _pool: Array = []
var _pool_i := 0
var _shore: Array = []
var _gulls: Array = []     # [{player, next}]
var _flutter_prev := 0.0
var _flap_cd := 0.0
var _cam := Vector3.ZERO
var _warned := {}
## Variantes générées (grains et bulles tirés autrement) : nom -> Array d'AudioStream.
var variants := {}
const VARIANTS := {"splash_big": 3, "catapult": 3}
const PITCH_VAR := {"splash_big": 0.08, "catapult": 0.08}


# --- API --------------------------------------------------------------------

func setup(m) -> void:
	main = m
	_ensure_bus("Ambiance")
	_ensure_bus("Effets")
	generate_all()
	_build_players()
	_start_loops()


func update(d: Dictionary) -> void:
	var dt := get_process_delta_time()
	if dt <= 0.0 or dt > 0.25:
		dt = 1.0 / 60.0
	var speed: float = d.get("speed_ms", 0.0)
	var planing: float = clampf(d.get("planing", 0.0), 0.0, 1.0)
	var flutter: float = clampf(d.get("flutter", 0.0), 0.0, 1.0)
	var app: float = d.get("app_wind_ms", 0.0)
	var in_air: bool = d.get("in_air", false)
	var on_water: bool = d.get("on_water", true)
	_cam = d.get("cam_pos", _cam)

	var wet := on_water and not in_air
	_amb_set("wind_loop", clampf(0.12 + app / 13.0, 0.12, 1.25),
		clampf(0.82 + app * 0.016, 0.8, 1.3), dt, 3.0)
	_amb_set("wind_strong_loop", smoothstep(6.5, 14.0, app) * 1.1,
		clampf(0.88 + app * 0.01, 0.85, 1.2), dt, 2.0)
	var slow := (1.0 - 0.75 * planing) * clampf(0.35 + speed / 4.0, 0.35, 1.0)
	_amb_set("water_slow_loop", slow if wet else 0.0,
		clampf(0.9 + speed * 0.03, 0.9, 1.2), dt, 20.0 if in_air else 4.0)
	var plane := planing * clampf(speed / 11.0, 0.35, 1.25)
	_amb_set("planing_loop", plane if wet else 0.0,
		clampf(0.8 + speed * 0.025, 0.8, 1.5), dt, 25.0 if in_air else 5.0)
	# sifflement d'aileron continu, façon foil : naît doucement au planing vers 14 nœuds,
	# monte en force et en hauteur avec la vitesse (en l'air il s'éteint en douceur)
	var wh := smoothstep(7.0, 15.0, speed) * smoothstep(0.5, 0.9, planing)
	_amb_set("board_whistle_loop", wh * clampf(0.45 + (speed - 7.0) / 10.0, 0.45, 1.25) if wet else 0.0,
		clampf(0.7 + speed * 0.024, 0.75, 1.5), dt, 1.5 if in_air else 2.5, 0.6)
	_amb_set("sail_flutter_loop", flutter * clampf(app / 8.0, 0.3, 1.2),
		clampf(0.85 + app * 0.02, 0.85, 1.35), dt, 8.0)

	# Claquement franc quand la voile se met brusquement à faseyer.
	_flap_cd -= dt
	if flutter > 0.6 and _flutter_prev <= 0.6 and _flap_cd <= 0.0:
		play("sail_flap", -4.0 + 4.0 * clampf(app / 10.0, 0.0, 1.0))
		_flap_cd = 1.5
	_flutter_prev = flutter

	# Goélands : cris de temps en temps, seulement si la caméra n'est pas trop loin.
	for g in _gulls:
		g.next -= dt
		if g.next <= 0.0:
			g.next = randf_range(5.0, 16.0)
			var pl: AudioStreamPlayer3D = g.player
			if pl.is_inside_tree() and pl.position.distance_to(_cam) < 700.0:
				pl.pitch_scale = randf_range(0.85, 1.2)
				pl.volume_db = randf_range(-6.0, 0.0)
				pl.play()


func play(sound_name: String, volume_db := 0.0) -> void:
	var st: AudioStream = streams.get(sound_name)
	if st == null or _pool.is_empty() or not is_inside_tree():
		if not _warned.has(sound_name):
			_warned[sound_name] = true
			push_warning("Sfx : son inconnu « %s »" % sound_name)
		return
	var p: AudioStreamPlayer = null
	for k in _pool.size():
		var c: AudioStreamPlayer = _pool[(_pool_i + k) % _pool.size()]
		if not c.playing:
			p = c
			break
	if p == null:
		p = _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	var vs: Array = variants.get(sound_name, [])
	if vs.size() > 1:
		st = vs[randi() % vs.size()]
	p.stream = st
	p.volume_db = volume_db
	var pv: float = PITCH_VAR.get(sound_name, 0.07)
	p.pitch_scale = 1.0 if sound_name in ["horn", "beep"] else randf_range(1.0 - pv, 1.0 + pv)
	p.play()


# --- Lecteurs -----------------------------------------------------------------

func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, "Master")


func _build_players() -> void:
	for n in _amb_base:
		if not streams.has(n):
			continue
		var p := AudioStreamPlayer.new()
		p.name = "Amb_" + n
		p.stream = streams[n]
		p.bus = "Ambiance"
		p.volume_db = -80.0
		add_child(p)
		_amb[n] = p
		_amb_gain[n] = 0.0

	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "Fx%d" % i
		p.bus = "Effets"
		add_child(p)
		_pool.append(p)

	var terrain = null
	if main != null:
		terrain = main.get("terrain")

	# Ressac le long de la plage.
	if streams.has("shore_waves_loop"):
		for x in SHORE_X:
			var z := 0.0
			if terrain != null and terrain.has_method("shore_z"):
				z = terrain.shore_z(x)
			var p := AudioStreamPlayer3D.new()
			p.name = "Ressac%d" % int(x)
			p.stream = streams["shore_waves_loop"]
			p.bus = "Ambiance"
			p.unit_size = 22.0
			p.max_distance = 380.0
			p.volume_db = 2.0
			p.pitch_scale = randf_range(0.9, 1.08)
			p.attenuation_filter_cutoff_hz = 4000.0
			p.position = Vector3(x, 0.6, z)   # parent = Node : position = globale
			add_child(p)
			_shore.append(p)

	# Goélands : falaise est et phare.
	if streams.has("gulls"):
		var spots: Array = []
		for x in [330.0, 380.0]:
			var z := -40.0
			if terrain != null and terrain.has_method("shore_z"):
				z = terrain.shore_z(x) - 30.0
			var y := 20.0
			if terrain != null and terrain.has_method("height"):
				y = maxf(terrain.height(x, z), 0.0) + 15.0
			spots.append(Vector3(x, y, z))
		spots.append(Vector3(430.0, 22.0, -720.0))
		for i in spots.size():
			var p := AudioStreamPlayer3D.new()
			p.name = "Goelands%d" % i
			p.stream = streams["gulls"]
			p.bus = "Ambiance"
			p.unit_size = 35.0
			p.max_distance = 650.0
			p.position = spots[i]
			add_child(p)
			_gulls.append({"player": p, "next": randf_range(1.0, 10.0)})


## Lance les boucles à une position aléatoire (dès que le nœud est dans l'arbre).
func _start_loops() -> void:
	if not is_inside_tree():
		if not tree_entered.is_connected(_start_loops):
			tree_entered.connect(_start_loops, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
		return
	for p in _amb.values() + _shore:
		if not p.playing:
			p.play(randf() * _length(p.stream) * 0.9)


func _amb_set(n: String, target: float, pitch: float, dt: float, rate: float, up := 2.5) -> void:
	var p: AudioStreamPlayer = _amb.get(n)
	if p == null:
		return
	var g: float = _amb_gain[n]
	g = move_toward(g, target, rate * dt) if target < g else move_toward(g, target, up * dt)
	_amb_gain[n] = g
	p.volume_db = _amb_base[n] + linear_to_db(maxf(g, 0.0001))
	p.pitch_scale = lerpf(p.pitch_scale, pitch, clampf(dt * 3.0, 0.0, 1.0))


func _length(st: AudioStream) -> float:
	return maxf(st.get_length(), 0.01)


# --- Chargement / génération ------------------------------------------------------

func generate_all() -> void:
	var t0 := Time.get_ticks_usec()
	_gen_names.clear()
	for n in LOOPS + ONESHOTS:
		var f := _load_file(n, n in LOOPS)
		if f != null:
			streams[n] = f
		else:
			_gen_names.append(n)
			for v in range(1, VARIANTS.get(n, 1)):
				_gen_names.append("%s#%d" % [n, v])
	if use_threads and _gen_names.size() > 1:
		var id := WorkerThreadPool.add_group_task(_gen_task, _gen_names.size(), -1, true, "Sfx")
		WorkerThreadPool.wait_for_group_task_completion(id)
	else:
		for i in _gen_names.size():
			_gen_task(i)
	gen_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _load_file(n: String, loop: bool) -> AudioStream:
	for ext in ["ogg", "wav", "mp3"]:
		var path: String = SOUND_DIR + n + "." + ext
		if not FileAccess.file_exists(path):
			continue
		var g := ProjectSettings.globalize_path(path)
		var st: AudioStream = null
		match ext:
			"ogg":
				var o := AudioStreamOggVorbis.load_from_file(g)
				if o != null:
					o.loop = loop
				st = o
			"wav":
				var w := AudioStreamWAV.load_from_file(g)
				if w != null and loop:
					w.loop_mode = AudioStreamWAV.LOOP_FORWARD
					w.loop_begin = 0
					w.loop_end = int(w.get_length() * w.mix_rate)
				st = w
			"mp3":
				var m := AudioStreamMP3.load_from_file(g)
				if m != null:
					m.loop = loop
				st = m
		if st != null:
			return st
	return null


func _gen_task(i: int) -> void:
	var full: String = _gen_names[i]
	var n := full.get_slice("#", 0)
	var r := RandomNumberGenerator.new()
	r.seed = hash(full)
	var st: AudioStreamWAV
	match n:
		"wind_loop": st = _gen_wind(r)
		"wind_strong_loop": st = _gen_wind_strong(r)
		"water_slow_loop": st = _gen_water(r)
		"planing_loop": st = _gen_planing(r)
		"board_whistle_loop": st = _gen_whistle(r)
		"shore_waves_loop": st = _gen_shore(r)
		"sail_flutter_loop": st = _gen_flutter(r)
		"sail_flap": st = _gen_flap(r)
		"splash_small":
			var b := _alloc(0.45)
			_add_splash(b, r, 0.0, 0.45, 0.07, 95.0, 0.6, 10, 1.0)
			st = _finish(b, 0, 0.85)
		"splash_big":
			var b := _alloc(1.35)
			_add_body_splash(b, r, 0.0, 1.0)
			st = _finish(b, 0, 0.9)
		"wave_break": st = _gen_wave_break(r)
		"gulls": st = _gen_gulls(r)
		"horn": st = _gen_horn()
		"beep": st = _gen_beep()
		"land":
			var b := _alloc(0.45)
			_add_splash(b, r, 0.0, 0.45, 0.09, 58.0, 1.6, 8, 1.0)
			st = _finish(b, 0, 0.9)
		"catapult": st = _gen_catapult(r)
		"flip": st = _gen_flip(r)
		"planing_on":
			# déjaugeage : souffle qui monte puis chuintement d'eau qui file sous la carène
			var b := _alloc(1.3)
			_add_whoosh(b, r, 0.0, 1.0, 250.0, 1600.0, 900.0, 0.55)
			_add_whoosh(b, r, 0.25, 1.3, 2200.0, 3800.0, 2600.0, 0.25)
			st = _finish(b, 0, 0.8)
	if st != null:
		_mutex.lock()
		if full == n:
			streams[n] = st
		if VARIANTS.has(n):
			if not variants.has(n):
				variants[n] = []
			variants[n].append(st)
		_mutex.unlock()


# --- Outils DSP -----------------------------------------------------------------------

func _alloc(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	b.fill(0.0)
	return b


## Coefficient d'un filtre passe-bas à un pôle de fréquence de coupure fc.
static func _lpa(fc: float) -> float:
	return 1.0 - exp(-TAU * fc / RATE)


## Coefficient de décroissance exponentielle de constante de temps tau (s).
static func _dec(tau: float) -> float:
	return exp(-1.0 / (tau * RATE))


## Fondu enchaîné de bouclage (xf échantillons en trop à la fin), normalisation, 16 bits.
func _finish(b: PackedFloat32Array, xf: int, peak: float) -> AudioStreamWAV:
	var n := b.size()
	if xf > 0:
		n -= xf
		for i in xf:
			var t := float(i) / xf * PI * 0.5
			b[i] = b[i] * sin(t) + b[n + i] * cos(t)
	var mx := 0.0001
	for i in n:
		var v := absf(b[i])
		if v > mx:
			mx = v
	var g := peak / mx * 32767.0
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(b[i] * g))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if xf > 0:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w


## Claquements de toile : impulsions de bruit à décroissance rapide.
func _add_cracks(b: PackedFloat32Array, r: RandomNumberGenerator, times: PackedFloat32Array,
		amps: PackedFloat32Array, tau: float, gain: float) -> void:
	var n := b.size()
	var dec := _dec(tau)
	var a_hi := _lpa(2600.0)
	var a_lo := _lpa(260.0)
	var a_att := _lpa(400.0)
	var hi := 0.0
	var lo := 0.0
	var es := 0.0
	var ea := 0.0
	var k := 0
	var next := int(times[0] * RATE) if times.size() > 0 else n
	var start := next
	for i in range(start, n):
		if i >= next:
			es += amps[k]
			k += 1
			next = int(times[k] * RATE) if k < times.size() else n + 1
		es *= dec
		ea += a_att * (es - ea)
		if k >= times.size() and es < 0.0003 and ea < 0.0003:
			break
		var x := r.randf() * 2.0 - 1.0
		hi += a_hi * (x - hi)
		lo += a_lo * (x - lo)
		b[i] += gain * ea * ((hi - lo) * 1.6 + lo * 2.5)


## Éclaboussure : impact grave, gerbe de bruit qui s'assombrit, gouttelettes.
func _add_splash(b: PackedFloat32Array, r: RandomNumberGenerator, offset: float, dur: float,
		tau: float, thump_f: float, thump_amp: float, drops: int, gain: float) -> void:
	var n0 := int(offset * RATE)
	var n := mini(int(dur * RATE), b.size() - n0)
	var dec := _dec(tau)
	var dec2 := _dec(tau * 3.5)
	var dec_th := _dec(tau * 0.45)
	var a_hi := _lpa(5000.0)
	var a_lo := _lpa(550.0)
	var a_body := _lpa(180.0)
	var dec_drop := _dec(0.007)
	# Gouttelettes : instants triés, plus denses au début.
	var dt_ := PackedFloat32Array()
	for k in drops:
		var u := r.randf()
		dt_.append((0.05 + 0.85 * u * u) * dur)
	dt_.sort()
	var dk := 0
	var dnext := int(dt_[0] * RATE) if drops > 0 else n + 1
	var dph := 0.0
	var dw := 0.0
	var de := 0.0
	var e := 1.0
	var e2 := 0.15
	var eth := 1.0
	var ea := 0.0
	var ph := 0.0
	var thw := TAU * thump_f / RATE
	var l := 0.0
	var body := 0.0
	var a := a_hi
	var nn := float(n)
	for i in n:
		if (i & 63) == 0:
			a = lerpf(a_hi, a_lo, minf(1.0, i / (nn * 0.55)))
		if i >= dnext:
			var age := float(i) / nn
			de = (0.12 + 0.25 * r.randf()) * (1.0 - 0.7 * age)
			dw = TAU * r.randf_range(1100.0, 3400.0) / RATE
			dk += 1
			dnext = int(dt_[dk] * RATE) if dk < drops else n + 1
		var x := r.randf() * 2.0 - 1.0
		l += a * (x - l)
		body += a_body * (x - body)
		e *= dec
		e2 *= dec2
		eth *= dec_th
		ea += 0.03 * (1.0 - ea)
		ph += thw * (1.0 - 0.25 * (1.0 - eth))
		var s := (l * 1.8 + body * 3.0) * (e + e2) * ea + sin(ph) * eth * ea * thump_amp * 0.35
		if de > 0.002:
			dph += dw
			dw *= 1.00025
			de *= dec_drop
			s += sin(dph) * de
		b[n0 + i] += s * gain


## Balayage de bruit résonant (souffle de la voile qui passe).
func _add_whoosh(b: PackedFloat32Array, r: RandomNumberGenerator, t0: float, t1: float,
		f0: float, f1: float, f2: float, gain: float) -> void:
	var i0 := int(t0 * RATE)
	var i1 := mini(int(t1 * RATE), b.size())
	var span := float(i1 - i0)
	var low := 0.0
	var band := 0.0
	var f := 0.1
	var env := 0.0
	var q := 0.6
	for i in range(i0, i1):
		if ((i - i0) & 31) == 0:
			var u := (i - i0) / span
			var fc := lerpf(f0, f1, u * 2.0) if u < 0.5 else lerpf(f1, f2, u * 2.0 - 1.0)
			f = 2.0 * sin(PI * fc / RATE)
			env = sin(PI * u)
			env *= env
		var x := r.randf() * 2.0 - 1.0
		low += f * band
		var high := x - low - q * band
		band += f * high
		b[i] += band * env * gain


# --- Générateurs -------------------------------------------------------------------------

func _gen_wind(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 5.0
	var xf := int(0.4 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	var w := TAU / dur
	var ph1 := r.randf() * TAU
	var ph2 := r.randf() * TAU
	var a1 := _lpa(160.0)
	var a2 := 0.15
	var l1 := 0.0
	var l2 := 0.0
	var g := 1.0
	for i in n:
		if (i & 63) == 0:
			var t := float(i) / RATE
			g = 0.8 + 0.14 * sin(w * t + ph1) + 0.07 * sin(3.0 * w * t + ph2)
			a2 = _lpa(420.0 + 520.0 * (g - 0.6))
		var x := r.randf() * 2.0 - 1.0
		l1 += a1 * (x - l1)
		l2 += a2 * (x - l2)
		b[i] = (l1 * 1.8 + (l2 - l1) * 0.8) * g
	return _finish(b, xf, 0.8)


func _gen_wind_strong(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 4.4
	var xf := int(0.4 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	var w := TAU / dur
	var ph1 := r.randf() * TAU
	var ph2 := r.randf() * TAU
	var ph3 := r.randf() * TAU
	var a1 := _lpa(240.0)
	var a2 := 0.3
	var l1 := 0.0
	var l2 := 0.0
	var low := 0.0
	var band := 0.0
	var f := 0.2
	var q := 0.035
	var g := 1.0
	var we := 0.5
	for i in n:
		if (i & 31) == 0:
			var t := float(i) / RATE
			g = 0.8 + 0.15 * sin(w * t + ph1) + 0.08 * sin(4.0 * w * t + ph2)
			a2 = _lpa(900.0 + 900.0 * (g - 0.6))
			var fc := 980.0 + 330.0 * sin(2.0 * w * t + ph3) + 110.0 * sin(5.0 * w * t + ph1)
			f = 2.0 * sin(PI * fc / RATE)
			we = 0.5 + 0.5 * sin(w * t + ph2)
			we *= we
		var x := r.randf() * 2.0 - 1.0
		l1 += a1 * (x - l1)
		l2 += a2 * (x - l2)
		low += f * band
		var high := x - low - q * band
		band += f * high
		b[i] = (l1 * 1.4 + (l2 - l1) * 1.0 + (x - l2) * 0.1) * g + band * 0.055 * we
	return _finish(b, xf, 0.8)


func _gen_water(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 4.0
	var xf := int(0.4 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	# Instants des petites claques de l'eau sur la coque.
	var ev := PackedInt32Array()
	var t := 0.08
	while t < dur + 0.4:
		ev.append(int(t * RATE))
		t += r.randf_range(0.28, 0.75)
	var k := 0
	var next := ev[0]
	var dec_s := _dec(0.09)
	var dec_b := _dec(0.045)
	var a_att := _lpa(60.0)
	var a_n := _lpa(750.0)
	var a_r := _lpa(120.0)
	var es := 0.0
	var ea := 0.0
	var eb := 0.0
	var ln := 0.0
	var lr := 0.0
	var ph := 0.0
	var fw := 0.03
	var low := 0.0
	var band := 0.0
	var f := 2.0 * sin(PI * 1500.0 / RATE)
	var gm := 0.5
	var gt := 0.5
	for i in n:
		if i >= next:
			var amp := r.randf_range(0.35, 1.0)
			es += amp
			eb += amp * r.randf_range(0.3, 1.0)
			fw = TAU * r.randf_range(110.0, 190.0) / RATE
			k += 1
			next = ev[k] if k < ev.size() else n + 1
		if (i & 255) == 0:
			gt = r.randf_range(0.1, 1.0)
		gm += 0.002 * (gt - gm)
		es *= dec_s
		ea += a_att * (es - ea)
		eb *= dec_b
		ph += fw
		fw *= 0.99996
		var x := r.randf() * 2.0 - 1.0
		ln += a_n * (x - ln)
		lr += a_r * (x - lr)
		low += f * band
		var high := x - low - 0.35 * band
		band += f * high
		b[i] = ln * ea * 1.6 + sin(ph) * eb * 0.22 + band * gm * 0.06 + lr * 0.6
	return _finish(b, xf, 0.75)


## Sifflement de planche : son tonal (≈ 1,05 kHz et ses harmoniques impaires) qui vibre
## un peu, mêlé d'une bande de bruit étroite, avec des « chants » qui enflent et retombent.
func _gen_whistle(r: RandomNumberGenerator) -> AudioStreamWAV:
	# chant d'aileron façon foil : note pure qui ondule (deux sinus à 1,5 Hz d'écart), une
	# octave très discrète, et un souffle étroit centré sur la note ; boucle de 4 s sans couture
	var dur := 4.0
	var xf := int(0.5 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	var w := TAU / dur
	var f0 := 820.0
	var ph1 := 0.0
	var ph2 := 0.0
	var ph3 := 0.0
	var low := 0.0
	var band := 0.0
	var fq := 2.0 * sin(PI * f0 / RATE)
	var q := 0.015
	var p1 := r.randf() * TAU
	var p2 := r.randf() * TAU
	for i in n:
		var t := float(i) / RATE
		var drift := 1.0 + 0.004 * sin(w * t + p1) + 0.002 * sin(w * 3.0 * t + p2)
		ph1 += TAU * f0 * drift / RATE
		ph2 += TAU * (f0 + 1.5) * drift / RATE
		ph3 += TAU * f0 * 2.003 * drift / RATE
		var tone := 0.5 * (sin(ph1) + sin(ph2)) + 0.12 * sin(ph3)
		var swell := 0.75 + 0.15 * sin(w * t + p2) + 0.1 * sin(w * 2.0 * t + p1)
		var x := r.randf() * 2.0 - 1.0
		low += fq * band
		var high := x - low - q * band
		band += fq * high
		b[i] = (tone * 0.3 + band * 0.035) * swell
	return _finish(b, xf, 0.6)


func _gen_planing(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 3.0
	var xf := int(0.3 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var n := b.size()
	var a5 := _lpa(5500.0)
	var a18 := _lpa(1800.0)
	var a6 := _lpa(500.0)
	var l5 := 0.0
	var l18 := 0.0
	var l6 := 0.0
	var m := 1.0
	var mt := 1.0
	for i in n:
		if (i & 511) == 0:
			mt = r.randf_range(0.7, 1.3)
		m += 0.004 * (mt - m)
		var x := r.randf() * 2.0 - 1.0
		l5 += a5 * (x - l5)
		l18 += a18 * (x - l18)
		l6 += a6 * (x - l6)
		b[i] = ((l5 - l18) * 1.0 + (l18 - l6) * 0.55 + l6 * 0.5) * m
	return _finish(b, xf, 0.8)


func _gen_flutter(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 1.2
	var xf := int(0.15 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	var times := PackedFloat32Array()
	var amps := PackedFloat32Array()
	var t := 0.01
	while t < dur + 0.15:
		times.append(t)
		amps.append(r.randf_range(0.4, 1.0))
		t += 1.0 / r.randf_range(9.0, 14.0)
	_add_cracks(b, r, times, amps, 0.014, 1.0)
	return _finish(b, xf, 0.8)


func _gen_flap(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(0.6)
	_add_cracks(b, r, PackedFloat32Array([0.0, 0.085, 0.18, 0.3, 0.44]),
		PackedFloat32Array([1.0, 0.8, 0.6, 0.4, 0.25]), 0.02, 1.0)
	return _finish(b, 0, 0.9)


## Vague : grondement qui enfle, déferlement, nappe d'écume (cycle de `cycle` s).
func _surf(b: PackedFloat32Array, r: RandomNumberGenerator, cycle: float, brk: float,
		c_tau: float) -> void:
	var n := b.size()
	var a_r := _lpa(260.0)
	var a_h := _lpa(2600.0)
	var a_hi := _lpa(4200.0)
	var a_lo := _lpa(800.0)
	var lr := 0.0
	var lc := 0.0
	var lh := 0.0
	var r_env := 0.0
	var c_env := 0.0
	var f_env := 0.0
	var a_c := a_hi
	var click := 0.0
	var dec_click := _dec(0.0012)
	for i in n:
		if (i & 63) == 0:
			var p := fmod(float(i) / RATE, cycle) / cycle
			if p < brk:
				var u := p / brk
				r_env = 0.15 + 0.6 * u * u
				c_env = 0.0
				f_env = 0.25 * exp(-p * 4.0)
				a_c = a_hi
			else:
				var q := (p - brk) * cycle
				r_env = 0.15 + 0.6 * exp(-q / (c_tau * 1.5))
				c_env = minf(1.0, q / 0.03) * exp(-q / c_tau)
				f_env = 0.5 * sin(PI * minf(1.0, (p - brk) / (1.0 - brk))) + 0.25 * exp(-q * 2.0)
				a_c = lerpf(a_hi, a_lo, minf(1.0, q / (c_tau * 2.0)))
		var x := r.randf() * 2.0 - 1.0
		lr += a_r * (x - lr)
		lc += a_c * (x - lc)
		lh += a_h * (x - lh)
		if r.randf() < 0.0025 * f_env:
			click += r.randf_range(0.3, 1.0)
		click *= dec_click
		b[i] += lr * r_env * 3.0 + lc * c_env * 1.3 + (x - lh) * f_env * 0.3 + x * click * 0.5


func _gen_shore(r: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 6.0
	var xf := int(0.6 * RATE)
	var b := _alloc(dur)
	b.resize(b.size() + xf)
	_surf(b, r, dur, 0.4, 0.7)
	return _finish(b, xf, 0.85)


func _gen_wave_break(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(1.6)
	_surf(b, r, 1.6, 0.16, 0.42)
	# Fondu de sortie pour finir sans coupure.
	var n := b.size()
	var f0 := int(n * 0.8)
	for i in range(f0, n):
		b[i] *= float(n - i) / (n - f0)
	return _finish(b, 0, 0.9)


func _gen_gulls(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(1.75)
	# [début, durée, f départ, f sommet, f fin, amplitude]
	var calls := [
		[0.0, 0.38, 1450.0, 2250.0, 1050.0, 1.0],
		[0.55, 0.11, 1750.0, 1850.0, 1450.0, 0.7],
		[0.72, 0.11, 1700.0, 1800.0, 1400.0, 0.65],
		[0.89, 0.11, 1650.0, 1750.0, 1350.0, 0.6],
		[1.2, 0.42, 1300.0, 2000.0, 950.0, 0.45],
	]
	var a_lp := _lpa(4500.0)
	for c in calls:
		var i0 := int(c[0] * RATE)
		var cn := int(c[1] * RATE)
		var ph := 0.0
		var l := 0.0
		var jit := 1.0 + r.randf_range(-0.05, 0.05)
		for i in cn:
			var u := float(i) / cn
			var f: float = lerpf(c[2], c[3], u / 0.2) if u < 0.2 else lerpf(c[3], c[4], (u - 0.2) / 0.8)
			ph += TAU * f * jit / RATE
			var s := sin(ph)
			var v := tanh(2.6 * s) * 0.8 + 0.35 * (s * s - 0.5)
			v *= 0.75 + 0.25 * sin(TAU * 42.0 * i / RATE)
			v += (r.randf() * 2.0 - 1.0) * 0.12
			var e := sin(PI * pow(u, 0.6))
			l += a_lp * (v - l)
			b[i0 + i] += l * e * c[5]
	return _finish(b, 0, 0.8)


func _gen_horn() -> AudioStreamWAV:
	var b := _alloc(1.25)
	var n := b.size()
	var f := 415.0
	var p1 := 0.0
	var p2 := 0.0
	var l := 0.0
	var a := _lpa(3200.0)
	for i in n:
		var t := float(i) / RATE
		var env := 1.0
		if t < 0.04:
			env = t / 0.04
		elif t > 1.12:
			env = maxf(0.0, (1.22 - t) / 0.1)
		var fm := f * (0.93 + 0.07 * minf(1.0, t / 0.07))
		p1 += TAU * fm / RATE
		p2 += TAU * fm * 1.006 / RATE
		var s := tanh(3.0 * sin(p1)) + 0.7 * tanh(3.0 * sin(p2)) + 0.25 * sin(2.0 * p1)
		l += a * (s - l)
		b[i] = l * env
	return _finish(b, 0, 0.85)


func _gen_beep() -> AudioStreamWAV:
	var b := _alloc(0.16)
	var n := b.size()
	var w := TAU * 1300.0 / RATE
	var ramp := 0.005 * RATE
	for i in n:
		var env := minf(1.0, minf(i / ramp, (n - i) / ramp))
		b[i] = (sin(w * i) + 0.15 * sin(3.0 * w * i)) * env
	return _finish(b, 0, 0.6)


## Catapulte : souffle d'air qui monte, gros plongeon, puis la voile qui gifle l'eau.
func _gen_catapult(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(1.55)
	var t_imp := 0.15
	# Souffle : bruit filtré dont la bande monte (400 -> 1700 Hz) pendant 150 ms.
	var n := int(t_imp * RATE)
	var low := 0.0
	var band := 0.0
	var f := 0.1
	for i in n:
		var u := float(i) / n
		if (i & 31) == 0:
			f = 2.0 * sin(PI * lerpf(400.0, 1700.0, u * u) / RATE)
		var x := r.randf() * 2.0 - 1.0
		low += f * band
		var high := x - low - 0.7 * band
		band += f * high
		b[i] += band * u * u * 2.2
	_add_body_splash(b, r, t_imp, 1.35)
	# Voile qui claque à plat sur l'eau, 100 à 150 ms après le plongeon.
	var i0 := int((t_imp + r.randf_range(0.1, 0.15)) * RATE)
	var m := mini(int(0.25 * RATE), b.size() - i0)
	var dec := _dec(0.035)
	var a_hi := _lpa(6000.0)
	var a_lo := _lpa(300.0)
	var hi := 0.0
	var lo := 0.0
	var e := 0.9
	var ea := 0.0
	for i in m:
		var x := r.randf() * 2.0 - 1.0
		hi += a_hi * (x - hi)
		lo += a_lo * (x - lo)
		e *= dec
		ea += 0.25 * (1.0 - ea)
		b[i0 + i] += (hi * 0.9 + lo * 2.2) * e * ea
	return _finish(b, 0, 0.9)


## Chute d'un corps dans l'eau, en trois temps :
## 1) impact : bruit 150-400 Hz très bref + sinus amorti qui descend de 120 à 60 Hz ;
## 2) « plouf » de la cavité d'air qui se referme : bulle résonante 300 -> 700 Hz ;
## 3) eau qui retombe : bruit 2-8 kHz crépitant (grains aléatoires) + bulles tardives.
## `s` = force (1 = chute normale, > 1 = catapulte).
func _add_body_splash(b: PackedFloat32Array, r: RandomNumberGenerator, offset: float,
		s: float) -> void:
	var n0 := int(offset * RATE)
	var tail := r.randf_range(0.6, 1.2) * (0.85 + 0.15 * s)
	var n := mini(int((tail + 0.05) * RATE), b.size() - n0)
	if n <= 0:
		return
	# 1) Impact.
	var a150 := _lpa(150.0)
	var a400 := _lpa(400.0)
	var dec_imp := _dec(r.randf_range(0.018, 0.028) * s)
	var dec_th := _dec(0.05 * s)
	var th_tau := r.randf_range(0.035, 0.05)
	# 2) Plouf : départ juste après l'impact.
	var pl_t0 := int(r.randf_range(0.025, 0.055) * RATE)
	var pl_len := int(r.randf_range(0.06, 0.12) * RATE)
	var pl_f0 := 300.0 * r.randf_range(0.92, 1.08)
	var pl_f1 := 700.0 * r.randf_range(0.9, 1.1)
	var pl_amp := r.randf_range(0.45, 0.7) * s
	# 3) Eau qui retombe.
	var a2k := _lpa(2000.0)
	var a8k := _lpa(8000.0)
	var a500 := _lpa(500.0)
	var rise := int(0.04 * RATE)
	var tau3 := r.randf_range(0.18, 0.28) * s
	var dec3 := _dec(tau3)
	var fade0 := int(n * 0.75)
	var grain_p := 0.004 * s
	# Bulles tardives : instants triés.
	var nb := r.randi_range(4, 8) + int((s - 1.0) * 6.0)
	var bt := PackedInt32Array()
	for k in nb:
		bt.append(int(r.randf_range(0.15, tail * 0.85) * RATE))
	bt.sort()
	var bk := 0
	var bnext := bt[0] if nb > 0 else n + 1
	var bw := 0.0
	var bph := 0.0
	var be := 0.0
	var bdec := 0.99
	var bstep := 1.0

	var l150 := 0.0
	var l400 := 0.0
	var l2k := 0.0
	var l8k := 0.0
	var l500 := 0.0
	var e_imp := 1.0
	var e_th := 1.0
	var ph := 0.0
	var plph := 0.0
	var e3 := 1.0
	var grain := 0.0
	var gdec := _dec(0.005)
	for i in n:
		var t := float(i) / RATE
		var x := r.randf() * 2.0 - 1.0
		l150 += a150 * (x - l150)
		l400 += a400 * (x - l400)
		l2k += a2k * (x - l2k)
		l8k += a8k * (x - l8k)
		l500 += a500 * (x - l500)
		var att := minf(1.0, i / 60.0)
		# 1) Impact.
		var v := 0.0
		if e_th > 0.002:
			e_imp *= dec_imp
			e_th *= dec_th
			ph += TAU * (60.0 + 60.0 * exp(-t / th_tau)) / RATE
			v += (l400 - l150) * e_imp * 9.0 * s * att + sin(ph) * e_th * 0.85 * s * att
		# 2) Plouf.
		var k2 := i - pl_t0
		if k2 >= 0 and k2 < pl_len:
			var u := float(k2) / pl_len
			plph += TAU * lerpf(pl_f0, pl_f1, 1.0 - (1.0 - u) * (1.0 - u)) / RATE
			v += sin(plph) * pl_amp * minf(1.0, k2 / 40.0) * exp(-u * 4.0)
		# 3) Eau qui retombe, modulée par des grains.
		if r.randf() < grain_p:
			grain += r.randf_range(0.3, 1.0)
		grain *= gdec
		e3 *= dec3
		var env3 := minf(1.0, float(i) / rise) * (e3 + 0.12)
		if i > fade0:
			env3 *= float(n - i) / (n - fade0)
		v += ((l8k - l2k) * 1.4 + (l2k - l500) * 0.35) * env3 * (0.35 + grain) * s
		# Bulles tardives.
		if i >= bnext:
			bw = TAU * r.randf_range(800.0, 1500.0) / RATE
			be = r.randf_range(0.08, 0.2) * (1.0 - t / (tail + 0.05))
			bdec = _dec(r.randf_range(0.02, 0.04) / 3.0)
			bstep = 1.0 + r.randf_range(0.00002, 0.00006)
			bk += 1
			bnext = bt[bk] if bk < nb else n + 1
		if be > 0.001:
			bph += bw
			bw *= bstep
			be *= bdec
			v += sin(bph) * be
		b[n0 + i] += v


func _gen_flip(r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := _alloc(0.5)
	_add_whoosh(b, r, 0.0, 0.42, 300.0, 950.0, 450.0, 0.4)
	_add_cracks(b, r, PackedFloat32Array([0.2, 0.27]), PackedFloat32Array([0.8, 0.4]), 0.015, 0.9)
	return _finish(b, 0, 0.85)
