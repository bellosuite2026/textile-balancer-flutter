/// Catalogue d'algorithmes d'équilibrage du serveur (`GET /v1/algorithms`, lot P2-c) :
/// lecture du catalogue (avec liste de repli hors ligne), formulaire de paramètres,
/// requête `POST /v1/algorithms/run`, lecture des résultats propres à chaque algorithme
/// (ligne en U, ligne bilatérale, multi-variantes) et tableau de comparaison.
///
/// Par défaut rien ne change : l'algorithme `rpw` reste calculé sur l'appareil et
/// `cp_sat` passe par le calcul serveur historique (`POST /v1/orgs/{org}/runs`).
library;

import '../engine/engine.dart';
import 'api_client.dart' show apiProblem;

/// Algorithme par défaut (moteur Dart, hors ligne).
const kDefaultAlgorithm = 'rpw';

/// Algorithmes calculés sur l'appareil, donc disponibles hors ligne. Les modes
/// multi-variantes locaux (Moyenne / Par variante) passent par `rpw` sur une gamme à variantes.
const kLocalAlgorithms = {'rpw'};

/// Solveur serveur historique : garde son chemin (calcul enregistré, file d'attente).
const kLegacyServerAlgorithms = {'cp_sat'};

/// Paramètre d'un algorithme, tel que décrit par le serveur.
class AlgoParam {
  final String name;
  final String type; // int | float | str | bool | list | dict
  final Object? defaultValue;
  final String description;
  final num? min;
  final num? max;
  final List<String> choices;

  const AlgoParam({
    required this.name,
    required this.type,
    this.defaultValue,
    this.description = '',
    this.min,
    this.max,
    this.choices = const [],
  });

  factory AlgoParam.fromJson(Map<String, dynamic> j) => AlgoParam(
    name: (j['name'] ?? '').toString(),
    type: (j['type'] ?? 'str').toString(),
    defaultValue: j['default'],
    description: (j['description'] ?? '').toString(),
    min: j['min'] is num ? j['min'] as num : null,
    max: j['max'] is num ? j['max'] as num : null,
    choices: [for (final c in (j['choices'] as List? ?? const [])) c.toString()],
  );

  /// Champ affiché dans le formulaire (les listes et dictionnaires viennent de la gamme :
  /// variantes, temps par variante, côtés).
  bool get isFormField => const {'int', 'float', 'str', 'bool'}.contains(type);

  /// Choix proposés (sans les synonymes anglais acceptés par le serveur).
  List<String> get displayChoices => [
    for (final c in choices)
      if (!_choiceSynonyms.contains(c)) c,
  ];
}

const _choiceSynonyms = {'average', 'variant'};

/// Un algorithme du catalogue.
class AlgorithmInfo {
  final String name;
  final String label;
  final String description;
  final String problemType;
  final List<String> sectors;
  final String method;
  final List<AlgoParam> params;
  final String extraInput;
  final bool textileConstraints;
  final bool deterministic;
  final bool requiresOrtools;
  final bool available;

  const AlgorithmInfo({
    required this.name,
    required this.label,
    this.description = '',
    this.problemType = '',
    this.sectors = const [],
    this.method = '',
    this.params = const [],
    this.extraInput = '',
    this.textileConstraints = false,
    this.deterministic = true,
    this.requiresOrtools = false,
    this.available = true,
  });

  factory AlgorithmInfo.fromJson(Map<String, dynamic> j) => AlgorithmInfo(
    name: (j['name'] ?? '').toString(),
    label: (j['label'] ?? j['name'] ?? '').toString(),
    description: (j['description'] ?? '').toString(),
    problemType: (j['problem_type'] ?? '').toString(),
    sectors: [for (final s in (j['sectors'] as List? ?? const [])) s.toString()],
    method: (j['method'] ?? '').toString(),
    params: [
      for (final p in (j['params'] as List? ?? const [])) AlgoParam.fromJson(Map<String, dynamic>.from(p as Map)),
    ],
    extraInput: (j['extra_input'] ?? '').toString(),
    textileConstraints: j['textile_constraints'] == true,
    deterministic: j['deterministic'] != false,
    requiresOrtools: j['requires_ortools'] == true,
    available: j['available'] != false,
  );

  /// Calculé sur l'appareil (hors ligne).
  bool get isLocal => kLocalAlgorithms.contains(name);

