// Lot P1-d : onglet « Variantes » de l'éditeur de gamme et vue multi-variantes des résultats.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:textile_balancer_flutter/data/records.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';
import 'package:textile_balancer_flutter/features/gamme/variants_editor.dart';
import 'package:textile_balancer_flutter/features/results/mixed_model_view.dart';
import 'package:textile_balancer_flutter/features/results/result_screen.dart';
import 'package:textile_balancer_flutter/ui/theme.dart';

import 'support/fx.dart';
import 'support/mixed_samples.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('onglet Variantes : ajout, temps par variante, aperçu — ${size.width.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final p = Problem(targetCycleTime: 2, operations: [
        Operation(id: 'A', duration: 1),
        Operation(id: 'B', duration: 1.5, predecessors: ['A']),
        Operation(id: 'C', duration: 1, predecessors: ['B']),
      ]);
      var changes = 0;
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        home: Scaffold(body: VariantsEditor(problem: p, onChanged: () => changes++, cycle: 2)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Ajouter une variante'), findsOneWidget);
      await tester.tap(find.text('Ajouter une variante'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajouter une variante'));
      await tester.pumpAndSettle();
      expect(p.variants.map((v) => v.id), ['V1', 'V2']);
      expect(p.operations[1].variantTimes, {'V1': 1.5, 'V2': 1.5});
      expect(changes, 2);

      // V2 : B prend 3,0 → moyenne pondérée 2,25 (50/50)
      final cell = find.byKey(const ValueKey('vt-2-B-V2'));
      await tester.ensureVisible(cell);
      await tester.enterText(cell, '3');
      await tester.pumpAndSettle();
      expect(p.operations[1].timeFor('V2'), 3);
      expect(p.operations[1].duration, 2.25);

      final run = find.text('Équilibrer et contrôler');
      await tester.ensureVisible(run);
      await tester.tap(run);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(MixedModelView), findsOneWidget);
      expect(find.textContaining('Poste 2 : V2'), findsOneWidget); // B seul sur un poste : 3,0 > 2

      // suppression des variantes : retour mono-modèle
      // retour en haut de l'onglet (la carte d'aperçu est longue)
      await tester.fling(find.byType(ListView), const Offset(0, 5000), 5000);
      await tester.pumpAndSettle();
      final del = find.byTooltip('Supprimer');
      await tester.ensureVisible(del.first);
      await tester.tap(del.first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Supprimer').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Supprimer').first);
      await tester.pumpAndSettle();
      expect(p.variants, isEmpty);
      expect(p.operations.every((o) => o.variantTimes.isEmpty), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('mode « Moyenne » / « Par variante » et tolérance (câblage FPA-01)', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = cablingDoor();
    var changes = 0;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: VariantsEditor(problem: p, onChanged: () => changes++, cycle: 45)),
    ));
    await tester.pumpAndSettle();
    final perVariant = find.text('Par variante');
    await tester.dragUntilVisible(perVariant, find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(perVariant);
    await tester.pumpAndSettle();
    expect(p.mixedModelMode, mixedModeVariant);
    expect(changes, 1);
    final run = find.text('Équilibrer et contrôler');
    await tester.ensureVisible(run);
    await tester.tap(run);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Moyenne : 10 postes, 3 surcharge(s) · Par variante : 11 postes, 0 surcharge(s)'), findsOneWidget);
    expect(find.text('Aucune variante ne dépasse la cadence.'), findsOneWidget);
    expect(find.textContaining('Mode : Par variante'), findsOneWidget);
    // tolérance 110 % : l'aperçu est effacé, le choix est enregistré dans la gamme
    final t110 = find.text('110 %');
    await tester.ensureVisible(t110);
    await tester.tap(t110);
    await tester.pumpAndSettle();
    expect(p.variantTolerance, 1.1);
    expect(p.toJson()['variant_tolerance'], 1.1);
    expect(find.byType(MixedModelView), findsNothing);
  });

  testWidgets('écran Résultat : carte multi-variantes (câblage FPA-01)', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Fx fx;
    late RunRecord run;
    await tester.runAsync(() async {
      fx = await setupFx();
      final p = weightedProblem(cablingDoor());
      run = RunRecord(
        id: 'mm1',
        workshopId: fx.state.workshop!.id,
        problem: p,
        kind: 'balance',
        solver: 'rpw',
        source: 'local',
        status: 'done',
        result: solveRpw(p),
      );
      await fx.state.repo.saveRun(run);
    });
    await tester.pumpWidget(wrap(fx.state, ResultScreen(runId: run.id)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('Multi-variantes'), findsOneWidget);
    expect(find.byType(VariantLoadChart), findsOneWidget);
    expect(find.textContaining('Poste 5 : CONF'), findsOneWidget);
    expect(find.text('Séquence lissée'), findsWidgets);
    expect(find.text('Séquence de lancement'), findsOneWidget);
  });
}
