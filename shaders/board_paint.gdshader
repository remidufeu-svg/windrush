shader_type spatial;
// Coques des planches foil et wingfoil (Gear._paint_board_material) : masque peint une fois
// par forme, couleurs du joueur (page CUSTOM, onglet FOIL) en uniforms, changées en direct.
// mask_tex : R part de la couleur 2, G encre (logos), B nuance (0,5 = neutre), A bloc de poupe.
// over_tex : marquages fixes (couleur + couverture en alpha).

uniform sampler2D mask_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D over_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D micro_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 col_a : source_color = vec4(0.12, 0.15, 0.34, 1.0);
uniform vec4 col_b : source_color = vec4(0.92, 0.36, 0.1, 1.0);
uniform vec4 col_c : source_color = vec4(0.9, 0.3, 0.08, 1.0);
uniform vec4 col_ink : source_color = vec4(0.98, 0.45, 0.12, 1.0);
uniform float b_amt = 1.0;   // force de la couleur 2 (marbrure SKYWING plus douce)
uniform float rough = 0.26;
uniform float clear = 0.7;

void fragment() {
	vec4 m = texture(mask_tex, UV);
	vec3 base = mix(mix(col_a.rgb, col_b.rgb, m.r * b_amt), col_c.rgb, m.a);
	// nuance appliquée comme sur une couleur sRGB (même contraste que les anciennes textures)
	base *= pow(0.5 + m.b, 2.2);
	base = mix(base, col_ink.rgb, m.g);
	vec4 o = texture(over_tex, UV);
	ALBEDO = mix(base, o.rgb, o.a);
	ROUGHNESS = rough;
	SPECULAR = 0.55;
	CLEARCOAT = clear;
	CLEARCOAT_ROUGHNESS = 0.14;
	NORMAL_MAP = texture(micro_n, UV2).rgb;
	NORMAL_MAP_DEPTH = 1.0;
}
