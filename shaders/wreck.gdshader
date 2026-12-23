shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Épave (scripts/world/bretagne/epave.gd) : acier peint, écaillé, rouillé, concrétions et algues.
// COLOR.r zone de peinture (0 coque, 0,25 blanc, 0,5 ocre, 0,75 pont, 1 acier nu)
// COLOR.g distance au bord déchiré (0 = bord), COLOR.b occlusion, COLOR.a matière (0 acier, 0,5 goémon, 1 noir)
// UV en mètres (v vers le bas sur les parois), UV2.x hauteur sur la quille (9 = sans marques), UV2.y tirage

#include "res://shaders/cloud_shadow.gdshaderinc"

uniform sampler2D tex_rust : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_rust : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_paint : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mask : filter_linear_mipmap_anisotropic, repeat_enable; // R écaille, G rugosité, B taches
uniform sampler2D tex_name : filter_linear_mipmap_anisotropic, repeat_disable;

uniform vec3 hull_col : source_color = vec3(0.17, 0.25, 0.30);
uniform vec3 boot_col : source_color = vec3(0.33, 0.15, 0.12);
uniform vec3 white_col : source_color = vec3(0.66, 0.65, 0.60);
uniform vec3 ochre_col : source_color = vec3(0.56, 0.42, 0.23);
uniform vec3 deck_col : source_color = vec3(0.27, 0.33, 0.29);
uniform float wear = 0.0;        // -0,3 plus de peinture, +0,3 plus de rouille
uniform float rust_sat = 0.72;   // saturation de la rouille
uniform float tide = 0.0;        // niveau de la mer dans le monde
uniform float detail_far = 160.0;

