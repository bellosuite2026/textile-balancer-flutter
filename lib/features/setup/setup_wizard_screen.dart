/// Assistant de démarrage : secteur (pack) → langue → unités et cadence →
/// exemple du pack ou départ à zéro → résumé. S'ouvre sur un nouvel atelier
/// (voir `AppState.needsSetup`) et depuis Atelier & compte. Les choix sont
/// enregistrés par atelier (pack, heures, objectif, taille des paquets) et par
/// appareil (langue) ; voir docs/PACKS.md.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../packs/industry_pack.dart';
import '../../packs/vocabulary.dart';
import '../../state/app_state.dart';
import '../../ui/theme.dart';
import '../gamme/sample.dart';

class SetupWizardScreen extends StatefulWidget {
  const SetupWizardScreen({super.key});

  @override
  State<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends State<SetupWizardScreen> {
  static const _steps = ['wizard.step_industry', 'wizard.step_language', 'wizard.step_units', 'wizard.step_start', 'wizard.step_summary'];

  int _step = 0;
  late String _pack;
  late String _lang;
  late final TextEditingController _hours;
  late final TextEditingController _target;
  late final TextEditingController _bundle;
  bool _importSample = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    _pack = s.packs.active.id;
    _lang = s.packs.language;
    _hours = TextEditingController(text: fmtNum(s.hoursPerDay, 1));
    _target = TextEditingController(text: '${s.dailyTarget ?? _defaultTarget(s.packs.active, s.hoursPerDay) ?? ''}');
    _bundle = TextEditingController(text: '${s.bundleSize}');
  }

  @override
  void dispose() {
    _hours.dispose();
    _target.dispose();
    _bundle.dispose();
    super.dispose();
  }

  /// Objectif proposé : la cadence de l'exemple du pack sur la journée (ex. 8 h / 1,2 min = 400 paires).
  static int? _defaultTarget(IndustryPack p, double hours) {
    final s = PackSample.of(p);
    return s.isEmpty ? null : (hours * 60 / s.first.targetCycle).round();
  }

  double? get _hoursValue {
    final v = double.tryParse(_hours.text.trim().replaceAll(',', '.'));
    return v == null || v <= 0 || v > 24 ? null : v;
  }

  int? get _targetValue {
    final v = int.tryParse(_target.text.trim());
    return v == null || v <= 0 ? null : v;
  }

  int? get _bundleValue {
    final v = int.tryParse(_bundle.text.trim());
    return v == null || v < 1 ? null : v;
  }

  double? get _takt => (_hoursValue == null || _targetValue == null) ? null : _hoursValue! * 60 / _targetValue!;

  Future<void> _selectPack(IndustryPack p) async {
    final s = context.read<AppState>();
    final h = _hoursValue ?? 8;
    setState(() {
      _pack = p.id;
      _bundle.text = '${p.defaults.bundleSize}';
      final d = _defaultTarget(p, h);
      if (d != null) _target.text = '$d';
    });
    // Aperçu immédiat du vocabulaire du pack (enregistré pour l'atelier).
    await s.setIndustryPack(p.id);
  }

  Future<void> _selectLang(String l) async {
    setState(() => _lang = l);
    await context.read<AppState>().setLanguage(l);
  }

  bool get _stepValid => _step != 2 || (_hoursValue != null && _bundleValue != null && (_target.text.trim().isEmpty || _targetValue != null));

