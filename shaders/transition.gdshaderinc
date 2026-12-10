// Transition commune (ouverture de la carte et changements d'écran) :
// balayage diagonal du bas gauche vers le haut droit, avec un liseré lumineux.
const vec3 TR_GLOW = vec3(0.45, 0.85, 1.0);

// Position le long du balayage (0 en bas à gauche, 1 en haut à droite).
float tr_k(vec2 suv) {
	return suv.x * 0.72 + (1.0 - suv.y) * 0.28;
}

// 1 là où le balayage est déjà passé, 0 devant lui.
float tr_mask(float k, float reveal) {
	float edge = reveal * 1.3 - 0.12;
	return 1.0 - smoothstep(edge - 0.12, edge, k);
}

// Liseré lumineux juste derrière le front du balayage ; s'éteint en fin de course.
float tr_glow(float k, float reveal) {
	float edge = reveal * 1.3 - 0.12;
	return exp(-pow((k - (edge - 0.05)) / 0.025, 2.0)) * (1.0 - smoothstep(0.8, 1.0, reveal));
}
