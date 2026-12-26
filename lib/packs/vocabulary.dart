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
  // Éditeur de graphe de précédences (P1-c)
  'graph.tab': {'fr': 'Graphe', 'ar': 'المخطط', 'en': 'Graph'},
  'graph.longest_chain': {'fr': 'Plus longue chaîne', 'ar': 'أطول سلسلة', 'en': 'Longest chain'},
  'graph.links': {'fr': 'liens', 'ar': 'روابط', 'en': 'links'},
  'graph.redundant': {'fr': 'redondants', 'ar': 'زائدة', 'en': 'redundant'},
  'graph.hint': {
    'fr': 'Glissez depuis le rond d\'une opération vers une autre pour créer un lien. Touchez un lien pour le sélectionner.',
    'ar': 'اسحب من الدائرة الموجودة على عملية نحو عملية أخرى لإنشاء رابط. المس رابطًا لتحديده.',
    'en': 'Drag from an operation\'s dot onto another to create a link. Tap a link to select it.',
  },
  'graph.search': {'fr': 'Rechercher', 'ar': 'بحث', 'en': 'Search'},
  'graph.all_zones': {'fr': 'Toutes les zones', 'ar': 'كل المناطق', 'en': 'All zones'},
  'graph.critical': {'fr': 'Chaîne critique', 'ar': 'السلسلة الحرجة', 'en': 'Critical chain'},
  'graph.stations': {'fr': 'Couleurs des postes', 'ar': 'ألوان المراكز', 'en': 'Station colours'},
  'graph.refused_cycle': {
    'fr': 'Lien refusé : il créerait un cycle ({path}).',
    'ar': 'تم رفض الرابط: سيُنشئ حلقة ({path}).',
    'en': 'Link refused: it would create a cycle ({path}).',
  },
  'graph.refused_duplicate': {'fr': 'Ce lien existe déjà.', 'ar': 'هذا الرابط موجود مسبقًا.', 'en': 'This link already exists.'},
  'graph.cycle_in_gamme': {
    'fr': 'La gamme contient un cycle : {ops}. Supprimez un des liens en rouge.',
    'ar': 'يحتوي المسار على حلقة: {ops}. احذف أحد الروابط الحمراء.',
    'en': 'The routing contains a cycle: {ops}. Delete one of the red links.',
  },
  // Catalogue d'algorithmes serveur (P2-c)
  'algo.method': {'fr': 'Méthode', 'ar': 'الطريقة', 'en': 'Method'},
  'algo.on_device': {'fr': 'sur cet appareil', 'ar': 'على هذا الجهاز', 'en': 'on this device'},
  'algo.on_server': {'fr': 'serveur', 'ar': 'الخادم', 'en': 'server'},
  'algo.server_suffix': {'fr': ' (serveur)', 'ar': ' (الخادم)', 'en': ' (server)'},
  'algo.unavailable': {'fr': ' — indisponible', 'ar': ' — غير متاح', 'en': ' — unavailable'},
  'algo.params': {'fr': 'Paramètres', 'ar': 'المعلمات', 'en': 'Parameters'},
  'algo.no_params': {'fr': 'Aucun paramètre.', 'ar': 'لا توجد معلمات.', 'en': 'No parameters.'},
  'algo.default_choice': {'fr': 'défaut du serveur', 'ar': 'افتراضي الخادم', 'en': 'server default'},
  'algo.sides': {'fr': 'Côté de chaque opération', 'ar': 'جانب كل عملية', 'en': 'Side of each operation'},
  'algo.sides_hint': {
    'fr':
        'G = gauche, D = droite, G/D ou — = indifférent. Gauche : {l} · droite : {r} · indifférent : {e}. Enregistré avec la gamme.',
    'ar': 'G = يسار، D = يمين، G/D أو — = غير محدد. يسار: {l} · يمين: {r} · غير محدد: {e}. يُحفظ مع المسار.',
    'en': 'G = left, D = right, G/D or — = either. Left: {l} · right: {r} · either: {e}. Saved with the routing.',
  },
  'algo.offline': {
    'fr':
        'Hors ligne : seuls RPW et les modes multi-variantes de l\'appareil sont disponibles. Les autres algorithmes demandent le serveur.',
    'ar': 'غير متصل: تتوفر فقط RPW وأوضاع المتغيرات على الجهاز. الخوارزميات الأخرى تتطلب الخادم.',
    'en': 'Offline: only RPW and the on-device mixed-model modes are available. Other algorithms need the server.',
  },
  'algo.balance_only': {
    'fr': 'Les algorithmes du catalogue équilibrent à la cadence cible (objectif « Équilibrer »).',
    'ar': 'خوارزميات الكتالوج توازن عند الإيقاع المستهدف فقط.',
    'en': 'Catalogue algorithms balance at the target cycle only.',
  },
  'algo.compare': {'fr': 'Comparer des algorithmes', 'ar': 'مقارنة الخوارزميات', 'en': 'Compare algorithms'},
  'algo.compare_hint': {
    'fr':
        'Choisissez 2 à 4 algorithmes : ils sont calculés sur la même gamme et la même cadence (rien n\'est enregistré).',
    'ar': 'اختر من 2 إلى 4 خوارزميات: تُحسب على نفس المسار ونفس الإيقاع (دون حفظ).',
    'en': 'Pick 2 to 4 algorithms: they run on the same routing and cycle (nothing is saved).',
  },
  'algo.run_compare': {'fr': 'Lancer la comparaison', 'ar': 'بدء المقارنة', 'en': 'Run comparison'},
  'algo.col_algo': {'fr': 'Algorithme', 'ar': 'الخوارزمية', 'en': 'Algorithm'},
  'algo.col_stations': {'fr': 'Postes', 'ar': 'المراكز', 'en': 'Stations'},
  'algo.col_cycle': {'fr': 'Cycle réel', 'ar': 'الدورة الفعلية', 'en': 'Actual cycle'},
  'algo.col_eff': {'fr': 'Rendement', 'ar': 'المردود', 'en': 'Efficiency'},
  'algo.col_smooth': {'fr': 'Lissage', 'ar': 'التوازن', 'en': 'Smoothness'},
  'algo.col_time': {'fr': 'Temps (s)', 'ar': 'الوقت (ث)', 'en': 'Time (s)'},
  'algo.col_status': {'fr': 'Statut', 'ar': 'الحالة', 'en': 'Status'},
  'algo.best': {'fr': 'Meilleur : {a}', 'ar': 'الأفضل: {a}', 'en': 'Best: {a}'},
  'algo.used': {'fr': 'Algorithme', 'ar': 'الخوارزمية', 'en': 'Algorithm'},
  'algo.status_line': {'fr': '{s} · calcul {t} s', 'ar': '{s} · الحساب {t} ث', 'en': '{s} · solved in {t} s'},
  'algo.u_title': {'fr': 'Ligne en U : ordre de passage', 'ar': 'خط U: ترتيب المرور', 'en': 'U-line: flow order'},
  'algo.u_out': {'fr': 'Aller →', 'ar': 'ذهاب ←', 'en': 'Outbound →'},
  'algo.u_back': {'fr': '← Retour', 'ar': '→ إياب', 'en': '← Return'},
  'algo.u_hint': {
    'fr':
        'Chaque poste est placé sur les deux branches du U : ses opérations du haut se font à l\'aller, celles du bas au retour (ordre reconstitué à partir des précédences).',
    'ar': 'كل مركز على فرعي U: عملياته في الأعلى تُنجز في الذهاب وفي الأسفل في الإياب (ترتيب مستنتج من الأسبقيات).',
    'en':
        'Each station sits on both legs of the U: top operations on the way out, bottom ones on the way back (order rebuilt from precedences).',
  },
  'algo.ts_title': {
    'fr': 'Ligne bilatérale : positions et côtés',
    'ar': 'خط ثنائي الجانب: المواقع والجوانب',
    'en': 'Two-sided line: positions and sides',
  },
  'algo.col_position': {'fr': 'Position', 'ar': 'الموقع', 'en': 'Position'},
  'algo.col_side': {'fr': 'Côté', 'ar': 'الجانب', 'en': 'Side'},
  'algo.col_finish': {'fr': 'Fin', 'ar': 'النهاية', 'en': 'Finish'},
  'algo.col_wait': {'fr': 'Attente', 'ar': 'الانتظار', 'en': 'Idle inside'},
  'algo.left': {'fr': 'Gauche', 'ar': 'يسار', 'en': 'Left'},
  'algo.right': {'fr': 'Droite', 'ar': 'يمين', 'en': 'Right'},
  'algo.positions': {'fr': '{n} positions', 'ar': '{n} مواقع', 'en': '{n} positions'},
  'algo.server_mm': {
    'fr': 'Analyse et séquence calculées par le serveur.',
    'ar': 'التحليل والتسلسل محسوبان على الخادم.',
    'en': 'Analysis and sequence computed by the server.',
  },
  // Multi-variantes / mixed-model (P1-d)
  'mm.tab': {'fr': 'Variantes', 'ar': 'المتغيرات', 'en': 'Variants'},
  'mm.title': {'fr': 'Multi-variantes', 'ar': 'متعدد المتغيرات', 'en': 'Mixed-model'},
  'mm.variants': {'fr': 'Variantes et demande', 'ar': 'المتغيرات والطلب', 'en': 'Variants and demand'},
  'mm.add_variant': {'fr': 'Ajouter une variante', 'ar': 'إضافة متغير', 'en': 'Add variant'},
  'mm.code': {'fr': 'Code', 'ar': 'الرمز', 'en': 'Code'},
  'mm.name': {'fr': 'Désignation', 'ar': 'التسمية', 'en': 'Name'},
  'mm.demand': {'fr': 'Demande / période', 'ar': 'الطلب / الفترة', 'en': 'Demand / period'},
  'mm.share': {'fr': 'Part du mix', 'ar': 'حصة المزيج', 'en': 'Mix share'},
  'mm.times': {'fr': 'Temps par variante (0 = non faite)', 'ar': 'الوقت حسب المتغير (0 = غير منجزة)', 'en': 'Time per variant (0 = not done)'},
  'mm.weighted': {'fr': 'Moyen pondéré', 'ar': 'المتوسط المرجح', 'en': 'Weighted average'},
  'mm.empty': {
    'fr': 'Gamme mono-modèle. Ajoutez des variantes si la ligne produit plusieurs modèles mélangés (options, tailles de manche…).',
    'ar': 'مسار بنموذج واحد. أضف متغيرات إذا كان الخط ينتج عدة نماذج مختلطة.',
    'en': 'Single-model routing. Add variants if the line builds several mixed models.',
  },
  'mm.hint': {
    'fr': 'Le temps de l\'onglet Opérations devient le temps moyen pondéré par la demande ; l\'équilibrage se fait sur ce temps, puis chaque variante est contrôlée poste par poste.',
    'ar': 'يصبح وقت العمليات هو المتوسط المرجح بالطلب؛ يتم التوازن عليه ثم يُراقَب كل متغير في كل مركز.',
    'en': 'The Operations time becomes the demand-weighted average; balancing uses it, then each variant is checked station by station.',
  },
  'mm.analyse': {'fr': 'Équilibrer et contrôler', 'ar': 'توازن ومراقبة', 'en': 'Balance and check'},
  'mm.weighted_eff': {'fr': 'Rendement pondéré', 'ar': 'المردود المرجح', 'en': 'Weighted efficiency'},
  'mm.variant_eff': {'fr': 'Rendement {v}', 'ar': 'مردود {v}', 'en': '{v} efficiency'},
  'mm.overloaded': {'fr': 'Postes en surcharge', 'ar': 'مراكز محمّلة زيادة', 'en': 'Overloaded stations'},
  'mm.load_chart': {'fr': 'Charge par variante et par poste', 'ar': 'الحمولة حسب المتغير والمركز', 'en': 'Load per variant and station'},
  'mm.overload_line': {
    'fr': 'Poste {s} : {v} demande {t} ({e} au-delà de la cadence) → renfort ou débordement sur le poste suivant.',
    'ar': 'المركز {s}: {v} يتطلب {t} ({e} فوق الإيقاع) ← دعم أو تجاوز إلى المركز التالي.',
    'en': 'Station {s}: {v} needs {t} ({e} over the cycle) → utility worker or drift into the next station.',
  },
  'mm.no_overload': {'fr': 'Aucune variante ne dépasse la cadence.', 'ar': 'لا يتجاوز أي متغير الإيقاع.', 'en': 'No variant exceeds the cycle.'},
  'mm.sequence': {'fr': 'Séquence de lancement', 'ar': 'تسلسل الإطلاق', 'en': 'Launch sequence'},
  'mm.sequence_hint': {
    'fr': 'Plus petit lot répétable {d}, lissé par poursuite d\'objectif (Goal Chasing). Débordement toléré : 10 % de la cadence.',
    'ar': 'أصغر دفعة متكررة {d}، ملساء بطريقة ملاحقة الهدف. التجاوز المسموح: 10 % من الإيقاع.',
    'en': 'Minimum part set {d}, levelled by goal chasing. Allowed drift: 10 % of the cycle.',
  },
  'mm.leveled': {'fr': 'Séquence lissée', 'ar': 'تسلسل مُلسَّى', 'en': 'Levelled sequence'},
  'mm.batch': {'fr': 'Par lots', 'ar': 'بالدفعات', 'en': 'Batches'},
  'mm.utility': {'fr': 'Travail en renfort', 'ar': 'عمل الدعم', 'en': 'Utility work'},
  'mm.max_drift': {'fr': 'Débordement max', 'ar': 'أقصى تجاوز', 'en': 'Max drift'},
  'mm.units_helped': {'fr': 'Unités aidées', 'ar': 'وحدات مدعومة', 'en': 'Units helped'},
  'mm.cum_overload': {'fr': 'Surcharge cumulée par poste', 'ar': 'الحمولة الزائدة التراكمية حسب المركز', 'en': 'Cumulative overload per station'},
  'mm.min_cycle_n': {'fr': 'Cadence minimale pour {n} postes : {c}', 'ar': 'أدنى إيقاع لـ {n} مراكز: {c}', 'en': 'Minimum cycle for {n} stations: {c}'},
  'mm.mode': {'fr': 'Mode d\'équilibrage', 'ar': 'نمط الموازنة', 'en': 'Balancing mode'},
  'mm.mode_average': {'fr': 'Moyenne', 'ar': 'المتوسط', 'en': 'Average'},
  'mm.mode_variant': {'fr': 'Par variante', 'ar': 'حسب المتغير', 'en': 'Per variant'},
  'mm.tolerance': {'fr': 'Tolérance par variante', 'ar': 'السماحية لكل متغير', 'en': 'Per-variant tolerance'},
  'mm.mode_hint': {
    'fr': 'Moyenne : équilibrage sur le temps moyen pondéré, puis contrôle de chaque variante. Par variante : chaque variante tient dans la cadence × tolérance sur chaque poste (110 % = poste mobile, débordement toléré).',
    'ar': 'المتوسط: الموازنة على الوقت المتوسط المرجح ثم مراقبة كل متغير. حسب المتغير: كل متغير يبقى ضمن الإيقاع × السماحية في كل مركز (110 % = مركز متنقل، تجاوز مسموح).',
    'en': 'Average: balance on the weighted mean time, then check each variant. Per variant: every variant fits the cycle × tolerance on every station (110 % = floating station, drift allowed).',
  },
  'mm.compare': {
    'fr': 'Moyenne : {a} postes, {ao} surcharge(s) · Par variante : {v} postes, {vo} surcharge(s)',
    'ar': 'المتوسط: {a} مراكز، {ao} حمولة زائدة · حسب المتغير: {v} مراكز، {vo} حمولة زائدة',
    'en': 'Average: {a} stations, {ao} overload(s) · Per variant: {v} stations, {vo} overload(s)',
  },
  'mm.mode_line': {'fr': 'Mode : {m} · tolérance {t}', 'ar': 'النمط: {m} · السماحية {t}', 'en': 'Mode: {m} · tolerance {t}'},
  'import.cabling': {'fr': 'Importer gamme câblage (.xlsx)', 'ar': 'استيراد مسار الكابلات (.xlsx)', 'en': 'Import wiring routing (.xlsx)'},
  'import.cabling_done': {
    'fr': '{n} opérations et {v} variantes importées.',
    'ar': 'تم استيراد {n} عمليات و{v} متغيرات.',
    'en': '{n} operations and {v} variants imported.',
  },
  'import.failed': {'fr': 'Import impossible : {e}', 'ar': 'تعذّر الاستيراد: {e}', 'en': 'Import failed: {e}'},
  'settings.industry': {'fr': 'Secteur d\'activité', 'ar': 'قطاع النشاط', 'en': 'Industry'},
  'settings.language': {'fr': 'Langue', 'ar': 'اللغة', 'en': 'Language'},
  'settings.pack_version': {'fr': 'Version du pack', 'ar': 'إصدار الحزمة', 'en': 'Pack version'},
  'settings.pack_machines': {'fr': 'Équipements', 'ar': 'التجهيزات', 'en': 'Equipment'},
  'settings.pack_draft': {'fr': 'ébauche', 'ar': 'مسودة', 'en': 'draft'},
  // Assistant de démarrage (P1-b)
  'wizard.title': {'fr': 'Assistant de démarrage', 'ar': 'مساعد البدء', 'en': 'Setup assistant'},
  'wizard.intro': {
    'fr': 'Quelques choix pour adapter l\'application à votre atelier. Tout reste modifiable dans Atelier & compte.',
    'ar': 'بعض الاختيارات لملاءمة التطبيق مع ورشتك. يمكن تعديل كل شيء لاحقًا في الورشة والحساب.',
    'en': 'A few choices to fit the app to your workshop. Everything can be changed later in Workshop & account.',
  },
  'wizard.step_industry': {'fr': 'Secteur', 'ar': 'القطاع', 'en': 'Industry'},
  'wizard.step_language': {'fr': 'Langue', 'ar': 'اللغة', 'en': 'Language'},
  'wizard.step_units': {'fr': 'Unités et cadence', 'ar': 'الوحدات والإيقاع', 'en': 'Units and pace'},
  'wizard.step_start': {'fr': 'Démarrage', 'ar': 'الانطلاق', 'en': 'Start'},
  'wizard.step_summary': {'fr': 'Résumé', 'ar': 'الملخص', 'en': 'Summary'},
  'wizard.hours_per_day': {'fr': 'Heures de travail par jour', 'ar': 'ساعات العمل في اليوم', 'en': 'Working hours per day'},
  'wizard.daily_target': {'fr': 'Objectif par jour', 'ar': 'الهدف اليومي', 'en': 'Daily target'},
  'wizard.bundle_size': {'fr': 'Taille des paquets', 'ar': 'حجم الرزمة', 'en': 'Bundle size'},
  'wizard.time_unit': {'fr': 'Unité de temps', 'ar': 'وحدة الوقت', 'en': 'Time unit'},
  'wizard.import_sample': {'fr': 'Importer l\'exemple du pack', 'ar': 'استيراد مثال الحزمة', 'en': 'Import the pack example'},
  'wizard.from_scratch': {'fr': 'Partir de zéro', 'ar': 'البدء من الصفر', 'en': 'Start from scratch'},
  'wizard.from_scratch_hint': {
    'fr': 'Aucune gamme créée : vous saisirez ou importerez la vôtre.',
    'ar': 'لن يتم إنشاء أي مسار: ستقوم بإدخال أو استيراد مسارك.',
    'en': 'No routing created: you will enter or import your own.',
  },
  'wizard.next': {'fr': 'Suivant', 'ar': 'التالي', 'en': 'Next'},
  'wizard.back': {'fr': 'Retour', 'ar': 'رجوع', 'en': 'Back'},
  'wizard.finish': {'fr': 'Terminer', 'ar': 'إنهاء', 'en': 'Finish'},
  'wizard.later': {'fr': 'Plus tard', 'ar': 'لاحقًا', 'en': 'Later'},
  'unit.min': {'fr': 'min', 'ar': 'دقيقة', 'en': 'min'},
  'unit.s': {'fr': 's', 'ar': 'ثانية', 'en': 's'},
  'unit.per_day': {'fr': 'par jour', 'ar': 'في اليوم', 'en': 'per day'},
  'unit.hours': {'fr': 'h', 'ar': 'ساعة', 'en': 'h'},
  // Unité produite (textile : pièce ; chaussure : paire, défini dans le pack)
  'output_unit': {'fr': 'pièce', 'ar': 'قطعة', 'en': 'piece'},
  'output_unit_plural': {'fr': 'pièces', 'ar': 'قطع', 'en': 'pieces'},
  'output_unit_short': {'fr': 'pcs', 'ar': 'قطعة', 'en': 'pcs'},
  // Écran de résultat
  'result.title': {'fr': 'Résultat', 'ar': 'النتيجة', 'en': 'Result'},
  'result.stations': {'fr': 'Stations', 'ar': 'المحطات', 'en': 'Stations'},
  'result.min_theoretical': {'fr': 'minimum théorique {n}', 'ar': 'الحد الأدنى النظري {n}', 'en': 'theoretical minimum {n}'},
  'result.operators': {'fr': 'Opérateurs', 'ar': 'العمال', 'en': 'Operators'},
  'result.actual_cycle': {'fr': 'Cycle réel', 'ar': 'الدورة الفعلية', 'en': 'Actual cycle'},
  'result.target': {'fr': 'cible {v}', 'ar': 'الهدف {v}', 'en': 'target {v}'},
  'result.line_efficiency': {'fr': 'Rendement ligne', 'ar': 'مردودية الخط', 'en': 'Line efficiency'},
  'result.production': {'fr': 'Production', 'ar': 'الإنتاج', 'en': 'Output'},
  'result.balance_loss': {'fr': 'Perte d\'équilibrage', 'ar': 'خسارة التوازن', 'en': 'Balance delay'},
  'result.smoothness': {'fr': 'lissage {v}', 'ar': 'مؤشر السلاسة {v}', 'en': 'smoothness {v}'},
  'result.yamazumi': {'fr': 'Yamazumi — charge par station', 'ar': 'يامازومي — الحمل لكل محطة', 'en': 'Yamazumi — load per station'},
  'result.bottleneck': {'fr': 'Goulot : station {s} ({t})', 'ar': 'عنق الزجاجة: المحطة {s} ({t})', 'en': 'Bottleneck: station {s} ({t})'},
  'result.distribution': {'fr': 'Répartition', 'ar': 'التوزيع', 'en': 'Assignment'},
  'result.col_station': {'fr': 'Station', 'ar': 'المحطة', 'en': 'Station'},
  'result.col_time': {'fr': 'Temps ({u})', 'ar': 'الوقت ({u})', 'en': 'Time ({u})'},
  'result.col_load': {'fr': 'Charge', 'ar': 'الحمل', 'en': 'Load'},
  'result.attention': {'fr': 'Points d\'attention', 'ar': 'نقاط الانتباه', 'en': 'Points to check'},
  'result.solver_notes': {'fr': 'Notes du solveur', 'ar': 'ملاحظات الحل', 'en': 'Solver notes'},
  'result.actions': {'fr': 'Actions', 'ar': 'الإجراءات', 'en': 'Actions'},
  'result.track': {'fr': 'Suivre en production', 'ar': 'المتابعة في الإنتاج', 'en': 'Track in production'},
  'result.quick_sim': {'fr': 'Simulation rapide', 'ar': 'محاكاة سريعة', 'en': 'Quick simulation'},
  'result.find_min_cycle': {'fr': 'Chercher la cadence minimale', 'ar': 'البحث عن أدنى زمن دورة', 'en': 'Find the minimum cycle'},
  'result.min_cycle_found': {
    'fr': 'Cadence minimale atteignable : {c} min/{u} ({r} {p}/h).',
    'ar': 'أدنى زمن دورة ممكن: {c} دقيقة/{u} ({r} {p}/ساعة).',
    'en': 'Minimum achievable cycle: {c} min/{u} ({r} {p}/h).',
  },
  'bundle_of': {'fr': 'Paquets de {n}', 'ar': 'رزم من {n}', 'en': 'Bundles of {n}'},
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

