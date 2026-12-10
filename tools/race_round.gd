extends Node
## Tests headless du contournement des bouées et de l'espacement des parcours :
##   godot --headless --path . res://tools/race_round.tscn

var main: Node
var _done := false
var _ok := 0
var _ko := 0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _check(c: bool, w: String) -> void:
	if c:
		_ok += 1
		print("OK   ", w)
	else:
		_ko += 1
		print("FAIL ", w)

func _process(_d: float) -> void:
	if _done or main == null or not main.built:
		return
	_done = true
	var r: Race = main.race
	# 1) espacement des bouées, tous formats, toutes directions de vent
	for f in ["classic", "downwind", "fig8"]:
		var worst := 1e9
		var wdeg := 0
		for w in range(0, 360, 15):
			Settings.wind_from_deg = float(w)
			r.format = f
			r._place_course()
			var ps: Array = []
			for b in r._buoys:
				ps.append(b.pos)
			for i in ps.size():
				for j in range(i + 1, ps.size()):
					var d: float = ps[i].distance_to(ps[j])
					if d < worst:
						worst = d
						wdeg = w
		_check(worst >= Race.MIN_BUOY_GAP - 0.5, "%s : bouées espacées d'au moins %d m (mini %.1f m, vent %d°)" % [f, int(Race.MIN_BUOY_GAP), worst, wdeg])
	# 2) contournement
	Settings.wind_from_deg = 0.0
	for f in ["downwind", "classic", "fig8"]:
		r.format = f
		r._place_course()
		var k := 0
		if f == "classic":
			k = 0
		var m: Vector2 = r.gybe_marks[k]
		var h_in: Vector2 = r.headings[k]
		var h_out: Vector2 = r.headings[k + 1]
		var s := float(r.mark_side(k))
		var right_in := Vector2(-h_in.y, h_in.x)
		var right_out := Vector2(-h_out.y, h_out.x)
		# bouée du côté s : le concurrent passe à -s * droite
		var outer_in := -right_in * s
		var outer_out := -right_out * s
		# a) passer tout droit à côté de la bouée
		var tr := Race.new_tracker()
		var got := false
		for i in 201:
			var pp: Vector2 = m + outer_in * 12.0 + h_in * lerpf(-100.0, 100.0, float(i) / 200.0)
			got = r.track_mark(tr, k, pp) or got
		_check(not got, "%s : passer tout droit ne valide pas" % f)
		# b) vrai tour : arrivée, arc autour de la bouée, départ sur le bord suivant
		tr = Race.new_tracker()
		got = false
		var path: Array = []
		for i in 60:
			path.append(m + outer_in * 12.0 + h_in * lerpf(-100.0, 0.0, float(i) / 59.0))
		var a0 := atan2(outer_in.y, outer_in.x)
		var a1 := atan2(outer_out.y, outer_out.x)
		var da := wrapf(a1 - a0, -PI, PI)
		# sens de rotation : le concurrent avance de h_in vers h_out
		var test := Vector2(cos(a0 + signf(da) * 0.1), sin(a0 + signf(da) * 0.1))
		if (test - outer_in).dot(h_in) < 0.0:
			da = da - signf(da) * TAU
		for i in 40:
			var a := a0 + da * float(i) / 39.0
			path.append(m + Vector2(cos(a), sin(a)) * 12.0)
		for i in 60:
			path.append(m + outer_out * 12.0 + h_out * lerpf(0.0, 100.0, float(i) / 59.0))
		for pp in path:
			got = r.track_mark(tr, k, pp) or got
		_check(got, "%s : tour de bouée du bon côté validé" % f)
		# c) bouée laissée du mauvais côté (on coupe à l'intérieur)
		tr = Race.new_tracker()
		got = false
		for i in 201:
			var t := float(i) / 200.0
			var pp: Vector2
			if t < 0.5:
				pp = m - outer_in * 12.0 + h_in * lerpf(-100.0, 0.0, t * 2.0)
			else:
				pp = m - outer_out * 12.0 + h_out * lerpf(0.0, 100.0, t * 2.0 - 1.0)
			got = r.track_mark(tr, k, pp) or got
		_check(not got, "%s : bouée laissée du mauvais côté refusée" % f)
	print("RESULTAT %d OK, %d FAIL" % [_ok, _ko])
	get_tree().quit()
