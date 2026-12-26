extends Node3D
## Feux de tous les phares (Bretagne, Porz Gwenn) : l'optique tourne et chaque phare a son
## rythme, comme en vrai. Trois effets par phare : la lanterne qui éclate quand un pinceau passe sur la
## caméra (visible aussi de jour), les pinceaux dans l'air (soir, gros temps, brume) et, pour le phare
## le plus proche, une vraie lumière qui balaie la mer, les falaises et les voiles.
## Les phares sont retrouvés dans la scène de la map par leur nom : aucune position à tenir à jour ici.

const BLANC := Color(1.0, 0.92, 0.76)
const VERT := Color(0.35, 1.0, 0.55)
## nom : [durée d'un tour (s), instants des éclats dans le tour (s), teinte]
const RYTHMES := {
	"PhareP1": [20.0, [0.0, 2.5, 10.0, 12.5], BLANC],   # 2 éclats toutes les 10 s
	"PhareP2": [20.0, [0.0, 3.3, 6.6], BLANC],          # 3 éclats toutes les 20 s
	"PhareP3": [10.0, [0.0, 5.0], BLANC],               # 1 éclat toutes les 5 s (deux panneaux opposés)
	"PhareP4": [12.0, [0.0, 1.8, 6.0, 7.8], BLANC],     # 2 éclats toutes les 6 s
	"PhareP5": [20.0, [0.0, 5.0, 10.0, 15.0], BLANC],   # 1 éclat toutes les 5 s
	"mer": [15.0, [0.0, 7.5], BLANC],
	"vert": [12.0, [0.0, 4.0, 8.0], VERT],
}
const LONGUEUR := 900.0       # pinceaux dans l'air (m)
const PORTEE_LUX := 650.0     # vraie lumière (m)
const PROCHE := 1100.0        # au-delà, le phare n'éclaire plus rien pour de vrai
const ENERGIE := 300.0

var force_nuit := -1.0        # 0..1 pour imposer la nuit (photo, bande-annonce)
var _feux: Array = []         # voir _ajouter
var _sky: SkyEnv
var _spots: Array[SpotLight3D] = []
var _omni: OmniLight3D
var _t := 0.0
var _wait := 0.0
var _nuit := 0.0

func setup(terrain: Terrain, sky: SkyEnv) -> void:
	name = "Phares"
	_sky = sky
	if terrain.porz_scene != null:
		for nom: String in RYTHMES:
			for n in terrain.porz_scene.find_children(nom, "Node3D", true, false):
				_reprendre(n, nom)
		_feux_porz(terrain.porz_scene.get_node_or_null("Feux") as MeshInstance3D)
	if _feux.is_empty():
		set_process(false)
		return
	for i in 4:
		var s := SpotLight3D.new()
		s.spot_range = PORTEE_LUX
		s.spot_attenuation = 1.0
		s.spot_angle = 8.0
		s.spot_angle_attenuation = 0.7
		s.light_volumetric_fog_energy = 0.0
		s.visible = false
		add_child(s)
		_spots.append(s)
	_omni = OmniLight3D.new()
	_omni.omni_range = 16.0
	_omni.light_volumetric_fog_energy = 0.0
	_omni.visible = false
	add_child(_omni)
	_process(0.0)

## Phare de la Bretagne : foyer lu sur son noeud Feu, anciens effets (éteints de jour) retirés.
func _reprendre(root: Node3D, nom: String) -> void:
	var foyer := Vector3.ZERO
	var tourne: Node3D = null
	var feu := root.get_node_or_null("Feu")
	var ecl := root.get_node_or_null("Eclat") as Node3D
	if ecl != null:
		foyer = ecl.global_position
	elif feu is Node3D:
		foyer = (feu as Node3D).global_position
	else:
		return
	for ch in ["Faisceau", "Eclat", "Feu/Faisceau", "Feu/Eclat"]:
		var n := root.get_node_or_null(ch)
		if n != null:
			n.get_parent().remove_child(n)
			n.queue_free()
	if feu != null and feu.get_script() != null:
		feu.set_process(false)
		if feu.get_node_or_null("Optique") != null:
			tourne = feu
		else:
			root.remove_child(feu)
			feu.queue_free()
	var f := _ajouter(foyer, nom)
	f["tourne"] = tourne
	# matières de la tour : fenêtres et optique allumées (night), éclat de la lentille (eclat)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for i in (mesh.get_surface_count() if mesh != null else 0):
			var m := (mi as MeshInstance3D).get_active_material(i) as ShaderMaterial
			if m == null or m.shader == null:
				continue
			for u in m.shader.get_shader_uniform_list():
				if u.name == "night" and not f["nuits"].has(m):
					f["nuits"].append(m)
				elif u.name == "eclat" and not f["eclats"].has(m):
					f["eclats"].append(m)

