extends Node
## Mesures headless de Dakala : hauteurs, lagon, spawn, parcours de régate, IA.
func _ready() -> void:
	Terrain._set_id("dakala")
	var t := Terrain.new()
	add_child(t)
	var t0 := Time.get_ticks_msec()
	t.build()
	print("build ms ", Time.get_ticks_msec() - t0)
	for p in [Vector2(-80, -250), Vector2(0, -380), Vector2(-40, -800), Vector2(0, -1000), Vector2(-260, -1010), Vector2(430, -820), Vector2(470, -105), Vector2(-520, -130), Vector2(-1150, -1010), Vector2(0, 0), Vector2(-132, 26), Vector2(-300, -330), Vector2(600, -400), Vector2(-600, -400)]:
		print(p, " h=%.2f lag=%s" % [t.height(p.x, p.y), str(t.lagoon_at(p.x, p.y))])
	# profil nord-sud en x=0 et x=-260
	for x in [0.0, -260.0, 430.0]:
		var s := ""
		for z in range(-1300, 201, 50):
			s += "%d:%.1f " % [z, t.height(x, z)]
		print("x=", x, " ", s)
	var deep := 0
	var n := 0
	for i in 60:
		for j in 30:
			var x := -600.0 + i * 20.0
			var z := -700.0 + j * 21.0
			n += 1
			if t.depth_at(x, z) > 6.0:
				deep += 1
	print("lagon > 6 m : ", deep, "/", n)
	print("mesh tris ", (t.mesh.get_faces().size() / 3) if t.get("mesh") != null and t.mesh != null else -1)
	get_tree().quit()
