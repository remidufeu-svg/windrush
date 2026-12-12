extends Translation
## Traduction anglaise de WINDRUSH (langue choisie dans Réglages, clé Settings "lang").
## Les clés sont les textes français tels qu'écrits dans les scripts : le code garde ses
## textes français, la traduction se fait à l'affichage (Label/Button automatiques, et
## tr() dans les fonctions de dessin du HUD, des cartes, du mode photo et de la carte).
## Textes composés : formats (%d, %.1f, %s) reconnus par motif, préfixes, et découpe
## sur les séparateurs (« · », « : », « / ») pour traduire chaque morceau.
## Ajouter un texte : une ligne dans D (français exact -> anglais).

const D := {
	# choix de la map (Frénétrat / Dakala)
	"CHOISIR UN MODE": "CHOOSE A MODE",
	"MAP ACTUELLE": "CURRENT MAP",
	"Côte normande : falaises de craie, récifs, phare et houle du large qui déferle au bord.": "Norman coast: chalk cliffs, reefs, a lighthouse and ocean swell breaking on the shore.",
	"Désert et lagon turquoise : eau plate à clapot court dans la baie, mer formée au large, dune et mesas.": "Desert and turquoise lagoon: flat water with a short chop in the bay, real waves offshore, a dune and mesas.",
	"Dunes, mesas et lagon": "Dunes, mesas and lagoon",
	"Balises et bouées": "Beacons and buoys",
	"lagon": "lagoon",
	"dune blanche": "white dune",
	"la passe": "the pass",
	"estran": "tidal flats",
	"îlot": "islet",
	"pleine mer": "open sea",
	"mesas": "mesas",
	"Spot tropical, niveau difficile : grosse houle qui casse sur le récif, criques de lave noire, montagne au loin.": "Tropical spot, hard level: big swell breaking on the reef, black lava coves, a mountain in the distance.",
	"Criques, récif et montagne": "Coves, reef and mountain",
	"Rochers de lave et hautes herbes": "Lava rocks and tall grass",
	"le récif": "the reef",
	"passe ouest": "west pass",
	"passe est": "east pass",
	"pointe est": "east point",
	# tutoriel guidé (scripts/game/tutorial.gd, menu)
	"Tutoriel": "Tutorial",
	"TUTORIEL": "TUTORIAL",
	"PREMIÈRE SORTIE ?": "FIRST TIME OUT?",
	"Un tutoriel de quelques minutes pour apprendre les bases : waterstart, planing, harnais, jibe, virement et saut. Vous pourrez le relancer depuis l'accueil.": "A few-minute tutorial to learn the basics: waterstart, planing, harness, jibe, tack and jump. You can start it again from the home screen.",
	"Lancer le tutoriel": "Start the tutorial",
	"Plus tard": "Later",
	"Bienvenue": "Welcome",
	"Quelques minutes pour apprendre les bases. Chaque étape se valide en la faisant.": "A few minutes to learn the basics. Each step is completed by doing it.",
	"Waterstart": "Waterstart",
	"Vous êtes à l'eau. Laissez la voile se dégager (Espace pour aller plus vite), puis maintenez Border quand l'aide vous le dit.": "You are in the water. Let the sail clear (Space to speed it up), then hold Sheet in when the prompt tells you.",
	"Partir": "Get going",
	"Bordez pour tendre la voile et avancer. Choquez pour la relâcher et ralentir.": "Sheet in to power the sail and move. Sheet out to release it and slow down.",
	"Diriger": "Steer",
	"Tournez d'un côté puis de l'autre. Vent sur le côté, la planche va le plus vite.": "Turn one way, then the other. With the wind on your side, the board is fastest.",
	"Planing": "Planing",
	"Bordé, un peu abattu : passé le seuil, la planche sort de l'eau et accélère. Pompez pour l'aider.": "Sheeted in, bearing away a little: past the threshold the board lifts out of the water and speeds up. Pump to help it.",
	"Lancé, le harnais s'accroche tout seul et soulage les bras. Décrochez-le, puis recrochez-le.": "At speed the harness hooks in by itself and rests your arms. Unhook it, then hook back in.",
	"Jibe": "Jibe",
	"Abattez pour mettre le vent dans le dos, appuyez sur E, puis validez avec E quand la voile doit passer devant vous.": "Bear away to put the wind behind you, press E, then confirm with E when the sail has to swing in front of you.",
	"Virement": "Tack",
	"Remontez vers le vent, puis E en bordant : vous passez de l'autre côté de la voile d'un coup.": "Head up into the wind, then E while sheeting in: you switch to the other side of the sail in one go.",
	"Lancé, maintenez Espace : la jauge monte puis redescend. Lâchez dans la zone haute, puis tenez la planche droite en l'air.": "At speed, hold Space: the gauge rises then falls. Release in the top zone, then keep the board level in the air.",
	"Tutoriel terminé": "Tutorial complete",
	"Vous avez les bases. Naviguez librement ici, ou Échap pour revenir au menu.": "You have the basics. Sail freely here, or press Esc to go back to the menu.",
	"Prenez de la vitesse : le harnais s'accroche": "Pick up speed: the harness hooks in",
	"Décrochez : F": "Unhook: F",
	"Recrochez : F": "Hook in: F",
	"Raté : réessayez": "Missed: try again",
	"Validé": "Done",
	"Maintenir Entrée : passer l'étape": "Hold Enter: skip step",
	"Seuil : %d nds": "Threshold: %d kts",
	# défis du jour, records et statistiques, fantôme (fil défis, 11 déc.)
	"Défis et records": "Challenges and records",
	"DÉFIS ET RECORDS": "CHALLENGES AND RECORDS",
	"DÉFIS DU JOUR": "DAILY CHALLENGES",
	"STATISTIQUES": "STATS",
	"Vitesse de pointe": "Top speed",
	"500 m (moyenne)": "500 m (average)",
	"Plus haut saut": "Highest jump",
	"Plus long vol": "Longest airtime",
	"Meilleur combo": "Best combo",
	"Plus longue session": "Longest session",
	"Distance parcourue": "Distance sailed",
	"Temps sur l'eau": "Time on the water",
	"Temps au planing": "Time planing",
	"Sauts": "Jumps",
	"Figures": "Tricks",
	"Backflips et frontflips": "Backflips and frontflips",
	"Hélicos": "Heli tacks",
	"Virements": "Tacks",
	"Chutes": "Falls",
	"Courses terminées": "Races finished",
	"Victoires": "Wins",
	"Runs de vitesse": "Speed runs",
	"Défis réussis": "Challenges completed",
	"FINS gagnés": "FINS earned",
	"%s nds": "%s kts",
	"%s / %d nds": "%s / %d kts",
	"FANTÔME": "GHOST",
	"FANTÔME  ·  %s nds": "GHOST  ·  %s kts",
	"FANTÔME : ACTIVÉ": "GHOST: ON",
	"FANTÔME : DÉSACTIVÉ": "GHOST: OFF",
	"RÉUSSI": "DONE",
	"Défi réussi": "Challenge completed",
	"Bonus des trois défis : réussi": "Bonus for all three challenges: done",
	"Bonus des trois défis : +%d FINS": "Bonus for all three challenges: +%d FINS",
	"Nouveaux défis dans %d h %02d": "New challenges in %d h %02d",
	"Atteindre %d nds": "Reach %d kts",
	"Parcourir %d km": "Sail %d km",
	"Réussir %d jibes": "Land %d jibes",
	"Planer %d minutes": "Plane for %d minutes",
	"Sauter à %d m de haut": "Jump %d m high",
	"Voler %d s en un saut": "Stay %d s in the air in one jump",
	"Réussir %d figures": "Land %d tricks",
	"Réussir un backflip ou un frontflip": "Land a backflip or a frontflip",
	"Réussir %d backflips ou frontflips": "Land %d backflips or frontflips",
	"Réussir un hélico": "Land a heli tack",
	"Réussir %d hélicos": "Land %d heli tacks",
	"Enchaîner un combo": "Chain a combo",
	"Terminer une course": "Finish a race",
	"Terminer %d courses": "Finish %d races",
	"Finir une course sur le podium": "Finish a race on the podium",
	"Finir %d courses sur le podium": "Finish %d races on the podium",
	"Faire un 500 m à plus de %d nds de moyenne": "Do a 500 m run averaging over %d kts",
	"Marquer %d points au Storm Challenge": "Score %d points in the Storm Challenge",
	"DÉFI RÉUSSI : %s · +%d FINS": "CHALLENGE COMPLETE: %s · +%d FINS",
	"TOUS LES DÉFIS DU JOUR · +%d FINS": "ALL DAILY CHALLENGES DONE · +%d FINS",
	"Record de hauteur : %s m": "Height record: %s m",
	"Record de vol : %s s": "Airtime record: %s s",
	"Fantôme enregistré : votre meilleur temps": "Ghost saved: your best time",
	"Fantôme enregistré : votre meilleur run": "Ghost saved: your best run",
	# menu à quatre modes (remi 22h05)
	"LIBRE": "FREE RIDE",
	"VAGUE ET FREESTYLE": "WAVE & FREESTYLE",
	"Balade libre, sans chrono ni bouées. Choisissez la météo ou laissez le hasard.": "Free ride, no timer and no buoys. Pick the weather or leave it to chance.",
	"Régate classique, Downwind Slalom, Figure 8 Slalom ou vitesse en ligne droite, contre les autres planchistes.": "Classic regatta, Downwind Slalom, Figure 8 Slalom or straight-line speed, against the other windsurfers.",
	"Manche notée dans les vagues : bottom turns, cutbacks, aerials, sauts et figures freestyle enchaînées.": "Judged heat in the waves: bottom turns, cutbacks, aerials, jumps and chained freestyle moves.",
	"Ligne droite de 500 m sur eau plate, au largue : vitesse moyenne, pointe et records.": "500 m straight line on flat water, on a broad reach: average speed, top speed and records.",
	"CHOISIR LA MÉTÉO": "CHOOSE THE WEATHER",
	"Aléatoire · 18 à 30 nds": "Random · 18 to 30 kts",
	"Continuer": "Continue",
	"identique pour tous": "same for everyone",
	"Trop longtemps": "Too long",
	"Perdu": "Lost",
	"%s : %s  ·  %s": "%s: %s  ·  %s",
	"flèche haut": "up arrow",
	"flèche bas": "down arrow",
	"flèches gauche/droite": "left/right arrows",
	"Espace": "Space",
	"Maj": "Shift",
	"Échap": "Esc",
	"en l'air, maintenez %s": "in the air, hold %s",
	"en l'air, maintenez %s + %s": "in the air, hold %s + %s",
	"maintenez %s pendant le jibe": "hold %s during the jibe",
	"descendez la face d'une vague au planing": "ride down a wave face while planing",
	"HÉLICO": "HELI TACK",
	"HÉLICO !": "HELI TACK!",
	"DOUBLE HÉLICO !": "DOUBLE HELI TACK!",
	"%s gagne la manche en %s": "%s wins the heat in %s",
	"Classement : %s sur %d": "Position: %s of %d",
	"un autre planchiste": "another windsurfer",
	"Collision avec %s": "Collision with %s",
	"vous": "you",
	"Bouée percutée !": "Buoy hit!",
	"%s vous frôle pour frimer": "%s buzzes past you to show off",
	"FRÔLÉ !": "BUZZED!",
	"VITESSE": "SPEED",
	"VAGUE": "WAVE",
	"FREESTYLE": "FREESTYLE",
	"FREESTYLE : 3 min. %s + direction = figure, rappuyez %s dans la zone blanche": "FREESTYLE: 3 min. %s + direction = trick, press %s again in the white zone",
	"Plus que %d s": "%d s left",
	"Trop lent pour un %s (%d nds mini)": "Too slow for a %s (%d kts minimum)",
	"À bout de souffle : récupérez avant la prochaine figure": "Out of breath: recover before the next trick",
	"Figure lâchée trop tôt": "Trick released too early",
	"PROPRE": "CLEAN",
	"Fin de manche : %d points. Nouveau record !": "End of heat: %d points. New record!",
	"Fin de manche : %d points (record %d). R pour rejouer": "End of heat: %d points (record %d). R to replay",
	"freestyle  ·  fin de manche": "freestyle  ·  end of heat",
	"%d pts": "%d pts",
	"%s spock   %s + haut vulcan   %s + bas culo   %s + côté flaka": "%s spock   %s + up vulcan   %s + down culo   %s + side flaka",
	"record  %d%s": "record  %d%s",
	"R pour rejouer": "R to replay",
	"Régate classique": "Classic regatta",
	"Downwind Slalom": "Downwind Slalom",
	"Figure 8 Slalom": "Figure 8 Slalom",
	"jibez à chaque bouée en descendant sous le vent": "jibe at every buoy on the way downwind",
	"%d tours en huit autour des deux bouées": "%d figure-eight laps around the two buoys",
	"bouée au vent, porte sous le vent, bouée au vent, arrivée au portant": "windward buoy, leeward gate, windward buoy, downwind finish",
	"%s : départ dans %d s, %s. Restez derrière la ligne.": "%s: start in %d s, %s. Stay behind the line.",
	"30 secondes": "30 seconds",
	"10 secondes : lancez-vous au travers": "10 seconds: get going on a beam reach",
	"Attention : vous êtes au-delà de la ligne": "Careful: you are over the line",
	"DÉPART VOLÉ (OCS) : repassez derrière la ligne": "OVER EARLY (OCS): go back behind the line",
	"Partez ! Franchissez la ligne": "Go! Cross the line",
	"Départ réparé : franchissez la ligne": "Start cleared: cross the line",
	"Départ ! Cap sur la bouée 1": "Start! Head for buoy 1",
	"Ligne de départ": "Start line",
	"Ligne de départ (repassez derrière)": "Start line (go back behind)",
	"Arrivée": "Finish",
	"Bouée au vent (contournez-la)": "Windward buoy (round it)",
	"Porte sous le vent (passez entre les deux)": "Leeward gate (pass between the two)",
	"Bouée %d (jibez)": "Buoy %d (jibe)",
	"Ligne d'arrivée": "Finish line",
	"Mauvais sens : jibez autour de la bouée": "Wrong way: jibe around the buoy",
	"Bouée %d : %s · bord %s": "Buoy %d: %s · leg %s",
	"(record perso, %s s)": "(personal best, %s s)",
	"(record perso)": "(personal best)",
	"record perso": "personal best",
	"chute": "fall",
	"+%d jibe propre": "+%d clean jibe",
	"Dernier bord : cap sur l'arrivée": "Last leg: head for the finish",
	"Cap sur la bouée au vent : remontez en tirant des bords": "Head for the windward buoy: beat upwind",
	"Cap sur la porte sous le vent": "Head for the leeward gate",
	"Cap sur la bouée %d": "Head for buoy %d",
	"Arrivée ! Temps : %s": "Finish! Time: %s",
	"%d points": "%d points",
	"Nouveau record !": "New record!",
	"Premier temps enregistré": "First time recorded",
	"(record : %s)": "(record: %s)",
	"Race : aucun parcours de slalom sûr trouvé, placement par défaut": "Race: no safe slalom course found, default layout",
	"VITESSE : 500 m chronométrés au largue. Passez la porte orange à fond": "SPEED: 500 m timed on a broad reach. Go through the orange gate flat out",
	"Chrono lancé": "Timer started",
	"Hors du couloir : passez entre les bouées orange": "Outside the lane: pass between the orange buoys",
	"Chute : run annulé": "Fall: run cancelled",
	"Sorti du couloir : run annulé": "Left the lane: run cancelled",
	"Demi-tour : run annulé": "Turned back: run cancelled",
	"Prêt pour un nouveau run": "Ready for a new run",
	"remontez au-dessus de la porte ou R": "go back upwind of the gate or press R",
	"500 m en %.2f s  ·  moyenne %.2f nds  ·  pointe %.1f nds": "500 m in %.2f s  ·  average %.2f kts  ·  peak %.1f kts",
	"RECORD !": "RECORD!",
	"vitesse  ·  500 m": "speed  ·  500 m",
	"jusqu'à la porte de départ": "to the start gate",
	"%d / 500 m  ·  pointe %.1f nds": "%d / 500 m  ·  peak %.1f kts",
	"%.2f nds": "%.2f kts",
	"moyenne sur 500 m  ·  %.2f s  ·  pointe %.1f nds": "500 m average  ·  %.2f s  ·  peak %.1f kts",
	"annulé": "cancelled",
	"record  %.2f nds moy.  ·  %.1f nds pointe": "record  %.2f kts avg.  ·  %.1f kts peak",
	"STORM CHALLENGE : 3 minutes pour enchaîner les figures dans les vagues": "STORM CHALLENGE: 3 minutes to chain tricks in the waves",
	"VAGUE : 5 min. Notées : 2 meilleures vagues + meilleur saut, sur 30": "WAVE: 5 min. Scored: 2 best waves + best jump, out of 30",
	"Vague prise": "Wave caught",
	"Vague notée %.1f / 10%s": "Wave scored %.1f / 10%s",
	"(chute)": "(fall)",
	"Saut raté : pas noté": "Failed jump: not scored",
	"Saut noté %.1f / 10": "Jump scored %.1f / 10",
	"Fin de manche : %.2f / 30. Nouveau record !": "End of heat: %.2f / 30. New record!",
	"Fin de manche : %.2f / 30 (record %.2f). R pour rejouer": "End of heat: %.2f / 30 (record %.2f). R to replay",
	"vague  ·  fin de manche": "wave  ·  end of heat",
	"vagues": "waves",
	"saut": "jump",
	"total %.2f": "total %.2f",
	"sur la vague  %.1f / 10  ·  %s": "on the wave  %.1f / 10  ·  %s",
	"faites des bottom turns": "do some bottom turns",
	"record  %.2f / 30%s": "record  %.2f / 30%s",
	"Test de chute": "Fall test",
	"FPS moyen : ": "Average FPS: ",
	"Ciel de traîne et lumière": "Showery sky and light",
	"Relief de la côte, falaises et rochers": "Coastline, cliffs and rocks",
	"Vent et risées": "Wind and gusts",
	"Houle, clapot et écume": "Swell, chop and foam",
	"Phare et blocs de granit": "Lighthouse and granite blocks",
	"Planche, voile et planchiste": "Board, sail and windsurfer",
	"Bouées de régate et sons": "Race buoys and sounds",
	"Les autres planchistes": "The other windsurfers",
	"Instruments": "Instruments",
	"Balade libre": "Free ride",
	"météo": "weather",
	"Grosse houle de tempête : les séries arrivent toutes les 2 min, surfez la face": "Big storm swell: sets roll in every 2 min, surf the face",
	"Conditions : %d nds du %s": "Conditions: %d kts from %s",
	"retour à l'eau": "back on the water",
	"Ciel": "Sky",
	"selon le vent": "depends on wind",
	"beau temps": "fair weather",
	"temps moyen": "average weather",
	"mauvais temps": "bad weather",
	"Météo": "Weather",
	"Maintenir : retour au départ": "Hold: back to start",
	"O": "W",
	"SO": "SW",
	"NO": "NW",
	"OSO": "WSW",
	"ONO": "WNW",
	"SSO": "SSW",
	"NNO": "NNW",
	"Focale": "Focal length",
	"Mise au point": "Focus",
	"Ouverture": "Aperture",
	"Exposition": "Exposure",
	"Roulis": "Roll",
	"Saturation": "Saturation",
	"Contraste": "Contrast",
	"Vignettage": "Vignette",
	"Grille des tiers": "Rule-of-thirds grid",
	"Mise au point auto sur le planchiste": "Autofocus on the windsurfer",
	"Réglages remis à zéro": "Settings reset",
	"Photo enregistrée : ": "Photo saved: ",
	"Impossible d'enregistrer la photo": "Could not save the photo",
	"Auto": "Auto",
	"Sans flou": "No blur",
	"Oui": "Yes",
	"Non": "No",
	"%s%s%s%s  déplacer   %s / %s  descendre / monter": "%s%s%s%s  move   %s / %s  down / up",
	"Maj  rapide   Souris  regarder   Molette  focale": "Shift  fast   Mouse  look   Wheel  focal length",
	"Flèches  choisir et régler   %s  mise au point auto": "Arrows  select and adjust   %s  autofocus",
	"Entrée ou clic  photo   %s  masquer   %s  quitter": "Enter or click  photo   %s  hide   %s  exit",
	"MODE PHOTO": "PHOTO MODE",
	"Heure": "Time of day",
	"Distance": "Distance",
	"Filtre": "Filter",
	"Grain": "Grain",
	"Centre": "Center",
	"Manuelle": "Manual",
	"Chaud": "Warm",
	"Froid": "Cool",
	"Délavé": "Faded",
	"Diapositive": "Slide film",
	"Cinéma": "Cinema",
	"Noir et blanc": "Black and white",
	"Sépia": "Sepia",
	"Infini": "Infinity",
	"Tout est net": "Everything sharp",
	"Zone nette : de %s à l'infini": "Sharp zone: %s to infinity",
	"Zone nette : de %s à %s": "Sharp zone: %s to %s",
	"Mise au point sur le planchiste": "Focus on the windsurfer",
	"Mise au point verrouillée à %s": "Focus locked at %s",
	"Flèches  choisir et régler   %s  planchiste   Clic droit  centre": "Arrows  select and adjust   %s  windsurfer   Right click  center",
	"Sous-toilé": "Underpowered",
	"Sur-toilé": "Overpowered",
	"Bien toilé": "Well powered",
	"Record : %d nds": "Record: %d kts",
	"Catapulte ! Choquez dans les rafales": "Catapult! Sheet out in the gusts",
	"Dévent ! Bordez quand le vent mollit": "Lull! Sheet in when the wind drops",
	"Voile à contre : tombé dans le lit du vent": "Sail backwinded: fell head to wind",
	"Bras tétanisés : crochetez le harnais (F)": "Arms pumped out: hook into the harness (F)",
	"Trop peu de vent dans la voile pour crocheter": "Not enough wind in the sail to hook in",
	"SURF DE VAGUE !": "WAVE RIDE!",
	"Spin-out ! Choquez ou abattez": "Spin-out! Sheet out or bear away",
	"Spin-out : tombé": "Spin-out: fell",
	"Appel parfait !": "Perfect take-off!",
	"La voile a accroché l'eau": "The sail caught the water",
	"Record de vitesse : %d nds": "Speed record: %d kts",
	"Virement : le tour du mât en 3 pas": "Tack: around the mast in 3 steps",
	"Jibe : abattez puis validez. Maintenez E pour coucher la voile": "Jibe: bear away then confirm. Hold E to lay the sail down",
	"Jibe : abattez, la voile passera devant": "Jibe: bear away, the sail will flip in front",
	"Pas assez de vent pour sortir de l'eau : attendez une risée": "Not enough wind to get out of the water: wait for a gust",
	"Maintenez D pour repartir": "Hold D to get going",
	"Trop longtemps à l'eau": "Too long in the water",
	"La voile vous a écrasé : retombé dessous": "The sail crushed you: fell back under it",
	"Voile trop basse : elle retombe à l'eau": "Sail too low: it drops back into the water",
	"Waterstart parfait": "Perfect waterstart",
	"Waterstart réussi": "Waterstart done",
	"Virement réussi": "Tack done",
	"Trop tard : la voile passe mal": "Too late: messy sail flip",
	"Jibe laborieux": "Sloppy jibe",
	"Jibe couché !": "Laydown jibe!",
	"Jibe planant !": "Planing jibe!",
	"Jibe réussi": "Jibe done",
	"Jibe abandonné": "Jibe aborted",
	"Risée en approche · du %s · %d s": "Gust incoming · from %s · %d s",
	"Table top pas rentrée à temps": "Table top not pulled back in time",
	"Pieds hors des straps à la réception": "Feet out of the straps on landing",
	"BOOST +%d nds": "BOOST +%d kts",
	"Saut de %.1f m": "%.1f m jump",
	"Réception dure": "Hard landing",
	"Hélico raté : retombé de travers": "Failed heli tack: landed sideways",
	"Mauvaise réception": "Bad landing",
	"Aileron planté dans les rochers !": "Fin stuck in the rocks!",
	"L'aileron a touché le sable !": "The fin hit the sand!",
	"Dans les rochers !": "Into the rocks!",
	"Planté sur la plage": "Stuck on the beach",
	"Échoué sur la plage": "Beached",
	"Dans le ponton !": "Into the pontoon!",
	"Trop au large : revenez dans la baie": "Too far out: come back into the bay",
	"Perdu au large": "Lost at sea",
	"Virage trop serré : la voile a planté dans l'eau": "Turn too tight: the sail dug into the water",
	"La voile passe au vent (maintenir : plus vite)": "Sail flipping upwind (hold: faster)",
	"Orientez la planche en travers du vent": "Point the board across the wind",
	"Attendez une risée": "Wait for a gust",
	"Maintenir : waterstart": "Hold: waterstart",
	"Poussez pour un waterstart parfait": "Push for a perfect waterstart",
	"Équilibre": "Balance",
	"la voile écrase": "the sail is crushing",
	"la voile retombe": "the sail is dropping",
	"Tenez l'équilibre, bordé": "Keep your balance, sheeted in",
	"Sortez du jibe": "Exit the jibe",
	"Validez : la voile passe devant": "Confirm: the sail flips in front",
	"Maintenez : couchez la voile": "Hold: lay the sail down",
	"Abattez : la voile passe devant": "Bear away: the sail flips in front",
	"LÂCHEZ !": "RELEASE!",
	"Appel du saut...": "Loading the jump...",
	"Rééquilibrez": "Rebalance",
	"nez trop bas": "nose too low",
	"nez trop haut": "nose too high",
	"remettez la planche dans l'axe": "straighten the board",
	"Spin-out : choquez": "Spin-out: sheet out",
	"Choquez, catapulte !": "Sheet out, catapult!",
	"Bordez !": "Sheet in!",
	"Crochetez le harnais": "Hook into the harness",
	"Pompez pour déjauger": "Pump to get planing",
	"Détail de la mer": "Sea detail",
	"Écume": "Foam",
	"Lumière à travers les vagues": "Light through the waves",
	"Rides fines": "Fine ripples",
	"Transparence et réfraction": "Transparency and refraction",
	"Caustiques sur le fond": "Caustics on the seabed",
	"Risées sur l'eau": "Gusts on the water",
	"Vagues de bord": "Shore waves",
	"Reflets nets dans l'eau": "Sharp reflections in the water",
	"Déferlantes 3D": "3D breakers",
	"Nuages": "Clouds",
	"Brume": "Haze",
	"Brouillard volumétrique": "Volumetric fog",
	"Ombres": "Shadows",
	"Occlusion ambiante (SSAO)": "Ambient occlusion (SSAO)",
	"Halo lumineux": "Glow",
	"Étalonnage couleur": "Color grading",
	"Grain de film": "Film grain",
	"Aberration chromatique": "Chromatic aberration",
	"Lignes de vitesse": "Speed lines",
	"Gerbes de la planche": "Board spray",
	"Sillage": "Wake",
	"Tremblement de caméra": "Camera shake",
	"Planchiste": "Windsurfer",
	"Éléments du décor": "Scenery props",
	"Rochers détaillés": "Detailed rocks",
	"Anticrénelage MSAA": "MSAA anti-aliasing",
	"Anticrénelage FXAA": "FXAA anti-aliasing",
	"Anticrénelage TAA": "TAA anti-aliasing",
	"Échelle de rendu": "Render scale",
	"Synchronisation verticale": "Vertical sync",
	"Plein écran (F11)": "Fullscreen (F11)",
	"Afficher les FPS": "Show FPS",
	"Pluie, embruns et gouttes": "Rain, spray and drops",
	"Rayons de soleil": "Sun rays",
	"Gouttelettes": "Droplets",
	"Mer (tout le plan d'eau)": "Sea (whole water area)",
	"Terrain (plage, fonds)": "Terrain (beach, seabed)",
	"Falaises": "Cliffs",
	"Ciel (shader et reflets du ciel)": "Sky (shader and sky reflections)",
	"Soleil (lumière directe)": "Sun (direct light)",
	"Post-traitement (tout)": "Post-processing (all)",
	"Interface en jeu (HUD)": "In-game interface (HUD)",
	"Son": "Sound",
	"Voile et gréement": "Sail and rig",
	"Planche": "Board",
	"Mer": "Sea",
	"Ciel et lumière": "Sky and light",
	"Image": "Display",
	"Effets et scène": "Effects and scene",
	"Blocs entiers (debug)": "Whole blocks (debug)",
	"F3 POUR FERMER": "F3 TO CLOSE",
	"MS / IMAGE": "MS / FRAME",
	"APPELS DE RENDU": "DRAW CALLS",
	"MÉMOIRE VIDÉO": "VIDEO MEMORY",
	"OBJETS": "OBJECTS",
	"Autres": "Other",
	"Trouver ce qui rame": "Find what is slow",
	"Tout couper": "Turn everything off",
	"Tout remettre": "Restore everything",
	"Coupe tout (vsync compris), puis rallume un élément à la fois en regardant les FPS et le GPU MS. F9 en jeu : banc automatique dans perf_log.txt.": "Turns everything off (vsync included), then turn one item back on at a time while watching FPS and GPU MS. F9 in game: automatic benchmark in perf_log.txt.",
	"Développement": "Development",
	"Gameplay simplifié (pas de chute)": "Simplified gameplay (no falls)",
	"Relevé direct après une chute": "Instant recovery after a fall",
	"Partir au planing": "Start planing",
	"Se relever": "Get back up",
	"TP départ libre": "TP free start",
	"TP vagues de bord": "TP shore waves",
	"TP départ régate": "TP race start",
	"TP large (houle)": "TP offshore (swell)",
	"TP 150 m devant": "TP 150 m ahead",
	"Bas": "Low",
	"Moyen": "Medium",
	"Haut": "High",
	"%d Mo": "%d MB",
	"rappuyez": "press again",
	"dans la zone blanche": "in the white zone",
	"porte de départ  ·  %d m": "start gate  ·  %d m",
	"Baie du Phare": "Lighthouse Bay",
	"Bretagne nord": "North Brittany",
	"pointe ouest": "west point",
	"récif": "reef",
	"au large": "offshore",
	"Plan d'eau": "Sailing area",
	"Nazaré · Giga houle": "Nazaré · Giant swell",
	"Mode libre": "Free mode",
	"Régate · Slalom": "Race · Slalom",
	"Réglage du matériel": "Gear setup",
	"départ": "start",
	"arrivée": "finish",
	"%d nds du %s · %d h %02d": "%d kts from %s · %d:%02d",
	"Vent (nœuds)": "Wind (knots)",
	"Prévisions du jour": "Today's forecast",
	"vent": "wind",
	"nds": "kts",
	"rafales": "gusts",
	"direction": "direction",
	"temp.": "temp.",
	"plage": "beach",
	"phare": "lighthouse",
	"falaises": "cliffs",
	"Vent (nds)": "Wind (kts)",
	"Rafales (nds)": "Gusts (kts)",
	"Vagues (m)": "Waves (m)",
	"Temp. (°c)": "Temp. (°c)",
	"Direction": "Direction",
	"RISÉE !": "GUST!",
	"Le nez broute": "Nose is plowing",
	"rotation %d°": "rotation %d°",
	"vol": "airtime",
	"hauteur": "height",
	"surtoilé : choquez": "overpowered: sheet out",
	"à bout de souffle": "out of breath",
	"énergie": "energy",
	"jibe": "jibe",
	"voile changée": "sail flipped",
	"la voile passe devant": "the sail flips in front",
	"OCS": "OCS",
	"DÉPART VOLÉ : repassez derrière la ligne (%d m)": "OVER EARLY: go back behind the line (%d m)",
	"Au-delà de la ligne ! Revenez (%d m)": "Over the line! Come back (%d m)",
	"Porte": "Gate",
	"Virez": "Tack",
	"Gauche": "Left",
	"Droite": "Right",
	"Jibez": "Jibe",
	"Virez MAINTENANT": "Tack NOW",
	"Jibez MAINTENANT": "Jibe NOW",
	"Virez à la bouée": "Tack at the buoy",
	"Jibez à la bouée": "Jibe at the buoy",
	"storm challenge  ·  fin de manche": "storm challenge  ·  end of heat",
	"storm challenge": "storm challenge",
	"record": "record",
	"repassez la ligne": "go back over the line",
	"bord %d / %d": "leg %d / %d",
	"Border / choquer": "Sheet in / out",
	"Tourner": "Steer",
	"Abattre / lofer": "Bear away / head up",
	"Choquer / border": "Sheet out / in",
	"Saut": "Jump",
	"Manœuvre": "Maneuver",
	"Harnais": "Harness",
	"Vue": "View",
	"Regarder derrière": "Look behind",
	"Carte": "Map",
	"Pause": "Pause",
	"Aide": "Help",
	"%d M": "%d M",
	"PASSEZ ENTRE": "PASS BETWEEN",
	"BOUÉE %d · À %s · %s": "BUOY %d · ON YOUR %s · %s",
	"DROITE": "RIGHT",
	"GAUCHE": "LEFT",
	"BOUÉE AU VENT": "WINDWARD BUOY",
	"CONTOURNEZ": "ROUND IT",
	"DÉPART": "START",
	"REPASSEZ DERRIÈRE LA LIGNE": "GO BACK BEHIND THE LINE",
	"ARRIVÉE": "FINISH",
	"NOUVEAU RECORD": "NEW RECORD",
	"TEMPS": "TIME",
	"Régate": "Race",
	"Merci d'avoir couru": "Thanks for racing",
	"RISÉE DANS %d": "GUST IN %d",
	"PLANING": "PLANING",
	"1er": "1st",
	"Abattre": "Bear away",
	"Lofer": "Head up",
	"Border": "Sheet in",
	"Choquer": "Sheet out",
	"Tourner à gauche": "Turn left",
	"Tourner à droite": "Turn right",
	"Saut (maintenir)": "Jump (hold)",
	"Virement / jibe": "Tack / jibe",
	"Pomper": "Pump",
	"Figure freestyle": "Freestyle trick",
	"Recommencer": "Restart",
	"Menu debug": "Debug menu",
	"Flèches": "Arrows",
	"Haut et bas : border et choquer. Gauche et droite : tourner la planche.": "Up and down: sheet in and out. Left and right: steer the board.",
	"Classique": "Classic",
	"Haut et bas : abattre et lofer. Gauche et droite : choquer et border.": "Up and down: bear away and head up. Left and right: sheet out and in.",
	"Vent moyen": "Average wind",
	"Direction du vent": "Wind direction",
	"Rafales": "Gusts",
	"Houle": "Swell",
	"Sensibilité de la souris": "Mouse sensitivity",
	"Jouer": "Play",
	"Réglages": "Settings",
	"Quitter": "Quit",
	"GLISSE ET COURSE": "RIDE AND RACE",
	"Balade libre, sans chrono ni bouées. Météo tirée au hasard à chaque sortie.": "Free ride, no timer and no buoys. Random weather every session.",
	"Trois formats de course : régate classique, Downwind Slalom ou Figure 8 Slalom. Chrono et records.": "Three race formats: classic regatta, Downwind Slalom or Figure 8 Slalom. Timer and records.",
	"Couloir de 500 m sur eau plate, au largue, par 27 nds : vitesse moyenne, pointe et records.": "500 m lane on flat water, broad reach, 27 kts: average speed, peak and records.",
	"Manche de 5 min dans les déferlantes : bottom turns, cutbacks, aerials et sauts notés sur 30.": "5 min heat in the breakers: bottom turns, cutbacks, aerials and jumps scored out of 30.",
	"Belle houle régulière et peu de clapot, 3 min : sauts, spock, vulcan, culo, flaka, enchaînés en combos.": "Nice regular swell and little chop, 3 min: jumps, spock, vulcan, culo, flaka, chained into combos.",
	"Énorme tempête au ras des côtes : 3 minutes pour marquer un max de points en figures dans les vagues.": "Huge storm right along the coast: 3 minutes to score as many points as possible with tricks in the waves.",
	"CLASSIQUE": "CLASSIC",
	"Une bouée au vent, une porte sous le vent : on remonte en tirant des bords, on redescend au portant. Deux tours.": "One windward buoy, one leeward gate: beat upwind, then run back downwind. Two laps.",
	"Bouées en zigzag qui descendent sous le vent : un jibe à chaque bouée, au planing.": "Zigzag buoys going downwind: one jibe at every buoy, while planing.",
	"Deux bouées en travers du vent : deux tours en huit, un jibe autour de chacune.": "Two buoys across the wind: two figure-eight laps, one jibe around each.",
	"CHOISIR UN FORMAT": "CHOOSE A FORMAT",
	"Retour": "Back",
	"Aucun": "None",
	"Facile": "Easy",
	"Difficile": "Hard",
	"ADVERSAIRES": "OPPONENTS",
	"CHOISIR UNE MAP": "CHOOSE A MAP",
	"Reprendre": "Resume",
	"Mode photo": "Photo mode",
	"Matériel": "Gear",
	"Menu principal": "Main menu",
	"RÉGLAGES": "SETTINGS",
	"CONDITIONS": "CONDITIONS",
	"COMMANDES": "CONTROLS",
	"Commandes": "Controls",
	"IMAGE": "DISPLAY",
	"SON": "SOUND",
	"Musique": "Music",
	"Sons du jeu": "Game sounds",
	"AUTRES PLANCHISTES": "OTHER WINDSURFERS",
	"CLASSEMENT  ·  MOY. 500 M": "STANDINGS  ·  500 M AVG",
	"Planchistes IA en balade libre": "AI windsurfers in free ride",
	"SCHÉMA DE TOUCHES": "KEY LAYOUT",
	"CIEL": "SKY",
	"MOMENT DE LA JOURNÉE": "TIME OF DAY",
	"Après-midi": "Afternoon",
	"Lever du soleil": "Sunrise",
	"Matin": "Morning",
	"Midi": "Midday",
	"Coucher du soleil": "Sunset",
	"Heure bleue": "Blue hour",
	"Selon le vent": "Depends on wind",
	"Beau temps": "Fair weather",
	"Temps moyen": "Average weather",
	"Mauvais temps": "Bad weather",
	"MÉTÉO": "WEATHER",
	"Évolutive": "Changing",
	"%d° %s": "%d° %s",
	"LANGUE": "LANGUAGE",
	"Langue": "Language",
	"VENT": "WIND",
	"MATÉRIEL": "GEAR",
	"CHOIX": "CHOICE",
	"Poids du rider": "Rider weight",
	"Voile": "Sail",
	"Taille de voile": "Sail size",
	"Bordure": "Outhaul",
	"Molle": "Loose",
	"Dure": "Tight",
	"Aileron": "Fin",
	"Pied de mât": "Mast foot",
	"Arrière": "Back",
	"Avant": "Forward",
	"PRÉVISIONS": "FORECAST",
	"ESTIMATION": "ESTIMATE",
	"Vent mini pour planer": "Minimum wind to plane",
	"Vitesse max": "Top speed",
	"Voile conseillée": "Recommended sail",
	"Déjauge": "Early planing",
	"Remontée au vent": "Upwind ability",
	"Contrôle": "Control",
	"RETOUR": "BACK",
	"NAVIGUER": "SAIL",
	"Vent actuel : %d nds de %s, rafales à %d nds.": "Current wind: %d kts from %s, gusts up to %d kts.",
	"IMPOSÉE": "FIXED",
	"déjauge plus tôt": "planes earlier",
	"plus rapide": "faster",
	"moins de traînée": "less drag",
	"BABOU SLALOM, saine et polyvalente. %s.": "BABOU SLALOM, forgiving and versatile. %s.",
	"Planche de course : %s. %s.": "Race board: %s. %s.",
	"+%d %% puissance": "+%d %% power",
	"plus de puissance": "more power",
	"plus de vitesse": "more speed",
	"plus rigide, faseye moins": "stiffer, flutters less",
	"SHOTSAIL FREERIDE : tolérante et facile à régler.": "SHOTSAIL FREERIDE: forgiving and easy to tune.",
	"Voile de course : %s.": "Race sail: %s.",
	"Petite voile : maniable et facile à tenir dans la brise, mais il faut du vent pour planer.": "Small sail: easy to handle in a breeze, but it needs wind to plane.",
	"Voile polyvalente : bon compromis entre puissance et contrôle.": "Versatile sail: good balance between power and control.",
	"Grande voile : déjauge tôt dans le petit temps, plus physique quand ça rentre.": "Big sail: planes early in light wind, more physical when it picks up.",
	"Très grande voile : plane dans peu de vent, mais lourde à tenir dans les rafales.": "Very big sail: planes in little wind, but heavy to hold in the gusts.",
	"Ici, vous êtes sur-toilé : prenez plus petit.": "Here you are overpowered: go smaller.",
	"Ici, vous êtes sous-toilé : prenez plus grand.": "Here you are underpowered: go bigger.",
	"Bordure molle : plus de puissance pour déjauger, moins de vitesse de pointe.": "Loose outhaul: more power to get planing, less top speed.",
	"Bordure dure : voile plate, rapide et contrôlable, mais moins de reprise.": "Tight outhaul: flat sail, fast and controllable, but less acceleration.",
	"Bordure moyenne : creux équilibré, bon réglage pour commencer.": "Medium outhaul: balanced draft, a good setting to start with.",
	"Grand aileron : déjauge plus tôt et remonte mieux, mais décroche moins vite au large et soulève la planche dans le clapot.": "Big fin: planes earlier and points higher, but slower off the wind and lifts the board in chop.",
	"Aileron moyen-grand : bonne remontée, appuis fermes. À réduire si la planche s'envole.": "Medium-large fin: good upwind, firm footing. Go smaller if the board takes off.",
	"Aileron moyen : planche plus libre et vive, un peu moins de cap au près.": "Medium fin: freer and livelier board, a bit less pointing upwind.",
	"Petit aileron : contrôle dans la brise et le clapot, mais spin-out plus fréquent et moins de remontée.": "Small fin: control in a breeze and chop, but more spin-outs and less upwind.",
	"Pied de mât en avant : planche collée, contrôle dans le sur-toilé.": "Mast foot forward: board stays down, control when overpowered.",
	"Pied de mât en arrière : nez libre et planche qui décolle, idéal dans le petit temps.": "Mast foot back: free nose and a board that lifts, ideal in light wind.",
	"Pied de mât au milieu : compromis entre vitesse et contrôle.": "Mast foot in the middle: balance between speed and control.",
	"SOUS-TOILÉ": "UNDERPOWERED",
	"BIEN TOILÉ": "WELL POWERED",
	"SUR-TOILÉ": "OVERPOWERED",
	"Estimation indisponible.": "Estimate unavailable.",
	"Prévisions indisponibles.": "Forecast unavailable.",
	"RAFALES": "GUSTS",
	"DIRECTION": "DIRECTION",
	"HOULE": "SWELL",
	"%s · force %s · %d nds": "%s · force %s · %d kts",
	"vent debout": "head to wind",
	"près": "close-hauled",
	"travers": "beam reach",
	"largue": "broad reach",
	"grand largue": "deep reach",
	"vent arrière": "dead downwind",
	"Percuté une balise !": "Hit a beacon!",
	"Percuté une barge !": "Hit a barge!",
	"Pétole": "Flat calm",
	"Temps calme": "Calm",
	"Petit temps": "Light wind",
	"Brise": "Breeze",
	"Forte brise": "Strong breeze",
	"Grand frais": "Near gale",
	"Coup de vent": "Gale",
	"Tempête": "Storm",
	"grain": "squall",}

