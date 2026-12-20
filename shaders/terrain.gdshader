shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"

// Côte bretonne : sable clair ridé, sable mouillé, galets en haut de plage, granit, falaises
// feuilletées, roche à varech, lande (terre caillouteuse, herbe rase, bruyère, ajoncs).
// Les textures PBR (assets/textures/<emplacement>) sont légèrement ramenées vers la palette.

// Palette « côte d'Albâtre » (remi, 11 déc.) : craie blanc cassé tirant sur le vert-gris,
// herbe rase olive terne, éboulis et pied de falaise sombres couverts d'algues, galets gris.
uniform vec3 sand_col : source_color = vec3(0.66, 0.64, 0.58);
uniform vec3 wet_col : source_color = vec3(0.38, 0.39, 0.36);
uniform vec3 rock_col : source_color = vec3(0.42, 0.44, 0.41);
uniform vec3 rock_col2 : source_color = vec3(0.52, 0.54, 0.5);
uniform vec3 lichen_col : source_color = vec3(0.55, 0.54, 0.4);
uniform vec3 weed_col : source_color = vec3(0.1, 0.12, 0.08);
uniform vec3 grass_col : source_color = vec3(0.33, 0.4, 0.24);   // herbe rase olive terne
uniform vec3 heath_col : source_color = vec3(0.36, 0.36, 0.32);
uniform vec3 gorse_col : source_color = vec3(0.42, 0.43, 0.32);
uniform vec3 bracken_col : source_color = vec3(0.42, 0.41, 0.3);   // herbe sèche, kaki
uniform vec3 chalk_col : source_color = vec3(0.8, 0.82, 0.8);    // craie, blanc cassé froid
uniform vec3 chalk_dark : source_color = vec3(0.56, 0.59, 0.57);    // craie grise, ombrée
uniform vec3 moss_col : source_color = vec3(0.3, 0.35, 0.26);     // coulures vertes sur la paroi
uniform vec3 talus_col : source_color = vec3(0.2, 0.22, 0.18);    // éboulis et pied de falaise
uniform float veg_grey = 0.22;   // 0 = couleurs franches, 1 = gris
uniform float grade = 0.6;   // 0 = couleurs des photos, 1 = palette pure

