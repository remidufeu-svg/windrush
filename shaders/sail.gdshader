shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Toile de voile (monofilm + dacron) vue en contre-jour. Plus de texture peinte : le décor
// est calculé ici (sail_design.gdshaderinc), personnalisable dans CUSTOM.
// - Ce qu'on voit à travers le monofilm (alpha bas de la texture) est lu dans l'image
//   derrière, adouci, et sa luminance est compressée : le soleil derrière la voile devient
//   une grande lueur diffuse au lieu d'un disque cramé « collé » sur la toile.
// - Le tissu coloré laisse passer une lumière diffuse teintée (translucidité), large et
//   douce, plus forte quand on regarde vers le soleil à travers la toile.

// décor procédural (motif, couleurs, monofilm, marquages) : sail_design.gdshaderinc
#include "res://shaders/sail_design.gdshaderinc"
uniform sampler2D weave_n : hint_normal, filter_linear_mipmap, repeat_enable;
// 16 déc. : la mer est dans la passe transparente, donc absente de screen_tex (on y voit le
// fond). Derrière le film, tout ce qui est sous le plan d'eau est remplacé par une couleur de mer.
uniform float sea_y = 0.0;
uniform vec3 sea_col : source_color = vec3(0.035, 0.13, 0.14);
uniform vec3 sea_haze : source_color = vec3(0.30, 0.33, 0.35);
uniform float weave_k = 1.0;
uniform float relief_k = 0.0012;   // 21 déc. : force du relief de la toile (sail_design_fh)
uniform float rough = 0.32;
uniform float spec = 0.65;
uniform vec3 back_tint : source_color = vec3(0.78, 0.76, 0.72);
uniform float trans_k = 2.1;     // translucidité du tissu (lumière du soleil qui traverse)
uniform float refr = 0.008;       // déformation de ce qu'on voit à travers la toile
uniform float clear_lod = 1.6;    // netteté à travers le monofilm (mip de l'image)
uniform float glow_lod = 4.5;     // étalement de la lumière forte à travers la toile
uniform float trans_max = 1.25;   // luminance max transmise (au-delà : compression douce)
// 16 déc. (photoréalisme) : le monofilm est brillant (reflets nets du ciel), le dacron reste
// mat ; les couleurs de la toile sont un peu moins saturées (teintes réelles, soleil dessus)
uniform float film_rough = 0.14;
uniform float film_gloss = 1.6;    // spéculaire du monofilm par rapport au tissu
// 22 déc. : fenêtre de la WAVE = bâche plastique laiteuse
uniform float win_alpha : hint_range(0.0, 1.0) = 0.52;   // opacité du film (0 = verre, 1 = opaque)
uniform vec3 win_tint : source_color = vec3(0.86, 0.90, 0.93);
uniform float win_glow = 0.10;      // léger auto-éclairage blanc (diffusion)
uniform float win_scatter = 0.85;   // lumière diffuse des deux côtés (film qui diffuse)
uniform float win_wrinkle = 0.07;   // amplitude des rides

varying vec2 v_win;              // coordonnées photo du sommet (fenêtre WAVE)
varying float v_fabric;           // 1 = tissu plein, 0 = monofilm clair
varying float v_rough;
varying vec3 v_alb;              // couleur de la toile, pour teinter la lumière transmise (light)

float soft_l(float x, float knee, float mx) {
	if (x <= knee) return x;
	float e = x - knee;
	float r = mx - knee;
	return knee + e / (1.0 + e / r);
}

vec3 soft_rgb(vec3 c, float knee, float mx) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	if (l <= knee) return c;
	return c * (soft_l(l, knee, mx) / l);
}

#include "res://shaders/foot_shift.gdshaderinc"

void vertex() {
	VERTEX = foot_shifted(VERTEX);
	v_win = vec2(UV.x * 1000.0, UV.y * 1500.0);
}

