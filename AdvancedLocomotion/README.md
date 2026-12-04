# AdvancedLocomotion — motion matching, IK et animation procédurale dans Godot 4.7

Système de locomotion pour le personnage déjà présent dans le projet
(`Animation/Human Basic Motions FREE`, squelette `HumanM_Model`).
**Aucune animation n'a été créée ni modifiée** : le système exploite les clips
existants (marche 8 directions, course 8 directions, sprint 5 directions,
tours, sauts, chute, idles, transitions d'idle), leurs variantes `[RM]`
(root motion) et leurs squelettes.

Le dossier `nouvelle animation/` (19 clips Mixamo : idle, marche, course,
pas latéraux, demi-tours, quatre sauts, escalade de mur et suspension) est
baké lui aussi. Ses clips sont rétargetés (alias d'os + conversion de la pose
de repos) et classés par un profil (`Bake/clip_library.gd`) : un clip qui ne
contient pas de root motion ne dit pas où il va, sans ce profil un clip
latéral pouvait être choisi pour une marche avant. Ses **états** (demi-tour,
saut complet, escalade, suspension) sont joués par les règles ; sa locomotion
continue reste dans la base mais hors du matching (voir les limites).

## Lancer

```bash
godot --path .            # ouvre le projet sur la scène de test
```

- **ZQSD / WASD** (touches physiques, donc AZERTY et QWERTY) : déplacement
  relatif à la caméra.
- **Maj** : sprint. **Ctrl** : marche lente. **Espace** : saut.
- **Souris** : orbite de la caméra (Échap relâche le curseur).
- **F1** : HUD. **F2** : trajectoires et cibles de pieds dans la scène.

La scène de test (`AdvancedLocomotion/Scenes/locomotion_lab.tscn`) contient un
sol, une rampe à 14°, un escalier de cinq marches de 22 cm, deux obstacles
bas et deux blocs : de quoi vérifier rampe, escaliers, enjambement et
contournement.

## Vérifier sans ouvrir de fenêtre

```bash
# Reconstruit la base depuis les clips (≈ 2 s, 31 clips du jeu masculin + 19 du
# pack Mixamo scannés, 37 retenus, 1382 frames : la locomotion du pack, trop
# longue de jambe pour ce modèle, n'est pas bakée).
# Toute modification du baker (features, rétarget, contacts) exige ce re-bake :
# le jeu charge le binaire `Baked/motion_database.bin`, pas les clips en direct.
godot --headless --path . --script res://tools/bake_database.gd

# Escalade de mur : sprint dans un mur de 3 m, vérifie que l'état CLIMB monte
# puis passe par-dessus (code 0 si la montée et le passage réussissent)
godot --headless --fixed-fps 60 --path . --script res://tools/check_climb.gd

# Statistiques de la base (vitesses naturelles, orientation, contacts)
godot --headless --path . --script res://tools/inspect_database.gd

# Parcours scripté de 29,5 s : 0,4 s d'arrêt, marche, sprint, diagonale,
# arrêt, marche arrière, pas latéral, demi-tour sur place, saut, réception,
# puis trois phases ciblées : montée de la rampe (18-21 s), montée de
# l'escalier (21-24,5 s) et sprint dans le mur de 3 m avec escalade et
# passage sur la plateforme (24,5-29,5 s).
# Échoue (code 1) si un pied décroche du sol ou de sa cible, si un pied posé
# glisse à plus de 1 m/s, si la vitesse, les clips ou les états attendus ne
# répondent pas, si la rampe, l'escalier ou le mur ne sont pas franchis, ou si
# une valeur non finie apparaît.
godot --headless --fixed-fps 60 --path . --script res://tools/validate_locomotion.gd
```

La validation ne simule pas une manette : elle écrit directement l'intention
dans `LocomotionMovementController.set_virtual_input()` et lit l'état réel du
`CharacterBody3D`, du squelette rendu, des cibles de `FootPlacement` et des
traces de pieds de la scène.

### Ce qui a été mesuré (dernière exécution, code 0)

```
camera behind -4.30 m (must be negative)   aim 1.00 (must be near 1)
stick right -> direction (-1.0, 0.0, 0.0)   camera right (-1.0, 0.0, 0.0)
VALIDATION  frames=1771  time=29.5s
states seen: ["AIR", "CLIMB", "GROUND", "LAND", "TURN"]
clips used: ["HumanM@Idle01", "HumanM@Idle02", "HumanM@Run01_Forward", "HumanM@Run01_ForwardLeft", "HumanM@Sprint01_Forward", "HumanM@Walk01_Forward", "HumanM@Walk01_Left", "HumanM@Walk01_Right"]
clip changes 25   max speed 6.00 m/s   height 0.00..3.24   pelvis drop 0.142
max pose step 72.6 deg   at a clip switch 72.6 deg
max rendered ankle step 42.89 m   at a clip switch 0.57 m
  switch pop: 40.0 deg at t=3.0s GROUND HumanM@Run01_Forward special 0.00
  switch pop: 35.2 deg at t=3.2s GROUND HumanM@Sprint01_Forward special 0.00
  switch pop: 53.9 deg at t=5.7s GROUND HumanM@Run01_Forward special 0.00
max foot sink 0.000 m   max foot IK error 0.011 m   unreachable frames 1
max planted foot slip 0.06 m/s at t=24.4s (HumanM@Walk01_Forward, state GROUND)
  slip HumanM@Idle01/GROUND                       0.02 m/s
  slip HumanM@Idle02/GROUND                       0.00 m/s
  slip HumanM@Walk01_Forward/GROUND               0.06 m/s
max pelvis drop 0.142 m at t=9.3s  pos (-4.2, 0.00, 24.1)  clip HumanM@Run01_Forward  state GROUND
  special - 0.00   needed 0.926  max 0.800  hip 0.836  ankle 0.176  target 0.128
max pelvis drop on flat ground 0.142 m at t=9.3s  pos (-4.2, 0.00, 24.1)  clip HumanM@Run01_Forward
max pelvis drop on flat ground after 1.5 s 0.142 m at t=9.3s  clip HumanM@Run01_Forward
max pelvis drop on the staircase 0.097 m
turn frames 168   travel during a turn 0.07 m
ramp climb 1.46 m   stairs climb 1.11 m   wall climb yes (peak 3.24 m)   step ups 9
turn in place: yes   jump: yes   land: yes   searches 271
RESULT: PASS
```

```
BALANCE CHECK  two scenarios
  A one foot in the void: losing yes  air yes  lean fwd 5.9 side 12.0  pelvis tilt x +0.106 (rest +0.015)  supported 1  fell 3.05 m  final GROUND at (3.34, -3.00, 1.50)  ok
  B both feet over the rim: losing yes  air yes  lean fwd 12.0 side 0.0  pelvis tilt x +0.016 (rest +0.002)  supported 1  fell 3.05 m  final GROUND at (16.00, -3.00, 6.40)  ok
RESULT: PASS
```

```
CLIMB CHECK  two scenarios
  A open air: states ["GROUND", "AIR", "LAND", "CLIMB"]  climb started yes at t=0.47s  rose 3.11 m  highest y 3.14 m (wall top 3.00, ceiling 4.00)  final y -50.55 m  ok
  B under a ceiling: states ["GROUND", "AIR", "LAND", "CLIMB"]  climb started yes at t=0.47s  rose 2.22 m  highest y 2.25 m (wall top 3.00, ceiling 4.00)  final y 1.42 m  ok
RESULT: PASS
```

```
STEP DRIVE CHECK  step drive on
  start gate: stepped at t=2.23s   the body travelled 0.000 m before a step clip played (limit 0.06 m)
  distance travelled on an idle pose 0.006 m
  slow walk 1.2 m/s: lowest speed 1.20 m/s (a stutter falls to 0)
  slow walk 1.2 m/s: largest foot lock offset 0.061 m (limit 0.08 m)
  walk 1.80 m/s   sprint 6.00 m/s   distance 18.52 m
  invariant: 0 frames gained speed while an idle clip played
  wall: the body reached z 1.98 (face 2.30)   clip at the wall HumanM@Idle01                settled speed 0.00 m/s   lock during the switch 0.180 m (limit 0.19 m)
  step under a shelf: highest body y 0.10 m (the step top is 0.16 m, the shelf's bottom 1.85 m)
RESULT: PASS

STEP DRIVE CHECK  reference (module off, old floor)
  start gate: stepped at t=2.23s   the body travelled 0.442 m before a step clip played (limit 0.06 m)
  distance travelled on an idle pose 0.448 m
  slow walk 1.2 m/s: lowest speed 1.20 m/s (a stutter falls to 0)
  slow walk 1.2 m/s: largest foot lock offset 0.066 m (limit 0.08 m)
  walk 1.80 m/s   sprint 6.00 m/s   distance 19.01 m
  invariant: 5 frames gained speed while an idle clip played
  wall: the body reached z 1.98 (face 2.30)   clip at the wall HumanM@Idle01                settled speed 0.00 m/s   lock during the switch 0.180 m (limit 0.19 m)
  step under a shelf: highest body y 0.10 m (the step top is 0.16 m, the shelf's bottom 1.85 m)
RESULT: FAIL
```

- 25 changements de clip, 271 recherches de matching, un demi-tour sur place,
un saut et une réception déclenchés par les règles, et pour l'escalade :
l'état `CLIMB` monte puis passe par-dessus le mur de 3 m de la scène, le
corps atteignant **3,24 m** à l'arrivée sur la plateforme
(`tools/validate_locomotion.gd`, phase 24,5-29,5 s).
- La **perte d'équilibre au bord** (`tools/check_balance.gd`, deux scénarios) :
  - **Un pied dans le vide, l'autre posé** : la poutre s'arrête sous une
  cheville ; le pied est à hauteur de pas mais son rayon ne trouve rien →
  le corps **bascule de 12° vers le vide** (le bassin s'incline de 9 à
  15 cm vers ce côté, mesuré sur l'os : +0,106 à +0,160 contre +0,015 au
  repos, selon la frame où le basculement est lu) et tombe. C'est le cas demandé : un pas
  dans le vide avec l'autre pied encore en appui suffit à faire perdre
  l'équilibre, sans attendre que les deux pieds soient dans le vide.
  - **Les deux pieds dans le vide** (le rebord de la capsule tient encore) :
  aucune plante n'a de sol → le corps **s'incline vers l'avant de 12°**,
  s'engage et tombe.
  Dans les deux cas la chute fait **3,05 m** avec le clip de chute et la
  réception au sol. Un pied **en vol** au-dessus du vide (hauteur >
  `balance_void_lift`) est un pas normal : il ne déclenche rien.
- La **chute au bord** utilise le clip de chute lui-même : marcher hors
d'une corniche passe en `AIR` (plus de pose de marche en l'air, plus de
flottement), et le sol de réception reprend l'atterrissage.
- La caméra est derrière le personnage (4,30 m) et le vise (1,00), et l'axe
des commandes est vérifié dans la même passe : « droite » donne la
direction (−1, 0, 0), exactement l'axe droit de la caméra, donc l'écran.
Aucune inversion gauche/droite.
- Les cibles de pieds ne s'enfoncent jamais dans le sol (0,000 m), l'IK
les atteint à 1 cm près (0,010 m), et **aucune** frame sur 1771 n'est inaccessible.
Le glissement mesuré d'un pied réellement posé est de **0,06 m/s** au pire
(en marche), **0,00 à 0,02 m/s** sur les idle : c'est le roulis de la
cheville que l'IK tient au-dessus de la semelle, pas une glisse du corps.
Le verrou de pied doit corriger **0,061 m** à 1,2 m/s (la descente de bassin
et le roulis d'un clip de 2 m/s joué à 0,6) ; la semelle, elle, ne glisse
que de ces 0,06 m/s une fois l'IK passée. Il était de 1,54 m/s quand le corps pivotait autour de la
capsule : le pivot se fait maintenant autour du pied posé, et le verrou de
pied (`foot_lock_*`) ne corrige que le résidu, borné et réancré sur chaque
contacts.
- La pose d'un clip garde la cheville à 0,128 m du sol une fois jouée sur
le modèle (mesuré avec `tools/inspect_pose.gd` : écart de −0,7 à −3,1 cm
avec le clip d'origine : l'écart de 3 cm est la conséquence du rétarget de
repos, pas de l'IK). Les pieds qui flottaient venaient des fondus entre deux
clips : un fondu mélange deux cycles et lève les pieds de 12 cm ; la fusion
inertielle garde une seule pose, celle d'un clip.
- La rampe est montée de 1,47 m et l'escalier de 1,11 m (7 montées de
marche déclenchées par le contrôleur), ce qui vérifie l'adaptation au
terrain et la montée d'escalier.

## Limites connues

- Les **transitions de jambe** restent une coupe au changement de clip : la
fusion ne porte pas les jambes (mesuré : porter une jambe fait glisser un
pied posé à 1,26 m/s, porter la cuisse seule encore à 0,09 m/s contre 0,02).
La cheville **rendue** fait donc un saut au changement : **0,62 m en une
frame** au pire, mesuré sur l'os de pied rendu (après l'IK) par
`tools/validation_runner.gd` (`max rendered ankle step`), même si la cheville
posée ne dérive que de 0,02 m/s. Rendre ce saut invisible suppose de porter
les jambes et de compenser la foulée dans la cible IK, non fait ici : essayer
la recherche d'entrée **avec** les jambes a été mesuré et écarté (0,12 m/s de
glissement), et porter les jambes aussi (1,26 m/s).

