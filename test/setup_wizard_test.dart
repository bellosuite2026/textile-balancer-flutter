// Assistant de démarrage (P1-b) : nouvel atelier → secteur → langue → unités et
// cadence → exemple du pack → résumé ; choix enregistrés ; accès depuis Atelier & compte.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:textile_balancer_flutter/app.dart';
import 'package:textile_balancer_flutter/data/api_client.dart';
import 'package:textile_balancer_flutter/data/local_store.dart';
import 'package:textile_balancer_flutter/data/repository.dart';
import 'package:textile_balancer_flutter/engine/engine.dart';
import 'package:textile_balancer_flutter/features/settings/settings_screen.dart';
import 'package:textile_balancer_flutter/features/setup/setup_wizard_screen.dart';
import 'package:textile_balancer_flutter/packs/pack_registry.dart';
import 'package:textile_balancer_flutter/state/app_state.dart';

import 'support/fx.dart';

Future<AppState> _newWorkshop({bool wizard = true}) async {
  final s = AppState(repo: Repository(MemoryLocalStore()), api: ApiClient(), enableNetwork: false, setupWizard: wizard);
  await s.init();
  await s.startLocalMode();
  return s;
}

void main() {
  final global = PackController.instance;
  tearDown(() {
    global.setLanguage('fr');
    global.activate(kDefaultPackId);
  });

  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('nouvel atelier : chaussure, arabe, 8 h / 400 paires, exemple derby importé', (tester) async {
    bigScreen(tester);
    late AppState s;
    await tester.runAsync(() async => s = await _newWorkshop());
    expect(s.needsSetup, isTrue);
    await tester.pumpWidget(TextileBalancerApp(state: s));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Assistant de démarrage'), findsOneWidget);

    // 1. Secteur
    await tapVisible(tester, find.byKey(const ValueKey('wiz-pack-chaussure')));
    expect(s.industryPackId, 'chaussure');
    await tapVisible(tester, find.byKey(const ValueKey('wiz-next')));
    // 2. Langue : l'assistant passe en arabe (droite à gauche)
    await tapVisible(tester, find.byKey(const ValueKey('wiz-lang-ar')));
    expect(find.text('مساعد البدء'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('مساعد البدء'))), TextDirection.rtl);
    await tapVisible(tester, find.byKey(const ValueKey('wiz-next')));
    // 3. Unités et cadence : défauts du pack (paquets de 12, objectif = 8 h / 1,2 min)
    expect(find.text('ساعات العمل في اليوم'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('wiz-hours'))).controller!.text, '8');
    expect(tester.widget<TextField>(find.byKey(const ValueKey('wiz-target'))).controller!.text, '400');
    expect(tester.widget<TextField>(find.byKey(const ValueKey('wiz-bundle'))).controller!.text, '12');
    expect(find.textContaining('1,2 دقيقة / زوج'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('wiz-next')));
    // 4. Démarrage : exemple du pack proposé par défaut
    expect(find.text('حذاء ديربي رجالي (مثال)'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('wiz-next')));
    // 5. Résumé
    expect(find.text('رزم من 12 أزواج'), findsOneWidget);
    expect(find.text('العربية'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('wiz-finish')));
      for (var i = 0; i < 20 && s.gammes.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pump(const Duration(milliseconds: 300));

    expect(s.needsSetup, isFalse);
    expect(find.text('مساعد البدء'), findsNothing);
    expect(find.text('لوحة القيادة'), findsWidgets); // tableau de bord, en arabe
    final id = s.workshop!.id;
    expect(s.repo.setting('setup:$id'), 'done');
    expect(s.repo.setting('pack:$id'), 'chaussure');
    expect(s.repo.setting('language'), 'ar');
    expect(s.hoursPerDay, 8);
    expect(s.dailyTarget, 400);
    expect(s.bundleSize, 12);
    expect(s.taktFromDemand, 1.2);
    expect(s.gammes.length, 1);
    final p = s.gammes.single.problem;
    expect(p.name, 'حذاء ديربي رجالي (مثال)');
    expect(p.operations.length, 35);
    expect(p.targetCycleTime, 1.2);
    expect(solveRpw(p).stationsUsed, 31);
  });

  testWidgets('« Plus tard » ferme l\'assistant ; il reste accessible depuis Atelier & compte (partir de zéro)', (tester) async {
    bigScreen(tester);
    late AppState s;
    await tester.runAsync(() async => s = await _newWorkshop());
    await tester.pumpWidget(TextileBalancerApp(state: s));
    await tester.pump(const Duration(milliseconds: 300));
    await tapVisible(tester, find.byKey(const ValueKey('wiz-later')));
    expect(s.needsSetup, isFalse);
    expect(s.industryPackId, 'textile');

    await tester.pumpWidget(wrap(s, const SettingsScreen()));
    await tester.pump();
    await tapVisible(tester, find.byKey(const ValueKey('open-setup-wizard')));
    expect(find.byType(SetupWizardScreen), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tapVisible(tester, find.byKey(const ValueKey('wiz-next')));
    }
    await tapVisible(tester, find.byKey(const ValueKey('wiz-scratch')));
    await tapVisible(tester, find.byKey(const ValueKey('wiz-next')));
    expect(find.text('Paquets de 10'), findsOneWidget); // textile : paquets de 10 (défaut du pack)
    await tester.ensureVisible(find.byKey(const ValueKey('wiz-finish')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('wiz-finish')));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    expect(s.dailyTarget, 320); // 8 h / 1,5 min (exemple chemise)
    await tester.pumpAndSettle();
    expect(find.byType(SetupWizardScreen), findsNothing); // retour aux réglages
    expect(find.byKey(const ValueKey('open-setup-wizard')), findsOneWidget);
    expect(s.gammes, isEmpty);
    expect(s.dailyTarget, 320); // 8 h / 1,5 min (exemple chemise)
    expect(s.bundleSize, 10);
  });

  test('sans le drapeau (tests d\'écrans, ateliers existants), l\'assistant ne s\'ouvre pas tout seul', () async {
    final s = await _newWorkshop(wizard: false);
    expect(s.needsSetup, isFalse);
    expect(s.bundleSize, 10);
    expect(s.taktFromDemand, isNull);
  });
}
