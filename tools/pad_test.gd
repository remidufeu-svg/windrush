extends Node
## Banc de la manette (sans carte ni menu, headless, environ une minute, aucune manette branchée) :
##   godot --headless --path . res://tools/pad_test.tscn [-- part=pilotage|chutes|vibrations]
## Simule une manette n° 3 (sticks, gâchettes) en windsurf, windfoil et wingfoil : écoute à la gâchette, freinage,
## barre dosée, sauts sans figure involontaire, hauteur de vol, jibe et virement, niveaux de vibration.

const Pad := preload("res://scripts/core/pad.gd")
const DEV := 3
const DT := 1.0 / 60.0
const KTS := 1.94384

class FakeTerrain:
	func height_fast(_x: float, _z: float) -> float:
		return -20.0
	func slope_at(_x: float, _z: float) -> float:
		return 0.0

class FakeProps:
	var dyn_obstacles := []
	func obstacles_near(_x: float, _z: float) -> Array:
		return []

class FakeMain extends Node:
	var waves: WaveField
	var wind: Wind
	var terrain := FakeTerrain.new()
	var props := FakeProps.new()
	var time_s := 20.0
	func fall_fade(change: Callable) -> void:
		change.call()

## Joueur à la manette : axes lus par le vrai code (Pad), boutons simulés.
class PadIn:
	var pad := DEV
	var btn := {}
	var tap := {}
	var live := true
	func pad_live() -> bool:
		return live
	func strength(a: String) -> float:
		return maxf(float(btn.get(a, 0.0)), Pad.strength(a, pad) if live else 0.0)
	func held(a: String) -> bool:
		return strength(a) > 0.5
	func tapped(a: String) -> bool:
		var r: bool = tap.get(a, false)
		tap[a] = false
		return r

var m: FakeMain
var w: Windsurfer
var fi := PadIn.new()
var _ko := 0
var _falls := 0
var _why := {}

func _axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = DEV
	e.axis = a as JoyAxis
	e.axis_value = v
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _rest() -> void:
	for a in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		_axis(a, 0.0)
	fi.btn.clear()
	fi.tap.clear()

func _check(label: String, ok: bool, txt: String) -> void:
	print("   %s %-26s %s" % ["OK " if ok else "KO ", label, txt])
	if not ok:
		_ko += 1

func _ready() -> void:
	m = FakeMain.new()
	add_child(m)
	Settings.pad_trigger = "directe"
	Settings.pad_vibe = 1.0
	# part=pilotage, part=chutes ou part=vibrations : une seule partie (à lancer en parallèle)
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("part="):
			part = a.trim_prefix("part=")
	if part in ["", "pilotage"]:
		await _device()
		_menu_map()
		for g in ["slalom", "foil", "wing"]:
			_gear(g)
	if part in ["", "chutes"]:
		_full_trigger()
	if part in ["", "vibrations"]:
		_vibes()
	print("RESULTAT ", "OK" if _ko == 0 else "%d échecs" % _ko)
	get_tree().quit(1 if _ko > 0 else 0)

# --- Appareil utilisé, menus --------------------------------------------------------

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	get_tree().root.window_input.emit(e)

func _device() -> void:
	print("APPAREIL")
	var e := InputEventJoypadMotion.new()
	e.device = DEV
	e.axis = JOY_AXIS_TRIGGER_RIGHT
	e.axis_value = 0.1
	get_tree().root.window_input.emit(e)
	_check("stick au repos", not Pad.on, "une manette qui dérive ne prend pas la main")
	e.axis_value = 0.8
	get_tree().root.window_input.emit(e)
	await get_tree().process_frame
	_check("manette reconnue", Pad.on and Pad.dev == DEV, "n° %d" % Pad.dev)
	_check("aide à la manette", UITheme.key_label("border") == "RT" and UITheme.key_label("saut") == "A", "%s, %s" % [UITheme.key_label("border"), UITheme.key_label("saut")])
	_key(KEY_W, true)
	_check("retour au clavier", not Pad.on and UITheme.key_label("border") != "RT", UITheme.key_label("border"))

