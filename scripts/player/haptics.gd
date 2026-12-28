extends RefCounted
## Vibrations de la manette : un seul mélangeur pour tout ce que le joueur sent dans les mains.
##
## Avant, chaque effet appelait Input.start_joy_vibration : le dernier appel effaçait les autres, et un choc de
## réception disparaissait une image plus tard sous le fond de clapot. Ici :
## - les couches (tick) sont recalculées à chaque image depuis l'état de la planche ;
## - les chocs (hit) passent par-dessus et font taire les couches le temps du choc, pour rester nets ;
## - rien n'est envoyé si le joueur est au clavier, en pause ou si la force est à 0.
##
## Deux moteurs dans une manette Xbox : weak = petit, rapide, fin (texture) ; strong = gros, grave (coups, charge).
## Principe : la mer plate et le vol en foil sont presque muets. C'est le silence qui rend les coups forts.

const Pad := preload("res://scripts/core/pad.gd")

# --- Réglages ----------------------------------------------------------------------
const GLIDE := 0.05          # frottement de l'eau au planing
const CHOP := 0.22           # tremblement du clapot
const SLAP_MIN := 0.30       # m/s : écart de vitesse verticale de l'eau entre descente et montée à partir duquel ça tape
const SLAP_FULL := 2.5       # m/s : vague qui tape à fond
const SLAP_GAP := 0.13       # s entre deux coups
const LOAD := 0.30           # voile en vraie surcharge
const PULL := 0.34           # voile qui se charge d'un coup : rafale, écoute bordée sec
const ALERT := 0.55          # battement avant la catapulte
const LUFF := 0.20           # voile qui faseye
const SHEET_FEEL := 0.20     # écoute qui file sous charge
const SURF := 0.22           # planche qui dévale une vague
const FOIL_HUM := 0.045      # vol : léger sifflement du foil
const FOIL_VENT := 0.42      # aile tout près de la surface : elle va décrocher
const CHARGE := 0.26         # appel du saut qui monte
const SEND_S := 0.03         # envoi à la manette, au plus toutes les 30 ms
const LAST_S := 0.16         # durée demandée : si le jeu se fige, la manette s'arrête seule

var out := Vector2.ZERO      # niveau demandé (faible, fort) avant la force du joueur
var _hits: Array = []        # [âge, durée, faible, fort, délai]
var _t := 0.0
var _send := 0.0
var _live := false
# suivi de la mer
var _h0 := INF
var _sv := 0.0
var _sv_min := 0.0
var _slap_cd := 0.0
# suivi de la voile et du saut
var _sheet0 := 0.0
var _sheet_k := 0.0
var _f_avg := 0.0
var _luff_t := 0.0
var _sweet := false
var _air_t := 0.0

# --- Chocs -------------------------------------------------------------------------

## Choc : plein pendant la première moitié, puis il s'éteint. delay : s avant qu'il parte.
func hit(weak: float, strong: float, dur: float, delay := 0.0) -> void:
	if _hits.size() > 24:
		_hits.pop_front()
	_hits.append([-delay, maxf(dur, 0.03), clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0)])

func clear() -> void:
	_hits.clear()

## Réception de saut. k : violence 0,25 (petit saut) à 1,2 (gros plat). Le choc, un court creux, puis la
## planche qui rebondit. En foil l'aile amortit : plus sourd, sans claquement.
func land(k: float, on_foil: bool) -> void:
	k = clampf(k, 0.0, 1.2) / 1.2
	if on_foil:
		hit(0.15 + 0.25 * k, 0.25 + 0.45 * k, 0.16 + 0.14 * k)
		return
	hit(0.30 + 0.70 * k, 0.40 + 0.60 * k, 0.11 + 0.15 * k)
	var gap := 0.16 + 0.17 * k
	hit(0.10 + 0.35 * k, 0.15 + 0.45 * k, 0.09 + 0.05 * k, gap)
	if k > 0.45:
		hit(0.25 * k, 0.30 * k, 0.10, gap + 0.19)

## Décollage : l'impulsion des jambes, sèche.
func take_off(k: float) -> void:
	hit(0.25 + 0.35 * k, 0.20 + 0.40 * k, 0.07 + 0.04 * k)

# --- Couches ------------------------------------------------------------------------

func tick(w: Windsurfer, dt: float) -> void:
	_t += dt
	_send -= dt
	var d := w.pad_dev()
	var lay := _layers(w, dt)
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
	# un choc baisse le fond : sans ça, les deux se mélangent en un ronron
	lay *= 1.0 - 0.75 * clampf(maxf(h.x, h.y) * 1.5, 0.0, 1.0)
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

## Signal carré doux 0..1 à f battements par seconde (un moteur qui bat se sent mieux qu'un moteur constant).
func _beat(f: float) -> float:
	return smoothstep(-0.25, 0.25, sin(_t * TAU * f))

