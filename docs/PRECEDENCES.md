# Éditeur de graphe de précédences (lot P1-c)

Onglet **Graphe** de l'éditeur de gamme (`lib/features/gamme/precedence_graph_editor.dart`),
moteur d'édition en Dart pur (`lib/engine/precedence_edit.dart`). Fonctionne hors ligne sur
Windows, Linux, Web et Android.

## Modèle : une seule source de vérité

La colonne **« précédents »** des opérations (`Operation.predecessors`) reste le modèle : le graphe
la lit et l'écrit directement. Un lien créé ou supprimé dans le graphe apparaît aussitôt dans le
tableau des opérations (et inversement), la gamme est marquée modifiée, et **Enregistrer** /
**Enregistrer et calculer** envoie la gamme modifiée au moteur RPW, à CP-SAT et à l'API sans
autre conversion.

Les **positions des nœuds** sont enregistrées avec la gamme **sur l'appareil**
(`GammeRecord.graph_positions`, id d'opération → `[x, y]`). Elles ne font pas partie du
problème (`Problem`) : rien n'est envoyé au serveur et le calcul n'en dépend pas. Une opération
sans position (nouvelle, renommée, gamme jamais ouverte dans le graphe) est placée par la
disposition automatique.

## Fonctions

| Fonction | Détail |
|---|---|
| Nœuds | code, libellé, SAM, type de machine, bande de couleur par **famille de machines**, étiquette de **zone** (couleur de zone du plan) |
| Disposition automatique | niveaux par plus long chemin (nombre d'arcs), ordre dans chaque niveau par **barycentres** (4 passes descente / montée) — même algorithme que le Process Flow ; déterministe |
| Navigation | déplacement (glisser le fond, molette), zoom (pincer, molette, + / −), **cadrer** (F, double-tap) |
| Nœuds | glisser un nœud ou la sélection ; sélection multiple (Maj / Ctrl + clic, appui long au toucher, rectangle Maj + glisser ou bouton « sélection par zone » au toucher, Ctrl+A) |
| Liens | **glisser depuis la poignée** (rond à droite d'un nœud) vers une autre opération ; toucher un lien pour le sélectionner ; Suppr pour supprimer lien ou opérations |
| Cycles | un lien qui fermerait un cycle est **refusé**, avec le chemin (« A → B → D → A ») ; une gamme importée qui contient déjà un cycle est signalée et ses liens sont en rouge |
| Liens redondants | lien `u → v` déjà impliqué par un autre chemin (réduction transitive) : tirets violets, compteur, explication quand il est sélectionné |
| Plus longue chaîne | chaîne la plus longue pondérée par les SAM, surlignée en orange : temps minimal de passage d'une pièce seule, même avec un nombre illimité de postes (ce n'est pas une borne du cycle) |
| Filtre / recherche | filtre par zone (les autres nœuds sont estompés, le cadrage suit) ; recherche par code ou libellé (Entrée centre la première opération trouvée) |
| Couleurs des postes | si la gamme a déjà été calculée : bouton « Couleurs des postes » (poste du dernier calcul, « P3 » sur le nœud) |
| Annuler / rétablir | 100 niveaux (Ctrl+Z, Ctrl+Y ou Ctrl+Maj+Z) ; liens, suppressions, déplacements, disposition |
| Export | PNG (×2) des opérations affichées |
| Lecture seule | rôle lecteur : navigation, sélection, recherche, export ; aucune modification |

Raccourcis (bureau) : Suppr / Retour arrière, Ctrl+Z, Ctrl+Y, Ctrl+A, Échap, F (cadrer),
L (disposition automatique), + / −.

## Exemples des packs (vérifiés par `test/precedence_graph_test.dart`)

| Exemple | Opérations | Liens | SAM total | Plus longue chaîne | Opérations de la chaîne | Liens redondants |
|---|---|---|---|---|---|---|
| Chemise homme (textile) | 21 | 24 | 16,50 min | **9,85 min** | 13 (OP010 → … → OP210) | 0 |
| Derby (chaussure) | 35 | 38 | 26,14 min | **21,22 min** | 27 (OP010 → … → OP350) | 0 |

## Choix technique : dessin maison plutôt que `vyuh_node_flow`

Le plan multi-industries proposait d'évaluer `vyuh_node_flow` (0.32.0, MIT, 4 cibles annoncées).
Retenu : **CustomPainter maison**, comme l'éditeur de plan et le Process Flow.

- **Dépendances** : le paquet apporte `mobx`, `flutter_mobx`, `equatable`, `json_annotation` et
  son propre modèle de graphe observable ; il faudrait doubler le modèle de la gamme et synchroniser
  les deux, alors que la colonne « précédents » doit rester la seule source de vérité.
- **Stabilité** : version 0.x (API qui change entre versions mineures) ; une mise à jour de Flutter
  pourrait bloquer la CI des 4 cibles.
- **Besoin propre au métier** : la disposition par niveaux / barycentres, le refus des cycles, les
  liens redondants, la plus longue chaîne et les couleurs de postes ne sont pas fournis ; ils sont
  dans `precedence_edit.dart` / `flow.dart` (Dart pur, testés) et partagés avec le Process Flow.
- **Coût** : environ 1 150 lignes (écran + moteur) sans nouvelle dépendance ; mêmes gestes et même rendu
  sur Windows, Linux, Web et Android (toucher et souris).

À réévaluer si l'on veut un éditeur de flux par blocs générique (sous-graphes, ports multiples,
minicarte) : `vyuh_node_flow` 1.x serait alors le premier candidat.

## Limites et suites

- Pas de regroupements (sous-ensembles repliables) ni de minicarte.
- Les positions ne sont pas synchronisées entre appareils (stockage local).
- Renommer une opération dans le tableau lui fait perdre sa position (replacée automatiquement).
- Les temps de séchage sans opérateur (chaussure) restent à modéliser (jumeau, P2).
