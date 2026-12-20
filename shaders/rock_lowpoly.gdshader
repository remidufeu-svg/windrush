shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/cloud_shadow.gdshaderinc"
// Rochers low poly (Props) : facettes plates (couleur de sommet), teinte propre à chaque bloc
// (couleur d'instance) proche de la falaise, pied mouillé sombre et algues au ras de l'eau.
// De près (< pbr_far m), matière PBR triplanaire (albedo, normale, rugosité) ramenée vers la
// teinte de la facette ; au loin, la couleur de facette seule (aucune texture lue).

uniform vec3 algae : source_color = vec3(0.12, 0.15, 0.09);
// teinte vert-gris désaturée (éboulis de craie et de silex, remi 11 déc.)
uniform vec3 grey_tint : source_color = vec3(0.97, 1.0, 0.93);
uniform float desat = 0.7;

uniform bool use_tex = false;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 0.45;
uniform float pbr_near = 45.0;   // matière PBR pleine jusqu'ici
uniform float pbr_far = 110.0;   // plus aucune texture au-delà

varying vec3 wp;
varying vec3 tint;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = INSTANCE_CUSTOM.rgb;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 c = COLOR.rgb * tint;
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(l), desat) * grey_tint * 1.15;
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 nw = wn;
	float rough = 0.9;
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float pk = use_tex ? 1.0 - smoothstep(pbr_near, pbr_far, dist) : 0.0;
	if (pk > 0.0) {
		vec3 bw = pow(abs(wn), vec3(4.0));
		bw /= (bw.x + bw.y + bw.z);
		vec2 ux = wp.zy * uv_scale;
		vec2 uy = wp.xz * uv_scale;
		vec2 uz = wp.xy * uv_scale;
		vec3 ta = texture(tex_albedo, ux).rgb * bw.x + texture(tex_albedo, uy).rgb * bw.y + texture(tex_albedo, uz).rgb * bw.z;
		float tr = texture(tex_rough, ux).r * bw.x + texture(tex_rough, uy).r * bw.y + texture(tex_rough, uz).r * bw.z;
		// photo gardée pour son relief lumineux seulement : la teinte reste celle de la facette
		float tl = dot(ta, vec3(0.3, 0.55, 0.15));
		vec3 cp = c * clamp(tl / 0.32, 0.45, 1.6);
		c = mix(c, cp, pk);
		rough = mix(rough, 0.55 + 0.45 * tr, pk);
		// normales triplanaires (mélange « whiteout »), en espace monde
		vec3 tx = texture(tex_normal, ux).rgb * 2.0 - 1.0;
		vec3 ty = texture(tex_normal, uy).rgb * 2.0 - 1.0;
		vec3 tz = texture(tex_normal, uz).rgb * 2.0 - 1.0;
		vec3 s = sign(wn);
		tx.x *= s.x;
		ty.x *= s.y;
		tz.x *= -s.z;
		vec3 nx = vec3(abs(tx.z) * wn.x, tx.y + wn.y, tx.x + wn.z);
		vec3 ny = vec3(ty.x + wn.x, abs(ty.z) * wn.y, ty.y + wn.z);
		vec3 nz = vec3(tz.x + wn.x, tz.y + wn.y, abs(tz.z) * wn.z);
		nw = normalize(mix(wn, normalize(nx * bw.x + ny * bw.y + nz * bw.z), 0.85 * pk));
	}
	// voile d'algues vertes sur les faces tournées vers le ciel, au bas des éboulis
	c = mix(c, vec3(0.16, 0.2, 0.12), smoothstep(0.5, 0.9, nw.y) * (1.0 - smoothstep(0.8, 2.6, wp.y)) * 0.6);
	float h = wp.y + (hash(floor(wp.xz * 1.3)) - 0.5) * 0.35;
	// roche mouillée sous ~1,2 m, algues brunes au ras de l'eau, fond qui bleuit sous l'eau
	float wet = 1.0 - smoothstep(0.2, 1.4, h);
	c *= mix(1.0, 0.55, wet);
	float alg = (1.0 - smoothstep(-0.4, 0.35, h)) * 0.8;
	c = mix(c, algae * (0.8 + 0.4 * COLOR.r / max(tint.r, 0.01)), alg);
	c = mix(c, vec3(0.05, 0.1, 0.1), smoothstep(-0.5, -2.5, h) * 0.7);
	ALBEDO = c * cloud_light(wp.xz);   // ombre des nuages
	ROUGHNESS = mix(rough, 0.35, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
