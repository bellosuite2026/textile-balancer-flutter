/// Équilibrage multi-variantes « Par variante » (MMALBP-1 avec contrainte de cadence
/// par variante, docs/MIXED_MODEL.md).
///
/// 1. Construction gloutonne type RPW, poste par poste : une opération candidate n'est
///    acceptée que si, pour **chaque** variante, la charge du poste reste ≤ tolérance ×
///    cadence, et si la charge pondérée reste ≤ cadence. Cinq règles de priorité
///    (poids positionnel pondéré, poids positionnel sur le temps maximal des variantes,
///    temps pondéré, nombre de successeurs, temps maximal) → cinq départs.
/// 2. Recherche locale sur chaque départ : suppression de postes (vider un poste dans
///    ses voisins compatibles), puis déplacements et échanges d'opérations entre postes
///    en respectant les précédences, au critère lexicographique (opérateurs, plus forte
///    surcharge par variante, surcharge totale, lissage Σᵥ qᵥ Σₚ chargeₚᵥ²).
/// 3. Le meilleur départ est converti au format `ResultOut` (postes physiques, ouvriers,
///    KPI) par [balanceFromStations].
///
/// Contraintes prises en compte : précédences, cadence par variante et pondérée, nombre
/// de types de machine par poste et temps de changement, sections strictes. Une opération
/// trop longue pour la cadence est dédoublée (postes parallèles). Les postes physiques et
/// les ouvriers sont affectés après coup (comme RPW) ; le manque est signalé.
///
/// Dart pur et déterministe (égalités tranchées par l'ordre des opérations).
library;

import 'dart:math' as math;

import 'models.dart';
import 'pyfmt.dart';
import 'resources.dart' show collapseDetails, partSep;
import 'rpw.dart';

const double _eps = 1e-6;

class _Ctx {
  _Ctx(this.p, this.shares, this.c, this.tol) {
    final ops = p.operations;
    n = ops.length;
    idx = {for (var i = 0; i < n; i++) ops[i].id: i};
    vids = shares.keys.toList();
    q = [for (final v in vids) shares[v]!];
    tv = [
      for (final o in ops) [for (final v in vids) o.timeFor(v)],
    ];
    w = [
      for (var i = 0; i < n; i++) _dot(q, tv[i]),
    ];
    preds = [
      for (final o in ops) [for (final x in o.predecessors) if (idx.containsKey(x)) idx[x]!],
    ];
    succs = List.generate(n, (_) => <int>[]);
    for (var i = 0; i < n; i++) {
      for (final pr in preds[i]) {
        succs[pr].add(i);
      }
    }
    machine = [for (final o in ops) o.machineType];
    section = [for (final o in ops) o.section];
    cap = c * tol;
    mct = math.max(0.0, p.machineChangeTime);
    maxm = math.max(1, p.maxMachinesPerStation <= 0 ? 1 : p.maxMachinesPerStation);
    strictSec = p.sectionPolicy.toLowerCase() == 'strict';
    topo = _topoOrder();
  }

  final Problem p;
  final Map<String, double> shares;
  final double c;
  final double tol;
  late final int n;
  late final Map<String, int> idx;
  late final List<String> vids;
  late final List<double> q;
  late final List<List<double>> tv;
  late final List<double> w;
  late final List<List<int>> preds;
  late final List<List<int>> succs;
  late final List<String> machine;
  late final List<String> section;
  late final double cap;
  late final double mct;
  late final int maxm;
  late final bool strictSec;
  late final List<int> topo;

  static double _dot(List<double> a, List<double> b) {
    var s = 0.0;
    for (var i = 0; i < a.length; i++) {
      s += a[i] * b[i];
    }
    return s;
  }

  List<int> _topoOrder() {
    final indeg = [for (final pr in preds) pr.length];
    final out = <int>[];
    final ready = [for (var i = 0; i < n; i++) if (indeg[i] == 0) i];
    while (ready.isNotEmpty) {
      ready.sort();
      final i = ready.removeAt(0);
      out.add(i);
      for (final s in succs[i]) {
        if (--indeg[s] == 0) ready.add(s);
      }
    }
    if (out.length < n) {
      throw ArgumentError('Le graphe de précédences contient un cycle.');
    }
    return out;
  }

  int machineCount(Iterable<int> ops) => {for (final o in ops) if (machine[o].isNotEmpty) machine[o]}.length;

