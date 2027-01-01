shader_type spatial;
render_mode cull_disabled;
// Col de la combi (scripts/player/rider_collar.gd) : même matière que le reste de la combi (grain du
// néoprène, nuances, mouillé : voir rider_skin.gdshader), petits plis en travers du cou, couture plate
// en zigzag sur les épaules et ourlet piqué contre la peau. Position de repos dans UV2 et COLOR (r, b).

uniform vec4 col : source_color = vec4(0.031, 0.082, 0.227, 1.0);
uniform float wet_x = 0.0;
uniform float suit_rough = 0.74;
uniform float suit_sat = 0.85;
uniform float albedo_k = 0.88;
uniform float stitches = 104.0;      // points de couture sur le tour (entier : pas de raccord visible)

varying vec3 rest;

void vertex() {
	rest = vec3(UV2.x - 0.5, (1.0 - UV2.y) * 2.0, (COLOR.r + COLOR.b / 255.0 - 0.5) * 0.5);
}

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float grain(vec3 p) {
	return noise3(p * 197.0 + 11.0) * 0.6 + noise3(p * 453.0 + 7.1) * 0.4;
}
float line(float d, float w, float px) {
	return 1.0 - smoothstep(w - px, w + px, abs(d));
}

void fragment() {
	float px = length(fwidth(rest));             // taille du pixel (m)
	float near = 1.0 - smoothstep(0.0010, 0.0035, px);
	float near2 = 1.0 - smoothstep(0.004, 0.013, px);
	float v = UV.y;                              // distance au bas du col
	float top = COLOR.a / 20.0;                  // distance à l'ourlet
	float m = noise3(rest * 14.0) * 0.6 + noise3(rest * 37.0 + 3.3) * 0.4;
	float gr = grain(rest);
	// pente du grain dans l'espace de repos (plus net que dFdx du bruit)
	const float ge = 0.0016;
	vec3 gg = vec3(grain(rest + vec3(ge, 0, 0)), grain(rest + vec3(0, ge, 0)), grain(rest + vec3(0, 0, ge))) - gr;
	gg *= 0.0015 / ge * near;
	float mo = noise3(rest * 120.0 + 2.0) * 0.5 + noise3(rest * 300.0) * 0.5;   // moucheté de la texture du corps

	// couture plate : bande de 8 mm, deux fils droits et un zigzag entre les deux
	float u = UV.x * stitches;
	float zz = abs(fract(u) - 0.5) * 2.0;
	float fil = line(v - mix(0.0052, 0.0098, zz), 0.00045, px * 0.5);
	float pts = smoothstep(0.10, 0.25, abs(fract(u * 2.0) - 0.5));
	fil = max(fil, max(line(v - 0.0048, 0.00045, px * 0.5), line(v - 0.0102, 0.00045, px * 0.5)) * pts);
	// ourlet du haut : une piqûre à 5 mm du bord
	fil = max(fil, line(top - 0.0050, 0.0004, px * 0.5) * pts);
	fil *= near;
	float band = smoothstep(0.0028, 0.0042, v) * (1.0 - smoothstep(0.0108, 0.0124, v));
	float groove = line(v - 0.0125, 0.0006, px) + 0.7 * line(top - 0.0062, 0.0005, px);

	// plis en travers, serrés au creux du cou, rien près des coutures
	float mid = smoothstep(0.014, 0.030, v) * smoothstep(0.006, 0.018, top);
	float t = rest.y + 0.47 * rest.z;            // les plis suivent le haut du col
	float pl = 0.5 + 0.5 * sin(t * 330.0 + noise3(rest * 22.0) * 9.0);
	pl = pl * pl * smoothstep(0.35, 0.75, noise3(rest * 30.0 + 5.0));
	float h = fil * 0.0004 * near + (band * 0.0005 - groove * 0.0004) * near2 + pl * mid * 0.0013 * near2;

	vec3 base = col.rgb;
	// fil un ton au-dessus de la combi
	base = mix(base, base * 1.7 + 0.022, fil * 0.8);
	ALBEDO = albedo_k * base * (0.84 + 0.24 * m) * (1.0 + (0.55 * (mo - 0.5) - 0.07 * (gr - 0.5)) * near2);
	ALBEDO *= mix(0.55, 1.0, COLOR.g) * (1.0 - 0.35 * clamp(groove, 0.0, 1.0) * near2) * (1.0 + (pl - 0.3) * 0.12 * mid * near2);
	ALBEDO = mix(vec3(dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722))), ALBEDO, suit_sat);
	float wx = clamp(wet_x, 0.0, 1.0) * (0.6 + 0.4 * smoothstep(0.25, 0.75, m));
	ALBEDO *= 1.0 - wx * 0.30;
	ROUGHNESS = clamp(mix(suit_rough + 0.10 * (m - 0.5) + 0.1 * (gr - 0.5) * near, 0.50, wx * 0.85), 0.2, 1.0);
	SPECULAR = mix(0.28, 0.5, wx);
	METALLIC = 0.0;

	float hx = dFdx(h) + dot(gg, dFdx(rest));
	float hy = dFdy(h) + dot(gg, dFdy(rest));
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (hx * r1 + hy * r2));
}