  List<AlgoParam> get formParams => [
    for (final p in params)
      if (p.isFormField) p,
  ];

  /// Description courte dans la langue [lang] (repli : texte du serveur, en français).
  String describe(String lang) {
    final t = kAlgorithmTexts[name];
    if (t != null && (lang != 'fr' || description.isEmpty)) return t[lang] ?? t['fr'] ?? description;
    return description.isNotEmpty ? description : (t?['fr'] ?? '');
  }
}

/// Lit la réponse de `GET /v1/algorithms` (liste). Entrées illisibles ignorées.
List<AlgorithmInfo> parseCatalog(Object? json) {
  if (json is! List) return const [];
  final out = <AlgorithmInfo>[];
  for (final e in json) {
    if (e is Map && e['name'] != null) out.add(AlgorithmInfo.fromJson(Map<String, dynamic>.from(e)));
  }
  return out;
}

/// Catalogue de repli (copie du serveur, lot P2-b) : affiché hors ligne ou avant la
/// première connexion ; seuls les algorithmes locaux y sont exécutables hors ligne.
List<AlgorithmInfo> get fallbackCatalog => [for (final j in _fallback) AlgorithmInfo.fromJson(j)];

const List<Map<String, dynamic>> _fallback = [
  {
    'name': 'rpw',
    'label': 'Poids positionnel (RPW)',
    'problem_type': 'SALBP-1',
    'sectors': ['textile', 'general'],
    'method': 'heuristique',
    'params': [],
    'extra_input': '',
    'textile_constraints': true,
    'deterministic': true,
    'requires_ortools': false,
  },
  {
    'name': 'cp_sat',
    'label': 'CP-SAT complet',
    'problem_type': 'SALBP-1',
    'sectors': ['textile', 'general'],
    'method': 'exact (CP-SAT)',
    'params': [
      {
        'name': 'time_limit_seconds',
        'type': 'int',
        'default': 10,
        'description': 'Limite de temps (s)',
        'min': 1,
        'max': 300,
      },
    ],
    'extra_input': '',
    'textile_constraints': true,
    'deterministic': false,
    'requires_ortools': true,
  },
  {
    'name': 'lcr',
    'label': 'Plus grand candidat (LCR)',
    'problem_type': 'SALBP-1',
    'sectors': ['textile', 'general'],
    'method': 'heuristique',
    'params': [],
    'extra_input': '',
    'textile_constraints': true,
    'deterministic': true,
    'requires_ortools': false,
  },
  {
    'name': 'kilbridge_wester',
    'label': 'Kilbridge & Wester',
    'problem_type': 'SALBP-1',
    'sectors': ['textile', 'general'],
    'method': 'heuristique',
    'params': [],
    'extra_input': '',
    'textile_constraints': true,
    'deterministic': true,
    'requires_ortools': false,
  },
  {
    'name': 'comsoal',
    'label': 'COMSOAL',
    'problem_type': 'SALBP-1',
    'sectors': ['textile', 'general'],
    'method': 'métaheuristique',
    'params': [
      {'name': 'iterations', 'type': 'int', 'default': 30, 'description': 'Nombre d\'essais', 'min': 1, 'max': 2000},
      {
        'name': 'seed',
        'type': 'int',
        'default': 1,
        'description': 'Graine du hasard (même graine = même résultat)',
        'min': 0,
      },
      {
        'name': 'time_limit_seconds',
        'type': 'float',
        'default': 10.0,
        'description': 'Limite de temps (s), plafonnée par le serveur',
        'min': 0.5,
        'max': 300,
      },
    ],
    'extra_input': '',
    'textile_constraints': true,
    'deterministic': true,
    'requires_ortools': false,
  },
  {
    'name': 'annealing',
    'label': 'Recuit simulé',
    'problem_type': 'SALBP-1',
    'sectors': ['textile', 'general'],
    'method': 'métaheuristique',
    'params': [
      {'name': 'iterations', 'type': 'int', 'default': 120, 'description': 'Évaluations', 'min': 1, 'max': 5000},
      {
        'name': 'seed',
        'type': 'int',
        'default': 1,
        'description': 'Graine du hasard (même graine = même résultat)',
        'min': 0,
      },
      {
        'name': 'time_limit_seconds',
        'type': 'float',
        'default': 10.0,
        'description': 'Limite de temps (s), plafonnée par le serveur',
        'min': 0.5,
        'max': 300,
      },
      {
        'name': 'initial_temperature',
        'type': 'float',
        'default': 30.0,
        'description': 'Température initiale',
        'min': 0.01,
      },
      {
        'name': 'cooling',
        'type': 'float',
        'default': 0.96,
        'description': 'Refroidissement par itération',
        'min': 0.5,
        'max': 0.9999,
      },
    ],
    'extra_input': '',
    'textile_constraints': true,
    'deterministic': true,
    'requires_ortools': false,
  },
  {
    'name': 'salbp_cpsat',
    'label': 'SALBP exact (1, 2 ou E)',
    'problem_type': 'SALBP-1 / SALBP-2 / SALBP-E',
    'sectors': ['general', 'electronique', 'cablage', 'automobile', 'textile'],
    'method': 'exact (CP-SAT)',
    'params': [
      {
        'name': 'mode',
        'type': 'str',
        'default': '1',
        'description': 'Version du problème',
        'choices': ['1', '2', 'E'],
      },
      {'name': 'stations', 'type': 'int', 'description': 'Nombre de postes (mode 2)', 'min': 1},
      {
        'name': 'time_limit_seconds',
        'type': 'float',
        'default': 10.0,
        'description': 'Limite de temps (s), plafonnée par le serveur',
        'min': 0.5,
        'max': 300,
      },
      {
        'name': 'workers',
        'type': 'int',
        'default': 1,
        'description': 'Fils CP-SAT (1 = déterministe, conseillé sur l\'offre gratuite)',
        'min': 1,
        'max': 8,
      },
      {
        'name': 'seed',
        'type': 'int',
        'default': 1,
        'description': 'Graine du hasard (même graine = même résultat)',
        'min': 0,
      },
    ],
    'extra_input': '',
    'textile_constraints': false,
    'deterministic': true,
    'requires_ortools': true,
  },
  {
    'name': 'u_line',
    'label': 'Ligne en U (ULBP)',
    'problem_type': 'ULBP-1 / ULBP-2 / ULBP-E',
    'sectors': ['cablage', 'electronique', 'textile', 'general'],
    'method': 'exact (CP-SAT)',
    'params': [
      {
        'name': 'mode',
        'type': 'str',
        'default': '1',
        'description': 'Version du problème',
        'choices': ['1', '2', 'E'],
      },
      {'name': 'stations', 'type': 'int', 'description': 'Nombre de postes (mode 2)', 'min': 1},
      {
        'name': 'time_limit_seconds',
        'type': 'float',
        'default': 10.0,
        'description': 'Limite de temps (s), plafonnée par le serveur',
        'min': 0.5,
        'max': 300,
      },
      {
        'name': 'workers',
        'type': 'int',
        'default': 1,
        'description': 'Fils CP-SAT (1 = déterministe, conseillé sur l\'offre gratuite)',
        'min': 1,
        'max': 8,
      },
      {
        'name': 'seed',
        'type': 'int',
        'default': 1,
        'description': 'Graine du hasard (même graine = même résultat)',
        'min': 0,
      },
    ],
    'extra_input': '',
    'textile_constraints': false,
    'deterministic': true,
    'requires_ortools': true,
  },
  {
    'name': 'mixed_model',
    'label': 'Multi-variantes (MMALBP)',
    'problem_type': 'MMALBP-1 / MMALBP-2',
    'sectors': ['cablage', 'automobile', 'textile', 'electronique'],
    'method': 'exact (CP-SAT)',
    'params': [
      {
        'name': 'mode',
        'type': 'str',
        'description': 'moyenne ou par_variante (défaut : mode de la gamme, sinon moyenne)',
        'choices': ['moyenne', 'par_variante', 'average', 'variant'],
      },
      {
        'name': 'tolerance',
        'type': 'float',
        'description': 'Charge max d\'une variante en part de la cadence (défaut : tolérance de la gamme, sinon 1,0)',
        'min': 0.5,
        'max': 2.0,
      },
      {
        'name': 'method',
        'type': 'str',
        'default': 'cp_sat',
        'description': 'cp_sat ou rpw (rpw : mode moyenne, parité application)',
        'choices': ['cp_sat', 'rpw'],
      },
      {'name': 'stations', 'type': 'int', 'description': 'MMALBP-2 : nombre de postes', 'min': 1},
      {'name': 'sequence', 'type': 'bool', 'default': true, 'description': 'Calculer la séquence de lancement'},
      {'name': 'variants', 'type': 'list', 'description': '[{id, name, demand}] (sinon problem.variants)'},
      {
        'name': 'variant_times',
        'type': 'dict',
        'description': '{op: {variante: temps}} (sinon operations[].variant_times)',
      },
      {
        'name': 'time_limit_seconds',
        'type': 'float',
        'default': 10.0,
        'description': 'Limite de temps (s), plafonnée par le serveur',
        'min': 0.5,
        'max': 300,
      },
      {
        'name': 'workers',
        'type': 'int',
        'default': 1,
        'description': 'Fils CP-SAT (1 = déterministe, conseillé sur l\'offre gratuite)',
        'min': 1,
        'max': 8,
      },
      {
        'name': 'seed',
        'type': 'int',
        'default': 1,
        'description': 'Graine du hasard (même graine = même résultat)',
        'min': 0,
      },
    ],
    'extra_input': 'problem.variants + operations[].variant_times (format de l\'application Flutter)',
    'textile_constraints': false,
    'deterministic': true,
    'requires_ortools': true,
  },
  {
    'name': 'two_sided',
    'label': 'Ligne bilatérale (TALBP)',
    'problem_type': 'TALBP-1',
    'sectors': ['automobile', 'aeronautique', 'cablage'],
    'method': 'exact (CP-SAT)',
    'params': [
      {'name': 'sides', 'type': 'dict', 'description': '{op: L|R|E} (sinon operations[].side ; défaut E)'},
      {
        'name': 'time_limit_seconds',
        'type': 'float',
        'default': 10.0,
        'description': 'Limite de temps (s), plafonnée par le serveur',
        'min': 0.5,
        'max': 300,
      },
      {
        'name': 'workers',
        'type': 'int',
        'default': 1,
        'description': 'Fils CP-SAT (1 = déterministe, conseillé sur l\'offre gratuite)',
        'min': 1,
        'max': 8,
      },
      {
        'name': 'seed',
        'type': 'int',
        'default': 1,
        'description': 'Graine du hasard (même graine = même résultat)',
        'min': 0,
      },
    ],
    'extra_input': 'côté de chaque opération (L, R ou E)',
    'textile_constraints': false,
    'deterministic': true,
    'requires_ortools': true,
  },
];

