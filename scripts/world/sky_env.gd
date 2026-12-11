class_name SkyEnv
extends Node3D
## Soleil d'après-midi breton, ciel et brume, réglages d'environnement (tous désactivables).

var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial

const SH_SKY := preload("res://shaders/sky.gdshader")
const SH_SKY_HQ := preload("res://shaders/sky_hq.gdshader")
var _hq := false

## Bruit 3D périodique pour les nuages (forme ou érosion). Généré une fois au chargement.
static func _noise3d(size: int, kind: int, seed_: int, freq: float, octaves: int) -> NoiseTexture3D:
	var n := FastNoiseLite.new()
	n.noise_type = kind
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	if kind == FastNoiseLite.TYPE_CELLULAR:
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
	var t := NoiseTexture3D.new()
	t.width = size
	t.height = size
	t.depth = size
	t.seamless = true
	t.normalize = true
	if kind == FastNoiseLite.TYPE_CELLULAR:
		t.invert = true   # boules (1 au centre des cellules) plutôt que creux
	t.noise = n
	return t

func build() -> void:
	sun = DirectionalLight3D.new()
	# soleil au sud-ouest, 36° au-dessus de l'horizon : contre-jour quand on regarde la plage
	sun.rotation_degrees = Vector3(-27.0, 215.0, 0.0)
	# ciel de traîne breton : soleil voilé, lumière froide
	sun.light_color = Color(0.94, 0.95, 0.96)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	# 2 cascades : la 1re (12 m autour de la caméra, atlas 4096) donne une ombre nette au
	# planchiste et à son matériel ; la 2e couvre le décor proche. Le terrain ne projette
	# plus d'ombre (perf), donc un grand atlas coûte peu.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_split_1 = 0.2
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	sun.light_angular_distance = 0.6
	add_child(sun)

	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SH_SKY
	_hq = false
	sky_mat.set_shader_parameter("cloud_shape", _noise3d(64, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 7, 1.0 / 18.0, 4))
	sky_mat.set_shader_parameter("cloud_detail", _noise3d(32, FastNoiseLite.TYPE_CELLULAR, 11, 1.0 / 7.0, 2))
	var n := FastNoiseLite.new()
	n.seed = 3
	n.frequency = 0.008
	n.fractal_octaves = 5
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = n
	sky_mat.set_shader_parameter("cloud_noise", nt)
	sky_mat.set_shader_parameter("zenith", Color(0.33, 0.42, 0.52))
	sky_mat.set_shader_parameter("horizon", Color(0.64, 0.68, 0.71))
	sky_mat.set_shader_parameter("below", Color(0.3, 0.35, 0.38))
	sky_mat.set_shader_parameter("cloud_lit", Color(0.84, 0.86, 0.88))
	sky_mat.set_shader_parameter("cloud_shade", Color(0.36, 0.4, 0.45))
	sky_mat.set_shader_parameter("cover", 0.74)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	# halo doux : seulement les niveaux larges (pas de petit halo dur autour des hautes
	# lumières), seuil haut et montée progressive -> la lumière bave, elle ne « crame » pas
	env.glow_intensity = 0.35
	env.glow_strength = 0.9
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.35
	env.glow_hdr_scale = 1.4
	env.glow_hdr_luminance_cap = 4.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	for i in 7:
		env.set_glow_level(i, [0.0, 0.0, 0.5, 0.8, 1.0, 0.7, 0.0][i])
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.6, 0.65, 0.68)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.15
	env.fog_density = 1.0
	env.fog_depth_begin = 220.0
	env.fog_depth_end = 2400.0
	env.fog_depth_curve = 1.6
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.2
	env.volumetric_fog_density = 0.0025
	env.volumetric_fog_albedo = Color(0.85, 0.9, 0.95)
	env.volumetric_fog_length = 220.0
	env.volumetric_fog_anisotropy = 0.6
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.4
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	apply_settings()

## Lumière et ciel selon la météo : cover 0..1 (nuages), dark 0..1 (ciel bas et sombre), rain 0..1.
## Beau temps : soleil franc et chaud, ombres nettes, ciel bleu pâle et cumulus blancs.
## Gros temps : soleil caché, lumière plate et froide, ciel ardoise, horizon bouché par la pluie.
var dark := 0.3
var mist := 0.0   # brume en plus (STORM CHALLENGE) : 0..1, rapproche fortement le brouillard
var _last_w := Vector3(0.5, 0.3, 0.0)
func set_mist(m: float) -> void:
	mist = m
	apply_weather(_last_w.x, _last_w.y, _last_w.z)

