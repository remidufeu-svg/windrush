shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx, shadows_disabled;
#include "res://shaders/cloud_shadow.gdshaderinc"
//VAGUE_SURF (ligne remplacée par scripts/world/surf_wave.gd quand la vague de surf du mode trailer est là)
// perfs : la mer ne lit pas la carte d'ombre du soleil (ombres douces PCSS sur toute l'eau à
// moins de 60 m : coûteux). Les ombres sur l'eau sont calculées ici : planchistes (gear_shadow),
// phares, bouées, bateaux, rochers et éoliennes (sea_shadow), choisis par sea_shadows.gd.

// Vagues de Gerstner (mêmes formules que scripts/world/wave_field.gd)
uniform vec4 wave_a[16];   // dir.x, dir.z, longueur d'onde, amplitude
uniform vec4 wave_b[16];   // cambrure, phase, famille, célérité
// zone de houle régulière (WaveField.sz_*) : centre x/z, demi-longueur (sens de la houle), demi-largeur
// (z <= 0 : pas de zone), deux trains (dir.x, dir.z, longueur d'onde, amplitude), cambrure et phase de chacun
uniform vec4 sz_a = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 sz_t0 = vec4(0.0, 1.0, 80.0, 0.0);
uniform vec4 sz_t1 = vec4(0.0, 1.0, 56.0, 0.0);
uniform vec4 sz_p = vec4(0.7, 0.4, 0.6, 2.1);
uniform vec2 sea_dir = vec2(1.0, 0.0);   // sens de la mer du vent (WaveField.sea_dir)
uniform float time_s = 0.0;
uniform vec3 cam_center = vec3(0.0);

uniform sampler2D depth_tex : filter_linear, repeat_disable;
uniform float shore_rough = 0.0;   // 1 = bord de côte cassé (Porz Gwenn) : écume par paquets, trous, épaisseur variable
uniform vec4 depth_rect = vec4(-1700.0, -1700.0, 3400.0, 2600.0);
uniform sampler2D gust_tex : filter_linear, repeat_enable;
uniform vec2 gust_offset = vec2(0.0);
uniform float gust_tile = 900.0;
uniform float gust_amount = 0.25;
// rafales visibles (Wind.gp_a / gp_b, même forme que Wind.patch01) : (centre, demi-axes) et
// (intensité, axe du vent)
uniform vec4 gp_a[8];
uniform vec4 gp_b[8];
uniform sampler2D micro_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// dauphins (Ocean.add_ring_splash) : impacts x, z, instant, force ; boîte = centre x, z, rayon, nombre (0 = aucun calcul)
uniform vec4 ring_sp[8];
uniform vec4 ring_box = vec4(0.0);
uniform sampler2D foam_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lace_tex : filter_linear_mipmap_anisotropic, repeat_enable;     // réseau de bulles
uniform sampler2D smooth_tex : filter_linear_mipmap, repeat_enable;   // bruit doux
// matière de l'écume (tools/ecume_tex.py) : ordre de disparition, relief du bouillon, grandes plaques
uniform sampler2D foam_mat : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 splashes[2];   // chutes du rider : x, z, instant, force
uniform vec4 wake_pts[24];  // sillage : x, z (monde), âge (s), force ; le plus récent en premier
uniform float wake_s[24];   // distance parcourue à chaque point (m) : le motif d'écume y est accroché
uniform int wake_n = 0;
uniform float wake_r0 = 0.0;   // rayon du disque de départ du sillage (80 % de la largeur de la planche / 2)
// Réglages > Game > Irrégularité de la trace d'eau : 0 = deux cordons réguliers, 1 = normal, 2 = très cassée
uniform float wake_chaos = 1.0;
// traînées des autres planchistes (rider_trails.gd) : 12 x 20 points (x, z monde, âge s, force), distance
// parcourue, boîte (cx, cz, rayon, nb points)
const int AI_PTS = 20;
uniform vec4 ai_tr[240];
uniform float ai_tr_s[240];
uniform vec4 ai_tr_box[12];
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// filter_nearest : en linéaire, le bord d'une silhouette (rider, voile, planche) se mélange au ciel et
// donne une profondeur qui n'existe pas, donc des points parasites autour du personnage (voir depth_far)
uniform sampler2D depth_buf : hint_depth_texture, repeat_disable, filter_nearest;

uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float wind_ms = 9.0;
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.5);
uniform vec3 sun_col : source_color = vec3(1.0, 0.95, 0.88);

uniform vec3 deep_col : source_color = vec3(0.012, 0.045, 0.052);
uniform vec3 mid_col : source_color = vec3(0.025, 0.085, 0.085);
uniform vec3 shallow_col : source_color = vec3(0.1, 0.38, 0.38);
uniform vec3 sss_col : source_color = vec3(0.08, 0.3, 0.26);
uniform vec3 foam_col : source_color = vec3(0.86, 0.89, 0.88);
uniform vec3 absorb = vec3(0.62, 0.14, 0.12);
uniform vec3 inscatter : source_color = vec3(0.03, 0.2, 0.27);   // bleu de l'eau vue à travers

uniform float foam_on = 1.0;
uniform float sss_on = 1.0;
uniform float micro_on = 1.0;
uniform float refr_on = 1.0;
uniform float gust_on = 1.0;
uniform float shore_on = 1.0;
uniform float ssr_on = 0.0;   // reflets nets (coûteux)
uniform float ssr_dist = 300.0;   // portée des reflets nets (Porz Gwenn : îles lointaines)
uniform float curl_on = 1.0;  // déferlantes 3D des vagues de bord
uniform float fx_on = 1.0;    // effets photoréalistes (Settings photo_fx) : bulles de l'écume
uniform float rain = 0.0;
uniform float gust_boost = 0.0;  // 23 déc. : rafales visibles plus marquées par gros temps (0..1, Settings.storm_fx)
uniform float storm = 0.0;  // 0..1 : tempête (STORM CHALLENGE) : eau sombre gris-vert, écume partout
uniform float giga = 0.0;   // mode Nazaré (identique à WaveField.giga)
uniform float rage = 0.0;   // STORM : lames raides et croisées (identique à WaveField.rage)
uniform vec4 reefs[4];   // x, z, rayon, profondeur du plateau
// Hookoka : barrière de récif le long de la côte ; la houle y casse là où le fond remonte
uniform float reef_line_on = 0.0;
// r = distance signée à la crête du récif en m (-100..400, > 0 côté terre), g = 1 hors des passes
uniform sampler2D reef_tex : filter_linear, repeat_disable;
// vagues qui percutent les rochers (scripts/world/rock_surf.gd) : x, z, rayon, force ;
// rk_t = temps de la dernière percussion ; rk_box = centre, rayon englobant, nombre
uniform vec4 rk_a[24];
uniform float rk_t[24];
uniform vec4 rk_box = vec4(0.0);
// Map Dakala : lagon (r = ni houle ni vagues de bord, petit clapot ; g = clarté de l'eau)
uniform sampler2D lagoon_tex : filter_linear, repeat_disable;
uniform float lagoon_on = 0.0;
uniform vec3 lagoon_col : source_color = vec3(0.12, 0.5, 0.47);
// ombre portée du planchiste (projetée le long du soleil sur le plan d'eau, calculée côté CPU)
uniform vec2 sh_tri[3];      // voile : point d'amure, tête, point d'écoute
uniform vec4 sh_board;       // centre x, z, axe x, z
uniform vec4 boat_a[32];     // bateaux au mouillage : x, z, axe x, axe z
uniform vec4 boat_b[32];     // longueur, largeur, hauteur du mât (0 = vedette)
uniform int boat_n = 0;
uniform vec4 boat_box = vec4(0.0);
uniform vec4 sh_body;        // segment pieds -> tête (x0, z0, x1, z1)
uniform float sh_on = 0.0;   // intensité (0 : pas d'ombre)
uniform float sh_y = 0.0;    // hauteur de l'eau sous la planche : plan de projection de son ombre
// ombres des autres planchistes, mêmes formes que ci-dessus (scripts/world/sea_shadows.gd)
uniform vec2 gr_tri[12];
uniform vec4 gr_board[4];
uniform vec4 gr_body[4];
uniform vec2 gr_par[4];      // intensité, hauteur de l'eau
uniform int gr_n = 0;
// ombres des objets posés sur l'eau : base = segment (centre +- demi-axe), poussée le long du soleil
uniform vec4 oc_a[16];       // centre x, z, rayon englobant, intensité
uniform vec4 oc_b[16];       // demi-axe x, z, rayon en bas, rayon en haut
uniform vec4 oc_c[16];       // longueur de l'ombre x, z
uniform int oc_n = 0;
uniform float oc_soft = 0.02;   // flou par mètre d'ombre (soleil voilé : plus grand)
// ligne de départ / d'arrivée peinte sur l'eau (Race) : teinte en pointillés, pas de géométrie
// sargasses (sargassum.gd) : amas d'algues dessinés dans l'eau, ils suivent la houle
uniform bool weed_on = false;
uniform vec4 weed_rect = vec4(0.0, 0.0, 1.0, 1.0);   // coin x, z et taille de la carte des amas
uniform sampler2D weed_map : filter_linear_mipmap, repeat_disable;   // épaisseur des algues
uniform sampler2D weed_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // couleur, hauteur
uniform sampler2D weed_nm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 rl_geo = vec4(0.0);    // centre x, z ; direction de la ligne x, z
uniform vec4 rl_par = vec4(0.0);    // demi-longueur, opacité (0 = rien), zone interdite 0..1, arrivée (1 = damier)
uniform vec3 rl_col : source_color = vec3(0.95, 0.1, 0.08);
// planche : centre x, z et axe avant x, z ; vitesse en m/s (micro-mousse et petits remous autour)
// Reflet du gréement du joueur : triangle de la voile (amure, tête, écoute), corps (pieds,
// tête), texture de la voile, éclairage moyen ; calculé par rayon réfléchi analytique
uniform vec3 rf_tri[3];
uniform vec3 rf_feet = vec3(0.0);
uniform vec3 rf_head = vec3(0.0);
uniform sampler2D rf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 rf_lit : source_color = vec3(0.8);
uniform vec3 rf_body_col : source_color = vec3(0.04, 0.05, 0.07);
uniform float rf_on = 0.0;
uniform float sun_k = 1.0;   // soleil franc (1) ou caché (0) : pointes des vaguelettes
// ombres des nuages sur la mer : carte globale (cloud_shadow.gdshaderinc) ; cl_cover > 0 = actives
uniform float cl_cover = 0.0;   // 0 : pas d'ombre (nuages coupés)
uniform vec4 board_fx = vec4(0.0, 0.0, 0.0, -1.0);
uniform vec4 board_hull = vec4(0.0);   // carène : longueur, demi-largeur, centre (x avant), 1 = posée
uniform float board_spd = 0.0;
// maillage polaire (Ocean.build_mesh) : écart entre sommets ≈ max(mesh_s0, distance * mesh_k)
uniform float mesh_k = 0.062;
uniform float mesh_s0 = 0.55;

// impacts de pluie : petits anneaux qui s'ouvrent et s'effacent (deux couches de cellules)
vec2 rain_ripples(vec2 p, float t, float amount) {
	vec2 acc = vec2(0.0);
	vec2 q = p * 1.7;
	for (int l = 0; l < 2; l++) {
		vec2 cell = floor(q);
		vec2 f = fract(q) - 0.5;
		float h = fract(sin(dot(cell + float(l) * 7.31, vec2(127.1, 311.7))) * 43758.5453);
		if (h < amount) {
			float tt = fract(t * 1.4 + h * 9.0);
			vec2 c = (vec2(fract(h * 13.7), fract(h * 71.3)) - 0.5) * 0.5;
			vec2 dv = f - c;
			float r = length(dv);
			float R = tt * 0.42;
			float ring = sin((r - R) * 55.0) * exp(-abs(r - R) * 22.0) * (1.0 - tt);
			acc += (r > 0.001 ? dv / r : vec2(0.0)) * ring;
		}
		q = q * 1.63 + 3.7;
	}
	return acc;
}

// Profondeur écran la plus lointaine parmi le pixel et ses 4 voisins (0 = ciel, 1 = objectif) : sur le
// contour d'un objet, on garde le fond et jamais l'objet.
float depth_far(vec2 uv) {
	vec2 px = 1.0 / vec2(textureSize(depth_buf, 0));
	float d = textureLod(depth_buf, uv, 0.0).r;
	d = min(d, min(textureLod(depth_buf, uv + vec2(px.x, 0.0), 0.0).r, textureLod(depth_buf, uv - vec2(px.x, 0.0), 0.0).r));
	return min(d, min(textureLod(depth_buf, uv + vec2(0.0, px.y), 0.0).r, textureLod(depth_buf, uv - vec2(0.0, px.y), 0.0).r));
}

varying vec2 base_xz;
varying float v_depth;
varying float v_crest;
varying float v_height;
varying float v_dist;
varying float v_roll;    // STORM : épaisseur du rouleau d'écume (m)
varying float v_bw;      // > 0 : un bateau remue l'eau près d'ici (évite le calcul au pixel partout ailleurs)
varying float v_fin;     // 1 : maillage fin de la vague de surf
varying vec2 v_world;   // position monde (x, z) de l'eau, houle comprise : les sillages y sont dessinés

// les cartes du relief ont leur premier et leur dernier point sur les bords du rectangle (Terrain.height_fast) : sans
// ce recalage, la carte est lue jusqu'à un demi-texel (3,4 m) à côté et les vagues de bord se décalent de la physique
vec2 grid_uv(vec2 uv, vec2 n) { return (uv * (n - 1.0) + 0.5) / n; }
float water_depth(vec2 p) {
	vec2 uv = (p - depth_rect.xy) / depth_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return 30.0;   // comme Terrain.height_fast
	return -texture(depth_tex, grid_uv(uv, vec2(textureSize(depth_tex, 0)))).r;
}

// côte vue par les vagues de bord : x = distance à la côte lissée, y = cap de la normale
// vers la terre, z = présence (zone de largeur variable). Identique à Terrain.coast_at.
vec3 coast_at(vec2 p) {
	vec2 uv = (p - depth_rect.xy) / depth_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return vec3(-1000.0, 1.5707963, 0.0);
	vec4 t = texture(depth_tex, grid_uv(uv, vec2(textureSize(depth_tex, 0))));
	return vec3(t.g, t.a, t.b);
}

// Dakala : part de lagon (x) et clarté de l'eau (y) ; rien sur Frénétrat (lagoon_on = 0)
vec2 lagoon_at(vec2 p) {
	if (lagoon_on < 0.5) return vec2(0.0);
	vec2 uv = (p - depth_rect.xy) / depth_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return vec2(0.0, 0.55);
	return texture(lagoon_tex, grid_uv(uv, vec2(textureSize(lagoon_tex, 0)))).rg;
}
// part de chaque famille gardée dans le lagon : petit clapot, ni houle ni vagues de bord
// (identique à WaveField)
float lag_k(float kind, float lg) {
	return (kind > 0.5 && kind < 1.5) ? mix(1.0, 0.38, lg) : 1.0 - lg;
}

// le creux ne doit jamais descendre jusqu'au fond : si la somme des amplitudes dépasse
// ~85 % de la profondeur, toutes les vagues sont réduites ensemble (identique à WaveField)
float bottom_k(float amp_sum, float depth) {
	return min(1.0, max(depth - 0.15, 0.0) * 0.85 / max(amp_sum, 0.0001));
}

// cambrure limite d'une composante du clapot (A·k), groupes compris : au gros temps le clapot
// plafonne et ses crêtes s'aiguisent au lieu de grossir en bosses rondes (identique à
// WaveField.SAT_AK / sat_amp)
const float SAT_AK = 0.11;
float sat_amp(float A, float k) {
	float c = SAT_AK / k;
	return A / sqrt(1.0 + (A / c) * (A / c));
}

// vagues de bord (14 déc.) : la houle qui monte sur les petits fonds puis casse.
// Identiques à WaveField.shore_depth_k / shore_sat / shore_ratio (SHORE_GAMMA 0,42).
float shore_depth_k(float depth) {
	return (1.0 - smoothstep(4.5, 11.0, depth)) * (0.72 + 0.28 * (1.0 - smoothstep(1.5, 6.0, depth)));
}
float shore_sat(float A, float depth) {
	float c = 0.42 * max(depth, 0.02);
	return A / sqrt(1.0 + (A / c) * (A / c));
}
float shore_ratio(float A, float depth) {
	return A / (0.42 * max(depth, 0.02));
}

// zone de houle régulière : présence au point (identique à WaveField._sz_mask) et part gardée
// de la houle du large / du clapot dans la zone (identique à WaveField.sample)
float sz_mask(vec2 p, float depth, float lagoon) {
	if (sz_a.z <= 0.0 || sz_t0.w <= 0.0) return 0.0;
	vec2 d = normalize(sz_t0.xy);
	vec2 q = p - sz_a.xy;
	float r = length(vec2(dot(q, d) / sz_a.z, dot(q, vec2(-d.y, d.x)) / sz_a.w));
	return (1.0 - smoothstep(0.5, 1.0, r)) * smoothstep(7.0, 14.0, depth) * (1.0 - lagoon);
}
float sz_damp(float kind, float m) {
	return kind < 0.5 ? 1.0 - 0.85 * m : (kind < 1.5 ? 1.0 - 0.45 * m : 1.0);
}

// Bretagne : bassins des ports derrière leurs digues (identique à WaveField.port_k / _port_damp)
uniform vec4 port_a = vec4(0.0);    // centre x, z, demi-largeurs ; z <= 0 : pas de port
uniform vec4 port_b = vec4(0.0);
uniform vec3 port_p = vec3(40.0, 0.0, 0.0);   // fondu (m), part arrêtée de la houle, du clapot
float port_box(vec2 p, vec4 r) {
	return 1.0 - smoothstep(0.0, port_p.x, length(max(abs(p - r.xy) - r.zw, vec2(0.0))));
}
float port_k(vec2 p) {
	return port_a.z <= 0.0 ? 0.0 : max(port_box(p, port_a), port_box(p, port_b));
}
float port_damp(float kind, float k) {
	return 1.0 - (kind > 0.5 && kind < 1.5 ? port_p.z : port_p.y) * k;
}

float kind_mask(float kind, float depth, float band) {
	if (kind < 0.5) return giga > 0.0 ? smoothstep(5.0, 27.0, depth) * 0.97 + 0.03 : clamp(depth / 10.0, 0.18, 1.0);
	if (kind < 1.5) return clamp(depth / 6.0, 0.25, 1.0);
	return shore_on * shore_depth_k(depth) * band;
}

