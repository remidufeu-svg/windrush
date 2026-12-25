extends Node
## Banc du mode WINGFOIL (conteneur) : godot --path . res://tools/wing_bench.tscn -- meteo=4 [shots=dir] [seq=all|jibe|tack]
## Pilote automatique simple : borde, pompe jusqu'au décollage, vole, jibe puis virement en vol.
var main: Node
var _go := false
var _t := 0.0
var _phase := "start"
var _pt := 0.0
var _lvl := 4
var _shots := ""
var _seq := "all"
var _every := 0.5
var _ji := 0
var _fig_from := 0
var _fig_to := 99
var _jt := 0.0
var _jstate := "run"
# [id, touches tenues au 1er appui, cap twa voulu (0 = garder)]
const FIGS := [["fly360", [], 0.0], ["duck_jibe", ["border"], 120.0], ["duck_tack", ["border"], 55.0],
	["jibe_toe", ["deborder"], 120.0], ["feet", [], 0.0], ["tack_toe", ["deborder"], 55.0], ["feet", [], 0.0],
	["wing360", ["gauche"], 100.0], ["nohands360", ["harnais"], 100.0], ["handle_pass", ["manoeuvre"], 100.0],
	["back360", ["harnais", "border"], 100.0], ["jibe_switch", ["harnais", "deborder"], 120.0], ["feet", [], 0.0],
	["flaka", ["harnais", "gauche"], 100.0]]
var _fstate := "run"
const JUMPS := ["petit", "grab", "backflip", "frontflip", "spin", "backloop", "frontloop"]
var _cam: Camera3D
var _log_t := 0.0
var _shot_t := 0.0
var _n := 0
var _stats := {}
var _p0 := Vector3.ZERO

class FakeIn:
	var s := {}
	var tap := {}
	var pad := 0
	func strength(a: String) -> float:
		return float(s.get(a, 0.0))
	func held(a: String) -> bool:
		return float(s.get(a, 0.0)) > 0.5
	func tapped(a: String) -> bool:
		if tap.get(a, false):
			tap[a] = false
			return true
		return false
var inp := FakeIn.new()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("meteo="):
			_lvl = int(a.substr(6))
		if a.begins_with("shots="):
			_shots = a.substr(6)
		if a.begins_with("every="):
			_every = float(a.substr(6))
		if a.begins_with("seq="):
			_seq = a.substr(4)
		if a.begins_with("from="):
			_fig_from = int(a.substr(5))
		if a.begins_with("to="):
			_fig_to = int(a.substr(3))
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _yaw_for(twa_deg: float) -> float:
	var pl: Windsurfer = main.player
	var w: Vector2 = main.wind.at(pl.pos.x, pl.pos.z)
	var from_t := -Vector3(w.x, 0, w.y).normalized()
	var best := 0.0
	var be := 1e9
	for i in 720:
		var y := float(i) * TAU / 720.0
		var fwd := Vector3(-sin(y), 0, -cos(y))
		var right := Vector3(cos(y), 0, -sin(y))
		var t := rad_to_deg(atan2(from_t.dot(right), from_t.dot(fwd)))
		if absf(t - twa_deg) < be:
			be = absf(t - twa_deg)
			best = y
	return best

func _key(a: String, v: float) -> void:
	inp.s[a] = v

