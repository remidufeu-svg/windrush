extends Node
const Wallet = preload("res://scripts/core/wallet.gd")
## Banc de l'écran de victoire : course lancée, arrivée forcée, puis on observe la cinématique.
##   godot --headless --path . --fixed-fps 30 res://tools/victory_test.tscn [-- shots=<dossier> ai=2 dur=40]

var main: Node
var _t := -1.0
var _args := {}
var _jibes := 0
var _falls := 0
var _last_side := 0.0
var _last_state := -1
var _shots_dir := ""
var _next_shot := 0
const SHOT_AT := [0.45, 1.5, 2.2, 3.4, 4.6, 6.6, 8.8, 11.0]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_shots_dir = str(_args.get("shots", ""))
	Settings.q["ai_race"] = int(_args.get("ai", "2"))
	Settings.set_value("lang", "fr")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(dt: float) -> void:
	if main == null or not main.built:
		return
	if _t < 0.0:
		if _t == -1.0:
			Settings.meteo = 5
			main.menu.race_format = "downwind"
			main.start_race()
			_t = -0.5
			_wait = 0.0
			return
		if is_instance_valid(main._loading):
			return
		main.menu.hide_all()
		_wait += dt
		# gain de FINS en jeu : « +X » bleu sous le solde (captures pendant la fusion)
		if _wait >= 3.0 and _wait - dt < 3.0:
			Wallet.add(450)
			main.hud.add_fins_gain(450)
		for k in [[3.2, "hud_a"], [3.6, "hud_b"], [3.95, "hud_c"], [4.6, "hud_d"]]:
			if _shots_dir != "" and _wait >= k[0] and _wait - dt < k[0]:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots_dir, k[1]])
		if _wait < 5.0:
			return
		# arrivée forcée : 1:35,2
		var r = main.race
		r.phase = "racing"
		r.leg = r.headings.size()
		r.splits = [0.0, 60.0]
		r.elapsed = 95.2
		r._finish()
		_t = 0.0
		_last_side = main.player.side
		main.menu.hide_all()
		print("ARRIVEE forcée, best_s=", r.best_s, " taille=", main.victory.size, " vp=", main.victory.get_viewport_rect().size)
		return
	_t += dt
	var v = main.victory
	var pl = main.player
	if pl.side != _last_side:
		_jibes += 1
		_last_side = pl.side
		print("t=%.1f jibe n°%d  v=%.1f nds" % [_t, _jibes, pl.vh.length() * 1.944])
	if int(pl.state) != _last_state:
		if int(pl.state) == Windsurfer.S.FALL:
			_falls += 1
		_last_state = int(pl.state)
	if fmod(_t, 2.0) < dt:
		print("t=%.1f active=%s etat=%d plan=%.2f v=%.1f nds plan=%s fins=%d bank=%.0f cam=%s" % [_t, v.active, pl.state, pl.planing, pl.vh.length() * 1.944,
			v.SHOTS[maxi(v._shot, 0)], v.fins_after, v._bank, str(main.camera.global_position.snapped(Vector3.ONE * 0.1))])
	if _shots_dir != "" and _next_shot < SHOT_AT.size() and _t >= SHOT_AT[_next_shot]:
		_next_shot += 1
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/vic_%02d.png" % [_shots_dir, _next_shot])
		print("capture ", _next_shot)
	var dur := float(_args.get("dur", "40"))
	if _t > dur:
		print("RESULTAT rang=%d/%d gains=%s fins %d -> %d jibes=%d chutes=%d boutons=%s" % [v.rank, v.field, str(v.gains), v.fins_before, v.fins_after, _jibes, _falls, str(v.t >= v.BUTTONS_AT)])
		# relance par le bouton
		v._choose(int(_args.get("btn", "1")))
		set_process(false)
		await get_tree().create_timer(2.0).timeout
		print("mode=", main.mode, " menu_main_visible=", main.menu._main_box.visible if "_main_box" in main.menu else "?")
		print("APRES BOUTON : victory.active=%s ai=%s phase=%s hud=%s" % [v.active, str(pl.ai), main.race.phase, main.hud.visible])
		get_tree().quit()

var _wait := 0.0
