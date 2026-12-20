extends Node
## Banc jibe (conteneur) : godot --headless --fixed-fps 60 res://tools/jibe_bench.tscn -- v=8 twa=140 carve=0.6 flip=0.0 lvl=5
## Lance une manœuvre de jibe à vitesse et angle donnés, enregistre chaque image et résume
## les à-coups (sauts de cap, de vitesse, de pose).

class FakeIn:
	var pad := -1
	var s := {}
	var tap := {}
	func strength(a: String) -> float:
		return float(s.get(a, 0.0))
	func held(a: String) -> bool:
		return float(s.get(a, 0.0)) > 0.05
	func tapped(a: String) -> bool:
		var t: bool = tap.get(a, false)
		tap[a] = false
		return t

var main: Node
var w: Windsurfer
var fi := FakeIn.new()
var args := {}
var t := 0.0
var phase := 0
var rows := []
var t_jibe := -1.0
var v_in := 0.0
var flipped_at := -1.0
var log_all := false
var _xc: Camera3D
var _cam_yaw := 0.0
var _cam_yaw_set := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
		else:
			args[a] = "1"
	log_all = args.has("log")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _f(k: String, d: float) -> float:
	return float(args.get(k, d))

func _physics_process(_d: float) -> void:
	pass

func _process(dt: float) -> void:
	if main == null or not main.get("built"):
		return
	if phase == 0:
		main._shot_mode = false
		main.start_free(int(_f("lvl", 5)))
		w = main.player
		w.inp = fi
		main.crowd.visible = false
		phase = 1
		t = 0.0
		return
	t += dt
	var twa_deg := rad_to_deg(w.twa)
	if phase == 1:
		# placement : vent de travers -> au cap voulu, vitesse imposée, planing
		if t > 0.5:
			w.dbg_plane()
			var wd: Vector3 = w.true_wind.normalized()
			var wind_to := atan2(-wd.x, -wd.z)   # cap qui suit le vent
			var a := deg_to_rad(_f("twa0", 110.0))
			w.side = 1.0
			w.yaw = wind_to + (PI - a) * -1.0
			var v := _f("v", 8.0)
			w.vf = v
			w.vh = Vector3(-sin(w.yaw), 0, -cos(w.yaw)) * v
			w.planing = 1.0 if v > 5.0 else 0.0
			w.hooked = v > 4.0
			phase = 2
			t = 0.0
		return
	# pilotage : écoute auto (comme _shot_tick)
	var fr := w.force_ratio
	fi.s["border"] = 0.7 if fr < 0.75 else 0.0
	fi.s["deborder"] = 0.7 if fr > 0.9 else 0.0
	if phase == 2:
		# corrige side d'après le twa réel (sinon voile à contre)
		if t < 0.1:
			w.side = signf(w.twa) if absf(w.twa) > 0.01 else 1.0
		# abat jusqu'à l'angle d'appui
		var tgt := _f("twa", 140.0)
		fi.s["abattre"] = clampf((tgt - absf(twa_deg)) / 15.0, 0.0, 1.0)
		fi.s["lofer"] = clampf((absf(twa_deg) - tgt) / 15.0, 0.0, 1.0)
		var vt := _f("v", 8.0)
		# tient la vitesse voulue jusqu'à l'appui (banc : on isole la manœuvre)
		w.vf = vt
		w.vh = Vector3(-sin(w.yaw), 0, -cos(w.yaw)) * vt
		if t > 1.5 and absf(absf(twa_deg) - tgt) < 3.0:
			fi.tap["manoeuvre"] = true
			phase = 3
			t_jibe = 0.0
			v_in = w.vf
			print("APPUI twa=%.1f v=%.2f planing=%.2f" % [twa_deg, w.vf, w.planing])
		elif t > 8.0:
			print("ECHEC placement twa=%.1f" % twa_deg)
			get_tree().quit()
		return
	if phase == 3:
		t_jibe += dt
		# carve : intensité de l'appui (abattre maintenu, relatif au bord d'entrée)
		var c := _f("carve", 0.5)
		var js: float = w.jibe_side
		if w.state == Windsurfer.S.JIBE:
			# appui relatif : même touche « abattre » tout le jibe (le jeu le traduit)
			fi.s["abattre"] = maxf(c, 0.0)
			fi.s["lofer"] = maxf(-c, 0.0)
			# flip manuel : à phi donné (rad, 0 = vent arrière)
			if args.has("flip") and not w.jibe_flipped and w.jibe_phi >= _f("flip", 0.0):
				fi.tap["manoeuvre"] = true
		else:
			fi.s["abattre"] = 0.0
			fi.s["lofer"] = 0.0
		if w.jibe_flipped and flipped_at < 0.0:
			flipped_at = t_jibe
		var r := {
			"t": t_jibe, "st": w.state, "yaw": w.yaw, "yr": w.yaw_rate, "vf": w.vf, "pl": w.planing,
			"twa": twa_deg, "flip": w.flip_anim, "roll": w.roll, "tilt": w._rig_tilt,
			"sheet": w.sheet, "side": w.side, "fh": w._vfh, "bh": w._vbh, "ff": w._vff, "bf": w._vbf,
			"rig": w.rig.transform, "pitch": w.pitch,
		}
		rows.append(r)
		if args.has("cam"):
			# caméra extérieure fixe en orientation (repère monde), qui suit la planche
			if _xc == null:
				_xc = Camera3D.new()
				_xc.fov = 50.0
				add_child(_xc)
			var ang := deg_to_rad(_f("cam", 60.0))
			var y0: float = _cam_yaw if _cam_yaw_set else w.yaw
			_cam_yaw = y0
			_cam_yaw_set = true
			var off := Vector3(sin(y0 + ang), 0.0, cos(y0 + ang)) * _f("dist", 11.0) + Vector3(0, _f("hgt", 4.0), 0)
			_xc.global_position = w.global_position + off
			_xc.look_at(w.global_position + Vector3(0, 1.4, 0), Vector3.UP)
			_xc.current = true
		if args.has("shots"):
			var every := _f("every", 0.25)
			if fmod(t_jibe, every) < dt or t_jibe <= dt:
				var img := get_viewport().get_texture().get_image()
				var dir := ProjectSettings.globalize_path("res://shots/jibe")
				DirAccess.make_dir_recursive_absolute(dir)
				img.save_png(dir.path_join("%s_%03d.png" % [str(args.get("tag", "j")), int(round(t_jibe * 100.0))]))
		if log_all and rows.size() % 6 == 0:
			print("rig=%.2f up=%.2f rel=%.2f t=%.2f st=%d twa=%6.1f yr=%5.2f v=%5.2f pl=%.2f flip=%.2f roll=%5.2f tilt=%.2f sh=%.2f side=%d" % [w._jb_rig, w._jb_up, w._jb_rel, t_jibe, w.state, twa_deg, w.yaw_rate, w.vf, w.planing, w.flip_anim, w.roll, w._rig_tilt, w.sheet, int(w.side)])
		if t_jibe > _f("dur", 7.0) or w.state == Windsurfer.S.FALL:
			_report()
			get_tree().quit()

