# Multi-variantes (mixed-model) et séquencement — lot P1-d

Une ligne mixed-model fabrique plusieurs variantes d'un même produit (options d'un faisceau,
manches longues ou courtes d'une chemise…) mélangées sur les mêmes postes. L'affectation des
opérations aux postes est **commune** à toutes les variantes ; la charge d'un poste change donc
d'une unité à l'autre.

Code : `lib/engine/mixed_model.dart` (Dart pur, déterministe), écrans
`lib/features/gamme/variants_editor.dart` et `lib/features/results/mixed_model_view.dart`,
tests `test/mixed_model_test.dart`, `test/mixed_model_widget_test.dart`,
exemples `test/support/mixed_samples.dart`.

## Modèle de données

| Élément | JSON | Rôle |
|---|---|---|
| `Problem.variants` | `variants: [{id, name, demand}]` | variantes et demande de la période (quantité ou %, seule la proportion compte) |
| `Operation.variantTimes` | `variant_times: {id: temps}` | temps de l'opération par variante ; **0 = non faite** ; variante absente = `duration` |
| `Operation.duration` | `duration` | pour une gamme multi-variantes : **temps moyen pondéré** (recalculé à l'enregistrement) |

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
4. **MMALBP-2** (`minCycleForStations`) : plus petite cadence pour laquelle le RPW pondéré tient
   en N postes (dichotomie, précision relative 10⁻³).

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

- RPW pondéré : **10 postes** (borne 9). Surcharges : poste 2 PREM 62 s (+17), poste 4 PREM 57 s
  (+12), poste 5 CONF et PREM 67 s (+22 ; le poste 5 regroupe pré-assemblage et rétroviseur,
  absents de BASE). Toujours en surcharge à 110 %.
- MMALBP-2 : 9 postes → cadence minimale ≈ 50,0 s.
- Séquence 10:7:3 : `CONF BASE CONF BASE PREM BASE CONF BASE CONF BASE PREM BASE BASE CONF CONF
  BASE PREM BASE BASE CONF` → renfort **239,5 s** pour 20 faisceaux contre **293,5 s** par lots
  (poste 5 : 179,5 s contre 215,5 s).

**Chemise manches longues / courtes** (gamme chemise du manuel, ML 60 % / MC 40 % ; en MC :
manche 1,20 au lieu de 2,20 min, emboîtage 0,95 au lieu de 1,10, bas de manche 0,40 au lieu de
0,65) : 15,94 min pondérées, **13 postes** à 1,5 min, rendement pondéré **81,74 %** (ML 84,62 %,
MC 77,44 %), **poste 7** surchargé en ML (+0,333 min) ; séquence ML:3 MC:2 → `ML MC ML MC ML`,
renfort 0,55 min contre 0,85 par lots.

## Écrans

- Éditeur de gamme, onglet **Variantes** : ajouter / supprimer une variante, code, désignation,
  demande, part du mix ; tableau opérations × variantes (0 = non faite) avec le moyen pondéré ;
  bouton **Équilibrer et contrôler** (aperçu sans enregistrer).
- Résultat d'un calcul d'une gamme multi-variantes : carte **Multi-variantes** (rendements, barres
  par variante et par poste avec la cadence, surcharges, séquence de lancement, comparaison
  séquence lissée / lots).

## Limites et suite (P2)

- L'affectation est faite sur la moyenne puis contrôlée : un RPW conscient des variantes (ou CP-SAT
  avec variables d'affectation communes et contrainte de charge maximale par variante) éviterait
  des postes comme le poste 5 du faisceau (0 s en BASE, 67 s en CONF/PREM).
- Opération partagée entre deux postes : charge par variante répartie au prorata du temps pondéré
  (approximation).
- Simulation de séquence simplifiée (fenêtre fixe de 10 %, pas de déplacement de l'opérateur ni de
  longueur de poste réelle) ; séquence non éditable à la main et pas encore branchée au DES ni au
  jumeau.
- Pas encore de tâches conditionnées par options (ET/OU/NON), de takt par variante ni d'import du
  modèle de collecte câblage (onglets Variantes / Operations).
