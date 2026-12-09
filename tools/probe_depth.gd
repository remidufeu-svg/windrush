extends SceneTree
## Outil de diagnostic : profondeur d'eau autour du départ libre.
func _init() -> void:
	var t: Terrain = load("res://scripts/world/terrain.gd").new()
	for z in [10.0, 0.0, -20.0, -50.0, -95.0, -150.0, -250.0, -400.0]:
		var line := "z=%5d :" % int(z)
		for x in [-300.0, -96.0, 0.0, 200.0]:
			line += "  x=%d h=%.2f" % [int(x), t.height(x, z)]
		print(line, "  shore_z(-96)=", t.shore_z(-96.0))
	quit()
