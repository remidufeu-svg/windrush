shader_type canvas_item;

// Carte : balayage d'ouverture en diagonale (bas gauche vers haut droite) avec un liseré lumineux.
uniform float reveal = 1.0;

void fragment() {
	float k = SCREEN_UV.x * 0.72 + (1.0 - SCREEN_UV.y) * 0.28;
	float edge = reveal * 1.3 - 0.12;
	float m = 1.0 - smoothstep(edge - 0.12, edge, k);
	float glow = exp(-pow((k - (edge - 0.05)) / 0.025, 2.0)) * (1.0 - smoothstep(0.8, 1.0, reveal));
	COLOR.a *= m;
	COLOR.rgb += vec3(0.45, 0.85, 1.0) * glow * 0.7;
}
