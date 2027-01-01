// Ligne d'eau sur l'objectif, commune à trailer_eau et trailer_foil.
float h2(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

float bord(float nx, vec3 lg, float tt) {
	float h = lg.y + nx * (lg.z - lg.x) * 0.5 + nx * nx * ((lg.x + lg.z) * 0.5 - lg.y);
	h += 0.028 * sin(nx * 5.3 + tt * 6.1) + 0.014 * sin(nx * 13.7 - tt * 9.3) + 0.05 * (vn(vec2(nx * 3.0 + tt * 2.2, tt * 1.7)) - 0.5);
	return h;
}
