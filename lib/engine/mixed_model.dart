/// Équilibrage multi-variantes (mixed-model, MMALBP) et séquencement.
///
/// - Graphe de précédences commun à toutes les variantes (celui de la gamme) et temps
///   moyens pondérés par la demande : t̄ᵢ = Σᵥ qᵥ·tᵢᵥ / Σᵥ qᵥ.
/// - MMALBP-1 (nombre de postes minimal pour une cadence) : RPW existant sur les temps
///   pondérés ([solveMixedModel]) ; MMALBP-2 (cadence minimale pour N postes) par
///   dichotomie ([minCycleForStations]).
/// - Contrôle par variante (« vertical ») : charge de chaque variante sur chaque poste,
///   surcharges au-delà de la cadence (renfort ou débordement nécessaires), lissage.
/// - Séquencement ([sequenceGoalChasing]) : poursuite d'objectif (Goal Chasing, Toyota)
///   sur les charges de poste, et simulation simple du débordement ([simulateSequence])
///   comparée à l'ordre par lots.
///
/// Dart pur et déterministe (aucun aléa, égalités tranchées par l'ordre des variantes).
library;

import 'dart:math' as math;

import 'models.dart';
import 'pyfmt.dart';
import 'rpw.dart';
import 'variant_balance.dart';

/// Vrai si la gamme décrit plusieurs variantes.
bool isMixedModel(Problem p) => p.variants.isNotEmpty;

/// Parts de la demande par variante (somme = 1). Demandes nulles ou négatives = 0 ;
/// si toutes sont nulles, parts égales.
Map<String, double> variantShares(Problem p) {
  final vs = p.variants;
  if (vs.isEmpty) return const {};
  var total = 0.0;
  for (final v in vs) {
    total += math.max(0.0, v.demand);
  }
  return {
    for (final v in vs) v.id: total > 0 ? math.max(0.0, v.demand) / total : 1 / vs.length,
  };
}

/// Temps moyen pondéré d'une opération (= durée si gamme mono-modèle).
double weightedTime(Operation o, Map<String, double> shares) {
  if (shares.isEmpty) return o.duration;
  var s = 0.0;
  for (final e in shares.entries) {
    s += e.value * o.timeFor(e.key);
  }
  return s;
}

/// Recopie les temps pondérés dans `duration` (ce que voient RPW, l'API et les écrans
/// mono-modèle). Sans effet sur une gamme mono-modèle.
void syncWeightedDurations(Problem p) {
  if (!isMixedModel(p)) return;
  final sh = variantShares(p);
  for (final o in p.operations) {
    o.duration = pyRound(weightedTime(o, sh), 4);
  }
}

/// Copie du problème dont les durées sont les temps pondérés.
Problem weightedProblem(Problem p) {
  final q = p.deepCopy();
  syncWeightedDurations(q);
  return q;
}

/// Contenu de travail d'une variante (somme de ses temps).
double variantWorkContent(Problem p, String variantId) =>
    p.operations.fold(0.0, (s, o) => s + o.timeFor(variantId));

/// Surcharge d'une variante sur un poste.
class VariantOverload {
  final int station;
  final String variant;
  final double load;
  final double excess; // load − cadence
  const VariantOverload(this.station, this.variant, this.load, this.excess);

  @override
  String toString() => 'P$station/$variant +${pyFixed(excess, 3)}';
}

/// Analyse multi-variantes d'un équilibrage.
class MixedModelAnalysis {
  final double cycle;
  final List<String> variantIds;
  final Map<String, double> shares;

  /// Numéros de poste, dans l'ordre de [loads].
  final List<int> stations;

  /// Charge par poste et par variante : `loads[i][variant]` (temps par opérateur).
  final List<Map<String, double>> loads;

  /// Charge pondérée par poste.
  final List<double> weightedLoads;
  final Map<String, double> workContent;
  final double weightedContent;

  /// Rendement pondéré = contenu pondéré / (opérateurs × cadence), en %.
  final double weightedEfficiency;

