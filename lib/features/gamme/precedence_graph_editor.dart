/// Éditeur de graphe de précédences (onglet « Graphe » de l'éditeur de gamme).
///
/// Nœuds = opérations (code, libellé, SAM, couleur de la famille de machines, zone), flèches =
/// précédences. La colonne « précédents » du tableau des opérations reste la seule source de
/// vérité : chaque modification ici l'écrit directement (le tableau et le calcul la voient).
/// Disposition automatique par niveaux (plus long chemin + barycentres, comme le Process Flow),
/// déplacement / zoom, glisser des nœuds (positions enregistrées avec la gamme sur l'appareil),
/// création d'un lien en glissant depuis la poignée d'un nœud, suppression, sélection multiple,
/// annuler / rétablir, refus des liens qui créent un cycle, liens redondants signalés, plus longue
/// chaîne, filtre par zone, recherche, cadrage, couleurs des postes du dernier calcul, export PNG.
///
/// Dessin maison (CustomPainter) plutôt qu'une bibliothèque de nœuds : voir docs/PRECEDENCES.md.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../data/file_io.dart';
import '../../engine/engine.dart';
import '../../packs/vocabulary.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';
import '../flow/process_flow_screen.dart' show stationColor;
import '../workshop/plan_painting.dart' show zoneColors;

const double kGraphNodeW = 176, kGraphNodeH = 70;
const double _handleR = 7;

/// Couleurs des familles de machines (ordre alphabétique des familles présentes).
const _familyPalette = [
  Color(0xFF2563EB),
  Color(0xFF7C3AED),
  Color(0xFF0891B2),
  Color(0xFFB45309),
  Color(0xFFDB2777),
  Color(0xFF15803D),
  Color(0xFFEA580C),
  Color(0xFF4F46E5),
  Color(0xFF0D9488),
  Color(0xFF9333EA),
];

class PrecedenceGraphEditor extends StatefulWidget {
  const PrecedenceGraphEditor({
    super.key,
    required this.problem,
    required this.positions,
    required this.onChanged,
    this.readOnly = false,
    this.stations = const {},
  });

  final Problem problem;

  /// id d'opération → [x, y] (modifié sur place ; enregistré avec la gamme par l'écran parent).
  final Map<String, List<double>> positions;
  final VoidCallback onChanged;
  final bool readOnly;

  /// Affectation opération → poste du dernier calcul de cette gamme (vide si aucun).
  final Map<String, int> stations;

  @override
  State<PrecedenceGraphEditor> createState() => PrecedenceGraphEditorState();
}

typedef _Snap = (List<Map<String, dynamic>>, Map<String, List<double>>);

class PrecedenceGraphEditorState extends State<PrecedenceGraphEditor> {
  final _focus = FocusNode(debugLabel: 'graphe');
  final _searchCtl = TextEditingController();
  final List<_Snap> _undo = [], _redo = [];

  double _scale = 1;
  Offset _offset = Offset.zero;
  Size _viewport = Size.zero;
  bool _fitted = false;

  final Set<String> selected = {};
  (String, String)? selectedEdge;
  String? _zone;
  bool _critical = true;
  bool _byStation = false;
  bool _marqueeMode = false;

  // geste en cours
  String _drag = ''; // '' | pan | nodes | edge | marquee | zoom
  Offset _gStart = Offset.zero;
  Offset? _downAt;
  double _scaleStart = 1;
  Offset _offsetStart = Offset.zero;
  Map<String, Offset> _dragFrom = {};
  bool _moved = false;
  String? edgeFrom;
  Offset? _edgeEnd; // monde
  Rect? _marquee; // monde

  List<Operation> get ops => widget.problem.operations;

