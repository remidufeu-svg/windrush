extends Node
## Ombres portées des nuages sur la mer et la terre.
## Rend chaque image une petite carte (SubViewport 256 x 256, shaders/cloud_shadow_map.gdshader)
## de l'occultation du soleil par la couche de nuages, sur un carré de 3 km autour de la caméra,
## avec le même champ de nuages que le ciel (cloud_field.gdshaderinc). La carte et son
## rectangle sont publiés en uniforms globaux (project.godot [shader_globals]) et lus par
## cloud_shadow.gdshaderinc dans ocean.gdshader et les terrain*.gdshader.
## Règle aussi la hauteur de la couche (cloud_base / cloud_top / cloud_dark) sur le ciel selon
## la météo (SkyEnv._last_w) : ciel bas et plat par gros temps, cumulus plus hauts par beau temps.
## Gère aussi la variation du ciel : graine et taille des cumulus tirées au lancement
## (cloud_seed / cloud_scale), et les couches hautes en nappes 2D du ciel (cirrus, altocumulus,
## voile d'altostratus : uniforms high_k / high_par, textures assets/textures/sky), dont les
## opacités dérivent lentement et dépendent de la météo.
## Créé par SkyEnv.build() ; ne touche à rien d'autre de SkyEnv.

const SIZE := 256
const SPAN := 3000.0          # côté du carré couvert (m)
const SH_MAP := preload("res://shaders/cloud_shadow_map.gdshader")
const MapLook := preload("res://scripts/world/map_look.gd")

var sky: Node          # SkyEnv
var _vp: SubViewport
var _mat: ShaderMaterial
var _last := Vector3(-1, -1, -1)
var _last_h := -1.0            # hauteur choisie par le joueur déjà appliquée (m, -1 = auto)
var _published := false
var _shown := false             # ombres visibles à l'image précédente
var _frame := 0
const MAP_EVERY := 3            # carte des ombres redessinée une image sur 3
var _rng := RandomNumberGenerator.new()
var _base_jit := 0.0            # décalage de la base des cumulus (km) propre à la session
var _high := Vector3.ZERO       # opacités courantes (cirrus, altocumulus, voile)
var _high_t := Vector3.ZERO     # cibles tirées au sort
var _wisp := 0.6                # filaments très hauts (10 km) : toujours un peu, par beau temps
var _wisp_t := 0.6
var _high_next := 0.0
const HIGH_TEX := {"high_cirrus": "res://assets/textures/sky/cirrus_a.png",
	"high_alto": "res://assets/textures/sky/altocumulus_a.png",
	"high_veil": "res://assets/textures/sky/altostratus_a.png"}

## Nuages renforcés au-dessus de la côte (demande de remi) : bande le long du rivage du continent,
## de COTE_LARGE m au large jusque dans les terres. COTE_K = force (0 = répartition égale partout).
const COTE_K := 0.24
const COTE_LARGE := 700.0
const COTE_RECT := Rect2(-6000.0, -6000.0, 12000.0, 12000.0)   # zone couverte (m)
const COTE_N := 64
var _cote_ok := false
var _cote_on := -1               # renfort posé : -1 pas encore, 0 coupé, 1 actif

func _init(p_sky: Node) -> void:
	sky = p_sky
	name = "CloudShadow"

func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	_vp.msaa_2d = Viewport.MSAA_DISABLED
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp.use_hdr_2d = false
	add_child(_vp)
	var rect := ColorRect.new()
	rect.size = Vector2(SIZE, SIZE)
	_mat = ShaderMaterial.new()
	_mat.shader = SH_MAP
	rect.material = _mat
	_vp.add_child(rect)
	# mêmes bruits que le ciel (générés une fois par SkyEnv)
	var sm: ShaderMaterial = sky.sky_mat
	for k in ["cloud_noise", "cloud_shape", "cloud_detail"]:
		_mat.set_shader_parameter(k, sm.get_shader_parameter(k))
	# ciel différent à chaque partie : graine, taille des amas, hauteur de base, nappes hautes
	_rng.randomize()
	var seed_v := Vector2(_rng.randf_range(-40.0, 40.0), _rng.randf_range(-40.0, 40.0))
	var scale_v := _rng.randf_range(0.8, 1.3)
	_base_jit = _rng.randf_range(-0.05, 0.07)
	for m in [sm, _mat]:
		m.set_shader_parameter("cloud_seed", seed_v)
		m.set_shader_parameter("cloud_scale", scale_v)
	for k in HIGH_TEX:
		var t: Texture2D = load(HIGH_TEX[k])
		if t != null:
			sm.set_shader_parameter(k, t)
	sm.set_shader_parameter("high_par", Vector4(_rng.randf_range(-30.0, 30.0), _rng.randf_range(-30.0, 30.0),
		_rng.randf_range(0.85, 1.2), _rng.randf_range(0.0, TAU)))
	_roll_high()
	_high = _high_t
	_wisp = _wisp_t
	_apply_layer(true)

