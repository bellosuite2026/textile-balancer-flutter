// Éditeur de graphe de précédences (P1-c) : moteur d'édition (cycles refusés, liens redondants,
// plus longue chaîne, disposition déterministe), positions enregistrées avec la gamme.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:textile_balancer_flutter/data/records.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';

Operation op(String id, double d, [List<String> p = const []]) =>
    Operation(id: id, name: 'Op $id', duration: d, predecessors: [...p]);

List<Operation> diamond() => [
  op('A', 1),
  op('B', 0.5, ['A']),
  op('C', 2, ['A']),
  op('D', 1, ['B', 'C']),
  op('E', 0.2),
];

void main() {
  group('édition', () {
    test('ajout accepté, doublon / boucle / inconnu refusés', () {
      final ops = diamond();
      expect(PrecedenceEdit.addEdge(ops, 'E', 'D'), isNull);
      expect(ops.firstWhere((o) => o.id == 'D').predecessors, ['B', 'C', 'E']);
      expect(PrecedenceEdit.addEdge(ops, 'E', 'D'), EdgeRefusal.duplicate);
      expect(PrecedenceEdit.addEdge(ops, 'A', 'A'), EdgeRefusal.self);
      expect(PrecedenceEdit.addEdge(ops, 'Z', 'A'), EdgeRefusal.unknown);
    });

    test('un lien qui ferme un cycle est refusé sans rien modifier, chemin du cycle donné', () {
      final ops = diamond();
      final before = [for (final o in ops) o.toJson()];
      expect(PrecedenceEdit.addEdge(ops, 'D', 'A'), EdgeRefusal.cycle);
      expect(PrecedenceEdit.addEdge(ops, 'C', 'A'), EdgeRefusal.cycle);
      expect([for (final o in ops) o.toJson()], before);
      expect(PrecedenceEdit.cyclePath(ops, 'D', 'A'), ['A', 'B', 'D']);
      expect(PrecedenceEdit.cycleNodes(ops), isEmpty);
    });

    test('suppression de lien et d\'opérations (références nettoyées)', () {
      final ops = diamond();
      expect(PrecedenceEdit.removeEdge(ops, 'B', 'D'), isTrue);
      expect(PrecedenceEdit.removeEdge(ops, 'B', 'D'), isFalse);
      PrecedenceEdit.removeOperations(ops, {'C'});
      expect(ops.map((o) => o.id), ['A', 'B', 'D', 'E']);
      expect(ops.firstWhere((o) => o.id == 'D').predecessors, isEmpty);
    });

    test('liens redondants (impliqués par un autre chemin)', () {
      final ops = diamond();
      expect(PrecedenceEdit.redundantEdges(ops), isEmpty);
      ops.firstWhere((o) => o.id == 'D').predecessors.add('A'); // A→D déjà impliqué par A→B→D
      expect(PrecedenceEdit.redundantEdges(ops), {('A', 'D')});
    });

    test('plus longue chaîne (SAM) et disposition déterministe', () {
      final (chain, min) = PrecedenceEdit.longestChain(diamond());
      expect(chain, ['A', 'C', 'D']);
      expect(min, 4);
      final l1 = PrecedenceEdit.autoLayout(diamond());
      final l2 = PrecedenceEdit.autoLayout(diamond());
      expect(l1, l2);
      expect(l1['A']!.$1, lessThan(l1['B']!.$1));
      expect(l1['B']!.$1, l1['C']!.$1);
      expect(l1['B']!.$2, isNot(l1['C']!.$2));
    });
  });

  group('exemples des packs', () {
    test('chemise : 21 opérations, plus longue chaîne 9,85 min sur 16,50 min de SAM, aucun lien redondant', () {
      final ops = parseSamCsv(File('assets/samples/exemple_chemise_SAM.csv').readAsStringSync());
      final (chain, min) = PrecedenceEdit.longestChain(ops);
      expect(ops.length, 21);
      expect(min.toStringAsFixed(2), '9.85');
      expect(chain.length, 13);
      expect(chain.first, 'OP010');
      expect(chain.last, 'OP210');
      expect(PrecedenceEdit.redundantEdges(ops), isEmpty);
      expect(
        PrecedenceEdit.autoLayout(ops),
        PrecedenceEdit.autoLayout(parseSamCsv(File('assets/samples/exemple_chemise_SAM.csv').readAsStringSync())),
      );
    });

    test('derby : 35 opérations, plus longue chaîne 21,22 min sur 26,14 min de SAM', () {
      final ops = parseSamCsv(File('assets/samples/exemple_derby_SAM.csv').readAsStringSync());
      final (chain, min) = PrecedenceEdit.longestChain(ops);
      expect(ops.length, 35);
      expect(min.toStringAsFixed(2), '21.22');
      expect(chain.length, 27);
      expect(PrecedenceEdit.redundantEdges(ops), isEmpty);
      // refus d'un retour arrière : finissage → coupe
      expect(PrecedenceEdit.addEdge(ops, chain.last, chain.first), EdgeRefusal.cycle);
    });
  });

  test('positions du graphe enregistrées avec la gamme (JSON local)', () {
    final g = GammeRecord(
      id: 'g',
      workshopId: 'w',
      problem: Problem(targetCycleTime: 1, operations: diamond()),
    );
    expect(g.toJson().containsKey('graph_positions'), isFalse);
    g.graphPositions = {
      'A': [10, 20],
    };
    final back = GammeRecord.fromJson(g.toJson());
    expect(back.graphPositions, {
      'A': [10.0, 20.0],
    });
    expect(back.problem.toJson().containsKey('graph_positions'), isFalse);
  });
}
