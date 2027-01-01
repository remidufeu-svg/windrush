extends Control
## Banc de la salle d'attente du multi (lobby_stage.gd) sans la carte ni le réseau : 8 riders fictifs.
##   godot --path . --fixed-fps 30 res://tools/lobby_bench.tscn -- out=<dossier> [n=8] [img=300] [pas=1] [t0=0] [zoom=k]
## img : nombre d'images écrites (f_0000.png ...), pas : une image sur N, t0 : secondes passées avant la
## première image, zoom : ne garde que le rider k en gros plan. Sans img : une seule image lobby.png.
const Stage := preload("res://scripts/ui/lobby_stage.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")
const NAMES := ["REMI", "TONTON_FIN", "SALTYLOU", "MRCATAPULTE", "JIBEMACHINE", "ZEPHYRA", "SHEETHAPPENS", "GWENN_AR_MOR"]


func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out := str(a.get("out", "user://"))
	var n := int(a.get("n", 8))
	var img := int(a.get("img", 0))
	var pas := maxi(int(a.get("pas", 1)), 1)
	size = get_viewport_rect().size
	var bg := ColorRect.new()
	bg.color = Color(0.075, 0.16, 0.36)
	bg.size = size
	add_child(bg)
	var st = Stage.new()
	add_child(st)
	st.position = Vector2.ZERO
	st.size = get_viewport_rect().size
	var list := []
	for i in n:
		var lk: Dictionary = RiderLook.ai_look(1000 + i * 37)
		list.append({"id": i + 1, "name": NAMES[i % NAMES.size()], "look": lk, "leader": i == 0, "ready": i != 0, "me": i == 0})
	st.set_players(list)
	if a.has("zoom"):
		await get_tree().process_frame
		var k := int(a.zoom)
		var x := (float(k) - float(n - 1) * 0.5) * Stage.SPACING
		st.set_process(false)
		st._cam.fov = float(a.get("fov", 30))
		var az := deg_to_rad(float(a.get("az", 0)))
		var dz := float(a.get("dist", 4.6))
		var cy := float(a.get("y", 1.0))
		st._cam.position = Vector3(x + sin(az) * dz, cy + 0.05, cos(az) * dz)
		st._cam.look_at(Vector3(x, cy, 0), Vector3.UP)
		st.set_meta("zoom", true)
	# avance sans dessiner (rendu logiciel lent) ; demande --fixed-fps, à retirer si la scène reçoit des particules GPU
	RenderingServer.render_loop_enabled = false
	for i in int(float(a.get("t0", 0)) * 30.0):
		if a.has("zoom"):
			for id in st._slots:
				st._idle(st._slots[id], 1.0 / 30.0)
		await get_tree().process_frame
	# geste=harnais|secoue|epaules|cou ou pose=<indice de BASES> : lancé pour tous au début de la prise
	for id in st._slots:
		if st._slots[id].has("idle"):
			if a.has("geste"):
				st._slots[id].idle.gesture(str(a.geste))
			if a.has("pose"):
				st._slots[id].idle.pose(int(a.pose))
	RenderingServer.render_loop_enabled = true
	for i in maxi(img, 1) * pas:
		RenderingServer.render_loop_enabled = img == 0 or i % pas == 0
		if a.has("zoom"):
			for id in st._slots:
				st._idle(st._slots[id], 1.0 / 30.0)
		for k in (1 if img > 0 else 8):
			await get_tree().process_frame
		if i % pas == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("f_%04d.png" % (i / pas) if img > 0 else "lobby.png"))
	print("FIN")
	get_tree().quit()
