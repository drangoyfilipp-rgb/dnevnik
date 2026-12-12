import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'attachments.dart';
import 'bridge.dart';
import 'diagnostics.dart';
import 'models.dart';
import 'myschool.dart';
import 'net.dart';
import 'session.dart';
import 'settings.dart';
import 'util.dart';

import 'web_session.dart' show clearBrowserData;

/// Request headers never copied from the web app (the client sets its own).
const _skipHeaders = {
  'cookie',
  'content-type',
  'content-length',
  'user-agent',
  'accept',
  'accept-language',
  'accept-encoding',
  'host',
  'origin',
  'referer',
  'connection',
};

typedef _DiaryInput = (DatamartStore, List<String>);
DiaryData _build(_DiaryInput input) => buildDiary(input.$1, bells: input.$2);
String _encodeCache((DatamartStore, DateTime?) input) =>
    jsonEncode({'store': input.$1.toJson(), 'lastSync': input.$2?.toIso8601String()});
(DatamartStore, DateTime?) _readCache(String text) {
  final j = jsonDecode(text) as Map<String, dynamic>;
  return (
    DatamartStore.fromJson(Map<String, dynamic>.from(j['store'] as Map? ?? const {})),
    DateTime.tryParse(j['lastSync'] as String? ?? ''),
  );
}

Future<DiaryData> deriveDiary(DatamartStore store, List<String> bells) async {
  final size = store.entries.values.fold<int>(0, (n, e) => n + e.objects.length);
  return size < 200 ? buildDiary(store, bells: bells) : compute(_build, (store, bells));
}

class Repo extends ChangeNotifier {
  Repo(this.settings, {MsClient? transport}) : client = transport ?? MsClient() {
    Bridge.onCapture = onWebCapture;
    _bells = List.of(settings.bells);
    settings.addListener(_settingsChanged);
  }

  void _settingsChanged() {
    if (settings.bells.join('|') != _bells.join('|')) {
      _bells = List.of(settings.bells);
      _deferDerive();
    }
  }

  List<String> _bells = const [];

  /// Main attestation periods (четверти) of the current class, sorted.
  List<StudyPeriod> periods = const [];

  /// Lesson times come from the user's bell schedule (the portal has none).
  bool timesFromBells = false;

  final AppSettings settings;
  MsClient client;
  DatamartStore store = DatamartStore();
  Map<String, Week> weeks = {};
  GradesPage? grades;
  FinalsTable? finals;
  bool _differentStudent = false;
  void _rejectStudent() {
    _differentStudent = true;
    client.cookies.clear();
    client.headers.clear();
    client = MsClient();
    loggedIn = false;
    offline = hasDiary;
    busy = false;
    _refreshing = null;
    _stopProbe();
    sessionExpired = true;
    lastError = 'Другой ученик. Для смены удалите прежний дневник в разделе «Ещё».';
    notifyListeners();
  }

  bool loggedIn = false;
  bool get hasDiary => !store.isEmpty;
  bool get studentMismatch => _differentStudent;
  bool get canReadDiary => loggedIn || hasDiary;
  bool sessionExpired = false;
  bool busy = false;
  bool offline = false;
  String? lastError;
  DateTime? lastSync;
  Directory? _dir;
  Future<void>? _refreshing;
  Timer? _probe;
  bool _visible = true;
  int _delay = 30;
  bool get _canSync => _visible && loggedIn && !sessionExpired && !_differentStudent;
  Timer? _saveTimer;
  DateTime? sessionUntil;

  static String key(DateTime monday) => weekKey(monday);

  Future<void> init({Directory? cacheRoot, Future<void> Function()? clearLogin}) async {
    _dir = cacheRoot ?? await getApplicationSupportDirectory();
    final cleanup = (clearLogin ?? clearBrowserData)().catchError((Object e) {
      Diagnostics.instance.error('очистка прежнего входа', e);
    });
    await _loadCache();
    await _deriveAsync();
    await cleanup;
    loggedIn = false;
    offline = hasDiary;
  }

  File get _cacheFile => File('${_dir!.path}/ms_store.json');

