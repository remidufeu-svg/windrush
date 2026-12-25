shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"

// Map Bretagne, dérivé de porz_rock_big (teinte du paysage par bio_tex). Gros blocs de granit (rock_big.gd). Même granit que le relief (porz_common), plus :
//  - couleurs de sommet du maillage : cavité (R), fissure (G), alvéole de tafoni (B), côte de feuillet (A) ;
//  - photo lue à deux échelles (9 m et 24 m) : plus de motif qui se répète sur un bloc de 20 m ;
//  - grain fin de la normal map (1 m) de près seulement ;
//  - fissures noircies avec coulures de rouille, coulures d'eau verticales, croûte de sel au bord des alvéoles,
//    patchs rosés / gris propres à chaque bloc.
// Coût : +6 lectures de texture dans les 70 m, aucune au-delà de 240 m.

#include "res://shaders/porz_common.gdshaderinc"
#include "res://shaders/porz_shore.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"

uniform sampler2D bio_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 splat_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float big_k = 1.0;          // 0 = ancien rendu du granit (comparaison)
uniform float far_uv = 0.037;       // 2e échelle de la photo (anti-répétition)
uniform float grain_uv = 0.9;       // grain fin
uniform float grain_nk = 0.55;
uniform vec3 roc_rose : source_color = vec3(0.75, 0.62, 0.55);
uniform vec3 roc_penhir : source_color = vec3(0.66, 0.64, 0.60);
uniform vec3 roc_raz : source_color = vec3(0.53, 0.465, 0.405);
uniform vec3 roc_gris : source_color = vec3(0.52, 0.51, 0.49);
uniform vec3 roc_beige : source_color = vec3(0.62, 0.55, 0.46);
uniform vec3 rust_col : source_color = vec3(0.36, 0.2, 0.1);
uniform vec3 salt_col : source_color = vec3(0.72, 0.7, 0.64);

varying vec3 wp;
varying vec3 wn;
varying vec3 op;
varying vec4 vc;
varying float tint;