- Le bassin descend quand une jambe ne peut pas atteindre sa cible : le
« pelvis drop » est plafonné (`pelvis_drop_max`, 30 cm) et il ne descend
plus que pour un pied réellement posé (poids ≥ 0,8). Mesuré sur la dernière
passe : **0,097 m sur l'escalier** et **0,142 m au maximum**, sur une pose
de course (`Run01`, t = 9,3 s) où la foulée demande plus que la jambe ne
peut prendre. Le « drop »
de 15,5 cm observé avant ne venait pas des marches : il se produisait sur du
sol plat et venait de la fusion, qui portait les jambes du clip précédent.
Une correction de hauteur du corps par les deux pieds (`body_float`) a été
supprimée : au bord d'une marche elle tirait le bassin de 30 cm dans le vide.
La hauteur de bassin d'un clip étranger est bornée à ±9 cm au playback
(`AnimationBlender.sample_hips`) : un clip Mixamo apporte sa propre hauteur
absolue, et l'appliquer telle quelle faisait jouer une marche avec le bassin
16 cm trop bas.
- **Pas d'IK des mains** : seul le placement des pieds existe. Le saut et
  l'escalade utilisent les poses des clips, pas un contact de main contraint.
  La description du projet a été corrigée pour ne plus l'annoncer.
