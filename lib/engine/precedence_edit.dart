/// Édition du graphe de précédences (Dart pur) : la colonne « précédents » des opérations
/// (`Operation.predecessors`) reste la seule source de vérité ; ces fonctions la lisent et la
/// modifient. La disposition automatique réutilise [FlowGraph] (niveaux par plus long chemin,
/// ordre par barycentres) pour que l'éditeur et le Process Flow montrent le même dessin.
library;

import 'flow.dart';
import 'models.dart';

/// Refus d'un lien : la raison est affichable telle quelle.
enum EdgeRefusal { self, unknown, duplicate, cycle }

class PrecedenceEdit {
  PrecedenceEdit._();

  /// Arcs valides (prédécesseur → successeur), sans doublon ni référence inconnue.
  static List<(String, String)> edges(List<Operation> ops) {
    final ids = {for (final o in ops) o.id};
    final seen = <(String, String)>{};
    final out = <(String, String)>[];
    for (final o in ops) {
      for (final p in o.predecessors) {
        if (p == o.id || !ids.contains(p)) continue;
        if (seen.add((p, o.id))) out.add((p, o.id));
      }
    }
    return out;
  }

  static Map<String, List<String>> _succ(List<Operation> ops, {(String, String)? skip}) {
    final m = {for (final o in ops) o.id: <String>[]};
    for (final e in edges(ops)) {
      if (e == skip) continue;
      m[e.$1]!.add(e.$2);
    }
    return m;
  }

  /// `to` est-il atteignable depuis `from` (chemin d'au moins un arc) ?
  static bool reachable(Map<String, List<String>> succ, String from, String to) {
    final stack = [...?succ[from]];
    final seen = <String>{};
    while (stack.isNotEmpty) {
      final x = stack.removeLast();
      if (x == to) return true;
      if (seen.add(x)) stack.addAll(succ[x] ?? const []);
    }
    return false;
  }

  /// Vérifie qu'un lien `from → to` peut être ajouté (null = accepté).
  static EdgeRefusal? check(List<Operation> ops, String from, String to) {
    if (from == to) return EdgeRefusal.self;
    final byId = {for (final o in ops) o.id: o};
    if (!byId.containsKey(from) || !byId.containsKey(to)) return EdgeRefusal.unknown;
    if (byId[to]!.predecessors.contains(from)) return EdgeRefusal.duplicate;
    // le lien ferme un cycle si `from` est déjà atteignable depuis `to`
    if (reachable(_succ(ops), to, from)) return EdgeRefusal.cycle;
    return null;
  }

  /// Chemin `to → … → from` qui serait refermé par le lien `from → to` (pour le message d'erreur).
  static List<String> cyclePath(List<Operation> ops, String from, String to) {
    final succ = _succ(ops);
    final prev = <String, String>{};
    final queue = [to];
    final seen = {to};
    while (queue.isNotEmpty) {
      final x = queue.removeAt(0);
      if (x == from) {
        final path = [from];
        var c = from;
        while (c != to) {
          c = prev[c]!;
          path.insert(0, c);
        }
        return path;
      }
      for (final s in succ[x]!) {
        if (seen.add(s)) {
          prev[s] = x;
          queue.add(s);
        }
      }
    }
    return const [];
  }

  /// Ajoute `from → to` dans les précédents de `to`. Renvoie le refus éventuel (rien n'est modifié).
  static EdgeRefusal? addEdge(List<Operation> ops, String from, String to) {
    final r = check(ops, from, to);
    if (r != null) return r;
    ops.firstWhere((o) => o.id == to).predecessors.add(from);
    return null;
  }

  static bool removeEdge(List<Operation> ops, String from, String to) {
    final o = ops.where((o) => o.id == to).firstOrNull;
    if (o == null) return false;
    final before = o.predecessors.length;
    o.predecessors.removeWhere((p) => p == from);
    return o.predecessors.length != before;
  }

  /// Supprime des opérations et toutes les références à elles (même règle que le tableau).
  static void removeOperations(List<Operation> ops, Set<String> ids) {
    ops.removeWhere((o) => ids.contains(o.id));
    for (final o in ops) {
      o.predecessors.removeWhere(ids.contains);
    }
  }

  /// Liens redondants : `u → v` est déjà impliqué par un autre chemin `u → … → v`
  /// (réduction transitive). Les supprimer ne change pas l'ordre imposé.
  static Set<(String, String)> redundantEdges(List<Operation> ops) {
    final out = <(String, String)>{};
    for (final e in edges(ops)) {
      final succ = _succ(ops, skip: e);
      if (reachable(succ, e.$1, e.$2)) out.add(e);
    }
    return out;
  }

  /// Opérations prises dans un cycle (gamme importée invalide).
  static Set<String> cycleNodes(List<Operation> ops) => FlowGraph.build(ops).cycle;

  /// Plus longue chaîne pondérée par les SAM : (opérations dans l'ordre, minutes).
  /// C'est le temps minimal de passage d'une pièce seule, même avec un nombre illimité de postes.
  static (List<String>, double) longestChain(List<Operation> ops) {
    final g = FlowGraph.build(ops);
    return (g.critical, g.criticalMinutes);
  }

  /// Disposition automatique (déterministe) : coin haut-gauche de chaque nœud.
  static Map<String, (double, double)> autoLayout(
    List<Operation> ops, {
    double colW = 232,
    double rowH = 100,
    double pad = 28,
  }) {
    final g = FlowGraph.build(ops);
    return {for (final n in g.nodes) n.id: (pad + n.level * colW, pad + n.row * rowH)};
  }
}
