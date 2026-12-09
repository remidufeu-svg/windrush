shader_type canvas_item;

// Étalonnage façon pellicule froide de bord de mer : ombres bleu-vert, hautes lumières légèrement
// chaudes, contraste doux. Plus les effets de vitesse (aberration, traits, flou radial).
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float grading_on = 1.0;
uniform float vignette_on = 1.0;
uniform float grain_on = 1.0;
uniform float ca_on = 1.0;
uniform float lines_on = 1.0;
uniform float speed01 = 0.0;
uniform float flash = 0.0;
uniform float wet = 0.0;          // eau sur l'objectif 0..1
uniform float aspect = 1.78;
uniform vec2 sun_uv = vec2(0.5, 0.2);
uniform float sun_vis = 0.0;      // soleil à l'écran et pas caché par le gros temps
uniform float rays_on = 1.0;
uniform float wipe = 0.0;         // glissement cumulé des gouttes vers les bords (vitesse)
uniform float contrast = 1.07;
uniform float saturation = 1.04;
uniform vec3 shadow_tint = vec3(0.93, 1.0, 1.05);
uniform vec3 high_tint = vec3(1.04, 1.01, 0.96);

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
vec3 hash3(vec2 p) {
	return fract(sin(vec3(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)), dot(p, vec2(419.2, 371.9)))) * 43758.5453);
}

// Gouttes posées : chaque cellule porte une goutte qui apparaît, grossit un peu et s'évapore.
// Renvoie (décalage de réfraction xy, masque).
vec3 static_drops(vec2 uv, float t, float amount, float scale) {
	vec2 g = uv * vec2(aspect, 1.0) * scale;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	vec3 h = hash3(id);
	float life = fract(t * (0.06 + h.z * 0.08) + h.x);
	float show = step(h.y, amount * 0.85) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.6, 1.0, life));
	vec2 c = (h.xy - 0.5) * 0.5;
	vec2 d = f - c;
	// formes variées : rondes, ovales, gouttes étirées par le vent de la course
	float ang = h.x * 6.283;
	mat2 rot = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
	vec2 ds = rot * d;
	ds *= vec2(1.0, 0.55 + h.z * 0.9);
	ds.x /= 1.0 + speed01 * 1.8;
	float r = 0.06 + 0.3 * h.z * h.z;
	float m = smoothstep(r, r * 0.5, length(ds)) * show;
	return vec3(d * m * 1.6, m);
}

