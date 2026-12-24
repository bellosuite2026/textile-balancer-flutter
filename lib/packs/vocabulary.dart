/// Couche de vocabulaire : `t(context, 'station')` → « Poste » (textile, fr),
/// « مركز عمل » (ar), « Workstation » (en).
///
/// Résolution : terme du pack actif dans la langue active (repli : français) → terme du
/// pack par défaut (textile) → libellé d'interface générique ([kCoreStrings]) → la clé elle-même (repérable à l'écran).
///
/// Choix technique : les termes métier sont des données chargées à l'exécution (packs
/// JSON), ce qu'un générateur de code (ARB/gen-l10n, slang) ne couvre pas ; on garde donc
/// un résolveur simple sans dépendance. Les libellés génériques pourront migrer vers
/// ARB (gen-l10n, intégré à Flutter) quand tous les écrans seront traduits (docs/PACKS.md).
library;

import 'package:flutter/widgets.dart';

import 'pack_registry.dart';

/// Libellés d'interface indépendants de l'industrie (navigation, titres de tableaux de bord).
const kCoreStrings = <String, Map<String, String>>{
  'nav.dashboard': {'fr': 'Tableau de bord', 'ar': 'لوحة القيادة', 'en': 'Dashboard'},
  'nav.home_short': {'fr': 'Accueil', 'ar': 'الرئيسية', 'en': 'Home'},
  'nav.new_run': {'fr': 'Nouveau calcul', 'ar': 'حساب جديد', 'en': 'New calculation'},
  'nav.run_short': {'fr': 'Calcul', 'ar': 'حساب', 'en': 'Calculate'},
  'nav.history': {'fr': 'Historique', 'ar': 'السجل', 'en': 'History'},
  'nav.production': {'fr': 'Production', 'ar': 'الإنتاج', 'en': 'Production'},
  'nav.analysis': {'fr': 'Analyse', 'ar': 'التحليل', 'en': 'Analysis'},
  'nav.settings': {'fr': 'Atelier & compte', 'ar': 'الورشة والحساب', 'en': 'Workshop & account'},
  'home.recent_runs': {'fr': 'Derniers calculs', 'ar': 'آخر الحسابات', 'en': 'Recent calculations'},
  'home.get_started': {'fr': 'Démarrer', 'ar': 'ابدأ', 'en': 'Get started'},
  'gamme.on_device': {'fr': 'Sur cet appareil', 'ar': 'على هذا الجهاز', 'en': 'On this device'},
  'gamme.on_server': {'fr': 'Sur le serveur', 'ar': 'على الخادم', 'en': 'On the server'},
  'gamme.diagnostic': {'fr': 'Diagnostic', 'ar': 'التشخيص', 'en': 'Diagnostics'},
  'settings.industry': {'fr': 'Secteur d\'activité', 'ar': 'قطاع النشاط', 'en': 'Industry'},
  'settings.language': {'fr': 'Langue', 'ar': 'اللغة', 'en': 'Language'},
  'settings.pack_version': {'fr': 'Version du pack', 'ar': 'إصدار الحزمة', 'en': 'Pack version'},
  'settings.pack_machines': {'fr': 'Équipements', 'ar': 'التجهيزات', 'en': 'Equipment'},
  'settings.pack_draft': {'fr': 'ébauche', 'ar': 'مسودة', 'en': 'draft'},
};

/// Noms des langues dans leur propre écriture.
const kLanguageNames = {'fr': 'Français', 'ar': 'العربية', 'en': 'English'};

/// Résolution pure (sans contexte) : utile aux tests, aux exports et au code hors widgets.
String tr(String key, {PackController? packs}) {
  final c = packs ?? PackController.instance;
  final lang = c.language;
  if (c.loaded) {
    final v = c.active.term(key, lang) ?? c.registry[kDefaultPackId]?.term(key, lang);
    if (v != null) return v;
  }
  final core = kCoreStrings[key];
  if (core != null) return core[lang] ?? core['fr']!;
  return key;
}

/// Terme ou libellé dans la langue et le pack actifs ; reconstruit le widget appelant
/// quand le pack ou la langue change (si l'arbre contient un [PackScope]).
String t(BuildContext context, String key) {
  final scope = context.dependOnInheritedWidgetOfExactType<PackScope>();
  return tr(key, packs: scope?.notifier);
}

/// Diffuse le [PackController] dans l'arbre et reconstruit les écrans à chaque changement.
class PackScope extends InheritedNotifier<PackController> {
  const PackScope({super.key, required PackController super.notifier, required super.child});

  static PackController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PackScope>()?.notifier ?? PackController.instance;
}
