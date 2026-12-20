extends SceneTree
## Captures de la scène précalculée de Porz Gwenn, sans lancer le jeu (aperçu de l'éditeur).
## xvfb-run godot --path . --script res://tools/porz_view.gd -- <dossier> [vue ...]

const VIEWS := {
	"gildas": [Vector3(80.0, 4.0, -880.0), Vector3(386.0, 6.0, -1380.0)],
	"village": [Vector3(300.0, 7.0, -170.0), Vector3(150.0, 18.0, 380.0)],
	"chateau": [Vector3(-930.0, 5.0, -780.0), Vector3(-1222.0, 10.0, -1124.0)],
	"semaphore": [Vector3(1700.0, 6.0, -220.0), Vector3(2000.0, 22.0, 420.0)],
	"chaos": [Vector3(-780.0, 4.0, -330.0), Vector3(-1000.0, 5.0, -650.0)],
	"ras": [Vector3(-390.0, 1.8, -429.0), Vector3(0.0, 6.0, 300.0)],
	"haut": [Vector3(0.0, 2600.0, -700.0), Vector3(0.0, 0.0, -650.0)],
	"maisons": [Vector3(430.0, 45.0, 150.0), Vector3(470.0, 18.0, 240.0)],
	"maisons2": [Vector3(470.0, 40.0, 300.0), Vector3(540.0, 20.0, 360.0)],
	"falaise": [Vector3(1880.0, 4.0, 40.0), Vector3(1885.0, 8.0, 260.0)],
}

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/porz_view"
	DirAccess.make_dir_recursive_absolute(out)
	var views: Array = args.slice(1) if args.size() > 1 else VIEWS.keys()
	var scn: Node3D = (load("res://maps/porz_gwenn/porz_gwenn.tscn") as PackedScene).instantiate()
	root.add_child(scn)
	get_root().size = Vector2i(1280, 720)
	var cam: Camera3D = scn.get_node("Apercu_editeur/Camera_apercu")
	cam.current = true
	cam.fov = 60.0
	for v in views:
		var e: Array = VIEWS[v]
		cam.look_at_from_position(e[0], e[1])
		if v == "haut":
			cam.look_at_from_position(e[0], e[1], Vector3(0, 0, -1))
		for f in 6:
			await process_frame
		var img := get_root().get_texture().get_image()
		img.save_jpg(out.path_join(v + ".jpg"), 0.9)
		print("vue ", v)
	quit()