  Future<void> _loadCache() async {
    try {
      if (!await _cacheFile.exists()) return;
      final text = await _cacheFile.readAsString();
      final result = text.length < 48 * 1024 ? _readCache(text) : await compute(_readCache, text);
      store = result.$1;
      lastSync = result.$2;
    } catch (e) {
      Diagnostics.instance.error('кэш', e);
    }
  }

  Future<void> _writes = Future.value();
  Future<void> _saveCache() => _writes = _writes.then((_) => _writeCache());
  Future<void> _writeCache() async {
    if (_dir == null) return;
    _saveTimer?.cancel();
    try {
      final encoded = await compute(_encodeCache, (store, lastSync));
      final tmp = File('${_cacheFile.path}.tmp');
      await tmp.writeAsString(encoded, flush: true);
      await tmp.rename(_cacheFile.path);
    } catch (e) {
      Diagnostics.instance.error('кэш', e);
    }
  }

  void _scheduleSave() {
    if (_dir == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _saveCache);
  }

  String get sessionInfo {
    if (!loggedIn) return 'Входа нет';
    if (sessionExpired) return 'Нужен повторный вход';
    return 'Вход до завершения приложения';
  }

  int _revision = 0;
  Timer? _deriveTimer;
  void _deferDerive() {
    _revision++;
    _deriveTimer?.cancel();
    _deriveTimer = Timer(const Duration(milliseconds: 100), () async {
      if (await _deriveAsync()) notifyListeners();
    });
  }

  Future<bool> _deriveAsync() async {
    _deriveTimer?.cancel();
    final revision = ++_revision;
    try {
      final data = await deriveDiary(store, List<String>.of(settings.bells));
      if (revision != _revision) return false;
      _publish(data);
      return true;
    } catch (e) {
      Diagnostics.instance.error('разбор данных', e);
      return false;
    }
  }

  void _derive() {
    _revision++;
    _deriveTimer?.cancel();
    _publish(buildDiary(store, bells: settings.bells));
  }

  void _publish(DiaryData data) {
    periods = data.periods;
    timesFromBells = data.timesFromBells;
    weeks = data.weeks(lastSync ?? store.lastUpdated ?? DateTime.now());
    grades = data.subjects.isEmpty
        ? null
        : GradesPage(subjects: data.subjects, fetchedAt: lastSync ?? DateTime.now());
    finals = data.finals;
  }

  /// Re-derives the diary from [store] (tests, settings changes).
  void reloadFromStore() {
    _derive();
    notifyListeners();
  }

  /// Login state lives only in memory.
  Future<void> saveSession(Map<String, String> cookies, String? ua) async {
    if (_differentStudent || (cookies['acc_t'] ?? '').isEmpty) return;
    client.cookies
      ..clear()
      ..addAll(cookies);
    if (ua != null && ua.isNotEmpty) client.userAgent = ua;
    sessionUntil = jwtExpiry(cookies['acc_t']) ?? sessionUntil;
    loggedIn = true;
    offline = false;
    sessionExpired = false;
    Diagnostics.instance.add('Вход выполнен');
    notifyListeners();
  }

  /// Every /api/myschool/ call of the official web app (visible portal only).
  void onWebCapture(WebCapture c) {
    if (_differentStudent) return;
    if (c.isDatamart && !store.acceptsStudent([c.requestJson, c.responseJson])) {
      _rejectStudent();
      return;
    }
    c.headers.forEach((k, v) {
      final lk = k.toLowerCase();
      if (_skipHeaders.contains(lk) || lk.startsWith('sec-')) return;
      if (client.headers[lk] != v) {
        client.headers[lk] = v;
      }
    });
    if (c.path.contains('/auth/student') && c.status == 200) {
      final next = DatamartStore()..learnStudent(c.responseJson);
      if (store.requestStudentId != null && next.studentId != null && next.studentId != store.requestStudentId) {
        _rejectStudent();
        return;
      }
      store.learnStudent(c.responseJson);
    }
    if (c.path.contains('/current_year') && c.status == 200) {
      final y = c.responseJson;
      if (y is Map && y['current_year'] != null) store.currentYear = '${y['current_year']}';
    }
    if (c.isDatamart) {
      store.learnRequest(c.requestJson);
      final j = c.responseJson;
      if (c.status >= 200 && c.status < 300 && j != null) {
        final r = store.applyResponse(j, ourRequest: false);
        if (r.successful > 0) {
          lastSync = DateTime.now();
          offline = false;
          sessionExpired = false;
          lastError = null;
          _deferDerive();
        }
      }
      _scheduleSave();
    }
  }

