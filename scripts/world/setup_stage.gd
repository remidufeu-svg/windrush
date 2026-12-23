class_name SetupStage
extends Node3D
## Scène de réglage : la planche posée sur deux tréteaux devant le club, gréement monté,
## nez face au vent. La voile faseille avec le vent réel (rafales comprises) et se reconstruit
## à chaque réglage : on voit tout de suite la taille, la bordure, l'aileron et le pied de mât.

const SPOT := Vector2(-132.0, 26.0)
const STAND_H := 0.72
const STANDS_ON := false   # remi 20 déc. : même vue de réglage qu'avant, sans tréteaux
var _stands: Node3D

var main: Node
var hull: Node3D
var board: Node3D
var rig: SailRig
@warning_ignore("unused_private_class_variable")
var _fin_built := -1.0
var _t := 0.0
var _flap := 0.0
var _yaw := 0.0
var _home_pos := Vector3.ZERO   # lieu d'origine (île du Château), pour restore_spot
var sail_lock := 0.0   # voile imposée par le mode lancé (m²), 0 = celle du joueur
## setup_vue_d : sport réglé (main._open_setup) ; wingfoil = planche SKYWING + foil + wing, sans gréement
var sport := ""
## setup_vue_d : posé au-dessus de l'eau devant la caméra de l'accueil (foil monté, dans l'eau)
var floating := false
var _wing: Node3D = null
var _wing_key := ""
const WingRigScript := preload("res://scripts/player/wing_rig.gd")

func setup(p_main: Node) -> void:
	main = p_main
	# Port Gwen (remi 14 déc.) : sur l'île du Château, replat d'herbe au-dessus de la mer, face
	# aux ruines, plutôt que dans l'eau
	var spot := Terrain.PG.stage_spot() if Terrain.is_porz() else SPOT
	var ground: float = main.terrain.height(spot.x, spot.y)
	position = Vector3(spot.x, maxf(ground, 0.3), spot.y)
	_home_pos = position
	_build_stands()
	hull = Node3D.new()
	hull.position = Vector3(0, STAND_H, 0)
	add_child(hull)
	rig = SailRig.new()
	hull.add_child(rig)
	rebuild()
	visible = false

## Déplace la scène (Matériel posé sur la plage de l'accueil, remi 17 déc.).
func move_to(p: Vector3) -> void:
	position = p

func restore_spot() -> void:
	position = _home_pos

const TRESTLE_PATH := "res://assets/props/treteau_bois.glb"
const TRESTLE_H := 0.75     # dessus de la poutre du tréteau Meshy (origine au sol)
const STAND_Z := [-0.62, 0.42]   # avant, arrière (l'arrière reste devant l'aileron)
const STAND_LIFT := [0.0, 0.0]   # rehausse de chaque tréteau pour toucher la coque (ajustée au rocker)
const WOOD_TINT := Color(0.5, 0.4, 0.33)   # bois plus foncé

## Deux tréteaux en bois (modèle Meshy, pin légèrement usé) sous la planche, poutre en travers.
## Repli sur les tréteaux en boîtes si le modèle manque.
func _build_stands() -> void:
	_stands = Node3D.new()
	_stands.name = "Stands"
	_stands.visible = STANDS_ON
	add_child(_stands)
	var scene: PackedScene = load(TRESTLE_PATH) if ResourceLoader.exists(TRESTLE_PATH) else null
	if scene == null:
		_build_box_stands()
	else:
		for i in STAND_Z.size():
			var t := scene.instantiate() as Node3D
			# le dessus de la poutre arrive sous la coque ; les pieds s'enfoncent un peu dans le sable
			t.position = Vector3(0, STAND_H - 0.004 - TRESTLE_H + float(STAND_LIFT[i]), float(STAND_Z[i]))
			_stands.add_child(t)
			_darken(t)
	if not Terrain.is_porz():
		_build_sand()    # sur l'herbe de Port Gwen, pas de sable

