// Exemples multi-variantes pour les tests (docs/MIXED_MODEL.md).
import 'dart:io';

import 'package:textile_balancer_flutter/engine/engine.dart';

/// Faisceau de porte avant FPA-01 (exemple fictif du modèle de collecte câblage) :
/// 20 opérations, 3 variantes BASE 600 / CONF 420 / PREM 180 par jour, temps en
/// secondes, takt 45 s (2 × 450 min / 1 200 faisceaux).
Problem cablingDoor({double takt = 45}) {
  const all = ['BASE', 'CONF', 'PREM'];
  // id, temps std, précédents, variantes concernées, temps spécifiques
  const rows = <(String, double, String, List<String>, Map<String, double>)>[
    ('OP10', 18, '', all, {}),
    ('OP20', 12, '', all, {}),
    ('OP30', 15, '', all, {}),
    ('OP40', 8, '', ['PREM'], {}),
    ('OP50', 25, 'OP10;OP20', ['CONF', 'PREM'], {}),
    ('OP60', 40, 'OP10;OP20;OP30', all, {}),
    ('OP70', 45, 'OP60', all, {}),
    ('OP80', 15, 'OP40;OP70', ['PREM'], {}),
    ('OP90', 20, 'OP60', ['CONF', 'PREM'], {}),
    ('OP100', 22, 'OP90;OP50', ['CONF', 'PREM'], {}),
    ('OP110', 14, 'OP60', ['PREM'], {}),
    ('OP120', 42, 'OP70', all, {}),
    ('OP130', 30, 'OP80;OP100;OP110;OP120', all, {'CONF': 34, 'PREM': 40}),
    ('OP140', 25, 'OP120', all, {}),
    ('OP150', 18, 'OP140', all, {}),
    ('OP160', 20, 'OP130', all, {'PREM': 26}),
    ('OP170', 8, 'OP160', all, {}),
    ('OP180', 30, 'OP150;OP160;OP170', all, {}),
    ('OP190', 20, 'OP180', all, {}),
    ('OP200', 15, 'OP190', all, {}),
  ];
  return Problem(
    name: 'FPA-01 porte avant',
    targetCycleTime: takt,
    variants: [
      ProductVariant(id: 'BASE', name: 'Sans options', demand: 600),
      ProductVariant(id: 'CONF', name: 'Lève-vitre + rétro électriques', demand: 420),
      ProductVariant(id: 'PREM', name: '+ haut-parleur + éclairage', demand: 180),
    ],
    operations: [
      for (final r in rows)
        Operation(
          id: r.$1,
          duration: r.$2,
          predecessors: r.$3.isEmpty ? [] : r.$3.split(';'),
          variantTimes: {for (final v in all) v: r.$4.contains(v) ? (r.$5[v] ?? r.$2) : 0.0},
        ),
    ],
  );
}

/// Chemise homme du manuel en deux variantes : manches longues (ML, 60 %) et manches
/// courtes (MC, 40 % : manche sans fente ni poignet, emboîtage plus court, ourlet simple).
Problem chemiseVariants({double cycle = 1.5, bool full = true}) {
  final p = Problem(
    name: 'Chemise ML / MC',
    targetCycleTime: cycle,
    operations: parseSamCsv(File('test/fixtures/csv/sam_chemise_homme.csv').readAsStringSync()),
    workstations: full ? parseWorkstationsCsv(File('test/fixtures/csv/workstations_chemise.csv').readAsStringSync()) : [],
    workers: full ? parseWorkersCsv(File('test/fixtures/csv/workers_chemise.csv').readAsStringSync()) : [],
    variants: [
      ProductVariant(id: 'ML', name: 'Manches longues', demand: 60),
      ProductVariant(id: 'MC', name: 'Manches courtes', demand: 40),
    ],
  );
  const mc = {'OP080': 1.20, 'OP090': 0.95, 'OP150': 0.40};
  for (final o in p.operations) {
    o.variantTimes = {'ML': o.duration, 'MC': mc[o.id] ?? o.duration};
  }
  syncWeightedDurations(p);
  return p;
}
