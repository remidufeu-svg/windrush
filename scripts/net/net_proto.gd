extends RefCounted
## Protocole réseau de WINDCHASERS (lot reseau_a, 19 déc.). Pas de class_name : preload.
##
## Modèle (prépare le serveur dédié) :
##  - UN serveur (peer 1) tient le salon (joueurs, réglages, phase), relaie les états et calcule le
##    classement. Hôte = serveur qui joue aussi ; serveur dédié = même code sans joueur.
##  - Chaque client simule SON planchiste (physique locale) et envoie son état 20 fois/s ; le serveur
##    regroupe les états de tous et les renvoie 20 fois/s ; le client les interpole 0,12 s en arrière.
##  - Les états sont des PackedFloat32Array opaques pour le serveur : il n'a besoin ni de Windsurfer
##    ni du moteur de jeu. Pour passer à un serveur autoritaire, on remplace l'état du client par ses
##    ENTRÉES (mêmes champs d'entrée que split_input.gd) et on simule côté serveur ; l'interpolation,
##    le salon et le classement restent tels quels.

const VERSION := 2      # 2 : lieu de course tiré au hasard (un poste en version 1 courrait ailleurs)
const PORT := 24680
const DISCOVERY_PORT := 24681
const MAX_PLAYERS := 8
const SEND_HZ := 20.0
const INTERP_DELAY := 0.12      # s : retard d'affichage des autres joueurs
const BUFFER_S := 1.0           # s d'historique gardé par joueur distant

## Disposition d'un état : [0] temps serveur de l'émetteur, [1] progression de course, [2] temps
## d'arrivée (-1 = pas arrivé), puis HEAD_N valeurs ci-dessous.
const HEAD_N := 3
## Vecteurs puis scalaires lus/écrits tels quels sur le Windsurfer (noms de variables du script).
const VEC3 := ["pos", "vh"]
const FIELDS := [
	"yaw", "yaw_rate", "water_h", "state", "side", "sheet", "sheet_angle", "lean", "planing",
	"hooked", "in_straps", "power", "force_ratio", "foil_fly", "foil_pitch", "air_spin", "air_back",
	"_tt", "_fo1", "_fo2", "_tw", "flip_anim", "_jb_lean", "_jb_kind", "_jb_press", "_jb_rig", "_jb_up",
	"_jb_rel", "_lay", "fall_t", "ws_bal", "pump_anim", "jump_charge", "flutter", "camber", "stamina",
]
const INT_FIELDS := ["state", "_jb_kind"]
const BOOL_FIELDS := ["hooked"]

static func snap_len() -> int:
	return HEAD_N + VEC3.size() * 3 + FIELDS.size()

## Modes de session du salon.
const MODES := ["free", "race"]
const FORMATS := ["classic", "downwind", "fig8"]

## Réglages d'un lobby : name (affiché dans la liste), private (absent de la liste, accès par adresse),
## max (places), mode, format (course), level (météo 3..6), from_deg (vent).
static func default_cfg() -> Dictionary:
	return {"name": "", "private": false, "max": MAX_PLAYERS, "mode": "free", "format": "downwind", "level": 4, "from_deg": 250.0}

## Valide un réglage venu du réseau ou de l'interface : valeurs bornées, champs manquants remplacés.
static func sanitize_cfg(c: Dictionary) -> Dictionary:
	var n := default_cfg()
	n["name"] = str(c.get("name", "")).strip_edges().left(24)
	n["private"] = bool(c.get("private", false))
	n["max"] = clampi(int(c.get("max", MAX_PLAYERS)), 2, MAX_PLAYERS)
	n["mode"] = str(c.get("mode", "free")) if str(c.get("mode", "free")) in MODES else "free"
	n["format"] = str(c.get("format", "downwind")) if str(c.get("format", "downwind")) in FORMATS else "downwind"
	n["level"] = clampi(int(c.get("level", 4)), 3, 6)
	n["from_deg"] = fposmod(float(c.get("from_deg", 250.0)), 360.0)
	return n

## Réglages au hasard (« lobby aléatoire »).
static func random_cfg() -> Dictionary:
	var c := default_cfg()
	c["mode"] = MODES[randi() % MODES.size()]
	c["format"] = FORMATS[randi() % FORMATS.size()]
	c["level"] = 3 + randi() % 4
	c["from_deg"] = float((randi() % 8) * 45)
	return c

## Lit l'état du planchiste local. prog = progression de course, fin = temps d'arrivée ou -1.
static func capture(w: Object, t_server: float, prog: float, fin: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(snap_len())
	a[0] = t_server
	a[1] = prog
	a[2] = fin
	var i := HEAD_N
	for n in VEC3:
		var v: Vector3 = w.get(n)
		a[i] = v.x
		a[i + 1] = v.y
		a[i + 2] = v.z
		i += 3
	for n in FIELDS:
		var x = w.get(n)
		a[i] = float(x) if x != null else 0.0
		i += 1
	return a

## Écrit un état (interpolé ou non) sur le Windsurfer distant.
static func apply(w: Object, a: PackedFloat32Array) -> void:
	var i := HEAD_N
	for n in VEC3:
		w.set(n, Vector3(a[i], a[i + 1], a[i + 2]))
		i += 3
	for n in FIELDS:
		var x := a[i]
		if n in INT_FIELDS:
			w.set(n, int(round(x)))
		elif n in BOOL_FIELDS:
			w.set(n, x > 0.5)
		else:
			w.set(n, x)
		i += 1

## Interpolation entre deux états (b après a, k 0..1). Les champs discrets (état, genre de jibe,
## bords) viennent de l'état le plus proche ; le cap est interpolé par le plus court chemin.
static func blend(a: PackedFloat32Array, b: PackedFloat32Array, k: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(a.size())
	for j in a.size():
		o[j] = lerpf(a[j], b[j], k)
	o[0] = lerpf(a[0], b[0], k)
	var base := HEAD_N + VEC3.size() * 3
	var yi := base + FIELDS.find("yaw")
	o[yi] = lerp_angle(a[yi], b[yi], k)
	var near: PackedFloat32Array = a if k < 0.5 else b
	for n in ["state", "side", "hooked", "_jb_kind", "_tt", "_fo1", "_fo2", "_tw"]:
		var fi := base + FIELDS.find(n)
		o[fi] = near[fi]
	# progression et arrivée : toujours la plus récente
	o[1] = b[1]
	o[2] = b[2]
	return o