func _tap(a: String) -> void:
	inp.tap[a] = true

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	var pl: Windsurfer = main.player
	if not _go:
		main.start_wing(_lvl)
		pl.inp = inp
		pl.notify.connect(func(t: String, k: String) -> void: print("   MSG [", k, "] ", t))
		main.crowd.stop()
		_go = true
		pl.yaw = _yaw_for(100.0)
		pl.respawn({"pos": pl.pos, "yaw": pl.yaw})
		_p0 = pl.pos
		if _shots != "":
			_cam = Camera3D.new()
			_cam.fov = 50.0
			add_child(_cam)
			_cam.current = true
		print("WING m2=", pl.area, " vent=", snappedf(Settings.wind_ms() * 1.94384, 0.1), " nds  kg=", pl._rider_kg())
		return
	_t += delta
	_pt += delta
	if _t < 4.0 and main.menu.visible:
		main.menu.hide_all()
		main.hud.visible = true
	# le pilote ne regarde pas la carte : ramené au départ avant de toucher le fond
	if pl.state == Windsurfer.S.SAILING and main.terrain.height_fast(pl.pos.x, pl.pos.z) > -3.0:
		pl.pos = Vector3(_p0.x, pl.pos.y, _p0.z)
	var wc: Object = pl.wing_ctl
	var pr: Dictionary = wc.call("prompt")
	var pid := str(pr.get("id", ""))
	# pilote
	for k in ["border", "deborder", "abattre", "lofer"]:
		_key(k, 0.0)
	var st := pl.state
	match _phase:
		"start":
			_key("border", 1.0)
			if pl.sheet > 0.8 and fmod(_pt, 0.55) < delta:
				_tap("pomper")
			if wc.get("fly"):
				_stats["takeoff_t"] = snappedf(_pt, 0.1)
				_phase = "cruise"
				_pt = 0.0
			elif _pt > 25.0:
				_stats["takeoff"] = "non"
				_phase = "end"
		"cruise":
			_cruise(pl, wc, pid)
			if _seq == "fig" and _pt > 6.0:
				_phase = "fig"
				_pt = 0.0
				_ji = _fig_from
			elif _seq == "jump" and _pt > 6.0:
				_phase = "jump"
				_pt = 0.0
				_ji = 0
			elif _pt > 7.0 and pl.state == Windsurfer.S.SAILING and _seq != "jump":
				if _seq == "tack":
					pl.yaw = _yaw_for(pl.side * 48.0)
				_phase = "man1"
				_pt = 0.0
				_tap("manoeuvre")
		"man1", "man2":
			if pid == "jibe_race" and bool(pr.get("urgent", false)):
				_tap("manoeuvre")
			if st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK:
				_key("border", 0.0)
			else:
				_cruise(pl, wc, pid)
			if _pt > 0.5 and st == Windsurfer.S.SAILING:
				_stats[_phase] = "ok vol=%s v=%.1f nds" % [wc.get("fly"), pl.vh.length() * 1.94384]
				if _phase == "man1" and _seq == "all":
					_phase = "cruise2"
				else:
					_phase = "end"
				_pt = 0.0
			elif st == Windsurfer.S.FALL or st == Windsurfer.S.WATER:
				_stats[_phase] = "chute"
				_phase = "end"
				_pt = 0.0
		"cruise2":
			_cruise(pl, wc, pid)
			if not wc.get("fly"):
				_key("border", 1.0)
				if fmod(_pt, 0.55) < delta:
					_tap("pomper")
			if _pt > 8.0 and wc.get("fly"):
				pl.yaw_rate = 0.0
				pl.yaw = _yaw_for(pl.side * 48.0)
				_phase = "man2"
				_pt = 0.0
				_tap("manoeuvre")
		"jump":
			_jump(pl, wc, pid, delta)
		"fig":
			_fig(pl, wc, pid, delta)
		"end":
			if _pt > 2.0:
				print("RESULTATS ", _stats)
				get_tree().quit()
	_log_t += delta
	if _log_t > 0.5:
		_log_t = 0.0
		print("%5.1f %-7s st=%d vol=%s v=%4.1f nds h=%.2f sheet=%.2f pwr=%.2f lift=%.2f twa=%4.0f side=%d %s" % [_t, _phase, st, wc.get("fly"), pl.vh.length() * 1.94384, float(wc.get("h")), pl.sheet, float(wc.get("pwr")), pl.foil_lift, rad_to_deg(pl.twa), int(pl.side), pid])
	if _cam != null:
		var fwd := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		var rgt := Vector3(cos(pl.yaw), 0, -sin(pl.yaw)) * pl.side
		# tour complet autour du rider pendant le banc (vidéo)
		var az := deg_to_rad(30.0 + _t * 13.0)
		var dir := (-fwd * cos(az) + rgt * sin(az)).normalized()
		var cp := pl.pos + dir * 7.0 + Vector3(0, 2.0, 0)
		_cam.look_at_from_position(cp, pl.pos + Vector3(0, 1.1, 0))
		_shot_t += delta
		if _shot_t > _every - 0.001:
			_shot_t = 0.0
			_n += 1
			var img := get_viewport().get_texture().get_image()
			img.save_jpg("%s/f%04d.jpg" % [_shots, _n], 0.88)

func _cruise(pl: Windsurfer, wc: Object, pid: String) -> void:
	# cap tenu vers le travers
	var e := deg_to_rad(100.0) - absf(pl.twa)
	_key("abattre", clampf(e * 2.0, 0.0, 1.0))
	_key("lofer", clampf(-e * 2.0, 0.0, 1.0))
	if pid == "foil_hi" or pl.over_t > 0.2:
		_key("deborder", 1.0)
	elif pl.sheet < 0.62:
		_key("border", 1.0)
	elif wc.get("fly") and float(wc.get("h")) > 0.55:
		_key("deborder", 0.6)

