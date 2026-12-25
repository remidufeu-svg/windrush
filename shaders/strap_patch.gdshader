shader_type spatial;
// Patch de marque des footstraps à la couleur du joueur (scripts/player/deck_design.gd).
// La couleur de sommet va du fond d'accent d'origine (from_col) au blanc des chevrons : on
// remplace le fond, les chevrons restent.

uniform vec3 from_col : source_color = vec3(1.0, 0.42, 0.18);
uniform vec3 to_col : source_color = vec3(1.0, 0.42, 0.18);
uniform vec3 light_col : source_color = vec3(0.92, 0.92, 0.94);

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	vec3 d = from_col - light_col;
	float k = clamp(dot(c - light_col, d) / max(dot(d, d), 0.001), 0.0, 1.0);
	ALBEDO = mix(light_col, to_col, k);
	ROUGHNESS = 0.9;
}