varying vec3 wp;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
// balanes : x = intérieur du cône (0..1), y = tirage de la cellule
vec2 barnacle(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float best = 9.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		float r = h21(i + g);
		vec2 o = g + vec2(r, h21(i + g + 17.0)) * 0.8 + 0.1 - f;
		float d = length(o) / (0.35 + 0.3 * r);
		if (d < best) { best = d; id = r; }
	}
	return vec2(1.0 - clamp(best, 0.0, 1.0), id);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float y = wp.y - tide;
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(detail_far * 0.4, detail_far, dist);
	vec3 gn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float back = FRONT_FACING ? 0.0 : 1.0;
	float edge = COLOR.g;
	float ao = COLOR.b;
	vec3 col;
	float rough;
	float metal = 0.0;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float nk = 1.0;

	if (COLOR.a > 0.75) {
		col = vec3(0.012, 0.014, 0.015);
		rough = 0.25;
	} else if (COLOR.a > 0.25) {
		// goémon : brun-olive, plus clair au bout, luisant
		float t = UV.y;
		col = mix(vec3(0.028, 0.022, 0.009), vec3(0.085, 0.064, 0.020), t * 0.6 + 0.4 * COLOR.r);
		col = mix(col, vec3(0.045, 0.065, 0.018), step(0.85, COLOR.r) * 0.7);
		rough = 0.55;
	} else {
		vec2 uv = UV + vec2(UV2.y * 3.7, 0.0);
		vec3 m1 = texture(tex_mask, uv * 0.43).rgb;
		vec3 m2 = texture(tex_mask, uv * 0.063 + 0.37).rgb;
		float streak = texture(tex_mask, vec2(uv.x * 0.31, uv.y * 0.022)).b;
		float big = vn(uv * vec2(0.23, 0.3) + UV2.y * 9.0);

		// --- acier rouillé
		vec3 r1 = texture(tex_rust, uv * 0.27).rgb;
		vec3 r2 = texture(tex_rust, uv * 0.071 + 0.2).rgb;
		vec3 rust = r1 * (0.35 + r2 * 2.6);
		rust *= mix(0.62, 1.3, smoothstep(0.25, 0.8, m2.b * 0.6 + big * 0.4));
		rust = mix(vec3(dot(rust, vec3(0.3, 0.59, 0.11))), rust, rust_sat) * vec3(0.94, 1.06, 0.96);
		rust = mix(rust, rust.r * vec3(1.05, 0.66, 0.40), 0.55);
		// écailles sombres de calamine, dépôt clair orangé
		rust = mix(rust, vec3(0.055, 0.042, 0.036), smoothstep(0.62, 0.8, m1.b * 0.55 + (1.0 - big) * 0.45) * 0.75);
		rust = mix(rust, vec3(0.36, 0.20, 0.10), smoothstep(0.6, 0.85, streak * 0.5 + m1.b * 0.5) * 0.35);
		col = rust;
		rough = mix(0.72, 0.95, m1.g);
		nm = texture(nrm_rust, uv * 0.27).rgb;
		nk = 1.1;

		// --- peinture
		float z = COLOR.r;
		if (z < 0.9 && back < 0.5) {
			vec3 pc = hull_col;
			float keep = 0.52;
			if (z > 0.6) { pc = deck_col; keep = 0.3; }
			else if (z > 0.4) {
				pc = ochre_col;
				keep = 0.55;
				// cheminée : bandeau blanc puis sommet noir
				if (UV2.x > 19.0) {
					pc = mix(pc, white_col, smoothstep(21.35, 21.38, UV2.x));
					pc = mix(pc, vec3(0.05), smoothstep(22.25, 22.28, UV2.x));
				}
			}
			else if (z > 0.12) { pc = white_col; keep = 0.80; }
			else if (UV2.x < 8.95) {
				// ancienne flottaison du navire : elle penche avec la coque
				float hb = UV2.x;
				float line = smoothstep(3.55, 3.60, hb);
				float white_line = line * (1.0 - smoothstep(3.80, 3.85, hb));
				pc = mix(boot_col, hull_col, line);
				pc = mix(pc, white_col, white_line);
				keep = mix(0.42, 0.52, line);
			}
			if (z < 0.12 && UV2.y != 0.5) {
				// nom à la proue, sur les deux bords (la coque bâbord est dépliée en 60 - z)
				vec2 q;
				q.x = UV2.y < 0.5 ? (-19.4 - UV.x) / 5.5 : (84.9 - UV.x) / 5.5;
				q.y = (UV.y + 8.75) / 1.3;
				if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
					pc = mix(pc, white_col * 1.05, textureLod(tex_name, q, 0.0).r);
				}
			}
			// quantité de peinture : moins près des déchirures, au ras de l'eau et en bas des coulures
			float amt = keep - wear;
			amt -= (1.0 - smoothstep(0.0, 0.9, edge)) * 0.55;
			amt -= (1.0 - smoothstep(0.3, 2.6, y)) * 0.32;
			amt += (big - 0.5) * 0.7 + (m2.r - 0.6) * 0.3;
			amt -= smoothstep(0.55, 0.85, streak) * 0.16;
			float chip = m1.r - (1.0 - amt) * 0.95 + 0.12;
			float paint = smoothstep(-0.03, 0.03, chip);
			float rim = paint * (1.0 - smoothstep(0.02, 0.26, chip));
			// peinture farinée, salie, coulures de rouille
			vec3 p2 = pc * (0.80 + 0.32 * m2.b) * (0.9 + 0.2 * vn(uv * 2.7));
			p2 = mix(p2, vec3(dot(p2, vec3(0.33))) * 1.12, 0.22);
			float run = smoothstep(0.42, 0.78, streak * 0.75 + (1.0 - big) * 0.35);
			p2 = mix(p2, vec3(0.27, 0.14, 0.07), run * 0.62);
			p2 = mix(p2, vec3(0.30, 0.15, 0.07), rim * 0.6);
			col = mix(col, p2, paint);
			rough = mix(rough, 0.58 + 0.2 * m1.g, paint);
			nm = mix(nm, texture(nrm_paint, uv * 0.43).rgb, 0.7);
		} else if (back > 0.5) {
			// intérieur : rouille noire, humide
			col *= 0.42;
			ao *= 0.6;
		}

		// --- virures, joints et rivets de la coque
		if (z < 0.12 && UV2.x < 8.95) {
			float sy = UV2.x / 1.32;
			float row = floor(sy);
			float fy = fract(sy);
			float px = UV.x / 4.6 + row * 0.37;
			float fx = fract(px);
			float dy = min(fy, 1.0 - fy) * 1.32;
			float dx = min(fx, 1.0 - fx) * 4.6;
			float w = max(0.012, fwidth(UV.x) * 0.8);
			float seam = max(1.0 - smoothstep(w, w * 2.2, dy), 1.0 - smoothstep(w, w * 2.2, dx));
			col *= 1.0 - 0.5 * seam * min(1.0, 0.03 / w);
			col *= 0.9 + 0.2 * h21(vec2(floor(px), row));
			// rivets de près
			if (dist < 40.0) {
				float rk = 1.0 - smoothstep(20.0, 40.0, dist);
				vec2 rc = vec2(fract(UV.x / 0.13) - 0.5, (dy - 0.07) / 0.13);
				vec2 rd = vec2((dx - 0.07) / 0.13, fract(UV2.x / 0.13) - 0.5);
				float a = length(rc);
				float b = length(rd);
				float rv = max(1.0 - smoothstep(0.14, 0.2, a), 1.0 - smoothstep(0.14, 0.2, b)) * rk;
				float ring = max(smoothstep(0.32, 0.2, a), smoothstep(0.32, 0.2, b)) * rk;
				col = mix(col, vec3(0.19, 0.10, 0.06), ring * 0.4);
				col *= 1.0 + 0.35 * rv;
			}
		}
		// chant déchiré : métal rongé, brun vif puis noir
		float lip = 1.0 - smoothstep(0.0, 0.22, edge);
		if (z < 0.9) col = mix(col, rust * 1.15, lip * 0.8);

		// fientes sur les dessus
		float top = smoothstep(0.55, 0.9, gn.y) * step(2.0, y) * (1.0 - back);
		float gu = smoothstep(0.66, 0.78, vn(wp.xz * 1.9) * 0.6 + vn(wp.xz * 6.0) * 0.4);
		col = mix(col, vec3(0.60, 0.59, 0.54), gu * top * 0.7);

		// --- la mer : bandes horizontales dans le monde
		float wob = (vn(wp.xz * 0.45 + y * 0.3) - 0.5) * 0.9 + (vn(vec2(wp.x + wp.z, y) * 2.6) - 0.5) * 0.45;
		float yy = y + wob;
		float wet = 1.0 - smoothstep(0.9, 2.3, yy);
		float weed = 1.0 - smoothstep(0.35, 0.75, yy);
		float flat_top = smoothstep(0.55, 0.85, gn.y) * (1.0 - back);
		float barn = (1.0 - smoothstep(0.95, 1.5, yy)) * smoothstep(0.0, 0.6, yy) * (1.0 - 0.85 * flat_top);
		weed *= 1.0 - 0.45 * flat_top;
		col *= mix(1.0, 0.52, wet);
		rough = mix(rough, mix(0.38, 0.6, flat_top), wet * 0.8);
		// algues vertes puis brunes
		float gr = vn(wp.xz * 3.1 + y * 2.0) * 0.6 + vn(vec2(wp.x - wp.z, y) * 9.0) * 0.4;
		float green = (1.0 - smoothstep(0.7, 1.25, yy)) * smoothstep(0.35, 0.6, gr);
		col = mix(col, vec3(0.075, 0.095, 0.032) * (0.6 + 0.8 * gr), green * 0.75);
		col = mix(col, vec3(0.050, 0.040, 0.018) * (0.5 + 1.1 * gr), weed * 0.85);
		// balanes : vraies cellules de près, voile gris clair au loin
		float dens = smoothstep(0.46, 0.66, vn(vec2(wp.x + wp.z * 0.7, y * 1.3) * 0.9) * 0.4 + vn(vec2(wp.x - wp.z, y) * 3.3) * 0.35 + vn(vec2(wp.x + wp.z, y) * 11.0) * 0.25);
		float bk = barn * dens;
		if (bk > 0.02) {
			float bn = 1.0 - smoothstep(5.0, 16.0, dist);
			vec3 bcol = vec3(0.30, 0.285, 0.245);
			if (bn > 0.0) {
				vec2 bp = UV * 36.0;
				vec2 b = barnacle(bp);
				float cone = smoothstep(0.05, 0.3, b.x);
				float hole = smoothstep(0.72, 0.85, b.x);
				vec3 bc = mix(col * 0.6, bcol * (0.75 + 0.5 * b.y), cone);
				bc = mix(bc, vec3(0.08, 0.07, 0.06), hole * 0.8);
				bcol = mix(bcol * 0.62, bc, bn);
			} else {
				bcol *= 0.62;
			}
			col = mix(col, bcol, bk * 0.85);
			rough = mix(rough, 0.85, bk);
		}
		// limon et pied noir sous l'eau
		col *= mix(1.0, 0.55, smoothstep(0.1, -0.7, y));
	}
	ALBEDO = col * cloud_light(wp.xz);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = COLOR.a > 0.25 && COLOR.a < 0.75 ? 0.25 : mix(0.42, 0.2, smoothstep(0.5, 0.85, gn.y));
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nk * near;
}