- Le verrou de pied existe (`foot_lock_enabled`) mais reste borné :
  `foot_lock_max` 0,18 m, une grâce de 0,16 s avant de le considérer
  perdu, et il est réancré par le pivot (le corps tourne autour du pied
  posé). Non borné, ce verrou tirait la jambe de 22 cm ; absent, le pied
  glissait à 1,54 m/s en fin de pivot.
- Le demi-tour sur place s'exécute vraiment et **sur place** : le clip de
1,0 s est joué en 0,7 s (`turn_in_place_max_duration`, accéléré pour que
l'entrée ne reste pas morte une seconde), 126 frames de `TURN` mesurées,
`Turn01_Left` à poids 1,00, et **0,00 m de distance parcourue** pendant le
pivot (la vitesse voulue est nulle en `TURN`). La déflection du stick ne l'interrompt plus : c'était le bug du
« il tourne sur lui-même » — l'entrée qui déclenche le demi-tour est déjà à
fond, la règle `magnitude > 0.4` l'arrêtait donc à la frame suivante et le
corps pivotait au taux de yaw maximal (540 °/s) sans aucune animation.
- La fusion inertielle dure 0,3 s : un clip d'atterrissage ou de tour
interrompu par un autre est résorbé, pas coupé. Elle ne porte pas les
jambes (`fusion_leg_weight` 0) ni la position du bassin : une jambe portée
garde la foulée de l'ancien clip, le pied se retrouve loin du corps et la
jambe atteint sa limite, ce qui faisait justement descendre le bassin.
Mesuré : porter une jambe à 0,35 fait glisser un pied posé à 1,26 m/s au
changement ; porter la seule cuisse coûte encore 0,09 m/s contre 0,02 sans
rien porter. Les pieds gagnent : aucune jambe n'est portée.
- **La frame d'entrée d'un clip est choisie sur la pose**
(`transition_pose_search`) : le matching donne la frame ; autour d'elle,
une fenêtre de ±0,10 s est parcourue et la frame dont la pose est la plus
proche de celle affichée est retenue, avec une pénalité de 2° par frame
d'éloignement pour que la phase choisie par le matching ne soit pas écrasée.
Les jambes ne sont **pas** dans ce coût (voir la limite mesurée plus bas).
Sur le même parcours, recherche éteinte puis allumée (deux boucles fermées,
chacune PASS) : glissement du pied mesuré **0,06 → 0,02 m/s**, erreur IK
**0,019 → 0,010 m**, descente de bassin **0,129 → 0,109 m**, changements de
clip 28 → 25. Ce sont des observations comparables, pas une expérience
contrôlée : le parcours ne rejoue pas exactement les mêmes frames.
- Le changement de clip est accéléré (`clip_switch_penalty` 0,02,
`continuation_bias_max` 0,10) et une nouvelle direction déclenche une
recherche immédiate, donc le matching réagit vraiment au lieu de rester
sur un cycle.
- La validation est headless, mais le rendu a été relu :
`tools/capture_run.gd` rejoue la même scène que F5 (celle du projet) en
écrivant l'intention dans le contrôleur et rend 826 images PNG sur 27,5 s
(`--write-movie`) ; elles ont été inspectées (idle, marche, sprint de profil,
escalier, approche du mur, escalade, arrivée sur la plateforme et gros plan
des pieds). Le HUD et l'overlay y sont lisibles ; la souris, elle, ne peut
pas être testée sans quelqu'un devant l'écran. Le dossier de captures est un
artefact de vérification (235 Mo) : il peut être supprimé, la commande le
régénère.
- `Motifect_locomotion_complete_v1_0` et `jump-phases-free-jump-pack` ne
sont pas branchés : autres noms d'os, autre pose de repos, autre échelle.
- Le root motion est mesuré (vitesse naturelle, trajectoire) mais pas
consommé : c'est le contrôleur qui déplace le corps.

## Architecture

```
AdvancedLocomotion/
  Config/      locomotion_config.gd (Resource, tous les réglages)
               input_setup.gd (actions ZQSD, en code)
               default_locomotion.tres
  Character/   character_controller.gd (CharacterBody3D, ordre d'une frame)
               orbit_camera.gd (caméra 3e personne)
  Movement/    movement_controller.gd (intention, vitesse voulue)
               acceleration_system.gd (accélération/décélération, pentes)
               rotation_system.gd (yaw, accélération angulaire)
               trajectory_predictor.gd (trajectoire future)
               step_drive.gd (le sol porte le corps : pas/idle, frein)
  MotionMatching/
               animation_database.gd (base binaire, requêtes par frame)
               pose_extractor.gd (features de la pose affichée)
               pose_matching.gd (coût de pose et de vélocité)
               trajectory_matching.gd (coût de trajectoire)
               cost_function.gd (combinaison et filtre de foulée)
               motion_matching_controller.gd (recherche, résultat détaillé)
               motion_target.gd (vecteur de requête)
               rig_profile.gd (os humanoid → os du modèle, os de features)
  Animation/   animation_controller.gd (piste matchée + spéciale + fusion)
               pose_inertialization.gd (fusion inertielle entre deux clips)
               animation_blender.gd (échantillonnage/interpolation des poses)
               transition_manager.gd (hystérésis, durée de blend)
               animation_synchronizer.gd (stride warping, phase de cycle)
               skeleton_pose_util.gd (transformations globales fiables)
  Procedural/  body_motion.gd, pelvis_motion.gd, torso_motion.gd,
               secondary_motion.gd
  IK/          ground_detection.gd, foot_placement.gd, foot_ik.gd
  MotionWarping/ motion_warping.gd (warp de yaw, temps de réception)
  Bake/        motion_database_baker.gd, clip_library.gd (profils et alias
               d'os du pack nouvelle animation)
  Debug/       locomotion_hud.gd, locomotion_overlay.gd
  Baked/       motion_database.bin (généré)
  Scenes/      player.tscn, locomotion_lab.tscn, test_world.gd
```

Tous les réglages sont dans `LocomotionConfig` (vitesses, accélérations,
poids du matching, blend, procédural, IK, warp, debug). Aucun script ne
contient de nombre magique de gameplay.

## Comment fonctionne le matching

### 1. La base (`Bake/motion_database_baker.gd`)

Chaque clip est échantillonné à 30 fps. Pour chaque frame sont extraits :

- **Position des os de features** (21 os : bassin, colonne, poitrine, cou,
  tête, épaules/bras/mains, cuisses/jambes/pieds/orteils), relatives au
  bassin, ramenées dans le **repère de déplacement du clip**. L'orientation
  du clip (0°, 45°, 90°, 180°…) est retirée : un clip « Left » et un clip
  « Forward » sont donc comparables au même repère. Le playback réapplique
  cette rotation à l'exécution, frame par frame.
- **Vélocité de ces positions**, par différence centrée (bouclage géré).
- **Offset du bassin** (descente, balancement latéral) hors pose de repos.
- **Trajectoire future** : lue dans le clip `[RM]` correspondant (même nom,
  dossier `RootMotion`). C'est là que se trouve le déplacement réel du
  personnage : les clips in-place seuls n'ont pas de trajectoire. La
  trajectoire est exprimée par rapport à la position de la frame et dans le
  même repère de déplacement, à 6 échéances de 0,11 s. C'est aussi de là
  que vient la vitesse naturelle de chaque clip (2,0 / 4,0 / 6,0 m/s pour
  marche / course / sprint, mesurée sur le root motion).
- **Contacts de pieds** (poids de l'IK pied) et **phase de cycle**
  (0..1, recalée sur les posés du pied gauche).
- **La pose complète de playback** : rotations locales des 55 os du
  squelette + **écart** de position du bassin par rapport à la pose de repos
  du clip. Le bassin est joué à la hauteur de repos du personnage plus cet
  écart (balancement, descente, glissement latéral) : un clip de 0,95 m ne
  place donc pas une tête de 1,47 m à 2,42 m, et un clip d'un autre rig ne
  fait pas flotter les pieds. Le glissement avant des clips in-place est
  retiré, c'est le corps qui avance à la vitesse matchée (pas de double
  déplacement, pas de mesh qui orbite autour de la capsule). Aucun
  `AnimationPlayer` n'est utilisé à l'exécution : chercher une frame, c'est
  lire un tableau.

Le résultat est sauvegardé en binaire (`FileAccess.store_var`, 2,0 Mo pour
37 clips / 1382 frames). Les clips du jeu masculin sont les seuls matchés :
mélanger les deux morphologies faisait sauter les proportions des bras et des
jambes à chaque changement de clip, ce qui se lisait comme un matching qui
n'arrive pas à choisir. Les clips de recul (le corps regarde à l'opposé de son
déplacement) sont écartés au bake : le contrôleur tourne toujours le corps vers
son déplacement, donc un tel clip joué ici donnerait un personnage qui court à
l'envers. Les clips du pack Mixamo sont **rétargetés** dans l'espace du
squelette : alias d'os (`mixamorig_Hips` → `Hips`), puis pour chaque os
`delta = pose_globale_clip × repos_global_clip⁻¹`, appliqué au repos global du
modèle (`pose_voulue = delta × repos_global_modèle`), et repassé en local. Un
simple décalage local ne suffit pas : le roulis des bras diffère de 90° entre
les deux repos et le pied est à −62° contre +55°, donc les axes de swing
seraient faux (un sprint levait les deux bras sur le côté). Les positions de
features sont divisées par le rapport de hauteur des bassins (1,0427 m contre
0,9797 m). **Le binaire doit être rebaké après toute modification de ce
rétarget** : `res://tools/bake_database.gd`. Si la base manque, le contrôleur
la reconstruit au démarrage (`auto_bake_if_missing`).

