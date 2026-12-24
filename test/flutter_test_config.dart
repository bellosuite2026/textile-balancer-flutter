// Configuration commune à tous les tests : charge les packs métier embarqués
// (lecture directe des fichiers, synchrone) et active le pack textile en français,
// comme `main()` le fait au démarrage de l'application.
import 'dart:async';
import 'dart:io';

import 'package:textile_balancer_flutter/packs/pack_registry.dart';

PackRegistry loadPacksFromDisk() {
  final index = File('assets/packs/index.json').readAsStringSync();
  final ids = RegExp(r'"packs"\s*:\s*\[([^\]]*)\]').firstMatch(index)![1]!
      .split(',').map((s) => s.trim().replaceAll('"', '')).where((s) => s.isNotEmpty);
  return PackRegistry.fromSources({for (final id in ids) id: File('assets/packs/$id/pack.json').readAsStringSync()});
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  PackController.instance = PackController(showDrafts: false)..attach(loadPacksFromDisk());
  await testMain();
}
