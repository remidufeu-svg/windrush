// Décor de la voile 100 % procédural (plus de texture peinte) : motif de panneaux, couleurs
// principale / secondaire / accent, monofilm, coutures, fourreaux de lattes, renforts.
// Partagé par sail.gdshader (joueur), sail_ai.gdshader (IA) et sail_bake.gdshader (image
// pour le reflet dans la mer). Réglé par scripts/player/sail_design.gd (SailDesign.apply).
// u = 0 guindant .. 1 chute ; v = 0 bordure .. 1 têtière (v = 1 - UV.y).
// Les textes (SHOTSAIL, logo, taille, numéro de voile) viennent de d_marks :
// R = SHOTSAIL, G = logo, B = taille, A = numéro de voile (masques peints une fois).

uniform int d_pattern = 0;
uniform vec3 d_main : source_color = vec3(0.055, 0.37, 0.4);
uniform vec3 d_sec : source_color = vec3(0.95, 0.96, 0.97);
uniform vec3 d_acc : source_color = vec3(0.95, 0.42, 0.1);
uniform vec3 d_trim : source_color = vec3(0.06, 0.08, 0.09);
uniform int d_film = 2;          // 0 aucun, 1 fenêtre, 2 panneau, 3 grand
uniform int d_film_tint = 0;     // 0 clair, 1 fumé, 2 teinté
uniform int d_ink = 0;           // 0 auto, 1 blanc, 2 noir, 3 accent
uniform sampler2D d_marks : filter_linear_mipmap_anisotropic, repeat_disable;
// remi 16 déc. : toutes les voiles (joueur, IA, reflet, vignettes CUSTOM) bien moins saturées,
// blanc légèrement cassé : teintes de vraies toiles au soleil, pas des aplats criards
uniform float sail_sat = 0.85;

const float D_BATTENS[6] = float[](0.1, 0.26, 0.42, 0.57, 0.71, 0.85);

// bord adouci d'une zone x > 0 (anti-crénelage à distance)
float d_edge(float x) {
	float w = max(fwidth(x), 1e-5);
	return smoothstep(-w, w, x);
}

// trait de demi-largeur hw centré sur x = 0
float d_line(float x, float hw) {
	float w = max(fwidth(x), 1e-5);
	return 1.0 - smoothstep(hw - w, hw + w, abs(x));
}

// fenêtre de monofilm en parallélogramme (coupes inclinées comme les panneaux) :
// x = dedans (0..1), y = ruban de bord
vec2 d_window(float u, float v, float u0, float u1, float v0, float v1) {
	float lo = v0 + 0.04 * (u - u0);
	float hi = v1 + 0.03 * (u - u0);
	float b = 0.007;
	float inside = d_edge(u - u0) * d_edge(u1 - u) * d_edge(v - lo) * d_edge(hi - v);
	float outer = d_edge(u - u0 + b) * d_edge(u1 + b - u) * d_edge(v - lo + b) * d_edge(hi + b - v);
	return vec2(inside, max(outer - inside, 0.0));
}

// trame de points (impression en dégradé) : 1 = couleur du haut
float d_halftone(float u, float v, float t) {
	vec2 g = vec2(u * 44.0, v * 88.0);
	vec2 f = fract(g) - 0.5;
	float r = sqrt(clamp(t, 0.0, 1.0)) * 0.72;
	return d_edge(r - length(f));
}

