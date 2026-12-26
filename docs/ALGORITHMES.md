# Algorithmes d'équilibrage dans l'application (lot P2-c)

L'application expose le catalogue d'algorithmes du serveur (`GET /v1/algorithms`, voir
`docs/ALGORITHMES.md` du dépôt serveur). **Par défaut rien ne change** : la méthode proposée reste
RPW, calculé sur l'appareil, et CP-SAT garde son calcul serveur enregistré (file d'attente).

## Où

**Nouveau calcul → 3. Calcul → Méthode** (on y arrive aussi par « Enregistrer et calculer » de l'éditeur
de gamme). La liste contient RPW, CP-SAT puis les algorithmes du catalogue, avec la mention « (serveur) ».

Pour l'algorithme choisi :

- description courte en français, arabe ou anglais (langue de l'application), type de problème
  (SALBP-1, ULBP, MMALBP, TALBP…), méthode, secteurs (textile, câblage, électronique, automobile…) et
  « sur cet appareil » / « serveur » ;
- **paramètres générés depuis le schéma du serveur** : entier, réel (virgule acceptée), liste de choix
  (mode 1 / 2 / E, moyenne / par variante, cp_sat / rpw), case à cocher. Champ vide = défaut du
  serveur. Bornes min / max contrôlées avant l'envoi (message en français). Les paramètres de type
  liste ou dictionnaire (variantes, temps par variante, côtés) viennent de la gamme ;
- **ligne bilatérale (`two_sided`)** : tableau « Côté de chaque opération » (G gauche, D droite,
  G/D ou — indifférent), enregistré avec la gamme. L'éditeur de gamme affiche alors une colonne
  « Côté » dans le tableau des opérations (seulement si au moins une opération a un côté).

Les algorithmes du catalogue équilibrent à la cadence cible (objectif « Équilibrer ») ; « Trouver la
cadence minimale » reste réservé à RPW et CP-SAT.

## Catalogue, cache et hors ligne

- Le catalogue est rechargé depuis le serveur à l'ouverture de « Nouveau calcul » (en ligne), puis gardé
  en cache sur l'appareil. Sans réseau ni cache : liste de repli intégrée (copie du catalogue P2-b).
- Hors ligne ou en mode local : seuls **RPW** et les modes multi-variantes de l'appareil (**Moyenne** /
  **Par variante**, onglet Variantes) sont utilisables ; les algorithmes serveur sont grisés et un message
  l'explique.

## Calcul et historique

- Algorithme du catalogue : `POST /v1/algorithms/run` avec la gamme complète (variantes,
  `variant_times`, `mixed_model_mode`, `variant_tolerance`, `operations[].side`) et les paramètres.
- Le calcul est enregistré dans l'historique de l'appareil avec `algorithm`, `params` et les données
  propres à l'algorithme (`extra`), puis copié dans l'historique de l'atelier par
  `POST /v1/orgs/{org}/runs` avec `algorithm` + `params` (le serveur recalcule et stocke dans
  `runs.params.algorithm` / `algorithm_params`, sans migration). La gamme complète est toujours envoyée
  (la gamme enregistrée sur le serveur n'a ni variantes ni côtés).
- L'historique affiche le nom de l'algorithme (local et cloud).

## Résultats

- Carte **Algorithme** : nom, statut (`OPTIMAL`, `FEASIBLE`, `INFEASIBLE_CONSTRAINTS`…), temps de
  calcul, paramètres utilisés, nombre de positions (bilatéral).
- **Ligne en U** : schéma à deux rangées (aller en haut de gauche à droite, retour en bas) et ordre de
  passage complet. Le serveur ne renvoie que les opérations de chaque poste : le côté aller / retour est
  reconstitué à partir des précédences (une opération passe au retour si un de ses précédents est plus
  loin dans le U).
- **Ligne bilatérale** : tableau position / côté (gauche, droite) / poste / opérations / fin / attente.
- **Multi-variantes (`mixed_model`)** : la carte Multi-variantes existante, alimentée par l'analyse et
  la séquence du serveur (`extra.analysis`, `extra.sequencing`) ; mode et tolérance réellement utilisés.

## Comparaison

Bouton **Comparer des algorithmes** (Nouveau calcul) : 2 à 4 algorithmes, même gamme et même cadence,
paramètres par défaut, rien n'est enregistré. Tableau : postes, cycle réel, rendement, lissage, temps,
statut ; meilleure ligne = moins de postes, puis meilleur rendement, puis meilleur lissage. RPW est
calculé sur l'appareil, les autres sur le serveur.

Exemple (serveur de production, 26/12/2026) — chemise homme, cadence 1,50 min, postes et ouvrières de
l'exemple :

| Algorithme | Postes | Cycle réel | Rendement | Lissage | Temps |
|---|---|---|---|---|---|
| RPW (appareil) | 16 | 1,500 | 68,8 % | 2,32 | < 0,1 s |
| Ligne en U (ULBP) | **12** | 1,500 | **91,7 %** | 0,60 | 8,3 s |
| COMSOAL | 16 | 1,500 | 68,8 % | 2,28 | 10,2 s |

Les trois signalent des postes physiques manquants (statut « contraintes non respectées ») ; la ligne en
U est un modèle « opérations seules » : machines et ouvrières sont affectées après coup.

Multi-variantes FPA-01 (faisceau de porte, cadence 45 s), `mixed_model` mode par variante via le
serveur : **11 postes, rendement pondéré 76,9 %, OPTIMAL, 1,0 s**, aucune surcharge, séquence lissée
de 20 unités (BASE 10, CONF 7, PREM 3).

## Code et tests

- `lib/data/algorithms.dart` : catalogue (lecture, repli, textes fr/ar/en), formulaire
  (`coerceParams`), requête, lecture des résultats (U, bilatéral, multi-variantes), comparaison.
- `lib/features/calcul/algorithm_panel.dart`, `compare_screen.dart`,
  `lib/features/results/algorithm_view.dart`.
- Tests : `test/algorithms_test.dart`, `test/algorithms_widget_test.dart` ; réponses réelles du serveur
  dans `test/fixtures/api/algorithms/`.

## Limites

- Ordre aller / retour de la ligne en U reconstitué côté application (cohérent avec les précédences,
  pas forcément identique au choix interne du solveur quand les deux sont possibles).
- Comparaison avec les paramètres par défaut de chaque algorithme.
- Pas de mode « cadence minimale » pour les algorithmes du catalogue ; pas d'import des côtés depuis
  Excel (saisie dans l'application).