## Porz Gwenn : lanternes cuites dans un seul maillage (phare en mer, sémaphore, phare vert).
func _feux_porz(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null or not Terrain.PG.obj.has("lighthouse"):
		return
	var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for e in [["lighthouse", "mer"], ["phare_vert", "vert"]]:
		if not Terrain.PG.obj.has(e[0]):
			continue
		var a: Array = Terrain.PG.obj[e[0]]
		var bas := INF
		var haut := -INF
		for q in v:
			var w := mi.global_transform * q
			if Vector2(w.x - float(a[0]), w.z - float(a[1])).length() < 4.0:
				bas = minf(bas, w.y)
				haut = maxf(haut, w.y)
		if bas < haut:
			_ajouter(Vector3(float(a[0]), (bas + haut) * 0.5, float(a[1])), e[1])

func _ajouter(foyer: Vector3, nom: String) -> Dictionary:
	var tour: float = RYTHMES[nom][0]
	var teinte: Color = RYTHMES[nom][2]
	var angles: Array[float] = []
	for s: float in RYTHMES[nom][1]:
		angles.append(-TAU * s / tour)     # l'optique tourne dans le sens des angles croissants
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/phare_faisceau.gdshader")
	bm.set_shader_parameter("teinte", teinte)
	bm.set_shader_parameter("longueur", LONGUEUR)
	var pinceaux := _mi(_bandes(angles), bm, LONGUEUR + 20.0)
	pinceaux.position = foyer
	var em := ShaderMaterial.new()
	em.shader = load("res://shaders/phare_eclat.gdshader")
	em.render_priority = 1
	em.set_shader_parameter("teinte", teinte)
	em.set_shader_parameter("nb", angles.size())
	var v := Vector4.ZERO
	for i in angles.size():
		v[i] = angles[i]
	em.set_shader_parameter("pinceaux", v)
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	var ecl := _mi(q, em, 160.0)
	ecl.position = foyer
	var f := {"pos": foyer, "tour": tour, "angles": angles, "teinte": teinte, "bm": bm, "em": em, "pinceaux": pinceaux,
		"phase": fmod(absf(foyer.x) * 0.37, tour), "tourne": null, "nuits": [], "eclats": []}
	_feux.append(f)
	return f

func _mi(mesh: Mesh, mat: Material, r: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.custom_aabb = AABB(Vector3(-r, -minf(r, 160.0), -r), Vector3(r, minf(r, 160.0), r) * 2.0)
	add_child(mi)
	return mi

## Une bande de 12 tronçons par pinceau ; tout le placement est fait par le shader.
static func _bandes(angles: Array[float]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in angles:
		for i in 12:
			for e in [[i, -1.0], [i + 1, -1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i, 1.0]]:
				st.set_uv(Vector2(float(e[0]) / 12.0, e[1]))
				st.set_uv2(Vector2(a, 0.0))
				st.add_vertex(Vector3(e[0], e[1], 0.0))
	return st.commit()

## 0 en plein jour, 1 à l'heure bleue ; un ciel de tempête ou la brume réveillent aussi les pinceaux.
func _obscurite() -> float:
	if force_nuit >= 0.0:
		return force_nuit
	var soir := 1.0 - smoothstep(-1.0, 12.0, float(_sky.mo.el))
	return clampf(maxf(soir, 0.4 * _sky.dark + 0.3 * maxf(_sky.murk, _sky.mist)), 0.0, 1.0)

func _process(delta: float) -> void:
	_t += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.25
		_meteo()
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	var pres: Dictionary = {}
	var dmin := PROCHE
	for f: Dictionary in _feux:
		var ang := fposmod((_t + float(f["phase"])) * TAU / float(f["tour"]), TAU)
		f["ang"] = ang
		f["bm"].set_shader_parameter("angle", ang)
		f["em"].set_shader_parameter("angle", ang)
		if f["tourne"] != null:
			(f["tourne"] as Node3D).global_rotation.y = ang
		if cam == null:
			continue
		var to := cam.global_position - (f["pos"] as Vector3)
		var d := to.length()
		if d < dmin:
			dmin = d
			pres = f
		if not f["eclats"].is_empty() and d < 1500.0:
			var az := atan2(to.x, to.z)
			var e := 0.0
			for a: float in f["angles"]:
				e = maxf(e, exp(-pow(wrapf(az - ang - a, -PI, PI) / 0.07, 2.0)))
			for m: ShaderMaterial in f["eclats"]:
				m.set_shader_parameter("eclat", e)
	_eclairer(pres)

func _meteo() -> void:
	_nuit = _obscurite()
	var env := _sky.env
	var fin := env.fog_depth_end if env.fog_enabled else 3200.0
	var brume := clampf(1.0 - (fin - 300.0) / 2900.0, 0.0, 1.0)
	for f: Dictionary in _feux:
		for m: ShaderMaterial in [f["bm"], f["em"]]:
			m.set_shader_parameter("brume", brume)
			m.set_shader_parameter("portee", maxf(fin, 350.0))
		f["bm"].set_shader_parameter("nuit", _nuit)
		f["em"].set_shader_parameter("jour", lerpf(0.8, 1.0, _nuit))
		(f["pinceaux"] as Node3D).visible = _nuit > 0.01
		for m: ShaderMaterial in f["nuits"]:
			m.set_shader_parameter("night", _nuit)

## Vraie lumière du phare le plus proche ; rien à calculer en plein jour (le soleil la noie).
func _eclairer(f: Dictionary) -> void:
	var on := not f.is_empty() and _nuit > 0.05
	_omni.visible = on
	if on:
		_omni.position = (f["pos"] as Vector3) + Vector3(0.0, 0.4, 0.0)
		_omni.light_color = f["teinte"]
		_omni.light_energy = 2.0 * _nuit
	for i in _spots.size():
		var s := _spots[i]
		s.visible = on and i < (f["angles"] as Array).size()
		if not s.visible:
			continue
		s.light_color = f["teinte"]
		s.light_energy = ENERGIE * _nuit
		# légèrement vers le bas : le bas du pinceau touche l'eau vers 150 m, le haut file à l'horizon
		s.transform = Transform3D(Basis.from_euler(Vector3(-0.07, float(f["ang"]) + float(f["angles"][i]) + PI, 0.0)), f["pos"])