// motif de panneaux : rgb + opacité du tissu
vec4 d_panels(float u, float v) {
	vec3 M = d_main;
	vec3 S = d_sec;
	vec3 A = d_acc;
	vec3 Md = M * 0.62;
	vec3 c = M;
	float a = 0.93;
	if (d_pattern == 0) {
		// CLASSIQUE : haut et bas couleur principale, grand panneau secondaire en biais au milieu
		float hi = 0.5 - 0.1 * u;
		float lo = 0.1 - 0.04 * u;
		float mid = d_edge(v - lo) * d_edge(hi - v);
		float fade = smoothstep(hi - 0.09, hi, v);
		float sec = mid * (1.0 - d_halftone(u, v, fade));
		c = mix(M, S, sec);
		c = mix(c, A, d_line(u - (0.12 + 0.25 * (v - 0.55)), 0.006) * d_edge(v - 0.58) * d_edge(0.95 - v));
		c = mix(c, Md, clamp((v - 0.8) / 0.12, 0.0, 1.0));
		c = mix(c, Md, d_edge(0.07 - 0.03 * u - v));
	} else if (d_pattern == 1) {
		// DIAGONALE : coupe franche du guindant bas vers la chute haute, liseré d'accent
		float L = v - (0.22 + 0.5 * u);
		c = mix(S, M, d_edge(L));
		c = mix(c, A, d_line(L - 0.025, 0.012));
	} else if (d_pattern == 2) {
		// BANDES : panneaux alternés entre les lattes
		float odd = 0.0;
		odd += d_edge(v - D_BATTENS[1]) * (1.0 - d_edge(v - D_BATTENS[2]));
		odd += d_edge(v - D_BATTENS[3]) * (1.0 - d_edge(v - D_BATTENS[4]));
		odd += d_edge(v - D_BATTENS[5]);
		c = mix(M, S, clamp(odd, 0.0, 1.0));
		c = mix(c, A, d_line(v - 0.035, 0.012));
	} else if (d_pattern == 3) {
		// VAGUE : courbe qui traverse la voile, bande d'accent entre les deux couleurs
		float y = 0.47 + 0.11 * sin(u * 5.2 + 0.4) - 0.08 * u;
		c = mix(S, M, d_edge(v - y - 0.03));
		c = mix(c, A, d_edge(v - y + 0.03) * (1.0 - d_edge(v - y - 0.03)));
	} else if (d_pattern == 4) {
		// ANNEAUX : fondu secondaire -> principale, anneaux concentriques, bas d'accent
		c = mix(S, M, smoothstep(0.38, 0.75, v));
		float rr = length(vec2(u - 0.35, (v - 0.42) * 1.9));
		float ring = d_edge(0.22 - fract(rr * 38.0)) * d_edge(0.55 - rr) * d_edge(v - 0.32);
		c *= mix(1.0, 0.8, ring);
		float base = 0.12 - 0.06 * u;
		c = mix(c, S, d_edge(base - v));
		c = mix(c, A, d_line(v - base, 0.005));
	} else if (d_pattern == 5) {
		// DÉGRADÉ : impression en trame, secondaire en bas vers principale en haut
		float t = smoothstep(0.22, 0.78, v + 0.06 * (u - 0.5));
		c = mix(S, M, d_halftone(u, v, t));
	} else if (d_pattern == 6) {
		// BLOCS : panneau de chute et têtière en secondaire, filet d'accent
		float L = u - (0.64 - 0.14 * v);
		c = mix(M, S, max(d_edge(L), d_edge(v - 0.86)));
		c = mix(c, A, d_line(L + 0.02, 0.008) * (1.0 - d_edge(v - 0.86)));
	} else if (d_pattern == 7) {
		// UNI
		c = M;
	} else if (d_pattern == 8) {
		// CHEVRON : V couché qui pointe vers le guindant
		float x = u - 0.08;
		float y = abs(v - 0.46) * 1.35;
		float band = d_edge(x - y) * d_edge(y + 0.24 - x);
		c = mix(M, S, band);
		c = mix(c, A, d_edge(x - y - 0.26) * d_edge(y + 0.34 - x));
	} else {
		// TÊTE : têtière secondaire coupée en biais, bas principal, liseré
		float L = v - (0.72 - 0.12 * u);
		c = mix(M, S, d_edge(L));
		c = mix(c, A, d_line(L + 0.02, 0.01));
	}
	return vec4(c, a);
}

// zones de monofilm clair : 1 = film
float d_film_mask(float u, float v) {
	float m = 0.0;
	if (d_film >= 2) {
		// panneau : bande claire en biais dans le bas (au-dessus du panneau de bordure)
		m = max(m, d_edge(v - (0.13 - 0.04 * u)) * d_edge((0.3 - 0.07 * u) - v) * d_edge(0.96 - u));
	}
	if (d_film >= 3) {
		// grand : presque toute la moitié basse
		m = max(m, d_edge(v - (0.06 - 0.03 * u)) * d_edge((0.47 - 0.12 * u) - v) * d_edge(0.97 - u));
	}
	return m;
}

vec4 d_film_col(float u, float v) {
	vec3 c = vec3(0.9, 0.94, 0.96);
	float a = 0.06;
	if (d_film_tint == 1) {
		c = vec3(0.16, 0.17, 0.19);
		a = 0.42;
	} else if (d_film_tint == 2) {
		c = mix(d_main, vec3(1.0), 0.25);
		a = 0.3;
	}
	// coutures verticales du film
	float seam = d_line(fract(u * 5.0) - 0.5, 0.0125);
	c = mix(c, c * 0.6 + vec3(0.04), seam * 0.8);
	a = mix(a, 0.5, seam);
	return vec4(c, a);
}

uniform float d_wear : hint_range(0.0, 1.0) = 0.5;   // usure de l'encre et salissure légère

float d_h(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float d_n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(d_h(i), d_h(i + vec2(1.0, 0.0)), f.x), mix(d_h(i + vec2(0.0, 1.0)), d_h(i + vec2(1.0, 1.0)), f.x), f.y);
}

float d_fbm(vec2 p) {
	return d_n(p) * 0.5 + d_n(p * 2.03 + 7.1) * 0.3 + d_n(p * 4.1 + 3.7) * 0.2;
}

