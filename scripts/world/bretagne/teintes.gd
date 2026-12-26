extends RefCounted
## Teintes de la végétation de la Bretagne (remi, 26 déc. : « check chaque colori de plante, arbre, tronc, sol et adapte
## pour une cohérence globale, que ça ressemble à la teinte bretonne »).
## Avant : conifères et chênes presque noirs, ajoncs crème, écorce de cyprès orange, à côté d'une lande olive claire.
## Ici chaque matière reçoit la couleur moyenne voulue, dans une même famille : verts olive un peu gris, écorces gris-brun.
## Les feuillages visent la couleur que donnaient les réglages Ctrl+M de remi sur l'ancienne map (map_tune.json du 20 déc. :
## global x famille x matériau, calculés par tune_col). Écorces : même gris, un peu plus brun. Le sol et le sable ne les
## reprennent pas : remi avait refusé le sable rose et l'herbe brune (PR 25).
## Pins plus clairs que cette cible : toujours vus à contre-jour sur le ciel, ils paraissaient noir bleuté.
## À appeler avant cotes.gd (qui copie l'ajonc) et veg_lod.gd (qui convertit les écorces).

## Couleur moyenne (linéaire) de chaque texture sur sa partie opaque : la teinte posée = couleur voulue / moyenne.
const MOYENNES := {
	"pine_needles.png": Vector3(0.055, 0.109, 0.025), "oak_leaves.png": Vector3(0.048, 0.101, 0.017),
	"conifer_spray.png": Vector3(0.031, 0.077, 0.018), "mass_leaves.png": Vector3(0.046, 0.099, 0.016),
	"bramble.png": Vector3(0.094, 0.162, 0.059), "shrub_leaves.png": Vector3(0.069, 0.150, 0.017),
	"oyat.png": Vector3(0.303, 0.357, 0.130), "ivy_leaves.png": Vector3(0.097, 0.138, 0.066),
	"gorse.png": Vector3(0.043, 0.096, 0.015),          # tiges seules, sans les fleurs
	"bark_oak_c.jpg": Vector3(0.221, 0.214, 0.194), "bark_cypress_c.jpg": Vector3(0.253, 0.192, 0.082),
}
## Préfixe des lots -> [feuillage voulu (sRGB), ombrage moyen des sommets, écorce voulue (sRGB), lumière à travers].
const ESSENCES := {
	"Pins": [Color(0.45, 0.47, 0.23), Vector3(0.87, 0.93, 0.86), Color(0.38, 0.33, 0.29), 0.60],
	"PinsIsoles": [Color(0.45, 0.47, 0.23), Vector3(0.87, 0.93, 0.86), Color(0.42, 0.38, 0.35), 0.60],
	"Chenes": [Color(0.36, 0.40, 0.22), Vector3(0.78, 0.88, 0.96), Color(0.43, 0.40, 0.37), 0.30],
	"Cypres": [Color(0.29, 0.33, 0.21), Vector3(0.71, 0.86, 0.99), Color(0.43, 0.38, 0.35), 0.18],
	"Sapins": [Color(0.27, 0.32, 0.20), Vector3(0.60, 0.74, 0.91), Color(0.38, 0.34, 0.31), 0.22],
	"Masse": [Color(0.33, 0.36, 0.22), Vector3(0.65, 0.68, 0.71), Color(0.36, 0.33, 0.29), 0.35],
	"Ajonc": [Color(0.33, 0.37, 0.21), Vector3(0.84, 0.81, 0.75), Color(0.33, 0.28, 0.24), 0.25],
	"Ronces": [Color(0.35, 0.39, 0.23), Vector3(0.85, 0.86, 0.85), Color(0.32, 0.26, 0.22), 0.25],
	"Buissons": [Color(0.33, 0.37, 0.20), Vector3(0.98, 0.87, 0.52), Color(0.34, 0.30, 0.26), 0.25],
	"Oyats": [Color(0.55, 0.51, 0.31), Vector3(0.90, 0.93, 0.90), Color(0.38, 0.33, 0.29), 0.15],
	"Branchages": [Color(0.32, 0.36, 0.20), Vector3.ONE, Color(0.44, 0.40, 0.35), 0.3],
}
const LIERRE := Color(0.32, 0.36, 0.21)
const FLEUR_AJONC := Color(0.68, 0.62, 0.27, 0.35)       # jaune d'or passé ; alpha = part des fleurs gardée

static func appliquer(scene: Node) -> void:
	var vus := {}
	for groupe: String in ["Pins", "Feuillus", "Masses", "Ajoncs", "Oyats", "Branchages"]:
		var racine := scene.get_node_or_null(groupe)
		if racine == null:
			continue
		for n: Node in racine.find_children("*", "GeometryInstance3D", true, false):
			var e: Array = ESSENCES.get(String(n.name).get_slice("_", 0), [])
			var maille: Mesh = null
			if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
				maille = (n as MultiMeshInstance3D).multimesh.mesh
			elif n is MeshInstance3D:
				maille = (n as MeshInstance3D).mesh
			if e.is_empty() or maille == null:
				continue
			for i in maille.get_surface_count():
				var m := maille.surface_get_material(i)
				if m != null and not vus.has(m):
					vus[m] = true
					_teinte(m, e)

static func _teinte(m: Material, e: Array) -> void:
	if m is StandardMaterial3D:
		var moy := _moyenne((m as StandardMaterial3D).albedo_texture)
		if moy != Vector3.ZERO:
			var c := _lin(e[2]) / moy
			(m as StandardMaterial3D).albedo_color = Color(c.x, c.y, c.z).linear_to_srgb()
		return
	var s := m as ShaderMaterial
	if s == null or not s.get_shader_parameter("tex") is Texture2D:
		return
	var tex: Texture2D = s.get_shader_parameter("tex")
	var moyenne := _moyenne(tex)
	if moyenne == Vector3.ZERO:
		return
	var lierre := tex.resource_path.get_file() == "ivy_leaves.png"
	s.set_shader_parameter("tone", _lin(LIERRE if lierre else e[0]) / (moyenne * (Vector3.ONE * 0.88 if lierre else e[1])))
	s.set_shader_parameter("desat", 0.0)
	s.set_shader_parameter("lift", 0.0)
	s.set_shader_parameter("sss", e[3])
	if tex.resource_path.get_file() == "gorse.png":
		s.set_shader_parameter("fleur", FLEUR_AJONC)

static func _moyenne(t: Texture2D) -> Vector3:
	return MOYENNES.get(t.resource_path.get_file(), Vector3.ZERO) if t != null else Vector3.ZERO

static func _lin(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)