## Même texture de bois, teinte plus foncée.
func _darken(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for si in mi.mesh.get_surface_count():
				var m := mi.get_active_material(si)
				if m is BaseMaterial3D:
					var d := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
					d.albedo_color = d.albedo_color * WOOD_TINT
					d.roughness = minf(1.0, d.roughness * 1.05)
					mi.set_surface_override_material(si, d)
	for c in n.get_children():
		_darken(c)

## Sable en relief sous les tréteaux (vue Matériel seulement : le nœud est caché en jeu).
func _build_sand() -> void:
	var half := 7.0
	# 20 cm entre les sommets (le relief du jeu a un pas de 6-7 m, les rides sont dans le
	# shader) : 4x moins de hauteurs calculées au chargement (remi 13 déc.)
	var n := 70
	var c := global_position if is_inside_tree() else position
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n + 1:
		for i in n + 1:
			var x := -half + 2.0 * half * float(i) / n
			var z := -half + 2.0 * half * float(j) / n
			var y: float = main.terrain.height(c.x + x, c.z + z) + 0.03
			st.set_uv(Vector2(float(i) / n, float(j) / n))
			st.add_vertex(Vector3(c.x + x, y, c.z + z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + n + 1)
			st.add_index(a + 1)
			st.add_index(a + n + 2)
			st.add_index(a + n + 1)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "SetupSand"
	mi.mesh = st.commit()
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/setup_sand.gdshader")
	var p := Terrain.load_pbr("sand")
	if p.has("albedo"):
		mat.set_shader_parameter("tex_sand", p["albedo"])
	if p.has("normal"):
		mat.set_shader_parameter("nrm_sand", p["normal"])
	if p.has("rough"):
		mat.set_shader_parameter("rgh_sand", p["rough"])
	var tm: ShaderMaterial = main.terrain.material if main.terrain and "material" in main.terrain else null
	if tm != null:
		mat.set_shader_parameter("sand_col", tm.get_shader_parameter("sand_col"))
		mat.set_shader_parameter("grade", tm.get_shader_parameter("grade"))
	mat.set_shader_parameter("half_size", half)
	mat.set_shader_parameter("center", Vector2(c.x, c.z))
	mat.set_shader_parameter("ripple_dir", Settings.wind_to_dir())
	mi.material_override = mat
	add_child(mi)
	mi.global_transform = Transform3D.IDENTITY

func _build_box_stands() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.3, 0.2)
	wood.roughness = 0.85
	var pad := StandardMaterial3D.new()
	pad.albedo_color = Color(0.12, 0.16, 0.22)
	pad.roughness = 0.95
	for z in STAND_Z:
		var top := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.08, 0.16)
		top.mesh = bm
		top.material_override = pad
		top.position = Vector3(0, STAND_H - 0.08, z)
		_stands.add_child(top)
		for x in [-0.36, 0.36]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.06, STAND_H, 0.06)
			leg.mesh = lm
			leg.material_override = wood
			leg.position = Vector3(x, STAND_H * 0.5 - 0.06, z)
			leg.rotation.z = signf(x) * 0.16
			_stands.add_child(leg)