  @override
  void dispose() {
    _focus.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ positions

  /// Complète les positions manquantes (nouvelle opération, gamme jamais ouverte ici) par la
  /// disposition automatique. Ne marque pas la gamme comme modifiée.
  void _ensurePositions() {
    final missing = ops.any((o) => !widget.positions.containsKey(o.id));
    if (!missing) return;
    final auto = PrecedenceEdit.autoLayout(ops);
    for (final o in ops) {
      if (!widget.positions.containsKey(o.id)) {
        final p = auto[o.id]!;
        widget.positions[o.id] = [p.$1, p.$2];
      }
    }
  }

  Offset pos(String id) {
    final p = widget.positions[id];
    return p == null ? Offset.zero : Offset(p[0], p[1]);
  }

  Rect _rect(String id) => pos(id) & const Size(kGraphNodeW, kGraphNodeH);
  Offset _handle(String id) => pos(id) + const Offset(kGraphNodeW, kGraphNodeH / 2);
  Offset _toWorld(Offset s) => (s - _offset) / _scale;

  /// Point du graphe → point à l'écran (coordonnées locales de la zone de dessin).
  Offset toScreen(Offset world) => world * _scale + _offset;

  /// Centre d'un nœud et poignée de sortie, à l'écran.
  Offset nodeCenterOnScreen(String id) => toScreen(_rect(id).center);
  Offset handleOnScreen(String id) => toScreen(_handle(id));

  // ------------------------------------------------------------------ annuler / rétablir

  _Snap _snap() => (
    [for (final o in ops) o.copy().toJson()],
    {
      for (final e in widget.positions.entries) e.key: [...e.value],
    },
  );

  void _restore(_Snap s) {
    ops
      ..clear()
      ..addAll(s.$1.map(Operation.fromJson));
    widget.positions
      ..clear()
      ..addAll(s.$2);
    selected.removeWhere((id) => !ops.any((o) => o.id == id));
    selectedEdge = null;
  }

  void _push() {
    _undo.add(_snap());
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
  }

  void _commit() {
    widget.onChanged();
    setState(() {});
  }

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void undo() {
    if (_undo.isEmpty || widget.readOnly) return;
    _redo.add(_snap());
    _restore(_undo.removeLast());
    _commit();
  }

  void redo() {
    if (_redo.isEmpty || widget.readOnly) return;
    _undo.add(_snap());
    _restore(_redo.removeLast());
    _commit();
  }

  // ------------------------------------------------------------------ actions

  /// Ajoute un lien `from → to` ; renvoie le message d'erreur affiché (null si ajouté).
  String? addEdge(String from, String to) {
    if (widget.readOnly) return null;
    final r = PrecedenceEdit.check(ops, from, to);
    if (r != null) {
      final msg = switch (r) {
        EdgeRefusal.cycle => t(
          context,
          'graph.refused_cycle',
        ).replaceAll('{path}', [...PrecedenceEdit.cyclePath(ops, from, to), to].join(' → ')),
        EdgeRefusal.duplicate => t(context, 'graph.refused_duplicate'),
        _ => null,
      };
      if (msg != null) showSnack(context, msg, error: true);
      return msg;
    }
    _push();
    PrecedenceEdit.addEdge(ops, from, to);
    selectedEdge = (from, to);
    _commit();
    return null;
  }

  void deleteSelection() {
    if (widget.readOnly) return;
    if (selectedEdge != null) {
      _push();
      PrecedenceEdit.removeEdge(ops, selectedEdge!.$1, selectedEdge!.$2);
      selectedEdge = null;
      _commit();
    } else if (selected.isNotEmpty) {
      _push();
      final n = selected.length;
      PrecedenceEdit.removeOperations(ops, {...selected});
      for (final id in selected) {
        widget.positions.remove(id);
      }
      selected.clear();
      _commit();
      showSnack(context, '$n opération${n > 1 ? 's' : ''} supprimée${n > 1 ? 's' : ''} (Ctrl+Z pour annuler).');
    }
  }

  void autoLayout() {
    if (!widget.readOnly) _push();
    final auto = PrecedenceEdit.autoLayout(ops);
    for (final e in auto.entries) {
      widget.positions[e.key] = [e.value.$1, e.value.$2];
    }
    if (!widget.readOnly) widget.onChanged();
    setState(() {});
    fit();
  }

  bool _visible(Operation o) => _zone == null || o.section == _zone;

  void fit() {
    if (_viewport.isEmpty) return;
    _ensurePositions();
    final shown = ops.where(_visible).toList();
    final list = shown.isEmpty ? ops : shown;
    if (list.isEmpty) return;
    var r = _rect(list.first.id);
    for (final o in list.skip(1)) {
      r = r.expandToInclude(_rect(o.id));
    }
    r = r.inflate(24);
    final s = math.min(_viewport.width / r.width, _viewport.height / r.height).clamp(0.15, 1.6);
    setState(() {
      _scale = s;
      _offset = Offset((_viewport.width - r.width * s) / 2, (_viewport.height - r.height * s) / 2) - r.topLeft * s;
    });
  }

  void _zoomAt(Offset focal, double factor) {
    final ns = (_scale * factor).clamp(0.15, 3.0);
    final w = _toWorld(focal);
    setState(() {
      _scale = ns;
      _offset = focal - w * ns;
    });
  }

  void _centerOn(String id) {
    final c = _rect(id).center;
    setState(() => _offset = Offset(_viewport.width / 2, _viewport.height / 2) - c * _scale);
  }

  // ------------------------------------------------------------------ hit tests

  String? _nodeAt(Offset w, {String? except}) {
    for (final o in ops.reversed) {
      if (o.id != except && _visible(o) && _rect(o.id).contains(w)) return o.id;
    }
    return null;
  }

  String? _handleAt(Offset w) {
    final r = math.max(12 / _scale, _handleR + 3);
    for (final o in ops.reversed) {
      if (_visible(o) && (_handle(o.id) - w).distance <= r) return o.id;
    }
    return null;
  }

  (String, String)? _edgeAt(Offset w) {
    final tol = 8 / _scale;
    (String, String)? best;
    var bd = tol;
    for (final e in PrecedenceEdit.edges(ops)) {
      final pts = edgePoints(pos(e.$1), pos(e.$2));
      for (var i = 0; i + 1 < pts.length; i++) {
        final d = _segDist(w, pts[i], pts[i + 1]);
        if (d < bd) {
          bd = d;
          best = e;
        }
      }
    }
    return best;
  }

  static double _segDist(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final l2 = ab.distanceSquared;
    if (l2 == 0) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / l2).clamp(0.0, 1.0);
    return (p - (a + ab * t)).distance;
  }

