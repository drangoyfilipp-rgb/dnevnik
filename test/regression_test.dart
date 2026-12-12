import 'package:dnevnik/core/web_session.dart';
import 'dart:convert';
import 'package:dnevnik/core/bridge.dart';
import 'package:dnevnik/ui/widgets.dart' show lessonIsNow;
import 'dart:io';
import 'package:dnevnik/core/attachments.dart';
import 'dart:async';
import 'package:dnevnik/core/net.dart';
import 'package:dnevnik/core/repo.dart';
import 'package:dnevnik/core/settings.dart';
import 'package:dnevnik/core/models.dart';
import 'package:dnevnik/core/myschool.dart';
import 'package:flutter_test/flutter_test.dart';
import 'portal_fixtures.dart';

class DeferredClient extends MsClient {
  final result = Completer<MsResponse>();
  @override
  bool get hasAccessCookie => true;
  @override
  Future<MsResponse> json(String method, String path, {Object? body}) => result.future;
}

class TestTransport extends MsClient {
  final requests = <Map<String, dynamic>>[];
  @override
  bool get hasAccessCookie => true;
  @override
  Future<MsResponse> json(String method, String path, {Object? body}) async {
    final list = DatamartStore.itemsIn(body);
    requests.addAll(list);
    return MsResponse(200, [
      for (final entry in list) dm(entry['obj_type'], entry['interval_id'], [], status: 'actual'),
    ], 1);
  }
}

class OfflineTransport extends MsClient {
  int attempts = 0;
  int probes = 0;
  @override
  bool get hasAccessCookie => true;
  @override
  Future<MsResponse> json(String method, String path, {Object? body}) async {
    attempts++;
    throw const SocketException('offline');
  }

  @override
  Future<bool> probe() async {
    probes++;
    return false;
  }
}

