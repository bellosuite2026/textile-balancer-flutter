// Outils des tests du catalogue d'algorithmes (lot P2-c) : réponses enregistrées du
// serveur de production et état « cloud en ligne » avec un serveur simulé.
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:textile_balancer_flutter/data/api_client.dart';
import 'package:textile_balancer_flutter/data/local_store.dart';
import 'package:textile_balancer_flutter/data/records.dart';
import 'package:textile_balancer_flutter/data/repository.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';
import 'package:textile_balancer_flutter/state/app_state.dart';

Object? algoFixture(String n) => jsonDecode(File('test/fixtures/api/algorithms/$n.json').readAsStringSync());
Map<String, dynamic> algoMap(String n) => (algoFixture(n) as Map).cast<String, dynamic>();

Problem chemiseProblem() => Problem.fromJson(
  ((jsonDecode(File('test/fixtures/engine/chemise_c150_full.json').readAsStringSync()) as Map)['problem'] as Map)
      .cast<String, dynamic>(),
);

class SignedInApi extends ApiClient {
  SignedInApi(http.Client c) : super(httpClient: c, base: 'https://api.test');
  @override
  String? get accessToken => 'test-token';
}

/// État « cloud en ligne » avec un serveur simulé qui rejoue les réponses enregistrées.
Future<(AppState, List<http.Request>)> cloudState({bool online = true}) async {
  final calls = <http.Request>[];
  final client = MockClient((req) async {
    if (!online) throw const SocketException('hors ligne');
    calls.add(req);
    final p = req.url.path;
    if (p == '/v1/algorithms') {
      return http.Response.bytes(
        utf8.encode(File('test/fixtures/api/algorithms/catalog.json').readAsStringSync()),
        200,
      );
    }
    if (p == '/v1/algorithms/run') {
      final b = jsonDecode(req.body) as Map;
      final name = switch (b['algorithm']) {
        'u_line' => 'chemise_u_line',
        'comsoal' => 'chemise_comsoal',
        'lcr' => 'chemise_lcr',
        'two_sided' => 'two_sided',
        'mixed_model' => 'mixed_fpa01',
        _ => 'chemise_rpw',
      };
      return http.Response.bytes(
        utf8.encode(File('test/fixtures/api/algorithms/$name.json').readAsStringSync()),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    if (p.endsWith('/runs')) return http.Response('{"id":"r-9","status":"queued"}', 202);
    return http.Response('{}', 200);
  });
  final repo = Repository(MemoryLocalStore());
  final s = AppState(repo: repo, api: SignedInApi(client), enableNetwork: false);
  await s.init();
  s.mode = AppMode.cloud;
  s.net = online ? NetStatus.online : NetStatus.offline;
  final w = WorkshopRecord(id: 'org-1', name: 'Atelier', kind: 'cloud', role: 'methodes');
  await repo.saveWorkshop(w);
  s.workshop = w;
  return (s, calls);
}
