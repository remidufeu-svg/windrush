shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx, shadows_disabled;
// Vitrage de la lanterne : presque transparent de face, reflet franc de biais, sel dans les coins.
varying vec2 q;
void vertex() { q = UV2; }
void fragment() {
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	vec2 e = min(q, 1.0 - q);
	float salt = 1.0 - smoothstep(0.0, 0.16, min(e.x, e.y));
	ALBEDO = mix(vec3(0.10, 0.15, 0.15), vec3(0.8), salt);
	ALPHA = clamp(0.13 + 0.55 * f + 0.14 * salt, 0.0, 0.85);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
}
