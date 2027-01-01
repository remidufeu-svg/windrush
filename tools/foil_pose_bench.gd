extends "res://tools/jump_pose_bench.gd"
## Banc de la pose de navigation (aileron, windfoil, wingfoil), sans la carte :
##   godot --headless --path . res://tools/foil_pose_bench.tscn -- foil              mesures
##   xvfb-run godot --path . res://tools/foil_pose_bench.tscn -- foil img=/dossier   + images (au vent, arrière, avant)
## Options : foil, wing, libre, vent=22, bord=1|-1, twa=95 (allure), nom= (préfixe des images),
##   saut=petit|grab|backflip|spin (wing : un saut après le bord),
##   fig=duck_jibe|wing360|flaka... (wing : une figure après le bord, images à 25, 50 et 75 %),
##   taille=4.5 (wing : surface imposée, sinon celle que le jeu choisit pour ce vent),
##   reglages=/chemin.json (réglages F4 à essayer, rien n'est enregistré), gite=0.4 (wing : part de la gîte au vent)
## Mesures (repère de la planche) : mat = quête vers l'arrière et inclinaison au vent (deg),
##   buste = penché au vent et vers l'arrière (deg), bassin = au vent / derrière / au-dessus du milieu
##   des pieds (cm), bras = extension (1 = tendu), main = écart paume / tube (cm).
## BILAN : pire écart des mains et vitesse maxi du bassin sur tout l'essai (décollage compris).

var _twa := 95.0
var _name := ""
var _jump := ""
var _fig := ""
var _m2 := 0.0

func _ready() -> void:
	_kts = 22.0
	for a in OS.get_cmdline_user_args():
		if a == "wing":
			_wing = true
		elif a.begins_with("twa="):
			_twa = float(a.substr(4))
		elif a.begins_with("reglages="):
			Tuning.ensure()
			Tuning.load_text(FileAccess.get_file_as_string(a.substr(9)))
		elif a.begins_with("gite="):
			Settings.q["wing_heel"] = float(a.substr(5))
		elif a.begins_with("fig="):
			_fig = a.substr(4)
		elif a.begins_with("taille="):
			_m2 = float(a.substr(7))
		elif a.begins_with("saut="):
			_jump = a.substr(5)
		elif a.begins_with("nom="):
			_name = a.substr(4)
	super()
	if _wing and w != null and w.wing_ctl != null:
		# taille que le jeu choisirait pour ce vent (taille= pour l'imposer)
		var a2 := _m2 if _m2 > 0.0 else float(w.wing_ctl.gear_for(_kts, 75.0)["m2"])
		w.wing_ctl.set_size(a2)
		w.wing_ctl.on_gear()
		print("  wing %.1f m2" % a2)

func _ext_arm(sd: String) -> float:
	var r := w.rider as MeshyRider
	var a := _bone(sd + "Arm").origin
	var h := _bone(sd + "Hand").origin
	return a.distance_to(h) / (r._m_uarm + r._m_farm)

func _tack(side: float) -> void:
	seed(7)
	m.time_s = 20.0
	fi.s.clear()
	w.respawn({"pos": Vector3.ZERO, "yaw": _yaw(_twa * side)})
	w._fall_reset()
	w.state = Windsurfer.S.SAILING
	w.side = side
	w.dbg_easy = true
	print("BORD %+d" % int(side))
	var gmax := 0.0
	var vmax := 0.0
	var prev := Vector3.INF
	for i in 60 * 40:
		_hold(_twa * side)
		_free_on()
		_frame()
		var hp := _bone("Hips").origin
		if prev != Vector3.INF and i > (300 if _wing else 30):
			vmax = maxf(vmax, hp.distance_to(prev) * 60.0)
		prev = hp
		if not _wing and i > 30:
			gmax = maxf(gmax, _hand_gap())
		if i % 300 == 299:
			_line2("%2d s" % ((i + 1) / 60))
	print("  BILAN : main au pire %.1f cm, bassin au plus vite %.2f m/s" % [gmax, vmax])
	if _img != "":
		await _views3("%s%s" % [_name, "tri" if side > 0.0 else "bab"])
	if _wing and _jump != "":
		await _wing_jump(side)
	if _wing and _fig != "":
		await _wing_fig(side)

## Figure de wing : images à 25, 50 et 75 % de la figure. fig=duck_jibe, wing360, flaka...
const FIG_KEYS := {"fly360": [[], 0.0], "duck_jibe": [["border"], 120.0], "duck_tack": [["border"], 55.0],
	"jibe_toe": [["deborder"], 120.0], "tack_toe": [["deborder"], 55.0], "wing360": [["gauche"], 100.0],
	"nohands360": [["harnais"], 100.0], "handle_pass": [["manoeuvre"], 100.0], "back360": [["harnais", "border"], 100.0],
	"jibe_switch": [["harnais", "deborder"], 120.0], "flaka": [["harnais", "gauche"], 100.0], "feet": [[], 0.0]}
func _wing_fig(side: float) -> void:
	var wc: Object = w.wing_ctl
	var it: Array = FIG_KEYS[_fig]
	var twa: float = float(it[1]) if float(it[1]) > 0.0 else _twa
	for i in 60 * 8:
		_hold(twa * side)
		_frame()
	for k in ["gauche", "droite", "border", "deborder"]:
		fi.s[k] = 0.0
	Settings.controls = "classique" if false else Settings.controls
	for k in it[0]:
		fi.s[{"border": "abattre", "deborder": "lofer"}.get(k, k) if Settings.controls == "classique" else k] = 1.0
	wc.call("_fig_pressed")
	print("  figure lancee : %s (voulue %s), %.1f nds" % [str(wc.get("fig")), _fig, w.vh.length() * 1.944])
	for k in it[0]:
		fi.s[k] = 0.0
	fi.s["abattre"] = 0.0
	fi.s["lofer"] = 0.0
	var shots := [0.25, 0.5, 0.75]
	var si := 0
	for i in 60 * 6:
		_frame()
		var ft := float(wc.get("fig_t"))
		if str(wc.get("fig")) == "":
			break
		if si < shots.size() and ft >= shots[si]:
			_line2("fig %.2f" % ft)
			if _img != "":
				await _views3("%s%s_%d" % [_name, _fig, si])
			si += 1
	for i in 60:
		_frame()
	print("  FIGURE %s : %s, vol %.2f, %.1f nds" % [_fig, w.state_name(), w.foil_fly, w.vh.length() * 1.944])

