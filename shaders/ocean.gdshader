shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// Vagues de Gerstner (mêmes formules que scripts/world/wave_field.gd)
uniform vec4 wave_a[12];   // dir.x, dir.z, longueur d'onde, amplitude
uniform vec4 wave_b[12];   // cambrure, phase, famille, célérité
uniform float time_s = 0.0;
uniform vec3 cam_center = vec3(0.0);

uniform sampler2D depth_tex : filter_linear, repeat_disable;
uniform vec4 depth_rect = vec4(-1700.0, -1700.0, 3400.0, 2600.0);
uniform sampler2D gust_tex : filter_linear, repeat_enable;
uniform vec2 gust_offset = vec2(0.0);
uniform float gust_tile = 900.0;
uniform float gust_amount = 0.25;
uniform sampler2D micro_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_buf : hint_depth_texture, filter_linear;

uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float wind_ms = 9.0;
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.5);
uniform vec3 sun_col : source_color = vec3(1.0, 0.95, 0.88);

uniform vec3 deep_col : source_color = vec3(0.012, 0.045, 0.052);
uniform vec3 mid_col : source_color = vec3(0.025, 0.085, 0.085);
uniform vec3 shallow_col : source_color = vec3(0.1, 0.27, 0.24);
uniform vec3 sss_col : source_color = vec3(0.08, 0.3, 0.26);
uniform vec3 foam_col : source_color = vec3(0.86, 0.89, 0.88);
uniform vec3 absorb = vec3(0.55, 0.16, 0.15);

uniform float foam_on = 1.0;
uniform float sss_on = 1.0;
uniform float micro_on = 1.0;
uniform float refr_on = 1.0;
uniform float gust_on = 1.0;
uniform float shore_on = 1.0;
uniform float rain = 0.0;
uniform float giga = 0.0;   // mode Nazaré (identique à WaveField.giga)
uniform vec4 reefs[4];   // x, z, rayon, profondeur du plateau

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

varying vec2 base_xz;
varying float v_depth;
varying float v_crest;
varying float v_height;
varying float v_dist;

float water_depth(vec2 p) {
	vec2 uv = (p - depth_rect.xy) / depth_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return 40.0;
	return -texture(depth_tex, uv).r;
}

float kind_mask(float kind, float depth) {
	if (kind < 0.5) return giga > 0.0 ? smoothstep(5.0, 27.0, depth) * 0.97 + 0.03 : clamp(depth / 10.0, 0.18, 1.0);
	if (kind < 1.5) return clamp(depth / 6.0, 0.25, 1.0);
	return shore_on * smoothstep(0.3, 1.4, depth) * (1.0 - smoothstep(4.5, 11.0, depth));
}

// Groupes de vagues : la mer n'est pas régulière, des trains plus gros passent entre des zones
// plus calmes. Identique dans wave_field.gd (grp).
float grp(vec2 p, float kind) {
	if (kind < 0.5) {
		float e = 0.5 + 0.5 * sin(0.0045 * p.x + 0.0065 * p.y - 0.05 * time_s);
		return 0.55 + 0.9 * e;
	}
	if (kind < 1.5) {
		float e1 = 0.5 + 0.5 * sin(0.019 * p.x + 0.011 * p.y - 0.13 * time_s);
		float e2 = 0.5 + 0.5 * sin(-0.008 * p.x + 0.017 * p.y + 0.07 * time_s + 1.3);
		float e3 = 0.5 + 0.5 * sin(0.041 * p.x - 0.029 * p.y - 0.21 * time_s + 4.1);
		return 0.35 + 1.3 * e1 * e2 + 0.35 * e3;
	}
	return 1.0;
}

float gust_at(vec2 p) {
	return texture(gust_tex, (p - gust_offset) / gust_tile).r;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = w.xz;
	float dist = length(p - cam_center.xz);
	float depth = water_depth(p);
	vec3 disp = vec3(0.0);
	float crest = 0.0;
	for (int i = 0; i < 12; i++) {
		vec4 a = wave_a[i];
		vec4 b = wave_b[i];
		if (a.w <= 0.0) continue;
		float k = 6.2831853 / a.z;
		// on efface les vagues plus courtes que l'espacement des sommets au loin
		float fade = clamp(2.0 - dist / (a.z * 9.0), 0.0, 1.0);
		float A = a.w * kind_mask(b.z, depth) * grp(p, b.z) * fade;
		float th = k * dot(a.xy, p) - b.w * k * time_s + b.y;
		float c = cos(th);
		float s = sin(th);
		disp.xz += b.x * A * a.xy * c;
		disp.y += A * s;
		crest += b.x * A * k * s;
	}
	VERTEX += disp;
	base_xz = p;
	v_depth = depth;
	v_crest = crest;
	v_height = disp.y;
	v_dist = dist;
}

