extends Node3D
## Banc de prise : gréement + rider au planing, sans le monde. Mesure l'écart entre la main et le
## tube du wishbone (mm, + = jour, - = la peau entre dans la mousse) et photographie chaque prise.
## godot --path . res://tools/grip_shots.tscn -- out=/dossier [side=1|-1] [slow] [bouge]
## bouge : gréement secoué, sans image ; dit de combien la main se déplace par rapport au tube.
const R_TUBE := 0.0205   # rayon de la mousse (boom_build.gd R_FOAM)
var _out := "user://grip"
var _sides := [1.0, -1.0]
var _slow := false
var _move := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			_out = a.substr(4)
		elif a.begins_with("side="):
			_sides = [float(a.substr(5))]
		elif a == "slow":
			_slow = true
		elif a == "bouge":
			_move = true
	DirAccess.make_dir_recursive_absolute(_out)
	load("res://scripts/core/tuning.gd").ensure()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.55, 0.62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.85, 0.9)
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	sun.light_energy = 1.3
	add_child(sun)
	var cam := Camera3D.new()
	cam.near = 0.02
	add_child(cam)
	cam.current = true
	Engine.max_fps = 60   # le corps est lissé en temps réel
	for s: float in _sides:
		await _side(s, cam)
	get_tree().quit()

func _side(s: float, cam: Camera3D) -> void:
	var hull := Node3D.new()
	add_child(hull)
	hull.add_child(Gear.build_board(Color(0.95, 0.4, 0.15), 40.0, "slalom", -1.0, 1900.0))
	var rig := SailRig.new()
	hull.add_child(rig)
	rig.configure(7.8, 0.7, "slalom")
	rig.transform = Transform3D(Basis(Vector3.BACK, -s * 0.2) * Basis(Vector3.RIGHT, 0.12), Gear.MAST_FOOT)
	rig.set_state(s, 0.25, 0.6, 0.3, 0.0, 0.0)
	var rider := MeshyRider.new()
	hull.add_child(rider)
	await get_tree().process_frame
	var k := 0.0 if _slow else 1.0
	var feet := [Gear.FOOT_FRONT_SLOW, Gear.FOOT_BACK_SLOW] if _slow else [Gear.strap_front(), Gear.strap_back()]
	var tilt := 0.2
	var reach := 0.0
	var us := 0
	var n_f := 0
	var lo := [Vector2.INF, Vector2.INF]
	var hi := [-Vector2.INF, -Vector2.INF]
	for f in (300 if _move else 90):
		# comme windsurfer.gd (_reach_tilt) : la voile vient vers le rider si les bras n'y arrivent pas
		tilt = clampf(tilt + clampf((rider.reach_error - 0.015) * 0.4, -0.002, 0.02), 0.2, 0.7) if f > 10 and f < 80 else tilt
		rig.transform = Transform3D(Basis(Vector3.BACK, -s * tilt) * Basis(Vector3.RIGHT, 0.12), Gear.MAST_FOOT)
		if _move and f > 60:
			# rafales, clapot : la voile bat et s'ouvre
			var q := float(f) / 60.0
			rig.transform = Transform3D(Basis(Vector3.BACK, -s * (tilt + 0.06 * sin(q * 7.0))) * Basis(Vector3.RIGHT, 0.12 + 0.05 * sin(q * 5.0)), Gear.MAST_FOOT + Vector3(0.0, 0.03 * sin(q * 11.0), 0.0))
			rig.set_state(s, 0.3 + 0.12 * sin(q * 3.0), 0.6, 0.3, 0.0, 0.016)
		var h := rig.hand_targets(s)
		var fh: Vector3 = h["front"]
		var bh: Vector3 = h["back"]
		var t0 := Time.get_ticks_usec()
		rider.update_pose({"side": s, "front_foot": feet[0] * Vector3(s, 1, 1), "back_foot": feet[1] * Vector3(s, 1, 1),
			"front_hand": fh, "back_hand": bh, "front_tan": rig.tube_tangent_at(fh), "back_tan": rig.tube_tangent_at(bh),
			"front_crv": rig.tube_curve_at(fh), "back_crv": rig.tube_curve_at(bh),
			"front_tube": rig.tube_near(fh), "back_tube": rig.tube_near(bh),
			"man": "", "sheet_pose": k, "hip_out": k, "hang": 0.5 * k, "hooked": k > 0.5, "crouch": 0.0, "life": 0.0, "cruise": 1.0,
			"harness": rig.harness_points(s)})
		us += Time.get_ticks_usec() - t0
		n_f += 1
		if _move and f > 80:
			reach = maxf(reach, rider.reach_error)
			for i in 2:
				var a := _axis(rider, rig, s, i)
				lo[i] = (lo[i] as Vector2).min(a)
				hi[i] = (hi[i] as Vector2).max(a)
		await get_tree().process_frame
	print("PRISE pose calculée en %.2f ms en moyenne" % (float(us) / 1000.0 / n_f))
	if _move:
		for i in 2:
			print("PRISE bougée, bord %+d, main %s : jeu %.2f / %.2f mm (bras trop court de %.0f mm au pire)" % [int(s), ["avant", "arrière"][i], hi[i].x - lo[i].x, hi[i].y - lo[i].y, reach * 1000.0])
		hull.queue_free()
		return
	_measure(rider, rig, s)
	var tag := "%s_%s" % ["lent" if _slow else "planing", "tribord" if s > 0.0 else "babord"]
	var sk: Skeleton3D = rider._sk
	var hd := rider.head_global()
	sk.set_bone_pose_scale(sk.find_bone("Head"), Vector3.ONE * 0.001)   # vue des yeux dégagée
	for hn in ["Left", "Right"]:
		var c: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(hn + "HandMiddle1")).origin
		var nm: String = "avant" if (hn == "Right") == (s > 0.0) else "arriere"
		var out_v := Vector3(s, 0, 0)
		var views := {"yeux": hd - c, "dessus": Vector3(0.01, 1, 0) , "dessous": Vector3(0.01, -1, 0),
			"rider": out_v, "pouce": out_v * 0.8 + Vector3(0, -0.6, 0.5 if nm == "avant" else -0.5), "bout": Vector3(s * 0.3, 0.15, 1)}
		for v in views:
			var d: Vector3 = (views[v] as Vector3).normalized()
			cam.fov = 32.0
			cam.global_position = c + d * (0.42 if v != "yeux" else 0.5)
			cam.look_at(c, Vector3.UP if absf(d.y) < 0.95 else Vector3.FORWARD)
			await _shot("%s_%s_%s" % [tag, nm, v])
	cam.fov = 75.0
	cam.global_position = hd
	cam.look_at(rig.hand_targets(s)["front"], Vector3.UP)
	await _shot(tag + "_fpv")
	sk.set_bone_pose_scale(sk.find_bone("Head"), Vector3.ONE)
	cam.fov = 40.0
	cam.global_position = Vector3(s * 3.2, 1.6, -1.6)
	cam.look_at(Vector3(s * 0.4, 1.1, 0.2), Vector3.UP)
	await _shot(tag + "_corps")
	hull.queue_free()
	await get_tree().process_frame

