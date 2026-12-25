extends Node3D
## Accueil "bouée" (remi 20 déc.) : un seul plan, sans le planchiste. Caméra presque au ras de
## l'eau, grosse bouée de parcours jaune au premier plan, soleil bas en contre-jour, et au fond
## quelques planchistes qui naviguent au travers. Scène légère : une bouée, 5 gréements simples
## (planche + voile du jeu + silhouette en capsules), aucun décor construit, aucune physique.
##
## Même interface que home_scene.gd pour main.gd (tick, cam_global_k, cam_look_k, cam_fov...,
## set_actors_visible, _tag_layers). Pas de crique : coast = null (MY SETUP garde son lieu).
## Repère local : caméra au-dessus de l'origine, regard vers -Z (la mer et l'horizon).
## Pas de class_name : preload.

const SailRigScript := preload("res://scripts/player/sail_rig.gd")
const MENU_SAT := 1.0
const SUN_EL_DEG := 6.0          # soleil bas, dans le haut du cadre
const SUN_SIDE_DEG := 9.0        # un peu à droite du centre (même convention que home_scene)
const MENU_DOF := true
const DOF_FAR := 28.0            # bouée nette, planchistes du fond un peu flous
const DOF_TRANS := 70.0
const DOF_AMOUNT := 0.035

const CAM_POS := Vector3(0.0, 1.35, 0.0)
const CAM_LOOK := Vector3(0.35, 1.9, -40.0)
## 2e point de vue (menus suivants) : on se lève un peu et on tourne vers la droite.
const CAM_B_POS := Vector3(0.6, 2.4, 1.5)
const CAM_B_LOOK := Vector3(9.0, 2.2, -40.0)
const BUOY_POS := Vector3(4.5, 0.0, -19.0)  # bouée de chenal (8,9 m) au tiers droit de l'écran (22 déc., remi : 1/3 depuis la droite)
const BeaconKit := preload("res://scripts/world/beacon_kit.gd")
const BUOY_HW := 0.75
const BUOY_HH := 0.8
const BUOY_DRAFT := 0.0   # origine de la balise = flottaison
## Planchistes du fond : [distance (m), départ latéral (m), vitesse (m/s), sens (+1 vers la droite), voile / aile m²,
## sport "ws" windsurf | "wf" windfoil | "wg" wingfoil] (fond_3sports_a : les trois sports mélangés)
const RIDERS := [
	[34.0, 8.0, 8.5, 1.0, 6.2, "ws"],
	[46.0, -22.0, 7.0, -1.0, 5.0, "wg"],
	[70.0, 30.0, 10.0, 1.0, 6.8, "wf"],
	[100.0, -60.0, 9.0, -1.0, 5.8, "ws"],
	[135.0, 70.0, 7.5, 1.0, 5.5, "wg"],
	[175.0, -20.0, 10.5, -1.0, 7.0, "wf"],
]
const WingRigScript := preload("res://scripts/player/wing_rig.gd")
const FOIL_FLY := 0.55            # hauteur de vol de la planche (windfoil, wingfoil)
const WRAP := 130.0               # demi-largeur du couloir (hors du cadre à ces distances)
const WIND_FROM := -1.0           # sens de vent choisi au banc : planchiste côté caméra, voile derrière lui en contre-jour

var main: Node
var coast: Node3D = null
var cam_pos := CAM_POS
var cam_look := CAM_LOOK
var cam_fov := 42.0
var cam_roll := 0.0
var cam_sway := 0.6
var cam_travel_s := 1.6
var _t := 0.0
var _built := false
var _buoy: Node3D
var _riders: Array = []           # [{node, z, x, v, dir, posed}]

func setup(p_main: Node) -> void:
	main = p_main
	if _built:
		return
	_built = true
	_build_buoy()
	for r: Array in RIDERS:
		_add_rider(r)
	# build_board change la forme active de Gear (sert au rider du joueur) : on remet celle du joueur
	Gear.use_shape(str(UITheme.sget("board_model", "slalom")), float(UITheme.sget("board_l", 0.0)))

## Même construction que setup(), en coroutine : step.call(texte) est attendu entre la bouée et chaque
## planchiste (écran de chargement qui avance, main.gd).
func setup_async(p_main: Node, step: Callable) -> void:
	main = p_main
	if _built:
		return
	_built = true
	_build_buoy()
	for r: Array in RIDERS:
		await step.call()
		_add_rider(r)
	Gear.use_shape(str(UITheme.sget("board_model", "slalom")), float(UITheme.sget("board_l", 0.0)))

