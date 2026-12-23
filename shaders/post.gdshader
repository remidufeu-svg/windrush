shader_type canvas_item;

// Étalonnage façon pellicule froide de bord de mer : ombres bleu-vert, hautes lumières légèrement
// chaudes, contraste doux. Plus les effets de vitesse (aberration, traits, flou radial).
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float grading_on = 1.0;
uniform float vignette_on = 1.0;
uniform float grain_on = 1.0;
uniform float ca_on = 1.0;
uniform float lines_on = 1.0;
uniform float mblur_on = 0.0;     // 22 déc. : flou de mouvement de vitesse (filé radial des bords), éteint par défaut
uniform float speed01 = 0.0;
uniform float flash = 0.0;
uniform float freeze = 0.0;      // pause : arrêt sur image (image figée, désaturée, cadre sombre)
uniform float death = 0.0;       // transition de chute grave : ralenti, désaturation, flou radial, fondu bleu nuit
uniform float glare = 1.0;       // éblouissement face au soleil
uniform float wet = 0.0;          // eau sur l'objectif 0..1
uniform float gopro = 0.0;        // vue embarquée : grand angle bombé, bords flous
uniform float murk = 0.0;         // STORM : image bouchée (flou léger aux bords, délavée, objectif sale)
uniform float aspect = 1.78;
// flou de mouvement caméra (Ciné Studio) : le fond file pendant l'obturation, le sujet reste net
uniform float mb_on = 0.0;
uniform vec2 mb_vec = vec2(0.0);       // déplacement du fond pendant l'obturation (UV)
uniform float mb_zoom = 0.0;           // dilatation radiale autour du sujet (travelling avant/arrière)
uniform vec2 mb_center = vec2(0.5);    // sujet à l'écran (UV)
uniform float mb_sharp = 0.10;         // rayon net autour du sujet (en hauteur d'écran)
uniform float mb_soft = 0.15;          // largeur du fondu net -> flou
uniform int mb_n = 12;                 // échantillons
uniform vec2 sun_uv = vec2(0.5, 0.2);
uniform float sun_vis = 0.0;      // soleil à l'écran et pas caché par le gros temps
uniform float sun_rad = 0.025;    // rayon du disque du soleil à l'écran (en hauteur d'écran, dépend du FOV)
uniform float rays_on = 1.0;
uniform float lens_size = 0.6;     // 23 déc. : taille des gouttes d'objectif (1 = première version, trop grosse)
uniform float lens_density = 1.3;   // quantité de gouttes d'objectif
uniform float wipe = 0.0;         // glissement cumulé des gouttes vers les bords (vitesse)
// remi 15 déc. : un peu plus lumineux et contrasté, très légèrement moins saturé
// (avant : contraste 1.07, saturation 1.04, pas de luminosité). photo_mode.gd reprend ces valeurs.
uniform float vig_k = 1.0;        // style d'image (Looks) : force de la vignette
uniform float grain_k = 1.0;      // force du grain
uniform float lift_k = 1.0;       // force des noirs relevés
uniform float contrast = 1.15;
uniform float saturation = 0.98;
uniform float brightness = 1.14;   // 1 = neutre ; éclaircit sans brûler l'écume ni le ciel
uniform vec3 shadow_tint = vec3(0.93, 1.0, 1.05);
uniform vec3 high_tint = vec3(1.04, 1.01, 0.96);

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
vec3 hash3(vec2 p) {
	return fract(sin(vec3(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)), dot(p, vec2(419.2, 371.9)))) * 43758.5453);
}

