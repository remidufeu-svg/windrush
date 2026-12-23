shader_type spatial;
// Matière PBR des bouts de harnais. La teinte du PBR d'origine est neutralisée :
// albedo = tint x (luminance de la photo / luminance moyenne)^contrast.
// On garde le grain et les nuances du matériau, mais la couleur vient de CUSTOM.

uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rgh_tex : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_tex = true;
uniform vec3 tint : source_color = vec3(0.5);
uniform float lum_ref = 0.1;
uniform float contrast = 1.0;
uniform float uv_scale_u = 1.0;   // répétitions par unité de U
uniform float uv_scale_v = 1.0;   // répétitions par unité de V (V en mètres)
uniform float normal_k = 1.0;
uniform float rough_mul = 1.0;
uniform float rough_add = 0.0;
uniform float metal = 0.0;
uniform float clear = 0.0;        // vernis (gaine caoutchouc brillante)
uniform float ticks = 0.0;        // 1 = graduations de la sangle (V en mètres)
uniform vec3 tick_col : source_color = vec3(0.9);
uniform float edge_dark = 0.0;
uniform float stitch = 0.0;       // 1 = double couture pointillée près des bords (faces +Z et -Z)
uniform vec3 stitch_col : source_color = vec3(0.6);
uniform float stitch_off = 0.06;  // décalage de la couture au centre de la face (en U)    // assombrit les bords (coutures, ombre de pli)

uniform sampler2D logo_tex : filter_linear_mipmap, repeat_disable;
uniform float logo_on = 0.0;      // 1 = marque sur la face extérieure (U autour de 0,25)
uniform float logo_len = 0.037;   // longueur de la pièce le long de V (m)
uniform float logo_h = 0.0085;    // hauteur des lettres (m)
uniform float logo_flip_u = 0.0;
uniform float logo_flip_v = 0.0;
uniform vec3 logo_col : source_color = vec3(0.95);
uniform float logo_rep = 0.0;     // > 0 : marque répétée le long de la sangle, tous les logo_rep mètres (face +Z)
uniform float logo_w = 0.045;
uniform float logo_fill = 0.62;   // part de la largeur de sangle occupée par les lettres     // longueur du mot le long de la sangle (m)

// Queue de sangle au vent (matières "tail") : tout se fait ici, aucun maillage refait par image.
// sway.xyz = direction où pend la queue (repère du bout, gravité + vent), sway.w = amplitude du battement (rad).
// tail_pivot.xyz = départ de la queue sous la boucle, .w = phase propre à ce bout.
uniform float sway = 0.0;
instance uniform vec4 sway_dir = vec4(0.0, -1.0, 0.0, 0.0);
instance uniform vec4 tail_pivot = vec4(0.0);

varying float v_len;

vec3 rot_ax(vec3 v, vec3 ax, float a) {
	float c = cos(a);
	float s = sin(a);
	return v * c + cross(ax, v) * s + ax * dot(ax, v) * (1.0 - c);
}

void vertex() {
	v_len = UV.y;
	if (sway > 0.5) {
		vec3 r = VERTEX - tail_pivot.xyz;
		float t = max(-r.y, 0.0);                       // distance le long de la queue (m)
		vec3 d0 = vec3(0.0, -1.0, 0.0);
		vec3 d1 = normalize(sway_dir.xyz);
		vec3 ax = cross(d0, d1);
		float sl = length(ax);
		float th = atan(sl, dot(d0, d1));
		ax = sl > 1e-4 ? ax / sl : vec3(1.0, 0.0, 0.0);
		// sangle plutôt rigide (remi 21 déc.) : tenue raide à la sortie de la boucle, elle ne plie
		// que progressivement, surtout vers le bout
		float u = clamp(t / 0.42, 0.0, 1.0);
		float f = 0.85 * u * sqrt(u);
		// battement : onde qui descend la sangle, de plus en plus ample vers le bout
		float k = u * u;
		float ph = tail_pivot.w;
		float w1 = sin(TIME * 7.3 - t * 9.0 + ph) + 0.35 * sin(TIME * 12.1 - t * 16.0 + ph * 1.7);
		float w2 = sin(TIME * 5.2 - t * 7.0 + ph * 2.3) + 0.3 * sin(TIME * 14.3 - t * 19.0 + ph);
		float a1 = th * f + sway_dir.w * k * w1;
		vec3 ax2 = normalize(cross(ax, d1) + vec3(1e-5, 0.0, 0.0));
		float a2 = sway_dir.w * 0.7 * k * w2;
		r = rot_ax(rot_ax(r, ax, a1), ax2, a2);
		NORMAL = rot_ax(rot_ax(NORMAL, ax, a1), ax2, a2);
		TANGENT = rot_ax(rot_ax(TANGENT, ax, a1), ax2, a2);
		VERTEX = tail_pivot.xyz + r;
	}
}

