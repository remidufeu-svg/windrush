shader_type spatial;
// PVC de bouée de parcours usé (remi, 23 déc.) : panneaux soudés, carrés de réparation et
// d'étiquettes collés, logo imprimé, coulures, soleil, algues à la flottaison, rayures.
// Repère local du maillage buoy_worn.gd (origine au centre du bidon). Tout est exprimé en
// unités de demi-hauteur, donc valable pour la grosse et la petite bouée.
uniform vec3 base : source_color = vec3(1.0, 0.82, 0.02);
uniform sampler2D logo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wear = 1.0;
uniform float hh = 0.8;                 // demi-hauteur du maillage (m)
const float WL = -0.475;                // flottaison, en demi-hauteurs
instance uniform float seed = 0.0;
instance uniform float y_off = 0.0;     // inutilisé, garde l'interface de buoy_paint
varying vec3 lp;
varying float crease;

void vertex() {
	lp = VERTEX;
	crease = COLOR.r;
}

float h1(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}
float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1, 0, 0)), f.x), mix(h1(i + vec3(0, 1, 0)), h1(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h1(i + vec3(0, 0, 1)), h1(i + vec3(1, 0, 1)), f.x), mix(h1(i + vec3(0, 1, 1)), h1(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	return vn(p) * 0.55 + vn(p * 2.07 + 5.2) * 0.3 + vn(p * 4.3 + 1.7) * 0.15;
}

// boîte à coins arrondis, distance signée (2D, dans le plan arc x hauteur)
float sdbox(vec2 p, vec2 b, float r) {
	vec2 d = abs(p) - b + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}
vec2 rot(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// hauteur de relief (bosse) pour le bump : soudures, bords de patchs, toile froissée
float relief(vec3 p, vec2 q, float lod, float ps_edge, float weld) {
	float h = weld * 0.9 + ps_edge * 0.7;
	h += (fbm(p * vec3(9.0, 7.0, 9.0)) - 0.5) * 0.35 * lod;
	h += (vn(p * vec3(30.0, 4.0, 30.0)) - 0.5) * 0.18 * lod;   // fines rides de toile
	return h;
}

void fragment() {
	float dist = length(VERTEX);
	float lod = 1.0 - smoothstep(25.0, 80.0, dist);
	float sd = seed;
	vec3 p = lp / hh;
	float ang = atan(lp.z, lp.x) / 6.2831853 + 0.5;
	float a = fract(ang + 0.5);                   // couture de l'atan derrière, hors des décors
	vec2 q = vec2(a * 5.9, p.y);                  // arc (en demi-hauteurs) x hauteur
	float rnd1 = fract(sin(sd * 12.9898) * 43758.5);
	float rnd2 = fract(sin(sd * 78.233) * 24634.6);
	float rnd3 = fract(sin(sd * 39.346) * 12345.7);

	vec3 c = base;
	float n1 = fbm(p * 1.3 + sd);
	float n2 = fbm(p * 3.5 + sd * 2.0 + 9.0);

	// soleil : le haut passe, plaques décolorées
	float top = smoothstep(-0.3, 1.0, p.y);
	float fade = smoothstep(0.35, 0.75, n1 + top * 0.25) * wear;
	vec3 pale = mix(c, vec3(dot(c, vec3(0.34))), 0.25) * 1.03 + 0.02;
	c = mix(c, pale, fade * 0.3);

	// soudures : 6 fuseaux et deux anneaux de calotte
	float gore = abs(fract(a * 6.0 + 0.5) - 0.5) / 6.0 * 5.9;
	float weld = smoothstep(0.045, 0.0, gore);
	float wring = max(smoothstep(0.05, 0.0, abs(abs(p.y) - 0.84)), 0.0);
	weld = max(weld, wring);
	c *= 1.0 - 0.1 * weld;

	// patch rectangulaire rouge-brun en haut, comme sur la photo (carré d'étiquette)
	float aA = 0.22 + 0.5 * rnd1;
	vec2 pa = rot(q - vec2(aA * 5.9, 0.42 + 0.2 * rnd2), 0.18 * (rnd3 - 0.5) * 2.0);
	float dA = sdbox(pa, vec2(0.5, 0.3), 0.03);
	float mA = smoothstep(0.012, -0.006, dA);
	vec3 colA = mix(vec3(0.5, 0.13, 0.07), vec3(0.4, 0.2, 0.14), fbm(p * 5.0 + 3.0));
	colA = mix(colA, vec3(0.5, 0.33, 0.26), fade * 0.2);
	// couture en pointillé sur le bord du patch
	float stitch = smoothstep(0.012, 0.0, abs(dA + 0.035)) * step(0.5, fract(q.x * 14.0 + q.y * 14.0));
	c = mix(c, colA, mA);
	c = mix(c, c * 0.6, stitch * mA * 0.8);

	// panneau de petits carrés (damier de réparation) près de la flottaison, côté opposé
	float aB = fract(0.3 + 0.5 * rnd2 + 0.5 * rnd1);
	vec2 pb = q - vec2(aB * 5.9, -0.18);
	vec2 cell = floor(pb / 0.17);
	float inB = smoothstep(0.01, -0.005, sdbox(pb, vec2(0.17 * 3.0, 0.17 * 1.0), 0.0));
	float chk = mod(cell.x + cell.y, 2.0);
	vec3 colB = mix(vec3(0.07, 0.08, 0.1), vec3(0.9, 0.9, 0.88), chk);
	colB = mix(colB, c, 0.18 + 0.2 * fbm(p * 7.0));
	c = mix(c, colB, inB * 0.92);

	// petit carré de réparation blanc avec bord, sur le dessus du flanc
	vec2 pc = rot(q - vec2(fract(aA + 0.45) * 5.9, -0.62 + 0.15 * rnd3), 0.5 * (rnd1 - 0.5));
	float dC = sdbox(pc, vec2(0.17, 0.17), 0.02);
	float mC = smoothstep(0.01, -0.004, dC);
	c = mix(c, mix(vec3(0.82, 0.8, 0.74), c, 0.2 + 0.3 * n2), mC * 0.9);

	// logo imprimé, projeté en cylindre, un peu délavé
	float aL = fract(aA + 0.5 * (rnd1 + 0.3));
	vec2 lq = vec2(0.5 - (q.x - aL * 5.9) / 1.3, 0.5 - (q.y - 0.02 + 0.14 * (rnd2 - 0.5)) / 0.65);
	float la = 0.0;
	vec3 lc = vec3(0.05, 0.07, 0.1);
	if (lq.x > 0.0 && lq.x < 1.0 && lq.y > 0.0 && lq.y < 1.0) {
		vec4 t = texture(logo, lq);
		la = smoothstep(0.15, 0.7, t.a) * (1.0 - 0.2 * fade) * (0.85 + 0.15 * n2);
		lc = t.rgb;
	}
	c = mix(c, lc, la * (1.0 - mA));

	// coulures : traînées verticales, sombres sous les patchs et aux soudures
	float strk = vn(vec3(q.x * 22.0, q.y * 0.9 + sd, 1.0)) * vn(vec3(q.x * 60.0, q.y * 1.6, 3.0));
	float drip = smoothstep(0.3, 0.6, strk);
	float below = smoothstep(0.0, -0.5, (q.y - (0.42 + 0.2 * rnd2 - 0.3)));  // plus fort vers le bas
	c = mix(c, c * vec3(0.5, 0.42, 0.34), drip * 0.4 * wear * mix(0.35, 1.0, clamp(below + weld, 0.0, 1.0)));
	// rouille sous les anneaux et pattes (bas)
	float rust = smoothstep(-0.55, -0.9, p.y) * smoothstep(0.45, 0.75, fbm(vec3(q.x * 4.0, q.y * 1.3, sd)));
	c = mix(c, vec3(0.34, 0.17, 0.08), rust * 0.5 * wear);
	// rayures et éclats claires, taches de fientes en haut
	float scr = step(0.982, vn(vec3(q.x * 55.0 + q.y * 20.0, q.y * 3.0, 2.0)));
	float chip = smoothstep(0.8, 0.9, fbm(p * 8.0 + 4.0));
	c = mix(c, vec3(0.86, 0.84, 0.78), max(scr * 0.55, chip * 0.3) * wear * lod);
	float dung = smoothstep(0.86, 0.9, vn(p * 6.0 + 11.0)) * smoothstep(0.35, 0.9, p.y);
	c = mix(c, vec3(0.88, 0.87, 0.82), dung * 0.8);

	// ligne de flottaison : algues, dépôts, plus sombre dessous
	float wl = p.y - WL + (fbm(vec3(q.x * 3.0, 0.0, q.y * 2.0) + sd) - 0.5) * 0.14;
	float algae = 1.0 - smoothstep(-0.02, 0.28, wl);
	float under = 1.0 - smoothstep(-0.35, -0.05, wl);
	vec3 alg = mix(vec3(0.17, 0.2, 0.08), vec3(0.3, 0.24, 0.12), vn(p * 7.0));
	c = mix(c, alg, algae * 0.7 * wear);
	c = mix(c, c * 0.5 + vec3(0.0, 0.03, 0.02), under * 0.55);
	// saleté dans les plis, éclaircie sur les crêtes
	c *= 1.0 - 0.38 * crease * wear;
	c *= 0.86 + 0.14 * fbm(p * 12.0);

	// relief par dérivées : soudures, bords de patchs, toile froissée
	float edge = max(smoothstep(0.03, 0.0, abs(dA)) * mA, 0.0) + max(smoothstep(0.03, 0.0, abs(dC)), 0.0) * 0.6;
	float hgt = relief(p, q, lod, edge, weld);
	vec3 N = normalize(NORMAL);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, N);
	vec3 r2 = cross(N, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(hgt) * r1 + dFdy(hgt) * r2);
	N = normalize(abs(det) * N - grad * 0.022);
	NORMAL = N;

	ALBEDO = clamp(c, 0.0, 1.0);
	float dirt = clamp(drip * 0.5 + algae + crease * 0.4 + rust, 0.0, 1.0);
	ROUGHNESS = clamp(0.34 + 0.3 * dirt + 0.18 * fade - 0.15 * algae * 0.0 + 0.12 * (1.0 - la), 0.1, 0.95);
	SPECULAR = 0.5 - 0.25 * dirt;
	// PVC un peu translucide à contre-jour
	BACKLIGHT = c * 0.12 * (1.0 - dirt);
}