/// Descriptions courtes fr / ar / en.
const kAlgorithmTexts = <String, Map<String, String>>{
  'rpw': {
    'fr':
        'Poids positionnel (Helgeson & Birnie) : méthode par défaut, sur cet appareil, toutes les contraintes atelier.',
    'ar': 'الوزن الموضعي (هيلجسون وبيرني): الطريقة الافتراضية على هذا الجهاز مع كل قيود الورشة.',
    'en': 'Ranked positional weight (Helgeson & Birnie): default method, on this device, all shop-floor constraints.',
  },
  'cp_sat': {
    'fr': 'Optimisation exacte avec postes, machines et ouvriers (serveur).',
    'ar': 'تحسين دقيق مع المراكز والآلات والعمال (الخادم).',
    'en': 'Exact optimisation with workstations, machines and operators (server).',
  },
  'lcr': {
    'fr': 'Plus grand candidat : la plus longue opération disponible d\'abord. Simple et proche de l\'atelier.',
    'ar': 'أكبر مرشح: العملية الأطول المتاحة أولاً. بسيطة وقريبة من ممارسة الورشة.',
    'en': 'Largest candidate rule: longest available operation first. Simple, close to shop practice.',
  },
  'kilbridge_wester': {
    'fr': 'Kilbridge & Wester : opérations rangées par colonne de précédence, puis par durée.',
    'ar': 'كيلبريدج وويستر: العمليات مرتبة حسب عمود الأسبقية ثم حسب المدة.',
    'en': 'Kilbridge & Wester: operations ranked by precedence column, then by duration.',
  },
  'comsoal': {
    'fr': 'COMSOAL : nombreux essais à priorités aléatoires, le meilleur est gardé (graine = résultat reproductible).',
    'ar': 'COMSOAL: محاولات عديدة بأولويات عشوائية ويُحتفظ بالأفضل (البذرة تضمن نفس النتيجة).',
    'en': 'COMSOAL: many random-priority trials, best one kept (seed = reproducible result).',
  },
  'annealing': {
    'fr': 'Recuit simulé à partir de RPW : jamais moins bon, souvent un poste de moins ou un meilleur lissage.',
    'ar': 'التلدين المحاكى انطلاقاً من RPW: لا يسوء أبداً، وغالباً مركز أقل أو توازن أفضل.',
    'en': 'Simulated annealing from RPW: never worse, often one station fewer or smoother loads.',
  },
  'salbp_cpsat': {
    'fr':
        'Modèle exact : 1 = moins de postes à cadence donnée ; 2 = cadence minimale pour N postes ; E = meilleur rendement.',
    'ar': 'نموذج دقيق: 1 = أقل عدد مراكز لإيقاع معين؛ 2 = أدنى إيقاع لعدد N من المراكز؛ E = أفضل مردود.',
    'en': 'Exact model: 1 = fewest stations for a cycle; 2 = minimum cycle for N stations; E = best efficiency.',
  },
  'u_line': {
    'fr': 'Ligne en U : une opération se fait à l\'aller ou au retour ; un opérateur combine début et fin de gamme.',
    'ar': 'خط على شكل U: تُنجز العملية في الذهاب أو الإياب؛ يجمع العامل بين بداية المسار ونهايته.',
    'en':
        'U-shaped line: each operation on the way out or back; one operator can combine start and end of the routing.',
  },
  'mixed_model': {
    'fr': 'Multi-variantes : affectation commune, mode moyenne ou par variante, analyse et séquence de lancement.',
    'ar': 'متعدد المتغيرات: توزيع مشترك، وضع المتوسط أو حسب المتغير، مع تحليل وتسلسل الإطلاق.',
    'en': 'Mixed-model: common assignment, average or per-variant mode, analysis and launch sequence.',
  },
  'two_sided': {
    'fr': 'Ligne bilatérale : postes appariés gauche / droite, côté imposé (G/D) ou libre par opération.',
    'ar': 'خط ثنائي الجانب: مراكز متقابلة يسار/يمين، والجانب مفروض أو حر لكل عملية.',
    'en': 'Two-sided line: paired left/right stations, side fixed (L/R) or free per operation.',
  },
};