  /// Rendement par variante = contenu de la variante / (opérateurs × cadence), en %.
  final Map<String, double> variantEfficiency;

  /// Plus forte surcharge et plus forte attente (cadence − charge) par variante.
  final Map<String, double> maxOverload;
  final Map<String, double> maxIdle;

  /// Indice de lissage par variante : √Σ (max charge − charge)².
  final Map<String, double> smoothness;

  /// Écart « horizontal » moyen : Σ postes Σ variantes qᵥ·|chargeᵥ − charge pondérée| / N.
  final double horizontalDeviation;

  /// Postes où une variante dépasse cadence × tolérance (renfort ou débordement).
  final List<VariantOverload> overloads;
  final int operators;

  const MixedModelAnalysis({
    required this.cycle,
    required this.variantIds,
    required this.shares,
    required this.stations,
    required this.loads,
    required this.weightedLoads,
    required this.workContent,
    required this.weightedContent,
    required this.weightedEfficiency,
    required this.variantEfficiency,
    required this.maxOverload,
    required this.maxIdle,
    required this.smoothness,
    required this.horizontalDeviation,
    required this.overloads,
    required this.operators,
  });

  Set<int> get overloadedStations => {for (final o in overloads) o.station};
}

/// Charge de chaque variante sur chaque poste d'un équilibrage [b] (RPW local ou CP-SAT
/// serveur) : parts d'opérations partagées au prorata, postes dédoublés divisés, temps de
/// changement de machine reportés sur toutes les variantes.
MixedModelAnalysis analyzeMixedModel(Problem p, BalanceResult b, {double tolerance = 1.0}) {
  final sh = variantShares(p);
  final ids = [for (final v in p.variants) v.id];
  final c = b.targetCycleTime > 0 ? b.targetCycleTime : p.targetCycleTime;
  final ops = {for (final o in p.operations) o.id: o};
  final wt = {for (final o in p.operations) o.id: weightedTime(o, sh)};
  final stations = <int>[];
  final loads = <Map<String, double>>[];
  final wl = <double>[];
  var operators = 0;
  for (final sd in b.stationDetails) {
    final par = math.max(1, sd.parallel);
    operators += par;
    final m = {for (final v in ids) v: 0.0};
    var w = 0.0;
    for (final oid in sd.operations) {
      final o = ops[oid];
      if (o == null) continue;
      final full = wt[oid]!;
      final part = sd.shares?[oid];
      final frac = part == null ? 1.0 : (full > 0 ? (part / full).clamp(0.0, 1.0) : 0.0);
      w += full * frac;
      for (final v in ids) {
        m[v] = m[v]! + o.timeFor(v) * frac;
      }
    }
    // temps hors opérations (changement de machine) : identique pour toutes les variantes
    // (écarts d'arrondi de totalTime à 3 décimales ignorés)
    final rest = sd.totalTime * par - w;
    final overhead = rest > 1e-3 ? rest : 0.0;
    stations.add(sd.station);
    loads.add({for (final v in ids) v: (m[v]! + overhead) / par});
    wl.add((w + overhead) / par);
  }
  final content = {for (final v in ids) v: variantWorkContent(p, v)};
  final wc = p.operations.fold(0.0, (s, o) => s + wt[o.id]!);
  final cap = operators * c;
  final maxOver = <String, double>{};
  final maxIdle = <String, double>{};
  final smooth = <String, double>{};
  final overloads = <VariantOverload>[];
  for (final v in ids) {
    var mo = 0.0, mi = 0.0, peak = 0.0;
    for (var i = 0; i < loads.length; i++) {
      final l = loads[i][v]!;
      mo = math.max(mo, l - c);
      mi = math.max(mi, c - l);
      peak = math.max(peak, l);
      if (l > c * tolerance + 1e-9) overloads.add(VariantOverload(stations[i], v, pyRound(l, 4), pyRound(l - c, 4)));
    }
    var ss = 0.0;
    for (final m in loads) {
      ss += math.pow(peak - m[v]!, 2);
    }
    maxOver[v] = pyRound(math.max(0.0, mo), 4);
    maxIdle[v] = pyRound(math.max(0.0, mi), 4);
    smooth[v] = pyRound(math.sqrt(ss), 4);
  }
  overloads.sort((a, b) => a.station != b.station ? a.station.compareTo(b.station) : ids.indexOf(a.variant).compareTo(ids.indexOf(b.variant)));
  var dev = 0.0;
  for (var i = 0; i < loads.length; i++) {
    for (final v in ids) {
      dev += sh[v]! * (loads[i][v]! - wl[i]).abs();
    }
  }
  return MixedModelAnalysis(
    cycle: c,
    variantIds: ids,
    shares: sh,
    stations: stations,
    loads: loads,
    weightedLoads: wl,
    workContent: content,
    weightedContent: wc,
    weightedEfficiency: cap > 0 ? pyRound(wc / cap * 100, 2) : 0,
    variantEfficiency: {for (final v in ids) v: cap > 0 ? pyRound(content[v]! / cap * 100, 2) : 0},
    maxOverload: maxOver,
    maxIdle: maxIdle,
    smoothness: smooth,
    horizontalDeviation: loads.isEmpty ? 0 : pyRound(dev / loads.length, 4),
    overloads: overloads,
    operators: operators,
  );
}