func _shot(n: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(n + ".png"))

## Peau de la main posée par les os, distance de chaque sommet au tracé réel du tube.
func _measure(rider: MeshyRider, rig: SailRig, s: float) -> void:
	var mi := rider.find_child("ProcHands", true, false) as MeshInstance3D
	var sk: Skeleton3D = rider._sk
	var ar := mi.mesh.surface_get_arrays(0)
	var pv: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = ar[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
	var nb := bo.size() / pv.size()
	var mx: Array[Transform3D] = []
	var bn: Array[String] = []
	for b in mi.skin.get_bind_count():
		var n := str(mi.skin.get_bind_name(b))
		bn.append(n)
		mx.append(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)) * mi.skin.get_bind_pose(b))
	var tube := PackedVector3Array()
	for i in 200:
		tube.append(rig._to_global_turn(rig.boom_point(0.04 + 0.5 * i / 199.0, 1.0 if s > 0.0 else -1.0)))
	var part := {}
	for v in pv.size():
		var p := Vector3.ZERO
		var top := 0
		for q in nb:
			p += (mx[bo[v * nb + q]] * pv[v]) * we[v * nb + q]
			if we[v * nb + q] > we[v * nb + top]:
				top = q
		var d := INF
		for i in 199:
			d = minf(d, p.distance_squared_to(Geometry3D.get_closest_point_to_segment(p, tube[i], tube[i + 1])))
		d = (sqrt(d) - R_TUBE) * 1000.0
		var key := bn[bo[v * nb + top]]
		part[key] = minf(part.get(key, INF), d)
	for sd in ["Right", "Left"]:
		var l := "%s bord %+d :" % ["AVANT  " if (sd == "Right") == (s > 0.0) else "ARRIERE", int(s)]
		for f in ["", "Index1", "Index2", "Index3", "Middle1", "Middle2", "Middle3", "Ring1", "Ring2", "Ring3", "Pinky1", "Pinky2", "Pinky3", "Thumb1", "Thumb2", "Thumb3"]:
			l += " %s=%.1f" % [f if f != "" else "paume", part.get(sd + "Hand" + f, NAN)]
		print("PRISE ", l)
	print("PRISE bras : erreur de portée %.1f mm, voile inclinée %.0f deg" % [rider.reach_error * 1000.0, rad_to_deg(rig.transform.basis.get_euler().z)])

## Axe du tube vu depuis la main (mm ; x = sens des doigts, y = côté paume), au droit du majeur.
func _axis(rider: MeshyRider, rig: SailRig, s: float, i: int) -> Vector2:
	var sk: Skeleton3D = rider._sk
	var sd := "Right" if (i == 0) == (s > 0.0) else "Left"
	var h := sk.get_bone_global_pose(sk.find_bone(sd + "Hand"))
	var m := sk.get_bone_global_pose(sk.find_bone(sd + "HandMiddle1")).origin
	var x := (m - h.origin).normalized()
	var y := h.basis * rider._rest[sk.find_bone(sd + "Hand")].basis.inverse() * rider._palm(sd)
	y = (y - x * y.dot(x)).normalized()
	var z := x.cross(y)
	var inv := sk.global_transform.affine_inverse()
	var best := INF
	var b := Vector3.ZERO
	for j in 1000:
		var q: Vector3 = inv * rig._to_global_turn(rig.boom_point(0.03 + 0.5 * j / 999.0, s)) - m
		if q.length() < 0.15 and absf(q.dot(z)) < best:
			best = absf(q.dot(z))
			b = q
	return Vector2(b.dot(x), b.dot(y)) * 1000.0
