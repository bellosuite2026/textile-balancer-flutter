/// Pack métier : vocabulaire, bibliothèque d'équipements, catalogues, KPI et
/// réglages par défaut d'une industrie. Les packs sont des données (JSON), pas du
/// code : voir docs/PACKS.md et `assets/packs/pack.schema.json`.
///
/// Dart pur (aucune dépendance Flutter) : testable hors écran.
library;

import 'dart:convert';

import '../engine/workshop_catalog.dart';

/// Version du format de pack comprise par cette version de l'application.
const kPackSchemaVersion = 1;

/// Langues gérées par les packs (fr par défaut, ar en RTL, en).
const kPackLanguages = ['fr', 'ar', 'en'];

/// Clés de vocabulaire obligatoires dans tout pack (au moins en français).
const kRequiredVocabulary = [
  'routing',
  'routing_plural',
  'operation',
  'operation_plural',
  'station',
  'station_plural',
  'operator',
  'operator_plural',
  'unit_of_work',
  'unit_of_work_plural',
];

/// Pack invalide : [errors] liste tous les problèmes trouvés (chemin JSON + message).
class PackFormatException implements Exception {
  PackFormatException(this.packId, this.errors);
  final String packId;
  final List<String> errors;
  @override
  String toString() => 'Pack « $packId » invalide :\n- ${errors.join('\n- ')}';
}

/// Texte multilingue {fr, ar, en} ; repli sur le français puis sur la première valeur.
class LocalizedText {
  const LocalizedText(this.values);
  final Map<String, String> values;

  String resolve(String lang) => values[lang] ?? values['fr'] ?? (values.isEmpty ? '' : values.values.first);
  String get fr => resolve('fr');

  Map<String, dynamic> toJson() => values;
}

/// Version sémantique `majeur.mineur.correctif`.
class PackVersion implements Comparable<PackVersion> {
  const PackVersion(this.major, this.minor, this.patch);
  final int major, minor, patch;