## Relit les réglages : aileron (reconstruit la planche), voile et pied de mât.
var _board_key := ""
func rebuild() -> void:
	var wg := sport == "wingfoil"
	var bm: String = "wingfoil" if wg else str(Settings.board_model)
	var bl: float = (Settings.wing_board_l if Settings.wing_board_l > 0.0 else -1.0) if wg else float(Settings.board_l)
	var fc: float = (Settings.wing_foil_cm2 if Settings.wing_foil_cm2 > 0.0 else 1900.0) if wg else float(Settings.foil_cm2)
	var key := "%s|%s|%s|%s|%s" % [Settings.fin_cm, bm, bl, fc, floating]
	if key != _board_key:
		if board:
			board.queue_free()
		board = Gear.build_board(Color(1.0, 0.42, 0.18), Settings.fin_cm, bm, bl, fc)
		# la forme active de Gear sert au rider du joueur : on remet celle du joueur
		Gear.use_shape(str(Settings.board_model), float(Settings.board_l))
		hull.add_child(board)
		hull.move_child(board, 0)
		_board_key = key
		if not floating:
			_place_foil()   # au-dessus de l'eau, le foil reste monté
	rig.visible = not wg
	var wk := "%s" % Settings.wing_m2 if wg else ""
	if wk != _wing_key:
		_wing_key = wk
		if _wing != null:
			_wing.queue_free()
			_wing = null
		if wg:
			_wing = WingRigScript.build(Settings.wing_m2 if Settings.wing_m2 > 0.0 else 5.0, WingRigScript.saved_palette())
			hull.add_child(_wing)
			# au-dessus de la planche, bord d'attaque vers l'avant, toile vers la caméra (trois quarts)
			var span := Vector3(0.25, 0.35, -1.0).normalized()
			var tail := Vector3(1.0, -0.5, 0.15).normalized()
			var up := tail.cross(span).normalized()
			tail = span.cross(up).normalized()
			_wing.transform = Transform3D(Basis(span, up, tail), Vector3(-0.6, 1.55, 0.9))
	if wg:
		return
	rig.configure(sail_lock if sail_lock > 0.0 else Settings.sail_m2, Settings.outhaul, Settings.sail_model, Settings.boom_h)
	rig.position = _mast_foot()
	Gear.set_mast_foot(board, Settings.mast_foot)

## Planche de foil sur tréteaux : le foil monté (85 cm de mât) passerait dans le sable.
## Il est posé debout à côté, sur son aile et son stab, comme démonté pour le transport.
func _place_foil() -> void:
	var f := board.get_node_or_null("Foil") as MeshInstance3D if board != null else null
	if f == null:
		return
	var ab := f.mesh.get_aabb()
	# à côté de la planche (tribord, vers l'avant), fuselage parallèle à la planche
	f.position = Vector3(1.05, -STAND_H - ab.position.y + 0.005, -0.35)
	f.rotation = Vector3(0.0, 0.25, 0.0)

func _mast_foot() -> Vector3:
	return Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, Settings.mast_foot)

func tick(dt: float) -> void:
	if not visible:
		return
	_t += dt
	# nez au vent : la voile se met en drapeau et faseille sous le vent
	var wf := Settings.wind_from_dir()
	var want := atan2(-wf.x, -wf.y)
	_yaw = want if _t <= dt else lerp_angle(_yaw, want, 1.0 - exp(-1.5 * dt))
	rotation.y = _yaw
	var g: float = main.wind.gust_factor(global_position.x, global_position.z)
	var w01 := clampf(Settings.wind_ms() * g / 12.0, 0.0, 1.4)
	# voile lattée sur tréteaux : à peine un frémissement de chute
	_flap = lerpf(_flap, 0.04 + 0.06 * w01, 1.0 - exp(-3.0 * dt))
	# le gréement oscille autour du lit du vent
	var swing := sin(_t * 0.9) * 0.04 + sin(_t * 2.3 + 1.0) * 0.015 * w01
	rig.rotation = Vector3(0, swing, 0)
	if not rig.visible:
		return   # wingfoil : pas de gréement
	var camber := lerpf(0.1, 0.03, Settings.outhaul)
	rig.set_state(1.0, 0.02 + absf(swing) * 0.5, camber, 0.6, _flap, dt)

## rack_centre_a (remi 23 déc.) : éclairage studio de MY SETUP sur fond bleu. Une clé chaude de trois quarts
## (côté caméra, avec ombres), un remplissage froid côté opposé, un contre-jour pour détacher la planche
## et la voile du fond, une lumière de dessus pour le haut de la voile. Enfants de la scène : ils tournent
## avec elle (la caméra de zoom est à _yaw + 0,75) et ne sont actifs que sur le fond bleu.
var _studio: Node3D = null

