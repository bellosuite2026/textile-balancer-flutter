/// Vue multi-variantes d'un équilibrage : rendement pondéré et par variante, charge de
/// chaque variante sur chaque poste (barres groupées + cadence), surcharges, séquence de
/// lancement lissée comparée à l'ordre par lots (docs/MIXED_MODEL.md).
library;

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../engine/engine.dart';
import '../../packs/vocabulary.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

const variantPalette = [
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFF8B5CF6),
  Color(0xFF22A06B),
  Color(0xFFEC4899),
  Color(0xFF06B6D4),
];

class MixedModelView extends StatelessWidget {
  const MixedModelView(
      {super.key, required this.problem, required this.result, this.analysis, this.sequencing, this.mode, this.tolerance});
  final Problem problem;
  final BalanceResult result;

  /// Analyse et séquence calculées par le serveur (algorithme `mixed_model`, `extra`) ;
  /// absentes = calcul sur l'appareil comme avant.
  final MixedModelAnalysis? analysis;
  final SequencingComparison? sequencing;

  /// Mode et tolérance réellement utilisés par le serveur (sinon ceux de la gamme).
  final String? mode;
  final double? tolerance;

  @override
  Widget build(BuildContext context) {
    final tol = tolerance ?? problem.variantTolerance;
    final a = analysis ?? analyzeMixedModel(problem, result, tolerance: tol);
    final mps = sequencing?.demand ?? minimumPartSet(periodDemand(problem));
    final cmp = sequencing ?? compareSequencing(a, mps);
    final m = mode ?? problem.mixedModelMode;
    final u = timeUnitLabel(context);
    Color col(String v) => variantPalette[a.variantIds.indexOf(v) % variantPalette.length];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
        tf(context, 'mm.mode_line', {
          'm': t(context, m == mixedModeVariant ? 'mm.mode_variant' : 'mm.mode_average'),
          't': fmtPct(tol * 100, 0),
        }) +
            (analysis != null ? ' · ${t(context, 'algo.server_mm')}' : ''),
        style: const TextStyle(color: Brand.muted, fontSize: 12.5),
      ),
      const SizedBox(height: 6),
      KpiGrid(children: [
        KpiCard(label: t(context, 'mm.weighted_eff'), value: fmtPct(a.weightedEfficiency)),
        for (final v in a.variantIds)
          KpiCard(
            label: tf(context, 'mm.variant_eff', {'v': v}),
            value: fmtPct(a.variantEfficiency[v]),
            sub: '${fmtPct(a.shares[v]! * 100, 1)} · ${fmtNum(a.workContent[v], 2)} $u',
            color: col(v),
          ),
        KpiCard(
          label: t(context, 'mm.overloaded'),
          value: '${a.overloadedStations.length}',
          color: a.overloads.isEmpty ? Brand.ok : Brand.danger,
        ),
      ]),
      const SizedBox(height: 12),
      Text(t(context, 'mm.load_chart'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(spacing: 12, children: [
        for (final v in a.variantIds)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, color: col(v)),
            const SizedBox(width: 4),
            Text(v, style: const TextStyle(fontSize: 12)),
          ]),
      ]),
      VariantLoadChart(analysis: a),
      const SizedBox(height: 8),
      if (a.overloads.isEmpty)
        Notice(t(context, 'mm.no_overload'), kind: 'ok')
      else
        for (final o in a.overloads)
          Notice(
            tf(context, 'mm.overload_line', {
              's': o.station,
              'v': o.variant,
              't': '${fmtNum(o.load, 3)} $u',
              'e': '+${fmtNum(o.excess, 3)} $u',
            }),
            kind: 'warn',
          ),
      const SizedBox(height: 12),
      Text(t(context, 'mm.sequence'), style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(
        tf(context, 'mm.sequence_hint', {'d': mps.entries.map((e) => '${e.key}:${e.value}').join(' ')}),
        style: const TextStyle(color: Brand.muted, fontSize: 12),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (final v in cmp.leveled.sequence)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(color: col(v).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
            child: Text(v, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: col(v))),
          ),
      ]),
      const SizedBox(height: 8),
      ScrollTable(columns: [
        const DataColumn(label: Text('')),
        DataColumn(label: Text(t(context, 'mm.utility')), numeric: true),
        DataColumn(label: Text(t(context, 'mm.max_drift')), numeric: true),
        DataColumn(label: Text(t(context, 'mm.units_helped')), numeric: true),
      ], rows: [
        for (final (k, s) in [('mm.leveled', cmp.leveled), ('mm.batch', cmp.batch)])
          DataRow(cells: [
            DataCell(Text(t(context, k), style: const TextStyle(fontWeight: FontWeight.w600))),
            DataCell(Text('${fmtNum(s.totalUtilityWork, 3)} $u')),
            DataCell(Text('${fmtNum(s.maxDrift, 3)} $u')),
            DataCell(Text('${s.unitsWithUtility} / ${s.sequence.length}')),
          ]),
      ]),
      if (a.overloads.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(t(context, 'mm.cum_overload'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ScrollTable(columns: [
          DataColumn(label: Text(t(context, 'result.col_station'))),
          DataColumn(label: Text(t(context, 'mm.leveled')), numeric: true),
          DataColumn(label: Text(t(context, 'mm.batch')), numeric: true),
        ], rows: [
          for (var i = 0; i < a.stations.length; i++)
            if (a.overloadedStations.contains(a.stations[i]))
              DataRow(cells: [
                DataCell(Text('${a.stations[i]}')),
                DataCell(Text('${fmtNum(cmp.leveled.utilityWork[i], 3)} $u')),
                DataCell(Text('${fmtNum(cmp.batch.utilityWork[i], 3)} $u')),
              ]),
        ]),
      ],
    ]);
  }
}

