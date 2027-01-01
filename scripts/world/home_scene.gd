extends Node3D
## Scène de l'écran d'accueil (remi 12-13 déc.) : notre planchiste debout sur une plage de la
## vraie map (Hookoka au démarrage), dos à la mer, vu de face, en idle, qui porte son matériel
## comme pour aller à l'eau : planche sur la tranche sous le bras droit (main dans le footstrap
## avant), main gauche au wishbone, gréement couché à côté de lui, pied de mât dans le sable.
##
## Décor (remi 16 déc., "mets-la en Bretagne") : une crique de granit rose construite par
## home_coast.gd (sable clair, pointes de lande, blocs arrondis), posée au large ; la mer, le ciel
## et l'horizon sont ceux du jeu. Ici le matériel et le perso (même GLB que le joueur, posé par
## une IK maison, rien n'est re-riggé). Pas de class_name : preload (voir windsurf-fins).
##
## Repère local : le planchiste est à l'origine (semelles à y = 0) et regarde +Z, vers la
## caméra et la terre ; la mer est derrière lui (-Z). Sa main gauche est du côté +X (à droite
## de l'écran), sa droite du côté -X.

const RiderLook := preload("res://scripts/player/rider_look.gd")
const CHAR_SCENE := RiderLook.SCENE   # même GLB que le joueur, apparence CUSTOM > RIDER
const HARNESS := "res://assets/characters/harnais.glb"
const SailRigScript := preload("res://scripts/player/sail_rig.gd")
const Coast := preload("res://scripts/world/home_coast.gd")
## Saturation du décor et de l'image de l'accueil (remi 16 déc. : "trop saturé").
const DECOR_SAT := 0.88     # 17 déc. : "triste" -> on remonte la couleur (était 0,86)
const MENU_SAT := 0.95      # saturation de l'environnement pendant l'accueil (x l'habituel ; était 0,82)
## Soleil de l'accueil (remi 17 déc.) : bas, en contre-jour, visible en haut du cadre, un peu à droite.
const SUN_EL_DEG := 5.5
const SUN_SIDE_DEG := 8.0

# --- Cadrage --------------------------------------------------------------------------
const CAM_POS := Vector3(1.0, 1.85, 6.6)    # devant lui, un peu sur sa droite, plus haut pour voir le matériel au sol
const CAM_LOOK := Vector3(0.45, 0.62, -0.7)
const CAM_FOV := 40.0
# fond flou pendant l'accueil (profondeur de champ, voir main._menu_dof) : MENU_DOF = false le coupe
const MENU_DOF := true
const DOF_FAR := 12.0
const DOF_TRANS := 26.0
const DOF_AMOUNT := 0.05
## 2e point de vue (menus après l'accueil, remi 13 déc.) : la caméra tourne autour de PIVOT,
## plus loin et plus haut, du côté du matériel, et regarde vers la mer par-dessus la voile.
const PIVOT := Vector3(0.6, 0.0, -0.3)
const CAM_B_TURN := 1.05          # rotation autour du planchiste (rad)
const CAM_B_DIST := 1.3           # distance x1,3
const CAM_B_H := 2.5
const CAM_B_LOOK := Vector3(-0.6, 0.9, -3.6)
const CAM_TRAVEL_S := 1.8         # durée du travelling

# --- Portage (repère local du planchiste) ---------------------------------------------
## Matériel à plat sur le sable (remi 13 déc.), à la gauche du planchiste (+X) : planche pont
## en l'air, nez vers l'avant gauche ; mât couché qui part vers l'arrière gauche, voile étalée
## derrière (vers la mer), côté imprimé vers le ciel (normale du gréement = +Y).
const BOARD_C := Vector3(1.75, 0.0, 0.75)      # centre de la planche au sol
const BOARD_AXIS := Vector3(0.8, 0.0, 0.6)     # sens du nez
const MAST_DIR := Vector3(0.6, 0.0, -0.8)
## Corde (du mât vers le point d'écoute) : vers l'arrière droite, à plat.
const CHORD_DIR := Vector3(-0.8, 0.0, -0.6)
const SAIL_M2 := 6.2

