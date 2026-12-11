shader_type canvas_item;
// Filtres façon pellicule du mode photo : posé au-dessus du post-traitement, dans le calque
// du mode photo. Il n'existe et ne tourne que pendant le mode photo, avec un filtre ou du grain.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 1.0;
uniform float bw = 0.0;                          // 1 = noir et blanc
uniform vec3 bw_w = vec3(0.3, 0.59, 0.11);       // filtre couleur du noir et blanc
uniform float sat = 1.0;
uniform float contrast = 1.0;
uniform vec3 sh_tint = vec3(1.0);                // teinte des ombres
uniform vec3 hi_tint = vec3(1.0);                // teinte des hautes lumières
uniform vec3 fade_col = vec3(0.0);               // noirs relevés (pellicule passée)
uniform float fade = 0.0;
uniform float soft_hi = 0.0;                     // hautes lumières adoucies
uniform float halation = 0.0;                    // halo rouge autour des fortes lumières
uniform float grain = 0.0;
uniform float vig = 0.0;
uniform float aspect = 1.78;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 src = textureLod(screen, uv, 0.0).rgb;
	vec3 c = src;
	if (halation > 0.0) {
		vec3 b = textureLod(screen, uv, 3.5).rgb;
		float lb = max(dot(b, vec3(0.3, 0.59, 0.11)) - 0.62, 0.0);
		c += vec3(1.0, 0.38, 0.18) * lb * halation;
	}
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(dot(c, bw_w)), bw);
	l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, sat);
	c = (c - 0.45) * contrast + 0.45;
	c *= mix(sh_tint, hi_tint, smoothstep(0.05, 0.8, l));
	// épaule douce : les blancs ne brûlent pas d'un coup
	c = mix(c, 1.0 - exp(-c * 1.6) * 0.98, soft_hi);
	c = fade_col * fade + c * (1.0 - fade);
	if (vig > 0.0) {
		vec2 d = (uv - 0.5) * vec2(aspect, 1.0);
		c *= 1.0 - vig * smoothstep(0.35, 1.1, length(d));
	}
	if (grain > 0.0) {
		vec2 px = floor(FRAGCOORD.xy);
		float n = hash(px + seed) + hash(px * 1.37 + seed * 0.71) - 1.0;
		float mid = 1.0 - abs(clamp(l, 0.0, 1.0) - 0.45) * 1.3;
		c += n * grain * 0.11 * max(mid, 0.25);
	}
	COLOR = vec4(mix(src, max(c, vec3(0.0)), strength), 1.0);
}
