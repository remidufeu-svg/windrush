extends RefCounted
## SURF SHOP : modèles 3D des objets qui ne sont ni planche ni voile (wishbones, ailerons, ailes de foil, wings, casque, gilet),
## pris dans les vrais modèles du jeu (Gear.foil_mesh, WingRig, pièces Helmet et Vest de windsurfer_custom.glb).
## Sert à la fiche produit et à l'outil de rendu des images de cartes. Pas de class_name.
##   ShopModels.is_model(it) ; ShopModels.build(it, holder) -> Node3D

const GearS := preload("res://scripts/player/gear.gd")
const WingRigS := preload("res://scripts/player/wing_rig.gd")
const RiderLookS := preload("res://scripts/player/rider_look.gd")
const SailRigS := preload("res://scripts/player/sail_rig.gd")
const SailDesignS := preload("res://scripts/player/sail_design.gd")
const FinBuildS := preload("res://scripts/player/fin_build.gd")
const BoomBuildS := preload("res://scripts/player/boom_build.gd")


## Charge le GLB du rider en tâche de fond (sans geler la page) pour que la fiche du casque s'ouvre vite.
static func warm() -> void:
	if not ResourceLoader.has_cached(RiderLookS.SCENE):
		ResourceLoader.load_threaded_request(RiderLookS.SCENE)


static func is_model(it: Dictionary) -> bool:
	var k := str(it.get("kind", ""))
	return k == "front" or k == "wing" or k == "helmet" or k == "vest" or k == "cap" or k == "glasses" or k == "boom" or k == "fin"


## Wishbone seul, debout et vu de dessus (tête en haut), aux couleurs du design (voir SailDesign.boom).
## Le gréement ne sert qu'à donner ses cotes : il est libéré tout de suite.
static func boom(holder: Node3D, design: Dictionary) -> MeshInstance3D:
	var rig := SailRigS.new()
	holder.add_child(rig)
	rig.configure(6.3, 0.5, "slalom", 0.5)
	rig.boom_model = int(design.boom_model)
	var mesh := ArrayMesh.new()
	var mat: ShaderMaterial = BoomBuildS.add_surface(mesh, BoomBuildS.make(rig))
	holder.remove_child(rig)
	rig.queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_center(mi)
	holder.add_child(mi)
	BoomBuildS.paint(mat, design, int(design.boom_model), Callable(SailDesignS, "color_of"), SailDesignS.CARBON)
	return mi


## Aileron seul avec son talon, de profil, pointe en bas, avant à droite.
static func fin(holder: Node3D, fin_cm: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = FinBuildS.alone(fin_cm)
	mi.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	_center(mi)
	holder.add_child(mi)
	return mi


static func _center(mi: MeshInstance3D) -> void:
	mi.position = -(mi.basis * mi.get_aabb().get_center())


## Construit le modèle de l'objet sous holder et le renvoie. mine = aux couleurs du joueur, size = taille à montrer.
static func build(it: Dictionary, holder: Node3D, mine: bool = false, size: float = 0.0) -> Node3D:
	match str(it.get("kind", "")):
		"boom":
			var id := str(it.set.boom_model)
			var d: Dictionary = SailDesignS.boom(id)
			if not mine:
				for k in SailDesignS.BOOM_KEYS:
					d[k] = SailDesignS.DEFAULT[k]
			return boom(holder, d)
		"fin":
			return fin(holder, size if size > 0.0 else float(it.set.fin_cm))
		"front":
			var mi := MeshInstance3D.new()
			mi.mesh = GearS.foil_mesh(float(it.area), "wing" if str(it.family) == "Wingfoil" else "wind")
			holder.add_child(mi)
			return mi
		"wing":
			var w: Node3D = WingRigS.build(float(it.area), WingRigS.saved_palette() if mine else {})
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
