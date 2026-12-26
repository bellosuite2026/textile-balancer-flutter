/// Lecteur .xlsx minimal (Office Open XML) : toutes les feuilles, cellules en texte,
/// valeur calculée des formules quand le classeur l'a enregistrée.
///
/// Pourquoi en plus du paquet `excel` : `excel` 4.0.x échoue (« Null check operator »)
/// sur des classeurs produits par openpyxl ou LibreOffice — dont le modèle de collecte
/// câblage — et ignore la valeur en cache des formules (% du mix, takt). Ce lecteur ne
/// dépend que d'`archive` et `xml`, déjà tirés par `excel`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class XlsxFormatException implements Exception {
  final String message;
  const XlsxFormatException(this.message);
  @override
  String toString() => message;
}

String? _file(Archive a, String path) {
  final f = a.findFile(path);
  if (f == null) return null;
  return utf8.decode(f.content as List<int>, allowMalformed: true);
}

/// Colonne (0..) d'une référence « AB12 ».
int _colIndex(String ref) {
  var n = 0;
  for (final ch in ref.codeUnits) {
    if (ch >= 65 && ch <= 90) {
      n = n * 26 + (ch - 64);
    } else if (ch >= 97 && ch <= 122) {
      n = n * 26 + (ch - 96);
    } else {
      break;
    }
  }
  return n - 1;
}

String _num(String v) {
  final d = double.tryParse(v);
  if (d == null) return v;
  if (d == d.roundToDouble() && d.abs() < 1e15) return d.toInt().toString();
  return d.toString();
}

/// Feuilles du classeur (nom → lignes), dans l'ordre du classeur.
Map<String, List<List<String>>> readXlsxSheets(Uint8List bytes) {
  final Archive a;
  try {
    a = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const XlsxFormatException('Fichier .xlsx illisible (archive invalide).');
  }
  final wb = _file(a, 'xl/workbook.xml');
  if (wb == null) throw const XlsxFormatException('Fichier .xlsx invalide (xl/workbook.xml absent).');
  final rels = <String, String>{};
  final relXml = _file(a, 'xl/_rels/workbook.xml.rels');
  if (relXml != null) {
    for (final r in XmlDocument.parse(relXml).findAllElements('Relationship')) {
      var t = r.getAttribute('Target') ?? '';
      if (t.startsWith('/')) {
        t = t.substring(1);
      } else {
        t = 'xl/$t';
      }
      rels[r.getAttribute('Id') ?? ''] = t;
    }
  }
  final shared = <String>[];
  final ss = _file(a, 'xl/sharedStrings.xml');
  if (ss != null) {
    for (final si in XmlDocument.parse(ss).findAllElements('si')) {
      shared.add(si.findAllElements('t').map((t) => t.innerText).join());
    }
  }
  final out = <String, List<List<String>>>{};
  var i = 0;
  for (final s in XmlDocument.parse(wb).findAllElements('sheet')) {
    i++;
    final name = s.getAttribute('name') ?? 'Feuille$i';
    final rid = s.attributes.firstWhere((x) => x.name.local == 'id', orElse: () => XmlAttribute(XmlName('id'), '')).value;
    final path = rels[rid] ?? 'xl/worksheets/sheet$i.xml';
    final xml = _file(a, path);
    if (xml == null) continue;
    final rows = <List<String>>[];
    for (final r in XmlDocument.parse(xml).findAllElements('row')) {
      final idx = int.tryParse(r.getAttribute('r') ?? '') ?? rows.length + 1;
      while (rows.length < idx - 1) {
        rows.add(<String>[]);
      }
      final cells = <String>[];
      for (final c in r.findElements('c')) {
        final ref = c.getAttribute('r');
        final col = ref == null ? cells.length : _colIndex(ref);
        final type = c.getAttribute('t') ?? 'n';
        final v = c.getElement('v')?.innerText;
        final f = c.getElement('f')?.innerText;
        String text;
        if (type == 's') {
          final k = int.tryParse(v ?? '');
          text = (k != null && k >= 0 && k < shared.length) ? shared[k] : '';
        } else if (type == 'inlineStr') {
          text = c.findAllElements('t').map((t) => t.innerText).join();
        } else if (type == 'b') {
          text = v == '1' ? 'TRUE' : 'FALSE';
        } else if (v != null && v.isNotEmpty) {
          text = type == 'n' ? _num(v) : v;
        } else if (f != null) {
          text = '=$f'; // formule sans valeur enregistrée
        } else {
          text = '';
        }
        while (cells.length < col) {
          cells.add('');
        }
        if (cells.length == col) {
          cells.add(text);
        } else {
          cells[col] = text;
        }
      }
      while (cells.isNotEmpty && cells.last.trim().isEmpty) {
        cells.removeLast();
      }
      rows.add(cells);
    }
    out[name] = rows;
  }
  return out;
}