## Saut en wing : charge, décollage, images à la montée, en haut, à la descente et à la réception.
## saut=petit|grab|backflip|spin (touches tenues en l'air comme dans wing_bench).
func _wing_jump(side: float) -> void:
	var wc: Object = w.wing_ctl
	for i in 240:
		_hold(_twa * side)
		fi.s["saut"] = 1.0
		_frame()
		if float(wc.get("charge")) >= 0.9:
			break
	fi.s["saut"] = 0.0
	var shots := [0.35, 0.9, 1.5, 2.2]
	var si := 0
	var hmax := 0.0
	var tmax := 0.0
	var landed := -1
	for i in 60 * 8:
		_hold(_twa * side)
		var air := w.state == Windsurfer.S.AIR
		var at := float(wc.get("air_t"))
		fi.s["manoeuvre"] = 1.0 if (_jump == "grab" and air and at < 1.2) else 0.0
		if _jump == "backflip":
			fi.s["border"] = 1.0 if (air and absf(float(wc.get("air_p"))) < TAU - 0.45) else fi.s.get("border", 0.0)
		if _jump == "spin":
			fi.s["gauche"] = 1.0 if (air and absf(float(wc.get("air_s"))) < TAU - 0.5) else fi.s.get("gauche", 0.0)
		_frame()
		if air:
			hmax = maxf(hmax, float(wc.get("h")))
			tmax = at
			if si < shots.size() and at >= shots[si]:
				print("  saut %.2f s : h %.1f m, portance %.2f, wing haute %.2f" % [at, float(wc.get("h")), float(wc.get("air_lift")), float(wc.get("air_over"))])
				_line2("air")
				if _img != "":
					await _views3("%ssaut%d" % [_name, si])
				si += 1
		elif tmax > 0.2 and landed < 0:
			landed = i
		if landed >= 0 and i == landed + 9:
			_line2("recep")
			if _img != "":
				await _views3("%ssaut_recep" % _name)
		if landed >= 0 and i > landed + 90:
			break
	print("  SAUT %s : %s, hauteur %.1f m, %.1f s en l'air" % [_jump, w.state_name(), hmax, tmax])

func _line2(tag: String) -> void:
	var r := w.rider as MeshyRider
	var inv := w.hull.global_transform.affine_inverse()
	var s := w.side
	var hips := _bone("Hips").origin
	var neck := _bone("neck").origin
	var tv := neck - hips
	var fm := (_bone("LeftFoot").origin + _bone("RightFoot").origin) * 0.5
	var o := "  %s %-8s %4.1f nds vol %.2f ecoute %.2f" % [tag, w.state_name(), w.vh.length() * 1.944, w.foil_fly, w.sheet]
	if not _wing:
		var mf := inv * w.rig.global_position
		var mt := inv * w.rig.to_global(Vector3(0.0, 4.0, w.rig.mast_z(4.0)))
		var mv := mt - mf
		o += " | mat quete %5.1f vent %5.1f" % [rad_to_deg(atan2(mv.z, mv.y)), rad_to_deg(atan2(mv.x * s, mv.y))]
		o += " | main %.1f cm" % _hand_gap()
	o += " | buste vent %5.1f arr %5.1f" % [rad_to_deg(atan2(tv.x * s, tv.y)), rad_to_deg(atan2(tv.z, tv.y))]
	o += " | bassin vent %4.0f arr %4.0f haut %4.0f" % [(hips.x - fm.x) * s * 100.0, (hips.z - fm.z) * 100.0, (hips.y - fm.y) * 100.0]
	o += " | bras %.2f %.2f" % [_ext_arm("Left"), _ext_arm("Right")]
	print(o)

func _views3(n: String) -> void:
	var hx := w.hull.global_transform
	_sea.position.y = w.water_h - 0.02
	(w.rider as MeshyRider)._sk.set_bone_pose_scale((w.rider as MeshyRider)._idx["Head"], Vector3.ONE)
	_ext.current = true
	var c := hx * Vector3(0.0, 1.3, 0.1)
	var f := -hx.basis.z
	f.y = 0.0
	f = f.normalized()
	var rt := f.cross(Vector3.UP) * w.side   # vers le vent (côté du rider)
	_ext.fov = 38.0
	_ext.global_position = c + rt * 8.5 + Vector3(0.0, 0.3, 0.0)
	_ext.look_at(c + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	await _save(n + "_1_vent")
	_ext.global_position = c - f * 8.5 + Vector3(0.0, 0.5, 0.0)
	_ext.look_at(c + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	await _save(n + "_2_arriere")
	_ext.global_position = c + f * 6.0 + rt * 5.5 + Vector3(0.0, 0.4, 0.0)
	_ext.look_at(c + Vector3(0.0, 0.7, 0.0), Vector3.UP)
	await _save(n + "_3_avant")
	_ext.global_position = c - rt * 8.5 + Vector3(0.0, 0.3, 0.0)
	_ext.look_at(c + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	await _save(n + "_4_sous_le_vent")
