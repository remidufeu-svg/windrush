shader_type spatial;
render_mode cull_disabled;
// Coque du casque IMPACT procédural (impact_helmet.gd). UV = (azimut en radians, s du sommet au
// bord ; > 1 = lèvre), UV2 = (mètres par radian, abscisse le long du méridien en mètres).
// Aérations percées (discard) au fond d'une cuvette (croquis du 22 déc.), plastique PBR, peinture unie / bandes /
// bicolore, finitions brillant, satiné, mat, métallisé (paillettes) et carbone verni.

uniform vec4 base_col : source_color = vec4(0.86, 0.12, 0.08, 1.0);
uniform vec4 col2 : source_color = vec4(0.03, 0.03, 0.035, 1.0);
uniform int pattern = 0;            // 0 uni, 1 bande, 2 double bande, 3 bicolore
uniform float bicolor_s = 0.15;      // abscisse (m) où commence la seconde couleur
uniform float rough = 0.16;
uniform float coat = 1.0;
uniform float coat_rough = 0.04;
uniform float metal = 0.0;
uniform float flake = 0.0;
uniform float carbon = 0.0;
uniform float sat = 0.92;           // comme les persos (rider_skin suit_sat) : pas de couleur criarde
// repère du croquis : origine au sommet du crâne ; les aérations sont définies en cm dans ce repère
uniform vec3 org = vec3(0.0);
uniform vec3 logo_c = vec3(7.9, -6.3, 0.0);
uniform float logo_on = 1.0;
uniform sampler2D logo_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 logo_col : source_color = vec4(0.93, 0.93, 0.91, 1.0);
uniform vec4 logo_ink : source_color = vec4(0.05, 0.05, 0.06, 1.0);
// PBR : plastique usé (Plastic018B, CC0) : fines rayures et zones ternies
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_r : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wear_k = 1.0;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = (VERTEX - org) * 100.0;
	ln = NORMAL;
}

