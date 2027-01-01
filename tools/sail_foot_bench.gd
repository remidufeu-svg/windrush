extends Node3D
## Bas des voiles contre le pont : mesure (toutes les voiles, tailles, pieds de mât) et images avant / après.
##   xvfb-run godot --path . res://tools/sail_foot_bench.tscn -- <dossier>    [modèle]   (sans dossier : mesures seules)
## « avant » = creux de 0,38 m du 1er janv. 2027 (foot_sag_k 3,8).
const Sizes := preload("res://scripts/core/sail_sizes.gd")
const GS := preload("res://scripts/ui/gear_stage.gd")
const MODELS := ["slalom", "rafale", "race", "foil"]

func _gap(r: SailRig) -> float:
	var g := INF
	for i in 41:
		var p: Vector3 = r.transform * (r._turn.transform * r._foot(i / 40.0, r._luff_point(0.0, r._belly), r._clew_point()))
		if absf(p.x) < Gear.half_width_t(Gear.station_t(p.z)):
			g = minf(g, p.y - Gear.deck_y(p.x, p.z))
	return g * 100.0

func _ready() -> void:
	var dir := ""
	var models := MODELS.duplicate()
	for a in OS.get_cmdline_user_args():
		if a in MODELS:
			models = [a]
		else:
			dir = a
	Gear.use_shape("slalom", 0.0)
	for m: String in models:
		for rk in [0.0, 12.0, 20.0, 27.0]:
			var w := [INF, INF, INF]
			for m2: float in Sizes.RANGE[m]:
				var r := SailRig.new()
				add_child(r)
				r.configure(m2, 0.5, m, 0.5)
				for mf in [0.0, 0.5, 1.0]:
					r.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(rk)), Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, mf))
					for sh in [0.05, 0.16, 0.35]:
						r.set_state(1.0, sh, 0.35, 0.35, 0.0, 0.0)
						for k in 3:
							r.foot_sag_k = [3.8, 1.0, 0.0][k]
							w[k] = minf(w[k], _gap(r))
				r.free()
			print("%s quête %2.0f° : bordure / pont mini avant %.1f cm, après %.1f cm, toute droite %.1f cm" % [m, rk, w[0], w[1], w[2]])
	if dir == "":
		get_tree().quit()
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var vp := SubViewport.new()
	vp.size = Vector2i(720, 496)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.16, 0.33, 0.56)
	vp.add_child(we)
	GS.add_studio(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.1
	cam.position = Vector3(-8, 1.0, 0.35)
	cam.rotation_degrees.y = -90
	cam.current = true
	vp.add_child(Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, "slalom", -1.0, 0.0))
	for m: String in models:
		for rk in [0, 20]:
			for k in 2:
				var r := SailRig.new()
				vp.add_child(r)
				r.configure(7.8, 0.5, m, 0.5)
				r.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(rk)), Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, 0.5))
				r.foot_sag_k = [3.8, 1.0][k]
				for i in 5:
					r.set_state(1.0, 0.16, 0.35, 0.35, 0.0, 0.05)
				for i in 2:
					await RenderingServer.frame_post_draw
				vp.get_texture().get_image().save_png("%s/%s_%d_%s.png" % [dir, m, rk, ["avant", "apres"][k]])
				r.free()
	get_tree().quit()
