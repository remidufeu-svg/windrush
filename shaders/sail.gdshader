shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Toile de voile (monofilm + dacron) vue en contre-jour.
// - Ce qu'on voit à travers le monofilm (alpha bas de la texture) est lu dans l'image
//   derrière, adouci, et sa luminance est compressée : le soleil derrière la voile devient
//   une grande lueur diffuse au lieu d'un disque cramé « collé » sur la toile.
// - Le tissu coloré laisse passer une lumière diffuse teintée (translucidité), large et
//   douce, plus forte quand on regarde vers le soleil à travers la toile.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float weave_k = 1.0;
uniform float rough = 0.32;
uniform float spec = 0.65;
uniform vec3 back_tint : source_color = vec3(0.78, 0.76, 0.72);
uniform float trans_k = 2.1;     // translucidité du tissu (lumière du soleil qui traverse)
uniform float refr = 0.008;       // déformation de ce qu'on voit à travers la toile
uniform float clear_lod = 1.6;    // netteté à travers le monofilm (mip de l'image)
uniform float glow_lod = 4.5;     // étalement de la lumière forte à travers la toile
uniform float trans_max = 1.25;   // luminance max transmise (au-delà : compression douce)

varying float v_fabric;           // 1 = tissu plein, 0 = monofilm clair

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

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	NORMAL_MAP = texture(weave_n, UV2).rgb;
	NORMAL_MAP_DEPTH = weave_k;
	ROUGHNESS = rough;
	SPECULAR = 0.5 * spec;
	float tr = 1.0 - a.a;
	v_fabric = a.a;
	// ce qui est derrière : détail atténué + lumière forte étalée, sans pic
	vec2 suv = clamp(SCREEN_UV - NORMAL.xy * refr, vec2(0.0), vec2(1.0));
	vec3 bg = textureLod(screen_tex, suv, clear_lod).rgb;
	vec3 bgw = textureLod(screen_tex, suv, glow_lod).rgb;
	vec3 through = soft_rgb(bg, 0.7, trans_max) * 0.72 + soft_rgb(bgw, 0.6, trans_max * 1.15) * 0.28;
	// le film n'est pas parfaitement neutre : très léger voile laiteux
	through = mix(through, vec3(dot(through, vec3(0.333))), 0.08) * vec3(0.93, 0.95, 0.96);
	ALBEDO = a.rgb * a.a;
	EMISSION = through * tr;
	ALPHA = 1.0;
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
	DIFFUSE_LIGHT += lc * back_tint * trans_k * thick * (0.25 + 0.75 * back) * lobe;
	// le soleil juste derrière : lueur large et douce autour de son axe (pas un disque)
	float hot = pow(al, 24.0);
	DIFFUSE_LIGHT += lc * back_tint * hot * back * 1.6 * thick;
	// reflet spéculaire GGX sur la face éclairée seulement
	if (ndl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float ndh = max(dot(NORMAL, h), 0.0);
		float ndv = max(dot(NORMAL, VIEW), 1e-3);
		float r2 = max(rough * rough, 0.02);
		float a2 = r2 * r2;
		float dd = ndh * ndh * (a2 - 1.0) + 1.0;
		float D = a2 / (PI * dd * dd);
		float k = r2 * 0.5;
		float vis = 0.25 / ((ndl * (1.0 - k) + k) * (ndv * (1.0 - k) + k));
		float f0 = 0.08 * spec * 0.5;
		float f = f0 + (1.0 - f0) * pow(1.0 - max(dot(h, VIEW), 0.0), 5.0);
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * D * vis * f * ndl * SPECULAR_AMOUNT;
	}
}
