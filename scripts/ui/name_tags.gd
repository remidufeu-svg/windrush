extends Control
## Pseudos des joueurs au-dessus de leur gréement (multijoueur réel et partie simulée).
## Discrets : petits, fins, translucides, une ombre légère, visibles de près seulement. Dessinés par-dessus la 3D : nets même quand le réglage
## automatique baisse la résolution de la 3D, et présents dans les vidéos. Ils rapetissent puis
## s'effacent avec la distance, disparaissent quand la caméra frôle le rider ou quand une terre le
## cache ; si deux pseudos se chevauchent, seul le plus proche reste.
## Réglage « Pseudos au-dessus des joueurs » (net_names). Suit la caméra active, quelle qu'elle soit.
## Pas de class_name : preload. riders = [[Windsurfer, "Noroit29"], ...], ou une fonction qui le renvoie.

const PX := Vector2(18.0, 14.0)          # hauteur de police de près / au loin, en pixels à 1080p
const SHRINK_D := Vector2(12.0, 70.0)    # m : début et fin du rétrécissement
const NEAR_D := Vector2(4.0, 7.0)        # m : caché en dessous, plein au-dessus
const FAR_D := Vector2(45.0, 90.0)       # m : plein en dessous, caché au-dessus
const H_RIG := 4.9             # m au-dessus de la planche : juste au-dessus du mât
const H_WING := 3.5
const H_WATER := 1.8           # rider à l'eau, voile couchée
const LAND_EVERY := 0.25       # s entre deux contrôles du relief, par joueur
const LAND_STEPS := 14
const ALPHA := 0.8             # remi : « trop voyant » ; translucides, ni contour épais ni capitales
const FADE := 4.0              # 1/s : vitesse d'apparition et d'effacement

var terrain: Node              # height_fast(x, z) ; null : pas de masquage par le relief
var riders: Callable
var _st := {}                  # id du Windsurfer -> {h, a, land, t}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 500         # après la caméra, sinon les pseudos traînent d'une image

func _process(_dt: float) -> void:
	if visible and (riders.is_valid() or not _st.is_empty()):
		queue_redraw()

func _draw() -> void:
	var list: Array = riders.call() if riders.is_valid() else []
	var cam := get_viewport().get_camera_3d()
	if list.is_empty() or cam == null or not bool(Settings.q.get("net_names", true)):
		_st.clear()
		return
	var dt := get_process_delta_time()
	var cp := cam.global_position
	var sc := size.y / 1080.0
	var font: Font = UITheme.font_bold()
	var rows: Array = []
	var seen := {}
	for e in list:
		var w: Windsurfer = e[0]
		if not is_instance_valid(w) or not w.visible:
			continue
		var id := w.get_instance_id()
		var s: Dictionary = _st.get(id, {"h": H_RIG, "a": 0.0, "land": false, "t": randf() * LAND_EVERY})
		seen[id] = s
		var down: bool = w.state in [Windsurfer.S.FALL, Windsurfer.S.WATER, Windsurfer.S.WATERSTART]
		s.h = lerpf(s.h, H_WATER if down else (H_WING if w.is_wing() else H_RIG), 1.0 - exp(-4.0 * dt))
		var at: Vector3 = w.global_position + Vector3.UP * float(s.h)
		if cam.is_position_behind(at):
			s.a = 0.0
			continue
		var d := cp.distance_to(at)
		var want := smoothstep(NEAR_D.x, NEAR_D.y, d) * (1.0 - smoothstep(FAR_D.x, FAR_D.y, d))
		s.t = float(s.t) - dt
		if s.t <= 0.0 and want > 0.0:
			s.t = LAND_EVERY
			s.land = _hidden_by_land(cp, at)
		rows.append({"s": s, "d": d, "want": 0.0 if s.land else want, "at": cam.unproject_position(at), "txt": str(e[1])})
	_st = seen
	# du plus proche au plus loin : le plus proche garde sa place
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d)
	var taken: Array[Rect2] = []
	for r in rows:
		var fs := maxi(roundi(lerpf(PX.x, PX.y, smoothstep(SHRINK_D.x, SHRINK_D.y, r.d)) * sc), 9)
		var tw := font.get_string_size(r.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p: Vector2 = r.at - Vector2(tw * 0.5, 0.0)
		var box := Rect2(p - Vector2(4.0, float(fs)), Vector2(tw + 8.0, float(fs) * 1.2))
		if r.want > 0.0:
			if taken.any(func(o: Rect2) -> bool: return o.intersects(box)):
				r.want = 0.0
			else:
				taken.append(box)
		r.s.a = lerpf(r.s.a, r.want, 1.0 - exp(-FADE * dt))
		var a: float = r.s.a
		if a < 0.02:
			continue
		draw_string_outline(font, p, r.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(roundi(3.0 * sc), 2), Color(0.0, 0.03, 0.08, 0.3 * a))
		draw_string(font, p + Vector2(0.0, maxf(1.0, sc)), r.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.0, 0.03, 0.08, 0.45 * a))
		draw_string(font, p, r.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, ALPHA * a))

## Une terre passe au-dessus de la ligne de vue.
func _hidden_by_land(from: Vector3, to: Vector3) -> bool:
	if terrain == null:
		return false
	for k in range(1, LAND_STEPS):
		var q := from.lerp(to, float(k) / float(LAND_STEPS))
		if float(terrain.call("height_fast", q.x, q.z)) > q.y:
			return true
	return false
