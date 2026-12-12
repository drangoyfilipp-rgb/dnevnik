import 'dart:convert';

/// Only the old login keys, never PIN or diary data.
const legacyLoginKeys = <String>[
  'cookies',
  'ua',
  'ms_cookies',
  'ms_headers',
  'ms_ua',
  'ms_session',
  'ms_cookies_v2',
  'wv_cookies_v1',
];

Future<void> removeLegacyLogin(Future<void> Function(String) remove) async {
  var failed = false;
  for (final key in legacyLoginKeys) {
    try {
      await remove(key);
    } catch (_) {
      failed = true;
    }
  }
  if (failed) throw StateError('Не удалось удалить прежний вход');
}

DateTime? jwtExpiry(String? token) {
  if (token == null) return null;
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
    final j = jsonDecode(payload);
    if (j is! Map) return null;
    final exp = j['exp'];
    if (exp is! num) return null;
    return DateTime.fromMillisecondsSinceEpoch((exp * 1000).round(), isUtc: true);
  } catch (_) {
    return null;
  }
}
