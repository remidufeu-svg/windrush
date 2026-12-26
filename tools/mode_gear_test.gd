extends Node
## Matériel monté dans chaque mode selon ce que le joueur possède, et choix à la main retrouvés (banc headless, 10 s) :
##   HOME=/tmp/essai godot --headless --path . res://tools/mode_gear_test.tscn
## HOME à part : le banc écrit un inventaire et des réglages.

const ModeGear := preload("res://scripts/core/mode_gear.gd")
const Shop := preload("res://scripts/core/shop.gd")
const SailSizes := preload("res://scripts/core/sail_sizes.gd")
const CASES := [["start_race", "downwind", 18.0, 0.0], ["start_race", "fig8", 30.0, 0.0], ["start_race", "storm", 40.0, 5.0],
	["start_race", "foil", 18.0, 0.0], ["disc:speed", "", 27.0, 0.0], ["disc:freestyle", "", 19.0, 0.0], ["disc:wave", "", 24.0, 5.0],
	["disc:tidebull", "", 36.0, 5.0], ["start_storm", "", 40.0, 5.0], ["start_free", "", 18.0, 0.0], ["start_free", "", 30.0, 0.0]]
var _bad := 0
var _w: Windsurfer


func _ready() -> void:
	if OS.get_environment("HOME") in ["", "/root"] or OS.has_feature("windows"):
		push_error("Lancer avec un HOME à part : ce banc écrit dans la sauvegarde")
		get_tree().quit(1)
		return
	_w = Windsurfer.new()
	add_child(_w)
	_w.hull = Node3D.new()
	_w.add_child(_w.hull)
	_w.rig = SailRig.new()
	_w.hull.add_child(_w.rig)
	for all: bool in [false, true]:
		Shop.set_dev_unlock(all)
		print("== ", "tout possédé" if all else "matériel offert")
		for sport in ["windsurf", "windfoil"]:
			for c in CASES:
				if sport == "windfoil" and c[1] in ["fig8", "storm", "downwind"]:
					continue
				_worst()
				_case(c, sport)
	_choices()
	print("ÉCHECS : %d" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
	print("  %s  %s" % ["ok " if ok else "NON", what])


## Réglages d'avant : du matériel de vague trop petit, comme sur la capture de remi.
func _worst() -> void:
	Settings.mode_gear = {}
	Settings._sail_mem = {}
	Settings.board_model = "wave"
	Settings.board_l = 80.0
	Settings.sail_model = "wave"
	Settings.sail_m2 = 5.3
	Settings.fin_cm = 40.0
	Settings.foil_cm2 = 1750.0


func _launch(c: Array, sport: String) -> String:
	var mode := ModeGear.mode_of(c[0], sport, c[1])
	Settings.wind_kts = c[2]
	if mode == "windfoil":   # comme main._foil_take
		Settings.board_model = "foil"
		Settings.board_l = 135.0
	ModeGear.apply(mode, c[2], c[3])
	return mode


func _case(c: Array, sport: String) -> void:
	var mode := _launch(c, sport)
	var keep := Settings.sail_m2
	if c[3] > 0.0:
		Settings.sail_m2 = c[3]
	var e := _w.estimate()
	Settings.sail_m2 = keep
	print("%s %s %s, %d nds : %s %d L, %s %.1f m², %s | plane dès %d, %s" % [sport, c[0], c[1], c[2], Settings.board_model, Settings.board_l,
		Settings.sail_model, c[3] if c[3] > 0.0 else keep, ("foil %d" % Settings.foil_cm2) if mode == "windfoil" else ("aileron %d" % Settings.fin_cm),
		e.plane_min_kts, e.power_label])
	check(mode == "windfoil" or Shop.model_owned("board_model", Settings.board_model), "planche possédée")
	check(Shop.model_owned("sail_model", Settings.sail_model) and SailSizes.fits(Settings.sail_model, keep), "voile possédée, taille de sa gamme")
	check(Shop.size_owned("fin_cm", Settings.fin_cm) and Shop.size_owned("foil_cm2", Settings.foil_cm2), "aileron et foil possédés")
	check(e.plane_min_kts <= c[2], "plane dans ce vent")


func _choices() -> void:
	print("== choix à la main")
	_worst()
	var race: Array = CASES[0]
	_launch(race, "windsurf")
	check(Settings.board_model == "bernard", "course : la meilleure planche de slalom")
	Settings.set_value("board_l", 122.0)
	Settings.set_value("board_model", "rocket")
	Settings.set_value("sail_m2", 5.8)
	ModeGear.remember()
	_launch(CASES[6], "windsurf")
	check(Settings.board_model == "wave" and Settings.sail_model == "wave", "vagues : matériel de vague, pas celui de la course")
	ModeGear.remember()
	_launch(race, "windsurf")
	check(Settings.board_model == "rocket" and Settings.board_l == 122.0 and Settings.sail_m2 == 5.8, "retour en course, même vent : mes choix")
	_launch(["start_race", "fig8", 24.0, 0.0], "windsurf")
	check(Settings.board_model == "rocket" and Settings.sail_model == "race" and Settings.sail_m2 < 6.5, "course, plus de vent : ma planche, voile en rapport")
	Shop.equip("board_slalom")
	_launch(race, "windsurf")
	check(Settings.board_model == "slalom", "slalom équipée dans CUSTOM : prise en course")
	_launch(CASES[9], "windsurf")
	check(Settings.board_model == "rocket" and Settings.sail_model == "slalom", "balade : freeride")
	Settings.save_cfg()
	var mem := Settings.mode_gear.duplicate(true)
	Settings.mode_gear = {}
	Settings.load_cfg()
	check(Settings.mode_gear == mem and not mem.is_empty(), "choix relus depuis le disque")
	check(ModeGear.mode_of("start_free", "wingfoil", "") == "", "wingfoil : matériel réglé seul, inchangé")
