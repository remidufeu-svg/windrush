shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"
// Touffes d'herbe au pied des murs et des menhirs (MultiMesh). UV.y = 0 au pied, 1 a la pointe.
uniform vec3 pied : source_color = vec3(0.23, 0.25, 0.13);
uniform vec3 pointe : source_color = vec3(0.49, 0.50, 0.29);
uniform vec3 sec : source_color = vec3(0.63, 0.57, 0.38);
varying vec3 wp;
varying float rnd;
void vertex() {
	rnd = INSTANCE_CUSTOM.r;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = UV.y * UV.y;
	float g = sin(TIME * 2.3 + w.x * 0.5 + w.z * 0.35) * 0.6 + sin(TIME * 5.1 + w.x * 1.7) * 0.25 + 0.7;
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * vec3(0.07, -0.02, 0.05)) * g * k;
	wp = w;
}
void fragment() {
	vec3 c = mix(pied, mix(pointe, sec, smoothstep(0.45, 0.9, rnd)), UV.y);
	ALBEDO = tune_col(c * (0.75 + 0.5 * fract(rnd * 7.3)) * cloud_light(wp.xz));
	NORMAL = normalize(mix(NORMAL * (FRONT_FACING ? 1.0 : -1.0), (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.75));
	ROUGHNESS = 1.0;
	AO = mix(0.45, 1.0, UV.y);
	AO_LIGHT_AFFECT = 0.5;
}
