shader_type spatial;
render_mode diffuse_burley, fog_disabled;
#include "res://shaders/cloud_field.gdshaderinc"
// Montagne volcanique lointaine de Hookoka : pentes vertes, arêtes plus sombres, roche sur les
// pentes raides, bleuie par la distance (brume faite ici : le brouillard de profondeur du ciel
// l'effacerait complètement à 4-6 km).

uniform vec3 green_lo : source_color = vec3(0.2, 0.33, 0.12);
uniform vec3 green_hi : source_color = vec3(0.13, 0.24, 0.1);
uniform vec3 dry_col : source_color = vec3(0.5, 0.45, 0.26);
uniform vec3 rock_col : source_color = vec3(0.2, 0.19, 0.17);
uniform vec3 haze_col : source_color = vec3(0.55, 0.68, 0.82);
uniform float haze_dist = 11000.0;
uniform float haze_max = 0.55;
// assombrit la montagne (remi : plus foncée)
uniform float bright = 0.66;
// saturation finale (verts, terre rouge et roche ensemble)
uniform float final_sat = 0.7;
// ombres portées des crêtes : marche vers le soleil sur la carte de hauteurs du maillage
// (posée par terrain._far_shadow_tex, en coordonnées du maillage) ; suit l'heure du jeu
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec4 height_rect = vec4(-8900.0, -7300.0, 8200.0, 8600.0);
uniform float shadow_k = 0.0;
// direction vers le soleil (monde), recopiée de la lumière du jeu par far_clouds.gd
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.3);
// part de lumière restante à l'ombre (ciel compris : l'ombre assombrit tout)
uniform float shadow_floor = 0.5;
uniform float haze_glow = 1.0;
// texture peinte par Meshy (retexture du maillage, UV vues de dessus) : plaquée sur
// paint_rect (x, z, largeur, profondeur en m) ; sans texture, couleurs procédurales seules
uniform sampler2D paint_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 paint_rect = vec4(-8020.0, -5300.0, 7320.0, 4800.0);
uniform float paint_k = 0.0;
uniform float paint_sat = 0.85;
uniform float paint_con = 1.3;
uniform vec3 paint_tint : source_color = vec3(0.66, 0.84, 0.66);
// Nuages DEVANT la montagne : le ciel est dessiné derrière la géométrie, donc un nuage plus proche
// que le versant serait coupé net par la silhouette (il aurait l'air de traverser la montagne).
// On refait ici la même couche (cloud_field.gdshaderinc, mêmes uniforms recopiés du ciel par
// far_sync.gd) mais seulement entre la caméra et le fragment. Mêmes couleurs que le ciel.
uniform vec3 cloud_lit : source_color = vec3(0.84, 0.86, 0.88);
uniform vec3 cloud_shade : source_color = vec3(0.36, 0.4, 0.45);
uniform vec3 zenith : source_color = vec3(0.25, 0.47, 0.72);
uniform vec3 horizon : source_color = vec3(0.70, 0.79, 0.85);
uniform vec3 sun_col : source_color = vec3(1.0, 0.95, 0.88);
uniform float clouds_on = 1.0;
uniform float sun_vis = 1.0;
uniform float mist_len = 0.8;   // km : longueur du fondu des nuages contre le versant
uniform float front_k : hint_range(0.0, 1.0) = 1.0;   // 0 coupe les nuages devant la montagne
// terre rouge à nu sur les pentes raides (taches façon Na Pali)
uniform vec3 soil_col : source_color = vec3(0.45, 0.2, 0.11);
// roche brune des versants raides (falaises, parois des ravines)
uniform vec3 face_col : source_color = vec3(0.3, 0.22, 0.15);

varying vec3 wp;
varying vec3 wn;
varying vec3 lp;   // position dans le maillage : texture et taches suivent la 2e montagne (copie tournée)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lp = VERTEX;
}

