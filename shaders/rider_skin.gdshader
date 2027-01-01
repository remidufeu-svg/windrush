shader_type spatial;
render_mode cull_disabled;
// Planchiste Meshy : textures d'origine + détail ajouté en jeu (grain du néoprène, pores de la
// peau, variations de teinte et d'humidité) pour casser l'aspect lisse du modèle.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform float detail_scale = 340.0;    // grain fin (en UV : ~5 mm sur le corps)
uniform float detail_strength = 0.9;
uniform float albedo_k = 0.88;       // remi 14 déc. : persos un peu plus sombres
// 1er janv. 2027 (remi : « peau et combi brillantes comme du plastique ») : la rugosité n'est plus tirée
// vers le bas par plaques ; le bruit de plis qui faisait « cuir froissé » est remplacé par de vrais plis
// aux articulations (fold_h), et la lumière se diffuse un peu dans la peau.
uniform float suit_rough = 0.74;     // néoprène jersey sec
uniform float skin_rough = 0.56;     // peau sèche
uniform float hair_rough = 0.78;
uniform float is_head = 0.0;         // 1 = tête (G = cheveux, B = barbe, yeux dessinés ici)
uniform float fold = 1.0;            // profondeur des plis
uniform float sss = 0.22;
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
// vieux cols et restes de cou du corps et des têtes : pas dessinés, le col de rider_collar.gd les remplace
// (1er janv. 2027). Cotes de repos données par RiderCollar.set_cut. 1 = corps, 2 = tête, 0 = rien.
uniform int neck_cut = 0;
uniform vec3 neck_o = vec3(0.0, 1.53, -0.04);
uniform vec3 neck_base = vec3(0.07, 0.09, 0.071);
uniform vec2 neck_top = vec2(1.52, 0.47);
// bas de manche : les restes de peau prennent la couleur du haut de la combi
uniform float collar_y = 9.0;
uniform vec4 collar_col : source_color = vec4(0.031, 0.082, 0.227, 1.0);

// Yeux (têtes) : redessinés dans l'ouverture des paupières, en position de repos (UV2), donc le regard
// bouge et les paupières se ferment sans toucher au maillage. Cotes par tête dans rider_face.gd.
uniform float eye_on = 0.0;
uniform vec4 eye_r = vec4(0.0);      // oeil à x < 0 : coin gauche x, coin droit x, haut y, bas y (m)
uniform vec4 eye_l = vec4(0.0);      // oeil à x > 0
uniform vec3 ball_r = vec3(0.0);     // centres des globes oculaires au repos
uniform vec3 ball_l = vec3(0.0);
const float BALL_R = 0.012;
uniform vec2 lid_uv = vec2(0.0);     // point de la texture où prendre la couleur des paupières
uniform vec2 gaze = vec2(0.0);       // -1..1, x > 0 = vers +X
uniform vec2 lid = vec2(0.0);        // paupière du haut, du bas : 0 ouverte, 1 fermée
uniform float mouth_y = 0.0;         // ligne des lèvres (repos)
uniform float mouth_open = 0.0;

varying vec3 rest;                   // position de repos (z par COLOR.r, voir rider_hands._cut_body)
varying float back;                  // 1 = dos du corps
void vertex() {
	rest = vec3(UV2.x - 0.5, (1.0 - UV2.y) * 2.0, (COLOR.r + COLOR.b / 255.0 - 0.5) * 0.5);
	back = step(COLOR.g, 0.5);
}

// luminance relative -> facteur d'ombre : garde les plis et les noirs, écrase les reflets
float shade(float s) {
	s = clamp(s, 0.0, 4.0);
	return s < 1.0 ? pow(s, 0.8) : 1.0 + 0.35 * (1.0 - exp(-(s - 1.0) * 1.5));
}

