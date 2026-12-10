// Transition commune (ouverture de la carte et changements d'écran) :
// balayage diagonal du bas gauche vers le haut droit, front très large et flou, halo blanc diffus.
const vec3 TR_GLOW = vec3(1.0, 1.0, 1.0);
const float TR_SOFT = 0.32;   // largeur du fondu du front (en fraction d'écran)

// Position le long du balayage (0 en bas à gauche, 1 en haut à droite).
float tr_k(vec2 suv) {
	return suv.x * 0.72 + (1.0 - suv.y) * 0.28;
}

float tr_edge(float reveal) {
	return reveal * (1.0 + 2.0 * TR_SOFT) - TR_SOFT * 0.5;
}

// 1 là où le balayage est déjà passé, 0 devant lui.
float tr_mask(float k, float reveal) {
	float edge = tr_edge(reveal);
	return 1.0 - smoothstep(edge - TR_SOFT, edge, k);
}

// Halo blanc large et doux juste derrière le front ; s'éteint en fin de course.
float tr_glow(float k, float reveal) {
	float edge = tr_edge(reveal);
	return exp(-pow((k - (edge - TR_SOFT * 0.5)) / (TR_SOFT * 0.55), 2.0)) * 0.55 * (1.0 - smoothstep(0.75, 1.0, reveal));
}