  // ------------------------------------------------------------------ gestes

  bool get _shift => HardwareKeyboard.instance.isShiftPressed;
  bool get _ctrl => HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;

  void _tapUp(TapUpDetails d) {
    _focus.requestFocus();
    final w = _toWorld(d.localPosition);
    final n = _nodeAt(w);
    setState(() {
      if (n != null) {
        selectedEdge = null;
        if (_shift || _ctrl || _marqueeMode) {
          selected.contains(n) ? selected.remove(n) : selected.add(n);
        } else {
          selected
            ..clear()
            ..add(n);
        }
        return;
      }
      final e = _edgeAt(w);
      selectedEdge = e;
      if (e != null || !(_shift || _ctrl)) selected.clear();
    });
  }

  void _longPress(LongPressStartDetails d) {
    final n = _nodeAt(_toWorld(d.localPosition));
    if (n == null) return;
    setState(() {
      selectedEdge = null;
      selected.contains(n) ? selected.remove(n) : selected.add(n);
    });
  }

  void _scaleStartCb(ScaleStartDetails d) {
    _focus.requestFocus();
    _gStart = d.pointerCount >= 2 ? d.localFocalPoint : (_downAt ?? d.localFocalPoint);
    _scaleStart = _scale;
    _offsetStart = _offset;
    _moved = false;
    if (d.pointerCount >= 2) {
      _drag = 'zoom';
      return;
    }
    final w = _toWorld(_gStart);
    final h = widget.readOnly ? null : _handleAt(w);
    if (h != null) {
      _drag = 'edge';
      edgeFrom = h;
      _edgeEnd = w;
      return;
    }
    final n = _nodeAt(w);
    if (n != null) {
      _drag = 'nodes';
      if (!selected.contains(n)) {
        selected
          ..clear()
          ..add(n);
        selectedEdge = null;
      }
      _dragFrom = {for (final id in selected) id: pos(id)};
      return;
    }
    if (_shift || _marqueeMode) {
      _drag = 'marquee';
      _marquee = Rect.fromPoints(w, w);
      return;
    }
    _drag = 'pan';
  }