float logo_a(vec2 uv2, vec4 r) {
	vec2 q = (uv2 - r.xy) / r.zw;
	if (back > 0.5) q.x = 1.0 - q.x;   // au dos, lisible au lieu d'être en miroir
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) return 0.0;
	return texture(logo_tex, q).a;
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
float grain(vec2 q) {
	return vnoise(q) * 0.6 + vnoise(q * 2.3 + 7.1) * 0.4;
}

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float bump(float x, float c, float w) {
	float d = (x - c) / w;
	return exp(-d * d);
}
// Plis du néoprène (m) : anneaux irréguliers en travers des membres, serrés au coude, au poignet, au
// genou, à la cheville, à l'aine et à la taille, presque rien ailleurs (la combi est tendue).
float fold_w(float t, float n) {
	return 1.0 - abs(sin(t * 250.0 + n * 9.0)) + 0.45 * (1.0 - abs(sin(t * 430.0 - n * 13.0 + 1.7)));
}
float fold_h(vec3 r, float n) {
	float ax = abs(r.x);
	float arm = smoothstep(0.19, 0.24, ax) * step(1.2, r.y);
	float m_arm = bump(ax, 0.45, 0.055) + 0.55 * bump(ax, 0.62, 0.05) + 0.6 * bump(ax, 0.235, 0.04);
	float m_leg = bump(r.y, 0.51, 0.06) + 0.6 * bump(r.y, 0.17, 0.05) + 0.8 * bump(r.y, 0.86, 0.05) + 0.7 * bump(r.y, 1.13, 0.06);
	float m = 0.10 + mix(m_leg, m_arm, arm);
	// buste et bras fondus en hauteur, pas en phase : la phase faisait des stries serrées sur l'épaule
	return 0.0011 * m * mix(fold_w(r.y + 0.25 * ax, n), fold_w(ax, n), arm) * smoothstep(0.25, 0.65, n);
}

// Oeil : rend la part couverte (0 = rien, 1 = oeil ou paupière) ; c = couleur, g = brillance,
// s = part de peau (paupière fermée par-dessus)
// oc : point de la peau depuis le centre du globe ; vd : direction du regard de la caméra (repère de repos).
// L'iris est posé sur un vrai globe, derrière les paupières : peint à plat sur le visage, il glissait
// différemment dans chaque oeil vu de trois quarts (remi 1er janv. 2027 : « les yeux ont pas la même orientation »).
float eye(vec2 p, float px, vec4 e, vec3 oc, vec3 vd, out vec3 c, out float g, out float s, out float ld) {
	ld = 1.0;
	c = vec3(0.0);
	g = 0.0;
	s = 0.0;
	float mid = (e.x + e.y) * 0.5;
	float hw = (e.y - e.x) * 0.5;
	float u = (p.x - mid) / hw;
	if (abs(u) > 1.0) return 0.0;
	float yc = mix(e.w, e.z, 0.42);
	float arch = sqrt(1.0 - u * u * u * u) * (1.0 - 0.25 * u * u);
	float top = yc + (e.z - yc) * arch;
	float bot = yc - (yc - e.w) * (1.0 - u * u);
	float cov = smoothstep(-px, px, top - p.y) * smoothstep(-px, px, p.y - bot);
	if (cov <= 0.0) return 0.0;
	float up = mix(top, bot, lid.x);            // bord de la paupière du haut
	float lo = mix(bot, top, lid.y * 0.45);     // la paupière du bas ne monte que peu
	lo = min(lo, up);
	// paupière bombée : sombre dans le pli du haut et aux coins (avant, un aplat clair)
	ld = mix(0.50, 0.92, smoothstep(0.0, 0.55, (top - p.y) / max(top - bot, 1e-5))) * mix(1.0, 0.72, smoothstep(0.45, 1.0, abs(u)));
	// blanc de l'oeil : jamais blanc pur, rosé aux coins, ombré sous la paupière
	c = vec3(0.50, 0.47, 0.44) * mix(vec3(1.0), vec3(0.95, 0.66, 0.60), smoothstep(0.55, 1.0, abs(u)));
	float ob = dot(oc, vd);
	float di = ob * ob - dot(oc, oc) + BALL_R * BALL_R;
	vec3 en = normalize(di > 0.0 ? oc - vd * (ob + sqrt(di)) : oc);
	vec3 gd = normalize(vec3(gaze * vec2(0.35, 0.14), 1.0));
	vec3 d = en - gd;
	float rr = length(d) * BALL_R / 0.0058;
	float ir = 1.0 - smoothstep(0.92, 1.0 + px / 0.0058, rr);
	float fib = 0.75 + 0.5 * vnoise(vec2(atan(d.y, d.x) * 9.0, rr * 2.0));
	vec3 ic_col = eye_col.rgb * 1.7 * fib * mix(1.25, 0.7, rr) * (1.0 - 0.75 * smoothstep(0.78, 1.0, rr));
	ic_col = mix(vec3(0.004), ic_col, smoothstep(0.34, 0.42, rr));
	c = mix(c, ic_col, ir);
	c *= mix(0.35, 1.0, smoothstep(0.0, 0.0042, up - p.y));
	g = 1.0;
	// cils : trait sombre au bord de la paupière du haut
	float lash = 1.0 - smoothstep(0.0004, 0.0009 + px, abs(p.y - up));
	s = 1.0 - smoothstep(-px, px, up - p.y) * smoothstep(-px, px, p.y - lo);
	c = mix(c, vec3(0.012, 0.008, 0.006), lash * 0.85 * (1.0 - s));
	// fermée : trait des cils en bas, pli de la paupière en haut
	// (le blanc de l'oeil réapparaissait sous ce trait : ligne claire au bas de l'oeil fermé)
	float shut = smoothstep(0.5, 0.9, lid.x);
	c = mix(c, vec3(0.012, 0.008, 0.006), shut * lash);
	s *= 1.0 - 0.8 * lash * shut;
	g *= 1.0 - max(s, lash);
	return cov;
}