  /// Сбрасывает только состояние в памяти. Очистка WebView и старых ключей — clearWebSession.
  /// Дневник и офлайн-кэш остаются — в отличие от [logout].
  Future<void> resetSession() async {
    client.cookies.clear();
    client.headers.clear();
    client = MsClient();
    _differentStudent = false;
    _loadingGrades = null;
    selectedWeek = 0;
    _weekLoads.clear();
    _gradeSelection++;
    selectedPeriod = null;
    includeYear = false;
    busy = false;
    _refreshing = null;
    sessionUntil = null;
    loggedIn = false;
    sessionExpired = false;
    offline = hasDiary;
    lastError = null;
    _stopProbe();
    notifyListeners();
  }

  Future<void> logout() async {
    await resetSession();
    _revision++;
    _deriveTimer?.cancel();
    _saveTimer?.cancel();
    await _writes;
    if (_dir != null) {
      await FileIndex.clear(_dir!, await filesDir());
      for (final file in [_cacheFile, File('${_cacheFile.path}.tmp')]) {
        if (await file.exists()) await file.delete();
      }
    }
    periods = const [];
    timesFromBells = false;
    store = DatamartStore();
    weeks = {};
    _dayCache = const [];
    _daySource = null;
    grades = null;
    finals = null;
    lastSync = null;
    loggedIn = false;
    sessionExpired = false;
    offline = false;
    _stopProbe();
    notifyListeners();
  }

  void markSessionExpired() {
    sessionExpired = true;
    notifyListeners();
  }

  Week? weekAt(int delta) {
    final m = mondayOf(DateTime.now()).add(Duration(days: 7 * delta));
    return weeks[key(m)];
  }

  bool get _stale => lastSync == null || DateTime.now().difference(lastSync!).inMinutes >= 15;

  // ───────────────────────── sync ─────────────────────────

  Future<void> refreshAll({bool retryFailed = false}) {
    if (!_canSync) return Future.value();
    if (retryFailed && _refreshing == null) store.retryWeekly();
    final origin = client;
    return _refreshing ??= _refresh(retryFailed).whenComplete(() {
      if (identical(origin, client)) _refreshing = null;
    });
  }

  Future<void> _refresh(bool manual) async {
    final origin = client;
    busy = true;
    notifyListeners();
    try {
      await _syncOnce(manual);
      if (origin != client || _differentStudent || !_visible) return;
      offline = false;
      lastError = store.marksFailed ? 'Не все оценки обновились.' : null;
      _stopProbe();
    } catch (e, st) {
      if (origin != client) return;
      if (e is SessionExpired) {
        _expired();
      } else if (isOfflineError(e)) {
        if (!offline) Diagnostics.instance.add('Нет сети: показываю сохранённые данные');
        offline = true;
        lastError = null;
        _startProbe();
      } else {
        lastError = e is SessionExpired ? null : 'Не удалось обновить дневник.';
        Diagnostics.instance.error('обновление', '$e\n${st.toString().split('\n').take(3).join('\n')}');
      }
    } finally {
      if (origin == client) {
        busy = false;
        await _deriveAsync();
        await _saveCache();
        notifyListeners();
      }
    }
  }

  Future<void> _syncOnce(bool manual) async {
    final origin = client;
    if (!client.hasAccessCookie) {
      _expired();
      return;
    }
    try {
      await _replay(manual);
    } on SessionExpired {
      if (origin == client) _expired();
    }
  }

  void _expired() {
    if (!sessionExpired) Diagnostics.instance.add('Нужен вход: сессия Госуслуг закончилась');
    sessionExpired = true;
  }

