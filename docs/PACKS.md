# Packs métier

Un **pack métier** décrit une industrie pour l'application : son vocabulaire (fr, ar, en),
sa bibliothèque d'équipements pour le plan d'atelier et le jumeau, ses zones, ses familles de
machines interchangeables, la référence de ses catalogues d'opérations, ses KPI, ses réglages
par défaut et ses fonctions activées. **Un pack est une donnée, pas du code** : le moteur
d'équilibrage ne connaît que des opérations, des postes, des ressources et des unités de flux.

Lot P1-a (décembre 2026) : mécanisme de packs, extraction du pack **textile** sans changement de
comportement, couche de vocabulaire, sélecteur « Secteur d'activité ».
Lot P1-b (décembre 2026) : pack **chaussure – maroquinerie** complet et stable (voir plus bas),
assistant de démarrage, défauts de pack appliqués (taille des paquets, unité de temps affichée),
écran de résultat traduit.

## Où sont les packs

```text
assets/packs/
  index.json              # {"schema_version": 1, "packs": ["textile", "chaussure"]}
  textile/pack.json       # pack stable (38 machines, 8 zones, 11 familles)
  chaussure/pack.json     # pack stable (34 machines + 4 équipements logistiques, 6 zones, 5 familles)
assets/samples/
  exemple_chemise_*.csv   # exemple du pack textile (gamme, postes, ouvriers)
  exemple_derby_*.csv     # exemple du pack chaussure
docs/pack.schema.json     # schéma JSON (draft 2020-12) du format, version 1
```

Code : `lib/packs/industry_pack.dart` (modèle + validation, Dart pur),
`lib/packs/pack_registry.dart` (chargement, registre, pack actif), `lib/packs/vocabulary.dart`
(résolution des libellés). Le moteur lit la bibliothèque d'équipements du pack actif via
`MachineLibrary.active` (`lib/engine/workshop_catalog.dart`) ; `machineCatalog`,
`workshopZones` et `machineFamilies` restent disponibles pour le code existant.

## Écrire un pack

1. Créer `assets/packs/<id>/pack.json` (id : minuscules, chiffres, `-` ou `_`, 2 à 32 caractères ;
   le nom du dossier doit être égal à `id`).
2. Ajouter `<id>` à `assets/packs/index.json` et le dossier `assets/packs/<id>/` à la section
   `flutter > assets` de `pubspec.yaml` (Flutter ne lit pas les sous-dossiers automatiquement).
