shader_type spatial;
// shadows_disabled : le contre-jour (BACKLIGHT) faisait ressortir le grain de la carte d'ombre sur le vinyle
render_mode shadows_disabled;
// Vinyle gonflable, toiles et pont TIDE BULL (anneaux, murets, banderoles, tremplins) : fronces de pression le long des
// soudures, trame enduite, coutures, logo imprime, algues et eau a la flottaison.
// COLOR.rgb = teinte (sRGB). COLOR.a = matiere : 1 vinyle, 0.88 argent, 0.7 impression,
// 0.5 pont antiderapant, 0.2 sangle / caoutchouc.
// UV = metres (le long, en travers). UV2.x = abscisse en panneaux (entier = soudure), UV2.y = longueur
// d'un panneau (0 = pas de soudure, -1 = toile mate, -2 = pochoir). Impression : UV2.x 0 = logo
// (canal R), 1 = mot TIDE BULL (canal G). Pont : UV2.x = distance a la levre, UV2.y = -demi-largeur.
uniform sampler2D pvc_nr : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D logo : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform float water_y = 0.0;   // flottaison dans le repere de l'objet (m) ; -100 = en l'air
varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	float kind = COLOR.a;
	vec3 c = lin(COLOR.rgb);
	float dist = length(VERTEX);
	float bk = 1.0 - smoothstep(16.0, 85.0, dist);
	vec3 t = texture(pvc_nr, UV * 0.27).rgb;
	vec2 n = (t.xy - 0.5) * 0.34;
	float rough = 0.44 + (t.z - 0.5) * 0.35;
	float metal = 0.0;
	float spec = 0.5;
	float back = 0.06;
	// soudure la plus proche : bande thermocollee, piqure, fronces perpendiculaires
	float d = UV2.y > 0.0 ? (0.5 - abs(fract(UV2.x) - 0.5)) * UV2.y : 9.0;
	if (d < 0.6 && bk > 0.0) {
		vec3 w = texture(pvc_nr, vec2(UV.x * 0.22 + floor(UV2.x + 0.5) * 0.37, UV.y * 1.35)).rgb;
		float k = exp(-d * 5.5);
		n += (w.xy - 0.5) * vec2(0.35, 1.7) * k;
	}
	float px = max(fwidth(UV2.x) * UV2.y, 0.001);
	float weld = 1.0 - smoothstep(0.034, 0.034 + px, d);
	float stitch = (1.0 - smoothstep(0.004, 0.004 + px, abs(d - 0.024))) * step(0.35, fract(UV.y * 32.0)) * (1.0 - smoothstep(8.0, 20.0, dist));
	if (kind > 0.94) {
		c *= 1.0 - 0.13 * weld;
	} else if (kind > 0.8) {
		// vinyle argent
		metal = 0.62;
		rough = 0.27 + (t.z - 0.5) * 0.3;
		c *= 1.0 - 0.16 * weld;
		back = 0.02;
	} else if (kind > 0.6) {
		vec2 lt = texture(logo, UV).rg;
		float ink = smoothstep(0.35, 0.65, UV2.x > 0.5 ? lt.g : lt.r);
		if (UV2.y < -1.5 && ink < 0.5) discard;
		// blanc sur support sombre, noir sur support clair, encre un peu usee
		vec3 inkc = dot(c, vec3(0.333)) > 0.25 ? vec3(0.02, 0.022, 0.03) : vec3(0.70, 0.71, 0.72);
		c = mix(c, inkc, ink * (0.93 - 0.35 * smoothstep(0.55, 0.8, t.z)));
		weld = 0.0;
		stitch = 0.0;
		n *= 0.4;
	} else if (kind > 0.4) {
		// pont : resine et grain, use au milieu, filet clair sur les rives, bande rouge a la levre
		float hw = -UV2.y;
		float fx = max(fwidth(UV.y), 0.001);
		float fu = max(fwidth(UV2.x), 0.001);
		float e = hw - abs(UV.y);
		float wear = smoothstep(0.45, 0.75, texture(pvc_nr, vec2(UV.x * 0.05, UV.y * 0.23)).z);
		c = mix(c, c * 1.9 + 0.012, wear * 0.6 * smoothstep(0.3, 1.6, e));
		float line = smoothstep(0.22, 0.22 + fx, e) * (1.0 - smoothstep(0.32, 0.32 + fx, e)) * step(UV2.x, 50.0);
		c = mix(c, vec3(0.62), line * (1.0 - 0.5 * wear));
		float lip = 1.0 - smoothstep(0.42, 0.42 + fu, UV2.x);
		c = mix(c, vec3(0.36, 0.012, 0.016), lip * (1.0 - 0.45 * wear));
		n = (texture(pvc_nr, UV * 3.1).xy - 0.5) * 0.7 * (1.0 - smoothstep(4.0, 18.0, dist));
		rough = 0.74;
		spec = 0.4;
		back = 0.0;
		weld = 0.0;
		stitch = 0.0;
	} else {
		n.x += sin(UV.x * 420.0) * 0.12 * (1.0 - smoothstep(2.0, 6.0, dist));
		rough = 0.78;
		back = 0.0;
		weld = 0.0;
		stitch = 0.0;
	}
	if (UV2.y < 0.0 && !(kind > 0.4 && kind < 0.6)) {
		// toile micro-perforee (banderoles) : mate
		rough = 0.78;
		spec = 0.25;
		back = 0.22;
		n *= 0.5;
	}
	c = mix(c, c * 0.45 + 0.28, stitch * 0.6);
	// salissures : voile de sel et coulures, faible
	float dirt = texture(pvc_nr, vec2(UV.y * 0.09, UV.x * 0.05) + 0.3).z;
	c *= 1.0 - 0.16 * smoothstep(0.5, 0.75, dirt);
	rough += 0.10 * smoothstep(0.5, 0.75, dirt);
	// flottaison : film d'algues puis zone mouillee
	float wl = lp.y - water_y + (t.z - 0.5) * 0.22;
	float alg = 1.0 - smoothstep(0.0, 0.22, wl);
	float wet = 1.0 - smoothstep(0.2, 0.9, wl);
	c = mix(c, vec3(0.085, 0.10, 0.035), alg * 0.62);
	c *= 1.0 - 0.14 * wet;
	rough = mix(rough, 0.13, wet * (1.0 - alg) * 0.75);
	metal *= 1.0 - alg;
	ALBEDO = c;
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	METALLIC = metal;
	SPECULAR = spec;
	BACKLIGHT = c * back;
	NORMAL_MAP = vec3(clamp(n, -0.85, 0.85) * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = bk;
}