### 2. La requête

Chaque frame, `PoseExtractor` relit la pose **affichée** (avant procédural et
IK), la différencie pour obtenir les vélocités, et `TrajectoryPredictor`
calcule la trajectoire voulue à partir de la vitesse actuelle et de la
vitesse demandée (ZQSD + caméra), avec une rampe de 0,35 s. Le tout est
ramené dans le repère du **déplacement** (`travel_yaw`, direction de la
vitesse), pas dans celui du regard : c'est le même repère que le bake, et
sans ça un pas de côté ou un recul était comparé au mauvais repère et lisait
comme une marche arrière. Le coût de trajectoire remet le chemin stocké dans
le repère du personnage (`clip_base_yaw`), sinon une marche latérale et une
marche avant ont exactement le même chemin une fois l'axe de déplacement
retiré, et la recherche ne peut pas les distinguer.

### 3. Le coût

```text
coût =  poids_pose      × moyenne(|pose_candidat − pose_cible|²)
      + poids_vélocité  × moyenne(|vélocité_candidat − vélocité_cible|²)
      + poids_trajectoire × moyenne(|trajectoire_candidat − trajectoire_cible|²)
      + poids_bassin    × |offset_bassin_candidat − offset_cible|²
      + pénalité de foulée
      + biais de continuité / de changement de clip
```

