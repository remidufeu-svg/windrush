shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
// Vitres de la lanterne : reflet du ciel, voile de sel dans les angles.
void fragment() {
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0);
	vec2 q = abs(fract(UV) - 0.5) * 2.0;
	float salt = smoothstep(0.75, 1.0, max(q.x, q.y)) * 0.16;
	ALBEDO = mix(vec3(0.10, 0.14, 0.14), vec3(0.75), salt * 3.0);
	ROUGHNESS = 0.04 + salt;
	METALLIC = 0.0;
	SPECULAR = 0.8;
	ALPHA = clamp(0.13 + salt + 0.6 * f, 0.0, 0.85);
}
