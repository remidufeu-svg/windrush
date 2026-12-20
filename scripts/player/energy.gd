class_name Energy
extends RefCounted
## Énergie de court terme du planchiste (0..1), active dans TOUS les modes de jeu (remi 13 déc.) :
## libre, course, VITESSE, VAGUE, FREESTYLE, STORM CHALLENGE, écran partagé.
## - Remonte toute seule en naviguant, plus lentement dans l'eau, pas en l'air.
## - Se gagne avec les trucs stylés (figures, boosts, records).
## - Se perd en chute, au R (retour au départ), en pompant, et pendant les figures :
##   on ne peut pas les enchaîner indéfiniment.
## - Basse : pompage moins efficace, rotations en l'air plus lentes ; vide : souffle fort,
##   plus de figure au sol tant qu'on n'a pas récupéré.
## - Haute : appel de saut un peu plus fort.

const REGEN := 0.05           # /s en naviguant (vide -> plein ~20 s)
const REGEN_WATER := 0.02     # /s dans l'eau
const REGEN_DELAY := 2.2      # s sans recharge après une dépense
const FALL_COST := 0.3
const CATAPULT_COST := 0.4
const RESTART_COST := 0.2
const PUMP_COST := 0.085
const AIR_TRICK_DRAIN := 0.32 # /s tant qu'on tient une figure en l'air
const MOVE_COST := 0.28       # figure au sol (FREESTYLE)
const MOVE_REPEAT := 0.14     # en plus si c'est la même que la précédente
const EXHAUST_OUT := 0.3      # à bout de souffle jusqu'à ce niveau
const GASP_EVERY := 2.6       # s entre deux souffles forts

var value := 1.0
var on := false
var exhausted := false
var pump_t := 9.0             # temps depuis le dernier coup de pompe (HUD)
var _ctx := ""
var _hold := 0.0
var _gasp_cd := 0.0
var _p: Node3D

func _init(p: Node3D) -> void:
	_p = p

## Contexte de jeu : énergie active ou non ; remise à plein quand on change de mode.
func _context() -> String:
	var m: Node = _p.main
	if m == null:
		return ""
	var md := str(m.get("mode"))
	if md == "race":
		return "race"
	if md != "free":
		return ""     # menu, matériel...
	if bool(m.get("storm")):
		return "storm"
	var d: Node = m.get("disc")
	if d != null and d.is_active():
		return str(d.id)
	return "free"

func tick(dt: float) -> void:
	var c := _context()
	if c != _ctx:
		_ctx = c
		value = 1.0
		exhausted = false
		_hold = 0.0
	on = c != ""
	pump_t += dt
	_gasp_cd -= dt
	if not on:
		value = 1.0
		exhausted = false
		return
	_hold -= dt
	var st: String = _p.state_name()
	if _hold <= 0.0 and st != "air":
		var r := REGEN if st in ["sailing", "jibe", "tack"] else REGEN_WATER
		value = minf(value + r * dt, 1.0)
	if value <= 0.005:
		exhausted = true
	elif exhausted and value >= EXHAUST_OUT:
		exhausted = false
	if exhausted and _gasp_cd <= 0.0:
		_gasp_cd = GASP_EVERY * randf_range(0.9, 1.15)
		# souffle fort (prise de remi) : on passe outre le délai normal des respirations,
		# c'est l'énergie qui rythme les répétitions (sans toucher à sfx.gd)
		var sfx: Node = _p.main.get("sfx")
		if sfx != null and sfx.has_method("breath"):
			if "_breath_cd" in sfx:
				sfx.set("_breath_cd", 0.0)
			sfx.breath(true, 0.0, 2.0)

func spend(amount: float) -> void:
	if not on or amount <= 0.0:
		return
	value = maxf(value - amount, 0.0)
	_hold = REGEN_DELAY
	if value <= 0.005:
		exhausted = true

func gain(amount: float) -> void:
	if not on:
		return
	value = minf(value + amount, 1.0)

## Gain d'un truc stylé selon les points et le type de récompense.
func reward(pts: int, kind: String) -> void:
	match kind:
		"trick":
			gain(clampf(float(pts) / 4000.0, 0.06, 0.2))
		"boost":
			gain(0.05)
		"good":
			gain(0.04)

func pumped() -> void:
	pump_t = 0.0
	spend(PUMP_COST)

## Efficacité du pompage (1 plein, quasi nulle presque vide ; à bout de souffle on ne pompe plus).
func pump_k() -> float:
	return lerpf(0.05, 1.0, smoothstep(0.0, 0.5, value)) if on else 1.0

## Vitesse des rotations en l'air : plus lentes à énergie basse (figures plus risquées).
func air_k() -> float:
	return lerpf(0.6, 1.0, smoothstep(0.0, 0.35, value)) if on else 1.0

## Appel de saut : un peu plus fort énergie pleine.
func jump_k() -> float:
	return 1.0 + 0.08 * smoothstep(0.7, 1.0, value) if on else 1.0

func hud() -> Dictionary:
	return {"on": on, "v": value, "out": exhausted, "pump_t": pump_t}
