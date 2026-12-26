extends Node3D
## Banc de l'eau repoussée par les ferries et les zodiacs, sans charger la carte : mer réelle, bateau réel, ligne droite.
##   godot --headless --fixed-fps 60 --path . res://tools/boat_wake_test.tscn -- bateau=zodiac            -> mesures
##   xvfb-run godot --fixed-fps 30 --path . --resolution 960x540 res://tools/boat_wake_test.tscn -- bateau=ferry shots=<dossier>
## Options : bateau=ferry|zodiac, vue=devant|cote|travers|dessus|drone|loin, n=<images>, pas=<s>, t0=<s avant la première image>, vent=<m/s>

class FakePlayer:
	var pos := Vector3(400, 0, 0)
	var vh := Vector3.ZERO
	var yaw := 0.0

class FakeProps:
	var obstacles: Array = []
	var dyn_obstacles: Array = []

class FakeMain extends Node3D:
	var mode := "free"
	var player := FakePlayer.new()
	var props := FakeProps.new()
	var paused := false
	var time_s := 100.0
	var terrain: Terrain
	var waves: WaveField
	var wind: Wind
	var ocean: Ocean

const Ferries := preload("res://scripts/world/ferry_fleet.gd")
const BoatWake := preload("res://scripts/world/boat_wake.gd")
const Spray := preload("res://scripts/player/spray_fx.gd")
var o := {"bateau": "ferry", "vue": "devant", "n": "3", "pas": "0.4", "t0": "", "vent": "8", "shots": ""}
var m: FakeMain
var fl: Node3D
var boat: RefCounted
var cam: Camera3D
var _t := 0.0
var _shot := 0
var _hits := 0
var _was_down := false
var _ms: Array[float] = []   # durée réelle des images dessinées
var _us := 0
var _nose: Array[float] = []

func _ready() -> void:
	seed(1)
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		o[kv[0]] = kv[1]
	var ferry: bool = o.bateau == "ferry"
	if o.t0 == "":
		o.t0 = "22" if ferry else "8"
	m = FakeMain.new()
	add_child(m)
	m.terrain = Terrain.new()
	m.terrain.depth_img = Image.create(2, 2, false, Image.FORMAT_RGBAF)
	m.terrain.depth_img.fill(Color(-30.0, -1000.0, 0.0, 1.5708))
	m.terrain.depth_tex = ImageTexture.create_from_image(m.terrain.depth_img)
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.terrain = m.terrain
	m.waves.rebuild(Settings.wind_to_dir(), float(o.vent), 0.5)
	m.ocean = Ocean.new()
	m.add_child(m.ocean)
	m.ocean.setup(m.waves, m.terrain, m.wind)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_SKY
	we.environment.sky = Sky.new()
	we.environment.sky.sky_material = ProceduralSkyMaterial.new()
	we.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	m.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 40, 0)
	m.add_child(sun)
	cam = Camera3D.new()
	cam.far = 3000.0
	m.add_child(cam)
	cam.current = true
	if ferry:
		fl = Ferries.new()
		m.add_child(fl)
		fl.main = m
		fl._fx = Spray.new()
		fl.add_child(fl._fx)
		boat = fl._make(0)
		fl.ferries.append(boat)
		fl._on = true
	else:
		fl = ZodiacFleet.new()
		m.add_child(fl)
		fl.setup(m)
		fl._enabled = false
		boat = fl.spawn_at(Vector2.ZERO, 0.0)
		boat.wp = Vector2(0, -9000)
		boat.has_wp = true
	_view()

func _process(dt: float) -> void:
	_t += dt
	var us := Time.get_ticks_usec()
	if RenderingServer.render_loop_enabled and _us > 0:
		_ms.append((us - _us) / 1000.0)
	_us = us
	# rien n'est dessiné avant les 1,3 s qui précèdent la première image (durée de vie des embruns) ; demande --fixed-fps
	RenderingServer.render_loop_enabled = o.shots != "" and _t > float(o.t0) - 1.3
	m.time_s += dt
	if o.bateau == "ferry":
		boat.p += boat.fwd() * boat.spd * dt
		fl._frame += 1
		fl._float(boat, Vector2(cam.position.x, cam.position.z), dt)
		fl._wake(boat)
		fl._spray(boat, cam, dt)
		BoatWake.push(m.ocean.mat)
	else:
		m.player.pos = Vector3(boat.p.x + 80.0, 0, boat.p.y)
		if _t > 4.0:
			_nose.append(rad_to_deg(boat.th))
	Spray.sync_env(m.ocean, dt)
	_view()
	m.ocean.tick(cam.global_position, m.time_s, Vector3(0.4, 0.6, 0.5))
	if o.shots == "":
		if _t > float(o.t0):
			_measure()
	elif _t > float(o.t0) + _shot * float(o.pas):
		_shot += 1
		_snap("%s_%s_%d" % [o.bateau, o.vue, _shot], _shot >= int(o.n))

