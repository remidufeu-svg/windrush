shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"

// Map DAKALA : désert côtier. Sable clair et chaud ridé par le vent, grande dune blanche,
// fond du lagon en sable blanc (l'eau paraît turquoise), herbiers et estran d'algues vertes
// par plaques, végétation rase, reg caillouteux, mesas en strates crème, ocre et rosées.
// COLOR : r = mesa (roche), g = bruit, b = vert (algues / végétation), a = dune blanche.

uniform vec3 sand_col : source_color = vec3(0.86, 0.75, 0.58);     // sable sec, chaud
uniform vec3 beach_col : source_color = vec3(0.9, 0.82, 0.66);     // plage claire
uniform vec3 wet_col : source_color = vec3(0.66, 0.57, 0.44);        // sable mouillé
uniform vec3 floor_col : source_color = vec3(0.93, 0.89, 0.78);    // fond du lagon, sable blanc
uniform vec3 dune_col : source_color = vec3(0.94, 0.86, 0.71);     // dune blanche
uniform vec3 reg_col : source_color = vec3(0.76, 0.62, 0.48);      // reg (désert caillouteux)
uniform vec3 algae_col : source_color = vec3(0.2, 0.3, 0.1);       // algues vertes de l'estran
uniform vec3 algae_dark : source_color = vec3(0.12, 0.17, 0.08);   // herbier sombre
uniform vec3 shrub_col : source_color = vec3(0.36, 0.4, 0.24);     // végétation rase
uniform vec3 strata_a : source_color = vec3(0.86, 0.79, 0.66);     // grès crème
uniform vec3 strata_b : source_color = vec3(0.79, 0.67, 0.53);      // grès sable
uniform vec3 strata_c : source_color = vec3(0.74, 0.6, 0.46);      // ocre doux
uniform vec3 top_col : source_color = vec3(0.7, 0.6, 0.48);       // dessus des mesas
uniform float grade = 0.7;

