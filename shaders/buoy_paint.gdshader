shader_type spatial;
// Peinture de bouée usée : couleur passée au soleil par plaques, coulures sombres verticales,
// rayures claires, salissures et algues à la ligne de flottaison, roughness variable.
// Coordonnées dans le repère de la bouée (y_off = hauteur de la pièce au-dessus de la flottaison).
uniform vec3 base : source_color = vec3(1.0, 0.85, 0.1);
uniform float rough = 0.5;
uniform float wear = 1.0;
uniform float waterline = 0.0;
uniform float seed = 0.0;
instance uniform float y_off = 0.0;
varying vec3 lp;

void vertex() {
	lp = VERTEX;
	lp.y += y_off - waterline;
}

float h1(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return vn(p) * 0.55 + vn(p * 2.13 + 7.1) * 0.3 + vn(p * 4.7 + 3.3) * 0.15;
}

void fragment() {
	float ang = atan(lp.z, lp.x);
	vec2 cp = vec2((ang + 3.1416) * 1.3 + seed * 17.0, lp.y);   // ~ mètres autour et en hauteur
	vec3 c = base;
	// passé au soleil par grandes plaques
	float fade = smoothstep(0.45, 0.85, fbm(cp * vec2(1.4, 1.2)));
	c = mix(c, mix(c, vec3(dot(c, vec3(0.33))), 0.35) * 1.12 + 0.03, fade * 0.45 * wear);
	// coulures : traînées verticales sombres qui partent des reliefs
	float st = vn(vec2(cp.x * 9.0, cp.y * 0.7 + seed)) * vn(vec2(cp.x * 23.0, cp.y * 1.6));
	float streak = smoothstep(0.32, 0.6, st);
	c = mix(c, c * vec3(0.55, 0.47, 0.4), streak * 0.45 * wear);
	// rayures claires et petits éclats de peinture
	float scr = step(0.985, vn(vec2(cp.x * 60.0 + cp.y * 25.0, cp.y * 4.0)));
	float chip = smoothstep(0.82, 0.9, fbm(cp * 9.0 + 4.0));
	c = mix(c, vec3(0.8, 0.79, 0.76), max(scr * 0.6, chip * 0.35) * wear);
	// ligne de flottaison : algues vert-brun, plus sombre dessous
	float wl = lp.y + (fbm(cp * 3.0) - 0.5) * 0.18;
	float algae = 1.0 - smoothstep(-0.05, 0.28, wl);
	float under = 1.0 - smoothstep(-0.45, -0.1, wl);
	vec3 alg = mix(vec3(0.16, 0.2, 0.08), vec3(0.24, 0.2, 0.1), vn(cp * 6.0));
	c = mix(c, alg, algae * 0.75 * wear);
	c = mix(c, c * 0.45, under * 0.6);
	// salissures fines générales
	c *= mix(1.0, 0.82 + 0.18 * fbm(cp * 14.0), wear);
	ALBEDO = c;
	ROUGHNESS = clamp(rough + 0.35 * streak * wear + 0.3 * algae + 0.15 * fade, 0.05, 1.0);
	SPECULAR = 0.5 - 0.3 * algae;
}