// vecteur d'onde (≈ unitaire) et phase spatiale : les vagues de bord arrivent face à la côte
vec2 kdir(vec4 a, float kind, vec3 co) {
	if (kind < 1.5) return a.xy;
	return vec2(cos(co.y), sin(co.y)) * a.y + vec2(a.x, 0.0);
}
// hachage en entiers et bruit de valeur lissé (identiques à wave_field.gd). Entiers obligatoires : l'ancien hachage
// à virgule donnait 0,999 au processeur et 0,0005 ici dans 1 case sur 150, donc une vague deux fois moins haute
// d'un côté que de l'autre (planche et caméra sous l'eau en STORM, 1er janv. 2027)
int perm289(int x) { return (34 * x + 1) * x % 289; }
float h2(float i, float j) {
	// jamais de % sur un entier négatif : Godot le calcule en non signé, le résultat est faux (moitié de la mer
	// décalée de la physique, 1er janv. 2027). Le décalage est un multiple de 289.
	int a = (int(i) + 289000000) % 289, b = (int(j) + 289000000) % 289;
	return float(perm289(perm289(a) + b)) / 288.0;
}
float vn(float x, float y) {
	float i = floor(x), j = floor(y);
	float fx = x - i, fy = y - j;
	fx = fx * fx * (3.0 - 2.0 * fx);
	fy = fy * fy * (3.0 - 2.0 * fy);
	return mix(mix(h2(i, j), h2(i + 1.0, j), fx), mix(h2(i, j + 1.0), h2(i + 1.0, j + 1.0), fx), fy);
}
// vagues de bord : enveloppe qui voyage avec la crête (épaisseur variable, crêtes qui ont
// une fin) et avance de tronçons entiers. Identique à WaveField._shore_env.
vec2 shore_env(vec4 a, vec4 b, vec2 p, vec3 co, float t) {
	if (b.z < 1.5) return vec2(1.0, 0.0);
	float seed = b.y * 13.0;
	float travel = a.y * co.x + a.x * p.x - b.w * t;
	float env = smoothstep(0.26, 0.72, vn(p.x / 42.0 + seed, travel / 55.0)) * 1.35;
	float off = (vn(p.x / 110.0 + seed, 7.3 + t * 0.015) - 0.5) * 18.0;
	return vec2(env, off);
}
// bruit doux lu au bon niveau de mip (k : échelle de la lecture, fw : pixel en texels)
float tsm(vec2 uv, float k, float fw) {
	// niveau de mip relevé : le bruit 8 bits, agrandi, fait des marches d'escalier dans les seuils
	return textureLod(smooth_tex, uv, log2(max(fw * k * 2.5, 1.0))).r;
}
// distance signée à un triangle (négative dedans)
float sd_tri(vec2 p, vec2 a, vec2 b, vec2 c) {
	vec2 e0 = b - a, e1 = c - b, e2 = a - c;
	vec2 v0 = p - a, v1 = p - b, v2 = p - c;
	vec2 pq0 = v0 - e0 * clamp(dot(v0, e0) / max(dot(e0, e0), 1e-5), 0.0, 1.0);
	vec2 pq1 = v1 - e1 * clamp(dot(v1, e1) / max(dot(e1, e1), 1e-5), 0.0, 1.0);
	vec2 pq2 = v2 - e2 * clamp(dot(v2, e2) / max(dot(e2, e2), 1e-5), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	vec2 d = min(min(vec2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
		vec2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))),
		vec2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));
	return -sqrt(d.x) * sign(d.y);
}
// ombre douce de la voile, de la planche et du corps sur l'eau (0..1)
// base sous-marine : jour qui reste sur la mer au fond des alvéoles (1 dehors), comme penombre() de bake_base.py
uniform vec4 abri_a = vec4(0.0, 0.0, 1.0, 0.0);   // centre x, z, cos et sin du cap
uniform vec2 abri_b = vec2(0.0);                  // demi-largeur, demi-longueur ; 0 = pas d'abri
uniform vec3 abri_c = vec3(0.0);                  // trou du toit : x, z locaux, rayon
float abri(vec2 p) {
	vec2 q = p - abri_a.xy;
	q = vec2(q.x * abri_a.z + q.y * abri_a.w, q.y * abri_a.z - q.x * abri_a.w);
	if (abs(q.x) >= abri_b.x || abs(q.y) >= abri_b.y) {
		return 1.0;
	}
	float k = 0.05 + 0.95 * exp(-max(abri_b.y - abs(q.y) - 1.0, 0.0) / 8.0);
	float trou = abs(q.x - abri_c.x) < 8.6 ? 0.75 * exp(-max(distance(q, abri_c.xy) - abri_c.z, 0.0) / 6.0) : 0.0;
	return max(k, trou);
}
// ombre d'un planchiste ; q : point de l'eau ramené le long du soleil dans le plan de projection.
// Voile (translucide, un peu plus claire), planche et corps ; de plus en plus floue loin de la planche.
float gear_shadow(vec2 q, vec2 t0, vec2 t1, vec2 t2, vec4 board, vec4 body) {
	vec2 d = q - board.xy;
	float far2 = max(max(dot(t0 - board.xy, t0 - board.xy), dot(t1 - board.xy, t1 - board.xy)), dot(t2 - board.xy, t2 - board.xy));
	float r = sqrt(far2) + 2.0;
	float d2 = dot(d, d);
	if (d2 > r * r) return 0.0;
	float pen = 0.10 + sqrt(d2) * (0.02 + oc_soft) + v_dist * 0.0015;
	float st = 1.0 - smoothstep(-pen, pen, sd_tri(q, t0, t1, t2));
	vec2 ax = board.zw;
	vec2 l = vec2(dot(d, ax), dot(d, vec2(-ax.y, ax.x)));
	float sb = 1.0 - smoothstep(0.75, 1.25, length(l / vec2(1.25, 0.38)));
	vec2 ab = body.zw - body.xy;
	float t = clamp(dot(q - body.xy, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
	float sc = 1.0 - smoothstep(0.24 - pen, 0.24 + pen, length(q - body.xy - ab * t));
	return max(max(st * 0.8, sb), sc);
}
float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 e = b - a;
	return length(p - a - e * clamp(dot(p - a, e) / max(dot(e, e), 1e-5), 0.0, 1.0));
}
// planchistes et objets : 0 (plein soleil) à 1 (ombre pleine) au point de l'eau w, à la hauteur y
float sea_shadow(vec2 w, float y) {
	vec2 sd = -sun_dir.xz / max(sun_dir.y, 0.08);
	float s = 0.0;
	if (sh_on > 0.0) {
		s = gear_shadow(w + sd * (y - sh_y), sh_tri[0], sh_tri[1], sh_tri[2], sh_board, sh_body) * sh_on;
	}
	for (int i = 0; i < gr_n; i++) {
		int k = i * 3;
		s = max(s, gear_shadow(w + sd * (y - gr_par[i].y), gr_tri[k], gr_tri[k + 1], gr_tri[k + 2], gr_board[i], gr_body[i]) * gr_par[i].x);
	}
	vec2 q = w + sd * y;
	for (int i = 0; i < oc_n; i++) {
		vec4 a = oc_a[i];
		vec2 d = q - a.xy;
		if (dot(d, d) > a.z * a.z) continue;
		vec4 b = oc_b[i];
		vec2 S = oc_c[i].xy;
		vec2 U = b.xy;
		float t = clamp(dot(d, S) / max(dot(S, S), 1e-4), 0.0, 1.0);
		float dist;
		if (dot(U, U) < 0.01) {
			dist = length(d - S * t);          // mât, tour, bouée
		} else {
			// coque, digue : parallélogramme balayé par la base le long du soleil
			float det = U.x * S.y - U.y * S.x;
			dist = min(min(seg_dist(d, -U, U), seg_dist(d, S - U, S + U)), min(seg_dist(d, U, U + S), seg_dist(d, -U, S - U)));
			if (abs(det) > 1e-3) {
				float u = (d.x * S.y - d.y * S.x) / det;
				float v = (U.x * d.y - U.y * d.x) / det;
				if (abs(u) < 1.0 && v > 0.0 && v < 1.0) dist = 0.0;
			}
		}
		dist -= mix(b.z, b.w, t);
		float pen = 0.12 + t * length(S) * oc_soft + v_dist * 0.002;
		s = max(s, (1.0 - smoothstep(-pen, pen, dist)) * a.w);
	}
	return s;
}

// ombre des bateaux au mouillage : coque (ellipse décalée du franc-bord) et mât
float boat_shadow(vec2 p) {
	if (boat_n == 0 || p.x < boat_box.x || p.y < boat_box.y || p.x > boat_box.z || p.y > boat_box.w) return 0.0;
	vec2 sd = -sun_dir.xz / max(sun_dir.y, 0.3);
	float s = 0.0;
	for (int i = 0; i < 32; i++) {
		if (i >= boat_n) break;
		vec4 a = boat_a[i];
		vec4 b = boat_b[i];
		vec2 d = p - a.xy;
		if (dot(d, d) > 1600.0) continue;
		vec2 ax = a.zw;
		vec2 q = d - sd * 0.75;
		vec2 l = vec2(dot(q, ax), dot(q, vec2(-ax.y, ax.x)));
		float e = length(l / vec2(b.x * 0.52, b.y * 0.55));
		s = max(s, 1.0 - smoothstep(0.75, 1.2, e));
		if (b.z > 0.0) {
			vec2 m0 = a.xy + ax * b.x * 0.1 + sd * 0.75;
			vec2 mm = sd * (b.z - 0.75);
			float t = clamp(dot(p - m0, mm) / max(dot(mm, mm), 1e-3), 0.0, 1.0);
			float dl = length(p - m0 - mm * t);
			s = max(s, (1.0 - smoothstep(0.05, 0.3, dl)) * 0.6 * (1.0 - t * 0.4));
		}
	}
	return s * clamp(sun_dir.y * 4.0, 0.0, 1.0);
}

// Eau repoussée par les ferries et les zodiacs : lame d'étrave, bosse d'hélice et crêtes en V de Kelvin. Formules et réglages
// expliqués dans boat_wake.gd, identiques ici : toute retouche se fait des DEUX côtés.
const int BW_SLOTS = 7;
const int BW_N = 16;
const float BW_U[2] = {10.0, 15.0};
const float BW_OFF_W[2] = {5.4, 1.15};
const float BW_OFF_R[2] = {1.5, 5.0};
const float BW_OFF_V[2] = {1.3, 1.5};
const float BW_SG_0[2] = {1.7, 0.6};
const float BW_SG_A[2] = {0.35, 0.5};
const float BW_H[2] = {1.5, 0.45};
const float BW_RISE[2] = {0.9, 0.2};
const float BW_DECAY[2] = {3.2, 1.0};
const float BW_KA[2] = {1.5, 1.7};
const float BW_KC[2] = {0.8, 1.2};
const float BW_KM[2] = {0.15, 0.6};
const float BW_KS[2] = {60.0, 22.0};
const float BW_KR[2] = {0.3535, 0.26};
const float BW_STERN[2] = {42.0, 4.0};
const float BW_HUMP[2] = {0.45, 0.2};
const float BW_HUMP_L[2] = {6.0, 1.8};
const float BW_HUMP_W[2] = {3.6, 0.75};
const float BW_LIFE[2] = {17.0, 5.5};
const float BW_BOW_H[2] = {0.9, 0.3};
const float BW_BOW_S[2] = {0.8, 0.3};
// écume seulement (pas dans boat_wake.gd)
const float BW_CHURN[2] = {4.6, 0.8};     // m : demi-largeur de l'eau battue par l'hélice
const float BW_CHURN_T[2] = {4.5, 1.3};   // s : durée du blanc plein, trois fois plus pour la dentelle
const float BW_GRAIN[2] = {0.11, 0.42};   // 1/m : taille des morsures du bord de la mousse
uniform vec4 bw_pts[112];   // x, z, âge (s), force ; l'étrave en premier
uniform vec4 bw_box[7];     // x min, z min, x max, z max
uniform vec4 bw_bow[7];     // cap x, z, force du bourrelet
uniform int bw_n[7];
uniform bool bw_on = false;
// (hauteur, pente x, pente z, écume). cell : pas du maillage (m), 0 au pixel ; une vague plus fine que le maillage est
// élargie et abaissée, sinon elle clignote en dents de scie au loin.
vec4 boat_wake(vec2 p, float cell) {
	vec4 res = vec4(0.0);   // au sommet (cell > 0), .w = 1 à portée d'un sillage, marge de deux mailles comprise
	if (!bw_on) return res;
	for (int i = 0; i < BW_SLOTS; i++) {
		int n = bw_n[i];
		vec4 bx = bw_box[i];
		if (n < 1 || p.x < bx.x - 2.0 * cell || p.y < bx.y - 2.0 * cell || p.x > bx.z + 2.0 * cell || p.y > bx.w + 2.0 * cell) continue;
		int f = i < 2 ? 0 : 1;
		int i0 = i * BW_N;
		float foam = 0.0;
		vec4 bw = bw_bow[i];
		if (bw.z > 0.01) {
			float s = BW_BOW_S[f];
			vec2 q0 = (p - bw_pts[i0].xy) / s;
			float l = dot(q0, vec2(-bw.y, bw.x));
			float bb = dot(q0, bw.xy) - 2.0 + 0.16 * l * l;
			float b = bb / 1.9;
			if (abs(b) < 3.0 && abs(l) < 14.0) {
				float hb = BW_BOW_H[f] * bw.z * exp(-b * b - l * l / 30.0) * min(1.0, 2.4 * s / max(cell, 0.01));
				float da = -2.0 * b / 1.9 * hb / s;
				float dl = da * 0.32 * l - l / 15.0 * hb / s;
				res.xyz += vec3(hb, da * bw.xy + dl * vec2(-bw.y, bw.x));
				float fb = (bb + 0.6) / 2.6;
				foam = 1.5 * min(bw.z, 1.0) * exp(-fb * fb - l * l / 45.0);
			}
		}
		float bd = 1e9;
		vec2 bv = vec2(0.0);
		vec2 aft = vec2(0.0);
		float age = 0.0;
		float k = 0.0;
		for (int j = 0; j < BW_N - 1; j++) {
			if (j + 1 >= n) break;
			vec4 a = bw_pts[i0 + j];
			vec4 b = bw_pts[i0 + j + 1];
			vec2 s = b.xy - a.xy;
			float t = clamp(dot(p - a.xy, s) / max(dot(s, s), 0.01), 0.0, 1.0);
			vec2 dv = p - a.xy - s * t;
			float d = dot(dv, dv);
			if (d < bd) {
				bd = d;
				bv = dv;
				aft = s;
				age = mix(a.z, b.z, t);
				k = mix(a.w, b.w, t);
			}
		}
		float dist = sqrt(bd);
		float off = BW_OFF_W[f] * (1.0 - exp(-age * BW_OFF_R[f])) + BW_OFF_V[f] * age;
		float sg0 = BW_SG_0[f] + BW_SG_A[f] * age;
		float sd = BW_U[f] * age;
		float reach = max(off + 3.0 * max(sg0, cell * 0.8), 2.2 + (BW_KR[f] + 0.055) * sd);
		if (cell > 0.0 && (n < 2 || dist < max(reach, 14.0 * BW_BOW_S[f]) + 2.0 * cell)) res.w = 1.0;
		if (n > 1 && dist < reach) {
			float up = k * (1.0 - smoothstep(0.7, 1.0, age / BW_LIFE[f]));
			vec2 g = vec2(0.0);   // pente vers l'arrière, vers le côté
			// lame d'étrave
			float sg = max(sg0, cell * 0.8);
			float u = (dist - off) / sg;
			if (abs(u) < 3.5) {
				float h = BW_H[f] * up * smoothstep(0.0, BW_RISE[f], age) * exp(-age / BW_DECAY[f] - 0.5 * u * u) * sg0 / sg;
				res.x += h;
				g.y -= u / sg * h;
			}
			// bosse derrière l'hélice
			float v = (sd - BW_STERN[f] - BW_HUMP_L[f] * 1.4) / BW_HUMP_L[f];
			float w = dist / BW_HUMP_W[f];
			if (abs(v) < 2.5 && w < 2.5) {
				float h = BW_HUMP[f] * up * exp(-v * v - w * w) * min(1.0, BW_HUMP_W[f] / max(cell, 0.01));
				res.x += h;
				g -= 2.0 * h * vec2(v / BW_HUMP_L[f], w / BW_HUMP_W[f]);
			}
			// crêtes en V de Kelvin
			float r = clamp(dist / max(sd, 0.5), 0.02, 0.35355);
			float t = (1.0 + sqrt(max(1.0 - 8.0 * r * r, 0.0))) / (4.0 * r);
			float k0 = 9.81 / (BW_U[f] * BW_U[f]);
			float c = sqrt(1.0 + t * t);
			float kn = k0 * c * c;
			float q = kn / BW_KC[f];
			float caps = 0.0;
			if (q < 2.6) {
				float over = max(dist - BW_KR[f] * sd, 0.0) / (1.0 + 0.025 * sd);
				float a = BW_KA[f] * up * kn / (kn + BW_KM[f]) * exp(-q * q - over * over) * smoothstep(0.0, BW_KS[f] * 0.6, sd) / sqrt(1.0 + sd / BW_KS[f]);
				a = min(a, 0.3 / kn) * clamp(2.5 - 1.2 * kn * cell, 0.0, 1.0);
				float ph = k0 * c * (sd - dist * t);
				float dh = -a * (sin(ph) + 0.4 * sin(2.0 * ph)) * kn / c;
				res.x += a * (cos(ph) + 0.2 * cos(2.0 * ph));
				g += vec2(dh, -dh * t);
				caps = smoothstep(0.75, 1.0, cos(ph)) * smoothstep(0.16, 0.3, a * kn) * exp(-sd / BW_KS[f]);
			}
			res.yz += aft / max(length(aft), 0.01) * g.x + (dist > 0.01 ? bv / dist * g.y : vec2(0.0));
			// écume, au pixel seulement et là où il y en a
			if (cell == 0.0 && dist < off + 3.0 * sg0) {
				float e = textureLod(smooth_tex, p * BW_GRAIN[f], 0.0).r * 0.6 + textureLod(smooth_tex, p.yx * BW_GRAIN[f] * 0.29 + 0.37, 0.0).r * 0.7 - 0.65;
				// lame qui s'écroule : bord extérieur net et mordu, mousse qui traîne vers la coque
				float ua = (dist - off) / sg0 + e * 1.6;
				float lame = (1.0 - smoothstep(0.1, 0.9, ua)) * exp(min(ua, 0.0) * 0.5) * exp(-age / BW_DECAY[f] * (f == 0 ? 0.8 : 1.15)) * 1.45 * smoothstep(0.0, BW_RISE[f] * 0.5, age);
				// eau battue par l'hélice : bande étroite aux bords plus blancs, qui s'élargit très peu et se troue en dentelle
				float ts = (sd - BW_STERN[f]) / BW_U[f];
				float churn = 0.0;
				if (ts > 0.0) {
					float x = dist / (BW_CHURN[f] * pow(1.0 + ts * 2.0, 0.2)) + e * 0.55;
					churn = (1.0 - smoothstep(0.8, 1.1, x)) * (0.6 + 0.5 * x * x + e * 0.7) * smoothstep(0.0, 0.25, ts)
						* (0.95 * exp(-ts / BW_CHURN_T[f]) + 0.5 * exp(-ts / (3.0 * BW_CHURN_T[f])));
				}
				foam = max(foam, max(max(lame, churn), caps * 0.6) * up);
			}
		}
		if (cell == 0.0) res.w = max(res.w, foam);
	}
	return res;
}

// Sillage au planing (d'après photos) : l'eau blanche naît sous les pieds, côté rail sous le
// vent, et jaillit en gerbe déchiquetée derrière la poupe ; deux traînées étroites,
// irrégulières et fragmentées, qui s'écartent lentement et se dissipent vite en mousse
// éparse. Renvoie vec2(hauteur, écume).
// segment du sillage le plus proche de p (-1 : aucun, ou hors de la zone du sillage)
int wake_seg(vec2 p) {
	if (wake_n < 2) return -1;
	if (length(p - wake_pts[0].xy) > 60.0) return -1;
	// rien devant la tête du sillage (point fixe au tiers avant de la planche), sauf une
	// petite pastille ronde : le sillage naît d'un point, pas d'un trait coupé net
	vec2 hd = wake_pts[0].xy - wake_pts[1].xy;
	if (dot(hd, hd) > 0.01 && dot(p - wake_pts[0].xy, normalize(hd)) > 0.0 && length(p - wake_pts[0].xy) > wake_r0 + 0.12) return -1;
	float best = 1e9;
	int bi = -1;
	for (int i = 0; i < 23; i++) {
		if (i + 1 >= wake_n) break;
		vec2 a = wake_pts[i].xy;
		vec2 ab = wake_pts[i + 1].xy - a;
		float l2 = max(dot(ab, ab), 1e-4);
		float t = clamp(dot(p - a, ab) / l2, 0.0, 1.0);
		vec2 dq = p - a - ab * t;
		float dd = dot(dq, dq);
		// force négative = reprise après un saut : pas de trace entre ce point et le précédent
		if (wake_pts[i].w < 0.0) continue;
		if (dd < best) {
			best = dd;
			bi = i;
		}
	}
	return best > 144.0 ? -1 : bi;
}

// forme du sillage autour du segment le plus proche : commune au joueur et aux IA
vec2 wake_shape(vec2 p, float best, float bage, float bstr, float along, vec2 bq, vec2 bdir, float dh, bool full, float r0, float fk) {
	if (best > 12.0 || bstr <= 0.0) return vec2(0.0);
	// 22 déc. (remi) : sillage plus court, et plus fouillis au planing. plan = 0 (déjaugé / lent) .. 1 (plein planing) ;
	// fk = 1 : foil en vol, simple trace fine sans aucun relief. lmax = durée de vie visible (s), env = fondu de fin.
	float plan = smoothstep(0.45, 0.95, bstr);
	float lmax = mix(mix(3.6, 2.4, plan), 1.3, fk);
	if (bage > lmax) return vec2(0.0);
	float env = 1.0 - smoothstep(lmax * 0.45, lmax, bage);
	float dk = mix(1.35, 2.0, plan) * mix(1.0, 2.0, fk);   // vitesse de dissipation de l'écume
	// côté sous le vent (le vent pousse vers wind_dir) : la gerbe y est plus forte
	vec2 side_v = vec2(-bdir.y, bdir.x);
	float sd = dot(p - bq, side_v);
	float lee = dot(side_v, wind_dir) * sign(sd) > 0.0 ? 1.0 : 0.55;
	// n2 : remous accrochés à l'eau ; n3 : ondulation lente des bords le long de la trace
	float n2 = texture(smooth_tex, p * 0.7 + 0.17).r * 0.6 + texture(smooth_tex, p * 2.1 + 0.53).r * 0.4;
	float n3 = texture(smooth_tex, vec2(along * 0.035 + 0.6, 0.21)).r;
	float ad = best;
	// 1er janv. (remi : trace trop régulière ; photos aériennes de kite et de windsurf) : la planche tape le
	// clapot, donc l'eau part par paquets, jamais pareil des deux côtés. kc = dosage (wake_chaos).
	// pk : paquets (2 à 4 m, puis 1 m) ; lus en 2D (distance, côté signé) : chaque bord a les siens, sans couture
	// dans l'axe. Toutes les fréquences le long de la trace bouclent sur WRAP (1000 m, rider_trails.gd).
	float kc = wake_chaos * (1.0 - fk);
	float kn = kc * smoothstep(0.5, 2.8, dh);   // la poupe reste nette : la trace ne se casse qu'après elle
	// sous le vent / au vent, fondu dans l'axe (lee saute d'un coup : il ferait un trait droit au milieu)
	float leek = mix(0.55, 1.0, smoothstep(-0.25, 0.25, sd * (dot(side_v, wind_dir) > 0.0 ? 1.0 : -1.0)));
	float pk = smoothstep(0.28, 0.72, texture(smooth_tex, vec2(along * 0.094 + 0.31, along * 0.037 + sd * 0.11 + 0.77)).r);
	// (le second terme en along décale la ligne lue à chaque tour de texture : aucune boucle visible)
	// l'axe serpente un peu
	ad += abs(sd + (n3 - 0.5) * 0.55 * kn * min(bage, 1.5)) - abs(sd);
	// écartement lent et irrégulier (pas un V tiré à la règle)
	// étroit sous la planche, puis le V s'ouvre franchement en vieillissant, avec des bords qui ondulent
	// comme derrière un bateau : le V s'ouvre lentement et régulièrement (linéaire avec l'âge),
	// creux marqué dans l'axe juste derrière la planche, puis deux bourrelets qui remontent
	// 12 déc. : le sillage part d'un POINT fixe (tiers avant de la planche) et s'élargit :
	// l'ouverture suit d'abord la distance à la tête (dh, ~0,2 m par m : les deux bourrelets
	// atteignent les rails à la poupe), puis l'âge. Même à grande vitesse, la forme près de la
	// planche ne dépend plus du temps écoulé (avant : trait large qui partait de travers).
	float near = min(dh, 2.2);
	// 26 déc. (remi : départ trop large) : le V part de la largeur de la poupe et s'ouvre en s'éloignant
	float off = 0.07 * near + (0.14 + 0.24 * bstr) * bage + (n3 - 0.5) * 0.4 * (1.0 + 1.2 * plan) * min(bage, 2.0) * smoothstep(0.5, 2.5, dh);
	// 14 déc. (remi) : le sillage part d'un DISQUE (80 % de la largeur de la planche), pas d'un point
	off += r0 * 0.7;
	off *= 1.0 + kn * ((pk - 0.5) * 0.55 + (leek - 0.775) * 0.5);   // sous le vent la trace s'ouvre plus
	off = mix(off, 0.02 + 0.03 * bage, fk);   // foil : trace fine qui ne s'ouvre presque pas
	float wdt = 0.06 + 0.05 * near + bage * 0.17;
	float x = (ad - off) / wdt;
	float ridge = exp(-x * x);
	float hfade = exp(-bage / 1.8);
	float trough = exp(-pow(ad / max(off * 0.65, 0.05), 2.0)) * exp(-bage / 2.0);
	// turbulence dans l'axe : l'eau brassée bouillonne dans le creux
	float boil = (n2 - 0.5) * exp(-pow(ad / max(off * 0.7, 0.05), 2.0)) * exp(-bage / 1.6);
	// relief seulement derrière la poupe (tête au tiers avant + ~1,6 m) : avant, bourrelets et
	// creux montaient sous la planche elle-même et noyaient les rails à pleine vitesse
	float h = bstr * (0.13 * (1.0 - 0.3 * min(kc, 1.0)) * ridge * hfade * (0.75 + 0.25 * lee) * mix(1.0, 0.25 + 1.5 * pk, min(kn, 1.3) * 0.75) - 0.06 * trough * (1.0 - 0.85 * min(kc, 1.0)) + 0.05 * boil
		+ 0.055 * min(kc, 1.0) * pk * exp(-pow(ad / (off + 0.25), 4.0)) * hfade) * smoothstep(0.0, 0.09, bage) * smoothstep(0.7, 2.0, dh);
	// rides en V (19 déc.) : petites crêtes régulières qui s'étalent de part et d'autre de la trace
	// et s'éteignent vite, comme derrière une coque ; plus nettes avec la vitesse
	float rwave = sin((ad - off) * 17.0 - bage * 9.0);
	h += bstr * 0.007 * rwave * exp(-pow(abs(ad - off) / (0.28 + 0.22 * bage), 2.0)) * exp(-bage / 2.2) * smoothstep(0.35, 1.1, dh) * (0.6 + 0.4 * n3);
	h *= (1.0 - fk) * env;   // le foil ne déforme pas l'eau
	if (!full) return vec2(h, 0.0);
	// hors de portée de la mousse (flocons compris) : on s'arrête avant les lectures de bruit
	if (ad - off > 0.6 + 2.4 * max((0.04 + 0.05 * near + bage * 0.16) * 1.3 * (1.0 + 1.6 * kc), 0.55 + 0.75 * min(bage, 2.0) * (0.6 + 0.4 * kc))) return vec2(h, 0.0);
	// Écume : on ne renvoie qu'une DENSITÉ douce (0..1) ; la dentelle est découpée dans fragment() avec la
	// même texture que l'écume de la mer (pleine quand c'est dense, trouée puis effilochée en vieillissant).
	// Tous les motifs sont accrochés à l'eau (p, along) : la traînée se dissout sur place, sans sauter.
	// filets étirés dans le sens de la route, bords rongés par les remous
	float fil = texture(smooth_tex, vec2(along * 0.06, along * 0.023 + sd * 0.55 + sign(sd) * 0.23)).r;
	float big = texture(smooth_tex, p * 0.21 + 0.37).r;
	// une seule lecture de la matière (tuile de 5 m, tournée) : bords, flocons
	vec3 nf = texture(foam_mat, mat2(vec2(0.84, 0.54), vec2(-0.54, 0.84)) * p * 0.2 + 0.19).rgb;
	float wob = ((mix(n2, 0.36 + 0.28 * nf.b, min(kc, 1.0)) - 0.5) * 0.5 + (big - 0.5) * 0.7) * min(0.25 + bage, 1.6) * (1.0 - 0.9 * fk);
	// griffes : langues d'eau projetées vers l'extérieur et couchées vers l'arrière, surtout sous le vent
	float gr = texture(foam_mat, vec2(along * 0.085 + 0.13, along * 0.031 + sd * 0.075 + 0.4) + vec2(ad * 0.1, 0.0)).b * 0.6 + 0.2;
	float claw = smoothstep(0.42, 0.8, gr * 0.7 + pk * 0.3) * kn;
	float wf = mix((0.04 + 0.05 * near + bage * 0.16) * (1.0 + 0.3 * plan), 0.03 + 0.025 * bage, fk);
	// deux cordons, plus fournis sous le vent ; ils s'étalent plus vers l'intérieur que vers l'extérieur
	float xb = (ad + wob * 0.55 - off) / wf;
	xb *= xb < 0.0 ? 0.62 : 1.0 / (1.0 + 1.6 * claw * leek);
	float band = exp(-xb * xb) * mix(0.75, 1.0, lee) * exp(-bage * dk * 0.5);
	// eau brassée entre les deux cordons : blanche et pleine à la poupe, vite dissoute
	float wc = off + wf * 0.7 + 0.02;
	float xc = (ad + wob * 0.4) / wc;
	float churn = exp(-xc * xc * xc * xc) * exp(-bage * dk * 1.5) * (1.0 - fk);
	// voile de mousse résiduelle, large et clairsemé
	float xr = ad / (off + wf * 2.2);
	float resid = exp(-xr * xr * xr * xr) * exp(-bage * dk * 0.3) * 0.3 * (1.0 - fk);
	// paquets : là où la planche a tapé, l'eau est bien blanche ; entre deux, le cordon s'ouvre
	float cut = min(kn, 1.4) * 0.7;
	band *= mix(1.0, 0.12 + 1.35 * pk, cut) * mix(1.0, leek * 1.15, cut * 0.6);
	churn *= mix(1.0, 0.45 + 0.9 * (1.0 - gr), cut);
	// 1er janv. (remi : « trop creux ») : mousse brassée sur toute la largeur, en nappes trouées, qui tient
	// presque aussi longtemps que les bords ; le creux et les bourrelets du relief sont adoucis (h)
	float xf = ad / (off + wf * 0.4);
	float fill = exp(-xf * xf * xf * xf) * exp(-bage * dk * 0.42) * (0.6 + 0.7 * smoothstep(0.3, 0.7, gr * 0.5 + big * 0.5));
	// écume éparpillée (remi : « pas assez d'écume dispersée ») : flocons et petites plaques retombés autour
	// de la trace, de plus en plus loin en vieillissant, plus nombreux sous le vent et là où l'eau a giclé
	float fleck = smoothstep(0.6, 0.82, nf.g * 0.62 + nf.r * 0.38);
	float xs = max(ad - off, 0.0) / (0.55 + 0.75 * min(bage, 2.0) * (0.6 + 0.4 * kc) * leek);
	float scat = fleck * exp(-xs * xs) * (0.55 + 0.75 * pk) * smoothstep(0.6, 2.2, dh) * exp(-bage * 0.35) * (0.55 + 0.45 * leek);
	// bord extérieur effiloché : filets fins couchés vers l'arrière et paquets de gouttes détachés
	float fine = texture(foam_mat, vec2(along * 0.23 + 0.27, along * 0.043 + sd * 0.17) + vec2(ad * 0.3, 0.0)).b;
	float outer = smoothstep(-0.1, 1.1, xb) * cut;
	band *= mix(1.0, smoothstep(-0.1, 0.65, fine) * 1.25, min(outer, 1.0));
	float drops = smoothstep(0.6, 0.85, fine * 0.5 + nf.g * 0.5) * smoothstep(0.35, 0.8, pk) * leek
		* exp(-pow((ad - off - wf * 1.3) / (0.25 + 0.3 * bage), 2.0)) * exp(-bage * 1.1);
	float dens = max(max(max(band * 1.05, churn * 1.1), resid), max(max(drops * cut, scat * min(kc, 1.6) * 1.05), fill * min(kc, 1.0)));
	// densité modulée : filets et grandes taches, de plus en plus marqués avec l'âge
	float brk = mix(0.3, 0.85, smoothstep(0.0, 0.8, bage));
	dens *= 1.0 + brk * ((fil - 0.5) * 2.0 + (big - 0.5) * 1.6 + (n2 - 0.5) * 0.7);
	// un peu plus d'eau blanche en suspension quand la planche est lancée
	float foam = clamp(min(bstr, 1.2) * dens * mix(0.8, 0.86, plan), 0.0, 0.94);
	foam *= env * mix(1.0, 0.7, fk);
	return vec2(h, foam);
}

// Sillages des IA : même forme, même relief, même écume que le joueur (wake_shape), sur 20
// points par IA (tête + 19, un tous les 2,5 m) ; boîte englobante testée d'abord.
// segment le plus proche pour l'IA k : indice dans ai_tr, ou -1
int ai_seg(vec2 p, int k) {
	vec4 bx = ai_tr_box[k];
	if (bx.w < 2.0) return -1;
	vec2 dq0 = p - bx.xy;
	if (dot(dq0, dq0) > bx.z * bx.z) return -1;
	int n = int(bx.w);
	int o = k * AI_PTS;
	vec2 hd = ai_tr[o].xy - ai_tr[o + min(2, n - 1)].xy;
	if (dot(hd, hd) > 0.01 && dot(p - ai_tr[o].xy, normalize(hd)) > 0.0 && length(p - ai_tr[o].xy) > 0.35) return -1;
	float best = 1e9;
	int bi = -1;
	for (int i = 0; i < AI_PTS - 1; i++) {
		if (i + 1 >= n) break;
		vec2 a = ai_tr[o + i].xy;
		vec2 ab = ai_tr[o + i + 1].xy - a;
		float l2 = max(dot(ab, ab), 1e-4);
		if (ai_tr[o + i].w < 0.0) continue;
		float t = clamp(dot(p - a, ab) / l2, 0.0, 1.0);
		vec2 dq = p - a - ab * t;
		float dd = dot(dq, dq);
		if (dd < best) {
			best = dd;
			bi = o + i;
		}
	}
	return best > 144.0 ? -1 : bi;
}

vec2 ai_eval(vec2 p, int gi, bool full) {
	if (gi < 0) return vec2(0.0);
	vec4 a = ai_tr[gi];
	vec4 b = ai_tr[gi + 1];
	vec2 ab = b.xy - a.xy;
	float l2 = max(dot(ab, ab), 1e-4);
	float t = clamp(dot(p - a.xy, ab) / l2, 0.0, 1.0);
	vec2 bq = a.xy + ab * t;
	return wake_shape(p, length(p - bq), mix(a.z, b.z, t), mix(abs(a.w), abs(b.w), t),
		mix(ai_tr_s[gi], ai_tr_s[gi + 1], t), bq, ab / sqrt(l2), length(bq - ai_tr[gi - gi % AI_PTS].xy), full, 0.1, 0.0)
		* (1.0 - smoothstep(37.0, 45.0, ai_tr_s[gi - gi % AI_PTS] - mix(ai_tr_s[gi], ai_tr_s[gi + 1], t)));
}

// sillage au point p, mesuré sur le segment si ; full = false : hauteur seule (pour la pente)
vec2 wake_eval(vec2 p, int si, bool full) {
	if (si < 0) return vec2(0.0);
	vec4 a = wake_pts[si];
	vec4 b = wake_pts[si + 1];
	vec2 ab = b.xy - a.xy;
	float l2 = max(dot(ab, ab), 1e-4);
	float t = clamp(dot(p - a.xy, ab) / l2, 0.0, 1.0);
	vec2 bq = a.xy + ab * t;
	float best = length(p - bq);
	float bage = mix(a.z, b.z, t);
	// force + 10 = point posé alors que le foil volait (voir wake.gd)
	float wa = abs(a.w);
	float wb = abs(b.w);
	float ka = wa >= 10.0 ? 1.0 : 0.0;
	float kb = wb >= 10.0 ? 1.0 : 0.0;
	float bstr = mix(wa - 10.0 * ka, wb - 10.0 * kb, t);
	float fk = mix(ka, kb, t);
	float along = mix(wake_s[si], wake_s[si + 1], t);
	vec2 bdir = ab / sqrt(l2);
	// fondu avant le dernier point : la fin de trace ne saute pas quand un point est retiré
	return wake_shape(p, best, bage, bstr, along, bq, bdir, length(bq - wake_pts[0].xy), full, wake_r0, fk)
		* (1.0 - smoothstep(30.0, 37.0, wake_s[0] - along));
}


// houle longue du large (> 150 m) : elle s'éteint en arrivant sur les fonds de moins de ~25 m
float deep_k(vec4 a, vec4 b, float depth) {
	if (b.z > 0.5 || giga > 0.0 || rage > 0.0 || a.z < 150.0) return 1.0;
	return smoothstep(8.0, 30.0, depth);
}
float sph(vec4 a, float kind, vec2 p, vec3 co) {
	if (kind < 1.5) return dot(a.xy, p);
	return a.y * co.x + a.x * p.x;
}

float gust_at(vec2 p) {
	return texture(gust_tex, (p - gust_offset) / gust_tile).r;
}

// Rafale franche au point (0 dehors, 1 au cœur). en = bruit doux 0-1 : bord dentelé, en doigts
// étirés dans le vent, comme les vraies risées vues de loin.
// contour patatoïde (identique à Wind.patch_lobes)
float patch_lobes(float s, float th) {
	float f = 1.0;
	f += (0.12 + 0.12 * fract(s * 2.3)) * cos(th + TAU * fract(s * 3.71));
	f += (0.10 + 0.14 * fract(s * 4.1)) * cos(2.0 * th + TAU * fract(s * 5.13));
	f += (0.07 + 0.10 * fract(s * 6.7)) * cos(3.0 * th + TAU * fract(s * 9.37));
	f += 0.06 * cos(4.0 * th + TAU * fract(s * 11.3));
	f += 0.04 * cos(6.0 * th + TAU * fract(s * 13.9));
	return max(f, 0.3);
}

float patch_at(vec2 p, float en) {
	float m = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 b = gp_b[i];
		if (b.x < 0.01) continue;
		vec4 a = gp_a[i];
		vec2 d = p - a.xy;
		float al = dot(d, b.yz);
		float pe = dot(d, vec2(-b.z, b.y));
		float hl = a.z * (al > 0.0 ? 0.85 : 1.0);
		vec2 uv = vec2(al / hl, pe / a.w);
		float r = length(uv);
		if (r > 2.0) continue;
		r /= patch_lobes(b.w, atan(uv.y, uv.x));
		r += (en - 0.5) * 0.55;
		m = max(m, smoothstep(1.0, 0.4, r) * b.x);
	}
	return m;
}

