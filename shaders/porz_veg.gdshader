shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Porz Gwenn : végétation low poly (maquis, bosquets, pins, ajoncs). Aucune texture lue :
// feuillage procédural en coordonnées monde (touffes de feuilles, creux sombres, relief par
// dérivées écran), teinte propre à chaque plant (position de l'instance), dessous à l'ombre,
// lumière qui traverse les feuilles, léger balancement au vent. Le détail s'efface au loin.
// COLOR.rgb = teinte, COLOR.a > 0,83 = écorce, sinon feuillage.

#include "res://shaders/porz_common.gdshaderinc"

uniform float sway = 0.06;          // amplitude du balancement (m par m de hauteur)
uniform float detail_far = 160.0;   // au-delà, plus de motif de feuilles
uniform bool use_bark = false;      // écorce PBR (photo) de près, procédurale au loin
uniform sampler2D bark_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bark_uv = 0.85;       // répétitions par mètre
uniform float bark_nk = 2.0;        // intensité du relief de l'écorce
uniform float bark_far = 90.0;      // distance où la photo s'efface

varying vec3 wp;
varying vec3 wn;
varying float ly;       // hauteur locale du sommet (dessous sombre)
varying float itint;    // nuance du plant

float pv_hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

// touffes de feuilles : cellules de Voronoï 3D simplifiées (2D sur deux plans)
float clumps(vec3 p) {
	vec2 q = p.xz + p.y * vec2(0.7, -0.4);
	vec2 i = floor(q);
	vec2 f = fract(q);
	float d = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(pv_hash(i + g), pv_hash(i + g + 17.0));
			d = min(d, length(g + o - f));
		}
	}
	return d;
}

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	itint = pv_hash(org.xz * 0.37);
	ly = VERTEX.y;
	// balancement : nul au pied, croît avec la hauteur, déphasé par plant
	float h = max(VERTEX.y, 0.0);
	float ph = TIME * 1.3 + itint * 6.28 + org.x * 0.05;
	vec3 off = vec3(sin(ph), 0.0, cos(ph * 0.8)) * sway * h * 0.15 * (1.0 - step(0.83, COLOR.a) * 0.6);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(off, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wn);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float dk = 1.0 - smoothstep(detail_far * 0.5, detail_far, dist);
	vec3 col = COLOR.rgb;
	if (COLOR.a > 0.83) {
		// écorce : sillons verticaux, gris-brun
		float s = pz_vn(vec2(atan(n.z, n.x) * 3.0, wp.y * 0.8)) * 0.6 + pz_vn(wp.xz * 9.0 + wp.y * 2.0) * 0.4;
		vec3 pcol = col * (0.7 + 0.5 * s);
		float bk = use_bark ? 1.0 - smoothstep(bark_far * 0.5, bark_far, dist) : 0.0;
		float bav = 1.0;
		float brg = 0.95;
		vec3 bnrm = n;
		if (bk > 0.0) {
			vec3 bw = pz_bw(n);
			vec3 tr = pz_tri(bark_c, wp, bw, bark_uv);
			float l = dot(tr, vec3(0.299, 0.587, 0.114));
			// la photo donne le relief clair/sombre, la teinte du plant reste la sienne
			vec3 bc = mix(tr, col * clamp(l / 0.26, 0.3, 2.3), 0.62) * (0.85 + 0.3 * s);
			pcol = mix(pcol, bc, bk);
			bnrm = normalize(mix(n, pz_tri_n(bark_n, wp, n, bw, bark_uv, bark_nk), bk));
			bav = mix(1.0, mix(0.4, 1.0, smoothstep(0.1, 0.45, l)), bk);
			brg = mix(0.95, clamp(pz_tri(bark_r, wp, bw, bark_uv).r * 1.05, 0.55, 1.0), bk);
		}
		NORMAL = normalize((VIEW_MATRIX * vec4(bnrm, 0.0)).xyz);
		ALBEDO = pcol;
		ROUGHNESS = brg;
		AO = mix(0.6, 1.0, smoothstep(0.0, 1.5, ly)) * bav;
		AO_LIGHT_AFFECT = 0.5;
	} else {
		// teinte du plant : olive, vert sombre, un peu de roux (bruyère, fougère)
		col *= 0.82 + 0.36 * itint;
		col = mix(col, col * vec3(1.25, 0.95, 0.75), smoothstep(0.82, 1.0, itint) * 0.5);
		// touffes : centres clairs, creux sombres, à deux échelles
		float c1 = clumps(wp * 1.6);
		float c2 = clumps(wp * 4.2 + 3.0);
		float leaf = mix(0.5, (1.0 - c1) * 0.65 + (1.0 - c2) * 0.35, dk);
		col *= 0.55 + 0.75 * leaf;
		// pointes claires des jeunes pousses sur le dessus, au soleil
		col = mix(col, col * vec3(1.35, 1.4, 1.05), smoothstep(0.55, 0.8, n.y) * smoothstep(0.7, 0.9, 1.0 - c2) * dk * 0.6);
		// grandes masses d'ombre et de lumière même au loin
		col *= 0.85 + 0.3 * pz_vn(wp.xz * 0.25 + wp.y * 0.3);
		// relief des touffes par gradient de surface
		float hb = leaf * 0.35;
		vec3 dpx = dFdx(wp);
		vec3 dpy = dFdy(wp);
		vec3 r1 = cross(dpy, n);
		vec3 r2 = cross(n, dpx);
		float det = dot(dpx, r1);
		vec3 sg = sign(det) * (dFdx(hb) * r1 + dFdy(hb) * r2);
		sg /= max(1.0, length(sg) / (abs(det) + 1e-6));
		vec3 nrm = normalize(mix(n, normalize(abs(det) * n - sg), dk));
		NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
		ALBEDO = col;
		ROUGHNESS = 0.9;
		SPECULAR = 0.25;
		// dessous et intérieur à l'ombre, lumière qui traverse les feuilles
		AO = mix(0.45, 1.0, smoothstep(0.2, 2.2, ly)) * mix(0.55, 1.0, leaf);
		AO_LIGHT_AFFECT = 0.6;
		BACKLIGHT = col * 0.5;
	}
}
