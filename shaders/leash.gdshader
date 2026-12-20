shader_type spatial;
render_mode cull_disabled;
// Leashs du windfoil (scripts/player/leash_fx.gd). UV : x = tour du tube (0..1), y = longueur (m).
// coil : spirale de leash de planche, spires de fil de 4,5 mm qui s'écartent quand le leash
// s'étire (stretch = écartement / longueur au repos) ; de loin, tube plein un peu plus sombre.
// Sinon bout tressé (chevrons de tresse).

uniform vec4 col : source_color = vec4(0.06, 0.065, 0.07, 1.0);
uniform bool coil = false;
uniform float stretch = 1.0;
uniform float total = 1.0;

void fragment() {
	vec3 c = col.rgb;
	float rough = 0.55;
	if (coil) {
		float pitch = 0.0048 * max(stretch, 1.0);
		float ph = UV.y / pitch - UV.x;
		float f = fract(ph);
		float w = clamp(0.0045 / pitch, 0.0, 1.0);          // part pleine d'une spire
		float aa = fwidth(ph) * 1.5;
		float near_k = 1.0 - smoothstep(0.25, 0.6, aa);       // 1 : spires visibles
		float wire = 1.0 - smoothstep(w - aa, w + aa, f);
		// rondeur du fil : plus sombre sur les bords de la spire
		float edge = sin(clamp(f / max(w, 0.001), 0.0, 1.0) * PI);
		c *= mix(0.75, mix(0.55, 1.15, edge), near_k);
		if (near_k > 0.5 && wire < 0.5 && w < 0.97) {
			discard;
		}
		rough = 0.4;
	} else {
		float br = fract(UV.y * 260.0 + UV.x * 3.0) + fract(UV.y * 260.0 - UV.x * 3.0);
		c *= 0.82 + 0.18 * abs(br - 1.0);
		rough = 0.8;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
}
