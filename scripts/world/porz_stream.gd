extends Node
## Port Gwen : décharge ce qui n'est pas affiché. Chaque couche de décor (arbres, rochers, branchages) est
## retirée de l'arbre de scène quand sa boîte englobante est hors de sa plage de visibilité (plus de culling,
## d'ombres ni de dessin pour elle) et remise quand la caméra s'en approche. Les couches LOD proches ne
## restent donc en scène que près du joueur, les couches lointaines que loin. Plusieurs caméras
## (écran partagé) : une couche reste chargée si une seule caméra en a besoin.
## Les noeuds cachés par les options (veg_*, rocks_coast) restent gérés par terrain.gd.

const GROUPS := ["Pins", "Feuillus", "Masses", "Ajoncs", "Oyats", "Branchages", "Rochers", "Chaos", "Fourres"]
const PAD := 60.0          # marge de base (m), ajoutée à la marge de fondu de chaque couche
# (une couche ne doit être retirée/ajoutée qu'une fois son fondu terminé, sinon c'est un pop)
const SplitScreen := preload("res://scripts/game/split_screen.gd")
const STEP := 0.25         # s entre deux passes
const MOVE := 6.0          # m : pas de nouvelle passe tant que la caméra n'a pas bougé de plus

var _items: Array = []     # [noeud, parent, aabb, begin, end]
var _loaded := {}          # noeud -> bool
var _t := 0.0
var _last: Array = []

func setup(scene: Node) -> void:
	for g in GROUPS:
		var root := scene.get_node_or_null(g)
		if root == null:
			continue
		for c in root.get_children():
			if c is MultiMeshInstance3D:
				var m := c as MultiMeshInstance3D
				var ab := m.global_transform * m.multimesh.get_aabb()
				# le moteur mesure la plage depuis le centre de la boîte, _dist depuis son bord : on ajoute l'écart
				_items.append([m, root, ab, m.visibility_range_begin, m.visibility_range_end,
					PAD + m.visibility_range_begin_margin + ab.size.length() * 0.5, PAD + m.visibility_range_end_margin])
				_loaded[m] = true
	set_process(true)

## Caméras qui filment la map : celle de l'écran, ou les deux de l'écran partagé. Aucune sous un menu opaque.
## (Avant : tout l'arbre de scène fouillé quatre fois par seconde, et les caméras des studios 3D des menus comptées.)
func _cams() -> Array:
	var out: Array = []
	var sp: Node = SplitScreen.live
	var views: Array = [get_viewport()]
	if sp != null and sp.active:
		views = sp._vp
	for v: Viewport in views:
		var c := v.get_camera_3d() if not v.disable_3d else null
		if c != null:
			out.append(c.global_position)
	return out

func _process(dt: float) -> void:
	_t += dt
	if _t < STEP:
		return
	_t = 0.0
	var cams := _cams()
	if cams.is_empty():
		return
	if _last.size() == cams.size():
		var moved := false
		for i in cams.size():
			if (cams[i] as Vector3).distance_to(_last[i]) > MOVE:
				moved = true
		if not moved:
			return
	_last = cams.duplicate()
	for it in _items:
		var node: MultiMeshInstance3D = it[0]
		if not is_instance_valid(node):
			continue
		var ab: AABB = it[2]
		var want := false
		for cp: Vector3 in cams:
			var d := _dist(ab, cp)
			var b: float = it[3]
			var e: float = it[4]
			# charge : bien avant le début du fondu d'entrée ; décharge : bien après la fin du fondu de sortie
			if d + float(it[5]) >= b and (e <= 0.0 or d - float(it[6]) <= e):
				want = true
				break
		if want and not _loaded[node]:
			(it[1] as Node).add_child(node)
			_loaded[node] = true
		elif not want and _loaded[node]:
			(it[1] as Node).remove_child(node)
			_loaded[node] = false

static func _dist(ab: AABB, p: Vector3) -> float:
	var q := p.clamp(ab.position, ab.end)
	return q.distance_to(p)

func _exit_tree() -> void:
	# les couches retirées de l'arbre ne sont plus libérées par la scène : on le fait ici
	for it in _items:
		var n: Node = it[0]
		if is_instance_valid(n) and not _loaded.get(n, true):
			n.free()
