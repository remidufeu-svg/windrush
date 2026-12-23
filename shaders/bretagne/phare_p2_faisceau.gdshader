shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Faisceau : cône additif, UV.y = 0 à la lanterne, 1 au bout. k = nuit (0 = éteint).
uniform float k = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.92, 0.74);
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float len = pow(clamp(1.0 - UV.y, 0.0, 1.0), 3.0) * smoothstep(0.0, 0.004, UV.y);
	ALBEDO = tint * edge * len * k * 0.20;
}
