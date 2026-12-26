/// Résultats propres aux algorithmes du catalogue serveur (lot P2-c) : algorithme,
/// statut et temps de calcul ; ordre aller / retour d'une ligne en U ; positions et
/// côtés d'une ligne bilatérale.
library;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../data/algorithms.dart';
import '../../engine/engine.dart';
import '../../packs/vocabulary.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

/// Algorithme utilisé, statut (OPTIMAL / FEASIBLE…), temps de calcul et paramètres.
class AlgorithmRunSummary extends StatelessWidget {
  const AlgorithmRunSummary({
    super.key,
    required this.label,
    required this.result,
    this.params = const {},
    this.extra = const {},
  });
  final String label;
  final BalanceResult result;
  final Map<String, dynamic> params;
  final Map<String, dynamic> extra;

  @override
  Widget build(BuildContext context) {
    final st = result.status;
    final good = st == 'OPTIMAL';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              label,
              key: const Key('algo_used'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (good ? Brand.ok : Brand.mid).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                st,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: good ? Brand.ok : Brand.mid),
              ),
            ),
            Text(
              tf(context, 'algo.status_line', {'s': statusLabels[st] ?? st, 't': fmtNum(result.solveTimeSeconds, 2)}),
              style: const TextStyle(color: Brand.muted),
            ),
            if (extra['positions'] != null)
              Text(
                tf(context, 'algo.positions', {'n': extra['positions']}),
                style: const TextStyle(color: Brand.muted),
              ),
          ],
        ),
        if (params.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            params.entries.map((e) => '${e.key} = ${e.value}').join(' · '),
            style: const TextStyle(color: Brand.muted, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

/// Ligne en U : chaque poste a une case à l'aller (haut, de gauche à droite) et une au
/// retour (bas, de droite à gauche) ; liste ordonnée en dessous.
class ULineView extends StatelessWidget {
  const ULineView({super.key, required this.order});
  final List<UStation> order;

  @override
  Widget build(BuildContext context) {
    Widget box(UStation s, List<String> ops, bool top) => Container(
      width: 120,
      margin: const EdgeInsets.all(3),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: ops.isEmpty ? const Color(0xFFF6F7F9) : (top ? Brand.mid : Brand.good).withValues(alpha: 0.10),
        border: Border.all(color: Brand.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('P${s.station}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          Text(ops.isEmpty ? '—' : ops.join(', '), style: const TextStyle(fontSize: 11.5)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t(context, 'algo.u_hint'), style: const TextStyle(color: Brand.muted, fontSize: 12.5)),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t(context, 'algo.u_out'),
                    style: const TextStyle(fontWeight: FontWeight.w600, color: Brand.mid),
                  ),
                  Row(children: [for (final s in order) box(s, s.outbound, true)]),
                  Row(children: [for (final s in order) box(s, s.inbound, false)]),
                  Text(
                    t(context, 'algo.u_back'),
                    style: const TextStyle(fontWeight: FontWeight.w600, color: Brand.good),
                  ),
                ],
              ),
              const Icon(Icons.u_turn_left, size: 36, color: Brand.muted),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          [
            for (final s in order)
              for (final o in s.outbound) o,
            '⤾',
            for (final s in order.reversed)
              for (final o in s.inbound) o,
          ].join(' → '),
          key: const Key('u_order'),
          style: const TextStyle(fontSize: 12.5),
        ),
      ],
    );
  }
}

/// Ligne bilatérale : position, côté, poste, opérations, fin et attente interne.
class TwoSidedView extends StatelessWidget {
  const TwoSidedView({super.key, required this.layout, required this.result});
  final List<SidedStation> layout;
  final BalanceResult result;

  @override
  Widget build(BuildContext context) {
    final ops = {for (final s in result.stationDetails) s.station: s.operations};
    final u = timeUnitLabel(context);
    return ScrollTable(
      columns: [
        DataColumn(label: Text(t(context, 'algo.col_position')), numeric: true),
        DataColumn(label: Text(t(context, 'algo.col_side'))),
        DataColumn(label: Text(t(context, 'result.col_station')), numeric: true),
        DataColumn(label: Text(t(context, 'operation_plural'))),
        DataColumn(label: Text('${t(context, 'algo.col_finish')} ($u)'), numeric: true),
        DataColumn(label: Text('${t(context, 'algo.col_wait')} ($u)'), numeric: true),
      ],
      rows: [
        for (final s in layout)
          DataRow(
            cells: [
              DataCell(Text('${s.position}')),
              DataCell(
                Text(
                  s.side == 'L' ? t(context, 'algo.left') : (s.side == 'R' ? t(context, 'algo.right') : s.side),
                  style: TextStyle(fontWeight: FontWeight.w600, color: s.side == 'L' ? Brand.mid : Brand.good),
                ),
              ),
              DataCell(Text('${s.station}')),
              DataCell(Text((ops[s.station] ?? const []).join(', '))),
              DataCell(Text(fmtNum(s.finishTime, 2))),
              DataCell(Text(fmtNum(s.idleInside, 2))),
            ],
          ),
      ],
    );
  }
}
