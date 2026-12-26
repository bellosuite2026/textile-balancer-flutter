// Lot P2-c : écrans du catalogue d'algorithmes (choix, paramètres, côtés, résultats, comparaison).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:textile_balancer_flutter/data/algorithms.dart';
import 'package:textile_balancer_flutter/data/records.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';
import 'package:textile_balancer_flutter/features/calcul/algorithm_panel.dart';
import 'package:textile_balancer_flutter/features/calcul/compare_screen.dart';
import 'package:textile_balancer_flutter/features/calcul/new_run_screen.dart';
import 'package:textile_balancer_flutter/features/results/algorithm_view.dart';
import 'package:textile_balancer_flutter/features/results/mixed_model_view.dart';
import 'package:textile_balancer_flutter/features/results/result_screen.dart';
import 'package:textile_balancer_flutter/state/app_state.dart';
import 'package:textile_balancer_flutter/ui/shell.dart';
import 'package:textile_balancer_flutter/ui/theme.dart';

import 'support/algo_fx.dart';
import 'support/fx.dart';

Widget wrapNav(AppState s, Widget child, {String? gammeId}) => MultiProvider(
  providers: [
    ChangeNotifierProvider.value(value: s),
    ChangeNotifierProvider(
      create: (_) {
        final n = ShellNav();
        if (gammeId != null) n.go(2, gamme: gammeId);
        return n;
      },
    ),
  ],
  child: MaterialApp(theme: buildTheme(), home: child),
);

void setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<RunRecord> saveServerRun(
  AppState s,
  String fixture,
  Problem p,
  String algorithm, {
  Map<String, dynamic> params = const {},
}) async {
  final r = AlgorithmRun.fromJson(algoMap(fixture));
  final rec = RunRecord(
    id: 'run-$algorithm',
    workshopId: s.workshop!.id,
    problem: p,
    kind: 'balance',
    solver: algorithm,
    source: 'server',
    status: 'done',
    result: r.result,
    algorithm: algorithm,
    params: params,
    extra: r.extra,
  );
  await s.repo.saveRun(rec);
  return rec;
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('Nouveau calcul hors ligne : RPW par défaut, algorithmes serveur grisés — ${size.width.toInt()}', (
      tester,
    ) async {
      final fx = await pumpAt(tester, size, (_) => const NewRunScreen());
      expect(find.text('RPW – rapide, sur cet appareil (hors ligne)'), findsOneWidget);
      expect(find.byType(AlgorithmDetails), findsOneWidget); // description de RPW
      expect(find.textContaining('Poids positionnel (Helgeson'), findsOneWidget);
      expect(find.textContaining('seuls RPW et les modes multi-variantes'), findsOneWidget);
      expect(find.byType(AlgorithmParamsForm), findsNothing);
      final picker = find.byWidgetPredicate(
        (w) => w is DropdownButtonFormField<String> && '${w.key}'.contains('algo_picker'),
      );
      await tapVisible(tester, picker);
      expect(find.text('Ligne en U (ULBP) (serveur) — indisponible').last, findsOneWidget);
      await tester.tap(find.text('Ligne en U (ULBP) (serveur) — indisponible').last, warnIfMissed: false);
      await tester.pumpAndSettle();
      // élément désactivé : RPW reste choisi
      expect(find.byType(AlgorithmParamsForm), findsNothing);
      expect(fx.state.runs.length, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Nouveau calcul en ligne : paramètres générés, côtés bilatéraux, calcul serveur et résultat', (
    tester,
  ) async {
    setSize(tester, const Size(1440, 1200));
    late AppState s;
    late GammeRecord g;
    await tester.runAsync(() async {
      (s, _) = await cloudState();
      final p = Problem.fromJson(Map<String, dynamic>.from(algoMap('two_sided')['request_problem'] as Map));
      for (final o in p.operations) {
        o.side = '';
      }
      g = await s.saveGamme(s.newGamme(p));
    });
    await tester.pumpWidget(wrapNav(s, const NewRunScreen(), gammeId: g.id));
    await tester.pump(const Duration(milliseconds: 300));
    final picker = find.byWidgetPredicate(
      (w) => w is DropdownButtonFormField<String> && '${w.key}'.contains('algo_picker'),
    );

    // recuit simulé : champs générés depuis le schéma, valeurs par défaut du serveur
    await tapVisible(tester, picker);
    await tester.tap(find.text('Recuit simulé (serveur)').last);
    await tester.pumpAndSettle();
    expect(find.byType(AlgorithmParamsForm), findsOneWidget);
    expect(find.byKey(const Key('param_iterations')), findsOneWidget);
    expect(find.byKey(const Key('param_cooling')), findsOneWidget);
    expect(find.widgetWithText(TextField, '120'), findsOneWidget);
    expect(find.textContaining('Recuit simulé à partir de RPW'), findsOneWidget);

    // ligne bilatérale : colonne des côtés, enregistrée avec la gamme
    await tapVisible(tester, picker);
    await tester.tap(find.text('Ligne bilatérale (TALBP) (serveur)').last);
    await tester.pumpAndSettle();
    expect(find.byType(SidesEditor), findsOneWidget);
    expect(find.text('Automobile'), findsOneWidget); // secteur
    final firstOp = g.problem.operations.first.id;
    final row = find.byKey(Key('side_row_$firstOp'));
    await tapVisible(tester, find.descendant(of: row, matching: find.byType(DropdownButton<String>)));
    await tester.tap(find.text('G').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Gauche : 1 · droite : 0'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('launch')));
      for (var i = 0; i < 20 && find.byType(ResultScreen).evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ResultScreen), findsOneWidget);
    expect(find.text('Ligne bilatérale : positions et côtés'), findsOneWidget);
    expect(find.text('Gauche'), findsWidgets);
    expect(find.text('OPTIMAL'), findsOneWidget);
    expect(s.repo.gamme(g.id)!.problem.operations.first.side, 'L');
    final rec = s.runs.firstWhere((r) => r.algorithm == 'two_sided');
    expect(rec.params, {'time_limit_seconds': 10.0, 'workers': 1, 'seed': 1});
    expect(tester.takeException(), isNull);
  });

  testWidgets('Résultat ligne en U : schéma aller / retour et ordre de passage', (tester) async {
    setSize(tester, const Size(1440, 900));
    late Fx fx;
    late RunRecord rec;
    await tester.runAsync(() async {
      fx = await setupFx();
      rec = await saveServerRun(
        fx.state,
        'chemise_u_line',
        chemiseProblem(),
        'u_line',
        params: {'time_limit_seconds': 10},
      );
    });
    await tester.pumpWidget(wrap(fx.state, ResultScreen(runId: rec.id)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Ligne en U (ULBP)'), findsWidgets);
    expect(find.byType(AlgorithmRunSummary), findsOneWidget);
    expect(find.text('time_limit_seconds = 10'), findsOneWidget);
    expect(find.byType(ULineView), findsOneWidget);
    expect(find.text('P12'), findsNWidgets(2));
    expect(find.byKey(const Key('u_order')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Résultat multi-variantes FPA-01 via le serveur : carte Multi-variantes réutilisée', (tester) async {
    setSize(tester, const Size(1440, 900));
    late Fx fx;
    late RunRecord rec;
    await tester.runAsync(() async {
      fx = await setupFx();
      final p = Problem.fromJson(Map<String, dynamic>.from(algoMap('mixed_fpa01')['request_problem'] as Map));
      rec = await saveServerRun(
        fx.state,
        'mixed_fpa01',
        weightedProblem(p),
        'mixed_model',
        params: {'mode': 'par_variante'},
      );
    });
    await tester.pumpWidget(wrap(fx.state, ResultScreen(runId: rec.id)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MixedModelView), findsOneWidget);
    expect(find.textContaining('Analyse et séquence calculées par le serveur'), findsOneWidget);
    expect(find.textContaining('Mode : Par variante'), findsOneWidget);
    expect(find.text('76,9 %'), findsWidgets); // rendement pondéré du serveur
    expect(find.text('Aucune variante ne dépasse la cadence.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Comparaison : RPW (appareil) vs ligne en U vs COMSOAL (serveur) sur la chemise', (tester) async {
    setSize(tester, const Size(1440, 900));
    late AppState s;
    await tester.runAsync(() async => (s, _) = await cloudState());
    await tester.pumpWidget(wrapNav(s, CompareScreen(problem: chemiseProblem())));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(FilterChip), findsNWidgets(9)); // tout le catalogue sauf CP-SAT (calcul serveur historique)
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('run_compare')));
      for (var i = 0; i < 100 && find.byType(ComparisonTable).evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
      for (var i = 0; i < 100 && find.text('Lancer la comparaison').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pump();
    expect(find.text('Meilleur : Ligne en U (ULBP)'), findsOneWidget);
    expect(find.text('91,7 %'), findsOneWidget);
    expect(find.text('68,8 %'), findsNWidgets(2));
    expect(find.text('12'), findsOneWidget);
    expect(find.text('16'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