/// Libellés des secteurs.
const kSectorLabels = <String, Map<String, String>>{
  'textile': {'fr': 'Textile', 'ar': 'نسيج', 'en': 'Textile'},
  'general': {'fr': 'Général', 'ar': 'عام', 'en': 'General'},
  'cablage': {'fr': 'Câblage', 'ar': 'الكوابل', 'en': 'Wire harness'},
  'electronique': {'fr': 'Électronique', 'ar': 'إلكترونيات', 'en': 'Electronics'},
  'automobile': {'fr': 'Automobile', 'ar': 'سيارات', 'en': 'Automotive'},
  'aeronautique': {'fr': 'Aéronautique', 'ar': 'طيران', 'en': 'Aerospace'},
};

String sectorLabel(String s, String lang) => kSectorLabels[s]?[lang] ?? kSectorLabels[s]?['fr'] ?? s;

/// Libellés des paramètres (le serveur ne les donne qu'en français).
const kParamLabels = <String, Map<String, String>>{
  'time_limit_seconds': {'fr': 'Limite de temps (s)', 'ar': 'المهلة (ث)', 'en': 'Time limit (s)'},
  'seed': {'fr': 'Graine', 'ar': 'البذرة', 'en': 'Seed'},
  'iterations': {'fr': 'Essais / évaluations', 'ar': 'عدد المحاولات', 'en': 'Iterations'},
  'mode': {'fr': 'Mode', 'ar': 'الوضع', 'en': 'Mode'},
  'stations': {'fr': 'Nombre de postes', 'ar': 'عدد المراكز', 'en': 'Number of stations'},
  'workers': {'fr': 'Fils de calcul', 'ar': 'خيوط الحساب', 'en': 'Solver threads'},
  'tolerance': {'fr': 'Tolérance par variante', 'ar': 'التسامح لكل متغير', 'en': 'Per-variant tolerance'},
  'method': {'fr': 'Méthode', 'ar': 'الطريقة', 'en': 'Method'},
  'sequence': {'fr': 'Calculer la séquence', 'ar': 'حساب التسلسل', 'en': 'Compute sequence'},
  'initial_temperature': {'fr': 'Température initiale', 'ar': 'درجة الحرارة الأولية', 'en': 'Initial temperature'},
  'cooling': {'fr': 'Refroidissement', 'ar': 'التبريد', 'en': 'Cooling'},
};

