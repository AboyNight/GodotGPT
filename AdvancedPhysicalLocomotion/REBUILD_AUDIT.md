# Audit de reconstruction — GodotGPT

Date: 2026-12-04
Branch de travail: `rebuild/locomotion-v1`
Projet cible: Godot 4.7.x

## 1. Ressources vérifiées

- La scène principale déclarée dans `project.godot` est `AdvancedPhysicalLocomotion/Scenes/physical_locomotion_lab.tscn`.
- Les deux bibliothèques d'animation sont présentes en variantes Standard et Root Motion:
  - `Animation/Universal Animation Library[Standard]/`
  - `Animation/Universal Animation Library 2[Standard]/`
- L'inventaire existant `AUDIT_ANIMATIONS.md` documente 43 animations par bibliothèque, soit 86 animations, et un squelette commun de 65 os.
- Le squelette utilise +Y comme haut et +Z comme avant.
- Les fichiers GLB originaux sont conservés. Ils ne doivent pas être remplacés ni réexportés pour cette reconstruction.

## 2. Systèmes présents

### AdvancedPhysicalLocomotion

- Le personnage charge `UAL1_Standard.glb` et ajoute les animations UAL2 à son AnimationPlayer.
- `APLPhysicalSkeleton` construit 16 segments physiques et 15 articulations `Generic6DOFJoint3D`.
- Les articulations sont pilotées par des couples PD avec limites de couple.
- Les segments physiques rapportent leurs contacts de collision.
- Le contrôleur utilise une vitesse planaire cible, des forces virtuelles sur le bassin, une correction de posture et des références d'animation.
- La pose d'animation sert d'objectif aux muscles; la pose finale est issue des corps physiques synchronisés au squelette.

### AdvancedLocomotion

- Ce prototype historique contient une base de motion matching, une recherche pose/trajectoire, une inertialisation, du placement de pieds et une IK analytique.
- Sa configuration référence cependant `Human Basic Motions FREE` et `nouvelle animation`, absents de l'arborescence actuelle.
- Son ancienne scène joueur référence également le modèle FBX absent.
- Il ne peut donc pas être simplement réactivé dans l'état actuel; ses algorithmes réutilisables devront être adaptés au squelette UAL.

## 3. Écarts fonctionnels identifiés dans l'implémentation actuelle

- La sélection des animations du contrôleur physique repose principalement sur des noms et des seuils de vitesse (`Idle`, `Walk`, `Jog_Fwd`, `Sprint`, etc.); ce n'est pas un moteur de motion matching.
- Le root motion est disponible dans les fichiers dédiés, mais le contrôleur physique ne l'exploite pas comme source de déplacement.
- Le contrôleur d'équilibre actuel compare le centre de masse au centre moyen des pieds en contact. Il ne calcule pas encore un polygone de support complet ni une prédiction dynamique du point de capture.
- Le verrouillage des pieds applique des forces vers des points mémorisés, mais sa libération doit être reliée explicitement à la phase d'appui et à la planification du pas.
- Le gestionnaire de prises mémorise les résultats de détection, mais ne crée pas à lui seul une contrainte physique persistante de main.
- L'escalade actuelle s'appuie sur une sonde frontale, des seuils de vitesse, une animation de franchissement et des forces virtuelles. Il manque la planification complète des prises, le transfert d'appuis, la suspension latérale et un mantle validé par la géométrie.
- Le système de crawl n'est pas encore une locomotion quadrupède physique avec alternance des mains et des jambes.
- Le README d'AdvancedLocomotion cite plusieurs scripts de validation sous `tools/`, mais aucun dossier `tools/` n'est présent dans l'arborescence envoyée. Les anciens résultats PASS ne sont donc pas reproductibles à partir de ce dépôt seul.

## 4. Architecture cible

Boucle de contrôle prévue:

1. Intention et perception de l'environnement.
2. Planification de trajectoire et de contacts.
3. Recherche de pose de référence dans les clips UAL.
4. Correction de la pose par les objectifs de contact et l'IK.
5. Contrôle musculaire PD des articulations.
6. Simulation physique et collisions.
7. Mesure des contacts, de l'équilibre et des erreurs.
8. Révision des objectifs à la prochaine itération.

