// Packs métier (P1-a) : chargeur et validation, registre, vocabulaire fr/ar/en,
// parité du pack textile, persistance par atelier, sélecteur « Secteur d'activité », RTL.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:textile_balancer_flutter/app.dart';
import 'package:textile_balancer_flutter/core/format.dart';
import 'package:textile_balancer_flutter/data/api_client.dart';
import 'package:textile_balancer_flutter/data/local_store.dart';
import 'package:textile_balancer_flutter/data/repository.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';
import 'package:textile_balancer_flutter/features/settings/settings_screen.dart';
import 'package:textile_balancer_flutter/packs/industry_pack.dart';
import 'package:textile_balancer_flutter/packs/pack_registry.dart';
import 'package:textile_balancer_flutter/packs/vocabulary.dart';
import 'package:textile_balancer_flutter/state/app_state.dart';

import 'flutter_test_config.dart';
import 'support/fx.dart';

String _src(String id) => File('assets/packs/$id/pack.json').readAsStringSync();
Map<String, dynamic> _json(String id) => (jsonDecode(_src(id)) as Map).cast<String, dynamic>();

List<String> _errors(Map<String, dynamic> j) {
  try {
    IndustryPack.fromJson(j);
    return const [];
  } on PackFormatException catch (e) {
    return e.errors;
  }
}