  Future<void> _replay(bool manual) async {
    final origin = client;
    final bodies = store.buildRequests(recentOnly: !manual);
    if (bodies.isEmpty && !manual && hasDiary) return;
    var items = 0;
    for (final body in bodies) {
      if (!_canSync || origin != client) return;
      final r = await client.json('POST', kMsDatamartPath, body: body);
      if (origin != client) return;
      if (!store.acceptsStudent([r.json])) {
        _rejectStudent();
        return;
      }
      final a = store.applyResponse(r.json, ourRequest: true);
      items += a.successful;
      if (a.errors.isNotEmpty) Diagnostics.instance.add('datamart: ошибок ${a.errors.length}');
    }
    if (!_canSync || origin != client) return;
    if (items == 0) throw StateError('datamart ответил без данных');
    lastSync = DateTime.now();
    sessionExpired = false;
    await _extras();
  }

  /// Fetch current/next week and up to two finals. Period marks load on demand.
  Future<void> _extras() async {
    final origin = client;
    try {
      final now = DateTime.now();
      final mon = mondayOf(now);
      await _fetchWeeks([mon, mon.add(const Duration(days: 7))]);
    } catch (e) {
      if (e is SessionExpired || isOfflineError(e)) rethrow;
      Diagnostics.instance.add('доп. недели: ${e.runtimeType}');
    }
    if (!_canSync || origin != client) return;
    for (final item in store.finalProbes(max: 2)) {
      if (!_canSync || origin != client) return;
      final k = '${item['obj_type']}|${item['interval_id']}';
      try {
        final r = await client.json('POST', kMsDatamartPath, body: [item]);
        if (origin != client) return;
        if (!store.acceptsStudent([r.json])) {
          _rejectStudent();
          return;
        }
        final a = store.applyResponse(r.json, ourRequest: true);
        if (a.successful == 0 ||
            a.errors.isNotEmpty ||
            !store.entriesOf(item['obj_type'] as String).any((e) => e.objects.isNotEmpty)) {
          if (origin != client) return;
          store.failedProbes[k] = DateTime.now().toIso8601String();
        } else {
          Diagnostics.instance.add('Итоговые: ${item['obj_type']} отвечает (${a.objects} об.)');
        }
      } on HttpFailure catch (e) {
        if (origin != client) return;
        store.failedProbes[k] = DateTime.now().toIso8601String();
        Diagnostics.instance.add('Итоговые: ${item['obj_type']} → ${e.status}');
      } on NotJson {
        if (origin != client) return;
        store.failedProbes[k] = DateTime.now().toIso8601String();
      } catch (e) {
        if (e is SessionExpired || isOfflineError(e)) rethrow;
        Diagnostics.instance.add('Итоговые: ${e.runtimeType}');
        break;
      }
    }
  }

  /// Asks lessons/homework/marks for the weeks starting [mondays] that are not stored yet,
  /// using the web app's week numbering (learned). Returns true when something was asked.
  Future<bool> _fetchWeeks(List<DateTime> mondays, {int max = 6, List<String> types = kWeeklyObjTypes}) async {
    final origin = client;
    final model = store.weekModel;
    final sid = store.requestStudentId;
    if (model == null || sid == null || sid.isEmpty) return false;
    final items = <Map<String, dynamic>>[];
    for (final mon in mondays) {
      final iid = model.idFor(mon);
      for (final t in types) {
        final entry = store.entries[DatamartStore.keyOf(t, sid, iid)];
        if (entry != null && entry.status != 'error') continue;
        if (store.coolingDown(t, iid, DateTime.now())) continue;
        items.add({'interval_id': iid, 'obj_type': t, 'student_id': sid, 'hash': null});
      }
      if (items.length >= max * types.length) break;
    }
    if (items.isEmpty) return false;
    for (var i = 0; i < items.length; i += 9) {
      if (!_canSync || origin != client) return false;
      final chunk = items.sublist(i, i + 9 > items.length ? items.length : i + 9);
      try {
        final r = await client.json('POST', kMsDatamartPath, body: chunk);
        if (origin != client) return false;
        if (!store.acceptsStudent([r.json])) {
          _rejectStudent();
          return false;
        }
        store.applyResponse(r.json, ourRequest: true);
      } on HttpFailure catch (e) {
        if (origin != client) return false;
        final when = DateTime.now().toIso8601String();
        for (final it in chunk) {
          store.failedProbes['${it['obj_type']}|${it['interval_id']}'] = when;
        }
        Diagnostics.instance.add('Недели по модели (${model.describe()}) → ${e.status}');
        break;
      }
    }
    _scheduleSave();
    return true;
  }

