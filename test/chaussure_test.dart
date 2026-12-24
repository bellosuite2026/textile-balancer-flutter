// Pack chaussure (P1-b) : contenu du pack, validation par le schéma JSON, exemple
// derby équilibré de bout en bout en arabe (critère d'acceptation P1 : « une ligne
// chaussure équilibrée de bout en bout en arabe »).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:textile_balancer_flutter/data/api_client.dart';
import 'package:textile_balancer_flutter/data/local_store.dart';
import 'package:textile_balancer_flutter/data/records.dart';
import 'package:textile_balancer_flutter/data/repository.dart';
import 'package:textile_balancer_flutter/features/results/result_screen.dart';
import 'package:textile_balancer_flutter/state/app_state.dart';
import 'package:textile_balancer_flutter/core/format.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';
import 'package:textile_balancer_flutter/features/gamme/sample.dart';
import 'package:textile_balancer_flutter/packs/industry_pack.dart';
import 'package:textile_balancer_flutter/packs/pack_registry.dart';
import 'package:textile_balancer_flutter/packs/vocabulary.dart';

import 'flutter_test_config.dart';
import 'support/fx.dart';
import 'support/json_schema.dart';

Map<String, dynamic> _read(String path) => (jsonDecode(File(path).readAsStringSync()) as Map).cast<String, dynamic>();

/// Formes déjà dessinées par le plan 2D et le jumeau 3D (familles visuelles).
const _knownShapes = {
  'sew_flat', 'sew_post', 'sew_arm', 'sew_overlock', 'sew_auto', 'sew_station', 'table', 'press', 'fusing',
  'cutter_cad', 'cutting_table', 'spreader', 'bandknife', 'ironing', 'mannequin', 'inspection', 'detector',
  'packing', 'rack', 'cart', 'conveyor', 'pallet',
};

