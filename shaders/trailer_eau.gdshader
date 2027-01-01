shader_type spatial;
// Objectif à moitié (ou tout entier) sous l'eau, pour les plans spéciaux du mode trailer (trailer_special.gd).
// Un seul panneau plein écran, dessiné après tout le reste : sous la ligne d'eau, l'image est refaite à partir de ce qui est
// opaque (coque, foil, fond), vue à travers l'eau ; au-dessus, rien n'est touché.
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D dep : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 ligne = vec3(0.0);      // ligne d'eau à gauche, au milieu, à droite (-1 bas de l'image, 1 haut)
uniform float prof = 0.0;            // objectif sous l'eau (m)
uniform float tv = 0.0;              // temps de la vidéo (s), 0 = coupe pour les transitions
uniform float ecume = 0.0;           // bulles et mousse
uniform float couvre = 0.0;          // 1 = la mousse cache tout (instant de la coupe)
uniform vec3 soleil = vec3(0.0, 1.0, 0.0);
uniform float jour = 1.0;
uniform vec3 loin_col : source_color = vec3(0.01, 0.17, 0.24);
uniform vec3 haut_col : source_color = vec3(0.10, 0.52, 0.58);
uniform vec3 fond_col : source_color = vec3(0.003, 0.035, 0.07);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float h2(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		s += a * vn(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 7.3;
		a *= 0.5;
	}
	return s;
}
// bulles rondes : bord clair, centre transparent
float bulle(vec2 p, float dens) {
	vec2 i = floor(p);
	float s = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 c = i + vec2(float(x), float(y));
		float k = h2(c);
		if (k > dens) continue;
		vec2 o = c + 0.25 + 0.5 * vec2(h2(c + 17.0), h2(c + 41.0));
		float r = 0.08 + 0.3 * h2(c + 5.0) * h2(c + 9.0);
		float d = length(p - o) / r;
		s += smoothstep(1.0, 0.88, d) * (0.16 + 0.84 * smoothstep(0.55, 0.95, d)) + 0.9 * smoothstep(0.3, 0.1, length((p - o) / r + vec2(0.32, 0.36)));
	}
	return min(s, 1.0);
}