func _view() -> void:
	var c := Vector3(boat.p.x, 0, boat.p.y)
	var s := 1.0 if o.bateau == "ferry" else 0.16
	match o.vue:
		"devant":
			cam.fov = 60.0
			cam.look_at_from_position(c + Vector3(26, 8.5, -62) * s + Vector3(0, 0.8, 0), c + Vector3(0, -2.0, -20) * s)
		"cote":
			cam.fov = 60.0
			cam.look_at_from_position(c + Vector3(44, 6, -14) * s + Vector3(0, 0.5, 0), c + Vector3(0, 0.5, -9) * s)
		"travers":     # à hauteur de planchiste, face à la vague qu'il va sauter
			cam.fov = 70.0
			if s == 1.0:
				cam.look_at_from_position(c + Vector3(36, 3.4, 40), c + Vector3(8, 1.0, 12))
			else:
				cam.look_at_from_position(c + Vector3(11, 2.2, 12), c + Vector3(1, 0.4, 5))
		"dessus":
			cam.fov = 60.0
			cam.look_at_from_position(c + Vector3(45, 60, 50) * s * (1.0 if s == 1.0 else 2.0), c + Vector3(0, 0, 35) * s * (1.0 if s == 1.0 else 2.0))
		"drone":       # tout le sillage, d'en haut
			cam.fov = 60.0
			cam.look_at_from_position(c + Vector3(30, 75, -45) * (1.0 if s == 1.0 else 0.4), c + Vector3(0, 0, 48) * (1.0 if s == 1.0 else 0.4))
		"loin":
			cam.fov = 60.0
			cam.look_at_from_position(c + Vector3(150, 5, 60) * (1.0 if s == 1.0 else 0.5), c)

## Relief laissé derrière le bateau, mer nue déduite : coupe en travers de la route à plusieurs distances.
func _measure() -> void:
	set_process(false)
	var ferry: bool = o.bateau == "ferry"
	var now := m.time_s
	var full: Array = []
	var ds: Array = [-24.0, -10.0, 10.0, 30.0, 60.0, 100.0] if ferry else [-3.0, 0.0, 6.0, 12.0, 20.0, 35.0]
	for d: float in ds:
		var row := PackedFloat32Array()
		for i in 401:
			row.append(m.waves.sample(boat.p.x + (i - 200) * 0.2, boat.p.y + d, now).x)
		full.append(row)
	BoatWake.clear_all()
	for k in ds.size():
		var hi := -9.0
		var lo := 9.0
		var at := 0.0
		var sl := 0.0
		var prev := 0.0
		for i in 401:
			var h: float = full[k][i] - m.waves.sample(boat.p.x + (i - 200) * 0.2, boat.p.y + ds[k], now).x
			if h > hi:
				hi = h
				at = absf((i - 200) * 0.2)
			lo = minf(lo, h)
			if i > 0:
				sl = maxf(sl, absf(h - prev) / 0.2)
			prev = h
		print("%s %+.0f m : crête %.2f m à %.1f m de l'axe, creux %.2f m, pente maxi %.0f %%" % [o.bateau, ds[k], hi, at, lo, sl * 100.0])
	if not _nose.is_empty():
		var lo := 99.0
		var hi := -99.0
		var peaks := 0
		for i in range(1, _nose.size() - 1):
			lo = minf(lo, _nose[i])
			hi = maxf(hi, _nose[i])
			if _nose[i] < _nose[i - 1] and _nose[i] <= _nose[i + 1]:
				peaks += 1
		print("nez : %.1f à %.1f degrés, %.1f chocs par seconde" % [lo, hi, peaks / (_nose.size() / 60.0)])
	get_tree().quit()

func _snap(tag: String, last: bool) -> void:
	DirAccess.make_dir_recursive_absolute(o.shots)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(o.shots.path_join(tag + ".png"))
	if last:
		_ms.sort()
		print("durée médiane d'une image : %.0f ms" % _ms[_ms.size() / 2])
		get_tree().quit()
