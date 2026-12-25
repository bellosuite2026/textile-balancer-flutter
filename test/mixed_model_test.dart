// Lot P1-d : multi-variantes (mixed-model) et séquencement (docs/MIXED_MODEL.md).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';

import 'support/mixed_samples.dart';

void main() {
  group('Modèle', () {
    test('gamme mono-modèle : JSON inchangé (ni variants ni variant_times)', () {
      final p = Problem(targetCycleTime: 1, operations: [Operation(id: 'A', duration: 1)]);
      final j = p.toJson();
      expect(j.containsKey('variants'), isFalse);
      expect((j['operations'] as List).first.containsKey('variant_times'), isFalse);
      expect(isMixedModel(p), isFalse);
      expect(weightedTime(p.operations.first, variantShares(p)), 1);
    });

    test('variantes et temps par variante : aller-retour JSON', () {
      final p = cablingDoor();
      final back = Problem.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect([for (final v in back.variants) '${v.id}:${v.demand}'], ['BASE:600.0', 'CONF:420.0', 'PREM:180.0']);
      expect(back.getOperation('OP130')!.variantTimes, {'BASE': 30.0, 'CONF': 34.0, 'PREM': 40.0});
      expect(back.getOperation('OP40')!.timeFor('BASE'), 0);
      expect(back.deepCopy().variants.length, 3);
      // variante absente de la table = durée de l'opération
      expect(Operation(id: 'X', duration: 2).timeFor('NEW'), 2);
    });
  });

  group('Câblage : faisceau de porte FPA-01 (3 variantes, takt 45 s)', () {
    final p = cablingDoor();

    test('parts 50/35/15 %, contenu par variante, moyen pondéré 380,85 s, ≥ 9 opérateurs', () {
      final sh = variantShares(p);
      expect(sh['BASE'], closeTo(0.50, 1e-12));
      expect(sh['CONF'], closeTo(0.35, 1e-12));
      expect(sh['PREM'], closeTo(0.15, 1e-12));
      expect([for (final v in p.variants) variantWorkContent(p, v.id)], [338, 409, 458]);
      final w = weightedProblem(p);
      expect(w.totalSam.toStringAsFixed(2), '380.85');
      expect(theoreticalMinStations(w.totalSam, 45), 9);
      // le problème d'origine n'est pas modifié
      expect(p.getOperation('OP130')!.duration, 30);
    });

    test('MMALBP-1 (RPW pondéré) : 10 postes, rendement pondéré 84,63 %, surcharges P2/P4 (PREM) et P5 (CONF, PREM)', () {
      final r = solveMixedModel(p);
      final a = r.analysis;
      expect(r.balance.success, isTrue);
      expect(r.balance.stationsUsed, 10);
      expect(a.weightedEfficiency, 84.63);
      expect(a.variantEfficiency, {'BASE': 75.11, 'CONF': 90.89, 'PREM': 101.78});
      expect(a.overloads.map((o) => o.toString()).toList(),
          ['P2/PREM +17.000', 'P4/PREM +12.000', 'P5/CONF +22.000', 'P5/PREM +22.000']);
      expect(a.overloadedStations, {2, 4, 5});
      expect(a.maxOverload, {'BASE': 0.0, 'CONF': 22.0, 'PREM': 22.0});
      expect(a.loads[4], {'BASE': 0.0, 'CONF': 67.0, 'PREM': 67.0}); // OP50 + OP90 + OP100
      expect(a.weightedLoads[4], closeTo(33.5, 1e-9));
      expect(a.horizontalDeviation, 4.7365);
      // la charge pondérée de chaque poste tient dans le takt
      for (final l in a.weightedLoads) {
        expect(l, lessThanOrEqualTo(45 + 1e-9));
      }
      // tolérance 110 % (CT7 du modèle de collecte) : P5 reste en surcharge
      final t = solveMixedModel(p, tolerance: 1.10).analysis;
      expect(t.overloadedStations, {2, 4, 5});
    });

    test('MMALBP-2 : cadence minimale pour 9 postes ≈ 50,0 s', () {
      final m = minCycleForStations(p, 9)!;
      expect(m.cycle, closeTo(50.0, 0.06));
      expect(m.result.balance.stationsUsed, lessThanOrEqualTo(9));
      expect(minCycleForStations(p, 0), isNull);
    });

    test('séquencement 10:7:3 (Goal Chasing) : moins de renfort que l\'ordre par lots', () {
      final a = solveMixedModel(p).analysis;
      final demand = minimumPartSet(periodDemand(p));
      expect(demand, {'BASE': 10, 'CONF': 7, 'PREM': 3});
      final cmp = compareSequencing(a, demand);
      expect(cmp.leveled.sequence.join(' '),
          'CONF BASE CONF BASE PREM BASE CONF BASE CONF BASE PREM BASE BASE CONF CONF BASE PREM BASE BASE CONF');
      expect(cmp.leveled.totalUtilityWork, 239.5);
      expect(cmp.batch.totalUtilityWork, 293.5);
      expect(cmp.leveled.utilityWork[4], 179.5);
      expect(cmp.batch.utilityWork[4], 215.5);
      expect(cmp.leveled.maxDrift, closeTo(4.5, 1e-9)); // débordement plafonné à 10 % du takt
      expect(cmp.leveled.cumulativeOverload[4].last, 220); // 10 unités CONF/PREM × 22 s
    });
  });

  group('Textile : chemise manches longues / courtes (60/40)', () {
    final p = chemiseVariants(full: false);

    test('temps pondérés et RPW : 13 postes, 81,74 % pondéré, P7 surchargé en ML', () {
      expect(p.totalSam.toStringAsFixed(2), '15.94');
      expect(p.getOperation('OP080')!.duration, closeTo(1.80, 1e-9));
      final r = solveMixedModel(p);
      expect(r.balance.success, isTrue);
      expect(r.balance.stationsUsed, 13);
      expect(r.analysis.weightedEfficiency, 81.74);
      expect(r.analysis.variantEfficiency, {'ML': 84.62, 'MC': 77.44});
      expect(r.analysis.overloadedStations, {7});
      expect(r.analysis.maxOverload['ML'], 0.3333);
      expect(r.analysis.maxOverload['MC'], 0.0);
    });

    test('séquence ML:3 MC:2 → ML MC ML MC ML ; renfort 0,55 min contre 0,85 en lots', () {
      final a = solveMixedModel(p).analysis;
      final cmp = compareSequencing(a, {'ML': 3, 'MC': 2});
      expect(cmp.leveled.sequence, ['ML', 'MC', 'ML', 'MC', 'ML']);
      expect(cmp.leveled.totalUtilityWork, 0.55);
      expect(cmp.batch.totalUtilityWork, 0.85);
    });
  });

  group('Séquencement', () {
    test('déterministe, plus petit lot répété, lissage des quantités sans analyse', () {
      final d = {'A': 6, 'B': 4, 'C': 2};
      expect(minimumPartSet(d), {'A': 3, 'B': 2, 'C': 1});
      final s1 = sequenceGoalChasing(d);
      final s2 = sequenceGoalChasing(Map.of(d));
      expect(s1, s2);
      expect(s1.length, 12);
      expect(s1.sublist(0, 6), s1.sublist(6));
      expect(s1.where((v) => v == 'A').length, 6);
      expect(s1.sublist(0, 6).join(), 'ABACBA');
      expect(batchSequence({'A': 2, 'B': 1}), ['A', 'A', 'B']);
      expect(sequenceGoalChasing({'A': 0}), isEmpty);
    });
  });

  group('Non-régression mono-modèle', () {
    test('chemise : solveMixedModel sans variante = RPW (13 postes, 1,500, 84,60 %)', () {
      final p = Problem(
        name: 'Chemise',
        targetCycleTime: 1.5,
        operations: parseSamCsv(File('assets/samples/exemple_chemise_SAM.csv').readAsStringSync()),
      );
      final before = jsonEncode(p.toJson());
      syncWeightedDurations(p);
      expect(jsonEncode(p.toJson()), before);
      final r = solveMixedModel(p);
      final ref = solveRpw(p);
      expect(r.balance.stationsUsed, 13);
      expect(r.balance.actualCycleTime.toStringAsFixed(3), '1.500');
      expect(r.balance.efficiency.toStringAsFixed(2), '84.60');
      expect(r.balance.operationAssignments, ref.operationAssignments);
      expect(r.analysis.variantIds, isEmpty);
      expect(r.analysis.overloads, isEmpty);
    });
  });
}