// Champ de zone (identique à WaveField.zone) : hauteur locale, biais de direction, risée.
vec3 zone(vec2 p) {
	float z1 = vn(p.x / 380.0 + 5.3 + time_s * 0.004, p.y / 380.0 + 1.7);
	float z2 = vn(p.x / 520.0 + 11.1, p.y / 520.0 + 8.9 - time_s * 0.003);
	return vec3(z1, z2, gust_at(p));
}

// Groupes de vagues (identique à WaveField.grp) : bruit lent qui voyage à la vitesse de groupe
// de chaque composante ; la mer du vent varie selon la zone et se creuse dans les risées.
float grp(vec2 p, vec4 a, vec4 b, vec3 zn) {
	if (b.z > 1.5) return 1.0;
	float along = a.x * p.x + a.y * p.y;
	float perp = a.x * p.y - a.y * p.x;
	float cgt = b.w * 0.5 * time_s;
	float seed = b.y * 7.0;
	if (b.z < 0.5 && rage > 0.0) return 0.6 + 0.9 * smoothstep(0.2, 0.8, vn((along - cgt) / (a.z * 4.5) + seed, perp / (a.z * 2.6) + seed * 0.37));
	if (b.z < 0.5) {
		float n = vn((along - cgt) / (a.z * 7.0) + seed, perp / (a.z * 5.0) + seed * 0.37);
		return 0.35 + 1.25 * smoothstep(0.2, 0.85, n);
	}
	float n1 = vn((along - cgt) / (a.z * 5.0) + seed, perp / (a.z * 3.0) + seed * 0.61);
	float g = 0.3 + 1.35 * smoothstep(0.15, 0.85, n1);
	float side = clamp((sea_dir.x * a.y - sea_dir.y * a.x) / 0.6, -1.0, 1.0);
	g *= (0.65 + 0.7 * zn.x) * (1.0 + 0.7 * (zn.y * 2.0 - 1.0) * side);
	return g * (1.0 + 0.6 * gust_amount * (2.0 * zn.z - 1.0));
}

// Impact d'un dauphin : cratère qui rebondit au centre, bourrelet de la couronne, puis train de vagues
// rondes qui s'ouvre et s'éteint en ~6 s. Affichage seulement : la physique ne le voit pas, il
// s'efface donc sous la planche du joueur (jamais noyée).
float ring_h(vec2 p) {
	float h = 0.0;
	int n = int(ring_box.w);
	for (int i = 0; i < 8; i++) {
		if (i >= n) break;
		vec4 s = ring_sp[i];
		float age = time_s - s.z;
		if (s.w <= 0.0 || age <= 0.0 || age > 6.5) continue;
		float r = length(p - s.xy);
		float front = 0.5 + 2.7 * age;
		if (r > front + 3.0) continue;
		float a = s.w * smoothstep(0.0, 0.14, age) * (1.0 - smoothstep(4.0, 6.5, age));
		// train de vagues : une crête en tête, deux ou trois derrière, de plus en plus basses
		float x = r - front;
		float w = 1.1 + 0.55 * age;
		float env = x > 0.0 ? exp(-x * x / 0.9) : exp(-x * x / (w * w * 2.0));
		h += a * 0.55 * cos(x * 2.9) * env * exp(-age * 0.38) / sqrt(1.0 + 0.22 * r);
		// centre : creux de l'impact, puis l'eau remonte et retombe
		h -= a * 0.62 * cos(age * 4.6) * exp(-age * 1.5) * exp(-r * r / 1.1);
	}
	return h * smoothstep(1.3, 3.6, length(p - board_fx.xy));
}
const float VEIN_K = 1.0;   // force des veines autour des moutons (0 = plus de veines au large)
// Matière de l'écume en un point. q : position en m (x = sens du vent), p : position monde, dist : à la caméra.
// x = ordre de disparition (garder x > 1 - c laisse la part c de mousse), y = relief (0 creux, 1 bosse), z = plaques.
// Deux lectures à deux échelles et deux angles se relaient par plaques : bulles larges ici, serrées là, aucune
// répétition. Étirée dans le vent, comme la mousse qui vieillit.
vec3 foam_matter(vec2 q, vec2 p, float dist) {
	vec3 a = texture(foam_mat, q * vec2(0.075, 0.115)).rgb;
	vec3 b = texture(foam_mat, mat2(vec2(0.84, 0.54), vec2(-0.54, 0.84)) * q * vec2(0.21, 0.27) + 0.37).rgb;
	float m = smoothstep(0.36, 0.64, texture(smooth_tex, p * 0.031 + 0.57).r);
	vec2 r = vec2(mix(a.r * 0.8 + b.r * 0.2, b.r * 0.75 + a.r * 0.25, m), mix(a.g, b.g, 0.6));
	if (dist < 45.0) {
		// de près : petites bulles, qui grignotent les bords et piquent la nappe
		vec3 c = texture(foam_mat, q * vec2(0.83, 0.91) + 0.11).rgb;
		float nk = 1.0 - smoothstep(12.0, 45.0, dist);
		r.x = clamp(r.x + (c.r - 0.5) * 0.34 * nk, 0.0, 1.0);
		r.y = mix(r.y, c.g, 0.45 * nk);
	}
	return vec3(r, a.b);
}

// écume du même impact : tache bouillonnante qui s'ouvre, liseré blanc sur la première crête
float ring_foam(vec2 p, float blob) {
	float c = 0.0;
	int n = int(ring_box.w);
	for (int i = 0; i < 8; i++) {
		if (i >= n) break;
		vec4 s = ring_sp[i];
		float age = time_s - s.z;
		if (s.w <= 0.0 || age <= 0.0 || age > 9.0) continue;
		float r = length(p - s.xy);
		if (r > 12.0) continue;
		float rad = mix(1.2, 3.4, s.w) * (0.35 + 0.65 * (1.0 - exp(-age * 2.4))) + age * 0.28;
		float disk = 1.0 - smoothstep(0.45, 1.1, r / rad + (blob - 0.5) * 0.75);
		c = max(c, disk * exp(-age * 0.36) * (0.5 + 0.5 * s.w) * (1.0 - smoothstep(6.0, 9.0, age)));
		float x = r - (0.5 + 2.7 * age);
		c = max(c, exp(-x * x * 5.0) * s.w * exp(-age * 1.1) * smoothstep(0.25, 0.7, blob));
	}
	return c;
}
bool ring_near(vec2 p) {
	return ring_box.w > 0.5 && length(p - ring_box.xy) < ring_box.z;
}

// STORM : rouleau d'écume d'une lame qui casse. Même calcul au sommet (épaisseur, lèvre) et au pixel (relief,
// blancheur). al : m le long de la crête, mb : m derrière elle (< 0 : sur la face), st : raideur A*k,
// cs : tirage de cette crête, fw : finesse de lecture (pixel ou pas du maillage, en texels de smooth_tex).
// Rend : x épaisseur (m), y couverture 0..1, z distance au pied du rouleau (m, < 0 : eau devant lui), w force
vec4 rg_roll(float al, float mb, float st, float cs, float fw) {
	float bs = smoothstep(0.125, 0.21, st);
	// la lame casse par tronçons de 40 à 150 m qui courent le long de la crête
	float seg = tsm(vec2(al * 0.0062 + cs, mb * 0.002 + time_s * 0.005 + cs), 0.0062, fw);
	bs *= smoothstep(0.42, 0.72, seg + 0.28 * bs);
	if (bs <= 0.0) return vec4(0.0, 0.0, -99.0, 0.0);
	// pied du rouleau : grands lobes (20 m) puis bourrelets (5 m), jamais des dents
	float fn = tsm(vec2(al * 0.021 + cs, cs * 0.7 + 0.3 - time_s * 0.010), 0.021, fw);
	float fn2 = tsm(vec2(al * 0.085 + cs, cs * 1.9 - time_s * 0.035), 0.085, fw);
	float reach = bs * (3.0 + 15.0 * smoothstep(0.2, 0.8, fn)) + (fn2 - 0.5) * 7.0 * bs;
	// le bouillon roule vers l'avant : ses paquets descendent la face
	vec2 q = vec2(al, mb + time_s * 2.6);
	float l1 = tsm(q * 0.075 + cs * 3.1, 0.075, fw);
	float l2 = tsm(q.yx * 0.21 + cs * 1.3, 0.21, fw);
	float x = mb + reach + (l1 - 0.5) * 6.0;
	float back = 5.0 + 12.0 * bs;
	float tail = exp(-max(mb, 0.0) / back);
	float fx = clamp(x / 7.5, 0.0, 1.0);
	float front = sqrt(fx * (2.0 - fx));   // dos rond, comme un boudin : raide au pied, à plat sur le dessus
	float lump = smoothstep(0.15, 0.85, l1 * 0.75 + l2 * 0.25);
	float h = (0.35 + 1.75 * bs) * front * tail * (0.45 + 0.9 * lump);
	// blanc jusqu'au pied : le maillage ne monte qu'au sommet suivant, le blanc commence donc un pas avant
	float cov = smoothstep(-3.0, -0.4, x + (l2 - 0.5) * 2.5) * smoothstep(0.05, 0.5, tail * (0.5 + 0.9 * lump) * smoothstep(0.0, 0.35, bs));
	return vec4(h, cov, x, bs);
}
// grain du bouillon : bulles rondes serrées (choux-fleurs), creux étroits. q : m, le long du rouleau et de sa pente
float rg_grain(vec2 q, float fw) {
	// bosses franches sans valeur absolue : ses plis dessinaient des veines de marbre vues de près
	float a = smoothstep(0.25, 0.75, tsm(q * 0.16, 0.16, fw));
	float b = smoothstep(0.25, 0.75, tsm(q.yx * 0.39 + 0.37, 0.39, fw));
	float c = smoothstep(0.25, 0.75, tsm(q * 0.93 + 0.71, 0.93, fw));
	return a * 0.75 + b * 0.45 + c * 0.25;
}

#ifdef VAGUE_SURF
#include "res://shaders/surf_wave.gdshaderinc"
#endif

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = w.xz;
	v_fin = 0.0;
#ifdef VAGUE_SURF
	// maillage fin accroché à la vague : VERTEX = (q, place dans la lèvre, x)
	bool vs_fin = UV2.x > 0.5;
	float vs_q = VERTEX.x;
	float vs_v = VERTEX.y;
	if (vs_fin) {
		v_fin = 1.0;
		float fc = vs_p.x * (time_s - vs_p.w) + vs_n * vs_p.z;
		float a = fc * vs_p.y / vs_p.x - vs_q;
		p = vs_o + vs_s * a + vs_d * (fc + vs_off(vs_q, a, vs_n) + VERTEX.z);
		VERTEX = vec3(p.x, 0.0, p.y);
	}
#endif
	float dist = length(p - cam_center.xz);
	float depth = water_depth(p);
	vec3 co = coast_at(p);
	vec2 lg = lagoon_at(p);
	vec3 disp = vec3(0.0);
	float crest = 0.0;
	float amp_sum = 0.0;
	vec3 zn = zone(p);
	float zm = sz_mask(p, depth, lg.x);
	float pk = port_k(p);
#ifdef VAGUE_SURF
	float vs_ca = vs_calm(p);