// Gouttes qui coulent : une par colonne, elle zigzague vers le bas en laissant un sillage de gouttelettes.
vec3 sliding_drops(vec2 uv, float t, float amount) {
	vec2 g = uv * vec2(aspect, 1.0) * vec2(9.0, 3.0);
	vec2 id = floor(g);
	vec2 f = fract(g);
	vec3 h = hash3(id + 3.1);
	if (h.z > amount) return vec3(0.0);
	float speed = 0.18 + h.x * 0.35;
	float y = fract(t * speed + h.y);
	y = y * y * 1.1 - 0.05;                      // accélère en descendant
	float x = 0.5 + (h.x - 0.5) * 0.6 + sin(f.y * 9.0 + h.y * 6.0) * 0.06 * (1.0 - f.y);
	vec2 dp = vec2((f.x - x) * 3.0, (f.y - y) * 1.0);
	float m = smoothstep(0.16, 0.08, length(dp * vec2(1.0, 2.2)));
	// sillage : petites gouttes au-dessus de la goutte qui descend
	float above = smoothstep(y, y - 0.04, f.y) * smoothstep(y - 0.9, y - 0.1, f.y);
	float tf = fract(f.y * 22.0);
	float trail = smoothstep(0.08, 0.03, length(vec2((f.x - x) * 3.0, (tf - 0.5) * 0.18))) * above;
	trail *= step(0.4, hash(vec2(id.x, floor(f.y * 22.0))));
	float mm = max(m, trail * 0.8);
	return vec3(dp * mm * 0.5, mm);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// eau sur l'objectif : les gouttes réfractent l'image (vue inversée, légèrement floue)
	float drop_m = 0.0;
	float rim = 0.0;
	if (wet > 0.01) {
		// seulement sur le pourtour de l'écran : le centre reste net
		vec2 cc = (uv - 0.5) * vec2(aspect / 1.78, 1.0);
		rim = smoothstep(0.26, 0.52, length(cc * vec2(0.85, 1.15)));
		// avec la vitesse, l'air chasse les gouttes vers les bords gauche et droit
		vec2 su = uv + vec2(sign(uv.x - 0.5) * wipe, 0.0);
		vec3 s1 = static_drops(su, TIME, wet, 34.0);
		vec3 s2 = static_drops(su * 1.7 + 0.31, TIME * 0.8, wet * 0.8, 22.0);
		vec3 sl = sliding_drops(su, TIME, wet);
		vec2 off = (s1.xy * 0.045 + s2.xy * 0.035 + sl.xy * 0.06) * rim;
		drop_m = clamp(s1.z + s2.z + sl.z, 0.0, 1.0) * rim;
		uv = clamp(uv - off, vec2(0.001), vec2(0.999));
	}
	vec2 c = uv - 0.5;
	float r = length(c);
	vec3 col;
	float sp = speed01 * lines_on;
	if (ca_on > 0.5) {
		float ca = 0.0008 + 0.0035 * speed01;
		col.r = textureLod(screen, uv + c * ca, 0.0).r;
		col.g = textureLod(screen, uv, 0.0).g;
		col.b = textureLod(screen, uv - c * ca, 0.0).b;
	} else {
		col = textureLod(screen, uv, 0.0).rgb;
	}
	// voile d'eau : l'image entière s'adoucit un peu sous la pluie, plus dans les gouttes
	if (wet > 0.01) {
		vec3 soft = textureLod(screen, uv, 1.5 + drop_m * 1.5).rgb;
		col = mix(col, soft, clamp(wet * 0.12 * rim + drop_m * 0.6, 0.0, 0.85));
		col += drop_m * 0.035;
	}
	// rayons de soleil : on remonte vers le soleil en accumulant ce qui est très lumineux
	if (rays_on > 0.5 && sun_vis > 0.01) {
		vec2 dv = (sun_uv - uv) / 28.0;
		vec2 su = uv;
		float acc = 0.0;
		float decay = 1.0;
		for (int i = 0; i < 28; i++) {
			su += dv;
			vec3 s = textureLod(screen, clamp(su, vec2(0.0), vec2(1.0)), 2.0).rgb;
			acc += max(dot(s, vec3(0.2126, 0.7152, 0.0722)) - 0.82, 0.0) * decay;
			decay *= 0.95;
		}
		float near_sun = 1.0 - smoothstep(0.0, 1.1, length((uv - sun_uv) * vec2(aspect, 1.0)));
		col += vec3(1.0, 0.9, 0.75) * acc * 0.09 * sun_vis * near_sun;
	}
	if (sp > 0.02) {
		// flou radial sur les bords
		vec3 acc = col;
		float w = smoothstep(0.12, 0.65, r) * sp;
		for (int i = 1; i <= 5; i++) {
			acc += textureLod(screen, uv - c * float(i) * 0.02 * w, 0.0).rgb;
		}
		col = mix(col, acc / 6.0, w);
		// traits de vitesse
		float a = atan(c.y, c.x);
		float id = floor(a * 70.0);
		float h = hash(vec2(id, 1.7));
		float run = fract(h * 13.0 - TIME * (1.6 + h * 2.0));
		float streak = step(0.86, h) * smoothstep(0.3, 0.75, r) * smoothstep(0.0, 0.25, run) * (1.0 - smoothstep(0.25, 0.6, run));
		col = mix(col, vec3(0.95, 0.98, 1.0), streak * sp * 0.22);
	}
	if (grading_on > 0.5) {
		float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col *= mix(shadow_tint, high_tint, smoothstep(0.05, 0.75, l));
		col = (col - 0.42) * contrast + 0.42;
		float l2 = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(vec3(l2), col, saturation);
	}
	if (vignette_on > 0.5) {
		col *= 1.0 - 0.32 * smoothstep(0.35, 0.9, r);
	}
	if (grain_on > 0.5) {
		col += (hash(uv * 811.0 + fract(TIME) * 37.0) - 0.5) * 0.028;
	}
	col = mix(col, vec3(1.0), flash);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
