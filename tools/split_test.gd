extends Node
## Banc conteneur de l'écran partagé : -- [race] [secs=20] [out=dossier]
## Lance FREE (ou RACE) en 2 joueurs pilotés par AiPilot, mesure et capture la vue.
var main: Node
var t := 0.0
var secs := 20.0
var out := "user://split"
var race := false
var solo := false
var shots := 0
var fr := 0
var acc := 0.0
var gsum := 0.0
var gn := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "solo":
			solo = true
		if a == "race":
			race = true
		elif a.begins_with("secs="):
			secs = float(a.substr(5))
		elif a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

var started := false
func _process(delta: float) -> void:
	if not started:
		if main.built and main.mode == "menu":
			t += delta
			if t < 2.0:
				return
			t = 0.0
			started = true
			Settings.q["render_auto"] = false
			Settings.q["vsync"] = false
			Settings.q["render_scale"] = 0.8
			Engine.max_fps = 0
			main._apply_quality()
			var sp = preload("res://scripts/game/split_screen.gd")
			sp.want = not solo
			main.split.test_ai = true
			if race:
				Settings.q["ai_race"] = 1
				main.start_race()
			else:
				main.start_free(5)
			print("SPLIT active=", main.split.active)
		return
	t += delta
	fr += 1
	acc += delta
	var rids: Array = [get_viewport().get_viewport_rid()]
	if main.split.active:
		for v in main.split._vp:
			rids.append(v.get_viewport_rid())
	var g := 0.0
	for r in rids:
		RenderingServer.viewport_set_measure_render_time(r, true)
		g += RenderingServer.viewport_get_measured_render_time_gpu(r)
	if t > 3.0:
		gsum += g
		gn += 1
	if acc >= 2.0:
		if gn > 0:
			print("   gpu_ms=%.1f" % (gsum / gn))
		var p1: Windsurfer = main.player
		var p2: Windsurfer = main.split.p2 if main.split.p2 != null else main.player
		print("T=%.1f fps=%.1f p1 %s %.1f kts  p2 %s %.1f kts  dist=%.0f m  r2=%s" % [t, fr / acc, p1.state_name(), p1.vh.length() * 1.94, p2.state_name(), p2.vh.length() * 1.94, p1.pos.distance_to(p2.pos), str(main.split.r2.get("leg", "-"))])
		if main.mode == "race":
			print("   ranks=", main.split.ranks(), " phase=", main.race.phase)
		fr = 0
		acc = 0.0
	if DisplayServer.get_name() != "headless" and (t > 6.0 and shots == 0 or t > secs - 0.5 and shots == 1):
		shots += 1
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(out + "/split_%d.png" % shots)
		print("SHOT ", out + "/split_%d.png" % shots)
	if t > secs:
		get_tree().quit()