#endif
	vec3 roll = vec3(0.0);   // STORM : rouleau d'écume (épaisseur, et lèvre poussée vers l'avant)
	for (int i = 0; i < 16; i++) {
		vec4 a = wave_a[i];
		vec4 b = wave_b[i];
		if (a.w <= 0.0) continue;
		float k = 6.2831853 / a.z;
		// on efface les vagues que le maillage ne peut plus dessiner (moins de 4 sommets par
		// longueur d'onde) : sinon elles crénellent en bosses rondes ; les normales du pixel
		// les gardent plus loin
		float fade = clamp((a.z / max(mesh_s0, dist * mesh_k) - 2.5) / 1.5, 0.0, 1.0);
		if (fade <= 0.0) continue;
		float A = a.w * kind_mask(b.z, depth, co.z) * lag_k(b.z, lg.x) * sz_damp(b.z, zm) * port_damp(b.z, pk) * grp(p, a, b, zn) * deep_k(a, b, depth);
		if (b.z > 0.5 && b.z < 1.5) A = sat_amp(A, k);
#ifdef VAGUE_SURF
		A *= vs_ca;
#endif
		if (b.z < 0.5 && rage > 0.0) A = shore_sat(A, depth);
		vec2 se = shore_env(a, b, p, co, time_s);
		// vagues de bord : hauteur limitée par le fond ; sr > ~0,9 = elle casse ici
		float sr = 0.0;
		if (b.z > 1.5) {
			A *= se.x;
			sr = shore_ratio(A, depth);
			A = shore_sat(A, depth);
		}
		A *= fade;
		amp_sum += A;
		float th = k * (sph(a, b.z, p, co) + se.y) - b.w * k * time_s + b.y;
		float c = cos(th);
		float s = sin(th);
		disp.xz += b.x * A * kdir(a, b.z, co) * c;
		disp.y += A * s;
		crest += b.x * A * k * s;
		if (b.z < 0.5 && rage > 0.0 && a.z < 250.0 && A * k > 0.125 && s > -0.3 && dist < 420.0) {
			float rel = 1.5707963 - th + 3.1415927;
			float cn = floor(rel / 6.2831853);
			float mb = (rel - cn * 6.2831853 - 3.1415927) * a.z / 6.2831853;
			vec4 r = rg_roll(dot(p, vec2(-a.y, a.x)), mb, A * k, cn * 0.371 + float(i) * 0.217,
				max(mesh_s0, dist * mesh_k) * float(textureSize(smooth_tex, 0).x) * 0.5);
			// la lèvre passe devant la face, l'écume s'empile dessus
			float lip = r.w * pow(max(s, 0.0), 6.0) * smoothstep(0.35, -0.25, c);
			vec3 rr = vec3(a.x, 0.0, a.y) * (r.x * 0.75 + A * 0.28 * lip) + vec3(0.0, r.x, 0.0);
			if (rr.y > roll.y) roll = rr;
		}
		// déferlante 3D (vagues de bord qui cassent, près de la caméra) : la crête se creuse,
		// monte et part en avant de la face, la lèvre surplombe puis retombe. Seulement sur la
		// ligne de déferlement (sr ≈ 0,9 à 2) : plus près du bord, c'est un rouleau d'écume plat.
		if (b.z > 1.5 && curl_on > 0.5 && dist < 260.0 && A > 0.15) {
			// 22 déc. (remi : vraie déferlante qui se creuse) : la face se redresse avant de casser
			// (sr dès 0,7), la lèvre s'avance par à-coups le long de la crête, s'amincit et retombe
			float br = smoothstep(0.7, 1.05, sr) * (1.0 - smoothstep(1.9, 3.2, sr)) * (1.0 - smoothstep(180.0, 260.0, dist));
			if (br > 0.0) {
				vec2 kd = normalize(kdir(a, b.z, co));
				float sp = max(s, 0.0);
				float top = pow(sp, 4.0);
				float lipv = 0.7 + 0.6 * vn(p.x * 0.11 + b.y * 5.0, 3.7 + time_s * 0.05);
				float full = smoothstep(0.95, 1.4, sr);   // 0 : se redresse, 1 : la lèvre est lancée
				// avance de la lèvre : plus forte juste après la crête (côté face, c < 0)
				float lip = top * (0.45 + 0.55 * smoothstep(0.1, -0.7, c));
				disp.xz += kd * A * br * (0.5 + 1.5 * full) * lip * lipv;
				// redressement de la face (devant la crête) puis creux sous la lèvre qui tombe
				disp.y += A * br * (0.22 * pow(sp, 3.0) + 0.18 * (1.0 - full) * smoothstep(0.0, -0.8, c) * sp
					- (0.1 + 0.28 * full) * smoothstep(0.1, -0.8, c) * smoothstep(-0.3, 0.7, s));
				crest += A * k * br * 1.8 * top;
			}
		}
	}
	// zone de houle régulière : deux trains de Gerstner sans groupes ni bruit
	if (zm > 0.0) {
		for (int j = 0; j < 2; j++) {
			vec4 t = j == 0 ? sz_t0 : sz_t1;
			float zfade = clamp((t.z / max(mesh_s0, dist * mesh_k) - 2.5) / 1.5, 0.0, 1.0);
			float zA = t.w * zm * zfade;
			if (zA <= 0.0) continue;
			float zk = 6.2831853 / t.z;
			vec2 zd = normalize(t.xy);
			float zq = j == 0 ? sz_p.x : sz_p.z;
			float zth = zk * (dot(zd, p) - sqrt(9.81 / zk) * time_s) + (j == 0 ? sz_p.y : sz_p.w);
			disp.xz += zq * zA * zd * cos(zth);
			disp.y += zA * sin(zth);
			crest += zq * zA * zk * sin(zth);
			amp_sum += zA;
		}
	}
	float bk = bottom_k(amp_sum, depth);
	disp *= bk;
	crest *= bk;
	v_roll = 0.0;
	if (roll.y > 0.02) {
		// la physique ne connaît pas ce rouleau : il s'efface sous les planches, jamais noyées
		vec2 w0 = p + disp.xz;
		float cl = smoothstep(7.0, 45.0, length(w0 - board_fx.xy));   // de loin en loin, sinon un mur se dresse à côté de la planche
		for (int k = 0; k < 12; k++) if (ai_tr_box[k].w > 1.5) cl *= smoothstep(1.5, 7.0, length(w0 - ai_tr[k * AI_PTS].xy));
		disp += roll * cl * bk * rage;
		v_roll = roll.y * cl * bk;
	}
	v_world = p + disp.xz;
#ifdef VAGUE_SURF
	v_ln = vec3(0.0, 1.0, 0.0);
	v_lp = vec3(0.0);
	{
		vec4 l = vs_loc(v_world);
		float hA = vs_amp(l.y, l.z, l.w);
		disp.y += vs_shape(l.x, l.y, hA) + (vs_fin ? vs_boil(l.x, l.y, l.w, l.z, 20.0) : vs_boil(l.x, l.y, l.w, l.z, 300.0) * (1.0 - smoothstep(150.0, 400.0, dist)));
		if (vs_fin && vs_v > 0.001 && vs_v < 0.999) {
			vec2 o = vs_lip(vs_v, l.y, hA, l.z, l.w);
			float e = 0.12;
			vec2 oq = vs_lip(vs_v, l.y + e, hA, l.z, l.w - e);
			vec2 ov = vs_lip(min(vs_v + 0.02, 0.999), l.y, hA, l.z, l.w);
			vec2 ow = vs_lip(max(vs_v - 0.02, 0.001), l.y, hA, l.z, l.w);
			vec3 tq = vec3(oq.x - o.x, oq.y - o.y, e);      // (avant, haut, -le long)
			vec3 tv = vec3(ov - ow, 0.0);
			vec3 nl = cross(tv, tq);
			vec3 nw = vec3(vs_d.x, 0.0, vs_d.y) * nl.x + vec3(0.0, nl.y, 0.0) - vec3(vs_s.x, 0.0, vs_s.y) * nl.z;
			v_ln = normalize(nw + vec3(0.0, 1e-5, 0.0));
			float boil = smoothstep(VS_LAND + 1.0, VS_LAND + 8.0, l.y);
			float on = smoothstep(0.0, 1.0, l.y);
			v_lp = vec3(vs_v, l.y, on * (1.0 - boil));
			vec2 rel = vec2(o.x - l.x, o.y - vs_shape(l.x, l.y, hA)) * (1.0 - boil) * on;
			disp += vec3(vs_d.x, 0.0, vs_d.y) * rel.x + vec3(0.0, rel.y, 0.0);
		}
	}
#endif
	disp.y += wake_eval(v_world, wake_seg(v_world), false).x;
	// relief de 13 cm au plus : inutile au-delà de 200 m
	if (dist < 200.0) {
		for (int k = 0; k < 12; k++) {
			disp.y += ai_eval(v_world, ai_seg(v_world, k), false).x;
		}
	}
	// le maillage s'élargit avec la distance : au-delà, seules les normales du pixel gardent les ronds
	if (ring_near(p)) disp.y += ring_h(p) * clamp((2.17 / max(mesh_s0, dist * mesh_k) - 2.0) / 1.5, 0.0, 1.0);
	VERTEX += disp;
	base_xz = p;
	v_depth = depth;
	v_crest = crest;
	v_height = disp.y;
	v_dist = dist;
	vec4 bwv = boat_wake(v_world, max(mesh_s0, dist * mesh_k));
	float fh = bwv.x;
	v_bw = bwv.w;
	VERTEX.y += fh;
	v_height += fh;
}