3. Vérifier le fichier : `python3 -c "import json,jsonschema; jsonschema.validate(json.load(open('assets/packs/<id>/pack.json')), json.load(open('docs/pack.schema.json')))"`,
   puis `flutter test test/packs_test.dart` (le chargeur Dart refait toutes les vérifications
   et liste toutes les erreurs d'un coup).
4. Laisser `"status": "draft"` tant que le pack n'est pas relu par un ingénieur méthodes du
   secteur et (pour l'arabe) par un arabophone. Les ébauches n'apparaissent que si l'application
   est compilée avec `--dart-define=TLB_EXPERIMENTAL_PACKS=true`.

### Champs

| Champ | Obligatoire | Contenu |
|---|---|---|
| `schema_version` | oui | version du **format** (1). Un pack d'un format plus récent que l'application est refusé. |
| `id` | oui | identifiant stable (enregistré dans les réglages de l'atelier). |
| `version` | oui | version **sémantique** du contenu (`1.0.0`). Le registre refuse de remplacer un pack par une version plus ancienne. |
| `status` | non | `stable` (défaut) ou `draft`. |
| `names`, `description` | `names` oui | textes `{fr, ar, en}` ; `fr` obligatoire, repli sur `fr` pour une langue absente. |
| `icon` | non | `checkroom`, `hiking` ou `factory` (défaut). |
| `vocabulary` | oui | clé → `{fr, ar, en}`. Clés obligatoires : `routing`, `operation`, `station`, `operator`, `unit_of_work` et leurs `_plural`. Clés usuelles : `machine(_plural)`, `standard_time`, `standard_time_long`, `takt`, `cycle_time`, `skill`, `skill_matrix`, `section`, `product`, `efficiency`, `sample_product`, `routing_list_subtitle`. |
| `machines` | oui (liste vide permise) | `type`, `label {fr…}`, `w` et `d` en mètres (> 0), `machine_type` (vide = équipement hors poste : rack, chariot…), `category`, `shape` (forme dessinée en 2D/3D : `sew_flat`, `table`, `rack`…). Ordre = ordre de la bibliothèque du plan. |
| `machine_families` | non | famille → types interchangeables quand le type exact manque (repli signalé à l'utilisateur). |
| `zones` | non | `{id, label}` des zones du plan d'atelier. |
| `operation_catalogue` | non | `source` (`api`, `embedded`, `none`), `path`, `articles`, `samples`, `skills_taxonomy`. `samples.<id>` = `{name {fr…}, target_cycle, sam, stations, workers}` (fichiers CSV embarqués) : le premier exemple est celui du bouton « Exemple … » et de l'assistant. |
| `kpis` | non | identifiants des KPI affichés (référence pour les lots suivants). |
| `defaults` | non | `time_unit` (`min`/`s`), `flow_mode` (`packets`/`unit`), `bundle_size` (≥ 1), `expected_efficiency` (]0 ; 1]). Voir « Réglages par défaut appliqués ». |
| `features` | non | drapeaux booléens (`skill_matrix`, `multi_machine_stations`, `overhead_conveyor`, `mixed_model`…). Absent = désactivé. |

**Formes dessinées.** `shape` doit être une forme que le plan 2D et le jumeau 3D savent dessiner
(familles visuelles) : `sew_flat`, `sew_post`, `sew_arm`, `sew_overlock`, `sew_auto`, `sew_station`
(machines à coudre et automates), `press` (presses, monteuses, fours de petite taille, cardeuses),
`fusing` (fours tunnel, presses de thermocollage), `cutter_cad`, `cutting_table`, `spreader`,
`bandknife` (coupe), `table`, `inspection`, `packing`, `ironing`, `mannequin`, `detector`, `rack`,
`cart`, `conveyor`, `pallet`. `category` donne la couleur : `piqure`, `surjet`, `auto`, `coupe`,
`repassage`, `controle`, `montage`, `finissage` (autres : gris).

Un pack sans équipement (ébauche) garde la bibliothèque du pack textile pour le plan d'atelier,
pour ne pas casser les plans existants.

## Vocabulaire dans l'interface

```dart
import '../../packs/vocabulary.dart';

Text(t(context, 'station_plural'))   // « Postes » · « مراكز العمل » · « Workstations »
```

Résolution : terme du pack actif dans la langue active (repli : français) → terme du pack par
défaut (textile) → libellé d'interface générique (`kCoreStrings`, ex. `nav.dashboard`) → la clé
elle-même (visible à l'écran, donc repérable). `tr(clé)` fait la même chose sans `BuildContext`
(exports, tests). `PackScope` (au-dessus de `MaterialApp`) reconstruit les écrans quand le pack ou
la langue change.

**Choix technique.** Les termes métier sont chargés à l'exécution depuis les packs, ce qu'un
générateur de code ne couvre pas ; on n'ajoute donc pas de dépendance (`slang` 4.19.4, MIT, a été
examiné : excellent pour des chaînes fixes, mais génération de code et termes figés à la
compilation). Les libellés génériques pourront migrer vers ARB (`gen-l10n`, intégré à Flutter)
quand tous les écrans seront traduits.

**Langue et RTL.** Langue par appareil (réglage local `language`) : `fr` (défaut), `ar`
(locale `ar_TN`, l'application passe en droite-à-gauche), `en`. Les nombres restent au format
français à chiffres occidentaux (usage industriel en Tunisie). Plan d'atelier, Yamazumi et
graphiques temporels restent orientés de gauche à droite (convention métier).

Libellés avec paramètre : `tf(context, 'bundle_of', {'n': 12})` → « Paquets de 12 » (textile),
« Paquets de 12 paires » (chaussure), « رزم من 12 أزواج ». Unité produite : `output_unit`,
`output_unit_plural`, `output_unit_short` (pièce / pcs en textile, paire en chaussure). Unité de temps
affichée : `timeUnitLabel(context)` (`defaults.time_unit` du pack actif).

## Persistance

- Pack actif : **par atelier**, réglage local `pack:<id atelier>` (défaut `textile`).
- Assistant de démarrage, par atelier : `setup:<id>` (`pending` à la création d'un atelier,
  `done` après « Terminer » ou « Plus tard »), `hours_per_day:<id>`, `daily_target:<id>`,
  `bundle_size:<id>`. Langue : par appareil (`language`).
- Ateliers cloud : ces choix sont **stockés côté client pour l'instant** (pas encore de colonne
  `industry_pack` / réglages côté organisation ni de synchronisation) : reste à faire (API +
  migration Supabase), voir ROADMAP.

## Assistant de démarrage (P1-b)

`lib/features/setup/setup_wizard_screen.dart`. Cinq étapes : **secteur** (packs sélectionnables ;
le vocabulaire change aussitôt) → **langue** (fr, ar en RTL, en ; appliquée aussitôt) → **unités et
cadence** (heures de travail par jour, objectif journalier en unités du pack, taille des paquets ;
affiche l'unité de temps et le takt = heures × 60 / objectif) → **démarrage** (importer l'exemple du
pack ou partir de zéro) → **résumé** puis « Terminer ».

- S'ouvre tout seul quand l'atelier courant est marqué `setup:<id> = pending` (nouvel atelier local
  créé par le mode local ou par « Nouvel atelier ») et que l'application est lancée avec
  `AppState(setupWizard: true)` (c'est le cas dans `main.dart` ; les tests d'écrans l'appellent sans,
  pour arriver directement sur l'application). Les ateliers existants ne sont pas concernés.
- Toujours accessible depuis Atelier & compte → « Secteur d'activité » → « Assistant de démarrage ».
- L'objectif proposé correspond à la cadence de l'exemple du pack (8 h / 1,2 min = 400 paires pour
  le derby, 8 h / 1,5 min = 320 pièces pour la chemise). Si un objectif est saisi, la gamme
  d'exemple importée prend le takt comme cadence cible.

## Réglages par défaut appliqués (P1-b)

| Réglage | Appliqué | Reste à faire |
|---|---|---|
| `bundle_size` | défaut de l'assistant ; taille des paquets proposée dans la simulation DES et le jumeau (`AppState.bundleSize` = choix de l'atelier, sinon défaut du pack) ; libellé « Paquets de N paires » | saisie de production par paquet ; API cloud (`twin/sync?bundle_size=`) reçoit déjà la valeur choisie |
| `time_unit` | libellé d'unité de l'assistant et de l'écran de résultat (`Temps (min)`, goulot) | **conversion** des saisies et des imports en secondes (`s`) : les temps restent stockés en minutes dans le moteur ; à faire quand un pack en secondes arrivera (câblage, électronique) |
| `flow_mode` | lu (chaussure et textile : `packets`) | mode pièce à pièce (`unit`) dans le jumeau et la DES (paquet = 1 aujourd'hui en réglant la taille à 1) |
| `expected_efficiency` | lu | pré-remplissage de l'efficience des scénarios DES / jumeau |

## Pack chaussure – maroquinerie (1.0.0, P1-b)

- **Vocabulaire** fr/ar/en : paire, tige, coupe, parage, refente, piqûre, montage, finissage,
  emballage, forme, semelle, première de montage, pointure, paquet de paires, opérateur, modèle…
  (arabe à relire par un ingénieur arabophone du secteur).
- **Équipements** (34 machines de poste + 4 équipements logistiques) : presse de coupe à bras
  pivotant (emporte-pièce), presse à pont, coupe automatique cuir, table de coupe à la main, machine
  à refendre, machine à parer, marqueuse / numéroteuse, poinçonneuse, machine à encoller et
  remborder, presse de thermocollage, piqueuses plate / colonne 1 et 2 aiguilles / canon (bras
  cylindrique) / zigzag, œilleteuse, retourneuse, Strobel, tables de piqûre / montage / finissage /
  contrôle / emballage, machine à cambrer (moulage de l'arrière), monteuse de pointe, monteuse flancs
  et talon, four de conformage, cardeuse / ripeuse, cabine d'encollage (pistolet colle), four de
  réactivation, presse à semelle, refroidisseur / déformeuse, brosseuse de finition, cabine de
  pulvérisation ; rack d'encours, chariot de formes, convoyeur de montage, palette. Chaque machine
  réutilise une forme existante (table ci-dessus) : les monteuses, presses et cardeuses sont
  dessinées comme des presses, les fours comme des presses de thermocollage, la pareuse et la
  rembordeuse comme des piqueuses plates.
- **Zones** : coupe, piqûre, montage, finissage, emballage, stock. **Familles** de repli : presses de
  coupe, piqueuses, fours, tables, finition.
- **KPI** : paires / jour, temps de cycle, takt, rendement, perte d'équilibrage, postes, opérateurs.
- **Défauts** : minutes, flux en paquets de 12 paires, efficience attendue 80 %.

### Exemple derby homme (cousu-collé)

`assets/samples/exemple_derby_{SAM,postes,ouvriers}.csv` : 35 opérations (coupe 7, piqûre 12,
montage 10, finissage 5, emballage 1), **26,14 min/paire**, cadence cible **1,2 min** (400 paires
par jour de 8 h, N_min = 22), 33 postes, 32 opérateurs polyvalents par section.

Résultat RPW (testé dans `test/chaussure_test.dart`, en arabe) : **31 stations**, cycle réel
1,15 min (gamme seule) / ≤ 1,2 min (ligne complète), **rendement 70,3 %**, ligne complète
**faisable et conforme** (31 opérateurs affectés, toutes les compétences couvertes). Le rendement
est limité par le nombre de machines dédiées (une opération par machine spécifique en montage), ce
qui est typique des lignes de montage chaussure.

**Les temps sont des estimations** (ordres de grandeur, à remplacer par un chronométrage sur site
pendant P0) calées sur des temps publiés :
- Harnagea F., Harnagea M., Secan C., « Load equilibration of working places arranged on conveyors
  used for footwear uppers manufacturing », *Annals of the University of Oradea, Fascicle of Textiles,
  Leatherwork*, XVII-2, 2016 (tiges de bottine femme, 28 opérations, 27,08 min/paire : coupe des
  tiges 0,80 min, parage 1,76 min, assemblages piqueuse 0,61 à 1,38 min, contrôle 0,80 min) :
  https://textile.webhost.uoradea.ro/Annals/Vol%20XVII-No%202-2016/Pielarie/Art.nr.195-pag.%20155-160.pdf
- Voir aussi (non repris chiffre à chiffre) : études de temps et d'équilibrage en piqûre et montage
  (Anbessa Shoe, Bahir Dar University, 2016 : http://ir.bdu.edu.et/handle/123456789/10834 ;
  « Line Balancing and Layout Model for Productivity Improvement in Leather Footwear Industry »,
  IEL 10-2, 2020 : https://doi.org/10.7176/iel/10-2-03).
- Non modélisés dans l'exemple : **temps de séchage / réactivation sans opérateur** (à traiter comme
  délai dans le jumeau, P1-c/P2), multi-pointures et coloris (mixed-model, P1-d).

## Écrans branchés sur le vocabulaire

P1-c : onglet Graphe de l'éditeur de gamme (titre, plus longue chaîne, liens, redondants, aide,
recherche, zones, chaîne critique, couleurs des postes, messages de cycle et de doublon).

P1-b : assistant de démarrage, écran de résultat (KPI, Yamazumi, répartition, actions), libellés
« Paquets de N » de la DES et du jumeau, bouton « Exemple … » du pack actif (tableau de bord et
gammes).

P1-a : navigation (barre latérale, rail, tiroir, barre basse), Tableau de bord (titres, « Exemple
chemise »), liste des gammes (titre, sous-titre, sections), éditeur de gamme (onglets
Opérations / Postes / Ouvriers / Diagnostic), éditeur d'ouvriers (matrice de polyvalence,
colonne Ouvrier), Atelier & compte (« Secteur d'activité », langue).

### Reste à brancher (TODO)

- Résultats : menu d'export, messages de statut, Yamazumi (légendes) ; rapports et exports
  (`data/exporters.dart`, en-têtes CSV/Excel/PDF).
- Nouveau calcul (`features/calcul/*`), Historique, Production (saisie, « paquets »),
  Analyse (DES, optimiseur, Process Flow), jumeau 2D/3D (légendes, « paquet en transit »).
- Éditeur de plan : noms de machines et de zones en ar/en (les packs n'ont pour l'instant que
  `label.fr` pour les machines) ; les libellés enregistrés dans les plans restent en français.
- Messages du moteur (`engine/diagnostics.dart`, avertissements RPW) : passer à des codes +
  paramètres traduits à l'affichage.
- Écran de connexion et choix d'atelier ; boîtes de dialogue communes (`ui/widgets.dart`).
- Police arabe (Noto Sans Arabic / Cairo, OFL) embarquée ; relecture des termes arabes par un
  ingénieur arabophone.
- Unités de temps (`defaults.time_unit = s`) et mode de flux (`unit`) : voir « Réglages par défaut
  appliqués ».
