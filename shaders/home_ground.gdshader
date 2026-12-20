shader_type spatial;
// Sol de l'accueil breton (home_coast.gd) : plage de sable clair, lande (ajonc, bruyère, herbe
// rase) et rochers de granit, mélangés par la couleur de sommet (R sable, G lande, B granit).
// Palette ternie à dessein : rien de saturé. Estran mouillé, laisse de mer, mousse du ressac.
render_mode cull_back;
#include "res://shaders/home_common.gdshaderinc"

uniform float sea_y = 0.0;
uniform sampler2D tex_sand : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm_sand : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_soil : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm_soil : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_weed : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 sand_col : source_color = vec3(0.70, 0.645, 0.55);
uniform float sat = 0.9;
// détails du bord de l'eau, réglables par le debug de l'accueil (1 = d'origine, 0 = supprimé)
uniform float g_alg = 1.0;      // algues de l'estran
uniform float g_trace = 1.0;    // traces d'écume laissées par chaque vague
uniform float g_wrack = 1.0;    // laisse de mer
uniform float g_peb = 1.0;      // galets et coquilles du sable
uniform float g_foam = 1.0;     // mousse du ressac

varying vec3 wp;
varying vec3 wn;
varying vec3 vcol;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vcol = COLOR.rgb;
}

vec3 heath(vec3 p, float up) {
	vec2 q = p.xz;
	float big = hc_fbm(vec3(q * 0.35, 1.0));
	float mid = hc_fbm(vec3(q * 1.6, 4.0));
	float fine = hc_vn3(vec3(q * 11.0, 2.0));
	vec3 olive = vec3(0.285, 0.31, 0.185);
	vec3 dry = vec3(0.40, 0.355, 0.24);
	vec3 heather = vec3(0.37, 0.285, 0.34);
	vec3 col = mix(olive, dry, smoothstep(0.35, 0.7, big));
	col = mix(col, heather, smoothstep(0.55, 0.75, mid) * 0.7);
	// ajonc en fleur : petites taches jaune-ocre, rares
	float gorse = smoothstep(0.74, 0.82, hc_vn3(vec3(q * 3.4, 8.0))) * smoothstep(0.45, 0.7, hc_fbm(vec3(q * 0.5, 12.0)));
	col = mix(col, vec3(0.62, 0.54, 0.2), gorse * 0.75);
	// terre nue claire entre les touffes
	float bare = smoothstep(0.62, 0.8, hc_fbm(vec3(q * 0.9, 20.0)));
	col = mix(col, vec3(0.36, 0.31, 0.25), bare * 0.6);
	return col * (0.78 + 0.4 * fine);
}

// Front de l'eau qui monte sur la plage au temps t : hauteur au-dessus de la mer (m).
float swash_front(vec2 q, float t) {
	float a = 0.5 + 0.5 * sin(t * 0.52 + q.x * 0.21 + 1.7 * hc_vn3(vec3(q.x * 0.15, 0.0, 2.0)));
	float b = 0.5 + 0.5 * sin(t * 0.83 - q.x * 0.34);
	return 0.04 + 0.30 * a * a + 0.07 * b;
}

