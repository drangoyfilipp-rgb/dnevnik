// Renders the redesigned screens with synthetic portal data: no layout exceptions,
// the key texts are on screen.
import 'package:dnevnik/ui/home_shell.dart';
import 'package:dnevnik/ui/lock_screens.dart';
import 'package:dnevnik/ui/theme.dart';
import 'package:dnevnik/core/lock.dart';
import 'package:dnevnik/core/myschool.dart';
import 'package:dnevnik/core/repo.dart';
import 'package:dnevnik/core/settings.dart';
import 'package:dnevnik/core/updater.dart';
import 'package:dnevnik/services.dart';
import 'package:dnevnik/ui/login_screen.dart';
import 'package:dnevnik/ui/more_screens.dart';
import 'package:dnevnik/ui/tabs.dart';
import 'package:dnevnik/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'portal_fixtures.dart';

String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  late Repo repo;
  late DateTime day;

  setUp(() {
    final settings = AppSettings();
    repo = Repo(settings);
    Services.forTest(settings, repo, LockService(), Updater(settings));
    var d = today();
    if (d.weekday == DateTime.sunday) d = d.add(const Duration(days: 1));
    day = d;
    final next = d.add(Duration(days: d.weekday == DateTime.saturday ? 2 : 1));
    repo.store = DatamartStore()
      ..applyResponse([
        dm('student_lessons', '1', [
          lesson('L1', ymd(d), 'Русский язык', room: '21'),
          lesson('L2', ymd(d), 'Информатика'),
          lesson('L3', ymd(next), 'География'),
        ]),
        dm('student_marks', '1', [
          mark('M1', ymd(d), 'Русский язык', '5', weight: '2', lessonId: 'L1', work: 'Контрольная работа'),
          mark('M2', ymd(d), 'Информатика', '4', lessonId: 'L2'),
        ]),
        dm('student_homeworks_materials', '1', [
          homework(
            'H1',
            ymd(d),
            ymd(next),
            'География',
            'Контурная карта',
            readyLesson: 'L3',
            materials: [
              {
                'name': 'Карта.pdf',
                'size': 1000,
                'link': 'https://www.gosuslugi.ru/api/myschool/v1/files/x',
                'id': 'f',
              },
            ],
          ),
        ]),
      ]);
    repo.reloadFromStore();
  });

  Future<void> pump(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: w)));
    await t.pump(const Duration(milliseconds: 100));
  }

  testWidgets('schedule day card', (t) async {
    await pump(t, const ScheduleTab());
    expect(t.takeException(), isNull);
    expect(find.text('Русский язык'), findsOneWidget);
    expect(find.text('каб. 21 · Петрова А. И.'), findsOneWidget);
    expect(find.text('5'), findsWidgets);
    expect(find.text('08:30'), findsNothing, reason: 'placeholder times are not shown');
    expect(day.weekday, isNot(DateTime.sunday));
  });

  testWidgets('homework list with file and share button', (t) async {
    await pump(t, const HomeworkTab());
    expect(t.takeException(), isNull);
    expect(find.text('Контурная карта'), findsOneWidget);
    expect(find.text('Карта.pdf'), findsOneWidget);
    expect(find.byTooltip('Поделиться'), findsWidgets);
  });

  testWidgets('marks by subject with average and finals forecast', (t) async {
    await pump(t, const GradesTab());
    expect(t.takeException(), isNull);
    expect(find.text('Русский язык'), findsOneWidget);
    expect(find.text('5,00'), findsOneWidget);
    await t.tap(find.text('Итоговые'));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
    expect(find.textContaining('Прогноз'), findsOneWidget);
  });

  testWidgets('feed', (t) async {
    await pump(t, const FeedTab());
    expect(t.takeException(), isNull);
    expect(find.text('Новые оценки'), findsOneWidget);
  });

  testWidgets('every tab fits a 320 dp phone without overflow', (t) async {
    t.view.physicalSize = const Size(640, 1280);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    for (final w in const <Widget>[
      FeedTab(),
      ScheduleTab(),
      HomeworkTab(),
      GradesTab(),
      MoreTab(),
      SettingsScreen(),
    ]) {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: w)));
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('login intro offers a clean restart after the ЕСИА wall', (t) async {
    repo.sessionExpired = true;
    await t.pumpWidget(const MaterialApp(home: LoginIntro()));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
    expect(find.text('Сессия Госуслуг закончилась'), findsOneWidget);
    expect(find.text('Начать заново'), findsOneWidget);

    repo.sessionExpired = false;
    await t.pumpWidget(const MaterialApp(home: LoginIntro()));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Войти через Госуслуги'), findsOneWidget);
    expect(find.text('Начать заново'), findsNothing);
  });
  testWidgets('P1: offline quarter can still show cached year', (t) async {
    repo.store.applyResponse([
      dm('student_classes', '2026', [classes()]),
    ]);
    repo.reloadFromStore();
    repo.offline = true;
    await pump(t, const GradesTab());
    final empty = repo.periods.firstWhere((p) => !p.contains(day));
    await t.ensureVisible(find.text(empty.label));
    await t.tap(find.text(empty.label));
    await t.pumpAndSettle();
    await t.tap(find.text('Показать за год'));
    await t.pumpAndSettle();
    expect(find.text('Русский язык'), findsOneWidget);
  });
  testWidgets('feed navigates by tab name and hides unavailable destinations', (t) async {
    final settings = Services.I.settings;
    settings.tabOrder = [AppTab.grades, AppTab.feed, AppTab.schedule];
    AppTab? opened;
    await pump(t, FeedTab(onOpen: (tab) => opened = tab));
    await t.tap(find.text('Расписание').first);
    expect(opened, AppTab.schedule);
    settings.hiddenTabs = {AppTab.schedule, AppTab.grades};
    await pump(t, FeedTab(onOpen: (tab) => opened = tab));
    expect(find.text('Расписание'), findsNothing);
    expect(find.text('Все'), findsNothing);
  });
  testWidgets('sharing a past day matches visible tasks after changing the filter', (t) async {
    Services.I.settings.hwByWeek = false;
    final past = ymd(day.subtract(const Duration(days: 4)));
    repo.store.applyResponse([
      dm('student_homeworks_materials', '2', [
        homework('A', past, ymd(day), 'Музыка', 'Ноты'),
        homework('B', past, past, 'Физика', 'Опыт'),
      ]),
    ]);
    repo.reloadFromStore();
    await pump(t, const HomeworkTab());
    await t.tap(find.widgetWithText(ChoiceChip, 'Музыка'));
    await t.pumpAndSettle();
    await t.tap(find.text('Прошедшие'));
    await t.pumpAndSettle();
    final header = t.widget<DayHeader>(find.byType(DayHeader).first);
    expect(header.day.lessons.map((l) => l.subject), ['Физика']);
  });
  test('foreground contrast in light, dark and dynamic schemes', () {
    for (final brightness in Brightness.values) {
      for (final seed in [Colors.blue, Colors.green, Colors.amber, Colors.pink]) {
        final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
        final p = AppPalette.fromScheme(scheme);
        for (final bg in [p.mark5, p.mark4, p.mark3, p.mark2]) {
          expect(contrastRatio(readableOn(bg), bg), greaterThanOrEqualTo(4.5));
          final forecast = tintSurface(scheme, bg);
          expect(contrastRatio(readableOn(forecast, preferred: bg), forecast), greaterThanOrEqualTo(4.5));
        }
        for (final stop in p.hero) {
          expect(contrastRatio(p.onHero, stop), greaterThanOrEqualTo(4.5));
        }
      }
    }
  });
  for (final width in [320.0, 393.0]) {
    for (final scale in [1.0, 1.3, 1.6]) {
      testWidgets('app theme layout $width dp x$scale incl PIN and expiry', (t) async {
        t.view.physicalSize = Size(width, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final settings = Services.I.settings;
        settings.autoUpdate = false;
        settings.biometric = false;
        repo.loggedIn = true;
        repo.sessionExpired = true;
        repo.store.applyResponse([
          dm('student_marks', '200', [
            for (final i in [1, 2, 3, 4])
              mark('more$i', ymd(day), 'Русский язык', '4', lessonId: 'L1', weight: '2'),
          ]),
        ]);
        repo.reloadFromStore();
        for (final screen in <Widget>[
          const HomeShell(),
          const FeedTab(),
          const ScheduleTab(),
          const GradesTab(),
          const HomeworkTab(),
          const MoreTab(),
          const SettingsScreen(),
          PinSetupScreen(firstRun: true, onDone: () {}),
          LockScreen(onUnlocked: () {}),
          const LoginIntro(),
        ]) {
          await t.pumpWidget(
            MaterialApp(
              theme: buildAppTheme(
                ColorScheme.fromSeed(
                  seedColor: Colors.indigo,
                  brightness: width == 320 ? Brightness.dark : Brightness.light,
                ),
                compact: false,
              ),
              home: MediaQuery(
                data: MediaQueryData(size: Size(width, 640), textScaler: TextScaler.linear(scale)),
                child: Scaffold(body: screen),
              ),
            ),
          );
          await t.pump(const Duration(milliseconds: 250));
          expect(t.takeException(), isNull, reason: '$screen at $width x$scale');
        }
      });
    }
  }
  testWidgets('tabs are lazy and preserve selected homework mode', (t) async {
    final s = Services.I.settings;
    s.autoUpdate = false;
    s.startTab = AppTab.feed;
    await pump(t, const HomeShell());
    expect(find.byType(GradesTab, skipOffstage: false), findsNothing);
    expect(find.byType(HomeworkTab, skipOffstage: false), findsNothing);
    final first = repo.allDays();
    expect(identical(first, repo.allDays()), isTrue);
    await t.tap(find.byIcon(AppTab.homework.icon));
    await t.pumpAndSettle();
    await t.tap(find.text('Прошедшие'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(AppTab.feed.icon));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(AppTab.homework.icon));
    await t.pumpAndSettle();
    expect(t.widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>)).selected, {1});
    repo.reloadFromStore();
    expect(identical(first, repo.allDays()), isFalse);
  });
  testWidgets('slow drag changes date, small drag does not; reduced motion remains usable', (t) async {
    await pump(t, const ScheduleTab());
    final area = find.byType(RefreshIndicator);
    final original = t.widget<DiaryEntrance>(find.byType(DiaryEntrance)).key;
    await t.timedDrag(area, const Offset(-32, 0), const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(t.widget<DiaryEntrance>(find.byType(DiaryEntrance)).key, original);
    final gesture = await t.startGesture(t.getCenter(area));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(-16, 0), timeStamp: Duration(milliseconds: 100 * (i + 1)));
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 950));
    await t.pumpAndSettle();
    expect(t.widget<DiaryEntrance>(find.byType(DiaryEntrance)).key, isNot(original));
    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: DiaryEntrance(child: Text('день')),
        ),
      ),
    );
    expect(find.descendant(of: find.byType(DiaryEntrance), matching: find.byType(SlideTransition)), findsNothing);
  });
  testWidgets('skeleton does not replace cached data', (t) async {
    repo.busy = true;
    await pump(t, const FeedTab());
    expect(find.byType(DiarySkeleton), findsNothing);
    repo.store = DatamartStore();
    repo.busy = true;
    repo.reloadFromStore();
    await pump(t, const FeedTab());
    expect(find.byType(DiarySkeleton), findsOneWidget);
  });
  testWidgets('P2: failed cleanup visibly blocks WebView and Start over retries', (t) async {
    var calls = 0;
    repo.loggedIn = true;
    await t.pumpWidget(
      MaterialApp(
        home: LoginWebView(
          cleanStart: true,
          cleanup: () async {
            calls++;
            throw StateError('cleanup failed');
          },
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.textContaining('Ошибка очистки'), findsOneWidget);
    expect(repo.loggedIn, isFalse);
    expect(repo.hasDiary, isTrue);
    await t.tap(find.text('Начать заново'));
    await t.pump();
    await t.pump();
    await t.pump();
    expect(calls, 2);
    expect(find.textContaining('Ошибка очистки'), findsOneWidget);
    expect(find.textContaining('Сессия очищена'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
