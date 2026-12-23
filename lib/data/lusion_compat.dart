import 'dart:convert';

/// Helpers for the data formats used by `luci-theme-lusion` helpers.
///
/// These are deliberately pure functions so they can be covered by unit tests
/// without an OpenWrt router.

final RegExp _macPattern = RegExp(r'^[0-9A-F]{2}(:[0-9A-F]{2}){5}$');

String _normalizeMac(String raw) => raw.trim().toUpperCase();

/// Encodes a device remark for `/usr/libexec/lusion-device-names set`.
/// The helper accepts unpadded base64url only and rejects `=` padding.
String encodeLusionDeviceNameToken(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '';
  return base64Url.encode(utf8.encode(trimmed)).replaceAll('=', '');
}

/// Decodes one `base64url(UTF-8)` token from `lusion-device-names`.
String decodeLusionDeviceNameToken(String token) {
  var value = token.trim();
  if (value.isEmpty) return '';
  final mod = value.length % 4;
  if (mod == 1) return '';
  if (mod > 0) value = value.padRight(value.length + (4 - mod), '=');
  try {
    return utf8.decode(base64Url.decode(value)).trim();
  } catch (_) {
    return '';
  }
}

/// Parses `lusion-device-names` output (`MAC base64url-name` per line) into
/// an uppercase-MAC keyed map.
Map<String, String> parseLusionDeviceNames(String stdout) {
  final out = <String, String>{};
  for (final rawLine in stdout.split('\n')) {
    final line = rawLine.replaceAll('\r', '').trim();
    if (line.isEmpty) continue;
    final parts = line.split(RegExp(r'\s+'));
    if (parts.length < 2) continue;
    final mac = _normalizeMac(parts[0]);
    if (!_macPattern.hasMatch(mac)) continue;
    final name = decodeLusionDeviceNameToken(parts[1]);
    if (name.isNotEmpty) out[mac] = name;
  }
  return out;
}

/// Client presence metadata from `/usr/libexec/lusion-clients`.
class LusionClientsMeta {
  /// Lowercase MAC -> bridge port (`lan1`, ...).
  final Map<String, String> ports;

  /// Lowercase MAC -> wireless interface (`wlan0`, ...).
  final Map<String, String> stations;

  /// Lowercase MACs currently considered online by Lusion.
  final Set<String> online;

  /// Lowercase MAC -> neighbour state (`REACHABLE`, `STALE`, ...).
  final Map<String, String> neigh;

  /// Lowercase MAC -> transition timestamps (epoch seconds).
  final Map<String, Map<String, int>> presence;

  /// Whether the helper returned an `online` array at all. When false the
  /// caller should keep its legacy "listed clients are online" assumption.
  final bool hasOnlineSet;

  const LusionClientsMeta({
    this.ports = const {},
    this.stations = const {},
    this.online = const {},
    this.neigh = const {},
    this.presence = const {},
    this.hasOnlineSet = false,
  });

  bool get isEmpty =>
      ports.isEmpty &&
      stations.isEmpty &&
      online.isEmpty &&
      neigh.isEmpty &&
      presence.isEmpty;
}

/// Parses the JSON emitted by `/usr/libexec/lusion-clients`. Returns `null` for
/// malformed JSON so callers can fall back to their old behaviour.
LusionClientsMeta? parseLusionClients(String stdout) {
  final raw = stdout.trim();
  if (raw.isEmpty) return null;
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return null;
  }
  if (decoded is! Map) return null;
  final map = Map<String, dynamic>.from(decoded);
  final rawOnline = map['online'];
  final hasOnlineSet = rawOnline is List;
  final online = <String>{};
  if (rawOnline is List) {
    for (final item in rawOnline) {
      final mac = _normalizeMac(item.toString()).toLowerCase();
      if (_macPattern.hasMatch(mac.toUpperCase())) online.add(mac);
    }
  }
  Map<String, String> parseStringMap(Object? value) {
    final out = <String, String>{};
    if (value is! Map) return out;
    value.forEach((key, val) {
      final mac = _normalizeMac(key.toString()).toLowerCase();
      if (!_macPattern.hasMatch(mac.toUpperCase())) return;
      final text = val == null ? '' : val.toString().trim();
      if (text.isNotEmpty) out[mac] = text;
    });
    return out;
  }

  final presence = <String, Map<String, int>>{};
  final rawPresence = map['presence'];
  if (rawPresence is Map) {
    rawPresence.forEach((key, val) {
      final mac = _normalizeMac(key.toString()).toLowerCase();
      if (!_macPattern.hasMatch(mac.toUpperCase())) return;
      if (val is! Map) return;
      int? readNum(Object? v) {
        if (v is int) return v;
        if (v is num) return v.toInt();
        return int.tryParse(v?.toString() ?? '');
      }

      final onlineAt = readNum(val['online_at']) ?? 0;
      final offlineAt = readNum(val['offline_at']) ?? 0;
      if (onlineAt > 0 || offlineAt > 0) {
        presence[mac] = {'online_at': onlineAt, 'offline_at': offlineAt};
      }
    });
  }

  return LusionClientsMeta(
    ports: parseStringMap(map['ports']),
    stations: parseStringMap(map['stations']),
    online: online,
    neigh: parseStringMap(map['neigh']),
    presence: presence,
    hasOnlineSet: hasOnlineSet,
  );
}