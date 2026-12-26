shader_type spatial;
render_mode cull_disabled;   // intérieur visible par les emmanchures et le col
// Gilet IMPACT procédural (impact_vest.gd) : torse du perso gonflé, découpé et habillé ici.
// UV = position de repos (x = gauche du perso, y = hauteur, en mètres), UV2 = (z de repos,
// distance signée au bord), COLOR = normale de repos. Maille de néoprène, panneaux de mousse gonflés à
// alvéoles, surpiqûres, zip, galon, deux sangles tissées à boucle, logo de la marque de la combi
// (poitrine et dos). Tout le relief est une pente en repère de repos, ramenée à la vue à la fin :
// il suit le corps, et la couleur ne fait que teinter (toutes les couleurs CUSTOM marchent).

uniform vec4 base_col : source_color = vec4(0.05, 0.055, 0.065, 1.0);
uniform vec4 col2 : source_color = vec4(0.02, 0.02, 0.022, 1.0);
uniform int pattern = 0;          // 0 uni, 1 flancs, 2 épaules, 3 bande de poitrine
uniform float straps = 1.0;
uniform float sat = 0.9;
uniform sampler2D logo_tex : hint_default_transparent, filter_linear_mipmap, repeat_disable;
uniform float logo_on = 0.0;
uniform vec4 logo_col : source_color = vec4(0.93, 0.93, 0.91, 0.92);
uniform vec4 strap_col : source_color = vec4(0.022, 0.022, 0.025, 1.0);

uniform float relief = 1.0;       // force du relief (maille, alvéoles, panneaux)

// PBR (CC0) : maille Fabric085, dehors (jersey) et doublure intérieure
uniform sampler2D knit_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D knit_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 inner_col : source_color = vec4(0.44, 0.445, 0.455, 1.0);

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
const float SEAM_W = 0.009;    // demi-largeur du creux entre deux panneaux gonflés (m)
const float SEAM_D = 0.0026;   // profondeur du creux (m)
const float HEX = 0.0135;      // pas des alvéoles de mousse (m)

