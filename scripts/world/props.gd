class_name Props
extends Node3D
## Décor simple et cohérent : phare sur l'îlot, club de voile (murs blancs, ardoise, volets bleus),
## cale de mise à l'eau, ponton sur pieux, blocs de granit, mât à pavillon qui indique le vent.

const PONTON_X := -110.0
const PONTON_Z0 := 14.0
const PONTON_Z1 := -72.0
const CLUB := Vector3(-165.0, 0.0, 72.0)
const BeaconKit := preload("res://scripts/world/beacon_kit.gd")
const OffshoreWind := preload("res://scripts/world/offshore_wind.gd")
const BeaconRocks := preload("res://scripts/world/beacon_rocks.gd")
const BeaconMussels := preload("res://scripts/world/beacon_mussels.gd")
const BoatFleet := preload("res://scripts/world/boat_fleet.gd")   # lot bateaux_c
const TideBuoy := preload("res://scripts/world/tide_buoy.gd")     # bouées géantes TIDE BULL
const Phares := preload("res://scripts/world/phares.gd")          # feux tournants des phares

var terrain: Terrain
var flag: MeshInstance3D
var flag_mat: ShaderMaterial
## Obstacles pour la planche : segments (a, b, demi-largeur, hauteur du dessus)
var obstacles: Array = []
## Obstacles mobiles (bateaux au mouillage qui pivotent, zodiacs) : mêmes entrées que obstacles, mises à jour en place chaque
## frame par leur propriétaire. Lus par windsurfer.gd en plus de obstacles_near (lot bateaux_collision_a).
var dyn_obstacles: Array = []
var parcours: Node3D = null       # parcours TIDE BULL (map Bretagne), voir tide_bull_parcours.gd
var tide: TideBuoy                # bouées gonflables TIDE BULL (Port Gwen), voir tide_buoy.gd
var farm: OffshoreWind            # parc éolien offshore (Port Gwen), voir offshore_wind.gd
## Grille des obstacles (cases de OBS_CELL m), refaite quand la liste change de taille :
## Port Gwen en compte des milliers (chaque bloc qui sort de l'eau).
const OBS_CELL := 40.0
const _NO_OBS: Array = []
var _obs_grid := {}
var _obs_n := -1

## Obstacles dont l'emprise touche la case de (x, z) (marge de 3 m comprise).
func obstacles_near(x: float, z: float) -> Array:
	if _obs_n != obstacles.size():
		_obs_grid.clear()
		_obs_n = obstacles.size()
		for o: Array in obstacles:
			var a: Vector2 = o[0]
			var b: Vector2 = o[1]
			var r: float = float(o[2]) + 3.0
			var c0 := Vector2i(floori((minf(a.x, b.x) - r) / OBS_CELL), floori((minf(a.y, b.y) - r) / OBS_CELL))
			var c1 := Vector2i(floori((maxf(a.x, b.x) + r) / OBS_CELL), floori((maxf(a.y, b.y) + r) / OBS_CELL))
			for cx in range(c0.x, c1.x + 1):
				for cz in range(c0.y, c1.y + 1):
					var key := Vector2i(cx, cz)
					if not _obs_grid.has(key):
						_obs_grid[key] = []
					_obs_grid[key].append(o)
	return _obs_grid.get(Vector2i(floori(x / OBS_CELL), floori(z / OBS_CELL)), _NO_OBS)

func _mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

## Matériau PBR d'un emplacement (assets/textures/<slot>), teinté ; couleur unie si absent.
## Triplanaire en coordonnées monde : pas de déformation sur les blocs mis à l'échelle.
func _pbr(slot: String, tint: Color, rough := 0.85, uv := 0.5) -> StandardMaterial3D:
	var m := _mat(tint, rough)
	var p := Terrain.load_pbr(slot)
	if p.has("albedo"):
		m.albedo_texture = p["albedo"]
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_triplanar_sharpness = 4.0
		m.uv1_scale = Vector3(uv, uv, uv)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if p.has("normal"):
		m.normal_enabled = true
		m.normal_texture = p["normal"]
		m.normal_scale = 0.9
	if p.has("rough"):
		m.roughness_texture = p["rough"]
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
		m.roughness = 1.0
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	add_child(mi)
	return mi

