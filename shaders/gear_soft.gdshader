shader_type spatial;
render_mode cull_disabled;
// Matières souples et petites pièces de l'équipement procédural (casque IMPACT) : UV en mètres,
// UV2.x = matière (gear_mesh.gd) : 0 mousse 3D ajourée, 1 sangle tissée, 2 néoprène / galon,
// 3 plastique dur (boucles, rivets). UV2.y = position en travers d'une sangle (-1..1).

uniform vec4 pad_col : source_color = vec4(0.06, 0.06, 0.065, 1.0);
uniform vec4 strap_col : source_color = vec4(0.29, 0.295, 0.31, 1.0);
uniform vec4 trim_col : source_color = vec4(0.028, 0.028, 0.03, 1.0);
uniform vec4 hard_col : source_color = vec4(0.03, 0.03, 0.033, 1.0);
// PBR (CC0) : Rubber004 pour le néoprène et la mousse, Plastic018B pour boucles et rivets
uniform sampler2D rubber_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rubber_r : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plastic_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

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

void fragment() {
	float ty = UV2.x;
	vec3 col;
	float rg;
	float spec = 0.4;
	vec2 tilt = vec2(0.0);
	if (ty < 0.5) {
		// mousse 3D : alvéoles ovales en quinconce (5,2 x 3,4 mm)
		vec2 p = UV / vec2(0.0052, 0.0034);
		float fade = 1.0 - smoothstep(0.3, 1.0, length(fwidth(p)));
		p.x += 0.5 * mod(floor(p.y), 2.0);
		vec2 f = fract(p) - 0.5;
		float dd = length(f * vec2(1.0, 1.7));
		float hole = (1.0 - smoothstep(0.2, 0.3, dd)) * fade;
		float ring = smoothstep(0.2, 0.3, dd) * (1.0 - smoothstep(0.3, 0.46, dd)) * fade;
		col = pad_col.rgb * (1.0 - 0.85 * hole) * (0.8 + 0.7 * ring) * (0.9 + 0.2 * vnoise(UV * 2600.0));
		tilt = normalize(f + 1e-4) * (ring - hole) * 0.5;
		rg = 0.93;
		spec = 0.3;
	} else if (ty < 1.5) {
		// sangle : fines côtes en travers (1,25 mm), lisières plus serrées
		float along = UV.y / 0.00125;
		float fade = 1.0 - smoothstep(0.25, 0.9, fwidth(along));
		float rib = cos(along * 6.283);
		float across = UV.x / 0.0009;
		float weave = cos(across * 6.283) * (1.0 - smoothstep(0.25, 0.9, fwidth(across)));
		float edge = smoothstep(0.72, 0.98, abs(UV2.y));
		col = strap_col.rgb * (0.86 + 0.14 * rib * fade + 0.05 * weave * fade) * (1.0 - 0.3 * edge);
		tilt = vec2(0.0, -sin(along * 6.283) * 0.35 * fade);
		rg = 0.72;
		spec = 0.35;
	} else if (ty < 2.5) {
		float g = texture(rubber_r, UV * 14.0).r;
		col = trim_col.rgb * (0.8 + 0.5 * g);
		tilt = (texture(rubber_n, UV * 14.0).xy * 2.0 - 1.0) * 0.7;
		rg = 0.72 + 0.2 * g;
		spec = 0.3;
	} else {
		col = hard_col.rgb;
		tilt = (texture(plastic_n, UV * 20.0).xy * 2.0 - 1.0) * 0.35;
		rg = 0.27 + 0.10 * vnoise(UV * 700.0);
		spec = 0.5;
	}
	ALBEDO = col;
	ROUGHNESS = rg;
	SPECULAR = spec;
	vec3 nn = NORMAL;
	if (!FRONT_FACING) {
		nn = -nn;
	}
	NORMAL = normalize(nn + TANGENT * tilt.x + BINORMAL * tilt.y);
}
