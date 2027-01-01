// Bas du gréement qui reste sur le pied de mât (SailRig.set_foot_shift) : l'amorti du clapot fait monter et
// descendre le gréement par rapport à la planche ; l'écart est repris sous le wishbone, en plein au pied.
// xyz : écart au pied (m, repère du gréement tourné), w : hauteur où il s'annule.
instance uniform vec4 foot_shift = vec4(0.0, 0.0, 0.0, 1.0);

vec3 foot_shifted(vec3 p) {
	return p + foot_shift.xyz * clamp(1.0 - p.y / foot_shift.w, 0.0, 1.0);
}
