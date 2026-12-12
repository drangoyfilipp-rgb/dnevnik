import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/myschool.dart';
import '../core/share_format.dart';
import '../core/settings.dart';
import '../services.dart';
import 'file_actions.dart';
import 'theme.dart';
import 'widgets.dart';

String _periodRange(StudyPeriod p) => '${dayMonth(p.start)} — ${dayMonth(p.end)}';

String _count(int n, String one, String few, String many) {
  final m10 = n % 10, m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

// ───────────────────────── Лента ─────────────────────────

class FeedTab extends StatelessWidget {
  const FeedTab({super.key, this.onOpen});

  final ValueChanged<AppTab>? onOpen;

  VoidCallback? _link(AppTab tab) =>
      onOpen == null || !Services.I.settings.visibleTabs.contains(tab) ? null : () => onOpen!(tab);

  @override
  Widget build(BuildContext context) {
    final repo = Services.I.repo;
    return ListenableBuilder(
      listenable: Listenable.merge(TickerMode.of(context) ? [repo, Services.I.settings] : const <Listenable>[]),
      builder: (context, _) {
        final days = repo.allDays();
        final now = today();
        if (repo.busy && days.isEmpty && repo.grades == null) return ListView(children: const [DiarySkeleton()]);
        final todayDay = days.where((d) => sameDay(d.date, now) && d.lessons.any((l) => l.isLesson)).firstOrNull;
        final nextDay = days.where((d) => d.date.isAfter(now) && d.lessons.any((l) => l.isLesson)).firstOrNull;
        final upcoming = days
            .where((d) => !d.date.isBefore(now) && d.lessons.any((l) => l.hasHomework))
            .take(3)
            .toList();
        final marks = repo.recentMarks(days: 10);
        final children = <Widget>[];

        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: _HeroCard(date: now, day: todayDay, marks: marks, onOpenSchedule: _link(AppTab.schedule)),
          ),
        );

        if (days.isEmpty) {
          children.add(
            EmptyState(
              icon: repo.offline ? Icons.cloud_off_rounded : Icons.wifi_tethering_rounded,
              text: repo.busy ? 'Загружаю дневник…' : 'Данных пока нет — потяните вниз, чтобы обновить',
            ),
          );
        }

        if (todayDay != null) {
          children.add(const SectionTitle('Сегодня', padding: EdgeInsets.fromLTRB(20, 18, 20, 8)));
          for (final l in todayDay.lessons.where((l) => l.isLesson)) {
            children.add(
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: LessonCard(lesson: l, date: todayDay.date, showHomework: false),
              ),
            );
          }
        }

        if (marks.isNotEmpty) {
          children.add(
            SectionTitle(
              'Новые оценки',
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 4),
              action: _link(AppTab.grades) == null
                  ? null
                  : TextButton(onPressed: _link(AppTab.grades), child: const Text('Все')),
            ),
          );
          children.add(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AppCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (final m in marks.take(5))
                      ListTile(
                        dense: true,
                        leading: MarkChip(mark: m, size: 30),
                        title: Text(
                          m.subject.isEmpty ? '—' : m.subject,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [if (m.date != null) dayMonth(m.date!), if (m.comment.isNotEmpty) m.comment].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        if (upcoming.isNotEmpty) {
          children.add(const SectionTitle('Задано', padding: EdgeInsets.fromLTRB(20, 20, 20, 4)));
          for (final d in upcoming) {
            children.add(
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    DayHeader(day: d, homeworkOnly: true),
                    for (final l in d.lessons.where((l) => l.hasHomework)) HomeworkCard(lesson: l, date: d.date),
                  ],
                ),
              ),
            );
          }
        } else if (days.isNotEmpty && !repo.busy) {
          children.add(EmptyState(icon: Icons.task_alt_rounded, text: 'Ближайших заданий нет'));
        }

        if (nextDay != null && todayDay == null) {
          children.add(const SectionTitle('Дальше', padding: EdgeInsets.fromLTRB(20, 4, 20, 4)));
          children.add(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  DayHeader(day: nextDay),
                  for (final l in nextDay.lessons) LessonCard(lesson: l, date: nextDay.date),
                ],
              ),
            ),
          );
        }

        children.add(const SizedBox(height: 28));
        return RefreshIndicator(
          onRefresh: () => repo.refreshAll(retryFailed: true),
          child: SelectionArea(
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: children),
          ),
        );
      },
    );
  }
}

