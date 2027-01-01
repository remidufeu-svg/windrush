shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"

// Map BRETAGNE : dérivé de terrain_porz, avec 4 paysages de roche (bio_tex : r granit rose, g Pen-Hir gris,
// b Raz ocre, a granit gris) et les falaises en volume (vol = 1 : COLOR r joint, g bloc, b occlusion). Textures du sol lues dans splat_tex :
// r = granit, g = galets, b = lande, a = sable. Le granit est celui des rochers et des murs
// (porz_common.gdshaderinc). Bocage (champs et talus) procédural sur les terres hautes.

#include "res://shaders/porz_common.gdshaderinc"
#include "res://shaders/porz_shore.gdshaderinc"
#include "res://shaders/bretagne_roche.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"

uniform sampler2D splat_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 splat_rect = vec4(-1736.0, -2296.0, 3472.0, 3632.0);

uniform vec3 sand_col : source_color = vec3(0.60, 0.55, 0.445);
uniform vec3 wet_col : source_color = vec3(0.40, 0.37, 0.31);
uniform vec3 floor_col : source_color = vec3(0.60, 0.58, 0.49);
uniform vec3 gal_col : source_color = vec3(0.52, 0.50, 0.47);
uniform vec3 lande_col : source_color = vec3(0.30, 0.34, 0.18);
uniform vec3 heather_col : source_color = vec3(0.36, 0.30, 0.29);
uniform vec3 gorse_col : source_color = vec3(0.19, 0.24, 0.13);
uniform vec3 bloom_col : source_color = vec3(0.64, 0.57, 0.27);
uniform vec3 field_a : source_color = vec3(0.33, 0.37, 0.21);
uniform vec3 field_b : source_color = vec3(0.42, 0.42, 0.26);
uniform vec3 hedge_col : source_color = vec3(0.16, 0.20, 0.11);
uniform vec3 algae_a : source_color = vec3(0.10, 0.085, 0.04);
uniform vec3 algae_b : source_color = vec3(0.05, 0.07, 0.045);
uniform vec3 soil_col : source_color = vec3(0.36, 0.31, 0.25);

uniform vec3 sec_col : source_color = vec3(0.48, 0.45, 0.27);     // herbe sèche, fétuque
uniform vec3 foug_col : source_color = vec3(0.30, 0.36, 0.15);    // fougères
uniform vec3 roux_col : source_color = vec3(0.45, 0.33, 0.19);    // fougères roussies
uniform vec3 arene_col : source_color = vec3(0.50, 0.41, 0.30);   // terre et arène à nu au bord de l'eau
uniform sampler2D cote_carte : filter_linear_mipmap, repeat_disable;
uniform sampler2D cote_detail : filter_linear_mipmap_anisotropic, repeat_enable;
// photos (tools/bretagne_matieres_tex.py) : r clarté, g teinte (vert -> paille, herbe -> caillou), b et a relief
uniform sampler2D herbe_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sol_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 paille_col : source_color = vec3(0.52, 0.47, 0.29);

uniform bool use_sand = false;
uniform bool use_gal = false;
uniform bool use_wet = false;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_sand : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_gal : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_gal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_wet : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D bio_tex : filter_linear_mipmap, repeat_disable;
uniform float vol = 0.0;
uniform vec3 roc_rose : source_color = vec3(0.75, 0.62, 0.55);
uniform vec3 roc_penhir : source_color = vec3(0.66, 0.64, 0.60);
uniform vec3 roc_raz : source_color = vec3(0.53, 0.465, 0.405);
uniform vec3 roc_gris : source_color = vec3(0.52, 0.51, 0.49);
uniform vec3 roc_beige : source_color = vec3(0.62, 0.55, 0.46);
// teintes du sable et de la lande par paysage (multiplicateurs, beige = 1)
uniform vec3 sab_rose = vec3(1.08, 1.00, 1.03);     // arène granitique claire, à peine rosée
uniform vec3 sab_penhir = vec3(1.10, 1.12, 1.18);   // sable coquillier clair
uniform vec3 sab_raz = vec3(0.92, 0.85, 0.76);      // beige soutenu
uniform vec3 sab_gris = vec3(0.76, 0.80, 0.88);     // gris ardoise
uniform vec3 lan_rose = vec3(0.86, 1.08, 0.72);     // fougères vertes
uniform vec3 lan_penhir = vec3(1.10, 1.08, 0.98);   // herbe rase claire
uniform vec3 lan_raz = vec3(1.04, 0.90, 0.80);      // bruyère
uniform vec3 lan_gris = vec3(0.82, 0.96, 1.06);     // lande gris-vert
uniform float time_s = 0.0;
// chemins et cours des hameaux (scripts/world/bretagne/hameaux.gd) : r proximité de l'axe, g sol foulé
uniform bool chem_on = false;
uniform sampler2D chem_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 chem_vue0 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 chem_vue1 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 chem_uv0 = vec4(0.0);
uniform vec4 chem_uv1 = vec4(0.0);
uniform float caustics_on = 1.0;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);
uniform float deep_cut = -1000.0;
// 22 déc. (remi : « je ne vois jamais le fond marin ») : sous cette hauteur l'eau est opaque (transparence
// < 0,2 %), le fond n'est plus dessiné du tout : pas de calcul d'éclairage ni d'ombre sur toute la mer.
// Réglé par Ocean.update_waves (-1000 = désactivé : caméra sous l'eau, houle géante).
uniform float deep_drop = -1000.0;