func _menu_map() -> void:
	for p in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B], ["pause", JOY_BUTTON_START]]:
		var b := InputEventJoypadButton.new()
		b.device = DEV
		b.button_index = p[1]
		b.pressed = true
		_check(p[0], b.is_action_pressed(p[0]), "bouton %d" % p[1])

# --- Pilotage ----------------------------------------------------------------------

func _new(g: String, kts: float, swell := 0.5) -> void:
	if w != null:
		w.free()
	seed(7)
	Settings.wind_kts = kts
	Settings.sail_m2 = 7.8 if kts < 24.0 else 5.8
	Settings.board_model = g if g != "wing" else "wingfoil"
	m.time_s = 20.0
	m.wind = Wind.new()
	m.waves = WaveField.new()
	m.waves.wind = m.wind
	m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), swell)
	w = Windsurfer.new()
	m.add_child(w)
	w.setup(m)
	w.inp = fi
	if g == "wing":
		w.set_wing(true)
	w.notify.connect(func(t: String, _k: String) -> void: _why[t] = int(_why.get(t, 0)) + 1)
	_falls = 0

func _yaw(twa_deg: float) -> float:
	var wd: Vector2 = m.wind.at(w.pos.x, w.pos.z)
	return atan2(-wd.x, -wd.y) + PI + deg_to_rad(twa_deg)

func _start(twa_deg: float) -> void:
	_rest()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(twa_deg)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = signf(twa_deg)
	w.rider.set_fall("", 0.0)

var _was := 0
func _frame() -> void:
	m.time_s += DT
	if w.wing_ctl != null:
		w.wing_ctl.call("_step", DT)
	else:
		w._step(DT)
	w._fly_update(DT)
	w._fall_vib_tick(DT)
	if w.state == Windsurfer.S.FALL and _was != Windsurfer.S.FALL:
		_falls += 1
	_was = w.state

## Tient le cap au stick, comme un joueur : petites corrections dosées.
func _steer_to(twa_deg: float) -> void:
	var e := wrapf(deg_to_rad(twa_deg) - w.twa, -PI, PI)
	var x := clampf(-e * 1.6, -1.0, 1.0)
	_axis(JOY_AXIS_LEFT_X, signf(x) * (0.14 + 0.83 * absf(x)) if absf(x) > 0.02 else 0.0)

func _sail(twa_deg: float, rt: float, secs: float) -> void:
	_axis(JOY_AXIS_TRIGGER_RIGHT, rt)
	for i in int(secs / DT):
		_steer_to(twa_deg)
		if w.planing < 0.5 and i % 40 == 0:
			fi.tap["pomper"] = true
		_frame()

