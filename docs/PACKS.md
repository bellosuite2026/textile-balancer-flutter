# Packs métier

Un **pack métier** décrit une industrie pour l'application : son vocabulaire (fr, ar, en),
sa bibliothèque d'équipements pour le plan d'atelier et le jumeau, ses zones, ses familles de
machines interchangeables, la référence de ses catalogues d'opérations, ses KPI, ses réglages
par défaut et ses fonctions activées. **Un pack est une donnée, pas du code** : le moteur
d'équilibrage ne connaît que des opérations, des postes, des ressources et des unités de flux.

Lot P1-a (décembre 2026) : mécanisme de packs, extraction du pack **textile** sans changement de
comportement, couche de vocabulaire, sélecteur « Secteur d'activité ». Le pack **chaussure** n'est
qu'une ébauche (vocabulaire seul), masquée par défaut.

## Où sont les packs

```text
assets/packs/
  index.json              # {"schema_version": 1, "packs": ["textile", "chaussure"]}
  textile/pack.json       # pack stable (38 machines, 8 zones, 11 familles)
  chaussure/pack.json     # ébauche (status: draft)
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
| `operation_catalogue` | non | `source` (`api`, `embedded`, `none`), `path`, `articles`, `samples` (fichiers d'exemple embarqués), `skills_taxonomy`. |
| `kpis` | non | identifiants des KPI affichés (référence pour les lots suivants). |
| `defaults` | non | `time_unit` (`min`/`s`), `flow_mode` (`packets`/`unit`), `bundle_size` (≥ 1), `expected_efficiency` (]0 ; 1]). |
| `features` | non | drapeaux booléens (`skill_matrix`, `multi_machine_stations`, `overhead_conveyor`, `mixed_model`…). Absent = désactivé. |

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

## Persistance

- Pack actif : **par atelier**, réglage local `pack:<id atelier>` (défaut `textile`).
- Ateliers cloud : le choix est **stocké côté client pour l'instant** (pas encore de colonne
  `industry_pack` côté organisation ni de synchronisation) ; à ajouter avec l'assistant de
  démarrage (P1-b).

## Écrans branchés sur le vocabulaire (P1-a)

Navigation (barre latérale, rail, tiroir, barre basse), Tableau de bord (titres, « Exemple
chemise »), liste des gammes (titre, sous-titre, sections), éditeur de gamme (onglets
Opérations / Postes / Ouvriers / Diagnostic), éditeur d'ouvriers (matrice de polyvalence,
colonne Ouvrier), Atelier & compte (« Secteur d'activité », langue).

### Reste à brancher (TODO)

- Écrans de résultats (`features/results/*`) : libellés « postes », « ouvriers », « SAM »,
  rapports et exports (`data/exporters.dart`, en-têtes CSV/Excel/PDF).
- Nouveau calcul (`features/calcul/*`), Historique, Production (saisie, « paquets »),
  Analyse (DES, optimiseur, Process Flow), jumeau 2D/3D (légendes, « paquet en transit »).
- Éditeur de plan : noms de machines et de zones en ar/en (les packs n'ont pour l'instant que
  `label.fr` pour les machines) ; les libellés enregistrés dans les plans restent en français.
- Messages du moteur (`engine/diagnostics.dart`, avertissements RPW) : passer à des codes +
  paramètres traduits à l'affichage.
- Écran de connexion et choix d'atelier ; boîtes de dialogue communes (`ui/widgets.dart`).
- Police arabe (Noto Sans Arabic / Cairo, OFL) embarquée ; relecture des termes arabes par un
  ingénieur arabophone.
- Unités de temps (`defaults.time_unit = s`) et mode de flux (`unit`) : lus par le pack mais pas
  encore appliqués aux saisies ni au jumeau.