func _cyl(top: float, bottom: float, h: float, pos: Vector3, mat: Material, segs := 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

func build(p_terrain: Terrain) -> void:
	terrain = p_terrain
	if Terrain.is_porz():
		# Porz Gwenn : rochers, bâti, phare, sémaphore et décor sont dans la scène précalculée
		# (Terrain._build_porz) ; ici les balises qui suivent la houle et les obstacles
		_danger_buoys()
		obstacles = Terrain.PG.obstacles()
		_wind_farm()
		if Terrain.is_bretagne():
			_bretagne()
			_bretagne_ruines()
		else:
			TideBuoy.spots_override = []
			_moored_boats()
		tide = TideBuoy.new()
		tide.name = "BoueesTideBull"
		add_child(tide)
		tide.build()
		return
	if Terrain.is_hookoka():
		# Hookoka : ni phare ni granit ; rochers de lave noire pointus, hautes herbes, balises des passes
		_lava_rocks()
		_tall_grass()
		_danger_buoys()
		return
	if Terrain.is_dakala():
		# Dakala : pas de phare ni de granit ; balises sur les bancs et à la passe, bouées dans le lagon
		_danger_buoys()
		_swim_buoys()
		return
	_lighthouse()
	_slipway()
	_boulders()
	# mât de pavillon du club retiré avec le club (update_flag ignore un drapeau absent)
	_danger_buoys()
	_swim_buoys()
	# barges flottantes retirées (remi, 11 déc.) : _barges() n'est plus appelé

# --- Bateaux au mouillage (lot bateaux_c, 19 déc.) -------------------------------------------------
# Remplace les bateaux cuits dans la carte (noeud "Bateaux" du bake, masqué ici) : bateaux low poly du pack de remi
# (boat_fleet.gd, GLB res://assets/boats) posés aux mêmes endroits (Porz.boat_shadows()), proue au vent,
# pivotant autour de leur bouée.
var _moored: Array = []
var pontons: Node3D = null       # Bretagne : pontons.gd
var _moored_clock := 0.0

## Bretagne : parcours TIDE BULL, bateaux des deux mouillages (ils tournent avec le vent), bateaux à quai
## et blockhaus en ruine.
func _bretagne() -> void:
	var tp: GDScript = load("res://scripts/world/bretagne/tide_bull_parcours.gd")
	TideBuoy.spots_override = tp.call("buoy_spots")
	parcours = tp.call("build")
	add_child(parcours)
	obstacles.append_array(tp.call("obstacles"))
	var bk: GDScript = load("res://scripts/world/bretagne/bunkers.gd")
	add_child(bk.call("build", terrain.height))
	obstacles.append_array(bk.call("obstacles", terrain.height))
	var bh: GDScript = load("res://scripts/world/bretagne/bouchots_huitres.gd")
	var mo: Node3D = bh.call("build_mouillages")
	add_child(mo)
	for n in [mo] + mo.find_children("*", "Node3D", true, false):
		if "wind_fn" in n:
			n.set("wind_fn", Settings.wind_from_dir)
			n.set("height_fn", _sea_height)
	dyn_obstacles.append_array(bh.call("dyn_obstacles", mo))
	# grands pontons en bois des deux ports et leurs bateaux. La carte précalculée garde les obstacles des
	# anciens pontons flottants : on les retire.
	var pt: GDScript = load("res://scripts/world/bretagne/pontons.gd")
	pt.call("clean_map", terrain.porz_scene)
	pontons = pt.call("build")
	var po := Vector3(Terrain.PG_BRETAGNE.PORT.x, 0.0, Terrain.PG_BRETAGNE.PORT.y)
	pontons.position = po
	add_child(pontons)
	obstacles = obstacles.filter(func(o: Array) -> bool: return o.size() < 5 or String(o[4]) != "Touché le ponton")
	for o: Array in pt.call("obstacles"):
		obstacles.append([o[0] + Terrain.PG_BRETAGNE.PORT, o[1] + Terrain.PG_BRETAGNE.PORT, o[2], o[3], o[4]])
	var kinds := ["deux_moteurs", "voilier", "zodiac_a"]
	var i := 0
	for b in load("res://scripts/world/bretagne/digue_ports.gd").call("moorings"):
		var nm: String = kinds[i % kinds.size()]
		var md: Dictionary = BoatFleet.MODELS[nm]
		var p: Vector2 = b[0] + Terrain.PG_BRETAGNE.PORT
		var bo := BoatFleet.instance(nm, 700.0, i % 2)
		bo.position = Vector3(p.x, float(BoatFleet.LIFT.get(nm, 0.0)), p.y)
		bo.rotation.y = float(b[1])
		add_child(bo)
		var hb := float(md.B) * 0.5
		var f := Vector2(-sin(float(b[1])), -cos(float(b[1]))) * maxf(float(md.L) * 0.5 - hb, 0.05)
		obstacles.append([p - f, p + f, hb, 0.8 + float(md.B) * 0.2, "Dans un bateau !"])
		i += 1

## Hauteur de la mer (les bateaux au mouillage montent avec elle) ; 0 tant que le jeu n'est pas prêt.
func _sea_height(p: Vector2) -> float:
	var m := get_parent()
	var waves = m.get("waves") if m != null else null
	return waves.height(p.x, p.y, float(m.get("time_s"))) if waves != null else 0.0

func _moored_boats() -> void:
	var list: Array = Terrain.PG.boat_shadows()
	var names: Array = BoatFleet.plan(list, 4417)
	var root := Node3D.new()
	root.name = "Mouillages"
	add_child(root)
	var wf := Settings.wind_from_dir()
	for i in list.size():
		var a: Vector4 = list[i][0]
		var e := BoatFleet.place(root, names[i], Vector2(a.x, a.y), 0.0, 700 + i)
		BoatFleet.swing(e, wf, 0.0, 0.0, true)
		var md: Dictionary = BoatFleet.MODELS[names[i]]
		var hb := float(md.B) * 0.5
		e["obs"] = [Vector2.ZERO, Vector2.ZERO, hb, 0.8 + float(md.B) * 0.2, "Dans un bateau !"]
		e["obs_hl"] = maxf(float(md.L) * 0.5 - hb, 0.05)
		_sync_moored_obs(e)
		dyn_obstacles.append(e["obs"])
		_moored.append(e)
	_hide_baked_boats.call_deferred()

## Capsule de collision de la coque (axe proue-poupe), recalée sur la position et le cap du bateau.
func _sync_moored_obs(e: Dictionary) -> void:
	var root: Node3D = e.root
	var yaw := root.rotation.y
	var d: float = e.d
	var c := Vector2(root.position.x + sin(yaw) * d, root.position.z + cos(yaw) * d)
	var f := Vector2(-sin(yaw), -cos(yaw)) * float(e.obs_hl)
	var o: Array = e.obs
	o[0] = c - f
	o[1] = c + f

func _hide_baked_boats() -> void:
	for _i in 4:
		await get_tree().process_frame
	var n := get_tree().root.find_child("Bateaux", true, false)
	if n is Node3D:
		(n as Node3D).visible = false

var _moored_frame := 0
func _update_moored(delta: float) -> void:
	if _moored.is_empty() or not visible:
		return
	_moored_frame += 1
	_moored_clock += delta
	var wf := Settings.wind_from_dir()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_p := cam.global_position if cam != null else Vector3.INF
	var n := 0
	for e in _moored:
		# perfs (26 déc.) : roulis lent, une image sur 3 au-delà de 60 m, sur 8 au-delà de 250 m ou derrière la caméra
		n += 1
		var acc: float = float(e.get("lod_acc", 0.0)) + delta
		if cam != null:
			var bp: Vector3 = (e.root as Node3D).position
			var d2 := bp.distance_squared_to(cam_p)
			var every := 1
			if d2 > 3600.0:
				every = 8 if d2 > 62500.0 or cam.is_position_behind(bp) else 3
			if every > 1 and (_moored_frame + n) % every != 0:
				e["lod_acc"] = acc
				continue
		e["lod_acc"] = 0.0
		BoatFleet.swing(e, wf, _moored_clock, acc)
		BoatFleet.roll(e, _moored_clock)
		_sync_moored_obs(e)

## Bretagne : base sous-marine à traverser et cimetière de bateaux.
func _bretagne_ruines() -> void:
	var bs := Terrain.PG_BRETAGNE.BaseSousMarine
	add_child(bs.build())
	obstacles.append_array(bs.obstacles())
	var ep := Terrain.PG_BRETAGNE.EpavesBois
	add_child(ep.build(terrain.height))
	obstacles.append_array(ep.obstacles())

## Éoliennes offshore de Port Gwen (remi 17 déc.) : 4 machines au large, mât et fondation en obstacles.
func _wind_farm() -> void:
	farm = OffshoreWind.new()
	farm.name = "ParcEolien"
	add_child(farm)
	farm.build(Settings.wind_from_dir())
	obstacles.append_array(farm.obstacles())

## --- Hookoka ---------------------------------------------------------------

const HK := preload("res://scripts/world/hookoka.gd")

## Bloc de lave : icosaèdre subdivisé, étiré vers le haut en pointe, arêtes déchiquetées,
## faces plates de basalte noir (80 triangles).
func _lava_rock(rock_seed: int, spike: float) -> ArrayMesh:
	var base := _lowpoly_rock(rock_seed)
	var arr := base.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var rng := RandomNumberGenerator.new()
	rng.seed = rock_seed * 7 + 1
	var lean := Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.35, 0.35))
	# même déformation pour un même sommet (les faces restent jointives)
	var moved := {}
	for i in v.size():
		var p := v[i]
		var key := Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))
		if moved.has(key):
			v[i] = moved[key]
			continue
		var t := clampf(p.y * 0.5 + 0.5, 0.0, 1.0)
		var q := Vector3(p.x * lerpf(1.0, 0.45, t * spike), p.y * (1.0 + spike * 0.6 * t), p.z * lerpf(1.0, 0.5, t * spike))
		q.x += lean.x * t * t * spike
		q.z += lean.y * t * t * spike
		q += Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.1, 0.18), rng.randf_range(-0.12, 0.12))
		moved[key] = q
		v[i] = q
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	for i in cols.size():
		var s := rng.randf_range(0.7, 1.2)
		cols[i] = Color(0.055 * s, 0.052 * s, 0.05 * s, 1.0)
	# normales des faces recalculées après la déformation
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for f in v.size() / 3:
		var a := v[f * 3]
		var b := v[f * 3 + 1]
		var c := v[f * 3 + 2]
		var nn := (b - a).cross(c - a).normalized()
		if nn.dot(a + b + c) < 0.0:
			nn = -nn
		nrm[f * 3] = nn
		nrm[f * 3 + 1] = nn
		nrm[f * 3 + 2] = nn
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_NORMAL] = nrm
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Rochers de lave : très nombreux et pointus sur le banc au pied des falaises et dans les
## criques, aiguilles isolées devant les pointes, têtes qui découvrent sur le récif.
## Trois formes en MultiMesh ; les plus gros dans l'eau sont des obstacles pour la planche.
func _lava_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var meshes := [_lava_rock(5, 0.3), _lava_rock(17, 0.6), _lava_rock(29, 0.95)]
	var groups := [[], [], []]
	var add := func(pos: Vector3, s: float, sy: float, kind: int) -> void:
		# jamais d'aiguille plus fine qu'un tiers de sa hauteur
		s = maxf(s, sy * 0.45)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.2, 0.2)).scaled(Vector3(s * rng.randf_range(0.8, 1.2), sy, s))
		groups[kind].append(Transform3D(b, pos))
		if pos.y + sy * 1.3 > 0.4 and terrain.height(pos.x, pos.z) < 0.5 and s > 1.4:
			obstacles.append([Vector2(pos.x, pos.z), Vector2(pos.x, pos.z) + Vector2(0.01, 0.0), s * 0.8, pos.y + sy * 1.3, "Dans les rochers !"])
	# banc de lave et pied des falaises : amas serrés de blocs pointus
	var tries := 0
	var n := 0
	while n < 1400 and tries < 30000:
		tries += 1
		var x := rng.randf_range(-1650.0, 1650.0)
		if HK.beach_k(x) > 0.25 and rng.randf() < 0.85:
			continue
		var z := terrain.shore_z(x) + rng.randf_range(-60.0, 8.0)
		var h := terrain.height(x, z)
		if h < -3.0 or h > 5.0:
			continue
		n += 1
		var s := rng.randf_range(0.5, 2.6) * (1.0 if rng.randf() < 0.8 else 1.8)
		var kind := rng.randi_range(0, 2)
		var top := maxf(h, 0.0) + s * rng.randf_range(0.4, 1.6) * (1.0 + kind * 0.4)
		var sy := (top - h) * 0.5 + s * 0.3
		add.call(Vector3(x, h - s * 0.2, z), s, sy, kind)
	# aiguilles et pitons isolés devant les pointes et entre les criques
	for i in 40:
		var x := rng.randf_range(-1500.0, 1500.0)
		var z := terrain.shore_z(x) - rng.randf_range(25.0, 110.0)
		var h := terrain.height(x, z)
		if h > -0.5:
			continue
		var s := rng.randf_range(2.5, 6.0)
		var top := rng.randf_range(3.0, 11.0)
		add.call(Vector3(x, h - 0.5, z), s, (top - h) * 0.5, 2)
		for k in rng.randi_range(2, 5):
			var a := rng.randf() * TAU
			var p := Vector3(x + cos(a) * s * 1.6, 0.0, z + sin(a) * s * 1.6)
			var h2 := terrain.height(p.x, p.z)
			var s2 := s * rng.randf_range(0.25, 0.5)
			add.call(Vector3(p.x, h2 - 0.3, p.z), s2, (rng.randf_range(0.5, top * 0.5) - h2) * 0.5, rng.randi_range(0, 1))
	# récif : têtes de lave qui découvrent par endroits
	for i in 70:
		var x := rng.randf_range(-1600.0, 1600.0)
		if HK.gap_k(x) > 0.1:
			continue
		var z := HK.reef_z(x) + rng.randf_range(-12.0, 25.0)
		var h := terrain.height(x, z)
		var s := rng.randf_range(1.2, 3.5)
		var top := rng.randf_range(0.2, 1.8)
		add.call(Vector3(x, h - 0.3, z), s, (top - h) * 0.5, rng.randi_range(0, 2))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/rock_lowpoly.gdshader")
	mat.set_shader_parameter("desat", 0.3)
	mat.set_shader_parameter("grey_tint", Color(1.0, 1.0, 1.0))
	for g in 3:
		var ts: Array = groups[g]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[g]
		mm.instance_count = ts.size()
		for i in ts.size():
			mm.set_instance_transform(i, ts[i])
			mm.set_instance_custom_data(i, Color(1.0, 1.0, 1.0) * rng.randf_range(0.8, 1.35))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		add_child(mmi)