String paramLabel(AlgoParam p, String lang) => kParamLabels[p.name]?[lang] ?? kParamLabels[p.name]?['fr'] ?? p.name;

/// Libellé d'un choix de paramètre (modes).
String choiceLabel(String c, String lang) =>
    const <String, Map<String, String>>{
      'moyenne': {'fr': 'Moyenne', 'ar': 'المتوسط', 'en': 'Average'},
      'par_variante': {'fr': 'Par variante', 'ar': 'حسب المتغير', 'en': 'Per variant'},
      'cp_sat': {'fr': 'Exacte (CP-SAT)', 'ar': 'دقيقة (CP-SAT)', 'en': 'Exact (CP-SAT)'},
      'rpw': {'fr': 'RPW (parité appli)', 'ar': 'RPW', 'en': 'RPW (app parity)'},
      '1': {'fr': '1 · moins de postes', 'ar': '1 · أقل مراكز', 'en': '1 · fewest stations'},
      '2': {
        'fr': '2 · cadence min. pour N postes',
        'ar': '2 · أدنى إيقاع لـ N مراكز',
        'en': '2 · min. cycle for N stations',
      },
      'E': {'fr': 'E · meilleur rendement', 'ar': 'E · أفضل مردود', 'en': 'E · best efficiency'},
    }[c]?[lang] ??
    c;

