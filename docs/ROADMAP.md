# Feuille de route

## Phase 1 — livrée

- Moteur RPW en Dart, à parité avec le moteur Python de référence (tests de parité).
- Modes local (hors ligne) et cloud, stockage local, import / export CSV et Excel.
- Écrans : gammes, calcul, résultats + Yamazumi, simulation simple, suivi de production,
  historique, réglages.
- Builds Windows, Linux, Web et Android en intégration continue ; déploiement Web.

## Phase 2 — lot 1 livré (novembre 2026)

Section **Analyse** de l'application (et boutons depuis un résultat de calcul) :

- [x] **Jumeau numérique 2D** : ligne animée (paquets, encours, goulot, ouvrières),
  dispositions ligne / U / libre / plan, trois scénarios « et si » comparés, réel vs simulé ;
  moteur Dart à parité avec `engine/simulation.py` (hors ligne), API `/simulate` en ligne.
- [x] **Plan d'atelier** : grille, murs, allées, zones, poteaux, portes ; bibliothèque des
  machines du catalogue serveur ; glisser-déposer, rotation ; liaison machine ↔ station ;
  fond image calibré (2 points + distance) ; stockage local + synchronisation.
- [x] **Process Flow** (local, hors ligne) : graphe des précédences par niveaux (plus long
  chemin), nœuds code / libellé / SAM / machine, zoom et déplacement, couleurs par station et
  goulot depuis un résultat, chemin critique, précédences inconnues et cycles signalés,
  export PNG.
- [x] **Simulation détaillée via l'API** (en ligne) : scénarios (efficience, variabilité,
  pannes MTBF / MTTR, poste, paquets, absentéisme), réplications, intervalles de confiance à
  95 %, comparaison, production horaire, occupation des stations.
- [x] **Optimiseur Pareto** (en ligne) : objectifs de l'API (pièces / jour, coût minute,
  encours, marche + transport), contraintes (effectif, cadence), leviers ; front en tableau
  et nuage effectif × pièces / jour (couleur = occupation ou encours) ; solution recommandée
  et compromis équilibré ; « Appliquer » = simulation détaillée + implantation enregistrée.

## Phase 2 — lot 2 livré (novembre 2026)

Étude et choix des librairies : [LIBRAIRIES_2D_3D.md](LIBRAIRIES_2D_3D.md).

- [x] **Éditeur de plan à parité avec le web** : Sélection (multiple, encadrement, poignées
  taille / rotation, extrémités de mur), Main, Gomme, Mesure (distance, chaîne, surface,
  chemin à pied A*) et cotes gardées sur le plan, aimantation (grille réglable, extrémités de
  mur, points remarquables), murs obliques, portes dans l'axe du mur et issues, convoyeurs
  suspendus, bibliothèque glisser-déposer ; annuler / rétablir (100 étapes), copier / couper /
  coller, dupliquer, pivoter, aligner et répartir ; calques (visibilité, verrouillage) ;
  contrôles (chevauchements, allées étroites, issue manquante) ; import PNG / JPG / **PDF**
  (1re page) calibré et **DXF** → murs ; déplacer / opacité du fond ; raccourcis clavier
  (V H E M, Suppr, Ctrl+Z / Y / C / X / V / D / A, R, flèches, Entrée, Échap) ; vue 3D du plan.
- [x] **Jumeau numérique 3D** : moteur 3D logiciel (vector_math + Canvas, les 4 plateformes),
  machines simples / détaillées selon le catalogue, opératrices (au travail / disponibles),
  paquets en file, en travail et en transit, goulot en rouge, convoyeurs ; caméra orbitale
  (zoom, déplacement, vue de dessus, clavier) ; même chronologie et mêmes commandes que la 2D,
  bascule 2D / 3D.

## Phase 2 — reste à faire

### Visualisation
- Plan d'atelier : export PNG / PDF du plan, distance à l'issue la plus proche dans les
  contrôles, fond d'image synchronisé (Supabase Storage).
- Jumeau 3D « photo » (ombres, glTF) avec `flutter_scene` une fois Flutter GPU activé dans les
  quatre cibles (voir LIBRAIRIES_2D_3D.md §4) ; paquets suivant le convoyeur suspendu.
- Process Flow : éditeur de logique par blocs (type FlexSim) de l'application web
  (source, file, décision, lot…) et exécution par le moteur à événements discrets.

### Administration et données
- **Super admin** : gestion des organisations, des utilisateurs et des abonnements.
- **Exports PDF** générés sur l'appareil (fiches de poste, rapport d'équilibrage).
- **Conflits de synchronisation** : détection et écran de résolution quand un même élément
  est modifié hors ligne sur plusieurs appareils.

### Distribution
- **Installeurs Windows** : MSIX et Inno Setup, avec **signature de code**.
- **Android** : signature de release et publication sur le **Play Store**.

### Technique
- **Migration vers `material_ui`** (remplacement de `package:flutter/material.dart`, déprécié
  depuis Flutter 3.47) et des localisations Cupertino correspondantes.

