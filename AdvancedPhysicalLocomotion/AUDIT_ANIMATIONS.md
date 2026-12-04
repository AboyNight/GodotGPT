# Audit Obligatoire du Projet Existant — Advanced Physical Locomotion

## Etat d'intégration physique (mise à jour)

- **Scène principale active** : `res://AdvancedPhysicalLocomotion/Scenes/physical_locomotion_lab.tscn`
- **Personnage physique** : `APLPhysicalCharacter` instancie `UAL1_Standard.glb`, fusionne les animations UAL2 disponibles, construit 16 segments rigides et pilote 15 joints avec des couples PD.
- **Équilibre** : centre de masse, appuis des pieds, correction virtuelle du bassin et seuil de chute sont gérés dans le contrôleur actif.
- **Locomotion** : ZQSD, sprint, saut, crouch, récupération, contacts des pieds et réaction aux murs sont reliés à la simulation Jolt.
- **Ancien prototype** : `AdvancedLocomotion/` reste conservé comme système cinématique historique, mais n'est plus la scène principale.
- **Validation** : Godot 4.7 démarre en mode headless sans erreur de scène pour la nouvelle scène principale.
- **Tests physiques vérifiés** :
  - déplacement automatique : `5.655 m`, pic `6.800 m/s`, arrêt contrôlé ;
  - crouch automatique : état `crouch`, `fallen=false`, `ragdoll=false` ;
  - poussée forte automatique : état `fallen=true`, `ragdoll=true` dans la fenêtre de test ;
  - ZQSD et WASD, Ctrl/Crawl, Espace/stand-jump, R/recovery sont reliés aux actions d'entrée.

## 1. Environnement et Structure du Projet

- **Version de Godot** : `4.7.2.stable.official.ed1daf0bf`
- **Moteur physique** (`project.godot`) : `Jolt Physics` (`penetration_slop = 0.002`, `contact_max_allowed_penetration = 0.003`)
- **Dossiers d'animations présents dans `res://Animation/`** (exclusivement ces 2 dossiers, conservés intacts) :
  1. `res://Animation/Universal Animation Library[Standard]/`
     - `UAL1_Standard.glb` (43 animations in-place / sans root motion sur `root`)
     - `UAL1_Standard_RM.glb` (43 animations, dont 8 avec déplacement `root` actif)
  2. `res://Animation/Universal Animation Library 2[Standard]/`
     - `UAL2_Standard.glb` (43 animations in-place / sans root motion sur `root`)
     - `UAL2_Standard_RM.glb` (43 animations, dont 12 avec déplacement `root` actif)
- **État de l'existant** :
  - `res://AdvancedLocomotion/` est un prototype cinématique (`CharacterBody3D`) conçu pour un ancien pack (`Human Basic Motions FREE`) qui n'est plus présent dans `res://Animation/`.
  - `res://world.tscn` référence des scripts absents (`res://scripts/*.gd`).
  - Aucun de ces fichiers ne fournit d'Active Ragdoll ni de simulation biomécanique par couples PD.

---

## 2. Squelette Utilisé (Identique dans UAL1 et UAL2 — 0 os de différence)

- **Noeud** : `Armature/Skeleton3D` + mesh `Mannequin` (`MeshInstance3D`), `65` os.
- **Orientation** : `+Y` haut, `+Z` avant (ex. `Walk` RM avance de `+1.30 m` en `Z`), `+X` gauche du personnage (`thigh_l` à `x = +0.089 m`).
- **Chaînes principales (positions globales en pose de repos `A_TPose`)** :
  - `root` `[00]` : `(0.000, 0.000, 0.000)`
  - `pelvis` `[01]` : `(0.000, 0.917, -0.050)`
  - Colonne & tête : `spine_01` `(0, 1.051, -0.016)` → `spine_02` `(0, 1.174, 0.000)` → `spine_03` `(0, 1.315, -0.005)` → `neck_01` `(0, 1.488, -0.011)` → `Head` `(0, 1.569, 0.005)`
  - Bras gauche (`_l`) / droit (`_r`) : `clavicle_*` → `upperarm_*` (`±0.192, 1.441, -0.065`, L=`0.274 m`) → `lowerarm_*` (`±0.466, 1.441, -0.070`, L=`0.273 m`) → `hand_*` (`±0.739, 1.441, -0.065`) + 5 chaînes de doigts (`index`, `middle`, `pinky`, `ring`, `thumb`, 20 os/main)
  - Jambe gauche (`_l`) / droite (`_r`) : `thigh_*` (`±0.089, 0.932, 0.001`, L=`0.400 m`) → `calf_*` (`±0.089, 0.532, -0.001`, L=`0.430 m`) → `foot_*` (`±0.089, 0.104, -0.036`, L=`0.173 m`) → `ball_*` (`±0.089, 0.015, 0.113`) → `ball_leaf_*`