void fragment() {
	if (neck_cut == 1 && rest.y > 1.42) {
		vec2 q = rest.xz - neck_o.xz;
		float ql = max(length(q), 0.001);
		float qc = q.y / ql;
		// rest.y > 1.58 : restes de cheveux de l'ancienne tête
		if (ql < mix(neck_base.y, qc > 0.0 ? neck_base.x : neck_base.z, qc * qc) + 0.002 || rest.y > 1.58) discard;
	}
	if (neck_cut == 2 && rest.y < neck_top.x - neck_top.y * rest.z - 0.005) discard;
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
	vec4 mk = texture(mask_tex, UV);
	vec3 ec = vec3(0.0);
	float eg = 0.0;
	float es = 0.0;
	float ek = 0.0;
	float lidn = 0.0;
	float pxe = max(fwidth(rest.y), 0.00012);
	// direction de la caméra dans le repère de repos : la tête est rigide, les dérivées donnent la rotation
	vec3 t1 = dFdx(VERTEX);
	vec3 t2 = dFdy(VERTEX);
	vec3 r1x = dFdx(rest);
	vec3 r2x = dFdy(rest);
	if (eye_on > 0.5 && rest.z > 0.03) {
		vec3 tn = cross(t1, t2);
		vec3 ray = normalize(VERTEX);
		vec3 vd = normalize((dot(cross(ray, t2), tn) * r1x + dot(cross(t1, ray), tn) * r2x + dot(ray, tn) * cross(r1x, r2x)) / max(dot(tn, tn), 1e-24));
		bool lf = rest.x > 0.0;
		float ld;
		ek = eye(rest.xy, pxe, lf ? eye_l : eye_r, rest - (lf ? ball_l : ball_r), vd, ec, eg, es, ld);
		// paupière fermée : couleur de la peau juste au-dessus, un peu plus rosée
		lidn = ek * es;
		a.rgb = mix(a.rgb, textureLod(albedo_tex, lid_uv, 3.0).rgb * vec3(0.88, 0.76, 0.73) * ld, lidn);
		mk = mix(mk, vec4(1.0, 0.0, 0.0, 1.0), ek);
		ek *= 1.0 - es;
	}
	vec3 base = a.rgb;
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
	// peau (visage, pieds) : masque de la peau, sinon couleur (bords des masques)
	float skin = max(smoothstep(0.06, 0.16, a.r - a.b) * smoothstep(0.15, 0.3, a.r) * (1.0 - max(mk.g, mk.b)), mk.r);
	float hair = is_head * max(mk.g, mk.b);
	vec2 q = UV * detail_scale * mix(1.0, 1.8, skin);
	// le grain s'efface quand il devient plus fin que le pixel (pas de scintillement)
	float fade = 1.0 - smoothstep(0.35, 1.1, length(fwidth(q)));
	float h0 = grain(q);
	float e = 0.35;
	vec2 dg = vec2(grain(q + vec2(e, 0.0)) - h0, grain(q + vec2(0.0, e)) - h0) / e;
	dg *= fade * detail_strength * mix(0.16, 0.07, skin);
	// variations larges, dans l'espace du corps : pas de rupture aux coutures d'UV
	float m = noise3(rest * 14.0) * 0.6 + noise3(rest * 37.0 + 3.3) * 0.4;
	ALBEDO = albedo_k * base * (0.90 + 0.18 * m) * (1.0 - 0.07 * (h0 - 0.5) * fade);
	if (is_head > 0.5) {
		// sang sous la peau : joues et nez un peu plus rouges (vent, soleil), oreilles aussi
		float red = bump(abs(rest.x), 0.040, 0.020) * bump(rest.y, 1.606, 0.018) * step(0.03, rest.z);
		red = max(red, bump(rest.x, 0.0, 0.016) * bump(rest.y, 1.603, 0.014) * step(0.08, rest.z));
		red = max(red, smoothstep(0.076, 0.088, abs(rest.x)) * 0.8);
		ALBEDO *= mix(vec3(1.0), vec3(1.06, 0.86, 0.82), red * skin * 0.7);
	}
	if (neck_cut == 2) {
		// ombre et léger frottement de la peau au ras du col
		float cd = rest.y - (neck_top.x - neck_top.y * rest.z);
		ALBEDO *= mix(vec3(1.0), vec3(0.50, 0.42, 0.40), 1.0 - smoothstep(-0.001, 0.010, cd));
	}
	float sat = mix(suit_sat, skin_sat, max(skin, mk.r));
	ALBEDO = mix(vec3(dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722))), ALBEDO, sat);
	// mouillé après une chute : le tissu fonce et prend un satiné, sans devenir un miroir ;
	// seuls quelques filets d'eau brillent vraiment
	float wx = clamp(wet_x, 0.0, 1.0) * (0.6 + 0.4 * smoothstep(0.25, 0.75, m));
	ALBEDO *= 1.0 - wx * mix(0.30, 0.06, skin);
	float dry = mix(suit_rough, skin_rough, skin);
	dry = mix(dry, hair_rough, hair);
	// la texture ne fait que nuancer (coutures, panneaux), elle ne décide plus du brillant
	float ro = dry + 0.30 * (orm.g - 0.55) + 0.10 * (m - 0.5) + 0.1 * (h0 - 0.5) * fade;
	float drip = wx > 0.02 ? smoothstep(0.66, 0.74, noise3(rest * vec3(95.0, 22.0, 95.0))) : 0.0;
	float wr = mix(0.50, 0.38, skin) - 0.16 * drip;
	ROUGHNESS = clamp(mix(ro, wr, wx * 0.85), 0.2, 1.0);
	METALLIC = 0.0;
	SPECULAR = mix(mix(mix(0.28, 0.40, skin), 0.20, hair), 0.5, wx);
	SSS_STRENGTH = sss * skin * (1.0 - hair);
	vec3 nm = texture(normal_tex, UV).rgb;
	nm.xy -= dg;
	NORMAL_MAP_DEPTH = 1.0;
	// plis : relief calculé dans l'espace du corps, adouci quand le pixel devient trop gros
	float cloth = (1.0 - skin) * (1.0 - is_head);
	float pxs = length(fwidth(VERTEX));
	float h = 0.0;
	bool plis = cloth > 0.01 && pxs < 0.013;
	if (plis) {
		float n3 = noise3(rest * 17.0) * 0.7 + noise3(rest * 41.0) * 0.3;
		h = fold_h(rest, n3) * fold * (1.0 - smoothstep(0.004, 0.013, pxs));
		ALBEDO *= 1.0 + cloth * clamp((h - 0.0005) * 90.0, -0.08, 0.10);
	}
	float hx = dFdx(h);   // dérivées hors des branches : indéfinies dedans
	float hy = dFdy(h);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	if (plis) {
		vec3 r1 = cross(dy, NORMAL);
		vec3 r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		vec3 gr = sign(det) * (hx * r1 + hy * r2);
		NORMAL = normalize(mix(NORMAL, normalize(abs(det) * NORMAL - gr), cloth));
	}
	if (is_head > 0.5) {
		ALBEDO = mix(ALBEDO, ec, ek);
		ROUGHNESS = mix(ROUGHNESS, 0.10, ek * eg);
		SPECULAR = mix(SPECULAR, 0.5, ek);
		SSS_STRENGTH *= 1.0 - ek;
		nm = mix(nm, vec3(0.5, 0.5, 1.0), max(ek, lidn));
		// intérieur de la bouche : la mince bande entre les lèvres s'étire quand la mâchoire descend
		float bo = mouth_open * (1.0 - smoothstep(0.0006, 0.0014, abs(rest.y - mouth_y))) * (1.0 - smoothstep(0.016, 0.022, abs(rest.x))) * step(0.05, rest.z);
		ALBEDO = mix(ALBEDO, vec3(0.03, 0.008, 0.007), clamp(bo * 1.5, 0.0, 1.0));
	}
	NORMAL_MAP = nm;
}