  static final _re = RegExp(r'^(\d+)\.(\d+)\.(\d+)$');
  static PackVersion? tryParse(String s) {
    final m = _re.firstMatch(s);
    return m == null ? null : PackVersion(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  @override
  int compareTo(PackVersion o) =>
      major != o.major ? major - o.major : (minor != o.minor ? minor - o.minor : patch - o.patch);
  @override
  String toString() => '$major.$minor.$patch';
}

class IndustryPack {
  IndustryPack({
    required this.id,
    required this.version,
    required this.schemaVersion,
    required this.status,
    required this.names,
    required this.description,
    required this.icon,
    required this.vocabulary,
    required this.machines,
    required this.machineFamilies,
    required this.zones,
    required this.operationCatalogue,
    required this.kpis,
    required this.defaults,
    required this.features,
  });

  final String id;
  final PackVersion version;
  final int schemaVersion;

  /// `stable` (proposé à tous) ou `draft` (visible seulement avec le drapeau des packs expérimentaux).
  final String status;
  final LocalizedText names;
  final LocalizedText description;
  final String icon;

  /// Clé de vocabulaire (`station`, `routing`…) → texte par langue.
  final Map<String, LocalizedText> vocabulary;
  final List<MachineSpec> machines;
  final Map<String, List<String>> machineFamilies;

  /// Zones du plan : id → libellé.
  final Map<String, LocalizedText> zones;

  /// Référence aux catalogues d'opérations (côté serveur ou fichiers d'exemple embarqués).
  final Map<String, dynamic> operationCatalogue;
  final List<String> kpis;
  final PackDefaults defaults;
  final Map<String, bool> features;

  bool get isDraft => status == 'draft';
  bool feature(String key) => features[key] ?? false;

  /// Terme du pack dans la langue demandée (repli : français), ou null si la clé est absente.
  String? term(String key, String lang) => vocabulary[key]?.resolve(lang);

  /// Bibliothèque d'équipements à installer pour le moteur et le plan d'atelier
  /// (libellés en français : ce sont ceux enregistrés dans les plans et les rapports).
  MachineLibrary toMachineLibrary() => MachineLibrary(
        machines: {for (final m in machines) m.type: m},
        zones: {for (final e in zones.entries) e.key: e.value.fr},
        families: machineFamilies,
      );

  static IndustryPack fromJsonString(String src) {
    final Object? j;
    try {
      j = jsonDecode(src);
    } on FormatException catch (e) {
      throw PackFormatException('?', ['JSON illisible : ${e.message}']);
    }
    if (j is! Map) throw PackFormatException('?', ['la racine doit être un objet JSON']);
    return fromJson(j.cast<String, dynamic>());
  }

  /// Lit et valide un pack. Toutes les erreurs sont rassemblées dans une seule
  /// [PackFormatException] pour que l'auteur du pack les corrige en une fois.
  static IndustryPack fromJson(Map<String, dynamic> j) {
    final errors = <String>[];
    final id = j['id'];
    final pid = id is String ? id : '?';
    if (id is! String || !RegExp(r'^[a-z][a-z0-9_-]{1,31}$').hasMatch(id)) {
      errors.add('id : identifiant requis (minuscules, chiffres, - ou _, 2 à 32 caractères)');
    }
    final sv = j['schema_version'];
    if (sv is! int) {
      errors.add('schema_version : entier requis');
    } else if (sv > kPackSchemaVersion) {
      errors.add('schema_version : $sv non géré par cette version de l\'application (max $kPackSchemaVersion)');
    } else if (sv < 1) {
      errors.add('schema_version : doit être ≥ 1');
    }
    final v = j['version'] is String ? PackVersion.tryParse(j['version'] as String) : null;
    if (v == null) errors.add('version : version sémantique requise (ex. 1.0.0)');
    final status = j['status'] ?? 'stable';
    if (status != 'stable' && status != 'draft') errors.add('status : « stable » ou « draft »');

    LocalizedText? text(Object? o, String path, {bool required = true}) {
      if (o == null && !required) return null;
      if (o is! Map || o.isEmpty) {
        errors.add('$path : objet {fr, ar, en} requis');
        return null;
      }
      final m = <String, String>{};
      for (final e in o.entries) {
        if (e.value is! String || (e.value as String).isEmpty) {
          errors.add('$path.${e.key} : texte non vide requis');
        } else if (!kPackLanguages.contains(e.key)) {
          errors.add('$path.${e.key} : langue inconnue (attendu : ${kPackLanguages.join(', ')})');
        } else {
          m['${e.key}'] = e.value as String;
        }
      }
      if (!m.containsKey('fr')) errors.add('$path.fr : le français est obligatoire');
      return LocalizedText(m);
    }

    final names = text(j['names'], 'names');
    final description = text(j['description'], 'description', required: false) ?? const LocalizedText({});

    final vocab = <String, LocalizedText>{};
    final vj = j['vocabulary'];
    if (vj is! Map) {
      errors.add('vocabulary : objet requis');
    } else {
      for (final e in vj.entries) {
        final t = text(e.value, 'vocabulary.${e.key}');
        if (t != null) vocab['${e.key}'] = t;
      }
      for (final k in kRequiredVocabulary) {
        if (!vj.containsKey(k)) errors.add('vocabulary.$k : clé obligatoire manquante');
      }
    }

    final machines = <MachineSpec>[];
    final mj = j['machines'];
    if (mj is! List) {
      errors.add('machines : liste requise (éventuellement vide)');
    } else {
      final seen = <String>{};
      for (var i = 0; i < mj.length; i++) {
        final m = mj[i];
        final p = 'machines[$i]';
        if (m is! Map) {
          errors.add('$p : objet requis');
          continue;
        }
        final type = m['type'];
        final w = m['w'], d = m['d'];
        final label = text(m['label'], '$p.label');
        if (type is! String || type.isEmpty) errors.add('$p.type : texte requis');
        if (type is String && !seen.add(type)) errors.add('$p.type : « $type » en double');
        if (w is! num || w <= 0) errors.add('$p.w : largeur (m) > 0 requise');
        if (d is! num || d <= 0) errors.add('$p.d : profondeur (m) > 0 requise');
        for (final k in ['machine_type', 'category', 'shape']) {
          if (m[k] is! String) errors.add('$p.$k : texte requis (vide autorisé pour machine_type)');
        }
        if (type is String && w is num && d is num && label != null &&
            m['machine_type'] is String && m['category'] is String && m['shape'] is String) {
          machines.add(MachineSpec(type, label.fr, w.toDouble(), d.toDouble(), m['machine_type'] as String,
              m['category'] as String, m['shape'] as String));
        }
      }
    }

    final fams = <String, List<String>>{};
    final fj = j['machine_families'] ?? const {};
    if (fj is! Map) {
      errors.add('machine_families : objet requis');
    } else {
      for (final e in fj.entries) {
        if (e.value is! List || (e.value as List).any((x) => x is! String)) {
          errors.add('machine_families.${e.key} : liste de types requise');
        } else {
          fams['${e.key}'] = (e.value as List).cast<String>();
        }
      }
    }

    final zones = <String, LocalizedText>{};
    final zj = j['zones'] ?? const [];
    if (zj is! List) {
      errors.add('zones : liste requise');
    } else {
      for (var i = 0; i < zj.length; i++) {
        final z = zj[i];
        if (z is! Map || z['id'] is! String) {
          errors.add('zones[$i].id : texte requis');
          continue;
        }
        final t = text(z['label'], 'zones[$i].label');
        if (t != null) zones[z['id'] as String] = t;
      }
    }

    final cat = j['operation_catalogue'] ?? const {};
    if (cat is! Map) errors.add('operation_catalogue : objet requis');
    final kpis = j['kpis'] ?? const [];
    if (kpis is! List || kpis.any((x) => x is! String)) errors.add('kpis : liste de textes requise');

    PackDefaults? defaults;
    try {
      defaults = PackDefaults.fromJson((j['defaults'] as Map?)?.cast<String, dynamic>() ?? const {});
    } on FormatException catch (e) {
      errors.add('defaults : ${e.message}');
    }

    final features = <String, bool>{};
    final fe = j['features'] ?? const {};
    if (fe is! Map) {
      errors.add('features : objet requis');
    } else {
      for (final e in fe.entries) {
        if (e.value is! bool) {
          errors.add('features.${e.key} : booléen requis');
        } else {
          features['${e.key}'] = e.value as bool;
        }
      }
    }

    if (errors.isNotEmpty) throw PackFormatException(pid, errors);
    return IndustryPack(
      id: id as String,
      version: v!,
      schemaVersion: sv as int,
      status: status as String,
      names: names!,
      description: description,
      icon: j['icon'] is String ? j['icon'] as String : 'factory',
      vocabulary: vocab,
      machines: machines,
      machineFamilies: fams,
      zones: zones,
      operationCatalogue: (cat as Map).cast<String, dynamic>(),
      kpis: (kpis as List).cast<String>(),
      defaults: defaults!,
      features: features,
    );
  }
}

/// Réglages par défaut d'un pack (pré-remplissage des nouvelles gammes et de la simulation).
class PackDefaults {
  const PackDefaults({
    this.timeUnit = 'min',
    this.flowMode = 'packets',
    this.bundleSize = 10,
    this.expectedEfficiency = 0.85,
  });

  /// Unité des temps standard : `min` ou `s`.
  final String timeUnit;

  /// Mode de flux : `packets` (paquets / lots) ou `unit` (pièce à pièce).
  final String flowMode;
  final int bundleSize;
  final double expectedEfficiency;

  static PackDefaults fromJson(Map<String, dynamic> j) {
    final tu = j['time_unit'] ?? 'min';
    if (tu != 'min' && tu != 's') throw const FormatException('time_unit : « min » ou « s »');
    final fm = j['flow_mode'] ?? 'packets';
    if (fm != 'packets' && fm != 'unit') throw const FormatException('flow_mode : « packets » ou « unit »');
    final bs = j['bundle_size'] ?? 10;
    if (bs is! int || bs < 1) throw const FormatException('bundle_size : entier ≥ 1');
    final ee = j['expected_efficiency'] ?? 0.85;
    if (ee is! num || ee <= 0 || ee > 1) throw const FormatException('expected_efficiency : nombre dans ]0 ; 1]');
    return PackDefaults(timeUnit: tu as String, flowMode: fm as String, bundleSize: bs, expectedEfficiency: ee.toDouble());
  }
}