// Gouttes posées : chaque cellule porte une goutte qui apparaît, grossit un peu et s'évapore.
// Renvoie (décalage de réfraction xy, masque).
vec3 static_drops(vec2 uv, float t, float amount, float scale) {
	vec2 g = uv * vec2(aspect, 1.0) * scale;
	// 20 déc. (remi : gouttes trop régulières, ça fait cheap) : grille tournée selon l'échelle et
	// déformée par un bruit lent, donc plus d'alignement visible ; centres répartis sur toute la cellule
	float ga = 0.45 + scale * 0.031;
	g = mat2(vec2(cos(ga), sin(ga)), vec2(-sin(ga), cos(ga))) * g;
	g += 0.55 * vec2(sin(g.y * 0.83 + 1.3) + 0.5 * sin(g.y * 2.1), cos(g.x * 0.71 + 0.4) + 0.5 * sin(g.x * 1.9));
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	vec3 h = hash3(id);
	float life = fract(t * (0.06 + h.z * 0.08) + h.x);
	float show = step(h.y, amount * 0.55) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.6, 1.0, life));
	vec2 c = (hash3(id + 7.7).xy - 0.5) * 0.62;
	vec2 d = f - c;
	// formes variées : rondes, ovales, gouttes étirées par le vent de la course
	float ang = h.x * 6.283;
	mat2 rot = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
	vec2 ds = rot * d;
	ds *= vec2(1.0, 0.55 + h.z * 0.9);
	ds.x /= 1.0 + speed01 * 1.8;
	// beaucoup de petites gouttes, quelques grosses ; bord plus net, réfraction plus douce
	float r = 0.035 + 0.26 * h.z * h.z * h.z;
	float m = smoothstep(r, r * 0.7, length(ds)) * show;
	return vec3(d * m * 1.1, m);
}

// Gouttes qui coulent : une par colonne, elle zigzague vers le bas en laissant un sillage de gouttelettes.
vec3 sliding_drops(vec2 uv, float t, float amount) {
	vec2 g = uv * vec2(aspect, 1.0) * vec2(9.0, 3.0);
	// colonnes irrégulières : léger penchant et ondulation lente (plus de 9 colonnes alignées)
	g = mat2(vec2(0.985, 0.17), vec2(-0.17, 0.985)) * g;
	g.x += 0.45 * sin(g.y * 0.9 + 2.0) + 0.3 * sin(g.y * 2.3);
	vec2 id = floor(g);
	vec2 f = fract(g);
	vec3 h = hash3(id + 3.1);
	if (h.z > amount * 0.45) return vec3(0.0);
	float speed = 0.18 + h.x * 0.35;
	float y = fract(t * speed + h.y);
	y = y * y * 1.1 - 0.05;                      // accélère en descendant
	float x = 0.5 + (h.x - 0.5) * 0.6 + sin(f.y * 9.0 + h.y * 6.0) * 0.06 * (1.0 - f.y);
	vec2 dp = vec2((f.x - x) * 3.0, (f.y - y) * 1.0);
	float m = smoothstep(0.16, 0.08, length(dp * vec2(1.0, 2.2)));
	// sillage : petites gouttes au-dessus de la goutte qui descend
	float above = smoothstep(y, y - 0.04, f.y) * smoothstep(y - 0.9, y - 0.1, f.y);
	float tf = fract(f.y * 22.0);
	float trail = smoothstep(0.08, 0.03, length(vec2((f.x - x) * 3.0, (tf - 0.5) * 0.18))) * above;
	trail *= step(0.4, hash(vec2(id.x, floor(f.y * 22.0))));
	float mm = max(m, trail * 0.8);
	return vec3(dp * mm * 0.5, mm);
}

