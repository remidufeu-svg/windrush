# Gamme de planches BABOU (données seules, rien de branché)

Un fichier JSON par famille. Modifier les chiffres ici, le code les lira plus tard.

| Fichier | Famille | Modèle | Volume | L x l (cm) | Aileron | Vent (nds) |
|---|---|---|---|---|---|---|
| freeride.json | Freeride (défaut) | BABOU GLIDE | 125 L | 240 x 74 | 40 cm | 12-28 |
| slalom.json | Slalom / Vitesse | BABOU STARSHIPS | 100 L | 234 x 78 | 44 cm | 16-35 |
| wave.json | Vague | BABOU REEF | 84 L | 226 x 58 | 3 x 19 cm | 18-40 |
| freestyle.json | Freestyle | BABOU TWIST | 98 L | 232 x 64 | 17 cm | 12-28 |
| foil.json | Foil | BABOU SKYFISH | 140 L | 215 x 85 | foil mât 95 cm | 8-22 |

## stats (0 à 10, affichées dans Matériel)
vitesse_max, depart_planing, maniabilite, saut, figures, stabilite

## physics (1 = BABOU SLALOM actuel) -> où ça agira dans windsurfer.gd
- plane_on_mult : seuil de déjauge `plane_on` (apply_gear). Plus petit = plane plus tôt.
- speed_mult, drag_mult : `k_plane` (traînée au planing) -> vitesse de pointe.
- turn_mult : `rate` de S.SAILING (direction).
- jibe_turn_mult : `rate_j` de S.JIBE.
- jump_mult : impulsion du saut volontaire (`jv`).
- air_lift_mult : portance en l'air.
- control_mult : `_capacity` (force de voile tenable avant d'être arraché).
- chop_mult : secousses dans le clapot (heave / pitch / chatter).
- displacement_mult : `K_DISP` (traînée avant le planing, gros volume = moins).
- trick_mult, spin_rate_mult (freestyle) : vitesse et note des figures.
- default_fin_cm : aileron proposé par défaut.
- foil (foil.json) : physique de vol à écrire (décollage 4,6 m/s, hauteur 0,55 m).

## tiers (niveaux achetables en FINS)
club 1 500, série 6 000, pro 20 000. Leurs multiplicateurs se multiplient avec physics.
Slalom : le modèle actuel "slalom" = club, "rocket" = pro (legacy_ids).
