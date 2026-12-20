shader_type canvas_item;
#include "res://shaders/transition.gdshaderinc"

// Carte « maquette » de Port Gwen (remi 17 déc.) : image 3D vue en plongée, focale serrée, puis
// effet tilt-shift en espace écran : bande nette au centre, flou croissant en haut et en bas,
// voile de brume en haut, couleurs un peu plus riches, petites étincelles sur l'eau.
// Les repères (joueur, bouées, parcours, noms) sont dessinés par-dessus, sans flou.
uniform float reveal = 1.0;
uniform vec2 uv_per_px = vec2(0.0003, 0.0005);   // décalage UV pour 1 pixel d'écran
uniform float focus_y = 0.50;
uniform float focus_w = 0.14;
uniform float focus_soft = 0.38;
uniform float blur_px = 7.0;
uniform float sat = 1.10;
uniform float contrast = 1.04;
uniform float vig = 0.16;
uniform float haze = 0.30;
uniform float time = 0.0;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 su = SCREEN_UV;
	float m = smoothstep(focus_w, focus_w + focus_soft, abs(su.y - focus_y));
	float r = m * blur_px;
	vec3 c = texture(TEXTURE, UV).rgb;
	if (r > 0.45) {
		vec3 acc = c;
		float w = 1.0;
		for (int i = 1; i < 22; i++) {
			float a = float(i) * 2.39996;
			float rr = sqrt(float(i) / 22.0) * r;
			vec3 s = texture(TEXTURE, UV + vec2(cos(a), sin(a)) * rr * uv_per_px).rgb;
			float k = 1.0 + 1.5 * smoothstep(0.62, 1.0, dot(s, vec3(0.3333)));
			acc += s * k;
			w += k;
		}
		c = acc / w;
	}
	// étincelles douces sur l'eau (zones bleues), qui s'éteignent dans le flou
	float wm = smoothstep(0.03, 0.14, c.b - c.r);
	float n = vnoise(UV * vec2(900.0, 520.0) + vec2(time * 0.7, time * 0.4));
	c += vec3(0.85, 0.93, 1.0) * smoothstep(0.90, 1.0, n) * wm * 0.16 * (1.0 - m);
	// teintes
	float g = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(g), c, sat);
	c = (c - 0.5) * contrast + 0.5;
	// brume claire en haut de l'image (l'horizon se perd dans l'air)
	c = mix(c, vec3(0.70, 0.84, 0.92), haze * smoothstep(0.30, 0.0, su.y));
	vec2 q = su - 0.5;
	c *= 1.0 - vig * smoothstep(0.18, 0.80, dot(q, q) * 2.2);
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
	float k2 = tr_k(su);
	COLOR.a *= tr_mask(k2, reveal);
	COLOR.rgb += TR_GLOW * tr_glow(k2, reveal) * 0.7;
}