func _layers(w: Windsurfer, dt: float) -> Vector2:
	var weak := 0.0
	var strong := 0.0
	var st := w.state
	var v := w.vh.length()
	var sailing := st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE
	var foil := w.foil_fly if w.foil or w.is_wing() else 0.0
	var wet := 1.0 - foil          # part de la coque qui touche l'eau

	# --- vagues : la surface qui remonte sous la planche tape la coque -------------
	var sv := 0.0
	if _h0 != INF and absf(w.water_h - _h0) < 0.6:
		sv = (w.water_h - _h0) / maxf(dt, 0.001)
	_h0 = w.water_h
	_sv = lerpf(_sv, clampf(sv, -7.0, 7.0), 1.0 - exp(-40.0 * dt))
	_slap_cd -= dt
	if st == Windsurfer.S.SAILING or st == Windsurfer.S.JIBE or st == Windsurfer.S.TACK:
		# la planche descend le dos d'une vague (_sv_min), puis l'eau remonte : c'est au creux qu'elle tape
		if _sv < 0.0:
			_sv_min = minf(_sv_min, _sv)
		elif _sv_min < 0.0:
			var swing := -2.0 * _sv_min
			_sv_min = 0.0
			if swing > SLAP_MIN and _slap_cd <= 0.0:
				# plus la planche va vite et plane, plus le coup est sec ; en vol, le foil passe à travers
				var k := clampf((swing - SLAP_MIN) / (SLAP_FULL - SLAP_MIN), 0.0, 1.0) * lerpf(0.45, 1.0, w.planing) * clampf(v / 9.0, 0.15, 1.0)
				k *= lerpf(1.0, 0.12, foil)
				if k > 0.015:
					hit(0.12 + 0.45 * k, 0.90 * pow(k, 0.45), 0.08 + 0.10 * k)
					_slap_cd = SLAP_GAP
	else:
		_sv_min = 0.0

	# --- glisse, clapot, surf --------------------------------------------------------
	if sailing:
		weak += GLIDE * w.planing * wet * clampf(v / 14.0, 0.0, 1.2)
		weak += CHOP * clampf(w.chatter, 0.0, 1.0) * clampf(w._b_chop, 0.4, 1.4) * wet * (0.6 + 0.4 * _beat(13.0))
		if w._wave_ride > 0.0:
			strong += SURF * clampf(w._wave_ride / 1.2, 0.0, 1.0) * (0.75 + 0.25 * _beat(3.0))

	# --- voile -------------------------------------------------------------------------
	var rate := absf(w.sheet - _sheet0) / maxf(dt, 0.001)
	_sheet0 = w.sheet
	_sheet_k = lerpf(_sheet_k, clampf(rate / 1.5, 0.0, 1.0), 1.0 - exp(-18.0 * dt))
	if sailing:
		var f := clampf(w.force_ratio, 0.0, 1.6)
		# ce qui se sent, c'est la charge qui monte (rafale, on borde), pas la traction constante
		_f_avg = lerpf(_f_avg, f, 1.0 - exp(-0.9 * dt))
		strong += LOAD * smoothstep(1.15, 1.6, f) + PULL * clampf((f - _f_avg) * 2.5, 0.0, 1.0)
		weak += SHEET_FEEL * _sheet_k * clampf(f, 0.0, 1.0)
		# voile qui faseye : bordez. S'éteint si on la laisse battre exprès (arrêt, attente du départ)
		var luff := smoothstep(0.22, 0.6, w.flutter) * clampf(w.app_wind.length() / 11.0, 0.0, 1.3)
		_luff_t = _luff_t + dt if luff > 0.1 else maxf(_luff_t - dt * 2.0, 0.0)
		weak += LUFF * luff * _beat(10.0) * (1.0 - smoothstep(1.2, 2.5, _luff_t))
		# la catapulte se prépare : un cœur qui bat de plus en plus vite. Il faut choquer.
		var al := maxf(w._cata_pre * 0.6, clampf(w.over_t / Windsurfer.CATA_TIME, 0.0, 1.0)) if st == Windsurfer.S.SAILING else 0.0
		if al > 0.05:
			var b := _beat(3.0 + 5.0 * al)
			strong = maxf(strong, ALERT * (0.4 + 0.8 * al) * b)
			weak = maxf(weak, 0.3 * al * b)
		strong += 0.28 * w.brake_k * (0.6 + 0.4 * _beat(9.0))

	# --- vol en foil -----------------------------------------------------------------------
	if sailing and foil > 0.5:
		weak += FOIL_HUM * clampf(v / 9.0, 0.3, 1.5)
		var near := (1.0 - smoothstep(0.05, 0.17, w.foil_depth)) * foil
		weak = maxf(weak, FOIL_VENT * near * _beat(16.0))

	# --- saut ----------------------------------------------------------------------------------
	if w.jump_charge > 0.0 and st == Windsurfer.S.SAILING:
		weak += CHARGE * w.jump_charge
		var sw := w.jump_charge >= Windsurfer.JUMP_SWEET
		if sw and not _sweet:
			hit(0.55, 0.25, 0.06)   # cran : c'est maintenant qu'il faut lâcher
		_sweet = sw
	else:
		_sweet = false
	if st == Windsurfer.S.AIR:
		# en l'air : l'eau se tait, il ne reste que le vent et la rotation
		_air_t += dt
		weak = 0.035 * clampf(v / 10.0, 0.4, 1.4) * smoothstep(0.1, 0.4, _air_t)
		var turn := maxf(absf(w.air_pitch_rate), absf(w.air_spin_rate))
		if w.is_wing():
			turn = maxf(absf(w.wing_ctl._pv), maxf(absf(w.wing_ctl._rv), absf(w.wing_ctl._sv)))
		weak += 0.10 * clampf(turn / 5.0, 0.0, 1.0)
		strong = 0.0
	else:
		_air_t = 0.0
	return Vector2(minf(weak, 0.6), minf(strong, 0.7))