---

## 3. Inventaire Complet des 86 Animations (43 UAL1 + 43 UAL2)

> Les poses globales ont été échantillonnées à 30 Hz sur les 4 fichiers `.glb`. Pour chaque animation, `RM` indique un déplacement réel de l'os `root` dans la variante `_RM.glb`. Les contacts pieds (`ball_l` / `ball_r` < `0.06 m`) et plages de hauteur `pelvis` / `Head` / `hand_l` / `hand_r` sont mesurés directement sur le squelette.

### 3.1 Dossier 1 : `Universal Animation Library[Standard]` (`UAL1_Standard.glb` & `UAL1_Standard_RM.glb`)

| Animation | Durée (s) | Keys | FPS | Loop | Os animés (Std/RM) | RM (`root` Δ) | Δ Pelvis (Std) | Vitesse approx. | `pelvis` Y [min..max] | Contacts pieds (L / R) | Mains Y [L / R] | Catégorie |
|---|---:|---:|---:|---:|---:|---|---|---|---|---|---|---|
| `A_TPose` | 2.500 | 1 | 0.0 | 0 | 0 / 0 | Non | `(0,0,0)` | 0.00 m/s | `0.92..0.92` | 76/76 / 76/76 | `1.44 / 1.44` | Référence repos |
| `Idle` | 2.500 | 72 | 28.4 | 1 | 17 / 17 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 76/76 / 76/76 | `0.87..0.90 / 0.90..0.92` | Locomotion : Idle |
| `Idle_Talking` | 2.933 | 87 | 29.3 | 1 | 41 / 41 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 89/89 / 89/89 | `1.11..1.25 / 1.12..1.19` | Locomotion : Idle |
| `Idle_Torch` | 1.267 | 37 | 28.4 | 1 | 18 / 18 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 39/39 / 39/39 | `1.29..1.36 / 0.90..0.92` | Locomotion : Idle |
| `Walk` | 1.333 | 41 | 30.0 | 1 | 21 / 22 | **Oui** `(0, 0, +1.30)` | `(0,0,0)` | **0.97 m/s** (+Z) | `0.87..0.92` | 22/41 / 23/41 | `0.88..0.98 / 0.88..0.97` | Locomotion : Marche avant |
| `Walk_Formal` | 1.333 | 41 | 30.0 | 1 | 19 / 20 | **Oui** `(0, 0, +1.30)` | `(0,0,0)` | **0.97 m/s** (+Z) | `0.87..0.91` | 22/41 / 23/41 | `0.90..0.94 / 0.89..0.93` | Locomotion : Marche avant |
| `Jog_Fwd` | 0.933 | 29 | 30.0 | 1 | 19 / 20 | **Oui** `(0, 0, +5.00)` | `(0,0,0)` | **5.36 m/s** (+Z) | `0.70..0.95` | 5/29 / 5/29 | `0.89..1.28 / 0.86..1.26` | Locomotion : Course |
| `Sprint` | 0.667 | 21 | 30.0 | 1 | 19 / 20 | **Oui** `(0, 0, +5.50)` | `(0,0,0)` | **8.25 m/s** (+Z) | `0.80..0.93` | 4/21 / 3/21 | `0.92..1.20 / 0.88..1.18` | Locomotion : Sprint |
| `Crouch_Idle` | 2.933 | 71 | 23.9 | 1 | 44 / 44 | Non | `(0,0,0)` | 0.00 m/s | `0.47..0.48` | 89/89 / 89/89 | `0.41..0.46 / 0.49..0.56` | Sol : Accroupissement |
| `Crouch_Fwd` | 2.000 | 61 | 30.0 | 1 | 17 / 18 | **Oui** `(0, 0, +1.50)` | `(0,0,0)` | **0.75 m/s** (+Z) | `0.47..0.52` | 51/61 / 42/61 | `0.41..0.45 / 0.49..0.58` | Sol : Déplacement accroupi |
| `Jump_Start` | 1.333 | 40 | 29.2 | 0 | 47 / 47 | Non | `(-0.03, +0.35, +0.08)` | 0.27 m/s | `0.52..0.88` | 5/41 / 22/41 | `0.47..1.28 / 0.53..1.52` | Physique : Saut (impulsion) |
| `Jump` | 2.500 | 71 | 28.0 | 1 | 16 / 16 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.87` | 0/76 / 76/76* | `1.22..1.29 / 1.27..1.34` | Physique : Saut / Air |
| `Jump_Land` | 1.267 | 38 | 29.2 | 0 | 49 / 49 | Non | `(+0.03, -0.05, 0)` | 0.05 m/s | `0.43..0.93` | 39/39 / 39/39 | `0.36..1.27 / 0.52..1.35` | Physique : Atterrissage |
| `Roll` | 1.467 | 45 | 30.0 | 0 | 49 / 50 | **Oui** `(0, 0, +4.99)` | `(+0.02, +0.37, +0.10)` | **3.40 m/s** (+Z) | `0.04..1.15` | 25/45 / 23/45 | `0.03..1.32 / 0.34..1.25` | Physique / Sol : Roulade |
| `Push` | 2.667 | 79 | 29.2 | 1 | 19 / 20 | **Oui** `(0, 0, +0.80)` | `(0,0,0)` | **0.30 m/s** (+Z) | `0.68..0.72` | 81/81 / 81/81 | `1.16..1.17 / 1.16..1.17` | Interaction : Poussée |
| `Interact` | 2.000 | 59 | 29.0 | 0 | 19 / 19 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 61/61 / 61/61 | `0.89..1.32 / 0.90..0.93` | Interaction : Main |
| `PickUp_Table` | 0.833 | 26 | 30.0 | 0 | 29 / 29 | Non | `(0,0,0)` | 0.00 m/s | `0.88..0.89` | 26/26 / 26/26 | `0.86..1.19 / 0.92..1.05` | Interaction : Saisie |
| `Fixing_Kneeling` | 5.200 | 156 | 29.8 | 0 | 50 / 50 | Non | `(0,0,0)` | 0.00 m/s | `0.40..0.90` | 157/157 / 138/157 | `0.35..0.90 / 0.31..0.92` | Sol : Agenouillé |
| `Death01` | 2.400 | 58 | 23.7 | 0 | 50 / 51 | **Oui** `(0, 0, -0.65)` | `(+0.01, -0.81, -0.46)` | 0.27 m/s (-Z) | `0.05..0.88` | 26/73 / 26/73 | `0.03..0.93 / 0.01..0.96` | Physique : Chute au sol |
| `Hit_Chest` | 0.333 | 11 | 30.0 | 0 | 45 / 45 | Non | `(0, +0.02, -0.03)` | 0.10 m/s (-Z) | `0.86..0.88` | 11/11 / 11/11 | `0.90..0.98 / 0.87..0.93` | Physique : Choc |
| `Hit_Head` | 0.433 | 14 | 30.0 | 0 | 45 / 45 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 14/14 / 14/14 | `0.89..0.91 / 0.90..0.92` | Physique : Choc |
| `Swim_Fwd` | 1.333 | 41 | 30.0 | 1 | 19 / 20 | **Oui** `(0, 0, +2.90)` | `(0,0,0)` | **2.18 m/s** (+Z) | `-0.08..-0.06` | — (horizontal) | `-0.40..-0.09` | Nage (horizontal) |
| `Swim_Idle` | 3.333 | 90 | 26.7 | 1 | 43 / 43 | Non | `(0,0,0)` | 0.00 m/s | `-0.43..-0.33` | — | `-0.02..0.01 / -0.11..0.08` | Nage |
| `Sitting_Enter` | 1.300 | 40 | 30.0 | 0 | 48 / 48 | Non | `(0, -0.34, -0.24)` | 0.32 m/s | `0.54..0.88` | 40/40 / 40/40 | `0.65..0.89 / 0.64..0.91` | Posture assise |
| `Sitting_Idle` | 1.667 | 41 | 24.0 | 1 | 25 / 25 | Non | `(0,0,0)` | 0.00 m/s | `0.54..0.54` | 51/51 / 51/51 | `0.65 / 0.64` | Posture assise |
| `Sitting_Talking` | 2.933 | 88 | 29.7 | 1 | 39 / 39 | Non | `(0,0,0)` | 0.00 m/s | `0.54..0.54` | 89/89 / 89/89 | `0.83..0.96 / 0.88..0.95` | Posture assise |
| `Sitting_Exit` | 1.033 | 32 | 30.0 | 0 | 48 / 48 | Non | `(0, +0.34, +0.24)` | 0.40 m/s | `0.54..0.88` | 32/32 / 32/32 | `0.64..0.89 / 0.64..0.91` | Posture assise |
| `Driving` | 1.667 | 36 | 21.0 | 1 | 11 / 11 | Non | `(0,0,0)` | 0.00 m/s | `0.54..0.54` | 51/51 / 51/51 | `0.92 / 0.90` | Véhicule |
| `Dance` | 1.000 | 31 | 30.0 | 1 | 19 / 19 | Non | `(0,0,0)` | 0.00 m/s | `0.84..0.91` | 31/31 / 31/31 | `0.96..1.18 / 1.01..1.21` | Émote |
| `Punch_Cross` | 1.000 | 29 | 28.0 | 0 | 18 / 18 | Non | `(0,0,0)` | 0.00 m/s | `0.83..0.85` | 31/31 / 31/31 | `1.36..1.43 / 1.23..1.40` | Combat |
| `Punch_Jab` | 0.867 | 27 | 30.0 | 0 | 16 / 16 | Non | `(0,0,0)` | 0.00 m/s | `0.83..0.83` | 27/27 / 27/27 | `1.34..1.43 / 1.29..1.33` | Combat |
| `Sword_Idle` | 1.667 | 49 | 28.8 | 0 | 30 / 30 | Non | `(0,0,0)` | 0.00 m/s | `0.73..0.76` | 51/51 / 51/51 | `0.85..0.88 / 0.88..0.91` | Combat |
| `Sword_Attack` | 1.533 | 47 | 30.0 | 0 | 21 / 22 | **Oui** `(0, 0, +1.50)` | `(0,0,0)` | 0.98 m/s (+Z) | `0.53..0.80` | 40/47 / 47/47 | `0.85..1.31 / 0.53..1.59` | Combat |
| `Pistol_Idle` | 1.667 | 44 | 25.8 | 1 | 10 / 10 | Non | `(0,0,0)` | 0.00 m/s | `0.88..0.88` | 51/51 / 51/51 | `1.33..1.34 / 1.39..1.40` | Combat (pose arme) |
| `Pistol_Aim_Down` | 0.167 | 1 | 0.0 | 0 | 0 / 0 | Non | `(0,0,0)` | 0.00 m/s | `0.88` | 6/6 / 6/6 | `0.87 / 0.87` | Pose statique |
| `Pistol_Aim_Neutral` | 0.167 | 1 | 0.0 | 0 | 0 / 0 | Non | `(0,0,0)` | 0.00 m/s | `0.88` | 6/6 / 6/6 | `1.34 / 1.40` | Pose statique |
| `Pistol_Aim_Up` | 0.167 | 1 | 0.0 | 0 | 0 / 0 | Non | `(0,0,0)` | 0.00 m/s | `0.88` | 6/6 / 6/6 | `1.80 / 1.80` | Pose statique |
| `Pistol_Reload` | 1.667 | 51 | 30.0 | 0 | 33 / 33 | Non | `(0,0,0)` | 0.00 m/s | `0.88..0.88` | 51/51 / 51/51 | `1.06..1.41 / 1.36..1.44` | Combat |
| `Pistol_Shoot` | 0.633 | 20 | 30.0 | 0 | 8 / 8 | Non | `(0,0,0)` | 0.00 m/s | `0.88..0.88` | 20/20 / 20/20 | `1.34 / 1.40` | Combat |
| `Spell_Simple_Enter` | 0.533 | 17 | 30.0 | 0 | 47 / 47 | Non | `(+0.03,0,0)` | 0.05 m/s | `0.88..0.88` | 17/17 / 17/17 | `0.89..1.44 / 0.92..0.95` | Magie |
| `Spell_Simple_Idle` | 2.100 | 60 | 28.1 | 1 | 17 / 17 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 64/64 / 64/64 | `1.42..1.44 / 0.92..0.94` | Magie |
| `Spell_Simple_Shoot` | 0.500 | 16 | 30.0 | 0 | 39 / 39 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 16/16 / 16/16 | `1.43..1.44 / 0.93` | Magie |
| `Spell_Simple_Exit` | 0.433 | 14 | 30.0 | 0 | 47 / 47 | Non | `(-0.03,0,0)` | 0.06 m/s | `0.88..0.88` | 14/14 / 14/14 | `0.89..1.44 / 0.92..0.95` | Magie |

### 3.2 Dossier 2 : `Universal Animation Library 2[Standard]` (`UAL2_Standard.glb` & `UAL2_Standard_RM.glb`)

| Animation | Durée (s) | Keys | FPS | Loop | Os animés (Std/RM) | RM (`root` Δ) | Δ Pelvis (Std) | Vitesse approx. | `pelvis` Y [min..max] | Contacts pieds (L / R) | Mains Y [L / R] | Catégorie |
|---|---:|---:|---:|---:|---:|---|---|---|---|---|---|---|
| `A_TPose` | 2.500 | 1 | 0.0 | 0 | 0 / 0 | Non | `(0,0,0)` | 0.00 m/s | `0.92` | 76/76 / 76/76 | `1.44 / 1.44` | Référence repos |
| `ClimbUp_1m` | 0.667 | 21 | 30.0 | 0 | 50 / 51 | **Oui** `(0, +1.00, +1.68)` | `(0,0,0)` | **2.93 m/s** (+Y/+Z) | `0.83..1.86` (RM) | 3/21 / 0/21 | `0.67..1.08 / 1.05..1.48` (RM: `2.08/2.13`) | Interaction : Franchissement 1 m |
| `Slide_Start` | 0.833 | 26 | 30.0 | 0 | 34 / 35 | **Oui** `(0, 0, +4.00)` | `(0, -0.78, +0.07)` | **4.80 m/s** (+Z) | `0.05..0.83` | 8/26 / 6/26 | `-0.02..1.16 / 0.43..0.99` | Physique / Sol : Entrée glissade |
| `Slide` | 2.000 | 61 | 30.0 | 1 | 32 / 33 | **Oui** `(0, 0, +9.00)` | `(0,0,0)` | **4.50 m/s** (+Z) | `0.04..0.06` | 0/61 / 0/61 | `0.00..0.03 / 0.40..0.47` | Physique / Sol : Glissade |
| `Slide_Exit` | 0.500 | 16 | 30.0 | 0 | 35 / 36 | **Oui** `(0, 0, +2.00)` | `(0, +0.78, -0.07)` | **4.00 m/s** (+Z) | `0.05..0.83` | 4/16 / 10/16 | `0.01..1.16 / 0.45..0.99` | Sol : Redressement glissade |
| `LayToIdle` | 1.533 | 47 | 30.0 | 0 | 48 / 48 | Non | `(0, +0.83, +0.15)` | 0.55 m/s | `0.02..0.88` | 27/47 / 39/47 | `0.03..0.90 / 0.03..0.95` | Sol : Se relever (récupération) |
| `Hit_Knockback` | 0.833 | 26 | 30.0 | 0 | 47 / 48 | **Oui** `(0, 0, -3.00)` | `(0, -0.55, -0.05)` | **3.60 m/s** (-Z) | `0.04..0.86` | 1/26 / 2/26 | `-0.04..1.54 / 0.03..1.47` | Physique : Chute arrière / choc |
| `NinjaJump_Start` | 0.967 | 30 | 30.0 | 0 | 34 / 34 | Non | `(-0.04, +0.36, +0.13)` | 0.39 m/s | `0.52..0.88` | 2/30 / 3/30 | `0.47..1.31 / 0.53..1.35` | Physique : Saut agile |
| `NinjaJump_Idle` | 2.000 | 57 | 28.0 | 1 | 15 / 15 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 0/61 / 0/61 | `1.25..1.30 / 1.20..1.25` | Physique : Air agile |
| `NinjaJump_Land` | 1.267 | 38 | 29.2 | 0 | 34 / 34 | Non | `(+0.04, 0, -0.04)` | 0.05 m/s | `0.43..0.88` | 36/39 / 36/39 | `0.37..1.30 / 0.46..1.25` | Physique : Atterrissage agile |
| `Walk_Carry` | 2.000 | 61 | 30.0 | 1 | 16 / 17 | **Oui** `(0, 0, +1.30)` | `(0,0,0)` | **0.65 m/s** (+Z) | `0.78..0.88` | 40/61 / 40/61 | `1.00..1.13 / 1.00..1.14` | Locomotion : Marche (portage) |
| `Zombie_Walk_Fwd` | 1.333 | 41 | 30.0 | 1 | 21 / 22 | **Oui** `(0, 0, +1.40)` | `(0,0,0)` | **1.05 m/s** (+Z) | `0.77..0.88` | 32/41 / 41/41 | `0.81..0.93 / 0.80..1.00` | Locomotion : Marche lente |
| `Idle_FoldArms` | 2.500 | 70 | 27.6 | 1 | 13 / 13 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 76/76 / 76/76 | `1.29..1.31 / 1.26..1.28` | Locomotion : Idle |
| `Idle_Lantern` | 2.500 | 72 | 28.4 | 1 | 16 / 16 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 76/76 / 76/76 | `0.87..0.90 / 1.36..1.39` | Locomotion : Idle |
| `Idle_No` | 2.500 | 72 | 28.4 | 1 | 17 / 17 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 76/76 / 76/76 | `0.87..0.90 / 0.90..0.92` | Locomotion : Idle |
| `Idle_Rail` | 2.500 | 61 | 24.0 | 1 | 13 / 13 | Non | `(0,0,0)` | 0.00 m/s | `0.92..0.92` | 76/76 / 76/76 | `1.04..1.04 / 1.02..1.02` | Interaction : Appui rambarde |
| `Idle_Rail_Call` | 2.500 | 74 | 29.2 | 0 | 28 / 28 | Non | `(0,0,0)` | 0.00 m/s | `0.92..0.92` | 76/76 / 76/76 | `1.04..1.04 / 1.02..1.36` | Interaction : Appui rambarde |
| `Idle_Shield` | 2.500 | 70 | 27.6 | 1 | 15 / 15 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 76/76 / 76/76 | `1.19..1.23 / 0.90..0.92` | Locomotion : Idle |
| `Idle_Shield_Break` | 1.067 | 33 | 30.0 | 0 | 18 / 18 | Non | `(0,0,0)` | 0.00 m/s | `0.82..0.88` | 33/33 / 33/33 | `1.14..1.31 / 0.90..1.18` | Combat |
| `Idle_TalkingPhone` | 2.933 | 87 | 29.3 | 1 | 26 / 26 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 89/89 / 89/89 | `1.11..1.25 / 1.47..1.52` | Locomotion : Idle |
| `Chest_Open` | 1.367 | 41 | 29.3 | 0 | 29 / 29 | Non | `(0,0,0)` | 0.00 m/s | `0.82..0.88` | 42/42 / 42/42 | `0.69..0.99 / 0.92..1.02` | Interaction : Mains |
| `Consume` | 1.333 | 41 | 30.0 | 0 | 30 / 30 | Non | `(0,0,0)` | 0.00 m/s | `0.88..0.88` | 41/41 / 41/41 | `0.90..1.49 / 0.92..0.97` | Action |
| `Farm_Harvest` | 2.500 | 71 | 28.0 | 0 | 32 / 32 | Non | `(0,0,0)` | 0.00 m/s | `0.71..0.88` | 76/76 / 76/76 | `0.55..0.90 / 0.26..0.92` | Action basse |
| `Farm_PlantSeed` | 2.767 | 83 | 29.6 | 0 | 25 / 25 | Non | `(0,0,0)` | 0.00 m/s | `0.38..0.88` | 84/84 / 35/84 | `0.45..0.91 / 0.39..0.95` | Sol : Accroupi/agenouillé |
| `Farm_Watering` | 3.800 | 110 | 28.7 | 0 | 17 / 17 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.88` | 115/115 / 115/115 | `0.89..0.90 / 0.91..1.11` | Action |
| `OverhandThrow` | 1.333 | 41 | 30.0 | 0 | 50 / 50 | Non | `(0,0,0)` | 0.00 m/s | `0.63..0.88` | 41/41 / 41/41 | `0.76..1.33 / 0.34..1.64` | Action |
| `Yes` | 2.500 | 69 | 27.2 | 0 | 21 / 21 | Non | `(0,0,0)` | 0.00 m/s | `0.87..0.89` | 76/76 / 76/76 | `0.89..1.53 / 0.91..0.94` | Émote |
| `TreeChopping` | 0.967 | 29 | 29.0 | 1 | 33 / 33 | Non | `(0,0,0)` | 0.00 m/s | `0.77..0.79` | 30/30 / 30/30 | `0.81..1.02 / 1.06..1.66` | Action |
| `Melee_Hook` | 0.467 | 15 | 30.0 | 0 | 21 / 22 | **Oui** `(0, 0, +0.35)` | `(-0.06, -0.20, +0.29)` | 0.76 m/s | `0.46..0.76` | 14/15 / 15/15 | `0.65..1.50 / 0.64..1.24` | Combat |
| `Melee_Hook_Rec` | 0.600 | 19 | 30.0 | 0 | 17 / 17 | Non | `(+0.01, +0.27, -0.33)` | 0.72 m/s | `0.55..0.83` | 19/19 / 19/19 | `0.79..1.42 / 0.75..1.32` | Combat |
| `Shield_Dash` | 1.100 | 34 | 30.0 | 0 | 21 / 22 | **Oui** `(0, 0, +1.00)` | `(-0.07, +0.39, -0.01)` | 0.91 m/s | `0.49..0.88` | 34/34 / 34/34 | `0.61..0.97 / 0.92..1.23` | Combat |
| `Shield_OneShot` | 0.833 | 26 | 30.0 | 0 | 16 / 16 | Non | `(0,0,0)` | 0.00 m/s | `0.83..0.88` | 26/26 / 26/26 | `0.89..1.26 / 0.91..0.92` | Combat |
| `Sword_Block` | 1.233 | 38 | 30.0 | 0 | 31 / 31 | Non | `(0,0,0)` | 0.00 m/s | `0.64..0.87` | 38/38 / 38/38 | `0.86..0.99 / 0.87..0.98` | Combat |
| `Sword_Dash` | 1.567 | 48 | 30.0 | 0 | 35 / 36 | **Oui** `(0, 0, +3.69)` | `(0,0,0)` | 2.36 m/s (+Z) | `0.48..0.88` | 45/48 / 48/48 | `0.39..0.94 / 0.68..1.10` | Combat |
| `Sword_Regular_A` | 0.433 | 14 | 30.0 | 0 | 35 / 36 | **Oui** `(0, 0, +0.82)` | `(-0.04, -0.30, -0.02)` | 1.90 m/s | `0.57..0.87` | 14/14 / 14/14 | `0.53..1.00 / 0.55..1.42` | Combat |
| `Sword_Regular_A_Rec` | 0.967 | 30 | 30.0 | 0 | 34 / 35 | **Oui** `(0, 0, +0.31)` | `(+0.04, +0.30, +0.02)` | 0.32 m/s | `0.57..0.88` | 26/30 / 30/30 | `0.85..0.97 / 0.92..1.37` | Combat |
| `Sword_Regular_B` | 0.533 | 17 | 30.0 | 0 | 35 / 36 | **Oui** `(0, 0, -0.05)` | `(+0.03, -0.03, -0.01)` | 0.10 m/s | `0.48..0.57` | 17/17 / 17/17 | `0.38..0.93 / 0.76..1.25` | Combat |
| `Sword_Regular_B_Rec` | 1.033 | 31 | 29.0 | 0 | 35 / 36 | **Oui** `(0, 0, +0.37)` | `(+0.03, +0.33, +0.04)` | 0.36 m/s | `0.54..0.88` | 29/32 / 32/32 | `0.45..0.91 / 0.92..1.19` | Combat |
| `Sword_Regular_C` | 2.000 | 61 | 30.0 | 0 | 35 / 36 | **Oui** `(0, 0, +1.56)` | `(+0.05, +0.31, +0.02)` | 0.78 m/s | `0.57..0.88` | 46/61 / 39/61 | `0.49..1.53 / 0.50..1.64` | Combat |
| `Sword_Regular_Combo` | 3.000 | 89 | 29.3 | 0 | 35 / 36 | **Oui** `(0, 0, +2.34)` | `(0,0,0)` | 0.78 m/s | `0.48..0.88` | 77/91 / 70/91 | `0.38..1.51 / 0.44..1.64` | Combat |
| `Sword_Heavy_Combo` | 4.333 | 130 | 29.8 | 0 | 34 / 35 | **Oui** `(0, 0, +5.32)` | `(0,0,0)` | 1.23 m/s | `0.50..0.88` | 123/131 / 114/131 | `0.51..1.39 / 0.28..1.91` | Combat |
| `Zombie_Idle` | 1.333 | 41 | 30.0 | 1 | 48 / 48 | Non | `(0,0,0)` | 0.00 m/s | `0.74..0.80` | 41/41 / 41/41 | `0.60..0.69 / 0.72..0.80` | Idle alternatif |
| `Zombie_Scratch` | 1.800 | 55 | 30.0 | 0 | 45 / 45 | Non | `(0,0,0)` | 0.00 m/s | `0.58..0.75` | 55/55 / 55/55 | `0.59..0.97 / 0.27..1.45` | Action |

