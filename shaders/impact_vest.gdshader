shader_type spatial;
render_mode cull_disabled;   // intérieur visible par les emmanchures et le col
// Gilet IMPACT procédural (impact_vest.gd) : torse du perso gonflé, découpé et habillé ici.
// UV = position de repos (x = gauche du perso, y = hauteur, en mètres), UV2 = (z de repos,
// distance signée au bord). Néoprène lisse, panneaux de mousse piqués, zip, galon, deux sangles
// à boucle, logo de la marque de la combi (poitrine et dos).

uniform vec4 base_col : source_color = vec4(0.05, 0.055, 0.065, 1.0);
uniform vec4 col2 : source_color = vec4(0.02, 0.02, 0.022, 1.0);
uniform int pattern = 0;          // 0 uni, 1 flancs, 2 épaules, 3 bande de poitrine
uniform float straps = 1.0;
uniform float sat = 0.9;
uniform sampler2D logo_tex : hint_default_transparent, filter_linear_mipmap, repeat_disable;
uniform float logo_on = 0.0;
uniform vec4 logo_col : source_color = vec4(0.93, 0.93, 0.91, 0.92);
uniform vec4 strap_col : source_color = vec4(0.022, 0.022, 0.025, 1.0);

// PBR (CC0) : maille Fabric085 pour la doublure intérieure
uniform sampler2D knit_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D knit_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 inner_col : source_color = vec4(0.44, 0.445, 0.455, 1.0);

varying vec3 rest_n;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float sd_rb(vec2 q, vec2 b, float r) {
	vec2 d = abs(q) - b + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}
// rainure piquée : 1 au creux, largeur w
float groove(float d, float w) {
	return 1.0 - smoothstep(0.0, w, abs(d));
}
float logo_a(vec2 p, vec2 c, vec2 sz, float flip) {
	vec2 q = (p - c) / sz;
	q.x *= flip;
	q.y = -q.y;
	q += 0.5;
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) return 0.0;
	return texture(logo_tex, q).a;
}

