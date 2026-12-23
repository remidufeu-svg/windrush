shader_type spatial;
render_mode cull_disabled;
// Planchiste Meshy : textures d'origine + détail ajouté en jeu (grain du néoprène, pores de la
// peau, variations de teinte et d'humidité) pour casser l'aspect lisse du modèle.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform float detail_scale = 340.0;    // grain fin (en UV : ~5 mm sur le corps)
uniform float detail_strength = 0.9;
uniform float wet = 0.3;             // remi 14 déc. : moins de reflets (était 0.55)
uniform float albedo_k = 0.88;       // remi 14 déc. : persos un peu plus sombres
uniform float rough_min = 0.42;      // néoprène mat : rugosité minimale hors peau mouillée
uniform float wrinkle = 0.05;
// 16 déc. (photoréalisme) :
// - delight : aplatit l'ombrage cuit dans les textures Meshy (dégradés doux de 1 à 10 cm), sans
//   toucher aux vraies ruptures (peau / combi, coutures) ; la lumière du jeu fait le relief
// - wet_x : mouillé réel après une chute (meshy_rider.set_wet) : néoprène plus sombre et luisant,
//   peau brillante, s'assèche en une ou deux minutes
// - skin_warm : peau un peu plus chaude que le rendu Meshy (froid)
uniform float delight = 0.35;
uniform float wet_x = 0.0;
uniform vec3 skin_warm = vec3(1.03, 1.0, 0.965);
// remi 16 déc. : persos trop saturés -> combi, cheveux, casque, gilet désaturés (suit_sat) ;
// la peau garde plus de couleur (skin_sat), sinon teint gris
uniform float suit_sat = 0.85;
uniform float skin_sat = 0.97;
// personnalisation (CUSTOM > RIDER, rider_look.gd) : masque R = peau, G = haut de combi ou
// cheveux, B = bas de combi ou barbe. Peau : teinte multipliée ; G/B : couleur cible modulée
// par la luminance d'origine (les noirs restent noirs, le relief de la texture est gardé).
uniform sampler2D mask_tex : hint_default_black, filter_linear_mipmap;
uniform vec3 skin_mul = vec3(1.0);
uniform float skin_lum = 0.0;   // luminance de référence de la peau (0 = pas de compression)
uniform vec4 col_g : source_color = vec4(0.0);
uniform float lum_g = 0.1;
uniform vec4 col_b : source_color = vec4(0.0);
uniform float lum_b = 0.1;
// yeux : iris = 1 - alpha du masque (têtes), couleur x luminance relative
uniform vec4 eye_col : source_color = vec4(0.0);
uniform float eye_lum = 0.04;
// motifs de combi : textures R/G/B = motifs 1/2/3, sel = motif choisi (0 partout = uni)
uniform sampler2D pat_top_tex : hint_default_black, filter_linear_mipmap;
uniform sampler2D pat_leg_tex : hint_default_black, filter_linear_mipmap;
uniform vec3 pat_top_sel = vec3(0.0);
uniform vec3 pat_leg_sel = vec3(0.0);
uniform vec4 pat_top_col : source_color = vec4(1.0);
uniform vec4 pat_leg_col : source_color = vec4(1.0);
uniform float pat_top_lum = 0.1;
uniform float pat_leg_lum = 0.1;
// marque de la combinaison : logo projeté en face avant (UV2 = position de repos x, y du corps)
uniform sampler2D logo_tex : source_color, hint_default_transparent, filter_linear_mipmap, repeat_disable;
uniform vec4 logo_rect = vec4(-9.0, -9.0, 1.0, 1.0);    // poitrine (x0, y0, largeur, hauteur en UV2)
uniform vec4 logo2_rect = vec4(-9.0, -9.0, 1.0, 1.0);   // cuisse
uniform vec4 logo_col : source_color = vec4(1.0);
uniform vec4 logo2_col : source_color = vec4(1.0);
// têtes Meshy 21 / 30 / 40 ans (21 déc.) : leur base de cou se superposait au col de la combi
// (scintillement, plaques de peau sur le col). neck_tex (R, en UV) marque le bas du cou, qui
// n'est pas dessiné (neck_in > 0 = actif). Pas de déplacement de sommets : sur les coutures
// d'UV, le filtrage du masque creusait des trous dans le visage.
uniform sampler2D neck_tex : hint_default_black, filter_linear, repeat_disable;
uniform float neck_in = 0.0;
// haut du col de la combi (corps) : la texture Meshy y garde des restes de peau (ancien cou),
// visibles en liseré clair et en dents de scie au-dessus du col. Au-dessus de collar_y (hauteur
// de repos, UV2), les pixels couleur peau prennent la couleur du haut de la combi.
uniform float collar_y = 9.0;
uniform vec4 collar_col : source_color = vec4(0.031, 0.082, 0.227, 1.0);

