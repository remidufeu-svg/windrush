extends Node
## Sons des chocs, sans carte (quelques secondes) :
##   godot --headless --audio-driver Dummy --path . res://tools/rock_sound_test.tscn
## Lance la planche contre un rocher, une côte rocheuse, du sable, un bateau, ou la fait tomber à l'eau,
## et vérifie les sons joués : jamais d'éclaboussure contre la roche, jamais de roche ailleurs.
## option après « -- » : wav (enregistre le mix de chaque cas dans user://rock_<cas>.wav, en temps réel)

class FakeTerrain:
	var h := -20.0
	var slope := 0.0
	func height_fast(_x: float, z: float) -> float:
		return h if z < -8.0 else -20.0
	func slope_at(_x: float, _z: float) -> float:
		return slope

class FakeProps:
	var dyn_obstacles := []
	var obs := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return obs

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var terrain = FakeTerrain.new()
	var props = FakeProps.new()
	var player: Windsurfer
	var sfx: Sfx
	var time_s := 20.0
	func fall_fade(change: Callable) -> void:
		change.call()

const DT := 1.0 / 60.0
## nom, vitesse (m/s), hauteur du sol, pente, obstacle (message), roche attendue
const CASES := [
	["rocher_plein_pot", 12.0, -20.0, 0.0, "Dans les rochers !", true],
	["rocher_moyen", 7.0, -20.0, 0.0, "Dans les rochers !", true],
	["rocher_touche", 3.0, -20.0, 0.0, "Dans les rochers !", true],
	["cote_rocheuse", 9.0, 0.6, 0.6, "", true],
	["cote_rocheuse_lent", 4.0, 0.6, 0.6, "", true],
	["plage", 9.0, -0.1, 0.05, "", false],
	["bateau", 9.0, -20.0, 0.0, "Dans un bateau !", false],
	["chute_eau", 9.0, -20.0, 0.0, "", false],
]
const WATER := ["splash_big", "catapult", "land", "land_soft", "land_mid", "land_hard"]
const ROCK := ["rock_crash", "rock_hit"]

var m: FakeMain
var w: Windsurfer
var sfx: Sfx
var heard: Array = []
var _ko := 0

func _ready() -> void:
	var wav := OS.get_cmdline_user_args().has("wav")
	seed(7)
	m = FakeMain.new()
	add_child(m)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), 0.1)
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	m.player = w
	sfx = Sfx.new()
	sfx.main = m
	m.sfx = sfx
	add_child(sfx)
	sfx.generate_all()
	for n in ROCK + ["body_hit_sand", "body_hit_rock", "body_hit_wood", "bone_break"]:
		if sfx.variants.get(n, []).size() < 3:
			_ko += 1
			print("KO : variantes de %s manquantes" % n)
	if wav:
		sfx._ensure_bus("Ambiance")
		sfx._ensure_bus("Effets")
		sfx._master_chain()
		sfx._build_players()
		var cam := Camera3D.new()
		add_child(cam)
		cam.position = Vector3(0.0, 2.2, -2.0)
		cam.current = true
	w.sound.connect(func(s: String) -> void:
		var r := w.rock_sound(s)
		if r != "":
			heard.append(r)
			if wav:
				sfx.play(r))
	for c in CASES:
		await _run(c, wav)
	w.set_wing(true)
	for rocky: bool in [true, false]:
		w.respawn({"pos": Vector3(0.0, 0.0, -10.0), "yaw": 0.0})
		w.state = Windsurfer.S.SAILING
		m.terrain.h = -0.3 if rocky else -20.0
		m.terrain.slope = 0.6 if rocky else 0.0
		m.props.obs = []
		heard.clear()
		w.wing_ctl.call("_crash", "", "test")
		_check("wing_rochers" if rocky else "wing_eau", rocky)
	for c: Array in [["wing_rocher_large", 12.0, -20.0, 0.0, "Dans les rochers !", true], ["wing_bateau", 9.0, -20.0, 0.0, "Dans un bateau !", false]]:
		w._fall_reset()   # corps de la chute précédente
		await _run(c, wav)
	print("RESULTAT ", "OK" if _ko == 0 else "%d KO" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

func _run(c: Array, wav: bool) -> void:
	w.respawn({"pos": Vector3.ZERO, "yaw": 0.0})
	w._dead = false
	w._crash_t = -1.0
	w.state = Windsurfer.S.SAILING
	m.terrain.h = c[2]
	m.terrain.slope = c[3]
	m.props.obs = [] if c[4] == "" else [[Vector2(0.0, -10.0), Vector2(0.01, -10.0), 1.5, 3.0, c[4]]]
	heard.clear()
	var rec: AudioEffectRecord = null
	if wav:
		rec = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, rec)
		rec.set_recording_active(true)
	var hit := false
	for i in 300:
		if not hit:
			if c[0] == "chute_eau":
				if i == 30:
					w._fall("catapult", "test")
			else:
				w.pos.x = 0.0
				w.yaw = 0.0
				w.vf = c[1]
				w.vh = Vector3(0.0, 0.0, -float(c[1]))
			hit = not heard.is_empty()
		m.time_s += DT
		w._step(DT)
		if w.is_inside_tree():
			w._update_visuals(DT)
		if wav:
			await get_tree().create_timer(DT).timeout
		if w.state == Windsurfer.S.WATER:
			break
	if rec != null:
		await get_tree().create_timer(1.5).timeout
		rec.set_recording_active(false)
		rec.get_recording().save_to_wav("user://rock_%s.wav" % c[0])
		AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	_check(c[0], c[5])

func _check(nm: String, want_rock: bool) -> void:
	var rock := heard.any(func(s): return s in ROCK)
	var water := heard.any(func(s): return s in WATER)
	var ok: bool = (rock and not water) if want_rock else (water and not rock)
	if not ok:
		_ko += 1
	print("%s %-20s %s" % ["ok" if ok else "KO", nm, heard])
