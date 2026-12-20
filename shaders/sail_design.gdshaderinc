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

// coutures, lattes, rubans, renforts (repris de l'ancienne peinture CPU)
vec4 d_details(vec4 col, float u, float v) {
	vec3 c = col.rgb;
	float a = col.a;
	// coutures horizontales fines entre panneaux
	float sh = d_line(fract(v * 22.0 - u * 1.2) - 0.5, 0.009) * step(0.2, a);
	c = mix(c, c * 0.88, sh);
	a = max(a, mix(a, 0.6, sh));
	// renforts verticaux qui croisent les lattes
	for (int i = 0; i < 3; i++) {
		float tu = (i == 0) ? 0.3 : ((i == 1) ? 0.52 : 0.72);
		float k = d_line(u - tu - 0.04 * v, 0.0045) * d_edge(v - 0.04) * d_edge(0.93 - v);
		c = mix(c, c * vec3(0.72, 0.74, 0.76), k);
		a = max(a, mix(a, 0.75, k));
	}
	// fourreaux de lattes sur toute la corde (couleur d'accent), les deux du haut partent à 20 %
	for (int i = 0; i < 6; i++) {
		float b = D_BATTENS[i];
		float on = (i >= 4) ? d_edge(u - 0.18) : 1.0;
		float d = v - b;
		float sleeve = d_line(d, 0.0095) * on;
		float core = d_line(d, 0.0075) * on;
		float rim = d_line(d, 0.012) * on * (1.0 - sleeve);
		c = mix(c, c * 0.7, rim);
		a = max(a, mix(a, 0.85, rim));
		c = mix(c, mix(d_acc * 0.7, d_acc, core), sleeve);
		a = mix(a, 0.97, sleeve);
		// tendeurs qui dépassent à la chute
		float t = d_line(d, 0.006) * d_edge(u - 0.975);
		c = mix(c, vec3(0.05, 0.05, 0.06), t);
		a = mix(a, 1.0, t);
	}
	// ruban de chute et de bordure
	float tape = max(d_edge(u - 0.986), d_edge(0.008 - v));
	tape = max(tape, d_edge(v - 0.975));
	c = mix(c, d_trim, tape);
	a = mix(a, 0.96, tape);
	// renforts : point d'écoute, amure (dacron superposé)
	float clew_d = length(vec2(1.0 - u, v * 0.5));
	float rk = mix(0.35, 0.7, d_edge(0.07 - clew_d)) * d_edge(0.11 - clew_d);
	rk = max(rk, 0.8 * d_edge(0.07 - u) * d_edge(0.06 - v));
	c = mix(c, d_trim, rk);
	a = mix(a, 0.96, rk);
	return vec4(c, a);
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
vec4 sail_design_f(vec2 uv, bool front) {
	float u = uv.x;
	float v = 1.0 - uv.y;
	vec4 col = d_panels(u, v);
	// monofilm : bande(s) claire(s) + fenêtre de visibilité près du mât
	float fm = d_film_mask(u, v);
	vec4 film = d_film_col(u, v);
	col = mix(col, film, fm);
	if (d_film >= 1) {
		vec2 w = d_window(u, v, 0.06, 0.36, 0.035, 0.105);
		col = mix(col, vec4(0.9, 0.94, 0.96, 0.04), w.x);
		col = mix(col, vec4(0.12, 0.14, 0.15, 0.95), w.y);
	}
	col = d_details(col, u, v);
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
	float sl = dot(col.rgb, vec3(0.2126, 0.7152, 0.0722));
	col.rgb = mix(vec3(sl), col.rgb, sail_sat) * vec3(0.97, 0.965, 0.95);
	return col;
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
