shader_type sky;
render_mode use_half_res_pass;

// Ciel breton : bleu pâle, gros cumulus qui défilent avec le vent, voile laiteux à l'horizon.
uniform vec3 zenith : source_color = vec3(0.25, 0.47, 0.72);
uniform vec3 horizon : source_color = vec3(0.70, 0.79, 0.85);
uniform vec3 below : source_color = vec3(0.36, 0.46, 0.5);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.52, 0.58, 0.66);
uniform float cover = 0.5;
uniform float clouds_on = 1.0;
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float cloud_speed = 0.004;
uniform float sun_vis = 1.0;
uniform float rain = 0.0;
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;

float clouds(vec2 uv) {
	float d = texture(cloud_noise, uv).r * 0.62 + texture(cloud_noise, uv * 2.3 + 0.37).r * 0.28 + texture(cloud_noise, uv * 5.1 + 0.71).r * 0.12;
	return smoothstep(1.0 - cover, 1.0 - cover + 0.32, d);
}

// Nuages volumétriques : couche de cumulus entre 1,1 et 2,9 km (p en km), base plate,
// sommets bourgeonnants, densité poussée par la couverture du ciel.
const float C_BASE = 1.1;
const float C_TOP = 2.9;
float cdens(vec3 p) {
	vec2 uv = p.xz * 0.075 + wind_dir * TIME * cloud_speed;
	float base = texture(cloud_noise, uv).r * 0.6 + texture(cloud_noise, uv * 2.3 + 0.37).r * 0.3 + texture(cloud_noise, uv * 5.3 + 0.71).r * 0.1;
	float h = clamp((p.y - C_BASE) / (C_TOP - C_BASE), 0.0, 1.0);
	// profil : base nette, sommet arrondi qui monte où la masse est forte
	float prof = smoothstep(0.0, 0.08, h) * (1.0 - smoothstep(0.25 + 0.6 * base, 1.0, h));
	float cov = clamp(cover * 1.15 + 0.06, 0.0, 1.0);
	float d = (base - (1.0 - cov)) * 3.2 * prof;
	// érosion des bords par un détail fin
	float det = texture(cloud_noise, uv * 11.0 + vec2(h * 0.7, -h * 0.4)).r;
	d -= det * 0.35 * (1.0 - clamp(d * 2.0, 0.0, 1.0));
	return clamp(d, 0.0, 1.0);
}

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 col = mix(horizon, zenith, pow(clamp(y, 0.0, 1.0), 0.5));
	col = mix(col, below, smoothstep(0.0, -0.25, y));
	vec3 ld = LIGHT0_DIRECTION;
	float sd = max(dot(d, ld), 0.0);
	// halo de diffusion autour du soleil
	col += LIGHT0_COLOR * (pow(sd, 4.0) * 0.12 + pow(sd, 48.0) * 0.4 + pow(sd, 600.0) * 1.2) * sun_vis;
	if (!AT_CUBEMAP_PASS) {
		col += LIGHT0_COLOR * smoothstep(0.99965, 0.99985, sd) * 24.0 * sun_vis;
	}
	if (clouds_on > 0.5 && y > 0.0) {
		// marche dans la couche nuageuse, avec un petit tir d'ombre vers le soleil à chaque pas
		float yy = max(y, 0.035);
		float t0 = C_BASE / yy;
		float t1 = min(C_TOP / yy, t0 + 14.0);
		const int N = 22;
		float stp = (t1 - t0) / float(N);
		float T = 1.0;
		vec3 L = vec3(0.0);
		// diffusion vers l'avant (liseré d'argent face au soleil)
		float g = 0.6;
		float hg = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * sd, 1.5) * 0.08;
		float jit = fract(sin(dot(d.xz, vec2(12.9898, 78.233))) * 43758.5453);
		for (int i = 0; i < N; i++) {
			float t = t0 + (float(i) + jit) * stp;
			vec3 p = d * t;
			float dn = cdens(p);
			if (dn > 0.004) {
				float sh = 0.0;
				for (int j = 1; j <= 3; j++) {
					sh += cdens(p + ld * 0.22 * float(j));
				}
				float light = exp(-sh * 1.9);
				float powder = 1.0 - exp(-dn * 6.0);
				vec3 lum = mix(cloud_shade * 0.85, cloud_lit, light * mix(0.6, 1.0, powder));
				lum += LIGHT0_COLOR * hg * light * sun_vis;
				float a = 1.0 - exp(-dn * stp * 2.6);
				L += T * a * lum;
				T *= 1.0 - a;
				if (T < 0.03) break;
			}
		}
		float fade = smoothstep(0.0, 0.12, y);
		col = mix(col, col * T + L, fade);
		// voile de brume au ras de l'horizon
		col = mix(col, horizon, (1.0 - smoothstep(0.0, 0.08 + rain * 0.25, y)) * (0.6 + rain * 0.35));
	}
	COLOR = col;
}