/// Gradient summary card: date, lesson/homework counts and the next lesson.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.date, required this.day, required this.marks, this.onOpenSchedule});

  final DateTime date;
  final Day? day;
  final List<Mark> marks;
  final VoidCallback? onOpenSchedule;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final t = Theme.of(context).textTheme;
    final lessons = day?.lessons.where((l) => l.isLesson).toList() ?? const <Lesson>[];
    final homework = lessons.where((l) => l.hasHomework).length;
    final nums = marks.map((m) => m.numeric).whereType<double>().toList();
    final avg = nums.isEmpty ? null : nums.reduce((a, b) => a + b) / nums.length;
    final next = lessons.where((l) => l.time.isNotEmpty || l.subject.isNotEmpty).firstOrNull;
    final white = palette.onHero;

    return AppCard(
      border: false,
      padding: const EdgeInsets.all(18),
      gradient: palette.hero,
      onTap: onOpenSchedule,
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -34,
            child: IgnorePointer(
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(color: white.withValues(alpha: 0.10), shape: BoxShape.circle),
              ),
            ),
          ),
          Positioned(
            right: 28,
            bottom: -46,
            child: IgnorePointer(
              child: Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(color: white.withValues(alpha: 0.07), shape: BoxShape.circle),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'СЕГОДНЯ',
                      style: t.labelSmall?.copyWith(color: white, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                    ),
                  ),
                  if (onOpenSchedule != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Расписание',
                          style: t.labelSmall?.copyWith(color: white, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.arrow_forward_rounded, size: 18, color: white),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                dayLong(date),
                style: t.headlineSmall?.copyWith(color: white, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                lessons.isEmpty
                    ? 'Уроков сегодня нет — можно выдохнуть'
                    : '${lessons.length} ${_plural(lessons.length, 'урок', 'урока', 'уроков')} · '
                          '$homework ${_plural(homework, 'задание', 'задания', 'заданий')}',
                style: t.bodyMedium?.copyWith(color: white.withValues(alpha: 0.92)),
              ),
              if (next != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.schedule_rounded, size: 16, color: white.withValues(alpha: 0.9)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          next.isLesson ? '${next.number} урок · ${next.subject}' : next.subject,
                          style: t.bodySmall?.copyWith(color: white, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (avg != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                          child: Text(
                            'ср. ${fmtAvg(avg)}',
                            style: t.labelSmall?.copyWith(color: Colors.black87, fontWeight: FontWeight.w800),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static String _plural(int n, String one, String few, String many) {
    final m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return one;
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
    return many;
  }
}

// ───────────────────────── Расписание ─────────────────────────

class ScheduleTab extends StatefulWidget {
  const ScheduleTab({super.key});
  @override
  State<ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<ScheduleTab> {
  double _drag = 0;
  int _delta = 0;
  late DateTime _selected = today();
  final repo = Services.I.repo;

  @override
  void initState() {
    super.initState();
    if (_selected.weekday == DateTime.sunday) {
      _delta = 1;
      _selected = _selected.add(const Duration(days: 1));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && TickerMode.of(context)) repo.loadWeek(_delta);
    });
  }

  void _setWeek(int d) {
    setState(() {
      final diff = d - _delta;
      _delta = d;
      _selected = _selected.add(Duration(days: 7 * diff));
    });
    repo.loadWeek(d);
  }

  void _step(int days) {
    var d = _selected.add(Duration(days: days));
    if (d.weekday == DateTime.sunday) d = d.add(Duration(days: days > 0 ? 1 : -1));
    final newDelta = (d.difference(mondayOfNow()).inDays / 7).floor();
    setState(() {
      _selected = d;
      if (newDelta != _delta) {
        _delta = newDelta;
        repo.loadWeek(newDelta);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(TickerMode.of(context) ? [repo, Services.I.settings] : const <Listenable>[]),
      builder: (context, _) {
        final week = repo.weekAt(_delta);
        final monday = mondayOfNow().add(Duration(days: 7 * _delta));
        final day = week?.days.where((d) => sameDay(d.date, _selected)).firstOrNull;
        final c = Theme.of(context).colorScheme;
        final t = Theme.of(context).textTheme;
        final lessons = day?.lessons ?? const <Lesson>[];
        final hw = lessons.where((l) => l.hasHomework).length;
        final showTimeHint =
            lessons.isNotEmpty &&
            lessons.where((l) => l.isLesson).every((l) => l.time.isEmpty) &&
            Services.I.settings.bells.isEmpty;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: WeekNav(delta: _delta, onChanged: _setWeek),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: List.generate(6, (i) {
                  final d = monday.add(Duration(days: i));
                  final sel = sameDay(d, _selected);
                  final isToday = sameDay(d, today());
                  final dd = week?.days.where((x) => sameDay(x.date, d)).firstOrNull;
                  final hasHw = dd?.lessons.any((l) => l.hasHomework) ?? false;
                  final hasMarks = dd?.lessons.any((l) => l.marks.isNotEmpty) ?? false;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => setState(() => _selected = d),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: sel
                                ? c.primary
                                : isToday
                                ? c.primary.withValues(alpha: 0.12)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                            border: isToday && !sel ? Border.all(color: c.primary.withValues(alpha: 0.35)) : null,
                          ),
                          child: Column(
                            children: [
                              Text(
                                weekdaysShort[i],
                                style: t.labelSmall?.copyWith(
                                  color: sel ? c.onPrimary : c.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${d.day}',
                                style: t.titleMedium?.copyWith(
                                  color: sel ? c.onPrimary : c.onSurface,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(
                                height: 8,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final on in [hasHw, hasMarks])
                                      if (on)
                                        Container(
                                          width: 4.5,
                                          height: 4.5,
                                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: sel ? c.onPrimary : (hasMarks ? c.tertiary : c.primary),
                                          ),
                                        ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Expanded(
              child: SelectionArea(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => _drag = 0,
                  onHorizontalDragUpdate: (e) => _drag += e.delta.dx,
                  onHorizontalDragEnd: (e) {
                    final velocity = e.primaryVelocity ?? 0;
                    final strong = velocity.abs() >= 300;
                    if (!strong && _drag.abs() < 48) return;
                    _step((strong ? velocity : _drag) < 0 ? 1 : -1);
                  },
                  child: DiaryEntrance(
                    key: ValueKey(_selected),
                    child: RefreshIndicator(
                      onRefresh: () => repo.loadWeek(_delta, force: true),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          if (week == null && repo.busy)
                            const DiarySkeleton()
                          else if (week == null)
                            EmptyState(
                              icon: repo.offline ? Icons.cloud_off_rounded : Icons.cloud_download_rounded,
                              text: repo.busy
                                  ? 'Загружаю…'
                                  : (repo.offline
                                        ? 'Нет сохранённых данных за эту неделю'
                                        : 'Данных за эту неделю нет'),
                              action: repo.busy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : (repo.offline
                                        ? null
                                        : FilledButton.tonal(
                                            onPressed: () => repo.loadWeek(_delta, force: true),
                                            child: const Text('Обновить'),
                                          )),
                            )
                          else if (day == null || day.lessons.isEmpty)
                            EmptyState(
                              icon: day?.holiday == true ? Icons.beach_access_rounded : Icons.weekend_rounded,
                              text: day?.holiday == true
                                  ? (day!.holidayText.isEmpty ? 'Выходной' : day.holidayText)
                                  : 'Уроков нет',
                            )
                          else ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 6,
                                children: [
                                  Text(
                                    '${lessons.where((l) => l.isLesson).length} уроков',
                                    style: t.labelMedium?.copyWith(color: c.onSurfaceVariant),
                                  ),
                                  if (hw > 0) ...[
                                    Text(' · ', style: t.labelMedium?.copyWith(color: c.onSurfaceVariant)),
                                    Text(
                                      '$hw с заданием',
                                      style: t.labelMedium?.copyWith(color: c.onSurfaceVariant),
                                    ),
                                  ],
                                  Text(
                                    timeAgo(week.fetchedAt),
                                    style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            DayHeader(day: day),
                            for (final l in day.lessons)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: LessonCard(lesson: l, date: day.date),
                              ),
                          ],
                          if (showTimeHint)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                              child: InkWell(
                                onTap: () => _bellsHint(context),
                                child: Text(
                                  'Время уроков школа на портале не указала — звонки можно задать в Настройках.',
                                  textAlign: TextAlign.center,
                                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                                ),
                              ),
                            ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _bellsHint(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ещё → Настройки → Расписание звонков'), duration: Duration(seconds: 3)),
    );
  }
}

// ───────────────────────── Задания ─────────────────────────

class HomeworkTab extends StatefulWidget {
  const HomeworkTab({super.key});
  @override
  State<HomeworkTab> createState() => _HomeworkTabState();
}

class _HomeworkTabState extends State<HomeworkTab> {
  int _mode = 0; // 0 задано, 1 прошедшие
  String? _subject;
  final repo = Services.I.repo;
  final settings = Services.I.settings;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: Listenable.merge(TickerMode.of(context) ? [repo, settings] : const <Listenable>[]),
      builder: (context, _) {
        final now = today();
        final all = <(Day, Lesson)>[];
        for (final d in repo.allDays()) {
          final upcoming = !d.date.isBefore(now);
          if ((_mode == 0) != upcoming) continue;
          for (final l in d.lessons) {
            if (l.hasHomework) all.add((d, l));
          }
        }
        if (_mode == 1) {
          all.sort((a, b) => b.$1.date.compareTo(a.$1.date));
        }
        final subjects = all.map((e) => e.$2.subject).toSet().toList()..sort();
        final subject = subjects.contains(_subject) ? _subject : null;
        final items = all.where((e) => subject == null || e.$2.subject == subject).toList();
        final children = <Widget Function()>[];

        if (settings.hwByWeek) {
          final bySubject = <String, List<(Day, Lesson)>>{};
          for (final e in items) {
            bySubject.putIfAbsent(e.$2.subject, () => []).add(e);
          }
          for (final s in bySubject.keys.toList()..sort()) {
            children.add(() => SectionTitle(s, padding: const EdgeInsets.fromLTRB(20, 16, 20, 6)));
            for (final e in bySubject[s]!) {
              children.add(
                () => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: HomeworkCard(lesson: e.$2, date: e.$1.date, showDate: true),
                ),
              );
            }
          }
        } else {
          Day? last;
          for (final e in items) {
            if (last == null || !sameDay(last.date, e.$1.date)) {
              final dayItems = Day(
                date: e.$1.date,
                title: e.$1.title,
                lessons: e.$1.lessons
                    .where((l) => l.hasHomework && (subject == null || l.subject == subject))
                    .toList(),
              );
              children.add(
                () => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: DayHeader(day: dayItems, homeworkOnly: true),
                ),
              );
              last = e.$1;
            }
            children.add(
              () => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: HomeworkCard(lesson: e.$2, date: e.$1.date),
              ),
            );
          }
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
              child: SegmentedButton<int>(
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6, vertical: 8)),
                ),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('Задано')),
                  ButtonSegment(
                    value: 1,
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text('Прошедшие')),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() {
                  _mode = s.first;
                  _subject = null;
                }),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 6,
                children: [
                  Text(
                    '${items.length} ${_mode == 0 ? 'к выполнению' : 'заданий'}',
                    style: t.labelMedium?.copyWith(color: c.onSurfaceVariant),
                  ),
                  Text(
                    '${subjects.length} ${_count(subjects.length, 'предмет', 'предмета', 'предметов')}',
                    style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (subjects.length > 1)
              SizedBox(
                height: 40 + MediaQuery.textScalerOf(context).scale(14),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('Все'),
                        selected: subject == null,
                        onSelected: (_) => setState(() => _subject = null),
                      ),
                    ),
                    for (final s in subjects)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(s),
                          selected: subject == s,
                          onSelected: (v) => setState(() => _subject = v ? s : null),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => repo.refreshAll(retryFailed: true),
                child: SelectionArea(
                  child: ListView.builder(
                    key: PageStorageKey('tasks-$_mode-$subject'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: items.isEmpty ? 1 : children.length,
                    itemBuilder: (_, i) => items.isEmpty && repo.busy && repo.allDays().isEmpty
                        ? const DiarySkeleton()
                        : items.isEmpty
                        ? EmptyState(
                            icon: repo.offline ? Icons.cloud_off_rounded : Icons.task_alt_rounded,
                            text: repo.busy && repo.allDays().isEmpty
                                ? 'Загружаю…'
                                : (_mode == 0 ? 'Заданий пока нет' : 'Прошедших заданий нет'),
                          )
                        : children[i](),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── Оценки ─────────────────────────

class GradesTab extends StatefulWidget {
  const GradesTab({super.key, this.active = true});
  final bool active;
  @override
  State<GradesTab> createState() => _GradesTabState();
}

class _GradesTabState extends State<GradesTab> {
  int _mode = 0; // 0 текущие, 1 итоговые
  String? _periodId; // null = current period; '' = весь год
  int? _finalCol;
  final repo = Services.I.repo;
  final settings = Services.I.settings;

  bool _active = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    if (visible && !_active && widget.active) _request();
    _active = visible;
  }

  @override
  void didUpdateWidget(GradesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_active && widget.active && !oldWidget.active) _request();
  }

  void _request() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.active && _active) repo.loadGrades(period: _period(), year: _periodId == '');
    });
  }

  void _choose(String id) {
    setState(() => _periodId = id);
    _request();
  }

  StudyPeriod? _period() {
    final ps = repo.periods;
    if (ps.isEmpty || _periodId == '') return null;
    if (_periodId != null) {
      final p = ps.where((p) => '${p.id}|${p.start}' == _periodId).firstOrNull;
      if (p != null) return p;
    }
    return periodAt(ps, DateTime.now());
  }

  GradesPage? _source;
  StudyPeriod? _filter;
  List<SubjectMarks>? _filtered;
  List<SubjectMarks> _subjects(StudyPeriod? p) {
    if (_source != null && identical(repo.grades, _source) && identical(_filter, p) && _filtered != null) {
      return _filtered!;
    }
    _source = repo.grades;
    _filter = p;
    final all = repo.grades?.subjects ?? repo.marksFromDiary();
    if (p == null) return _filtered = all;
    final result = <SubjectMarks>[];
    for (final s in all) {
      final marks = marksInPeriod(s.marks, p, all: repo.periods);
      if (marks.isNotEmpty) result.add(SubjectMarks(subject: s.subject, marks: marks));
    }
    return _filtered = result;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(TickerMode.of(context) ? [repo, settings] : const <Listenable>[]),
      builder: (context, _) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SegmentedButton<int>(
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6, vertical: 8)),
                ),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('Текущие'), icon: Icon(Icons.grid_view_rounded)),
                  ButtonSegment(value: 1, label: Text('Итоговые'), icon: Icon(Icons.emoji_events_rounded)),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
            ),
            Expanded(child: _mode == 0 ? _current(context) : _finals(context)),
          ],
        );
      },
    );
  }

  Widget _periodChips(BuildContext context, StudyPeriod? selected) {
    final ps = repo.periods;
    if (ps.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 40 + MediaQuery.textScalerOf(context).scale(14),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        children: [
          for (final p in ps)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(p.label),
                selected: selected == p,
                onSelected: (_) => _choose('${p.id}|${p.start}'),
              ),
            ),
          ChoiceChip(label: const Text('Год'), selected: selected == null, onSelected: (_) => _choose('')),
        ],
      ),
    );
  }

  Widget _current(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final period = _period();
    final subjects = _subjects(period);
    final allMarks = subjects.expand((s) => s.marks).toList();
    final avgs = subjects.map((s) => s.computedAverage).whereType<double>().toList();
    final overall = avgs.isEmpty ? null : avgs.reduce((a, b) => a + b) / avgs.length;
    final periodText = period == null ? (repo.periods.isEmpty ? '' : 'Год') : period.label;
    final children = <Widget Function()>[() => _periodChips(context, period)];

    if (repo.store.marksFailed || (repo.periods.isNotEmpty && repo.store.weekModel == null)) {
      children.add(
        () => const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Показаны только загруженные оценки. Данные могут быть неполными.'),
        ),
      );
    }
    if (subjects.isNotEmpty) {
      children.add(
        () => Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: AppCard(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: avgColor(context, overall).withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      overall == null ? '—' : fmtAvg(overall),
                      style: t.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: avgInk(context, overall),
                        fontSize: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'средний балл по предметам',
                        style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (period != null) _periodRange(period) else if (periodText.isNotEmpty) periodText,
                          '${allMarks.length} оц.',
                          '${subjects.length} предм.',
                        ].join(' · '),
                        style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Поделиться всеми оценками',
                  icon: const Icon(Icons.ios_share_rounded, size: 20),
                  onPressed: () => FileActions.shareText(shareAllMarks(subjects, period: periodText)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (subjects.isEmpty && (repo.busy || repo.loadingGrades) && repo.grades == null) {
      children.add(() => const DiarySkeleton());
    } else if (subjects.isEmpty) {
      children.add(
        () => EmptyState(
          icon: Icons.grade_rounded,
          text: repo.busy
              ? 'Загружаю оценки…'
              : (period != null && (repo.grades?.subjects.isNotEmpty ?? false)
                    ? 'За ${period.label} оценок пока нет'
                    : (repo.store.marksFailed || repo.offline
                          ? 'В сохранённых данных оценок нет.'
                          : 'Оценок пока нет.')),
          action: (repo.busy || repo.offline) && !(period != null && (repo.grades?.subjects.isNotEmpty ?? false))
              ? null
              : (period != null && (repo.grades?.subjects.isNotEmpty ?? false))
              ? FilledButton.tonal(onPressed: () => _choose(''), child: const Text('Показать за год'))
              : FilledButton.tonal(onPressed: repo.refreshGrades, child: const Text('Обновить')),
        ),
      );
    } else if (settings.gradesByDate) {
      allMarks.sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
      for (final m in allMarks) {
        children.add(
          () => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  MarkChip(mark: m),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.subject, style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (m.comment.isNotEmpty)
                          Text(
                            m.comment,
                            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  if (m.date != null)
                    Text(dayMonth(m.date!), style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        );
      }
    } else {
      for (final s in subjects) {
        final avg = s.computedAverage;
        children.add(
          () => Padding(
            padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(16, 12, 6, 14),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SubjectMarksScreen(subject: s, period: periodText),
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(width: 3, color: subjectColor(context, s.subject).withValues(alpha: 0.7)),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(s.subject, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          ),
                          if (avg != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: avgColor(context, avg).withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                fmtAvg(avg),
                                style: t.titleMedium?.copyWith(
                                  color: avgInk(context, avg),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Поделиться',
                            icon: const Icon(Icons.ios_share_rounded, size: 19),
                            onPressed: () => FileActions.shareText(shareSubjectMarks(s, period: periodText)),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: s.marks.map((m) => MarkChip(mark: m)).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }
    children.add(() => const SizedBox(height: 24));
    return RefreshIndicator(
      onRefresh: repo.refreshGrades,
      child: SelectionArea(
        child: ListView.builder(
          key: PageStorageKey('marks-$_periodId-${settings.gradesByDate}'),
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: children.length,
          itemBuilder: (_, i) => children[i](),
        ),
      ),
    );
  }

  Widget _finals(BuildContext context) {
    final f = repo.finals;
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    if (f == null || f.rows.isEmpty || f.headers.isEmpty) {
      return RefreshIndicator(
        onRefresh: repo.refreshGrades,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (repo.busy)
              const DiarySkeleton()
            else
              EmptyState(
                icon: Icons.emoji_events_rounded,
                text: repo.busy ? 'Загружаю…' : 'Итоговых оценок пока нет',
                action: repo.busy || repo.offline
                    ? null
                    : FilledButton.tonal(onPressed: repo.refreshGrades, child: const Text('Обновить')),
              ),
          ],
        ),
      );
    }
    var col = _finalCol;
    if (col == null || col >= f.headers.length) {
      final cur = periodAt(repo.periods, DateTime.now());
      final i = cur == null ? -1 : f.headers.indexOf(cur.label);
      col = i >= 0 ? i : f.headers.length - 1;
    }
    final rows = f.rows.where((r) => col! < r.values.length && r.values[col].isNotEmpty).toList();
    return RefreshIndicator(
      onRefresh: repo.refreshGrades,
      child: SelectionArea(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SizedBox(
              height: 40 + MediaQuery.textScalerOf(context).scale(14),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                children: [
                  for (var i = 0; i < f.headers.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(f.headers[i]),
                        selected: i == col,
                        onSelected: (_) => setState(() => _finalCol = i),
                      ),
                    ),
                ],
              ),
            ),
            if (f.forecast)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: AppCard(
                  color: c.secondaryContainer.withValues(alpha: 0.55),
                  border: false,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.auto_graph_rounded, color: c.onSecondaryContainer, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Прогноз по текущим оценкам (средний балл с весами, округление от ,5). '
                          'Официальные итоговые появятся, когда их выставят.',
                          style: t.bodySmall?.copyWith(color: c.onSecondaryContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (rows.isEmpty)
              const EmptyState(icon: Icons.emoji_events_rounded, text: 'За этот период оценок нет'),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                child: AppCard(
                  padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                  child: Row(
                    children: [
                      MarkChip(
                        mark: Mark(value: r.values[col]),
                        forecast: f.forecast,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.subject, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                            if (col < r.notes.length && r.notes[col].isNotEmpty)
                              Text(
                                'средний ${r.notes[col].replaceAll('.', ',')}',
                                style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One subject: all marks with date, kind and weight; average; share.
class SubjectMarksScreen extends StatelessWidget {
  const SubjectMarksScreen({super.key, required this.subject, this.period = ''});
  final SubjectMarks subject;
  final String period;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final avg = subject.computedAverage;
    final marks = subject.marks.toList()..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
    String text() => shareSubjectMarks(subject, period: period);
    return Scaffold(
      appBar: AppBar(
        title: Text(subject.subject),
        actions: [
          IconButton(
            tooltip: 'Копировать',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () => copyText(context, text()),
          ),
          IconButton(
            tooltip: 'Поделиться',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => FileActions.shareText(text()),
          ),
        ],
      ),
      body: SelectionArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: marks.length + 1,
          itemBuilder: (_, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: avgColor(context, avg).withValues(alpha: 0.13),
                          shape: BoxShape.circle,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            avg == null ? '—' : fmtAvg(avg),
                            style: t.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: avgInk(context, avg),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('средний балл', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            Text(
                              [if (period.isNotEmpty) period, '${marks.length} оц.'].join(' · '),
                              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            final m = marks[i - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    MarkChip(mark: m),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.comment.isEmpty ? 'Оценка' : m.comment),
                          Text(
                            [
                              if (m.date != null) dayLong(m.date!),
                              if (m.weight != 1) 'вес ${fmtWeight(m.weight)}',
                            ].join(' · '),
                            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