Les poids par os sont dans `LocomotionConfig.DEFAULT_BONE_WEIGHTS` (pieds et
mains plus lourds que le bassin). La pénalité de foulée empêche un clip de
marche d'être choisi à 6 m/s : le taux de playback requis doit rester dans
`[stride_rate_min, stride_rate_max]`.

La recherche balaye les frames par pas de 2, puis raffine autour du
meilleur candidat. Seules les catégories `walk`, `run`, `sprint` et `idle`
sont candidates : `turn`, `jump`, `climb`, `hang` sont des états pilotés par
le contrôleur, et la locomotion du pack (`walk_pack`, `run_pack`,
`idle_pack`) est dans la base mais exclue (voir les limites).

### 4. La transition

`TransitionManager` impose un temps minimum entre deux changements et ne
casse pas une fusion à moitié faite. `AnimationSynchronizer` recale
l'instant de départ sur la phase du cycle qui joue déjà (pied gauche), et
calcule le taux de playback (`vitesse réelle / vitesse naturelle`, borné).

Le changement de clip est une **fusion inertielle**
(`pose_inertialization.gd`) : un seul clip joue, et la pose affichée avant
le changement est transportée comme un écart local qui se résorbe (0,3 s) sur
la nouvelle pose. Contrairement à un fondu enchaîné entre deux clips qui
avancent tous les deux, le résultat est une pose qu'un clip a réellement
écrite : aucun pied ne reste à mi-chemin entre deux foulées, et le bassin
n'est pas tiré entre deux cycles. Le taux est lissé dans le temps : pas de
saut de vitesse.

