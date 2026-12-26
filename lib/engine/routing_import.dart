/// Import d'une gamme multi-variantes depuis le **modèle de collecte câblage**
/// (classeur `Modele_collecte_gamme_cablage.xlsx` : onglets Variantes, Operations,
/// Synthese_exemple, Contraintes) ou depuis le **modèle CSV « matrice »** (une colonne de
/// temps par variante). Format décrit dans docs/IMPORT_GAMME_CABLAGE.md.
///
/// Dart pur : reçoit des feuilles déjà lues en lignes de texte (le décodage .xlsx est
/// dans `data/importers.dart`). Erreurs explicites ([RoutingImportException]) : onglet
/// ou colonne manquant, variante inconnue, précédent inconnu, identifiant en double,
/// cycle de précédences, takt introuvable.
library;

import 'diagnostics.dart' show hasPrecedenceCycle;
import 'mixed_model.dart';
import 'models.dart';
import 'pyfmt.dart';

class RoutingImportException implements Exception {
  final String message;
  const RoutingImportException(this.message);
  @override
  String toString() => message;
}

/// Gamme importée et remarques (colonnes ignorées, conversions…).
class RoutingImport {
  final Problem problem;
  final List<String> warnings;

  /// Unité des temps de la gamme (« s » ou « min »).
  final String timeUnit;
  const RoutingImport(this.problem, this.warnings, this.timeUnit);
}

/// Minuscules sans accents ni espaces superflus (comparaison des en-têtes).
String _norm(String s) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().trim().split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ');
}

double? _num(String s) {
  final t = s.trim().replaceAll('\u00a0', '').replaceAll(' ', '');
  if (t.isEmpty || t.startsWith('=')) return null; // cellule vide ou formule sans valeur
  return double.tryParse(t.replaceAll(',', '.'));
}

String _cell(List<String> row, int i) => (i >= 0 && i < row.length) ? row[i].trim() : '';

