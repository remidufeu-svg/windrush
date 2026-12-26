shader_type spatial;
// Grosses gerbes des vagues qui percutent les rochers et les falaises (rock_surf.gd).
// Toutes les gerbes de la map sont dans un seul MultiMesh : un appel de dessin, aucune passe de
// particules. La trajectoire de chaque nappe est calculée ici depuis l'heure de départ de sa gerbe
// (balistique freinée par l'air), donc tout se fige avec time_s (pause, ralenti, photo).
// Gerbe = JET_K quads : bouffées d'eau blanche, filets étirés, gouttes, brume emportée par le vent.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, specular_disabled;

const int JETS = 40;       // identique à rock_surf.gd
const int JET_K = 72;      // identique à rock_surf.gd
const int N_BODY = 30;
const int N_FIL = 48;
const int N_DROP = 65;     // au-delà : brume

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 jet_a[JETS];  // x, y, z du pied, heure du choc
uniform vec4 jet_b[JETS];  // sens de la vague (x, z), hauteur visée (m), demi-largeur (m) ; hauteur 0 = libre
uniform float time_s = 0.0;
uniform vec2 wind = vec2(0.0);   // m/s
uniform vec3 foam_c : source_color = vec3(0.92, 0.94, 0.95);
uniform float sky_k = 1.0;

varying flat float v_kind;
varying flat float v_seed;
varying flat float v_age;
varying flat float v_big;   // 0 petite gerbe (petit temps), 1 dès 6 m : règle la brume et la déchirure
varying flat float v_low;   // 1 au pied de la gerbe (eau épaisse, à l'ombre), 0 en haut

float h1(float n) {
	return fract(sin(n) * 43758.5453);
}

