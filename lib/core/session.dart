import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'diagnostics.dart';

/// How long a saved login is kept. The portal itself decides when the ESIA session
/// ends; this only controls how long the WebView keeps its cookies on disk.
const Duration kCookieTtl = Duration(days: 400);

/// One portal/ESIA cookie with every attribute needed to put it back exactly where it
/// was: the WebView treats equal name+domain+path as the same cookie, so keeping them
/// means no duplicate names in the request headers.
class CookieRecord {
  const CookieRecord({
    required this.name,
    required this.value,
    required this.domain,
    required this.path,
    this.expires,
    this.secure = true,
    this.httpOnly = false,
  });

  final String name;
  final String value;
  final String domain;
  final String path;
  final DateTime? expires;
  final bool secure;
  final bool httpOnly;

  /// Cookie identity in the WebView store.
  String get key => '${domain.toLowerCase()}|$path|$name';

  /// Host part without the leading dot of a domain cookie.
  String get host => domain.startsWith('.') ? domain.substring(1) : domain;

  /// URL the cookie belongs to — domain and path decide where it is sent.
  String get url => 'https://$host${path.isEmpty ? '/' : path}';

  bool isExpired(DateTime now) => expires != null && !expires!.isAfter(now);

  bool get hasValue => name.isNotEmpty && value.isNotEmpty;

  CookieRecord pinned(DateTime now) => CookieRecord(
        name: name,
        value: value,
        domain: domain,
        path: path,
        expires: now.add(kCookieTtl),
        secure: secure,
        httpOnly: httpOnly,
      );

  Map<String, dynamic> toJson() => {
        'n': name,
        'v': value,
        'd': domain,
        'p': path,
        'e': expires?.millisecondsSinceEpoch,
        's': secure,
        'h': httpOnly,
      };

  static CookieRecord? fromJson(Map<String, dynamic> j) {
    final name = '${j['n'] ?? ''}';
    final value = '${j['v'] ?? ''}';
    final domain = '${j['d'] ?? ''}';
    if (name.isEmpty || value.isEmpty || domain.isEmpty) return null;
    final e = j['e'];
    return CookieRecord(
      name: name,
      value: value,
      domain: domain,
      path: j['p'] is String && (j['p'] as String).isNotEmpty ? j['p'] as String : '/',
      expires: e is num ? DateTime.fromMillisecondsSinceEpoch(e.toInt()) : null,
      secure: j['s'] != false,
      httpOnly: j['h'] == true,
    );
  }

  static CookieRecord? fromCookie(Cookie c, {required String fallbackHost}) {
    final ms = c.expiresDate;
    final rec = CookieRecord(
      name: c.name,
      value: '${c.value ?? ''}',
      domain: (c.domain ?? '').isNotEmpty ? c.domain! : fallbackHost,
      path: (c.path ?? '').isNotEmpty ? c.path! : '/',
      expires: ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms),
      secure: c.isSecure ?? true,
      httpOnly: c.isHttpOnly ?? false,
    );
    return rec.hasValue ? rec : null;
  }
}

/// Cookies from [saved] that are missing or stale in the live store and must be put
/// back. A cookie that is present and alive in the store is never overwritten: the
/// WebView may already hold a fresher value than the saved copy.
List<CookieRecord> planRestore({
  required List<CookieRecord> saved,
  required List<CookieRecord> current,
  required DateTime now,
}) {
  final live = {for (final c in current) c.key: c};
  final out = <CookieRecord>[];
  for (final s in saved) {
    if (!s.hasValue || s.isExpired(now)) continue;
    final cur = live[s.key];
    if (cur == null || cur.isExpired(now)) out.add(s);
  }
  return out;
}

/// `exp` of a JWT (the portal's `acc_t` is one), or null when the token is opaque.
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

/// Keeps the Госуслуги login alive across app restarts.
///
/// Android drops cookies without an expiry when the WebView process dies, which used
/// to log the user out after every restart. Every portal/ESIA cookie is therefore
/// re-set with a long expiry and kept, with its domain and path, in secure storage;
/// [restore] puts back whatever the WebView store lost. No password is stored.
class SessionVault {
  /// The app keeps one vault for the whole process: the cookie store is global anyway.
  static final SessionVault instance = SessionVault();

  static const _store = FlutterSecureStorage();
  static const _key = 'ms_cookies_v2';

  /// Old flattened name→value copy, read once for people who already signed in.
  static const _legacyKey = 'wv_cookies_v1';

  /// URLs read on every snapshot: the portal itself, its SSO hops and ESIA.
  static const _readUrls = [
    'https://www.gosuslugi.ru/',
    'https://www.gosuslugi.ru/school/feed',
    'https://www.gosuslugi.ru/school/',
    'https://gosuslugi.ru/',
    'https://esia.gosuslugi.ru/',
    'https://esia.gosuslugi.ru/login/',
    'https://esia.gosuslugi.ru/aas/oauth2/ac',
    'https://sso.gosuslugi.ru/',
    'https://lk.gosuslugi.ru/',
  ];

