/// Bibliothèque de machines et zones du plan d'atelier.
///
/// Les données viennent du **pack métier actif** (`assets/packs/<id>/pack.json`, voir
/// docs/PACKS.md) ; le pack textile reprend à l'identique la bibliothèque générée depuis
/// `engine/machine_library.py` / `engine/workshop.py` (dépôt Python de référence).
/// Mètres : w = largeur (le long de la table), d = profondeur.
///
/// Le moteur reste en Dart pur : il lit [MachineLibrary.active], installée au démarrage
/// par le registre de packs (`lib/packs/`), et dans les tests par `test/flutter_test_config.dart`.
library;

class MachineSpec {
  final String type;
  final String label;
  final double w;
  final double d;
  final String machineType;
  final String category;
  final String shape;
  const MachineSpec(this.type, this.label, this.w, this.d, this.machineType, this.category, this.shape);
  bool get isWorkstation => machineType.isNotEmpty;
}

/// Bibliothèque d'équipements, zones et familles de repli d'un pack.
class MachineLibrary {
  const MachineLibrary({required this.machines, required this.zones, required this.families});
  final Map<String, MachineSpec> machines;
  final Map<String, String> zones;
  final Map<String, List<String>> families;

  static MachineLibrary? _active;

  /// Bibliothèque du pack actif (lève une erreur explicite si aucun pack n'est chargé).
  static MachineLibrary get active =>
      _active ?? (throw StateError('Aucun pack métier chargé : appeler PackRegistry.load() au démarrage.'));
  static bool get installed => _active != null;
  static void install(MachineLibrary lib) => _active = lib;
}

/// Machines du pack actif, indexées par type.
Map<String, MachineSpec> get machineCatalog => MachineLibrary.active.machines;

/// Zones du plan d'atelier (id → libellé) du pack actif.
Map<String, String> get workshopZones => MachineLibrary.active.zones;

/// Familles interchangeables quand le type exact manque (repli signalé).
Map<String, List<String>> get machineFamilies => MachineLibrary.active.families;