## Préfixes suivis d'une valeur collée (nom, nombre).
const P := {
	"Collision avec ": "Collision with ",
	"FRÔLÉ ! ": "BUZZED! ",
	"Photo enregistrée : ": "Photo saved: ",
	"FPS moyen : ": "Average FPS: ",
	"vol ": "airtime ",
	"hauteur ": "height ",
	"record  ": "record  ",
	"TEMPS ": "TIME ",
	"DOUBLE ": "DOUBLE ",
	"TRIPLE ": "TRIPLE ",
	"Auto  ": "Auto  ",}

## Séparateurs essayés dans l'ordre : [français, anglais].
const SEPS := [["\n", "\n"], ["   ·   ", "   ·   "], ["  ·  ", "  ·  "], [" · ", " · "], [" : ", ": "], [" / ", " / "]]

var _upper := {}        # clé en capitales -> anglais en capitales
var _tpl: Array = []    # [RegEx, format anglais, types des champs]
var _shape := {}        # forme du texte (chiffres -> #) -> index du motif, -1 = aucun
var _cache := {}
var _num := RegEx.create_from_string("\\d+(?:[.,]\\d+)?")
var _spec := RegEx.create_from_string("%[-+ 0-9.]*[dfsx%]")
var _dec := RegEx.create_from_string("(\\d),(\\d)")
var _ord := RegEx.create_from_string("^(\\d+)(e|er|E|ER)$")
var _times := RegEx.create_from_string("^(.*?)(\\s*×\\s*\\d+)$")
var _paren := RegEx.create_from_string("^(.*\\S)(\\s+)\\(([^()]*)\\)$")

