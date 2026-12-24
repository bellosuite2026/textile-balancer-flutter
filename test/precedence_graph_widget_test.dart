// Éditeur de graphe de précédences (P1-c) : écran (bureau / téléphone), lien créé en glissant,
// cycle refusé, annuler / rétablir, clavier, synchronisation avec la gamme et le calcul.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';
import 'package:textile_balancer_flutter/features/gamme/gamme_editor_screen.dart';
import 'package:textile_balancer_flutter/features/gamme/precedence_graph_editor.dart';
import 'package:textile_balancer_flutter/ui/theme.dart';

import 'support/fx.dart';

Operation op(String id, double d, [List<String> p = const [], String zone = '']) =>
    Operation(id: id, name: 'Op $id', duration: d, predecessors: [...p], section: zone, machineType: 'piqueuse_plate');

Problem diamond() => Problem(
  name: 'Losange',
  targetCycleTime: 2,
  operations: [
    op('A', 1, [], 'Montage'),
    op('B', 0.5, ['A'], 'Montage'),
    op('C', 2, ['A'], 'Finition'),
    op('D', 1, ['B', 'C'], 'Finition'),
    op('E', 0.2, [], 'Montage'),
  ],
);

Future<(Problem, Map<String, List<double>>, List<int>)> pumpGraph(
  WidgetTester tester,
  Size size, {
  Map<String, int> stations = const {},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final p = diamond();
  final pos = <String, List<double>>{};
  final changes = [0];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: PrecedenceGraphEditor(problem: p, positions: pos, onChanged: () => changes[0]++, stations: stations),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return (p, pos, changes);
}

PrecedenceGraphEditorState st(WidgetTester tester) => tester.state(find.byType(PrecedenceGraphEditor));
Operation byId(Problem p, String id) => p.operations.firstWhere((o) => o.id == id);

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('affichage, plus longue chaîne, positions — ${size.width.toInt()}', (tester) async {
      final (p, pos, _) = await pumpGraph(tester, size, stations: const {'A': 1, 'B': 1, 'C': 2, 'D': 3, 'E': 1});
      expect(find.byKey(const ValueKey('precedence-graph')), findsOneWidget);
      expect(find.textContaining('Plus longue chaîne : 4 min (3 op.)'), findsOneWidget);
      expect(pos.keys, unorderedEquals(['A', 'B', 'C', 'D', 'E']));
      await tester.tap(find.text('Couleurs des postes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Disposition automatique (L)'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(p.operations.length, 5);
    });
  }

  testWidgets('lien créé en glissant depuis la poignée ; cycle refusé ; annuler / rétablir', (tester) async {
    final (p, pos, changes) = await pumpGraph(tester, const Size(1440, 900));
    final s = st(tester);
    final origin = tester.getTopLeft(find.byKey(const ValueKey('precedence-graph')));
    // E → D en glissant
    final from = origin + s.handleOnScreen('E');
    final to = origin + s.nodeCenterOnScreen('D');
    await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(byId(p, 'D').predecessors, ['B', 'C', 'E']);
    expect(changes[0], greaterThan(0));
    // D → A refusé : cycle
    final from2 = origin + s.handleOnScreen('D');
    final to2 = origin + s.nodeCenterOnScreen('A');
    await tester.timedDragFrom(from2, to2 - from2, const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(byId(p, 'A').predecessors, isEmpty);
    expect(find.textContaining('créerait un cycle (A → B → D → A)'), findsOneWidget);
    // annuler / rétablir
    // déplacer un nœud : position enregistrée
    final before = [...pos['A']!];
    final a = origin + s.nodeCenterOnScreen('A');
    await tester.timedDragFrom(a, const Offset(0, 120), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(pos['A']![1], greaterThan(before[1]));
    expect(pos['A']![0], closeTo(before[0], 0.01));
    s.undo(); // annule le déplacement
    s.undo(); // annule le lien E → D
    await tester.pump();
    expect(pos['A'], before);
    expect(byId(p, 'D').predecessors, ['B', 'C']);
    s.redo();
    await tester.pump();
    expect(byId(p, 'D').predecessors, ['B', 'C', 'E']);
  });

  testWidgets('clavier : sélection, Suppr, Ctrl+Z ; lien redondant signalé', (tester) async {
    final (p, _, _) = await pumpGraph(tester, const Size(1440, 900));
    final s = st(tester);
    final origin = tester.getTopLeft(find.byKey(const ValueKey('precedence-graph')));
    expect(s.addEdge('A', 'D'), isNull); // A→D impliqué par A→B→D
    await tester.pump();
    expect(find.textContaining('1 redondants'), findsOneWidget);
    await tester.tapAt(origin + s.nodeCenterOnScreen('C'));
    await tester.pumpAndSettle();
    expect(s.selected, {'C'});
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(p.operations.map((o) => o.id), isNot(contains('C')));
    expect(byId(p, 'D').predecessors, ['B', 'A']);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(p.operations.map((o) => o.id), contains('C'));
    expect(byId(p, 'D').predecessors, ['B', 'C', 'A']);
  });

  testWidgets('onglet Graphe de l\'éditeur de gamme : modification → tableau, enregistrement, calcul', (tester) async {
    final fx = await pumpAt(tester, const Size(1440, 900), (fx) => GammeEditorScreen(gammeId: fx.run.gammeId!));
    await tester.tap(find.text('Graphe'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('precedence-graph')), findsOneWidget);
    expect(find.textContaining('Plus longue chaîne : 9,85 min (13 op.)'), findsOneWidget);
    final s = st(tester);
    final ops = fx.run.problem.operations;
    // une opération sans lien vers la dernière (OP210) : la relier à la toute première
    expect(s.addEdge('OP210', 'OP010'), isNotNull); // cycle refusé
    final first = ops.first.id;
    final free = ops.firstWhere((o) => o.id != first && !o.predecessors.contains(first)).id;
    expect(s.addEdge(first, free), isNull);
    await tester.pump();
    expect(find.textContaining('•'), findsWidgets); // gamme modifiée
    // le tableau des opérations voit le nouveau précédent
    await tester.tap(find.textContaining('Opérations (').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    final saved = fx.state.repo.gamme(fx.run.gammeId!)!;
    expect(saved.problem.operations.firstWhere((o) => o.id == free).predecessors, contains(first));
    expect(saved.graphPositions.length, ops.length);
    // le calcul utilise la précédence ajoutée
    final r = solveRpw(saved.problem);
    expect(r.operationAssignments[first]!, lessThanOrEqualTo(r.operationAssignments[free]!));
  });
}