  /// Charges d'un poste par opérateur : [pondérée, variante 1, variante 2…].
  List<double> loads(List<int> ops, int par) {
    final m = machineCount(ops);
    final over = m > 1 ? mct * (m - 1) : 0.0;
    final out = List<double>.filled(vids.length + 1, over);
    for (final o in ops) {
      out[0] += w[o];
      for (var v = 0; v < vids.length; v++) {
        out[v + 1] += tv[o][v];
      }
    }
    if (par > 1) {
      for (var k = 0; k < out.length; k++) {
        out[k] /= par;
      }
    }
    return out;
  }

  /// Poste à un opérateur admissible : cadences, machines, sections.
  bool admissible(List<int> ops) {
    if (ops.isEmpty) return true;
    final l = loads(ops, 1);
    if (l[0] > c + _eps) return false;
    for (var v = 1; v < l.length; v++) {
      if (l[v] > cap + _eps) return false;
    }
    if (machineCount(ops) > maxm) return false;
    if (strictSec) {
      final secs = {for (final o in ops) if (section[o].isNotEmpty) section[o]};
      if (secs.length > 1) return false;
    }
    return true;
  }

  /// Nombre de postes parallèles pour une opération seule trop longue.
  int replicas(int o) {
    var r = c > 0 ? (w[o] / c - _eps).ceil() : 1;
    for (var v = 0; v < vids.length; v++) {
      if (cap > 0) r = math.max(r, (tv[o][v] / cap - _eps).ceil());
    }
    return math.max(1, r);
  }

  /// Coût lexicographique d'un poste : (surcharge max, surcharge totale, lissage).
  (double, double, double) stationCost(List<int> ops, int par) {
    if (ops.isEmpty) return (0, 0, 0);
    final l = loads(ops, par);
    var mx = 0.0, sum = 0.0, sq = 0.0;
    for (var v = 0; v < vids.length; v++) {
      final e = math.max(0.0, l[v + 1] - cap);
      mx = math.max(mx, e);
      sum += e;
      sq += q[v] * l[v + 1] * l[v + 1];
    }
    return (mx, sum, sq);
  }
}

class _Sol {
  _Sol(this.st, this.par);
  final List<List<int>> st;
  final List<int> par;

  int get operators => par.fold(0, (s, x) => s + x);

  List<int> where(int n) {
    final out = List<int>.filled(n, -1);
    for (var s = 0; s < st.length; s++) {
      for (final o in st[s]) {
        out[o] = s;
      }
    }
    return out;
  }

  _Sol copy() => _Sol([for (final s in st) List.of(s)], List.of(par));
}

/// Objectif complet (opérateurs, surcharge max, surcharge totale, lissage).
List<double> _objective(_Ctx x, _Sol s) {
  var mx = 0.0, sum = 0.0, sq = 0.0;
  for (var i = 0; i < s.st.length; i++) {
    final (a, b, c) = x.stationCost(s.st[i], s.par[i]);
    mx = math.max(mx, a);
    sum += b;
    sq += c;
  }
  return [s.operators.toDouble(), mx, sum, sq];
}

int _cmpObj(List<double> a, List<double> b) {
  for (var i = 0; i < a.length; i++) {
    final tolI = i == 0 ? 0.5 : 1e-7 * math.max(1.0, a[i].abs());
    if (a[i] < b[i] - tolI) return -1;
    if (a[i] > b[i] + tolI) return 1;
  }
  return 0;
}

int _cmpKey(List<double> a, List<double> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    final c = a[i].compareTo(b[i]);
    if (c != 0) return c;
  }
  return 0;
}

/// Poids positionnels (temps + poids des successeurs immédiats, comme RPW).
List<double> _positional(_Ctx x, List<double> t) {
  final out = List<double>.filled(x.n, 0);
  for (final i in x.topo.reversed) {
    var s = t[i];
    for (final j in x.succs[i]) {
      s += out[j];
    }
    out[i] = s;
  }
  return out;
}

List<double> _allSuccessors(_Ctx x) {
  final out = List<double>.filled(x.n, 0);
  for (final i in x.topo.reversed) {
    final seen = <int>{};
    void walk(int k) {
      for (final j in x.succs[k]) {
        if (seen.add(j)) walk(j);
      }
    }

    walk(i);
    out[i] = seen.length.toDouble();
  }
  return out;
}