/// Valeurs saisies dans le formulaire → paramètres typés pour le serveur. Champ vide =
/// paramètre omis (défaut du serveur). [FormatException] avec un message en français
/// si une valeur est illisible ou hors bornes.
Map<String, dynamic> coerceParams(AlgorithmInfo a, Map<String, String> raw) {
  final out = <String, dynamic>{};
  for (final p in a.formParams) {
    final v = raw[p.name]?.trim() ?? '';
    if (v.isEmpty) continue;
    Object value;
    switch (p.type) {
      case 'int':
        final n = int.tryParse(v);
        if (n == null) throw FormatException('« ${p.name} » : nombre entier attendu (« $v »).');
        value = n;
      case 'float':
        final n = double.tryParse(v.replaceAll(',', '.'));
        if (n == null) throw FormatException('« ${p.name} » : nombre attendu (« $v »).');
        value = n;
      case 'bool':
        value = const {'true', '1', 'oui', 'yes', 'on'}.contains(v.toLowerCase());
      default:
        if (p.choices.isNotEmpty && !p.choices.contains(v)) {
          throw FormatException('« ${p.name} » : choisir parmi ${p.displayChoices.join(', ')}.');
        }
        value = v;
    }
    if (value is num) {
      if (p.min != null && value < p.min!) throw FormatException('« ${p.name} » : minimum ${p.min}.');
      if (p.max != null && value > p.max!) throw FormatException('« ${p.name} » : maximum ${p.max}.');
    }
    out[p.name] = value;
  }
  return out;
}

/// Valeurs initiales du formulaire (défauts du serveur).
Map<String, String> defaultFormValues(AlgorithmInfo a) => {
  for (final p in a.formParams) p.name: p.defaultValue == null ? '' : _fmtDefault(p.defaultValue!),
};

String _fmtDefault(Object v) => v is double && v == v.roundToDouble() ? v.toStringAsFixed(1) : v.toString();

/// Corps de `POST /v1/algorithms/run` : la gamme complète au format API (variantes,
/// temps par variante, côtés compris) et les paramètres.
Map<String, dynamic> algorithmRunBody(Problem p, String algorithm, Map<String, dynamic> params) => {
  'algorithm': algorithm,
  'problem': apiProblem(p),
  'params': params,
};

/// Réponse de `POST /v1/algorithms/run` (ou résultat enregistré avec `extra`).
class AlgorithmRun {
  final String algorithm;
  final BalanceResult result;
  final Map<String, dynamic> extra;

  const AlgorithmRun(this.algorithm, this.result, this.extra);

  factory AlgorithmRun.fromJson(Map<String, dynamic> j) {
    final res = Map<String, dynamic>.from(j['result'] as Map);
    return AlgorithmRun(
      (j['algorithm'] ?? res['algorithm'] ?? '').toString(),
      BalanceResult.fromJson(res),
      enrichExtra(Map<String, dynamic>.from((j['extra'] ?? res['extra'] ?? const {}) as Map), res),
    );
  }
}