void fragment() {
	vec3 n_in = NORMAL;
	vec2 p = UV;
	float z = UV2.x;
	float e = UV2.y;
	if (e < 0.0) {
		discard;
	}
	float front = smoothstep(-0.055, -0.025, z);
	float ax = abs(p.x);
	float aa = max(fwidth(p.x), fwidth(p.y)) + 1e-5;

	// couleurs
	vec3 col = base_col.rgb;
	float m2 = 0.0;
	if (pattern == 1) {
		m2 = smoothstep(0.112 - aa, 0.112 + aa, ax) * (1.0 - smoothstep(1.40, 1.41, p.y));
	} else if (pattern == 2) {
		float yk = mix(1.345, 1.300 + 0.45 * ax, front);
		m2 = smoothstep(yk - aa, yk + aa, p.y);
	} else if (pattern == 3) {
		m2 = smoothstep(1.262 - aa, 1.262 + aa, p.y) * (1.0 - smoothstep(1.318 - aa, 1.318 + aa, p.y));
	}
	col = mix(col, col2.rgb, m2);

	// rainures des panneaux de mousse : chevrons devant, bandes et colonne dans le dos
	float gr = 0.0;
	float gdir = 0.0;   // pente de la rainure pour incliner la normale
	float d1 = p.y - (1.292 + 0.52 * ax);
	float d2 = p.y - (1.245 + 0.52 * ax);
	float chev = step(0.012, ax) * (1.0 - smoothstep(0.118, 0.128, ax));
	float gf = max(groove(d1, 0.0022), groove(d2, 0.0022)) * chev;
	float gfd = (abs(d1) < abs(d2) ? d1 : d2);
	float side = groove(ax - 0.128, 0.002) * (1.0 - smoothstep(1.33, 1.36, p.y));
	float gb = 0.0;
	float gbd = 0.0;
	for (int i = 0; i < 3; i++) {
		float yl = 1.150 + 0.062 * float(i);
		float dd = p.y - yl;
		float g = groove(dd, 0.0022) * (1.0 - smoothstep(0.105, 0.118, ax));
		if (g > gb) { gb = g; gbd = dd; }
	}
	gb = max(gb, groove(ax - 0.0, 0.0022) * smoothstep(1.13, 1.15, p.y) * (1.0 - smoothstep(1.27, 1.28, p.y)));
	gr = max(mix(gb, gf, front), side);
	gdir = mix(gbd, gfd, front);

	// zip (devant) : ruban sombre, dents, tirette en haut
	float zip = front * (1.0 - smoothstep(0.0058, 0.0066, ax)) * (1.0 - smoothstep(1.378, 1.382, p.y));
	float teeth = step(0.5, fract(p.y / 0.0032 + step(0.0, p.x) * 0.5)) * (1.0 - smoothstep(0.0016, 0.0022, ax));
	float tfade = 1.0 - smoothstep(0.3, 1.0, fwidth(p.y / 0.0032));
	float pull = front * (1.0 - smoothstep(-0.0005, 0.0005, sd_rb(p - vec2(0.0, 1.366), vec2(0.0045, 0.010), 0.003)));

	// sangles (devant et flancs) avec boucle à gauche du zip
	float s1 = abs(p.y - 1.150);
	float s2 = abs(p.y - 1.216);
	float sd = min(s1, s2) - 0.0175;
	float strap = straps * front * (1.0 - smoothstep(-aa, aa, sd)) * (1.0 - smoothstep(0.128, 0.132, ax));
	float sy = s1 < s2 ? 1.150 : 1.216;
	float anchor = straps * front * (1.0 - smoothstep(-aa, aa, sd_rb(vec2(ax - 0.118, p.y - sy), vec2(0.016, 0.024), 0.005)));
	float bk = sd_rb(vec2(p.x + 0.032, p.y - sy), vec2(0.026, 0.021), 0.006);
	float buckle = straps * front * (1.0 - smoothstep(-0.0006, 0.0006, bk));
	float slot = buckle * (1.0 - smoothstep(-0.0005, 0.0005, sd_rb(vec2(p.x + 0.040, p.y - sy), vec2(0.004, 0.012), 0.002)));

	// galon du bord
	float bind = 1.0 - smoothstep(0.0045, 0.0055, e);

	// logo : poitrine gauche du perso (devant), grand dans le dos
	float la = logo_on * mix(logo_a(p, vec2(0.0, 1.338), vec2(0.150, 0.0375), -1.0),
			logo_a(p, vec2(0.078, 1.335), vec2(0.072, 0.018), 1.0), step(0.5, front));
	la *= (1.0 - strap) * (1.0 - zip);
	col = mix(col, logo_col.rgb, la * logo_col.a);
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(lum), col, sat);

	// grain du néoprène lisse + légères ondulations de la mousse
	vec2 gq = p * 2400.0 + z * 900.0;
	float g0 = vnoise(gq);
	float gfade = 1.0 - smoothstep(0.3, 1.0, length(fwidth(gq)));
	float rough = 0.56 + 0.10 * (g0 - 0.5) * gfade;
	col *= 0.93 + 0.14 * vnoise(p * 55.0 + z * 20.0);
	col *= 1.0 - 0.45 * gr;

	// sangle tissée
	float rib = cos(p.x / 0.00125 * 6.283) * (1.0 - smoothstep(0.25, 0.9, fwidth(p.x / 0.00125)));
	vec3 scol = strap_col.rgb * (0.85 + 0.15 * rib);
	col = mix(col, vec3(0.03, 0.03, 0.033) * (0.8 + 0.4 * hash(floor(p * 900.0))), anchor * (1.0 - strap));
	col = mix(col, scol, strap);
	rough = mix(rough, 0.8, max(strap, anchor));
	// zip
	vec3 zcol = mix(vec3(0.018), vec3(0.05, 0.05, 0.055), teeth * tfade);
	col = mix(col, zcol, zip * (1.0 - strap));
	rough = mix(rough, 0.45, zip * (1.0 - strap));
	col = mix(col, vec3(0.02), pull);
	rough = mix(rough, 0.3, pull);
	// boucle
	col = mix(col, vec3(0.022, 0.022, 0.025), buckle);
	col = mix(col, vec3(0.006), slot);
	rough = mix(rough, 0.28, buckle);
	// galon
	col = mix(col, vec3(0.02, 0.02, 0.022), bind);
	rough = mix(rough, 0.7, bind);

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.1, 1.0);
	SPECULAR = mix(0.42, 0.5, buckle);
	// relief : rainures, bords des sangles et de la boucle (normale inclinée le long de y)
	vec3 up_v = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float sgn = gdir > 0.0 ? 1.0 : -1.0;
	float tilt = -sgn * gr * (1.0 - gr) * 2.2 * (1.0 - strap);
	float sedge = (1.0 - smoothstep(0.0, 0.0025, abs(sd))) * strap * straps;
	tilt += sedge * 0.6 * ((p.y - sy) > 0.0 ? 1.0 : -1.0);
	float bedge = (1.0 - smoothstep(0.0, 0.003, abs(bk))) * buckle;
	tilt += bedge * 0.9 * ((p.y - sy) > 0.0 ? 1.0 : -1.0);
	NORMAL = normalize(NORMAL + up_v * tilt);
	// intérieur : doublure en maille gris foncé, relief visible, galon conservé au bord
	if (!FRONT_FACING) {
		vec2 kq = vec2(p.x + z * 0.8, p.y) * 9.0;
		float ka = texture(knit_a, kq).r;
		vec3 kn = texture(knit_n, kq).xyz * 2.0 - 1.0;
		vec3 rx = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
		ALBEDO = mix(inner_col.rgb * (0.35 + 1.3 * ka), vec3(0.02), bind);
		ROUGHNESS = 0.94;
		SPECULAR = 0.25;
		NORMAL = normalize(-n_in + (rx * kn.x + up_v * kn.y) * 0.9);
	}
}
