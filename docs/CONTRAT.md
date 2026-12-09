# Breizh Windsurf : contrat entre les modules

Projet Godot 4.7 (Forward+), tout en GDScript, **aucun plugin**. Le monde est construit par code
(`scripts/main.gd`) : pas de scènes .tscn à part `scenes/main.tscn`. Chaque module est une classe
(`class_name`) que `main.gd` instancie. Ne pas modifier les fichiers d'un autre module : si une
interface manque, l'ajouter dans son propre fichier et le signaler.

PC cible modeste (RTX 3050 portable) : rester léger (pas de boucle lourde par image, réutiliser les
meshes, peu de nœuds). Toute fonction coûteuse doit pouvoir se couper via `Settings.q`.

## Conventions

- Mètres, secondes, kg. +Y vers le haut. **Nord = -Z, Est = +X**. La plage est à z ≈ 0, la mer vers z < 0.
- Cap (bearing) en degrés : 0 = nord, 90 = est. Vecteur d'un cap b : `Vector2(sin b, -cos b)` en (x, z).
- Vent : `Settings.wind_from_deg` = d'où il vient. `Settings.wind_to_dir()` = vers où il souffle (x, z).
- Nœuds : `Settings.KTS` = 0.514444 m/s.
- Textes visibles en français, phrases courtes, impératif pour les actions (« Bordez », « Lofez »).
- Pas de jaune ni de vert « inventés » dans l'interface hors échelle de vent type Windguru.

## Objet `main` (scripts/main.gd), passé aux modules