func _init() -> void:
	locale = "en"
	for k in D:
		var ks: String = k
		var u := ks.to_upper()
		if u != ks and not D.has(u):
			_upper[u] = str(D[k]).to_upper()
	for k in D:
		var ks: String = k
		if not ks.contains("%"):
			continue
		_add_tpl(ks, str(D[k]))
		var u := _upper_fmt(ks)
		if u != ks and not D.has(u):
			_add_tpl(u, _upper_fmt(str(D[k])))

## Capitales sans toucher aux champs (%d reste %d).
func _upper_fmt(f: String) -> String:
	var out := ""
	var last := 0
	for m in _spec.search_all(f):
		out += f.substr(last, m.get_start() - last).to_upper() + m.get_string()
		last = m.get_end()
	return out + f.substr(last).to_upper()

func _add_tpl(fr: String, en: String) -> void:
	var pat := "^"
	var types: Array = []
	var last := 0
	for m in _spec.search_all(fr):
		pat += _esc(fr.substr(last, m.get_start() - last))
		var sp := m.get_string()
		var t := sp.right(1)
		if t == "%":
			pat += "%"
		elif t == "s":
			pat += "(.*?)"
			types.append("s")
		elif t == "f":
			pat += "([-+]?\\d+(?:[.,]\\d+)?)"
			types.append("n")
		else:
			pat += "([-+]?\\d+)"
			types.append("n")
		last = m.get_end()
	pat += _esc(fr.substr(last)) + "$"
	if types.is_empty():
		return
	if not types.has("s") and fr == en:
		return
	var re := RegEx.create_from_string(pat)
	if re.is_valid():
		_tpl.append([re, en, types])

