extends Node
## Banc IA (conteneur) : mode libre avec planchistes IA, compte jibes et chutes pendant N s.
var main: Node
var t := 0.0
var started := false
var counts := {}
var fps_acc := 0.0
var n := 0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(dt: float) -> void:
	if main == null or not main.get("built"):
		return
	if not started:
		started = true
		main._shot_mode = false
		main.start_free(5)
		main.crowd.dbg_full = 1
		for w in main.crowd.riders:
			w.notify.connect(func(tx: String, _k: String) -> void:
				var key := tx.split("  ")[0]
				counts[key] = int(counts.get(key, 0)) + 1)
			w.died.connect(func(r: String) -> void: counts["CHUTE " + r] = int(counts.get("CHUTE " + r, 0)) + 1)
		return
	t += dt
	main.player.vf = 0.0
	if fmod(t, 5.0) < dt:
		var w0: Windsurfer = main.crowd.riders[0]
		print("t=%.0f st=%s twa=%.0f v=%.1f plan=%s dist=%.0f kin=%s" % [t, w0.state_name(), rad_to_deg(w0.twa), w0.vf, main.crowd.pilots[0]._plan, w0.pos.distance_to(main.player.pos), str(main.crowd.get("_kin") if main.crowd.get("_kin") != null else "?")])
	if fmod(t, 9.0) < dt:
		for pi in main.crowd.pilots:
			if pi._plan == "":
				pi._start_plan("jibe")
	if t > float(OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "60"):
		print("RIDERS ", main.crowd.riders.size())
		for k in counts:
			print("  ", k, " : ", counts[k])
		var st := {}
		for w in main.crowd.riders:
			var sn: String = w.state_name()
			st[sn] = int(st.get(sn, 0)) + 1
		print("ETATS ", st)
		get_tree().quit()
