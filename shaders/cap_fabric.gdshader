shader_type spatial;
render_mode cull_disabled;
// Casquette trucker procédurale (rider_acc.gd, croquis du 22 déc.). part : 0 calotte, 1 visière,
// 2 jonc et bouton, 3 fermeture à pressions. Calotte : UV = (azimut, 0 bouton -> 1 bord), UV2 =
// (rayon horizontal, longueur depuis le bord) en mètres. Visière : UV = (-1..1, 0 calotte -> 1 bout ;
// < 0 = dessous), UV2 = (x, distance à la calotte).
// Matières PBR (ambientCG, CC0) : Fabric077 (sergé) pour la toile, Fabric085 (maille) pour le
// bandeau intérieur. L'intérieur est visible : toile gris foncé, coutures gansées, bandeau.

uniform int part = 0;
uniform vec4 base_col : source_color = vec4(0.086, 0.25, 0.353, 1.0);
uniform vec4 mesh_col : source_color = vec4(0.937, 0.914, 0.863, 1.0);
uniform vec4 inner_col : source_color = vec4(0.20, 0.205, 0.215, 1.0);
uniform vec3 org = vec3(0.0);
uniform vec3 eyes[3];
uniform vec3 tag_c = vec3(8.0, -9.0, 1.0);
uniform sampler2D patch_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 patch_rect = vec4(0.0, -5.3, 7.4, 5.35);   // centre x, y, largeur, hauteur (cm)
uniform sampler2D logo_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D twill_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D twill_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D knit_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D knit_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plastic_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

const float SEAM = 1.2741;      // 73 degrés
const float SEAM2 = 2.2166;     // 127 degrés
const float ZA = -1.6;
const float TW = 9.0;           // une image de sergé = 11 cm

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = (VERTEX - org) * 100.0;
	ln = NORMAL;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// toile : couleur x luminance du tissu (moyenne 0,5), relief de la normale
