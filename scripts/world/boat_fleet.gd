extends RefCounted
## Flotte de bateaux low poly (pack de remi, 19 déc.) : GLB res://assets/boats/<nom>.glb, échelle réelle en mètres,
## proue vers -Z, centrés en x/z, flottaison à y = 0. Remplace boat_kit.gd (procédural, abandonné) aux mouillages.
## API proche de boat_kit : plan() choisit un modèle par emplacement, place() pose bateau + bouée, swing() / roll() animent.

## L = longueur, B = largeur hors tout, mast = hauteur du mât (0 = pas de voile), amp = roulis max (rad), w = pulsation du roulis
const MODELS := {
	"voilier": {"L": 12.34, "B": 3.37, "mast": 19.0, "amp": 0.05, "w": 0.8},
	"catamaran": {"L": 12.95, "B": 6.86, "mast": 20.0, "amp": 0.025, "w": 0.9},
	"trimaran": {"L": 11.12, "B": 8.5, "mast": 17.0, "amp": 0.025, "w": 0.9},
	"yacht": {"L": 42.0, "B": 8.67, "mast": 0.0, "amp": 0.012, "w": 0.55},
	"snsm": {"L": 14.5, "B": 4.4, "mast": 0.0, "amp": 0.04, "w": 0.9},
	"deux_moteurs": {"L": 10.7, "B": 3.63, "mast": 0.0, "amp": 0.05, "w": 1.1},
	"zodiac_a": {"L": 6.6, "B": 2.88, "mast": 0.0, "amp": 0.07, "w": 1.3},
	"zodiac_b": {"L": 3.66, "B": 2.04, "mast": 0.0, "amp": 0.08, "w": 1.4},
}
## Nombre de coloris par modèle : fichiers res://assets/boats/<nom>_<n>.glb (n de 1 à N), textures régénérées par Meshy, désaturées
const VARIANTS := {"voilier": 3, "catamaran": 2, "trimaran": 2, "yacht": 1, "snsm": 1, "deux_moteurs": 2, "zodiac_a": 1, "zodiac_b": 2}
## Pneumatiques : plancher sous la flottaison du modèle, l'eau remplissait le bateau ; on les fait flotter plus haut (m)
const LIFT := {"zodiac_a": 0.3, "zodiac_b": 0.35}
const BUOY_GAP := 1.3   # m entre l'étrave et la bouée de mouillage
const BUOY_COLORS := [Color(0.88, 0.86, 0.8), Color(0.86, 0.45, 0.12), Color(0.85, 0.72, 0.16), Color(0.75, 0.2, 0.16), Color(0.15, 0.3, 0.55)]

static var _scenes := {}

static func scene(nm: String, v := 0) -> PackedScene:
	var key := "%s_%d" % [nm, v + 1]
	if not _scenes.has(key):
		var ps: PackedScene = null
		var path := "res://assets/boats/%s.glb" % key
		ps = _load_glb(path)
		if ps == null:
			# fichier absent ou pas encore importé par Godot : on essaie les autres coloris, sinon null (cf. instance)
			for k in int(VARIANTS.get(nm, 1)):
				ps = _load_glb("res://assets/boats/%s_%d.glb" % [nm, k + 1])
				if ps != null:
					break
			if ps == null:
				push_warning("boat_fleet : modèle introuvable ou non importé : " + path)
		_scenes[key] = ps
	return _scenes[key]

## Charge un GLB : import Godot si disponible, sinon lecture directe du fichier (GLB pas encore importé : projet ouvert sans
## passage par l'éditeur). Renvoie null si le fichier manque ou est illisible.
static func _load_glb(path: String) -> PackedScene:
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is PackedScene:
			return r
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		return null
	var root := doc.generate_scene(st)
	if root == null:
		return null
	var ps := PackedScene.new()
	if ps.pack(root) != OK:
		root.free()
		return null
	root.free()
	return ps

## Instance d'un modèle (racine Node3D), sans ombre portée, portée de visibilité limitée.
## Si le GLB manque ou n'est pas importé, une caisse grise aux dimensions du bateau sert de remplaçant.
static func instance(nm: String, vis_end := 1400.0, v := 0) -> Node3D:
	var ps := scene(nm, v)
	if ps == null:
		return _placeholder(nm)
	var n: Node3D = ps.instantiate()
	_tune(n, vis_end)
	return n

static func _placeholder(nm: String) -> Node3D:
	var md: Dictionary = MODELS.get(nm, MODELS["deux_moteurs"])
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var h := maxf(1.0, float(md.B) * 0.35)
	bm.size = Vector3(float(md.B), h, float(md.L))
	mi.mesh = bm
	mi.position = Vector3(0.0, h * 0.5 - 0.3, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.75, 0.73)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root

static func _tune(n: Node, vis_end: float) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_range_end = vis_end
		g.visibility_range_end_margin = 120.0
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for c in n.get_children():
		_tune(c, vis_end)