## Tire les opacités des nappes hautes : certains ciels n'en ont aucune, d'autres des cirrus,
## un plafond d'altocumulus ou un voile. Elles évoluent ensuite lentement.
func _roll_high() -> void:
	var r := _rng.randf()
	_high_t = Vector3.ZERO
	_wisp_t = _rng.randf_range(0.55, 1.0)
	if r < 0.3:
		pass                                   # ciel haut dégagé
	elif r < 0.6:
		_high_t.x = _rng.randf_range(0.4, 1.0)   # cirrus
	elif r < 0.8:
		_high_t.y = _rng.randf_range(0.35, 0.9)  # altocumulus (ciel pommelé)
		_high_t.x = _rng.randf_range(0.0, 0.5)
	else:
		_high_t.z = _rng.randf_range(0.4, 0.8)   # voile
		_high_t.x = _rng.randf_range(0.0, 0.4)
	_high_next = _rng.randf_range(360.0, 720.0)

## Carte de la côte (1 au-dessus du rivage et des terres proches, 0 au large), faite une fois, en jeu
## seulement : elle lit le rivage dans les données de la map.
func _apply_cote() -> void:
	var on: bool = not sky.menu_mood and Terrain.is_bretagne()
	if int(on) == _cote_on:
		return
	_cote_on = int(on)
	if on and not _cote_ok:
		_cote_ok = true
		var im := Image.create_empty(COTE_N, COTE_N, false, Image.FORMAT_L8)
		var pas := COTE_RECT.size / float(COTE_N)
		for i in COTE_N:
			var x := COTE_RECT.position.x + (i + 0.5) * pas.x
			# rivage lissé sur 800 m : la bande ne suit pas chaque crique
			var zr := 0.0
			for k in range(-4, 5):
				zr += Terrain.PG.shore_z(x + k * 100.0) / 9.0
			var bord := 1.0 - smoothstep(3500.0, 6000.0, absf(x))
			for j in COTE_N:
				var d := COTE_RECT.position.y + (j + 0.5) * pas.y - zr   # > 0 : dans les terres
				var v := smoothstep(-COTE_LARGE, 100.0, d) * (1.0 - smoothstep(1500.0, 3500.0, d)) * bord
				im.set_pixel(i, j, Color(v, v, v))
		var t := ImageTexture.create_from_image(im)
		for m in [sky.sky_mat, _mat]:
			m.set_shader_parameter("coast_map", t)
			m.set_shader_parameter("coast_rect", Vector4(COTE_RECT.position.x, COTE_RECT.position.y,
				COTE_RECT.size.x, COTE_RECT.size.y) * 0.001)
	for m in [sky.sky_mat, _mat]:
		m.set_shader_parameter("coast_k", COTE_K if on else 0.0)

## Hauteur de la couche selon la météo : cover (nuages), dark (ciel bas), rain.
func _apply_layer(force: bool) -> void:
	var w: Vector3 = sky._last_w
	var choix := -1.0 if sky.menu_mood else float(Settings.nuages_h)
	if not force and w.is_equal_approx(_last) and is_equal_approx(choix, _last_h):
		return
	_last = w
	_last_h = choix
	var d := clampf(w.y, 0.0, 1.0)
	var c := clampf(w.x, 0.0, 1.0)
	# beau temps : cumulus, base 380 m, sommets 1,6 km ; couvert : stratocumulus plus bas ;
	# tempête (dark 0,7 et plus) : plafond à 150 m, couche mince et déchirée
	# 23 dec. (remi : "augmente un peu la hauteur des nuages") : +~25 % (avant 380/300/150 m et 1,6/1,35/0,85 km)
	var base := lerpf(lerpf(0.48, 0.38, c) + _base_jit, 0.2, smoothstep(0.3, 0.85, d))
	var top := lerpf(lerpf(1.95, 1.65, c), 1.05, smoothstep(0.3, 0.85, d))
	var dark := smoothstep(0.25, 0.8, d)
	# hauteur propre à la map (MapLook : multiplicateurs, neutres par défaut)
	var lk: Dictionary = MapLook.of(Terrain.map_id)
	base *= float(lk.cloud_base_k)
	top *= float(lk.cloud_top_k)
	sky.base_auto = base * 1000.0
	# hauteur choisie par le joueur : toute la couche monte ou descend, son épaisseur ne change pas
	if choix >= 0.0:
		top += choix * 0.001 - base
		base = choix * 0.001
	var sm: ShaderMaterial = sky.sky_mat
	for m in [sm, _mat]:
		m.set_shader_parameter("cloud_base", base)
		m.set_shader_parameter("cloud_top", top)
		m.set_shader_parameter("cloud_dark", dark)