  void _startProbe() {
    if (!_canSync || _probe != null) return;
    _probe = Timer(Duration(seconds: _delay), () async {
      _probe = null;
      if (!_canSync || !offline) return;
      final origin = client;
      if (!busy && await origin.probe()) {
        if (origin != client || !_canSync || !offline) return;
        await refreshAll();
      } else if (origin == client && offline && _canSync) {
        _delay = (_delay * 2).clamp(30, 300);
        _startProbe();
      }
    });
  }

  void _stopProbe() {
    _probe?.cancel();
    _probe = null;
    _delay = 30;
  }

  void onPause() {
    _visible = false;
    _stopProbe();
    if (_saveTimer?.isActive ?? false) unawaited(_saveCache());
  }

  void onResume() {
    _visible = true;
    if (_canSync && (offline || _stale)) unawaited(refreshAll());
  }

  @override
  void dispose() {
    _visible = false;
    _stopProbe();
    _saveTimer?.cancel();
    _revision++;
    _deriveTimer?.cancel();
    settings.removeListener(_settingsChanged);
    if (Bridge.onCapture == onWebCapture) Bridge.onCapture = null;
    super.dispose();
  }

  int selectedWeek = 0;
  final _weekLoads = <int, Future<void>>{};

  /// Loads the week [delta] weeks from now (0 = this week) — from the cache, refreshing when stale.
  Future<Week?> loadWeek(int delta, {bool force = false}) async {
    selectedWeek = delta;
    final origin = client;
    if (!_canSync || (offline && !force)) return weekAt(delta);
    if (force || _stale) {
      await refreshAll(retryFailed: force);
    } else if (_refreshing != null) {
      await _refreshing;
    }
    if (origin == client && !offline && !sessionExpired && selectedWeek == delta && weekAt(delta) == null) {
      await _weekLoads.putIfAbsent(
        delta,
        () => _fetchShiftedWeek(delta).whenComplete(() {
          if (origin == client) _weekLoads.remove(delta);
        }),
      );
    }
    return weekAt(delta);
  }

  /// A week the web app never asked: ask it with the learned week numbering.
  Future<void> _fetchShiftedWeek(int delta) async {
    final target = mondayOf(DateTime.now()).add(Duration(days: 7 * delta));
    final origin = client;
    busy = true;
    notifyListeners();
    try {
      if (await _fetchWeeks([target])) {
        await _deriveAsync();
      }
    } catch (e) {
      if (origin != client) return;
      if (e is SessionExpired) {
        _expired();
      } else if (isOfflineError(e)) {
        offline = true;
        _startProbe();
      } else {
        Diagnostics.instance.error('неделя $delta', e);
      }
    } finally {
      if (origin == client) {
        busy = false;
        notifyListeners();
      }
    }
  }

  int _gradeSelection = 0;
  Future<void>? _loadingGrades;
  bool get loadingGrades => _loadingGrades != null;
  StudyPeriod? selectedPeriod;
  bool includeYear = false;

  Future<void> loadGrades({StudyPeriod? period, bool year = false, bool manual = false}) async {
    selectedPeriod = period;
    includeYear = year;
    final ticket = ++_gradeSelection;
    if (!_canSync || (offline && !manual)) return;
    await _loadingGrades;
    if (ticket != _gradeSelection || !_canSync) return;
    final pending = _refreshing;
    if (pending != null) await pending;
    if (ticket != _gradeSelection || !_canSync) return;
    if (manual || (pending == null && (_stale || (grades == null && store.weekModel == null)))) {
      await refreshAll(retryFailed: manual);
    }
    if (ticket != _gradeSelection || !_canSync || offline) return;
    final now = DateTime.now();
    final current = period ?? periodAt(periods, now);
    final weeks = gradeMondays(year ? periods : [?current], now);
    if (weeks.isEmpty) return;
    if (store.weekModel == null) return;
    final job = _loadingGrades = _loadMissingMarks(weeks);
    if (grades == null) notifyListeners();
    try {
      await job;
    } finally {
      if (identical(_loadingGrades, job)) {
        _loadingGrades = null;
        if (grades == null) notifyListeners();
      }
    }
  }

