/// Moteur d'équilibrage hors ligne (Dart pur : aucune dépendance Flutter).
///
/// - `models.dart` : modèle de données = schémas de l'API.
/// - `rpw.dart` : solveur RPW (multi-machines, partage, ouvriers) + cadence minimale.
/// - `mixed_model.dart` : multi-variantes (MMALBP sur temps pondérés, charge par variante, séquencement).
/// - `diagnostics.dart` : diagnostic avant calcul, validation, KPI.
/// - `resources.dart` : partage des opérations, postes, ouvriers (méthode hongroise).
/// - `simulation.dart` : simulation déterministe simple d'une ligne.
/// - `production.dart` : plan figé et tableau de bord de production.
/// - `parsers.dart` : import CSV (gamme SAM, postes, ouvriers).
/// - `variant_balance.dart` : équilibrage « Par variante » (cadence respectée par variante).
/// - `routing_import.dart` : import du modèle de collecte câblage (gamme multi-variantes).
library;

export 'diagnostics.dart';
export 'mixed_model.dart';
export 'models.dart';
export 'parsers.dart';
export 'plan_edit.dart';
export 'precedence_edit.dart';
export 'production.dart';
export 'pyfmt.dart';
export 'resources.dart';
export 'routing_import.dart';
export 'rpw.dart';
export 'simulation.dart';
export 'twin.dart';
export 'variant_balance.dart';
export 'workshop.dart';