/// Résultat MMALBP : équilibrage sur temps pondérés + contrôle par variante.
class MixedModelResult {
  final BalanceResult balance;
  final MixedModelAnalysis analysis;
  const MixedModelResult(this.balance, this.analysis);
}

/// Modes d'équilibrage multi-variantes.
const mixedModeAverage = 'average';
const mixedModeVariant = 'variant';

/// MMALBP-1 à la cadence [cycle] (par défaut celle de la gamme), puis contrôle de chaque
/// variante (surcharge au-delà de cadence × [tolerance]).
///
/// - [mode] `average` (« Moyenne ») : RPW sur les temps pondérés, contrôle a posteriori.
/// - [mode] `variant` (« Par variante ») : chaque variante tient dans cadence × tolérance
///   sur chaque poste ([solveVariantAware]).
///
/// Par défaut, mode et tolérance de la gamme. Gamme mono-modèle : RPW, quel que soit le mode.
MixedModelResult solveMixedModel(Problem p, {double? cycle, double? tolerance, String? mode}) {
  final q = weightedProblem(p);
  if (cycle != null) q.targetCycleTime = cycle;
  final tol = tolerance ?? p.variantTolerance;
  final m = mode ?? p.mixedModelMode;
  final b = (m == mixedModeVariant && isMixedModel(q)) ? solveVariantAware(q, variantShares(q), tolerance: tol) : solveRpw(q);
  return MixedModelResult(b, analyzeMixedModel(q, b, tolerance: tol));
}

/// Calcul « équilibrage » d'une gamme selon son mode (utilisé par le calcul local).
BalanceResult solveForMode(Problem p, {int? maxStations}) {
  if (isMixedModel(p) && p.mixedModelMode == mixedModeVariant) return solveMixedModel(p).balance;
  return solveRpw(p, maxStations: maxStations);
}