void fragment() {
	vec2 p = base_xz;
#ifdef VAGUE_SURF
	bool vs_out = false;      // discard à la toute fin : avant, il fausse les dérivées des pixels voisins (pointillés blancs)
	{
		// le maillage fin de chaque vague remplace ici la mer ordinaire
		vec4 lb = vs_loc(p);
		float vm = clamp(v_dist * 0.07, 1.0, 5.0);      // recouvrement : pas de jour entre les deux maillages vus en rasant
		if (v_fin < 0.5 && lb.z < 0.5 && lb.z > -2.5 && lb.y > VS_BOX.x + vm && lb.y < VS_BOX.y - vm && lb.x > VS_BOX.z + vm && lb.x < VS_BOX.w - vm) vs_out = true;
	}
#endif
	// taille du pixel sur l'eau, en texels du bruit doux : niveau de mip explicite pour les
	// bruits lus dans les branches de la boucle des vagues (dérivées non fiables dans une branche)
	float fwp = max(length(dFdx(p)), length(dFdy(p))) * float(textureSize(smooth_tex, 0).x);
	float depth = v_depth;
	vec3 co = coast_at(p);
	vec2 lg = lagoon_at(p);
	// normale analytique au pixel
	vec2 grad = vec2(0.0);
	vec2 gface = vec2(0.0);   // redressement visuel de la face qui va casser (ne déforme pas les motifs de mousse)
	float crest = 0.0;
	float shore_crest = 0.0;
	float giga_white = 0.0;
	float rg_core = 0.0;    // tempête : eau blanche des lames qui cassent (crête et avalanche sur la face)
	float rg_cov = 0.0;     // tempête : mousse laissée sur le dos des lames
	float rg_lum = 1.0;     // relief de cette eau blanche
	vec2 rg_g = vec2(0.0);  // sa pente (bosses du rouleau)
	float rg_toe = 0.0;     // ombre du rouleau sur l'eau devant lui
	vec3 rg_j = vec3(1.0, 1.0, 0.0);   // pincement des lames : xx, zz, xz (voir WaveField._sample_rage)
	float sw_a = 0.0, sw_s = 0.0, sw_c = 0.0;   // plus grande houle : phase au pixel (déferlantes des récifs)
	float amp_sum = 0.0;
	// écume « physique » : chaque crête qui casse laisse une traîne qui se dissout derrière elle
	float wc_cov = 0.0;     // moutons du clapot
	float surf_cov = 0.0;   // déferlement des vagues de bord
	float surf_core = 0.0;  // eau blanche pleine des vagues de bord qui cassent (lèvre et rouleau)
	float bk_foam = 0.0;    // 22 déc. : mousse chaotique du déferlement (lèvre, doigts sur la face, nappes déchirées)
	float bk_sh = 0.0;      // relief de cette mousse (0 creux/trou, 1 sommet de bulle)
	float bk_face = 0.0;    // face translucide de la vague qui va casser
	float g_pre = mix(0.5, gust_at(p), gust_on);
	// rafales visibles : bruit de bord étiré dans le sens du vent, qui défile avec lui
	vec2 gpw = normalize(wind_dir);
	vec2 gpq = vec2(dot(p, gpw), dot(p, vec2(-gpw.y, gpw.x)));
	float gp_en = textureLod(smooth_tex, gpq * vec2(0.006, 0.018) - vec2(time_s * 0.004, 0.0) + vec2(0.13, 0.47), 0.0).r * 0.65
			+ textureLod(smooth_tex, gpq * vec2(0.02, 0.05) + vec2(0.61, 0.29) - vec2(time_s * 0.01, 0.0), 0.0).r * 0.35;
	float gp = patch_at(p, gp_en);
	// traînées dans le sens du vent à l'intérieur : la rafale arrive en « doigts »
	gp = clamp(gp * (0.82 + 0.36 * smoothstep(0.3, 0.7, textureLod(smooth_tex, gpq * vec2(0.012, 0.09) - vec2(time_s * 0.02, 0.0), 0.0).r)), 0.0, 1.0);
	// plus de moutons dans la rafale (vent plus fort)
	g_pre = max(g_pre, 0.5 + 0.5 * gp);
	// part des crêtes du clapot qui moutonnent : rien sous ~5 m/s, beaucoup au-delà de 12 m/s
	float w_cap = wind_ms * mix(0.9, 1.15, g_pre);
	// au-delà de ~20 nœuds la mer devient moutonneuse : presque toutes les crêtes cassent
	float hw = smoothstep(6.5, 15.0, wind_ms);
	float cap_p = smoothstep(3.0, 10.0, w_cap) * (1.0 + 0.6 * smoothstep(8.0, 17.0, w_cap));
	// les moutons vont par zones (groupes de vagues, veines de vent) : quelques plaques
	// blanches, de grands espaces presque sans écume, jamais un semis régulier
	vec2 wdc = normalize(wind_dir);
	float czone = textureLod(smooth_tex, p * 0.0029 - wdc * time_s * 0.0011 + vec2(0.17, 0.61), 0.0).r;
	cap_p *= mix(mix(0.3, 1.5, hw), 1.6, smoothstep(0.3, 0.62, czone));
	float wc_halo = 0.0;    // zone de veines autour des moutons, plus large et plus pâle
	float wc_core = 0.0;    // tête blanche franche du mouton, juste sur la crête qui casse
	float cap_len = mix(8.0, 4.5, hw);   // plus courtes vagues encore lues au loin pour les moutons
	// moutons : la mer casse là où l'ensemble des vagues se resserre trop (pincement, comme les vraies crêtes), et
	// la mousse reste sur l'eau qui a cassé. Les vagues étant une somme de sinus, le pincement passé de cette
	// même eau se recalcule : huit instants, tous les pc_dt s, sans rien stocker ni lire de texture.
	float pc_now = 0.0;
	vec4 pc_a = vec4(0.0);
	vec4 pc_b = vec4(0.0);
	float pc_var = 0.0;     // variance du pincement de toute la mer du vent
	float pc_lost = 0.0;    // part des vagues trop petites pour ce pixel : adoucit le seuil au loin
	float px_m = fwp / float(textureSize(smooth_tex, 0).x);
	float pc_dt = 0.2 + 0.22 * textureLod(smooth_tex, p * 0.037 + 0.23, 0.0).r;
	bool pc_on = cap_p > 0.0 && v_dist < 2500.0;
	bool pc_past = v_dist < 450.0;
	vec3 zn = zone(p);
	float zm = sz_mask(p, depth, lg.x);
#ifdef VAGUE_SURF
	float vs_ca = vs_calm(p);
#endif
	float pk = port_k(p);
	for (int i = 0; i < 16; i++) {
		vec4 a = wave_a[i];
		vec4 b = wave_b[i];
		if (a.w <= 0.0) continue;
		float k = 6.2831853 / a.z;
		float fade = clamp(2.0 - v_dist / (a.z * 14.0), 0.0, 1.0);
		float km = kind_mask(b.z, depth, co.z) * lag_k(b.z, lg.x) * sz_damp(b.z, zm) * port_damp(b.z, pk);
		// perfs : vague sans effet sur ce pixel (vague de bord hors de sa zone, ou clapot court
		// effacé au loin qui ne porte pas de moutons) : on saute ses bruits et ses textures
		if (b.z > 1.5 && km <= 0.0) continue;
		float pc_aa = 0.0;
		if (pc_on && b.z > 0.5 && b.z < 1.5) {
			float q0 = b.x * k * sat_amp(a.w * km, k);
			pc_aa = smoothstep(2.0, 5.0, a.z / max(px_m, 0.001));
			pc_var += 0.5 * q0 * q0;
			if (a.z <= cap_len && fade <= 0.0) pc_aa = 0.0;
			pc_lost += 0.5 * q0 * q0 * (1.0 - pc_aa * pc_aa);
		}
		if (fade <= 0.0 && b.z > 0.5 && b.z < 1.5 && pc_aa <= 0.0) continue;
		float A = a.w * km * grp(p, a, b, zn) * deep_k(a, b, depth);
		if (b.z > 0.5 && b.z < 1.5) A = sat_amp(A, k);
#ifdef VAGUE_SURF
		A *= vs_ca;
#endif
		if (b.z < 0.5 && rage > 0.0) A = shore_sat(A, depth);
		vec2 se = shore_env(a, b, p, co, time_s);
		float sr = 0.0;
		if (b.z > 1.5) {
			A *= se.x;
			sr = shore_ratio(A, depth);
			A = shore_sat(A, depth);
		}
		float A_full = A;
		A *= fade;
		amp_sum += A;
		float th = k * (sph(a, b.z, p, co) + se.y) - b.w * k * time_s + b.y;
		float c = cos(th);
		float s = sin(th);
		grad += A * k * kdir(a, b.z, co) * c;
		crest += b.x * A * k * s;
		if (b.z > 1.5) shore_crest += A * max(s, 0.0) * smoothstep(0.0, 0.7, -c);
		if (b.z > 1.5 && sr > 0.65 && curl_on > 0.5) {
			// 22 déc. : la face de la vague qui va casser se redresse (normale seulement, le maillage
			// ne suit pas à plus de 15 m) et devient translucide : on voit la lumière à travers
			float brp = smoothstep(0.65, 1.0, sr) * (1.0 - smoothstep(2.0, 3.2, sr));
			float facew = smoothstep(0.1, -0.9, c) * smoothstep(-0.5, 0.7, s);
			gface -= A * k * kdir(a, b.z, co) * brp * facew * 3.0;
			bk_face = max(bk_face, brp * facew);
		}
		// phase par rapport à la crête la plus proche : 0 = sur la crête, > 0 derrière elle,
		// < 0 devant ; le changement de crête tombe dans le creux, où il n'y a plus d'écume
		float rel = 1.5707963 - th + 3.1415927;
		float crest_n = floor(rel / 6.2831853);
		float behind = rel - crest_n * 6.2831853 - 3.1415927;
		vec2 kd = normalize(kdir(a, b.z, co));
		float along = dot(p, vec2(-kd.y, kd.x));
		if (pc_aa > 0.0) {
			float q = b.x * A_full * k * pc_aa;
			pc_now += q * s;
			if (pc_past) {
				vec4 wt = vec4(1.0, 2.0, 3.0, 4.0) * (b.w * k * pc_dt);
				vec4 cw = cos(wt);
				vec4 sw = sin(wt);
				pc_a += q * (s * cw + c * sw);
				pc_b += q * ((s * cw.w + c * sw.w) * cw + (c * cw.w - s * sw.w) * sw);
			}
		}
		if (b.z > 1.5 && A > 0.01) {
			// vague de bord : elle casse quand sa hauteur atteint ~0,8 fois la profondeur
			// (sr ≈ 1) ; plus près du bord (sr > 1,5) le rouleau d'écume est presque continu
			float brk2 = smoothstep(0.82, 1.15, sr);
			float soup = smoothstep(1.3, 2.3, sr);
			// perfs : crête qui ne casse pas ici, rien à ajouter : on saute les quatre bruits
			if (brk2 > 0.0) {
			// la crête casse par tronçons (10 à 40 m) qui changent d'une crête à l'autre
			// tronçons déformés par un bruit 2D : plus de blocs rectangulaires répétés le long de la crête
			float wob2 = (textureLod(smooth_tex, p * 0.031 + vec2(float(i) * 0.23, crest_n * 0.113), log2(max(fwp * 0.031, 1.0))).r - 0.5) * 3.0;
			float alw = along + (textureLod(smooth_tex, p * 0.017 + vec2(0.41, crest_n * 0.07), log2(max(fwp * 0.017, 1.0))).r - 0.5) * 40.0;
			float segn2 = textureLod(smooth_tex, vec2(alw * 0.02, crest_n * 0.41 + float(i) * 0.3), log2(max(fwp * 0.03, 1.0))).r;
			float segb = textureLod(smooth_tex, vec2(alw * 0.07 + crest_n * 0.29, (behind + wob2) * 0.03 + float(i) * 0.17), log2(max(fwp * 0.07, 1.0))).r;
			float brk_all = brk2;
			brk2 *= smoothstep(0.28 - 0.2 * soup, 0.62 - 0.2 * soup, segb * mix(0.85, 1.2, segn2));
			float trail2 = behind > 0.0 ? exp(-behind * mix(0.6, 0.38, soup)) : exp(behind * 5.0);
			surf_cov = max(surf_cov, brk2 * trail2 * mix(0.6, 1.0, segn2));
			// mousse résiduelle : longue traîne derrière chaque crête, qui s'efface jusqu'à la suivante
			float resid = behind > 0.0 ? exp(-behind * 0.22) : 0.25;
			surf_cov = max(surf_cov, brk2 * 0.32 * segn2 * resid);
			// eau blanche pleine : la lèvre qui retombe juste devant et sur la crête, puis le
			// rouleau d'écume qui avance vers le bord (plus large une fois la vague cassée)
			// (toute la longueur de la section qui casse, pas seulement les tronçons de traîne)
			// front net juste devant la crête, plateau blanc (lèvre puis rouleau, plus large une fois
			// la vague cassée), puis fondu vers la traîne en dentelle
			float core2 = smoothstep(-0.4, 0.05, behind) * (1.0 - smoothstep(mix(0.45, 1.3, soup), mix(1.5, 2.7, soup), behind));
			surf_core = max(surf_core, brk_all * core2 * mix(0.6, 1.0, segn2) * mix(0.75, 1.0, segb));
			if (v_dist < 420.0 && brk_all > 0.02 && bk_foam < 0.95) {
				// mètres derrière la crête (< 0 : sur la face, devant elle)
				float mb = behind * a.z / 6.2831853;
				float tt = time_s;
				float ca = smoothstep(0.82, 1.3, sr);
				// along, pas alw : alw se replie (pente < -1) et fait des tourbillons ; ondulation légère par un bruit lent
				float wob0 = tsm(vec2(along * 0.05, mb * 0.05) + vec2(0.13 + crest_n * 0.21, tt * 0.015), 0.05, fwp) - 0.5;
				float uu = along + wob0 * 3.0;
				float vv = mb + wob0 * 1.5;
				// 1. lèvre : bande blanche déchirée sur la crête, plus épaisse quand la vague est cassée
				float lipn = tsm(vec2(uu * 0.27, vv * 0.2) + vec2(crest_n * 0.31, 0.7), 0.27, fwp);
				float lipb = exp(-pow((vv + 0.3) / (0.5 + 0.6 * soup), 2.0));
				float lipf = smoothstep(0.34, 0.62, lipb * (0.5 + 0.5 * ca) + (lipn - 0.5) * 1.1);
				// 2. doigts d'écume qui dévalent la face : traînées longues dans le sens de la marche
				float fn = tsm(vec2(uu * 0.5, vv * 0.04) + vec2(crest_n * 0.47, 0.3), 0.5, fwp);
				float flen = 1.5 + 5.5 * segn2 + 2.5 * ca;
				float fr = clamp(-vv / flen, 0.0, 1.0);
				float fing = smoothstep(0.52, 0.74, fn * 0.75 + 0.3 * lipn + 0.4 * (1.0 - fr)) * smoothstep(0.2, -0.3, vv) * (1.0 - smoothstep(0.55, 1.0, fr));
				// 3. banc de mousse derrière la crête : filaments étirés + plaques, trous qui s'ouvrent avec l'âge
				float lenb = 9.0 + 9.0 * soup;
				float age = clamp(vv / (lenb * 2.0), 0.0, 1.0);
				float dens = vv > 0.0 ? exp(-vv / lenb) : smoothstep(-2.5, 0.0, vv);
				float sn = tsm(vec2(uu * 0.33, vv * 0.07) + vec2(0.21, crest_n * 0.13), 0.33, fwp);
				float bn = tsm(vec2(uu * 0.11, vv * 0.13) + vec2(0.61 + crest_n * 0.07, 0.17), 0.13, fwp);
				float cel = textureLod(lace_tex, vec2(uu, vv) * 0.42 + vec2(0.37, crest_n * 0.11), log2(max(fwp * 0.42, 1.0))).r;
				float bub = 1.0 - smoothstep(0.0, 0.3, cel);
				float bub2 = bub;
				float patch = smoothstep(0.28, 0.66, bn);
				// couverture du banc (0..1) : la structure en bulles vient du code de mousse existant (dentelle
				// à trois échelles), qui devient pleine là où la couverture tend vers 1
				float covb = dens * (0.62 + 0.9 * patch + 0.4 * (sn - 0.5)) * (0.8 + 0.2 * bub2) - 0.15 * (1.0 - ca);
				// bulles isolées qui traînent autour de la nappe
				float speck = bub * smoothstep(0.08, 0.4, dens) * smoothstep(0.45, 0.7, sn) * 0.7;
				// longues traînées et voile d'eau aérée derrière le banc : filets étirés dans le sens de la marche
				float dl = vv > 0.0 ? exp(-vv / (lenb * 2.6)) : 0.0;
				float stn = sn;
				float strk = smoothstep(0.62, 0.85, stn) * dl * 0.8;
				float haze = smoothstep(0.25, 0.65, bn * 0.6 + sn * 0.4) * dl * 0.55;
				covb = max(covb, max(strk, haze));
				float gate = mix(0.65, 1.0, segb) * mix(0.8, 1.0, segn2);
				surf_cov = max(surf_cov, clamp(covb, 0.0, 1.0) * ca * gate);
				float bf = max(max(lipf, fing * 0.95), max(speck, smoothstep(0.62, 0.95, covb) * 0.92)) * ca * gate;
				bk_foam = max(bk_foam, bf);
				// relief : sommets blancs (lèvre, épaisseur) et parois de bulles, creux gris-bleu
				float sh = clamp(0.4 * lipf + 0.5 * covb + 0.3 * bub + 0.25 * bub2 - 0.1 * age, 0.0, 1.0);
				bk_sh = max(bk_sh, sh * bf);
			}
			}
		}
		if (b.z < 0.5 && rage > 0.0) {
			float pinch = b.x * A * k * s;
			rg_j -= pinch * vec3(a.x * a.x, a.y * a.y, a.x * a.y);
			// une lame casse quand elle devient trop raide : rouleau d'écume épais (rg_roll), puis filets sur le dos
			float st = A * k;
			if (st > 0.125 && a.z < 250.0) {
				float mb = behind * a.z / 6.2831853;      // m derrière la crête (< 0 : sur la face)
				float cs1 = crest_n * 0.371 + float(i) * 0.217;
				vec4 r = rg_roll(along, mb, st, cs1, fwp);
				if (r.w > 0.0) {
					if (r.y > rg_core) {
						float e = clamp(fwp / float(textureSize(smooth_tex, 0).x), 0.9, 4.0);   // écart large : de près, les marches du bruit 8 bits dessinaient des veines
						float ha = rg_roll(along + e, mb, st, cs1, fwp).x;
						float hb = rg_roll(along, mb + e, st, cs1, fwp).x;
						rg_core = r.y;
						// along suit (-kd.y, kd.x), mb recule : -kd
						rg_g = vec2(-kd.y, kd.x) * (ha - r.x) / e - kd * (hb - r.x) / e;
						// grain déroulé le long du front (hauteur comprise), sinon il s'étire sur la pente ; il roule vers l'avant
						vec2 q = vec2(along, mb + v_roll * 1.3 + time_s * 2.6) + cs1 * 17.0;
						float ge = clamp(e * 0.7, 0.6, 2.0);
						float g0 = rg_grain(q, fwp);
						float nr = 1.0 - smoothstep(0.25, 1.6, e);
						rg_g += nr * (vec2(-kd.y, kd.x) * (rg_grain(q + vec2(ge, 0.0), fwp) - g0) - kd * (rg_grain(q + vec2(0.0, ge), fwp) - g0)) / ge * 0.3;
						rg_lum = mix(0.8, 1.05, smoothstep(0.1, 0.7, r.x / (0.35 + 1.75 * r.w))) * mix(1.0, mix(0.74, 1.08, smoothstep(0.3, 1.1, g0)), nr);
					}
					// pied du rouleau : l'eau juste devant est dans son ombre
					rg_toe = max(rg_toe, r.w * smoothstep(-5.0, 0.0, r.z) * (1.0 - smoothstep(0.0, 3.0, r.z)) * (1.0 - r.y));
					float fn = tsm(vec2(along * 0.047 + cs1, cs1 * 0.7 + 0.3 - time_s * 0.012), 0.047, fwp);
					float tr = mb > 0.0 ? exp(-mb / 34.0) : 0.0;
					// filets d'écume arrachés au pied, étirés vers le haut de la face qui les aspire
					float strk = tsm(vec2(along * 0.23 + cs1, mb * 0.018 + cs1 + time_s * 0.02), 0.23, fwp) * 0.6 + tsm(vec2(along * 0.61, mb * 0.045 + cs1 + time_s * 0.05), 0.61, fwp) * 0.4;
					rg_cov = max(rg_cov, 1.25 * r.w * smoothstep(-22.0, -1.0, r.z) * step(mb, 0.0) * smoothstep(0.46, 0.64, strk));
					rg_cov = max(rg_cov, r.w * tr * (0.25 + 0.75 * smoothstep(0.35, 0.68, fn)));
				}
			}
		}
		if (b.z < 0.5 && a.w > sw_a) { sw_a = a.w; sw_s = s; sw_c = c; }
		if (b.z < 0.5 && a.w > 4.0 && giga > 0.0) {
			float set_k = smoothstep(0.95, 1.3, grp(p, a, b, zn));
			float lip = smoothstep(0.8, 0.97, s) * smoothstep(-0.1, 0.35, -c);
			float soup = smoothstep(-0.35, 0.75, s) * smoothstep(0.25, 0.85, -c) * 0.85;
			giga_white = max(giga_white, max(lip, soup) * set_k);
		}
	}
	// zone de houle régulière (mêmes trains que le sommet)
	if (zm > 0.0) {
		for (int j = 0; j < 2; j++) {
			vec4 t = j == 0 ? sz_t0 : sz_t1;
			float zA = t.w * zm * clamp(2.0 - v_dist / (t.z * 14.0), 0.0, 1.0);
			if (zA <= 0.0) continue;
			float zk = 6.2831853 / t.z;
			vec2 zd = normalize(t.xy);
			float zq = j == 0 ? sz_p.x : sz_p.z;
			float zth = zk * (dot(zd, p) - sqrt(9.81 / zk) * time_s) + (j == 0 ? sz_p.y : sz_p.w);
			grad += zA * zk * zd * cos(zth);
			crest += zq * zA * zk * sin(zth);
			amp_sum += zA;
		}
	}
	{
		float bk = bottom_k(amp_sum, depth);
		grad *= bk;
		gface *= bk;
		crest *= bk;
		shore_crest *= bk;
		if (rage > 0.0) {
			// vraie pente des lames : l'eau se resserre vers la crête, la face y devient un mur
			vec3 j = mix(vec3(1.0, 1.0, 0.0), rg_j, bk);
			grad = vec2(grad.x * j.y - grad.y * j.z, grad.y * j.x - grad.x * j.z) / max(j.x * j.y - j.z * j.z, 0.38);
			grad += rg_g * bk;
		}
	}
	if (pc_on && pc_var > 1e-7) {
		float sg = sqrt(pc_var);
		// seuil en écarts types : plus le vent monte (et dans la risée), plus de crêtes cassent ; bord déchiré
		vec2 wq = vec2(dot(p, wdc), dot(p, vec2(-wdc.y, wdc.x)));
		float rag = textureLod(foam_mat, wq * vec2(0.06, 0.045) + 0.19, log2(max(px_m * 0.06 * 1024.0, 1.0))).b - 0.5;
		float lim = mix(2.35, 1.45, smoothstep(5.0, 16.0, w_cap)) - 0.5 * (smoothstep(0.3, 0.62, czone) - 0.5) - 0.9 * rag;
		float soft = 0.55 + 1.6 * sqrt(pc_lost / pc_var);
		float calm_k = smoothstep(4.0, 7.0, w_cap);
		vec4 lo = vec4((lim - 0.5 * (soft - 0.55)) * sg);
		vec4 hi = lo + soft * sg;
		float b0 = smoothstep(lo.x, hi.x, pc_now);
		// 1er janv. (remi : « zones plus centralisées », « grosse patate ») : petit coeur blanc, et les veines autour
		vec4 hl = lo - 1.2 * sg;
		vec4 hh = lo + 0.5 * sg;
		float h0 = smoothstep(hl.x, hh.x, pc_now);
		wc_core = b0 * calm_k;
		float keep = 1.0 - b0 * 0.9;
		if (pc_past) {
			float life = 2.0 + 1.6 * hw;    // s : la mousse se défait
			lo -= 0.35 * sg;               // un peu plus large que la crête : la traîne est continue
			vec4 past = smoothstep(lo, hi, pc_a) * exp(-vec4(1.0, 2.0, 3.0, 4.0) * pc_dt / life) * vec4(0.66, 0.6, 0.53, 0.46);
			vec4 old = smoothstep(lo, hi, pc_b) * exp(-vec4(5.0, 6.0, 7.0, 8.0) * pc_dt / life) * vec4(0.4, 0.32, 0.22, 0.1);
			vec4 hp = smoothstep(hl, hh, pc_a) * vec4(0.95, 0.88, 0.8, 0.72);
			vec4 ho = smoothstep(hl, hh, pc_b) * vec4(0.62, 0.5, 0.36, 0.2);
			h0 = max(h0, max(max(max(hp.x, hp.y), max(hp.z, hp.w)), max(max(ho.x, ho.y), max(ho.z, ho.w))));
			keep = min(keep, 1.0 - max(max(max(past.x, past.y), max(past.z, past.w)), max(max(old.x, old.y), max(old.z, old.w))));
		}
		wc_cov = (1.0 - keep) * calm_k;
		wc_halo = h0 * calm_k;
	}
	// tempête : les crêtes du clapot moutonnent presque toutes
	// (12 déc. : écume des moutons baissée d'environ 20 % hors tempête, demande de remi)
	// 13 déc. soir (remi : l'eau est déjà trop blanche en STORM) : moutons moins gonflés par la tempête
	wc_cov = min(1.0, wc_cov * (0.8 + 0.85 * storm));
	wc_core = min(1.0, wc_core * (0.78 + 0.45 * storm));
	// STORM : le blanc appartient aux lames ; les petits moutons partout les rapetissaient
	wc_halo *= mix(1.0, 0.42, rage);
	wc_cov *= mix(1.0, 0.42, rage);
	wc_core *= mix(1.0, 0.5, rage);
	// sillage : relief et écume (pente par différences finies, seulement près de la planche)
	vec2 wk = vec2(0.0);
	vec2 pw = v_world;
	if (wake_n >= 2 && length(pw - wake_pts[0].xy) < 60.0) {
		int ws = wake_seg(pw);
		if (ws >= 0) {
			wk = wake_eval(pw, ws, true);
			float e = 0.12;
			grad += vec2(wake_eval(pw + vec2(e, 0.0), ws, false).x - wk.x, wake_eval(pw + vec2(0.0, e), ws, false).x - wk.x) / e;
		}
	}
	// ronds dans l'eau des dauphins (pente seulement jusqu'où un pixel sait la montrer)
	if (ring_near(p)) {
		float e = 0.12;
		float h0 = ring_h(p);
		grad += vec2(ring_h(p + vec2(e, 0.0)) - h0, ring_h(p + vec2(0.0, e)) - h0) / e * (1.0 - smoothstep(60.0, 130.0, v_dist));
	}
	// sillages des IA : même relief et même écume que le joueur
	// 12 déc. (remi : seules 2-3 IA avaient une traînée) : l'écume du sillage fait 5 à 50 cm de
	// large, invisible au-delà de ~60 m. De loin on ajoute une traînée blanche dans l'axe,
	// élargie à la taille d'un pixel, qui s'efface avec l'âge du point.
	float ai_pfw = length(fwidth(p));
	float ai_far = 0.0;
	float ai_fk = smoothstep(22.0, 75.0, v_dist);
	// au loin les bourrelets sont plus fins qu'un pixel : leur ombre ferait des traits sombres
	float ai_nk = 1.0 - smoothstep(25.0, 90.0, v_dist);
	for (int k = 0; k < 12; k++) {
		int gs = ai_seg(pw, k);
		if (gs < 0) continue;
		vec2 aw = ai_eval(pw, gs, true);
		float e = 0.12;
		if (ai_nk > 0.0) grad += ai_nk * vec2(ai_eval(pw + vec2(e, 0.0), gs, false).x - aw.x, ai_eval(pw + vec2(0.0, e), gs, false).x - aw.x) / e;
		wk = vec2(wk.x + aw.x, max(wk.y, aw.y));
		if (ai_fk > 0.0) {
			vec4 ta = ai_tr[gs];
			vec4 tb = ai_tr[gs + 1];
			vec2 tab = tb.xy - ta.xy;
			float tt = clamp(dot(pw - ta.xy, tab) / max(dot(tab, tab), 1e-4), 0.0, 1.0);
			float tage = mix(ta.z, tb.z, tt);
			float tw0 = 0.45 + tage * 0.2;
			float tfw = max(tw0, ai_pfw * 1.3);
			float tx = length(pw - ta.xy - tab * tt) / tfw;
			ai_far = max(ai_far, mix(abs(ta.w), abs(tb.w), tt) * exp(-tx * tx) * exp(-tage / 2.6)
				* (1.0 - smoothstep(5.0, 8.5, tage)) * (1.0 - smoothstep(30.0, 45.0, ai_tr_s[gs - gs % AI_PTS] - mix(ai_tr_s[gs], ai_tr_s[gs + 1], tt)))
				* (0.55 + 0.9 * texture(smooth_tex, pw * 0.09).r) * clamp(1.5 * tw0 / tfw, 0.4, 1.0));
		}
	}
	ai_far *= ai_fk;
	wk.y = max(wk.y, ai_far);
	// eau repoussée par les ferries et les zodiacs
	vec4 bwk = v_bw > 0.0 ? boat_wake(pw, 0.0) : vec4(0.0);
	grad += bwk.yz;
	if (bwk.w > 0.05 && v_dist < 90.0) {
		// eau battue : bosses et bouillons sous la mousse, qui avancent un peu
		vec2 bq = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * pw * 0.41 + texture(smooth_tex, pw * 0.13).r * 1.5 + vec2(time_s * 0.05, -time_s * 0.04);
		vec2 bg = vec2(texture(smooth_tex, bq).r, texture(smooth_tex, bq + 0.5).r)
			+ 0.6 * vec2(texture(smooth_tex, bq * 2.7 + 0.2).r, texture(smooth_tex, bq * 2.7 + 0.7).r) - 0.8;
		grad += bg * 0.9 * min(bwk.w, 1.0) * (1.0 - smoothstep(35.0, 90.0, v_dist));
	}
	// petits remous autour de la planche : l'eau bouge un peu sous et autour du rider
	vec2 bdl = pw - board_fx.xy;
	float br2 = dot(bdl, bdl);
	if (br2 < 30.0) {
		float rr = exp(-br2 / 5.0) * (0.35 + 0.65 * clamp(board_spd / 7.0, 0.0, 1.0));
		vec2 rp = p * 0.9 + vec2(time_s * 0.55, -time_s * 0.4);
		grad += rr * 0.16 * (vec2(texture(smooth_tex, rp).r, texture(smooth_tex, rp + 0.5).r) - 0.5) * 2.0;
	}
#ifdef VAGUE_SURF
	vec4 vs_l = vs_loc(v_world);
	float vsA = vs_amp(vs_l.y, vs_l.z, vs_l.w);
	float vs_y = vs_shape(vs_l.x, vs_l.y, vsA);
	float vs_st = vs_steep(vs_l.y) * smoothstep(0.3, 2.0, vsA);
	float vs_lv = v_lp.z;                                   // 1 : on est sur la lèvre
	float vs_fc = smoothstep(-0.5, 0.4, vs_l.x) * (1.0 - smoothstep(5.0, 10.0, vs_l.x)) * vs_st;   // 1 : sur la face
	float vs_bo = 0.0;
	float vs_blum = 1.0;
	{
		float e = clamp(fwp / float(textureSize(smooth_tex, 0).x), 0.06, 2.0);
		float h0 = vs_h(v_world);
		grad += vec2(vs_h(v_world + vec2(e, 0.0)) - h0, vs_h(v_world + vec2(0.0, e)) - h0) / e;
		vs_bo = vs_boil(vs_l.x, vs_l.y, vs_l.w, vs_l.z, fwp);
		if (vs_bo > 0.01) {
			float be = max(e, 0.15);
			float ba = vs_boil(vs_l.x, vs_l.y, vs_l.w + be, vs_l.z, fwp);
			float bx = vs_boil(vs_l.x + be, vs_l.y, vs_l.w, vs_l.z, fwp);
			grad += (vs_s * (ba - vs_bo) + vs_d * (bx - vs_bo)) / be * 0.6;      // mousse : la lumière y pénètre, relief adouci
			vec2 gq = vec2(vs_l.w, vs_l.x + vs_bo * 1.4 - time_s * 2.2);
			float ge = clamp(e * 1.5, 0.1, 1.5);
			float g0 = rg_grain(gq, fwp);
			float gk = (1.0 - smoothstep(0.25, 1.6, e)) * smoothstep(0.02, 0.3, vs_bo);
			vec2 gg = vec2(rg_grain(gq + vec2(ge, 0.0), fwp) - g0, rg_grain(gq + vec2(0.0, ge), fwp) - g0) / ge * 0.3 * gk;
			grad += vs_s * gg.x + vs_d * gg.y;
			vs_blum = mix(1.0, mix(0.72, 1.06, smoothstep(0.3, 1.1, g0)), gk) * mix(0.8, 1.05, smoothstep(0.1, 1.2, vs_bo));
		}
		// l'eau aspirée vers le haut de la face : stries verticales
		float se = max(e, 0.05);
		vec2 sq = vec2(vs_l.w * 0.55, vs_l.x * 0.07 + time_s * 0.16);
		float s0 = tsm(sq, 0.55, fwp) + 0.5 * tsm(sq * 2.3 + 0.3, 1.26, fwp);
		float s1 = tsm(sq + vec2(se * 0.55, 0.0), 0.55, fwp) + 0.5 * tsm((sq + vec2(se * 0.55, 0.0)) * 2.3 + 0.3, 1.26, fwp);
		grad += vs_s * (s1 - s0) / se * 0.16 * vs_fc * (1.0 - smoothstep(40.0, 140.0, v_dist));
	}
#endif
	vec3 n = normalize(vec3(-(grad.x + gface.x), 1.0, -(grad.y + gface.y)));
#ifdef VAGUE_SURF
	if (vs_lv > 0.0) {
		vec3 ln = normalize(v_ln);
		ln.y = mix(ln.y, abs(ln.y) + 0.3, smoothstep(VS_LAND - 3.0, VS_LAND + 1.0, vs_l.y));      // devenue mousse : éclairée par le ciel
		float se = 0.06;
		vec2 sq = vec2((vs_l.w + 2.6 * tsm(vec2(vs_l.w * 0.07, vs_l.z * 0.31), 0.07, 1.0)) * 0.8, v_lp.x * 0.9);
		ln += vec3(vs_s.x, 0.0, vs_s.y) * (tsm(sq, 0.8, fwp) - tsm(sq + vec2(se * 0.8, 0.0), 0.8, fwp)) / se * 0.14;
		n = normalize(mix(n, ln, vs_lv));
	}
	// la mousse diffuse la lumière dans sa masse : relief presque effacé à contre-jour
	float vs_cj = pow(clamp(dot(-normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), normalize(sun_dir)) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	// sommet du bouillon, entre la lèvre et la mousse : l'arête de la crête y ferait une facette bleue, à l'ombre
	float vs_top = smoothstep(VS_LAND - 1.0, VS_LAND + 3.0, vs_l.y) * (1.0 - smoothstep(26.0, 40.0, vs_l.y)) * smoothstep(-9.0, -5.0, vs_l.x) * smoothstep(3.0, 1.5, vs_l.x);
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), max((0.25 + 0.65 * vs_cj) * smoothstep(0.02, 0.3, vs_bo), 0.85 * vs_top) * (1.0 - vs_lv)));
#endif

	// risées : plaques de rides plus serrées et plus sombres qui avancent avec le vent
	float g = gust_at(p);
	// zones de rafales : masque à grande échelle qui dérive avec le vent (beaucoup de risées
	// à certains endroits, presque rien ailleurs)
	vec2 wdr = normalize(wind_dir);
	vec2 zq = p * 0.0016 - wdr * time_s * 0.004;
	float zone = texture(smooth_tex, zq).r * 0.65 + texture(smooth_tex, zq * 2.1 + vec2(0.3, 0.7) - wdr * time_s * 0.003).r * 0.35;
	g = clamp(g * 0.5 + smoothstep(0.45, 0.72, zone) * 0.65 - 0.08, 0.0, 1.0);
	// dans la risée : rides fines et serrées, régulières, en travers du vent, qui défilent
	vec2 rp2 = vec2(dot(p, wdr), dot(p, vec2(-wdr.y, wdr.x)));
	float rip = texture(smooth_tex, rp2 * vec2(0.85, 0.2) - vec2(time_s * 0.9, 0.0)).r * 0.6
			+ texture(smooth_tex, rp2 * vec2(1.7, 0.45) + vec2(0.5, 0.2) - vec2(time_s * 1.4, 0.0)).r * 0.4;
	float risee = smoothstep(0.5, 0.82, g) * gust_on;
	float gust = mix(0.5, g, gust_on);
	float wind01 = clamp(wind_ms / 14.0, 0.0, 1.6);
	// mer calme : presque plus de rides, la surface devient un miroir qui ondule doucement
	// 16 déc. (remi : « hors risée la mer a l'air d'être à 0 nd ») : hors risée on garde des rides
	// cohérentes avec le vent réel, la rafale n'ajoute qu'un peu de rides en plus
	float ripple = (0.12 + 1.1 * wind01) * mix(0.85, 1.22, gust) * (1.0 + 0.6 * gust_amount * (gust - 0.5) * 2.0);
	// rafale : surface hachée de rides serrées (c'est ce qui la rend sombre)
	ripple *= 1.0 + 0.5 * gp;
	// vent fort : surface hachée partout (rides plus fortes à partir de ~16 nds)
	ripple *= 1.0 + 0.5 * smoothstep(7.0, 14.0, wind_ms);
	risee = max(risee * 0.6, gp);
	vec3 n_waves = n;

	// traits de vent : longues bandes lisses (nappes) alignées sur le vent, sans bord net.
	// Elles ne sont pas peintes en blanc : elles calment les rides, donc reflètent le ciel
	// un peu autrement que l'eau autour, et se perdent dans les risées.
	float slick = 0.0;
	{
		vec2 wd0 = normalize(wind_dir);
		vec2 sp0 = vec2(dot(p, wd0), dot(p, vec2(-wd0.y, wd0.x)));
		vec2 warp = vec2(texture(smooth_tex, p * 0.0009 + vec2(0.31, 0.17)).r,
				texture(smooth_tex, p * 0.0011 + vec2(0.71, 0.53)).r) - 0.5;
		// taches organiques (pas des traits) : bruit fbm à peine étiré dans le sens du vent,
		// tailles et intensités variables, qui dérivent avec le vent, naissent et s'estompent
		vec2 q = sp0 * vec2(0.0055, 0.011) + warp * vec2(0.8, 0.8) - vec2(time_s * 0.011, 0.0);
		float f = texture(smooth_tex, q).r * 0.5
				+ texture(smooth_tex, q * 2.3 + vec2(0.37, 0.11)).r * 0.3
				+ texture(smooth_tex, q * 5.3 + vec2(0.71, 0.29) - vec2(time_s * 0.02, 0.0)).r * 0.2;
		float region = texture(smooth_tex, p * 0.0006 + vec2(0.23, 0.81)).r;
		slick = smoothstep(0.56 - 0.1 * region, 0.7, f) * mix(0.45, 1.0, region);
		slick *= smoothstep(0.32, 0.62, texture(smooth_tex, sp0 * vec2(0.0019, 0.0032) + vec2(-time_s * 0.004, 0.4)).r);
		// 16 déc. : à 20+ nœuds la mer ne doit plus avoir de nappes lisses (remi : 28 nds = pétole)
		slick *= smoothstep(2.5, 6.0, wind_ms) * mix(1.0, 0.08, smoothstep(7.5, 12.5, wind_ms));
		// moins marqués dans les risées, où la surface est hachée
		slick *= mix(1.0, 0.55, gust);
	}
	slick *= 0.6;
	ripple *= 1.0 - 0.6 * slick;

	// rides fines (capillaires) : deux couches qui défilent dans le sens du vent
	if (micro_on > 0.5) {
		float far = clamp(1.0 - v_dist / 900.0, 0.15, 1.0);
		vec2 wd = normalize(wind_dir);
		vec2 wpp = vec2(dot(p, wd), dot(p, vec2(-wd.y, wd.x)));
		vec2 uv1 = wpp * vec2(0.06, 0.09) - vec2(time_s * 0.05 * (0.5 + wind01), 0.0);
		vec2 uv2 = wpp * vec2(0.19, 0.26) + vec2(-time_s * 0.11 * (0.5 + wind01), time_s * 0.02);
		vec2 uv3 = p * 0.55 + vec2(time_s * 0.21, -time_s * 0.13);
		vec3 m1 = texture(micro_a, uv1).xyz * 2.0 - 1.0;
		vec3 m2 = texture(micro_b, uv2).xyz * 2.0 - 1.0;
		vec3 m3 = texture(micro_b, uv3).xyz * 2.0 - 1.0;
		// rides inégales : plus serrées sur les crêtes et dans certaines zones, plus lisses
		// dans les creux et ailleurs (sinon la mer est un bruit uniforme vu de haut)
		float rz = texture(smooth_tex, p * 0.0042 + wd * time_s * 0.0011 + vec2(0.41, 0.07)).r;
		float rmod = mix(0.45, 1.25, smoothstep(0.3, 0.72, rz)) * mix(0.7, 1.2, smoothstep(-0.12, 0.2, crest));
		// 22 déc. (remi : l'eau crépite) : chaque couche de rides disparait quand l'empreinte du pixel
		// (m au sol) dépasse son détail (sinon, au loin et en rasant, un pixel moyenne des dizaines de
		// facettes et saute d'une image à l'autre : points blancs et tirets sombres qui scintillent)
		float pfw_m = length(fwidth(p));
		float aa1 = 1.0 - smoothstep(0.5, 2.0, pfw_m);
		float aa2 = 1.0 - smoothstep(0.15, 0.6, pfw_m);
		float aa3 = 1.0 - smoothstep(0.05, 0.2, pfw_m);
		vec2 dm = (m1.xy * 0.55 * aa1 + m2.xy * 0.4 * aa2 + m3.xy * 0.25 * aa3 * clamp(1.0 - v_dist / 60.0, 0.0, 1.0)) * ripple * far * rmod;
		// remettre dans le repère monde (u = sens du vent)
		vec2 dw = wd * dm.x + vec2(-wd.y, wd.x) * dm.y;
		// vent fort : la surface est hachée partout, plus de zones lisses comme de l'huile
		float rough_w = smoothstep(7.0, 17.0, wind_ms);
		n = normalize(n + vec3(dw.x, 0.0, dw.y) * (0.45 + 0.5 * rough_w));
		// grandes ondulations (30 à 60 m) : larges facettes qui renvoient tantôt le ciel clair
		// de l'horizon, tantôt le zénith plus sombre
		vec3 m5 = texture(micro_a, wpp * vec2(0.0042, 0.0065) - vec2(time_s * 0.012, time_s * 0.004)).xyz * 2.0 - 1.0;
		vec2 d5 = m5.xy * (0.16 + 0.24 * wind01) * mix(0.6, 1.2, rz) * (1.0 - smoothstep(4.0, 20.0, pfw_m));
		n = normalize(n + vec3(wd.x * d5.x - wd.y * d5.y, 0.0, wd.y * d5.x + wd.x * d5.y));
		// clapot moyen (1 à 3 m) qui casse les grands reflets
		// étiré en travers du vent (crêtes allongées, pas des bosses rondes) et plafonné par
		// vent fort : le relief du gros temps vient des vagues, pas de ce bruit
		vec3 m4 = texture(micro_a, wpp * vec2(0.03, 0.012) - vec2(time_s * 0.03, time_s * 0.011)).xyz * 2.0 - 1.0;
		vec2 d4 = m4.xy * (0.14 + 0.1 * rough_w) * far * mix(0.6, 1.2, rz) * (1.0 - smoothstep(0.8, 4.0, pfw_m));
		n = normalize(n + vec3(wd.x * d4.x - wd.y * d4.y, 0.0, wd.y * d4.x + wd.x * d4.y));
	}
	if (rain > 0.01 && v_dist < 90.0) {
		vec2 rr = rain_ripples(p, time_s, rain);
		n = normalize(n + vec3(rr.x, 0.0, rr.y) * 0.3 * (1.0 - v_dist / 90.0));
	}

	// épaisseur d'eau vue à travers (profondeur écran)
	float scene_d = depth_far(SCREEN_UV);
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	sv.xyz /= sv.w;
	float thick = clamp(-sv.z - (-VERTEX.z), 0.0, 200.0);
	// repli : épaisseur déduite de la carte de profondeur, le long du regard
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float thick_map = max(depth, 0.0) / max(abs(vw.y), 0.12);
	if (thick < 0.05 && depth > 0.6) thick = thick_map;
	thick = min(thick, thick_map * 1.5 + 0.5);

	// couleur de l'eau : turquoise sur le sable, vert-bleu profond au large
	float dcol = clamp(depth, 0.0, 40.0);
	vec3 water = mix(shallow_col, mid_col, smoothstep(0.5, 7.0, dcol));
	water = mix(water, deep_col, smoothstep(8.0, 28.0, dcol));
	water = mix(water, shallow_col * 1.6 + sss_col * 0.5, bk_face * 0.5 * (1.0 - storm));
	// eau du large moins noire : bleu diffusé sous la surface, variable par grandes plaques
	float up_k = texture(smooth_tex, p * 0.0013 + vec2(0.77, 0.33)).r;
	water += vec3(0.004, 0.016, 0.026) * mix(0.6, 1.5, up_k) * smoothstep(4.0, 20.0, dcol) * (1.0 - storm);
	// Dakala : lagon. L'eau elle-même reste discrète (turquoise désaturé, plus sombre et plus
	// bleu en s'éloignant du bord) : la couleur vient surtout du sable blanc vu à travers.
	vec3 lag_body = mix(lagoon_col, vec3(0.06, 0.32, 0.36), smoothstep(1.5, 7.5, dcol));
	lag_body *= 0.92 + 0.16 * up_k;
	// 19 déc. (remi : trop bleu, même par mauvais temps) : par ciel couvert le lagon vire au
	// vert-gris terne, et même par grand beau il est un peu moins saturé
	float lag_dull = clamp(1.0 - sun_k, 0.0, 1.0);
	float lag_l = dot(lag_body, vec3(0.299, 0.587, 0.114));
	lag_body = mix(lag_body, vec3(lag_l), 0.16 + 0.4 * lag_dull);
	lag_body *= 1.0 - 0.32 * lag_dull;
	water = mix(water, lag_body, lg.x * 0.85);
	// tempête : plus de turquoise, eau sombre gris-vert chargée de sable en suspension
	// tempête : eau gris ardoise, presque sans couleur (remi : plus gris, moins coloré)
	// 16 déc. (photoréalisme) : faces tournées vers le soleil / le ciel un peu plus claires et
	// vert-gris, creux plus plombés : la mer de tempête a du relief, pas une nappe uniforme
	float st_face = clamp(0.5 + 1.6 * dot(n.xz, -normalize(sun_dir.xz + vec2(1e-4))), 0.0, 1.0) * (1.0 - 0.5 * smoothstep(60.0, 400.0, v_dist));
	vec3 st_w = mix(vec3(0.038, 0.047, 0.05), vec3(0.072, 0.088, 0.086), st_face * (0.5 + 0.5 * up_k));
	// lames de tempête : creux presque noirs, haut de la face vert bouteille là où la lumière traverse l'eau
	float rg_h = smoothstep(-5.0, 6.5, v_height);
	st_w = mix(st_w, mix(vec3(0.020, 0.028, 0.031), vec3(0.056, 0.084, 0.080), rg_h * rg_h) * (0.8 + 0.4 * st_face), rage);
	water = mix(water, mix(st_w, vec3(0.072, 0.08, 0.079), 1.0 - smoothstep(1.0, 8.0, dcol)), storm * 0.92);
	// 23 déc. (remi : l'eau s'éclaircit avec le vent, à l'inverse de la réalité, cf. photo Gruissan) :
	// vent fort = clapot court, bulles et sédiments en suspension -> eau plus sombre, plus verte, plus trouble
	float wd_k = smoothstep(6.0, 17.0, wind_ms);
	vec3 turb = vec3(0.026, 0.115, 0.105) * (0.8 + 0.4 * up_k);
	water = mix(water, turb, wd_k * 0.5 * (1.0 - storm) * (1.0 - lg.x));
	// les risées assombrissent la surface (moins de reflet du ciel clair)
	water *= mix(1.0, mix(1.05, 0.9, gust), gust_on * clamp(wind01 * 1.2, 0.3, 1.0));
	// risées : eau assombrie par les petites rides serrées, plus ou moins marquées
	water *= mix(1.0, 0.86 + 0.1 * rip, risee * clamp(wind01 * 1.3, 0.3, 1.0));
	// rafale franche : nettement plus sombre et un peu plus bleue, lisible de loin
	water *= mix(vec3(1.0), (vec3(0.66, 0.73, 0.82) + 0.06 * rip) * (1.0 - 0.2 * gust_boost), gp);

	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 emit = vec3(0.0);
