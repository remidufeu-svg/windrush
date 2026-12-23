shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;
// Verrière de la lanterne (COLOR.a < 0,5) et optique de Fresnel (COLOR.a > 0,5).
uniform float night = 0.0;
void fragment() {
	vec3 v = normalize(VIEW);
	float fr = pow(1.0 - abs(dot(normalize(NORMAL), v)), 3.0);
	bool lens = COLOR.a > 0.5;
	ALBEDO = lens ? vec3(0.2, 0.34, 0.2) : vec3(0.1, 0.15, 0.15);
	ALPHA = lens ? 0.72 + 0.25 * fr : 0.16 + 0.6 * fr;
	ROUGHNESS = 0.06;
	SPECULAR = 0.8;
	if (lens) { EMISSION = vec3(1.0, 0.86, 0.6) * night * 2.4 * (0.35 + COLOR.r); }
}