  void _scaleUpdateCb(ScaleUpdateDetails d) {
    if (d.pointerCount >= 2 && _drag != 'zoom') {
      // deuxième doigt posé en cours de geste : on passe au zoom
      _drag = 'zoom';
      _gStart = d.localFocalPoint;
      _scaleStart = _scale;
      _offsetStart = _offset;
    }
    final w = _toWorld(d.localFocalPoint);
    setState(() {
      switch (_drag) {
        case 'zoom':
          final ns = (_scaleStart * d.scale).clamp(0.15, 3.0);
          final anchor = (_gStart - _offsetStart) / _scaleStart;
          _scale = ns;
          _offset = d.localFocalPoint - anchor * ns;
        case 'pan':
          _offset = _offsetStart + (d.localFocalPoint - _gStart);
        case 'nodes':
          final delta = (d.localFocalPoint - _gStart) / _scale;
          if (!_moved && delta.distance < 2) return;
          if (!_moved && !widget.readOnly) _push();
          _moved = true;
          for (final e in _dragFrom.entries) {
            final p = e.value + delta;
            widget.positions[e.key] = [p.dx, p.dy];
          }
        case 'edge':
          _edgeEnd = w;
        case 'marquee':
          _marquee = Rect.fromPoints(_toWorld(_gStart), w);
      }
    });
  }

  void _scaleEndCb(ScaleEndDetails d) {
    switch (_drag) {
      case 'nodes':
        if (_moved && !widget.readOnly) widget.onChanged();
      case 'edge':
        final from = edgeFrom!;
        final target = _edgeEnd == null ? null : _nodeAt(_edgeEnd!, except: from);
        edgeFrom = null;
        _edgeEnd = null;
        if (target != null) {
          addEdge(from, target);
        }
      case 'marquee':
        final m = _marquee!;
        for (final o in ops) {
          if (_visible(o) && m.overlaps(_rect(o.id))) selected.add(o.id);
        }
        _marquee = null;
    }
    _drag = '';
    setState(() {});
  }