## Un nom de modèle par emplacement. list = Porz.boat_shadows() : [Vector4(x, z, ..), Vector4(long, larg, mât, 0)].
## Voiliers aux emplacements à mât (quelques catamarans et trimarans), semi-rigides et vedettes aux autres,
## un seul yacht (l'emplacement le plus isolé) et un seul bateau SNSM (le deuxième plus isolé).
static func plan(list: Array, sd: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var out: Array = []
	var sail: Array = []
	var power: Array = []
	for i in list.size():
		out.append("voilier")
		if list[i][1].z > 0.0:
			sail.append(i)
		else:
			power.append(i)
	# multicoques : 1 de chaque, 2 si assez d'emplacements (coût : 17 à 21 k triangles pièce)
	sail.shuffle()
	var nmulti := 2 if sail.size() >= 8 else 1
	for k in mini(nmulti, sail.size()):
		out[sail[k]] = "catamaran"
	for k in mini(nmulti, maxi(sail.size() - nmulti, 0)):
		out[sail[nmulti + k]] = "trimaran"
	# bateaux à moteur : taille d'origine du bateau cuit pour choisir le petit ou le grand
	for i in power:
		var ln: float = list[i][1].x
		if ln < 5.8:
			out[i] = "zodiac_b" if rng.randf() < 0.6 else "zodiac_a"
		else:
			out[i] = "deux_moteurs" if rng.randf() < 0.6 else "zodiac_a"
	# isolement = distance au plus proche voisin
	var iso: Array = []
	for i in power:
		var pi := Vector2(list[i][0].x, list[i][0].y)
		var dmin := 1.0e9
		for j in list.size():
			if j != i:
				dmin = minf(dmin, pi.distance_to(Vector2(list[j][0].x, list[j][0].y)))
		iso.append([dmin, i])
	iso.sort_custom(func(a, b): return a[0] > b[0])
	if iso.size() > 0:
		out[iso[0][1]] = "yacht"
	if iso.size() > 1:
		out[iso[1][1]] = "snsm"
	return out

## Crée un bateau au mouillage : racine posée sur la BOUÉE, coque amarrée derrière (sous le vent), pivot autour de la bouée.
## Renvoie {root, hull, buoy, phase, amp, w, L, B, mast, d, name}.
static func place(parent: Node3D, nm: String, pos: Vector2, yaw: float, sd: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var md: Dictionary = MODELS[nm]
	var d: float = float(md.L) * 0.5 + BUOY_GAP
	var bp := pos + Vector2(-sin(yaw), -cos(yaw)) * d
	var root := Node3D.new()
	root.name = "Mouillage_%s" % nm
	root.position = Vector3(bp.x, 0.0, bp.y)
	root.rotation.y = yaw
	parent.add_child(root)
	var hull := Node3D.new()
	hull.name = "Coque"
	hull.position = Vector3(0.0, 0.0, d)
	root.add_child(hull)
	var variant: int = rng.randi() % int(VARIANTS[nm])
	var model := instance(nm, 1400.0, variant)
	model.position.y = float(LIFT.get(nm, 0.0))
	hull.add_child(model)
	# bouée de mouillage
	var bo := MeshInstance3D.new()
	bo.name = "Bouee"
	var sm := SphereMesh.new()
	sm.radius = 0.42
	sm.height = 0.84
	sm.radial_segments = 14
	sm.rings = 7
	bo.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = BUOY_COLORS[rng.randi() % BUOY_COLORS.size()]
	bm.roughness = 0.55
	bo.material_override = bm
	bo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bo.visibility_range_end = 900.0
	root.add_child(bo)
	# aussière : de l'étrave à la bouée
	var pa := Vector3(0.0, 0.5, 1.1)
	var pb := Vector3(0.0, 0.3, 0.0)
	var rope := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.014
	cm.bottom_radius = 0.014
	cm.height = pa.distance_to(pb)
	cm.radial_segments = 4
	cm.rings = 1
	rope.mesh = cm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.12, 0.11, 0.1)
	rm.roughness = 0.9
	rope.material_override = rm
	rope.position = (pa + pb) * 0.5
	rope.rotation.x = atan2(pa.z - pb.z, pa.y - pb.y)
	rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rope.visibility_range_end = 250.0
	root.add_child(rope)
	return {"root": root, "hull": hull, "buoy": bo, "phase": rng.randf() * TAU, "amp": md.amp, "w": md.w,
		"L": md.L, "B": md.B, "mast": md.mast, "d": d, "name": nm, "variant": variant}

## Le bateau est tiré par le vent contre sa bouée : proue au vent (wind_from = direction d'où vient le vent,
## repère x/z), avec un lent balancement ; virage limité à 0,12 rad/s. snap = placement immédiat.
static func swing(e: Dictionary, wind_from: Vector2, t: float, dt: float, snap := false) -> void:
	if wind_from.length() < 0.001:
		return
	var root: Node3D = e.root
	var target := atan2(-wind_from.x, -wind_from.y) + 0.16 * sin(t * 0.31 + e.phase) + 0.07 * sin(t * 0.83 + e.phase * 2.3)
	if snap:
		root.rotation.y = target
	else:
		root.rotation.y += clampf(angle_difference(root.rotation.y, target), -0.12 * dt, 0.12 * dt)

## Roulis lent (appeler depuis _process, t en secondes).
static func roll(e: Dictionary, t: float) -> void:
	var hull: Node3D = e.hull
	var w: float = e.w
	hull.rotation.z = sin(t * w + e.phase) * e.amp
	hull.rotation.x = sin(t * w * 0.63 + e.phase * 1.7) * e.amp * 0.3
	var bo: Node3D = e.buoy
	bo.position.y = sin(t * 1.3 + e.phase) * 0.05
