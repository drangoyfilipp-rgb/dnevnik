import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/share_format.dart';
import '../services.dart';
import 'file_actions.dart';
import 'login_screen.dart';
import 'theme.dart';

const monthsGen = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];
const weekdaysFull = ['Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье'];
const weekdaysShort = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

String dayLong(DateTime d) => '${weekdaysFull[d.weekday - 1]}, ${d.day} ${monthsGen[d.month - 1]}';
String dayMonth(DateTime d) => '${d.day} ${monthsGen[d.month - 1]}';

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Идёт ли урок сейчас по строке «08:00-08:45» (пустая строка — не идёт).
(DateTime, DateTime)? lessonBounds(DateTime date, String time) {
  final m = RegExp(r'(\d{1,2}):(\d{2})\s*[-–]\s*(\d{1,2}):(\d{2})').firstMatch(time);
  if (m == null) return null;
  DateTime at(int index) =>
      DateTime(date.year, date.month, date.day, int.parse(m[index]!), int.parse(m[index + 1]!));
  return (at(1), at(3));
}

bool lessonIsNow(DateTime date, String time, {DateTime? now}) {
  final bounds = lessonBounds(date, time);
  final n = now ?? DateTime.now();
  return bounds != null && sameDay(n, date) && !n.isBefore(bounds.$1) && n.isBefore(bounds.$2);
}

/// A single wake-up at the next boundary, only for a visible tab today.
class _NowTag extends StatefulWidget {
  const _NowTag(this.date, this.time);
  final DateTime date;
  final String time;
  @override
  State<_NowTag> createState() => _NowTagState();
}

class _NowTagState extends State<_NowTag> with WidgetsBindingObserver {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    _timer?.cancel();
    final now = DateTime.now();
    final b = lessonBounds(widget.date, widget.time);
    if (b == null || !sameDay(now, widget.date) || !TickerMode.of(context) || !now.isBefore(b.$2)) {
      return const SizedBox.shrink();
    }
    final current = lessonIsNow(widget.date, widget.time, now: now);
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _timer = Timer((current ? b.$2 : b.$1).difference(now), () {
        if (mounted) setState(() {});
      });
    }
    return current ? SmallTag('сейчас', color: AppPalette.of(context).success) : const SizedBox.shrink();
  }
}

String weekRange(DateTime monday) {
  final end = monday.add(const Duration(days: 6));
  return end.month == monday.month
      ? '${monday.day}–${end.day} ${monthsGen[end.month - 1]}'
      : '${dayMonth(monday)} – ${dayMonth(end)}';
}

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'только что';
  if (d.inMinutes < 60) return '${d.inMinutes} мин назад';
  if (d.inHours < 24) return '${d.inHours} ч назад';
  if (d.inDays == 1) return 'вчера';
  return '${d.inDays} дн назад';
}

String ddmmhhmm(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

Color markColor(BuildContext context, Mark m) => AppPalette.of(context).forMark(m.numeric?.round());

Color avgColor(BuildContext context, double? a) => AppPalette.of(context).forAverage(a);
Color avgInk(BuildContext context, double? a) {
  final tint = avgColor(context, a);
  return readableOn(tintSurface(Theme.of(context).colorScheme, tint), preferred: tint);
}

String fmtAvg(double a) => a.toStringAsFixed(2).replaceAll('.', ',');
String fmtWeight(double w) => w % 1 == 0 ? w.toInt().toString() : w.toString();

/// A surface card with the app's rounding and hairline border. Flat by design:
/// depth comes from the tonal surface, not shadows.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.gradient,
    this.border = true,
    this.radius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final List<Color>? gradient;
  final bool border;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: border ? BorderSide(color: c.outlineVariant.withValues(alpha: 0.45)) : BorderSide.none,
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: gradient == null ? (color ?? c.surfaceContainerLow) : null,
        gradient: gradient == null
            ? null
            : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: gradient!),
        shape: shape,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Rounded tinted square behind an icon — the app's small "avatar".
class SoftIcon extends StatelessWidget {
  const SoftIcon(this.icon, {super.key, this.color, this.size = 40, this.radius = 13});

