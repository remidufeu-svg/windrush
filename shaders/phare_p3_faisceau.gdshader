shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Faisceau : UV.y = 0 à la lanterne, 1 au bout. Bords adoucis selon l'angle de vue.
uniform float night = 0.0;
uniform vec3 teinte : source_color = vec3(1.0, 0.93, 0.78);
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float along = pow(1.0 - UV.y, 2.4) * smoothstep(0.0, 0.012, UV.y);
	ALBEDO = teinte * night * edge * along * 0.34;
}