## Hautes herbes : touffes de brins effilés (MultiMesh par case de 150 m, visibles jusqu'à
## ~420 m) sur le haut des falaises et au-dessus des criques, vertes ou jaunies par plaques,
## qui ondulent au vent (shaders/tall_grass.gdshader).
func _tall_grass() -> void:
	var mesh := _grass_clump()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var cells := {}
	var n := 0
	var tries := 0
	while n < 26000 and tries < 90000:
		tries += 1
		var x := rng.randf_range(-1700.0, 1700.0)
		var z := terrain.shore_z(x) + rng.randf_range(6.0, 110.0)
		var gk := HK.grass_k(x, z)
		if gk < 0.45 or rng.randf() > gk:
			continue
		var h := terrain.height(x, z)
		if h < 1.5:
			continue
		var sl := terrain.slope_at(x, z) if terrain.depth_img != null else 0.0
		if sl > 0.9:
			continue
		# touffes groupées en massifs (plus dense à l'oeil qu'un semis régulier)
		var dk := HK.grass_k(x + 300.0, z)
		var key := Vector2i(floori(x / 150.0), floori(z / 150.0))
		if not cells.has(key):
			cells[key] = []
		var rad := rng.randf_range(1.5, 4.5)
		for c in rng.randi_range(5, 12):
			var cx := x
			var cz := z
			var ch := h
			if c > 0:
				var a := rng.randf() * TAU
				var r := rad * sqrt(rng.randf())
				cx = x + cos(a) * r
				cz = z + sin(a) * r
				ch = terrain.height(cx, cz)
				if ch < 1.3:
					continue
			n += 1
			var s := rng.randf_range(0.9, 1.8)
			var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.4), s))
			cells[key].append([Transform3D(b, Vector3(cx, ch - 0.05, cz)), dk])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/tall_grass.gdshader")
	for key: Vector2i in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			# r = jauni (par plaques, selon un second échantillon de grass_k décalé), g = phase
			var dry := clampf(1.2 - float(list[i][1]) + rng.randf_range(-0.25, 0.25), 0.0, 1.0)
			mm.set_instance_custom_data(i, Color(dry, rng.randf(), 0.0, 0.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 420.0
		mmi.visibility_range_end_margin = 60.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi)

## Touffe : 9 brins effilés (triangles fins) qui s'écartent du centre, ~1 m de haut.
func _grass_clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	for i in 9:
		var a := float(i) / 9.0 * TAU + rng.randf_range(-0.3, 0.3)
		var dirv := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dirv.z, 0.0, dirv.x)
		var r0 := rng.randf_range(0.02, 0.18)
		var hgt := rng.randf_range(0.7, 1.25)
		var w := rng.randf_range(0.05, 0.08)
		var base := dirv * r0
		var tip := dirv * (r0 + rng.randf_range(0.15, 0.45)) + Vector3(0.0, hgt, 0.0)
		var nn := (side.cross(tip - base)).normalized()
		if nn.y < 0.0:
			nn = -nn
		nn = (nn + Vector3(0.0, 0.8, 0.0)).normalized()
		for p: Vector3 in [base - side * w, base + side * w, tip]:
			st.set_normal(nn)
			st.set_uv(Vector2(0.0, p.y / 1.25))
			st.add_vertex(p)
		for p: Vector3 in [base + side * w, base - side * w, tip]:
			st.set_normal((-nn + Vector3(0.0, 1.6, 0.0)).normalized())
			st.set_uv(Vector2(0.0, p.y / 1.25))
			st.add_vertex(p)
	return st.commit()

func _lighthouse() -> void:
	var p := Terrain.LIGHTHOUSE
	var g := terrain.height(p.x, p.y)
	var white := _mat(Color(0.93, 0.93, 0.9), 0.7)
	var red := _mat(Color(0.72, 0.12, 0.1), 0.6)
	var black := _mat(Color(0.08, 0.08, 0.09), 0.5)
	var granite := _pbr("boulder", Color(0.95, 0.88, 0.85), 0.9, 0.35)
	_cyl(4.6, 5.2, 4.0, Vector3(p.x, g + 1.0, p.y), granite)
	_cyl(2.5, 3.4, 22.0, Vector3(p.x, g + 14.0, p.y), white)
	_cyl(2.55, 2.55, 3.0, Vector3(p.x, g + 20.5, p.y), red)
	_cyl(3.3, 3.3, 0.35, Vector3(p.x, g + 25.2, p.y), black)
	var lantern := _cyl(1.7, 1.7, 2.6, Vector3(p.x, g + 26.7, p.y), _mat(Color(0.85, 0.8, 0.55), 0.1))
	var lm := lantern.material_override as StandardMaterial3D
	lm.emission_enabled = true
	lm.emission = Color(1.0, 0.9, 0.6)
	lm.emission_energy_multiplier = 0.6
	_cyl(0.3, 2.0, 1.4, Vector3(p.x, g + 28.7, p.y), red)
	# petite maison de gardien
	_box(Vector3(7, 3.5, 5), Vector3(p.x - 9.0, g + 1.2, p.y + 4.0), white)
	_roof(Vector3(p.x - 9.0, g + 3.0, p.y + 4.0), Vector3(7.6, 2.2, 5.6))