// relief des matières au sol (1 = ancien rendu)
uniform float sand_nk = 1.35;       // normal map du sable
uniform float gal_nk = 1.5;         // galets
uniform float lande_nk = 0.55;      // herbe rase / lande
uniform float ripple_k = 0.1;       // rides de vent sur le sable sec

varying vec3 wp;
varying vec3 wn;
varying vec4 vc;

float caustic(vec2 p, float t) {
	float c = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 q = p * (0.55 + float(k) * 0.37) + vec2(t * 0.21, -t * 0.17) * (float(k) * 2.0 - 1.0);
		vec2 i = floor(q);
		vec2 f = fract(q);
		float m = 1.0;
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(pz_hash(i + g), pz_hash(i + g + 7.3));
			o = 0.5 + 0.45 * sin(t * 0.9 + 6.2831 * o);
			m = min(m, length(g + o - f));
		}
		c += pow(1.0 - smoothstep(0.0, 0.55, m), 3.0);
	}
	return c * 0.5;
}

// Les collines du fond dépassent du cadre des cartes (splat_rect) : lu tel quel, le dernier pixel du bord s'y étirait
// en longues bandes droites. Au-delà du bord, la carte est relue en miroir : elle continue sans couture.
vec2 en_miroir(vec2 u) {
	return 1.0 - abs(1.0 - mod(u, 2.0));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vc = COLOR;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (wp.y < deep_drop && CAMERA_POSITION_WORLD.y > 0.5) {
		discard;
	}
	if (wp.y < deep_cut && CAMERA_POSITION_WORLD.y > 0.5) {
		ALBEDO = wet_col * 0.35;
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	} else if (wp.y < -1.3) {
	// 23 déc. (fil GPU) : sous -1,3 m le fond est un aplat (sb = 1 plus bas) : plus aucune matière n'est
	// calculée ici, seulement l'aplat de sable, les caustiques et la sortie neutre. Image identique.
	float n_u = pz_fbm(wp.xz * 0.05);
	vec3 col_u = floor_col * mix(1.0, 0.62, smoothstep(0.5, 12.0, -wp.y)) * (0.97 + 0.06 * n_u);
	if (caustics_on > 0.5 && sun_dir.y > 0.0) {
		float c_u = caustic(wp.xz * 0.9, time_s) * exp(-(-wp.y) * 0.2);
		col_u += vec3(0.8, 0.95, 0.9) * c_u * 0.4 * sun_dir.y;
	}
	ALBEDO = tune_col(col_u * cloud_light(wp.xz));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = clamp(0.95 + tune_rough, 0.02, 1.0);
	SPECULAR = 0.35 * tune_spec;
	AO = 1.0;
	AO_LIGHT_AFFECT = 0.35;
	} else {
	float h = wp.y;
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float near = pz_near(wp, CAMERA_POSITION_WORLD);
	float cdist = length(CAMERA_POSITION_WORLD - wp);
	vec2 suv = (wp.xz - splat_rect.xy) / splat_rect.zw;
	vec4 sp = texture(splat_tex, suv);
	// hors du cadre : rien que de la lande et des champs, fondu sur 80 m
	vec2 dehors = max(abs(suv - 0.5) - 0.5, 0.0) * splat_rect.zw;
	sp = mix(sp, vec4(0.0, 0.0, 1.0, 0.0), smoothstep(0.0, 80.0, max(dehors.x, dehors.y)) * smoothstep(1.5, 4.0, h));
	suv = en_miroir(suv);
	// paysage au sol, transition douce (4 lectures à 35 m)
	vec2 bo = 35.0 / splat_rect.zw;
	vec4 bs = 0.25 * (texture(bio_tex, suv + bo) + texture(bio_tex, suv - bo) + texture(bio_tex, suv + vec2(bo.x, -bo.y)) + texture(bio_tex, suv + vec2(-bo.x, bo.y)));
	float b0 = max(1.0 - dot(bs, vec4(1.0)), 0.0);
	vec3 sab_t = vec3(b0) + sab_rose * bs.r + sab_penhir * bs.g + sab_raz * bs.b + sab_gris * bs.a;
	vec3 lan_t = vec3(b0) + lan_rose * bs.r + lan_penhir * bs.g + lan_raz * bs.b + lan_gris * bs.a;
	float n = pz_fbm(wp.xz * 0.05);
	float n2 = pz_fbm(wp.xz * 0.45 + 3.1);
	vec2 uv = wp.xz;
	vec3 pn = wn;

	// --- granit (pentes raides toujours en granit)
	float gk = clamp(sp.r + smoothstep(0.5, 0.75, slope + (n - 0.5) * 0.2), 0.0, 1.0);
	vec3 gn = wn;
	float grough = 0.9;
	float gcav = 1.0;
	vec3 gran = granite_col;
	// 23 déc. : le granit ne sert que si gk > 0 ou sous la surface (algues)
	if (gk > 0.0 || h < 0.0 || vol > 0.5) {
		vec4 bt4 = texture(bio_tex, suv);
		vec3 bc = roc_beige * max(1.0 - dot(bt4, vec4(1.0)), 0.0) + roc_rose * bt4.r + roc_penhir * bt4.g + roc_raz * bt4.b + roc_gris * bt4.a;
		// nuance lente dans un même paysage : pans plus chauds, plus froids, plus sombres
		float ton = pz_fbm(wp.xz * 0.008 + 40.0);
		bc *= mix(vec3(0.84, 0.90, 1.0), vec3(1.14, 1.02, 0.88), smoothstep(0.32, 0.68, ton));
		gran = br_granite(wp, wn, bc, n2, cdist, gn, grough, gcav);
		// ceinture de lichen orange au-dessus de la frange noire (Raz, Pen-Hir), plaques rouille
		float ora = smoothstep(2.0, 3.6, h + n * 2.0) * (1.0 - smoothstep(6.0, 15.0, h + n * 6.0)) * smoothstep(0.5, 0.66, pz_vn(wp.xz * 0.35 + wp.y * 0.5) * 0.6 + n2 * 0.5);
		gran = mix(gran, vec3(0.40, 0.26, 0.13) * (0.7 + 0.6 * n2), ora * 0.35 * (bt4.b + 0.35 * bt4.g + 0.15));
	}

	// --- sable : sec, mouillé près de l'eau, fond clair ridé sous l'eau
	vec3 sand = sand_col * (0.9 + 0.18 * n2);
	vec2 snd = vec2(0.0);
	float scav = 1.0;
	float srv = 0.0;
	if (use_sand && near > 0.0 && sp.a > 0.0) {
		vec3 st = texture(tex_sand, uv * 0.28).rgb;
		sand = mix(sand, pz_grade(st, sand_col), near);
		// relief : grain moyen + grain fin de très près (deux échelles de la même photo)
		float fine = 1.0 - smoothstep(10.0, 55.0, cdist);
		vec2 s1 = texture(nrm_sand, uv * 0.28).xy * 2.0 - 1.0;
		vec2 s2 = texture(nrm_sand, uv * 1.9 + 0.37).xy * 2.0 - 1.0;
		snd = (s1 * sand_nk + s2 * 0.8 * fine) * near;
		float sl = dot(st, vec3(0.299, 0.587, 0.114));
		scav = mix(1.0, mix(0.7, 1.0, smoothstep(0.2, 0.6, sl)), near);
		srv = (0.5 - sl) * 0.25 * near;
	}
	// rides de vent sur le sable sec du haut de plage (pas dans la zone mouillée)
	float dry_s = smoothstep(1.0, 2.2, h) * (1.0 - smoothstep(0.12, 0.3, slope));
	float rph = dot(wp.xz, vec2(0.83, 0.56)) * 2.6 + n * 9.0 + pz_vn(wp.xz * 0.7) * 2.0;
	float rfade = 1.0 - smoothstep(30.0, 130.0, cdist);
	vec2 rdir = vec2(0.83, 0.56);
	snd += rdir * cos(rph) * ripple_k * dry_s * rfade * (0.5 + 0.8 * pz_vn(wp.xz * 0.13));
	float wet = 1.0 - smoothstep(0.1, 1.1, h + (n2 - 0.5) * 0.5);
	vec3 wetc = wet_col * (0.9 + 0.2 * n2);
	if (use_wet && near > 0.0 && wet > 0.0 && sp.a > 0.0) wetc = mix(wetc, pz_grade(texture(tex_wet, uv * 0.3).rgb, wet_col), near);
	sand = mix(sand, wetc, wet) * mix(sab_t, vec3(1.0), wet * 0.35);
	scav = mix(scav, 1.0, wet * 0.6);
	snd *= mix(1.0, 0.45, wet);   // sable mouillé : plus lisse, reflets moins grésillants

	// --- galets : gris, gros grain
	vec3 gal = gal_col * (0.85 + 0.3 * n2);
	vec2 gnd = vec2(0.0);
	if (use_gal && near > 0.0 && sp.g > 0.0) {
		gal = mix(gal, pz_grade(texture(tex_gal, uv * 0.35).rgb, gal_col), near);
		gnd = (texture(nrm_gal, uv * 0.35).xy * 2.0 - 1.0) * gal_nk * near;
	}
	gal = mix(gal, gal * 0.55, wet * 0.8);

	// --- villages : masque des chemins ; pas de fleurs d'ajonc peintes autour des maisons
	vec2 ch = vec2(0.0);
	float fleurs = 1.0;
	if (chem_on && vol < 0.5) {
		vec2 q0 = (wp.xz - chem_vue0.xy) / chem_vue0.zw;
		vec2 q1 = (wp.xz - chem_vue1.xy) / chem_vue1.zw;
		if (all(greaterThan(q0, vec2(0.0))) && all(lessThan(q0, vec2(1.0)))) {
			ch = textureLod(chem_tex, chem_uv0.xy + q0 * chem_uv0.zw, clamp(log2(cdist * 0.004), 0.0, 3.0)).rg;
		} else if (all(greaterThan(q1, vec2(0.0))) && all(lessThan(q1, vec2(1.0)))) {
			ch = textureLod(chem_tex, chem_uv1.xy + q1 * chem_uv1.zw, clamp(log2(cdist * 0.004), 0.0, 3.0)).rg;
		}
		vec2 bq0 = min(q0, 1.0 - q0) * chem_vue0.zw;
		vec2 bq1 = min(q1, 1.0 - q1) * chem_vue1.zw;
		fleurs = 1.0 - max(smoothstep(0.0, 50.0, min(bq0.x, bq0.y)), smoothstep(0.0, 25.0, min(bq1.x, bq1.y)));
	}

	// --- lande (26 déc., remi : « ce type de côte n'est pas assez beau et détaillé vu du board ») : le détail vient
	// de deux textures à mipmaps (tools/bretagne_cotes_tex.py), donc visible de loin sans grésiller. Prairie rase et
	// herbe sèche, fougères, fourrés d'ajonc et de ronce sous les buissons en volume de cotes.gd, parcelles et talus.
	vec4 cm = vec4(0.5, 1.0, 0.0, 0.0);
	vec4 dt = vec4(0.5);
	vec4 dl = vec4(0.5);
	vec2 pg = wp.xz;
	bool herbu = h > 1.2 && wn.y > 0.5;      // rien à lire sur l'estran ni sur les parois
	if (herbu) {
		cm = texture(cote_carte, suv);
		// motifs raccordables gauchis sur les hauteurs, sinon leurs taches se rangent en damier de 48 m sur les
		// collines. Rien sous 6 m : cotes.gd y pose buissons et oyats d'après le motif droit.
		vec2 g = vec2(sin(wp.z * 0.0210 + wp.x * 0.0063) + 0.6 * sin(wp.z * 0.0083 - wp.x * 0.0131 + 2.0),
				sin(wp.x * 0.0187 - wp.z * 0.0071 + 1.0) + 0.6 * sin(wp.x * 0.0094 + wp.z * 0.0117 + 4.0));
		pg += (g * 22.0 + (cm.b - 0.5) * vec2(24.0, -19.0)) * smoothstep(6.0, 20.0, h);
		dt = texture(cote_detail, pg / 48.0);
		dl = texture(cote_detail, pg.yx / 230.0 + 0.37);
	}
	vec2 lnd = ((dt.gb * 2.0 - 1.0) * vec2(1.0, -1.0) + (dl.bg * 2.0 - 1.0) * vec2(1.0, -1.0) * 0.8) * 0.55;
	// pente du terrain -> embroussaillement (même règle que cotes.gd : pente 0,10 à 0,30)
	float brous = cm.b + 0.20 * smoothstep(0.005, 0.045, slope) * (1.0 - vol);
	float four = smoothstep(0.42, 0.55, brous + (dt.a - 0.5) * 0.12) * smoothstep(3.0, 5.5, h + dl.a * 2.0);
	float sec = smoothstep(0.38, 0.72, dl.a * 0.65 + dt.a * 0.35);
	float foug = smoothstep(0.30, 0.44, brous + (dt.a - 0.5) * 0.25) * (1.0 - four);
	vec3 lande = mix(lande_col * vec3(0.96, 1.0, 0.80), sec_col, sec * 0.75);
	lande = mix(lande, mix(foug_col, roux_col, smoothstep(0.45, 0.8, 1.0 - dl.a + (dt.a - 0.5) * 0.5)), foug * 0.8);
	lande = mix(lande, heather_col, smoothstep(0.62, 0.8, dt.a) * smoothstep(0.5, 0.75, bs.b + bs.a + dl.a * 0.5) * 0.45);
	lande *= (0.5 + 0.95 * dt.r) * (0.82 + 0.36 * dl.r);
	vec3 fourc = mix(gorse_col, foug_col * 0.6, dl.a * 0.5) * (0.4 + 1.0 * dt.r);
	fourc = mix(fourc, bloom_col, smoothstep(0.62, 0.8, dt.r) * smoothstep(0.55, 0.7, dl.a) * 0.4 * fleurs);
	lande = mix(lande, fourc, four);
	// gazon photographié : cailloux et terre nue vus d'en haut (19 m), brins de près (2,4 m, puis 7 m tourné) ;
	// brin sert aussi aux champs, aux cours et au milieu des chemins
	float brin = 1.0;
	float paille = 0.5;
	vec4 so = vec4(0.5);
	vec4 h2 = vec4(0.5);
	bool plage = sp.a > 0.02 && h > -0.3 && wn.y > 0.5;
	if (herbu || plage) {
		so = texture(sol_tex, pg / 19.0);
		h2 = texture(herbe_tex, vec2(wp.x * 0.8 - wp.z * 0.6, wp.x * 0.6 + wp.z * 0.8) / 7.3);
	}
	if (herbu) {
		brin = 1.14 * (0.45 + 1.1 * so.r) * (0.35 + 1.3 * h2.r);
		paille = h2.g;
		vec2 hg = (so.ba * 2.0 - 1.0) * 0.9 + (h2.ba * 2.0 - 1.0) * 0.7;
		if (near > 0.0) {
			vec4 h1 = texture(herbe_tex, wp.xz / 2.4);
			brin *= mix(1.0, 0.08 + 1.84 * h1.r, near);
			paille = mix(paille, h1.g, 0.6 * near);
			hg += (h1.ba * 2.0 - 1.0) * near;
		}
		// terre et cailloux à nu dans l'herbe rase, par plaques
		float nu = smoothstep(0.55, 0.85, so.g + (dl.a - 0.5) * 0.7) * (1.0 - four) * (1.0 - foug * 0.6);
		lande = mix(lande, paille_col * (0.55 + 0.6 * dt.r), smoothstep(0.45, 0.95, paille) * 0.32 * (1.0 - four));
		lande = mix(lande, mix(soil_col, bs.r * roc_rose + bs.g * roc_penhir + bs.b * roc_raz + bs.a * roc_gris + b0 * roc_beige, 0.55), nu * 0.42);
		lande *= mix(brin, 1.0, four * 0.4);
		lnd += hg * lande_nk * 1.5;
	}
	// champs : une nuance par parcelle, talus plantés entre elles
	float fieldk = smoothstep(7.0, 10.0, h) * (1.0 - smoothstep(0.1, 0.2, slope)) * cm.a * (1.0 - vol);
	vec3 field = mix(field_a, field_b, smoothstep(0.15, 0.8, cm.r)) * (0.86 + 0.24 * dt.r) * brin;
	// pré jamais uni : plaques plus grasses, plus sèches, et ronds de terre (26 déc., remi : « éviter les zones lisses »)
	// de loin, les taches de 48 m feraient un moucheté égal : les grandes taches et la nuance de la parcelle prennent le relais
	float tache = mix(dt.a, dl.a + (cm.r - 0.5) * 0.7, smoothstep(200.0, 800.0, cdist) * 0.8);
	field = mix(field, lande_col * vec3(0.80, 0.95, 0.70) * brin, smoothstep(0.52, 0.72, tache) * 0.65);
	field = mix(field, sec_col * brin, smoothstep(0.50, 0.70, 1.0 - tache + (dl.r - 0.5) * 0.6) * 0.45);
	field = mix(field, soil_col * (0.5 + 0.9 * so.r), smoothstep(0.62, 0.9, so.g + (dt.r - 0.5) * 0.8) * 0.5);
	field = mix(field, paille_col * brin, smoothstep(0.5, 1.0, paille) * 0.3);
	field = mix(field, soil_col * brin, smoothstep(0.86, 0.9, cm.r) * 0.6);
	float hedge = (1.0 - smoothstep(0.12, 0.34, cm.g + (dt.r - 0.5) * 0.2)) * fieldk;
	lande = mix(lande, field, fieldk * 0.88);
	lande = mix(lande, hedge_col * (0.6 + 0.7 * dt.r), hedge);
	lnd *= 1.0 - 0.6 * fieldk * (1.0 - hedge);

	lande *= lan_t;
	gal *= mix(vec3(1.0), sab_t, 0.6);
	// --- sous l'eau, le canal lande = fond d'algues (laminaires brun-olive, quelques dalles nues)
	float under_b = 1.0 - smoothstep(-0.8, 0.0, h);
	if (under_b > 0.0) {
		vec3 algae = mix(algae_a, algae_b, pz_fbm(wp.xz * 0.05 + 4.0)) * (0.7 + 0.6 * n2);
		algae = mix(algae, gran * 0.55, smoothstep(0.62, 0.76, pz_fbm(wp.xz * 0.02 + 8.0)) * 0.6);
		lande = mix(lande, algae, under_b);
	}

	// --- la lande gagne sur les replats de granit et de galets au-dessus des embruns (le roc reste en affleurements),
	// et le bord de l'eau est rongé : petite falaise de terre claire entre l'estran et l'herbe
	if (h > 1.5) {
		float roc = smoothstep(0.60, 0.72, dl.a * 0.5 + dt.a * 0.5 + slope * 0.9);
		float gazon = smoothstep(3.2, 5.0, h + (dt.a - 0.5) * 3.0) * (1.0 - smoothstep(0.16, 0.34, slope)) * (1.0 - roc);
		gk *= 1.0 - gazon * 0.9;
		sp.b = max(sp.b, gazon);
		sp.g *= 1.0 - gazon;
		float ronge = smoothstep(1.8, 2.6, h + (dt.a - 0.5) * 1.6) * (1.0 - smoothstep(3.4, 5.0, h + (dt.r - 0.5) * 2.5 + (dl.a - 0.5) * 2.0));
		ronge *= mix(0.2, 1.0, smoothstep(0.015, 0.09, slope));
		lande = mix(lande, arene_col * (0.6 + 0.6 * dt.r) * mix(1.0, brin, 0.8), ronge * 0.8);
	}

	// --- sable jamais uni (26 déc., remi : « j'aime les jeux de textures pour éviter les zones lisses ») : grandes nuances,
	// graviers et coquillages par bancs, débris fins, plaques encore humides, et sable herbeux de la dune
	if (plage) {
		vec4 da = herbu ? dt : texture(cote_detail, wp.xz / 48.0);
		vec4 db = herbu ? dl : texture(cote_detail, wp.zx / 230.0 + 0.37);
		float sec_k = 1.0 - wet;
		sand *= (0.92 + 0.36 * da.a) * mix(vec3(0.95, 0.99, 1.05), vec3(1.06, 1.0, 0.92), smoothstep(0.3, 0.7, db.a));
		sand *= mix(1.0, 0.62 + 0.76 * so.r, 0.75) * mix(1.0, 0.72 + 0.56 * h2.r, 0.7 * sec_k + 0.2);
		float moite = smoothstep(0.50, 0.66, da.a * 0.5 + db.r * 0.3 + n2 * 0.2) * (1.0 - smoothstep(1.4, 2.8, h)) * sec_k;
		sand = mix(sand, wet_col * sab_t * (0.7 + 0.6 * so.r), moite * 0.4);
		float gravier = smoothstep(0.58, 0.86, so.g * 0.55 + (1.0 - da.a) * 0.35 + db.r * 0.25);
		vec3 grv = mix(gal_col * 0.95, sand_col * 1.35, smoothstep(0.45, 0.75, so.r)) * (0.45 + 1.1 * h2.r) * (0.6 + 0.8 * so.r);
		sand = mix(sand, grv * mix(vec3(1.0), sab_t, 0.6), gravier * 0.5);
		float dune = smoothstep(2.4, 4.4, h + (da.a - 0.5) * 3.0) * smoothstep(0.30, 0.50, da.a * 0.6 + db.a * 0.4 + (so.r - 0.5) * 0.3);
		sand = mix(sand, mix(paille_col, lande_col, smoothstep(0.4, 0.8, 1.0 - h2.g)) * (0.45 + 1.1 * h2.r) * (0.6 + 0.8 * so.r), dune * 0.62);
		snd += ((so.ba * 2.0 - 1.0) * (0.55 + 0.7 * gravier) + (h2.ba * 2.0 - 1.0) * (0.25 + 0.5 * max(gravier, dune))) * (1.0 - 0.6 * wet);
	}

	// --- mélange
	float sum = max(sp.g + sp.b + sp.a, 0.001);
	vec3 soft = (gal * sp.g + lande * sp.b + sand * sp.a) / sum;
	vec2 nd = (gnd * sp.g + lnd * sp.b + snd * sp.a) / sum;
	float cavs = mix(1.0, scav, sp.a / sum);
	// sous l'eau : fond de sable/vase plus sombre en profondeur, herbiers par endroits
	float under = 1.0 - smoothstep(-1.0, -0.1, h);
	if (under > 0.0) {
		vec3 floorc = floor_col * (0.85 + 0.25 * n2) * mix(1.0, 0.7, smoothstep(2.0, 14.0, -h));
		floorc = mix(floorc, wrack_col * 1.3, smoothstep(0.6, 0.75, pz_fbm(wp.xz * 0.03 + 9.0)) * 0.6 * (1.0 - smoothstep(6.0, 12.0, -h)));
		floorc *= 0.94 + 0.08 * sin(wp.x * 0.5 + wp.z * 0.3 + n * 8.0);
		soft = mix(soft, floorc, under * sp.a / sum);
	}

	// --- laisse de mer : cordon de varech sec, coquilles et bois flotté en haut de plage
	float wrk_k = 0.0;
	{
		vec3 wc = vec3(0.0);
		vec2 wb = vec2(0.0);
		float wr = 0.95;
		float wao = 1.0;
		float beach = (sp.a + sp.g) / sum;
		if (h > 0.25 && h < 3.4 && beach > 0.2 && wn.y > 0.8 && cdist < 420.0) {
			float wk = sh_strand(wp, wn, sp.g / max(sp.g + sp.a, 0.001), cdist, wc, wb, wr, wao);
			wrk_k = wk * beach * (1.0 - gk);
			soft = mix(soft, wc, wrk_k);
			nd += wb * wrk_k;
			cavs = min(cavs, mix(1.0, wao, beach * (1.0 - gk)));
		}
	}

	// --- chemins de terre : deux ornières claires, herbe au milieu et bords rongés ; herbe rase dans les cours
	if (ch.r + ch.g > 0.0) {
		float grain = pz_vn(wp.xz * 1.3) * 0.6 + pz_vn(wp.xz * 4.1) * 0.4;
		float ch_k = smoothstep(0.40, 0.56, ch.r + (grain - 0.5) * 0.26);
		float cour = smoothstep(0.12, 0.6, ch.g + (n2 - 0.5) * 0.5) * (1.0 - ch_k);
		vec3 herbe_c = mix(lande_col, field_a, 0.6) * lan_t * (0.82 + 0.3 * grain) * brin;
		herbe_c = mix(herbe_c, paille_col * brin, smoothstep(0.45, 1.0, paille) * 0.4);
		soft = mix(soft, mix(herbe_c, soil_col * 0.95 * mix(1.0, brin, 0.6), smoothstep(0.55, 0.75, n2 * 0.5 + grain * 0.4 + ch.g * 0.25) * 0.6), cour * 0.75);
		vec3 terre = mix(soil_col, vec3(0.44, 0.39, 0.31), 0.4) * (0.62 + 0.36 * grain) * (0.88 + 0.24 * n);
		float milieu = smoothstep(0.86, 0.95, ch.r + (grain - 0.5) * 0.12) * 0.55;
		soft = mix(soft, mix(terre, herbe_c, milieu), ch_k);
		gk *= 1.0 - max(ch_k, cour * 0.7);
	}

	vec3 col = mix(soft, gran, gk);
	vec3 nrm = normalize(mix(normalize(pn + vec3(nd.x, 0.0, -nd.y) * 0.8), gn, gk));
	// --- flaques de marée basse sur les replats de granit : eau sombre qui reflète le ciel
	float pool_k = 0.0;
	float rim_k = 0.0;
	if (gk > 0.4 && wn.y > 0.88 && h > 0.15 && h < 2.6 && cdist < 520.0) {
		vec3 pcol;
		float prim;
		float pk = sh_pool(wp, wn, col, pcol, prim);
		pool_k = pk * smoothstep(0.4, 0.8, gk);
		rim_k = prim * smoothstep(0.4, 0.8, gk);
		col = mix(col * mix(1.0, 0.62, rim_k), pcol, pool_k);
		nrm = normalize(mix(nrm, normalize(vec3(wn.x * 0.15, 1.0, wn.z * 0.15)), pool_k));
	}
	// --- falaises : blocs de granit arrondis en assises, diaclases sombres, contreforts,
	// coulures noires ; relief par gradient de surface (dérivées écran), occlusion dans les joints
	float occl = 1.0;
	if (vol > 0.5) {
		float jt = vc.r;
		float hf = smoothstep(-0.5, 1.5, h);
		vec4 b4 = texture(bio_tex, suv);
		vec4 bt5 = b4;
		float steep = smoothstep(0.2, 0.5, slope);
		// un ton par bloc, joints sombres, coulures noires, voiles clairs de sel et de lichen
		vec3 cc = gran * (0.84 + 0.5 * vc.g);
		float su = wp.x * 0.7 + wp.z * 0.72;
		float streak = smoothstep(0.56, 0.78, pz_vn(vec2(su * 0.42, wp.y * 0.045 + 3.0)) * 0.7 + pz_vn(vec2(su * 1.3, wp.y * 0.09)) * 0.3) * smoothstep(3.0, 9.0, h) * steep;
		cc *= mix(1.0, 0.68, streak * (0.5 + 0.5 * b4.a + 0.4 * b4.g));
		float pale = smoothstep(0.55, 0.8, pz_fbm(wp.xz * 0.16 + wp.y * 0.21)) * (0.35 + 0.65 * b4.g);
		cc = mix(cc, vec3(0.52, 0.52, 0.45), pale * 0.38 * hf);
		cc *= mix(1.0, 0.62, jt * hf);
		occl = mix(1.0, vc.b, 0.7) * mix(1.0, 0.7, jt);
		// vires herbeuses et armérie en haut des parois
		float vire = smoothstep(0.66, 0.8, wn.y) * smoothstep(5.0, 11.0, h + n * 5.0) * smoothstep(0.30, 0.46, n2 * 0.6 + n * 0.5 + 0.06 * bt5.b) * (1.0 - jt);
		vire = max(vire, smoothstep(0.8, 0.9, wn.y) * smoothstep(9.0, 14.0, h) * (0.45 + 0.5 * n2));
		vec3 herbe = mix(lande, vec3(0.2, 0.2, 0.09), n2 * 0.4);
		cc = mix(cc, herbe, vire * 0.85 * (1.0 - 0.6 * b4.g));
		float gg = clamp(max(gk, smoothstep(0.24, 0.42, slope)), 0.0, 1.0);
		col = mix(soft * mix(0.8, 1.0, vc.b), cc, gg);
		// arêtes vives : part de la facette du maillage, sauf sur le granit rose arrondi
		vec3 fn = normalize(cross(dFdy(wp), dFdx(wp)));
		fn *= sign(dot(fn, wn));
		vec3 hn = normalize(wn + vec3(lnd.x, 0.0, -lnd.y) * 0.8);       // herbe des vires : relief de la lande
		nrm = normalize(mix(nrm, mix(gn, hn, vire * 0.85), gg) + (1.0 - vire * 0.8) * (fn - wn) * gg * mix(0.40, 0.10, b4.r));
		occl = mix(mix(1.0, vc.b, 0.5), occl, gg);
		gk = gg;
	}
	float ck = (1.0 - vol) * smoothstep(0.38, 0.68, slope) * gk * smoothstep(-0.6, 1.5, h);
	if (ck > 0.01) {
		// parois du relief : les blocs viennent des photos (br_granite) ; ici coulures sombres et teinte du tronçon
		float cC = pz_fbm(wp.xz * 0.0035 + 90.0);
		float u = wp.x * 0.7 + wp.z * 0.72;
		float streak = smoothstep(mix(0.62, 0.42, cC), mix(0.85, 0.7, cC), pz_vn(vec2(u * 0.3, wp.y * 0.03 + 3.0))) * smoothstep(1.5, 5.0, h);
		col = mix(col, col * mix(1.0, 0.65, streak) * mix(0.95, 1.15, smoothstep(0.3, 0.7, cC)), ck);
	}

	// 22 déc. (remi : « enlève la texture PBR au fond de l'eau ») : sous la surface, plus aucune matière
	// (ni photo de sable, ni granit, ni algues, ni blocs de falaise) : un aplat de sable doux qui fonce
	// avec la profondeur, une variation très lente, et la normale lisse du maillage.
	float sb = 1.0 - smoothstep(-1.3, -0.35, h);
	if (sb > 0.0) {
		vec3 sea = floor_col * mix(1.0, 0.62, smoothstep(0.5, 12.0, -h)) * (0.97 + 0.06 * n);
		col = mix(col, sea, sb);
		nrm = normalize(mix(nrm, wn, sb));
		occl = mix(occl, 1.0, sb);
		cavs = mix(cavs, 1.0, sb);
		gcav = mix(gcav, 1.0, sb);
	}
	float uw = 1.0 - smoothstep(-0.2, 0.15, h);
	if (caustics_on > 0.5 && uw > 0.0) {
		float depth = max(-h, 0.0);
		float c = caustic(wp.xz * 0.9, time_s) * exp(-depth * 0.2) * uw;
		col += vec3(0.8, 0.95, 0.9) * c * 0.4 * max(sun_dir.y, 0.0);
	}
	vec4 rl = relief_sol4(wp, nrm, cdist);
	ALBEDO = col * cloud_light(wp.xz) * rl.rgb;   // ombres des nuages, du relief et des arbres
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	float srough = clamp(mix(0.92 + srv, 0.35, wet * (sp.a + sp.g) / sum), 0.3, 1.0);
	ROUGHNESS = mix(srough, grough, gk);
	ROUGHNESS = mix(ROUGHNESS, 0.95, wrk_k * 0.8);
	ROUGHNESS = mix(ROUGHNESS, 0.95, sb);
	ROUGHNESS = mix(mix(ROUGHNESS, 0.42, rim_k), 0.03, pool_k);
	SPECULAR = mix(0.35 * occl * rl.w, 0.55, pool_k);
	AO = mix(occl * mix(cavs, gcav, gk), 1.0, pool_k);
	AO_LIGHT_AFFECT = 0.35;
	ALBEDO = tune_col(ALBEDO);
	ROUGHNESS = clamp(ROUGHNESS + tune_rough, 0.02, 1.0);
	SPECULAR *= tune_spec;
	}
}
