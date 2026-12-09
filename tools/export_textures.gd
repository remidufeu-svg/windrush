extends SceneTree
## Exporte en PNG les textures générées des voiles et des planches (outil de dev).
## godot --headless --path . -s res://tools/export_textures.gd -- <dossier>

var out := "user://textures"
var _seen := {}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out + "/voiles")
	DirAccess.make_dir_recursive_absolute(out + "/planches")
	for m in ["slalom", "race", "rafale"]:
		var r := SailRig.new()
		get_root().add_child(r)
		r.configure(7.8, 0.6, m)
		_dump(r, out + "/voiles", "voile_" + m)
	for b in ["slalom", "rocket"]:
		var n := Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, b)
		get_root().add_child(n)
		_dump(n, out + "/planches", "planche_" + ("starships" if b == "rocket" else b))
	quit()

func _dump(node: Node, dir: String, prefix: String) -> void:
	var k := 0
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for si in mesh.get_surface_count():
			var mat := mesh.surface_get_material(si)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				var part := "%s_%s_%d" % [prefix, String(mi.name).to_lower(), si]
				for pair in [["albedo", sm.albedo_texture], ["normal", sm.normal_texture],
						["roughness", sm.roughness_texture], ["detail_albedo", sm.detail_albedo],
						["detail_normal", sm.detail_normal]]:
					var tex: Texture2D = pair[1]
					if tex == null or _seen.has(tex.get_rid()):
						continue
					_seen[tex.get_rid()] = true
					var img := tex.get_image()
					if img == null:
						continue
					img = img.duplicate()
					if img.is_compressed():
						img.decompress()
					img.clear_mipmaps()
					img.save_png("%s/%s_%s.png" % [dir, part, pair[0]])
					k += 1
	print(prefix, ": ", k, " textures")