vec3 cloth(vec2 q, vec3 c, inout vec2 tilt, inout float rg) {
	float a = texture(twill_a, q * TW).r;
	tilt += (texture(twill_n, q * TW).xy * 2.0 - 1.0) * vec2(1.0, -1.0) * 0.75;
	rg = 0.86 + 0.10 * a;
	return c * (0.62 + 0.76 * a);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// toile bleue (pan avant, visière, bouton) : gros sergé à côtes de 3 mm bien lisible, fils
// irréguliers et délavage léger, pour que la matière se voie aussi à distance de jeu
uniform float canvas_k = 1.0;
vec3 canvas(vec2 q, vec3 c, inout vec2 tilt, inout float rg) {
	float a = texture(twill_a, q * 4.0).r;
	float th = clamp((a - 0.5) * 2.6 * canvas_k + 0.5, 0.0, 1.3);
	tilt += (texture(twill_n, q * 4.0).xy * 2.0 - 1.0) * vec2(1.0, -1.0) * 1.5 * canvas_k;
	// fils plus clairs ou plus sombres, dans les deux sens
	float fx = 1.0 - smoothstep(0.35, 0.9, fwidth(q.x * 900.0));
	float slub = (vn(vec2(q.x * 900.0, q.y * 45.0)) - 0.5) * fx + (vn(vec2(q.x * 45.0, q.y * 900.0)) - 0.5) * fx;
	float wash = vn(q * 55.0) * 0.6 + vn(q * 160.0 + 7.0) * 0.4;
	rg = 0.90;
	return mix(c, vec3(dot(c, vec3(0.33))) * 1.5 + 0.02, 0.22 * wash * canvas_k) * (0.45 + 1.05 * th) * (1.0 + 0.40 * slub * canvas_k) * (0.84 + 0.32 * wash);
}
vec3 knit(vec2 q, vec3 c, inout vec2 tilt, inout float rg) {
	float a = texture(knit_a, q * 14.0).r;
	tilt += (texture(knit_n, q * 14.0).xy * 2.0 - 1.0) * vec2(1.0, -1.0) * 0.8;
	rg = 0.95;
	return c * (0.55 + 0.9 * a);
}

// surpiqûre : points de 2,6 mm à la distance d (m) de la ligne, bombés
float stitch(float d, float s, inout vec2 tilt, vec2 dir) {
	float fw = max(fwidth(s) / 0.0036, 0.0);
	float ph = fract(s / 0.0036);
	float len = smoothstep(0.06, 0.18, ph) * (1.0 - smoothstep(0.72, 0.84, ph));
	len = mix(len, 0.65, smoothstep(0.35, 0.9, fw));
	float w = 0.00042;
	float aa = fwidth(d);
	float on = (1.0 - smoothstep(w - 0.0001, w + 0.0002 + aa, abs(d))) * min(1.0, 2.0 * w / max(aa, 1e-6));
	tilt += dir * clamp(d / w, -1.0, 1.0) * on * len * 0.8;
	return on * len;
}

void fragment() {
	vec3 col = base_col.rgb;
	float rg = 0.86;
	float spec = 0.25;
	vec2 tilt = vec2(0.0);
	float occ = 1.0;
	float rim = 0.25;
	vec3 th_col = base_col.rgb * 1.5 + 0.03;
	vec3 inn = inner_col.rgb;
	if (part == 0) {
		float a = UV.x;
		float aa_ = abs(a);
		float r = UV2.x;
		float v = UV2.y;
		float sg = a < 0.0 ? -1.0 : 1.0;
		// ouverture arrière en arche 9,2 x 4,2
		float ax = abs(lp.x);
		float hb = v * 100.0;
		bool back = lp.z < ZA;
		float archd = back ? length(vec2(lp.x / 4.6, hb / 4.2)) - 1.0 : 9.0;
		if (archd < 0.0) {
			discard;
		}
		bool front = aa_ < SEAM;
		bool eye = false;      // oeillet : pas de maille ajourée dessous
		for (int k = 0; k < 3; k++) {
			eye = eye || length(vec3(ax, lp.yz) - eyes[k]) < 0.34;
		}
		// distances aux coutures (m, le long du tour)
		float d1 = (aa_ - SEAM) * r;
		float d2 = (aa_ - SEAM2) * r;
		float d3 = (aa_ - PI) * r;
		float d0 = a * r;
		if (FRONT_FACING) {
			if (front) {
				col = canvas(vec2(a * r, v), base_col.rgb, tilt, rg);
				// écusson brodé de remi, projeté de face
				vec2 pq = vec2((lp.x - patch_rect.x) / patch_rect.z + 0.5, 0.5 - (lp.y - patch_rect.y) / patch_rect.w);
				bool in_p = false;
				float shadow_p = 0.0;
				if (lp.z > 4.0 && all(greaterThan(pq, vec2(-0.03))) && all(lessThan(pq, vec2(1.03)))) {
					vec4 pc = texture(patch_tex, pq);
					vec2 px = 2.0 / vec2(textureSize(patch_tex, 0));
					shadow_p = texture(patch_tex, pq - vec2(0.0, 0.014)).a * (1.0 - pc.a);
					if (pc.a > 0.5) {
						in_p = true;
						vec3 lw = vec3(0.33);
						float l0 = dot(texture(patch_tex, pq + vec2(px.x, 0.0)).rgb - texture(patch_tex, pq - vec2(px.x, 0.0)).rgb, lw);
						float l1 = dot(texture(patch_tex, pq + vec2(0.0, px.y)).rgb - texture(patch_tex, pq - vec2(0.0, px.y)).rgb, lw);
						float ea = texture(patch_tex, pq + vec2(px.x * 3.0, 0.0)).a - texture(patch_tex, pq - vec2(px.x * 3.0, 0.0)).a;
						float eb = texture(patch_tex, pq + vec2(0.0, px.y * 3.0)).a - texture(patch_tex, pq - vec2(0.0, px.y * 3.0)).a;
						col = pc.rgb;
						tilt = vec2(-l0, l1) * 0.8 + vec2(-ea, eb) * 1.3;
						rg = 0.6;
						spec = 0.4;
					}
				}
				if (!in_p) {
					// couture centrale, du bouton jusqu'à l'écusson
					float gr = 1.0 - smoothstep(0.0, 0.0011, abs(d0));
					occ *= 1.0 - 0.45 * gr;
					tilt.x += clamp(d0 / 0.0011, -1.0, 1.0) * gr * 0.9;
					float st = stitch(abs(d0) - 0.0022, v, tilt, vec2(1.0, 0.0));
					// double surpiqûre crème le long du filet (photo)
					float st2 = stitch(d1 + 0.0030, v, tilt, vec2(1.0, 0.0));
					col = mix(col, th_col, st);
					col = mix(col, mesh_col.rgb * 0.92, st2);
					occ *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.0012, -d1)) - 0.5 * shadow_p;
				}
			} else {
				// 4 pans de filet : mailles hexagonales, 3,6 mm, ajourées
				float ac = aa_ < SEAM2 ? 1.745 : 2.679;
				vec2 q = vec2((aa_ - ac) * r, v);
				vec2 p = q / vec2(0.0036, 0.0031);
				vec2 fw2 = fwidth(p);
				float fade = 1.0 - smoothstep(0.28, 0.6, max(fw2.x, fw2.y));
				p.x += 0.5 * mod(floor(p.y), 2.0);
				vec2 f = fract(p) - 0.5;
				vec2 fa = abs(f) * vec2(1.0, 0.86);
				float hx = max(fa.x, dot(fa, vec2(0.5, 0.866)));
				bool solid = eye || d1 < 0.0095 || abs(d2) < 0.0052 || abs(d3) < 0.0052 || v < 0.0105 || archd < 0.10;
				if (eye) {
					col = mesh_col.rgb;
				} else if (!solid) {
					if (hx < 0.30 && fade > 0.5) {
						discard;
					}
					col = mesh_col.rgb * (0.80 + 0.2 * hash(floor(q * 6000.0)));
					// au loin : la maille devient une moyenne (pas de moiré)
					col = mix(mix(col, inn * 0.5, 0.34), col, step(0.5, fade));
					tilt = normalize(f + 1e-4) * smoothstep(0.30, 0.50, hx) * vec2(-1.0, 1.0) * 0.6 * fade;
					rg = 0.8;
				} else {
					col = cloth(q.yx, mesh_col.rgb * 0.96, tilt, rg);
					float e = d1 < 0.0095 ? min(d1, 0.0095 - d1) : (abs(d2) < 0.0052 ? 0.0052 - abs(d2) : (abs(d3) < 0.0052 ? 0.0052 - abs(d3) : (v < 0.0105 ? min(v, 0.0105 - v) : archd * 0.044)));
					float s = (d1 < 0.0095 || abs(d2) < 0.0052 || abs(d3) < 0.0052) ? v : q.x;
					float st = stitch(e - 0.0016, s, tilt, vec2(0.6, 0.6));
					col = mix(col, mesh_col.rgb * 0.74, st * 0.8);
					occ *= 0.72 + 0.28 * smoothstep(0.0, 0.0011, e);
				}
			}
			// oeillets brodés
			for (int k = 0; k < 3; k++) {
				vec3 ec = eyes[k];
				float dd = length(vec3(ax, lp.yz) - ec);
				if (dd < 0.36) {
					float ring = smoothstep(0.12, 0.16, dd) * (1.0 - smoothstep(0.29, 0.34, dd));
					vec3 ecol = front ? base_col.rgb * 0.8 : mesh_col.rgb * 0.88;
					float rays = 0.85 + 0.15 * sin(atan(lp.y - ec.y, ax - ec.x) * 34.0);
					col = mix(col, ecol * rays, max(ring, 1.0 - smoothstep(0.12, 0.14, dd)));
					if (dd < 0.13) {
						col = vec3(0.01);
					}
				}
			}
			// petite étiquette noire pliée, couture gauche, logo rond
			if (sg > 0.0 && abs(d1 + 0.0015) < 0.0068 && v < 0.0185) {
				vec2 lq = vec2(-(d1 + 0.0015), 0.0098 - v) / 0.0100;
				lq.x = -lq.x;
				col = vec3(0.018) * (0.8 + 0.4 * texture(twill_a, vec2(d1, v) * 22.0).r);
				tilt = vec2(smoothstep(0.0055, 0.0068, abs(d1 + 0.0015)) * sign(d1), 0.0) * 0.6;
				rg = 0.7;
				vec2 q2 = lq + 0.5;
				if (all(greaterThan(q2, vec2(0.0))) && all(lessThan(q2, vec2(1.0)))) {
					vec4 lt = texture(logo_tex, q2);
					col = mix(col, vec3(0.85 * lt.r) + 0.015, lt.a);
				}
				occ = 1.0;
			}
			occ *= 0.75 + 0.25 * smoothstep(0.0, 0.006, v);
		} else {
			// --- intérieur : toile gris foncé texturée, coutures gansées, bandeau en maille
			vec2 q = vec2(a * r, v);
			if (!front) {
				float ac = aa_ < SEAM2 ? 1.745 : 2.679;
				vec2 qm = vec2((aa_ - ac) * r, v);
				vec2 p = qm / vec2(0.0036, 0.0031);
				vec2 fw2 = fwidth(p);
				float fade = 1.0 - smoothstep(0.28, 0.6, max(fw2.x, fw2.y));
				p.x += 0.5 * mod(floor(p.y), 2.0);
				vec2 fa = abs(fract(p) - 0.5) * vec2(1.0, 0.86);
				float hx = max(fa.x, dot(fa, vec2(0.5, 0.866)));
				bool solid = eye || d1 < 0.0095 || abs(d2) < 0.0052 || abs(d3) < 0.0052 || v < 0.030 || archd < 0.10;
				if (!solid && hx < 0.30 && fade > 0.5) {
					discard;
				}
			}
			col = cloth(q, inn, tilt, rg);
			float ds = min(min(abs(d0), abs(d1)), min(abs(d2), abs(d3)));
			if (ds < 0.0065) {
				// ganse cousue sur chaque couture
				col = cloth(q.yx * 1.4, inn * 1.35, tilt, rg);
				float st = stitch(ds - 0.0048, v, tilt, vec2(1.0, 0.0));
				col = mix(col, inn * 2.4, st);
				occ *= 0.7 + 0.3 * smoothstep(0.0, 0.0012, abs(ds - 0.0065));
			}
			if (v < 0.030) {
				tilt = vec2(0.0);
				col = knit(q, inn * 0.85, tilt, rg);
				float st = stitch(v - 0.0275, q.x, tilt, vec2(0.0, 1.0));
				col = mix(col, inn * 2.4, st);
				occ *= 0.65 + 0.35 * smoothstep(0.0, 0.002, abs(v - 0.030));
			}
			occ *= 0.8;
			rim = 0.1;
		}
	} else if (part == 1) {
		bool under = UV.y < -0.5;
		float t = under ? -1.0 - UV.y : UV.y;
		float l = UV2.y / max(t, 0.02);
		float de = (1.0 - t) * l;                 // distance au bord (m)
		col = canvas(vec2(UV2.x, lp.z * 0.01), base_col.rgb * (under ? 0.8 : 1.0), tilt, rg);
		float st = 0.0;
		for (int k = 0; k < 6; k++) {
			st += stitch(de - 0.0045 - float(k) * 0.0065, UV2.x * 1.15, tilt, vec2(0.0, 1.0)) * step(0.004, UV2.y);
		}
		col = mix(col, th_col, min(st, 1.0) * 0.9);
		occ *= 0.55 + 0.45 * smoothstep(0.0, 0.007, UV2.y);
		if (under) {
			occ *= 0.85;
		}
	} else if (part == 2) {
		col = canvas(lp.xz * 0.01, base_col.rgb * 0.92, tilt, rg);
	} else {
		// fermeture à pressions : plastique souple bleu
		col = base_col.rgb * 1.1;
		tilt = (texture(plastic_n, UV * 20.0).xy * 2.0 - 1.0) * 0.4;
		rg = 0.38;
		spec = 0.5;
		rim = 0.0;
	}
	ALBEDO = col * mix(occ, 1.0, 0.3);
	AO = occ;
	ROUGHNESS = rg;
	SPECULAR = spec;
	RIM = rim;
	RIM_TINT = 0.6;
	vec3 nn = NORMAL;
	if (!FRONT_FACING) {
		nn = -nn;
	}
	NORMAL = normalize(nn + TANGENT * tilt.x - BINORMAL * tilt.y);
}