  void _wheel(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      if (_ctrl || e.kind == PointerDeviceKind.mouse) {
        _zoomAt(e.localPosition, math.exp(-e.scrollDelta.dy / 400));
      } else {
        setState(() => _offset -= e.scrollDelta);
      }
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (_ctrl && k == LogicalKeyboardKey.keyZ) {
      _shift ? redo() : undo();
    } else if (_ctrl && k == LogicalKeyboardKey.keyY) {
      redo();
    } else if (_ctrl && k == LogicalKeyboardKey.keyA) {
      setState(
        () => selected
          ..clear()
          ..addAll([
            for (final o in ops)
              if (_visible(o)) o.id,
          ]),
      );
    } else if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      deleteSelection();
    } else if (k == LogicalKeyboardKey.escape) {
      setState(() {
        selected.clear();
        selectedEdge = null;
      });
    } else if (k == LogicalKeyboardKey.keyF && !_ctrl) {
      fit();
    } else if (k == LogicalKeyboardKey.keyL && !_ctrl) {
      autoLayout();
    } else if (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd) {
      _zoomAt(Offset(_viewport.width / 2, _viewport.height / 2), 1.2);
    } else if (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract) {
      _zoomAt(Offset(_viewport.width / 2, _viewport.height / 2), 1 / 1.2);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------------ export

  Future<void> exportPng() async {
    try {
      final view = _view(context);
      final ids = ops.where(_visible).map((o) => o.id).toList();
      if (ids.isEmpty) return;
      var r = _rect(ids.first);
      for (final id in ids.skip(1)) {
        r = r.expandToInclude(_rect(id));
      }
      r = r.inflate(24);
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      const px = 2.0;
      c.scale(px);
      c.drawRect(Offset.zero & r.size, Paint()..color = Colors.white);
      c.translate(-r.left, -r.top);
      GraphPainter(view, scale: 1, offset: Offset.zero, forExport: true).paintWorld(c);
      final img = await rec.endRecording().toImage((r.width * px).ceil(), (r.height * px).ceil());
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final name = widget.problem.name.isEmpty ? 'gamme' : widget.problem.name.replaceAll(RegExp(r'[^\w\-]+'), '_');
      final msg = await saveBytes('graphe_$name.png', data.buffer.asUint8List(), mime: 'image/png');
      if (mounted && msg != null) showSnack(context, msg);
    } catch (e) {
      if (mounted) showSnack(context, 'Export PNG impossible : $e', error: true);
    }
  }

  // ------------------------------------------------------------------ rendu

  GraphView _view(BuildContext context) {
    _ensurePositions();
    final edges = PrecedenceEdit.edges(ops);
    final flow = PrecedenceEdit.longestChain(ops);
    final crit = <(String, String)>{for (var i = 0; i + 1 < flow.$1.length; i++) (flow.$1[i], flow.$1[i + 1])};
    final fams = <String>{for (final o in ops) machineFamily(o.machineType)}.toList()..sort();
    final q = _searchCtl.text.trim().toLowerCase();
    return GraphView(
      ops: ops,
      pos: pos,
      edges: edges,
      redundant: PrecedenceEdit.redundantEdges(ops),
      cycle: PrecedenceEdit.cycleNodes(ops),
      critical: _critical ? flow.$1.toSet() : const {},
      criticalEdges: _critical ? crit : const {},
      familyColor: {for (var i = 0; i < fams.length; i++) fams[i]: _familyPalette[i % _familyPalette.length]},
      stations: _byStation ? widget.stations : const {},
      selected: selected,
      selectedEdge: selectedEdge,
      visible: _visible,
      match: q.isEmpty ? null : (o) => o.id.toLowerCase().contains(q) || o.name.toLowerCase().contains(q),
      draftFrom: edgeFrom == null ? null : _handle(edgeFrom!),
      draftTo: _edgeEnd,
      marquee: _marquee,
      showHandles: !widget.readOnly,
    );
  }

  @override
  Widget build(BuildContext context) {
    final phone = isPhone(context);
    final view = _view(context);
    final (chain, chainMin) = PrecedenceEdit.longestChain(ops);
    final zones = <String>{
      for (final o in ops)
        if (o.section.isNotEmpty) o.section,
    }.toList()..sort();
    if (_zone != null && !zones.contains(_zone)) _zone = null;
    final ro = widget.readOnly;
    final cycle = view.cycle;

    final toolbar = Padding(
      padding: EdgeInsets.fromLTRB(phone ? 8 : 16, 8, phone ? 8 : 16, 4),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: phone ? 140 : 180,
            child: TextField(
              controller: _searchCtl,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: t(context, 'graph.search'),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (v) {
                final m = view.match;
                final hit = m == null ? null : ops.where((o) => _visible(o) && m(o)).firstOrNull;
                if (hit != null) {
                  setState(
                    () => selected
                      ..clear()
                      ..add(hit.id),
                  );
                  _centerOn(hit.id);
                }
              },
            ),
          ),
          if (zones.isNotEmpty)
            DropdownButton<String?>(
              value: _zone,
              isDense: true,
              hint: Text(t(context, 'graph.all_zones')),
              items: [
                DropdownMenuItem(value: null, child: Text(t(context, 'graph.all_zones'))),
                for (final z in zones) DropdownMenuItem(value: z, child: Text(z)),
              ],
              onChanged: (v) {
                setState(() => _zone = v);
                WidgetsBinding.instance.addPostFrameCallback((_) => fit());
              },
            ),
          IconButton(
            tooltip: 'Annuler (Ctrl+Z)',
            onPressed: canUndo && !ro ? undo : null,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Rétablir (Ctrl+Y)',
            onPressed: canRedo && !ro ? redo : null,
            icon: const Icon(Icons.redo),
          ),
          IconButton(
            tooltip: 'Supprimer la sélection (Suppr)',
            onPressed: !ro && (selected.isNotEmpty || selectedEdge != null) ? deleteSelection : null,
            icon: const Icon(Icons.delete_outline),
          ),
          IconButton(
            tooltip: 'Disposition automatique (L)',
            onPressed: autoLayout,
            icon: const Icon(Icons.account_tree_outlined),
          ),
          IconButton(tooltip: 'Cadrer (F)', onPressed: fit, icon: const Icon(Icons.fit_screen)),
          IconButton(
            tooltip: 'Zoom +',
            onPressed: () => _zoomAt(Offset(_viewport.width / 2, _viewport.height / 2), 1.2),
            icon: const Icon(Icons.zoom_in),
          ),
          IconButton(
            tooltip: 'Zoom −',
            onPressed: () => _zoomAt(Offset(_viewport.width / 2, _viewport.height / 2), 1 / 1.2),
            icon: const Icon(Icons.zoom_out),
          ),
          IconButton(
            tooltip: 'Sélection par zone (Maj + glisser)',
            isSelected: _marqueeMode,
            onPressed: () => setState(() => _marqueeMode = !_marqueeMode),
            icon: const Icon(Icons.highlight_alt),
          ),
          FilterChip(
            label: Text(t(context, 'graph.critical')),
            selected: _critical,
            onSelected: (v) => setState(() => _critical = v),
          ),
          if (widget.stations.isNotEmpty)
            FilterChip(
              label: Text(t(context, 'graph.stations')),
              selected: _byStation,
              onSelected: (v) => setState(() => _byStation = v),
            ),
          IconButton(tooltip: 'Exporter en PNG', onPressed: exportPng, icon: const Icon(Icons.image_outlined)),
        ],
      ),
    );

    final info = Padding(
      padding: EdgeInsets.symmetric(horizontal: phone ? 10 : 18, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${t(context, 'graph.longest_chain')} : ${fmtMin(chainMin)} (${chain.length} op.)',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.orange),
                ),
                TextSpan(text: '  ·  ${view.edges.length} ${t(context, 'graph.links')}'),
                if (view.redundant.isNotEmpty)
                  TextSpan(
                    text: '  ·  ${view.redundant.length} ${t(context, 'graph.redundant')}',
                    style: const TextStyle(color: Color(0xFF9333EA)),
                  ),
              ],
            ),
            key: const ValueKey('graph-info'),
            style: const TextStyle(fontSize: 12.5, color: Brand.muted),
          ),
          if (cycle.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Notice(t(context, 'graph.cycle_in_gamme').replaceAll('{ops}', cycle.join(', ')), kind: 'error'),
            )
          else if (!ro)
            Text(t(context, 'graph.hint'), style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
          if (selectedEdge != null && view.redundant.contains(selectedEdge))
            Text(
              'Lien ${selectedEdge!.$1} → ${selectedEdge!.$2} déjà impliqué par un autre chemin : il peut être supprimé.',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF9333EA)),
            ),
        ],
      ),
    );

    final canvas = LayoutBuilder(
      builder: (context, c) {
        _viewport = c.biggest;
        if (!_fitted && _viewport.width > 0 && _viewport.height > 0) {
          _fitted = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) fit();
          });
        }
        return Focus(
          focusNode: _focus,
          onKeyEvent: _key,
          child: Listener(
            onPointerSignal: _wheel,
            // le geste part du point touché (poignée, nœud), pas du point où le seuil de glissement est franchi
            onPointerDown: (e) => _downAt = e.localPosition,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: _tapUp,
              onDoubleTap: fit,
              onLongPressStart: _longPress,
              onScaleStart: _scaleStartCb,
              onScaleUpdate: _scaleUpdateCb,
              onScaleEnd: _scaleEndCb,
              child: ClipRect(
                child: CustomPaint(
                  key: const ValueKey('precedence-graph'),
                  size: Size.infinite,
                  painter: GraphPainter(view, scale: _scale, offset: _offset),
                ),
              ),
            ),
          ),
        );
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        toolbar,
        info,
        const SizedBox(height: 4),
        Expanded(
          child: Container(
            margin: EdgeInsets.fromLTRB(phone ? 6 : 16, 0, phone ? 6 : 16, 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              border: Border.all(color: Brand.border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: canvas,
          ),
        ),
      ],
    );
  }
}

