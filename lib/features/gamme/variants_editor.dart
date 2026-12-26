/// Onglet « Variantes » de l'éditeur de gamme (mixed-model) : variantes et demande,
/// temps de chaque opération par variante (0 = non faite), aperçu de l'équilibrage
/// sur temps pondérés avec contrôle par variante et séquence (docs/MIXED_MODEL.md).
library;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../engine/engine.dart';
import '../../packs/vocabulary.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';
import '../results/mixed_model_view.dart';

class VariantsEditor extends StatefulWidget {
  const VariantsEditor({super.key, required this.problem, required this.onChanged, this.readOnly = false, this.cycle});
  final Problem problem;
  final VoidCallback onChanged;
  final bool readOnly;

  /// Cadence saisie dans l'en-tête (non encore enregistrée).
  final double? cycle;

  @override
  State<VariantsEditor> createState() => _VariantsEditorState();
}

class _VariantsEditorState extends State<VariantsEditor> {
  MixedModelResult? _preview;

  /// Comparaison des deux modes sur l'aperçu : (postes, surcharges) Moyenne puis Par variante.
  ((int, int), (int, int))? _compare;

  void _run() {
    final tol = _p.variantTolerance;
    final avg = solveMixedModel(_p, cycle: widget.cycle, mode: mixedModeAverage, tolerance: tol);
    final per = solveMixedModel(_p, cycle: widget.cycle, mode: mixedModeVariant, tolerance: tol);
    setState(() {
      _preview = _p.mixedModelMode == mixedModeVariant ? per : avg;
      _compare = (
        (avg.balance.stationsUsed, avg.analysis.overloadedStations.length),
        (per.balance.stationsUsed, per.analysis.overloadedStations.length),
      );
    });
  }

  void _setMode({String? mode, double? tolerance}) {
    if (mode != null) _p.mixedModelMode = mode;
    if (tolerance != null) _p.variantTolerance = tolerance;
    setState(() {
      _preview = null;
      _compare = null;
    });
    widget.onChanged();
  }