#ifdef VAGUE_SURF
	{
		// plus la vague est mince (haut de la face, lèvre), plus la lumière la traverse
		float hi = clamp(vs_y / max(vs_H, 0.5), 0.0, 1.0);
		float thin_k = max(vs_fc * smoothstep(0.12, 0.95, hi), vs_lv);
		float toward = pow(clamp(dot(-view_w, normalize(sun_dir)) * 0.5 + 0.5, 0.0, 1.0), 2.0);
		water = mix(water, vec3(0.012, 0.085, 0.085), vs_fc * 0.6);
		water = mix(water, vec3(0.04, 0.235, 0.195), thin_k * 0.75);
		emit += vec3(0.035, 0.27, 0.20) * sun_col * sun_k * thin_k * thin_k * (0.10 + 0.75 * toward);
	}
#endif
	float transp = 0.0;
	if (refr_on > 0.5) {
		vec2 ruv = SCREEN_UV + n.xz * 0.025 * clamp(thick * 0.3, 0.0, 1.0);
		vec3 behind = textureLod(screen_tex, ruv, 0.0).rgb;
		vec3 trans = exp(-absorb * thick * 1.2 * mix(1.0, 0.45, lg.y));
		// eau bretonne : claire sur le sable, vite opaque dès 3 à 4 m ; lagon : très claire, on
		// voit le fond (sable, herbiers) jusqu'à 4 à 6 m
		transp = clamp(exp(-thick * mix(1.35, 0.2, lg.y)), 0.0, 1.0) * mix(0.8, 0.96, lg.x);
		// tout ce qu'on voit à travers l'eau vire au bleu : le rouge est absorbé d'abord, puis
		// la diffusion noie l'image dans le bleu-vert avec l'épaisseur ; turquoise sur le sable
		float sand = max(1.0 - smoothstep(0.5, 4.0, depth), lg.y * (1.0 - smoothstep(3.0, 14.0, depth)));
		vec3 lag_sand_tint = mix(vec3(0.085, 0.37, 0.39), vec3(0.075, 0.2, 0.21), lag_dull * 0.8);
		vec3 tint = mix(inscatter, mix(vec3(0.08, 0.42, 0.44), mix(vec3(0.06, 0.29, 0.32), lag_sand_tint * 0.85, lag_dull), lg.x), sand);
		tint = mix(tint, vec3(0.065, 0.075, 0.078), storm * 0.9);
		tint = mix(tint, vec3(0.05, 0.15, 0.14), wd_k * 0.5 * (1.0 - storm) * (1.0 - lg.x));
		vec3 seen = mix(behind * trans, tint, 1.0 - exp(-thick * 0.95 * mix(1.0, mix(0.35, 0.1, lg.x), lg.y)));
		emit += seen * transp * 0.85;
	}
	// Dakala : lumière renvoyée par le sable blanc sous l'eau claire du lagon (peu profond = plus vif)
	emit += lagoon_col * 0.025 * lg.x * lg.y * smoothstep(0.6, 2.0, depth) * (1.0 - smoothstep(3.0, 8.0, depth)) * (1.0 - storm) * (1.0 - 0.75 * lag_dull);

	// lumière à travers les crêtes face au soleil
	if (sss_on > 0.5) {
		vec3 sd = normalize(sun_dir);
		float toward = pow(clamp(dot(-view_w, sd) * 0.5 + 0.5, 0.0, 1.0), 3.0);
		float hgt = clamp(v_height * mix(0.9, 0.14, rage) + 0.25 * (1.0 - rage), 0.0, 1.5);
		float facing = clamp(1.0 - dot(n, vec3(0.0, 1.0, 0.0)) * 0.6, 0.0, 1.0);
		emit += sss_col * sun_col * toward * hgt * facing * 0.45 * (1.0 - transp);
		emit += sss_col * 0.05 * clamp(v_height, 0.0, 1.0) * (1.0 - 0.7 * rage);
		emit += sss_col * sun_col * bk_face * (0.25 + 1.1 * toward) * (1.0 - transp) * 0.9;
	}

	// écume : une seule matière, posée dans l'eau. On calcule d'abord où il y en a (couverture
	// 0..1 : crêtes qui cassent et leur traîne, déferlement du bord, lisière, récifs, Nazaré,
	// chutes), puis sa structure : peu d'écume = filaments et réseau de bulles, beaucoup = nappe
	// pleine. Elle suit le mouvement de l'eau, se dissout en vieillissant et laisse voir l'eau
	// à travers quand elle est mince.
	float foam = 0.0;
	float foam_cov = 0.0;
	float frel = 0.5;       // relief de la mousse épaisse
	float wk_rel = 1.0;     // relief de la mousse de la trace (1 = bosse éclairée, 0 = creux)
	if (foam_on > 0.5) {
		vec2 wd = normalize(wind_dir);
		vec2 sp = vec2(dot(p, wd), dot(p, vec2(-wd.y, wd.x)));
		// motif déformé par la pente des vagues et lentement entraîné par le vent
		vec2 fw = (vec2(texture(smooth_tex, p * 0.004).r, texture(smooth_tex, p * 0.004 + 0.5).r) - 0.5) * 9.0;
		vec2 fp = p + fw + grad * 1.5 - wd * time_s * 0.35;
		// deux échelles de taches, l'une étirée dans le vent : pas de répétition visible
		vec2 fs = vec2(dot(fp, wd), dot(fp, vec2(-wd.y, wd.x)));
		vec3 fm = foam_matter(fs, p, v_dist);
		float lace = fm.x;
		frel = fm.y;
		float blob = 0.14 + 0.62 * mix(texture(foam_mat, mat2(vec2(0.84, 0.54), vec2(-0.54, 0.84)) * fs * vec2(0.017, 0.026) + 0.31).b, fm.z, 0.4);
		// veines : parois de bulles, du réseau large aux petites bulles (celles des sillages des bateaux aussi)
		float web = 0.0;
		{
			// tordu à petite échelle : des filets, pas des alvéoles toutes pareilles
			vec2 wp2 = fp + (vec2(texture(smooth_tex, p * 0.11).r, texture(smooth_tex, p * 0.11 + 0.5).r) - 0.5) * 0.5;
			web = (1.0 - smoothstep(0.0, 0.28, texture(lace_tex, wp2 * 0.16).r)) * 0.5
				+ (1.0 - smoothstep(0.0, 0.3, texture(lace_tex, wp2 * 0.41 + 0.37).r)) * 0.3
				+ (1.0 - smoothstep(0.0, 0.32, texture(lace_tex, wp2 * 1.13 + 0.71).r)) * 0.2;
		}

		// lisière du rivage : la nappe qui monte et redescend sur le sable
		float swash = (0.9 + 0.45 * sin(time_s * 0.8 + p.x * 0.05 + p.y * 0.03)) * mix(1.0, 0.55, lg.x);
		float edge = (1.0 - smoothstep(0.0, swash, thick)) * 0.85;
		// côte irrégulière : paquets d'écume et trous le long du rivage (échelles 15 m et 80 m,
		// qui dérivent lentement), au lieu d'un liseré blanc uniforme
		float sgap = texture(smooth_tex, p * 0.012 + vec2(time_s * 0.004, -time_s * 0.003)).r * 0.6
			+ texture(smooth_tex, p * 0.065 + 0.27 - vec2(time_s * 0.01, 0.0)).r * 0.4;
		float srk = mix(1.0, smoothstep(0.32, 0.62, sgap) * (0.55 + 0.45 * blob), shore_rough);
		edge *= mix(1.0, 0.35 + 0.65 * srk, shore_rough);
		// petits fonds : la mousse n'y monte qu'au passage des crêtes, puis se défait en taches
		float shoal = (1.0 - smoothstep(0.2, 1.3, depth)) * 0.45
			* (0.15 + 0.85 * smoothstep(0.03, 0.35, shore_crest)) * clamp(0.4 + 1.2 * (blob - 0.35), 0.0, 1.0);
		// pied des falaises et des rochers : le ressac écume là où le fond remonte à pic
		float steep = 0.0;
		if (depth < 9.0) {
			float dgx = water_depth(p + vec2(2.5, 0.0)) - depth;
			float dgz = water_depth(p + vec2(0.0, 2.5)) - depth;
			steep = smoothstep(0.35, 1.2, length(vec2(dgx, dgz)) / 2.5) * (1.0 - smoothstep(0.5, 9.0, depth));
		}
		float surge = 0.55 + 0.45 * sin(time_s * 1.1 + dot(p, vec2(0.07, 0.05)) + blob * 3.0);
		shoal = max(shoal, steep * surge * 0.95);
		// bande d'écume de quelques mètres le long de la côte rocheuse : terre toute proche alors
		// qu'il y a encore du fond ici (falaise ou roche à pic, pas une plage en pente douce)
		float land = 0.0;
		if (depth > 0.5 && depth < 14.0 && v_dist < 900.0) for (int q = 0; q < 6; q++) {
			float ang = float(q) * 1.0471976 + 0.3;
			vec2 o6 = vec2(cos(ang), sin(ang));
			land = max(land, 1.0 - smoothstep(-0.2, 0.3, water_depth(p + o6 * 6.0)) * 0.6
				- smoothstep(-0.2, 0.3, water_depth(p + o6 * 12.0)) * 0.4);
		}
		float rocky = land * smoothstep(0.3, 1.4, depth);
		float rband = rocky * (0.55 + 0.45 * surge) * clamp(0.45 + 1.1 * (blob - 0.3), 0.0, 1.0);
		shoal = max(shoal, rband * 0.95 * mix(1.0, 0.3 + 0.7 * srk, shore_rough));
		// traînées d'écume par vent fort (force 7 et plus) : bandes étirées sous le vent
		// (coordonnées tordues : filaments courbes de quelques dizaines de mètres, jamais rectilignes)
		float streak = 0.0;
		if (wind_ms > 12.0) {
			vec2 spw = vec2(dot(fp, wd), dot(fp, vec2(-wd.y, wd.x)));
			spw.y += (texture(smooth_tex, p * 0.012 + 0.43).r - 0.5) * 14.0;
			float st = texture(smooth_tex, spw * vec2(0.014, 0.07) + vec2(-time_s * 0.01, 0.2)).r;
			streak = smoothstep(0.62, 0.86, st) * smoothstep(0.35, 0.65, blob) * smoothstep(12.0, 19.0, wind_ms) * (0.5 + 0.25 * gust_boost);
		}
		// Nazaré : lèvre des séries et nappe qui dévale la face
		float giga_cov = giga_white;
		// récifs : chaque crête de houle déferle en passant sur le tombant, le plateau bouillonne
		float reef_cov = 0.0;
		for (int r = 0; r < 4; r++) {
			vec4 rf = reefs[r];
			if (rf.z <= 0.0) continue;
			float dr = length(p - rf.xy) / rf.z;
			float ring = smoothstep(1.75, 1.15, dr) * smoothstep(0.35, 0.85, dr);
			float plateau = smoothstep(1.05, 0.6, dr);
			float sea = clamp(sw_a / 0.6, 0.35, 1.6);
			float lip = smoothstep(0.45, 0.95, sw_s) * smoothstep(-0.15, 0.5, -sw_c);
			float wash = smoothstep(-0.6, 0.6, sw_s) * smoothstep(0.1, 0.9, -sw_c) * 0.7;
			float br = ring * max(lip, wash) * sea;
			float boil = plateau * (0.4 + 0.3 * sin(time_s * 0.7 + dr * 6.0)) * sea;
			reef_cov = max(reef_cov, clamp(max(br, boil), 0.0, 1.0));
		}
		if (reef_line_on > 0.5) {
			// chaque crête casse en arrivant sur le tombant (fond qui passe de ~8 à ~2 m), le
			// plateau reste blanc et bouillonne derrière ; rien dans les passes profondes
			vec2 ruv = (p - depth_rect.xy) / depth_rect.zw;
			vec2 rt = texture(reef_tex, ruv).rg;
			float rd = rt.r;
			if (rt.g > 0.01 && rd > -90.0 && rd < 260.0) {
				// séries : la barre s'allume par paquets qui courent le long du récif
				float sets = 0.55 + 0.45 * sin(time_s * 0.31 + p.x * 0.0045 + blob * 1.5);
				float lip = smoothstep(0.3, 0.9, sw_s) * smoothstep(-0.2, 0.5, -sw_c);
				// barre blanche sur la crête, plus large côté large quand la série arrive
				float crest = smoothstep(-58.0 - 22.0 * sets, -24.0, rd) * smoothstep(42.0, 10.0, rd);
				// rouleaux de mousse qui filent vers la côte et s'éteignent dans l'eau du récif
				float wob = (texture(smooth_tex, p * 0.01 + 0.2).r - 0.5) * 22.0;
				float ph = fract((rd + wob) / 48.0 - time_s * 0.12);
				float roll = smoothstep(0.0, 0.06, ph) * smoothstep(0.45, 0.08, ph);
				float inside = smoothstep(-6.0, 12.0, rd) * (1.0 - smoothstep(60.0, 250.0, rd));
				float churn = smoothstep(0.3, 0.7, blob) * inside * 0.35 * (1.0 - smoothstep(20.0, 140.0, rd));
				float white = crest * (0.62 + 0.38 * max(sets, lip)) + inside * roll * mix(0.95, 0.2, smoothstep(10.0, 240.0, rd)) * (0.5 + 0.5 * sets);
				white = max(white, churn) * mix(0.75, 1.0, blob);
				reef_cov = max(reef_cov, clamp(white * rt.g, 0.0, 1.0));
			}
		}
		// rochers percutés par les vagues : liseré d'écume permanent au pied (selon la taille
		// des vagues), et à chaque crête une nappe blanche qui jaillit du rocher, s'ouvre vers
		// l'extérieur puis se dissout en dentelle
		float rock_cov = 0.0;
		float rock_core = 0.0;
		if (rk_box.w > 0.5 && length(p - rk_box.xy) < rk_box.z && v_dist < 600.0) {
			for (int r = 0; r < 24; r++) {
				if (float(r) >= rk_box.w) break;
				vec4 ra = rk_a[r];
				vec2 dv = p - ra.xy;
				float dd = length(dv) - ra.z;
				if (dd > 26.0) continue;
				float age = time_s - rk_t[r];
				// contour déformé : jamais un cercle parfait
				float wob = (texture(smooth_tex, p * 0.09 + ra.xy * 0.013).r - 0.5) * (1.5 + 0.12 * ra.z);
				float dw = dd + wob;
				float rim = (1.0 - smoothstep(0.2, 0.3 + 1.7 * ra.w, dw)) * smoothstep(0.0, 0.25, ra.w) * (0.45 + 0.35 * blob);
				float hit = 0.0;
				float core = 0.0;
				if (age >= 0.0 && age < 14.0) {
					// taille proportionnelle à la vague (ra.w), sans plancher
					float rad = ra.w * (0.8 + 3.8 * (1.0 - exp(-age * 0.7)) + age * 0.25);
					float fade = exp(-age * 0.26);
					hit = (1.0 - smoothstep(rad * 0.75, rad + 0.2 + 1.1 * ra.w, dw)) * fade * clamp(ra.w, 0.0, 1.2)
						* clamp(0.35 + 1.1 * (blob - 0.25) + 0.6 * exp(-age * 0.8), 0.0, 1.0);
					core = (1.0 - smoothstep(rad * 0.45, rad * 0.9, dw)) * exp(-age * 0.9) * clamp(ra.w * 1.3, 0.0, 1.0);
				}
				rock_cov = max(rock_cov, max(rim, hit));
				rock_core = max(rock_core, core);
			}
		}
		// chutes du rider : tache d'écume qui s'ouvre puis se dissout dans la mer
		float splash_cov = 0.0;
		for (int k = 0; k < 2; k++) {
			vec4 sp4 = splashes[k];
			float age = time_s - sp4.z;
			if (sp4.w <= 0.0 || age < 0.0 || age > 7.0) continue;
			float rad = mix(1.2, 2.8, sp4.w) * (0.45 + 0.55 * (1.0 - exp(-age * 1.6))) + age * 0.25;
			float r = length(p - sp4.xy) / rad;
			float disk = 1.0 - smoothstep(0.55, 1.05, r + (blob - 0.5) * 0.5);
			splash_cov = max(splash_cov, disk * exp(-age * 0.55) * (0.55 + 0.45 * sp4.w));
		}
		if (ring_near(p)) splash_cov = max(splash_cov, ring_foam(p, blob));
		foam_cov = max(max(surf_cov * shore_on, max(edge, shoal)), max(max(max(giga_cov, reef_cov), rock_cov), splash_cov));
		// ces densités ont été réglées pour une dentelle qui ne blanchissait qu'au-delà d'un tiers ; les moutons, eux,
		// donnent directement la part d'eau couverte
		// taches irrégulières d'avant : elles trouent la zone et étirent les veines en filets, jamais un filet de pêche
		float vb = texture(foam_tex, fp * 0.045).r * 0.6 + texture(foam_tex, fs * vec2(0.019, 0.033) + 0.31).r * 0.4;
		float vr = texture(smooth_tex, fs * vec2(0.055, 0.12) + 0.43).r;
		float vz = smoothstep(0.34, 0.66, vr * 0.6 + vb * 0.4);
		float vein_cov = max(foam_cov, wc_halo * VEIN_K * (0.42 + 0.5 * vz) * mix(1.0, 0.65, smoothstep(40.0, 160.0, v_dist)));
		foam_cov = max(smoothstep(0.3, 1.25, foam_cov), wc_cov);
		foam_cov = max(foam_cov, rg_cov * 0.8);
#ifdef VAGUE_SURF
		float vs_cr = 0.0;
		{
			float w1 = tsm(vec2(vs_l.w * 0.06 + vs_l.z * 0.37, vs_l.x * 0.03), 0.06, fwp);
			float w2 = tsm(vec2(vs_l.w * 0.31, vs_l.x * 0.045 + time_s * 0.06), 0.31, fwp);
			float q = vs_l.y;
			// nappe laissée derrière la vague cassée, qui s'ouvre en dentelle
			float age = max(-vs_l.x, 0.0) / 30.0;
			float back = smoothstep(VS_LAND - 2.0, VS_LAND + 8.0, q) * smoothstep(3.0, -2.0, vs_l.x) * exp(-age * 1.6) * (1.0 - smoothstep(110.0, 190.0, q));
			// mousse de la vague d'avant, aspirée en filets sur la face
			float fil = vs_fc * smoothstep(0.50, 0.70, w2) * smoothstep(-16.0, 2.0, q) * 0.55;
			// pied de la lèvre et du bouillon : l'eau battue s'étale devant
			float pied = smoothstep(VS_LAND - 3.0, VS_LAND + 3.0, q) * smoothstep(9.0 + 4.0 * w1, 4.5, vs_l.x) * step(0.0, vs_l.x);
			foam_cov = max(foam_cov, max(back * (0.55 + 0.7 * (w1 - 0.3)), max(fil, pied * 0.85)) * smoothstep(0.1, 0.6, vsA) * (1.0 - vs_lv));
			// crête qui fume
			vs_cr = smoothstep(-14.0, -2.0, q) * exp(-pow((vs_l.x + 0.25) / 0.45, 2.0)) * smoothstep(0.42, 0.66, w2 * 0.5 + w1 * 0.3 + 0.25 * smoothstep(-8.0, 2.0, q));
		}
#endif
		foam_cov = clamp(foam_cov + streak * 0.85 * (1.0 - foam_cov), 0.0, 1.0);
		vein_cov = clamp(vein_cov + streak * 0.85 * (1.0 - vein_cov), 0.0, 1.0);
		// tempête : mer blanchie partout, nappes et traînées d'écume de tailles variées
		if (storm > 0.0) {
			float sfoam = storm * (0.08 + 0.32 * smoothstep(0.38, 0.78, blob)) * (0.7 + 0.6 * texture(smooth_tex, fp * 0.011 + 0.63).r);
			if (rage > 0.0) {
				// longues traînées d'écume couchées dans le vent, qui montent et descendent les lames
				float lz = (texture(smooth_tex, p * 0.006 + 0.17).r - 0.5) * 22.0;
				float ls = texture(smooth_tex, vec2(fs.x * 0.0045, (fs.y + lz) * 0.052)).r * 0.65 + texture(smooth_tex, vec2(fs.x * 0.011, (fs.y + lz) * 0.17) + 0.4).r * 0.35;
				sfoam = mix(sfoam, sfoam * 0.3 + 0.42 * smoothstep(0.52, 0.72, ls), rage);
			}
			vein_cov = clamp(vein_cov + sfoam * (1.0 - vein_cov), 0.0, 1.0);
			sfoam *= 0.72;   // la matière garde exactement cette part de blanc : remi trouve vite la tempête trop blanche
			foam_cov = clamp(foam_cov + sfoam * (1.0 - foam_cov), 0.0, 1.0);
		}
		// structure : plus la couverture baisse, plus il ne reste que les parois des bulles
		float thr = 1.0 - foam_cov;
		// la matière garde la part foam_cov de mousse ; au loin elle se fond dans sa moyenne
		float fsoft = mix(0.12, 0.5, smoothstep(0.02, 0.35, px_m));
		foam = smoothstep(thr - fsoft, thr + fsoft + 0.1, lace) * smoothstep(0.0, 0.12, foam_cov);
		foam *= 0.42 + 0.55 * foam_cov;
		// hybride (remi, 1er janv.) : veines d'avant, mais serrées autour de ce qui casse ; la mousse pleine ne
		// prend le dessus qu'au coeur
		float vl = clamp(vb * 0.5 + web * 0.6, 0.0, 1.0);
		float va = clamp(fwidth(vl) * 1.5, 0.02, 0.3);
		float vth = 1.0 - vein_cov;
		float veins = smoothstep(vth - 0.2 - va, vth + 0.3 + va, vl) * smoothstep(0.0, 0.35, vein_cov) * (0.45 + 0.5 * vein_cov);
		foam = max(veins, foam * smoothstep(0.45, 0.85, foam_cov + 0.5 * (vl - 0.4)));
		// moutons : tête blanche pleine sur la crête (bords mangés par la dentelle), la traîne
		// derrière reste en dentelle
		foam = max(foam, smoothstep(0.42, 0.85, wc_core * (0.3 + 0.55 * lace + 0.6 * vl)) * 0.95);
		// voile laiteux sous la mousse : l'eau blanchit avant que les bulles n'apparaissent
		foam = max(foam, foam_cov * foam_cov * 0.2 * (0.5 + blob));
		// sillage : traînée blanche franche (pas seulement les parois de bulles), texturée par la dentelle
		// seuil franc sur la dentelle : taches d'eau blanche nettes et trouées, pas une bande laiteuse
		// 23 déc. (réf. photo aérienne de remi) : par vent fort le sillage est plus dense et plus large (+35 % à 35 nds)
		float wl = clamp(wk.y * (1.0 + 0.35 * wd_k), 0.0, 1.0);
		if (wl > 0.004) {
			// matière de la mousse : deux échelles et deux angles qui se relaient par plaques :
			// rien ne se répète vu de haut (1er janv., remi)
			vec2 wq = pw;
			const mat2 WR = mat2(vec2(0.84, 0.54), vec2(-0.54, 0.84));
			float wm = smoothstep(0.35, 0.65, texture(smooth_tex, pw * 0.083 + 0.57).r);
			float wnear = 1.0 - smoothstep(18.0, 42.0, v_dist);
			vec2 sl = normalize(sun_dir.xz + vec2(1e-4));
			if (wnear > 0.0) {
				// épaisseur : la mousse monte jusqu'à 5 cm ; on lit la bosse que l'oeil touche vraiment (parallaxe)
				float h0 = texture(foam_mat, wq * 0.17).r * wl;
				wq += view_w.xz / max(view_w.y, 0.3) * 0.05 * h0 * wnear;
			}
			vec3 wa = texture(foam_mat, wq * 0.17).rgb;
			vec3 wb2 = texture(foam_mat, WR * wq * 0.43 + 0.37).rgb;
			float wmat = mix(wa.r * 0.7 + wb2.r * 0.3, wb2.r * 0.75 + wa.r * 0.25, wm);
			// la matière garde exactement la part demandée : on la pousse pour une nappe pleine, percée de trous
			float wth = pow(1.0 - wl, 1.9);
			float wfoam = smoothstep(wth - 0.2, wth + 0.16, wmat) * smoothstep(0.02, 0.25, wl);
			float wthick = smoothstep(wth - 0.2, wth + 0.85, wmat);   // bords minces, coeur bombé
			wk_rel = mix(0.12, 0.92, wthick) * (0.72 + 0.28 * mix(wa.g, wb2.g, 0.6));
			if (wnear > 0.0) {
				// côté soleil clair, côté ombre bleuté : même matière relue un peu plus loin vers le soleil
				float wsh = mix(texture(foam_mat, (wq + sl * 0.1) * 0.17).r * 0.7 + wb2.r * 0.3,
					texture(foam_mat, WR * (wq + sl * 0.055) * 0.43 + 0.37).r * 0.75 + wa.r * 0.25, wm);
				wk_rel += clamp(wmat - wsh, -0.5, 0.5) * 1.5 * wnear;
			}
			foam = max(foam, max(wfoam * 0.97, wl * wl * 0.45));
		}
		// micro-mousse : petites bulles blanches éparses autour de la planche et du rider,
		// plus nombreuses à l'arrière et avec la vitesse
		if (br2 < 49.0) {
			vec2 ax = board_fx.zw;
			vec2 bl = vec2(dot(bdl, ax), dot(bdl, vec2(-ax.y, ax.x)));
			float bk = max(-bl.x, 0.0);
			float ell = length(vec2(bl.x / (1.5 + bk * 0.5), bl.y / (0.7 + bk * 0.1)));
			float zone_m = 1.0 - smoothstep(0.5, 1.6, ell);
			float spd = clamp(board_spd / 8.0, 0.2, 1.0);
			vec2 mp = p + ax * time_s * 0.05;
			float b1 = 1.0 - smoothstep(0.0, 0.1, texture(lace_tex, mp * 2.3 + 0.13).r);
			float b2 = 1.0 - smoothstep(0.0, 0.14, texture(lace_tex, mp * 4.1 + 0.57).r);
			float patchy = smoothstep(0.35, 0.7, texture(smooth_tex, mp * 0.7 + 0.29).r);
			float micro = zone_m * spd * max(b1 * 0.9, b2 * 0.6) * mix(0.3, 1.0, patchy);
			foam = max(foam, micro * 0.85);
			// 16 déc. : remous de l'aileron, filet d'eau battue étroit derrière le tableau,
			// qui s'élargit et se dissout sur 3 à 4 m (lu dans le sillage, plus dense que lui)
			float fb = max(-bl.x - 0.9, 0.0);
			float fw = 0.07 + 0.11 * fb;
			float fin_s = (1.0 - smoothstep(fw * 0.5, fw, abs(bl.y))) * smoothstep(0.0, 0.3, fb) * exp(-fb * 0.42);
			float fin_t = 0.55 + 0.45 * texture(lace_tex, vec2(bl.x * 1.7 + time_s * 0.4, bl.y * 6.0)).r;
			foam = max(foam, fin_s * fin_t * clamp(board_spd / 6.0, 0.0, 1.0) * 0.8);
		}
		// au loin le détail se perd : densité moyenne, encore modulée par les grandes taches
		foam = mix(foam, foam_cov * (0.22 + 0.4 * blob), smoothstep(220.0, 1100.0, v_dist));
		// ferries et zodiacs : eau blanche pleine sur les crêtes, déchirée en paquets et en dentelle dès que la densité baisse
		if (bwk.w > 0.01) {
			float b1 = texture(smooth_tex, pw * 0.23 + 0.19).r;
			// coordonnées tournées et brouillées : sans ça, les bruits répétés dessinent un pavage vu de haut
			vec2 bp = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * pw + (b1 - 0.5) * 3.0;
			float bnear = 1.0 - smoothstep(18.0, 80.0, v_dist);
			float b2 = mix(0.5, texture(smooth_tex, bp * 0.61 + vec2(0.0, time_s * 0.03)).r, 1.0 - smoothstep(60.0, 160.0, v_dist)) * 0.6
				+ mix(0.5, texture(smooth_tex, bp * 2.3 + 0.4).r, bnear) * 0.4;
			float bw = bwk.w * (0.5 + 1.0 * mix(0.5, b1, 0.8)) + (b2 - 0.5) * 0.6;
			float tex = mix(0.55 + (b2 - 0.5) * 0.6, web * 0.45 + b2 * 0.7, bnear);
			float bth = 1.0 - clamp(bw, 0.0, 1.0);
			float bfoam = smoothstep(bth - 0.15, bth + 0.35, tex) * smoothstep(0.03, 0.3, bw);
			// creux bleutés entre les paquets de bulles, même dans le blanc plein
			foam = max(foam, bfoam * mix(1.0, 0.62 + 0.5 * tex, bnear) * 0.97);
			// bulles sous la surface : l'eau reste laiteuse et bleutée entre les trous de la dentelle
			water = mix(water, foam_col * vec3(0.15, 0.33, 0.35), 0.38 * smoothstep(0.12, 0.7, bwk.w));
		}
		// traînées des IA : restent blanches de loin (la moyenne ci-dessus les rendait grises)
		foam = max(foam, clamp(ai_far, 0.0, 1.0) * 0.85);
		// barre du récif (Hookoka) : blanc franc même de loin, la dentelle seule y paraît grise
		foam = max(foam, reef_line_on * mix(0.8, 1.0, smoothstep(0.25, 0.7, blob)) * smoothstep(0.3, 0.7, reef_cov));
		// vagues de bord qui cassent : eau blanche franche (bords mangés par la dentelle de près),
		// visible de loin comme une vraie ligne de déferlement
		foam = max(foam, 0.97 * smoothstep(0.25, 0.7, rock_core * (0.7 + 0.6 * lace)));
		float sfar = smoothstep(150.0, 600.0, v_dist);
		float scut = mix(1.0, srk * mix(0.8 + 0.4 * lace, 1.0, sfar), shore_rough);
		// 22 déc. : de près, le plateau blanc plein cède la place à la mousse chaotique (bk_foam) ;
		// de loin (> 180 m) on garde la ligne blanche franche d'avant, lisible comme un déferlement
		float bk_near = 1.0 - smoothstep(180.0, 420.0, v_dist);
		foam = max(foam, shore_on * foam_on * 0.96 * smoothstep(0.3, 0.75, surf_core * scut * mix(0.75 + 0.5 * lace, mix(1.0, 0.5 + 0.7 * blob, shore_rough), sfar)) * mix(1.0, 0.3, bk_near));
		foam = max(foam, shore_on * foam_on * 0.97 * smoothstep(0.1, 0.5, bk_foam) * bk_near);
		if (rg_core > 0.01) {
			// eau blanche des lames : bouillon troué et déchiré sur les bords, avec ses bosses éclairées
			// (foam_tex a des volutes : agrandie ici, elle donnait du marbre ; on prend le relief de la mousse et le bruit doux)
			vec2 sdf = normalize(sun_dir.xz + vec2(1e-4)) * 0.35;
			float fi = texture(smooth_tex, fp * 0.31).r * 0.45 + texture(foam_mat, p * 0.33).g * 0.35 + texture(foam_mat, p * 0.97 + 0.3).g * 0.2;
			float fi2 = texture(smooth_tex, (fp + sdf) * 0.31).r * 0.45 + texture(foam_mat, (p + sdf) * 0.33).g * 0.35 + texture(foam_mat, (p + sdf * 0.4) * 0.97 + 0.3).g * 0.2;
			float far_r = smoothstep(90.0, 380.0, v_dist);
			float det = mix(lace * 0.45 + fi * 0.6, 0.55, far_r);
			foam = max(foam, 0.97 * smoothstep(0.0, 0.38, rg_core * 1.42 - (1.0 - det) * 1.05));
			rg_lum *= mix(clamp(0.88 + 1.1 * (fi2 - fi) + 0.55 * (fi - 0.5), 0.5, 1.12), 0.9, far_r);
		}
#ifdef VAGUE_SURF
		{
			float fi = texture(foam_tex, fp * 0.19).r * 0.6 + texture(foam_tex, fp * 0.53 + 0.3).r * 0.4;
			float det = lace * 0.45 + fi * 0.6;
			foam = max(foam, 0.97 * smoothstep(0.0, 0.4, smoothstep(0.02, 0.3, vs_bo) * 2.0 - (1.0 - det) * 0.95));
			foam = max(foam, vs_cr * 0.9 * (1.0 - vs_lv));
			// sommet du bouillon : jamais d'eau nue entre la lèvre et la mousse
			foam = max(foam, 0.95 * vs_top);
			// lèvre : vitreuse à la racine, blanche au bout et de plus en plus en tombant
			float u = 1.0 - abs(v_lp.x * 2.0 - 1.0);
			float lx = vs_l.w + 2.6 * tsm(vec2(vs_l.w * 0.07, vs_l.z * 0.31), 0.07, 1.0);      // filets inégaux : ni peigne ni rideau
			float ls = tsm(vec2(lx * 0.55, v_lp.x * 0.30), 0.55, fwp) * 0.45 + tsm(vec2(lx * 1.9, v_lp.x * 0.8 + 0.4), 1.9, fwp) * 0.35
				+ tsm(vec2(lx * 5.3, v_lp.x * 2.3 + 0.7), 5.3, fwp) * 0.2;
			float lw = smoothstep(0.55, 1.0, u + (ls - 0.5) * 0.9 + 0.35 * smoothstep(2.0, VS_LAND, v_lp.y));
			lw = max(lw, smoothstep(VS_LAND - 3.0, VS_LAND + 2.0, v_lp.y));      // elle finit blanche, dans le bouillon
			foam = mix(foam, lw * 0.96, vs_lv);
		}
#endif
		foam *= clamp(1.0 - v_dist / 2500.0, 0.0, 1.0);
	}

	// sous la pluie et le ciel bouché, l'écume est grise, pas éclatante
	// l'écume éteint les petites rides : sa surface ne suit plus que les vagues
	n = normalize(mix(n, n_waves, foam * mix(0.75, 0.3, clamp(wk.y * 2.0, 0.0, 1.0))));   // la trace garde ses bosses
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.35 * smoothstep(0.1, 0.6, rg_core)));   // le bouillon diffuse la lumière
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Reflets nets (rayons dans l'écran) : voile, rider, falaises, phare se reflètent dans l'eau,
	// très nettement par mer calme, brouillés puis absents quand le vent hache la surface.
	float calm = 1.0 - smoothstep(4.0, 12.0, wind_ms * mix(0.85, 1.2, gust));
	vec3 ssr_col = vec3(0.0);
	float ssr_hit = 0.0;
	// perf : reflets nets seulement à moins de 300 m, 16 pas de marche au lieu de 24
	// vent établi (calm = 0, dès ~20 nds) : la surface hachée ne renvoie plus d'image nette, chaque
	// facette ne ramenait qu'un pixel isolé du rider -> nuage de points clairs autour de lui
	if (ssr_on > 0.5 && refr_on > 0.5 && v_dist < ssr_dist && calm > 0.0) {
		vec3 vv = normalize(VERTEX);
		vec3 rv = reflect(vv, NORMAL);
		{
			float stp = 0.25 + v_dist * 0.004;
			vec3 rp = VERTEX;
			for (int k = 0; k < 16; k++) {
				rp += rv * stp;
				stp *= 1.28;
				vec4 cl = PROJECTION_MATRIX * vec4(rp, 1.0);
				if (cl.w <= 0.0) break;
				vec2 ruv = cl.xy / cl.w * 0.5 + 0.5;
				if (ruv.x < 0.0 || ruv.x > 1.0 || ruv.y < 0.0 || ruv.y > 1.0) break;
				float sd = texture(depth_buf, ruv).r;
				vec4 sv2 = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, sd, 1.0);
				float scene_z = sv2.z / sv2.w;
				float dz = scene_z - rp.z;   // > 0 : le rayon est passé derrière un objet
				if (dz > 0.0 && dz < stp * 2.5 + 0.3 && sd < 0.9999 && sd > 0.0001) {
					// contour d'un objet (saut de profondeur) : le reflet y ramènerait un pixel isolé, pas une image
					vec4 svf = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, max(depth_far(ruv), 1e-6), 1.0);
					if (scene_z - svf.z / svf.w > 0.3 - scene_z * 0.05) break;
					vec2 edge2 = smoothstep(vec2(0.0), vec2(0.08), ruv) * smoothstep(vec2(0.0), vec2(0.08), 1.0 - ruv);
					ssr_col = min(textureLod(screen_tex, ruv, 0.0).rgb, vec3(1.0));   // un reflet ne dépasse pas le blanc
					ssr_hit = edge2.x * edge2.y * (1.0 - float(k) / 16.0);
					break;
				}
			}
		}
	}
	float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(-normalize(VERTEX), NORMAL), 0.0, 1.0), 5.0);
	ssr_hit *= mix(0.35, 1.0, calm) * smoothstep(0.0, 0.2, calm) * (1.0 - foam) * (1.0 - smoothstep(ssr_dist * 0.75, ssr_dist, v_dist));
	emit += ssr_col * fres * ssr_hit * 0.9;

	// Reflet de la voile et du rider : le rayon réfléchi par la surface touche-t-il le
	// triangle de la voile ou le corps (capsule) ? Géométrie analytique, aucune lecture
	// d'écran : la voile (transparente, dessinée après la mer) se reflète quand même. Les
	// rides inclinent le rayon -> traînée colorée étirée et ondulée sous la voile.
	float rig_hit = 0.0;
	if (rf_on > 0.5 && v_dist < 80.0 && length(p - rf_tri[0].xz) < 55.0) {
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		// dès que le vent ride l'eau, chaque facette renvoie un autre morceau de la voile : l'œil ne voit plus
		// l'image, seulement une teinte fondue et pâle. Image nette par mer d'huile seulement.
		float rh = smoothstep(2.5, 10.0, wind_ms * mix(0.85, 1.2, gust));
		vec3 nr = normalize(mix(n_waves, n, mix(0.6, 0.3, rh)));
		vec3 rd = reflect(-view_w, nr);
		if (rd.y > 0.0) {
			vec3 rig_col = vec3(0.0);
			float best_t = 1e9;
			vec3 e1 = rf_tri[2] - rf_tri[0];
			vec3 e2 = rf_tri[1] - rf_tri[0];
			vec3 pn = cross(e1, e2);
			float den = dot(rd, pn);
			if (abs(den) > 1e-5) {
				float t = dot(rf_tri[0] - wp, pn) / den;
				if (t > 0.0 && t < 90.0) {
					vec3 d = wp + rd * t - rf_tri[0];
					float d11 = dot(e1, e1), d12 = dot(e1, e2), d22 = dot(e2, e2);
					float b1 = dot(d, e1), b2 = dot(d, e2);
					float det = max(d11 * d22 - d12 * d12, 1e-5);
					float u = (d22 * b1 - d12 * b2) / det;
					float v = (d11 * b2 - d12 * b1) / det;
					// triangle + rondeur de chute (roach) ; bords fondus
					float eb = 0.3 * rh;
					float inside = smoothstep(-0.03 - eb, 0.01 + eb, u) * smoothstep(-0.01 - eb, 0.02 + eb, v) * (1.0 - smoothstep(1.02 - eb, 1.1 + eb, u + v));
					if (inside > 0.0) {
						float tu = clamp(u / max(1.0 - v, 0.06), 0.0, 1.0);
						// rf_tex n'a pas de mipmaps : moyenne de neuf lectures, d'autant plus écartées que l'eau est ridée
						vec2 tuv = vec2(tu, 1.0 - clamp(v, 0.0, 1.0));
						vec2 tst = mix(vec2(0.012, 0.006), vec2(0.3, 0.16), rh);
						vec4 tc = vec4(0.0);
						for (int q = 0; q < 9; q++) {
							tc += textureLod(rf_tex, clamp(tuv + vec2(float(q % 3) - 1.0, float(q / 3) - 1.0) * tst, 0.02, 0.98), 0.0);
						}
						tc /= 9.0;
						tc.rgb = mix(tc.rgb, vec3(dot(tc.rgb, vec3(0.299, 0.587, 0.114))), 0.55 * rh);
						// fenêtres de monofilm : on y voit le ciel derrière
						rig_col = mix(rf_lit * 0.55 + vec3(0.05, 0.07, 0.09), tc.rgb * rf_lit, tc.a);
						rig_hit = inside;
						best_t = t;
					}
				}
			}
			// corps : capsule pieds -> tête (combinaison sombre)
			vec3 ba = rf_head - rf_feet;
			vec3 oa = wp - rf_feet;
			float bb = dot(ba, ba), bd = dot(ba, rd), bo = dot(ba, oa);
			float dd = bb - bd * bd;
			if (dd > 1e-5) {
				float tc2 = (bb * dot(rd, oa) - bd * bo) / dd;   // paramètre sur le rayon
				float sc = clamp((bo + tc2 * bd) / bb, 0.0, 1.0);
				vec3 cp = rf_feet + ba * sc;
				float tr = max(dot(cp - wp, rd), 0.0);
				float dist = length(wp + rd * tr - cp);
				float body = 1.0 - smoothstep(0.17, 0.26, dist);
				if (body > 0.0 && tr < best_t) {
					rig_col = mix(rig_col, rf_body_col * rf_lit, body);
					rig_hit = max(rig_hit, body);
				}
			}
			// pas de reflet net dans l'écume ; s'efface au loin
			rig_hit *= (1.0 - foam) * (1.0 - smoothstep(45.0, 80.0, v_dist));
			// l'eau réfléchit peu à la verticale, beaucoup en rasant : on garde un minimum
			// pour que la traînée reste lisible quand la caméra est un peu haute
			rig_hit *= mix(1.0, 0.45, rh);
			emit += rig_col * max(fres, mix(0.12, 0.05, rh)) * rig_hit;
		}
	}

	// Pointes des vaguelettes : les facettes inclinées vers le soleil accrochent une lumière
	// chaude (traînée du soleil morcelée), plus large et plus douce que le reflet spéculaire
	// très net (qui scintillait au pixel près au premier plan).
	float rel = relief_ombre(vec3(p.x, v_height, p.y)) * sun_k;   // ombre des falaises, des îles et des arbres
	if (sun_k > 0.01) {
		vec3 sdn = normalize(sun_dir);
		vec3 rr = reflect(-view_w, n);
		float sa = max(dot(rr, sdn), 0.0);
		float tip = smoothstep(0.03, 0.22, 1.0 - n.y);
		// 19 déc. : image plate, pas de reflet du soleil. Trois lobes : halo large (la « traînée »
		// du soleil sur la mer, qui s'étire vers l'observateur), lobe moyen, et éclats fins sur les
		// facettes (scintillement). Visible dès 1,5 m, plus fort vers l'horizon et soleil bas.
		float low_sun = 1.0 - smoothstep(0.25, 0.85, sdn.y);            // soleil bas : traînée plus large et plus forte
		// 22 déc. (remi : l'eau scintille) : chaque lobe est élargi par l'empreinte du pixel dans l'espace
		// du reflet (largeur^2 = 2/s + fw^2) et son pic baisse d'autant (énergie conservée) : un éclat
		// plus fin que le pixel devient une lueur douce au lieu de crépiter d'une image à l'autre.
		vec3 fr = fwidth(rr);
		float fw2 = dot(fr, fr) * 0.5;
		float s_g = mix(14.0, 6.0, low_sun);
		float s_60 = 1.0 / (1.0 / 60.0 + fw2);
		float s_300 = 1.0 / (1.0 / 300.0 + fw2);
		float s_900 = 1.0 / (1.0 / 900.0 + fw2);
		float glare = pow(sa, s_g) * (0.10 + 0.22 * low_sun);
		float lobe = glare + pow(sa, s_60) * 0.55 * (s_60 / 60.0) + pow(sa, s_300) * 1.8 * (s_300 / 300.0);
		// éclats : seulement où la facette est franchement inclinée, brisés par le bruit de la mer
		float sp_k = pow(sa, s_900) * 5.0 * (s_900 / 900.0) * (0.3 + 0.7 * tip);
		float far_k = smoothstep(1.5, 9.0, v_dist) * (1.0 - smoothstep(500.0, 1800.0, v_dist));
		// 22 déc. (flashs face au soleil) : somme plafonnée (reste sous le seuil du glow HDR, 1,35),
		// sinon chaque éclat isolé déclenchait un bloom qui clignotait
		float sun_sum = min(lobe * mix(0.35, 1.0, tip) + sp_k * smoothstep(8.0, 30.0, v_dist), 2.2);
		emit += sun_col * sun_sum * far_k * sun_k * (1.0 - foam) * 0.5 * (1.0 - 0.7 * storm) * (1.0 - rage) * (1.0 - 0.95 * rel);
	}
	// ombre des nuages : carte rendue par cloud_shadow.gd (même champ que le ciel), lue par
	// cloud_shadow.gdshaderinc ; cl_cover > 0 = ombres actives (réglage cloud_shadows)
	float cshadow = 0.0;
	if (cl_cover > 0.01 && v_dist < 1600.0) {
		cshadow = cloud_shadow(p) * sun_k;
	}
	float csun = 1.0 - 0.6 * cshadow;
	emit *= mix(1.0, csun, 0.7);
	// écume mince : on voit l'eau turquoise à travers ; épaisse : blanc mat
	vec3 fcol = foam_col * mix(1.0, 0.72, rain);
	// tempête : écume blanc cassé, légèrement bleutée par le ciel (jamais blanc pur)
	fcol *= mix(vec3(1.0), vec3(0.9, 0.93, 0.97), storm);
	// 16 déc. : texture d'écume à bulles dans la couleur (parois claires, creux plus sombres), à
	// deux échelles, estompée au loin ; pas sur le sillage du joueur (rendu gardé tel quel)
	if (fx_on > 0.5 && v_dist < 120.0) {
		// bouillon : bosses claires, creux bleutés, surtout dans la mousse épaisse
		float bk = (1.0 - smoothstep(30.0, 120.0, v_dist)) * (1.0 - clamp(wk.y, 0.0, 1.0));
		fcol *= mix(vec3(1.0), mix(vec3(0.52, 0.63, 0.68), vec3(1.08), smoothstep(0.1, 0.8, frel)), bk);
	}
	// 22 déc. (remi : le contour de la planche est moche) : plus de liseré, d'ombre ni de bourrelet
	// dessinant la forme de la carène sur l'eau ; la planche est seulement entourée du sillage et des embruns.
	// 22 déc. : relief de la mousse de déferlement (sommets de bulles clairs, parois et creux gris-bleu)
	fcol *= mix(1.0, mix(0.8, 1.05, smoothstep(0.1, 0.85, bk_sh)), step(0.01, bk_foam));
	if (rg_core > 0.01) {
		// le ciel bouché éclaire à plat : on rend les bosses par leur tournure vers le ciel et vers la lumière
		vec2 ls = normalize(sun_dir.xz + vec2(1e-4));
		float tilt = dot(-rg_g, ls) / sqrt(1.0 + dot(rg_g, rg_g));
		float rel_l = rg_lum * clamp(1.0 + 0.22 * tilt - 0.05 * min(length(rg_g), 2.0), 0.6, 1.2);
		fcol *= mix(vec3(1.0), mix(vec3(0.78, 0.86, 0.90), vec3(1.0), smoothstep(0.35, 0.9, rel_l)) * rel_l, smoothstep(0.1, 0.6, rg_core));
	}
	fcol *= mix(vec3(1.0), mix(vec3(0.38, 0.48, 0.54), vec3(1.02, 1.0, 0.98), clamp(wk_rel, 0.0, 1.1)), smoothstep(0.02, 0.3, wk.y));
	water *= 1.0 - 0.55 * rg_toe;