float sd_rb(vec2 q, vec2 b, float r) {
	vec2 d = abs(q) - b + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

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

const vec2 SLOT = vec2(1.7, 0.5);     // fente 3,4 x 1,0 (cm)
const vec2 DISH = vec2(2.45, 1.05);   // cuvette 4,9 x 2,1

// aération : q = position dans le plan de projection, c = centre, a = rotation. xy = distances
// (fente, cuvette), zw = gradient de la distance à la cuvette dans ce plan
vec4 vent(vec2 q, vec2 c, float a, out vec2 gs) {
	float ca = cos(a);
	float sa = sin(a);
	vec2 d = q - c;
	vec2 l = vec2(d.x * ca + d.y * sa, -d.x * sa + d.y * ca);
	float e = 0.03;
	float h = sd_rb(l, SLOT, 0.45);
	float f = sd_rb(l, DISH, 0.62);
	vec2 g = vec2(sd_rb(l + vec2(e, 0.0), DISH, 0.62) - sd_rb(l - vec2(e, 0.0), DISH, 0.62),
			sd_rb(l + vec2(0.0, e), DISH, 0.62) - sd_rb(l - vec2(0.0, e), DISH, 0.62)) / (2.0 * e);
	vec2 g2 = vec2(sd_rb(l + vec2(e, 0.0), SLOT, 0.45) - sd_rb(l - vec2(e, 0.0), SLOT, 0.45),
			sd_rb(l + vec2(0.0, e), SLOT, 0.45) - sd_rb(l - vec2(0.0, e), SLOT, 0.45)) / (2.0 * e);
	gs = vec2(g2.x * ca - g2.y * sa, g2.x * sa + g2.y * ca);
	return vec4(h, f, g.x * ca - g.y * sa, g.x * sa + g.y * ca);
}

vec3 tri_n(vec3 p, vec3 w, float k) {
	vec2 a = texture(tex_n, p.zy * k).xy * 2.0 - 1.0;
	vec2 b = texture(tex_n, p.xz * k).xy * 2.0 - 1.0;
	vec2 c = texture(tex_n, p.xy * k).xy * 2.0 - 1.0;
	return vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z;
}
float tri_r(vec3 p, vec3 w, float k) {
	return texture(tex_r, p.zy * k).r * w.x + texture(tex_r, p.xz * k).r * w.y + texture(tex_r, p.xy * k).r * w.z;
}

void fragment() {
	float az = UV.x;
	float s = UV.y;
	float mpr = UV2.x;
	float arc = UV2.y;
	float lip = step(1.005, s);
	float sx = lp.x < 0.0 ? -1.0 : 1.0;
	float ax = abs(lp.x);
	// 8 aérations : 2 devant, 2 dessus avant, 2 dessus arrière, 2 derrière
	vec4 d = vec4(9.0);
	vec2 gs = vec2(0.0);
	vec2 gt;
	bool on_top = lp.y > -4.5 && abs(lp.z + 1.2) < 9.5;
	if (on_top) {
		d = vent(vec2(ax, lp.z), vec2(4.2, 5.0), 0.349, gs);
		vec4 t = vent(vec2(ax, lp.z), vec2(4.2, -6.2), -0.349, gt);
		if (t.y < d.y) { d = t; gs = gt; }
	}
	vec4 d2 = lp.z > 3.8 ? vent(vec2(ax, lp.y), vec2(4.0, -5.5), -0.105, gt)
			: (lp.z < -6.2 ? vent(vec2(ax, lp.y), vec2(4.3, -7.0), 0.105, gt) : vec4(9.0));
	bool top_v = true;
	if (d2.y < d.y) { d = d2; gs = gt; top_v = false; }
	if (lip > 0.5) {
		d = vec4(9.0);
	}
	// ouverte vue de face (mousse derrière) ; de biais ou par l'intérieur elle reste noire,
	// sinon on voit le ciel entre la coque et la mousse
	bool hole = d.x < 0.0;
	if (hole && FRONT_FACING && dot(NORMAL, VIEW) > 0.45) {
		discard;
	}
	// cuvette emboutie : pente au bord extérieur, fond plat, arête arrondie autour de la fente
	float wall = smoothstep(0.03, -0.10, d.y) * (1.0 - smoothstep(-0.10, -0.42, d.y) * 1.0);
	wall = max(wall, 0.0) * step(d.y, 0.05);
	float slotk = 1.0 - smoothstep(0.0, 0.16, d.x);
	float dish = smoothstep(0.0, -0.30, d.y);
	vec2 g2 = d.zw * wall * -0.75 + gs * slotk * -0.9;
	vec3 tilt_o = top_v ? vec3(sx * g2.x, 0.0, g2.y) : vec3(sx * g2.x, g2.y, 0.0);
	float bevel = slotk;

	// peinture
	vec3 col = base_col.rgb;
	float xm = abs(az) * mpr;            // distance à la ligne médiane (m)
	float aa = fwidth(xm) + 1e-5;
	float m2 = 0.0;
	if (pattern == 1) {
		m2 = 1.0 - smoothstep(0.021 - aa, 0.021 + aa, min(xm, (PI - abs(az)) * mpr));
	} else if (pattern == 2) {
		float xb = min(xm, (PI - abs(az)) * mpr);
		m2 = smoothstep(0.009 - aa, 0.009 + aa, xb) * (1.0 - smoothstep(0.027 - aa, 0.027 + aa, xb));
	} else if (pattern == 3) {
		float as = fwidth(arc) + 1e-5;
		m2 = smoothstep(bicolor_s - as, bicolor_s + as, arc);
	}
	m2 *= 1.0 - lip * float(pattern != 3);
	col = mix(col, col2.rgb, m2);
	// pastille ronde du jeu, côté gauche du rider
	float la = 0.0;
	vec3 nrm_o = normalize(ln);
	if (sx > 0.0 && lp.z > 0.0 && logo_on > 0.5 && lip < 0.5) {
		vec3 tu = normalize(vec3(ln.z, 0.0, -ln.x));
		// centre de la pastille : position (x, y) du croquis, z lu sur la surface
		vec3 dc = vec3(lp.x - logo_c.x, lp.y - logo_c.y, 0.0);
		vec2 lq = vec2(dc.x / max(tu.x, 0.2), -dc.y / max(sqrt(1.0 - ln.y * ln.y), 0.2)) / 2.3 + 0.5;
		if (lq.x > 0.0 && lq.x < 1.0 && lq.y > 0.0 && lq.y < 1.0) {
			vec4 lt = texture(logo_tex, lq);
			la = lt.a;
			col = mix(col, mix(logo_ink.rgb, logo_col.rgb, lt.r), la);
		}
	}
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(lum), col, sat);

	// carbone : sergé 2x2, mèches de 2,2 mm, reflet qui change avec le sens des fibres
	vec2 cw = vec2(az * mpr, arc) / 0.0022;
	float cfade = 1.0 - smoothstep(0.25, 0.9, length(fwidth(cw)));
	vec2 ci = floor(cw);
	float warp = step(2.0, mod(ci.x + ci.y, 4.0));
	vec2 cf = fract(cw) - 0.5;
	float along = mix(cf.x, cf.y, warp);
	vec3 carb = vec3(0.012) + vec3(0.03) * warp + 0.018 * cos(along * 6.283);
	carb = mix(vec3(0.022), carb, cfade);
	col = mix(col, carb * (0.6 + 0.9 * lum + 0.4), carbon * (1.0 - la));
	vec2 ctilt = mix(vec2(cf.x, 0.0), vec2(0.0, cf.y), warp) * 0.5 * carbon * cfade;

	// paillettes de la peinture métallisée (s'effacent avec la distance)
	vec2 fk = vec2(az * mpr, arc) * 5200.0;
	float ffade = 1.0 - smoothstep(0.3, 1.2, length(fwidth(fk)));
	float fl = hash(floor(fk));
	vec2 ftilt = (vec2(hash(floor(fk) + 7.3), hash(floor(fk) + 3.1)) - 0.5) * 0.5 * flake * ffade * step(0.55, fl);

	// PBR : rayures fines et usure du plastique (triplanaire, motif de 22 cm)
	vec3 w = pow(abs(nrm_o), vec3(4.0));
	w /= w.x + w.y + w.z;
	float wr = tri_r(lp, w, 0.045);
	vec3 pn = tri_n(lp, w, 0.045);
	float matk = clamp((rough - 0.12) * 3.0, 0.0, 1.0);     // finitions mates : grain plus visible
	float occ = 1.0 - 0.62 * bevel - 0.20 * dish - 0.25 * wall;
	// dessous de la lèvre : dans l'ombre du casque
	occ *= 1.0 - 0.45 * smoothstep(1.03, 1.06, s);
	ALBEDO = col * (0.97 + 0.06 * (wr - 0.5) * wear_k) * mix(occ, 1.0, 0.25);
	METALLIC = metal * (1.0 - la);
	ROUGHNESS = clamp(rough + (0.10 + 0.14 * matk) * (wr - 0.45) * wear_k + 0.25 * bevel + 0.10 * la, 0.05, 1.0);
	SPECULAR = 0.5;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = clamp(coat_rough + 0.10 * max(wr - 0.55, 0.0) * wear_k, 0.02, 1.0);
	AO = occ;
	vec3 tn = tilt_o + pn * (0.10 + 0.25 * matk) * wear_k;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(tn, 0.0)).xyz
			+ TANGENT * (ftilt.x + ctilt.x) + BINORMAL * (ftilt.y + ctilt.y));
	// arête vue de derrière sa normale : sans ça le reflet rasant vire au blanc
	float ndv_e = dot(NORMAL, VIEW);
	if (ndv_e < 0.12) {
		CLEARCOAT *= smoothstep(-0.25, 0.12, ndv_e);
		SPECULAR *= smoothstep(-0.25, 0.12, ndv_e);
		NORMAL = normalize(NORMAL + VIEW * (0.12 - ndv_e));
	}
	// intérieur de la coque : plastique noir mat (pas de jour entre la coque et la mousse)
	if (!FRONT_FACING || hole) {
		ALBEDO = vec3(0.012);
		METALLIC = 0.0;
		ROUGHNESS = 0.9;
		SPECULAR = 0.1;
		CLEARCOAT = 0.0;
		AO = 0.2;
	}
}
