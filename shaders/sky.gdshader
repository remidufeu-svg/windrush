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
		vec2 uv = d.xz / (y + 0.12) * 0.22 + wind_dir * TIME * cloud_speed;
		float c = clouds(uv);
		// auto-ombrage : un échantillon décalé vers le soleil
		float cs = clouds(uv + ld.xz * 0.025);
		vec3 cc = mix(cloud_lit, cloud_shade, clamp(cs - c * 0.4, 0.0, 1.0) * 0.9);
		// liseré lumineux face au soleil
		cc += LIGHT0_COLOR * pow(sd, 10.0) * (1.0 - c) * 0.6 * sun_vis;
		// bords des nuages qui s'allument devant le soleil
		cc += LIGHT0_COLOR * pow(sd, 30.0) * smoothstep(0.2, 0.6, c) * (1.0 - smoothstep(0.6, 0.95, c)) * 1.4 * sun_vis;
		float fade = smoothstep(0.0, 0.18, y);
		col = mix(col, cc, c * fade * 0.95);
		// voile de brume au ras de l'horizon
		col = mix(col, horizon, (1.0 - smoothstep(0.0, 0.08 + rain * 0.25, y)) * (0.6 + rain * 0.35));
	}
	COLOR = col;
}
