extends RefCounted
## Vibrations de la manette : un seul mélangeur pour tout ce que le joueur sent dans les mains.
##
## Règle (remi, 29 déc. 2026, essai manette en main : « beaucoup trop puissant, trop continu ») :
## - AUCUN fond continu. Mer plate, vol en foil, traction de la voile, saut : silence ;
## - des coups courts, sur les impacts et sur les crêtes de clapot, dosés par la taille de la crête et la vitesse ;
## - chaque planche a sa signature (BOARDS) : on doit la reconnaître les yeux fermés ;
## - seul ce qui prévient d'une chute bat un peu plus longtemps (catapulte).
##
## Deux moteurs dans une manette Xbox : weak = petit, rapide, sec ; strong = gros, grave, sourd.
## Tout passe par hit() et tick() : Input.start_joy_vibration appelé ailleurs effacerait le reste.

const Pad := preload("res://scripts/core/pad.gd")

# --- Réglages ----------------------------------------------------------------------
const MASTER := 0.6          # force des chocs demandés par le jeu (chutes, rochers, manœuvres, départ)
const CREST_FULL := 3.4      # m/s : écart de vitesse verticale de l'eau d'une crête qui tape à fond
const CREST_REL := 0.6       # une crête tape si elle dépasse 60 % de la moyenne des dernières : du rythme, pas un roulement
const FELT := 0.13           # sous ce niveau un coup court ne se sent pas : on ne l'envoie pas
const ALERT := 0.36          # battement avant la catapulte
const PUFF := 0.24           # rafale qui charge la voile : un seul appui
const SEND_S := 0.03         # envoi à la manette, au plus toutes les 30 ms
const LAST_S := 0.16         # durée demandée : si le jeu se fige, la manette s'arrête seule

## Signature des planches sur les crêtes et à la réception.
##  gain : force ; from : m/s, crête à partir de laquelle ça tape ; gap : s entre deux coups ; dur : s, longueur du coup ;
##  dry : 0 sourd (gros moteur) à 1 sec (petit moteur) ; echo : second coup, la planche rebondit (0 = collée à l'eau)
const BOARDS := {
	"slalom": {"gain": 1.0, "from": 0.35, "gap": 0.24, "dur": 0.055, "dry": 0.75, "echo": 0.45},      # raide, nerveuse
	"bernard": {"gain": 1.15, "from": 0.3, "gap": 0.21, "dur": 0.05, "dry": 0.95, "echo": 0.6},       # la plus sèche
	"rocket": {"gain": 0.8, "from": 0.45, "gap": 0.36, "dur": 0.11, "dry": 0.2, "echo": 0.0},          # large, ronde
	"wave": {"gain": 0.65, "from": 0.55, "gap": 0.42, "dur": 0.08, "dry": 0.45, "echo": 0.0},          # le scoop avale le clapot
	"foil": {"gain": 0.85, "from": 0.45, "gap": 0.32, "dur": 0.09, "dry": 0.35, "echo": 0.0},          # coque plate et large, avant de voler
	"wingfoil": {"gain": 0.6, "from": 0.5, "gap": 0.36, "dur": 0.07, "dry": 0.55, "echo": 0.0},       # petite et légère
}

var out := Vector2.ZERO      # niveau demandé (faible, fort) avant la force du joueur
var _hits: Array = []        # [âge, durée, faible, fort, délai]
var _t := 0.0
var _send := 0.0
var _live := false
var _p: Dictionary = BOARDS.slalom
# suivi de la mer
var _h0 := INF
var _sv := 0.0
var _sv_min := 0.0
var _sv_max := 0.0
var _sw_avg := 0.0
var _crest_cd := 0.0
# suivi de la voile, du foil et du saut
var _f_avg := 0.0
var _puff_cd := 0.0
var _luff_on := false
var _luff_t := 0.0
var _near := false
var _near_cd := 0.0
var _carve_t := 0.0
var _surf := false
var _sweet := false

# --- Chocs -------------------------------------------------------------------------

## Choc demandé par le jeu : plein pendant la première moitié, puis il s'éteint. delay : s avant qu'il parte.
func hit(weak: float, strong: float, dur: float, delay := 0.0) -> void:
	_add(weak * MASTER, strong * MASTER, dur, delay)

func _add(weak: float, strong: float, dur: float, delay := 0.0) -> void:
	if _hits.size() > 24:
		_hits.pop_front()
	_hits.append([-delay, maxf(dur, 0.03), clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0)])

## Un coup de force k avec le timbre de la planche.
func _knock(k: float, dur: float, delay := 0.0) -> void:
	var dry: float = _p.dry
	_add(k * lerpf(0.25, 1.0, dry), k * lerpf(1.0, 0.55, dry), dur, delay)

