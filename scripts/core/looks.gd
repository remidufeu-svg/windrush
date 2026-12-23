class_name Looks
extends RefCounted
## Styles d'image (Réglages > Graphismes > Image > Style d'image). 22 déc. : remi veut comparer
## plusieurs rendus les plus photo réalistes possible. Aucun coût en plus : un style ne fait que
## piloter des réglages qui existent déjà (tonemap de l'Environment, ses ajustements, le glow,
## et les uniforms de post.gdshader : courbe, teintes, vignette, grain, noirs relevés).
## 0 = ORIGINE : exactement le rendu d'avant (tous les multiplicateurs à 1, mêmes teintes).

const NAMES := ["Origine", "Naturel", "Cinéma", "Magazine", "Atlantique"]
const DESCS := [
	"Origine : le rendu du jeu avant les styles.",
	"Naturel : étalonnage neutre de boîtier reflex, contraste doux, couleurs fidèles.",
	"Cinéma : tonemap filmique, tons chauds dans les lumières, ombres bleu-vert, grain marqué.",
	"Magazine : contraste franc, ciel et mer bleu profond, image nette de photo de sport.",
	"Atlantique : lumière froide de Bretagne, bleu-gris, saturation retenue, voile de brume.",
]

## tm : tonemap (Environment.TONE_MAPPER_*), tw : point blanc, exp / glow : multiplicateurs de
## l'exposition et du halo, e_c / e_s / e_b : multiplicateurs contraste / saturation / luminosité
## de l'Environment ; post : uniforms de post.gdshader (contrast, saturation, brightness, tints),
## vig / grain / lift : force de la vignette, du grain et des noirs relevés (1 = d'origine).
const DATA := [
	{ # ORIGINE
		"tm": Environment.TONE_MAPPER_AGX, "tw": 1.0, "exp": 1.0, "glow": 1.0,
		"e_c": 1.0, "e_s": 1.0, "e_b": 1.0,
		"contrast": 1.15, "saturation": 0.98, "brightness": 1.14,
		"shadow_tint": Vector3(0.93, 1.0, 1.05), "high_tint": Vector3(1.04, 1.01, 0.96),
		"vig": 1.0, "grain": 1.0, "lift": 1.0,
	},
	{ # NATUREL : reflex, JPEG « standard »
		"tm": Environment.TONE_MAPPER_AGX, "tw": 1.0, "exp": 1.0, "glow": 0.7,
		"e_c": 0.93, "e_s": 1.0, "e_b": 1.0,
		"contrast": 1.04, "saturation": 1.0, "brightness": 1.05,
		"shadow_tint": Vector3(0.98, 1.0, 1.02), "high_tint": Vector3(1.02, 1.0, 0.98),
		"vig": 0.55, "grain": 0.4, "lift": 0.8,
	},
	{ # CINÉMA : Filmic, lumières chaudes, ombres teal
		"tm": Environment.TONE_MAPPER_FILMIC, "tw": 6.0, "exp": 0.95, "glow": 1.15,
		"e_c": 1.0, "e_s": 0.95, "e_b": 1.0,
		"contrast": 1.14, "saturation": 0.9, "brightness": 1.06,
		"shadow_tint": Vector3(0.84, 1.0, 1.1), "high_tint": Vector3(1.11, 1.01, 0.88),
		"vig": 1.25, "grain": 1.3, "lift": 1.3,
	},
	{ # MAGAZINE : contraste fort, bleu profond
		"tm": Environment.TONE_MAPPER_AGX, "tw": 1.0, "exp": 1.0, "glow": 0.85,
		"e_c": 1.05, "e_s": 1.08, "e_b": 1.0,
		"contrast": 1.2, "saturation": 1.1, "brightness": 1.1,
		"shadow_tint": Vector3(0.9, 0.99, 1.1), "high_tint": Vector3(1.03, 1.0, 0.97),
		"vig": 0.4, "grain": 0.15, "lift": 0.45,
	},
	{ # ATLANTIQUE : froid, bleu-gris, brume légère
		"tm": Environment.TONE_MAPPER_AGX, "tw": 1.0, "exp": 1.03, "glow": 1.0,
		"e_c": 0.96, "e_s": 0.88, "e_b": 1.0,
		"contrast": 1.06, "saturation": 0.86, "brightness": 1.1,
		"shadow_tint": Vector3(0.9, 0.99, 1.08), "high_tint": Vector3(0.98, 1.0, 1.02),
		"vig": 0.8, "grain": 0.6, "lift": 1.6,
	},
]

static func cur() -> Dictionary:
	return DATA[clampi(int(Settings.q.get("look", 0)), 0, DATA.size() - 1)]