/// Ajoute à `extra` la disposition bilatérale (position, côté, fin) lue dans
/// `result.station_details`, que le modèle [StationDetail] ne garde pas.
Map<String, dynamic> enrichExtra(Map<String, dynamic> extra, Map<String, dynamic> rawResult) {
  final sd = rawResult['station_details'];
  if (sd is List && sd.any((s) => s is Map && s['side'] != null)) {
    extra['layout'] = [
      for (final s in sd)
        if (s is Map)
          {
            'station': s['station'],
            'position': s['position'],
            'side': s['side'],
            'finish_time': s['finish_time'],
            'idle_inside': s['idle_inside'],
          },
    ];
  }
  return extra;
}

/// Ligne bilatérale : un poste = une position et un côté.
class SidedStation {
  final int station;
  final int position;
  final String side; // L | R
  final double finishTime;
  final double idleInside;
  const SidedStation(this.station, this.position, this.side, this.finishTime, this.idleInside);
}

/// Disposition bilatérale d'un résultat (`extra['layout']`), triée par position puis côté.
List<SidedStation> twoSidedLayout(Map<String, dynamic> extra) {
  final l = extra['layout'];
  if (l is! List) return const [];
  final out = [
    for (final s in l)
      if (s is Map)
        SidedStation(
          (s['station'] as num?)?.toInt() ?? 0,
          (s['position'] as num?)?.toInt() ?? 0,
          (s['side'] ?? '').toString(),
          (s['finish_time'] as num?)?.toDouble() ?? 0,
          (s['idle_inside'] as num?)?.toDouble() ?? 0,
        ),
  ]..sort((a, b) => a.position != b.position ? a.position.compareTo(b.position) : a.side.compareTo(b.side));
  return out;
}

/// Ligne en U : opérations d'un poste à l'aller et au retour.
class UStation {
  final int station;
  final List<String> outbound;
  final List<String> inbound;
  const UStation(this.station, this.outbound, this.inbound);
}

/// Ordre de passage d'une ligne en U, reconstitué à partir des postes et des précédences
/// (le serveur ne renvoie que les opérations de chaque poste) : le poste k occupe la
/// position k à l'aller et 2N+1−k au retour ; une opération va à l'aller sauf si l'un
/// de ses précédents est placé plus loin, auquel cas elle est faite au retour.
List<UStation> uLineOrder(Problem p, BalanceResult b) {
  final n = b.stationDetails.length;
  final stationOf = <String, int>{};
  for (final st in b.stationDetails) {
    for (final o in st.operations) {
      stationOf[o] = stationOf.containsKey(o) ? (stationOf[o]! < st.station ? stationOf[o]! : st.station) : st.station;
    }
  }
  final preds = {for (final o in p.operations) o.id: o.predecessors};
  final pos = <String, int>{};
  int place(String id, [Set<String>? seen]) {
    final known = pos[id];
    if (known != null) return known;
    final k = stationOf[id];
    if (k == null) return 0; // opération facultative non affectée
    final s = seen ?? <String>{};
    if (!s.add(id)) return k; // garde-fou contre un cycle
    var need = 0;
    for (final q in preds[id] ?? const <String>[]) {
      final pq = place(q, s);
      if (pq > need) need = pq;
    }
    final v = need <= k ? k : 2 * n + 1 - k;
    pos[id] = v;
    return v;
  }

  return [
    for (final st in b.stationDetails)
      () {
        final out = <String>[], back = <String>[];
        for (final o in st.operations) {
          (place(o) > n ? back : out).add(o);
        }
        return UStation(st.station, out, back);
      }(),
  ];
}

