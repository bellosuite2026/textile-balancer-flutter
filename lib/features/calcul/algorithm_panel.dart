/// Choix de l'algorithme (lot P2-c) : description fr/ar/en, secteurs, paramètres générés
/// depuis le schéma du serveur, et côté des opérations pour la ligne bilatérale.
library;

import 'package:flutter/material.dart';

import '../../data/algorithms.dart';
import '../../engine/engine.dart';
import '../../packs/vocabulary.dart';
import '../../ui/theme.dart';
import '../gamme/editors.dart' show SideDropdown;

String _lang(BuildContext context) => PackScope.of(context).language;

/// Description, problème, méthode et secteurs d'un algorithme.
class AlgorithmDetails extends StatelessWidget {
  const AlgorithmDetails({super.key, required this.info});
  final AlgorithmInfo info;

  @override
  Widget build(BuildContext context) {
    final lang = _lang(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(info.describe(lang), key: const Key('algo_description'), style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (info.problemType.isNotEmpty) _tag(info.problemType, Brand.mid),
            if (info.method.isNotEmpty) _tag(info.method, Brand.muted),
            for (final s in info.sectors) _tag(sectorLabel(s, lang), Brand.good),
            _tag(
              info.isLocal ? t(context, 'algo.on_device') : t(context, 'algo.on_server'),
              info.isLocal ? Brand.ok : Brand.warn,
            ),
          ],
        ),
      ],
    );
  }

  Widget _tag(String text, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(10)),
    child: Text(
      text,
      style: TextStyle(fontSize: 11.5, color: c, fontWeight: FontWeight.w600),
    ),
  );
}

/// Formulaire des paramètres d'un algorithme, généré depuis son schéma (entier, réel,
/// choix, case à cocher). Les valeurs restent du texte jusqu'à `coerceParams`.
class AlgorithmParamsForm extends StatefulWidget {
  const AlgorithmParamsForm({super.key, required this.info, required this.values, required this.onChanged});
  final AlgorithmInfo info;
  final Map<String, String> values;
  final ValueChanged<Map<String, String>> onChanged;

  @override
  State<AlgorithmParamsForm> createState() => _AlgorithmParamsFormState();
}

class _AlgorithmParamsFormState extends State<AlgorithmParamsForm> {
  final _ctrl = <String, TextEditingController>{};

  TextEditingController _c(String name) =>
      _ctrl.putIfAbsent(name, () => TextEditingController(text: widget.values[name] ?? ''));

  @override
  void didUpdateWidget(covariant AlgorithmParamsForm old) {
    super.didUpdateWidget(old);
    if (old.info.name != widget.info.name) {
      for (final c in _ctrl.values) {
        c.dispose();
      }
      _ctrl.clear();
    }
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(String k, String v) => widget.onChanged({...widget.values, k: v});

  @override
  Widget build(BuildContext context) {
    final lang = _lang(context);
    final ps = widget.info.formParams;
    if (ps.isEmpty) {
      return Text(t(context, 'algo.no_params'), style: const TextStyle(color: Brand.muted, fontSize: 12.5));
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final p in ps)
          SizedBox(
            width: p.type == 'bool' ? 260 : 230,
            child: Tooltip(message: p.description, child: _field(p, lang)),
          ),
      ],
    );
  }

  Widget _field(AlgoParam p, String lang) {
    final label = paramLabel(p, lang);
    final v = widget.values[p.name] ?? '';
    if (p.type == 'bool') {
      return CheckboxListTile(
        key: Key('param_${p.name}'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(label),
        value: const {'true', '1', 'oui', 'yes', 'on'}.contains(v.toLowerCase()),
        onChanged: (b) => _set(p.name, (b ?? false).toString()),
      );
    }
    if (p.choices.isNotEmpty) {
      final choices = p.displayChoices;
      return DropdownButtonFormField<String>(
        key: Key('param_${p.name}'),
        isExpanded: true,
        initialValue: choices.contains(v) ? v : '',
        decoration: InputDecoration(labelText: label),
        items: [
          if (p.defaultValue == null) DropdownMenuItem(value: '', child: Text(t(context, 'algo.default_choice'))),
          if (p.defaultValue != null && !choices.contains(v)) const DropdownMenuItem(value: '', child: Text('—')),
          for (final c in choices) DropdownMenuItem(value: c, child: Text(choiceLabel(c, lang))),
        ],
        onChanged: (x) => _set(p.name, x ?? ''),
      );
    }
    final bounds = [if (p.min != null) '≥ ${p.min}', if (p.max != null) '≤ ${p.max}'].join(' · ');
    return TextField(
      key: Key('param_${p.name}'),
      controller: _c(p.name),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        hintText: p.defaultValue == null ? t(context, 'algo.default_choice') : null,
        helperText: bounds.isEmpty ? null : bounds,
      ),
      onChanged: (x) => _set(p.name, x),
    );
  }
}

/// Côté de chaque opération (ligne bilatérale) : affiché seulement pour `two_sided`.
class SidesEditor extends StatelessWidget {
  const SidesEditor({super.key, required this.problem, required this.onChanged, this.readOnly = false});
  final Problem problem;
  final VoidCallback onChanged;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final ops = problem.operations;
    final counts = {
      for (final k in const ['L', 'R', 'E', '']) k: ops.where((o) => o.side == k).length,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tf(context, 'algo.sides_hint', {'l': counts['L']!, 'r': counts['R']!, 'e': counts['E']! + counts['']!}),
          style: const TextStyle(color: Brand.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: ops.length,
            itemBuilder: (_, i) {
              final o = ops[i];
              return Row(
                key: Key('side_row_${o.id}'),
                children: [
                  SizedBox(
                    width: 90,
                    child: Text(o.id, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Expanded(child: Text(o.name, overflow: TextOverflow.ellipsis)),
                  SizedBox(
                    width: 90,
                    child: SideDropdown(
                      value: o.side,
                      enabled: !readOnly,
                      onChanged: (v) {
                        o.side = v;
                        onChanged();
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
