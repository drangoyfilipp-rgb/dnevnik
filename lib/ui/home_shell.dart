import 'package:flutter/material.dart';

import '../core/settings.dart';
import '../services.dart';
import 'more_screens.dart';
import 'tabs.dart';
import 'update_dialog.dart';
import 'widgets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final s = Services.I;
  int _index = 0;
  final _opened = <AppTab?>{};
  final _cache = <AppTab?, Widget>{};

  Widget _page(AppTab? tab, bool active) {
    if (active) _opened.add(tab);
    final child = !_opened.contains(tab)
        ? const SizedBox.shrink()
        : _cache.putIfAbsent(tab, () => tab == null ? const MoreTab() : _tab(context, tab));
    return TickerMode(
      key: ValueKey(tab),
      enabled: active,
      child: DiaryEntrance(active: active, child: child),
    );
  }

  @override
  void initState() {
    super.initState();
    final tabs = s.settings.visibleTabs;
    final start = tabs.indexOf(s.settings.startTab);
    _index = start < 0 ? 0 : start;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      s.repo.onResume();
      if (s.updater.dueForAutoCheck) {
        final u = await s.updater.check();
        if (u != null && mounted) showUpdateDialog(context, u, auto: true);
      }
    });
  }

  Widget _tab(BuildContext context, AppTab t) => switch (t) {
    AppTab.feed => FeedTab(
      onOpen: (target) {
        final index = s.settings.visibleTabs.indexOf(target);
        if (index >= 0) setState(() => _index = index);
      },
    ),
    AppTab.schedule => const ScheduleTab(),
    AppTab.homework => const HomeworkTab(),
    AppTab.grades => const GradesTab(),
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([s.settings, s.repo]),
      builder: (context, _) {
        final tabs = s.settings.visibleTabs;
        _opened.removeWhere((tab) => tab != null && !tabs.contains(tab));
        _cache.removeWhere((tab, _) => tab != null && !tabs.contains(tab));
        final count = tabs.length + 1;
        final narrow = MediaQuery.sizeOf(context).width < 360 || MediaQuery.textScalerOf(context).scale(14) > 17;
        if (_index >= count) _index = 0;
        final isMore = _index == tabs.length;
        final title = isMore ? 'Ещё' : tabs[_index].title;
        final hwCount = s.repo
            .allDays()
            .where((d) => !d.date.isBefore(today()))
            .expand((d) => d.lessons)
            .where((l) => l.hasHomework)
            .length;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: narrow ? 12 : 20,
            toolbarHeight: narrow ? 68 : 64,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (!narrow)
                  Text(
                    isMore ? 'Настройки и данные' : 'Дневник · Моя школа',
                    style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                  ),
              ],
            ),
            actions: [
              if (!isMore && s.repo.loggedIn)
                ListenableBuilder(
                  listenable: s.repo,
                  builder: (context, _) => s.repo.busy
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : IconButton(
                          onPressed: tabs[_index] == AppTab.grades
                              ? s.repo.refreshGrades
                              : tabs[_index] == AppTab.schedule
                              ? () => s.repo.loadWeek(s.repo.selectedWeek, force: true)
                              : () => s.repo.refreshAll(retryFailed: true),
                          icon: const Icon(Icons.refresh_rounded),
                          tooltip: 'Обновить',
                        ),
                ),
              if (isMore)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Icon(Icons.menu_rounded, color: c.onSurfaceVariant),
                ),
            ],
          ),
          body: Column(
            children: [
              const StatusBanner(),
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: [for (final tab in tabs) _page(tab, tabs.indexOf(tab) == _index), _page(null, isMore)],
                ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            labelBehavior: narrow
                ? NavigationDestinationLabelBehavior.alwaysHide
                : s.settings.compact
                ? NavigationDestinationLabelBehavior.onlyShowSelected
                : NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: [
              for (final tab in tabs)
                NavigationDestination(
                  icon: tab == AppTab.homework && hwCount > 0
                      ? Badge.count(count: hwCount, child: Icon(tab.icon))
                      : Icon(tab.icon),
                  selectedIcon: tab == AppTab.homework && hwCount > 0
                      ? Badge.count(count: hwCount, child: Icon(tab.selectedIcon))
                      : Icon(tab.selectedIcon),
                  tooltip: tab.title,
                  label: tab.navTitle,
                ),
              const NavigationDestination(icon: Icon(Icons.more_horiz_rounded), label: 'Ещё'),
            ],
          ),
        );
      },
    );
  }
}