  final IconData icon;
  final Color? color;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: fg.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(radius)),
      child: Icon(icon, size: size * 0.5, color: fg),
    );
  }
}

/// Section heading with an optional action on the right.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.padding = const EdgeInsets.fromLTRB(4, 0, 0, 0)});

  final String title;
  final Widget? action;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Number with a caption, used in summary rows.
class StatPill extends StatelessWidget {
  const StatPill({super.key, required this.value, required this.label, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final fg = color ?? c.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          value,
          style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: fg, height: 1.1),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// A mark as in the official app: a filled rounded square, weight as a small badge.
class MarkChip extends StatelessWidget {
  const MarkChip({super.key, required this.mark, this.size = 34, this.forecast = false});

  final Mark mark;
  final double size;
  final bool forecast;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final numeric = mark.numeric;
    final col = palette.forMark(numeric?.round());
    final tip = [
      mark.subject,
      if (mark.date != null) dayMonth(mark.date!),
      if (mark.kind.isNotEmpty) mark.kind,
      if (mark.weight != 1) 'вес ${fmtWeight(mark.weight)}',
      if (mark.comment.isNotEmpty) mark.comment,
    ].where((e) => e.isNotEmpty).join(' · ');

    final chip = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: numeric == null ? c.surfaceContainerHighest : (forecast ? tintSurface(c, col) : col),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: forecast && numeric != null ? Border.all(color: col.withValues(alpha: 0.6), width: 1.4) : null,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Text(
            mark.value,
            style: TextStyle(
              color: numeric == null
                  ? c.onSurface
                  : (forecast ? readableOn(tintSurface(c, col), preferred: col) : readableOn(col)),
              fontSize: size * 0.46,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
        ),
      ),
    );

    final stacked = mark.weight == 1
        ? chip
        : Semantics(
            label: 'Оценка ${mark.value}, вес ${fmtWeight(mark.weight)}',
            excludeSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(11)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  chip,
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '×${fmtWeight(mark.weight)}',
                      style: Theme.of(
                        context,
                      ).textTheme.labelMedium?.copyWith(color: c.onSurface, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          );
    return tip.isEmpty ? stacked : Tooltip(message: tip, triggerMode: TooltipTriggerMode.tap, child: stacked);
  }
}

/// Lesson number in a soft circle with the bell time under it.
class LessonNumber extends StatelessWidget {
  const LessonNumber(this.number, {super.key, this.time = ''});

  final String number;
  final String time;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Text(
            number.isEmpty ? '•' : number,
            style: t.titleMedium?.copyWith(color: c.primary, fontWeight: FontWeight.w800),
          ),
        ),
        if (time.isNotEmpty) ...[
          const SizedBox(height: 5),
          for (final x in time.split(RegExp(r'[–-]')))
            Text(x.trim(), style: t.labelSmall?.copyWith(color: c.onSurfaceVariant, height: 1.35)),
        ],
      ],
    );
  }
}