static func _esc(s: String) -> String:
	var out := ""
	for c in s:
		if "\\^$.|?*+()[]{}".contains(c):
			out += "\\" + c
		else:
			out += c
	return out

func _get_message(src_message: StringName, _context: StringName) -> StringName:
	# seulement quand l'anglais est choisi (sinon Godot nous appellerait comme langue de repli)
	if not TranslationServer.get_locale().begins_with("en"):
		return StringName()
	var s := String(src_message)
	if s == "":
		return StringName()
	if _cache.has(s):
		return _cache[s]
	var r := _tr(s, 0)
	if _cache.size() > 4000:
		_cache.clear()
	var out := StringName(r) if r != s else StringName()
	_cache[s] = out
	return out

func _tr(s: String, depth: int) -> String:
	if D.has(s):
		return D[s]
	if _upper.has(s):
		return _upper[s]
	if depth > 5 or s.length() < 1:
		return s
	# espaces autour
	var core := s.strip_edges()
	if core != s:
		if core == "":
			return s
		var i0 := s.find(core)
		var t := _tr(core, depth + 1)
		return s.left(i0) + t + s.substr(i0 + core.length()) if t != core else s
	# « … ! » et « … ? » à la française
	if s.ends_with(" !") or s.ends_with(" ?"):
		var t2 := _tr(s.left(-2), depth + 1)
		return t2 + s.right(1)
	# rang : 1er, 2e
	var mo := _ord.search(s)
	if mo:
		return _ordinal(int(mo.get_string(1)))
	# combo « ×3 »
	var mx := _times.search(s)
	if mx and mx.get_string(1) != "":
		return _tr(mx.get_string(1), depth + 1) + mx.get_string(2)
	# « … (précision) » en fin de texte
	var mp := _paren.search(s)
	if mp:
		var a := _tr(mp.get_string(1), depth + 1)
		var b := _tr(mp.get_string(3), depth + 1)
		if a != mp.get_string(1) or b != mp.get_string(3):
			return a + mp.get_string(2) + "(" + b + ")"
	# formats
	var r := _match_tpl(s, depth)
	if r != "":
		return r
	# préfixes
	for p in P:
		if s.begins_with(p) and s.length() > str(p).length():
			return str(P[p]) + _tr(s.substr(str(p).length()), depth + 1)
	# morceaux
	for sp in SEPS:
		if s.contains(sp[0]):
			var parts := s.split(sp[0])
			var chg := false
			var outp := PackedStringArray()
			for p in parts:
				var t3 := _tr(p, depth + 1)
				chg = chg or t3 != p
				outp.append(t3)
			if chg or sp[0] != sp[1]:
				return sp[1].join(outp)
			return _decimals(s)
	return _decimals(s)