/// MMALBP-2 simple : plus petite cadence pour laquelle RPW pondéré tient en [stations]
/// postes (dichotomie, précision relative [precision]). `null` si impossible.
({double cycle, MixedModelResult result})? minCycleForStations(Problem p, int stations,
    {double precision = 1e-3, String? mode, double? tolerance}) {
  if (stations <= 0 || p.operations.isEmpty) return null;
  final q = weightedProblem(p);
  final total = q.totalSam;
  MixedModelResult? tryC(double c) {
    final r = solveMixedModel(q, cycle: c, mode: mode, tolerance: tolerance);
    return r.balance.success && r.balance.stationsUsed <= stations ? r : null;
  }

  var lo = math.max(total / stations, 1e-6);
  var hi = math.max(total, lo) * 1.01;
  var best = tryC(hi);
  if (best == null) return null;
  var bestC = hi;
  final r0 = tryC(lo);
  if (r0 != null) return (cycle: pyRound(lo, 4), result: r0);
  final eps = math.max(1e-6, precision * lo);
  while (hi - lo > eps) {
    final mid = (lo + hi) / 2;
    final r = tryC(mid);
    if (r != null) {
      hi = mid;
      best = r;
      bestC = mid;
    } else {
      lo = mid;
    }
  }
  return (cycle: pyRound(bestC, 4), result: best!);
}

// ---------------------------------------------------------------------------
// Séquencement
// ---------------------------------------------------------------------------

int _gcd(int a, int b) => b == 0 ? a.abs() : _gcd(b, a % b);

/// Demande de la période en entiers : quantités arrondies (une part en % donne ses
/// points de pourcentage).
Map<String, int> periodDemand(Problem p) => {for (final v in p.variants) v.id: math.max(0, v.demand.round())};

/// Plus petit lot répétable (« minimum part set ») : demande divisée par son PGCD.
Map<String, int> minimumPartSet(Map<String, int> demand) {
  var g = 0;
  for (final d in demand.values) {
    if (d > 0) g = _gcd(g, d);
  }
  if (g <= 1) return Map.of(demand);
  return {for (final e in demand.entries) e.key: e.value ~/ g};
}

/// Ordre par lots (toutes les unités de la 1ʳᵉ variante, puis la 2ᵉ…).
List<String> batchSequence(Map<String, int> demand) => [
      for (final e in demand.entries)
        for (var i = 0; i < e.value; i++) e.key,
    ];

/// Poursuite d'objectif (Goal Chasing) : à chaque rang k, choisit la variante qui
/// minimise Σ postes (charge cumulée + chargeᵥ − k × charge moyenne)². Calcul sur le plus
/// petit lot répétable, répété pour couvrir [demand]. Égalité : plus grand reste à
/// produire, puis ordre des variantes. Sans [analysis], lissage des quantités seules
/// (taux de production).
List<String> sequenceGoalChasing(Map<String, int> demand, {MixedModelAnalysis? analysis}) {
  final mps = minimumPartSet(demand);
  final ids = [for (final e in mps.entries) if (e.value > 0) e.key];
  final n = mps.values.fold(0, (s, d) => s + d);
  if (n == 0) return const [];
  var reps = 0;
  for (final e in demand.entries) {
    if ((mps[e.key] ?? 0) > 0) {
      reps = e.value ~/ mps[e.key]!;
      break;
    }
  }
  // charges : une « dimension » par poste ; sans analyse, une dimension par variante
  final List<Map<String, double>> dims;
  if (analysis != null && analysis.loads.isNotEmpty) {
    dims = [
      for (final m in analysis.loads) {for (final v in ids) v: m[v] ?? 0.0},
    ];
  } else {
    dims = [
      for (final d in ids) {for (final v in ids) v: v == d ? 1.0 : 0.0},
    ];
  }
  final avg = [
    for (final m in dims) ids.fold(0.0, (s, v) => s + m[v]! * mps[v]!) / n,
  ];
  final cum = List<double>.filled(dims.length, 0);
  final left = Map.of(mps);
  final seq = <String>[];
  for (var k = 1; k <= n; k++) {
    String? best;
    var bestCost = double.infinity;
    for (final v in ids) {
      if (left[v]! <= 0) continue;
      var cost = 0.0;
      for (var s = 0; s < dims.length; s++) {
        final d = cum[s] + dims[s][v]! - k * avg[s];
        cost += d * d;
      }
      final better = cost < bestCost - 1e-12 ||
          ((cost - bestCost).abs() <= 1e-12 && best != null && left[v]! > left[best]!);
      if (best == null || better) {
        best = v;
        bestCost = cost;
      }
    }
    seq.add(best!);
    left[best] = left[best]! - 1;
    for (var s = 0; s < dims.length; s++) {
      cum[s] += dims[s][best]!;
    }
  }
  return [for (var r = 0; r < math.max(1, reps); r++) ...seq];
}