List<String> _splitList(String s) =>
    s.split(RegExp(r'[;,]')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList();

/// Facteur de conversion d'une unité de la colonne « Unité » vers [target].
double _unitFactor(String unit, String target) {
  final u = _norm(unit);
  final isMin = u.startsWith('min') || u.startsWith('mn');
  final isTmu = u.startsWith('tmu');
  final seconds = isTmu ? 0.036 : (isMin ? 60.0 : 1.0);
  return target == 'min' ? seconds / 60 : seconds;
}

/// Ligne d'en-tête : première ligne qui contient une cellule égale à [key].
int _headerRow(List<List<String>> rows, String key) {
  for (var i = 0; i < rows.length && i < 15; i++) {
    if (rows[i].any((c) => _norm(c) == key)) return i;
  }
  return -1;
}

int _col(List<String> header, bool Function(String h) test) {
  for (var i = 0; i < header.length; i++) {
    if (test(_norm(header[i]))) return i;
  }
  return -1;
}

/// Recherche d'un onglet par nom normalisé (préfixe).
List<List<String>>? _sheet(Map<String, List<List<String>>> sheets, String prefix) {
  for (final e in sheets.entries) {
    if (_norm(e.key).replaceAll(' ', '_').startsWith(prefix)) return e.value;
  }
  return null;
}

/// Contrôles communs : précédents connus, pas de cycle, au moins une opération.
void _checkGraph(List<Operation> ops) {
  if (ops.isEmpty) throw const RoutingImportException('Aucune opération lue.');
  final ids = {for (final o in ops) o.id};
  for (final o in ops) {
    for (final p in o.predecessors) {
      if (!ids.contains(p)) {
        throw RoutingImportException('Opération ${o.id} : précédent inconnu « $p ».');
      }
      if (p == o.id) throw RoutingImportException('Opération ${o.id} : elle se précède elle-même.');
    }
  }
  if (hasPrecedenceCycle(Problem(targetCycleTime: 1, operations: ops))) {
    throw RoutingImportException('Cycle dans les précédences : ${_cycleOf(ops).join(' → ')}.');
  }
}

List<String> _cycleOf(List<Operation> ops) {
  final byId = {for (final o in ops) o.id: o};
  final state = <String, int>{};
  final stack = <String>[];
  List<String>? found;
  bool dfs(String id) {
    state[id] = 1;
    stack.add(id);
    for (final p in byId[id]!.predecessors) {
      if (state[p] == 1) {
        found = [...stack.sublist(stack.indexOf(p)), p].reversed.toList();
        return true;
      }
      if (state[p] == null && dfs(p)) return true;
    }
    stack.removeLast();
    state[id] = 2;
    return false;
  }

  for (final o in ops) {
    if (state[o.id] == null && dfs(o.id)) break;
  }
  return found ?? const [];
}

/// Classeur du modèle de collecte câblage → gamme multi-variantes.
///
/// [timeUnit] : unité des temps de la gamme créée (« s » par défaut, comme le modèle ;
/// « min » pour un atelier dont le pack compte en minutes). [takt] : takt imposé
/// (sinon lu ou calculé dans le classeur).
RoutingImport parseCablingWorkbook(Map<String, List<List<String>>> sheets,
    {String timeUnit = 's', String? name, double? takt}) {
  final warnings = <String>[];
  final opsRows = _sheet(sheets, 'operation');
  if (opsRows == null) {
    throw RoutingImportException(
        'Onglet « Operations » introuvable (onglets lus : ${sheets.keys.join(', ')}).');
  }

  // ---- Variantes
  final variants = <ProductVariant>[];
  final varRows = _sheet(sheets, 'variante');
  if (varRows != null) {
    final h = _headerRow(varRows, 'code variante');
    if (h < 0) throw const RoutingImportException('Onglet « Variantes » : colonne « Code variante » introuvable.');
    final head = varRows[h];
    final cCode = _col(head, (x) => x == 'code variante');
    final cDesc = _col(head, (x) => x.startsWith('description'));
    final cVol = _col(head, (x) => x.startsWith('volume'));
    final cPct = _col(head, (x) => x.startsWith('% du mix') || x == 'part du mix');
    if (cVol < 0 && cPct < 0) {
      throw const RoutingImportException('Onglet « Variantes » : colonne « Volume / jour » ou « % du mix » introuvable.');
    }
    for (var i = h + 1; i < varRows.length; i++) {
      final r = varRows[i];
      final code = _cell(r, cCode);
      if (code.isEmpty) continue;
      if (variants.any((v) => v.id == code)) {
        throw RoutingImportException('Onglet « Variantes », ligne ${i + 1} : code « $code » en double.');
      }
      var d = _num(_cell(r, cVol));
      if (d == null && cPct >= 0) {
        final p = _num(_cell(r, cPct).replaceAll('%', ''));
        if (p != null) d = p <= 1 ? p * 100 : p;
      }
      if (d == null || d < 0) {
        throw RoutingImportException('Onglet « Variantes », ligne ${i + 1} : volume ou % du mix manquant pour « $code ».');
      }
      variants.add(ProductVariant(id: code, name: _cell(r, cDesc), demand: d));
    }
    if (variants.isEmpty) throw const RoutingImportException('Onglet « Variantes » : aucune variante.');
  } else {
    warnings.add('Onglet « Variantes » absent : gamme mono-modèle.');
  }
  final vids = [for (final v in variants) v.id];

  // ---- Opérations
  final h = _headerRow(opsRows, 'id');
  if (h < 0) throw const RoutingImportException('Onglet « Operations » : colonne « Id » introuvable.');
  final head = opsRows[h];
  final cId = _col(head, (x) => x == 'id');
  final cName = _col(head, (x) => x.startsWith('libelle'));
  final cTime = _col(head, (x) => x.startsWith('temps standard'));
  final cUnit = _col(head, (x) => x.startsWith('unite'));
  final cPred = _col(head, (x) => x.startsWith('precedent'));
  final cVar = _col(head, (x) => x.startsWith('variante'));
  final cSpec = _col(head, (x) => x.startsWith('temps specifique'));
  final missing = [
    if (cTime < 0) '« Temps standard »',
    if (cPred < 0) '« Précédents (Id ; Id) »',
    if (vids.isNotEmpty && cVar < 0) '« Variante(s) concernée(s) »',
  ];
  if (missing.isNotEmpty) {
    throw RoutingImportException('Onglet « Operations » : colonne(s) ${missing.join(', ')} introuvable(s).');
  }
  final ops = <Operation>[];
  var lotUnit = false;
  for (var i = h + 1; i < opsRows.length; i++) {
    final r = opsRows[i];
    final id = _cell(r, cId);
    if (id.isEmpty) continue;
    final line = 'Onglet « Operations », ligne ${i + 1} ($id)';
    if (ops.any((o) => o.id == id)) throw RoutingImportException('$line : identifiant en double.');
    final t0 = _num(_cell(r, cTime));
    if (t0 == null || t0 < 0) throw RoutingImportException('$line : temps standard manquant ou invalide.');
    final unit = _cell(r, cUnit);
    if (_norm(unit).contains('lot')) lotUnit = true;
    final f = _unitFactor(unit, timeUnit);
    final vt = <String, double>{};
    if (vids.isNotEmpty) {
      final scope = _cell(r, cVar);
      final all = scope.isEmpty || _norm(scope) == 'toutes' || _norm(scope) == 'all';
      final concerned = all ? vids : _splitList(scope);
      for (final v in concerned) {
        if (!vids.contains(v)) throw RoutingImportException('$line : variante inconnue « $v ».');
      }
      final spec = <String, double>{};
      for (final part in _splitList(_cell(r, cSpec))) {
        final kv = part.split('=');
        final x = kv.length == 2 ? _num(kv[1]) : null;
        if (x == null || x < 0) throw RoutingImportException('$line : temps spécifique illisible « $part » (format CODE=temps).');
        final v = kv[0].trim();
        if (!vids.contains(v)) throw RoutingImportException('$line : variante inconnue « $v » dans les temps spécifiques.');
        spec[v] = x;
      }
      for (final v in vids) {
        vt[v] = pyRound((concerned.contains(v) ? (spec[v] ?? t0) : 0.0) * f, 6);
      }
    }
    ops.add(Operation(
      id: id,
      name: _cell(r, cName),
      duration: pyRound(t0 * f, 6),
      predecessors: _splitList(_cell(r, cPred)),
      variantTimes: vt,
    ));
  }
  _checkGraph(ops);
  if (lotUnit) warnings.add('Des temps sont donnés « par lot » : ramenez-les à l\'unité avant l\'équilibrage.');

  // ---- Takt
  var c = takt;
  String? taktSource;
  if (c == null) {
    for (final e in sheets.entries) {
      for (final r in e.value) {
        if (r.length < 2) continue;
        final label = _norm(r[0]);
        if (label.startsWith('takt')) {
          final x = _num(r[1]);
          if (x != null && x > 0) {
            c = x * _unitFactor(label.contains('min') ? 'min' : 's', timeUnit);
            taktSource = 'lu dans « ${e.key} »';
            break;
          }
        }
      }
      if (c != null) break;
    }
  }
  if (c == null) {
    double? open, shifts;
    for (final e in sheets.entries) {
      for (final r in e.value) {
        if (r.length < 2) continue;
        final label = _norm(r[0]);
        if (label.startsWith("temps d'ouverture") || label.startsWith('temps d’ouverture')) open ??= _num(r[1]);
        if (label.startsWith("nombre d'equipes") || label.startsWith('nombre d’equipes')) shifts ??= _num(r[1]);
      }
    }
    final vol = variants.fold(0.0, (s, v) => s + v.demand);
    if (open != null && open > 0 && vol > 0) {
      final sec = open * (shifts ?? 1) * 60 / vol;
      c = sec * _unitFactor('s', timeUnit);
      taktSource = 'calculé : ${pyFixed(open, 0)} min × ${pyFixed(shifts ?? 1, 0)} équipe(s) / ${pyFixed(vol, 0)} unités';
    }
  }
  if (c == null || c <= 0) {
    throw const RoutingImportException(
        'Takt introuvable : ajoutez une ligne « Takt (s / faisceau) » ou « Temps d\'ouverture par équipe (min) » '
        'et « Nombre d\'équipes / jour » (onglet Synthese), ou saisissez la cadence après import.');
  }
  warnings.add('Takt ${pyFixed(c, 3)} $timeUnit ($taktSource).');

  final p = Problem(
    name: name ?? 'Gamme câblage',
    targetCycleTime: pyRound(c, 6),
    operations: ops,
    variants: variants,
  );

  // ---- Contraintes : tolérance « takt par variante » (ex. CT7 : 110 %)
  final ct = _sheet(sheets, 'contrainte');
  if (ct != null && variants.isNotEmpty) {
    for (final r in ct) {
      if (r.length < 4) continue;
      if (!_norm(_cell(r, 1)).contains('takt par variante')) continue;
      final m = RegExp(r'(\d+(?:[.,]\d+)?)\s*%').firstMatch(_cell(r, 3));
      final pct = m == null ? null : _num(m.group(1)!);
      p.mixedModelMode = mixedModeVariant;
      if (pct != null && pct >= 100) p.variantTolerance = pct / 100;
      warnings.add('Contrainte « ${_cell(r, 0)} » : équilibrage par variante, tolérance '
          '${pyFixed(p.variantTolerance * 100, 0)} % (appliquée à toutes les variantes).');
      break;
    }
  }
  syncWeightedDurations(p);
  final ignored = [
    for (final s in sheets.keys)
      if (!RegExp(r'^(operation|variante|synthese|contrainte|instruction)').hasMatch(_norm(s).replaceAll(' ', '_'))) s,
  ];
  if (ignored.isNotEmpty) warnings.add('Onglets non importés : ${ignored.join(', ')}.');
  return RoutingImport(p, warnings, timeUnit);
}

/// Modèle CSV « matrice » (séparateur ; ou ,) :
///
/// ```
/// Id;Libellé;Précédents;BASE;CONF;PREM
/// #DEMANDE;;;600;420;180
/// #TAKT;45
/// OP10;Coupe;;18;18;18
/// OP50;Pré-assemblage;OP10;OP20;0;25;25
/// ```
///
/// Une colonne de temps par variante (0 = non faite). `#DEMANDE` donne la demande par
/// variante, `#TAKT` le takt (dans l'unité des temps). Sans colonne de variante en plus
/// d'une colonne « Temps » : gamme mono-modèle.
RoutingImport parseRoutingMatrixCsv(List<List<String>> rows, {String timeUnit = 's', String? name, double? takt}) {
  final h = _headerRow(rows, 'id');
  if (h < 0) throw const RoutingImportException('CSV : ligne d\'en-tête avec une colonne « Id » introuvable.');
  final head = rows[h];
  final cId = _col(head, (x) => x == 'id');
  final cName = _col(head, (x) => x.startsWith('libelle') || x == 'nom' || x == 'name');
  final cPred = _col(head, (x) => x.startsWith('precedent') || x == 'predecessors');
  final cTime = _col(head, (x) => x == 'temps' || x.startsWith('temps standard') || x == 'duration');
  if (cPred < 0) throw const RoutingImportException('CSV : colonne « Précédents » introuvable.');
  final vCols = <int>[
    for (var i = 0; i < head.length; i++)
      if (i != cId && i != cName && i != cPred && i != cTime && head[i].trim().isNotEmpty) i,
  ];
  if (vCols.isEmpty && cTime < 0) {
    throw const RoutingImportException('CSV : aucune colonne de temps (une colonne par variante ou « Temps »).');
  }
  final vids = [for (final i in vCols) head[i].trim()];
  final demand = <String, double>{};
  double? c = takt;
  final ops = <Operation>[];
  for (var i = h + 1; i < rows.length; i++) {
    final r = rows[i];
    final id = _cell(r, cId);
    if (id.isEmpty) continue;
    final key = _norm(id);
    if (key == '#demande' || key == '#demand') {
      for (var k = 0; k < vCols.length; k++) {
        final d = _num(_cell(r, vCols[k]));
        if (d == null || d < 0) throw RoutingImportException('CSV, ligne ${i + 1} : demande manquante pour « ${vids[k]} ».');
        demand[vids[k]] = d;
      }
      continue;
    }
    if (key == '#takt') {
      final x = r.skip(cId + 1).map(_num).firstWhere((v) => v != null, orElse: () => null);
      if (x == null || x <= 0) throw RoutingImportException('CSV, ligne ${i + 1} : takt illisible.');
      c ??= x;
      continue;
    }
    if (id.startsWith('#')) continue; // commentaire
    final line = 'CSV, ligne ${i + 1} ($id)';
    if (ops.any((o) => o.id == id)) throw RoutingImportException('$line : identifiant en double.');
    final vt = <String, double>{};
    for (var k = 0; k < vCols.length; k++) {
      final x = _num(_cell(r, vCols[k]));
      if (x == null || x < 0) throw RoutingImportException('$line : temps manquant ou invalide pour « ${vids[k]} ».');
      vt[vids[k]] = x;
    }
    final t0 = cTime >= 0 ? _num(_cell(r, cTime)) : null;
    if (vCols.isEmpty && (t0 == null || t0 < 0)) throw RoutingImportException('$line : temps manquant ou invalide.');
    ops.add(Operation(
      id: id,
      name: cName >= 0 ? _cell(r, cName) : '',
      duration: t0 ?? (vt.values.isEmpty ? 0 : vt.values.reduce((a, b) => a > b ? a : b)),
      predecessors: _splitList(_cell(r, cPred)),
      variantTimes: vt,
    ));
  }
  _checkGraph(ops);
  if (vids.isNotEmpty && demand.isEmpty) {
    throw const RoutingImportException('CSV : ligne « #DEMANDE » (demande par variante) introuvable.');
  }
  if (c == null || c <= 0) throw const RoutingImportException('CSV : ligne « #TAKT » introuvable.');
  final p = Problem(
    name: name ?? 'Gamme importée',
    targetCycleTime: c,
    operations: ops,
    variants: [for (final v in vids) ProductVariant(id: v, demand: demand[v]!)],
  );
  syncWeightedDurations(p);
  return RoutingImport(p, ['Takt ${pyFixed(c, 3)} $timeUnit (lu dans le CSV).'], timeUnit);
}
