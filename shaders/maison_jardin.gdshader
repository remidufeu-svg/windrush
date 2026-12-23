shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

// Jardins : hortensias et herbes en cartes alpha (atlas 2x2), un seul matériau.
// COLOR.r = ombre interne, COLOR.g = 1 si boule fleurie. INSTANCE_CUSTOM.x : 0 bleu, 0,5 mauve, 1 rose ; .y blanc ; .w graine.

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float vent = 0.35;
varying flat vec4 ic;
varying vec2 boule;

void vertex() {
	ic = INSTANCE_CUSTOM;
	boule = vec2(0.0);
	if (COLOR.g > 0.5) {
		// boule fleurie : carte toujours face à la caméra, éclairée comme une sphère
		boule = (UV * 2.0 - vec2(1.5, 0.5)) * vec2(2.04, -2.04);
		mat3 m = mat3(MODEL_MATRIX);
		float e = max(length(m[0]), 1e-4);
		vec3 dx = transpose(m) * INV_VIEW_MATRIX[0].xyz / e;
		vec3 dy = transpose(m) * INV_VIEW_MATRIX[1].xyz / e;
		vec3 dz = transpose(m) * INV_VIEW_MATRIX[2].xyz / e;
		VERTEX += (dx * boule.x + dy * boule.y * 0.86 + dz * 0.5) * UV2.x;
	}
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float a = sin(TIME * 2.1 + w.x * 0.9 + w.z * 0.7) + 0.5 * sin(TIME * 5.3 + w.x * 3.1);
	VERTEX.xz += vec2(0.016, 0.011) * a * vent * VERTEX.y * 2.0;
}

void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 c = t.rgb;
	if (COLOR.g > 0.5) {
		vec3 bleu = vec3(0.17, 0.25, 0.68);
		vec3 mauve = vec3(0.42, 0.22, 0.60);
		vec3 rose = vec3(0.74, 0.20, 0.36);
		float h = clamp(ic.x + (COLOR.b - 0.5) * 0.5, 0.0, 1.0);
		vec3 f = h < 0.5 ? mix(bleu, mauve, h * 2.0) : mix(mauve, rose, h * 2.0 - 1.0);
		f = mix(f, vec3(0.80, 0.80, 0.72), max(ic.y, step(0.93, COLOR.b) * 0.5));
		c = f * t.rgb * 1.25 + vec3(0.05) * t.rgb;
	}
	ALBEDO = c * COLOR.r;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.72;
	SPECULAR = 0.25;
	BACKLIGHT = c * 0.28;
	if (COLOR.g > 0.5) {
		NORMAL = normalize(vec3(boule, 0.35 + sqrt(max(0.0, 1.0 - dot(boule, boule)))));
	} else {
		// même éclairage des deux côtés de la carte
		NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	}
}
