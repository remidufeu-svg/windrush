shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Porz Gwenn : bâti et aménagements en formes simples, fusionnés (une passe de dessin).
// COLOR.rgb = teinte, COLOR.a = matière : 0 granit (même pierre que le relief),
// 0,33 ardoise (rangs procéduraux), 0,66 feuillage, 1 enduit / bois / peinture.

#include "res://shaders/porz_common.gdshaderinc"

uniform vec3 slate_col : source_color = vec3(0.24, 0.26, 0.29);

varying vec3 wp;
varying vec3 wn;

// objets flottants (bateaux au mouillage, bouées) : roulis autour de l'axe UV (horizontal)
// passant par le pivot UV2 (x, z), tangage plus faible et pilonnement ; 0 = immobile.
uniform float boat_roll = 0.0;

vec3 pz_rot(vec3 v, vec3 k, float a) {
	return v * cos(a) + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - cos(a));
}

void vertex() {
	if (boat_roll > 0.0) {
		vec2 c = UV2;
		vec3 k = normalize(vec3(UV.x, 0.0, UV.y) + vec3(1e-4));
		vec3 kp = vec3(k.z, 0.0, -k.x);
		float ph = fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453) * 6.2832;
		float t = TIME;
		float roll = boat_roll * (sin(t * 1.15 + ph) + 0.35 * sin(t * 1.9 + ph * 1.7));
		float pitch = boat_roll * 0.3 * sin(t * 0.8 + ph * 2.3);
		vec3 o = vec3(c.x, 0.15, c.y);
		vec3 v = VERTEX - o;
		v = pz_rot(pz_rot(v, k, roll), kp, pitch);
		VERTEX = o + v + vec3(0.0, 0.1 * sin(t * 0.9 + ph), 0.0);
		NORMAL = pz_rot(pz_rot(NORMAL, k, roll), kp, pitch);
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float kind = COLOR.a;
	vec3 n = normalize(wn);
	float near = pz_near(wp, CAMERA_POSITION_WORLD);
	vec3 col = COLOR.rgb;
	vec3 nrm = n;
	float rough = 0.85;
	float bcav = 1.0;
	if (kind < 0.16) {
		// granit : moellons (joints clairs de près) sur les murs verticaux
		col = pz_granite(wp, n, near, 0.5, nrm, rough, bcav);
		float vert = 1.0 - smoothstep(0.3, 0.6, abs(n.y));
		// moellons de granit irréguliers : assises de hauteur variable, pierres de longueurs
		// différentes, joints de mortier clair fins ; teinte gris granit (pas de brique)
		vec2 q = vec2(wp.x * abs(n.z) + wp.z * abs(n.x), wp.y);
		float rh = 0.48;
		float row = floor(q.y / rh);
		float bw = 0.55 + 0.75 * pz_hash(vec2(row, 7.0));
		float qx = q.x / bw + pz_hash(vec2(row, 3.0));
		vec2 cell = vec2(floor(qx), row);
		vec2 f = vec2(fract(qx), fract(q.y / rh));
		f.y = clamp((f.y - 0.5) * (1.0 + 0.25 * (pz_hash(cell) - 0.5)) + 0.5, 0.0, 1.0);
		float jd = min(min(f.x, 1.0 - f.x) * bw, min(f.y, 1.0 - f.y) * rh);
		float joint = 1.0 - smoothstep(0.015, 0.045, jd);
		float lum = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(lum) * vec3(0.98, 0.98, 1.0), 0.4);
		col *= mix(1.0, 0.72 + 0.45 * pz_hash(cell + 13.0), vert);
		col = mix(col, vec3(0.62, 0.6, 0.56), joint * vert * near * 0.55 * step(0.8, wp.y));
	} else if (kind < 0.5) {
		// ardoise : rangs horizontaux, plaques légèrement différentes, un peu brillante
		vec2 q = vec2(wp.x + wp.z, wp.y * 3.6);
		float row = floor(q.y);
		float tile = pz_hash(vec2(floor(q.x * 2.2 + row * 0.5), row));
		col = slate_col * (0.82 + 0.3 * tile) * (0.9 + 0.1 * smoothstep(0.0, 0.12, fract(q.y)));
		col = mix(col, lichen_col * 0.8, smoothstep(0.75, 0.85, pz_vn(wp.xz * 1.5)) * 0.25);
		rough = 0.55;
	} else if (kind < 0.83) {
		// feuillage (pins, ajoncs) : touffes sombres et claires
		float f = pz_vn(wp.xz * 1.3 + wp.y * 1.7) * 0.6 + pz_vn(wp.xz * 5.0 + wp.y * 4.0) * 0.4;
		col *= 0.7 + 0.6 * f;
		rough = 0.95;
	} else {
		// enduit à la chaux, bois peint, coque : légères variations
		col *= 0.93 + 0.1 * pz_vn(wp.xz * 0.8 + wp.y * 1.1);
		rough = 0.82;
	}
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	ROUGHNESS = rough;
	AO = bcav;
	SPECULAR = 0.4;
}