  Future<void> _loadMissingMarks(List<DateTime> weeks) async {
    final origin = client;
    try {
      if (await _fetchWeeks(weeks, max: 54, types: const ['student_marks'])) {
        if (!await _deriveAsync() || origin != client) return;
        if (store.marksFailed) lastError = 'Не все оценки обновились.';
        notifyListeners();
      }
    } catch (e) {
      if (origin != client) return;
      if (e is SessionExpired) {
        _expired();
      } else if (isOfflineError(e)) {
        offline = true;
        _startProbe();
      } else {
        lastError = 'Не все оценки обновились.';
      }
      notifyListeners();
    }
  }

  Future<void> refreshGrades() => loadGrades(period: selectedPeriod, year: includeYear, manual: true);

  Future<void> loadFinals() => loadWeek(0);

  /// Marks collected from the diary weeks in the cache (fallback for «Оценки»).
  List<SubjectMarks> marksFromDiary() {
    final by = <String, List<Mark>>{};
    for (final w in weeks.values) {
      for (final d in w.days) {
        for (final l in d.lessons) {
          for (final m in l.marks) {
            by.putIfAbsent(l.subject, () => []).add(m);
          }
        }
      }
    }
    final list = by.entries.map((e) {
      final marks = e.value..sort((a, b) => (a.date ?? DateTime(0)).compareTo(b.date ?? DateTime(0)));
      return SubjectMarks(subject: e.key, marks: marks);
    }).toList()..sort((a, b) => a.subject.compareTo(b.subject));
    return list;
  }

  List<Mark> recentMarks({int days = 14}) {
    final since = DateTime.now().subtract(Duration(days: days));
    final out = <Mark>[];
    for (final s in grades?.subjects ?? marksFromDiary()) {
      out.addAll(s.marks.where((m) => m.date != null && m.date!.isAfter(since)));
    }
    out.sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
    return out;
  }

  /// All days from the cache, sorted.
  Map<String, Week>? _daySource;
  List<Day> _dayCache = const [];
  List<Day> allDays() {
    if (identical(_daySource, weeks)) return _dayCache;
    final list = <Day>[];
    for (final w in weeks.values) {
      list.addAll(w.days);
    }
    list.sort((a, b) => a.date.compareTo(b.date));
    _daySource = weeks;
    return _dayCache = List.unmodifiable(list);
  }

  Future<Directory> filesDir() async {
    final ext = await getExternalStorageDirectory();
    final base = ext ?? await getApplicationDocumentsDirectory();
    return Directory('${base.path}/Файлы');
  }

  /// One line for Диагностика (no personal data).
  String stateLine() =>
      'Состояние: вход=${loggedIn ? 'да' : 'нет'}, '
      'офлайн=${offline ? 'да' : 'нет'}, сессия истекла=${sessionExpired ? 'да' : 'нет'}, '
      'обновлено=${lastSync == null ? 'никогда' : ddmmhhmm(lastSync!)}, недель=${weeks.length}, '
      'предметов с оценками=${grades?.subjects.length ?? 0}, оценок=${grades?.subjects.fold<int>(0, (a, s) => a + s.marks.length) ?? 0}, '
      'итоговых строк=${finals?.rows.length ?? 0}${finals?.forecast == true ? ' (прогноз)' : ''}, четвертей=${periods.length}, '
      'уроков=${allDays().fold<int>(0, (a, d) => a + d.lessons.where((l) => l.isLesson).length)}, '
      'с ДЗ=${allDays().fold<int>(0, (a, d) => a + d.lessons.where((l) => l.hasHomework).length)}, '
      'время уроков=${timesFromBells ? 'из звонков' : 'с портала/нет'}';
}