/// Points d'un lien (courbe de Bézier échantillonnée), du bord droit de la source au bord gauche de la cible.
List<Offset> edgePoints(Offset from, Offset to, [int n = 16]) {
  final p0 = from + const Offset(kGraphNodeW, kGraphNodeH / 2);
  final p3 = to + const Offset(0, kGraphNodeH / 2);
  final dx = math.max(40.0, (p3.dx - p0.dx).abs() / 2);
  final p1 = p0 + Offset(dx, 0), p2 = p3 - Offset(dx, 0);
  return [
    for (var i = 0; i <= n; i++)
      () {
        final t = i / n, u = 1 - t;
        return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t);
      }(),
  ];
}

/// Données affichées (calculées à chaque construction).
class GraphView {
  GraphView({
    required this.ops,
    required this.pos,
    required this.edges,
    required this.redundant,
    required this.cycle,
    required this.critical,
    required this.criticalEdges,
    required this.familyColor,
    required this.stations,
    required this.selected,
    required this.selectedEdge,
    required this.visible,
    required this.match,
    required this.draftFrom,
    required this.draftTo,
    required this.marquee,
    required this.showHandles,
  });
  final List<Operation> ops;
  final Offset Function(String) pos;
  final List<(String, String)> edges;
  final Set<(String, String)> redundant;
  final Set<String> cycle;
  final Set<String> critical;
  final Set<(String, String)> criticalEdges;
  final Map<String, Color> familyColor;
  final Map<String, int> stations;
  final Set<String> selected;
  final (String, String)? selectedEdge;
  final bool Function(Operation) visible;
  final bool Function(Operation)? match;
  final Offset? draftFrom, draftTo;
  final Rect? marquee;
  final bool showHandles;
}