# --- Pose -------------------------------------------------------------------------------
const FOOT_L := Vector3(0.15, 0.0, 0.05)
const FOOT_R := Vector3(-0.16, 0.0, 0.06)   # pied libre un peu devant, genou relâché
const HIP_H := 0.985                   # hauteur du bassin debout (jambes presque tendues)
const SHOULDER_DROP := 0.16            # descente des clavicules (rad)
const GRIP_BOOM_S := 0.3               # main gauche sur le wishbone (0 = tête)

var main: Node
var coast: Node3D
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
## Réglables en direct par le debug de l'accueil (scripts/ui/home_debug.gd), initialisés aux constantes.
var cam_fov := CAM_FOV
var cam_roll := 0.0               # degrés
var cam_sway := 1.0               # amplitude du balancement lent (1 = d'origine)
var cam_travel_s := CAM_TRAVEL_S
var pivot := PIVOT
var cam_b_turn := CAM_B_TURN
var cam_b_dist := CAM_B_DIST
var cam_b_h := CAM_B_H
var cam_b_look := CAM_B_LOOK
## Retouches du planchiste, point par point : clé -> Vector3 (voir _dv). Vide = pose d'origine.
var dbg := {}
var dbg_idle := true              # false : respiration, appuis et regard figés
## Retouches du matériel : board_p/board_r, rig_p/rig_r (Vector3), rig_follow (bool), board_vis, rig_vis.
var dbg_gear := {}
var _board_base := Transform3D.IDENTITY
var _t := 0.0
var _built := false

# perso
var _char: Node3D
var _sk: Skeleton3D
var _rest: Array[Transform3D] = []
var _rest_local: Array[Transform3D] = []
var _par: PackedInt32Array
var _idx := {}
var _names: PackedStringArray
var _g: Array[Transform3D] = []
var _sk_inv := Transform3D.IDENTITY   # repère local -> repère du squelette
var _m_thigh := 0.39
var _m_shin := 0.39
var _m_uarm := 0.27
var _m_farm := 0.25

# matériel
var _carry: Node3D          # planche + gréement (bouge un peu d'un bloc au vent)
var _board: Node3D
var _rig: Node3D
var _rig_base := Transform3D.IDENTITY
var _look_t := 0.0
var _look := 0.0
var _look_target := 0.0
var _look_v := 0.0

func setup(p_main: Node) -> void:
	main = p_main
	if _built:
		return
	_built = true
	_build_coast()
	_build_gear()
	_build_char()
	_pose(0.0)
	_build_fill()
	cam_pos = CAM_POS
	cam_look = CAM_LOOK

## Pose la scène dans le monde : origine (pieds du planchiste) et cap de la caméra.
## `face` = direction (horizontale) du planchiste vers la caméra.
func place(origin: Vector3, face: Vector3) -> void:
	var f := Vector3(face.x, 0.0, face.z)
	if f.length_squared() < 1e-6:
		f = Vector3.BACK
	f = f.normalized()
	global_transform = Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), origin)
	if coast != null:
		coast.call("set_sea", origin.y + Coast.SEA)
	_fit_ground()
	_tag_layers(self)

## Origine monde pour que la mer du décor arrive à la hauteur sea_world (les pieds du
## planchiste sont alors 46 cm au-dessus).
static func origin_for_sea(x: float, z: float, sea_world: float = 0.0) -> Vector3:
	return Vector3(x, sea_world - Coast.SEA, z)

## Lumière d'appoint (remi 16 déc. : "gros problème d'éclairage") : le soleil du jeu est souvent
## derrière la scène, les faces vues par la caméra restent à l'ombre et tout paraît gris et
## plat. Un appoint doux venu de la caméra, sans ombre, ne touche que le décor, le planchiste
## et le matériel (calque 10), jamais la mer ni le ciel du jeu.
const FILL_LAYER := 1 << 9
var _fill: DirectionalLight3D