// ---- gouttes d'objectif v2 (23 déc., code original) --------------------------------------------
// Perles posées : lentilles d'eau (image inversée, bord sombre, reflet, liseré clair en bas) qui
// naissent vite, tiennent, puis rétrécissent. Renvoie (déplacement de lecture xy en UV, masque, éclairage).
vec4 lens_beads(vec2 uv, float t, float amount, float scale, float seed) {
	vec2 g = uv * vec2(aspect, 1.0) * scale + seed * 5.3;
	float ga = 0.4 + seed * 0.9;
	g = mat2(vec2(cos(ga), sin(ga)), vec2(-sin(ga), cos(ga))) * g;
	g += 0.5 * vec2(sin(g.y * 0.77 + seed), cos(g.x * 0.63 + 2.0 * seed));
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	vec3 h = hash3(id + seed);
	float life = fract(t * (0.035 + h.z * 0.04) + h.x);
	float env = smoothstep(0.0, 0.04, life) * (1.0 - smoothstep(0.5, 1.0, life));
	float on = step(h.y, amount * 0.62);
	vec2 c = (hash3(id + 7.7).xy - 0.5) * 0.46;
	float R = (0.045 + 0.27 * h.z * h.z * h.z) * env * on * lens_size;
	if (R < 0.008) return vec4(0.0);
	vec2 d = f - c;
	// les grosses s'affaissent, le vent de la course les étire
	d.y *= 1.0 - 0.3 * smoothstep(0.08, 0.28, R);
	d.x /= 1.0 + speed01 * 1.3;
	float r = length(d);
	float m = smoothstep(R, R * 0.8, r);
	if (m <= 0.0) return vec4(0.0);
	float q = clamp(r / R, 0.0, 1.0);
	// lentille : lecture de l'autre côté du centre (image inversée), de plus en plus forte vers le bord
	vec2 off = d / scale * vec2(1.0 / aspect, 1.0) * (1.8 + 2.6 * q);
	float rim = smoothstep(0.62, 1.0, q);
	float spec = smoothstep(0.30 * R, 0.0, length(d - vec2(-0.35, -0.42) * R));
	float low = smoothstep(0.35, 0.95, q) * smoothstep(0.0, 0.7 * R, d.y);
	float shade = spec * 0.55 + low * 0.16 - rim * (0.10 + 0.14 * smoothstep(0.0, -0.8 * R, d.y));
	return vec4(off * m, m, shade * m);
}

float lens_path(float y, float h1, float h2) {
	return (h1 - 0.5) * 0.3 + 0.03 * sin(y * 17.0 + h2 * 6.0) + 0.015 * sin(y * 41.0 + h1 * 9.0);
}

// Gouttes qui coulent : une par colonne, avancent par à-coups, laissent un fil d'eau et des perles.
vec4 lens_runs(vec2 uv, float t, float amount, float cols, float seed) {
	float gx = uv.x * aspect * cols + 0.4 * sin(uv.y * 2.6 + seed * 3.0);
	float cid = floor(gx);
	float fx = fract(gx) - 0.5;
	vec3 h = hash3(vec2(cid, seed * 13.7));
	if (h.z > amount * 0.55) return vec4(0.0);
	float v0 = 0.035 + 0.075 * h.x;
	float w = 1.6 + 2.6 * h.y;
	float span = 1.45;
	float p = v0 * (t + 0.93 / w * sin(w * t + h.z * 40.0)) + h.y * 7.0;
	float u = fract(p / span);
	float y = -0.15 + u * span;
	float R = (0.015 + 0.02 * h.y) * lens_size * 1.3;
	vec2 d = vec2((fx - lens_path(uv.y, h.x, h.y)) / cols, uv.y - y);
	vec2 e = d / vec2(R * 0.9, R * 1.3);
	float body = smoothstep(1.0, 0.78, length(e));
	// fil d'eau au-dessus de la goutte
	float up = -d.y;
	float L = u * span;
	float tw = R * (0.28 + 0.1 * sin(uv.y * 60.0 + h.x * 9.0)) * (1.0 - 0.6 * clamp(up / max(L, 0.05), 0.0, 1.0));
	float tr = smoothstep(tw, tw * 0.35, abs(d.x)) * step(0.0, up) * (1.0 - smoothstep(0.1, min(L, 0.55), up));
	// perles laissées dans le fil
	float by = uv.y * 16.0 + h.x * 5.0;
	float bid = floor(by);
	float bh = hash(vec2(bid, cid + seed));
	vec2 bd = vec2(d.x, (fract(by) - 0.5) / 16.0);
	float br = R * 0.3 * bh;
	float bead = smoothstep(br, br * 0.6, length(bd)) * step(0.45, bh) * step(0.0, up) * (1.0 - smoothstep(0.15, min(L, 0.7), up));
	float m = max(body, max(tr * 0.8, bead));
	if (m <= 0.0) return vec4(0.0);
	float q = clamp(length(e), 0.0, 1.0);
	vec2 off = vec2(d.x / R, d.y / R) * R * vec2(1.0 / aspect, 1.0) * 2.8 * body;
	off += vec2(d.x * 0.5 / aspect, 0.0) * tr;
	float spec = smoothstep(0.34, 0.0, length(e - vec2(-0.3, -0.35))) * body;
	float shade = spec * 0.5 + body * (smoothstep(0.55, 1.0, q) * -0.2 + smoothstep(0.4, 0.95, q) * max(e.y, 0.0) * 0.2) + tr * 0.06 + bead * 0.1;
	return vec4(off, m, shade);
}