func _report() -> void:
	var t_end := -1.0
	var max_dyr := 0.0
	var max_ddyr := 0.0
	var max_dv := 0.0
	var max_droll := 0.0
	var max_dhand := 0.0
	var max_dfoot := 0.0
	var max_drig := 0.0
	var max_ddrig := 0.0
	var prev_drig := 0.0
	var prev_dyr := 0.0
	var v_out := 0.0
	var fell := false
	var at := {}
	for i in range(1, rows.size()):
		var a: Dictionary = rows[i - 1]
		var b: Dictionary = rows[i]
		var dyr := absf(float(b.yr) - float(a.yr))
		max_dyr = maxf(max_dyr, dyr)
		var ddyr := absf((float(b.yr) - float(a.yr)) - prev_dyr)
		if i > 1:
			max_ddyr = maxf(max_ddyr, ddyr)
		prev_dyr = float(b.yr) - float(a.yr)
		var dv := absf(float(b.vf) - float(a.vf))
		if dv > max_dv:
			max_dv = dv
			at["dv"] = b.t
		max_droll = maxf(max_droll, absf(wrapf(float(b.roll) - float(a.roll), -PI, PI)))
		# mains / pieds échangés quand le rider change de côté : on compare chaque main physique
		var dh: float = minf(maxf((b.fh - a.fh).length(), (b.bh - a.bh).length()), maxf((b.fh - a.bh).length(), (b.bh - a.fh).length()))
		if dh > max_dhand:
			max_dhand = dh
			at["hand"] = b.t
		max_dfoot = maxf(max_dfoot, minf(maxf((b.ff - a.ff).length(), (b.bf - a.bf).length()), maxf((b.ff - a.bf).length(), (b.bf - a.ff).length())))
		if i > 1:
			var c0: Dictionary = rows[i - 2]
			var d2v := absf((float(b.vf) - float(a.vf)) - (float(a.vf) - float(c0.vf)))
			if d2v > float(at.get("d2v_m", 0.0)):
				at["d2v_m"] = d2v
				at["d2v"] = b.t
		var ra: Transform3D = a.rig
		var rb: Transform3D = b.rig
		var drig := (rb.basis.y - ra.basis.y).length() + (rb.basis.x - ra.basis.x).length()
		if drig > max_drig:
			max_drig = drig
			at["rig"] = b.t
		if i > 1:
			var dd := absf(drig - prev_drig)
			if dd > max_ddrig:
				max_ddrig = dd
				at["rig2"] = b.t
		prev_drig = drig
		if t_end < 0.0 and int(a.st) == Windsurfer.S.JIBE and int(b.st) != Windsurfer.S.JIBE:
			t_end = float(b.t)
			v_out = float(b.vf)
		if int(b.st) == Windsurfer.S.FALL:
			fell = true
	var last: Dictionary = rows[-1]
	print("RESULT v_in=%.2f v_out=%.2f (%.0f%%) v_fin=%.2f jibe=%.2fs flip@%.2fs twa_fin=%.0f fell=%s" % [v_in, v_out, 100.0 * v_out / maxf(v_in, 0.01), float(last.vf), t_end, flipped_at, float(last.twa), fell])
	print("JERK dyr/img=%.4f d2yr=%.4f dv/img=%.3f@%.2f droll=%.4f dhand=%.3f@%.2f dfoot=%.3f drig=%.3f@%.2f d2rig=%.3f@%.2f" % [max_dyr, max_ddyr, max_dv, float(at.get("dv", 0)), max_droll, max_dhand, float(at.get("hand", 0)), max_dfoot, max_drig, float(at.get("rig", 0)), max_ddrig, float(at.get("rig2", 0))])
	print("D2V %.4f@%.2f" % [float(at.get("d2v_m", 0)), float(at.get("d2v", 0))])
	print("SCORE ", w.score)
