import 'dart:convert';

/// Sentinel used in `copyWith` methods to distinguish omitted arguments from
/// explicit `null` values for nullable fields.
const Object unsetCopyValue = Object();

/// Encodes a [DateTime] as a canonical UTC ISO-8601 string so lexicographical
/// sorting in SQLite matches chronological order across timezones.
String encodeIsoDateTime(DateTime value) => value.toUtc().toIso8601String();

/// Encodes an optional [DateTime] as a canonical UTC ISO-8601 string.
String? encodeNullableIsoDateTime(DateTime? value) =>
    value == null ? null : encodeIsoDateTime(value);

/// Decodes a stored ISO-8601 string or [DateTime] into local wall-clock time.
DateTime decodeIsoDateTime(Object? raw, {DateTime? fallback}) {
  final parsed = decodeNullableIsoDateTime(raw);
  if (parsed != null) return parsed;
  if (fallback != null) return fallback;
  throw FormatException('Invalid or missing ISO-8601 DateTime: $raw');
}

/// Decodes an optional stored ISO-8601 string or [DateTime] into local time.
DateTime? decodeNullableIsoDateTime(Object? raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw.toLocal();
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return DateTime.parse(trimmed).toLocal();
  }
  throw FormatException('Unsupported DateTime value: $raw');
}

/// Decodes an enum value by [Enum.name], returning [fallback] if unknown.
T decodeEnum<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is T) return raw;
  if (raw is String) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
  }
  return fallback;
}

/// Decodes a SQLite integer (`0`/`1`), boolean, or string boolean.
bool decodeBool(Object? raw, {bool fallback = false}) {
  if (raw is bool) return raw;
  if (raw is int) return raw != 0;
  if (raw is String) {
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1') return true;
    if (normalized == 'false' || normalized == '0') return false;
  }
  return fallback;
}

/// Encodes a boolean as a SQLite integer (`1` or `0`).
int encodeBool(bool value) => value ? 1 : 0;

/// Decodes a `List<String>` from either a JSON-encoded string or a [List].
List<String> decodeStringList(Object? raw) {
  if (raw == null) return const [];
  if (raw is List) {
    return List<String>.unmodifiable(raw.map((e) => e.toString()));
  }
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];
    final decoded = jsonDecode(trimmed);
    if (decoded is List) {
      return List<String>.unmodifiable(decoded.map((e) => e.toString()));
    }
  }
  return const [];
}

/// Returns `true` when [a] and [b] have the same length and equal elements.
bool listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
