shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
// Sillage de zodiac (lot zodiacs_a) : ruban posé sur la mer, en coordonnées monde. Le relief (deux bourrelets qui
// s'écartent en V) est calculé ici avec les mêmes gaussiennes que ZodiacFleet.bump() (physique) : le planchiste monte
// donc sur ce qu'il voit. La mousse est dessinée selon (u = travers, v = âge) : eau blanche au centre (hélice),
// crêtes blanches sur les deux bourrelets, voile de mousse entre les deux, qui se déchire en vieillissant.
// COLOR = (âge 0..1, position u des bourrelets, force, demi-largeur/48) ; UV = (u -1..1, âge 0..1).

uniform vec4 pts[64];   // x, z, nx, nz de chaque point du sillage
uniform vec4 cf[64];    // décalage des bourrelets, sigma, amplitude effective, 0
uniform int count = 0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 foam_col = vec3(0.9, 0.93, 0.93);
uniform vec3 water_col = vec3(0.1, 0.33, 0.35);
uniform float sky_k = 1.0;
uniform float t = 0.0;
uniform float lift = 0.07;
uniform float foam_gain = 0.74;

varying vec2 wp;
varying vec4 vc;
varying vec2 vuv;
varying float hump;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = 0.0;
	float gx = 0.0;
	float gz = 0.0;
	for (int i = 0; i < 64; i++) {
		if (i >= count) {
			break;
		}
		vec4 p = pts[i];
		vec4 c = cf[i];
		float s2 = 2.0 * c.y * c.y;
		for (int k = 0; k < 2; k++) {
			float sg = k == 0 ? 1.0 : -1.0;
			vec2 cc = p.xy + sg * p.zw * c.x;
			vec2 d = w.xz - cc;
			float d2 = dot(d, d);
			if (d2 < 9.0 * c.y * c.y) {
				float g = c.z * exp(-d2 / s2);
				h += g;
				gx += -g * d.x / (c.y * c.y);
				gz += -g * d.y / (c.y * c.y);
			}
		}
	}
	w.y += h + lift;
	hump = h;
	wp = w.xz;
	vc = COLOR;
	vuv = UV;
	NORMAL = normalize(vec3(-gx, 1.0, -gz));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	// 23 déc. (remi : "grande nappe blanche plate à bord net") : la mousse est maintenant dessinée en mètres autour de l'axe
	// (COLOR.a = demi-largeur / 48) : un sillage d'hélice étroit qui s'élargit en vieillissant et deux crêtes plus fines sur
	// les bourrelets. Pas de teinte "mouillé" (elle dessinait un polygone sombre à bords droits). Tout est déchiré par des
	// trous de dentelle qui grandissent avec l'âge, des traînées dans le sens de la marche et un bord diffus.
	float age01 = vc.r;
	float age_s = age01 * 7.0;
	float arm_u = vc.g;
	float str = vc.b;
	float hw = vc.a * 48.0;
	float xm = vuv.x * hw;
	float axm = abs(xm);
	float arm_m = arm_u * hw;
	float w_c = 1.0 + 0.55 * age_s;
	float center = exp(-pow(xm / w_c, 2.0));
	float w_a = 0.55 + 0.22 * age_s;
	float arm = exp(-pow((axm - arm_m) / w_a, 2.0)) * 0.6;
	float fill = (1.0 - smoothstep(0.0, arm_m + w_a, axm)) * 0.12;
	float base = (center * 0.95 + arm + fill) * str;
	float n1 = texture(noise_tex, wp * 0.21 + vec2(t * 0.035, 0.0)).r;
	vec4 n2v = texture(noise_tex, wp * 0.83 - vec2(0.0, t * 0.06));
	float n3 = texture(noise_tex, wp * 2.7 + vec2(t * 0.1, t * 0.04)).b;
	float streak = texture(noise_tex, vec2(vuv.x * hw * 0.6, vuv.y * 2.2) * 0.35).r;
	float nn = n1 * 0.4 + streak * 0.3 + n3 * 0.3;
	float d = base * (0.35 + 1.1 * nn);
	float lace = smoothstep(0.1 + 0.3 * age01, 0.42 + 0.3 * age01, n2v.g);
	d *= mix(1.0, lace, 0.35 + 0.5 * age01);
	float foam = smoothstep(0.1, 0.75, d);
	float edge = 1.0 - smoothstep(0.55, 1.0, abs(vuv.x) + (n1 - 0.5) * 0.35);
	float tail = 1.0 - smoothstep(0.55, 1.0, vuv.y + (n3 - 0.5) * 0.2);
	float head = smoothstep(0.0, 0.05, vuv.y);
	float a = clamp(foam * edge * tail * head * 0.9, 0.0, 1.0);
	vec3 deep = water_col * 0.85 + foam_col * 0.1;
	ALBEDO = mix(deep, foam_col * foam_gain * (0.78 + 0.3 * nn), smoothstep(0.25, 0.8, foam));
	ALPHA = a;
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
	EMISSION = foam_col * foam * 0.04 * sky_k;
}