/// Construction gloutonne poste par poste avec la priorité [prio].
_Sol _construct(_Ctx x, List<double> Function(int) prio) {
  final assigned = List<bool>.filled(x.n, false);
  var done = 0;
  final st = <List<int>>[];
  final par = <int>[];
  var cur = <int>[];
  while (done < x.n) {
    final avail = [
      for (var i = 0; i < x.n; i++)
        if (!assigned[i] && x.preds[i].every((pr) => assigned[pr])) i,
    ];
    final cand = [for (final o in avail) if (x.admissible([...cur, o])) o];
    if (cand.isEmpty) {
      if (cur.isNotEmpty) {
        st.add(cur);
        par.add(1);
        cur = [];
        continue;
      }
      // opération trop longue : poste seul, dédoublé
      var best = avail.first;
      for (final o in avail.skip(1)) {
        if (_cmpKey(prio(o), prio(best)) > 0) best = o;
      }
      st.add([best]);
      par.add(x.replicas(best));
      assigned[best] = true;
      done++;
      continue;
    }
    final types = {for (final o in cur) if (x.machine[o].isNotEmpty) x.machine[o]};
    final secs = {for (final o in cur) if (x.section[o].isNotEmpty) x.section[o]};
    List<double> key(int o) => [
          if (cur.isNotEmpty) (x.machine[o].isEmpty || types.contains(x.machine[o])) ? 1.0 : 0.0,
          if (cur.isNotEmpty) (secs.isNotEmpty && secs.contains(x.section[o])) ? 1.0 : 0.0,
          ...prio(o),
        ];
    var best = cand.first;
    var bk = key(best);
    for (final o in cand.skip(1)) {
      final k = key(o);
      if (_cmpKey(k, bk) > 0) {
        best = o;
        bk = k;
      }
    }
    cur.add(best);
    assigned[best] = true;
    done++;
  }
  if (cur.isNotEmpty) {
    st.add(cur);
    par.add(1);
  }
  return _Sol(st, par);
}

/// Fenêtre de postes admissible pour l'opération [o] (précédences).
(int, int) _window(_Ctx x, List<int> where, int o, int nSt) {
  var lo = 0, hi = nSt - 1;
  for (final pr in x.preds[o]) {
    lo = math.max(lo, where[pr]);
  }
  for (final s in x.succs[o]) {
    hi = math.min(hi, where[s]);
  }
  return (lo, hi);
}

/// Essaie de vider un poste dans les autres (ordre topologique vers l'amont, puis
/// ordre inverse vers l'aval). Vrai si un poste a été supprimé.
bool _eliminateOne(_Ctx x, _Sol s) {
  for (var j = s.st.length - 1; j >= 0; j--) {
    if (s.par[j] > 1) continue;
    for (final forward in [true, false]) {
      final trial = s.copy();
      final where = trial.where(x.n);
      final pos = {for (var k = 0; k < x.topo.length; k++) x.topo[k]: k};
      final ops = List.of(trial.st[j])..sort((a, b) => forward ? pos[a]!.compareTo(pos[b]!) : pos[b]!.compareTo(pos[a]!));
      var ok = true;
      for (final o in ops) {
        final (lo, hi) = _window(x, where, o, trial.st.length);
        int? best;
        var bestLoad = double.infinity;
        for (var b = lo; b <= hi; b++) {
          if (b == j || trial.par[b] > 1) continue;
          final next = [...trial.st[b], o];
          if (!x.admissible(next)) continue;
          final l = x.loads(next, 1)[0];
          if (l < bestLoad - 1e-12) {
            bestLoad = l;
            best = b;
          }
        }
        if (best == null) {
          ok = false;
          break;
        }
        trial.st[j].remove(o);
        trial.st[best].add(o);
        where[o] = best;
      }
      if (ok) {
        trial.st.removeAt(j);
        trial.par.removeAt(j);
        s.st
          ..clear()
          ..addAll(trial.st);
        s.par
          ..clear()
          ..addAll(trial.par);
        return true;
      }
    }
  }
  return false;
}