func apply_weather(cover: float, p_dark: float, rain: float) -> void:
	_last_w = Vector3(cover, p_dark, rain)
	dark = p_dark
	# même par tempête le ciel reste lisible : on n'assombrit qu'aux trois quarts
	var d := p_dark * 0.72
	sky_mat.set_shader_parameter("cover", cover)
	sky_mat.set_shader_parameter("zenith", Color(0.3, 0.47, 0.68).lerp(Color(0.19, 0.21, 0.24), d))
	var hz := Color(0.72, 0.78, 0.82).lerp(Color(0.36, 0.38, 0.4), d)
	sky_mat.set_shader_parameter("horizon", hz)
	sky_mat.set_shader_parameter("below", Color(0.34, 0.42, 0.47).lerp(Color(0.18, 0.2, 0.22), d))
	sky_mat.set_shader_parameter("cloud_lit", Color(1.0, 0.98, 0.95).lerp(Color(0.4, 0.42, 0.45), d))
	sky_mat.set_shader_parameter("cloud_shade", Color(0.52, 0.57, 0.65).lerp(Color(0.15, 0.16, 0.18), d))
	sky_mat.set_shader_parameter("sun_vis", clampf(1.0 - d * 1.25, 0.0, 1.0))
	sky_mat.set_shader_parameter("rain", rain)
	var clear := clampf(1.0 - d * 1.25, 0.0, 1.0)
	_clear = clear
	_apply_light()
	env.fog_light_color = hz
	env.fog_depth_begin = lerpf(lerpf(240.0, 25.0, rain), 8.0, mist)
	env.fog_depth_end = lerpf(lerpf(lerpf(3200.0, 1500.0, d), 420.0, rain), 230.0, mist)
	env.fog_depth_curve = lerpf(1.6, 0.9, mist)
	env.fog_sun_scatter = lerpf(0.0, 0.25, clear)
	env.glow_intensity = lerpf(0.25, 0.38, clear)

var _clear := 1.0
var _light_t := 0.0

func _process(delta: float) -> void:
	# lumière seulement (pas de recalcul du ciel) : percées lentes par temps couvert
	if _clear < 0.98:
		_light_t += delta
		_apply_light()

func _apply_light() -> void:
	if sun == null or env == null:
		return
	var clear := _clear
	var tt := _light_t
	# percées : par temps couvert, le soleil perce de temps en temps (lumière plus franche,
	# reflets sur l'eau, ombres) ; jamais une lumière totalement plate
	var brk := smoothstep(0.35, 0.85, 0.5 + 0.5 * sin(tt * 0.045) * sin(tt * 0.029 + 1.3)) * (1.0 - clear)
	var lit := clampf(clear + brk * 0.55, 0.0, 1.0)
	sun.light_energy = lerpf(0.95, 1.55, pow(lit, 0.8))
	sun.light_color = Color(0.82, 0.86, 0.92).lerp(Color(1.0, 0.92, 0.8), lit)
	sun.shadow_opacity = lerpf(0.65, 1.0, lit)
	# moins de lumière d'ambiance : c'est le contraste soleil / ombre qui donne du relief
	env.ambient_light_energy = lerpf(0.72, 0.92, lit)
	env.tonemap_exposure = lerpf(1.22, 1.0, lit)
	env.adjustment_enabled = true
	env.adjustment_contrast = lerpf(1.14, 1.06, clear)
	env.adjustment_saturation = lerpf(1.08, 1.02, clear)

func sun_dir() -> Vector3:
	return -sun.global_transform.basis.z

func apply_settings() -> void:
	sun.shadow_enabled = Settings.get_q("shadows")
	env.fog_enabled = Settings.get_q("fog")
	env.volumetric_fog_enabled = Settings.get_q("volumetric_fog")
	env.ssao_enabled = Settings.get_q("ssao")
	env.glow_enabled = Settings.get_q("glow")
	sky_mat.set_shader_parameter("clouds_on", 1.0 if Settings.get_q("clouds") else 0.0)
	# nuages haute qualité : passe à mi-résolution et plus de pas (sinon quart de résolution)
	var hq: bool = Settings.q.get("clouds_hq", false)
	if hq != _hq:
		_hq = hq
		var keep := {}
		for u in sky_mat.shader.get_shader_uniform_list():
			keep[u.name] = sky_mat.get_shader_parameter(u.name)
		sky_mat.shader = SH_SKY_HQ if hq else SH_SKY
		for k in keep:
			sky_mat.set_shader_parameter(k, keep[k])
	sky_mat.set_shader_parameter("cloud_steps", 28 if hq else 18)
	sky_mat.set_shader_parameter("wind_dir", Settings.wind_to_dir())
	sky_mat.set_shader_parameter("cloud_speed", 0.0004 * Settings.wind_ms())