func clear() -> void:
	_hits.clear()

## Réception de saut. k : violence 0,25 (petit saut) à 1,2 (gros plat).
func land(k: float, on_foil: bool) -> void:
	k = clampf(k, 0.0, 1.2) / 1.2
	if on_foil:
		# l'aile entre d'abord et freine la chute : un appui sourd qui s'enfonce. La coque ne claque que si on arrive fort.
		_add(0.0, 0.16 + 0.26 * k, 0.16 + 0.10 * k)
		if k > 0.45:
			_add(0.55 * k, 0.65 * k, 0.07, 0.11)
		return
	var soft: float = 1.0 - _p.dry
	_knock(0.20 + 0.55 * k, 0.07 + 0.08 * k + 0.05 * soft)
	# la planche raide rebondit, la ronde s'écrase
	if float(_p.echo) > 0.0 and k > 0.3:
		_knock((0.20 + 0.55 * k) * float(_p.echo), 0.05, 0.15 + 0.10 * k)

## Décollage : l'impulsion des jambes, un petit coup sec.
func take_off(k: float) -> void:
	_add(0.16 + 0.14 * k, 0.10 + 0.14 * k, 0.05)

## Foil : la coque s'arrache de l'eau. Un appui qui se vide, puis plus rien : le vol est muet.
func foil_up() -> void:
	_add(0.0, 0.20, 0.10)
	_add(0.14, 0.0, 0.08, 0.10)

## Foil : la coque retouche. hard 0 (elle se pose) à 1 (elle tombe à plat).
func foil_down(hard: float) -> void:
	if hard < 0.3:
		_add(0.18, 0.12, 0.13)                           # la coque lèche l'eau : un frottement
		return
	_add(0.30 + 0.35 * hard, 0.25 + 0.45 * hard, 0.09)   # claque large de la carène
	_add(0.0, 0.18 + 0.20 * hard, 0.16, 0.10)            # puis l'eau qui freine

## Foil : l'aile aspire de l'air et lâche. Trois petits accrocs, le vide avant la claque de la coque.
func foil_vent() -> void:
	for i in 3:
		_add(0.42 - 0.08 * i, 0.0, 0.04, 0.075 * i)

## Jibe : le rail mord. Un seul appui à l'entrée de la courbe, rien tant qu'elle dure.
func carve(load: float) -> void:
	if _carve_t <= 0.0:
		_knock(0.16 + 0.22 * load, 0.10)
	_carve_t = 0.5

# --- Image par image ------------------------------------------------------------------------

func tick(w: Windsurfer, dt: float) -> void:
	_t += dt
	_send -= dt
	var d := w.pad_dev()
	_p = BOARDS.get("wingfoil" if w.is_wing() else w._shape_model, BOARDS.slalom)
	var lay := _feel(w, dt)
	var h := Vector2.ZERO
	var i := _hits.size() - 1
	while i >= 0:
		var e: Array = _hits[i]
		e[0] += dt
		if e[0] >= e[1]:
			_hits.remove_at(i)
		elif e[0] >= 0.0:
			var f := 1.0 - 0.75 * clampf((e[0] / e[1] - 0.5) * 2.0, 0.0, 1.0)
			h = h.max(Vector2(e[2], e[3]) * f)
		i -= 1
	out = lay.max(h).clamp(Vector2.ZERO, Vector2.ONE)
	if d < 0:
		if _live:
			_live = false
			if w.ai == null and w.inp != null and int(w.inp.pad) >= 0:
				Pad.rumble(int(w.inp.pad), 0.0, 0.0, 0.0)
		return
	if _send > 0.0:
		return
	# sous 2 % les moteurs ne tournent pas : on coupe vraiment
	var o := out if maxf(out.x, out.y) >= 0.02 else Vector2.ZERO
	if o == Vector2.ZERO and not _live:
		return
	_send = SEND_S
	_live = o != Vector2.ZERO
	Pad.rumble(d, o.x, o.y, LAST_S)

