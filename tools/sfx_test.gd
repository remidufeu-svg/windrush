extends Node
## Test du mix audio : scénario scripté, enregistrement du bus Master dans user://mix_test.wav
## et journal des niveaux par couche.

class FakePlayer:
	extends Node
	var pos := Vector3(0, 0, -900)
	var state := 0
	var side := 1.0
	var sheet := 0.5
	var force_ratio := 0.3
	var spinout_t := 0.0
	var app_wind := Vector3(6, 0, 0)
	var true_wind := Vector3(5, 0, 0)
	var gust := 1.0
	var chatter := 0.0
	var vh := Vector3.ZERO

class FakeChallenge:
	extends Node
	var active := false
	var done := false

class FakeRace:
	extends Node
	var active := false
	var phase := ""

class FakeDisc:
	extends Node
	var id := ""
	var tidebull := FakeChallenge.new()

class FakeMain:
	extends Node
	var disc := FakeDisc.new()
	var race := FakeRace.new()
	var challenge := FakeChallenge.new()
	var terrain: Terrain
	var waves = null
	var weather = null
	var forecast = null
	var menu = null
	var paused := false
	var mode := "menu"
	var player

var m: FakeMain
var pl: FakePlayer
var sfx: Sfx
var rec: AudioEffectRecord
var t := 0.0
var cam: Camera3D
var _ev := {}
var _log_t := 0.0

func _ready() -> void:
	m = FakeMain.new()
	m.terrain = Terrain.new()
	pl = FakePlayer.new()
	m.player = pl
	add_child(m)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	sfx = Sfx.new()
	m.add_child(sfx)
	sfx.setup(m)
	rec = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, rec)
	rec.set_recording_active(true)
	var fx := []
	for k in AudioServer.get_bus_effect_count(0):
		fx.append(AudioServer.get_bus_effect(0, k).get_class())
	print("master fx ", fx)
	for n in ["sail_load", "wind_loop", "wind_strong_loop", "planing_loop"]:
		var vs: Array = sfx.variants.get(n, [sfx.streams.get(n)])
		for k in vs.size():
			if vs[k] is AudioStreamWAV:
				vs[k].save_to_wav("/tmp/gen_%s_%d.wav" % [n, k])
	print("gen_ms ", sfx.gen_ms, " streams ", sfx.streams.size(), " variants ", sfx.variants.keys())

func _once(k: String) -> bool:
	if _ev.has(k):
		return false
	_ev[k] = true
	return true

func _process(dt: float) -> void:
	t += dt
	var speed := 2.0
	var planing := 0.0
	var tw := 5.0
	# 0-8 s : au large, vent faible ; 8-16 : vent fort, planing ; 16-24 : saut, chute, waterstart
	# 24-31 : zone de vagues de bord ; 31-36 : près des rochers (phare) ; 36 : corne
	m.mode = "menu" if t < 4.0 else "free"
	m.paused = t > 2.0 and t < 3.0
	if t < 8.0:
		pl.pos = Vector3(0, 0, -900)
	elif t < 16.0:
		tw = 11.0
		speed = 12.0
		planing = 1.0
		pl.force_ratio = 0.9
		pl.sheet = 0.5 + 0.35 * sin((t - 8.0) * 1.6)
		pl.gust = 1.0 + 0.3 * sin((t - 8.0) * 1.1)
		pl.chatter = 0.1 if fmod(t, 0.9) < 0.05 else 0.0
		if t > 12.0 and _once("jibe"):
			pl.state = Windsurfer.S.JIBE
			pl.side = -1.0
		if t > 13.0:
			pl.state = Windsurfer.S.SAILING
	elif t < 24.0:
		m.disc.id = "freestyle" if t < 21.0 else ""
		tw = 11.0
		speed = 10.0
		if t > 16.0 and _once("air"):
			pl.state = Windsurfer.S.AIR
		if t > 17.2 and _once("land"):
			pl.state = Windsurfer.S.SAILING
			sfx.play("land")
		if t > 19.0 and _once("fall"):
			pl.state = Windsurfer.S.FALL
			sfx.play("catapult")
			sfx.play("sail_flap")
		if t > 19.5 and _once("water"):
			pl.state = Windsurfer.S.WATER
		if t > 22.0 and _once("ws"):
			pl.state = Windsurfer.S.WATERSTART
		if t > 23.5 and _once("go"):
			pl.state = Windsurfer.S.SAILING
			sfx.play("pump")
	elif t < 31.0:
		m.race.active = t < 29.0
		m.race.phase = "racing"
		tw = 7.0
		speed = 6.0
		pl.pos = Vector3(0, 0, -150)
	elif t < 36.0:
		pl.pos = Vector3(420, 0, -690)
		m.challenge.active = true
	else:
		m.challenge.done = true
		# 39-43 s : manche Tide Bull, puis sa fin (fondu de la musique)
		if t > 39.0:
			m.disc.id = "tidebull"
			m.disc.tidebull.done = t > 43.0
		if _once("horn"):
			sfx.play("horn")
			sfx._on_game_message("Saut", "trick")
			print("success playing: ", sfx._success_cd > 0.0)
	pl.true_wind = Vector3(tw, 0, 0)
	pl.app_wind = Vector3(tw, 0, -speed * 0.6)
	cam.global_position = pl.pos + Vector3(0, 2.5, 6)
	sfx.update({"speed_ms": speed, "planing": planing, "flutter": (0.9 if t > 24.0 and t < 28.0 else 0.0),
		"app_wind_ms": pl.app_wind.length(), "in_air": pl.state == Windsurfer.S.AIR,
		"on_water": true, "cam_pos": cam.global_position})
	_log_t -= dt
	if _log_t <= 0.0:
		_log_t = 1.0
		var s := "t=%4.1f " % t
		for n in sfx._amb:
			var g: float = sfx._amb_gain[n]
			if g > 0.02:
				s += "%s:%.2f " % [n.replace("_loop", ""), g]
		if sfx._music:
			s += "| music %.2f cut %d storm %.2f race %.2f wave %.2f tide %.2f %s " % [sfx._music_gain, int(sfx._music_cut), sfx._storm_gain, sfx._race_gain, sfx._wave_gain, sfx._tide_gain, _files()]
		print(s + "| lp %d duck %.1f" % [int(sfx._wind_lp.cutoff_hz if sfx._wind_lp else -1), sfx._duck])
	if sfx._breath_cd > 0.0 and _once("breath_seen_%d" % int(sfx._breath_cd * 0)):
		print("BREATH at t=%.1f cd %.1f" % [t, sfx._breath_cd])
	if t > 47.0:
		rec.set_recording_active(false)
		var w := rec.get_recording()
		if w:
			w.save_to_wav("/tmp/mix_test.wav")
			print("saved")
		get_tree().quit()


## Morceaux en cours de lecture (voir MusicList).
func _files() -> String:
	var out := []
	for p in [sfx._music, sfx._storm, sfx._race_mus, sfx._wave_mus, sfx._tide_mus]:
		if p.playing:
			for key in MusicList._cache:
				if MusicList._cache[key] == p.stream:
					out.append(key)
	return str(out)