void main() {
  final schema = _read('docs/pack.schema.json');
  setUpAll(() => initializeDateFormatting('fr_FR'));

  group('pack chaussure', () {
    test('stable, 34 machines de poste + 4 équipements logistiques, 6 zones, défauts paire / paquets', () {
      final p = IndustryPack.fromJsonString(File('assets/packs/chaussure/pack.json').readAsStringSync());
      expect(p.isDraft, isFalse);
      expect(p.version.toString(), '1.0.0');
      expect(p.machines.where((m) => m.isWorkstation).length, 34);
      expect(p.machines.length, 38);
      expect(p.zones.keys, ['coupe', 'piqure', 'montage', 'finissage', 'emballage', 'stock']);
      for (final t in ['presse_coupe', 'pareuse', 'refendeuse', 'piqueuse_colonne', 'piqueuse_canon', 'monteuse_pointe',
          'monteuse_flancs_talon', 'cardeuse', 'four_activation', 'presse_semelle', 'machine_cambrer', 'cabine_encollage',
          'retourneuse', 'brosseuse']) {
        expect(p.machines.any((m) => m.type == t), isTrue, reason: t);
      }
      for (final m in p.machines) {
        expect(_knownShapes, contains(m.shape), reason: '${m.type} : forme ${m.shape} non dessinée');
      }
      expect(p.defaults.timeUnit, 'min');
      expect(p.defaults.flowMode, 'packets');
      expect(p.defaults.bundleSize, 12);
      expect(p.kpis.first, 'pairs_per_day');
      for (final k in ['upper', 'closing', 'lasting', 'finishing', 'cutting', 'skiving', 'last', 'sole', 'bundle']) {
        for (final l in kPackLanguages) {
          expect(p.vocabulary[k]?.values[l], isNotNull, reason: '$k.$l');
        }
      }
      // Toutes les machines de l'exemple existent dans la bibliothèque du pack.
      final sample = PackSample.of(p).single;
      expect(sample.id, 'derby');
      final ops = parseSamCsv(File(sample.sam).readAsStringSync());
      final types = {for (final m in p.machines) m.type};
      for (final o in ops) {
        if (o.machineType.isNotEmpty) expect(types, contains(o.machineType), reason: o.id);
      }
      for (final w in parseWorkstationsCsv(File(sample.stations!).readAsStringSync())) {
        expect(types, contains(w.machineType), reason: w.id);
      }
    });

    test('schéma JSON : textile et chaussure valides, erreurs détectées', () {
      expect(validateJsonSchema(_read('assets/packs/chaussure/pack.json'), schema), isEmpty);
      expect(validateJsonSchema(_read('assets/packs/textile/pack.json'), schema), isEmpty);
      final bad = _read('assets/packs/chaussure/pack.json')
        ..['status'] = 'beta'
        ..['defaults'] = {'flow_mode': 'paires'};
      ((bad['machines'] as List).first as Map)['w'] = 0;
      ((bad['operation_catalogue'] as Map)['samples'] as Map)['derby'] = {'name': {'fr': 'x'}};
      final errs = validateJsonSchema(bad, schema);
      expect(errs.any((e) => e.contains('status')), isTrue);
      expect(errs.any((e) => e.contains('flow_mode')), isTrue);
      expect(errs.any((e) => e.contains('machines[0].w')), isTrue);
      expect(errs.any((e) => e.contains('derby.sam')), isTrue);
    });
  });

  test('derby de bout en bout en arabe : RPW 31 postes, rendement 70,3 %, solution conforme', () {
    final c = PackController()..attach(loadPacksFromDisk());
    c.activate('chaussure');
    c.setLanguage('ar');
    expect(c.isRtl, isTrue);
    expect(tr('unit_of_work', packs: c), 'زوج');
    expect(tr('station_plural', packs: c), 'مراكز العمل');
    expect(tr('lasting', packs: c), 'التركيب على القالب');

    final s = PackSample.of(c.active).single;
    final p = s.toProblem(
      sam: File(s.sam).readAsStringSync(),
      stations: File(s.stations!).readAsStringSync(),
      workers: File(s.workers!).readAsStringSync(),
      lang: c.language,
    );
    expect(p.name, 'حذاء ديربي رجالي (مثال)');
    expect(p.operations.length, 35);
    expect(p.workstations.length, 33);
    expect(p.workers.length, 32);
    final sam = p.operations.fold<double>(0, (a, o) => a + o.duration);
    expect(sam.toStringAsFixed(2), '26.14');
    expect(p.targetCycleTime, 1.2);
    // Production théorique : 480 min / 1,2 min = 400 paires par jour de 8 h ; N_min = 22.
    expect((sam / p.targetCycleTime).ceil(), 22);

    // Équilibrage RPW pur (opérations + précédences).
    final pure = solveRpw(Problem(name: p.name, targetCycleTime: 1.2, operations: p.operations));
    expect(pure.success, isTrue);
    expect(pure.stationsUsed, 31);
    expect(pure.actualCycleTime.toStringAsFixed(3), '1.150');
    expect(pure.efficiency.toStringAsFixed(1), '70.3');

    // Ligne complète (postes et opérateurs de l'atelier) : faisable et conforme.
    final full = solveRpw(p);
    expect(full.status, 'FEASIBLE');
    expect(full.compliant, isTrue);
    expect(full.stationsUsed, 31);
    expect(full.operators, 31);
    expect(full.efficiency.toStringAsFixed(1), '70.3');
    expect(fmtPct(full.efficiency, 1), '70,3 %');
    expect(full.actualCycleTime, lessThanOrEqualTo(1.2 + 1e-9));
    expect(full.operationAssignments.length, 35);
    expect(full.stationDetails.every((d) => (d.workerIds ?? const []).isNotEmpty || d.workers.isNotEmpty), isTrue);
  });

  testWidgets('écran de résultat du derby en arabe : libellés du pack, 31 محطة, 70,3 %, 400 زوج / 8 ساعة', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final global = PackController.instance;
    addTearDown(() {
      global.setLanguage('fr');
      global.activate(kDefaultPackId);
    });
    late RunRecord run;
    late AppState s;
    await tester.runAsync(() async {
      s = AppState(repo: Repository(MemoryLocalStore()), api: ApiClient(), enableNetwork: false);
      await s.init();
      await s.startLocalMode();
      await s.setIndustryPack('chaussure');
      await s.setLanguage('ar');
      final sample = PackSample.of(s.packs.active).single;
      final p = sample.toProblem(
        sam: File(sample.sam).readAsStringSync(),
        stations: File(sample.stations!).readAsStringSync(),
        workers: File(sample.workers!).readAsStringSync(),
        lang: 'ar',
      );
      final g = await s.saveGamme(s.newGamme(p));
      run = RunRecord(
        id: 'd1',
        workshopId: s.workshop!.id,
        gammeId: g.id,
        problem: p,
        kind: 'balance',
        solver: 'rpw',
        source: 'local',
        status: 'done',
        result: solveRpw(p),
      );
      await s.repo.saveRun(run);
    });
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.rtl,
      child: wrap(s, ResultScreen(runId: run.id)),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('النتيجة'), findsOneWidget); // « Résultat »
    expect(find.text('المحطات'), findsOneWidget); // « Stations »
    expect(find.text('31'), findsWidgets);
    expect(find.text('مردودية الخط'), findsOneWidget); // « Rendement ligne »
    expect(find.text('70,3 %'), findsOneWidget);
    expect(find.text('400 زوج / 8 ساعة'), findsOneWidget);
    expect(find.text('التوزيع'), findsOneWidget); // « Répartition »
    expect(find.text('مراكز العمل'), findsOneWidget); // colonne des postes
    expect(find.text('الوقت (دقيقة)'), findsOneWidget);
  });
}
