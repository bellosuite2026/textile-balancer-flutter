// Lot P2-c : catalogue d'algorithmes serveur (lecture, formulaire, requêtes, résultats).
// Les réponses sont enregistrées depuis le serveur de production (test/fixtures/api/algorithms).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:textile_balancer_flutter/data/algorithms.dart';
import 'package:textile_balancer_flutter/data/api_client.dart';
import 'package:textile_balancer_flutter/data/local_store.dart';
import 'package:textile_balancer_flutter/data/records.dart';
import 'package:textile_balancer_flutter/data/repository.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';
import 'package:textile_balancer_flutter/state/app_state.dart';

import 'support/algo_fx.dart';

Future<void> settle(AppState s) async {
  while (s.syncing) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  group('catalogue', () {
    test('lecture du catalogue serveur : 10 algorithmes, paramètres et secteurs', () {
      final cat = parseCatalog(algoFixture('catalog'));
      expect(cat.map((a) => a.name), [
        'rpw',
        'cp_sat',
        'lcr',
        'kilbridge_wester',
        'comsoal',
        'annealing',
        'salbp_cpsat',
        'u_line',
        'mixed_model',
        'two_sided', //
      ]);
      final u = cat.firstWhere((a) => a.name == 'u_line');
      expect(u.problemType, startsWith('ULBP'));
      expect(u.sectors, contains('cablage'));
      expect(u.formParams.map((p) => p.name), ['mode', 'stations', 'time_limit_seconds', 'workers', 'seed']);
      expect(u.formParams.first.choices, ['1', '2', 'E']);
      final mm = cat.firstWhere((a) => a.name == 'mixed_model');
      // listes et dictionnaires (variantes, temps) viennent de la gamme : pas dans le formulaire
      expect(mm.formParams.map((p) => p.name), isNot(contains('variants')));
      expect(mm.formParams.firstWhere((p) => p.name == 'mode').displayChoices, ['moyenne', 'par_variante']);
      expect(cat.first.isLocal, isTrue);
      expect(cat[1].isLocal, isFalse);
    });

    test('liste de repli = même catalogue que le serveur (noms, paramètres)', () {
      final srv = parseCatalog(algoFixture('catalog'));
      final fb = fallbackCatalog;
      expect(fb.map((a) => a.name), srv.map((a) => a.name));
      for (var i = 0; i < fb.length; i++) {
        expect(
          fb[i].params.map((p) => '${p.name}:${p.type}:${p.defaultValue}'),
          srv[i].params.map((p) => '${p.name}:${p.type}:${p.defaultValue}'),
        );
      }
    });

    test('descriptions fr / ar / en pour chaque algorithme ; entrées illisibles ignorées', () {
      for (final a in fallbackCatalog) {
        for (final l in const ['fr', 'ar', 'en']) {
          expect(a.describe(l), isNotEmpty, reason: '${a.name} $l');
        }
        expect(kAlgorithmTexts[a.name], isNotNull);
      }
      expect(fallbackCatalog.firstWhere((a) => a.name == 'two_sided').describe('en'), contains('Two-sided'));
      expect(parseCatalog({'x': 1}), isEmpty);
      expect(
        parseCatalog([
          {'label': 'sans nom'},
          3,
          {'name': 'lcr'},
        ]).single.name,
        'lcr',
      );
    });
  });

  group('formulaire de paramètres', () {
    final cat = parseCatalog(algoFixture('catalog'));
    AlgorithmInfo a(String n) => cat.firstWhere((x) => x.name == n);

    test('valeurs par défaut puis typage (entier, réel avec virgule, choix, case)', () {
      final ann = a('annealing');
      final d = defaultFormValues(ann);
      expect(d['iterations'], '120');
      expect(d['time_limit_seconds'], '10.0');
      expect(coerceParams(ann, d), {
        'iterations': 120,
        'seed': 1,
        'time_limit_seconds': 10.0,
        'initial_temperature': 30.0,
        'cooling': 0.96,
      });
      expect(coerceParams(a('u_line'), {'mode': 'E', 'stations': '', 'time_limit_seconds': '7,5'}), {
        'mode': 'E',
        'time_limit_seconds': 7.5,
      });
      expect(coerceParams(a('mixed_model'), {'mode': 'par_variante', 'sequence': 'false', 'tolerance': '1,1'}), {
        'mode': 'par_variante',
        'tolerance': 1.1,
        'sequence': false,
      });
      expect(coerceParams(a('rpw'), {'x': '1'}), isEmpty);
    });

    test('erreurs explicites : texte, bornes, choix inconnu', () {
      expect(() => coerceParams(a('comsoal'), {'iterations': 'beaucoup'}), throwsA(isA<FormatException>()));
      expect(
        () => coerceParams(a('comsoal'), {'iterations': '0'}),
        throwsA(predicate((e) => e is FormatException && e.message.contains('minimum'))),
      );
      expect(
        () => coerceParams(a('u_line'), {'time_limit_seconds': '900'}),
        throwsA(predicate((e) => e is FormatException && e.message.contains('maximum 300'))),
      );
      expect(() => coerceParams(a('u_line'), {'mode': '3'}), throwsA(isA<FormatException>()));
    });
  });

  group('requêtes', () {
    test('corps de /v1/algorithms/run : gamme complète avec variantes et côtés', () {
      final p = Problem(
        targetCycleTime: 10,
        operations: [
          Operation(id: 'A', duration: 4, side: 'L'),
          Operation(id: 'B', duration: 5, predecessors: ['A'], variantTimes: {'V1': 5, 'V2': 6}),
        ],
        variants: [
          ProductVariant(id: 'V1', demand: 2),
          ProductVariant(id: 'V2', demand: 1),
        ],
      )..mixedModelMode = 'variant';
      final b = algorithmRunBody(p, 'two_sided', {'time_limit_seconds': 5});
      expect(b['algorithm'], 'two_sided');
      expect(b['params'], {'time_limit_seconds': 5});
      final ops = (b['problem'] as Map)['operations'] as List;
      expect(ops[0]['side'], 'L');
      expect((ops[1] as Map).containsKey('side'), isFalse); // côté vide : rien d'envoyé
      expect(ops[1]['variant_times'], {'V1': 5, 'V2': 6});
      expect((b['problem'] as Map)['variants'], hasLength(2));
      expect((b['problem'] as Map)['mixed_model_mode'], 'variant');
      expect(jsonDecode(jsonEncode(b)), isA<Map>());
    });

    test('côté : lecture tolérante, aller-retour JSON, gamme habituelle inchangée', () {
      expect(['L', 'g', 'gauche', 'Right', 'D', 'e', 'X', '', 'haut'].map(normalizeSide).toList(), [
        'L',
        'L',
        'L',
        'R',
        'R',
        'E',
        'E',
        '',
        '',
      ]);
      final o = Operation.fromJson({'id': 'A', 'duration': 1, 'side': 'droite'});
      expect(o.side, 'R');
      expect(o.copy().side, 'R');
      expect(Operation(id: 'B', duration: 1).toJson().containsKey('side'), isFalse);
    });

    test('RunCreate (historique cloud) : algorithm + params seulement si choisis', () async {
      final bodies = <Map>[];
      final api = SignedInApi(
        MockClient((req) async {
          bodies.add(jsonDecode(req.body) as Map);
          return http.Response('{"id":"r-1","status":"queued"}', 202);
        }),
      );
      final p = Problem(targetCycleTime: 1, operations: [Operation(id: 'A', duration: 0.5)]);
      await api.createRun('org', problem: p);
      await api.createRun('org', problem: p, algorithm: 'comsoal', params: {'seed': 3});
      expect(bodies[0].containsKey('algorithm'), isFalse);
      expect(bodies[0].containsKey('params'), isFalse);
      expect(bodies[1]['algorithm'], 'comsoal');
      expect(bodies[1]['params'], {'seed': 3});
      expect(bodies[1]['solver'], 'rpw');
    });
  });

  group('résultats enregistrés du serveur', () {
    test('ligne en U (chemise, 12 postes) : ordre aller / retour cohérent avec les précédences', () {
      final r = AlgorithmRun.fromJson(algoMap('chemise_u_line'));
      expect(r.algorithm, 'u_line');
      expect(r.result.stationsUsed, 12);
      expect(r.result.efficiency, 91.7);
      final p = chemiseProblem();
      final order = uLineOrder(p, r.result);
      expect(order, hasLength(12));
      // chaque opération affectée apparaît une fois par poste où elle figure
      final placed = [
        for (final s in order) ...[...s.outbound, ...s.inbound],
      ];
      expect(placed.length, r.result.stationDetails.fold<int>(0, (n, s) => n + s.operations.length));
      // flux : position aller k, retour 2N+1-k ; aucun précédent placé après son successeur
      final n = order.length;
      final pos = <String, int>{};
      for (final s in order) {
        for (final o in s.outbound) {
          pos.putIfAbsent(o, () => s.station);
        }
        for (final o in s.inbound) {
          pos.putIfAbsent(o, () => 2 * n + 1 - s.station);
        }
      }
      for (final o in p.operations) {
        for (final q in o.predecessors) {
          if (pos[q] != null && pos[o.id] != null) expect(pos[q]! <= pos[o.id]!, isTrue, reason: '$q → ${o.id}');
        }
      }
      expect(order.any((s) => s.inbound.isNotEmpty), isTrue); // la ligne est bien « pliée »
    });

    test('ligne bilatérale : 3 positions, 6 postes, côtés G/D', () {
      final r = AlgorithmRun.fromJson(algoMap('two_sided'));
      expect(r.extra['positions'], 3);
      final l = twoSidedLayout(r.extra);
      expect(l, hasLength(6));
      expect(l.map((s) => s.position).toSet(), {1, 2, 3});
      expect(l.map((s) => s.side).toSet(), {'L', 'R'});
      expect(l.first.position, 1);
      expect(r.result.status, 'OPTIMAL');
    });

    test('multi-variantes FPA-01 par variante : 11 postes, 76,94 %, séquence lissée', () {
      final r = AlgorithmRun.fromJson(algoMap('mixed_fpa01'));
      expect(r.result.stationsUsed, 11);
      final a = mixedAnalysisFromJson(r.extra)!;
      expect(a.weightedEfficiency, 76.94);
      expect(a.variantIds, ['BASE', 'CONF', 'PREM']);
      expect(a.loads, hasLength(11));
      expect(a.overloads, isEmpty);
      final sq = sequencingFromJson(r.extra)!;
      expect(sq.demand, {'BASE': 10, 'CONF': 7, 'PREM': 3});
      expect(sq.leveled.sequence, hasLength(20));
      expect(sq.batch.sequence.first, 'BASE');
      expect(mixedAnalysisFromJson(const {}), isNull);
      expect(sequencingFromJson(const {'sequencing': 1}), isNull);
    });

    test('calcul enregistré (GET /runs/{id}) : algorithme, paramètres, disposition bilatérale', () {
      final row = algoMap('saved_run_two_sided');
      final rec = RunRecord.fromCloud('org', row, null);
      expect(rec.algorithm, 'two_sided');
      expect(rec.method, 'two_sided');
      expect(rec.params, {'time_limit_seconds': 5});
      expect(rec.extra['positions'], 3);
      expect(twoSidedLayout(rec.extra), hasLength(6));
      // aller-retour dans le stockage local
      final back = RunRecord.fromJson(jsonDecode(jsonEncode(rec.toJson())) as Map<String, dynamic>);
      expect(back.algorithm, 'two_sided');
      expect(back.params, {'time_limit_seconds': 5});
      expect(twoSidedLayout(back.extra), hasLength(6));
    });

    test('calcul historique sans algorithme : enregistrement inchangé', () {
      final rec = RunRecord.fromCloud('org', {
        'id': 'x',
        'kind': 'balance',
        'solver': 'cp_sat',
        'params': {'time_limit_seconds': 20},
      }, null);
      expect(rec.algorithm, isNull);
      expect(rec.method, 'cp_sat');
      expect(rec.params, isEmpty);
      final j = rec.toJson();
      expect(j.containsKey('algorithm'), isFalse);
      expect(j.containsKey('params'), isFalse);
      expect(j.containsKey('extra'), isFalse);
    });

    test('comparaison : meilleure ligne = moins de postes puis rendement puis lissage', () {
      final rows = [
        for (final n in ['rpw', 'u_line', 'comsoal'])
          ComparisonRow.fromResult(n, n, AlgorithmRun.fromJson(algoMap('chemise_$n')).result),
        ComparisonRow.failed('x', 'x', 'erreur'),
      ];
      expect(bestRow(rows)!.algorithm, 'u_line');
      expect(rows.map((r) => r.stations), [16, 12, 16, null]);
      expect(bestRow(rows.where((r) => r.algorithm != 'u_line').toList())!.algorithm, 'comsoal'); // lissage 2,28 < 2,32
      expect(bestRow([ComparisonRow.failed('x', 'x', 'e')]), isNull);
    });
  });

  group('état de l\'application', () {
    test('catalogue : repli sans réseau, puis serveur mis en cache', () async {
      final (s, calls) = await cloudState();
      expect(s.algorithms.map((a) => a.name), contains('two_sided')); // repli
      expect(s.algorithmsFromServer, isFalse);
      await s.refreshAlgorithms(); // enableNetwork=false : pas d'appel
      expect(calls, isEmpty);
      final s2 = AppState(repo: s.repo, api: s.api, enableNetwork: true);
      await s2.init();
      s2.mode = AppMode.cloud;
      s2.net = NetStatus.online;
      await s2.refreshAlgorithms();
      expect(calls.where((c) => c.url.path == '/v1/algorithms'), hasLength(1));
      expect(s2.algorithmsFromServer, isTrue);
      expect(s.repo.setting('algorithms_cache'), isNotNull);
      expect(s2.algorithmLabel('u_line'), 'Ligne en U (ULBP)');
      expect(s2.algorithmLabel('rpw'), 'Poids positionnel (RPW)');
      expect(s2.algorithmLabel('inconnu'), 'inconnu');
    });

    test('algorithme serveur : calcul, historique local (algorithme + paramètres), copie cloud', () async {
      final (s, calls) = await cloudState();
      final p = chemiseProblem();
      final rec = await s.runAlgorithm(p, 'u_line', params: {'time_limit_seconds': 10.0});
      expect(rec.algorithm, 'u_line');
      expect(rec.source, 'server');
      expect(rec.result!.stationsUsed, 12);
      expect(rec.params, {'time_limit_seconds': 10.0});
      expect(rec.pushState, 'pending');
      final run = calls.firstWhere((c) => c.url.path == '/v1/algorithms/run');
      final body = jsonDecode(run.body) as Map;
      expect(body['algorithm'], 'u_line');
      expect(body['params'], {'time_limit_seconds': 10.0});
      expect(run.headers['authorization'] ?? run.headers['Authorization'], 'Bearer test-token');
      // synchronisation : RunCreate avec algorithm/params et la gamme complète
      await settle(s);
      await s.sync();
      await settle(s);
      final create = calls.lastWhere((c) => c.url.path.endsWith('/runs'));
      final cb = jsonDecode(create.body) as Map;
      expect(cb['algorithm'], 'u_line');
      expect(cb['params'], {'time_limit_seconds': 10.0});
      expect(cb['problem'], isNotNull);
      expect(cb.containsKey('problem_id'), isFalse);
      expect(s.repo.run(rec.id)!.cloudId, 'r-9');
      expect(s.repo.run(rec.id)!.algorithm, 'u_line');
    });

    test(
      'par défaut rien ne change : RPW sur l\'appareil, aucun appel serveur, pas d\'algorithme enregistré',
      () async {
        final (s, calls) = await cloudState();
        final p = chemiseProblem();
        final rec = await s.runAlgorithm(p, kDefaultAlgorithm);
        expect(rec.source, 'local');
        expect(rec.solver, 'rpw');
        expect(rec.algorithm, isNull);
        expect(rec.result!.stationsUsed, 16);
        expect(calls.where((c) => c.url.path.startsWith('/v1/algorithms')), isEmpty);
      },
    );

    test('hors ligne : message clair, RPW toujours disponible pour la comparaison', () async {
      final (s, _) = await cloudState(online: false);
      final p = chemiseProblem();
      await expectLater(
        s.runAlgorithm(p, 'comsoal'),
        throwsA(predicate((e) => e is ApiException && e.message.contains('seuls les algorithmes de cet appareil'))),
      );
      final r = await s.computeAlgorithm(p, 'rpw', const {});
      expect(r.result.stationsUsed, 16);
    });
    test('gamme modifiée pendant son envoi : la version locale est gardée puis renvoyée', () async {
      late AppState s;
      GammeRecord? g;
      var posts = 0;
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/problems')) {
          posts++;
          if (posts == 1) {
            // l'utilisateur renseigne un côté pendant l'envoi
            final cur = s.repo.gamme(g!.id)!;
            cur.problem.operations.first.side = 'L';
            await s.saveGamme(cur);
          }
          return http.Response('{"id":"p-$posts"}', 201);
        }
        return http.Response('{}', 200);
      });
      s = AppState(repo: Repository(MemoryLocalStore()), api: SignedInApi(client), enableNetwork: false);
      await s.init();
      s.mode = AppMode.cloud;
      s.net = NetStatus.online;
      final w = WorkshopRecord(id: 'org-1', name: 'Atelier', kind: 'cloud', role: 'methodes');
      await s.repo.saveWorkshop(w);
      s.workshop = w;
      g = await s.saveGamme(s.newGamme(Problem(targetCycleTime: 1, operations: [Operation(id: 'A', duration: 0.5)])));
      for (var i = 0; i < 3; i++) {
        await settle(s);
        await s.sync();
      }
      await settle(s);
      final cur = s.repo.gamme(g.id)!;
      expect(cur.problem.operations.first.side, 'L');
      expect(posts, 2);
      expect(cur.dirty, isFalse);
      expect(s.repo.outbox(), isEmpty);
    });
  });
}