## P1 — Noyau générique + packs métier (plan multi-industries)

Référence : plan multi-industries, phase P1 (« noyau générique + packs »). Détails techniques et
format des packs : [PACKS.md](PACKS.md).

- [x] **Lot P1-a — mécanisme de packs (décembre 2026)**
  - Modèle `IndustryPack` (id, version sémantique, noms fr/ar/en, vocabulaire, bibliothèque
    d'équipements, familles, zones, référence des catalogues d'opérations, KPI, réglages par
    défaut, drapeaux de fonctions), chargeur JSON validé (toutes les erreurs listées), schéma
    `docs/pack.schema.json`, registre et versions.
  - Pack **textile** extrait dans `assets/packs/textile/` (38 machines, 8 zones, 11 familles,
    catalogues, KPI, réglages) sans changement de comportement : tous les tests existants verts,
    exemple chemise RPW inchangé (13 postes, cycle 1,500, rendement 84,60 %).
  - Couche de vocabulaire `t(context, clé)` (pack actif + langue fr / ar en RTL / en) branchée
    sur la navigation, le tableau de bord, les gammes et l'éditeur de gamme ; liste des écrans
    restants dans PACKS.md.
  - « Secteur d'activité » et langue dans Atelier & compte ; pack mémorisé par atelier (côté
    client, y compris pour les ateliers cloud pour l'instant), pack chaussure en ébauche derrière
    `--dart-define=TLB_EXPERIMENTAL_PACKS=true`.