void fragment() {
	float ny = 1.0 - 2.0 * SCREEN_UV.y;
	float nx = 2.0 * SCREEN_UV.x - 1.0;
	float asp = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	float h = ligne.y + nx * (ligne.z - ligne.x) * 0.5 + nx * nx * ((ligne.x + ligne.z) * 0.5 - ligne.y);
	h += 0.028 * sin(nx * 5.3 + tv * 6.1) + 0.014 * sin(nx * 13.7 - tv * 9.3) + 0.05 * (vn(vec2(nx * 3.0 + tv * 2.2, tv * 1.7)) - 0.5);
	float sd = h - ny;
	float sous = smoothstep(-0.004, 0.004, sd);
	float tout = couvre;
	if (max(sous, tout) <= 0.0) discard;

	// bord de l'eau collé au verre : l'image y est tirée, avec un trait sombre puis un fil clair
	float men = smoothstep(0.07, 0.0, sd);
	vec2 rid = vec2(vn(vec2(nx * 6.0, ny * 9.0 + tv * 2.0)), vn(vec2(nx * 7.0 + 9.0, ny * 8.0 - tv * 1.7))) - 0.5;
	vec2 uv = (SCREEN_UV - 0.5) * 0.93 + 0.5 + rid * 0.006;
	uv.y += men * men * 0.05;
	float z = textureLod(dep, uv, 0.0).r;
	vec4 v4 = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, z, 1.0);
	float dist = length(v4.xyz / v4.w);
	vec4 e4 = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, 0.5, 1.0);
	vec3 dv = normalize(e4.xyz / e4.w);
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(dv, 0.0)).xyz);
	vec3 img = textureLod(scr, uv, min(dist * 0.05, 1.5)).rgb;

	vec3 sun = normalize(soleil);
	// dans l'eau la lumière descend plus droit
	vec3 ray = normalize(vec3(sun.x * 0.75, max(sun.y, 0.25), sun.z * 0.75));
	float versol = max(dot(dir, ray), 0.0);
	vec3 amb = mix(loin_col, haut_col, smoothstep(0.0, 0.75, dir.y)) ;
	amb = mix(amb, fond_col, smoothstep(0.05, -0.75, dir.y));
	amb += haut_col * pow(versol, 5.0) * 0.9;
	// rais de soleil qui bougent avec la houle
	vec3 tg = normalize(cross(ray, vec3(0.13, 0.2, 0.97)));
	vec3 bt = cross(ray, tg);
	float an = atan(dot(dir, tg), dot(dir, bt));
	float rais = pow(vn(vec2(an * 7.0, tv * 0.9)) * 0.6 + vn(vec2(an * 17.0 + 4.0, tv * 1.6)) * 0.4, 3.0);
	amb += haut_col * rais * (0.35 + 1.4 * pow(versol, 2.0)) * smoothstep(-0.75, 0.3, dir.y) * 0.8;
	amb *= jour;

	// dessous de la surface : miroir ridé, clair dans le cône où le ciel se voit
	float p0 = max(prof, 0.06);
	if (dir.y > 0.01) {
		float ds = p0 / dir.y;
		if (dist > ds) {
			vec2 q = (CAMERA_POSITION_WORLD.xz + dir.xz * ds);
			vec2 rr = vec2(vn(q * 1.9 + tv * 0.9), vn(q * 2.1 - tv * 1.1)) - 0.5 + 0.6 * (vec2(vn(q * 5.3 - tv * 1.9), vn(q * 4.7 + tv * 2.1)) - 0.5);
			float ci = dir.y + (rr.x + rr.y) * 0.42;
			float fen = smoothstep(0.52, 0.76, ci);
			vec3 ciel = textureLod(scr, clamp(uv + rr * 0.05, 0.002, 0.998), 2.0).rgb;
			vec3 mir = mix(loin_col * 1.3, haut_col, smoothstep(0.2, 0.62, ci)) * jour;
			mir += haut_col * pow(clamp(0.5 + rr.x + rr.y, 0.0, 1.0), 6.0) * 1.3 * jour;
			img = mix(mir, ciel * vec3(0.75, 1.0, 1.0) + mir * 0.35, fen);
			dist = ds;
		} else if (prof < 0.5) {
			img *= 0.96;
		}
	}
	vec3 tr = exp(-dist * vec3(0.30, 0.085, 0.07));
	vec3 col = img * vec3(0.72, 0.97, 1.0) * tr + amb * (1.0 - tr);
	// dansent sur la coque et le foil
	float cau = pow(1.0 - abs(2.0 * vn(uv * vec2(asp, 1.0) * 9.0 + tv * 1.3) - 1.0), 5.0);
	col += haut_col * cau * 0.10 * tr.g * jour * smoothstep(9.0, 2.0, dist);

	// bulles qui montent et filent, toujours quelques-unes
	vec2 bp = vec2(nx * asp, ny);
	float vit = 2.6;
	float b1 = bulle(bp * 7.0 + vec2(tv * vit, -tv * 1.4), 0.10 + 0.6 * ecume);
	float b2 = bulle(bp * 13.0 + vec2(tv * vit * 1.3 + 7.0, -tv * 1.0), 0.14 + 0.65 * ecume);
	float b3 = bulle(bp * 29.0 + vec2(tv * vit * 1.6 + 3.0, -tv * 0.7), 0.16 + 0.7 * ecume);
	vec3 mous = mix(haut_col * 1.15, vec3(0.86, 0.95, 0.96), 0.72) * jour;
	col = mix(col, mous, clamp(b1 * 0.5 + b2 * 0.42 + b3 * 0.32, 0.0, 1.0) * mix(0.33, 0.9, ecume));
	// nuage d'air pris sous la surface
	float nu = fbm(bp * 1.7 + vec2(tv * 1.9, -tv * 0.8));
	float nu2 = fbm(bp * 5.0 + vec2(tv * 3.1, -tv * 1.3) + nu * 2.0);
	float pr = smoothstep(0.55, 0.0, sd) * 0.45;
	float mk = smoothstep(0.95 - 0.75 * max(ecume, pr), 1.05 - 0.45 * max(ecume, pr), nu * 0.75 + nu2 * 0.5);
	col = mix(col, mous * (0.72 + 0.42 * nu2), mk * (0.35 + 0.6 * ecume));
	float plein = clamp(couvre * 1.5, 0.0, 1.0);
	col = mix(col, mous * (0.38 + 0.75 * nu2) * mix(vec3(0.62, 0.9, 0.95), vec3(1.0), nu), plein);

	// le trait du bord
	col *= 1.0 - 0.72 * smoothstep(0.012, 0.0, abs(sd - 0.008));
	col += vec3(0.5, 0.75, 0.78) * jour * smoothstep(0.006, 0.0, abs(sd - 0.022)) * 0.6;
	ALBEDO = col;
	ALPHA = max(sous, tout);
}