La simulation physique reste l'autorité finale. Les animations guident le mouvement sans téléporter les membres ni écraser les contraintes physiques.

## 5. Ordre de réalisation et critères

- Étape A — stabiliser et instrumenter le squelette physique: masses, inerties, limites, collisions, couples PD, tests de repos et de perturbation.
- Étape B — équilibre et appuis: centre de masse, polygone de support, contacts fiables, pas correcteurs, foot locking avec libération par phase.
- Étape C — locomotion: marche/course/sprint, accélération, freinage, déplacement latéral/arrière et rotation par réorganisation des appuis.
- Étape D — animation intelligente: analyse des 86 clips, base de données UAL, matching pose/trajectoire et transfert des objectifs au contrôle physique.
- Étape E — interactions: IK des bras, contact des mains, poussée/tirage et prises physiques.
- Étape F — mouvements avancés: crouch, crawl, récupération, escalade, suspension, shimmy, mantle et wall run.
- Étape G — optimisation et validation: tests automatisés, debug, stabilité et coût CPU.

Une étape ne sera déclarée fonctionnelle qu'après exécution des tests correspondants dans Godot 4.7.x. Les résultats statiques de cet audit ne constituent pas une validation runtime.

## 6. État de cet audit

Audit statique du contenu GitHub terminé. Aucun fichier source ni aucune animation d'origine n'a été modifié. La branche de reconstruction est séparée de `main`.


## 7. Première passe de correction (branche de reconstruction)

Les modifications suivantes sont enregistrées sur `rebuild/locomotion-v1` :

- **IK des bras** : résolution à deux segments corrigée avec la loi des cosinus. Le coude reste du côté de flexion observé, les longueurs du bras et de l'avant-bras sont respectées, la main atteint la cible si elle est accessible et la cible est bornée si elle ne l'est pas.
- **Contacts physiques** : les normales de contact locales sont converties dans le repère monde avant de classer un contact comme sol ou mur. Les références de dernier collider sont réinitialisées à chaque pas physique.
- **Foot locking** : l'ancrage ne démarre que si le rayon voit le sol ET que le pied physique rapporte un vrai contact. La correction est horizontale, amortie et plafonnée par des paramètres Inspector. L'ancrage est relâché dès que le contact physique disparaît; un rayon qui voit encore le sol ne suffit plus à retenir un pied en phase de balancement.
- **Paramètres** : `foot_lock_kp`, `foot_lock_kd` et `foot_lock_max_force` sont centralisés dans `APLPhysicsSettings`.
- **Tests mathématiques** : `tests/run_core_tests.gd` vérifie cinq invariants pour l'IK des bras et les contrôleurs PD.

### Validation à exécuter

Depuis la racine du projet, avec Godot 4.7.x :

```powershell
godot --headless --path . --script res://tests/run_core_tests.gd
```

Cette session ne dispose pas du moteur Godot pour exécuter la scène ou le script. Les corrections sont donc enregistrées et inspectées statiquement, mais elles ne sont pas déclarées validées en runtime. Les tests mathématiques et surtout les essais Jolt doivent être exécutés avant fusion vers `main`.


## 8. Correctif de construction des corps (après premier essai utilisateur)

Le premier essai dans Godot 4.7.2 a montré un personnage couché au sol, alors que le HUD indiquait encore `Fallen: false`. Le centre de masse affiché était `(0.97, 0.61, 15.03)`, alors que le personnage de laboratoire est créé à `(0, 0.02, 8)`.

Cause trouvée dans `APLPhysicalSkeleton` : les segments et les articulations recevaient une transformation `global_transform` avant d'être ajoutés à leur parent. Comme leur position de référence est déjà exprimée dans l'espace local du personnage, cette méthode risquait d'appliquer une seconde fois la transformation du personnage lors de l'ajout dans l'arbre.

Correctif appliqué sur `rebuild/locomotion-v1` :
- les segments reçoivent désormais `transform = body_local_xform` avant `add_child`;
- les articulations reçoivent leur ancre locale avec `transform`, sans multiplier une deuxième fois par `spawn_transform`.

Ce correctif vise directement le décalage spatial visible dans le HUD. Il doit encore être confirmé dans le moteur en vérifiant que le centre de masse revient près de la position de spawn, puis en observant si le personnage tient debout. Ce n'est pas encore une validation de stabilité.
