extends Node
## Recopie le ciel sur le matériau de la montagne lointaine de Hookoka (shaders/far_mountain.gdshader) :
## couleurs et forme des nuages, couverture, vent, hauteur de la couche (nuages DEVANT la montagne),
## couleur d'horizon (brume), direction et couleur du soleil (ombres des crêtes). Sans cette
## recopie la montagne gardait des couleurs de plein jour quelle que soit l'heure ou la météo.
## Réglages propres à la map : MapLook (clé "mount").

const MapLook := preload("res://scripts/world/map_look.gd")

var _mat: ShaderMaterial
var _sky_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _t := 0.0
var _tex_done := false
var _find_wait := 0.0

func setup(far_mat: ShaderMaterial) -> void:
	_mat = far_mat
	name = "FarSync"
	_sync()

func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = 0.25
		_sync()

func _find() -> void:
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (we as WorldEnvironment).environment
		if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
			_sky_mat = env.sky.sky_material
			break
	for n in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		var l := n as DirectionalLight3D
		if l.visible and l.sky_mode != DirectionalLight3D.SKY_MODE_SKY_ONLY:
			_sun = l
			break

func _sync() -> void:
	if _mat == null or not is_inside_tree():
		return
	if _sky_mat == null or _sun == null or not is_instance_valid(_sun):
		_find_wait -= 1.0
		if _find_wait > 0.0:
			return
		_find_wait = 8.0
		_find()
	var mt: Dictionary = MapLook.of(Terrain.map_id).get("mount", {})
	if _sky_mat != null:
		var keys := ["cloud_lit", "cloud_shade", "cover", "clouds_on", "wind_dir", "cloud_speed", "cloud_base", "cloud_top",
			"cloud_dark", "cloud_seed", "cloud_scale", "cloud_type", "zenith", "sun_vis"]
		for k in keys:
			var v: Variant = _sky_mat.get_shader_parameter(k)
			if v != null:
				_mat.set_shader_parameter(k, v)
		if not _tex_done:
			for k in ["cloud_noise", "cloud_shape", "cloud_detail"]:
				var tx: Variant = _sky_mat.get_shader_parameter(k)
				if tx != null:
					_mat.set_shader_parameter(k, tx)
					_tex_done = true
		# brume des lointains : couleur de l'horizon du ciel, tirée vers la teinte de la map
		var hz: Variant = _sky_mat.get_shader_parameter("horizon")
		if hz != null:
			_mat.set_shader_parameter("horizon", hz)
			var hc: Color = hz
			hc = hc.lerp(mt.get("haze_tint", hc), float(mt.get("haze_tint_k", 0.0)))
			_mat.set_shader_parameter("haze_col", hc)
	if _sun != null:
		_mat.set_shader_parameter("sun_dir", _sun.global_transform.basis.z)
		_mat.set_shader_parameter("sun_col", _sun.light_color * _sun.light_energy)
