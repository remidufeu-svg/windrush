shader_type spatial;
// Bouée géante gonflable TIDE BULL : bâche PVC blanche tendue, logo imprimé sur les quatre faces,
// plis de pression le long des soudures, léger passage de lumière à contre-jour, traces d'eau et
// film d'algues à la flottaison. Repère de l'objet : origine au centre du volume.
uniform sampler2D logo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 half_size = vec2(2.5, 2.6);   // demi-largeur, demi-hauteur (m)
uniform float logo_size = 4.05;             // côté du carré du logo (m)
uniform float logo_y = 0.3;               // centre du logo au-dessus du centre du volume (m)
uniform float waterline = -1.85;           // flottaison dans le repère de l'objet (m)
uniform vec3 pvc : source_color = vec3(0.93, 0.935, 0.94);
instance uniform float seed = 0.0;
varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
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

// coordonnée le long de la face (m) : à droite quand on regarde la face de l'extérieur
float face_u(vec3 p) {
	return abs(p.z) > abs(p.x) ? p.x * sign(p.z) : -p.z * sign(p.x);
}

// relief (m) : plis de pression près des soudures du haut et du bas
float relief(vec3 p) {
	float u = face_u(p) + (abs(p.z) > abs(p.x) ? 0.0 : 31.0);
	float v = abs(p.y) / half_size.y;
	float k = smoothstep(0.5, 0.93, v);
	float w = vn(vec2(u * 3.1 + seed, 0.7)) * 0.7 + vn(vec2(u * 7.3, 3.1 + seed)) * 0.3;
	return (w - 0.5) * 0.05 * k * k;
}

void fragment() {
	float u = face_u(lp);
	float side = 1.0 - smoothstep(0.55, 0.8, abs(ln.y));
	vec3 c = pvc;
	// logo imprimé
	vec2 luv = vec2(u, -(lp.y - logo_y)) / logo_size + 0.5;
	float box = step(0.0, luv.x) * step(luv.x, 1.0) * step(0.0, luv.y) * step(luv.y, 1.0) * side;
	vec3 ink = textureGrad(logo, clamp(luv, 0.0, 1.0), vec2(dFdx(u), -dFdx(lp.y)) / logo_size, vec2(dFdy(u), -dFdy(lp.y)) / logo_size).rgb;
	c *= mix(vec3(1.0), ink, box);
	// soudures : deux bandes horizontales et une bande à chaque arête
	float px = max(fwidth(lp.y), 0.002);
	float hy = abs(abs(lp.y) - half_size.y * 0.86);
	float seam = 1.0 - smoothstep(0.028, 0.028 + px, hy);
	float e = abs(abs(lp.x) - abs(lp.z));
	float pe = max(fwidth(e), 0.002);
	float edge = (1.0 - smoothstep(0.05, 0.05 + pe, e)) * side;
	seam = max(seam, edge);
	c *= 1.0 - 0.09 * seam;
	// usure : coulures très légères, film d'algues à la flottaison
	float st = vn(vec2(u * 5.0 + seed * 7.0, lp.y * 0.35)) * vn(vec2(u * 13.0, lp.y * 0.8 + seed));
	float streak = smoothstep(0.3, 0.62, st) * side;
	c *= mix(vec3(1.0), vec3(0.86, 0.85, 0.8), streak * 0.4);
	float wl = lp.y - waterline + (fbm(vec2(u * 1.6 + seed, lp.y * 2.0)) - 0.5) * 0.3;
	float alg = 1.0 - smoothstep(-0.02, 0.3, wl);
	float wet = 1.0 - smoothstep(0.15, 0.75, wl);
	c = mix(c, vec3(0.36, 0.38, 0.22), alg * 0.55);
	c *= 1.0 - 0.1 * wet;
	// normale : relief dérivé dans l'espace vue, coupé au loin
	float dist = length(VERTEX);
	float bk = 1.0 - smoothstep(60.0, 140.0, dist);
	if (bk > 0.0) {
		float r0 = relief(lp) + seam * 0.004;
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL);
		vec3 r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		vec3 g = sign(det) * (dFdx(r0) * r1 + dFdy(r0) * r2);
		NORMAL = normalize(mix(NORMAL, normalize(abs(det) * NORMAL - g), bk));
	}
	ALBEDO = c;
	ROUGHNESS = mix(0.34, 0.16, wet) + 0.12 * streak + 0.2 * alg;
	SPECULAR = 0.5;
	BACKLIGHT = c * 0.16;
}
