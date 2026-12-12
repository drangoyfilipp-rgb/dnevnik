import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/settings.dart';
import '../core/updater.dart';
import '../core/web_session.dart';
import '../services.dart';
import 'diagnostics_screen.dart';
import 'file_actions.dart';
import 'lock_screens.dart';
import 'login_screen.dart';
import 'theme.dart';
import 'update_dialog.dart';
import 'widgets.dart';

// ───────────────────────── Ещё ─────────────────────────

class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Services.I.repo;
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final heroFg = AppPalette.of(context).onHero;

    Widget menu(List<Widget> children) {
      final items = <Widget>[];
      for (var i = 0; i < children.length; i++) {
        if (i > 0) items.add(const Divider(indent: 60, height: 1));
        items.add(children[i]);
      }
      return AppCard(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(children: items),
      );
    }

    Widget tile(IconData icon, String title, String subtitle, VoidCallback onTap, {Color? color}) => ListTile(
      leading: SoftIcon(icon, color: color),
      title: Text(title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
      subtitle: subtitle.isEmpty ? null : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
      onTap: onTap,
    );

    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          ListenableBuilder(
            listenable: repo,
            builder: (context, _) {
              final expired = repo.sessionExpired;
              return AppCard(
                padding: const EdgeInsets.all(16),
                gradient: expired ? null : AppPalette.of(context).hero,
                color: expired ? c.errorContainer.withValues(alpha: 0.45) : null,
                border: !expired,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: expired ? c.error.withValues(alpha: 0.15) : heroFg.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(
                            expired ? Icons.lock_clock_rounded : Icons.verified_user_rounded,
                            color: expired ? c.error : heroFg,
                            size: 23,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Госуслуги',
                                style: t.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: expired ? c.onErrorContainer : heroFg,
                                ),
                              ),
                              Text(
                                repo.sessionInfo,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodySmall?.copyWith(
                                  color: expired ? c.onErrorContainer : heroFg.withValues(alpha: 0.92),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (expired) ...[
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LoginWebView(cleanStart: true)),
                        ),
                        child: const Text('Начать заново'),
                      ),
                    ] else if (!repo.loggedIn) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: heroFg.withValues(alpha: 0.18),
                          foregroundColor: heroFg,
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LoginWebView(cleanStart: true)),
                        ),
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Войти через Госуслуги'),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          const SectionTitle('Данные'),
          const SizedBox(height: 8),
          menu([
            tile(
              Icons.public_rounded,
              'Дневник Госуслуг',
              'Официальная веб-версия; данные сохраняются',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginWebView(browse: true))),
            ),
            tile(
              Icons.folder_rounded,
              'Скачанные файлы',
              'Открываются и без интернета',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DownloadedFilesScreen())),
            ),
            tile(
              Icons.bug_report_rounded,
              'Диагностика',
              'Если что-то не отображается',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DiagnosticsScreen())),
            ),
          ]),
          const SizedBox(height: 20),
          const SectionTitle('Приложение'),
          const SizedBox(height: 8),
          menu([
            tile(
              Icons.settings_rounded,
              'Настройки',
              'Оформление, вкладки, звонки, безопасность',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
            tile(
              Icons.info_rounded,
              'О приложении и обновления',
              '',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen())),
            ),
          ]),
          const SizedBox(height: 20),
          menu([
            tile(
              Icons.login_rounded,
              'Войти заново',
              'Очистить вход, сохранив дневник',
              () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginWebView(cleanStart: true))),
            ),
          ]),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: repo,
            builder: (context, _) => !repo.canReadDiary
                ? const SizedBox.shrink()
                : AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ListTile(
                      leading: SoftIcon(Icons.logout_rounded, color: c.error),
                      title: Text(
                        repo.loggedIn ? 'Выйти' : 'Удалить сохранённый дневник',
                        style: t.bodyLarge?.copyWith(color: c.error, fontWeight: FontWeight.w600),
                      ),
                      onTap: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Удалить дневник и скачанные файлы?'),
                            content: const Text('Сессия и сохранённые данные будут удалены с телефона.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: c.error,
                                  foregroundColor: c.onError,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Удалить'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && context.mounted) {
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await clearWebSession(repo);
                            await repo.logout();
                          } catch (_) {
                            messenger.showSnackBar(
                              const SnackBar(content: Text('Не удалось удалить все данные. Повторите попытку.')),
                            );
                          }
                        }
                      },
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'Данные хранятся только на этом телефоне',
              style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Настройки ─────────────────────────

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.I.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final t = Theme.of(context).textTheme;
          final c = Theme.of(context).colorScheme;
          Widget group(List<Widget> children) {
            final items = <Widget>[];
            for (var i = 0; i < children.length; i++) {
              if (i > 0) items.add(const Divider(indent: 16, endIndent: 16, height: 1));
              items.add(children[i]);
            }
            return AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: items),
            );
          }

          Widget head(String text) => SectionTitle(text, padding: const EdgeInsets.fromLTRB(4, 22, 4, 8));

          return SelectionArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                head('Оформление'),
                group([
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: ThemeMode.system, label: Text('Системная')),
                          ButtonSegment(value: ThemeMode.light, label: Text('Светлая')),
                          ButtonSegment(value: ThemeMode.dark, label: Text('Тёмная')),
                        ],
                        selected: {s.themeMode},
                        onSelectionChanged: (v) => s.update((x) => x.themeMode = v.first),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Цвета обоев (Material You)'),
                    value: s.dynamicColor,
                    onChanged: (v) => s.update((x) => x.dynamicColor = v),
                  ),
                  SwitchListTile(
                    title: const Text('Компактный вид'),
                    subtitle: const Text('Больше уроков на экране'),
                    value: s.compact,
                    onChanged: (v) => s.update((x) => x.compact = v),
                  ),
                ]),
                head('Вкладки'),
                group([
                  ListTile(
                    title: const Text('Открывать при запуске'),
                    subtitle: DropdownButton<AppTab>(
                      isExpanded: true,
                      value: s.visibleTabs.contains(s.startTab) ? s.startTab : s.visibleTabs.first,
                      items: [
                        for (final tab in s.visibleTabs) DropdownMenuItem(value: tab, child: Text(tab.title)),
                      ],
                      onChanged: (v) => v == null ? null : s.update((x) => x.startTab = v),
                    ),
                  ),
                ]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                  child: Text(
                    'Галочка — показывать вкладку, перетаскивайте за ≡, чтобы поменять порядок.',
                    style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    onReorder: (a, b) => s.update((x) {
                      final list = x.tabOrder.toList();
                      if (b > a) b--;
                      list.insert(b, list.removeAt(a));
                      x.tabOrder = list;
                    }),
                    children: [
                      for (var i = 0; i < s.tabOrder.length; i++)
                        CheckboxListTile(
                          key: ValueKey(s.tabOrder[i]),
                          controlAffinity: ListTileControlAffinity.leading,
                          value: !s.hiddenTabs.contains(s.tabOrder[i]),
                          title: Text(s.tabOrder[i].title),
                          secondary: ReorderableDragStartListener(
                            index: i,
                            child: const Icon(Icons.drag_handle_rounded),
                          ),
                          onChanged: (v) => s.update((x) {
                            final tab = x.tabOrder[i];
                            if (v == true) {
                              x.hiddenTabs = {...x.hiddenTabs}..remove(tab);
                            } else if (x.visibleTabs.length > 1) {
                              x.hiddenTabs = {...x.hiddenTabs, tab};
                            }
                          }),
                        ),
                    ],
                  ),
                ),
                head('Расписание'),
                group([
                  ListTile(
                    leading: const SoftIcon(Icons.notifications_none_rounded),
                    title: const Text('Расписание звонков'),
                    subtitle: Text(
                      s.bells.isEmpty
                          ? 'Не задано — школа не указала время на портале, показываются номера уроков'
                          : '${s.bells.length} ур.: ${s.bells.first} … ${s.bells.last}',
                    ),
                    onTap: () => editBells(context),
                  ),
                ]),
                head('Задания и оценки'),
                group([
                  SwitchListTile(
                    title: const Text('Задания: группировать по предметам'),
                    subtitle: const Text('Выкл — по датам'),
                    value: s.hwByWeek,
                    onChanged: (v) => s.update((x) => x.hwByWeek = v),
                  ),
                  SwitchListTile(
                    title: const Text('Оценки: списком по дате'),
                    subtitle: const Text('Выкл — по предметам'),
                    value: s.gradesByDate,
                    onChanged: (v) => s.update((x) => x.gradesByDate = v),
                  ),
                ]),
                head('Безопасность'),
                group([
                  SwitchListTile(
                    title: const Text('Пароль на вход'),
                    subtitle: const Text('Код из 4–6 цифр при открытии'),
                    value: s.lockEnabled,
                    onChanged: (v) async {
                      if (v && !Services.I.lock.hasPin) {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (ctx) => PinSetupScreen(onDone: () => Navigator.pop(ctx))),
                        );
                        return;
                      }
                      if (!v) await Services.I.lock.clearPin();
                      await s.update((x) => x.lockEnabled = v);
                    },
                  ),
                  if (s.lockEnabled) ...[
                    ListTile(
                      title: const Text('Сменить код'),
                      leading: const SoftIcon(Icons.pin_rounded),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (ctx) => PinSetupScreen(onDone: () => Navigator.pop(ctx))),
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Вход по отпечатку / лицу'),
                      value: s.biometric,
                      onChanged: (v) => s.update((x) => x.biometric = v),
                    ),
                    ListTile(
                      title: const Text('Блокировать после сворачивания'),
                      subtitle: DropdownButton<int>(
                        isExpanded: true,
                        value: const [0, 60, 300, 900].contains(s.lockAfterSeconds) ? s.lockAfterSeconds : 60,
                        items: const [
                          DropdownMenuItem(value: 0, child: Text('сразу')),
                          DropdownMenuItem(value: 60, child: Text('1 мин')),
                          DropdownMenuItem(value: 300, child: Text('5 мин')),
                          DropdownMenuItem(value: 900, child: Text('15 мин')),
                        ],
                        onChanged: (v) => v == null ? null : s.update((x) => x.lockAfterSeconds = v),
                      ),
                    ),
                  ],
                ]),
                head('Обновления'),
                group([
                  SwitchListTile(
                    title: const Text('Проверять обновления'),
                    subtitle: const Text('Не чаще раза в 6 часов, с GitHub'),
                    value: s.autoUpdate,
                    onChanged: (v) => s.update((x) => x.autoUpdate = v),
                  ),
                ]),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ───────────────────────── О приложении ─────────────────────────

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});
  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  bool _checking = false;
  String? _status;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _status = null;
    });
    try {
      final u = await Services.I.updater.check(manual: true);
      if (!mounted) return;
      if (u == null) {
        setState(() => _status = 'У вас последняя сборка');
      } else {
        await showUpdateDialog(context, u);
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Не удалось проверить: $e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.I.settings;
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('О приложении')),
      body: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snap) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            AppCard(
              padding: const EdgeInsets.all(20),
              gradient: [c.primaryContainer, c.surfaceContainerLow],
              border: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SoftIcon(Icons.menu_book_rounded, size: 46, radius: 15),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Дневник', style: t.headlineSmall),
                          Text(
                            snap.hasData ? 'Сборка ${snap.data!.buildNumber} (${snap.data!.version})' : ' ',
                            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Личное приложение для дневника «Госуслуги Моя школа». Без рекламы и аналитики; '
                    'данные хранятся только на этом телефоне и доступны без интернета. Пароль от Госуслуг не сохраняется.',
                    style: t.bodyMedium?.copyWith(height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _checking ? null : _check,
              icon: _checking
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.system_update_rounded),
              label: const Text('Проверить обновления'),
            ),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_status!, textAlign: TextAlign.center),
              ),
            if (s.lastUpdateCheck != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Последняя проверка: ${timeAgo(s.lastUpdateCheck!)}',
                  textAlign: TextAlign.center,
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                ),
              ),
            const SizedBox(height: 4),
            TextButton(onPressed: () => openReleasePage(kReleasesPage), child: const Text('Страница релизов')),
          ],
        ),
      ),
    );
  }
}

Future<void> editBells(BuildContext context) async {
  final s = Services.I.settings;
  final ctrl = TextEditingController(text: s.bells.join('\n'));
  String? error;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Расписание звонков'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'По строке на урок, как в школе, например:\n08:00-08:45\n08:55-09:40\nПустое поле — без времени.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                maxLines: 10,
                minLines: 4,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(hintText: '08:00-08:45', errorText: error),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              final parsed = parseBells(ctrl.text);
              if (parsed == null) {
                setState(() => error = 'Формат строки: 08:00-08:45');
                return;
              }
              s.update((x) => x.bells = parsed);
              Navigator.pop(ctx);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    ),
  );
}