void vertex() {
	int jet = INSTANCE_ID / JET_K;
	int pid = INSTANCE_ID % JET_K;
	vec4 a = jet_a[jet];
	vec4 b = jet_b[jet];
	float t = time_s - a.w;
	float kind = pid < N_BODY ? 0.0 : (pid < N_FIL ? 1.0 : (pid < N_DROP ? 2.0 : 3.0));
	float sd = fract(a.w * 0.731) * 61.0 + float(pid) * 7.13;
	float r1 = h1(sd + 0.17);
	float r2 = h1(sd + 1.91);
	float r3 = h1(sd + 3.37);
	float r4 = h1(sd + 5.53);
	float hh = b.z;
	float v0 = sqrt(19.62 * max(hh, 0.01)) * 1.12;
	float fly = 2.0 * v0 / 9.81;
	// départs étalés : le pied part d'abord, l'eau continue de monter pendant que la vague pousse
	float tau = t - r4 * (kind > 2.5 ? 0.7 : 0.16 + 0.03 * hh);
	float life = kind > 2.5 ? 2.2 + 0.18 * hh : fly * mix(0.65, 1.0, r2) + 0.25;
	float age = tau / life;
	v_kind = kind;
	v_seed = r3;
	v_age = clamp(age, 0.0, 1.0);
	v_low = 0.0;
	v_big = smoothstep(1.5, 6.0, hh);
	if (hh <= 0.0 || age <= 0.0 || age >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);   // hors de l'écran : rien n'est dessiné
	} else {
		vec3 fwd = vec3(b.x, 0.0, b.y);
		vec3 lat = vec3(-b.y, 0.0, b.x);
		float u = r1 * 2.0 - 1.0;
		// éventail : haut au centre, plus bas et ouvert sur les bords
		float up = (1.0 - 0.55 * u * u) * mix(0.3, 1.0, sqrt(r2));
		vec3 v = vec3(0.0, v0 * up, 0.0) + lat * v0 * (u * 0.24 + (r3 - 0.5) * 0.14) + fwd * v0 * (r4 * 0.3 - 0.16);
		float drag = 0.22;
		if (kind > 1.5 && kind < 2.5) {
			v *= 1.12;
			drag = 0.12;
		} else if (kind > 2.5) {
			v *= 0.62;
			drag = 0.9;
		}
		float grav = kind > 2.5 ? 1.0 : 9.81;
		float e = (1.0 - exp(-drag * tau)) / drag;
		vec3 pos = a.xyz + lat * u * b.w + v * e;
		pos.y -= grav * (tau - e) / drag;
		// le vent emporte l'eau fine : la brume tout de suite, les nappes un peu
		float wk = kind > 2.5 ? 0.5 : (kind > 0.5 ? 0.1 : 0.16);
		pos.xz += wind * wk * tau * tau / (tau + 1.0);
		vec3 vel = v * exp(-drag * tau) - vec3(0.0, grav * e, 0.0);
		v_low = 1.0 - clamp((pos.y - a.y) / max(hh * 0.7, 0.5), 0.0, 1.0);
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - pos);
		vec3 axis = vec3(0.0, 1.0, 0.0);
		float sz;
		float st = 1.0;
		if (kind < 0.5) {
			sz = (0.4 + 0.13 * hh) * mix(0.55, 1.3, r3 * r3) * mix(0.5, 1.7, sqrt(v_age));
			axis = normalize(vel + vec3(0.0, 0.001, 0.0));
			st = 1.0 + 0.9 * smoothstep(2.0, 12.0, length(vel));
		} else if (kind < 1.5) {
			sz = (0.26 + 0.085 * hh) * mix(0.7, 1.3, r3) * mix(0.7, 1.5, v_age);
			axis = normalize(vel + vec3(0.0, 0.001, 0.0));
			st = 2.4;
		} else if (kind < 2.5) {
			sz = 0.05 + 0.009 * hh * mix(0.5, 1.3, r3);
			axis = normalize(vel + vec3(0.0, 0.001, 0.0));
			st = 1.7;
		} else {
			sz = (0.9 + 0.24 * hh) * mix(0.7, 1.3, r3) * mix(0.6, 2.0, v_age);
		}
		vec3 side = cross(axis, to_cam);
		float sl = length(side);
		side = sl > 0.05 ? side / sl : normalize(cross(vec3(0.0, 1.0, 0.0), to_cam) + vec3(1e-4, 0.0, 0.0));
		vec3 upv = cross(to_cam, side);
		st = mix(1.0, st, sl);
		vec3 wp = pos + (side * VERTEX.x + upv * VERTEX.y * st) * sz * 2.0;
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	if (r > 1.0) discard;
	vec2 o = vec2(v_seed, fract(v_seed * 7.31));
	float alpha;
	float lum = 1.0;
	float fin = smoothstep(0.0, 0.05, v_age);
	if (v_kind < 0.5) {
		// bouffée d'eau blanche : cœur dense, bords rongés par le bruit, elle se troue en vieillissant
		vec4 n = texture(noise_tex, UV * vec2(0.6, 0.4) + o + vec2(0.0, v_age * 0.12));
		vec4 n2 = texture(noise_tex, UV * vec2(2.1, 1.3) + o.yx * 2.0);
		float d = (1.0 - r) * 0.95 + (n.r - 0.5) * 1.5 + (n2.r - 0.5) * 1.2 - 0.2 - 0.7 * v_age * v_age;
		alpha = smoothstep(0.0, 0.8, d) * mix(0.72, 0.4, v_age);
		// relief : creux gris bleuté entre les paquets d'eau, plus marqué au pied
		lum = 0.62 + 0.4 * smoothstep(0.3, 0.7, n2.r * 0.55 + n.r * 0.45 - q.y * 0.1) - 0.1 * v_low;
	} else if (v_kind < 1.5) {
		// filets d'eau étirés le long de la vitesse, qui s'effilochent aux deux bouts
		vec4 n = texture(noise_tex, UV * vec2(0.8, 0.3) + o);
		vec4 n2 = texture(noise_tex, UV * vec2(1.6, 1.9) + o.yx * 3.0);
		float d = (1.0 - r) * 1.1 + (n.a - 0.5) * 0.8 + (n2.r - 0.5) * 1.3 - 0.25 - 0.5 * v_age;
		alpha = smoothstep(0.0, 0.7, d) * 0.6;
		lum = 0.8 + 0.2 * n2.r;
	} else if (v_kind < 2.5) {
		alpha = (1.0 - smoothstep(0.35, 0.95, r)) * 0.8;
	} else {
		// brume déchirée par le vent, jamais une boule
		vec4 n = texture(noise_tex, UV * 0.35 + o + vec2(v_age * 0.1, 0.0));
		vec4 n2 = texture(noise_tex, UV * 1.1 + o.yx * 2.0 - vec2(v_age * 0.15, 0.0));
		float d = (1.0 - r) * 0.9 + (n.r - 0.5) * 1.6 + (n2.r - 0.5) * 0.8 - 0.15 - 0.3 * v_age;
		// petite gerbe : voile à peine visible, mangé par le bruit fin (sinon des boules de coton)
		d -= (1.0 - v_big) * (0.25 + 0.9 * (1.0 - n2.r) * smoothstep(0.1, 0.8, r));
		alpha = smoothstep(0.0, 1.0, d) * 0.3 * mix(0.3, 1.0, v_big);
		fin = smoothstep(0.0, 0.2, v_age);
	}
	if (v_kind < 1.5 || v_kind > 2.5) alpha *= 1.0 - smoothstep(0.6, 1.0, r);   // jamais le bord du quad
	alpha *= fin * (1.0 - smoothstep(0.65, 1.0, v_age));
	if (alpha < 0.012) discard;
	// fondu au contact de l'eau et de la roche, et devant l'objectif
	float zd = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zd, 1.0);
	alpha *= clamp((VERTEX.z - vp.z / vp.w) / (v_kind < 2.5 && v_kind > 1.5 ? 0.1 : 0.6), 0.0, 1.0);
	// une gerbe sur la caméra ne blanchit jamais tout l'écran : fondu sous 10 m, sous 22 m pour la brume
	alpha *= v_kind > 2.5 ? smoothstep(6.0, 22.0, -VERTEX.z) : smoothstep(2.0, 10.0, -VERTEX.z);
	NORMAL = normalize(vec3(q.x * 0.7, -q.y * 0.7, 1.0));
	ALBEDO = foam_c * mix(vec3(0.86, 0.95, 1.0), vec3(1.0), smoothstep(0.6, 0.95, lum)) * lum;
	ROUGHNESS = 1.0;
	EMISSION = ALBEDO * 0.13 * sky_k;   // même relevé que spray_sheet : jamais gris foncé
	ALPHA = alpha;
}

void light() {
	// eau aérée : diffuse dans tous les sens, très lumineuse à contre-jour
	float back = clamp(-dot(VIEW, LIGHT), 0.0, 1.0);
	float wrap = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.2 + 0.4 * wrap + 0.35 * back * back * back) * 0.62;
}