func place(origin: Vector3, look_dir: Vector3) -> void:
	var f := Vector3(look_dir.x, 0.0, look_dir.z)
	if f.length_squared() < 1e-6:
		f = Vector3.FORWARD
	f = f.normalized()
	# -Z local = regard
	global_transform = Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), Vector3(origin.x, 0.0, origin.z))

func _tag_layers(_n: Node) -> void:
	pass

func set_actors_visible(_v: bool) -> void:
	pass

# --- Bouée --------------------------------------------------------------------------------

func _build_buoy() -> void:
	_buoy = Node3D.new()
	_buoy.name = "Bouee"
	add_child(_buoy)
	# remi : pas de bouée de course, la plus grosse bouée de chenal (latérale bâbord, IALA A)
	var bd: Dictionary = BeaconKit.build(BeaconKit.Variant.GROSSE, BeaconKit.Mark.BABORD, 6.0, false)
	var mi := MeshInstance3D.new()
	mi.mesh = bd.mesh
	mi.material_override = BeaconKit.material(BeaconKit.Variant.GROSSE, BeaconKit.Mark.BABORD, 3.1)
	mi.set_instance_shader_parameter("glow", 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_buoy.add_child(mi)
	_buoy.rotation.y = 0.35

# --- Planchistes du fond ------------------------------------------------------------------

func _dark(c: Color, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _capsule(par: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	var d := b - a
	cm.radius = r
	cm.height = maxf(d.length() + 2.0 * r, 2.0 * r + 0.01)
	cm.radial_segments = 8
	cm.rings = 2
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
	par.add_child(mi)

func _add_rider(r: Array) -> void:
	var holder := Node3D.new()
	holder.name = "Planchiste"
	add_child(holder)
	# cadre "planche" : nez vers -Z local de la planche ; tourné pour aller vers +X ou -X
	var frame := Node3D.new()
	holder.add_child(frame)
	var dir: float = r[3]
	frame.rotation.y = -PI * 0.5 * dir
	var kind := str(r[5]) if r.size() > 5 else "ws"
	var fly := FOIL_FLY if kind != "ws" else 0.0
	frame.position.y = fly
	var model := "slalom" if kind == "ws" else ("foil" if kind == "wf" else "wingfoil")
	var board: Node3D = Gear.build_board(Color(0.95, 0.4, 0.15), 40.0, model, -1.0, 1750.0 if kind == "wf" else 1900.0, false)
	frame.add_child(board)
	# côté du planchiste (au vent) : réglé au banc pour qu'il soit côté caméra, en silhouette
	# devant sa voile éclairée par derrière, quel que soit son sens.
	var side := dir * WIND_FROM
	var rig: Node3D = null
	var wing: Node3D = null
	if kind == "wg":
		# aile tenue au-dessus de la tête : envergure dans l'axe de la planche, bord d'attaque au vent,
		# toile vers le dessous du vent
		wing = WingRigScript.build(float(r[4]))
		frame.add_child(wing)
		var span := Vector3(0.0, 0.32, -1.0).normalized()           # X aile : vers l'avant, un peu levé
		var tail := Vector3(side, -0.45, 0.0).normalized()           # Z aile : vers le dessous du vent
		var up := tail.cross(span).normalized()
		tail = span.cross(up).normalized()
		wing.transform = Transform3D(Basis(span, up, tail), Vector3(-side * 0.15, 1.95, 0.05))
	else:
		rig = SailRigScript.new()
		frame.add_child(rig)
		rig.call("configure", float(r[4]), 0.7, "foil" if kind == "wf" else "slalom")
		rig.call("set_state", side, 0.32, 0.6, 0.3, 0.0, 0.0)
		# mât penché vers l'arrière et au vent (comme windsurfer.gd)
		rig.transform = Transform3D(Basis(Vector3.BACK, side * 0.22) * Basis(Vector3.RIGHT, 0.12), Gear.MAST_FOOT)
	_riders.append({"node": holder, "frame": frame, "rig": rig, "wing": wing, "kind": kind, "side": side, "z": -float(r[0]), "x": float(r[1]),
		"v": float(r[2]), "dir": dir, "posed": false, "ph": randf() * TAU})

## Silhouette du planchiste (capsules sombres) : pieds dans les straps au vent, corps penché au
## vent, bras jusqu'aux poignées du wishbone. Posée une fois, quand le gréement est dans l'arbre.
func _pose_rider(rd: Dictionary) -> void:
	var frame: Node3D = rd.frame
	var rig: Node3D = rd.rig
	var sd: float = rd.side
	var suit := _dark(Color(0.035, 0.04, 0.05))
	var skin := _dark(Color(0.55, 0.4, 0.3), 0.6)
	var inv := frame.global_transform.affine_inverse()
	var hf: Vector3
	var hb: Vector3
	var foot_f: Vector3
	var foot_b: Vector3
	var hip: Vector3
	var sh: Vector3
	if rd.get("kind", "ws") == "wg":
		var wg: Node3D = rd.wing
		var wr: Object = wg.get_meta("wing_rig")
		var wxf := frame.global_transform.affine_inverse() * wg.global_transform
		hf = wxf * (wr.call("handle_point", 0) as Vector3)
		hb = wxf * (wr.call("handle_point", 1) as Vector3)
		foot_f = Vector3(0.0, 0.12, -0.05)
		foot_b = Vector3(sd * 0.04, 0.11, 0.42)
		hip = Vector3(-sd * 0.18, 0.86, 0.2)
		sh = Vector3(-sd * 0.3, 1.38, 0.12)
	else:
		var hands: Dictionary = rig.call("hand_targets", sd)
		hf = inv * (hands.get("front", Vector3.ZERO) as Vector3)
		hb = inv * (hands.get("back", Vector3.ZERO) as Vector3)
		var wx := -sd * 0.2                      # rail au vent (x planche)
		foot_f = Vector3(wx, 0.16, 0.55)
		foot_b = Vector3(wx * 1.1, 0.15, 1.05)
		hip = Vector3(-sd * 0.72, 0.82, 0.78)
		sh = Vector3(-sd * 0.98, 1.3, 0.6)
	_capsule(frame, foot_f, hip, 0.075, suit)
	_capsule(frame, foot_b, hip, 0.075, suit)
	_capsule(frame, hip, sh, 0.16, suit)
	var head := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.11
	sp.height = 0.22
	sp.radial_segments = 8
	sp.rings = 4
	head.mesh = sp
	head.material_override = skin
	head.position = sh + Vector3(-sd * 0.06, 0.2, -0.04)
	frame.add_child(head)
	_capsule(frame, sh + Vector3(0, 0, -0.16), hf, 0.05, suit)
	_capsule(frame, sh + Vector3(0, 0, 0.16), hb, 0.05, suit)
	rd.posed = true

# --- Caméra ----------------------------------------------------------------------------

func cam_global_k(k: float) -> Transform3D:
	var e := to_global(cam_pos.lerp(CAM_B_POS, k))
	var l := cam_look_k(k)
	return Transform3D(Basis.looking_at(l - e, Vector3.UP), e)

func cam_look_k(k: float) -> Vector3:
	return to_global(cam_look.lerp(CAM_B_LOOK, k))

func cam_global() -> Transform3D:
	return cam_global_k(0.0)

# --- Animation ----------------------------------------------------------------------------

func _wave(lp: Vector3) -> Vector4:
	var waves = main.get("waves") if is_instance_valid(main) else null
	if waves == null:
		return Vector4(0.0, 0.0, 0.0, 0.0)
	var g := to_global(lp)
	var t: float = main.get("time_s") if main.get("time_s") != null else _t
	return waves.sample(g.x, g.z, t)

func tick(dt: float) -> void:
	if not _built or not is_inside_tree():
		return
	_t += dt
	# bouée sur la houle
	var s := _wave(BUOY_POS)
	var up := global_transform.basis.inverse() * Vector3(-s.y * 0.5, 1.0, -s.z * 0.5).normalized()
	_buoy.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, 0.35), BUOY_POS + Vector3(0.0, s.x - BUOY_DRAFT, 0.0))
	for rd: Dictionary in _riders:
		if not rd.posed:
			_pose_rider(rd)
		var x: float = rd.x + float(rd.v) * float(rd.dir) * dt
		if x > WRAP:
			x -= 2.0 * WRAP
		elif x < -WRAP:
			x += 2.0 * WRAP
		rd.x = x
		var p := Vector3(x, 0.0, float(rd.z))
		var w := _wave(p)
		var n: Node3D = rd.node
		var ph: float = rd.ph
		n.position = Vector3(x, w.x + 0.02 * sin(_t * 3.1 + ph), float(rd.z))
		# léger tangage sur le clapot, gîte au vent constante
		n.rotation = Vector3(0.025 * sin(_t * 1.7 + ph), 0.0, 0.03 * sin(_t * 1.3 + ph))
