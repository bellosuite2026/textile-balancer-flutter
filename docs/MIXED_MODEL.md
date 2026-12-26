# Multi-variantes (mixed-model) et séquencement — lots P1-d et P2-a

Une ligne mixed-model fabrique plusieurs variantes d'un même produit (options d'un faisceau,
manches longues ou courtes d'une chemise…) mélangées sur les mêmes postes. L'affectation des
opérations aux postes est **commune** à toutes les variantes ; la charge d'un poste change donc
d'une unité à l'autre.

Code : `lib/engine/mixed_model.dart` et `lib/engine/variant_balance.dart` (Dart pur,
déterministe), import `lib/engine/routing_import.dart` ([IMPORT_GAMME_CABLAGE.md](IMPORT_GAMME_CABLAGE.md)), écrans
`lib/features/gamme/variants_editor.dart` et `lib/features/results/mixed_model_view.dart`,
tests `test/mixed_model_test.dart`, `test/mixed_model_widget_test.dart`,
exemples `test/support/mixed_samples.dart`.

## Modèle de données

| Élément | JSON | Rôle |
|---|---|---|
| `Problem.variants` | `variants: [{id, name, demand}]` | variantes et demande de la période (quantité ou %, seule la proportion compte) |
| `Operation.variantTimes` | `variant_times: {id: temps}` | temps de l'opération par variante ; **0 = non faite** ; variante absente = `duration` |
| `Operation.duration` | `duration` | pour une gamme multi-variantes : **temps moyen pondéré** (recalculé à l'enregistrement) |
| `Problem.mixedModelMode` | `mixed_model_mode` | `average` (défaut, « Moyenne ») ou `variant` (« Par variante ») ; écrit seulement si ≠ défaut |
| `Problem.variantTolerance` | `variant_tolerance` | charge maximale d'une variante en part de la cadence (1,0 défaut ; 1,1 = poste mobile) |

- Rétrocompatible : une gamme sans variante n'écrit ni `variants` ni `variant_times` ; son JSON,
  son équilibrage et ses résultats sont inchangés (chemise 13 postes / 1,500 / 84,60 %, derby
  31 postes / 70,3 %).
- Enregistré sur l'appareil avec la gamme et transporté par l'export / import JSON de la gamme.
  L'API serveur ignore les deux champs (Pydantic, champs supplémentaires ignorés) et équilibre
  sur `duration`, c'est-à-dire sur les temps pondérés.
- Le graphe de précédences est celui de la gamme : c'est le graphe **joint** de toutes les
  variantes (une opération absente d'une variante y a un temps 0).

## Équilibrage

1. **Temps pondérés** : t̄ᵢ = Σᵥ qᵥ·tᵢᵥ, qᵥ = demandeᵥ / Σ demandes.
2. **MMALBP-1** (`solveMixedModel`) : RPW existant (stations multi-machines, partage, ouvriers)
   sur les temps pondérés à la cadence demandée — équilibrage « horizontal » sur la moyenne.
3. **Contrôle par variante** (`analyzeMixedModel`, utilisable aussi sur un résultat CP-SAT
   serveur) : charge de chaque variante sur chaque poste (parts d'opérations partagées au
   prorata, postes dédoublés divisés, temps de changement de machine reportés sur toutes les
   variantes), puis :
   - rendement pondéré = contenu pondéré / (opérateurs × cadence) et rendement par variante ;
   - surcharge et attente maximales par variante, indice de lissage par variante
     √Σ(max − charge)², écart horizontal moyen Σ qᵥ·|chargeᵥ − charge pondérée| / N ;
   - **postes en surcharge** : une variante dépasse cadence × tolérance (1,0 par défaut ; 1,1
     pour un poste mobile comme la contrainte CT7 du modèle câblage) → renfort ou débordement.
4. **MMALBP-2** (`minCycleForStations`, paramètre `mode`) : plus petite cadence pour laquelle
   l'équilibrage tient en N postes (dichotomie, précision relative 10⁻³).

### Mode « Par variante » (P2-a, `solveVariantAware`)

Le mode « Moyenne » équilibre sur t̄ puis contrôle : un poste peut tenir en moyenne et déborder
pour une variante (poste 5 du faisceau : 0 s en BASE, 67 s en CONF/PREM). Le mode « Par variante »
impose la contrainte pendant l'affectation :

1. **Opérations trop longues** (mode `share`) : r = max(t̄ / c, maxᵥ tᵥ / (tol × c)) ; si r > 1,
   l'opération est découpée en ⌊r⌋ parts pleines + un reliquat, temps de chaque variante au prorata
   (mêmes précédents) ; mode `parallel` : poste dédoublé (⌈r⌉ opérateurs).
2. **Construction** poste par poste (comme RPW) : une candidate n'entre dans le poste que si
   Σ t̄ ≤ c **et**, pour chaque variante, Σ tᵥ ≤ tol × c (temps de changement de machine compris), avec
   le nombre maximal de types de machine et les sections strictes ; priorité : même machine, même
   section, puis la règle. Cinq départs : poids positionnel pondéré, poids positionnel sur maxᵥ tᵥ,
   t̄, nombre de successeurs, maxᵥ tᵥ.
3. **Recherche locale** sur chaque départ : (a) suppression de postes (vider un poste dans les postes
   compatibles de sa fenêtre de précédences, vers l'amont puis vers l'aval) ; (b) déplacements puis
   échanges d'opérations entre postes, en respectant précédences et capacités, au premier gain sur le
   critère lexicographique **opérateurs → plus forte surcharge par variante → surcharge totale →
   lissage Σᵥ qᵥ Σₚ chargeₚᵥ²** ; jusqu'à stabilité (≤ 2 000 mouvements).
4. Meilleur départ au même critère → résultat `ResultOut` (solveur `RPW-VAR`, postes physiques et
   ouvriers affectés après coup comme RPW, KPI, contrôle des précédences), puis contrôle par variante
   à la tolérance de la gamme.

Une gamme mono-modèle est toujours équilibrée par RPW (résultats identiques quel que soit le mode).
Le calcul local (« Nouveau calcul ») suit le mode de la gamme ; le calcul CP-SAT serveur ignore le
mode (il équilibre sur t̄) et reçoit le contrôle par variante a posteriori.

## Séquencement

- **Demande de la période** : demandes des variantes arrondies ; **plus petit lot répétable**
  = demande / PGCD (600/420/180 → 10/7/3).
- **Poursuite d'objectif (Goal Chasing, Toyota)** (`sequenceGoalChasing`) : au rang k, on lance
  la variante qui minimise Σ postes (charge cumulée + chargeᵥ − k × charge moyenne)² ; égalité :
  plus grand reste à produire puis ordre des variantes. Sans analyse, la même règle lisse les
  quantités (taux de production). Le lot est répété pour couvrir la demande.
- **Simulation** (`simulateSequence`) : chaque poste reçoit une unité par cadence ; l'opérateur
  commence quand il a fini l'unité précédente et peut déborder jusqu'à cadence × 1,10 ; au-delà,
  le reste est du **travail en renfort**. On compare la séquence lissée à l'**ordre par lots**
  (toutes les unités d'une variante, puis la suivante) : renfort total, débordement maximal,
  unités aidées, surcharge cumulée par poste.

## Chiffres de référence (tests)

**Faisceau de porte avant FPA-01** (exemple fictif du modèle de collecte câblage : 20
opérations, BASE 600 / CONF 420 / PREM 180 par jour, takt 45 s) :

| | BASE | CONF | PREM | pondéré |
|---|---|---|---|---|
| part du mix | 50 % | 35 % | 15 % | |
| contenu (s) | 338 | 409 | 458 | **380,85** (⌈380,85/45⌉ = 9 opérateurs minimum) |
| rendement (10 postes) | 75,11 % | 90,89 % | 101,78 % | **84,63 %** |

- **Moyenne** (RPW pondéré) : **10 postes** (borne 9). Surcharges : poste 2 PREM 62 s (+17), poste 4
  PREM 57 s (+12), poste 5 CONF et PREM 67 s (+22 ; le poste 5 regroupe pré-assemblage et
  rétroviseur, absents de BASE). Toujours en surcharge à 110 %.
- **Par variante 100 %** : **11 postes, aucune surcharge**, rendement pondéré 76,94 % (BASE 68,28 %,
  CONF 82,63 %, PREM 92,53 %), charge max 45 s pour chaque variante, écart horizontal 4,10 s (4,74 en
  Moyenne). 11 est l'optimum (⌈458 / 45⌉ = 11 pour PREM ; 10 postes infaisables, vérifié par CP-SAT
  hors application).
- **Par variante 110 %** (CT7) : 11 postes aussi (10 infaisables à 49,5 s), dépassement de la cadence
  ≤ CONF +2 s, PREM +3 s, aucun poste au-delà de 49,5 s.

| FPA-01, takt 45 s | postes | rendement pondéré | surcharges (> 45 s) |
|---|---|---|---|
| Moyenne | 10 | 84,63 % | P2 PREM +17, P4 PREM +12, P5 CONF +22, P5 PREM +22 |
| Par variante 100 % | 11 | 76,94 % | aucune |
| Par variante 110 % | 11 | 76,94 % | ≤ +3 s (tolérées, < 49,5 s) |

- MMALBP-2 : 9 postes → cadence minimale ≈ 50,0 s en Moyenne (avec surcharges) ; Par variante :
  11 postes → 45 s, 10 postes → **55 s** (optimum CP-SAT).
- Séquence 10:7:3 : `CONF BASE CONF BASE PREM BASE CONF BASE CONF BASE PREM BASE BASE CONF CONF
  BASE PREM BASE BASE CONF` → renfort **239,5 s** pour 20 faisceaux contre **293,5 s** par lots
  (poste 5 : 179,5 s contre 215,5 s).

**Chemise manches longues / courtes** (gamme chemise du manuel, ML 60 % / MC 40 % ; en MC :
manche 1,20 au lieu de 2,20 min, emboîtage 0,95 au lieu de 1,10, bas de manche 0,40 au lieu de
0,65) : 15,94 min pondérées, **13 postes** à 1,5 min, rendement pondéré **81,74 %** (ML 84,62 %,
MC 77,44 %), **poste 7** surchargé en ML (+0,333 min) ; séquence ML:3 MC:2 → `ML MC ML MC ML`,
renfort 0,55 min contre 0,85 par lots. **Par variante** : **13 postes**, même rendement 81,74 %,
**aucune surcharge** (la manche ML 2,20 min est partagée sur deux postes au prorata ; lissage ML
1,14 au lieu de 2,34) ; à 110 % : 13 postes, ML ≤ +0,15 min.

## Écrans

- Éditeur de gamme, onglet **Variantes** : ajouter / supprimer une variante, code, désignation,
  demande, part du mix ; tableau opérations × variantes (0 = non faite) avec le moyen pondéré ;
  **mode d'équilibrage** (Moyenne / Par variante) et **tolérance** (100 % / 110 %), enregistrés avec la
  gamme ; bouton **Équilibrer et contrôler** (aperçu sans enregistrer, avec la comparaison des deux
  modes : postes et postes en surcharge).
- Liste des gammes : **Importer gamme câblage (.xlsx)** (modèle de collecte, voir
  [IMPORT_GAMME_CABLAGE.md](IMPORT_GAMME_CABLAGE.md)).
- Résultat d'un calcul d'une gamme multi-variantes : carte **Multi-variantes** (rendements, barres
  par variante et par poste avec la cadence, surcharges, séquence de lancement, comparaison
  séquence lissée / lots).

## Limites et suite

- Mode Par variante : heuristique (pas de preuve d'optimalité dans l'application ; optimum atteint sur
  FPA-01) ; les postes physiques et compétences sont affectés après coup (manques signalés, pas
  évités) ; les affectations imposées / interdites et groupes « même poste » ne sont pas pris en compte
  (comme RPW) ; la cadence minimale du bouton « Nouveau calcul » reste en RPW pondéré. Pénalité
  d'équilibre horizontal non réglable (le lissage par variante en tient lieu).
- CP-SAT mixed-model côté serveur (variables d'affectation communes, contrainte de charge maximale
  par variante) : hors de ce lot.
- Opération partagée entre deux postes : charge par variante répartie au prorata du temps pondéré
  (approximation).
- Simulation de séquence simplifiée (fenêtre fixe de 10 %, pas de déplacement de l'opérateur ni de
  longueur de poste réelle) ; séquence non éditable à la main et pas encore branchée au DES ni au
  jumeau.
- Pas encore de tâches conditionnées par options (ET/OU/NON) ni de takt par variante.