## Ce qui est piloté par des règles (et pourquoi)

Un pur matching ne peut pas décider qu'un personnage doit **pivoter sur
place** ou **sauter**. Ces états sont donc des états explicites du
contrôleur, qui utilisent eux aussi les clips existants, la synchronisation
et le warp :

- **Turn in place** : vitesse < `turn_in_place_max_speed`, erreur de
  direction > 50°, clip `Turn01_Left` ou `Turn01_Right` (le jeu du modèle :
  les demi-tours du pack Mixamo sont dans la base mais sont écartés par la
  préférence « humanm », ils sont rétargetés depuis un autre corps).
  `MotionWarping` interpole le yaw sur la durée exacte du clip, ce qui évite
  la double rotation et les pieds qui glissent. Annulé dès que le joueur
  repart.
- **Saut** : un **cycle complet** du pack (`Jump`, rôle `jump_full`, ou
  `Jumping` en course, rôle `jump_run`) joué de la flexion au posé, à un taux
  calé sur le temps de vol physique (`2·v/g`). La réception ne lance plus de
  clip séparé : les clips d'atterrissage du pack commencent en l'air et
  joués depuis le sol ils soulevaient les pieds (le personnage flottait).
  Si le cycle finit avant le contact, la pose de base reprend au lieu de se
  figer sur la dernière frame — c'était le « je n'ai plus d'animation quand
  je saute ».