  bool _busy = false;

  /// Cookies the WebView holds right now.
  Future<List<CookieRecord>> snapshot() async {
    final out = <String, CookieRecord>{};
    for (final u in _readUrls) {
      final uri = Uri.parse(u);
      try {
        final list = await CookieManager.instance().getCookies(url: WebUri(u));
        for (final c in list) {
          final rec = CookieRecord.fromCookie(c, fallbackHost: uri.host);
          if (rec != null) out.putIfAbsent(rec.key, () => rec);
        }
      } catch (e) {
        Diagnostics.instance.error('чтение cookie', e);
      }
    }
    return out.values.toList();
  }

  /// Writes cookies back with a long expiry, keeping domain/path/secure/httpOnly.
  Future<int> _write(List<CookieRecord> records, DateTime until) async {
    var n = 0;
    for (final r in records) {
      try {
        final ok = await CookieManager.instance().setCookie(
          url: WebUri(r.url),
          name: r.name,
          value: r.value,
          domain: r.domain,
          path: r.path,
          expiresDate: until.millisecondsSinceEpoch,
          isSecure: r.secure,
          isHttpOnly: r.httpOnly,
        );
        if (ok) n++;
      } catch (e) {
        Diagnostics.instance.error('запись cookie ${r.name}', e);
      }
    }
    return n;
  }

  /// Call after a successful sign-in or silent refresh: pins every cookie so Android
  /// cannot drop it, and keeps a copy for [restore].
  Future<void> save() async {
    if (_busy) return;
    _busy = true;
    try {
      final now = DateTime.now();
      final cookies = await snapshot();
      if (cookies.isEmpty) return;
      final pinned = [for (final c in cookies) c.pinned(now)];
      final n = await _write(pinned, now.add(kCookieTtl));
      await _store.write(
        key: _key,
        value: jsonEncode({
          'at': now.toIso8601String(),
          'cookies': [for (final c in pinned) c.toJson()],
        }),
      );
      Diagnostics.instance.add('Куки входа закреплены: $n из ${cookies.length}');
    } catch (e) {
      Diagnostics.instance.error('сохранение cookie', e);
    } finally {
      _busy = false;
    }
  }

  /// Puts saved cookies back where the WebView store lost or expired them.
  Future<int> restore() async {
    if (_busy) return 0;
    _busy = true;
    try {
      final saved = await load();
      if (saved.isEmpty) return 0;
      final now = DateTime.now();
      final back = planRestore(saved: saved, current: await snapshot(), now: now);
      if (back.isEmpty) return 0;
      final n = await _write(back, now.add(kCookieTtl));
      if (n > 0) Diagnostics.instance.add('Куки входа восстановлены: $n');
      return n;
    } catch (e) {
      Diagnostics.instance.error('восстановление cookie', e);
      return 0;
    } finally {
      _busy = false;
    }
  }

  Future<List<CookieRecord>> load() async {
    for (final key in [_key, _legacyKey]) {
      try {
        final raw = await _store.read(key: key);
        if (raw == null || raw.isEmpty) continue;
        final j = jsonDecode(raw);
        final out = <CookieRecord>[];
        if (j is Map && j['cookies'] is List) {
          for (final item in j['cookies'] as List) {
            if (item is Map) {
              final rec = CookieRecord.fromJson(Map<String, dynamic>.from(item));
              if (rec != null) out.add(rec);
            }
          }
        } else if (j is Map) {
          // v1 shape: {url: {name: value}}
          j.forEach((url, cookies) {
            if (cookies is! Map) return;
            final uri = Uri.tryParse('$url');
            cookies.forEach((name, value) {
              final rec = CookieRecord.fromJson({
                'n': '$name',
                'v': '$value',
                'd': uri?.host ?? 'www.gosuslugi.ru',
                'p': '/',
              });
              if (rec != null) out.add(rec);
            });
          });
        }
        if (out.isNotEmpty) return out;
      } catch (e) {
        Diagnostics.instance.error('чтение сохранённой сессии', e);
      }
    }
    return const [];
  }

  /// Wipes the login completely: saved copy and every portal/ESIA cookie.
  Future<void> clear() async {
    for (final key in [_key, _legacyKey]) {
      try {
        await _store.delete(key: key);
      } catch (_) {}
    }
    try {
      for (final r in await snapshot()) {
        try {
          await CookieManager.instance()
              .deleteCookie(url: WebUri(r.url), name: r.name, domain: r.domain, path: r.path);
        } catch (_) {}
      }
    } catch (e) {
      Diagnostics.instance.error('очистка cookie', e);
    }
  }
}