// triplanaire qui saute l'axe le moins présent (2 lectures au lieu de 3 en général)
vec3 tri2(sampler2D t, vec3 p, vec3 bw, float sc) {
	vec3 c = vec3(0.0);
	float w = 0.0;
	if (bw.x > 0.12) { c += texture(t, p.zy * sc).rgb * bw.x; w += bw.x; }
	if (bw.y > 0.12) { c += texture(t, p.xz * sc).rgb * bw.y; w += bw.y; }
	if (bw.z > 0.12) { c += texture(t, p.xy * sc).rgb * bw.z; w += bw.z; }
	return c / max(w, 0.001);
}
vec3 trin2(sampler2D t, vec3 p, vec3 n, vec3 bw, float sc, float k) {
	vec3 acc = vec3(0.0);
	float w = 0.0;
	vec3 sg = sign(n);
	if (bw.x > 0.12) {
		vec3 tx = texture(t, p.zy * sc).rgb * 2.0 - 1.0;
		tx.x *= sg.x;
		acc += vec3(tx.xy * k + n.zy, abs(tx.z) * n.x).zyx * bw.x; w += bw.x;
	}
	if (bw.y > 0.12) {
		vec3 ty = texture(t, p.xz * sc).rgb * 2.0 - 1.0;
		ty.x *= sg.y;
		acc += vec3(ty.xy * k + n.xz, abs(ty.z) * n.y).xzy * bw.y; w += bw.y;
	}
	if (bw.z > 0.12) {
		vec3 tz = texture(t, p.xy * sc).rgb * 2.0 - 1.0;
		tz.x *= -sg.z;
		acc += vec3(tz.xy * k + n.xy, abs(tz.z) * n.z) * bw.z; w += bw.z;
	}
	return normalize(acc / max(w, 0.001));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	op = VERTEX;
	vc = COLOR;
	if (min(vc.r, min(vc.g, vc.b)) > 0.999) vc = vec4(1.0, 0.0, 0.0, 0.5);   // bloc lointain sans couleurs de sommet
	tint = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec3 n0 = normalize(wn);
	float near = pz_near(wp, CAMERA_POSITION_WORLD);
	vec3 nrm;
	float rough;
	float cav;
	vec3 col = pz_granite(wp, n0, near, tint, nrm, rough, cav);
	vec4 bt4 = texture(bio_tex, (wp.xz - splat_rect.xy) / splat_rect.zw);
	vec3 bc = roc_beige * max(1.0 - dot(bt4, vec4(1.0)), 0.0) + roc_rose * bt4.r + roc_penhir * bt4.g + roc_raz * bt4.b + roc_gris * bt4.a;
	col *= mix(vec3(0.7), bc / granite_col, smoothstep(0.7, 2.6, wp.y + (tint - 0.5)));
	float k = big_k;
	if (k > 0.0) {
		vec3 bw = pz_bw(n0);
		// patchs propres au bloc : rosé / gris
		float pa = pz_fbm(op.xz * 1.7 + op.y * 1.3 + tint * 9.0);
		col *= mix(vec3(1.0), mix(vec3(0.96, 0.97, 1.0), vec3(1.04, 0.98, 0.94), smoothstep(0.35, 0.65, pa)), k);
		if (near > 0.0) {
			// 2e échelle de la photo, décalée : casse la répétition à 9 m
			vec3 t2 = tri2(tex_granite, wp + vec3(37.0, 11.0, 23.0), bw, far_uv);
			float l2 = dot(t2, vec3(0.299, 0.587, 0.114));
			col *= mix(1.0, clamp(l2 / 0.36, 0.7, 1.3), near * 0.8 * k);
			// grain fin de la normal map
			vec3 nf = trin2(nrm_granite, wp * 1.0 + vec3(5.0, 3.0, 9.0), n0, bw, grain_uv, grain_nk);
			nrm = normalize(nrm + (nf - n0) * near * k);
		}
		// coulures d'eau : rubans verticaux sombres sur les flancs
		float side = 1.0 - smoothstep(0.55, 0.95, abs(n0.y));
		float st = pz_vn(vec2((op.x + op.z * 0.7) * 5.5, wp.y * 0.16)) * 0.65 + pz_vn(vec2((op.x - op.z) * 14.0, wp.y * 0.4)) * 0.35;
		float streak = smoothstep(0.52, 0.8, st) * side * smoothstep(0.3, 2.5, wp.y);
		col *= 1.0 - 0.28 * streak * k;
		// fissures : fond noir, bord rouillé qui coule
		float cr = vc.g;
		float crw = smoothstep(0.04, 0.55, cr);
		float rs = 0.4 + 0.6 * pz_vn(vec2((op.x + op.z) * 6.0, wp.y * 0.28));
		vec3 rusty = mix(col, rust_col * (0.7 + 0.6 * pz_vn(wp.xz * 3.0)), 0.18 * smoothstep(0.0, 0.6, crw) * rs);
		col = mix(col, rusty, k);
		col = mix(col, col * 0.12, smoothstep(0.12, 0.7, cr) * k);
		// fines rayures de la photo (creux) : plus sombres et plus contrastees
		col *= mix(1.0, mix(0.42, 1.0, smoothstep(0.05, 0.6, cav)), near * k);
		// alvéoles : intérieur sombre et abrité, bord clair (croûte de sel)
		float pit = vc.b;
		float rim = smoothstep(0.02, 0.2, pit) * (1.0 - smoothstep(0.2, 0.6, pit));
		col = mix(col, col * 0.52, smoothstep(0.25, 0.8, pit) * k);
		col = mix(col, salt_col * (0.8 + 0.4 * cav), rim * 0.32 * k);
		// côtes des feuillets : arête un peu plus claire, creux plus sombre
		col *= 1.0 + (vc.a - 0.5) * 0.22 * k;
		// occlusion de cavité du maillage
		cav *= mix(1.0, vc.r, k);
		rough = mix(rough, min(rough + 0.06, 1.0), smoothstep(0.1, 0.7, pit) * k);
	}
	// flaques de marée basse sur les dessus plats
	float pool_k = 0.0;
	if (n0.y > 0.9 && wp.y > 0.15 && wp.y < 3.9 && near > 0.0) {
		vec3 pcol;
		float prim;
		pool_k = sh_pool(wp, n0, col, pcol, prim);
		col = mix(col * mix(1.0, 0.62, prim), pcol, pool_k);
		nrm = normalize(mix(nrm, vec3(0.0, 1.0, 0.0), pool_k));
		rough = mix(mix(rough, 0.42, prim), 0.03, pool_k);
	}
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	ROUGHNESS = rough;
	float ao = mix(0.45, 1.0, smoothstep(-0.6, 0.5, n0.y)) * mix(0.6, 1.0, smoothstep(-0.5, 1.2, wp.y));
	ALBEDO = col * cloud_light(wp.xz);
	AO = mix(ao * cav, 1.0, pool_k);
	AO_LIGHT_AFFECT = 0.4;
	ALBEDO = tune_col(ALBEDO);
	ROUGHNESS = clamp(ROUGHNESS + tune_rough, 0.02, 1.0);
	SPECULAR *= tune_spec;
	SPECULAR = mix(0.35 * ao, 0.55, pool_k);
}