func set_studio(on: bool) -> void:
	if on and _studio == null:
		_build_studio()
	if _studio != null:
		_studio.visible = on

func _build_studio() -> void:
	_studio = Node3D.new()
	_studio.name = "Studio"
	add_child(_studio)
	var key := SpotLight3D.new()
	key.position = Vector3(3.4, 5.2, 4.6)
	key.spot_range = 30.0
	key.spot_angle = 48.0
	key.spot_attenuation = 0.6
	key.light_energy = 2.4
	key.light_color = Color(1.0, 0.96, 0.9)
	key.shadow_enabled = true
	key.shadow_blur = 1.6
	_studio.add_child(key)
	key.transform = Transform3D(Basis.looking_at(Vector3(0.0, 1.8, 0.0) - key.position, Vector3.UP), key.position)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-4.0, 2.0, 3.0)
	fill.omni_range = 18.0
	fill.omni_attenuation = 0.8
	fill.light_energy = 0.9
	fill.light_color = Color(0.78, 0.88, 1.0)
	fill.light_specular = 0.4
	_studio.add_child(fill)
	var rim := SpotLight3D.new()
	rim.position = Vector3(-2.6, 4.2, -5.2)
	rim.spot_range = 30.0
	rim.spot_angle = 50.0
	rim.spot_attenuation = 0.6
	rim.light_energy = 3.0
	rim.light_color = Color(0.85, 0.93, 1.0)
	_studio.add_child(rim)
	rim.transform = Transform3D(Basis.looking_at(Vector3(0.0, 1.8, 0.0) - rim.position, Vector3.UP), rim.position)
	var top := OmniLight3D.new()
	top.position = Vector3(0.0, 8.0, 1.0)
	top.omni_range = 16.0
	top.light_energy = 1.2
	top.light_specular = 0.2
	_studio.add_child(top)

## Point visé et distance de la caméra pour chaque partie du matériel.
func focus(part: String) -> Dictionary:
	var d := _focus_raw(part)
	# angle de vue fixe par rapport à la planche (trois quarts avant, côté pont)
	d["yaw"] = _yaw + 0.75
	return d

func _focus_raw(part: String) -> Dictionary:
	var mast := hull.to_global(_mast_foot())
	match part:
		"sail":
			var sm := sail_lock if sail_lock > 0.0 else Settings.sail_m2
			var h := 2.0 + sm * 0.12
			return {"target": mast + Vector3(0, h, 0) + global_transform.basis.z * 1.2, "dist": 4.6 + sm * 0.26, "pitch": 0.05}
		"outhaul":
			var hands := rig.hand_targets(1.0)
			var f: Vector3 = hands.get("front", mast)
			var b: Vector3 = hands.get("back", mast)
			var clew := b + (b - f).normalized() * 0.7
			return {"target": clew, "dist": 2.4, "pitch": 0.25}
		"board":
			return {"target": hull.to_global(Vector3(0, 0.1, 0.1)), "dist": 2.9, "pitch": 0.55}
		"fin":
			return {"target": hull.to_global(Vector3(0, -0.35, 1.05)), "dist": 2.0, "pitch": -0.12}
		"wing":
			var f := board.get_node_or_null("Foil") as Node3D if board != null else null
			if f != null:
				return {"target": f.to_global(Vector3(0.0, -0.55, 0.45)), "dist": 2.6, "pitch": 0.3}
		"boom":
			var hb := rig.hand_targets(1.0)
			var fb: Vector3 = hb.get("front", mast + Vector3(0, 1.4, 0))
			return {"target": fb + Vector3(0, -0.25, 0), "dist": 2.8, "pitch": 0.12}
		"mastfoot":
			return {"target": mast + Vector3(0, 0.05, 0), "dist": 2.2, "pitch": 0.45}
	return {"target": hull.global_position + Vector3(0, 1.2, 0), "dist": 5.6, "pitch": 0.15}