func _build_fill() -> void:
	_fill = DirectionalLight3D.new()
	_fill.name = "Appoint"
	_fill.light_color = Color(1.0, 0.92, 0.82)
	_fill.light_energy = 0.6
	_fill.shadow_enabled = false
	_fill.light_cull_mask = FILL_LAYER
	_fill.light_specular = 0.2
	add_child(_fill)
	# tourné vers l'avant gauche depuis la caméra, un peu d'en haut
	_fill.rotation = Vector3(-0.42, -0.35, 0.0)
	_tag_layers(self)

func _tag_layers(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers |= FILL_LAYER
	for c in n.get_children():
		_tag_layers(c)

## Masque le planchiste et son matériel (le Matériel pose la planche sur tréteaux à leur place).
func set_actors_visible(v: bool) -> void:
	if _char != null:
		_char.visible = v
	if _carry != null:
		_carry.visible = v

func _build_coast() -> void:
	coast = Coast.new()
	coast.name = "Crique"
	coast.set("sat", DECOR_SAT)
	add_child(coast)
	# zones à garder libres de touffes et de galets : planchiste et matériel au sol
	var zones: Array[Rect2] = [Rect2(-1.2, -1.2, 2.4, 2.6), Rect2(-0.6, -2.4, 5.0, 6.8)]
	coast.call("build", zones)

## Matériel posé sur le sable du décor : plan passant par trois points sous la planche et
## la voile (la plage est en pente), relevé de 2 cm.
func _fit_ground() -> void:
	if _carry == null or coast == null:
		return
	var pts := [BOARD_C, BOARD_C + MAST_DIR.normalized() * 3.2, BOARD_C + CHORD_DIR.normalized() * 2.2 + MAST_DIR.normalized() * 1.2]
	var loc: Array[Vector3] = []
	for p: Vector3 in pts:
		loc.append(Vector3(p.x, coast.call("ground_h", p.x, p.z), p.z))
	var n := (loc[1] - loc[0]).cross(loc[2] - loc[0]).normalized()
	if n.y < 0.0:
		n = -n
	var q := Quaternion(Vector3.UP, n)
	var c := (loc[0] + loc[1] + loc[2]) / 3.0
	var c0 := Vector3(c.x, 0.0, c.z)
	# rotation autour du centre des trois points, puis hauteur du sable à cet endroit
	_carry.transform = Transform3D(Basis(q), Vector3.ZERO).translated_local(-c0).translated(c0 + Vector3(0.0, c.y + 0.02, 0.0))

## Caméra entre l'accueil (k = 0) et le 2e point de vue (k = 1) : arc autour du planchiste
## (angle, distance et hauteur interpolés), pas une ligne droite.
func cam_global_k(k: float) -> Transform3D:
	var v := cam_pos - pivot
	var a0 := atan2(v.x, v.z)
	var r0 := Vector2(v.x, v.z).length()
	var a := a0 + cam_b_turn * k
	var r := r0 * lerpf(1.0, cam_b_dist, k)
	var h := lerpf(cam_pos.y, cam_b_h, k)
	var e := to_global(pivot + Vector3(sin(a) * r, h, cos(a) * r))
	var l := cam_look_k(k)
	return Transform3D(Basis.looking_at(l - e, Vector3.UP), e)

func cam_look_k(k: float) -> Vector3:
	return to_global(cam_look.lerp(cam_b_look, k))

func cam_global() -> Transform3D:
	var e := to_global(cam_pos)
	var l := to_global(cam_look)
	return Transform3D(Basis.looking_at(l - e, Vector3.UP), e)

func tick(dt: float) -> void:
	if not _built:
		return
	_t += dt
	_pose(dt)

# ----------------------------------------------------------------------------------------
# Retouches en direct (debug de l'accueil, scripts/ui/home_debug.gd)
# ----------------------------------------------------------------------------------------

## Valeur d'une retouche du planchiste (Vector3, zéro si absente).
func _dv(key: String) -> Vector3:
	return dbg.get(key, Vector3.ZERO)

## Rotation (degrés, x tangage, y lacet, z roulis) d'une retouche.
func _dr(key: String) -> Basis:
	var v: Vector3 = dbg.get(key, Vector3.ZERO)
	if v == Vector3.ZERO:
		return Basis.IDENTITY
	return Basis.from_euler(Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z)))