#ifdef VAGUE_SURF
	fcol *= mix(1.0, vs_blum, smoothstep(0.02, 0.3, vs_bo) * (1.0 - vs_lv) * (1.0 - vs_top * (1.0 - smoothstep(0.3, 0.9, vs_bo))));
	// sous la lèvre : creux à l'ombre
	float vs_cave = smoothstep(0.5, VS_LAND * 0.7, vs_l.y) * (1.0 - smoothstep(VS_LAND + 1.0, VS_LAND + 7.0, vs_l.y)) * smoothstep(-0.2, 0.3, vs_l.x) * (1.0 - smoothstep(2.5, 5.0, vs_l.x));
	vs_cave = mix(vs_cave, 0.45 * step(v_lp.x, 0.5) * smoothstep(1.5, 6.0, vs_l.y), vs_lv);
	vs_cave *= 1.0 - vs_top * (1.0 - vs_lv) * smoothstep(1.2, 0.3, vs_l.x);
	water *= 1.0 - 0.5 * vs_cave;
	// bouillon et lèvre blanche : de l'air et de l'eau, le soleil les traverse (sans ça, à contre-jour, on voit un rocher enneigé)
	float vs_mo = max(max(smoothstep(0.02, 0.3, vs_bo), vs_lv), vs_top) * foam;
	emit += fcol * sun_col * sun_k * vs_mo * (0.05 + 0.22 * vs_cj);
	emit *= 1.0 - 0.35 * vs_cave;