float sun_shadow(vec3 p0, vec3 ll) {
	// pas qui grandissent (15 à ~1 600 m), ombre adoucie selon la marge au-dessus du relief
	float vis = 1.0;
	float t = 40.0;
	for (int i = 0; i < 22; i++) {
		vec3 p = p0 + ll * t;
		vec2 uv = (p.xz - height_rect.xy) / height_rect.zw;
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 || p.y > 900.0) break;
		float h = texture(height_tex, uv).r;
		vis = min(vis, clamp((p.y - h + 8.0) / (t * 0.08), 0.0, 1.0));
		if (vis <= 0.0) break;
		t *= 1.27;
	}
	return vis;
}

float mhg(float c, float g) {
	float g2 = g * g;
	return (1.0 - g2) / pow(1.0 + g2 - 2.0 * g * c, 1.5);
}
float mphase(float cs, float k) {
	return mix(mhg(cs, 0.72 * k), mhg(cs, -0.22 * k), 0.3);
}

void fragment() {
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float n = vnoise(lp.xz * 0.004) * 0.6 + vnoise(lp.xz * 0.02) * 0.4;
	// plaine côtière plus sèche, versants verts, sommets plus sombres (forêt humide)
	vec3 c = mix(dry_col, green_lo, smoothstep(30.0, 160.0, lp.y + n * 60.0));
	c = mix(c, green_hi, smoothstep(300.0, 800.0, lp.y));
	c *= 0.85 + 0.3 * n;
	// ravines et parois : roche sombre
	c = mix(c, rock_col, smoothstep(0.45, 0.75, slope) * 0.7);
	if (paint_k > 0.0) {
		vec2 puv = (lp.xz - paint_rect.xy) / paint_rect.zw;
		vec3 p = texture(paint_tex, puv).rgb;
		// vert olive de Meshy poussé vers un vert de forêt humide, sans changer ses ravines
		float l = dot(p, vec3(0.3, 0.59, 0.11));
		p = mix(vec3(l), p, paint_sat) * paint_tint;
		// ravines plus marquées (contraste autour du vert moyen)
		p = max(mix(vec3(0.16, 0.22, 0.12), p, paint_con), vec3(0.0));
		p *= 0.9 + 0.2 * n;
		float soil = smoothstep(0.12, 0.42, slope) * smoothstep(0.36, 0.6, vnoise(lp.xz * 0.0032 + 40.0) * 0.7 + vnoise(lp.xz * 0.011) * 0.3);
		p = mix(p, soil_col * (0.8 + 0.4 * n), soil * 0.7 * smoothstep(40.0, 120.0, lp.y));
		p = mix(p, face_col * (0.85 + 0.3 * n), smoothstep(0.25, 0.6, slope) * 0.45);
		// bord sous l'eau / hors du rectangle : retour au procédural
		float inside = step(0.0, puv.x) * step(puv.x, 1.0) * step(0.0, puv.y) * step(puv.y, 1.0);
		c = mix(c, p, paint_k * inside * smoothstep(-36.0, -26.0, lp.y));
	}
	// brume de distance : vert-bleu, jamais complètement effacée
	float dist = length(CAMERA_POSITION_WORLD - wp);
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, final_sat);
	if (shadow_k > 0.0) {
		vec3 ll = normalize(inverse(mat3(MODEL_MATRIX)) * normalize(sun_dir));
		float sh = ll.y > 0.02 ? sun_shadow(lp, ll) : 0.0;
		// versant opposé au soleil déjà sombre par l'éclairage : l'ombre portée compte surtout ailleurs
		c *= mix(1.0, mix(shadow_floor, 1.0, sh), shadow_k);
	}
	// perspective aérienne : la couleur tend vers l'horizon du ciel (haze_col, recopiée du ciel
	// par far_clouds.gd), plus épaisse au ras de l'eau ; jamais totalement effacée
	float hz = 1.0 - exp(-dist / haze_dist);
	hz += (1.0 - hz) * 0.18 * exp(-max(wp.y, 0.0) / 180.0);
	hz = min(hz * (1.0 - 0.2 * smoothstep(200.0, 900.0, wp.y)), haze_max);
	vec3 alb = c * bright * (1.0 - hz);
	vec3 emi = haze_col * hz * haze_glow;
	// nuages entre la caméra et le versant (même champ que le ciel)
	vec3 cl_L = vec3(0.0);
	float cl_T = 1.0;
	if (clouds_on > 0.5 && front_k > 0.0) {
		vec3 cam = CAMERA_POSITION_WORLD * 0.001;
		vec3 dv = wp - CAMERA_POSITION_WORLD;
		float dkm = length(dv) * 0.001;
		vec3 d = dv / max(length(dv), 0.001);
		if (d.y > 0.004) {
			float yy = max(d.y, 0.012);
			float t0 = cloud_base / yy;
			float t1 = min(min(cloud_top / yy, t0 + 4.5), dkm);
			if (t1 > t0) {
				const int N = 14;
				float stp = (t1 - t0) / float(N);
				vec3 drift = cloud_drift() + vec3(cam.x, 0.0, cam.z);
				vec3 ld = normalize(sun_dir);
				float cs = dot(d, ld);
				float sunk = mix(0.3, 1.0, sun_vis);
				float ph0 = mphase(cs, 1.0);
				float ph1 = mphase(cs, 0.5);
				float ph2 = mphase(cs, 0.25);
				vec3 shade_w = mix(cloud_shade, cloud_lit, 0.04);
				vec3 amb_top = mix(shade_w, cloud_lit, 0.9);
				float low = 1.0 - smoothstep(0.08, 0.42, ld.y);
				vec3 cool = mix(zenith, vec3(dot(horizon, vec3(0.333))), 0.45) * 1.15;
				shade_w = mix(shade_w, cool * 0.5, low * 0.9);
				amb_top = mix(amb_top, cool + cloud_lit * 0.12, low * 0.7);
				vec3 sun_tint = sun_col * mix(vec3(1.0), cloud_lit, 0.2);
				for (int i = 0; i < N; i++) {
					float t = t0 + (float(i) + 0.5) * stp;
					vec3 p = vec3(0.0, cam.y, 0.0) + d * t;
					float h;
					float dn = cloud_coarse(p, drift, h);
					if (dn <= 0.002) continue;
					dn = cloud_erode(p, drift, dn, h, t * 0.0012);
					if (dn <= 0.002) continue;
					float hh;
					float od = (cloud_coarse(p + ld * 0.16, drift, hh) * 0.3 + cloud_coarse(p + ld * 0.5, drift, hh) * 0.7) * SIGMA * 1.5;
					float beer = exp(-od) * ph0 + 0.5 * exp(-od * 0.5) * ph1 + 0.25 * exp(-od * 0.25) * ph2;
					float powder = 1.0 - exp(-dn * 7.0);
					vec3 sunl = sun_tint * beer * mix(0.5, 1.0, powder) * sunk * mix(1.9, 2.3, low);
					vec3 amb = mix(shade_w * 0.62, amb_top, pow(clamp(h, 0.0, 1.0), 0.8));
					vec3 S = amb + sunl;
					S = mix(vec3(dot(S, vec3(0.333))), S, mix(0.7, 0.95, low));
					S = mix(horizon, S, exp(-t * 0.04));
					// le nuage s'effiloche au contact du versant (la montagne sort du nuage, pas de coupe franche)
					dn *= smoothstep(0.0, mist_len, dkm - t);
					float a = 1.0 - exp(-dn * SIGMA * stp);
					cl_L += cl_T * a * S;
					cl_T *= 1.0 - a;
					if (cl_T < 0.02) break;
				}
				// le versant plus proche que le début de la couche n'est pas touché ; fondu en fin de segment
				cl_T = mix(1.0, cl_T, front_k);
				cl_L *= front_k;
			}
		}
	}
	ALBEDO = alb * cl_T;
	EMISSION = emi * cl_T + cl_L;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
