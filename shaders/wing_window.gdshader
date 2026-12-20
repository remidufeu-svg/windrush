shader_type spatial;
// Fenêtres de l'aile : PVC souple transparent, légèrement bleuté, reflets nets.
render_mode cull_disabled, blend_mix, depth_draw_opaque;
uniform sampler2D mask : hint_default_black;
uniform vec3 col_base : source_color;
uniform vec3 col_toile : source_color;
uniform vec3 col_second : source_color;
uniform vec3 col_accent : source_color;
uniform bool is_canopy;
void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = vec3(0.55, 0.62, 0.68);
	ALPHA = 0.18 + 0.6 * fres;
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.7;
}
