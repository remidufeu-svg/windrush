// Peinture de planche personnalisable (planche de vague TRIOTONE TRIDENT, wave_board.gd).
// Les textures ne portent que des masques (assets/textures/boards/*_a/_b.png) ; les couleurs
// viennent de l'atelier CUSTOM (Custom, section "board") et changent sans repeindre.
//  mask_a : R = luminosité relative / 2 (0,5 = couleur de base), G = accent 1, B = accent 2 / lettrage
//  mask_b : R = remplissage (pont) ou contour (carène) du grand nom, G = marbrure de ce remplissage
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D mask_a : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask_b : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 c_base : source_color = vec3(0.87, 0.88, 0.23);
uniform vec3 c_acc1 : source_color = vec3(0.14, 0.66, 0.88);
uniform vec3 c_acc2 : source_color = vec3(0.08, 0.09, 0.1);
uniform vec3 c_name : source_color = vec3(0.95, 0.96, 0.96);
uniform float roughness = 0.26;
uniform float clearcoat_k = 0.7;
uniform float detail_k = 0.4;

void fragment() {
	vec4 a = texture(mask_a, UV);
	vec4 b = texture(mask_b, UV);
	// teinte de base modulée par la luminosité peinte (fibres, marbrure, renforts, rails)
	float l = a.r * 2.0;
	vec3 col = c_base * l;
	// sur une base très claire ou très sombre, la variation reste visible (légère, additive)
	col += (l - 1.0) * 0.06 * vec3(1.0 - dot(c_base, vec3(0.333)));
	col = mix(col, c_acc1, a.g);
	col = mix(col, c_acc2, a.b);
	col = mix(col, c_name * mix(0.78, 1.04, b.g), b.r);
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = roughness;
	SPECULAR = 0.55;
	CLEARCOAT = clearcoat_k;
	CLEARCOAT_ROUGHNESS = 0.14;
	NORMAL_MAP = texture(detail_normal, UV2).rgb;
	NORMAL_MAP_DEPTH = detail_k;
}
