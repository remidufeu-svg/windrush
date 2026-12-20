// Fonctions communes du décor breton de l'accueil (home_coast.gd) : bruits 3D, granit rose
// procédural, laisse de mer, mousse du ressac. Couleurs volontairement ternes (remi 16 déc.).

float hc_h31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float hc_vn3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hc_h31(i), hc_h31(i + vec3(1, 0, 0)), f.x), mix(hc_h31(i + vec3(0, 1, 0)), hc_h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hc_h31(i + vec3(0, 0, 1)), hc_h31(i + vec3(1, 0, 1)), f.x), mix(hc_h31(i + vec3(0, 1, 1)), hc_h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

float hc_fbm(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * hc_vn3(p);
		p = p * 2.03 + 17.0;
		a *= 0.5;
	}
	return s / 0.9375;
}

// Granit rose de la côte de Granit rose : fond gris-rosé, grands feldspaths plus roses, quartz
// clairs et micas sombres en grains fins, fissures, lichens pâles sur les faces vers le haut.
// p : position monde, up : composante verticale de la normale (0..1).
vec3 hc_granite(vec3 p, float up) {
	float big = hc_fbm(p * 0.8);
	vec3 base = vec3(0.43, 0.385, 0.355);
	vec3 pink = vec3(0.52, 0.395, 0.34);
	vec3 col = mix(base, pink, smoothstep(0.3, 0.7, hc_fbm(p * 2.1 + 3.0)));
	float g1 = hc_vn3(p * 46.0);
	float g2 = hc_vn3(p * 110.0 + 5.0);
	col = mix(col, vec3(0.80, 0.78, 0.74), smoothstep(0.70, 0.80, g1) * 0.5);
	col = mix(col, vec3(0.17, 0.16, 0.16), smoothstep(0.78, 0.86, g2) * 0.55);
	col *= 0.82 + 0.34 * big;
	// fissures fines
	float cr = abs(hc_vn3(p * vec3(2.2, 3.0, 2.2) + 11.0) - 0.5) * 2.0;
	cr = min(cr, abs(hc_vn3(p * vec3(5.5, 1.5, 5.5) + 3.0) - 0.5) * 2.0 + 0.04);
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.05, cr));
	// coulées sombres sur les faces verticales
	float st = hc_vn3(vec3(p.x * 5.0, p.y * 0.7, p.z * 5.0) + 2.0);
	col *= 1.0 - 0.2 * smoothstep(0.55, 0.85, st) * (1.0 - up);
	// lichens pâles (gris-vert et jaune-gris), jamais vifs
	float lich = smoothstep(0.56, 0.7, hc_fbm(p * 4.0 + 9.0)) * smoothstep(0.3, 0.85, up);
	vec3 lc = mix(vec3(0.62, 0.62, 0.50), vec3(0.66, 0.60, 0.40), hc_vn3(p * 9.0));
	col = mix(col, lc * (0.8 + 0.4 * g1), lich * 0.5);
	return col;
}

// Mousse du ressac : hh = hauteur au-dessus de la mer. Renvoie un masque 0..1.
float hc_foam(vec3 p, float hh, float t) {
	float lap = 0.05 * sin(t * 0.9 + p.x * 0.35 + p.z * 0.25) + 0.035 * sin(t * 1.7 + p.x * 0.8 - p.z * 0.4);
	float lace = hc_vn3(vec3(p.x * 7.0, p.z * 7.0, t * 0.35));
	float edge = hh - (0.04 + lap);
	float band = smoothstep(0.07, 0.0, abs(edge + 0.04) - 0.05 * lace);
	// traînée plus fine et plus claire juste sous la ligne d'eau
	return clamp(band * (0.55 + 0.6 * lace), 0.0, 1.0);
}