#endif
	vec3 thin = mix(water * 1.8 + sss_col * 0.6, fcol, 0.55);
	vec3 foam_c = mix(thin, fcol, smoothstep(0.35, 0.9, foam));
	// les traits de vent : à peine plus clairs (reflet du ciel plus net)
	water *= 1.0 + 0.05 * slick;
	ALBEDO = mix(water * (1.0 - transp * mix(0.85, 0.97, lg.x)), foam_c, foam * 0.88);
	ALBEDO *= mix(1.0, csun, 0.8);
	// au fond d'un creux de tempête, les murs d'eau cachent une partie du ciel
	AO = mix(1.0, mix(0.45, 1.0, smoothstep(-5.5, 2.5, v_height)), rage);
	// ombre portée : l'eau, l'écume et la lumière qui traverse les vagues s'assombrissent,
	// le reflet du soleil disparaît ; celui du ciel baisse aussi, sinon il noie l'ombre vue de côté (remi, 26 déc.)
	float rshad = max(sea_shadow(v_world, v_height), max(boat_shadow(p) * 0.6, rel * 0.45));
	ALBEDO *= 1.0 - 0.62 * rshad;
	emit *= 1.0 - 0.5 * rshad;
	// ligne de course : bande de tirets arrondis avec halo doux (rouge/bleu), ou damier à l'arrivée
	// (rl_par.w = 1) ; elle devient continue au loin pour ne pas crépiter. Avant le départ,
	// hachures légères côté parcours (zone interdite) qui s'estompent au loin.
	float rl_mask = 0.0;
	vec3 rl_tint = rl_col;
	float rl_lum = 1.1;
	if (rl_par.y > 0.0) {
		vec2 rd = rl_geo.zw;
		vec2 rn = vec2(rd.y, -rd.x);   // côté parcours
		vec2 q = p - rl_geo.xy;
		float ru = dot(q, rd);
		float rv = dot(q, rn);
		float aa = max(fwidth(ru), 0.02);
		float inside = 1.0 - smoothstep(rl_par.x - aa, rl_par.x + aa, abs(ru));
		// fondu doux aux deux bouts : la bande s'éteint juste avant les bouées
		inside *= smoothstep(0.0, 2.5, rl_par.x - abs(ru) + 1.0);
		float far_k = smoothstep(70.0, 170.0, v_dist);
		float rl = 0.0;
		float rw = max(0.55, v_dist * 0.009);
		if (rl_par.w > 0.5) {
			// arrivée : deux rangées de carrés blancs et bleu nuit
			float sq = 1.0;   // carrés fixes : plus de damier qui grossit et glisse avec la distance
			float rows = 2.0;
			float half_w = sq * rows * 0.5;
			vec2 cq = vec2(ru / sq, rv / sq + rows * 0.5);
			float inband = (1.0 - smoothstep(half_w - aa, half_w + aa, abs(rv)));
			float chk = mod(floor(cq.x) + floor(cq.y), 2.0);
			vec3 ck = mix(vec3(0.03, 0.06, 0.16), vec3(0.95), chk);
			ck = mix(ck, mix(vec3(0.03, 0.06, 0.16), vec3(0.95), 0.5), far_k);
			rl = inband * inside;
			rl_tint = ck;
			rl_lum = 0.55;
			// léger halo bleu autour du damier
			float hl = (1.0 - smoothstep(half_w, half_w * 1.9, abs(rv))) * (1.0 - inband) * inside * 0.18 * (1.0 - far_k);
			ALBEDO = mix(ALBEDO, rl_col * 0.7, hl);
			emit = mix(emit, rl_col * 0.7, hl);
		} else {
			float per = 4.2;
			float dl = 2.9;
			float ph = fract(ru / per);
			float cx = abs(ph - 0.5) * per;                    // distance au milieu du tiret
			float dash = 1.0 - smoothstep(dl * 0.5 - 0.35, dl * 0.5 + 0.2, cx);
			dash = mix(dash, 1.0, far_k);
			float wm = 1.0 - smoothstep(rw * 0.7, rw + aa, abs(rv));
			float halo = 0.4 * (1.0 - smoothstep(rw, rw * 4.0, abs(rv)));
			// tiret plein + halo continu plus faible
			rl = max(wm * dash, halo * mix(0.55, 1.0, far_k)) * inside;
			// cœur plus clair
			rl_tint = mix(rl_col, vec3(1.0), 0.35 * wm * dash * (1.0 - far_k));
		}
		float zf = 0.0;
		if (rl_par.z > 0.0 && rv > 0.6 && rv < 12.0) {
			float st = fract((ru + rv) / 2.2);
			float sm = smoothstep(0.0, 0.08, st) * (1.0 - smoothstep(0.42, 0.5, st));
			zf = sm * inside * (1.0 - smoothstep(4.0, 12.0, rv)) * smoothstep(0.6, 1.4, rv) * 0.28 * rl_par.z;
		}
		// discrète : plus faible au loin
		float ra = clamp(max(rl, zf) * rl_par.y * mix(1.0, 0.55, far_k), 0.0, 1.0) * (1.0 - foam * 0.2);
		vec3 tint = rl_tint;
		if (rl <= zf) {
			tint = rl_col;
		}
		ALBEDO = mix(ALBEDO, tint * 0.85, ra);
		emit = mix(emit, tint * rl_lum, ra);
		rl_mask = ra;
	}
	// sargasses : brins bruns et dorés, troués, au bord déchiqueté
	float wdm = 0.0;
	if (weed_on && v_dist < 900.0) {
		vec2 dxp = dFdx(base_xz);
		vec2 dyp = dFdy(base_xz);
		float dens = textureGrad(weed_map, (p - weed_rect.xy) / weed_rect.zw, dxp / weed_rect.zw, dyp / weed_rect.zw).r;
		if (dens > 0.02) {
			vec2 wd1 = normalize(wind_dir);
			vec2 sq = vec2(dot(p, wd1), dot(p, vec2(-wd1.y, wd1.x)));
			float big = textureLod(smooth_tex, sq * vec2(0.05, 0.085), 0.0).r;
			float mid = textureLod(smooth_tex, sq * vec2(0.17, 0.27) + 0.37, 0.0).r;
			float cov = clamp(dens * 1.45 - 0.12 + (big - 0.5) * 0.7 + (mid - 0.5) * 1.5, 0.0, 1.0) * smoothstep(0.02, 0.3, dens);
			if (cov > 0.01) {
				// deux lectures tournées l'une par rapport à l'autre : le carreau ne se voit pas
				const mat2 R = mat2(vec2(0.819, 0.574), vec2(-0.574, 0.819));
				float sw = smoothstep(0.42, 0.58, textureLod(smooth_tex, p * 0.13 + 0.71, 0.0).r);
				vec2 ua = p * 0.4;
				vec2 ub = R * p * 0.33 + 0.43;
				vec4 ta = textureGrad(weed_tex, ua, dxp * 0.4, dyp * 0.4);
				vec4 tb = textureGrad(weed_tex, ub, R * dxp * 0.33, R * dyp * 0.33);
				vec4 tw = mix(ta, tb, sw);
				vec3 na = textureGrad(weed_nm, ua, dxp * 0.4, dyp * 0.4).xyz * 2.0 - 1.0;
				vec3 nb = textureGrad(weed_nm, ub, R * dxp * 0.33, R * dyp * 0.33).xyz * 2.0 - 1.0;
				nb.xy = nb.xy * R;
				vec3 nw = mix(na, nb, sw);
				// les brins les plus hauts sortent d'abord ; au loin la texture se fond, le seuil s'adoucit
				float soft = mix(0.07, 0.4, smoothstep(12.0, 70.0, v_dist));
				float thr = mix(1.05, 0.2, cov);
				wdm = smoothstep(thr - soft, thr + soft, tw.a);
				// la planche ouvre un sillon : l'écume du sillage passe par-dessus les algues
				wdm *= 1.0 - 0.8 * smoothstep(0.15, 0.6, wk.y);
				// brins sous la surface : l'eau autour du tapis brunit
				float under = cov * 0.62;
				vec3 wcol = tw.rgb * mix(0.75, 1.25, smoothstep(0.35, 0.95, tw.a)) * mix(0.6, 1.3, mid);
				// nuances olive et rouille d'une plaque à l'autre
				wcol = mix(vec3(dot(wcol, vec3(0.35, 0.5, 0.15))), wcol, 0.8) * mix(vec3(0.82, 1.02, 0.9), vec3(1.05, 0.95, 0.9), smoothstep(0.35, 0.65, big));
				ALBEDO = mix(ALBEDO, ALBEDO * 0.55 + tw.rgb * 0.22, under);
				emit *= 1.0 - 0.65 * under;
				ALBEDO = mix(ALBEDO, wcol * mix(1.0, csun, 0.6) * (1.0 - 0.3 * rshad), wdm);
				emit *= 1.0 - wdm;
				foam *= 1.0 - 0.8 * wdm;
				vec3 nn = normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.35) + vec3(nw.x, 0.0, -nw.y) * 0.9);
				NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(nn, 0.0)).xyz, wdm));
			}
		}
	}
	// passe transparente : le fond et la profondeur lus plus haut ne contiennent pas l'eau elle-même
	ALPHA = 1.0;
	EMISSION = emit * (1.0 - foam * 0.85 * (1.0 - rl_mask));
	// premier plan : un peu plus rugueux, sinon le soleil scintille pixel par pixel
	float base_r = (1.0 - smoothstep(3.0, 25.0, v_dist)) * 0.05 + mix(0.035, 0.08, gust * gust_on) + clamp(v_dist / 4000.0, 0.0, 0.08) + 0.04 * smoothstep(8.0, 18.0, wind_ms) + 0.1 * rain;
	base_r = max(base_r - 0.035 * slick, 0.02);
	base_r += 0.08 * gp;
	// rugosité élargie par la variation de la normale d'un pixel au suivant (Toksvig simplifié)
	vec3 fn_ = fwidth(NORMAL);
	base_r = sqrt(base_r * base_r + 1.5 * dot(fn_, fn_));
	base_r += 0.06 * smoothstep(0.4, 5.0, length(fwidth(base_xz)));
	ROUGHNESS = mix(base_r, 0.8, foam);
	// là où un objet se reflète, il masque le ciel
	SPECULAR = mix(0.5, 0.25, foam) * (1.0 - 0.3 * wd_k) * (1.0 - 0.8 * ssr_hit) * (1.0 - 0.5 * max(rshad, rel * 0.7)) * (1.0 - 0.85 * rig_hit);
	// ligne de course : peinture mate, le reflet du ciel ne la noie plus à incidence rasante
	SPECULAR *= 1.0 - 0.9 * rl_mask;
	// rafale : la surface hachée renvoie moins le ciel clair de l'horizon -> plaque sombre
	SPECULAR *= 1.0 - 0.4 * gp * (1.0 - foam);
	ROUGHNESS = mix(ROUGHNESS, 0.9, rl_mask);
	// sargasses : mouillées, un peu luisantes, sans le miroir du ciel
	ROUGHNESS = mix(ROUGHNESS, 0.75, wdm);
	SPECULAR *= 1.0 - 0.8 * wdm;
	METALLIC = 0.0;
	float jour = abri(p);
	if (jour < 1.0) {
		ALBEDO *= jour;
		EMISSION *= mix(jour, 1.0, ssr_hit);
		SPECULAR *= jour;
	}
#ifdef VAGUE_SURF
	if (vs_out) discard;
#endif
}
