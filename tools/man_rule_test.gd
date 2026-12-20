extends Node
## Banc (conteneur) : E choisit la manœuvre selon le sens où l'on tourne.
## godot --headless --fixed-fps 60 res://tools/man_rule_test.tscn -- [wing]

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
var phase := 0
var t := 0.0
var cases := []
var ci := 0
var step := 0
var wing := false
var fails := 0

func _ready() -> void:
	wing = "wing" in OS.get_cmdline_user_args()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for a in ([45.0, 150.0] if "full" in OS.get_cmdline_user_args() else [45.0, 60.0, 80.0, 100.0, 125.0, 150.0]):
		for inp in ["abattre", "lofer", "fleche_ab", "fleche_lof", ""]:
			for sd in [1.0, -1.0]:
				cases.append([a, inp, sd])

func _process(dt: float) -> void:
	if main == null or not main.get("built"):
		return
	if phase == 0:
		main._shot_mode = false
		if wing:
			main.start_wing(5)
		else:
			main.start_free(5)
		w = main.player
		w.inp = fi
		main.crowd.visible = false
		phase = 1
		t = 0.0
		return
	t += dt
	if phase == 1:
		if t < 1.0:
			return
		phase = 2
		step = 0
	if ci >= cases.size():
		print("FIN %s : %d échecs sur %d" % ["wing" if wing else "windsurf", fails, cases.size()])
		get_tree().quit()
		return
	var c: Array = cases[ci]
	var a := deg_to_rad(float(c[0]))
	var sd := float(c[2])
	match step:
		0:
			fi.s.clear()
			w.state = Windsurfer.S.SAILING
			w.flip_anim = 0.0
			w.dbg_plane()
			var wd: Vector3 = w.true_wind.normalized()
			var wind_to := atan2(-wd.x, -wd.z)
			# cap tel que twa = sd * a
			w.side = sd
			w.yaw = wind_to + (PI - a) * -sd
			w.vf = 8.0
			w.vh = Vector3(-sin(w.yaw), 0, -cos(w.yaw)) * 8.0
			w.yaw_rate = 0.0
			w.steer = 0.0
			step = 1
		1:
			# side corrigé d'après le twa réel
			w.side = signf(w.twa)
			var inp := str(c[1])
			match inp:
				"abattre", "lofer":
					fi.s[inp] = 1.0
				"fleche_ab":
					fi.s["gauche" if w.side > 0.0 else "droite"] = 1.0
				"fleche_lof":
					fi.s["droite" if w.side > 0.0 else "gauche"] = 1.0
			fi.tap["manoeuvre"] = true
			step = 2
		2:
			step = 3
		3:
			var st := "TACK" if w.state == Windsurfer.S.TACK else ("JIBE" if w.state == Windsurfer.S.JIBE else str(w.state))
			var inp2 := str(c[1])
			var want := ""
			if inp2 in ["abattre", "fleche_ab"]:
				want = "JIBE"
			elif inp2 in ["lofer", "fleche_lof"]:
				want = "TACK"
			var ok := want == "" or st == want
			if not ok:
				fails += 1
			print("%s twa=%5.0f side=%2d in=%-10s -> %-5s %s" % ["OK " if ok else "ERR", rad_to_deg(w.twa), int(w.side), inp2, st, "" if ok else "(attendu " + want + ")"])
			if "full" in OS.get_cmdline_user_args() and want != "":
				step = 4
				t = 0.0
				return
			ci += 1
			step = 0
		4:
			# manœuvre complète : retour en navigation sans chute
			if w.state == Windsurfer.S.TACK or w.state == Windsurfer.S.JIBE:
				var wc: Object = w.wing_ctl
				if wing and wc != null and wc.man_fly and not wc.man_done:
					var ph: float = wc._man_phase()
					if ph >= (0.09 if wc.man == "jibe" else 0.0):
						fi.tap["manoeuvre"] = true
				if t < 9.0:
					return
			var st2 := "SAILING" if w.state == Windsurfer.S.SAILING else str(w.state)
			if st2 != "SAILING":
				fails += 1
			print("   fin en %.2f s -> %s twa=%.0f v=%.1f fly=%s" % [t, st2, rad_to_deg(w.twa), w.vf, str(w.wing_ctl.man_fly) if w.wing_ctl != null else "-"])
			ci += 1
			step = 0