func _roof(pos: Vector3, size: Vector3, rot_y := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = _mat(Color(0.2, 0.22, 0.26), 0.55)
	mi.position = pos + Vector3(0, size.y * 0.5, 0)
	mi.rotation.y = rot_y
	add_child(mi)

func _club() -> void:
	var g := terrain.height(CLUB.x, CLUB.z)
	var base := Vector3(CLUB.x, g, CLUB.z)
	var white := _mat(Color(0.92, 0.91, 0.87), 0.8)
	var blue := _mat(Color(0.12, 0.3, 0.52), 0.6)
	var granite := _pbr("brick", Color(0.9, 0.86, 0.82), 0.9, 0.45)
	_box(Vector3(20.5, 1.6, 11.5), base + Vector3(0, -0.2, 0), granite)
	_box(Vector3(20, 5.5, 11), base + Vector3(0, 3.3, 0), white)
	_roof(base + Vector3(0, 6.05, 0), Vector3(21.0, 3.6, 12.0), PI * 0.5 * 0.0)
	# volets et portes bleus côté mer (nord = -Z)
	for i in 5:
		var x := -8.0 + i * 4.0
		_box(Vector3(1.4, 1.6, 0.15), base + Vector3(x, 4.2, -5.55), blue)
	_box(Vector3(5.0, 3.0, 0.15), base + Vector3(0, 2.0, -5.55), blue)
	# terrasse en bois
	_box(Vector3(20, 0.3, 6), base + Vector3(0, 0.6, -8.5), _pbr("wood", Color(0.85, 0.8, 0.75), 0.8, 0.4))
	# râtelier de planches devant le club
	var rack := _mat(Color(0.35, 0.36, 0.38), 0.6, 0.6)
	_box(Vector3(8, 0.08, 0.08), base + Vector3(9, 1.6, -12.5), rack)
	_box(Vector3(8, 0.08, 0.08), base + Vector3(9, 1.6, -14.3), rack)
	var cols := [Color(0.95, 0.45, 0.2), Color(0.15, 0.5, 0.7), Color(0.9, 0.9, 0.9), Color(0.2, 0.2, 0.22)]
	for i in 4:
		_box(Vector3(0.62, 0.1, 2.3), base + Vector3(6.0 + i * 1.8, 1.72, -13.4), _mat(cols[i], 0.4))

func _ponton() -> void:
	var wood := _mat(Color(0.42, 0.33, 0.25), 0.85)
	var post := _mat(Color(0.25, 0.2, 0.16), 0.9)
	var deck_y := 1.9
	var length := PONTON_Z0 - PONTON_Z1
	var planks := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var pb := BoxMesh.new()
	pb.size = Vector3(3.0, 0.08, 0.26)
	mm.mesh = pb
	var n := int(length / 0.3)
	mm.instance_count = n
	for i in n:
		var z := PONTON_Z0 - i * 0.3
		var gy := maxf(terrain.height(PONTON_X, z) + 0.3, deck_y)
		mm.set_instance_transform(i, Transform3D(Basis().rotated(Vector3.UP, randf_range(-0.01, 0.01)), Vector3(PONTON_X, gy, z)))
	planks.multimesh = mm
	planks.material_override = wood
	add_child(planks)
	var posts := MultiMeshInstance3D.new()
	var pm := MultiMesh.new()
	pm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.top_radius = 0.13
	cm.bottom_radius = 0.15
	cm.height = 1.0
	cm.radial_segments = 8
	pm.mesh = cm
	var np := int(length / 4.0) * 2
	pm.instance_count = np
	@warning_ignore("integer_division")
	for i in np / 2:
		var z := PONTON_Z0 - i * 4.0
		var gy := terrain.height(PONTON_X, z)
		var h := deck_y + 0.6 - gy
		for s in 2:
			var x := PONTON_X + (1.35 if s == 0 else -1.35)
			var b := Basis().scaled(Vector3(1, h, 1))
			pm.set_instance_transform(i * 2 + s, Transform3D(b, Vector3(x, gy + h * 0.5, z)))
	posts.multimesh = pm
	posts.material_override = post
	add_child(posts)
	obstacles.append([Vector2(PONTON_X, PONTON_Z0), Vector2(PONTON_X, PONTON_Z1), 1.8, deck_y + 0.6])

func _slipway() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := CLUB.x + 16.0
	var steps := 40
	for i in steps:
		var z0 := lerpf(CLUB.z - 14.0, -18.0, float(i) / steps)
		var z1 := lerpf(CLUB.z - 14.0, -18.0, float(i + 1) / steps)
		var y0 := terrain.height(x0, z0) + 0.06
		var y1 := terrain.height(x0, z1) + 0.06
		var a := Vector3(x0 - 2.5, y0, z0)
		var b := Vector3(x0 + 2.5, y0, z0)
		var c := Vector3(x0 - 2.5, y1, z1)
		var d := Vector3(x0 + 2.5, y1, z1)
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
		st.add_vertex(b); st.add_vertex(c); st.add_vertex(d)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _pbr("gravel", Color(0.9, 0.9, 0.88), 0.9, 0.5)
	add_child(mi)

## Formes de blocs de granit. Les quatre grandes ont des niveaux de détail (LOD) générés,
## les deux petites restent légères et disparaissent au loin.
enum RockKind { ROUND, BLOCK, SLAB, SPIRE, SCREE, PEBBLE }
## Taille des cases de regroupement des blocs (m) : chaque case est un MultiMesh, pour que la
## caméra n'envoie que les cases visibles et que le LOD se règle case par case.
const ROCK_CELL := 600.0
const ROCK_SQUASH := [Vector3(1.15, 0.78, 1.0), Vector3(1.0, 0.9, 0.92), Vector3(1.35, 0.5, 1.1), Vector3(0.6, 1.0, 0.55), Vector3(1.1, 0.8, 1.0), Vector3(1.2, 0.75, 1.0)]

## Bloc de granit : sphère bosselée, puis tranchée par des plans (diaclases du granit, arêtes
## franches) et grêlée de petits creux. Rayon ~1 avant ROCK_SQUASH.
func _rock_mesh(kind: int, rock_seed: int, rings: int, segs: int, lods: bool) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radial_segments = segs
	sm.rings = rings
	var src := sm.get_mesh_arrays()
	var v: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = rock_seed
	n.frequency = 0.75
	n.fractal_octaves = 3
	var fine := FastNoiseLite.new()
	fine.seed = rock_seed + 5
	fine.frequency = 2.6
	fine.fractal_octaves = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = rock_seed
	var planes := []
	var n_cut: int = [4, 8, 5, 7, 6, 0][kind]
	for i in n_cut:
		var pn := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.5, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		planes.append([pn, rng.randf_range(0.6, 0.86)])
	var cut_k := 0.45 if kind == RockKind.ROUND else 0.9
	var sq: Vector3 = ROCK_SQUASH[kind]
	for i in v.size():
		var p := v[i] * 2.0
		p *= 1.0 + n.get_noise_3dv(p) * (0.3 if kind != RockKind.PEBBLE else 0.15)
		for pl in planes:
			var e: float = p.dot(pl[0]) - pl[1]
			if e > 0.0:
				p -= pl[0] * e * cut_k
		if kind == RockKind.SPIRE:
			# aiguille : s'affine vers le haut, sommet décalé
			var t := clampf(p.y * 0.5 + 0.5, 0.0, 1.0)
			p.x = p.x * lerpf(1.15, 0.5, t) + 0.25 * t * t
			p.z *= lerpf(1.1, 0.6, t)
		if kind < RockKind.SCREE:
			p += p.normalized() * fine.get_noise_3dv(p) * 0.06
		v[i] = p * sq
	# ne garder que les positions, souder les coutures de la sphère, puis normales lisses
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	for i in idx:
		st.add_vertex(v[i])
	st.index()
	st.generate_normals()
	var arr := st.commit_to_arrays()
	if not lods:
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	im.generate_lods(60.0, 60.0, [])
	return im.get_mesh()

## Demi-hauteur d'un bloc de ce type, pour une échelle verticale sy.
func _rock_ext(kind: int, sy: float) -> float:
	return (ROCK_SQUASH[kind] as Vector3).y * sy * 1.1

## Échelle verticale pour qu'un bloc posé sur un fond à hh dépasse de `top` au-dessus de l'eau.
func _emerge(kind: int, sy: float, hh: float, top: float) -> float:
	var need := (top - hh) * 0.5 / ((ROCK_SQUASH[kind] as Vector3).y * 1.1) + 0.15
	return maxf(sy, need)

## Liste des blocs [Transform3D, forme], gardée pour basculer cubes / rochers détaillés.
var _rock_list: Array = []
var _rock_root: Node3D

## Rochers : patates low poly par défaut (2 MultiMesh, 80 triangles par bloc) ; les rochers
## détaillés se réactivent dans le menu debug (F3, « Rochers détaillés »).
func _boulders() -> void:
	_rock_list = _rock_layout()
	# blocs posés dans l'eau qui en sortent : obstacles pour la planche (remi 14 déc. : « les
	# rochers n'ont pas de collision »)
	for e in _rock_list:
		var tf: Transform3D = e[0]
		var s := tf.basis.x.length()
		var top := tf.origin.y + tf.basis.y.length()
		if s >= 0.8 and top > 0.0 and terrain.height(tf.origin.x, tf.origin.z) < 0.6:
			obstacles.append([Vector2(tf.origin.x, tf.origin.z), Vector2(tf.origin.x + 0.01, tf.origin.z), s * 0.8, top, "Dans les rochers !"])
	_show_rocks()
	Settings.changed.connect(func(key: String) -> void:
		if key == "rocks_detail":
			_show_rocks())

func _show_rocks() -> void:
	if _rock_root:
		_rock_root.queue_free()
	_rock_root = Node3D.new()
	_rock_root.name = "Rocks"
	add_child(_rock_root)
	if Settings.get_q("rocks_detail"):
		var meshes := [
			_rock_mesh(RockKind.ROUND, 3, 12, 22, true),
			_rock_mesh(RockKind.BLOCK, 8, 12, 22, true),
			null,
			_rock_mesh(RockKind.SPIRE, 21, 14, 18, true),
			_rock_mesh(RockKind.SCREE, 31, 6, 10, false),
			null,
		]
		_build_rock_cells(_rock_list, meshes)
	else:
		_build_rock_cubes(_rock_list)

## Version légère : une « patate » low poly à facettes (80 triangles) par gros bloc,
## pierrailles et galets omis. Deux formes, donc deux MultiMesh pour tout le décor.
func _build_rock_cubes(list: Array) -> void:
	# deux niveaux : 180 facettes de près (x2,25, remi 11 déc.), 80 au-delà de LOWPOLY_NEAR
	var lows := [_lowpoly_rock(5, 2), _lowpoly_rock(17, 2)]
	var his := [_lowpoly_rock(5, 3), _lowpoly_rock(17, 3)]
	var groups := [[], []]
	for e in list:
		var kind: int = e[1]
		if kind == RockKind.PEBBLE:
			continue
		var sq: Vector3 = ROCK_SQUASH[kind]
		var t: Transform3D = e[0]
		var g := 1 if hash(t.origin) % 2 == 0 else 0
		groups[g].append(Transform3D(t.basis * Basis.from_scale(sq), t.origin))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/rock_lowpoly.gdshader")
	# matière PBR de près (fondue vers la teinte à facettes au loin, dans le shader)
	var pb := Terrain.load_pbr("boulder")
	if pb.has("albedo") and pb.has("normal"):
		mat.set_shader_parameter("tex_albedo", pb["albedo"])
		mat.set_shader_parameter("tex_normal", pb["normal"])
		if pb.has("rough"):
			mat.set_shader_parameter("tex_rough", pb["rough"])
		mat.set_shader_parameter("use_tex", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for g in 2:
		var ts: Array = groups[g]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = lows[g]
		mm.instance_count = ts.size()
		for i in ts.size():
			mm.set_instance_transform(i, ts[i])
			# teinte du bloc : entre granit gris et roche brune de la falaise, plus ou moins claire
			var k := rng.randf()
			var tc := Color(0.95, 0.97, 1.0).lerp(Color(1.12, 1.0, 0.86), k) * rng.randf_range(0.8, 1.1)
			mm.set_instance_custom_data(i, tc)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.visibility_range_begin = LOWPOLY_NEAR
		_rock_root.add_child(mmi)
		# même jeu d'instances avec le maillage fin, seulement de près
		var mm2 := MultiMesh.new()
		mm2.transform_format = MultiMesh.TRANSFORM_3D
		mm2.use_custom_data = true
		mm2.mesh = his[g]
		mm2.instance_count = ts.size()
		for i in ts.size():
			mm2.set_instance_transform(i, ts[i])
			mm2.set_instance_custom_data(i, mm.get_instance_custom_data(i))
		var mmi2 := MultiMeshInstance3D.new()
		mmi2.multimesh = mm2
		mmi2.material_override = mat
		mmi2.visibility_range_end = LOWPOLY_NEAR
		_rock_root.add_child(mmi2)

const LOWPOLY_NEAR := 200.0

## Icosaèdre subdivisé (freq 2 = 80 faces, freq 3 = 180 faces), bosselé, faces plates de
## teintes légèrement différentes : le style low poly se lit même de loin. Le relief dépend de
## la position sur la sphère (bruit + hachage) : les deux niveaux ont la même silhouette.
func _lowpoly_rock(rock_seed: int, freq: int = 2) -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
		[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for i in v.size():
		v[i] = (v[i] as Vector3).normalized()
	# subdivision de fréquence freq : grille barycentrique par face, sommets partagés
	var base: Array = v.duplicate()
	v = []
	var ids := {}
	var f2 := []
	for tri in f:
		var A: Vector3 = base[tri[0]]
		var B: Vector3 = base[tri[1]]
		var C: Vector3 = base[tri[2]]
		var grid := {}
		for i in freq + 1:
			for j in freq + 1 - i:
				var pp := ((A * float(freq - i - j) + B * float(i) + C * float(j)) / float(freq)).normalized()
				var key := Vector3i(roundi(pp.x * 10000.0), roundi(pp.y * 10000.0), roundi(pp.z * 10000.0))
				if not ids.has(key):
					v.append(pp)
					ids[key] = v.size() - 1
				grid[Vector2i(i, j)] = ids[key]
		for i in freq:
			for j in freq - i:
				f2.append([grid[Vector2i(i, j)], grid[Vector2i(i + 1, j)], grid[Vector2i(i, j + 1)]])
				if i + j < freq - 1:
					f2.append([grid[Vector2i(i + 1, j)], grid[Vector2i(i + 1, j + 1)], grid[Vector2i(i, j + 1)]])
	var n := FastNoiseLite.new()
	n.seed = rock_seed
	n.frequency = 0.8
	var rng := RandomNumberGenerator.new()
	rng.seed = rock_seed
	for i in v.size():
		var p: Vector3 = v[i]
		var hj := fposmod(sin(p.dot(Vector3(12.9898, 78.233, 37.719)) + float(rock_seed)) * 43758.5453, 1.0)
		var r := 1.0 + n.get_noise_3dv(p * 1.5) * 0.35 + (hj - 0.5) * 0.12
		# dessous aplati, comme un bloc posé
		if p.y < -0.4:
			p.y = lerpf(p.y, -0.4, 0.5)
		v[i] = p * r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in f2:
		var a: Vector3 = v[tri[0]]
		var b: Vector3 = v[tri[1]]
		var c: Vector3 = v[tri[2]]
		var nn := (c - a).cross(b - a).normalized()
		if nn.dot(a + b + c) < 0.0:
			nn = -nn
			var tmp := b
			b = c
			c = tmp
		var shade := rng.randf_range(0.75, 1.15)
		var col := Color(0.15, 0.125, 0.1) * shade
		col.a = 1.0
		for p: Vector3 in [a, c, b]:
			st.set_color(col)
			st.set_normal(nn)
			st.add_vertex(p)
	return st.commit()

func _rock_layout() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var list := []   # [Transform3D, kind]
	var tries := 0
	# chaos de granit : amas de blocs arrondis ou à facettes le long des côtes rocheuses ;
	# le bloc principal des amas posés dans l'eau sort franchement (écueils)
	while list.size() < 260 and tries < 9000:
		tries += 1
		var x := rng.randf_range(-1100.0, 1100.0)
		if terrain.beach_k(x) > 0.35:
			continue
		var z := terrain.shore_z(x) + rng.randf_range(-40.0, 10.0)
		var h := terrain.height(x, z)
		if h < -2.0 or h > 6.0:
			continue
		var n := rng.randi_range(1, 3)
		for k in n:
			var s := rng.randf_range(1.2, 4.2) * (1.0 if k == 0 else 0.7)
			var off := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * s * 1.6
			var hh := terrain.height(x + off.x, z + off.z)
			var r := rng.randf()
			var kind := RockKind.SCREE if s < 1.1 else (RockKind.ROUND if r < 0.5 else (RockKind.BLOCK if r < 0.85 else RockKind.SLAB))
			var sy := s * rng.randf_range(0.7, 1.1)
			var y := hh - s * 0.25 + (s * 0.5 if k > 2 else 0.0)
			if k == 0 and hh < 0.8 and rng.randf() < 0.55:
				kind = RockKind.BLOCK if rng.randf() < 0.6 else RockKind.ROUND
				s = maxf(s, 2.0)
				var top := rng.randf_range(1.0, 3.6)
				sy = _emerge(kind, sy, hh, top)
				y = top - _rock_ext(kind, sy)
			var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.25, 0.25)).scaled(Vector3(s, sy, s))
			list.append([Transform3D(b, Vector3(x + off.x, y, z + off.z)), kind])
	# écueils isolés sur le platier, devant les falaises : roches qui découvrent de 1 à 4 m
	tries = 0
	var reefs := 0
	while reefs < 80 and tries < 6000:
		tries += 1
		var x := rng.randf_range(-1100.0, 1100.0)
		if terrain.beach_k(x) > 0.05:
			continue
		var z := terrain.shore_z(x) - rng.randf_range(8.0, 45.0)
		var hh := terrain.height(x, z)
		if hh < -2.2 or hh > 0.2:
			continue
		reefs += 1
		var kind := RockKind.BLOCK if rng.randf() < 0.55 else (RockKind.ROUND if rng.randf() < 0.6 else RockKind.SPIRE)
		var s := rng.randf_range(1.2, 5.0)
		var top := rng.randf_range(0.3, 4.5)
		var sy := _emerge(kind, s * 0.8, hh, top)
		var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.FORWARD, rng.randf_range(-0.2, 0.2)).scaled(Vector3(s, sy, s * rng.randf_range(0.8, 1.2)))
		list.append([Transform3D(b, Vector3(x, top - _rock_ext(kind, sy), z)), kind])
		for k in rng.randi_range(0, 1):
			var s2 := s * rng.randf_range(0.35, 0.6)
			var a := rng.randf() * TAU
			var p := Vector3(x + cos(a) * s * 1.3, 0.0, z + sin(a) * s * 1.3)
			var h2 := terrain.height(p.x, p.z)
			var kk := RockKind.ROUND if s2 > 1.1 else RockKind.SCREE
			list.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s2, s2 * 0.8, s2)), Vector3(p.x, maxf(h2, -0.6) - s2 * 0.2, p.z)), kk])
	# galets en haut de plage, aux extrémités des plages (là où le sable rejoint la roche)
	tries = 0
	var peb := 0
	while peb < 60 and tries < 4000:
		tries += 1
		var x := rng.randf_range(-560.0, 900.0)
		var bk := terrain.beach_k(x)
		if bk < 0.3 or bk > 0.97:
			continue
		peb += 1
		var z := terrain.shore_z(x) + rng.randf_range(18.0, 40.0)
		var s := rng.randf_range(0.2, 0.45)
		list.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, terrain.height(x, z) - s * 0.2, z)), RockKind.PEBBLE])
	# éboulis au pied des parois : gros blocs tombés et pierrailles, plus denses sous les ravines
	for fi in terrain.cliff_foot.size():
		if fi % 2 == 1:
			continue
		var fp: Vector3 = terrain.cliff_foot[fi]
		var n_sc := rng.randi_range(1, 2)
		for k in n_sc:
			var big := k == 0 and rng.randf() < 0.6
			var s := rng.randf_range(2.2, 4.5) if big else rng.randf_range(0.8, 1.8)
			var x := fp.x + rng.randf_range(-3.5, 3.5)
			var z := fp.z + rng.randf_range(-7.0, 1.0)
			var hh := maxf(terrain.height(x, z), fp.y - 2.0)
			var kind := (RockKind.BLOCK if rng.randf() < 0.6 else RockKind.ROUND) if s > 1.1 else RockKind.SCREE
			var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.4, 0.4)) \
				.scaled(Vector3(s * rng.randf_range(0.8, 1.3), s * rng.randf_range(0.55, 0.9), s))
			list.append([Transform3D(b, Vector3(x, hh - s * 0.2, z)), kind])
	# têtes de roche des récifs : amas serrés qui découvrent, dominés par un ou deux gros blocs
	for rf in Terrain.REEF_HEADS:
		var main_n := 2 if rf.z > 14.0 else 1
		for k in main_n:
			var a := rng.randf() * TAU
			var x: float = rf.x + cos(a) * rf.z * 0.18 * k
			var z: float = rf.y + sin(a) * rf.z * 0.18 * k
			var hh := terrain.height(x, z)
			var kind := RockKind.BLOCK if k == 0 else RockKind.SPIRE
			var s: float = rf.z * rng.randf_range(0.26, 0.34) * (1.0 if k == 0 else 0.6)
			var top: float = rf.w + rng.randf_range(0.8, 2.0) - k * 0.6
			var sy := _emerge(kind, s * 0.7, hh, top)
			var b := Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.15, 0.15)).scaled(Vector3(s, sy, s * 0.85))
			list.append([Transform3D(b, Vector3(x, top - _rock_ext(kind, sy), z)), kind])
		for k in 7:
			var a := rng.randf() * TAU
			var rr: float = rf.z * sqrt(rng.randf()) * 0.75
			var x: float = rf.x + cos(a) * rr
			var z: float = rf.y + sin(a) * rr
			var h := terrain.height(x, z)
			var s := rng.randf_range(1.4, 3.2)
			var kind := RockKind.ROUND if rng.randf() < 0.5 else (RockKind.BLOCK if rng.randf() < 0.6 else RockKind.SLAB)
			list.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.8, s)), Vector3(x, h - s * 0.15, z)), kind])
	# île du phare : blocs au pied de ses falaises (pas dans l'anse de sable)
	_isle_rocks(rng, list)
	# îlots et cailloux du large ; aiguilles de granit au pied des falaises
	for r in Terrain.ROCKS:
		var needle: bool = r.w > r.z * 0.6
		if needle:
			# aiguille principale qui enveloppe le pic du relief, plus deux ou trois blocs à sa base
			var hh := terrain.height(r.x, r.y + r.z * 0.3)
			var top: float = r.w + rng.randf_range(1.0, 2.5)
			var s: float = r.z * 0.65
			var sy := _emerge(RockKind.SPIRE, s, minf(hh, -2.0), top)
			list.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, sy, s)), Vector3(r.x, top - _rock_ext(RockKind.SPIRE, sy), r.y)), RockKind.SPIRE])
			for k in rng.randi_range(2, 4):
				var a := rng.randf() * TAU
				var p := Vector3(r.x + cos(a) * r.z * 0.75, 0.0, r.y + sin(a) * r.z * 0.75)
				var s2: float = r.z * rng.randf_range(0.22, 0.4)
				var t2: float = rng.randf_range(0.8, r.w * 0.45)
				var sy2 := _emerge(RockKind.BLOCK, s2 * 0.8, terrain.height(p.x, p.z), t2)
				list.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s2, sy2, s2)), Vector3(p.x, t2 - _rock_ext(RockKind.BLOCK, sy2), p.z)), RockKind.BLOCK])
			continue
		var islet: bool = r.z > 40.0
		var count := 18 if islet else 6
		for k in count:
			var a := rng.randf() * TAU
			var rr: float = r.z * (rng.randf_range(0.6, 1.05) if islet else sqrt(rng.randf()) * 0.85)
			var x: float = r.x + cos(a) * rr
			var z: float = r.y + sin(a) * rr
			if Vector2(x, z).distance_to(Terrain.LIGHTHOUSE) < 16.0:
				continue
			var h := terrain.height(x, z)
			var s := rng.randf_range(1.6, 3.2 if islet else 3.4)
			var kind := RockKind.ROUND if rng.randf() < 0.45 else (RockKind.BLOCK if rng.randf() < 0.7 else RockKind.SLAB)
			var sy := s * rng.randf_range(0.7, 1.0)
			var y := h - s * 0.3
			if k < 3 and not islet:
				# gros blocs qui font dépasser le caillou bien au-dessus de l'eau
				kind = RockKind.BLOCK
				s = r.z * rng.randf_range(0.3, 0.42)
				var top: float = r.w + rng.randf_range(0.5, 2.0)
				sy = _emerge(kind, s * 0.7, h, top)
				y = top - _rock_ext(kind, sy)
			list.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, sy, s)), Vector3(x, y, z)), kind])
	return list