static func _about(pv: Vector3, b: Basis, off: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, pv + off) * Transform3D(b, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pv)

## Planchiste entier : position, lacet, échelle (clés ch_p, ch_yaw, ch_scale).
func apply_char_dbg() -> void:
	if _char == null:
		return
	var p: Vector3 = _dv("ch_p")
	var yaw: float = _dv("ch_yaw").x
	var sc: float = dbg.get("ch_scale", Vector3.ONE).x
	_char.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)) * Basis.from_scale(Vector3(sc, sc, sc)), p)

## Planche et voile : décalage et rotation autour de leur centre (planche) ou du pied de mât (voile).
func apply_gear_dbg() -> void:
	if _board == null or _rig == null:
		return
	var bp: Vector3 = dbg_gear.get("board_p", Vector3.ZERO)
	var br: Vector3 = dbg_gear.get("board_r", Vector3.ZERO)
	var rp: Vector3 = dbg_gear.get("rig_p", Vector3.ZERO)
	var rr: Vector3 = dbg_gear.get("rig_r", Vector3.ZERO)
	var d_board := _about(BOARD_C, Basis.from_euler(Vector3(deg_to_rad(br.x), deg_to_rad(br.y), deg_to_rad(br.z))), bp)
	var d_rig := _about(_rig_base.origin, Basis.from_euler(Vector3(deg_to_rad(rr.x), deg_to_rad(rr.y), deg_to_rad(rr.z))), rp)
	_board.transform = d_board * _board_base
	if bool(dbg_gear.get("rig_follow", true)):
		_rig.transform = d_board * d_rig * _rig_base
	else:
		_rig.transform = d_rig * _rig_base
	_board.visible = bool(dbg_gear.get("board_vis", true))
	_rig.visible = bool(dbg_gear.get("rig_vis", true))

# ----------------------------------------------------------------------------------------
# Matériel
# ----------------------------------------------------------------------------------------

func _build_gear() -> void:
	_carry = Node3D.new()
	_carry.name = "Materiel"
	add_child(_carry)
	var bm := str(Settings.board_model) if is_instance_valid(main) else "slalom"
	_board = Gear.build_board(Color(1.0, 0.42, 0.18), 44.0, bm, float(Settings.board_l) if is_instance_valid(main) else -1.0)
	# planche de foil posée à plat sur le sable : le foil (démonté) n'est pas affiché
	var foil_n := _board.get_node_or_null("Foil")
	if foil_n != null:
		foil_n.visible = false
	# à plat : pont vers le ciel, nez (-Z planche) selon BOARD_AXIS ; coque posée sur le sable
	var nose := BOARD_AXIS.normalized()
	var b := Basis(Vector3.UP.cross(-nose).normalized(), Vector3.UP, -nose)
	_board.transform = Transform3D(b, BOARD_C + Vector3(0.0, 0.035, 0.0))
	_board_base = _board.transform
	_carry.add_child(_board)
	var rig: Node3D = SailRigScript.new()
	_rig = rig
	_carry.add_child(rig)
	var sm := float(Settings.sail_m2) if is_instance_valid(main) else SAIL_M2
	var model := str(Settings.sail_model) if is_instance_valid(main) else "slalom"
	rig.call("configure", clampf(sm, 4.5, 7.8), 0.6, model)
	var my := MAST_DIR.normalized()
	var mz := (CHORD_DIR - my * CHORD_DIR.dot(my)).normalized()
	var mx := my.cross(mz).normalized()
	# pied de mât sur la planche (le gréement est monté), mât couché un peu au-dessus du sable
	var foot := _board.transform * Gear.MAST_FOOT
	_rig_base = Transform3D(Basis(mx, my, mz), foot)
	rig.transform = _rig_base
	rig.call("set_state", 1.0, 0.0, 0.03, 0.0, 0.02, 0.0)

