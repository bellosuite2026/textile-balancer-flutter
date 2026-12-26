// Lot P2-a : import du modèle de collecte câblage (.xlsx) et du modèle CSV « matrice »
// (docs/IMPORT_GAMME_CABLAGE.md).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:textile_balancer_flutter/data/importers.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';

import 'support/mixed_samples.dart';

const _xlsx = 'test/fixtures/cablage/Modele_collecte_gamme_cablage.xlsx';

RoutingImport _load({String unit = 's'}) =>
    importCablingRouting('Modele_collecte_gamme_cablage.xlsx', File(_xlsx).readAsBytesSync(), timeUnit: unit);

/// Classeur minimal (Variantes + Operations + takt) pour les cas d'erreur.
Map<String, List<List<String>>> _book({List<List<String>>? ops, bool takt = true, List<String>? header}) => {
      'Variantes': [
        ['Code variante', 'Description / options', 'Volume / jour (faisceaux)', '% du mix'],
        ['A', 'base', '60', ''],
        ['B', 'option', '40', ''],
      ],
      'Operations': [
        header ?? ['Id', "Libellé de l'opération", 'Temps standard', 'Unité', 'Précédents (Id ; Id)', 'Variante(s) concernée(s)', 'Temps spécifique par variante (si différent)'],
        ...(ops ??
            [
              ['OP1', 'a', '10', 's/faisceau', '', 'TOUTES', ''],
              ['OP2', 'b', '20', 's/faisceau', 'OP1', 'B', ''],
            ]),
      ],
      if (takt)
        'Synthese': [
          ['Takt (s / faisceau)', '30'],
        ],
    };

Matcher _err(String part) => throwsA(isA<RoutingImportException>().having((e) => e.message, 'message', contains(part)));