## Lit l'état de la planche, lance les coups, et rend le battement d'alerte.
func _feel(w: Windsurfer, dt: float) -> Vector2:
	var st := w.state
	var v := w.vh.length()
	var sailing := st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE
	var foil := w.foil_fly if w.foil or w.is_wing() else 0.0
	_carve_t -= dt
	_puff_cd -= dt
	_near_cd -= dt
	_crests(w, dt, sailing or st == Windsurfer.S.TACK, foil, v)

	# --- vague qui prend la planche : une poussée, une fois ----------------------------
	var surf := sailing and foil < 0.5 and w._wave_ride > (0.35 if _surf else 0.7)
	if surf and not _surf:
		_add(0.0, 0.26, 0.22)
	_surf = surf

	# --- voile -------------------------------------------------------------------------
	var beat := Vector2.ZERO
	if sailing:
		var f := clampf(w.force_ratio, 0.0, 1.6)
		_f_avg = lerpf(_f_avg, f, 1.0 - exp(-0.9 * dt))
		if f - _f_avg > 0.28 and _puff_cd <= 0.0 and st == Windsurfer.S.SAILING:
			_puff_cd = 2.5
			_add(0.0, PUFF * clampf((f - _f_avg) * 2.5, 0.7, 1.3), 0.14)
		# voile qui se met à faseyer : deux battements, puis silence tant qu'elle n'a pas repris
		var luff := smoothstep(0.22, 0.6, w.flutter) * clampf(w.app_wind.length() / 11.0, 0.0, 1.3)
		_luff_t = _luff_t + dt if luff > 0.4 else maxf(_luff_t - dt, 0.0)
		if _luff_t > 0.35 and not _luff_on:
			_luff_on = true
			_add(0.22, 0.0, 0.05)
			_add(0.18, 0.0, 0.05, 0.12)
		elif _luff_t <= 0.0:
			_luff_on = false
		_luff_t = minf(_luff_t, 1.0)
		# la catapulte se prépare : un cœur qui bat de plus en plus vite. Il faut choquer.
		var al := clampf(w.over_t / Windsurfer.CATA_TIME, 0.0, 1.0) if st == Windsurfer.S.SAILING else 0.0
		al = maxf(al, w._cata_pre * 0.6 if st == Windsurfer.S.SAILING else 0.0)
		if al > 0.3:
			var b := smoothstep(0.35, 0.75, sin(_t * TAU * (2.5 + 4.0 * al)))
			beat = Vector2(0.4, 1.0) * ALERT * (0.4 + 0.8 * al) * b

	# --- vol : l'aile arrive tout près de la surface, deux accrocs pour prévenir -----------
	var near := sailing and foil > 0.5 and w.foil_depth < (0.15 if _near else 0.10)
	if near and not _near and _near_cd <= 0.0:
		_near_cd = 1.2
		_add(0.24, 0.0, 0.04)
		_add(0.24, 0.0, 0.04, 0.09)
	_near = near

	# --- appel du saut : un cran quand c'est le moment de lâcher ------------------------------
	var sw := w.jump_charge >= Windsurfer.JUMP_SWEET and st == Windsurfer.S.SAILING
	if sw and not _sweet:
		_add(0.34, 0.12, 0.05)
	_sweet = sw
	return beat

## Crêtes : l'eau descend sous la planche, puis la crête suivante remonte et la frappe. Le coup part quand la montée
## est la plus vive (la planche est sur la crête), pas dans le creux.
func _crests(w: Windsurfer, dt: float, on: bool, foil: float, v: float) -> void:
	var sv := 0.0
	if _h0 != INF and absf(w.water_h - _h0) < 0.6:
		sv = (w.water_h - _h0) / maxf(dt, 0.001)
	_h0 = w.water_h
	_sv = lerpf(_sv, clampf(sv, -7.0, 7.0), 1.0 - exp(-40.0 * dt))
	_crest_cd -= dt
	if not on:
		_sv_min = 0.0
		_sv_max = 0.0
		return
	if _sv <= 0.0:
		_sv_min = minf(_sv_min, _sv)
		_sv_max = 0.0
		return
	if _sv >= _sv_max or _sv_min == 0.0:
		_sv_max = maxf(_sv_max, _sv)
		return
	var swing := _sv_max - _sv_min
	_sv_min = 0.0
	var avg := _sw_avg
	_sw_avg = lerpf(_sw_avg, swing, 0.12)
	if swing < float(_p.from) or swing < avg * CREST_REL or _crest_cd > 0.0:
		return
	if foil > 0.5:
		# en vol, l'aile passe sous le clapot : seule une crête qui touche la coque se sent
		if w.pos.y - w.water_h < 0.16 and swing > 0.8:
			_crest_cd = 0.4
			_add(0.20, 0.0, 0.05)
		return
	var k := clampf((swing - float(_p.from)) / (CREST_FULL - float(_p.from)), 0.0, 1.0)
	k = (0.14 + 0.42 * pow(k, 0.9)) * float(_p.gain) * lerpf(0.5, 1.0, w.planing) * clampf(v / 9.0, 0.3, 1.15)
	if k < FELT:
		return
	_crest_cd = float(_p.gap)
	_knock(k, float(_p.dur) * (1.0 + 0.5 * k))
	if float(_p.echo) > 0.0 and k > 0.34:
		_knock(k * float(_p.echo), 0.04, float(_p.dur) + 0.05)   # la planche raide rebondit sur la crête
