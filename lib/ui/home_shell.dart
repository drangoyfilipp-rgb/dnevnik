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

  @override
  void initState() {
    super.initState();
    final tabs = s.settings.visibleTabs;
    final start = tabs.indexOf(s.settings.startTab);
    _index = start < 0 ? 0 : start;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // The repository decides: refresh when the cache is old and keep the Госуслуги
      // session warm when it has not been renewed for hours.
      s.repo.onResume();
      if (s.updater.dueForAutoCheck) {
        final u = await s.updater.check();
        if (u != null && mounted) showUpdateDialog(context, u, auto: true);
      }
    });
  }

  Widget _tab(BuildContext context, AppTab t) => switch (t) {
        AppTab.feed => FeedTab(onOpen: (i) => setState(() => _index = i)),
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
        final count = tabs.length + 1;
        if (_index >= count) _index = 0;
        final isMore = _index == tabs.length;
        final title = isMore ? 'Ещё' : tabs[_index].title;
        final hwCount = s.repo.allDays()
            .where((d) => !d.date.isBefore(today()))
            .expand((d) => d.lessons)
            .where((l) => l.hasHomework)
            .length;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 20,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                Text(
                  isMore ? 'Настройки и данные' : 'Дневник · Моя школа',
                  style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                ),
              ],
            ),
            actions: [
              if (!isMore)
                ListenableBuilder(
                  listenable: s.repo,
                  builder: (context, _) => s.repo.busy
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                      : IconButton(
                          onPressed: s.repo.refreshAll,
                          icon: const Icon(Icons.refresh_rounded),
                          tooltip: 'Обновить'),
                ),
              if (isMore)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Icon(Icons.menu_rounded, color: c.onSurfaceVariant),
                ),
            ],
          ),
          body: Column(children: [
            const StatusBanner(),
            Expanded(
              child: IndexedStack(index: _index, children: [
                for (final tab in tabs) _tab(context, tab),
                const MoreTab(),
              ]),
            ),
          ]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            labelBehavior: s.settings.compact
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