// dérivée de smoothstep(0, w, d)
float dstep(float d, float w) {
	float t = clamp(d / w, 0.0, 1.0);
	return 6.0 * t * (1.0 - t) / w;
}
// couture entre deux panneaux. d : distance signée, dir : son gradient, along : abscisse le long.
// pente += creux arrondi ; acc.x = fond de la couture, acc.y = ombre large, acc.z = fil des surpiqûres
void seam(float d, vec2 dir, float along, float m, inout vec2 slope, inout vec3 acc) {
	float a = abs(d);
	slope += dir * sign(d) * SEAM_D * dstep(a, SEAM_W) * m;
	acc.x = max(acc.x, (1.0 - smoothstep(0.0004, 0.0016, a)) * m);
	acc.y = max(acc.y, (1.0 - smoothstep(0.0, SEAM_W, a)) * m);
	float dash = smoothstep(0.12, 0.2, abs(fract(along / 0.0042) - 0.5));
	acc.z = max(acc.z, (1.0 - smoothstep(0.0004, 0.0009, abs(a - 0.0042))) * dash * m);
}
// alvéoles : x = distance au bord (0 à 0,5 pas), yz = direction du bord
vec3 hexa(vec2 q) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(q, s) - s * 0.5;
	vec2 b = mod(q - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 ag = abs(g);
	float d2 = dot(ag, s * 0.5);
	vec2 dir = ag.x > d2 ? vec2(1.0, 0.0) : s * 0.5;
	return vec3(0.5 - max(ag.x, d2), dir * sign(g));
}
// pente de la carte de normales (repère OpenGL, v vers le haut du gilet)
vec2 nslope(vec2 q) {
	vec3 k = texture(knit_n, q).xyz * 2.0 - 1.0;
	return vec2(-k.x, k.y) / max(k.z, 0.3);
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

	// coutures entre les panneaux de mousse : chevrons devant, bandes et colonne dans le dos
	vec2 slope = vec2(0.0);   // pente du relief dans le plan (x, y) de repos
	vec3 sm = vec3(0.0);
	float sx = p.x < 0.0 ? -1.0 : 1.0;
	float d1 = (p.y - (1.270 + 0.52 * ax)) * 0.887;
	float d2 = (p.y - (1.232 + 0.52 * ax)) * 0.887;
	float chev = smoothstep(0.008, 0.012, ax) * (1.0 - smoothstep(0.118, 0.128, ax)) * front;
	vec2 cdir = vec2(-0.461 * sx, 0.887);
	seam(d1, cdir, ax * 1.127, chev, slope, sm);
	seam(d2, cdir, ax * 1.127, chev, slope, sm);
	seam(ax - 0.128, vec2(sx, 0.0), p.y, 1.0 - smoothstep(1.33, 1.36, p.y), slope, sm);
	float back = (1.0 - front) * (1.0 - smoothstep(0.112, 0.124, ax));
	// trois bandes horizontales : la plus proche suffit
	float band = clamp(floor((p.y - 1.150) / 0.062 + 0.5), 0.0, 2.0);
	seam(p.y - 1.150 - 0.062 * band, vec2(0.0, 1.0), p.x, back, slope, sm);
	seam(ax, vec2(sx, 0.0), p.y, back * smoothstep(1.13, 1.15, p.y) * (1.0 - smoothstep(1.262, 1.274, p.y)), slope, sm);

	// alvéoles embossées : ventre devant (sous les chevrons), bas et haut du dos ; lisse sous le logo
	float hz = front * smoothstep(0.004, 0.007, -d2) * smoothstep(0.011, 0.014, ax);
	float lbox = sd_rb(p - vec2(0.0, 1.338), vec2(0.088, 0.028), 0.010);
	hz = max(hz, (1.0 - front) * smoothstep(0.0, 0.004, lbox));
	hz *= smoothstep(0.004, 0.007, 0.128 - ax) * smoothstep(0.009, 0.012, e);
	hz *= 1.0 - smoothstep(0.35, 0.65, sm.y);
	vec2 hq = p / HEX;
	float hfade = 1.0 - smoothstep(0.18, 0.55, max(fwidth(hq.x), fwidth(hq.y)));
	vec3 hx = hexa(hq);
	slope -= hx.yz * 0.0012 * dstep(hx.x * HEX, 0.0032) * hz * hfade;
	float hgap = mix(0.30, 1.0 - smoothstep(0.02, 0.16, hx.x), hfade) * hz;

	// maille du jersey, projetée selon la normale de repos (pas d'étirement sur les flancs et les épaules)
	vec3 rw = pow(abs(COLOR.rgb * 2.0 - 1.0), vec3(4.0));
	rw /= max(rw.x + rw.y + rw.z, 1e-4);
	const float KS = 7.5;   // répétitions par mètre : mailles d'environ 2,5 mm
	vec2 sa = nslope(vec2(z, p.y) * KS);
	vec2 sb = nslope(vec2(p.x, z) * KS);
	vec2 sc = nslope(p * KS);
	vec3 knit = vec3(sb.x * rw.y + sc.x * rw.z, sa.y * rw.x + sc.y * rw.z, sa.x * rw.x + sb.y * rw.y);
	float ka0 = texture(knit_a, vec2(z, p.y) * KS).r * rw.x + texture(knit_a, vec2(p.x, z) * KS).r * rw.y
			+ texture(knit_a, p * KS).r * rw.z;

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
			logo_a(p, vec2(0.078, 1.350), vec2(0.072, 0.018), 1.0), step(0.5, front));
	la *= (1.0 - strap) * (1.0 - zip);
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(lum), col, sat);

	// jersey mat, mousse des alvéoles plus lisse et un peu plus satinée
	float jersey = 1.0 - 0.75 * hz;
	float rough = mix(0.60, 0.86, jersey);
	col *= 1.0 + (ka0 - 0.5) * 0.62 * jersey;
	col *= 0.90 + 0.20 * vnoise(p * 55.0 + z * 20.0);
	col *= (1.0 - 0.42 * hgap) * (1.0 - 0.28 * sm.y) * (1.0 - 0.5 * sm.x);
	// surpiqûres ton sur ton : fil plus clair sur un gilet foncé, plus foncé sur un gilet clair
	float ef = 1.0 - smoothstep(0.0004, 0.0009, abs(e - 0.0078));
	ef *= smoothstep(0.12, 0.2, abs(fract((p.x + p.y + z) / 0.0042) - 0.5));
	float thread = max(sm.z, ef) * (1.0 - smoothstep(0.0009, 0.0026, aa));
	vec3 tcol = mix(col * 1.5 + 0.10, col * 0.45, smoothstep(0.12, 0.30, lum));
	col = mix(col, tcol, thread * 0.8);
	// logo imprimé : la maille transparaît
	la *= logo_col.a;
	col = mix(col, logo_col.rgb * (0.86 + 0.28 * ka0), la);
	rough = mix(rough, 0.6, la);

	// sangle tissée en chevrons
	vec2 wq = vec2(p.x / 0.0026 + abs(fract((p.y - sy) / 0.0117) - 0.5) * 3.0, p.y / 0.0013);
	float wfade = 1.0 - smoothstep(0.25, 0.8, max(fwidth(wq.x), fwidth(p.x) / 0.0026));
	float rib = cos(wq.x * 6.283) * wfade;
	vec3 scol = strap_col.rgb * (1.15 + 0.55 * rib);
	float sline = (1.0 - smoothstep(0.0004, 0.0009, abs(sd + 0.0028))) * smoothstep(0.12, 0.2, abs(fract(p.x / 0.0042) - 0.5));
	scol += vec3(0.07) * sline * (1.0 - smoothstep(0.0009, 0.0026, aa));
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
	// relief : panneaux, alvéoles, maille, tissage, bords des sangles et de la boucle
	vec3 up_v = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float hard = max(max(strap, buckle), max(zip, max(pull, bind)));
	vec3 gr = vec3(slope, 0.0) * (1.0 - max(max(strap, buckle), max(zip, pull)));
	gr += knit * 0.55 * jersey * (1.0 - 0.6 * la) * (1.0 - max(hard, anchor));
	gr += knit * 0.35 * bind;
	gr.x += 0.45 * sin(wq.x * 6.283) * wfade * strap * (1.0 - buckle);
	float sedge = (1.0 - smoothstep(0.0, 0.0025, abs(sd))) * strap * straps;
	gr.y -= sedge * 0.6 * ((p.y - sy) > 0.0 ? 1.0 : -1.0);
	float bedge = (1.0 - smoothstep(0.0, 0.003, abs(bk))) * buckle;
	gr.y -= bedge * 0.9 * ((p.y - sy) > 0.0 ? 1.0 : -1.0);
	gr *= relief;
	// gradients de x, y, z de repos sur la surface vue (dérivées d'écran) : valables sur un corps en mouvement
	vec3 vx = dFdx(VERTEX);
	vec3 vy = dFdy(VERTEX);
	vec3 r1 = cross(vy, NORMAL);
	vec3 r2 = cross(NORMAL, vx);
	float det = dot(vx, r1);
	vec3 rp = vec3(p, z);
	vec3 bump = r1 * dot(gr, dFdx(rp)) + r2 * dot(gr, dFdy(rp));
	if (abs(det) > 1e-14) {
		bump /= det;
		NORMAL = normalize(NORMAL - bump / max(1.0, length(bump)));
	}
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