/// Un déplacement ou un échange améliorant (premier trouvé). Vrai si appliqué.
bool _improveOnce(_Ctx x, _Sol s) {
  final where = s.where(x.n);
  final nSt = s.st.length;
  final cost = [for (var i = 0; i < nSt; i++) x.stationCost(s.st[i], s.par[i])];
  int cmp3((double, double, double) a, (double, double, double) b) =>
      _cmpObj([0, a.$1, a.$2, a.$3], [0, b.$1, b.$2, b.$3]);
  (double, double, double) combine((double, double, double) a, (double, double, double) b) =>
      (math.max(a.$1, b.$1), a.$2 + b.$2, a.$3 + b.$3);
  // la surcharge max est globale : on compare la paire modifiée avec le max des autres
  double maxOthers(int a, int b) {
    var m = 0.0;
    for (var i = 0; i < nSt; i++) {
      if (i != a && i != b) m = math.max(m, cost[i].$1);
    }
    return m;
  }

  bool better(int a, int b, (double, double, double) na, (double, double, double) nb) {
    final mo = maxOthers(a, b);
    final before = combine(cost[a], cost[b]);
    final after = combine(na, nb);
    return cmp3((math.max(mo, after.$1), after.$2, after.$3), (math.max(mo, before.$1), before.$2, before.$3)) < 0;
  }

  bool feasible(List<int> ops, int par) => par > 1 ? false : x.admissible(ops);

  // déplacements
  for (final o in x.topo) {
    final a = where[o];
    if (s.par[a] > 1 || s.st[a].length == 1) continue;
    final (lo, hi) = _window(x, where, o, nSt);
    for (var b = lo; b <= hi; b++) {
      if (b == a || s.par[b] > 1) continue;
      final na = [...s.st[a]]..remove(o);
      final nb = [...s.st[b], o];
      if (!feasible(nb, s.par[b])) continue;
      if (better(a, b, x.stationCost(na, 1), x.stationCost(nb, 1))) {
        s.st[a] = na;
        s.st[b] = nb;
        return true;
      }
    }
  }
  // échanges
  for (var i1 = 0; i1 < x.topo.length; i1++) {
    final o1 = x.topo[i1];
    final a = where[o1];
    if (s.par[a] > 1) continue;
    for (var i2 = i1 + 1; i2 < x.topo.length; i2++) {
      final o2 = x.topo[i2];
      final b = where[o2];
      if (b == a || s.par[b] > 1) continue;
      where[o1] = b;
      where[o2] = a;
      var ok = true;
      for (final o in [o1, o2]) {
        final (lo, hi) = _window(x, where, o, nSt);
        if (where[o] < lo || where[o] > hi) ok = false;
      }
      where[o1] = a;
      where[o2] = b;
      if (!ok) continue;
      final na = [...s.st[a]]..remove(o1);
      na.add(o2);
      final nb = [...s.st[b]]..remove(o2);
      nb.add(o1);
      if (!x.admissible(na) || !x.admissible(nb)) continue;
      if (better(a, b, x.stationCost(na, 1), x.stationCost(nb, 1))) {
        s.st[a] = na;
        s.st[b] = nb;
        return true;
      }
    }
  }
  return false;
}

void _localSearch(_Ctx x, _Sol s, {int maxIterations = 2000}) {
  var it = 0;
  for (var round = 0; round < 50; round++) {
    var changed = false;
    while (_eliminateOne(x, s)) {
      changed = true;
    }
    while (it < maxIterations && _improveOnce(x, s)) {
      it++;
      changed = true;
    }
    if (!changed) break;
  }
}

/// Règles de priorité des départs multiples.
const variantPriorityRules = ['rpw_weighted', 'rpw_max', 'time_weighted', 'successors', 'time_max'];