/// Résultat de la simulation d'une séquence sur une ligne cadencée.
class SequenceSimulation {
  final List<String> sequence;

  /// Travail non fait dans la fenêtre (renfort nécessaire) par poste.
  final List<double> utilityWork;

  /// Retard en fin d'unité par poste et par rang (temps qui déborde sur l'unité suivante).
  final List<List<double>> drift;

  /// Surcharge cumulée par poste et par rang (Σ des dépassements de cadence).
  final List<List<double>> cumulativeOverload;
  final double totalUtilityWork;
  final double maxDrift;
  final int unitsWithUtility;

  const SequenceSimulation({
    required this.sequence,
    required this.utilityWork,
    required this.drift,
    required this.cumulativeOverload,
    required this.totalUtilityWork,
    required this.maxDrift,
    required this.unitsWithUtility,
  });
}

/// Ligne cadencée simplifiée : chaque poste reçoit une unité par cadence c ; l'opérateur
/// commence l'unité i quand il a fini la précédente (au plus tôt au début de la cadence)
/// et peut déborder jusqu'à c × (1 + [driftAllowance]) (poste mobile) ; au-delà, le
/// reste est fait par un renfort. La séquence est jouée [cycles] fois à partir d'une
/// ligne au repos.
SequenceSimulation simulateSequence(MixedModelAnalysis a, List<String> sequence,
    {double driftAllowance = 0.10, int cycles = 1}) {
  final c = a.cycle;
  final window = c * (1 + driftAllowance);
  final nSt = a.loads.length;
  final util = List<double>.filled(nSt, 0);
  final drift = <List<double>>[];
  final cumOver = <List<double>>[];
  final full = [for (var r = 0; r < math.max(1, cycles); r++) ...sequence];
  var total = 0.0, maxDrift = 0.0;
  final unitsUtil = <int>{};
  for (var s = 0; s < nSt; s++) {
    var start = 0.0;
    var cum = 0.0;
    final d = <double>[];
    final co = <double>[];
    for (var i = 0; i < full.length; i++) {
      final t = a.loads[s][full[i]] ?? 0.0;
      var finish = start + t;
      if (finish > window + 1e-9) {
        final u = finish - window;
        util[s] += u;
        total += u;
        unitsUtil.add(i);
        finish = window;
      }
      cum += math.max(0.0, t - c);
      final late = math.max(0.0, finish - c);
      maxDrift = math.max(maxDrift, late);
      d.add(pyRound(late, 4));
      co.add(pyRound(cum, 4));
      start = late;
    }
    drift.add(d);
    cumOver.add(co);
  }
  return SequenceSimulation(
    sequence: full,
    utilityWork: [for (final u in util) pyRound(u, 4)],
    drift: drift,
    cumulativeOverload: cumOver,
    totalUtilityWork: pyRound(total, 4),
    maxDrift: pyRound(maxDrift, 4),
    unitsWithUtility: unitsUtil.length,
  );
}

/// Séquence lissée et ordre par lots, simulés sur la même ligne.
class SequencingComparison {
  final Map<String, int> demand;
  final SequenceSimulation leveled;
  final SequenceSimulation batch;
  const SequencingComparison(this.demand, this.leveled, this.batch);
}

SequencingComparison compareSequencing(MixedModelAnalysis a, Map<String, int> demand, {double driftAllowance = 0.10}) {
  final seq = sequenceGoalChasing(demand, analysis: a);
  return SequencingComparison(
    demand,
    simulateSequence(a, seq, driftAllowance: driftAllowance),
    simulateSequence(a, batchSequence(demand), driftAllowance: driftAllowance),
  );
}