---

## 4. Manques Identifiés & Solutions Procédurales / Physiques

| Capacité demandée | Clips existants exploitables | Manques dans UAL1 + UAL2 | Solution dans le moteur physique |
|---|---|---|---|
| Marche arrière, latérale, diagonale | `Walk`, `Jog_Fwd`, `Sprint` | Aucun clip dédié Backward / Left / Right / Diag | Planificateur de pas + Foot IK + modulation de phase/direction des jambes sur le plan de déplacement réel et orientation physique du bassin. |
| Rotation sur place / demi-tour | `Idle`, `Walk` | Aucun clip `Turn_Left` / `Turn_Right` | Transfert de poids + pas correcteurs alternés calculés par `RotationController` et `FootstepPlanner` (jamais de rotation libre sur place pieds collés). |
| Accélération / Décélération / Arrêt | `Idle` ↔ `Walk` ↔ `Jog_Fwd` ↔ `Sprint` | Pas de clips `Start` / `Stop` dédiés | Motion Matching continu + inclinaison dynamique du centre de masse / bassin / torse + pas d'amortissement de freinage. |
| Rampement (`Crawl`) | `Crouch_Fwd`, `Slide`, `LayToIdle` | Aucun clip de rampement à 4 appuis | Posture allongée/basse procédurale + cycle quadrupède (mains + genoux/pieds) avec contact au sol et vérification de garde au toit. |
| Trébuchement / Chute / Récupération | `Hit_Chest`, `Hit_Knockback`, `Death01`, `LayToIdle` | Pas de clip de perte d'équilibre latérale | Simulation Active Ragdoll réelle : déséquilibre détecté par COM vs polygone de support → pas correcteur ou saisie → chute physique → redressement progressif guidé par appuis et `LayToIdle`. |
| Escalade / Suspension / Shimmy / Franchissement | `ClimbUp_1m`, `Idle_Rail` | Pas de boucle d'escalade multi-prises ni de shimmy latéral | Détection de prises par raycasts → Arm/Hand IK + contraintes de prise physiques + transfert de poids → traction physique ; `ClimbUp_1m` utilisé comme référence pour le franchissement final de corniche (`Mantle`). |
| Poussée / Tirage | `Push`, `Interact` | Pas de clip `Pull` | `Push` pour la poussée avec Arm IK sur surface réelle ; tirage procédural par inclinaison arrière, Arm IK en prise et force physique opposée. |
| Course sur un mur (`Wall Run`) | `Jog_Fwd`, `Sprint`, `NinjaJump_Idle` | Pas de clip `WallRun_Left/Right` | Cycle de course incliné selon la normale du mur détectée, avec appuis de pieds sur la paroi, gravité réduite par friction/impulsion, et perte d'appui naturelle sous le seuil de vitesse. |
