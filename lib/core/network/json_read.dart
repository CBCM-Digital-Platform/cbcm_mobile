/// Null-safe readers for server JSON. A missing or wrongly typed value gives
/// null, never an invented default.
int? asInt(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

String? asString(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

bool? asBool(Object? v) {
  if (v is bool) return v;
  if (v is String) {
    final s = v.toLowerCase();
    if (s == 'true') return true;
    if (s == 'false') return false;
  }
  return null;
}

DateTime? asDate(Object? v) => v == null ? null : DateTime.tryParse('$v');

Map<String, dynamic>? asMap(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : null;

/// First non-null value among [keys] (the server sends camelCase and snake_case).
Object? pick(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v != null) return v;
  }
  return null;
}

/// Unwraps a {success, data} envelope (or a bare list) into a list of maps.
List<Map<String, dynamic>> asMapList(Object? raw) {
  Object? d = raw;
  if (d is Map && d['data'] != null) d = d['data'];
  if (d is Map) d = d['items'] ?? d['rows'];
  if (d is! List) return const [];
  return [for (final e in d) if (e is Map) Map<String, dynamic>.from(e)];
}

/// Unwraps a {success, data} envelope into one map.
Map<String, dynamic>? asDataMap(Object? raw) {
  if (raw is! Map) return null;
  final d = raw['data'];
  return asMap(d is Map ? d : raw);
}
