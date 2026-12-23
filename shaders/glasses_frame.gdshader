shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
// Monture des lunettes PAOLO (rider_acc.gd) : acétate poli, translucide selon frame_col.a,
// écaille procédurale (tortoise), charnières métal (UV2.x = 2 via GearMesh.pebble type 2),
// logo PAOLO sur la face extérieure des branches (UV2.x = 1, UV.x = distance à la charnière).

uniform vec4 frame_col : source_color = vec4(0.62, 0.63, 0.65, 0.62);
uniform float rough = 0.42;
uniform float tortoise = 0.0;
uniform sampler2D logo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 logo_col : source_color = vec4(0.92, 0.92, 0.9, 1.0);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

varying vec3 lp;
void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 col = frame_col.rgb;
	float a = frame_col.a;
	float metal = 0.0;
	float rg = rough;
	if (UV2.x > 1.5 && UV2.x < 2.5) {
		col = vec3(0.72, 0.72, 0.74);
		metal = 1.0;
		rg = 0.25;
		a = 1.0;
	} else {
		if (tortoise > 0.5) {
			vec3 q = lp * 95.0;
			float n = vnoise(q.xy + q.z * 1.7) * 0.6 + vnoise(q.yz * 2.3 + 4.0) * 0.4;
			float spots = smoothstep(0.26, 0.66, n + 0.10 * (vnoise(q.xy * 4.0) - 0.5));
			col = mix(vec3(0.34, 0.13, 0.03), vec3(0.035, 0.014, 0.007), spots);
			a = mix(0.82, 0.98, spots);
		}
		// translucide : plus opaque sur la tranche (regard rasant)
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		a = mix(a, 1.0, fres * 0.6);
		if (UV2.x > 0.5 && UV2.x < 1.5) {
			vec2 lq = vec2((UV.x - 0.013) / 0.0255, UV.y);
			if (UV2.y < 0.0) {
				lq.x = 1.0 - lq.x;
			}
			if (lq.x > 0.0 && lq.x < 1.0) {
				vec4 lg = texture(logo_tex, lq);
				col = mix(col, logo_col.rgb, lg.a);
				a = mix(a, 1.0, lg.a);
			}
		}
	}
	// acétate poli : la lumière sort par les tranches (monture translucide)
	float glow = (1.0 - frame_col.a) * (1.0 - metal);
	col *= 1.0 + 1.1 * glow * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = col;
	ALPHA = a;
	METALLIC = metal;
	ROUGHNESS = rg;
	SPECULAR = 0.6;
	CLEARCOAT = 1.0 - metal;
	CLEARCOAT_ROUGHNESS = 0.08;
	// arête vue de derrière sa normale : sans ça le reflet rasant vire au blanc
	float ndv_e = dot(NORMAL, VIEW);
	if (ndv_e < 0.12) {
		NORMAL = normalize(NORMAL + VIEW * (0.12 - ndv_e));
	}
}