// ---------------------------------------------------------------------------
// 21 déc. (remi : « aussi détaillé niveau texturing et détails que la WAVE ») : la toile est
// construite comme une vraie voile. Coupe tri-radiale (panneaux en éventail depuis le point
// d'écoute, panneaux horizontaux au milieu, éventail depuis la têtière), coutures à recouvrement
// avec double piqûre, renforts superposés et piqués au point d'écoute, à l'amure et en têtière,
// œillets métal, panneau de pied de mât (hachuré, liseré, étiquette), renfort d'accroche du
// wishbone, fourreaux de lattes piqués avec embouts et tendeurs, rubans de chute / bordure /
// guindant, fenêtre à coins arrondis bordée d'un ruban, trame X-ply visible dans le film,
// plis qui partent du point d'écoute, teintes de lots de tissu, jaunissement, traces d'eau.
// Tout est calculé en mètres (d_m) pour garder la même taille de couture partout sur la voile ;
// les détails fins s'effacent avec la distance (d_thin conserve l'énergie, pas de halo gris).
// h (inout) = petit relief (épaisseur des couches) lu par sail.gdshader pour la normale.
// ---------------------------------------------------------------------------
uniform float d_fine : hint_range(0.0, 1.0) = 1.0;   // force des détails fins (piqûres, trame, plis)

const float D_SM = 4.7;      // longueur du guindant de référence (m)
const float D_CM = 2.45;     // corde à la bordure (m)

// corde relative de la rangée v (forme de voile : pleine en bas, pointue en tête)
float d_cw(float v) {
	return mix(1.0, 0.075, pow(clamp(v, 0.0, 1.0), 1.15));
}

// position sur la toile en mètres (x le long de la corde depuis le guindant, y en hauteur)
vec2 d_m(float u, float v) {
	return vec2(u * d_cw(v) * D_CM, v * D_SM);
}

// trait fin de demi-largeur hw : s'efface (énergie conservée) quand il devient sous-pixel
float d_thin(float x, float hw) {
	float w = max(fwidth(x), 1e-6);
	float k = clamp(hw / w, 0.0, 1.0);
	return (1.0 - smoothstep(hw - w, hw + w, abs(x))) * mix(k, 1.0, k);
}

// pointillé (piqûre) le long de t (m) : 1 = point de fil
float d_dash(float t, float per, float duty) {
	float q = t / per;
	float w = max(fwidth(q), 1e-5);
	float f = fract(q);
	float d = smoothstep(0.0, w, f) * (1.0 - smoothstep(duty - w, duty + w, f));
	return mix(d, duty, clamp(w * 2.0 - 0.5, 0.0, 1.0));
}

// zone x > 0 adoucie (x en mètres)
float d_in(float x) {
	return d_edge(x);
}