func _gear(g: String) -> void:
	_new(g, 20.0)
	print(g.to_upper(), " 20 nds")
	_start(100.0)
	_sail(100.0, 0.77, 14.0)
	_check("navigue", w.state == Windsurfer.S.SAILING and w.vf * KTS > 12.0, "%.1f nds, écoute %.2f, force %.2f" % [w.vf * KTS, w.sheet, w.force_ratio])
	# course de la gâchette = position de l'écoute
	var got := []
	for rt in [0.3, 0.5, 0.7]:
		_sail(100.0, rt, 1.2)
		got.append(w.sheet)
	_check("écoute dosée", got[0] > 0.15 and got[1] > got[0] + 0.12 and got[2] > got[1] + 0.12, "gâchette 30 / 50 / 70 %% : écoute %.2f / %.2f / %.2f" % got)
	# relâchée : la voile s'ouvre ; gâchette gauche : elle freine
	_sail(100.0, 0.77, 6.0)
	var v0 := w.vf
	_sail(100.0, 0.0, 1.0)
	_check("relâchée", w.sheet < 0.03, "écoute %.2f après 1 s" % w.sheet)
	_sail(100.0, 0.0, 2.0)
	var v_coast := w.vf
	_sail(100.0, 0.77, 10.0)
	var v1 := w.vf
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_sail(100.0, 0.0, 3.0)
	_check("frein", w.vf / maxf(v1, 0.1) < v_coast / maxf(v0, 0.1) and w.brake_k > 0.8, "3 s : %.1f -> %.1f nds (sans frein %.1f -> %.1f)" % [v1 * KTS, w.vf * KTS, v0 * KTS, v_coast * KTS])
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	# barre dosée
	var turn := []
	for x in [0.35, 0.65, 1.0]:
		_start(100.0)
		_sail(100.0, 0.77, 9.0)
		_axis(JOY_AXIS_LEFT_X, -x)
		var mx := 0.0
		for i in 40:
			_frame()
			mx = maxf(mx, absf(w.yaw_rate))
		turn.append(rad_to_deg(mx))
	_check("barre dosée", turn[0] < turn[1] * 0.75 and turn[1] < turn[2] * 0.85, "stick 35 / 65 / 100 %% : %.0f / %.0f / %.0f °/s" % turn)
	# hauteur de vol au stick
	if g != "slalom":
		var hs := []
		for y in [-1.0, 0.0, 1.0]:
			_start(100.0)
			_sail(100.0, 0.77, 14.0)
			_axis(JOY_AXIS_LEFT_Y, y)
			var s := 0.0
			for i in 360:
				_steer_to(100.0)
				_frame()
				if i >= 120:
					s += (w.pos.y - w.water_h) / 240.0
			hs.append(s)
		_check("hauteur de vol", hs[0] < hs[1] - 0.03 and hs[1] < hs[2] - 0.03, "poussé / neutre / tiré : %.2f / %.2f / %.2f m" % hs)
	# saut gâchette tenue : aucune figure involontaire, réception propre
	var bad := 0
	var hmax := 0.0
	var vib := Vector2.ZERO
	for r in 6:
		_start(100.0)
		m.time_s = 20.0 + r * 7.3
		_sail(100.0, 0.77, 12.0)
		_jump()
		var rot := 0.0
		while w.state == Windsurfer.S.AIR:
			rot = maxf(rot, maxf(absf(w.air_rot), absf(w.air_spin)))
			hmax = maxf(hmax, w.max_height)
			_frame()
		if w.state != Windsurfer.S.SAILING or rot > 1.2:
			bad += 1
		for i in 12:
			vib = vib.max(w.haptics.out)
			_frame()
	_check("saut voile bordée", bad == 0 and hmax > 0.5, "6 sauts, %d ratés, %.1f m, réception %.2f / %.2f" % [bad, hmax, vib.x, vib.y])
	# en l'air, stick tiré = backflip, poussé = frontflip
	var rots := []
	for y in [1.0, -1.0]:
		_start(100.0)
		_sail(100.0, 0.77, 12.0)
		_jump()
		_axis(JOY_AXIS_LEFT_X, 0.0)
		_axis(JOY_AXIS_LEFT_Y, y)
		for i in 30:
			if w.state == Windsurfer.S.AIR:
				_frame()
		rots.append(w.wing_ctl.air_p if w.is_wing() else w.air_rot)
	_check("figures au stick", rots[0] > 0.3 and rots[1] < -0.3, "tiré %.1f rad, poussé %.1f rad" % rots)
	# jibe et virement, gâchette tenue tout du long
	for tk in [["jibe", 125.0, -1.0, Windsurfer.S.JIBE], ["virement", 48.0, 1.0, Windsurfer.S.TACK]]:
		_start(100.0)
		_sail(100.0, 0.77, 10.0)
		_sail(tk[1], 0.77, 4.0)
		var s0 := w.side
		_axis(JOY_AXIS_LEFT_X, tk[2])
		fi.tap["manoeuvre"] = true
		_frame()
		var st := w.state
		_axis(JOY_AXIS_LEFT_X, 0.0)
		var n := 0
		while w.state == st and n < 600:
			_frame()
			n += 1
		_check(tk[0], st == int(tk[3]) and w.state == Windsurfer.S.SAILING and w.side != s0, "en %.1f s, %.1f nds en sortie" % [n * DT, w.vf * KTS])