void fragment() {
	vec2 uv = vec2(UV.x * uv_scale_u, UV.y * uv_scale_v);
	vec3 col = tint;
	float rgh = 0.5;
	if (use_tex) {
		vec3 t = texture(alb_tex, uv).rgb;
		float l = dot(t, vec3(0.2126, 0.7152, 0.0722));
		float r = clamp(pow(max(l, 1e-4) / lum_ref, contrast), 0.25, 3.0);
		col = clamp(tint * r, 0.0, 1.0);
		rgh = texture(rgh_tex, uv).r;
		NORMAL_MAP = texture(nrm_tex, uv).rgb;
		NORMAL_MAP_DEPTH = normal_k;
	}
	if (ticks > 0.5) {
		// graduations : trait fin tous les 1 cm, plus long tous les 5 cm
		float cm = v_len * 100.0;
		float d1 = min(fract(cm), 1.0 - fract(cm));
		float d5 = min(fract(cm / 5.0), 1.0 - fract(cm / 5.0)) * 5.0;
		float t1 = 1.0 - smoothstep(0.05, 0.10, d1);
		float t5 = 1.0 - smoothstep(0.05, 0.10, d5);
		float fu = abs(UV.x - 0.25);
		float w_in = 1.0 - smoothstep(0.045, 0.060, fu);
		float w_big = 1.0 - smoothstep(0.085, 0.100, fu);
		float m = max(t1 * w_in, t5 * w_big);
		col = mix(col, tick_col, m);
	}
	if (stitch > 0.5) {
		float fu2 = min(abs(UV.x - 0.25), abs(UV.x - 0.75));
		float line = 1.0 - smoothstep(0.0035, 0.0065, abs(fu2 - stitch_off));
		col = mix(col, stitch_col, line * step(0.45, fract(UV.y * 330.0)) * 0.9);
	}
	if (logo_on > 0.5) {
		// position réelle en travers de la face : le profil est une superellipse p = 6 à 20 segments,
		// donc x est linéaire par morceaux en U (noeuds tous les 1/20)
		float uj = UV.x * 20.0;
		float j0 = floor(uj);
		float c0 = cos(j0 / 20.0 * 6.2831853);
		float c1 = cos((j0 + 1.0) / 20.0 * 6.2831853);
		float fx = mix(sign(c0) * pow(abs(c0), 0.3333), sign(c1) * pow(abs(c1), 0.3333), uj - j0);
		float lu = 0.5 - 0.5 * fx;
		float lv = (v_len / logo_len - 0.5) * (logo_len / logo_h) + 0.5;
		lu = (lu - 0.5) / 0.74 + 0.5;
		if (logo_flip_u > 0.5) lu = 1.0 - lu;
		if (logo_flip_v > 0.5) lv = 1.0 - lv;
		if (lu > 0.0 && lu < 1.0 && lv > 0.0 && lv < 1.0) {
			float lm = texture(logo_tex, vec2(lu, lv)).r;
			col = mix(col, logo_col, lm);
		}
	}
	if (logo_rep > 0.0 && UV.x < 0.5) {
		float uj2 = UV.x * 20.0;
		float k0 = floor(uj2);
		float e0 = cos(k0 / 20.0 * 6.2831853);
		float e1 = cos((k0 + 1.0) / 20.0 * 6.2831853);
		float ax = 0.5 - 0.5 * mix(sign(e0) * pow(abs(e0), 0.3333), sign(e1) * pow(abs(e1), 0.3333), uj2 - k0);
		float tu = fract(v_len / logo_rep) * logo_rep / logo_w;
		float tv = (ax - 0.5) / logo_fill + 0.5;
		if (logo_flip_u > 0.5) tu = 1.0 - tu;
		if (logo_flip_v > 0.5) tv = 1.0 - tv;
		if (tu > 0.0 && tu < 1.0 && tv > 0.0 && tv < 1.0) {
			col = mix(col, logo_col, texture(logo_tex, vec2(tu, tv)).r);
		}
	}
	col *= 1.0 - edge_dark * pow(abs(UV.x - 0.5) * 2.0, 4.0);
	ALBEDO = col;
	ROUGHNESS = clamp(rgh * rough_mul + rough_add, 0.04, 1.0);
	METALLIC = metal;
	CLEARCOAT = clear;
	CLEARCOAT_ROUGHNESS = 0.08;
}
