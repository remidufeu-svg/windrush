shader_type spatial;
// Wishbone détaillé (scripts/player/boom_build.gd, remi 21 déc.).
// Matière choisie par l'alpha de la couleur de sommet ; la couleur (RVB) teinte la matière.
//   0,05 tube intérieur d'extension (carbone, alu brossé ou laqué) : graduations + trous de réglage
//   0,15 mousse des poignées (couleur CUSTOM) : losanges moulés, grain, marque imprimée, hachures, usure
//   0,35 plastique moulé   0,45 acier inox   0,55 corde tressée   0,65 caoutchouc   0,75 sangle
// UV  : x = longueur le long de la pièce (m), y = tour de la pièce (m).
// UV2 : x = abscisse d'impression signée (m, signe = côté du wishbone ; tube d'extension : décalée de 1 m),
//       y = tour (0 haut, 0,25 extérieur).
// Teinte des PBR neutralisée (comme harness_pbr) : albedo = teinte x (luminance / luminance moyenne).
render_mode cull_back;

uniform sampler2D carbon_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carbon_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D neo_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D neo_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plastic_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plastic_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rope_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rope_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D logo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D digits_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

uniform vec3 grip_col : source_color = vec3(0.06, 0.065, 0.07);   // mousse
uniform vec3 print_col : source_color = vec3(0.93, 0.93, 0.9);   // marque et hachures
uniform vec3 ext_paint : source_color = vec3(0.1);
uniform float ext_paint_k = 0.0;   // 1 : tube d'extension laqué à la couleur WISHBONE de CUSTOM
uniform float ext_alu = 0.0;       // 1 : modèle ALU (alu brossé)
uniform float foam_circ = 0.129;   // tour de la mousse (m)
uniform float ext_circ = 0.085;    // tour du tube d'extension (m)
uniform float logo_x0 = 0.07;      // début de la marque depuis le milieu de la tête (m)
uniform float logo_len = 0.17;
uniform float logo_h = 0.026;      // hauteur des lettres (m)
uniform float hatch_x0 = 0.95;     // bande de hachures (m depuis le milieu de la tête)
uniform float hatch_x1 = 1.13;
uniform float grad_len = 0.30;     // graduations sur le tube d'extension (m depuis le collier)
uniform float wear = 0.5;
uniform float grip_relief = 1.0;   // force des losanges moulés dans la mousse

const float DIA_N = 12.0;      // losanges sur le tour (entier : pas de raccord visible)
const float DIA_L = 0.017;     // longueur d'un losange le long du bras (m)
const float DIA_W = 0.0022;    // demi-largeur des rainures (m)
const float DIA_D = 0.0010;    // profondeur apparente (m), la forme du tube ne change pas

varying vec3 o_pos;

