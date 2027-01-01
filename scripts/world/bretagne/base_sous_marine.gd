extends RefCounted
## Base sous-marine abandonnée (remi, 25 déc.) : grand bloc de béton pris dans une falaise à peine plus basse que lui, quatre alvéoles
## ouvertes aux deux bouts. On entre à fond dans le noir et on ressort de l'autre côté. Aucun insigne.
## Maillage : assets/bretagne/base_sous_marine/base.glb (tools/base_sous_marine/bake_base.py), alvéoles selon Z.
## Encastrée dans la bande de terre entre la mer intérieure et la mer extérieure (remi, 26 déc.) : la brèche, les
## falaises autour sont dans la carte, faits par tools/falaises_volume. Changer POS ou CAP oblige à
## relancer cet outil depuis la carte d'avant.

const POS := Vector2(-1122.0, 512.0)  # x, z monde
const CAP := 0.0                    # deg, 0 = alvéoles nord-sud
const NOM := "la base sous-marine"
const MSG := "Dans la base sous-marine !"
const GLB := "res://assets/bretagne/base_sous_marine/base.glb"
# cotes de bake_base.py
const ALVEOLES := 4
const TRAVEE := 20.0
const MUR := 1.5
const QUAI := 1.4
const DEMI_L := 52.0
const PLAFOND := 11.4                   # dessous des poutres
const TOIT := 17.2
const PUITS := Vector3(10.0, 6.0, 4.2)  # trou de bombe dans le toit : x, z, rayon
const MAT := 4.9                        # tête de mât au-dessus de la planche

static func demi_large() -> float:
	return TRAVEE * ALVEOLES * 0.5 + MUR

static func vers_monde(p: Vector2) -> Vector2:
	return POS + p.rotated(deg_to_rad(CAP))

static func vers_local(p: Vector2) -> Vector2:
	return (p - POS).rotated(-deg_to_rad(CAP))

static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "BaseSousMarine"
	root.position = Vector3(POS.x, 0.0, POS.y)
	root.rotation.y = -deg_to_rad(CAP)
	var s: Node = (load(GLB) as PackedScene).instantiate()
	var mi := MeshInstance3D.new()
	mi.name = "Bloc"
	mi.mesh = (s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	s.free()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/bunker.gdshader")
	mat.set_shader_parameter("tex_beton", load("res://assets/bretagne/phare_p1/beton_nl.jpg"))
	mat.set_shader_parameter("tex_roche", load("res://assets/textures/bretagne/granit_pack.png"))
	mi.material_override = mat
	mi.set_instance_shader_parameter("marin", 1.0)
	mi.visibility_range_end = 3500.0
	root.add_child(mi)
	# pénombre sur la planche, la voile et le rider : le ciel n'éclaire plus au fond des alvéoles
	var o := ReflectionProbe.new()
	o.name = "Penombre"
	o.interior = true
	# La première sonde affichée réserve la place de toutes : 64 reflets de 256 pixels, 490 Mo d'un coup en pleine
	# partie. Celle-ci ne filme rien : réglé à 2 reflets de 64 pixels dans project.godot (reflection_atlas).
	o.update_mode = ReflectionProbe.UPDATE_ONCE
	o.cull_mask = 0                       # rien à filmer : reflet noir
	o.reflection_mask = 0xFFFFF
	o.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	o.ambient_color = Color(0.36, 0.42, 0.46)
	o.ambient_color_energy = 0.16
	o.size = Vector3(TRAVEE * ALVEOLES, 20.0, DEMI_L * 2.0 - 4.0)
	o.blend_distance = 9.0
	o.position = Vector3(0.0, 5.0, 0.0)
	root.add_child(o)
	return root

## Obstacles de la planche (format Props.obstacles) : les cinq murs avec leurs quais.
static func obstacles() -> Array:
	var out: Array = []
	for i in ALVEOLES + 1:
		var x := TRAVEE * (i - ALVEOLES * 0.5)
		var r := MUR + QUAI
		if i == 0:
			x += QUAI * 0.5
			r -= QUAI * 0.5
		elif i == ALVEOLES:
			x -= QUAI * 0.5
			r -= QUAI * 0.5
		var e := DEMI_L + 2.4 - r * 0.6
		out.append([vers_monde(Vector2(x, -e)), vers_monde(Vector2(x, e)), r, TOIT, MSG])
	return out

## Bouées de danger devant les deux façades (remi, 26 déc.) : dans l'axe des murs, les couloirs restent libres.
static func bouees_danger() -> Array:
	var out: Array = []
	for z: float in [-DEMI_L - 45.0, DEMI_L + 45.0]:
		for x: float in [-TRAVEE, TRAVEE]:
			out.append(vers_monde(Vector2(x, z)))
	return out

## Écume au pied des murs, côté large et côté plage : Vector4(x, z, rayon, sommet), voir rock_surf.gd.
static func foam_rocks() -> Array:
	var out: Array = []
	for i in ALVEOLES + 1:
		for s: float in [-1.0, 1.0]:
			var p := vers_monde(Vector2(TRAVEE * (i - ALVEOLES * 0.5), s * (DEMI_L + 0.6)))
			out.append(Vector4(p.x, p.y, 2.6, TOIT))
	return out

## Saut sous le toit. 0 : rien ; 1 : la tête de mât touche le plafond ; 2 : arrivée en l'air dans la façade.
static func choc_toit(pos: Vector3) -> int:
	if pos.y + MAT <= PLAFOND or pos.y >= TOIT:
		return 0
	var l := vers_local(Vector2(pos.x, pos.z))
	if absf(l.x) > demi_large() or absf(l.y) > DEMI_L:
		return 0
	return 1 if pos.y + MAT < PLAFOND + 1.2 else 2

## Point de la façade la plus proche, juste dehors.
static func devant(pos: Vector3) -> Vector3:
	var l := vers_local(Vector2(pos.x, pos.z))
	var w := vers_monde(Vector2(l.x, (DEMI_L + 1.5) * (1.0 if l.y >= 0.0 else -1.0)))
	return Vector3(w.x, pos.y, w.y)

## Mer dans l'ombre des alvéoles (ocean.gdshader, abri_*).
static func ombre_mer(mat: ShaderMaterial) -> void:
	var a := deg_to_rad(CAP)
	mat.set_shader_parameter("abri_a", Vector4(POS.x, POS.y, cos(a), sin(a)))
	mat.set_shader_parameter("abri_b", Vector2(demi_large() - MUR, DEMI_L))
	mat.set_shader_parameter("abri_c", PUITS)