// somme des couches : (déplacement xy en UV, masque, éclairage)
vec4 lens_drops(vec2 uv, float t, float amount) {
	vec4 a = lens_beads(uv, t, amount, 46.0, 1.0);
	vec4 b = lens_beads(uv, t * 0.9, amount * 0.6, 24.0, 2.0);
	vec4 c = vec4(0.0);   // grosse couche (échelle 11) retirée : trop de grosses gouttes
	vec4 r1 = lens_runs(uv, t, amount, 8.0, 1.0);
	vec4 r2 = lens_runs(uv * 1.0 + vec2(0.37, 0.0), t * 1.1, amount, 13.0, 2.0);
	vec4 s = a + b + c + r1 + r2;
	s.z = clamp(s.z, 0.0, 1.0);
	return s;
}

// perfs : les rayons de soleil (28 lectures floues) et le test d'occultation du soleil (5 lectures
// au même endroit pour tous les pixels) sont calculés aux sommets de la grille du post
// (scripts/ui/post_grid.gd, un sommet tous les 8 px) puis interpolés : effet très doux, image identique,
// ~120 fois moins de lectures.
varying vec3 v_rays;
varying float v_occ;

void vertex() {
	v_rays = vec3(0.0);
	v_occ = 0.0;
	if (sun_vis > 0.01) {
		vec2 uv = UV;
		if (rays_on > 0.5) {
			float near_sun = 1.0 - smoothstep(0.0, 1.1, length((uv - sun_uv) * vec2(aspect, 1.0)));
			if (near_sun > 0.0) {
				vec2 dv = (sun_uv - uv) / 28.0;
				vec2 su = uv;
				float acc = 0.0;
				float decay = 1.0;
				for (int i = 0; i < 28; i++) {
					su += dv;
					// 22 déc. (remi : flashs vers le soleil) : lecture plus floue (mip 3) et apport par
					// échantillon plafonné + seuil doux, sinon un éclat isolé de l'eau qui scintille
					// allumait/éteignait les rayons d'une image à l'autre
					vec3 s = textureLod(screen, clamp(su, vec2(0.0), vec2(1.0)), 3.0).rgb;
					acc += min(smoothstep(0.80, 1.0, dot(s, vec3(0.2126, 0.7152, 0.0722))), 0.5) * 0.35 * decay;
					decay *= 0.95;
				}
				v_rays = vec3(1.0, 0.9, 0.75) * acc * 0.09 * sun_vis * near_sun;
			}
		}
		if (glare > 0.5) {
			// part du disque du soleil encore visible : 19 points répartis DANS le disque (centre,
			// 6 à mi-rayon, 12 près du bord), chacun plus ou moins blanc ; la moyenne donne une
			// occultation progressive (avant : minimum de 5 points = tout ou rien, la moitié
			// du soleil cachée coupait déjà tout le halo, ou rien du tout)
			vec2 sc0 = clamp(sun_uv, vec2(0.0), vec2(1.0));
			float occ_s = smoothstep(0.6, 0.98, dot(textureLod(screen, sc0, 1.5).rgb, vec3(0.333)));
			for (int oi = 0; oi < 18; oi++) {
				float ring = oi < 6 ? 0.45 : 0.85;
				float oa = (oi < 6 ? float(oi) / 6.0 : (float(oi - 6) + 0.5) / 12.0) * 6.2831853;
				vec2 oo = vec2(cos(oa) / aspect, sin(oa)) * sun_rad * ring;
				occ_s += smoothstep(0.6, 0.98, dot(textureLod(screen, clamp(sc0 + oo, vec2(0.0), vec2(1.0)), 1.5).rgb, vec3(0.333)));
			}
			// 23 déc. : réponse étalée (0,1 -> 0,9) : un éclat d'eau ou une crête devant le disque ne
			// bascule plus tout l'éblouissement d'une image à l'autre
			v_occ = smoothstep(0.1, 0.9, occ_s / 19.0);
		}
	}
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// eau sur l'objectif : les gouttes réfractent l'image (vue inversée, légèrement floue)
	float drop_m = 0.0;
	float rim = 0.0;
	float lens_shade = 0.0;
	if (wet > 0.01) {
		// 23 déc. : gouttes d'objectif v2 (lentilles d'eau, gouttes qui coulent par à-coups avec fil d'eau).
		// Pourtour de l'écran seulement : le centre reste net. Ancien rendu : _avant/ (static_drops/sliding_drops gardées).
		vec2 cc = (uv - 0.5) * vec2(aspect / 1.78, 1.0);
		rim = smoothstep(0.26, 0.56, length(cc * vec2(0.85, 1.15)));
		if (rim > 0.002) {
			// avec la vitesse, l'air chasse les gouttes vers les bords gauche et droit
			vec2 su = uv + vec2(sign(uv.x - 0.5) * wipe, 0.0);
			vec4 L = lens_drops(su, TIME, wet * lens_density);
			drop_m = clamp(L.z, 0.0, 1.0) * rim;
			lens_shade = L.w * rim;
			uv = clamp(uv - L.xy * rim, vec2(0.001), vec2(0.999));
		}
	}
	// objectif grand angle type GoPro : légère déformation en barillet
	if (gopro > 0.01) {
		vec2 gc = (uv - 0.5) * vec2(aspect, 1.0);
		float rr = dot(gc, gc);
		gc *= 1.0 - 0.07 * gopro * rr;
		uv = clamp(gc / vec2(aspect, 1.0) + 0.5, vec2(0.001), vec2(0.999));
	}
	vec2 c = uv - 0.5;
	float r = length(c);
	vec3 col;
	float sp = speed01 * lines_on;
	if (ca_on > 0.5 && r > 0.4) {
		// aberration d'objectif (19 déc., remi : image trop chargée) : coupée sur tout le centre
		// et quasi invisible sur les bords, plus de franges colorées sur la voile ni avec la vitesse
		float ca = 0.0012 * smoothstep(0.4, 0.75, r);
		col.r = textureLod(screen, uv + c * ca, 0.0).r;
		col.g = textureLod(screen, uv, 0.0).g;
		col.b = textureLod(screen, uv - c * ca * 0.9, 0.0).b;
	} else {
		col = textureLod(screen, uv, 0.0).rgb;
	}
	// filé de vitesse : les bords de l'image s'étirent vers l'extérieur, le centre reste net
	// perfs : le centre de l'image (poids nul) ne fait pas les 5 lectures
	// (12 déc. : plus marqué et commence plus près du centre, surtout dans le bas de l'image
	// où l'eau défile tout près : sensation de vitesse sans élargir le champ ; même coût)
	// 19 déc. (remi : flou trop fort, on ne lit plus la mer ni la voile) : filé divisé par ~3,
	// limité aux bords extrêmes (le bas de l'image garde de la texture), même coût
	if (mblur_on > 0.5 && sp > 0.02 && r > 0.30) {
		float edge = smoothstep(0.30, 0.72, r) * sp * (1.0 + 0.3 * smoothstep(0.0, 0.4, c.y));
		vec3 acc = col;
		for (int i = 1; i < 6; i++) {
			acc += textureLod(screen, uv - c * float(i) * 0.007 * edge, 0.0).rgb;
		}
		col = mix(col, acc / 6.0, clamp(edge * 0.9, 0.0, 0.4));
	}
	// flou de mouvement caméra : moyenne le long du déplacement du fond, nul autour du sujet
	if (mb_on > 0.5) {
		vec2 md = (uv - mb_center) * vec2(aspect, 1.0);
		float mm = smoothstep(mb_sharp, mb_sharp + mb_soft, length(md));
		vec2 mv = (mb_vec + (uv - mb_center) * mb_zoom) * mm;
		if (dot(mv, mv) > 1.0e-9) {
			vec3 macc = vec3(0.0);
			float jit = hash(uv * 913.7 + fract(TIME)) - 0.5;
			for (int i = 0; i < 48; i++) {
				if (i >= mb_n) break;
				float f = (float(i) + 0.5 + jit) / float(mb_n) - 0.5;
				macc += textureLod(screen, clamp(uv + mv * f, vec2(0.001), vec2(0.999)), 0.0).rgb;
			}
			col = macc / float(max(mb_n, 1));
		}
	}
	// voile d'eau : l'image entière s'adoucit un peu sous la pluie, plus dans les gouttes
	if (wet > 0.01) {
		vec3 soft = textureLod(screen, uv, 1.5 + drop_m * 1.5).rgb;
		col = mix(col, soft, clamp(wet * 0.12 * rim + drop_m * 0.6, 0.0, 0.85));
		col += lens_shade * (0.35 + 0.65 * dot(col, vec3(0.33)));
	}
	// rayons de soleil : on remonte vers le soleil en accumulant ce qui est très lumineux
	// perfs : seulement les pixels assez près du soleil (ailleurs near_sun = 0, rien n'est ajouté)
	if (rays_on > 0.5 && sun_vis > 0.01) {
		col += v_rays;
	}
	// éblouissement : regarder le soleil voile l'image, halo large, traînée horizontale et
	// reflets d'objectif sur la ligne soleil-centre (seulement si le soleil n'est pas caché)
	if (glare > 0.5 && sun_vis > 0.01) {
		// soleil caché ? on teste 5 points fins autour du disque : il faut que tous soient
		// quasi blancs (une voile en contre-jour, claire mais pas saturée, coupe le halo ;
		// avant, une lecture floue unique laissait le halo se coller sur la toile)
		float occ = v_occ;
		vec2 dvs = (uv - sun_uv) * vec2(aspect, 1.0);
		float ds = length(dvs);
		float onscreen = smoothstep(-0.15, 0.05, min(min(sun_uv.x, sun_uv.y), min(1.0 - sun_uv.x, 1.0 - sun_uv.y)));
		float k = sun_vis * occ * onscreen;
		k = min(k, 0.85);   // 23 déc. : plafond, pas d'éblouissement plein cadre
		vec3 sc = vec3(1.0, 0.94, 0.84);
		// coeur : halo serré + halo large (la lumière bave autour du disque)
		col += sc * (exp(-ds * 8.0) * 0.24 + exp(-ds * 2.6) * 0.1) * k;
		// éblouissement : plus le soleil est près du centre, plus l'image se voile
		// (noirs relevés, contraste écrasé), comme une caméra pointée vers lui
		float center = 1.0 - smoothstep(0.0, 0.8, length((sun_uv - 0.5) * vec2(aspect, 1.0)));
		col = mix(col, col * 0.88 + sc * 0.15, center * center * k * 0.4);
		// étoile du diaphragme : 6 branches fines qui tournent doucement avec le cadrage
		float ang = atan(dvs.y, dvs.x) + sun_uv.x * 0.6;
		float star = pow(abs(cos(ang * 3.0)), 90.0) + 0.6 * pow(abs(cos(ang * 3.0 + 1.5708)), 160.0);
		col += sc * star * exp(-ds * 5.5) * 0.16 * k;
		// traînée horizontale (reflet interne de l'objectif)
		col += vec3(0.85, 0.92, 1.0) * exp(-abs(dvs.y) * 110.0) * exp(-abs(dvs.x) * 3.0) * 0.08 * k;
		// anneau chromatique autour du soleil (arc-en-ciel discret)
		vec3 ring;
		ring.r = exp(-pow((ds - 0.330) / 0.018, 2.0));
		ring.g = exp(-pow((ds - 0.318) / 0.018, 2.0));
		ring.b = exp(-pow((ds - 0.306) / 0.018, 2.0));
		col += ring * 0.035 * k;
		// reflets d'objectif (« bulles ») sur la droite soleil -> centre et au-delà :
		// disques et hexagones aux bords irisés, teintes froides et chaudes alternées
		vec2 axis = 0.5 - sun_uv;
		for (int g2 = 0; g2 < 7; g2++) {
			float fg = float(g2);
			float tt = 0.32 + fg * 0.36 + (g2 == 3 ? 0.12 : 0.0);
			vec2 gp = sun_uv + axis * tt * 2.0;
			vec2 gv = (uv - gp) * vec2(aspect, 1.0);
			float gr = 0.018 + 0.05 * fract(fg * 0.618 + 0.21);
			float gd = length(gv);
			if (g2 == 1 || g2 == 4) {
				// hexagone (lamelles du diaphragme)
				vec2 av = abs(gv);
				gd = max(av.x * 0.866 + av.y * 0.5, av.y);
			}
			if (gd > gr * 1.2) continue;
			vec3 gc = vec3(
				smoothstep(gr * 1.04, gr * 0.8, gd),
				smoothstep(gr, gr * 0.77, gd),
				smoothstep(gr * 0.96, gr * 0.74, gd));
			// bord un peu plus lumineux que le centre
			gc *= 0.65 + 0.35 * smoothstep(gr * 0.4, gr * 0.95, gd);
			vec3 tint = (g2 % 3 == 0) ? vec3(0.45, 0.85, 1.0) : ((g2 % 3 == 1) ? vec3(1.0, 0.72, 0.38) : vec3(0.75, 1.0, 0.6));
			float gi = 0.045 + 0.03 * fract(fg * 0.37);
			col += gc * tint * gi * k * (0.6 + 0.4 * center);
		}
		// une grande bulle pâle de l'autre côté du centre
		vec2 bp = sun_uv + axis * 2.0 * 1.25;
		float bd = length((uv - bp) * vec2(aspect, 1.0));
		col += vec3(0.6, 0.75, 1.0) * smoothstep(0.17, 0.11, bd) * smoothstep(0.02, 0.12, bd) * 0.02 * k;
	}
	if (sp > 0.02) {
		// flou radial sur les bords (seulement si le flou de mouvement est activé)
		vec3 acc = col;
		float w = smoothstep(0.32, 0.8, r) * sp * 0.45 * mblur_on;
		if (w > 0.0) {
			for (int i = 1; i <= 5; i++) {
				acc += textureLod(screen, uv - c * float(i) * 0.01 * w, 0.0).rgb;
			}
			col = mix(col, acc / 6.0, w);
		}
		// traits de vitesse
		float a = atan(c.y, c.x);
		float id = floor(a * 70.0);
		float h = hash(vec2(id, 1.7));
		float run = fract(h * 13.0 - TIME * (1.6 + h * 2.0));
		float streak = step(0.86, h) * smoothstep(0.3, 0.75, r) * smoothstep(0.0, 0.25, run) * (1.0 - smoothstep(0.25, 0.6, run));
		col = mix(col, vec3(0.95, 0.98, 1.0), streak * sp * 0.0);   // 20 déc. : traits radiaux retirés
	}
	// vue embarquée : le centre reste net, les bords se brouillent (petite optique, profondeur de champ)
	if (gopro > 0.01) {
		float e = smoothstep(0.28, 0.75, length(c * vec2(aspect / 1.78, 1.0) * vec2(0.9, 1.1)));
		vec3 b1 = textureLod(screen, uv, 1.5).rgb;
		vec3 b2 = textureLod(screen, uv, 3.0).rgb;
		col = mix(col, mix(b1, b2, e), e * 0.85 * gopro);
	}
	if (murk > 0.01) {
		// tempête (remi, 13 déc. soir : « on doit voir moins loin, tout flou, sale ») :
		// flou doux partout (plus fort aux bords), embruns en suspension qui délavent l'image,
		// objectif sale (taches de sel), couleurs passées. Deux lectures floues de l'écran.
		float e2 = smoothstep(0.15, 0.8, length(c * vec2(aspect / 1.78, 1.0)));
		vec3 bl = textureLod(screen, uv, 1.6 + 1.2 * e2).rgb;
		col = mix(col, bl, murk * (0.08 + 0.4 * e2));   // remi : il faut encore voir, centre net
		vec3 haze = textureLod(screen, uv, 5.0).rgb;
		col = mix(col, haze * 0.9 + vec3(0.05, 0.055, 0.06), murk * 0.1);
		// sel séché sur l'objectif : taches grises floues, fixes, surtout vers les bords
		vec2 sp2 = uv * vec2(aspect, 1.0) * 3.5;
		float smudge = hash(floor(sp2)) * hash(floor(sp2 * 2.3 + 0.7));
		vec2 fs = fract(sp2) - 0.5;
		float sm = smoothstep(0.45, 0.05, length(fs)) * step(0.55, smudge) * (0.35 + 0.65 * e2);
		col = mix(col, vec3(0.42, 0.44, 0.44), sm * murk * 0.15);
		float lm = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, vec3(lm) * vec3(0.96, 1.0, 1.0), murk * 0.4);
		col = (col - 0.45) * (1.0 - 0.12 * murk) + 0.45;
	}
	if (grading_on > 0.5) {
		// halo doux (bloom pellicule) : les hautes lumières bavent un peu, une seule lecture floue
		vec3 hb = textureLod(screen, uv, 4.0).rgb;
		col += max(hb - vec3(0.78), vec3(0.0)) * vec3(1.0, 0.96, 0.9) * 0.28;
		float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col *= mix(shadow_tint, high_tint, smoothstep(0.05, 0.75, l));
		col = 1.0 - pow(1.0 - clamp(col, vec3(0.0), vec3(1.0)), vec3(brightness));
		col = (col - 0.42) * contrast + 0.42;
		float l2 = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(vec3(l2), col, saturation);
		// noirs légèrement relevés et bleutés, comme un tirage photo
		col = col * (1.0 - 0.025 * lift_k) + vec3(0.010, 0.014, 0.020) * lift_k;
	}
	if (vignette_on > 0.5) {
		float vg = smoothstep(0.3, 0.95, r * (1.0 + 0.15 * abs(c.x)));
		// lancé à fond le cadre se resserre un peu (tension), sans assombrir le centre
		col *= 1.0 - (0.34 + 0.14 * speed01) * vg * vig_k;
		col = mix(col, col * vec3(0.92, 0.97, 1.04), vg * 0.5 * vig_k);
	}
	if (grain_on > 0.5) {
		// grain argentique : par pixel, 24 images/s, plus visible dans les tons moyens
		float gt = floor(TIME * 24.0);
		vec2 gp = floor(FRAGCOORD.xy);
		float gn = hash(gp + gt * 13.17) + hash(gp * 1.37 + gt * 7.31) - 1.0;
		float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
		float gw = 0.6 + 1.6 * lum * (1.0 - lum);
		col += gn * 0.032 * grain_k * gw * vec3(1.0, 0.98, 1.03);
	}
	if (death > 0.01) {
		// choc : flou radial, aberration, désaturation froide, vignette serrée
		vec3 acc2 = col;
		for (int i = 1; i <= 6; i++) {
			acc2 += textureLod(screen, uv - c * float(i) * 0.012 * death, 1.0).rgb;
		}
		col = mix(col, acc2 / 7.0, death);
		float lg = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, vec3(lg) * vec3(0.8, 0.92, 1.05), death * 0.75);
		col *= 1.0 - death * 0.6 * smoothstep(0.15, 0.75, r);
	}
	if (freeze > 0.01) {
		// arrêt sur image : couleurs passées et froides, contraste écrasé, bandes fines, bords sombres
		float lf = dot(col, vec3(0.2126, 0.7152, 0.0722));
		vec3 fz = mix(col, vec3(lf) * vec3(0.92, 0.98, 1.06), 0.6);
		fz = mix(vec3(0.5), fz, 0.85) * 0.82;
		fz *= 0.94 + 0.06 * step(0.5, fract(FRAGCOORD.y * 0.5));
		fz *= 1.0 - 0.45 * smoothstep(0.3, 0.95, r);
		col = mix(col, fz, freeze);
	}
	// fondu au bleu nuit (retour à l'eau)
	col = mix(col, vec3(0.01, 0.03, 0.06), flash);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
