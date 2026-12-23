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
	return k == "front" or k == "wing" or k == "helmet" or k == "vest" or k == "cap" or k == "glasses"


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
			# casque et gilet procéduraux (21 déc.) : construits par RiderLook.apply sur le perso,
			# puis on ne garde visible que la pièce (le gilet reste en pose de repos)
			var is_h := str(it.kind) == "helmet"
			var want: String = RiderLookS.ImpactHelmet.NODE if is_h else RiderLookS.ImpactVest.NODE
			var sc := (load(RiderLookS.SCENE) as PackedScene).instantiate() as Node3D
			holder.add_child(sc)
			var look := RiderLookS.DEFAULTS.duplicate()
			look.merge({"helmet": is_h, "helmet_col": "#1c6fd8", "helmet_pat": 1, "helmet_col2": "#f1f1ee",
					"vest": not is_h, "vest_col": "#3c4047", "vest_pat": 1, "vest_col2": "#101114"}, true)
			RiderLookS.apply(sc, look, load("res://shaders/rider_skin.gdshader") as Shader)
			for n in sc.find_children("*", "MeshInstance3D", true, false):
				(n as MeshInstance3D).visible = str(n.name) == want
			return sc
		"cap", "glasses":
			# casquette et lunettes (rider_acc.gd) : posées sur la tête 50, seule la pièce reste visible
			var is_c := str(it.kind) == "cap"
			var want2: String = RiderLookS.RiderAcc.CAP_NODE if is_c else RiderLookS.RiderAcc.GLASSES_NODE
			var sc2 := (load(RiderLookS.SCENE) as PackedScene).instantiate() as Node3D
			holder.add_child(sc2)
			var look2 := RiderLookS.DEFAULTS.duplicate()
			look2.merge({"cap": is_c, "glasses": not is_c}, true)
			RiderLookS.apply(sc2, look2, load("res://shaders/rider_skin.gdshader") as Shader)
			for n in sc2.find_children("*", "MeshInstance3D", true, false):
				(n as MeshInstance3D).visible = str(n.name) == want2
			return sc2
	return null