/// MMALBP-1 « Par variante » : renvoie le résultat au format `ResultOut` (solveur
/// `RPW-VAR`) ; la règle retenue est indiquée dans les avertissements.
BalanceResult solveVariantAware(Problem weighted, Map<String, double> shares, {double tolerance = 1.0}) {
  final sw = Stopwatch()..start();
  final c = weighted.targetCycleTime;
  final tol = tolerance > 0 ? tolerance : 1.0;
  final ex = _expand(weighted, shares, c, tol);
  final x = _Ctx(ex.$1, shares, c, tol);
  final tmax = [for (var i = 0; i < x.n; i++) x.tv[i].isEmpty ? x.w[i] : x.tv[i].reduce(math.max)];
  final rpwW = _positional(x, x.w);
  final rpwM = _positional(x, tmax);
  final nsucc = _allSuccessors(x);
  final rules = <String, List<double> Function(int)>{
    'rpw_weighted': (o) => [rpwW[o]],
    'rpw_max': (o) => [rpwM[o], rpwW[o]],
    'time_weighted': (o) => [x.w[o], rpwW[o]],
    'successors': (o) => [nsucc[o], rpwW[o]],
    'time_max': (o) => [tmax[o], rpwW[o]],
  };
  _Sol? best;
  List<double>? bestObj;
  var bestRule = '';
  for (final name in variantPriorityRules) {
    final s = _construct(x, rules[name]!);
    _localSearch(x, s);
    final obj = _objective(x, s);
    if (best == null || _cmpObj(obj, bestObj!) < 0) {
      best = s;
      bestObj = obj;
      bestRule = name;
    }
  }
  final s = best!;
  final details = <StationDetail>[];
  final pos = {for (var k = 0; k < x.topo.length; k++) x.topo[k]: k};
  for (var i = 0; i < s.st.length; i++) {
    final ops = List.of(s.st[i])..sort((a, b) => pos[a]!.compareTo(pos[b]!));
    final t = x.loads(ops, s.par[i])[0];
    details.add(StationDetail(
      station: i + 1,
      totalTime: pyRound(t, 3),
      loadPct: c > 0 ? pyRound(t / c * 100, 1) : 0,
      operations: [for (final o in ops) x.p.operations[o].id],
      workers: [],
      workstation: '',
      parallel: s.par[i],
    ));
  }
  final (_, splitMsgs) = collapseDetails(details, ex.$2, {for (final o in x.p.operations) o.id: o.duration});
  sw.stop();
  return balanceFromStations(
    weighted,
    details,
    solver: 'RPW-VAR',
    warnings: [
      'Équilibrage par variante (heuristique) - non garanti optimal ; tolérance ${pyFixed(tol * 100, 0)} % ; règle $bestRule',
      ...splitMsgs,
    ],
    seconds: sw.elapsedMicroseconds / 1e6,
  );
}

/// Mode « share » : une opération qui ne tient pas dans la cadence (pondérée ou par
/// variante) est découpée en parts proportionnelles : ⌊r⌋ parts pleines + un reliquat,
/// r = max(t̄ / c, maxᵥ tᵥ / (tolérance × c)). Les parts ont les précédents de
/// l'opération. Mode « parallel » : pas de découpage (poste dédoublé).
(Problem, Map<String, String>) _expand(Problem p, Map<String, double> shares, double c, double tol) {
  final origin = {for (final o in p.operations) o.id: o.id};
  if (p.splitMode.toLowerCase() != 'share' || c <= 0) return (p, origin);
  final cap = c * tol;
  double ratio(Operation o) {
    var r = o.duration / c;
    for (final v in shares.keys) {
      r = math.max(r, o.timeFor(v) / cap);
    }
    return r;
  }

  if (!p.operations.any((o) => ratio(o) > 1 + _eps)) return (p, origin);
  final partsOf = <String, List<(String, double)>>{};
  for (final o in p.operations) {
    final r = ratio(o);
    if (r <= 1 + _eps) {
      partsOf[o.id] = [(o.id, 1.0)];
      continue;
    }
    final k = (r + _eps).floor();
    final fr = <double>[for (var i = 0; i < k; i++) 1 / r];
    final rest = 1 - k / r;
    if (rest * o.duration > 1e-3) fr.add(rest);
    partsOf[o.id] = [for (var i = 0; i < fr.length; i++) ('${o.id}$partSep${i + 1}', fr[i])];
    for (final (pid, _) in partsOf[o.id]!) {
      origin[pid] = o.id;
    }
  }
  final ops = <Operation>[];
  for (final o in p.operations) {
    final preds = [for (final pr in o.predecessors) ...[for (final (id, _) in partsOf[pr] ?? [(pr, 1.0)]) id]];
    for (final (pid, f) in partsOf[o.id]!) {
      ops.add(Operation(
        id: pid,
        name: o.name,
        duration: o.duration * f,
        predecessors: preds,
        machineType: o.machineType,
        requiredSkills: List.of(o.requiredSkills),
        section: o.section,
        optional: o.optional,
        taskType: o.taskType,
        variantTimes: {for (final v in shares.keys) v: o.timeFor(v) * f},
      ));
    }
  }
  return (p.shallowCopy(operations: ops), origin);
}