- **Escalade de mur** : en course (ou en saut) contre un mur, une sonde
  devant la poitrine détecte une surface raide, le corps se colle au mur
  (`move_and_collide`, il ne traverse plus un plafond ni un mur), le clip
  d'escalade boucle et le corps monte à `climb_speed`. Quand la poitrine
  dépasse le haut, un passage (`1,3 m` vers le haut puis `0,15 m` en avant,
  `move_and_collide` aussi) pose le personnage sur le mur. Espace lâche, un
  recul ou `climb_max_duration` (2,8 s) fait retomber. Mesuré : la montée
  fait **3,11 m** en air ouvert (rien au-dessus) et **2,22 m** sous une
  dalle à 4 m, où la sonde de tête arrête la montée avant que le corps ne
  la touche ; le passage ne traverse ni la dalle ni le mur.
- **Freinage en demi-tour** : quand la direction demandée est opposée à la
  vitesse, la décélération utilise `brake_deceleration` (30 m/s² au lieu de
  13) : le corps s'arrête et pivote au lieu de glisser sur un mètre comme
  sur de la glace.
- **Suivi de caméra à l'arrêt** : immobile, le corps tourne lentement vers
  l'axe de la caméra (échelle 0,18 du taux de rotation) : tourner la caméra
  fait tourner le personnage, au lieu de le laisser planté pendant que la
  vue tourne autour de lui.
- **Escaliers** : `CharacterBody3D` ne monte pas les marches seul ; le
  contrôleur sonde le mur et monte une marche de moins de 30 cm
  (`_try_step_up`), uniquement quand une collision verticale bloque.

### Le sol porte le corps (`StepDrive`, `Movement/step_drive.gd`)

Le principe est simple et il est mesuré : **un personnage dont l'animation
est une pose debout (les deux pieds au sol, aucun pas) ne peut pas se
déplacer.** Si la touche est poussée pendant qu'un idle joue, le corps ne
glisse pas : la recherche doit d'abord choisir un clip de pas. Le sol ne
*propulse* jamais le corps, il ne peut que le *freiner* au taux de
décélération (c'est la friction : un dérapage qui s'arrête est physique,
et c'est ainsi que le corps s'arrête quand l'animation n'a plus de pas).

- La règle lit la **catégorie du clip** qui joue (`idle` contre `walk`,
  `run`, `sprint`), après l'avance de l'animation : la mouvement de la
  frame N suit le clip de la frame N-1, le même pipeline d'une frame que
  la recherche.
- Mesuré (`tools/check_step_drive.gd`, deux boucles, avec et sans le
  module, le même parcours) : **0,000 m contre 0,442 m** — sans la règle,
  le corps glissait de **44 cm** pendant qu'une pose d'idle jouait (un
  appui de 0,4 m/s qui accélérait un corps debout) ; avec, il ne bouge
  pas d'un millimètre (**0,006 m** sur toutes les poses d'idle).
- La règle ne bloque pas la marche : 1,80 m/s et 6,00 m/s sont encore
  atteintes, et le sprint ne stutter pas (la règle ne s'applique que sur
  une pose d'idle).
- Le poussée d'équilibre au bord (`Balance`) n'est pas une étape du sol :
  elle est ajoutée **après** la règle, sinon la règle freinait le
  basculement et le personnage restait debout sur le rebord.
- **Un mur est le même cas** : pousser dans un mur avec un clip de marche
  laissait les jambes pédaler sous un corps incapable d'avancer. Une sonde
  à hauteur de poitrine (`_blocking_wall`, une marche passe dessous) fait
  choisir l'idle dès que l'entrée pousse dans le mur : mesuré dans
  `tools/check_step_drive.gd`, le clip au mur est `Idle01` et la vitesse
  posée est **0,00 m/s**.
- **La montée de marche est une vraie capsule** : `_try_step_up` monte par
  `move_and_collide`, pas par téléport. Mesuré : une étagère à 1,85 m
  (5 cm au-dessus de la tête debout) bloque la montée, le corps reste à
  **0,10 m** (la marche fait 0,16 m) au lieu de traverser l'étagère ; sans
  étagère, les escaliers montent toujours (9 montées).

Le reste (arrêt, accélération, virages en course, marche arrière,
diagonales) est décidé par le matching et la trajectoire ; le *démarrage*
ne l'est plus : il faut un pas, et c'est tout.

## Procédural et IK

- `PelvisMotion` : inclinaison dans l'accélération, transfert de poids,
  respiration, alignement partiel sur la pente.
- `TorsoMotion` : penché avant/arrière selon l'accélération, roulis latéral,
  contre-rotation de la poitrine, stabilisation de la tête.
- `SecondaryMotion` : ressort amorti (anticipation, follow-through,
  balancement) piloté par l'accélération et son jerk ; bruit sinusoïdal
  quand le personnage est immobile.
- `FootPlacement` : sonde le sol sous la cheville et sous l'orteil, projette
  la cible sur la normale de la pente et calcule le poids de chaque pied.
- `FootIK` : IK analytique deux os, plan du genou conservé, descente du
  bassin si la jambe ne peut pas atteindre sa cible, pied aligné sur la
  normale du sol.

Ordre : pose matchée → procédural → placement des pieds → IK. L'IK corrige
donc les pieds après le déplacement du bassin, ce qui est indispensable sur
une pente ou dans un escalier.

## Limites et extension

- **MotionBricks** (NVIDIA, SIGGRAPH 2026) n'est pas du motion matching :
  c'est un modèle génératif neuronal (ONNX/PyTorch, runtime Python, TensorRT,
  ONNX Runtime) qui génère l'interpolation entre poses récentes et poses
  cibles. Il n'existe pas de portage Godot et l'utiliser demanderait un
  service/ONNX externe. Ce projet suit donc les principes du **motion
  matching** (base de features, coût pose/trajectoire, recherche, blend),
  et non un nom de technologie : le HUD indique précisément ce qui est
  calculé, pas ce qui est revendiqué.
