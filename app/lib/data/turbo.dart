// Decoder for React Router's turbo-stream payloads (Sympla's `.data` routes): a flat array where
// objects are {"_<keyIndex>": valueIndex} and every value is an index into the same array.
import 'dart:convert';

const _special = <int, Object?>{-1: null, -2: double.nan, -3: double.negativeInfinity, -4: -0.0, -5: null, -6: double.infinity, -7: null};

Object? decodeTurbo(String body) {
  final first = body.split('\n').firstWhere((l) => l.trimLeft().startsWith('['), orElse: () => '[]');
  final arr = jsonDecode(first) as List;
  final memo = <int, Object?>{};
  Object? at(Object? i) {
    if (i is! int) return i;
    if (i < 0) return _special[i];
    if (memo.containsKey(i)) return memo[i];
    final raw = arr[i];
    if (raw is List) {
      if (raw.length == 2 && raw[0] == 'D') return DateTime.fromMillisecondsSinceEpoch((raw[1] as num).toInt());
      if (raw.isNotEmpty && raw.length <= 3 && raw[0] is String && const ['P', 'Z', 'E', 'Y', 'R', 'S', 'M'].contains(raw[0])) return null;
      final out = <Object?>[];
      memo[i] = out;
      for (final v in raw) {
        out.add(at(v));
      }
      return out;
    }
    if (raw is Map) {
      final out = <String, Object?>{};
      memo[i] = out;
      raw.forEach((k, v) {
        final key = k.startsWith('_') ? arr[int.parse(k.substring(1))] as String : k as String;
        out[key] = at(v);
      });
      return out;
    }
    memo[i] = raw;
    return raw;
  }

  return at(0);
}

/// Every map in `root` (depth-first) for which `test` is true.
List<Map<String, Object?>> findAll(Object? root, bool Function(Map<String, Object?>) test) {
  final out = <Map<String, Object?>>[];
  final seen = Set<Object>.identity();
  void walk(Object? o) {
    if (o == null || (o is! Map && o is! List) || !seen.add(o)) return;
    if (o is Map<String, Object?>) {
      if (test(o)) out.add(o);
      o.values.forEach(walk);
    } else if (o is List) {
      o.forEach(walk);
    }
  }

  walk(root);
  return out;
}
