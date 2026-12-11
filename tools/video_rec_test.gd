extends Node
## Test de l'enregistrement vidéo (conteneur, rendu xvfb) : godot --path . res://tools/video_rec_test.tscn
## Lance le mode libre, filme ~5 s avec la touche B, arrête, affiche le fichier et le coût par image.
var main: Node
var _t := 0.0
var _step := 0
var _ms := []

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _key(k: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)

func _process(delta: float) -> void:
	if main == null or not main.built:
		return
	_t += delta
	match _step:
		0:
			main.start_free(3)
			main.menu.visible = false   # le vrai lancement passe par Matériel, qui cache le menu
			_step = 1
			_t = 0.0
		1:
			Input.action_press("border")
			if _t > 6.0:   # après le travelling d'intro (toute touche le saute)
				_key(KEY_B)
				_step = 2
				_t = 0.0
		2:
			_ms.append(delta * 1000.0)
			if _t > 2.5:
				_key(KEY_C)
			if _t > 5.0:
				_key(KEY_B)
				_step = 3
				_t = 0.0
		3:
			if _t > 1.0:
				print("enregistre=", main.rec.recording, " fichier=", main.rec._path, " images=", main.rec._frames,
					" taille=", FileAccess.get_file_as_bytes(main.rec._path).size() / 1024, " Ko",
					" duree image moyenne=", snappedf(_ms.reduce(func(a, b): return a + b, 0.0) / maxf(_ms.size(), 1), 0.1), " ms")
				get_tree().quit()