class SmallTag extends StatelessWidget {
  const SmallTag(this.text, {super.key, this.icon, this.color});

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final bg = color == null ? c.secondaryContainer : tintSurface(c, color!);
    final fg = readableOn(bg, preferred: color ?? c.onSecondaryContainer);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(icon, size: 13, color: fg),
            ),
          Flexible(
            child: Text(
              text,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

String lessonMeta(Lesson l) =>
    [if (l.room.isNotEmpty) 'каб. ${l.room}', if (l.teacher.isNotEmpty) l.teacher].join(' · ');

/// Stable accent per subject, so the same subject keeps its colour everywhere.
Color subjectColor(BuildContext context, String subject) {
  final palette = AppPalette.of(context);
  final c = Theme.of(context).colorScheme;
  final colors = [palette.mark5, palette.mark4, c.tertiary, palette.mark3, c.primary, palette.mark2];
  var hash = 0;
  for (final unit in subject.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return colors[hash % colors.length];
}

/// Day card row: number + time, subject, room/teacher, homework snippet, files, marks.
class LessonCard extends StatelessWidget {
  const LessonCard({super.key, required this.lesson, required this.date, this.showHomework = true});

  final Lesson lesson;
  final DateTime date;
  final bool showHomework;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final meta = lessonMeta(lesson);
    final accent = subjectColor(context, lesson.subject);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => showLessonSheet(context, lesson, date),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (lesson.isLesson)
                LessonNumber(lesson.number, time: lesson.time)
              else
                SoftIcon(Icons.assignment_outlined, color: accent),
              const SizedBox(width: 12),
              Container(
                width: 3,
                height: 38,
                margin: const EdgeInsets.only(top: 2, right: 12),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lesson.subject, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    if (lesson.time.isNotEmpty || lesson.marks.isNotEmpty || lesson.absence.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (lesson.time.isNotEmpty) _NowTag(date, lesson.time),
                          for (final m in lesson.marks)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: MarkChip(mark: m, size: 30),
                            ),
                          if (lesson.absence.isNotEmpty) SmallTag(lesson.absence, color: c.error),
                        ],
                      ),
                    if (lesson.topic.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          lesson.topic,
                          style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    if (meta.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(meta, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                      ),
                    if (showHomework && lesson.hasHomework) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: c.surfaceContainerHighest.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.edit_note_rounded, size: 17, color: c.onSurfaceVariant),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                lesson.homework.isEmpty ? 'Прикреплён файл к заданию' : lesson.homework,
                                style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (showHomework && lesson.files.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: AttachmentRow(files: lesson.files),
                      ),
                    if (!showHomework && lesson.hasHomework)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: SmallTag('Есть задание', icon: Icons.edit_note_rounded),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Homework item (Задания): subject, text, files, share.
class HomeworkCard extends StatelessWidget {
  const HomeworkCard({super.key, required this.lesson, required this.date, this.showDate = false});

  final Lesson lesson;
  final DateTime date;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final accent = subjectColor(context, lesson.subject);
    final sub = [
      if (showDate) dayLong(date),
      if (lesson.isLesson && lesson.number.isNotEmpty) 'к ${lesson.number} уроку',
      if (lesson.teacher.isNotEmpty) lesson.teacher,
    ].join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => showLessonSheet(context, lesson, date),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 40,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(lesson.subject, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                        if (sub.isNotEmpty)
                          Text(
                            sub,
                            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Поделиться',
                    icon: const Icon(Icons.ios_share_rounded, size: 20),
                    onPressed: () => shareHomework(context, lesson, date),
                  ),
                ],
              ),
              if (lesson.marks.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final m in lesson.marks) MarkChip(mark: m, size: 30)],
                ),
              if (lesson.homework.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 10, top: 4),
                  child: Text(
                    lesson.homework,
                    style: t.bodyMedium?.copyWith(height: 1.35),
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (lesson.files.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 10),
                  child: AttachmentRow(files: lesson.files),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Day header: «Вторник, 17 ноября · сегодня» + share the whole day.
class DayHeader extends StatelessWidget {
  const DayHeader({super.key, required this.day, this.homeworkOnly = false, this.label});

  final Day day;
  final bool homeworkOnly;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final isToday = sameDay(day.date, today());
    final isTomorrow = sameDay(day.date, today().add(const Duration(days: 1)));
    // Короткий формат «Пн, 7 декабря», чтобы заголовок не переносился на две строки.
    final title = label ?? '${weekdaysShort[day.date.weekday - 1]}, ${dayMonth(day.date)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                if (isToday) const SmallTag('сегодня'),
                if (isTomorrow) SmallTag('завтра', color: c.primary),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: homeworkOnly ? 'Поделиться заданиями дня' : 'Поделиться днём',
            icon: const Icon(Icons.ios_share_rounded, size: 19),
            onPressed: () => FileActions.shareText(homeworkOnly ? shareDayText(day) : shareDayFull(day)),
          ),
        ],
      ),
    );
  }
}

Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Скопировано'), duration: Duration(seconds: 1)));
  }
}

