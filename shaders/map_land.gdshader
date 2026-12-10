shader_type canvas_item;
#include "res://shaders/transition.gdshaderinc"

// Carte marine de nuit, monochrome bleu : mer en bleus nuit selon la profondeur (bleu acier sur
// les hauts-fonds), clapot discret orienté par le vent, écume blanc bleuté sur le bord et les récifs ;
// terre en ardoise bleu-gris avec relief ombré dans la même teinte, trait de côte bleu clair.
// TEXTURE = image de profondeur du terrain (R = hauteur en mètres, filtrée linéairement).
uniform float reveal = 1.0;
uniform vec2 texel = vec2(0.0026, 0.0034);
uniform float m_per_texel = 8.86;
uniform vec2 map_size = vec2(3400.0, 2600.0);
uniform vec2 wind_dir = vec2(0.9, -0.4);     // vers où souffle le vent (x, z monde)
uniform float time = 0.0;
uniform float relief = 2.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float h = texture(TEXTURE, UV).r;
	float hx = texture(TEXTURE, UV + vec2(texel.x, 0.0)).r - texture(TEXTURE, UV - vec2(texel.x, 0.0)).r;
	float hy = texture(TEXTURE, UV + vec2(0.0, texel.y)).r - texture(TEXTURE, UV - vec2(0.0, texel.y)).r;
	vec3 n = normalize(vec3(-hx * relief, -hy * relief, 2.0 * m_per_texel));
	float shade = clamp(dot(n, normalize(vec3(-0.6, -0.75, 1.0))), 0.0, 1.0);
	float slope = clamp(length(vec2(hx, hy)) / (2.0 * m_per_texel), 0.0, 3.0);
	vec2 wp = UV * map_size;                       // mètres
	float fw = max(fwidth(h), 0.02);

	// --- Mer : bleus nuit, un peu plus clairs (bleu acier) sur les hauts-fonds ---
	float d = max(-h, 0.0);
	vec3 shallow = vec3(0.137, 0.251, 0.353);   // #23405A
	vec3 mid = vec3(0.071, 0.153, 0.243);       // #12273E
	vec3 deep = vec3(0.039, 0.086, 0.149);      // #0A1626
	vec3 sea = mix(shallow, mid, smoothstep(0.5, 6.0, d));
	sea = mix(sea, deep, smoothstep(6.0, 26.0, d));
	// clapot : crêtes allongées perpendiculaires au vent, qui avancent avec lui (très discret)
	vec2 wd = normalize(wind_dir);
	vec2 wn = vec2(-wd.y, wd.x);
	vec2 q = vec2(dot(wp, wd), dot(wp, wn));
	float chop = fbm(vec2(q.x * 0.11 - time * 0.9, q.y * 0.035));
	float swell = sin(q.x * 0.045 - time * 1.1 + fbm(wp * 0.004) * 6.0) * 0.5 + 0.5;
	sea *= 0.92 + 0.12 * chop + 0.05 * swell;
	// moutons épars au large, blanc bleuté
	vec3 foam_col = vec3(0.722, 0.800, 0.878);  // #B8CCE0
	float caps = smoothstep(0.78, 0.9, fbm(vec2(q.x * 0.05 - time * 0.6, q.y * 0.02) + 31.0)) * smoothstep(3.0, 12.0, d);
	sea = mix(sea, foam_col, caps * 0.16);
	// écume : bord de plage et récifs qui affleurent
	float foam_n = fbm(wp * 0.09 + vec2(time * 0.4, 0.0));
	float foam = (1.0 - smoothstep(0.0, 1.4, d)) * smoothstep(0.35, 0.65, foam_n + 0.25 * swell);
	sea = mix(sea, foam_col, foam * 0.45);

	// --- Terre : ardoise bleu-gris, à peine plus claire que la mer, relief ombré dans la même teinte ---
	float g = fbm(wp * 0.02);
	vec3 low = vec3(0.165, 0.204, 0.259);       // #2A3442
	vec3 high = vec3(0.204, 0.251, 0.322);      // #344052
	vec3 land = mix(low, high, smoothstep(5.0, 70.0, h) * 0.8 + g * 0.2);
	land = mix(land, vec3(0.227, 0.271, 0.337), smoothstep(0.35, 0.9, slope) * 0.6);   // rochers #3A4556
	land *= 0.62 + 0.55 * shade;
	// plage : bande un peu plus claire au bord de l'eau
	land = mix(vec3(0.243, 0.294, 0.361) * (0.85 + 0.2 * shade), land, smoothstep(1.0, 4.5, h));   // #3E4B5C

	float is_land = smoothstep(-fw, fw, h);
	vec3 col = mix(sea, land, is_land);
	// trait de côte fin, bleu clair
	float coast = 1.0 - smoothstep(0.0, fw * 1.6, abs(h));
	col = mix(col, vec3(0.812, 0.863, 0.918), coast * 0.75);       // #CFDCEA
	COLOR = vec4(col, 1.0);

	// balayage d'ouverture, commun avec les changements d'écran
	COLOR.a *= tr_mask(tr_k(SCREEN_UV), reveal);
}