func _jump() -> void:
	fi.btn["saut"] = 1.0
	for i in 40:
		_steer_to(100.0)
		_frame()
	fi.btn.erase("saut")
	_frame()

# --- Gâchette écrasée en permanence (réflexe des jeux de course) ------------------------

func _full_trigger() -> void:
	print("GÂCHETTE À FOND, 60 s à 100° du vent (chutes)")
	for g in ["slalom", "foil", "wing"]:
		var line := ""
		for kts in [14.0, 20.0, 26.0, 32.0]:
			var res := []
			for rt in [0.77, 1.0]:
				_why.clear()
				_new(g, kts)
				_start(100.0)
				var s := 0.0
				_axis(JOY_AXIS_TRIGGER_RIGHT, rt)
				for i in 3600:
					_steer_to(100.0)
					if w.planing < 0.5 and i % 40 == 0:
						fi.tap["pomper"] = true
					_frame()
					s += w.vf * KTS / 3600.0
				res.append("%d chute(s) %.0f nds" % [_falls, s])
			line += "   %d nds : dosée %s, à fond %s" % [kts, res[0], res[1]]
		print("   ", g, line)

# --- Vibrations ------------------------------------------------------------------------

func _vibes() -> void:
	print("VIBRATIONS (moyenne et maximum, moteur fin / moteur grave, 20 s)")
	var tot := {}
	for g in ["slalom", "bernard", "rocket", "wave", "foil", "wing"]:
		for sea in [[14.0, 0.1], [20.0, 0.8], [30.0, 2.5]]:
			_new(g, sea[0], sea[1])
			_start(100.0)
			_sail(100.0, 0.72, 20.0)
			w.global_position = w.pos
			var a := Vector2.ZERO
			var mx := Vector2.ZERO
			var hits := 0
			var on := 0
			var pk := false
			for i in 1200:
				_steer_to(100.0)
				m.time_s += DT
				w.tick(DT)   # avec les visuels : le clapot sous la planche y est calculé
				a += w.haptics.out / 1200.0
				mx = mx.max(w.haptics.out)
				var hi: bool = maxf(w.haptics.out.x, w.haptics.out.y) > 0.1
				on += int(hi)
				hits += int(hi and not pk)
				pk = hi
			tot["%s%d" % [g, int(sea[0])]] = a
			print("   %-7s %2.0f nds, houle %.1f m : moyenne %.2f / %.2f, maximum %.2f / %.2f, %d coups, %d %% du temps, %d chute(s)" % [g, sea[0], sea[1], a.x, a.y, mx.x, mx.y, hits, on / 12, _falls])
			_check("%s %d nds : pas de fond continu" % [g, int(sea[0])], on < 420, "%d %% du temps" % (on / 12))
	_check("mer formée > mer plate", tot["slalom30"].length() > tot["slalom14"].length() * 1.5, "")
	_check("vol plus doux que coque", tot["foil20"].length() <= tot["slalom20"].length(), "")
	fi.live = false
	_start(100.0)
	for i in 30:
		_frame()
	_check("au clavier, rien", Pad.sent == Vector2.ZERO, "%s" % Pad.sent)
	fi.live = true
	Settings.pad_vibe = 0.0
	w.haptics.hit(1.0, 1.0, 0.5)
	for i in 5:
		_frame()
	_check("force à 0, rien", Pad.sent == Vector2.ZERO, "%s" % Pad.sent)
	Settings.pad_vibe = 1.0
