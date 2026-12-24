import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../../engine/engine.dart';
import '../../packs/industry_pack.dart';
import '../../packs/pack_registry.dart';

/// Exemple embarqué d'un pack (`operation_catalogue.samples.<id>`) : gamme, postes et
/// ouvriers au format CSV de l'application, plus le nom et la cadence cible proposés.
class PackSample {
  const PackSample({
    required this.id,
    required this.name,
    required this.targetCycle,
    required this.sam,
    this.stations,
    this.workers,
  });

  final String id;
  final LocalizedText name;
  final double targetCycle;
  final String sam;
  final String? stations;
  final String? workers;

  /// Exemples déclarés par un pack (ordre du fichier). Entrées incomplètes ignorées.
  static List<PackSample> of(IndustryPack p) {
    final s = p.operationCatalogue['samples'];
    if (s is! Map) return const [];
    return [
      for (final e in s.entries)
        if (e.value is Map && (e.value as Map)['sam'] is String)
          PackSample(
            id: '${e.key}',
            name: (e.value as Map)['name'] is Map
                ? LocalizedText(((e.value as Map)['name'] as Map).cast<String, String>())
                : LocalizedText({'fr': '${e.key}'}),
            targetCycle: ((e.value as Map)['target_cycle'] as num?)?.toDouble() ?? 1.0,
            sam: (e.value as Map)['sam'] as String,
            stations: (e.value as Map)['stations'] as String?,
            workers: (e.value as Map)['workers'] as String?,
          ),
    ];
  }

  /// Problème d'équilibrage à partir des textes CSV déjà lus (Dart pur, testable).
  Problem toProblem({required String sam, String? stations, String? workers, String lang = 'fr'}) => Problem(
        name: name.resolve(lang),
        targetCycleTime: targetCycle,
        operations: parseSamCsv(sam),
        workstations: stations == null ? null : parseWorkstationsCsv(stations),
        workers: workers == null ? null : parseWorkersCsv(workers),
      );

  Future<Problem> load({AssetBundle? bundle, String lang = 'fr'}) async {
    final b = bundle ?? rootBundle;
    return toProblem(
      sam: await b.loadString(sam),
      stations: stations == null ? null : await b.loadString(stations!),
      workers: workers == null ? null : await b.loadString(workers!),
      lang: lang,
    );
  }
}

/// Icône associée au pack (champ `icon`).
IconData packIcon(IndustryPack p) => switch (p.icon) {
      'checkroom' => Icons.checkroom,
      'hiking' => Icons.hiking,
      _ => Icons.factory_outlined,
    };

/// Premier exemple du pack actif (exemple chemise pour le textile, derby pour la chaussure).
Future<Problem> loadActivePackExample({PackController? packs}) async {
  final c = packs ?? PackController.instance;
  final samples = PackSample.of(c.active);
  if (samples.isEmpty) return loadChemiseExample();
  return samples.first.load(lang: c.language);
}

/// Exemple « chemise homme » du manuel : 21 opérations (SAM 16,50 min),
/// 14 postes, 19 ouvriers. Cadence 1,5 min → N_min = 11.
Future<Problem> loadChemiseExample() async {
  final sam = await rootBundle.loadString('assets/samples/exemple_chemise_SAM.csv');
  final postes = await rootBundle.loadString('assets/samples/exemple_chemise_postes.csv');
  final ouvriers = await rootBundle.loadString('assets/samples/exemple_chemise_ouvriers.csv');
  return Problem(
    name: 'Chemise homme (exemple)',
    targetCycleTime: 1.5,
    operations: parseSamCsv(sam),
    workstations: parseWorkstationsCsv(postes),
    workers: parseWorkersCsv(ouvriers),
  );
}
