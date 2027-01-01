extends RefCounted
## Lissage d'une prise hors temps réel (mode trailer) : la même image du jeu est dessinée plusieurs fois,
## la caméra décalée à chaque fois d'une fraction de pixel, puis la carte graphique en fait la moyenne.
## Les bords et le lointain ne scintillent plus. Rien ne bouge entre deux passes : ni flou, ni traînée.
## Coût : n fois le temps de dessin, et 100 Mo de mémoire vidéo en 4K (pas une image plus grande).

const SRC := "#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D img;
layout(rgba16f, set = 0, binding = 1) uniform image2D som;
layout(rgba8, set = 0, binding = 2) uniform writeonly image2D res;
layout(push_constant, std430) uniform P { int k; int n; int a; int b; } p;
vec3 lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 enc(vec3 c) { return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }
void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(q, imageSize(som)))) return;
	vec3 c = lin(texelFetch(img, q, 0).rgb);
	if (p.k > 0) c += imageLoad(som, q).rgb;
	imageStore(som, q, vec4(c, 1.0));
	if (p.k == p.n - 1) imageStore(res, q, vec4(enc(c / float(p.n)), 1.0));
}"

var n := 1                 # passes par image
var k := 0                 # passe en cours
var rd: RenderingDevice
var _sh := RID()
var _pipe := RID()
var _samp := RID()
var _som := RID()
var _res := RID()
var _size := Vector2i.ZERO

static func halton(i: int, b: int) -> float:
	var f := 1.0
	var r := 0.0
	while i > 0:
		f /= b
		r += f * (i % b)
		@warning_ignore("integer_division")
		i /= b
	return r

## Faux si la carte ne sait pas le faire : la prise se fait alors sans lissage.
func begin(passes: int, size: Vector2i) -> bool:
	end()
	rd = RenderingServer.get_rendering_device()
	if rd == null or passes < 2:
		return false
	var src := RDShaderSource.new()
	src.source_compute = SRC
	var sp := rd.shader_compile_spirv_from_source(src)
	if sp.compile_error_compute != "":
		push_warning("lissage : " + sp.compile_error_compute)
		return false
	_sh = rd.shader_create_from_spirv(sp)
	_pipe = rd.compute_pipeline_create(_sh)
	_samp = rd.sampler_create(RDSamplerState.new())
	_som = _tex(size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_res = _tex(size, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM)
	if not (_som.is_valid() and _res.is_valid() and _pipe.is_valid()):
		end()
		return false
	_size = size
	n = passes
	k = 0
	return true

func _tex(size: Vector2i, f: RenderingDevice.DataFormat) -> RID:
	var t := RDTextureFormat.new()
	t.width = size.x
	t.height = size.y
	t.format = f
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	return rd.texture_create(t, RDTextureView.new())

func on() -> bool:
	return _res.is_valid()

func end() -> void:
	if rd != null:
		for r in [_pipe, _sh, _samp, _som, _res]:
			if r.is_valid():
				rd.free_rid(r)
	_pipe = RID()
	_sh = RID()
	_samp = RID()
	_som = RID()
	_res = RID()
	n = 1
	k = 0

## Décale la caméra d'une fraction de pixel pour la passe k (même vue, même champ).
func aim(cam: Camera3D, h_px: float) -> void:
	var h := 2.0 * cam.near * tan(deg_to_rad(cam.fov) * 0.5)
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.size = h
	cam.frustum_offset = Vector2(_tent(halton(k + 1, 2)), _tent(halton(k + 1, 3))) * h / maxf(h_px, 1.0)

static func release(cam: Camera3D) -> void:
	cam.frustum_offset = Vector2.ZERO
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE

## Décalage de -1 à 1 pixel, plus serré au centre (filtre triangle) : les bords débordent un peu sur le pixel
## voisin, sans quoi un détail fin saute encore d'un pixel à l'autre quand la caméra bouge.
static func _tent(u: float) -> float:
	return sqrt(2.0 * u) - 1.0 if u < 0.5 else 1.0 - sqrt(2.0 * (1.0 - u))

## Après le dessin de la passe k : l'ajoute à la moyenne (et l'écrit à la dernière).
func add(tex: Texture2D) -> void:
	var src := RenderingServer.texture_get_rd_texture(tex.get_rid())
	if not src.is_valid():
		return
	var u := []
	for i in 3:
		var x := RDUniform.new()
		x.binding = i
		x.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE if i == 0 else RenderingDevice.UNIFORM_TYPE_IMAGE
		if i == 0:
			x.add_id(_samp)
		x.add_id([src, _som, _res][i])
		u.append(x)
	var us := rd.uniform_set_create(u, _sh, 0)
	var l := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _pipe)
	rd.compute_list_bind_uniform_set(l, us, 0)
	rd.compute_list_set_push_constant(l, PackedInt32Array([k, n, 0, 0]).to_byte_array(), 16)
	@warning_ignore("integer_division")
	rd.compute_list_dispatch(l, (_size.x + 7) / 8, (_size.y + 7) / 8, 1)
	rd.compute_list_end()
	rd.free_rid(us)

func texture() -> RID:
	return _res
