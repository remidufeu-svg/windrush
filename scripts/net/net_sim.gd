extends RefCounted
## Partie multijoueur simulée : des joueurs fictifs remplissent le lobby de l'hôte, avec un pseudo et une
## tenue. En jeu, ce sont les planchistes IA (ai_crowd.gd) qui jouent leur rôle. Rien ne part sur le
## réseau et aucun vrai joueur ne s'y mélange. Jamais plus de joueurs que le vrai jeu (Proto.MAX_PLAYERS).

const RiderLook := preload("res://scripts/player/rider_look.gd")

## Pseudos inventés (16 caractères au plus, comme dans le lobby).
const NAMES := ["Noroit29", "JibeMachine", "SaltyLou", "Ti_Ponant", "SheetHappens", "Kelpie", "MrCatapulte",
	"Zephyra", "Planing_Queen", "Clapot", "FullPower7", "Gwenn_Ar_Mor", "Spindrift", "Tonton_Fin"]

## Identifiants négatifs : impossibles pour un vrai joueur.
static func is_bot(id: int) -> bool:
	return id < 0

static func id_of(i: int) -> int:
	return -(i + 1)

## n joueurs fictifs, prêts : id -> fiche de lobby. Les pseudos de « taken » sont évités.
static func make(n: int, taken: Array) -> Dictionary:
	var pool := NAMES.filter(func(s: String) -> bool: return not taken.has(s))
	pool.shuffle()
	var out := {}
	for i in mini(n, pool.size()):
		out[id_of(i)] = {"name": pool[i], "gear": {}, "look": RiderLook.ai_look(randi()), "in_game": false,
			"slot": 0, "ready": true}
	return out