void fragment() {
	vec4 a;
	if (w_on) {
		// SHOT WAVE : toile peinte (couleur, transparence, relief, brillance)
		a = wave_alb(v_win);
		vec3 nr = texture(w_nr, wave_tc(v_win)).rgb;
		// 22 déc. (remi) : la fenêtre est une bâche plastique laiteuse : légères rides larges
		// (basse fréquence, pas de scintillement), rugosité plus haute = reflets doux
		float film = 1.0 - smoothstep(0.25, 0.9, a.a);
		vec2 rid = vec2(sin(v_win.x * 0.019 + sin(v_win.y * 0.011) * 2.3),
				sin(v_win.y * 0.015 + sin(v_win.x * 0.009) * 2.1)) * win_wrinkle * film;
		NORMAL_MAP = vec3(clamp(1.0 - nr.r + rid.x, 0.0, 1.0), clamp(nr.g + rid.y, 0.0, 1.0), 1.0);
		NORMAL_MAP_DEPTH = 1.0;
		v_rough = mix(nr.b, 0.42, film);
	} else {
		// 21 déc. : relief de la toile (coutures, renforts, fourreaux, plis) donné par le décor
		// (h de sail_design_fh), converti en pente le long des UV par les dérivées d'écran
		float dh;
		a = sail_design_fh(UV, FRONT_FACING, dh);
		vec2 duvx = dFdx(UV);
		vec2 duvy = dFdy(UV);
		float dhx = dFdx(dh);
		float dhy = dFdy(dh);
		float det = duvx.x * duvy.y - duvx.y * duvy.x;
		vec2 g = vec2(0.0);
		if (abs(det) > 1e-14) {
			g = vec2(dhx * duvy.y - dhy * duvx.y, dhy * duvx.x - dhx * duvy.x) / det;
		}
		vec3 wn = texture(weave_n, UV2).rgb * 2.0 - 1.0;
		wn.xy *= weave_k;
		wn.xy += clamp(vec2(-g.x, g.y) * relief_k, vec2(-0.8), vec2(0.8));
		NORMAL_MAP = normalize(wn) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 1.0;
		v_rough = mix(film_rough, rough, a.a);
	}
	v_alb = a.rgb;
	ROUGHNESS = v_rough;
	SPECULAR = 0.5 * spec * mix(film_gloss, 1.0, a.a);
	float tr = 1.0 - a.a;
	v_fabric = a.a;
	// (saturation et blanc cassé de la toile : sail_sat dans sail_design.gdshaderinc)
	if (w_on) {
		// SHOT WAVE (remi 19 déc.) : la fenêtre est un vrai film clair. Plus de copie d'écran dedans
		// (elle montrait une mer sombre et des silhouettes décalées) : la toile est simplement
		// transparente à cet endroit, on voit la vraie scène derrière, avec un très léger voile.
		// 22 déc. (remi) : "pas du verre clair, une bâche plastique légèrement opaque, blanchâtre,
		// qui diffuse la lumière". Fenêtre = film laiteux : albedo blanc bleuté, alpha partiel
		// (win_alpha, la trame X-ply l'augmente un peu), la scène derrière reste devinée ;
		// la lumière diffuse est ajoutée dans light(). Encre et bandes pleines restent opaques.
		float filmw = 1.0 - smoothstep(0.25, 0.9, a.a);
		ALBEDO = mix(a.rgb, win_tint, filmw);
		EMISSION = win_tint * win_glow * filmw;
		ALPHA = clamp(max(win_alpha + 0.3 * a.a, smoothstep(0.3, 0.95, a.a)), 0.0, 1.0);
	} else {
		// 20 déc. (remi) : toutes les voiles, la fenêtre se lit « proprement » comme sur la WAVE :
		// plus de copie d'écran (mer sombre, silhouettes décalées), le monofilm est transparent
		// et on voit la vraie scène derrière, avec un très léger voile laiteux ; le tissu reste plein.
		ALBEDO = mix(vec3(0.62, 0.68, 0.72), a.rgb, a.a);
		EMISSION = vec3(0.0);
		ALPHA = mix(0.07, 1.0, smoothstep(0.0, 0.9, a.a));
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR * ATTENUATION / PI;
	DIFFUSE_LIGHT += lc * max(ndl, 0.0);
	// translucidité : soleil derrière la toile -> lumière diffuse teintée par le tissu.
	// Lobe très large (pas de spot) : un peu plus fort quand l'oeil, la toile et le
	// soleil sont alignés, mais toute la face s'éclaire.
	float back = max(-ndl, 0.0);
	float al = max(dot(-VIEW, LIGHT), 0.0);
	float lobe = 0.45 + 0.55 * al * al * al;
	float thick = mix(0.35, 1.0, v_fabric);   // le monofilm absorbe/diffuse moins qu'un dacron
	float tk = trans_k;
	vec3 tint_t = back_tint;
	float hot_k = 1.6;
	if (w_on) {
		// SHOT WAVE (19 déc.) : contre-jour lisible. Le film X-ply (alpha ~0,4-0,6) laisse passer
		// beaucoup de lumière, les coutures, lattes et bandes noires (alpha ~1) en laissent peu :
		// la toile devient un vitrail dont on lit la structure, au lieu d'un aplat blanc cramé.
		thick = mix(1.0, 0.22, smoothstep(0.3, 1.0, v_fabric));
		tk = trans_k * 0.24;
		hot_k = 0.4;
		tint_t = pow(clamp(v_alb, vec3(0.0), vec3(1.0)), vec3(0.8)) * 1.1;   // la lumière sort teintée par la toile
	}
	DIFFUSE_LIGHT += lc * tint_t * tk * thick * (0.25 + 0.75 * back) * lobe;
	if (w_on) {
		// film laiteux : diffuse la lumière du soleil des deux faces (halo doux, pas de verre)
		float filmd = 1.0 - smoothstep(0.25, 0.9, v_fabric);
		DIFFUSE_LIGHT += lc * win_tint * win_scatter * filmd * (0.35 + 0.65 * abs(ndl));
	}
	// le soleil juste derrière : lueur large et douce autour de son axe (pas un disque)
	float hot = pow(al, w_on ? 40.0 : 24.0);
	DIFFUSE_LIGHT += lc * tint_t * hot * back * hot_k * thick;
	// reflet spéculaire GGX sur la face éclairée seulement
	if (ndl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float ndh = max(dot(NORMAL, h), 0.0);
		float ndv = max(dot(NORMAL, VIEW), 1e-3);
		float r2 = max(v_rough * v_rough, 0.02);
		float a2 = r2 * r2;
		float dd = ndh * ndh * (a2 - 1.0) + 1.0;
		float D = a2 / (PI * dd * dd);
		float k = r2 * 0.5;
		float vis = 0.25 / ((ndl * (1.0 - k) + k) * (ndv * (1.0 - k) + k));
		float f0 = 0.08 * spec * 0.5 * mix(film_gloss, 1.0, v_fabric);
		float f = f0 + (1.0 - f0) * pow(1.0 - max(dot(h, VIEW), 0.0), 5.0);
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * D * vis * f * ndl * SPECULAR_AMOUNT;
		if (w_on) {
			// SHOT WAVE (19 déc.) : second lobe large (film brillant, plis) : le soleil laisse de
			// longues traînées douces sur la toile froissée, en plus du reflet net
			float r3 = 0.5;
			float a3 = r3 * r3 * r3 * r3;
			float d3 = ndh * ndh * (a3 - 1.0) + 1.0;
			float D3 = a3 / (PI * d3 * d3);
			float f3 = 0.05 + 0.95 * pow(1.0 - max(dot(h, VIEW), 0.0), 5.0);
			SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * D3 * vis * f3 * ndl * (1.0 - 0.6 * v_fabric) * 1.4;
		}
	}
}