void main() {
  final global = PackController.instance;
  tearDown(() {
    // Chaque test repart du pack textile en français.
    PackController.instance = global;
    global.setLanguage('fr');
    global.activate(kDefaultPackId);
  });

  group('chargeur', () {
    test('pack textile : valide, versionné, 38 machines identiques à la bibliothèque d\'origine', () {
      final p = IndustryPack.fromJsonString(_src('textile'));
      expect(p.id, 'textile');
      expect(p.version.toString(), '1.0.0');
      expect(p.schemaVersion, kPackSchemaVersion);
      expect(p.isDraft, isFalse);
      expect(p.machines.length, 38);
      final lib = p.toMachineLibrary();
      expect(lib.machines['piqueuse_plate']!.label, 'Piqueuse plate 1 aiguille');
      expect(lib.machines['coupe_automatique']!.w, 3.82);
      expect(lib.machines['coupe_automatique']!.d, 2.62);
      expect(lib.machines['convoyeur_suspendu']!.isWorkstation, isFalse);
      expect(lib.machines.keys.first, 'piqueuse_plate');
      expect(lib.machines.keys.last, 'palette_carton');
      expect(lib.zones.length, 8);
      expect(lib.zones['stock'], 'Stock / magasin');
      expect(lib.families.length, 11);
      expect(lib.families['surjeteuse'], contains('surjeteuse_5_fils'));
      expect(p.defaults.timeUnit, 'min');
      expect(p.defaults.flowMode, 'packets');
      expect(p.defaults.bundleSize, 10);
      expect(p.kpis, contains('takt'));
      expect((p.operationCatalogue['articles'] as List), contains('chemise'));
      expect(p.feature('skill_matrix'), isTrue);
      expect(p.feature('inconnu'), isFalse);
    });

    test('la bibliothèque active est celle du pack textile', () {
      expect(MachineLibrary.installed, isTrue);
      expect(machineCatalog.length, 38);
      expect(workshopZones['montage'], 'Montage');
    });

    test('validation : toutes les erreurs sont rassemblées', () {
      final j = _json('textile')
        ..['id'] = 'Mauvais Id'
        ..['version'] = '1.0'
        ..['schema_version'] = kPackSchemaVersion + 1
        ..['status'] = 'beta';
      (j['vocabulary'] as Map).remove('station');
      final m = (j['machines'] as List);
      m.add(Map.of(m.first as Map));
      (m[1] as Map)['w'] = -1;
      j['defaults'] = {'time_unit': 'heures'};
      final errs = _errors(j);
      expect(errs.any((e) => e.startsWith('id :')), isTrue);
      expect(errs.any((e) => e.startsWith('version :')), isTrue);
      expect(errs.any((e) => e.contains('non géré par cette version')), isTrue);
      expect(errs.any((e) => e.startsWith('status :')), isTrue);
      expect(errs.any((e) => e.contains('vocabulary.station')), isTrue);
      expect(errs.any((e) => e.contains('en double')), isTrue);
      expect(errs.any((e) => e.startsWith('machines[1].w')), isTrue);
      expect(errs.any((e) => e.startsWith('defaults :')), isTrue);
    });

    test('validation : le français est obligatoire et les langues sont contrôlées', () {
      final j = _json('textile');
      (j['vocabulary'] as Map)['station'] = {'en': 'Station', 'de': 'Arbeitsplatz'};
      final errs = _errors(j);
      expect(errs, contains('vocabulary.station.fr : le français est obligatoire'));
      expect(errs.any((e) => e.startsWith('vocabulary.station.de')), isTrue);
      expect(() => IndustryPack.fromJsonString('{pas du json'), throwsA(isA<PackFormatException>()));
    });

    test('versions sémantiques comparées numériquement', () {
      expect(PackVersion.tryParse('1.10.0')!.compareTo(PackVersion.tryParse('1.9.3')!), greaterThan(0));
      expect(PackVersion.tryParse('v1'), isNull);
    });
  });

  group('registre', () {
    test('index embarqué : textile et chaussure stables ; une ébauche reste masquée par défaut', () {
      final r = loadPacksFromDisk();
      expect(r.all.map((p) => p.id), containsAll(['textile', 'chaussure']));
      expect(r.loadErrors, isEmpty);
      expect(r.selectable(showDrafts: false).map((p) => p.id), ['textile', 'chaussure']);
      r.register(IndustryPack.fromJson(_json('chaussure')
        ..['id'] = 'essai'
        ..['status'] = 'draft'));
      expect(r.selectable(showDrafts: false).map((p) => p.id), ['textile', 'chaussure']);
      expect(r.selectable(showDrafts: true).map((p) => p.id), ['textile', 'chaussure', 'essai']);
    });

    test('pack invalide ignoré (erreur notée), pack par défaut obligatoire', () {
      final r = PackRegistry.fromSources({'textile': _src('textile'), 'casse': '{"id": "casse"}'});
      expect(r.contains('casse'), isFalse);
      expect(r.loadErrors.single, contains('casse'));
      expect(() => PackRegistry.fromSources({'textile': '{}'}), throwsA(isA<PackFormatException>()));
      expect(() => PackRegistry.fromSources({'chaussure': _src('chaussure')}), throwsStateError);
    });

    test('version plus ancienne refusée, plus récente acceptée', () {
      final r = PackRegistry.fromSources({'textile': _src('textile')});
      final older = _json('textile')..['version'] = '0.9.0';
      expect(() => r.register(IndustryPack.fromJson(older)), throwsStateError);
      r.register(IndustryPack.fromJson(_json('textile')..['version'] = '1.1.0'));
      expect(r['textile']!.version.toString(), '1.1.0');
    });

    test('activation : identifiant inconnu → textile ; pack sans équipements garde la bibliothèque textile', () {
      final c = PackController(showDrafts: true)..attach(loadPacksFromDisk());
      c.activate('inexistant');
      expect(c.active.id, 'textile');
      c.activate('chaussure');
      expect(c.active.id, 'chaussure');
      expect(machineCatalog.containsKey('monteuse_pointe'), isTrue);
      c.registry.register(IndustryPack.fromJson(_json('chaussure')
        ..['id'] = 'vide'
        ..['machines'] = []));
      c.activate('vide');
      expect(machineCatalog.length, 38);
      expect(machineCatalog.containsKey('piqueuse_plate'), isTrue);
      c.activate('textile');
    });
  });

  group('vocabulaire', () {
    test('« station » en fr / ar / en, avec repli', () {
      final c = PackController()..attach(loadPacksFromDisk());
      expect(tr('station', packs: c), 'Poste');
      expect(tr('routing_plural', packs: c), 'Gammes');
      expect(tr('nav.dashboard', packs: c), 'Tableau de bord');
      c.setLanguage('ar');
      expect(c.isRtl, isTrue);
      expect(tr('station', packs: c), 'مركز عمل');
      expect(tr('nav.dashboard', packs: c), 'لوحة القيادة');
      c.setLanguage('en');
      expect(tr('station', packs: c), 'Workstation');
      expect(tr('unit_of_work', packs: c), 'Bundle');
      c.setLanguage('de'); // langue non gérée → français
      expect(c.language, 'fr');
      expect(tr('clé.inconnue', packs: c), 'clé.inconnue');
    });

    test('le pack change le vocabulaire ; terme absent → pack par défaut', () {
      final c = PackController(showDrafts: true)..attach(loadPacksFromDisk());
      c.activate('chaussure');
      expect(tr('unit_of_work', packs: c), 'Paire');
      expect(tr('operator_plural', packs: c), 'Opérateurs');
      expect(tr('skill_matrix', packs: c), 'Matrice de polyvalence');
      c.setLanguage('en');
      expect(tr('unit_of_work', packs: c), 'Pair');
      c.activate('textile');
    });
  });

  test('parité du pack textile : exemple chemise RPW inchangé (13 postes, cycle 1,500, rendement 84,60 %)', () {
    // Fichiers d'exemple référencés par le pack (operation_catalogue.samples.chemise).
    final sample = (PackController.instance.active.operationCatalogue['samples'] as Map)['chemise'] as Map;
    String read(String k) => File('${sample[k]}').readAsStringSync();
    final p = Problem(
      name: 'Chemise homme (exemple)',
      targetCycleTime: 1.5,
      operations: parseSamCsv(read('sam')),
      workstations: parseWorkstationsCsv(read('stations')),
      workers: parseWorkersCsv(read('workers')),
    );
    // Équilibrage RPW pur (opérations + précédences) : valeurs de référence du manuel.
    final r = solveRpw(Problem(name: p.name, targetCycleTime: 1.5, operations: p.operations));
    expect(r.success, isTrue);
    expect(r.stationsUsed, 13);
    expect(fmtNum(r.actualCycleTime, 3), '1,5');
    expect(r.actualCycleTime.toStringAsFixed(3), '1.500');
    expect(fmtPct(r.efficiency, 2), '84,6 %');
    expect(r.efficiency.toStringAsFixed(2), '84.60');
    // Exemple complet (postes et ouvriers de l'atelier) : instantané du comportement actuel.
    final full = solveRpw(p);
    expect(full.stationsUsed, 16);
    expect(full.efficiency.toStringAsFixed(1), '68.8');
    expect(full.status, 'INFEASIBLE_CONSTRAINTS');
  });

  testWidgets('persistance : pack choisi par atelier, langue par appareil', (tester) async {
    final store = MemoryLocalStore();
    final c = PackController(showDrafts: true)..attach(loadPacksFromDisk());
    await tester.runAsync(() async {
      final s = AppState(repo: Repository(store), api: ApiClient(), enableNetwork: false, packs: c);
      await s.init();
      await s.startLocalMode();
      await s.setIndustryPack('chaussure');
      await s.setLanguage('en');
      s.dispose();
      c
        ..activate('textile')
        ..setLanguage('fr');
      final s2 = AppState(repo: Repository(store), api: ApiClient(), enableNetwork: false, packs: c);
      await s2.init();
      expect(s2.workshop, isNotNull);
      expect(c.active.id, 'chaussure');
      expect(s2.industryPackId, 'chaussure');
      expect(c.language, 'en');
      s2.dispose();
    });
    c.activate('textile');
  });

  testWidgets('« Secteur d\'activité » : textile et chaussure proposés (chaussure n\'est plus une ébauche)', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Fx fx;
    await tester.runAsync(() async => fx = await setupFx());
    await tester.pumpWidget(wrap(fx.state, const SettingsScreen()));
    await tester.pump();
    expect(find.text('Secteur d\'activité'), findsOneWidget);
    expect(find.byKey(const ValueKey('pack-textile')), findsOneWidget);
    expect(find.byKey(const ValueKey('pack-chaussure')), findsOneWidget);
    expect(find.textContaining('Version du pack 1.0.0'), findsOneWidget);
    expect(find.textContaining('38 équipements'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('pack-chaussure')));
    await tester.pump();
    expect(fx.state.industryPackId, 'chaussure');
    expect(find.textContaining('Poste · Opérateur · Paire'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('pack-textile')));
    await tester.pump();
    expect(fx.state.industryPackId, 'textile');
  });

  testWidgets('RTL : en arabe l\'application passe de droite à gauche avec les termes du pack', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Fx fx;
    await tester.runAsync(() async => fx = await setupFx());
    await tester.runAsync(() => fx.state.setLanguage('ar'));
    await tester.pumpWidget(TextileBalancerApp(state: fx.state));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('مسارات التصنيع'), findsWidgets); // « Gammes »
    expect(find.text('لوحة القيادة'), findsWidgets); // « Tableau de bord »
    final ctx = tester.element(find.text('لوحة القيادة').first);
    expect(Directionality.of(ctx), TextDirection.rtl);

    await tester.runAsync(() => fx.state.setLanguage('fr'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Gammes'), findsWidgets);
    expect(Directionality.of(tester.element(find.text('Tableau de bord').first)), TextDirection.ltr);
  });
}
