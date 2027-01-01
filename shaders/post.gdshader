shader_type canvas_item;

// Étalonnage façon pellicule froide de bord de mer : ombres bleu-vert, hautes lumières légèrement
// chaudes, contraste doux. Plus les effets de vitesse (aberration, traits, flou radial).
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float grading_on = 1.0;
uniform float local_k = 0.0;      // exposition locale (réglage « local_tone ») : 0 = coupée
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
uniform sampler2D lens_map : filter_linear, repeat_disable;   // carte d'eau (scripts/world/lens_rain.gd)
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

// perfs : les rayons de soleil (28 lectures floues) et le test d'occultation du soleil (5 lectures
// au même endroit pour tous les pixels) sont calculés aux sommets de la grille du post
// (scripts/ui/post_grid.gd, un sommet tous les 8 px) puis interpolés : effet très doux, image identique,
// ~120 fois moins de lectures.
varying vec3 v_rays;
varying float v_occ;
// exposition locale : luminance moyenne autour du point, calculée elle aussi aux sommets de la grille
varying float v_loc;
const vec2 LOC_PTS[7] = { vec2(0.0450, 0.0000), vec2(-0.0468, 0.0429), vec2(0.0072, -0.0817), vec2(0.0611, 0.0798), vec2(-0.1172, -0.0207), vec2(0.1160, -0.0738), vec2(-0.0405, 0.1507) };

void vertex() {
	v_rays = vec3(0.0);
	v_occ = 0.0;
	v_loc = 0.42;
	if (local_k > 0.001) {
		// moyenne large (environ un cinquième de l'image) qui ne déborde pas d'une zone claire sur une zone sombre :
		// pas de liseré clair le long de l'horizon, des falaises ou de la voile
		const vec3 LU = vec3(0.2126, 0.7152, 0.0722);
		float lc = dot(textureLod(screen, UV, 4.0).rgb, LU);
		float sw = 1.0;
		float sl = lc;
		for (int i = 0; i < 7; i++) {
			float ll = dot(textureLod(screen, clamp(UV + LOC_PTS[i] * vec2(1.0 / aspect, 1.0), vec2(0.0), vec2(1.0)), 6.0).rgb, LU);
			float dl = (ll - lc) * 4.5;
			float w = 1.0 / (1.0 + 2.0 * dl * dl * (1.0 + dl * dl));   // presque une gaussienne, sans exponentielle
			sl += ll * w;
			sw += w;
		}
		v_loc = sl / sw;
	}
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
	// eau sur l'objectif : une lecture de la carte d'eau dit où est l'eau et sa pente ; chaque goutte
	// montre la scène en grand angle et à l'envers (ciel en bas, mer en haut), comme une vraie goutte.
	// Méthode « water map » de Lucas Bebber (Codrops), voir scripts/world/lens_rain.gd.
	float drop_m = 0.0;
	float drop_h = 1.0;
	vec2 drop_n = vec2(0.0);
	if (wet > 0.01) {
		// pourtour de l'écran seulement : le centre reste net
		vec2 cc = (uv - 0.5) * vec2(aspect / 1.78, 1.0);
		float rim = smoothstep(0.26, 0.56, length(cc * vec2(0.85, 1.15)));
		vec4 wm = textureLod(lens_map, uv, 0.0);
		if (wm.a > 0.2 && rim > 0.002) {
			drop_m = smoothstep(0.30, 0.62, wm.a) * smoothstep(0.0, 0.35, rim);
			drop_n = wm.rg / wm.a * 2.0 - 1.0;
			drop_h = clamp(wm.b / wm.a, 0.0, 1.0);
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
	// vue à travers la goutte : image retournée, lue floue car rétrécie, bord sombre, petit reflet
	if (drop_m > 0.001) {
		vec2 duv = clamp(uv - drop_n * vec2(0.30 / aspect, 0.34), vec2(0.004), vec2(0.996));
		vec3 dc = textureLod(screen, duv, 3.5).rgb;
		dc *= mix(0.62, 1.06, smoothstep(0.05, 0.75, drop_h));
		float glint = smoothstep(0.30, 0.05, length(drop_n - vec2(-0.34, -0.44)));
		dc += glint * (0.10 + 0.35 * dot(dc, vec3(0.33)));
		col = mix(col, dc, drop_m * 0.94);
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
		col = mix(col, haze * 0.9 + vec3(0.05, 0.055, 0.06), murk * 0.05);
		// sel séché sur l'objectif : taches grises floues, fixes, surtout vers les bords
		vec2 sp2 = uv * vec2(aspect, 1.0) * 3.5;
		float smudge = hash(floor(sp2)) * hash(floor(sp2 * 2.3 + 0.7));
		vec2 fs = fract(sp2) - 0.5;
		float sm = smoothstep(0.45, 0.05, length(fs)) * step(0.55, smudge) * (0.35 + 0.65 * e2);
		col = mix(col, vec3(0.42, 0.44, 0.44), sm * murk * 0.15);
		float lm = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, vec3(lm) * vec3(0.96, 1.0, 1.0), murk * 0.28);
		col = (col - 0.45) * (1.0 + 0.04 * murk) + 0.45;
	}
	if (local_k > 0.001) {
		// exposition locale : une grande zone sombre (falaise, sous-bois, voile à contre-jour) remonte un peu, comme pour
		// l'œil ou un appareil photo récent ; autour de la moyenne de la zone, le relief des matières est un peu accentué.
		// Le ciel clair, les noirs francs et les reflets ne bougent pas.
		float lp0 = dot(col, vec3(0.2126, 0.7152, 0.0722));
		float ev = clamp((0.34 - v_loc) * 1.6, 0.0, 0.40) * smoothstep(0.0, 0.10, lp0);
		float det = clamp(lp0 - v_loc, -0.22, 0.22) * 0.9 * (1.0 - smoothstep(0.70, 0.95, lp0)) * smoothstep(0.0, 0.08, lp0);
		col *= exp2((ev + det) * local_k);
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