/// Libellé avec paramètres : `{n}` → valeur (ex. `bundle_of` → « Paquets de 12 paires »).
String tf(BuildContext context, String key, Map<String, Object> args) {
  var s = t(context, key);
  for (final e in args.entries) {
    s = s.replaceAll('{${e.key}}', '${e.value}');
  }
  return s;
}

/// « Poste(s) », « Ouvrier(s) » (fr/en) ; pluriel du pack en arabe.
String tPlural(BuildContext context, String key) =>
    PackScope.of(context).language == 'ar' ? t(context, '${key}_plural') : '${t(context, key)}(s)';

/// Tailles de paquets proposées dans les listes (valeurs usuelles + valeur courante, ex. 12 paires).
List<int> bundleChoices(int current) => ({5, 10, 15, 20, 30, current}.toList()..sort());

/// Unité de temps affichée du pack actif (`defaults.time_unit`) : « min » ou « s ».
String timeUnitLabel(BuildContext context) =>
    t(context, 'unit.${PackScope.of(context).loaded ? PackScope.of(context).active.defaults.timeUnit : 'min'}');

/// Diffuse le [PackController] dans l'arbre et reconstruit les écrans à chaque changement.
class PackScope extends InheritedNotifier<PackController> {
  const PackScope({super.key, required PackController super.notifier, required super.child});

  static PackController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PackScope>()?.notifier ?? PackController.instance;
}
