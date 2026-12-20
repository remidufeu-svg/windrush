extends RefCounted
## SURF SHOP : modèles 3D des objets qui ne sont ni planche ni voile (ailes de foil, wings, casque, gilet),
## pris dans les vrais modèles du jeu (Gear.foil_mesh, WingRig, pièces Helmet et Vest de windsurfer_custom.glb).
## Sert à la fiche produit et à l'outil de rendu des images de cartes. Pas de class_name.
##   ShopModels.is_model(it) ; ShopModels.build(it, holder) -> Node3D

const GearS := preload("res://scripts/player/gear.gd")
const WingRigS := preload("res://scripts/player/wing_rig.gd")
const RiderLookS := preload("res://scripts/player/rider_look.gd")


## Charge le GLB du rider en tâche de fond (sans geler la page) pour que la fiche du casque s'ouvre vite.
static func warm() -> void:
	if not ResourceLoader.has_cached(RiderLookS.SCENE):
		ResourceLoader.load_threaded_request(RiderLookS.SCENE)


static func is_model(it: Dictionary) -> bool:
	var k := str(it.get("kind", ""))
	return k == "front" or k == "wing" or k == "helmet" or k == "vest"


## Construit le modèle de l'objet sous holder et le renvoie.
static func build(it: Dictionary, holder: Node3D) -> Node3D:
	match str(it.get("kind", "")):
		"front":
			var mi := MeshInstance3D.new()
			mi.mesh = GearS.foil_mesh(float(it.area), "wing" if str(it.family) == "Wingfoil" else "wind")
			holder.add_child(mi)
			return mi
		"wing":
			var w: Node3D = WingRigS.build(float(it.area))
			holder.add_child(w)
			return w
		"helmet", "vest":
			var want := "Helmet" if str(it.kind) == "helmet" else "Vest"
			var sc := (load(RiderLookS.SCENE) as PackedScene).instantiate() as Node3D
			holder.add_child(sc)
			var look := RiderLookS.DEFAULTS.duplicate()
			look.merge({"helmet": true, "helmet_col": "#1c6fd8", "vest": true, "vest_col": "#f07a1a"}, true)
			var sh := load("res://shaders/rider_skin.gdshader") as Shader
			# le gilet est désactivé dans le jeu (RiderLook.VEST_ON) : on pose ses couleurs ici, comme apply()
			for n in sc.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				mi.visible = str(mi.name) == want
				if not mi.visible:
					continue
				var ref: Dictionary = RiderLookS._ref(want)
				for i in mi.mesh.get_surface_count():
					var m: ShaderMaterial = RiderLookS._make_mat(mi.mesh.surface_get_material(i), sh)
					if m != null:
						mi.set_surface_override_material(i, m)
						RiderLookS._set_colors(m, want, ref, look)
			return sc
	return null
