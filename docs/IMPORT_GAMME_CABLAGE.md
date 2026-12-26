# Import d'une gamme câblage multi-variantes — lot P2-a

Bouton **Importer gamme câblage (.xlsx)** de la liste des gammes : crée une gamme multi-variantes
(opérations, précédences, temps par variante, demande, takt) à partir du **modèle de collecte
câblage** (`Modele_collecte_gamme_cablage.xlsx`) ou d'un **CSV « matrice »**. La gamme s'ouvre dans
l'éditeur ; le message de confirmation liste les remarques (takt, contrainte lue, onglets ignorés).

Code : `lib/engine/routing_import.dart` (analyse, Dart pur), `lib/data/importers.dart`
(`importCablingRouting`), `lib/data/xlsx_reader.dart` (lecture .xlsx), tests
`test/routing_import_test.dart`, exemple `test/fixtures/cablage/Modele_collecte_gamme_cablage.xlsx`.

## Classeur .xlsx (modèle de collecte)

Les onglets sont reconnus par leur nom (sans accents ni casse, préfixe), les colonnes par leur
en-tête (première ligne contenant « Id » / « Code variante » ; la ligne de titre au-dessus est
ignorée). Les autres colonnes sont ignorées.

| Onglet | Colonnes lues | Règles |
|---|---|---|
| **Variantes** | `Code variante` (obligatoire), `Description / options`, `Volume / jour` ou à défaut `% du mix` | une ligne par variante ; demande = volume (ou % ; 0,6 ou 60) ; seule la proportion compte. Onglet absent → gamme mono-modèle |
| **Operations** | `Id`, `Libellé de l'opération`, `Temps standard`, `Unité`, `Précédents (Id ; Id)`, `Variante(s) concernée(s)`, `Temps spécifique par variante` | `Id` unique ; précédents séparés par « ; » ; variantes « TOUTES » ou codes « CONF;PREM » (0 pour les autres) ; temps spécifiques « CONF=34;PREM=40 » ; unité « s/… », « min/… » ou « TMU » convertie |
| **Synthese** (ou tout onglet) | ligne `Takt (…)` avec une valeur, sinon `Temps d'ouverture par équipe (min)` × `Nombre d'équipes / jour` × 60 / Σ volumes | takt en secondes par unité ; une formule sans valeur enregistrée est recalculée ainsi |
| **Contraintes** | ligne dont le type contient « Takt par variante » | passe la gamme en mode **Par variante** ; un pourcentage ≥ 100 dans la description (« 110 % du takt ») devient la tolérance, appliquée à toutes les variantes |

Non importés pour l'instant (remarque affichée) : `Postes_Ressources`, `Operateurs_Competences`,
les autres contraintes (position de planche, regroupement, ressource fixe, ergonomie), les colonnes
Type de poste, Poste / ressource, Système de temps, Outil, Compétence, Zone planche, Ergonomie.

**Unité de temps** : la gamme est créée dans l'unité de l'atelier (pack actif) : secondes, ou minutes
pour le textile (45 s → 0,75 min). Un temps « par lot » est signalé (à ramener à l'unité).

**Exemple FPA-01** (onglets du modèle) : 3 variantes BASE 600 / CONF 420 / PREM 180, 20 opérations,
takt calculé 450 min × 2 / 1 200 = **45 s**, contrainte CT7 → Par variante, tolérance 110 %.
Résultats : voir [MIXED_MODEL.md](MIXED_MODEL.md) (Moyenne 10 postes avec 4 surcharges ; Par
variante 11 postes sans surcharge).

## CSV « matrice » (.csv, séparateur « ; » ou « , »)

```
Id;Libellé;Précédents;BASE;CONF;PREM
#DEMANDE;;;600;420;180
#TAKT;45
OP10;Coupe-dénudage-sertissage;;18;18;18
OP50;Pré-assemblage lève-vitre;OP10,OP20;0;25;25
```

- Colonnes `Id`, `Précédents` (obligatoires), `Libellé` (facultatif), puis **une colonne de temps
  par variante** (en-tête = code de la variante ; 0 = non faite). Une colonne `Temps` seule = gamme
  mono-modèle.
- Ligne `#DEMANDE` : demande par variante ; ligne `#TAKT` : takt (dans l'unité des temps) ; les
  autres lignes commençant par `#` sont des commentaires. Précédents séparés par « , » (ou « ; » avec
  un séparateur « , »).

## Erreurs (message affiché, import annulé)

| Cas | Message (extrait) |
|---|---|
| onglet Operations absent | `Onglet « Operations » introuvable (onglets lus : …)` |
| colonne absente | `Onglet « Operations » : colonne(s) « Temps standard » introuvable(s).` |
| temps vide ou négatif | `Onglet « Operations », ligne 7 (OP50) : temps standard manquant ou invalide.` |
| identifiant en double | `… : identifiant en double.` |
| variante inconnue | `… : variante inconnue « C ».` |
| temps spécifique illisible | `… : temps spécifique illisible « B:12 » (format CODE=temps).` |
| précédent inconnu | `Opération OP1 : précédent inconnu « OP9 ».` |
| cycle | `Cycle dans les précédences : OP1 → OP3 → OP2 → OP1.` |
| takt introuvable | `Takt introuvable : ajoutez une ligne « Takt (s / faisceau) » …` |
| fichier illisible / autre format | `Fichier .xlsx illisible …` / `Format attendu : .xlsx … ou .csv …` |
| CSV sans `#DEMANDE` / `#TAKT` | `CSV : ligne « #DEMANDE » … introuvable.` |

## Lecture .xlsx

Le paquet `excel` (déjà utilisé pour l'export et l'import SAM) échoue sur les classeurs écrits par
openpyxl ou LibreOffice, dont le modèle de collecte (« Null check operator used on a null value »),
et ne rend pas la valeur enregistrée des formules. `xlsx_reader.dart` lit directement le XML
(feuilles, chaînes partagées, valeurs en cache des formules) avec `archive` et `xml`, deux paquets
purs Dart déjà présents comme dépendances d'`excel` (aucun nouveau paquet téléchargé). L'import SAM
existant garde `excel`.
