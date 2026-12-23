shader_type spatial;
render_mode diffuse_burley, cull_disabled;
// Hortensias et touffes d'herbe du phare P5 : geometrie, pas de texture. COLOR = teinte sRGB, UV2.x = souplesse, UV2.y = ombre interne.
#include "res://shaders/cloud_shadow.gdshaderinc"
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(TIME * 2.1 + wp.x * 0.9 + wp.z * 0.7) * 0.6 + sin(TIME * 5.3 + wp.x * 3.1 + wp.y) * 0.4;
	VERTEX.xz += vec2(0.8, 0.5) * w * 0.05 * UV2.x;
}
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c * mix(0.35, 1.0, UV2.y) * cloud_light(wp.xz);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	BACKLIGHT = c * 0.45;
	AO = mix(0.4, 1.0, UV2.y);
}