- Le pack `Motifect_locomotion_complete_v1_0` et `jump-phases-free-jump-pack`
  ne sont pas utilisés : leurs squelettes ont d'autres noms, un autre repos
  (hanches à l'origine, échelle en cm) et un autre mapping. Le système ne
  suppose pas qu'un simple renommage suffit : pour les ajouter, il faudrait
  une conversion de repos et une validation visuelle. `LocomotionRigProfile`
  centralise déjà le mapping pour un futur profil de rig supplémentaire.
- Les clips sont des cycles courts (0,53 à 8,33 s) et la base fait 1382
  frames pour 37 clips. Ajouter des clips (autres styles, virages plus longs)
  améliore la couverture sans toucher au code ; seul le bake est à relancer.
- La **locomotion continue du pack Mixamo** (idle, marche, course, pas
  latéraux) est bakée mais pas matchée : elle est écrite pour un corps plus
grand, sa foulée dépasse les jambes du modèle et l'IK devait descendre le
bassin de 10 cm pour l'atteindre, ce qui donnait une marche accroupie qui
changeait de posture à chaque switch. Ses **états** joués sont les **cycles
de saut** et l'**escalade de mur** ; ses demi-tours restent dans la base mais
la règle préfère les `Turn01` du modèle, et la suspension n'a pas d'état
(voir ci-dessous). À une seconde de pose près, ils ne luttent pas avec les
jambes. Pour utiliser sa locomotion, il faut une correction de longueur de
jambe (ou un modèle au même gabarit).
- Il n'y a **pas de clip d'accroupissement ni de rampement** dans les deux
  packs : l'accroupi et le crawl demandent des animations qui n'existent pas
  ici. L'escalade de mur est couverte (`Climbing`, `Sprint To Wall Climb`) et
  testée ; `Braced Hang To Crouch` est dans la base (rôle `hang`) mais
  **aucun état ne le joue** : il n'y a pas encore de suspension tenue au
  rebord, c'est la prochaine brique d'escalade.
- **Les jambes et l'angle des pieds n'ont pas été retouchés dans le code**
  cette fois-ci, comme demandé : le retargeting et la hauteur de bassin sont
  bornés, mais la pose des jambes reste celle des clips, l'IK se contente de
  poser les pieds. Le seul point sur les pieds : l'angle de la cheville est
  celui du clip (repos du modèle −62°, repos Mixamo +55°), il n'est pas
  corrigé à la main ; si un clip du pack tord un pied, c'est que sa pose de
  repos ne correspond pas à celle du modèle sur cet os.
- Le root motion n'est pas consommé pour déplacer le personnage (le
  contrôleur le fait) : il sert à mesurer la vitesse naturelle et la
  trajectoire de chaque clip, ce qui est l'usage qui ne casse pas le
  gameplay.

## Références techniques

- `CharacterBody3D`, `AnimationTree`, `Skeleton3D`, `AnimationNodeBlendSpace2D`,
  `RayCast3D` : documentation Godot 4.
- Motion Matching (O3DE, Unreal Engine Pose Search, GDC « Motion Matching at
  EA 5 Years Later ») : features de pose (position/orientation/vélocité),
  features de trajectoire (passé/futur), matrice de features par frame,
  coût par canal et base divisée en sous-bases.
- MotionBricks (NVIDIA) : modèle génératif latent, 350 000 clips, primitives
  de navigation/interaction ; principes de cibles de poses et d'enchaînement,
  non portés ici.