## Éboulis autour de l'île du phare (Frénétrat) : blocs posés au pied des falaises, qui
## découvrent ; l'anse de sable côté sud reste dégagée.
func _isle_rocks(rng: RandomNumberGenerator, list: Array) -> void:
	var fr = Terrain.FR
	var placed := 0
	var tries := 0
	while placed < 46 and tries < 3000:
		tries += 1
		var x := rng.randf_range(440.0, 790.0)
		var z := rng.randf_range(-1010.0, -790.0)
		var sd: float = fr.isle_sd(x, z)
		if sd < -4.0 or sd > 14.0 or fr.isle_cove_k(x, z) > 0.15:
			continue
		placed += 1
		var hh := terrain.height(x, z)
		var s := rng.randf_range(1.4, 3.8)
		var kind := RockKind.ROUND if rng.randf() < 0.45 else (RockKind.BLOCK if rng.randf() < 0.75 else RockKind.SLAB)
		var sy := s * rng.randf_range(0.7, 1.0)
		var y := hh - s * 0.25
		if hh < 0.3 and rng.randf() < 0.5:
			var top := rng.randf_range(0.6, 2.6)
			sy = _emerge(kind, sy, hh, top)
			y = top - _rock_ext(kind, sy)
		list.append([Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.2, 0.2)).scaled(Vector3(s, sy, s)), Vector3(x, y, z)), kind])