void main() {
  group('Modèle de collecte câblage (.xlsx)', () {
    test('FPA-01 : 3 variantes, 20 opérations, takt 45 s calculé, CT7 → Par variante 110 %', () {
      final r = _load();
      final p = r.problem;
      expect(r.timeUnit, 's');
      expect(p.name, 'Modele_collecte_gamme_cablage');
      expect(p.targetCycleTime, 45);
      expect([for (final v in p.variants) '${v.id}:${v.demand}'], ['BASE:600.0', 'CONF:420.0', 'PREM:180.0']);
      expect(p.variants.first.name, 'Porte avant sans options (lève-vitre manuel)');
      expect(p.operations.length, 20);
      expect(p.getOperation('OP60')!.name, 'Pose et routage du tronc principal sur la planche');
      expect(p.mixedModelMode, mixedModeVariant);
      expect(p.variantTolerance, 1.1);
      expect(r.warnings.first, startsWith('Takt 45.000 s (calculé : 450 min × 2 équipe(s) / 1200 unités)'));
      expect(r.warnings.any((w) => w.contains('CT7')), isTrue);
      expect(r.warnings.last, contains('Postes_Ressources'));
      // identique à l'exemple codé à la main (test/support/mixed_samples.dart)
      final ref = cablingDoor();
      for (var i = 0; i < 20; i++) {
        final a = p.operations[i], e = ref.operations[i];
        expect(a.id, e.id);
        expect(a.predecessors, e.predecessors);
        expect(a.variantTimes, e.variantTimes, reason: a.id);
      }
      expect(p.totalSam.toStringAsFixed(2), '380.85');
      // aller-retour JSON
      final back = Problem.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(back.mixedModelMode, mixedModeVariant);
    });

    test('équilibrage de la gamme importée : Moyenne 10 postes / 4 surcharges, Par variante 11 postes / 0', () {
      final p = _load().problem;
      final avg = solveMixedModel(p, mode: mixedModeAverage, tolerance: 1.0);
      expect(avg.balance.stationsUsed, 10);
      expect(avg.analysis.weightedEfficiency, 84.63);
      expect(avg.analysis.overloads.map((o) => o.toString()).toList(),
          ['P2/PREM +17.000', 'P4/PREM +12.000', 'P5/CONF +22.000', 'P5/PREM +22.000']);
      // tolérance du classeur (110 %) : P2, P4, P5 restent au-delà de 49,5 s
      expect(solveMixedModel(p, mode: mixedModeAverage).analysis.overloadedStations, {2, 4, 5});
      // mode et tolérance du classeur : Par variante 110 %
      final v11 = solveMixedModel(p);
      expect(v11.balance.stationsUsed, 11);
      expect(v11.analysis.overloads, isEmpty);
      expect(v11.analysis.maxOverload, {'BASE': 0.0, 'CONF': 2.0, 'PREM': 3.0});
      // Par variante 100 %
      final v10 = solveMixedModel(p, tolerance: 1.0);
      expect(v10.balance.stationsUsed, 11);
      expect(v10.analysis.overloads, isEmpty);
      expect(v10.analysis.weightedEfficiency, 76.94);
      expect(solveForMode(p).stationsUsed, 11);
    });

    test('atelier en minutes : temps et takt convertis', () {
      final p = _load(unit: 'min').problem;
      expect(p.targetCycleTime, closeTo(0.75, 1e-9));
      expect(p.getOperation('OP130')!.variantTimes['PREM'], closeTo(40 / 60, 1e-6));
      expect(solveMixedModel(p, tolerance: 1.0).balance.stationsUsed, 11);
    });

    test('takt lu tel quel, % du mix seul, minutes par ligne', () {
      final b = _book(ops: [
        ['OP1', 'a', '0.5', 'min', '', 'TOUTES', ''],
        ['OP2', 'b', '20', 's/faisceau', 'OP1', 'A;B', 'B=25'],
      ]);
      b['Variantes'] = [
        ['Code variante', '% du mix'],
        ['A', '0.6'],
        ['B', '40'],
      ];
      final r = parseCablingWorkbook(b);
      expect(r.problem.targetCycleTime, 30);
      expect([for (final v in r.problem.variants) v.demand], [60, 40]);
      expect(r.problem.getOperation('OP1')!.variantTimes, {'A': 30.0, 'B': 30.0});
      expect(r.problem.getOperation('OP2')!.variantTimes, {'A': 20.0, 'B': 25.0});
      expect(r.problem.mixedModelMode, mixedModeAverage); // pas de contrainte CT « takt par variante »
    });

    test('erreurs explicites', () {
      expect(() => parseCablingWorkbook({'Feuil1': []}), _err('Onglet « Operations » introuvable'));
      expect(() => parseCablingWorkbook(_book(header: ['Id', 'Libellé', 'Précédents (Id ; Id)', 'Variante(s) concernée(s)'])),
          _err('« Temps standard »'));
      expect(() => parseCablingWorkbook(_book(header: ['Id', 'Temps standard', 'Variante(s) concernée(s)'])),
          _err('« Précédents (Id ; Id) »'));
      expect(
          () => parseCablingWorkbook(_book(ops: [
                ['OP1', 'a', '10', 's', 'OP9', 'TOUTES', ''],
              ])),
          _err('Opération OP1 : précédent inconnu « OP9 »'));
      expect(
          () => parseCablingWorkbook(_book(ops: [
                ['OP1', 'a', '10', 's', 'OP2', 'TOUTES', ''],
                ['OP2', 'b', '10', 's', 'OP3', 'TOUTES', ''],
                ['OP3', 'c', '10', 's', 'OP1', 'TOUTES', ''],
              ])),
          _err('Cycle dans les précédences : OP1 → OP3 → OP2 → OP1'));
      expect(
          () => parseCablingWorkbook(_book(ops: [
                ['OP1', 'a', '10', 's', '', 'C', ''],
              ])),
          _err('variante inconnue « C »'));
      expect(
          () => parseCablingWorkbook(_book(ops: [
                ['OP1', 'a', '10', 's', '', 'TOUTES', 'B:12'],
              ])),
          _err('temps spécifique illisible'));
      expect(
          () => parseCablingWorkbook(_book(ops: [
                ['OP1', 'a', '', 's', '', 'TOUTES', ''],
              ])),
          _err('ligne 2 (OP1) : temps standard manquant'));
      expect(
          () => parseCablingWorkbook(_book(ops: [
                ['OP1', 'a', '1', 's', '', 'TOUTES', ''],
                ['OP1', 'a', '1', 's', '', 'TOUTES', ''],
              ])),
          _err('identifiant en double'));
      expect(() => parseCablingWorkbook(_book(takt: false)), _err('Takt introuvable'));
      expect(parseCablingWorkbook(_book(takt: false), takt: 30).problem.targetCycleTime, 30);
      expect(() => importCablingRouting('x.xlsx', Uint8List.fromList([1, 2, 3])), _err('illisible'));
      expect(() => importCablingRouting('x.pdf', Uint8List(0)), _err('Format attendu'));
    });
  });

  group('Modèle CSV « matrice »', () {
    const csv = 'Id;Libellé;Précédents;BASE;CONF;PREM\n'
        '#DEMANDE;;;600;420;180\n'
        '#TAKT;45\n';

    String fpa() {
      final b = StringBuffer(csv);
      for (final o in cablingDoor().operations) {
        b.writeln('${o.id};${o.name};${o.predecessors.join(',')};'
            '${o.timeFor('BASE')};${o.timeFor('CONF')};${o.timeFor('PREM')}');
      }
      return b.toString();
    }

    test('FPA-01 en CSV : mêmes temps, mêmes résultats', () {
      final r = importCablingRouting('fpa01.csv', Uint8List.fromList(utf8.encode(fpa())));
      final p = r.problem;
      expect(p.name, 'fpa01');
      expect(p.targetCycleTime, 45);
      expect(p.operations.length, 20);
      expect(p.getOperation('OP130')!.variantTimes, {'BASE': 30.0, 'CONF': 34.0, 'PREM': 40.0});
      expect(p.totalSam.toStringAsFixed(2), '380.85');
      expect(solveMixedModel(p).balance.stationsUsed, 10);
      expect(solveMixedModel(p, mode: mixedModeVariant).balance.stationsUsed, 11);
    });

    test('erreurs CSV', () {
      List<List<String>> rows(String s) => parseCsvText(s);
      expect(() => parseRoutingMatrixCsv(rows('Id;Précédents;A\nOP1;;1\n#TAKT;10\n')), _err('#DEMANDE'));
      expect(() => parseRoutingMatrixCsv(rows('Id;Précédents;A\n#DEMANDE;;1\nOP1;;1\n')), _err('#TAKT'));
      expect(() => parseRoutingMatrixCsv(rows('Id;Précédents;A\n#DEMANDE;;1\n#TAKT;5\nOP1;OPX;1\n')), _err('précédent inconnu « OPX »'));
      expect(() => parseRoutingMatrixCsv(rows('Id;Précédents;A\n#DEMANDE;;1\n#TAKT;5\nOP1;;\n')), _err('temps manquant'));
      expect(() => parseRoutingMatrixCsv(rows('Nom;A\nx;1\n')), _err('« Id »'));
      expect(() => parseRoutingMatrixCsv(rows('Id;A\nOP1;1\n')), _err('« Précédents »'));
    });
  });
}