// SDF d'un rectangle arrondi (centre c, demi-taille b, rayon r)
float d_box(vec2 p, vec2 c, vec2 b, float r) {
	vec2 q = abs(p - c) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// couture à recouvrement : x = distance signée (m, > 0 côté panneau du dessus), t = abscisse (m).
// Ajoute au tissu : bande double épaisseur, arête d'ombre, deux rangs de piqûre.
void d_seam(inout vec3 c, inout float a, inout float h, float x, float t, float k) {
	float band = d_in(x) * d_in(0.02 - x) * k;
	float edge = d_thin(x - 0.02, 0.0016) * k;
	float st = (d_thin(x - 0.005, 0.0008) + d_thin(x - 0.015, 0.0008)) * d_dash(t, 0.0065, 0.6) * k * d_fine;
	float fl = 1.0 - smoothstep(0.3, 0.75, a);
	// tissu : double épaisseur plus sombre ; film : double couche laiteuse (plus claire, plus opaque)
	c = mix(c, mix(c * 0.84, vec3(0.86, 0.88, 0.9), fl * 0.7), band * 0.75);
	a = mix(a, max(a, mix(0.6, 0.45, fl)), band);
	c = mix(c, c * 0.55, edge * 0.85);
	c = mix(c, c * 0.55 + vec3(0.02), st * 0.75);
	h += band * 0.5 + edge * 0.25 + st * 0.15;
}

// bord de renfort piqué (zigzag) : x = distance au bord (m, > 0 dedans)
void d_patch_edge(inout vec3 c, inout float h, float x, float t) {
	float zz = abs(fract(t / 0.009) - 0.5) * 0.008;   // zigzag de 8 mm
	float st = d_thin(x - 0.006 - zz, 0.0008) * d_fine;
	float rim = d_thin(x, 0.0012);
	c = mix(c, c * 0.6, rim * 0.7);
	c = mix(c, c * 0.5 + vec3(0.03), st * 0.7);
	h += rim * 0.3 + st * 0.1;
}

// œillet métal (anneau inox, trou) en p (m), rayon r
void d_grommet(inout vec3 c, inout float a, inout float h, vec2 p, vec2 o, float r) {
	float d = length(p - o);
	float ring = d_in(r - d) * d_in(d - r * 0.55);
	float hole = d_in(r * 0.55 - d);
	float sh = clamp((p.y - o.y) / r, -1.0, 1.0);   // reflet en haut de l'anneau
	vec3 metal = vec3(0.62, 0.64, 0.66) * (0.85 + 0.25 * sh);
	c = mix(c, metal, ring);
	a = mix(a, 1.0, ring);
	h += ring * (1.4 - abs(d - r * 0.78) / r * 2.0);
	c = mix(c, vec3(0.02), hole);
	a = mix(a, 0.0, hole);
	// ombre portée de l'anneau sur la toile
	c *= 1.0 - 0.25 * d_in(r * 1.25 - d) * d_in(d - r) ;
}

// hachures fines (panneau X-ply foncé)
float d_hatch(vec2 p, float per) {
	float t = (p.x * 0.7 + p.y * 0.71) / per;
	float w = max(fwidth(t), 1e-5);
	float l = 1.0 - smoothstep(0.12 - w, 0.12 + w, abs(fract(t) - 0.5));
	return mix(l, 0.24, clamp(w * 2.0 - 0.4, 0.0, 1.0));
}

// trame X-ply (fils à ±60° + fils de chaîne) : intensité 0..1
float d_xply(vec2 p) {
	float a1 = dot(p, vec2(0.5, 0.866)) / 0.016;
	float a2 = dot(p, vec2(-0.5, 0.866)) / 0.016;
	float a3 = p.x / 0.028;
	float l1 = d_thin(fract(a1) - 0.5, 0.035);
	float l2 = d_thin(fract(a2) - 0.5, 0.035);
	float l3 = d_thin(fract(a3) - 0.5, 0.045);
	return clamp(l1 + l2 + l3 * 0.7, 0.0, 1.0);
}

vec4 d_details_h(vec4 col, float u, float v, inout float h) {
	vec3 c = col.rgb;
	float a = col.a;
	vec2 p = d_m(u, v);
	float cw = d_cw(v) * D_CM;          // corde de la rangée (m)
	float film = 1.0 - smoothstep(0.3, 0.75, a);   // 1 = monofilm clair

	// --- coupe tri-radiale -------------------------------------------------------------
	// éventail depuis le point d'écoute (u = 1, v = 0) : v = s (1 - u)
	float fan_top = 0.42;
	float above_fan = d_edge(v - fan_top * (1.0 - u) - 0.004);
	float pid = 0.0;
	for (int i = 0; i < 4; i++) {
		float s = 0.09 + 0.11 * float(i);
		float gy = (v - s * (1.0 - u)) * D_SM;
		float sl = s * D_SM;
		float x = gy * cw / sqrt(cw * cw + sl * sl);
		d_seam(c, a, h, x, p.x, 1.0);
		pid += d_edge(v - s * (1.0 - u));
	}
	// panneaux horizontaux au-dessus de l'éventail, jusqu'à l'éventail de têtière
	float head_zone = d_edge(v - 0.64);
	for (int i = 0; i < 8; i++) {
		float b = 0.12 + 0.07 * float(i) + 0.025 * u;
		float x = (v - b) * D_SM;
		d_seam(c, a, h, x, p.x, above_fan * (1.0 - head_zone));
		pid += d_edge(v - b) * above_fan;
	}
	// éventail de têtière : lignes de u constant (elles convergent vers la tête)
	for (int i = 0; i < 4; i++) {
		float r = 0.2 + 0.2 * float(i) - 0.03 * (v - 0.64);
		float x = (u - r) * cw;
		d_seam(c, a, h, x, p.y, head_zone);
		pid += d_edge(u - r) * head_zone * 3.0;
	}
	// teinte du lot de tissu par panneau (±3 %), un peu moins sur le film
	float jit = d_h(vec2(floor(pid + 0.5), 7.3)) - 0.5;
	c *= 1.0 + jit * 0.06 * (1.0 - film * 0.6);
	// coutures des bandes de monofilm (recouvrement plus visible dans le film)
	if (d_film >= 2) {
		d_seam(c, a, h, ((0.13 - 0.04 * u) - v) * D_SM, p.x, d_edge(0.96 - u));
		d_seam(c, a, h, (v - (0.3 - 0.07 * u)) * D_SM, p.x, d_edge(0.96 - u));
	}
	if (d_film >= 3) {
		d_seam(c, a, h, (v - (0.47 - 0.12 * u)) * D_SM, p.x, d_edge(0.97 - u));
	}

	// --- trame X-ply : visible dans le film (contre-jour), à peine sur le dacron -------------
	float xp = d_xply(p) * d_fine;
	c = mix(c, c * 0.66 + vec3(0.03), xp * mix(0.14, 0.6, film));
	a = mix(a, a + 0.3, xp * film);
	// tissu : grain et marbrure (lots de fils, enduction irrégulière), pas d'aplat parfait
	float mot = d_fbm(p * vec2(1.6, 0.9)) - 0.5;
	float grn = d_h(floor(p * 260.0)) - 0.5;
	c *= 1.0 + (mot * 0.07 + grn * 0.035 * clamp(1.0 - fwidth(p.x) * 160.0, 0.0, 1.0)) * (1.0 - film * 0.5);

	// --- fenêtre de visibilité : coins arrondis, ruban noir piqué --------------------------
	if (d_film >= 1) {
		vec2 q = vec2(p.x, (v - 0.04 * (u - 0.06)) * D_SM);
		float wd = d_box(q, vec2(0.49, 0.33), vec2(0.35, 0.165), 0.07);
		float win = d_in(-wd);
		c = mix(c, vec3(0.9, 0.94, 0.96), win);
		a = mix(a, 0.04, win);
		// trame X-ply bien visible dans la fenêtre
		c = mix(c, vec3(0.55, 0.58, 0.6), xp * win * 0.5);
		a = mix(a, 0.22, xp * win * 0.6);
		float tape = d_in(wd) * d_in(0.024 - wd);
		c = mix(c, vec3(0.07, 0.08, 0.09), tape);
		a = mix(a, 0.97, tape);
		float st = (d_thin(wd - 0.005, 0.0008) + d_thin(wd - 0.019, 0.0008)) * d_dash(q.x + q.y, 0.006, 0.6) * d_fine;
		c = mix(c, vec3(0.34, 0.35, 0.36), st * tape);
		h += tape * 0.6;
	}

	// --- renforts piqués aux coins ---------------------------------------------------------
	// point d'écoute : 3 couches en éventail, du dacron gris clair au noir
	vec2 clew = vec2(D_CM, 0.0);
	vec2 dc = (p - clew) * vec2(1.0, 1.3);
	float rc = length(dc);
	float tc = atan(dc.y, -dc.x) * 0.4;
	for (int i = 0; i < 3; i++) {
		float R = 0.42 - 0.12 * float(i);
		float inside = d_in(R - rc);
		vec3 lay = i == 0 ? mix(c, vec3(0.62, 0.64, 0.66), 0.75) : (i == 1 ? d_trim * 2.2 : d_trim);
		c = mix(c, lay, inside);
		a = mix(a, 0.98, inside);
		h += inside * 0.35;
		d_patch_edge(c, h, R - rc, tc);
	}
	d_grommet(c, a, h, p, clew + vec2(-0.075, 0.055), 0.022);
	d_grommet(c, a, h, p, clew + vec2(-0.175, 0.04), 0.014);
	// têtière : couches horizontales piquées
	for (int i = 0; i < 2; i++) {
		float y0 = (0.915 + 0.03 * float(i)) * D_SM;
		float inside = d_in(p.y - y0);
		vec3 lay = i == 0 ? mix(c, vec3(0.5, 0.52, 0.54), 0.7) : d_trim * 1.3;
		c = mix(c, lay, inside);
		a = mix(a, 0.98, inside);
		h += inside * 0.35;
		d_patch_edge(c, h, p.y - y0, p.x);
	}

	// --- panneau de pied de mât (amure) : hachuré noir, liseré d'accent, étiquette -------------
	float tk_d = (p.x / 0.62 + p.y / 0.15 - 1.0) * 0.14;
	float tack = d_in(-tk_d);
	vec3 tk_c = d_trim * mix(1.0, 1.9, d_hatch(p, 0.012) * d_fine);
	c = mix(c, tk_c, tack);
	a = mix(a, 0.99, tack);
	h += tack * 0.4;
	d_patch_edge(c, h, -tk_d, p.x + p.y);
	float lis = d_thin(tk_d + 0.022, 0.003);
	c = mix(c, d_acc, lis * tack);
	// étiquette d'accent triangulaire dans le coin, avec lignes de texte et 3 carrés
	float tri = d_in(0.075 - p.x * 0.33 - p.y) * d_in(p.x - 0.1) * d_in(p.y - 0.03);
	c = mix(c, d_acc * 0.9, tri);
	float tl = d_thin(fract(p.y / 0.012) - 0.5, 0.14) * d_in(0.06 - p.x * 0.33 - p.y) * d_in(p.x - 0.12);
	c = mix(c, c * 0.35, tl * tri * d_fine);
	for (int i = 0; i < 3; i++) {
		vec2 o = vec2(0.36 + 0.045 * float(i), 0.035);
		float sq = d_in(0.012 - max(abs(p.x - o.x), abs(p.y - o.y)));
		c = mix(c, d_acc, sq * tack);
	}
	d_grommet(c, a, h, p, vec2(0.05, 0.05), 0.016);
	d_grommet(c, a, h, p, vec2(0.045, 0.2), 0.013);

	// --- renfort d'accroche du wishbone (au guindant) -----------------------------------------
	float bd = d_box(p, vec2(0.08, 1.04), vec2(0.17, 0.2), 0.06);
	float bp = d_in(-bd);
	c = mix(c, d_trim * mix(1.0, 1.7, d_hatch(p, 0.012) * d_fine), bp);
	a = mix(a, 0.99, bp);
	h += bp * 0.45;
	d_patch_edge(c, h, -bd, p.x + p.y);
	c = mix(c, d_acc, d_thin(bd + 0.025, 0.003) * bp);
	for (int i = 0; i < 3; i++) {
		vec2 o = vec2(0.17, 0.95 + 0.06 * float(i));
		float sq = d_in(0.014 - max(abs(p.x - o.x), abs(p.y - o.y)));
		c = mix(c, vec3(0.92), sq);
	}

	// --- fourreaux de lattes : piqués des deux côtés, latte en relief, embout et tendeur -------
	for (int i = 0; i < 6; i++) {
		float b = D_BATTENS[i];
		float on = (i >= 4) ? d_edge(u - 0.18) : 1.0;
		float x = (v - b) * D_SM;
		float pk = d_in(0.022 - abs(x)) * on;
		vec3 pc = mix(d_acc * 0.72, d_acc, 0.6 + 0.4 * (1.0 - abs(x) / 0.022));
		c = mix(c, pc, pk);
		a = mix(a, 0.97, pk);
		h += pk * (0.6 + 0.8 * (1.0 - smoothstep(0.0, 0.012, abs(x))));
		float st = (d_thin(abs(x) - 0.017, 0.0007)) * d_dash(p.x, 0.0065, 0.6) * on * d_fine;
		c = mix(c, c * 0.5, st * 0.8);
		float rim = d_thin(abs(x) - 0.023, 0.0011) * on;
		c = mix(c, c * 0.6, rim);
		h += rim * 0.2;
		// embout noir à la chute + tendeur (carré gris troué)
		float dl = cw - p.x;
		float cap = d_in(0.13 - dl) * d_in(0.028 - abs(x)) * on;
		c = mix(c, vec3(0.045, 0.048, 0.05), cap);
		a = mix(a, 1.0, cap);
		h += cap * 0.9;
		float tn = d_in(0.016 - max(abs(dl - 0.065), abs(x)));
		c = mix(c, vec3(0.42, 0.43, 0.44), tn * on);
		c = mix(c, vec3(0.02), d_in(0.005 - length(vec2(dl - 0.065, x))) * on);
		h += tn * 0.5;
		// entrée de latte côté guindant (renfort)
		float ent = d_in(0.09 - p.x) * d_in(0.03 - abs(x)) * ((i >= 4) ? 0.0 : 1.0);
		c = mix(c, d_trim * 1.4, ent);
		a = mix(a, 0.98, ent);
	}

	// --- rubans de chute, bordure, guindant, têtière ------------------------------------------
	float dl2 = cw - p.x;
	float lt = d_in(0.026 - dl2);
	float ft = d_in(0.022 - p.y);
	float lu = d_in(0.03 - p.x);
	float tape = max(max(lt, ft), max(lu, d_edge(v - 0.975)));
	c = mix(c, d_trim, tape);
	a = mix(a, 0.97, tape);
	h += tape * 0.5;
	c = mix(c, vec3(0.3), d_thin(dl2 - 0.017, 0.0007) * d_dash(p.y, 0.0065, 0.6) * d_fine * 0.8);
	c = mix(c, vec3(0.3), d_thin(p.y - 0.014, 0.0007) * d_dash(p.x, 0.0065, 0.6) * d_fine * 0.8);
	c = mix(c, vec3(0.3), d_thin(p.x - 0.022, 0.0007) * d_dash(p.y, 0.0065, 0.6) * d_fine * 0.8);
	// coutures d'assemblage au guindant (fourreau) et petite ombre
	c *= 1.0 - 0.18 * d_in(0.06 - p.x) * d_in(p.x - 0.03);

	// --- plis : partent du point d'écoute (tension), plus marqués près du coin ----------------
	float th = atan(p.y, D_CM - p.x);
	float rr = length(p - clew);
	float wob = d_n(vec2(rr * 2.2, th * 3.0)) * 2.0;
	float cr = sin(th * 46.0 + wob * 3.0);
	float cf = (1.0 - smoothstep(0.4, 2.2, rr)) * smoothstep(0.08, 0.3, rr) * d_fine;
	c *= 1.0 + cr * 0.06 * cf;
	h += cr * 0.5 * cf;
	// plis de tension du renfort de wishbone vers le point d'écoute, et petits froissés partout
	vec2 bt = normalize(clew - vec2(0.1, 1.04));
	float along = dot(p - vec2(0.1, 1.04), bt);
	float across = dot(p - vec2(0.1, 1.04), vec2(-bt.y, bt.x));
	float tw = sin(across * 38.0 + d_n(vec2(along * 1.5, across * 4.0)) * 4.0);
	float twk = smoothstep(0.0, 0.3, along) * (1.0 - smoothstep(0.3, 1.1, abs(across))) * (1.0 - smoothstep(1.2, 2.4, along)) * d_fine;
	c *= 1.0 + tw * 0.035 * twk;
	h += tw * 0.35 * twk;
	float crumple = d_fbm(p * vec2(5.0, 3.0) + 2.0) - 0.5;
	h += crumple * 0.8 * d_fine;
	c *= 1.0 + crumple * 0.03 * d_fine;
	return vec4(c, clamp(a, 0.0, 1.0));
}

vec4 d_details(vec4 col, float u, float v) {
	float h = 0.0;
	return d_details_h(col, u, v, h);
}

vec3 d_ink_for(vec3 under) {
	if (d_ink == 1) return vec3(0.96);
	if (d_ink == 2) return vec3(0.03, 0.035, 0.04);
	if (d_ink == 3) return d_acc;
	float l = dot(under, vec3(0.2126, 0.7152, 0.0722));
	return l > 0.42 ? vec3(0.03, 0.06, 0.08) : vec3(0.96, 0.97, 0.97);
}

// ---------------------------------------------------------------------------
// 18 déc. : les textes (SHOTSAIL, logo, taille, numéro) font partie de la toile. Ils ne sont
// plus un aplat net collé dessus : encre imprimée dans le tissage (densité qui suit les fils,
// bords qui bavent le long des fils), semi-transparente sur le monofilm (la lumière passe
// encore), un peu d'usure (encre qui s'écaille vers le bas de la voile, la chute et le long
// des plis), léger halo d'encre autour des lettres.
// ---------------------------------------------------------------------------
// couverture d'encre : bord adouci et rongé par le grain du tissu (m = masque lu, fwm = sa dérivée, ph = grain 0..1)
float d_cov(float m, float fwm, float ph) {
	float w = max(fwm * 0.75, 0.3);
	float thr = 0.5 + (ph - 0.5) * 0.16;
	float sharp = smoothstep(thr - w, thr + w, m);
	return clamp(sharp * 0.86 + m * 0.14, 0.0, 1.0);
}

// Couleur finale de la toile (rgb) et opacité (a : 1 tissu plein, ~0 monofilm clair).
// front = face où les textes se lisent ; sur l'autre face le numéro de voile est relu à
// l'endroit, un peu plus bas (comme sur les vraies voiles de course).
// h (out) = relief de la toile (couches, coutures, plis), pour la normale de sail.gdshader.
vec4 sail_design_fh(vec2 uv, bool front, out float h) {
	h = 0.0;
	float u = uv.x;
	float v = 1.0 - uv.y;
	vec4 col = d_panels(u, v);
	// monofilm : bande(s) claire(s) (la fenêtre est dessinée avec les détails)
	float fm = d_film_mask(u, v);
	vec4 film = d_film_col(u, v);
	col = mix(col, film, fm);
	col = d_details_h(col, u, v, h);
	// tissage (fils de chaîne et de trame) : s'estompe avec la distance
	vec2 gu = vec2(u * 330.0, v * 580.0);
	float gfw = max(fwidth(gu.x), fwidth(gu.y));
	float wfade = 1.0 - smoothstep(0.18, 0.45, gfw);
	float weave = mix(0.5, 0.5 + 0.5 * sin(gu.x * 6.2832) * sin(gu.y * 6.2832), wfade);
	// marquages : la teinte de l'encre suit ce qu'il y a dessous (auto) ou le choix du joueur
	vec4 mk = texture(d_marks, uv);
	if (!front) {
		mk.a = texture(d_marks, vec2(0.98 - uv.x, uv.y - 0.1)).a;
	}
	// dérivées lues hors de la branche (le mip du masque change l'adoucissement du bord)
	vec4 fwm = fwidth(mk);
	vec4 hm = textureLod(d_marks, uv, 2.6);
	float halo = hm.r + hm.g + hm.a;
	float mx = max(max(mk.r, mk.g), max(mk.b, mk.a));
	if (mx > 0.003 || halo > 0.004) {
		vec3 base = col.a < 0.35 ? vec3(0.9) : col.rgb;
		vec3 ink = d_ink_for(base);
		// grain du tissu le long des bords : l'encre déborde / manque fil par fil
		float ph = d_h(floor(gu)) * 0.55 + d_fbm(vec2(u * 250.0, v * 450.0)) * 0.45;
		// usure : plus forte vers le bas de la voile, la chute, et le long de plis lâches
		float wk = d_wear * (0.3 + 0.7 * (1.0 - smoothstep(0.0, 0.55, v)) + 0.4 * smoothstep(0.7, 1.0, u));
		float patch = d_fbm(vec2(u * 5.0, v * 9.0) + 3.0);
		float fine = d_fbm(vec2(u * 60.0, v * 110.0));
		float crz = d_fbm(vec2(u * 3.0 + v * 0.8, v * 14.0));
		float crease = 1.0 - smoothstep(0.0, 0.05, abs(crz - 0.5));
		float wr = patch * 0.5 + fine * 0.5 + crease * 0.16;
		float loss = smoothstep(1.0 - wk * 0.6, 1.0 - wk * 0.6 + 0.22, wr);
		float keep = 1.0 - 0.42 * loss;
		// densité d'encre : plus chargée sur la crête des fils
		float dens_k = keep * mix(0.94, 1.0, weave);
		vec3 inkc = ink * mix(0.94, 1.04, weave);
		// opacité visée : tissu = quasi plein, monofilm = encre translucide (la lumière passe)
		float tgt = col.a < 0.35 ? 0.7 : 0.98;
		float dn;
		float cr = d_cov(mk.r, fwm.r, ph) * dens_k;
		float cg = d_cov(mk.g, fwm.g, ph) * dens_k;
		float cb = d_cov(mk.b, fwm.b, ph) * dens_k;
		float ca = d_cov(mk.a, fwm.a, ph) * dens_k;
		// léger halo d'encre qui a bavé dans le tissu juste autour des lettres
		float hl = clamp(halo * 0.9, 0.0, 1.0) * (1.0 - max(max(cr, cg), ca));
		col.rgb *= 1.0 - 0.07 * hl;
		dn = cr;
		col.rgb = mix(col.rgb, inkc, smoothstep(0.0, 0.4, dn));
		col.a = mix(col.a, tgt, dn);
		dn = cg;
		col.rgb = mix(col.rgb, inkc, smoothstep(0.0, 0.4, dn));
		col.a = mix(col.a, tgt + 0.02, dn);
		dn = cb;
		col.rgb = mix(col.rgb, vec3(0.97) * mix(0.93, 1.03, weave), smoothstep(0.0, 0.4, dn));
		col.a = mix(col.a, 0.98, dn);
		dn = ca;
		col.rgb = mix(col.rgb, inkc, smoothstep(0.0, 0.4, dn));
		col.a = mix(col.a, tgt + 0.02, dn);
	}
	// la toile elle-même : trame discrète sur le dacron, salissure légère vers le bas et la chute
	float fab = smoothstep(0.5, 0.9, col.a);
	col.rgb *= 1.0 + (weave - 0.5) * 0.07 * fab;
	float dirt = d_fbm(vec2(u * 7.0, v * 12.0) + 11.0);
	float dk = d_wear * 0.09 * ((1.0 - smoothstep(0.0, 0.3, v)) * 0.8 + smoothstep(0.85, 1.0, u) * 0.4) * smoothstep(0.35, 0.8, dirt);
	col.rgb = mix(col.rgb, col.rgb * vec3(0.9, 0.88, 0.82), dk * fab * 6.0);
	// blancs un peu jaunis par le soleil, traces d'eau séchée (auréoles) sur le bas de la voile
	vec2 pm = d_m(u, v);
	float lw = dot(col.rgb, vec3(0.2126, 0.7152, 0.0722));
	col.rgb = mix(col.rgb, col.rgb * vec3(1.0, 0.975, 0.9), d_wear * 0.35 * smoothstep(0.55, 0.9, lw) * fab);
	float wn = d_n(pm * 3.1 + 5.0);
	float ring = d_thin(wn - 0.74, 0.012) * (1.0 - smoothstep(0.2, 0.6, v));
	col.rgb *= 1.0 - 0.07 * ring * d_wear * d_fine;
	float sl = dot(col.rgb, vec3(0.2126, 0.7152, 0.0722));
	col.rgb = mix(vec3(sl), col.rgb, sail_sat) * vec3(0.97, 0.965, 0.95);
	return col;
}

vec4 sail_design_f(vec2 uv, bool front) {
	float h;
	return sail_design_fh(uv, front, h);
}

vec4 sail_design(vec2 uv) {
	return sail_design_f(uv, true);
}


// --- Voile SHOT WAVE : toile peinte d'après la photo de référence (tools/paint_wave.py) --------
// Repère « photo » : x = distance au guindant (0..640 px), y = hauteur photo (40..1460).
// w_alb : couleur + A = part de tissu (0 = film transparent, fenêtre) ; w_nr : R,G = normale,
// B = rugosité ; w_digits : atlas « 0123456789. » pour la taille de la voile.
uniform bool w_on = false;
uniform sampler2D w_alb : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D w_nr : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D w_digits : filter_linear_mipmap, repeat_disable;
uniform ivec2 w_size = ivec2(5, 6);
uniform vec3 w_lime : source_color = vec3(0.34, 0.42, 0.07);

vec2 wave_tc(vec2 pw) {
	return clamp(vec2(1.0 - pw.x / 640.0, (pw.y - 40.0) / 1420.0), vec2(0.001), vec2(0.999));
}

// taille « 5.6 » : centre c, angle (rad, sens horaire vu du côté lisible), hauteur h (px photo)
float wave_num(vec2 pw, vec2 c, float ang, float h) {
	vec2 d = vec2(-(pw.x - c.x), pw.y - c.y);
	float cs = cos(ang);
	float sn = sin(ang);
	vec2 q = vec2(d.x * cs + d.y * sn, -d.x * sn + d.y * cs);
	float cw = h * 0.62;
	float fx = q.x / cw + 1.5;
	float fy = q.y / h + 0.5;
	if (fx < 0.0 || fx >= 3.0 || fy < 0.0 || fy > 1.0) return 0.0;
	int idx = int(floor(fx));
	int gl = idx == 0 ? w_size.x : (idx == 1 ? 10 : w_size.y);
	return texture(w_digits, vec2((float(gl) + fract(fx)) / 11.0, fy)).r;
}

vec4 wave_alb(vec2 pw) {
	vec4 t = texture(w_alb, wave_tc(pw));
	float n1 = wave_num(pw, vec2(80.0, 92.0), -0.42, 30.0);      // en tête, sur le bleu
	t = mix(t, vec4(w_lime, 1.0), n1);
	float n2 = wave_num(pw, vec2(372.0, 1180.0), 0.1, 30.0);      // sur la bande noire du bas
	t = mix(t, vec4(0.3, 0.31, 0.33, 1.0), n2);
	float n3 = wave_num(pw, vec2(47.0, 1338.0), -1.4, 9.0);        // petit, sur le panneau d'amure
	t = mix(t, vec4(0.02, 0.025, 0.015, 1.0), n3);
	return t;
}