/// Share a homework: text only, text + files, or copy.
Future<void> shareHomework(BuildContext context, Lesson l, DateTime date) async {
  final text = shareLessonText(l, date);
  if (l.files.isEmpty) {
    await FileActions.shareText(text);
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.short_text),
            title: const Text('Текст задания'),
            subtitle: const Text('Дата, предмет, задание, названия файлов'),
            onTap: () {
              Navigator.pop(ctx);
              FileActions.shareText(text);
            },
          ),
          ListTile(
            leading: const Icon(Icons.attach_file),
            title: Text(l.files.length == 1 ? 'Текст и файл' : 'Текст и файлы (${l.files.length})'),
            subtitle: const Text('Файлы скачаются и отправятся вместе с текстом'),
            onTap: () {
              Navigator.pop(ctx);
              FileActions.shareFiles(context, l.files, text: text);
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy),
            title: const Text('Копировать текст'),
            onTap: () {
              Navigator.pop(ctx);
              copyText(context, text);
            },
          ),
        ],
      ),
    ),
  );
}

void showLessonSheet(BuildContext context, Lesson l, DateTime date) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      final c = Theme.of(ctx).colorScheme;
      final share = shareLessonText(l, date, includeTopic: false);
      final meta = lessonMeta(l);
      final accent = subjectColor(ctx, l.subject);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.62,
        maxChildSize: 0.95,
        builder: (ctx, controller) => SelectionArea(
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.menu_book_rounded, color: accent, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(l.subject, style: t.headlineSmall)),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  SmallTag(dayLong(date)),
                  if (l.isLesson && l.number.isNotEmpty) SmallTag('${l.number} урок'),
                  if (l.time.isNotEmpty) SmallTag(l.time),
                  if (meta.isNotEmpty) SmallTag(meta),
                ],
              ),
              if (l.absence.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: SmallTag(l.absence, color: c.error),
                ),
              if (l.marks.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('Оценки', style: t.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in l.marks)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MarkChip(mark: m),
                          const SizedBox(width: 6),
                          Text(
                            [
                              if (m.weight != 1) 'вес ${fmtWeight(m.weight)}',
                              if (m.comment.isNotEmpty) m.comment,
                            ].join(' · '),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
              if (l.topic.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('Тема', style: t.labelLarge),
                const SizedBox(height: 4),
                Text(l.topic),
              ],
              const SizedBox(height: 18),
              Text('Домашнее задание', style: t.labelLarge),
              const SizedBox(height: 6),
              AppCard(
                color: c.surfaceContainerHighest.withValues(alpha: 0.45),
                border: false,
                padding: const EdgeInsets.all(14),
                child: Text(l.homework.isEmpty && l.files.isEmpty ? 'Не задано' : l.homework),
              ),
              if (l.files.isNotEmpty) ...[const SizedBox(height: 12), AttachmentRow(files: l.files)],
              const SizedBox(height: 22),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => FileActions.shareText(share),
                    icon: const Icon(Icons.ios_share_rounded),
                    label: const Text('Поделиться'),
                  ),
                  if (l.files.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => FileActions.shareFiles(ctx, l.files, text: share),
                      icon: const Icon(Icons.attach_file),
                      label: Text(l.files.length == 1 ? 'С файлом' : 'С файлами'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => copyText(ctx, l.homework.isEmpty ? share : l.homework),
                    icon: const Icon(Icons.copy),
                    label: const Text('Копировать'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// «‹ 17–23 ноября ›» header used by the week-based tabs.
class WeekNav extends StatelessWidget {
  const WeekNav({super.key, required this.delta, required this.onChanged});

  final int delta;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final monday = mondayOfNow().add(Duration(days: 7 * delta));
    final label = delta == 0
        ? 'Эта неделя'
        : (delta == 1 ? 'Следующая неделя' : (delta == -1 ? 'Прошлая неделя' : ''));
    return Row(
      children: [
        IconButton.filledTonal(
          onPressed: () => onChanged(delta - 1),
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Прошлая неделя',
          visualDensity: VisualDensity.compact,
        ),
        Expanded(
          child: GestureDetector(
            onTap: delta == 0 ? null : () => onChanged(0),
            child: Column(
              children: [
                Text(weekRange(monday), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(label, style: t.labelSmall?.copyWith(color: delta == 0 ? c.onSurfaceVariant : c.primary)),
              ],
            ),
          ),
        ),
        IconButton.filledTonal(
          onPressed: () => onChanged(delta + 1),
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Следующая неделя',
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}

DateTime mondayOfNow() {
  final t = today();
  return t.subtract(Duration(days: t.weekday - 1));
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: c.surfaceContainerHighest.withValues(alpha: 0.55),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant),
          ),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ],
      ),
    );
  }
}

/// Offline / session banner shown on top of the tabs. Never blocks the cached data.
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Services.I.repo;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final c = Theme.of(context).colorScheme;
        final t = Theme.of(context).textTheme;
        final updated = repo.lastSync == null ? 'нет данных' : 'обновлено ${ddmmhhmm(repo.lastSync!)}';

        Widget banner({
          required IconData icon,
          required String text,
          Color? color,
          List<Widget> actions = const [],
        }) {
          final fg = color ?? c.onSurfaceVariant;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: AppCard(
              color: color == null ? c.surfaceContainerHigh : fg.withValues(alpha: 0.10),
              border: false,
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 18, color: fg),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(text, style: t.bodySmall?.copyWith(color: fg)),
                      ),
                    ],
                  ),
                  if (actions.isNotEmpty) Wrap(alignment: WrapAlignment.end, children: actions),
                ],
              ),
            ),
          );
        }

        if (repo.studentMismatch) {
          return banner(
            icon: Icons.person_off_outlined,
            color: c.error,
            text: repo.lastError ?? 'Дневник другого ученика. Данные не объединены.',
          );
        }
        if (!repo.loggedIn && repo.hasDiary) {
          return banner(
            icon: Icons.cloud_off_rounded,
            text: 'Офлайн · $updated',
            actions: [
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginWebView(cleanStart: true)),
                ),
                child: const Text('Войти'),
              ),
            ],
          );
        }
        if (repo.offline) {
          return banner(
            icon: Icons.cloud_off_rounded,
            text: 'Офлайн · $updated',
            actions: [
              IconButton(
                tooltip: 'Обновить',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.refresh_rounded, size: 19),
                onPressed: () => repo.refreshAll(retryFailed: true),
              ),
            ],
          );
        }
        if (repo.sessionExpired) {
          return banner(
            icon: Icons.lock_clock_rounded,
            color: c.error,
            text: repo.lastError ?? 'Сессия Госуслуг закончилась. Данные на месте ($updated).',
            actions: [
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginWebView(cleanStart: true)),
                ),
                child: const Text('Начать заново'),
              ),
            ],
          );
        }
        if (repo.lastError != null) {
          return banner(
            icon: Icons.info_outline_rounded,
            text: '${repo.lastError}\nПоказаны сохранённые данные ($updated).',
            actions: [
              TextButton(onPressed: () => repo.refreshAll(retryFailed: true), child: const Text('Повторить')),
            ],
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

/// Lightweight, static placeholders; no continuous ticker and no network images.
class DiarySkeleton extends StatelessWidget {
  const DiarySkeleton({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget line(double width) => FractionallySizedBox(
      widthFactor: width,
      child: Container(
        height: 12,
        decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
      ),
    );
    return Semantics(
      label: 'Загружаю дневник',
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          children: [
            for (final z in [0.68, 0.45, 0.56])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppCard(
                  child: Row(
                    children: [
                      CircleAvatar(radius: 20, backgroundColor: c.surfaceContainerHighest),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [line(z), const SizedBox(height: 10), line(0.88)],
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

/// Animate once on mount or deliberate reactivation, not when the list scrolls.
class DiaryEntrance extends StatefulWidget {
  const DiaryEntrance({super.key, required this.child, this.active = true});
  final Widget child;
  final bool active;
  @override
  State<DiaryEntrance> createState() => _DiaryEntranceState();
}

class _DiaryEntranceState extends State<DiaryEntrance> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  late final _ease = _controller.drive(CurveTween(curve: Curves.easeOutCubic));
  late final _offset = _ease.drive(Tween(begin: const Offset(0, 0.022), end: Offset.zero));
  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.forward();
  }

  @override
  void didUpdateWidget(DiaryEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      _controller.stop();
    } else if (!oldWidget.active) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return FadeTransition(
      opacity: _ease,
      child: SlideTransition(position: _offset, child: widget.child),
    );
  }
}