void vertex() {
	o_pos = VERTEX;
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

float lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// couverture d'une bande d'impression avec bord antialiasé (d = distance signée en m, < 0 dedans)
float ink(float d) {
	float w = max(fwidth(d), 1e-5);
	return 1.0 - smoothstep(-w, w, d);
}

// rainure périodique : x = creux (0 à 1), y = pente le long du gradient de la coordonnée c
vec2 cut(float c, float glen) {
	float f = fract(c) - 0.5;
	float d = (0.5 - abs(f)) / glen;        // distance à la rainure (m)
	float t = clamp(d / DIA_W, 0.0, 1.0);
	return vec2(1.0 - t * t * (3.0 - 2.0 * t), -sign(f) * 6.0 * t * (1.0 - t) / DIA_W * DIA_D);
}

void fragment() {
	float id = COLOR.a;
	vec3 tint = COLOR.rgb;
	vec2 uv = UV;
	float side = UV2.x < 0.0 ? -1.0 : 1.0;
	float sx = abs(UV2.x);
	float fr = UV2.y;                       // 0 haut, 0,25 extérieur, 0,5 dessous
	float dn = vnoise(o_pos * 38.0) * 0.6 + vnoise(o_pos * 140.0) * 0.4;
	vec3 alb;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float rough = 0.6;
	float metal = 0.0;
	float cc = 0.0;
	float nk = 1.0;

	if (id < 0.1) {
		// ---- tube intérieur d'extension
		vec2 cu = uv * vec2(6.8, 6.8);
		vec3 cb = texture(carbon_c, cu).rgb;
		vec3 al_n = texture(steel_n, uv * vec2(2.0, 14.0)).rgb;
		vec3 al_c = texture(steel_c, uv * vec2(2.0, 14.0)).rgb;
		float streak = vnoise(vec3(uv.x * 3.0, uv.y * 900.0, 0.0));
		vec3 alu = vec3(0.68, 0.7, 0.73) * (0.86 + 0.28 * lum(al_c)) * (0.94 + 0.12 * streak);
		alb = mix(cb, alu, ext_alu);
		nm = mix(texture(carbon_n, cu).rgb, al_n, ext_alu);
		nk = mix(0.8, 0.35, ext_alu);
		rough = mix(clamp(0.25 + 0.4 * lum(cb), 0.2, 0.6), 0.4 + 0.2 * streak, ext_alu);
		metal = ext_alu * 0.9;
		cc = 1.0 - ext_alu;
		alb = mix(alb, ext_paint, ext_paint_k);
		rough = mix(rough, 0.3, ext_paint_k);
		metal *= 1.0 - ext_paint_k;
		cc = max(cc, ext_paint_k);
		// graduations (face extérieure), trous de réglage (dessus)
		float d = sx - 1.0;                    // UV2.x = côté x (distance au collier + 1 m)
		if (d > -0.002 && d < grad_len + 0.004) {
			float a = (fr - 0.25) * ext_circ;          // position autour du tube (m), 0 = extérieur
			float cm = d * 100.0;
			float k = floor(cm + 0.5);
			float dx = abs(cm - k) * 0.01;              // distance au trait (m)
			bool big = mod(k, 5.0) < 0.5;
			float tl = big ? 0.0095 : 0.0055;           // longueur du trait (m)
			float tick = ink(dx - 0.00065) * ink(abs(a + 0.004 - tl * 0.5) - tl * 0.5);
			// chiffres 0..30 tous les 5 cm, à côté des grands traits
			float n5 = floor(d / 0.05 + 0.5);
			float lx = (d - n5 * 0.05 - 0.0105) / 0.016;   // texte à droite du trait
			float ly = (a + 0.0088) / 0.008;   // chiffres au-dessus des traits
			float dg = 0.0;
			if (n5 >= 0.0 && n5 <= 6.0 && abs(lx) < 0.5 && abs(ly) < 0.5) {
				float ux = side > 0.0 ? 0.5 - lx : lx + 0.5;
				vec2 duv = vec2((n5 + ux) / 7.0, 0.5 + ly);
				dg = texture(digits_tex, duv).a;
			}
			vec3 mk = ext_alu > 0.5 && ext_paint_k < 0.5 ? vec3(0.03) : vec3(0.9);
			alb = mix(alb, mk, max(tick, dg) * 0.95);
			rough = mix(rough, 0.55, max(tick, dg));
			// trous : tous les 2,5 cm sur le dessus
			float at = fr > 0.5 ? (fr - 1.0) * ext_circ : fr * ext_circ;
			float hz = d - (floor(d / 0.025) + 0.5) * 0.025;
			float hr = length(vec2(hz, at));
			if (d > 0.008 && d < grad_len - 0.004) {
				float hole = ink(hr - 0.0026);
				float rim = ink(abs(hr - 0.0029) - 0.0005);
				alb = mix(alb, vec3(0.005), hole);
				rough = mix(rough, 0.9, hole);
				alb = mix(alb, alb * 1.25 + 0.03, rim * (1.0 - hole));
			}
		}
	} else if (id < 0.2) {
		// ---- mousse des poignées
		vec2 fu = uv * vec2(2.1, 2.1);
		vec3 c = texture(neo_c, fu).rgb;
		nm = texture(neo_n, fu).rgb;
		float g = pow(clamp(lum(c) / 0.17, 0.0, 3.0), 0.8);
		alb = grip_col * (0.40 + 0.60 * g);
		// mouchetis de la mousse EVA
		float spk = vnoise(o_pos * 780.0);
		float spf = 1.0 - smoothstep(0.3, 1.2, length(fwidth(o_pos)) * 780.0);
		alb *= 1.0 + (spk - 0.5) * 0.5 * spf;
		// losanges moulés entre la marque et les hachures, bordés d'une gorge ; le reste garde le grain seul
		float z0 = logo_x0 + logo_len + 0.02;
		float z1 = hatch_x0 - 0.012;
		float dz = min(sx - z0, z1 - sx);
		float dia = smoothstep(0.0, 0.002, dz) * grip_relief;
		vec2 gl = vec2(1.0 / DIA_L, DIA_N / foam_circ);
		float ca = uv.x / DIA_L + fr * DIA_N;
		float cb2 = uv.x / DIA_L - fr * DIA_N;
		vec2 k1 = cut(ca, length(gl));
		vec2 k2 = cut(cb2, length(gl));
		float dfade = 1.0 - smoothstep(0.25, 0.7, length(fwidth(uv)) * length(gl));
		vec2 gd = normalize(gl);
		vec2 slope = (gd * k1.y + vec2(gd.x, -gd.y) * k2.y) * dia * dfade;
		float cutd = mix(0.38, max(k1.x, k2.x), dfade) * dia;
		// gorges aux deux bouts, joint collé dessous
		float ring = (1.0 - smoothstep(0.0006, 0.0018, abs(dz))) * grip_relief;
		float glue = (1.0 - smoothstep(0.0003, 0.0011, abs(fr - 0.5) * foam_circ)) * grip_relief;
		alb *= (1.0 - 0.45 * cutd) * (1.0 - 0.5 * max(ring, glue));
		// salissure et usure : plus claire et lustrée là où les mains frottent (dessus et extérieur)
		float worn = smoothstep(0.55, 0.85, dn) * wear * (1.0 - smoothstep(0.08, 0.3, abs(fr - 0.12)));
		alb = mix(alb, alb * 1.35 + 0.02, worn * 0.5);
		alb *= 0.92 + 0.16 * vnoise(o_pos * 9.0);
		rough = mix(0.90, 0.62, worn);
		rough = mix(rough, 0.95, cutd);
		vec2 nxy = (nm.xy * 2.0 - 1.0) * 2.2 - slope;
		nxy /= max(1.0, length(nxy) / 0.85);
		nm = vec3(nxy * 0.5 + 0.5, 1.0);
		nk = 1.0;
		// marque sur la partie arrondie de la tête (face extérieure)
		float a = (fr - 0.25) * foam_circ;
		float t = sx - logo_x0;
		float lg = 0.0;
		if (t > 0.0 && t < logo_len && abs(a) < logo_h * 0.6) {
			float lu = t / logo_len;
			lu = side > 0.0 ? 1.0 - lu : lu;
			vec2 luv = vec2(lu, 0.5 + a / logo_h);
			lg = texture(logo_tex, luv).a;
		}
		// hachures obliques sur l'extérieur, près de la jonction
		float ht = sx - hatch_x0;
		float hl = hatch_x1 - hatch_x0;
		float hb = 0.0;
		if (ht > -0.01 && ht < hl + 0.01 && abs(a) < 0.024) {
			float prog = clamp(ht / hl, 0.0, 1.0);
			float pitch = 0.011;
			float q = (ht + a * 0.9 * side) / pitch;
			float wdt = mix(0.18, 0.62, prog);          // hachures qui s'épaississent vers l'arrière
			float sd = (abs(fract(q) - 0.5) - wdt * 0.5) * pitch;
			hb = ink(sd) * ink(abs(a) - 0.021) * ink(-ht) * ink(ht - hl);
			// liseré fin au bord de la bande
			hb = max(hb, ink(abs(abs(a) - 0.023) - 0.0007) * ink(-ht) * ink(ht - hl));
		}
		float pr = max(lg, hb);
		// encre craquelée par l'usure, comme sur les voiles
		float crack = smoothstep(0.7, 0.76, vnoise(o_pos * 520.0 + 3.1)) * wear;
		pr *= 1.0 - crack * 0.45;
		alb = mix(alb, print_col * (0.9 + 0.1 * g), pr * 0.94);
		rough = mix(rough, 0.45, pr);
		nk = mix(nk, 0.4, pr);
	} else if (id < 0.3) {
		alb = tint;
	} else if (id < 0.4) {
		// ---- plastique moulé (tête, colliers, embout)
		vec2 pu = uv * vec2(11.0, 11.0);
		vec3 c = texture(plastic_c, pu).rgb;
		nm = texture(plastic_n, pu).rgb;
		// grain de moulage (la carte du caoutchouc, serrée) par-dessus les défauts du plastique
		vec2 gu = uv * vec2(8.0, 8.0);
		float gg = clamp(lum(texture(neo_c, gu).rgb) / 0.17, 0.0, 2.0);
		nm = vec3((nm.xy + texture(neo_n, gu).rg) - 0.5, 1.0);
		alb = tint * (0.70 + 0.3 * clamp(lum(c) / 0.47, 0.0, 2.0)) * (0.65 + 0.35 * gg);
		rough = 0.56 + 0.14 * lum(c);
		nk = 1.6;
		cc = 0.05;
	} else if (id < 0.5) {
		// ---- inox
		vec2 su = uv * vec2(14.0, 14.0);
		vec3 c = texture(steel_c, su).rgb;
		nm = texture(steel_n, su).rgb;
		alb = tint * (0.8 + 0.4 * lum(c));
		rough = 0.22 + 0.25 * lum(c);
		metal = 1.0;
		nk = 0.5;
	} else if (id < 0.6) {
		// ---- corde tressée (une tresse fait ~ le tour du bout)
		vec2 ru = vec2(uv.x / 0.012, uv.y / 0.02);
		vec3 c = texture(rope_c, ru).rgb;
		nm = texture(rope_n, ru).rgb;
		alb = tint * pow(clamp(lum(c) / 0.33, 0.0, 2.5), 1.1);
		rough = 0.85;
		nk = 1.4;
	} else if (id < 0.7) {
		// ---- caoutchouc
		vec2 ku = uv * vec2(6.0, 6.0);
		vec3 c = texture(neo_c, ku).rgb;
		nm = texture(neo_n, ku).rgb;
		alb = tint * (0.7 + 0.3 * lum(c) / 0.17);
		rough = 0.9;
		nk = 0.8;
	} else {
		// ---- sangle
		vec2 wu = vec2(uv.x / 0.01, uv.y / 0.01);
		vec3 c = texture(rope_c, wu).rgb;
		nm = texture(rope_n, wu).rgb;
		alb = tint * pow(clamp(lum(c) / 0.33, 0.0, 2.5), 0.9);
		rough = 0.8;
	}

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nk;
	CLEARCOAT = cc;
	CLEARCOAT_ROUGHNESS = 0.1;
}