// perfs : sous cette hauteur (m), le fond reste sous plus de 2,5 m d'eau même au creux des plus
// grosses vagues (réglé par Ocean.update_waves) : l'eau ne laisse rien voir, couleur de base seule
uniform float deep_cut = -1000.0;
uniform bool use_sand = false;
uniform bool use_wet = false;
uniform bool use_rock = false;
uniform bool use_cliff = false;
uniform bool use_weed = false;
uniform bool use_soil = false;
uniform bool use_gravel = false;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_wet : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cliff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_weed : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_sand : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_wet : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_rock : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_cliff : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_soil : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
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
// Ramène une photo vers la teinte voulue en gardant ses détails.
vec3 grade_to(vec3 tex, vec3 target) {
	float l = dot(tex, vec3(0.299, 0.587, 0.114));
	vec3 tinted = target * clamp(l / 0.42, 0.3, 1.9);
	return mix(tex, tinted, grade);
}
// Deux échelles mélangées par un bruit : casse la répétition vue de loin.
vec3 tex2(sampler2D t, vec2 uv, float m) {
	return mix(texture(t, uv).rgb, texture(t, uv * 0.29 + 0.37).rgb, m);
}
vec2 nrm2(sampler2D t, vec2 uv, float m) {
	return mix(texture(t, uv).xy, texture(t, uv * 0.29 + 0.37).xy, m) * 2.0 - 1.0;
}
// Triplanaire à deux échelles (la seconde tournée et décalée) mélangées par m : anti-répétition.
vec3 tri1(sampler2D t, vec3 p, vec3 bw, float s) {
	return texture(t, p.zy * s).rgb * bw.x + texture(t, p.xz * s).rgb * bw.y + texture(t, p.xy * s).rgb * bw.z;
}
vec3 tri_tex(sampler2D t, vec3 p, vec3 bw, float s, float m) {
	vec3 a = tri1(t, p, bw, s);
	vec3 q = vec3(p.z * 0.8 - p.x * 0.6, p.y * 1.07, p.x * 0.8 + p.z * 0.6);
	vec3 b = tri1(t, q + 17.3, bw, s * 0.37);
	return mix(a, b, m);
}
vec2 nrm_tri(sampler2D t, vec3 p, vec3 bw, float s) {
	vec2 a = texture(t, p.zy * s).xy * bw.x + texture(t, p.xz * s).xy * bw.y + texture(t, p.xy * s).xy * bw.z;
	return a * 2.0 - 1.0;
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
	if (wp.y < deep_cut && CAMERA_POSITION_WORLD.y > 0.5) {
		ALBEDO = wet_col * 0.35;
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	} else {
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float n = fbm(wp.xz * 0.06);
	float n2 = fbm(wp.xz * 0.55 + 3.1);
	float mixn = smoothstep(0.35, 0.65, fbm(wp.xz * 0.012 + 11.0));
	float h = wp.y;
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(60.0, 260.0, dist);

	float rock = clamp(COLOR.r * smoothstep(0.12, 0.3, slope + (n - 0.5) * 0.25) + smoothstep(0.42, 0.62, slope + (n - 0.5) * 0.2), 0.0, 1.0);
	// zones rocheuses (COLOR.r) : roche jusqu'à ~4 m même à plat (platiers, têtes de récif, aiguilles)
	rock = max(rock, COLOR.r * (1.0 - smoothstep(3.0, 5.0, h + (n - 0.5) * 2.0)));
	float cliff = smoothstep(0.5, 0.75, slope) * rock;
	float sand_zone = 1.0 - smoothstep(3.2, 5.0, h + (n - 0.5) * 2.5);
	float wet = 1.0 - smoothstep(0.1, 1.5, h + (n2 - 0.5) * 0.35);
	// bande la plus mouillée au ras de l'eau : sable sombre et brillant
	float soak = 1.0 - smoothstep(-0.1, 0.6, h + (n2 - 0.5) * 0.2);
	// cordon de galets en haut de plage, plus marqué vers les rochers
	float gravel = smoothstep(1.7, 2.3, h + (n2 - 0.5) * 0.6) * (1.0 - smoothstep(2.8, 3.6, h + (n - 0.5))) * sand_zone * (0.45 + 0.55 * COLOR.r);

	vec2 nd = vec2(0.0);   // perturbation de normale (plan xz)
	vec2 uv = wp.xz;

	// sable sec, mouillé, galets
	vec3 sand = sand_col * (0.92 + 0.16 * n2);
	if (use_sand) {
		sand = grade_to(tex2(tex_sand, uv * 0.35, mixn), sand_col);
		nd += nrm2(nrm_sand, uv * 0.35, mixn) * (1.0 - wet) * sand_zone * 0.7;
	}
	vec3 wetc = wet_col * (0.9 + 0.2 * sin(wp.x * 2.1 + n * 9.0));
	if (use_wet) {
		wetc = grade_to(tex2(tex_wet, uv * 0.3, mixn), wet_col);
		nd += nrm2(nrm_wet, uv * 0.3, mixn) * wet * sand_zone * 0.5;
	}
	sand = mix(sand, wetc, wet);
	sand = mix(sand, sand * vec3(0.62, 0.62, 0.64), soak);
	// petites ondulations et rigoles de sable plus contrastées sur l'estran
	sand *= 0.9 + 0.2 * smoothstep(0.3, 0.7, vnoise(vec2(wp.x * 0.35 + n * 4.0, wp.z * 1.6)));
	if (use_gravel) {
		vec3 gv = grade_to(tex2(tex_gravel, uv * 0.5, mixn), mix(rock_col, sand_col, 0.4));
		sand = mix(sand, gv, gravel);
		nd += nrm2(nrm_gravel, uv * 0.5, mixn) * gravel;
	}

	// lande : terre caillouteuse sous l'herbe rase, bruyère, ajoncs
	// perfs : sur la plage et le fond (sand_zone = 1), la lande pèse 0 : on ne la calcule pas
	vec3 veg = vec3(0.0);
	if (sand_zone < 1.0) {
	veg = mix(grass_col, heath_col, smoothstep(0.52, 0.68, n));
	// plaques gris-vert (herbe battue par les embruns) et fougère brune
	veg = mix(veg, vec3(0.4, 0.43, 0.38), smoothstep(0.45, 0.7, fbm(wp.xz * 0.018 + 41.0)) * 0.5);
	veg = mix(veg, bracken_col, smoothstep(0.66, 0.76, fbm(wp.xz * 0.03 + 29.0)) * 0.55);
	veg = mix(veg, gorse_col, smoothstep(0.68, 0.8, fbm(wp.xz * 0.04 + 7.0)) * 0.6);
	veg *= 0.84 + 0.28 * n2;
	// grandes plaques claires/sombres et herbe sèche ocre : la lande n'est plus un aplat
	float pat = fbm(wp.xz * 0.007 + 55.0);
	veg *= 0.72 + 0.6 * smoothstep(0.25, 0.75, pat);
	veg = mix(veg, vec3(0.46, 0.45, 0.36), smoothstep(0.58, 0.72, fbm(wp.xz * 0.011 + 91.0)) * 0.4);
	veg *= 0.86 + 0.28 * fbm(wp.xz * 0.12 + 61.0);
	// creux et pentes des collines plus sombres (occlusion à bon marché)
	veg *= 1.0 - 0.3 * smoothstep(0.08, 0.35, slope);
	// lande côtière délavée : désaturée vers le gris
	veg = mix(veg, vec3(dot(veg, vec3(0.3, 0.55, 0.15))), veg_grey);
	if (use_soil) {
		vec3 soil = grade_to(tex2(tex_soil, uv * 0.25, mixn), mix(heath_col, rock_col, 0.5));
		float bare = smoothstep(0.55, 0.75, fbm(wp.xz * 0.08 + 2.0)) * 0.7 + slope * 0.8;
		veg = mix(veg * (0.85 + 0.3 * dot(soil, vec3(0.33))), soil, clamp(bare, 0.0, 1.0));
		nd += nrm2(nrm_soil, uv * 0.25, mixn) * (1.0 - sand_zone) * 0.6;
	}
	// lande plus contrastée
	float vl = dot(veg, vec3(0.3, 0.55, 0.15));
	veg = max(vec3(0.0), vl + (veg - vl) * 1.0) * pow(max(vl, 0.001) / 0.3, 0.35);
	}
	vec3 ground = mix(veg, sand, sand_zone);

	// Granit et schiste en triplanaire. Coordonnées « de paroi » (le long de la côte, hauteur)
	// pour que les bruits varient aussi sur les faces verticales, au lieu de traînées.
	vec2 pw = vec2(wp.x + wp.z * 0.7, wp.y);
	// perfs : sans roche ici (rock = 0), roche, parois, lichens et varech pèsent 0 : sautés
	vec3 rk = vec3(0.0);
	float bump_h = 0.0;
	float weed = 0.0;
	if (rock > 0.0) {
	vec3 bw = pow(abs(wn), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	float macro = fbm(pw * vec2(0.014, 0.03) + wp.z * 0.006 + 21.0);          // grandes plages de teinte
	float m3 = fbm(pw * 0.05 + 5.0);                               // échelle des blocs
	float m4 = fbm(pw * 0.4 + 9.0);                                // détail
	float mixw = smoothstep(0.3, 0.7, fbm(pw * 0.02 + 13.0));      // échelle de texture A/B
	rk = mix(rock_col, rock_col2, smoothstep(0.35, 0.65, n)) * (0.75 + 0.45 * n2);
	if (use_rock) {
		vec3 tr = tri_tex(tex_rock, wp, bw, 0.12, mixw);
		rk = grade_to(tr, mix(rock_col, rock_col2, n));
		nd += nrm2(nrm_rock, wp.xz * 0.12, mixn) * rock * (1.0 - cliff) * 0.8;
	}
	// parois : schiste (Rock022) et granit (Rock030) mêlés par un bruit macro, deux échelles
	// craie : plages claires et grises mêlées, voile vert-gris (mousses, embruns) par endroits
	vec3 face_tint = mix(chalk_dark, chalk_col, smoothstep(0.28, 0.62, macro));
	face_tint *= 0.84 + 0.3 * m3;
	face_tint = mix(face_tint, face_tint * vec3(0.9, 0.96, 0.9), smoothstep(0.5, 0.75, fbm(pw * 0.012 + 3.0)) * 0.6);
	vec3 face = face_tint;
	if (use_cliff) {
		vec3 tc = tri_tex(tex_cliff, wp, bw, 0.09, mixw);
		vec3 tg = use_rock ? tri_tex(tex_rock, wp * 0.8 + 3.0, bw, 0.09, 1.0 - mixw) : tc;
		vec3 t = mix(tc, tg, smoothstep(0.4, 0.6, macro));
		// la photo (roche brune) ne garde que son relief lumineux : teinte entièrement donnée par la craie
		float tl = dot(t, vec3(0.299, 0.587, 0.114));
		face = face_tint * clamp(mix(1.0, tl / 0.42, 0.7), 0.45, 1.45);
		nd += (nrm_tri(nrm_cliff, wp, bw, 0.09) * 0.9) * cliff;
	}
	// strates et fissures procédurales : lisibles de loin, sans géométrie en plus
	// roche naturelle : grandes plages claires/sombres, ravinement vertical, quelques fissures
	// irrégulières (pas de bandes horizontales plaquées)
	float strata_k = smoothstep(0.45, 0.75, slope);
	float patch = fbm(pw * vec2(0.008, 0.018) + 71.0);
	float erode = fbm(vec2(pw.x * 0.09, wp.y * 0.012) + 33.0);           // ravines verticales
	face *= mix(1.0, (0.68 + 0.6 * patch) * (0.8 + 0.4 * erode), strata_k);
	// couches à peine suggérées : nuance douce qui ondule, sans arête
	float sy = wp.y * mix(0.12, 0.3, fbm(vec2(pw.x * 0.004, 0.0) + 47.0)) + fbm(pw * vec2(0.01, 0.03) + 19.0) * 3.0;
	face *= mix(1.0, 0.94 + 0.12 * vnoise(vec2(pw.x * 0.01, sy)), strata_k);
	// lits de silex : fines lignes sombres irrégulières et interrompues (craie normande),
	// effacées quand elles deviennent plus fines qu'un pixel (pas de scintillement)
	float fy = wp.y * 0.85 + fbm(vec2(pw.x * 0.02, wp.y * 0.05) + 61.0) * 1.6;
	float fyw = fwidth(fy);
	float flint = (1.0 - smoothstep(0.03, 0.07 + fyw, 0.5 - abs(fract(fy) - 0.5))) * smoothstep(0.42, 0.62, vnoise(vec2(pw.x * 0.07, floor(fy) * 3.1)));
	face *= 1.0 - 0.22 * flint * strata_k * (1.0 - smoothstep(0.15, 0.5, fyw));
	float fx = pw.x * 0.05 + fbm(vec2(pw.x * 0.03, wp.y * 0.06) + 8.0) * 2.4;
	float cf = abs(fract(fx) - 0.5);
	float cfw = clamp(fwidth(fx) * 1.5, 0.002, 0.25);
	float crack = (1.0 - smoothstep(0.0, 0.04 + cfw, cf)) * smoothstep(0.5, 0.7, fbm(vec2(fx * 2.0, wp.y * 0.05)));
	float ao = 1.0 - 0.4 * crack - 0.25 * (1.0 - erode);
	face *= mix(1.0, ao, strata_k);
	// pied de paroi plus sombre (humidité, embruns), fond le raccord avec le sable
	face *= mix(0.62, 1.0, smoothstep(0.5, 5.0, h + (m3 - 0.5) * 2.0));
	// pied de falaise : éboulis sombres et vert-gris jusqu'à ~6 m
	face = mix(face, talus_col * (0.8 + 0.5 * m4), (1.0 - smoothstep(2.5, 7.0, h + (m3 - 0.5) * 4.0)) * 0.75);
	// relief pour la lumière : ravines et fissures
	bump_h = (erode * 1.2 - crack * 0.8) * strata_k * cliff;
	// traînées d'eau sombres le long des parois
	float streak = smoothstep(0.55, 0.8, fbm(vec2(pw.x * 0.5, pw.y * 0.03) + 4.0)) * smoothstep(0.4, 0.7, 1.0 - wn.y);
	face = mix(face, face * moss_col / 0.55, streak * 0.75);   // coulures vert-gris sombres
	// plus de contraste sur les parois (les photos ramenées vers la palette étaient trop plates)
	float fl = dot(face, vec3(0.299, 0.587, 0.114));
	face = max(vec3(0.0), fl + (face - fl) * 1.0) * pow(max(fl, 0.001) / 0.4, 0.3);
	rk = mix(rk, face, cliff);
	// lichens : taches jaune-orangé et gris-vert, rares, sur la roche hors d'eau
	float lich_m = smoothstep(0.7, 0.76, fbm(pw * 0.45 + wp.z * 0.3 + 3.0)) * smoothstep(0.58, 0.68, fbm(pw * 0.06 + 31.0));
	vec3 lich = mix(lichen_col, vec3(0.62, 0.64, 0.46), step(0.5, m4));
	rk = mix(rk, lich * (0.8 + 0.3 * m4), lich_m * smoothstep(3.5, 6.0, h) * 0.3 * (1.0 - strata_k));
	// bande de lichen noir juste au-dessus de la zone de marnage, puis roche mouillée foncée
	float hb = h + (m3 - 0.5) * 1.4;
	float black_band = smoothstep(2.2, 3.2, hb) * (1.0 - smoothstep(4.5, 6.5, hb + (m4 - 0.5) * 1.5));
	rk = mix(rk, rk * vec3(0.3, 0.3, 0.28), black_band * 0.9 * rock);
	float wetr = 1.0 - smoothstep(1.0, 3.2, hb);
	rk = mix(rk, rk * vec3(0.4, 0.42, 0.38), wetr);
	// varech et algues brunes en bas, balanes claires piquetées entre les deux
	weed = (1.0 - smoothstep(-0.6, 1.3, h + (n2 - 0.5) + (m4 - 0.5) * 0.6)) * 0.92;
	vec3 wd = weed_col;
	if (use_weed) wd = grade_to(tex2(tex_weed, uv * 0.2, mixn), weed_col) * 0.8;
	float barn = smoothstep(0.62, 0.7, vnoise(pw * 6.0)) * smoothstep(0.3, 0.9, hb) * (1.0 - smoothstep(1.2, 1.8, hb));
	rk = mix(rk, vec3(0.55, 0.55, 0.51), barn * 0.12 * rock * smoothstep(0.3, 0.7, slope) * (1.0 - strata_k) * near);
	rk = mix(rk, wd, weed);
	}
	// chapeau d'herbe et de bruyère qui déborde de l'arête (COLOR.b, paroi 3D)
	float cap = 0.0;
	if (COLOR.b > 0.0) cap = clamp(COLOR.b * (0.7 + 0.6 * fbm(pw * 0.3 + 17.0)), 0.0, 1.0);
	float capm = smoothstep(0.45, 0.6, cap);
	rock = mix(rock, 0.0, capm);
	vec3 col = mix(ground, rk, rock);
	col = mix(col, veg * 0.9, capm * (1.0 - sand_zone));

	float under = 1.0 - smoothstep(-0.2, 0.15, h);
	if (caustics_on > 0.5 && under > 0.0) {
		float depth = max(-h, 0.0);
		float c = caustic(wp.xz * 0.9, time_s) * exp(-depth * 0.22) * under;
		col += vec3(0.75, 0.95, 0.9) * c * 0.45 * max(sun_dir.y, 0.0);
	}
	ALBEDO = col * cloud_light(wp.xz);   // ombre des nuages
	// relief des textures, atténué au loin (moins de scintillement)
	vec3 pn = normalize(wn + vec3(nd.x, 0.0, -nd.y) * 0.55 * (0.35 + 0.65 * near));
	// bosselage par dérivées d'écran (strates, fissures) : vaut aussi sur les faces verticales
	vec3 dpx = dFdx(wp);
	vec3 dpy = dFdy(wp);
	vec3 r1 = cross(dpy, pn);
	vec3 r2 = cross(pn, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 1e-7) {
		vec3 grad = (dFdx(bump_h) * r1 + dFdy(bump_h) * r2) / det;
		pn = normalize(pn - grad * 0.6);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(pn, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.94, mix(0.32, 0.12, soak), wet * sand_zone), mix(0.82, 0.4, weed), rock);
	SPECULAR = 0.4;
	}
}