func _jump(pl: Windsurfer, wc: Object, pid: String, delta: float) -> void:
	for k in ["gauche", "droite", "harnais", "manoeuvre", "saut"]:
		_key(k, 0.0)
	_jt += delta
	var trick: String = JUMPS[_ji] if _ji < JUMPS.size() else ""
	match _jstate:
		"run":
			_cruise(pl, wc, pid)
			if pl.state == Windsurfer.S.WATER:
				_key("border", 1.0)
			if pl.state == Windsurfer.S.SAILING and not wc.get("fly"):
				_key("border", 1.0)
				if fmod(_jt, 0.55) < delta:
					_tap("pomper")
			if _jt > 1.5 and wc.get("fly") and pl.state == Windsurfer.S.SAILING and pl.vh.length() > 6.0:
				if trick == "":
					_phase = "end"
					_pt = 0.0
					return
				_jstate = "charge"
				_jt = 0.0
		"charge":
			_key("saut", 1.0)
			if float(wc.get("charge")) >= 0.9:
				_key("saut", 0.0)
				_jstate = "air"
				_jt = 0.0
		"air":
			var p := absf(float(wc.get("air_p")))
			var r := absf(float(wc.get("air_r")))
			var sp := absf(float(wc.get("air_s")))
			match trick:
				"grab":
					_key("manoeuvre", 1.0 if _jt < 0.9 else 0.0)
				"backflip":
					if p < TAU - 0.45: _key("border", 1.0)
				"frontflip":
					if p < TAU - 0.45: _key("deborder", 1.0)
				"spin":
					if sp < TAU - 0.5: _key("gauche", 1.0)
				"backloop":
					if r < TAU - 0.45:
						_key("harnais", 1.0)
						_key("border", 1.0)
				"frontloop":
					if r < TAU - 0.45:
						_key("harnais", 1.0)
						_key("deborder", 1.0)
			if pl.state != Windsurfer.S.AIR and _jt > 0.2:
				_stats[trick] = "%s h=%.1f t=%.1f vol=%s st=%d err=%.2f/%.2f/%.2f" % [pl.state != Windsurfer.S.FALL, pl.max_height, float(wc.get("air_t")), wc.get("fly"), pl.state, float(wc.get("air_p")), float(wc.get("air_r")), float(wc.get("air_s"))]
				print("SAUT ", trick, " -> ", _stats[trick])
				_ji += 1
				_jstate = "run"
				_jt = 0.0

func _fig(pl: Windsurfer, wc: Object, pid: String, delta: float) -> void:
	for k in ["gauche", "droite", "harnais", "manoeuvre", "saut"]:
		_key(k, 0.0)
	_jt += delta
	var it: Array = FIGS[_ji] if _ji < mini(FIGS.size(), _fig_to) else []
	match _fstate:
		"run":
			_cruise(pl, wc, pid)
			if pl.state == Windsurfer.S.WATER:
				_key("border", 1.0)
			if pl.state == Windsurfer.S.SAILING and not wc.get("fly"):
				_key("border", 1.0)
				if fmod(_jt, 0.55) < delta:
					_tap("pomper")
			if _jt > 2.0 and wc.get("fly") and pl.state == Windsurfer.S.SAILING and (pl.vh.length() * 1.94 > _fig_kts(wc, it) or _jt > 20.0):
				if it.is_empty():
					_phase = "end"
					_pt = 0.0
					return
				if float(it[2]) > 0.0:
					pl.yaw_rate = 0.0
					pl.yaw = _yaw_for(pl.side * float(it[2]))
				_fstate = "press"
				_jt = 0.0
		"press":
			for k in it[1]:
				_key(k, 1.0)
			_tap("figure")
			_fstate = "in"
			_jt = 0.0
		"in":
			for k in it[1]:
				if _jt < 0.1:
					_key(k, 1.0)
			if str(wc.get("fig")) != "" and float(wc.get("fig_t")) > 0.8 and float(wc.get("_fig_press")) < 0.0:
				_tap("figure")
			if str(wc.get("fig")) == "" and _jt > 0.2:
				_stats["%d_%s" % [_ji, it[0]]] = "st=%d vol=%s v=%.0f toe=%s sw=%s side=%d" % [pl.state, wc.get("fly"), pl.vh.length() * 1.94, wc.get("toe"), wc.get("sw"), int(pl.side)]
				print("FIG ", it[0], " -> ", _stats["%d_%s" % [_ji, it[0]]])
				_ji += 1
				_fstate = "run"
				_jt = 0.0

func _fig_kts(wc: Object, it: Array) -> float:
	if it.is_empty():
		return 0.0
	var figs: Dictionary = wc.get_script().get_script_constant_map().get("FIGS", {})
	var f: Dictionary = figs.get(str(it[0]), {})
	return float(f.get("kts", 12.0)) + 2.0
