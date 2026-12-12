import 'dart:convert';
import 'package:dnevnik/core/diagnostics.dart';
import 'package:dnevnik/core/session.dart';
import 'package:dnevnik/core/settings.dart';
import 'package:dnevnik/core/repo.dart';
import 'package:flutter_test/flutter_test.dart';

String jwt(Map<String, dynamic> payload) {
  String enc(Object j) => base64Url.encode(utf8.encode(jsonEncode(j))).replaceAll('=', '');
  return '${enc({'alg': 'none'})}.${enc(payload)}.sig';
}

void main() {
  for (final key in [
    'cookies',
    'ua',
    'ms_cookies',
    'ms_headers',
    'ms_ua',
    'ms_session',
    'ms_cookies_v2',
    'wv_cookies_v1',
  ]) {
    test('migration removes $key without touching PIN', () async {
      final keys = {key, 'pin', 'ms_store.json'};
      await removeLegacyLogin((k) async {
        keys.remove(k);
      });
      expect(keys, {'pin', 'ms_store.json'});
    });
  }
  test('cleanup continues after a failure but reports it', () async {
    final removed = <String>[];
    await expectLater(
      removeLegacyLogin((key) async {
        removed.add(key);
        if (key == 'ua') throw StateError('failed');
      }),
      throwsStateError,
    );
    expect(removed, legacyLoginKeys);
  });
  test('diagnostics never include exception contents', () {
    Diagnostics.instance.error('сеть', StateError('private-test-value'));
    expect(Diagnostics.instance.structureExport(), isNot(contains('private-test-value')));
  });
  test('reset clears in-memory login without platform storage', () async {
    final repo = Repo(AppSettings())..loggedIn = true;
    repo.client.headers['test'] = 'example';
    await repo.resetSession();
    expect(repo.loggedIn, isFalse);
    expect(repo.client.headers, isEmpty);
    expect(repo.client.cookies, isEmpty);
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