uniform bool use_sand = false;
uniform bool use_wet = false;
uniform bool use_rock = false;
uniform bool use_cliff = false;
uniform bool use_soil = false;
uniform bool use_gravel = false;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_wet : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cliff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_sand : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_cliff : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_gravel : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float time_s = 0.0;
uniform float caustics_on = 1.0;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return s;
}
vec3 grade_to(vec3 tex, vec3 target) {
	float l = dot(tex, vec3(0.299, 0.587, 0.114));
	vec3 tinted = target * clamp(l / 0.42, 0.45, 1.6);
	return mix(tex, tinted, grade);
}
vec3 tex2(sampler2D t, vec2 uv, float m) {
	return mix(texture(t, uv).rgb, texture(t, uv * 0.29 + 0.37).rgb, m);
}
vec2 nrm2(sampler2D t, vec2 uv, float m) {
	return mix(texture(t, uv).xy, texture(t, uv * 0.29 + 0.37).xy, m) * 2.0 - 1.0;
}
vec3 tri1(sampler2D t, vec3 p, vec3 bw, float s) {
	return texture(t, p.zy * s).rgb * bw.x + texture(t, p.xz * s).rgb * bw.y + texture(t, p.xy * s).rgb * bw.z;
}
float caustic(vec2 p, float t) {
	float c = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 q = p * (0.55 + float(k) * 0.37) + vec2(t * 0.21, -t * 0.17) * (float(k) * 2.0 - 1.0);
		vec2 i = floor(q);
		vec2 f = fract(q);
		float m = 1.0;
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash(i + g), hash(i + g + 7.3));
			o = 0.5 + 0.45 * sin(t * 0.9 + 6.2831 * o);
			m = min(m, length(g + o - f));
		}
		c += pow(1.0 - smoothstep(0.0, 0.55, m), 3.0);
	}
	return c * 0.5;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float h = wp.y;
	float n = fbm(wp.xz * 0.05);
	float n2 = fbm(wp.xz * 0.5 + 3.1);
	float macro = fbm(wp.xz * 0.006 + 11.0);
	float mixn = smoothstep(0.35, 0.65, fbm(wp.xz * 0.012 + 7.0));
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(60.0, 300.0, dist);
	vec2 uv = wp.xz;
	vec2 nd = vec2(0.0);

	float mesa = COLOR.r;
	float green = COLOR.b;
	float dune = COLOR.a;

	// --- sable : sec et chaud en haut, clair sur la plage, blanc au fond du lagon
	// perfs : sous -0,9 m le sol est entièrement remplacé par le fond du lagon (under = 1) :
	// couleurs du sable, du reg et du sable mouillé inutiles (sauf sur une mesa, qui reprend sand)
	bool dry_needed = h > -0.9 || mesa > 0.2;
	vec3 sand = sand_col * (0.9 + 0.2 * n2);
	if (use_sand) {
		if (dry_needed) sand = grade_to(tex2(tex_sand, uv * 0.3, mixn), sand_col);
		nd += nrm2(nrm_sand, uv * 0.3, mixn) * 0.6;
	}
	float beach = 1.0 - smoothstep(1.5, 4.5, h + (n - 0.5) * 2.0);
	if (dry_needed) {
	// grandes plaques plus rosées ou plus pâles (le désert n'est pas un aplat)
	sand *= mix(vec3(1.0), vec3(1.04, 0.97, 0.92), smoothstep(0.4, 0.7, macro));
	sand *= 0.9 + 0.18 * fbm(wp.xz * 0.02 + 41.0);
	sand = mix(sand, beach_col * (0.94 + 0.12 * n2), beach * 0.7);
	// rides de vent : fines lignes régulières qui ondulent
	float rip = sin(dot(wp.xz, vec2(0.92, 0.38)) * 2.2 + fbm(wp.xz * 0.08) * 7.0);
	sand *= 1.0 + 0.05 * rip * near * (1.0 - beach * 0.5);
	}

	// --- reg : désert caillouteux, plus haut que la plage
	vec3 reg = reg_col * (0.86 + 0.28 * n2);
	if (use_gravel && h > 1.0) {
		reg = grade_to(tex2(tex_gravel, uv * 0.35, mixn), reg_col);
		nd += nrm2(nrm_gravel, uv * 0.35, mixn) * 0.5 * smoothstep(4.0, 7.0, h);
	}
	float regk = smoothstep(4.0, 8.0, h + (n - 0.5) * 6.0);
	if (regk > 0.0) regk *= smoothstep(0.35, 0.6, fbm(wp.xz * 0.009 + 5.0) + slope);
	vec3 ground = mix(sand, reg, regk * (1.0 - dune));
	// petits buissons sombres épars sur le désert
	float bush = smoothstep(0.78, 0.86, vnoise(wp.xz * 0.45 + 13.0)) * smoothstep(3.5, 6.0, h) * (1.0 - dune) * (1.0 - mesa);
	ground = mix(ground, vec3(0.3, 0.29, 0.2), bush * 0.7);

	// --- sable mouillé et fond du lagon
	// bande mouillée étroite (lagon sans marée ni vagues : 0,4 m au-dessus de l'eau au plus)
	float wet = 1.0 - smoothstep(0.03, 0.45, h + (n2 - 0.5) * 0.12);
	vec3 wetc = wet_col * (0.9 + 0.2 * n2);
	if (use_wet && dry_needed) wetc = grade_to(tex2(tex_wet, uv * 0.3, mixn), wet_col);
	ground = mix(ground, wetc, wet * (1.0 - smoothstep(-0.5, -1.4, h)));
	// sous l'eau : sable blanc, lumineux (l'eau turquoise vient de là)
	float under = 1.0 - smoothstep(-0.9, -0.2, h);
	vec3 floorc = floor_col * (0.94 + 0.1 * n);   // aplat doux, sans bandes ni grain
	ground = mix(ground, floorc, under);

	// --- dune blanche : sable très clair, rides marquées, arête vive
	if (dune > 0.1) {
	vec3 dn = dune_col * (0.95 + 0.08 * n2);
	float drip = sin(dot(wp.xz, vec2(0.3, 0.95)) * 3.1 + fbm(wp.xz * 0.05) * 9.0);
	dn *= 1.0 + 0.05 * drip * near;
	// rides en relief (normale) : la lumière rasante les dessine sur toute la dune
	float dnear = 1.0 - smoothstep(80.0, 600.0, dist);
	nd += vec2(0.3, 0.95) * cos(dot(wp.xz, vec2(0.3, 0.95)) * 3.1 + fbm(wp.xz * 0.05) * 9.0) * 0.22 * dnear * smoothstep(0.1, 0.6, dune);
	// grandes ondulations de la face au vent
	dn *= 0.93 + 0.1 * fbm(vec2(wp.x * 0.012, wp.z * 0.035) + 9.0);
	// 19 déc. (remi : dune pas assez texturée) : plusieurs échelles de détail. Grandes plaques
	// ocre / pâles, crêtes de vent en éventail, grain fin et rides secondaires croisées
	float dpa = fbm(wp.xz * 0.0045 + 23.0);
	dn *= mix(vec3(1.0), vec3(1.06, 0.97, 0.87), smoothstep(0.35, 0.65, dpa));
	dn *= 0.9 + 0.2 * fbm(wp.xz * 0.11 + 5.0);
	float crest = abs(sin(dot(wp.xz, vec2(0.12, 0.99)) * 0.55 + fbm(wp.xz * 0.02) * 6.0));
	dn *= 0.94 + 0.1 * smoothstep(0.0, 0.9, crest);
	dn *= 0.95 + 0.1 * n2;
	if (use_sand) dn *= 0.82 + 0.36 * dot(texture(tex_sand, wp.xz * 0.9).rgb, vec3(0.333));
	// rides fines croisées et grain, en relief sur la normale (près de la caméra seulement)
	float dnear2 = 1.0 - smoothstep(40.0, 260.0, dist);
	nd += vec2(0.95, -0.3) * cos(dot(wp.xz, vec2(0.95, -0.3)) * 9.0 + fbm(wp.xz * 0.3) * 5.0) * 0.1 * dnear2 * smoothstep(0.1, 0.6, dune);
	nd += (vec2(fbm(wp.xz * 2.3), fbm(wp.xz * 2.3 + 8.7)) - 0.5) * 0.35 * dnear2 * smoothstep(0.1, 0.6, dune);
	ground = mix(ground, dn, smoothstep(0.1, 0.6, dune));
	}

	// --- vert : algues sous l'eau et sur l'estran, végétation rase à terre
	// herbiers en traînées allongées par le courant (pas des taches rondes)
	vec2 sw = vec2(wp.x * 0.025 + fbm(wp.xz * 0.015) * 5.0, wp.z * 0.09);
	float patchg = smoothstep(0.4, 0.6, fbm(sw + 31.0));
	float clump = smoothstep(0.45, 0.7, fbm(wp.xz * 0.35 + 17.0));
	vec3 alg = mix(algae_dark, algae_col, smoothstep(0.3, 0.75, fbm(wp.xz * 0.12 + 2.0)));
	alg *= 0.85 + 0.3 * n2;
	vec3 shr = mix(shrub_col, shrub_col * vec3(0.8, 0.85, 0.7), n2) ;
	float wetzone = 1.0 - smoothstep(0.2, 0.9, h);
	vec3 greenc = mix(mix(ground, shr, clump), alg, wetzone);
	// bords déchiquetés : le masque par sommet (8,5 m) est cassé par un bruit fin
	float gr = green + (fbm(wp.xz * 0.11 + 5.0) - 0.5) * 0.55;
	float gk = smoothstep(0.2, 0.55, gr) * mix(patchg, 1.0, smoothstep(0.65, 0.95, gr));
	ground = mix(ground, greenc, gk * (1.0 - dune));

	// --- mesas et massif : grès usé. Calculé seulement sur la roche (branche).
	// Strates qui changent d'une zone à l'autre (épaisseur, teinte, pendage, failles qui les
	// décalent), relief des bancs dans la normale (chaque banc dur fait un petit rebord),
	// cannelures verticales d'érosion, fissures, coulées de vernis, sable piégé sur les replats,
	// texture de roche triplanaire à trois échelles.
	vec3 ndw = vec3(0.0);
	if (mesa > 0.2) {   // perfs : tout le bloc est pondéré par smoothstep(0.2, 0.6, mesa)
		vec3 bw = pow(abs(wn), vec3(6.0));
		bw /= (bw.x + bw.y + bw.z);
		// repères de la paroi : horizontale le long du mur, montante dans le plan du mur
		// coordonnée horizontale le long du mur : deux projections fixes (x et z) mêlées selon
		// l'orientation, pour qu'elle ne saute pas d'une facette à l'autre
		float wx = wn.x * wn.x / (wn.x * wn.x + wn.z * wn.z + 1e-4);
		float u_h = mix(wp.x, wp.z, smoothstep(0.3, 0.7, wx));
		vec3 t_up = normalize(vec3(0.0, 1.0, 0.0) - wn * wn.y + vec3(0.0, 1e-4, 0.0));
		// failles : blocs de ~250 m décalés verticalement les uns des autres
		vec2 fc = wp.xz * 0.004 + vec2(fbm(wp.xz * 0.01) * 0.6);
		float fault = floor(vnoise(floor(fc) + 3.3) * 5.0) * 4.5;
		// pendage : les couches penchent un peu, différemment selon la zone
		vec2 dip = vec2(vnoise(floor(fc) + 9.1), vnoise(floor(fc) + 17.7)) - 0.5;
		float yy = wp.y + fault + dot(wp.xz, dip) * 0.05 + (fbm(wp.xz * 0.0035 + 47.0) - 0.5) * 14.0 + (fbm(wp.xz * 0.03) - 0.5) * 1.2;
		// épaisseur des bancs : échelle qui change d'une zone à l'autre
		float sc = mix(0.7, 1.5, fbm(wp.xz * 0.0025 + 5.0));
		float ys = yy * sc;
		float L = 0.5 * vnoise(vec2(ys * 0.09, 1.7)) + 0.3 * vnoise(vec2(ys * 0.33, 5.1)) + 0.2 * vnoise(vec2(ys * 1.3, 9.3));
		float L2 = vnoise(vec2(ys * 0.05, 12.4));
		// palette qui dérive par grandes zones : plus rosée ici, plus grise ou plus jaune ailleurs
		float zr = fbm(wp.xz * 0.0018 + 71.0);
		vec3 pa = mix(strata_a, strata_a * vec3(1.02, 0.95, 0.9), smoothstep(0.4, 0.7, zr));
		vec3 pb = mix(strata_b, vec3(0.74, 0.66, 0.57), smoothstep(0.55, 0.8, zr));
		vec3 layer = mix(pa, pb, smoothstep(0.32, 0.68, L));
		layer = mix(layer, strata_c, smoothstep(0.45, 0.8, L2) * 0.75);
		layer *= 0.92 + 0.16 * smoothstep(0.2, 0.8, vnoise(vec2(ys * 0.21, 44.0)));
		// bancs durs : fins liserés plus clairs qui ressortent en relief
		float hb = smoothstep(0.86, 0.95, vnoise(vec2(ys * 0.7, 21.0)));
		layer *= 1.0 + 0.07 * hb;
		// relief des bancs : profil en marches dans la hauteur -> pente dans la normale
		float e = 0.12;
		float g0 = vnoise(vec2((ys - e) * 0.7, 21.0)) + 0.5 * vnoise(vec2((ys - e) * 2.1, 33.0));
		float g1 = vnoise(vec2((ys + e) * 0.7, 21.0)) + 0.5 * vnoise(vec2((ys + e) * 2.1, 33.0));
		float dg = (g1 - g0) / (2.0 * e);
		// cannelures verticales d'érosion (rigoles le long de la pente)
		float fl0 = fbm(vec2((u_h - 0.4) * 0.16, wp.y * 0.008));
		float fl1 = fbm(vec2((u_h + 0.4) * 0.16, wp.y * 0.008));
		float dfl = (fl1 - fl0) / 0.8;
		vec3 t_h = mix(vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), smoothstep(0.3, 0.7, wx));
		float flute = fbm(vec2(u_h * 0.16, wp.y * 0.008));
		vec3 face = layer;
		// creux des cannelures plus sombres, crêtes plus claires
		face *= 0.9 + 0.2 * smoothstep(0.3, 0.7, flute);
		if (use_cliff) {
			float ts = 0.07;
			vec3 tc = tri1(tex_cliff, wp, bw, ts);
			vec3 td = tri1(tex_cliff, wp, bw, ts * 3.7);
			float wd = 0.3 * mix(0.4, 1.0, near);
			float tl = dot(tc * 0.6 + td * wd, vec3(0.299, 0.587, 0.114)) / (0.6 + wd);
			face *= clamp(mix(1.0, tl / 0.42, 0.6), 0.7, 1.3);
			vec2 nx = texture(nrm_cliff, wp.zy * ts).xy * 2.0 - 1.0;
			vec2 ny = texture(nrm_cliff, wp.xz * ts).xy * 2.0 - 1.0;
			vec2 nz = texture(nrm_cliff, wp.xy * ts).xy * 2.0 - 1.0;
			vec2 mx = texture(nrm_cliff, wp.zy * ts * 3.7).xy * 2.0 - 1.0;
			vec2 mz = texture(nrm_cliff, wp.xy * ts * 3.7).xy * 2.0 - 1.0;
			nx += mx * 0.6 * near;
			nz += mz * 0.6 * near;
			ndw = vec3(0.0, nx.y, nx.x) * bw.x + vec3(ny.x, 0.0, ny.y) * bw.y + vec3(nz.x, nz.y, 0.0) * bw.z;
		}
		if (use_rock) {
			// second minéral en grandes plaques (roche plus grossière, moins litée)
			vec3 tr = tri1(tex_rock, wp, bw, 0.045);
			float rl = dot(tr, vec3(0.299, 0.587, 0.114));
			face *= mix(1.0, clamp(rl / 0.4, 0.7, 1.3), 0.5 * smoothstep(0.45, 0.7, fbm(wp.xz * 0.006 + 88.0)));
		}
		// fissures verticales fines, qui s'arrêtent sur les bancs
		float cr = abs(vnoise(vec2(u_h * 0.35, floor(ys * 0.12) + 0.5)) - 0.5);
		float crack = (1.0 - smoothstep(0.0, 0.025, cr)) * smoothstep(0.3, 0.6, vnoise(vec2(u_h * 0.05, ys * 0.05)));
		face *= 1.0 - 0.35 * crack * (0.4 + 0.6 * near);
		// vernis du désert : coulées sombres verticales sous les corniches
		float streak = smoothstep(0.55, 0.85, vnoise(vec2(u_h * 0.18, wp.y * 0.012 + 3.0))) * (0.6 + 0.4 * vnoise(vec2(u_h * 0.9, wp.y * 0.05)));
		face *= mix(vec3(1.0), vec3(0.8, 0.76, 0.74), streak * 0.7);
		// variation de teinte par grandes zones
		face *= 0.9 + 0.16 * fbm(wp.xz * 0.004 + 61.0);
		float cliffk = smoothstep(0.3, 0.5, slope + (n - 0.5) * 0.1);
		vec3 top = mix(top_col, strata_b, 0.35) * (0.88 + 0.22 * n2);
		if (use_gravel) top = grade_to(tex2(tex_gravel, uv * 0.3, mixn), mix(top_col, strata_b, 0.35));
		// sable piégé sur les replats et les rebords, par plaques
		float sandk = (1.0 - smoothstep(0.04, 0.16, slope)) * smoothstep(0.35, 0.6, fbm(wp.xz * 0.05 + 23.0) + 0.1 * n2);
		top = mix(top, sand * 1.02, sandk * 0.85);
		vec3 rock = mix(top, face, cliffk);
		// éboulis : talus au pied des parois, blocs clairs dans le sable
		float scree = smoothstep(0.1, 0.22, slope) * (1.0 - cliffk);
		vec3 screec = mix(mix(sand, layer, 0.55), strata_a, 0.15) * (0.86 + 0.26 * n2);
		if (use_gravel) screec = grade_to(tex2(tex_gravel, uv * 0.5, mixn), mix(sand_col, strata_a, 0.5));
		float blocks = smoothstep(0.62, 0.7, vnoise(wp.xz * 0.35 + 7.0));
		screec = mix(screec, layer * 0.82, blocks * 0.6);
		rock = mix(rock, screec, scree * 0.85);
		// creux sous les corniches légèrement assombris
		rock *= 1.0 - 0.1 * smoothstep(0.75, 0.95, slope);
		ndw *= cliffk * 0.7 + scree * 0.4;
		// relief procédural (bancs + cannelures) seulement sur les parois
		ndw += (-t_up * dg * 0.45 + t_h * dfl * 1.6 + t_h * (crack * 0.3)) * cliffk;
		ground = mix(ground, rock, smoothstep(0.2, 0.6, mesa));
	}

	vec3 col = ground;
	// occlusion à bon marché dans les creux et au pied des pentes
	col *= 1.0 - 0.18 * smoothstep(0.1, 0.4, slope) * (1.0 - mesa);

	float uw = 1.0 - smoothstep(-0.2, 0.15, h);
	if (caustics_on > 0.5 && uw > 0.0) {
		float depth = max(-h, 0.0);
		float c = caustic(wp.xz * 0.9, time_s) * exp(-depth * 0.16) * uw;
		col += vec3(0.8, 0.97, 0.92) * c * 0.5 * max(sun_dir.y, 0.0);
	}
	ALBEDO = col * cloud_light(wp.xz);   // ombre des nuages
	// arêtes vives sur la roche : normale à facettes (dérivées écran) mêlée à la normale lisse
	// des sommets sur les parois et les rebords, pour que les corniches ne paraissent pas arrondies
	float rk = smoothstep(0.2, 0.6, mesa);
	vec3 fnrm = normalize(cross(dFdy(wp), dFdx(wp)));
	if (dot(fnrm, wn) < 0.0) fnrm = -fnrm;
	float fk = rk * smoothstep(0.12, 0.35, 1.0 - fnrm.y) * 0.3;
	vec3 bn = normalize(mix(wn, fnrm, fk));
	vec3 pn = normalize(bn + (vec3(nd.x, 0.0, -nd.y) * 0.5 * (0.35 + 0.65 * near) + ndw * rk) * (1.0 - under));
	NORMAL = normalize((VIEW_MATRIX * vec4(pn, 0.0)).xyz);
	// lumière renvoyée par le sable chaud dans les parois à l'ombre (sinon le ciel les bleuit)
	EMISSION = col * vec3(1.0, 0.86, 0.66) * 0.07 * rk * smoothstep(0.3, 0.6, slope) * max(sun_dir.y, 0.0);
	ROUGHNESS = mix(0.92, 0.35, wet * (1.0 - under)) ;
	SPECULAR = mix(0.35, 0.2, smoothstep(0.2, 0.6, mesa));
}
