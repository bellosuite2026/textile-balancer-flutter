/// Registre des packs métier et pack actif.
///
/// - Les packs embarqués sont listés dans `assets/packs/index.json` et lus depuis
///   `assets/packs/<id>/pack.json` au démarrage ([PackRegistry.loadFromAssets]).
/// - Le pack actif et la langue sont tenus par [PackController] ; leur persistance
///   (par atelier pour le pack, par appareil pour la langue) est faite par `AppState`
///   dans les réglages locaux. Pour les ateliers cloud, le choix reste côté client
///   pour l'instant (pas encore de colonne côté serveur, voir docs/PACKS.md).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/config.dart';
import '../engine/workshop_catalog.dart';
import 'industry_pack.dart';

/// Pack utilisé quand aucun choix n'est enregistré.
const kDefaultPackId = 'textile';

class PackRegistry {
  final Map<String, IndustryPack> _packs = {};

  /// Erreurs de chargement (pack ignoré mais application utilisable).
  final List<String> loadErrors = [];

  Iterable<IndustryPack> get all => _packs.values;
  IndustryPack? operator [](String id) => _packs[id];
  bool contains(String id) => _packs.containsKey(id);

  /// Enregistre un pack. Une version plus ancienne que celle déjà présente est refusée.
  void register(IndustryPack p) {
    final cur = _packs[p.id];
    if (cur != null && p.version.compareTo(cur.version) < 0) {
      throw StateError('Pack ${p.id} : version ${p.version} plus ancienne que ${cur.version} déjà chargée');
    }
    _packs[p.id] = p;
  }

  /// Packs proposés dans le sélecteur : stables, plus les ébauches si [showDrafts].
  List<IndustryPack> selectable({required bool showDrafts}) =>
      [for (final p in _packs.values) if (!p.isDraft || showDrafts) p];

  /// Charge l'index et chaque pack depuis les assets. Un pack invalide est ignoré
  /// (erreur notée dans [loadErrors]) sauf le pack par défaut, indispensable.
  static Future<PackRegistry> loadFromAssets([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    final index = (jsonDecode(await b.loadString('assets/packs/index.json')) as Map).cast<String, dynamic>();
    final ids = (index['packs'] as List).cast<String>();
    return fromSources({for (final id in ids) id: await b.loadString('assets/packs/$id/pack.json')});
  }

  /// Construit un registre à partir des textes JSON (tests, packs téléchargés).
  static PackRegistry fromSources(Map<String, String> sources) {
    final r = PackRegistry();
    for (final e in sources.entries) {
      try {
        final p = IndustryPack.fromJsonString(e.value);
        if (p.id != e.key) throw PackFormatException(e.key, ['id « ${p.id} » différent du dossier « ${e.key} »']);
        r.register(p);
      } on PackFormatException catch (err) {
        if (e.key == kDefaultPackId) rethrow;
        r.loadErrors.add(err.toString());
      }
    }
    if (!r.contains(kDefaultPackId)) throw StateError('Pack par défaut « $kDefaultPackId » introuvable');
    return r;
  }
}

/// Pack actif + langue d'affichage. Notifie l'interface à chaque changement.
class PackController extends ChangeNotifier {
  PackController({PackRegistry? registry, bool? showDrafts})
      : showDrafts = showDrafts ?? AppConfig.experimentalPacks,
        _registry = registry;

  /// Instance de l'application (installée par `main` et par la configuration des tests).
  static PackController instance = PackController();

  PackRegistry? _registry;
  PackRegistry get registry => _registry ?? (throw StateError('Packs non chargés'));
  bool get loaded => _registry != null;

  /// Affiche les packs en ébauche (drapeau `--dart-define=TLB_EXPERIMENTAL_PACKS=true`).
  bool showDrafts;

  IndustryPack? _active;
  String _language = 'fr';

  IndustryPack get active => _active ?? registry[kDefaultPackId]!;
  String get language => _language;
  bool get isRtl => _language == 'ar';

  List<IndustryPack> get selectable => registry.selectable(showDrafts: showDrafts);

  /// Installe un registre et active le pack par défaut (installe aussi sa bibliothèque de machines).
  void attach(PackRegistry r) {
    _registry = r;
    activate(kDefaultPackId);
  }

  /// Active un pack ; un identifiant inconnu (pack retiré) retombe sur le pack par défaut.
  /// Un pack sans bibliothèque d'équipements garde celle du pack par défaut pour le plan.
  void activate(String? id) {
    final p = (id == null ? null : registry[id]) ?? registry[kDefaultPackId]!;
    final changed = !identical(p, _active);
    _active = p;
    MachineLibrary.install((p.machines.isEmpty ? registry[kDefaultPackId]! : p).toMachineLibrary());
    if (changed) notifyListeners();
  }

  void setLanguage(String lang) {
    final l = kPackLanguages.contains(lang) ? lang : 'fr';
    if (l == _language) return;
    _language = l;
    notifyListeners();
  }
}