  Future<void> _finish() async {
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await s.completeSetup(
        packId: _pack,
        language: _lang,
        hoursPerDay: _hoursValue ?? 8,
        dailyTarget: _targetValue,
        bundleSize: _bundleValue,
      );
      final samples = PackSample.of(s.packs.active);
      if (_importSample && samples.isNotEmpty) {
        final p = await samples.first.load(lang: _lang);
        final takt = _takt;
        if (takt != null) p.targetCycleTime = double.parse(takt.toStringAsFixed(3));
        await s.saveGamme(s.newGamme(p));
      }
      if (nav.canPop()) nav.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final last = _step == _steps.length - 1;
    return Scaffold(
      appBar: AppBar(
        title: Text(t(context, 'wizard.title')),
        actions: [
          if (!_busy)
            TextButton(
              key: const ValueKey('wiz-later'),
              onPressed: () async {
                final nav = Navigator.of(context);
                await s.skipSetup();
                if (nav.canPop()) nav.pop(false);
              },
              child: Text(t(context, 'wizard.later')),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(padding: const EdgeInsets.all(20), children: [
              Text(t(context, 'wizard.intro'), style: const TextStyle(color: Brand.muted)),
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var i = 0; i < _steps.length; i++)
                  Chip(
                    key: ValueKey('wiz-step-$i'),
                    avatar: CircleAvatar(
                      backgroundColor: i <= _step ? Brand.navy : Colors.grey.shade300,
                      child: Text('${i + 1}', style: TextStyle(fontSize: 11, color: i <= _step ? Colors.white : Brand.muted)),
                    ),
                    label: Text(t(context, _steps[i]),
                        style: TextStyle(fontWeight: i == _step ? FontWeight.w700 : FontWeight.w400)),
                  ),
              ]),
              const SizedBox(height: 16),
              Text(t(context, _steps[_step]),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Brand.navy)),
              const SizedBox(height: 12),
              ..._body(context, s),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 20),
              Row(children: [
                if (_step > 0)
                  OutlinedButton(
                    key: const ValueKey('wiz-back'),
                    onPressed: _busy ? null : () => setState(() => _step--),
                    child: Text(t(context, 'wizard.back')),
                  ),
                const Spacer(),
                if (last)
                  FilledButton.icon(
                    key: const ValueKey('wiz-finish'),
                    onPressed: _busy ? null : _finish,
                    icon: _busy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.check),
                    label: Text(t(context, 'wizard.finish')),
                  )
                else
                  FilledButton(
                    key: const ValueKey('wiz-next'),
                    onPressed: _stepValid ? () => setState(() => _step++) : null,
                    child: Text(t(context, 'wizard.next')),
                  ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, AppState s) {
    final packs = s.packs;
    final lang = packs.language;
    final active = packs.registry[_pack] ?? packs.active;
    switch (_step) {
      case 0:
        return [
          for (final p in packs.selectable)
            Card(
              child: _Option(
                key: ValueKey('wiz-pack-${p.id}'),
                selected: p.id == _pack,
                onTap: () => _selectPack(p),
                secondary: Icon(packIcon(p)),
                title: Text(p.names.resolve(lang)),
                subtitle: Text(p.description.resolve(lang)),
              ),
            ),
        ];
      case 1:
        return [
          for (final l in kPackLanguages)
            Card(
              child: _Option(
                key: ValueKey('wiz-lang-$l'),
                selected: l == _lang,
                onTap: () => _selectLang(l),
                title: Text(kLanguageNames[l] ?? l),
              ),
            ),
        ];
      case 2:
        final takt = _takt;
        return [
          TextField(
            key: const ValueKey('wiz-hours'),
            controller: _hours,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t(context, 'wizard.hours_per_day'), suffixText: t(context, 'unit.hours')),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('wiz-target'),
            controller: _target,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: t(context, 'wizard.daily_target'),
              suffixText: '${t(context, 'unit_of_work_plural').toLowerCase()} ${t(context, 'unit.per_day')}',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('wiz-bundle'),
            controller: _bundle,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t(context, 'wizard.bundle_size')),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.timer_outlined),
            title: Text('${t(context, 'wizard.time_unit')} : ${timeUnitLabel(context)}'),
            subtitle: takt == null
                ? null
                : Text('${t(context, 'takt')} : ${fmtNum(takt, 3)} ${timeUnitLabel(context)} / ${t(context, 'unit_of_work').toLowerCase()}',
                    key: const ValueKey('wiz-takt')),
          ),
        ];
      case 3:
        final samples = PackSample.of(active);
        return [
          Card(
            child: _Option(
              key: const ValueKey('wiz-sample'),
              selected: _importSample && samples.isNotEmpty,
              onTap: samples.isEmpty ? null : () => setState(() => _importSample = true),
              secondary: Icon(packIcon(active)),
              title: Text(t(context, 'wizard.import_sample')),
              subtitle: samples.isEmpty ? null : Text(samples.first.name.resolve(lang)),
            ),
          ),
          Card(
            child: _Option(
              key: const ValueKey('wiz-scratch'),
              selected: !_importSample,
              onTap: () => setState(() => _importSample = false),
              secondary: const Icon(Icons.add),
              title: Text(t(context, 'wizard.from_scratch')),
              subtitle: Text(t(context, 'wizard.from_scratch_hint')),
            ),
          ),
        ];
      default:
        final takt = _takt;
        final samples = PackSample.of(active);
        final rows = <(String, String)>[
          (t(context, 'wizard.step_industry'), active.names.resolve(lang)),
          (t(context, 'wizard.step_language'), kLanguageNames[_lang] ?? _lang),
          (t(context, 'wizard.hours_per_day'), '${fmtNum(_hoursValue ?? 8, 1)} ${t(context, 'unit.hours')}'),
          if (_targetValue != null)
            (t(context, 'wizard.daily_target'), '$_targetValue ${t(context, 'unit_of_work_plural').toLowerCase()}'),
          if (takt != null) (t(context, 'takt'), '${fmtNum(takt, 3)} ${timeUnitLabel(context)}'),
          (t(context, 'wizard.bundle_size'), tf(context, 'bundle_of', {'n': _bundleValue ?? active.defaults.bundleSize})),
          (
            t(context, 'wizard.step_start'),
            _importSample && samples.isNotEmpty ? samples.first.name.resolve(lang) : t(context, 'wizard.from_scratch'),
          ),
        ];
        return [
          Card(
            child: Column(children: [
              for (final r in rows)
                ListTile(
                  dense: true,
                  title: Text(r.$1, style: const TextStyle(color: Brand.muted)),
                  trailing: Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
        ];
    }
  }
}

/// Choix exclusif (liste d'options à cocher).
class _Option extends StatelessWidget {
  const _Option({super.key, required this.selected, required this.onTap, required this.title, this.subtitle, this.secondary});
  final bool selected;
  final VoidCallback? onTap;
  final Widget title;
  final Widget? subtitle;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) => ListTile(
        selected: selected,
        enabled: onTap != null,
        onTap: onTap,
        leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
        title: title,
        subtitle: subtitle,
        trailing: secondary,
      );
}