## Range les blocs en MultiMesh par case et par forme ; les petites formes ne projettent pas
## d'ombre et s'effacent avec la distance.
func _build_rock_cells(list: Array, meshes: Array) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/rock.gdshader")
	var p := Terrain.load_pbr("boulder")
	if p.has("albedo"):
		mat.set_shader_parameter("tex_albedo", p["albedo"])
		mat.set_shader_parameter("use_tex", true)
		if p.has("normal"):
			mat.set_shader_parameter("tex_normal", p["normal"])
		if p.has("rough"):
			mat.set_shader_parameter("tex_rough", p["rough"])
	var cells := {}
	for e in list:
		var t: Transform3D = e[0]
		var kind: int = e[1]
		# dalles avec les boules, galets avec les pierrailles : moins de MultiMesh
		if kind == RockKind.SLAB:
			kind = RockKind.ROUND
		elif kind == RockKind.PEBBLE:
			kind = RockKind.SCREE
		var key := Vector3i(floori(t.origin.x / ROCK_CELL), floori(t.origin.z / ROCK_CELL), kind)
		if not cells.has(key):
			cells[key] = []
		cells[key].append(t)
	var root := _rock_root
	for key: Vector3i in cells:
		var ts: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = ts.size()
		for i in ts.size():
			mm.set_instance_transform(i, ts[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		if key.z == RockKind.SCREE:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 450.0
		mmi.visibility_range_end_margin = 30.0
		root.add_child(mmi)

func _flag() -> void:
	var base := Vector3(-128.0, 0.0, 30.0)
	base.y = terrain.height(base.x, base.z)
	_cyl(0.06, 0.08, 9.0, base + Vector3(0, 4.5, 0), _mat(Color(0.9, 0.9, 0.9), 0.4, 0.5), 8)
	flag = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.8, 1.1)
	q.subdivide_width = 12
	q.subdivide_depth = 4
	flag.mesh = q
	flag_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform float wind = 8.0;
uniform vec3 col : source_color = vec3(0.1, 0.1, 0.12);
void vertex() {
	float u = UV.x;
	float w = sin(TIME * (3.0 + wind * 0.4) - u * 7.0) * 0.12 * u * (0.4 + wind * 0.06);
	VERTEX.z += w;
}
void fragment() {
	// pavillon de club inspiré de la voile fédérale : fond blanc, deux voiles stylisées
	// bleue et rouge qui montent en courbe depuis le bas du guindant, liseré bleu au bas.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec3 white = vec3(0.95, 0.95, 0.93);
	vec3 blue = vec3(0.05, 0.17, 0.48);
	vec3 red = vec3(0.84, 0.1, 0.14);
	vec3 c = white;
	// voile bleue : triangle à chute courbe
	float x0 = 0.18, x1 = 0.58;
	float lb = mix(x0, x1, uv.y * uv.y * 0.15);
	float chute_b = x0 + (x1 - x0) * (1.0 - uv.y) + 0.12 * sin(3.1416 * uv.y);
	if (uv.y > 0.18 && uv.y < 0.92 && uv.x > lb && uv.x < chute_b) c = blue;
	// voile rouge, décalée derrière
	float lr = chute_b + 0.04;
	float chute_r = 0.42 + 0.46 * (1.0 - uv.y) + 0.1 * sin(3.1416 * uv.y);
	if (uv.y > 0.18 && uv.y < 0.78 && uv.x > lr && uv.x < chute_r) c = red;
	// vague bleue en bas
	float wave = 0.1 + 0.03 * sin(uv.x * 12.0);
	if (uv.y < wave) c = blue;
	ALBEDO = c;
	ROUGHNESS = 0.8;
}
"""
	flag_mat.shader = sh
	flag.material_override = flag_mat
	flag.position = base + Vector3(0, 8.3, 0)
	add_child(flag)

## Bouées de danger isolé (balisage IALA) : espar noir à larges bandes rouges horizontales,
## voyant de deux sphères noires superposées, feu blanc Fl(2) 5 s. Elles suivent la houle (main.waves).
var _danger: Array = []   # [{node, pos: Vector2, up: Vector3, spin, lamp, halo, phase}]
var _clock := 0.0
const FL_PERIOD := 5.0     # Fl(2) 5 s : deux éclats de 0,35 s séparés de 0,6 s
const FL_ON := 0.35

func _danger_buoys() -> void:
	# Balisage : un seul maillage par balise (scripts/world/beacon_kit.gd), matériau partagé par
	# type, feu par instance uniform. Entrées de Terrain.beacons() : Vector3(x, z, marque) pour les
	# autres maps (petite bouée flottante), Vector4(x, z, marque, variante) pour Port Gwen.
	var himg := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a := clampf(1.0 - r, 0.0, 1.0)
			himg.set_pixel(x, y, Color(1.0, 0.98, 0.9, a * a * (0.35 + 0.65 * a * a)))
	var halo_tex := ImageTexture.create_from_image(himg)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var mats := {}
	var i := 0
	for bc in Terrain.beacons():
		var p := Vector2(bc.x, bc.y)
		var mark := int(bc.z)
		var variant := int(bc.w) if bc is Vector4 else BeaconKit.Variant.PETITE
		var depth := 4.0
		if terrain != null:
			depth = terrain.depth_at(p.x, p.y)
		var bd: Dictionary = BeaconKit.build(variant, mark, depth, true)
		var key := "%d/%d" % [variant, mark]
		if not mats.has(key):
			mats[key] = BeaconKit.material(variant, mark, float(mats.size()) * 1.7)
		var flo := BeaconKit.floats(variant)
		var root := MeshInstance3D.new()
		root.name = "Balise_%s" % BeaconKit.tex_name(variant, mark)
		root.mesh = bd.mesh
		root.material_override = mats[key]
		root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.visibility_range_end = 2400.0 if variant >= BeaconKit.Variant.GROSSE else 1500.0
		root.visibility_range_end_margin = 150.0
		root.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.set_instance_shader_parameter("glow", 0.0)
		add_child(root)
		if variant == BeaconKit.Variant.ROCHER and mark < BeaconKit.Mark.EAUX_SAINES:
			BeaconRocks.add_to(root)   # amas de rochers scannés sous la tourelle
		BeaconMussels.add_to(root, variant, mark)   # moules et goémon au pied des bouées et perches
		var tint := BeaconKit.light_color(mark)
		var halo_mat := StandardMaterial3D.new()
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		halo_mat.albedo_texture = halo_tex
		halo_mat.albedo_color = Color(1, 1, 1, 0)
		halo_mat.disable_fog = true
		var halo := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(3.2, 3.2)
		halo.mesh = q
		halo.material_override = halo_mat
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = Vector3(0.0, BeaconKit.lamp_y(variant, mark), 0.0)
		root.add_child(halo)
		var y0 := 0.0
		if variant == BeaconKit.Variant.ROCHER and mark < BeaconKit.Mark.EAUX_SAINES:
			y0 = -BeaconKit.ROCK_WL
		root.position = Vector3(p.x, y0, p.y)
		_danger.append({"node": root, "pos": p, "up": Vector3.UP, "spin": rng.randf() * TAU,
			"halo": halo_mat, "halo_node": halo, "phase": float(i) * 1.7, "kind": mark, "variant": variant,
			"flo": flo, "tint": tint, "hit_r": BeaconKit.hit_radius(variant, mark), "hit_top": BeaconKit.hit_top(variant, mark)})
		i += 1

## Peinture de bouée usée (shaders/buoy_paint.gdshader).
static var _paint_shader: Shader = null
static func _paint(c: Color, rough: float, wear: float, sd: float, waterline := 0.0) -> ShaderMaterial:
	if _paint_shader == null:
		_paint_shader = load("res://shaders/buoy_paint.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _paint_shader
	m.set_shader_parameter("base", c)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("seed", sd)
	m.set_shader_parameter("waterline", waterline)
	return m

## Bouées jaunes en poire (dôme arrondi, cône facetté, anneau d'amarrage) qui délimitent la
## zone de baignade devant la plage : une ligne au large à ~110 m et deux lignes perpendiculaires.
var _swim: Array = []   # [{node, pos, up, spin}]

static func _pear_mesh() -> ArrayMesh:
	# profil (rayon, hauteur) de bas en haut ; origine = ligne de flottaison (couture)
	var prof: Array = [Vector2(0.0, -0.5), Vector2(0.05, -0.49), Vector2(0.09, -0.44)]
	for k in 7:
		var t := float(k + 1) / 7.0
		prof.append(Vector2(lerpf(0.09, 0.29, t), lerpf(-0.44, -0.02, t)))
	prof.append(Vector2(0.305, 0.0))
	prof.append(Vector2(0.305, 0.04))
	for k in 9:
		var a := float(k + 1) / 9.0 * PI * 0.5
		prof.append(Vector2(0.3 * cos(a), 0.04 + 0.12 + 0.3 * sin(a) - 0.12 * (1.0 - sin(a)) * 0.0))
	prof.append(Vector2(0.0, 0.46))
	var seg := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in prof.size() - 1:
		var a0: Vector2 = prof[i]
		var a1: Vector2 = prof[i + 1]
		# cône facetté (panneaux plats), dôme lisse
		st.set_smooth_group(-1 if a1.y <= 0.0 else 1)
		for j in seg:
			var t0 := TAU * float(j) / seg
			var t1 := TAU * float(j + 1) / seg
			var p00 := Vector3(cos(t0) * a0.x, a0.y, sin(t0) * a0.x)
			var p01 := Vector3(cos(t1) * a0.x, a0.y, sin(t1) * a0.x)
			var p10 := Vector3(cos(t0) * a1.x, a1.y, sin(t0) * a1.x)
			var p11 := Vector3(cos(t1) * a1.x, a1.y, sin(t1) * a1.x)
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)
	st.generate_normals()
	return st.commit()

## Rivage des bouées de baignade : plage de la baie (Frénétrat) ou rive sud du lagon (Dakala).
func _swim_shore(x: float) -> float:
	return terrain.shore_z(x) if Terrain.is_dakala() else terrain.shore_smooth_z(x)

func _swim_buoys() -> void:
	var yellow := _paint(Color(1.0, 0.76, 0.02), 0.42, 0.7, 3.0)
	var ring := _paint(Color(0.95, 0.72, 0.03), 0.5, 0.5, 4.0)
	var mesh := _pear_mesh()
	var pts: Array = []
	var x0 := 30.0
	var x1 := 190.0
	var off := 110.0
	var n := 9
	for k in n:
		var x := lerpf(x0, x1, float(k) / (n - 1))
		pts.append(Vector2(x, _swim_shore(x) - off))
	for x: float in [x0, x1]:
		for d: float in [30.0, 55.0, 80.0]:
			pts.append(Vector2(x, _swim_shore(x) - d))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for p: Vector2 in pts:
		if terrain.depth_at(p.x, p.y) < 0.6:
			continue
		var root := Node3D.new()
		root.name = "SwimBuoy"
		add_child(root)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = yellow
		# flotte haut : le dôme et le haut du cône sortent de l'eau
		mi.position.y = 0.22
		mi.set_instance_shader_parameter("y_off", 0.22)
		root.add_child(mi)
		var eye := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.035
		tor.outer_radius = 0.075
		tor.rings = 12
		tor.ring_segments = 6
		eye.mesh = tor
		eye.material_override = ring
		eye.position = Vector3(0.0, -0.34, 0.0)
		eye.rotation.x = PI * 0.5
		eye.set_instance_shader_parameter("y_off", -0.34)
		root.add_child(eye)
		root.position = Vector3(p.x, 0.0, p.y)
		_swim.append({"node": root, "pos": p, "up": Vector3.UP, "spin": rng.randf() * TAU})

## Intensité du feu Fl(2) à l'instant t (0..1), éclats aux bords adoucis.
static func flash_level(t: float) -> float:
	var u := fposmod(t, FL_PERIOD)
	var l := 0.0
	for t0: float in [0.0, 0.95]:
		var d := u - t0
		if d >= 0.0 and d < FL_ON:
			l = maxf(l, minf(1.0, minf(d / 0.06, (FL_ON - d) / 0.1)))
	return l

## Feux des cardinales (blanc scintillant rapide) : nord continu, est 3 éclats / 10 s,
## sud 6 éclats + un long / 15 s, ouest 9 éclats / 15 s.
static func cardinal_flash(t: float, kind: int) -> float:
	var q := 1.0 if fposmod(t, 1.0) < 0.35 else 0.0
	match kind:
		1:
			return q
		2:
			var u := fposmod(t, 10.0)
			return q if u < 3.0 else 0.0
		3:
			var u3 := fposmod(t, 15.0)
			if u3 < 6.0:
				return q
			return 1.0 if u3 < 8.0 else 0.0
		4:
			var u4 := fposmod(t, 15.0)
			return q if u4 < 9.0 else 0.0
	return 0.0

func _part(parent: Node3D, kind, pos: Vector3, r_top: float, r_bot: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	if kind == SphereMesh:
		var s := SphereMesh.new()
		s.radius = r_top
		s.height = h
		s.radial_segments = 12
		s.rings = 6
		mi.mesh = s
	else:
		var c := CylinderMesh.new()
		c.top_radius = r_top
		c.bottom_radius = r_bot
		c.height = h
		c.radial_segments = 12
		c.rings = 1
		mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	if mat is ShaderMaterial:
		mi.set_instance_shader_parameter("y_off", pos.y)
	parent.add_child(mi)

func _process(delta: float) -> void:
	PerfLog.b()
	_animate(delta)
	PerfLog.e("decor")

func _animate(delta: float) -> void:
	_update_moored(delta)
	if (_danger.is_empty() and _swim.is_empty() and _barge.is_empty()) or not visible:
		return
	_clock += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var odd := Engine.get_process_frames() % 2
	for b in _danger:
		# perfs (26 déc.) : une balise sur deux à chaque image (éclats de 0,35 s et plus)
		odd = 1 - odd
		if odd == 1:
			continue
		# perfs : une balise derrière la caméra garde son dernier état, repris dès qu'elle est en vue
		if cam != null:
			var hp := (b.halo_node as Node3D).global_position
			if cam.is_position_behind(hp) and cam.global_position.distance_squared_to(hp) > 1600.0:
				continue
		var lv := BeaconKit.flash(_clock + float(b.phase), int(b.kind))
		# le halo garde une taille apparente minimale au loin (feu lisible à 500 m)
		if cam != null:
			var dist := cam.global_position.distance_to((b.halo_node as Node3D).global_position)
			(b.halo_node as Node3D).scale = Vector3.ONE * clampf(dist / 120.0, 1.0, 6.0)
		if absf(lv - float(b.get("lv", -1.0))) > 0.01:
			b["lv"] = lv
			(b.node as GeometryInstance3D).set_instance_shader_parameter("glow", lv)
			(b.halo as StandardMaterial3D).albedo_color = Color(b.get("tint", Color.WHITE), lv * 0.9)
	var main := get_parent()
	var waves = main.get("waves") if main != null else null
	var t = main.get("time_s") if main != null else null
	if waves == null or t == null:
		return
	_lod_frame += 1
	var cam_p := cam.global_position if cam != null else Vector3.ZERO
	_cam_f = flat_dir(cam)
	if tide != null:
		tide.update(delta, main, waves, t, cam_p, _cam_f)
	if parcours != null:
		parcours.update(delta, main, waves, t, cam_p, _cam_f)
	if pontons != null:
		pontons.update(delta, waves, t, cam_p)
	var si := 0
	for b in _swim:
		# perfs : une bouée lointaine n'est recalée sur la houle qu'une image sur 3 ou 8
		si += 1
		var dt2 := _lod_dt(b, cam_p, si, delta)
		if dt2 < 0.0:
			continue
		var s2: Vector4 = waves.sample(b.pos.x, b.pos.y, t)
		var up2 := Vector3(-s2.y * 2.2, 1.0, -s2.z * 2.2).normalized()
		var cur2: Vector3 = (b.up as Vector3).lerp(up2, clampf(dt2 * 5.0, 0.0, 1.0)).normalized()
		b.up = cur2
		var bs2 := Basis(Quaternion(Vector3.UP, cur2)) * Basis(Vector3.UP, b.spin)
		(b.node as Node3D).transform = Transform3D(bs2, Vector3(b.pos.x, s2.x, b.pos.y))
	_update_barges(delta, waves, t, main)
	for b in _danger:
		if not b.flo:
			continue
		si += 1
		var dt3 := _lod_dt(b, cam_p, si, delta)
		if dt3 < 0.0:
			continue
		var s: Vector4 = waves.sample(b.pos.x, b.pos.y, t)
		var up := Vector3(-s.y * 1.4, 1.0, -s.z * 1.4).normalized()
		var cur: Vector3 = (b.up as Vector3).lerp(up, clampf(dt3 * 3.0, 0.0, 1.0)).normalized()
		b.up = cur
		var bs := Basis(Quaternion(Vector3.UP, cur)) * Basis(Vector3.UP, b.spin)
		(b.node as Node3D).transform = Transform3D(bs, Vector3(b.pos.x, s.x, b.pos.y))

	_collide_buoys(delta, main)

## Une image sur combien recaler un objet flottant : chaque image à moins de 60 m, puis 2, 4 et 12 (d2, d4 :
## distances au carré). Derrière la caméra (cam_f : sa direction au sol) : 4, puis 12 dès 150 m. Au-delà d'1 km, où la houle ne
## bouge plus l'objet que d'un pixel ou deux : 24.
static func lod_every(p: Vector2, cam_p: Vector3, cam_f: Vector2, d2: float, d4: float) -> int:
	var v := Vector2(p.x - cam_p.x, p.y - cam_p.z)
	var q := v.length_squared()
	if q < 3600.0:
		return 1
	if q > 1.0e6:
		return 24
	if q > d4:
		return 12
	if v.dot(cam_f) < 0.0:
		return 4 if q < 22500.0 else 12
	return 2 if q < d2 else 4

## Direction de la caméra au sol ; nulle quand elle regarde presque à la verticale (rien n'est alors « derrière »).
static func flat_dir(cam: Camera3D) -> Vector2:
	if cam == null:
		return Vector2.ZERO
	var z := cam.global_basis.z
	return Vector2(-z.x, -z.z) if absf(z.y) < 0.5 else Vector2.ZERO

var _cam_f := Vector2.ZERO

## Perfs : objets flottants loin de la caméra recalés sur la houle une image sur N (décalées
## entre elles). _clock avance à chaque image avant l'appel. Renvoie le temps écoulé depuis la dernière mise à jour, ou -1 pour sauter.
var _lod_frame := 0
func _lod_dt(b: Dictionary, cam_p: Vector3, idx: int, delta: float) -> float:
	# perfs (26 déc.) : prochaine image utile notée dans l'objet, rien d'autre à calculer d'ici là
	if _lod_frame < int(b.get("lod_next", 0)):
		return -1.0
	var p: Vector2 = b.pos
	var every := lod_every(p, cam_p, _cam_f, 22500.0, 160000.0)
	b["lod_next"] = _lod_frame + every - (_lod_frame + idx) % every
	var last: float = b.get("lod_t", _clock - delta)
	b["lod_t"] = _clock
	return minf(_clock - last, 0.25)

## Balisage et bouées de baignade : collision balayée avec la planche (BuoyHit).
var _hit := BuoyHit.new()
func _collide_buoys(delta: float, main: Node) -> void:
	var pl = main.get("player") if main != null else null
	_hit.begin(pl, delta)
	if pl == null:
		return
	var pp: Vector3 = pl.pos
	for b in _danger:
		if (b.pos as Vector2).distance_squared_to(Vector2(pp.x, pp.z)) > 900.0:
			continue
		if _hit.check(b.pos, float(b.hit_r), 0.0, false, (b.node as Node3D).position.y + float(b.hit_top), "Percuté une balise !") != Vector2.ZERO:
			return
	for b in _swim:
		if (b.pos as Vector2).distance_squared_to(Vector2(pp.x, pp.z)) > 900.0:
			continue
		if _hit.check(b.pos, 0.31, 0.0, false, (b.node as Node3D).position.y + 0.5, "Bouée percutée !") != Vector2.ZERO:
			return

## Barges flottantes (pontons d'acier) qui roulent et tanguent avec la houle.
## Franc-bord bas : au saut, on passe par-dessus ; à la surface, on les percute.
const BARGE_HALF := Vector2(3.6, 1.6)   # demi-longueur (x local), demi-largeur (z local)
const BARGE_TOP := 0.62                 # pont au-dessus de la flottaison
var _barge: Array = []   # [{node, pos, yaw, up, h}]
var _barge_cd := 0.0

func _barges() -> void:
	var hull_m := _paint(Color(0.28, 0.31, 0.33), 0.7, 1.0, 11.0, 0.0)
	var deck_m := _mat(Color(0.42, 0.43, 0.42), 0.85)
	var stripe := _paint(Color(1.0, 0.74, 0.05), 0.55, 0.9, 13.0, 0.0)
	var rubber := _mat(Color(0.06, 0.06, 0.06), 0.9)
	var spots := [Vector3(-40.0, -175.0, 0.4), Vector3(70.0, -235.0, -0.3), Vector3(-160.0, -265.0, 1.1)]
	for sp: Vector3 in spots:
		var p := Vector2(sp.x, sp.y)
		# assez de fond pour flotter : on recule vers le large si besoin
		for _i in 20:
			if terrain == null or terrain.height(p.x, p.y) < -2.5:
				break
			p.y -= 15.0
		var root := Node3D.new()
		root.name = "Barge"
		add_child(root)
		var L := BARGE_HALF.x * 2.0
		var W := BARGE_HALF.y * 2.0
		# coque : caisson, flancs légèrement rentrés sous l'eau
		_bbox(root, Vector3(L, 1.25, W), Vector3(0.0, BARGE_TOP - 0.62, 0.0), hull_m)
		_bbox(root, Vector3(L - 0.1, 0.06, W - 0.1), Vector3(0.0, BARGE_TOP + 0.03, 0.0), deck_m)
		# liston jaune tout autour
		for sd: float in [-1.0, 1.0]:
			_bbox(root, Vector3(L + 0.04, 0.14, 0.06), Vector3(0.0, BARGE_TOP - 0.08, sd * (W * 0.5 + 0.01)), stripe)
			_bbox(root, Vector3(0.06, 0.14, W + 0.04), Vector3(sd * (L * 0.5 + 0.01), BARGE_TOP - 0.08, 0.0), stripe)
		# pneus de défense le long des flancs
		for k in 5:
			for sd: float in [-1.0, 1.0]:
				var tyre := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 0.2
				tm.outer_radius = 0.36
				tm.rings = 14
				tm.ring_segments = 8
				tyre.mesh = tm
				tyre.material_override = rubber
				tyre.position = Vector3(-L * 0.4 + k * L * 0.2, BARGE_TOP - 0.3, sd * (W * 0.5 + 0.1))
				tyre.rotation = Vector3(PI * 0.5, 0.0, 0.0)
				root.add_child(tyre)
		# bittes d'amarrage aux coins
		for cx: float in [-1.0, 1.0]:
			for cz: float in [-1.0, 1.0]:
				var bt := _cyl(0.09, 0.11, 0.28, Vector3(cx * (L * 0.5 - 0.35), BARGE_TOP + 0.17, cz * (W * 0.5 - 0.3)), deck_m, 10)
				remove_child(bt)
				root.add_child(bt)
		_barge.append({"node": root, "pos": p, "yaw": sp.z, "up": Vector3.UP, "h": 0.0})

func _bbox(parent: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	if m is ShaderMaterial:
		mi.set_instance_shader_parameter("y_off", at.y)
	parent.add_child(mi)
	return mi

func _update_barges(delta: float, waves, t: float, main: Node) -> void:
	_barge_cd -= delta
	var pl = main.get("player") if main != null else null
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_p := cam.global_position if cam != null else Vector3.ZERO
	var bi := 100
	for b in _barge:
		var p: Vector2 = b.pos
		bi += 1
		var bdt := _lod_dt(b, cam_p, bi, delta)
		if bdt < 0.0:
			continue
		# hauteur et pente moyennées sur la longueur : une barge lourde filtre le clapot
		var s0: Vector4 = waves.sample(p.x, p.y, t)
		var fx := Vector2(cos(b.yaw), -sin(b.yaw)) * BARGE_HALF.x
		var sa: Vector4 = waves.sample(p.x + fx.x, p.y + fx.y, t)
		var sb: Vector4 = waves.sample(p.x - fx.x, p.y - fx.y, t)
		var h := (s0.x * 2.0 + sa.x + sb.x) * 0.25
		var up := Vector3(-s0.y * 0.8, 1.0, -s0.z * 0.8).normalized()
		b.up = (b.up as Vector3).lerp(up, clampf(bdt * 1.6, 0.0, 1.0)).normalized()
		b.h = lerpf(float(b.h), h, clampf(bdt * 2.5, 0.0, 1.0))
		var bs := Basis(Quaternion(Vector3.UP, b.up)) * Basis(Vector3.UP, b.yaw)
		var xf := Transform3D(bs, Vector3(p.x, float(b.h) - 0.05, p.y))
		(b.node as Node3D).transform = xf
		# collision : en surface on la percute ; en l'air au-dessus du pont, on passe
		if pl == null or _barge_cd > 0.0:
			continue
		var lp: Vector3 = xf.affine_inverse() * (pl.pos as Vector3)
		if absf(lp.x) < BARGE_HALF.x + 0.4 and absf(lp.z) < BARGE_HALF.y + 0.4 and lp.y < BARGE_TOP + 0.1:
			_barge_cd = 2.0
			if pl.has_method("hit_obstacle"):
				pl.hit_obstacle("Percuté une barge !")

func update_flag(wind_to: Vector2, speed: float) -> void:
	if flag == null:
		return
	# le pavillon flotte sous le vent : son bord libre part dans la direction du vent
	var yaw := atan2(-wind_to.y, wind_to.x)
	flag.rotation = Vector3(0, yaw, 0)
	var pole := flag.position
	flag.position = Vector3(-128.0 + wind_to.x * 0.9, pole.y, 30.0 + wind_to.y * 0.9)
	flag_mat.set_shader_parameter("wind", speed)