/// Barres groupées : une barre par variante pour chaque poste, ligne de cadence.
class VariantLoadChart extends StatelessWidget {
  const VariantLoadChart({super.key, required this.analysis, this.height = 240});
  final MixedModelAnalysis analysis;
  final double height;

  @override
  Widget build(BuildContext context) {
    final a = analysis;
    if (a.loads.isEmpty) return const SizedBox.shrink();
    final c = a.cycle;
    var peak = c;
    for (final m in a.loads) {
      for (final v in m.values) {
        peak = math.max(peak, v);
      }
    }
    final maxY = peak * 1.15;
    final nv = math.max(1, a.variantIds.length);
    final rodW = math.max(3.0, math.min(14.0, 420 / (a.loads.length * nv)));
    final groups = <BarChartGroupData>[
      for (var i = 0; i < a.loads.length; i++)
        BarChartGroupData(x: i, barsSpace: 1, barRods: [
          for (var k = 0; k < a.variantIds.length; k++)
            BarChartRodData(
              toY: a.loads[i][a.variantIds[k]]!,
              width: rodW,
              color: variantPalette[k % variantPalette.length],
              borderRadius: BorderRadius.circular(2),
              borderSide: a.loads[i][a.variantIds[k]]! > c + 1e-9
                  ? const BorderSide(color: Brand.danger, width: 1.5)
                  : BorderSide.none,
            ),
        ]),
    ];
    final width = math.max(360.0, a.loads.length * (nv * (rodW + 1) + 14));
    return LayoutBuilder(builder: (context, box) {
      final chart = SizedBox(
        width: math.max(box.maxWidth, width),
        height: height,
        child: BarChart(BarChartData(
          maxY: maxY,
          minY: 0,
          barGroups: groups,
          alignment: BarChartAlignment.spaceAround,
          gridData: const FlGridData(drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          extraLinesData: ExtraLinesData(horizontalLines: [
            HorizontalLine(y: c, color: Brand.danger, strokeWidth: 2, dashArray: [6, 4]),
          ]),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (v, meta) => Text(fmtNum(v, 2), style: const TextStyle(fontSize: 10, color: Brand.muted)),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i >= a.stations.length) return const SizedBox.shrink();
                  return Text('${a.stations[i]}',
                      style: TextStyle(
                          fontSize: 10,
                          color: a.overloadedStations.contains(a.stations[i]) ? Brand.danger : null,
                          fontWeight: a.overloadedStations.contains(a.stations[i]) ? FontWeight.w700 : null));
                },
              ),
            ),
          ),
        )),
      );
      return width > box.maxWidth ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: chart) : chart;
    });
  }
}
