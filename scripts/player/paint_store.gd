extends RefCounted
## Images peintes pixel par pixel en GDScript (ponts, carènes, foils, marquages de voile), livrées toutes
## faites dans res://assets/textures/painted : sans elles, la première ouverture de CUSTOM ou du matériel
## wingfoil bloquait le jeu une dizaine de secondes, et de nouveau après chaque retouche de gear.gd.
## Chaque image porte l'empreinte du code qui l'a peinte. Ce code change : l'image livrée est ignorée,
## Gear repeint et garde le résultat dans user://cache. Pour refaire les images livrées :
##   godot --headless --path . res://tools/paint_bake.tscn
## Pas de class_name : const PaintStore := preload("res://scripts/player/paint_store.gd").

const DIR := "res://assets/textures/painted"
const SOURCES := ["res://scripts/player/gear.gd", "res://scripts/player/sail_design.gd"]
## Fonctions qui peignent une image passée à Gear.paint_cached.
const ROOTS := ["_at_default_shape", "_deck_image", "_bottom_image", "_rocket_deck_image", "_foil_wing_mask", "_foil_mast_mask",
	"_foil_deck_mask", "_foil_deck_over", "_foil_bottom_mask", "_foil_bottom_over",
	"_wingb_deck_mask", "_wingb_deck_over", "_wingb_bottom_mask", "_wingb_bottom_over", "_paint_base"]

static var _sig := ""


## Empreinte du code de peinture : les fonctions de ROOTS et tout ce qu'elles appellent dans SOURCES.
## Le reste de ces fichiers peut donc changer sans rien faire repeindre. "" dans un jeu exporté (pas de
## texte source) : les images livrées font foi.
static func signature() -> String:
	if _sig != "":
		return _sig
	var blocks := {}
	for p: String in SOURCES:
		var sc := load(p) as Script
		if sc == null or sc.source_code == "":
			return ""
		_split(sc.source_code, blocks)
	var word := RegEx.create_from_string("[A-Za-z_]\\w*")
	# un chemin n'est pas un appel : « res://scripts/player/... » ne désigne pas la fonction player()
	var path := RegEx.create_from_string("\"res://[^\"]*\"")
	var seen := {}
	var todo: Array = ROOTS.duplicate()
	while not todo.is_empty():
		var n: String = todo.pop_back()
		if seen.has(n) or not blocks.has(n):
			continue
		seen[n] = true
		for m in word.search_all(path.sub(blocks[n], "", true)):
			todo.append(m.get_string())
	var names := seen.keys()
	names.sort()
	var all := ""
	for n: String in names:
		all += blocks[n]
	_sig = all.md5_text().substr(0, 10)
	return _sig


## Découpe un script en déclarations de premier niveau (nom -> texte, sans les commentaires).
static func _split(src: String, out: Dictionary) -> void:
	var head := RegEx.create_from_string("^(?:static )?(?:func|const|var) (\\w+)")
	var cur := ""
	for raw in src.split("\n"):
		var line := raw.strip_edges(false, true)
		var bare := line.strip_edges()
		if bare == "" or bare.begins_with("#"):
			continue
		if line == bare and not (line[0] in ["]", "}", ")"]):
			var m := head.search(line)
			cur = m.get_string(1) if m != null else ""
		if cur != "":
			out[cur] = str(out.get(cur, "")) + line + "\n"


static func path_of(tag: String) -> String:
	return DIR.path_join(tag + ".res")


## Image livrée, ou null si elle manque ou si le code de peinture a changé depuis.
static func fetch(tag: String) -> Image:
	var path := path_of(tag)
	if not ResourceLoader.exists(path):
		return null
	var r := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if r == null or not r.has_meta("webp"):
		return null
	var sig := signature()
	if sig != "" and str(r.get_meta("sig", "")) != sig:
		return null
	var img := Image.new()
	if img.load_webp_from_buffer(r.get_meta("webp")) != OK:
		return null
	img.convert(int(r.get_meta("format")))
	if bool(r.get_meta("mipmaps")):
		img.generate_mipmaps()
	return img


## Écrit une image livrée (tools/paint_bake.gd) : WebP sans perte, relu au pixel près.
static func store(tag: String, img: Image) -> Error:
	var base := img.duplicate() as Image
	base.clear_mipmaps()
	var r := Resource.new()
	r.set_meta("webp", base.save_webp_to_buffer(false))
	r.set_meta("format", img.get_format())
	r.set_meta("mipmaps", img.has_mipmaps())
	r.set_meta("sig", signature())
	return ResourceSaver.save(r, path_of(tag))