// luminance relative -> facteur d'ombre : garde les plis et les noirs, écrase les reflets
float shade(float s) {
	s = clamp(s, 0.0, 4.0);
	return s < 1.0 ? pow(s, 0.8) : 1.0 + 0.35 * (1.0 - exp(-(s - 1.0) * 1.5));
}

float logo_a(vec2 uv2, vec4 r) {
	vec2 q = (uv2 - r.xy) / r.zw;
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) return 0.0;
	return texture(logo_tex, q).a;
}           // plis larges              // combinaison mouillée : plus brillante, par plaques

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
float grain(vec2 q) {
	return vnoise(q) * 0.6 + vnoise(q * 2.3 + 7.1) * 0.4;
}

void fragment() {
	// bas du cou entièrement sous le col : pas dessiné du tout
	if (neck_in > 0.0 && texture(neck_tex, UV).r > 0.9) {
		discard;
	}
	vec4 a = texture(albedo_tex, UV);
	if (delight > 0.0) {
		// ombrage cuit : rapport entre la luminance locale (mip 4) et régionale (mip 7) ;
		// seulement les dégradés doux (|log| petit), les vraies ruptures sont gardées
		float l4 = dot(textureLod(albedo_tex, UV, 4.0).rgb, vec3(0.2126, 0.7152, 0.0722)) + 0.02;
		float l7 = dot(textureLod(albedo_tex, UV, 7.0).rgb, vec3(0.2126, 0.7152, 0.0722)) + 0.02;
		float ratio = l7 / l4;
		float soft = 1.0 - smoothstep(0.25, 0.6, abs(log(ratio)));
		a.rgb *= mix(1.0, clamp(ratio, 0.75, 1.3), delight * soft);
	}
	vec3 base = a.rgb;
	vec4 mk = texture(mask_tex, UV);
	float lum = dot(a.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 sk = base * skin_mul * skin_warm;
	if (skin_lum > 0.0) {
		// peau : reflets compressés comme G/B (une peau claire ne blanchit plus)
		float x = lum / skin_lum;
		sk *= shade(x) / max(x, 0.001);
	}
	base = mix(base, sk, mk.r);
	base = mix(base, col_g.rgb * shade(lum / lum_g), mk.g * col_g.a);
	base = mix(base, col_b.rgb * shade(lum / lum_b), mk.b * col_b.a);
	base = mix(base, eye_col.rgb * shade(lum / eye_lum), (1.0 - mk.a) * eye_col.a);
	// UV2 nul = sommet sans position de repos (22 déc. : la peau des pieds était prise pour le
	// dessus du col et effacée) : jamais de retouche de col dans ce cas
	if (collar_y < 5.0 && UV2.x + UV2.y > 0.001) {
		float ry = (1.0 - UV2.y) * 2.0;
		float ck = smoothstep(collar_y, collar_y + 0.008, ry) * smoothstep(0.015, 0.06, a.r - a.b);
		// nettement au-dessus du col, la peau du corps n'est plus dessinée (le cou de la tête est
		// devant) : repeinte, elle faisait des dents de scie bleu marine derrière la nuque
		if (ry > collar_y + 0.010 && a.r - a.b > 0.05) {
			discard;
		}
		base = mix(base, collar_col.rgb, ck);
		// bas de manche : restes de peau de l'ancienne main (|x| de repos > 0,62), couleur de la manche
		float rx = abs(UV2.x - 0.5);
		base = mix(base, collar_col.rgb, smoothstep(0.62, 0.628, rx) * smoothstep(0.015, 0.06, a.r - a.b));
	}
	float pt = dot(texture(pat_top_tex, UV).rgb, pat_top_sel) * mk.g;
	float pl = dot(texture(pat_leg_tex, UV).rgb, pat_leg_sel) * mk.b;
	base = mix(base, pat_top_col.rgb * shade(lum / pat_top_lum), pt);
	base = mix(base, pat_leg_col.rgb * shade(lum / pat_leg_lum), pl);
	base = mix(base, logo_col.rgb, logo_a(UV2, logo_rect) * logo_col.a);
	base = mix(base, logo2_col.rgb, logo_a(UV2, logo2_rect) * logo2_col.a);
	vec3 orm = texture(orm_tex, UV).rgb;
	// peau (visage, mains, pieds) : grain plus fin et plus discret que le néoprène
	float skin = smoothstep(0.06, 0.16, a.r - a.b) * smoothstep(0.15, 0.3, a.r);
	vec2 q = UV * detail_scale * mix(1.0, 1.8, skin);
	// le grain s'efface quand il devient plus fin que le pixel (pas de scintillement)
	float fade = 1.0 - smoothstep(0.35, 1.1, length(fwidth(q)));
	float h0 = grain(q);
	float e = 0.35;
	vec2 dg = vec2(grain(q + vec2(e, 0.0)) - h0, grain(q + vec2(0.0, e)) - h0) / e;
	dg *= fade * detail_strength * mix(0.16, 0.07, skin);
	// variations plus larges : usure, plis, plaques plus ou moins mouillées
	float m = vnoise(UV * 38.0) * 0.6 + vnoise(UV * 95.0 + 3.3) * 0.4;
	ALBEDO = albedo_k * base * (0.88 + 0.22 * m) * (1.0 - 0.07 * (h0 - 0.5) * fade);
	float sat = mix(suit_sat, skin_sat, max(skin, mk.r));
	ALBEDO = mix(vec3(dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722))), ALBEDO, sat);
	float wet_k = wet * (1.0 - 0.6 * skin) * smoothstep(0.3, 0.7, m);
	// mouillé après une chute : l'eau ruisselle en nappes (plaques m), le néoprène fonce, la
	// peau et la combi luisent ; la rugosité descend sous le plancher mat du néoprène sec
	float wx = clamp(wet_x, 0.0, 1.0) * (0.55 + 0.45 * smoothstep(0.25, 0.75, m));
	ALBEDO *= 1.0 - 0.16 * wx * (1.0 - 0.6 * skin);
	float rmin = mix(rough_min * (1.0 - 0.35 * skin), 0.12, wx);
	ROUGHNESS = clamp(max(mix(orm.g, orm.g * 0.6, wet_k), rmin) + 0.1 * (h0 - 0.5) * fade, 0.06, 1.0);
	ROUGHNESS = mix(ROUGHNESS, min(ROUGHNESS, 0.2), wx * 0.8);
	METALLIC = orm.b;
	SPECULAR = mix(0.35, 0.55, wx);
	// plis et irrégularités du néoprène (quelques cm), visibles même de loin
	vec2 w = UV * 60.0;
	float w0 = vnoise(w) + 0.5 * vnoise(w * 2.1 + 4.7);
	vec2 dw = vec2(vnoise(w + vec2(0.3, 0.0)) + 0.5 * vnoise((w + vec2(0.3, 0.0)) * 2.1 + 4.7) - w0,
			vnoise(w + vec2(0.0, 0.3)) + 0.5 * vnoise((w + vec2(0.0, 0.3)) * 2.1 + 4.7) - w0) / 0.3;
	dw *= wrinkle * (1.0 - 0.7 * skin);
	vec3 nm = texture(normal_tex, UV).rgb;
	nm.xy -= dg + dw;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 1.0;
}