- [x] **Lot P1-b — pack chaussure + assistant de démarrage (décembre 2026)**
  - Pack **chaussure – maroquinerie** 1.0.0 stable (sélectionnable sans drapeau) : vocabulaire
    fr/ar/en (paire, tige, coupe, parage, piqûre, montage, finissage…), 34 machines + 4 équipements
    logistiques dessinés avec les formes 2D/3D existantes, 6 zones, familles, KPI, défauts (minutes,
    paquets de 12 paires).
  - Exemple **derby** (35 opérations, 26,14 min/paire, temps estimés et sourcés dans PACKS.md) avec
    postes et opérateurs : RPW à 1,2 min → 31 stations, rendement 70,3 %, ligne complète conforme ;
    équilibrée de bout en bout **en arabe** (critère d'acceptation P1, `test/chaussure_test.dart`).
  - **Assistant de démarrage** (secteur → langue → unités et cadence → exemple ou départ à zéro →
    résumé), ouvert sur un nouvel atelier et depuis Atelier & compte ; choix enregistrés.
  - Taille des paquets du pack appliquée (DES, jumeau) ; unité de temps affichée ; écran de résultat
    traduit ; schéma JSON des exemples ; validation par le schéma dans les tests.
  - Reste (reporté) : choix du pack et réglages de l'assistant **côté organisation (cloud)** — API et
    migration Supabase ; conversion des temps en secondes ; flux pièce à pièce ; temps de séchage
    sans opérateur ; relecture métier et arabe du pack chaussure.
- [x] **Lot P1-c — éditeur de graphe de précédences (décembre 2026)** — détails :
  [PRECEDENCES.md](PRECEDENCES.md)
  - Onglet **Graphe** de l'éditeur de gamme : nœuds (code, libellé, SAM, famille de machine, zone),
    disposition automatique par niveaux + barycentres (déterministe), déplacement / zoom / cadrage,
    nœuds déplaçables (positions enregistrées avec la gamme sur l'appareil), liens créés en glissant
    depuis la poignée, suppression, sélection multiple, annuler / rétablir, raccourcis clavier,
    toucher sur Android / web.
  - Liens qui créent un cycle **refusés** (chemin affiché), liens redondants signalés, plus longue
    chaîne en SAM (chemise 9,85 min, derby 21,22 min), filtre par zone, recherche, couleurs des
    postes du dernier calcul, export PNG.
  - Synchronisé avec la colonne « précédents » (seule source de vérité) : le calcul utilise les liens
    édités. Dessin maison (CustomPainter) plutôt que `vyuh_node_flow` (dépendances mobx, API 0.x).
  - Reste : regroupements repliables, minicarte, positions synchronisées entre appareils.
- [x] **Lot P1-d — multi-variantes (mixed-model) et séquencement (décembre 2026)** — détails :
  [MIXED_MODEL.md](MIXED_MODEL.md)
  - Variantes d'une gamme (code, désignation, demande de la période → part du mix) et temps de
    chaque opération par variante (0 = non faite) ; gamme mono-modèle inchangée ; enregistré sur
    l'appareil et dans l'export / import JSON (`variants`, `variant_times`).
  - MMALBP-1 : RPW existant sur les temps moyens pondérés, puis charge de chaque variante sur chaque
    poste, rendement pondéré et par variante, surcharges (renfort / débordement), lissage ;
    MMALBP-2 simple (cadence minimale pour N postes, dichotomie).
  - Séquencement : plus petit lot répétable + poursuite d'objectif (Goal Chasing) sur les charges de
    poste ; simulation du débordement (10 % de la cadence) comparée à l'ordre par lots.
  - Écrans : onglet **Variantes** de l'éditeur de gamme (aperçu « Équilibrer et contrôler ») et
    carte **Multi-variantes** des résultats ; vocabulaire fr/ar/en.
  - Chiffres : faisceau de porte FPA-01 (3 variantes, takt 45 s, 380,85 s pondéré) → 10 postes,
    84,63 % pondéré, surcharges aux postes 2, 4, 5 ; renfort 239,5 s (séquence lissée) contre
    293,5 s (lots) sur 20 faisceaux. Chemise ML/MC 60/40 → 13 postes, 81,74 %, poste 7 surchargé en ML.
  - Reste (P2) : ~~RPW conscient des variantes~~ (fait en P2-a), CP-SAT mixed-model côté serveur,
    tâches optionnelles par logique d'options (ET/OU/NON), takt par variante, séquence modifiable à la
    main et branchée au jumeau / DES.

## P2 — Multi-variantes + pack câblage (plan multi-industries)

- [x] **Lot P2-a — affectation par variante et import du modèle de collecte câblage (décembre 2026)**
  — détails : [MIXED_MODEL.md](MIXED_MODEL.md), [IMPORT_GAMME_CABLAGE.md](IMPORT_GAMME_CABLAGE.md)
  - Mode d'équilibrage **Par variante** (`mixed_model_mode: variant`, tolérance 100 % ou 110 %) : chaque
    variante tient dans cadence × tolérance sur chaque poste ; construction RPW à cinq règles de
    priorité + recherche locale (suppression de postes, déplacements, échanges) ; mode **Moyenne**
    (P1-d) conservé pour comparer ; mono-modèle inchangé (chemise 13 / 1,500 / 84,60 %, derby 31 /
    70,3 %). Calcul local selon le mode de la gamme.
  - Chiffres : FPA-01 à 45 s → **11 postes sans surcharge** (Moyenne : 10 postes, 4 surcharges ; 11 =
    optimum, vérifié hors application par CP-SAT) ; 110 % → 11 postes, dépassement ≤ CONF +2 s / PREM
    +3 s ; 10 postes par variante → cadence 55 s. Chemise ML/MC → 13 postes, 81,74 %, 0 surcharge.
  - Import **« Importer gamme câblage (.xlsx) »** (liste des gammes) : onglets Variantes, Operations,
    takt (Synthese), contrainte « takt par variante » ; aussi CSV « matrice » ; erreurs explicites ;
    lecteur .xlsx maison (archive + xml) car `excel` 4.0.x échoue sur les classeurs openpyxl / LibreOffice.
  - UI : mode et tolérance dans l'onglet Variantes (comparaison des deux modes), mode rappelé dans la
    carte Multi-variantes ; vocabulaire fr/ar/en.
  - Reste : CP-SAT mixed-model côté serveur ; contraintes du classeur (position de planche, regroupement,
    ressource fixe, ergonomie), onglets Postes_Ressources et Operateurs_Competences ; mode Par variante
    pour la cadence minimale (bouton du calcul) et contrôle des postes physiques / compétences pendant
    l'affectation ; pack câblage (vocabulaire, unité s), carrousel, takt par variante.
- [x] **Lot P2-b — catalogue d'algorithmes serveur** (dépôt serveur, `docs/ALGORITHMES.md`).
- [x] **Lot P2-c — algorithmes du serveur dans l'application (décembre 2026)** — détails :
  [ALGORITHMES.md](ALGORITHMES.md)
  - Choix de la méthode dans « Nouveau calcul » : RPW (défaut, appareil) et CP-SAT inchangés, puis LCR,
    Kilbridge & Wester, COMSOAL, recuit simulé, SALBP exact 1/2/E, ligne en U, multi-variantes,
    ligne bilatérale ; description fr/ar/en, secteurs, paramètres générés depuis le schéma du serveur ;
    catalogue en cache + liste de repli ; hors ligne : RPW et modes multi-variantes locaux seulement.
  - Résultats : algorithme, statut, temps ; ligne en U (schéma aller / retour) ; bilatéral (positions,
    côtés) ; multi-variantes avec l'analyse et la séquence du serveur. Comparaison de 2 à 4 algorithmes.
  - Côté G/D/indifférent par opération (colonne affichée seulement pour la ligne bilatérale).
  - Historique : `algorithm` + `params` enregistrés sur l'appareil et dans l'historique cloud
    (`POST /v1/orgs/{org}/runs`, champ JSON existant, sans migration).
  - Reste : cadence minimale avec les algorithmes du catalogue, côtés importés depuis Excel, ordre
    aller / retour renvoyé par le serveur, comparaison avec paramètres choisis.
- [ ] **Migration `material_ui` et `fl_chart` 1.x** (à faire pendant P1 pour ne toucher les
  écrans qu'une fois).
- [ ] **Export PDF sur l'appareil** (fiches de poste, rapport d'équilibrage), commun à tous les packs.
- [ ] Brancher le vocabulaire sur les écrans restants et embarquer une police arabe (voir PACKS.md).
