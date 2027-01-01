shader_type spatial;
// Éclair de la tempête, sur un grand panneau posé derrière la pluie : lueur diffuse dans les nuages et, une fois
// sur deux, l'arc lui-même. Affiché seulement pendant le quart de seconde où il brille (scripts/world/storm_fx.gd).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float flash = 0.0;
uniform float bolt = 0.0;
uniform float seed = 0.0;
float h1(float n) { return fract(sin(n * 127.1 + seed * 31.7) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); return mix(h1(i), h1(i + 1.0), f) - 0.5; }
float path(float y, float s) { return n1(y * 5.0 + s) * 0.14 + n1(y * 17.0 + s) * 0.045 + n1(y * 53.0 + s) * 0.014; }
float arc(float dx, float w) { return exp(-abs(dx) / w) + 0.10 * exp(-abs(dx) / (w * 14.0)); }
void fragment() {
	float y = UV.y;
	vec2 c = (UV - vec2(0.5, 0.30)) * vec2(1.0, 1.15);
	float glow = smoothstep(0.5, 0.0, length(c));
	glow *= glow * (0.75 + 0.5 * (n1(UV.x * 7.0 + 3.0) + n1(UV.y * 9.0 + UV.x * 4.0)));
	float a = arc(UV.x - 0.5 - path(y, 0.0), 0.0012) * smoothstep(0.10, 0.26, y);
	float y1 = y - 0.42;
	if (y1 > 0.0) a += 0.45 * arc(UV.x - 0.5 - path(0.42, 0.0) - y1 * 0.55 - path(y1, 40.0) + path(0.0, 40.0), 0.0009) * smoothstep(0.34, 0.1, y1);
	float y2 = y - 0.58;
	if (y2 > 0.0) a += 0.35 * arc(UV.x - 0.5 - path(0.58, 0.0) + y2 * 0.7 - path(y2, 80.0) + path(0.0, 80.0), 0.0009) * smoothstep(0.26, 0.05, y2);
	ALBEDO = vec3(0.80, 0.87, 1.0) * flash * (glow * 0.42 + a * bolt * 1.5);
}