  Widget _modeControls(BuildContext context) {
    final ro = widget.readOnly;
    final tol = (_p.variantTolerance - 1.1).abs() < 1e-9 ? 1.1 : 1.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(t(context, 'mm.mode'), style: const TextStyle(fontWeight: FontWeight.w600)),
        SegmentedButton<String>(
          key: const ValueKey('mm-mode'),
          segments: [
            ButtonSegment(value: mixedModeAverage, label: Text(t(context, 'mm.mode_average'))),
            ButtonSegment(value: mixedModeVariant, label: Text(t(context, 'mm.mode_variant'))),
          ],
          selected: {_p.mixedModelMode},
          onSelectionChanged: ro ? null : (s) => _setMode(mode: s.first),
        ),
        Text(t(context, 'mm.tolerance'), style: const TextStyle(fontWeight: FontWeight.w600)),
        SegmentedButton<double>(
          key: const ValueKey('mm-tolerance'),
          segments: const [
            ButtonSegment(value: 1.0, label: Text('100 %')),
            ButtonSegment(value: 1.1, label: Text('110 %')),
          ],
          selected: {tol},
          onSelectionChanged: ro ? null : (s) => _setMode(tolerance: s.first),
        ),
      ]),
      const SizedBox(height: 6),
      Text(t(context, 'mm.mode_hint'), style: const TextStyle(color: Brand.muted, fontSize: 12.5)),
      if (_compare != null) ...[
        const SizedBox(height: 6),
        Text(
          tf(context, 'mm.compare', {
            'a': _compare!.$1.$1,
            'ao': _compare!.$1.$2,
            'v': _compare!.$2.$1,
            'vo': _compare!.$2.$2,
          }),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
      const SizedBox(height: 8),
    ]);
  }

  /// Génération des champs : change quand la structure change (ajout/suppression),
  /// pour que les champs à valeur initiale soient reconstruits.
  int _gen = 0;

  Problem get _p => widget.problem;

  void _changed({bool structure = false}) {
    syncWeightedDurations(_p);
    setState(() {
      _preview = null;
      _compare = null;
      if (structure) _gen++;
    });
    widget.onChanged();
  }

  void _add() {
    final ids = {for (final v in _p.variants) v.id};
    var n = _p.variants.length + 1;
    while (ids.contains('V$n')) {
      n++;
    }
    final id = 'V$n';
    for (final o in _p.operations) {
      o.variantTimes[id] = o.duration;
    }
    _p.variants.add(ProductVariant(id: id, name: '', demand: 1));
    _changed(structure: true);
  }

  void _remove(int i) {
    final id = _p.variants[i].id;
    _p.variants.removeAt(i);
    for (final o in _p.operations) {
      o.variantTimes.remove(id);
      if (_p.variants.isEmpty) o.variantTimes.clear();
    }
    _changed(structure: true);
  }

  void _rename(int i, String raw) {
    final id = raw.trim();
    final old = _p.variants[i].id;
    if (id.isEmpty || id == old || _p.variants.any((v) => v.id == id)) return;
    _p.variants[i].id = id;
    for (final o in _p.operations) {
      final t = o.variantTimes.remove(old);
      if (t != null) o.variantTimes[id] = t;
    }
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final vs = _p.variants;
    final sh = variantShares(_p);
    final ro = widget.readOnly;
    return ListView(padding: const EdgeInsets.all(16), children: [
      SectionCard(
        title: t(context, 'mm.variants'),
        trailing: ro
            ? null
            : FilledButton.tonalIcon(onPressed: _add, icon: const Icon(Icons.add), label: Text(t(context, 'mm.add_variant'))),
        child: vs.isEmpty
            ? Text(t(context, 'mm.empty'), style: const TextStyle(color: Brand.muted))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t(context, 'mm.hint'), style: const TextStyle(color: Brand.muted, fontSize: 12.5)),
                const SizedBox(height: 8),
                for (var i = 0; i < vs.length; i++)
                  Padding(
                    key: ValueKey('variant-$_gen-$i'),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Container(width: 10, height: 28, color: variantPalette[i % variantPalette.length]),
                      SizedBox(
                        width: 100,
                        child: TextFormField(
                          initialValue: vs[i].id,
                          readOnly: ro,
                          decoration: InputDecoration(labelText: t(context, 'mm.code'), isDense: true),
                          onChanged: (s) => _rename(i, s),
                        ),
                      ),
                      SizedBox(
                        width: 220,
                        child: TextFormField(
                          initialValue: vs[i].name,
                          readOnly: ro,
                          decoration: InputDecoration(labelText: t(context, 'mm.name'), isDense: true),
                          onChanged: (s) {
                            vs[i].name = s;
                            widget.onChanged();
                          },
                        ),
                      ),
                      SizedBox(
                        width: 130,
                        child: TextFormField(
                          initialValue: fmtNum(vs[i].demand, 3),
                          readOnly: ro,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(labelText: t(context, 'mm.demand'), isDense: true),
                          onChanged: (s) {
                            final d = parseNum(s);
                            if (d != null && d >= 0) {
                              vs[i].demand = d;
                              _changed();
                            }
                          },
                        ),
                      ),
                      Text('${t(context, 'mm.share')} : ${fmtPct((sh[vs[i].id] ?? 0) * 100, 1)}'),
                      if (!ro)
                        IconButton(
                          tooltip: 'Supprimer',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _remove(i),
                        ),
                    ]),
                  ),
              ]),
      ),
      if (vs.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionCard(
          title: t(context, 'mm.times'),
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
          child: ScrollTable(
            columnSpacing: 12,
            columns: [
              DataColumn(label: Text(t(context, 'operation'))),
              for (final v in vs) DataColumn(label: Text(v.id), numeric: true),
              DataColumn(label: Text(t(context, 'mm.weighted')), numeric: true),
            ],
            rows: [
              for (final o in _p.operations)
                DataRow(cells: [
                  DataCell(ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: Text(o.name.isEmpty ? o.id : '${o.id} · ${o.name}', overflow: TextOverflow.ellipsis),
                  )),
                  for (final v in vs)
                    DataCell(SizedBox(
                      width: 72,
                      child: TextFormField(
                        key: ValueKey('vt-$_gen-${o.id}-${v.id}'),
                        initialValue: fmtNum(o.timeFor(v.id), 4),
                        readOnly: ro,
                        textAlign: TextAlign.end,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: TextStyle(fontSize: 13, color: o.timeFor(v.id) == 0 ? Brand.muted : null),
                        decoration: const InputDecoration(
                            isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8)),
                        onChanged: (s) {
                          final x = parseNum(s);
                          if (x != null && x >= 0) {
                            o.variantTimes[v.id] = x;
                            _changed();
                          }
                        },
                      ),
                    )),
                  DataCell(Text(fmtNum(o.duration, 3), style: const TextStyle(fontWeight: FontWeight.w600))),
                ]),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: t(context, 'mm.title'),
          trailing: FilledButton.icon(
            onPressed: _run,
            icon: const Icon(Icons.play_arrow),
            label: Text(t(context, 'mm.analyse')),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _modeControls(context),
            if (_preview != null)
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (!_preview!.balance.success && _preview!.balance.errorMessage.isNotEmpty)
                    Notice(_preview!.balance.errorMessage, kind: 'warn'),
                  Text(
                    '${_preview!.balance.stationsUsed} ${tPlural(context, 'station')} · '
                    '${t(context, 'result.line_efficiency')} ${fmtPct(_preview!.balance.efficiency)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  MixedModelView(problem: weightedProblem(_p), result: _preview!.balance),
                ]),
          ]),
        ),
      ],
    ]);
  }
}