void fragment() {
	vec2 p = base_xz;
	float depth = v_depth;
	// normale analytique au pixel
	vec2 grad = vec2(0.0);
	float crest = 0.0;
	float shore_crest = 0.0;
	float giga_white = 0.0;
	float sw_a = 0.0, sw_s = 0.0, sw_c = 0.0;   // plus grande houle : phase au pixel (déferlantes des récifs)   // houle géante (Nazaré) : lèvre qui déferle et écume qui dévale la face
	for (int i = 0; i < 12; i++) {
		vec4 a = wave_a[i];
		vec4 b = wave_b[i];
		if (a.w <= 0.0) continue;
		float k = 6.2831853 / a.z;
		float fade = clamp(2.0 - v_dist / (a.z * 14.0), 0.0, 1.0);
		float A = a.w * kind_mask(b.z, depth) * grp(p, b.z) * fade;
		float th = k * dot(a.xy, p) - b.w * k * time_s + b.y;
		float c = cos(th);
		float s = sin(th);
		grad += A * k * a.xy * c;
		crest += b.x * A * k * s;
		if (b.z > 1.5) shore_crest += A * max(s, 0.0) * smoothstep(0.0, 0.7, -c);
		if (b.z < 0.5 && a.w > sw_a) { sw_a = a.w; sw_s = s; sw_c = c; }
		if (b.z < 0.5 && a.w > 4.0) {
			float set_k = smoothstep(0.95, 1.3, grp(p, b.z));
			float lip = smoothstep(0.8, 0.97, s) * smoothstep(-0.1, 0.35, -c);
			float soup = smoothstep(-0.35, 0.75, s) * smoothstep(0.25, 0.85, -c) * 0.85;
			giga_white = max(giga_white, max(lip, soup) * set_k);
		}
	}
	vec3 n = normalize(vec3(-grad.x, 1.0, -grad.y));

	// risées : plaques de rides plus serrées et plus sombres qui avancent avec le vent
	float g = gust_at(p);
	float gust = mix(0.5, g, gust_on);
	float wind01 = clamp(wind_ms / 14.0, 0.0, 1.6);
	float ripple = (0.35 + 0.9 * wind01) * mix(0.55, 1.45, gust) * (1.0 + gust_amount * (gust - 0.5) * 2.0);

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
		vec2 dm = (m1.xy * 0.55 + m2.xy * 0.4 + m3.xy * 0.25 * clamp(1.0 - v_dist / 60.0, 0.0, 1.0)) * ripple * far;
		// remettre dans le repère monde (u = sens du vent)
		vec2 dw = wd * dm.x + vec2(-wd.y, wd.x) * dm.y;
		// vent fort : la surface est hachée partout, plus de zones lisses comme de l'huile
		float rough_w = smoothstep(7.0, 17.0, wind_ms);
		n = normalize(n + vec3(dw.x, 0.0, dw.y) * (0.55 + 0.75 * rough_w));
		// clapot moyen (1 à 3 m) qui casse les grands reflets
		vec3 m4 = texture(micro_a, wpp * vec2(0.021, 0.03) - vec2(time_s * 0.03, time_s * 0.011)).xyz * 2.0 - 1.0;
		vec2 d4 = m4.xy * rough_w * 0.55 * far;
		n = normalize(n + vec3(wd.x * d4.x - wd.y * d4.y, 0.0, wd.y * d4.x + wd.x * d4.y));
	}
	if (rain > 0.01 && v_dist < 90.0) {
		vec2 rr = rain_ripples(p, time_s, rain);
		n = normalize(n + vec3(rr.x, 0.0, rr.y) * 0.3 * (1.0 - v_dist / 90.0));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// épaisseur d'eau vue à travers (profondeur écran)
	float scene_d = texture(depth_buf, SCREEN_UV).r;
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
	// les risées assombrissent la surface (moins de reflet du ciel clair)
	water *= mix(1.0, mix(1.08, 0.78, gust), gust_on * clamp(wind01 * 1.2, 0.3, 1.0));

	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 emit = vec3(0.0);
	float transp = 0.0;
	if (refr_on > 0.5) {
		vec2 ruv = SCREEN_UV + n.xz * 0.025 * clamp(thick * 0.3, 0.0, 1.0);
		vec3 behind = textureLod(screen_tex, ruv, 0.0).rgb;
		vec3 trans = exp(-absorb * thick * 1.2);
		// eau bretonne : claire sur le sable, vite opaque dès 3 à 4 m
		transp = clamp(exp(-thick * 0.7), 0.0, 1.0);
		emit += behind * trans * transp * 0.8;
	}

	// lumière à travers les crêtes face au soleil
	if (sss_on > 0.5) {
		vec3 sd = normalize(sun_dir);
		float toward = pow(clamp(dot(-view_w, sd) * 0.5 + 0.5, 0.0, 1.0), 3.0);
		float hgt = clamp(v_height * 0.9 + 0.25, 0.0, 1.5);
		float facing = clamp(1.0 - dot(n, vec3(0.0, 1.0, 0.0)) * 0.6, 0.0, 1.0);
		emit += sss_col * sun_col * toward * hgt * facing * 0.45 * (1.0 - transp);
		emit += sss_col * 0.05 * clamp(v_height, 0.0, 1.0);
	}

	// écume : moutons sur les crêtes au-delà d'environ 11 nœuds, rouleaux de bord, lisière du rivage
	float foam = 0.0;
	if (foam_on > 0.5) {
		vec2 wd = normalize(wind_dir);
		vec2 sp = vec2(dot(p, wd), dot(p, vec2(-wd.y, wd.x)));
		float f1 = texture(foam_tex, sp * vec2(0.05, 0.11) - vec2(time_s * 0.03, 0.0)).r;
		float f2 = texture(foam_tex, p * 0.21 + vec2(time_s * 0.02, time_s * 0.017)).r;
		float fpat = f1 * 0.6 + f2 * 0.55;
		float cap_th = mix(1.6, 0.55, smoothstep(5.5, 15.0, wind_ms * mix(0.85, 1.2, gust)));
		// moutons : plaques d'écume pleines qui s'étirent sous le vent (pas des paillettes)
		float fbody = texture(foam_tex, sp * vec2(0.018, 0.045) - vec2(time_s * 0.025, 0.0)).r;
		float fsoft = fbody * 0.7 + f1 * 0.3;
		float whitecap = smoothstep(cap_th, cap_th + 0.5, v_crest + fsoft * 0.45) * smoothstep(5.0, 8.0, wind_ms);
		whitecap *= smoothstep(0.2, 0.55, fsoft + whitecap * 0.3);
		// traînées d'écume dans le sens du vent par vent fort
		float streak = smoothstep(0.72, 0.9, texture(foam_tex, sp * vec2(0.012, 0.09)).r) * smoothstep(9.0, 15.0, wind_ms) * 0.45;
		float breaker = smoothstep(0.25, 0.7, shore_crest + fpat * 0.25) * shore_on;
		float edge = (1.0 - smoothstep(0.0, 0.9 + 0.4 * sin(time_s * 0.8 + p.x * 0.05), thick)) * smoothstep(0.35, 0.75, fpat + 0.25);
		float shoal = (1.0 - smoothstep(0.2, 1.6, depth)) * smoothstep(0.45, 0.8, fpat) * 0.8;
		// fines lignes dans le sens du vent : indiquent la direction du vent sur l'eau
		float lines = texture(foam_tex, sp * vec2(0.0022, 0.42) + vec2(-time_s * 0.006, 0.0)).r;
		float wind_lines = smoothstep(0.66, 0.71, lines) * (1.0 - smoothstep(0.71, 0.76, lines)) * smoothstep(4.0, 13.0, wind_ms) * smoothstep(4.0, 13.0, wind_ms) * 0.18;
		// traits coupés : chaque trait court sur 5 à 20 m puis s'arrête, en pointillés irréguliers
		float seg = texture(foam_tex, sp * vec2(0.045, 0.21) + vec2(-time_s * 0.02, 0.37)).r;
		wind_lines *= smoothstep(0.5, 0.6, seg);
		wind_lines *= clamp(1.0 - v_dist / 700.0, 0.0, 1.0);
		float giga_foam = smoothstep(0.35, 0.75, giga_white + fpat * 0.45 - 0.25);
		// récifs : chaque crête de houle déferle en passant sur le tombant, le plateau bouillonne
		float reef_foam = 0.0;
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
			float boil = plateau * (0.45 + 0.4 * sin(time_s * 0.7 + dr * 6.0)) * sea;
			reef_foam = max(reef_foam, max(br, boil) * smoothstep(0.25, 0.65, fpat + 0.2));
		}
		giga_foam = max(giga_foam, clamp(reef_foam * 1.3, 0.0, 1.0));
		foam = clamp(max(max(max(whitecap, breaker), max(edge, shoal)), giga_foam) + streak + wind_lines, 0.0, 1.0);
		foam *= clamp(1.0 - v_dist / 2500.0, 0.0, 1.0);
	}

	// sous la pluie et le ciel bouché, l'écume est grise, pas éclatante
	ALBEDO = mix(water * (1.0 - transp * 0.85), foam_col * mix(1.0, 0.72, rain), foam);
	// passe transparente : le fond et la profondeur lus plus haut ne contiennent pas l'eau elle-même
	ALPHA = 1.0;
	EMISSION = emit * (1.0 - foam);
	float base_r = mix(0.04, 0.11, gust * gust_on) + clamp(v_dist / 4000.0, 0.0, 0.08) + 0.09 * smoothstep(8.0, 18.0, wind_ms) + 0.1 * rain;
	ROUGHNESS = mix(base_r, 0.95, foam);
	SPECULAR = mix(0.5, 0.2, foam);
	METALLIC = 0.0;
}
