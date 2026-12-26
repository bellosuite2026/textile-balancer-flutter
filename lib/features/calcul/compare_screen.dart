/// Comparaison de 2 à 4 algorithmes sur la même gamme et la même cadence (lot P2-c) :
/// postes, cycle réel, rendement, lissage, temps de calcul. Rien n'est enregistré.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../data/algorithms.dart';
import '../../data/api_client.dart';
import '../../engine/engine.dart';
import '../../packs/vocabulary.dart';
import '../../state/app_state.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key, required this.problem, this.initial = const ['rpw', 'u_line', 'comsoal']});
  final Problem problem;
  final List<String> initial;

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  late Set<String> _picked;
  final List<ComparisonRow> _rows = [];
  bool _busy = false;
  String? _running;

  @override
  void initState() {
    super.initState();
    _picked = widget.initial.toSet();
  }

  bool _usable(AppState s, AlgorithmInfo a) =>
      a.available && (a.isLocal || s.cloudAvailable) && !kLegacyServerAlgorithms.contains(a.name);

  Future<void> _run() async {
    final s = context.read<AppState>();
    setState(() {
      _busy = true;
      _rows.clear();
    });
    for (final name in s.algorithms.map((a) => a.name).where(_picked.contains)) {
      final label = s.algorithmLabel(name);
      setState(() => _running = label);
      final sw = Stopwatch()..start();
      try {
        final r = await s.computeAlgorithm(widget.problem, name, const {});
        sw.stop();
        // temps du solveur pour le serveur ; temps mesuré pour l'appareil
        _rows.add(
          ComparisonRow.fromResult(
            name,
            label,
            r.result,
            seconds: kLocalAlgorithms.contains(name) ? sw.elapsedMilliseconds / 1000 : null,
          ),
        );
      } on ApiException catch (e) {
        _rows.add(ComparisonRow.failed(name, label, e.message));
      } catch (e) {
        _rows.add(ComparisonRow.failed(name, label, '$e'));
      }
      if (!mounted) return;
      setState(() {});
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _running = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final algos = [
      for (final a in s.algorithms)
        if (!kLegacyServerAlgorithms.contains(a.name)) a,
    ];
    final n = _picked.where((p) => algos.any((a) => a.name == p && _usable(s, a))).length;
    final best = bestRow(_rows);
    final p = widget.problem;
    return Scaffold(
      appBar: AppBar(title: Text(t(context, 'algo.compare'))),
      body: PageScaffold(
        title: t(context, 'algo.compare'),
        subtitle: '${p.name} · ${fmtNum(p.targetCycleTime, 3)} min · ${p.operations.length} op.',
        maxWidth: 1000,
        children: [
          if (!s.cloudAvailable) Notice(t(context, 'algo.offline')),
          SectionCard(
            title: t(context, 'algo.compare_hint'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in algos)
                      FilterChip(
                        key: Key('cmp_${a.name}'),
                        label: Text(a.label),
                        selected: _picked.contains(a.name),
                        onSelected: !_usable(s, a) || _busy
                            ? null
                            : (v) => setState(() {
                                if (v && _picked.length >= 4) return;
                                v ? _picked.add(a.name) : _picked.remove(a.name);
                              }),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    key: const Key('run_compare'),
                    onPressed: _busy || n < 2 || n > 4 ? null : _run,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.compare_arrows),
                    label: Text(_busy ? '${_running ?? ''}…' : t(context, 'algo.run_compare')),
                  ),
                ),
              ],
            ),
          ),
          if (_rows.isNotEmpty) ComparisonTable(rows: _rows, best: best),
        ],
      ),
    );
  }
}

/// Tableau de comparaison (meilleure ligne en gras).
class ComparisonTable extends StatelessWidget {
  const ComparisonTable({super.key, required this.rows, this.best});
  final List<ComparisonRow> rows;
  final ComparisonRow? best;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: best == null ? t(context, 'algo.compare') : tf(context, 'algo.best', {'a': best!.label}),
    padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
    child: ScrollTable(
      columns: [
        DataColumn(label: Text(t(context, 'algo.col_algo'))),
        DataColumn(label: Text(t(context, 'algo.col_stations')), numeric: true),
        DataColumn(label: Text(t(context, 'algo.col_cycle')), numeric: true),
        DataColumn(label: Text(t(context, 'algo.col_eff')), numeric: true),
        DataColumn(label: Text(t(context, 'algo.col_smooth')), numeric: true),
        DataColumn(label: Text(t(context, 'algo.col_time')), numeric: true),
        DataColumn(label: Text(t(context, 'algo.col_status'))),
      ],
      rows: [
        for (final r in rows)
          DataRow(
            cells: [
              DataCell(
                Text(r.label, style: TextStyle(fontWeight: identical(r, best) ? FontWeight.w800 : FontWeight.w500)),
              ),
              DataCell(Text(r.ok ? '${r.stations}' : '—')),
              DataCell(Text(r.ok ? fmtNum(r.cycle, 3) : '—')),
              DataCell(Text(r.ok ? fmtPct(r.efficiency) : '—')),
              DataCell(Text(r.ok ? fmtNum(r.smoothness, 2) : '—')),
              DataCell(Text(r.seconds == null ? '—' : fmtNum(r.seconds, 2))),
              DataCell(
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    r.error.isNotEmpty ? r.error : (statusLabels[r.status] ?? r.status),
                    style: TextStyle(color: r.error.isNotEmpty ? Brand.danger : Brand.muted, fontSize: 12.5),
                  ),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}