class GraphPainter extends CustomPainter {
  GraphPainter(this.v, {required this.scale, required this.offset, this.forExport = false});
  final GraphView v;
  final double scale;
  final Offset offset;
  final bool forExport;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    paintWorld(canvas);
    canvas.restore();
  }

  void paintWorld(Canvas c) {
    final byId = {for (final o in v.ops) o.id: o};
    // liens
    for (final e in v.edges) {
      final a = byId[e.$1]!, b = byId[e.$2]!;
      final dim = !v.visible(a) || !v.visible(b);
      if (dim && forExport) continue;
      final sel = v.selectedEdge == e;
      final inCycle = v.cycle.contains(e.$1) && v.cycle.contains(e.$2);
      final red = v.redundant.contains(e);
      final crit = v.criticalEdges.contains(e);
      var color = sel
          ? Brand.danger
          : inCycle
          ? Brand.danger
          : crit
          ? Brand.orange
          : red
          ? const Color(0xFF9333EA)
          : const Color(0xFF94A3B8);
      if (dim) color = color.withValues(alpha: 0.18);
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = sel ? 3 : (crit ? 2.6 : 1.5);
      final pts = edgePoints(v.pos(e.$1), v.pos(e.$2));
      if (red && !sel) {
        for (var i = 0; i + 1 < pts.length; i += 2) {
          c.drawLine(pts[i], pts[i + 1], paint);
        }
      } else {
        final path = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (final p in pts.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        c.drawPath(path, paint);
      }
      _arrow(c, pts[pts.length - 2], pts.last, color);
    }
    // lien en cours de création
    if (v.draftFrom != null && v.draftTo != null) {
      c.drawLine(
        v.draftFrom!,
        v.draftTo!,
        Paint()
          ..color = Brand.mid
          ..strokeWidth = 2,
      );
      c.drawCircle(v.draftTo!, 5, Paint()..color = Brand.mid);
    }
    // nœuds
    for (final o in v.ops) {
      final vis = v.visible(o);
      if (!vis && forExport) continue;
      _node(c, o, vis);
    }
    if (v.marquee != null) {
      c.drawRect(v.marquee!, Paint()..color = const Color(0x223B82F6));
      c.drawRect(
        v.marquee!,
        Paint()
          ..color = Brand.mid
          ..style = PaintingStyle.stroke,
      );
    }
  }

  void _arrow(Canvas c, Offset from, Offset to, Color color) {
    final d = to - from;
    if (d.distance == 0) return;
    final u = d / d.distance;
    final n = Offset(-u.dy, u.dx);
    final path = Path()
      ..moveTo(to.dx, to.dy)
      ..lineTo((to - u * 9 + n * 4.5).dx, (to - u * 9 + n * 4.5).dy)
      ..lineTo((to - u * 9 - n * 4.5).dx, (to - u * 9 - n * 4.5).dy)
      ..close();
    c.drawPath(path, Paint()..color = color);
  }

  void _node(Canvas c, Operation o, bool vis) {
    final p = v.pos(o.id);
    final r = RRect.fromRectAndRadius(p & const Size(kGraphNodeW, kGraphNodeH), const Radius.circular(8));
    final alpha = vis ? 1.0 : 0.22;
    final st = v.stations[o.id];
    final zoneC = zoneColors[normType(o.section)];
    var fill = st != null ? stationColor(st).withValues(alpha: 0.16) : Colors.white;
    final matched = v.match?.call(o) ?? false;
    if (matched) fill = const Color(0xFFFEF3C7);
    c.drawRRect(r.shift(const Offset(0, 1.5)), Paint()..color = Colors.black.withValues(alpha: 0.06 * alpha));
    c.drawRRect(r, Paint()..color = fill.withValues(alpha: fill.a * alpha));
    // bande de famille de machine
    final fam = v.familyColor[machineFamily(o.machineType)] ?? Brand.low;
    c.save();
    c.clipRRect(r);
    c.drawRect(Rect.fromLTWH(p.dx, p.dy, 6, kGraphNodeH), Paint()..color = fam.withValues(alpha: alpha));
    c.restore();
    final sel = v.selected.contains(o.id);
    final inCycle = v.cycle.contains(o.id);
    final crit = v.critical.contains(o.id);
    c.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sel ? 3 : (inCycle || crit ? 2 : 1)
        ..color =
            (sel
                    ? Brand.mid
                    : inCycle
                    ? Brand.danger
                    : crit
                    ? Brand.orange
                    : Brand.border)
                .withValues(alpha: alpha),
    );
    final ink = Brand.navy.withValues(alpha: alpha);
    final muted = Brand.muted.withValues(alpha: alpha);
    _text(c, o.id, p + const Offset(12, 6), 11.5, ink, FontWeight.w800, 70);
    // zone
    if (o.section.isNotEmpty) {
      final tp = _tp(o.section, 9.5, ink, FontWeight.w600, 80);
      final zr = RRect.fromRectAndRadius(
        Rect.fromLTWH(p.dx + kGraphNodeW - tp.width - 16, p.dy + 6, tp.width + 8, tp.height + 2),
        const Radius.circular(4),
      );
      c.drawRRect(zr, Paint()..color = (zoneC ?? const Color(0xFFE5E7EB)).withValues(alpha: alpha));
      tp.paint(c, Offset(zr.left + 4, zr.top + 1));
    }
    _text(c, o.name.isEmpty ? '—' : o.name, p + const Offset(12, 24), 11, ink, FontWeight.w500, kGraphNodeW - 20);
    final sam = '${fmtNum(o.duration, 3)} min';
    _text(c, st != null ? '$sam · P$st' : sam, p + const Offset(12, 46), 11, ink, FontWeight.w700, 90);
    if (o.machineType.isNotEmpty) {
      _text(c, o.machineType, p + const Offset(96, 47), 9.5, muted, FontWeight.w500, kGraphNodeW - 104);
    }
    if (v.showHandles && vis && !forExport) {
      final h = p + const Offset(kGraphNodeW, kGraphNodeH / 2);
      c.drawCircle(h, _handleR, Paint()..color = Colors.white);
      c.drawCircle(
        h,
        _handleR,
        Paint()
          ..color = Brand.mid
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      c.drawCircle(h, 2.5, Paint()..color = Brand.mid);
    }
  }

  TextPainter _tp(String s, double size, Color color, FontWeight w, double maxW) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(fontSize: size, color: color, fontWeight: w),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxW);

  void _text(Canvas c, String s, Offset at, double size, Color color, FontWeight w, double maxW) =>
      _tp(s, size, color, w, maxW).paint(c, at);

  @override
  bool shouldRepaint(covariant GraphPainter old) => true;
}
