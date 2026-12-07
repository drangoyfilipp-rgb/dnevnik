// Session persistence: what has to survive a restart when Android drops the WebView
// cookies, and when the saved copy may (not) overwrite the live store.
import 'dart:convert';

import 'package:dnevnik/core/session.dart';
import 'package:flutter_test/flutter_test.dart';

CookieRecord rec(String name, String value,
        {String domain = 'www.gosuslugi.ru', String path = '/', DateTime? expires, bool httpOnly = false}) =>
    CookieRecord(
      name: name,
      value: value,
      domain: domain,
      path: path,
      expires: expires,
      httpOnly: httpOnly,
    );

String jwt(Map<String, dynamic> payload) {
  String enc(Object j) => base64Url.encode(utf8.encode(jsonEncode(j))).replaceAll('=', '');
  return '${enc({'alg': 'none'})}.${enc(payload)}.sig';
}

void main() {
  group('cookie records', () {
    test('json round trip keeps domain, path, expiry and flags', () {
      final t = DateTime.fromMillisecondsSinceEpoch(1700000000000);
      final back = CookieRecord.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(rec('acc_t', 'v', path: '/school', expires: t, httpOnly: true).toJson())) as Map),
      );
      expect(back, isNotNull);
      expect(back!.name, 'acc_t');
      expect(back.value, 'v');
      expect(back.path, '/school');
      expect(back.expires, t);
      expect(back.httpOnly, isTrue);
    });

    test('identity is name + domain + path, so the WebView sees one cookie', () {
      expect(rec('u', '1').key, rec('u', '2').key);
      expect(rec('u', '1', path: '/school').key, isNot(rec('u', '1').key));
      expect(rec('u', '1', domain: 'esia.gosuslugi.ru').key, isNot(rec('u', '1').key));
    });

    test('a pinned cookie lives for months and keeps its domain', () {
      final now = DateTime(2026, 12, 7);
      final p = rec('ESIA_SESSION', 's', domain: '.esia.gosuslugi.ru', path: '/').pinned(now);
      expect(p.expires, now.add(kCookieTtl));
      expect(p.domain, '.esia.gosuslugi.ru');
      expect(p.url, 'https://esia.gosuslugi.ru/');
    });

    test('empty cookies are not restored and empty json is rejected', () {
      expect(CookieRecord.fromJson({'n': '', 'v': 'x', 'd': 'www.gosuslugi.ru'}), isNull);
      expect(CookieRecord.fromJson({'n': 'a', 'v': '', 'd': 'www.gosuslugi.ru'}), isNull);
      expect(CookieRecord.fromJson({'n': 'a', 'v': '1'}), isNull);
    });
  });

  group('restore plan', () {
    final now = DateTime(2026, 12, 7, 12);
    final alive = now.add(const Duration(days: 10));

    test('cookies lost by the WebView come back', () {
      final plan = planRestore(saved: [rec('sid', '1'), rec('u', '2')], current: [], now: now);
      expect(plan.map((e) => e.name), ['sid', 'u']);
    });

    test('a live store cookie is never overwritten', () {
      final plan = planRestore(
        saved: [rec('acc_t', 'old', expires: alive)],
        current: [rec('acc_t', 'fresh', expires: alive)],
        now: now,
      );
      expect(plan, isEmpty);
    });

    test('an expired store cookie is replaced by the saved one', () {
      final plan = planRestore(
        saved: [rec('acc_t', 'saved', expires: alive)],
        current: [rec('acc_t', 'dead', expires: now.subtract(const Duration(minutes: 1)))],
        now: now,
      );
      expect(plan.single.value, 'saved');
    });

    test('an expired saved cookie is not restored', () {
      final plan = planRestore(
        saved: [rec('acc_t', 'saved', expires: now.subtract(const Duration(days: 1)))],
        current: [],
        now: now,
      );
      expect(plan, isEmpty);
    });

    test('a session cookie (no expiry) is restored', () {
      final plan = planRestore(saved: [rec('ESIA_SESSION', 'x')], current: [], now: now);
      expect(plan.single.name, 'ESIA_SESSION');
    });
  });

  group('jwt expiry', () {
    test('reads exp of a real-shaped token', () {
      final exp = DateTime.utc(2026, 12, 7, 13, 30);
      final t = jwt({'exp': exp.millisecondsSinceEpoch ~/ 1000, 'sub': '1'});
      expect(jwtExpiry(t), exp);
    });

    test('opaque cookie values have no expiry', () {
      expect(jwtExpiry('a1b2c3'), isNull);
      expect(jwtExpiry(null), isNull);
      expect(jwtExpiry(''), isNull);
      expect(jwtExpiry('a.b.c'), isNull);
    });
  });
}
