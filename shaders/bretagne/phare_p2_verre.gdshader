shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;
// Vitrage de la lanterne : presque invisible de face, reflets sur les bords ; COLOR = teinte du secteur.
void fragment() {
	float f = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.05;
	SPECULAR = 0.8;
	ALPHA = clamp(COLOR.a + f * 0.4, 0.0, 0.9);
}