## Prise de la main gauche sur le bras du wishbone le plus proche de l'épaule, en local.
func _boom_grip(shoulder: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := INF
	for sg in [1.0, -1.0]:
		var p: Vector3 = _carry.transform * (_rig.transform * (_rig.call("boom_point", GRIP_BOOM_S, sg) as Vector3))
		var d := p.distance_to(shoulder)
		if d < bd:
			bd = d
			best = p
	return best

## Footstrap avant (côté haut de la planche sur sa tranche), en local.
func _strap_grip() -> Vector3:
	var a := _carry.transform * (_board.transform * (Gear.STRAP_FRONT + Vector3(0.0, 0.035, 0.0)))
	var b := _carry.transform * (_board.transform * (Vector3(-Gear.STRAP_FRONT.x, Gear.STRAP_FRONT.y + 0.035, Gear.STRAP_FRONT.z)))
	return a if a.y > b.y else b

func _deck_normal() -> Vector3:
	return (_carry.transform.basis * _board.transform.basis * Vector3.UP).normalized()

# ----------------------------------------------------------------------------------------
# Planchiste : GLB du joueur, IK maison
# ----------------------------------------------------------------------------------------

func _build_char() -> void:
	_char = (load(CHAR_SCENE) as PackedScene).instantiate()
	_char.name = "Planchiste"
	add_child(_char)
	_sk = _char.find_children("*", "Skeleton3D", true, false)[0]
	_sk_inv = (_char.transform * _rel(_char, _sk)).affine_inverse()
	_skin_materials(_char)
	_apply_look()
	if ResourceLoader.exists("res://scripts/core/custom.gd"):
		load("res://scripts/core/custom.gd").bus().changed.connect(func(sec: String) -> void:
			if sec == RiderLook.SECTION and is_instance_valid(_char):
				_apply_look())
	for i in _sk.get_bone_count():
		_idx[_sk.get_bone_name(i)] = i
		_names.append(_sk.get_bone_name(i))
		_par.append(_sk.get_bone_parent(i))
		_rest.append(_sk.get_bone_global_rest(i))
		_rest_local.append(_sk.get_bone_rest(i))
	_g.resize(_rest.size())
	_m_thigh = _rp("LeftUpLeg").distance_to(_rp("LeftLeg"))
	_m_shin = _rp("LeftLeg").distance_to(_rp("LeftFoot"))
	_m_uarm = _rp("LeftArm").distance_to(_rp("LeftForeArm"))
	_m_farm = _rp("LeftForeArm").distance_to(_rp("LeftHand"))
	# harnais du joueur, accroché au bassin (mêmes réglages que meshy_rider)
	if ResourceLoader.exists(HARNESS):
		var ba := BoneAttachment3D.new()
		ba.bone_name = "Hips"
		_sk.add_child(ba)
		var hn: Node3D = (load(HARNESS) as PackedScene).instantiate()
		ba.add_child(hn)
		var hs := Vector3(0.93, 0.9, 0.93) * RiderLook.RiderBuild.harness_fit(RiderLook.player_look())
		var hc := Vector3(-0.01, 0.97, -0.03)
		var shrink := Transform3D(Basis.from_scale(hs), hc - hs * hc + Vector3(0.0, 0.02, 0.01))
		hn.transform = _rest[_idx["Hips"]].affine_inverse() * shrink

func _apply_look() -> void:
	RiderLook.apply(_char, RiderLook.player_look(), load("res://shaders/rider_skin.gdshader"))
	RiderLook.apply_gear_tune(_char)

static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != root:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t

func _skin_materials(sc: Node) -> void:
	var sh: Shader = load("res://shaders/rider_skin.gdshader")
	for nd in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var smt := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if smt == null or smt.albedo_texture == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("albedo_tex", smt.albedo_texture)
			if smt.roughness_texture:
				m.set_shader_parameter("orm_tex", smt.roughness_texture)
			if smt.normal_texture:
				m.set_shader_parameter("normal_tex", smt.normal_texture)
			mi.set_surface_override_material(i, m)

func _rp(n: String) -> Vector3:
	return _rest[_idx[n]].origin

static func _frame(y: Vector3, z: Vector3) -> Basis:
	var yy := y.normalized()
	var zz := z - yy * z.dot(yy)
	if zz.length_squared() < 1e-8:
		zz = Vector3.FORWARD - yy * yy.z
		if zz.length_squared() < 1e-8:
			zz = Vector3.RIGHT
	zz = zz.normalized()
	return Basis(yy.cross(zz), yy, zz)

static func _aim_frame(d0: Vector3, p0: Vector3, d1: Vector3, p1: Vector3) -> Basis:
	return _frame(d1, p1) * _frame(d0, p0).inverse()

static func _ik(a: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d := t - a
	var dist := clampf(d.length(), 0.01, (l1 + l2) * 0.999)
	var dir := d.normalized() if d.length_squared() > 1e-8 else Vector3.DOWN
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var p := pole - dir * dir.dot(pole)
	p = p.normalized() if p.length_squared() > 1e-8 else Vector3.FORWARD
	return a + dir * (l1 * ca) + p * (l1 * sqrt(1.0 - ca * ca))

static func _pole_of(root: Vector3, mid: Vector3, tip: Vector3) -> Vector3:
	var d := tip - root
	if d.length_squared() < 1e-8:
		return mid - root
	d = d.normalized()
	return mid - (root + d * (mid - root).dot(d))

func _aim(i: int, c: int, dir: Vector3, pole: Vector3, rest_pole: Vector3) -> Basis:
	var r0 := _rest[c].origin - _rest[i].origin
	return _aim_frame(r0, rest_pole, dir, pole) * _rest[i].basis

## Idle : respiration, bassin qui balance d'un appui à l'autre, tête qui regarde à gauche, à
## droite puis revient ; le gréement bouge un peu au vent et les bras le suivent.
func _pose(dt: float) -> void:
	if _sk == null:
		return
	var t := _t
	# gréement : léger tangage au vent autour du pied de mât, planche qui suit à peine
	# matériel posé : seule la chute de la voile frémit un peu au vent
	var g := 0.5 + 0.5 * sin(t * 0.37)
	_rig.call("set_state", 1.0, 0.0, 0.03, 0.0, 0.015 + 0.02 * g, dt)
	# regard : se pose sur une cible, y reste, puis en change (gauche, face, droite, la mer)
	# remi 13 déc. : tête plus lente, plus douce, moins loin. Cible tenue 4 à 7 s ; ressort
	# amorti critique (démarrage et arrêt sans à-coup), ~2 s pour passer d'une cible à l'autre.
	_look_t -= dt
	if _look_t <= 0.0:
		var opts := [0.0, 0.28, -0.3, 0.12, -0.14, 0.34]
		_look_target = opts[int(t * 7.3) % opts.size()]
		_look_t = 4.0 + fmod(t * 1.7, 3.0)
	if dt > 0.0:
		var w := 1.6
		var acc := w * w * (_look_target - _look) - 2.0 * w * _look_v
		_look_v += acc * dt
		_look += _look_v * dt
	else:
		_look = _look_target
	if not dbg_idle:
		_look_target = 0.0
		_look = 0.0
		_look_v = 0.0
	var breath := sin(t * 1.35) if dbg_idle else 0.0
	var shift := sin(t * 0.42) if dbg_idle else 0.0
	# bassin (remi 14 déc. : idle naturel) : poids sur la jambe gauche, tendue ; hanche droite
	# qui descend, genou droit relâché. L'appui ne fait que respirer un peu, il ne balance plus.
	var wgt := 0.85 + 0.15 * shift
	var pelvis := Vector3(0.045 * wgt, HIP_H, 0.025) + _dv("pelvis_p")
	var r_hips := _dr("pelvis_r") * Basis(Vector3.UP, 0.06 * wgt) * Basis(Vector3.BACK, 0.05 * wgt)
	# buste : droit, épaules basses (contre-bascule des hanches), un peu tourné vers le gréement
	var r_chest := _dr("chest_r") * Basis(Vector3.UP, 0.08 + 0.02 * shift) * Basis(Vector3.BACK, -0.035 * wgt) * Basis(Vector3.RIGHT, 0.03 + 0.012 * breath)
	var r_head := _dr("head_r") * Basis(Vector3.UP, _look * 0.8 + 0.04) * Basis(Vector3.RIGHT, -0.05 - 0.03 * absf(_look) + 0.008 * breath)
	var q_h := Quaternion(r_hips)
	var q_c := Quaternion(r_chest)
	var rot := {
		"Spine": Basis(q_h.slerp(q_c, 0.35)),
		"Spine01": Basis(q_h.slerp(q_c, 0.7)),
		"Spine02": r_chest,
		"neck": Basis(q_c.slerp(Quaternion(r_head), 0.45)),
		"Neck": Basis(q_c.slerp(Quaternion(r_head), 0.45)),
		"Head": r_head,
	}
	# cibles en repère du squelette
	var ank := [_sk_inv * (FOOT_L + _dv("foot_l_p") + Vector3(0, 0.124, 0)), _sk_inv * (FOOT_R + _dv("foot_r_p") + Vector3(0, 0.124, 0))]
	var fdir := [Vector3(0.18, 0, 1).normalized(), Vector3(-0.22, 0, 1).normalized()]
	var kpole := [(Vector3(0.3, 0, 1) + _dv("knee_l")).normalized(), (Vector3(-0.35, 0, 1) + _dv("knee_r")).normalized()]
	# pied : tangage (x) et lacet (y) retouchés, en degrés
	var f_pitch := [deg_to_rad(_dv("foot_l_r").x), deg_to_rad(_dv("foot_r_r").x)]
	fdir[0] = Basis(Vector3.UP, deg_to_rad(_dv("foot_l_r").y)) * (fdir[0] as Vector3)
	fdir[1] = Basis(Vector3.UP, deg_to_rad(_dv("foot_r_r").y)) * (fdir[1] as Vector3)
	var lims := {}
	var hdir := {}
	var hpalm := {}
	var wrist := {}
	var curl := {}
	var n := _rest.size()
	for i in n:
		var bn := _names[i]
		var pi := _par[i]
		var xf: Transform3D
		if pi < 0:
			xf = Transform3D(r_hips * _rest[i].basis, _sk_inv * pelvis)
		else:
			xf = _g[pi] * _rest_local[i]
			if rot.has(bn):
				xf.basis = (rot[bn] as Basis) * _rest[i].basis
		var sd := "Left" if bn.begins_with("Left") else ("Right" if bn.begins_with("Right") else "")
		if sd != "":
			var k := 0 if sd == "Left" else 1
			var part := bn.substr(sd.length())
			match part:
				"UpLeg":
					var hip := xf.origin
					var knee := _ik(hip, ank[k], _m_thigh, _m_shin, kpole[k])
					lims[sd + "Leg"] = _pole_of(hip, knee, ank[k])
					xf.basis = _aim(i, _idx[sd + "Leg"], knee - hip, lims[sd + "Leg"], Vector3.BACK)
				"Leg":
					if lims.has(bn):
						xf.basis = _aim(i, _idx[sd + "Foot"], ank[k] - xf.origin, lims[bn], Vector3.BACK)
				"Foot":
					var r0 := _rp(sd + "ToeBase") - _rp(sd + "Foot")
					var hz := Vector2(r0.x, r0.z).length()
					xf.basis = _aim(i, _idx[sd + "ToeBase"], (fdir[k] as Vector3) * hz + Vector3.UP * (r0.y + hz * tan(f_pitch[k])), Vector3.UP, Vector3.UP)
				"ToeBase":
					var r0 := _rp(sd + "Toe_end") - _rp(sd + "ToeBase") if _idx.has(sd + "Toe_end") else Vector3(0, 0, 0.08)
					var hz := Vector2(r0.x, r0.z).length()
					if _idx.has(sd + "Toe_end"):
						xf.basis = _aim(i, _idx[sd + "Toe_end"], (fdir[k] as Vector3) * hz + Vector3.UP * minf(r0.y, -0.005), Vector3.UP, Vector3.UP)
				"Shoulder":
					# clavicules basses : épaules relâchées (sinon elles restent montées comme au repos en T)
					var sd_x := 1.0 if k == 0 else -1.0
					xf.basis = Basis((_sk_inv.basis * Vector3.BACK).normalized(), -sd_x * (SHOULDER_DROP + deg_to_rad(_dv("shoulder_l" if k == 0 else "shoulder_r").x))) * xf.basis
				"Arm":
					var sh := xf.origin
					var tgt: Vector3
					var palm: Vector3
					var ep: Vector3
					# bras pendants le long du corps, à peine pliés, mains relâchées contre les cuisses :
					# cible prise sous l'épaule (toujours à portée), coude vers l'arrière
					var side := 1.0 if k == 0 else -1.0
					var sh_l: Vector3 = _sk_inv.affine_inverse() * sh
					var arm_l := (_m_uarm + _m_farm) * 0.94
					tgt = sh_l + Vector3(side * (0.035 + 0.004 * breath), -arm_l, 0.045) + _dv("hand_l_p" if k == 0 else "hand_r_p")
					palm = Vector3(-side, 0.0, -0.35).normalized()
					ep = (Vector3(side * 0.25, 0.0, -1.0) + _dv("elbow_l" if k == 0 else "elbow_r")).normalized()
					var t_sk := _sk_inv * tgt
					var e_sk := (_sk_inv.basis * ep).normalized()
					var elbow := _ik(sh, t_sk, _m_uarm, _m_farm, e_sk)
					var reach := (t_sk - sh)
					var wt := t_sk if reach.length() < (_m_uarm + _m_farm) * 0.999 else sh + reach.normalized() * (_m_uarm + _m_farm) * 0.999
					wrist[k] = wt
					hdir[k] = (wt - elbow).normalized()
					hpalm[k] = (_sk_inv.basis * palm).normalized()
					lims[sd + "ForeArm"] = _pole_of(sh, elbow, wt)
					xf.basis = _aim(i, _idx[sd + "ForeArm"], elbow - sh, lims[sd + "ForeArm"], Vector3.FORWARD)
				"ForeArm":
					if lims.has(bn):
						xf.basis = _aim(i, _idx[sd + "Hand"], (wrist[k] as Vector3) - xf.origin, lims[bn], Vector3.FORWARD)
				"Hand":
					if hdir.has(k):
						var dh: Vector3 = hdir[k]
						var pn: Vector3 = hpalm[k] - dh * (hpalm[k] as Vector3).dot(dh)
						pn = pn.normalized() if pn.length_squared() > 1e-6 else Vector3.DOWN
						pn = Basis(dh, deg_to_rad(_dv("hand_l_r" if k == 0 else "hand_r_r").x)) * pn
						xf.basis = _aim_frame(_rp(sd + "HandMiddle1") - _rp(sd + "Hand"), _palm(sd), dh, pn) * _rest[i].basis
						curl[sd] = dh.cross(pn).normalized()
				_:
					if curl.has(sd) and part.begins_with("Hand") and (bn.ends_with("1") or bn.ends_with("2") or bn.ends_with("3")):
						# doigts détendus (légère courbure), pas une griffe
						var ang := 0.12 if bn.contains("Thumb") else (0.22 if bn.ends_with("1") else (0.3 if bn.ends_with("2") else 0.18))
						ang += deg_to_rad(_dv("hand_l_r" if sd == "Left" else "hand_r_r").y) * (0.4 if bn.contains("Thumb") else 1.0)
						xf.basis = Basis(curl[sd], ang) * xf.basis
		_g[i] = xf
	for i in n:
		var pi := _par[i]
		var loc := _g[i] if pi < 0 else _g[pi].affine_inverse() * _g[i]
		_sk.set_bone_pose_position(i, loc.origin)
		_sk.set_bone_pose_rotation(i, Quaternion(loc.basis.orthonormalized()))

## Normale de paume au repos (T-pose : la paume regarde le sol).
func _palm(sd: String) -> Vector3:
	var a := _rp(sd + "HandIndex1") - _rp(sd + "HandPinky1")
	var d := _rp(sd + "HandMiddle1") - _rp(sd + "Hand")
	var nrm := d.cross(a).normalized()
	if absf(nrm.y) > absf(nrm.x):
		return nrm if nrm.y < 0.0 else -nrm
	var inward := Vector3(-1.0 if sd == "Left" else 1.0, 0.0, 0.0)
	return nrm if nrm.dot(inward) > 0.0 else -nrm