/// Analyse multi-variantes calculée par le serveur (`extra.analysis`).
MixedModelAnalysis? mixedAnalysisFromJson(Map<String, dynamic> extra) {
  final a = extra['analysis'];
  if (a is! Map) return null;
  Map<String, double> md(Object? v) => {
    for (final e in ((v as Map?) ?? const {}).entries) e.key.toString(): (e.value as num).toDouble(),
  };
  return MixedModelAnalysis(
    cycle: (a['cycle'] as num?)?.toDouble() ?? 0,
    variantIds: [for (final v in (a['variants'] as List? ?? const [])) v.toString()],
    shares: md(a['shares']),
    stations: [for (final s in (a['stations'] as List? ?? const [])) (s as num).toInt()],
    loads: [for (final l in (a['loads'] as List? ?? const [])) md(l)],
    weightedLoads: [for (final w in (a['weighted_loads'] as List? ?? const [])) (w as num).toDouble()],
    workContent: md(a['work_content']),
    weightedContent: (a['weighted_content'] as num?)?.toDouble() ?? 0,
    weightedEfficiency: (a['weighted_efficiency'] as num?)?.toDouble() ?? 0,
    variantEfficiency: md(a['variant_efficiency']),
    maxOverload: md(a['max_overload']),
    maxIdle: md(a['max_idle']),
    smoothness: md(a['smoothness']),
    horizontalDeviation: (a['horizontal_deviation'] as num?)?.toDouble() ?? 0,
    overloads: [
      for (final o in (a['overloads'] as List? ?? const []))
        if (o is Map)
          VariantOverload(
            (o['station'] as num).toInt(),
            o['variant'].toString(),
            (o['load'] as num).toDouble(),
            (o['excess'] as num).toDouble(),
          ),
    ],
    operators: (a['operators'] as num?)?.toInt() ?? 0,
  );
}

/// Séquence de lancement calculée par le serveur (`extra.sequencing`).
SequencingComparison? sequencingFromJson(Map<String, dynamic> extra) {
  final s = extra['sequencing'];
  if (s is! Map || s['leveled'] is! Map || s['batch'] is! Map) return null;
  SequenceSimulation sim(Map m) => SequenceSimulation(
    sequence: [for (final v in (m['sequence'] as List? ?? const [])) v.toString()],
    utilityWork: [for (final u in (m['utility_work'] as List? ?? const [])) (u as num).toDouble()],
    drift: const [],
    cumulativeOverload: const [],
    totalUtilityWork: (m['total_utility_work'] as num?)?.toDouble() ?? 0,
    maxDrift: (m['max_drift'] as num?)?.toDouble() ?? 0,
    unitsWithUtility: (m['units_with_utility'] as num?)?.toInt() ?? 0,
  );
  return SequencingComparison(
    {for (final e in ((s['minimum_part_set'] as Map?) ?? const {}).entries) e.key.toString(): (e.value as num).toInt()},
    sim(s['leveled'] as Map),
    sim(s['batch'] as Map),
  );
}

/// Une ligne du tableau de comparaison.
class ComparisonRow {
  final String algorithm;
  final String label;
  final int? stations;
  final double? cycle;
  final double? efficiency;
  final double? smoothness;
  final double? seconds;
  final String status;
  final bool compliant;
  final String error;

  const ComparisonRow({
    required this.algorithm,
    required this.label,
    this.stations,
    this.cycle,
    this.efficiency,
    this.smoothness,
    this.seconds,
    this.status = '',
    this.compliant = false,
    this.error = '',
  });

  factory ComparisonRow.fromResult(String algorithm, String label, BalanceResult b, {double? seconds}) => ComparisonRow(
    algorithm: algorithm,
    label: label,
    stations: b.stationsUsed,
    cycle: b.actualCycleTime,
    efficiency: b.efficiency,
    smoothness: b.smoothnessIndex,
    seconds: seconds ?? b.solveTimeSeconds,
    status: b.status,
    compliant: b.compliant,
    error: (b.success || b.stationsUsed > 0) ? '' : (b.errorMessage.isEmpty ? b.status : b.errorMessage),
  );

  factory ComparisonRow.failed(String algorithm, String label, String error) =>
      ComparisonRow(algorithm: algorithm, label: label, error: error);

  bool get ok => error.isEmpty && stations != null;
}

/// Meilleure ligne : moins de postes, puis meilleur rendement, puis meilleur lissage.
ComparisonRow? bestRow(List<ComparisonRow> rows) {
  final ok = rows.where((r) => r.ok).toList();
  if (ok.isEmpty) return null;
  ok.sort((a, b) {
    final s = a.stations!.compareTo(b.stations!);
    if (s != 0) return s;
    final e = (b.efficiency ?? 0).compareTo(a.efficiency ?? 0);
    if (e != 0) return e;
    return (a.smoothness ?? 0).compareTo(b.smoothness ?? 0);
  });
  return ok.first;
}