func _process(dt: float) -> void:
	if sky == null or sky.sky_mat == null:
		return
	_apply_layer(false)
	_apply_cote()
	var sm: ShaderMaterial = sky.sky_mat
	# nappes hautes : nouvelle cible toutes les 6 à 12 min, fondu sur ~1 min ; la météo module :
	# le voile monte avec la couverture, les cirrus disparaissent par gros temps
	_high_next -= dt
	if _high_next <= 0.0:
		_roll_high()
	_high = _high.lerp(_high_t, 1.0 - exp(-dt / 60.0))
	_wisp = lerpf(_wisp, _wisp_t, 1.0 - exp(-dt / 60.0))
	var w: Vector3 = sky._last_w
	var dk := clampf(w.y, 0.0, 1.0)
	var cv := clampf(w.x, 0.0, 1.0)
	# peu de nuages demandés : ni voile ni ciel pommelé, juste des cirrus ; à zéro, ciel vide
	var few := smoothstep(0.25, 0.6, cv)
	var hk := Vector3(_high.x * (1.0 - smoothstep(0.2, 0.7, dk)) * smoothstep(0.0, 0.4, cv),
		_high.y * (1.0 - smoothstep(0.4, 0.8, dk)) * few,
		clampf(_high.z * few + smoothstep(0.55, 0.95, cv) * 0.6, 0.0, 0.9) * (1.0 - 0.4 * smoothstep(0.5, 0.9, dk)))
	if sky.couche_on and not sky.menu_mood:
		hk = sky.couche_haut
	# filaments très hauts : même avec peu de cumulus le haut du ciel n'est pas vide ; rien par
	# ciel couvert ou bas, ni à 0 % de nuages. Couche choisie : seulement avec les cirrus
	var wisp := _wisp * (1.0 - smoothstep(0.12, 0.4, dk)) * (1.0 - smoothstep(0.55, 0.85, cv)) * smoothstep(-0.5, 0.0, w.x)
	if sky.couche_on and not sky.menu_mood:
		wisp = _wisp * sky.couche_haut.x
	sm.set_shader_parameter("high_k", Vector4(hk.x, hk.y, hk.z, wisp))
	# couverture, vent, dérive : recopiés du ciel (posés par SkyEnv.apply_weather / apply_settings)
	for k in ["cover", "cloud_type", "wind_dir", "cloud_speed"]:
		_mat.set_shader_parameter(k, sm.get_shader_parameter(k))
	var cam := get_viewport().get_camera_3d()
	var cp := Vector3.ZERO
	if cam != null:
		cp = cam.global_position
	# rectangle calé sur la grille des texels : la carte ne « nage » pas quand la caméra avance
	# perfs : les nuages dérivent de bien moins d'un texel par image, la carte n'est redessinée
	# qu'une image sur MAP_EVERY ; son rectangle est publié avec elle, donc rien ne se décale
	_frame += 1
	var draw := _frame % MAP_EVERY == 0 or not _published
	var texel := SPAN / float(SIZE)
	var x0 := floorf((cp.x - SPAN * 0.5) / texel) * texel
	var z0 := floorf((cp.z - SPAN * 0.5) / texel) * texel
	var rect := Vector4(x0, z0, SPAN, SPAN)
	var sun: DirectionalLight3D = sky.sun
	var sdir := Vector3(0.4, 0.6, 0.5)
	if sun != null:
		sdir = sun.global_transform.basis.z   # vers le soleil
	_mat.set_shader_parameter("sun_dir", sdir)
	# part de la lumière directe dans l'éclairage : nulle si nuages coupés, ombres coupées,
	# soleil sous l'horizon ou caché (gros temps) ; suit les percées de soleil (light_energy)
	var k := 0.0
	var on: bool = Settings.qv("cloud_shadows", true) and Settings.get_q("clouds") \
		and float(sm.get_shader_parameter("clouds_on")) > 0.5
	if on and sun != null and sun.visible and sdir.y > 0.05:
		var e: float = clampf((sun.light_energy / maxf(float(sky.mo.e), 0.05) - 0.25) / 1.0, 0.0, 1.0)
		var clear: float = clampf(1.0 - float(sky.dark) * 1.3, 0.0, 1.0)
		k = 0.62 * (0.4 + 0.6 * e) * (0.35 + 0.65 * clear) * smoothstep(0.05, 0.2, sdir.y)
	if not _published:
		_published = true
		RenderingServer.global_shader_parameter_set("cloud_shadow_map", _vp.get_texture())
	RenderingServer.global_shader_parameter_set("cloud_shadow_k", k)
	# au réveil (ombres rallumées) la carte est refaite tout de suite, jamais d'ancienne carte visible
	if k > 0.001 and (draw or not _shown):
		_mat.set_shader_parameter("map_rect", rect)
		RenderingServer.global_shader_parameter_set("cloud_shadow_rect", rect)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_shown = k > 0.001