func _match_tpl(s: String, depth: int) -> String:
	if _tpl.is_empty():
		return ""
	var shape := _num.sub(s, "#", true)
	var idx: int = _shape.get(shape, -2)
	if idx == -1:
		return ""
	if idx >= 0:
		var r: String = _apply(idx, s, depth)
		if r != "":
			return r
	for i in _tpl.size():
		var r2: String = _apply(i, s, depth)
		if r2 != "":
			if _shape.size() > 2000:
				_shape.clear()
			_shape[shape] = i
			return r2
	_shape[shape] = -1
	return ""

func _apply(i: int, s: String, depth: int) -> String:
	var t: Array = _tpl[i]
	var m: RegExMatch = (t[0] as RegEx).search(s)
	if m == null:
		return ""
	var en: String = t[1]
	var types: Array = t[2]
	var out := ""
	var last := 0
	var g := 1
	for sm in _spec.search_all(en):
		out += en.substr(last, sm.get_start() - last)
		var sp := sm.get_string()
		if sp == "%%":
			out += "%"
		elif g <= types.size():
			var v := m.get_string(g)
			out += _tr(v, depth + 1) if types[g - 1] == "s" else _decimals(v)
			g += 1
		last = sm.get_end()
	out += en.substr(last)
	return out

func _decimals(s: String) -> String:
	return _dec.sub(s, "$1.$2", true) if s.contains(",") else s

static func _ordinal(n: int) -> String:
	var suf := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suf = "st"
			2: suf = "nd"
			3: suf = "rd"
	return str(n) + suf
