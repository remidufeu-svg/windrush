shader_type spatial;
render_mode diffuse_burley, fog_disabled;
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
// sommets dans les nuages (même couleurs/couverture que le ciel, posées par far_clouds.gd)
uniform vec3 cloud_lit : source_color = vec3(0.84, 0.86, 0.88);
uniform vec3 cloud_shade : source_color = vec3(0.36, 0.4, 0.45);
uniform float cover = 0.5;
uniform float clouds_on = 1.0;
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float wind_ms = 6.0;
uniform float cloud_base = 550.0;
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
	// nappe nuageuse qui avale le haut des versants, par amas qui dérivent avec le vent
	vec2 drift = wind_dir * TIME * wind_ms * 0.35;
	vec2 cq = (wp.xz + drift) * 0.0011;
	float cn = vnoise(cq) * 0.55 + vnoise(cq * 2.3 + 5.1) * 0.3 + vnoise(cq * 5.2 + 1.7) * 0.15;
	float cov = mix(0.3, 0.9, clamp(cover, 0.0, 1.0));
	float ck = smoothstep(cloud_base - 140.0, cloud_base + 170.0, wp.y + cn * 120.0);
	float thr = 0.66 - cov * 0.3;
	ck *= smoothstep(thr - 0.1, thr + 0.1, cn) * clouds_on;
	vec3 ccol = mix(cloud_shade, cloud_lit, 0.45 + 0.45 * cn);
	ALBEDO = mix(alb, vec3(0.0), ck);
	EMISSION = mix(emi, mix(ccol, haze_col * haze_glow, hz * 0.6), ck);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