void fragment() {
	vec3 n0 = normalize(wn);
	float up = clamp(n0.y, 0.0, 1.0);
	float hh = wp.y - sea_y;
	float ws = vcol.r;
	float wh = vcol.g;
	float wr = vcol.b;
	float sum = max(ws + wh + wr, 0.001);
	ws /= sum;
	wh /= sum;
	wr /= sum;

	// --- sable : photo ramenée à sa luminance, teintée beige clair, estran plus sombre ---
	vec2 uv = wp.xz;
	vec3 st = mix(texture(tex_sand, uv * 0.3).rgb, texture(tex_sand, uv * 0.07 + 0.4).rgb, 0.5);
	float sl = dot(st, vec3(0.299, 0.587, 0.114));
	vec3 sand = sand_col * clamp(sl / 0.55, 0.65, 1.3);
	sand *= 0.93 + 0.14 * hc_vn3(vec3(uv * 0.5, 3.0));
	// laisse de mer : cordon d'algues sèches et de coquilles à la limite des plus hautes eaux
	float tide = 0.30 + 0.07 * hc_vn3(vec3(uv * 0.8, 5.0)) + 0.08 * sin(uv.x * 0.35);
	float wrack = smoothstep(0.05, 0.0, abs(hh - tide)) * smoothstep(0.5, 0.75, hc_fbm(vec3(uv * 3.0, 9.0)));
	sand = mix(sand, vec3(0.20, 0.19, 0.13), wrack * 0.7 * g_wrack);
	// estran mouillé : chaque vague qui monte laisse un sable plus sombre et brillant, qui sèche
	// lentement ; la dernière nappe est la plus foncée, les anciennes limites restent visibles
	float wet = 0.0;
	float film = 0.0;
	float trace = 0.0;
	for (int i = 0; i < 6; i++) {
		float age = float(i) * 1.6;
		float fr = swash_front(uv, TIME - age);
		float cover = 1.0 - smoothstep(fr - 0.015, fr + 0.02, hh);
		float dry = exp(-age * 0.34);
		wet = max(wet, cover * dry);
		if (i == 0) film = cover;
		// trace d'écume laissée à la limite de la vague : dentelle fine qui s'efface
		float lace = smoothstep(0.45, 0.8, hc_fbm(vec3(uv * 5.0, 3.0 + float(i))));
		trace = max(trace, smoothstep(0.022, 0.0, abs(hh - fr + 0.01)) * lace * exp(-age * 0.55));
	}
	wet = max(wet, 1.0 - smoothstep(0.02, 0.2, hh));
	sand = mix(sand, sand * vec3(0.46, 0.47, 0.5), wet * 0.9);
	sand = mix(sand, vec3(0.86, 0.88, 0.87), trace * 0.75 * g_trace);
	// quelques galets et coquilles brisées
	float peb = step(0.992, hc_h31(floor(vec3(uv * 55.0, 3.0))));
	sand = mix(sand, vec3(0.52, 0.5, 0.47) * (0.7 + 0.6 * hc_h31(floor(vec3(uv * 55.0, 8.0)))), peb * 0.8 * g_peb);

	vec3 col = sand * ws + heath(wp, up) * wh + hc_granite(wp, up) * wr;
	// algues : zone mouillée de l'estran (fucus brun-olive, laitues de mer vert terne), en nappes
	// et en filaments le long des limites de vague, sur sable et roche
	vec3 wd = texture(tex_weed, uv * 0.55).rgb;
	float wl = dot(wd, vec3(0.299, 0.587, 0.114));
	float algband = smoothstep(0.5, 0.05, hh) * smoothstep(-0.5, -0.05, hh);
	float patch = smoothstep(0.52, 0.74, hc_fbm(vec3(uv * 0.9, 14.0)) + 0.18 * hc_vn3(vec3(uv * 6.0, 2.0)));
	float strand = smoothstep(0.78, 0.9, hc_vn3(vec3(uv.x * 9.0, uv.y * 2.2, 6.0)));
	float alg = clamp(algband * (patch * 0.9 + strand * 0.5), 0.0, 1.0) * (ws + wr) * g_alg;
	vec3 fucus = mix(vec3(0.13, 0.11, 0.05), vec3(0.28, 0.25, 0.10), smoothstep(0.1, 0.7, wl));
	vec3 ulva = vec3(0.17, 0.25, 0.09);
	vec3 algc = mix(fucus, ulva, smoothstep(0.45, 0.7, hc_fbm(vec3(uv * 2.0, 31.0)))) * (0.7 + 0.7 * wl);
	col = mix(col, algc, alg * 0.85);
	wet = max(wet, alg * 0.8);
	// mousse du ressac sur le sable et la roche
	float foam = hc_foam(wp, hh, TIME) * smoothstep(0.8, 0.5, hh + 0.5);
	col = mix(col, vec3(0.88, 0.9, 0.89), foam * 0.8 * g_foam);
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l), col, sat);
	ALBEDO = col;

	// relief fin : normal map de sable (plage) ou de terre (lande), + un peu de bruit
	vec3 nsa = texture(nrm_sand, uv * 0.3).xyz * 2.0 - 1.0;
	vec3 nso = texture(nrm_soil, uv * 0.5).xyz * 2.0 - 1.0;
	vec2 pert = (nsa.xy * ws * 0.5 + nso.xy * (wh + wr) * 0.7);
	vec3 nw = normalize(n0 + vec3(pert.x, 0.0, pert.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	float rgh = 0.93 * (ws + wh) + 0.86 * wr;
	ROUGHNESS = clamp(mix(rgh, 0.16, wet * (ws + wr * 0.5) * (0.65 + 0.35 * film)), 0.1, 1.0);
	SPECULAR = 0.25 + 0.5 * wet * (ws + wr * 0.5);
}
