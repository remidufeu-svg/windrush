shader_type canvas_item;

// Carte en couleurs naturelles, vue satellite : mer selon la profondeur (turquoise sur le sable et
// les hauts-fonds, bleu moyen puis bleu profond au large), clapot léger orienté par le vent, écume
// sur le bord de plage et les récifs ; plage de sable, lande vert olive, rochers gris-brun, relief
// ombré doux. TEXTURE = image de profondeur du terrain (R = hauteur en mètres, filtrée linéairement).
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

	// --- Mer ---
	float d = max(-h, 0.0);
	vec3 shallow = vec3(0.42, 0.78, 0.74);
	vec3 mid = vec3(0.12, 0.50, 0.62);
	vec3 deep = vec3(0.04, 0.22, 0.38);
	vec3 sea = mix(shallow, mid, smoothstep(0.5, 6.0, d));
	sea = mix(sea, deep, smoothstep(6.0, 26.0, d));
	// fond de sable visible sous l'eau claire
	sea = mix(sea, vec3(0.70, 0.80, 0.66), (1.0 - smoothstep(0.0, 2.2, d)) * 0.35);
	// clapot : crêtes allongées perpendiculaires au vent, qui avancent avec lui
	vec2 wd = normalize(wind_dir);
	vec2 wn = vec2(-wd.y, wd.x);
	vec2 q = vec2(dot(wp, wd), dot(wp, wn));
	float chop = fbm(vec2(q.x * 0.11 - time * 0.9, q.y * 0.035));
	float swell = sin(q.x * 0.045 - time * 1.1 + fbm(wp * 0.004) * 6.0) * 0.5 + 0.5;
	sea *= 0.93 + 0.1 * chop + 0.04 * swell;
	// moutons épars au large
	float caps = smoothstep(0.78, 0.9, fbm(vec2(q.x * 0.05 - time * 0.6, q.y * 0.02) + 31.0)) * smoothstep(3.0, 12.0, d);
	sea = mix(sea, vec3(0.93, 0.96, 0.97), caps * 0.35);
	// écume : bord de plage et récifs qui affleurent
	float foam_n = fbm(wp * 0.09 + vec2(time * 0.4, 0.0));
	float foam = (1.0 - smoothstep(0.0, 1.4, d)) * smoothstep(0.35, 0.65, foam_n + 0.25 * swell);
	sea = mix(sea, vec3(0.95, 0.97, 0.97), foam * 0.85);

	// --- Terre ---
	vec3 sand = vec3(0.86, 0.80, 0.66) * (0.85 + 0.2 * shade);
	sand = mix(sand, vec3(0.70, 0.64, 0.52), 1.0 - smoothstep(0.0, 0.9, h));    // sable mouillé
	float g = fbm(wp * 0.02);
	vec3 veg = mix(vec3(0.36, 0.41, 0.24), vec3(0.24, 0.31, 0.19), smoothstep(10.0, 70.0, h) * 0.7 + g * 0.3);
	vec3 rock = mix(vec3(0.50, 0.47, 0.42), vec3(0.40, 0.38, 0.35), g);
	vec3 land = mix(veg, rock, smoothstep(0.35, 0.9, slope));
	land *= 0.55 + 0.6 * shade;
	land = mix(sand, land, smoothstep(2.0, 4.5, h));

	float is_land = smoothstep(-fw, fw, h);
	vec3 col = mix(sea, land, is_land);
	COLOR = vec4(col, 1.0);

	// balayage d'ouverture (même formule que map_reveal)
	float k = SCREEN_UV.x * 0.72 + (1.0 - SCREEN_UV.y) * 0.28;
	float edge = reveal * 1.3 - 0.12;
	COLOR.a *= 1.0 - smoothstep(edge - 0.12, edge, k);
}