void main() {
  test('P1: failed extra marks survive cache and retry without a web template', () {
    final now = DateTime(2026, 11, 23);
    final store = DatamartStore();
    final error = dm('student_marks', '2', [], status: 'error');
    expect(store.applyResponse([error], now: now).successful, 0);
    final restored = DatamartStore.fromJson(store.toJson());
    expect(restored.buildRequests(now: now), isEmpty);
    expect(restored.buildRequests(now: now.add(const Duration(hours: 12))), isNotEmpty);
    restored.retryWeekly();
    expect(restored.buildRequests(now: now).single.single['obj_type'], 'student_marks');
    final data = dm('student_marks', '2', [mark('m', '2026-11-23', 'Физика', '5')]);
    restored.applyResponse([data]);
    expect(restored.failedProbes, isEmpty);
    final mixed = restored.applyResponse([error, dm('student_lessons', '2', [])]);
    expect(mixed.successful, 1);
    expect(buildDiary(restored).subjects.single.marks.single.value, '5');
  });
  test('P1: selected weeks include last week, no duplicate or future', () {
    final p = StudyPeriod(id: 'x', label: 'I', start: DateTime(2026, 11, 17), end: DateTime(2026, 12, 30));
    expect(gradeMondays([p, p], DateTime(2026, 11, 24)), [DateTime(2026, 11, 23), DateTime(2026, 11, 16)]);
  });
  test('P2: cold cache allows reading, not a signed-in session', () async {
    final first = Repo(AppSettings());
    first.store.applyResponse([
      dm('student_marks', '7', [mark('a', '2026-11-17', 'Химия', '4')]),
    ]);
    final cold = Repo(AppSettings())..store = DatamartStore.fromJson(first.store.toJson());
    cold.reloadFromStore();
    cold.onResume();
    await cold.refreshAll();
    expect(cold.canReadDiary, isTrue);
    expect(cold.loggedIn, isFalse);
    expect(cold.busy, isFalse);
    expect(cold.grades!.subjects.single.subject, 'Химия');
  });
  test('P2: stale response cannot change offline data after reset', () async {
    final http = DeferredClient();
    final repo = Repo(AppSettings(), transport: http)..loggedIn = true;
    repo.store.applyResponse([
      dm('student_marks', '1', [mark('x', '2026-11-17', 'Алгебра', '5')]),
    ]);
    repo.reloadFromStore();
    final old = repo.refreshAll();
    expect(repo.busy, isTrue);
    await repo.resetSession();
    http.result.complete(MsResponse(200, [dm('student_marks', '1', [])], 1));
    await old;
    expect(repo.grades!.subjects.single.marks.single.value, '5');
    expect(repo.store.objectsOf('student_marks'), hasLength(1));
    expect(repo.loggedIn, isFalse);
    expect(repo.offline, isTrue);
    expect(repo.lastSync, isNull);
  });
  test('different files with the same visible name and cancellation', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final files = await Future.wait([
      for (final i in [2, 3]) saveAttachment(dir, 'Лист.pdf', Stream.value([i])),
    ]);
    expect(files[0].path, isNot(files[1].path));
    expect(await files.first.readAsBytes(), [2]);
    expect(await files.last.readAsBytes(), [3]);
    await expectLater(saveAttachment(dir, 'Лист.pdf', Stream.value([3]), expected: 5), throwsFormatException);
    expect(await dir.list().length, 2);
  });
  test('logout removes app downloads and index but not unrelated files', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final files = Directory('${dir.path}/Файлы');
    await saveAttachment(files, 'd.txt', Stream.value([2]));
    final index = await File('${dir.path}/files.json').create();
    final other = await File('${dir.path}/keep').create();
    await FileIndex.clear(dir, files);
    expect(await files.exists(), isFalse);
    expect(await index.exists(), isFalse);
    expect(await other.exists(), isTrue);
  });
  test('a different student must never be merged into a cached diary', () async {
    final repo = Repo(AppSettings());
    final row = dm('student_marks', '2', [mark('m', '2026-11-12', 'Литература', '5')]);
    repo.store.applyResponse([row]);
    expect(repo.store.acceptsStudent([row]), isTrue);
    expect(
      repo.store.acceptsStudent([
        {...row, 'student_id': 'other'},
      ]),
      isFalse,
    );
    await repo.resetSession();
    expect(repo.hasDiary, isTrue);
    await repo.logout();
    expect(repo.canReadDiary, isFalse);
    expect(
      repo.store.acceptsStudent([
        {...row, 'student_id': 'other'},
      ]),
      isTrue,
    );
  });
  test('forced refresh includes selected distant week exactly once', () async {
    final http = TestTransport();
    final repo = Repo(AppSettings(), transport: http)..loggedIn = true;
    final now = DateTime.now();
    final mon = DateTime(now.year, now.month, now.day - now.weekday + 1);
    String date(int weeks) => mon.add(Duration(days: 7 * weeks)).toIso8601String().substring(0, 10);
    repo.store.applyResponse([
      for (final i in [0, 1]) dm('student_lessons', '${2651 + i}', [lesson('a$i', date(i), 'Труд')]),
    ]);
    repo.reloadFromStore();
    await repo.loadWeek(-23, force: true);
    expect(
      http.requests.where((i) => i['obj_type'] == 'student_lessons' && i['interval_id'] == '2628'),
      hasLength(1),
    );
  });
  testWidgets('backoff, pause and duplicate resume', (t) async {
    final net = OfflineTransport();
    final repo = Repo(AppSettings(), transport: net)..loggedIn = true;
    addTearDown(repo.dispose);
    repo.store.applyResponse([dm('student_lessons', '123', [])]);
    await repo.refreshAll();
    expect(repo.offline, isTrue);
    await t.pump(const Duration(seconds: 30));
    expect(net.probes, 1);
    await t.pump(const Duration(seconds: 31));
    expect(net.probes, 1);
    repo.onPause();
    await t.pump(const Duration(hours: 4));
    expect(net.probes, 1);
    expect(net.attempts, 1);
    repo.onResume();
    repo.onResume();
    await t.pump();
    expect(net.attempts, 2);
    repo.onPause();
  });
  test('invalid templates, recent history and empty finals are not resent on every sync', () {
    final now = DateTime(2026, 11, 17);
    final store = DatamartStore()
      ..learnRequest([
        {'student_id': sid, 'obj_type': 'student_marks'},
        {'student_id': '', 'obj_type': 'student_lessons', 'interval_id': '8'},
      ])
      ..applyResponse([
        dm('student_lessons', '8', [lesson('h', '2026-09-01', 'Биология')]),
        dm('student_pmarks', '2026', []),
        dm('student_marks', '15', [mark('t', '2026-11-17', 'География', '5')]),
      ], now: now);
    expect(store.buildRequests(recentOnly: true, now: now).single.single['interval_id'], '15');
    expect(store.buildRequests(now: now).single, hasLength(2));
    expect(store.buildRequests(recentOnly: true, now: now.add(const Duration(days: 2))).single, hasLength(2));
  });
  test('only the current day and half-open time interval can be live', () {
    final d = DateTime(2026, 11, 16, 9);
    for (final shift in [-1, 0, 1]) {
      expect(lessonIsNow(d.add(Duration(days: shift)), '09:00–09:45', now: d), shift == 0);
    }
    expect(lessonIsNow(d, '09:00-09:45', now: d.add(const Duration(minutes: 45))), isFalse);
    expect(lessonIsNow(d, '', now: d), isFalse);
  });
  test('large response and background diary agree with small synchronous path', () async {
    final data = [
      dm('student_marks', '1', [for (var i = 0; i < 400; i++) mark('id$i', '2026-11-17', 'Алгебра', '5')]),
    ];
    final text = jsonEncode(data);
    expect(text.length, greaterThan(48 * 1024));
    final parsed = await decodeResponse(text);
    final event = await WebCapture.parseAsync(jsonEncode({'m': 'POST', 'u': '/v1/datamart', 't': text}));
    expect(identical(event!.responseJson, event.responseJson), isTrue);
    expect(event.responseJson, parsed);
    final store = DatamartStore()..applyResponse(parsed);
    final result = await deriveDiary(store, []);
    expect(result.subjects.single.marks.length, 400);
    expect(result.subjects.single.computedAverage, buildDiary(store).subjects.single.computedAverage);
  });
  test('P2: reset with real disk cache, cold init, offline read and fresh sign-in', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final first = Repo(AppSettings());
    final next = Repo(AppSettings());
    addTearDown(first.dispose);
    addTearDown(next.dispose);
    var cleanups = 0;
    Future<void> purge() async {
      cleanups++;
    }

    first.store.applyResponse([
      dm('student_marks', '2', [mark('b', '2026-11-12', 'Литература', '5')]),
    ]);
    final file = File('${dir.path}/ms_store.json');
    await file.writeAsString(jsonEncode({'store': first.store.toJson(), 'lastSync': '2026-11-12T10:00:00'}));
    first.loggedIn = true;
    await clearWebSession(first, purge: purge);
    await next.init(cacheRoot: dir, clearLogin: purge);
    expect(cleanups, 2);
    expect(next.loggedIn, isFalse);
    expect(next.canReadDiary, isTrue);
    expect(next.offline, isTrue);
    expect(next.grades!.subjects.single.subject, 'Литература');
    await next.saveSession({}, null);
    expect(next.loggedIn, isFalse);
    await next.saveSession({'acc_t': 'local-placeholder'}, null);
    expect(next.loggedIn, isTrue);
    expect(next.offline, isFalse);
    expect(await file.readAsString(), isNot(contains('local-placeholder')));
    await expectLater(
      clearWebSession(
        next,
        purge: () async {
          throw StateError('plugin failed');
        },
      ),
      throwsStateError,
    );
    expect(next.loggedIn, isFalse);
    expect(next.hasDiary, isTrue);
  });
  test('request cache strips arbitrary properties including legacy templates', () {
    final entry = {'obj_type': 'student_marks', 'student_id': sid, 'interval_id': '3', 'unrelated': 'discard-me'};
    final store = DatamartStore()..learnRequest([entry]);
    expect(jsonEncode(store.toJson()), isNot(contains('discard-me')));
    final restored = DatamartStore.fromJson({
      'requests': [
        [entry],
      ],
    });
    expect(restored.requests.single.single, hasLength(3));
  });
  test('P1: no successful result means no new last sync', () async {
    final http = DeferredClient();
    final repo = Repo(AppSettings(), transport: http)..loggedIn = true;
    final old = DateTime(2026, 11, 14);
    repo.lastSync = old;
    repo.store.applyResponse([
      dm('student_marks', '2', [mark('m', '2026-11-12', 'Литература', '5')]),
    ]);
    http.result.complete(MsResponse(200, [dm('student_marks', '2', [], status: 'error')], 1));
    await repo.refreshAll(retryFailed: true);
    expect(repo.lastSync, old);
    expect(repo.grades!.subjects.single.marks.single.value, '5');
    expect(repo.store.marksFailed, isTrue);
  });
  test('different pupil response leaves the first offline diary unchanged', () async {
    final repo = Repo(AppSettings())..loggedIn = true;
    repo.store.applyResponse([
      dm('student_marks', '2', [mark('m', '2026-11-12', 'Литература', '5')]),
    ]);
    repo.onWebCapture(
      WebCapture(
        'POST',
        '/v1/datamart',
        null,
        {},
        200,
        jsonEncode([
          {...dm('student_marks', '2', []), 'student_id': 'another'},
        ]),
      ),
    );
    expect(repo.studentMismatch, isTrue);
    expect(repo.loggedIn, isFalse);
    expect(repo.hasDiary, isTrue);
    await repo.resetSession();
    expect(repo.studentMismatch, isFalse);
  });
}
