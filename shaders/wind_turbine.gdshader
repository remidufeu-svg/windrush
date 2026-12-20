shader_type spatial;
render_mode cull_back;
// Eolienne offshore (offshore_wind.gd) : acier peint, PBR metal (ambientCG Metal041A peinture, C rouille, B repartition).
// Triplanaire en espace objet (les pales tournent avec leur texture). mode : 0 mat, 1 fondation, 2 nacelle, 3 pales, 4 moyeu, 5 feux.
uniform int mode = 0;
uniform vec3 base_col : source_color = vec3(0.8, 0.82, 0.83);
uniform float paint_metal = 0.3;
uniform float paint_rough = 0.5;
uniform float wear = 1.0;
uniform float blade_r = 20.06;
uniform sampler2D paint_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mid_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_tex = false;
uniform float paint_scale = 0.9;   // repetitions par metre
uniform float rust_scale = 0.35;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

vec3 tri(sampler2D s, vec3 p, vec3 w) {
	return texture(s, p.zy).rgb * w.x + texture(s, p.xz).rgb * w.y + texture(s, p.xy).rgb * w.z;
}

// normale triplanaire (blend "whiteout"), rendue en espace objet
vec3 tri_normal(sampler2D s, vec3 p, vec3 n, vec3 w) {
	vec3 tx = texture(s, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(s, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(s, p.xy).xyz * 2.0 - 1.0;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vn(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 n0 = normalize(ln);
	vec3 w = pow(abs(n0), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 col = base_col;
	float metal = paint_metal;
	float rough = paint_rough;
	float rust = 0.0;
	vec3 emit = vec3(0.0);
	float y = lp.y;
	float grime = 0.0;
	if (mode == 1) {
		// fondation : piece de transition jaune au-dessus de l'eau, acier nu et vegetation marine dessous
		float above = smoothstep(-0.25, 0.25, y);
		col = mix(vec3(0.20, 0.17, 0.12), vec3(0.96, 0.72, 0.03), above);
		// bande d'eclaboussures (marnage) : rouille et coulures
		float splash = smoothstep(-1.2, -0.1, y) * (1.0 - smoothstep(0.1, 1.5, y));
		grime = splash * (0.45 + 0.55 * vn(vec3(lp.x * 3.0, y * 1.2, lp.z * 3.0)));
		rust = clamp(grime * 0.9 + (1.0 - above) * 0.55, 0.0, 1.0);
		// plateforme et echelle : acier galvanise gris
		float plat = smoothstep(3.0, 3.6, y);
		col = mix(col, vec3(0.45, 0.47, 0.48), plat * 0.8);
	} else if (mode == 0) {
		// mat : blanc casse RAL 7035, salissures en pied, coulures sous les brides
		col = base_col;
		float low = 1.0 - smoothstep(3.9, 9.0, y);
		rust = low * 0.25 * vn(vec3(lp.x * 4.0, y * 2.0, lp.z * 4.0)) + (1.0 - smoothstep(3.9, 4.6, y)) * 0.35;
		grime = low * 0.3;
	} else if (mode == 2) {
		col = base_col;
		grime = 0.15 * vn(lp * 5.0);
	} else if (mode == 3) {
		// pales : gelcoat blanc, bout rouge, bord d'attaque patine
		col = base_col;
		float r = length(lp.xy) / blade_r;
		float tip = smoothstep(0.86, 0.88, r) * (1.0 - smoothstep(0.915, 0.93, r)) + smoothstep(0.955, 0.97, r);
		col = mix(col, vec3(0.78, 0.05, 0.04), clamp(tip, 0.0, 1.0));
		grime = 0.25 * smoothstep(0.4, 1.0, r) * vn(lp * 3.0);
	} else if (mode == 4) {
		col = base_col;
	} else if (mode == 5) {
		float k = step(fract(TIME * 0.5), 0.5);
		col = vec3(0.4, 0.02, 0.02);
		emit = vec3(1.0, 0.05, 0.03) * (2.5 * k + 0.2);
	}
	vec3 nrm_obj = n0;
	float rr = paint_rough;
	if (use_tex && mode != 5) {
		vec3 pp = lp * paint_scale;
		vec3 rp = lp * rust_scale;
		rr = mix(0.35, 1.0, tri(paint_r, pp, w).r) * paint_rough * 1.6;
		rr = clamp(rr, 0.2, 0.95);
		nrm_obj = tri_normal(paint_n, pp, n0, w);
		// rouille : textures lues seulement là où il y en a (coût)
		if (rust > 0.01) {
			float mid = tri(mid_c, rp * 0.5, w).r;
			rust = clamp(rust * (0.5 + 1.1 * mid) * wear, 0.0, 1.0);
			vec3 rc = tri(rust_c, rp, w);
			float rrr = tri(rust_r, rp, w).r;
			vec3 rn = tri_normal(rust_n, rp, n0, w);
			col = mix(col, rc * vec3(0.9, 0.62, 0.48), rust);
			rr = mix(rr, rrr, rust);
			nrm_obj = normalize(mix(nrm_obj, rn, rust * 0.8));
			// eraflures : acier nu metallique sur les zones tres usees
			if (rust > 0.25) {
				float scratch = smoothstep(0.72, 0.9, tri(mid_c, rp * 3.1 + 7.0, w).r) * rust;
				metal = mix(metal, 0.95, scratch);
			}
		}
	} else {
		rr = paint_rough;
		col = mix(col, vec3(0.30, 0.13, 0.06), rust * 0.6);
	}
	// salissure generale (sel, fientes) : assombrit et mate
	col *= 1.0 - grime * 0.35;
	rr = mix(rr, 0.85, grime * 0.5);
	metal = mix(metal, 0.05, rust * 0.8);
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rr, 0.08, 1.0);
	SPECULAR = 0.5;
	EMISSION = emit;
	if (use_tex && mode != 5) {
		NORMAL = normalize(mat3(VIEW_MATRIX) * (MODEL_NORMAL_MATRIX * nrm_obj));
	}
}
