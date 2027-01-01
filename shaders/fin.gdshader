shader_type spatial;
// Ailerons (scripts/player/fin_build.gd). UV : décor de la lame (x = 0,5 au bord d'attaque, une moitié par face, en
// parts de la profondeur) ; UV2.x : part de la corde ; UV2.y : 0 lame, 1 talon, 2 écrou laiton (UV de -1 à 1).
render_mode cull_back;

uniform int kind = 0;   // 0 G10 vert, 1 carbone à fibres fines, 2 carbone tressé, 3 aileron de vague (fibres fines, sans décor)
uniform sampler2D tex_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D decal : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;

varying vec3 o_pos;
varying vec3 o_nrm;

void vertex() {
	o_pos = VERTEX;
	o_nrm = NORMAL;
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
// trait de largeur w (part du pas), adouci selon la distance de vue
float line(float x, float w) {
	float aa = fwidth(x);
	float d = abs(fract(x) - 0.5);
	float l = 1.0 - smoothstep(w * 0.5 - aa * 0.5, w * 0.5 + aa * 0.5 + 1e-4, d);
	return mix(l, w, smoothstep(0.3, 0.9, aa));
}

void fragment() {
	vec3 n = normalize(o_nrm);
	float c = UV2.x;
	float s = UV.y;
	float a = abs(UV.x - 0.5);
	vec3 col;
	float rough = 0.3;
	float coat = 1.0;
	float metal = 0.0;
	if (UV2.y > 1.5) {
		// écrou laiton : dessus brossé en rond, fente de tournevis
		float r = length(UV);
		float slot = (1.0 - smoothstep(0.08, 0.12, abs(dot(UV, vec2(0.34, 0.94))))) * (1.0 - smoothstep(0.72, 0.78, r));
		col = vec3(0.95, 0.70, 0.30) * (0.9 + 0.2 * vn(vec2(r * 40.0, 3.0)));
		col = mix(col, vec3(0.07, 0.045, 0.015), slot);
		metal = 0.7 * (1.0 - slot);
		rough = 0.34;
		coat = 0.0;
	} else if (UV2.y > 0.5) {
		// talon : plastique moulé noir ; l'intérieur des trous est plus sombre
		float g = vn(o_pos.zy * 1400.0);
		col = vec3(0.022, 0.023, 0.025) * (0.9 + 0.2 * g) * (1.0 - 0.9 * c);
		rough = 0.46 + 0.1 * g;
		coat = 0.0;
	} else if (kind == 0) {
		// G10 : clair et translucide aux bords minces, vert au coeur
		float edge = smoothstep(0.03, 0.3, c) * (1.0 - smoothstep(0.66, 0.98, c)) * (1.0 - smoothstep(0.86, 0.985, s));
		float heart = smoothstep(0.12, 0.34, c) * (1.0 - smoothstep(0.42, 0.66, c)) * (1.0 - smoothstep(0.55, 0.78, s));
		col = mix(vec3(0.70, 0.71, 0.60), vec3(0.33, 0.58, 0.26), edge);
		col = mix(col, vec3(0.06, 0.40, 0.16), heart * 0.9);
		// trame du verre, et couches mises à nu par l'usinage
		vec2 g = o_pos.zy * 900.0;
		float weave = 0.5 + 0.5 * sin(g.x) * sin(g.y);
		col *= 1.0 + (weave - 0.5) * 0.07 * (1.0 - smoothstep(0.5, 1.5, fwidth(g.x)));
		col *= 1.0 - 0.07 * line(abs(o_pos.x) * 1700.0, 0.3) * (1.0 - smoothstep(0.1, 0.2, c) * (1.0 - smoothstep(0.5, 0.62, c)));
		BACKLIGHT = col * 0.35 * (1.0 - 0.6 * edge);
		rough = 0.24;
	} else {
		// carbone unidirectionnel : fibres dans la longueur, filets de couture
		float lean = a - (kind != 2 ? 0.2 : 0.07) * s * s - (kind != 2 ? 0.08 : 0.0) * s;
		float fib = vn(vec2(lean * 900.0, s * 9.0)) * 0.6 + vn(vec2(lean * 300.0, s * 3.0)) * 0.4;
		col = (kind != 2 ? vec3(0.030, 0.034, 0.043) : vec3(0.026, 0.026, 0.028)) * (0.55 + 0.9 * fib);
		float seam = line(lean * 72.0, 0.09);
		float dash = 0.45 + 0.55 * smoothstep(0.35, 0.5, abs(fract(s * 60.0) - 0.5) * 2.0);
		col += (kind != 2 ? vec3(0.055, 0.062, 0.078) : vec3(0.030)) * seam * dash;
		rough = 0.30 + 0.14 * fib;
		if (kind == 2) {
			// renfort tressé : il part du pied à l'avant et finit en pointe
			float k = clamp(s / 0.56, 0.0, 1.0);
			float lo = mix(0.07, 0.46, pow(k, 1.5));
			float hi = mix(0.80, 0.50, pow(k, 1.3));
			float w = max(fwidth(c), 0.003);
			float m = smoothstep(lo - w, lo + w, c) * (1.0 - smoothstep(hi - w, hi + w, c)) * step(s, 0.56);
			vec2 q = o_pos.zy * 24.0;
			vec3 tw = texture(tex_color, q).rgb;
			vec3 tn = texture(tex_normal, q).xyz * 2.0 - 1.0;
			col = mix(col, pow(tw, vec3(1.25)) * 2.1 + 0.002, m);
			n = normalize(n + vec3(0.0, tn.y, tn.x) * 0.8 * m);
			rough = mix(rough, 0.3, m);
		}
	}
	if (UV2.y < 0.5 && kind < 3) {
		vec4 d = texture(decal, UV);
		col = mix(col, d.rgb, d.a);
		rough = mix(rough, 0.35, d.a);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.07;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
}