- `main.terrain: Terrain`
  - `height(x, z) -> float` : altitude du sol (négatif sous l'eau).
  - `depth_at(x, z) -> float` : profondeur d'eau (positif en mer, négatif sur terre), rapide.
  - `shore_z(x) -> float` : z du trait de côte pour une abscisse x.
- `main.waves: WaveField`
  - `sample(x, z, t) -> Vector4(h, dh_dx, dh_dz, crete)` : hauteur de la mer et pente.
- `main.wind: Wind` : `at(x, z) -> Vector2` vitesse du vent (m/s, direction vers où il souffle).
- `main.time_s: float` : horloge du monde (à utiliser avec `sample`).
- `main.map_texture: ImageTexture`, `main.map_rect: Rect2` (position = (xmin, zmin), size = (largeur x, hauteur z)) : carte vue de dessus, nord en haut.
- `main.camera: Camera3D`, `main.player: Windsurfer` (position `main.player.global_position`).

## Module matériel (scripts/player/gear.gd + scripts/player/sail_rig.gd + scripts/player/rider.gd)

Repère planche : origine au centre de la planche, au niveau du dessous. Avant = **-Z**. Tribord = +X.
Longueur 2,33 m (nez z = -1.165, tableau arrière z = +1.165), largeur 0,66 m, dessus du pont ≈ y 0,10.

`class_name Gear` (fonctions statiques) :
- `Gear.build_board(accent: Color) -> Node3D` : planche complète (coque, aileron, straps, pied de mât, pad).
- `const MAST_FOOT := Vector3(...)` : position locale du pied de mât sur le pont.
- `const STRAP_FRONT := Vector3(...)`, `const STRAP_BACK := Vector3(...)` : straps côté tribord (x > 0) ; côté bâbord = x opposé.
- `const FOOT_FRONT_SLOW`, `FOOT_BACK_SLOW` : appuis des pieds hors straps (tribord).

`class_name SailRig extends Node3D` : origine = pied de mât, +Y le long du mât, corde vers +Z (arrière)
quand l'angle d'écoute vaut 0. `main` règle lui-même le `transform` (quête et inclinaison au vent).
- `set_state(side: float, sheet_angle: float, camber: float, twist: float, flutter: float, dt: float)`
  - `side` : +1 si le planchiste est à tribord (vent venant de tribord), -1 sinon. La voile part sous le vent (côté -side).
  - `sheet_angle` : angle corde / axe planche en radians (0,15 bordé à 1,4 choqué).
  - `camber` 0..1 (creux), `twist` 0..1 (ouverture de chute), `flutter` 0..1 (faseyement).
- `hand_targets(side: float) -> Dictionary` : `{"front": Vector3, "back": Vector3}` en coordonnées **globales**, poignées sur le bras au vent du wishbone.
- `harness_points(side: float) -> Array` : 2 points globaux d'attache du bout de harnais au vent.

`class_name Rider extends Node3D` : enfant de la planche, origine = origine planche.
- `update_pose(p: Dictionary)` avec, en repère **planche** : `side`, `front_foot`, `back_foot`,
  `front_hand`, `back_hand` (Vector3), `hip_out` 0..1 (sortie au rappel), `hooked` (bool),
  `crouch` 0..1 (flexion), `harness` (Array de 2 Vector3, repère planche).
- `set_fall(kind: String, t: float)` : kind = "" (normal), "catapult", "back", "water", "waterstart" ; t 0..1.
- `head_global() -> Vector3`.

## Module interface (scripts/ui/*.gd)

`class_name Hud extends Control` (plein écran) :
- `update_data(d: Dictionary)` chaque image. Clés : `speed_kts`, `max_speed_kts`, `planing` (0..1),
  `planing_kts` (seuil), `sheet` (0 choqué..1 bordé), `force_ratio`, `lean`, `hooked`, `in_straps` (0..1),
  `stamina` (0..1), `heading_deg`, `twa_deg` (signé, + = vent de tribord), `awa_deg`, `true_wind_kts`,
  `apparent_wind_kts`, `wind_from_deg`, `gust` (0,6..1,4 = vent local / moyen), `state` ("sailing",
  "tack", "jibe", "air", "fall", "water", "waterstart", "beached"), `height_m`, `air_time`, `air_rot_deg`,
  `jibe` (Dictionary vide, ou `{"phi": rad, "win_min": rad, "win_max": rad, "flipped": bool}`),
  `score`, `pos` (Vector3), `yaw` (rad), `race` (voir Race.hud_data, ou vide), `marks` (Array de Vector3), `fps`.
- `notify(text: String, kind: String = "info")` : kinds info, good, warn, bad, trick.
- `set_map(tex: Texture2D, rect: Rect2)`.

`class_name ForecastPanel extends Control` : prévisions façon Windguru + carte avec flèches de vent.
- signaux `apply_conditions(wind_kts: float, wind_from_deg: float, gust_pct: float, swell_m: float)`, `closed`.
- `open()`, `set_map(tex, rect)`, `set_wind_sampler(c: Callable)` (c.call(x, z) -> Vector2 m/s).

`class_name GameMenu extends Control` : menu principal, pause, réglages (vent, direction, rafales, houle, souris via `Settings.set_value`).
- signaux `start_free`, `start_race`, `open_forecast`, `resume`, `restart`, `quit_to_menu`.
- `show_main()`, `show_pause()`, `hide_all()`, `is_open() -> bool`.

`class_name DebugMenu extends Control` : liste toutes les clés de `Settings.q` (cases à cocher, liste pour `ocean_detail`, curseur 0,5..1 pour `render_scale`) + FPS, ms, appels de rendu, primitives. `toggle()`.

`class_name UITheme` : `static func make() -> Theme`, `static func font() -> Font`, couleurs en constantes.

## Réglage du matériel (ajout du 08/12)

Valeurs dans `Settings` (sauvées) : `sail_m2` (5.8, 6.8, 7.8, 8.4 = `Settings.SAIL_SIZES`), `outhaul`
(0 bordure molle = voile creuse et puissante, 1 bordure dure = voile plate, rapide et contrôlable), `fin_cm`
(36, 40, 44, 48 = `Settings.FIN_SIZES`), `mast_foot` (0 = tout en arrière, 1 = tout en avant). Modifier
par `Settings.set_value(clé, valeur)` : `main` reconstruit le matériel à la volée.

Matériel (gear) :
- `Gear.build_board(accent: Color, fin_cm: float = 44.0) -> Node3D` : aileron à la bonne taille.
- `const MAST_TRACK_BACK`, `const MAST_TRACK_FRONT` (Vector3) : extrémités du rail de pied de mât ;
  `MAST_FOOT` reste la position milieu. `main` place le gréement à `MAST_TRACK_BACK.lerp(MAST_TRACK_FRONT, mast_foot)`.
- `SailRig.configure(area_m2: float, outhaul: float)` : redimensionne guindant, wishbone et mât
  (échelle Duotone Warp : 7,8 m² = guindant 488 cm, wishbone 216 cm, mât 460 ; les autres tailles
  au prorata de la racine de la surface) et règle le creux de base (bordure molle = creux profond et
  chute qui ferme, bordure dure = voile plate et chute qui ouvre).
- Faseyement bien visible : vagues qui courent du guindant vers la chute, chute qui claque.
- Panneaux transparents en monofilm (fenêtres) dans la voile.

Interface :
- `Hud.update_data` reçoit aussi `power` (-1 sous-toilé .. 0 bien toilé .. +1 sur-toilé),
  `power_label` (« Sous-toilé », « Bien toilé », « Sur-toilé »), `spinout` (bool), `chatter` (0..1).
- `class_name SetupPanel extends Control` : écran de réglage par-dessus la scène 3D en gros plan
  (le côté gauche de l'écran reste libre pour la 3D). Contrôles : taille de voile, bordure (curseur
  « Molle → Dure »), aileron, pied de mât (curseur « Arrière → Avant »), plus le vent actuel.
  Lit `set_estimator(c: Callable)` : `c.call()` renvoie `{"plane_min_kts", "top_speed_kts", "control"
  (0..1), "power" (-1..1), "power_label", "upwind" (0..1), "early_planing" (0..1)}` ; à rafraîchir
  après chaque changement. Signaux `focus_part(name: String)` ("sail", "outhaul", "fin", "mastfoot")
  quand on touche un réglage, `done` (aller naviguer), `back`.
- `GameMenu` : bouton « Matériel » dans le menu principal et dans la pause, signal `open_setup`.

## Module son et régate

`class_name Sfx extends Node` :
- `setup(main)` : génère les sons par code ; si `res://assets/sounds/<nom>.ogg|.wav|.mp3` existe, il le
  remplace (chargement par `load_from_file` sur le chemin globalisé, sans import).
- `update(d: Dictionary)` chaque image : `speed_ms`, `planing`, `flutter`, `app_wind_ms`, `in_air`,
  `on_water`, `cam_pos` (Vector3).
- `play(name: String, volume_db := 0.0)` : "splash_small", "splash_big", "sail_flap", "wave_break", "horn", "beep", "land", "catapult", "flip".

`class_name Race extends Node3D` :
- `setup(main)`, `start()`, `stop()`, `update(dt: float, player_pos: Vector3)`.
- `get_spawn() -> Dictionary` `{"pos": Vector3, "yaw": float}` (yaw : rotation Y Godot, avant = -Z).
- `hud_data() -> Dictionary` : `active`, `phase` ("prep", "racing", "ocs", "finished"), `countdown_s`,
  `elapsed_s`, `next_mark` (texte), `next_dist` (m), `next_bearing_deg`, `best_s`, `leg`.
- `mark_positions() -> Array`.
- signaux `message(text: String, kind: String)`, `sound(name: String)`.

## Scène de réglage et plein écran (ajout du 08/12, assemblé par main)

- `SetupStage` (scripts/world/setup_stage.gd) : planche sur tréteaux devant le club, gréement monté,
  nez au vent, voile qui faseille avec le vent réel. `rebuild()` après chaque réglage, `tick(dt)`,
  `focus(part) -> {target, dist, pitch}` pour "sail", "outhaul", "fin", "mastfoot" ou "" (vue d'ensemble).
- `CameraRig.focus_orbit(f, dt)` : gros plan qui tourne lentement, orbite à la souris (clic droit).
  `main` décale la vue à gauche (`h_offset`) car le `SetupPanel` occupe la moitié droite.
- `main.mode` vaut aussi "setup". Échap = retour (menu ou pause), « Valider » = reprendre ou partir en mode libre.
- `Settings.q.fullscreen` (vrai par défaut), F11 ou Alt+Entrée. L'interface suit `UITheme.ui_scale` (hauteur / 900).
