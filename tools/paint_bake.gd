extends Node
## Refait les images peintes livrées avec le jeu (scripts/player/paint_store.gd), à lancer après toute
## retouche du code de peinture (gear.gd, sail_design.gd) :
##   godot --headless --path . res://tools/paint_bake.tscn
## Avec « -- check » : n'écrit rien, dit seulement quelles images ne correspondent plus au code.

const PaintStore := preload("res://scripts/player/paint_store.gd")
const SailDesign := preload("res://scripts/player/sail_design.gd")
## Teintes du pont SLALOM peintes dans le jeu : joueur et matériel, planchistes du décor d'accueil.
const ACCENTS := [Color(1.0, 0.42, 0.18), Color(0.95, 0.4, 0.15)]


## [clé de Gear.paint_cached, peinture, modèle dont la forme doit être active, volume]
func _jobs() -> Array:
	var out: Array = []
	for c: Color in ACCENTS:
		out.append(["deck_" + c.to_html(), Gear._at_default_shape.bind("slalom", Gear._deck_image.bind(c)), "slalom", -1.0])
	out.append(["bottom", Gear._at_default_shape.bind("slalom", Gear._bottom_image), "slalom", -1.0])
	out.append(["bottom_rocket", Gear._at_default_shape.bind("rocket", Gear._bottom_image), "rocket", -1.0])
	for z: Array in [["slalom", false], ["slalom", true], ["rocket", true]]:
		var paint := Gear._bottom_image.bind(true) if z[1] else Gear._deck_image.bind(Color.WHITE, true)
		out.append(["zones_%s_%s" % [z[0], "bottom" if z[1] else "deck"], Gear._at_default_shape.bind(z[0], paint), z[0], -1.0])
	for w: bool in [false, true]:
		for cm2 in (Gear.WFOIL_SIZES if w else Gear.FOIL_SIZES):
			out.append(["foilm_wing_%s_%d" % ["w" if w else "f", int(cm2)], Gear._foil_wing_mask.bind(int(cm2), w), "slalom", -1.0])
		out.append(["foilm_mast_%s" % ("w" if w else "f"), Gear._foil_mast_mask.bind(w), "slalom", -1.0])
	for v in Gear.BOARD_VOLUMES["foil"]:
		out.append(["foilm_deck_%d_m" % int(v), Gear._foil_deck_mask, "foil", v])
		out.append(["foilm_deck_%d_o" % int(v), Gear._foil_deck_over, "foil", v])
		out.append(["foilm_bottom_%d_m" % int(v), Gear._foil_bottom_mask, "foil", v])
		out.append(["foilm_bottom_%d_o" % int(v), Gear._foil_bottom_over, "foil", v])
	for v in Gear.BOARD_VOLUMES["wingfoil"]:
		out.append(["wingbm_deck_%d_m" % int(v), Gear._wingb_deck_mask, "wingfoil", v])
		out.append(["wingbm_deck_%d_o" % int(v), Gear._wingb_deck_over, "wingfoil", v])
		out.append(["wingbm_bottom_%d_m" % int(v), Gear._wingb_bottom_mask, "wingfoil", v])
		out.append(["wingbm_bottom_%d_o" % int(v), Gear._wingb_bottom_over, "wingfoil", v])
	out.append(["sail_marks_base_v1", SailDesign._paint_base, "slalom", -1.0])
	return out


func _ready() -> void:
	var check := OS.get_cmdline_user_args().has("check")
	var bad := 0
	DirAccess.make_dir_recursive_absolute(PaintStore.DIR)
	for j: Array in _jobs():
		if PaintStore.fetch(j[0]) != null:
			continue
		bad += 1
		if check:
			print("à refaire : ", j[0])
			continue
		Gear._set_model(j[2], float(j[3]))
		var img: Image = (j[1] as Callable).call()
		if PaintStore.store(j[0], img) != OK or PaintStore.fetch(j[0]).get_data() != img.get_data():
			push_error("image non relue à l'identique : %s" % j[0])
		else:
			print("peinte : ", j[0])
	print("images peintes : %d %s" % [bad, "à refaire" if check else "refaites"])
	get_tree().quit(1 if check and bad > 0 else 0)
