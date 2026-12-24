// Validateur JSON Schema minimal (sous-ensemble de draft 2020-12 utilisé par
// docs/pack.schema.json) : type, const, enum, required, properties,
// additionalProperties, items, minimum, maximum, exclusiveMinimum, minLength,
// pattern, $ref local (#/$defs/…). Renvoie la liste des erreurs (vide = valide).
List<String> validateJsonSchema(Object? value, Map<String, dynamic> schema) {
  final errors = <String>[];
  final root = schema;

  Map<String, dynamic> resolve(Map<String, dynamic> s) {
    final ref = s[r'$ref'];
    if (ref is! String) return s;
    var node = root as Object?;
    for (final part in ref.replaceFirst('#/', '').split('/')) {
      node = (node as Map)[part];
    }
    return (node as Map).cast<String, dynamic>();
  }

  bool isType(Object? v, String t) => switch (t) {
        'object' => v is Map,
        'array' => v is List,
        'string' => v is String,
        'integer' => v is int || (v is double && v == v.roundToDouble()),
        'number' => v is num,
        'boolean' => v is bool,
        'null' => v == null,
        _ => true,
      };

  void check(Object? v, Map<String, dynamic> s0, String path) {
    final s = resolve(s0);
    final type = s['type'];
    if (type is String && !isType(v, type)) {
      errors.add('$path : type $type attendu');
      return;
    }
    if (s.containsKey('const') && v != s['const']) errors.add('$path : ${s['const']} attendu');
    if (s['enum'] is List && !(s['enum'] as List).contains(v)) errors.add('$path : valeur hors de ${s['enum']}');
    if (v is num) {
      if (s['minimum'] is num && v < (s['minimum'] as num)) errors.add('$path : < ${s['minimum']}');
      if (s['maximum'] is num && v > (s['maximum'] as num)) errors.add('$path : > ${s['maximum']}');
      if (s['exclusiveMinimum'] is num && v <= (s['exclusiveMinimum'] as num)) errors.add('$path : ≤ ${s['exclusiveMinimum']}');
    }
    if (v is String) {
      if (s['minLength'] is int && v.length < (s['minLength'] as int)) errors.add('$path : texte trop court');
      if (s['pattern'] is String && !RegExp(s['pattern'] as String).hasMatch(v)) errors.add('$path : motif ${s['pattern']}');
    }
    if (v is Map) {
      for (final r in (s['required'] as List? ?? const [])) {
        if (!v.containsKey(r)) errors.add('$path.$r : obligatoire');
      }
      final props = (s['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
      final extra = s['additionalProperties'];
      for (final e in v.entries) {
        final k = '${e.key}';
        if (props.containsKey(k)) {
          check(e.value, (props[k] as Map).cast<String, dynamic>(), '$path.$k');
        } else if (extra == false) {
          errors.add('$path.$k : propriété non autorisée');
        } else if (extra is Map) {
          check(e.value, extra.cast<String, dynamic>(), '$path.$k');
        }
      }
    }
    if (v is List && s['items'] is Map) {
      for (var i = 0; i < v.length; i++) {
        check(v[i], (s['items'] as Map).cast<String, dynamic>(), '$path[$i]');
      }
    }
  }

  check(value, schema, r'$');
  return errors;
}
