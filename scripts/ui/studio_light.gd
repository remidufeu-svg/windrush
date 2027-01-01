extends RefCounted
## Lumière neutre de toutes les vues 3D des menus (TON MATÉRIEL, SURF SHOP, CUSTOM, atelier, rider, salle
## d'attente ; remi 26 déc. : TON MATÉRIEL fait référence) : les couleurs affichées sont celles du matériel.
## - rendu linéaire : la courbe « filmic » délavait les couleurs et relevait les noirs
## - ambiance blanche et égale : l'ancien ciel bleu clair teintait tout, surtout les parties sombres
## - reflets d'un ciel gris foncé : les noirs brillants restent noirs
## Peu de sources : la toile (sail.gdshader) laisse passer chaque lumière, en ajouter la voile.
## Pas de class_name : const StudioLight := preload("res://scripts/ui/studio_light.gd").

const AMBIENT := 0.4
const KEY := 0.9


static func environment() -> Environment:
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.52, 0.52, 0.52)
	ps.sky_horizon_color = Color(0.2, 0.2, 0.2)
	ps.ground_horizon_color = Color(0.16, 0.16, 0.16)
	ps.ground_bottom_color = Color(0.04, 0.04, 0.04)
	var sky := Sky.new()
	sky.sky_material = ps
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = AMBIENT
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	return e


## Ambiance et lumière principale (angle en degrés, du côté de la caméra).
static func add(vp: Node, angle: Vector3, energy: float = KEY) -> DirectionalLight3D:
	var we := WorldEnvironment.new()
	we.environment = environment()
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = angle
	key.light_energy = energy
	vp.add_child(key)
	return key


## Toile vue de près en studio : teintes pleines (en mer elles sont adoucies par le soleil), moins de lumière à travers
## le tissu, film laiteux neutre et assez dense pour ne pas prendre le bleu de la page.
static func sail(rig: SailRig) -> void:
	var m := rig._mat_sail
	m.set_shader_parameter("sail_sat", 1.0)
	m.set_shader_parameter("trans_k", 0.5)
	m.set_shader_parameter("win_tint", Color(0.92, 0.92, 0.91))
	m.set_shader_parameter("win_alpha", 0.66)


## Finesse d'un aperçu 3D selon sa taille réelle. Jusqu'à 2560x1600 : 4 points par pixel, rien ne change.
## Au-dessus (télé 4K), 4 points par pixel prennent 1 Go de mémoire vidéo pour une seule page : la carte
## déborde et le jeu tombe à 10 images/s. Les pixels y sont déjà fins : 2 points, rendu un peu réduit.
const VIEW_PX := 4.2e6         # pixels au-delà desquels on allège
const VIEW_SCALE_PX := 5.4e6   # pixels calculés au plus (environ 3090x1740)

static func quality(vp: SubViewport) -> void:
	_fit(vp)
	vp.size_changed.connect(_fit.bind(vp))


static func _fit(vp: SubViewport) -> void:
	var px := float(vp.size.x) * float(vp.size.y)
	# l'écran compte aussi : deux vues moyennes (atelier et fiche) remplissent la carte autant qu'une grande
	var win := DisplayServer.window_get_size()
	vp.msaa_3d = Viewport.MSAA_4X if maxf(px, float(win.x) * float(win.y)) <= VIEW_PX else Viewport.MSAA_2X
	vp.scaling_3d_scale = minf(1.0, sqrt(VIEW_SCALE_PX / maxf(px, 1.0)))
