extends Node
## Contrôle sans affichage de l'attente debout (rider_idle.gd) : 8 riders, 10 minutes simulées à 60 images/s.
## Mesure les à-coups (vitesse maxi des mains, de la tête, des genoux), les pieds qui quittent le sol, les mains
## qui entrent dans le buste, et compte les attitudes et gestes vus.
##   godot --headless --path . res://tools/lobby_idle_test.tscn
const RiderIdle := preload("res://scripts/ui/rider_idle.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")

func _ready() -> void:
	var skin: Shader = load("res://shaders/rider_skin.gdshader")
	var dt := 1.0 / 60.0
	var seen := {}
	var worst := {}
	for r in (1 if OS.get_cmdline_user_args().has("trace") else 8):
		var ch: Node3D = (load(RiderLook.SCENE) as PackedScene).instantiate()
		add_child(ch)
		var sk: Skeleton3D = ch.find_children("*", "Skeleton3D", true, false)[0]
		RiderLook.apply(ch, RiderLook.ai_look(1000 + r * 37), skin)
		var idle := RiderIdle.new()
		idle.setup(sk, 77 + r * 13, r)
		idle.set_looks([0.0, -0.95, 0.95])
		var names := ["LeftHand", "RightHand", "Head", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot", "Hips"]
		var prev := {}
		var vmax := {}
		var amax := {}
		var pv := {}
		var foot_up := 0.0
		var in_body := 0.0
		var gap := 9.0
		for f in 36000:
			idle.update(dt)
			if f == 9000:
				idle.nod()
			seen["pose %d/%d" % [idle._arm["Left"][1], idle._arm["Right"][1]]] = true
			if idle._ge != "":
				seen["geste " + idle._ge] = true
			for n in names:
				var p: Vector3 = sk.get_bone_global_pose(sk.find_bone(n)).origin
				if prev.has(n):
					var v: Vector3 = (p - prev[n]) / dt
					vmax[n] = maxf(vmax.get(n, 0.0), v.length())
					if v.length() > 1.2 and OS.get_cmdline_user_args().has("trace"):
						print("  saut ", n, " f=", f, " v=", v, " geste=", idle._ge, " ", idle._ge_t, " bras=", idle._arm[n.trim_suffix("Hand")] if n.ends_with("Hand") else "", " w_u=", idle._w_u)
					if pv.has(n):
						amax[n] = maxf(amax.get(n, 0.0), ((v - pv[n]) / dt).length())
					pv[n] = v
				prev[n] = p
			for sd in ["Left", "Right"]:
				foot_up = maxf(foot_up, sk.get_bone_global_pose(sk.find_bone(sd + "Foot")).origin.y - 0.125)
				# main dans le buste : poignet à moins de 9 cm de l'axe de la colonne, entre bassin et épaules
				var h: Vector3 = sk.get_bone_global_pose(sk.find_bone(sd + "Hand")).origin
				var a: Vector3 = sk.get_bone_global_pose(sk.find_bone("Hips")).origin
				var b: Vector3 = sk.get_bone_global_pose(sk.find_bone("Spine")).origin
				var u := clampf((h - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
				var dd := (h - a.lerp(b, u)).length()
				gap = minf(gap, dd)
				# bras tendu à fond : la cible est hors de portée
				var s0: Vector3 = sk.get_bone_global_pose(sk.find_bone(sd + "Arm")).origin
				if s0.distance_to(h) > (float(idle._l_ua[sd]) + float(idle._l_fa[sd])) * 0.994:
					in_body += dt
		print("RIDER %d vmax main %.2f / %.2f tete %.2f genou %.2f bassin %.2f m/s | amax main %.0f tete %.0f m/s2 | pied leve %.3f m | poignet-colonne mini %.3f m | bras a fond %.1f s" % [r, vmax.LeftHand, vmax.RightHand, vmax.Head, maxf(vmax.LeftLeg, vmax.RightLeg), vmax.Hips, maxf(amax.LeftHand, amax.RightHand), amax.Head, foot_up, gap, in_body])
		ch.queue_free()
	var ks := seen.keys()
	ks.sort()
	print("VUS ", ks)
	get_tree().quit()
